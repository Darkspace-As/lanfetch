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
|界面|AppTabView 与原 SwiftUI 页面|首页、任务、平台、插件、设置使用系统 TabView。文件已并入任务，见第 07 节。iPadOS 18 起宽屏可适配侧边栏。系统导航和材质随系统渲染。保留深浅色、大字布局和减少动画处理，待 VoiceOver 实机检查|

## 02 · 身份与授权

冻结基线 0.5.1 (11)，显示“澜取”。主应用、分享和实时活动使用自动签名设置，团队留空。设备打包脚本关闭签名。需要开发团队注册标识和相应能力，确认目标前缀可用。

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

每个规则只允许一个明确 HTTPS 请求主机、默认端口和固定字段路径。v2 可单独声明一个成品主机。单次临时会话禁用共享 Cookie、缓存和系统凭据。表单只接收指定站点的一次性码，验证会话域、路径和时效，拒绝重定向。下载只接收核准的精确地址，不带解析登录头。停用后禁止继续从页面提交，新旧版本按校验值区分。网页与脚本执行未开放。DNS 层及局域网访问策略仍须独立复核后再扩展权限。

## 06 · 固定源和用户订阅

[RuleCatalog](../CloudnKit/Sources/CloudnKit/Plugins/RuleCatalog.swift) 固定到 [澜取清单 4543a7a](https://github.com/Darkspace-As/lanfetch/blob/4543a7a346883dadb4e204c6411e8950104c9da0/docs/examples/official.json) 及其编译期 SHA-256。旧 88eee39 地址保留为本地安装渠道标识。固定源只列本项目制作、已核对源码和授权的公开文件规则，不代理上游第三方插件仓库。清单更新通过新构建显式变更固定引用。自定义源按完整 URL 区分，最多 8 个，不自动刷新、安装或升级。

每个清单 ≤256 KiB、至多 64 项，必须提供唯一 ID、版本、名称、作者、许可、同站 HTTPS 包地址和 SHA-256。获取前后均核对选中条目。网络失败或格式错误保留上一次有效缓存，损坏的本地清单可单独重置。规则包按来源绑定，禁止同一 ID 跨源更新。安装时继续校验包内声明并要求确认，允许升级和明确回滚。用户源的元数据和摘要由发布者提供，未实现签名信任链，用户需自行核实来源和权限。清单和软件包禁止重定向、端口、IP 字面量、认证参数和共享会话。主机名检查未提供 DNS 地址级隔离。

## 07 · 五个栏目与任务内文件管理

[AppTabView](../Cloudn/App/CloudnApp.swift) 将首页、任务、平台、插件、设置的选择绑定到 AppModel.selectedTab，沿用 BookCraft 的原生列表和滚动边缘规范。iOS 26 采用系统材质，iOS 18 起支持 sidebarAdaptable，iOS 17 使用兼容 TabView。紧凑窗口没有溢出栏目。任务的三个分段共享一个 NavigationStack 与 filePath。平台进入个人盘、文件深链、完成通知都经 AppModel 指定目的分段，避免叠加第二个返回栈。

|目的地|入口和状态|
|---|---|
|首页|`lanfetch://home` 与 `lanfetch://resolve` 继续接收 text 或 url。系统粘贴交给原检测器，种子与 Metalink 沿用各自的文件授权。|
|任务|`lanfetch://downloads`、`lanfetch://tasks` 进入当前任务，`/completed` 指向历史。完成通知直接去已下载。新任务跳转清除筛选，以免被隐藏。|
|平台|`lanfetch://platforms` 和 `lanfetch://drives` 默认进入网盘，`/videos` 进入视频。平台及文件使用同一 AccountStore。|
|插件|`lanfetch://plugins` 只打开栏目，外部链接不会自动安装、解析或授权。|
|任务内的文件|`lanfetch://files` 与 `lanfetch://files/cloud`。AppModel.filePath 路由到原 MyDriveView 或本机目录。切换网盘账号时退回文件根，令牌续期保留当前目录。|
|设置|`lanfetch://settings` 兼容 `lanfetch://me`。主题、布局、备份、帮助和各设置分组直接进入。|

[TaskListQuery](../CloudnKit/Sources/CloudnKit/Download/TaskListQuery.swift) 从同一 DownloadStore 生成显示顺序。状态筛选只作用于未完成下载，上传仍由 UploadStore 管理。任务、历史分别选择排序字段，共享升降序和密度偏好，大小和完成时间未知的排最后。同组按首个匹配成员排位，展开只显示匹配成员，进度按整个组计算。排序不改变引擎优先级。已下载是任务记录，文件位置取自引擎与导出书签。文件页直接读取 Documents，系统相册和外部目录保持独立。

[AppPalette 与 PaletteStore](../Cloudn/Views/Components/Theme.swift) 为纸色、背景、分隔线、内容文字与图标提供明暗配对。主题标识写入 `paletteID`，首次升级保留原 `accentHex`。切换主题会恢复该主题的强调色，自选颜色可单独覆盖，继续使用原有对比度处理。外观跟随系统或独立设定。

## 08 · 内置插件与外部订阅隔离

[PluginHubView](../Cloudn/Views/Resolve/PluginHubView.swift) 只通过 [BuiltInPlugin](../CloudnKit/Sources/CloudnKit/Plugins/BuiltInPlugin.swift) 读取 CloudnKit 资源。每条规则包含版本、界面信息、预先审查的格式和示例。在本机限制输入字节数、JSON 深度和结果数。预览不选中任何结果，编辑输入和停用会使此前的异步解析结果失效。

选中项经 RuleCatalog.address 校验，使用单地址 restrictedURLs，不带账号和刷新来源。只允许前台单地址传输，拒绝重定向。域名格式检查无法证明服务归属或解析后的 IP 范围，下载前仍需核实实际目标。外部规则的安装、授权、版本和回滚沿用原有的独立流程，见 [插件清单与用例](../Examples/README.md)。

## 09 · 链接导入与授权

`RuleCatalog.obtainDirect` 复用匿名、限长、禁止重定向的清单网络路径。直链另存为 `direct:` 加完整 HTTPS 文件地址，沿用原 `catalogAddress` 可选字段和 RuleLibrary 的来源比较。文件格式、归档、用户提供的摘要、插件标识和版本校验通过后仍须审阅权限。外部包和随应用提供的原生来源在一级列表分区展示，包、开关、质量、回滚和订阅缓存位置不变。更新不会自动授予会话。没有可信摘要时无法仅凭散列确认身份。

## 10 · 输入和来源

[NativeSource](../Cloudn/Views/Resolve/SourceDirectory.swift) 从原生平台和视频可用性生成来源目录，账号页保留仅能登录的历史项。来源排序、停用和平台账号排序分别存储。首页不读取剪贴板正文做轮询。粘贴、分享确认和来源试用进入同一输入路径。专用适配先于普通直链。多个规则竞争同一地址时由用户决定。数组只在完整校验后展示，提交前再次核对安装版本。

直链和外部规则逐步使用 [DownloadPlan](../CloudnKit/Sources/CloudnKit/Plugins/SourceRoute.swift) 交接原有 DownloadRequest。可选 RuleOrigin 兼容旧任务。已授权且无登录、输入查询或同名歧义的规则可在满足版本和身份检查时重新取址。详见[规则规范](SOURCE_SPEC.md)。WebDAV 取址按协议、主机和URL 端口字段隔离 Basic 头。普通 HTTP 文件成品在最终发布前检查内容前缀。外部目录不可读时保留原记录，等待重新授权。

没有引入第二套账号、下载队列、索引或后台执行器。受限目标仍拒绝系统接管，以免丢失逐次请求的限制。仅 Wi-Fi 和自定义媒体处理仍按现有策略回到前台。待真机验证系统接管、进程终止、主动强退、切网和后台恢复的区别。未接入 BGContinuedProcessingTask。

## 11 · 成品关联与删除

在任务记录中增加可选 outputIdentity，记录系统卷号、文件号、创建时间（若有）、修改时间及大小。完成发布时记录，重新查找时逐层拒绝替代链接，核对当前文件属性。外部移动先在目标目录复制、发布，再由同一 DownloadEngine 回合核对记录、目标和原件，最后移除原件并切换身份。若提供商不能返回必要属性，保留原件并提示核对。

「仅删除记录」跳过文件删除。「删除任务和文件」仅在能重新确认原文件时才执行。遇到同名替代、无权访问、旧任务缺失身份或操作失败，保留这一条记录并提示改用系统文件管理。旧记录仍按原相对路径浏览，不能可靠判断它曾否被替换。属性检查无法排除并发替换，目录级身份也不能证明任意深度子项都未改变。文件系统变化可能造成保守拒绝。没有另建索引。

## 12 · 登录后继续原任务

[ResolveView](../Cloudn/Views/Resolve/ResolveView.swift) 收到小红书明确的登录响应时，仅在当前视图保存分享文字、可识别的展开后笔记地址和主账号的保存时间。关闭登录页时，取消或账号未更新则不入队。成功后沿用原生解析器，跳过旧解析缓存，保留笔记查询串。登录后再次受拒就停止。多个资源仍由用户选择。网页会话只用于笔记页，不附加到图片、视频或媒体探测。

单文件 115 分享在首页完成授权和重新取址，避免与 SwiftUI 导航进入目录的转场重叠。需要选择、补访问码或重新确认变动文件时才切换页面。[115 分享浏览](../Cloudn/Views/Resolve/ShareBrowserModel.swift) 重建会话后从根逐层验证文件夹 ID 和名称，再比对目标文件 ID、名称及大小。目录不符、文件被替换、登录失败均停止自动下载。115 的账号 Cookie 仅允许用于 HTTPS 的 115.com 及其子域，外部文件主机只使用取址接口返回的对象票据。网页登录和调试服务的账号互相隔离。

## 13 · 系统任务与分轨检查点

[DownloadEngine](../CloudnKit/Sources/CloudnKit/Download/DownloadEngine.swift) 每次向系统交接任务时生成 UUID。`DownloadItem.backgroundGeneration` 可空，旧记录缺失时继续使用四段任务描述。新系统任务在 `itemId|chunkIndex|offset|end` 后追加一段交接 UUID。启动时按整段任务描述核对。若只有部分分片仍在系统中，保留有效任务并重建缺失分片。全部缺失时由引擎重新调度。进度、失败和文件回调须匹配本轮计划。系统在途字节只作展示，分片写回仍需校验 HTTP 状态、ETag、Content-Range、文件长度及目标大小。

[MediaTools](../Cloudn/Services/MediaTools.swift) 合并前用合适扩展名为已下载的分轨创建临时硬链接，无法建链接时才复制。不会为了导出移动原件。视频和音频各自下载后检查空文件和 HTML 页，再持久化阶段。恢复时检查工作文件是否还在，丢失音轨时从音频阶段继续。合并取消或失败时删除当轮不完整输出，保留有效分轨。只有在确认轨道时间重叠且输出可读到音视频两轨时才交给引擎发布。此路径针对独立轨道，不处理通用 MPD。

## 14 · 验证记录与交接时序

[TransferEvidence](../CloudnKit/Sources/CloudnKit/Support/TransferEvidence.swift) 仅接受事件枚举、来源类别和数值。开启后以序号替代任务 ID，仅内存保存映射。缓存保留一小时内最多 240 个事件，结束后仍可手动分享和清除。重启后读回旧事件，后续事件分配新序号。开启验证时首页绕过短时解析缓存，以便观察真实请求。数据保护状态变化与后台会话写回是独立事件。

若应用在 Range 探测完成前进入后台，引擎按已有的进度刷新时钟及挂起前的最后一次检查补交任务。只接管已有分片计划且符合系统传输条件的任务。分段写回事件发生在响应、身份、偏移和字节核对完成之后。小红书与 B 站单文件可携带匹配来源的固定公开首页 Referer，不能携带登录凭据、任意页面路径或查询串。双轨合并、仅 Wi-Fi 及受插件网络限制的任务保留前台边界。
