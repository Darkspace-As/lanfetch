// SPDX-License-Identifier: AGPL-3.0-or-later
import Foundation
import Observation

@MainActor @Observable public final class RuleLibrary {
    public struct Package: Codable, Identifiable {
        public let id: String
        public let name: String
        public let version: Int
        public let source: String
        public let archive: Data
        public let checksum: String
        public let catalogAddress: String?
        public let jsonChecksum: String?
        public var bundled: Bool {
            catalogAddress == RuleCatalog.official && RuleCatalog.bundledIDs.contains(id) && version == 1
        }
        public init(data: Data, filename: String) throws {
            try self.init(data: data, filename: filename, catalogAddress: nil)
        }
        init(data: Data, filename: String, catalogAddress: String?) throws {
            self.catalogAddress = catalogAddress
            let isJSON = filename.lowercased().hasSuffix(".json")
            jsonChecksum = isJSON ? SHA256Hasher.hex(data) : nil
            let bytes = data.starts(with: [0xef, 0xbb, 0xbf]) ? Data(data.dropFirst(3)) : data
            let archive = isJSON ? try RuleArchive.package(json: bytes) : data
            let rule = try RulePlugin(package: archive)
            id = rule.id
            name = rule.name
            version = rule.version
            source = filename
            self.archive = archive
            checksum = SHA256Hasher.hex(archive)
        }
    }
    public struct Entry: Codable, Identifiable {
        public internal(set) var current: Package
        public internal(set) var previous: Package?
        public var enabled = true
        public var quality: String
        public var id: String { current.id }
    }

    private let location: URL
    public private(set) var entries: [Entry] = []
    public private(set) var loadError: String?

    public private(set) var bundledError: String?

    /// First launch after upgrade. The marker is independent of the user's library:
    /// a disabled, replaced or explicitly removed source must stay that way.
    public convenience init(directory: URL, includingBundled: Bool) {
        self.init(directory: directory)
        guard includingBundled, loadError == nil else { return }
        let marker = directory.appendingPathComponent("bundled-sources-v1")
        guard !FileManager.default.fileExists(atPath: marker.path) else { return }
        do {
            let offers = try RuleCatalog.parse(RuleCatalog.bundledManifest(), source: RuleCatalog.official)
            var updated = entries
            for id in RuleCatalog.bundledIDs where !updated.contains(where: { $0.id == id }) {
                guard let offer = offers.first(where: { $0.id == id }) else { throw CloudnError("内置清单不完整") }
                let package = try RuleCatalog.bundledPackage(offer)
                let rule = try RulePlugin(package: package.archive)
                guard rule.format == 2, rule.loginURL == nil, rule.qualityOptions.isEmpty else {
                    throw CloudnError("内置源需要额外授权")
                }
                updated.append(Entry(current: package, previous: nil, quality: ""))
            }
            if updated.count != entries.count { try persist(updated) }
            try Data("1".utf8).write(to: marker, options: .atomic)
        } catch { bundledError = "内置下载源载入失败。 " + error.localizedDescription }
    }

    public init(directory: URL) {
        location = directory.appendingPathComponent("rules-v1.json")
        guard FileManager.default.fileExists(atPath: location.path) else { return }
        do {
            let list = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: location))
            guard list.count <= 32, Set(list.map(\.id)).count == list.count else { throw CloudnError("规则索引异常") }
            for entry in list {
                for package in [entry.current, entry.previous].compactMap({ $0 }) {
                    let parsed = try RulePlugin(package: package.archive)
                    guard entry.id == parsed.id, package.version == parsed.version,
                          package.checksum == SHA256Hasher.hex(package.archive) else { throw CloudnError("插件缓存损坏") }
                }
            }
            entries = list
        } catch { loadError = "插件缓存无法验证，已禁止加载和覆盖。请保留原文件排查。" }
    }

    public func install(_ package: Package, rollback: Bool = false) throws {
        let rule = try RulePlugin(package: package.archive)
        let old = entries.first { $0.id == package.id }
        guard package.id == rule.id, package.version == rule.version,
              package.checksum == SHA256Hasher.hex(package.archive), !rollback || old != nil else {
            throw CloudnError("版本记录不匹配，请重新读取原包")
        }
        if let old {
            guard old.current.catalogAddress == package.catalogAddress else {
                throw CloudnError("同一插件不能跨来源更新。核实来源后请先移除旧版。")
            }
            guard rollback ? old.previous?.checksum == package.checksum : old.current.version < package.version else {
                throw CloudnError("请选择更高版本。回退请使用「回滚」。")
            }
        }
        let next = Entry(current: package, previous: old?.current, enabled: old?.enabled ?? true,
                         quality: old.flatMap { rule.qualityOptions.contains($0.quality) ? $0.quality : nil } ?? rule.qualityOptions.first ?? "")
        try persist(entries.filter { $0.id != package.id } + [next])
    }

    public func update(_ entry: Entry, remove: Bool = false) throws {
        guard let index = entries.firstIndex(where: { $0.current.checksum == entry.current.checksum }) else {
            throw CloudnError("插件版本已变化，请重新打开")
        }
        var next = entries
        if remove {
            next.remove(at: index)
        } else {
            let plugin = try RulePlugin(package: next[index].current.archive)
            guard plugin.qualityOptions.isEmpty ? entry.quality.isEmpty : plugin.qualityOptions.contains(entry.quality)
            else { throw CloudnError("不支持的画质") }
            next[index].enabled = entry.enabled
            next[index].quality = entry.quality
        }
        try persist(next)
    }

    private func persist(_ list: [Entry]) throws {
        guard loadError == nil, list.count <= 32 else { throw CloudnError("插件缓存不可用或已达 32 个上限") }
        try FileManager.default.createDirectory(at: location.deletingLastPathComponent(), withIntermediateDirectories: true)
        var options: Data.WritingOptions = .atomic
        #if os(iOS)
        options.insert(.completeFileProtection)
        #endif
        try JSONEncoder().encode(list).write(to: location, options: options)
        entries = list
    }
}
