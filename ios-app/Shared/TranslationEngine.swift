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

/// One translated text, plus the language the service detected for the original (when it says).
struct BackendResult {
    let text: String
    let detected: String?
}

/// A translation service. It returns one result per text, in order; `nil` for a text it could not translate.
/// It throws only when nothing at all could be translated.
protocol TranslationBackend {
    func translate(_ texts: [String], to target: String, from source: String?) async throws -> [BackendResult?]
}

// MARK: - Official-API proxy (your own server in front of Google Cloud Translation or DeepL)

/// Talks to the small server in `server/` (see its README). The API key lives on that server, never in the app.
/// Request:  POST { "q": [texts], "target": "he", "source": "en" (optional) }
/// Answer:   { "translations": [ { "text": "...", "detected": "en" } ] }
struct ProxyBackend: TranslationBackend {
    let endpoint: URL
    let token: String?
    let session: URLSession

    private struct Reply: Decodable {
        struct Item: Decodable {
            let text: String
            let detected: String?
        }
        let translations: [Item]
    }

    func translate(_ texts: [String], to target: String, from source: String?) async throws -> [BackendResult?] {
        var results = [BackendResult?](repeating: nil, count: texts.count)
        var firstError: Error?
        var start = 0
        let chunkSize = 40
        while start < texts.count {
            let end = min(start + chunkSize, texts.count)
            let chunk = Array(texts[start ..< end])
            do {
                let items = try await post(chunk, to: target, from: source)
                for (k, item) in items.enumerated() where k < chunk.count {
                    results[start + k] = item
                }
            } catch TranslationError.offline {
                throw TranslationError.offline
            } catch {
                if firstError == nil { firstError = error }
            }
            start = end
        }
        if results.allSatisfy({ $0 == nil }) { throw firstError ?? TranslationError.failed }
        return results
    }

    private func post(_ chunk: [String], to target: String, from source: String?) async throws -> [BackendResult] {
        var body: [String: Any] = ["q": chunk, "target": target]
        if let source = source { body["source"] = source }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = token, !token.isEmpty { request.setValue(token, forHTTPHeaderField: "X-App-Token") }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        do {
            let (data, response) = try await session.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let reply = try? JSONDecoder().decode(Reply.self, from: data) else { throw TranslationError.failed }
            return reply.translations.map { BackendResult(text: $0.text, detected: $0.detected) }
        } catch let error as URLError where error.code == .notConnectedToInternet || error.code == .dataNotAllowed {
            throw TranslationError.offline
        }
    }
}

// MARK: - Public web endpoint (fallback)

struct GoogleWebBackend: TranslationBackend {
    let session: URLSession

    func translate(_ texts: [String], to target: String, from source: String?) async throws -> [BackendResult?] {
        var results = [BackendResult?](repeating: nil, count: texts.count)
        var lastError: Error = TranslationError.failed
        var index = 0
        let width = 6
        while index < texts.count {
            let slice = Array(index ..< min(index + width, texts.count))
            index += width
            await withTaskGroup(of: (Int, BackendResult?, Error?).self) { group in
                for i in slice {
                    let text = texts[i]
                    group.addTask {
                        do {
                            let value = try await self.translateOne(text, to: target, from: source)
                            return (i, value, nil)
                        } catch {
                            return (i, nil, error)
                        }
                    }
                }
                for await (i, value, error) in group {
                    if let value = value { results[i] = value }
                    else if let error = error { lastError = error }
                }
            }
            if let known = lastError as? TranslationError, known == .offline { break }
        }
        if results.allSatisfy({ $0 == nil }) { throw lastError }
        return results
    }

    private func translateOne(_ text: String, to target: String, from source: String?) async throws -> BackendResult {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard let encoded = text.addingPercentEncoding(withAllowedCharacters: allowed),
              let url = URL(string: "https://translate.googleapis.com/translate_a/single?client=gtx&sl=\(source ?? "auto")&tl=\(target)&dt=t&q=\(encoded)")
        else { throw TranslationError.failed }

        var lastError: Error = TranslationError.failed
        for attempt in 0 ..< 3 {
            do {
                var request = URLRequest(url: url)
                request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await session.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                if status == 200, let parsed = Self.parse(data) {
                    return parsed
                }
                lastError = TranslationError.failed
            } catch let error as URLError where error.code == .notConnectedToInternet || error.code == .dataNotAllowed {
                throw TranslationError.offline
            } catch {
                lastError = error
            }
            try? await Task.sleep(nanoseconds: UInt64(400_000_000) * UInt64(attempt + 1))
        }
        throw lastError
    }

    private static func parse(_ data: Data) -> BackendResult? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [Any],
              let segments = root.first as? [Any] else { return nil }
        var out = ""
        for segment in segments {
            if let parts = segment as? [Any], let piece = parts.first as? String { out += piece }
        }
        if out.isEmpty { return nil }
        let detected = root.count > 2 ? root[2] as? String : nil
        return BackendResult(text: out, detected: detected)
    }
}

// MARK: - Engine

/// Translation with a small on-disk cache, so nothing is translated twice.
/// Uses the server in `OTRTranslateEndpoint` (Info.plist) when one is configured, and the public web endpoint otherwise or as a fallback.
final class TranslationEngine {
    static let shared = TranslationEngine()

    private struct CacheEntry: Codable {
        let t: String
        let d: String?
    }

    private let lock = NSLock()
    private var cache: [String: CacheEntry] = [:]
    private var dirty = false
    private let cacheURL: URL
    private let maxEntries = 8000
    private let backends: [TranslationBackend]

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.httpMaximumConnectionsPerHost = 6
        let session = URLSession(configuration: config)

        var list: [TranslationBackend] = []
        if let endpoint = Self.configuredEndpoint() {
            let token = (Bundle.main.object(forInfoDictionaryKey: "OTRTranslateToken") as? String).flatMap { $0.contains("$(") ? nil : $0 }
            list.append(ProxyBackend(endpoint: endpoint, token: token, session: session))
        }
        list.append(GoogleWebBackend(session: session))
        backends = list

        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSTemporaryDirectory())
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("translations.json"))   // the old cache format
        cacheURL = dir.appendingPathComponent("translations-v2.json")
        if let data = try? Data(contentsOf: cacheURL),
           let saved = try? JSONDecoder().decode([String: CacheEntry].self, from: data) {
            cache = saved
        }
    }

    private static func configuredEndpoint() -> URL? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "OTRTranslateEndpoint") as? String else { return nil }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty || text.contains("$(") { return nil }
        guard let url = URL(string: text), url.scheme == "https" else { return nil }
        return url
    }

    // MARK: Public

    /// Translates every text. Texts that cannot be translated come back unchanged; throws only if nothing could be translated.
    func translateDetailed(_ texts: [String], to target: String, from source: String? = nil) async throws -> [BackendResult] {
        let src = (source == nil || source == "auto") ? nil : source
        var results = texts.map { BackendResult(text: $0, detected: nil) }

        // unique texts that still need the network: trimmed original -> positions
        var order: [String] = []
        var positions: [String: [Int]] = [:]
        for (i, text) in texts.enumerated() {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if let hit = cached(trimmed, target, src) { results[i] = hit; continue }
            guard Self.shouldTranslate(text) else { continue }
            if positions[trimmed] == nil { order.append(trimmed) }
            positions[trimmed, default: []].append(i)
        }
        if order.isEmpty { return results }

        // ALL-CAPS words look like acronyms to the engines and often stay untranslated: send them in lower case
        func isCaps(_ t: String) -> Bool { t.count >= 3 && t == t.uppercased() && t != t.lowercased() }
        let prepared = order.map { isCaps($0) ? $0.lowercased() : $0 }

        var answers = [BackendResult?](repeating: nil, count: order.count)
        var remaining = Array(order.indices)
        var lastError: Error = TranslationError.failed
        for backend in backends {
            if remaining.isEmpty { break }
            do {
                let out = try await backend.translate(remaining.map { prepared[$0] }, to: target, from: src)
                for (k, idx) in remaining.enumerated() where k < out.count {
                    if let value = out[k] { answers[idx] = value }
                }
                remaining = remaining.filter { answers[$0] == nil }
            } catch TranslationError.offline {
                throw TranslationError.offline
            } catch {
                lastError = error
            }
        }

        var successes = 0
        for (j, key) in order.enumerated() {
            guard let answer = answers[j] else { continue }
            successes += 1
            let text = isCaps(key) ? answer.text.uppercased(with: Locale(identifier: target)) : answer.text
            let final = BackendResult(text: text, detected: answer.detected)
            store(key, target, src, final)
            for i in positions[key] ?? [] { results[i] = final }
        }
        flush()
        if successes == 0 { throw lastError }
        return results
    }

    func translate(_ texts: [String], to target: String, from source: String? = nil) async throws -> [String] {
        return try await translateDetailed(texts, to: target, from: source).map { $0.text }
    }

    func translate(_ text: String, to target: String, from source: String? = nil) async throws -> String {
        let out = try await translate([text], to: target, from: source)
        return out.first ?? text
    }

    func clearCache() {
        lock.lock(); cache = [:]; dirty = false; lock.unlock()
        try? FileManager.default.removeItem(at: cacheURL)
    }

    // MARK: Helpers

    static func shouldTranslate(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count < 2 || trimmed.count > 1800 { return false }
        // numbers, prices, times: nothing to translate
        return trimmed.rangeOfCharacter(from: .letters) != nil
    }

    /// Cuts a long text into pieces the services accept, at line ends and sentence ends, keeping the order.
    static func chunks(of text: String, limit: Int = 1500) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= limit { return trimmed.isEmpty ? [] : [trimmed] }

        var pieces: [String] = []
        for line in trimmed.components(separatedBy: "\n") {
            if line.count <= limit { pieces.append(line); continue }
            var sentence = ""
            for character in line {
                sentence.append(character)
                if (".!?。！？".contains(character) && sentence.count >= limit / 2) || sentence.count >= limit {
                    pieces.append(sentence)
                    sentence = ""
                }
            }
            if !sentence.isEmpty { pieces.append(sentence) }
        }

        var out: [String] = []
        var current = ""
        for piece in pieces {
            if !current.isEmpty && current.count + piece.count + 1 > limit {
                out.append(current)
                current = piece
            } else {
                current = current.isEmpty ? piece : current + "\n" + piece
            }
        }
        if !current.isEmpty { out.append(current) }
        return out
    }

    private func cacheKey(_ text: String, _ target: String, _ source: String?) -> String {
        return (source ?? "auto") + ">" + target + "|" + text
    }

    private func cached(_ text: String, _ target: String, _ source: String?) -> BackendResult? {
        lock.lock(); defer { lock.unlock() }
        guard let entry = cache[cacheKey(text, target, source)] else { return nil }
        return BackendResult(text: entry.t, detected: entry.d)
    }

    private func store(_ text: String, _ target: String, _ source: String?, _ value: BackendResult) {
        lock.lock()
        if cache.count >= maxEntries {
            for key in cache.keys.prefix(2000) { cache.removeValue(forKey: key) }
        }
        cache[cacheKey(text, target, source)] = CacheEntry(t: value.text, d: value.detected)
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
}
