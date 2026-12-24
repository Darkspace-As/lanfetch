// SPDX-License-Identifier: AGPL-3.0-or-later
import SwiftUI
import CloudnKit

/// Documents 是最终文件的发布位置。工作目录、备份与授权链接不在这里展示。
struct LocalFilesView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        NavigationStack {
            LocalFolder(directory: app.downloads.engine.downloadsDirectory, title: "文件")
                .navigationDestination(for: URL.self) { folder in
                    LocalFolder(directory: folder, title: folder.lastPathComponent)
                }
        }
    }
}

private struct LocalEntry: Identifiable, Sendable {
    let url: URL
    let folder: Bool
    let size: Int64
    var id: URL { url }

    static func list(_ directory: URL) throws -> [Self] {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        let urls = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys),
                                                               options: [.skipsHiddenFiles])
        return urls.compactMap { url -> Self? in
            guard let info = try? url.resourceValues(forKeys: keys), info.isSymbolicLink != true,
                  info.isRegularFile == true || info.isDirectory == true else { return nil }
            return Self(url: url, folder: info.isDirectory == true, size: Int64(info.fileSize ?? 0))
        }.sorted {
            if $0.folder != $1.folder { return $0.folder }
            return $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent) == .orderedAscending
        }
    }
}

private struct LocalFolder: View {
    let directory: URL
    let title: String
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var phase
    @State private var entries: [LocalEntry] = []
    @State private var preview: LocalEntry?
    @State private var exporting: [URL] = []
    @State private var query = ""
    @State private var errorText: String?
    @State private var loaded = false
    @State private var revision = UUID()
    private var matches: [LocalEntry] {
        entries.filter { query.isEmpty || $0.url.lastPathComponent.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        List {
            ForEach(matches) { entry in
                if entry.folder {
                    NavigationLink(value: entry.url) { label(entry) }
                } else {
                    Button { preview = entry } label: { label(entry) }
                        .foregroundStyle(.primary)
                        .contextMenu {
                            Button("导出副本", systemImage: "square.and.arrow.up") { exporting = [entry.url] }
                            ShareLink(item: entry.url)
                        }
                        .draggable(entry.url)
                        .accessibilityAction(named: "导出副本") { exporting = [entry.url] }
                }
            }
        }
        .overlay {
            if let errorText {
                ContentUnavailableView("读取失败", systemImage: "exclamationmark.triangle", description: Text(errorText))
            } else if !loaded {
                ProgressView()
            } else if matches.isEmpty {
                if query.isEmpty {
                    ContentUnavailableView("文件夹为空", systemImage: "folder",
                        description: Text("本机下载保存在这里。已移到外部目录的文件可从任务记录或系统「文件」访问。"))
                } else {
                    ContentUnavailableView.search(text: query)
                }
            }
        }
        .searchable(text: $query, prompt: "搜索此文件夹")
        .navigationTitle(title)
        .toolbar {
            Button("刷新", systemImage: "arrow.clockwise") { revision = UUID() }
                .keyboardShortcut("r", modifiers: .command)
        }
        .refreshable { await refresh() }
        .task(id: revision) { await refresh() }
        .onChange(of: phase) { _, value in if value == .active { revision = UUID() } }
        .onChange(of: app.downloads.items.filter { $0.status == .completed }.map(\.id)) { _, _ in revision = UUID() }
        .fullScreenCover(item: $preview) { file in FilePreviewView(url: file.url) }
        .exportPicker(urls: $exporting) { done in if done { app.show("已导出副本") } }
    }

    private func label(_ entry: LocalEntry) -> some View {
        Label {
            VStack(alignment: .leading) {
                Text(entry.url.lastPathComponent).lineLimit(3)
                if !entry.folder { Text(ByteFormat.string(entry.size)).font(.caption).foregroundStyle(.secondary) }
            }
        } icon: {
            Image(systemName: entry.folder ? "folder" : "doc").foregroundStyle(.tint)
        }
    }

    private func refresh() async {
        let location = directory
        let version = revision
        do {
            let result = try await Task.detached(priority: .userInitiated) { try LocalEntry.list(location) }.value
            guard !Task.isCancelled, revision == version else { return }
            entries = result
            errorText = nil
        } catch {
            guard !Task.isCancelled, revision == version else { return }
            entries = []
            errorText = error.localizedDescription
        }
        loaded = true
    }
}
