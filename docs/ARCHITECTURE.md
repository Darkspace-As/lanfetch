# 架构决策

## 01 · 原生工程与边界

2026-12-24 采用 [Cloudn 固定快照](upstream/IMPORT.md)。保留 Cloudn.xcodeproj 与 Cloudn、CloudnShare、CloudnWidget 三个 target、SwiftPM CloudnKit、原测试夹具。目标为 iOS / iPadOS 17+。Swift 包的 macOS 声明供宿主测试，Linux 供 SwiftPM 验证。其他平台另行立项。

|责任|单一接入点|变化与依据|
|---|---|---|
|输入与导航|CloudnApp、ResolveView、BatchJob、ShareInboxBanner|粘贴、系统分享、拖放、URL scheme 与批量沿用解析页。App Group 只传分享输入，用户确认后处理|
|平台与账号|ShareResolvers、VideoParseService、AccountStore、OAuthProvider|服务能力按协议发现。Keychain 存账号，按账号槽位取会话。WebKit 与原生 OAuth 分流|
|结果与选择|VideoParseResult、ShareFile、GitHubViews、TorrentView、MetalinkView|只有可选资源产生 DownloadRequest。受限条目在发起解析之前返回错误|
|任务与存储|DownloadStore → DownloadEngine → RangeTransfer、HLSTransfer、TorrentTransfer|一个任务列表，每个任务独立工作目录和运行标识。后台传输经 BackgroundTransfers 交回同一引擎。上传复用 UploadStore|
|后处理与本地文件|MediaTools、LivePhoto、FilePreview、LocalFilesView|原生合轨、转封装和导出路径保留。文件页读取 Documents，跳过隐藏项和符号链接。外部文件夹从系统授权书签访问|
|扩展|RuleLibraryView、RuleLibrary、RulePlugin、RuleSession|外部包只开放单步 JSON 规则，内置规则读取 SwiftPM 资源，均向原队列提交受限直链|
|界面|AppTabView 与原 SwiftUI 页面|紧凑宽度和 iOS 17 使用六项悬浮栏，iPadOS 18 起宽屏可适配侧边栏。系统导航和材质随系统渲染。保留深浅色、大字布局和减少动画处理，待 VoiceOver 实机检查|

## 02 · 身份与授权

当前开发版本 0.1.1 (2)，显示“澜取”。三 target 使用自动签名，团队留空。需要开发团队注册标识和相应能力，确认目标前缀可用。

|用途|标识或构建设置|
|---|---|
|主应用 / 分享 / 实时活动|`io.github.darkspace-as.lanfetch` / `io.github.darkspace-as.lanfetch.Share` / `io.github.darkspace-as.lanfetch.Widget`|
|主应用与分享收件箱|`group.io.github.darkspace-as.lanfetch`，不向 Widget 共享账号|
|主应用访问组|`$(AppIdentifierPrefix)$(PRODUCT_BUNDLE_IDENTIFIER)`|
|打开首页与任务|`lanfetch://resolve?text=...` 与 `lanfetch://downloads`，输入需 URL 编码|
|Microsoft|`LANFETCH_MICROSOFT_CLIENT_ID`，回调 `lanfetch://oauth/microsoft`|
|Google|`LANFETCH_GOOGLE_CLIENT_ID`，iOS 客户端 ID 按点号反序后追加 `:/oauth2redirect`|
|Dropbox|`LANFETCH_DROPBOX_APP_KEY`，回调 `db-<AppKey>://2/token`，未配置只提供手动令牌|
|第三方口令|`LANFETCH_PASSCODE_PUBLIC_KEY`，仅限获授权的公开配置，未配置保持停用|
|更新|UpdateChecker 只查 Darkspace-As/lanfetch 的 GitHub Releases，未配置分发源或发布凭据|

OAuth 使用 ASWebAuthenticationSession、PKCE、state 和回调地址校验。配置由本机构建设置注入，勿把私钥或 client secret 写进 Info.plist。若更换 Bundle ID，必须同步更新扩展、组、Keychain、回调、测试脚本和服务注册。旧应用数据只能从导出文件导入或由用户重新授权。开发分支未验证签名、商店政策、各服务条款和真实授权。

## 03 · 一致性与文件发布

- 持久化继续使用 Codable 任务表。新增字段均兼容缺省。主应用在 Application Support/Cloudn 使用 `downloads.json` 与 `downloads.json.bak`。`archive-v1` 标记完成原地迁移，主表、备份、已损坏的留样逐一原子封装。前缀 `LanFetch.state.v1` 参与 CryptoKit AES.GCM 认证，随机设备密钥保存在主应用 Keychain，首次解锁后可用。缺密钥或主备均不可读时保护现有目录，停止调度并提示重启。迁移前保留受控样本进行复测，不要对密文直接做 JSON 修复。
- 队列高优先级优先、同级先入先出，不抢占运行任务。全局、来源、任务覆盖决定前台连接上限。初始分段另设，单片最小约 2 MiB，慢片可动态切分。自动策略按大小调整，实际并发取决于响应与任务状态。
- 探测 Range，分片要求强 ETag、精确 Content-Range、206 和一致总长，续传复核工作文件长度。普通 200 或 416 退回无 Range 探测，单流可从零开始。改变主机或资源路径后放弃原计划。不能把不同服务的相同 ETag 当成全局文件摘要，多来源仅用于调用方已确认的同一文件。Metalink 则逐个来源尝试并强制校验长度和 SHA-256。
- DiskSpace 在作业和部分后处理前估算。分片、合轨、BT 校验和必要转封装在工作目录完成后才通过 finish 发布。默认自动避重，普通文件任务可选同名停止并修改后重试。逐层检查子目录，外部文件夹先写同卷暂存再发布，成功后才移除原件。相册授权单独处理。撤权、满盘、秒退和未知长度仍需设备故障注入。
- 临时转存只在创建成功且有当前任务记录时处理副本，核验父目录、带 UUID 的目录及文件身份，拒绝根目录回退和递归删除。百度按专用路径核验。丢失记录、目录有新文件或查询异常时保留，可能留下空目录或副本。服务端没有原子检查与删除保证，仍需并发变更和跨账号演练。

## 04 · 前后台状态

[Apple 关于重定向回调的说明](https://developer.apple.com/documentation/foundation/urlsessiontaskdelegate/urlsession%28_%3Atask%3Awillperformhttpredirection%3Anewrequest%3Acompletionhandler%3A%29) 明确后台会话自动跟随重定向。`permitsSystemBackground` 只允许 http/https、无 URL 用户信息、无敏感请求头的普通文件。跨域前台请求仅保留必要传输头。私有 GitHub 令牌不走第三方镜像。下载服务不得通过无关音频延长运行时间。

|任务|退到后台|回到前台或重启|
|---|---|---|
|普通 HTTP 文件|符合条件时用系统后台 URLSession 接手剩余部分或排队任务。系统决定时间和连接数|按任务 ID、偏移、状态、长度与验证器核实分片，失联作业回到前台。区分系统回收与用户强退|
|凭据、规则、Metalink、仅 Wi-Fi 文件|保持前台策略，挂起前暂停，受限地址不允许跳转。仅 Wi-Fi 只作用于新建普通文件，前台 NWPathMonitor 加禁止蜂窝请求|Wi-Fi 丢失退回排队，恢复调度时保留手动暂停。异常退出时原前台运行项恢复为暂停。解析、登录等请求仍可能用蜂窝|
|HLS / 分轨 / BT|不申请无限执行。保留工作文件和原进度模型，挂起前暂停|按片段、轨道阶段或已校验块恢复，过期资源需重新授权或解析|
|合轨、转封装、用户上传|受系统挂起约束，未引入后台常驻服务|未发布的中间结果需重试，上传无跨进程自动续传保证|
|浏览与录制|依赖页面与 WebKit 存活|页面丢失后需重新打开或重新录制，无法承诺无缝恢复|
|FTP / SFTP|未接入|未来只按前台传输设计，恢复前复核远端对象|

## 05 · 规则包的权限范围

单文件 ZIP 只允许根目录 plugin.json，Store 或 Apple Compression 支持的 Deflate。限制压缩包和展开尺寸，校验 CRC，拒绝额外文件和未知权限。显示本地来源、版本、权限、登录位置和 SHA-256，安装、更新、回滚分别确认。哈希用于核对一致性，不能证明发布者。缓存损坏时拒绝加载和覆盖。

解析只允许一个明确 HTTPS 主机、默认端口和固定字段路径。单次临时会话禁用共享 Cookie、缓存和系统凭据。表单只接收指定站点的一次性码，验证会话域、路径和时效，拒绝重定向。下载只接收核准的精确地址，不带解析登录头。停用后禁止继续从页面提交，新旧版本按校验值区分。网页与脚本执行未开放。DNS 层及局域网访问策略仍须独立复核后再扩展权限。

## 06 · 固定源和用户订阅

[RuleCatalog](../CloudnKit/Sources/CloudnKit/Plugins/RuleCatalog.swift) 固定到 [澜取清单 88eee39](https://github.com/Darkspace-As/lanfetch/blob/88eee396be351f9898e4aa7c0283517526342901/docs/examples/official.json) 及其编译期 SHA-256。固定源只列本项目制作、已核对源码和授权的公开文件规则，不代理上游第三方插件仓库。清单更新通过新构建显式变更固定引用。自定义源按完整 URL 区分，最多 8 个，不自动刷新、安装或升级。

每个清单 ≤256 KiB、至多 64 项，必须提供唯一 ID、版本、名称、作者、许可、同站 HTTPS 包地址和 SHA-256。获取前后均核对选中条目。网络失败或格式错误保留上一次有效缓存，损坏的本地清单可单独重置。规则包按来源绑定，禁止同一 ID 跨源更新。安装时继续校验包内声明并要求确认，允许升级和明确回滚。用户源的元数据和摘要由发布者提供，未实现签名信任链，用户需自行核实来源和权限。清单和软件包禁止重定向、端口、IP 字面量、认证参数和共享会话。主机名检查未提供 DNS 地址级隔离。

## 07 · 六区导航与主题

[AppTabView](../Cloudn/App/CloudnApp.swift) 以 AppModel.selectedTab 统一键盘、深链与点按。紧凑布局保留访问过的导航栈，隐藏未选页面并阻止其触控与读屏。键盘出现时收起悬浮栏，减少透明度开启时改用实色。网盘与视频平台沿用同一组 AccountStore 和 PlatformLayout 偏好，备份与帮助由「我的」提供。

[AppPalette 与 PaletteStore](../Cloudn/Views/Components/Theme.swift) 为纸色、背景、分隔线、内容文字与图标提供明暗配对。主题标识写入 `paletteID`，首次升级保留原 `accentHex`。切换主题会恢复该主题的强调色，自选颜色可单独覆盖，继续使用原有对比度处理。外观跟随系统或独立设定。

## 08 · 内置插件与外部订阅隔离

[PluginHubView](../Cloudn/Views/Resolve/PluginHubView.swift) 只通过 [BuiltInPlugin](../CloudnKit/Sources/CloudnKit/Plugins/BuiltInPlugin.swift) 读取 CloudnKit 资源。每条规则包含版本、界面信息、预先审查的格式和示例。在本机限制输入字节数、JSON 深度和结果数。预览不选中任何结果，编辑输入和停用会使此前的异步解析结果失效。

选中项经 RuleCatalog.address 校验，使用单地址 restrictedURLs，不带账号和刷新来源。只允许前台单地址传输，拒绝重定向。域名格式检查无法证明服务归属或解析后的 IP 范围，下载前仍需核实实际目标。外部规则的安装、授权、版本和回滚沿用原有的独立流程，见 [插件清单与用例](../Examples/README.md)。
