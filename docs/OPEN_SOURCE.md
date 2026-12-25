# 开源选型与扩展清单

评估日 2026-12-24。Cloudn 保持主工程，Woodearth 作为功能参考，其版本、许可、差量和导入方式见 [上游快照](upstream/IMPORT.md) 与 [声明](../THIRD_PARTY_NOTICES.md)。以下为对照版本，未把五个项目作为二进制、源码依赖或命令行程序加入产物。回应档位、协议和文件限制以 [能力矩阵](CAPABILITY_MATRIX.md) 为准。

## 0.5.0 媒体验收样例

[视频轨](../CloudnKit/Tests/Server/lf-video.m4s) 和 [静音轨](../CloudnKit/Tests/Server/lf-audio.m4s) 均为项目自行生成的两秒测试数据。使用下节中已记录的测试工具 FFmpeg 7.0.2，仅用于造样。没有复制站点媒体、第三方音频或编码库。生成参数如下。

```sh
ffmpeg -f lavfi -i color=c=blue:s=160x96:r=24:d=2 -c:v libx264 -pix_fmt yuv420p -movflags +dash+frag_keyframe+empty_moov -f mp4 lf-video.m4s
ffmpeg -f lavfi -i anullsrc=r=48000:cl=stereo -t 2 -c:a aac -movflags +dash+frag_keyframe+empty_moov -f mp4 lf-audio.m4s
```

## 0.4.0 验证依赖

独立互通测试使用 [WsgiDAV 4.3.3](https://pypi.org/project/WsgiDAV/4.3.3/) 和 Python 标准库，仅监听本机随机端口，临时目录与口令在测试后释放。自制纯色静音 MP4 由 imageio-ffmpeg 0.6.0 提供的 FFmpeg 7.1 创建。另用同版本 Python 工具提供的 Linux FFmpeg 7.0.2 复核授权视频解码并验证双轨输出。以上工具只用于开发环境，未链接到 iOS 程序，也未分发工具二进制。设备合轨依然是 [AVFoundation](../Cloudn/Services/MediaTools.swift)。

## 0.3.0 公开来源与媒体选型复核

本轮采用 [JSON 接口的独立声明式映射](SOURCE_MIGRATION.md)。三个包共用 HTTPS、RuleSession、DownloadEngine 与文件发布路径，限长响应、最多 128 个目标，安装后不启动巡检。新增成本是按需读取元数据、少量临时对象和带摘要文件的校验 I/O。规则只在前台运行，无新二进制引擎。未实测耗电与峰值内存。

对照 [yt-dlp 2026.12.12](https://github.com/yt-dlp/yt-dlp/releases/tag/2026.12.12)、[lux v0.24.1](https://github.com/iawia002/lux/releases/tag/v0.24.1) 与 [gallery-dl v1.32.23](https://github.com/mikf/gallery-dl/releases/tag/v1.32.23) 的公开项目、发行资料。gallery-dl 官方[迁移公告](https://github.com/mikf/gallery-dl/issues/9374) 指向 [Codeberg 开发仓库](https://codeberg.org/mikf/gallery-dl)，本轮无法直接读取 Codeberg 内容，没有按 GitHub 镜像推断新源码。三个项目涉及的媒体选择、文件命名、图库集合与现有原生服务重叠。暂不嵌入 Python 或 Go 运行时，避免重复网络栈、站点更新、体积、后台生命周期及多项许可维护。未复制其代码或站点规则，未采用需要保护绕过的路径。后续以有权使用的具体资源和可独立验证的缺口为准。

[aria2](https://github.com/aria2/aria2)、[libtorrent](https://github.com/arvidn/libtorrent)、[OpenList](https://github.com/OpenListTeam/OpenList) 和 [FFmpeg](https://ffmpeg.org/) 继续采用下方固定版本的选型结论。本轮保留单一调度器，新增 WebDAV 同源约束和回环传输验证。独立音轨合并失败保留工作文件并报错，不引入第二个媒体处理框架。

## 先交付多镜像清单

[aria2 release-1.37.0](https://github.com/aria2/aria2/tree/02f2d0d8472b3c38c29b4dba8c75ebd5fdd2899a) · `02f2d0d8472b3c38c29b4dba8c75ebd5fdd2899a`

- 用户收到带多条镜像的文件清单，需要确定哪个副本可用，且下载损坏时不能发布。Cloudn 已有 HTTP 分片、同文件来源、断点和 BT，再嵌入一套任务状态会造成恢复冲突。
- 参考 [aria2 功能文档](https://aria2.github.io/manual/en/html/aria2c.html) 和 [RFC 5854](https://www.rfc-editor.org/rfc/rfc5854.html) 的文件、优先级和散列语义。上游 [COPYING](https://github.com/aria2/aria2/blob/02f2d0d8472b3c38c29b4dba8c75ebd5fdd2899a/COPYING) 为 GPL v2 文本，需逐文件核授权范围与可选 TLS、XML 依赖。直接嵌入需要 C++ 库的真机与模拟器切片、生命周期和调度桥接。选择独立 Swift 实现清单子集。
- `b687372` 通过 Foundation XMLParser 接入 MetalinkView 和原 DownloadEngine。要求 UTF-8、HTTPS、文件大小和 SHA-256，拒绝实体定义、越界文件名和重定向。最多 512 KiB、128 文件、每文件 16 地址。按优先级整源重试，失败切源重建计划，最终按 256 KiB 读块核验。清单来源由用户确认，哈希不证明作者身份。未支持签名、分块校验和全部 XML 扩展。
- 无新增外部二进制。额外开销来自 XML、候选请求和完整读取文件一次的 I/O，换源可能重复传输。受限清单保持前台，遇挂起走原调度。实测用例 MetalinkTests、DownloadEngineTests，后续增加大文件能耗、外部 HTTPS 主备源和清单更新兼容测试。

## 传输协议

[curl curl-8_12_1](https://github.com/curl/curl/tree/57495c64871d18905a0941db9196ef90bafe9a29) · `57495c64871d18905a0941db9196ef90bafe9a29`

- 用户需要直接取回 FTP、FTPS、SFTP 文件。普通 HTTP 路径与系统传输重复。只评估 [libcurl](https://curl.se/docs/libs.html) 协议子集，不引入 curl 命令行。保留 [curl 许可](https://github.com/curl/curl/blob/57495c64871d18905a0941db9196ef90bafe9a29/COPYING)，TLS 和 SSH 实际后端另行列依赖和通知。
- 暂缓。先对照维护分支安全更新，再验证只含所需协议的静态库，通过 iOS arm64 与模拟器分开编译、XCFramework 和窄 C 接口接入老任务。首选验证 FTPS，随后 SFTP。禁止默默降级明文，用户凭据不进入 URL 或日志。
- C 核心、TLS、SSH 增加包体。连接缓冲、握手与保活增加内存和电耗。只能设计为前台、记录远端路径及大小和修改时间，恢复先验证远端。需授权服务器覆盖证书、主机密钥、被动连接、失败回退和取消。无构建、大小及电量实测。

## 媒体

[FFmpeg n7.1.1](https://github.com/FFmpeg/FFmpeg/tree/db69d06eeeab4f46da15030a80d539efb4503ca8) · `db69d06eeeab4f46da15030a80d539efb4503ca8`

- 用户需要更多容器与字幕。已有 AVFoundation 合轨和 TS/MKV 轻量路径。暂不引入整套处理库，先收集现有路径无法读取的自制容器和字幕样例。
- [许可清单](https://github.com/FFmpeg/FFmpeg/blob/db69d06eeeab4f46da15030a80d539efb4503ca8/LICENSE.md) 与 [官方说明](https://ffmpeg.org/legal.html) 列明多数代码为 LGPL 2.1+，启用 GPL、version3、nonfree 或特定外部组件会改变分发条件。拟以最小 libavformat、libavcodec、libavutil 集合交叉编译，保留完整构建选项和可重新链接材料，先做轨道探测和字幕导出，不开放网络与任意转码。
- 包体风险高，流复制比解码重编码省电，仍需测超长时间戳、损坏输入、峰值常驻内存、磁盘临时占用和热状态。前台写暂存文件，取消清理，校验后发布。需持续追踪多媒体解析安全更新。

## BT

[libtorrent v2.0.11](https://github.com/arvidn/libtorrent/tree/9d7443f467147d1784fb7516d2a882db1abb5a8b) · `9d7443f467147d1784fb7516d2a882db1abb5a8b`

- 先验证现有 PeerWire、TorrentSwarm、TorrentStorage 对元数据、断点和混合种子的实际缺口。新增引擎会重复校验、发现节点和分配缓存。暂不采用，优先扩展现有测试语料。
- 候选 [BSD 风格许可](https://github.com/arvidn/libtorrent/blob/9d7443f467147d1784fb7516d2a882db1abb5a8b/LICENSE)，需逐件核查 Boost、TLS 等依赖。[构建入口](https://libtorrent.org/building.html) 为 C++，拟用 CMake 分开构建 iOS 和模拟器切片，经 C 包装事件与取消。只有构建、前台资源和恢复收益达标后才讨论替换。
- 节点连接、缓存和 DHT 增加网络唤醒、内存与包体，挂起前保存并复核块状态，不能依赖持续做种。用隔离测试节点、自制 v1、v2、混合及多文件种子比较失败率和恢复成本。尚未得出兼容结论。

## 存储

[OpenList v4.1.0](https://github.com/OpenListTeam/OpenList/tree/a5a22e70858256013240c3046276dd044954a101) · `a5a22e70858256013240c3046276dd044954a101`

- 用户已有聚合存储时需要浏览、下载和受限写入。[AGPL v3 许可](https://github.com/OpenListTeam/OpenList/blob/a5a22e70858256013240c3046276dd044954a101/LICENSE)。Cloudn 已有 WebDAV、18 个网盘注册项和部分驱动设计参考。优先验证现有 WebDAV 的目录编码、分页和权限映射，缺少的服务端操作再用 Swift 协议适配。
- 不嵌入 Go 服务端与驱动生态。Swift 适配可直接进 CloudnKit，无新增运行时。无需自建服务即可进行现有下载。预期成本在目录内存、重定向和刷新请求。仅允许普通无敏感头的 HTTP 文件按系统条件交接后台。
- 兼容性待测。需要授权实例，分别测试只读、上传、文件移动、临时 URL 过期与跨域认证头隔离。维护成本主要来自不同后端行为和 API 变动。

## 复审方式

固定版本用于复现评估。每次纳入实现之前再查维护活动、安全公告、许可证与子依赖。对同一 Release 构建测应用和扩展增量、相同样本的峰值内存、CPU、网络与能耗，并在低存储、切后台、发热和取消下检查产物。未嵌入组件的影响均为评估，未填写推测数值。后续优先做已有 WebDAV 与自有实例互操作，再按样例需求选择一项协议或媒体扩展。
