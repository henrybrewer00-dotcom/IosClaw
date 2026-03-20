import Foundation
import UIKit
import AVFoundation

struct SystemIntegrationTool: IntegrationTool {
    let name = "System"

    func canHandle(_ input: String) -> Bool {
        let keywords = ["battery", "storage", "device", "system", "brightness", "wifi", "settings", "info", "about", "volume", "locale", "timezone", "ip address", "ip"]
        let lower = input.lowercased()
        return keywords.contains { lower.contains($0) }
    }

    @MainActor
    func execute(_ input: String) async throws -> String {
        let lower = input.lowercased()

        if lower.contains("battery") {
            return getBatteryInfo()
        }

        if lower.contains("brightness") {
            if lower.contains("set") || lower.contains("change") {
                return setBrightness(from: input)
            }
            return getBrightness()
        }

        if lower.contains("volume") {
            return getVolume()
        }

        if lower.contains("locale") || lower.contains("language") || lower.contains("region") {
            return getLocaleInfo()
        }

        if lower.contains("timezone") || lower.contains("time zone") {
            return getTimezoneInfo()
        }

        if lower.contains("ip") {
            return getIPAddress()
        }

        if lower.contains("device") || lower.contains("info") || lower.contains("about") {
            return getDeviceInfo()
        }

        if lower.contains("storage") || lower.contains("disk") || lower.contains("space") {
            return getStorageInfo()
        }

        if lower.contains("settings") {
            return "Opening Settings..."
        }

        return getDeviceInfo()
    }

    @MainActor
    private func getBatteryInfo() -> String {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let level = UIDevice.current.batteryLevel
        let state = UIDevice.current.batteryState

        let stateString: String
        switch state {
        case .charging: stateString = "Charging"
        case .full: stateString = "Full"
        case .unplugged: stateString = "Unplugged"
        default: stateString = "Unknown"
        }

        if level < 0 {
            return "Battery: \(stateString) (level unavailable on simulator)"
        }

        return "Battery: \(Int(level * 100))% - \(stateString)"
    }

    @MainActor
    private func getDeviceInfo() -> String {
        let device = UIDevice.current
        return """
        Device Information:
        - Name: \(device.name)
        - Model: \(device.model)
        - System: \(device.systemName) \(device.systemVersion)
        """
    }

    private func getStorageInfo() -> String {
        do {
            let attrs = try FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
            if let totalSpace = attrs[.systemSize] as? Int64,
               let freeSpace = attrs[.systemFreeSize] as? Int64 {
                let totalGB = Double(totalSpace) / 1_000_000_000
                let freeGB = Double(freeSpace) / 1_000_000_000
                let usedGB = totalGB - freeGB
                return String(format: "Storage: %.1f GB used of %.1f GB (%.1f GB free)", usedGB, totalGB, freeGB)
            }
        } catch {}
        return "Unable to retrieve storage information."
    }

    // MARK: - Brightness

    @MainActor
    private func getBrightness() -> String {
        let level = UIScreen.main.brightness
        return "Screen brightness: \(Int(level * 100))%"
    }

    @MainActor
    private func setBrightness(from input: String) -> String {
        // Extract percentage
        let pattern = "(\\d{1,3})\\s*%?"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: input, range: NSRange(input.startIndex..., in: input)),
              let range = Range(match.range(at: 1), in: input),
              let value = Int(input[range]), value >= 0, value <= 100 else {
            return "Please specify a brightness level (0-100%). Example: 'set brightness to 50%'"
        }

        UIScreen.main.brightness = CGFloat(value) / 100.0
        return "Brightness set to \(value)%."
    }

    // MARK: - Volume

    private func getVolume() -> String {
        let session = AVAudioSession.sharedInstance()
        let volume = session.outputVolume
        return "Output volume: \(Int(volume * 100))%"
    }

    // MARK: - Locale & Timezone

    private func getLocaleInfo() -> String {
        let locale = Locale.current
        let language = locale.language.languageCode?.identifier ?? "Unknown"
        let region = locale.region?.identifier ?? "Unknown"
        return "Locale: \(locale.identifier)\nLanguage: \(language)\nRegion: \(region)"
    }

    private func getTimezoneInfo() -> String {
        let tz = TimeZone.current
        return "Timezone: \(tz.identifier) (\(tz.abbreviation() ?? ""))\nUTC offset: \(tz.secondsFromGMT() / 3600) hours"
    }

    // MARK: - IP Address

    private func getIPAddress() -> String {
        var address = "Not available"

        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else {
            return "IP Address: \(address)"
        }
        defer { freeifaddrs(ifaddr) }

        var ptr = firstAddr
        while true {
            let interface = ptr.pointee
            let addrFamily = interface.ifa_addr.pointee.sa_family

            if addrFamily == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                if name == "en0" {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    getnameinfo(interface.ifa_addr, socklen_t(interface.ifa_addr.pointee.sa_len),
                               &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST)
                    address = String(cString: hostname)
                    break
                }
            }

            guard let next = interface.ifa_next else { break }
            ptr = next
        }

        return "IP Address (Wi-Fi): \(address)"
    }
}
