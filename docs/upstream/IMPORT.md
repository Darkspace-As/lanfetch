# 基线与快照差异

从目标仓库原有 main `edcea8a9fc0c2f41fffb089bab012c3dbe3c1390` 创建开发分支。原始仓库仅有 README，未发现其他分支、AGENTS 或工作流。保留原提交及标题，未迁入来源仓库的 .git。

|项目|固定版本|与先前审计的差异|导入方式|
|---|---|---|---|
|[Cloudn](https://github.com/mengangs/Cloudn/tree/289586c48ada3ddd8656c95d589c84ee331da3fb)|v1.4.2-1-g289586c · `289586c48ada3ddd8656c95d589c84ee331da3fb`|相同，距标签只改 altstore.json|过滤文件快照，原 [LICENSE](../../LICENSE) 与 blob 一致|
|[Woodearth](https://github.com/TinyXit/woodearth-downloader/tree/225d661e0dc5127d991a1378f53377f1457e795e)|v0.8.1-1-g225d661 · `225d661e0dc5127d991a1378f53377f1457e795e`|相同|对照行为和格式，Swift 实现，未导入 Kotlin、Gradle 或插件包|

## [首次快照](https://github.com/Darkspace-As/lanfetch/commit/0b3bc09e0ce6b86826a5c4eda563763fd93ca8a7)

逐路径比较 `git ls-tree -rz` 中的模式、类型与对象 ID，计数只覆盖首次提交。与当前开发版的差异用 `git diff --stat 0b3bc09e0ce6b86826a5c4eda563763fd93ca8a7 HEAD` 复核。这里的“修改”包括文本与文件模式变化。

|上游目录|上游文件数|原样|修改|排除|
|---|---:|---:|---:|---:|
|Cloudn|432|420|12|0|
|Cloudn.xcodeproj|2|1|1|0|
|CloudnKit|207|178|17|12|
|CloudnShare|1|0|1|0|
|CloudnWidget|2|1|1|0|
|Config|3|2|1|0|

应用与测试目录以外，沿用许可，重写项目说明、数据说明和忽略项，排除设计源、旧发行说明、宣传资产、AltStore 索引及 ci、live、release、screenshots 工作流。新工作流仅在开发分支代码推送运行，权限为读取，无发布步骤。

## 应用目录内有差异的路径

- 修改 `Cloudn.xcodeproj/project.pbxproj`
- 修改 `Cloudn/App/AppModel.swift`
- 修改 `Cloudn/App/ScreenshotMode.swift`
- 修改 `Cloudn/Services/AccountStore.swift`
- 修改 `Cloudn/Services/BackgroundTransfers.swift`
- 修改 `Cloudn/Services/HeadlessWebExtractor.swift`
- 修改 `Cloudn/Services/Keychain.swift`
- 修改 `Cloudn/Services/LivePhoto.swift`
- 修改 `Cloudn/Services/QuickActions.swift`
- 修改 `Cloudn/Views/Accounts/OAuthLoginView.swift`
- 修改 `Cloudn/Views/Resolve/ResolveView.swift`
- 修改 `Cloudn/Views/Settings/DownloadSettingsViews.swift`
- 修改 `Cloudn/Views/Settings/SettingsView.swift`
- 修改 `CloudnKit/Sources/CloudnKit/Share/PasswordLogin.swift`
- 排除 `CloudnKit/Sources/CloudnKit/Share/QuarkOffline.swift`
- 修改 `CloudnKit/Sources/CloudnKit/Share/ShareModels.swift`
- 修改 `CloudnKit/Sources/CloudnKit/Share/Xunlei.swift`
- 修改 `CloudnKit/Sources/CloudnKit/Support/OAuth.swift`
- 修改 `CloudnKit/Sources/CloudnKit/Support/UpdateChecker.swift`
- 修改 `CloudnKit/Sources/CloudnKit/Video/Parsers/DailymotionParser.swift`
- 修改 `CloudnKit/Sources/CloudnKit/Video/Parsers/TumblrParser.swift`
- 排除 `CloudnKit/Sources/CloudnKit/Video/Parsers/WxChannelsCrypto.swift`
- 排除 `CloudnKit/Sources/CloudnKit/Video/Parsers/WxChannelsParser.swift`
- 排除 `CloudnKit/Sources/CloudnKit/Video/Parsers/XiaoheiheParser.swift`
- 排除 `CloudnKit/Sources/CloudnKit/Video/Parsers/YouTubeCollections.swift`
- 排除 `CloudnKit/Sources/CloudnKit/Video/Parsers/YouTubeParser.swift`
- 排除 `CloudnKit/Sources/CloudnKit/Video/Parsers/YouTubeSignature.swift`
- 排除 `CloudnKit/Sources/CloudnKit/Video/Parsers/YouTubeSolverScripts.swift`
- 修改 `CloudnKit/Sources/CloudnKit/Video/VideoModels.swift`
- 修改 `CloudnKit/Sources/CloudnKit/Video/VideoParseService.swift`
- 修改 `CloudnKit/Tests/CloudnKitTests/CollectionProgressTests.swift`
- 修改 `CloudnKit/Tests/CloudnKitTests/CollectionsSubtitlesTests.swift`
- 修改 `CloudnKit/Tests/CloudnKitTests/DomesticVariantsTests.swift`
- 修改 `CloudnKit/Tests/CloudnKitTests/FacebookXiaoheiheTests.swift`
- 排除 `CloudnKit/Tests/CloudnKitTests/LiveDriveTests.swift`
- 排除 `CloudnKit/Tests/CloudnKitTests/LiveParseTests.swift`
- 修改 `CloudnKit/Tests/CloudnKitTests/OfflineDownloadTests.swift`
- 修改 `CloudnKit/Tests/CloudnKitTests/OneDriveGraphTests.swift`
- 修改 `CloudnKit/Tests/CloudnKitTests/OverseasBatch2bTests.swift`
- 修改 `CloudnKit/Tests/CloudnKitTests/PasswordLoginTests.swift`
- 排除 `CloudnKit/Tests/CloudnKitTests/WxChannelsTests.swift`
- 排除 `CloudnKit/Tests/CloudnKitTests/YouTubeTests.swift`
- 修改 `CloudnShare/ShareViewController.swift`
- 修改 `CloudnWidget/CloudnWidgetBundle.swift`
- 修改 `Config/Info.plist`

## 后续复查

首次导入先行去除了依赖受限流程的解析器和相应资源、密钥及用例，保留识别和明确错误。账号、回调、服务地址及界面在 0679322 继续隔离。UC 的受限预览分支在复查后由 39b82c7 删除，保留常规下载。历史未重写，旧快照不可作为发行源。Dropbox 的独立 App Key 配置在 b2dc073 补齐，此前仍有上游公开客户端标识。签名与授权前请对照 [第三方清单](../../THIRD_PARTY_NOTICES.md) 复核资源与服务身份。
