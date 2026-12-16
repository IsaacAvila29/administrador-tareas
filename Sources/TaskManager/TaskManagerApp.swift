import AppKit
import SwiftUI
import TaskManagerCore

@main
struct TaskManagerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var monitor = SystemMonitor()
    @State private var window = WindowRef()
    @State private var killer = TaskKiller()

    var body: some Scene {
        Window("Administrador de tareas", id: "main") {
            MainView()
                .environment(monitor)
                .environment(window)
                .environment(killer)
                .background(WindowConfigurator(ref: window))
                .onAppear { monitor.start() }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 653, height: 600)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Ejecutar nueva tarea…") { runNewTask() }
                    .keyboardShortcut("n")
            }
            CommandMenu("Vista") {
                Button("Actualizar ahora") { monitor.refreshNow() }
                    .keyboardShortcut("r")
                Picker("Velocidad de actualización", selection: Bindable(monitor).speed) {
                    ForEach(RefreshSpeed.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

/// Referencia observable a la ventana principal.
@MainActor
@Observable
final class WindowRef {
    weak var window: NSWindow?
    var isZoomed = false
    var savedFrame: NSRect?

    var alwaysOnTop = UserDefaults.standard.bool(forKey: "alwaysOnTop") {
        didSet {
            UserDefaults.standard.set(alwaysOnTop, forKey: "alwaysOnTop")
            window?.level = alwaysOnTop ? .floating : .normal
        }
    }

    func minimize() { window?.miniaturize(nil) }
    func toggleZoom() { window?.zoom(nil); isZoomed = window?.isZoomed ?? false }
    func close() { window?.performClose(nil) }

    func setCompact(_ compact: Bool) {
        guard let w = window else { return }
        if compact {
            savedFrame = w.frame
            var f = w.frame
            f.origin.y += f.height - 420
            f.size = NSSize(width: 360, height: 420)
            w.setFrame(f, display: true, animate: true)
        } else if let s = savedFrame {
            w.setFrame(s, display: true, animate: true)
        }
    }
}

/// Configura la NSWindow: sin botones de macOS, con redimensionado y minimizado al Dock.
struct WindowConfigurator: NSViewRepresentable {
    let ref: WindowRef

    func makeNSView(context: Context) -> NSView {
        let v = ConfigView()
        v.ref = ref
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    final class ConfigView: NSView {
        weak var ref: WindowRef?
        private var observers: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let w = window else { return }
            MainActor.assumeIsolated {
                ref?.window = w
                w.styleMask.insert([.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView])
                w.titlebarAppearsTransparent = true
                w.titleVisibility = .hidden
                w.isMovableByWindowBackground = false
                w.minSize = NSSize(width: 340, height: 400)
                w.backgroundColor = .white
                w.level = (ref?.alwaysOnTop ?? false) ? .floating : .normal
                Self.hideButtons(w)
            }
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = [NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification,
                         NSWindow.didExitFullScreenNotification, NSWindow.didDeminiaturizeNotification]
                .map { name in
                    NotificationCenter.default.addObserver(forName: name, object: w, queue: .main) { [weak self] _ in
                        MainActor.assumeIsolated {
                            Self.hideButtons(w)
                            self?.ref?.isZoomed = w.isZoomed
                        }
                    }
                }
        }

        @MainActor static func hideButtons(_ w: NSWindow) {
            for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                w.standardWindowButton(b)?.isHidden = true
            }
        }
    }
}

@MainActor
func runNewTask() {
    let panel = NSOpenPanel()
    panel.title = "Crear nueva tarea"
    panel.prompt = "Abrir"
    panel.directoryURL = URL(fileURLWithPath: "/Applications")
    panel.allowedContentTypes = [.application, .unixExecutable]
    panel.canChooseDirectories = false
    if panel.runModal() == .OK, let url = panel.url {
        NSWorkspace.shared.openApplication(at: url, configuration: .init()) { _, _ in }
    }
}

@MainActor
func openActivityMonitor() {
    let url = URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")
    NSWorkspace.shared.openApplication(at: url, configuration: .init()) { _, _ in }
}
