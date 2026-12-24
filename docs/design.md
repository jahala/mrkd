# Design

The document is the interface. Everything else stays out of the way until it is needed.

## Surfaces

| Surface | For | What it has to do |
|---|---|---|
| Document window | someone reading a file an agent or editor is writing | keep their place while the file changes |
| Quick Look preview | someone looking through files in Finder | look the same as the window, at once |
| Settings | someone setting mrkd up once | show the state of each thing and one button to change it |
| `mrkd` command | someone in a terminal | open the file and get out of the way |

## Principles

1. **Reading position is sacred.** A reload, a zoom, a theme change or a resize keeps the reader where they were.
2. **The theme reaches everything.** Diagrams, formulas, the find bar and the sidebar take their colours from the document's theme. No colour is written in a view.
3. **Failure is readable.** A broken diagram shows its source, a missing image its description, an unreadable file a sentence saying why.
4. **A change is shown, briefly.** Changed blocks get a mark that fades. If everything changed, nothing is marked.
5. **Settings are rows.** A label, the current state, one button. No paragraphs.
6. **It behaves like a Mac app.** Standard menus and shortcuts, system controls, native text selection.
7. **Everything works without a mouse and with VoiceOver.** A control that can be clicked can be reached with Tab and has a name.

## Known gaps

- Mermaid diagrams and formulas have no spoken description beyond their source.
- Quick Look cannot show images stored beside the file. macOS does not let a preview read them.
- There is no setting for tabs, no word count and no contents search. See `roadmap.md`.
