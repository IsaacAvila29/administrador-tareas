# Administrador de tareas (Windows 10) para macOS — Plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** App nativa de macOS que replica el Administrador de tareas de Windows 10 (foco: pestaña Rendimiento) con datos reales del Mac.

**Architecture:** Paquete SwiftPM con dos módulos: `TaskManagerCore` (muestreadores del sistema + lógica pura, testeable) y `TaskManager` (ejecutable SwiftUI con la interfaz estilo Windows 10). Un `SystemMonitor` `@Observable` muestrea en segundo plano cada intervalo y guarda historiales de 60 puntos que dibujan las vistas. Un script empaqueta el binario en `Administrador de tareas.app`.

**Tech Stack:** Swift 6.3 (Command Line Tools, sin Xcode), SwiftUI, AppKit (`NSWindow`), Swift Charts o `Canvas`, Mach/`sysctl`/`libproc`/IOKit/`getifaddrs`, Swift Testing (`import Testing`; XCTest NO está disponible en las CLT).

**Spec:** `docs/superpowers/specs/2026-12-16-administrador-tareas-design.md` (referencia visual: `docs/referencia/win10-rendimiento-cpu.png`)

## Global Constraints

- **Regla de Isaac (CPU):** se escriben los tests en cada tarea, pero **no se corre `swift build` ni `swift test` hasta la Tarea 12**. Solo al final: build, tests del target `TaskManagerCoreTests`, y nada más. Pasar esta regla a cualquier subagente.
- Sin `git push`, sin CI, sin servicios de pago. El repo es local (`git init` en la Tarea 1).
- macOS 14+ como plataforma mínima en `Package.swift` (`.macOS(.v14)`) para `@Observable` y Swift Charts.
- Sin sandbox; sin helper con root. Lo que no se pueda leer se muestra como `—`, nunca se inventa.
- Textos de la UI en español.
- Colores de recurso: CPU `#117DBB`, Memoria `#8B12AE`, Disco `#4DA60C`, Red `#A74F01`, GPU azul claro (`#3A96DD`, decisión del builder).
- Historial: 60 muestras. Intervalos: Alta 0.5 s, Normal 1 s (por defecto), Baja 4 s, Pausada.
- CPU % por proceso = porcentaje de toda la máquina (0–100%, 100% = todos los núcleos lógicos).
- "Handles" se llama "Descriptores". "Abrir Monitor de recursos" abre `/System/Applications/Utilities/Activity Monitor.app`.
- Rendimiento: la app no debe pasar de ~2–3% de CPU en reposo a 1 s.

## Review Focus

1. **Primera muestra / delta cero** (sin muestra previa o ticks sin cambio): CPU, disco y red deben mostrar 0, nunca NaN, negativos ni basura. Tests en las Tareas 2, 4 y 5.
2. **Contadores de red de 32 bits que dan la vuelta** (`if_data.ifi_ibytes` es `UInt32`): la tasa no debe salir negativa ni enorme; se trata el desbordamiento con aritmética modular. Test en la Tarea 4.
3. **Proceso que termina entre listar y leer, o sin permiso** (`proc_pidinfo` devuelve ≤ 0): se omite o se muestra `—`, sin crash. Test en la Tarea 5.
4. **Interfaces o discos que aparecen o desaparecen** (desconectar Ethernet, apagar Wi-Fi, USB): la lista de Rendimiento se actualiza y, si desaparece el recurso seleccionado, la selección vuelve a CPU. Test en la Tarea 7.
5. **Finalizar tarea sobre un proceso ajeno o protegido, o sobre la propia app**: se muestra un error legible (`EPERM` → "Acceso denegado"), sin crash; la propia app pide confirmación. Test en la Tarea 5.

---

## Estructura de archivos

```
Package.swift
Sources/TaskManagerCore/
  Formatting.swift        formateo de bytes, tasas, tiempo activo, porcentajes
  History.swift           RingHistory (60 puntos)
  CPU.swift               CPUTicks, cpuUsage(), CPUSampler, CPUStaticInfo
  Memory.swift            MemoryStats, makeMemoryStats(), MemorySampler
  Disk.swift              DiskCounters, DiskSampler, diskRates()
  Network.swift           InterfaceCounters, NetworkSampler, counterDelta(), networkRates()
  GPU.swift               GPUSampler
  Processes.swift         ProcessSample, ProcessSampler, processCPUPercent(), groupProcesses(), terminate()
  SystemLists.swift       parseLaunchctlList(), StartupItemsReader, UsersReader
  SystemMonitor.swift     @Observable SystemMonitor, RefreshSpeed, ResourceID
Sources/TaskManager/
  TaskManagerApp.swift    @main, AppDelegate, configuración de NSWindow
  Theme.swift             colores, fuentes, bordes Win10
  Chrome/TitleBar.swift   barra de título Windows (ícono, título, min/max/cerrar)
  Chrome/MenuStrip.swift  Archivo / Opciones / Vista
  Chrome/TabStrip.swift   pestañas Win10
  Chrome/Footer.swift     Menos/Más detalles + Abrir Monitor de recursos
  Chrome/MainView.swift   compone todo; alterna vista completa/compacta
  Graphs/UsageGraph.swift gráfica con cuadrícula, línea y relleno
  Graphs/MiniGraph.swift  miniatura del panel izquierdo
  Performance/PerformanceView.swift, ResourceList.swift, CPUDetail.swift,
    MemoryDetail.swift, DiskDetail.swift, NetworkDetail.swift, GPUDetail.swift, StatBlock.swift
  Processes/ProcessesView.swift, CompactView.swift
  Tabs/DetailsView.swift, ServicesView.swift, StartupView.swift, UsersView.swift, AppHistoryView.swift
Resources/Info.plist
scripts/bundle.sh          compila en release y arma "Administrador de tareas.app"
Tests/TaskManagerCoreTests/*.swift
```

---

### Task 1: Paquete, formateo e historial

**Files:**
- Create: `Package.swift`, `.gitignore` (`.build/`, `*.app`), `Sources/TaskManagerCore/Formatting.swift`, `Sources/TaskManagerCore/History.swift`, `Sources/TaskManager/TaskManagerApp.swift` (placeholder `@main` con una ventana vacía)
- Test: `Tests/TaskManagerCoreTests/FormattingTests.swift`, `Tests/TaskManagerCoreTests/HistoryTests.swift`

**Interfaces:**
- Produces:
  - `public func formatBytes(_ bytes: UInt64) -> String` — base 1024, una decimal: `"1.2 GB"`, `"210 MB"`, `"0 B"`.
  - `public func formatBitRate(_ bitsPerSecond: Double) -> String` — estilo Windows: `"0 Kbps"`, `"216 Kbps"`, `"56.0 Kbps"` (< 100 con una decimal), `"1.5 Mbps"`, `"1.2 Gbps"`; base 1000.
  - `public func formatByteRate(_ bytesPerSecond: Double) -> String` — `"0 KB/s"`, `"350 KB/s"`, `"12.4 MB/s"`.
  - `public func formatUptime(_ seconds: TimeInterval) -> String` — `"d:hh:mm:ss"`, ej. `1:22:46:45`; con 0 días `0:01:02:03`.
  - `public struct RingHistory: Sendable { public init(capacity: Int = 60); public mutating func append(_ v: Double); public var values: [Double] }` — `values` siempre tiene `capacity` elementos, rellenando con 0 a la izquierda (la gráfica se llena de derecha a izquierda como en Windows).

- [ ] **Step 1:** `git init` en la raíz del proyecto; crear `.gitignore`.
- [ ] **Step 2:** `Package.swift`: `swift-tools-version: 6.0`, `platforms: [.macOS(.v14)]`, library target `TaskManagerCore`, executable target `TaskManager` (depende de Core; recursos excluidos, el Info.plist lo usa el script), test target `TaskManagerCoreTests`.
- [ ] **Step 3: Escribir tests** (Swift Testing):

```swift
@Test func bytes() {
  #expect(formatBytes(0) == "0 B")
  #expect(formatBytes(220_200_960) == "210 MB")
  #expect(formatBytes(1_288_490_189) == "1.2 GB")
}
@Test func bitRate() {
  #expect(formatBitRate(0) == "0 Kbps")
  #expect(formatBitRate(56_000) == "56.0 Kbps")
  #expect(formatBitRate(216_000) == "216 Kbps")
  #expect(formatBitRate(1_500_000) == "1.5 Mbps")
}
@Test func uptime() {
  #expect(formatUptime(1*86400 + 22*3600 + 46*60 + 45) == "1:22:46:45")
  #expect(formatUptime(3723) == "0:01:02:03")
}
@Test func ringFillsFromRight() {
  var h = RingHistory(capacity: 3); h.append(5)
  #expect(h.values == [0, 0, 5])
  h.append(6); h.append(7); h.append(8)
  #expect(h.values == [6, 7, 8])
}
```

- [ ] **Step 4:** Implementar las funciones y `RingHistory` (buffer circular, sin reasignar en cada append).
- [ ] **Step 5:** Commit: `git add -A && git commit -m "feat: paquete base, formateo e historial"` (no correr build ni tests).

### Task 2: CPU

**Files:**
- Create: `Sources/TaskManagerCore/CPU.swift`
- Test: `Tests/TaskManagerCoreTests/CPUTests.swift`

**Interfaces:**
- Consumes: nada.
- Produces:
  - `public struct CPUTicks: Sendable, Equatable { public var user, system, idle, nice: UInt64 }`
  - `public func cpuUsage(previous: CPUTicks?, current: CPUTicks) -> Double` — 0…100; `previous == nil` o delta total 0 → 0.
  - `public struct CPUSample: Sendable { public var total: Double; public var perCore: [Double] }`
  - `public final class CPUSampler { public init(); public func sample() -> CPUSample }` — `host_processor_info(PROCESSOR_CPU_LOAD_INFO)`, guarda los ticks previos, libera el buffer con `vm_deallocate`. `total` = media de `perCore`.
  - `public struct CPUStaticInfo: Sendable { brand: String; physicalCores: Int; performanceCores: Int; efficiencyCores: Int; logicalCores: Int; sockets: Int; maxFrequencyGHz: Double?; virtualization: Bool; l1Cache: UInt64?; l2Cache: UInt64?; l3Cache: UInt64?; public static func read() -> CPUStaticInfo }`
    - `sysctl`: `machdep.cpu.brand_string`, `hw.physicalcpu`, `hw.logicalcpu`, `hw.perflevel0.logicalcpu`, `hw.perflevel1.logicalcpu`, `hw.packages`, `kern.hv_support`, `hw.perflevel0.l1dcachesize`/`hw.l1dcachesize`, `hw.perflevel0.l2cachesize`/`hw.l2cachesize`, `hw.l3cachesize` (en M1 no existe → `nil`, se muestra `—`).
    - Frecuencia: intentar `hw.cpufrequency_max`; si no existe (Apple Silicon), leer los `voltage-states5-sram` del nodo `pmgr` en IORegistry (frecuencia máxima del cluster P); si falla, `nil`. La "Velocidad" en vivo muestra la máxima con una nota "(máx.)" en el tooltip — decisión del spec.
  - `public func systemUptime() -> TimeInterval` — `kern.boottime`.

- [ ] **Step 1: Escribir tests:**

```swift
@Test func firstSampleIsZero() {
  #expect(cpuUsage(previous: nil, current: .init(user: 10, system: 10, idle: 80, nice: 0)) == 0)
}
@Test func zeroDeltaIsZero() {
  let t = CPUTicks(user: 10, system: 10, idle: 80, nice: 0)
  #expect(cpuUsage(previous: t, current: t) == 0)
}
@Test func usage() {
  let a = CPUTicks(user: 0, system: 0, idle: 0, nice: 0)
  let b = CPUTicks(user: 30, system: 6, idle: 64, nice: 0)
  #expect(cpuUsage(previous: a, current: b) == 36)
}
@Test func staticInfoReadsThisMac() {
  let i = CPUStaticInfo.read()
  #expect(i.logicalCores > 0 && !i.brand.isEmpty)
  #expect(i.performanceCores + i.efficiencyCores == i.logicalCores || i.efficiencyCores == 0)
}
```

- [ ] **Step 2:** Implementar `CPU.swift`.
- [ ] **Step 3:** Commit `feat: muestreo de CPU e info estática`.

### Task 3: Memoria

**Files:**
- Create: `Sources/TaskManagerCore/Memory.swift`
- Test: `Tests/TaskManagerCoreTests/MemoryTests.swift`

**Interfaces:**
- Produces:
  - `public struct VMPages: Sendable { free, active, inactive, speculative, wired, compressed, purgeable, external: UInt64 }` (en páginas)
  - `public struct MemoryStats: Sendable { total, used, available, compressed, wired, cached, free, swapUsed, swapTotal: UInt64; pressurePercent: Double?; public var usedPercent: Double }`
  - `public func makeMemoryStats(pages: VMPages, pageSize: UInt64, total: UInt64, swapUsed: UInt64, swapTotal: UInt64, pressureLevel: Int?) -> MemoryStats`
    - Igual que el Monitor de Actividad: `appMemory = (active + inactive + speculative − purgeable − external)`, `used = appMemory + wired + compressed` (×pageSize), `cached = (purgeable + external) × pageSize`, `available = total − used`, `pressurePercent = 100 − pressureLevel` (`kern.memorystatus_level` = % libre).
  - `public final class MemorySampler { public init(); public func sample() -> MemoryStats }` — `host_statistics64(HOST_VM_INFO64)`, `hw.memsize`, `vm.swapusage` (`xsw_usage`), `kern.memorystatus_level`.

- [ ] **Step 1: Escribir test** con páginas conocidas: `pageSize 16384`, `total 16 GiB`; `active 200_000, inactive 100_000, speculative 10_000, purgeable 5_000, external 50_000, wired 150_000, compressed 120_000`; esperar `used == (255_000 + 150_000 + 120_000) * 16384`, `cached == 55_000 * 16384`, `usedPercent` ≈ `Double(used)/Double(total)*100`, `pressurePercent == 30` con `pressureLevel 70`, y `nil` con `nil`.
- [ ] **Step 2:** Implementar. Evitar underflow (`UInt64`) si `purgeable + external > active + inactive + speculative`: limitar a 0.
- [ ] **Step 3:** Commit `feat: muestreo de memoria`.

### Task 4: Disco, red y GPU

**Files:**
- Create: `Sources/TaskManagerCore/Disk.swift`, `Network.swift`, `GPU.swift`
- Test: `Tests/TaskManagerCoreTests/DiskNetworkTests.swift`

**Interfaces:**
- Produces:
  - `public struct DiskCounters: Sendable { bytesRead, bytesWritten, readTimeNs, writeTimeNs: UInt64 }`
  - `public struct DiskSample: Sendable, Identifiable { id: String /* "disk0" */; index: Int; name: String /* "Disco 0 (Macintosh HD)" */; model: String?; capacity: UInt64; isSSD: Bool; readBps: Double; writeBps: Double; activePercent: Double }`
  - `public func diskRates(previous: DiskCounters?, current: DiskCounters, interval: TimeInterval) -> (readBps: Double, writeBps: Double, activePercent: Double)` — `activePercent = min(100, Δ(readTime+writeTime) / (interval·1e9) · 100)`; sin previa o intervalo ≤ 0 → ceros.
  - `public final class DiskSampler { public init(); public func sample(interval: TimeInterval) -> [DiskSample] }` — IOKit: iterar `IOBlockStorageDriver`, propiedad `Statistics` (`Bytes (Read)`, `Bytes (Write)`, `Total Time (Read)`, `Total Time (Write)`); BSD name, tamaño y modelo del `IOMedia` hijo/`IOBlockStorageDevice` padre (`Device Characteristics` → `Product Name`, `Medium Type`). Solo discos físicos enteros (no particiones). Nombre de volumen principal vía `FileManager.mountedVolumeURLs` cuando sea posible; si no, solo "Disco N".
  - `public struct InterfaceCounters: Sendable { rxBytes: UInt32; txBytes: UInt32 }`
  - `public func counterDelta(previous: UInt32, current: UInt32) -> UInt64` — `current &- previous` (maneja la vuelta de 32 bits).
  - `public struct NetworkSample: Sendable, Identifiable { id: String /* "en0" */; displayName: String /* "Wi-Fi", "Ethernet" */; kind: String; sendBps: Double /* bits/s */; receiveBps: Double; ipv4: String?; ipv6: String? }`
  - `public final class NetworkSampler { public init(); public func sample(interval: TimeInterval) -> [NetworkSample] }` — `getifaddrs`, `AF_LINK` → `if_data`; nombres con `SCNetworkInterfaceCopyAll` (SystemConfiguration). Activa = `IFF_UP && IFF_RUNNING`, no loopback, con dirección IPv4 o IPv6 no link-local, excluyendo `bridge*`, `utun*`, `awdl*`, `llw*`, `anpi*`, `ap*`.
  - `public final class GPUSampler { public init(); public let name: String; public func sample() -> Double? }` — IOKit `IOAccelerator` → `PerformanceStatistics["Device Utilization %"]`; nombre desde `model` del nodo o `"Apple M1"` + " GPU" según `CPUStaticInfo.brand`.

- [ ] **Step 1: Escribir tests:**

```swift
@Test func diskFirstSampleZero() {
  let r = diskRates(previous: nil, current: .init(bytesRead: 10, bytesWritten: 10, readTimeNs: 1, writeTimeNs: 1), interval: 1)
  #expect(r.readBps == 0 && r.writeBps == 0 && r.activePercent == 0)
}
@Test func diskActiveCapsAt100() {
  let a = DiskCounters(bytesRead: 0, bytesWritten: 0, readTimeNs: 0, writeTimeNs: 0)
  let b = DiskCounters(bytesRead: 1_000_000, bytesWritten: 0, readTimeNs: 2_000_000_000, writeTimeNs: 0)
  let r = diskRates(previous: a, current: b, interval: 1)
  #expect(r.readBps == 1_000_000 && r.activePercent == 100)
}
@Test func networkCounterWraps() {
  #expect(counterDelta(previous: UInt32.max - 9, current: 10) == 20)
  #expect(counterDelta(previous: 100, current: 150) == 50)
}
```

- [ ] **Step 2:** Implementar los tres muestreadores (`networkRates` interno: bits/s = delta·8/intervalo; sin previa → 0).
- [ ] **Step 3:** Commit `feat: muestreo de disco, red y GPU`.

### Task 5: Procesos

**Files:**
- Create: `Sources/TaskManagerCore/Processes.swift`
- Test: `Tests/TaskManagerCoreTests/ProcessTests.swift`

**Interfaces:**
- Produces:
  - `public struct ProcessSample: Sendable, Identifiable { id: pid_t; parentPID: pid_t; name: String; user: String; cpuPercent: Double; memoryBytes: UInt64; threads: Int; fileDescriptors: Int?; diskReadBps: Double; diskWriteBps: Double; architecture: String /* "Apple", "Intel" */; isApp: Bool; bundleID: String?; appPID: pid_t? /* app responsable */ }`
  - `public func processCPUPercent(previousCPUTimeNs: UInt64?, currentCPUTimeNs: UInt64, interval: TimeInterval, logicalCores: Int) -> Double` — `Δns / (interval·1e9·logicalCores) · 100`, limitado a 0…100; sin previa → 0.
  - `public final class ProcessSampler { public init(); public func sample(interval: TimeInterval) -> [ProcessSample] }`
    - `proc_listallpids`; por pid `proc_pidinfo(PROC_PIDTASKINFO)` (CPU = `pti_total_user + pti_total_system`, convertidos con `mach_timebase_info`; memoria = `phys_footprint` vía `proc_pid_rusage(RUSAGE_INFO_V4)`, que es lo que usa el Monitor de Actividad; hilos `pti_threadnum`); `PROC_PIDTBSDINFO` para ppid, uid, nombre; disco con `ri_diskio_bytesread/written`. Descriptores: `proc_pidinfo(PROC_PIDLISTFDS)` tamaño / `PROC_PIDLISTFD_SIZE`.
    - Si cualquier llamada devuelve ≤ 0 → para `PROC_PIDTASKINFO` omitir el proceso; para los demás campos dejar `nil`/0.
    - `isApp` y `bundleID` desde `NSWorkspace.shared.runningApplications` con `activationPolicy == .regular`. `appPID`: subir por `parentPID` hasta encontrar un pid de app; si no, buscar el bundle contenedor en la ruta (`proc_pidpath`) — helpers como `…/Safari.app/Contents/…`.
    - `public var totalThreads: Int`, `public var totalDescriptors: Int`, `public var processCount: Int` del último muestreo (para la vista CPU).
  - `public struct ProcessGroup: Sendable, Identifiable { id: pid_t; root: ProcessSample; children: [ProcessSample]; cpuPercent: Double; memoryBytes: UInt64; diskBps: Double }`
  - `public func groupProcesses(_ all: [ProcessSample]) -> (apps: [ProcessGroup], background: [ProcessGroup])` — apps: una por proceso `isApp`, con hijos los de `appPID == root.id`, totales sumados; background: el resto, cada uno su propio grupo sin hijos.
  - `public enum TerminateError: Error, Equatable { case accessDenied, notFound, other(Int32) }`
  - `public func terminate(pid: pid_t, force: Bool) -> Result<Void, TerminateError>` — `kill(pid, force ? SIGKILL : SIGTERM)`; `EPERM` → `.accessDenied`, `ESRCH` → `.notFound`.

- [ ] **Step 1: Escribir tests:**

```swift
@Test func processCPUWholeMachine() {
  // 8 núcleos, 1 s, el proceso usó 2 s de CPU → 25%
  #expect(processCPUPercent(previousCPUTimeNs: 0, currentCPUTimeNs: 2_000_000_000, interval: 1, logicalCores: 8) == 25)
  #expect(processCPUPercent(previousCPUTimeNs: nil, currentCPUTimeNs: 5, interval: 1, logicalCores: 8) == 0)
}
@Test func groupsHelpersUnderApp() {
  let app = ProcessSample.fixture(pid: 10, isApp: true, cpu: 5, mem: 100)
  let helper = ProcessSample.fixture(pid: 11, appPID: 10, cpu: 3, mem: 50)
  let daemon = ProcessSample.fixture(pid: 20, cpu: 1, mem: 10)
  let g = groupProcesses([app, helper, daemon])
  #expect(g.apps.count == 1 && g.apps[0].children.map(\.id) == [11])
  #expect(g.apps[0].cpuPercent == 8 && g.apps[0].memoryBytes == 150)
  #expect(g.background.map(\.id) == [20])
}
@Test func terminateUnknownPID() {
  #expect(terminate(pid: 999_999, force: false) == .failure(.notFound))
}
@Test func terminateRootProcessDenied() {
  #expect(terminate(pid: 1, force: false) == .failure(.accessDenied)) // launchd
}
@Test func samplerSurvivesAndSeesSelf() {
  let s = ProcessSampler(); _ = s.sample(interval: 1)
  #expect(s.sample(interval: 1).contains { $0.id == getpid() })
}
```

  `ProcessSample.fixture(...)` es un helper solo de tests (extensión en el archivo de test) con valores por defecto.
- [ ] **Step 2:** Implementar.
- [ ] **Step 3:** Commit `feat: muestreo y agrupación de procesos`.

### Task 6: Servicios, inicio y usuarios

**Files:**
- Create: `Sources/TaskManagerCore/SystemLists.swift`
- Test: `Tests/TaskManagerCoreTests/SystemListsTests.swift`

**Interfaces:**
- Produces:
  - `public struct ServiceEntry: Sendable, Identifiable { id: String /* label */; pid: Int?; lastExitStatus: Int?; public var status: String /* "En ejecución" si pid, si no "Detenido" */ }`
  - `public func parseLaunchctlList(_ output: String) -> [ServiceEntry]` — formato `PID\tStatus\tLabel`, primera línea es encabezado, `-` → `nil`.
  - `public func readServices() -> [ServiceEntry]` — ejecuta `/bin/launchctl list` con `Process`.
  - `public struct StartupItem: Sendable, Identifiable { id: String /* ruta o nombre */; name: String; kind: String /* "Ítem de inicio de sesión", "Agente de usuario", "Agente del sistema", "Demonio" */; enabled: Bool?; path: String? }`
  - `public func readStartupItems() -> [StartupItem]` — plists de `~/Library/LaunchAgents`, `/Library/LaunchAgents`, `/Library/LaunchDaemons` (`Label`, `Disabled`, `Program`/`ProgramArguments[0]`); ítems de inicio de sesión vía `osascript -e 'tell application "System Events" to get the name of every login item'` (si falla o pide permiso y se niega, se omiten sin error).
  - `public struct UserSession: Sendable, Identifiable { id: String /* usuario */; fullName: String; cpuPercent: Double; memoryBytes: UInt64 }`
  - `public func makeUserSessions(processes: [ProcessSample], loggedIn: [String]) -> [UserSession]` — suma por `user`; `loggedIn` de `who`/`SCDynamicStoreCopyConsoleUser`.

- [ ] **Step 1: Escribir tests:** `parseLaunchctlList("PID\tStatus\tLabel\n123\t0\tcom.apple.a\n-\t78\tcom.b\n")` → dos entradas; la primera `pid == 123, status == "En ejecución"`; la segunda `pid == nil, lastExitStatus == 78, status == "Detenido"`. Entrada vacía o líneas mal formadas → se ignoran. `makeUserSessions` con dos procesos de `isaac` (cpu 2 y 3) → una sesión con `cpuPercent == 5`.
- [ ] **Step 2:** Implementar. Los comandos externos se ejecutan fuera del hilo principal y con timeout de 3 s.
- [ ] **Step 3:** Commit `feat: listas de servicios, inicio y usuarios`.

### Task 7: SystemMonitor

**Files:**
- Create: `Sources/TaskManagerCore/SystemMonitor.swift`
- Test: `Tests/TaskManagerCoreTests/SystemMonitorTests.swift`

**Interfaces:**
- Consumes: todos los muestreadores de las Tareas 2–6.
- Produces:
  - `public enum RefreshSpeed: String, CaseIterable, Sendable { case high, normal, low, paused; public var interval: TimeInterval? /* 0.5, 1, 4, nil */; public var label: String /* "Alta", "Normal", "Baja", "Pausada" */ }`
  - `public enum ResourceID: Hashable, Sendable { case cpu, memory, disk(String), network(String), gpu }`
  - `@MainActor @Observable public final class SystemMonitor` con:
    - `public var speed: RefreshSpeed` (persistido en `UserDefaults`), `public var cpuInfo: CPUStaticInfo`, `public var cpu: CPUSample`, `public var cpuHistory: RingHistory`, `public var coreHistories: [RingHistory]`, `public var memory: MemoryStats`, `public var memoryHistory: RingHistory`, `public var disks: [DiskSample]`, `public var diskHistories: [String: RingHistory]` (tiempo activo), `public var diskTransferHistories: [String: (read: RingHistory, write: RingHistory)]`, `public var networks: [NetworkSample]`, `public var networkHistories: [String: (send: RingHistory, receive: RingHistory)]`, `public var gpuName: String`, `public var gpuUsage: Double?`, `public var gpuHistory: RingHistory`, `public var processes: [ProcessSample]`, `public var processCount, threadCount, descriptorCount: Int`, `public var uptime: TimeInterval`
    - `public var resources: [ResourceID]` — orden fijo: CPU, Memoria, discos por índice, redes, GPU (si `gpuUsage != nil` alguna vez).
    - `public func resolveSelection(_ current: ResourceID) -> ResourceID` — si `current` ya no está en `resources`, devuelve `.cpu`.
    - `public func start()` / `public func stop()` — una `Task` que, mientras `speed.interval != nil`, muestrea en un `actor`/tarea separada (los muestreadores no corren en el hilo principal) y publica en el main actor. Cambiar `speed` reinicia el bucle.
    - `public func refreshNow()` (F5 / Vista → Actualizar ahora).
    - `public func apply(...)` interno que recibe una instantánea y actualiza historiales; inicializa historiales para recursos nuevos y elimina los de recursos que desaparecen.
- La lista de servicios/inicio/usuarios NO se muestrea cada segundo: se lee al abrir esa pestaña y con F5.

- [ ] **Step 1: Escribir tests:** `RefreshSpeed.normal.interval == 1`, `.paused.interval == nil`; con un monitor al que se aplican dos instantáneas sintéticas (la segunda sin la red `en5`), `resources` deja de contener `.network("en5")`, `networkHistories["en5"] == nil` y `resolveSelection(.network("en5")) == .cpu`. Para poder testearlo, `apply(_ snapshot: Snapshot)` y `Snapshot` (struct con los campos muestreados) son `internal` y el test usa `@testable import TaskManagerCore`.
- [ ] **Step 2:** Implementar.
- [ ] **Step 3:** Commit `feat: SystemMonitor con refresco configurable`.

### Task 8: Ventana estilo Windows 10 y empaquetado

**Files:**
- Modify: `Sources/TaskManager/TaskManagerApp.swift`
- Create: `Sources/TaskManager/Theme.swift`, `Chrome/TitleBar.swift`, `Chrome/MenuStrip.swift`, `Chrome/TabStrip.swift`, `Chrome/Footer.swift`, `Chrome/MainView.swift`, `Resources/Info.plist`, `scripts/bundle.sh`

**Interfaces:**
- Consumes: `SystemMonitor`, `RefreshSpeed`.
- Produces:
  - `enum MainTab: String, CaseIterable { case processes = "Procesos", performance = "Rendimiento", appHistory = "Historial de aplicaciones", startup = "Inicio", users = "Usuarios", details = "Detalles", services = "Servicios" }` — pestaña inicial: `.performance`.
  - `enum Theme` con `static let cpu, memory, disk, network, gpu: Color`, `border = Color(white: 0.85)`, `selection = Color(red: 0.8, green: 0.91, blue: 0.99)`, `font(_ size: CGFloat = 12)`.
  - `struct MainView: View` (recibe `SystemMonitor` por `@Environment`) con `@State var compact: Bool` y `@State var tab: MainTab`; cada pestaña se rellena en las Tareas 9–11 (placeholders aquí).

- [ ] **Step 1:** `AppDelegate` (`NSApplicationDelegateAdaptor`) configura la ventana principal: `styleMask` `[.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]`, `titlebarAppearsTransparent = true`, `titleVisibility = .hidden`, ocultar `standardWindowButton(.closeButton/.miniaturizeButton/.zoomButton)`, `isMovableByWindowBackground = false`, tamaño inicial 653×600 (como la captura), mínimo 560×450. Cerrar la última ventana termina la app (`applicationShouldTerminateAfterLastWindowClosed`).
- [ ] **Step 2:** `TitleBar` (altura 30, blanca): ícono de la app 16 pt + "Administrador de tareas" a la izquierda; a la derecha tres botones de 46×30 (glifos `─`, `☐`/`❐`, `✕`; hover gris `#E5E5E5`, cerrar hover rojo `#E81123` con glifo blanco). Acciones: `window.miniaturize`, `window.zoom`, `window.performClose`. Arrastre: un `NSViewRepresentable` en el fondo de la barra que en `mouseDown` llama `window.performDrag(with:)` y en doble clic `window.zoom(nil)`.
- [ ] **Step 3:** `MenuStrip`: "Archivo" (Ejecutar nueva tarea… → `NSOpenPanel` en /Applications y abre la app; Salir), "Opciones" (Siempre visible → `window.level = .floating`; Minimizar al usar), "Vista" (Actualizar ahora F5; Velocidad de actualización ▸ Alta/Normal/Baja/Pausada con check; en Rendimiento: CPU ▸ Gráfica general / Procesadores lógicos). Menús desplegables con `Menu` estilo `.borderlessButton` y fuente de 12 pt. Además, registrar los mismos comandos en la barra de menús de macOS (`.commands`) para Cmd+Q, Cmd+W, F5.
- [ ] **Step 4:** `TabStrip`: pestañas tipo Win10 (pestaña activa blanca unida al contenido, inactivas con fondo `#F0F0F0` y borde fino; 12 pt).
- [ ] **Step 5:** `Footer`: botón circular `⌃` + "Menos detalles" (alterna `compact`; en compacto el botón es `⌄` + "Más detalles"), separador y enlace azul "Abrir Monitor de recursos" (abre el Monitor de Actividad con `NSWorkspace`). En compacto la ventana se redimensiona a 360×420 y vuelve al tamaño previo al salir.
- [ ] **Step 6:** `Info.plist` (`CFBundleName` "Administrador de tareas", `CFBundleIdentifier` `local.isaac.administrador-tareas`, `LSMinimumSystemVersion` 14.0, `CFBundleExecutable` `TaskManager`, `NSHighResolutionCapable`). `scripts/bundle.sh`: `swift build -c release`, crea `build/Administrador de tareas.app/Contents/{MacOS,Resources}`, copia binario y plist, genera `AppIcon.icns` con `sips`/`iconutil` desde un PNG que se dibuja con un pequeño script Swift (ícono tipo monitor con gráfica verde; decisión del builder), firma ad-hoc `codesign -s - --force`.
- [ ] **Step 7:** Commit `feat: ventana estilo Windows 10 y empaquetado`.

### Task 9: Pestaña Rendimiento

**Files:**
- Create: `Sources/TaskManager/Graphs/UsageGraph.swift`, `Graphs/MiniGraph.swift`, `Performance/PerformanceView.swift`, `ResourceList.swift`, `StatBlock.swift`, `CPUDetail.swift`, `MemoryDetail.swift`, `DiskDetail.swift`, `NetworkDetail.swift`, `GPUDetail.swift`

**Interfaces:**
- Consumes: `SystemMonitor` (todos sus campos), `ResourceID`, `resolveSelection`, formatters de la Tarea 1, `Theme`.
- Produces:
  - `struct UsageGraph: View { values: [Double]; secondary: [Double]? /* línea punteada, p. ej. escritura/enviado */; maxValue: Double? /* nil = escala auto */; color: Color }` — fondo blanco, borde de 1 px del color, cuadrícula 10×10 en color con opacidad 0.15, línea de 1 px y relleno con opacidad 0.1. Dibujar con `Canvas` (más barato que Charts para 8+ gráficas a 1 s); escala auto redondea al siguiente 1/2/5×10ⁿ.
  - `struct MiniGraph: View { values: [Double]; color: Color; maxValue: Double? }` — 70×45, mismo estilo sin cuadrícula densa.
  - `struct StatBlock: View { label: String; value: String; large: Bool }` — etiqueta gris 12 pt; valor 22 pt (grande) o 12 pt.
  - `enum CPUGraphMode { case overall, logical }` en `@AppStorage("cpuGraphMode")`.

- [ ] **Step 1:** `ResourceList` (ancho 205, borde derecho): fila = `MiniGraph` + título 15 pt + subtítulo 12 pt; seleccionada con `Theme.selection`. Subtítulos: CPU `"23% 3.20 GHz"`, Memoria `"11.2/16.0 GB (70%)"`, Disco `"Disco 0 (Macintosh HD)"` + `"SSD"` + `"9%"`, Red `"Wi-Fi"` + `"E: 56.0 R: 216 Kbps"`, GPU `"GPU 0"` + `"Apple M1"` + `"12%"`. Selección con `resolveSelection` en cada refresco.
- [ ] **Step 2:** `CPUDetail`: cabecera "CPU" 30 pt + brand a la derecha 16 pt; texto "% de uso en 60 segundos" / "100%"; en modo `logical`, cuadrícula de `UsageGraph` por núcleo (columnas = `ceil(sqrt(n))`, en M1: 4×2); en `overall`, una gráfica. Clic derecho en la zona de gráficas → menú "Cambiar gráfica a ▸ Gráfica general / Procesadores lógicos". Estadísticas izquierda: Uso, Velocidad, Procesos, Hilos, Descriptores, Tiempo activo. Derecha (tabla etiqueta/valor 12 pt): Velocidad máxima, Sockets, Núcleos `"8 (4 rendimiento + 4 eficiencia)"`, Procesadores lógicos, Virtualización `"Habilitado"/"Deshabilitado"`, Caché L1, Caché L2, Caché L3 (`—` si `nil`).
- [ ] **Step 3:** `MemoryDetail`: cabecera "Memoria" + `"16.0 GB"`; `UsageGraph` "Uso de memoria" con máximo = total; barra "Composición de memoria" (segmentos En uso / Comprimida / Cableada / En caché / Libre con tooltip); estadísticas: En uso (comprimida), Disponible, Comprimida, Cableada, En caché, Swap usado, Presión de memoria.
- [ ] **Step 4:** `DiskDetail`: cabecera "Disco N (Volumen)" + modelo; `UsageGraph` "Tiempo activo" 0–100; `UsageGraph` "Velocidad de transferencia de disco" (lectura sólida, escritura punteada, escala auto); estadísticas: Tiempo activo, Velocidad de lectura, Velocidad de escritura, Capacidad, Tipo.
- [ ] **Step 5:** `NetworkDetail`: cabecera con nombre de interfaz + adaptador; `UsageGraph` "Rendimiento" (recibir sólida, enviar punteada, escala auto en bits/s); estadísticas: Enviar, Recibir, Nombre del adaptador, Tipo de conexión, Dirección IPv4, Dirección IPv6.
- [ ] **Step 6:** `GPUDetail`: cabecera "GPU" + nombre; `UsageGraph` uso 0–100; estadística Uso.
- [ ] **Step 7:** `PerformanceView` = `HStack { ResourceList | detalle }`, comparando visualmente con `docs/referencia/win10-rendimiento-cpu.png` (proporciones, posiciones de estadísticas).
- [ ] **Step 8:** Commit `feat: pestaña Rendimiento`.

### Task 10: Procesos y vista compacta

**Files:**
- Create: `Sources/TaskManager/Processes/ProcessesView.swift`, `Processes/CompactView.swift`

**Interfaces:**
- Consumes: `groupProcesses`, `terminate`, `SystemMonitor.processes`, formatters.
- Produces: `struct ProcessesView: View`, `struct CompactView: View`.

- [ ] **Step 1:** `ProcessesView`: cabeceras Win10 con el total arriba de cada columna (`"23%"` CPU, `"70%"` Memoria, `"9%"` Disco, `"0%"` Red — red por proceso no está disponible sin root, la columna se omite) y el nombre abajo; clic ordena (flecha ˄/˅). Secciones "Aplicaciones (N)" y "Procesos en segundo plano (N)". Filas de app expandibles (`DisclosureGroup` o filas propias) con ícono (`NSRunningApplication.icon`) e hijos indentados. Celdas de CPU/Memoria/Disco con fondo amarillo `Color(red: 1, green: 0.96, blue: 0.75)` cuya opacidad crece con el valor (memoria relativa al total; disco relativo a 10 MB/s; CPU relativa a 100). Campo de búsqueda (filtra por nombre, también dentro de grupos).
- [ ] **Step 2:** Botón "Finalizar tarea" abajo a la derecha (y en el menú de clic derecho: Finalizar tarea, Abrir ubicación del archivo → `NSWorkspace.activateFileViewerSelecting`). Flujo: `terminate(force: false)` sobre el grupo (raíz e hijos); si tras 3 s sigue vivo, alerta "La aplicación no responde. ¿Forzar cierre?" → `force: true`. `.accessDenied` → alerta "Acceso denegado". Si el pid es el propio (`getpid()`), pedir confirmación antes.
- [ ] **Step 3:** `CompactView`: lista de solo las apps (ícono + nombre) con "Finalizar tarea" abajo a la derecha; `MainView` la muestra sin pestañas ni menú cuando `compact == true`.
- [ ] **Step 4:** Commit `feat: pestaña Procesos y vista compacta`.

### Task 11: Detalles, Servicios, Inicio, Usuarios, Historial

**Files:**
- Create: `Sources/TaskManager/Tabs/DetailsView.swift`, `ServicesView.swift`, `StartupView.swift`, `UsersView.swift`, `AppHistoryView.swift`

**Interfaces:**
- Consumes: `SystemMonitor.processes`, `readServices()`, `readStartupItems()`, `makeUserSessions`, `terminate`.

- [ ] **Step 1:** `DetailsView`: `Table` con Nombre, PID, Estado, Usuario, CPU (`"03"` como Windows: entero con dos dígitos), Memoria (`"123,456 K"`), Hilos, Descriptores, Arquitectura; ordenable; "Finalizar tarea" igual que en Procesos.
- [ ] **Step 2:** `ServicesView`: `Table` Nombre (label), PID, Estado, Último código de salida; carga en segundo plano al aparecer y con F5; "Cargando…" mientras tanto.
- [ ] **Step 3:** `StartupView`: `Table` Nombre, Tipo, Estado (Habilitado/Deshabilitado/—), Ruta; solo lectura.
- [ ] **Step 4:** `UsersView`: filas por usuario con CPU y Memoria totales.
- [ ] **Step 5:** `AppHistoryView`: tabla vacía con encabezados de Windows (Nombre, Tiempo de CPU, Red…) y mensaje centrado "El historial de aplicaciones no está disponible en macOS."
- [ ] **Step 6:** Conectar todas las pestañas en `MainView`. Commit `feat: pestañas Detalles, Servicios, Inicio, Usuarios e Historial`.

### Task 12: Verificación final (única vez que se compila y se corren tests)

- [ ] **Step 1:** `swift build 2>&1 | tail -30` → `Build complete!` sin errores. Corregir errores de compilación de todas las tareas.
- [ ] **Step 2:** `swift test --filter TaskManagerCoreTests 2>&1 | tail -30` → todos los tests pasan. Corregir fallos.
- [ ] **Step 3:** `scripts/bundle.sh` → existe `build/Administrador de tareas.app`; abrir con `open "build/Administrador de tareas.app"`.
- [ ] **Step 4:** Comprobar con capturas (skill computer-use o `screencapture -l`): la pestaña Rendimiento se parece a la referencia; la barra de título arrastra, maximiza con doble clic, minimiza al Dock, cierra; "Menos detalles" alterna; las cifras de CPU/memoria son coherentes con `top -l 2 -n 0` / `memory_pressure`.
- [ ] **Step 5:** Consumo propio: `ps -o %cpu,rss -p $(pgrep -x TaskManager)` tras 30 s en Rendimiento a velocidad Normal → CPU ≤ ~3%. Si se pasa, reducir trabajo por tick (p. ej. procesos solo cuando la pestaña Procesos/Detalles/Usuarios está visible, o cada 2 ticks).
- [ ] **Step 6:** Commit `chore: verificación final`.
