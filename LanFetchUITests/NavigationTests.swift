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
            } else {
                visible("更多", "More").tap()
                visible(name).tap()
            }
        }
        func assertOrder(_ first: String, _ next: String) {
            let firstRow = visible("task." + first, first)
            let nextRow = visible("task." + next, next)
            XCTAssertLessThan(firstRow.frame.midY, nextRow.frame.midY)
        }
        _ = visible("home.more", "更多下载方式")
        tab("任务")
        assertOrder("Alpha.txt", "Zeta.txt")
        visible("tasks.sort", "排序与显示").tap()
        visible("文件大小").tap()
        assertOrder("Zeta.txt", "Alpha.txt")
        visible("tasks.sort", "排序与显示").tap()
        visible("升序").tap()
        assertOrder("Alpha.txt", "Zeta.txt")
        app.segmentedControls.buttons["已下载"].firstMatch.tap()
        visible("task.Done.txt", "Done.txt")
        XCTAssertFalse(locate("task.Alpha.txt", "Alpha.txt").exists)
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
        visible("plugins.builtin", "内置插件")

        tab("文件")
        app.segmentedControls.buttons["网盘"].firstMatch.tap()
        XCTAssertTrue(app.segmentedControls.buttons["网盘"].firstMatch.isSelected)
        tab("首页")
        tab("设置")
        visible("settings.theme", "主题").tap()
        visible("自选颜色")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        XCTAssertTrue(app.navigationBars["主题"].waitForExistence(timeout: 20))
    }
}
