# DOT

<!-- Area: Data formats -->

Pure Standard ML Graphviz DOT format library providing a lexer (`DotLex`),
iterative depth-capped parser (`DotParse`), full DOT syntax AST (`DotAst`),
HTML-like label parser with W3C entity decoding (`DotHtml`), typed attribute
catalog with X11 and ColorBrewer palettes (`DotAttr`), `xdot` drawing operations parser and emitter (`DotXdot`), `Pretty` formatter
(`DotPrint`), and lossless span-preserving CST minimal-diff editor (`DotDoc`).

This library is Rune-only and strictly non-graphical with zero graph or
graphics dependencies; `lib/graph` conversion lives in `lib/dot/graph` and
visual layout and rendering live in `lib/dot/viz`.
