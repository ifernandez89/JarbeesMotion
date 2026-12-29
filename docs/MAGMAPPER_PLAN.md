# MagMapper / MagFinder / MagQuest — Plan experimental y arquitectura (Moto G22)

**Fecha:** 2026-12-29  
**Estado:** Plan experimental y especificación validada sobre hardware real ([JSL_001_MOTO_G22_BASELINE.md](./reports/JSL_001_MOTO_G22_BASELINE.md)).  
**Principio rector:** ningún alcance ni precisión de detección se adopta como especificación hasta medirlo empíricamente en el Moto G22 real (`MTK MAGNETOMETER`, `5–50 Hz`).

---

## 1. Marco físico corregido (qué se sabe y qué exige medición)

| Afirmación física / instrumental | Evaluación técnica | Implicación para el diseño |
|---|---|---|
| No es un detector activo de metales (VLF/PI) | **Correcta** | Mide pasivamente el campo magnético estático/baja frecuencia; no induce corrientes parásitas. |
| Detecta perturbaciones de hierro, acero e imanes | **Correcta** | Principal fuente de señal útil en objetos cotidianos y estructuras metálicas. |
| «Solo reacciona a materiales ferromagnéticos» | **Imprecisa** | También detecta campos producidos por **corrientes eléctricas** (cables con corriente DC o baja frecuencia; en AC 50 Hz hay *aliasing* por límite de Nyquist `25 Hz`). |
| Oro / plata / cobre / aluminio «producen 0 µT» | **Imprecisa** | Tienen respuesta diamagnética o paramagnética extremadamente débil, normalmente **por debajo del piso de ruido del MEMS del teléfono** (verificar con controles negativos en `MAG-004`). |
| Decaimiento dipolar $1/r^3$ | **Correcta (aproximación de dipolo)** | Imposibilita prometer profundidades universales; la señal depende de masa, geometría, orientación, magnetización y ruido ambiental. |
| Alcances estimados (estructuras a `0,5–2 m`) | **Hipótesis a validar** | No fijar cifras de alcance hasta completar `MAG-003`, `MAG-005` y `MAG-006`. |
| Campo geomagnético de `23–25 µT` | **Localmente plausible** | Varía por latitud y anomalía local; no generalizar a toda Argentina. Siempre medir $B_0$ local en sitio. |
| Magnitud escalar $|\vec{B}| = \sqrt{B_x^2 + B_y^2 + B_z^2}$ invariante a rotación | **Idealmente correcta** | En sensores reales los sesgos *hard-iron* / *soft-iron* introducen variación residual al rotar; exige validación en `MAG-002`. |
| GPS de `2–4 m` de precisión | **Condicional** | Depende de cielo abierto y geometría satelital. Para superficies pequeñas usar **cuadrícula manual** (`10–20 cm`) sin depender del GPS. |
| Relación con magnetometría arqueológica | **Mismo principio general** | Capacidad instrumental muy inferior a un magnetómetro profesional (resolución `~1 nT`); útil para anomalías fuertes y metodología de adquisición/cartografía. |

> **Advertencia de seguridad obligatoria:** ninguna modalidad de MagFinder / MagMapper debe usarse como instrumento de seguridad para decidir dónde perforar una pared (puede no detectar cables sin corriente, cañerías de cobre/PVC ni otros servicios ocultos).

---

## 2. Arquitectura unificada en `JarbeesMotion` (tres modos, un solo núcleo)

Se implementan tres modos reutilizando el mismo módulo nativo Capacitor/Kotlin y almacenamiento en microSD (`/storage/0000-0000`), evitando repositorios o APKs duplicadas:

1. **MagFinder (Fase 1 — prioridad inmediata):** localizador magnético cercano con lectura de $|\vec{B}|$ y $\Delta B = |\vec{B}| - B_0$, umbral provisional ajustable ($3\sigma / 5\sigma / 7\sigma$ a partir de la $\sigma$ local), **persistencia temporal, histéresis y control de movimiento** antes de emitir alertas, sonido proporcional y vibración. La referencia $B_0$ se fija antes del barrido (sin actualización continua durante la búsqueda, para no absorber anomalías reales). 100 % offline, sin GPS.
2. **MagMapper (Fase 2 — cartografía e interoperabilidad):** registro de anomalías sobre **cuadrícula manual** (`10–20 cm` para áreas chicas) o **GNSS bajo demanda** (para terrenos amplios). Exporta **CSV** y **GeoJSON** (`coordenadas`, `intensidad`, `ΔB`, `incertidumbre / σ`) para visualización en mapa de intensidad y correlación geoespacial.
3. **MagQuest (Fase 3 — exploración lúdica):** modo juego de búsqueda de objetivos magnéticos escondidos con desafíos de localización y puntuación por precisión (reutilizando exactamente el mismo motor de detección).

---

## 3. Integración con `ArcheoScope Origins` y `JarBees Core`

```text
ArcheoScope Origins (indicios remotos satelitales)
                      +
MagMapper en Moto G22 (mediciones locales · cuadrícula / GNSS)
                      │
                      ▼  GeoJSON (coordenadas, intensidad, ΔB, incertidumbre)
             JarBees Core (contraste de hipótesis y memoria experimental)
```

- En terrenos reales, MagMapper aporta una segunda fuente de evidencia local (sin pretender reemplazar magnetómetros geofísicos profesionales) para estudiar anomalías fuertes y practicar el flujo completo de adquisición, grilla, mapa e interpretación.

---

## 4. Batería experimental de validación (`MAG-001` a `MAG-010`)

Ninguna interfaz ni promesa de alcance se da por cerrada sin completar esta secuencia:

| ID | Experimento | Estado / Prioridad | Objetivo y criterio de éxito |
|---|---|---|---|
| **MAG-001** | Teléfono inmóvil durante ~60 s | **Completado** ([informe](./reports/MAG_001_STATIONARY_BASELINE.md)) | Medir $B_0$ medio, $\sigma$ ambiental, $f_s$ efectiva (`50,00 Hz`), cuantificación (`18,75 nT`), estabilidad y umbral provisional. |
| **MAG-002A** | Rotación / desplazamiento en ambiente de oficina | **Exploratorio realizado** | Registrar separación entre estados instrumentales en entorno electromagnéticamente complejo (sin separar aún gradiente de posible recalibración). |
| **MAG-002B** | Rotación `360°` sin desplazamiento en ambiente despejado | **Alta** | Cuantificar variación residual de $|\vec{B}|$ por rotación pura (evaluar calibración *hard/soft-iron*). |
| **MAG-003** | Distancias conocidas a objetos de acero | **Alta** | Regla fija (`2, 5, 10, 20, 30, 50 cm`), ≥ 3 repeticiones; construir curva empírica $\Delta B(r)$ y alcance real. |
| **MAG-004** | Controles negativos (cobre / aluminio) | **Media** | Confirmar ausencia de señal detectable por encima del piso de ruido en las mismas distancias que `MAG-003`. |
| **MAG-005** | Objeto oculto bajo cartón o tierra | **Media** | Medir repetibilidad y error de localización bajo espesores conocidos. |
| **MAG-006** | **Búsqueda a ciegas** *(prueba decisiva)* | **Alta** | Otra persona esconde el objetivo; cuantificar aciertos, error espacial y tasa de falsas alarmas sin sesgo. |
| **MAG-007** | Cuadrícula de terreno (`10–20 cm`) | **Media** | Dos pasadas independientes sobre la misma grilla para verificar reproducibilidad del mapa de intensidad. |
| **MAG-008** | Importación GeoJSON en `ArcheoScope` | **Media** | Validar interoperabilidad de esquema (coordenadas, intensidad, incertidumbre). |
| **MAG-009** | **Repetibilidad de firmas espaciales** (*magnetic fingerprinting*) | **Alta** | Registrar 5 puntos de una superficie (`10 s` por punto) y repetir varias pasadas manteniendo orientación y altura. |
| **MAG-010** | **Reconocimiento de posiciones sin GPS** | **Experimental** | Clasificar los puntos de `MAG-009` usando solo firmas magnéticas con un modelo base simple (**distancia euclidiana / k-NN**), sin redes neuronales iniciales. |

---

## Referencias del repositorio

- [Informe base verificado del Moto G22](./reports/JSL_001_MOTO_G22_BASELINE.md)
- [Diseño del Monitor Energía / Temperatura / Vibración](./OBSERVATORY_MONITOR_DESIGN.md)
- [Propuesta JarBees Mobile Observatory](./JARBEES_MOBILE_OBSERVATORY.md)
- [Script de captura MAG-001 (Phyphox vía ADB)](../scripts/mag-001-capture.mjs)
