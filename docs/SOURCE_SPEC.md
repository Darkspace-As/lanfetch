# 澜取下载源规范 · 引擎 2

## 从哪里开始

[三个公开文件源](../Examples/README.md)在安装包内，启动时由固定摘要校验清单，再逐个校验原包、版本、域名与许可。应用复用同一份 RuleLibrary 和订阅身份。首次迁移只补缺少的 ID。已有同名条目、开关、回滚副本与更新渠道保持原状。写入一次性标记后，卸载的规则不会在重启时重新出现。库已满或验证失败时保留原数据并提示。

「插件 → 源与订阅 → 检查全部订阅更新」依次检查各个来源。按来源、ID 和已安装版本比较，只统计每个 ID 的最高可用新版本。新请求取代旧请求，移除订阅使在途刷新失效。失败保留该源旧缓存，其他订阅可继续。点具体来源选择版本，审阅权限后才切换。固定源仅接受当前应用锁定的清单快照。用户源可独立发布更高版本。受限规则任务请保持前台。

要自己制作一个源，打开「插件 → 高级 → 创建源」。保留模板的 npm 请求主机、下载主机和 `dist.tarball` 字段，填写标识、名称、作者与许可。点「测试提取」在本地解析样例。点「验证并导出」会再跑一次相同的校验。文件导入后，在首页输入 `https://registry.npmjs.org/is-number/7.0.0` 可验证在线流程。授权范围包括整个声明的接口路径，导入他人制作的源前请核对实际用途。

## 三种入口

|执行者|输入与冲突|结果与更新|
|---|---|---|
|[原生目录](../Cloudn/Views/Resolve/SourceDirectory.swift)|[DetectedInput](../CloudnKit/Sources/CloudnKit/Video/VideoLinkParser.swift) 区分磁力、作品、分享、GitHub 和直链。专用登录、头部、翻页、合并继续走原适配器。WebDAV 的个人文件还可以由首页匹配账号根目录。|随应用编译，不能靠订阅替换原生代码。停用指首页识别与展示，保留账号和在途任务。|
|[外部规则](../CloudnKit/Sources/CloudnKit/Plugins/RulePlugin.swift)|仅将提取出的 HTTPS URL 交给已启用规则。直链有唯一匹配时使用该规则。多个匹配或 GitHub 文件冲突时按 ID 稳定排列并询问。分享、磁力、专用视频和仓库浏览保留优先级。|单结果直接入队，数组统一选择。规则包可以手动更新。用户同意安装前审查实际请求和下载主机。|
|内置工具与浏览器|Markdown、JSON、RSS 等 16 项仅提取用户输入的文本。网页链接可走原生浏览器与发现界面。|工具随应用更新。没有下载外部代码执行的能力，浏览器登录状态不开放给规则。|

分享扩展收件箱确认、粘贴、收藏与手动提交进入同一 [ResolveView](../Cloudn/Views/Resolve/ResolveView.swift)。多条链接走 [BatchJob](../Cloudn/Services/BatchJob.swift)，单条含多个目标、需要授权或有来源冲突时明确提示单独打开。原生视频默认只跳过没有附加选择的单结果，可选择优先推荐画质或每次选择。分享根目录只有一个普通文件时可自动下载，允许在解析偏好关闭。嵌套目录、口令或平台确认仍有各自的确认步骤。

## 包格式

文件和直链可以提供单个 UTF-8 .json 文件（可有 BOM）。直链的预期 SHA-256 针对原始输入，转换出的安装包另有摘要。文件进入同一权限审阅和版本校验流程。订阅条目仍只接受 .wdplugin。版本固定只对同一来源有效。

`.wdplugin` 是只含根目录 `plugin.json` 的 ZIP。单条目，最大展开 256 KiB。Store 可跨工具链测试，Deflate 依赖 Apple Compression。拒绝额外文件、脚本、未知权限、未支持的步骤或字段。导出器和文件导入使用同一 [RuleArchive](../CloudnKit/Sources/CloudnKit/Plugins/RuleArchive.swift)。以下是可直接封装的最小 v2 模板。

```json
{
  "id": "npm-tarball",
  "name": "npm 版本归档",
  "type": "rule",
  "author": "LanFetch",
  "license": "AGPL-3.0-or-later",
  "version": 1,
  "format": 2,
  "engine": 2,
  "match": "^https://registry\\.npmjs\\.org/",
  "prefix": "/",
  "permissions": [
    "request:registry.npmjs.org",
    "download",
    "target:registry.npmjs.org"
  ],
  "steps": [
    {
      "url": "$url",
      "method": "GET",
      "extract": {
        "path": "dist.tarball",
        "from": "json"
      }
    }
  ]
}
```

|字段|执行语义|
|---|---|
|`id`、`name`、`version`|小写英文、数字、连字符和下划线的稳定 ID，首字符字母或数字，最长 64。名称最多 64 字。版本为正整数。包格式和来源版本相互独立。|
|`format`、`engine`、`type`|v2 指定 2 和 2，类型为 rule。没有 format 的兼容包按旧版处理。需要其他引擎、脚本或多步骤的规则拒绝导入。|
|`author`、`license`|v2 必填。订阅包与清单核对。`description` 可作兼容元数据，不能改变执行。图标使用系统符号。上游版本、许可与差异见[迁移记录](SOURCE_MIGRATION.md)。|
|`match`、`prefix`|固定 HTTPS 主机与锚定表达式完全匹配，不执行任意正则。prefix 为以斜线开头的路径前缀。无自动短链展开。名称相同不会增加优先级。三个内置版本按接口路径形状匹配。GitHub Contents 文件名可以带归档后缀。其他 v2 规则自动匹配会跳过常见成品扩展（如 tgz、whl、mp4、m3u8、torrent），避免把同域的下载地址再当作 JSON 接口。|
|`permissions`|唯一接口域 request、唯一成品域 target 和 download。显式 CDN 域可与接口不同。禁用 HTTP、端口、URL 用户信息、片段、任意头、自定义 Cookie 及跳转。正常查询参数保留。DNS 解析到的网络范围仍需另行评审。|
|`steps`|仅一项 GET `$url`，接收最多 1 MiB 的 JSON。独立临时会话，无共享缓存、Cookie 或凭据。资源超时 25 秒，超时或断线最多重试一次 GET，可取消。|
|`extract`|`from` 为 json。`items` 可指向 1 至 128 项数组。每项 `path` 指向文件 URL。可选 `size` 指向非负整数字节数，`sha256` 需同时声明 size。可用 `$.` 前缀，支持对象字段和数组下标，共至多八级。例如 `$.data.list[0].file` 读取首项文件，`items` 指定数组时每行单独求值。只允许一至三位非负数字下标，越界报错，不支持表达式、通配符或递归匹配。重复地址、错误主机、非法字段和缺失值拒绝整组，避免部分误入队。v2 文件规则拒绝 HLS 与 MPD 清单。|

v1 保留同站请求和下载、原有画质枚举与一次性授权码表单。会话限本次运行。v2 目前面向公开 JSON，不接受登录、脚本、任意请求模板、多步、HTML、分页或平台账号引用。原生平台的短链、分页和账号能力不延伸给规则。

## 传输与恢复

[DownloadPlan](../CloudnKit/Sources/CloudnKit/Plugins/SourceRoute.swift) 记录来源 ID、候选身份和既有 DownloadRequest。请求保留文件名、目标、类型、大小、摘要、批次与可选重取信息。候选集合保存在选择界面的内存中。规则只产出普通文件。平台专用请求继续用 ShareOrigin、RefreshSource、DownloadKind 和账户系统，视频双轨、HLS、磁力、直播照片仍走原有路径。没有新增通用的过期时间、封面或账号字段，也不把单个 MP4 描述成完整 MPD 解析。

可选 `ruleOrigin` 使用来源 ID、版本摘要、无查询的输入地址、质量、唯一文件名。带输入参数、登录或同名歧义的结果不持久化此引用。HTTP 401、403、404、410、412 及识别出的 HTML 错误页触发一次自动取链。再次匹配要求同一版本、同一配置、启用、大小和摘要一致。重取走 restart 丢弃旧分片，保留任务标识和网络限制。变更来源、更新失败、移除或停用不应替换现有传输的已核准目标。重新获取前会再次检查任务是否仍失败。

[固定快照](https://github.com/Darkspace-As/lanfetch/blob/4543a7a346883dadb4e204c6411e8950104c9da0/docs/examples/official.json) 的 SHA-256 为 `da6ab59c582b06e8caef72b082d0223ac1a4e5f79ad1e3d3df4df68c59c8129b`。旧 `88eee39` 仍作固定渠道身份，可打开原缓存。刷新只接受新快照的摘要。自定义订阅按完整 HTTPS 清单地址隔离。版本选择、固定、更新和回滚复用 RuleLibrary 的 current 与 previous，升级前要求来源一致与更高版本，回滚须重新审阅上一个包。摘要保证内容一致性，不能证明作者身份。
