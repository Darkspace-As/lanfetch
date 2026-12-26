# 澜取 LanFetch

**iPhone 与 iPad 原生下载工具 · iOS / iPadOS 17+**

> **暂时冻结（Frozen / Development Paused）** · 2026-12-26
>
> 开发版 **0.5.1（11）** 已生成未签名的 Release 设备包，处于真机验收前。项目保留，暂停开发、自动推进和发布。仅在项目负责人明确要求恢复后继续。

[开发状态与成果记录](docs/DEVELOPMENT_STATUS.md) · [未来开发路线图](docs/ROADMAP.md) · [测试报告](docs/TEST_REPORT.md) · [能力矩阵](docs/CAPABILITY_MATRIX.md) · [更新日志](CHANGELOG.md)

澜取将链接、分享文字、网盘、媒体和文件下载放进同一条工作流。目标是让用户从粘贴到打开成品尽量少做选择，同时看得清资源、授权范围、下载进度和失败原因。普通下载在本机运行，无需自建服务。

## 使用入口

|栏目|已经接入的操作|
|---|---|
|首页|主动粘贴、手动输入、分享收件箱、收藏、历史、批量与下载来源。单个明确目标按偏好入队，合集、目录和多档位按需选择。加号收纳种子与「导入清单 → Metalink」。|
|任务|「下载任务」筛选、排序、多选、暂停和重试，也可查看上传。「已下载」核对实际成品。「文件」统一浏览本机与网盘，支持搜索、预览、分享和导出。清理记录与删除文件分开。|
|平台|管理网盘与视频账号，切换账号、检查会话、进入个人盘。浏览、上传、转存、容量、分享权限及云端离线能力按服务和账号区分。|
|插件|导入规则、管理订阅与版本，查看权限、测试和导出来源。内置 npm 版本归档、PyPI 发行文件、GitHub 公开单文件 API 三条规则。另有 16 个本地文本提取工具。|
|设置|下载与保存、解析偏好、网络与 BT、八套主题与自选色、平台布局、账号与备份、诊断、帮助和许可。|

原生路径还包括 GitHub 仓库与 Release、磁链与种子选文件、浏览器下载接管、HLS、双轨合并、部分容器转封装、字幕和照片保存。具体资源类型、账号条件及证据见[逐项矩阵](docs/CAPABILITY_MATRIX.md)。**已有入口不代表对应平台的全部资源都已通过真站测试。**

### 从分享到文件

- 粘贴完整分享，保留访问码和原始查询参数。115 和小红书在需要时引导登录，成功后重试原请求。多图按需选择。WebDAV 先在「平台」配置主账号，再粘贴服务目录内的完整文件或目录地址。
- 视频默认使用推荐画质，可在「设置 → 解析与默认偏好」调整。双轨任务请保持前台至合并完成。在「任务 → 已下载」打开成品，或从「文件」管理本机和网盘内容。
- 规则示例、兼容范围和安装步骤见[来源使用指南](Examples/README.md)、[来源规范](docs/SOURCE_SPEC.md)与[迁移记录](docs/SOURCE_MIGRATION.md)。

## 架构与目录

项目沿用 [Cloudn 的原生工程](docs/upstream/IMPORT.md)，保留原目录、目标名和共享 scheme。SwiftUI 负责界面，SwiftPM 的 CloudnKit 负责解析、传输和恢复。账号、WebKit 会话、系统后台 URLSession、AVFoundation 和存储授权由应用层协调。任务归档使用 Codable、CryptoKit 与 Keychain。详见[架构决策](docs/ARCHITECTURE.md)。

|路径|职责|
|---|---|
|[Cloudn.xcodeproj](Cloudn.xcodeproj) · [Config](Config)|工程、构建设置、Info.plist、应用与扩展权限|
|[Cloudn](Cloudn)|App、Services、Views、图标与字体|
|[CloudnKit](CloudnKit)|核心库、规则资源、单元测试与回环服务|
|[CloudnShare](CloudnShare) · [CloudnWidget](CloudnWidget)|系统分享收件箱、实时活动|
|[LanFetchUITests](LanFetchUITests) · [scripts](scripts) · [工作流](.github/workflows/ios.yml)|交互验证、核心测试、模拟器检查及设备包构建|
|[Examples](Examples) · [docs](docs)|规则样例、测试证据、上游记录和交接文档|

## 安装、构建与运行

**已有设备包**　构建 11 支持 iOS / iPadOS 17+ 的 arm64 设备，未签名，不能直接点击安装。先备份重要文件和可导出的账号数据，沿用已有签名身份、实际应用标识、应用组及钥匙串访问组，签名主应用、分享与实时活动扩展后覆盖安装。更换身份或删除旧应用可能使原任务、文件或凭据不可用。没有正式发布的安装渠道。

**源码运行**　已验证的 Apple 工具链为 Xcode 26.3。以下命令供获准恢复后在新目录检出，已有工作树请直接核对分支和本地修改。

```sh
git clone --branch feat/lanfetch-ui-rebuild https://github.com/Darkspace-As/lanfetch.git
cd lanfetch
open Cloudn.xcodeproj
```

选择 `Cloudn` scheme 和 iPhone 或 iPad 模拟器，执行 Run，首次启动确认使用须知。真机开发需配置自己的 Team、三个 App ID 和相应能力。只有使用特定服务时才配置其 OAuth 客户端与回调。参见[身份与授权](docs/ARCHITECTURE.md)和[隐私说明](PRIVACY.md)。

**本地验证**　恢复后可用 Python 3 启动 `python3 CloudnKit/Tests/Server/test_server.py 8765`，在同机模拟器首页粘贴 `http://127.0.0.1:8765/file/5242919`，核对 5,242,919 字节的成品和重启记录。停止该服务后再运行 `bash scripts/test-core.sh`。完整模拟器检查使用 `bash scripts/simulator.sh`，仅用于干净的测试模拟器。设备打包脚本 `bash scripts/package-ipa.sh` 生成未签名包。冻结期间不启动这些流程。

## 当前边界与恢复

- 真实 115 与小红书链接均到达登录环节。真实账号登录后的成品、原 B 站视频在 iPhone 上的合轨播放、锁屏和系统回收仍待确认。模拟器后台写回与真机锁屏分开验收。
- 需要敏感请求头、规则域名限制或仅 Wi-Fi 的任务保留前台策略。合轨、BT、上传、录制受生命周期约束。双轨合并不覆盖通用 MPD，转封装不提供任意编码转换。
- `.wdplugin` 支持明确子集，外部网页与脚本执行尚未开放。受限平台保持停用。请仅使用自有或获授权的资源。

**恢复入口**　收到明确恢复指令后，从 [feat/lanfetch-ui-rebuild](https://github.com/Darkspace-As/lanfetch/tree/feat/lanfetch-ui-rebuild) 最新提交接续。先读[开发状态](docs/DEVELOPMENT_STATUS.md)、[路线图](docs/ROADMAP.md)、[开发约定](AGENTS.md)与[交接记录](HANDOFF.md)。首项任务是核对构建 11 真机脱敏结果。保留主分支和原基础分支，勿重新导入工程。

## 许可与来源

保留 [GNU AGPL v3 许可文本](LICENSE)、[第三方声明](THIRD_PARTY_NOTICES.md)和[上游原文](docs/upstream/Cloudn-notices.md)。Cloudn README 的非商业表述与许可关系仍待权利人澄清。分发前须核对修改记录、对应源码、资源、服务授权与分发条款。
