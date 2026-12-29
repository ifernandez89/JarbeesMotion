# JSL-001 / JSL-002 / JSL-013..018 — Informe base verificado (Motorola Moto G22)

- **Fecha UTC:** 2026-12-29T13:16:17Z
- **Herramienta:** [scripts/jsl-hardware-probe.ps1](../../scripts/jsl-hardware-probe.ps1) (ADB portable `1.0.41 / 37.0.3`, sin permisos de administrador, sin drivers manuales)
- **Modo:** solo lectura pasivo (sin root, sin activar cámara/micrófono/GPS, sin escaneo Wi-Fi)
- **Sanitización:** número de serie, identificadores personales y timestamps de actividad de red eliminados/enmascarados antes de guardar.

---

## Resumen ejecutivo de capacidades verificadas

| Experimento / Área | Estado verificado sin root | Hallazgo clave en el dispositivo físico |
|---|---|---|
| **JSL-001 · Dispositivo y SoC** | ✅ Verificado | `motorola moto g22` (`hawaiip`), Android 12 (SDK 31, parche `2025-03-05`), MediaTek `MT6765H` (8 núcleos `arm64-v8a`), `3,86 GB` RAM (`1,61 GB` libres), SELinux `Enforcing`. |
| **JSL-001 · Sensores IMU y magnetómetro** | ✅ Verificado | Acelerómetro `TDK ICM-42607-P` (`50–200 Hz`, FIFO `4.500` eventos; `UNCALI_ACC` hasta **`400 Hz`**), giroscopio `TDK ICM-42607-P` (`1–200 Hz`), magnetómetro `MTK` (`5–50 Hz`), luz, proximidad y gestos Motorola. Sin barómetro. |
| **JSL-002 · Almacenamiento y MicroSD** | ✅ Verificado | Interno: `111 GB` (`73 GB` libres). MicroSD montada (`/storage/0000-0000`, `public:179,97`): **`15 GB` total (`15 GB` libres)**. Pendiente benchmark de escritura controlada. |
| **JSL-013 / JSL-019 · USB OTG y plataforma** | ✅ Verificado | `android.hardware.usb.host` confirmado (listo para ESP32-C6 / RTL-SDR vía OTG), BLE y Vulkan activos. |
| **JSL-014 · Módem MediaTek** | 🟡 Parcial (límite confirmado) | Baseband `MOLY.LR12A.R3.MP.V222.P10` (`c6m_1rild`, LTE). Nodos `/dev/ccci_ccb_*` son `radio:radio` con SELinux `Enforcing` → sin root solo telemetría vía `TelephonyManager`. |
| **JSL-015 · Wi-Fi / CSI** | ❌ No viable sin root (confirmado) | Connsys MediaTek `0x6765` (driver `1_0_1`), `wifi.rtt = False`, `/sys/class/net/wlan0/device/uevent` denegado. |
| **JSL-016 · Radio FM** | 🟡 Hardware presente, restringido | Esta variante **sí incluye chip FM (`mt6631`)**, nodo `/dev/fm` y paquete de sistema `com.ape.fmradio`. `/dev/fm` pertenece a `media:media` (`crw-rw----`), por lo que una APK de terceros sin privilegios de sistema no puede abrirlo directamente. |
| **JSL-017 · GNSS crudo** | ✅ Verificado | `GNSS Manager` expone `MEASUREMENTS`, `NAVIGATION_MESSAGES`, `MEASUREMENT_CORRECTIONS`, `SATELLITE_PVT`, `LOS_SATS` y `REFLECTING_PLANE` (`Antenna Infos: null`). Apto para `GnssMeasurementsEvent` bajo demanda. |
| **JSL-018 · Muestras I/Q internas** | ❌ No viable sin root (confirmado) | Sin `/dev/diag*` ni `/dev/emd*`; nodos `/dev/ccci_*` bloqueados para apps y `shell`. Captura RF/SDR viable solo vía **USB OTG externo**. |

---

## 1. Detección USB en Windows (sin drivers manuales)

- `[OK]` **moto g22** (`WPD`) · `USB\VID_0E8D&PID_201D&MI_00`
- `[OK]` **ADB Interface** (`USBDevice`) · `USB\VID_0E8D&PID_201D&MI_01`
- `[OK]` **Dispositivo compuesto USB** (`USB`) · `USB\VID_0E8D&PID_201D\[REDACTED-SERIAL]`

## 2. Dispositivo y sistema (`JSL-001`)

- **Fabricante / Modelo / Código:** `motorola` · `moto g22` (`hawaiip`)
- **SoC / Plataforma:** `Mediatek MT6765H` (`mt6765`) · `arm64-v8a` · `8` núcleos
- **Android:** `12` (SDK `31`, parche `2025-03-05`, build `STAS32.79-77-28-63-9`)
- **SELinux:** `Enforcing`
- **Memoria:** `MemTotal: 3860484 kB` | `MemAvailable: 1614412 kB`
- **Batería en el momento de la medición:** `57 %`, `4027 mV`, `30.2 °C`, `Li-ion`, `USB powered: true`

## 3. Sensores físicos reportados (`dumpsys sensorservice` · 60 entradas)

| Sensor | Detectado | Rango / Detalle clave |
|---|---|---|
| Acelerómetro | Sí | `TDK ICM-42607-P` (`50–200 Hz`, FIFO 4.500) + `UNCALI_ACC` (`1–400 Hz`) |
| Giroscopio | Sí | `TDK ICM-42607-P` (`1–200 Hz`) + `UNCALI_GYRO` (`1–200 Hz`) |
| Magnetómetro | Sí | `MTK MAGNETOMETER` (`5–50 Hz`) |
| Luz ambiental | Sí | `MTK LIGHT` (on-change, `1 Hz`) |
| Proximidad | Sí | `MTK PROXIMITY` (on-change, FIFO 4.500, `wakeUp`) |
| Barómetro | No | No presente |
| Contador / detector de pasos | Sí | `STEP_COUNTER`, `STEP_DETECTOR` (`ACTIVITY_RECOGNITION`) |
| Vector de rotación / orientación | Sí | `ROTATION_VECTOR` (`50 Hz`), `GEOMAGNETIC_ROTATION_VECTOR`, `GRAVITY`, `LINEARACCEL` |
| Gestos Motorola | Sí | `FLIP_TWIST`, `CHOP_CHOP`, `SIGNIFICANT_MOVE`, `WAKE_GESTURE` |

```text
0x00000001) ICM-42607-P  ACCELEROMETER | TDK             | ver: 1 | type: android.sensor.accelerometer(1) | perm: n/a | flags: 0x00000000
continuous | minRate=50.00Hz | maxRate=200.00Hz | FIFO (max,reserved) = (4500, 3000) events | non-wakeUp |
0x00000002) MAGNETOMETER              | MTK             | ver: 1 | type: android.sensor.magnetic_field(2) | perm: n/a | flags: 0x00000000
continuous | minRate=5.00Hz | maxRate=50.00Hz | no batching | non-wakeUp |
0x00000003) ORIENTATION               | MTK             | ver: 1 | type: android.sensor.orientation(3) | perm: n/a | flags: 0x00000000
continuous | minRate=50.00Hz | maxRate=200.00Hz | no batching | non-wakeUp |
0x00000004) ICM-42607-P  GYROSCOPE    | TDK             | ver: 1 | type: android.sensor.gyroscope(4) | perm: n/a | flags: 0x00000000
continuous | minRate=1.00Hz | maxRate=200.00Hz | no batching | non-wakeUp |
0x00000005) LIGHT                     | MTK             | ver: 1 | type: android.sensor.light(5) | perm: n/a | flags: 0x00000002
on-change | minRate=1.00Hz | minDelay=0us | no batching | non-wakeUp |
0x00000008) PROXIMITY                 | MTK             | ver: 1 | type: android.sensor.proximity(8) | perm: n/a | flags: 0x00000003
on-change | minRate=1.00Hz | minDelay=0us | FIFO (max,reserved) = (4500, 100) events | wakeUp |
0x00000009) GRAVITY                   | MTK             | ver: 1 | type: android.sensor.gravity(9) | perm: n/a | flags: 0x00000000
continuous | minRate=50.00Hz | maxRate=100.00Hz | no batching | non-wakeUp |
0x0000000a) LINEARACCEL               | MTK             | ver: 1 | type: android.sensor.linear_acceleration(10) | perm: n/a | flags: 0x00000000
continuous | minRate=50.00Hz | maxRate=100.00Hz | no batching | non-wakeUp |
0x0000000b) ROTATION_VECTOR           | MTK             | ver: 1 | type: android.sensor.rotation_vector(11) | perm: n/a | flags: 0x00000000
continuous | minRate=50.00Hz | maxRate=50.00Hz | no batching | non-wakeUp |
0x0000000f) GAME_ROTATION_VECTOR      | MTK             | ver: 1 | type: android.sensor.game_rotation_vector(15) | perm: n/a | flags: 0x00000000
continuous | minRate=50.00Hz | maxRate=50.00Hz | no batching | non-wakeUp |
0x00000010) UNCALI_GYRO               | MTK             | ver: 1 | type: android.sensor.gyroscope_uncalibrated(16) | perm: n/a | flags: 0x00000000
continuous | minRate=1.00Hz | maxRate=200.00Hz | no batching | non-wakeUp |
0x00000023) UNCALI_ACC                | MTK             | ver: 1 | type: android.sensor.accelerometer_uncalibrated(35) | perm: n/a | flags: 0x00000000
continuous | minRate=1.00Hz | maxRate=400.00Hz | no batching | non-wakeUp |
0x00000049) FLIP_TWIST                | MTK             | ver: 1 | type: android.sensor.flip_twist(65609) | perm: n/a | flags: 0x00000005
0x0000004a) CHOP_CHOP                 | MTK             | ver: 1 | type: android.sensor.chop_chop(65610) | perm: n/a | flags: 0x00000005
0x0000004b) SIGNIFICANT_MOVE          | MTK             | ver: 1 | type: android.sensor.significant_move(65611) | perm: n/a | flags: 0x00000005
```

## 4. Almacenamiento y MicroSD (`JSL-002`)

```text
private mounted null
emulated;0 mounted null
public:179,97 mounted 0000-0000
---
Filesystem           Size Used Avail Use% Mounted on
/dev/block/dm-8      111G  37G   73G  34% /data
/dev/fuse            111G  37G   73G  34% /storage/emulated
/dev/fuse             15G 5.2M   15G   1% /storage/0000-0000
```

## 5. Capacidades de plataforma (`pm list features`)

- `android.hardware.usb.host`: **sí**
- `android.hardware.usb.accessory`: **sí**
- `android.hardware.sensor.accelerometer`: **sí**
- `android.hardware.sensor.gyroscope`: **sí**
- `android.hardware.sensor.compass`: **sí**
- `android.hardware.sensor.barometer`: **no**
- `android.hardware.location.gps`: **sí**
- `android.hardware.wifi`: **sí** · `android.hardware.wifi.rtt`: **no**
- `android.hardware.bluetooth_le`: **sí**
- `android.hardware.vulkan.level`: **sí**

## 6. Subsistema RF, FM, GNSS y límites SELinux (`JSL-014` a `JSL-018`)

- **Módem (`JSL-014`):** `gsm.version.baseband = MOLY.LR12A.R3.MP.V222.P10`, `ro.vendor.mtk_ril_mode = c6m_1rild`, `ro.vendor.mtk_lte_support = 1`.
- **Wi-Fi (`JSL-015`):** Connsys `0x6765`, driver `1_0_1`, `cat /sys/class/net/wlan0/device/uevent` → `Permission denied`.
- **Radio FM (`JSL-016`):** `persist.vendor.connsys.fm_chipid = mt6631`, paquetes `com.ape.fmradio` / `com.ape.fmradiooverlay`, nodo `crw-rw---- 1 media media 490, 0 /dev/fm` (`/dev/radio`: `Permission denied`).
- **GNSS (`JSL-017`):**
  ```text
  GNSS Manager:
    Capabilities: [SCHEDULING MSB MSA MEASUREMENTS NAVIGATION_MESSAGES LOW_POWER_MODE SATELLITE_BLOCKLIST SATELLITE_PVT MEASUREMENT_CORRECTIONS LOS_SATS EXCESS_PATH_LENGTH REFLECTING_PLANE]
    Measurements Provider:
      Antenna Infos: null
  ```
- **Diagnóstico / I-Q internos (`JSL-018`):** `/dev/diag*` y `/dev/emd*` ausentes; nodos `/dev/ccci_ccb_md_monitor`, `/dev/ccci_ccb_dhl`, `/dev/ccci_ccb_meta` y `/dev/ccci_ioctl*` con propietario `radio:radio` (`crw-rw----`) bajo SELinux `Enforcing`.
