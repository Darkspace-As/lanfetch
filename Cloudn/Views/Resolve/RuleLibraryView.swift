// SPDX-License-Identifier: AGPL-3.0-or-later
import CloudnKit
import SwiftUI
import UniformTypeIdentifiers

struct RuleLibraryView: View {
    let input: String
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
            Section {
                Button("从文件导入 .wdplugin", systemImage: "square.and.arrow.down") { choosing = true }
                    .disabled(app.rules.loadError != nil)
                if let text = app.rules.loadError ?? message { Text(text).foregroundStyle(.red) }
            } footer: {
                Text("仅支持单步 JSON 规则。版本固定，重新导入较新版本可更新。每次安装均需重新确认权限。")
            }
            .paperRow()
            RuleSourcesView { package in prepare(package, rollback: false) }
            ForEach(app.rules.entries) { entry in
                Section {
                    if let rule = try? RulePlugin(package: entry.current.archive) {
                        Toggle("启用 \(rule.name)", isOn: Binding(get: { entry.enabled }, set: { value in
                            var changed = entry
                            changed.enabled = value
                            apply { try app.rules.update(changed) }
                        }))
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
                            NavigationLink("输入链接并解析") {
                                RunRuleView(rule: rule, entry: entry, input: input)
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
                        Button("移除插件与缓存", role: .destructive) { apply { try app.rules.update(entry, remove: true) } }
                    }
                }.paperRow()
            }
        }
        .paperList().readableWidth().background(Color.paper)
        .navigationTitle("已安装与插件源").navigationBarTitleDisplayMode(.inline)
        .documentPicker(isPresented: $choosing, types: [.data]) { urls in
            guard let url = urls.first else { return }
            apply {
                let data = try ImportDataReader.read(url, limit: RuleArchive.limit + 4096)
                prepare(try RuleLibrary.Package(data: data, filename: url.lastPathComponent), rollback: false)
            }
        }
        .exportPicker(urls: $exporting) { saved in if saved { app.show("已导出插件") } }
        .sheet(item: $review) { candidate in
            NavigationStack {
                Form {
                    Section(candidate.rule.name) { details(candidate.package, candidate.rule) }
                    Text("仅向此站发起请求。授权码与登录会话限本次解析使用，下载不带登录信息。请先核实文件来源。")
                    Button(candidate.rollback ? "允许并回滚" : "允许并安装") {
                        if !candidate.rollback, let address = candidate.package.catalogAddress,
                           !app.ruleCatalog.feeds.contains(where: {
                               $0.id == address && $0.offers.contains { $0.sha256 == candidate.package.checksum }
                           }) {
                            review = nil
                            message = "来源已移除或版本已更改，请重新获取"
                            return
                        }
                        review = nil
                        apply { try app.rules.install(candidate.package, rollback: candidate.rollback) }
                    }
                }
                .paperList()
                .navigationTitle("确认插件权限")
                .toolbar { Button("取消") { review = nil } }
            }
        }
    }

    @ViewBuilder private func details(_ package: RuleLibrary.Package, _ rule: RulePlugin) -> some View {
        LabeledContent("版本", value: "\(package.id) · v\(package.version)")
        if let address = package.catalogAddress {
            Text(address == RuleCatalog.official ? "澜取固定源" : "自定义订阅")
            Text(verbatim: address).font(.caption).textSelection(.enabled)
            Text(verbatim: package.source).font(.caption).textSelection(.enabled)
        } else {
            LabeledContent("来源", value: "本地文件 · \(package.source)")
        }
        Text(rule.permissions.joined(separator: " · ")).font(.subheadline)
        if let url = rule.loginURL { Text(verbatim: url.absoluteString).font(.caption) }
        Text("SHA-256  \(package.checksum)").font(.caption.monospaced()).textSelection(.enabled)
    }

    private func prepare(_ package: RuleLibrary.Package, rollback: Bool) {
        apply { review = RuleReview(package: package, rule: try RulePlugin(package: package.archive), rollback: rollback) }
    }

    private func apply(_ action: () throws -> Void) {
        message = nil
        do { try action() } catch { message = error.localizedDescription }
    }
}

private struct RunRuleView: View {
    let rule: RulePlugin
    let entry: RuleLibrary.Entry
    @State var input: String
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var result: DownloadRequest?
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
                        let resource = try await RuleSession(rule).resolve(input: input, quality: entry.quality, code: code)
                        try Task.checkCancellation()
                        if active { result = resource }
                    } catch { if !Task.isCancelled { message = error.localizedDescription } }
                }
            }.disabled(!active || input.isEmpty || work != nil || (rule.loginURL != nil && code.isEmpty))
            if !active { Text("插件已停用或配置已变更，请返回重新选择。") }
            if let message { Text(message).foregroundStyle(.red) }
            if let result, active {
                Section("确认资源") {
                    Text(result.fileName)
                    Text(verbatim: result.url).font(.footnote).privacySensitive()
                    Button("加入前台下载") {
                        app.downloads.enqueue(result)
                        dismiss()
                        app.selectedTab = .downloads
                    }
                }
            }
        }
        .paperList().readableWidth().background(Color.paper)
        .navigationTitle(rule.name)
        .onDisappear { work?.cancel(); code = "" }
        .onChange(of: active) { _, enabled in if !enabled { work?.cancel(); result = nil } }
    }
}
