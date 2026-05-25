import Foundation
import SwiftData

enum SyncError: LocalizedError {
    case invalidURL
    case network(Error)
    case decoding
    case empty

    var errorDescription: String? {
        switch self {
        case .invalidURL:        return "URLが正しくありません"
        case .network(let err):  return "ネットワークエラー: \(err.localizedDescription)"
        case .decoding:          return "CSVを読み取れませんでした"
        case .empty:             return "シートに単語が見つかりませんでした"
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
        guard let url = sheet.csvURL else { throw SyncError.invalidURL }

        let data: Data
        do {
            let (d, _) = try await URLSession.shared.data(from: url)
            data = d
        } catch {
            throw SyncError.network(error)
        }

        guard let text = String(data: data, encoding: .utf8) else {
            throw SyncError.decoding
        }

        let rows = CSVParser.parse(text)
        guard rows.count > 1 else { throw SyncError.empty }

        let entries: [(english: String, japanese: String)] = rows.dropFirst().compactMap { row in
            guard row.count >= 2 else { return nil }
            let en = row[0].trimmingCharacters(in: .whitespacesAndNewlines)
            let ja = row[1].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !en.isEmpty else { return nil }
            return (en, ja)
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
}
