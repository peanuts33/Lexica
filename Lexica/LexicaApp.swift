import SwiftUI
import SwiftData

@main
struct LexicaApp: App {
    @State private var selectionStore = SheetSelectionStore()
    private let container = ModelContainerFactory.makeShared()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(selectionStore)
        }
        .modelContainer(container)
    }
}
