# JarBees Mobile Observatory — Propuesta de arquitectura y línea RF (Moto G22)

Este documento registra la propuesta para evolucionar la línea sensorial del
Motorola Moto G22 dentro de **JarbeesMotion** hacia un módulo de observación
científica autónomo (**JarBees Mobile Observatory**), junto con la extensión
radioeléctrica del plan **JSL (`JSL-013` a `JSL-019`)** y su evaluación técnica
de factibilidad sin privilegios de root.

> **Estado**: propuesta arquitectónica en etapa de validación. El inventario
> pasivo base del Moto G22 (`JSL-001`, `JSL-002` y límites `JSL-013` a
> `JSL-018`) ya fue ejecutado y verificado mediante
> [scripts/jsl-hardware-probe.ps1](../scripts/jsl-hardware-probe.ps1) en
> [docs/reports/JSL_001_MOTO_G22_BASELINE.md](./reports/JSL_001_MOTO_G22_BASELINE.md).
> El módulo APK aún no está implementado.

---

## 1. Pruebas pasivas iniciales (`JSL Hardware Probe`)

Con el Moto G22 conectado por USB a la notebook, la primera etapa consiste en
ejecutar pruebas pasivas de hardware, almacenamiento, sensores y capacidades
radioeléctricas sin manipular físicamente el teléfono ni modificar firmware.
La prueba del imán ya cuenta con antecedentes anotados en
[MOTO_G22_SENSOR_TESTING.md](./MOTO_G22_SENSOR_TESTING.md) y no es prioritaria
en esta primera pasada.

La ejecución local se realizará mediante un script reutilizable en PowerShell
(`JSL Hardware Probe`) corrido desde la terminal/IDE local usando `adb.exe`.

| Experimento | Qué se busca verificar | Requiere manipulación | Medio de verificación |
|---|---|---|---|
| Inventario ADB | Hardware, drivers, Android, SELinux y lista de sensores | No | ADB pasivo (`getprop`, `dumpsys`) |
| MicroSD | Presencia, capacidad, formato, espacio e integridad | No | ADB (`sm list-volumes`, `df`) |
| Magnetómetro pasivo | Existencia del sensor, ejes, ruido ambiental y estabilidad | No | Inventario ADB; muestreo 60 s requiere app en Android |
| Acelerómetro | Existencia, resolución y vibraciones ambientales | No | Inventario ADB; muestreo 60 s requiere app en Android |
| Giroscopio | Existencia, ruido y deriva en reposo | No | Inventario ADB; muestreo 60 s requiere app en Android |
| Módem MediaTek | Interfaces y métricas de diagnóstico accesibles sin root | No | ADB (`dumpsys telephony.registry`) / `TelephonyManager` |
| Wi-Fi | Chipset, interfaces y capacidades expuestas por Android | No | ADB pasivo (sin escaneos activos de red) |
| Radio FM | Presencia de hardware/servicios/APIs disponibles | No | ADB (`pm list packages`, dispositivos/servicios) |
| GNSS | Soporte de mediciones crudas (`GnssMeasurementsEvent`) | No | ADB (`dumpsys location`) y prueba bajo demanda |
| Batería | Temperatura, voltaje, corriente y estado de carga | No | ADB (`dumpsys battery`) |
| Modelo de IA pequeño | Capacidad de ejecución autónoma en CPU (TFLite/ONNX) | No | Prueba controlada en fase APK (`JSL-011`) |

> **Nota técnica sobre el muestreo de 60 s por ADB**: `dumpsys sensorservice`
> permite inventariar sensores y ver lecturas recientes solo si existe un
> cliente suscripto; ADB no incluye un muestreador continuo a demanda. Para
> registrar 60 s de reposo a frecuencia controlada (p. ej. 50 Hz) será necesario
> utilizar una app en el teléfono (prototipo APK propio o logger de sensores) y
> recuperar luego el archivo crudo por ADB.

---

## 2. Módulo `JarBees Mobile Observatory`

En lugar de limitar `JarbeesMotion` a su función de control remoto de Windows,
se propone incorporar un módulo de observación científica dentro del mismo
repositorio y empaquetarlo posteriormente como APK autónoma.

### Concepto de interfaz (maqueta ilustrativa, valores simulados)

```text
JARBEES OBSERVATORY
MOTO G22 · MOBILE SCIENTIFIC NODE

[ MAGNETÓMETRO ]      [ ACELERÓMETRO ]      [ RADIO ]
  23.4 µT               9.78 m/s²             RF · Diagnóstico

[ ALMACENAMIENTO ]    [ OBSERVACIÓN ÓPTICA ] [ GNSS ]
  SD · Archivo local    OFF · Captura manual   OFF · Bajo demanda

[ MAGNETIC FIELD · TIME SERIES ]

Navegación:  Monitor  |  Experimentos  |  Archivos  |  JarBees
```

*Los valores mostrados son ilustrativos y no corresponden a mediciones activas.*
Cámara, micrófono y GNSS permanecen apagados (`OFF`) por defecto y solo se
activan bajo solicitud explícita del usuario.

---

## 3. Estrategia PWA vs. APK híbrida (Next.js + Capacitor + Kotlin)

Se propone una arquitectura híbrida que conserve el frontend React/Next.js de
`JarbeesMotion` y sume **Capacitor con plugins nativos Android en Kotlin** para
acceder a sensores y almacenamiento sin reescribir la aplicación web.

| Capacidad | PWA actual | APK con Capacitor + plugins Kotlin |
|---|---|---|
| Interfaz React / Next.js | Sí | Sí |
| Acelerómetro | Limitado | Sí (`SensorManager`) |
| Giroscopio | Limitado | Sí (`SensorManager`) |
| Magnetómetro | Según navegador | Sí, sujeto a hardware verificado |
| Frecuencia de muestreo configurable | Limitada | Mayor control (`HIGH_SAMPLING_RATE_SENSORS` > 200 Hz en Android 12+) |
| Acceso a microSD | Limitado | Sí (SAF y `Context.getExternalFilesDirs(null)`) |
| Información del módem | Muy limitada | Parcial (`TelephonyManager.getAllCellInfo()`) |
| Información GNSS | Limitada | Mayor acceso (`GnssMeasurementsEvent`, bajo demanda) |
| Captura en segundo plano | Restringida | Posible con *Foreground Service* y notificación visible |
| Señales I/Q crudas internas | No | No demostrado (ver sección 5) |

### Consideraciones de integración con el repositorio actual

- [next.config.ts](../next.config.ts) ya genera un export estático
  (`output: 'export'`, `images: { unoptimized: true }`) en `out/`, compatible
  con `webDir: 'out'` en Capacitor.
- En producción `next.config.ts` aplica `basePath: '/JarbeesMotion'` para
  GitHub Pages; el build orientado a Capacitor deberá compilar con
  `NEXT_PUBLIC_BASE_PATH=""` (en Android el origen es `https://localhost/`).
- El módulo `Observatory` debe mantenerse 100 % *client-side* + puente nativo
  Capacitor, sin depender de rutas API de servidor ni de dependencias backend
  presentes en [package.json](../package.json).

---

## 4. Arquitectura autónoma (sin PC ni GPU de casa)

El sistema debe operar completamente desconectado de Internet y del backend de
casa (sin depender de la RTX 5070):

```text
┌──────────────────────────────────────────────────────────┐
│  Moto G22 (Android 12 · Helio G37)                       │
│  SensorManager · GNSS · Telemetría RF · Cámara manual    │
└───────────────────────────┬──────────────────────────────┘
                            ▼
┌──────────────────────────────────────────────────────────┐
│  JarbeesMotion APK (React/Next.js + Capacitor + Kotlin)  │
│  Captura estructurada · Procesamiento local (FFT, stats) │
└───────────────────────────┬──────────────────────────────┘
                            ▼
┌──────────────────────────────────────────────────────────┐
│  MicroSD (datos crudos CSV/binario, metadatos e informes)│
└───────────────────────────┬──────────────────────────────┘
                            ▼ (sincronización diferida)
┌──────────────────────────────────────────────────────────┐
│  JarBees Core (PC de casa · análisis avanzado y modelos) │
└──────────────────────────────────────────────────────────┘
```

El almacenamiento de sesiones de alta frecuencia puede usar
`Context.getExternalFilesDirs(null)` en microSD para escritura directa rápida
(teniendo en cuenta que Android borra ese directorio al desinstalar la app) y
exportación explícita vía *Storage Access Framework* (SAF) para conservar
copias persistentes.

---

## 5. Línea experimental radioeléctrica (`JSL-013` a `JSL-019`)

Extensión del plan JSL orientada a evaluar capacidades RF del MediaTek Helio
G37 (en relación con el proyecto *ESP32 Space Observatory*) y la evolución a
observatorio móvil autónomo.

| ID | Investigación | Factibilidad esperada sin root (Moto G22 / Android 12) | Enfoque recomendado |
|---|---|---|---|
| **JSL-013** | Inventario de chips e interfaces de radio | **Alta** | Verificar por ADB pasivo (`getprop`, `dumpsys`, `/sys`/`/proc` legibles por `shell`). |
| **JSL-014** | Capacidades de diagnóstico MediaTek | **Parcial** | Sin root solo hay telemetría de alto nivel (`TelephonyManager.getAllCellInfo()`: RSRP, RSRQ, RSSI, PCI, EARFCN). Los puertos de diagnóstico de bajo nivel (`/dev/ttyC*`, `MDLogger`) suelen estar bloqueados por SELinux; validar rápido y documentar límite. |
| **JSL-015** | Disponibilidad de CSI Wi-Fi | **No viable sin root** | Las APIs públicas de Android exponen RSSI/canal/velocidad, no CSI PHY por subportadora (requeriría firmware/driver modificado y root, inexistente para Helio G37). Confirmar restricción y cerrar rápido. |
| **JSL-016** | Acceso programático al receptor FM | **Hardware presente, restringido** | Verificado en esta unidad: chip `mt6631`, app `com.ape.fmradio` y `/dev/fm` con propietario `media:media` (`crw-rw----`), inaccesible de forma directa para APKs sin permisos de sistema. |
| **JSL-017** | Mediciones GNSS crudas | **Alta (con matices)** | Android 10+ exige soporte de `GnssMeasurementsEvent` sin root (pseudorange, Doppler, C/N0). En Helio G37 puede faltar fase portadora continua (ADR) o doble banda L1/L5; probar a cielo abierto bajo demanda. |
| **JSL-018** | Factibilidad de acceso a muestras I/Q | **No viable sin root (interno)** | Los módems/Wi-Fi comerciales no exponen I/Q crudos sin root. Documentar la restricción interna y canalizar captura RF/I-Q real vía **USB OTG externo**. |
| **JSL-019** | Observatorio móvil autónomo | **Alta** | Consolidar captura IMU/magnetómetro/GNSS/microSD en APK y evaluar **USB OTG** (soportado por Moto G22) para conectar un **ESP32-C6** o un **RTL-SDR** usando el teléfono como estación de procesamiento y visualización. |

> **Conclusión práctica sobre RF/SDR**: incluso descartando CSI Wi-Fi e I/Q
> internos sin root, el Moto G22 sigue siendo un nodo científico útil por sus
> sensores inerciales/magnéticos, GNSS crudo, microSD y soporte **USB OTG**
> para periféricos RF dedicados (ESP32-C6 o RTL-SDR). En cuanto a IA local
> (`JSL-011`), el Helio G37 (Cortex-A53, 4 GB RAM, PowerVR GE8320) apunta a
> DSP liviano (FFT, umbrales, estadísticas) y modelos pequeños TFLite/ONNX en
> CPU, no a inferencia pesada en WebGPU.

---

## 6. Primera sesión de laboratorio y resguardos operativos

### Checklist inicial (`JSL — Sesión 1` · 7/7 completados ✅)

- [x] Verificar conexión ADB autorizada con el Moto G22 *(sin drivers manuales ni admin)*
- [x] Inventariar sensores y componentes físicos (`JSL-001`, `JSL-013`: `TDK ICM-42607-P` hasta 200/400 Hz, magnetómetro `MTK` 50 Hz, USB OTG confirmado)
- [x] Identificar microSD y verificar almacenamiento disponible (`JSL-002`: `15 GB` libres en `/storage/0000-0000`, `73 GB` libres internos)
- [x] Registrar interfaces y límites de acceso RF/FM/GNSS (`JSL-014` a `JSL-018`: `MEASUREMENTS` GNSS confirmado, FM `mt6631` restringido a `media:media`, CSI/I-Q internos bloqueados por SELinux)
- [x] Medir sensores en reposo durante ~60 s (`MAG-001`: `50,00 Hz`, cuantificación `18,75 nT`, $\sigma = 0,141\,\mu\text{T}$ global / `32–60 nT` en ventanas quietas — [MAG_001_STATIONARY_BASELINE.md](./reports/MAG_001_STATIONARY_BASELINE.md))
- [x] Generar informe sanitizado de capacidades y limitaciones ([JSL_001_MOTO_G22_BASELINE.md](./reports/JSL_001_MOTO_G22_BASELINE.md))
- [x] Diseñar el módulo `Android Observatory` a partir de lo comprobado ([OBSERVATORY_MONITOR_DESIGN.md](./OBSERVATORY_MONITOR_DESIGN.md) y [MAGMAPPER_PLAN.md](./MAGMAPPER_PLAN.md))

### Restricciones en la notebook del trabajo

- **Sin permisos de administrador ni modificación de firmware**: emplear
  *Android Platform-Tools* (`adb.exe`) en formato portable dentro de una
  carpeta de usuario. Si Windows no instala automáticamente el controlador USB
  ADB genérico al habilitar *Depuración USB*, no forzar drivers que requieran
  elevación en el equipo institucional.
- **Sin intervención sobre la red institucional**: no ejecutar escaneos Wi-Fi
  ni consultas de red laboral; mantener cámara, micrófono y ubicación
  desactivados salvo prueba explícita y autorizada.
- **Sanitización obligatoria de informes**: todo volcado generado por el
  `JSL Hardware Probe` (`getprop`, `dumpsys wifi`, `dumpsys telephony`) debe
  enmascarar o excluir **SSID/BSSID, direcciones MAC, IMEI, números de serie,
  operadores/celdas identificatorias y coordenadas** antes de guardarse o
  subirse al repositorio.

---

## Referencias del repositorio

- [Plan MagMapper / MagFinder / MagQuest y batería MAG-001..010](./MAGMAPPER_PLAN.md)
- [Informe MAG-001: caracterización de ruido del magnetómetro](./reports/MAG_001_STATIONARY_BASELINE.md)
- [Diseño del Monitor de Energía, Temperatura y Vibración (FFT 200–400 Hz)](./OBSERVATORY_MONITOR_DESIGN.md)
- [Informe base verificado del Moto G22 (JSL-001..018)](./reports/JSL_001_MOTO_G22_BASELINE.md)
- [Script JSL Hardware Probe](../scripts/jsl-hardware-probe.ps1)
- [Pruebas con Motorola Moto G22 y plan JSL-001..012](./MOTO_G22_SENSOR_TESTING.md)
- [Plan de implementación de JarBees Motion](./implementation_plan.md)
- [Checklist de verificación](../VERIFICATION.md)
