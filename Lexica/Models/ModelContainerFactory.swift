import Foundation
import SwiftData

enum ModelContainerFactory {
    static let appGroupID = "group.com.tomoki.lexica"
    static let storeFileName = "Lexica.sqlite"

    static func makeShared() -> ModelContainer {
        let url = sharedStoreURL()
        migrateLegacyStoreIfNeeded(to: url)
        let config = ModelConfiguration(url: url)
        do {
            return try ModelContainer(for: WordSheet.self, Word.self, configurations: config)
        } catch {
            fatalError("Failed to create ModelContainer at \(url): \(error)")
        }
    }

    private static func sharedStoreURL() -> URL {
        guard let groupURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroupID
        ) else {
            // App Group not configured — fall back to default location so the app still launches.
            return URL.applicationSupportDirectory.appendingPathComponent(storeFileName)
        }
        return groupURL.appendingPathComponent(storeFileName)
    }

    /// One-time copy of any pre-AppGroup default SwiftData store into the shared location,
    /// so users who used Lexica before the Share Extension was added keep their data.
    private static func migrateLegacyStoreIfNeeded(to target: URL) {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: target.path) else { return }

        let legacyBase = URL.applicationSupportDirectory
        let candidates = [
            legacyBase.appendingPathComponent("default.store"),
            legacyBase.appendingPathComponent(storeFileName),
        ]
        guard let legacy = candidates.first(where: { fm.fileExists(atPath: $0.path) }) else {
            return
        }

        do {
            try fm.createDirectory(at: target.deletingLastPathComponent(),
                                   withIntermediateDirectories: true)
            for ext in ["", "-shm", "-wal"] {
                let src = URL(fileURLWithPath: legacy.path + ext)
                let dst = URL(fileURLWithPath: target.path + ext)
                if fm.fileExists(atPath: src.path) {
                    try fm.copyItem(at: src, to: dst)
                }
            }
        } catch {
            // Migration is best-effort; on failure the app simply starts fresh.
            print("Legacy store migration failed: \(error)")
        }
    }
}
