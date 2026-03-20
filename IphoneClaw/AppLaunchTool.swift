import Foundation
import UIKit

struct AppLaunchTool: IntegrationTool {
    let name = "AppLaunch"

    private static let appSchemes: [(keywords: [String], scheme: String, label: String)] = [
        (["camera"], "camera://", "Camera"),
        (["maps", "directions", "navigate"], "maps://", "Maps"),
        (["settings", "preferences"], "App-prefs://", "Settings"),
        (["notes", "note"], "mobilenotes://", "Notes"),
        (["photos", "photo library", "pictures"], "photos-redirect://", "Photos"),
        (["music", "apple music", "songs"], "music://", "Music"),
        (["weather", "forecast"], "weather://", "Weather"),
        (["clock", "timer", "stopwatch", "alarm"], "clock-alarm://", "Clock"),
        (["mail", "email", "inbox"], "message://", "Mail"),
        (["phone", "dialer"], "tel://", "Phone"),
        (["safari", "browser"], "https://apple.com", "Safari"),
        (["app store"], "itms-apps://", "App Store"),
        (["files", "file manager"], "shareddocuments://", "Files"),
        (["health"], "x-apple-health://", "Health"),
    ]

    func canHandle(_ input: String) -> Bool {
        let lower = input.lowercased()
        let actionWords = ["open", "launch", "start", "go to"]
        let hasAction = actionWords.contains(where: { lower.contains($0) })
        guard hasAction else { return false }
        return Self.appSchemes.contains(where: { entry in
            entry.keywords.contains(where: { lower.contains($0) })
        })
    }

    func execute(_ input: String) async throws -> String {
        let lower = input.lowercased()

        guard let match = Self.appSchemes.first(where: { entry in
            entry.keywords.contains(where: { lower.contains($0) })
        }) else {
            return "I couldn't determine which app to open."
        }

        guard let url = URL(string: match.scheme) else {
            return "Couldn't create URL for \(match.label)."
        }

        let opened = await MainActor.run {
            UIApplication.shared.open(url)
            return true
        }

        return opened ? "Opened \(match.label)." : "Couldn't open \(match.label)."
    }
}
