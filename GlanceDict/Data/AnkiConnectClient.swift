import Foundation

/// Talks to the AnkiConnect add-on (version 6 API) on 127.0.0.1:8765. Anki must be open.
struct AnkiConnectClient {
    struct PushResult: Equatable {
        var added: Int
        /// Notes Anki already has in the deck.
        var skippedDuplicates: Int
        /// Notes Anki accepted for adding but did not return an id for.
        var failed: Int = 0
    }

    enum Failure: LocalizedError, Equatable {
        case unreachable
        case api(String)
        case noBasicNoteType

        var errorDescription: String? {
            switch self {
            case .unreachable: return "没有连上 Anki。请打开 Anki 并安装 AnkiConnect 插件（代码 2055492159），或者导出 TSV 文件后在 Anki 里导入。"
            case .api(let message): return "Anki 返回错误：\(message)"
            case .noBasicNoteType: return "Anki 里找不到「Basic / 问答题」笔记类型。"
            }
        }
    }

    static let endpoint = URL(string: "http://127.0.0.1:8765")!
    /// The stock two-field note type, under the names Anki gives it in English and Chinese.
    static let basicNoteTypeNames = ["Basic", "问答题", "基本", "基础"]

    var send: (URLRequest) async throws -> Data = { request in
        try await URLSession.shared.data(for: request).0
    }

    func deckNames() async throws -> [String] {
        try await invoke("deckNames") as? [String] ?? []
    }

    /// Adds one Basic note per row to `deck` (created if missing): the word on the front, the TSV's descriptive
    /// fields on the back, the row's tags as Anki tags. Words already in the deck are skipped.
    func push(_ rows: [TSVExporter.WordRow], toDeck deck: String) async throws -> PushResult {
        let noteTypes = try await invoke("modelNames") as? [String] ?? []
        guard let noteType = Self.basicNoteTypeNames.first(where: noteTypes.contains) else { throw Failure.noBasicNoteType }
        let fields = try await invoke("modelFieldNames", ["modelName": noteType]) as? [String] ?? []
        guard fields.count >= 2 else { throw Failure.noBasicNoteType }
        _ = try await invoke("createDeck", ["deck": deck])

        let notes = rows.map { Self.note(for: $0, deck: deck, noteType: noteType, front: fields[0], back: fields[1]) }
        let addable = try await invoke("canAddNotes", ["notes": notes]) as? [Bool] ?? []
        let newNotes = zip(notes, addable).filter { $0.1 }.map { $0.0 }
        let skippedDuplicates = rows.count - newNotes.count
        guard !newNotes.isEmpty else { return PushResult(added: 0, skippedDuplicates: skippedDuplicates) }
        let ids = try await invoke("addNotes", ["notes": newNotes]) as? [Any] ?? []
        let added = ids.filter { $0 is NSNumber }.count
        return PushResult(added: added, skippedDuplicates: skippedDuplicates, failed: newNotes.count - added)
    }

    private func invoke(_ action: String, _ params: [String: Any]? = nil) async throws -> Any {
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try Self.requestBody(action: action, params: params)
        let data: Data
        do {
            data = try await send(request)
        } catch is URLError {
            throw Failure.unreachable
        }
        return try Self.result(from: data)
    }

    // MARK: JSON

    static func requestBody(action: String, params: [String: Any]?) throws -> Data {
        var body: [String: Any] = ["action": action, "version": 6]
        if let params { body["params"] = params }
        return try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
    }

    static func note(for row: TSVExporter.WordRow, deck: String, noteType: String, front: String, back: String) -> [String: Any] {
        [
            "deckName": deck,
            "modelName": noteType,
            "fields": [front: TSVExporter.clean(row.word), back: backText(for: row)],
            "tags": TSVExporter.ankiTags(row.tags).split(separator: " ").map(String.init),
            "options": ["allowDuplicate": false, "duplicateScope": "deck"],
        ]
    }

    /// The same descriptive fields as the TSV, one per line.
    static func backText(for row: TSVExporter.WordRow) -> String {
        [row.phonetic.isEmpty ? "" : "/\(row.phonetic)/", row.meaning, row.englishDefinition, row.example, row.forms]
            .filter { !$0.isEmpty }
            .map(TSVExporter.clean)
            .joined(separator: "<br>")
    }

    /// A version 6 reply is `{"result": …, "error": null}`; `error` is a string, or a list for some batch actions.
    static func result(from data: Data) throws -> Any {
        guard let reply = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw Failure.api("无法解析的回复")
        }
        switch reply["error"] {
        case nil, is NSNull: return reply["result"] ?? NSNull()
        case let message as String: throw Failure.api(message)
        case let messages as [Any]: throw Failure.api(messages.map { "\($0)" }.joined(separator: "；"))
        case let other?: throw Failure.api("\(other)")
        }
    }
}
