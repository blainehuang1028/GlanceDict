import XCTest
@testable import GlanceDict

final class FlomoClientTests: XCTestCase {
    private let endpoint = URL(string: "https://flomoapp.com/iwh/MTIz/abcd1234ef/")!

    private func row(_ word: String, phonetic: String = "ˈhæpi", tags: [String] = []) -> TSVExporter.WordRow {
        TSVExporter.WordRow(word: word, phonetic: phonetic, meaning: "adj. 快乐的", englishDefinition: "feeling pleasure",
                            example: "", forms: "", count: 1, lastLookup: Date(), tags: tags)
    }

    func testEndpointMustBeHTTPSOnFlomo() throws {
        XCTAssertEqual(try FlomoClient.validatedEndpoint("  \(endpoint.absoluteString)\n"), endpoint)
        for bad in ["http://flomoapp.com/iwh/MTIz/abcd/", "https://flomoapp.com.evil.com/iwh/1/2/",
                    "https://evil.com/flomoapp.com/", "flomoapp.com/iwh/1/2/", ""] {
            XCTAssertThrowsError(try FlomoClient.validatedEndpoint(bad), bad) {
                XCTAssertEqual($0 as? FlomoClient.Failure, .invalidEndpoint)
            }
        }
    }

    func testMaskedEndpointHidesTheSecretPath() {
        let masked = FlomoClient.maskedEndpoint(endpoint)
        XCTAssertEqual(masked, "https://flomoapp.com/••••••34ef/")
        XCTAssertFalse(masked.contains("MTIz"))
    }

    func testRequestPostsJSONContent() throws {
        let request = try FlomoClient.request(endpoint: endpoint, content: "happy\n\n#GlanceDict")
        XCTAssertEqual(request.url, endpoint)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: String])
        XCTAssertEqual(body, ["content": "happy\n\n#GlanceDict"])
    }

    func testMemoHasWordPhoneticMeaningAndTags() {
        XCTAssertEqual(FlomoClient.memoContent(for: row("happy", tags: ["雅思", "phrasal verb"])),
                       "happy\n/ˈhæpi/\nadj. 快乐的\n\n#GlanceDict #雅思 #phrasal_verb")
        XCTAssertEqual(FlomoClient.memoContent(for: row("went", phonetic: "")), "went\nadj. 快乐的\n\n#GlanceDict")
    }

    func testTagsLoseSymbolsAndEmojiAndDuplicates() {
        XCTAssertEqual(FlomoClient.tagLine(["#阅读!", "雅思/口语", "🔥", "glancedict", "  a  b "]),
                       "#GlanceDict #阅读 #雅思/口语 #a_b")
        XCTAssertNil(FlomoClient.flomoTag("#!🙂"))
    }

    func testReplyIsJudgedByCode() throws {
        XCTAssertNoThrow(try FlomoClient.checkReply(Data(#"{"code":0,"message":"已记录"}"#.utf8)))
        XCTAssertThrowsError(try FlomoClient.checkReply(Data(#"{"code":-1,"message":"API 已失效"}"#.utf8))) {
            XCTAssertEqual($0 as? FlomoClient.Failure, .api("API 已失效"))
        }
        XCTAssertThrowsError(try FlomoClient.checkReply(Data(#"{"code":-2}"#.utf8))) {
            XCTAssertEqual($0 as? FlomoClient.Failure, .api("flomo 返回错误（code -2）"))
        }
        XCTAssertThrowsError(try FlomoClient.checkReply(Data("<html>".utf8)))
    }

    @MainActor
    func testPushSendsInOrderAndStopsAtFirstFailure() async {
        var contents: [String] = []
        var client = FlomoClient()
        client.send = { request in
            let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: String]
            contents.append(body["content"]!)
            return Data((contents.count == 2 ? #"{"code":-1,"message":"今日调用次数已用完"}"# : #"{"code":0}"#).utf8)
        }
        var progress: [Int] = []
        let outcome = await client.push([row("one"), row("two"), row("three")], to: endpoint) { progress.append($0) }
        XCTAssertEqual(contents.map { $0.components(separatedBy: "\n")[0] }, ["one", "two"])
        XCTAssertEqual(progress, [1])
        XCTAssertEqual(outcome, FlomoClient.PushOutcome(sent: 1, failure: "「two」发送失败：今日调用次数已用完"))
    }
}
