// SPDX-License-Identifier: AGPL-3.0-or-later
import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

/// 任务 JSON 包含过期前有效的请求头及分享口令。密钥由主应用注入，扩展没有访问权。
public struct DownloadArchive: Sendable {
    static let prefix = Data("LanFetch.state.v1\n".utf8)
    private let key: Data?
    public init(key: Data?) { self.key = key }
    var available: Bool { key?.count == 32 }

    func seal(_ data: Data) throws -> Data {
        #if canImport(CryptoKit)
        guard available, let key,
              let bytes = try CryptoKit.AES.GCM.seal(data, using: SymmetricKey(data: key), authenticating: Self.prefix).combined else {
            throw CloudnError("任务加密不可用")
        }
        return Self.prefix + bytes
        #else
        throw CloudnError("当前测试环境没有 CryptoKit")
        #endif
    }

    func open(_ data: Data) throws -> Data {
        #if canImport(CryptoKit)
        guard available, let key, data.starts(with: Self.prefix) else { throw CloudnError("任务存档不可用") }
        let sealed = try CryptoKit.AES.GCM.SealedBox(combined: Data(data.dropFirst(Self.prefix.count)))
        return try CryptoKit.AES.GCM.open(sealed, using: SymmetricKey(data: key), authenticating: Self.prefix)
        #else
        throw CloudnError("当前测试环境没有 CryptoKit")
        #endif
    }

    /// 原子替换之前保留旧格式的完整内容。迁移后不再接受未认证的明文任务表。
    func prepare(_ files: [URL], marker: URL) throws {
        guard available else { throw CloudnError("钥匙串暂不可用") }
        let fm = FileManager.default
        if fm.fileExists(atPath: marker.path) { return }
        for file in files where fm.fileExists(atPath: file.path) {
            let data = try Data(contentsOf: file)
            if data.starts(with: Self.prefix) { continue }
            try seal(data).write(to: file, options: .atomic)
        }
        try Data("1".utf8).write(to: marker, options: .atomic)
    }
}
