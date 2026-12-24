import XCTest
@testable import mrkd

/// What the two Info.plists tell Finder has to agree with what the code
/// treats as markdown.
final class FileTypeTests: XCTestCase {

    private func infoPlist(_ folder: String) throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("\(folder)/Info.plist")
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        return try XCTUnwrap(plist as? [String: Any])
    }

    private func documentTypes() throws -> [[String: Any]] {
        try XCTUnwrap(infoPlist("Resources")["CFBundleDocumentTypes"] as? [[String: Any]])
    }

    private func markdownTypes() throws -> [String] {
        let type = try XCTUnwrap(documentTypes().first { $0["LSHandlerRank"] as? String == "Owner" })
        return try XCTUnwrap(type["LSItemContentTypes"] as? [String])
    }

    func testEveryMarkdownExtensionHasADeclaredType() throws {
        let app = try infoPlist("Resources")
        let declared = ["UTExportedTypeDeclarations", "UTImportedTypeDeclarations"]
            .flatMap { app[$0] as? [[String: Any]] ?? [] }
        let extensions = declared.flatMap { type -> [String] in
            let tags = type["UTTypeTagSpecification"] as? [String: Any]
            return tags?["public.filename-extension"] as? [String] ?? []
        }
        XCTAssertEqual(extensions.sorted(), MarkdownFile.extensions.sorted())
        let types = try markdownTypes()
        for type in declared {
            let identifier = try XCTUnwrap(type["UTTypeIdentifier"] as? String)
            XCTAssertTrue(types.contains(identifier), "the app does not open \(identifier)")
        }
    }

    /// A `dyn.` identifier stands for an extension nobody declared, and says
    /// so to no reader. Four of them once claimed .arl, .asp and .bar files.
    func testQuickLookPreviewsTheTypesTheAppOpensAndNoOthers() throws {
        let `extension` = try XCTUnwrap(infoPlist("QLExtension")["NSExtension"] as? [String: Any])
        let attributes = try XCTUnwrap(`extension`["NSExtensionAttributes"] as? [String: Any])
        let previewed = try XCTUnwrap(attributes["QLSupportedContentTypes"] as? [String])
        XCTAssertEqual(previewed.sorted(), try markdownTypes().sorted())
    }

    func testMrkdDoesNotClaimEveryTextFile() throws {
        let text = try XCTUnwrap(documentTypes().first {
            ($0["LSItemContentTypes"] as? [String])?.contains("public.plain-text") == true
        })
        XCTAssertEqual(text["LSHandlerRank"] as? String, "Alternate")
    }
}
