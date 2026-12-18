# Roadmap: Extended Property Testing, Python `html5lib` Differential Oracle, and Conformance Runner Hardening (`lib/html`, `lib/encoding`, `lib/entities`)

The initial HTML Living Standard roadmap ([html.md](html.md), `5e95a5d0b8`) delivered
`lib/html`, `lib/encoding` (`WhatwgEncoding`), `lib/entities` (HTML5 §13.5), unit suites,
examples, and `tests/runner/html5libconf.sml`, followed by the baseline 4-law QuickCheck
suite in `tests/lib/html/props.sml` (which already caught and fixed two real tree-builder
bugs in `lib/html/html_tree.sml`).

This follow-up roadmap completes the full verification and differential testing story for
Rune's HTML stack across three coordinated workstreams:

1. **Eight additional QuickCheck property families (`lib/test/property`)** covering
   entities & character references, §13.4 fragment parsing, whitespace-safe pretty
   printing (`Html.pretty` / `toDoc`), streaming writer symmetry (`HtmlStream.writerToSink`),
   XML interop (`toXml` / `toXmlCoerce` / `fromXml`), `HtmlCursor` axes & functional edits,
   `HtmlSelect` & `HtmlValidate` algebraic laws, and `WhatwgEncoding` + `Html.parseBytes`
   chunk-invariance & encoding-sniffing laws.
2. **In-tree Python `html5lib` differential testing (`tests/lib/html/diff_html5lib.sml`)**
   comparing Rune's `lib/html` against locally installed Python `html5lib 1.1` across all
   four testable surfaces (document tree construction, fragment parsing, tokenizer, and
   encoding prescan/sniffing) using both a curated adversarial corpus and a deterministic
   seeded random fuzzer (~350–500 cases), batched into a single `python3` invocation.
3. **Full `tests/runner/html5libconf.sml` conformance runner hardening** completing all
   four `html5lib-tests` formats (tree construction + `scripted/*.dat`, real tokenizer
   `output` + `doubleEscaped` assertions replacing the current drain-only stub,
   `encoding/*.dat`, and `serializer/*.test`), adding a `--oracle-check` / `--fuzz`
   Python differential mode, and adding an in-tree synthetic fixture corpus
   (`tests/fixtures/html5lib/`) so every parser and assertion path in `html5libconf.sml`
   is always exercised in `bin/rune-test run html5lib`.

Every genuine bug uncovered in `lib/html`, `lib/encoding`, or `lib/entities` will be fixed
with permanent unit regression tests and verified through `make check-docs`,
`make test-lib-hosts`, `bin/rune-external html5lib --oracle-check`, and full `make check`.

Written on 2026-12-11 in the `grill_me_create_a` worktree following a `/grill-me` design
interview covering `D1`–`D7`.

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| T0 | This roadmap (`docs/plans/lib/html-testing.md`) | none | complete |
| T1 | Core codec/parser QuickCheck laws in `tests/lib/html/props_codec.sml` (Families 1–5: entities/charrefs, fragment parsing, pretty-print safety, streaming writer symmetry, XML interop) + bug fixes (`HtmlPrint.toDoc`, `HtmlXml.toXmlCoerce`, etc.) | T0 | complete |
| T2 | DOM/query/validation QuickCheck laws in `tests/lib/html/props_dom.sml` (Families 6–7: `HtmlCursor` axes & functional edits, `HtmlSelect` & `HtmlValidate` algebraic laws) + bug fixes | T0 | complete |
| T3 | WHATWG encoding & sniffing QuickCheck laws (Family 8: `WhatwgEncoding` 40-encoding chunk invariance, label normalization, anti-XSS ASCII recovery in `tests/lib/encoding/props.sml`; `Html.parseBytes` & BOM/`<meta>` precedence in `tests/lib/html/props_codec.sml`) + bug fixes | T0 | complete |
| T4 | In-tree 4-surface Python `html5lib` differential test suite (`tests/lib/html/diff_html5lib.sml`: curated adversarial corpus + seeded random fuzzer across tree, fragment, tokenizer, encoding sniffing) + bug fixes | T0 | complete |
| T5 | Upgraded `tests/runner/html5libconf.sml` (all 4 `html5lib-tests` suites, real tokenizer output & `doubleEscaped`, `--oracle-check` / `--fuzz` Python mode, and `tests/fixtures/html5lib/` self-test corpus) | T4 | complete |
| T6 | Final regression verification (`make docs`, `make check-docs`, `make test-lib-hosts`, `bin/rune-test run html encoding entities html5lib`, `bin/rune-external html5lib --oracle-check`, and full `make check`) | T1–T5 | partial (see *Outcome*) |

`T1`, `T2`, `T3`, and `T4` have no mutual dependencies and can proceed in parallel
(coordinating any shared fixes in `lib/html/`). `T5` builds on the Python oracle helpers
and delta table established in `T4`.

## Outcome

The runner's oracle mode found tree-builder deviations that the in-tree suites
had missed; they are fixed in `lib/html/html_tree.sml` and `html_stream.sml`, with
regressions in `tests/lib/html/tree.sml` (`in-body-regressions`,
`fragment-regressions`):

- "in body": the full list of block start tags that close `p`; `table` keeps `p`
  open in quirks mode; the form element pointer (nested `<form>` ignored,
  `</form>` removes the pointed-to form); "any other end tag" stops at special
  elements; generated implied end tags for block, `li`, `dd`/`dt`, heading and
  `applet`/`marquee`/`object` end tags; `<a>`/`<nobr>` adoption on re-open;
  reconstruction of active formatting elements before generic elements and
  before foster-parented table text.
- tables: `caption`/`colgroup`/`col`/nested `table`/`script`/`style`/`template`/
  hidden `input` in "in table"; ignored end tags; a spec "in row" and
  "in column group"; foster parenting by the target node (table, tbody, tfoot,
  thead, tr) with the template and fragment cases.
- fragments (§13.4): the context element is no longer treated as on the stack
  of open elements (scope checks, implied end tags, clear-stack helpers, reset
  of the insertion mode); no end tag is appropriate in the initial tokenizer
  state; `script`/`template`/`hr`/`select` in "in select".
- tokenizer: `noscript` is raw text whenever scripting is enabled, not only in
  an explicit `<head>`.

`bin/rune-external html5lib --oracle-check` passes (492 cases; 15 excluded as
verified html5lib 1.1 deltas listed in `knownHtml5lib11Delta`), and fuzzing
with `--fuzz 800` passes for most seeds. The remaining failures at other seeds
are one known limitation: the context-tracking tokenizer chooses raw-text
states itself, so a raw-text start tag that tree construction ignores (for
example `<textarea>` in a `select` fragment) or that is foreign content
(`<svg><title>`, `<svg><style>`, `<![CDATA[` in MathML/SVG) is tokenized as if
it were HTML. Fixing it needs tree construction to drive the tokenizer state
token by token, a follow-up beyond this roadmap; [html-tokenizer.md](html-tokenizer.md)
did that (and replaced the "in select" rules above with the current customizable
`<select>` parsing).

Not run in this worktree's sandbox: `make test-lib-hosts` (only an empty MLton
host directory is visible; `lib/entities` is unchanged by this roadmap) and the
full `make check` (it needs the host compilers to rebuild stage 0).

## Decisions

All seven design decisions (`D1`–`D7`) were settled during the `/grill-me` interview on
2026-12-11:

| Decision | Chosen Option |
|---|---|
| D1. Workstream scope | All three: expanded QuickCheck property laws + in-tree Python `html5lib` differential suite (`tests/lib/html/diff_html5lib.sml`) + upgraded external runner (`tests/runner/html5libconf.sml`) |
| D2. Additional QuickCheck families | All 8 families: (1) entities/charrefs, (2) fragment parsing, (3) pretty-print safety, (4) streaming writer symmetry, (5) XML interop, (6) `HtmlCursor` axes & edits, (7) `HtmlSelect` & `HtmlValidate` laws, (8) `WhatwgEncoding` + `Html.parseBytes` chunk/sniffing laws |
| D3. Python `html5lib` differential surfaces | Full 4-surface coverage (document tree construction, fragment parsing, tokenizer, encoding prescan/sniffing) with both a curated adversarial corpus and a deterministic seeded random fuzzer (~350–500 cases) |
| D4. Missing oracle & spec-version deltas | Skip cleanly in `tests/lib/html/diff_html5lib.sml` when `python3`/`html5lib` is absent (mirroring `image`/`svg` `diff_oracles.sml`); fail hard in `html5libconf.sml --oracle-check`. Fix every real `lib/html` bug and explicitly document & exclude only verified `html5lib 1.1` (2020) vs WHATWG Living Standard (2026) spec deltas |
| D5. `html5libconf.sml` upgrade depth | Complete all 4 `html5lib-tests` formats (tree + `scripted/*.dat`, real tokenizer `output` + `doubleEscaped`, `encoding/*.dat`, `serializer/*.test`) + add `--oracle-check` / `--fuzz` Python mode + add an in-tree synthetic fixture corpus so every runner path is always self-tested |
| D6. Bug-fixing & verification gate | Fix every genuine bug uncovered across `lib/{html,encoding,entities}`, add permanent unit regressions, and pass targeted suites + `make check-docs` + `make test-lib-hosts` + full `make check` |
| D7. Plan location | Standalone roadmap at `docs/plans/lib/html-testing.md` (matching `docs/plans/lib/xml-part2.md`) |

## Current state & pre-existing defects spotted during audit

Inspecting the live codebase prior to implementation revealed specific gaps and likely
defects that this roadmap directly targets:

1. **Test runner automatic discovery:** `tests/runner/tools.sml` (`glob ("tests/lib/" ^ lib, ".sml")`)
   automatically discovers and schedules every `.sml` file under `tests/lib/html/` and
   `tests/lib/encoding/` in parallel. Splitting the new QuickCheck laws into
   `tests/lib/html/props_codec.sml` and `tests/lib/html/props_dom.sml` (alongside existing
   `tests/lib/html/props.sml`) keeps each suite focused, parallelizable, and fast (~5–15s
   each) without touching `tools.sml`.
2. **Likely whitespace-corruption defect in `HtmlPrint.toDoc` (`lib/html/html_print.sml`):**
   Lines 204–236 currently wrap *every* non-empty element in
   `Pretty.nest (#indent cfg) (Pretty.concat [Pretty.line, ...])` without exempting
   whitespace-sensitive elements (`<pre>`, `<textarea>`, `<script>`, `<style>`, `<xmp>`,
   `<plaintext>`) or inline/mixed-content elements. Family 3 (pretty-printing safety) will
   immediately test and drive fixing `HtmlPrint.toDoc` so `Html.pretty` preserves exact
   whitespace semantics.
3. **Likely XML comment-coercion defect in `HtmlXml.toXmlCoerce` (`lib/html/html_xml.sml`):**
   `coerceText` replaces illegal XML 1.0 code points with spaces, but does not break up
   `--` sequences or trailing `-` in HTML comments (`DocComment` / `Comment`), which are
   fatal well-formedness errors in XML 1.0 (`Xml.parse (Xml.toString (Html.toXmlCoerce doc))`).
   Family 5 (XML interop totality) will immediately test and drive fixing comment coercion
   (and any duplicate coerced attribute name collisions).
4. **Stubbed tokenizer runner in `tests/runner/html5libconf.sml`:**
   Lines 282–304 drain tokens from `.test` files solely to check for exceptions—never
   comparing against `output`, never unescaping `doubleEscaped`, and skipping
   `tree-construction/scripted/*.dat`, `encoding/*.dat`, and `serializer/*.test`. Because
   `/tmp/html5lib-tests` is absent locally, `bin/rune-external html5lib` printed `SKIP`
   without exercising any parser code.
5. **Empirically verified `html5lib 1.1` (Python) behavior & known spec deltas:**
   Probing `/usr/lib/python3/dist-packages/html5lib` (version 1.1, 2020) confirmed:
   - `HTMLParser(tree=getTreeBuilder("dom"))` preserves `<!DOCTYPE>`, document-level
     comments, namespaces (`http://www.w3.org/1999/xhtml`, `http://www.w3.org/2000/svg`,
     `http://www.w3.org/1998/Math/MathML`), and exposes `parser.compatMode`
     (`"no quirks"` / `"limited quirks"` / `"quirks"`). Adjacent DOM `Text` nodes must be
     coalesced when formatting to `html5lib` tree format.
   - `HTMLParser.parse` defaults to `scripting=False`, whereas `HtmlConfig.default` has
     `scripting=true`; differential calls MUST pass matching `scripting` flags explicitly
     on both sides (`HtmlConfig.withScripting b HtmlConfig.default` vs `scripting=b`).
   - **Verified delta 1 (`<template>` in `dom` treebuilder):** `html5lib 1.1`'s `dom`
     treebuilder attaches `<template>` children directly as `childNodes` rather than under
     an inert `content` DocumentFragment. The differential comparator must either emit
     `content` under HTML `<template>` in the Python tree dumper or keep inert-fragment
     semantics tested directly by `tests/lib/html/tree.sml` and `html5libconf.sml`.
   - **Verified delta 2 (`parseFragment` foreign & `script` containers):** `html5lib 1.1`'s
     `HTMLParser.reset()` lowercases `self.container` as an HTML element name only (no SVG/
     MathML fragment context support) and omits `script` → `scriptDataState`. Differential
     fragment tests target the HTML container tags supported by both implementations
     (`body`, `div`, `p`, `ul`, `table`, `tbody`, `tr`, `td`, `select`, `title`,
     `textarea`, `style`, `noscript`, `plaintext`), while `props_codec.sml` (Family 2)
     and `html5libconf.sml` cover SVG, MathML, `template`, and `script` fragment contexts.
   - **Verified delta 3 (pre-2020 legacy elements):** `html5lib 1.1` still implements
     legacy `<isindex>`, `<menuitem>`, and `<keygen>` rules removed from the current WHATWG
     Living Standard. Fuzzer alphabets avoid generating these removed elements; any
     additional post-2020 spec deltas discovered during execution must be individually
     verified against https://html.spec.whatwg.org/multipage/ and recorded in an explicit
     `knownDeltas` table with section citations—never worked around by weakening `lib/html`.

## Detailed Design

### Workstream A — Expanded QuickCheck Property Laws (`T1`, `T2`, `T3`)

All new suites use `lib/test/unit` (`Test`, `Expect`, `Main`) and `lib/test/property`
(`Gen`, `Arb`, `Prop`, `Check`, `Co`) with deterministic fixed seeds and explicit
`show` printers so any counterexample shrinks cleanly and prints reproducibly.

#### Milestone T1: `tests/lib/html/props_codec.sml` (Families 1–5)

Header: `(* libraries: test/unit test/property test/property/basis html entities encoding xml random *)`

1. **Family 1 — Entity & Character Reference Decoding:**
   - **Complete table & longest-prefix maximality (`Entities`):**
     - Sampling across all 2,125 `Entities.entries` and all 106 `Entities.htmlLegacyEntries`:
       every semicolon-terminated entry `name ^ ";"` matches via `Entities.matchHtmlPrefix`
       with `#terminated = true`, `#consumed = size name + 1`, and `#value` matching
       `Entities.lookup name`; every legacy entry without `;` matches with `#terminated = false`
       when not extended by a longer valid match.
     - Longest-prefix maximality law: for randomly generated strings built by concatenating
       random entity names/prefixes with random ASCII/punctuation suffixes, compare
       `Entities.matchHtmlPrefix (s, 0)` against a brute-force linear reference oracle over
       `Entities.entries` and `Entities.htmlLegacyEntries`—asserting identical `SOME`/`NONE`,
       `#name`, `#value`, `#consumed`, and `#terminated`.
   - **Tokenizer semicolon-less attribute boundary law (§13.2.5.73):**
     - For every legacy entity name `e` and random following character `c`:
       - Inside text (`<p>&` ^ e ^ c ^ `</p>`), `&e` expands to its legacy value (unless
         `e ^ c ...` forms a longer valid entity).
       - Inside an attribute (`<p title="&` ^ e ^ c ^ `">`), when `c` is `=` or an ASCII
         alphanumeric `[A-Za-z0-9]` and no semicolon-terminated match succeeds, `&e` MUST
         remain literal `"&" ^ e ^ c` (never expanded!); when `c` is space, `"`, `>`, `!`,
         etc., `&e` expands.
   - **Numeric character reference remapping law (§13.2.5.78–80):**
     - Random decimal (`&#N;`) and mixed-case hex (`&#xH;` / `&#XH;`) references spanning:
       `0x00` → `U+FFFD`, Windows-1252 C1 range `0x80..0x9F` → exact WHATWG C1 table,
       surrogates `0xD800..0xDFFF` and `> 0x10FFFF` → `U+FFFD`, and valid Unicode scalar
       values → `Utf8.encode cp`. Compare tokenizer output directly against a standalone
       reference decoder function in the test.

2. **Family 2 — §13.4 Fragment Parsing (`Html.parseFragment`):**
   - **Context-sensitive round-trip stability:**
     - Generate valid fragment node lists tailored to each context:
       - Flow/phrasing contexts: `body`, `div`, `p`, `section`, `template`
       - Structural contexts: `ul`/`ol` (`<li>` children), `table` (`<tbody>`/`<tr>`/`<td>`),
         `tbody` (`<tr>`/`<td>`), `tr` (`<td>`/`<th>`), `select` (`<option>`/`<optgroup>`)
       - Foreign contexts: `svg` (`<rect>`, `<g>`, `<circle>`, `<foreignObject>`), `math`
         (`<mi>`, `<mo>`, `<mn>`, `<mrow>`)
       - Raw/RCDATA contexts: `title`, `textarea` (arbitrary text with `<`, `>`, `&`),
         `style`, `script` (arbitrary text without closing breakout tags `</style`/`</script`)
     - Verify `Html.parseFragment cfg ctx (Html.writeFragment wcfg nodes) = nodes` on
       canonicalized generated fragments.
   - **Body fragment vs. full document consistency:**
     - For generated flow fragments `frag`, `Html.parseFragment cfg {contextNs = Html.HtmlNs, contextTag = "body"} htmlStr`
       equals `#children` of `valOf (Html.bodyElement (Html.parseWith cfg ("<!DOCTYPE html><html><head></head><body>" ^ htmlStr ^ "</body></html>")))`.
   - **Raw/RCDATA context isolation:**
     - Feeding random tag-like markup (`<b>`, `</div>`, `<!--x-->`, `&amp;`) into
       `title`/`textarea` fragments produces a single `Html.Text` node with entities decoded
       and tags unparsed; feeding the same into `style`/`script` fragments produces a single
       `Html.Text` node with both tags and entities kept literal.

3. **Family 3 — Pretty-Printing Safety (`Html.pretty` / `Html.toDoc`):**
   - Mirrors Law 3 of `tests/lib/xml/props.sml`, extended for HTML5 semantics:
     - **Whitespace-sensitive preservation:** Generate documents containing `<pre>`,
       `<textarea>`, `<script>`, and `<style>` elements holding text with leading/trailing
       newlines, multiple spaces, tabs, and indentation. Across widths `20`, `40`, `80`,
       `120`, `Html.parse (Html.pretty width doc)` MUST preserve the exact text inside every
       `<pre>`, `<textarea>`, `<script>`, and `<style>` element byte-for-byte!
     - **Inline / mixed-content preservation:** For paragraphs containing mixed text and
       inline phrasing (`<span>`, `<em>`, `<strong>`, `<a>`, `<code>`) with adjacent
       punctuation (e.g. `<p>Hello <b>world</b>!</p>`), `Html.pretty width doc` must not
       insert whitespace inside inline phrasing elements or between adjacent inline elements
       and punctuation where none existed.
     - **Structural preservation:** Stripping inter-element whitespace only in element-only
       containers (`html`, `head`, `body`, `div`, `ul`, `table`, `tbody`, `tr`),
       `stripBlockWs (Html.parse (Html.pretty width doc)) = stripBlockWs doc`.
     - **Pretty config & `toDoc` consistency:** `Pretty.render width (Html.toDoc cfg doc) = Html.prettyWith cfg width doc`,
       and `Html.pretty` never raises on arbitrary generated documents (including `<template>`,
       SVG/MathML, comments, doctypes, and boolean attributes).
   - **Expected `lib/html` fix:** Update `HtmlPrint.toDoc` in `lib/html/html_print.sml` so
     whitespace-sensitive elements (`pre`, `textarea`, `script`, `style`, `xmp`, `plaintext`,
     `listing`) and mixed-content/inline phrasing containers emit exact inline text without
     injecting formatting line breaks/indentation, while element-only block containers
     indent cleanly.

4. **Family 4 — Streaming Writer Symmetry (`HtmlStream.writerToSink` → `Html.parse`):**
   - Mirrors Law 4 of `tests/lib/xml/props.sml`:
     - Write a helper `emitDocument (w, doc)` converting any generated `Html.document`
       into `HtmlStream.write_event`s (`WriteDoctype`, `WriteStartTag`, `WriteVoidTag`,
       `WriteEndTag`, `WriteText`, `WriteRawText`, `WriteComment`) and streaming them through
       `HtmlStream.writerToSink opts` with `validateBalance = true` (testing combinations
       of `escapeNbsp` and `minimizeBooleanAttrs`).
     - Assert `Html.parse (output) = doc` and `HtmlStream.finishWriter w` succeeds cleanly.
     - Negative balance property: generating random start/end tag sequences with a deliberate
       mismatch or missing close tag MUST raise `HtmlPos.HtmlError` when
       `validateBalance = true`.

5. **Family 5 — XML Interop (`Html.toXml` / `Html.toXmlCoerce` / `Html.fromXml`):**
   - **Coercion totality & valid-XML law:**
     - Generate arbitrary/adversarial HTML strings (including non-NCName tags/attributes
       like `<div 1="x" a:b="y" _="z">`, duplicate attributes that collide after coercion,
       comments containing `--` or ending with `-`, C0 control characters / U+000C form
       feeds, SVG/MathML, `<template>`, doctypes, prolog/epilog comments).
     - Parse with `Html.parse`, convert with `val xdoc = Html.toXmlCoerce hdoc`, serialize
       with `val xstr = Xml.toString xdoc`, and re-parse with `Xml.parse xstr`.
     - Assert `toXmlCoerce`, `Xml.toString`, and `Xml.parse` NEVER raise on any HTML input!
   - **Strict `toXml` rejection law:**
     - Documents containing invalid XML 1.0 characters (e.g., U+000C) or invalid XML names
       or `--` in comments raise `HtmlPos.HtmlError` under `Html.toXml`.
   - **XML-safe round-trip law (`fromXml o toXml`):**
     - On generated XML-compatible `Html.document`s (valid NCNames, XML 1.0 chars, safe
       comments, HTML + SVG + MathML elements, no `<template>`), verify
       `Html.fromXml (Html.toXml doc)` preserves root element, namespaces, tags, attributes,
       and child structure.
   - **Expected `lib/html` fix:** Update `HtmlXml.toXmlCoerce` in `lib/html/html_xml.sml`
     to sanitize `--` and trailing `-` inside comments (both element-level and prolog/epilog
     comments), deduplicate attribute names if two distinct HTML attribute names coerce to
     the same XML NCName, and validate `--` in strict `HtmlXml.toXml`.

#### Milestone T2: `tests/lib/html/props_dom.sml` (Families 6–7)

Header: `(* libraries: test/unit test/property test/property/basis html css uri random *)`

6. **Family 6 — `HtmlCursor` Axis & Functional Edit Laws:**
   - **XPath-aligned axis invariants** (at any random cursor focus `c` reached by a random
     non-template walk on a generated document):
     - `List.map HtmlCursor.current (HtmlCursor.descendantsOrSelf c) = HtmlCursor.current c :: List.map HtmlCursor.current (HtmlCursor.descendants c)`
     - `List.map HtmlCursor.current (HtmlCursor.ancestorsOrSelf c) = HtmlCursor.current c :: List.map HtmlCursor.current (HtmlCursor.ancestors c)`
     - Sibling partition: when `HtmlCursor.parent c = SOME p`,
       `precedingSiblings c @ [c] @ followingSiblings c` has exact node-for-node equality
       with `HtmlCursor.children p`.
     - Full document-order partition: the 5 axes `preceding c`, `List.rev (ancestors c)`,
       `[c]`, `descendants c`, and `following c` are pairwise disjoint (checked by root-to-node
       index paths) and their total count equals `length (descendantsOrSelf (root c))`.
     - `childElements c` equals `List.filter (Option.isSome o HtmlCursor.currentElement) (children c)`.
     - Inert `<template>` isolation: nodes placed inside `<template>` with unique `id`s are
       never returned by `HtmlCursor.descendants` or `HtmlCursor.findById` from the document
       root, while `HtmlCursor.enterTemplate` flips `isInsideTemplate` to `true` and
       `HtmlCursor.toDocument` reconstructs the full enclosing document.
   - **Pure functional editing laws:**
     - `replace` undo: `toDocument (replace orig (replace newNode c)) = SOME doc` (and
       immutability: `toDocument c = SOME doc` remains unchanged).
     - `insertBefore` + `prevSibling` + `remove` round-trip: at any non-root cursor `c`,
       inserting `newNode` before `c`, stepping to `prevSibling`, and calling `remove`
       reconstructs the exact original document; symmetric law for `insertAfter` +
       `nextSibling` + `remove`.
     - `appendChild` / `prependChild` + `remove` round-trip: at any element cursor `c`,
       appending/prepending `newNode`, stepping to `lastChild`/`firstChild`, and calling
       `remove` reconstructs the exact original document.
     - `setAttr` / `removeAttr` law: setting an attribute with a fresh name makes
       `Html.getAttr` return `SOME v`; removing that attribute restores the exact original
       element.

7. **Family 7 — `HtmlSelect` & `HtmlValidate` Algebraic Laws:**
   - **`HtmlSelect` laws:**
     - `queryAll` / `matches` consistency: for generated CSS selectors (type, `#id`, `.class`,
       `[attr]`, `[attr=v]`, `[attr*=v]`, combinators ` `, `>`, `+`, `~`, `:first-child`,
       `:last-child`, `:empty`, `:not(...)`, selector lists `s1, s2`), `HtmlSelect.queryAll env (sels, doc)`
       returns the exact list of element cursors in `descendantsOrSelf (root)` where
       `HtmlSelect.matches env (sels, c)` is `true` (in document order).
     - `queryFirst` / `queryAll` head law: `queryFirst env (sels, doc) = (case queryAll env (sels, doc) of [] => NONE | c :: _ => SOME c)`.
     - Union law: `select (s1 ^ ", " ^ s2) doc` matches the exact set union of
       `select s1 doc` and `select s2 doc` (deduplicated, in document order).
     - Double negation law: for simple selectors `s`, `select (":not(:not(" ^ s ^ "))") doc`
       matches the exact same cursors as `select s doc`.
     - `#id` vs `HtmlCursor.findById` agreement: for documents with unique IDs (including
       decoy IDs inside inert `<template>`), `selectFirst ("#" ^ id) doc` agrees with
       `HtmlCursor.findById (doc, id)`.
     - Quirks-mode case sensitivity law: constructing the same tree with `NoQuirks` vs
       `Quirks`, mixed-case `.FooBar` / `#MyId` match case-insensitively under `Quirks` and
       case-sensitively under `NoQuirks`.
   - **`HtmlValidate` laws:**
     - `isValid` definition law: on arbitrary generated & malformed documents,
       `HtmlValidate.isValid doc = not (List.exists (fn d => #severity d = HtmlValidate.Error) (HtmlValidate.validate doc))`.
     - Valid generator soundness: generated valid HTML5 `HtmlBuild.page` documents
       (conforming flow/phrasing/list/table content, unique IDs, non-obsolete tags/attrs,
       valid microsyntaxes) produce zero `Error` diagnostics (`HtmlValidate.isValid doc = true`).
     - Option-toggle monotonicity: for each boolean flag in `HtmlValidate.options`, setting
       that flag to `false` eliminates all diagnostics of its corresponding `category`
       without producing any diagnostics not present under `defaultOptions`.

#### Milestone T3: Family 8 — `WhatwgEncoding` & `Html.parseBytes` Laws

1. **In `tests/lib/encoding/props.sml`** (extending existing `EncodingProps`, staying
   fast and self-contained):
   - **All-40-encodings chunk invariance (`Replace` mode):**
     - For every one of the 40 `WhatwgEncoding.encoding` values and random byte vectors
       (mixing random bytes `0..255` with valid ASCII, UTF-8, UTF-16, and CJK lead/trail
       byte patterns including ESC `0x1B` for `Iso2022Jp`), verify:
       - `WhatwgEncoding.decodeBytes (enc, bv)` equals chunked `decodeChunk` + `finishDecode`
         across random chunk split sizes (including `0` and `1` bytes).
       - Output is always valid UTF-8 (`Utf8.isValid`).
   - **Encode → decode round-trip:**
     - Random valid Unicode strings round-trip cleanly through `Utf8`, `Utf16BE`, `Utf16LE`,
       and `Gb18030`; random ASCII + representable characters round-trip through all single-byte
       encodings and CJK encodings (`Gbk`, `Big5`, `ShiftJis`, `EucJp`, `Iso2022Jp`, `EucKr`).
   - **Label normalization invariance (§4.2):**
     - Wrapping any canonical encoding name or alias in random leading/trailing ASCII
       whitespace (`\t`, `\n`, `\f`, `\r`, `" "`) and random ASCII case flips yields the
       exact same `WhatwgEncoding.fromLabel` result.
   - **Anti-XSS ASCII-swallowing invariant:**
     - Across all multi-byte CJK encodings (`Gbk`, `Gb18030`, `Big5`, `EucJp`, `ShiftJis`,
       `EucKr`), pairing any invalid lead byte with any ASCII delimiter (`<`, `>`, `"`, `'`,
       `&`, `/`) always preserves that ASCII byte in the decoded output rather than
       swallowing it into an error sequence.
2. **In `tests/lib/html/props_codec.sml`** (`Html.parseBytes` & encoding sniffing laws):
   - **Multi-encoding `parseBytes` equivalence:**
     - Encoding generated valid HTML documents into UTF-8 (with & without BOM), UTF-16BE
       (with BOM), UTF-16LE (with BOM), Windows-1252 (with `<meta charset="windows-1252">`),
       Shift_JIS (with `<meta charset="shift_jis">`), and GBK (with `<meta charset="gbk">`)
       and parsing via `Html.parseBytes HtmlConfig.default` yields identical `#nodes` and
       `#quirks` as `Html.parse` on the UTF-8 source, with matching `#encoding`.
   - **BOM precedence law:**
     - A UTF-8 / UTF-16BE / UTF-16LE BOM overrides conflicting `<meta charset="...">`
       declarations in the document head.
   - **Explicit transport encoding precedence law:**
     - `HtmlConfig.withEncoding (SOME enc)` overrides `<meta charset="...">` when no BOM is
       present.

---

### Workstream B — Python `html5lib` Differential Testing (`T4`)

#### File: `tests/lib/html/diff_html5lib.sml`

Header: `(* libraries: test/unit html encoding json random *)`

Automatically discovered by `bin/rune-test run html` and `make test-lib` / `make check`.

#### Architecture (Single Batched Python Invocation)

Following Rune's established `tests/lib/image/diff_oracles.sml` and
`tests/lib/svg/diff_oracles.sml` idiom:

1. **Availability probe:** Check `/usr/bin/python3` and
   `/usr/bin/python3 -c 'import html5lib' >/dev/null 2>&1`. If unavailable, record clean
   skip (`check ("python3/html5lib absent (skipped)", true)`) and return immediately so
   `make check` never breaks on minimal machines.
2. **Batch manifest protocol:**
   - Generate all curated + deterministic seeded random cases in SML (using `Random.fromSeed`
     with a fixed seed) and write a single JSON manifest file into a unique temp directory
     `/tmp/rune-html5lib-diff-<pid>-<seq>/manifest.json` (using base64 or hex encoding for
     arbitrary byte streams / strings with control chars and lone bytes).
   - Write an embedded Python 3 oracle script `oracle.py` into the temp directory and
     invoke `/usr/bin/python3 oracle.py manifest.json results.json` **once** for the entire
     suite (target wall time: < 3 seconds for ~450–600 total cases).
   - Parse `results.json` back via `lib/json`, clean up the temp directory in a `handle`
     wrapper, and compare every single case in SML against Rune's `lib/html`, printing the
     exact case id, input, expected (Python `html5lib`), and actual (Rune) on any mismatch.

#### Four Differential Surfaces & Case Breakdown

1. **Surface 1 — Document Tree Construction + Quirks Mode (~220 cases: ~70 curated + ~150 seeded fuzz):**
   - Run under both `scripting = false` and `scripting = true`.
   - Python oracle uses `html5lib.HTMLParser(tree=html5lib.getTreeBuilder("dom"))`,
     coalesces adjacent DOM `Text` nodes, serializes to exact `html5lib` tree format
     (matching `Html.html5libTreeFormat`), and reports `parser.compatMode` (`"no quirks"`,
     `"limited quirks"`, `"quirks"`).
   - Curated adversarial cases cover:
     - All 23 insertion modes (`Initial` through `AfterAfterFrameset`)
     - Adoption Agency Algorithm & Noah's Ark (deep nested `<b><i><a><font>`, formatting
       crossing `<div>`/`<p>`/`<table>`, duplicate formatting clones, unclosed tags)
     - Foster parenting (text, elements, comments, and active formatting elements inside
       `<table>`, `<tbody>`, `<tr>`)
     - Foreign SVG and MathML content (40 SVG tag case adjustments, 67 SVG attribute case
       adjustments, MathML `definitionURL`, `xlink:*`/`xml:*`/`xmlns:*` attributes, HTML
       integration points `<foreignObject>`/`<desc>`/`<title>`/`<annotation-xml>`, MathML
       text integration points `<mi>`/`<mo>`/`<mn>`/`<ms>`/`<mtext>`, breakout tags)
     - Quirks, limited-quirks, and no-quirks DOCTYPE combinations
     - `<noscript>` with `scripting = true` vs `scripting = false`, `<select>` in table,
       `<frameset>`/`<noframes>`, `<plaintext>`, `<xmp>`, `<listing>`, `<pre>`/`<textarea>`
       leading-newline stripping, nested `<html>`/`<head>`/`<body>` attribute merging
   - Seeded random malformed HTML fuzzer generates combinations of open/close tags,
     attributes, comments, character references, rawtext tags, table elements, formatting
     elements, and foreign elements.

2. **Surface 2 — Fragment Parsing (~120 cases: ~40 curated + ~80 seeded fuzz):**
   - Covers HTML containers supported by both Rune and `html5lib 1.1`:
     `body`, `div`, `p`, `ul`, `table`, `tbody`, `tr`, `td`, `select`, `title`, `textarea`,
     `style`, `noscript`, `plaintext`.
   - Compares `Html.html5libFragmentFormat (Html.parseFragment cfg {contextNs = HtmlNs, contextTag = tag} input)`
     against Python's `parser.parseFragment(input, container=tag, scripting=b)` dumped in
     exact `html5lib` fragment format.

3. **Surface 3 — Tokenizer (~120 cases: ~40 curated + ~80 seeded fuzz):**
   - Compares `HtmlStream.fromStringWith HtmlConfig.default (HtmlStream.RawSpec {initialState, lastStartTag, allowCdata = false})`
     against Python's `html5lib._tokenizer.HTMLTokenizer` with matching initial state
     (`DataState`/`dataState`, `RcdataState`/`rcdataState`, `RawtextState`/`rawtextState`,
     `ScriptDataState`/`scriptDataState`, `PlaintextState`/`plaintextState`) and optional
     `lastStartTag` (`currentToken` / `lastStartTag` setup).
   - Normalizes both token streams to a canonical JSON representation (coalescing adjacent
     character tokens, sorting attributes per start tag, checking `Doctype` name/publicId/
     systemId/forceQuirks, `StartTag` name/attrs/selfClosing, `EndTag` name, `Comment` data,
     `Characters` data; ignoring parse-error tokens in the token-stream comparison since
     `html5lib 1.1` predates WHATWG's standardized §13.2.2 kebab-case error names).

4. **Surface 4 — Encoding Prescan & Sniffing (~80 cases: ~30 curated + ~50 seeded fuzz):**
   - Compares canonical `WhatwgEncoding.name (#encoding (Html.parseBytes HtmlConfig.default bytes))`
     against `html5lib._inputstream.HTMLBinaryInputStream(bytes).charEncoding[0].name`
     (case-insensitive canonical WHATWG name).
   - Curated + fuzzed byte inputs cover: UTF-8/UTF-16BE/UTF-16LE BOMs, `<meta charset=...>`
     (single/double/unquoted, whitespace, case variants), `<meta http-equiv="Content-Type" content="text/html; charset=...">`,
     comments hiding bogus `<meta>` tags, bogus tags/attributes before `<meta>`, `<meta>`
     straddling or past the 1,024-byte boundary, UTF-16 declared in `<meta>` mapping to
     UTF-8, `x-user-defined` / `replacement` / unknown labels, and CJK charset labels
     (`shift_jis`, `gbk`, `gb18030`, `big5`, `euc-jp`, `euc-kr`, `windows-1252`).

#### Spec Delta Policy

- Any mismatch discovered during `T4` is investigated against the current WHATWG HTML
  Living Standard (https://html.spec.whatwg.org/multipage/).
- If Rune diverges from the current WHATWG spec → **fix `lib/html`** and add a permanent
  unit test in `tests/lib/html/{tokenizer,tree,encoding_sniff}.sml`.
- If Python `html5lib 1.1` (2020) diverges from the current WHATWG spec → record the exact
  case/rule in a clearly commented `knownHtml5lib11Deltas` list with WHATWG section
  citation and assert Rune's modern WHATWG behavior separately.

---

### Workstream C — Upgrading `tests/runner/html5libconf.sml` (`T5`)

#### 1. Complete All Four Official `html5lib-tests` Formats

1. **Tree construction (`tree-construction/*.dat` and `tree-construction/scripted/*.dat`):**
   - Recurse into `tree-construction/scripted/` in addition to `tree-construction/` so
     scripted tree tests are not silently skipped.
   - Fix `.dat` parser edge cases: preserve exact newlines inside `#data` (including
     trailing blank lines before `#errors`), properly handle `#script-on` vs `#script-off`
     (defaulting to `scripting = false` when neither directive is present per `html5lib-tests`
     convention, or running both modes when appropriate), handle `#document-fragment` with
     `"svg <tag>"` and `"math <tag>"` prefixes, and handle optional `#new-errors` checking
     under `--check-errors`.
   - Fix `expectedTree` / `actualTree` comparison so leading/trailing blank lines at file
     end don't cause false failures while preserving internal whitespace inside quoted text
     nodes (`| "  \n"`).
2. **Tokenizer (`tokenizer/*.test`):**
   - Replace the current drain-only stub with full spec verification:
     - Handle both `"tests"` and `"xmlViolationTests"` (skipping XML-violation tests unless
       opted in, per standard HTML5 compliance).
     - Implement full `doubleEscaped: true` unescaping (`\\uXXXX` including UTF-16 surrogate
       pairs and lone surrogates) for `input`, `output`, and `lastStartTag`.
     - Map all `initialStates` (`"Data state"`, `"RCDATA state"`, `"RAWTEXT state"`,
       `"Script data state"`, `"PLAINTEXT state"`, `"CDATA section state"`).
     - Compare every emitted token against the JSON `"output"` array:
       - `["DOCTYPE", name, publicId, systemId, correctness]` (`correctness = not forceQuirks`)
       - `["StartTag", name, attrsObj]` or `["StartTag", name, attrsObj, true]` (selfClosing)
       - `["EndTag", name]`
       - `["Comment", data]`
       - `["Character", data]` (coalescing consecutive `HtmlStream.Characters` tokens)
     - Support `--check-errors` to compare collected §13.2.2 error codes against `"errors"`.
3. **Encoding (`encoding/*.dat`):**
   - Parse `#data` and `#encoding` sections (handling binary/raw bytes cleanly), run
     `Html.parseBytes HtmlConfig.default bytes`, and assert case-insensitive equality between
     `WhatwgEncoding.name (#encoding doc)` and the expected `#encoding` label (also resolving
     via `WhatwgEncoding.fromLabel` for canonical comparison).
4. **Serializer (`serializer/*.test`):**
   - Parse JSON `"tests"` entries (`description`, `input` token list, `options`, `expected`
     list of acceptable output strings).
   - Convert `input` tokens (`StartTag`, `EndTag`, `EmptyTag`, `Characters`, `Comment`,
     `Doctype`) into `HtmlStream.write_event`s / `Html.node`s and serialize with matching
     options, asserting the result matches at least one string in `"expected"` (skipping
     only non-§13.3 optional minification features if unsupported, clearly counted in summary).

#### 2. Built-in Python Differential Mode & CLI Flags

Extend `Html5libConfRunner.run` CLI flags (matching `financeconf.sml` / `calendarconf.sml`):
- `--dir DIR` (or `$RUNE_HTML5LIB_TESTS_DIR`, fallback `/tmp/html5lib-tests`): run external
  `html5lib-tests` corpus if present.
- `--fixtures DIR` (default: `<repo>/tests/fixtures/html5lib`): run the in-tree synthetic
  `html5lib-tests` fixture suite.
- `--oracle-check`: require `python3` + `html5lib` and run the 4-surface differential
  oracle (fail if unavailable).
- `--no-oracle`: skip the Python differential oracle.
- `--fuzz N` (default `200` in external runner) and `--seed S`: configure differential fuzz
  budget and PRNG seed.
- `--check-errors`: enable strict §13.2.2 error-code verification on `.dat` and `.test`
  suites.
- `--filter SUBSTR` and `--max-failures N`: keep existing filtering & output controls.

Behavior when invoked with no arguments (`bin/rune-external html5lib`, used by
`bin/rune-test run html5lib`):
1. Always runs the in-tree `tests/fixtures/html5lib/` corpus across all 4 formats (so
   `html5libconf.sml` is **never** a silent no-op!).
2. Runs the Python `html5lib` differential check if `python3` + `html5lib` is available
   (skips cleanly with `INFO` otherwise; fails under `--oracle-check`).
3. Runs the full external `html5lib-tests` corpus if `$RUNE_HTML5LIB_TESTS_DIR` or
   `/tmp/html5lib-tests` exists (logs `INFO` skip for the external corpus otherwise, while
   overall exit status is `PASS` if the fixture + oracle suites pass).

#### 3. In-Tree Synthetic Fixture Corpus (`tests/fixtures/html5lib/`)

Add a compact, self-contained synthetic fixture set in exact `html5lib-tests` format
(authored cleanly from WHATWG spec examples, zero third-party license bloat):
- `tests/fixtures/html5lib/tree-construction/basic.dat`: doctypes/quirks, Adoption Agency,
  foster parenting, SVG/MathML, `<template>`, `#document-fragment` (`body`, `table`,
  `svg svg`, `math math`), `#script-on` / `#script-off`.
- `tests/fixtures/html5lib/tree-construction/scripted/noscript.dat`: `<noscript>` scripted
  tree test verifying recursion into `scripted/`.
- `tests/fixtures/html5lib/tokenizer/basic.test`: Data/RCDATA/RAWTEXT/ScriptData/PLAINTEXT
  states, `lastStartTag`, attributes, `selfClosing`, comments, DOCTYPE `forceQuirks`,
  character references, and `doubleEscaped: true` unicode escapes.
- `tests/fixtures/html5lib/encoding/basic.dat`: BOM, `<meta charset>`, `<meta http-equiv>`,
  comments before `<meta>`, UTF-16-in-meta → UTF-8, >1024-byte cutoff.
- `tests/fixtures/html5lib/serializer/basic.test`: void elements, attribute escaping,
  rawtext elements, comments, and doctypes.

---

### Workstream D — Bug Fixes, Documentation & Final Verification (`T6`)

1. **Bug-fix discipline:**
   - Every real defect uncovered in `lib/html/`, `lib/encoding/`, or `lib/entities/` by
     `T1`–`T5` is fixed at its root cause (never masked by weakening generators or relaxing
     assertions).
   - Every fixed bug gets a permanent, minimal unit regression test in the corresponding
     `tests/lib/{html,encoding,entities}/*.sml` suite.
   - Maintain SML '97 portability and `AGENTS.md` rules:
     - `lib/entities` remains Basis-only and 6-host portable (`make test-lib-hosts` green).
     - `lib/html` stays `RuneOnly`, all signatures documented in full with passing
       `Example:` claims.
     - No `.rbc` artifacts or temp files left untracked in the repository.
2. **Final Verification Gates (all must pass):**
   - `bin/rune-test run html` (runs all unit suites + `props.sml` + `props_codec.sml` +
     `props_dom.sml` + `diff_html5lib.sml` + `html/@stream-bound` + `@check` + `@examples`)
   - `bin/rune-test run encoding entities`
   - `bin/rune-test run html5lib`
   - `bin/rune-external html5lib --oracle-check`
   - `make docs && make check-docs`
   - `make test-lib-hosts`
   - Full `make check`

## Summary of Files to Create / Modify

| File | Action | Purpose |
|---|---|---|
| `tests/lib/html/props_codec.sml` | Create | QuickCheck Families 1–5 + `Html.parseBytes` sniffing laws (Family 8 HTML side) |
| `tests/lib/html/props_dom.sml` | Create | QuickCheck Families 6–7 (`HtmlCursor` axes & edits, `HtmlSelect`, `HtmlValidate`) |
| `tests/lib/encoding/props.sml` | Modify | Extend with Family 8 (`WhatwgEncoding` 40-encoding chunk invariance, round-trips, labels, anti-XSS) |
| `tests/lib/html/diff_html5lib.sml` | Create | In-tree batched 4-surface Python `html5lib` differential suite (curated + seeded fuzz) |
| `tests/runner/html5libconf.sml` | Modify | Complete all 4 `html5lib-tests` formats, real tokenizer assertions, `--oracle-check` / `--fuzz`, fixture runner |
| `tests/fixtures/html5lib/**` | Create | Compact in-tree synthetic fixtures (`tree-construction/`, `scripted/`, `tokenizer/`, `encoding/`, `serializer/`) |
| `lib/html/html_print.sml` | Modify | Fix `HtmlPrint.toDoc` whitespace safety (Family 3) + any other serializer bugs found |
| `lib/html/html_xml.sml` | Modify | Fix `HtmlXml.toXmlCoerce` comment `--` / trailing `-` & attribute-collision coercion (Family 5) |
| `lib/html/*.sml` / `lib/encoding/*.sml` / `lib/entities/*.sml` | Modify (as needed) | Fix any additional bugs uncovered by QuickCheck or Python `html5lib` differential fuzzing |
| `tests/lib/{html,encoding,entities}/*.sml` | Modify (as needed) | Permanent unit regressions for every bug fixed |
| `docs/plans/lib/html-testing.md` | Create (`T0`) | This roadmap |
