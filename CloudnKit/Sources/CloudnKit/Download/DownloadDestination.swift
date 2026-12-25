// SPDX-License-Identifier: AGPL-3.0-or-later
import Foundation

/// A relative path alone cannot distinguish a moved file from its replacement.
/// No absolute directory or bookmark is copied to the task archive.
struct OutputIdentity: Codable, Hashable, Sendable {
    let volume: UInt64
    let number: UInt64
    let created: Int64?
    let modified: Int64
    let size: UInt64

    init?(_ url: URL) {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let type = attrs[.type] as? FileAttributeType, type == .typeRegular || type == .typeDirectory,
              let device = attrs[.systemNumber] as? NSNumber,
              let inode = attrs[.systemFileNumber] as? NSNumber, inode.uint64Value != 0,
              let date = attrs[.modificationDate] as? Date, let bytes = attrs[.size] as? NSNumber else { return nil }
        volume = device.uint64Value
        number = inode.uint64Value
        created = (attrs[.creationDate] as? Date).map { Int64($0.timeIntervalSince1970 * 1_000_000) }
        modified = Int64(date.timeIntervalSince1970 * 1_000_000)
        size = bytes.uint64Value
    }
}

/// 文件 App 也可能更改 Documents 的内容。每次发布时检查已有子目录，不跟随目录中的链接。
public enum DownloadDestination {
    /// Resolve the recorded result without following a substituted directory or leaf.
    /// Legacy entries can still be inspected, but are not evidence for a destructive action.
    public static func existing(_ item: DownloadItem, in root: URL) -> URL? {
        guard item.status == .completed else { return nil }
        var parts: [String]
        if let path = item.outputPath { parts = path.split(separator: "/").map(String.init) }
        else if let path = item.exportedTo {
            parts = path.split(separator: "/").map(String.init)
            guard parts.first == root.lastPathComponent else { return nil }
            parts.removeFirst()
        } else { return nil }
        guard !parts.isEmpty else { return nil }
        var url = root
        for (index, part) in parts.enumerated() {
            guard part != ".", part != "..", !part.contains("\0") else { return nil }
            url = url.appendingPathComponent(part, isDirectory: false)
            guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
                  let type = attrs[.type] as? FileAttributeType,
                  type == .typeDirectory || (type == .typeRegular && index == parts.count - 1) else { return nil }
            if index == parts.count - 1 && type == .typeDirectory { url = url.appendingPathComponent("", isDirectory: true) }
        }
        if let saved = item.outputIdentity, OutputIdentity(url) != saved { return nil }
        return url
    }

    static func removeOriginal(_ item: DownloadItem, in root: URL) throws {
        guard item.outputIdentity != nil, let url = existing(item, in: root) else {
            throw CloudnError("无法确认原文件，请在「文件」中核对，或仅删除记录")
        }
        try FileManager.default.removeItem(at: url)
    }

    static func validFolder(_ path: String) -> Bool {
        path.utf8.count <= 768 && path.split(separator: "/").allSatisfy { $0.utf8.count <= 240 }
            && FileNames.sanitizeRelativePath(path) == path
    }

    static func directory(in root: URL, folder: String) throws -> URL {
        guard FileNames.sanitizeRelativePath(folder) == folder else { throw CloudnError("保存路径无效") }
        let fm = FileManager.default
        var url = root
        for entry in folder.split(separator: "/") {
            url.appendPathComponent(String(entry), isDirectory: true)
            if !fm.fileExists(atPath: url.path) {
                try fm.createDirectory(at: url, withIntermediateDirectories: false)
            }
            let attrs = try fm.attributesOfItem(atPath: url.path)
            guard attrs[.type] as? FileAttributeType == .typeDirectory else {
                throw CloudnError("保存目录不是普通文件夹，请更换目录")
            }
        }
        return url
    }

    static func target(in dir: URL, name: String, stopOnConflict: Bool) throws -> URL {
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.contains("\\") else {
            throw CloudnError("保存文件名无效")
        }
        if !stopOnConflict { return DownloadEngine.uniqueURL(in: dir, name: name) }
        let target = dir.appendingPathComponent(name)
        guard !FileManager.default.fileExists(atPath: target.path) else {
            throw CloudnError("已存在同名文件。请更改保存名称或选择自动编号后重试。")
        }
        return target
    }

    /// 跨卷先复制到同一目标目录下的独立暂存目录，重命名成功后才由调用方移除原件。
    public static func exportCopy(_ file: URL, to root: URL, folder: String, stopOnConflict: Bool) throws -> URL {
        let fm = FileManager.default
        let dir = try directory(in: root, folder: folder)
        let target = try Self.target(in: dir, name: file.lastPathComponent, stopOnConflict: stopOnConflict)
        let staging = dir.appendingPathComponent(".lanfetch-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: staging) }
        let copy = staging.appendingPathComponent("copy")
        try fm.copyItem(at: file, to: copy)
        try Task.checkCancellation()
        try fm.moveItem(at: copy, to: target)
        return target
    }
}
