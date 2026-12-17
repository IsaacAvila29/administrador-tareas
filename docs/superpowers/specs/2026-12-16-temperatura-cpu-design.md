# Temperatura del CPU — diseño corto

## Intención
Mostrar en Rendimiento → CPU la temperatura actual del procesador, junto a Uso y Velocidad.

## Objetivos / no objetivos
- Objetivo: un número en °C ("Temperatura: 58 °C"), actualizado con cada muestra.
- No objetivo (por ahora): gráfica ni historial de temperatura; temperaturas de GPU, batería o SSD.
- Anti-objetivo: que la app falle o pida permisos de administrador si no puede leer los sensores.

## Restricciones
- Mac con Apple Silicon (M1): no hay API pública con grados; `ProcessInfo.thermalState` solo da niveles.
- Sin root, sin dependencias nuevas.

## Enfoques considerados
1. **Sensores HID privados (IOHIDEventSystemClient)** — elegido. Funciona sin root en M1 (probado: pACC ≈ 55–59 °C).
   Es una API privada y puede romperse con una actualización de macOS → se muestra "—".
2. SMC (AppleSMC, claves Tp0x): más código, y las claves cambian entre modelos de chip.
3. `powermetrics`: requiere sudo. Descartado.
4. `thermalState`: no da grados. Descartado.

## Diseño
- `TaskManagerCore/Temperature.swift`:
  - `cpuTemperature(from readings: [(name: String, celsius: Double)]) -> Double?` (pura y testeable): promedia los
    sensores "pACC MTR"/"eACC MTR"; si no hay ninguno, usa los "PMU tdie". Descarta valores fuera de 1…150 °C.
  - `TemperatureSampler`: lee los sensores HID (usage page 0xff00, usage 5) con símbolos resueltos por `dlsym`;
    si algo falla, devuelve nil.
- `SystemMonitor`: `cpuTemperature: Double?` publicado y leído en cada muestra.
- `CPUDetail`: `StatBlock("Temperatura", "58 °C" | "—")` en la fila de Uso y Velocidad.
- Formato: `formatTemperature(_:)` en Formatting.swift → "58 °C" (redondeado al entero).
