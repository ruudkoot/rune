# Roadmap: HTML Living Standard (`lib/html`), WHATWG Encodings (`lib/encoding`), and HTML5 Named Character References (`lib/entities`)

XML Part 1 ([xml.md](xml.md), `c721e789cb`), XML Part 2 ([xml-part2.md](xml-part2.md),
`0b21e11455`), and SVG / CSS ([svg.md](svg.md), `68a43e2e9b`) gave Rune a full
XML 1.0/1.1, Namespaces, Infoset, XDM/XPath/XQuery/XSLT/XSD/XProc, CSS Level 3/4,
and SVG 1.1/2 stack alongside reusable `lib/encoding`, `lib/uri`, `lib/entities`,
and `lib/pretty` libraries. Rune has `lib/markdown` emitting raw HTML strings,
but no HTML parser, DOM tree, combinator builder, conformance validator, or
sanitizer of its own.

This roadmap plans **`lib/html`**—a pure Standard ML '97 library implementing
the **WHATWG HTML Living Standard** (https://html.spec.whatwg.org/multipage/)
for reading, inspecting, querying, validating, sanitizing, constructing, and
serializing HTML documents—together with two **non-breaking, backwards-compatible
companion extensions** to `lib/encoding` and `lib/entities`:

- **Full WHATWG Encoding Standard in `lib/encoding` (`WhatwgEncoding`):** A
  new demand-loaded `WhatwgEncoding` module alongside the unchanged `Encoding`
  module, implementing all **40 WHATWG Encoding Standard entries** (UTF-8, all
  28 legacy single-byte encodings, all 7 legacy multi-byte CJK encodings—`GBK`,
  `gb18030`, `Big5`, `EUC-JP`, `ISO-2022-JP`, `Shift_JIS`, `EUC-KR`—plus
  `UTF-16BE`, `UTF-16LE`, `x-user-defined`, and `replacement`), exact WHATWG
  label lookup (~215 official labels), streaming decoding with BOM sniffing, and
  encoding. Existing `Encoding` callers (`lib/xml`, `lib/xdm`, `lib/xinclude`,
  `lib/xproc`, `lib/opentype`) remain untouched and never load the CJK tables.
- **WHATWG §13.5 Named Character References in `lib/entities`:** Non-breaking,
  Basis-only, 6-host-portable extension adding the **106 legacy semicolon-less**
  HTML character references and longest-prefix matching across all **2,231**
  HTML5 named character references (exact parity with WHATWG `entities.json`
  verified against `tools/generate/data/xml-entities-v1.tsv`), preserving
  `lib/xml` and `lib/markdown` unchanged across all six SML hosts.
- **Full WHATWG HTML Living Standard §13 Parsing (`HtmlStream`, `Html`):**
  - Input-stream preprocessing (§13.2.3.5) and full **§13.2.3 encoding
    sniffing** (BOM check, 1024-byte `<meta charset>` / `http-equiv` prescan,
    late-`<meta>` restart on tentative confidence, and WHATWG label mapping).
  - Complete **§13.2.5 tokenizer** (all 80 states, named & numeric character
    references with Windows-1252 C1 remapping, raw spec mode + lightweight
    context-tracking mode for bounded-memory streaming extraction) exposed as a
    pull reader, pure incremental `push_decoder`, and symmetric bounded-memory
    streaming `writer`.
  - Complete **§13.2.6 tree construction** (all 21 insertion modes, stack of
    open elements, list of active formatting elements with Noah's Ark clause,
    Adoption Agency Algorithm, foster parenting, foreign SVG and MathML
    namespaces with tag/attribute case adjustments and integration points,
    inert `<template>` document fragments, `NoQuirks` / `LimitedQuirks` /
    `Quirks` modes, and **§13.4 HTML fragment parsing**), collecting all
    canonical **§13.2.2 kebab-case parse error codes** with exact spans plus
    configurable DoS resource limits (`HtmlConfig.limits`) and opt-in
    `withStrictErrors`.
- **Pure Immutable DOM ADT, Serialization, Pretty Printing, and XML Interop (`Html`):**
  Equality-admitting `Html.document` / `Html.element` / `Html.node` ADT
  preserving exact document-level comment/doctype ordering and inert `<template>`
  fragments; exact **§13.3 serialization** (`toString` / `write` / `writeFragment`
  / `writeTo`) with opt-in authoring toggles; whitespace-safe `lib/pretty` layout
  (`toDoc` / `pretty`) with syntax-highlighting `role` annotations; `html5lib`
  tree-format serialization for conformance testing; and both strict `toXml`
  and coercing `toXmlCoerce` + `fromXml` bridging directly into `lib/xml`,
  `lib/xdm`, `lib/xpath`, `lib/xslt`, and `lib/xquery`.
- **Ergonomic Document Construction Combinators (`HtmlBuild`):** Validating
  generic combinators (`el`, `voidEl`, `template`, `svgEl`, `mathEl`, `attr`,
  `boolAttr`, `dataAttr`, `ariaAttr`, `txt`, `comment`, `scriptText`,
  `styleText`, `rawHtml`, `frag`, `doc`) plus named HTML5 element and attribute
  combinators (`div`, `p`, `a`, `img`, `input`, `table`, `cls`, `id`, `href`,
  …) where void elements accept no children and comments/raw-text elements are
  checked against breakout sequences.
- **Pure Functional Zipper & HTML-Aware CSS Selectors (`HtmlCursor`, `HtmlSelect`):**
  Huet zipper over `Html.document` / `Html.element` / `<template>` fragments
  with O(1) local navigation, all XPath axes, inherited `lang`/`dir`/`<base href>`
  resolution, `findById`, and pure functional edits; paired with `HtmlSelect`
  evaluating `CssSelect.selector_list` (`lib/css` untouched) under HTML and
  quirks-mode selector semantics.
- **Static Conformance Validation (`HtmlValidate`) & Allowlist XSS Sanitization
  (`HtmlSanitize`):** Comprehensive HTML Living Standard validator (structure,
  §3.2/§4 content models including transparent inheritance and forbidden
  descendants, attributes/enums, duplicate IDs, §16 obsolete tags/attributes,
  and §2.3 microsyntaxes) and WICG Sanitizer API / Ammonia-inspired allowlist
  sanitizer with composable policies.
- **Verification & Examples:** Fast offline unit, property (`lib/test/property`),
  security/mXSS, and curated WHATWG regression suites in `tests/lib/{encoding,entities,html}/`
  under `make test-lib` / `make check`; pure-SML external `html5lib-tests`
  conformance runner (`tests/runner/html5libconf.sml`); Python `html5lib`
  differential tests; bounded-memory streaming proof (`html-stream-bound.sml`);
  and four `RuneOnly` example programs under `examples/html/`.

Written on 2026-12-10 in the `grill_me_create_a` worktree following an interactive
design interview covering `D1`–`D13`. Implementation progress will be tracked
in `## Status` below once the roadmap is approved.

What it rests on:

- **The codebase.** Inspection of `lib/xml/*`, `lib/encoding/*`, `lib/entities/*`,
  `lib/uri/uri_sig.sml`, `lib/css/*`, `lib/svg/*`, `lib/markdown/*`,
  `tools/generate/data/xml-entities-v1.tsv`, `tests/runner/tools.sml`,
  `tests/runner/libhosts.sml`, `tests/runner/exampleprojects.sml`,
  `docs/plans/lib/xml.md`, `docs/plans/lib/svg.md`, `docs/plans/lib/plot.md`,
  and `docs/lib/README.md` (*Where we are*).
- **The specifications.** WHATWG HTML Living Standard (§2.3 microsyntaxes,
  §3.2 content models, §4 elements, §13 HTML syntax, §16 obsolete features),
  WHATWG Encoding Standard (all 40 encodings, labels, BOM sniffing, streaming
  decoders/encoders), W3C Selectors Level 4 & HTML §4.16.3 selector matching,
  and WICG HTML Sanitizer API (*What the specifications say*).
- **The literature and existing implementations.** Servo's `html5ever` (Rust),
  Python `html5lib`, Go `golang.org/x/net/html`, Lexbor / Gumbo (C),
  OCaml `Markup.ml` / `Lambda Soup`, Rust `ammonia` (XSS sanitization),
  Nu HTML Checker (`v.Nu`), and Huet's zipper (*What the literature and
  implementations do*).

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`docs/plans/lib/html.md`) | none | complete |
| M1 | `lib/entities` HTML5 §13.5 extension (106 legacy references + longest-prefix lookup; 6-host portable) | M0 | complete |
| M2 | `lib/encoding` `WhatwgEncoding` module (all 40 WHATWG encodings, single-byte + CJK tables, labels, streaming codecs) | M0 | complete |
| M3 | `lib/html` core foundations: `HtmlPos`, `HtmlConfig`, input preprocessing, §13.2.3 encoding sniffing, and §13.2.5 streaming `HtmlStream` tokenizer + writer | M1, M2 | complete |
| M4 | `lib/html` DOM ADT (`Html`) and full §13.2.6 / §13.4 WHATWG tree builder (21 insertion modes, Adoption Agency, foster parenting, SVG/MathML, `<template>`, quirks, all §13.2.2 parse errors) | M3 | complete |
| M5 | `Html` §13.3 serializer, `lib/pretty` layout, `html5libTreeFormat`, and `toXml` / `toXmlCoerce` / `fromXml` interop | M4 | complete |
| M6 | `HtmlBuild` generic + named HTML5 combinators and `HtmlCursor` pure Huet zipper | M4, M5 | complete |
| M7 | `HtmlSelect` HTML & quirks-mode CSS selector matcher over `CssSelect` and `HtmlCursor` | M6 | complete |
| M8 | `HtmlValidate` comprehensive HTML Living Standard conformance checker | M6 | complete |
| M9 | `HtmlSanitize` allowlist XSS cleaner with composable policy builder | M5, M6 | complete |
| M10 | Conformance harness (`html5libconf.sml`), Python `html5lib` differential oracle, bounded-memory streaming test (`html-stream-bound.sml`), property laws, and `examples/html/*` | M3–M9 | complete |
| M11 | `runedoc` pages (`make docs`), `AGENTS.md` `RuneOnly` policy update, `tests/runner/` wiring, `make test-lib-hosts` (`lib/entities`), and `make check` | M10 | complete |

`M1` and `M2` have no mutual dependencies and can proceed in parallel. Once `M6`
lands, `M7`, `M8`, and `M9` are mutually independent and can proceed in parallel.

## The request, and design refinements

The owner requested:

> create a lib/html based on the html living standard
> (https://html.spec.whatwg.org/multipage/) similar to lib/xml (read, create)

Key architectural refinements settled during the design interview (`D1`–`D13`):

1. **Dedicated HTML DOM ADT rather than reusing `Xml.document` (`D2`).**
   HTML5 trees differ fundamentally from XML 1.0 Infoset trees: HTML has
   quirks modes (`NoQuirks | LimitedQuirks | Quirks`), inert `<template>`
   document fragments, document-level comment interleaving before and after
   `<!DOCTYPE>`, no processing instructions, and names/characters that are
   illegal in strict XML 1.0 (e.g., attribute names containing `"` or `/`,
   comments containing `--`, U+000C form feed). Keeping `Html.document`
   separate while offering both strict `toXml` and coercing `toXmlCoerce` plus
   `fromXml` gives 100% WHATWG fidelity *and* seamless interop with `lib/xml`,
   `lib/xdm`, `lib/xpath`, `lib/xslt`, and `lib/xquery`.
2. **Tokenizer streaming vs. tree-construction buffering (`D3`).**
   Unlike XML's context-free hierarchy, WHATWG tree construction cannot stream
   balanced element events in bounded memory because the Adoption Agency
   Algorithm, foster parenting, and duplicate `<html>`/`<body>` merging mutate
   already-opened ancestor nodes. `HtmlStream` therefore exposes a strictly
   bounded-memory pull/push **tokenizer** (with both exact spec mode and
   lightweight context tracking for `<script>`/`<style>`/`<textarea>`/`<title>`/
   foreign CDATA) plus a symmetric bounded-memory **streaming writer**, while
   `Html.parse` runs the full WHATWG tree builder over an internal indexed
   mutable arena and freezes the result to an immutable `Html.document`.
3. **Separate `WhatwgEncoding` module in `lib/encoding` (`D4`).**
   The WHATWG Encoding Standard deliberately diverges from strict IANA/XML
   charset mapping (for instance, WHATWG maps `"iso-8859-1"`, `"latin1"`, and
   `"us-ascii"` to `windows-1252` and `"utf-16"` to `UTF-16LE`, whereas XML's
   `Encoding.fromName` must keep strict `Iso8859_1`, 7-bit `Ascii`, and
   big-endian-default `Utf16`). Adding a demand-loaded `WhatwgEncoding` module
   to `lib/encoding` leaves `Encoding` 100% backwards-compatible, keeps all
   existing callers unaffected, and avoids loading CJK index tables unless
   `WhatwgEncoding` is referenced.
4. **Keeping `lib/entities` Basis-only and 6-host portable (`D5`, `D13`).**
   `lib/markdown` depends on `lib/entities` and runs under `LibHosts` across
   all six SML host compilers (`mlton`, `smlnj-legacy`, `smlnj32`, `smlnj-dev`,
   `polyml`, `mlkit`). Extending `lib/entities` with pure Basis-only code for
   the 106 legacy semicolon-less HTML references and longest-prefix lookup
   keeps `lib/markdown` and `lib/xml` completely intact while avoiding any
   duplication of the 2,125-entry W3C/HTML5 entity table.
5. **Acyclic `lib/html -> lib/css` dependency (`D6`).**
   `lib/css` already depends on `lib/xml`, and `lib/svg` sits above both
   `lib/xml` and `lib/css`. Placing `lib/html` above `lib/xml` and `lib/css`
   lets `HtmlSelect` reuse `CssSelect.parse` and `CssSelect.selector_list`
   with zero changes to `lib/css`, while implementing exact HTML & quirks-mode
   selector matching over `HtmlCursor`. A future HTML cascade/layout library
   will sit cleanly above both `lib/html` and `lib/css`.
6. **Rune-only library & example gating (`D13`).**
   Following `lib/plot`, `lib/calendar`, `lib/finance`, `lib/logic`, and
   `lib/realinf`, `lib/html` and `examples/html/*` are `RuneOnly` (built and
   tested on Rune in `make test-lib` / `make check`, omitted from `check-cross`
   and `LibHosts`), while the `lib/entities` extension remains 6-host portable.

## Where we are

Relevant existing libraries and infrastructure verified in the repository:

- **`lib/xml`** (`lib/xml/library.build`): Establishes the API idiom this
  library mirrors: `XmlPos`, `XmlConfig` (abstract config + `with*` updaters +
  `limits`), `XmlStream` (pull reader, incremental `push_decoder`, streaming
  `writer`), `Xml` (immutable equality-admitting ADT, lossless `write`,
  `lib/pretty` `toDoc`/`pretty` with `role` annotations, canonical serializer),
  `XmlBuild` (validating combinators), and `XmlCursor` (pure Huet zipper).
- **`lib/encoding`** (`lib/encoding/encoding_sig.sml`): Currently implements
  12 schemes (`Utf8`, `Utf16/BE/LE`, `Utf32/BE/LE`, `Ascii`, `Iso8859_1`,
  `Iso8859_15`, `Windows1252`, `MacRoman`) with `Strict | Replace` modes, BOM
  sniffing, and streaming decoders. Demand-loaded (`annotate "demand"`), not
  in `rune.plan` or `LibHosts`.
- **`lib/entities`** (`lib/entities/entities_sig.sml`, `entities_data.sml`):
  Basis-only library generated from `tools/generate/data/xml-entities-v1.tsv`.
  Cross-checked against Python's `html.entities.html5`: all 2,125
  semicolon-terminated `HtmlMathMl` entries match WHATWG `entities.json`
  byte-for-byte with zero discrepancies; only the 106 legacy semicolon-less
  entries and longest-prefix matching are missing. Tested on all 6 SML hosts
  via `markdown.spec` in `tests/runner/libhosts.sml`.
- **`lib/css`** (`lib/css/css_select_sig.sml`): Exposes pure Selectors Level 3
  & Level 4 AST (`CssSelect.selector_list`, `complex_selector`,
  `simple_selector`, `pseudo_class`, `attr_op`, `attr_case`, `specificity`,
  `parse`, `toString`, `specificityOf`). Requires `collections unicode uri
  pretty color xml`.
- **`lib/uri`** (`lib/uri/uri_sig.sml`): RFC 3986 / RFC 3987 parsing,
  validation, and §5.2 relative resolution (`Uri.resolve`), usable directly
  for `<base href>` resolution in `HtmlCursor` and URL checks in
  `HtmlValidate` / `HtmlSanitize`.
- **`lib/pretty`**, **`lib/unicode`**, **`lib/collections`**: Existing pure
  foundations for Wadler–Lindig layout, strict UTF-8 / ASCII utilities, and
  persistent maps/sets.
- **`lib/markdown`**: Emits raw HTML strings (`Markdown.toHtml`) and is tested
  on all 6 SML hosts (`LibHosts`); left untouched and decoupled from `lib/html`.
- **Host test environment**: `python3` with `html5lib`, `lxml`, `bs4`, and
  `html.parser` is installed on the development machine, allowing immediate
  differential testing against Python's reference `html5lib` implementation.
- **Test runner wiring**: `tests/runner/tools.sml` (`exampleLibraries`,
  `replLibs`, bounded-stream check hook matching `xml/@stream-bound`),
  `tests/runner/exampleprojects.sml` (`RuneOnly` gate), and `docs/lib/README.md`
  (`## XML and Web` section).

## What the specifications say

### 1. WHATWG Encoding Standard

The WHATWG Encoding Standard (https://encoding.spec.whatwg.org/) defines:

- **40 canonical encodings** across 6 groups:
  1. `UTF-8` (1)
  2. Legacy single-byte (28): `IBM866`, `ISO-8859-2`, `ISO-8859-3`,
     `ISO-8859-4`, `ISO-8859-5`, `ISO-8859-6`, `ISO-8859-7`, `ISO-8859-8`,
     `ISO-8859-8-I`, `ISO-8859-10`, `ISO-8859-13`, `ISO-8859-14`, `ISO-8859-15`,
     `ISO-8859-16`, `KOI8-R`, `KOI8-U`, `macintosh`, `windows-874`,
     `windows-1250`, `windows-1251`, `windows-1252`, `windows-1253`,
     `windows-1254`, `windows-1255`, `windows-1256`, `windows-1257`,
     `windows-1258`, `x-mac-cyrillic`
  3. Legacy multi-byte Chinese (3): `GBK`, `gb18030` (shared decoder, distinct
     encoder ranges), `Big5` (including the 4 two-codepoint index pointers
     `1133`, `1135`, `1164`, `1166`)
  4. Legacy multi-byte Japanese (3): `EUC-JP` (JIS X 0208 + JIS X 0212 +
     half-width katakana `0x8E`), `ISO-2022-JP` (6-state stateful escape
     decoder/encoder), `Shift_JIS`
  5. Legacy multi-byte Korean (1): `EUC-KR`
  6. Legacy miscellaneous (4): `replacement` (always emits a single U+FFFD and
     finishes on any non-empty input, mapping dangerous encodings like
     `iso-2022-kr`, `hz-gb-2312`, `utf-7`), `UTF-16BE`, `UTF-16LE`,
     `x-user-defined` (`0x80..0xFF` → `U+F780..U+F7FF`)
- **Label resolution (§4.2):** Trim leading and trailing ASCII whitespace
  (`0x09`, `0x0A`, `0x0C`, `0x0D`, `0x20`), ASCII-lowercase, and look up in
  the exact ~215-entry label table (where `"iso-8859-1"`, `"latin1"`,
  `"us-ascii"` → `windows-1252`; `"utf-16"` → `UTF-16LE`; `"gb2312"` → `GBK`).
- **Error recovery & byte prepending:** Multi-byte decoders must prepend
  unconsumed ASCII trailing bytes back into the stream on an invalid lead/trail
  pair (preventing ASCII `<`, `>`, `"` swallowing attacks that historically
  caused XSS in Shift_JIS/GBK parsers!).
- **BOM sniffing (§6):** `EF BB BF` → `UTF-8`, `FE FF` → `UTF-16BE`, `FF FE` →
  `UTF-16LE` (note: UTF-32 BOMs are *not* part of WHATWG Encoding).

### 2. WHATWG HTML Living Standard §13 (The HTML Syntax)

- **§13.2.3 Determining the character encoding:**
  1. BOM check (`certain` confidence: UTF-8, UTF-16BE, UTF-16LE).
  2. Explicit transport encoding (`certain` confidence if provided in `HtmlConfig`).
  3. Prescan the first 1,024 bytes (skipping comments, tags, `<script>`/`<style>`
     end markers, scanning `<meta>` attributes with exact §13.2.3.2 attribute
     scanner for `charset="..."` or `http-equiv="content-type"` + `content`
     extracting `charset=...`; UTF-16 labels found in `<meta>` map to UTF-8
     per spec; `x-user-defined` maps to `windows-1252` in prescan).
  4. Fallback encoding (`UTF-8` by default, configurable via `HtmlConfig`,
     `tentative` confidence).
  5. **Changing the encoding while parsing (§13.2.3.4):** When tree
     construction encounters a `<meta charset>` or `<meta http-equiv>` under
     `tentative` confidence specifying an ASCII-compatible encoding different
     from the current encoding, switch (mapping UTF-16 to UTF-8) and, if any
     non-ASCII byte has already been processed, restart parsing from byte 0
     with `certain` confidence.
- **§13.2.3.5 Preprocessing the input stream:** Normalize `CR LF` and lone `CR`
  to `LF` (`U+000A`); emit canonical parse errors for surrogates, noncharacters,
  and disallowed C0/C1 control characters without aborting.
- **§13.2.5 Tokenization (80 states):**
  - Data, RCDATA, RAWTEXT, Script data (including double-escaped states for
    `<!-- <script> ... </script> -->`), PLAINTEXT.
  - Tag open, end tag open, tag name, self-closing start tag, bogus comment,
    markup declaration open, comment states (including `--!>` abrupt close),
    DOCTYPE states (name, PUBLIC/SYSTEM identifiers, force-quirks), CDATA
    section (permitted only when adjusted current node is in SVG or MathML
    namespace!).
  - Character references: named references (§13.5, longest-prefix over all
    2,231 entries, semicolon-less attribute-value boundary rule checking next
    char is not `=` or ASCII alphanumeric), decimal & hex numeric references
    (remapping `0x00` → `U+FFFD`, `0x80..0x9F` via exact Windows-1252 C1 table,
    surrogates & `> 0x10FFFF` → `U+FFFD`, emitting exact parse error codes).
  - Duplicate attributes on a start tag: first value wins, later duplicates are
    dropped with `duplicate-attribute` parse error.
- **§13.2.6 Tree Construction (21 insertion modes):**
  - Modes: `Initial`, `BeforeHtml`, `BeforeHead`, `InHead`, `InHeadNoscript`,
    `AfterHead`, `InBody`, `Text`, `InTable`, `InTableText`, `InCaption`,
    `InColumnGroup`, `InTableBody`, `InRow`, `InCell`, `InTemplate`,
    `AfterBody`, `InFrameset`, `AfterFrameset`, `AfterAfterBody`,
    `AfterAfterFrameset`. (The standard removed "in select" and "in select in
    table" for customizable `<select>`; tree construction drives the tokenizer
    and parses foreign content and late `<meta>` encoding changes as
    [html-tokenizer.md](html-tokenizer.md) describes.)
  - **Quirks detection (§13.2.6.4.1):** Exact PUBLIC/SYSTEM prefix & exact
    identifier tables setting `NoQuirks`, `LimitedQuirks`, or `Quirks`.
  - **Active Formatting Elements & Adoption Agency Algorithm (§13.2.6.4.7):**
    Scope markers (`applet`, `object`, `marquee`, `template`, `td`, `th`,
    `caption`), Noah's Ark clause (at most 3 identical formatting entries after
    the last marker), outer loop bounded at 8 iterations, inner loop bounded at
    3 iterations, bookmark tracking, furthest block reparenting, and node
    cloning.
  - **Foster parenting (§13.2.6.1):** Content inserted into `table`/`tbody`/
    `tfoot`/`thead`/`tr` is redirected before the last `table` (or into
    `<template>` if `<template>` is higher on the stack).
  - **Foreign content (§13.2.6.5):** Entering `<svg>` or `<math>`, HTML
    integration points (`math` `<annotation-xml>` with `encoding="text/html"`
    or `"application/xhtml+xml"`, SVG `<foreignObject>`, `<desc>`, `<title>`),
    MathML text integration points (`mi`, `mo`, `mn`, `ms`, `mtext`), exact
    SVG tag-name case adjustment table (40 entries), SVG attribute-name case
    adjustment table (67 entries), MathML `definitionurl` → `definitionURL`,
    foreign attribute namespace adjustment (`xlink:*`, `xml:*`, `xmlns`,
    `xmlns:*`), and breakout tags (`b`, `big`, `blockquote`, `body`, `br`, …).
  - **`<template>` handling:** Stack of template insertion modes; children
    attach to `<template>`'s inert `templateContent` fragment rather than
    `children`.
  - **Scripting flag:** Controls `<noscript>` in `<head>` and `<body>`
    (`scripting = false` parses HTML inside `<noscript>`; `scripting = true`
    switches tokenizer to RAWTEXT).
  - **§13.4 Fragment parsing algorithm:** Given a context element `(ns, tag)`,
    initializes tokenizer state (`title`/`textarea` → RCDATA, `style`/`xmp`/
    `iframe`/`noembed`/`noframes` → RAWTEXT, `script` → ScriptData, `noscript`
    → RAWTEXT if scripting else Data, `plaintext` → PLAINTEXT), pushes a root
    `<html>` with context-derived insertion mode, and extracts children of the
    synthetic root.
- **§13.3 Serializing HTML fragments:**
  - Void elements (`area`, `base`, `basefont`, `bgsound`, `br`, `col`, `embed`,
    `frame`, `hr`, `img`, `input`, `keygen`, `link`, `meta`, `param`, `source`,
    `track`, `wbr`): start tag only, no closing tag.
  - Raw text parents (`style`, `script`, `xmp`, `iframe`, `noembed`,
    `noframes`, `plaintext`, and `noscript` when scripting enabled): literal
    unescaped text.
  - Escaping: text escapes `&`, `U+00A0` (`&nbsp;`), `<`, `>`; attribute values
    escape `&`, `U+00A0` (`&nbsp;`), `"`.
  - Attribute prefix serialization for `xml:*`, `xmlns:*`, `xlink:*`.
  - `<template>` serializes its `templateContent` between `<template>` and
    `</template>`.

### 3. Content Models (§3.2.5 / §4), Obsolete Features (§16), Microsyntaxes (§2.3), Selectors (§4.16.3), and Sanitization

- **Content models (`HtmlValidate`):** Category membership (`Metadata`, `Flow`,
  `Sectioning`, `Heading`, `Phrasing`, `Embedded`, `Interactive`,
  `ScriptSupporting`), transparent elements inheriting their nearest
  non-transparent ancestor's content model (`<a>`, `<ins>`, `<del>`, `<map>`,
  `<object>`, `<audio>`, `<video>`, `<canvas>`, `<slot>`, `<noscript>`),
  forbidden ancestor/descendant rules, required child/parent rules, global and
  element-specific attributes, enumerated keywords, unique IDs per document or
  `<template>` scope, §16 obsolete tags and attributes, and §2.3 microsyntaxes.
- **HTML Selectors (`HtmlSelect`):** Per HTML §4.16.3 and Selectors Level 4,
  HTML elements match type selectors ASCII case-insensitively while SVG/MathML
  elements match case-sensitively; attribute names match ASCII
  case-insensitively on HTML elements; the 61 HTML §4.16.3 case-insensitive
  attribute names (`type`, `dir`, `rel`, `method`, `scope`, `target`, …) match
  values ASCII case-insensitively unless explicit `s` modifier is specified;
  quirks mode makes `.class` and `#id` ASCII case-insensitive.
- **XSS Sanitization (`HtmlSanitize`):** Operates strictly on the parsed DOM
  tree (never regex on strings!), drops dangerous subtrees (`script`, `style`,
  `iframe`, `object`, `embed`, `applet`, `base`, `meta`, `link`, `template`,
  `svg`, `math`) and comments by default, strips `on*` and `style` attributes,
  validates URL schemes after stripping ASCII C0 controls and whitespace,
  unwraps non-allowlisted benign elements while keeping safe text/children, and
  re-serializes through §13.3 for mXSS safety.

## What the literature and implementations do

- **Servo's `html5ever` (Rust)** demonstrated that separating a clean
  state-machine tokenizer from a `TreeSink`-backed tree builder using indexed
  node handles avoids cyclic parent pointers and passes 100% of `html5lib-tests`.
  In SML '97, an internal mutable arena (growable arrays of mutable node
  records during parsing, frozen to an immutable algebraic `Html.document` at
  `finish`) gives O(1) parent/child reparenting for Adoption Agency and foster
  parenting while exposing a 100% pure, equality-admitting public ADT.
- **Python `html5lib`** is the canonical reference parser for `html5lib-tests`
  and defines the exact `#document` tree-dump format used across browsers and
  parsers; having it pre-installed on this host enables automated differential
  fuzzing across random malformed inputs.
- **OCaml `Markup.ml` / Rust `ammonia` / WICG Sanitizer API** establish the
  principle that HTML sanitization must parse to a DOM, apply an allowlist
  (distinguishing *drop subtree* for `<script>`/`<style>`/`<svg>`/`<math>` from
  *unwrap* for unknown benign wrappers), normalize URLs against control-char
  bypass, and serialize with the spec serializer.
- **W3C Nu HTML Checker (`v.Nu`)** separates parse errors (§13.2.2) from
  tree-level conformance errors (content models, forbidden descendants,
  microsyntaxes, obsolete features)—the exact clean split between
  `Html.parseWithErrors` and `HtmlValidate.validate`.

## Architecture and public interfaces

### Dependency DAG

```
lib/unicode  lib/collections  lib/pretty  lib/uri
     │              │             │          │
     ├──► lib/encoding (+ WhatwgEncoding, demand-loaded)
     │         │
lib/entities (+ HTML5 §13.5, Basis-only, 6-host portable)
     │         │
     └──► lib/xml ──► lib/css (untouched)
               │         │
               └────► lib/html (RuneOnly)
```

- Zero cycles; `lib/unicode`, `lib/markdown`, `lib/xml`, `lib/css`, `rune.plan`,
  `runedoc.plan`, `runeopt.plan`, `runeisa.plan`, and `tests/runner/libhosts.sml`
  remain untouched (except `lib/entities`, which stays Basis-only and 6-host
  portable so `markdown.spec` in `LibHosts` continues passing on all 6 hosts).

### File layout

#### 1. `lib/entities/` (non-breaking, 6-host portable, Basis-only)

| File | Role |
|---|---|
| `entities_data.sml` | Unchanged 2,125+ W3C entity table |
| `entities_html.sml` | New: 106 legacy semicolon-less HTML5 names + longest-prefix binary search over `EntitiesData` |
| `entities_sig.sml` | Extended `ENTITIES` with `html_match`, `lookupHtmlLegacy`, `matchHtmlPrefix`, `htmlLegacyEntries` |
| `entities.sml` | Delegates new HTML5 §13.5 functions to `EntitiesHtml` |
| `library.build` | Adds `entities_html.sml` inside `annotate "demand"` |

#### 2. `lib/encoding/` (non-breaking, demand-loaded `WhatwgEncoding`)

| File | Role |
|---|---|
| `encoding_sig.sml`, `encoding.sml` | Unchanged (`Encoding` keeps strict XML/IANA semantics) |
| `whatwg_single_byte_data.sml` | New: 28 WHATWG single-byte 128-entry code-point tables |
| `whatwg_cjk_data.sml` | New: compact packed WHATWG index tables (`gb18030` + ranges, `big5`, `jis0208`, `jis0212`, `euc-kr`, `iso-2022-jp-katakana`) |
| `whatwg_encoding_sig.sml` | New: `signature WHATWG_ENCODING` |
| `whatwg_encoding.sml` | New: `structure WhatwgEncoding :> WHATWG_ENCODING` (all 40 encodings, labels, BOM, streaming decode/encode) |
| `library.build` | Exports `structure WhatwgEncoding, signature WHATWG_ENCODING` alongside `Encoding`; adds new files under `annotate "demand"` |

#### 3. `lib/html/` (new library, `Area: XML and Web`, `RuneOnly`)

```
requires collections unicode encoding uri entities pretty xml css end
exports (structure HtmlPos, signature HTML_POS,
         structure HtmlConfig, signature HTML_CONFIG,
         structure HtmlStream, signature HTML_STREAM,
         structure Html, signature HTML,
         structure HtmlBuild, signature HTML_BUILD,
         structure HtmlCursor, signature HTML_CURSOR,
         structure HtmlSelect, signature HTML_SELECT,
         structure HtmlValidate, signature HTML_VALIDATE,
         structure HtmlSanitize, signature HTML_SANITIZE)
```

| File | Exported? | Role |
|---|---|---|
| `README.md` | doc | Library overview (`<!-- Area: XML and Web -->`) |
| `library.build` | build | Demand-loaded library descriptor |
| `html_pos_sig.sml`, `html_pos.sml` | `HtmlPos` | Positions, spans, §13.2.2 error codes, `HtmlError` |
| `html_config_sig.sml`, `html_config.sml` | `HtmlConfig` | Abstract parser config, `with*` updaters, DoS `limits` |
| `html_tables.sml` | internal | Spec tables: void/rawtext/rcdata/special/formatting/scope tags, SVG/MathML case maps, HTML §4.16.3 attr table, content-model tables |
| `html_encoding.sml` | internal | HTML §13.2.3 encoding sniffing (BOM, 1024-byte `<meta>` prescan, late-`<meta>` detection) |
| `html_input.sml` | internal | Streaming UTF-8/byte input preprocessor (CR/CRLF→LF, surrogate/control/nonchar diagnostics, byte/line/col tracking) |
| `html_stream_sig.sml`, `html_stream.sml` | `HtmlStream` | Full §13.2.5 80-state pull & push tokenizer (raw + context-tracked modes) and bounded-memory streaming writer |
| `html_tokenizer.sml` | internal | `HtmlTokenizer`: the tokenizer `HtmlStream` wraps, plus `drive`, the synchronous sink tree construction steers ([html-tokenizer.md](html-tokenizer.md)) |
| `html_sig.sml` | `HTML` | DOM ADT, parsing, serialization, `Pretty`, `html5libTreeFormat`, `toXml`/`toXmlCoerce`/`fromXml` |
| `html_tree.sml` | internal | Arena-backed §13.2.6 / §13.4 tree builder (21 modes, drives `HtmlTokenizer`, Adoption Agency, foster parenting, foreign content, `<template>`, `selectedcontent`, re-parse on a late `<meta>`, freeze) |
| `html.sml` | `Html` | Top-level parsing, DOM helpers, §13.3 serializer, `Pretty` renderer, `html5lib` dump, XML bridge |
| `html_build_sig.sml`, `html_build.sml` | `HtmlBuild` | Validated generic + named HTML5 element & attribute combinators |
| `html_cursor_sig.sml`, `html_cursor.sml` | `HtmlCursor` | Pure Huet zipper over `Html.document`, `Html.element`, and `<template>` fragments |
| `html_select_sig.sml`, `html_select.sml` | `HtmlSelect` | HTML & quirks-mode CSS Selectors Level 3/4 matching over `CssSelect` and `HtmlCursor` |
| `html_validate_sig.sml`, `html_validate.sml` | `HtmlValidate` | Comprehensive HTML Living Standard static conformance validator |
| `html_sanitize_sig.sml`, `html_sanitize.sml` | `HtmlSanitize` | Allowlist XSS sanitizer and composable policy builder |

---

### Proposed Public Signatures (SML '97)

*(Note: All signatures avoid `withtype` inside `sig ... end`, keep all exported
names ASCII, and will carry full `docs/doc-comments.md` comments and tested
`Example:` claims on implementation.)*

#### A. Addition to `signature ENTITIES` (`lib/entities/entities_sig.sml`)

```sml
  (* Result of matching an HTML5 named character reference after `&`. *)
  type html_match = {
    name : string,       (* matched reference name, without `&` or `;` *)
    value : string,      (* UTF-8 replacement string (1 or 2 scalar values) *)
    consumed : int,      (* byte length consumed after `&`, including `;` if terminated *)
    terminated : bool    (* true iff matched with a trailing `;` *)
  }

  (* `lookupHtmlLegacy name` is the UTF-8 string of legacy semicolon-less HTML5
     character reference `name` (one of the 106 entries permitted without `;`),
     or `NONE` if `name` requires a semicolon or is unknown. *)
  val lookupHtmlLegacy : string -> string option

  (* All 106 legacy semicolon-less `(name, utf8Value)` pairs, sorted by `name`. *)
  val htmlLegacyEntries : (string * string) vector

  (* `matchHtmlPrefix (s, offset)` finds the longest WHATWG HTML §13.5 named
     character reference matching `s` starting at byte index `offset`
     (immediately after `&`), checking all 2,231 entries (2,125 semicolon-
     terminated and 106 legacy semicolon-less). *)
  val matchHtmlPrefix : string * int -> html_match option
```

#### B. `signature WHATWG_ENCODING` (`lib/encoding/whatwg_encoding_sig.sml`)

```sml
signature WHATWG_ENCODING =
sig
  (* All 40 encodings defined by the WHATWG Encoding Standard. *)
  datatype encoding =
      Utf8
    | Ibm866
    | Iso8859_2 | Iso8859_3 | Iso8859_4 | Iso8859_5 | Iso8859_6
    | Iso8859_7 | Iso8859_8 | Iso8859_8I | Iso8859_10 | Iso8859_13
    | Iso8859_14 | Iso8859_15 | Iso8859_16
    | Koi8R | Koi8U | Macintosh
    | Windows874
    | Windows1250 | Windows1251 | Windows1252 | Windows1253 | Windows1254
    | Windows1255 | Windows1256 | Windows1257 | Windows1258
    | XMacCyrillic
    | Gbk | Gb18030 | Big5
    | EucJp | Iso2022Jp | ShiftJis
    | EucKr
    | Replacement | Utf16BE | Utf16LE | XUserDefined

  datatype error_mode = Replace | Fatal
  datatype encode_error_mode = EncodeFatal | EncodeHtmlNumeric

  exception WhatwgEncodingError of {
    offset : int,
    encoding : encoding,
    message : string
  }

  (* WHATWG Encoding Standard §4.2 label lookup (trims ASCII whitespace,
     case-insensitive across all ~215 official labels). *)
  val fromLabel : string -> encoding option

  (* Canonical WHATWG encoding name (e.g., `"UTF-8"`, `"windows-1252"`, `"gb18030"`). *)
  val name : encoding -> string

  (* Whether `enc` is ASCII-compatible (false only for `Utf16BE`, `Utf16LE`,
     `Iso2022Jp`, and `Replacement`). *)
  val isAsciiCompatible : encoding -> bool

  (* BOM sniffing per WHATWG Encoding §6 (UTF-8, UTF-16BE, UTF-16LE only). *)
  val sniffBom : Word8VectorSlice.slice -> (encoding * int) option

  (* Pure immutable streaming decoder. *)
  type decoder

  val decoder : encoding -> decoder                     (* Replace mode *)
  val decoderWith : encoding * error_mode -> decoder
  val decodeChunk : decoder * Word8VectorSlice.slice -> string * decoder
  val finishDecode : decoder -> string

  val decodeBytes : encoding * Word8Vector.vector -> string
  val decodeBytesWith : encoding * error_mode * Word8Vector.vector -> string

  (* WHATWG §6 `decode` (BOM overrides fallback encoding and strips BOM). *)
  val decodeWithBom : encoding * Word8Vector.vector -> encoding * string

  (* Encode UTF-8 string into target encoding (`Utf16BE`/`Utf16LE`/`Replacement`
     are decode-only per WHATWG §4.1 and encode as UTF-8 or raise per mode). *)
  val encodeString : encoding * encode_error_mode * string -> Word8Vector.vector
end
```

#### C. `signature HTML_POS` (`lib/html/html_pos_sig.sml`)

```sml
signature HTML_POS =
sig
  type pos = {byteOffset : int, line : int, column : int}
  type span = {source : string option, startPos : pos, endPos : pos}

  datatype error_category =
      Tokenize
    | TreeBuild
    | Encoding
    | Limit
    | Serialization
    | Validation

  type error = {
    category : error_category,
    code : string,        (* canonical WHATWG §13.2.2 kebab-case code when applicable *)
    message : string,
    span : span
  }

  exception HtmlError of error

  val start : pos
  val formatPos : pos -> string
  val formatError : error -> string
end
```

#### D. `signature HTML_CONFIG` (`lib/html/html_config_sig.sml`)

```sml
signature HTML_CONFIG =
sig
  type limits = {
    maxElementDepth : int option,
    maxTokenBytes : int option,
    maxAttributes : int option,
    maxNodes : int option,
    maxInputBytes : int option,
    maxErrors : int option
  }

  type config

  val default : config
  val defaultLimits : limits
  val unlimited : limits

  val withScripting : bool -> config -> config              (* default: false *)
  val withStrictErrors : bool -> config -> config           (* default: false *)
  val withCollectErrors : bool -> config -> config          (* default: true for *WithErrors *)
  val withEncoding : WhatwgEncoding.encoding option -> config -> config
  val withFallbackEncoding : WhatwgEncoding.encoding -> config -> config (* default: Utf8 *)
  val withAllowMetaEncodingChange : bool -> config -> config (* default: true *)
  val withPreserveComments : bool -> config -> config       (* default: true *)
  val withBaseUri : string option -> config -> config
  val withSourceName : string option -> config -> config
  val withLimits : limits -> config -> config

  val scriptingOf : config -> bool
  val strictErrorsOf : config -> bool
  val collectErrorsOf : config -> bool
  val encodingOf : config -> WhatwgEncoding.encoding option
  val fallbackEncodingOf : config -> WhatwgEncoding.encoding
  val allowMetaEncodingChangeOf : config -> bool
  val preserveCommentsOf : config -> bool
  val baseUriOf : config -> string option
  val sourceNameOf : config -> string option
  val limitsOf : config -> limits
end
```

#### E. `signature HTML_STREAM` (`lib/html/html_stream_sig.sml`)

```sml
signature HTML_STREAM =
sig
  (* Initial tokenizer state (exposes WHATWG §13.2.5 states needed by
     html5lib-tests and fragment tokenizing). *)
  datatype initial_state =
      DataState
    | RcdataState
    | RawtextState
    | ScriptDataState
    | PlaintextState
    | CdataSectionState

  (* Standalone reader context policy: `TrackContext` automatically switches
     for `<script>`, `<style>`, `<textarea>`, `<title>`, `<xmp>`, `<iframe>`,
     `<noembed>`, `<noframes>`, `<plaintext>`, and `<svg>`/`<math>` CDATA;
     `RawSpec` runs the unassisted spec tokenizer from a given state. *)
  datatype token_mode =
      TrackContext
    | RawSpec of {
        initialState : initial_state,
        lastStartTag : string option,
        allowCdata : bool
      }

  type raw_attr = {name : string, value : string}

  datatype token =
      Doctype of {
        name : string option,
        publicId : string option,
        systemId : string option,
        forceQuirks : bool
      }
    | StartTag of {
        name : string,
        attributes : raw_attr list,
        selfClosing : bool
      }
    | EndTag of {
        name : string,
        attributes : raw_attr list,
        selfClosing : bool
      }
    | Comment of string
    | Characters of string
    | Eof

  (* ---- Pull reader ---- *)
  type reader

  val fromString : HtmlConfig.config -> string -> reader
  val fromStringWith : HtmlConfig.config -> token_mode -> string -> reader
  val fromSubstring : HtmlConfig.config -> Substring.substring -> reader
  val fromBytes : HtmlConfig.config -> Word8Vector.vector -> reader
  val fromBinStream : HtmlConfig.config -> BinIO.instream -> reader
  val fromTextStream : HtmlConfig.config -> TextIO.instream -> reader
  val fromChunks : HtmlConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  val next : reader -> (token * HtmlPos.span) option
  val errors : reader -> HtmlPos.error list
  val fold : (token * HtmlPos.span * 'a -> 'a) -> 'a -> reader -> 'a
  val app : (token * HtmlPos.span -> unit) -> reader -> unit

  (* ---- Pure incremental push decoder ---- *)
  type push_decoder

  val pushDecoder : HtmlConfig.config -> push_decoder
  val pushDecoderWith : HtmlConfig.config -> token_mode -> push_decoder
  val feed : push_decoder * Word8VectorSlice.slice -> (token * HtmlPos.span) list * push_decoder
  val finishPush : push_decoder -> (token * HtmlPos.span) list * HtmlPos.error list

  (* ---- Symmetric bounded-memory streaming HTML writer ---- *)
  datatype write_event =
      WriteDoctype of {name : string option, publicId : string option, systemId : string option}
    | WriteStartTag of {name : string, attributes : (string * string) list}
    | WriteVoidTag of {name : string, attributes : (string * string) list}
    | WriteEndTag of string
    | WriteText of string
    | WriteRawText of string
    | WriteComment of string

  type write_options = {
    encoding : WhatwgEncoding.encoding,
    escapeNbsp : bool,
    escapeNonAscii : bool,
    minimizeBooleanAttrs : bool,
    validateBalance : bool
  }

  val defaultWriteOptions : write_options

  type writer

  val writerToSink : write_options -> (string -> unit) -> writer
  val writerToTextStream : write_options -> TextIO.outstream -> writer
  val writerToBinStream : write_options -> BinIO.outstream -> writer
  val writeEvent : writer * write_event -> unit
  val finishWriter : writer -> unit
end
```

#### F. `signature HTML` (`lib/html/html_sig.sml`)

```sml
signature HTML =
sig
  datatype namespace = HtmlNs | SvgNs | MathMlNs

  datatype attr_ns = NoNs | XmlNs | XmlnsNs | XlinkNs

  type attribute = {
    ns : attr_ns,
    prefix : string option,
    localName : string,
    value : string
  }

  datatype quirks_mode = NoQuirks | LimitedQuirks | Quirks

  type doctype = {
    name : string option,
    publicId : string option,
    systemId : string option
  }

  (* Parameterized for SML '97 signatures (no `withtype`).
     For HTML `<template>` elements, `children` is `[]` and inert template
     children live in `templateContent = SOME [...]`. *)
  type 'node element_data = {
    ns : namespace,
    tag : string,
    attributes : attribute list,
    children : 'node list,
    templateContent : 'node list option
  }

  datatype node =
      Element of node element_data
    | Text of string
    | Comment of string

  type element = node element_data

  (* Document-level nodes preserve exact relative order of comments before and
     after `<!DOCTYPE>` and `<html>`, matching DOM and `html5lib-tests`. *)
  datatype doc_node =
      DocDoctype of doctype
    | DocComment of string
    | DocElement of element

  type document = {
    quirks : quirks_mode,
    encoding : WhatwgEncoding.encoding,
    baseUri : string option,
    nodes : doc_node list
  }

  type parse_result = {
    document : document,
    errors : HtmlPos.error list
  }

  type fragment_result = {
    nodes : node list,
    errors : HtmlPos.error list
  }

  (* ---- Namespace URI constants ---- *)
  val htmlNamespace : string   (* "http://www.w3.org/1999/xhtml" *)
  val svgNamespace : string    (* "http://www.w3.org/2000/svg" *)
  val mathMlNamespace : string (* "http://www.w3.org/1998/Math/MathML" *)
  val xlinkNamespace : string  (* "http://www.w3.org/1999/xlink" *)
  val namespaceUri : namespace -> string

  (* ---- Parsing (§13.2 & §13.4) ---- *)
  val parse : string -> document
  val parseWith : HtmlConfig.config -> string -> document
  val parseWithErrors : HtmlConfig.config -> string -> parse_result
  val parseBytes : HtmlConfig.config -> Word8Vector.vector -> document
  val parseBytesWithErrors : HtmlConfig.config -> Word8Vector.vector -> parse_result
  val parseBinStream : HtmlConfig.config -> BinIO.instream -> document
  val parseFile : HtmlConfig.config -> string -> document
  val parseFileWithErrors : HtmlConfig.config -> string -> parse_result

  val parseFragment : HtmlConfig.config -> {contextNs : namespace, contextTag : string} -> string -> node list
  val parseFragmentWithErrors : HtmlConfig.config -> {contextNs : namespace, contextTag : string} -> string -> fragment_result

  (* ---- DOM inspection helpers ---- *)
  val doctypeOf : document -> doctype option
  val rootElement : document -> element option
  val headElement : document -> element option
  val bodyElement : document -> element option
  val titleText : document -> string option
  val textContent : node -> string
  val elementText : element -> string
  val getAttr : element * string -> string option
  val getAttrNs : element * attr_ns * string -> string option
  val hasAttr : element * string -> bool
  val classes : element -> string list
  val hasClass : element * string -> bool

  (* ---- Exact WHATWG §13.3 serialization ---- *)
  type write_config = {
    escapeNbsp : bool,            (* default: true per §13.3 *)
    escapeNonAscii : bool,        (* default: false *)
    minimizeBooleanAttrs : bool,  (* default: false per §13.3 *)
    preservePreNewline : bool,    (* default: false per §13.3; true for lossless re-parse *)
    scripting : bool              (* default: false; affects <noscript> raw text *)
  }

  val defaultWriteConfig : write_config

  val toString : document -> string
  val write : write_config -> document -> string
  val writeElement : write_config -> element -> string
  val writeNode : write_config -> node -> string
  val writeFragment : write_config -> node list -> string
  val writeTo : write_config * TextIO.outstream * document -> unit

  (* ---- Pretty printing over lib/pretty ---- *)
  datatype role =
      TagRole
    | AttrNameRole
    | AttrValueRole
    | CommentRole
    | DoctypeRole
    | RawTextRole

  type pretty_config = {
    indent : int,
    escapeNbsp : bool,
    minimizeBooleanAttrs : bool,
    trimIgnorableWhitespace : bool
  }

  val defaultPrettyConfig : pretty_config

  val toDoc : pretty_config -> document -> role Pretty.doc
  val pretty : int -> document -> string
  val prettyWith : pretty_config -> int -> document -> string

  (* ---- html5lib-tests canonical tree-dump format ---- *)
  val html5libTreeFormat : document -> string
  val html5libFragmentFormat : node list -> string

  (* ---- XML interop (`lib/xml`) ---- *)
  val toXml : document -> Xml.document
  val toXmlCoerce : document -> Xml.document
  val fromXml : Xml.document -> document
end
```

#### G. `signature HTML_BUILD` (`lib/html/html_build_sig.sml`)

```sml
signature HTML_BUILD =
sig
  (* ---- Generic attribute constructors ---- *)
  val attr : string * string -> Html.attribute
  val attrNs : Html.attr_ns * string option * string * string -> Html.attribute
  val boolAttr : string -> Html.attribute
  val attrOpt : string * string option -> Html.attribute list
  val dataAttr : string * string -> Html.attribute
  val ariaAttr : string * string -> Html.attribute

  (* ---- Named HTML5 attribute helpers ---- *)
  val id : string -> Html.attribute
  val cls : string -> Html.attribute
  val classes : string list -> Html.attribute
  val href : string -> Html.attribute
  val src : string -> Html.attribute
  val alt : string -> Html.attribute
  val name : string -> Html.attribute
  val value : string -> Html.attribute
  val type_ : string -> Html.attribute
  val charset : string -> Html.attribute
  val content : string -> Html.attribute
  val httpEquiv : string -> Html.attribute
  val rel : string -> Html.attribute
  val lang : string -> Html.attribute
  val dir : string -> Html.attribute
  val titleAttr : string -> Html.attribute
  val styleAttr : string -> Html.attribute
  val target : string -> Html.attribute
  val role : string -> Html.attribute
  val tabindex : int -> Html.attribute
  val placeholder : string -> Html.attribute
  val action : string -> Html.attribute
  val method : string -> Html.attribute
  val for_ : string -> Html.attribute
  val width : int -> Html.attribute
  val height : int -> Html.attribute
  val colspan : int -> Html.attribute
  val rowspan : int -> Html.attribute
  val disabled : Html.attribute
  val checked : Html.attribute
  val selected : Html.attribute
  val required : Html.attribute
  val readonly : Html.attribute
  val hidden : Html.attribute
  val defer : Html.attribute
  val async : Html.attribute
  val open_ : Html.attribute
  val multiple : Html.attribute
  val novalidate : Html.attribute

  (* ---- Generic node and element combinators ---- *)
  val el : string -> Html.attribute list -> Html.node list -> Html.node
  val elem : string -> Html.attribute list -> Html.node list -> Html.element
  val voidEl : string -> Html.attribute list -> Html.node
  val template : Html.attribute list -> Html.node list -> Html.node
  val svgEl : string -> Html.attribute list -> Html.node list -> Html.node
  val mathEl : string -> Html.attribute list -> Html.node list -> Html.node
  val node : Html.element -> Html.node
  val txt : string -> Html.node
  val intText : int -> Html.node
  val comment : string -> Html.node
  val scriptText : string -> Html.node   (* validates no `</script` breakout *)
  val styleText : string -> Html.node    (* validates no `</style` breakout *)
  val rawHtml : string -> Html.node list (* parses fragment via HTML5 fragment parser *)
  val frag : Html.node list -> Html.node list

  (* ---- Document constructors ---- *)
  val html5Doctype : Html.doctype
  val doc : Html.element -> Html.document
  val docWith : {
    doctype : Html.doctype option,
    quirks : Html.quirks_mode,
    baseUri : string option,
    prologComments : string list,
    epilogComments : string list
  } -> Html.element -> Html.document
  val page : {
    lang : string option,
    title : string,
    head : Html.node list,
    bodyAttrs : Html.attribute list,
    body : Html.node list
  } -> Html.document

  (* ---- Ergonomic named HTML5 element combinators ---- *)
  (* Document & metadata *)
  val html : Html.attribute list -> Html.node list -> Html.element
  val head : Html.attribute list -> Html.node list -> Html.node
  val body : Html.attribute list -> Html.node list -> Html.node
  val title : string -> Html.node
  val base : Html.attribute list -> Html.node
  val link : Html.attribute list -> Html.node
  val meta : Html.attribute list -> Html.node
  val style : Html.attribute list -> string -> Html.node
  val script : Html.attribute list -> string -> Html.node
  val scriptSrc : Html.attribute list -> string -> Html.node
  val noscript : Html.attribute list -> Html.node list -> Html.node

  (* Sectioning, headings & grouping *)
  val header : Html.attribute list -> Html.node list -> Html.node
  val footer : Html.attribute list -> Html.node list -> Html.node
  val nav : Html.attribute list -> Html.node list -> Html.node
  val main : Html.attribute list -> Html.node list -> Html.node
  val section : Html.attribute list -> Html.node list -> Html.node
  val article : Html.attribute list -> Html.node list -> Html.node
  val aside : Html.attribute list -> Html.node list -> Html.node
  val h1 : Html.attribute list -> Html.node list -> Html.node
  val h2 : Html.attribute list -> Html.node list -> Html.node
  val h3 : Html.attribute list -> Html.node list -> Html.node
  val h4 : Html.attribute list -> Html.node list -> Html.node
  val h5 : Html.attribute list -> Html.node list -> Html.node
  val h6 : Html.attribute list -> Html.node list -> Html.node
  val div : Html.attribute list -> Html.node list -> Html.node
  val p : Html.attribute list -> Html.node list -> Html.node
  val pre : Html.attribute list -> Html.node list -> Html.node
  val blockquote : Html.attribute list -> Html.node list -> Html.node
  val ul : Html.attribute list -> Html.node list -> Html.node
  val ol : Html.attribute list -> Html.node list -> Html.node
  val li : Html.attribute list -> Html.node list -> Html.node
  val dl : Html.attribute list -> Html.node list -> Html.node
  val dt : Html.attribute list -> Html.node list -> Html.node
  val dd : Html.attribute list -> Html.node list -> Html.node
  val figure : Html.attribute list -> Html.node list -> Html.node
  val figcaption : Html.attribute list -> Html.node list -> Html.node
  val hr : Html.attribute list -> Html.node

  (* Text-level semantics *)
  val a : Html.attribute list -> Html.node list -> Html.node
  val span : Html.attribute list -> Html.node list -> Html.node
  val em : Html.attribute list -> Html.node list -> Html.node
  val strong : Html.attribute list -> Html.node list -> Html.node
  val small : Html.attribute list -> Html.node list -> Html.node
  val code : Html.attribute list -> Html.node list -> Html.node
  val mark : Html.attribute list -> Html.node list -> Html.node
  val abbr : Html.attribute list -> Html.node list -> Html.node
  val time : Html.attribute list -> Html.node list -> Html.node
  val sub : Html.attribute list -> Html.node list -> Html.node
  val sup : Html.attribute list -> Html.node list -> Html.node
  val br : Html.attribute list -> Html.node
  val wbr : Html.attribute list -> Html.node

  (* Embedded, tabular, forms & interactive *)
  val img : Html.attribute list -> Html.node
  val picture : Html.attribute list -> Html.node list -> Html.node
  val source : Html.attribute list -> Html.node
  val iframe : Html.attribute list -> Html.node
  val audio : Html.attribute list -> Html.node list -> Html.node
  val video : Html.attribute list -> Html.node list -> Html.node
  val canvas : Html.attribute list -> Html.node list -> Html.node
  val table : Html.attribute list -> Html.node list -> Html.node
  val caption : Html.attribute list -> Html.node list -> Html.node
  val thead : Html.attribute list -> Html.node list -> Html.node
  val tbody : Html.attribute list -> Html.node list -> Html.node
  val tfoot : Html.attribute list -> Html.node list -> Html.node
  val tr : Html.attribute list -> Html.node list -> Html.node
  val th : Html.attribute list -> Html.node list -> Html.node
  val td : Html.attribute list -> Html.node list -> Html.node
  val colgroup : Html.attribute list -> Html.node list -> Html.node
  val col : Html.attribute list -> Html.node
  val form : Html.attribute list -> Html.node list -> Html.node
  val fieldset : Html.attribute list -> Html.node list -> Html.node
  val legend : Html.attribute list -> Html.node list -> Html.node
  val label : Html.attribute list -> Html.node list -> Html.node
  val input : Html.attribute list -> Html.node
  val button : Html.attribute list -> Html.node list -> Html.node
  val select : Html.attribute list -> Html.node list -> Html.node
  val optgroup : Html.attribute list -> Html.node list -> Html.node
  val option : Html.attribute list -> Html.node list -> Html.node
  val textarea : Html.attribute list -> string -> Html.node
  val details : Html.attribute list -> Html.node list -> Html.node
  val summary : Html.attribute list -> Html.node list -> Html.node
  val dialog : Html.attribute list -> Html.node list -> Html.node
  val slot : Html.attribute list -> Html.node list -> Html.node
end
```

#### H. `signature HTML_CURSOR` (`lib/html/html_cursor_sig.sml`)

```sml
signature HTML_CURSOR =
sig
  type cursor

  val fromDocument : Html.document -> cursor option
  val fromElement : Html.element -> cursor

  (* Focus inspection and O(1) navigation *)
  val current : cursor -> Html.node
  val currentElement : cursor -> Html.element option
  val quirksMode : cursor -> Html.quirks_mode
  val parent : cursor -> cursor option
  val root : cursor -> cursor
  val firstChild : cursor -> cursor option
  val lastChild : cursor -> cursor option
  val nextSibling : cursor -> cursor option
  val prevSibling : cursor -> cursor option

  (* Inert `<template>` content fragment navigation *)
  val enterTemplate : cursor -> cursor option   (* moves to first child of templateContent *)
  val isInsideTemplate : cursor -> bool

  (* Document-order axes (matching `XmlCursor`; inert `<template>` content is
     not entered automatically) *)
  val children : cursor -> cursor list
  val childElements : cursor -> cursor list
  val ancestors : cursor -> cursor list
  val ancestorsOrSelf : cursor -> cursor list
  val descendants : cursor -> cursor list
  val descendantsOrSelf : cursor -> cursor list
  val precedingSiblings : cursor -> cursor list
  val followingSiblings : cursor -> cursor list
  val preceding : cursor -> cursor list
  val following : cursor -> cursor list

  (* Inherited HTML context *)
  val lang : cursor -> string option            (* nearest `lang` or `xml:lang` *)
  val dir : cursor -> string option             (* nearest valid `dir` *)
  val baseUri : cursor -> Uri.t option          (* document baseUri + first `<base href>` *)
  val resolveHref : cursor * string -> Uri.t option
  val findById : Html.document * string -> cursor option

  (* Functional editing and reconstruction *)
  val replace : Html.node -> cursor -> cursor
  val insertBefore : Html.node -> cursor -> cursor option
  val insertAfter : Html.node -> cursor -> cursor option
  val appendChild : Html.node -> cursor -> cursor option
  val remove : cursor -> cursor option
  val setAttr : Html.attribute -> cursor -> cursor option
  val removeAttr : string -> cursor -> cursor option
  val toElement : cursor -> Html.element
  val toDocument : cursor -> Html.document option
end
```

#### I. `signature HTML_SELECT` (`lib/html/html_select_sig.sml`)

```sml
signature HTML_SELECT =
sig
  type match_env = {
    namespaces : (string option * string) list,
    targetId : string option,
    activeStates : string list,    (* e.g., "hover", "focus", "active", "visited" *)
    quirks : Html.quirks_mode option (* overrides cursor's document quirks mode if SOME *)
  }

  val defaultMatchEnv : match_env

  val matches : match_env -> CssSelect.selector_list * HtmlCursor.cursor -> bool
  val queryAll : match_env -> CssSelect.selector_list * Html.document -> HtmlCursor.cursor list
  val queryFirst : match_env -> CssSelect.selector_list * Html.document -> HtmlCursor.cursor option
  val queryFrom : match_env -> CssSelect.selector_list * HtmlCursor.cursor -> HtmlCursor.cursor list

  (* Convenience string-selector wrappers (parse via `CssSelect.parse`). *)
  val select : string -> Html.document -> HtmlCursor.cursor list
  val selectFirst : string -> Html.document -> HtmlCursor.cursor option
end
```

#### J. `signature HTML_VALIDATE` (`lib/html/html_validate_sig.sml`)

```sml
signature HTML_VALIDATE =
sig
  datatype severity = Error | Warning

  datatype category =
      Structure
    | ContentModel
    | Attribute
    | DuplicateId
    | Obsolete
    | Microsyntax
    | QuirksMode

  type diagnostic = {
    severity : severity,
    category : category,
    code : string,
    path : string,        (* CSS-like element path, e.g., "html > body > p:nth-child(2)" *)
    message : string
  }

  type options = {
    checkQuirks : bool,
    checkContentModels : bool,
    checkAttributes : bool,
    checkDuplicateIds : bool,
    checkObsolete : bool,
    checkMicrosyntaxes : bool,
    allowCustomElements : bool
  }

  val defaultOptions : options

  val validate : Html.document -> diagnostic list
  val validateWith : options -> Html.document -> diagnostic list
  val validateFragment : options -> {contextTag : string} -> Html.node list -> diagnostic list
  val isValid : Html.document -> bool
  val formatDiagnostic : diagnostic -> string
end
```

#### K. `signature HTML_SANITIZE` (`lib/html/html_sanitize_sig.sml`)

```sml
signature HTML_SANITIZE =
sig
  type policy

  (* Safe rich-text allowlist (headings, paragraphs, lists, tables, links,
     images, phrasing, code/pre, blockquote, details/summary). Drops dangerous
     subtrees (script, style, iframe, object, embed, applet, base, meta, link,
     template, svg, math) and comments; strips `on*` and `style`; restricts URL
     attributes to http/https/mailto and relative references. *)
  val defaultPolicy : policy

  (* Minimal inline-prose policy (p, br, em, strong, code, a with safe href). *)
  val strictPolicy : policy

  (* Empty policy (strips all tags, keeps only text). *)
  val emptyPolicy : policy

  (* Composable policy builders *)
  val allowElements : string list -> policy -> policy
  val removeElements : string list -> policy -> policy      (* unwrap tag, keep children *)
  val dropSubtreeElements : string list -> policy -> policy (* drop tag AND descendants *)
  val allowAttributes : string * string list -> policy -> policy
  val allowGlobalAttributes : string list -> policy -> policy
  val allowUrlSchemes : string list -> policy -> policy
  val allowDataAttrs : bool -> policy -> policy
  val allowAriaAttrs : bool -> policy -> policy
  val allowComments : bool -> policy -> policy
  val withRelForLinks : string option -> policy -> policy   (* e.g. SOME "noopener noreferrer" *)

  (* Sanitization operations (all operate on parsed DOM trees) *)
  val sanitizeDocument : policy -> Html.document -> Html.document
  val sanitizeFragment : policy -> Html.node list -> Html.node list
  val sanitizeHtml : policy -> string -> string             (* parse fragment -> sanitize -> §13.3 write *)
end
```

## Decisions

All thirteen architectural decisions (`D1`–`D13`) were decided by the owner on
2026-12-10 during the `/grill-me` design interview.

| Decision | Chosen Option |
|---|---|
| D1. HTML Living Standard scope | Full §13 HTML syntax (parser, fragment parser, serializer, `Pretty`) + `HtmlBuild` + `HtmlCursor` + `HtmlValidate` + opt-in `HtmlSanitize` + `Xml` interop (`toXml`/`fromXml`) |
| D2. DOM / tree ADT representation | Dedicated generic pure immutable equality-admitting ADT (`Html.document` / `Html.element` / `Html.node`: `HtmlNs`/`SvgNs`/`MathMlNs`, quirks mode, inert `<template>` content, exact comment/doctype ordering) + `toXml`/`fromXml` bridge |
| D3. Streaming architecture | Pull & incremental push streaming tokenizer (`HtmlStream`: raw spec mode + lightweight context-tracking mode) + bounded-memory streaming writer (`HtmlStream.writer`); `Html.parse` runs the full WHATWG tree builder internally over the same tokenizer |
| D4. Character encodings & sniffing | Full HTML §13.2.3 sniffing (BOM, 1024-byte `<meta>` prescan, late-`<meta>` restart, WHATWG label aliases) + ALL 40 WHATWG Encoding Standard encodings in `lib/encoding` (`WhatwgEncoding`), including multi-byte CJK (`GBK`/`gb18030`, `Big5`, `Shift_JIS`, `EUC-JP`, `ISO-2022-JP`, `EUC-KR`) |
| D5. Named character references | Extend `lib/entities` with HTML5 §13.5 support (106 legacy semicolon-less references + longest-prefix lookup over all 2,231 entries, keeping 6-host portability and existing XML/Markdown APIs unchanged) |
| D6. CSS selector querying | `lib/html` depends on `lib/css` (`CssSelect.parse` / `CssSelect.selector_list`) and provides `HtmlSelect` over `HtmlCursor` with full HTML & quirks-mode semantics, leaving `lib/css` untouched |
| D7. Document creation combinators | `HtmlBuild` with generic core combinators PLUS ergonomic named HTML5 element & attribute combinators (void elements take only attrs; validated `scriptText`/`styleText`/comments) |
| D8. Parse errors & strictness | Spec-total recovery by default (`Html.parse`, `Html.parseWithErrors` collecting all canonical WHATWG §13.2.2 kebab-case parse errors with line/col/byte spans) + opt-in `HtmlConfig.withStrictErrors true` + default DoS limits raising `HtmlError` |
| D9. Serialization & XML interop | Exact WHATWG §13.3 default (`toString`/`write`, with `write_config` toggles) + whitespace-safe `lib/pretty` (`toDoc`/`pretty`) + `html5libTreeFormat` + both strict `toXml` and coercing `toXmlCoerce` + `fromXml` |
| D10. Conformance validation depth | Comprehensive `HtmlValidate`: structure & quirks, full §3.2/§4 content models & forbidden descendants (including transparent inheritance), attributes & enums, duplicate IDs, §16 obsolete elements/attributes, and core §2.3 microsyntaxes (`Error | Warning` diagnostics) |
| D11. Sanitizer policy design | Allowlist-only `HtmlSanitize` (WICG Sanitizer API / Ammonia model): safe rich-text `defaultPolicy`, `strictPolicy`, `emptyPolicy`, composable policy builder, subtree-drop vs unwrap distinction, control-char-stripped URL scheme validation, `relForLinks` |
| D12. Conformance testing & examples | Fast offline in-tree unit/property/security tests in `tests/lib/{encoding,entities,html}` (in `make check`) + pure-SML external `html5lib-tests` runner + Python `html5lib` differential tests + bounded-memory streaming check + `examples/html/` |
| D13. Host & cross-compiler gating | `RuneOnly` gating for `lib/html` and `examples/html/*` (tested in `make test-lib`, skipped by `check-cross`, matching `lib/plot` and `lib/calendar`), while keeping `lib/entities` 6-host portable in `LibHosts` |

## Testing and verification

### 1. Fast, offline in-tree suites (`make test-lib` and `make check`)

Zero network access; all tests use `lib/test/unit` (`Test`, `Expect`, `Main`)
and `lib/test/property`:

- **`tests/lib/entities/`** (also covered by `make test-lib-hosts` across all
  six SML hosts):
  - All 106 legacy semicolon-less references, boundary behavior in text vs.
    attributes (`&notit;`, `&notin;`, `&copy=1`, `&amp;`, `&Aacute`), and exact
    longest-prefix matching against all 2,231 WHATWG §13.5 entries.
- **`tests/lib/encoding/`**:
  - `whatwg.sml`: Known-answer vectors across all 40 WHATWG encodings (every
    single-byte table, `GBK`/`gb18030` 4-byte BMP/non-BMP linear ranges,
    `Big5` 2-codepoint pointers, `Shift_JIS`/`EUC-JP`/`ISO-2022-JP` state
    transitions & escape sequences, `EUC-KR`, `replacement`, `x-user-defined`,
    `UTF-16BE`/`LE`), all ~215 label aliases, invalid-byte ASCII prepend
    security tests, and 1-byte chunking equivalence laws (`decodeBytes` equals
    chunked `decodeChunk` for every chunk size `1..7`).
- **`tests/lib/html/`**:
  - `tokenizer.sml`: All 80 tokenizer states, character references, script
    double-escaped states, comments (`-->`, `--!>`, `<!---->`), DOCTYPEs,
    foreign CDATA, raw vs. context-tracking modes, pull vs. incremental push
    equivalence across random byte chunk splits.
  - `tree.sml`: All 23 insertion modes, Adoption Agency Algorithm edge cases
    (Noah's Ark, bookmark preservation, nested formatting across block/table
    boundaries), foster parenting (including inside `<template>`), foreign
    SVG/MathML integration points and case adjustments, quirks/limited-quirks/
    no-quirks doctype tables, `<noscript>` with `scripting = true` vs `false`,
    `<template>` nesting, and §13.4 fragment parsing.
  - `encoding_sniff.sml`: BOM precedence, 1024-byte `<meta charset>` &
    `http-equiv` prescan (skipping comments/tags/quotes), late-`<meta>` restart,
    UTF-16-in-meta → UTF-8 rule, and multi-byte CJK HTML byte streams.
  - `errors.sml`: Canonical §13.2.2 kebab-case error codes, spans, and
    `withStrictErrors true` abort behavior.
  - `print.sml`: §13.3 serialization (void tags, raw text, NBSP escaping,
    `<pre>`/`<textarea>` leading newline option, `<template>` serialization),
    whitespace-safe `Pretty` layout, `html5libTreeFormat`, and `toXml` /
    `toXmlCoerce` / `fromXml` round-trips (including feeding coerced HTML into
    `XPath`).
  - `combinators.sml`: `HtmlBuild` generic + named helpers, void-element safety,
    comment and `</script`/`</style` breakout rejection, and coalesced text.
  - `cursor.sml`: Huet zipper navigation, all axes, `<template>` entry/isolation,
    `<base href>` resolution, `lang`/`dir`, `findById`, and functional edits.
  - `select.sml`: `HtmlSelect` matching over HTML, SVG/MathML, quirks-mode
    case-insensitive `.class`/`#id`, HTML §4.16.3 attribute value case
    insensitivity, HTML pseudo-classes (`:disabled`, `:checked`, `:link`,
    `:lang`), and inert `<template>` exclusion.
  - `validate.sml`: `HtmlValidate` positive & negative suites covering document
    structure, transparent & forbidden-descendant content models, duplicate IDs
    (scoped per `<template>`), attributes/enums, §16 obsolete tags/attributes,
    and §2.3 microsyntaxes.
  - `sanitize.sml`: `HtmlSanitize` XSS & mXSS corpus (`<script>`, `on*`,
    `javascript:` with tabs/newlines/entities, `data:text/html`, `<svg onload>`,
    `<math><mtext><style>`, `<noscript>` differential payloads, `<template>`,
    comment breakouts, custom policies, and sanitizer idempotence
    `sanitize (sanitize s) = sanitize s`).
  - `security.sml`: Resource limits (`maxElementDepth`, `maxTokenBytes`,
    `maxAttributes`, `maxNodes`, `maxInputBytes`, `maxErrors`), deeply nested
    adoption-agency adversarial inputs (`<b><i><b><i>...`), and giant foster-
    parented tables.
  - `props.sml`: `lib/test/property` QuickCheck laws: chunk-size invariance of
    `HtmlStream.push_decoder`, serializer→parser round-trip stability on
    valid `HtmlBuild` trees, sanitizer idempotence & script/handler absence,
    and `HtmlCursor` zip/unzip identity.
  - `diff_html5lib.sml`: Differential tests comparing `Html.html5libTreeFormat`
    against Python's `html5lib` (gated on `python3` + `html5lib` availability)
    across tricky malformed, foreign-content, adoption-agency, and fragment
    inputs.

### 2. Bounded-memory streaming proof (`tests/runner/html-stream-bound.sml`)

Registered in `tests/runner/tools.sml` as `html/@stream-bound` (mirroring
`xml/@stream-bound`): streams a multi-megabyte HTML document through
`HtmlStream.fromChunks` and `HtmlStream.writerToSink` under a tight heap
budget, verifying live memory stays O(1) independent of stream length.

### 3. External full `html5lib-tests` conformance runner (`tests/runner/html5libconf.sml`)

Pure-SML runner (mirroring `tests/runner/xmlconf.sml`) pointed at a pinned
local checkout of `html5lib/html5lib-tests`:

- **Tokenizer tests** (`tokenizer/*.test`, parsed via `lib/json`, handling
  `doubleEscaped`, `initialStates`, `lastStartTag`, `errors`, `output`).
- **Tree-construction tests** (`tree-construction/*.dat` + `scripted/*.dat`,
  parsing `#data`, `#errors`, `#new-errors`, `#document-fragment`, `#script-on`,
  `#script-off`, `#document`, comparing against `Html.html5libTreeFormat` and
  `Html.html5libFragmentFormat`).
- **Encoding tests** (`encoding/*.dat`, verifying §13.2.3 prescan & sniffing).
- **Serializer tests** (`serializer/*.test`, verifying §13.3 output).

### 4. Repository checks

- `make docs && make check-docs` (all signatures documented in full with tested
  `Example:` claims; `docs/lib/html/` generated cleanly).
- `make test-lib-hosts` (confirms `lib/entities` stays 100% green across all
  six SML host compilers).
- `make check` (full Rune verification suite, with `AGENTS.md` updated to list
  `lib/html` and `examples/html/` under the `RuneOnly` policy).

## Example programs

Four `RuneOnly` example programs under `examples/html/` (registered in
`tests/runner/exampleprojects.sml` with `gate = RuneOnly`):

1. **`examples/html/scrape.sml` (`scrape.build`):** Parses an HTML document
   with `<base href>`, queries articles/links/metadata via `HtmlSelect` and
   `HtmlCursor`, resolves relative URLs via `HtmlCursor.resolveHref`, and
   prints a structured outline.
2. **`examples/html/build_page.sml` (`build_page.build`):** Programmatically
   constructs a complete HTML5 page with embedded `<svg>`, `<template>`, tables,
   and forms using `HtmlBuild`, validates it cleanly with `HtmlValidate`, and
   pretty-prints it via `Html.pretty`.
3. **`examples/html/lint.sml` (`lint.build`):** Runs `Html.parseWithErrors` +
   `HtmlValidate.validate` on HTML inputs, reporting both §13.2.2 parse errors
   with line/column spans and §3.2/§4/§16 conformance diagnostics.
4. **`examples/html/sanitize.sml` (`sanitize.build`):** Cleans untrusted
   user-submitted HTML containing XSS/mXSS payloads using `HtmlSanitize`
   (`defaultPolicy`, `strictPolicy`, and a custom policy) and verifies the
   sanitized output with `HtmlSelect`.

## Milestones and completion gates

- **M1 (`lib/entities` HTML5 §13.5):** `entities_html.sml`, `ENTITIES`
  extension, unit tests covering all 106 legacy references + longest-prefix
  rules; `make test-lib-hosts` green on all 6 SML hosts.
- **M2 (`lib/encoding` `WhatwgEncoding`):** All 40 WHATWG encodings, ~215 label
  aliases, compact CJK index tables, streaming decoders/encoders, and
  `tests/lib/encoding/whatwg.sml` passing with chunk-invariance laws.
- **M3 (`lib/html` foundations & `HtmlStream`):** `HtmlPos`, `HtmlConfig`,
  input preprocessing, §13.2.3 encoding sniffing, all 80 §13.2.5 tokenizer states
  (pull + push + streaming writer), and `tokenizer.sml` + `encoding_sniff.sml`
  passing.
- **M4 (Tree builder & DOM ADT):** `Html` ADT + full §13.2.6 / §13.4 tree
  builder (23 insertion modes, Adoption Agency, foster parenting, SVG/MathML,
  `<template>`, quirks, all §13.2.2 parse error codes); `tree.sml`,
  `errors.sml`, `security.sml`, and `diff_html5lib.sml` passing.
- **M5 (Serialization, `Pretty`, XML interop):** §13.3 writer, whitespace-safe
  `Pretty` layout, `html5libTreeFormat`, `toXml` / `toXmlCoerce` / `fromXml`;
  `print.sml` passing.
- **M6 (`HtmlBuild` & `HtmlCursor`):** Generic + named HTML5 combinators and
  pure Huet zipper; `combinators.sml` and `cursor.sml` passing.
- **M7 (`HtmlSelect`):** HTML & quirks-mode CSS selector matching over
  `CssSelect`; `select.sml` passing.
- **M8 (`HtmlValidate`):** Comprehensive HTML Living Standard conformance
  checker; `validate.sml` passing.
- **M9 (`HtmlSanitize`):** Allowlist XSS cleaner and policy builder;
  `sanitize.sml` passing.
- **M10 (Conformance, streaming bound, properties & examples):**
  `html5libconf.sml`, `html-stream-bound.sml`, `props.sml`, and the four
  `examples/html/*` programs passing.
- **M11 (Docs, wiring & final gate):** `lib/html/README.md`, `AGENTS.md`
  `RuneOnly` entry, `tests/runner/tools.sml` & `exampleprojects.sml` wiring,
  `make docs`, `make test-lib-hosts`, and full `make check` green.

## References

- WHATWG HTML Living Standard: https://html.spec.whatwg.org/multipage/
- WHATWG Encoding Standard: https://encoding.spec.whatwg.org/
- WHATWG Named Character References (`entities.json`): https://html.spec.whatwg.org/entities.json
- `html5lib-tests` Conformance Test Suite: https://github.com/html5lib/html5lib-tests
- W3C Selectors Level 4: https://www.w3.org/TR/selectors-4/
- WICG HTML Sanitizer API: https://wicg.github.io/sanitizer-api/
- Rune XML Part 1 Roadmap: [xml.md](xml.md)
- Rune SVG & CSS Roadmap: [svg.md](svg.md)
- Rune Plot (`RuneOnly`) Roadmap: [plot.md](plot.md)
