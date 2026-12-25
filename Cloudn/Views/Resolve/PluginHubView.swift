// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import SwiftUI
import CloudnKit
import UniformTypeIdentifiers

struct PluginHubView: View {
    @Environment(AppModel.self) private var app
    #if DEBUG
    @State private var capture = false
    #endif
    @State private var creating = false
    @State private var ordering = false
    @AppStorage("sources.order") private var order = ""
    @AppStorage("sources.disabled") private var disabled = ""
    var body: some View {
        List {
            Section {
                NavigationLink { RuleLibraryView(page: .imports) } label: {
                    HubRow("square.and.arrow.down", "导入插件")
                }.accessibilityIdentifier("plugins.import")
                NavigationLink { RuleLibraryView(page: .sources) } label: {
                    HubRow("dot.radiowaves.left.and.right", "源与订阅")
                }.accessibilityIdentifier("plugins.sources")
                NavigationLink { BuiltInCatalogView() } label: {
                    HubRow("shippingbox", "内置工具", "文本与文件提取")
                }.accessibilityIdentifier("plugins.builtin")
            }.paperRow()
            if let error = app.rules.loadError { Text(error).foregroundStyle(.red) }
            if let warning = app.rules.bundledError { Text(warning).foregroundStyle(.red) }
            if !app.rules.entries.isEmpty {
                Section("规则下载源") {
                    ForEach(app.rules.entries) { entry in
                        NavigationLink { RuleLibraryView(page: .installed(entry.id)) } label: {
                            let kind = entry.current.bundled ? "内置" : "外部安装"
                            HubRow(entry.current.bundled ? "shippingbox" : "puzzlepiece.extension", entry.current.name,
                                   "\(kind) · v\(entry.current.version) · \(state(entry))")
                        }
                    }
                }.paperRow()
            }
            Section("下载源 · 随应用提供") {
                ForEach(NativeSource.ordered(order)) { source in
                    NavigationLink { SourceDetail(source: source) } label: {
                        HStack(spacing: 12) {
                            source.icon(36)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(source.name)
                                Text(source.summary).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(disabled.split(separator: ",").contains(Substring(source.id)) ? "已停用" : source.health(app))
                                .font(.caption).foregroundStyle(.secondary)
                        }.frame(minHeight: 44)
                    }
                }
            }.paperRow()
        }
        .nativePage("插件")
        #if DEBUG
        .navigationDestination(isPresented: $capture) {
            switch ScreenshotMode.screen {
            case .installed: RuleLibraryView(page: .installed("npm-tarball"))
            case .imports: RuleLibraryView(page: .imports)
            case .pluginLink: RuleLibraryView(page: .link)
            case .subscription: RuleLibraryView(page: .sources)
            case .channel: RuleLibraryView(page: .feed(RuleCatalog.official))
            case .creator: SourceCreator()
            case .tools: BuiltInCatalogView()
            case .sourceDetail: SourceDetail(source: .drive(.pan115))
            default: EmptyView()
            }
        }
        .task {
            if let screen = ScreenshotMode.screen, [.imports, .pluginLink, .subscription, .channel, .installed, .creator, .tools, .sourceDetail].contains(screen) {
                capture = true
            }
        }
        #endif
        .navigationDestination(isPresented: $creating) { SourceCreator() }
        .navigationDestination(isPresented: $ordering) { SourceDirectory() }
        .toolbar {
            Menu("高级", systemImage: "ellipsis.circle") {
                Button("创建源") { creating = true }
                Button("显示与排序") { ordering = true }
            }
        }
    }

    private func state(_ entry: RuleLibrary.Entry) -> String {
        guard entry.enabled else { return "已停用" }
        guard let rule = try? RulePlugin(package: entry.current.archive) else { return "暂不可用" }
        if rule.loginURL != nil { return "需要登录" }
        if app.ruleCatalog.feeds.contains(where: { !$0.updates(for: [entry]).isEmpty }) { return "有可用更新" }
        return "已启用"
    }
}

struct BuiltInCatalogView: View {
    @State private var query = ""

    var body: some View {
        List {
            switch BuiltInPlugin.catalog {
            case .failure(let error):
                Text(error.localizedDescription).foregroundStyle(.red)
            case .success(let plugins):
                let matches = plugins.filter {
                    query.isEmpty || "\($0.category) \($0.title) \($0.summary) \($0.id)".localizedCaseInsensitiveContains(query)
                }
                if matches.isEmpty { ContentUnavailableView.search(text: query) }
                ForEach(Set(matches.map(\.category)).sorted(), id: \.self) { name in
                    Section(name) {
                        ForEach(matches.filter { $0.category == name }) { BuiltInRow(plugin: $0) }
                    }.paperRow()
                }
            }
        }
        .nativePage("内置工具", inline: true)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索文本与文件提取工具")
    }
}

private struct BuiltInRow: View {
    let plugin: BuiltInPlugin
    @AppStorage private var enabled: Bool

    init(plugin: BuiltInPlugin) {
        self.plugin = plugin
        _enabled = AppStorage(wrappedValue: true, "plugin.builtin.\(plugin.id).enabled")
    }

    var body: some View {
        NavigationLink {
            BuiltInRunView(plugin: plugin, enabled: $enabled)
        } label: {
            HubRow(plugin.symbol, plugin.title, enabled ? plugin.summary : "已停用 · 点此管理")
        }.accessibilityIdentifier("builtin." + plugin.id)
    }
}

private struct BuiltInRunView: View {
    let plugin: BuiltInPlugin
    @Binding var enabled: Bool
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var picking = false
    @State private var selection: BuiltInPlugin.Selection?
    @State private var selected = Set<String>()
    @State private var message: String?
    @State private var parsing = false
    @State private var revision = UUID()
    @FocusState private var typing: Bool

    var body: some View {
        Form {
            Section {
                Toggle("启用插件", isOn: $enabled)
                LabeledContent("来源", value: "随应用内置 · v\(plugin.version)")
                Text(plugin.summary)
            } footer: {
                Text("本地解析公开 HTTPS 文件地址。不携带登录凭据，不跟随跳转，不支持带参数的地址。")
            }.paperRow()
            if enabled {
                Section { editor }.paperRow()
                if let message { Text(message).foregroundStyle(Color.clayInk).font(.callout) }
                if let selection { results(selection) }
            }
        }
        .nativePage(plugin.title, inline: true)
        .scrollDismissesKeyboard(.immediately)
        .onChange(of: enabled) { _, _ in invalidate() }
        .onChange(of: input) { _, _ in invalidate() }
        .onDisappear { invalidate() }
        .documentPicker(isPresented: $picking, types: [.data]) { urls in
            guard let url = urls.first else { return }
            invalidate()
            do {
                let data = try ImportDataReader.read(url, limit: BuiltInPlugin.byteLimit)
                guard let text = String(data: data, encoding: .utf8), !text.contains("\0") else {
                    throw CloudnError("请选择 UTF-8 文本文件")
                }
                input = text
            } catch { message = error.localizedDescription }
        }
        .safeAreaInset(edge: .bottom) {
            if enabled, selection != nil {
                Button {
                    guard let selection, enabled else { return }
                    for file in selection.files where selected.contains(file.url) { app.downloads.enqueue(file) }
                    dismiss()
                    app.showTransfers()
                } label: {
                    Text("加入前台下载（\(selected.count)）").frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle()).disabled(selected.isEmpty)
                .padding(.horizontal, 16).padding(.vertical, 8).readableWidth().bottomBarBackdrop()
            }
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("待解析内容").font(.headline).foregroundStyle(Color.ink)
                Spacer()
                Menu {
                    Button("选择 UTF-8 文件", systemImage: "doc") { picking = true }
                    Button("使用首页输入", systemImage: "house") { input = app.homeDraft }.disabled(app.homeDraft.isEmpty)
                    Button("填入示例", systemImage: "text.quote") { input = plugin.example }
                    Button("清空", systemImage: "trash", role: .destructive) { input = "" }.disabled(input.isEmpty)
                } label: {
                    Label("填入", systemImage: "plus.circle").frame(minHeight: 44)
                }.buttonStyle(.borderless).accessibilityIdentifier("builtin.fill")
            }
            TextField("在此粘贴，或点「填入」选择文件与示例", text: $input, axis: .vertical)
                .focused($typing).lineLimit(4...8).font(.callout).autocorrectionDisabled()
                .textInputAutocapitalization(.never).privacySensitive()
                .padding(12).background(Color.fillMuted, in: RoundedRectangle(cornerRadius: 12))
            Button(action: parse) {
                Text(parsing ? "正在解析…" : "本地解析").frame(maxWidth: .infinity)
            }.buttonStyle(.borderedProminent).disabled(input.isEmpty || parsing).accessibilityIdentifier("builtin.run")
        }
    }

    @ViewBuilder private func results(_ result: BuiltInPlugin.Selection) -> some View {
        HStack {
            Text("找到 \(result.files.count) 个文件").font(.headline).foregroundStyle(Color.ink).accessibilityIdentifier("builtin.results")
            Spacer()
            Button(selected.count == result.files.count ? "取消全选" : "全选") {
                selected = selected.count == result.files.count ? [] : Set(result.files.map(\.url))
            }.frame(minHeight: 44)
        }
        if result.rejected > 0 {
            Text("已排除 \(result.rejected) 个不符合条件的地址").font(.footnote).foregroundStyle(Color.ink2)
        }
        Section {
            ForEach(result.files, id: \.url) { file in
                Button {
                    if !selected.insert(file.url).inserted { selected.remove(file.url) }
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        SelectMark(on: selected.contains(file.url), size: 22)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(file.fileName).font(.body.weight(.medium)).foregroundStyle(Color.ink)
                            Text(verbatim: file.url).font(.footnote).foregroundStyle(Color.ink2).privacySensitive()
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.padding(.vertical, 4)
                }.buttonStyle(.plain).accessibilityAddTraits(selected.contains(file.url) ? .isSelected : [])
            }
        }
    }

    private func invalidate() {
        revision = UUID()
        parsing = false
        selected.removeAll()
        selection = nil
        message = nil
    }

    private func parse() {
        typing = false
        invalidate()
        parsing = true
        let ticket = revision
        let text = input
        let rule = plugin
        Task {
            let result = await Task.detached(priority: .userInitiated) { Result { try rule.parse(text) } }.value
            guard ticket == revision, enabled, text == input else { return }
            parsing = false
            switch result {
            case .success(let files): selection = files
            case .failure(let error): message = error.localizedDescription
            }
        }
    }
}
