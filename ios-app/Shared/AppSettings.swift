// Copyright (c) 2026 Omri Guez. All rights reserved.
import Foundation
import Combine

enum AppConstants {
    static let appGroup = "group.com.omri.translator"
    static let privacyURL = "https://korel2000.github.io/omrirepo/privacy/translator.html"
}

final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults: UserDefaults

    @Published var targetCode: String {
        didSet { defaults.set(targetCode, forKey: "targetCode") }
    }

    var target: Language { Language.find(targetCode) }

    init() {
        // The app and the share extension share the choice through an App Group (falls back to private storage).
        defaults = UserDefaults(suiteName: AppConstants.appGroup) ?? UserDefaults.standard
        targetCode = defaults.string(forKey: "targetCode") ?? Language.deviceDefault()
    }
}
