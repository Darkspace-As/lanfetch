// SPDX-License-Identifier: AGPL-3.0-or-later
import SwiftUI
import CloudnKit

struct RuleSourcesView: View {
    @Environment(AppModel.self) private var app
    var sourceID: String? = nil
    let review: (RuleLibrary.Package) -> Void
    @State private var address = ""
    @State private var message: String?
    @State private var progress: String?
    @State private var operation: Task<Void, Never>?
    @State private var reset = false
    @State private var summary: String?

    var body: some View {
        Group {
            if let error = app.ruleCatalog.loadError {
                Text(error).foregroundStyle(.red)
                Button("重置来源缓存", role: .destructive) { reset = true }
            } else if let sourceID {
                if let source = app.ruleCatalog.feeds.first(where: { $0.id == sourceID }) {
                    Section { feed(source) }.paperRow()
                } else { Text("订阅已移除，已安装的版本仍保留。") }
            } else {
                Section("订阅") {
                    Button("检查全部订阅更新", systemImage: "arrow.triangle.2.circlepath") { refreshAll() }
                        .disabled(operation != nil)
                    if let summary { Text(summary).font(.footnote).foregroundStyle(.secondary) }
                    ForEach(app.ruleCatalog.feeds) { source in
                        NavigationLink {
                            RuleLibraryView(page: .feed(source.id))
                        } label: {
                            let count = Set(source.offers.map(\.id)).count
                            let updates = source.updates(for: app.rules.entries).count
                            let status = source.date.map { "\(count) 个候选源 · \($0.formatted(date: .abbreviated, time: .shortened))" } ?? (source.isOfficial ? "随应用提供 · \(count) 个候选源" : "尚未刷新")
                            HubRow(source.isOfficial ? "checkmark.seal" : "globe",
                                   source.isOfficial ? "澜取固定源" : (URL(string: source.id)?.host ?? "用户订阅"),
                                   updates > 0 ? "\(updates) 个可更新 · " + status : status)
                        }.accessibilityIdentifier(source.isOfficial ? "sources.official" : "sources.custom")
                    }
                }.paperRow()
                Section {
                    TextField("自定义 HTTPS 清单地址", text: $address, axis: .vertical)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("添加自定义订阅") {
                        apply { try app.ruleCatalog.add(address); address = "" }
                    }.disabled(address.isEmpty || operation != nil)
                } header: {
                    Text("添加订阅")
                } footer: {
                    Text("只在手动刷新时请求清单。选择版本后获取安装包，更新前会再次审阅权限。移除订阅会保留已安装的插件。")
                }.paperRow()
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
        }
        .buttonStyle(.borderless)
        .confirmationDialog("移除所有订阅与清单缓存？", isPresented: $reset) {
            Button("重置来源", role: .destructive) { apply { try app.ruleCatalog.reset() } }
        }
        .onDisappear { operation?.cancel() }
    }

    @ViewBuilder private func feed(_ source: RuleCatalog.Feed) -> some View {
        Group {
            DisclosureGroup("技术信息") {
                Text(verbatim: source.isOfficial ? RuleCatalog.snapshot : source.id).font(.footnote).textSelection(.enabled)
            }
            if let date = source.date {
                Text("缓存于 \(date.formatted()) · \(source.offers.count) 个版本")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            AdaptiveStack(spacing: 8) {
                Button("刷新并检查更新") {
                    start("读取清单") { try await app.ruleCatalog.refresh(source.id) }
                }
                Spacer()
                if !source.isOfficial {
                    Button("移除订阅", role: .destructive) { apply { try app.ruleCatalog.remove(source.id) } }
                }
            }
            let updates = source.updates(for: app.rules.entries)
            if !updates.isEmpty {
                Text("\(updates.count) 个更新待审阅").font(.subheadline).foregroundStyle(.tint)
            }
            ForEach(source.offers, id: \.versionID) { item in
                DisclosureGroup {
                    offer(item, source: source)
                } label: {
                    LabeledContent(item.name, value: updates.contains(item) ? "更新至 v\(item.version)" : "v\(item.version)")
                }
            }
        }
        .disabled(operation != nil)
    }

    private func offer(_ item: RuleCatalog.Offer, source: RuleCatalog.Feed) -> some View {
        let installed = app.rules.entries.first { $0.id == item.id }
        return VStack(alignment: .leading, spacing: 5) {
            Text("\(item.author) · \(item.license)").font(.caption)
            DisclosureGroup("技术信息") {
                Text(verbatim: item.id).font(.caption.monospaced()).textSelection(.enabled)
                Text(verbatim: item.url).font(.caption).textSelection(.enabled)
                Text(verbatim: item.sha256).font(.caption.monospaced()).textSelection(.enabled)
            }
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

    @MainActor private func refreshAll() {
        summary = nil
        let feeds = app.ruleCatalog.feeds
        start("读取清单") {
            var failures: [String] = []
            for (i, feed) in feeds.enumerated() {
                try Task.checkCancellation()
                progress = "检查订阅 \(i + 1)/\(feeds.count)"
                do { try await app.ruleCatalog.refresh(feed.id) }
                catch {
                    try Task.checkCancellation()
                    let name = feed.isOfficial ? "澜取固定源" : (URL(string: feed.id)?.host ?? "订阅")
                    failures.append(name + " · " + error.localizedDescription)
                }
            }
            let count = app.ruleCatalog.feeds.reduce(0) { $0 + $1.updates(for: app.rules.entries).count }
            summary = "成功刷新 \(feeds.count - failures.count)/\(feeds.count) · 当前清单有 \(count) 个更新"
            if !failures.isEmpty { message = failures.joined(separator: "\n") + "\n失败的订阅已保留原缓存。" }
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
