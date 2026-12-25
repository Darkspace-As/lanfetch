// SPDX-License-Identifier: AGPL-3.0-or-later
import Foundation
#if canImport(Compression)
import Compression
#endif

/// 只读取单个根目录 plugin.json。无需将 ZIP 条目写出到磁盘。
public enum RuleArchive {
    public static let limit = 256 * 1024

    /// Store-only ZIP with exactly one JSON entry. Validate through the normal importer.
    public static func package(json: Data) throws -> Data {
        guard (1...limit).contains(json.count) else { throw CloudnError("规则大小不符") }
        var data = Data()
        func number(_ n: Int, _ width: Int = 2) {
            for i in 0..<width { data.append(UInt8(truncatingIfNeeded: n >> (8 * i))) }
        }
        let crc = Int(Crypto.crc32(Array(json)))
        func fields() {
            number(20); number(0); number(0); number(0); number(33)
            number(crc,4); number(json.count,4); number(json.count,4); number(11); number(0)
        }
        let name = Data("plugin.json".utf8)
        number(0x04034b50,4); fields(); data.append(name); data.append(json)
        let start = data.count
        number(0x02014b50,4); number(20); fields()
        number(0); number(0); number(0); number(0,4); number(0,4); data.append(name)
        let size = data.count - start
        number(0x06054b50,4); number(0,4); number(1); number(1); number(size,4); number(start,4); number(0)
        _ = try RulePlugin(package: data)
        return data
    }

    public static func unpack(_ data: Data) throws -> Data {
        let error = CloudnError("仅支持单个 plugin.json 的未加密规则包（最多 256 KiB）")
        guard data.count <= limit + 4096, data.count >= 120 else { throw error }
        let b = Array(data)
        func n(_ index: Int, _ count: Int = 2) -> Int {
            b[index..<(index + count)].reversed().reduce(0) { ($0 << 8) | Int($1) }
        }
        let e = b.count - 22
        let c = n(e + 16, 4)
        let filename = Array("plugin.json".utf8)
        guard n(e,4) == 0x06054b50, n(e+4,4) == 0, n(e+8) == 1, n(e+10) == 1, n(e+20) == 0,
              c >= 41, c + 57 == e, n(e+12,4) == 57, n(c,4) == 0x02014b50, n(c+42,4) == 0,
              n(0,4) == 0x04034b50, [0, 2048].contains(n(6)), n(c+8) == n(6), n(c+10) == n(8),
              n(26) == 11, n(28) == 0, n(c+28) == 11, n(c+30,4) == 0, n(c+34) == 0,
              b[30..<41].elementsEqual(filename), b[(c+46)..<e].elementsEqual(filename),
              n(14,4) == n(c+16,4), n(18,4) == n(c+20,4), n(22,4) == n(c+24,4),
              n(18,4) > 0, n(18,4) + 41 == c, (1...limit).contains(n(22,4)) else { throw error }
        let raw = Array(b[41..<c])
        let decoded: [UInt8]
        switch n(8) {
        case 0: decoded = raw
        #if canImport(Compression)
        case 8:
            let capacity = n(22,4) + 1
            var output = [UInt8](repeating: 0, count: capacity)
            let count = compression_decode_buffer(&output, capacity, raw, raw.count, nil, COMPRESSION_ZLIB)
            guard count == n(22,4) else { throw error }
            decoded = Array(output.prefix(count))
        #endif
        default: throw error
        }
        guard decoded.count == n(22,4), Int(Crypto.crc32(decoded)) == n(14,4) else { throw error }
        return Data(decoded)
    }
}
