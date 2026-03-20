import Foundation
import UIKit
import Contacts

struct MessagesIntegrationTool: IntegrationTool {
    let name = "Messages"

    func canHandle(_ input: String) -> Bool {
        let keywords = ["message", "text", "sms", "imessage", "send message"]
        let lower = input.lowercased()
        return keywords.contains { lower.contains($0) }
    }

    @MainActor
    func execute(_ input: String) async throws -> String {
        let lower = input.lowercased()

        if lower.contains("send") || lower.contains("text") {
            return try await composeSMS(from: input)
        }

        return "I can help compose messages. Try 'text John saying hello' or 'send a message to 555-1234 saying meeting at 3pm'."
    }

    @MainActor
    private func composeSMS(from input: String) async throws -> String {
        // Extract phone number if present
        var phoneNumber = extractPhoneNumber(from: input)
        var body = extractMessageBody(from: input)
        var recipientName: String?

        // If no phone number, try to find contact name and look up number
        if phoneNumber == nil {
            if let name = extractRecipientName(from: input) {
                recipientName = name
                phoneNumber = try lookupContactPhone(name: name)
            }
        }

        guard let number = phoneNumber else {
            if let name = recipientName {
                return "Could not find a phone number for '\(name)'. Please provide a phone number."
            }
            return "Please specify a recipient (name or phone number). Example: 'text John saying hello'"
        }

        // Build sms: URL
        var urlString = "sms:\(number)"
        if !body.isEmpty {
            if let encoded = body.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
                urlString += "&body=\(encoded)"
            }
        }

        guard let url = URL(string: urlString) else {
            return "Could not compose message URL."
        }

        let opened = await UIApplication.shared.open(url)
        if opened {
            let to = recipientName ?? number
            if body.isEmpty {
                return "Opened Messages to compose a message to \(to)."
            }
            return "Opened Messages to send '\(body)' to \(to)."
        } else {
            return "Could not open Messages app. This may not work in the simulator."
        }
    }

    // MARK: - Extraction

    private func extractPhoneNumber(from input: String) -> String? {
        let pattern = "\\+?\\d[\\d\\s\\-()]{6,}"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: input, range: NSRange(input.startIndex..., in: input)),
              let range = Range(match.range, in: input) else { return nil }
        return String(input[range]).replacingOccurrences(of: " ", with: "")
    }

    private func extractMessageBody(from input: String) -> String {
        let lower = input.lowercased()
        // Look for "saying", "that says", "with message", "body"
        let markers = ["saying ", "that says ", "with message ", "with body ", "message: "]
        for marker in markers {
            if let range = lower.range(of: marker) {
                return String(input[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return ""
    }

    private func extractRecipientName(from input: String) -> String? {
        let lower = input.lowercased()
        // Look for patterns like "text John", "message Sarah", "send to Bob"
        let patterns = ["text ", "message ", "send to ", "send a message to ", "text a message to "]
        for pattern in patterns {
            if let range = lower.range(of: pattern) {
                let remaining = String(input[range.upperBound...])
                // Take words until "saying" or end
                let parts = remaining.components(separatedBy: " ")
                var name: [String] = []
                for part in parts {
                    let lowerPart = part.lowercased()
                    if ["saying", "that", "with", "about"].contains(lowerPart) { break }
                    // Skip if it looks like a phone number
                    if part.rangeOfCharacter(from: .decimalDigits) != nil && part.count > 3 { break }
                    name.append(part)
                }
                let result = name.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
                if !result.isEmpty { return result }
            }
        }
        return nil
    }

    private func lookupContactPhone(name: String) throws -> String? {
        let store = CNContactStore()
        let keysToFetch: [CNKeyDescriptor] = [
            CNContactPhoneNumbersKey as CNKeyDescriptor
        ]
        let predicate = CNContact.predicateForContacts(matchingName: name)
        let contacts = try store.unifiedContacts(matching: predicate, keysToFetch: keysToFetch)

        return contacts.first?.phoneNumbers.first?.value.stringValue
    }
}
