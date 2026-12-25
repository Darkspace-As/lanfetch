// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import SwiftUI
import CloudnKit

enum NativeSource: Identifiable, Hashable {
    case drive(SharePlatform), video(VideoPlatform), github, magnet, http

    static let catalog: [Self] = {
        let first: [Self] = [.drive(.pan115), .drive(.webdav), .github, .magnet,
                              .drive(.quark), .drive(.baidu), .drive(.aliyun), .drive(.xunlei),
                              .video(.douyin), .video(.xiaohongshu), .video(.bilibili), .video(.kuaishou)]
        let all = SharePlatform.allCases.filter(\.isResolvable).map(Self.drive)
            + VideoPlatform.available.map(Self.video) + [.http]
        return first + all.filter { !first.contains($0) }
    }()

    static func accounts(drives: Bool) -> [AccountKind] {
        // Preserve login-only entries and the user's existing account ordering.
        let kinds = Set(catalog.compactMap(\.account))
        return AccountKind.allCases.filter { $0.isDrive == drives && kinds.contains($0) }
            + AccountKind.allCases.filter { $0.isDrive == drives && !kinds.contains($0) }
    }

    static func ordered(_ saved: String) -> [Self] {
        var rest = catalog
        let pinned = saved.split(separator: ",").compactMap { key -> Self? in
            guard let index = rest.firstIndex(where: { $0.id == String(key) }) else { return nil }
            return rest.remove(at: index)
        }
        return pinned + rest
    }

    var id: String {
        switch self {
        case .drive(let d): "drive." + d.rawValue
        case .video(let v): "video." + v.rawValue
        case .github: "github"
        case .magnet: "magnet"
        case .http: "http"
        }
    }

    var name: String {
        switch self {
        case .drive(let d): d.displayName
        case .video(let v): v.displayName
        case .github: "GitHub"
        case .magnet: "磁力链接"
        case .http: "文件直链"
        }
    }

    var account: AccountKind? {
        switch self {
        case .drive(let d): d.accountKind
        case .video(let v): v.accountKind
        default: nil
        }
    }

    var mark: PlatformMark? {
        switch self {
        case .drive(let d): .share(d)
        case .video(let v): .video(v)
        case .github: .github
        case .magnet: .magnet
        case .http: nil
        }
    }

    var summary: String {
        switch self {
        case .drive(.webdav): "配置账号后，粘贴服务目录内的文件或文件夹地址"
        case .drive(.pan115): "分享链接与访问码，下载时可能要求登录"
        case .video(.xiaohongshu): "分享笔记与图集，请保留完整链接和登录状态"
        case .drive(.uc): "分享与个人盘，部分路径受限"
        case .drive: "分享链接与提取码"
        case .video: "作品链接，按实际响应提供资源"
        case .github: "仓库、Release 附件与原始文件"
        case .magnet: "获取元数据并选择文件"
        case .http: "HTTP、HTTPS 与 HLS"
        }
    }

    @MainActor func health(_ app: AppModel) -> String {
        if let account, app.accounts.isExpired(account) { return "需要登录" }
        switch self {
        case .drive(.webdav) where !app.accounts.isLoggedIn(.webdav): return "需要登录"
        case .video(.xiaohongshu) where !app.accounts.isLoggedIn(.xiaohongshu): return "需要登录"
        case .video(.douyin), .video(.bilibili): return "单作品已测"
        case .drive(.webdav): return "本机服务已测"
        case .github, .drive(.uc), .drive(.pan115), .magnet: return "部分支持"
        case .http: return "已验证 · 本机样例"
        default: return "待验证"
        }
    }

    @ViewBuilder func icon(_ size: CGFloat) -> some View {
        if let mark { PlatformTile(mark: mark, size: size) }
        else { Image(systemName: "link").foregroundStyle(.tint).frame(width: size, height: size) }
    }

    static func forInput(_ input: DetectedInput) -> Self {
        switch input {
        case .share(let share): .drive(share.platform)
        case .video(let link): .video(link.platform)
        case .magnet: .magnet
        case .github: .github
        case .direct: .http
        }
    }
}

struct SourceDirectory: View {
    @Environment(AppModel.self) private var app
    @AppStorage("sources.order") private var order = ""
    @AppStorage("sources.disabled") private var disabled = ""
    @State private var query = ""
    private var rows: [NativeSource] {
        NativeSource.ordered(order).filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
    }
    var body: some View {
        List {
            ForEach(rows) { source in
                NavigationLink { SourceDetail(source: source) } label: {
                    HStack(spacing: 12) {
                        source.icon(36)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(source.name)
                            Text(disabled.split(separator: ",").contains(Substring(source.id)) ? "已停用" : source.health(app))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }.frame(minHeight: 44)
                }
            }
            .onMove { indices, destination in
                var list = rows
                list.move(fromOffsets: indices, toOffset: destination)
                order = list.map(\.id).joined(separator: ",")
            }.moveDisabled(!query.isEmpty)
            if !app.rules.entries.isEmpty {
                Section("外部安装") {
                    ForEach(app.rules.entries.filter { query.isEmpty || $0.current.name.localizedCaseInsensitiveContains(query) }) { entry in
                        NavigationLink(entry.current.name) { RuleLibraryView(page: .installed(entry.id)) }
                    }
                }
            }
        }.nativePage("全部来源", inline: true)
            .searchable(text: $query, prompt: "搜索来源")
            .toolbar { EditButton().disabled(!query.isEmpty) }
    }
}

struct SourceDetail: View {
    let source: NativeSource
    @Environment(AppModel.self) private var app
    @AppStorage("sources.disabled") private var disabled = ""
    @State private var text = ""
    @State private var login: AccountKind?
    @State private var error: String?

    private var enabled: Binding<Bool> {
        Binding {
            !disabled.split(separator: ",").contains(Substring(source.id))
        } set: { on in
            var ids = Set(disabled.split(separator: ",").map(String.init))
            if on { ids.remove(source.id) } else { ids.insert(source.id) }
            disabled = ids.sorted().joined(separator: ",")
        }
    }

    var body: some View {
        Form {
            Section {
                HStack { source.icon(40); Text(source.summary) }
                LabeledContent("状态", value: source.health(app))
                if let last = app.downloads.items.filter({ $0.request.source == source.name ||
                    (source == .http && $0.request.source == "直链") }).max(by: { $0.createdAt < $1.createdAt }) {
                    LabeledContent("最近任务", value: last.createdAt.formatted())
                    if let failure = last.errorMessage { Text(failure).font(.footnote).foregroundStyle(.secondary) }
                }
                Toggle("首页展示与自动识别", isOn: enabled)
            }
            Section("试用来源") {
                TextField("输入链接或分享文字", text: $text, axis: .vertical)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("解析下载") {
                    let dav = WebDAVCredential.explicitAddress(text) != nil ||
                        (app.accounts.accounts[.webdav].flatMap { WebDAVCredential.parse($0.cookie) }?
                            .pastedPath(ShareLinkParser.firstURL(in: text) ?? "") != nil)
                    let matched: NativeSource? = dav ? .drive(.webdav) : DetectedInput.detect(text).map(NativeSource.forInput)
                    guard matched == source else {
                        error = "输入与当前来源不匹配，请核对地址"; return
                    }
                    app.homeRouteID = UUID()
                    app.pendingInput = text
                    app.selectedTab = .resolve
                }.disabled(!enabled.wrappedValue || text.isEmpty)
                if let error { Text(error).foregroundStyle(.red) }
            }
            if let kind = source.account {
                Section("账号与授权") {
                    if !app.accounts.isLoggedIn(kind) || app.accounts.isExpired(kind) {
                        Button("登录\(source.name)") { login = kind }
                    }
                    if case .drive(let platform) = source, app.accounts.isLoggedIn(kind), app.resolvers.manager(for: platform) != nil {
                        Button("浏览个人文件") { app.showFiles(.cloud, drive: platform) }
                    }
                    Button("管理平台账号") { app.showPlatforms(kind.isDrive ? .drives : .videos) }
                }
            }
            Section("技术信息") {
                LabeledContent("来源", value: "随应用提供 · \(AppModel.currentVersion)")
                LabeledContent("标识", value: source.id)
                Text("原生适配随应用更新。状态仅代表已记录的验证范围，不会在启动时巡检。").font(.footnote)
            }
        }.nativePage(source.name, inline: true)
            .sheet(item: $login) { LoginSheet(kind: $0) }
    }
}
