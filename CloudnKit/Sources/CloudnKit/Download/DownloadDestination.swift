// SPDX-License-Identifier: AGPL-3.0-or-later
import Foundation

/// 文件 App 也可能更改 Documents 的内容。每次发布时检查已有子目录，不跟随目录中的链接。
public enum DownloadDestination {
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
