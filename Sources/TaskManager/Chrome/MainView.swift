import SwiftUI
import TaskManagerCore

struct MainView: View {
    @Environment(WindowRef.self) private var window
    @Environment(TaskKiller.self) private var killer
    @State private var compact = false
    @SceneStorage("tab") private var tab: MainTab = .performance

    var body: some View {
        VStack(spacing: 0) {
            // La barra de título real se dibuja encima (TitleBarHostingView); aquí solo se reserva su espacio.
            Color.white.frame(height: 30)
            if compact {
                Rectangle().fill(Theme.border).frame(height: 1)
                CompactView()
            } else {
                MenuStrip(tab: tab)
                TabStrip(selection: $tab)
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white)
                    .overlay(alignment: .bottom) { Rectangle().fill(Theme.border).frame(height: 1) }
            }
            Footer(compact: $compact, showEndTask: compact || tab == .processes || tab == .details)
        }
        .background(Color.white)
        .ignoresSafeArea()
        .modifier(KillAlertModifier())
        .onChange(of: compact) { _, new in window.setCompact(new) }
        .onChange(of: tab) { _, _ in killer.selection = nil }
    }

    @ViewBuilder private var content: some View {
        switch tab {
        case .processes: ProcessesView()
        case .performance: PerformanceView()
        case .appHistory: AppHistoryView()
        case .startup: StartupView()
        case .users: UsersView()
        case .details: DetailsView()
        case .services: ServicesView()
        }
    }
}
