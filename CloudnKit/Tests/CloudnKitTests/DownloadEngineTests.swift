import XCTest
@testable import CloudnKit

/// 需要本地测试服务器：python3 Tests/Server/test_server.py 8765，并设置 CLOUDN_TEST_SERVER=http://127.0.0.1:8765
final class DownloadEngineTests: XCTestCase {
    var server: String!
    var base: URL!

    override func setUpWithError() throws {
        guard let s = ProcessInfo.processInfo.environment["CLOUDN_TEST_SERVER"] else {
            throw XCTSkip("未设置 CLOUDN_TEST_SERVER")
        }
        server = s
        base = FileManager.default.temporaryDirectory.appendingPathComponent("cloudn-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    }

    override func tearDown() {
        if let base { try? FileManager.default.removeItem(at: base) }
    }

    func makeEngine(connections: Int = 8) -> DownloadEngine {
        DownloadEngine(baseDirectory: base.appendingPathComponent("state"), downloadsDirectory: base.appendingPathComponent("dl")) {
            DownloadSettings(maxConcurrentTasks: 3, connectionsPerTask: connections, retryCount: 2)
        }
    }

    func expected(_ size: Int) -> Data {
        Data((0..<size).map { UInt8(($0 * 7 + 3) % 251) })
    }

    func wait(_ engine: DownloadEngine, _ id: UUID, for status: DownloadStatus, timeout: TimeInterval = 30) async throws -> DownloadItem {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let item = await engine.snapshot().first(where: { $0.id == id }) {
                if item.status == status { return item }
                if item.status == .failed && status != .failed { XCTFail("下载失败：\(item.errorMessage ?? "")"); return item }
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTFail("等待 \(status) 超时")
        throw CancellationError()
    }

    func testTaskDestinationAndConflictRecovery() async throws {
        let engine = DownloadEngine(baseDirectory: base.appendingPathComponent("state"), downloadsDirectory: base.appendingPathComponent("dl")) {
            var settings = DownloadSettings()
            settings.wifiOnlyForFiles = true
            return settings
        }
        let directory = engine.downloadsDirectory.appendingPathComponent("docs")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let original = directory.appendingPathComponent("keep.bin")
        let marker = Data("original".utf8)
        try marker.write(to: original)
        let id = await engine.enqueue(DownloadRequest(url: "\(server!)/file/4096", fileName: "x"))
        do {
            try await engine.configure(id, connections: nil, segments: nil, priority: 0, name: "changed", folder: "../escape")
            XCTFail("accepted invalid folder")
        } catch {}
        let unchanged = await engine.snapshot().first
        XCTAssertEqual(unchanged?.request.fileName, "x")
        try await engine.configure(id, connections: 2, segments: 4, priority: 1, name: "keep.bin", folder: "docs",
                                   stopOnConflict: true, wifiOnly: false)
        let failed = try await wait(engine, id, for: .failed)
        XCTAssertNil(failed.outputPath)
        XCTAssertTrue(failed.errorMessage?.contains("同名") == true)
        XCTAssertEqual(try Data(contentsOf: original), marker)
        try await engine.configure(id, connections: nil, segments: nil, priority: 0, stopOnConflict: false)
        await engine.resume(id)
        let saved = try await wait(engine, id, for: .completed)
        XCTAssertEqual(saved.outputPath, "docs/keep (1).bin")
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(engine.fileURL(for: saved))), expected(4096))
        XCTAssertEqual(try Data(contentsOf: original), marker)
    }

    func testExportPublishesCopyWithoutFollowingSubfolderLink() throws {
        let fm = FileManager.default
        let file = base.appendingPathComponent("input.txt")
        try Data("source".utf8).write(to: file)
        let published = try DownloadDestination.exportCopy(file, to: base, folder: "a/b", stopOnConflict: true)
        XCTAssertEqual(try Data(contentsOf: published), try Data(contentsOf: file))
        XCTAssertThrowsError(try DownloadDestination.exportCopy(file, to: base, folder: "a/b", stopOnConflict: true))
        try fm.createSymbolicLink(at: base.appendingPathComponent("link"), withDestinationURL: base.appendingPathComponent("a"))
        XCTAssertThrowsError(try DownloadDestination.exportCopy(file, to: base, folder: "link", stopOnConflict: false))
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: published.deletingLastPathComponent().path), ["input.txt"])
    }

    func testWiFiGateStopsAndResumesOnlyEligibleTasks() async throws {
        let engine = DownloadEngine(baseDirectory: base.appendingPathComponent("state"), downloadsDirectory: base.appendingPathComponent("dl")) {
            var settings = DownloadSettings(maxConcurrentTasks: 1, connectionsPerTask: 2)
            settings.wifiOnlyForFiles = true
            return settings
        }
        let count = 5 * 1024 * 1024
        let id = await engine.enqueue(DownloadRequest(url: "\(server!)/file/\(count)?slow=1", fileName: "wifi.bin"))
        let waiting = try await wait(engine, id, for: .queued)
        XCTAssertTrue(waiting.waitingForWiFi)
        let saved = try JSONDecoder().decode(DownloadItem.self, from: JSONEncoder().encode(waiting))
        XCTAssertEqual(saved.request.wifiOnly, true)
        await engine.updateWiFi(true)
        _ = try await wait(engine, id, for: .running)
        try await Task.sleep(nanoseconds: 180_000_000)
        let handoff = await engine.handOffToBackground()
        XCTAssertTrue(handoff.isEmpty)
        await engine.updateWiFi(false)
        let stopped = try await wait(engine, id, for: .queued)
        XCTAssertTrue(stopped.waitingForWiFi)
        let paused = await engine.enqueue(DownloadRequest(url: "\(server!)/file/100", fileName: "manual"))
        await engine.pause(paused)
        await engine.updateWiFi(true)
        let item = try await wait(engine, id, for: .completed)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(engine.fileURL(for: item))), expected(count))
        let manual = await engine.snapshot().first { $0.id == paused }
        XCTAssertEqual(manual?.status, .paused)
    }

    func testZeroByteRange416FallsBackToWholeFile() async throws {
        let engine = makeEngine()
        let id = await engine.enqueue(DownloadRequest(url: "\(server!)/file/0", fileName: "empty"))
        let item = try await wait(engine, id, for: .completed)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(engine.fileURL(for: item))).count, 0)
    }

    func testRejectIgnoredAndMisalignedParts() async throws {
        let engine = makeEngine()
        for behavior in ["ignored", "wrong"] {
            let id = await engine.enqueue(DownloadRequest(url: "\(server!)/file/5242880?\(behavior)=1", fileName: behavior))
            let failed = try await wait(engine, id, for: .failed)
            XCTAssertNil(failed.outputPath)
            XCTAssertFalse(FileManager.default.fileExists(atPath: engine.downloadsDirectory.appendingPathComponent(behavior).path))
        }
    }

    func testVerifiedMirrorFallbackAndBadHashNotPublished() async throws {
        let engine = makeEngine()
        let first = "\(server!)/file/4096?changed=1"
        let second = "\(server!)/file/4096"
        var request = DownloadRequest(url: first, fileName: "checked.bin", expectedSize: 4096,
                                      mirrors: [DownloadSource(url: second, headers: [:])])
        request.expectedSHA256 = SHA256Hasher.hex(expected(4096))
        request.restrictedURLs = [first, second]
        let success = await engine.enqueue(request)
        let item = try await wait(engine, success, for: .completed)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(engine.fileURL(for: item))), expected(4096))
        request.expectedSHA256 = String(repeating: "0", count: 64)
        request.fileName = "bad.bin"
        let bad = await engine.enqueue(request)
        let failed = try await wait(engine, bad, for: .failed)
        XCTAssertNil(failed.outputPath)
        XCTAssertFalse(FileManager.default.fileExists(atPath: engine.downloadsDirectory.appendingPathComponent("bad.bin").path))
    }

    func test115PartialResponseCannotBecomeCompletedFile() async throws {
        let engine = makeEngine()
        let file = ShareFile(fid: "42", name: "example.pptx", size: 4128, isDirectory: false)
        let origin = ShareOrigin(platform: .pan115, shareURL: "https://115cdn.com/s/sw76543210", pwd: "", file: file)
        let id = await engine.enqueue(DownloadRequest(url: server + "/file/4096", fileName: file.name,
                                                       expectedSize: file.size, origin: origin))
        let result = try await wait(engine, id, for: .failed)
        XCTAssertNil(engine.fileURL(for: result))
        XCTAssertTrue(result.chunks.isEmpty)
        XCTAssertTrue(result.errorMessage?.contains("分享列表大小不符") == true)
    }

    func testAuthenticated115ChallengeToFile() async throws {
        let credentials = MemoryCredentials()
        let resolver = Pan115Resolver(credentials: credentials, apiBase: server)
        let input = try XCTUnwrap(ShareLinkParser.parse("https://115cdn.com/s/sw76543210 接收码 abc1"))
        let guest = try await resolver.openSession(input, pwd: nil)
        let files = try await resolver.list(guest, dirId: guest.rootId)
        let original = try XCTUnwrap(files.first)
        do {
            _ = try await resolver.downloadLink(guest, file: original)
            XCTFail("guest access")
        } catch let e as CloudnError { XCTAssertEqual(e.code, 990001) }
        let cookie = "UID=lf-test; CID=lf-test; SEID=lf-test"
        let name = await resolver.fetchNickname(cookie: cookie)
        XCTAssertEqual(name, "Test")
        await credentials.set(.pan115, cookie)
        let authorized = try await resolver.openSession(input, pwd: nil)
        let refreshed = try await resolver.list(authorized, dirId: authorized.rootId)
        let file = try XCTUnwrap(refreshed.first { $0.fid == original.fid && $0.name == original.name && $0.size == original.size })
        let link = try await resolver.downloadLink(authorized, file: file)
        XCTAssertEqual(link.headers["Cookie"], "fixture=only")
        XCTAssertNil(Pan115Resolver.cdnCookie("UID=private; Path=/"))
        XCTAssertNil(Pan115Resolver.downloadHeaders(for: "https://115.com.invalid/file", login: cookie, cdn: nil, ua: "test")["Cookie"])
        let engine = makeEngine()
        let id = await engine.enqueue(DownloadRequest(url: link.url, headers: link.headers,
                                                    fileName: link.fileName, expectedSize: link.size))
        let item = try await wait(engine, id, for: .completed)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(engine.fileURL(for: item))), expected(4096))
    }

    #if DEBUG
    func testAuthenticatedNotePreservesQueryWithoutSendingCookiesToMedia() async throws {
        let note = try XCTUnwrap(VideoLinkParser.parse("https://www.xiaohongshu.com/explore/1234567890abcdef12345678?xsec_token=lf%2Bsample"))
        let short = try XCTUnwrap(VideoLinkParser.parse("https://xhslink.com/o/LocalCheck"))
        let parser = XiaohongshuParser(testOrigin: server)
        do {
            _ = try await parser.parse(note, cookie: "")
            XCTFail("guest access")
        } catch let e as VideoParseError {
            let challenge = VideoParseService.attachExpandedSniffURL(e, original: short, resolved: note)
            XCTAssertTrue(challenge.requiresLogin)
            XCTAssertEqual(challenge.sniffURL, note.url)
        }
        let result = try await parser.parse(note, cookie: "web_session=lf-test")
        let selected = try XCTUnwrap(result.automaticMedia(preferRecommended: true))
        XCTAssertNil(selected.headers["Cookie"])
        let engine = makeEngine()
        let id = await engine.enqueue(result.downloadRequest(for: selected))
        let item = try await wait(engine, id, for: .completed)
        let data = try Data(contentsOf: XCTUnwrap(engine.fileURL(for: item)))
        XCTAssertEqual(data, try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Server/silent.mp4")))
        XCTAssertNoThrow(try XiaohongshuParser.checkAccess(status: 200, url: note.url + "&page=/login", html: ""))
        XCTAssertThrowsError(try XiaohongshuParser.checkAccess(status: 429, url: note.url, html: "")) {
            XCTAssertEqual(($0 as? VideoParseError)?.requiresLogin, false)
        }
    }
    #endif

    func testDashRejectsLoginPageAndKeepsVideo() async throws {
        let engine = makeEngine()
        let id = await engine.enqueue(DownloadRequest(url: server + "/lf-video.m4s", fileName: "no.mp4",
                kind: .dash(audioURL: server + "/expired.mp4")))
        let item = try await wait(engine, id, for: .failed)
        XCTAssertEqual(item.phase, 1)
        XCTAssertNil(item.outputPath)
        XCTAssertTrue(item.errorMessage?.contains("登录页") == true)
        let folder = base.appendingPathComponent("state/work/\(id.uuidString)")
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("video.m4s").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("audio.m4s").path))
    }

    func testDashMergeSuspensionAndMissingAudioAfterRelaunch() async throws {
        let engine = makeEngine()
        await engine.configure(merger: { _, _, _ in try await Task.sleep(nanoseconds: 30_000_000_000) }, onFinished: nil)
        let id = await engine.enqueue(DownloadRequest(url: server + "/lf-video.m4s", fileName: "retry.mp4",
                kind: .dash(audioURL: server + "/lf-audio.m4s")))
        _ = try await wait(engine, id, for: .merging)
        let ids = await engine.pauseForegroundForSuspension()
        XCTAssertEqual(ids, [id])
        let folder = base.appendingPathComponent("state/work/\(id.uuidString)")
        let video = folder.appendingPathComponent("video.m4s")
        let date = try video.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        try FileManager.default.removeItem(at: folder.appendingPathComponent("audio.m4s"))
        let reopened = makeEngine()
        await reopened.configure(merger: { v, a, _ in
            let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().appendingPathComponent("Server")
            guard try Data(contentsOf: v) == Data(contentsOf: source.appendingPathComponent("lf-video.m4s")),
                  try Data(contentsOf: a) == Data(contentsOf: source.appendingPathComponent("lf-audio.m4s")) else {
                throw CloudnError("invalid checkpoint")
            }
            throw CloudnError("intentional export failure")
        }, onFinished: nil)
        await reopened.resume(id)
        let failed = try await wait(reopened, id, for: .failed)
        XCTAssertEqual(failed.phase, 2)
        XCTAssertTrue(failed.errorMessage?.contains("intentional export failure") == true)
        XCTAssertNil(failed.outputPath)
        XCTAssertEqual(try video.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, date)
    }

    func test115SharePasswordListAndDownload() async throws {
        guard case .share(let input) = DetectedInput.detect("https://115cdn.com/s/sw12345678 接收码 abc1") else {
            return XCTFail("115 link")
        }
        XCTAssertEqual(input.pwd, "abc1")
        let resolver = Pan115Resolver(credentials: NoCredentials(), apiBase: server)
        do {
            _ = try await resolver.openSession(input, pwd: "bad1")
            XCTFail("accepted bad code")
        } catch let e as CloudnError { XCTAssertEqual(e.code, 4100008) }
        let session = try await resolver.openSession(input, pwd: nil)
        let list = try await resolver.list(session, dirId: session.rootId)
        XCTAssertEqual(list.count, 1)
        let link = try await resolver.downloadLink(session, file: XCTUnwrap(list.first))
        let engine = makeEngine()
        let id = await engine.enqueue(DownloadRequest(url: link.url, headers: link.headers,
                                                    fileName: link.fileName, expectedSize: link.size))
        let item = try await wait(engine, id, for: .completed)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(engine.fileURL(for: item))), expected(4096))
    }

    // Local provider payloads, followed by real HTTP and a freshly generated silent H.264 clip.
    func testThreeVideoSourcesToLocalMP4() async throws {
        let address = server + "/silent.mp4"
        let douyin = try XCTUnwrap(VideoLinkParser.parse("复制打开抖音 https://www.douyin.com/video/1234567890123456789"))
        let payload = try XCTUnwrap(JSON(text: """
        {"title":"Douyin","video":"\(address)","bitRates":[
        {"bit_rate":200000,"play_addr":{"width":720,"height":1280,"url_list":["\(address)"]}},
        {"bit_rate":100000,"play_addr":{"width":360,"height":640,"url_list":["\(address)?low"]}}]}
        """))
        let video = await DouyinParser(extractor: nil).build(douyin, payload)
        let clip = try XCTUnwrap(video)
        XCTAssertEqual(clip.medias.count, 2)
        XCTAssertNil(clip.automaticMedia(preferRecommended: false))
        let xhs = try XCTUnwrap(VideoLinkParser.parse("https://www.xiaohongshu.com/user/profile/abc123/0123456789abcdef?xsec_token=fixture"))
        XCTAssertEqual(XiaohongshuParser.query(of: xhs.url), "?xsec_token=fixture")
        let note = try XiaohongshuParser.initialState("""
        <script>window.__INITIAL_STATE__={"title":"Note","video":{"media":{"stream":{"h264":[{"masterUrl":"\(address)"}]}}}}</script>
        """)
        let red = try await XiaohongshuParser().build(xhs, note: note, author: "", coverCandidates: [], cookie: "")
        let bili = try XCTUnwrap(VideoLinkParser.parse("https://m.bilibili.com/video/BV1234567890?p=2"))
        let play = try XCTUnwrap(JSON(text: """
        {"data":{"quality":64,"durl":[{"url":"\(address)","size":1684}]}}
        """))
        let media = try BilibiliParser.progressiveMedia(play, base: "Bili", cookie: "")
        let part = BilibiliParser.pageURL(bili.id, explicitPage: VideoLinkParser.biliPart(bili.url))
        let blue = VideoParseResult(platform: .bilibili, title: "Bili", url: part, medias: [media])
        let engine = makeEngine()
        for result in [clip, red, blue] {
            let best = try XCTUnwrap(result.automaticMedia(preferRecommended: true))
            let request = result.downloadRequest(for: best)
            XCTAssertEqual(request.url, address)
            guard case .video(let page, _, _) = request.refresh else { return XCTFail("refresh source missing") }
            XCTAssertEqual(page, result.url)
            let id = await engine.enqueue(request)
            let item = try await wait(engine, id, for: .completed)
            let bytes = try Data(contentsOf: XCTUnwrap(engine.fileURL(for: item)))
            XCTAssertEqual(SHA256Hasher.hex(bytes), "c2835fcfbe25fe7bbacf3a45b0cee20459aaf6377729c5940b8432dfafbe02f1")
        }
    }

    /// Run with python3 Tests/Server/verify_webdav.py. This never accepts a remote server.
    func testIndependentWebDAV() async throws {
        guard let pass = ProcessInfo.processInfo.environment["LANFETCH_LOCAL_DAV_PASSWORD"],
              let port = URL(string: server)?.port, server == "http://127.0.0.1:\(port)" else {
            throw XCTSkip("仅由独立 WebDAV 验收脚本运行")
        }
        struct Fixture: CredentialStore {
            let record: String
            func cookie(for kind: AccountKind) async -> String? { record }
            func updateCookie(_ new: String, replacing old: String, for kind: AccountKind) async {}
        }
        let root = server + "/dav/"
        let credential = WebDAVResolver.makeCredential(url: root, username: "fixture", password: pass)
        let dav = WebDAVResolver(credentials: Fixture(record: credential))
        let name = "澜取 sample.mp4"
        let folder = "media"
        let original = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Server/silent.mp4")
        try await dav.createFolder(folder, in: "/")
        try await dav.upload(original, name: name, to: "/media", progress: .ignore)
        guard case .folder(let path, _) = try await dav.resolvePastedURL(root + "media/") else { return XCTFail("folder") }
        XCTAssertEqual(path, "/media")
        let paste = root + "media/%E6%BE%9C%E5%8F%96%20sample.mp4"
        guard case .file(let remote, let link) = try await dav.resolvePastedURL(paste) else { return XCTFail("file") }
        XCTAssertEqual(link.fileName, name)
        let engine = makeEngine()
        let ref = DriveFileRef(remote)
        let refresh = try await dav.driveDownloadLink(ref.file)
        XCTAssertEqual(refresh, link)
        let id = await engine.enqueue(DownloadRequest(url: link.url, headers: link.headers, fileName: link.fileName,
            expectedSize: link.size, refresh: .drive(platform: .webdav, file: ref)))
        let saved = try await wait(engine, id, for: .completed)
        let result = try Data(contentsOf: XCTUnwrap(engine.fileURL(for: saved)))
        XCTAssertEqual(result, try Data(contentsOf: original))
        XCTAssertEqual(result.count, 1684)
    }

    func testWebDAVListToFinishedFileAndCrossPortIsolation() async throws {
        struct Fixture: CredentialStore {
            let url: String
            func cookie(for kind: AccountKind) async -> String? {
                WebDAVResolver.makeCredential(url: url, username: "fixture", password: UUID().uuidString)
            }
            func updateCookie(_ new: String, replacing old: String, for kind: AccountKind) async {}
        }
        let dav = WebDAVResolver(credentials: Fixture(url: server + "/dav/"))
        let files = try await dav.listDrive(dav.driveRootId)
        XCTAssertEqual(files.map(\.name), ["test file.bin"])
        let pasted = server + "/dav/test%20file.bin"
        guard case let .file(target, link) = try await dav.resolvePastedURL(pasted) else { return XCTFail("not a file") }
        XCTAssertEqual(target.fid, files.first?.fid)
        let ref = DriveFileRef(target)
        let changed = WebDAVResolver(credentials: Fixture(url: server + "/other/"))
        do {
            _ = try await changed.driveDownloadLink(ref.file)
            XCTFail("switched account")
        } catch let error as CloudnError { XCTAssertTrue(error.message.contains("切回原账号")) }
        guard case .folder = try await dav.resolvePastedURL(server + "/dav/") else { return XCTFail("not a directory") }
        do {
            _ = try await dav.resolvePastedURL(server + "/dav/absent.bin")
            XCTFail("unlisted file accepted")
        } catch let error as CloudnError { XCTAssertTrue(error.message.contains("找不到")) }
        let request = DownloadRequest(url: link.url, headers: link.headers, fileName: link.fileName, expectedSize: link.size)
        XCTAssertFalse(request.permitsSystemBackground)
        let engine = makeEngine()
        let id = await engine.enqueue(request)
        let item = try await wait(engine, id, for: .completed)
        let file = try XCTUnwrap(engine.fileURL(for: item))
        XCTAssertEqual(try Data(contentsOf: file), expected(4096))
        let remote = try await dav.driveDownloadLink(ShareFile(fid: "/remote", name: "remote", size: 4, isDirectory: false))
        XCTAssertEqual(remote.url, "http://127.0.0.1:9876/file?part=1")
        XCTAssertTrue(remote.headers["Authorization"] == nil, "WebDAV auth must stay on its original port")
    }

    func testDisguisedLoginNeverPublished() async throws {
        let engine = makeEngine()
        let id = await engine.enqueue(DownloadRequest(url: "\(server!)/expired.mp4", fileName: "movie.mp4"))
        let rejected = try await wait(engine, id, for: .failed, timeout: 5)
        XCTAssertTrue(rejected.errorMessage?.contains("HTML") == true)
        XCTAssertNil(engine.fileURL(for: rejected))
        XCTAssertFalse(FileManager.default.fileExists(atPath: base.appendingPathComponent("dl/movie.mp4").path))
        await engine.restart(id, with: DownloadRequest(url: "\(server!)/file/321", fileName: "movie.mp4"))
        let saved = try await wait(engine, id, for: .completed)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(engine.fileURL(for: saved))), expected(321))
    }

    func testRestrictedDownloadRejectsRedirect() async throws {
        let engine = makeEngine()
        var request = DownloadRequest(url: "\(server!)/redirect", fileName: "restricted")
        request.restrictedURLs = [request.url]
        let id = await engine.enqueue(request)
        let failed = try await wait(engine, id, for: .failed)
        XCTAssertNil(failed.outputPath)
    }

    func testMultiConnectionDownload() async throws {
        let engine = makeEngine()
        let size = 20 * 1024 * 1024 + 123
        let id = await engine.enqueue(DownloadRequest(url: "\(server!)/file/\(size)", fileName: "big.bin", folder: "a/b"))
        let item = try await wait(engine, id, for: .completed)
        XCTAssertEqual(item.outputPath, "a/b/big.bin")
        let data = try Data(contentsOf: engine.fileURL(for: item)!)
        XCTAssertEqual(data, expected(size))
    }

    /// 多源分片：一条正常链接 + 一条被拒绝的链接，分片应自动换用可用的链接并完整下载
    func testMultiSourceFallsBackFromRejectedMirror() async throws {
        let engine = makeEngine()
        let size = 12 * 1024 * 1024 + 7
        let mirrors = [DownloadSource(url: "\(server!)/file/\(size)?m=1", headers: [:]),
                       DownloadSource(url: "\(server!)/forbidden", headers: [:])]
        let id = await engine.enqueue(DownloadRequest(url: "\(server!)/file/\(size)", fileName: "multi.bin", mirrors: mirrors))
        let item = try await wait(engine, id, for: .completed)
        XCTAssertEqual(try Data(contentsOf: engine.fileURL(for: item)!), expected(size))
        XCTAssertEqual(RangeTransfer.sourceIndex(chunk: 2, attempt: 0, count: 3), 2)
        XCTAssertEqual(RangeTransfer.sourceIndex(chunk: 2, attempt: 1, count: 3), 0)
        XCTAssertEqual(RangeTransfer.sourceIndex(chunk: 5, attempt: 0, count: 1), 0)
    }

    func testNoRangeServer() async throws {
        let engine = makeEngine()
        let size = 3 * 1024 * 1024
        let id = await engine.enqueue(DownloadRequest(url: "\(server!)/norange/\(size)", fileName: "n.bin"))
        let item = try await wait(engine, id, for: .completed)
        XCTAssertEqual(try Data(contentsOf: engine.fileURL(for: item)!), expected(size))
    }

    func testPauseResumeAndPersistence() async throws {
        var engine: DownloadEngine? = makeEngine(connections: 4)
        let size = 8 * 1024 * 1024
        let id = await engine!.enqueue(DownloadRequest(url: "\(server!)/file/\(size)?slow=1", fileName: "slow.bin"))
        try await Task.sleep(nanoseconds: 1_500_000_000)
        await engine!.pause(id)
        let paused = await engine!.snapshot().first { $0.id == id }!
        XCTAssertEqual(paused.status, .paused)
        XCTAssertGreaterThan(paused.receivedBytes, 0)
        XCTAssertLessThan(paused.receivedBytes, Int64(size))
        // 模拟重启：新引擎从磁盘恢复任务表与分片进度
        engine = nil
        let engine2 = makeEngine(connections: 4)
        let restored = await engine2.snapshot().first { $0.id == id }!
        XCTAssertEqual(restored.status, .paused)
        XCTAssertFalse(restored.chunks.isEmpty)
        await engine2.resume(id)
        let item = try await wait(engine2, id, for: .completed, timeout: 60)
        XCTAssertEqual(try Data(contentsOf: engine2.fileURL(for: item)!), expected(size))
    }

    func testHLS() async throws {
        let engine = makeEngine()
        let id = await engine.enqueue(DownloadRequest(url: "\(server!)/hls/master.m3u8", fileName: "v.mp4", kind: .hls))
        let item = try await wait(engine, id, for: .completed)
        XCTAssertEqual(item.outputPath, "v.ts")
        let data = try Data(contentsOf: engine.fileURL(for: item)!)
        XCTAssertEqual(data.count, 5000)
        XCTAssertEqual(data[0], 0)
        XCTAssertEqual(data[4999], 4)
        XCTAssertEqual(item.segmentsTotal, 5)
    }

    func testForbiddenFailsWithMessage() async throws {
        let engine = makeEngine()
        let id = await engine.enqueue(DownloadRequest(url: "\(server!)/forbidden", fileName: "x"))
        let item = try await wait(engine, id, for: .failed)
        XCTAssertTrue(item.errorMessage?.contains("403") ?? false)
    }

    func testUniqueNames() async throws {
        let engine = makeEngine()
        let a = await engine.enqueue(DownloadRequest(url: "\(server!)/file/1000", fileName: "same.bin"))
        _ = try await wait(engine, a, for: .completed)
        let b = await engine.enqueue(DownloadRequest(url: "\(server!)/file/1000", fileName: "same.bin"))
        let item = try await wait(engine, b, for: .completed)
        XCTAssertEqual(item.outputPath, "same (1).bin")
    }

    func testM3U8AudioRendition() {
        let text = """
        #EXTM3U
        #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="a1",DEFAULT=NO,URI="audio_lo.m3u8"
        #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="a2",DEFAULT=YES,URI="audio_hi.m3u8"
        #EXT-X-STREAM-INF:BANDWIDTH=800000,AUDIO="aud"
        v720.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=2000000,AUDIO="aud"
        v1080.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=300000
        v360.m3u8
        """
        let p = M3U8.parse(text, baseURL: "https://h/p/master.m3u8")
        XCTAssertEqual(p.bestVariant?.url, "https://h/p/v1080.m3u8")
        XCTAssertEqual(p.bestVariant?.audio, "https://h/p/audio_hi.m3u8")
        let plain = M3U8.parse("#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\nv.m3u8\n", baseURL: "https://h/p/m.m3u8")
        XCTAssertNil(plain.bestVariant?.audio)
    }

    func testM3U8DurationAndResolution() {
        let master = M3U8.parse("#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1000,RESOLUTION=1280x720\nhi.m3u8\n#EXT-X-STREAM-INF:BANDWIDTH=500\nlo.m3u8\n", baseURL: "https://h/m.m3u8")
        XCTAssertEqual(master.variantHeights, [720, 0])
        let media = M3U8.parse("#EXTM3U\n#EXTINF:4.5,\na.ts\n#EXTINF:5,title\nb.ts\n", baseURL: "https://h/m.m3u8")
        XCTAssertEqual(media.totalDuration, 9.5, accuracy: 0.001)
        XCTAssertEqual(MediaProbe.totalFromContentRange("bytes 0-0/12345"), 12345)
        XCTAssertNil(MediaProbe.totalFromContentRange("bytes */*"))
        XCTAssertTrue(MediaProbeResult(duration: 12).looksLikePreview)
        XCTAssertFalse(MediaProbeResult(size: 1, estimated: true, duration: 600).looksLikePreview)
        XCTAssertTrue(MediaProbeResult(size: 500_000).looksLikePreview)
    }

    func testM3U8Parse() {
        let p = M3U8.parse("#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI=\"k.bin\",IV=0x000102030405060708090a0b0c0d0e0f\n#EXT-X-MAP:URI=\"init.mp4\"\n#EXTINF:2,\nhttps://cdn/a.m4s\n", baseURL: "https://h/p/list.m3u8")
        XCTAssertEqual(p.mapURL, "https://h/p/init.mp4")
        XCTAssertEqual(p.segments.first?.key?.uri, "https://h/p/k.bin")
        XCTAssertEqual(p.segments.first?.key?.iv?.count, 16)
        XCTAssertEqual(HLSTransfer.sequenceIV(1).last, 1)
    }
}
