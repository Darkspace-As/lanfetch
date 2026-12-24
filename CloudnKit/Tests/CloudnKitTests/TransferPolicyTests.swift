import XCTest
@testable import CloudnKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class TransferPolicyTests: XCTestCase {
    func testBackgroundRequiresPlainFilesWithoutCredentials() {
        var task = DownloadRequest(url: "https://example.org/path", fileName: "a")
        task.headers = ["User-Agent": "LanFetch"]
        XCTAssertTrue(task.permitsSystemBackground)
        for key in ["Authorization", "cookie", "Referer", "X-API-Key", "Proxy-Authorization"] {
            task.headers = [key: "private"]
            XCTAssertFalse(task.permitsSystemBackground)
        }
        task.headers = [:]
        task.restrictedURLs = [task.url]
        XCTAssertFalse(task.permitsSystemBackground)
        task.restrictedURLs = nil
        task.wifiOnly = true
        XCTAssertFalse(task.permitsSystemBackground)
        task.wifiOnly = nil
        task.url = "https://u:p@example.org/path"
        XCTAssertFalse(task.permitsSystemBackground)
    }

    func testStrongValidatorsAndRanges() {
        XCTAssertNil(RangeTransfer.strongTag(["etag": "W/\"x\""]))
        XCTAssertNil(RangeTransfer.strongTag(["etag": "\"a\", \"b\""]))
        XCTAssertEqual(RangeTransfer.strongTag(["etag": "\"x\""]), "\"x\"")
        XCTAssertFalse(RangeTransfer.validRange("bytes 0-4/8", start: 1, end: 4, total: 8))
        XCTAssertTrue(RangeTransfer.validRange("Bytes 0-4/8", start: 0, end: 4, total: 8))
    }

    func testPriorityStableOrdering() throws {
        let base = DownloadRequest(url: "https://example.org", fileName: "a")
        let first = DownloadItem(request: base)
        var high = DownloadItem(request: base)
        high.request.queuePriority = 1
        let last = DownloadItem(request: base)
        let ordered = DownloadEngine.pending([last,high,first])
        XCTAssertEqual(ordered.map(\.id), [high.id, first.id, last.id])
        XCTAssertEqual(try JSONDecoder().decode(DownloadItem.self, from: JSONEncoder().encode(high)).request.queuePriority, 1)
    }

    func testIndependentControls() {
        var settings = DownloadSettings()
        settings.adaptiveConnections = true
        settings.initialSegments = 16
        var request = DownloadRequest(url: "https://example.org", fileName: "a")
        XCTAssertTrue(settings.transferPolicy(for: request).automatic)
        XCTAssertEqual(RangeTransfer.workerCount(total: 9_000_000, limit: 8, automatic: true), 3)
        request.preferredConnections = 2
        let policy = settings.transferPolicy(for: request)
        XCTAssertFalse(policy.automatic)
        XCTAssertEqual(policy.connections, 2)
        XCTAssertEqual(policy.segments, 16)
    }

    func testHTTPSDowngradeStripsPrivateHeaders() {
        let original = URLRequest(url: URL(string: "https://example.org/a")!)
        var next = URLRequest(url: URL(string: "http://example.org/b")!)
        for key in ["Cookie","Authorization","X-API-Key","Referer"] { next.setValue("private", forHTTPHeaderField: key) }
        let result = TransferRedirect.sanitized(next, from: original)
        XCTAssertTrue((result.allHTTPHeaderFields ?? [:]).isEmpty)
    }
}
