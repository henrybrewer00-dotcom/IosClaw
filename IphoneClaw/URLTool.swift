import Foundation
import UIKit

struct URLTool: IntegrationTool {
    let name = "URL"

    func canHandle(_ input: String) -> Bool {
        let lower = input.lowercased()
        let keywords = ["search", "google", "look up", "find online", "browse", "open url", "open link", "website", "web search"]
        return keywords.contains(where: { lower.contains($0) })
    }

    func execute(_ input: String) async throws -> String {
        let lower = input.lowercased()

        // Direct URL opening
        if lower.hasPrefix("open "), let url = extractURL(from: input) {
            await MainActor.run {
                UIApplication.shared.open(url)
            }
            return "Opened \(url.absoluteString)"
        }

        // If there's a direct URL in the input, fetch its content
        if let url = extractURL(from: input) {
            return await fetchPageContent(url: url)
        }

        // Otherwise treat as a search query
        let query = extractSearchQuery(from: lower)
        guard !query.isEmpty else {
            return "I couldn't determine what to search for. Try saying 'search for [topic]'."
        }

        return await performWebSearch(query: query)
    }

    // MARK: - Web Search via DuckDuckGo HTML

    private func performWebSearch(query: String) async -> String {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://html.duckduckgo.com/html/?q=\(encoded)") else {
            return "Couldn't create search URL."
        }

        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            guard let html = String(data: data, encoding: .utf8) else {
                return "Search returned unreadable data."
            }

            let results = extractSearchResults(from: html)
            if results.isEmpty {
                return "No search results found for \"\(query)\"."
            }

            var output = "Search results for \"\(query)\":\n\n"
            for (i, result) in results.prefix(5).enumerated() {
                output += "\(i + 1). \(result.title)\n\(result.snippet)\n\n"
            }
            return output
        } catch {
            return "Search failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Fetch Page Content

    private func fetchPageContent(url: URL) async -> String {
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            guard let html = String(data: data, encoding: .utf8) else {
                return "Page returned unreadable data."
            }

            let text = stripHTML(html)
            let trimmed = String(text.prefix(2000))
            return "Content from \(url.host ?? url.absoluteString):\n\n\(trimmed)"
        } catch {
            return "Failed to fetch page: \(error.localizedDescription)"
        }
    }

    // MARK: - HTML Stripping

    private func stripHTML(_ html: String) -> String {
        var result = html

        // Remove script and style blocks
        let blockPatterns = ["<script[^>]*>[\\s\\S]*?</script>", "<style[^>]*>[\\s\\S]*?</style>"]
        for pattern in blockPatterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
                result = regex.stringByReplacingMatches(in: result, range: NSRange(result.startIndex..., in: result), withTemplate: "")
            }
        }

        // Remove all HTML tags
        if let tagRegex = try? NSRegularExpression(pattern: "<[^>]+>", options: []) {
            result = tagRegex.stringByReplacingMatches(in: result, range: NSRange(result.startIndex..., in: result), withTemplate: " ")
        }

        // Decode common HTML entities
        result = result.replacingOccurrences(of: "&amp;", with: "&")
        result = result.replacingOccurrences(of: "&lt;", with: "<")
        result = result.replacingOccurrences(of: "&gt;", with: ">")
        result = result.replacingOccurrences(of: "&quot;", with: "\"")
        result = result.replacingOccurrences(of: "&#39;", with: "'")
        result = result.replacingOccurrences(of: "&nbsp;", with: " ")

        // Collapse whitespace
        if let wsRegex = try? NSRegularExpression(pattern: "\\s+", options: []) {
            result = wsRegex.stringByReplacingMatches(in: result, range: NSRange(result.startIndex..., in: result), withTemplate: " ")
        }

        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Extract Search Results from DuckDuckGo HTML

    private struct SearchResult {
        let title: String
        let snippet: String
    }

    private func extractSearchResults(from html: String) -> [SearchResult] {
        var results: [SearchResult] = []

        // DuckDuckGo HTML uses <a class="result__a"> for titles and <a class="result__snippet"> for snippets
        let titlePattern = "<a[^>]*class=\"result__a\"[^>]*>([^<]+)</a>"
        let snippetPattern = "<a[^>]*class=\"result__snippet\"[^>]*>(.*?)</a>"

        guard let titleRegex = try? NSRegularExpression(pattern: titlePattern, options: .caseInsensitive),
              let snippetRegex = try? NSRegularExpression(pattern: snippetPattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            // Fallback: just strip all HTML and return as one result
            let stripped = stripHTML(html)
            if !stripped.isEmpty {
                return [SearchResult(title: "Search Results", snippet: String(stripped.prefix(500)))]
            }
            return []
        }

        let range = NSRange(html.startIndex..., in: html)
        let titleMatches = titleRegex.matches(in: html, range: range)
        let snippetMatches = snippetRegex.matches(in: html, range: range)

        for i in 0..<min(titleMatches.count, 5) {
            let titleRange = Range(titleMatches[i].range(at: 1), in: html)
            let title = titleRange.map { stripHTML(String(html[$0])) } ?? "No title"

            var snippet = ""
            if i < snippetMatches.count {
                let snippetRange = Range(snippetMatches[i].range(at: 1), in: html)
                snippet = snippetRange.map { stripHTML(String(html[$0])) } ?? ""
            }

            results.append(SearchResult(title: title, snippet: snippet))
        }

        return results
    }

    // MARK: - URL Extraction

    private func extractURL(from input: String) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return nil
        }
        let range = NSRange(input.startIndex..., in: input)
        if let match = detector.firstMatch(in: input, range: range) {
            return match.url
        }
        return nil
    }

    private func extractSearchQuery(from input: String) -> String {
        let prefixes = ["search for ", "google ", "look up ", "find online ", "search ", "web search for ", "web search "]
        for prefix in prefixes {
            if input.hasPrefix(prefix) {
                return String(input.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return input.replacingOccurrences(of: "search", with: "")
            .replacingOccurrences(of: "google", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
