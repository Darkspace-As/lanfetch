// SPDX-License-Identifier: AGPL-3.0-or-later
import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// RFC 5854 子集。只接受已声明大小、SHA-256 和 HTTPS 来源的文件。
public enum Metalink {
    public static func parse(_ data: Data) throws -> [DownloadRequest] {
        guard data.count <= 512 * 1024, let text = String(data: data, encoding: .utf8),
              !text.utf8.contains(0), !text.localizedCaseInsensitiveContains("<!DOCTYPE"),
              !text.localizedCaseInsensitiveContains("<!ENTITY") else {
            throw CloudnError("仅支持不含实体定义、最多 512 KiB 的 UTF-8 Metalink")
        }
        let parser = XMLParser(data: data)
        let delegate = ManifestReader()
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse(), !delegate.invalid, delegate.stack.isEmpty, !delegate.items.isEmpty else {
            throw CloudnError("清单无效。请检查命名空间、文件名、大小、SHA-256 和 HTTPS 地址。")
        }
        return delegate.items
    }

    static func sha256(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var digest = SHA256Hasher()
        while let data = try handle.read(upToCount: 256 * 1024), !data.isEmpty {
            try Task.checkCancellation()
            digest.update(data)
        }
        return Crypto.hex(digest.finalize())
    }
}

private final class ManifestReader: NSObject, XMLParserDelegate {
    var items: [DownloadRequest] = []
    var stack: [String] = []
    var invalid = false
    private var filename = ""
    private var size: Int64?
    private var digest: String?
    private var links: [(priority: Int, url: String)] = []
    private var attrs: [String: String] = [:]
    private var buffer = ""

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        guard stack.count < 12, namespaceURI == "urn:ietf:params:xml:ns:metalink",
              !stack.isEmpty || elementName == "metalink" else { invalid = true; parser.abortParsing(); return }
        stack.append(elementName)
        buffer = ""
        attrs = attributeDict
        if stack == ["metalink", "file"] {
            let name = attrs["name"] ?? ""
            guard !name.isEmpty, FileNames.sanitize(name) == name, items.count < 128 else {
                invalid = true; parser.abortParsing(); return
            }
            filename = name
            size = nil
            digest = nil
            links = []
        }
        if stack.count > 3 && ["url", "size", "hash"].contains(stack[2]) { invalid = true; parser.abortParsing() }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { buffer += string }
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) { buffer += String(decoding: CDATABlock, as: UTF8.self) }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        defer { if !stack.isEmpty { stack.removeLast() } }
        let value = buffer.trimmed
        switch stack {
        case ["metalink", "file", "size"]:
            guard size == nil, let n = Int64(value), n >= 0 else { invalid = true; return }
            size = n
        case ["metalink", "file", "hash"] where attrs["type"]?.lowercased() == "sha-256":
            guard digest == nil, value.count == 64, value.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { invalid = true; return }
            digest = value.lowercased()
        case ["metalink", "file", "url"]:
            guard links.count < 16, value.utf8.count <= 4096, let url = URL(string: value),
                  url.scheme == "https", let host = url.host, !host.isEmpty, url.user == nil, url.password == nil,
                  url.fragment == nil, let priority = Int(attrs["priority"] ?? "999999"),
                  (1...999999).contains(priority) else { invalid = true; return }
            links.append((priority, url.absoluteString))
        case ["metalink", "file"]:
            let urls = links.sorted { $0.priority < $1.priority }.map(\.url)
            guard let size, let digest, let first = urls.first else { invalid = true; return }
            var task = DownloadRequest(url: first, fileName: filename, expectedSize: size, source: "Metalink",
                mirrors: urls.dropFirst().map { DownloadSource(url: $0, headers: [:]) })
            task.expectedSHA256 = digest
            task.restrictedURLs = urls
            items.append(task)
        default: break
        }
    }
}
