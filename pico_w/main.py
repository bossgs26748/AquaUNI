# =====================================================================
#  NODO BASE v2 - Raspberry Pi Pico W (MicroPython) para la app AquaUNI
#  HC-12  <->  Pico W  <->  WiFi  <->  servidor MQTT  <->  App
# ---------------------------------------------------------------------
#  Conexiones HC-12:  VCC -> pin 36 (3V3 OUT)   GND -> pin 38
#                     TXD -> pin 2 (GP1)        RXD -> pin 1 (GP0)
#  Guardar en la Pico como  main.py  para que arranque sola.
#  OJO: la Pico W solo se conecta a WiFi de 2.4 GHz.
# =====================================================================
import network, time, json, machine, ubinascii
try:
    import ntptime
except ImportError:
    ntptime = None
from machine import UART, Pin

try:
    from umqtt.simple import MQTTClient
except ImportError:
    print("Falta la libreria umqtt.simple.")
    print("En Thonny: Herramientas > Administrar paquetes > busca umqtt.simple > Instalar")
    raise

# ------------------ CAMBIAR ESTO ------------------
WIFI_SSID  = "NOMBRE_DE_TU_WIFI"
WIFI_CLAVE = "CLAVE_DE_TU_WIFI"
# --------------------------------------------------

BROKER = "broker.hivemq.com"      # servidor MQTT publico y gratuito
PUERTO = 1883
BASE   = "uni-if471/riego-4bddc7" # debe ser IGUAL en la app

T_DATOS  = (BASE + "/datos").encode()
T_CMD    = (BASE + "/cmd").encode()
T_ESTADO = (BASE + "/estado").encode()
T_ACK    = (BASE + "/ack").encode()
T_HIST   = (BASE + "/historial").encode()
T_RIEGOS = (BASE + "/riegos").encode()

HIST_CADA_S = 300        # un punto del historial cada 5 min
HIST_MAX = 144           # 12 horas
RIEGOS_MAX = 40          # ultimos riegos guardados
UNION_RIEGO_S = 240      # pulsos con menos de 4 min de diferencia = mismo riego

COMANDOS = ("AUTO", "MANUAL", "REGAR", "PARAR")
MAX_INTENTOS = 4          # reintentos de un comando por radio
ESPERA_REINTENTO = 1500   # ms
SIN_DATOS_MS = 10000      # si el Arduino no manda nada en 10 s -> aviso

uart = UART(0, baudrate=9600, tx=Pin(0), rx=Pin(1))
led = Pin("LED", Pin.OUT)
wlan = network.WLAN(network.STA_IF)
ID_CLIENTE = b"pico-riego-" + ubinascii.hexlify(machine.unique_id())

# Estado
recibidos = 0
perdidos = 0
errores = 0
ultimo_n = None
pendiente = None                       # [id, nombre, intentos, t_ultimo_envio]
cmd_id = (time.ticks_ms() % 200) + 1


def conectar_wifi():
    wlan.active(True)
    try:
        wlan.config(pm=0xa11140)       # sin ahorro de energia: mas estable
    except Exception:
        pass
    if wlan.isconnected():
        return
    print("Conectando a WiFi:", WIFI_SSID)
    wlan.connect(WIFI_SSID, WIFI_CLAVE)
    t0 = time.ticks_ms()
    while not wlan.isconnected():
        if time.ticks_diff(time.ticks_ms(), t0) > 20000:
            raise RuntimeError("No conecta al WiFi: revisa nombre/clave y que sea 2.4 GHz")
        led.toggle()
        time.sleep_ms(300)
    print("WiFi OK, IP:", wlan.ifconfig()[0])


def al_recibir(topic, msg):
    """Llega un comando desde la app."""
    global pendiente, cmd_id
    nombre = msg.decode().strip().upper()
    if nombre not in COMANDOS:
        print("Comando desconocido:", nombre)
        return
    cmd_id = cmd_id + 1 if cmd_id < 250 else 1
    pendiente = [cmd_id, nombre, 0, 0]
    print("App ->", nombre, "(id %d)" % cmd_id)


def conectar_mqtt():
    c = MQTTClient(ID_CLIENTE, BROKER, port=PUERTO, keepalive=60)
    c.set_last_will(T_ESTADO, b"offline", retain=True)
    c.set_callback(al_recibir)
    c.connect()
    c.subscribe(T_CMD)
    c.publish(T_ESTADO, b"online", retain=True)
    print("Servidor MQTT OK:", BROKER, "| tema:", BASE)
    return c


NOMBRES_E = ("REPOSO", "REGANDO", "REMOJO", "BLOQUEO")
NOMBRES_AL = ("OK", "SENSOR", "SIN_AGUA", "LIMITE", "MUY_HUMEDO")


def csv_a_dict(cuerpo):
    """'12,24.3,60.5,45,540,A,0,0,0,2,0,35,7' -> diccionario con nombres."""
    c = cuerpo.split(",")
    if len(c) != 13:
        return None
    d = dict(zip(("N", "T", "HA", "H", "ADC", "M", "B", "E", "P", "AL", "S", "U", "K"), c))
    if d["T"] == "E":
        d["T"] = d["HA"] = "ERR"
    try:
        d["E"] = NOMBRES_E[int(d["E"])]
        d["AL"] = NOMBRES_AL[int(d["AL"])]
    except (ValueError, IndexError):
        return None
    return d


def checksum(s):
    x = 0
    for ch in s:
        x ^= ord(ch)
    return x


def enviar_comando_radio():
    cuerpo = "C:%d:%s" % (pendiente[0], pendiente[1])
    uart.write("%s*%02X\n" % (cuerpo, checksum(cuerpo)))


def numero(v):
    try:
        return float(v) if "." in v else int(v)
    except (ValueError, TypeError):
        return None


def procesar_linea(linea):
    """Verifica el checksum y convierte el paquete corto '12,24.3,...*5F' en diccionario."""
    global errores
    if "*" not in linea:
        errores += 1
        return None
    cuerpo, cs = linea.rsplit("*", 1)
    try:
        ok = int(cs, 16) == checksum(cuerpo)
    except ValueError:
        ok = False
    if not ok:
        errores += 1
        print("Paquete danado, descartado")
        return None
    d = csv_a_dict(cuerpo)
    if d is None:
        errores += 1
    return d


def armar_json(d):
    global recibidos, perdidos, ultimo_n
    n = numero(d.get("N", ""))
    if n is not None:
        if ultimo_n is not None and n > ultimo_n + 1:
            perdidos += n - ultimo_n - 1
        ultimo_n = n
    recibidos += 1
    total = recibidos + perdidos
    return {
        "n": n,
        "t": numero(d.get("T", "")),
        "ha": numero(d.get("HA", "")),
        "h": numero(d.get("H", "")),
        "adc": numero(d.get("ADC", "")),
        "modo": "AUTO" if d.get("M") == "A" else "MANUAL",
        "bomba": d.get("B") == "1",
        "estado": d.get("E", "?"),
        "pulsos": numero(d.get("P", "0")),
        "alerta": d.get("AL", "OK"),
        "sugerir": d.get("S") == "1",
        "umbral": numero(d.get("U", "35")),
        "ack": numero(d.get("K", "0")),
        "recibidos": recibidos,
        "perdidos": perdidos,
        "errores": errores,
        "pdr": round(recibidos * 100 / total, 1) if total else 100,
    }


# ------------------------------------------------------------------
#  Hora real (NTP), historial y registro de riegos para la app AquaUNI
# ------------------------------------------------------------------
historial = []           # [[ts, h, t, ha], ...]
riegos = []              # [{"ts":..,"modo":..,"pulsos":..,"h0":..,"h1":..,"seg":..}, ...]
_ultimo_hist = 0
_bomba_antes = False
_inicio_pulso = 0
_cambio_riegos = False


def sincronizar_hora():
    if ntptime is None:
        return
    for _ in range(3):
        try:
            ntptime.settime()
            print("Hora sincronizada (UTC):", time.gmtime())
            return
        except Exception:
            time.sleep(1)
    print("No se pudo sincronizar la hora (el historial usara la hora del celular)")


def ahora_ts():
    t = time.time()
    if time.gmtime(0)[0] == 2000:       # algunas versiones cuentan desde el 2000
        t += 946684800
    return t if t > 1600000000 else 0


def registrar(j, cliente):
    """Guarda puntos del historial y detecta riegos (cuando la bomba se apaga)."""
    global _ultimo_hist, _bomba_antes, _inicio_pulso, _cambio_riegos
    ts = ahora_ts()
    j["ts"] = ts
    h = j.get("h")
    if ts and h is not None and ts - _ultimo_hist >= HIST_CADA_S:
        _ultimo_hist = ts
        historial.append([ts, h, j.get("t"), j.get("ha")])
        if len(historial) > HIST_MAX:
            historial.pop(0)
        cliente.publish(T_HIST, json.dumps({"p": historial}).encode(), retain=True)

    bomba = j.get("bomba", False)
    if bomba and not _bomba_antes:
        _inicio_pulso = ts or time.time()
        ult = riegos[-1] if riegos else None
        if ult and ts and ts - (ult["ts"] + ult["seg"]) < UNION_RIEGO_S:
            ult["pulsos"] += 1          # otro pulso del mismo riego
        else:
            riegos.append({"ts": ts, "modo": j.get("modo", "AUTO"), "pulsos": 1,
                           "h0": h, "h1": h, "seg": 0})
            if len(riegos) > RIEGOS_MAX:
                riegos.pop(0)
        _cambio_riegos = True
    if not bomba and _bomba_antes and riegos:
        riegos[-1]["seg"] += max(1, (ts or time.time()) - _inicio_pulso)
        _cambio_riegos = True
    # la humedad final del riego se actualiza durante 10 min despues
    if riegos and ts and h is not None and ts - riegos[-1]["ts"] < 600 + riegos[-1]["seg"]:
        if h != riegos[-1]["h1"]:
            riegos[-1]["h1"] = h
            _cambio_riegos = True
    _bomba_antes = bomba
    if _cambio_riegos:
        cliente.publish(T_RIEGOS, json.dumps({"r": riegos}).encode(), retain=True)
        _cambio_riegos = False


def main():
    global pendiente
    conectar_wifi()
    sincronizar_hora()
    cliente = conectar_mqtt()
    buf = b""
    t_paquete = time.ticks_ms()
    t_ping = time.ticks_ms()
    nodo_ok = True

    while True:
        try:
            cliente.check_msg()                 # comandos de la app
            ahora = time.ticks_ms()

            # ---- datos del Arduino por radio ----
            if uart.any():
                buf += uart.read()
                while b"\n" in buf:
                    linea, buf = buf.split(b"\n", 1)
                    try:
                        s = linea.decode().strip()
                    except Exception:
                        continue
                    if not s:
                        continue
                    d = procesar_linea(s)
                    if d is None:
                        continue
                    j = armar_json(d)
                    registrar(j, cliente)
                    cliente.publish(T_DATOS, json.dumps(j).encode(), retain=True)
                    print("H=%s%%  T=%s  HA=%s  bomba=%s  %s  %s  PDR=%s%%" % (
                        j["h"], j["t"], j["ha"], j["bomba"], j["modo"], j["estado"], j["pdr"]))
                    led.toggle()
                    t_paquete = ahora
                    if not nodo_ok:
                        cliente.publish(T_ESTADO, b"online", retain=True)
                        nodo_ok = True
                    # confirmacion (ACK) del comando pendiente
                    if pendiente and j["ack"] == pendiente[0]:
                        cliente.publish(T_ACK, json.dumps({"cmd": pendiente[1], "ok": True}).encode())
                        print("Planta confirmo:", pendiente[1])
                        pendiente = None
                if len(buf) > 400:
                    buf = b""

            # ---- enviar / reintentar comando a la planta ----
            if pendiente and time.ticks_diff(ahora, pendiente[3]) > ESPERA_REINTENTO:
                if pendiente[2] >= MAX_INTENTOS:
                    cliente.publish(T_ACK, json.dumps({"cmd": pendiente[1], "ok": False}).encode())
                    print("La planta NO confirmo:", pendiente[1])
                    pendiente = None
                else:
                    enviar_comando_radio()
                    pendiente[2] += 1
                    pendiente[3] = ahora

            # ---- aviso si el Arduino no manda nada ----
            if nodo_ok and time.ticks_diff(ahora, t_paquete) > SIN_DATOS_MS:
                cliente.publish(T_ESTADO, b"sin_nodo", retain=True)
                print("!! Sin datos de la planta hace mas de 10 s")
                nodo_ok = False

            # ---- mantener viva la conexion ----
            if time.ticks_diff(ahora, t_ping) > 30000:
                cliente.ping()
                t_ping = ahora

        except OSError as e:
            print("Conexion perdida (%s). Reintentando en 5 s..." % e)
            time.sleep(5)
            try:
                conectar_wifi()
                cliente = conectar_mqtt()
                nodo_ok = True
                t_paquete = time.ticks_ms()
            except Exception as e2:
                print("No se pudo reconectar:", e2)

        time.sleep_ms(20)


while True:
    try:
        main()
    except Exception as e:
        print("Error:", e, "-> reinicio en 5 s")
        time.sleep(5)
