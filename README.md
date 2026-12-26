# AquaUNI

App Android del sistema de riego automático con telemetría inalámbrica
(Sistemas Digitales · IF 471 · UNI). Manuel Acurio Solar y Zósimo Clemente Barrientos Huamaní.

## Cómo viajan los datos
```
Arduino (sensores, relé, bomba) ──HC-12 433 MHz──> Pico W ──WiFi──> broker.hivemq.com (MQTT) <──> App AquaUNI
```

Temas MQTT (base `uni-if471/riego-4bddc7`):

| Tema | Quién publica | Contenido |
|---|---|---|
| `datos` | Pico W | último paquete de la planta (JSON, retenido) |
| `estado` | Pico W | `online` / `offline` / `sin_nodo` |
| `cmd` | App | `AUTO`, `MANUAL`, `REGAR`, `PARAR` |
| `ack` | Pico W | confirmación de cada comando |
| `historial` | Pico W | humedad, temperatura y humedad del aire cada 5 min (12 h, retenido) |
| `riegos` | Pico W | últimos 40 riegos (hora, modo, pulsos, humedad antes y después) |

## Carpetas
- `lib/`: código de la app (Flutter).
- `pico_w/main.py`: programa de la Raspberry Pi Pico W (MicroPython).
- `.github/workflows/build.yml`: GitHub compila el APK en cada cambio
  (pestaña **Actions** → último run → **AquaUNI-apk**).
