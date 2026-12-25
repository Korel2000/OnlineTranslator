// Copyright (c) 2026 Omri Guez. All rights reserved.
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var cleared = false
    @AppStorage("saveHistory") private var saveHistory = true
    @StateObject private var history = HistoryStore.shared

    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return b.isEmpty ? v : "\(v) (\(b))"
    }

    var body: some View {
        NavigationView {
            Form {
                Section {
                    NavigationLink(destination: LanguageListView(selection: $settings.targetCode)) {
                        HStack {
                            Text("Translate to")
                            Spacer()
                            Text(settings.target.title).foregroundColor(.secondary)
                        }
                    }
                } footer: {
                    Text("The same language is used by the Share extension: in any app, tap Share, then OnlineTranslator.")
                }

                Section {
                    Toggle("Keep recent translations", isOn: $saveHistory)
                    if !history.items.isEmpty {
                        Button("Clear history") { history.clear() }
                    }
                } footer: {
                    Text("Recent translations of the Text tab are kept on this device only.")
                }

                Section {
                    Button(cleared ? NSLocalizedString("Cache cleared", comment: "") : NSLocalizedString("Clear translation cache", comment: "")) {
                        TranslationEngine.shared.clearCache()
                        cleared = true
                    }
                } footer: {
                    Text("Translations are kept on this device so the same text is never translated twice.")
                }

                Section {
                    Text("Text is translated by an online service. Only the text (found in pictures or typed by you) is sent. Pictures never leave your device.")
                        .font(.footnote)
                    if let url = URL(string: AppConstants.privacyURL) {
                        Link("Privacy policy", destination: url)
                    }
                    if let url = URL(string: AppConstants.supportURL) {
                        Link("Support", destination: url)
                    }
                } header: {
                    Text("Privacy")
                }

                Section {
                    HStack { Text("Version"); Spacer(); Text(version).foregroundColor(.secondary) }
                    HStack { Text("Created by"); Spacer(); Text("Omri Guez").foregroundColor(.secondary) }
                } header: {
                    Text("About")
                }
            }
            .navigationTitle(Text("Settings"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

struct LanguageListView: View {
    @Binding var selection: String
    @Environment(\.presentationMode) private var presentation

    var body: some View {
        List(Language.all) { language in
            Button {
                selection = language.code
                presentation.wrappedValue.dismiss()
            } label: {
                HStack {
                    Text(language.title).foregroundColor(.primary)
                    Spacer()
                    if language.code == selection { Image(systemName: "checkmark").foregroundColor(.accentColor) }
                }
            }
        }
        .navigationTitle(Text("Translate to"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
