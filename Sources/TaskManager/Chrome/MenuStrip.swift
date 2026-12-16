import SwiftUI
import TaskManagerCore

struct MenuStrip: View {
    let tab: MainTab
    @Environment(SystemMonitor.self) private var monitor
    @Environment(WindowRef.self) private var window
    @AppStorage("cpuGraphMode") private var cpuGraphMode = CPUGraphMode.logical

    var body: some View {
        @Bindable var monitor = monitor
        @Bindable var window = window
        HStack(spacing: 0) {
            menu("Archivo") {
                Button("Ejecutar nueva tarea") { runNewTask() }
                Divider()
                Button("Salir") { NSApp.terminate(nil) }
            }
            menu("Opciones") {
                Toggle("Siempre visible", isOn: $window.alwaysOnTop)
            }
            menu("Vista") {
                Button("Actualizar ahora") { monitor.refreshNow() }
                Picker("Velocidad de actualización", selection: $monitor.speed) {
                    ForEach(RefreshSpeed.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                if tab == .performance {
                    Divider()
                    Picker("Cambiar gráfica de CPU a", selection: $cpuGraphMode) {
                        Text("Gráfica general").tag(CPUGraphMode.overall)
                        Text("Procesadores lógicos").tag(CPUGraphMode.logical)
                    }
                }
            }
            Spacer()
        }
        .padding(.leading, 4)
        .frame(height: 20)
        .background(Color.white)
    }

    private func menu<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        Menu {
            content()
        } label: {
            Text(title).font(Theme.font(12)).foregroundStyle(.black)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .padding(.horizontal, 6)
    }
}
