// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import CloudnKit
import SwiftUI

/// Produces the same reviewed archive as a subscription. No script engine or ambient session.
struct SourceCreator: View {
    @State private var id = "my-source"
    @State private var name = "我的文件源"
    @State private var version = 1
    @State private var author = ""
    @State private var license = ""
    @State private var host = "registry.npmjs.org"
    @State private var target = "registry.npmjs.org"
    @State private var field = "dist.tarball"
    @State private var array = ""
    @State private var sample = #"{"dist":{"tarball":"https://registry.npmjs.org/is-number/-/is-number-7.0.0.tgz"}}"#
    @State private var result: String?
    @State private var exporting: [URL] = []

    var body: some View {
        Form {
            Section("JSON 文件模板") {
                TextField("标识，小写英文和数字", text: $id)
                TextField("名称", text: $name)
                TextField("作者", text: $author)
                TextField("许可证", text: $license)
                Stepper("版本 \(version)", value: $version, in: 1...99999)
            }
            Section("主机与字段") {
                TextField("请求主机", text: $host)
                TextField("下载主机", text: $target)
                TextField("数组路径（可选）", text: $array)
                TextField("下载地址字段", text: $field)
            }
            Section("样例响应 · 仅本机测试") {
                TextField("JSON", text: $sample, axis: .vertical).lineLimit(3...8).font(.body.monospaced())
                Button("测试提取") { test(export: false) }
                Button("验证并导出 .wdplugin") { test(export: true) }
                if let result { Text(result).font(.footnote) }
            }
            Section("制作指南") {
                Text("输入是完整的 HTTPS JSON 接口。按点号填写字段路径。数组中的每项都要返回允许主机的文件直链。模板不含登录或脚本。导出后通过文件导入审阅并启用。")
            }
        }.nativePage("创建源", inline: true)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .exportPicker(urls: $exporting) { saved in if saved { result = "已导出，尚未安装" } }
    }

    private func test(export: Bool) {
        do {
            var extract = ["from": "json", "path": field]
            if !array.isEmpty { extract["items"] = array }
            let step: [String: Any] = ["url": "$url", "method": "GET", "extract": extract]
            let root: [String: Any] = [
                "id": id, "name": name, "version": version, "format": 2, "engine": 2,
                "type": "rule", "prefix": "/", "author": author, "license": license,
                "match": "^https://" + host.replacingOccurrences(of: ".", with: "\\.") + "/",
                "permissions": ["request:" + host, "download", "target:" + target], "steps": [step]
            ]
            let bytes = try RuleArchive.package(json: JSONSerialization.data(withJSONObject: root, options: .sortedKeys))
            let plugin = try RulePlugin(package: bytes)
            let tasks = try plugin.resources(Data(sample.utf8))
            result = "本地提取 \(tasks.count) 项 · " + tasks.prefix(3).map(\.fileName).joined(separator: "、")
            guard export else { return }
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let file = dir.appendingPathComponent("\(plugin.id).wdplugin")
            try bytes.write(to: file, options: .atomic)
            exporting = [file]
        } catch { result = "未通过 · " + error.localizedDescription }
    }
}
