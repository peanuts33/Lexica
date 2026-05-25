import Foundation

enum TextSanitizer {
    /// Cleans up text pasted from sources that include citation/attribution metadata
    /// (notably Apple Podcasts, which copies the selected phrase followed by
    /// "提供元: ...", a URL, and a copyright line).
    ///
    /// The cleanup is conservative: if the input is short and clean, it's returned
    /// almost unchanged. If it contains a known attribution block, only the quoted
    /// passage is kept.
    static func sanitizeForWordEntry(_ raw: String) -> String {
        var text = raw

        // Cut at known attribution markers (Japanese + English variants).
        let attributionMarkers = [
            "\n\n提供元:",
            "\n提供元:",
            "\n\nFrom:",
            "\nFrom:",
            "\n\nThis material",
            "\nThis material",
            "\n\nこの作品は著作権",
            "\nこの作品は著作権",
        ]
        for marker in attributionMarkers {
            if let range = text.range(of: marker) {
                text = String(text[..<range.lowerBound])
            }
        }

        // Take only the first non-empty paragraph.
        let lines = text
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        if let firstNonEmpty = lines.first(where: { !$0.isEmpty }) {
            text = firstNonEmpty
        }

        // Strip surrounding quote characters (typographic + ASCII + Japanese).
        let quoteChars: Set<Character> = [
            "\"", "\u{201C}", "\u{201D}",
            "'", "\u{2018}", "\u{2019}",
            "「", "」", "『", "』",
        ]
        while let first = text.first, quoteChars.contains(first) {
            text.removeFirst()
        }
        while let last = text.last, quoteChars.contains(last) {
            text.removeLast()
        }

        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
