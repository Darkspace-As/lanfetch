// Cloudn · SPDX-License-Identifier: AGPL-3.0-or-later
import CloudnKit
import Foundation
import Observation
import SwiftUI
import UIKit
#if DEBUG && targetEnvironment(simulator)
import AVFoundation
#endif

enum AppTab: String, CaseIterable, Hashable {
    case resolve = "首页", downloads = "任务", platforms = "平台", plugins = "插件", settings = "设置"

    var symbol: String {
        switch self {
        case .resolve: "house"
        case .downloads: "arrow.down.circle"
        case .platforms: "square.grid.2x2"
        case .plugins: "puzzlepiece.extension"
        case .settings: "gearshape"
        }
    }
}

enum TransferSection: String, CaseIterable {
    case active = "下载任务", completed = "已下载", files = "文件"
}

struct Toast: Identifiable, Equatable {
    let id = UUID()
    let message: String
    var isError = false
}

/// 全局状态与依赖装配（单例，手工注入到各页面）
@MainActor
@Observable
final class AppModel {
    /// 系统可能在后台拉起应用投递下载事件（此时不创建界面），所以由 AppDelegate 与界面共用同一个实例
    static let shared = AppModel()

    let rules: RuleLibrary
    let ruleCatalog: RuleCatalog
    let settings: AppSettings
    let accounts: AccountStore
    let bookmarks: BookmarkStore
    let downloads: DownloadStore
    let uploads: UploadStore
    let torrents: TorrentFetchStore
    @ObservationIgnored let resolvers: ShareResolvers
    @ObservationIgnored let videoService: VideoParseService
    @ObservationIgnored let background: BackgroundTransfers

    var selectedTab: AppTab = .resolve
    var homeDraft = ""
    var homeRouteID = UUID()
    var platformGroup: PlatformLayout.Group = .drives
    var fileLocation: FileLocation = .local
    var filePath: [LibraryRoute] = []
    var transferSection = TransferSection.active
    var showCompleted: Bool { transferSection == .completed }
    var locatedFile: URL?
    var taskFilter = TaskFilter(rawValue: UserDefaults.standard.string(forKey: "tasks.filter") ?? "") ?? .all {
        didSet { UserDefaults.standard.set(taskFilter.rawValue, forKey: "tasks.filter") }
    }

    func showTransfers(completed: Bool = false) {
        filePath.removeAll()
        transferSection = completed ? .completed : .active
        taskFilter = .all
        selectedTab = .downloads
    }

    func showPlatforms(_ group: PlatformLayout.Group) {
        platformGroup = group
        selectedTab = .platforms
    }

    func showFiles(_ location: FileLocation, drive: SharePlatform? = nil) {
        filePath.removeAll()
        transferSection = .files
        locatedFile = nil
        fileLocation = location
        if let drive { filePath.append(.drive(drive)) }
        selectedTab = .downloads
    }
    var toast: Toast?
    /// 当前页面底部浮动操作条的高度（按页面登记，取最高的）：轻提示抬到它上方，不盖住主按钮
    var toastLifts: [UUID: CGFloat] = [:]
    /// 外部（URL Scheme / 分享）送进来的待解析文本
    var pendingInput: String?
    /// 外部打开 / 导入的种子文件（解析页接手）
    var pendingTorrent: TorrentTarget?
    /// 自动检查发现的新版本（弹窗提示）
    var availableUpdate: AppRelease?
    /// 批量解析下载任务（合集 / 多链接）；离开页面也继续
    var batchJobs: [BatchJob] = []

    @ObservationIgnored private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    /// 后台时间快用完前提前暂停前台任务的计时
    @ObservationIgnored private var expiryWatch: Task<Void, Never>?
    /// 挂起前被暂停的前台任务（m3u8 / 分轨），回到前台时继续
    @ObservationIgnored private var suspendedIds: [UUID] = []
    /// 已自动重新取过链的任务（每个任务只自动换一次，避免反复失败反复换）
    @ObservationIgnored private var autoRefreshed = Set<UUID>()
    /// 实况照片已下完、另一半还在下载的一半：等另一半下完一起存成实况照片、再一起移到外部文件夹
    @ObservationIgnored private var heldLiveHalves: [UUID: DownloadItem] = [:]
    /// 已存成实况照片的配对（文件夹 + 图片名）：两半几乎同时下完时两边的回调都会去存，只存一次
    @ObservationIgnored private var savedLivePairs = Set<String>()

    init() {
        let fm = FileManager.default
        #if DEBUG
        // 截图模式（-CloudnScreenshot，仅 Debug 构建）：换成每次启动清空的临时目录并预置演示数据；正常启动为 nil。见 ScreenshotMode.swift
        let demo = ScreenshotMode.prepare()
        #else
        let demo: (support: URL, documents: URL)? = nil
        #endif
        let support = demo?.support ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Cloudn", isDirectory: true)
        let documents = demo?.documents ?? fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? fm.createDirectory(at: support, withIntermediateDirectories: true)

        let evidence = TransferEvidence.shared
        if let caches = demo?.support ?? fm.urls(for: .cachesDirectory, in: .userDomainMask).first {
            evidence.configure(at: caches.appendingPathComponent("download-verification.json"))
        }
        evidence.record(.launch)
        if !UIApplication.shared.isProtectedDataAvailable { evidence.record(.noAccess) }
        NotificationCenter.default.addObserver(forName: UIApplication.protectedDataWillBecomeUnavailableNotification,
                                               object: nil, queue: .main) { _ in evidence.record(.protected) }
        NotificationCenter.default.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification,
                                               object: nil, queue: .main) { _ in evidence.record(.available) }
        Log.configure(file: support.appendingPathComponent("logs/cloudn.log"))
        rules = RuleLibrary(directory: support, includingBundled: true)
        ruleCatalog = RuleCatalog(directory: support)
        settings = AppSettings()
        accounts = AccountStore()
        #if DEBUG
        // 截图模式：演示账号已读进内存，从钥匙串删掉（正常启动时无操作）
        if demo != nil { ScreenshotMode.accountsLoaded() }
        #endif
        bookmarks = BookmarkStore(directory: support)
        resolvers = ShareResolvers(credentials: accounts.vault, options: settings.resolverOptions)
        uploads = UploadStore(resolvers: resolvers)
        videoService = VideoParseService(credentials: accounts.vault, webExtractor: HeadlessWebExtractor())

        let snapshot = settings.snapshot
        // 被系统在后台拉起（投递后台下载事件）时不开前台下载：很快会被挂起，排队的单文件任务改交给后台会话
        let launchedInBackground = UIApplication.shared.applicationState == .background
        let engine = DownloadEngine(baseDirectory: support, downloadsDirectory: documents,
                                    launchedInBackground: launchedInBackground,
                                    archive: DownloadArchive(key: Keychain.taskKey())) { snapshot.get() }
        background = BackgroundTransfers(engine: engine, staging: support.appendingPathComponent("background", isDirectory: true))
        let transfers = background
        Task { [transfers] in await engine.setBackgroundSubmitter { [weak transfers] jobs in transfers?.submit(jobs) } }
        // 兜底：被系统在后台拉起、之后用户才打开应用时，场景的 .active 不一定会走到 scenePhaseChanged，
        // 应用一变成活跃就把引擎切回前台（重复调用无副作用）
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            Task { transfers.cancel(itemIds: Set(await engine.enterForeground())) }
        }
        downloads = DownloadStore(engine: engine, resolvers: resolvers, videoService: videoService, background: background)
        torrents = TorrentFetchStore(cacheDirectory: engine.torrentCacheDirectory,
                                     extraTrackers: { [settings] in settings.useExtraTrackers ? TorrentDefaults.publicTrackers : [] })
        background.reconcile()

        let resolvers = self.resolvers
        let onFinished: @Sendable (DownloadItem) async -> Void = { [weak self] item in
            // 夸克兜底转存产生的临时目录：下载完成后删除
            if let cleanup = item.request.cleanup, let platform = SharePlatform(rawValue: cleanup.platform) {
                await AccountSlot.$current.withValue(cleanup.slot ?? 0) {
                    await resolvers.resolver(for: platform)?.cleanup(token: cleanup.token)
                }
            }
            await self?.didFinish(item)
        }
        let onFailed: @Sendable (DownloadItem) async -> Void = { [weak self] item in
            await self?.didFail(item)
        }
        Task { await engine.configure(merger: MediaTools.merger, onFinished: onFinished, onFailed: onFailed) }
        let settings = self.settings
        downloads.rules = rules
        downloads.externalFolder = { settings.exportFolder }
        downloads.onRemovalFailure = { [weak self] count in
            self?.show("\(count) 项无法核实原文件或删除失败，已保留记录。请在「文件」中核对，或仅删除记录。", error: true)
        }
        uploads.onMessage = { [weak self] message, isError in self?.show(message, error: isError) }
    }

    /// 下载失败：像是直链过期（403 / 404 / 410 / 412）且能重新取链的，自动换链继续一次；仍失败才通知
    private func didFail(_ item: DownloadItem) async {
        let message = item.errorMessage ?? ""
        if item.needsFreshLink, !autoRefreshed.contains(item.id) {
            autoRefreshed.insert(item.id)
            do {
                try await downloads.refreshLink(item)
                Log.info("直链过期，已自动重新取链：\(item.displayName)")
                return
            } catch {
                Log.error("自动重新取链失败：\(item.displayName)：\(error.localizedDescription)")
            }
        }
        if notifiesInBackground { Notifier.downloadFailed(item.displayName, message: message.isEmpty ? "未知错误" : message) }
        // 实况照片的另一半下载失败：已下完的这一半不再等，单独存
        await releaseHeldLiveHalves()
    }

    /// 应用不在前台时发本地通知（包括被系统在后台唤醒、没有界面的时候）；多个任务的完成 / 失败合并成一条
    private var notifiesInBackground: Bool {
        UIApplication.shared.applicationState != .active && settings.notifyOnFinish
    }

    /// 实况照片的另一半还在下载（排队、下载中、暂停）：先不存，等另一半下完时一起存成实况照片。
    /// 读引擎的最新列表（界面镜像可能还没收到刚完成的状态）
    private func partnerPending(_ item: DownloadItem) async -> Bool {
        let names = Set(LivePhoto.partnerNames(for: item.request.fileName))
        guard !names.isEmpty else { return false }
        return await downloads.engine.snapshot().contains {
            $0.id != item.id && $0.request.folder == item.request.folder && names.contains($0.request.fileName)
                && $0.status != .completed && $0.status != .failed
        }
    }

    private func didFinish(_ item: DownloadItem) async {
        if notifiesInBackground { Notifier.downloadFinished(item.displayName) }
        guard let url = downloads.engine.fileURL(for: item) else { return }
        let wantsPhotos = settings.autoSaveToPhotos && MediaTools.canSaveToPhotos(url)
        if wantsPhotos, await partnerPending(item) {
            // 另一半还没下完：这一半先留在下载目录（不移到外部文件夹），否则配对时找不到它
            heldLiveHalves[item.id] = item
            await releaseHeldLiveHalves()
            return
        }
        // 已在等它的另一半：存成一张实况照片，再把两半都移走
        let partners = heldLiveHalves.values.filter {
            $0.request.folder == item.request.folder && LivePhoto.isPartner($0.request.fileName, of: item.request.fileName)
        }
        for partner in partners { heldLiveHalves[partner.id] = nil }
        if wantsPhotos {
            // 另一半在等它时，那一半的回调已经走完，不会再来存
            await saveToPhotos(item, file: url, partnerMayFollow: partners.isEmpty)
        }
        await exportIfNeeded(item, file: url)
        for partner in partners {
            if let file = downloads.engine.fileURL(for: partner) { await exportIfNeeded(partner, file: file) }
        }
        await releaseHeldLiveHalves()
    }

    /// 在等另一半的实况照片：另一半已不会再完成（下载失败、被删除）的，单独存相册、移到外部文件夹
    private func releaseHeldLiveHalves() async {
        for (id, held) in heldLiveHalves {
            // 中途可能已被另一半的完成回调取走
            guard heldLiveHalves[id] != nil else { continue }
            if await partnerPending(held) { continue }
            // 另一半刚下完、它的完成回调还没轮到：由那边一起存成实况照片
            let finishedAt = held.finishedAt ?? .distantPast
            let partnerJustDone = await downloads.engine.snapshot().contains {
                $0.status == .completed && $0.request.folder == held.request.folder
                    && LivePhoto.isPartner($0.request.fileName, of: held.request.fileName)
                    && ($0.finishedAt ?? .distantPast) >= finishedAt
            }
            if partnerJustDone || heldLiveHalves[id] == nil { continue }
            heldLiveHalves[id] = nil
            guard let url = downloads.engine.fileURL(for: held) else { continue }
            Log.info("实况照片的另一半没能下完，单独保存：\(held.displayName)")
            await saveToPhotos(held, file: url, partnerMayFollow: false)
            await exportIfNeeded(held, file: url)
        }
    }

    /// 自动存相册：实况照片的两半配对存一次（另一半的回调再来时跳过）。
    /// partnerMayFollow：另一半的完成回调可能还会来（两半几乎同时下完）
    private func saveToPhotos(_ item: DownloadItem, file: URL, partnerMayFollow: Bool) async {
        if let key = LivePhoto.pairKey(for: item.request.fileName).map({ item.request.folder + "/" + $0 }) {
            if savedLivePairs.remove(key) != nil {
                // 另一半已经把这一对存好了
                return
            }
            if partnerMayFollow, LivePhoto.pair(for: file) != nil { savedLivePairs.insert(key) }
        }
        do {
            try await MediaTools.saveToPhotosSmart(file)
        } catch {
            // 自动存相册在后台悄悄进行：提示里带上是哪一步出的错
            show("自动存相册失败：\(error.localizedDescription)", error: true)
        }
    }

    /// 设置了「完成后移动到」时，把文件（保留子目录）移到所选文件夹
    /// 安全作用域权限由 `AppSettings.resolveExportFolder()` 持有，不在此重复 `start/stop`，避免提前撤销整应用权限
    private func exportIfNeeded(_ item: DownloadItem, file: URL) async {
        guard let folder = settings.exportFolder else { return }
        let sub = (item.outputPath as NSString?)?.deletingLastPathComponent ?? ""
        do {
            // 大文件跨卷复制可能要几十秒，放到后台线程，不卡界面
            let target = try await Task.detached(priority: .utility) { () throws -> URL in
                let target = try DownloadDestination.exportCopy(file, to: folder, folder: sub,
                                                                stopOnConflict: item.request.stopOnConflict == true)
                return target
            }.value
            let location = folder.lastPathComponent + (sub.isEmpty ? "" : "/" + sub) + "/" + target.lastPathComponent
            try await downloads.engine.markExported(item.id, to: location, file: target)
        } catch {
            show("移动到所选文件夹失败：\(error.localizedDescription)", error: true)
        }
    }

    /// 网盘更新：打开发布说明里的网盘分享，找到最大的 .ipa 直接下载；做不到（要登录、要验证、没有安装包）就打开分享页让用户自己选
    func startUpdateDownload(_ share: ParsedShare) async {
        do {
            guard let resolver = resolvers.resolver(for: share.platform) else { throw CloudnError("暂不支持\(share.platform.displayName)") }
            let session = try await resolver.openSession(share, pwd: share.pwd)
            guard let file = try await UpdatePackage.findPackage(resolver: resolver, session: session) else {
                throw CloudnError("分享里没有找到 .ipa 安装包")
            }
            let link = try await resolver.downloadLink(session, file: file)
            downloads.enqueue(link: link, platform: share.platform, folder: "",
                              origin: ShareOrigin(platform: share.platform, shareURL: share.url, pwd: share.pwd ?? "", file: file))
            showTransfers()
            show("已开始下载 \(file.name)")
        } catch {
            var text = share.url
            if let pwd = share.pwd, !pwd.isEmpty, ShareLinkParser.parse(text)?.pwd != pwd { text += " 提取码：\(pwd)" }
            pendingInput = text
            selectedTab = .resolve
            show("自动下载失败，已打开分享页：\(error.localizedDescription)", error: true)
        }
    }

    static var currentVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }

    /// 启动 / 回到前台时的自动检查：每天最多一次，跳过用户忽略的版本，失败静默
    func autoCheckForUpdates() {
        guard settings.autoCheckUpdates else { return }
        if let last = settings.lastUpdateCheck, Date().timeIntervalSince(last) < 86_400 { return }
        settings.lastUpdateCheck = Date()
        Task {
            guard let release = try? await UpdateChecker.check(current: Self.currentVersion, includePrerelease: settings.acceptPrerelease),
                  release.tag != settings.skippedVersion else { return }
            availableUpdate = release
        }
    }

    func show(_ message: String, error: Bool = false) {
        if error { Log.error(message) }
        toast = Toast(message: message, isError: error)
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    /// 打开外部传入的链接：lanfetch://resolve?text=...
    func handle(url: URL) {
        if url.isFileURL {
            if url.pathExtension.lowercased() == "torrent" { openTorrentFile(url) }
            return
        }
        guard url.scheme == "lanfetch", let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        // 点实时活动（锁屏 / 灵动岛）：直接到下载页
        switch comps.host {
        case "downloads", "tasks": showTransfers(completed: comps.path == "/completed")
        case "platforms", "drives": showPlatforms(comps.path == "/videos" ? .videos : .drives)
        case "files": showFiles(comps.path == "/cloud" ? .cloud : .local)
        case "plugins": selectedTab = .plugins
        case "settings", "me": selectedTab = .settings
        case "resolve", "home": selectedTab = .resolve
        default: return
        }
        guard comps.host == "resolve" || comps.host == "home" else { return }
        if let text = comps.queryItems?.first(where: { $0.name == "text" || $0.name == "url" })?.value, !text.isEmpty {
            pendingInput = text
            selectedTab = .resolve
        }
    }

    /// 读种子文件：元数据直接进缓存，解析页列出文件（不用再向节点要）
    func openTorrentFile(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let (info, trackers) = try TorrentInfo.parse(torrentFile: try Data(contentsOf: url))
            TorrentMetadataCache.save(info, in: downloads.engine.torrentCacheDirectory)
            pendingTorrent = TorrentTarget(magnet: MagnetLink(infoHash: info.infoHash, displayName: info.name, trackers: trackers))
            selectedTab = .resolve
        } catch {
            show("无法打开种子文件：\(error.localizedDescription)", error: true)
        }
    }

    /// 进入后台：单文件任务剩余分片交给系统后台会话；其余任务借一段后台执行时间，到期前暂停、回到前台再继续。
    /// 只在真正进入后台时交出：下拉通知中心 / 控制中心、系统弹窗只是 inactive，交出去会白白断掉前台的多连接下载
    func scenePhaseChanged(_ phase: ScenePhase) {
        let engine = downloads.engine
        switch phase {
        case .active:
            TransferEvidence.shared.record(.foreground)
            autoCheckForUpdates()
            endBackgroundTask()
            Notifier.resetSummary()
            let ids = suspendedIds
            suspendedIds = []
            let sessions = background
            Task {
                // 交给后台会话的任务收回前台（已写回的段保留），多连接、限速重新生效；会话里没下完的段撤掉
                let reclaimed = await engine.enterForeground()
                sessions.cancel(itemIds: Set(reclaimed))
                await engine.endSuspension()
                if !ids.isEmpty { await engine.resume(ids) }
            }
            return
        case .background:
            TransferEvidence.shared.record(.background)
            QuickActions.refresh(self)
            downloads.enterBackground()
        default:
            return
        }
        // 运行中的单文件任务交给后台会话；之后排队的单文件任务也探测后陆续交过去，不再开前台下载
        let transfers = self.background
        Task { transfers.submit(await engine.enterBackground()) }
        guard downloads.activeCount > 0, backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "downloads") { [weak self] in
            // 必须在回调返回前结束后台任务，否则系统会直接杀掉应用；暂停落盘由下面提前开始的计时完成
            MainActor.assumeIsolated { self?.endBackgroundTask() }
        }
        expiryWatch?.cancel()
        expiryWatch = Task { [weak self] in
            // 后台时间只剩几秒时提前暂停前台任务、干净落盘，再交还系统
            while !Task.isCancelled {
                let remaining = UIApplication.shared.backgroundTimeRemaining
                if remaining < 6 { break }
                try? await Task.sleep(nanoseconds: UInt64(min(remaining - 6, 5) * 1_000_000_000))
            }
            guard !Task.isCancelled else { return }
            await self?.suspendForegroundTransfers()
        }
    }

    /// 后台执行时间用完：暂停仍在前台下载的任务，干净落盘后再交还系统
    private func suspendForegroundTransfers() async {
        let paused = await downloads.engine.pauseForegroundForSuspension()
        if Task.isCancelled {
            // Returning to the foreground may have raced with the actor hop.
            await downloads.engine.endSuspension()
            await downloads.engine.resume(paused)
            return
        }
        suspendedIds += paused
        endBackgroundTask()
    }

    private func endBackgroundTask() {
        expiryWatch?.cancel()
        expiryWatch = nil
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}

#if DEBUG && targetEnvironment(simulator)
extension AppModel {
    private func localProof(_ leaf: String, _ value: String) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(leaf)
        try? Data(value.utf8).write(to: url, options: .atomic)
    }

    private static func checkMergedFile(_ url: URL) async throws {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        guard abs(duration.seconds - 2) < 0.15 else { throw CloudnError("时长不符") }
        for type in [AVMediaType.video, .audio] {
            let tracks = try await asset.loadTracks(withMediaType: type)
            guard tracks.count == 1, let track = tracks.first else { throw CloudnError("轨道数量不符") }
            let reader = try AVAssetReader(asset: asset)
            let samples = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
            guard reader.canAdd(samples) else { throw CloudnError("无法读取轨道") }
            reader.add(samples)
            guard reader.startReading() else { throw CloudnError("无法启动轨道读取") }
            var count = 0
            var empty = 0
            while let sample = samples.copyNextSampleBuffer() {
                if CMSampleBufferGetNumSamples(sample) == 0 { empty += 1 }
                else if CMSampleBufferGetTotalSampleSize(sample) > 0 { count += CMSampleBufferGetNumSamples(sample) }
            }
            guard reader.status == .completed, count > 1 else { throw CloudnError("轨道无有效样本") }
            let leaf = type == .video ? "LFDash.video" : "LFDash.audio"
            let report = FileManager.default.temporaryDirectory.appendingPathComponent(leaf)
            try Data("\(count) \(empty)".utf8).write(to: report, options: .atomic)
        }
        // A video-only source must not pass the two-track merger.
        let test = FileManager.default.temporaryDirectory.appendingPathComponent("invalid-dash.mp4")
        let video = FileManager.default.temporaryDirectory.appendingPathComponent("only-video.m4s")
        let (data, _) = try await URLSession.shared.data(from: URL(string: "http://127.0.0.1:8765/lf-video.m4s")!)
        try data.write(to: video)
        defer { try? FileManager.default.removeItem(at: video) }
        do {
            try await MediaTools.merger(video, video, test)
            throw CloudnError("不应发布静音成品")
        } catch is MediaTools.MergeError {
            guard !FileManager.default.fileExists(atPath: test.path), try Data(contentsOf: video) == data else {
                throw CloudnError("失败后未保留分轨")
            }
        }
    }

    private func waitForTestWindow() async -> Bool {
        // The root task can run before the simulator has activated its
        // window. Submit only after the home screen can receive user input.
        for _ in 0..<240 {
            if Task.isCancelled { return false }
            if UIApplication.shared.applicationState == .active {
                try? await Task.sleep(for: .seconds(1))
                if UIApplication.shared.applicationState == .active && !Task.isCancelled { return true }
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
        return false
    }

    private func checkSystemTransfer(resuming: Bool, online: Bool = false) async {
        guard settings.acceptedNotice else { return }
        let engine = downloads.engine
        let address = online
            ? "https://www.python.org/ftp/python/3.12.10/Python-3.12.10.tar.xz"
            : "http://127.0.0.1:8765/file/9437231?slow=1"
        let prefix = online ? "PublicRange" : "LFRange"
        let size: Int64 = online ? 20_520_960 : 9_437_231
        guard await waitForTestWindow() else { return }
        if resuming {
            guard let item = await engine.snapshot().first(where: { $0.request.url == address }),
                  item.status == .paused, item.receivedBytes > 0, item.chunks.first?.validator != nil else { return }
            localProof(prefix + ".restored", String(item.receivedBytes))
            background.submit(await engine.enterBackground())
            await engine.resume(item.id)
        } else {
            let previous = settings.speedLimitKB
            if online { settings.speedLimitKB = 256 }
            defer { if online { settings.speedLimitKB = previous } }
            var request = DownloadRequest(url: address, fileName: prefix + ".bin")
            if online {
                request.preferredConnections = 1
                request.preferredSegments = 1
            }
            // Do not depend on the simulator's main-thread polling interval.
            // Subscribe before enqueue and use the ordinary engine pause API.
            let result = await Task.detached(priority: .userInitiated) { [request] () -> String in
                let stream = await engine.updates()
                let id = await engine.enqueue(request)
                for await items in stream {
                    guard let item = items.first(where: { $0.id == id }) else { continue }
                    if item.status == .failed { return "failed" }
                    if item.status == .completed { return "already finished" }
                    guard item.status == .running, item.receivedBytes > 0 else { continue }
                    guard item.chunks.first?.validator != nil else { return "no validator" }
                    await engine.pause(id)
                    guard let paused = await engine.snapshot().first(where: { $0.id == id }),
                          paused.receivedBytes > 0, paused.receivedBytes < size, paused.status == .paused,
                          paused.chunks.first?.validator != nil else { return "invalid pause" }
                    return String(paused.receivedBytes)
                }
                return "no progress"
            }.value
            if online { settings.speedLimitKB = previous }
            localProof(prefix + (Int64(result) == nil ? ".invalid" : ".paused"), result)
        }
    }

    /// 默认只使用回环。独立的显式源测试仅使用审核过的固定包与公开样例，不接收外部 URL 参数。
    func runLocalDownloadCheckIfRequested() {
        if ProcessInfo.processInfo.arguments.contains("-LanFetchDAVCheck") {
            guard settings.acceptedNotice, !accounts.isLoggedIn(.webdav) else { return }
            Task {
                let base = "http://127.0.0.1:8765/dav/"
                let value = WebDAVResolver.makeCredential(url: base, username: "fixture", password: UUID().uuidString)
                guard await accounts.login(.webdav, cookie: value) != nil else { return }
                selectedTab = .resolve
                pendingInput = base + "test%20file.bin"
                for _ in 0..<90 {
                    if downloads.items.contains(where: { $0.status == .completed && $0.request.source == "WebDAV" }) {
                        break
                    }
                    try? await Task.sleep(for: .seconds(1))
                }
                await accounts.logout(.webdav)
                let proof = FileManager.default.temporaryDirectory.appendingPathComponent("dav-logged-out")
                if !accounts.isLoggedIn(.webdav) { try? Data("ok".utf8).write(to: proof, options: .atomic) }
            }
            return
        }
        let args = ProcessInfo.processInfo.arguments
        if ["-LanFetch115Check", "-LanFetchXHSCheck", "-LanFetchBiliCheck", "-LanFetchPauseCheck"].contains(where: { args.contains($0) }) {
            TransferEvidence.shared.start()
        }
        if args.contains("-LanFetch115Check") || args.contains("-LanFetchXHSCheck") {
            let kind: AccountKind = args.contains("-LanFetch115Check") ? .pan115 : .xiaohongshu
            guard settings.acceptedNotice, !accounts.isLoggedIn(kind) else { return }
            selectedTab = .resolve
            let file = kind == .pan115 ? "fixture.bin" : "LFNote.mp4"
            Task {
                guard await waitForTestWindow() else { return }
                pendingInput = kind == .pan115
                    ? "https://115cdn.com/s/sw76543210 接收码 abc1"
                    : "https://www.xiaohongshu.com/explore/1234567890abcdef12345678?xsec_token=lf%2Bsample"
                localProof(file + ".submitted", "ready")
                for _ in 0..<120 {
                    try? await Task.sleep(for: .seconds(1))
                    let items = await downloads.engine.snapshot().filter { $0.request.fileName == file }
                    guard items.count == 1, let item = items.first, item.status == .completed,
                          accounts.isLoggedIn(kind) else { continue }
                    await accounts.logout(kind)
                    guard !accounts.isLoggedIn(kind) else { return }
                    localProof(file + ".login", "ok")
                    return
                }
            }
            return
        }
        if args.contains("-LanFetchBiliCheck") {
            guard settings.acceptedNotice, !accounts.isLoggedIn(.bilibili) else { return }
            selectedTab = .resolve
            pendingInput = "https://www.bilibili.com/video/BV1LF1234567"
            Task {
                for _ in 0..<100 {
                    try? await Task.sleep(for: .seconds(1))
                    guard let item = await downloads.engine.snapshot().first(where: { $0.request.fileName == "LFDash.mp4" }) else { continue }
                    if item.status == .failed {
                        localProof("LFDash.failed", "failed")
                        return
                    }
                    guard case .dash = item.request.kind, item.status == .completed,
                          let url = downloads.engine.fileURL(for: item) else { continue }
                    do {
                        try await Self.checkMergedFile(url)
                        localProof("LFDash.mp4.merge", "ok")
                    } catch { localProof("LFDash.mp4.merge", "invalid") }
                    return
                }
            }
            return
        }
        if args.contains("-LanFetchPublicPauseCheck") || args.contains("-LanFetchPublicRangeCheck") {
            let resuming = args.contains("-LanFetchPublicRangeCheck")
            if !resuming { TransferEvidence.shared.start() }
            localProof(resuming ? "PublicRange.launch" : "PublicPause.launch", "ready")
            Task { await checkSystemTransfer(resuming: resuming, online: true) }
            return
        }
        if args.contains("-LanFetchPauseCheck") || args.contains("-LanFetchRangeCheck") {
            Task { await checkSystemTransfer(resuming: args.contains("-LanFetchRangeCheck")) }
            return
        }
        if ProcessInfo.processInfo.arguments.contains("-LanFetchSourceCheck") {
            guard settings.acceptedNotice, rules.entries.filter({ $0.current.bundled }).count == 3,
                  rules.matches("https://registry.npmjs.org/is-number/7.0.0").first?.current.checksum ==
                    "b2994b0ebbadfe4c7bf318e6a3c7eed64a262b98590574d7574a22e6fdc74061" else { return }
            selectedTab = .resolve
            pendingInput = "https://registry.npmjs.org/is-number/7.0.0"
            return
        }
        let fixture = "http://127.0.0.1:8765/file/5242919"
        if ProcessInfo.processInfo.arguments.contains("-LanFetchReopenCheck") {
            guard bookmarks.isBookmarked(fixture), bookmarks.history.first?.text == fixture,
                  bookmarks.history.filter({ $0.text == fixture }).count == 1 else { return }
            guard settings.palette.id == "jade", settings.accentHex == "324EAD",
                  settings.appearance == .dark else { return }
            settings.palette = .clay
            settings.appearance = .system
            let engine = downloads.engine
            Task {
                let saved = await engine.snapshot()
                guard !engine.stateLocked, saved.contains(where: {
                    $0.status == .completed && $0.outputPath == "lanfetch-check.bin" &&
                    $0.receivedBytes == 5_242_919 && $0.request.source == "本机测试"
                }) else { return }
                let proof = FileManager.default.temporaryDirectory.appendingPathComponent("lanfetch-reopened")
                try? Data("restored".utf8).write(to: proof, options: .atomic)
            }
            return
        }
        guard ProcessInfo.processInfo.arguments.contains("-LanFetchLocalCheck") else { return }
        settings.acceptedNotice = true
        settings.notifyOnFinish = false
        bookmarks.add(title: "本机测试", text: fixture, source: "测试")
        bookmarks.record(title: "记录", text: fixture, source: "测试")
        bookmarks.record(title: "记录更新", text: fixture, source: "测试")
        // In-memory fixtures only. Do not save these to AccountVault or contact any provider.
        do {
            let instant = Date(timeIntervalSinceReferenceDate: 800)
            let primary = Account(cookie: "invalid-primary", nickname: "测试主账号", updatedAt: instant)
            let extra = Account(cookie: "invalid-extra", nickname: "测试附加账号", updatedAt: instant)
            let password = UUID().uuidString
            let backup = try AuthBackup.export([.quark: primary], extras: [.quark: [extra]], passphrase: password)
            let restored = try AuthBackup.decrypt(backup, passphrase: password)
            guard restored.count == 2, restored.accounts[.quark] == primary, restored.extras[.quark] == [extra] else { return }
        } catch { return }

        // 在干净模拟器的进程内检查打包后的资源与外观偏好，重启后会再次读回。
        do {
            let plugins = try BuiltInPlugin.catalog.get()
            guard plugins.count == 16 else { return }
            for plugin in plugins {
                let result = try plugin.parse(plugin.example)
                guard result.files.count == 1, result.files.first?.fileName == "LanFetch.meta4" else { return }
            }
        } catch { return }
        guard Set(AppPalette.all.map(\.id)).count == 8,
              let jade = AppPalette.all.first(where: { $0.id == "jade" }) else { return }
        for palette in AppPalette.all {
            settings.palette = palette
            guard settings.palette == palette, settings.accentHex == palette.accent else { return }
        }
        settings.palette = jade
        settings.accentHex = "324EAD"
        settings.appearance = .dark
        for (path, tab) in [("me", AppTab.settings), ("drives", .platforms), ("platforms/videos", .platforms),
                            ("files/cloud", .downloads), ("files", .downloads), ("plugins", .plugins),
                            ("settings", .settings), ("home", .resolve), ("tasks/completed", .downloads),
                            ("downloads", .downloads)] {
            guard let route = URL(string: "lanfetch://" + path) else { return }
            handle(url: route)
            guard selectedTab == tab else { return }
            if tab == .downloads && showCompleted != path.hasSuffix("/completed") { return }
            if tab == .platforms && platformGroup != (path.hasSuffix("/videos") ? .videos : .drives) { return }
            if path.hasPrefix("files") {
                guard transferSection == .files, fileLocation == (path.hasSuffix("/cloud") ? .cloud : .local) else { return }
            }
        }
        downloads.enqueue(DownloadRequest(url: fixture,
                                          fileName: "lanfetch-check.bin", source: "本机测试"))
    }
}
#endif
