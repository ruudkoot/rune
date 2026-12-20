# S-Expressions

<!-- Area: Data formats -->

Portable deterministic S-expression reader, span-preserving parser, compact
formatter, pretty-printer layout, and lossless IR scalar text codec primitives.

`Sexpr` parses and formats S-expressions (`Atom`, `Str`, `List`) with
configurable line/block comments, optional `[...]` brackets, strict DoS
resource bounds (`maxDepth`, `maxNodes`, `maxStringBytes`), 1-based UTF-8
`SourcePos.span` diagnostics (`parseSpannedWith`), `lib/pretty` rendering
(`toPretty`), and lossless 64-bit-safe scalar encoders (`pushEscapedString`,
`pushInt`, `pushIntInf`, `pushReal`, `decodeReal`).
