import SwiftUI

struct ThemePreviewView: View {
    @Environment(ThemeManager.self) private var themeManager
    @Environment(\.dismiss) private var dismiss
    @State private var selectedIndex = 0

    private let themes = AppTheme.allThemes

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $selectedIndex) {
                ForEach(Array(themes.enumerated()), id: \.element.id) { index, theme in
                    themePreviewPage(theme: theme)
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            Button {
                themeManager.selectTheme(themes[selectedIndex].id)
                dismiss()
            } label: {
                Text("Select Theme")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(themes[selectedIndex].accentColor)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .padding()
        }
        .navigationTitle("Themes")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if let idx = themes.firstIndex(where: { $0.id == themeManager.currentThemeID }) {
                selectedIndex = idx
            }
        }
    }

    private func themePreviewPage(theme: AppTheme) -> some View {
        VStack(spacing: 0) {
            Text(theme.name)
                .font(.title2.bold())
                .padding(.top, 20)
                .padding(.bottom, 12)

            // Mock chat
            VStack(alignment: .leading, spacing: theme.messageSpacing) {
                // User message
                HStack {
                    Spacer(minLength: 60)
                    Text("What's the weather today?")
                        .font(.system(.body, design: theme.fontDesign))
                        .padding(12)
                        .background(theme.userBubbleColor)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: theme.bubbleRadius))
                }

                // Assistant message
                HStack {
                    Text("It's 72\u{00B0}F and sunny! Perfect day to go outside.")
                        .font(.system(.body, design: theme.fontDesign))
                        .padding(12)
                        .background(theme.bubbleColor)
                        .clipShape(RoundedRectangle(cornerRadius: theme.bubbleRadius))
                    Spacer(minLength: 60)
                }

                // User message
                HStack {
                    Spacer(minLength: 60)
                    Text("Set a reminder to go for a walk")
                        .font(.system(.body, design: theme.fontDesign))
                        .padding(12)
                        .background(theme.userBubbleColor)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: theme.bubbleRadius))
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.bgColor)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .padding(.horizontal)
            .padding(.bottom, 20)

            if theme.id == themeManager.currentThemeID {
                Label("Current Theme", systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
                    .padding(.bottom, 8)
            }
        }
    }
}
