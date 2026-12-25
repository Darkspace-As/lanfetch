// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import Foundation

/// User-initiated, local-only verification. No text fields from a request,
/// provider, account or error are ever accepted by the recorder.
public final class TransferEvidence: @unchecked Sendable {
    public static let shared = TransferEvidence()
    public enum Source: String, Codable, Sendable {
        case system = "系统", file = "文件", pan115 = "115", note = "小红书", bili = "哔哩哔哩"
        public init?(_ account: AccountKind) {
            switch account {
            case .pan115: self = .pan115
            case .xiaohongshu: self = .note
            case .bilibili: self = .bili
            default: return nil
            }
        }
        init(_ request: DownloadRequest) {
            if request.origin?.platform == .pan115 { self = .pan115 }
            else if request.source == VideoPlatform.xiaohongshu.displayName { self = .note }
            else if request.source == VideoPlatform.bilibili.displayName { self = .bili }
            else { self = .file }
        }
    }

    public enum Stage: String, Codable, Sendable {
        case launch = "应用启动", foreground = "进入前台", background = "进入后台"
        case protected = "受保护数据即将不可用", available = "受保护数据恢复可用"
        case noAccess = "受保护数据不可用", wake = "系统唤醒下载会话"
        case guest = "未带账号解析", session = "使用已存会话解析"
        case challenge = "要求登录", authorized = "账号校验通过", denied = "账号未通过校验"
        case retry = "登录后重试", listed = "列出资源", address = "取得文件地址"
        case blocked = "平台要求验证", unresolved = "解析失败", refused = "取址失败"
        case queued = "加入队列", paused = "暂停", resumed = "继续", restored = "读回任务"
        case systemTransfer = "交给后台会话", returned = "转回前台", deferred = "等待前台"
        case range = "系统分段写回", whole = "系统整文件写回", rejected = "拒绝系统响应"
        case resumedRange = "已校验断点续传响应", restart = "重新下载，未复用旧数据"
        case video = "视频轨就绪", audio = "音轨就绪", muxed = "合轨输出通过检查"
        case mediaError = "合轨失败", failed = "传输或保存失败", saved = "成品已落盘"
        case sizeMismatch = "成品长度不符", badPage = "响应为错误页面"
    }
    private struct Entry: Codable {
        var second: Int
        var source: Source
        var stage: Stage
        var task: Int?
        var bytes: Int64?
        var offset: Int64?
        var status: Int?
        var count: Int?
        var text: String {
            var parts = ["+\(second)s", source.rawValue]
            if let task { parts.append("#\(task)") }
            parts.append(stage.rawValue)
            if let status { parts.append("HTTP \(status)") }
            if let count { parts.append("数量 \(count)") }
            if let bytes { parts.append("\(bytes) B") }
            if let offset { parts.append("起点 \(offset)") }
            return parts.joined(separator: " · ")
        }
    }
    private struct Session: Codable {
        var start: Date
        var stopped = false
        var lastTask = 0
        var entries = [Entry]()
        func active(_ now: Date) -> Bool {
            !stopped && now >= start && now.timeIntervalSince(start) < 3600
        }
    }

    private let lock = NSLock()
    private var session: Session?
    private var aliases: [UUID: Int] = [:] // Never written to disk or included in a report.
    private var location: URL?
    private var saveFailed = false
    public func configure(at location: URL) {
        lock.lock()
        defer { lock.unlock() }
        self.location = location
        if let data = try? Data(contentsOf: location), let value = try? JSONDecoder().decode(Session.self, from: data) {
            session = value
        }
    }

    public var isRecording: Bool {
        lock.lock()
        defer { lock.unlock() }
        return session?.active(Date()) == true
    }
    public func start() {
        lock.lock()
        defer { lock.unlock() }
        aliases.removeAll()
        session = Session(start: Date())
        save()
    }
    public func stop() {
        lock.lock()
        defer { lock.unlock() }
        session?.stopped = true
        save()
    }
    public func clear() throws {
        lock.lock()
        defer { lock.unlock() }
        session = nil
        aliases.removeAll()
        saveFailed = false
        if let location, FileManager.default.fileExists(atPath: location.path) {
            try FileManager.default.removeItem(at: location)
        }
    }
    public func snapshot() -> (active: Bool, lines: [String], saveFailed: Bool) {
        lock.lock()
        defer { lock.unlock() }
        return (session?.active(Date()) == true, session?.entries.map(\.text) ?? [], saveFailed)
    }

    func record(_ stage: Stage, item: DownloadItem, bytes: Int64? = nil, offset: Int64? = nil,
                status: Int? = nil, count: Int? = nil) {
        record(stage, source: Source(item.request), id: item.id, bytes: bytes, offset: offset, status: status, count: count)
    }

    public func record(_ stage: Stage, source: Source = .system, id: UUID? = nil,
                       bytes: Int64? = nil, offset: Int64? = nil, status: Int? = nil, count: Int? = nil) {
        lock.lock()
        defer { lock.unlock() }
        let now = Date()
        guard let start = session?.start, session?.active(now) == true else { return }
        var task: Int?
        if let id {
            if aliases[id] == nil {
                session?.lastTask += 1
                aliases[id] = session?.lastTask
            }
            task = aliases[id]
        }
        let entry = Entry(second: Int(now.timeIntervalSince(start)), source: source, stage: stage,
                          task: task, bytes: bytes, offset: offset, status: status, count: count)
        if (session?.entries.count ?? 0) >= 240 { session?.entries.removeFirst() }
        session?.entries.append(entry)
        save()
    }

    private func save() {
        guard let session, let location else { return }
        do {
            let data = try JSONEncoder().encode(session)
            #if os(iOS)
            try data.write(to: location, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
            try data.write(to: location, options: .atomic)
            #endif
            saveFailed = false
        } catch { saveFailed = true }
    }
}
