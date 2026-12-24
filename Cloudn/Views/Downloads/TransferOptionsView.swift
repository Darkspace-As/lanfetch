// SPDX-License-Identifier: AGPL-3.0-or-later
import CloudnKit
import SwiftUI

struct TransferOptionsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let item: DownloadItem
    @State private var connections: Int
    @State private var segments: Int
    @State private var priority: Int
    @State private var filename: String
    @State private var folder: String
    @State private var stopOnConflict: Bool
    @State private var wifiOnly: Bool
    @State private var message: String?

    init(item: DownloadItem) {
        self.item = item
        _filename = State(initialValue: item.request.fileName)
        _folder = State(initialValue: item.request.folder)
        _stopOnConflict = State(initialValue: item.request.stopOnConflict == true)
        _wifiOnly = State(initialValue: item.request.wifiOnly == true)
        _connections = State(initialValue: item.request.preferredConnections ?? 0)
        _segments = State(initialValue: item.request.preferredSegments ?? 0)
        _priority = State(initialValue: item.request.queuePriority ?? 0)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("队列优先级", selection: $priority) {
                        Text("高").tag(1)
                        Text("正常").tag(0)
                        Text("低").tag(-1)
                    }
                } footer: { Text("仅改变等待顺序，同级先进先出。不会抢占正在运行的任务。") }
                if let message { Text(message).foregroundStyle(.red) }
                if case .file = item.request.kind {
                    Section {
                        TextField("文件名（含扩展名）", text: $filename)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        TextField("子目录（留空保存到根目录）", text: $folder)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Picker("同名文件", selection: $stopOnConflict) {
                            Text("自动编号").tag(false)
                            Text("遇到同名时停止").tag(true)
                        }
                        Toggle("仅在 Wi-Fi 前台下载", isOn: $wifiOnly)
                            .disabled(item.status == .running || item.status == .merging)
                    } header: { Text("保存与网络") } footer: {
                        Text("子目录示例为 资料/课程。同名检查在保存时进行。自动导出失败时本机保留副本。更改网络条件前请暂停任务。")
                    }
                    Section {
                        Picker("连接数", selection: $connections) {
                            Text("跟随设置").tag(0)
                            ForEach(1...16, id: \.self) { Text("\($0)").tag($0) }
                        }
                        Picker("初始分片数", selection: $segments) {
                            Text("跟随设置").tag(0)
                            ForEach([1, 2, 4, 8, 16, 32, 64], id: \.self) { Text("\($0)").tag($0) }
                        }
                    } header: { Text(item.displayName) } footer: {
                        Text("下次前台启动或继续时采用连接数。分片数仅用于新建计划，不会重切已保存的断点。")
                    }
                }
            }
            .nativePage("任务选项", inline: true)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        Task {
                            do {
                                try await app.downloads.engine.configure(item.id, connections: connections == 0 ? nil : connections,
                                    segments: segments == 0 ? nil : segments, priority: priority,
                                    name: filename == item.request.fileName ? nil : filename,
                                    folder: folder == item.request.folder ? nil : folder,
                                    stopOnConflict: stopOnConflict, wifiOnly: wifiOnly)
                                dismiss()
                            } catch { message = error.localizedDescription }
                        }
                    }
                }
            }
        }
    }
}
