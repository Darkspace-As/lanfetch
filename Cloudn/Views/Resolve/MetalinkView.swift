// SPDX-License-Identifier: AGPL-3.0-or-later
import SwiftUI
import CloudnKit
import UniformTypeIdentifiers

enum ImportDataReader {
    static func read(_ url: URL, limit: Int) throws -> Data {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        guard let data = try file.read(upToCount: limit + 1), !data.isEmpty,
              data.count <= limit else { throw CloudnError("文件为空或超过导入上限") }
        return data
    }
}

struct MetalinkView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false
    @State private var files: [DownloadRequest] = []
    @State private var selected = Set<Int>()
    @State private var message: String?

    var body: some View {
        List {
            Section {
                Button("选择 .meta4 清单", systemImage: "doc.badge.plus") { picking = true }
                if let message { Text(message).foregroundStyle(.red) }
            } footer: {
                Text("仅导入可信清单。支持 HTTPS 来源、文件大小和 SHA-256。前台按优先级尝试镜像，校验通过后才保存。")
            }
            ForEach(files.indices, id: \.self) { index in
                let file = files[index]
                Section {
                    Toggle(isOn: Binding(get: { selected.contains(index) }, set: { on in
                        if on { selected.insert(index) } else { selected.remove(index) }
                    })) {
                        Text(file.fileName)
                        Text(ByteFormat.string(file.expectedSize))
                    }
                    DisclosureGroup("来源和校验值") {
                        ForEach(Array((file.restrictedURLs ?? []).enumerated()), id: \.offset) { _, address in
                            Text(verbatim: address).font(.caption).privacySensitive()
                        }
                        Text(verbatim: file.expectedSHA256 ?? "").font(.caption.monospaced())
                    }
                }
            }
        }
        .paperList().readableWidth().background(Color.paper)
        .navigationTitle("Metalink")
        .toolbar {
            Button("下载（\(selected.count)）") {
                for index in selected.sorted() { app.downloads.enqueue(files[index]) }
                dismiss()
                app.selectedTab = .downloads
            }.disabled(selected.isEmpty)
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.data]) { result in
            do {
                let url = try result.get()
                files = []
                selected = []
                message = nil
                files = try Metalink.parse(ImportDataReader.read(url, limit: 512 * 1024))
            } catch { message = error.localizedDescription }
        }
    }
}
