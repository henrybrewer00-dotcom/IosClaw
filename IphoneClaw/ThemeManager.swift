import SwiftUI
import Observation

struct AppTheme: Identifiable, Equatable {
    let id: String
    let name: String
    let accentColor: Color
    let userBubbleColor: Color
    let bubbleColor: Color
    let bgColor: Color
    let fontDesign: Font.Design
    let bubbleRadius: CGFloat
    let messageSpacing: CGFloat

    static let allThemes: [AppTheme] = [
        AppTheme(
            id: "default",
            name: "Default",
            accentColor: .blue,
            userBubbleColor: .blue,
            bubbleColor: Color(.systemGray6),
            bgColor: Color(.systemBackground),
            fontDesign: .default,
            bubbleRadius: 18,
            messageSpacing: 16
        ),
        AppTheme(
            id: "midnight",
            name: "Midnight",
            accentColor: .purple,
            userBubbleColor: Color(red: 0.5, green: 0.3, blue: 0.9),
            bubbleColor: Color(white: 0.15),
            bgColor: Color(red: 0.05, green: 0.02, blue: 0.12),
            fontDesign: .default,
            bubbleRadius: 20,
            messageSpacing: 14
        ),
        AppTheme(
            id: "ocean",
            name: "Ocean",
            accentColor: .cyan,
            userBubbleColor: Color(red: 0.0, green: 0.6, blue: 0.7),
            bubbleColor: Color(red: 0.1, green: 0.2, blue: 0.25),
            bgColor: Color(red: 0.04, green: 0.1, blue: 0.14),
            fontDesign: .rounded,
            bubbleRadius: 24,
            messageSpacing: 18
        ),
        AppTheme(
            id: "forest",
            name: "Forest",
            accentColor: .green,
            userBubbleColor: Color(red: 0.2, green: 0.6, blue: 0.3),
            bubbleColor: Color(red: 0.12, green: 0.18, blue: 0.12),
            bgColor: Color(red: 0.05, green: 0.08, blue: 0.05),
            fontDesign: .default,
            bubbleRadius: 16,
            messageSpacing: 14
        ),
        AppTheme(
            id: "sunset",
            name: "Sunset",
            accentColor: .orange,
            userBubbleColor: Color(red: 0.9, green: 0.45, blue: 0.2),
            bubbleColor: Color(red: 0.2, green: 0.12, blue: 0.08),
            bgColor: Color(red: 0.1, green: 0.06, blue: 0.04),
            fontDesign: .serif,
            bubbleRadius: 14,
            messageSpacing: 16
        ),
        AppTheme(
            id: "minimal",
            name: "Minimal",
            accentColor: .gray,
            userBubbleColor: Color(.systemGray3),
            bubbleColor: Color(.systemGray6),
            bgColor: Color(.systemBackground),
            fontDesign: .monospaced,
            bubbleRadius: 8,
            messageSpacing: 12
        )
    ]
}

@Observable
final class ThemeManager {
    var currentThemeID: String {
        didSet { UserDefaults.standard.set(currentThemeID, forKey: "app_theme_id") }
    }

    var currentTheme: AppTheme {
        AppTheme.allThemes.first { $0.id == currentThemeID } ?? AppTheme.allThemes[0]
    }

    init() {
        self.currentThemeID = UserDefaults.standard.string(forKey: "app_theme_id") ?? "default"
    }

    func selectTheme(_ id: String) {
        currentThemeID = id
    }
}
