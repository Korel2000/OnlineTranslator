// Copyright (c) 2026 Omri Guez. All rights reserved.
import Foundation

enum TranslationError: LocalizedError {
    case offline
    case failed

    var errorDescription: String? {
        switch self {
        case .offline: return NSLocalizedString("No internet connection.", comment: "")
        case .failed: return NSLocalizedString("The translation service did not answer. Try again in a moment.", comment: "")
        }
    }
}

/// Online translation with a small on-disk cache, so nothing is translated twice.
final class TranslationEngine {
    static let shared = TranslationEngine()

    private let session: URLSession
    private let lock = NSLock()
    private var cache: [String: String] = [:]
    private var dirty = false
    private let cacheURL: URL
    private let maxEntries = 8000

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.httpMaximumConnectionsPerHost = 6
        session = URLSession(configuration: config)

        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSTemporaryDirectory())
        cacheURL = dir.appendingPathComponent("translations.json")
        if let data = try? Data(contentsOf: cacheURL),
           let saved = try? JSONDecoder().decode([String: String].self, from: data) {
            cache = saved
        }
    }

    // MARK: Public

    /// Translates every text. Texts that cannot be translated come back unchanged; throws only if nothing could be translated.
    func translate(_ texts: [String], to language: String) async throws -> [String] {
        var results = texts
        var needed: [Int] = []
        for (i, text) in texts.enumerated() {
            if let hit = cached(text, language) { results[i] = hit }
            else if Self.shouldTranslate(text) { needed.append(i) }
        }
        if needed.isEmpty { return results }

        var successes = 0
        var lastError: Error = TranslationError.failed
        var index = 0
        let width = 6
        while index < needed.count {
            let slice = Array(needed[index ..< min(index + width, needed.count)])
            index += width
            await withTaskGroup(of: (Int, String?, Error?).self) { group in
                for i in slice {
                    let text = texts[i]
                    group.addTask { [self] in
                        do {
                            let t = try await self.translateOne(text, to: language)
                            return (i, t, nil)
                        } catch {
                            return (i, nil, error)
                        }
                    }
                }
                for await (i, value, error) in group {
                    if let value = value { results[i] = value; successes += 1 }
                    else if let error = error { lastError = error }
                }
            }
        }
        flush()
        if successes == 0 { throw lastError }
        return results
    }

    func translate(_ text: String, to language: String) async throws -> String {
        let out = try await translate([text], to: language)
        return out.first ?? text
    }

    func clearCache() {
        lock.lock(); cache = [:]; dirty = false; lock.unlock()
        try? FileManager.default.removeItem(at: cacheURL)
    }

    // MARK: Internals

    static func shouldTranslate(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count < 2 || trimmed.count > 1800 { return false }
        // numbers, prices, times: nothing to translate
        return trimmed.rangeOfCharacter(from: .letters) != nil
    }

    private func cacheKey(_ text: String, _ language: String) -> String { language + "|" + text }

    private func cached(_ text: String, _ language: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return cache[cacheKey(text, language)]
    }

    private func store(_ text: String, _ language: String, _ value: String) {
        lock.lock()
        if cache.count >= maxEntries {
            for key in cache.keys.prefix(2000) { cache.removeValue(forKey: key) }
        }
        cache[cacheKey(text, language)] = value
        dirty = true
        lock.unlock()
    }

    private func flush() {
        lock.lock()
        let snapshot = cache
        let needsWrite = dirty
        dirty = false
        lock.unlock()
        guard needsWrite, let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: cacheURL, options: .atomic)
    }

    private func translateOne(_ original: String, to language: String) async throws -> String {
        let trimmed = original.trimmingCharacters(in: .whitespacesAndNewlines)
        // ALL-CAPS words look like acronyms to the engine and often stay untranslated: send them in lower case
        let isCaps = trimmed.count >= 3 && trimmed == trimmed.uppercased() && trimmed != trimmed.lowercased()
        let toSend = isCaps ? trimmed.lowercased() : trimmed

        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard let encoded = toSend.addingPercentEncoding(withAllowedCharacters: allowed),
              let url = URL(string: "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=\(language)&dt=t&q=\(encoded)")
        else { throw TranslationError.failed }

        var lastError: Error = TranslationError.failed
        for attempt in 0 ..< 3 {
            do {
                var request = URLRequest(url: url)
                request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await session.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                if status == 429 || status >= 500 {
                    lastError = TranslationError.failed
                } else if status == 200, let text = Self.parse(data) {
                    let result = isCaps ? text.uppercased(with: Locale(identifier: language)) : text
                    store(original, language, result)
                    return result
                } else {
                    lastError = TranslationError.failed
                }
            } catch let error as URLError where error.code == .notConnectedToInternet || error.code == .dataNotAllowed {
                throw TranslationError.offline
            } catch {
                lastError = error
            }
            try? await Task.sleep(nanoseconds: UInt64(400_000_000) * UInt64(attempt + 1))
        }
        throw lastError
    }

    private static func parse(_ data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [Any],
              let segments = root.first as? [Any] else { return nil }
        var out = ""
        for segment in segments {
            if let parts = segment as? [Any], let piece = parts.first as? String { out += piece }
        }
        return out.isEmpty ? nil : out
    }
}
