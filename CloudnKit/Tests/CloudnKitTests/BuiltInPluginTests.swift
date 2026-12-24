// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import XCTest
@testable import CloudnKit

final class BuiltInPluginTests: XCTestCase {
    private let link = "https://files.example.org/a.txt"

    private func plugin(_ id: String) throws -> BuiltInPlugin {
        try XCTUnwrap(BuiltInPlugin.catalog.get().first { $0.id == id })
    }

    func testEveryBundledExampleAndPermissionBoundary() throws {
        let plugins = try BuiltInPlugin.catalog.get()
        XCTAssertEqual(plugins.count, 16)
        XCTAssertEqual(Set(plugins.map(\.id)).count, plugins.count)
        let expected = "https://raw.githubusercontent.com/Darkspace-As/lanfetch/d31726848e6a927b47ffbc705568d5d7c365656b/docs/examples/LanFetch.meta4"
        for rule in plugins {
            let selection = try rule.parse(rule.example)
            XCTAssertEqual(selection.files.count, 1, rule.id)
            let item = try XCTUnwrap(selection.files.first)
            XCTAssertEqual(item.url, expected, rule.id)
            XCTAssertEqual(item.fileName, "LanFetch.meta4")
            XCTAssertEqual(item.restrictedURLs, [expected])
            XCTAssertTrue(item.headers.isEmpty)
            XCTAssertFalse(item.permitsSystemBackground)
            XCTAssertFalse(item.canRefresh)
            XCTAssertThrowsError(try rule.parse(""))
        }
    }

    func testOnlyDeclaredElements() throws {
        let text = "![image](\(link))\n[document](\(link).pdf)"
        XCTAssertEqual(try plugin("markdown-images").parse(text).files.map(\.url), [link])
        XCTAssertEqual(try plugin("markdown-links").parse(text).files.map(\.url), [link + ".pdf"])
        let html = "<IMG alt='file' data-src='\(link)'><source src='\(link).mp4'><a href='\(link).zip'>"
        XCTAssertEqual(try plugin("html-images").parse(html).files.map(\.url), [link])
        XCTAssertEqual(try plugin("html-media").parse(html).files.map(\.url), [link + ".mp4"])
        XCTAssertThrowsError(try plugin("html-captions").parse(html))
        XCTAssertThrowsError(try plugin("github").parse("https://github.com.other.org/org/repo/blob/main/a.txt"))
        XCTAssertThrowsError(try plugin("github").parse("https://github.com/org/repo/tree/main/folder"))
    }

    func testDuplicatesUnsafeAddressesAndLimits() throws {
        let rule = try plugin("direct")
        let bad = ["http://example.org/a", "https://example.org/a?token=123", "https://user:pass@example.org/a",
                   "https://example.org:443/a", "https://localhost/a", "https://127.0.0.1/a", "https://a.local/a",
                   "file:///etc/hosts", "https://example.org/../x", "https://example.org/", "https://example.org/x#part"]
        let good = try rule.parse(([link, link] + bad + [link + ".gz"]).joined(separator: "\r\n"))
        XCTAssertEqual(good.files.map(\.url), [link, link + ".gz"])
        XCTAssertEqual(good.rejected, bad.count)
        XCTAssertThrowsError(try rule.parse(String(repeating: "x", count: BuiltInPlugin.byteLimit + 1)))
        XCTAssertThrowsError(try rule.parse((0...128).map { link + String($0) }.joined(separator: "\n")))
        let json = try plugin("json-files")
        XCTAssertThrowsError(try json.parse("{malformed}"))
        XCTAssertThrowsError(try json.parse(String(repeating: "[", count: 40) + String(repeating: "]", count: 40)))
        XCTAssertThrowsError(try json.parse("{\"url\":\"\(link)?key=private\"}"))
    }
}
