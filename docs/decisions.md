# Decisions

Newest first. To change one, add an entry that says which it replaces.

**D-8 · mrkd declares its own type for `.mdown` and `.mkd` · 2026-12-24.** macOS has a type for `.md` and `.markdown` only, and a file without a type gets no preview. The extension used to list identifiers macOS makes up for unknown extensions, and three of the four stood for `.arl`, `.asp` and `.bar`. The app now exports `com.mrkd.markdown`. It is offered for other text files without claiming them.

**D-7 · Pull requests are tested on GitHub, releases reuse the same script · 2026-12-24.** Tests used to run only on a release tag, and v1.4.0 took five failed tags. One job runs per pull request that touches code. There are no timers, to stay within GitHub's terms for Actions.

**D-6 · Code is split into Engine, Viewer and App · 2026-12-24.** The Quick Look target used to list shared files one by one. Now it takes two folders, and the compiler enforces the direction. Separate Swift packages would enforce it too, at the cost of marking most of the code `public`.

**D-5 · Release builds use Xcode 27 · 2026-11-11.** Built with Xcode 16, the app shipped without its icon and with blank theme previews.

**D-4 · Apple silicon only · 2026-09-05.** The Mermaid renderer is about 10 MB for each processor type.

**D-3 · Mermaid is a linked Rust library · 2026-09-05.** The Quick Look extension is sandboxed and cannot start a helper process, and mrkd ships no web view. See `research/mermaid-rendering-options.md`.

**D-2 · Formulas are drawn by SwaTex · 2026-09-05.** Pure Swift, no JavaScript, and it gives the baseline that inline formulas need.

**D-1 · Files reload by themselves · 2026-09-05.** There is no reload button. A reload waits while text is selected, because it would lose the selection.
