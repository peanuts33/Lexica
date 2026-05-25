import Foundation
import SwiftData

@Model
final class Word {
    @Attribute(.unique) var id: UUID
    var english: String
    var japanese: String
    var statusRaw: String
    var lastResultRaw: String?
    var lastReviewedAt: Date?
    var createdAt: Date = Date()
    var sheet: WordSheet?

    init(english: String, japanese: String, status: LearningStatus = .unlearned, sheet: WordSheet? = nil) {
        self.id = UUID()
        self.english = english
        self.japanese = japanese
        self.statusRaw = status.rawValue
        self.lastResultRaw = nil
        self.lastReviewedAt = nil
        self.createdAt = Date()
        self.sheet = sheet
    }

    var status: LearningStatus {
        get { LearningStatus(rawValue: statusRaw) ?? .unlearned }
        set { statusRaw = newValue.rawValue }
    }

    var lastResult: SessionResult? {
        get { lastResultRaw.flatMap(SessionResult.init(rawValue:)) }
        set { lastResultRaw = newValue?.rawValue }
    }
}
