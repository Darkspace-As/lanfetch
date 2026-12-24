// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import XCTest
@testable import CloudnKit

final class TaskListQueryTests: XCTestCase {
    private func item(_ name: String, _ status: DownloadStatus, _ bytes: Int64 = -1, _ speed: Double = 0) -> DownloadItem {
        var record = DownloadItem(request: DownloadRequest(url: "https://files.example.org/\(name)", fileName: name, expectedSize: bytes))
        record.status = status
        record.speed = speed
        return record
    }

    func testCurrentFiltersAndStableSortDoNotReorderQueue() {
        let list = [item("10", .failed, 0), item("7", .queued), item("8", .paused, 100),
                    item("4", .merging, 100), item("2", .running, 9, 30), item("1", .completed)]
        let ids = list.map(\.id)
        func names(_ order: TaskOrder, _ asc: Bool = true, _ filter: TaskFilter = .all) -> [String] {
            order.select(list, completed: false, filter: filter, ascending: asc).map(\.displayName)
        }
        XCTAssertEqual(names(.status), ["2", "4", "7", "8", "10"])
        XCTAssertEqual(names(.bytes), ["10", "2", "8", "4", "7"])
        XCTAssertEqual(names(.bytes, false), ["8", "4", "2", "10", "7"])
        XCTAssertEqual(names(.speed, false, .active), ["2", "4"])
        XCTAssertEqual(names(.name), ["2", "4", "7", "8", "10"])
        XCTAssertEqual(names(.added, true, .waiting), ["7"])
        XCTAssertEqual(names(.status, false, .failed), ["10"])
        XCTAssertEqual(names(.added, true, .paused), ["8"])
        XCTAssertEqual(list.map(\.id), ids)
    }

    func testLegacyCompletionWithoutDateAndRelaunch() throws {
        var old = item("old", .completed)
        old.outputPath = "old"
        var recent = item("recent", .completed)
        recent.finishedAt = Date(timeIntervalSinceReferenceDate: 100)
        var first = item("first", .completed)
        first.finishedAt = Date(timeIntervalSinceReferenceDate: 20)
        let archive = try JSONEncoder().encode([old, item("active", .paused), first, recent])
        let records = try JSONDecoder().decode([DownloadItem].self, from: archive)
        for asc in [true, false] {
            let result = TaskOrder.finished.select(records, completed: true, filter: .failed, ascending: asc)
            XCTAssertEqual(result.map(\.id), asc ? [first.id, recent.id, old.id] : [recent.id, first.id, old.id])
            XCTAssertEqual(result.last?.outputPath, "old")
        }
    }
}
