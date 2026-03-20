import Foundation
import UIKit

struct ClipboardTool: IntegrationTool {
    let name = "Clipboard"

    func canHandle(_ input: String) -> Bool {
        let lower = input.lowercased()
        let keywords = ["clipboard", "paste", "copy", "pasteboard", "what did i copy", "what's copied"]
        return keywords.contains(where: { lower.contains($0) })
    }

    func execute(_ input: String) async throws -> String {
        let lower = input.lowercased()

        if lower.contains("copy") && !lower.contains("what") && !lower.contains("show") && !lower.contains("read") {
            // "copy [text]" — write to clipboard
            let text = extractTextToCopy(from: input)
            guard !text.isEmpty else {
                return "Nothing to copy. Try 'copy [your text]'."
            }
            await MainActor.run {
                UIPasteboard.general.string = text
            }
            return "Copied to clipboard: \"\(text)\""
        } else {
            // Read from clipboard
            let content = await MainActor.run {
                UIPasteboard.general.string
            }
            if let content, !content.isEmpty {
                return "Clipboard contents: \(content)"
            } else {
                return "The clipboard is empty."
            }
        }
    }

    private func extractTextToCopy(from input: String) -> String {
        let lower = input.lowercased()
        // Try to find text after "copy" keyword
        if let range = lower.range(of: "copy ") {
            return String(input[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return ""
    }
}
