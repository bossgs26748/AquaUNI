#include <SoftwareSerial.h>

const int PIN_DHT = 4;
const int PIN_SUELO = A0;
const int PIN_RELE = 7;
const int PIN_NIVEL = 2;
const int PIN_LED = 13;

const int SUELO_SECO = 1020;
const int SUELO_MOJADO = 230;
const int ADC_CORTO = 15;

const bool RELE_ACTIVO_EN_ALTO = false;
const bool USAR_NIVEL = true;
const int NIVEL_CON_AGUA = HIGH;

const int UMBRAL_BAJO = 35;
const int UMBRAL_BAJO_CALOR = 40;
const int UMBRAL_ALTO = 60;
const int MAX_PULSOS = 15;
const unsigned long PULSO_MS = 1500;
const unsigned long MANUAL_CHORRO_MS = 1500;
const unsigned long MANUAL_PAUSA_MS = 1000;
const unsigned long REMOJO_MS = 2000;
const unsigned long BLOQUEO_MS = 1800000UL;
const unsigned long INTERVALO_MS = 2000;
const unsigned long ENVIO_MIN_MS = 300;
const unsigned long DHT_CADA_MS = 4000;
const byte DHT_FALLOS_MAX = 3;
const unsigned long NIVEL_CONFIRMA_MS = 3000;

enum Estado : byte { REPOSO, REGANDO, REMOJO, BLOQUEO };
enum Alerta : byte { AL_OK, AL_SENSOR, AL_SIN_AGUA, AL_LIMITE, AL_MUY_HUMEDO };
const char* const NOMBRE_ESTADO[] = {"REPOSO", "REGANDO", "REMOJO", "BLOQUEO"};
const char* const NOMBRE_ALERTA[] = {"OK", "SENSOR", "SIN_AGUA", "LIMITE", "MUY_HUMEDO"};

SoftwareSerial radio(10, 11);

bool modoAuto = true;
Estado estado = REPOSO;
Alerta alerta = AL_OK;
unsigned long inicioEstado = 0;
int pulsos = 0;
bool bombaEncendida = false;
bool pulsoManual = false;

float temperatura = NAN;
float humedadAire = NAN;
int adcSuelo = 0;
int humedadSuelo = 0;
bool sensorOk = true;

unsigned long contador = 0;
unsigned long ultimaMedida = 0;
unsigned long ultimaLecturaAire = 0;
byte fallosAire = 0;
unsigned long ultimoConAgua = 0;
unsigned long ultimoEnvio = 0;
bool enviarAhora = false;
int ultimoComando = 0;

char bufRadio[40];
byte largoRadio = 0;
char bufUsb[20];
byte largoUsb = 0;

void bomba(bool encender) {
  bombaEncendida = encender;
  bool alto = encender ? RELE_ACTIVO_EN_ALTO : !RELE_ACTIVO_EN_ALTO;
  digitalWrite(PIN_RELE, alto ? HIGH : LOW);
  digitalWrite(PIN_LED, encender ? HIGH : LOW);
}

void cambiarEstado(Estado nuevo) {
  estado = nuevo;
  inicioEstado = millis();
  enviarAhora = true;
}

bool hayAgua() {
  if (!USAR_NIVEL) return true;
  if (digitalRead(PIN_NIVEL) == NIVEL_CON_AGUA) ultimoConAgua = millis();
  return millis() - ultimoConAgua < NIVEL_CONFIRMA_MS;
}

int umbralBajo() {
  bool calor = !isnan(temperatura) && !isnan(humedadAire) && temperatura > 30 && humedadAire < 40;
  return calor ? UMBRAL_BAJO_CALOR : UMBRAL_BAJO;
}

bool sugerirRiego() {
  return sensorOk && humedadSuelo < umbralBajo();
}

int leerSuelo() {
  long suma = 0;
  for (int i = 0; i < 10; i++) {
    suma += analogRead(PIN_SUELO);
    delay(2);
  }
  return suma / 10;
}

int porcentajeSuelo(int adc) {
  long p = (long)(SUELO_SECO - adc) * 100 / (SUELO_SECO - SUELO_MOJADO);
  return (int)constrain(p, 0, 100);
}

uint16_t duracionNivel(volatile uint8_t* puerto, uint8_t mascara, bool alto) {
  uint16_t n = 0;
  while (((*puerto & mascara) != 0) == alto) {
    if (++n == 0xFFFF) return 0;
  }
  return n;
}

bool leerDHT22(float &t, float &h) {
  uint8_t mascara = digitalPinToBitMask(PIN_DHT);
  volatile uint8_t* puerto = portInputRegister(digitalPinToPort(PIN_DHT));
  uint16_t bajo[40];
  uint16_t alto[40];
  bool ok = true;

  pinMode(PIN_DHT, OUTPUT);
  digitalWrite(PIN_DHT, LOW);
  delay(20);

  noInterrupts();
  pinMode(PIN_DHT, INPUT_PULLUP);
  delayMicroseconds(55);
  if (duracionNivel(puerto, mascara, false) == 0 || duracionNivel(puerto, mascara, true) == 0) {
    ok = false;
  }
  for (int i = 0; ok && i < 40; i++) {
    bajo[i] = duracionNivel(puerto, mascara, false);
    alto[i] = duracionNivel(puerto, mascara, true);
    if (bajo[i] == 0 || alto[i] == 0) ok = false;
  }
  interrupts();
  if (!ok) return false;

  uint8_t b[5] = {0, 0, 0, 0, 0};
  for (int i = 0; i < 40; i++) {
    b[i / 8] <<= 1;
    if (alto[i] > bajo[i]) b[i / 8] |= 1;
  }
  if ((uint8_t)(b[0] + b[1] + b[2] + b[3]) != b[4]) return false;

  if (b[0] > 3) {
    h = b[0] + b[1] * 0.1;
    t = b[2] + (b[3] & 0x7F) * 0.1;
    if (b[3] & 0x80) t = -t;
  } else {
    h = ((b[0] << 8) | b[1]) * 0.1;
    t = (((b[2] & 0x7F) << 8) | b[3]) * 0.1;
    if (b[2] & 0x80) t = -t;
  }
  return h > 0 && h <= 100;
}

void medirAire() {
  if (millis() - ultimaLecturaAire < DHT_CADA_MS && ultimaLecturaAire != 0) return;
  ultimaLecturaAire = millis();
  float t;
  float h;
  if (leerDHT22(t, h)) {
    temperatura = t;
    humedadAire = h;
    fallosAire = 0;
  } else if (++fallosAire >= DHT_FALLOS_MAX) {
    temperatura = NAN;
    humedadAire = NAN;
  }
}

void medir() {
  medirAire();
  adcSuelo = leerSuelo();
  humedadSuelo = porcentajeSuelo(adcSuelo);
  sensorOk = adcSuelo > ADC_CORTO;

  if (!sensorOk) alerta = AL_SENSOR;
  else if (!hayAgua()) alerta = AL_SIN_AGUA;
  else if (alerta == AL_SENSOR || alerta == AL_SIN_AGUA) alerta = AL_OK;
}

bool iniciarPulso(bool manual) {
  if (!sensorOk && !manual) {
    alerta = AL_SENSOR;
    return false;
  }
  if (!hayAgua()) {
    alerta = AL_SIN_AGUA;
    return false;
  }
  pulsoManual = manual;
  bomba(true);
  cambiarEstado(REGANDO);
  return true;
}

void controlRiego() {
  unsigned long transcurrido = millis() - inicioEstado;

  if ((bombaEncendida || pulsoManual) && !hayAgua()) {
    bomba(false);
    pulsoManual = false;
    alerta = AL_SIN_AGUA;
    cambiarEstado(REPOSO);
    return;
  }

  if (estado == REGANDO && pulsoManual) {
    if (bombaEncendida && transcurrido >= MANUAL_CHORRO_MS) {
      bomba(false);
      inicioEstado = millis();
      enviarAhora = true;
    } else if (!bombaEncendida && transcurrido >= MANUAL_PAUSA_MS) {
      bomba(true);
      inicioEstado = millis();
      enviarAhora = true;
    }
    return;
  }

  if (estado == REGANDO) {
    if (transcurrido >= PULSO_MS) {
      bomba(false);
      pulsos++;
      cambiarEstado(REMOJO);
    }
    return;
  }

  if (!modoAuto) return;

  switch (estado) {
    case REMOJO:
      if (transcurrido < REMOJO_MS) break;
      if (sensorOk && humedadSuelo >= UMBRAL_ALTO) {
        pulsos = 0;
        cambiarEstado(REPOSO);
      } else if (pulsos >= MAX_PULSOS) {
        alerta = AL_LIMITE;
        cambiarEstado(BLOQUEO);
      } else if (!iniciarPulso(false)) {
        cambiarEstado(REPOSO);
      }
      break;
    case BLOQUEO:
      if (transcurrido >= BLOQUEO_MS) {
        alerta = AL_OK;
        pulsos = 0;
        cambiarEstado(REPOSO);
      }
      break;
    default:
      if (sensorOk && humedadSuelo < umbralBajo()) {
        pulsos = 0;
        iniciarPulso(false);
      }
      break;
  }
}

void ejecutarComando(const char* cmd) {
  if (strcmp(cmd, "AUTO") == 0) {
    if (pulsoManual) {
      bomba(false);
      pulsoManual = false;
    }
    modoAuto = true;
    pulsos = 0;
    if (alerta == AL_LIMITE) alerta = AL_OK;
    if (!bombaEncendida) cambiarEstado(REPOSO);
  } else if (strcmp(cmd, "MANUAL") == 0) {
    modoAuto = false;
    bomba(false);
    pulsoManual = false;
    pulsos = 0;
    if (alerta == AL_LIMITE) alerta = AL_OK;
    cambiarEstado(REPOSO);
  } else if (strcmp(cmd, "REGAR") == 0) {
    if (!modoAuto && estado != REGANDO) iniciarPulso(true);
  } else if (strcmp(cmd, "PARAR") == 0) {
    bomba(false);
    pulsoManual = false;
    modoAuto = false;
    pulsos = 0;
    cambiarEstado(REPOSO);
  } else {
    return;
  }
  Serial.print(">> ");
  Serial.println(cmd);
  enviarAhora = true;
}

byte checksum(const char* s) {
  byte x = 0;
  while (*s) x ^= (byte)*s++;
  return x;
}

void procesarRadio(char* linea) {
  char* asterisco = strchr(linea, '*');
  if (!asterisco) return;
  *asterisco = 0;
  if (checksum(linea) != (byte)strtol(asterisco + 1, NULL, 16)) return;
  if (strncmp(linea, "C:", 2) != 0) return;
  char* nombre = strchr(linea + 2, ':');
  if (!nombre) return;
  int id = atoi(linea + 2);
  if (id != ultimoComando) {
    ultimoComando = id;
    ejecutarComando(nombre + 1);
  }
  enviarAhora = true;
}

void leerRadio() {
  while (radio.available()) {
    char c = radio.read();
    if (c == '\n' || c == '\r') {
      if (largoRadio > 0) {
        bufRadio[largoRadio] = 0;
        procesarRadio(bufRadio);
        largoRadio = 0;
      }
    } else if (largoRadio < sizeof(bufRadio) - 1) {
      bufRadio[largoRadio++] = c;
    } else {
      largoRadio = 0;
    }
  }
}

void leerUsb() {
  while (Serial.available()) {
    char c = Serial.read();
    if (c == '\n' || c == '\r') {
      if (largoUsb > 0) {
        bufUsb[largoUsb] = 0;
        for (byte i = 0; i < largoUsb; i++) bufUsb[i] = toupper(bufUsb[i]);
        ejecutarComando(bufUsb);
        largoUsb = 0;
      }
    } else if (largoUsb < sizeof(bufUsb) - 1) {
      bufUsb[largoUsb++] = c;
    }
  }
}

void enviarPaquete() {
  contador++;
  char t[8];
  char ha[8];
  if (isnan(temperatura) || isnan(humedadAire)) {
    strcpy(t, "E");
    strcpy(ha, "E");
  } else {
    dtostrf(temperatura, 1, 1, t);
    dtostrf(humedadAire, 1, 1, ha);
  }

  char paquete[64];
  snprintf(paquete, sizeof(paquete), "%lu,%s,%s,%d,%d,%c,%d,%d,%d,%d,%d,%d,%d",
           contador, t, ha, humedadSuelo, adcSuelo, modoAuto ? 'A' : 'M',
           bombaEncendida ? 1 : 0, (int)estado, pulsos, (int)alerta,
           sugerirRiego() ? 1 : 0, umbralBajo(), ultimoComando);
  char fin[5];
  sprintf(fin, "*%02X", checksum(paquete));
  radio.print(paquete);
  radio.println(fin);

  Serial.print("#");
  Serial.print(contador);
  Serial.print(" | T ");
  Serial.print(t);
  Serial.print(" | HA ");
  Serial.print(ha);
  Serial.print(" | Suelo ");
  Serial.print(humedadSuelo);
  Serial.print("% (ADC ");
  Serial.print(adcSuelo);
  Serial.print(") | ");
  Serial.print(modoAuto ? "AUTO" : "MANUAL");
  Serial.print(" | bomba ");
  Serial.print(bombaEncendida ? "ON" : "off");
  Serial.print(" | ");
  Serial.print(NOMBRE_ESTADO[estado]);
  Serial.print(" | ");
  Serial.println(NOMBRE_ALERTA[alerta]);
}

void setup() {
  digitalWrite(PIN_RELE, RELE_ACTIVO_EN_ALTO ? LOW : HIGH);
  pinMode(PIN_RELE, OUTPUT);
  pinMode(PIN_LED, OUTPUT);
  pinMode(PIN_NIVEL, INPUT_PULLUP);
  pinMode(PIN_DHT, INPUT_PULLUP);
  bomba(false);

  Serial.begin(9600);
  radio.begin(9600);
  delay(2000);
  ultimoConAgua = digitalRead(PIN_NIVEL) == NIVEL_CON_AGUA ? millis() : millis() - NIVEL_CONFIRMA_MS;

  Serial.println("AquaUNI - nodo planta listo");
  medir();
  enviarAhora = true;
}

void loop() {
  leerRadio();
  leerUsb();

  if (millis() - ultimaMedida >= INTERVALO_MS) {
    ultimaMedida = millis();
    medir();
    enviarAhora = true;
  }

  controlRiego();

  if (enviarAhora && millis() - ultimoEnvio >= ENVIO_MIN_MS) {
    enviarPaquete();
    ultimoEnvio = millis();
    enviarAhora = false;
  }
}
