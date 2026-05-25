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

        let rows = CSVParser.parse(text)
        guard !rows.isEmpty else { throw SyncError.empty }

        func toEntries(_ slice: ArraySlice<[String]>) -> [(english: String, japanese: String)] {
            slice.compactMap { row in
                guard !row.isEmpty else { return nil }
                let en = row[0].trimmingCharacters(in: .whitespacesAndNewlines)
                let ja = row.count >= 2 ? row[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""
                guard !en.isEmpty else { return nil }
                return (en, ja)
            }
        }

        // Try with first row treated as header; if that yields nothing, treat all rows as data.
        var entries = toEntries(rows.dropFirst())
        if entries.isEmpty {
            entries = toEntries(rows[rows.startIndex..<rows.endIndex])
        }
        guard !entries.isEmpty else { throw SyncError.empty }

        let existingByKey = Dictionary(uniqueKeysWithValues: sheet.words.map { ($0.english.lowercased(), $0) })

        var added = 0
        var updated = 0

        for entry in entries {
            let key = entry.english.lowercased()
            if let existing = existingByKey[key] {
                if existing.japanese != entry.japanese {
                    existing.japanese = entry.japanese
                    updated += 1
                }
            } else {
                let word = Word(english: entry.english, japanese: entry.japanese, sheet: sheet)
                modelContext.insert(word)
                sheet.words.append(word)
                added += 1
            }
        }

        sheet.lastSyncedAt = Date()
        try modelContext.save()

        return SyncSummary(added: added, updated: updated, total: sheet.words.count)
    }

    /// Deletes all existing words from a sheet, then runs a fresh sync.
    /// Use this to recover from a sheet that pulled garbage (e.g., HTML) on a previous attempt.
    func resetAndSync(_ sheet: WordSheet) async throws -> SyncSummary {
        for word in sheet.words {
            modelContext.delete(word)
        }
        sheet.words.removeAll()
        try modelContext.save()
        return try await sync(sheet)
    }
}
