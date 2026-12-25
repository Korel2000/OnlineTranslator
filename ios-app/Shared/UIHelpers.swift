// Copyright (c) 2026 Omri Guez. All rights reserved.
import SwiftUI
import UIKit
import PhotosUI

// MARK: Zoomable image

struct ZoomableImageView: UIViewRepresentable {
    let image: UIImage

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIScrollView {
        let scroll = UIScrollView()
        scroll.minimumZoomScale = 1
        scroll.maximumZoomScale = 6
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.delegate = context.coordinator
        scroll.backgroundColor = .clear

        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        imageView.frame = scroll.bounds
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scroll.addSubview(imageView)
        context.coordinator.imageView = imageView

        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        scroll.addGestureRecognizer(doubleTap)
        return scroll
    }

    func updateUIView(_ scroll: UIScrollView, context: Context) {
        context.coordinator.imageView?.image = image
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        var imageView: UIImageView?

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

        @objc func doubleTapped(_ gesture: UITapGestureRecognizer) {
            guard let scroll = gesture.view as? UIScrollView else { return }
            if scroll.zoomScale > 1.01 {
                scroll.setZoomScale(1, animated: true)
            } else {
                let point = gesture.location(in: imageView)
                let size = CGSize(width: scroll.bounds.width / 2.5, height: scroll.bounds.height / 2.5)
                scroll.zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: true)
            }
        }
    }
}

// MARK: Photo library picker (works on iOS 15)

struct PhotoPicker: UIViewControllerRepresentable {
    let onPick: (UIImage) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onPick: (UIImage) -> Void
        init(onPick: @escaping (UIImage) -> Void) { self.onPick = onPick }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard let provider = results.first?.itemProvider, provider.canLoadObject(ofClass: UIImage.self) else { return }
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                guard let image = object as? UIImage else { return }
                DispatchQueue.main.async { self.onPick(image) }
            }
        }
    }
}

// MARK: Camera

struct CameraPicker: UIViewControllerRepresentable {
    let onPick: (UIImage) -> Void
    @Environment(\.presentationMode) private var presentation

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onPick(image) }
            parent.presentation.wrappedValue.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.presentation.wrappedValue.dismiss()
        }
    }
}

// MARK: Share sheet and saving

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

final class ImageSaver: NSObject {
    private var completion: ((Bool) -> Void)?

    func save(_ image: UIImage, completion: @escaping (Bool) -> Void) {
        self.completion = completion
        UIImageWriteToSavedPhotosAlbum(image, self, #selector(finished(_:didFinishSavingWithError:contextInfo:)), nil)
    }

    @objc private func finished(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeRawPointer) {
        completion?(error == nil)
        completion = nil
    }
}

// MARK: Language picker

struct LanguagePickerView: View {
    @Binding var selection: String
    var allowsAuto = false
    @Environment(\.presentationMode) private var presentation
    @State private var query = ""

    private var filtered: [Language] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty { return Language.all }
        return Language.all.filter { $0.name.lowercased().contains(q) || $0.code.lowercased().contains(q) }
    }

    private func row(_ title: String, code: String) -> some View {
        Button {
            selection = code
            presentation.wrappedValue.dismiss()
        } label: {
            HStack {
                Text(title).foregroundColor(.primary)
                Spacer()
                if code == selection { Image(systemName: "checkmark").foregroundColor(.accentColor) }
            }
        }
    }

    var body: some View {
        NavigationView {
            List {
                if allowsAuto && query.isEmpty {
                    row("🌐 " + NSLocalizedString("Auto-detect", comment: ""), code: "auto")
                }
                ForEach(filtered) { language in
                    row(language.title, code: language.code)
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always))
            .navigationTitle(Text(LocalizedStringKey(allowsAuto ? "Translate from" : "Translate to")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { presentation.wrappedValue.dismiss() }
                }
            }
        }
    }
}

struct LanguageButton: View {
    @Binding var code: String
    var allowsAuto = false
    @State private var showing = false

    private var title: String {
        return code == "auto" ? "🌐 " + NSLocalizedString("Auto-detect", comment: "") : Language.find(code).title
    }

    var body: some View {
        Button { showing = true } label: {
            HStack(spacing: 6) {
                Text(title).fontWeight(.semibold).lineLimit(1).minimumScaleFactor(0.6)
                Image(systemName: "chevron.down").font(.caption)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color(.secondarySystemBackground))
            .clipShape(Capsule())
        }
        .accessibilityLabel(Text(LocalizedStringKey(allowsAuto ? "Translate from" : "Translate to")))
        .accessibilityValue(Text(title))
        .sheet(isPresented: $showing) { LanguagePickerView(selection: $code, allowsAuto: allowsAuto) }
    }
}

/// "from  ⇄  to" row used by the Pictures and Text tabs.
struct LanguageBar: View {
    @Binding var source: String
    @Binding var target: String
    var onSwap: (() -> Void)?
    var canSwap = true

    var body: some View {
        HStack(spacing: 8) {
            LanguageButton(code: $source, allowsAuto: true)
            if let onSwap = onSwap {
                Button(action: onSwap) {
                    Image(systemName: "arrow.left.arrow.right").font(.body.weight(.semibold))
                }
                .disabled(!canSwap)
                .accessibilityLabel(Text("Swap languages"))
            } else {
                Image(systemName: "arrow.forward").foregroundColor(.secondary)
            }
            LanguageButton(code: $target)
        }
    }
}

enum Haptics {
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
}
