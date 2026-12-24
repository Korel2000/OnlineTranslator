// Copyright (c) 2026 Omri Guez. All rights reserved.
import SwiftUI

@main
struct OnlineTranslatorApp: App {
    @StateObject private var settings = AppSettings.shared

    init() {
        UITextView.appearance().backgroundColor = .clear
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
        }
    }
}

struct ContentView: View {
    @AppStorage("acceptedOnlineNotice") private var accepted = false

    var body: some View {
        TabView {
            ImageTranslateView()
                .tabItem { Label("Pictures", systemImage: "text.viewfinder") }
            TextTranslateView()
                .tabItem { Label("Text", systemImage: "character.bubble") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .alert(isPresented: Binding(get: { !accepted }, set: { _ in })) {
            Alert(
                title: Text("Online translation"),
                message: Text("To translate, the text is sent to an online translation service. Pictures stay on your device; only the text found in them is sent."),
                dismissButton: .default(Text("OK")) { accepted = true }
            )
        }
    }
}
