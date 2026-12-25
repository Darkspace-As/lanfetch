// Cloudn · SPDX-License-Identifier: AGPL-3.0-or-later
import CloudnKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// 首页。系统粘贴、手动输入、分享和历史记录沿用同一条解析路径。
struct ResolveView: View {
    @Environment(AppModel.self) private var app
    @State private var input = ""
    @AppStorage("sources.order") private var sourceOrder = ""
    @AppStorage("sources.disabled") private var disabledSources = ""
    @AppStorage("resolve.videoPreference") private var videoPreference = "优先推荐画质"
    @State private var conflict: RuleConflict?
    @State private var ruleRun: RuleRun?
    @State private var choices: RuleSelection?
    @State private var added: UUID?
    private enum HomeDestination: Hashable {
        case native(NativeSource), installed(String), folder(String, String)
    }
    @State private var destination: HomeDestination?
    @Environment(\.horizontalSizeClass) private var widthClass
    @State private var showDirectory = false
    @State private var pwd = ""
    @State private var editingPwd = false
    @FocusState private var pwdFocused: Bool
    @State private var confirmClearHistory = false
    @State private var working = false
    @State private var workTask: Task<Void, Never>?
    /// 当前这次解析的编号：被新的解析顶掉的旧任务结束时不再收起进度环
    @State private var workID: UUID?
    /// 主页 / 播放列表这类翻页解析的实时进度（已获取多少个）；用户可提前停止、用已拿到的部分
    @State private var collectProgress: CollectionProgress?
    @State private var collectSnapshot: CollectionProgress.Snapshot?
    @State private var collectStopping = false
    @State private var shareModel: ShareBrowserModel?
    @State private var videoResult: VideoParseResult?
    @State private var githubLink: GitHubLink?
    @State private var torrentTarget: TorrentTarget?
    @State private var importingTorrent = false
    @State private var showBookmarks = false
    @State private var showMetalink = false
    @State private var showBatchImport = false
    @State private var showHistory = false
    @State private var historySelection: String?
    @State private var batchSelection: [String] = []
    @State private var exampleHint = ""
    /// 在收藏面板里点的那一条：面板收起后再打开，免得结果页 / 批量进度页在面板退场途中弹出而被系统丢掉
    @State private var bookmarkToOpen: String?
    /// 网页嗅探打开的地址
    @State private var sniffTarget: SniffTarget?
    /// 平台解析失败后，询问是否改用网页嗅探
    @State private var sniffOffer: SniffOffer?
    @State private var batchJob: BatchJob?
    /// 解析失败后就地登录的平台；登录成功回来后重新解析 loginRetry 里的链接
    @State private var loginKind: AccountKind?
    @State private var loginRetry: LoginRetry?
    /// 剪贴板里有链接、且这一条还没处理过
    @State private var clipboardOffer = false
    /// 已处理（粘贴或关掉）过的剪贴板版本，同一条内容只提示一次；应用自己复制的内容也记在这里（见 Clipboard.copy）
    @AppStorage(Clipboard.handledChangeKey) private var handledChange = -1
    @FocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    init() {}

    #if DEBUG
    /// 截图模式：输入框里预先填好内容，停在识别结果上
    init(demoInput: String) { _input = State(initialValue: demoInput) }
    #endif

    private var trimmed: String { input.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// 输入识别（几十条正则）：body 里十几处要用，同一段输入只算一次
    private var detection: InputDetection { Self.detection(for: input) }
    private var detected: DetectedInput? { detection.detected }
    private var isXunleiKouling: Bool { detection.xunlei }
    private var isQuarkKouling: Bool { detection.quark }
    /// 识别不出链接、但像中文口令（迅雷，或要经第三方解析的夸克 / UC）
    private var isKouling: Bool { isXunleiKouling || isQuarkKouling }
    /// 夸克 / UC 口令要发给第三方服务解析：没开总是允许时先问
    @State private var askingKoulingConsent = false
    private var canSubmit: Bool {
        detected != nil || isKouling || (trimmed.lowercased().hasPrefix("dav") && Self.batchURLs(input).count > 1)
    }
    /// 一次粘贴了多个视频链接：批量解析下载（只有识别成视频时才找）
    private var batchLinks: [String] { detection.batchLinks }

    @MainActor private static var detectionMemo: (text: String, value: InputDetection)?

    @MainActor private static func detection(for text: String) -> InputDetection {
        if let memo = detectionMemo, memo.text == text { return memo.value }
        let value = InputDetection(text)
        detectionMemo = (text, value)
        return value
    }

    /// 文本里所有能识别的视频 / 图集链接（按作品去重：同一作品的不同写法只留第一个，保持顺序）
    static func videoLinks(in text: String) -> [String] {
        guard text.count < 200_000, let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return [] }
        let urls = detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match -> String? in
            guard let url = match.url?.absoluteString, url.hasPrefix("http") else { return nil }
            return url
        }
        return VideoLinkParser.uniqueLinks(urls)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    composer
                }.paperRow()
                if !app.batchJobs.isEmpty { batchSection.listRowBackground(Color.clear).listRowInsets(EdgeInsets()) }
                Section {
                    sourceGrid
                } header: {
                    HStack {
                        Text("下载来源").font(.headline).foregroundStyle(.primary)
                        Spacer()
                        Button("全部来源") { showDirectory = true }.font(.subheadline)
                    }.textCase(nil)
                }.listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            }
            .listSectionSpacing(16)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("收藏", systemImage: "star") { showBookmarks = true }
                    Button("历史记录", systemImage: "clock") { showHistory = true }
                }
            }
            .navigationDestination(item: $destination) { item in
                switch item {
                case .native(let source): SourceDetail(source: source)
                case .installed(let id): RuleLibraryView(page: .installed(id))
                case .folder(let path, let name):
                    if let manager = app.resolvers.manager(for: .webdav) {
                        DriveFolderView(platform: .webdav, manager: manager, folderId: path, title: name)
                    } else { ContentUnavailableView("WebDAV 不可用", systemImage: "icloud.slash") }
                }
            }
            .navigationDestination(isPresented: $showDirectory) { SourceDirectory() }
            .modifier(RulePresentation(conflict: $conflict, run: $ruleRun, choices: $choices,
                resolve: resolveRule, native: continueNative, submit: addPlans))
            .scrollDismissesKeyboard(.immediately)
            .nativePage("首页")
            .navigationDestination(isPresented: $showMetalink) { MetalinkView() }
            .sheet(isPresented: $showBatchImport, onDismiss: {
                let links = batchSelection
                batchSelection = []
                guard !links.isEmpty else { return }
                batchJob = app.startBatch(title: "批量下载 \(links.count) 个", entries: links.map { (title: "", url: $0) })
            }) {
                BatchImportView(text: input) { batchSelection = $0 }
            }
            .sheet(isPresented: $showHistory, onDismiss: {
                guard let text = historySelection else { return }
                historySelection = nil
                open(text: text)
            }) { allHistory }
            .safeAreaInset(edge: .top) { ShareInboxBanner() }
            .safeAreaInset(edge: .bottom) {
                if let added {
                    Button { app.showTransfers(); self.added = nil } label: {
                        Label("已加入下载 · 查看任务", systemImage: "arrow.down.circle.fill")
                            .padding(.horizontal, 16).padding(.vertical, 12)
                            .background(.regularMaterial, in: Capsule())
                    }
                    .task(id: added) {
                        try? await Task.sleep(for: .seconds(5))
                        if !Task.isCancelled, self.added == added { self.added = nil }
                    }
                }
            }
            .navigationDestination(item: $shareModel) { ShareBrowserView(model: $0) }
            // 离开分享页（返回或换了一个分享）：清掉预览 / 复制直链留下的临时转存
            .onChange(of: shareModel) { old, new in
                if let old, old != new { old.releaseAllTemporary() }
            }
            .navigationDestination(item: $videoResult) { VideoResultView(result: $0) }
            .navigationDestination(item: $githubLink) { link in
                switch link {
                case .account(let owner): GitHubAccountView(owner: owner)
                case .repository(let owner, let repo, let sub): GitHubRepoView(owner: owner, repo: repo, subPath: sub)
                case .file: EmptyView()
                }
            }
            .navigationDestination(item: $torrentTarget) { TorrentView(target: $0) }
            .documentPicker(isPresented: $importingTorrent, types: [.torrent, .data]) { urls in
                if let url = urls.first {
                    app.openTorrentFile(url)
                    try? FileManager.default.removeItem(at: url)
                }
            }
            .fullScreenCover(item: $sniffTarget) { SnifferView(url: $0.url) }
            .sheet(item: $batchJob) { BatchView(job: $0) }
            .alert("使用第三方服务解析口令？", isPresented: $askingKoulingConsent) {
                Button("取消", role: .cancel) {}
                Button("仅这一次") { resolveKouling(consented: true) }
                Button("总是允许") {
                    app.settings.allowCommandService = true
                    resolveKouling(consented: true)
                }
            } message: {
                Text("夸克 / UC 口令需发给第三方「\(QuarkKouling.serviceName)」服务换取分享 ID，只发送口令文字，不含账号信息。可在「设置 › 解析偏好」中更改。")
            }
            .alert(sniffOffer?.message ?? "", isPresented: Binding(get: { sniffOffer != nil },
                    set: { if !$0 { sniffOffer = nil } }), presenting: sniffOffer) { offer in
                // The presentation binding can clear before the button action runs.
                // Capture the original share, including the short URL, in the alert.
                if let kind = offer.loginKind {
                    Button("去登录") {
                        loginRetry = LoginRetry(text: offer.text, kind: kind,
                                                stamp: app.accounts.list(kind).first?.updatedAt)
                        loginKind = kind
                    }
                } else {
                    Button("重试") { if !offer.text.isEmpty { open(text: offer.text) } }
                }
                if !offer.requiresLogin {
                    Button("网页嗅探") { sniffTarget = SniffTarget(url: offer.url) }
                }
                Button("取消", role: .cancel) {}
            } message: { offer in
                Text(offer.loginKind.map { "登录\($0.displayName)后将自动重新解析这条分享。" }
                     ?? "可以重试，或在网页播放时查看可用媒体。")
            }
            .sheet(item: $loginKind, onDismiss: {
                // 真的登录了（主账号是新保存的）才重新解析刚才失败的链接；取消登录不重试
                defer { loginRetry = nil }
                guard let retry = loginRetry, !retry.text.isEmpty,
                      let account = app.accounts.list(retry.kind).first, account.updatedAt != retry.stamp else { return }
                if let share = retry.share {
                    start115(share, afterLogin: true, expected: retry.file)
                    return
                }
                if retry.kind == .webdav {
                    guard let address = WebDAVCredential.explicitAddress(retry.text) ?? ShareLinkParser.firstURL(in: retry.text),
                          WebDAVCredential.parse(account.cookie)?.pastedPath(address) != nil else {
                        app.show("链接不在当前 WebDAV 目录，请检查账号或地址", error: true)
                        return
                    }
                }
                // Stay on the native route selected before signing in. A subscription
                // refreshed in the meantime must not receive the signed note URL.
                if retry.kind == .xiaohongshu { TransferEvidence.shared.record(.retry, source: .note) }
                input = retry.text
                pwd = ""
                route(ignoreRules: true, resumedNote: retry.note, afterLogin: true)
            }) { LoginSheet(kind: $0) }
            .sheet(isPresented: $showBookmarks, onDismiss: {
                guard let text = bookmarkToOpen else { return }
                bookmarkToOpen = nil
                open(text: text)
            }) {
                BookmarksView { bookmark in
                    bookmarkToOpen = bookmark.text
                    showBookmarks = false
                }
                .presentationDetents([.medium, .large])
            }
        }
        .sensoryFeedback(.selection, trigger: detectionKey) { _, new in !new.isEmpty }
        // 作品解析成功、进入结果页时
        .sensoryFeedback(.success, trigger: videoResult?.id) { _, new in new != nil }
        .onAppear(perform: consumePending)
        .onChange(of: input, initial: true) { _, text in app.homeDraft = text }
        .onChange(of: app.pendingInput) { _, _ in consumePending() }
        .onChange(of: app.pendingTorrent) { _, _ in consumePending() }
        .task { await checkClipboard() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            Task { await checkClipboard() }
        }
    }

    /// 识别结果变化时触发一次轻触感
    private var detectionKey: String {
        switch detected {
        case .share(let s): return "s." + s.platform.rawValue
        case .video(let v): return "v." + v.platform.rawValue
        case .github: return "g"
        case .direct: return "d"
        case .magnet: return "m"
        case nil: return isKouling ? "k" : ""
        }
    }

    // MARK: 输入框

    private var composer: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                Image(systemName: "link").foregroundStyle(.tint)
                TextField("粘贴链接或口令", text: $input, axis: .vertical)
                    .accessibilityIdentifier("home.input")
                    .lineLimit(1...4)
                    .font(.body)
                    .padding(.vertical, 6)
                    .focused($focused)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onChange(of: input) { old, new in
                        if handleReturnKey(old: old, new: new) { return }
                        // 认出要用隐藏浏览器的链接：趁用户点「解析」前先把网页进程拉起来（已在解析时不用）
                        if !working, case .video(let link) = detected, HeadlessWebExtractor.needsWebPage(link) { HeadlessWebExtractor.prewarm() }
                        // 只有链接本身变了才清掉手改的提取码
                        if old.filter({ $0 != "\n" }) != new.filter({ $0 != "\n" }) { pwd = "" }
                    }
                if !trimmed.isEmpty && !working {
                    Button { input = ""; focused = true } label: {
                        Label("清空", systemImage: "xmark.circle.fill").labelStyle(.iconOnly)
                    }.foregroundStyle(.secondary).buttonStyle(.borderless)
                }
            }
            if !trimmed.isEmpty {
                detectionRow
            } else if showsClipboardCard {
                HStack {
                    Text("剪贴板中有链接，粘贴后自动识别").font(.footnote).foregroundStyle(.secondary)
                    Spacer()
                    Button("忽略") { markClipboardHandled() }.buttonStyle(.borderless)
                }
            } else if !exampleHint.isEmpty {
                Text(exampleHint)
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            if trimmed.isEmpty && !working {
                pasteControls
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        pasteControls.fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 4)
                        submitControl.fixedSize(horizontal: true, vertical: false)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        pasteControls
                        submitControl
                    }
                }
            }
        }.padding(.vertical, 6)
    }

    private var pasteControls: some View {
        HStack(spacing: 8) {
            composerPasteButton
            trailingControl.fixedSize()
        }
        .disabled(working)
    }

    @ViewBuilder private var submitControl: some View {
        if working {
            Button("取消解析", role: .cancel) { cancelWork() }.buttonStyle(.bordered)
        } else {
            Button(submitLabel, action: submit)
                .buttonStyle(.borderedProminent).disabled(!canSubmit)
                .accessibilityIdentifier("home.submit")
        }
    }

    private var trailingControl: some View {
        Menu {
            Button("手动输入", systemImage: "pencil") { exampleHint = ""; focused = true }
            Button("打开种子文件", systemImage: "doc") { importingTorrent = true }
            Button("从收藏添加", systemImage: "star") { showBookmarks = true }
            Button("批量链接", systemImage: "square.stack") { showBatchImport = true }
            Menu("导入清单", systemImage: "doc.badge.plus") {
                Button("导入 Metalink 清单") { showMetalink = true }
            }
        } label: {
            Image(systemName: "plus.circle").font(.title2).frame(width: 44, height: 44)
        }
        .accessibilityLabel("更多下载方式").accessibilityIdentifier("home.more").buttonStyle(.borderless)
    }

    private var composerPasteButton: some View {
        Button {
            // Only read in response to a user gesture. iOS may ask for paste permission.
            let board = UIPasteboard.general
            let values = board.strings ?? board.urls?.map(\.absoluteString) ?? []
            let value = values.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else {
                app.show("未读到链接，请允许粘贴或使用加号手动输入", error: true)
                return
            }
            markClipboardHandled()
            open(text: value)
        } label: {
            HStack(spacing: 6) {
                if !typeSize.isAccessibilitySize {
                    Image(systemName: "doc.on.clipboard").accessibilityHidden(true)
                }
                Text("粘贴链接").lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(minWidth: 108, maxWidth: trimmed.isEmpty ? 240 : nil, minHeight: 32)
        }
        .accessibilityLabel("粘贴链接").accessibilityIdentifier("home.paste")
        .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
        .controlSize(.regular)
    }

    /// 多行输入框里回车会插入换行：只敲了一个回车时当作「前往」——能解析就解析，否则收起键盘。粘贴进来的多行文案不受影响
    private func handleReturnKey(old: String, new: String) -> Bool {
        guard new.count == old.count + 1, new.filter({ $0 == "\n" }).count == old.filter({ $0 == "\n" }).count + 1 else { return false }
        input = old
        if canSubmit { submit() } else { focused = false }
        return true
    }

    private var submitLabel: String {
        if case .direct = detected { return "加入下载" }
        if case .github(.file) = detected { return "加入下载" }
        return "开始解析"
    }

    /// 识别结果：平台 + 说明；网盘分享可就地改提取码
    @ViewBuilder
    private var detectionRow: some View {
        if working, let snapshot = collectSnapshot, snapshot.fetched > 0 {
            collectProgressRow(snapshot)
        } else {
            plainDetectionRow
        }
    }

    /// 翻页解析中：已获取数（接口给了总数时带上），右侧「停止」用已拿到的部分出结果
    private func collectProgressRow(_ snapshot: CollectionProgress.Snapshot) -> some View {
        HStack(spacing: 8) {
            if let mark = detectedMark {
                PlatformGlyph(mark: mark, size: 15).foregroundStyle(Color.ink2)
            }
            Group {
                if let total = snapshot.total {
                    Text("正在获取 \(snapshot.fetched) / \(total)")
                } else {
                    Text("正在获取，已获取 \(snapshot.fetched) 个")
                }
            }
            .font(.footnote)
            .monospacedDigit()
            .contentTransition(.numericText())
            .foregroundStyle(Color.ink2)
            .lineLimit(1)
            Spacer(minLength: 0)
            if collectStopping {
                Text("正在停止…").font(.footnote).foregroundStyle(Color.ink3)
            } else {
                Button("停止") {
                    collectProgress?.requestStop()
                    collectStopping = true
                }
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(TextLinkButtonStyle())
                    .accessibilityLabel("停止加载，使用已获取的 \(snapshot.fetched) 个")
            }
        }
        .padding(.trailing, 8)
        .accessibilityElement(children: .combine)
    }

    private var plainDetectionRow: some View {
        HStack(spacing: 8) {
            if let mark = detectedMark {
                PlatformGlyph(mark: mark, size: 15).foregroundStyle(Color.ink2)
            } else {
                IconView(canSubmit ? .download : .warning, size: 15).foregroundStyle(Color.ink3)
            }
            Text(working ? detectionText + " · 正在解析…" : detectionText).font(.footnote).foregroundStyle(Color.ink2).lineLimit(1)
            Spacer(minLength: 0)
            if case .share(let share) = detected {
                pwdToken(recognized: share.pwd)
            }
        }
        .padding(.trailing, 8)
    }

    private func pwdToken(recognized: String?) -> some View {
        let value = pwd.isEmpty ? (recognized ?? "") : pwd
        return Group {
            if editingPwd {
                TextField("提取码", text: $pwd)
                    .font(.mono)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .frame(width: 90)
                    .focused($pwdFocused)
                    .submitLabel(.done)
                    .onSubmit { editingPwd = false }
                    // 点了「加提取码」就直接进入输入，不用再点一次
                    .onAppear { pwdFocused = true }
            } else {
                Button { pwd = value; editingPwd = true } label: {
                    if value.isEmpty {
                        Text("加提取码").font(.caption).foregroundStyle(Color.ink2)
                    } else {
                        // 带上「提取码」三个字，不然像一个随手贴的标签
                        HStack(spacing: 4) {
                            Text("提取码").font(.caption).foregroundStyle(Color.ink2)
                            Text(value).font(.mono).foregroundStyle(Color.clayInk)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(value.isEmpty ? "添加提取码" : "提取码 \(value)，点按修改")
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(value.isEmpty && !editingPwd ? Color.fillMuted : Color.claySoft, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .expandedHitArea(9)
    }

    private var davAddress: String? {
        if let explicit = WebDAVCredential.explicitAddress(input) { return explicit }
        guard let url = ShareLinkParser.firstURL(in: trimmed), let raw = app.accounts.accounts[.webdav]?.cookie,
              WebDAVCredential.parse(raw)?.pastedPath(url) != nil else { return nil }
        return url
    }

    private var detectedMark: PlatformMark? {
        if davAddress != nil { return .share(.webdav) }
        switch detected {
        case .share(let s): return .share(s.platform)
        case .video(let v): return .video(v.platform)
        case .github: return .github
        case .magnet: return .magnet
        case .direct, nil: return isKouling ? .share(isXunleiKouling && !QuarkKouling.mentionsQuarkOrUC(input) ? .xunlei : .quark) : nil
        }
    }

    private var detectionText: String {
        if davAddress != nil { return "WebDAV · 个人文件或目录" }
        switch detected {
        case .share(let s): return s.platform.displayName
        case .video(let v):
            let count = batchLinks.count
            if count > 1 { return "识别到 \(count) 个视频链接 · 批量下载" }
            return v.platform.displayName + (input.count > v.url.count + 8 ? " · 已从文案里取出链接" : "")
        case .github(.file): return "GitHub 文件 · 直接下载"
        case .github(.account(let owner)): return "GitHub · \(owner) 的仓库"
        case .github: return "GitHub 仓库"
        case .direct(let url):
            let matches = app.rules.matches(url)
            if matches.count == 1 { return "下载源 · " + matches[0].current.name }
            return matches.isEmpty ? "文件直链或网页" : "有 \(matches.count) 个匹配来源"
        case .magnet(let m): return m.displayName.isEmpty ? "磁力链接" : "磁力链接 · " + m.displayName
        case nil:
            guard isKouling else { return "未匹配 · 检查链接或在插件中添加来源" }
            if QuarkKouling.mentionsQuarkOrUC(input) || !isXunleiKouling { return "夸克 / UC 口令" }
            return isQuarkKouling ? "迅雷 / 夸克口令" : "迅雷口令"
        }
    }

    private var showsClipboardCard: Bool { clipboardOffer && trimmed.isEmpty && app.settings.clipboardHint }

    private var sourceGrid: some View {
        let hidden = Set(disabledSources.split(separator: ",").map(String.init))
        let sources = NativeSource.ordered(sourceOrder).filter { !hidden.contains($0.id) }
        let minimum: CGFloat = typeSize.isAccessibilitySize ? 148 : (widthClass == .regular ? 116 : (typeSize >= .xxLarge ? 96 : 74))
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum), spacing: 8, alignment: .top)], spacing: 16) {
            ForEach(Array(sources.prefix(12))) { source in
                sourceButton(source.name, target: .native(source)) { source.icon(48) }
                    .accessibilityIdentifier("source." + source.id)
            }
            ForEach(Array(app.rules.entries.filter(\.enabled).prefix(4))) { entry in
                let titles = ["npm-tarball": "npm 归档", "pypi-release": "PyPI 文件", "repo-contents": "GitHub API"]
                let label = entry.current.bundled ? titles[entry.id] ?? entry.current.name : entry.current.name
                sourceButton(label, target: .installed(entry.id)) {
                    Image(systemName: "puzzlepiece.extension").font(.title2).foregroundStyle(.tint)
                }.accessibilityLabel(entry.current.name).accessibilityIdentifier("source." + entry.id)
            }
        }.padding(.vertical, 8)
    }

    // NavigationLink inside List decorates the entire grid row with a chevron.
    private func sourceButton(_ name: String, target: HomeDestination, @ViewBuilder icon: () -> some View) -> some View {
        Button { destination = target } label: {
            VStack(spacing: 8) {
                icon().frame(width: 48, height: 48).accessibilityHidden(true)
                Text(name).font(.footnote).lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                    .minimumScaleFactor(typeSize.isAccessibilitySize ? 1 : 0.75)
                    .multilineTextAlignment(.center).foregroundStyle(Color.ink)
            }
            .frame(maxWidth: .infinity, alignment: .top).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(name)
    }

    private var allHistory: some View {
        NavigationStack {
            List {
                if app.bookmarks.history.isEmpty {
                    ContentUnavailableView("暂无历史记录", systemImage: "clock")
                }
                ForEach(app.bookmarks.history) { item in
                    HistoryRow(item: item, progress: downloadProgress(for: item.text)) {
                        historySelection = item.text
                        showHistory = false
                    }
                    .contextMenu {
                        Button("复制链接", systemImage: "link") { Clipboard.copy(item.text) }
                        Button("收藏", systemImage: "star") {
                            app.bookmarks.add(title: item.title, text: item.text, source: item.source)
                            app.show("已收藏")
                        }
                    }
                    .swipeActions {
                        Button("删除", role: .destructive) { app.bookmarks.removeHistory(item.id) }
                    }
                }.paperRow()
            }
            .nativePage("历史记录", inline: true)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("清空", role: .destructive) { confirmClearHistory = true }.disabled(app.bookmarks.history.isEmpty)
                }
                ToolbarItem(placement: .confirmationAction) { Button("完成") { showHistory = false } }
            }
            .confirmationDialog("清空历史记录？收藏不受影响", isPresented: $confirmClearHistory, titleVisibility: .visible) {
                Button("清空", role: .destructive) { app.bookmarks.clearHistory() }
            }
        }
    }

    private func markClipboardHandled() {
        handledChange = UIPasteboard.general.changeCount
        clipboardOffer = false
    }

    private func checkClipboard() async {
        // 只探测「有没有链接」，不读取内容，不会触发系统的粘贴提示；处理过的同一份内容不再提示
        let board = UIPasteboard.general
        guard app.settings.clipboardHint, board.hasStrings, board.changeCount != handledChange else {
            clipboardOffer = false
            return
        }
        let pattern: PartialKeyPath<UIPasteboard.DetectedValues> = \.probableWebURL
        clipboardOffer = (try? await board.detectedPatterns(for: [pattern]))?.contains(pattern) ?? false
    }

    // MARK: 批量任务

    /// 批量下载任务：关掉进度页后从这里回去查看进度、继续或重试失败的
    private var batchSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionLabel(title: "批量任务")
                if app.batchJobs.contains(where: { $0.finished && $0.failedCount == 0 }) {
                    Button("清除已完成") { withAnimation { app.batchJobs.removeAll { $0.finished && $0.failedCount == 0 } } }
                        .font(.subheadline)
                        .buttonStyle(TextLinkButtonStyle())
                }
            }
            VStack(spacing: 0) {
                let jobs = Array(app.batchJobs.reversed())
                ForEach(Array(jobs.enumerated()), id: \.element.id) { index, job in
                    BatchJobRow(job: job) { batchJob = job }
                        .contextMenu {
                            if job.running {
                                Button { job.cancel() } label: { Label { Text("停止") } icon: { Image(icon: .close) } }
                            } else if job.failedCount > 0 {
                                Button { job.retryFailed(app: app) } label: { Label { Text("重试失败的") } icon: { Image(icon: .refresh) } }
                            } else if !job.finished {
                                Button { job.start(app: app) } label: { Label { Text("继续") } icon: { Image(icon: .play) } }
                            }
                            if !job.running {
                                Button(role: .destructive) { withAnimation { app.batchJobs.removeAll { $0.id == job.id } } } label: {
                                    Label { Text("移除") } icon: { Image(icon: .trash) }
                                }
                            }
                        }
                    if index < jobs.count - 1 { RowDivider() }
                }
            }
            .card()
        }
    }

    // MARK: 收藏与最近

    /// 链接识别要跑几十条正则：按文本缓存，最近记录与收藏重绘时不再重复识别
    @MainActor private static var markCache: [String: PlatformMark?] = [:]

    @MainActor static func mark(for text: String) -> PlatformMark? {
        if let hit = markCache[text] { return hit }
        let mark: PlatformMark? = switch DetectedInput.detect(text) {
        case .share(let s): .share(s.platform)
        case .video(let v): .video(v.platform)
        case .github: .github
        default: nil
        }
        if markCache.count > 500 { markCache.removeAll() }
        markCache[text] = mark
        return mark
    }

    /// 某条记录对应分享的下载情况：(已完成, 总数)。读的是只在数量变化时更新的汇总，不随进度重绘
    private func downloadProgress(for text: String) -> (done: Int, total: Int)? {
        guard let share = Self.share(for: text),
              let key = app.downloads.shareKey(platform: share.platform, shareURL: share.url),
              let p = app.downloads.shareProgress[key] else { return nil }
        return (p.done, p.total)
    }

    /// 最近记录对应的分享链接：同样按文本缓存，输入框每敲一个字整页重绘时不再逐条跑正则
    @MainActor private static var shareCache: [String: ParsedShare?] = [:]

    @MainActor private static func share(for text: String) -> ParsedShare? {
        if let hit = shareCache[text] { return hit }
        let share = ShareLinkParser.parse(text)
        if shareCache.count > 500 { shareCache.removeAll() }
        shareCache[text] = share
        return share
    }

    // MARK: 动作

    private func consumePending() {
        if let t = app.pendingTorrent {
            app.pendingTorrent = nil
            torrentTarget = t
            return
        }
        guard let text = app.pendingInput else { return }
        app.pendingInput = nil
        markClipboardHandled()
        open(text: text)
    }

    private func open(text: String) {
        input = text
        pwd = ""
        submit()
    }

    private func cancelWork() {
        workTask?.cancel()
        workTask = nil
        workID = nil
        working = false
        collectProgress = nil
        collectSnapshot = nil
        collectStopping = false
    }

    /// 解析失败时要不要给「去登录」：平台支持登录，且报错提到登录、还没登录或登录已失效
    private func loginSuggestion(for platform: VideoPlatform, message: String) -> AccountKind? {
        guard let kind = platform.accountKind else { return nil }
        let mentionsLogin = message.contains("登录") || message.localizedCaseInsensitiveContains("login")
        return mentionsLogin || !app.accounts.isLoggedIn(kind) || app.accounts.isExpired(kind) ? kind : nil
    }

    private func resolveRule(_ entry: RuleLibrary.Entry, _ address: String) {
        guard let plugin = try? RulePlugin(package: entry.current.archive) else {
            app.show("匹配失败，请重新导入规则", error: true); return
        }
        if plugin.loginURL != nil {
            ruleRun = RuleRun(entry: entry, plugin: plugin, url: address)
            return
        }
        run {
            let plans = try await app.rules.plans(entry, input: address)
            try Task.checkCancellation()
            if plans.count == 1 { addPlans(entry, plans) }
            else { choices = RuleSelection(entry: entry, plans: plans) }
        }
    }

    private func addPlans(_ entry: RuleLibrary.Entry, _ plans: [DownloadPlan]) {
        guard app.rules.current(entry), !plans.isEmpty else {
            app.show("创建任务失败，来源已变化，请重新解析", error: true); return
        }
        let group = plans.count > 1 ? DownloadGroup(title: entry.current.name) : nil
        for plan in plans {
            var request = plan.request
            request.group = group
            app.downloads.enqueue(request)
        }
        added = UUID()
        input = ""
    }

    private func submit() { route(ignoreRules: false) }
    private func continueNative() { route(ignoreRules: true) }

    private func route(ignoreRules: Bool, resumedNote: DetectedVideoLink? = nil, afterLogin: Bool = false) {
        guard !app.downloads.engine.stateLocked else {
            app.show("任务存档暂不可用，请解锁设备后重启澜取。原存档已保留。", error: true)
            return
        }
        focused = false
        editingPwd = false
        if detected == nil, Self.batchURLs(input).count > 1 { showBatchImport = true; return }
        guard let detected else {
            if isKouling { resolveKouling() } else { app.show("未识别到链接，请检查输入或在插件中添加来源", error: true) }
            return
        }
        // 新的一次解析顶掉还没完成的上一次：免得旧结果晚到，又推出一页
        cancelWork()
        let links = Self.batchURLs(input)
        if links.count > 1 {
            if links.contains(where: { VideoLinkParser.parse($0) == nil }) {
                showBatchImport = true
                return
            }
            batchJob = app.startBatch(title: "批量下载 \(links.count) 个", entries: links.map { (title: "", url: $0) })
            input = ""
            return
        }
        if let address = davAddress {
            guard !disabledSources.split(separator: ",").contains(Substring(NativeSource.drive(.webdav).id)) else {
                app.show("请在「全部来源」启用 WebDAV", error: true)
                return
            }
            resolveDAV(address)
            return
        }
        let source = NativeSource.forInput(detected)
        let disabled = disabledSources.split(separator: ",").contains(Substring(source.id))
        if !ignoreRules, let address = ShareLinkParser.firstURL(in: trimmed) {
            let entries = app.rules.matches(address)
            if !entries.isEmpty {
                switch detected {
                case .direct where entries.count == 1:
                    resolveRule(entries[0], address); return
                case .direct, .github(.file):
                    conflict = RuleConflict(address: address, entries: entries, nativeName: disabled ? nil : source.name)
                    return
                default: break
                }
            }
        }
        guard !disabled else { app.show("来源已停用，请在「全部来源」启用\(source.name)", error: true); return }
        switch detected {
        case .share(let share):
            guard share.platform.isResolvable else {
                app.show("暂不支持解析\(share.platform.displayName)", error: true)
                return
            }
            let effectivePwd = pwd.isEmpty ? share.pwd : pwd
            // 收藏/历史里保存的文本要带上手填的提取码，下次点开能直接解析
            var source = trimmed
            if let p = effectivePwd, !p.isEmpty, ShareLinkParser.parse(source)?.pwd != p { source += " 提取码：\(p)" }
            let browser = ShareBrowserModel(app: app, share: share, pwd: effectivePwd, sourceText: source)
            if share.platform == .pan115 { start115(browser) }
            else { shareModel = browser }
        case .video(let original):
            let link = resumedNote ?? original
            let text = input
            let progress = CollectionProgress()
            collectProgress = progress
            collectSnapshot = nil
            collectStopping = false
            run {
                // 翻页解析每拿到一页报一次进度：只留最新一条，显示在识别行
                let watcher = Task { @MainActor in
                    for await snapshot in progress.updates where collectProgress === progress {
                        withAnimation(.snappy) { collectSnapshot = snapshot }
                    }
                }
                defer {
                    watcher.cancel()
                    progress.finish()
                    if collectProgress === progress {
                        collectProgress = nil
                        collectSnapshot = nil
                        collectStopping = false
                    }
                }
                do {
                    let result = try await CollectionProgress.$current.withValue(progress) { try await parseVideo(link, refresh: afterLogin) }
                    try Task.checkCancellation()
                    guard !result.medias.isEmpty || !result.entries.isEmpty else { throw CloudnError("没有解析到可下载的媒体") }
                    app.bookmarks.record(title: result.title.isEmpty ? result.platform.displayName : result.title,
                                         text: text, source: result.platform.displayName)
                    if videoPreference != "每次选择",
                       let media = result.automaticMedia(preferRecommended: videoPreference == "优先推荐画质") {
                        app.downloads.enqueue(media: media, result: result)
                        input = ""
                        added = UUID()
                    } else { videoResult = result }
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    // 专门的解析失败时，退一步用网页嗅探试试（短链展开到不支持的页面时，嗅探展开后的地址）；
                    // 需要登录 / 登录已失效的平台，同时给出「去登录」
                    guard !Task.isCancelled else { throw error }
                    if link.platform == .xiaohongshu, let issue = error as? VideoParseError, issue.requiresLogin {
                        guard !afterLogin else {
                            app.show("小红书仍要求登录，请检查账号及笔记访问权限后重试", error: true)
                            return
                        }
                        let expanded = issue.sniffURL.flatMap { VideoLinkParser.parse($0) }
                        let note = expanded?.platform == .xiaohongshu && expanded?.kind == "note" ? expanded : nil
                        loginRetry = LoginRetry(text: text, kind: .xiaohongshu,
                                                stamp: app.accounts.list(.xiaohongshu).first?.updatedAt, note: note)
                        loginKind = .xiaohongshu
                        return
                    }
                    let message = error.localizedDescription
                    let sniffURL = (error as? VideoParseError)?.sniffURL ?? link.url
                    sniffOffer = SniffOffer(url: sniffURL, message: message, text: text,
                                            loginKind: loginSuggestion(for: link.platform, message: message))
                }
            }
        case .github(let link):
            if case .file(let url, let name) = link {
                app.downloadGitHubFile(url: url, name: name)
                added = UUID()
                input = ""
            } else {
                app.bookmarks.record(title: trimmed, text: input, source: "GitHub")
                githubLink = link
            }
        case .magnet(let magnet):
            torrentTarget = TorrentTarget(magnet: magnet)
        case .direct(let url):
            guard (try? DownloadPlan.direct(url)) != nil else {
                app.show("地址含凭据、格式无效或为不支持的 MPD 清单，请选择文件直链", error: true)
                return
            }
            if Self.mayBeWebPage(url) {
                run {
                    let web = try await Self.isWebPage(url)
                    try Task.checkCancellation()
                    if web {
                        sniffTarget = SniffTarget(url: url)
                    } else {
                        enqueueDirect(url)
                    }
                }
            } else {
                enqueueDirect(url)
            }
        }
    }

    private func start115(_ browser: ShareBrowserModel, afterLogin: Bool = false, expected: ShareFile? = nil) {
        run {
            let result = try await browser.startFromHome(afterLogin: afterLogin, expected: expected)
            try Task.checkCancellation()
            switch result {
            case .signIn(let file):
                loginRetry = LoginRetry(text: browser.sourceText, kind: .pan115,
                                        stamp: app.accounts.list(.pan115).first?.updatedAt,
                                        share: browser, file: file)
                loginKind = .pan115
            case .browse:
                shareModel = browser
                if browser.attemptedAuto { app.show("分享内容已变化，请重新选择文件", error: true) }
            case .queued:
                input = ""
                pwd = ""
                added = UUID()
            }
        }
    }

    private func resolveDAV(_ address: String) {
        let original = app.accounts.accounts[.webdav]
        let submitted = input
        func signIn() {
            loginRetry = LoginRetry(text: submitted, kind: .webdav, stamp: original?.updatedAt)
            loginKind = .webdav
        }
        guard let account = original, !app.accounts.isExpired(.webdav) else { signIn(); return }
        guard let dav = app.resolvers.manager(for: .webdav) as? WebDAVResolver else {
            app.show("WebDAV 服务不可用", error: true)
            return
        }
        run {
            do {
                let target = try await dav.resolvePastedURL(address)
                try Task.checkCancellation()
                guard app.accounts.accounts[.webdav] == account else { throw CloudnError("账号已切换，请重新粘贴") }
                switch target {
                case .folder(let path, let name): destination = .folder(path, name)
                case .file(let file, let link):
                    app.downloads.enqueue(link: link, platform: .webdav, folder: "", origin: nil,
                                          refresh: .drive(platform: .webdav, file: DriveFileRef(file)))
                    input = ""
                    added = UUID()
                }
            } catch let error as CloudnError where error.code == 401 {
                try Task.checkCancellation()
                signIn()
            }
        }
    }

    private func parseVideo(_ link: DetectedVideoLink, refresh: Bool) async throws -> VideoParseResult {
        #if DEBUG
        // 截图模式：解析中 / 解析失败等状态用演示结果（见 ScreenshotMode.swift）
        if let demo = try await ScreenshotMode.parse(link) { return demo }
        #endif
        let key = ParseCache.key(for: link, accounts: app.accounts)
        if !refresh, !TransferEvidence.shared.isRecording, let cached = ParseCache.shared.result(for: key) {
            Log.info("解析\(link.platform.displayName)：用 10 分钟内的上次结果")
            return cached
        }
        let result = try await app.videoService.parse(link)
        // 什么都没解析到的结果按失败处理，不缓存
        if !result.medias.isEmpty || !result.entries.isEmpty { ParseCache.shared.store(result, for: key) }
        return result
    }

    /// 地址没有文件扩展名，或扩展名是网页类（html / php …），可能是网页而不是文件
    private static func mayBeWebPage(_ url: String) -> Bool {
        guard let u = URL(string: url) else { return false }
        let ext = u.pathExtension.lowercased()
        return ext.isEmpty || ["html", "htm", "shtml", "php", "asp", "aspx", "jsp", "do", "action"].contains(ext)
    }

    /// 取开头一小段看是不是 HTML
    private static func isWebPage(_ url: String) async throws -> Bool {
        let head = try await HTTPClient.fetchPrefix(url, headers: [("User-Agent", VideoHTTP.uaIPhone)], limit: 2048)
        let text = String(decoding: head.data, as: UTF8.self).lowercased()
        return text.contains("<html") || text.contains("<!doctype html") || text.contains("<head")
    }

    private func enqueueDirect(_ url: String) {
        do {
            app.downloads.enqueue(try DownloadPlan.direct(url).request)
            added = UUID()
            input = ""
        } catch { app.show(error.localizedDescription, error: true) }
    }

    /// Batch input keeps supported ordinary links instead of dropping everything except videos.
    static func batchURLs(_ text: String) -> [String] {
        guard text.count < 200_000,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return [] }
        var seen = Set<String>()
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        let plain = lines.contains { WebDAVCredential.explicitAddress($0) != nil }
        let urls = plain ? lines.flatMap { line -> [String] in
            if let dav = WebDAVCredential.explicitAddress(line) { return [dav] }
            return batchURLs(line)
        } : detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match -> String? in
            guard let url = match.url?.absoluteString, url.hasPrefix("http") else { return nil }
            return url
        }
        return urls.compactMap { url in
            let key = VideoLinkParser.parse(url).map { VideoLinkParser.dedupeKey($0) } ?? url
            return seen.insert(key).inserted ? url : nil
        }
    }

    /// 后台执行一次解析；发送键变成可取消的进度环
    private func run(_ operation: @escaping @MainActor () async throws -> Void) {
        workTask?.cancel()
        working = true
        let id = UUID()
        workID = id
        workTask = Task { @MainActor in
            // 只有自己仍是当前这次解析时才收起进度环：被顶掉的旧任务晚结束，不能把新任务的进度环关掉
            defer {
                if workID == id {
                    working = false
                    workTask = nil
                    workID = nil
                }
            }
            do {
                try await operation()
            } catch is CancellationError {
            } catch {
                if !Task.isCancelled { app.show("获取资源失败 · " + error.localizedDescription, error: true) }
            }
        }
    }

    /// 中文口令：带夸克 / UC 标记的直接按夸克口令解析；否则先问迅雷，迅雷没有对应分享再按夸克 / UC 口令解析。
    /// 夸克 / UC 口令只能经第三方「星海」服务换取分享 ID（只发口令文字），没开「总是允许」时先征得同意
    private func resolveKouling(consented: Bool = false) {
        let text = input
        let quarkFirst = QuarkKouling.mentionsQuarkOrUC(text)
        let tryXunlei = !quarkFirst && XunleiKouling.looksLikeKouling(text)
        let canQuark = QuarkKouling.extract(text) != nil
        let allowed = app.settings.allowCommandService || consented
        run {
            var lastError: Error?
            if tryXunlei {
                do {
                    let url = try await XunleiKouling.resolve(text)
                    try Task.checkCancellation()
                    guard let share = ShareLinkParser.parse(url) else { throw CloudnError("口令对应的链接无法识别") }
                    shareModel = ShareBrowserModel(app: app, share: share, pwd: share.pwd, sourceText: url)
                    return
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    lastError = error
                }
            }
            guard canQuark else { throw lastError ?? CloudnError("无法识别该口令") }
            guard allowed else {
                askingKoulingConsent = true
                return
            }
            let url = try await QuarkKouling.resolve(text)
            try Task.checkCancellation()
            guard let share = ShareLinkParser.parse(url) else { throw CloudnError("口令对应的链接无法识别") }
            shareModel = ShareBrowserModel(app: app, share: share, pwd: share.pwd, sourceText: url)
        }
    }
}

/// 最近记录的一行：平台图标、标题、来源、下载情况
private struct HistoryRow: View {
    let item: Bookmark
    let progress: (done: Int, total: Int)?
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let mark = ResolveView.mark(for: item.text) {
                    PlatformTile(mark: mark, size: 36)
                } else {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.fillMuted).frame(width: 36, height: 36)
                        .overlay { IconView(.link, size: 18).foregroundStyle(Color.ink) }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.body).lineLimit(typeSize.isAccessibilitySize ? 3 : 1).foregroundStyle(Color.ink)
                    Text("\(item.source) · \(item.createdAt.formatted(.relative(presentation: .named)))")
                        .font(.caption).foregroundStyle(Color.ink2).lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                }
                Spacer(minLength: 0)
                trailing
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var trailing: some View {
        if let progress {
            if progress.done == progress.total {
                IconView(.check, size: 18).foregroundStyle(Color.success).accessibilityLabel("已下载")
            } else {
                HStack(spacing: 5) {
                    ZStack {
                        Circle().stroke(Color.track, lineWidth: 2)
                        Circle().trim(from: 0, to: Double(progress.done) / Double(max(1, progress.total)))
                            .stroke(.tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .frame(width: 15, height: 15)
                    Text("\(progress.done)/\(progress.total)").font(.figuresSmall).foregroundStyle(.tint)
                }
            }
        } else {
            IconView(.chevronRight, size: 14).foregroundStyle(Color.ink3)
        }
    }
}

/// 批量任务的一行：标题、进度、失败数；点开回到进度页
private struct BatchJobRow: View {
    let job: BatchJob
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    if job.running {
                        ProgressRing(value: Double(job.doneCount + job.failedCount) / Double(max(1, job.items.count)), size: 22)
                    } else if job.failedCount > 0 {
                        IconView(.warning, size: 18).foregroundStyle(Color.clayInk)
                    } else if job.finished {
                        IconView(.checkCircle, size: 18).foregroundStyle(Color.success)
                    } else {
                        IconView(.clock, size: 18).foregroundStyle(Color.ink3)
                    }
                }
                .frame(width: 36, height: 36)
                .background(Color.fillMuted, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(job.title).font(.body).lineLimit(typeSize.isAccessibilitySize ? 3 : 1).foregroundStyle(Color.ink)
                    Text(detail).font(.caption).foregroundStyle(job.failedCount > 0 ? Color.clayInk : Color.ink2)
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                }
                Spacer(minLength: 0)
                IconView(.chevronRight, size: 14).foregroundStyle(Color.ink3)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(job.title)，\(detail)")
    }

    private var detail: String {
        var text = "\(job.doneCount) / \(job.items.count) 已加入下载"
        if job.failedCount > 0 { text += " · \(job.failedCount) 个失败" }
        if job.running { text += " · 解析中…" } else if !job.finished { text += " · 已停止" }
        return text
    }
}

/// 一段输入的识别结果
private struct InputDetection {
    let detected: DetectedInput?
    /// 识别不出链接时：像迅雷口令 / 能取出夸克（UC）口令
    let xunlei: Bool
    let quark: Bool
    /// 识别成视频时，文本里所有视频链接（去重）
    let batchLinks: [String]

    @MainActor init(_ text: String) {
        let detected = WebDAVCredential.explicitAddress(text).map(DetectedInput.direct) ?? DetectedInput.detect(text)
        self.detected = detected
        xunlei = detected == nil && XunleiKouling.looksLikeKouling(text)
        quark = detected == nil && QuarkKouling.extract(text) != nil
        if case .video = detected { batchLinks = ResolveView.videoLinks(in: text) } else { batchLinks = [] }
    }
}

/// 网页嗅探要打开的地址
private struct SniffTarget: Identifiable {
    let url: String
    var id: String { url }
}

/// 「去登录」之后要重新解析的链接；stamp 是登录前主账号的保存时间，用来判断是否真的重新登录了
private struct LoginRetry {
    let text: String
    let kind: AccountKind
    let stamp: Date?
    var note: DetectedVideoLink? = nil
    var share: ShareBrowserModel? = nil
    var file: ShareFile? = nil
}

/// 解析失败后的嗅探提议
private struct SniffOffer {
    let url: String
    let message: String
    /// 原始输入：登录后重新解析用
    var text = ""
    /// 可以就地登录的平台（需要登录 / 登录已失效时）
    var loginKind: AccountKind?
    var requiresLogin: Bool { loginKind != nil && message.contains("登录") }
}

/// 批量入口沿用 Cloudn 的视频识别和 BatchJob，提交前列出实际识别的作品。
private struct BatchImportView: View {
    @Environment(\.dismiss) private var dismiss
    @State var text: String
    let confirm: ([String]) -> Void
    @State private var links: [String] = []

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("每行粘贴一个链接", text: $text, axis: .vertical)
                        .lineLimit(5...10).autocorrectionDisabled().textInputAutocapitalization(.never)
                } footer: {
                    Text("支持直链、GitHub 文件、视频与单目标规则。需登录或选择文件的链接请单独打开。")
                }
                Section("已识别 \(links.count) 个链接") {
                    ForEach(links, id: \.self) { url in
                        Text(verbatim: url).font(.footnote).privacySensitive().lineLimit(2)
                    }
                }
            }
            .nativePage("批量导入", inline: true)
            .onChange(of: text, initial: true) { _, value in links = ResolveView.batchURLs(value) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("开始") { confirm(links); dismiss() }.disabled(links.isEmpty)
                }
            }
        }
    }
}
