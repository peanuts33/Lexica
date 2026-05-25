import SwiftUI
import SwiftData

enum Tab: Hashable {
    case learning
    case wordList
}

struct RootView: View {
    @Environment(SheetSelectionStore.self) private var selectionStore
    @Query(sort: \WordSheet.createdAt, order: .forward) private var sheets: [WordSheet]

    @State private var tab: Tab = .learning
    @State private var showingPicker = false

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.top, Theme.Spacing.s)
                .padding(.bottom, Theme.Spacing.s)

            tabBar
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.bottom, Theme.Spacing.s)

            Divider()

            ZStack {
                if tab == .learning {
                    LearningTabView()
                } else {
                    WordListView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.pageBackground)
        .sheet(isPresented: $showingPicker) {
            SheetPickerView()
        }
    }

    private var header: some View {
        Button {
            showingPicker = true
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Lexica")
                        .font(.serifTitle(28))
                        .foregroundStyle(Theme.accent)
                    Text(currentSheetLabel)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
    }

    private var currentSheetLabel: String {
        switch selectionStore.selection {
        case .all:
            return "全シート"
        case .sheet(let id):
            return sheets.first { $0.id == id }?.name ?? "シートが見つかりません"
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            tabButton(.learning, title: "学習")
            tabButton(.wordList, title: "単語一覧")
        }
    }

    private func tabButton(_ value: Tab, title: String) -> some View {
        let selected = tab == value
        return Button {
            tab = value
        } label: {
            VStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 15, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Color.primary : Color.secondary)
                Rectangle()
                    .fill(selected ? Theme.accent : Color.clear)
                    .frame(height: 2)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}
