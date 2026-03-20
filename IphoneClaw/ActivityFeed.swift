import SwiftUI

struct ActivityItem: Identifiable, Equatable {
    let id = UUID()
    let icon: String
    let text: String
    let style: Style
    let timestamp = Date()

    enum Style: Equatable {
        case working    // Animated spinner, blue tint
        case success    // Checkmark, green tint
        case info       // Info icon, gray tint
    }

    static func == (lhs: ActivityItem, rhs: ActivityItem) -> Bool {
        lhs.id == rhs.id
    }
}

struct ActivityFeed: View {
    let items: [ActivityItem]
    @AppStorage("reduce_animations") private var reduceAnimations = false

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(items) { item in
                    ActivityPill(item: item)
                        .transition(reduceAnimations
                            ? .opacity
                            : .asymmetric(
                                insertion: .move(edge: .leading).combined(with: .opacity),
                                removal: .scale(scale: 0.8).combined(with: .opacity)
                            ))
                }
            }
            .padding(.horizontal)
            .animation(reduceAnimations ? .none : .spring(duration: 0.35, bounce: 0.25), value: items.count)
        }
    }
}

struct ActivityPill: View {
    let item: ActivityItem

    var body: some View {
        HStack(spacing: 8) {
            Group {
                switch item.style {
                case .working:
                    ProgressView()
                        .controlSize(.small)
                case .success:
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.caption)
                case .info:
                    Image(systemName: item.icon)
                        .foregroundStyle(.secondary)
                        .font(.caption)
                }
            }

            Text(item.text)
                .font(.caption)
                .foregroundStyle(item.style == .working ? .primary : .secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background {
            Capsule()
                .fill(backgroundColor)
        }
    }

    private var backgroundColor: Color {
        switch item.style {
        case .working: return Color.accentColor.opacity(0.1)
        case .success: return Color.green.opacity(0.1)
        case .info: return Color(.systemGray5)
        }
    }
}
