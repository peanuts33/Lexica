import Foundation
import SwiftData

@Model
final class WordSheet {
    @Attribute(.unique) var id: UUID
    var name: String
    var csvURLString: String
    var createdAt: Date
    var lastSyncedAt: Date?

    @Relationship(deleteRule: .cascade, inverse: \Word.sheet)
    var words: [Word] = []

    init(name: String, csvURLString: String) {
        self.id = UUID()
        self.name = name
        self.csvURLString = csvURLString
        self.createdAt = Date()
        self.lastSyncedAt = nil
    }

    var csvURL: URL? { URL(string: csvURLString) }
}
