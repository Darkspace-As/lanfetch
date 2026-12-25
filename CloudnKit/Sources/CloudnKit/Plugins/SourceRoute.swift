// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import Foundation

public struct RuleOrigin: Hashable, Codable, Sendable {
    public let id: String
    public let checksum: String
    public let input: String
    public let quality: String
    public let resource: String
}

public struct DownloadPlan: Identifiable, Sendable {
    public let sourceID: String
    public let id: String
    public let request: DownloadRequest

    public init(sourceID: String, request: DownloadRequest) {
        self.sourceID = sourceID
        self.id = sourceID + ":" + request.url
        self.request = request
    }

    public static func direct(_ text: String) throws -> DownloadPlan {
        guard let url = URL(string: text), ["http","https"].contains(url.scheme?.lowercased() ?? ""),
              url.host != nil, url.user == nil, url.password == nil else { throw CloudnError("输入无效，请检查文件直链") }
        guard url.pathExtension.lowercased() != "mpd" else { throw CloudnError("暂不支持通用 MPD 清单，请选择可用的文件直链") }
        let hls = url.pathExtension.lowercased() == "m3u8"
        let last = url.lastPathComponent
        let name = last.isEmpty || last == "/" ? url.host ?? "download" : last
        return DownloadPlan(sourceID: "http", request: DownloadRequest(url: text, headers: ["User-Agent": VideoHTTP.uaChrome],
            fileName: hls ? (name as NSString).deletingPathExtension + ".mp4" : name, kind: hls ? .hls : .file, source: "直链"))
    }
}

extension RuleLibrary {
    /// Native account, share, media and torrent routes take precedence. Only the
    /// standalone URL, never surrounding share text or a user's password, goes to a rule.
    public func matches(_ input: String) -> [Entry] {
        guard let host = URL(string: input)?.host else { return [] }
        return entries.filter { entry in
            guard entry.enabled, let rule = try? RulePlugin(package: entry.current.archive), rule.host == host else { return false }
            if entry.current.bundled, let url = URL(string: input) {
                let parts = url.path.split(separator: "/")
                switch entry.id {
                case "repo-contents":
                    guard parts.count >= 5, parts[0] == "repos", parts[3] == "contents" else { return false }
                case "pypi-release":
                    guard (3...4).contains(parts.count), parts.last == "json" else { return false }
                case "npm-tarball":
                    guard parts.count == 2 || (parts.count == 3 && parts.first?.hasPrefix("@") == true) else { return false }
                default: return false
                }
                return (try? rule.resolveURL(input, quality: entry.quality)) != nil
            }
            // A JSON endpoint can share a host with the archives it describes.
            // Never send a final archive or media transfer through the JSON parser.
            if rule.format == 2, let suffix = URL(string: input)?.pathExtension.lowercased(),
               ["tgz", "gz", "zip", "whl", "tar", "7z", "ipa", "mp4", "mp3", "m3u8", "mpd", "torrent"].contains(suffix) {
                return false
            }
            return (try? rule.resolveURL(input, quality: entry.quality)) != nil
        }.sorted { $0.id < $1.id }
    }

    public func current(_ entry: Entry) -> Bool {
        entries.contains { $0.enabled && $0.id == entry.id && $0.current.checksum == entry.current.checksum && $0.quality == entry.quality }
    }

    public func plans(_ entry: Entry, input: String, code: String = "") async throws -> [DownloadPlan] {
        guard current(entry) else { throw CloudnError("来源已停用或版本已变化，请重新解析") }
        let rule = try RulePlugin(package: entry.current.archive)
        let requests = try await RuleSession(rule).resolveAll(input: input, quality: entry.quality, code: code)
        try Task.checkCancellation()
        guard current(entry) else { throw CloudnError("来源已变化，已取消本次解析") }
        return requests.map { request in
            var task = request
            // No persistent login codes or query-bearing input URLs. Never guess by ordinal.
            if rule.loginURL == nil, let url = URL(string: input.trimmed), url.query == nil,
               requests.filter({ $0.fileName == request.fileName }).count == 1 {
                task.ruleOrigin = RuleOrigin(id: entry.id, checksum: entry.current.checksum,
                    input: input.trimmed, quality: entry.quality, resource: request.fileName)
            }
            return DownloadPlan(sourceID: "rule:" + entry.id, request: task)
        }
    }

    public func renewed(_ request: DownloadRequest) async throws -> DownloadRequest {
        guard let origin = request.ruleOrigin,
              let entry = entries.first(where: { $0.enabled && $0.id == origin.id && $0.current.checksum == origin.checksum && $0.quality == origin.quality })
        else { throw CloudnError("来源已停用或版本已变化，请重新审阅并解析") }
        let results = try await plans(entry, input: origin.input)
        guard let replacement = results.first(where: { $0.request.ruleOrigin == origin })?.request,
              request.expectedSHA256 == replacement.expectedSHA256, request.expectedSize == replacement.expectedSize
        else { throw CloudnError("文件标识、大小或摘要已变化，请重新选择") }
        var updated = request
        updated.url = replacement.url
        updated.restrictedURLs = replacement.restrictedURLs
        return updated
    }
}
