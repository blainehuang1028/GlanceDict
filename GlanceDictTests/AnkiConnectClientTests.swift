import XCTest
@testable import GlanceDict

final class AnkiConnectClientTests: XCTestCase {
    private func row(_ word: String, tags: [String] = []) -> TSVExporter.WordRow {
        TSVExporter.WordRow(word: word, phonetic: "ˈhæpi", meaning: "adj. 快乐的\n幸福的", englishDefinition: "feeling pleasure",
                            example: "", forms: "比较级 happier", count: 1, lastLookup: Date(), tags: tags)
    }

    private func json(_ data: Data) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testRequestBodyIsVersion6() throws {
        let body = try AnkiConnectClient.requestBody(action: "deckNames", params: nil)
        XCTAssertEqual(String(decoding: body, as: UTF8.self), #"{"action":"deckNames","version":6}"#)
        let withParams = try json(AnkiConnectClient.requestBody(action: "createDeck", params: ["deck": "GlanceDict"]))
        XCTAssertEqual(withParams["params"] as? [String: String], ["deck": "GlanceDict"])
    }

    func testNoteHasWordOnTheFrontAndTheTSVFieldsOnTheBack() {
        let note = AnkiConnectClient.note(for: row("happy", tags: ["雅思", "phrasal verb"]), deck: "英语",
                                          noteType: "问答题", front: "正面", back: "背面")
        XCTAssertEqual(note["deckName"] as? String, "英语")
        XCTAssertEqual(note["modelName"] as? String, "问答题")
        XCTAssertEqual(note["fields"] as? [String: String],
                       ["正面": "happy", "背面": "/ˈhæpi/<br>adj. 快乐的<br>幸福的<br>feeling pleasure<br>比较级 happier"])
        XCTAssertEqual(note["tags"] as? [String], ["雅思", "phrasal_verb"])
        let options = note["options"] as? [String: Any]
        XCTAssertEqual(options?["allowDuplicate"] as? Bool, false)
        XCTAssertEqual(options?["duplicateScope"] as? String, "deck")
    }

    func testReplyParsing() throws {
        XCTAssertEqual(try AnkiConnectClient.result(from: Data(#"{"result":["Default"],"error":null}"#.utf8)) as? [String], ["Default"])
        XCTAssertThrowsError(try AnkiConnectClient.result(from: Data(#"{"result":null,"error":"deck was not found"}"#.utf8))) {
            XCTAssertEqual($0 as? AnkiConnectClient.Failure, .api("deck was not found"))
        }
        XCTAssertThrowsError(try AnkiConnectClient.result(from: Data(#"{"result":null,"error":["a","b"]}"#.utf8))) {
            XCTAssertEqual($0 as? AnkiConnectClient.Failure, .api("a；b"))
        }
        XCTAssertThrowsError(try AnkiConnectClient.result(from: Data("<html>".utf8)))
    }

    func testPushSkipsDuplicatesAndCountsAdded() async throws {
        var actions: [String] = []
        var addedNotes: [[String: Any]] = []
        var client = AnkiConnectClient()
        client.send = { request in
            let body = try self.json(XCTUnwrap(request.httpBody))
            let action = try XCTUnwrap(body["action"] as? String)
            actions.append(action)
            let params = body["params"] as? [String: Any]
            let result: Any
            switch action {
            case "modelNames": result = ["Cloze", "问答题"]
            case "modelFieldNames": result = ["正面", "背面"]
            case "createDeck": result = 1
            case "canAddNotes": result = [true, false, true]
            case "addNotes":
                addedNotes = params?["notes"] as? [[String: Any]] ?? []
                result = [11, NSNull()]
            default: XCTFail("unexpected \(action)"); result = NSNull()
            }
            return try JSONSerialization.data(withJSONObject: ["result": result, "error": NSNull()])
        }

        let pushed = try await client.push([row("happy"), row("went"), row("ephemeral")], toDeck: "英语")
        XCTAssertEqual(actions, ["modelNames", "modelFieldNames", "createDeck", "canAddNotes", "addNotes"])
        XCTAssertEqual(addedNotes.compactMap { ($0["fields"] as? [String: String])?["正面"] }, ["happy", "ephemeral"])
        XCTAssertEqual(pushed, .init(added: 1, skippedDuplicates: 1, failed: 1))
    }

    func testNoBasicNoteTypeIsReported() async {
        var client = AnkiConnectClient()
        client.send = { _ in Data(#"{"result":["Cloze"],"error":null}"#.utf8) }
        do {
            _ = try await client.push([row("happy")], toDeck: "英语")
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? AnkiConnectClient.Failure, .noBasicNoteType)
        }
    }

    func testConnectionRefusedMeansAnkiIsNotOpen() async {
        var client = AnkiConnectClient()
        client.send = { _ in throw URLError(.cannotConnectToHost) }
        do {
            _ = try await client.deckNames()
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? AnkiConnectClient.Failure, .unreachable)
        }
    }
}
