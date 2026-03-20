import SwiftUI

struct InlineToolPill: View {
    let icon: String
    let name: String
    let style: ActivityItem.Style
    @AppStorage("reduce_animations") private var reduceAnimations = false
    @State private var appeared = false

    var body: some View {
        HStack(spacing: 6) {
            Group {
                switch style {
                case .working:
                    ProgressView()
                        .controlSize(.mini)
                case .success:
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.caption)
                case .info:
                    Image(systemName: icon)
                        .foregroundStyle(.secondary)
                        .font(.caption)
                }
            }

            Text(name)
                .font(.caption)
                .foregroundStyle(style == .working ? .primary : .secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background {
            Capsule()
                .fill(pillColor)
        }
        .opacity(appeared ? 1 : 0)
        .offset(x: appeared ? 0 : -20)
        .onAppear {
            if reduceAnimations {
                appeared = true
            } else {
                withAnimation(.spring(duration: 0.35, bounce: 0.3)) {
                    appeared = true
                }
            }
        }
    }

    private var pillColor: Color {
        switch style {
        case .working: return Color.accentColor.opacity(0.1)
        case .success: return Color.green.opacity(0.1)
        case .info: return Color(.systemGray5)
        }
    }
}
