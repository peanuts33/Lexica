import Foundation

enum SharedDefaults {
    static let defaults: UserDefaults = {
        UserDefaults(suiteName: ModelContainerFactory.appGroupID) ?? .standard
    }()

    static var lastUsedSheetID: UUID? {
        get { defaults.string(forKey: Keys.lastUsedSheetID).flatMap(UUID.init(uuidString:)) }
        set { defaults.set(newValue?.uuidString, forKey: Keys.lastUsedSheetID) }
    }

    private enum Keys {
        static let lastUsedSheetID = "lastUsedSheetID"
    }
}
