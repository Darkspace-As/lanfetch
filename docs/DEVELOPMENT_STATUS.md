# 开发状态与成果记录

**2026-12-26 · Frozen / Development Paused · 0.5.1（11）**

项目暂时冻结。当前中断点是构建 11 设备包交付后、真实账号与锁屏验收前。没有收到这一构建的真机脱敏结果。保留全部代码、实验路径和历史证据。只在负责人明确恢复后执行[路线图](ROADMAP.md)。

## 可恢复的版本

|节点|提交与含义|
|---|---|
|仓库与唯一接续分支|[Darkspace-As/lanfetch · feat/lanfetch-ui-rebuild](https://github.com/Darkspace-As/lanfetch/tree/feat/lanfetch-ui-rebuild)。默认分支 `main` 仍为初始提交 `edcea8a`，基础分支 `codex/ios-cloudn-foundation` 保留在 `f27d0e4`。|
|冻结前最新 HEAD|[c5120cfb587620860c36a9873fcef6f36445250e](https://github.com/Darkspace-As/lanfetch/commit/c5120cfb587620860c36a9873fcef6f36445250e)。本地与远端一致，含历史验收与交接。|
|最后确认的设备包代码|[1fa09fd8b133a0f198e22a3c66875274896e1cdf](https://github.com/Darkspace-As/lanfetch/commit/1fa09fd8b133a0f198e22a3c66875274896e1cdf)。Xcode 26.3，Release，iphoneos arm64，主 App 与两个扩展均为 0.5.1（11），均未签名。|
|最后测试驱动|[6b297db59dceee30b2d29f9b6a443508714dcf4c](https://github.com/Darkspace-As/lanfetch/commit/6b297db59dceee30b2d29f9b6a443508714dcf4c)。仅改模拟器 Debug 分支和脚本，未重出设备包。|
|冻结提交的定位|本记录与冻结说明同一次提交。在本分支执行 `git log -1 --format=%H --diff-filter=A -- docs/DEVELOPMENT_STATUS.md` 获取首次冻结提交。当前分支最新值以 `git rev-parse HEAD` 为准。|

冻结前共 73 个可达提交、857 个跟踪文件，单工作树，暂存区、未提交修改、未跟踪文件及 stash 均为空。忽略目录仅见测试服务的 Python 字节码缓存，无待恢复源码。冻结只提交 Markdown。未发现进行中的项目自动任务。工作流无定时触发，不修改工作流、分支、可见性或发布设置。

本地交付目录名为 `LanFetch-0.5.1-11`，包括 `LanFetch.ipa`、`LanFetch-iOS.zip`、`LanFetch-source.zip`、`SHA256SUMS.txt`、真机验证步骤和离线图册。原源码 ZIP 对应 `c5120cf`，不含随后新增的冻结文档。设备包 13,409,469 字节，签名前 SHA-256 为 `62e6ef517a13fd4cd58917914284b9867e46fe287dec3af5a5baa2079e037144`。CI 中转件加密且短期保留。GitHub 保存源码与记录，不提供永久 IPA 下载。没有可确认已签名安装的构建 11，也没有正式 Release。

## 产品演进与约束

1. 以 Cloudn 的原生 App、核心包、扩展、资源和测试为主，保留上游功能边界。[导入清单](upstream/IMPORT.md)记录基线与排除项。Woodearth 提供调度、规则与维护机制的参考。其他库仅填补可证明的缺口。iPhone、iPad 是当前客户端范围，其他平台另项。
2. 初期目标是完成解析、网盘、传输、媒体、文件和系统集成闭环。后续加入独立身份、分片与连接、清单校验、插件、主题、任务归档与原生界面。版本演变保留在[更新日志](../CHANGELOG.md)和[历次交接](../HANDOFF.md)。
3. 第二轮 UI 先提出六入口。最终定稿为五入口，去掉“更多”和“我的”中转，任务包含文件，设置直达各分类。沿用 Cloudn 输入习惯与 BookCraft 原生设计方向，保持旧数据和深链。
4. 随后把重点转向真实下载。安装且启用的源参与首页匹配，单个明确结果自动入队，多项集中选择，授权后续接原目标。最近优先验证 115、小红书、哔哩哔哩、WebDAV、抖音、系统后台和断点。按输入、匹配、元信息、取址、入队、传输、合并、保存、预览导出定位故障。

## 功能与证据

✅ 已完成并验证，限所述范围。🟡 部分完成。🔵 已实现但未验证。⚪ 尚未开发。🔴 存在问题或阻塞。单项通过只描述样例和运行环境，状态不相加计算覆盖率。

下表与[完整能力矩阵](CAPABILITY_MATRIX.md)共同构成功能清单。逐平台、资源类型、账号、大小、操作与测试证据以矩阵对应行和[测试报告](TEST_REPORT.md)为准。矩阵中早期入口名按当前五栏理解。

|状态|能力|冻结时可确认的边界|
|---|---|---|
|✅|主流程和 UI|首页、任务、平台、插件、设置。系统粘贴、加号、导入、排序切换、历史预览、插件选择、设置及手动验证记录有模拟器交互或进程测试。主题、收藏、历史及任务重开已有样例。|
|🟡|统一解析|手动、粘贴、扩展确认、拖放、短链、口令、批量、收藏与历史进入既有路径。专用解析优先，规则冲突交用户选。单作品及明确目标按偏好入队。合集、分 P、作者、图集、字幕及多链接展开程度按适配器区分。复杂授权仍有中间步骤。|
|✅|普通文件和断点|HTTP(S)、Range、强 ETag、偏移一致性、200/206/416、空文件与错误页等有测试。公网 HTTPS 20,520,960 字节文件在双模拟器重启后由系统会话写回，SHA-256 一致。|
|🟡|队列与策略|批次、多选、优先级、暂停继续、重试、过期重取、连接与初始分片、自动策略、限速、代理、多源、网络等待、命名及冲突策略已接入。不同协议的后台与切网尚未全验。|
|🟡|Metalink 与 GitHub|清单支持受限 HTTPS 镜像、优先级、长度及 SHA-256，失败不发布。GitHub 公开目录、raw、Release 已测。引用、私库授权、镜像边界和多账户仍需逐项实测。|
|🟡|内容平台|[枚举](../CloudnKit/Sources/CloudnKit/Video/VideoModels.swift)共 47 项，3 项禁用。真实抖音短链曾下载 8,413,772 字节并解码。真实 B 站样例选择 480P，WSL 下载后以外部 FFmpeg 封装并完整解码 24,786,072 字节。iOS 使用另一份本地样例验证。|
|🔴|115 与小红书|真实分享分别列出一个 PPTX 后返回 990001、展开短链后需要登录。两平台的 WKWebView 回环授权、保留目标、自动重试、票据隔离及实际写入已测。缺应用内真站授权后成品，外部工具登录不能代替。|
|🟡|网盘与 WebDAV|[平台定义](../CloudnKit/Sources/CloudnKit/Share/ShareModels.swift)共 18 类，含仅个人盘的 WebDAV。分享、浏览、配额、上传、转存、目录管理、分享权限、离线按平台提供。独立 WsgiDAV 回环和中文路径字节核对通过，私人 NAS 未测。云端离线不等于本地协议引擎。|
|✅|iOS 双轨样例|构建 11 修复把空时间缓冲区误判为坏轨。双模拟器 AVFoundation 读取 48 个视频、95 个音频样本，缺音轨拒绝发布，原分轨保留。真实原片在 iPhone 上的声音、时长和同步未验。|
|🔵|其他媒体与浏览器的真机体验|HLS、TS/MKV 部分转封装、字幕、图像与 Live Photo、网页会话、下载接管、媒体发现、MSE/blob 录制、在线与本地预览有实现。格式、站点、页面生命周期及可导出性有条件。|
|🟡|BT|磁链、种子、元数据、选文件、节点发现、分块校验及恢复有源代码与局部测试。真实授权群组、资源开销、系统挂起和恢复未全面验证。|
|🟡|文件与上传|同一任务记录关联本机成品。支持目录、搜索、排序、预览、导出、区分清记录与删文件、文件身份检查。外部提供商撤权、手动移动、低空间及旧版数据覆盖安装待实机回归。上传独立串行调度，无跨进程自动续传保证。|
|✅|工具与公开规则样例|16 项本地格式提取工具。npm、PyPI、GitHub 三条在线规则内置，有实际文件证据。第四项 lanfetch-public 仅用于示例。最终 iPad npm 复测缺成品，详见下文。|
|🟡|导入、制作与订阅|文件与 HTTPS 导入、来源与权限审阅、测试、导出、启停、版本固定与回滚、缓存和自定义订阅已接入。兼容 v1 子集与 v2 单步公开 JSON、数组和多目标。部分无歧义规则可按原版本更新地址。未验证第三方包全量兼容。|
|🔵|设备集成|分享收件箱、Files、相册、通知、实时活动、快捷入口、多账号、凭据备份、版本检查已实现。模拟器有部分验证，真实 Team 权限、账号迁移、OAuth、外部服务与安装更新仍待验证。备份不含完整文件同步。|
|⚪|后续能力|网页及带 UI 脚本插件、通用多步与分页规则、通用 MPD、FTP/FTPS/SFTP、BGContinuedProcessingTask 和候选外部引擎均未集成。按[选型记录](OPEN_SOURCE.md)评估，不能预告为可用。|
|🔴|明确受限|YouTube、小黑盒、微信视频号保持识别后拒绝。UC 受限预览等已停用，禁止通过绕过保护恢复。第三方口令、部分 OAuth 与分发缺配置或授权。|

## 接手时查哪些文件

|职责|代码和持久化|
|---|---|
|入口、账号、系统|[AppModel](../Cloudn/App/AppModel.swift) 协调路由与生命周期。[Services](../Cloudn/Services) 内 AccountStore、Keychain、AuthBackup 管凭据，AppSettings 用 UserDefaults，BookmarkStore 管 `bookmarks.json` 与 `history.json`。共享组传收件箱输入，不共享账号。|
|解析和选择|[ResolveView](../Cloudn/Views/Resolve/ResolveView.swift)、ShareBrowserModel、BatchJob、[Share](../CloudnKit/Sources/CloudnKit/Share)、[Video](../CloudnKit/Sources/CloudnKit/Video)、[GitHub](../CloudnKit/Sources/CloudnKit/GitHub)。原生授权取址与规则请求隔离。私有仓库令牌不得发往镜像。|
|传输与恢复|[DownloadEngine](../CloudnKit/Sources/CloudnKit/Download/DownloadEngine.swift)、RangeTransfer、HLSTransfer、[Torrent](../CloudnKit/Sources/CloudnKit/Torrent)、BackgroundTransfers、UploadStore。保留一个下载队列，系统任务描述含任务、分片、偏移、终点及可选交接代号，兼容旧四段。|
|数据库与成品|未引入独立业务数据库。`Application Support/Cloudn` 的 `downloads.json` 与 `downloads.json.bak` 是 Codable 任务表的受保护归档，`archive-v1` 标识迁移，CryptoKit AES.GCM 与设备钥匙串密钥配合。缺密钥或主备损坏时保护原数据。DownloadDestination、MediaTools、[文件页](../Cloudn/Views/Downloads) 管工作文件、Documents 与授权目录。只凭 TransferReceipt 清理本任务副本。|
|扩展和外部依赖|[Plugins](../CloudnKit/Sources/CloudnKit/Plugins) 内 SourceRoute、RulePlugin、RuleLibrary、RuleCatalog 复用 DownloadRequest。`rules-v1.json`、`catalog-v1.json`、`bundled-sources-v1` 分管安装、缓存、预装标记。固定快照与用户源分开。SwiftPM 无外部包依赖。平台 API、OAuth、CDN、WebDAV 与 GitHub Releases 按需联网。|
|证据与测试|[TransferEvidence](../CloudnKit/Sources/CloudnKit/Support/TransferEvidence.swift) 手动开启，一小时内最多 240 条，仅手动分享。测试类、回环服务、UI 测试分别在 [CloudnKitTests](../CloudnKit/Tests/CloudnKitTests)、[Server](../CloudnKit/Tests/Server)、[LanFetchUITests](../LanFetchUITests)。|

**界面约定**　SwiftUI 原生 TabView、NavigationStack、List、Menu、Sheet、分段、系统搜索、文件选择与分享。iOS 26 优先系统材质，旧版兼容。iPadOS 18+ 支持自适应侧栏。五栏共享路由，旧文件深链进任务的文件分段。来源图标按有效宽度排布，保留大字、深色、自选色、减少动态和透明度适配目标。未完成全页面辅助功能验收。详见[界面审查](UI_REVIEW.md)。

## 工程判断与未决风险

- **保留原实现**　Cloudn 是主要基础，Woodearth 只按功能映射。保留 Swift/SwiftUI、原队列、账号和归档，避免旧任务失联。系统 API 优先，不维护第二套下载或 BT 状态。详见[架构决策](ARCHITECTURE.md)与[来源迁移](SOURCE_MIGRATION.md)。
- **已修正**　空文件循环、来源变化导致错拼风险、错误 HTML 发布、115 返回短文件、游客会话误判、媒体请求误带账号、探测中切后台漏交接和合轨空缓冲区。保留失败记录与负例，避免倒退。
- **间歇问题**　早期双设备复测有 115 未到达登录页、下载过快错过暂停点。模拟器改为等待前台和观察实际进度后通过，真机冷启动仍待查。末轮 iPad npm 没有文件，先前通过，根因未定。
- **技术债**　入口与调度文件职责集中。来源健康信息、统一计划中的时效和账号引用、阶段化错误恢复不完整。平台接口和授权策略会变，DNS、局域网、重定向、订阅发布者身份需继续审查。摘要不证明作者身份。未开放的网络或执行权限默认拒绝。
- **资料边界**　ScreenshotMode、测试登录页、临时账号、静音轨与样例订阅均是验收材料。截图只能证明对应画面。测试或旧设计里出现的平台、按钮及样例不计作线上成功。未逐页实机排除所有交互缺陷。

## 构建与回归结论

|证据|结论|
|---|---|
|[构建 11 核心](https://github.com/Darkspace-As/lanfetch/actions/runs/51835297240/job/160253265224) · [逐类记录](CORE_TESTS.md)|Linux 默认 694 项，690 通过、4 项按环境跳过、0 失败。固定源另测成功。四项条件测试的本机结果来自构建 10。|
|[设备包](https://github.com/Darkspace-As/lanfetch/actions/runs/51835297240/job/160253265445) · [原工作流](https://github.com/Darkspace-As/lanfetch/actions/runs/51835297240)|设备构建成功，原工作流整体失败。模拟器分项结果与打包结果分开。|
|[最后定向复测](https://github.com/Darkspace-As/lanfetch/actions/runs/51844624550/job/160283070941)|双设备回环登录、双轨、文件重开通过。系统从 98,286 和 2,097,152 字节处续传公网文件，校验一致。iPad npm 警告不算通过。|
|[交互](https://github.com/Darkspace-As/lanfetch/actions/runs/51816611110/job/160193690760) · [截图](https://github.com/Darkspace-As/lanfetch/actions/runs/51816611110/job/160203637856)|构建 10 的 5 项 XCUITest 通过，交付图册共 44 张。构建 11 界面未变，未重采。仓库 [ui-v4](ui-v4/README.md) 是更早的图集。|

冻结仅核对已有结果、文件与版本，不重跑构建。**恢复第一步**见[路线图](ROADMAP.md)第一阶段。先核实是否有构建 11 的设备记录，再决定复现点。无需提供账号密码、Cookie、原始日志或私有样例。
