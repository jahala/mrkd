# Full audit, 24 December 2026

Audited at `918dd54` (v1.5.1). The fixes landed in the same pull request as this report. "Old" paths are from before the move.

## Verdict

mrkd was on track as a product and off track as a codebase: the features worked, but rules lived in several places that disagreed, and nothing tested a change before a release. Both are repaired, and the seven open feature requests now each have a clear place to go.

## Scoreboard

| | Before | After |
|---|---|---|
| Swift tests | 424 | 491 |
| Time to run them | 100 s, one process | 65 s on a busy Mac, four processes |
| Code outside tests | 10,564 lines | about 8,650 lines |
| Checks on a pull request | none | tests, layer check, Xcode build |
| Project docs | a README and a finished plan | architecture, engineering, design, decisions, roadmap, brief |
| Open issues | 7, all feature requests | 7. The defect inside #34 is fixed |

## Findings, all fixed

All are CONFIRMED by a failing test or a measurement unless marked.

### Crashes, hangs and lost data

1. An empty link inside italics, `*[](url)*`, crashed the app and the preview. `MarkdownRenderer.swift` (old) used a range past the end of the text.
2. Quick Look waited for ever on a file it could not read, or a binary one. The completion was tied to a render that never came. It is now tied to the first thing shown, errors included.
3. Checking the shell's `PATH` could hang when a shell profile started something in the background. Three places ran processes, each differently. There is one now, `App/Subprocess.swift`.
4. The test suite wrote to the settings of the person running it. Tests now have settings of their own.

### Keeping up with a changing file

5. A slow render could land on top of a newer one. `RenderPipeline` now drops any but the newest.
6. A file that stayed away for more than five seconds was never picked up again.
7. An image an agent drew again kept showing its old version.
8. Zooming lost the reader's place, and a document showing an error ignored theme changes.
9. A link to a heading, or a click in the contents, could stop short, because the text below was not laid out yet.

### Drawing

10. Bold text and links looked no heavier than plain text in every body font but the default. Adding weight to a resolved font does nothing for these fonts, so mrkd now asks by family and weight.
11. Code inside links, italics and headings lost its font. Bold inside italics lost its weight.
12. Code blocks and quotes in lists lost their boxes. Lists that start at 0 started at 1. Table alignment was ignored.
13. The gap above a table was drawn inside its first cell, so the first heading sat lower than the others. Quotes and alerts held the same gap, and an extra blank line at the bottom.
14. A done task showed a colour emoji that pushed its text to the side.
15. An image that could not be loaded left a grey box for ever. It now shows its description. Images did not shrink with the window.
16. Windows line endings and a byte order mark broke the parsing of blocks.
17. Three parts of the code had their own idea of where a code fence ends, and disagreed. `FenceScanner` is the only one now.

### Links, themes, settings

18. Links to other files relative to the document did nothing. A link can now open markdown in mrkd. Scripts, apps and unknown file types are only shown in Finder.
19. Links to the second of two headings with the same name went to the first.
20. VS Code themes with comments, empty values or short colours were refused. A theme imported again went back to its old version at the next start.
21. The sidebar, the Open in button and the theme cards could not be used with VoiceOver or the keyboard.
22. The Help menu item did nothing. It opens the README.
23. Open Recent stayed empty, because AppKit only fills one from a nib. PLAUSIBLE: read from AppKit's behaviour, not seen in the running app.

### Files and builds

24. The Quick Look extension listed four undocumented types. Decoded, they were `.md`, `.arl`, `.asp` and `.bar`, so mrkd offered previews for three unrelated types and none for `.mdown` and `.mkd` (#34). It also claimed to own every plain text file.
25. One package followed a moving branch, so two builds of the same commit could differ. All three are pinned.
26. Tests ran only on a release tag. v1.4.0 took five failed tags.
27. A release action with write access was named by a tag that can move. It is pinned to a commit.
28. The README claimed TextKit 2, Xcode 16, a tiered pipeline and Reduce Transparency. None was true.

### Removed as dead

A scroll-ahead controller, a memory budget, a file size router, a launch timer and a theme switch for typography. No code path reached them, or nothing used what they produced.

## What is good, and should be kept

- One renderer for the app and Quick Look.
- The Mermaid boundary: two C functions, every panic caught, the source shown on failure.
- `QuickLookCheck` as a pure function, with a test for each known way macOS gets it wrong.
- Reading position tied to a heading rather than a scroll offset.
- `scripts/mutation-check.py`, which breaks the code and expects a test to fail.

## Gap register

| Gap | Who | Done when |
|---|---|---|
| Features #27, #28, #30 to #33 and the new file types in #34 | the owner picks the order | each issue's own list |
| Finder choosing the preview for `.mdown` and `.mkd` | needs a released app on a real Mac | a preview shows in Finder |
| Installing a signed build from the changed release workflow | the next release | the release job passes |
| Spoken descriptions of diagrams and formulas | the owner decides if it is wanted | VoiceOver reads more than the source |
| `actions/cache` and the other pinned actions get no updates by themselves | executable now, low value | Dependabot, or a yearly look |

## Refuted

- "The Increase Contrast setting is not noticed until restart." It is.
- "The default theme reads the appearance off the main thread." It does not.
- "Render time grows with the square of the document." Measured at 35, 71 and 142 KB: 0.37, 0.80 and 1.81 s of processor time in a debug build, which is close to linear.
