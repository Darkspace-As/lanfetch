// SPDX-License-Identifier: AGPL-3.0-or-later
import CloudnKit
import SwiftUI
import UniformTypeIdentifiers

struct RuleLibraryView: View {
    enum Page { case imports, link, sources, feed(String), installed(String) }
    let page: Page
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var checksum = ""
    @State private var operation: Task<Void, Never>?
    @State private var removing = false

    private var title: String {
        switch page {
        case .imports: return "导入插件"
        case .link: return "链接导入"
        case .sources: return "源与订阅"
        case .feed(let id): return id == RuleCatalog.official ? "澜取固定源" : "订阅详情"
        case .installed(let id): return app.rules.entries.first { $0.id == id }?.current.name ?? "插件详情"
        }
    }

    @Environment(AppModel.self) private var app
    @State private var choosing = false
    @State private var review: RuleReview?
    @State private var message: String?
    @State private var exporting: [URL] = []

    private struct RuleReview: Identifiable {
        let package: RuleLibrary.Package
        let rule: RulePlugin
        let rollback: Bool
        var id: String { package.checksum }
    }

    var body: some View {
        List {
            if let text = app.rules.loadError ?? message { Text(text).foregroundStyle(.red) }
            switch page {
            case .imports:
                Section {
                    Button { choosing = true } label: {
                        HubRow("doc", "文件导入", "选择 .wdplugin 或 .json 文件")
                    }.accessibilityIdentifier("plugins.file")
                    NavigationLink { RuleLibraryView(page: .link) } label: {
                        HubRow("link", "链接导入", "校验 HTTPS 地址和安装包")
                    }.accessibilityIdentifier("plugins.link")
                } footer: {
                    Text("支持单步 JSON 与澜取 v2 规则。安装、更新和回滚前请核对来源与权限。")
                }.paperRow().disabled(app.rules.loadError != nil)
            case .link: linkImport
            case .sources:
                RuleSourcesView { package in prepare(package, rollback: false) }
            case .feed(let id):
                RuleSourcesView(sourceID: id) { package in prepare(package, rollback: false) }
            case .installed(let id):
                if let entry = app.rules.entries.first(where: { $0.id == id }) { installed(entry) }
                else { Text("此插件已移除").foregroundStyle(.secondary) }
            }
        }
        .nativePage(title, inline: true)
        .onDisappear { operation?.cancel() }
        .documentPicker(isPresented: $choosing, types: [.data]) { urls in
            guard let url = urls.first else { return }
            apply {
                let data = try ImportDataReader.read(url, limit: RuleArchive.limit + 4096)
                do { prepare(try RuleLibrary.Package(data: data, filename: url.lastPathComponent), rollback: false) }
                catch { message = "未安装 · 文件不兼容或损坏。 " + error.localizedDescription }
            }
        }
        .exportPicker(urls: $exporting) { saved in if saved { app.show("已导出插件") } }
        .sheet(item: $review) { candidate in
            NavigationStack {
                Form {
                    Section(candidate.rule.name) { details(candidate.package, candidate.rule) }
                    Text("按上述主机分别请求接口和下载文件。授权码与登录会话限本次解析使用，下载不带登录信息。请先核实文件来源。")
                    Button(candidate.rollback ? "允许并回滚" : "允许并安装") {
                        if !candidate.rollback, let address = candidate.package.catalogAddress, !address.hasPrefix("direct:"),
                           !app.ruleCatalog.feeds.contains(where: {
                               $0.id == address && $0.offers.contains { offer in
                                   offer.id == candidate.package.id && offer.version == candidate.package.version &&
                                   offer.name == candidate.package.name && offer.url == candidate.package.source &&
                                   offer.sha256 == candidate.package.checksum
                               }
                           }) {
                            review = nil
                            message = "来源已移除或版本已更改，请重新获取"
                            return
                        }
                        review = nil
                        apply {
                            try app.rules.install(candidate.package, rollback: candidate.rollback)
                            let needsSetup = candidate.rule.loginURL != nil || !candidate.rule.qualityOptions.isEmpty
                            let status = candidate.rule.format == 1 ? "已安装 · 部分兼容，仅支持单步规则" : "安装成功 · 等待首次解析验证"
                            app.show(needsSetup ? "已安装 · 需要配置或授权" : status)
                        }
                    }
                }
                .paperList()
                .navigationTitle("确认插件权限")
                .toolbar { Button("取消") { review = nil } }
            }
        }
    }

    @ViewBuilder private var linkImport: some View {
        Section("插件直链") {
            TextField("https://…/plugin.wdplugin", text: $address, axis: .vertical)
                .accessibilityIdentifier("plugin.url")
                .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
            TextField("预期 SHA-256（可选）", text: $checksum, axis: .vertical)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
        }.disabled(operation != nil).paperRow()
        Section {
            if operation != nil {
                HStack { ProgressView(); Spacer(); Button("取消") { operation?.cancel() } }
            } else {
                Button("获取并校验") { fetch(address, digest: checksum) }
                    .disabled(address.isEmpty || app.rules.loadError != nil)
            }
        } footer: {
            Text("支持 .wdplugin 和规则 JSON。只访问填写的 HTTPS 文件地址，无凭据、不跟随跳转。若有可信的发布摘要，建议同时填写。未提供摘要时需自行比对。")
        }.paperRow()
    }

    @MainActor private func fetch(_ source: String, digest: String) {
        guard operation == nil else { return }
        message = nil
        operation = Task {
            defer { operation = nil }
            do {
                let package = try await app.ruleCatalog.obtainDirect(source, expectedSHA256: digest)
                try Task.checkCancellation()
                prepare(package, rollback: false)
            } catch { if !Task.isCancelled { message = "获取或兼容性校验失败 · " + error.localizedDescription } }
        }
    }

    @ViewBuilder private func installed(_ entry: RuleLibrary.Entry) -> some View {
        if let rule = try? RulePlugin(package: entry.current.archive) {
            Section {
                Toggle("启用 \(rule.name)", isOn: Binding(get: { entry.enabled }, set: { value in
                    var changed = entry
                    changed.enabled = value
                    apply { try app.rules.update(changed) }
                }))
                if let latest = app.downloads.items.filter({ $0.request.source == "插件 · \(entry.id)" }).max(by: { $0.createdAt < $1.createdAt }) {
                    LabeledContent("最近任务", value: latest.createdAt.formatted())
                    if let reason = latest.errorMessage { Text(reason).font(.footnote).foregroundStyle(.secondary) }
                }
                DisclosureGroup("版本、来源与权限") { details(entry.current, rule) }
                if !rule.qualityOptions.isEmpty {
                    Picker("画质", selection: Binding(get: { entry.quality }, set: { quality in
                        var changed = entry
                        changed.quality = quality
                        apply { try app.rules.update(changed) }
                    })) {
                        ForEach(rule.qualityOptions, id: \.self) { Text($0).tag($0) }
                    }
                }
                if entry.enabled {
                    NavigationLink("测试与下载") {
                        RunRuleView(rule: rule, entry: entry, input: app.homeDraft)
                    }
                }
                Button("导出当前版本") {
                    apply {
                        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(entry.id)-v\(entry.current.version).wdplugin")
                        try entry.current.archive.write(to: file, options: .atomic)
                        exporting = [file]
                    }
                }
                if let previous = entry.previous {
                    Button("回滚到 v\(previous.version)") { prepare(previous, rollback: true) }
                }
                if let address = entry.current.catalogAddress {
                    if address.hasPrefix("direct:") {
                        Button(operation == nil ? "从原链接检查更新" : "正在检查…") { fetch(entry.current.source, digest: "") }
                            .disabled(operation != nil)
                    } else {
                        NavigationLink("检查更新与选择版本") { RuleLibraryView(page: .feed(address)) }
                    }
                } else {
                    Button("选择新版本文件") { choosing = true }
                }
            }.paperRow()
            Section {
                Button("卸载插件", role: .destructive) { removing = true }
                    .confirmationDialog("卸载插件并清除本地版本？", isPresented: $removing) {
                        Button("卸载", role: .destructive) {
                            apply { try app.rules.update(entry, remove: true); dismiss() }
                        }
                    }
            }.paperRow()
        } else {
            Text("安装包校验失败，已停用相关操作。").foregroundStyle(.red)
        }
    }

    @ViewBuilder private func details(_ package: RuleLibrary.Package, _ rule: RulePlugin) -> some View {
        LabeledContent("兼容性", value: rule.format == 1 ? "部分兼容 · 单步 GET" : "澜取 v2 · JSON GET")
        LabeledContent("解析主机", value: rule.host + rule.prefix)
        LabeledContent("下载主机", value: rule.targetHost)
        if let author = rule.author { LabeledContent("作者", value: author) }
        if let license = rule.license { LabeledContent("许可", value: license) }
        LabeledContent("版本", value: "\(package.id) · v\(package.version)")
        if package.catalogAddress?.hasPrefix("direct:") == true {
            LabeledContent("来源", value: "HTTPS 直链")
            Text(verbatim: package.source).font(.caption).textSelection(.enabled)
        } else if let address = package.catalogAddress {
            Text(address == RuleCatalog.official ? "澜取固定源" : "自定义订阅")
            Text(verbatim: address == RuleCatalog.official ? RuleCatalog.snapshot : address).font(.caption).textSelection(.enabled)
            Text(verbatim: package.source).font(.caption).textSelection(.enabled)
        } else {
            LabeledContent("来源", value: "本地文件 · \(package.source)")
        }
        Text(rule.permissions.joined(separator: " · ")).font(.subheadline)
        if let url = rule.loginURL { Text(verbatim: url.absoluteString).font(.caption) }
        if let checksum = package.jsonChecksum {
            Text("原始 JSON SHA-256  \(checksum)").font(.caption.monospaced()).textSelection(.enabled)
        }
        Text("安装包 SHA-256  \(package.checksum)").font(.caption.monospaced()).textSelection(.enabled)
    }

    private func prepare(_ package: RuleLibrary.Package, rollback: Bool) {
        if case .installed(let id) = page, package.id != id { message = "文件与当前插件标识不匹配"; return }
        if !rollback, let old = app.rules.entries.first(where: { $0.id == package.id }) {
            guard old.current.catalogAddress == package.catalogAddress else { message = "不能跨来源更新已安装的插件"; return }
            guard old.current.version < package.version else { message = "已固定相同或更高版本"; return }
        }
        apply { review = RuleReview(package: package, rule: try RulePlugin(package: package.archive), rollback: rollback) }
    }

    private func apply(_ action: () throws -> Void) {
        message = nil
        do { try action() } catch { message = error.localizedDescription }
    }
}

struct RunRuleView: View {
    let rule: RulePlugin
    let entry: RuleLibrary.Entry
    @State var input: String
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var result: [DownloadPlan]?
    @State private var selection = Set<String>()
    @State private var message: String?
    @State private var work: Task<Void, Never>?

    private var active: Bool {
        app.rules.entries.contains { $0.enabled && $0.current.checksum == entry.current.checksum && $0.quality == entry.quality }
    }

    var body: some View {
        Form {
            Section(rule.host) {
                TextField("HTTPS 链接", text: $input, axis: .vertical)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .onChange(of: input) { _, _ in result = nil }
                if let login = rule.loginURL {
                    Text("授权码将提交到 \(login.absoluteString)").font(.footnote)
                    SecureField("该站点的一次性授权码", text: $code)
                }
                if !entry.quality.isEmpty { LabeledContent("画质", value: entry.quality) }
            }.disabled(work != nil)
            Button(work != nil ? "正在解析…" : (rule.loginURL == nil ? "解析" : "授权并解析")) {
                message = nil
                result = nil
                work = Task {
                    defer { work = nil; code = "" }
                    do {
                        let resource = try await app.rules.plans(entry, input: input, code: code)
                        try Task.checkCancellation()
                        if active {
                            selection = resource.count == 1 ? Set(resource.map(\.id)) : []
                            result = resource
                        }
                    } catch { if !Task.isCancelled { message = error.localizedDescription } }
                }
            }.disabled(!active || input.isEmpty || work != nil || (rule.loginURL != nil && code.isEmpty))
            if !active { Text("插件已停用或配置已变更，请返回重新选择。") }
            if let message { Text(message).foregroundStyle(.red) }
            if let result, active {
                Section("确认资源") {
                    ForEach(result) { plan in
                        Button {
                            if !selection.insert(plan.id).inserted { selection.remove(plan.id) }
                        } label: {
                            HubRow(selection.contains(plan.id) ? "checkmark.circle.fill" : "circle",
                                   plan.request.fileName, rule.targetHost)
                        }
                    }
                    Button("加入前台下载（\(selection.count)）") {
                        guard app.rules.current(entry) else { return }
                        let group = selection.count > 1 ? DownloadGroup(title: entry.current.name) : nil
                        for plan in result where selection.contains(plan.id) {
                            var request = plan.request
                            request.group = group
                            app.downloads.enqueue(request)
                        }
                        dismiss()
                        app.showTransfers()
                    }.disabled(selection.isEmpty)
                }
            }
        }
        .nativePage(rule.name, inline: true)
        .onDisappear { work?.cancel(); code = "" }
        .onChange(of: active) { _, enabled in if !enabled { work?.cancel(); result = nil } }
    }
}
