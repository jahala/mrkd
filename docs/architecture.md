# Architecture

mrkd shows markdown files in a native Mac window and in Finder's Quick Look. It is built for files that something else is writing, such as a coding agent, so keeping up with a changing file matters as much as drawing it.

## Principles

- One renderer for the app and for Quick Look. A preview that differs from the window is a bug.
- The engine computes and touches no windows or settings. It is handed a `Theme` value and returns text.
- Dependencies are passed in. `ThemeManager.shared` is named in two places only: `AppDelegate` and `PreviewViewController`.
- Text is cleaned once, where it enters (`FileReader.read` and `MarkdownViewController.init(markdownString:)`). Nothing after that thinks about byte order marks or Windows line endings.
- What fails is shown as itself. A broken diagram shows its source, a missing image shows its description.

## Layers

| Folder | What it does | May use |
|---|---|---|
| `Sources/Engine` | Markdown and a theme in, styled text out | nothing else in `Sources` |
| `Sources/Viewer` | Shows a document: scrolling, live reload, find, links, sidebar | Engine |
| `Sources/App` | Windows, menus, settings, command line, Quick Look upkeep | Engine, Viewer |
| `Sources/QLExtension` | The Finder preview, one small class | Engine, Viewer |

Two things hold these rules. The Quick Look target does not include `Sources/App`, so using it from Engine or Viewer fails the Xcode build. `scripts/test.sh` compiles `Sources/Engine` alone, so using Viewer from Engine fails the tests. Both run on every pull request.

New code goes in the lowest layer that can hold it.

## From file to screen

1. `FileReader` reads the file, or says why it cannot.
2. `RenderPipeline` renders off the main thread. A long document delivers its first screen first and the whole text after. A new request cancels the one before, so an old result never lands on top of a new one.
3. `MarkdownRenderer` parses with cmark-gfm (`ParsedMarkdown`) and builds the text (`BlockRenderer` for blocks, `InlineRenderer` for the text inside them).
4. Images, formulas and diagrams are left in the text as `DeferredAttachment`s. `AttachmentResolver` fetches each one and swaps it in when it is ready.
5. `MarkdownViewController` puts the text on screen and restores the reading position.

When the file changes, `FileWatcher` reports it, the controller notes the heading the reader is under, and steps 1 to 5 run again. `BlockDiff` finds the changed blocks, and the gutter marks them for a moment.

## Choices that are easy to undo by accident

- **TextKit 1.** Code boxes, quotes and tables are `NSTextBlock`s, which TextKit 2 does not lay out. Touching `NSTextView.layoutManager` keeps a view on TextKit 1. A plain `NSTextView` starts on TextKit 2 and draws code blocks blank, so views that show documents come from `CodeBorderLayoutManager.makeTextView`.
- **Layout happens in parts.** The position of text that is not laid out yet is an estimate, and the text view is only as tall as what is. Scroll through `DocumentGeometry.scroll(to:)`, which lays out as far as it goes.
- **A block that draws a box ends with a blank line outside it.** The text system draws a gap before a paragraph inside that paragraph's box, and gives a margin the box's own background. So the gap above a box goes on the line before it.
- **Fonts are asked for by family and weight.** Adding a bold trait to a font that is already resolved does nothing for the bundled fonts.
- **Settings are read by domain.** The extension's own `UserDefaults` are not the app's, so `PreferenceStore` names the app's domain.

## The Mermaid renderer

`rust/mermaid-shim` wraps [merman](https://github.com/Latias94/merman), a Rust library, in two C functions. It is a dynamic library because the app and the extension share one copy in `Contents/Frameworks`. The extension is sandboxed and cannot start a helper process, so the renderer runs inside it, and a crash in the renderer is caught and returned as an error.

merman is an early version. `Cargo.lock` pins it.

## Quick Look

macOS picks one preview extension for each file type and remembers its choice, sometimes for a copy of mrkd that is gone. `QuickLookCheck` works out from the system's registrations whether this copy's preview is the one used. `QuickLookMaintenance` repairs it. The check is a pure function over the registrations, so every known way it goes wrong is a test.

The extension has no network access and cannot read files beside the one it previews. Images in a preview therefore show their descriptions.

## Security

Markdown comes from anywhere, so a link in it is untrusted. `LinkTarget` decides what a click does: web links open in the browser, markdown files open in mrkd, and scripts, apps and unknown file types are only shown in Finder. The app itself is not sandboxed, because a markdown file links to files beside it.

There is no telemetry. The only network traffic is images a document names by web address, and a search the reader asks for.
