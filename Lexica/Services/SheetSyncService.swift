import Foundation
import SwiftData

enum SyncError: LocalizedError {
    case invalidURL
    case network(Error)
    case decoding
    case notCSV
    case empty

    var errorDescription: String? {
        switch self {
        case .invalidURL:        return "URLが正しくありません"
        case .network(let err):  return "ネットワークエラー: \(err.localizedDescription)"
        case .decoding:          return "CSVを読み取れませんでした"
        case .notCSV:            return "URLがCSVではなくHTMLを返しました。シートを「ファイル→共有→ウェブに公開」でCSV形式として発行した URL を貼り付けてください。"
        case .empty:             return "シートに単語が見つかりませんでした"
        }
    }
}

enum SheetURLNormalizer {
    /// Rewrites a Google Sheets sharing URL into a CSV export URL where possible.
    /// Accepts:
    ///   - .../spreadsheets/d/{KEY}/edit...
    ///   - .../spreadsheets/d/{KEY}/edit#gid={GID}
    ///   - .../spreadsheets/d/e/{KEY}/pub?...
    /// Leaves anything already containing output=csv or format=csv untouched.
    static func normalize(_ input: String) -> String {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed) else { return trimmed }
        guard let host = url.host, host.contains("docs.google.com") else { return trimmed }

        let combined = (url.query ?? "") + (url.fragment ?? "")
        if combined.contains("output=csv") || combined.contains("format=csv") {
            return trimmed
        }

        let parts = url.pathComponents
        guard let dIndex = parts.firstIndex(of: "d") else { return trimmed }

        let isPublished = parts.indices.contains(dIndex + 1) && parts[dIndex + 1] == "e"
        let keyIndex = isPublished ? dIndex + 2 : dIndex + 1
        guard parts.indices.contains(keyIndex) else { return trimmed }
        let key = parts[keyIndex]

        let gid: String? = {
            let frag = url.fragment ?? ""
            if let r = frag.range(of: "gid=") {
                return String(frag[r.upperBound...].prefix { $0 != "&" })
            }
            if let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
               let g = items.first(where: { $0.name == "gid" })?.value {
                return g
            }
            return nil
        }()

        if isPublished {
            var s = "https://docs.google.com/spreadsheets/d/e/\(key)/pub?output=csv"
            if let gid { s += "&single=true&gid=\(gid)" }
            return s
        } else {
            var s = "https://docs.google.com/spreadsheets/d/\(key)/export?format=csv"
            if let gid { s += "&gid=\(gid)" }
            return s
        }
    }
}

/// The word list that ships inside the app (Resources/BasicWords.csv).
enum BundledWordList {
    static let name = "基本単語"
    static let resourceName = "BasicWords"
}

private struct SheetEntry: Hashable {
    let english: String
    let japanese: String

    var key: String { english.lowercased() }
}

struct SyncSummary {
    let added: Int
    let updated: Int
    let total: Int
}

@MainActor
final class SheetSyncService {
    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    func sync(_ sheet: WordSheet) async throws -> SyncSummary {
        let entries = try await fetchEntries(for: sheet)
        let summary = apply(entries, to: sheet, existing: sheet.words)
        try modelContext.save()
        return summary
    }

    /// Replaces all words in a sheet with freshly fetched ones.
    /// Use this to recover from a sheet that pulled garbage (e.g., HTML) on a previous attempt.
    /// Nothing is deleted until the new contents have been fetched and parsed successfully.
    func resetAndSync(_ sheet: WordSheet) async throws -> SyncSummary {
        let entries = try await fetchEntries(for: sheet)
        for word in Array(sheet.words) {
            modelContext.delete(word)
        }
        sheet.words.removeAll()
        let summary = apply(entries, to: sheet, existing: [])
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            throw error
        }
        return summary
    }

    /// Creates a sheet from the word list that ships with the app. Needs no network.
    func addBundledSheet() throws -> WordSheet {
        guard let url = Bundle.main.url(forResource: BundledWordList.resourceName, withExtension: "csv"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            throw SyncError.decoding
        }
        let entries = try parseEntries(text)
        let sheet = WordSheet(name: BundledWordList.name, csvURLString: "")
        modelContext.insert(sheet)
        _ = apply(entries, to: sheet, existing: [])
        sheet.lastSyncedAt = nil
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            throw error
        }
        SharedDefaults.bundledSheetID = sheet.id
        return sheet
    }

    private func fetchEntries(for sheet: WordSheet) async throws -> [SheetEntry] {
        let normalized = SheetURLNormalizer.normalize(sheet.csvURLString)
        if normalized != sheet.csvURLString {
            sheet.csvURLString = normalized
        }
        guard let url = sheet.csvURL else { throw SyncError.invalidURL }

        let data: Data
        let response: URLResponse
        do {
            let (d, r) = try await URLSession.shared.data(from: url)
            data = d
            response = r
        } catch {
            throw SyncError.network(error)
        }

        if let http = response as? HTTPURLResponse,
           let mime = http.mimeType?.lowercased(),
           mime.contains("html") {
            throw SyncError.notCSV
        }

        guard let text = String(data: data, encoding: .utf8) else {
            throw SyncError.decoding
        }

        let head = text.prefix(200).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if head.hasPrefix("<!doctype") || head.hasPrefix("<html") {
            throw SyncError.notCSV
        }

        return try parseEntries(text)
    }

    private func parseEntries(_ text: String) throws -> [SheetEntry] {
        let rows = CSVParser.parse(text)
        guard !rows.isEmpty else { throw SyncError.empty }

        func toEntries(_ slice: ArraySlice<[String]>) -> [SheetEntry] {
            slice.compactMap { row in
                guard !row.isEmpty else { return nil }
                let en = row[0].trimmingCharacters(in: .whitespacesAndNewlines)
                let ja = row.count >= 2 ? row[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""
                guard !en.isEmpty else { return nil }
                return SheetEntry(english: en, japanese: ja)
            }
        }

        // Try with first row treated as header; if that yields nothing, treat all rows as data.
        var entries = toEntries(rows.dropFirst())
        if entries.isEmpty {
            entries = toEntries(rows[rows.startIndex..<rows.endIndex])
        }
        guard !entries.isEmpty else { throw SyncError.empty }

        return entries
    }

    /// Merges entries into the sheet. The same English word may appear on several rows with
    /// different meanings; each distinct row keeps its own `Word` and learning history.
    private func apply(_ entries: [SheetEntry], to sheet: WordSheet, existing: [Word]) -> SyncSummary {
        var unmatchedWords = Dictionary(
            grouping: existing.sorted { $0.createdAt < $1.createdAt },
            by: { $0.english.lowercased() }
        )

        // Pair up rows whose meaning is unchanged first, so that an edit to one row
        // can't take over the word that belongs to another.
        var seen: Set<SheetEntry> = []
        var pending: [SheetEntry] = []
        for entry in entries {
            guard seen.insert(SheetEntry(english: entry.key, japanese: entry.japanese)).inserted else { continue }
            if let index = unmatchedWords[entry.key]?.firstIndex(where: { $0.japanese == entry.japanese }) {
                unmatchedWords[entry.key]?.remove(at: index)
            } else {
                pending.append(entry)
            }
        }

        var newWords: [Word] = []
        var updated = 0

        for entry in pending {
            if let word = unmatchedWords[entry.key]?.first {
                unmatchedWords[entry.key]?.removeFirst()
                word.japanese = entry.japanese
                updated += 1
            } else {
                let word = Word(english: entry.english, japanese: entry.japanese)
                modelContext.insert(word)
                newWords.append(word)
            }
        }

        // Attach in one go: appending one by one gets quadratically slower with thousands of words.
        sheet.words.append(contentsOf: newWords)

        sheet.lastSyncedAt = Date()
        return SyncSummary(added: newWords.count, updated: updated, total: sheet.words.count)
    }
}
