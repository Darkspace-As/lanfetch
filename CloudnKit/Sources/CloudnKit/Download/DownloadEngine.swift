// Cloudn · SPDX-License-Identifier: AGPL-3.0-or-later
import Foundation

/// 音视频分轨合并（iOS 端用 AVFoundation 实现）：输入视频轨、音轨文件，输出合并后的文件
public typealias TrackMerger = @Sendable (_ video: URL, _ audio: URL, _ output: URL) async throws -> Void

/// 下载引擎：任务排队与并发控制、断点续传、任务表持久化。
///
/// - 工作目录 `workDirectory/<id>/` 存放未完成数据；完成后移动到 `downloadsDirectory/<folder>/<文件名>`。
/// - 设置项通过闭包读取，修改后对下一个开始的任务即时生效。
public actor DownloadEngine {
    public nonisolated let downloadsDirectory: URL
    /// BT 元数据缓存（解析页取到的种子信息，开始下载时直接用）
    public nonisolated let torrentCacheDirectory: URL
    private let torrentNetwork: TorrentNetwork
    private let workDirectory: URL
    private let archive: DownloadArchive?
    public nonisolated let stateLocked: Bool
    private let stateFile: URL
    /// 上一版任务表：每次覆盖前留一份，任务表写坏了启动时从它恢复
    private let backupFile: URL
    private let settings: @Sendable () -> DownloadSettings
    private var merger: TrackMerger?
    private var onFinished: (@Sendable (DownloadItem) async -> Void)?
    private var onFailed: (@Sendable (DownloadItem) async -> Void)?

    private var items: [DownloadItem]
    private var runners: [UUID: Task<Void, Never>] = [:]
    private var progress: [UUID: TransferProgress] = [:]
    private var lastBytes: [UUID: (Int64, Date)] = [:]
    /// 后台会话里各分片已收到、但还没写回数据文件的字节数（只用于显示进度）
    private var backgroundBytes: [UUID: [Int: Int64]] = [:]
    /// 上次因后台进度推送列表的时间：十几段同时回报时每秒可能几十次，推送限流到每 0.5 秒一次
    private var lastBackgroundPush = Date.distantPast
    private var observers: [UUID: AsyncStream<[DownloadItem]>.Continuation] = [:]
    private var ticker: Task<Void, Never>?
    private var lastSave = Date.distantPast
    /// 应用即将被挂起：暂停的任务不应让排队任务顶上来
    private var suspended = false
    private var wifiAvailable = false
    /// 每次开始运行分配一个编号；旧的运行（已被暂停 / 换链取消）结束时不能改动新一轮的状态
    private var runIds: [UUID: UUID] = [:]
    /// 回调还没配置好时完成的任务（后台会话唤醒时可能先于 configure 到达），配置后补发
    private var pendingFinished: [DownloadItem] = []
    /// 每个任务最近一次开始的运行：新一轮先等旧一轮（已取消）彻底退出，两轮不会同时写同一批文件
    private var lastRunner: [UUID: Task<Void, Never>] = [:]
    /// 应用在后台（或被系统在后台拉起）：不开前台下载，排队的单文件任务探测后交给系统后台会话
    private var backgroundMode = false
    /// 把分片交给系统后台会话（由应用设置）
    private var backgroundSubmitter: (@Sendable ([BackgroundChunkJob]) -> Void)?
    /// 正在为交给后台而探测的任务
    private var handingOff = Set<UUID>()
    /// 这次在后台已失败过的任务：不再交给后台会话，等回到前台由前台引擎处理（免得反复失败反复交）
    private var handOffBlocked = Set<UUID>()
    /// 交给后台会话时每段的大小上限：下完一段写回一段，失败或被取消只丢这一段
    private var handOffPieceSize: Int64 = 32 * 1024 * 1024
    private let limiter: RateLimiter
    private let streamer: StreamingSession
    private let client: HTTPClient

    /// launchedInBackground：系统为投递后台会话事件在后台拉起了应用，这时不开前台下载（马上会被挂起）
    public init(baseDirectory: URL, downloadsDirectory: URL, client: HTTPClient = .shared,
                torrentNetwork: TorrentNetwork = TorrentNetworks.system, launchedInBackground: Bool = false,
                archive: DownloadArchive? = nil, settings: @escaping @Sendable () -> DownloadSettings) {
        let workDir = baseDirectory.appendingPathComponent("work", isDirectory: true)
        let state = baseDirectory.appendingPathComponent("downloads.json")
        let backup = baseDirectory.appendingPathComponent("downloads.json.bak")
        self.downloadsDirectory = downloadsDirectory
        torrentCacheDirectory = baseDirectory.appendingPathComponent("torrents", isDirectory: true)
        self.torrentNetwork = torrentNetwork
        workDirectory = workDir
        self.archive = archive
        stateFile = state
        backupFile = backup
        self.settings = settings
        self.client = client
        backgroundMode = launchedInBackground
        let limiter = RateLimiter()
        self.limiter = limiter
        streamer = StreamingSession(limiter: limiter)
        let fm = FileManager.default
        try? fm.createDirectory(at: workDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: downloadsDirectory, withIntermediateDirectories: true)
        let hadState = fm.fileExists(atPath: state.path) || fm.fileExists(atPath: backup.path)
        let migrationOK: Bool
        do {
            try archive?.prepare([state, backup, baseDirectory.appendingPathComponent("downloads.damaged.json")],
                                 marker: baseDirectory.appendingPathComponent("archive-v1"))
            migrationOK = true
        } catch { migrationOK = false }
        let loaded = migrationOK ? Self.loadItems(state: state, backup: backup, archive: archive) : nil
        stateLocked = !migrationOK || (hadState && loaded == nil)
        if let saved = loaded {
            // 上次进程被杀时仍在运行的任务恢复成暂停，由用户决定是否继续（直链可能已过期）；
            // 已交给系统后台会话的任务保持运行，等会话把结果送回来（或由 reconcileBackground 退回前台）
            let restored = saved.map { item in
                var copy = item
                if (copy.status == .running && !copy.backgrounded) || copy.status == .merging { copy.status = .paused }
                if copy.status != .running { copy.backgrounded = false }
                return copy
            }
            items = restored
            for item in restored where item.status != .completed && (item.backgrounded || item.receivedBytes > 0 || item.phase > 0) {
                TransferEvidence.shared.record(.restored, item: item, bytes: item.chunks.reduce(0) { $0 + $1.received })
            }
            Self.removeOrphanWork(in: workDir, keeping: Set(restored.filter { $0.status != .completed }.map(\.id)))
        } else {
            items = []
            if !hadState && migrationOK {
                Self.removeOrphanWork(in: workDir, keeping: [])
            }
        }
        // 任务表在却完全读不出来时不清理工作目录：里面可能还有能找回的数据
    }

    /// 读任务表：逐条解码，坏掉的记录跳过（记日志），不让一条坏记录清空整个列表；主文件读不出时用上一版备份。
    /// 有损坏时原样留一份 downloads.damaged.json 供排查；改用备份时删掉坏的主文件，免得下次保存把它当成「上一版」盖掉好的备份
    static func loadItems(state: URL, backup: URL, archive: DownloadArchive? = nil) -> [DownloadItem]? {
        func read(_ bytes: Data) -> (items: [DownloadItem], skipped: Int)? {
            guard let archive else { return decodeItems(bytes) }
            guard let json = try? archive.open(bytes) else { return nil }
            return decodeItems(json)
        }
        let fm = FileManager.default
        let damaged = state.deletingLastPathComponent().appendingPathComponent("downloads.damaged.json")
        var mainDamaged = false
        if let data = try? Data(contentsOf: state) {
            if let decoded = read(data), !(decoded.items.isEmpty && decoded.skipped > 0) {
                if decoded.skipped > 0 {
                    Log.error("任务表里有 \(decoded.skipped) 条记录无法读取，已跳过")
                    try? data.write(to: damaged, options: .atomic)
                }
                return decoded.items
            }
            Log.error("任务表无法读取，尝试从备份恢复")
            if archive == nil || data.starts(with: DownloadArchive.prefix) { try? data.write(to: damaged, options: .atomic) }
            mainDamaged = true
        }
        guard let data = try? Data(contentsOf: backup), let decoded = read(data) else { return nil }
        if decoded.skipped > 0 { Log.error("任务表备份里有 \(decoded.skipped) 条记录无法读取，已跳过") }
        if mainDamaged { try? fm.removeItem(at: state) }
        Log.info("已从备份恢复任务表：\(decoded.items.count) 个任务")
        return decoded.items
    }

    /// 解码任务表：不是 JSON 数组时返回 nil；数组里解码失败的记录跳过并计数
    static func decodeItems(_ data: Data) -> (items: [DownloadItem], skipped: Int)? {
        guard let list = try? JSONDecoder().decode([LossyItem].self, from: data) else { return nil }
        let decoded = list.compactMap(\.item)
        return (decoded, list.count - decoded.count)
    }

    private struct LossyItem: Decodable {
        let item: DownloadItem?
        init(from decoder: Decoder) {
            item = try? DownloadItem(from: decoder)
        }
    }

    /// 删除工作目录里没有任务引用的 `<id>` 目录（任务被删时进程刚好被杀等留下的）
    static func removeOrphanWork(in directory: URL, keeping ids: Set<UUID>) {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        for entry in entries {
            guard let id = UUID(uuidString: entry.lastPathComponent), !ids.contains(id) else { continue }
            Log.info("清理残留的下载数据：\(entry.lastPathComponent)")
            try? fm.removeItem(at: entry)
        }
    }

    public func configure(merger: TrackMerger?, onFinished: (@Sendable (DownloadItem) async -> Void)?,
                          onFailed: (@Sendable (DownloadItem) async -> Void)? = nil) {
        self.merger = merger
        self.onFinished = onFinished
        self.onFailed = onFailed
        if let onFinished, !pendingFinished.isEmpty {
            let finished = pendingFinished
            pendingFinished = []
            Task { for item in finished { await onFinished(item) } }
        }
    }

    // MARK: 观察

    public func updates() -> AsyncStream<[DownloadItem]> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<[DownloadItem]>.makeStream(bufferingPolicy: .bufferingNewest(1))
        observers[id] = continuation
        continuation.yield(snapshot())
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeObserver(id) }
        }
        return stream
    }

    private func removeObserver(_ id: UUID) { observers[id] = nil }

    public func snapshot() -> [DownloadItem] {
        guard !wifiAvailable && items.contains(where: { $0.status == .queued && $0.request.wifiOnly == true }) else { return items }
        return items.map { item in
            var copy = item
            copy.waitingForWiFi = item.status == .queued && item.request.wifiOnly == true
            return copy
        }
    }

    /// 网络不可用时退回排队，手动暂停和已失败的任务不自动恢复。
    public func updateWiFi(_ connected: Bool) {
        guard connected != wifiAvailable else { return }
        wifiAvailable = connected
        guard items.contains(where: { $0.request.wifiOnly == true && $0.status.isActive }) else { return }
        if !connected {
            for i in items.indices where items[i].status == .running && items[i].request.wifiOnly == true {
                let id = items[i].id
                runners[id]?.cancel()
                runners[id] = nil
                runIds[id] = nil
                syncProgress(i)
                items[i].status = .queued
                items[i].speed = 0
            }
        }
        changed(force: true)
        schedule()
    }

    private func publish() {
        let list = snapshot()
        for c in observers.values { c.yield(list) }
    }

    // MARK: 操作

    @discardableResult
    public func enqueue(_ request: DownloadRequest) -> UUID {
        var item = DownloadItem(request: request)
        if case .file = request.kind, settings().wifiOnlyForFiles { item.request.wifiOnly = true }
        if stateLocked {
            item.status = .failed
            item.errorMessage = "任务存档暂不可用，请解锁设备后重启澜取。原存档已保留。"
        }
        items.insert(item, at: 0)
        TransferEvidence.shared.record(stateLocked ? .failed : .queued, item: item)
        changed(force: true)
        schedule()
        return item.id
    }

    public func pause(_ id: UUID) {
        pause([id])
    }

    /// 批量暂停：只落盘、发布一次
    public func pause(_ ids: [UUID]) {
        var touched = false
        for id in ids {
            guard let i = index(id), items[i].status.isActive else { continue }
            runners[id]?.cancel()
            runners[id] = nil
            runIds[id] = nil
            syncProgress(i)
            leaveBackground(i)
            items[i].status = .paused
            TransferEvidence.shared.record(.paused, item: items[i], bytes: items[i].receivedBytes)
            items[i].speed = 0
            touched = true
        }
        guard touched else { return }
        changed(force: true)
        schedule()
    }

    public func resume(_ id: UUID) {
        resume([id])
    }

    /// 批量继续（暂停的与失败的）：只落盘、发布一次
    public func resume(_ ids: [UUID]) {
        guard !stateLocked else { return }
        suspended = false
        var touched = false
        for id in ids {
            guard let i = index(id), items[i].status == .paused || items[i].status == .failed else { continue }
            handOffBlocked.remove(id)
            TransferEvidence.shared.record(.resumed, item: items[i], bytes: items[i].receivedBytes)
            items[i].status = .queued
            items[i].errorMessage = nil
            touched = true
        }
        guard touched else { return }
        changed(force: true)
        schedule()
    }

    /// 用新直链重新开始（直链过期后重新解析得到）
    public func retryRule(_ id: UUID, original: DownloadRequest, replacement: DownloadRequest) throws {
        guard !stateLocked, let i = index(id), items[i].status == .failed, items[i].request == original,
              original.ruleOrigin != nil, replacement.ruleOrigin == original.ruleOrigin,
              replacement.restrictedURLs == [replacement.url] else { throw CloudnError("任务已变化，已取消换链") }
        restart(id, with: replacement)
    }

    public func restart(_ id: UUID, with request: DownloadRequest) {
        guard let i = index(id) else { return }
        runners[id]?.cancel()
        runners[id] = nil
        runIds[id] = nil
        try? FileManager.default.removeItem(at: workDir(id))
        leaveBackground(i)
        handOffBlocked.remove(id)
        let wifiOnly = items[i].request.wifiOnly
        items[i].request = request
        if case .file = request.kind { items[i].request.wifiOnly = wifiOnly }
        items[i].chunks = []
        items[i].receivedBytes = 0
        items[i].totalBytes = request.expectedSize
        items[i].phase = 0
        items[i].segmentsDone = 0
        items[i].segmentsTotal = 0
        items[i].status = .queued
        items[i].errorMessage = nil
        progress[id] = nil
        changed(force: true)
        schedule()
    }

    /// 换一条新直链继续下载（同一文件重新取链，已下载的分片保留）。kind 不为空时一并替换（分轨视频的音轨直链也会过期）。
    /// 续传前会探测新直链的大小：和已下载部分的总长度对不上（已不是同一个文件）时丢掉已下的分片重新下载
    public func replaceLink(_ id: UUID, url: String, headers: [String: String], kind: DownloadKind? = nil) {
        guard let i = index(id), items[i].status != .completed else { return }
        runners[id]?.cancel()
        runners[id] = nil
        runIds[id] = nil
        syncProgress(i)
        leaveBackground(i)
        handOffBlocked.remove(id)
        let oldURL = URLComponents(string: items[i].request.url)
        let newURL = URLComponents(string: url)
        let sameResource = oldURL?.host != nil && oldURL?.scheme == newURL?.scheme &&
            oldURL?.host == newURL?.host && oldURL?.port == newURL?.port &&
            oldURL?.percentEncodedPath == newURL?.percentEncodedPath
        if !sameResource || !Self.sameKind(kind ?? items[i].request.kind, items[i].request.kind) {
            // 资源路径或任务类型改变时不能沿用原分片
            try? FileManager.default.removeItem(at: workDir(id))
            items[i].chunks = []
            items[i].receivedBytes = 0
            items[i].totalBytes = items[i].request.expectedSize
            items[i].phase = 0
            items[i].segmentsDone = 0
            items[i].segmentsTotal = 0
            progress[id] = nil
        }
        items[i].request.url = url
        items[i].request.headers = headers
        if let kind {
            items[i].request.kind = kind
            if case .file = kind {} else { items[i].request.wifiOnly = nil }
        }
        // 其他账号的旧直链多半也过期了，换链后只用新链
        items[i].request.mirrors = nil
        items[i].status = .queued
        items[i].errorMessage = nil
        changed(force: true)
        schedule()
    }

    /// 同一类下载（直链 / m3u8 / 分轨 / BT）；分轨的音轨直链换了不算换类
    static func sameKind(_ a: DownloadKind, _ b: DownloadKind) -> Bool {
        switch (a, b) {
        case (.file, .file), (.hls, .hls), (.dash, .dash), (.torrent, .torrent): return true
        default: return false
        }
    }

    public func remove(_ id: UUID, deleteFile: Bool) {
        remove([id], deleteFile: deleteFile)
    }

    /// 批量删除：只落盘、发布一次
    @discardableResult
    public func remove(_ ids: [UUID], deleteFile: Bool, externalFolder: URL? = nil) -> Int {
        let targets = Set(ids)
        var retained = Set<UUID>()
        let fm = FileManager.default
        for item in items where targets.contains(item.id) {
            if deleteFile, item.status == .completed {
                guard let root = item.outputPath != nil ? downloadsDirectory : externalFolder else {
                    retained.insert(item.id)
                    continue
                }
                do { try DownloadDestination.removeOriginal(item, in: root) }
                catch { retained.insert(item.id); continue }
            }
            runners[item.id]?.cancel()
            runners[item.id] = nil
            runIds[item.id] = nil
            lastRunner[item.id]?.cancel()
            lastRunner[item.id] = nil
            handingOff.remove(item.id)
            handOffBlocked.remove(item.id)
            progress[item.id] = nil
            backgroundBytes[item.id] = nil
            try? fm.removeItem(at: workDir(item.id))
        }
        items.removeAll { targets.contains($0.id) && !retained.contains($0.id) }
        changed(force: true)
        schedule()
        return retained.count
    }

    public func pauseAll() {
        pause(items.filter(\.status.isActive).map(\.id))
    }

    /// 全部继续：暂停的与失败的都重新排队
    public func resumeAll() {
        resume(items.filter { $0.status == .paused || $0.status == .failed }.map(\.id))
    }

    public func clearFinished() {
        items.removeAll { $0.status == .completed }
        changed(force: true)
    }

    public nonisolated func fileURL(for item: DownloadItem) -> URL? {
        guard item.outputPath != nil else { return nil }
        return DownloadDestination.existing(item, in: downloadsDirectory)
    }

    // MARK: 调度

    public func configure(_ id: UUID, connections: Int?, segments: Int?, priority: Int,
                          name: String? = nil, folder: String? = nil, stopOnConflict: Bool? = nil,
                          wifiOnly: Bool? = nil) throws {
        guard !stateLocked, let i = index(id), items[i].status != .completed else {
            throw CloudnError("任务已结束或暂不可修改")
        }
        if case .file = items[i].request.kind {
            if let name, name.isEmpty || name.utf8.count > 240 || FileNames.sanitize(name) != name {
                throw CloudnError("请输入有效的文件名，保留所需扩展名，不能含路径或隐藏前缀。")
            }
            if let folder, !DownloadDestination.validFolder(folder) {
                throw CloudnError("请输入有效的相对子目录。可用 / 分隔层级，不能包含隐藏目录或上级目录。")
            }
            if let wifiOnly, wifiOnly != (items[i].request.wifiOnly == true) {
                guard [.paused, .failed, .queued].contains(items[i].status), !handingOff.contains(id) else {
                    throw CloudnError("请先暂停任务，再更改网络条件。")
                }
                items[i].request.wifiOnly = wifiOnly
            }
            if let name { items[i].request.fileName = name }
            if let folder { items[i].request.folder = folder }
            if let stopOnConflict { items[i].request.stopOnConflict = stopOnConflict }
        }
        items[i].request.preferredConnections = connections.map { min(16, max(1, $0)) }
        items[i].request.preferredSegments = segments.map { min(64, max(1, $0)) }
        items[i].request.queuePriority = min(1, max(-1, priority))
        changed(force: true)
        schedule()
    }

    static func pending(_ items: [DownloadItem]) -> [DownloadItem] {
        items.reversed().filter { $0.status == .queued }.sorted {
            ($0.request.queuePriority ?? 0) > ($1.request.queuePriority ?? 0)
        }
    }

    private func schedule() {
        guard !stateLocked else { return }
        if backgroundMode {
            // 在后台：不开前台下载（很快会被挂起），排队的单文件任务交给系统后台会话
            handOffQueued()
            ensureTicker()
            return
        }
        guard !suspended else { return }
        let limit = max(1, settings().maxConcurrentTasks)
        var running = items.filter { $0.status == .running || $0.status == .merging }.count
        // 同优先级先进先出，已运行的任务不抢占。
        for item in Self.pending(items) where !handingOff.contains(item.id) {
            guard wifiAvailable || item.request.wifiOnly != true else { continue }
            guard running < limit else { break }
            start(item.id)
            running += 1
        }
        ensureTicker()
    }

    private func start(_ id: UUID) {
        guard let i = index(id) else { return }
        Log.info("开始下载（\(items[i].request.source)）")
        items[i].status = .running
        let item = items[i]
        // 每一轮用新的进度盒：上一轮被取消的连接可能还有回调在途，不能和这一轮记到同一个盒子里
        let box = TransferProgress(chunks: item.chunks, total: item.totalBytes)
        progress[id] = box
        lastBytes[id] = (box.received, Date())
        // 「运行中」重启后一律恢复成暂停，不必为它单独落盘
        changed()
        let config = settings()
        let run = UUID()
        runIds[id] = run
        let previous = lastRunner[id]
        let runner = Task { [weak self] in
            // 上一轮（已被暂停 / 换链取消）可能还在收尾（如转封装、拼接）：等它彻底退出再开始，免得两轮写同一批文件
            await previous?.value
            guard let self, !Task.isCancelled else { return }
            do {
                let output = try await self.perform(item, box: box, config: config, run: run)
                if Task.isCancelled { return }
                await self.finish(id, output: output, run: run)
            } catch is CancellationError {
                // 暂停/删除：状态已由调用方设置
            } catch {
                if Task.isCancelled { return }
                await self.fail(id, error, run: run)
            }
        }
        runners[id] = runner
        lastRunner[id] = runner
    }

    /// 开始前估算还要占用的存储空间（未知返回 0，不检查）：
    /// 普通文件为剩余字节；m3u8 拼接后还要转封装、分轨还要合并，按两倍估
    /// 预估大小来自解析结果（码率 × 时长等），可能离谱地大：× 2 溢出时按最大值算（反正空间肯定不够）
    private static func doubled(_ size: Int64) -> Int64 { size > Int64.max / 2 ? Int64.max : size * 2 }

    static func estimatedSpace(kind: DownloadKind, expected: Int64, total: Int64, received: Int64, phase: Int = 0) -> Int64 {
        let size = total > 0 ? total : expected
        guard size > 0 else { return 0 }
        switch kind {
        case .file, .torrent:
            return max(0, size - received)
        case .hls:
            return expected > 0 ? max(0, doubled(expected) - received) : 0
        case .dash:
            return phase == 0 && expected > 0 ? max(0, doubled(expected) - received) : 0
        }
    }

    private nonisolated func perform(_ item: DownloadItem, box: TransferProgress, config: DownloadSettings, run: UUID) async throws -> URL {
        let dir = workDir(item.id)
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let request = item.request
        // 大小已知时先看空间够不够，不够直接失败（不必下到一半才写满）
        try DiskSpace.ensure(needed: Self.estimatedSpace(kind: request.kind, expected: request.expectedSize, total: item.totalBytes,
                                                         received: item.receivedBytes, phase: item.phase), at: dir)
        limiter.setLimit(config.speedLimit)
        let policy = config.transferPolicy(for: request)
        let connections = policy.connections
        switch request.kind {
        case .file:
            let target = dir.appendingPathComponent("data")
            if let approved = request.restrictedURLs {
                guard approved == [request.url] + (request.mirrors ?? []).map(\.url), request.headers.isEmpty,
                      (request.mirrors ?? []).allSatisfy({ $0.headers.isEmpty }), !approved.isEmpty else {
                    throw TransferError("下载地址已偏离授权，需重新导入", permanent: true)
                }
                var failure: Error = TransferError("没有可用的下载来源")
                for (index, address) in approved.enumerated() {
                    try Task.checkCancellation()
                    if index > 0 { box.reset(chunks: [], total: request.expectedSize) }
                    do {
                        let transfer = RangeTransfer(url: address, headers: [:], destination: target, progress: box,
                            connections: connections, retryCount: config.retryCount, streamer: streamer,
                            initialSegments: policy.segments, automatic: policy.automatic, allowRedirect: false,
                            wifiOnly: request.wifiOnly == true)
                        try await transfer.run()
                        if request.expectedSize >= 0, Self.size(of: target) != request.expectedSize {
                            box.reset(chunks: [], total: request.expectedSize)
                            throw TransferError("文件长度或 SHA-256 校验失败，未保存", permanent: true)
                        }
                        if let digest = request.expectedSHA256 {
                            guard Self.size(of: target) == request.expectedSize,
                                  try Metalink.sha256(of: target) == digest else {
                                box.reset(chunks: [], total: request.expectedSize)
                                throw TransferError("文件长度或 SHA-256 校验失败，未保存", permanent: true)
                            }
                        }
                        try Task.checkCancellation()
                        return target
                    } catch {
                        try Task.checkCancellation()
                        if DiskSpace.isOutOfSpace(error) { throw error }
                        failure = error
                    }
                }
                throw failure
            }
            var transfer = RangeTransfer(url: request.url, headers: request.headers, destination: target, progress: box,
                                         connections: connections, retryCount: config.retryCount, streamer: streamer,
                                         mirrors: request.mirrors ?? [])
            // 续传已有分片前核对一次大小（换过直链时新链接可能已不是同一个文件）
            transfer.initialSegments = policy.segments
            transfer.automatic = policy.automatic
            transfer.wifiOnly = request.wifiOnly == true
            transfer.trace = (item.id, TransferEvidence.Source(request))
            try await transfer.run()
            // 分享列表给了大小、收到的却远小于它：多半是服务器回应异常（如只回了 1 字节），别当成下载完成
            if let message = Self.sizeMismatch(expected: request.expectedSize, actual: Self.size(of: target) ?? 0) {
                throw TransferError(message)
            }
            return target
        case .hls:
            let result = try await HLSTransfer(url: request.url, headers: request.headers, workDir: dir.appendingPathComponent("hls"),
                                               progress: box, connections: connections, retryCount: config.retryCount,
                                               client: client, limiter: limiter).run()
            // 每一轮用自己的输出文件：暂停后旧一轮即使还没停下，也不会和新一轮写同一个文件
            let output = dir.appendingPathComponent("merged-\(run.uuidString.prefix(8)).mp4")
            // TS：相册 / 文件 App 多数播不了，转封装成 MP4（独立音轨也是 TS 时一并合入）；转封装失败退回原 .ts
            if result.video.pathExtension == "ts" {
                let video = result.video
                let tsAudio: URL? = result.audio?.pathExtension == "ts" ? result.audio : nil
                if result.audio != nil && tsAudio == nil { throw TransferError("封装失败，音轨格式不同，已保留工作文件") }
                let tsSize = (Self.size(of: video) ?? 0) + (tsAudio.flatMap { Self.size(of: $0) } ?? 0)
                if let message = DiskSpace.shortage(needed: tsSize, available: DiskSpace.available(at: dir)) {
                    if tsAudio != nil { throw TransferError("合并空间不足，腾出空间后重试") }
                    Log.error("空间不够转封装 MP4，保留原 TS：\(message)")
                    return video
                }
                await markMerging(item.id, run: run)
                do {
                    try await Self.remuxCancellable(video: video, audio: tsAudio, to: output)
                    // 转好了就删掉 TS，不和 MP4 同时占着空间
                    try? fm.removeItem(at: video)
                    if let tsAudio { try? fm.removeItem(at: tsAudio) }
                    return output
                } catch {
                    try? fm.removeItem(at: output)
                    // 暂停 / 删除：不能退回 TS 当成完成
                    if error is CancellationError || Task.isCancelled { throw CancellationError() }
                    if tsAudio != nil { throw TransferError("合并失败，已保留音视频，请重试") }
                    Log.error("TS 转 MP4 失败，保留原 TS：\(error.localizedDescription)")
                    return video
                }
            }
            // 独立音轨：两边都是 fMP4 时用 AVFoundation 无损合并
            guard let audio = result.audio else { return result.video }
            guard result.video.pathExtension == "mp4", audio.pathExtension == "mp4",
                  let merger = await currentMerger() else { throw TransferError("无法合并独立音轨，已保留工作文件") }
            await markMerging(item.id, run: run)
            try await merger(result.video, audio, output)
            try Task.checkCancellation()
            return output
        case .dash(let audioURL):
            let video = dir.appendingPathComponent("video.m4s")
            let audio = dir.appendingPathComponent("audio.m4s")
            // Older builds moved the two checkpoints before export. Also
            // recover if iOS purged a work file after we persisted its phase.
            var phase = item.phase
            if phase > 0 && (Self.size(of: video) ?? 0) <= 0 { phase = 0 }
            if phase == 2 && (Self.size(of: audio) ?? 0) <= 0 { phase = 1 }
            if phase != item.phase { try await advancePhase(item.id, run: run, to: phase, box: box) }
            if phase == 0 {
                try await RangeTransfer(url: request.url, headers: request.headers, destination: video, progress: box,
                                        connections: connections, retryCount: config.retryCount, streamer: streamer,
                                        trace: (item.id, TransferEvidence.Source(request))).run()
                try await validateTrack(video, id: item.id, run: run, phase: 0, box: box)
                TransferEvidence.shared.record(.video, item: item, bytes: Self.size(of: video))
                try await advancePhase(item.id, run: run, to: 1, box: box)
            }
            if phase <= 1 {
                try await RangeTransfer(url: audioURL, headers: request.headers, destination: audio, progress: box,
                                        connections: connections, retryCount: config.retryCount, streamer: streamer,
                                        trace: (item.id, TransferEvidence.Source(request))).run()
                try await validateTrack(audio, id: item.id, run: run, phase: 1, box: box)
                TransferEvidence.shared.record(.audio, item: item, bytes: Self.size(of: audio))
                try await advancePhase(item.id, run: run, to: 2, box: box)
            } else {
                await markMerging(item.id, run: run)
            }
            try Task.checkCancellation()
            guard let merger = await currentMerger() else { throw TransferError("当前平台不支持音视频合并") }
            // 每一轮用自己的输出文件（暂停后旧一轮的合并可能还没停下）
            let output = dir.appendingPathComponent("merged-\(run.uuidString.prefix(8)).mp4")
            do {
                try await merger(video, audio, output)
                try Task.checkCancellation()
                TransferEvidence.shared.record(.muxed, item: item, bytes: Self.size(of: output))
            } catch {
                if !Task.isCancelled { TransferEvidence.shared.record(.mediaError, item: item) }
                try? fm.removeItem(at: output)
                throw error
            }
            return output
        case .torrent(let files):
            guard let magnet = MagnetLink.parse(request.url) else { throw TransferError("磁力链接无效") }
            return try await TorrentTransfer(magnet: magnet, selection: files, workDir: dir, cacheDir: torrentCacheDirectory, progress: box,
                                             network: torrentNetwork, client: client, limiter: limiter,
                                             extraTrackers: config.useExtraTrackers ? TorrentDefaults.publicTrackers : []).run()
        }
    }

    private func currentMerger() -> TrackMerger? { merger }

    /// 转封装放到后台线程；任务被取消（暂停 / 删除）时转封装在下一批数据处停下
    static func remuxCancellable(video: URL, audio: URL?, to output: URL) async throws {
        let task = Task.detached(priority: .utility) {
            try TSRemuxer.remux(video: video, audio: audio, to: output, shouldCancel: { Task.isCancelled })
        }
        try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    /// 下载完了、正在转换（转封装 / 合并）：界面显示「处理中」
    private func markMerging(_ id: UUID, run: UUID) {
        guard runIds[id] == run, let i = index(id), items[i].status == .running else { return }
        syncProgress(i)
        items[i].status = .merging
        items[i].speed = 0
        changed(force: true)
    }
    private func validateTrack(_ file: URL, id: UUID, run: UUID, phase: Int, box: TransferProgress) throws {
        try Task.checkCancellation()
        guard runIds[id] == run else { throw CancellationError() }
        guard (Self.size(of: file) ?? 0) > 0, try !Self.isUnexpectedPage(file, name: file.lastPathComponent) else {
            try? FileManager.default.removeItem(at: file)
            try advancePhase(id, run: run, to: phase, box: box)
            throw TransferError("分轨为空或返回登录页，请刷新链接后继续", permanent: true)
        }
    }

    private func advancePhase(_ id: UUID, run: UUID, to phase: Int, box: TransferProgress) throws {
        try Task.checkCancellation()
        guard runIds[id] == run, let i = index(id) else { throw CancellationError() }
        items[i].phase = phase
        if phase == 2 { items[i].status = .merging }
        box.reset(chunks: [], total: -1)
        items[i].chunks = []
        items[i].receivedBytes = 0
        items[i].totalBytes = -1
        changed(force: true)
    }

    /// The server may return 200 application/octet-stream even for a login page.
    /// Inspect the assembled bytes on both foreground and background paths.
    static func isUnexpectedPage(_ url: URL, name: String) throws -> Bool {
        if ["htm","html","xhtml","shtml"].contains((name as NSString).pathExtension.lowercased()) { return false }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let data = try file.read(upToCount: 4096) ?? Data()
        let text = String(decoding: data, as: UTF8.self)
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{FEFF}"))).lowercased()
        return text.range(of: #"^(?:<!--[\s\S]*?-->\s*)*(?:<!doctype\s+html\b|<(?:html|head|body|form|title|script)(?:\s|>))"#,
                          options: .regularExpression) != nil
    }

    private func finish(_ id: UUID, output: URL, run: UUID? = nil) async {
        // 这一轮已被暂停 / 换链 / 重新开始取代：结果作废
        if let run, runIds[id] != run { return }
        guard let i = index(id) else { return }
        let request = items[i].request
        var name = FileNames.sanitize(request.fileName)
        if name.isEmpty { name = "download" }
        if case .hls = request.kind, output.pathExtension == "ts" {
            name = (name as NSString).deletingPathExtension + ".ts"
        }
        if case .torrent = request.kind {
            // 种子的产物名由元数据决定（单文件 = 文件名，多文件 = 目录名）
            name = FileNames.sanitize(output.lastPathComponent)
            if name.isEmpty { name = "download" }
        }
        let folder = FileNames.sanitizeRelativePath(request.folder) ?? ""
        let fm = FileManager.default
        do {
            if case .file = request.kind, try Self.isUnexpectedPage(output, name: name) {
                TransferEvidence.shared.record(.badPage, item: items[i])
                // Do not resume the completed HTML chunks on retry.
                try? fm.removeItem(at: output)
                items[i].chunks = []
                items[i].receivedBytes = 0
                items[i].totalBytes = request.expectedSize
                progress[id] = nil
                throw TransferError("收到 HTML 登录页或错误页，未保存。请重新登录或刷新链接", permanent: true)
            }
            // The share listing has an exact byte count, unlike estimated
            // video sizes. A short 200 or login JSON is not a complete 115 file.
            if case .file = request.kind, let origin = request.origin, origin.platform == .pan115,
               origin.size > 0, Self.size(of: output) != origin.size {
                TransferEvidence.shared.record(.sizeMismatch, item: items[i], bytes: Self.size(of: output))
                try? fm.removeItem(at: output)
                items[i].chunks = []
                items[i].receivedBytes = 0
                progress[id] = nil
                throw TransferError("115 成品与分享列表大小不符，请重新取址", permanent: true)
            }
            let dir = try DownloadDestination.directory(in: downloadsDirectory, folder: folder)
            let target = try DownloadDestination.target(in: dir, name: name, stopOnConflict: request.stopOnConflict == true)
            try fm.moveItem(at: output, to: target)
            try? fm.removeItem(at: workDir(id))
            syncProgress(i)
            leaveBackground(i)
            items[i].status = .completed
            Log.info("下载完成：\(request.fileName)")
            items[i].finishedAt = Date()
            items[i].speed = 0
            let size = Self.size(of: target) ?? items[i].receivedBytes
            items[i].totalBytes = size
            items[i].receivedBytes = size
            items[i].chunks = []
            // 目录（多文件种子）以 / 结尾，界面据此按文件夹处理
            let isDir = (try? target.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            let leaf = target.lastPathComponent + (isDir ? "/" : "")
            items[i].outputPath = folder.isEmpty ? leaf : folder + "/" + leaf
            items[i].outputIdentity = OutputIdentity(target)
            TransferEvidence.shared.record(.saved, item: items[i], bytes: size)
            runners[id] = nil
            runIds[id] = nil
            lastRunner[id] = nil
            progress[id] = nil
            handOffBlocked.remove(id)
            changed(force: true)
            let done = items[i]
            schedule()
            // 完成后的收尾（清理临时转存、通知、存相册、移到外部文件夹）不阻塞引擎，也不拖住系统后台会话的回调
            if let onFinished {
                Task { await onFinished(done) }
            } else {
                pendingFinished.append(done)
            }
        } catch {
            fail(id, error)
        }
    }

    private func fail(_ id: UUID, _ error: Error, run: UUID? = nil) {
        if let run, runIds[id] != run { return }
        guard let i = index(id) else { return }
        syncProgress(i)
        leaveBackground(i)
        items[i].status = .failed
        items[i].speed = 0
        items[i].errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        TransferEvidence.shared.record(.failed, item: items[i], bytes: items[i].receivedBytes, status: (error as? TransferError)?.status)
        Log.error("下载失败：\(items[i].request.fileName)：\(items[i].errorMessage ?? "")")
        runners[id] = nil
        runIds[id] = nil
        changed(force: true)
        if let onFailed {
            let item = items[i]
            Task { await onFailed(item) }
        }
        schedule()
    }

    /// 文件大小；目录（多文件种子）为其中所有文件之和
    static func size(of url: URL) -> Int64? {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return nil }
        guard isDir.boolValue else { return (try? fm.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value }
        var total: Int64 = 0
        let walker = fm.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey])
        while let f = walker?.nextObject() as? URL {
            total += Int64((try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }

    static func uniqueURL(in dir: URL, name: String) -> URL {
        let fm = FileManager.default
        var candidate = dir.appendingPathComponent(name)
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var n = 1
        while fm.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent(ext.isEmpty ? "\(base) (\(n))" : "\(base) (\(n)).\(ext)")
            n += 1
        }
        return candidate
    }

    // MARK: 后台下载（系统后台会话）

    /// 交给后台会话前把没下完的分片切成不超过 maxPiece 的小段：原分片缩短为第一段，其余段追加在末尾（已有分片的序号不变）。
    /// 每段对应一个后台任务，下完一段就写回一段；某段失败或被取消只丢这一段
    static func splitForHandOff(_ chunks: [DownloadChunk], maxPiece: Int64) -> [DownloadChunk] {
        guard maxPiece > 0 else { return chunks }
        var result = chunks
        for i in chunks.indices {
            let c = chunks[i]
            guard c.end >= 0, !c.isDone else { continue }
            let cur = c.start + c.received
            guard c.end - cur + 1 > maxPiece else { continue }
            result[i].end = cur + maxPiece - 1
            var start = cur + maxPiece
            while start <= c.end {
                let end = min(c.end, start + maxPiece - 1)
                result.append(DownloadChunk(start: start, end: end, received: 0))
                start = end + 1
            }
        }
        return result
    }

    /// 每个没下完的分片一个后台任务
    static func backgroundJobs(itemId: UUID, chunks: [DownloadChunk], url: String, headers: [String: String], generation: UUID? = nil) -> [BackgroundChunkJob] {
        chunks.indices.filter { !chunks[$0].isDone }.map { index in
            let chunk = chunks[index]
            // 长度未知的流只能整文件重下
            let offset = chunk.end < 0 ? 0 : chunk.start + chunk.received
            return BackgroundChunkJob(itemId: itemId, chunkIndex: index, url: url, headers: headers, offset: offset, end: chunk.end, generation: generation)
        }
    }

    /// 测试用：调小交给后台时每段的大小
    func setHandOffPieceSize(_ size: Int64) { handOffPieceSize = size }

    /// 第 i 个任务改由后台会话下载：分片切小、标记为后台下载，返回要提交的任务
    private func moveToBackground(_ i: Int) -> [BackgroundChunkJob] {
        let id = items[i].id
        let request = items[i].request
        // 对并发敏感的平台（百度、115 默认最多 2 条连接，或用户按来源限成 ≤ 2 条）不再切小：后台会话没法限制单个任务的并发数
        let config = settings()
        let cap = config.connectionsBySource[request.source] ?? DownloadSettings.defaultCaps[request.source] ?? Int.max
        let maxPiece = cap <= 2 ? Int64.max : handOffPieceSize
        let chunks = Self.splitForHandOff(items[i].chunks, maxPiece: maxPiece)
        items[i].chunks = chunks
        progress[id] = TransferProgress(chunks: chunks, total: items[i].totalBytes)
        items[i].backgrounded = true
        items[i].backgroundGeneration = UUID()
        items[i].speed = 0
        let jobs = outstandingJobs(items[i])
        TransferEvidence.shared.record(.systemTransfer, item: items[i], bytes: items[i].receivedBytes, count: jobs.count)
        return jobs
    }

    private func outstandingJobs(_ item: DownloadItem) -> [BackgroundChunkJob] {
        let request = item.request
        let chunks = item.chunks
        var headers = request.headers
        headers["Accept-Encoding"] = "identity"
        headers["If-Range"] = chunks.first?.validator
        return Self.backgroundJobs(itemId: item.id, chunks: chunks, url: request.url, headers: headers,
                                   generation: item.backgroundGeneration)
    }

    /// 应用退到后台：把运行中的单文件任务里没下完的分片交给系统后台会话，前台连接随即取消。
    /// m3u8 / 分轨任务不交出；还在探测阶段（没有分片计划）的任务留在前台。
    public func handOffToBackground() -> [BackgroundChunkJob] {
        var jobs: [BackgroundChunkJob] = []
        for i in items.indices where items[i].status == .running && !items[i].backgrounded {
            guard items[i].request.permitsSystemBackground else { continue }
            let id = items[i].id
            syncProgress(i)
            guard items[i].chunks.contains(where: { !$0.isDone }) else { continue }
            runners[id]?.cancel()
            runners[id] = nil
            runIds[id] = nil
            jobs += moveToBackground(i)
        }
        if !jobs.isEmpty {
            Log.info("交给后台会话：\(Set(jobs.map(\.itemId)).count) 个任务、\(jobs.count) 段")
            changed(force: true)
        }
        return jobs
    }

    /// 设置提交后台任务的方式（应用把它接到系统后台会话）
    public func setBackgroundSubmitter(_ submit: @escaping @Sendable ([BackgroundChunkJob]) -> Void) {
        backgroundSubmitter = submit
        if backgroundMode { schedule() }
    }

    /// 应用进入后台：运行中的单文件任务交给后台会话（返回要提交的任务）；之后不再开前台下载，
    /// 排队的单文件任务探测大小后经 setBackgroundSubmitter 设置的回调陆续交给后台会话
    public func enterBackground() -> [BackgroundChunkJob] {
        backgroundMode = true
        let jobs = handOffToBackground()
        schedule()
        return jobs
    }

    /// 回到前台：交给后台会话的任务收回前台（已写回的分片保留），多连接、限速重新生效。
    /// 返回收回的任务，调用方据此撤掉它们在后台会话里的任务
    @discardableResult
    public func enterForeground() -> [UUID] {
        guard backgroundMode else { return [] }
        backgroundMode = false
        handOffBlocked = []
        var reclaimed: [UUID] = []
        for i in items.indices where items[i].backgrounded && items[i].status == .running {
            leaveBackground(i)
            TransferEvidence.shared.record(.returned, item: items[i], bytes: items[i].receivedBytes)
            items[i].status = .queued
            reclaimed.append(items[i].id)
        }
        if !reclaimed.isEmpty {
            Log.info("回到前台：\(reclaimed.count) 个后台下载收回前台继续")
            changed(force: true)
        }
        schedule()
        return reclaimed
    }

    /// 在后台时把排队的单文件任务交给后台会话：先探测大小、规划分片（同时最多探测 4 个），再按段提交
    private func handOffQueued() {
        guard backgroundMode, let submit = backgroundSubmitter else { return }
        let candidates = Self.pending(items).filter { item in
            guard item.status == .queued, item.request.permitsSystemBackground else { return false }
            return !handingOff.contains(item.id) && !handOffBlocked.contains(item.id)
        }
        guard !candidates.isEmpty else { return }
        for item in candidates { handingOff.insert(item.id) }
        let config = settings()
        Task { [weak self] in
            await withTaskGroup(of: Void.self) { group in
                var iterator = candidates.makeIterator()
                func addNext() {
                    guard let item = iterator.next() else { return }
                    group.addTask {
                        guard let self else { return }
                        do {
                            let plan = try await self.preparePlan(item, config: config)
                            let jobs = await self.adoptBackgroundPlan(item.id, request: item.request, chunks: plan.chunks, total: plan.total)
                            if !jobs.isEmpty { submit(jobs) }
                        } catch {
                            await self.handOffFailed(item.id, error)
                        }
                    }
                }
                for _ in 0..<4 { addNext() }
                while await group.next() != nil { addNext() }
            }
        }
    }

    /// 为交给后台会话准备分片计划：已有计划（之前下过一部分）直接用，否则探测大小、建数据文件
    private nonisolated func preparePlan(_ item: DownloadItem, config: DownloadSettings) async throws -> (chunks: [DownloadChunk], total: Int64) {
        let dir = workDir(item.id)
        let target = dir.appendingPathComponent("data")
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if item.chunks.first?.validator != nil, fm.fileExists(atPath: target.path),
           (try? target.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) == item.totalBytes {
            return (item.chunks, item.totalBytes)
        }
        try DiskSpace.ensure(needed: Self.estimatedSpace(kind: item.request.kind, expected: item.request.expectedSize,
                                                         total: item.totalBytes, received: item.receivedBytes), at: dir)
        let box = TransferProgress(chunks: [], total: item.totalBytes)
        let policy = config.transferPolicy(for: item.request)
        let transfer = RangeTransfer(url: item.request.url, headers: item.request.headers, destination: target, progress: box,
                                     connections: policy.connections, retryCount: config.retryCount,
                                     streamer: streamer, initialSegments: policy.segments, automatic: policy.automatic)
        try await transfer.plan()
        if let message = Self.sizeMismatch(expected: item.request.expectedSize, actual: box.total), box.total > 0 {
            throw TransferError(message)
        }
        return (box.chunks, box.total)
    }

    /// 探测完成：任务仍在排队且应用仍在后台时改由后台会话下载，返回要提交的任务；已回到前台则只记下分片计划、交给前台
    private func adoptBackgroundPlan(_ id: UUID, request: DownloadRequest, chunks: [DownloadChunk], total: Int64) -> [BackgroundChunkJob] {
        handingOff.remove(id)
        guard let i = index(id), items[i].status == .queued else { return [] }
        guard items[i].request == request, request.permitsSystemBackground else {
            schedule()
            return []
        }
        items[i].chunks = chunks
        if total >= 0 { items[i].totalBytes = total }
        items[i].receivedBytes = chunks.reduce(0) { $0 + $1.received }
        progress[id] = nil
        guard backgroundMode, chunks.contains(where: { !$0.isDone }) else {
            changed(force: true)
            schedule()
            return []
        }
        items[i].status = .running
        let jobs = moveToBackground(i)
        lastBytes[id] = (items[i].receivedBytes, Date())
        Log.info("排队任务交给后台会话：\(items[i].request.fileName)，\(jobs.count) 段")
        changed(force: true)
        ensureTicker()
        return jobs
    }

    /// 探测失败：这次后台期间不再尝试，回到前台由前台引擎处理（重试、重新取链）
    private func handOffFailed(_ id: UUID, _ error: Error) {
        handingOff.remove(id)
        handOffBlocked.insert(id)
        Log.info("排队任务没能交给后台会话，回到前台再下载：\(error.localizedDescription)")
        if !backgroundMode { schedule() }
    }

    /// 系统后台会话下完一段：按偏移写回数据文件，全部分段完成后收尾。
    /// end 为这一段的终点（旧版本调用方不传）：用来认出旧一轮交出的、已对不上当前计划的任务。
    /// 返回 false 表示这份数据不可用（状态码不对、长度不足），调用方应按失败处理。
    @discardableResult
    public func applyBackgroundChunk(itemId: UUID, chunkIndex: Int, offset: Int64, end: Int64? = nil, status: Int, file: URL, etag: String? = nil, contentRange: String? = nil, taskDescription: String? = nil) async -> Bool {
        defer { try? FileManager.default.removeItem(at: file) }
        // 任务已被删除 / 退回前台（前台连接可能正在写同一段）：这份数据作废，但不算失败。
        // 暂停的任务没有连接在写，暂停前已下完、刚送到的段照样写回，继续时不用重下
        guard let i = index(itemId), chunkIndex >= 0, chunkIndex < items[i].chunks.count else { return true }
        if let taskDescription {
            guard let job = BackgroundChunkJob.parse(taskDescription: taskDescription),
                  job.itemId == itemId, job.chunkIndex == chunkIndex, job.offset == offset, job.end == end,
                  job.generation == items[i].backgroundGeneration else { return true }
        }
        let inBackground = items[i].backgrounded && items[i].status == .running
        let pausedIdle = items[i].status == .paused && runners[itemId] == nil
        guard inBackground || pausedIdle else { return true }
        var chunk = items[i].chunks[chunkIndex]
        if chunk.isDone { return true }
        // 旧一轮交出的任务（中间退回过前台、计划变了）：接不上已落盘的位置或覆盖不到分片终点的，作废但不算失败
        if chunk.end >= 0 {
            if offset > chunk.start + chunk.received { return true }
            if let end, end >= 0, end < chunk.end { return true }
        } else if offset != 0 || (end ?? -1) >= 0 {
            // 长度未知的流只能整文件下载：不是从 0 开始的整文件结果对不上
            return true
        }
        let fm = FileManager.default
        let dest = workDir(itemId).appendingPathComponent("data")
        let size = (try? fm.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.int64Value ?? 0
        do {
            try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            if chunk.end < 0 {
                guard status == 200, items[i].totalBytes < 0 || items[i].totalBytes == size,
                      Self.sizeMismatch(expected: items[i].request.expectedSize, actual: size) == nil else { return false }
                try? fm.removeItem(at: dest)
                try fm.moveItem(at: file, to: dest)
                chunk = DownloadChunk(start: 0, end: size - 1, received: size)
                items[i].totalBytes = size
            } else {
                guard status == 206, let tag = items[i].chunks.first?.validator, tag == etag,
                      RangeTransfer.validRange(contentRange, start: offset, end: chunk.end, total: items[i].totalBytes),
                      Self.size(of: dest) == items[i].totalBytes else { return false }
                let expected = chunk.end - offset + 1
                guard expected > 0, size == expected else { return false }
                try Self.copy(file, into: dest, at: offset, length: expected)
                chunk.received = chunk.end - chunk.start + 1
            }
        } catch {
            return false
        }
        TransferEvidence.shared.record(status == 206 ? .range : .whole, item: items[i], bytes: size, offset: offset, status: status)
        items[i].chunks[chunkIndex] = chunk
        backgroundBytes[itemId]?[chunkIndex] = nil
        progress[itemId] = TransferProgress(chunks: items[i].chunks, total: items[i].totalBytes)
        syncProgress(i)
        if inBackground && (items[i].chunks.allSatisfy(\.isDone) || items[i].totalBytes == 0) {
            await finish(itemId, output: dest)
        } else {
            changed(force: true)
        }
        return true
    }

    /// 后台会话的下载进度（只用于显示；数据写回前不改分片计划，失败时前台才能从正确位置续传）
    public func backgroundProgress(itemId: UUID, chunkIndex: Int, offset: Int64, written: Int64, taskDescription: String? = nil) {
        guard let i = index(itemId), items[i].backgrounded, chunkIndex >= 0, chunkIndex < items[i].chunks.count else { return }
        if let taskDescription, !isCurrentBackgroundTask(taskDescription) { return }
        let chunk = items[i].chunks[chunkIndex]
        // 偏移之前已落盘的部分已计入 chunk.received，这里只记新增
        let alreadyOnDisk = chunk.end < 0 ? 0 : offset - chunk.start - chunk.received
        backgroundBytes[itemId, default: [:]][chunkIndex] = max(0, written + alreadyOnDisk)
        syncProgress(i)
        // 推送限流（分段写回 / 失败时 applyBackgroundChunk、backgroundChunkFailed 会立即推送，计时器也会定时刷新）
        let now = Date()
        guard now.timeIntervalSince(lastBackgroundPush) >= Self.backgroundPushInterval else {
            ensureTicker()
            return
        }
        lastBackgroundPush = now
        changed()
    }

    static let backgroundPushInterval: TimeInterval = 0.5

    /// 后台分片失败：任务退回前台引擎，从已写回数据文件的位置续传（已写回的段保留）。
    /// 应用还在后台时先排队，回到前台再开始（不再交给后台会话，免得反复失败）
    public func backgroundChunkFailed(itemId: UUID) {
        guard let i = index(itemId), items[i].backgrounded else { return }
        Log.error("后台分片失败，退回前台：\(items[i].request.fileName)")
        returnFromBackground(i, block: true)
    }

    public func isCurrentBackgroundTask(_ description: String) -> Bool {
        guard let job = BackgroundChunkJob.parse(taskDescription: description),
              let i = index(job.itemId), items[i].backgrounded,
              items[i].backgroundGeneration == job.generation,
              job.chunkIndex < items[i].chunks.count else { return false }
        let chunk = items[i].chunks[job.chunkIndex]
        return !chunk.isDone && chunk.end == job.end &&
            job.offset == (chunk.end < 0 ? 0 : chunk.start + chunk.received)
    }

    /// At relaunch one surviving task does not imply every range was submitted.
    /// Keep those still running and recreate only missing ranges of the same plan.
    public func reconcileSystemTransfers(_ descriptions: Set<String>) -> [BackgroundChunkJob] {
        guard !stateLocked else { return [] }
        var active = Set<UUID>()
        var missing: [BackgroundChunkJob] = []
        for item in items where item.backgrounded {
            let jobs = outstandingJobs(item)
            guard jobs.contains(where: { descriptions.contains($0.taskDescription) }) else { continue }
            active.insert(item.id)
            missing += jobs.filter { !descriptions.contains($0.taskDescription) }
        }
        reconcileBackground(activeItemIds: active)
        return missing
    }

    public func systemTaskFailed(_ description: String) -> Bool {
        guard isCurrentBackgroundTask(description), let job = BackgroundChunkJob.parse(taskDescription: description) else { return false }
        backgroundChunkFailed(itemId: job.itemId)
        return true
    }

    /// 启动时核对：标记为后台下载、但系统会话里已没有对应任务的（例如被用户强制退出），退回前台
    public func reconcileBackground(activeItemIds: Set<UUID>) {
        for item in items where item.backgrounded && !activeItemIds.contains(item.id) {
            guard let i = index(item.id) else { continue }
            Log.info("后台会话里已没有该任务，退回前台：\(item.request.fileName)")
            returnFromBackground(i, block: false)
        }
    }

    private func returnFromBackground(_ i: Int, block: Bool) {
        leaveBackground(i)
        items[i].status = .queued
        if block && backgroundMode {
            handOffBlocked.insert(items[i].id)
            TransferEvidence.shared.record(.deferred, item: items[i], bytes: items[i].receivedBytes)
        }
        changed(force: true)
        schedule()
    }

    /// Confirm the published copy and original in the same actor turn before removing the latter.
    public func markExported(_ id: UUID, to location: String, file: URL) throws {
        guard let i = index(id), items[i].status == .completed, items[i].outputPath != nil,
              let identity = OutputIdentity(file) else {
            throw CloudnError("副本已导出，但任务或文件已变化。请在「文件」中核对原件")
        }
        do { try DownloadDestination.removeOriginal(items[i], in: downloadsDirectory) }
        catch { throw CloudnError("已导出副本，无法移除原件。请在「文件」中核对") }
        items[i].outputPath = nil
        items[i].exportedTo = location
        items[i].outputIdentity = identity
        changed(force: true)
    }

    private func handOffReadyTransfers() {
        guard backgroundMode, let submit = backgroundSubmitter else { return }
        let jobs = handOffToBackground()
        if !jobs.isEmpty { submit(jobs) }
    }

    /// 应用即将被挂起：暂停仍在前台下载的任务（m3u8 / 分轨等无法交给后台会话的），返回它们的 id 供回到前台时继续
    public func pauseForegroundForSuspension() -> [UUID] {
        // 先挂起调度，暂停时排队的任务不会顶上来（挂起期间跑不完，下次启动还会变成「暂停」）
        suspended = true
        handOffReadyTransfers()
        let ids = items.filter { ($0.status == .running || $0.status == .merging) && !$0.backgrounded }.map(\.id)
        pause(ids)
        return ids
    }

    /// 当前仍由后台会话负责的任务
    public func backgroundedItemIds() -> Set<UUID> {
        Set(items.filter(\.backgrounded).map(\.id))
    }

    /// 回到前台：恢复调度（被挂起前暂停的任务由调用方另行继续）
    public func endSuspension() {
        guard suspended else { return }
        suspended = false
        schedule()
    }

    /// 结束后台状态：丢弃在途进度，进度盒按已落盘的分片计划重建
    private func leaveBackground(_ i: Int) {
        guard items[i].backgrounded else { return }
        let id = items[i].id
        items[i].backgrounded = false
        items[i].backgroundGeneration = nil
        backgroundBytes[id] = nil
        progress[id] = TransferProgress(chunks: items[i].chunks, total: items[i].totalBytes)
        items[i].receivedBytes = items[i].chunks.reduce(0) { $0 + $1.received }
    }

    /// 把 source 的前 length 字节写入 dest 的 offset 处（1MB 一块，不整体读入内存）
    static func copy(_ source: URL, into dest: URL, at offset: Int64, length: Int64) throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: dest.path) { _ = fm.createFile(atPath: dest.path, contents: nil) }
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let output = try FileHandle(forWritingTo: dest)
        defer { try? output.close() }
        try output.seek(toOffset: UInt64(offset))
        var remaining = length
        while remaining > 0 {
            guard let data = try input.read(upToCount: Int(min(remaining, 1 << 20))), !data.isEmpty else {
                throw TransferError("后台分片数据不完整")
            }
            try output.write(contentsOf: data)
            remaining -= Int64(data.count)
        }
    }

    // MARK: 进度

    private func ensureTicker() {
        guard ticker == nil else { return }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard let self else { return }
                if await !self.tick() { return }
            }
        }
    }

    /// 刷新进度与速度；没有活动任务时停止计时器
    private func tick() -> Bool {
        let now = Date()
        // 限速改动对进行中的任务即时生效
        limiter.setLimit(settings().speedLimit)
        var active = false
        for i in items.indices where items[i].status == .running || items[i].status == .merging {
            active = true
            let id = items[i].id
            syncProgress(i)
            if let (bytes, time) = lastBytes[id] {
                let dt = now.timeIntervalSince(time)
                if dt > 0 {
                    let instant = Double(max(0, items[i].receivedBytes - bytes)) / dt
                    items[i].speed = items[i].speed == 0 ? instant : items[i].speed * 0.6 + instant * 0.4
                }
            }
            lastBytes[id] = (items[i].receivedBytes, now)
        }
        if active {
            // A quick lock can happen while the Range probe has no plan.
            // Recheck after the foreground worker produces its first plan.
            handOffReadyTransfers()
            changed()
            // 「同时下载任务」调大后，排队中的任务不用等别的任务结束才开始
            let running = items.filter { $0.status == .running || $0.status == .merging }.count
            if !suspended, running < max(1, settings().maxConcurrentTasks), items.contains(where: { $0.status == .queued }) {
                schedule()
            }
        } else {
            ticker = nil
        }
        return active
    }

    private func syncProgress(_ i: Int) {
        if items[i].backgrounded {
            // 后台下载中：分片计划以已写回数据文件的为准，进度另加上会话里在途的字节
            let extra = backgroundBytes[items[i].id]?.values.reduce(0, +) ?? 0
            items[i].receivedBytes = items[i].chunks.reduce(0) { $0 + $1.received } + extra
            return
        }
        guard let box = progress[items[i].id] else { return }
        items[i].chunks = box.chunks
        items[i].receivedBytes = box.received
        let total = box.total
        if total >= 0 { items[i].totalBytes = total }
        let peers = box.peers
        items[i].peers = peers.connected
        items[i].knownPeers = peers.known
        if let note = box.note { items[i].note = note }
        if let title = box.title, !title.isEmpty, items[i].request.fileName != title { items[i].request.fileName = title }
        let seg = box.segments
        if seg.total > 0 {
            items[i].segmentsDone = seg.done
            items[i].segmentsTotal = seg.total
        }
    }

    private func changed(force: Bool = false) {
        publish()
        let now = Date()
        if force || now.timeIntervalSince(lastSave) > 2 {
            lastSave = now
            save()
        }
    }

    private func save() {
        guard !stateLocked else { return }
        do {
            let json = try JSONEncoder().encode(items)
            let data = try archive?.seal(json) ?? json
            // 上一版先安全落盘，主文件直至原子替换成功前始终保留。
            if FileManager.default.fileExists(atPath: stateFile.path) {
                try Data(contentsOf: stateFile).write(to: backupFile, options: .atomic)
            }
            try data.write(to: stateFile, options: .atomic)
        } catch { Log.error("任务存档写入失败，请检查可用空间和设备锁定状态") }
    }

    private func index(_ id: UUID) -> Int? { items.firstIndex(where: { $0.id == id }) }
    private nonisolated func workDir(_ id: UUID) -> URL { workDirectory.appendingPathComponent(id.uuidString, isDirectory: true) }
}

// MARK: 导入本地文件

extension DownloadEngine {
    /// 实际大小远小于分享列表里的大小（不到一半）时的错误说明；大小未知或很小的文件不检查
    static func sizeMismatch(expected: Int64, actual: Int64) -> String? {
        guard expected > 64 * 1024, actual < expected / 2 else { return nil }
        return "下载不完整：只收到 \(ByteFormat.string(actual))，应为 \(ByteFormat.string(expected))，请重试"
    }

    /// 把应用里已经生成好的本地文件（如网页嗅探录制的视频流）登记为一条已完成的下载：
    /// 文件移入下载目录（按 request 的文件名 / 文件夹，重名自动编号），走正常的完成回调（通知、存相册等）。
    /// 移动失败时不留下任务记录，错误抛给调用方。
    @discardableResult
    public func importFinishedFile(_ file: URL, request: DownloadRequest) async throws -> DownloadItem {
        var item = DownloadItem(request: request)
        // 不是 queued：调度器不会去下载它
        item.status = .merging
        items.insert(item, at: 0)
        await finish(item.id, output: file)
        guard let i = index(item.id) else { throw CloudnError("保存失败") }
        if items[i].status == .completed { return items[i] }
        let message = items[i].errorMessage ?? "保存失败"
        items.remove(at: i)
        changed(force: true)
        throw CloudnError(message)
    }
}
