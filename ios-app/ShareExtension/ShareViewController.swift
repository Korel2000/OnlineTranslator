// Copyright (c) 2026 Omri Guez. All rights reserved.
import UIKit
import SwiftUI

final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let model = ShareModel()
        let root = ShareRootView(model: model) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
        }
        let host = UIHostingController(rootView: root.environmentObject(AppSettings.shared))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)

        model.load(from: extensionContext)
    }
}

@MainActor
final class ShareModel: ObservableObject {
    enum Content {
        case loading
        case image(UIImage)
        case text(String)
        case unsupported
    }

    @Published var content: Content = .loading

    func load(from context: NSExtensionContext?) {
        let providers = (context?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        Task {
            for provider in providers where provider.hasItemConformingToTypeIdentifier("public.image") {
                if let image = await Self.loadImage(provider) { content = .image(image); return }
            }
            for provider in providers where provider.hasItemConformingToTypeIdentifier("public.plain-text") {
                if let text = await Self.loadText(provider) { content = .text(text); return }
            }
            content = .unsupported
        }
    }

    nonisolated private static func loadImage(_ provider: NSItemProvider) async -> UIImage? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: "public.image", options: nil) { item, _ in
                if let image = item as? UIImage {
                    continuation.resume(returning: image)
                } else if let url = item as? URL, let data = try? Data(contentsOf: url) {
                    continuation.resume(returning: UIImage(data: data))
                } else if let data = item as? Data {
                    continuation.resume(returning: UIImage(data: data))
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    nonisolated private static func loadText(_ provider: NSItemProvider) async -> String? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: "public.plain-text", options: nil) { item, _ in
                if let text = item as? String {
                    continuation.resume(returning: text)
                } else if let data = item as? Data {
                    continuation.resume(returning: String(data: data, encoding: .utf8))
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}

struct ShareRootView: View {
    @ObservedObject var model: ShareModel
    let close: () -> Void
    @EnvironmentObject private var settings: AppSettings

    @State private var translatedImage: UIImage?
    @State private var translatedText = ""
    @State private var busy = true
    @State private var status = ""
    @State private var errorText: String?
    @State private var noText = false
    @State private var saved = false
    @State private var saver = ImageSaver()

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {
                LanguageBar(source: $settings.sourceCode, target: $settings.targetCode).padding(.top, 6)

                ZStack {
                    switch model.content {
                    case .loading:
                        ProgressView()
                    case .unsupported:
                        Text("Nothing to translate here.").foregroundColor(.secondary)
                    case .image(let image):
                        ZoomableImageView(image: translatedImage ?? image)
                    case .text(let original):
                        ScrollView {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(original).foregroundColor(.secondary)
                                Divider()
                                Text(translatedText)
                                    .font(.title3)
                                    .frame(maxWidth: .infinity, alignment: settings.target.isRTL ? .trailing : .leading)
                                    .environment(\.layoutDirection, settings.target.isRTL ? .rightToLeft : .leftToRight)
                                    .textSelection(.enabled)
                            }
                            .padding()
                        }
                    }
                    if busy && !isLoading {
                        VStack(spacing: 10) {
                            ProgressView()
                            Text(status).font(.footnote)
                        }
                        .padding(18)
                        .background(.ultraThinMaterial)
                        .cornerRadius(14)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if let errorText = errorText {
                    Text(errorText).font(.footnote).foregroundColor(.red).padding(.horizontal)
                } else if noText {
                    Text("No text was found in this picture.").font(.footnote).foregroundColor(.secondary)
                }

                actions
            }
            .navigationTitle(Text("OnlineTranslator"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { close() } }
            }
        }
        .task(id: JobKey(content: contentKey, language: settings.targetCode + ">" + settings.sourceCode)) { await run() }
    }

    private var isLoading: Bool {
        if case .loading = model.content { return true }
        return false
    }

    private struct JobKey: Hashable {
        let content: String
        let language: String
    }

    private var contentKey: String {
        switch model.content {
        case .loading: return "loading"
        case .unsupported: return "none"
        case .image(let image): return "image-\(Int(image.size.width))x\(Int(image.size.height))"
        case .text(let text): return "text-\(text.hashValue)"
        }
    }

    @ViewBuilder private var actions: some View {
        switch model.content {
        case .image:
            if let image = translatedImage {
                HStack(spacing: 10) {
                    Button { saver.save(image) { saved = $0 } } label: {
                        Label(saved ? NSLocalizedString("Saved to Photos", comment: "") : NSLocalizedString("Save", comment: ""), systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .background(Color(.secondarySystemBackground)).cornerRadius(12)
                    }
                    Button { UIPasteboard.general.image = image } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .background(Color(.secondarySystemBackground)).cornerRadius(12)
                    }
                }
                .padding(.horizontal, 12).padding(.bottom, 8)
            }
        case .text:
            if !translatedText.isEmpty {
                Button { UIPasteboard.general.string = translatedText } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(Color(.secondarySystemBackground)).cornerRadius(12)
                }
                .padding(.horizontal, 12).padding(.bottom, 8)
            }
        default:
            EmptyView()
        }
    }

    private func run() async {
        errorText = nil
        noText = false
        switch model.content {
        case .loading, .unsupported:
            busy = false
        case .image(let image):
            busy = true
            defer { busy = false }
            do {
                let result = try await ImageTranslator.translate(image, to: settings.target, from: settings.source, maxSide: 1800) { text in
                    DispatchQueue.main.async { status = text }
                }
                if Task.isCancelled { return }
                translatedImage = result.translated
                noText = result.blockCount == 0
            } catch {
                if Task.isCancelled { return }
                errorText = error.localizedDescription
            }
        case .text(let original):
            busy = true
            defer { busy = false }
            do {
                let text = try await TranslationEngine.shared.translate(TranslationEngine.chunks(of: original), to: settings.targetCode, from: settings.source).joined(separator: "\n")
                if Task.isCancelled { return }
                translatedText = text
            } catch {
                if Task.isCancelled { return }
                errorText = error.localizedDescription
            }
        }
    }
}
