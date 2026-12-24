// SPDX-License-Identifier: AGPL-3.0-or-later
import SwiftUI
import CloudnKit

struct RuleSourcesView: View {
    @Environment(AppModel.self) private var app
    let review: (RuleLibrary.Package) -> Void
    @State private var expanded = false
    @State private var address = ""
    @State private var message: String?
    @State private var progress: String?
    @State private var operation: Task<Void, Never>?
    @State private var reset = false

    var body: some View {
        Section {
            DisclosureGroup("插件源与订阅", isExpanded: $expanded) {
                if let error = app.ruleCatalog.loadError {
                    Text(error).foregroundStyle(.red)
                    Button("重置来源缓存", role: .destructive) { reset = true }
                } else {
                    ForEach(app.ruleCatalog.feeds) { source in
                        feed(source)
                    }
                    TextField("自定义 HTTPS 清单地址", text: $address, axis: .vertical)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("添加自定义订阅") {
                        apply {
                            try app.ruleCatalog.add(address)
                            address = ""
                        }
                    }.disabled(address.isEmpty || operation != nil)
                }
                if let progress {
                    HStack {
                        ProgressView()
                        Text(progress)
                        Spacer()
                        Button("取消") { operation?.cancel() }
                    }
                }
                if let message { Text(message).font(.footnote).foregroundStyle(.red) }
                Text("添加时不联网。手动刷新只缓存清单，选择版本后才取包。安装与更新均需再次审阅权限。移除订阅后已安装的规则仍保留。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .paperRow()
        .buttonStyle(.borderless)
        .confirmationDialog("移除所有订阅与清单缓存？", isPresented: $reset) {
            Button("重置来源", role: .destructive) { apply { try app.ruleCatalog.reset() } }
        }
        .onDisappear { operation?.cancel() }
    }

    private func feed(_ source: RuleCatalog.Feed) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(source.isOfficial ? "澜取固定源" : "用户订阅").font(.headline)
            Text(verbatim: source.id).font(.caption).textSelection(.enabled)
            if let date = source.date {
                Text("缓存于 \(date.formatted()) · \(source.offers.count) 个版本")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            HStack {
                Button("刷新清单") {
                    start("读取清单") { try await app.ruleCatalog.refresh(source.id) }
                }
                Spacer()
                if !source.isOfficial {
                    Button("移除订阅", role: .destructive) { apply { try app.ruleCatalog.remove(source.id) } }
                }
            }
            ForEach(source.offers) { item in
                offer(item, source: source)
            }
        }
        .disabled(operation != nil)
    }

    private func offer(_ item: RuleCatalog.Offer, source: RuleCatalog.Feed) -> some View {
        let installed = app.rules.entries.first { $0.id == item.id }
        return VStack(alignment: .leading, spacing: 5) {
            Divider()
            Text("\(item.name) · v\(item.version)").font(.subheadline.bold())
            Text("\(item.author) · \(item.license)").font(.caption)
            Text(verbatim: item.url).font(.caption).textSelection(.enabled)
            Text(verbatim: item.sha256).font(.caption.monospaced()).textSelection(.enabled)
            if let installed, installed.current.catalogAddress != source.id {
                Text("同名规则已从其他来源安装，不允许跨来源更新。").font(.footnote)
            } else if let installed, installed.current.version >= item.version {
                Text(installed.current.checksum == item.sha256 ? "已固定此版本" : "已固定其他内容或较高版本，保留现有规则")
                    .font(.footnote)
            } else {
                Button(installed == nil ? "获取并审阅" : "审阅更新") {
                    start("校验安装包") {
                        let package = try await app.ruleCatalog.obtain(item, from: source.id)
                        try Task.checkCancellation()
                        review(package)
                    }
                }.disabled(app.rules.loadError != nil)
            }
        }
    }

    private func apply(_ body: () throws -> Void) {
        message = nil
        do { try body() } catch { message = error.localizedDescription }
    }

    @MainActor private func start(_ description: String, _ action: @escaping @MainActor () async throws -> Void) {
        guard operation == nil else { return }
        progress = description
        message = nil
        operation = Task { @MainActor in
            defer { progress = nil; operation = nil }
            do { try await action() }
            catch {
                if !Task.isCancelled { message = "\(error.localizedDescription) 已保留上次通过检查的缓存。" }
            }
        }
    }
}
