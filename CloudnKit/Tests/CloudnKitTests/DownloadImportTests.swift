import XCTest
@testable import CloudnKit

/// 本地文件登记为已完成下载（网页录制保存用），不需要网络
final class DownloadImportTests: XCTestCase {
    var base: URL!

    override func setUpWithError() throws {
        base = FileManager.default.temporaryDirectory.appendingPathComponent("cloudn-import-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    }

    override func tearDown() {
        if let base { try? FileManager.default.removeItem(at: base) }
    }

    func makeEngine() -> DownloadEngine {
        DownloadEngine(baseDirectory: base.appendingPathComponent("state"), downloadsDirectory: base.appendingPathComponent("dl")) {
            DownloadSettings(maxConcurrentTasks: 3, connectionsPerTask: 4, retryCount: 1)
        }
    }

    func testImportFinishedFileMovesIntoDownloads() async throws {
        let engine = makeEngine()
        let payload = Data("hello".utf8)
        let source = base.appendingPathComponent("rec.mp4")
        try payload.write(to: source)
        let item = try await engine.importFinishedFile(source, request: DownloadRequest(url: "https://example.com/page", fileName: "录制.mp4", source: "网页录制"))
        XCTAssertEqual(item.status, .completed)
        XCTAssertEqual(item.outputPath, "录制.mp4")
        XCTAssertEqual(item.totalBytes, Int64(payload.count))
        XCTAssertFalse(FileManager.default.fileExists(atPath: source.path))
        let saved = try XCTUnwrap(engine.fileURL(for: item))
        XCTAssertEqual(try Data(contentsOf: saved), payload)

        // 重名自动编号
        try payload.write(to: source)
        let second = try await engine.importFinishedFile(source, request: DownloadRequest(url: "", fileName: "录制.mp4"))
        XCTAssertEqual(second.outputPath, "录制 (1).mp4")
        let all = await engine.snapshot()
        XCTAssertEqual(all.count, 2)
    }

    func testMovedFileCannotDeleteUnrelatedReplacementAfterRestart() async throws {
        let engine = makeEngine()
        let input = base.appendingPathComponent("sample")
        try Data("first".utf8).write(to: input)
        let item = try await engine.importFinishedFile(input, request: DownloadRequest(url: "", fileName: "report.txt"))
        let url = try XCTUnwrap(engine.fileURL(for: item))
        try FileManager.default.moveItem(at: url, to: input)
        let replacement = Data("other".utf8)
        try replacement.write(to: url)
        let restored = makeEngine()
        let snapshot = await restored.snapshot()
        let old = try XCTUnwrap(snapshot.first)
        XCTAssertNil(restored.fileURL(for: old))
        await restored.remove(old.id, deleteFile: true)
        XCTAssertEqual(try Data(contentsOf: url), replacement)
        XCTAssertEqual(try Data(contentsOf: input), Data("first".utf8))
    }

    func testExternalIdentityAndExplicitRecordRemoval() async throws {
        let engine = makeEngine()
        let input = base.appendingPathComponent("sample")
        let a = base.appendingPathComponent("one/Docs")
        let b = base.appendingPathComponent("two/Docs")
        for dir in [a,b] { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) }
        try Data("first".utf8).write(to: input)
        let item = try await engine.importFinishedFile(input, request: DownloadRequest(url: "", fileName: "report.txt"))
        let original = try XCTUnwrap(engine.fileURL(for: item))
        let saved = try DownloadDestination.exportCopy(original, to: a, folder: "", stopOnConflict: true)
        let other = b.appendingPathComponent("report.txt")
        try Data("other".utf8).write(to: other)
        try await engine.markExported(item.id, to: "Docs/report.txt", file: saved)
        XCTAssertFalse(FileManager.default.fileExists(atPath: original.path))
        let restored = makeEngine()
        let snapshot = await restored.snapshot()
        let old = try XCTUnwrap(snapshot.first)
        XCTAssertNil(DownloadDestination.existing(old, in: b))
        XCTAssertEqual(DownloadDestination.existing(old, in: a)?.path, saved.path)
        let kept = await restored.remove([item.id], deleteFile: true, externalFolder: b)
        XCTAssertEqual(kept, 1)
        XCTAssertEqual(try Data(contentsOf: other), Data("other".utf8))
        let remaining = await restored.snapshot()
        XCTAssertEqual(remaining.first?.id, item.id)
        let removed = await restored.remove([item.id], deleteFile: true, externalFolder: a)
        XCTAssertEqual(removed, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: saved.path))
        XCTAssertEqual(try Data(contentsOf: other), Data("other".utf8))
    }

    func testReplacedDirectoryAndLegacyRecordDoNotAuthorizeDeletion() async throws {
        let engine = makeEngine()
        let input = base.appendingPathComponent("sample")
        try Data("first".utf8).write(to: input)
        let item = try await engine.importFinishedFile(input, request: DownloadRequest(url: "", fileName: "r", folder: "a"))
        let dir = engine.downloadsDirectory.appendingPathComponent("a")
        let moved = base.appendingPathComponent("moved")
        var legacy = item
        legacy.outputIdentity = nil
        XCTAssertNotNil(engine.fileURL(for: legacy))
        XCTAssertThrowsError(try DownloadDestination.removeOriginal(legacy, in: engine.downloadsDirectory))
        try FileManager.default.moveItem(at: dir, to: moved)
        try FileManager.default.createSymbolicLink(at: dir, withDestinationURL: moved)
        XCTAssertNil(engine.fileURL(for: item))
        await engine.remove(item.id, deleteFile: true)
        let remaining = await engine.snapshot()
        XCTAssertEqual(remaining.first?.id, item.id)
        await engine.remove(item.id, deleteFile: false)
        let records = await engine.snapshot()
        XCTAssertTrue(records.isEmpty)
        XCTAssertEqual(try Data(contentsOf: moved.appendingPathComponent("r")), Data("first".utf8))
    }

    func testImportMissingFileThrowsAndLeavesNoItem() async throws {
        let engine = makeEngine()
        let missing = base.appendingPathComponent("nope.mp4")
        do {
            _ = try await engine.importFinishedFile(missing, request: DownloadRequest(url: "", fileName: "x.mp4"))
            XCTFail("应当抛错")
        } catch {}
        let all = await engine.snapshot()
        XCTAssertTrue(all.isEmpty)
    }
}
