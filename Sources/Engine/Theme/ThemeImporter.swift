import AppKit

// MARK: - ThemeImportError

enum ThemeImportError: Error, LocalizedError {
    case unsupportedFormat(String)
    case invalidData(String)
    case missingRequiredColor(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let ext):
            return "Unsupported theme format: '\(ext)'. Expected .itermcolors or .json."
        case .invalidData(let detail):
            return "Invalid theme data: \(detail)"
        case .missingRequiredColor(let key):
            return "Missing required color key: '\(key)'"
        }
    }
}

// MARK: - ThemeImporter

enum ThemeImporter {

    static let fileExtensions = ["itermcolors", "json"]

    // MARK: - Public Entry Point

    static func parse(from url: URL) throws -> ThemePalette {
        let ext = url.pathExtension.lowercased()
        let name = url.deletingPathExtension().lastPathComponent
        let data = try Data(contentsOf: url)

        switch ext {
        case "itermcolors":
            return try parseITerm2(from: data, name: name)
        case "json":
            return try parseVSCode(from: data, name: name)
        default:
            throw ThemeImportError.unsupportedFormat(ext.isEmpty ? "(no extension)" : ext)
        }
    }

    // MARK: - iTerm2 Parser

    static func parseITerm2(from data: Data, name: String) throws -> ThemePalette {
        var format = PropertyListSerialization.PropertyListFormat.xml
        let raw = try PropertyListSerialization.propertyList(from: data, options: [], format: &format)

        guard let plist = raw as? [String: Any] else {
            throw ThemeImportError.invalidData("Root object is not a dictionary")
        }

        guard let bg = iTermColor(from: plist, key: "Background Color") else {
            throw ThemeImportError.missingRequiredColor("Background Color")
        }
        guard let fg = iTermColor(from: plist, key: "Foreground Color") else {
            throw ThemeImportError.missingRequiredColor("Foreground Color")
        }

        let codeBg = derivedCodeBackground(from: bg, isDark: colorBrightness(bg) < 0.5)

        let linkColor = iTermColor(from: plist, key: "Ansi 4 Color") ?? .systemBlue
        let codeTextColor = iTermColor(from: plist, key: "Ansi 2 Color") ?? fg
        let blockquoteColor = iTermColor(from: plist, key: "Ansi 8 Color") ?? fg.withAlphaComponent(0.6)
        let headingColor = iTermColor(from: plist, key: "Ansi 5 Color") ?? fg

        return palette(
            name: name, background: bg, text: fg, link: linkColor, codeText: codeTextColor,
            codeBackground: codeBg, quote: blockquoteColor, heading: headingColor
        )
    }

    // MARK: - VS Code Parser

    static func parseVSCode(from data: Data, name: String) throws -> ThemePalette {
        // VS Code's own themes carry comments and trailing commas.
        let raw = try JSONSerialization.jsonObject(with: data, options: .json5Allowed)

        guard let json = raw as? [String: Any] else {
            throw ThemeImportError.invalidData("Root object is not a dictionary")
        }

        let colors = (json["colors"] as? [String: Any] ?? [:]).compactMapValues { $0 as? String }
        let tokenColors = json["tokenColors"] as? [[String: Any]] ?? []

        guard let bgHex = colors["editor.background"],
              let bg = hexColor(bgHex) else {
            throw ThemeImportError.missingRequiredColor("editor.background")
        }
        guard let fgHex = colors["editor.foreground"],
              let fg = hexColor(fgHex) else {
            throw ThemeImportError.missingRequiredColor("editor.foreground")
        }

        let isDark: Bool
        if let typeField = json["type"] as? String {
            isDark = typeField.lowercased() == "dark"
        } else {
            isDark = colorBrightness(bg) < 0.5
        }

        let resolvedName: String
        if let jsonName = json["name"] as? String, !jsonName.isEmpty {
            resolvedName = jsonName
        } else {
            resolvedName = name
        }

        let codeBg = derivedCodeBackground(from: bg, isDark: isDark)

        let linkColor = findTokenColor(in: tokenColors, matching: ["markup.underline.link", "string.other.link"])
            ?? hexColor(colors["terminal.ansiBrightBlue"] ?? "") ?? .systemBlue

        let codeTextColor = findTokenColor(in: tokenColors, matching: ["markup.inline.raw", "markup.raw"])
            ?? hexColor(colors["terminal.ansiGreen"] ?? "") ?? fg

        let blockquoteColor = findTokenColor(in: tokenColors, matching: ["markup.quote", "markup.quote.markdown"])
            ?? hexColor(colors["terminal.ansiBrightBlack"] ?? "") ?? fg.withAlphaComponent(0.6)

        let headingColor = findTokenColor(in: tokenColors, matching: ["markup.heading", "entity.name.section"])
            ?? hexColor(colors["terminal.ansiMagenta"] ?? "") ?? fg

        return palette(
            name: resolvedName, background: bg, text: fg, link: linkColor, codeText: codeTextColor,
            codeBackground: codeBg, quote: blockquoteColor, heading: headingColor
        )
    }

    /// Imported themes name one heading colour. Level 1 uses it, levels 2
    /// and 3 the link colour, and the rest read as text.
    private static func palette(
        name: String, background: NSColor, text: NSColor, link: NSColor, codeText: NSColor,
        codeBackground: NSColor, quote: NSColor, heading: NSColor
    ) -> ThemePalette {
        ThemePalette(
            name: name, background: background, text: text, link: link, codeText: codeText,
            codeBackground: codeBackground, quote: quote, quoteBar: quote,
            headings: [heading, link, link, text, text, text]
        )
    }

    // MARK: - iTerm2 Helpers

    private static func iTermColor(from plist: [String: Any], key: String) -> NSColor? {
        guard let entry = plist[key] as? [String: Any] else { return nil }

        // Components are stored as either Double or NSNumber
        func component(_ k: String) -> Double? {
            if let d = entry[k] as? Double { return d }
            if let n = entry[k] as? NSNumber { return n.doubleValue }
            return nil
        }

        guard let r = component("Red Component"),
              let g = component("Green Component"),
              let b = component("Blue Component") else {
            return nil
        }
        let a = component("Alpha Component") ?? 1.0

        return NSColor(srgbRed: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: CGFloat(a))
    }

    // MARK: - VS Code Helpers

    private static func hexColor(_ hex: String) -> NSColor? {
        var s = hex.trimmingCharacters(in: .whitespaces)
        guard s.hasPrefix("#") else { return nil }
        s = String(s.dropFirst())

        // RGB and RGBA are short for the same digits doubled.
        if s.count == 3 || s.count == 4 { s = s.map { "\($0)\($0)" }.joined() }
        guard s.count == 6 || s.count == 8 else { return nil }
        guard let value = UInt64(s, radix: 16) else { return nil }

        let r, g, b, a: CGFloat
        if s.count == 8 {
            r = CGFloat((value >> 24) & 0xFF) / 255.0
            g = CGFloat((value >> 16) & 0xFF) / 255.0
            b = CGFloat((value >> 8)  & 0xFF) / 255.0
            a = CGFloat( value        & 0xFF) / 255.0
        } else {
            r = CGFloat((value >> 16) & 0xFF) / 255.0
            g = CGFloat((value >> 8)  & 0xFF) / 255.0
            b = CGFloat( value        & 0xFF) / 255.0
            a = 1.0
        }

        return NSColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    private static func findTokenColor(in tokenColors: [[String: Any]], matching scopes: [String]) -> NSColor? {
        for entry in tokenColors {
            guard let settings = entry["settings"] as? [String: Any],
                  let fgHex = settings["foreground"] as? String else { continue }

            // A scope is a comma-separated string or a list of them.
            let entryScopes: [String]
            if let single = entry["scope"] as? String {
                entryScopes = single.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            } else if let multi = entry["scope"] as? [String] {
                entryScopes = multi
            } else {
                continue
            }

            // Match if any entry scope has a prefix-overlap with any target scope
            let matched = entryScopes.contains { entryScope in
                scopes.contains { target in
                    entryScope == target
                        || entryScope.hasPrefix(target + ".")
                        || target.hasPrefix(entryScope + ".")
                }
            }

            if matched, let color = hexColor(fgHex) {
                return color
            }
        }
        return nil
    }

    // MARK: - Shared Color Utilities

    /// Perceived brightness using sRGB luminance coefficients (ITU-R BT.709).
    private static func colorBrightness(_ color: NSColor) -> CGFloat {
        guard let srgb = color.usingColorSpace(.sRGB) else {
            return color.brightnessComponent
        }
        return 0.2126 * srgb.redComponent
             + 0.7152 * srgb.greenComponent
             + 0.0722 * srgb.blueComponent
    }

    /// A code background a step away from the page: lighter on a dark theme,
    /// darker on a light one.
    private static func derivedCodeBackground(from base: NSColor, isDark: Bool) -> NSColor {
        guard let srgb = base.usingColorSpace(.sRGB) else { return base }

        let factor: CGFloat = isDark ? 1.15 : 0.92
        let r = min(srgb.redComponent   * factor, 1.0)
        let g = min(srgb.greenComponent * factor, 1.0)
        let b = min(srgb.blueComponent  * factor, 1.0)
        return NSColor(srgbRed: r, green: g, blue: b, alpha: srgb.alphaComponent)
    }
}
