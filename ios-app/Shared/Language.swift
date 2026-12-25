// Copyright (c) 2026 Omri Guez. All rights reserved.
import Foundation

struct Language: Identifiable, Hashable {
    let code: String
    let name: String
    let flag: String

    var id: String { code }
    var title: String { flag + " " + name }
    var isRTL: Bool { ["he", "ar", "fa", "ur"].contains(code) }

    static let all: [Language] = [
        Language(code: "he", name: "עברית", flag: "🇮🇱"),
        Language(code: "en", name: "English", flag: "🇬🇧"),
        Language(code: "ar", name: "العربية", flag: "🇸🇦"),
        Language(code: "ru", name: "Русский", flag: "🇷🇺"),
        Language(code: "fr", name: "Français", flag: "🇫🇷"),
        Language(code: "es", name: "Español", flag: "🇪🇸"),
        Language(code: "de", name: "Deutsch", flag: "🇩🇪"),
        Language(code: "it", name: "Italiano", flag: "🇮🇹"),
        Language(code: "pt", name: "Português", flag: "🇵🇹"),
        Language(code: "tr", name: "Türkçe", flag: "🇹🇷"),
        Language(code: "zh-CN", name: "简体中文", flag: "🇨🇳"),
        Language(code: "zh-TW", name: "繁體中文", flag: "🇹🇼"),
        Language(code: "ja", name: "日本語", flag: "🇯🇵"),
        Language(code: "ko", name: "한국어", flag: "🇰🇷"),
        Language(code: "hi", name: "हिन्दी", flag: "🇮🇳"),
        Language(code: "uk", name: "Українська", flag: "🇺🇦"),
        Language(code: "pl", name: "Polski", flag: "🇵🇱"),
        Language(code: "nl", name: "Nederlands", flag: "🇳🇱"),
        Language(code: "sv", name: "Svenska", flag: "🇸🇪"),
        Language(code: "da", name: "Dansk", flag: "🇩🇰"),
        Language(code: "fi", name: "Suomi", flag: "🇫🇮"),
        Language(code: "no", name: "Norsk", flag: "🇳🇴"),
        Language(code: "el", name: "Ελληνικά", flag: "🇬🇷"),
        Language(code: "cs", name: "Čeština", flag: "🇨🇿"),
        Language(code: "ro", name: "Română", flag: "🇷🇴"),
        Language(code: "hu", name: "Magyar", flag: "🇭🇺"),
        Language(code: "th", name: "ไทย", flag: "🇹🇭"),
        Language(code: "vi", name: "Tiếng Việt", flag: "🇻🇳"),
        Language(code: "id", name: "Bahasa Indonesia", flag: "🇮🇩"),
        Language(code: "fa", name: "فارسی", flag: "🇮🇷"),
        Language(code: "ur", name: "اردو", flag: "🇵🇰")
    ]

    static func find(_ code: String) -> Language {
        return all.first(where: { $0.code == code }) ?? all[1]
    }

    /// Maps a code a service reports (iw, nb, zh, zh-Hant…) to a code of the list, or nil when the list has no such language.
    static func normalize(_ raw: String) -> String? {
        var code = raw
        if code == "iw" { code = "he" }
        if code == "nb" || code == "nn" { code = "no" }
        if code == "zh" || code == "zh-Hans" { code = "zh-CN" }
        if code == "zh-Hant" { code = "zh-TW" }
        return all.contains(where: { $0.code == code }) ? code : nil
    }

    /// Default target: the device language (Spanish when the device is English, so the first translation is visible).
    static func deviceDefault() -> String {
        let preferred = Locale.preferredLanguages.first ?? "en"
        let lower = preferred.lowercased()
        if lower.hasPrefix("zh-hant") || lower.hasPrefix("zh-tw") || lower.hasPrefix("zh-hk") { return "zh-TW" }
        if lower.hasPrefix("zh") { return "zh-CN" }
        var base = lower.components(separatedBy: "-").first ?? "en"
        if base == "iw" { base = "he" }
        if base == "nb" || base == "nn" { base = "no" }
        if base == "en" { return "es" }
        return all.contains(where: { $0.code == base }) ? base : "es"
    }
}
