import SwiftUI
import SwiftData

@main
struct LexicaApp: App {
    @State private var selectionStore = SheetSelectionStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(selectionStore)
        }
        .modelContainer(for: [WordSheet.self, Word.self])
    }
}
