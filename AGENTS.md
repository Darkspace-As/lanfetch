# LanFetch 开发约定

- 当前仅接续 iPhone/iPad。保留 Cloudn 的目录和测试，使用现有任务、账号、存储和 UI 路径。其他平台独立立项。
- 从 codex/ios-cloudn-foundation 的 f27d0e4 接续，在 feat/lanfetch-ui-rebuild 分阶段提交。不要强推、合并 main、改可见性、自动发布或接入上游巡检。
- 只用授权样例和本地夹具。保护受限路径应在请求前拒绝，不引入绕过实现、共享应用密钥、令牌或真实账号。避免输出原始链接、Cookie、凭据与本地私有路径。
- 修改下载逻辑需跑 CloudnKit 测试及本地 HTTP 集成测试，涉及 UI 需模拟器验证。分开记录编译、运行、真机与后台结果，更新能力矩阵、测试报告及 HANDOFF。
- 修改第三方代码保留许可和出处。每次升级应对比导入清单，重新审查扩展、SDK、服务标识和工作流。

## 接续开发

- 先读 HANDOFF.md、docs/TEST_REPORT.md 与 docs/CAPABILITY_MATRIX.md。检查当前 worktree、远端、分支和未提交变更后再操作。需要并行时隔离模块或 worktree。
- 默认运行 `bash scripts/test-core.sh`。Apple 专项在 CloudnKit 下执行 `swift test --filter 'TaskListQueryTests|BuiltInPluginTests|RulePluginTests|RuleCatalogTests|ArchiveTests'`。界面或签名变更用干净的 iPhone 和 iPad 模拟器执行 `bash scripts/simulator.sh`，保留 job 链接。CI 只验证开发分支代码，不自动发布。
- 扩展接入已有 DownloadRequest / DownloadEngine。授权、重定向、缓存与存储在请求和落盘时检查。不得把网页会话、Cookie 或 Token 暴露给插件、镜像、共享容器或诊断。
- 新协议和处理库按 docs/OPEN_SOURCE.md 的选择记录逐项试验。Android、Windows 和 macOS 客户端留待后续独立项目。不得清除用户原件或私自迁移其他应用容器。
- 内置插件随 SwiftPM 资源装入，规则变更同步维护 Examples/README.md、BuiltInPluginTests 与打包校验。仅在干净的测试模拟器上运行 `LANFETCH_UI_CHECK=1 bash scripts/simulator.sh` 采集界面。
- 模拟器、交互与设备包默认使用 macos-26。ARM 主机不足导致取消时只重跑对应任务，重试会切换到 macos-15-intel。需要直接验证 Intel 模拟器时，在提交说明中加入 `[simulator-intel]`。交互测试单独使用 `[ui-intel]` 切换。仅修改 UI 测试可用 `[interaction-only]` 跳过截图作业，仅调整模拟器脚本可用 `[simulator-only]` 跳过交互作业。设备包仍用独立的 iOS arm64 作业。
- 使用共享 Cloudn scheme 的 LanFetchUITests 做导航回归。只对干净的测试模拟器运行，使用应用提供的临时目录与本地样例。勿将真实凭据、用户数据或签名密钥带入测试。验收清单见 docs/UI_REVIEW.md。
