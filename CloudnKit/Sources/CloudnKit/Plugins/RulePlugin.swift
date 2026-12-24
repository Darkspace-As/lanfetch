// SPDX-License-Identifier: AGPL-3.0-or-later
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Woodearth 单步规则子集。严格匹配清单，不解释脚本、正则表达式或任意请求模板。
public struct RulePlugin: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let version: Int
    public let host: String
    public let permissions: [String]
    public let qualityOptions: [String]
    public let loginURL: URL?
    private let suffix: String
    private let path: [String]
    private let loginMarker: String?

    public init(package: Data) throws {
        let data = try RuleArchive.unpack(package)
        typealias Object = [String: Any]
        let invalid = CloudnError("未支持该包的字段、格式或权限。仅接受单域名、单步 GET 的 JSON 规则。")
        guard let root = try JSONSerialization.jsonObject(with: data) as? Object,
              Set(root.keys).isSubset(of: ["id","name","type","author","description","version","permissions","match","steps","login","config"]),
              root["type"] == nil || root["type"] as? String == "rule",
              let id = root["id"] as? String, id.range(of: #"^[a-z0-9][a-z0-9_-]{0,63}$"#, options: .regularExpression) != nil,
              let name = root["name"] as? String, !name.isEmpty, name.count <= 64,
              let version = root["version"] as? Int, version > 0,
              let permissions = root["permissions"] as? [String],
              let domain = permissions.first(where: { $0.hasPrefix("request:") }) else { throw invalid }
        let host = String(domain.dropFirst(8))
        guard host.utf8.count <= 253, host.contains("."),
              host.range(of: #"^([a-z0-9][a-z0-9-]{0,62}\.)+[a-z]{2,63}$"#, options: .regularExpression) != nil,
              !host.hasSuffix(".local"), !host.hasSuffix(".localhost"),
              root["match"] as? String == "^https://" + host.replacingOccurrences(of: ".", with: "\\.") + "/",
              let steps = root["steps"] as? [Object], steps.count == 1, let step = steps.first,
              Set(step.keys).isSubset(of: ["url","method","extract"]),
              step["method"] == nil || step["method"] as? String == "GET",
              let extraction = step["extract"] as? Object, Set(extraction.keys) == ["from","path"],
              extraction["from"] as? String == "json", let field = extraction["path"] as? String,
              field.range(of: #"^[a-zA-Z0-9_]+(\.[a-zA-Z0-9_]+){0,7}$"#, options: .regularExpression) != nil else { throw invalid }
        var grants = Set([domain, "download"])
        if let login = root["login"] as? Object {
            guard Set(login.keys) == ["type","method","url","fields","body","done"],
                  login["type"] as? String == "form", login["method"] as? String == "POST",
                  login["body"] as? String == "code={code}",
                  let fields = login["fields"] as? [Object], fields.count == 1, fields[0]["key"] as? String == "code",
                  fields[0]["secret"] as? Bool == true, let done = login["done"] as? Object, Set(done.keys) == ["contains"],
                  let marker = done["contains"] as? String, !marker.isEmpty, marker.count <= 100,
                  let address = login["url"] as? String else { throw invalid }
            loginURL = try Self.checked(address, host: host)
            loginMarker = marker
            grants.insert("login")
        } else {
            guard root["login"] == nil else { throw invalid }
            loginURL = nil
            loginMarker = nil
        }
        guard grants == Set(permissions), grants.count == permissions.count else { throw invalid }
        if let config = root["config"] as? [Object] {
            guard config.count == 1, config[0]["key"] as? String == "quality",
                  config[0]["type"] as? String == "select", let options = config[0]["options"] as? [String],
                  (1...16).contains(options.count), Set(options).count == options.count,
                  options.allSatisfy({ $0.range(of: #"^[a-zA-Z0-9_-]{1,32}$"#, options: .regularExpression) != nil }),
                  step["url"] as? String == "$url?quality={quality}" else { throw invalid }
            qualityOptions = options
            suffix = "?quality="
        } else {
            guard root["config"] == nil, step["url"] as? String == "$url" else { throw invalid }
            qualityOptions = []
            suffix = ""
        }
        self.id = id
        self.name = name
        self.version = version
        self.host = host
        self.permissions = permissions
        path = field.components(separatedBy: ".")
    }

    static func checked(_ address: String, host: String) throws -> URL {
        guard address.utf8.count <= 4096, address.hasPrefix("https://" + host + "/"),
              !address.contains("\\"), let u = URL(string: address), u.host == host, u.scheme == "https",
              u.port == nil, u.user == nil, u.password == nil, u.fragment == nil else {
            throw CloudnError("只允许访问 https://\(host)/ ，不允许跳转或内嵌凭据")
        }
        return u
    }

    func resolveURL(_ input: String, quality: String) throws -> URL {
        let address = try Self.checked(input.trimmed, host: host)
        if qualityOptions.isEmpty { return address }
        guard qualityOptions.contains(quality), address.query == nil else { throw CloudnError("请选择画质，输入不含查询参数的链接") }
        return try Self.checked(address.absoluteString + suffix + quality, host: host)
    }

    func resource(_ data: Data) throws -> DownloadRequest {
        var node = JSON(data: data)
        for key in path { node = node?[key] }
        let url = try Self.checked(node?.raw as? String ?? "", host: host)
        let file = FileNames.sanitize(url.lastPathComponent)
        var task = DownloadRequest(url: url.absoluteString, fileName: file.isEmpty ? "download" : file, source: "插件 · \(id)")
        task.restrictedURLs = [task.url]
        return task
    }

    func accepted(_ body: Data) -> Bool {
        guard let loginMarker else { return false }
        return String(decoding: body, as: UTF8.self).contains(loginMarker)
    }
}

/// 一次运行独享一个内存会话。表单需单独授权，下载阶段不携带会话。
public final class RuleSession: @unchecked Sendable {
    private let rule: RulePlugin
    private let client: URLSession
    public convenience init(_ rule: RulePlugin) { self.init(rule, config: .ephemeral) }
    init(_ rule: RulePlugin, config: URLSessionConfiguration) {
        self.rule = rule
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 25
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        client = URLSession(configuration: config, delegate: RuleTransport(), delegateQueue: nil)
    }
    deinit { client.invalidateAndCancel() }

    public func resolve(input: String, quality: String, code: String) async throws -> DownloadRequest {
        let target = try rule.resolveURL(input, quality: quality)
        var query = URLRequest(url: target)
        if let login = rule.loginURL {
            guard !code.isEmpty, code.utf8.count <= 256 else { throw CloudnError("请输入该站点的一次性授权码") }
            var request = URLRequest(url: login)
            request.httpMethod = "POST"
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.httpBody = HTTPRequest.postForm(login.absoluteString, [("code",code)]).body
            let (body, response) = try await fetch(request)
            let fields = ["Set-Cookie": response.value(forHTTPHeaderField: "Set-Cookie") ?? ""]
            let cookies = HTTPCookie.cookies(withResponseHeaderFields: fields, for: login).filter {
                let path = $0.path
                return $0.domain.lowercased() == rule.host && ($0.expiresDate ?? Date.distantFuture) > Date() &&
                    (target.path == path || target.path.hasPrefix(path.hasSuffix("/") ? path : path + "/"))
            }
            guard rule.accepted(body), !cookies.isEmpty else {
                throw CloudnError("授权未建立有效会话")
            }
            query.setValue(HTTPCookie.requestHeaderFields(with: cookies)["Cookie"], forHTTPHeaderField: "Cookie")
        }
        let (body, _) = try await fetch(query)
        return try rule.resource(body)
    }

    private func fetch(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let address = request.url?.absoluteString else { throw CloudnError("插件地址无效") }
        _ = try RulePlugin.checked(address, host: rule.host)
        return try await RuleTransport.load(request, client: client)
    }
}

final class RuleTransport: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    static func load(_ request: URLRequest, client: URLSession) async throws -> (Data, HTTPURLResponse) {
        #if canImport(Darwin)
        let (stream, response) = try await client.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw CloudnError("插件请求失败或发生跳转") }
        var result = Data()
        for try await byte in stream {
            guard result.count < 1024 * 1024 else { stream.task.cancel(); throw CloudnError("插件响应超过 1 MiB") }
            result.append(byte)
        }
        return (result, http)
        #else
        let (data, response) = try await client.data(for: request)
        guard data.count <= 1024 * 1024, let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw CloudnError("插件响应无效") }
        return (data, http)
        #endif
    }
}
