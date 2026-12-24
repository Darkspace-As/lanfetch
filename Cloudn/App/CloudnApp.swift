// Cloudn · SPDX-License-Identifier: AGPL-3.0-or-later
import SwiftUI

@main
struct CloudnApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // 清理 MKV 转换缓存：超过 7 天没看的、总量超过 2GB 的旧文件
        Task.detached(priority: .background) { ConvertedCache.trim() }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                // 截图模式（-CloudnScreenshot，仅 Debug 构建）：直接停在指定页面，不弹须知 / 更新提示。见 ScreenshotMode.swift
                if let screen = ScreenshotMode.screen {
                    ScreenshotRootView(screen: screen)
                } else {
                    RootView()
                }
                #else
                RootView()
                #endif
            }
            .environment(model)
            .onOpenURL { model.handle(url: $0) }
            .preferredColorScheme(model.settings.appearance.colorScheme)
            .tint(model.settings.accentColor)
            .environment(\.accentTint, model.settings.accentUIColor)
        }
        .onChange(of: scenePhase) { _, phase in
            model.scenePhaseChanged(phase)
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        AppTabView { ResolveView() } settings: { SettingsView() }
        .acceptsLinkDrop()
        .safeAreaInset(edge: .top) {
            if model.downloads.engine.stateLocked {
                Text("无法读取任务存档。请解锁设备后重启澜取，原文件已保留。")
                    .font(.callout).padding().background(.regularMaterial)
            }
        }
        #if DEBUG && targetEnvironment(simulator)
        .task { model.runLocalDownloadCheckIfRequested() }
        #endif
        .background(Color.paper)
        .background(WindowSceneReader { ToastWindowPresenter.shared.install(in: $0, model: model) })
        .background(WindowTint(color: model.settings.accentUIColor))
        .sheet(isPresented: Binding(get: { !model.settings.acceptedNotice }, set: { _ in })) {
            NoticeSheet { model.settings.acceptedNotice = true }
                .interactiveDismissDisabled()
        }
        // 首次启动先看完须知，再提示更新（两个 sheet 不能同时弹）
        .sheet(item: Binding(get: { model.settings.acceptedNotice ? model.availableUpdate : nil },
                             set: { model.availableUpdate = $0 })) {
            UpdateSheet(release: $0).presentationDetents([.medium, .large])
        }
    }
}

/// Keep native tab animations. Compact Files and Settings share a single stack under More,
/// avoiding the second navigation bar created when UITabBarController wraps overflow tabs.
struct AppTabView<Resolve: View, Settings: View>: View {
    @ViewBuilder var resolve: Resolve
    @ViewBuilder var settings: Settings
    @Environment(AppModel.self) private var model

    @Environment(\.horizontalSizeClass) private var width
    private var compact: Bool { UIDevice.current.userInterfaceIdiom == .phone || width == .compact }

    private var selection: Binding<AppTab> {
        Binding {
            if compact && [AppTab.files, .settings].contains(model.selectedTab) { return .more }
            if !compact && model.selectedTab == .more { return .files }
            return model.selectedTab
        } set: { model.selectedTab = $0 }
    }

    var body: some View {
        Group {
            if #available(iOS 18.0, *) {
                TabView(selection: selection) {
                    Tab("首页", systemImage: AppTab.resolve.symbol, value: AppTab.resolve) { resolve }
                    Tab("任务", systemImage: AppTab.downloads.symbol, value: AppTab.downloads) { DownloadsView() }
                        .badge(model.downloads.activeCount + model.uploads.activeCount)
                    Tab("平台", systemImage: AppTab.platforms.symbol, value: AppTab.platforms) { AccountsView() }
                    Tab("插件", systemImage: AppTab.plugins.symbol, value: AppTab.plugins) { NavigationStack { PluginHubView() } }
                    if compact {
                        Tab("更多", systemImage: AppTab.more.symbol, value: AppTab.more) {
                            LibraryNavigation(compact: true) { settings }
                        }
                    } else {
                        Tab("文件", systemImage: AppTab.files.symbol, value: AppTab.files) {
                            LibraryNavigation(compact: false) { settings }
                        }
                        Tab("设置", systemImage: AppTab.settings.symbol, value: AppTab.settings) {
                            NavigationStack { settings }
                        }
                    }
                }
                .tabViewStyle(.sidebarAdaptable)
            } else {
                TabView(selection: selection) {
                    resolve.destinationTab(.resolve)
                    DownloadsView().destinationTab(.downloads).badge(model.downloads.activeCount + model.uploads.activeCount)
                    AccountsView().destinationTab(.platforms)
                    NavigationStack { PluginHubView() }.destinationTab(.plugins)
                    if compact {
                        LibraryNavigation(compact: true) { settings }.destinationTab(.more)
                    } else {
                        LibraryNavigation(compact: false) { settings }.destinationTab(.files)
                        NavigationStack { settings }.destinationTab(.settings)
                    }
                }
            }
        }
        .background {
            ForEach(Array(AppTab.allCases.filter { $0 != .more }.enumerated()), id: \.offset) { index, tab in
                Button(tab.rawValue) { model.selectedTab = tab }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                    .hidden().accessibilityHidden(true)
            }
        }
    }
}

private extension View {
    func destinationTab(_ tab: AppTab) -> some View {
        tabItem { Label(tab.rawValue, systemImage: tab.symbol) }.tag(tab)
    }
}

/// 首次启动的使用须知
struct NoticeSheet: View {
    let onAccept: () -> Void

    var body: some View {
        // 内容放进滚动视图：大字号、横屏或小屏上也能滚到底；「我已了解」固定在底部，始终点得到
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Image("Logo")
                    .resizable()
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Color.hairline, lineWidth: 1) }
                    .padding(.top, 48)
                Text("欢迎使用澜取")
                    .font(.pageTitle)
                    .foregroundStyle(Color.ink)
                VStack(alignment: .leading, spacing: 0) {
                    NoticeRow(icon: .link, title: "能做什么", text: "粘贴网盘分享、短视频或 GitHub 链接，浏览内容并直接下载。")
                    RowDivider(leading: 50)
                    NoticeRow(icon: .lock, title: "凭据在哪", text: "账号凭据保存在钥匙串。任务记录可能含授权链接，请保护设备和导出的备份。")
                    RowDivider(leading: 50)
                    NoticeRow(icon: .warning, title: "使用边界", text: "仅供个人学习与技术交流。请只解析你有权访问的内容，遵守各平台服务条款与当地法律。")
                }
                .card()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            .readableWidth()
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: onAccept) {
                Text("我已了解").frame(maxWidth: .infinity)
            }
            .buttonStyle(PillButtonStyle(kind: .primary))
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 16)
            .readableWidth()
            .background(Color.paper)
        }
        .background(Color.paper)
        .presentationDetents([.large])
    }
}

private struct NoticeRow: View {
    let icon: Icon
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            IconView(icon, size: 20)
                .foregroundStyle(Color.clayInk)
                .frame(width: 22)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                Text(text)
                    .font(.footnote)
                    .foregroundStyle(Color.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
    }
}
