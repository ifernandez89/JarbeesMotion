# MAG-001 — Caracterización de ruido estacionario del magnetómetro (Motorola Moto G22)

- **Fecha:** 2026-12-29 (11:52–12:00 UTC-03:00)
- **Dispositivo:** `motorola moto g22` (`hawaiip`, MediaTek `MT6765H`, Android 12, build `STAS32.79-77-28-63-9`)
- **Sensor verificado:** `MTK MAGNETOMETER` (`android.sensor.magnetic_field`, `5–50 Hz`)
- **Herramienta:** `Phyphox` (captura 100 % offline, exportación CSV y transferencia vía `adb pull`) + análisis reproducible con [scripts/mag-001-capture.mjs](../../scripts/mag-001-capture.mjs)
- **Condición ambiental:** oficina en reposo sobre escritorio rodeado de auriculares, monitor, teclado, notebook, cablecanales y otras PCs cercanas (entorno interior con alto gradiente electromagnético/ferromagnético).

---

## 1. Calidad de muestreo y resolución del sensor

| Métrica | Valor medido | Observación |
|---|---:|---|
| Muestras válidas (`MAG-001`) | `2.796` | Captura continua sin pérdidas |
| Duración efectiva | `55,90 s` | `START` a `PAUSE` |
| Frecuencia efectiva ($f_s$) | **`50,00 Hz`** | Coincide exactamente con el máximo del hardware |
| Intervalo $\Delta t$ medio ± $\sigma$ | `20,00 ± 0,03 ms` | Rango `19,79–20,13 ms` (*jitter* `±0,15 %`) |
| Saltos $> 50\,\text{ms}$ | `0` | Reloj de sensor completamente estable |
| Paso mínimo no nulo por eje (LSB) | **`0,01875 µT` (`18,75 nT`)** | Incremento mínimo de cuantificación observado (no equivale a sensibilidad efectiva ni exactitud absoluta) |

---

## 2. Campo magnético en reposo (`MAG-001` · 0–55,9 s)

| Componente | Media ($\mu\text{T}$) | Desv. estándar $\sigma$ ($\mu\text{T}$) | Pico a pico ($\mu\text{T}$) |
|---|---:|---:|---:|
| **Magnitud $|\vec{B}|$ (serie completa)** | **`16,909`** | **`0,1413`** | **`0,8528`** |
| **Magnitud $|\vec{B}|$ (estacionaria `3–53 s`)** | `16,900` | `0,1405` | `0,7684` |
| $B_x$ (`3–53 s`) | `7,641` | `0,1170` | `0,750` |
| $B_y$ (`3–53 s`) | `-15,012` | `0,1326` | `0,731` |
| $B_z$ (`3–53 s`) | `1,346` | `0,1352` | `0,675` |

### Estabilidad temporal, ruido intrínseco y picos
- **Rango observado ($|\vec{B}|$):** `16,4634` a `17,3163 µT` (mediana `16,9236 µT`).
- **Percentiles $|\Delta B|$ respecto a la media:** P95 = `0,3096 µT` · P99 = `0,4104 µT` · máx. absoluto = `0,4456 µT`.
- **Deriva lineal estimada:** `+0,2013 µT/min` (asociada a leves escalones ambientales entre `0–20 s` y `20–55 s`).
- **Ruido observado en ventanas estacionarias de `5 s`** (`10–15 s`, `20–30 s`, `40–45 s`): **$\sigma \approx 0,032\text{–}0,037\,\mu\text{T}$** (`32–37 nT`, pico a pico `0,14–0,18 µT`; aún puede incluir contribuciones ambientales).
- **Excedencias sobre $3\sigma$ / $5\sigma$ durante esta captura:** `17` / **`0`** muestras *(cero excedencias observadas en esta corrida; no constituye todavía una tasa de falsos positivos validada)*.
- **Nota sobre *aliasing* en red eléctrica (`50 Hz`):** al muestrear a `50,00 Hz`, una interferencia de red de `50 Hz` puede plegarse (*aliasing*) como una componente continua o una variación lenta. Una señal aparentemente estable en reposo no garantiza ausencia de interferencia electromagnética.

### Umbrales provisionales de referencia (solo para esta posición/entorno)
- **$3\sigma$ global:** `0,4238 µT`
- **$5\sigma$ global:** **`0,7063 µT`** (`7σ = 0,9888 µT`)
- **Criterio para `MagFinder`:** fijar la referencia $B_0$ antes de buscar (sin recalibración continua durante el barrido, para no absorber anomalías reales) y exigir **persistencia temporal, histéresis y control de movimiento** antes de emitir una alerta.

---

## 3. Captura exploratoria `MAG-002A` (rotación/movimiento en oficina · 56–117,8 s)

En una segunda captura continua sobre el mismo escritorio (`5.891` muestras totales, `117,8 s` a `50,00 Hz`), se rotó/desplazó el teléfono unos segundos, se dejó inmóvil ~40 s y se devolvió a una orientación cercana a la inicial:

| Tramo | Estado | $|\vec{B}|$ media ($\mu\text{T}$) | $\sigma$ ($\mu\text{T}$) | Rumbo aprox. (`Bx, By`) |
|---|---|---:|---:|---:|
| `0–55,9 s` | Posición inicial (`MAG-001`) | `16,91` | `0,14` | `-63°` |
| `60–100 s` | Segunda posición en reposo | **`49,13`** (`+32,22 µT`) | **`0,03–0,06`** | `-66°` |
| `105–117,8 s` | Retorno aproximado | **`13,15`** (`-3,76 µT`) | `0,06` | `-42°` |

### Lectura técnica (distinguiendo medición de hipótesis)
1. **Separación instrumental demostrada:** el salto de `32,22 µT` entre las dos primeras posiciones equivale a **`~228×`** la desviación estándar global de `MAG-001` (`0,1413 µT`), y en la segunda posición el ruido observado en ventanas quietas se mantuvo en `0,03–0,06 µT` (`30–60 nT`). Esto demuestra que el sensor distingue con claridad esos estados instrumentales, aunque **todavía no demuestra de forma aislada la causa exacta del cambio**.
2. **Hipótesis a separar experimentalmente:** la variación observada entre `13,15`, `16,91` y `49,13 µT` puede combinar un gradiente espacial fuerte del escritorio (auriculares, notebook, monitor, cables) con una posible recalibración automática *hard-iron* del driver `MTK` (**hipótesis plausible, aún no demostrada**).
3. **Siguientes pasos:**
   - **`MAG-002B` (prioridad alta):** repetir la rotación `360°` sobre un punto fijo en un **ambiente despejado** (borrando el buffer previo) para aislar el error rotacional del sensor.
   - **`MAG-009` / `MAG-010`:** aprovechar la estabilidad estacionaria observada para evaluar repetibilidad de **huellas magnéticas (*magnetic fingerprinting*)** en 5 puntos conocidos con un clasificador base (distancia euclidiana / k-NN).
