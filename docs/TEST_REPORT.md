# 测试报告 · 2026-12-24

[开发分支](https://github.com/Darkspace-As/lanfetch/tree/feat/lanfetch-ui-rebuild) · [Actions](https://github.com/Darkspace-As/lanfetch/actions/workflows/ios.yml)。当前工作站是 Windows，未安装 Xcode 或 Swift。核心测试实际由 GitHub 托管的 Swift 工具链执行，iOS 构建与启动由托管 Mac 执行。下表按 job 记录，个别绿色 job 所在的总工作流未通过，不能混用不同版本的结论。

## 0.2.0 (3) · 第二轮界面重构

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
