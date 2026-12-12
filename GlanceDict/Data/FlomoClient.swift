import Foundation
import Security

/// Sends vocabulary words to flomo as memos through the user's own API address (a flomo PRO feature).
///
/// flomo's official help confirms only that the API exists, needs PRO and must be kept private. The request and
/// reply format below comes from third-party implementations and has not been checked against a real address:
/// POST `https://flomoapp.com/iwh/<id>/<token>/` with JSON `{"content": "..."}`, replying JSON where
/// `code == 0` means success and `message` explains a failure.
struct FlomoClient {
    struct PushOutcome: Equatable {
        var sent: Int
        /// Why the first failing memo failed; the memos after it were not sent.
        var failure: String?
    }

    enum Failure: LocalizedError, Equatable {
        case invalidEndpoint
        case api(String)

        var errorDescription: String? {
            switch self {
            case .invalidEndpoint: return "这不是 flomo 的 API 地址。地址应以 https://flomoapp.com/ 开头，在 flomo 菜单「API 及第三方工具」里复制。"
            case .api(let message): return message
            }
        }
    }

    static let appTag = "GlanceDict"
    /// Above this many memos, warn that flomo may rate-limit the API.
    static let largeBatchCount = 50

    var send: (URLRequest) async throws -> Data = { request in
        try await URLSession.shared.data(for: request).0
    }

    /// Sends one memo per row, in order, and stops at the first failure.
    func push(_ rows: [TSVExporter.WordRow], to endpoint: URL, progress: @MainActor (Int) -> Void = { _ in }) async -> PushOutcome {
        for (index, row) in rows.enumerated() {
            do {
                let data = try await send(Self.request(endpoint: endpoint, content: Self.memoContent(for: row)))
                try Self.checkReply(data)
            } catch {
                return PushOutcome(sent: index, failure: "「\(row.word)」发送失败：\(error.localizedDescription)")
            }
            await progress(index + 1)
        }
        return PushOutcome(sent: rows.count, failure: nil)
    }

    // MARK: Format

    /// Accepts only https addresses on flomoapp.com, so a pasted address is never sent anywhere else.
    static func validatedEndpoint(_ text: String) throws -> URL {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https", url.host?.lowercased() == "flomoapp.com"
        else { throw Failure.invalidEndpoint }
        return url
    }

    /// The address with its secret path hidden except the last four characters.
    static func maskedEndpoint(_ url: URL) -> String {
        let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return "https://flomoapp.com/••••••" + path.suffix(4) + "/"
    }

    static func request(endpoint: URL, content: String) throws -> URLRequest {
        var request = URLRequest(url: endpoint, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["content": content])
        return request
    }

    /// The word, its phonetic and Chinese meaning, then a blank line and the tags.
    static func memoContent(for row: TSVExporter.WordRow) -> String {
        let lines = [row.word, row.phonetic.isEmpty ? "" : "/\(row.phonetic)/", row.meaning].filter { !$0.isEmpty }
        return (lines + ["", tagLine(row.tags)]).joined(separator: "\n")
    }

    /// `#GlanceDict` plus the word's own tags, separated by spaces.
    static func tagLine(_ tags: [String]) -> String {
        var seen: Set<String> = []
        return ([appTag] + tags).compactMap(flomoTag).filter { seen.insert($0.lowercased()).inserted }
            .map { "#" + $0 }.joined(separator: " ")
    }

    /// flomo tags end at whitespace and should avoid emoji and symbols: spaces become underscores, and only letters,
    /// digits, `_` and `/` (flomo's sub-tag separator) are kept. nil when nothing is left.
    static func flomoTag(_ tag: String) -> String? {
        let joined = tag.split(whereSeparator: \.isWhitespace).joined(separator: "_")
        let kept = String(joined.filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "/" })
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return kept.isEmpty ? nil : kept
    }

    /// `code` decides success; `message` is shown to the user as flomo wrote it.
    static func checkReply(_ data: Data) throws {
        guard let reply = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let code = reply["code"] as? NSNumber
        else { throw Failure.api("flomo 返回了无法解析的回复") }
        guard code.intValue == 0 else {
            throw Failure.api(reply["message"] as? String ?? "flomo 返回错误（code \(code.intValue)）")
        }
    }
}

/// The flomo API address in the login keychain. It works like a password, so it is not kept in UserDefaults.
enum FlomoKeychain {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.blaine.glancedict.flomo",
        kSecAttrAccount as String: "api",
    ]

    static func load() -> URL? {
        var query = query
        query[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8).flatMap(URL.init(string:))
    }

    static func save(_ url: URL) throws {
        SecItemDelete(query as CFDictionary)
        var attributes = query
        attributes[kSecValueData as String] = Data(url.absoluteString.utf8)
        try check(SecItemAdd(attributes as CFDictionary, nil))
    }

    static func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }

    private static func check(_ status: OSStatus) throws {
        guard status != errSecSuccess else { return }
        let message = SecCopyErrorMessageString(status, nil) as String? ?? "OSStatus \(status)"
        throw FlomoClient.Failure.api("钥匙串操作失败：\(message)")
    }
}
