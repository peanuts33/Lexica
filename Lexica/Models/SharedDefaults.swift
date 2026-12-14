import Foundation

enum SharedDefaults {
    static let defaults: UserDefaults = {
        UserDefaults(suiteName: ModelContainerFactory.appGroupID) ?? .standard
    }()

    static var lastUsedSheetID: UUID? {
        get { defaults.string(forKey: Keys.lastUsedSheetID).flatMap(UUID.init(uuidString:)) }
        set { defaults.set(newValue?.uuidString, forKey: Keys.lastUsedSheetID) }
    }

    /// The sheet created from the word list that ships with the app, if it was ever added.
    static var bundledSheetID: UUID? {
        get { defaults.string(forKey: Keys.bundledSheetID).flatMap(UUID.init(uuidString:)) }
        set { defaults.set(newValue?.uuidString, forKey: Keys.bundledSheetID) }
    }

    private enum Keys {
        static let bundledSheetID = "bundledSheetID"
        static let lastUsedSheetID = "lastUsedSheetID"
    }
}
