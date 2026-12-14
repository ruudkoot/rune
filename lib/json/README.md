# JSON

<!-- Area: Protocols -->

Strict RFC 8259 JSON with opt-in JSONC (`//` and `/* */` comments, trailing
commas) and JSON5 1.0.0 dialects, constant-memory streaming (single-value,
NDJSON, and RFC 7464 JSON Text Sequences), RFC 8785 JCS canonicalization,
`lib/pretty` syntax-annotated layout, validating builders, RFC 6901 JSON
Pointer, atomic RFC 6902 JSON Patch and diff, RFC 7396 Merge Patch, RFC 9535
JSONPath (powered by `lib/regex` RFC 9485 I-Regexp), lossless span-preserving
CST minimal-diff updating (`JsonDoc`), and a pure Huet zipper cursor
(`JsonCursor`).
