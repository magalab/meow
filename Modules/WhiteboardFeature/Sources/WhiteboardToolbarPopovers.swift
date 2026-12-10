import SwiftUI

struct WhiteboardAlignmentPopover: View {
    @ObservedObject var session: WhiteboardSession

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                alignButton(.left, symbol: "align.horizontal.left", label: "Align Left")
                alignButton(.centerX, symbol: "align.horizontal.center", label: "Align Center")
                alignButton(.right, symbol: "align.horizontal.right", label: "Align Right")
                Divider().frame(height: 18)
                alignButton(.top, symbol: "align.vertical.top", label: "Align Top")
                alignButton(.centerY, symbol: "align.vertical.center", label: "Align Middle")
                alignButton(.bottom, symbol: "align.vertical.bottom", label: "Align Bottom")
            }

            if session.selectedElementIDs.count >= 3 {
                Divider()
                HStack(spacing: 8) {
                    Button {
                        session.distributeSelected(.horizontal)
                    } label: {
                        Label("Distribute H", systemImage: "rectangle.split.3x1")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        session.distributeSelected(.vertical)
                    } label: {
                        Label("Distribute V", systemImage: "rectangle.split.1x2")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .font(.system(size: 12, weight: .medium, design: .rounded))
        .padding(12)
    }

    private func alignButton(_ alignment: WhiteboardAlignment, symbol: String, label: String) -> some View {
        Button {
            session.alignSelected(alignment)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 26, height: 26)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .help(label)
        .accessibilityLabel(label)
    }
}

struct WhiteboardLineRoutingControl: View {
    @Binding var routing: WhiteboardLineRouting

    var body: some View {
        HStack(spacing: 2) {
            routingButton(.straight, symbol: "line.diagonal", label: "Straight")
            routingButton(.curved, symbol: "point.topleft.down.to.point.bottomright.curvepath", label: "Curved")
            routingButton(.elbow, symbol: "arrow.turn.down.right", label: "Elbow")
        }
        .padding(2)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private func routingButton(_ mode: WhiteboardLineRouting, symbol: String, label: String) -> some View {
        Button {
            routing = mode
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .frame(width: 22, height: 20)
                .background(
                    routing == mode ? Color.accentColor.opacity(0.24) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                )
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}
