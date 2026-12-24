# 规则包验证与集成

下表的本地授权测试样例由 LanFetch 项目创建，使用 AGPL-3.0-or-later。包中只有 plugin.json。`files.example.org` 是保留的示例域名，只有 XCTest 里的 URLProtocol 会返回测试数据。在应用中导入样例可以检查安装、权限、配置和回滚，实际网络解析需改用自有 HTTPS 服务。勿输入个人密码或真实网站令牌。

|文件|用途|SHA-256|
|---|---|---|
|[sample.wdplugin](sample.wdplugin)|v1，Store|`bfd21b370a8b88035bb0ddd78203dbb45fc1ce96ff9725660c9197cc3fc6c4d6`|
|[sample-deflate.wdplugin](sample-deflate.wdplugin)|v1，Deflate，Apple Compression|`6c4e13115fb7f631014118f632fe6a38182388b701c312d1005b55f79d096d47`|
|[sample-v2.wdplugin](sample-v2.wdplugin)|v2，Store，升级或回滚|`3aca11168afac840559e73959af535785b813f5777abd283b1caa7e6de6ae923`|

## 从固定源运行公开规则

1. 首页 → 用插件解析 → 插件源与订阅 → 澜取固定源。点“刷新清单”，核对 [官方清单](../docs/examples/official.json)。固定源只有项目自制的“澜取公开文件示例”。
2. 选择“获取并审阅”。核验 [lanfetch-public.wdplugin](../docs/examples/lanfetch-public.wdplugin) 的 SHA-256 为 `3b5d13120e9b386070dcf00fbb8c5ea5440afccb7466d8617579b319de8ac769`。权限为访问 raw.githubusercontent.com 与下载，无登录。这个公共主机承载许多项目，请同时核对输入和结果路径。
3. 允许安装，进入“输入链接并解析”。只粘贴下面这个地址。这个样例无需授权码。

```text
https://raw.githubusercontent.com/Darkspace-As/lanfetch/34006e73de2b21ef6f126f7a9990a63b7841cfbc/docs/examples/resolve.json
```

4. 核对结果指向 Darkspace-As/lanfetch 的 LanFetch.meta4 后加入前台下载。在文件页查看。清单为 878 字节，SHA-256 为 `34377f990726ee286a738f422a198bed699fc1aa7d2a9dc5ecab16fbb5e94113`，可按下节再次导入。原生 Swift 联网检查在 CloudnKit 目录以 `LANFETCH_TEST_OFFICIAL=1 swift test --filter RuleCatalogTests.testFirstPartyOnline` 运行。
5. 自定义订阅只接受无查询参数、无内嵌凭据的 HTTPS 地址。可按上方清单结构制作自己的来源。清单和包必须同站，下载后核对 ID、名称、版本和摘要。作者与许可文本取自来源，不保证身份。刷新失败保留上次完整缓存，移除订阅不会删除已安装的包。不同来源不能接管相同标识，已有规则需先由用户移除。

## 用 Metalink 获取测试包

保存 [LanFetch.meta4](../docs/examples/LanFetch.meta4) 原文件到系统“文件”App，在澜取首页选“导入 Metalink 清单”。可只勾选 v1，也可同时选择 v2。展开查看来源和校验值，下载后在文件页检查 946 字节的原包，再通过系统文件选择器导入。若文件重名并自动编号，请按当前文件名和上表散列核对版本。清单只下载文件，不会自动安装或授予插件权限。

清单固定指向本项目的提交，不跟随分支更新。v1 两个地址在同一 GitHub 域名，不能用于证明独立 CDN 的切换能力。v2 只列一个地址。2026-12-24 在工作站上对三个地址逐个执行无凭据、禁重定向的 GET 和 Range 0-0。均返回 200 全文和 206 单字节，大小及 SHA-256 与本仓库文件一致。此项验证了清单来源，iOS 文件选择与导入还需单独操作。

## 验证已实现的部分

- 在 [CloudnKit](../CloudnKit) 目录执行 `swift test --filter RulePluginTests`。[测试](../CloudnKit/Tests/CloudnKitTests/RulePluginTests.swift) 使用独立协议桩，未连外网。下载经过 DownloadEngine、StreamingSession 和文件发布检查。
- iPhone 或 iPad 上打开首页 → 用插件解析 → 从文件导入。先导入 sample，审阅本地文件名、版本、散列、权限和登录位置，再启用。选择 hd，关闭并重开，核对配置仍在。禁用后不可新开解析。
- 再导入 sample-v2。核对再次询问权限、禁用状态和配置保留，尝试重新导入较旧版本应被拒绝。使用回滚按钮并确认。导出当前版本，文件 SHA-256 应与 sample 一致。移除后重启确认不再出现。sample-deflate 与 sample 版本相同，单独验证时请先移除本地旧条目。
- 第三方兼容性尚待逐包审查。[Woodearth 的包定义](https://github.com/TinyXit/woodearth-downloader/blob/225d661e0dc5127d991a1378f53377f1457e795e/app/src/main/java/com/woodearth/downloader/core/plugin/PluginPack.kt) 还允许可选图标与说明。此版会拒绝这些额外条目，以及脚本、导航或多步骤定义。权限采用澜取接受的精确集合。未声明的账号、存储、全站网络等能力不可用。

## v1 清单

```json
{
  "id": "lanfetch-sample",
  "name": "澜取授权样例",
  "version": 1,
  "type": "rule",
  "match": "^https://files\\.example\\.org/",
  "permissions": [
    "request:files.example.org",
    "login",
    "download"
  ],
  "config": [
    {
      "key": "quality",
      "type": "select",
      "options": [
        "sd",
        "hd"
      ]
    }
  ],
  "login": {
    "type": "form",
    "url": "https://files.example.org/login",
    "method": "POST",
    "fields": [
      {
        "key": "code",
        "label": "授权码",
        "secret": true
      }
    ],
    "body": "code={code}",
    "done": {
      "contains": "accepted"
    }
  },
  "steps": [
    {
      "url": "$url?quality={quality}",
      "method": "GET",
      "extract": {
        "from": "json",
        "path": "data.url"
      }
    }
  ]
}
```

[RulePlugin](../CloudnKit/Sources/CloudnKit/Plugins/RulePlugin.swift) 识别一个明确的、无端口号的 HTTPS 主机。`match` 只接受规定的固定前缀。`request:主机` 和 `download` 必须声明，有 login 字段时必须额外声明 `login`。配置限 1 到 16 个非重复画质值，单个值限 1 到 32 个 ASCII 字母、数字、下划线或连字符。若完全取消配置，移除 config 并把步骤 URL 设为 `$url`。

## 用自有服务联调

1. 修改权限、match、登录地址中的主机和结果 JSON 路径，保留单站约束。为新包指定独立的 id。上传或分发前核实服务与资源授权。只接受插件使用者有权调用的站点。
2. 样例的 `POST /login` 接收 `application/x-www-form-urlencoded` 的 `code`。服务应验证短期一次性码，仅在成功时返回 200、包含 accepted 的正文和该主机适用的安全会话 Cookie。匿名解析则同时删除 login 段与 login 权限。
3. 输入同站 `/share` 的 HTTPS 链接，选 hd。解析器在本次会话中请求 `/share?quality=hd`，仅传本次登录返回且域、路径、有效期均匹配的 Cookie。响应限 1 MiB，JSON 形状为 `{"data":{"url":"https://files.example.org/sample.bin"}}`，返回域名也要换成自己的主机。
4. 用户查看实际地址并确认后，加入原前台队列。文件必须可以匿名下载，支持普通 200 或规范的 206。所有请求拒绝重定向。核对服务器记录中没有额外请求或下载登录头，核对保存内容。对错误码、换域、登录失败、越权地址和中断分别验收。
5. 打包使用根条目，展开内容限 256 KiB，不加注释、加密、其他字段或文件。用如下命令由自有清单生成本地包。

```sh
python3 -c 'import zipfile; z=zipfile.ZipFile("local.wdplugin","w"); z.write("plugin.json","plugin.json"); z.close()'
```

本地校验值用于对照文件内容。包的发布者、服务可信度和授权需另行核实。导出只含当前原包，不含授权码和会话。
