# JSON

<!-- Area: Data formats -->

Strict RFC 8259 JSON with opt-in JSONC (`//` and `/* */` comments, trailing
commas) and JSON5 1.0.0 dialects, constant-memory streaming (single-value,
NDJSON, and RFC 7464 JSON Text Sequences), RFC 8785 JCS canonicalization,
`lib/pretty` syntax-annotated layout, validating builders, RFC 6901 JSON
Pointer, atomic RFC 6902 JSON Patch and diff, RFC 7396 Merge Patch, lossless
span-preserving CST minimal-diff updating (`JsonDoc`), and a pure Huet zipper
cursor (`JsonCursor`). RFC 9535 JSONPath is in `lib/json/path`.

NDJSON has two readers. `JsonStream` gives events with their places, in every
dialect, for documents of any size in constant memory. `JsonLines` is for files
of hundreds of megabytes in short lines: it gives a line's value as a tree at
about a fifth of what `Json` takes, reads RFC 8259 alone, and lets a program
that knows how most of its lines are written read those from the text itself.
