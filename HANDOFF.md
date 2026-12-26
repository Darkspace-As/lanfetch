# 澜取交接 · 2026-12-26

> **暂时冻结**　只在项目负责人明确恢复后从 [开发状态](docs/DEVELOPMENT_STATUS.md) 和 [路线图](docs/ROADMAP.md) 接续。以下保留阶段历史，“下一步”仅供恢复后参考。最后设备构建为 0.5.1（11），不要重新安装构建 10 验证合轨。

当前从 [feat/lanfetch-ui-rebuild](https://github.com/Darkspace-As/lanfetch/tree/feat/lanfetch-ui-rebuild) 接续。原 [codex/ios-cloudn-foundation](https://github.com/Darkspace-As/lanfetch/tree/codex/ios-cloudn-foundation) 保留在 `f27d0e4`。起点 main `edcea8a9fc0c2f41fffb089bab012c3dbe3c1390`。保留上游 SwiftUI 工程与 CloudnKit，开发仅限 iPhone 和 iPad。没有正式发布、合并或改写历史。

## 0.5.1 (11) · 冻结基线

[构建 11 应用代码](https://github.com/Darkspace-As/lanfetch/commit/1fa09fd8b133a0f198e22a3c66875274896e1cdf)修复了构建 10 合轨检查过早拒绝首个空缓冲区的问题。请使用构建 11 验证原始 B 站短链。记录中同时核对版本和构建号。未更改界面、数据格式和登录方式。

[构建 11 设备包](https://github.com/Darkspace-As/lanfetch/actions/runs/51835297240/job/160253265445) 已生成并在本机核验，仍需用户签名安装。请参照[测试报告](docs/TEST_REPORT.md)核对构建号、登录和锁屏状态。

双设备模拟器确认样例中有空的时间缓冲区。修复后两轨分别读到 48 和 95 个有效样本，公网系统后台会话 206 恢复与文件摘要通过。首两轮 115 检查在不同模拟器上偶发未启动。[最后复测](https://github.com/Darkspace-As/lanfetch/actions/runs/51844624550/job/160283070941)两台模拟器均通过 115 和小红书回环登录与下载。额外的 iPad npm 用例最后一次无成品。真机重点仍是登录后取址与落盘、原视频声音及同步、真实锁屏时间和后台交接。

## 0.5.1 (10) · 已替代

从 [998a24a](https://github.com/Darkspace-As/lanfetch/commit/998a24abc75d0fa3328354a865654563f0d927fe) 继续。[4ddb0ec](https://github.com/Darkspace-As/lanfetch/commit/4ddb0ec0e7ed6580ef395d0ce351588fd254cfd8) 为构建 10 代码。保留上版标识、主工程、账号和下载协议。更新登录校验、分轨选取和合并检查、探测时切后台的交接与单段续传。加入一小时手动验证记录。

- [0.5.1 (10) 设备构建](https://github.com/Darkspace-As/lanfetch/actions/runs/51816611110/job/160193690742)已通过，未签名 IPA 已核对并交给设备持有人，SHA-256 和安装条件见[测试报告](docs/TEST_REPORT.md)。
- 授权 B 站短链真实文件及公开 HTTPS 非零断点复测已通过，115 列出文件后要求登录，小红书要求登录。各自环境与不适用范围见[测试报告](docs/TEST_REPORT.md)。
- 设备持有人会在 iPhone 登录并回传脱敏结果。下一步按原输入、账号验证、重试、取址、入队、系统回调、成品的顺序核对。不要索取密码、访问码、Cookie 或账号备份。优先确认授权会话、锁屏期间系统写回和真实分轨播放，不能以本地登录页或 WSL 合并替代。
- 独立测试输入、音视频和签名资料不提交，模拟器的外网续传使用公开文件并核对固定摘要，不解压或执行。

## 0.5.0 (9) · 历史开发

从 [0544545](https://github.com/Darkspace-As/lanfetch/commit/05445458429925612e9a2e10d74f6caa6fc4b6c4) 接续。[d9557f8](https://github.com/Darkspace-As/lanfetch/commit/d9557f87de2cf48e4c848940b9c369f835dc8511) 加入 115 与小红书授权重试、分轨恢复和后台交接标识。[bd36f45](https://github.com/Darkspace-As/lanfetch/commit/bd36f456904cd0e2d62676352bf06972a02e2009) 将单文件 115 登录留在首页，是[设备 IPA](https://github.com/Darkspace-As/lanfetch/actions/runs/51792134723/job/160115707320)的代码。之后 [872e1fd](https://github.com/Darkspace-As/lanfetch/commit/872e1fd592a3ee6faed1b0f697e9cb1201f7e4a4) 调整等待时间，[efe1f77](https://github.com/Darkspace-As/lanfetch/commit/efe1f773af7c7be909d65aaaef4f518afa236210) 增加 HttpOnly 测试登录和分阶段诊断。两次只修改测试和工作流，未改变设备包代码。

- 分发给开发者的是未签名的 arm64 Release，iOS 17+，13,339,624 字节，SHA-256 `d40de94fa1f91dc7ff307ac6b46f319185940e9a0b4bd32103309ae595ef5dfc`。使用上版实际签名身份、应用标识、钥匙串及应用组，重新签署主应用和两个扩展。先备份重要文件与账号，避免卸载。
- [最终双设备复测](https://github.com/Darkspace-As/lanfetch/actions/runs/51811935612/job/160178728490)中，两台模拟器均首次通过 115 和小红书的本地 HttpOnly 登录与成品校验、B 站自制双轨合并和重启续传。前几轮存在登录不稳定现象，尚未验证真实站点登录后的成品。
- 分次结果和复测命令见[测试报告](docs/TEST_REPORT.md)。外部站点授权与模拟器本地授权分别记录。重复测试时保留每次文件验证和失败证据，避免只引用最终状态。
- 后续优先在设备上通过澜取的正常网页登录验证 115 和小红书、实际视频合并、覆盖安装及锁屏传输。关注导航时序、断网、系统回收、手动强退和外部目录变化。不得转用其他应用的登录状态或把用户链接、票据带入 CI。

## 0.4.0 (7) · 历史开发

从 [6d19172](https://github.com/Darkspace-As/lanfetch/commit/6d19172cb189abdadf7e8bcd14af94373f4c5ec3) 接续。[b494565](https://github.com/Darkspace-As/lanfetch/commit/b494565639ebef6399afe6f5c2f08ba124001c28) 是此次 [Xcode 26.3 Release 设备包](https://github.com/Darkspace-As/lanfetch/actions/runs/51769872530/job/160044399164)的准确代码。已核对 iOS 17+、arm64、主应用与分享和实时活动扩展、三项规则源、十六项离线工具和清单。未签名，13,299,972 字节，SHA-256 为 `1d99d2eb34da5fd32d72b05a3076708f1b0a4803774cdadbc7e0d8bf98e817a7`。只上传加密构建产物，不在仓库或日志留私钥。沿用原有签名身份及容器权限侧载。

- [构建 6](https://github.com/Darkspace-As/lanfetch/commit/7285e31aa5d9e8b91023c04c962e8f826d447b54) 的 iPhone 和 SE 截图暴露粘贴标题截断。构建 7 用空输入独立按钮和按宽度换行的操作组修正，增加控件宽度检查。登录弹窗保存原始分享，115 重新登录仍被拒时停止自动弹窗。
- 首页、分享和手动输入复用 ResolveView。WebDAV 只匹配当前主账号的根目录，dav(s) 可显式进入配置。115 分享缺访问码或登录时可就地处理。B 站的分 P 序号用于刷新与去重，默认优先推荐质量，保留每次选择。
- 启动时校验随包清单，向已有 RuleLibrary 一次性补入缺少的三个规则。原渠道、停用、卸载和回滚应保持。手动刷新订阅后由用户确认更新。规则 JSON 与 ZIP 统一审阅。详见[源规范](docs/SOURCE_SPEC.md)。
- [真站与互通结果](docs/TEST_REPORT.md)已区分测试环境。抖音与 B 站公开短链经本地核心取得成品。B 站本机测试合轨使用独立工具。WebDAV 使用临时 WsgiDAV 服务完成上传与下载。115 真实分享在取址时报 990001，小红书需要登录。
- [模拟器与图集](docs/ui-v4/README.md)已核对 iPhone、iPad、SE 和大字号首页。两台完整模拟器均完成 115 和 WebDAV 回环下载、进程重开及内置 npm 规则联网成品检验。
- [交互复测](https://github.com/Darkspace-As/lanfetch/actions/runs/51769872530/job/160059376846)在 iPhone 17 Pro 模拟器上四项通过。构建 7 的核心、模拟器、交互与设备包作业均成功。
- 后续在保留相同签名身份的设备上先测旧版覆盖与任务恢复，再验证 115、小红书在应用内登录并返回原输入、iOS AVFoundation 合轨、外网 WebDAV 和实际后台切换。勿复制个人凭据或将授权样例加入 CI。

## 0.3.0 (5) · 历史开发

- 从 [2e9d0d6](https://github.com/Darkspace-As/lanfetch/commit/2e9d0d61ae8d5d55edb0178e67cba912cf578ea2) 接续。[1b62648](https://github.com/Darkspace-As/lanfetch/commit/1b62648ad9e02ae987cee2ce2d6551abe62de98b) 提交公开规则，[4543a7a](https://github.com/Darkspace-As/lanfetch/commit/4543a7a346883dadb4e204c6411e8950104c9da0) 提交固定清单。[fb82136](https://github.com/Darkspace-As/lanfetch/commit/fb82136f68fc9ee9ed0b8cc797f2abbf0f3c44bf) 包含规则、下载校验和核心回归，[c1fd3a4](https://github.com/Darkspace-As/lanfetch/commit/c1fd3a48379943e15323ecabdd978a219e631d56) 包含首页、五栏目、文件和插件层级。
- [60a8f24](https://github.com/Darkspace-As/lanfetch/commit/60a8f24d054e229f76c436913b8c20e3704d5cb1) 更新图标、构建号、模拟器和交互检查。因复现 WebDAV 异端口认证头问题，在旧构建排队时取消。随后 [c53d57f](https://github.com/Darkspace-As/lanfetch/commit/c53d57f7fa0268b1fea7efbf844a035ddbef7c1c) 的[核心作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51728411922/job/159911479617)通过。发现同名替换误删后也取消了排队中的 Apple 作业。
- [332d0a7](https://github.com/Darkspace-As/lanfetch/commit/332d0a75cec755e66b0ef2fa5a6e72cb49bcfb6a) 增加了成品身份校验、批量删除失败保留记录、错误恢复提示和归档直链判断。[Apple 构建](https://github.com/Darkspace-As/lanfetch/actions/runs/51730077807) 报订阅页 Section 参数错误，未交付。
- [1adce98](https://github.com/Darkspace-As/lanfetch/commit/1adce9802d02e80e66e3ae9d4fa4c4c4021e7847) 修复订阅分组。[Xcode 26.3 设备作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51732279898/job/159923873452) 生成未签名的 iOS 17+ arm64 Release 包 0.3.0 (5)，13,217,927 字节。主应用、分享与实时活动扩展及内置资源已核验。IPA SHA-256 为 `da0e3b15a9ec900a3ff15be66ab4be8645087909628818d6516e1afcacd055cf`。
- [交互作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51732279898/job/159923873586) 通过。首次模拟器在 iPhone 实测 npm 文件后采集页面超时。[1e88422](https://github.com/Darkspace-As/lanfetch/commit/1e8842219f82340357b47a286aac3cd0bae83e74) 只改 scripts/simulator.sh，使用[模拟器专项](https://github.com/Darkspace-As/lanfetch/actions/runs/51736091539/job/159942575703) 重试，不重新打包。Apple Silicon 无可用主机后切换备用池成功。已核对 iPhone 和 iPad 的 npm 实际文件、回环文件及重启。见 [42 张原图](docs/ui-v3/README.md) 和[界面偏差](docs/UI_REVIEW.md)。
- 本地 Swift 已验证三个公开规则的四个真实文件、原生 GitHub raw 与 Release 公开附件、回环 WebDAV 和 HTML 误存。固定快照本机遇到 503，GitHub 核心作业的固定样例成功。无需搭建远程执行器。可从 [Examples](Examples/README.md) 文件导入。
- 跨进程复测用旧版写出的暂停状态、完成文件和安装来源，在新版原目录继续下载并逐字节核对通过。仅限隔离的 CloudnKit 存储，不含真机覆盖安装。
- 接续先看[测试报告](docs/TEST_REPORT.md)、[来源规范](docs/SOURCE_SPEC.md)、[迁移记录](docs/SOURCE_MIGRATION.md)、[界面验收](docs/UI_REVIEW.md)。订阅信息和旧安装来源 ID 分开维护。不要把默认规则地址改成浮动分支。

## 原始导入与历史里程碑

|阶段|已推送的代码提交与范围|验收位置|
|---|---|---|
|A|[0b3bc09](https://github.com/Darkspace-As/lanfetch/commit/0b3bc09e0ce6b86826a5c4eda563763fd93ca8a7) 应用、扩展、资源、测试与许可|[引入差量](docs/upstream/IMPORT.md)，Xcode 构建与核心测试|
|B|[0679322](https://github.com/Darkspace-As/lanfetch/commit/0679322351728fc08c2125a5013f2dfd04827b29) 身份、五区导航、分享收件箱、文件页，[b2dc073](https://github.com/Darkspace-As/lanfetch/commit/b2dc073bc1bbd9b8d9a15ef1cff25d12d0a25cb1) 独立 Dropbox|双设备模拟器回环下载。平台和无障碍回归未完成|
|C|[851f2ef](https://github.com/Darkspace-As/lanfetch/commit/851f2ef7e112a2d14d0e97f7dea4ba539c310868) 调度与分片，[48d013f](https://github.com/Darkspace-As/lanfetch/commit/48d013f9c0a2271e8444745e1782630c70eaed85) 零字节，[9eafcf2](https://github.com/Darkspace-As/lanfetch/commit/9eafcf2c8cd69cdd2125fa66b9e20311c8bf139e) 本地规则，[ea86cda](https://github.com/Darkspace-As/lanfetch/commit/ea86cda83ffc1eb70dfa3a38274246eddc965a4f) Wi-Fi 和后台策略，[d2181c4](https://github.com/Darkspace-As/lanfetch/commit/d2181c42e10dc5a92939a4a8b049e3f3ad0df03e) 插件端到端夹具，[fbe3ff0](https://github.com/Darkspace-As/lanfetch/commit/fbe3ff03abe4eb7a32576f5649ff5b79a6596fd4) 任务保存选项，[e7cb24f](https://github.com/Darkspace-As/lanfetch/commit/e7cb24f9f81497a5be87e5d5c9cbccd6b7a5d63c) 固定源与独立订阅|[能力矩阵](docs/CAPABILITY_MATRIX.md) 和 [规则说明](Examples/README.md)。仅单步规则子集|
|D|[b687372](https://github.com/Darkspace-As/lanfetch/commit/b68737220ae0af82c145b6fbf315ec5b1e744356) Metalink 导入与保存校验|[扩展清单](docs/OPEN_SOURCE.md)。未引入第二个传输引擎|
|E|[39b82c7](https://github.com/Darkspace-As/lanfetch/commit/39b82c7e2832753bbd2d0ae775d186620c4f9b37) 临时副本与 UC 限制，[73bc93d](https://github.com/Darkspace-As/lanfetch/commit/73bc93d68d4fd2c05e00f2555f0128cfa3ed5a4b) 存档，[3681563](https://github.com/Darkspace-As/lanfetch/commit/3681563fb9aa7f96d02be29c52ea7da356715c89) Apple 类型修复，[6c6b3a6](https://github.com/Darkspace-As/lanfetch/commit/6c6b3a64c58534f2eabe0da145e7834a839d6626) 重启检查|[测试报告](docs/TEST_REPORT.md)，真机与分发尚未验收|

## 0.2.0 (4) · 历史设备构建

- [18e2bff](https://github.com/Darkspace-As/lanfetch/commit/18e2bffa1d6efeb9d36180e6b4e4b0cfc3e05282) 统一紧凑宽度的文件和设置返回栈。iPad 限制过长的行宽，八个主题在常规宽度分两排展示。界面测试拆分为四条独立路径。
- [设备构建](https://github.com/Darkspace-As/lanfetch/actions/runs/51647376371/job/159644573601) 生成未签名 IPA，共 9,613,682 字节，SHA-256 为 `2be987972aeff52b04eb61948634dd2a67dac72e4bc93858195a4f9337a2ab41`。实际 CFBundleVersion 为 4。三份 iOS arm64 可执行文件与 16 份内置插件已经核验。旧版 0.2.0 (3) 请勿作为当前验收版本。
- [18e2bff 的四项 CI 作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51647376371) 全部通过。[四组交互](https://github.com/Darkspace-As/lanfetch/actions/runs/51647376371/job/159644574203) 用时 231.616 秒，覆盖 Metalink 入口和粘贴下载、真实行位置、文件预览、插件多级页面、文件和设置跳转及主题横屏。[6efe5d0](https://github.com/Darkspace-As/lanfetch/commit/6efe5d03c0c701f3e924502d9ef6f5a20acb3203) 将交互测试固定在 Apple Silicon，解决 Intel 主机上两次测试程序初始化超时。[复测](https://github.com/Darkspace-As/lanfetch/actions/runs/51669274489/job/159717303568) 的四项均通过，实际行坐标与 xcresult 计数见测试报告。应用代码仍对应 18e2bff。
- [双设备截图](docs/ui-v2/README.md) 取自构建 4 的隔离调试数据。下载和重启验证在普通测试目录独立执行。

## 0.2.0 (3) · 原生界面与任务历史

- [40d6630](https://github.com/Darkspace-As/lanfetch/commit/40d6630d5797fc0d1f03f6fc68607d2f80170925) 替换自绘标签，重排首页、任务、平台、插件、文件、设置。加入导航 UI 测试 target。
- [fc70d9a](https://github.com/Darkspace-As/lanfetch/commit/fc70d9a8fecfe184f19a4e898b081d7f9aae8d72) 修复通知落点、正常续期、插件目录交互及分段深链验证。
- [a230afc](https://github.com/Darkspace-As/lanfetch/commit/a230afc21b3ffa3a8e10b28b7611adbf8b549375) 增加真实版本选择、文件预览与模拟器回归。具体证据见 [测试报告](docs/TEST_REPORT.md) 与 [UI 检查清单](docs/UI_REVIEW.md)。
- [Release 设备构建](https://github.com/Darkspace-As/lanfetch/actions/runs/51639927028/job/159619804893) 完成且已解包核验，未签名 SHA-256 为 `4397a908ba56b485f3d08513e4b473d51a341c8ec7aa2f0ecf8e239b2e28bb7c`。未合并或发布。旧版本记录见下文。

## 0.1.1 (2) · 导航、主题与插件

[最终 CI](https://github.com/Darkspace-As/lanfetch/actions/runs/51625771197) 已通过。测试提交 [beda5fb](https://github.com/Darkspace-As/lanfetch/commit/beda5fb720ec3396db5733e900acd6d00a5aca97) 含截图就绪检查和备用模拟器环境。见 [iPhone 与 iPad 的原始截图](docs/ui/README.md) 及 [测试报告](docs/TEST_REPORT.md)。当前证据覆盖预设场景，仍需真机签名、安装、登录和后台验收。

- [dda5f19](https://github.com/Darkspace-As/lanfetch/commit/dda5f197db6f5b940934fba78d569dcb155202f8) 新增 16 个随应用打包的本地插件，路径和逐项说明见 [内置插件表](Examples/README.md)。
- [9c54a10](https://github.com/Darkspace-As/lanfetch/commit/9c54a10e992f645638626991d1f54875bd8b97bc) 将视频平台移入网盘，插件独立成第 4 个入口。设置分组、八套主题和相关问题都从「我的」打开。iPhone 紧凑导航和 iPad 宽屏侧栏共用选择状态。
- [Linux 核心](https://github.com/Darkspace-As/lanfetch/actions/runs/51598621796/job/159481519528) 658 项本机测试及 1 项独立联网测试通过。设备包和模拟器的独立结论见 [测试报告](docs/TEST_REPORT.md)。
- [694924c 模拟器作业](https://github.com/Darkspace-As/lanfetch/actions/runs/51601295984/job/159490444693) 已验证两台设备的本机下载、16 份资源、八套主题及偏好重启恢复。模拟器截图曾出现外部打开链接确认框，后续通过 85cab96 改用进程内路由断言。外部唤起和手动点按需补测。

## 设备包交付

0.1.1 (2) 交付包对应 [9c54a10 设备构建](https://github.com/Darkspace-As/lanfetch/actions/runs/51598621796/job/159481519135)。已比对主应用、两个扩展和 16 个内置插件，SHA-256 见 [测试报告](docs/TEST_REPORT.md)。签名、安装和后台验收仍需设备与团队配置。后续 [694924c](https://github.com/Darkspace-As/lanfetch/commit/694924c63580116ec3cf9d2d2b416f77bd4e31b6) 补充 Debug 模拟器检查，未调整 Release 功能。

2026-12-24 在 [74e8068](https://github.com/Darkspace-As/lanfetch/commit/74e8068e76df412b62bafb50ce25724c39a704b9) 构建并校验了 0.1.0 (1) 未签名真机 IPA。交付给请求人，未发布。复现方法和摘要见 [测试报告](docs/TEST_REPORT.md)。本次未修改应用源码，未导入签名凭据。

## 已核验的里程碑

早期基线 [e7cb24f9f81497a5be87e5d5c9cbccd6b7a5d63c](https://github.com/Darkspace-As/lanfetch/commit/e7cb24f9f81497a5be87e5d5c9cbccd6b7a5d63c) [完整 CI 通过](https://github.com/Darkspace-As/lanfetch/actions/runs/51586569978)。Apple 专项 10 项通过，独立联网项由 Linux 运行。Xcode 26.3 检查主应用与两个嵌入式扩展，双模拟器回环下载后重新启动，已确认引擎可读回完成记录。继续开发前以远端开发分支为准。


- [3681563 全工作流](https://github.com/Darkspace-As/lanfetch/actions/runs/51582584770) 通过。Xcode 26.3、两个扩展、iPhone 与 iPad 模拟器回环下载、重启和归档保护检查通过。
- [e7cb24f Swift 核心](https://github.com/Darkspace-As/lanfetch/actions/runs/51586569978/job/159441337553) 通过 655 个离线用例与 1 个独立联网用例。自有样本清单与规则包在 docs/examples 目录。

## 恢复后参考顺序

1. 进入 feat/lanfetch-ui-rebuild 后检查 `git status -sb`、`git remote -v` 和最新 Actions。文档提交不触发代码 CI。按测试报告区分代码 SHA 与文档 SHA。
2. 对照矩阵，用自有资源逐项补齐入口到落盘的设备回归。优先分享扩展、系统后台交接与重启、外部目录撤权、任务切网、账号过期与副本身份校验。留存失败类型和脱敏证据。
3. 用 Examples/README.md 的公开链接复测澜取固定源和用户订阅的缓存、撤销与权限。第三方旧格式包先核实许可，再逐包验收。网页与脚本执行前补充网络子资源、会话和存储隔离测试。新增协议按选型表逐批验证。
4. 分发前复核真机桌面图标、非商业表述与 AGPL 口径、商店协议、网页接口和依赖许可。核实版本更新渠道、安装、回滚与对应源码入口。保留说明和历史，勿从早期导入快照发版。

## 最少外部条件

- 真机需 Apple 团队签名权限、三项 App ID 和主应用与分享共用的 App Group，设备需可用于开发测试。标识与回调见 [架构决策](docs/ARCHITECTURE.md)。
- 启用特定服务时才需要自有 Microsoft、Google、Dropbox 客户端注册与回调，以及获授权的口令服务配置。请在本机构建配置和系统授权页面完成，勿通过仓库、聊天或日志传输私钥、口令、Cookie 和访问令牌。
- 线上验收需要专用测试账号、本人有权处理的样本、隔离目录与可审查的插件包。云端副本核验不符时会保留，可能留下空目录。禁止自动清除来源不明的遗留对象。
