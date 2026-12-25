// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import XCTest
@testable import CloudnKit

final class TransferEvidenceTests: XCTestCase {
    func testEvidenceIsOptInRedactedBoundedAndRecoverable() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let recorder = TransferEvidence()
        recorder.configure(at: url)
        recorder.record(.background)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        recorder.start()
        let request = DownloadRequest(url: "https://private.invalid/a?token=abcdef", headers: ["Cookie":"secret"],
                                      fileName: "confidential.pptx", source: "my-account")
        let item = DownloadItem(request: request)
        for _ in 0..<245 { recorder.record(.range, item: item, bytes: 566, offset: 123, status: 206) }
        recorder.stop()
        recorder.record(.session, source: .note)
        let other = TransferEvidence()
        other.configure(at: url)
        let saved = other.snapshot()
        XCTAssertFalse(saved.active)
        XCTAssertEqual(saved.lines.count, 240)
        XCTAssertTrue(saved.lines.allSatisfy { $0.contains("#1") && $0.contains("HTTP 206") && $0.contains("起点 123") })
        let stored = try String(contentsOf: url, encoding: .utf8)
        for forbidden in ["private.invalid", "abcdef", "Cookie", "secret", "confidential", "my-account", item.id.uuidString] {
            XCTAssertFalse(stored.contains(forbidden))
        }
        try other.clear()
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertTrue(other.snapshot().lines.isEmpty)
    }

    func testAuthenticatedPageNeedsPositiveEvidenceAnd115LoginCodeVariants() throws {
        for html in ["<html>waiting</html>", "<script>window.__INITIAL_STATE__={}</script>",
                     #"<script>window.__INITIAL_STATE__={"user":{"loggedIn":false}}</script>"#] {
            XCTAssertFalse(XiaohongshuParser.authenticatedPage(html))
        }
        XCTAssertTrue(XiaohongshuParser.authenticatedPage(#"<script>window.__INITIAL_STATE__={"user":{"loggedIn":true}}</script>"#))
        for field in ["errNo","code","errcode","errno"] {
            let json = JSON.object(["state":false, field:990001])
            XCTAssertThrowsError(try Pan115Resolver.check(json, fallback:"error")) {
                XCTAssertEqual(($0 as? CloudnError)?.code, 990001)
            }
        }
    }

    func testBiliSelectsUsableAACAndNoAccountOnCDN() throws {
        let data = try XCTUnwrap(JSON(text: #"""
        {"video":[{"id":80,"codecid":7,"base_url":"https://v/video"}],
         "audio":[{"codecs":"flac","bandwidth":1000,"baseUrl":"https://a/flac"},
                  {"codecs":"mp4a.40.2","bandwidth":990,"baseUrl":""},
                  {"codecs":"mp4a.40.2","bandwidth":192,"baseUrl":"https://a/audio"}]}
        """#))
        XCTAssertEqual(BilibiliParser.dashChoices(data).map(\.audio), ["https://a/audio"])
        let play = try XCTUnwrap(JSON(text: #"{"data":{"durl":[{"url":"https://v/track"}]}}"#))
        let file = try BilibiliParser.progressiveMedia(play, base:"v", cookie:"SESSDATA=test")
        XCTAssertNil(file.headers["Cookie"])
        XCTAssertNotNil(BilibiliParser.headers("SESSDATA=test")["Cookie"])
    }

    func testOnlyPublicMediaRefererCanReachSystemSession() {
        var request = DownloadRequest(url:"https://cdn.example/1", headers:["Referer":"https://www.xiaohongshu.com/"],
                                      fileName:"note.jpg", source:VideoPlatform.xiaohongshu.displayName)
        XCTAssertTrue(request.permitsSystemBackground)
        request.headers["Cookie"] = "secret"
        XCTAssertFalse(request.permitsSystemBackground)
        request.headers = ["Referer":"https://www.xiaohongshu.com/explore/?token=secret"]
        XCTAssertFalse(request.permitsSystemBackground)
    }
}
