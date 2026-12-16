import Darwin
import SwiftUI
import TaskManagerCore

struct KillTarget: Equatable {
    var name: String
    var pids: [pid_t]
}

enum KillAlert: Identifiable {
    case denied(String)
    case notResponding(KillTarget)
    case confirmSelf(KillTarget)

    var id: String {
        switch self {
        case .denied(let n): return "denied-\(n)"
        case .notResponding(let t): return "nr-\(t.pids)"
        case .confirmSelf(let t): return "self-\(t.pids)"
        }
    }
}

/// Flujo de "Finalizar tarea": SIGTERM, y si no responde en 3 s, ofrecer forzar.
@MainActor
@Observable
final class TaskKiller {
    var selection: KillTarget?
    var alert: KillAlert?

    func endSelected() {
        guard let t = selection else { return }
        if t.pids.contains(getpid()) {
            alert = .confirmSelf(t)
            return
        }
        end(t, force: false)
    }

    func end(_ t: KillTarget, force: Bool) {
        var denied = false
        for pid in t.pids {
            if case .failure(.accessDenied) = terminate(pid: pid, force: force) { denied = true }
        }
        if denied {
            alert = .denied(t.name)
            return
        }
        selection = nil
        guard !force else { return }
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if t.pids.contains(where: isProcessAlive) { alert = .notResponding(t) }
        }
    }
}

struct KillAlertModifier: ViewModifier {
    @Environment(TaskKiller.self) private var killer

    func body(content: Content) -> some View {
        @Bindable var killer = killer
        content.alert(item: $killer.alert) { alert in
            switch alert {
            case .denied(let name):
                return Alert(title: Text("Acceso denegado"),
                             message: Text("No se pudo finalizar \"\(name)\". macOS no permite cerrar este proceso sin permisos de administrador."),
                             dismissButton: .default(Text("Aceptar")))
            case .notResponding(let t):
                return Alert(title: Text("\"\(t.name)\" no responde"),
                             message: Text("¿Quieres forzar el cierre? Se perderán los cambios no guardados."),
                             primaryButton: .destructive(Text("Forzar cierre")) { killer.end(t, force: true) },
                             secondaryButton: .cancel(Text("Cancelar")))
            case .confirmSelf(let t):
                return Alert(title: Text("¿Cerrar el Administrador de tareas?"),
                             message: Text("Estás a punto de finalizar esta misma aplicación."),
                             primaryButton: .destructive(Text("Finalizar")) { killer.end(t, force: false) },
                             secondaryButton: .cancel(Text("Cancelar")))
            }
        }
    }
}
