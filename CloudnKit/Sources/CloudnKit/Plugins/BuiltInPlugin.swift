// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import Foundation

/// 仅从本应用资源加载。外部 .wdplugin 和订阅无法提供本类型的选择器。
public struct BuiltInPlugin: Identifiable, Sendable {
    public static let byteLimit = 256 * 1024
    public static let resultLimit = 128

    private struct Descriptor: Decodable, Sendable {
        enum Format: String, Decodable, Sendable { case lines, github, pattern, json }
        let id, title, summary, symbol, category, example: String
        let version, order: Int
        let format: Format
        let selector: String?
    }
    private let rule: Descriptor
    public var id: String { rule.id }
    public var title: String { rule.title }
    public var summary: String { rule.summary }
    public var symbol: String { rule.symbol }
    public var category: String { rule.category }
    public var example: String { rule.example }
    public var version: Int { rule.version }

    public static let catalog: Result<[BuiltInPlugin], Error> = Result {
        guard let directory = Bundle.module.url(forResource: "Builtins", withExtension: nil) else {
            throw CloudnError("找不到内置插件目录")
        }
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        var identifiers = Set<String>()
        var plugins = [BuiltInPlugin]()
        for file in files where file.pathExtension == "json" {
            let rule = try JSONDecoder().decode(Descriptor.self, from: Data(contentsOf: file))
            guard rule.id == file.deletingPathExtension().lastPathComponent, identifiers.insert(rule.id).inserted,
                  rule.version == 1 else { throw CloudnError("内置插件版本或标识有误") }
            plugins.append(BuiltInPlugin(rule: rule))
        }
        guard !plugins.isEmpty else { throw CloudnError("内置插件目录为空") }
        return plugins.sorted { $0.rule.order < $1.rule.order }
    }

    public struct Selection: Sendable {
        public let files: [DownloadRequest]
        public let rejected: Int
    }

    /// 解析没有网络、脚本与账号能力。输出必须经过用户选择，且只能匿名访问精确地址。
    public func parse(_ input: String) throws -> Selection {
        guard !input.isEmpty, input.utf8.count <= Self.byteLimit else {
            throw CloudnError("请输入不超过 256 KB 的文字")
        }
        var files = [DownloadRequest]()
        var seen = Set<String>()
        var rejected = 0
        func collect(_ candidate: String) throws {
            let address = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !address.isEmpty else { return }
            guard let url = try? RuleCatalog.address(address), !address.hasSuffix("/") else {
                rejected += 1
                return
            }
            guard seen.insert(address).inserted else { return }
            guard files.count < Self.resultLimit else { throw CloudnError("结果超过 128 项，请分批解析") }
            let name = FileNames.sanitize(url.lastPathComponent)
            var task = DownloadRequest(url: address, fileName: name.isEmpty ? "download" : name, source: "内置插件 · \(title)")
            task.restrictedURLs = [address]
            files.append(task)
        }

        switch rule.format {
        case .lines, .github:
            for line in input.split(whereSeparator: \.isNewline) {
                let value = String(line).trimmingCharacters(in: .whitespaces)
                if rule.format == .github {
                    guard let url = try? RuleCatalog.address(value, sameHost: "github.com") else {
                        rejected += 1
                        continue
                    }
                    let parts = url.path.split(separator: "/")
                    guard parts.count >= 5, parts[2] == "blob" else {
                        rejected += 1
                        continue
                    }
                    let raw = "https://raw.githubusercontent.com/\(parts[0])/\(parts[1])/"
                    try collect(raw + parts.dropFirst(3).joined(separator: "/"))
                } else {
                    try collect(value)
                }
            }
        case .pattern:
            guard let pattern = rule.selector else { throw CloudnError("缺少内置选择器") }
            let regex = try NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
            guard regex.numberOfCaptureGroups == 1 else { throw CloudnError("内置选择器无效") }
            for match in regex.matches(in: input, range: NSRange(input.startIndex..., in: input)) {
                if let range = Range(match.range(at: 1), in: input) { try collect(String(input[range])) }
            }
        case .json:
            guard let key = rule.selector, let root = try? JSONSerialization.jsonObject(with: Data(input.utf8)) else {
                throw CloudnError("请提供有效的 JSON 对象或数组")
            }
            func visit(_ value: Any, depth: Int) throws {
                guard depth <= 32 else { throw CloudnError("JSON 层级过深") }
                if let array = value as? [Any] {
                    for element in array { try visit(element, depth: depth + 1) }
                } else if let object = value as? [String: Any] {
                    for name in object.keys.sorted() {
                        guard let child = object[name] else { continue }
                        if name == key, key == "images", let list = child as? [String] {
                            for url in list { try collect(url) }
                        } else if name == key, key != "images", let url = child as? String {
                            try collect(url)
                        } else {
                            try visit(child, depth: depth + 1)
                        }
                    }
                }
            }
            try visit(root, depth: 0)
        }
        guard !files.isEmpty else {
            throw CloudnError("没有匹配的公开文件。请检查输入格式，只使用无参数的 HTTPS 文件直链。")
        }
        return Selection(files: files, rejected: rejected)
    }
}
