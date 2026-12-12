import WebKit
import XCTest
@testable import GlanceDict

@MainActor
final class DictionaryRenderingTests: XCTestCase {
    /// Real XHTML has empty spans between headword syllables. HTML parsing used to
    /// nest all subsequent content inside the first hidden marker and truncate the entry.
    func testXHTMLPreservesVisibleDefinitionsAndSharedReadingScale() async throws {
        let xhtml = """
        <html><body><d:entry class="entry"><span class="hg"><span class="hw">ser<span class="hsb"/>endipity</span><span class="ph">phonetic</span></span><span class="x_xd0"><span class="pos"><span class="gp tg_pos">adjective </span></span><span class="df">a fortunate discovery<d:def/></span></span></d:entry></body></html>
        """
        for style in [LookupStyle.page, .panel] {
            let loaded = expectation(description: "dictionary loaded")
            let delegate = NavigationCompletion { loaded.fulfill() }
            let webView = WKWebView(frame: .init(x: 0, y: 0, width: 700, height: 800))
            webView.navigationDelegate = delegate
            let css = DictionaryHTMLStyle.css(fontURL: "", bodySize: AppSettings.defaultFontSize, style: style)
            webView.loadHTMLString("<style>\(css)</style>\(DictionaryHTMLView.body(of: xhtml))", baseURL: nil)
            await fulfillment(of: [loaded], timeout: 10)
            let result = try await webView.evaluateJavaScript("""
                ({ visible: document.body.innerText,
                   title: parseFloat(getComputedStyle(document.querySelector('.hw')).fontSize),
                   definition: parseFloat(getComputedStyle(document.querySelector('.df')).fontSize),
                   phonetic: parseFloat(getComputedStyle(document.querySelector('.ph')).fontSize),
                   posStyle: getComputedStyle(document.querySelector('.tg_pos')).fontStyle,
                   posSize: parseFloat(getComputedStyle(document.querySelector('.tg_pos')).fontSize) })
                """) as! [String: Any]
            XCTAssertTrue((result["visible"] as! String).contains("a fortunate discovery"))
            let reading = GD.Reading(style: style)
            XCTAssertEqual(result["title"] as! Double, Double(reading.headword), accuracy: 0.01)
            XCTAssertEqual(result["definition"] as! Double, Double(reading.definition), accuracy: 0.01)
            XCTAssertEqual(result["phonetic"] as! Double, Double(reading.phonetic), accuracy: 0.01)
            XCTAssertEqual(result["posStyle"] as! String, "italic")
            XCTAssertEqual(result["posSize"] as! Double, Double(reading.definition), accuracy: 0.01)
            _ = delegate // retain through the navigation callback
        }
    }
}

private final class NavigationCompletion: NSObject, WKNavigationDelegate {
    let complete: () -> Void
    init(complete: @escaping () -> Void) { self.complete = complete }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { complete() }
}
