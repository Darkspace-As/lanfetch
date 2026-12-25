# 能力矩阵

本表按源码入口、调度调用和测试文件核对。目录复核日期 2026-12-26。当前入口以 0.5.1、0.5.0 及 0.4.0 增量为准，历史版本入口保留供对照。每节的来源、入口和验收条件适用于该节每一行。测试文件链接表示有直接引用的离线用例。各测试类的实测数量见 [核心测试索引](CORE_TESTS.md)，具体运行和例外见 [测试报告](TEST_REPORT.md)。外部站点、账号和真实文件均未做全量回归。

- **保留 Cloudn** 对应 [289586c48ada3ddd8656c95d589c84ee331da3fb](https://github.com/mengangs/Cloudn/tree/289586c48ada3ddd8656c95d589c84ee331da3fb)。基线快照 0b3bc09，身份及入口 0679322，后续差异见 [引入记录](upstream/IMPORT.md)。
- **吸收 Woodearth** 对应 [225d661e0dc5127d991a1378f53377f1457e795e](https://github.com/TinyXit/woodearth-downloader/tree/225d661e0dc5127d991a1378f53377f1457e795e)。仅参考特性、数据结构与规则格式。
- **新增能力** 以本仓库实现提交为依据。固定版本和未采纳项见 [选型](OPEN_SOURCE.md)。

“已实现待测”表示存在调用路径，还缺端到端回归。“实测通过”仅覆盖明列的样例和环境。“外部阻塞”缺少授权或服务配置。“受限”停用相关路径。“系统受限”表示生命周期等受 iOS 控制。“待实现”没有完整路径。各项不折算为覆盖率。

## 0.5.1 · 真实下载与验证

本轮继续保留原生适配和同一条下载队列。构建 11 的[合轨校验](https://github.com/Darkspace-As/lanfetch/commit/1fa09fd8b133a0f198e22a3c66875274896e1cdf)取代了构建 10 的首个缓冲区检查。以下四项首次引入于 [4ddb0ec](https://github.com/Darkspace-As/lanfetch/commit/4ddb0ec0e7ed6580ef395d0ce351588fd254cfd8)，环境与复现条件见[测试报告](TEST_REPORT.md)。

|功能|入口与源码|验收状态|
|---|---|---|
|115 和小红书登录|首页分享、[网页登录](../Cloudn/Views/Accounts/WebLoginView.swift)、[笔记校验](../CloudnKit/Sources/CloudnKit/Video/Parsers/XiaohongshuParser.swift)|真站游客请求均明确要求登录。115 单文件列出成功。两平台的 iPhone、iPad 回环登录、自动重试与文件落盘[最终复测通过](https://github.com/Darkspace-As/lanfetch/actions/runs/51844624550/job/160283070941)，登录后真站取址与文件外部阻塞。|
|B 站视频|首页原链接、[音轨选择](../CloudnKit/Sources/CloudnKit/Video/Parsers/BilibiliParser.swift)、[系统合并](../Cloudn/Services/MediaTools.swift)|真站视频下载与 WSL 合并、解码实测通过。构建 11 双设备模拟器 AVFoundation 合轨、样本读取和缺轨拒绝通过。原作品 iPhone 合并待测。|
|断点续传|任务暂停继续、[分片计划](../CloudnKit/Sources/CloudnKit/Download/RangeTransfer.swift)|公开 HTTPS 文件重开后收到非零起点 206 并通过摘要。小文件单段、探测未完成就进入后台已回归。双设备模拟器回环恢复和公网 20,520,960 字节文件的系统后台 206 续传及 SHA-256 均通过。锁屏受系统限制，待真机验收。|
|下载验证|设置中[下载验证](../Cloudn/Views/Settings/TransferEvidenceView.swift)与[本机事件](../CloudnKit/Sources/CloudnKit/Support/TransferEvidence.swift)|本机已验关闭、写入、脱敏、容量、停止、重开和清除。iPhone 模拟器已验记录开关和清除，真机记录待回传。|

## 0.5.0 · 授权返回与恢复

本轮为保留 Cloudn 的原生适配、系统下载和合轨路径。[应用代码 bd36f45](https://github.com/Darkspace-As/lanfetch/commit/bd36f456904cd0e2d62676352bf06972a02e2009)和[分次验收及失败记录](TEST_REPORT.md)适用于下表。[最终双设备复测](https://github.com/Darkspace-As/lanfetch/actions/runs/51811935612/job/160178728490)使用本地登录与媒体样例，未登录真实账号。不同环境的观察独立记录。

|能力与源码|入口和条件|验收范围与状态|
|---|---|---|
|[115](../Cloudn/Views/Resolve/ShareBrowserModel.swift)|首页单文件分享，遇到登录要求时在原页面授权。目录下重试要核实路径与文件。|最终双设备回环登录、重取直链、落盘与退出实测通过，前两次作业中有未完成登录的情况。真实账号取址外部阻塞，目录变更待真机复验。|
|[小红书](../Cloudn/Views/Resolve/ResolveView.swift)|首页完整笔记或短链。明确登录挑战才自动打开授权，保留原查询串，多个资源需选择。|最终双设备本地授权样例通过，先前有一次两台未进入登录页，见分次验收。真站需登录验证，五条元信息未计作文件。|
|[B 站分轨](../Cloudn/Services/MediaTools.swift)|首页视频解析后自动采用推荐档位。分离音视频要求两轨可读且时间范围重叠。|实测通过两台模拟器本地 H.264 和静音 AAC 合并、样本读取与缺轨拒绝。实际账号视频、HEVC、长视频未实测。|
|[后台恢复](../Cloudn/Services/BackgroundTransfers.swift)|任务暂停并重启，普通 HTTP 文件有强 ETag 和可用字节范围，限于后台允许的请求。|实测通过两台模拟器实际系统会话 206 与文件核验，核心复现丢段、迟到回调、文件变化。锁屏、系统回收和强退受系统限制，待真机测。|

## 0.4.0 · 自动下载与来源

本节来自 [LanFetch 7285e31](https://github.com/Darkspace-As/lanfetch/commit/7285e31aa5d9e8b91023c04c962e8f826d447b54) 与[界面修正 b494565](https://github.com/Darkspace-As/lanfetch/commit/b494565639ebef6399afe6f5c2f08ba124001c28)。Cloudn 原生实现的基线见上。真站测试只覆盖 2026-12-25 提供的四条授权样例。详见[测试报告](TEST_REPORT.md)。

|类别与源码|入口和条件|验收与状态|
|---|---|---|
|保留并增强 [115](../CloudnKit/Sources/CloudnKit/Share/Pan115.swift)|首页分享文字，单文件优先。必要时登录或补码。|实测通过分享码和在线列目录。取址返回 990001，外部阻塞。回环取址、Cookie 和成品比对通过。个人盘大文件未验证。|
|保留并增强 [WebDAV](../CloudnKit/Sources/CloudnKit/Share/WebDAV.swift)|平台配置主账号后粘贴根目录内的地址。文件进入已有队列，目录进入 DriveFolderView。|独立 WsgiDAV 4.3.3 回读、中文和空格、重取、跨端口隔离实测通过。用户 NAS、外网 HTTPS 和真实 CDN 待测。|
|保留并增强 [三个视频适配器](../CloudnKit/Sources/CloudnKit/Video/Parsers)|首页短链，单作品推荐画质。合集需选，明确分 P 按链接处理。|抖音和 B 站核心实测通过。设备端合轨已实现待测。小红书在笔记页要求登录，外部阻塞。|
|新增 [预装与更新](../CloudnKit/Sources/CloudnKit/Plugins/RuleLibrary.swift)|插件 → 规则下载源，源与订阅。启动不联网。|三包联网成品、停用重开、卸载保持、版本选择和回滚实测通过。|
|吸收 Woodearth 子集与 [JSON 规则](../CloudnKit/Sources/CloudnKit/Plugins/RulePlugin.swift)|插件 → 导入插件。声明主机，单步 GET。|文件与直链原始 JSON、下标成功、越界和错误域拒绝实测通过。脚本、多步和任意旧插件仍受限。|

## 0.3.0 · 来源、入口与恢复增量

以下证据对应 [1adce98](https://github.com/Darkspace-As/lanfetch/commit/1adce9802d02e80e66e3ae9d4fa4c4c4021e7847) 及其祖先。原生平台的存在只表示有适配路径。平台页按账号能力提供入口。文件现位于「任务 → 文件」，原「我的」位于「设置」。详细文件与哈希见[测试报告](TEST_REPORT.md)。

|分类与提交|入口及源码|条件、用例和结果|状态与证据|
|---|---|---|---|
|保留 Cloudn · c1fd3a4|首页、平台、插件 → [原生目录](../Cloudn/Views/Resolve/SourceDirectory.swift)|保留视频、分享、GitHub、磁力及 HTTP 专用路径。按平台启停、排序、登录或试用，账号只读来源不参与自动匹配。|已实现待测，平台状态参考近期任务与账号。未逐站验证。|
|保留 Cloudn · c53d57f|平台 → WebDAV → 任务 → 文件 → [个人盘](../CloudnKit/Sources/CloudnKit/Share/WebDAV.swift)|地址、用户名和密码。带空格路径、PROPFIND、同源认证、跳转隔离、4096 字节文件。|实测通过，仅回环服务器。[用例](../CloudnKit/Tests/CloudnKitTests/WebDAVTests.swift)和引擎测试。|
|保留 Cloudn · fb82136|首页 → [GitHub](../CloudnKit/Sources/CloudnKit/GitHub/GitHub.swift)|公开 raw 和 Release 附件。115、网盘和视频专用授权不在该样本内。|实测通过，仅两个公开文件。[在线用例](../CloudnKit/Tests/CloudnKitTests/SourceRouteTests.swift)|
|吸收 Woodearth · fb82136|插件 → [安装与规则匹配](../CloudnKit/Sources/CloudnKit/Plugins/SourceRoute.swift)|旧包仅兼容一部分。重开、停用、域名欺骗、未知字段、数组内越界、重复目标。|实测通过，限声明子集。[规范](SOURCE_SPEC.md)|
|新增 · 1b62648、4543a7a|[三个公开规则](../Examples/README.md) → 首页 → 队列|安装授权后，npm 指定公开版本、PyPI 指定发行、GitHub Contents 单文件。[迁移表](SOURCE_MIGRATION.md)|实测通过，Swift 核心到四个真实文件。安装包清单另有一个示例，不计入在线来源。|
|新增 · c1fd3a4|插件 → [创建源](../Cloudn/Views/Resolve/SourceCreator.swift)、[订阅详情](../Cloudn/Views/Resolve/RuleSourcesView.swift)|样例提取、导出、重新导入、权限与版本复核。|已实现待测，核心打包和解包已过，系统文件选择器完整往返待测。|
|新增 · fb82136|[下载引擎](../CloudnKit/Sources/CloudnKit/Download/DownloadEngine.swift) → 已下载|伪装成媒体的登录页应失败，清理已污染片段，同任务换址重试。|实测通过，testDisguisedLoginNeverPublished。仅覆盖明显 HTML 前缀。|
|新增 · c1fd3a4|任务 → [已下载](../Cloudn/Views/Downloads/DownloadsView.swift) ↔ [文件](../Cloudn/Views/Downloads/LocalFilesView.swift)|文件缺失时检查状态，定位文件、重新授权、仅删记录。应用重新激活刷新。|已实现待测，外部目录失权、异地移动和系统文件提供商需真机。|
|新增 · 332d0a7|已下载 → [文件身份检查](../CloudnKit/Sources/CloudnKit/Download/DownloadDestination.swift)|移动后同名替换、不同外部目录同名文件、目录链接、保留记录和删除真实副本。|实测通过，仅临时文件系统。[文件回归](../CloudnKit/Tests/CloudnKitTests/DownloadImportTests.swift)及跨版本进程测试。|
|新增 · 1adce98|[设备构建](https://github.com/Darkspace-As/lanfetch/actions/runs/51732279898/job/159923873452)|0.3.0 (5)，iPhone 与 iPad、arm64 和两个扩展，无描述文件。|实测通过，仅产物与内容校验。[设备包核验](TEST_REPORT.md)|
|新增 · 1adce98|首页 → 任务 → 文件、插件、平台、设置。见[操作记录](UI_REVIEW.md)|模拟器上点系统粘贴、切换排序、预览、切网盘和主题横屏。|实测通过，[4 组交互](https://github.com/Darkspace-As/lanfetch/actions/runs/51732279898/job/159923873586)。|
|新增 · 1adce98、1e88422|首页 → 已安装的 npm 规则 → 下载引擎 → Documents|干净 iPhone / iPad 模拟器装入已核验包，明确触发联网，核对 tgz 摘要。|实测通过，[双设备记录](https://github.com/Darkspace-As/lanfetch/actions/runs/51736091539/job/159942575703)。仅此条外部规则在 iOS 上完成实际下载。|
|新增 · 60a8f24|设置、安装 → [图标](../Cloudn/Assets.xcassets/AppIcon.appiconset)|独立浅色、深色、着色资源，主应用和两个扩展沿用签名标识。|[两个模拟器的桌面](ui-v3/README.md)实测通过。真机安装外部阻塞，需自签。[构建与界面报告](UI_REVIEW.md)|

## 保留 Cloudn · 内容

[类型](../CloudnKit/Sources/CloudnKit/Video/VideoModels.swift) 中有 47 项，[服务](../CloudnKit/Sources/CloudnKit/Video/VideoParseService.swift) 注册 44 个解析器，3 项在短链展开前拒绝。入口为首页 → 解析 → VideoResultView。每行分别用自有单条、所列特殊资源、失效链接和无权限账号验收。只展示响应提供的档位，核对数量、文件后缀、保存结果与错误信息。大小取实际响应，未核实平台上限。标记“账号”表示模型有独立会话入口，公开资源仍取决于站点。没有独立入口时只验可正常访问的资源。

|平台|资源与边界|登录路径|Swift 证据|状态|离线用例索引，本站未联测|
|---|---|---|---|---|---|
|抖音|作品视频、图集、主页分页，需 WebKit 页面|账号|[DouyinParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/DouyinParser.swift)|已实现待测|[CollectionProgressTests](../CloudnKit/Tests/CloudnKitTests/CollectionProgressTests.swift)、[DouyinRaceTests](../CloudnKit/Tests/CloudnKitTests/DouyinRaceTests.swift)|
|小红书|笔记视频、图集、实况，网页可能要求登录|账号|[XiaohongshuParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/XiaohongshuParser.swift)|已实现待测|[DomesticVariantsTests](../CloudnKit/Tests/CloudnKitTests/DomesticVariantsTests.swift)、[LivePhotoParsingTests](../CloudnKit/Tests/CloudnKitTests/LivePhotoParsingTests.swift)|
|Pixiv|插画、漫画逐页，原图需站点许可|账号|[PixivParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/PixivParser.swift)|已实现待测|[PixivTests](../CloudnKit/Tests/CloudnKitTests/PixivTests.swift)|
|快手|作品视频、图集、主页分页|—|[KuaishouParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/KuaishouParser.swift)|已实现待测|[CollectionProgressTests](../CloudnKit/Tests/CloudnKitTests/CollectionProgressTests.swift)、[DomesticVariantsTests](../CloudnKit/Tests/CloudnKitTests/DomesticVariantsTests.swift)|
|微博|动态、图片、实况配对、视频档位|—|[WeiboParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/WeiboParser.swift)|已实现待测|[DomesticVariantsTests](../CloudnKit/Tests/CloudnKitTests/DomesticVariantsTests.swift)、[VideoTests](../CloudnKit/Tests/CloudnKitTests/VideoTests.swift)|
|AcFun|作品多档 HLS|—|[AcFunParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/AcFunParser.swift)|已实现待测|[DomesticVariantsTests](../CloudnKit/Tests/CloudnKitTests/DomesticVariantsTests.swift)、[VideoTests](../CloudnKit/Tests/CloudnKitTests/VideoTests.swift)|
|哔哩哔哩|单视频、音视频分轨、多 P、合集、专栏、字幕，高清视账号|账号|[BilibiliParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/BilibiliParser.swift)|已实现待测|[CollectionsSubtitlesTests](../CloudnKit/Tests/CloudnKitTests/CollectionsSubtitlesTests.swift)、[VideoTests](../CloudnKit/Tests/CloudnKitTests/VideoTests.swift)|
|今日头条|微头条、文章、视频|—|[ToutiaoParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/ToutiaoParser.swift)|已实现待测|[DomesticParserTests](../CloudnKit/Tests/CloudnKitTests/DomesticParserTests.swift)、[DomesticVariantsTests](../CloudnKit/Tests/CloudnKitTests/DomesticVariantsTests.swift)|
|百度贴吧|帖子主楼图片与视频|—|[TiebaParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/TiebaParser.swift)|已实现待测|[DomesticParserTests](../CloudnKit/Tests/CloudnKitTests/DomesticParserTests.swift)|
|微信公众号|文章图文与媒体，以页面字段为准|—|[WeixinParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/WeixinParser.swift)|已实现待测|[DomesticParserTests](../CloudnKit/Tests/CloudnKitTests/DomesticParserTests.swift)、[DomesticVariantsTests](../CloudnKit/Tests/CloudnKitTests/DomesticVariantsTests.swift)|
|豆瓣|小组话题图文|—|[DoubanParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/DoubanParser.swift)|已实现待测|[DomesticParserTests](../CloudnKit/Tests/CloudnKitTests/DomesticParserTests.swift)|
|酷安|动态、图文|—|[CoolapkParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/CoolapkParser.swift)|已实现待测|[DomesticParserTests](../CloudnKit/Tests/CloudnKitTests/DomesticParserTests.swift)|
|皮皮虾|作品视频或图片|—|[PipixParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/PipixParser.swift)|已实现待测|[DomesticParserTests](../CloudnKit/Tests/CloudnKitTests/DomesticParserTests.swift)|
|最右|帖子图片或视频|—|[ZuiyouParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/ZuiyouParser.swift)|已实现待测|[DomesticParserTests](../CloudnKit/Tests/CloudnKitTests/DomesticParserTests.swift)|
|知乎|回答、专栏、想法、日报跳转|账号|[ZhihuParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/ZhihuParser.swift)|已实现待测|[DomesticVariantsTests](../CloudnKit/Tests/CloudnKitTests/DomesticVariantsTests.swift)、[ZhihuBiliWeiboTests](../CloudnKit/Tests/CloudnKitTests/ZhihuBiliWeiboTests.swift)|
|X（Twitter）|推文图片与视频，可用档位按响应|账号|[TwitterParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/TwitterParser.swift)|已实现待测|[OverseasLoginTests](../CloudnKit/Tests/CloudnKitTests/OverseasLoginTests.swift)、[OverseasParserTests](../CloudnKit/Tests/CloudnKitTests/OverseasParserTests.swift)|
|TikTok|作品视频或图片|账号|[TikTokParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/TikTokParser.swift)|已实现待测|[OverseasLoginTests](../CloudnKit/Tests/CloudnKitTests/OverseasLoginTests.swift)、[OverseasParserTests](../CloudnKit/Tests/CloudnKitTests/OverseasParserTests.swift)|
|Instagram|帖子、轮播和视频|账号|[InstagramParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/InstagramParser.swift)|已实现待测|[OverseasLoginTests](../CloudnKit/Tests/CloudnKitTests/OverseasLoginTests.swift)、[OverseasParserTests](../CloudnKit/Tests/CloudnKitTests/OverseasParserTests.swift)|
|Threads|帖子图片与视频|账号|[ThreadsParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/ThreadsParser.swift)|已实现待测|[OverseasLoginTests](../CloudnKit/Tests/CloudnKitTests/OverseasLoginTests.swift)、[OverseasParserTests](../CloudnKit/Tests/CloudnKitTests/OverseasParserTests.swift)|
|西瓜视频|作品视频与可用档位|—|[IxiguaParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/IxiguaParser.swift)|已实现待测|[DomesticBatch2Tests](../CloudnKit/Tests/CloudnKitTests/DomesticBatch2Tests.swift)、[DomesticVariantsTests](../CloudnKit/Tests/CloudnKitTests/DomesticVariantsTests.swift)|
|好看视频|视频作品|—|[HaokanParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/HaokanParser.swift)|已实现待测|[DomesticBatch2Tests](../CloudnKit/Tests/CloudnKitTests/DomesticBatch2Tests.swift)、[DomesticVariantsTests](../CloudnKit/Tests/CloudnKitTests/DomesticVariantsTests.swift)|
|微视|视频作品|—|[WeishiParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/WeishiParser.swift)|已实现待测|[DomesticBatch2Tests](../CloudnKit/Tests/CloudnKitTests/DomesticBatch2Tests.swift)|
|全民K歌|自有作品音频或视频|—|[KgeParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/KgeParser.swift)|已实现待测|[DomesticBatch2Tests](../CloudnKit/Tests/CloudnKitTests/DomesticBatch2Tests.swift)|
|抖音火山版|作品视频|—|[HuoshanParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/HuoshanParser.swift)|已实现待测|[DomesticBatch2Tests](../CloudnKit/Tests/CloudnKitTests/DomesticBatch2Tests.swift)|
|梨视频|作品视频|—|[LishipinParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/LishipinParser.swift)|已实现待测|[DomesticBatch2Tests](../CloudnKit/Tests/CloudnKitTests/DomesticBatch2Tests.swift)、[DomesticVariantsTests](../CloudnKit/Tests/CloudnKitTests/DomesticVariantsTests.swift)|
|绿洲|图集与视频|—|[LvzhouParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/LvzhouParser.swift)|已实现待测|[DomesticBatch2Tests](../CloudnKit/Tests/CloudnKitTests/DomesticBatch2Tests.swift)|
|美拍|作品视频|—|[MeipaiParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/MeipaiParser.swift)|已实现待测|[DomesticBatch2Tests](../CloudnKit/Tests/CloudnKitTests/DomesticBatch2Tests.swift)|
|皮皮搞笑|帖子媒体|—|[PipigaoxiaoParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/PipigaoxiaoParser.swift)|已实现待测|[DomesticBatch2Tests](../CloudnKit/Tests/CloudnKitTests/DomesticBatch2Tests.swift)|
|新片场|作品视频|—|[XinpianchangParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/XinpianchangParser.swift)|已实现待测|[DomesticBatch2Tests](../CloudnKit/Tests/CloudnKitTests/DomesticBatch2Tests.swift)、[DomesticVariantsTests](../CloudnKit/Tests/CloudnKitTests/DomesticVariantsTests.swift)|
|虎牙|点播与剪辑，排除直播|—|[HuyaParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/HuyaParser.swift)|已实现待测|[DomesticBatch2Tests](../CloudnKit/Tests/CloudnKitTests/DomesticBatch2Tests.swift)、[DomesticVariantsTests](../CloudnKit/Tests/CloudnKitTests/DomesticVariantsTests.swift)|
|央视网|节目视频|—|[CctvParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/CctvParser.swift)|已实现待测|[DomesticBatch2Tests](../CloudnKit/Tests/CloudnKitTests/DomesticBatch2Tests.swift)|
|Reddit|帖子图片、图集与视频|账号|[RedditParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/RedditParser.swift)|已实现待测|[OverseasBatch2aTests](../CloudnKit/Tests/CloudnKitTests/OverseasBatch2aTests.swift)、[OverseasLoginTests](../CloudnKit/Tests/CloudnKitTests/OverseasLoginTests.swift)|
|Pinterest|Pin 图片与视频|—|[PinterestParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/PinterestParser.swift)|已实现待测|[OverseasBatch2aTests](../CloudnKit/Tests/CloudnKitTests/OverseasBatch2aTests.swift)、[OverseasVariantsTests](../CloudnKit/Tests/CloudnKitTests/OverseasVariantsTests.swift)|
|Tumblr|帖子媒体，仅正常访问|—|[TumblrParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/TumblrParser.swift)|已实现待测|[OverseasBatch2aTests](../CloudnKit/Tests/CloudnKitTests/OverseasBatch2aTests.swift)|
|Imgur|单图、相册、动图|—|[ImgurParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/ImgurParser.swift)|已实现待测|[OverseasBatch2aTests](../CloudnKit/Tests/CloudnKitTests/OverseasBatch2aTests.swift)|
|Bluesky|公开帖图片与视频|—|[BlueskyParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/BlueskyParser.swift)|已实现待测|[OverseasBatch2aTests](../CloudnKit/Tests/CloudnKitTests/OverseasBatch2aTests.swift)|
|Snapchat|Spotlight 作品|—|[SnapchatParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/SnapchatParser.swift)|已实现待测|[OverseasBatch2aTests](../CloudnKit/Tests/CloudnKitTests/OverseasBatch2aTests.swift)|
|Vimeo|视频与可用清晰度|—|[VimeoParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/VimeoParser.swift)|已实现待测|[OverseasBatch2bTests](../CloudnKit/Tests/CloudnKitTests/OverseasBatch2bTests.swift)、[OverseasVariantsTests](../CloudnKit/Tests/CloudnKitTests/OverseasVariantsTests.swift)|
|Dailymotion|播放器返回的可访问视频|—|[DailymotionParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/DailymotionParser.swift)|已实现待测|[OverseasBatch2bTests](../CloudnKit/Tests/CloudnKitTests/OverseasBatch2bTests.swift)、[OverseasVariantsTests](../CloudnKit/Tests/CloudnKitTests/OverseasVariantsTests.swift)|
|Twitch|剪辑与回放，排除直播|—|[TwitchParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/TwitchParser.swift)|已实现待测|[OverseasBatch2bTests](../CloudnKit/Tests/CloudnKitTests/OverseasBatch2bTests.swift)、[OverseasVariantsTests](../CloudnKit/Tests/CloudnKitTests/OverseasVariantsTests.swift)|
|SoundCloud|自有音频、列表逐条解析|—|[SoundCloudParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/SoundCloudParser.swift)|已实现待测|[CollectionProgressTests](../CloudnKit/Tests/CloudnKitTests/CollectionProgressTests.swift)、[CollectionsSubtitlesTests](../CloudnKit/Tests/CloudnKitTests/CollectionsSubtitlesTests.swift)|
|Medium|文章正文图片|—|[MediumParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/MediumParser.swift)|已实现待测|[OverseasBatch2bTests](../CloudnKit/Tests/CloudnKitTests/OverseasBatch2bTests.swift)|
|Bangumi|条目讨论、小组话题、日志|—|[BangumiParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/BangumiParser.swift)|已实现待测|[OverseasBatch2bTests](../CloudnKit/Tests/CloudnKitTests/OverseasBatch2bTests.swift)|
|YouTube|仅识别并提示受限|—|VideoPlatform.isAvailable|受限|未运行受限流程|
|Facebook|视频、Reels、图片帖|账号|[FacebookParser](../CloudnKit/Sources/CloudnKit/Video/Parsers/FacebookParser.swift)|已实现待测|[FacebookXiaoheiheTests](../CloudnKit/Tests/CloudnKitTests/FacebookXiaoheiheTests.swift)、[OverseasLoginTests](../CloudnKit/Tests/CloudnKitTests/OverseasLoginTests.swift)|
|小黑盒|仅识别并提示受限|—|VideoPlatform.isAvailable|受限|未运行受限流程|
|微信视频号|仅识别并提示受限|—|VideoPlatform.isAvailable|受限|未运行受限流程|

## 保留 Cloudn · 网盘

[18 个注册项](../CloudnKit/Sources/CloudnKit/Share/ShareResolver.swift) 由 [AccountStore](../Cloudn/Services/AccountStore.swift)、[账号密码提供方](../CloudnKit/Sources/CloudnKit/Share/PasswordLogin.swift)、[管理与分享协议](../CloudnKit/Sources/CloudnKit/Share/DriveManager.swift) 和具体实现交叉核对。17 类有分享路径，17 类有个人盘路径。

- 首页 → 分享浏览。分别测试空码、错误提取码、目录分页、单文件、超限文件与转存。游客列指免登录下载路径，要求链接和访问权限有效。可浏览不保证可下载。
- 网盘 → 账号 → MyDriveView。下表“读写”包括个人盘列目录、取文件、上传、新建目录、改名、移动、删除。各操作独立用测试目录和副本验收，分别测空间不足、同名、取消与无写权限。配额取自服务端。未知上限必须根据账号等级和接口结果实测。
- 转存列只指从分享存入自己网盘。分享列为个人盘创建链接的选项，常规为永久、1、7、30 天，具体以服务为准。“管理”含查看和撤销，需资源所有者权限。云端离线任务在服务端运行，HTTP 含 HTTPS。每项分别测试新建、查询与可用操作，禁止据此推断本机协议。
- 各行最后一列标出源码关联的测试夹具。独立 OAuth 登录待配置，Dropbox 另有手动令牌入口（b2dc073），其他条件以源文件和响应为准。网盘实测均待授权。

|平台与实现|账号入口 / 游客下载|个人盘 / 配额|转存|分享创建与权限|云端离线|操作与大小边界|状态 / 用例|
|---|---|---|---|---|---|---|---|
|夸克网盘 · [QuarkFamily](../CloudnKit/Sources/CloudnKit/Share/QuarkFamily.swift)|网页/可|读写/有|有|常规|受限|游客约50MB，需核实服务策略|已实现待测 · [DriveManagerQuarkBaiduTests](../CloudnKit/Tests/CloudnKitTests/DriveManagerQuarkBaiduTests.swift)、[QuarkFamilyTests](../CloudnKit/Tests/CloudnKitTests/QuarkFamilyTests.swift)|
|UC 网盘 · [QuarkFamily](../CloudnKit/Sources/CloudnKit/Share/QuarkFamily.swift)|网页/可|读写/有|有|常规|—|仅正常下载路径，受限预览已移除|已实现待测 · [DriveManagerQuarkBaiduTests](../CloudnKit/Tests/CloudnKitTests/DriveManagerQuarkBaiduTests.swift)、[QuarkFamilyTests](../CloudnKit/Tests/CloudnKitTests/QuarkFamilyTests.swift)|
|迅雷网盘 · [Xunlei](../CloudnKit/Sources/CloudnKit/Share/Xunlei.swift) [XunleiOffline](../CloudnKit/Sources/CloudnKit/Share/XunleiOffline.swift)|网页/否|读写/有|有|常规|HTTP、磁链、电驴、FTP、thunder|上传分片约5MB，至多10000片|已实现待测 · [DriveManagerXunlei115Tests](../CloudnKit/Tests/CloudnKitTests/DriveManagerXunlei115Tests.swift)、[DrivePlatformTests](../CloudnKit/Tests/CloudnKitTests/DrivePlatformTests.swift)|
|百度网盘 · [Baidu](../CloudnKit/Sources/CloudnKit/Share/Baidu.swift) [BaiduOffline](../CloudnKit/Sources/CloudnKit/Share/BaiduOffline.swift)|网页/否|读写/有|有|常规|HTTP、磁链、电驴、FTP|拒绝空上传，2048片，普通4MB，会员16或32MB|已实现待测 · [DriveManagerQuarkBaiduTests](../CloudnKit/Tests/CloudnKitTests/DriveManagerQuarkBaiduTests.swift)、[DrivePlatformTests](../CloudnKit/Tests/CloudnKitTests/DrivePlatformTests.swift)|
|139 网盘 · [C139](../CloudnKit/Sources/CloudnKit/Share/C139.swift)|网页/否|读写/有|有|常规|—|上传检查50GB|已实现待测 · [DriveManager123C139Tests](../CloudnKit/Tests/CloudnKitTests/DriveManager123C139Tests.swift)、[DrivePlatformTests](../CloudnKit/Tests/CloudnKitTests/DrivePlatformTests.swift)|
|123 云盘 · [Pan123](../CloudnKit/Sources/CloudnKit/Share/Pan123.swift) [Pan123Offline](../CloudnKit/Sources/CloudnKit/Share/Pan123Offline.swift)|网页或密码/否|读写/有|有|常规|HTTP、磁链|文件限制依账号|已实现待测 · [DriveManager123C139Tests](../CloudnKit/Tests/CloudnKitTests/DriveManager123C139Tests.swift)、[DrivePlatformTests](../CloudnKit/Tests/CloudnKitTests/DrivePlatformTests.swift)|
|115 网盘 · [Pan115](../CloudnKit/Sources/CloudnKit/Share/Pan115.swift) [Pan115Offline](../CloudnKit/Sources/CloudnKit/Share/Pan115Offline.swift)|网页/依设置|读写/有|有|永久、1、3、7、15天|HTTP、磁链、电驴、FTP|上传按服务上限，超过10MB分片|已实现待测 · [DriveManagerXunlei115Tests](../CloudnKit/Tests/CloudnKitTests/DriveManagerXunlei115Tests.swift)、[DrivePlatformTests](../CloudnKit/Tests/CloudnKitTests/DrivePlatformTests.swift)|
|光鸭云盘 · [GuangYa](../CloudnKit/Sources/CloudnKit/Share/GuangYa.swift) [GuangYaOffline](../CloudnKit/Sources/CloudnKit/Share/GuangYaOffline.swift)|密码/可|读写/有|有|常规|HTTP、磁链、电驴、FTP|上传至多10000片|已实现待测 · [DriveManagerLanzouGuangYaTests](../CloudnKit/Tests/CloudnKitTests/DriveManagerLanzouGuangYaTests.swift)、[DrivePlatformTests](../CloudnKit/Tests/CloudnKitTests/DrivePlatformTests.swift)|
|蓝奏云优享版 · [ILanzou](../CloudnKit/Sources/CloudnKit/Share/ILanzou.swift)|密码/可|读写/有|有|—|—|上限依账号|已实现待测 · [DriveManagerLanzouGuangYaTests](../CloudnKit/Tests/CloudnKitTests/DriveManagerLanzouGuangYaTests.swift)、[DrivePlatformTests](../CloudnKit/Tests/CloudnKitTests/DrivePlatformTests.swift)|
|蓝奏云 · [Lanzou](../CloudnKit/Sources/CloudnKit/Share/Lanzou.swift)|密码或网页/可|读写/无|无|永久|—|普通上传约100MiB及扩展名限制|已实现待测 · [DriveManagerLanzouGuangYaTests](../CloudnKit/Tests/CloudnKitTests/DriveManagerLanzouGuangYaTests.swift)、[LanzouTests](../CloudnKit/Tests/CloudnKitTests/LanzouTests.swift)|
|阿里云盘 · [Aliyun](../CloudnKit/Sources/CloudnKit/Share/Aliyun.swift) [AliyunDrive](../CloudnKit/Sources/CloudnKit/Share/AliyunDrive.swift)|网页/否|读写/有|有|常规|—|按服务分片和返回上限|已实现待测 · [AliyunDriveTests](../CloudnKit/Tests/CloudnKitTests/AliyunDriveTests.swift)、[GlobalDriveTests](../CloudnKit/Tests/CloudnKitTests/GlobalDriveTests.swift)|
|Google 云端硬盘 · [GoogleDrive](../CloudnKit/Sources/CloudnKit/Share/GoogleDrive.swift) [GoogleDriveAPI](../CloudnKit/Sources/CloudnKit/Share/GoogleDriveAPI.swift)|OAuth/可|读写/有|有|公开查看或编辑、永久、管理|—|Docs导出约10MB限制，上传分片为256KiB倍数|OAuth 外部阻塞 · [CredentialRenewalTests](../CloudnKit/Tests/CloudnKitTests/CredentialRenewalTests.swift)、[GlobalDriveTests](../CloudnKit/Tests/CloudnKitTests/GlobalDriveTests.swift)|
|OneDrive · [OneDrive](../CloudnKit/Sources/CloudnKit/Share/OneDrive.swift) [OneDriveGraph](../CloudnKit/Sources/CloudnKit/Share/OneDriveGraph.swift)|OAuth/可|读写/有|无|公开或组织、查看或编辑、密码、管理|—|上传分片为320KiB倍数，权限依租户|OAuth 外部阻塞 · [CredentialRenewalTests](../CloudnKit/Tests/CloudnKitTests/CredentialRenewalTests.swift)、[GlobalDriveTests](../CloudnKit/Tests/CloudnKitTests/GlobalDriveTests.swift)|
|PikPak · [PikPak](../CloudnKit/Sources/CloudnKit/Share/PikPak.swift) [PikPakDrive](../CloudnKit/Sources/CloudnKit/Share/PikPakDrive.swift)|密码/否|读写/有|有|常规|HTTP、磁链、电驴|上传按约10MB分片|已实现待测 · [PikPakTests](../CloudnKit/Tests/CloudnKitTests/PikPakTests.swift)|
|天翼云盘 · [Cloud189](../CloudnKit/Sources/CloudnKit/Share/Cloud189.swift) [Cloud189Drive](../CloudnKit/Sources/CloudnKit/Share/Cloud189Drive.swift)|密码或网页/否|读写/有|有|永久、1、7天|—|上传分片按文件大小调整|已实现待测 · [Cloud189Tests](../CloudnKit/Tests/CloudnKitTests/Cloud189Tests.swift)|
|Dropbox · [Dropbox](../CloudnKit/Sources/CloudnKit/Share/Dropbox.swift)|手动令牌或自配OAuth/可|读写/有|无|公开查看、付费密码与到期、管理|HTTP，20GB，列表限会话|文件直链约4小时，文件夹ZIP限20GB及一万项，上传单片不超过150MB|已实现待测 · [DropboxTests](../CloudnKit/Tests/CloudnKitTests/DropboxTests.swift)|
|城通网盘 · [CtFile](../CloudnKit/Sources/CloudnKit/Share/CtFile.swift)|无/可|无/无|无|—|—|仅分享，需核对访客限制|已实现待测 · [ShareOnlyDrivesTests](../CloudnKit/Tests/CloudnKitTests/ShareOnlyDrivesTests.swift)|
|WebDAV · [WebDAV](../CloudnKit/Sources/CloudnKit/Share/WebDAV.swift)|服务器凭据/无分享|读写/有|无|—|—|需服务器支持写操作与配额属性|已实现待测 · [WebDAVTests](../CloudnKit/Tests/CloudnKitTests/WebDAVTests.swift)|

## 保留 Cloudn · 使用流程

下列 Swift 名均对应同名文件或类型。[界面](../Cloudn/Views) 调用 [服务](../Cloudn/Services) 及 [CloudnKit](../CloudnKit/Sources/CloudnKit)。[测试目录](../CloudnKit/Tests/CloudnKitTests) 下的类名省略 Tests 后缀。下表的用例列给出已存在的测试或待执行项。

|入口与能力|源码|条件与验收|状态|实测证据或待测项|
|---|---|---|---|---|
|首页输入、粘贴与拖入|ResolveView、LinkDrop、ShareLinkParser、VideoLinkParser|混合分享文字、提取码、短链，核对目标和错误|已实现待测|LinkParser、ResolveFlow，短链需联网|
|首页口令|QuarkKouling、XunleiKouling|分别测试本地识别、拒绝外部服务和超时，第三方服务需自有配置及同意|外部阻塞|QuarkKouling、XunleiKouling，服务待配|
|首页批量、收藏、最近|BatchView、BatchJob、BookmarksView、BookmarkStore|重复、无效、部分失败，重启核对记录|已实现待测|ResolveFlow，持久化界面待测|
|结果选择与多条展开|VideoResultView、BilibiliCollections、ProfileCollections|选择实际格式、清晰度、分 P、主页、字幕与图集，核对分页去重|已实现待测|DomesticVariants、OverseasVariants、CollectionsSubtitles、ProfileCollections|
|任务 → HTTP 下载|DownloadStore、DownloadEngine、RangeTransfer|调试入口用回环下载 5,242,919 字节，校验 Documents，重启再检查文件|实测通过|[e7cb24f 双模拟器](https://github.com/Darkspace-As/lanfetch/actions/runs/51586569978/job/159441337962)，不含手动点按|
|任务 → 暂停、继续、重试、过期刷新|DownloadEngine、DownloadStore、RetryPolicy|HTTPS、未知长度、零字节、200/206/416、URL 失效、账号过期、同长度换源。无有效验证器重下|已实现待测|DownloadEngine、RangePlan、DownloadResilience、CredentialRenewal，真实过期未测|
|任务 → 分组、多选与来源|DownloadsView、DownloadModels、RangeTransfer|按组批量暂停、删除和重试，强校验下多来源缺一路不拼错片|已实现待测|ChunkScheduler、DownloadEngine，跨站样例待测|
|设置 → 下载与代理|DownloadSettingsViews、NetworkProxyView、RateLimiter、WebProxy|对 HTTP、WebKit 分别测代理和速度，不推及后台与 BT|已实现待测|DownloadSettings，流量实测待做|
|任务 → 后台交接|BackgroundTransfers、DownloadEngine|系统 URLSession 委托，锁屏、重启、被系统回收、主动强退分测，返回 200/416 禁止拼接|系统受限|BackgroundHandoff，未做真机|
|网盘 → 上传与临时副本|UploadStore、TransferReceipt、Baidu|选测试文件上传，取消与断网，清理前校验父目录、任务记录和唯一副本|已实现待测|UploadDrive、UploadSupport、Upload115、TransferReceipt，服务端未测|
|结果或浏览器 → HLS|HLSTransfer、MediaProbe|自有多档播放列表、分片丢失与重新进入，不允许受保护媒体|已实现待测|HLSVariants，设备播放待测|
|结果 → 分轨合并、字幕|MediaTools、VideoResultView|自制音视频检查时长与同步，按实际轨道导出字幕。无通用 MPD 支持|已实现待测|CollectionsSubtitles，合轨待测|
|文件 → 转封装|TSRemuxer、MKVRemuxer、MediaTools|分别验证可用轨、未知编码及截断文件。仅限受支持的封装和编码组合|已实现待测|TSRemuxer、MKVRemuxer，未测相册兼容|
|结果或文件 → 保存图片、实况|LivePhoto、MediaTools、AppModel|自有配对图片与短片，拒绝相册权限后保留文件|已实现待测|LivePhotoParsing，Photos 待测|
|结果、网盘、文件 → 预览|MediaPreview、RemoteFilePreview、FilePreview、TextPreview|在线播放，本地音视频、文本编码、超大文件和不可预览类型|已实现待测|待设备回归|
|首页 → 浏览器|SnifferView、PageMediaScanner、WebLoginView|授权会话、响应下载接管、媒体发现、退出登录后隔离|已实现待测|PageMediaScanner、OverseasLogin，WebKit 待测|
|浏览器 → MSE/blob 录制|MSERecorder、MSESegments|只测页面实际追加且能捕获的自有媒体片段，切后台或页面丢失须中止或保留结果，任意 blob 不保证可读|系统受限|MSESegments，录制待测|
|首页 → 磁链或种子|TorrentView、TorrentFetchStore、TorrentSwarm、TorrentStorage|本机测试种子，获取元数据、选择文件、校验错误块、重启续传、目录越界拒绝|已实现待测|Torrent、DownloadResilience，未测真实对等网络|
|首页 → GitHub|GitHubViews、GitHub|目录、分支与标签引用、Release 资产、raw 各测一次，私库需合法令牌并核对线路不外泄|已实现待测|GitHub，私库及重定向联测待做|
|系统分享表 → 首页待处理|CloudnShare、ShareInboxBanner|同一 App Group 确认或忽略，过期清除，不可用时手动复制|已实现待测|已验证嵌入，未实测跨进程|
|文件 → 查找、拖出与导出|LocalFilesView、DocumentPicker、AppSettings|系统文件 App、默认目录、外部书签撤销、同名、满盘和导出失败|已实现待测|DownloadImport，权限及满盘待测|
|主屏与锁屏|QuickActions、Notifier、DownloadActivity、CloudnWidget|冷启动快捷入口、通知允许和拒绝、实时活动进度与结束|系统受限|已验证扩展嵌入，真机待测|
|平台 → 多账号、设置 → 账号与备份|AccountListView、AccountStore、AuthBackupView、AuthBackup、Keychain|切换账号、过期、重新授权、本人导出后恢复，备份不含下载文件|已实现待测|CredentialRenewal、PasswordLogin，跨设备待测|
|设置 → 更新、诊断|SettingsView、Theme、UpdateChecker、DownloadDebugView、Log|明暗主题、大字、读屏、减少动画，检查版本并审阅脱敏日志|已实现待测|UpdateChecker，无正式发行|
|五区导航与 iPad|AppTabView、LocalFilesView、LinkDrop|首页、任务（含文件）、平台、插件、设置。分栏、窗口缩放、键盘和拖放分别验收|已实现待测|分屏、硬件键盘和辅助功能待测，脚本执行范围见测试报告|

## 吸收 Woodearth

对照 [core](https://github.com/TinyXit/woodearth-downloader/tree/225d661e0dc5127d991a1378f53377f1457e795e/app/src/main/java/com/woodearth/downloader/core) 与其中 plugin 子目录。仅复用 CloudnKit 的账号、队列和文件发布路径。规则会话不共享账号。

|来源与功能|iOS 入口及证据|适用条件和验收|状态|实测证据|
|---|---|---|---|---|
|Models.kt、DownloadEngine.kt，分片与连接|851f2ef · 下载设置和任务选项 TransferOptionsView、RangeTransfer|任务 1–16 个连接，初始分片独立到 64，自动档按大小约每 4 MiB 一路，服务器不满足要求降级|已实现待测|TransferPolicy、ChunkScheduler，设备资源与速度待测|
|TaskManager.kt，队列|851f2ef · DownloadsView、DownloadEngine|高优先级先入槽，同级保序，运行任务不抢占，批量控制复用原入口，核对速率和分片进度|已实现待测|TransferPolicy，交互待测|
|Plugin.kt、PluginPack.kt，本地包|9eafcf2 · 插件 → 导入插件 → 文件导入 → RuleLibraryView、RuleArchive|导入单个 plugin.json 的 ZIP，核对来源、权限和校验值，启停、原包导出、升级、回滚与删除|已实现待测|[自制夹具](../Examples/README.md)，未验证外部包|
|PluginEngine.kt，授权与解析|9eafcf2 · 规则 → 选画质 → 输入链接 → 授权 → 确认 → 原队列|仅单站 HTTPS、单步 JSON、可选一次性表单、匿名直链，禁止跨站、重定向和未声明权限|已实现待测|d2181c4 · RulePluginTests 用自制包和模拟 HTTPS 从配置、授权测至原队列保存字节，真实服务待测|
|PluginSource.kt，来源与维护|e7cb24f · 插件 → 插件源与订阅，RuleSourcesView、RuleCatalog、RuleLibrary|澜取固定源锁定 URL 与摘要。最多 8 个用户订阅，显式刷新，失败保留旧缓存，限制同主机，禁止跨源更新。本地最多 32 项，前一版本可回滚|已实现待测|RuleCatalogTests，来源发布者签名和 Woodearth 外置包未验证|
|网页与界面脚本|无执行入口|需隔离 WebKit、导航、子资源、桥接、授权与存储|待实现|无，未知规则直接拒绝|
|NetworkGuard.kt，网络策略|分片与连接 → 新增普通文件仅在 Wi-Fi 下载，DownloadStore、DownloadEngine、RangeTransfer|前台按网络调度并禁止蜂窝，离线排队后自动恢复，手动暂停保持。排除解析、HLS、分轨、BT、上传与后台交接|已实现待测|ea86cda · 测试注入网络变化并核对文件内容与手动暂停，设备切网未测|
|文件命名、子目录与冲突策略|任务长按 → 任务选项，TransferOptionsView、DownloadDestination|普通文件可选自动编号或遇同名停止，保留原件。无覆盖选项。外部目录先暂存再发布|已实现待测|DownloadEngine 测冲突重试、目录链接、外部复制，文件提供商撤权待测|

## 新增能力

|来源|入口和源码|适用条件与验收|状态|实测证据|
|---|---|---|---|---|
|[RFC 5854](https://www.rfc-editor.org/rfc/rfc5854.html) 与 aria2 设计，b687372|首页 → 加号 → MetalinkView → 勾选 → 原队列，Metalink、DownloadEngine|UTF-8 清单 ≤512 KiB，最多 128 文件、各 16 个 HTTPS 地址，必须有长度及 SHA-256。按优先级失败切换，校验失败不得发布|已实现待测|Metalink、DownloadEngine，本地夹具与真实站点分开|
|LanFetch 39b82c7|临时转存后 → TransferReceipt|记录丢失或目录不符禁止删除，可能留空目录或副本|已实现待测|TransferReceipt，未用用户网盘|
|LanFetch 73bc93d|启动与任务更新 → DownloadArchive、Keychain|旧任务表和备份迁移、损坏回退、密钥锁定时保护原数据|已实现待测|3681563 · ArchiveTests，Apple 与 Linux 分开计|
|澜取公开样例 e7cb24f|固定源 → 获取规则 → 解析 → 下载 .meta4 → 按清单下载自制包|仅限本项目固定 HTTPS 路径，检查最终字节与标识|实测通过|[Linux Swift 原队列联网测试](https://github.com/Darkspace-As/lanfetch/actions/runs/51586569978/job/159441337553)，界面未自动点按|
|澜取 e7cb24f|AppModel → DownloadEngine → DownloadArchive|本地下载完成后杀进程，重开核对状态、路径、字节数和存档外层|实测通过|iPhone 17 Pro、iPad Pro 13-inch (M5) 模拟器，见 [日志时间](TEST_REPORT.md)。真机待测|
|澜取 dda5f19|插件 → [16 份内置插件](../Examples/README.md) → BuiltInPlugin → DownloadRequest|逐项验证示例、数量、去重、JSON 深度、越界和拒绝非法地址。每项限明确格式|实测通过|[Linux 逐个解析与 GitHub 示例真实下载](https://github.com/Darkspace-As/lanfetch/actions/runs/51598621796/job/159481519528)，其余格式只测本地解析|
|澜取 9c54a10|插件 → 内置插件 → 选择输入 → 勾选下载|输入更改清空、禁用、分类搜索、文件导入、前台队列，导入规则另走导入页|已实现待测|界面与 Swift 解析分开验收|
|澜取 9c54a10|平台 → 网盘 / 视频平台 → AccountsView|切换、登录、排序、恢复配置，核对失效提示|已实现待测|真实账号待授权|
|澜取 beda5fb|[插件、视频平台、我的、设置、主题和相关问题](ui/README.md)|两台模拟器各核对六个页面、选中导航和界面内容，无系统对话框或启动动画|实测通过|[Xcode 作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51625771197/job/159572523712)，只核对截图所示初始状态|
|澜取 694924c|AppModel Debug 模拟器检查 → BuiltInPlugin、AppSettings → 重启|在应用内读取 16 份资源并核对示例文件名，写入八套主题并重启核对青瓷、自选色和深色模式|实测通过|[双模拟器进程检查](https://github.com/Darkspace-As/lanfetch/actions/runs/51601295984/job/159490444693)，未自动点按|
|澜取 9c54a10|设置 → 主题 / 账号与备份 / 相关问题 → ThemeView、SettingsView、AccountFAQView|八套主题、深浅外观、自选与恢复、重启与升级，设置分组和帮助展开|已实现待测|真机与辅助功能待验收|
|[扩展清单](OPEN_SOURCE.md)|FTP/FTPS/SFTP、媒体扩展、BT 兼容与存储|每批先跑本地样例与构建成本评估|待实现|无嵌入外部引擎的结果|

## 0.2.0 · UI 重构增量

|来源|入口与源码|适用条件与验收|状态|实测证据|
|---|---|---|---|---|
|澜取 40d6630|任务 → [TaskListQuery](../CloudnKit/Sources/CloudnKit/Download/TaskListQuery.swift)|六字段、升降序、大小未知、旧记录无完成时间、分段和筛选。只对展示副本排序|实测通过|[核心测试](https://github.com/Darkspace-As/lanfetch/actions/runs/51638644574/job/159615532933) 的 TaskListQueryTests，不含系统菜单|
|澜取 40d6630|导入插件 → 链接导入 → RuleCatalog|从自制包直链获取，拒绝摘要不符、无效 URL 与跨来源更新|实测通过|同上 RuleCatalogTests 含独立 HTTPS 联网测试。未验证任意第三方安装包|
|澜取 fc70d9a|平台 → 文件夹 → 文件 → MyDriveView|个人盘账号条件、目录、排序和登录续期。退出账号不保留旧栈|已实现待测|未接入用户账号|
|澜取 fc70d9a|设置 → 账号与备份、主题、网络与 BT、更新与关于|原偏好和账号目录，检查授权、重装及真机恢复|已实现待测|[界面验收](UI_REVIEW.md)，真机未测|
|澜取 a230afc|[订阅版本选择](../Cloudn/Views/Resolve/RuleSourcesView.swift) → RuleCatalog → RuleLibrary|同一标识的两个版本，拒绝同版重复及内容不符，不允许普通降级，回滚保留原来源|实测通过|[核心用例](https://github.com/Darkspace-As/lanfetch/actions/runs/51639927028/job/159619805376) 的真实 v1/v2 样例，未接入第三方源|
|澜取 a230afc|Xcode Release → [未签名设备包](https://github.com/Darkspace-As/lanfetch/actions/runs/51639927028/job/159619804893)|三个 arm64 可执行文件、目标系统及标识、16 份内置插件、IPA 完整性与散列|实测通过|[包核验](TEST_REPORT.md)，真机安装与签名另计|
|澜取 18e2bff|[Release 设备作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51647376371/job/159644573601)|核验构建 4 的主应用与扩展平台、版本及内置资源|实测通过|[设备包验证](TEST_REPORT.md)，未签名，未真机安装|
|澜取 18e2bff|[六栏目、主题与相关问题](ui-v2/README.md)|两种模拟器检查所示状态、图标对齐与单一返回栈。脚本独立验证下载、重启、收藏、历史、账号备份、深链与主题|实测通过|[双设备模拟器](https://github.com/Darkspace-As/lanfetch/actions/runs/51647376371/job/159644574242)，无生产账号|
|澜取 18e2bff|[四组 XCUITest](https://github.com/Darkspace-As/lanfetch/blob/18e2bffa1d6efeb9d36180e6b4e4b0cfc3e05282/LanFetchUITests/NavigationTests.swift)|实际点按加号、粘贴与本地下载，按大小升降序比较行坐标，切换历史、预览、插件搜索与勾选、网盘、设置与主题横屏|实测通过|[4 项零失败](https://github.com/Darkspace-As/lanfetch/actions/runs/51647376371/job/159644574203)，仅限所列的 iPhone 模拟器动作|
|澜取 6efe5d0|[iOS 26.2 交互复测](https://github.com/Darkspace-As/lanfetch/actions/runs/51669274489/job/159717303568)|iPhone 17 Pro 模拟器检查两行中心坐标、历史返回后顺序及 xcresult 计数|实测通过|两行在 373.33 与 447.33 pt 间按方向交换，4 项通过，无跳过|
