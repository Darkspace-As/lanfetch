// SPDX-License-Identifier: AGPL-3.0-or-later
import Foundation
import Observation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// 每个来源用完整清单地址隔离。固定源随构建更新，用户源只能显式添加、刷新和移除。
@MainActor @Observable public final class RuleCatalog {
    public nonisolated static let official = "https://raw.githubusercontent.com/Darkspace-As/lanfetch/88eee396be351f9898e4aa7c0283517526342901/docs/examples/official.json"
    /// Keep the channel identifier stable for previously pinned installs.
    public nonisolated static let snapshot = "https://raw.githubusercontent.com/Darkspace-As/lanfetch/4543a7a346883dadb4e204c6411e8950104c9da0/docs/examples/official.json"
    nonisolated static let expected = "da6ab59c582b06e8caef72b082d0223ac1a4e5f79ad1e3d3df4df68c59c8129b"
    private nonisolated static let legacy = "2cb9cc09d90076de796aeacb7162d4ecd9fee7e488124801aafff52eaca594af"

    public struct Offer: Decodable, Identifiable, Sendable, Equatable {
        public let id: String
        public let name: String
        public let author: String
        public let version: Int
        public let url: String
        public let sha256: String
        public let license: String
        /// Keep id as the rule identity. Every version must have its own row in the source.
        public var versionID: String { "\(id)@\(version)" }
    }

    public struct Feed: Identifiable, Sendable {
        public let id: String
        public let date: Date?
        public let offers: [Offer]
        public var isOfficial: Bool { id == RuleCatalog.official }

        /// One actionable update per installed rule, never across channels.
        public func updates(for entries: [RuleLibrary.Entry]) -> [Offer] {
            var seen = Set<String>()
            return offers.sorted { $0.version > $1.version }.filter { offer in
                entries.contains { $0.id == offer.id && $0.current.catalogAddress == id && $0.current.version < offer.version }
                    && seen.insert(offer.id).inserted
            }
        }
    }

    private struct Manifest: Decodable {
        let version: Int
        let plugins: [Offer]
    }

    private struct Record: Codable {
        let address: String
        var data: Data?
        var date: Date?
        var official: Bool
    }

    private let file: URL
    private var records: [Record] = []
    private var refreshing: [String: UUID] = [:]

    nonisolated static let bundledIDs = ["npm-tarball", "pypi-release", "repo-contents"]

    nonisolated static func bundledManifest() throws -> Data {
        guard let url = Bundle.module.url(forResource: "official", withExtension: "json", subdirectory: "Sources") else {
            throw CloudnError("缺少内置源清单")
        }
        let data = try Data(contentsOf: url)
        guard SHA256Hasher.hex(data) == expected else { throw CloudnError("内置清单校验失败") }
        return data
    }

    nonisolated static func bundledPackage(_ offer: Offer) throws -> RuleLibrary.Package {
        guard bundledIDs.contains(offer.id),
              let url = Bundle.module.url(forResource: offer.id, withExtension: "wdplugin", subdirectory: "Sources") else {
            throw CloudnError("缺少内置下载源")
        }
        return try checkedPackage(Data(contentsOf: url), offer: offer, source: official)
    }
    public private(set) var feeds: [Feed] = []
    public private(set) var loadError: String?

    public init(directory: URL) {
        file = directory.appendingPathComponent("catalog-v1.json")
        do {
            var list: [Record] = []
            if FileManager.default.fileExists(atPath: file.path) {
                let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? .max
                guard size < 4 * 1024 * 1024 else { throw CloudnError("缓存过大") }
                list = try JSONDecoder().decode([Record].self, from: Data(contentsOf: file))
            }
            let fixed = list.first { $0.official && $0.address == Self.official }
            list.removeAll { $0.official }
            list.insert(fixed ?? Record(address: Self.official, official: true), at: 0)
            try apply(list, persist: false)
        } catch {
            loadError = "插件源缓存损坏，已停止加载。可单独重置来源，不影响已安装的规则。"
        }
    }

    public func reset() throws {
        try apply([Record(address: Self.official, official: true)])
        refreshing.removeAll()
        loadError = nil
    }

    public func add(_ address: String) throws {
        guard loadError == nil, records.count < 9 else { throw CloudnError("无法添加来源，最多 8 个自定义订阅") }
        let value = address.trimmed
        _ = try Self.address(value)
        guard !records.contains(where: { $0.address == value }) else { throw CloudnError("已存在该来源") }
        try apply(records + [Record(address: value, official: false)])
    }

    public func remove(_ source: String) throws {
        guard source != Self.official, records.contains(where: { $0.address == source }) else {
            throw CloudnError("无法移除该来源")
        }
        try apply(records.filter { $0.address != source })
        refreshing[source] = nil
    }

    public func refresh(_ source: String) async throws {
        guard records.contains(where: { $0.address == source }) else { throw CloudnError("来源已移除") }
        let ticket = UUID()
        refreshing[source] = ticket
        defer { if refreshing[source] == ticket { refreshing[source] = nil } }
        let bytes = try await Self.get(source == Self.official ? Self.snapshot : source)
        guard refreshing[source] == ticket else { throw CancellationError() }
        guard source != Self.official || SHA256Hasher.hex(bytes) == Self.expected else { throw CloudnError("固定清单校验失败") }
        try Task.checkCancellation()
        try cache(bytes, source: source)
    }

    func cache(_ bytes: Data, source: String) throws {
        guard let index = records.firstIndex(where: { $0.address == source }) else { throw CloudnError("来源已移除") }
        var list = records
        list[index].date = Date()
        list[index].data = bytes
        try apply(list)
    }

    /// Direct packages have a separate, exact origin identity. They cannot take over
    /// a local file or a version pinned to a subscription, even with the same plugin ID.
    public nonisolated static func packageAddress(_ input: String) throws -> URL {
        let url = try address(input.trimmed)
        guard ["wdplugin", "json"].contains(url.pathExtension.lowercased()) else { throw CloudnError("请输入 .wdplugin 或 .json 文件的 HTTPS 直链") }
        return url
    }

    public func obtainDirect(_ input: String, expectedSHA256: String = "") async throws -> RuleLibrary.Package {
        let target = try Self.packageAddress(input).absoluteString
        let checksum = expectedSHA256.trimmed.lowercased()
        guard checksum.isEmpty || (checksum.utf8.count == 64 && checksum.allSatisfy { $0.isASCII && $0.isHexDigit })
        else { throw CloudnError("SHA-256 应为 64 位十六进制字符串") }
        let data = try await Self.get(target)
        try Task.checkCancellation()
        return try Self.directPackage(data, source: target, checksum: checksum)
    }

    nonisolated static func directPackage(_ data: Data, source: String, checksum: String) throws -> RuleLibrary.Package {
        let url = try packageAddress(source).absoluteString
        guard data.count <= RuleArchive.limit + 4096,
              checksum.isEmpty || SHA256Hasher.hex(data) == checksum else { throw CloudnError("安装包超限或 SHA-256 不匹配") }
        return try RuleLibrary.Package(data: data, filename: url, catalogAddress: "direct:" + url)
    }

    public func obtain(_ offer: Offer, from source: String) async throws -> RuleLibrary.Package {
        guard offers(offer, from: source) else { throw CloudnError("来源或版本已变更") }
        if source == Self.official, Self.bundledIDs.contains(offer.id),
           let local = try? Self.bundledPackage(offer) { return local }
        let data = try await Self.get(offer.url)
        try Task.checkCancellation()
        return try verify(data, offer: offer, from: source)
    }

    func verify(_ data: Data, offer: Offer, from source: String) throws -> RuleLibrary.Package {
        guard offers(offer, from: source) else { throw CloudnError("来源或版本已变更") }
        return try Self.checkedPackage(data, offer: offer, source: source)
    }

    nonisolated private static func checkedPackage(_ data: Data, offer: Offer, source: String) throws -> RuleLibrary.Package {
        guard data.count <= RuleArchive.limit + 4096,
              SHA256Hasher.hex(data) == offer.sha256 else { throw CloudnError("来源已变更或安装包摘要不匹配") }
        let package = try RuleLibrary.Package(data: data, filename: offer.url, catalogAddress: source)
        let rule = try RulePlugin(package: data)
        guard rule.format == 1 || (rule.author == offer.author && rule.license == offer.license),
              package.id == offer.id, package.version == offer.version, package.name == offer.name else {
            throw CloudnError("安装包标识、版本或名称与清单不一致")
        }
        return package
    }

    private func offers(_ offer: Offer, from source: String) -> Bool {
        feeds.contains { $0.id == source && $0.offers.contains(offer) }
    }

    private func apply(_ list: [Record], persist: Bool = true) throws {
        guard list.count <= 9, Set(list.map(\.address)).count == list.count,
              list.first?.address == Self.official else { throw CloudnError("来源列表无效") }
        let checked = try list.map { record -> Feed in
            _ = try Self.address(record.address)
            var entries = try record.data.map { try Self.parse($0, source: record.address) } ?? []
            if record.official && (record.data == nil || record.data.map({ SHA256Hasher.hex($0) }) == Self.legacy) {
                entries = try Self.parse(Self.bundledManifest(), source: Self.official)
            }
            return Feed(id: record.address, date: record.date, offers: entries)
        }
        if persist {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(list).write(to: file, options: .atomic)
        }
        records = list
        feeds = checked
    }

    nonisolated static func address(_ string: String, sameHost: String? = nil) throws -> URL {
        guard string.utf8.count <= 2048, let url = URL(string: string), let host = url.host,
              host.utf8.count <= 253, sameHost == nil || sameHost == host,
              host.range(of: #"^([a-z0-9][a-z0-9-]{0,62}\.)+[a-z]{2,63}$"#, options: .regularExpression) != nil,
              ![".local", ".localhost", ".internal", ".home.arpa"].contains(where: { host.hasSuffix($0) }),
              url.query == nil, !url.path.isEmpty, url.absoluteString == string,
              string.range(of: #"^https://[a-z0-9.-]+/[a-zA-Z0-9._~/-]+$"#, options: .regularExpression) != nil,
              !string.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }) else {
            throw CloudnError("只接受同站 HTTPS 文件地址，不含参数、端口、IP 或内嵌凭据")
        }
        return try RulePlugin.checked(string, host: host)
    }

    nonisolated static func parse(_ data: Data, source: String) throws -> [Offer] {
        let url = try address(source)
        guard data.count <= 256 * 1024, source != official || [expected, legacy].contains(SHA256Hasher.hex(data)),
              let result = try? JSONDecoder().decode(Manifest.self, from: data), result.version == 1,
              result.plugins.count <= 64, Set(result.plugins.map(\.versionID)).count == result.plugins.count else {
            throw CloudnError("清单版本、大小、摘要或条目有误")
        }
        for entry in result.plugins {
            _ = try address(entry.url, sameHost: url.host)
            let labels = [entry.name, entry.author, entry.license]
            guard entry.id.range(of: #"^[a-z0-9][a-z0-9_-]{0,63}$"#, options: .regularExpression) != nil,
                  entry.version > 0, entry.url.hasSuffix(".wdplugin"),
                  entry.sha256.utf8.count == 64, entry.sha256.allSatisfy({ $0.isASCII && $0.isHexDigit && !$0.isUppercase }),
                  labels.allSatisfy({ !$0.trimmed.isEmpty && $0.count <= 80 && $0.rangeOfCharacter(from: .controlCharacters) == nil })
            else { throw CloudnError("规则缺少有效许可、作者、版本或 SHA-256") }
        }
        return result.plugins.sorted {
            if $0.id == $1.id { return $0.version > $1.version }
            return $0.id < $1.id
        }
    }

    /// 每次只请求明确操作的地址，清单和安装包均无 Cookie、凭据、重定向或共享缓存。
    nonisolated private static func get(_ addressText: String) async throws -> Data {
        let url = try address(addressText)
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForResource = 25
        let session = URLSession(configuration: config, delegate: RuleTransport(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url)
        request.httpShouldHandleCookies = false
        let (data, _) = try await RuleTransport.load(request, client: session)
        return data
    }
}
