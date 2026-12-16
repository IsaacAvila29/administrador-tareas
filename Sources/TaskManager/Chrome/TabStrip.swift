import SwiftUI

enum MainTab: String, CaseIterable, Identifiable {
    case processes = "Procesos"
    case performance = "Rendimiento"
    case appHistory = "Historial de aplicaciones"
    case startup = "Inicio"
    case users = "Usuarios"
    case details = "Detalles"
    case services = "Servicios"

    var id: String { rawValue }
}

struct TabStrip: View {
    @Binding var selection: MainTab

    var body: some View {
        HStack(alignment: .bottom, spacing: -1) {
            ForEach(MainTab.allCases) { tab in
                TabButton(title: tab.rawValue, selected: tab == selection) { selection = tab }
                    .zIndex(tab == selection ? 1 : 0)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 6)
        .frame(height: 22, alignment: .bottom)
        .background(alignment: .bottom) { Rectangle().fill(Theme.border).frame(height: 1) }
    }
}

private struct TabButton: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.font(12))
                .foregroundStyle(.black)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 6)
                .frame(height: selected ? 22 : 20)
                .background(selected ? Color.white : (hover ? Theme.hover : Theme.inactiveTab))
                .overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) }
                .overlay(alignment: .leading) { Rectangle().fill(Theme.border).frame(width: 1) }
                .overlay(alignment: .trailing) { Rectangle().fill(Theme.border).frame(width: 1) }
                .overlay(alignment: .bottom) {
                    Rectangle().fill(selected ? Color.white : Theme.border).frame(height: 1)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}
