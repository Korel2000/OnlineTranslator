// Copyright (c) 2026 Omri Guez. All rights reserved.
import Foundation
import Combine

enum AppConstants {
    static let appGroup = "group.com.omri.translator"
    static let supportURL = "https://korel2000.github.io/omrirepo/support/translator.html"
    static let privacyURL = "https://korel2000.github.io/omrirepo/privacy/translator.html"
}

final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults: UserDefaults

    @Published var targetCode: String {
        didSet { defaults.set(targetCode, forKey: "targetCode") }
    }

    /// "auto" means the service detects the language of the original.
    @Published var sourceCode: String {
        didSet { defaults.set(sourceCode, forKey: "sourceCode") }
    }

    var target: Language { Language.find(targetCode) }
    /// nil when the source language is detected automatically.
    var source: String? { sourceCode == "auto" ? nil : sourceCode }

    init() {
        // The app and the share extension share the choice through an App Group (falls back to private storage).
        defaults = UserDefaults(suiteName: AppConstants.appGroup) ?? UserDefaults.standard
        targetCode = defaults.string(forKey: "targetCode") ?? Language.deviceDefault()
        sourceCode = defaults.string(forKey: "sourceCode") ?? "auto"
    }
}

/// The recent translations of the Text tab, kept on this device only.
struct HistoryItem: Codable, Identifiable, Equatable {
    var id = UUID()
    let input: String
    let output: String
    let source: String
    let target: String
    let date: Date
}

final class HistoryStore: ObservableObject {
    static let shared = HistoryStore()

    @Published private(set) var items: [HistoryItem] = []
    private let key = "textHistory"
    private let maxItems = 30

    static var isEnabled: Bool {
        return UserDefaults.standard.object(forKey: "saveHistory") as? Bool ?? true
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([HistoryItem].self, from: data) {
            items = saved
        }
    }

    func record(input: String, output: String, source: String, target: String) {
        guard Self.isEnabled, input.count <= 800 else { return }
        var list = items
        // typing pauses create many near-identical entries: the newest one replaces its own earlier draft
        if let first = list.first, Date().timeIntervalSince(first.date) < 30,
           input.hasPrefix(first.input) || first.input.hasPrefix(input) {
            list.removeFirst()
        }
        list.removeAll { $0.input == input && $0.target == target }
        list.insert(HistoryItem(input: input, output: output, source: source, target: target, date: Date()), at: 0)
        if list.count > maxItems { list = Array(list.prefix(maxItems)) }
        items = list
        save()
    }

    func clear() {
        items = []
        UserDefaults.standard.removeObject(forKey: key)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) { UserDefaults.standard.set(data, forKey: key) }
    }
}
