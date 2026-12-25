// Copyright (c) 2026 Omri Guez. All rights reserved.
import SwiftUI

struct ImageTranslateView: View {
    @EnvironmentObject private var settings: AppSettings

    @State private var source: UIImage?
    @State private var sourceVersion = 0
    @State private var result: ImageTranslation?
    @State private var showOriginal = false
    @State private var busy = false
    @State private var status = ""
    @State private var errorText: String?
    @State private var showPhotos = false
    @State private var showCamera = false
    @State private var showShare = false
    @State private var savedMessage: String?
    @State private var saver = ImageSaver()

    private struct Job: Hashable {
        let version: Int
        let language: String
        let source: String
    }

    private var shown: UIImage? {
        if showOriginal { return result?.original ?? source }
        return result?.translated ?? source
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {
                LanguageBar(source: $settings.sourceCode, target: $settings.targetCode)
                    .padding(.top, 4)

                ZStack {
                    if let image = shown {
                        ZoomableImageView(image: image)
                    } else {
                        emptyState
                    }
                    if busy {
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
                    Text(errorText).font(.footnote).foregroundColor(.red).multilineTextAlignment(.center).padding(.horizontal)
                } else if let result = result, result.blockCount == 0, !busy {
                    Text("No text was found in this picture.").font(.footnote).foregroundColor(.secondary)
                }

                controls
            }
            .padding(.bottom, 8)
            .navigationTitle(Text("Pictures"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(isPresented: $showPhotos) { PhotoPicker { setSource($0) } }
        .sheet(isPresented: $showCamera) { CameraPicker { setSource($0) } }
        .sheet(isPresented: $showShare) {
            if let image = result?.translated ?? source { ActivityView(items: [image]) }
        }
        .alert(item: Binding(get: { savedMessage.map { AlertText(text: $0) } }, set: { _ in savedMessage = nil })) { item in
            Alert(title: Text(item.text))
        }
        .task(id: Job(version: sourceVersion, language: settings.targetCode, source: settings.sourceCode)) { await run() }
    }

    private struct AlertText: Identifiable {
        let text: String
        var id: String { text }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "text.viewfinder").font(.system(size: 64)).foregroundColor(.accentColor)
            Text("Translate text inside any picture").font(.headline)
            Text("Choose a photo or a screenshot, or take a picture. The text in it is recognised and replaced with its translation.")
                .font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.center).padding(.horizontal, 32)
        }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            controlButton("photo.on.rectangle", "Photos") { showPhotos = true }
            if CameraPicker.isAvailable { controlButton("camera", "Camera") { showCamera = true } }
            if (result?.blockCount ?? 0) > 0 {
                controlButton(showOriginal ? "eye.slash" : "eye", showOriginal ? "Translated" : "Original") { showOriginal.toggle() }
                controlButton("square.and.arrow.down", "Save") { save() }
                controlButton("square.and.arrow.up", "Share") { showShare = true }
            }
        }
        .padding(.horizontal, 12)
    }

    private func controlButton(_ icon: String, _ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 20))
                Text(title).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(Color(.secondarySystemBackground))
            .cornerRadius(12)
        }
        .disabled(busy)
    }

    private func setSource(_ image: UIImage) {
        source = image
        result = nil
        showOriginal = false
        errorText = nil
        sourceVersion += 1
    }

    private func run() async {
        guard let image = source else { return }
        busy = true
        errorText = nil
        defer { busy = false }
        do {
            let output = try await ImageTranslator.translate(image, to: settings.target, from: settings.source) { text in
                DispatchQueue.main.async { status = text }
            }
            if Task.isCancelled { return }
            result = output
            showOriginal = false
            if output.blockCount > 0 { Haptics.success() }
        } catch is CancellationError {
            return
        } catch {
            if Task.isCancelled { return }
            errorText = error.localizedDescription
        }
    }

    private func save() {
        guard let image = result?.translated else { return }
        saver.save(image) { ok in
            savedMessage = ok ? NSLocalizedString("Saved to Photos", comment: "") : NSLocalizedString("Could not save the picture", comment: "")
        }
    }
}
