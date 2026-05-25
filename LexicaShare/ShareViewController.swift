import UIKit
import SwiftUI
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    private var hostingController: UIHostingController<ShareEntryView>?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        Task { @MainActor in
            let text = await loadSelectedText()
            self.present(initialText: text ?? "")
        }
    }

    // MARK: - Text extraction

    @MainActor
    private func loadSelectedText() async -> String? {
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []

        // 1. The simplest source: NSExtensionItem.attributedContentText.
        //    Apple Podcasts' transcript-share sets the selected text here, with the
        //    timestamp/URL as the attachment.
        for item in items {
            if let attr = item.attributedContentText, !attr.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return attr.string
            }
        }

        // 2. Walk every attachment, try each candidate UTI in order.
        let providers = items.flatMap { ($0.attachments ?? []) }
        let candidates: [String] = [
            UTType.plainText.identifier,
            UTType.utf8PlainText.identifier,
            "public.rtf",
            "public.rtfd",
            UTType.text.identifier,
            UTType.url.identifier,
        ]
        for typeID in candidates {
            for provider in providers where provider.hasItemConformingToTypeIdentifier(typeID) {
                if let text = await loadString(provider: provider, typeID: typeID) {
                    return text
                }
            }
        }

        // 3. Last resort: anything provider can give us.
        for provider in providers {
            let registered = provider.registeredTypeIdentifiers
            for typeID in registered {
                if let text = await loadString(provider: provider, typeID: typeID) {
                    return text
                }
            }
        }

        return nil
    }

    private func loadString(provider: NSItemProvider, typeID: String) async -> String? {
        await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            provider.loadItem(forTypeIdentifier: typeID, options: nil) { value, _ in
                continuation.resume(returning: Self.extractText(from: value))
            }
        }
    }

    private static func extractText(from value: NSSecureCoding?) -> String? {
        if let s = value as? String, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return s
        }
        if let attr = value as? NSAttributedString, !attr.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return attr.string
        }
        if let data = value as? Data {
            if let s = String(data: data, encoding: .utf8),
               !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return s
            }
            if let attr = try? NSAttributedString(data: data,
                                                  options: [.documentType: NSAttributedString.DocumentType.rtf],
                                                  documentAttributes: nil),
               !attr.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return attr.string
            }
        }
        return nil
    }

    // MARK: - Presentation

    private func present(initialText: String) {
        let trimmed = initialText.trimmingCharacters(in: .whitespacesAndNewlines)
        let entry = ShareEntryView(
            initialEnglish: trimmed,
            onCancel: { [weak self] in
                self?.extensionContext?.cancelRequest(withError: NSError(
                    domain: "Lexica", code: -1, userInfo: nil))
            },
            onSave: { [weak self] in
                self?.extensionContext?.completeRequest(returningItems: [])
            }
        )
        let host = UIHostingController(rootView: entry)
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        hostingController = host
    }
}
