# HTML

<!-- Area: XML and Web -->

WHATWG HTML Living Standard reading, DOM inspection, CSS selector matching,
conformance validation, combinator construction, XSS sanitization, and serialization.

`HtmlStream` provides input stream preprocessing, §13.2.3 encoding sniffing with
BOM detection and late `<meta>` restart, and the full 80-state §13.2.5 tokenizer
exposed as pull reader, push decoder, and streaming writer.

`Html` provides the pure immutable equality-admitting DOM tree ADT, the full §13.2.6
and §13.4 WHATWG tree builder (all 23 insertion modes, Adoption Agency Algorithm,
foster parenting, SVG/MathML namespaces, and `<template>` handling), §13.3 serialization,
Wadler-Lindig pretty printing, `html5libTreeFormat`, and strict/coercing XML interop.

`HtmlBuild` provides validated generic and named HTML5 element and attribute combinators,
enforcing child-free void elements and preventing breakout sequences in raw-text elements.

`HtmlCursor` provides a pure Huet zipper cursor over HTML documents and fragments with
document-order axes, inert `<template>` entry/isolation, `<base href>` resolution, and
functional tree edits.

`HtmlSelect` evaluates CSS Selectors Level 3 and Level 4 over HTML trees with ASCII
case-insensitivity and quirks-mode semantics.

`HtmlValidate` performs static HTML Living Standard conformance checking for document
structure, content models, forbidden descendants, duplicate IDs, and obsolete features.

`HtmlSanitize` provides an allowlist XSS sanitizer and policy builder operating directly
on DOM trees with mXSS protection and idempotent serialization.
