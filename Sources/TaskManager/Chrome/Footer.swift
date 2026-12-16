import SwiftUI

struct Footer: View {
    @Binding var compact: Bool
    let showEndTask: Bool
    @Environment(TaskKiller.self) private var killer

    var body: some View {
        HStack(spacing: 8) {
            Button {
                compact.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: compact ? "chevron.down" : "chevron.up")
                        .font(.system(size: 9, weight: .semibold))
                        .frame(width: 16, height: 16)
                        .overlay(Circle().stroke(Color(hex: 0x7A7A7A), lineWidth: 1))
                    Text(compact ? "Más detalles" : "Menos detalles")
                        .font(Theme.font(12))
                }
                .foregroundStyle(.black)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !compact {
                Rectangle().fill(Theme.border).frame(width: 1, height: 16)
                Button(action: openActivityMonitor) {
                    HStack(spacing: 4) {
                        Image(systemName: "gauge.with.needle")
                            .font(.system(size: 12))
                            .foregroundStyle(Color(hex: 0x7A5C3A))
                        Text("Abrir Monitor de recursos")
                            .font(Theme.font(12))
                            .foregroundStyle(Theme.link)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { inside in inside ? NSCursor.pointingHand.push() : NSCursor.pop() }
            }

            Spacer()

            if showEndTask {
                WinButton(title: "Finalizar tarea", enabled: killer.selection != nil) { killer.endSelected() }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
        .background(Color.white)
    }
}

/// Botón gris estilo Windows 10.
struct WinButton: View {
    let title: String
    var enabled = true
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.font(12))
                .foregroundStyle(enabled ? Color.black : Color(hex: 0xA0A0A0))
                .padding(.horizontal, 14)
                .frame(minWidth: 88, minHeight: 24)
                .background(hover && enabled ? Color(hex: 0xE5F1FB) : Color(hex: 0xE1E1E1))
                .overlay(Rectangle().stroke(hover && enabled ? Color(hex: 0x0078D7) : Color(hex: 0xADADAD),
                                            lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .onHover { hover = $0 }
    }
}
