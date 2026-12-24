# Roadmap

**Now (December 2026):** version 1.5.1 is released. Live reload, the command line, find, formulas and diagrams are done. The code was reorganised on 24 December, see `reviews/2026-12-24-full-audit.md`.

Work is tracked in [GitHub issues](https://github.com/jahala/mrkd/issues). This page only says where each one would go.

| Issue | Where it goes |
|---|---|
| [#34](https://github.com/jahala/mrkd/issues/34) More file types | `MarkdownFile`, the two plists. The undocumented identifiers are fixed |
| [#33](https://github.com/jahala/mrkd/issues/33) Search the contents | `Viewer/Controls/TOCFloatingView` |
| [#32](https://github.com/jahala/mrkd/issues/32) Word count and reading time | a pure count in Engine, a label in `DocumentView`. Needs a mockup first |
| [#31](https://github.com/jahala/mrkd/issues/31) Open in the background | `App/CLI`, then `WindowManager` |
| [#30](https://github.com/jahala/mrkd/issues/30) Keys to move between headings | `MarkdownViewController.scrollToHeading` exists. Needs menu items |
| [#28](https://github.com/jahala/mrkd/issues/28) Install a skill for coding agents | a new `SettingsSection` |
| [#27](https://github.com/jahala/mrkd/issues/27) Open files as tabs | `WindowManager`, a row in `TextSection` or a new section |

Ideas with no issue, from the September plan: print and export to PDF, a quick-open for nearby files, comparing with the last commit.
