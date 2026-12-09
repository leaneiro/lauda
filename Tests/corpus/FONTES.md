# Sources of the corpus

Real Markdown under open licenses, and the edge cases real files have. Every
file in `files/` goes through each reader of a document (decoding, word
count, outline, the editor's highlighting, and the preview's HTML with the
lines its scroll is anchored on) in
`Tests/LaudaTests/CorpusTests.swift`, and the output is compared with the
golden in `golden/<file>/`. A file that broke the app joins this list before
the fix, with the golden recording the right behaviour.

Nothing here comes from anyone's own documents. A file that reproduces a
problem found in a personal document comes in rewritten, with none of its
content.

## Real files

| File | Source | License | What it brings |
|---|---|---|---|
| `homebrew-faq.md` | Homebrew/brew, `docs/FAQ.md`, commit `80d61bb` | BSD-2-Clause (`licenses/homebrew-BSD-2-Clause.txt`) | YAML front matter, kramdown's `{:toc}`, curly quotes and emoji |
| `homebrew-manpage.md` | Homebrew/brew, `docs/Manpage.md`, commit `80d61bb` | BSD-2-Clause (`licenses/homebrew-BSD-2-Clause.txt`) | a long document (140 KB, 5 331 lines, 139 headings), hard breaks with two spaces, code in headings, definition lists |
| `swift-cmark-readme.md` | swiftlang/swift-cmark, `README.md`, commit `924936d` | BSD-2-Clause (`licenses/cmark-gfm-COPYING.txt`) | a project README: the license text in prose, indented shell blocks, links |
| `swift-markdown-block-directives.md` | swiftlang/swift-markdown 0.8.0, `Sources/Markdown/Markdown.docc/Markdown/BlockDirectives.md` | Apache-2.0 (`licenses/swift-markdown-Apache-2.0.txt`) | DocC block directives, which the app shows as text, and a grammar in code |
| `welcome-pt-BR.md` | this repository, `Resources/Welcome/pt-BR.lproj/Welcome.md` | MIT (`LICENSE`) | every feature the guide shows, in Portuguese |
| `welcome-ja.md` | this repository, `Resources/Welcome/ja.lproj/Welcome.md` | MIT (`LICENSE`) | the same in Japanese, where words have no spaces |

## Edge cases written for the corpus

All under this repository's MIT license.

| File | What it brings |
|---|---|
| `empty.md` | no bytes at all |
| `utf8-bom.md` | UTF-8 with a byte order mark before the first heading |
| `utf16le-bom.md` | UTF-16 little endian with a byte order mark, as Windows editors save |
| `utf-16be-bom.md` | UTF-16 big endian with a byte order mark. From the Electron edition's corpus (`test/corpus/encodings`), same author and license |
| `utf-8-bad-byte.md` | UTF-8 accents around one byte UTF-8 never has (0xFF). From the Electron edition's corpus (`test/corpus/encodings`), same author and license |
| `windows-1252.md` | Windows-1252 curly quotes, dashes, an ellipsis and the euro sign, bytes Latin-1 reads as control characters |
| `latin1.md` | ISO-8859-1 accents, which the app reads as Windows-1252, read-only |
| `crlf-windows.md` | Windows line endings through headings, lists and a code block |
| `raw-html-blank-lines.md` | HTML blocks a blank line splits: a div, details, a comment, a table |
| `cjk-emoji-combining.md` | Japanese, Chinese and Arabic, emoji sequences, and combining marks after `*`, `<` and `&` |
| `gfm-tables-tasks.md` | aligned tables with a pipe in code, task lists, nested and loose lists, autolinks, a footnote |
| `headings-edge.md` | setext, empty and closed headings, inline HTML and code in headings, headings in a quote and a list, and look-alikes that are not headings |
| `unsafe-html-and-links.md` | scripts, event handlers, frames, `javascript:` and `data:` links, element names that are page methods |
| `unclosed-fence.md` | fences of tildes and of four backticks around a fence of three, a double-backtick code span, a fence left open to the end |
| `canção de ninar 🎵.md` | accent, space and emoji in the file name. The words are a traditional Brazilian lullaby, in the public domain |
