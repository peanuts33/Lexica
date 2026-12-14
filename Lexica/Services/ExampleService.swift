import Foundation

/// カード裏面に出す例文。
struct ExampleSentence: Hashable, Sendable {
    let english: String
    let japanese: String
    /// 例文の中に出てくる見出し語の形（活用形など）。太字にする。
    var headwordForm: String? = nil
}

/// 内蔵「基本単語」の例文（Resources/Examples.tsv）を引く。
///
/// Examples.tsv: `english<TAB>japanese(カードの意味)<TAB>例文<TAB>和訳<TAB>例文中の見出し語の形`
/// 意味まで一致する行を優先し、なければ英単語だけで引く（その単語の例文が1つしかないときだけ）。
final class ExampleService: @unchecked Sendable {
    static let shared = ExampleService()

    private let lock = NSLock()
    private var loaded = false
    private var byMeaning: [String: ExampleSentence] = [:]
    private var byWord: [String: [ExampleSentence]] = [:]

    init() {}

    /// テスト用: ファイルを指定して読み込む。
    init(url: URL) {
        lock.lock()
        loadLocked(url: url)
        loaded = true
        lock.unlock()
    }

    /// 例文を読み込んでおく（2回目以降は何もしない）。
    func preload() {
        lock.lock()
        defer { lock.unlock() }
        guard !loaded else { return }
        if let url = Bundle.main.url(forResource: "Examples", withExtension: "tsv") {
            loadLocked(url: url)
        }
        loaded = true
    }

    func example(english: String, japanese: String) -> ExampleSentence? {
        preload()

        let word = english.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let meaning = japanese.trimmingCharacters(in: .whitespacesAndNewlines)
        if let hit = byMeaning[Self.key(word, meaning)] { return hit }
        if let candidates = byWord[word], candidates.count == 1 { return candidates[0] }
        return nil
    }

    private func loadLocked(url: URL) {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        for line in text.split(whereSeparator: \.isNewline) {
            let cols = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard cols.count >= 4 else { continue }
            let word = cols[0].lowercased()
            let form = cols.count >= 5 && !cols[4].isEmpty ? String(cols[4]) : nil
            let sentence = ExampleSentence(english: String(cols[2]), japanese: String(cols[3]), headwordForm: form)
            byMeaning[Self.key(word, String(cols[1]))] = sentence
            byWord[word, default: []].append(sentence)
        }
    }

    private static func key(_ word: String, _ meaning: String) -> String {
        word + "\u{1F}" + meaning
    }

    /// 例文の中で見出し語（活用形を含む）に当たる範囲。見つからなければ nil。
    static func headwordRange(in example: ExampleSentence, headword: String) -> Range<String.Index>? {
        if let form = example.headwordForm {
            let pattern = "(?<![A-Za-z])" + NSRegularExpression.escapedPattern(for: form) + "(?![A-Za-z])"
            if let range = example.english.range(of: pattern, options: .regularExpression) {
                return range
            }
        }
        return headwordRange(in: example.english, headword: headword)
    }

    static func headwordRange(in sentence: String, headword: String) -> Range<String.Index>? {
        let cleaned = headword
            .replacingOccurrences(of: "[(（][^)）]*[)）]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "~", with: " ")
            .trimmingCharacters(in: .whitespaces)
        guard !cleaned.isEmpty else { return nil }

        // 熟語はそのままの形を探す。
        if cleaned.contains(" "),
           let range = sentence.range(of: cleaned, options: [.caseInsensitive, .diacriticInsensitive]) {
            return range
        }

        // 語の先頭が語幹で始まる単語を探す（abandon → abandoned, slide → sliding）。
        let first = cleaned.split(separator: " ").first.map(String.init) ?? cleaned
        var stem = first.lowercased()
        if stem.count > 3, let last = stem.last, "ey".contains(last) { stem.removeLast() }
        let pattern = "\\b" + NSRegularExpression.escapedPattern(for: stem) + "[A-Za-z'-]*"
        return sentence.range(of: pattern, options: [.regularExpression, .caseInsensitive])
    }
}
