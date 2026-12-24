import XCTest
@testable import mrkd

@MainActor
final class FileReaderTests: DocumentTestCase {

    private func read(_ bytes: [UInt8]) throws -> Result<String, FileReader.Failure> {
        let url = folder.appendingPathComponent("file.md")
        try Data(bytes).write(to: url)
        return FileReader.read(url: url)
    }

    /// Windows line endings and a byte order mark stop at the door.
    func testTextComesInOneShape() throws {
        let bom: [UInt8] = [0xEF, 0xBB, 0xBF]
        XCTAssertEqual(try read(bom + Array("# A\r\nb\rc\n".utf8)), .success("# A\nb\nc\n"))
    }

    func testWhatIsNotTextSaysWhy() throws {
        XCTAssertEqual(try read([0x50, 0, 1]), .failure(.binary))
        XCTAssertEqual(try read([0xC3, 0x28]), .failure(.notUTF8))
        guard case .failure(.unreadable) = FileReader.read(url: folder.appendingPathComponent("no.md")) else {
            return XCTFail("a missing file has no text")
        }
    }
}
