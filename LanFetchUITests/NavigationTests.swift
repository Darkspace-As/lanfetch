// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import XCTest

final class NavigationTests: XCTestCase {
    @MainActor private lazy var app = XCUIApplication()

    @MainActor private func launch() {
        continueAfterFailure = false
        let target = app
        target.launchArguments = ["-CloudnScreenshot", "ui-test", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        target.launch()
        visible("home.more", "更多下载方式")
    }

    @MainActor private func locate(_ name: String, _ fallback: String = "") -> XCUIElement {
        let predicate = NSPredicate(format: "identifier == %@ OR label == %@ OR label == %@", name, name, fallback.isEmpty ? name : fallback)
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }
    @discardableResult
    @MainActor private func visible(_ name: String, _ fallback: String = "") -> XCUIElement {
        let element = locate(name, fallback)
        if !element.waitForExistence(timeout: 45) {
            for line in app.debugDescription.split(separator: "\n").prefix(110) {
                print("UI-DEBUG \(line)")
            }
            XCTFail("Missing \(name)")
        }
        return element
    }
    @MainActor private func tab(_ name: String) {
        let button = app.tabBars.buttons[name].firstMatch
        if button.waitForExistence(timeout: 5) && button.isHittable {
            button.tap()
        } else if app.buttons[name].firstMatch.exists && app.buttons[name].firstMatch.isHittable {
            app.buttons[name].firstMatch.tap()
        } else {
            XCTFail("Missing primary tab " + name)
        }
    }
    @MainActor private func assertOrder(_ first: String, _ next: String) {
        let firstRow = visible("task." + first, first)
        let nextRow = visible("task." + next, next)
        let firstY = firstRow.frame.midY
        let secondY = nextRow.frame.midY
        print("UI-ORDER \(first) \(firstY) then \(next) \(secondY)")
        XCTAssertLessThan(firstY, secondY)
    }

    @MainActor func testImportAndClipboard() {
        launch()
        let paste = visible("home.paste", "粘贴链接")
        XCTAssertTrue(paste.label.contains("粘贴链接"))
        XCTAssertGreaterThanOrEqual(paste.frame.width, 108)
        XCTAssertFalse(app.buttons["home.submit"].exists)
        visible("source.drive.webdav", "WebDAV").tap()
        visible("首页展示与自动识别")
        app.navigationBars.buttons.firstMatch.tap()
        visible("home.more", "更多下载方式").tap()
        visible("导入清单").tap()
        visible("导入 Metalink 清单").tap()
        visible("选择 .meta4 清单")
        app.navigationBars.buttons.firstMatch.tap()
        visible("home.paste", "粘贴链接").tap()
        tab("任务")
        app.segmentedControls.buttons["已下载"].firstMatch.tap()
        visible("task.Clipboard.bin", "Clipboard.bin")
    }

    @MainActor func testSortHistoryAndPreview() {
        launch()
        tab("任务")
        assertOrder("Alpha.txt", "Zeta.txt")
        visible("tasks.sort", "排序与显示").tap()
        visible("文件大小").tap()
        assertOrder("Zeta.txt", "Alpha.txt")
        visible("tasks.sort", "排序与显示").tap()
        visible("升序").tap()
        assertOrder("Alpha.txt", "Zeta.txt")
        app.segmentedControls.buttons["已下载"].firstMatch.tap()
        let completed = visible("task.Done.txt", "Done.txt")
        XCTAssertFalse(locate("task.Alpha.txt", "Alpha.txt").exists)
        completed.tap()
        visible("preview.close", "关闭").tap()
        app.segmentedControls.buttons["下载任务"].firstMatch.tap()
        assertOrder("Alpha.txt", "Zeta.txt")
    }

    @MainActor func testPluginNavigationAndSelection() {
        launch()
        tab("插件")
        visible("plugins.sources", "源与订阅").tap()
        visible("sources.official", "澜取固定源").tap()
        visible("刷新并检查更新")
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        visible("plugins.import", "导入插件").tap()
        visible("plugins.link", "链接导入").tap()
        visible("plugin.url")
        app.navigationBars.buttons.firstMatch.tap()
        visible("plugins.file", "文件导入")
        app.navigationBars.buttons.firstMatch.tap()
        visible("plugins.builtin", "内置工具").tap()
        let catalog = app.searchFields.firstMatch
        XCTAssertTrue(catalog.waitForExistence(timeout: 30))
        catalog.tap()
        catalog.typeText("github")
        visible("builtin.github", "GitHub 原文件").tap()
        visible("builtin.fill", "填入").tap()
        visible("填入示例").tap()
        visible("builtin.run", "本地解析").tap()
        visible("builtin.results", "找到 1 个文件")
        let selectAll = visible("全选")
        if !selectAll.isHittable { app.swipeUp() }
        selectAll.tap()
        XCTAssertTrue(visible("加入前台下载（1）").isEnabled)
    }

    @MainActor func testLocalVerificationOptIn() {
        launch()
        tab("设置")
        let maintenance = locate("settings.maintenance", "存储、缓存与诊断")
        if !maintenance.isHittable { app.swipeUp() }
        visible("settings.maintenance", "存储、缓存与诊断").tap()
        visible("settings.verification", "下载验证").tap()
        let toggle = visible("verification.record", "记录下载验证")
        XCTAssertFalse(locate("分享脱敏结果").exists)
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        visible("分享脱敏结果")
        visible("停止并清除").tap()
        XCTAssertTrue(locate("分享脱敏结果").waitForNonExistence(timeout: 10))
    }

    @MainActor func testPlatformsFilesAndSettings() {
        launch()
        tab("平台")
        app.segmentedControls.buttons["视频平台"].firstMatch.tap()
        XCTAssertTrue(app.segmentedControls.buttons["视频平台"].firstMatch.isSelected)
        tab("任务")
        app.segmentedControls.buttons["文件"].firstMatch.tap()
        visible("Done.txt")
        XCTAssertEqual(app.navigationBars.count, 1)
        app.segmentedControls.buttons["网盘"].firstMatch.tap()
        XCTAssertTrue(app.segmentedControls.buttons["网盘"].firstMatch.isSelected)
        tab("首页")
        tab("设置")
        visible("settings.theme", "主题").tap()
        if !locate("自选颜色").exists { app.swipeUp() }
        visible("自选颜色")
        XCTAssertEqual(app.navigationBars.count, 1)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        XCTAssertTrue(app.navigationBars["主题"].waitForExistence(timeout: 20))
    }
}
