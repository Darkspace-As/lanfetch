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

    init(item: DownloadItem) {
        self.item = item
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
                if case .file = item.request.kind {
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
            .navigationTitle("队列与连接")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        Task {
                            await app.downloads.engine.configure(item.id, connections: connections == 0 ? nil : connections,
                                                                 segments: segments == 0 ? nil : segments, priority: priority)
                            dismiss()
                        }
                    }
                }
            }
        }
    }
}
