# 澜取 LanFetch

LanFetch — 原生多来源下载、网盘管理与插件扩展工具

当前开发 **iPhone 与 iPad，iOS / iPadOS 17+**。本项目沿用 Cloudn 的 SwiftUI 主应用、CloudnKit、分享扩展和实时活动。开发版 0.2.0 (4)，尚未签名发行。开发分支 [feat/lanfetch-ui-rebuild](https://github.com/Darkspace-As/lanfetch/tree/feat/lanfetch-ui-rebuild) 保留原工程与 scheme 名称 Cloudn。

本轮从原开发分支 `codex/ios-cloudn-foundation` 的 [f27d0e4](https://github.com/Darkspace-As/lanfetch/commit/f27d0e46996393d24adec77675519d97b69822fc) 接续。已有账号、主题、任务存档和插件仍使用原来的存储位置。范围、回归证据和安装前提见 [更新日志](CHANGELOG.md)、[测试报告](docs/TEST_REPORT.md) 和 [交接](HANDOFF.md)。

[0.2.0 (4) 构建记录](https://github.com/Darkspace-As/lanfetch/actions/runs/51647376371) 包含真实 Release 设备构建、663 个核心用例、双设备模拟器下载与重启和 4 组 iPhone 界面交互。设备包未签名，需沿用自己的侧载签名。未发布正式版本。

## 在模拟器运行

在有 Xcode 26 和 iOS 模拟器的 Mac 上执行以下命令。真机须先配置自己的开发团队、应用组和标识。构建无需接入网盘或第三方账号。

```sh
git clone --branch feat/lanfetch-ui-rebuild https://github.com/Darkspace-As/lanfetch.git
cd lanfetch
open Cloudn.xcodeproj
```

选择 Cloudn scheme 和 iPhone 或 iPad。首次启动确认使用须知。在仓库根运行 `python3 CloudnKit/Tests/Server/test_server.py 8765`，将 `http://127.0.0.1:8765/file/5242919` 粘贴到模拟器首页，选择直链下载。在任务页检查进度，进入文件页核对结果。回环地址只用于同机模拟器。请只使用自有或获授权的样例。

## 使用入口

[查看 16 张模拟器截图](docs/ui-v2/README.md) · [内置插件与外部规则指南](Examples/README.md) · [能力与限制](docs/CAPABILITY_MATRIX.md)

|入口|常用操作|
|---|---|
|首页|用系统粘贴或手动输入链接、口令和分享文字。加号可打开种子文件、收藏、批量视频导入或 [Metalink 测试清单](docs/examples/LanFetch.meta4)。保留 GitHub、浏览器和磁力入口。|
|任务|在「下载任务」按运行状态筛选，展开上传和实时统计。右上角按时间、名称、大小、速度或状态排序并切换紧凑布局。「已下载」按完成记录预览、保存或仅删除记录。长按普通任务配置命名、目录、同名策略、连接、分片和优先级。|
|平台|在网盘与视频平台之间切换。点平台登录或管理账号，右上角调整显示顺序。点已连接平台的文件夹跳到「文件」。操作取决于各服务的能力与授权。|
|插件|从文件或 HTTPS 链接导入单步 JSON 规则。进入「内置插件」搜索 [16 个规则](CloudnKit/Sources/CloudnKit/Plugins/Builtins)，如「GitHub 原文件 → 填入 → 填入示例 → 本地解析」。在「插件源与订阅」选择版本，在已安装插件详情配置、更新、回滚或卸载。|
|文件|切换本机与网盘。搜索和排序当前文件夹，浏览、预览、分享、拖出或导出本机成品。云端目录按对应账号的可用权限操作。|
|设置|直接打开下载与保存、解析偏好、网络与 BT、主题、平台布局、账号与备份、存储与诊断、更新与关于、开源许可、隐私和相关问题。可选八套主题并自选主色。|

iOS 26 使用系统 TabView 和滚动边缘效果。旧系统沿用原生导航和兼容材质。iPhone 和紧凑窗口的「更多」包含文件、设置。两个入口共用原生返回栈。iPadOS 18 起使用自适应侧边栏。Command + 1 至 6 切换栏目，文件页 Command + R 刷新。

## 开发与验证

```sh
bash scripts/test-core.sh
bash scripts/simulator.sh
```

核心脚本使用本地回环服务器，模拟器脚本需 macOS、Xcode 26、可用的 iPhone 和 iPad 模拟器。请先停止手动启动的 8765 测试服务。测试脚本会向所选模拟器安装调试构建并写入测试文件，请使用干净测试环境。[CI](.github/workflows/ios.yml) 只读检出开发分支，按提交尾注选择是否生成加密交付的未签名设备包，不会自动发布。版本检查指向本仓库 Releases。

|资料|内容|
|---|---|
|[测试报告](docs/TEST_REPORT.md) · [交接](HANDOFF.md)|已推送阶段、CI 证据、已知缺口、设备验收|
|[能力矩阵](docs/CAPABILITY_MATRIX.md)|逐平台和操作的源码、入口、条件与测试|
|[架构与配置](docs/ARCHITECTURE.md)|身份、OAuth、后台、迁移与扩展权限|
|[上游快照](docs/upstream/IMPORT.md) · [选型记录](docs/OPEN_SOURCE.md)|固定版本、过滤记录与扩展清单|
|[开发约定](AGENTS.md) · [数据说明](PRIVACY.md)|协作范围和敏感数据处理|

保留 [AGPL v3](LICENSE)、[第三方声明](THIRD_PARTY_NOTICES.md) 与 [上游原文](docs/upstream/Cloudn-notices.md)。Cloudn README 的非商业表述尚需权利人澄清。分发前需完成资源和服务授权核查。
