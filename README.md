# 澜取 LanFetch

LanFetch — 原生多来源下载、网盘管理与插件扩展工具

当前开发 **iPhone 与 iPad，iOS / iPadOS 17+**。本项目沿用 Cloudn 的 SwiftUI 主应用、CloudnKit、分享扩展和实时活动。开发版 0.5.1 (11)，尚未签名发行。开发分支 [feat/lanfetch-ui-rebuild](https://github.com/Darkspace-As/lanfetch/tree/feat/lanfetch-ui-rebuild) 保留原工程与 scheme 名称 Cloudn。

从 [998a24a](https://github.com/Darkspace-As/lanfetch/commit/998a24abc75d0fa3328354a865654563f0d927fe) 继续，沿用账号、主题、任务存档和插件位置。[本轮构建](https://github.com/Darkspace-As/lanfetch/actions/runs/51835297240) 对应 [1fa09fd](https://github.com/Darkspace-As/lanfetch/commit/1fa09fd8b133a0f198e22a3c66875274896e1cdf)。设备包需自行签名。真实 115、小红书的登录后下载及锁屏传输尚需设备验证。详见[更新日志](CHANGELOG.md)、[测试报告](docs/TEST_REPORT.md)和[交接](HANDOFF.md)。

## 从粘贴开始

- 首页点「粘贴链接」读取本次内容。单个作品默认用推荐画质。要选择字幕或每次比较画质，进入「设置 → 解析偏好」将视频画质改为「每次选择」。旧版明确保存的偏好优先。合集、多图和需要确认的结果仍进入选择页。
- 115 可以粘贴整段分享文字。遇到访问码提示可就地补填。服务端要求登录时，登录后回到原分享并重新核对目录、文件 ID、名称和大小。个人盘也可从「任务 → 文件 → 网盘」打开。
- WebDAV 先在「平台」配置地址与账号，再贴服务目录内的完整 HTTP(S) 文件或文件夹地址。还可单独粘贴 `dav://` 或 `davs://` 地址。目录进入浏览，文件核对目录后下载。仅按当前主账号匹配，查询字符串不作为 WebDAV 路径。
- 小红书请粘贴完整分享，保留查询参数。收到明确登录要求时在澜取内登录，成功后自动重试一次。需要验证或无访问权限时，请按平台提示处理。多图笔记进入选择页。
- B 站分离音视频由 AVFoundation 合并。合轨前确认两个输入有效，合轨后核对音视频轨道。导出失败可重试。该功能不解析任意 MPD。
- 支持强 ETag 的普通 HTTP 任务可分段续传。应用重开时核对系统后台会话，保留已写入的有效分片。携带受限凭据、插件白名单和仅 Wi-Fi 的任务仍由前台引擎执行。

## 在 iPhone 上验证下载

在「设置 → 存储、缓存与诊断 → 下载验证」开始记录，分别粘贴原分享。需要登录时在应用内完成登录。原账号可用时直接解析。多图笔记需要选择文件。B 站分轨视频请保持前台至合并结束，再预览检查声音与画面同步。

锁屏测试另用允许下载、支持 Range 且有强 ETag 的 HTTPS 大文件。先暂停并继续，再在下载过程中锁屏，等一两分钟后解锁。请勿划掉应用。返回验证页关闭记录，点「分享脱敏结果」即可查看或发送。普通诊断日志包含更多信息，请勿公开。记录和系统限制见[测试报告](docs/TEST_REPORT.md)。

## 试用一个内置源

1. 「插件 → 规则下载源」可查看 npm 版本归档、PyPI 发行文件和 GitHub 公开单文件 API。三者随包提供，无需再次安装。用法与复装见[指南](Examples/README.md)。
2. 首页点「粘贴链接」输入 `https://registry.npmjs.org/is-number/7.0.0`。安装且启用该规则时，单个目标自动加入任务。保持前台，完成后在「任务 → 已下载」打开或导出 `is-number-7.0.0.tgz`。
3. 该公开样本为 3730 字节，SHA-256 见[测试报告](docs/TEST_REPORT.md)。两个发行文件的选择可用 PyPI 规则复测。规则接收接口地址，不能直接输入软件商店或项目介绍网页。公开直链、原生 GitHub 和已配置的网盘不需要安装这些规则。

## 在模拟器运行

在有 Xcode 26 和 iOS 模拟器的 Mac 上执行以下命令。真机须先配置自己的开发团队、应用组和标识。构建无需接入网盘或第三方账号。

```sh
git clone --branch feat/lanfetch-ui-rebuild https://github.com/Darkspace-As/lanfetch.git
cd lanfetch
open Cloudn.xcodeproj
```

选择 Cloudn scheme 和 iPhone 或 iPad。首次启动确认使用须知。在仓库根运行 `python3 CloudnKit/Tests/Server/test_server.py 8765`，将 `http://127.0.0.1:8765/file/5242919` 粘贴到模拟器首页，点粘贴后查看「任务 → 下载任务」和「任务 → 文件」中的实际结果。回环地址只用于同机模拟器。请只使用自有或获授权的样例。

## 使用入口

[42 张模拟器原图](docs/ui-v4/README.md) · [界面验收](docs/UI_REVIEW.md) · [制作自己的源](docs/SOURCE_SPEC.md) · [迁移与复验](docs/SOURCE_MIGRATION.md) · [能力与限制](docs/CAPABILITY_MATRIX.md)

|入口|常用操作|
|---|---|
|首页|系统粘贴、手动输入、收藏与历史。加号收纳种子、批量链接及「导入清单 → [Metalink](docs/examples/LanFetch.meta4)」。在「全部来源」搜索、调整原生来源顺序或按来源试用。|
|任务|「下载任务」筛选、排序、多选、批次管理和上传。「已下载」检查成品、预览、导出、仅删除记录或连同文件删除。「文件」切换本机和网盘，浏览文件夹、搜索、排序与管理文件。|
|平台|管理网盘与视频账号。点已登录的个人盘进入「任务 → 文件 → 网盘」。按具体平台能力和授权操作。|
|插件|文件和 HTTPS 导入、订阅、安装来源和版本。16 个内置文本提取工具与在线来源分开管理。高级菜单可创建、测试并导出规则。|
|设置|下载与保存、自动解析、网络与后台、平台显示、主题与自选颜色、账号授权、备份与恢复、更新订阅、缓存、诊断、帮助及许可。|

iOS 26 使用系统 TabView 和滚动边缘效果，旧系统使用兼容控件。iPadOS 18 起支持自适应侧栏。Command + 1 至 5 切换栏目。`lanfetch://files` 保留，定位到「任务 → 文件」。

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
