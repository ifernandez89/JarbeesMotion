# JarBees Mobile Observatory — Diseño del Monitor de Energía, Temperatura y Vibración (FFT 200–400 Hz)

**Fecha:** 2026-12-29  
**Estado:** Especificación técnica lista para implementación (completa el ítem 7 de la Sesión 1).  
**Base verificada de hardware:** [docs/reports/JSL_001_MOTO_G22_BASELINE.md](./reports/JSL_001_MOTO_G22_BASELINE.md) (`motorola moto g22` / `hawaiip`, MediaTek `MT6765H`, Android 12 SDK 31, `TDK ICM-42607-P` hasta `400 Hz`, `MTK MAGNETOMETER` `50 Hz`, microSD `/storage/0000-0000` de `15 GB` libres, `USB OTG`).

---

## 1. Propósito práctico (por qué existe este módulo)

Este módulo prioriza **utilidad concreta inmediata sin hardware externo adicional**, dejando la base de adquisición, FFT y almacenamiento en microSD lista para futuros periféricos por USB OTG:

1. **Centinela de energía y temperatura (UPS pasivo para casa / PC):** aprovechar la batería de `5.000 mAh` del Moto G22 enchufado para registrar en la microSD la hora exacta de cada corte y retorno de luz (`AC/USB powered`), su duración, curva de voltaje/carga y evolución térmica del entorno/equipo.
2. **Vibrómetro espectral portátil (FFT hasta `200 Hz` / `12.000 RPM`):** usar el acelerómetro no calibrado (`UNCALI_ACC`, `400 Hz`) para medir picos de vibración, armónicos y resonancias en electrodomésticos, bombas, ventiladores/PC, vehículos o prototipos mecánicos (p. ej. osciladores o micro-turbinas), comparando contra una **firma espectral base** guardada en microSD.
3. **Magnetómetro auxiliar DC / baja frecuencia (`< 20 Hz`):** registro vectorial opcional (`Bx, By, Bz`, `5–50 Hz`) para detección de apertura magnética, blindajes o campos cuasiestáticos, con advertencia explícita en interfaz sobre el *aliasing* en `50 Hz`.

---

## 2. Arquitectura híbrida sobre `JarbeesMotion`

Se conserva el frontend React/Next.js actual sin romper GitHub Pages ni el módulo `/motion`:

```text
┌──────────────────────────────────────────────────────────────────────┐
│  Frontend Next.js (output: 'export' → out/) · Ruta /observatory      │
│  · Panel Energía/Temperatura · Espectro FFT en vivo · Sesiones SD    │
│  · 100 % client-side (sin rutas API Next ni dependencias Nest/Prisma)│
└──────────────────────────────────┬───────────────────────────────────┘
                                   │ Capacitor Bridge (TS ↔ Kotlin)
┌──────────────────────────────────▼───────────────────────────────────┐
│  Android APK (Capacitor 6 + Kotlin · targetSdk 31+)                  │
│  · ObservatorySensorsPlugin.kt                                       │
│  · ObservatoryForegroundService.kt (notificación + PARTIAL_WAKE_LOCK)│
│  · SensorManager (UNCALI_ACC 400 Hz / ACC 200 Hz / MAG 50 Hz)        │
│  · BroadcastReceiver (ACTION_POWER_CONNECTED/DISCONNECTED, BATTERY)  │
│  · FFT Radix-2 (Hanning) + escritor binario buffered en microSD      │
└──────────────────────────────────┬───────────────────────────────────┘
                                   ▼
┌──────────────────────────────────────────────────────────────────────┐
│  MicroSD (/storage/0000-0000) · getExternalFilesDirs(null)[1]        │
│  · Escritura rápida sin overhead SAF + exportación SAF persistente   │
│  · Sincronización posterior hacia JarBees Core (Wi-Fi casa o ADB)    │
└──────────────────────────────────────────────────────────────────────┘
```

### Reglas de compilación en el repositorio actual
- **GitHub Pages (PWA):** mantiene `next.config.ts` con `basePath: '/JarbeesMotion'`. En navegador web (sin Capacitor), `/observatory` muestra modo lectura/importador de sesiones exportadas y aclara que la captura de `400 Hz` y eventos de fondo requieren la APK.
- **Build Android APK:** compila con `NEXT_PUBLIC_BASE_PATH="" npm run build` y sincroniza `out/` con Capacitor (`webDir: 'out'`), manteniendo aislado el flujo de Pages.

---

## 3. Especificación de los modos de operación

### Modo A · Centinela de Energía y Temperatura (24/7 en microSD)
- **Sensores / fuentes:** `ACTION_POWER_CONNECTED`, `ACTION_POWER_DISCONNECTED`, `ACTION_BATTERY_CHANGED` (`level`, `voltage mV`, `temperature °C`, `status`, `plugged`), más `SIGNIFICANT_MOTION` opcional (`wakeUp`).
- **Frecuencia:** basado en eventos de cambio de alimentación + instantánea periódica configurable (por defecto cada `60 s`).
- **Consumo:** mínimo (CPU en suspensión salvo eventos; la pantalla puede permanecer apagada).
- **Eventos generados (`power_events.jsonl`):**
  - `POWER_LOST`: timestamp UTC + monotónico, último voltaje/nivel y temperatura.
  - `POWER_RESTORED`: timestamp UTC + monotónico y `outageDurationMs` calculado.
  - `THERMAL_THRESHOLD`: aviso local cuando la temperatura de batería supera un umbral configurable (p. ej. `40 °C`).

### Modo B · Vibrómetro Espectral FFT (`200–400 Hz`)
- **Sensor principal:** `Sensor.TYPE_ACCELEROMETER_UNCALIBRATED` (`UNCALI_ACC`, verificado hasta `400 Hz` en el Moto G22; fallback automático a `TYPE_ACCELEROMETER` `200 Hz` si un dispositivo no expone `400 Hz`).
- **Permiso Android 12+:** declarar `<uses-permission android:name="android.permission.HIGH_SAMPLING_RATE_SENSORS" />` en `AndroidManifest.xml` (sin este permiso, Android 12 limita las tasas por encima de `200 Hz`).
- **Procesamiento FFT en Kotlin (en hilo dedicado, fuera del UI thread):**
  - Remover componente DC (media móvil de ventana) sobre el eje seleccionado (`X`, `Y`, `Z` o magnitud `|a| - g`).
  - Aplicar **ventana de Hanning** para reducir fuga espectral.
  - **FFT Radix-2** configurable:
    - `N = 1024` a `400 Hz` → resolución `Δf = 0,39 Hz` (`23,4 RPM`), ventana `2,56 s`.
    - `N = 2048` a `400 Hz` → resolución `Δf = 0,195 Hz` (`11,7 RPM`), ventana `5,12 s`.
  - Calcular **frecuencia efectiva real** (`fs_actual`) a partir de `event.timestamp` (nanosegundos monotónicos) en cada ventana; nunca asumir que `fs_actual == 400 Hz` sin medirla.
  - Extraer top-5 picos espectrales (`Hz`, `RPM = Hz * 60`, amplitud `m/s² RMS`, `SNR` respecto al piso de ruido) y emitir resúmenes a la UI a `4–10 Hz` para no saturar el WebView.
- **Comparación con firma base:** guardar cualquier sesión verificada como referencia (`baseline: true`) y superponer su espectro con mediciones futuras para resaltar derivas de frecuencia o aumento de energía RMS por banda.
- **Checklist guiado previo a grabar (en UI):** recordar fijación mecánica rígida (sin apoyos blandos que atenúen frecuencias altas), registrar orientación y punto de apoyo en `manifest.json`.

### Modo C · Magnetómetro auxiliar DC / baja frecuencia (`5–50 Hz`)
- **Sensor:** `Sensor.TYPE_MAGNETIC_FIELD` (`MTK MAGNETOMETER`, verificado `5–50 Hz`).
- **Límite visible en UI:** indicador fijo **`Nyquist 25 Hz · Solo DC / < 20 Hz (aliasing en red 50 Hz)`**.
- **Uso:** detección de apertura magnética (umbral en `µT` con histéresis) o caracterización espacial de campos estáticos/lentos.

---

## 4. Almacenamiento en MicroSD (`/storage/0000-0000`) y formato de datos

### Estrategia de escritura (rendimiento + persistencia)
1. **Grabación activa en microSD sin overhead SAF:** usar el directorio específico de la app en almacenamiento removible (`Context.getExternalFilesDirs(null)` seleccionando el volumen no emulado cuando esté montado en estado `MEDIA_MOUNTED`; fallback a almacenamiento interno si la microSD se extrae). Permite escritura binaria secuencial con `BufferedOutputStream` sin pausas ni permisos interactivos repetidos.
2. **Exportación persistente (SAF):** botón «Exportar sesión a carpeta externa» mediante `ACTION_OPEN_DOCUMENT_TREE` para conservar copias fuera del directorio privado de la app (que Android borra al desinstalarla).
3. **Guarda de espacio libre:** verificar `StatFs` antes y durante la sesión; detener la grabación de forma ordenada si el espacio libre cae por debajo de `500 MB`.

### Estructura de sesión en disco

```text
JarBeesObservatory/
  sessions/
    20261229-143000_vibration/
      manifest.json        # Dispositivo, build, sensor, fs solicitada vs. medida, fijación, notas
      imu_raw.bin          # Registros compactos little-endian de 20 bytes: [int64 ts_ns, float32 x, float32 y, float32 z]
      fft_peaks.jsonl      # Resumen espectral por ventana (ts_ns, fs_actual, rms, topPeaks[])
    20261229-180000_power/
      manifest.json
      power_events.jsonl   # Cortes/retornos de energía, voltaje, nivel, temperatura, movimiento opcional
  baselines/
    lavarropas_centrifugado.json
    pc_gabinete_idle.json
```

### Presupuesto de espacio real en la microSD de `15 GB`
- **Vibración `400 Hz` crudo (`20 bytes/muestra`):** `8.000 B/s` ≈ **`480 KB/min`** ≈ **`28,8 MB/hora`** (`15 GB` alcanzan para más de `500 horas` de vibración cruda a `400 Hz`).
- **Centinela de energía/temperatura (`1 registro/min` + eventos):** **`< 500 KB/mes`**.

---

## 5. Contrato TypeScript del plugin nativo (`ObservatorySensorsPlugin`)

```typescript
export type ObservatoryMode = 'power_monitor' | 'vibration_fft' | 'magnetic_dc';

export interface StartSessionOptions {
  mode: ObservatoryMode;
  label: string;
  mountingNote?: string;
  requestedRateHz?: number;   // 200 | 400 (vibration), 5..50 (magnetic)
  fftSize?: 1024 | 2048;
  thermalAlertC?: number;     // default 40
  storageTarget?: 'microsd' | 'internal';
}

export interface StorageInfo {
  internalFreeBytes: number;
  microSdMounted: boolean;
  microSdPath: string | null;
  microSdFreeBytes: number;
}

export interface FftFrameEvent {
  tsMs: number;
  measuredRateHz: number;
  rms: number;
  peakHz: number;
  peakRpm: number;
  topPeaks: Array<{ hz: number; rpm: number; amp: number }>;
  bins: number[]; // magnitud compactada para renderizar en Canvas 2D
}

export interface ObservatoryBridge {
  getStorageInfo(): Promise<StorageInfo>;
  startSession(opts: StartSessionOptions): Promise<{ sessionId: string; path: string }>;
  stopSession(): Promise<{ sessionId: string; samples: number; durationMs: number; bytesWritten: number }>;
  listSessions(): Promise<Array<{ sessionId: string; mode: ObservatoryMode; startedAt: string; bytes: number }>>;
  exportSessionViaSaf(sessionId: string): Promise<{ exportedUri: string }>;
  addListener(event: 'fftFrame', cb: (frame: FftFrameEvent) => void): Promise<{ remove: () => void }>;
  addListener(event: 'powerEvent', cb: (ev: Record<string, unknown>) => void): Promise<{ remove: () => void }>;
}
```

---

## 6. Pantallas mínimas de `/observatory` (sin relleno)

1. **Monitor (inicio):**
   - Selector de modo: **Energía/Temp**, **Vibrómetro FFT** o **Magnetómetro DC**.
   - Estado de microSD (`15 GB` libres) y batería (`%`, `mV`, `°C`, `AC/USB`).
   - En modo FFT: gráfico espectral Canvas 2D (`0–200 Hz`), lectura grande de pico principal (`Hz` + `RPM`), frecuencia real medida (`fs_actual`) y botón **Fijar como firma base**.
2. **Sesiones:** lista de grabaciones en microSD, duración, tamaño, resumen de cortes o picos dominantes, exportación SAF y futura sincronización con **JarBees Core**.
3. **Configuración / Límites:** umbrales térmicos, tamaño de ventana FFT (`1024`/`2048`) y recordatorio de límites físicos (Nyquist y fijación rígida).

---

## 7. Plan de verificación antes de declarar v1 operativa

1. **Prueba de reposo 60 s (`JSL-001` / `JSL-003`):** grabar 60 s en superficie rígida estable con `UNCALI_ACC` (`400 Hz`) y `MAGNETOMETER` (`50 Hz`), verificando `fs_actual`, jitter de timestamps, cero pérdidas de paquetes y piso de ruido espectral.
2. **Validación de frecuencia conocida:** contrastar el pico FFT contra una fuente mecánica de frecuencia conocida (p. ej. motor/ventilador o vibración de referencia) para verificar exactitud en `Hz` y `RPM`.
3. **Prueba de corte de energía:** desenchufar y volver a enchufar el USB con la pantalla apagada; confirmar que el *Foreground Service* registra `POWER_LOST` y `POWER_RESTORED` en `power_events.jsonl` con duración exacta.
4. **Prueba de autonomía y microSD (`JSL-002` / `JSL-012`):** sesión de 2 horas en modo energía + 15 min continuos a `400 Hz` escribiendo en `/storage/0000-0000`, midiendo temperatura, consumo de batería e integridad de `imu_raw.bin`.
5. **Integración con JarBees Core:** definir posteriormente el endpoint de importación (`POST /api/observatory/sessions`) o lectura directa por ADB para cruzar firmas vibracionales con el banco de conocimiento de JarBees (incluyendo la matriz en `productos_crud_bkd/docs/TESLA_PATENTS_MOTO_G22_MATRIX.md`).
