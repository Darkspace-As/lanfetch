# LanFetch 开发约定

> **暂停开发 · 2026-12-26**　项目负责人明确发出恢复开发指令之前，停止原有自动推进、功能开发、构建、巡检和发布。下文为恢复后的约定，阅读文档、时间经过或额度恢复均不等于恢复授权。先看[冻结状态](docs/DEVELOPMENT_STATUS.md)和[路线图](docs/ROADMAP.md)。

- 当前仅接续 iPhone/iPad。保留 Cloudn 的目录和测试，使用现有任务、账号、存储和 UI 路径。其他平台独立立项。
- 在 feat/lanfetch-ui-rebuild 最新提交接续，保留 codex/ios-cloudn-foundation 和 main。不要强推、合并 main、改可见性、自动发布或接入上游巡检。
- 只用授权样例和本地夹具。保护受限路径应在请求前拒绝，不引入绕过实现、共享应用密钥、令牌或真实账号。避免输出原始链接、Cookie、凭据与本地私有路径。
- 修改下载逻辑需跑 CloudnKit 测试及本地 HTTP 集成测试，涉及 UI 需模拟器验证。分开记录编译、运行、真机与后台结果，更新能力矩阵、测试报告及 HANDOFF。
- 修改第三方代码保留许可和出处。每次升级应对比导入清单，重新审查扩展、SDK、服务标识和工作流。

## 接续开发

- 先读 HANDOFF.md、docs/TEST_REPORT.md、docs/CAPABILITY_MATRIX.md、docs/OPEN_SOURCE.md、Examples/README.md、docs/UI_REVIEW.md 和 docs/SOURCE_SPEC.md。检查当前 worktree、远端、分支和未提交变更后再操作。需要并行时隔离模块或 worktree。
- 默认运行 `bash scripts/test-core.sh`。Apple 专项在 CloudnKit 下执行 `swift test --filter 'TaskListQueryTests|SourceRouteTests|WebDAVTests|BuiltInPluginTests|RulePluginTests|RuleCatalogTests|ArchiveTests'`。界面或签名变更用干净的 iPhone 和 iPad 模拟器执行 `bash scripts/simulator.sh`，保留 job 链接。CI 只验证开发分支代码，不自动发布。
- 扩展接入已有 DownloadRequest / DownloadEngine。授权、重定向、缓存与存储在请求和落盘时检查。不得把网页会话、Cookie 或 Token 暴露给插件、镜像、共享容器或诊断。
- 新协议和处理库按 docs/OPEN_SOURCE.md 的选择记录逐项试验。Android、Windows 和 macOS 客户端留待后续独立项目。不得清除用户原件或私自迁移其他应用容器。
- 内置插件随 SwiftPM 资源装入，规则变更同步维护 Examples/README.md、BuiltInPluginTests 与打包校验。仅在干净的测试模拟器上运行 `LANFETCH_UI_CHECK=1 bash scripts/simulator.sh` 采集界面。
- 模拟器截图与设备包默认使用 macos-26，重试或在提交说明加入 `[simulator-intel]` 时切换到 macos-15-intel。XCUITest 固定使用 macos-26，避免 Intel 模拟器等待辅助功能初始化超时。只重测交互时用 `[interaction-only]`，只重测模拟器时用 `[simulator-only]`。设备包是独立 iOS arm64 作业。
- 使用共享 Cloudn scheme 的 LanFetchUITests 做导航回归。只对干净的测试模拟器运行，使用应用提供的临时目录与本地样例。勿将真实凭据、用户数据或签名密钥带入测试。验收清单见 docs/UI_REVIEW.md。
- 默认先本机验证。得到构建授权后再集中运行远端作业。`[source-check]` 让模拟器显式联网，验证 npm 成品摘要。无文件的警告不算通过。完整复测入口见 docs/SOURCE_MIGRATION.md。
- 独立 WebDAV 互通测试需在隔离的 Python 环境安装 WsgiDAV==4.3.3，然后运行 `python3 CloudnKit/Tests/Server/verify_webdav.py`。临时服务仅监听回环，不用用户账号。线上样例不得写入测试夹具、CI 参数或公开日志。
- SwiftPM Sources 目录的 3 个内置下载源与 16 个离线工具分开校验。升级时检查首次装入、已停用、已卸载和跨来源冲突。模拟器需分别比对 115 与 WebDAV 两个回环文件。
- 原生适配、内置提取工具与外部声明规则分开记录。固定源按「先包、再清单、再校验值」的顺序更新。不能向当前清单写入浮动引用，不能用规则更新替换已批准的在途目标。
- `scripts/simulator.sh` 的启动检查只用于全新模拟器。115 和小红书通过本地 WKWebView 设置临时测试凭据，完成后退出账号。不得把测试入口、模拟凭据或媒体夹具带入设备包。
- 分别记录音视频双轨导出及缺少音轨的反例。暂停、终止并重启进程、系统后台会话返回 206 和真机锁屏是不同测试。新增后台描述必须兼容四段旧格式。
- 同一版本已采集截图后，可在授权范围使用 `[simulator-only] [transfer-check]` 单独复验下载。该组合仍会运行核心测试，不生成新 IPA。常规提交仍采集截图。阶段耗时和最终文件摘要分开核对。WebKit 尚未收到登录页即超时，或窗口未激活因而没有提交测试输入时，脚本只允许重新启动一次，记录每次尝试的结果。
- 下载验证使用固定枚举和数值，不记录输入、文件名、任务 UUID 或凭据。用户主动回传的摘要只按所显示的阶段判断。`[source-check]` 还会测试固定的 Python 官方源码压缩包的 HTTPS 跨进程续传，真实响应偏移和最终摘要必须都符合要求。缺少文件的警告不算通过。
