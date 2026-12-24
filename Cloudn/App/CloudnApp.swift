// Cloudn · SPDX-License-Identifier: AGPL-3.0-or-later
import SwiftUI

@main
struct CloudnApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        Typeface.applyNavigationBarFonts()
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
        AppTabView { ResolveView() } me: { AccountsView() }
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

/// 紧凑宽度不使用 UITabBar 的「更多」，六个目的地都可直达。
struct AppTabView<Resolve: View, Me: View>: View {
    @ViewBuilder var resolve: Resolve
    @ViewBuilder var me: Me
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var width
    @State private var visited = Set<AppTab>()

    var body: some View {
        Group {
            if #available(iOS 18.0, *), width == .regular {
                TabView(selection: Bindable(model).selectedTab) {
                    Tab("首页", systemImage: AppTab.resolve.symbol, value: AppTab.resolve) { resolve }
                    Tab("任务", systemImage: AppTab.downloads.symbol, value: AppTab.downloads) { DownloadsView() }
                        .badge(model.downloads.activeCount)
                    Tab("网盘", systemImage: AppTab.drives.symbol, value: AppTab.drives) { AccountsView(drivesOnly: true) }
                    Tab("插件", systemImage: AppTab.plugins.symbol, value: AppTab.plugins) { NavigationStack { PluginHubView() } }
                    Tab("文件", systemImage: AppTab.files.symbol, value: AppTab.files) { LocalFilesView() }
                    Tab("我的", systemImage: AppTab.me.symbol, value: AppTab.me) { me }
                }
                .tabViewStyle(.sidebarAdaptable)
            } else {
                ZStack {
                    ForEach(AppTab.allCases, id: \.self) { tab in
                        let active = model.selectedTab == tab
                        if active || visited.contains(tab) {
                            page(tab)
                                .opacity(active ? 1 : 0)
                                .allowsHitTesting(active)
                                .accessibilityHidden(!active)
                                .zIndex(active ? 1 : 0)
                        }
                    }
                }
                .safeAreaInset(edge: .bottom, spacing: 0) { FloatingTabs() }
                .onChange(of: model.selectedTab, initial: true) { old, new in
                    visited.insert(new)
                    if old != new {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                                        to: nil, from: nil, for: nil)
                    }
                }
            }
        }
        .background {
            ForEach(Array(AppTab.allCases.enumerated()), id: \.offset) { index, tab in
                Button(tab.rawValue) { model.selectedTab = tab }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                    .hidden().accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder private func page(_ tab: AppTab) -> some View {
        switch tab {
        case .resolve: resolve
        case .downloads: DownloadsView()
        case .drives: AccountsView(drivesOnly: true)
        case .plugins: NavigationStack { PluginHubView() }
        case .files: LocalFilesView()
        case .me: me
        }
    }
}

private struct FloatingTabs: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Namespace private var indicator
    @State private var typing = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                let active = tab == model.selectedTab
                let count = tab == .downloads ? model.downloads.activeCount : 0
                Button { model.selectedTab = tab } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.symbol)
                            .symbolVariant(active ? .fill : .none)
                            .font(.system(size: 19, weight: .medium))
                            .frame(height: 22)
                            .overlay(alignment: .topTrailing) {
                                if count > 0 {
                                    Text(count > 99 ? "99+" : "\(count)")
                                        .font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                                        .padding(.horizontal, 4).frame(minHeight: 15)
                                        .background(Color.swipeDestructive, in: Capsule()).offset(x: 11, y: -4)
                                }
                            }
                        Text(tab.rawValue).font(.caption2.weight(.semibold))
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(active ? model.settings.accentColor : Color.ink2)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background {
                        if active {
                            Capsule().fill(model.settings.accentColor.opacity(0.14))
                                .matchedGeometryEffect(id: "selection", in: indicator)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.rawValue)
                .accessibilityValue(count > 0 ? "\(count) 个进行中" : "")
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityShowsLargeContentViewer { Label(tab.rawValue, systemImage: tab.symbol) }
            }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: model.selectedTab)
        .padding(5)
        .background {
            if opaque {
                Capsule().fill(Color.surface)
            } else if #available(iOS 26.0, *) {
                Color.clear.glassEffect(.regular, in: Capsule())
            } else {
                Capsule().fill(.regularMaterial)
            }
        }
        .overlay(Capsule().strokeBorder(Color.hairline.opacity(0.65)))
        .shadow(color: .black.opacity(0.09), radius: 10, y: 4)
        .frame(maxWidth: 520)
        .padding(.horizontal, 12).padding(.vertical, 5)
        .frame(height: typing ? 0 : nil).clipped(antialiased: false)
        .accessibilityHidden(typing)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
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
