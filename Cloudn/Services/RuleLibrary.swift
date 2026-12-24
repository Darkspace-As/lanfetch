// SPDX-License-Identifier: AGPL-3.0-or-later
import CloudnKit
import Foundation
import Observation

@MainActor @Observable final class RuleLibrary {
    struct Package: Codable, Identifiable {
        let id: String
        let name: String
        let version: Int
        let source: String
        let archive: Data
        let checksum: String
        init(data: Data, filename: String) throws {
            let rule = try RulePlugin(package: data)
            id = rule.id
            name = rule.name
            version = rule.version
            source = filename
            archive = data
            checksum = SHA256Hasher.hex(data)
        }
    }
    struct Entry: Codable, Identifiable {
        var current: Package
        var previous: Package?
        var enabled = true
        var quality: String
        var id: String { current.id }
    }

    private let location: URL
    private(set) var entries: [Entry] = []
    private(set) var loadError: String?

    init(directory: URL) {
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

    func install(_ package: Package, rollback: Bool = false) throws {
        let rule = try RulePlugin(package: package.archive)
        let old = entries.first { $0.id == package.id }
        if let old {
            guard rollback ? old.previous?.checksum == package.checksum : old.current.version < package.version else {
                throw CloudnError("请选择更高版本。回退请使用「回滚」。")
            }
        }
        let next = Entry(current: package, previous: old?.current, quality: rule.qualityOptions.first ?? "")
        try persist(entries.filter { $0.id != package.id } + [next])
    }

    func update(_ entry: Entry, remove: Bool = false) throws {
        guard let index = entries.firstIndex(where: { $0.current.checksum == entry.current.checksum }) else {
            throw CloudnError("插件版本已变化，请重新打开")
        }
        var next = entries
        if remove { next.remove(at: index) } else { next[index] = entry }
        try persist(next)
    }

    private func persist(_ list: [Entry]) throws {
        guard loadError == nil, list.count <= 32 else { throw CloudnError("插件缓存不可用或已达 32 个上限") }
        try JSONEncoder().encode(list).write(to: location, options: [.atomic, .completeFileProtection])
        entries = list
    }
}
