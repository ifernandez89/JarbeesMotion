# JarBees Sensor Learning — pruebas con Motorola Moto G22

Este documento registra el Moto G22 elegido para futuras pruebas de sensores y
conserva las hipótesis y precauciones que deben acompañarlas. Es un plan
experimental: **no afirma que estas pruebas se hayan ejecutado en este
repositorio ni que los resultados históricos se hayan reproducido**.

## Dispositivo y alcance

Las notas previas identifican el teléfono como Motorola Moto G22 (`hawaiip`),
con Android 12, un MediaTek Helio G37, una unidad inercial TDK ICM-42607-P y
un magnetómetro descrito como MTK Magnetic Field. También mencionan USB/ADB y
captura de audio mediante DirectShow en una PC. Son datos de inventario
aportados en esas notas, no una inspección actual del dispositivo; verificar
modelo, variante, sensores, sistema operativo y rutas de acceso con ADB antes
de basar decisiones en ellos.

La documentación existente de JarBees Motion todavía describe pruebas
pendientes con un Moto G(7) Plus. Ese plan corresponde a la verificación del
control remoto y **no demuestra compatibilidad ni resultados de sensores en el
G22**. Este equipo se reserva aquí para la línea de investigación sensorial.

No se encontró una implementación de lectura de sensores en el código de la
PWA durante la preparación de este documento. La disponibilidad de sensores
desde un navegador/PWA, los permisos, la frecuencia efectiva, la ejecución en
segundo plano y el acceso a FM/audio deben comprobarse en el teléfono; no
suponer que el inventario de hardware implica una API utilizable.

## Inventario de trabajo

Los estados siguientes reproducen notas históricas compartidas y no son
resultados verificados en este checkout. Confirmar cada sensor y capacidad
antes de marcarlo como probado.

| Sensor o capacidad | Estado en las notas previas | Qué verificar en el G22 |
|---|---|---|
| Acelerómetro y giroscopio | Calibrados anteriormente | Acceso, ejes, unidades, frecuencia real, ruido y deriva |
| Magnetómetro | Prueba anterior reportada | Acceso XYZ, unidades, orientación, repetibilidad e interferencias |
| Luz ambiental | Prueba anterior reportada | Disponibilidad, unidades, frecuencia y cambios de iluminación |
| Proximidad | Inventariada | Disponibilidad y comportamiento con pantalla/cubierta |
| Cámara | Probada anteriormente | Permisos y captura explícita |
| Micrófono | Evaluar captura autónoma | Permisos, fuente, calidad, consumo y restricciones de fondo |
| GPS | Pendiente | Permiso explícito, precisión y consumo; desactivado por defecto |
| Radio FM | Sintonización anterior reportada | Requiere verificar hardware, auriculares y captura autónoma |
| Wi-Fi | Probado anteriormente | Qué métricas permite consultar Android y bajo qué permisos |
| Batería | Probada anteriormente | Disponibilidad de nivel, carga, temperatura y voltaje |
| Gestos Motorola | Inventariados | Verificar qué gestos expone el sistema y su compatibilidad |
| Bluetooth | Por evaluar | Permisos, límites de descubrimiento y consentimiento |

## Antecedentes que requieren reproducción

Las notas previas reportan, sin datos crudos ni procedimiento reproducible en
este repositorio:

- Magnetómetro: 50 Hz, campo ambiental cercano a 23 µT y pico de 87,5 µT al
  acercar un imán; sin saturación registrada.
- Calibración inercial: 102 muestras de referencia, gravedad de 9,777 m/s²,
  error aproximado de 0,3 %, deriva angular de 0,017°/s y ruido de
  acelerómetro de 0,0127 m/s².
- Pruebas de FM/transcripción y otros sensores mencionadas en el inventario.

No tratar estos valores como especificaciones del fabricante, garantías de
rendimiento ni calibración vigente. Antes de compararlos, registrar método,
duración, orientación, ubicación, herramienta, versión del sistema y datos
crudos. La frecuencia configurada no necesariamente coincide con la frecuencia
efectiva de entrega.

## Línea experimental JSL

**JSL — JarBees Sensor Learning** es una propuesta de experimentos, no una
funcionalidad implementada. Orden sugerido:

| ID | Experimento | Prioridad | Criterio inicial |
|---|---|---|---|
| JSL-001 | Inventario físico y APIs disponibles mediante ADB y Android | Alta | Guardar modelo, versión y lista de sensores reportada |
| JSL-002 | Benchmark de lectura/escritura y capacidad de la microSD | Alta | Medir rendimiento, espacio, errores y temperatura |
| JSL-003 | Captura multisensor sincronizada | Alta | Registrar timestamps, unidades, frecuencia efectiva y pérdidas |
| JSL-004 | Firmas magnéticas con imán/objetos | Alta | Repetir posiciones y orientaciones; cuantificar variabilidad |
| JSL-005 | Gestos personalizados | Alta | Capturar ejemplos etiquetados y medir falsos positivos |
| JSL-006 | Clasificación de actividades | Media | Comparar señales y validar con datos separados de entrenamiento |
| JSL-007 | Vibraciones y anomalías | Media | Fijar el teléfono de forma estable y medir ancho de banda útil |
| JSL-008 | Mapa magnético interior | Media | Evaluar repetibilidad entre recorridos, días y orientaciones |
| JSL-009 | Memoria contextual opt-in | Media | Vincular notas a eventos solo con captura y retención explícitas |
| JSL-010 | Retroalimentación respiratoria experimental | Baja | Evaluar movimiento con el teléfono inmóvil; no es uso clínico |
| JSL-011 | Ejecutar un modelo pequeño en Android | Alta | Medir compatibilidad, latencia, RAM, batería y temperatura |
| JSL-012 | Consumo energético prolongado | Alta | Medir duración, temperatura y pérdidas en una sesión controlada |
| JSL-013 | Inventario de chips e interfaces de radio | Alta | Verificar por ADB pasivo qué expone el sistema en el Helio G37 |
| JSL-014 | Capacidades de diagnóstico MediaTek | Media | Comprobar límites SELinux y métricas accesibles vía `TelephonyManager` |
| JSL-015 | Disponibilidad de CSI Wi-Fi | Baja | Confirmar rápidamente restricción sin root y documentar resultado |
| JSL-016 | Acceso programático al receptor FM | Baja | Verificar presencia de hardware y servicios/APIs FM por ADB |
| JSL-017 | Mediciones GNSS crudas | Alta | Verificar `GnssMeasurementsEvent` bajo demanda y campos soportados |
| JSL-018 | Factibilidad de acceso a muestras I/Q | Baja | Documentar restricción interna sin root y evaluar vía USB OTG |
| JSL-019 | Observatorio móvil autónomo | Alta | Diseñar módulo APK offline (Capacitor + Kotlin + microSD + OTG) |

El detalle de arquitectura del módulo **JarBees Mobile Observatory**, la
evaluación de factibilidad sin root para `JSL-013` a `JSL-019` y los resguardos
para la primera sesión de laboratorio se documentan en
[JARBEES_MOBILE_OBSERVATORY.md](./JARBEES_MOBILE_OBSERVATORY.md).

Las aplicaciones posibles —detección de cambios magnéticos, análisis de
vibraciones, reconocimiento de gestos/actividades y cartografía interior— son
hipótesis. Antes de usarlas para activar acciones, establecer umbrales,
repetibilidad y manejo de falsos positivos; cualquier acción debe seguir siendo
explícita y autorizada. Los sensores por sí solos no identifican de forma
fiable personas, objetos o habitaciones.

## Protocolo mínimo para cada medición

1. Anotar fecha, modelo/variante, Android, aplicación/herramienta, permisos y
   estado de batería.
2. Registrar sensor, unidades, intervalo solicitado y frecuencia **medida**;
   incluir timestamps monotónicos, orientación, ubicación del teléfono y
   condiciones ambientales pertinentes.
3. Repetir la misma captura al menos tres veces, incluyendo una referencia sin
   estímulo y una variación controlada. Conservar los datos crudos y etiquetar
   pérdidas, interrupciones y saturación.
4. Para imanes, variar distancia y orientación por separado; alejar otros
   imanes y componentes metálicos, y repetir en más de una orientación del
   teléfono.
5. Para vibraciones, anotar equipo, estado, punto de apoyo y método de fijación.
   La frecuencia de muestreo y el montaje determinan qué vibraciones se pueden
   analizar; no prometer diagnóstico a partir de una captura exploratoria.
6. Comparar resultados y documentar límites antes de entrenar o desplegar un
   clasificador. Separar datos de entrenamiento y evaluación.

## Almacenamiento: estimaciones, no mediciones

Con una muestra compacta de tres valores de 32 bits y timestamp de 64 bits
(20 bytes), una señal a 50 muestras/s ocupa teóricamente unos 86,4 MB por día
(2,59 GB por 30 días), antes de índices y metadatos. Tres señales de ese tipo,
audio Opus continuo a 24 kbit/s (unos 259 MB/día) y 100 fotos de 3 MB/día
(300 MB) sumarían aproximadamente 818 MB/día o 24,6 GB por 30 días. Son
estimaciones de tráfico sostenido, no una recomendación para registrar todo el
día.

Las notas citan soporte de microSD de hasta 1 TB para el Moto G22 y sugieren
tarjetas de 256 o 512 GB de alta resistencia. Confirmar límite de la variante,
compatibilidad, formato y rendimiento real antes de comprar o depender de una
tarjeta. La RAM y la potencia de cálculo siguen limitadas por el teléfono.
Medir escrituras, espacio y consumo con JSL-002 y JSL-012.

Estructura propuesta, sujeta a las decisiones de implementación:

```text
JarBees/
  models/
  memory/
  sensors/{magnetic,acceleration,gyroscope,environmental}/
  experiments/
  recordings/
  vision/
  knowledge/
  datasets/
  backups/
```

## Privacidad y seguridad

- No grabar audio, vídeo, ubicación ni conversaciones de forma continua o
  implícita. Cada captura debe ser iniciada por el usuario y mostrar su estado.
- Obtener consentimiento de las personas participantes; minimizar datos,
  definir retención y borrado, y evitar subir datos crudos sin autorización.
- Proteger los datos almacenados y las copias de seguridad; no guardar
  credenciales ni datos personales en el repositorio.
- La ubicación, el audio y los sensores no son necesarios para las pruebas
  básicas de magnetómetro o IMU; mantenerlos desactivados si el experimento no
  los requiere.
- La retroalimentación respiratoria es exploratoria y no constituye medición
  médica ni consejo clínico.

## Referencias del repositorio

- [Propuesta JarBees Mobile Observatory y línea RF (JSL-013..019)](./JARBEES_MOBILE_OBSERVATORY.md):
  arquitectura híbrida Capacitor/Kotlin, operación autónoma y factibilidad sin root.
- [Checklist de verificación](../VERIFICATION.md): pruebas pendientes del
  Bridge/PWA y del dispositivo de control remoto.
- [Plan de implementación de Motion](./implementation_plan.md): alcance de
  mouse, teclado y orientación.
