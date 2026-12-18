# Roadmap: Tree-Construction-Driven Tokenization, Foreign Content, Encoding Changes While Parsing, and Customizable `<select>` (`lib/html`)

[html.md](html.md) built `lib/html` and [html-testing.md](html-testing.md) added the
property suites, the Python `html5lib` differential oracle and the hardened
`html5libconf.sml` runner. That oracle work fixed a long list of tree-builder
deviations, and left one class of failures open (*html-testing.md*, *Outcome*):
`Html.parse` tokenizes with `HtmlStream`'s context-tracking mode, which picks raw-text
states from the tag name alone. This roadmap makes tree construction drive the
tokenizer the way WHATWG §13.2 and Python `html5lib` do, fixes the foreign-content
gaps that the change exposes, re-parses when a late `<meta>` changes the encoding
(§13.2.3.4, which html5lib also does), and adopts the current WHATWG parsing of
`<select>` for customizable select (which html5lib 1.1 predates).

Written on 2026-12-11 in the `grill_me_create_a` worktree, after the analysis of how
html5lib and `html5lib-tests` handle these cases.

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| F0 | This roadmap | none | complete |
| F1 | Split the tokenizer into an internal `HtmlTokenizer`; `HtmlStream` wraps it unchanged | F0 | complete |
| F2 | Driven tokenization: a synchronous token sink and state controls in `HtmlTokenizer` | F1 | complete |
| F3 | Tree construction drives the tokenizer; "process using the rules for" without mode save/restore | F2 | complete |
| F4 | Foreign content: SVG/MathML adjustment tables, attribute namespaces, `</script>` and `<font>` in foreign content, integration points | F3 | complete |
| F5 | Changing the encoding while parsing: a late `<meta>` restarts the parse (§13.2.3.4) | F3 | complete |
| F6 | Customizable `<select>`: transcribe the current rules, parse `select` content with "in body", `selectedcontent` cloning, and the DOM-level consumers (validator, sanitizer, combinators) | F3 | complete |
| F7 | Tests: regressions, fixtures, fuzz alphabets, the delta table, a re-parse oracle surface, and the external `html5lib-tests` corpus | F4, F5, F6 | complete (see Outcome) |
| F8 | Docs and verification gates | F7 | complete in the sandbox (see Outcome) |

## The problem

What the spec and html5lib do (verified against `/usr/lib/python3/dist-packages/html5lib`,
version 1.1):

- **The tokenizer never chooses a content state itself.** `HTMLParser.mainLoop` pulls one
  token at a time from a lazy generator (`HTMLTokenizer.__iter__`). The tree-construction
  rules that need RCDATA, RAWTEXT, script data or PLAINTEXT set
  `parser.tokenizer.state` after inserting the element (`parseRCDataRawtext`,
  `startTagTextarea`, script in head, `startTagPlaintext`), so the next token is
  tokenized in that state. A start tag that tree construction ignores, or that is
  handled by the foreign-content rules (`<svg><title>`, `<svg><style>`), never switches
  the tokenizer.
- **CDATA depends on the tree.** `markupDeclarationOpenState` accepts `<![CDATA[` only
  when the current open element is not in the HTML namespace (WHATWG: the adjusted
  current node); otherwise it is a bogus comment.
- **`html5lib-tests` splits the two.** `tokenizer/*.test` runs the tokenizer alone in a
  fixed state (`initialStates`, `lastStartTag`; a start tag does not switch the state),
  and the interaction is covered only by `tree-construction/*.dat`.

What Rune does today:

- `Html.parse`, `Html.parseBytes` and `Html.parseFragment` read tokens through
  `HtmlStream.next` on a reader in `TrackContext` mode
  (`lib/html/html_tree.sml`, `parseWithReader`, `parseFragmentWithErrors`).
- `TrackContext` switches state in `finishTagToken` (`lib/html/html_stream.sml`)
  whenever a start tag is named `script`, `title`, `textarea`, `style`, `xmp`, `iframe`,
  `noembed`, `noframes`, `plaintext` or (with scripting) `noscript`, regardless of
  namespace or of what tree construction does with the tag. `allowCdata` is always
  false in that mode.
- The reader tokenizes a whole chunk before tree construction sees a token
  (`fromString` delivers the whole input as one slice; `feed` runs the state machine
  over all of it), so tree construction could not correct the state even with a hook.

Observed wrong trees (Python html5lib agrees with the spec on each):

| Input | Rune today | Spec |
|---|---|---|
| `<svg><title>a<b>c</b></title></svg>` | text `a<b>c</b>` | `b` element (title is an HTML integration point) |
| `<svg><style>x<y>z</style></svg>` | text `x<y>z` | `svg y` element |
| `<math><mi><![CDATA[q<r]]></mi></math>` | comment `[CDATA[q<r]]` | text `q<r` |
| `<textarea>` in a `select` fragment, then `<!-- c -->` | RCDATA text | comment (the tag is ignored) |

Also found while preparing this plan, and in scope for F4:

- `adjustSvgTag` maps only `foreignobject`, and `adjustSvgAttr` only `viewbox`; WHATWG
  §13.2.6.5 has 37 SVG tag names and 58 SVG attribute names to case-adjust.
- `rawAttrToAttribute` turns `xlink:`, `xml:` and `xmlns` attributes into namespaced
  attributes on every element; the spec adjusts foreign attributes only on SVG and
  MathML elements (on HTML elements `xlink:href` is an ordinary attribute).

## Decisions

These follow from the analysis. E5 and E6 were settled by the owner on 2026-12-11
("bring both reparsing and customizable select in scope"); the others are proposed for
confirmation before F1.

| Decision | Proposal |
|---|---|
| E1. Where the driven interface lives | An internal, non-exported structure `HtmlTokenizer` (like `HtmlTree` and `HtmlDom`). `HTML_STREAM` and `HtmlStream` keep their public API and behaviour, including `TrackContext` for streaming users. |
| E2. How tree construction steers the tokenizer | A synchronous sink: in driven mode the tokenizer hands each token to a callback as it is emitted, and the callback may set the next content state, the last start tag and whether CDATA is allowed before the tokenizer reads the next character. No change to chunking; no lookahead. |
| E3. Mode handling in tree construction | Replace the save/run/restore delegation (`#mode := InBody; processToken; #mode := saved`) with `processUsingRules (tb, rulesMode, tok)`, so "the current insertion mode" stays the real mode. This makes "original insertion mode" for the text mode exact. |
| E4. Scope of foreign content work | Complete WHATWG §13.2.6.5 for what the driven tokenizer exposes: adjustment tables, foreign attribute namespaces only on foreign elements, `</script>` in SVG, `<font>` breakout with `color`/`face`/`size`, the `annotation-xml` encoding check, and MathML text integration points (`mglyph`, `malignmark`). |
| E5. Encoding change while parsing | In scope (owner, 2026-12-11). Byte input (`parseBytes`, `parseBytesWithErrors`, `parseBinStream`, `parseFile*`) follows §13.2.3.4: switch decoders when the bytes seen so far decode identically, otherwise restart from byte 0 with the new encoding and confidence *certain*. String input is already decoded, so its confidence is *irrelevant* and a `<meta>` changes nothing. `withAllowMetaEncodingChange false` disables it. |
| E6. Customizable `<select>` | In scope (owner, 2026-12-11). Follow the current WHATWG rules: the "in select" and "in select in table" insertion modes are gone and `select` content is parsed with the "in body" rules, with the `select`, `option`, `optgroup`, `hr` and form-control rules that replace them, plus the parser's `selectedcontent` cloning. Python html5lib 1.1 implements the old modes, so `select` becomes a documented oracle delta; the current `html5lib-tests` corpus and spec-derived tests hold the new behaviour. |
| E7. Out of scope | Script execution and `document.write` (html5lib does neither; Rune's `scripting` flag only affects `<noscript>`, as html5lib's does). |

## Detailed design

### F1 — Internal `HtmlTokenizer`

- Move the state machine, `push_decoder`, `feed`, `finishPush` and the reader from
  `lib/html/html_stream.sml` into a new `lib/html/html_tokenizer.sml`
  (`structure HtmlTokenizer`, no signature, not exported), listed in
  `lib/html/library.build` before `html_stream_sig.sml`.
- `HtmlStream :> HTML_STREAM` becomes a thin wrapper:
  `datatype token = datatype HtmlTokenizer.token` (and likewise `initial_state`,
  `token_mode`), with every value re-exported. The writer stays in `HtmlStream`.
- `HtmlTree` switches its token patterns from `HtmlStream.` to `HtmlTokenizer.`.
- Gate: no behaviour change. `bin/rune-test run lib/html html/@stream-bound html5lib`
  green; `docs/lib/html` unchanged except where `runedoc` lists the new file.

### F2 — Driven tokenization in `HtmlTokenizer`

- Add a `sink : (token * HtmlPos.span -> unit) option ref` to the decoder. When set,
  `emitToken` and `flushChars` call the sink immediately instead of queuing in
  `pendingTokens`.
- In driven mode `finishTagToken` sets the state to data and records the last start
  tag before emitting, so whatever the sink sets wins (today it computes the
  `TrackContext` state after emitting).
- Controls the sink may call: `setState (dec, initial_state)`,
  `setLastStartTag (dec, string option)` and `setAllowCdata (dec, bool)`.
- Before the markup-declaration-open state looks for `[CDATA[`, flush the character
  buffer to the sink so tree construction has seen every preceding token (text can
  insert implied elements, e.g. `head`/`body`).
- Entry points for tree construction:
  `drive : HtmlConfig.config -> {initial : initial_state, sink : ...} -> string -> HtmlPos.error list`
  and a byte variant that applies `HtmlEncoding.sniff` as `fromBytes` does. Both feed the
  input through the existing chunk path and call `finishPush`'s end-of-file step.

### F3 — Tree construction drives the tokenizer

- `processUsingRules (tb, rulesMode, tok)` (E3). Every current delegation becomes a call
  with the rules mode; `#mode` changes only where the spec switches the insertion mode.
- `selectMode` and the table-in-scope approximation from html-testing.md go away with
  F6, which removes the select insertion modes.
- One implementation of the generic raw-text and RCDATA element algorithms
  (§13.2.6.2): insert the element, record the tokenizer state to switch to, set the
  original insertion mode to the real mode, switch to the text mode. Used by:
  "in head" (`title`, `noframes`, `style`, `noscript` with scripting, `script`), and
  through it "in body", "in table", "in select", "in template", "after head",
  "in frameset"; "in body" `textarea`, `xmp`, `iframe`, `noembed`, `noscript` with
  scripting, and `plaintext`.
- After each token the sink applies the recorded switch (if any) and sets
  `allowCdata` to whether the adjusted current node is not an HTML element (the context
  element in the fragment case when only the root is open).
- Fragments (§13.4) set the initial state from the context element through the driver
  instead of `RawSpec`, with no last start tag.
- `Html.parse`, `Html.parseWith`, `Html.parseWithErrors`, `Html.parseBytes*`,
  `Html.parseBinStream`, `Html.parseFile*` and `Html.parseFragment*` all use the driver;
  nothing in `HtmlTree` uses `TrackContext` any more.

### F4 — Foreign content (§13.2.6.5)

- The full SVG tag-name and attribute-name adjustment tables and MathML
  `definitionurl`, in `lib/html/html_tables.sml`.
- Foreign attribute namespace adjustment (`xlink:*`, `xml:*`, `xmlns`, `xmlns:xlink`)
  applied when inserting a foreign element only; HTML elements keep the literal name.
- "In foreign content": `</script>` when the current node is an SVG `script`; `<font>`
  is a breakout tag only with `color`, `face` or `size`; a self-closing foreign start tag
  is acknowledged; any other end tag walks the stack comparing ASCII-lowercased names.
- Integration points: `annotation-xml` is an HTML integration point only with
  `encoding` `text/html` or `application/xhtml+xml`; MathML text integration points
  process start tags other than `mglyph`/`malignmark` with the HTML rules; `svg` inside
  `annotation-xml` stays SVG.

### F5 — Changing the encoding while parsing (§13.2.3.4)

What html5lib 1.1 does (verified in its source): "in head" `startTagMeta`
(`html5parser.py`) calls `stream.changeEncoding` for `charset`, or for
`http-equiv="content-type"` with `content`, while the confidence is *tentative*;
`changeEncoding` (`_inputstream.py`) maps UTF-16 to UTF-8, marks a same-name encoding
*certain*, and otherwise rewinds to byte 0, sets the new encoding *certain* and raises
`_ReparseException`, which `HTMLParser._parse` catches to reset and parse again. It
always restarts on a different encoding; the spec lets a parser switch decoders without
restarting when every byte so far decodes identically.

Rune today: `HtmlEncoding.sniff` does BOM, transport and the 1024-byte prescan, and the
result's confidence is dropped; tree construction ignores `<meta>`. `HtmlConfig`
already has `withAllowMetaEncodingChange` (default on) and documents the restart and an
`Encoding` error `late-meta-encoding-ignored`.

- Carry the sniffed confidence (`Certain`/`Tentative`) into the tree builder.
- "In head" `meta` (reached from "in body", "after head" and template rules through
  `processUsingRules`): when the confidence is tentative and the change is allowed, get
  the encoding from `charset`, else from `http-equiv="content-type"` + `content` with the
  §2.6 "extracting a character encoding from a meta element" algorithm (shared with the
  prescan's `extractCharsetFromContent`).
- Change the encoding (§13.2.3.4): UTF-16BE/LE become UTF-8, `x-user-defined` becomes
  `windows-1252`; the same encoding makes the confidence certain; otherwise raise an
  internal restart exception. (Implemented: always restart, as html5lib does. The
  standard permits switching decoders in place when the bytes so far decode the same;
  a restart gives the same document, so the in-place switch was left out.)
- The parse entry points catch it, rebuild the tokenizer and tree builder, and parse the
  same bytes again with the new encoding and confidence certain; the result's
  `encoding` is the final one. At most one restart (confidence is certain afterwards).
- `parseBinStream` and `parseFile*` already read all bytes; a future truly streaming
  entry point would emit `late-meta-encoding-ignored` when it cannot rewind, as
  `HtmlConfig` documents.

### F6 — Customizable `<select>`

The current WHATWG HTML Standard removed the "in select" and "in select in table"
insertion modes so that `select` can contain rich content (a `button` with
`selectedcontent`, `div`, images); `select` content is parsed with the "in body" rules,
and the parser clones the selected option's content into `selectedcontent`.

- **F6.1 Transcribe first.** The details have moved since 2024 and secondary sources
  disagree, so the first step is to copy the exact current text into the plan before
  any code: the "in body" rules for `select`, `option`, `optgroup`, `hr`, `input`,
  `keygen` and `textarea` with a `select` in scope; the `select`, `option`, `optgroup`
  end tags; what "in table" and friends now do with `select`; the reset-the-insertion-mode
  changes; any new scope definition; the fragment case with a `select` context (a
  nested `select` start tag is a parse error and ignored); and the `selectedcontent`
  steps ("maybe clone an option into selectedcontent") with the points where the parser
  runs them. Sources: html.spec.whatwg.org (§13.2.6.4.7 and the `select`,
  `option`, `selectedcontent` element sections) and the matching `html5lib-tests`
  tree-construction files. This needs network access.
- **F6.2 Parser.** Remove `InSelect`/`InSelectInTable` from `insertion_mode` and every
  reference (`resetInsertionMode`, `selectMode`, the fragment initial modes, the
  html-testing.md additions for `script`/`template`/`hr` in select); implement the
  transcribed "in body" rules; run the `selectedcontent` cloning at the transcribed
  points on the arena (it copies the option's children, so the frozen DOM shows it).
- **F6.3 DOM consumers.** `HtmlTables`: `selectedcontent` (and any new special or
  scope element the transcription names). `HtmlValidate`: the new `select`, `option`,
  `optgroup` and `selectedcontent` content models. `HtmlSanitize`: `selectedcontent`
  in the default allowlist next to `select`/`option` if those are allowed, otherwise
  dropped with them. `HtmlBuild`: a `selectedcontent` combinator and `select` accepting
  the richer content. `HtmlSelect` needs nothing beyond tag names.
- **F6.4 Oracle delta.** Python html5lib 1.1 implements the old modes, so tree and
  fragment cases containing `select` are excluded from the differential comparison
  with a cited delta entry (replacing the narrower `hr`-in-select entry); the fixtures,
  `tests/lib/html/tree.sml` and the external corpus cover `select` instead.

### F7 — Tests

- `tests/lib/html/tree.sml`: a `foreign-content` group with the four observed inputs
  above, `<svg><foreignObject><style>` (HTML rules: raw text), `<![CDATA[` in HTML
  content (bogus comment), `<svg><clippath>` and `<svg viewbox definitionurl>` case
  adjustment, `xlink:href` on `<a>` vs on `<svg a>`, `</script>` in SVG, `<font color>`
  breakout, and `annotation-xml` with and without `encoding="text/html"`.
- `tests/lib/html/tokenizer.sml`: keep `TrackContext` and `RawSpec` tests; note in the
  test that `Html.parse` no longer uses `TrackContext`.
- `tests/fixtures/html5lib/`: add foreign raw-text and CDATA cases to
  `tree-construction/basic.dat` and a `#document-fragment` `svg path` case.
- Fuzzers in `tests/lib/html/diff_html5lib.sml` and `tests/runner/html5libconf.sml`:
  add `svg`, `math`, `title`, `style`, `foreignObject`, `annotation-xml`, `mi`,
  `<![CDATA[...]]>` and mixed-case SVG names to the alphabets.
- `knownHtml5lib11Delta`: re-verify each entry; remove any the new code makes
  unnecessary, and add the `select` entry (F6.4). Seeds 17 and 25 at `--fuzz 800` (the
  `select`-fragment `textarea` cases) are then covered by that entry; the foreign-content
  seeds must pass without one.
- Re-parse (F5): unit tests for a late `<meta charset>` after more than 1024 bytes of
  ASCII (in-place switch), after non-ASCII bytes (restart), naming the current encoding
  (confidence certain, no restart), UTF-16 and `x-user-defined` labels, the
  `http-equiv` form, string input (no effect), and `withAllowMetaEncodingChange false`.
  A fifth oracle surface in `diff_html5lib.sml` and the runner compares the final
  encoding and tree with html5lib's `HTMLParser().parse(bytes)` after a restart
  (html5lib always restarts, so the trees must agree; the in-place switch is invisible
  in the tree).
- Customizable `<select>` (F6): tests transcribed from the spec examples (a `button`
  with `selectedcontent`, rich `option` content, nested `select`, `select` in tables
  and in a `select` fragment, `optgroup`/`hr` interplay) in `tests/lib/html/tree.sml`,
  fixture cases in `tests/fixtures/html5lib/tree-construction/`, and validator,
  sanitizer and combinator cases in their suites.
- External corpus: run `bin/rune-external html5lib --dir <html5lib-tests checkout>`
  and record the pass count per file in this roadmap; the `tests10`–`tests12`,
  `foreign-fragment`, `svg`, `math` and `scripted` files are the ones this work targets.
  (The corpus is not in the tree; fetching it needs the user's go-ahead.)

### F8 — Docs and verification

- `HTML_STREAM`: the `TrackContext` doc comment says it is a heuristic for streaming
  extraction and that `Html.parse` drives the tokenizer from tree construction.
- `HTML_CONFIG`: `withAllowMetaEncodingChange` describes the implemented behaviour;
  `HTML`: `parseBytes` and friends mention the restart. `HTML_VALIDATE`, `HTML_SANITIZE`
  and `HTML_BUILD` for `selectedcontent`. Then `make docs`.
- `docs/plans/lib/html.md`: its list of 23 insertion modes becomes 21, with a pointer
  here.
- `docs/plans/lib/html.md` and `html-testing.md`: point at this roadmap where they
  describe the tokenizer modes and the open limitation.
- Gates: `bin/rune-test run lib/html lib/encoding lib/entities html/@stream-bound
  examples/html html5lib`; `bin/rune-external html5lib --oracle-check` and the fuzz
  seeds above; `make check-docs`; full `make check` where the host compilers are
  available (they are not visible in this worktree's sandbox).

## Outcome

Implemented on 2026-12-11; spec text as of the WHATWG HTML Living Standard "Last
Updated 11 December 2026".

- **F1–F3.** `lib/html/html_tokenizer.sml` is the internal `HtmlTokenizer`;
  `HtmlStream` opens it and adds the writer. `HtmlTokenizer.drive` runs the push
  decoder with a synchronous sink and a `control` record (`setState`,
  `setAllowCdata`); a start tag settles the next state and the last start tag before it
  is delivered, so the sink can override them. `HtmlTree` dispatches every token through
  the §13.2.6 tree-construction dispatcher and `processWithRules (tb, mode, tok)`; the
  raw-text and RCDATA algorithms set a pending switch the driver applies, and the
  driver allows CDATA when the adjusted current node is not HTML.
- **F4.** `HtmlTables.adjustSvgTagName`/`adjustSvgAttrName` (37 tags, 58 attributes),
  MathML `definitionURL`, foreign attribute namespaces only on SVG/MathML elements, the
  breakout list with `font` `color`/`face`/`size`, `</script>` in SVG, `annotation-xml`
  encodings and MathML text integration points.
- **F5.** `parseBytesWithErrors` (and `parseBinStream`, `parseFile*`, which read all
  bytes) parse with the sniffed confidence; a late `<meta>` naming another encoding while
  the confidence is tentative raises an internal `Reparse` and the parse runs again with
  that encoding as the transport encoding (certain). Strings and `HtmlStream` never
  restart.
- **F6.1 transcription summary.** The "in select" and "in select in table" modes and the
  select scope are gone (21 insertion modes); `select` is in the default scope list.
  "In body": `select` start tag ignored in a `select` fragment, else with a `select` in
  scope a parse error that pops to it, else inserted; `option` and `optgroup` with a
  `select` in scope generate implied end tags (except `optgroup` for `option`), else pop
  a current `option`; `hr` with a `select` in scope generates implied end tags; `input`
  ignored in a `select` fragment, else with a `select` in scope pops to it; `</select>`
  is in the block end-tag list. The `selectedcontent` algorithms ("update a select's
  descendant selectedcontent elements", "clone multiple options into a
  selectedcontent", "recalculate a selectedcontent element's disabledness", the
  "list of options" and the selectedness setting algorithm) were transcribed verbatim.
- **F6.2 `selectedcontent`.** The standard updates `selectedcontent` from the option and
  `selectedcontent` insertion, post-connection and children-parsed steps. Their final
  effect is computed in one pass over the finished tree (`applySelectedcontent`, before
  freezing): an enabled `selectedcontent` (exactly one `select` ancestor, no `option` or
  `selectedcontent` ancestor, not in template contents) gets the children of the first
  option with selectedness true, or with `multiple` a clone of every option of the list
  of options; clones leave out `script`, SVG `script`, `frame`, `iframe`, `embed` and
  `object`. A tree the adoption agency or foster parenting changes after an option's
  children were parsed could differ; no such case is known.
- **F6.3.** `HtmlValidate` checks the new `select`, `optgroup` and `option` content
  models and `misplaced-selectedcontent`; `HtmlBuild.selectedcontent`; `HtmlSanitize`
  needed no change (a test holds the clone to the sanitized option).
- **F6.4 and the delta table.** Cases with `<select` or a `select` container are
  excluded from the differential comparison; `x-user-defined` sniffing was added (html5lib
  1.1 keeps the label; the standard maps it to windows-1252), and so was a late `<meta>`
  naming UTF-16 (html5lib 1.1's `changeEncoding` maps it to UTF-8, then neither restarts
  nor marks the encoding certain; the standard changes to UTF-8). The fixture runner's
  encoding tests now parse with `withAllowMetaEncodingChange false`, since they hold the
  sniffing algorithm, not the restart.
- **F7.** Foreign-content, customizable-select, DOCTYPE and re-parse groups in
  `tests/lib/html/tree.sml` and `encoding_sniff.sml`; validator, sanitizer and
  combinator cases; six fixtures in `tree-construction/basic.dat`; foreign tags,
  attributes and CDATA in both fuzz alphabets; late-`<meta>` cases on the sniff surface
  (which compares the final encoding with html5lib's `documentEncoding` after its
  restart). The oracle's minidom serializer printed `href` for an HTML element's
  `xlink:href` (minidom splits the qualified name); it now prints the qualified name.
  `--oracle-check` and the 19 fuzz seeds at `--fuzz 800` pass with no foreign-content
  delta.
- **External corpus (html5lib-tests, commit `c5495c5`, 2026-11-05; run 2026-12-17).**
  `bin/rune-external html5lib --dir /tmp/html5lib-tests`: 7,172 cases (tokenizer, encoding
  and serializer suites; the corpus no longer holds tree-construction tests, which moved
  to web-platform-tests `html/syntax/parsing`). First run 7,091 pass; now every case passes
  except 28 processing-instruction cases (below), with the serializer suite skipped. Real
  bugs it found and this work fixed:
  - DOCTYPE name and identifiers: NULL was kept (now U+FFFD) and every non-ASCII character
    became NUL.
  - Named references: a legacy reference followed by a letter, digit or `=` in an attribute,
    and an unknown `&name;` that starts with a legacy name; the characters after a prefix
    match were dropped at `;`.
  - Numeric references: an unbounded accumulator raised `Overflow`; `&#x ` lost its `x`/`X`.
  - Comments: `<!-` in a comment lost the dash; NUL and non-ASCII characters in the script
    data escaped and double-escaped states.
  - The `<meta>` prescan was an approximation: it trimmed `http-equiv`, ended a non-`meta`
    tag at the first `>` even inside a quoted value, used a `<meta` that ran off the end of
    the input, accepted an unmatched quote in `content`, and lacked the XML-declaration
    fallback and the UTF-16 declaration check. It now follows 13.2.3.2 step by step
    (`HtmlEncoding.prescanBytes`), and a BOM beats a transport encoding.
  The corpus assumes a windows-1252 default and the whole parse (late `<meta>` restart), so
  the runner uses those for it, and skips `encoding/scripted` (needs `document.write`, E7).
  The serializer suite tests html5lib's own serializer (181 of 230 cases set
  `omit_optional_tags`; others quote only when needed, inject `<meta charset>`, strip
  whitespace), not the 13.3 algorithm, so it does not apply.
- **Processing instructions (implemented 2026-12-17).** The standard as of 17 December
  2026 tokenizes `<?target data?>` into a processing instruction token (13.2.5.72 to
  13.2.5.76) and inserts a node for it wherever it inserts a comment (13.2.6, "insert a
  processing instruction"; the same modes, in the same places, which `html_tree.sml` now
  mirrors). Done: `HtmlStream.ProcessingInstruction` token and
  `WriteProcessingInstruction` event; `Html.ProcessingInstruction` and
  `Html.DocProcessingInstruction` nodes with `type processing_instruction`;
  `ProcessingInstructionRole` for the pretty printer; serialization `<?target data?>`
  (13.3); the html5lib dump line `| <?target data>`; `textContent` ignores them;
  `HtmlXml` maps them to XML processing instructions (strictly validated by `toXml`,
  repaired or dropped by `toXmlCoerce`); the sanitizer always drops them;
  `HtmlBuild.processingInstruction`. A target that is `xml` or `xml-stylesheet`, or not a
  name, makes the bogus comment `?...`; the instruction of an input that ends inside it is
  dropped. One deviation: the data state says "append the current input character", but the
  web-platform-tests case `processing-instruction-parsing.html` (and the input stream rule
  that NULL becomes U+FFFD "for security reasons") has NULL in the data become U+FFFD, which
  the tokenizer does. Python html5lib 1.1 has the old bogus comment, so inputs with `<?`
  are a documented oracle delta. With it the html5lib-tests corpus passes entirely
  (7,172 of 7,172, the serializer suite apart).
- **Not done.** The re-parse surface compares encodings, not trees. `make check-docs`,
  `make test-lib-hosts` and `make check` need the host compilers, which this worktree's
  sandbox does not have; their parts that run without them (`runedoc --check`,
  `rune-doc-check docs-claims`/`docs-notes`, the `docs-consistency` tier but for its
  `docs/figures` plot artifacts, which fail in this sandbox before and after this work)
  pass.

## Risks

- **Mode refactor (F3, E3)** touches every insertion mode. Mitigation: land it before the
  driver switch, with the differential oracle and fuzz seeds as the gate.
- **Moving spec (F6).** Customizable select changed several times in 2024–2025; F6.1
  pins the text and date it was transcribed from, and the oracle cannot help there.
- **Restart cost (F5).** At most one restart per parse, over bytes already in memory.
- **Error positions.** Driven mode delivers characters earlier at markup declarations;
  spans must stay as they are. `tests/lib/html/errors.sml` is the gate.
- **Performance.** One callback per token replaces list building; `@stream-bound` and
  the HTML suites' timings are the check.

## Files

| File | Change |
|---|---|
| `lib/html/html_tokenizer.sml` | New internal `HtmlTokenizer` (F1, F2) |
| `lib/html/html_stream.sml` | Wrapper over `HtmlTokenizer` (F1) |
| `lib/html/html_stream_sig.sml` | `TrackContext` doc comment (F8) |
| `lib/html/library.build` | Lists `html_tokenizer.sml` (F1) |
| `lib/html/html_tree.sml` | Driver, `processUsingRules`, raw-text algorithms, foreign content, encoding change, select rules and `selectedcontent` (F3–F6) |
| `lib/html/html_encoding.sml` | Confidence carried out of `sniff`; shared `content` charset extraction (F5) |
| `lib/html/html_tables.sml` | SVG/MathML adjustment tables; `selectedcontent` (F4, F6) |
| `lib/html/html_validate.sml`, `html_sanitize.sml`, `html_build.sml` (+ signatures) | `select`/`selectedcontent` content models, allowlist, combinator (F6) |
| `lib/html/html_config_sig.sml`, `html_sig.sml` | Doc comments for the encoding change (F8) |
| `tests/lib/html/tree.sml`, `tokenizer.sml`, `encoding_sniff.sml`, `validate.sml`, `sanitize.sml`, `combinators.sml` | Regressions (F7) |
| `tests/lib/html/diff_html5lib.sml`, `tests/runner/html5libconf.sml`, `tests/fixtures/html5lib/**` | Fuzz alphabets, deltas, re-parse surface, fixtures (F7) |
| `docs/lib/html/**`, `docs/plans/lib/*.md` | Regenerated docs and cross-references (F8) |
