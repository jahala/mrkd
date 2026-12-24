import XCTest

/// The facts that have to be written in two project files, because two build
/// systems read them.
final class ProjectFilesTests: XCTestCase {

    private func contents(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    private func matches(of pattern: String, in text: String) throws -> [String] {
        try NSRegularExpression(pattern: pattern)
            .matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range(at: 1), in: text).map { String(text[$0]) } }
    }

    func testBothBuildsUseTheSamePackageVersions() throws {
        let package = try matches(of: #"(?:exact|revision): "([^"]+)""#, in: contents("Package.swift"))
        let project = try matches(of: #"(?:exactVersion|revision): (\S+)"#, in: contents("project.yml"))
        XCTAssertEqual(package.count, 3)
        XCTAssertEqual(package.sorted(), project.sorted())
    }

    func testTheAppAndItsExtensionHaveTheSameVersion() throws {
        let version = #"<key>CFBundle(?:ShortVersionString|Version)</key>\s*<string>([^<]+)</string>"#
        let app = try matches(of: version, in: contents("Sources/Resources/Info.plist"))
        let quickLook = try matches(of: version, in: contents("Sources/QLExtension/Info.plist"))
        XCTAssertEqual(app.count, 2)
        XCTAssertEqual(app.sorted(), quickLook.sorted())
    }
}
