# 测试报告 · 2026-12-26

## 0.5.1 (11) · 合轨与公网续传复测

[构建 11](https://github.com/Darkspace-As/lanfetch/commit/1fa09fd8b133a0f198e22a3c66875274896e1cdf)从下方构建 10 继续，登录和下载引擎不变。合轨成品的每条轨道都必须有正时长和实际载荷。遇到空的时间缓冲区继续读，读到有效媒体数据才认可，失败后保留原始分轨。未运行新的界面截图和交互测试，附录中的界面取自同版构建 10。

- [Release 设备包](https://github.com/Darkspace-As/lanfetch/actions/runs/51835297240/job/160253265445)由 Xcode 26.3 构建。已校验主应用、分享扩展与实时活动扩展的版本号 0.5.1、构建号 11、arm64、iphoneos 和 iOS 17.0 最低版本。三者均未签名。已核对 16 个提取器、3 个规则源与内置清单。`LanFetch.ipa` 共 13,409,469 字节，SHA-256 为 `62e6ef517a13fd4cd58917914284b9867e46fe287dec3af5a5baa2079e037144`。
- [核心回归](https://github.com/Darkspace-As/lanfetch/actions/runs/51835297240/job/160253265224) 690 通过、4 项按条件跳过、0 失败，另测固定源成功。逐类结果与上一构建一致。真实分享与条件测试复用下方构建 10 的测试，未把这些结果重复算作本轮新样例。

### 构建 11 双设备结果

[最终双设备复测](https://github.com/Darkspace-As/lanfetch/actions/runs/51844624550/job/160283070941)通过。两台设备均首次完成 115 与小红书的本地网页登录、自动重试、凭据隔离和成品字节检查，WebDAV 也通过。B 站回环样例各得到 48 个视频、95 个音频有效样本，拒绝无音轨输入。公开 HTTPS 文件的系统后台会话分别从 **98,286**（iPhone）、**2,097,152**（iPad）字节处收到并写回 206，成品 20,520,960 字节，SHA-256 与下方独立下载一致。回环重启检查也通过，暂停点分别是 1,638,400 和 1,048,576 字节，结果文件各 9,437,231 字节。额外的 npm 规则样例在 iPhone 通过，iPad 这次无产物，CI 警告，未计通过。前两次 iPad 曾通过，原因未确定。没有在真机执行过本次安装或锁屏。

[首轮模拟器作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51835297240/job/160253265485)中，iPad 的 115 检查未通过，因此整项失败。各项目独立核对如下。

|项目|iPhone|iPad|
|---|---|---|
|B 站解析、双轨下载及 AVFoundation 合轨，本地 H.264 与静音 AAC 样例|2 秒 MP4，4,394 字节。48 个视频和 95 个音频样本。另有 5 个视频与 2 个音频空缓冲区。缺音轨反例通过。|同样得到 4,394 字节，音视频有效样本和空缓冲区数量一致。缺音轨时保留原分轨，无错误成品。|
|公开 HTTPS 文件，暂停并终止测试进程，重新打开后由后台 URLSession 下载|系统从 98,295 字节写回 HTTP 206|系统从 341,412 字节写回 HTTP 206|
|完整性|20,520,960 字节，SHA-256 与独立下载一致|20,520,960 字节，SHA-256 与独立下载一致|
|本地回环暂停、恢复和系统后台回写|暂停 1,048,576 字节。重启后非零续传，9,437,231 字节全量对比通过|同左|
|本地 WKWebView 登录返回、自动解析、下载与落盘|115 与小红书通过|小红书通过。115 未见登录页或取址请求，超过等待时间，无输出。未把此现象归因于真实 115 平台。|
|其他|WebDAV、npm 的固定包与主题、记录恢复通过|同左|

[同提交重测](https://github.com/Darkspace-As/lanfetch/actions/runs/51835297240/job/160269564242)的 iPad 115 回环登录和文件比对通过，iPhone 的 115 本次未见登录页请求。iPhone 公网任务从 275,966 字节续传并通过摘要，iPad 公网文件在采到暂停点前就已完成，未作为断点通过。两台设备 B 站有效样本数、空缓冲区数和缺轨拒绝结果与前次一致。

[模拟器驱动修正](https://github.com/Darkspace-As/lanfetch/commit/6b297db59dceee30b2d29f9b6a443508714dcf4c)将登录输入安排到前台窗口激活后，改用下载引擎进度流驱动手动暂停，去除主线程定时轮询。用 WSL 单独运行该观察逻辑，在真实文件的 374,783 字节处成功暂停。仅改动 Debug 模拟器入口和脚本，不改变构建 11 设备包。

上述后台测试由模拟器显式发起交接，验证后台会话真实请求及文件写回。没有模拟真实锁屏、进程被系统回收或用户从多任务界面强制退出。双轨样例不含用户的实际视频，原短链独立验证结果见下方。

[构建 10 定向检查](https://github.com/Darkspace-As/lanfetch/actions/runs/51830464304/job/160245181863)在双设备都读到了 2,846 字节视频和 2,300 字节音频。失败发生在 AVFoundation 导出后的样本检查，首个读取结果未通过，原判定过早。iPhone 模拟器的公网测试从 95,661 字节恢复，系统 206 写回，最终 20,520,960 字节的 SHA-256 通过。iPad 模拟器只留有上一个任务的记录及启动事件，无新任务入队证据。现按测试启动标记检查，测试尚未进入才重新启动一次，已进入的失败不被跳过。

## 0.5.1 (10) · 真站、断点与设备核验

[构建 10 代码](https://github.com/Darkspace-As/lanfetch/commit/4ddb0ec0e7ed6580ef395d0ce351588fd254cfd8)从 [998a24a](https://github.com/Darkspace-As/lanfetch/commit/998a24abc75d0fa3328354a865654563f0d927fe) 接续。本机为 Windows 与 WSL Swift 6.1.2。只在工作区以外的本机临时测试进程中读取授权分享，测试结束清除临时成品和输入。未将分享、访问码、临时链接、账号或原视频交给 CI。

### 真实链接

|来源|测得结果|仍缺证据|
|---|---|---|
|115 分享|从原分享解析访问码，打开分享、列出唯一的 PPTX 文件。游客取址返回 990001。|尚未在澜取内通过该平台登录，未取得用户文件。外部工具的账号不能用于验证 iPhone 应用会话。|
|小红书|短链已展开，站点要求登录，原生解析器保留了展开地址和登录状态分类。另测游客首页返回 200，落到登录页且登录标志为假。|未登录真实账号，未取得该笔记成品。登录后需保留原查询串重新请求，多图需要选择。|
|哔哩哔哩|原短链获得两档，自动选择 480P。修改前暂停在 1,611,461 字节。移除媒体请求的 Cookie 后再次通过。交付源码的最终测试暂停在 868,043 字节，继续后视频 20,078,918 字节、音频 4,598,585 字节。合并成品 24,786,072 字节，两轨完整解码通过。|使用 CloudnKit 下载和现有合轨回调，在 WSL 以 FFmpeg 7.0.2 直接封装，分别映射音视频并以 -xerror 完整解码。没有将 FFmpeg 打入 App。暂停后完成不单独作为非零 Range 的证明。真机 AVFoundation 的原视频仍待用户检查。|
|[公开 HTTPS 文件](https://raw.githubusercontent.com/Darkspace-As/lanfetch/998a24abc75d0fa3328354a865654563f0d927fe/docs/ui-v4/iPhone-springboard.png)|限速 256 KiB/s，真实下载到 131,063 字节后暂停。重建引擎读回 131,063，从相同偏移收到通过 ETag 和 Content-Range 核对的 206。落盘 2,789,836 字节，SHA-256 与原文件一致。|这是本机前台真实续传测试，不代表 iOS 锁屏。|
|[较大直链 · Python 官方源码压缩包](https://www.python.org/ftp/python/3.12.10/Python-3.12.10.tar.xz)|首页使用的 DetectedInput.detect 识别为直链，DownloadPlan.direct 入队，单连接 512 KiB/s。暂停后重建引擎，读回 1,144,831 字节，在相同位置收到已核验的 HTTP 206。最终 20,520,960 字节，和 Windows 独立整文件下载的 SHA-256 一致。|只下载和校验文件，不安装、不执行。此处为 WSL 前台，iPhone 可用同一文件测试锁屏。|

图片 SHA-256 为 `c5b42267e1aca8c0e235b5e1305c284fcd4f386f04c590b311a30853b8a11dd9`。压缩包 SHA-256 为 `07ab697474595e06f06647417d3c7fa97ded07afc1a7e4454c5639919b46eaea`。B 站媒体请求前后只记录会话头是否存在。取元数据和授权取址仍走平台接口。

### 核心回归

本机和 [GitHub Linux 作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51816611110/job/160193690827) 各运行默认 694 项，690 通过、4 项按条件跳过、0 失败。新增验证覆盖探测中切后台、单段小文件重开及续传、115 返回短文件、账号校验、B 站音轨候选、媒体请求头和验证记录隐私。第一次定向测试的登录页面样例缺少 script 结束标记，补全后全量通过。Swift 源码语法、模拟器脚本和内嵌 Python 均已检查。

四项条件测试在本机另外全部通过，包括独立 WsgiDAV 回环服务、固定源订阅校验、GitHub 目录与 raw 和 Release、登记源产物核验。CI 另跑了固定源订阅。详见[逐类记录](CORE_TESTS.md)。

### 模拟器

[5 项 XCUITest](https://github.com/Darkspace-As/lanfetch/actions/runs/51816611110/job/160193690760) 在 iPhone 模拟器上全部执行通过。验证了手动开启记录和清除、设置和导航、粘贴和导入、任务排序与预览、插件管理。实际行坐标表明切换顺序时 Alpha 与 Zeta 互换。

[首轮双设备作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51816611110/job/160193690491)无可用的 macOS arm64 执行机，调度取消，未运行测试。在同一代码提交上单独补跑[双设备作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51816611110/job/160203637856)。

Apple 专项 26 项，23 项通过，3 项联网测试按环境跳过。双设备均完成启动、任务恢复、账号备份往返、收藏与主题恢复、WebDAV、npm 实际下载和以下本地测试。**此次双设备作业整体失败**，成功的分项和不通过的分项分别列出。

|检查|iPhone 与 iPad 观察|
|---|---|
|115 与小红书回环登录|未授权先被拒，WKWebView 登录，校验、重试、带会话解析和落盘的顺序已检查。115 写入 4096 字节，小红书成品与本地 MP4 逐字节一致，媒体请求不含账号。真实用户登录仍需真机验证。|
|暂停后强制结束测试进程，重新打开并交给系统|两台设备分别在 1,376,256 和 589,824 字节处暂停。恢复位置与写回的 HTTP 206 起点一致，回环文件各 9,437,231 字节全量比对通过。没有在传输过程中模拟用户划掉 App。|
|本地双轨和公网传输|两台设备均无合轨成品，未看到可用的公开图片暂停点。前者触发失败，后者当时只发出警告。不能据此推断为源站故障。|
|截图|作业仍采集到 44 张，已核对包摘要，离线索引的 22 组切换、缩放、关闭与小屏宽度检查通过。|

[定向测试改动](https://github.com/Darkspace-As/lanfetch/commit/8e645d95df71ea4a717c7de903523aac9d266112)只涉及模拟器 Debug 分支、服务样例和测试脚本。加入区分媒体取址、分轨下载和合轨的事件，公网改用上述 20,520,960 字节的源码压缩包，单连接单分片，缺少非零续传证据即失败。未改变设备包代码。为单独核实音轨选择，在临时 WSL 源码副本启用模拟器的两条回环 URL 和测试 API，对照只有数字档位的旧样例和声明 AAC 的新样例。两者均下载 2,846 和 2,300 字节的分轨，经本机 FFmpeg 合轨、解码通过。只启用 API 未启用回环媒体地址时会尝试 HTTPS 连接该本地 HTTP 服务，该次对照未计入。

### 构建 10 设备包（已替代）

[设备构建](https://github.com/Darkspace-As/lanfetch/actions/runs/51816611110/job/160193690742)以 4ddb0ec 使用 Xcode 26.3 生成 0.5.1 (10) Release。CI 只存放加密中转件。解包后在本机复核 SHA-256、ZIP 结构、可执行权限、iOS arm64 平台以及三个可执行文件均未签名。主应用、分享与实时活动扩展的版本均一致，支持 iOS 17 及以上 iPhone 和 iPad。16 个工具、3 个规则源和清单与源码逐字节相符。

`LanFetch.ipa` 共 13,409,717 字节。SHA-256 为 `3d28c7b7d5df781cb40eaffd7ff6253e391ffefd4e4501981d15efa15d3619ea`。重新签名会改变该值。升级前先备份，沿用原签名身份、实际应用标识、App Group 与钥匙串权限，并同时签名两个扩展。

### 真机复验

在「设置 → 存储、缓存与诊断 → 下载验证」开始记录。逐条粘贴 115、小红书与 B 站的原始分享。检查登录后是否只重试一次、原文件是否可打开、多图是否正确列出。B 站保持前台到合轨完成，试听开头、中间、结尾并拖动进度。另选有权下载的大型普通 HTTPS 文件，手动暂停和继续，再在下载中锁屏一至两分钟。不要杀掉应用。

关掉记录，使用「分享脱敏结果」。附上锁屏时长和能否打开或播放即可，无需原始日志或凭据。要区分系统交接、受保护数据可用性变化、实际分段写回和最终落盘。回到前台后才投递的回调不足以证明锁屏期间完成，系统也可能不投递锁屏通知。当前主机未连接 iPhone，未验证锁屏、系统回收、手动强退续传和签名覆盖安装。


## 0.5.0 · 登录、双轨和断点

[首轮代码](https://github.com/Darkspace-As/lanfetch/commit/d9557f87de2cf48e4c848940b9c369f835dc8511) 从 [0544545](https://github.com/Darkspace-As/lanfetch/commit/05445458429925612e9a2e10d74f6caa6fc4b6c4) 接续。[构建 9](https://github.com/Darkspace-As/lanfetch/commit/bd36f456904cd0e2d62676352bf06972a02e2009) 改为在首页继续 115 单文件登录和下载。两次构建的 CloudnKit 生产代码相同。无人值守测试只使用隔离的本地账号和自制媒体，未向 GitHub 发送个人分享、访问码或账号。

### 最终结果 · iPhone 与 iPad 同轮通过

[双设备下载专项](https://github.com/Darkspace-As/lanfetch/actions/runs/51811935612/job/160178728490)使用 Xcode 26.3，应用及扩展与构建 9 为同一份源码，运行的是 Debug 模拟器包。以下各项在两台设备均首次通过，没有触发超时重开。前几次登录检查间歇失败的原因尚未完全确定。页面改用服务器设置的 HttpOnly 会话后，仍需单独验证正式站点和真实账号。

|检查|iPhone 模拟器|iPad 模拟器|核对依据|
|---|---|---|---|
|115 单文件|6.0 秒，4,096 字节|7.0 秒，4,096 字节|游客拒绝、打开登录页、校验账号、重新取址、文件仅携带对象票据、内容比对、退出账号|
|小红书笔记|6.7 秒，1,684 字节|6.8 秒，1,684 字节|游客拒绝、打开登录页、校验账号、原查询串再次取笔记、媒体无网页会话、与静音 MP4 一致、退出账号|
|B 站样例|4,394 字节|4,394 字节|AVFoundation 合轨、音视频样本、时长和缺音轨反例|
|断点与后台会话|暂停在 1,638,400 字节|暂停在 524,288 字节|重开读回同一位置，系统 URLSession 收到非零起点的 206，逐字节校验 9,437,231 字节|

耗时自启动命令返回后开始计，仅说明本地测试运行情况。两台设备还通过 WebDAV 回环下载、公开 npm 文件真实联网及 SHA-256 核对、旧深链、账号备份、收藏历史、任务归档和主题恢复。苹果主机的 26 项专项测试中 3 项按条件跳过，0 失败。

### 构建 9 · 设备包与模拟器

- [设备构建](https://github.com/Darkspace-As/lanfetch/actions/runs/51792134723/job/160115707320)使用 Xcode 26.3、Release、iphoneos。下载 GitHub 加密归档并验证摘要后本机解密。LanFetch.ipa 共 13,339,624 字节，SHA-256 `d40de94fa1f91dc7ff307ac6b46f319185940e9a0b4bd32103309ae595ef5dfc`。主应用和分享、实时活动扩展均为 0.5.0 (9)，arm64、iOS 17+，无代码签名及描述文件。检查图标、三项声明源、十六项工具、无测试包或测试媒体、设备二进制无模拟器用登录标记。未安装到签名真机。
- [核心作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51792134723/job/160115707028) 687 项，4 项显式跳过、0 失败，固定源联网另测通过，见[测试索引](CORE_TESTS.md)。[iPhone 17 Pro 点击测试](https://github.com/Darkspace-As/lanfetch/actions/runs/51792134723/job/160115707183)在 iOS 26.2 四项通过，涵盖剪贴板、任务排序、完成文件预览、平台、文件、插件和主题。截图包共 42 张，离线图集逐项打开 21 组原图并验证弹窗与小屏宽度。
- [首轮下载检查](https://github.com/Darkspace-As/lanfetch/actions/runs/51792134723/job/160115706778)有三项缺文件和标记，作业失败。iPad 115 已经过游客取址拒绝、登录页、验证账号、再次取址、仅带对象票据取回 4,096 字节，再退出登录。两台均通过小红书授权、静音 MP4 比对、WebDAV、npm 和暂停。iPhone 通过双轨合并，iPad 通过后台 206。失败的 iPhone 115 在 13:48:23 UTC 才请求登录页，13:48:25 检查就结束了。iPhone 续传及 iPad 合轨也未在首轮时限内产生可核实成品。仅此不足以判断三项失败的具体原因。
- [测试脚本调整](https://github.com/Darkspace-As/lanfetch/commit/872e1fd592a3ee6faed1b0f697e9cb1201f7e4a4)仅修改工作流和外层模拟器脚本。每项冷启动到验收的上限改为 360 秒，分别记录耗时、文件、标记及是否读回断点。`[transfer-check]` 可以单独验证下载，省去同一构建的重复截图。未修改应用、扩展、核心库、验收字节、网络超时或 IPA。

### 构建 9 · 定向复测

在[第一次定向复测](https://github.com/Darkspace-As/lanfetch/actions/runs/51801009368/job/160143993125)中，两台设备均观察到 115 先拒绝游客、打开测试登录页、验证账号、授权成功后取址，文件请求仅携带对象票据。两台均输出 4,096 字节并与样例比对一致。两台的 B 站样例均导出 4,394 字节 MP4，两轨样本读取完毕，时长在 2 秒 ± 0.15 秒内，缺少音轨的反例也通过。iPhone 和 iPad 分别从 1,114,112 和 589,824 字节恢复，收到非零偏移的 206 并校验 9,437,231 字节。首次构建 9 检查中的三项失败均在此次复测通过。

这次作业依旧失败。小红书在两台模拟器上均未记录到登录页请求，文件与标记缺失。与首轮结果不同，不能断言延长等待时间解决了所有问题。另有 iPhone 未拿到 npm 联网样例的警告。相同提交的[核心作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51801009368/job/160143993421)通过普通回归后，单独验证固定源时报告「插件响应无效」。本机立即单跑相同在线测试通过。

[第二次定向复测](https://github.com/Darkspace-As/lanfetch/actions/runs/51801009368/job/160160375768)使用同一提交、另一组模拟器主机。两台的小红书均通过授权、重试、媒体凭据隔离和 MP4 字节比对。WebDAV、内置 npm 规则联网下载和 B 站双轨导出均通过。iPhone 从 1,441,792 字节、iPad 从 1,703,936 字节恢复，均获得有效 206 和一致的最终文件。[核心作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51801009368/job/160160375531)也通过固定源联网测试。模拟器作业仍失败，115 在 iPhone 请求了登录页但未观察到校验账号请求，在 iPad 仅观察到未登录取址。两台都没有 115 成品或完成标记。不能用前一轮成功覆盖本次失败。

### WebKit 会话检查

[测试改动 efe1f77](https://github.com/Darkspace-As/lanfetch/commit/efe1f773af7c7be909d65aaaef4f518afa236210) 仅涉及模拟器脚本和本地测试服务。登录页通过 HTTP 响应设置 HttpOnly 会话，页面脚本无法读取。授权须经过 WKHTTPCookieStore 和账号验证。两次网页登录之间执行合轨测试。脚本按启动前的日志偏移只读固定事件，避免复制原始日志。

应用登录页在 20 秒无响应时停止加载。外层脚本只能观测，等待 360 秒并不能让页面恢复。仅日志明确记录登录页超时、无 HTTP 响应、未完成加载且无文件和标记时，脚本才记录警告并重开一次同一条输入。已得到响应的失败、字节不符、账号校验失败均不自动重跑。本机检查了两个登录页的 HttpOnly 响应头，模拟超时、错误文件、正确文件三种验收分支，另跑六项登录与恢复回归均通过。

[最新核心回归](https://github.com/Darkspace-As/lanfetch/actions/runs/51811935612/job/160178728853)执行 687 项，4 项按环境跳过，0 失败。单独开启固定源的联网检查后，通过真实队列下载和文件校验。

### 真站条件

- 115 授权样例从粘贴解析到列出唯一文件，未登录取址仍返回 `990001`。独立工具的登录态没有导入应用。真实用户登录后能否拿到此文件仍需在澜取内验证。
- 小红书同一条分享短链，一次匿名访问得到 5 个媒体条目。准备逐项下载时重新解析，站点要求登录，应用正确区分为登录请求。没有取得可核验的真站成品，不据此宣称免登录或整个平台可用。
- 哔哩哔哩上版真站样例的两轨在测试主机合并过。本次 iOS 测试使用本机站点响应格式和自建分轨，未把真站媒体上传至 CI。要验证指定作品在真机合轨的结果，需在设备上粘贴有权下载的分享，检查视频和音频、时长、拖动及导出。

### 本机与核心

Windows 主机上的 Linux Swift 6.1.2 首轮执行 687 项，683 通过、4 项按环境跳过、0 失败。随后独立 WsgiDAV 4.3.3 互通脚本，以及三项显式联网用例全部通过。三项分别验证固定源成品、公开仓库与 Release 附件、npm 和 PyPI。后台队列测试包含同长度新 ETag、不支持 Range、已落盘范围、进程重开及部分任务丢失。首次定向测试误将两份样例大小写反，改用原始文件逐字节比较，再次执行通过。构建 9 提交前还单跑了六项登录、分轨与断点用例，全部通过。

- [传输用例](../CloudnKit/Tests/CloudnKitTests/DownloadEngineTests.swift) 先走游客请求，再更新同一凭据存储。115 校验 4,096 字节文件，小红书验证查询串和成品字节。媒体服务器拒绝收到网页会话。分轨测试覆盖 HTTP 200 登录页、合并中暂停、重启后补音轨、导出失败不发布及保留原视频。
- [后台用例](../CloudnKit/Tests/CloudnKitTests/BackgroundHandoffTests.swift) 模拟重启时只剩一个系统任务，核对只补缺失分段，旧交接的失败与写回均无效。回写全部段后逐字节校验。
- [模拟器脚本](../scripts/simulator.sh) 先让干净设备启动真实应用，再由首页处理固定输入。测试网页只允许回环连接，登录页设置隔离测试会话，原生 WKWebView 捕获、账号校验、授权重试、引擎落盘及退出登录均需完成才写入通过标记。脚本分别检查标记和文件。分轨输入为 [H.264 与静音 AAC 样例](OPEN_SOURCE.md)，AVAssetReader 读取所有样本，并验证缺音轨时拒绝生成结果。
- 续传测试在引擎暂停后终止模拟器应用，重启时要求持久化字节数与暂停时相同，再显式交给真实后台 URLSession。要求下载代理收到非零偏移的 206，最终文件与 9,437,231 字节期望值完全相同。未模拟用户强退后系统自动继续下载、锁屏、真机系统回收进程、蜂窝切换或长时间后台执行。

### 构建 8 的复现与修正

[模拟器作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51783491387/job/160088139667)在 iPhone 通过 115，iPad 的同一项在时限内缺少文件或完成标记，该次作业失败。原检查未区分两者，不能仅凭日志断言失败原因。原路径先导航到目录再立刻呈现登录页。构建 9 让单文件直接在首页处理，保留多文件目录和补码流程。测试服务按阶段记录是否收到登录、授权和对象票据，验收脚本分别报告文件与标记状态。

同次测试中两台设备均通过小红书本地网页登录、MP4 校验和 AVFoundation 双轨导出，输出均为 4,394 字节。iPhone 在 720,896 字节、iPad 在 1,507,328 字节暂停，重启后均得到系统 206 和完整成品。另有[点击测试](https://github.com/Darkspace-As/lanfetch/actions/runs/51783491387/job/160088139369)四项通过。构建 8 不作为最终交付版本。

## 0.4.0 (7) · 真站与文件验证

[核心提交 7285e31](https://github.com/Darkspace-As/lanfetch/commit/7285e31aa5d9e8b91023c04c962e8f826d447b54) 在 Windows 主机的独立 Linux Swift 6.1.2 环境中复测。[最终代码 b494565](https://github.com/Darkspace-As/lanfetch/commit/b494565639ebef6399afe6f5c2f08ba124001c28) 仅调整应用交互、提示、构建号与 XCUITest，CloudnKit 字节未变。授权样例仅交给本机解析器，未把原链接、访问码、文件或账号带入仓库与 CI。结果是当时该样例的观测，不推算平台成功率。

|来源|实际经过的步骤|结果与边界|
|---|---|---|
|115 分享|原生识别链接和访问码，打开会话，列出单一 PPTX，尝试获取下载地址。|未登录请求返回 990001，未取得文件。代码在此进入应用内登录，登录返回后核对文件 ID、名称和大小再重试。未验证真实登录后的取址。|
|抖音|公开短链展开，原生分享页解析，返回两个画质，按推荐项构造 DownloadRequest，DownloadEngine 写入文件。|成品 8,413,772 字节，MP4 文件头及完整解码通过。未测试 iOS WebKit 分支、账号专属内容和主页分页。|
|哔哩哔哩|短链展开，原生解析出两档双轨资源。下载推荐档视频轨 20,078,918 字节、音轨 4,598,585 字节，合轨后发布。|输出 24,786,072 字节并完整解码。Linux 上通过原有 TrackMerger 回调接入测试用 FFmpeg 7.0.2，不重新编码。iOS 仍使用 AVFoundation，设备实测待补。|
|小红书|短链识别与访问笔记页。|返回登录要求，无有效媒体地址。需在澜取登录后重试原分享，未下载。未绕过登录。|
|WebDAV|在本机独立 WsgiDAV 4.3.3 服务上用临时 Basic 账号建目录、PUT、PROPFIND、HEAD、Range GET 与整文件 GET。|含中文和空格的路径能从粘贴地址定位，重取一致。成品与自制 1,684 字节静音 MP4 逐字节相同。用户 NAS 和实际外网未测。|

### 复现与回归

- [核心测试](../CloudnKit/Tests/CloudnKitTests/DownloadEngineTests.swift) 用本地服务测试 115 错误码、目录、带 Cookie 取址和 4,096 字节成品。另用三种本地视频响应跑选择、建任务、成品校验，静音样本 SHA-256 为 `c2835fcfbe25fe7bbacf3a45b0cee20459aaf6377729c5940b8432dfafbe02f1`。这些本地响应不计入真站。
- 在独立 Python 环境中安装 `WsgiDAV==4.3.3`，从仓库根执行 `python3 CloudnKit/Tests/Server/verify_webdav.py`。只监听本机随机端口，临时目录和认证信息随测试释放。第一次用 wsgiref 时 PUT 读不到 EOF，给测试服务按请求体长度限制流后全流程通过。
- 本机全量打开[三个联网开关](SOURCE_MIGRATION.md)，682 项中 681 项通过，跳过的独立 WebDAV 用例再由专用脚本运行通过。首次回归中 Nextcloud 样本仍预期空 token，已核对新账号摘要，并补测同一用户换密码与切换用户的差异。GitHub [核心作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51769872530/job/160044399386) 默认 682 项中 4 项按环境跳过，0 失败，固定源联网用例另跑。
- [源路由测试](../CloudnKit/Tests/CloudnKitTests/SourceRouteTests.swift) 使用应用内三份原包访问 npm、PyPI、GitHub Contents。网络样本和摘要沿用下节。另测直链原始 JSON 摘要、BOM、路径下标、跨域拒绝、停用与卸载、回滚及更新统计。规则订阅与平台登录彼此独立。

### Apple 验证

[构建 7 模拟器](https://github.com/Darkspace-As/lanfetch/actions/runs/51769872530/job/160044399383)通过主应用与扩展编译。iPhone、iPad 各自下载并比对 5,242,919 字节文件，重开后核实完成状态。两台模拟器均用首页入口验证 WebDAV 账号配置与退出、115 单文件分享，各自核对 4,096 字节回环文件。另经首页使用随包 npm 规则联网取得 is-number-7.0.0.tgz，SHA-256 通过。未向模拟器注入外部安装包。截图见[图集](ui-v4/README.md)。

[交互作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51769872530/job/160059376846)在 iPhone 17 Pro 模拟器、iOS 26.2 上运行四项 XCUITest，xcresult 显示 4 项通过、0 项失败。覆盖空输入的粘贴标签与按钮宽度、WebDAV 入口返回、Metalink 子菜单、剪贴板到已下载文件、排序与预览、插件订阅与导入导航、本地工具选择、平台与文件切换和横屏主题。首次作业因未分配到 Mac 取消，仅重试交互作业，设备包未重建。

### iOS 设备产物

[构建 7 设备作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51769872530/job/160044399164)以 Xcode 26.3、Release、iphoneos 构建。对下载产物先核对 GitHub 压缩包摘要，再在本机解密并核对构建日志中的 IPA 摘要。主应用、两个扩展均为 0.4.0 (7)、最低 iOS 17、arm64、设备平台，无签名与描述文件。核对图标文件、SwiftPM 资源及原包字节，排除测试目标。大小 13,299,972 字节，SHA-256 `1d99d2eb34da5fd32d72b05a3076708f1b0a4803774cdadbc7e0d8bf98e817a7`。尚未在签名真机安装。

## 0.3.0 (5) · 来源与传输

[开发分支](https://github.com/Darkspace-As/lanfetch/tree/feat/lanfetch-ui-rebuild) 从 [2e9d0d6](https://github.com/Darkspace-As/lanfetch/commit/2e9d0d61ae8d5d55edb0178e67cba912cf578ea2) 接续。以下键入、安装、传输和文件证据分开记录。较早版本的截图和测试仅作历史参照。

### 起点与失败复现

|阶段|复现条件与旧行为|本轮修复与核对方式|
|---|---|---|
|输入与匹配|安装一个匹配 JSON 接口的规则，首页将同一链接视作普通直链。16 个内置工具均从文本取目标。|[ResolveView](../Cloudn/Views/Resolve/ResolveView.swift) 路由检查已启用版本，匹配冲突可选。停用、重开、相似域、错误路径由 [SourceRouteTests](../CloudnKit/Tests/CloudnKitTests/SourceRouteTests.swift) 验证。|
|资源与取址|旧单步仅能读取一个地址，无法表示 PyPI 的多文件和独立成品主机。|增加 JSON 数组、字段、目标域、大小与摘要。测试拒绝部分越权的数组、重复项、空数组、未知步骤、错误引擎版本。无查询且无登录的唯一文件可重取。实际过期触发的全链路尚待设备验证。|
|WebDAV 取址|自有服务器在 HEAD 后跳到同主机另一端口。旧测试拿到了不应发出的 Authorization。|[WebDAV](../CloudnKit/Sources/CloudnKit/Share/WebDAV.swift) 只在同源保留认证头。跨端口、跨主机、查询值及完整文件场景通过。旧测试失败，修复后同一断言通过。|
|传输与保存|文件名 movie.mp4，响应 200 且标为二进制，正文实际为带 BOM 的登录页。旧逻辑未进入失败状态。|[DownloadEngineTests](../CloudnKit/Tests/CloudnKitTests/DownloadEngineTests.swift) 中 testDisguisedLoginNeverPublished 先失败后通过。验证未发布、同任务换址重试成功。普通文件发布前读取至多 4096 字节查明显 HTML 标记，刻意下载网页的扩展名例外，不能识别所有伪装错误。|
|合并与打开|双轨音视频合并失败可能回退为无声视频。历史完成后文件被移动，仍显示可用。|双轨失败保留轨道供重试。重入已下载、应用激活、刷新或更新目录时重查文件，缺失提示或重新授权。合并失败和真实文件提供商撤权待真机复验。|

### 本机与 Linux

- Windows 工作站的隔离 Ubuntu 24.04 / Swift 6.1.2 环境，使用项目回环服务和 `LANFETCH_GITHUB_TEST=1 LANFETCH_REGISTRY_TEST=1`。首次复测 [c53d57f](https://github.com/Darkspace-As/lanfetch/commit/c53d57f7fa0268b1fea7efbf844a035ddbef7c1c) 对应 671 项中 670 通过、1 跳过、0 失败，105.24 秒。应用、扩展及 UI 测试另做 Swift 语法检查。
- 本机单独联网复验固定快照遇到 raw.githubusercontent.com HTTP 503。GitHub 测试中也曾遇到固定 SHA 的 raw 链接返回 503。实际公共文件使用开发分支 URL 并核对已知字节摘要。生产固定清单仍锁定提交和摘要，未降低校验要求。
- [GitHub 核心作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51728411922/job/159911479617) 常规运行 668 项通过，跳过 3 项显式联网检查，无失败。另启用 testFirstPartyOnline，固定清单与公开示例通过，1.022 秒。三个新包均用仓库 ZIP 按固定清单核对 SHA-256、解包对照 JSON、安装并重开。独立请求各自的固定 raw 路径，本机取到 npm 与原示例包且校验相符，PyPI、GitHub Contents 和清单本身返回 503。三份包可直接从交付件经文件导入。安装来源绑定，切换渠道前需明确移除旧安装。
- 复测命令与接口限制见[迁移记录](SOURCE_MIGRATION.md)。以下为 Swift 测试实际等待 DownloadEngine 完成、取文件并校验 SHA-256 的结果。仅使用公开无需账号的包和附件。资源内容没有执行，文件数不代表平台数。

|来源与测试输入|实际文件|字节|SHA-256|
|---|---|---:|---|
|npm 规则 · `https://registry.npmjs.org/is-number/7.0.0`|is-number-7.0.0.tgz|3730|`7b75c1057198cf97696909a9bee176c9c5e9bcb5b03bf3ecef2f484defadd51e`|
|PyPI 规则 · `https://pypi.org/pypi/six/1.17.0/json`|six-1.17.0-py2.py3-none-any.whl|11050|`4721f391ed90541fddacab5acf947aa0d3dc7d27b2e1e8eda2be8970586c3274`|
|同一次 PyPI 解析的另一资源|six-1.17.0.tar.gz|34031|`ff70335d468e7eb6ec65b95b99d3a2836546063f63acc5171de367e834932a81`|
|原生 GitHub · jq 1.7.1 Release 附件|sha256sum.txt|2129|`f1f692fe9f923a4f5c6741729fb5931212ebccfff976225feb7a2ccec8635da4`|
|原生 GitHub · 本仓库 raw|LanFetch.meta4|878|`34377f990726ee286a738f422a198bed699fc1aa7d2a9dc5ecab16fbb5e94113`|
|Contents 规则 · 同一文件，带 ref 参数|LanFetch (1).meta4|878|`34377f990726ee286a738f422a198bed699fc1aa7d2a9dc5ecab16fbb5e94113`|

GitHub 的完整输入见 [testGitHubContentsRawAndRelease](../CloudnKit/Tests/CloudnKitTests/SourceRouteTests.swift)。原生 raw 和 Release 测试直接用识别结果构造现有请求，未覆盖 iOS 镜像设置、浏览整个仓库或使用私有令牌。testRegistryToFinalFiles 在同版本重取后逐文件入队。WebDAV 另用隔离服务器完成 PROPFIND、带空格路径解析、认证取链和 4096 字节文件比对。

### 恢复与处理边界

|场景|本轮结果|仍需验证|
|---|---|---|
|HTTP|本机 Range、忽略范围、异常 206、空文件 416 回退、身份变化、未知长度及重名场景有核心用例。|极端磁盘空间、慢速代理、真实切网。|
|暂停与重启|testPauseResumeAndPersistence 通过。testWiFiGateStopsAndResumesOnlyEligibleTasks 覆盖策略变化。|不能据此证明 iOS 在移动网络切换时一定恢复。|
|后台|13 项 BackgroundHandoffTests 检查交接状态及分片恢复。受限来源和仅 Wi-Fi 仍在前台执行。|真机正常切后台、系统回收、用户强退分别待测。未承诺无限后台。|
|磁力和媒体|TorrentTests 的 14 个本地样例包含元数据、选择、校验与恢复。HLS、双轨和容器处理仍走原路径，通用 MPD 清单不接入。|未接入公共种群、真实视频账号或受限内容。离线资产未统一为可导出文件。|
|账号与迁移|旧存储位置和可选字段保持，测试读取账号、书签、配置与存档的范围分别记录。|115、网盘账号有效性、商业 WebDAV、线上作品和图集、用户旧包原位升级未验收。|
|插件|旧格式兼容、来源绑定、固定校验值、启停、更新与回滚及 v2 数组有核心测试。|未支持任意脚本、多步骤请求和通用分页。批量中需要重新授权、多个来源或多资源时需单独打开。|

### 跨版本存档实测

用 `git archive` 分别提取 `2e9d0d6` 和 `c53d57f` 的 CloudnKit 与 docs/examples，在两个独立目录把同一份 [UpgradeProbe.swift](examples/UpgradeProbe.swift) 临时放入 Tests/CloudnKitTests。使用 127.0.0.1:18768 的项目回环服务，两次执行 `swift test --filter UpgradeProbe`。旧进程写入 4291 字节的完成文件及 8 MiB 传输的部分文件，暂停时 4 个分片合计 5,701,632 字节。新进程重开相同目录，读回相同 ID、状态、字节数和分片数，继续到完成并逐字节比对两份成品。旧进程和新进程各一项通过，分别 1.638 和 2.477 秒。

另核对旧固定订阅缓存、已停用的示例插件和渠道标识。损坏的新清单被拒，旧缓存保留。更换为真实新清单后从 1 个候选变成 4 个，安装项校验值不变。此实验只用本机生成的数据、明文核心存档和临时目录。没有读取用户容器，未覆盖 Apple 钥匙串、真实备份、签名变更和 iOS 覆盖升级。

复现时两次运行使用同一个新建临时目录作为 `LANFETCH_UPGRADE_FIXTURE`，预先放入两个版本的 official.json（分别改名为 old.json 和 new.json）及旧版 lanfetch-public.wdplugin，按先后设置 `LANFETCH_PROBE=write` 和 `LANFETCH_PROBE=read`。这项实验与 671 项常规用例分开统计。

### 修复同名替换与误路由

- 在隔离目录复现了一个误删。旧逻辑只按相对路径打开成品，文件移走后将同名同大小的另一文件视为成品。执行删除后，测试无法再读到替代文件。另一个失败用例中，已安装的 npm 规则会意外匹配同域的实际归档直链。
- [332d0a7](https://github.com/Darkspace-As/lanfetch/commit/332d0a75cec755e66b0ef2fa5a6e72cb49bcfb6a) 新增 [DownloadImportTests](../CloudnKit/Tests/CloudnKitTests/DownloadImportTests.swift) 的三项文件测试与一项直链回归，均通过。覆盖移动与替换、重启、跨根同名目录、导出后删除、符号链接、仅删除记录与缺少身份的旧存档。文件系统标识和时间属性只能用于保护性检查，无法保证所有文件提供商行为一致。
- 同一份升级脚本在修复后重新运行。旧版暂停于 5,963,776 字节和 4 个分片。新版恢复相同进度、续传并核对两个文件和订阅缓存，写入与读取测试分别 1.643 和 2.525 秒。
- 本机运行 675 项时，首次 GitHub raw 访问返回 HTTP 503，同一用例产生两个断言失败。另跳过固定清单联网项。单独重跑 GitHub 用例 3.166 秒通过，三份成品哈希均与上表相同。保留此失败作为网络不稳定的证据。

- `332d0a7` 最终本机重跑全套 675 项，674 项通过、1 项跳过、0 失败，用时 98.021 秒。上表六份公开文件均再次匹配摘要。[同版 CI](https://github.com/Darkspace-As/lanfetch/actions/runs/51730077807/job/159916810111) 运行 675 项，672 项通过、3 项跳过、0 失败，用时 89.518 秒。随后单独启用 testFirstPartyOnline 通过，用时 0.6 秒。两边互补覆盖全部用例，不重复相加。

### Apple 设备与界面

`332d0a7` 的 [Xcode 编译](https://github.com/Darkspace-As/lanfetch/actions/runs/51730077807/job/159916809786) 在 RuleSourcesView.swift 第 37 行报 Section 参数错误。改用显式 header 和 footer。实际设备包代码为 [1adce98](https://github.com/Darkspace-As/lanfetch/commit/1adce9802d02e80e66e3ae9d4fa4c4c4021e7847)，仅该 SwiftUI 文件相对上一版应用代码有变动。[本轮 Actions](https://github.com/Darkspace-As/lanfetch/actions/runs/51732279898) 与[界面检查](UI_REVIEW.md)对应。

|检查|实际结果|
|---|---|
|[核心与语法](https://github.com/Darkspace-As/lanfetch/actions/runs/51732279898/job/159923873700)|675 项中 672 通过、3 项跳过、0 失败，85.989 秒。单独执行固定清单联网样例 1 项通过，1.061 秒。|
|[Release 构建](https://github.com/Darkspace-As/lanfetch/actions/runs/51732279898/job/159923873452)|Xcode 26.3，iphoneos，主应用、Share、Widget 全部为 0.3.0 (5)，iOS 17.0 最低，支持 iPhone 和 iPad。未签名。|
|设备包独立核验|下载加密作业产物 ZIP，SHA-256 `680e11f3f83a73f955f9e60759682885245d33d781830d3ebfb7a75ffb006090`。本机解密后 IPA 13,217,927 字节，SHA-256 `da0e3b15a9ec900a3ff15be66ab4be8645087909628818d6516e1afcacd055cf`，与 Mac 上原始 IPA 完全一致。|
|包内证据|3 个 Mach-O 均为 iOS 平台 2、arm64、0755，没有 LC_CODE_SIGNATURE 和描述文件。标识 io.github.darkspace-as.lanfetch 及 .Share、.Widget。核对扩展类型、lanfetch URL scheme、AppIcon、iPhone 和 iPad 编译图标、Assets.car、16 个文本工具字节，不含测试宿主。|
|[iPhone 交互](https://github.com/Darkspace-As/lanfetch/actions/runs/51732279898/job/159923873586)|iPhone 17 Pro，iOS 26.2。XCResult 共 4 项、通过 4 项、0 失败。按大小降序时 Alpha 与 Zeta 从 280.33 / 354.33 pt 变成 354.33 / 280.33 pt，升序后恢复，历史返回保持顺序。|
|[首次模拟器](https://github.com/Darkspace-As/lanfetch/actions/runs/51732279898/job/159923873158)|Apple 专项 24 项中 21 通过、3 项显式联网检查跳过。iPhone 安装、回环 5,242,919 字节比对、重启、保护存档和 npm 线上下载均通过。安装图标和系统桌面已获取。首次首页截图等待标记超时，作业失败，未测到 iPad。|
|[截图脚本复测](https://github.com/Darkspace-As/lanfetch/actions/runs/51736091539/job/159935966811)|1e88422 仅调整模拟器脚本，首次 Apple Silicon 排队 15 分钟后由平台自动取消，未执行测试。单独重试该作业。|
|[双模拟器复测](https://github.com/Darkspace-As/lanfetch/actions/runs/51736091539/job/159942575703)|备用 Mac 通过。Xcode 26.3，Apple 专项 21 通过、3 跳过。两台模拟器均安装启动，核对 5,242,919 字节成品、重启后的完成状态、任务存档保护、测试账号备份往返、收藏和历史去重、旧深链目的地、16 个内置工具样例与 8 套主题、自选色和暗色偏好。|
|首页实链 → 已安装规则 → 文件|调试启动参数只装入摘要固定的 npm 包，传入公开 URL。首页消费 pendingInput，应用队列真实写入 Documents/is-number-7.0.0.tgz。iPhone 和 iPad 各出现已核验日志，均对照上表 tgz 摘要。系统粘贴手势另用 XCUITest 验证。该测试没有自动点选订阅安装，没有登录真实账号。|
|[截图原件](ui-v3/README.md)|42 张 PNG。含 36 张双设备页面、2 张系统桌面、2 张安装图标和 2 张 SE 页面。ZIP 摘要 `3ee7027a272deb56b73f39c27cd016fef899d805ec587990abb73eb8e991b481`。离线图集逐一测试 21 个分组和放大、退出、360 px 窄屏滚动宽度。|
|签名和真机|需要自行签名后侧载。无真机安装、覆盖更新、通知、活动、移动网络或后台完成证明。|

## 0.2.0 (4) · 历史设备构建

[打包提交 18e2bff](https://github.com/Darkspace-As/lanfetch/commit/18e2bffa1d6efeb9d36180e6b4e4b0cfc3e05282) 处理了构建 3 截图中的双返回栏、首页输入对齐和 iPad 列宽问题。各证据对应的测试层次如下。

|检查|结果与证据|
|---|---|
|[Swift 6.4.3 与应用语法](https://github.com/Darkspace-As/lanfetch/actions/runs/51647376371/job/159644574102)|与下方首轮回归相同的 663 个核心用例全通过。离线 662 项加单独的项目自制联网样例。测试类已按 [XCTest 记录](CORE_TESTS.md) 列出。|
|[Release · Xcode 26.3](https://github.com/Darkspace-As/lanfetch/actions/runs/51647376371/job/159644573601)|实际 iphoneos 构建完成。取回 CI 交付件后独立核验 ZIP、Mach-O、Info.plist、扩展点、URL scheme 和插件内容。|
|设备包完整性|`LanFetch.ipa` 为 9,613,682 字节。SHA-256 `2be987972aeff52b04eb61948634dd2a67dac72e4bc93858195a4f9337a2ab41` 与构建日志一致。|
|安装状态|主应用与两个扩展均为 0.2.0 (4)、最低系统 17.0、设备族 1 和 2。三份可执行文件为 arm64 iOS 设备平台，无代码签名和嵌入的描述文件。未包含 UI 测试目标。16 份插件与打包代码逐字节相同。|

### [iPhone 17 Pro 与 iPad Pro 13 英寸 (M5) 模拟器](https://github.com/Darkspace-As/lanfetch/actions/runs/51647376371/job/159644574242)

- 使用 Xcode 26.3。Apple 专项通过 17 项，单独执行的联网项在此跳过。Debug 主应用和两个扩展编译，并在两个干净模拟器运行。回环服务器提供确定的 5,242,919 字节文件，脚本比对内容后结束进程、重新启动。iPhone 在 19:35:08 UTC 完成文件检查、19:36:40 验证恢复，iPad 在 19:51:00 和 19:51:49 完成。
- 两端检查旧地址别名及新深链的栏目和分段。通过引擎重新读取已完成任务的路径、来源与字节数。检查加密存档标记及明文文件名不外露。收藏与去重后的最近记录在重启后仍可读。主账号和附加账号只用内存样例，完成加密导出和解密回读，未写入真实账号仓库。
- 验证内置插件数量和 16 组示例的真实本机解析。依次切换 8 个主题并核对默认色，设置青瓷、自定义颜色与深色外观，重启后回读。
- [16 张原始截图](ui-v2/README.md) 已检查。iPhone 主题和相关问题页各一处返回箭头。iPad 主题为两行四列，六标签可见。两端首页输入图标、快捷操作和来源列对齐。截图包含本地测试文件与暂停状态，不能用于推断真实账号登录结果。

### [iPhone 模拟器 XCUITest](https://github.com/Darkspace-As/lanfetch/actions/runs/51647376371/job/159644574203)

[构建 4 的四项作业全部通过](https://github.com/Darkspace-As/lanfetch/actions/runs/51647376371)。[本次 UI 测试源码](https://github.com/Darkspace-As/lanfetch/blob/18e2bffa1d6efeb9d36180e6b4e4b0cfc3e05282/LanFetchUITests/NavigationTests.swift) 在 19:51:54 至 19:55:46 UTC 执行，4 个用例，0 个失败，231.616 秒。以下操作由系统模拟器实际执行。

|用例与用时|已验证操作|边界|
|---|---|---|
|testImportAndClipboard · 51.096 秒|从加号打开 Metalink 选择页并返回。系统 PasteButton 读取调试进程写入的回环地址，在任务的已下载分段查到 Clipboard.bin|未点选真实 iCloud 文件，未用用户剪贴板数据|
|testSortHistoryAndPreview · 61.910 秒|读取 Alpha.txt 和 Zeta.txt 两行中心坐标。按文件大小降序后两行对调，升序后恢复。已下载分段只显示完成记录。打开 Done.txt 预览、关闭、返回下载任务并复核排序|排序用两条暂停记录和一条已完成记录。全部字段及状态的逻辑另见核心测试|
|testPluginNavigationAndSelection · 59.929 秒|导入插件 → 链接导入 → 返回文件入口 → 内置插件。搜索 GitHub，进入详情、填入示例、本地解析得到一个文件，全选并检查入队按钮启用|此界面用例止于选择。实际下载、错误包、订阅来源与回滚见核心测试|
|testPlatformsFilesAndSettings · 58.681 秒|切到视频平台、通过更多进入文件并选网盘、返回首页、通过更多进入设置与主题。检查自选颜色、单一导航栏，旋转为横屏后仍显示主题页并恢复竖屏|未向真实网盘发起操作。横屏仅覆盖这条路径|

### 追加复测与行坐标

在 [6efe5d0](https://github.com/Darkspace-As/lanfetch/commit/6efe5d03c0c701f3e924502d9ef6f5a20acb3203) 的 [Apple Silicon 交互复测](https://github.com/Darkspace-As/lanfetch/actions/runs/51669274489/job/159717303568) 中，Xcode 26.3 使用 iPhone 17 Pro、iOS 26.2、arm64 模拟器。四项测试全部通过，173.483 秒。独立读取 xcresult，确认 4 项执行、4 项通过、0 项失败、0 项跳过。[核心复测](https://github.com/Darkspace-As/lanfetch/actions/runs/51669274489/job/159717303923) 也再次通过全部 663 项。该提交仅调整测试、CI 和说明。应用、核心、扩展、工程及配置相对设备包代码无差异。

|实测顺序|上行中心 Y，约 373.33 pt|下行中心 Y，约 447.33 pt|
|---|---|---|
|启动时按添加时间倒序|Alpha.txt|Zeta.txt|
|选择文件大小，保留降序|Zeta.txt|Alpha.txt|
|改为升序|Alpha.txt|Zeta.txt|
|进入已下载，预览 Done.txt，关闭并返回|Alpha.txt|Zeta.txt|

补充诊断时，[Intel 首次运行](https://github.com/Darkspace-As/lanfetch/actions/runs/51653734987/job/159665837262) 和 [独立重跑](https://github.com/Darkspace-As/lanfetch/actions/runs/51653734987/job/159688313393) 均在等待辅助功能加载通知时超时，测试程序初始化失败。这两次未计为通过。此后交互作业固定使用 macos-26，保留上面的成功记录和独立计数断言。打包和双设备截图作业仍可使用 Intel 主机。

### 待验收边界

- 未在用户的真实设备进行签名、覆盖安装、升级回滚或侧载工具兼容性验证。未使用用户旧版容器。临时目录与旧格式记录可验证兼容路径，不能证明跨签名后仍能访问旧钥匙串。
- 未验收后台调度时长、通知投递、分享扩展与实时活动联动、外部目录撤权、真实网盘与服务账号登录、真实云端增删改及公网 BT。
- iOS 17 兼容界面、硬件键盘、自由窗口和分屏尺寸变化、VoiceOver、降低透明度、减少动画与各档动态字号仍需设备专项。界面检查和复测步骤见 [UI_REVIEW](UI_REVIEW.md)。

## 0.2.0 (3) · 第二轮界面重构的首轮回归

基线为 f27d0e4。新提交及以下验证只涉及 feat/lanfetch-ui-rebuild。详情见 [界面检查与复现](UI_REVIEW.md) 和 [完整测试索引](CORE_TESTS.md)。

### Swift 与应用核心

[a230afc 的 Linux 作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51639927028/job/159619805376) 先对主应用、扩展和界面测试执行 swiftc 前端语法解析。Swift 6.4.3 的 663 个 XCTest 中 662 项离线通过，唯一的网络项单独启用后通过。联网请求只访问项目自己的固定 GitHub 快照。测试输出按类共 76 组，未计入模拟器执行次数。

|范围|本轮经过的路径|证据边界|
|---|---|---|
|直接下载、暂停继续、恢复|DownloadEngine、DownloadResilience、RangePlan、ChunkScheduler、BackgroundHandoff、TransferPolicy|本地服务、状态和文件断言。系统长期后台和真实网络变化待测|
|网盘与视频|DriveManager、SaveToDrive、Upload、各平台解析、HLSVariants、TSRemuxer 和集合、字幕夹具|覆盖解析、接口桩和本地资源。未使用生产账号或受保护媒体|
|GitHub、BT 与磁链|GitHubTests、TorrentTests、LinkParserTests|仓库路径、协议与测试节点。未用真实私有仓库或公网种群|
|批量与 Metalink|ResolveFlow、DownloadImport、MetalinkTests、项目样例 HTTPS 联网用例|清单选择模型、镜像和最终校验。真实系统文件选择另验|
|任务视图|TaskListQueryTests 检查过滤、排序、同值稳定顺序、未知长度、旧记录缺失完成时间和原队列不变|与 UI 的分段操作分开统计|
|内置和外部插件|BuiltInPluginTests、RulePluginTests、RuleCatalogTests 校验清单、包、同源多版本、升级与回滚、配置、缓存、跨源拒绝、独立会话和前台队列|只验证项目自制规则子集。固定样例的订阅与直链下载均核对摘要|
|账号与更新|CredentialRenewal、PasswordLogin、OverseasLogin、UpdateChecker、UpdatePackage|测试样例与模型，未连接用户账号或发布任何更新|

### Release 设备包

[Xcode 26.3 设备作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51639927028/job/159619804893) 从 `a230afc21b3ffa3a8e10b28b7611adbf8b549375` 执行 `scripts/package-ipa.sh`，使用 Release、iphoneos 和 generic/platform=iOS，关闭签名。包通过 unzip 测试。取回 CI 加密产物后，独立解包并核对以下内容。

- `LanFetch.ipa` 共 9,524,086 字节。SHA-256 为 `4397a908ba56b485f3d08513e4b473d51a341c8ec7aa2f0ecf8e239b2e28bb7c`，与构建机记录一致。
- 主应用、分享和实时活动扩展分别为 `io.github.darkspace-as.lanfetch`、`.Share` 和 `.Widget`。版本均为 0.2.0 (3)，最低系统 17.0，设备族 1、2。核对了分享、Widget 扩展点和 lanfetch URL scheme。
- 三个可执行文件为 iOS 设备 arm64，Mach-O 平台为 IOS，具有执行权限，无 LC_CODE_SIGNATURE 和嵌入的描述文件。包内没有测试 target，16 个内置 JSON 资源逐字节匹配仓库版本。
- 这是未签名设备包。未执行真机覆盖安装、后台运行、系统授权或扩展联动。建议沿用旧版实际签名团队、Bundle ID、App Group 和钥匙串权限。先从旧版本导出账号、另存文件，避免卸载旧版。签名与设备状态可能影响数据可见性。

### 构建 3 的回归结果

[首轮双设备模拟器](https://github.com/Darkspace-As/lanfetch/actions/runs/51639927028/job/159619805404) 在 iPhone 与 iPad 比对 5,242,919 字节并恢复任务，验证临时主账号和附加账号的备份往返、收藏与历史、深链、主题、插件样例与受保护存档。Apple 专项 17 项通过，联网项按计划独立运行。检查 16 张截图发现 iPhone 的「更多」栈与设置子页叠出两层返回按钮，iPad 主题色板排成 7+1。该包被构建 4 替代。[第一轮交互作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51639927028/job/159619805503) 在从首页进入 Metalink 并返回、切换任务页后未能完成，退出码 65。后续将用例分为独立测试。

## 0.1.1 (2) · 六区导航与内置插件

**最终复验**　[beda5fb 工作流](https://github.com/Darkspace-As/lanfetch/actions/runs/51625771197) 全部必需作业成功，未请求再次打包。交付的 IPA 使用下方 9c54a10 的 Release 产物，之后的变动仅涉及 Debug 检查、CI、注释和文档。

- [核心作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51625771197/job/159572523306) 658 项本机测试通过，1 项自制样例联网测试单独通过。
- [Xcode 26.3 模拟器作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51625771197/job/159572523712) 通过 13 项 Apple 专项并跳过上面的独立联网项。iPhone 17 Pro 于 17:02:40 UTC 比对下载文件、17:04:46 验证重启，iPad Pro 13 英寸 (M5) 于 17:19:25 和 17:19:44 完成相同检查。验证内容包括应用内路由、16 份示例、八套主题、重启恢复青瓷、自选颜色和深色模式，以及受保护的任务存档。
- [12 张原始截图](ui/README.md) 分别展示插件、视频平台、我的、设置、主题和相关问题。已逐页确认有实际界面，无启动白屏或系统打开确认框。早期使用固定延迟的截图已弃用。脚本等待应用进入前台并发出就绪标记，再进行截图与体积初筛。图片证据限于图中状态，真实登录、点按、读屏、大字、自由窗口变化和后台传输仍需验收。

### 核心测试与验收方法

[9c54a10 的开发分支工作流](https://github.com/Darkspace-As/lanfetch/actions/runs/51598621796) 含 [内置规则提交](https://github.com/Darkspace-As/lanfetch/commit/dda5f197db6f5b940934fba78d569dcb155202f8)。

- [Linux Swift](https://github.com/Darkspace-As/lanfetch/actions/runs/51598621796/job/159481519528) 共发现 659 项。658 项本机执行通过，联网项另行启用，在 13:54 UTC 通过。BuiltInPluginTests 逐个读取 16 份插件示例，验证精确 URL、空请求头、无后台接管、错误域名、超限、去重、深度和输入匹配。联网项将内置 GitHub 规则转出的文件和固定源规则的结果分别送入原队列，与仓库样本比对。
- 本机按 AppPalette 的 sRGB 值计算预设配色。八个主题、两种外观、三级正文在纸色和卡片上的最小对比度约为 4.64∶1。未覆盖透明材质、用户自选色、屏幕实际显示或读屏操作。
- 验收时从「插件」打开「GitHub 原文件」，填入示例并解析。确认初始未选中、编辑后失效、停用重开仍停用。重新启用选中下载，对照 Examples/README.md 核验文件。分别验证「网盘」两种平台登录与排序、备份导入、相关问题展开、主题自选色与重启恢复、大小窗口切换和 Command + 1 至 6。截图不代表手动交互验收。

### 设备包校验

[9c54a10 的 device-ipa 作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51598621796/job/159481519135) 使用 Xcode 26.3 构建。交付文件 `LanFetch-0.1.1-build2-unsigned.ipa`，9,496,661 字节，解密后 SHA-256 为 `9fd0eed182f539e324bd7d1df0ba099f87a2ccdf1c7f6dde6111547eaef89357`，与 CI 输出一致。

- ZIP 完整性检查通过。主应用、Share 和 Widget 均为 0.1.1 (2)、iOS 17.0+、设备族 1 和 2。三个 Mach-O 都是 iOS arm64，有可执行权限，无代码签名或描述文件。主应用内的 16 份 JSON 与仓库文件逐字节一致。
- 此文件来自设备 SDK 的 Release 构建。需自行配置开发团队，签名主应用与两个扩展。未做真机安装、账号授权和系统后台传输验收。
- [694924c](https://github.com/Darkspace-As/lanfetch/commit/694924c63580116ec3cf9d2d2b416f77bd4e31b6) 增加 Debug 模拟器的内置资源与主题持久化检查，调整 macOS 构建环境。相对设备包没有新增 Release 功能。[Linux 核心复跑](https://github.com/Darkspace-As/lanfetch/actions/runs/51601295984/job/159490444689) 658 项及 1 项独立联网项通过。

### 模拟器实测

[694924c 的模拟器作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51601295984/job/159490444693) 通过。Apple 专项 13 项通过，独立联网项跳过。Xcode 26.3 编译 Debug 应用与两个扩展。在每台模拟器的 App 进程内加载全部内置规则、逐项验证示例输出文件名，切换 8 套主题，设置青瓷、自选色 `#324EAD` 与深色模式，检查重启后读取的偏好，再恢复默认主题。

|模拟器|校验回环下载的 5,242,919 字节（UTC）|重启、偏好与存档核验（UTC）|
|---|---|---|
|iPhone 17 Pro|14:29:47|14:30:00|
|iPad Pro 13-inch (M5)|14:35:54|14:36:23|

每次从磁盘读取最终文件与确定性字节对照，重启后核对任务状态、文件路径与收到的字节数，检查受保护任务存档标记和明文文件名。此轮截图有系统打开链接确认框，未用作干净界面证据。[85cab96](https://github.com/Darkspace-As/lanfetch/commit/85cab966b6b9d7c916c8861ef7788676da3ffd93) 在仅限模拟器的 Debug 入口断言应用内 `lanfetch://downloads` 路由结果。系统外部唤起及用户确认仍需手动验收。

## 0.1.0 (1) · iOS 真机包

提交 [74e8068](https://github.com/Darkspace-As/lanfetch/commit/74e8068e76df412b62bafb50ce25724c39a704b9) 的 [device-ipa 作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51591752378/job/159458581097) 于 2026-12-24 通过。与 e7cb24f 相比仅有文档、脚本和 CI 变动。690049b 首轮构建后的 lipo 参数顺序错误已修复。以下结果对应设备打包作业，模拟器验证独立列出。

- Xcode 26.3，Release，iphoneos，arm64，最低 iOS / iPadOS 17.0。主应用、分享与实时活动扩展均为 0.1.0 (1)，设备族 [1, 2]，无签名或描述文件。
- 产物 LanFetch-0.1.0-build1-unsigned.ipa 共 9,138,843 字节。已在本地核对 ZIP 完整性、三个 Mach-O 的 arm64 与 iOS 平台标识、执行权限、Bundle ID、扩展类型和版本。解密后 SHA-256 与 CI 一致，为 `356e34b0c4e5839e4ade37c0f6d2188071175632a55e2c38eae5a0f1d7265642`。
- 在装有 Xcode 的 Mac 上运行 `bash scripts/package-ipa.sh` 可在 build 目录生成未签名设备包。开发分支推送只有在提交说明含 IPA-Recipient 公共证书尾注时才执行该作业。仅上传加密的临时 CI 产物，保留一天，无自动 Release。
- 无真机签名、安装或运行结论。开发设备签名需为三个 target 配置自己的团队和相应能力，参阅 [Apple 开发描述文件说明](https://developer.apple.com/help/account/provisioning-profiles/create-a-development-provisioning-profile)。

## 早期基线结论

[e7cb24f9f81497a5be87e5d5c9cbccd6b7a5d63c](https://github.com/Darkspace-As/lanfetch/commit/e7cb24f9f81497a5be87e5d5c9cbccd6b7a5d63c) 的 [完整工作流](https://github.com/Darkspace-As/lanfetch/actions/runs/51586569978) 于 2026-12-24 12:56 UTC 成功。Linux 跑通 656 项，含 1 项独立联网校验。Apple 专项 11 项中离线 10 项通过，联网 1 项按设计跳过，零失败。Xcode 26.3 构建主应用、CloudnShare 与 CloudnWidget，检查两个嵌入式扩展后在全新模拟器安装 Debug 产物。

[模拟器实测日志](https://github.com/Darkspace-As/lanfetch/actions/runs/51586569978/job/159441337962) 中两个设备分别启动，以下为当日 UTC 时间。

|设备|文件逐字节验证|重新启动进程|引擎读取完成记录与归档检查|
|---|---|---|---|
|iPhone 17 Pro|12:52:13，5,242,919 字节相同|12:52:22|12:52:24 通过|
|iPad Pro 13-inch (M5)|12:55:12，5,242,919 字节相同|12:56:01|12:56:04 通过|

两台设备都从已保存的任务表恢复 completed、lanfetch-check.bin、5,242,919 字节及测试来源。脚本验证版本前缀和任务名未出现在明文中。此处是下载完成后终止重开。传输中杀进程、真机钥匙串、系统后台和其余平台操作均未据此验收。

## 已完成的检查

|阶段 / 提交|环境和证据|结果与边界|
|---|---|---|
|A · 0b3bc09|[Apple 核心](https://github.com/Darkspace-As/lanfetch/actions/runs/51578110786/job/159413095896)|630 项通过，含本地测试服务|
|A · 0b3bc09|[Xcode 26.3](https://github.com/Darkspace-As/lanfetch/actions/runs/51578110786/job/159413095293)|原生主应用和两个扩展完成构建。两个模拟器均记录进程启动，iPad 尾部检查完成前主动取消该轮，不计完整通过|
|B · 0679322|[模拟器 job 成功](https://github.com/Darkspace-As/lanfetch/actions/runs/51578696003/job/159415041882)|Xcode 26.3，iPhone 17 Pro 与 iPad Pro 13-inch (M5)。分别启动、下载、逐字节比对 5,242,919 字节、打开任务 URL、终止并再启动、检查文件仍在。该版独立核心 job 未获得 macOS 运行器|
|C · 851f2ef / D · b687372|[第一轮](https://github.com/Darkspace-As/lanfetch/actions/runs/51579209236/job/159416755624) / [第二轮](https://github.com/Darkspace-As/lanfetch/actions/runs/51579573062/job/159417984956)|分别 638 与 641 项中有一项失败。零字节单流读取结束后重复领取工作，48d013f 修复。两轮旧模拟器校验取消|
|C · 9eafcf2|[Linux](https://github.com/Darkspace-As/lanfetch/actions/runs/51580131520/job/159419875772)|644 项通过。该轮 Apple job 未获运行器|
|E · 73bc93d|[Linux](https://github.com/Darkspace-As/lanfetch/actions/runs/51581346296/job/159423886913)|647 项通过，覆盖密钥不可用与临时副本保护。后续已知 Apple 类型冲突后取消排队校验|
|C/E · ea86cda|[Linux](https://github.com/Darkspace-As/lanfetch/actions/runs/51582235692/job/159426884852) / [Apple](https://github.com/Darkspace-As/lanfetch/actions/runs/51582235692/job/159426884231)|649 项通过。Apple 编译中 AES 与包内同名类型冲突，3681563 明确使用 CryptoKit.AES.GCM 后重新验证|
|C/E · 3681563|[Linux Swift 6.4.3](https://github.com/Darkspace-As/lanfetch/actions/runs/51582584770/job/159428051366)|651 项通过、0 失败。包含 Dropbox 独立回调、模拟插件完整文件链路、版本切换和回滚。测试桩有 Linux URLProtocol 的 Sendable 警告|
|C/E · 3681563|[Apple 专项](https://github.com/Darkspace-As/lanfetch/actions/runs/51582584770/job/159428050806)|全工作流通过。Apple 专项 7 项通过，含 Deflate、CryptoKit 迁移、篡改检测及备份回退。Xcode 26.3 构建成功。iPhone 17 Pro 和 iPad Pro 13-inch (M5) 均下载 5,242,919 字节并逐字节比对成功，重启后文件与加密外层检查通过。该版未单独读取恢复后的列表|
|C/E · 6c6b3a6|[Linux](https://github.com/Darkspace-As/lanfetch/actions/runs/51583836222/job/159432206966)|653 项通过、0 失败，含同名拒绝与重新编号、原件字节保留、外部目录复制、拒绝目录链接。|
|C/E · 6c6b3a6|[Apple 构建和专项](https://github.com/Darkspace-As/lanfetch/actions/runs/51583836222/job/159432207284)|8 项 Apple 专项通过，构建、双模拟器字节比对和完成任务读回均在日志中成功。作业总耗时 30 分 7 秒，超过 30 分钟上限，GitHub 将工作流标为取消。当前 e7cb24f 将上限改为 40 分钟且整轮通过。|
|C/D · e7cb24f|[Swift 6.4.3 Linux](https://github.com/Darkspace-As/lanfetch/actions/runs/51586569978/job/159441337553) · [逐类索引](CORE_TESTS.md)|655 个离线用例通过，1 个联网用例单独运行通过。共 656 个不同的用例通过。|

## 样本与验收方法

1. 核心使用 `bash scripts/test-core.sh`。脚本在 127.0.0.1:8765 启动 [夹具服务](../CloudnKit/Tests/Server/test_server.py)，导出 CLOUDN_TEST_SERVER 后在包目录运行 `swift test`。直接运行 swift test 可能跳过服务器用例。
2. iOS 使用全新测试模拟器，执行 `bash scripts/simulator.sh build` 和 `bash scripts/simulator.sh run`。脚本检查两个 .appex 均已嵌入，在 Debug 模拟器用固定参数调用 AppModel → DownloadStore → DownloadEngine。测试文件第 i 个字节为 `(7*i+3) % 251`。这条路径没有自动点按首页、预览、通知或授权弹窗。6c6b3a6 起还要求解锁并重新加载完成任务、校验归档前缀及文件名不以明文出现。
3. [规则夹具](../Examples/README.md) 通过 URLProtocol 在本地提供登录、会话、JSON 资源和文件响应。testImportedRuleToSavedBytes 把单站规则导入本地库，选 hd 后重新加载，使用一次性测试码，在原下载队列确认最终文件内容和匿名下载。testInstallConfigureReopenUpgradeAndRollback 校验禁用状态、无效画质、版本固定、重载和回滚。实际外置插件和第三方服务未验证。
4. [下载用例](../CloudnKit/Tests/CloudnKitTests/DownloadEngineTests.swift) 覆盖零字节、Range 不符、同名、暂停恢复、HLS、镜像失败、哈希错误和禁止重定向。testWiFiGateStopsAndResumesOnlyEligibleTasks 注入网络变化，检查排队、拒绝后台交接、断开、恢复、手动暂停保持和字节一致。testSameSizeNewETagRestarts 与 testBackgroundRejectsWrongIdentity 在 BackgroundHandoffTests。模拟后台委托不能证明系统调度成功。
5. [转存用例](../CloudnKit/Tests/CloudnKitTests/TransferReceiptTests.swift) 使用内存记录核对路径、原件 ID、父目录和目录内容。未删除任何真实云端文件。未调用真实登录或受保护音乐测试。

## 公开测试清单

[LanFetch.meta4](examples/LanFetch.meta4) 固定到本项目三个已推送的资源路径。2026-12-24 工作站匿名 HTTPS 请求全部无重定向，普通 GET 均返回 200 和 946 字节，Range 0-0 均返回 206、`Content-Range: bytes 0-0/946` 和正确首字节。两个 v1 地址内容相同。全文摘要见 [样例清单](../Examples/README.md)。仅取本项目自制规则，无第三方媒体。尚未通过模拟器手动选择该清单。

## 规则源与自有联网样本

e7cb24f 增加 RuleCatalogTests。订阅测试使用临时目录，覆盖错误清单保留上次缓存、重载、跨来源更新拒绝、覆盖摘要拒绝、移除后不再接受旧清单条目和损坏缓存重置。联网用例仅允许使用本项目固定公开清单和样例。工作站已用匿名 HTTPS 取回清单 445 字节、规则包 536 字节、解析响应 163 字节与 Metalink 文件 878 字节，均直接 200 且逐字节匹配源文件。testFirstPartyOnline 实际读取固定源、下载审阅过的规则包并装入 RuleLibrary，经 RuleSession 解析 JSON，使用 DownloadEngine 下载 Metalink 后再次用同一引擎下载第一个文件，核对包 ID 与 SHA-256。2026-12-24 12:40 UTC 独立联网步骤通过。未运行真实第三方授权。应用内操作步骤见 [规则说明](../Examples/README.md)。

## 仍需单独验收

|层级|未通过或未执行范围|
|---|---|
|界面|iOS 17 回退、分栏方向切换、窗口变化、快捷键、拖放、VoiceOver、大字、深色与减少动画。分享、实时活动必须在系统里交互验证|
|设备|未签名安装到 iPhone 或 iPad。无升级、卸载重装、锁屏与首次解锁、低电量、满盘、长时内存和能耗结论|
|后台|普通 HTTP/HTTPS 需分别测进入后台、系统回收、强退、断网、过期和响应改变。HLS、分轨、BT、上传、外部目录写入和网页录制需验证暂停、中断与用户可见结果|
|平台|44 个启用的内容解析器、18 类网盘的适用操作、私有 GitHub、认证刷新、部分服务身份和资源授权均缺独立在线回归|
|扩展|自定义订阅的设备交互、脚本或网页插件、原始第三方包、FTP/FTPS/SFTP 与可选库不计入实测|
|分发|无签名 IPA、TestFlight 或正式 Release。未合并主分支、未更改可见性|
