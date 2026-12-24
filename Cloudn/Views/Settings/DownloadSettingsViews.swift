// Cloudn · SPDX-License-Identifier: AGPL-3.0-or-later
import CloudnKit
import SwiftUI
import UniformTypeIdentifiers

/// 限速档位（KB/s，0 为不限）
enum SpeedLimitOption: Int, CaseIterable, Identifiable {
    case unlimited = 0, k512 = 512, m1 = 1024, m2 = 2048, m5 = 5120, m10 = 10240, m20 = 20480

    var id: Int { rawValue }
    var title: String { rawValue == 0 ? "不限速" : ByteFormat.speed(Double(rawValue) * 1024) }
}

/// 按平台覆盖单任务连接数（键是下载来源，即平台显示名）
struct PlatformConnectionsView: View {
    private var defaults: DownloadSettings { DownloadSettings(connectionsPerTask: app.settings.connectionLimit) }
    @Environment(AppModel.self) private var app

    private var sources: [String] {
        SharePlatform.allCases.map(\.displayName) + VideoPlatform.available.map(\.displayName) + ["GitHub", "直链"]
    }

    var body: some View {
        @Bindable var settings = app.settings
        Form {
            Group {
                Section {
                    Stepper("连接上限  \(settings.connectionLimit)", value: $settings.connectionLimit, in: 1...16)
                    Toggle("新增普通文件仅在 Wi-Fi 下载", isOn: $settings.wifiOnlyForFiles)
                    Toggle("按文件大小自动选择连接数", isOn: $settings.adaptiveConnections)
                    Picker("初始分片数", selection: $settings.initialSegments) {
                        Text("跟随连接数").tag(0)
                        ForEach([1, 2, 4, 8, 16, 32, 64], id: \.self) { Text("\($0)").tag($0) }
                    }
                } header: { Text("前台普通文件") } footer: {
                    Text("仅 Wi-Fi 的文件在前台下载，断开时排队，重连后继续。解析、登录、HLS、分轨、BT 和上传不受此设置控制。")
                    Text("自动模式每 4 MiB 分配一条连接，受上限约束。手动指定的平台或任务优先。每片至少 2 MiB，下载途中可再切分。无强 ETag 或不支持分段时使用单流。系统后台调度另行决定。")
                }
                Section {
                    ForEach(sources, id: \.self) { source in
                        Picker(source, selection: binding(source)) {
                            Text("默认（\(defaults.connections(for: source))）").tag(0)
                            ForEach(1...16, id: \.self) { Text("\($0)").tag($0) }
                        }
                    }
                } footer: {
                    Text("百度、115 对并发敏感，默认最多 2 条。遇到 403 或频繁失败时可调低。")
                }
            }
            .listRowBackground(Color.surface)
        }
        .paperList()
        .navigationTitle("分片与连接")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func binding(_ source: String) -> Binding<Int> {
        Binding(
            get: { app.settings.connectionsBySource[source] ?? 0 },
            set: { value in
                if value == 0 { app.settings.connectionsBySource[source] = nil } else { app.settings.connectionsBySource[source] = value }
            }
        )
    }
}

