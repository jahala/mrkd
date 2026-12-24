# mrkd

A native macOS markdown viewer: AppKit, TextKit 1, cmark-gfm. No web view. It has an app and a sandboxed Quick Look extension that share the same rendering code.

## Where things are

- `docs/architecture.md`: layers, the path from file to screen, and choices that are easy to undo by accident. Read it before changing code.
- `docs/engineering.md`: tests, project files, releases.
- `docs/design.md`: numbered design principles. `docs/decisions.md`: what was decided and why.
- `docs/roadmap.md`: open issues and where each would go. `docs/reviews/`: audits.

## Rules

- `Sources/Engine` uses nothing else in `Sources`. `Sources/Viewer` uses only Engine. `Sources/App` may use both. `scripts/test.sh` and the Xcode build check this.
- `project.yml` is the source for the Xcode project. Added, moved or removed a file: run `xcodegen generate`.
- Never touch the real settings (`com.mrkd.app`) from a test. Start from `DocumentTestCase`.
- Colours and fonts come from the `Theme` a view is handed.
- A change to anything people see starts with a mockup made from the real screen.

## Tests

Run `scripts/build-mermaid.sh` once first. It needs Rust.

- While working: `scripts/test.sh SomeTests OtherTests`.
- Before a pull request: `scripts/test.sh`, all of them, about a minute on a busy Mac.
- After changing `rust/`: `cargo test --release --locked --manifest-path rust/mermaid-shim/Cargo.toml`.
- After changing a plist, `project.yml` or `Sources/QLExtension`: `scripts/build-app.sh`. The Swift tests do not compile the extension.
- CI runs all of these on a pull request that touches code. It runs nothing on a timer.

## Traps

- Running a development build registers its Quick Look extension over the installed one. Afterwards run `pluginkit -r` on the development copy and `pluginkit -a` on the installed one.
- The preview only reaches mrkd's fonts when the app is in `/Applications`.
- A plain `NSTextView` draws code blocks blank. Use `CodeBorderLayoutManager.makeTextView`.
