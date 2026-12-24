// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import SwiftUI
import CloudnKit
import UniformTypeIdentifiers

struct PluginHubView: View {
    @Environment(AppModel.self) private var app
    @State private var query = ""
    @State private var category = "全部"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                NavigationLink {
                    RuleLibraryView(input: app.homeDraft)
                } label: {
                    HubRow("shippingbox", "已安装与插件源", "已安装 \(app.rules.entries.count) 个 · 导入、订阅与更新")
                        .card()
                }.buttonStyle(.plain)

                switch BuiltInPlugin.catalog {
                case .success(let plugins):
                    catalog(plugins)
                case .failure(let error):
                    Text(error.localizedDescription).foregroundStyle(Color.clayInk).card(padding: 16)
                }
            }.padding(16).readableWidth()
        }
        .scrollDismissesKeyboard(.immediately)
        .background(Color.paper)
        .navigationTitle("插件")
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "搜索内置插件")
    }

    @ViewBuilder private func catalog(_ plugins: [BuiltInPlugin]) -> some View {
        let categories = ["全部"] + Set(plugins.map(\.category)).sorted()
        let matches = plugins.filter {
            (category == "全部" || $0.category == category) &&
            (query.isEmpty || "\($0.title) \($0.summary) \($0.id)".localizedCaseInsensitiveContains(query))
        }
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: "内置插件", trailing: "\(matches.count) 项 · 本地解析")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(categories, id: \.self) { name in
                        let current = name == category
                        Button { category = name } label: {
                            Text(name).font(.subheadline.weight(.medium))
                                .foregroundStyle(current ? app.settings.accentColor : Color.ink2)
                                .padding(.vertical, 8).padding(.horizontal, 15)
                                .background(current ? app.settings.accentColor.opacity(0.13) : Color.surface, in: Capsule())
                                .frame(minHeight: 44)
                        }.buttonStyle(.plain).accessibilityAddTraits(current ? .isSelected : [])
                    }
                }
            }
            if matches.isEmpty {
                ContentUnavailableView("没有匹配的插件", systemImage: "magnifyingglass",
                                       description: Text("试试其他关键词或类别"))
            } else {
                VStack(spacing: 0) {
                    ForEach(matches) { plugin in
                        if plugin.id != matches.first?.id { RowDivider(leading: 66) }
                        BuiltInRow(plugin: plugin)
                    }
                }.card()
            }
        }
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
        }.buttonStyle(.plain)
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
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(isOn: $enabled) {
                        Label("随应用内置 · v\(plugin.version)", systemImage: plugin.symbol)
                            .font(.subheadline.weight(.medium)).foregroundStyle(Color.ink)
                    }
                    Text(plugin.summary).foregroundStyle(Color.ink)
                    Text("只在本机解析。仅接受无参数的公开 HTTPS 文件地址。下载不携带账号凭据，不跟随跳转。")
                        .font(.footnote).foregroundStyle(Color.ink2)
                }.card(padding: 16)
                if enabled {
                    editor
                    if let message { Text(message).foregroundStyle(Color.clayInk).font(.callout) }
                    if let selection { results(selection) }
                }
            }.padding(16).readableWidth()
        }
        .background(Color.paper)
        .navigationTitle(plugin.title).navigationBarTitleDisplayMode(.inline)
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
                    app.selectedTab = .downloads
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
                }
            }
            TextField("在此粘贴，或点「填入」选择文件与示例", text: $input, axis: .vertical)
                .focused($typing).lineLimit(4...8).font(.callout).autocorrectionDisabled()
                .textInputAutocapitalization(.never).privacySensitive()
                .padding(12).background(Color.fillMuted, in: RoundedRectangle(cornerRadius: 12))
            Button(action: parse) {
                Text(parsing ? "正在解析…" : "本地解析").frame(maxWidth: .infinity)
            }.buttonStyle(PillButtonStyle()).disabled(input.isEmpty || parsing)
        }.card(padding: 16)
    }

    @ViewBuilder private func results(_ result: BuiltInPlugin.Selection) -> some View {
        HStack {
            Text("找到 \(result.files.count) 个文件").font(.headline).foregroundStyle(Color.ink)
            Spacer()
            Button(selected.count == result.files.count ? "取消全选" : "全选") {
                selected = selected.count == result.files.count ? [] : Set(result.files.map(\.url))
            }.frame(minHeight: 44)
        }
        if result.rejected > 0 {
            Text("已排除 \(result.rejected) 个不符合条件的地址").font(.footnote).foregroundStyle(Color.ink2)
        }
        LazyVStack(spacing: 10) {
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
                    }.card(padding: 15)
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
