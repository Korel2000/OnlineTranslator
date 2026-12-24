// Copyright (c) 2026 Omri Guez. All rights reserved.
import SwiftUI
import AVFoundation

struct TextTranslateView: View {
    @EnvironmentObject private var settings: AppSettings

    @State private var input = ""
    @State private var output = ""
    @State private var busy = false
    @State private var errorText: String?
    @State private var showShare = false
    @State private var copied = false
    @State private var speaker = AVSpeechSynthesizer()

    private struct Job: Hashable {
        let text: String
        let language: String
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    LanguageButton(code: $settings.targetCode)

                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $input)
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
                        if !input.isEmpty {
                            Button { input = ""; output = "" } label: { Label("Clear", systemImage: "xmark.circle") }
                        }
                    }
                    .font(.subheadline)

                    if busy { ProgressView() }

                    if let errorText = errorText {
                        Text(errorText).font(.footnote).foregroundColor(.red)
                    }

                    if !output.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(output)
                                .font(.title3)
                                .frame(maxWidth: .infinity, alignment: settings.target.isRTL ? .trailing : .leading)
                                .multilineTextAlignment(settings.target.isRTL ? .trailing : .leading)
                                .environment(\.layoutDirection, settings.target.isRTL ? .rightToLeft : .leftToRight)
                                .textSelection(.enabled)
                            HStack(spacing: 22) {
                                Button { UIPasteboard.general.string = output; copied = true } label: {
                                    Label(copied ? NSLocalizedString("Copied", comment: "") : NSLocalizedString("Copy", comment: ""), systemImage: copied ? "checkmark" : "doc.on.doc")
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
                }
                .padding()
            }
            .navigationTitle(Text("Text"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(isPresented: $showShare) { ActivityView(items: [output]) }
        .task(id: Job(text: input, language: settings.targetCode)) { await translate() }
    }

    private func translate() async {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        copied = false
        if trimmed.isEmpty { output = ""; errorText = nil; return }
        // wait until the person stops typing
        try? await Task.sleep(nanoseconds: 600_000_000)
        if Task.isCancelled { return }
        busy = true
        defer { busy = false }
        do {
            let text = try await TranslationEngine.shared.translate(trimmed, to: settings.targetCode)
            if Task.isCancelled { return }
            output = text
            errorText = nil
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
