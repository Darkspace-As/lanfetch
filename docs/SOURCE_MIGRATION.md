# 下载源迁移与复验 · 0.4.0 (7)

## 本次迁移

[7285e31](https://github.com/Darkspace-As/lanfetch/commit/7285e31aa5d9e8b91023c04c962e8f826d447b54) 将下方三个已验证的公开文件源与清单一并编入 [SwiftPM 资源](../CloudnKit/Sources/CloudnKit/Plugins/Sources)。保留原始字节和来源。第四项 lanfetch-public 是校验示例，不预装。16 个提取工具独立计数。没有移植新的第三方执行引擎。五个常用平台仍为 Cloudn 原生实现，详细验收和阻塞见[测试报告](TEST_REPORT.md)。

## 首批公开源

[规则包提交 1b62648](https://github.com/Darkspace-As/lanfetch/commit/1b62648ad9e02ae987cee2ce2d6551abe62de98b) · [固定清单提交 4543a7a](https://github.com/Darkspace-As/lanfetch/commit/4543a7a346883dadb4e204c6411e8950104c9da0) · [执行与验证 fb82136](https://github.com/Darkspace-As/lanfetch/commit/fb82136f68fc9ee9ed0b8cc797f2abbf0f3c44bf)

三个包均由 LanFetch 根据公开接口独立编写，AGPL-3.0-or-later，格式 2，来源版本 1。仓库分别保存 JSON 和单文件 ZIP。接口服务没有被打包。下列软件包只是公开许可的下载测试材料，未执行、未嵌入应用或再分发。

|来源与接口|原始字段到澜取字段|实测入口和前提|结果与限制|
|---|---|---|---|
|[PyPI Release JSON](https://docs.pypi.org/api/json/) · [规则](../Examples/pypi-release.json)|`urls` → items，`url` → path，`size` → size，`digests.sha256` → sha256。仅允许 files.pythonhosted.org 成品。|[six 1.17.0](https://pypi.org/project/six/1.17.0/) 的公开发行元数据，无账号。|Swift 实际取回 wheel 和源码 gzip。成功重取并校验两个文件。未支持 HTML 项目主页、任意安装依赖或执行包。|
|[npm Registry](https://docs.npmjs.com/cli/v11/using-npm/registry) · [规则](../Examples/npm-tarball.json)|`dist.tarball` → path。接口和成品均限制在 registry.npmjs.org。|[is-number 7.0.0](https://registry.npmjs.org/is-number/7.0.0) 公开版本，无账号。|Swift 实际取回 tgz，已重取并对照固定样本摘要。规则不解释 npm integrity，未支持私有 registry 和认证。|
|[GitHub Contents REST](https://docs.github.com/en/rest/repos/contents) · [规则](../Examples/repo-contents.json)|`download_url` → path，`size` → size。仅 api.github.com 到 raw.githubusercontent.com。|本项目 [LanFetch.meta4](examples/LanFetch.meta4)，开发分支，公开单文件，无令牌。|Swift 实际落盘，内容与原始文件逐字节对应。带 ref 的输入不自动重取。目录列表、私有仓库和 Release 仍使用原生 GitHub。|

接口返回结构可能变化。只登记实际通过的资源与条件。验证日期、失败响应、文件大小和 SHA-256 见[测试报告](TEST_REPORT.md)。从仓库取包时优先用上述固定提交核对内容。完成文件名可能因避重而带编号。

## 继承与转换

|固定基线|本机路径|迁移方式和边界|
|---|---|---|
|[Cloudn 289586c](https://github.com/mengangs/Cloudn/tree/289586c48ada3ddd8656c95d589c84ee331da3fb)|[原生目录](../Cloudn/Views/Resolve/SourceDirectory.swift)、[首页](../Cloudn/Views/Resolve/ResolveView.swift)、[平台](../Cloudn/Views/Accounts/AccountsView.swift)|复用平台枚举、CredentialStore、ShareResolvers 与视频服务。保留已禁用路径。三项不可用视频入口不参与首页网格，具体平台和类目见[能力矩阵](CAPABILITY_MATRIX.md)。账号管理可保留仅登录的平台。|
|同一 Cloudn 基线 · [GitHub](../CloudnKit/Sources/CloudnKit/GitHub/GitHub.swift)|raw 和公开 Release 附件直接下载，仓库、引用和目录经专用浏览器。|验证项目自有 raw 和 jq 1.7.1 的公开 sha256sum.txt。私有仓库需有权访问的账号及官方地址，未用真实令牌测试。|
|同一 Cloudn 基线 · 115 与 [WebDAV](../CloudnKit/Sources/CloudnKit/Share/WebDAV.swift)|115 分享文本或带访问码的链接可从首页打开。WebDAV 先在平台配置服务，再粘贴地址或从任务 → 文件 → 网盘浏览。|WebDAV 的本机 PROPFIND、取链、带认证头传输、跨端口隔离和内容核对已验证。独立 WsgiDAV 上传及下载比对通过。115 分享样例已在线列目录，取址要求在澜取内登录。|
|同一 Cloudn 基线 · 作品、图集与目录|沿用原生合集、主页翻页、批量与结果页。|分离音视频按原有轨道合并。默认推荐画质允许单作品附带可选字幕时自动加入。需选字幕时设置为每次选择。合集与图集仍需确认。抖音、哔哩哔哩在线样例各一条，小红书需登录。|
|[Woodearth 225d661](https://github.com/TinyXit/woodearth-downloader/tree/225d661e0dc5127d991a1378f53377f1457e795e)|[RulePlugin](../CloudnKit/Sources/CloudnKit/Plugins/RulePlugin.swift) 兼容子集与 [RuleArchive](../CloudnKit/Sources/CloudnKit/Plugins/RuleArchive.swift)|保留单 plugin.json、id/name/version、固定 match、permissions、单 GET 与 JSON 字段路径。新增可选根标记和有界下标。旧 config 单画质枚举和 login 一次码仍按 v1 执行。v2 单独声明 target、prefix、items、size 和 sha256。未知扩展拒绝，不把脚本、网页、图标文件、多步骤或任意旧包当成可执行源。未引入外部插件代码。|

## 如何复测

本机执行 `bash scripts/test-core.sh`。仅在用户决定联网时，在 CloudnKit 目录分别运行以下命令。GitHub 测试用公开分支和固定期望内容，分支内容更新时先核实测试材料。不要将真实凭据放入夹具。

```sh
LANFETCH_REGISTRY_TEST=1 swift test --filter SourceRouteTests.testRegistryToFinalFiles
LANFETCH_GITHUB_TEST=1 swift test --filter SourceRouteTests.testGitHubContentsRawAndRelease
LANFETCH_TEST_OFFICIAL=1 swift test --filter RuleCatalogTests.testFirstPartyOnline
```

[SourceRouteTests](../CloudnKit/Tests/CloudnKitTests/SourceRouteTests.swift) 检查启停、重开、全部候选的目标范围、固定清单与 ZIP 一致性、重取和实际文件摘要。测试完整目录和错误响应时另用[回环服务器](../CloudnKit/Tests/Server/test_server.py)。测试服务不参与产品运行。
