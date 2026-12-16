# Administrador de tareas estilo Windows 10 para macOS — Diseño

Fecha: 2026-12-16

## Intención

Captura de referencia: `docs/referencia/win10-rendimiento-cpu.png`.

Isaac encuentra el Monitor de Actividad de macOS feo y no se acostumbra a él. Quiere una app de Mac que se vea y
se use como el **Administrador de tareas de Windows 10 (versión clásica, con pestañas arriba)**, pero mostrando
los datos reales de su Mac. Lo que más le importa es la pestaña **Rendimiento** (referencia: captura de Windows 10
con panel izquierdo de miniaturas CPU / Memoria / Disco / Ethernet y, a la derecha, la vista detallada de CPU con
gráficas por núcleo y estadísticas).

Máquina objetivo: MacBook/Mac con Apple M1 (8 núcleos: 4 de rendimiento + 4 de eficiencia), 16 GB, un disco
interno (disk0), varias interfaces de red (Ethernet en3/en5, Wi-Fi, Thunderbolt Bridge). macOS 27.

## Objetivos

- Réplica visual fiel del Administrador de tareas de Windows 10: barra de menú propia (Archivo, Opciones, Vista)
  dentro de la ventana, fila de pestañas (Procesos, Rendimiento, Historial de aplicaciones, Inicio, Usuarios,
  Detalles, Servicios), fondo blanco, bordes finos grises, tipografía tipo Segoe UI (usar la fuente del sistema
  a tamaño pequeño, ~12 pt), pie con "Menos detalles" y "Abrir Monitor de recursos" (este abre el Monitor de
  Actividad de macOS).
- **Pestaña Rendimiento completa** (prioridad 1):
  - Panel izquierdo con una entrada por recurso, cada una con mini-gráfica en vivo de 60 s y texto resumen:
    - CPU (azul, `#117DBB`): "23% 3.2 GHz".
    - Memoria (morado, `#8B12AE`): "11.2/16.0 GB (70%)".
    - Disco N (verde, `#4DA60C`): una entrada por disco físico; "% de actividad".
    - Red (naranja/café, `#A74F01`): una entrada por interfaz activa (Wi-Fi, Ethernet…); "E: x R: y Kbps".
    - GPU (azul claro): uso de GPU si se puede obtener (IOKit `IOAccelerator` → `PerformanceStatistics`
      "Device Utilization %").
  - Al seleccionar una entrada, el panel derecho muestra la vista detallada al estilo Windows:
    - **CPU**: título "CPU" + nombre del chip ("Apple M1"). Cuadrícula de gráficas, una por núcleo lógico
      (8 → 2 filas × 4), etiqueta "% de uso en 60 segundos" y "100%". Opción (clic derecho / menú Vista) para
      alternar entre "Gráfica general" y "Procesadores lógicos", como en Windows. Estadísticas: Uso, Velocidad,
      Procesos, Hilos, Descriptores (sustituye a "Handles"), Tiempo activo (d:hh:mm:ss); a la derecha: Velocidad
      máxima, Sockets, Núcleos (con desglose P/E), Procesadores lógicos, Virtualización, Cachés L1/L2.
    - **Memoria**: gráfica de uso 60 s, barra "Composición de memoria" (en uso / comprimida / cableada /
      caché / libre), estadísticas: En uso, Disponible, Comprimida, Cableada (wired), Caché de archivos, Swap usado,
      Presión de memoria (%), Velocidad/tipo si se obtiene.
    - **Disco**: gráfica "Tiempo activo" 60 s y gráfica "Velocidad de transferencia" (lectura/escritura);
      estadísticas: Tiempo activo, Velocidad de lectura, Velocidad de escritura, Capacidad, Modelo, Tipo (SSD).
    - **Red**: gráfica de rendimiento (enviado/recibido) con escala automática; estadísticas: Enviar, Recibir,
      nombre del adaptador, tipo de conexión, dirección IPv4/IPv6.
    - **GPU**: gráfica de uso y nombre de la GPU.
  - Actualización cada 1 s (configurable en Opciones/Vista → "Velocidad de actualización": Alta 0.5 s,
    Normal 1 s, Baja 4 s, Pausada), igual que Windows.
- **Pestaña Procesos funcional** (prioridad 2): tabla con Nombre, Estado, CPU %, Memoria, Disco, Red (si es
  viable por proceso; si no, omitir columna), agrupada en "Aplicaciones" y "Procesos en segundo plano", con ícono
  de la app. Ordenar por columna, buscar, botón "Finalizar tarea" (SIGTERM; si no responde, ofrecer forzar con
  SIGKILL). Celdas de CPU/Memoria con fondo amarillo de intensidad proporcional, como Windows.
- Demás pestañas, versión sencilla (prioridad 3):
  - **Detalles**: tabla plana de procesos con PID, Usuario, CPU, Memoria, Hilos, Arquitectura.
  - **Servicios**: lista de servicios de `launchd` (`launchctl list`) con PID y estado.
  - **Inicio**: Ítems de inicio de sesión y LaunchAgents/LaunchDaemons (lectura; sin habilitar/deshabilitar en v1).
  - **Usuarios**: usuario(s) con sesión iniciada y su consumo total de CPU/memoria.
  - **Historial de aplicaciones**: solo visual con un mensaje "No disponible en macOS" en v1.

## No objetivos

- No replicar Windows 11 ni el tema oscuro en v1.
- No firmar/notarizar ni distribuir; es una app personal que se compila localmente.
- No editar elementos de inicio ni servicios en v1 (solo leer).
- No procesos de otros usuarios con privilegios elevados (sin helper con root); lo que no se pueda leer se muestra
  como "—".

## Anti-objetivos (fallaría aunque "funcione")

- Que se parezca al Monitor de Actividad o a una app "macOS genérica" en lugar de a Windows 10.
- Que la app consuma CPU notable (> ~2–3% en reposo a 1 s de refresco) o mucha RAM: un administrador de tareas
  pesado no sirve.
- Datos inventados o que no coincidan razonablemente con el Monitor de Actividad.

## Restricciones

- Solo Command Line Tools (Swift 6.3), sin Xcode. Verificado: `swiftc` compila SwiftUI + Charts + IOKit.
- Proyecto Swift Package Manager (`swift build`), más un script que empaqueta el binario en
  `Administrador de tareas.app` (Info.plist, ícono) para abrirlo desde Finder/Dock.
- Sin sandbox (necesario para leer `proc_pidinfo`, IOKit, `launchctl`).
- Según instrucciones de Isaac: no correr suites completas ni tests tras cada paso; tests escritos durante la
  implementación y ejecutados una vez al final, solo los que cubren lo tocado, más build.

## Enfoques considerados

1. **SwiftUI nativo (elegido).** Datos directo del sistema (Mach `host_processor_info`, `host_statistics64`,
   `sysctl`, `libproc`, IOKit, `getifaddrs`); gráficas con Swift Charts o `Canvas`. Muy ligero; el look de
   Windows 10 se dibuja a mano. Isaac lo eligió con la condición de tener las herramientas instaladas (lo están).
2. Electron/Tauri con UI web: copiar el look es más fácil con CSS, pero Electron es pesado (contradice el
   anti-objetivo) y Tauri necesita Rust y un puente nativo. Isaac lo dejó como plan B (Rust) solo si faltaban
   herramientas.
3. AppKit puro: mismo resultado que SwiftUI con más trabajo. Descartado.

## Arquitectura propuesta

- `Sources/TaskManager/` con capas:
  - **Muestreadores (Samplers)**: `CPUSampler` (ticks por núcleo vía `host_processor_info`, delta entre
    muestras; frecuencia estimada — en Apple Silicon no hay API pública directa: usar frecuencia nominal por
    cluster desde IORegistry `pmgr`/`voltage-states` si está disponible, si no mostrar la máxima conocida),
    `MemorySampler` (`host_statistics64` + `vm.swapusage` + `kern.memorystatus_level`), `DiskSampler` (IOKit
    `IOBlockStorageDriver` → Statistics bytes/tiempo), `NetworkSampler` (`getifaddrs` con `if_data`),
    `GPUSampler` (IOKit `IOAccelerator`), `ProcessSampler` (`proc_listallpids` + `proc_pidinfo`
    `PROC_PIDTASKINFO`, `NSWorkspace.runningApplications` para íconos y separar apps de segundo plano).
  - **Modelo**: un `@Observable` `SystemMonitor` que cada intervalo ejecuta los muestreadores en una tarea de
    fondo y guarda historiales circulares de 60 puntos.
  - **Vistas**: `MainWindow` (menú + pestañas estilo Win10, componentes propios, no `TabView` nativo),
    `PerformanceView` (lista izquierda + detalle), `MiniGraph`, `UsageGraph` (cuadrícula de fondo, línea y
    relleno translúcido del color del recurso), `ProcessesView`, etc.
- Lógica de cálculo (deltas de ticks, porcentajes, formateo de bytes/tiempo) en funciones puras con tests.

## Decisiones de Isaac

- Versión: Windows 10 clásico.
- Foco: pestaña Rendimiento.
- Tecnología: SwiftUI nativo (Rust solo si faltaban herramientas; no faltan).
- Barra de título: copia de la de Windows 10. Ventana sin la barra de macOS (sin botones de colores); barra
  propia blanca con ícono y "Administrador de tareas" a la izquierda y botones Minimizar / Maximizar / Cerrar a la
  derecha (Cerrar se pone rojo al pasar el ratón). Debe seguir funcionando como ventana de Mac: arrastrar desde
  la barra, doble clic para maximizar/restaurar, cambiar tamaño desde los bordes, minimizar al Dock, aparecer en
  Mission Control y Cmd+W / Cmd+Q. Implementación sugerida: `NSWindow` con `styleMask` que conserve
  `.resizable`/`.miniaturizable`, `titlebarAppearsTransparent`, `titleVisibility = .hidden` y los botones
  estándar ocultos, en lugar de una ventana totalmente sin bordes.

## Llamadas propias (puede corregirlas)

- Alcance: Rendimiento completo, Procesos funcional, resto sencillo (propuesto, sin objeción).
- "Handles" → "Descriptores" (suma de descriptores de archivo abiertos).
- Textos de la UI en español.
- "Abrir Monitor de recursos" abre el Monitor de Actividad.
- Velocidad de CPU: si no hay forma fiable sin root, mostrar la frecuencia máxima nominal y dejarlo indicado.
- CPU % por proceso (Procesos, Detalles, Usuarios) al estilo Windows: porcentaje de toda la máquina (0–100%,
  100% = los 8 núcleos), no por núcleo como el Monitor de Actividad (que llega a 800%). El fondo amarillo de las
  celdas escala sobre ese 0–100%.
- Procesos agrupa como Windows: cada app es una fila expandible (▸) con sus subprocesos/helpers (agrupados por
  app responsable: bundle de la app o proceso padre), con CPU y memoria sumadas en la fila de la app.
- "Menos detalles" funciona: cambia a la vista compacta de Windows (solo la lista de apps abiertas y
  "Finalizar tarea") con "Más detalles" para volver.

## Para quien construya

- Detalles exactos de píxeles, espaciado y fuentes, basados en la captura de referencia.
- Elegir Swift Charts vs `Canvas` para las gráficas según rendimiento.
- Diseño del ícono de la app.

## Añadidos pedidos durante la implementación (2026-12-16)

- Disco: porcentaje de almacenamiento ocupado (espacio usado / total de los volúmenes del disco físico, sin contar
  dos veces los volúmenes APFS del mismo contenedor) en el panel izquierdo ("SSD · 96% lleno") y en el detalle
  (barra de almacenamiento, "Almacenamiento usado", "Espacio usado", "Disponible").
- GPU: además del uso, memoria en uso, memoria asignada, uso de renderizado y de tiler (IOAccelerator
  `PerformanceStatistics`).
