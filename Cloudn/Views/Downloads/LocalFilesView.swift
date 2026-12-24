// SPDX-License-Identifier: AGPL-3.0-or-later
import SwiftUI
import CloudnKit

enum FileLocation: String, CaseIterable { case local = "本机", cloud = "网盘" }

enum FileOrder: String, CaseIterable {
    case name = "文件名称", size = "文件大小"

    func before(_ a: String, _ bytesA: Int64, _ b: String, _ bytesB: Int64, ascending: Bool) -> Bool {
        if self == .size && bytesA != bytesB { return ascending ? bytesA < bytesB : bytesA > bytesB }
        return a.localizedStandardCompare(b) == (ascending ? .orderedAscending : .orderedDescending)
    }
}

struct FileOrderMenu: View {
    @AppStorage("files.order") private var order: FileOrder = .name
    @AppStorage("files.ascending") private var ascending = true
    var body: some View {
        Menu {
            Picker("排序依据", selection: $order) {
                ForEach(FileOrder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Picker("顺序", selection: $ascending) {
                Label("升序", systemImage: "arrow.up").tag(true)
                Label("降序", systemImage: "arrow.down").tag(false)
            }
        } label: { Label("文件排序", systemImage: "arrow.up.arrow.down") }
    }
}

private struct FileLocationPicker: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Picker("文件位置", selection: Bindable(app).fileLocation) {
            ForEach(FileLocation.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.segmented).accessibilityIdentifier("files.mode")
            .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
    }
}

/// In compact layouts the first path element represents the destination under More.
/// Subfolders use the same typed path in both horizontal size classes.
enum LibraryRoute: Hashable {
    case files, settings, folder(URL), drive(SharePlatform)
}

struct LibraryNavigation<Settings: View>: View {
    @Environment(AppModel.self) private var app
    let compact: Bool
    @ViewBuilder var settings: Settings

    private var path: Binding<[LibraryRoute]> {
        if !compact { return Bindable(app).filePath }
        return Binding {
            switch app.selectedTab {
            case .settings: return [.settings]
            case .files: return [.files] + app.filePath
            default: return []
            }
        } set: { next in
            // An inactive tab can receive a late pop while the system is changing layouts.
            guard [AppTab.more, .files, .settings].contains(app.selectedTab) else { return }
            switch next.first {
            case .files:
                app.filePath = Array(next.dropFirst())
                app.selectedTab = .files
            case .settings:
                app.selectedTab = .settings
            case nil:
                if app.selectedTab == .files { app.filePath.removeAll() }
                app.selectedTab = .more
            default: break
            }
        }
    }

    var body: some View {
        NavigationStack(path: path) {
            Group {
                if compact {
                    List {
                        NavigationLink(value: LibraryRoute.files) {
                            HubRow(AppTab.files.symbol, AppTab.files.rawValue, "本机与个人网盘")
                        }.accessibilityIdentifier("more.files")
                        NavigationLink(value: LibraryRoute.settings) {
                            HubRow(AppTab.settings.symbol, AppTab.settings.rawValue, "偏好、主题与账号备份")
                        }.accessibilityIdentifier("more.settings")
                    }.nativePage("更多")
                } else {
                    LocalFilesView()
                }
            }
            .navigationDestination(for: LibraryRoute.self) { route in
                switch route {
                case .files: LocalFilesView()
                case .settings: settings
                case .folder(let folder): LocalFolder(directory: folder, title: folder.lastPathComponent)
                case .drive(let platform): MyDriveView(platform: platform)
                }
            }
        }
        .onChange(of: app.accounts.driveSession) { _, _ in
            if app.fileLocation == .cloud { app.filePath.removeAll() }
        }
    }
}

struct LocalFilesView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        if app.fileLocation == .local {
            LocalFolder(directory: app.downloads.engine.downloadsDirectory, title: "文件", root: true)
        } else {
            CloudLocations()
        }
    }
}

private struct CloudLocations: View {
    @Environment(AppModel.self) private var app
    @AppStorage("accounts.driveOrder") private var driveOrder = ""

    private var available: [AccountKind] {
        PlatformLayout.ordered(AccountKind.allCases.filter { kind in
            guard kind.isDrive, app.accounts.accounts[kind] != nil,
                  let drive = kind.drivePlatform, !app.accounts.isExpired(kind) else { return false }
            return app.resolvers.manager(for: drive) != nil
        }, by: driveOrder)
    }

    var body: some View {
        List {
            FileLocationPicker()
            Section("个人网盘") {
                ForEach(available) { kind in
                    if let drive = kind.drivePlatform {
                        NavigationLink(value: LibraryRoute.drive(drive)) {
                            HStack(spacing: 12) {
                                PlatformTile(mark: .account(kind), size: 32)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(kind.displayName)
                                    Text(app.accounts.accounts[kind]?.nickname ?? "").font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }.frame(minHeight: 44)
                        }
                    }
                }
                if available.isEmpty {
                    ContentUnavailableView("没有可浏览的网盘", systemImage: "icloud",
                        description: Text("登录支持个人文件管理的网盘后，就能在这里浏览文件。"))
                }
                Button("管理平台账号", systemImage: "person.crop.circle") { app.showPlatforms(.drives) }
            }.paperRow()
        }
        .nativePage("文件")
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
        }
    }
}

private struct LocalFolder: View {
    let directory: URL
    let title: String
    var root = false
    @AppStorage("files.order") private var order: FileOrder = .name
    @AppStorage("files.ascending") private var ascending = true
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
        entries.filter { query.isEmpty || $0.url.lastPathComponent.localizedCaseInsensitiveContains(query) }.sorted {
            if $0.folder != $1.folder { return $0.folder }
            return order.before($0.url.lastPathComponent, $0.size, $1.url.lastPathComponent, $1.size, ascending: ascending)
        }
    }

    var body: some View {
        List {
            if root { FileLocationPicker() }
            ForEach(matches) { entry in
                if entry.folder {
                    NavigationLink(value: LibraryRoute.folder(entry.url)) { label(entry) }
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
            }.paperRow()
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
        .nativePage(title, inline: !root)
        .toolbar {
            FileOrderMenu()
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
