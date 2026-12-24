import XCTest
@testable import CloudnKit

final class MetalinkTests: XCTestCase {
    private let xml = """
    <metalink xmlns="urn:ietf:params:xml:ns:metalink">
      <file name="hello.txt"><size>3</size>
        <hash type="sha-256">ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad</hash>
        <url priority="8">https://backup.example/hello</url>
        <url priority="1">https://cdn.example/hello</url>
      </file>
    </metalink>
    """

    func testPriorityAndDigest() throws {
        let request = try XCTUnwrap(Metalink.parse(Data(xml.utf8)).first)
        XCTAssertEqual(request.url, "https://cdn.example/hello")
        XCTAssertEqual(request.mirrors?.first?.url, "https://backup.example/hello")
        XCTAssertEqual(request.expectedSHA256, SHA256Hasher.hex(Data("abc".utf8)))
    }

    func testRejectInvalidManifests() {
        for (a,b) in [("hello.txt","../hello.txt"),("sha-256","sha-1"),("https:","http:"),
                      ("<size>3","<size>-3"),("https://","https://token@"),("<metalink","<!DOCTYPE x><metalink")] {
            XCTAssertThrowsError(try Metalink.parse(Data(xml.replacingOccurrences(of: a, with: b).utf8)))
        }
    }
}
