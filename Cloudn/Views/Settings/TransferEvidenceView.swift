// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
import CloudnKit
import SwiftUI

struct TransferEvidenceView: View {
    private let evidence = TransferEvidence.shared
    @State private var snapshot = TransferEvidence.shared.snapshot()
    @State private var clearing = false
    @State private var clearFailed = false

    private var report: String {
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        #if targetEnvironment(simulator)
        let device = "模拟器"
        #else
        let device = "真机"
        #endif
        return (["澜取 \(AppModel.currentVersion) (\(build)) · \(device) · iOS \(UIDevice.current.systemVersion)"]
                + snapshot.lines).joined(separator: "\n")
    }

    var body: some View {
        List {
            Section {
                Toggle("记录下载验证", isOn: Binding(get: { snapshot.active }, set: { value in
                    if value && !snapshot.lines.isEmpty { clearing = true }
                    else if value { begin() }
                    else { evidence.stop(); refresh() }
                }))
                .accessibilityIdentifier("verification.record")
                if snapshot.saveFailed || clearFailed {
                    Text(clearFailed ? "清除失败，请解锁后重试" : "记录暂未保存，请解锁并检查可用空间")
                        .foregroundStyle(.red)
                }
            } footer: {
                Text("仅在本机记录一小时，保留最近 240 条。包含来源、相对时间、任务序号、大小和状态，不含链接、账号、文件名和目录。仅在你分享时导出。")
            }

            if !snapshot.lines.isEmpty {
                Section {
                    ShareLink(item: report) { Label("分享脱敏结果", systemImage: "square.and.arrow.up") }
                    Button(role: .destructive) {
                        do { try evidence.clear(); clearFailed = false }
                        catch { clearFailed = true }
                        refresh()
                    } label: { Label("停止并清除", systemImage: "trash") }
                }
                Section("最近记录 · 新到旧") {
                    ForEach(Array(snapshot.lines.enumerated().reversed()), id: \.offset) { row in
                        Text(row.element).font(.subheadline.monospacedDigit()).textSelection(.enabled)
                    }
                }
            } else {
                Section("验证方法") {
                    Text("开启记录，回首页粘贴原分享，在平台登录后等待任务完成。多图笔记需要选择文件。")
                    Text("验证锁屏时，请使用有权下载、支持断点的普通大文件。下载中锁屏，解锁后再查看系统分段写回和成品记录。")
                }
            }
        }
        .nativePage("下载验证", inline: true)
        .confirmationDialog("开始新记录会清除上一次结果", isPresented: $clearing, titleVisibility: .visible) {
            Button("重新开始", role: .destructive) { begin() }
        }
        .task {
            while !Task.isCancelled {
                refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func refresh() { snapshot = evidence.snapshot() }
    private func begin() {
        clearFailed = false
        evidence.start()
        evidence.record(.foreground)
        refresh()
    }
}
