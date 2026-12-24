import XCTest
import AppKit
@testable import mrkd

@MainActor
final class ImageAttachmentProviderTests: DocumentTestCase {

    private func png(width: Int, height: Int) throws -> Data {
        let bitmap = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    }

    private func load(_ source: String, with provider: ImageAttachmentProvider) -> NSImage? {
        var answer: NSImage??
        provider.image(for: source) { answer = .some($0) }
        XCTAssertTrue(waitUntil { answer != nil }, "no answer for \(source)")
        return answer ?? nil
    }

    private var provider: ImageAttachmentProvider {
        ImageAttachmentProvider(document: folder.appendingPathComponent("doc.md"))
    }

    func testEveryWayToWriteAPathFindsTheFile() throws {
        let file = folder.appendingPathComponent("my image.png")
        try png(width: 4, height: 4).write(to: file)
        let provider = provider
        for source in ["my%20image.png", "my image.png", "./my%20image.png", "my%20image.png?raw=true",
                       file.path, file.absoluteString] {
            XCTAssertNotNil(load(source, with: provider), source)
        }
    }

    func testAnImageWrittenInTheMarkdownIsShown() throws {
        let data = try png(width: 6, height: 6).base64EncodedString()
        XCTAssertEqual(load("data:image/png;base64,\(data)", with: provider)?.size.width, 6)
    }

    func testAnImageDrawnAgainIsReadAgain() throws {
        let file = folder.appendingPathComponent("a.png")
        let provider = provider
        try png(width: 4, height: 4).write(to: file)
        XCTAssertEqual(load("a.png", with: provider)?.size.width, 4)
        try png(width: 8, height: 8).write(to: file)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 5)], ofItemAtPath: file.path)
        XCTAssertEqual(load("a.png", with: provider)?.size.width, 8)
    }

    func testAnUnchangedImageIsThereAtOnce() throws {
        try png(width: 4, height: 4).write(to: folder.appendingPathComponent("a.png"))
        let provider = provider
        XCTAssertNotNil(load("a.png", with: provider))
        var isThere = false
        provider.image(for: "a.png") { isThere = $0 != nil }
        XCTAssertTrue(isThere, "a cached image must not flicker")
    }

    func testAHugeImageKeepsItsSizeWithFewerPixels() throws {
        try png(width: 6000, height: 300).write(to: folder.appendingPathComponent("huge.png"))
        let image = try XCTUnwrap(load("huge.png", with: provider))
        XCTAssertEqual(image.size.width, 6000, accuracy: 1)
        XCTAssertEqual(image.size.height, 300, accuracy: 2)
        XCTAssertEqual(image.representations.first?.pixelsWide, 4096)
    }

    func testWhatIsNotAnImageIsNil() throws {
        _ = try writeFixture(name: "text.png", contents: "not a picture")
        for source in ["text.png", "missing.png", "", "data:nonsense"] {
            XCTAssertNil(load(source, with: provider), source)
        }
        XCTAssertNil(load("a.png", with: ImageAttachmentProvider(document: nil)), "a relative path with no file")
    }
}
