// SPDX-License-Identifier: AGPL-3.0-or-later
import Foundation

/// 空目录可以保留，不能递归删除后来加入的内容。旧版裸目录 ID 不具备清理权限。
struct TransferReceipt: Codable, Sendable {
    let parent: String
    let folder: String
    let name: String
    let file: String
    let original: String

    static func folderName() -> String { "LanFetch-" + UUID().uuidString }

    static func token(parent: String, folder: String, name: String, file: String, original: String) -> String? {
        let receipt = TransferReceipt(parent: parent, folder: folder, name: name, file: file, original: original)
        guard receipt.isValid else { return nil }
        return (try? JSONEncoder().encode(receipt))?.base64EncodedString()
    }

    var isValid: Bool {
        name.hasPrefix("LanFetch-") && UUID(uuidString: String(name.dropFirst(9))) != nil &&
            !folder.isEmpty && !file.isEmpty && !original.isEmpty && folder != "0" && file != "0" &&
            Set([parent,folder,file,original]).count == 4
    }

    func ownsFolder(_ siblings: [ShareFile]) -> Bool {
        isValid && siblings.contains { $0.fid == folder && $0.name == name && $0.isDirectory }
    }

    func target(_ contents: [ShareFile]) -> ShareFile? {
        guard isValid, contents.count == 1, let item = contents.first, item.fid == file,
              !item.isDirectory, item.parentId == folder else { return nil }
        return item
    }

    static func clean(_ token: String, using manager: DriveManager) async {
        guard let data = Data(base64Encoded: token),
              let receipt = try? JSONDecoder().decode(Self.self, from: data), receipt.isValid,
              let siblings = try? await manager.listDrive(receipt.parent), receipt.ownsFolder(siblings),
              let contents = try? await manager.listDrive(receipt.folder),
              let owned = receipt.target(contents) else {
            Log.info("临时转存记录或目录内容不匹配，跳过清理")
            return
        }
        do { try await manager.delete([owned]) }
        catch { Log.error("临时转存副本清理失败") }
    }
}
