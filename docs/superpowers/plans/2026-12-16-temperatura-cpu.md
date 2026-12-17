# Temperatura del CPU — plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Mostrar "Temperatura: NN °C" en Rendimiento → CPU.

**Architecture:** Lectura de sensores HID privados en `TaskManagerCore` (símbolos por `dlsym`), selección/promedio en
una función pura testeable, publicada por `SystemMonitor` y mostrada como `StatBlock` en `CPUDetail`.

**Tech Stack:** Swift 6 (modo de lenguaje v5), SwiftUI, IOKit, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-16-temperatura-cpu-design.md`

## Global Constraints
- Sin root, sin dependencias nuevas; si no hay lectura → "—", nunca un fallo.
- Según CLAUDE.md: los tests se escriben primero, pero se corren una sola vez al final (solo los archivos tocados + build).

## Review Focus
- Sensores con valores basura (−21 °C, 0, >150) → se descartan (test `ignoresBogusReadings`).
- Mac sin sensores pACC/eACC (Intel o chip nuevo) → usa PMU tdie; si no hay ninguno, nil (tests `fallsBackToPMUDie`, `noSensorsGivesNil`).
- Símbolos HID ausentes en una versión de macOS → `TemperatureSampler.sample()` devuelve nil sin fallar (dlsym opcional).

---

### Task 1: Núcleo de temperatura

**Files:** Create `Sources/TaskManagerCore/Temperature.swift`; Modify `Sources/TaskManagerCore/Formatting.swift`;
Test `Tests/TaskManagerCoreTests/TemperatureTests.swift`

**Produces:** `public struct SensorReading { name: String; celsius: Double }`,
`public func cpuTemperature(from: [SensorReading]) -> Double?`, `public final class TemperatureSampler { func sample() -> Double? }`,
`public func formatTemperature(_: Double?) -> String` ("58 °C", nil → "—").

- [ ] Tests: promedio pACC+eACC = (50+60)/2 = 55; descarta −21.7 y 200; usa "PMU tdie" si no hay ACC; [] → nil;
  `formatTemperature(57.6) == "58 °C"`, `formatTemperature(nil) == "—"`.
- [ ] Implementación (usage page 0xff00, usage 5, tipo de evento 15, campo 15 << 16).

### Task 2: Monitor y vista
**Files:** Modify `SystemMonitor.swift` (Snapshot.cpuTemperature, SamplerEngine, `public private(set) var cpuTemperature: Double?`),
`CPUDetail.swift` (StatBlock "Temperatura" tras "Velocidad"); Test `SystemMonitorTests.swift`: `apply` publica la temperatura.
- [ ] Verificación final: `scripts/test.sh --filter 'TemperatureTests|SystemMonitorTests'`, `swift build`.
- [ ] Commit.
