# 0.2.0 界面与交互验收

本页记录改动、验收路径和判断标准。执行结果以 [测试报告](TEST_REPORT.md) 为准。未实际登录的平台、未启动的设备和未点按的界面均保留待测状态。

[构建 4 的四组 XCUITest](https://github.com/Darkspace-As/lanfetch/actions/runs/51647376371/job/159644574203) 已通过。原始截图见 [双设备对照](ui-v2/README.md)。以下表格也包含尚待设备与外部账号验证的步骤。

## 设计依据

- [Cloudn 289586c](https://github.com/mengangs/Cloudn/tree/289586c48ada3ddd8656c95d589c84ee331da3fb) 的 ResolveView 输入、粘贴、链接识别与解析路径。沿用原生工程，保留用户已安装版本的持久化结构。
- [BookCraft 08cf7f2 设计规范](https://github.com/Darkspace-As/bookcraft/blob/08cf7f2d7a0120b838021cd82b428fcf63b557c2/docs/DESIGN_SYSTEM.md) 中的原生 TabView、NavigationStack、分组 List / Form、弹出菜单、语义字体与软滚动边缘。按澜取的主题与功能自行实现。没有移植 BookCraft 业务代码或资源。

## 源码检查与复测路径

|区域|检查的实现|复测动作与预期|
|---|---|---|
|全局|CloudnApp、AppModel、HubRow、Theme|依次选择六区，旋转、改变分栏宽度、外接键盘切换。系统管理溢出和返回。VoiceOver 应读出名称和选中状态，长标题可换行。|
|首页|ResolveView、BookmarksView、BatchView|检查输入框、粘贴与加号只各有一个。打开收藏、历史、种子、批量、Metalink 并取消。输入自有链接、提取码和分享文字，检查识别、按钮和错误。|
|结果与文件导入|ShareBrowserView、VideoResultView、TorrentView、MetalinkView、DocumentPicker|选择资源与清晰度，自有文件进入队列。取消应无任务。清单的错误长度、摘要、来源应被拒绝。|
|任务与详情|DownloadsView、TransferOptionsView、DownloadDebugView|切换分段和筛选，按大小翻转顺序，切换紧凑与常规，重开核对。多选不能误操作已移出筛选的任务。检查失败重试、展开分组、仅清记录与删除文件。|
|平台与账号|AccountsView、PlatformLayoutView、AccountListView、各登录页|分段切换，排序后关闭再打开。用测试账号添加、设主、检测失效、退出、重新授权。切换账号应关闭旧目录，正常续期不应打断浏览。|
|文件|LocalFilesView、MyDriveView、DriveShareSheet|在本机目录搜索及排序，切到已连接网盘，返回后核对文件与队列。核实权限受限时的管理操作、上传、分享、外部目录撤权和导出。|
|预览|FilePreview、TextPreview|打开文本、图片和自有视频。核对文件名、关闭、分享、菜单、横屏。全屏操作不遮挡播放控件，开启读屏时视频顶栏不会自动隐藏。|
|插件|PluginHubView、RuleLibraryView、RuleSourcesView|从文件和链接导入，在权限审阅处取消或继续。搜索 GitHub 示例，解析并勾选。核对无效摘要、跨来源、缓存、同标识多版本、启停、配置、更新、回滚和卸载。|
|设置与帮助|SettingsView、ThemeView、NetworkProxyView、AuthBackupView|从设置首页直接进入各分类。用独立样例导入备份，确认错误口令不会覆盖账号。切换主题、重新选色与重启，检查代理、诊断、更新、关于、许可、隐私与帮助。|
|弹窗与操作|NativeEdges、系统 Sheet、Menu、确认对话框|取消选择、离开后异步回调、网络失败、空目录与无结果都有返回路径。iPad 上核对弹出菜单锚点和系统文件选择器。|

## 复现环境

在 Xcode 26 上选择 Cloudn 共享 scheme 和空白 iPhone 模拟器，执行 Test 运行 [NavigationTests](../LanFetchUITests/NavigationTests.swift)。调试夹具通过 `-CloudnScreenshot ui-test` 写入临时目录，不导入真实账号。文件名 Alpha、Zeta、Done 来自排序与预览测试，Clipboard.bin 来自调试进程在回环端口提供的测试字节。该夹具不进入 Release。

`LANFETCH_UI_CHECK=1 bash scripts/simulator.sh` 在干净的 iPhone 与 iPad 模拟器验证本地传输和重启，再启动各指定页面截图。截图和 XCUITest 是两种独立证据。旧系统、横竖屏、辅助功能字号、深浅模式、降低透明度、减少动态效果和 VoiceOver 需逐项记录设备与结果。真实账号只用授权的测试账号，禁止把用户凭据写入截图、日志或仓库。
