# Engineering

## Code

- Functions compute, callers do the reading, writing and drawing. A decision worth testing is a pure function (`ActiveHeading.line`, `LinkTarget.init`, `QuickLookCheck`, `BlockDiff`).
- Pass dependencies in. Do not add a new `.shared`.
- A comment says what the code cannot: a limit of AppKit, a reason, a trap. History belongs in the commit message.
- Delete what nothing calls. mrkd has no users to keep old behaviour for.
- Everything in `Viewer` and `App` that touches a view runs on the main thread and is marked `@MainActor` where the compiler does not already know.

## Tests

| What | Command | When | Measured |
|---|---|---|---|
| One or a few classes | `scripts/test.sh FenceScannerTests` | while working | seconds after the build |
| All Swift tests, and the engine on its own | `scripts/test.sh` | before a pull request, and in CI | 65 s on a busy Mac |
| Mermaid renderer | `cargo test --release --locked --manifest-path rust/mermaid-shim/Cargo.toml` | when `rust/` changes | about a minute once built |
| App and Quick Look extension compile | `scripts/build-app.sh` | when `project.yml`, a plist or `QLExtension` changes | minutes |
| Break the code, see a test fail | `scripts/mutation-check.py` | when Mermaid or font code changes | minutes |

`scripts/build-mermaid.sh` has to run once before any of them.

Run Rust commands from inside the repository, and with `--release`. `.cargo/config.toml` then makes builds and tests share one copy of the dependencies. Each other combination adds about a gigabyte.

- Write the failing test first.
- A test that needs a document, a window or settings starts from `DocumentTestCase`. It gives each test its own folder and its own settings, so no test reads or changes the settings of the person running it.
- Wait for the thing itself with `waitUntil`, never for a time.
- A test that searches sets `usesFindPasteboard`. That pasteboard belongs to the whole Mac, so those classes run one after the other.
- Do not check drawing by eye alone. Render the view into a bitmap and measure it, as `ThemePickerGridTests` does.

Not covered by any test: Finder choosing mrkd's preview on a real Mac, and the notarised build. Check both by hand on a release.

## Changing the project

- `project.yml` is the source for `mrkd.xcodeproj`. After adding, moving or removing a file, run `xcodegen generate` and commit both.
- Packages are pinned to exact versions in `Package.swift` and `project.yml`. Change both together. `ProjectFilesTests` compares them.
- A new markdown extension goes in `MarkdownFile.extensions` and in both `Info.plist` files. `FileTypeTests` compares them.

## Pull requests and releases

A pull request to `master` that touches code runs `.github/workflows/test.yml`: the Swift tests, the Mermaid tests when `rust/` changed, and an Xcode build. There are no scheduled runs.

To release, raise the version and build number in both `Info.plist` files, merge, and push a tag such as `v1.6.0`. `release.yml` tests, builds, signs, notarises and publishes.
