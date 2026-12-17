import Foundation

/// Word count for the status bar and the reading time. Uses the system's word
/// boundaries, so languages written without spaces between words (Japanese,
/// Chinese) are counted by word too, and Markdown markers (#, -, **) don't
/// count as words. Neither does the front matter, which is not on the page.
public enum WordCount {
    public static func count(in text: String) -> Int {
        let page = FrontMatter.hidden(in: text)
        var count = 0
        page.enumerateSubstrings(in: page.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in
            count += 1
        }
        return count
    }
}

/// Estimated reading time for the status bar (~200 words per minute).
public enum ReadingTime {
    static let wordsPerMinute = 200

    public static func label(forWordCount wordCount: Int) -> String? {
        guard wordCount > 0 else { return nil }
        let minutes = Int((Double(wordCount) / Double(wordsPerMinute)).rounded())
        return minutes < 1 ? String(localized: "less than 1 min read") : String(localized: "~\(minutes) min read")
    }
}
