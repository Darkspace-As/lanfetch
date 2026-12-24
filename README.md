# 澜取 LanFetch

LanFetch — 原生多来源下载、网盘管理与插件扩展工具

当前开发 **iPhone 与 iPad，iOS / iPadOS 17+**。本项目沿用 Cloudn 的 SwiftUI 主应用、CloudnKit、分享扩展和实时活动。开发版 0.1.1 (2)，尚未签名发行。开发分支 [codex/ios-cloudn-foundation](https://github.com/Darkspace-As/lanfetch/tree/codex/ios-cloudn-foundation) 保留原工程与 scheme 名称 Cloudn。

[已验证的代码 e7cb24f](https://github.com/Darkspace-As/lanfetch/actions/runs/51586569978) 通过 Swift 核心测试和 Xcode 26.3 构建。在 iPhone 与 iPad 模拟器完成回环下载、文件核对和重启后任务读取。真机与后台未验收，具体设备、用例及未覆盖部分见 [测试报告](docs/TEST_REPORT.md)。

## 在模拟器运行

在有 Xcode 26 和 iOS 模拟器的 Mac 上执行以下命令。真机须先配置自己的开发团队、应用组和标识。构建无需接入网盘或第三方账号。

```sh
git clone --branch codex/ios-cloudn-foundation https://github.com/Darkspace-As/lanfetch.git
cd lanfetch
open Cloudn.xcodeproj
```

选择 Cloudn scheme 和 iPhone 或 iPad。首次启动确认使用须知。在仓库根运行 `python3 CloudnKit/Tests/Server/test_server.py 8765`，将 `http://127.0.0.1:8765/file/5242919` 粘贴到模拟器首页，选择直链下载。在任务页检查进度，进入文件页核对结果。回环地址只用于同机模拟器。请只使用自有或获授权的样例。

## 使用入口

[查看 iPhone 和 iPad 的六组实际界面](docs/ui/README.md) · [内置插件与外部规则指南](Examples/README.md)

- 首页支持链接、分享文字、批量、短链、GitHub、种子与浏览器。结果页按实际资源提供格式和档位。Metalink 可选文件和查看镜像，校验通过后保存。可用[自制测试清单](docs/examples/LanFetch.meta4)下载两个示例规则包。
- 任务页提供分组和批量操作。「我的 → 设置 → 下载与保存」中的分片与连接控制新任务策略，长按普通文件任务打开“任务选项”，调整文件名、子目录、同名策略、连接、分片和优先级。新普通文件可选仅 Wi-Fi，受限请求留在前台。
- 网盘页顶部在「个人网盘」和「视频平台」之间切换。右上角调整当前分组的排序与显示。登录方式、管理、转存和离线操作按服务区分。
- 插件页可以按类别筛选或搜索 [16 个内置解析插件](CloudnKit/Sources/CloudnKit/Plugins/Builtins)。选「GitHub 原文件 → 填入 → 填入示例 → 本地解析」，核对地址并勾选后加入下载。「已安装与插件源」保留 [.wdplugin 导入、订阅、配置和回滚](Examples/README.md)，限单步 JSON 规则。
- 文件页可搜索、预览、分享、拖出或导出应用 Documents 中的文件。
- 我的 → 主题提供八套配色、深浅模式与自选颜色。设置分为任务与资源、个性化和应用。登录说明和凭据安全说明见「相关问题」。账号的加密导出与恢复仍在「我的」。
- 紧凑宽度下使用六项悬浮栏，iPad 宽屏在 iPadOS 18 及以上使用系统自适应侧边栏。Command + 1 至 6 切换区域，文件页 Command + R 刷新。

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
