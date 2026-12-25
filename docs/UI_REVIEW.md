# 0.3.0 界面与交互验收

本轮交付以[测试报告](TEST_REPORT.md)中对应代码的结果为准。截图状态由隔离数据产生，不代表连接过截图中的平台。下面是核查依据和仍需在设备复测的操作。

|入口|实现与复测方法|
|---|---|
|首页|[ResolveView](../Cloudn/Views/Resolve/ResolveView.swift) 保留系统粘贴，手动输入与低频清单收进加号。检查四列常规网格、小屏、大字号、横屏、iPad 和来源排序。空输入不应自动取剪贴板正文。|
|任务|旧分段和筛选都占独立列表行，Section 与默认 List 边距叠加。新实现把二者放在列表外，垂直间距 8 pt，列表顶部边距归零。实测排序要比较两行的实际位置。|
|已下载|旧列表的分隔来自默认行和节边界。完成行与空状态明确隐藏对应 separator，不叠加遮挡层。先打开一份真实文件，再移除样本并刷新，检查缺失提示和仅删除记录。|
|文件|旧 files 与 files/cloud 分别定位本机和网盘。任务分段复用单一返回栈。从平台点文件夹进入登录账号的目录，再点返回。外部目录重选后应核实现有文件，不复制另一份索引。|
|平台和插件|原生来源共用 [SourceDirectory](../Cloudn/Views/Resolve/SourceDirectory.swift)。插件入口区分导入、源与订阅、内置工具。版本、主机、权限和技术信息在下级。可用 [制作示例](SOURCE_SPEC.md) 检查导入、导出与拒绝未支持字段。|
|设置|导航直接进入分组列表。检查账号、备份、网络与后台、主题自选色、插件更新、诊断、隐私和许可。主题在深色和横屏下应可滚动访问。|
|图标|检查构建配置、包内图标、模拟器已安装应用的图标和系统桌面。模拟器图标不能代替重新签名覆盖安装后的实机检查。|

使用 `LANFETCH_UI_CHECK=1 LANFETCH_REGISTRY_TEST=1 bash scripts/simulator.sh` 在专用干净设备采集。第二个开关显式联网验证已安装规则。基础回环传输、进程重开和 [XCUITest](../LanFetchUITests/NavigationTests.swift) 分开执行。系统粘贴用回环链接，在线规则试验使用同一首页输入处理入口。截图预置数据不作为下载成功证据。

### 真实交互

[1adce98 的 XCUITest](https://github.com/Darkspace-As/lanfetch/actions/runs/51732279898/job/159923873586) 使用 iPhone 17 Pro 模拟器、iOS 26.2。XCResult 四项均通过。测试读取交互前后的行位置和选中状态，不按截图推测功能。

|实际操作|结果|
|---|---|
|点加号 → 导入清单 → Metalink，返回点系统粘贴，进入任务 → 已下载|看到 Clipboard.bin，54.719 秒。测试输入为隔离服务器文件，未提交外部清单。|
|切换到视频平台，进入任务 → 文件，切换网盘，打开设置 → 主题，旋转到横屏|文件和主题各一条导航栏，46.093 秒。未登录云盘。|
|点订阅和固定源，打开导入和链接表单，搜索 GitHub 原文件，填入样例、本地解析、全选|目标数为 1，加入按钮启用，85.176 秒。未点击此按钮发起额外的实际下载。|
|对两条真实任务行切换文件大小和升序，进入已下载，打开 Done.txt 并返回|两行位置交换且返回后顺序保持，54.310 秒。|

### 失败时的恢复入口

|阶段|用户可执行的操作|
|---|---|
|整理输入|检查链接、提取码和分享文字，必要时通过加号手动输入。|
|匹配|在全部来源启用对应项，冲突时明确选择，专用平台优先。|
|获取资源|修正接口路径、版本或 JSON 字段。检查安装包，必要时回滚。|
|获取地址|使用对应平台的登录页。失效的可刷新任务可点按重新获取。|
|创建任务|存档被锁时先解锁并重启应用。来源变更后重新审阅。|
|传输|查看等待 Wi-Fi、分片、速度与失败提示。长按任务打开调试信息，查看排查阶段和恢复操作。|
|合并或封装|保留工作文件，检查空间后在前台重试。|
|保存|检查同名策略、权限、文件大小和摘要。失败任务不应发布伪装页面。|
|打开与导出|回到已下载刷新。外部文件不可用时重新选择原目录，缺失时先核对再清理记录。|

任务详情根据既有状态和错误消息给出排查方向。不同平台返回的错误没有全部规范化，不能仅凭提示判断服务器的失败原因。

VoiceOver 全流程、减少动态效果、降低透明度、iPad 多窗口与拖放、iOS 17 回退、真机分享扩展与外部账户仍需手工验收。

---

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
