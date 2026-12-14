import Foundation

/// 発音（アクセント位置つき）の表示用データ。
struct PronunciationDisplay: Hashable, Sendable {
    struct Segment: Hashable, Sendable {
        let text: String
        let stressed: Bool
    }

    struct Variant: Hashable, Sendable, Identifiable {
        var id: String { label + ipa }
        /// 品詞ラベル（「名」「動」など）。ないときは空文字。
        let label: String
        /// 発音記号。アクセントのある母音に ´（第2アクセントは `）がつく。例: /æ̀prɪhénʃən/
        let ipa: String
        /// つづりを区切ったもの。強く読む母音字が stressed になる。対応がとれないときは空。
        let spelling: [Segment]
    }

    let variants: [Variant]
}

/// CMU 発音辞書（Resources/Pronunciations.txt）を引いて、アクセント位置を求める。
///
/// - Pronunciations.txt: `word<TAB>ARPAbet` を単語のバイト順に並べたもの。同じ単語の別の読みは続けて並ぶ。
/// - PronunciationOverrides.tsv: 内蔵「基本単語」で品詞により読みが変わる語の、意味ごとの読み。
///   `english<TAB>japanese<TAB>[ラベル:]ARPAbet[|[ラベル:]ARPAbet…]`
final class PronunciationService: @unchecked Sendable {
    static let shared = PronunciationService()

    private let lock = NSLock()
    private var loaded = false
    private var data = Data()
    /// 各行の先頭位置。
    private var lineStarts: [Int] = []
    private var overrides: [String: [(label: String, phones: [String])]] = [:]

    init() {}

    /// テスト用: リソースの場所を指定して読み込む。
    init(dictionaryURL: URL, overridesURL: URL?) {
        load(dictionaryURL: dictionaryURL, overridesURL: overridesURL)
    }

    // MARK: - Public

    func display(english: String, japanese: String) -> PronunciationDisplay? {
        ensureLoaded()

        let trimmed = english.trimmingCharacters(in: .whitespacesAndNewlines)
        if let entries = overrides[Self.overrideKey(trimmed, japanese.trimmingCharacters(in: .whitespacesAndNewlines))] {
            let variants = entries.map { entry in
                Self.makeVariant(label: entry.label, word: trimmed, phones: entry.phones)
            }
            return variants.isEmpty ? nil : PronunciationDisplay(variants: variants)
        }

        let tokens = Self.tokenize(trimmed)
        guard !tokens.isEmpty else { return nil }

        if tokens.count == 1 {
            let token = tokens[0]
            if let all = lookup(token.text), !all.isEmpty {
                return PronunciationDisplay(variants: Self.distinctByStress(all).map {
                    Self.makeVariant(label: "", word: token.text, phones: $0)
                })
            }
        }

        // 複数語（熟語・ハイフンつきの語）は、語ごとに最初の読みをつなげる。
        var ipaParts: [String] = []
        var segments: [PronunciationDisplay.Segment] = []
        var found = false
        for (index, token) in tokens.enumerated() {
            if index > 0 {
                segments.append(.init(text: token.separatorBefore, stressed: false))
            }
            if let phones = lookup(token.text)?.first {
                found = true
                let variant = Self.makeVariant(label: "", word: token.text, phones: phones)
                ipaParts.append(String(variant.ipa.dropFirst().dropLast()))
                segments.append(contentsOf: variant.spelling.isEmpty
                                ? [.init(text: token.text, stressed: false)]
                                : variant.spelling)
            } else {
                segments.append(.init(text: token.text, stressed: false))
            }
        }
        guard found else { return nil }
        let hasStress = segments.contains { $0.stressed }
        return PronunciationDisplay(variants: [
            .init(label: "", ipa: "/" + ipaParts.joined(separator: " ") + "/", spelling: hasStress ? segments : [])
        ])
    }

    // MARK: - Loading

    /// 辞書を読み込んでおく（2回目以降は何もしない）。
    func preload() {
        ensureLoaded()
    }

    private func ensureLoaded() {
        lock.lock()
        defer { lock.unlock() }
        guard !loaded else { return }
        if let url = Bundle.main.url(forResource: "Pronunciations", withExtension: "txt") {
            loadLocked(dictionaryURL: url,
                       overridesURL: Bundle.main.url(forResource: "PronunciationOverrides", withExtension: "tsv"))
        }
        loaded = true
    }

    private func load(dictionaryURL: URL, overridesURL: URL?) {
        lock.lock()
        defer { lock.unlock() }
        loadLocked(dictionaryURL: dictionaryURL, overridesURL: overridesURL)
        loaded = true
    }

    private func loadLocked(dictionaryURL: URL, overridesURL: URL?) {
        guard let raw = try? Data(contentsOf: dictionaryURL, options: .mappedIfSafe) else { return }
        data = raw
        var starts: [Int] = []
        starts.reserveCapacity(130_000)
        raw.withUnsafeBytes { (buf: UnsafeRawBufferPointer) in
            let bytes = buf.bindMemory(to: UInt8.self)
            var atLineStart = true
            for i in 0..<bytes.count {
                if atLineStart { starts.append(i); atLineStart = false }
                if bytes[i] == 0x0A { atLineStart = true }
            }
        }
        lineStarts = starts

        if let overridesURL, let text = try? String(contentsOf: overridesURL, encoding: .utf8) {
            for line in text.split(whereSeparator: \.isNewline) {
                let cols = line.split(separator: "\t", omittingEmptySubsequences: false)
                guard cols.count >= 3 else { continue }
                let entries = cols[2].split(separator: "|").map { item -> (label: String, phones: [String]) in
                    let parts = item.split(separator: ":", maxSplits: 1)
                    if parts.count == 2 {
                        return (String(parts[0]), parts[1].split(separator: " ").map(String.init))
                    }
                    return ("", item.split(separator: " ").map(String.init))
                }
                overrides[Self.overrideKey(String(cols[0]), String(cols[1]))] = entries
            }
        }
    }

    private static func overrideKey(_ english: String, _ japanese: String) -> String {
        english.lowercased() + "\u{1F}" + japanese
    }

    // MARK: - Lookup (binary search over sorted lines)

    private func lookup(_ word: String) -> [[String]]? {
        let key = Array(word.lowercased().utf8)
        guard !key.isEmpty, !lineStarts.isEmpty else { return nil }
        return data.withUnsafeBytes { (buf: UnsafeRawBufferPointer) -> [[String]]? in
            let bytes = buf.bindMemory(to: UInt8.self)

            // その行の単語部分と key を比べる。
            func compare(line: Int) -> Int {
                var i = lineStarts[line]
                var k = 0
                while true {
                    let c = i < bytes.count ? bytes[i] : 0x0A
                    let lineEnded = (c == 0x09 || c == 0x0A)
                    if k == key.count { return lineEnded ? 0 : 1 }
                    if lineEnded { return -1 }
                    if c != key[k] { return c < key[k] ? -1 : 1 }
                    i += 1; k += 1
                }
            }

            func phones(line: Int) -> [String] {
                var i = lineStarts[line]
                let end = line + 1 < lineStarts.count ? lineStarts[line + 1] : bytes.count
                while i < end, bytes[i] != 0x09 { i += 1 }
                guard i < end else { return [] }
                let slice = UnsafeBufferPointer(rebasing: bytes[(i + 1)..<end])
                let text = String(decoding: slice, as: UTF8.self)
                return text.split(whereSeparator: { $0 == " " || $0.isNewline }).map(String.init)
            }

            var lo = 0, hi = lineStarts.count - 1, hit = -1
            while lo <= hi {
                let mid = (lo + hi) / 2
                let c = compare(line: mid)
                if c == 0 { hit = mid; hi = mid - 1 }   // 最初の読みを探す
                else if c < 0 { lo = mid + 1 }
                else { hi = mid - 1 }
            }
            guard hit >= 0 else { return nil }
            var result: [[String]] = []
            var line = hit
            while line < lineStarts.count, compare(line: line) == 0 {
                result.append(phones(line: line))
                line += 1
            }
            return result
        }
    }

    // MARK: - Tokenize

    private struct Token {
        let text: String
        let separatorBefore: String
    }

    /// 「geometric(al)」「chimpanzee（chimp）」のような括弧書きを除き、空白・ハイフン・〜で区切る。
    private static func tokenize(_ english: String) -> [Token] {
        let withoutParens = english.replacingOccurrences(
            of: "[(（][^)）]*[)）]", with: "", options: .regularExpression)
        var tokens: [Token] = []
        var current = ""
        var separator = ""
        var pendingSeparator = ""
        func flush() {
            guard !current.isEmpty else { return }
            tokens.append(Token(text: current, separatorBefore: separator))
            current = ""
        }
        for ch in withoutParens {
            if ch.isLetter && ch.isASCII || ch == "'" {
                if current.isEmpty { separator = pendingSeparator; pendingSeparator = "" }
                current.append(ch)
            } else {
                flush()
                pendingSeparator += String(ch)
            }
        }
        flush()
        return tokens
    }

    // MARK: - Variants

    private static func syllableStresses(_ phones: [String]) -> [Int] {
        phones.compactMap { p in p.last?.wholeNumberValue }
    }

    private static func primaryIndex(_ phones: [String]) -> Int? {
        syllableStresses(phones).firstIndex(of: 1)
    }

    /// 第1アクセントの位置が違う読みだけを残す（最大2つ）。
    private static func distinctByStress(_ all: [[String]]) -> [[String]] {
        var seen = Set<Int>()
        var result: [[String]] = []
        for phones in all {
            let key = primaryIndex(phones) ?? -1
            if seen.insert(key).inserted { result.append(phones) }
            if result.count == 2 { break }
        }
        return result
    }

    private static func makeVariant(label: String, word: String, phones: [String]) -> PronunciationDisplay.Variant {
        let stresses = syllableStresses(phones)
        var spelling: [PronunciationDisplay.Segment] = []
        if stresses.count >= 2, let primary = stresses.firstIndex(of: 1),
           let groups = SpellingSyllables.vowelGroups(word, target: stresses.count) {
            let chars = Array(word)
            let range = groups[primary]
            if range.lowerBound > 0 { spelling.append(.init(text: String(chars[..<range.lowerBound]), stressed: false)) }
            spelling.append(.init(text: String(chars[range]), stressed: true))
            if range.upperBound < chars.count { spelling.append(.init(text: String(chars[range.upperBound...]), stressed: false)) }
        }
        return .init(label: label, ipa: "/" + IPA.convert(phones) + "/", spelling: spelling)
    }
}

// MARK: - ARPAbet → 発音記号

enum IPA {
    private static let vowels: [String: String] = [
        "AA": "ɑ", "AE": "æ", "AO": "ɔ", "AW": "aʊ", "AY": "aɪ",
        "EH": "e", "EY": "eɪ", "IH": "ɪ", "IY": "iː", "OW": "oʊ",
        "OY": "ɔɪ", "UH": "ʊ", "UW": "uː",
    ]
    private static let consonants: [String: String] = [
        "B": "b", "CH": "tʃ", "D": "d", "DH": "ð", "F": "f", "G": "ɡ",
        "HH": "h", "JH": "dʒ", "K": "k", "L": "l", "M": "m", "N": "n",
        "NG": "ŋ", "P": "p", "R": "r", "S": "s", "SH": "ʃ", "T": "t",
        "TH": "θ", "V": "v", "W": "w", "Y": "j", "Z": "z", "ZH": "ʒ",
    ]

    static func convert(_ phones: [String]) -> String {
        var out = ""
        for phone in phones {
            guard let last = phone.last else { continue }
            if let stress = last.wholeNumberValue {
                let base = String(phone.dropLast())
                var symbol: String
                switch base {
                case "AH": symbol = stress == 0 ? "ə" : "ʌ"
                case "ER": symbol = stress == 0 ? "ɚ" : "ɚː"
                case "IY" where stress == 0: symbol = "i"
                case "UW" where stress == 0: symbol = "u"
                default: symbol = vowels[base] ?? base.lowercased()
                }
                if stress != 0 {
                    // 最初の文字の直後にアクセント記号（結合文字）を置く。
                    let mark = stress == 1 ? "\u{0301}" : "\u{0300}"
                    let first = symbol.unicodeScalars.first.map { String($0) } ?? ""
                    symbol = first + mark + String(symbol.unicodeScalars.dropFirst())
                }
                out += symbol
            } else {
                out += consonants[phone] ?? phone.lowercased()
            }
        }
        return out
    }
}

// MARK: - つづりの音節（母音字のまとまり）

/// つづりを母音字のまとまりに分け、発音辞書の音節数（target）に合うよう
/// 黙字の e を外したり、2音節に読む母音の連続（ia, io など）を分けたりする。
/// 合わせられないときは nil。
enum SpellingSyllables {
    private static let vowelLetters: Set<Character> = ["a", "e", "i", "o", "u"]
    private static let suffixesAfterSilentE = ["ment", "ly", "ness", "ful", "less", "some", "wise", "hood", "ty", "ry"]
    /// 2音節に分かれやすい母音字の組（優先度の高い順）。
    private static let hiatusPairs = ["ia", "io", "iu", "eo", "ua", "uo", "ea", "oa", "ie", "ui", "ue",
                                      "oe", "ai", "ao", "ei", "eu", "oi", "uu", "ii", "ee", "oo"]

    static func vowelGroups(_ word: String, target: Int) -> [Range<Int>]? {
        let w = Array(word.lowercased())
        let n = w.count
        func isVowel(_ k: Int) -> Bool {
            if vowelLetters.contains(w[k]) { return true }
            if w[k] == "y" && k > 0 {
                return !(k + 1 < n && vowelLetters.contains(w[k + 1]))
            }
            return false
        }

        var groups: [Range<Int>] = []
        var i = 0
        while i < n {
            if isVowel(i) {
                var j = i
                while j < n && isVowel(j) { j += 1 }
                groups.append(i..<j)
                i = j
            } else {
                i += 1
            }
        }

        // 語末の「母音字 + 子音字1つ + e」の e は黙字として扱う（create, translate など）。
        // 合わないときは、そのままの区切りでもう一度試す。
        if let last = groups.last, groups.count > 1, last.count == 1, last.lowerBound == n - 1, w[n - 1] == "e",
           n >= 3, !isVowel(n - 2), isVowel(n - 3) {
            if let result = adjust(Array(groups.dropLast()), w: w, target: target, isVowel: isVowel) {
                return result
            }
        }
        return adjust(groups, w: w, target: target, isVowel: isVowel)
    }

    private static func adjust(_ initial: [Range<Int>], w: [Character], target: Int,
                               isVowel: (Int) -> Bool) -> [Range<Int>]? {
        var groups = initial
        let n = w.count
        if groups.count > target {
            // 黙字の e を外す候補: 語末の e、語末の -es/-ed、接尾辞の前の e（右から）。
            var candidates: [Int] = []
            if let last = groups.last, groups.count > 1, last.count == 1, w[last.lowerBound] == "e" {
                let s = last.lowerBound
                if s == n - 1 || (s == n - 2 && (w[n - 1] == "s" || w[n - 1] == "d")) {
                    candidates.append(groups.count - 1)
                }
            }
            for gi in stride(from: groups.count - 2, through: 1, by: -1) {
                let g = groups[gi]
                guard g.count == 1, w[g.lowerBound] == "e" else { continue }
                let rest = String(w[g.upperBound...])
                if suffixesAfterSilentE.contains(where: { rest.hasPrefix($0) }) {
                    candidates.append(gi)
                }
            }
            // 複合語の前半の語末 e（fore|head, life|time など）: 母音字 + 子音字1つ + e + 子音字。
            for gi in stride(from: groups.count - 2, through: 1, by: -1) where !candidates.contains(gi) {
                let s = groups[gi].lowerBound
                guard groups[gi].count == 1, w[s] == "e", s >= 2, s + 1 < n,
                      !isVowel(s - 1), isVowel(s - 2), !isVowel(s + 1) else { continue }
                candidates.append(gi)
            }
            var toRemove = groups.count - target
            var removed = Set<Int>()
            for c in candidates where toRemove > 0 {
                removed.insert(c); toRemove -= 1
            }
            guard toRemove == 0 else { return nil }
            groups = groups.enumerated().filter { !removed.contains($0.offset) }.map(\.element)
        }

        // -ism / -asm の m は音節になる（criticism, enthusiasm）。
        if groups.count < target, n >= 3, w[n - 1] == "m", w[n - 2] == "s", isVowel(n - 3) {
            groups.append((n - 1)..<n)
        }

        if groups.count < target {
            // 分ける位置の候補を優先度順に集める。
            var splits: [(group: Int, at: Int, priority: Int)] = []
            for (gi, g) in groups.enumerated() where g.count >= 2 {
                for k in g.lowerBound..<(g.upperBound - 1) {
                    let pair = String([w[k], w[k + 1]])
                    guard var priority = hiatusPairs.firstIndex(of: pair) else { continue }
                    // qu / gu の u は母音として数えない。
                    if w[k] == "u" && k > 0 && (w[k - 1] == "q" || w[k - 1] == "g") { continue }
                    // tion / sion / cious などは分けにくいので後回し。
                    if w[k] == "i" && k > 0 && "tscgx".contains(w[k - 1]) { priority += 50 }
                    splits.append((gi, k + 1, priority))
                }
            }
            splits.sort { $0.priority != $1.priority ? $0.priority < $1.priority : $0.at > $1.at }
            let needed = target - groups.count
            guard splits.count >= needed else { return nil }
            var cutPoints: [Int: [Int]] = [:]
            for s in splits.prefix(needed) { cutPoints[s.group, default: []].append(s.at) }
            var newGroups: [Range<Int>] = []
            for (gi, g) in groups.enumerated() {
                guard let cuts = cutPoints[gi]?.sorted() else { newGroups.append(g); continue }
                var start = g.lowerBound
                for c in cuts { newGroups.append(start..<c); start = c }
                newGroups.append(start..<g.upperBound)
            }
            groups = newGroups
        }

        return groups.count == target ? groups : nil
    }
}
