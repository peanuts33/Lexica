import SwiftUI
import UIKit
#if canImport(Translation)
import Translation
#endif

// MARK: - Availability

enum TranslationAvailability {
    static var isSupported: Bool {
        if #available(iOS 18.0, *) { return true }
        return false
    }
}

// MARK: - Request type passed to the gate

struct TranslateRequest: Equatable {
    let id: UUID
    let text: String
    init(_ text: String) {
        self.id = UUID()
        self.text = text
    }
}

// MARK: - Translation gate

/// Hidden view (zero-size) that drives on-device English→Japanese translation
/// via the Translation framework when iOS 18+ is available. Mount as a
/// background to any view that needs translation; trigger by assigning a
/// non-nil `TranslateRequest` to the binding.
struct TranslationGate: View {
    @Binding var request: TranslateRequest?
    let onResult: (String) -> Void
    let onError: (Error) -> Void

    var body: some View {
        Group {
            if #available(iOS 18.0, *) {
                TranslationGateView(request: $request, onResult: onResult, onError: onError)
            } else {
                EmptyView()
            }
        }
    }
}

#if canImport(Translation)
@available(iOS 18.0, *)
private struct TranslationGateView: View {
    @Binding var request: TranslateRequest?
    let onResult: (String) -> Void
    let onError: (Error) -> Void
    @State private var config: TranslationSession.Configuration?

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .onChange(of: request) { _, newValue in
                guard newValue != nil else { return }
                // Invalidate the existing configuration rather than building a new one:
                // two fresh configurations compare equal, so the task wouldn't run again.
                if config == nil {
                    config = TranslationSession.Configuration(
                        source: Locale.Language(identifier: "en"),
                        target: Locale.Language(identifier: "ja")
                    )
                } else {
                    config?.invalidate()
                }
            }
            .translationTask(config) { session in
                guard let current = request else { return }
                request = nil
                do {
                    let response = try await session.translate(current.text)
                    await MainActor.run { onResult(response.targetText) }
                } catch {
                    await MainActor.run { onError(error) }
                }
            }
    }
}
#else
@available(iOS 18.0, *)
private struct TranslationGateView: View {
    @Binding var request: TranslateRequest?
    let onResult: (String) -> Void
    let onError: (Error) -> Void
    var body: some View { EmptyView() }
}
#endif

// MARK: - Dictionary view

/// SwiftUI wrapper around `UIReferenceLibraryViewController` for showing the
/// iOS system dictionary for a given term.
struct DictionaryView: UIViewControllerRepresentable {
    let term: String
    func makeUIViewController(context: Context) -> UIReferenceLibraryViewController {
        UIReferenceLibraryViewController(term: term)
    }
    func updateUIViewController(_ uiViewController: UIReferenceLibraryViewController, context: Context) {}
}
