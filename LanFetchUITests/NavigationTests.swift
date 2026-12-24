// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import XCTest

final class NavigationTests: XCTestCase {
    @MainActor
    func testTasksAndNavigation() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-CloudnScreenshot", "ui-test", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()

        func locate(_ name: String, _ fallback: String = "") -> XCUIElement {
            let predicate = NSPredicate(format: "identifier == %@ OR label == %@ OR label == %@", name, name, fallback.isEmpty ? name : fallback)
            return app.descendants(matching: .any).matching(predicate).firstMatch
        }
        @discardableResult
        func visible(_ name: String, _ fallback: String = "") -> XCUIElement {
            let element = locate(name, fallback)
            XCTAssertTrue(element.waitForExistence(timeout: 40), "Missing \(name)")
            return element
        }
        func tab(_ name: String) {
            let button = app.tabBars.buttons[name].firstMatch
            if button.waitForExistence(timeout: 5) && button.isHittable {
                button.tap()
            } else if app.buttons[name].firstMatch.exists && app.buttons[name].firstMatch.isHittable {
                app.buttons[name].firstMatch.tap()
            } else {
                let overflow = app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", ["更多", "More"])).firstMatch
                XCTAssertTrue(overflow.waitForExistence(timeout: 15))
                overflow.tap()
                visible(name).tap()
            }
        }
        func assertOrder(_ first: String, _ next: String) {
            let firstRow = visible("task." + first, first)
            let nextRow = visible("task." + next, next)
            XCTAssertLessThan(firstRow.frame.midY, nextRow.frame.midY)
        }
        visible("home.more", "更多下载方式").tap()
        visible("导入 Metalink 清单").tap()
        visible("选择 .meta4 清单")
        app.navigationBars.buttons.firstMatch.tap()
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

        tab("平台")
        app.segmentedControls.buttons["视频平台"].firstMatch.tap()
        XCTAssertTrue(app.segmentedControls.buttons["视频平台"].firstMatch.isSelected)
        tab("插件")
        visible("plugins.import", "导入插件").tap()
        visible("plugins.link", "链接导入").tap()
        visible("plugin.url")
        app.navigationBars.buttons.firstMatch.tap()
        visible("plugins.file", "文件导入")
        app.navigationBars.buttons.firstMatch.tap()
        visible("plugins.builtin", "内置插件").tap()
        let catalog = app.searchFields.firstMatch
        XCTAssertTrue(catalog.waitForExistence(timeout: 30))
        catalog.tap()
        catalog.typeText("github")
        visible("builtin.github", "GitHub 原文件").tap()
        visible("builtin.fill", "填入").tap()
        visible("填入示例").tap()
        visible("builtin.run", "本地解析").tap()
        visible("builtin.results", "找到 1 个文件")
        visible("全选").tap()
        XCTAssertTrue(visible("加入前台下载（1）").isEnabled)

        tab("文件")
        app.segmentedControls.buttons["网盘"].firstMatch.tap()
        XCTAssertTrue(app.segmentedControls.buttons["网盘"].firstMatch.isSelected)
        tab("首页")
        visible("home.paste", "粘贴").tap()
        tab("任务")
        app.segmentedControls.buttons["已下载"].firstMatch.tap()
        visible("task.Clipboard.bin", "Clipboard.bin")
        tab("设置")
        visible("settings.theme", "主题").tap()
        visible("自选颜色")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        XCTAssertTrue(app.navigationBars["主题"].waitForExistence(timeout: 20))
    }
}
