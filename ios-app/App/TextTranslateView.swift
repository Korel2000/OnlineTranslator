// Copyright (c) 2026 Omri Guez. All rights reserved.
import SwiftUI
import AVFoundation

struct TextTranslateView: View {
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var history = HistoryStore.shared

    @State private var input = ""
    @State private var output = ""
    @State private var detected: String?
    @State private var busy = false
    @State private var errorText: String?
    @State private var showShare = false
    @State private var copied = false
    @State private var speaker = AVSpeechSynthesizer()
    @FocusState private var focused: Bool

    private struct Job: Hashable {
        let text: String
        let target: String
        let source: String
    }

    private var swapTarget: String? {
        if let source = settings.source { return source }
        return detected.flatMap { Language.normalize($0) }
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    LanguageBar(source: $settings.sourceCode, target: $settings.targetCode,
                                onSwap: { swapLanguages() }, canSwap: swapTarget != nil)
                        .frame(maxWidth: .infinity)

                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $input)
                            .focused($focused)
                            .frame(minHeight: 140)
                            .padding(6)
                        if input.isEmpty {
                            Text("Type or paste text")
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 14)
                                .allowsHitTesting(false)
                        }
                    }
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(12)

                    HStack {
                        Button {
                            if let pasted = UIPasteboard.general.string { input = pasted }
                        } label: { Label("Paste", systemImage: "doc.on.clipboard") }
                        Spacer()
                        if let detected = detected, settings.sourceCode == "auto", !input.isEmpty,
                           let name = Locale.current.localizedString(forLanguageCode: detected) {
                            Text("Detected: \(name)").font(.footnote).foregroundColor(.secondary)
                            Spacer()
                        }
                        if !input.isEmpty {
                            Button { input = ""; output = ""; detected = nil } label: { Label("Clear", systemImage: "xmark.circle") }
                        }
                    }
                    .font(.subheadline)

                    if busy { ProgressView().frame(maxWidth: .infinity) }

                    if let errorText = errorText {
                        Text(errorText).font(.footnote).foregroundColor(.red)
                    }

                    if !output.isEmpty { resultCard }

                    if input.isEmpty && !history.items.isEmpty { historySection }
                }
                .padding()
            }
            .navigationTitle(Text("Text"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focused = false }
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(isPresented: $showShare) { ActivityView(items: [output]) }
        .task(id: Job(text: input, target: settings.targetCode, source: settings.sourceCode)) { await translate() }
    }

    // MARK: Pieces

    private var resultCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(output)
                .font(.title3)
                .frame(maxWidth: .infinity, alignment: settings.target.isRTL ? .trailing : .leading)
                .multilineTextAlignment(settings.target.isRTL ? .trailing : .leading)
                .environment(\.layoutDirection, settings.target.isRTL ? .rightToLeft : .leftToRight)
                .textSelection(.enabled)
            HStack(spacing: 22) {
                Button {
                    UIPasteboard.general.string = output
                    copied = true
                    Haptics.tap()
                } label: {
                    Label(copied ? NSLocalizedString("Copied", comment: "") : NSLocalizedString("Copy", comment: ""),
                          systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                Button { speak() } label: { Label("Listen", systemImage: "speaker.wave.2") }
                Button { showShare = true } label: { Label("Share", systemImage: "square.and.arrow.up") }
            }
            .font(.subheadline)
        }
        .padding(14)
        .background(Color(.secondarySystemBackground))
        .cornerRadius(12)
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Recent").font(.footnote.weight(.semibold)).foregroundColor(.secondary)
                Spacer()
                Button("Clear history") { history.clear() }.font(.footnote)
            }
            ForEach(history.items.prefix(10)) { item in
                Button {
                    input = item.input
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.input).font(.subheadline).foregroundColor(.primary).lineLimit(1)
                        Text(item.output).font(.footnote).foregroundColor(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(10)
                }
            }
        }
    }

    // MARK: Actions

    private func swapLanguages() {
        guard let newTarget = swapTarget else { return }
        let oldTarget = settings.targetCode
        let oldOutput = output
        settings.sourceCode = oldTarget
        settings.targetCode = newTarget
        input = oldOutput
        output = ""
        detected = nil
        Haptics.tap()
    }

    private func translate() async {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        copied = false
        if trimmed.isEmpty { output = ""; detected = nil; errorText = nil; return }
        // wait until the person stops typing
        try? await Task.sleep(nanoseconds: 600_000_000)
        if Task.isCancelled { return }
        busy = true
        defer { busy = false }
        do {
            let parts = TranslationEngine.chunks(of: trimmed)
            let results = try await TranslationEngine.shared.translateDetailed(parts, to: settings.targetCode, from: settings.source)
            if Task.isCancelled { return }
            let text = results.map { $0.text }.joined(separator: "\n")
            output = text
            detected = results.first?.detected
            errorText = nil
            history.record(input: trimmed, output: text, source: settings.sourceCode, target: settings.targetCode)
        } catch {
            if Task.isCancelled { return }
            errorText = error.localizedDescription
        }
    }

    private func speak() {
        speaker.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: output)
        utterance.voice = AVSpeechSynthesisVoice(language: settings.targetCode)
        speaker.speak(utterance)
    }
}
