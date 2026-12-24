import XCTest
@testable import CloudnKit

final class TransferReceiptTests: XCTestCase {
    func testScopedCleanup() throws {
        let name = TransferReceipt.folderName()
        let ticket = TransferReceipt(parent: "root", folder: "sub", name: name, file: "new", original: "source")
        XCTAssertTrue(ticket.ownsFolder([ShareFile(fid: "sub", name: name, size: 0, isDirectory: true)]))
        XCTAssertFalse(ticket.ownsFolder([ShareFile(fid: "sub", name: "用户目录", size: 0, isDirectory: true)]))
        let copy = ShareFile(fid: "new", name: "x", size: 2, isDirectory: false, parentId: "sub")
        let original = ShareFile(fid: "source", name: "x", size: 2, isDirectory: false, parentId: "sub")
        XCTAssertEqual(ticket.target([copy])?.fid, "new")
        XCTAssertNil(ticket.target([copy, original]))
        XCTAssertNil(ticket.target([original]))
        XCTAssertNil(TransferReceipt.token(parent: "r", folder: "sub", name: name, file: "source", original: "source"))
    }

    func testBaiduCannotCleanRootOrEscape() {
        let folder = "/\(BaiduResolver.tempDirName)/\(TransferReceipt.folderName())"
        XCTAssertTrue(BaiduResolver.isTemporaryCopy(folder + "/file", in: folder))
        for invalid in ["/file", folder, folder + "/../file", folder + "/..", folder + "/sub/file"] {
            XCTAssertFalse(BaiduResolver.isTemporaryCopy(invalid, in: folder))
        }
        XCTAssertFalse(BaiduResolver.isTemporaryCopy("/file", in: "/"))
    }
}
