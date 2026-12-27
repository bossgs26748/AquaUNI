import json
import time

import machine
import network
import ubinascii
from machine import Pin, UART
from umqtt.simple import MQTTClient

try:
    import ntptime
except ImportError:
    ntptime = None

WIFI_SSID = "NOMBRE_DE_TU_WIFI"
WIFI_CLAVE = "CLAVE_DE_TU_WIFI"

BROKER = "broker.hivemq.com"
PUERTO = 1883
TEMA = "uni-if471/riego-4bddc7"

T_DATOS = (TEMA + "/datos").encode()
T_CMD = (TEMA + "/cmd").encode()
T_ESTADO = (TEMA + "/estado").encode()
T_ACK = (TEMA + "/ack").encode()
T_HISTORIAL = (TEMA + "/historial").encode()
T_RIEGOS = (TEMA + "/riegos").encode()

COMANDOS = ("AUTO", "MANUAL", "REGAR", "PARAR")
ESTADOS = ("REPOSO", "REGANDO", "REMOJO", "BLOQUEO")
ALERTAS = ("OK", "SENSOR", "SIN_AGUA", "LIMITE", "MUY_HUMEDO")
CAMPOS = ("N", "T", "HA", "H", "ADC", "M", "B", "E", "P", "AL", "S", "U", "K")

INTENTOS_COMANDO = 4
ESPERA_REINTENTO_MS = 1500
SIN_DATOS_MS = 10000
PING_MS = 30000
HISTORIAL_CADA_S = 300
HISTORIAL_MAX = 144
RIEGOS_MAX = 40
MISMO_RIEGO_S = 240
HUMEDAD_FINAL_S = 600
REINTENTO_HORA_MS = 600000

uart = UART(0, baudrate=9600, tx=Pin(0), rx=Pin(1))
led = Pin("LED", Pin.OUT)
wlan = network.WLAN(network.STA_IF)
id_cliente = b"aquauni-pico-" + ubinascii.hexlify(machine.unique_id())

recibidos = 0
perdidos = 0
errores = 0
ultimo_n = None
pendiente = None
cmd_id = time.ticks_ms() % 200 + 1

historial = []
riegos = []
ultimo_punto = 0
bomba_antes = False
inicio_pulso = 0


def conectar_wifi():
    wlan.active(True)
    try:
        wlan.config(pm=0xA11140)
    except Exception:
        pass
    if wlan.isconnected():
        return
    print("Conectando a WiFi:", WIFI_SSID)
    wlan.connect(WIFI_SSID, WIFI_CLAVE)
    inicio = time.ticks_ms()
    while not wlan.isconnected():
        if time.ticks_diff(time.ticks_ms(), inicio) > 20000:
            raise RuntimeError("No conecta al WiFi (nombre, clave o red de 5 GHz)")
        led.toggle()
        time.sleep_ms(300)
    print("WiFi OK:", wlan.ifconfig()[0])


def sincronizar_hora():
    if ntptime is None:
        return False
    for _ in range(3):
        try:
            ntptime.settime()
            print("Hora sincronizada")
            return True
        except Exception:
            time.sleep(1)
    print("Sin hora de internet, se reintentara")
    return False


def ahora():
    t = time.time()
    if time.gmtime(0)[0] == 2000:
        t += 946684800
    return t if t > 1600000000 else 0


def al_recibir(_tema, mensaje):
    global pendiente, cmd_id
    try:
        nombre = mensaje.decode().strip().upper()
    except Exception:
        return
    if nombre not in COMANDOS:
        return
    cmd_id = cmd_id + 1 if cmd_id < 250 else 1
    pendiente = [cmd_id, nombre, 0, 0]
    print("App ->", nombre)


def conectar_mqtt():
    cliente = MQTTClient(id_cliente, BROKER, port=PUERTO, keepalive=60)
    cliente.set_last_will(T_ESTADO, b"offline", retain=True)
    cliente.set_callback(al_recibir)
    cliente.connect()
    cliente.subscribe(T_CMD)
    cliente.publish(T_ESTADO, b"online", retain=True)
    print("Servidor OK:", BROKER, TEMA)
    return cliente


def checksum(texto):
    x = 0
    for c in texto:
        x ^= ord(c)
    return x


def numero(valor):
    try:
        return float(valor) if "." in valor else int(valor)
    except (ValueError, TypeError):
        return None


def leer_paquete(linea):
    global errores
    if "*" not in linea:
        errores += 1
        return None
    cuerpo, cs = linea.rsplit("*", 1)
    try:
        valido = int(cs, 16) == checksum(cuerpo)
    except ValueError:
        valido = False
    partes = cuerpo.split(",")
    if not valido or len(partes) != len(CAMPOS):
        errores += 1
        return None
    d = dict(zip(CAMPOS, partes))
    try:
        d["E"] = ESTADOS[int(d["E"])]
        d["AL"] = ALERTAS[int(d["AL"])]
    except (ValueError, IndexError):
        errores += 1
        return None
    return d


def a_json(d):
    global recibidos, perdidos, ultimo_n
    n = numero(d["N"])
    if n is not None:
        if ultimo_n is not None and n > ultimo_n + 1:
            perdidos += n - ultimo_n - 1
        ultimo_n = n
    recibidos += 1
    total = recibidos + perdidos
    return {
        "n": n,
        "t": numero(d["T"]),
        "ha": numero(d["HA"]),
        "h": numero(d["H"]),
        "adc": numero(d["ADC"]),
        "modo": "AUTO" if d["M"] == "A" else "MANUAL",
        "bomba": d["B"] == "1",
        "estado": d["E"],
        "pulsos": numero(d["P"]),
        "alerta": d["AL"],
        "sugerir": d["S"] == "1",
        "umbral": numero(d["U"]),
        "ack": numero(d["K"]),
        "recibidos": recibidos,
        "perdidos": perdidos,
        "errores": errores,
        "pdr": round(recibidos * 100 / total, 1) if total else 100,
        "ts": ahora(),
    }


def registrar(j, cliente):
    global ultimo_punto, bomba_antes, inicio_pulso
    ts = j["ts"]
    h = j["h"]
    cambio = False

    if ts and h is not None and ts - ultimo_punto >= HISTORIAL_CADA_S:
        ultimo_punto = ts
        historial.append([ts, h, j["t"], j["ha"]])
        if len(historial) > HISTORIAL_MAX:
            historial.pop(0)
        cliente.publish(T_HISTORIAL, json.dumps({"p": historial}).encode(), retain=True)

    if ts and j["bomba"] and not bomba_antes:
        inicio_pulso = ts
        ultimo = riegos[-1] if riegos else None
        if ultimo and ts - (ultimo["ts"] + ultimo["seg"]) < MISMO_RIEGO_S:
            ultimo["pulsos"] += 1
        else:
            riegos.append({"ts": ts, "modo": j["modo"], "pulsos": 1, "h0": h, "h1": h, "seg": 0})
            if len(riegos) > RIEGOS_MAX:
                riegos.pop(0)
        cambio = True

    if ts and not j["bomba"] and bomba_antes and riegos:
        riegos[-1]["seg"] += max(1, ts - inicio_pulso)
        cambio = True

    if riegos and ts and h is not None:
        r = riegos[-1]
        if ts - r["ts"] < HUMEDAD_FINAL_S + r["seg"] and h != r["h1"]:
            r["h1"] = h
            cambio = True

    bomba_antes = j["bomba"]
    if cambio:
        cliente.publish(T_RIEGOS, json.dumps({"r": riegos}).encode(), retain=True)


def enviar_comando():
    cuerpo = "C:%d:%s" % (pendiente[0], pendiente[1])
    uart.write("%s*%02X\n" % (cuerpo, checksum(cuerpo)))


def confirmar(cliente, ok):
    global pendiente
    cliente.publish(T_ACK, json.dumps({"cmd": pendiente[1], "ok": ok}).encode())
    print("Planta confirmo:" if ok else "Planta no respondio:", pendiente[1])
    pendiente = None


def atender_linea(texto, cliente):
    d = leer_paquete(texto)
    if d is None:
        return False
    j = a_json(d)
    registrar(j, cliente)
    cliente.publish(T_DATOS, json.dumps(j).encode(), retain=True)
    print("#%s  suelo %s%%  T %s  HA %s  %s  bomba %s  %s  %s" % (
        j["n"], j["h"], j["t"], j["ha"], j["modo"],
        "ON" if j["bomba"] else "off", j["estado"], j["alerta"]))
    led.toggle()
    if pendiente and j["ack"] == pendiente[0]:
        confirmar(cliente, True)
    return True


def main():
    conectar_wifi()
    con_hora = sincronizar_hora()
    cliente = conectar_mqtt()
    buffer = b""
    ultimo_paquete = time.ticks_ms()
    ultimo_ping = time.ticks_ms()
    ultimo_intento_hora = time.ticks_ms()
    planta_en_linea = True

    while True:
        try:
            cliente.check_msg()
            t = time.ticks_ms()

            if uart.any():
                buffer += uart.read()
                while b"\n" in buffer:
                    linea, buffer = buffer.split(b"\n", 1)
                    try:
                        texto = linea.decode().strip()
                    except Exception:
                        continue
                    if texto and atender_linea(texto, cliente):
                        ultimo_paquete = t
                        if not planta_en_linea:
                            cliente.publish(T_ESTADO, b"online", retain=True)
                            planta_en_linea = True
                if len(buffer) > 400:
                    buffer = b""

            if pendiente and time.ticks_diff(t, pendiente[3]) > ESPERA_REINTENTO_MS:
                if pendiente[2] >= INTENTOS_COMANDO:
                    confirmar(cliente, False)
                else:
                    enviar_comando()
                    pendiente[2] += 1
                    pendiente[3] = t

            if planta_en_linea and time.ticks_diff(t, ultimo_paquete) > SIN_DATOS_MS:
                cliente.publish(T_ESTADO, b"sin_nodo", retain=True)
                print("Sin datos de la planta")
                planta_en_linea = False

            if time.ticks_diff(t, ultimo_ping) > PING_MS:
                cliente.ping()
                ultimo_ping = t

            if not con_hora and time.ticks_diff(t, ultimo_intento_hora) > REINTENTO_HORA_MS:
                ultimo_intento_hora = t
                con_hora = sincronizar_hora()

        except OSError as e:
            print("Conexion perdida:", e)
            time.sleep(5)
            try:
                conectar_wifi()
                cliente = conectar_mqtt()
                planta_en_linea = True
                ultimo_paquete = time.ticks_ms()
            except Exception as e2:
                print("No se pudo reconectar:", e2)
        except Exception as e:
            print("Error:", e)

        time.sleep_ms(20)


while True:
    try:
        main()
    except Exception as e:
        print("Reiniciando:", e)
        time.sleep(5)
