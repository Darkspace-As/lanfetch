// SPDX-License-Identifier: AGPL-3.0-or-later
import SwiftUI

struct ShareInboxBanner: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var phase
    @State private var files: [URL] = []
    @State private var content = ""

    var body: some View {
        VStack(alignment: .leading) {
            if let file = files.first {
                Text("待解析的分享（\(files.count)）").font(.headline)
                Text(content).lineLimit(2).font(.subheadline).privacySensitive()
                HStack {
                    Button("忽略", role: .destructive) { consume(file, parse: false) }
                    Spacer()
                    Button("解析") { consume(file, parse: true) }.buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(files.isEmpty ? 0 : 16)
        .background(.regularMaterial)
        .onAppear { refresh() }
        .onChange(of: phase) { _, value in if value == .active { refresh() } }
    }

    private func consume(_ url: URL, parse: Bool) {
        do {
            try FileManager.default.removeItem(at: url)
            if parse { app.pendingInput = content }
        } catch { app.show("无法读取或移除该分享，请重试", error: true) }
        refresh()
    }

    private func refresh() {
        files = []
        content = ""
        let fm = FileManager.default
        guard let root = fm.containerURL(forSecurityApplicationGroupIdentifier: "group.io.github.darkspace-as.lanfetch"),
              let urls = try? fm.contentsOfDirectory(at: root.appendingPathComponent("Inbox"),
                  includingPropertiesForKeys: [.creationDateKey, .fileSizeKey], options: [.skipsHiddenFiles]) else { return }
        let ordered: [(URL, Date)] = urls.compactMap { url in
            guard url.pathExtension == "txt", UUID(uuidString: url.deletingPathExtension().lastPathComponent) != nil,
                  let v = try? url.resourceValues(forKeys: [.creationDateKey, .fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey]),
                  v.isRegularFile == true, v.isSymbolicLink != true, let date = v.creationDate else { return nil }
            guard date.timeIntervalSinceNow > -86400, (v.fileSize ?? 0) <= 65536 else {
                try? fm.removeItem(at: url)
                return nil
            }
            return (url, date)
        }
        files = ordered.sorted { $0.1 < $1.1 }.map { $0.0 }
        if let next = files.first { content = (try? String(contentsOf: next, encoding: .utf8)) ?? "" }
    }
}
