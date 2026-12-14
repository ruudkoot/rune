# Roadmap: XML 1.0 and 1.1, Namespaces, and the Information Set

Rune has libraries for JSON (`lib/json`), Markdown (`lib/markdown`), Unicode
(`lib/unicode`) and Wadler–Lindig pretty printing (`lib/pretty`), and it runs
Andreas Neumann's 2001 `fxp` XML 1.0 2nd-Edition monolith as a benchmark
(`examples/benchmarks/fxp`), but it has no XML library of its own.

This roadmap plans `lib/xml` together with three small, reusable companion
libraries (`lib/encoding`, `lib/uri` and `lib/entities`). Together they
deliver:

- **Strict XML 1.0 (Fifth Edition) and XML 1.1 (Second Edition) parsing**,
  in both non-validating and DTD-validating modes, with a forward-compatible
  configuration interface ready for a future lenient/recovery mode.
- **Namespaces in XML 1.0 (Third Edition) and Namespaces in XML 1.1 (Second
  Edition)**, plus XML 1.1 §2.13 Unicode normalization checking over
  `lib/unicode`.
- **W3C XML Entity Definitions for Characters (Third Edition)** in a shared
  `lib/entities` library that also retires `lib/markdown`'s private entity
  table, wired into `lib/xml` strictly through an explicit catalog/opt-in so
  strict well-formedness is never compromised.
- **Streaming parsing and writing** (`XmlStream`) that process
  multi-gigabyte XML documents in bounded memory, paired with a pure
  **XML Information Set (Second Edition) / XDM-ready SML '97 ADT** (`Xml`),
  a pure **Huet zipper cursor** (`XmlCursor`), lossless serialization,
  `lib/pretty` layout, Canonical XML, and validated **SML '97 document and
  fragment combinators** (`XmlBuild`).
- **Forward-compatibility with future XPath 3.1, XSLT, XQuery and XML Schema
  roadmaps**, without baking mutable parent pointers or schema engines into
  `lib/xml`.
- **Conformance and differential verification** against the W3C XML
  Conformance Test Suite (`xmlts20130923`), Expat, `fxp`, optional external
  validators (`xmllint`, `rxp`, `jing`), property-based round-trip and
  chunking laws (`lib/test/property`), bounded-memory benchmarks, and four
  example programs under `examples/xml/`.

Written on 2026-12-06 in the `xml_roadmap_documentation` worktree. The owner
decided `D1` to `D14` on 2026-12-06, every one as recommended. Implementation
progress is tracked in `## Status` below.

What it rests on:

- **The codebase.** Inspection of `lib/unicode`, `lib/pretty`, `lib/markdown`,
  `lib/json`, `lib/jsonrpc`, `lib/lsp`, `rune.plan`, `tools/generate`,
  `examples/benchmarks/fxp`, `scripts/install.sh`, `Makefile`,
  `tests/runner/libhosts.sml`, `tests/runner/exampleprojects.sml`,
  `tests/runner/tools.sml` and `tests/runner/docchecks.sml` (*Where we are*).
- **The specifications.** W3C XML 1.0 (5e), XML 1.1 (2e), Namespaces in XML
  1.0 (3e), Namespaces in XML 1.1 (2e), XML Information Set (2e), XML Entity
  Definitions for Characters (3e), XML Base (2e), `xml:id` (1.0), Canonical
  XML (1.0 / 1.1), XPath and XQuery Data Model 3.1 (XDM 3.1), RFC 3986,
  RFC 3987 and Unicode UAX #15 (*What the specifications say*).
- **The literature and existing implementations.** FXP (Standard ML), Xmlm,
  Markup.ml and TyXML (OCaml), xml-conduit, HaXml and xeno (Haskell),
  quick-xml and roxmltree (Rust), Expat, libxml2, RXP and Saxon, alongside
  Brüggemann-Klein's 1-unambiguous Glushkov automata and Huet's zipper
  (*What the literature and implementations do*).

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap | none | done 2026-12-06 |
| M1 | `lib/encoding`: streaming byte codecs, BOM sniffing and IANA charsets | M0 | done 2026-12-06 |
| M2 | `lib/uri`: RFC 3986 URIs, RFC 3987 IRIs and reference resolution | M0 | done 2026-12-06 |
| M3 | `lib/entities`: W3C `xml-entity-names` (3e), with `lib/markdown` moved onto it | M0 | done 2026-12-06 |
| M4 | `lib/xml` streaming core: XML 1.0 5e & 1.1 2e lexing, well-formedness, pull & incremental readers | M1 | done 2026-12-06 |
| M5 | Namespaces 1.0 3e & 1.1 2e, `xml:*` attributes and XML 1.1 §2.13 normalization checking | M2, M4 | done 2026-12-06 |
| M6 | Internal & external DTD processing, entity catalogs and Brüggemann-Klein Glushkov validation | M2, M3, M5 | done 2026-12-06 |
| M7 | Infoset SML '97 ADT (`Xml`) and pure Huet zipper (`XmlCursor`) | M5, M6 | done 2026-12-06 |
| M8 | Lossless serialization, `Pretty` layout, Canonical XML, streaming writer and `XmlBuild` combinators | M4, M7 | done 2026-12-06 |
| M9 | W3C `xmlconf` (`xmlts20130923`) conformance harness and differential oracles | M6, M7, M8 | done 2026-12-06 |
| M10 | Bounded-memory streaming proofs, throughput vs `fxp`, and `examples/xml/*` | M8, M9 | done 2026-12-06 |
| M11 | `runedoc` pages, Rune-target library verification (`make test-lib`, `check-cross`) and `make check` | M9, M10 | done 2026-12-06 |

`M1`, `M2` and `M3` have no mutual dependencies and can proceed in parallel
from the start. The owner decided `D1` to `D14` on 2026-12-06, every one as
recommended (*Decisions*).

## The request, and where this roadmap objects

The owner's draft brief, as written:

> - this is a draft roadmap to add an xml library to rune
>   - read critically and object where you disagree
> - the library should live under lib/xml
>   - build on lib/unidode and use or crate additional libraries for highly reusuable parts
>   - example programs under rune/examples/xml
> - should support both versions:
>   - xml 1.0 5e (https://www.w3.org/TR/xml/)
>   - xml 1.1 2e (https://www.w3.org/TR/xml11/)
>   - in the future we may add the option for lenient parsing to ensure we have a config record for this but in the intial version we only do strict parsing of the 1.0 and 1.1 versions
> - as the additional specs:
>   - https://www.w3.org/TR/xml-entity-names/
>   - https://www.w3.org/TR/xml-names/
>   - https://www.w3.org/TR/xml-names11/
>   - https://www.w3.org/TR/xml-infoset/
> - to be done in future roadmaps. not needed to be done now. but keep in mind
>   - xslt
>   - xpath (https://www.w3.org/TR/xpath-31/)
>   - xquery
>   - xml schema
> - library scope
>   - streaming parsing of xml (to support extremely large documents in small amount of memory)
>   - parsing xml into an sml97 adt (may be build on top of the streaming parser)
>   - xml printing and pretty printing
>   - sml97 combinators to create xml fragments and documents
> - testing
>   - we can test against well-known xml conformance datasets and validators
>   - we can test against well-knonw xml implementation

| The brief asks | Answered in |
|---|---|
| Read critically and object where you disagree | *Critical objections and refinements* below; D1–D14 |
| Library under `lib/xml`, built on `lib/unicode`, plus reusable companion libraries | D1, *Architecture and public interfaces*, M1–M3 |
| Example programs under `examples/xml` | *Example programs*, M10 |
| Strict XML 1.0 5e and XML 1.1 2e, with config prepared for future lenient mode | D3, D4, *What the specifications say*, M4–M6 |
| `xml-entity-names`, `xml-names`, `xml-names11`, `xml-infoset` | D2, D7, D11, M3, M5, M7 |
| Keep future XSLT, XPath 3.1, XQuery and XML Schema in mind | *Forward-compatibility with XDM 3.1*, D7, D11, M7 |
| Streaming parsing for extremely large documents in small memory | D5, D8, D10, M4, M10 |
| Parsing XML into an SML '97 ADT (built on the streaming parser) | D11, M7 |
| XML printing and pretty printing | D12, M8 |
| SML '97 combinators for XML fragments and documents | D13, M8 |
| Testing against conformance datasets, validators and implementations | D14, *Testing and verification*, M9–M11 |

### Critical objections and refinements

The brief is sound in its overall scope, but seven places require pushback or
sharpening before implementation begins.

1. **Objection: `xml-entity-names` must not be predeclared in strict XML 1.0 or 1.1 parsing (`D2`).**
   In XML 1.0 5e (§4.6) and XML 1.1 2e (§4.6), **only five** general
   entities are predefined: `lt`, `gt`, `amp`, `apos` and `quot`. Under
   §4.1 *WFC: Entity Declared*, referencing `&nbsp;`, `&mdash;` or `&alpha;`
   without an `<!ENTITY ...>` declaration in the DTD is a **fatal
   well-formedness error** (except in non-validating mode when an unread
   external subset may have declared it, in which case Infoset §2.5 requires
   an *unexpanded entity reference information item*, never silent HTML/MathML
   expansion). Predeclaring the 2,125+ entities of `xml-entity-names` by
   default would violate strict XML and fail hundreds of W3C `xmlconf`
   `not-wf` cases.
   *Resolution:* Put `xml-entity-names` (3e) into a reusable `lib/entities`
   library (immediately shared by `lib/markdown`, deleting its private 68 KiB
   `MarkdownEntities` table), and integrate it into `lib/xml` in two strictly
   conformant ways: (a) an offline W3C Public/System DTD catalog
   (`XmlConfig.W3cCatalog`) that resolves standard `.ent` external subsets
   without network access, and (b) an explicit opt-in `predefinedEntities`
   configuration list whose default is empty (`[]`).

2. **Objection: XML 1.0 5e and XML 1.1 2e directly contradict each other on `<?xml version="1.2"?>` (`D3`).**
   XML 1.0 Fifth Edition widened `[26] VersionNum` from `'1.0'` to
   `'1.' [0-9]+`, instructing a pure 1.0 5e processor to accept `version="1.2"`
   as XML 1.0. XML 1.1 Second Edition (§2.8) defines `[26] VersionNum ::= '1.1'`
   and mandates that any version other than `1.0` or `1.1` is a **fatal
   error** for a processor that implements XML 1.1. Both rules are actively
   tested in W3C `xmlconf` (`eduni/errata-4e` vs `eduni/xml-1.1`).
   *Resolution:* Do not pretend one rule satisfies both specs. Expose
   `version_mode = Auto | Force1_0 | Force1_1 | Strict1_0_5e`: `Auto`
   (default) routes `1.0` (or omitted XMLDecl) to XML 1.0 5e, `1.1` to XML
   1.1 2e, and rejects `1.2+` as a fatal error per XML 1.1 §2.8;
   `Strict1_0_5e` activates pure XML 1.0 5e `1.x` fallback when explicitly
   requested.

3. **Objection: "Pretty-printing XML" is semantically lossy unless tightly constrained (`D12`).**
   In JSON (`lib/json`), whitespace outside strings carries no meaning, so
   `Json.encode` and `Json.encodeIndented` decode to identical values. In
   XML, **all character data inside element content is part of the
   Infoset** (§2.10). Indenting `<p>Hello <em>world</em>!</p>` inserts
   newlines and spaces into mixed content, alters XPath `string(.)` and
   `text()`, and breaks `xml:space="preserve"`. A second common serializer
   bug breaks round-tripping even without pretty-printing: writing literal
   `\t`, `\n` or `\r` inside attribute values loses them to §3.3.3
   attribute-value normalization (`#x20`) on re-parse.
   *Resolution:* Make exact, lossless serialization (`Xml.toString` /
   `Xml.write`, escaping `\t`, `\n`, `\r` in attributes as `&#x9;`, `&#xA;`,
   `&#xD;`, `]]>` in text as `]]&gt;`, and XML 1.1 `RestrictedChar` controls
   as `&#x...;`) the default; constrain `Xml.pretty` / `Xml.toDoc` (built on
   `lib/pretty`) to never re-indent inside `xml:space="preserve"` subtrees or
   mixed-content elements; and provide Canonical XML (James Clark's `xmlconf`
   canonical format plus W3C C14N 1.0/1.1) for deterministic normalized
   output.

4. **Objection: A flat public SML '97 `config` record will break every caller when lenient parsing is added (`D4`).**
   The brief asks for a config record so lenient parsing can be added later.
   Standard ML '97 has no functional record-update syntax (`{cfg with ...}`),
   flexible record patterns (`{mode, ...}`) fail to elaborate without a
   locally known full width, and adding a single field to an exported record
   type breaks every record literal and pattern match in client code.
   *Resolution:* Make `XmlConfig.config` an **abstract type** with
   `XmlConfig.default`, composable functional modifiers (`withVersionMode`,
   `withValidation`, `withNamespaces`, `withResolver`, `withLimits`,
   `withMode`, ...), and read-only accessors (`modeOf`, `versionModeOf`,
   `validationOf`, `namespacesOf`, `limitsOf`). Reserve
   `datatype mode = Strict` from `M4` so future lenient recovery plugs in as
   `Lenient of lenient_options` with zero breaking changes to existing
   callers.

5. **Objection: Future XPath 3.1, XSLT, XQuery and XML Schema impose hard constraints on the ADT *today* (`D7`, `D11`).**
   A naive `datatype node = Elem of string * (string * string) list * node list | Text of string`
   cannot back XPath 3.1 / XDM 3.1 (`https://www.w3.org/TR/xpath-datamodel-31/`)
   or Infoset (2e):
   - Infoset §2.2 and XPath `@*` separate `[namespace attributes]` (`xmlns`,
     `xmlns:*`) from ordinary `[attributes]`; mixing them breaks `@*` and
     XSD attribute wildcards.
   - Dropping namespace prefixes or `[namespace attributes]` after expanding
     element names makes it impossible to resolve QNames inside attribute
     values and text (`<xsl:template match="p:item">`, `<xs:element type="tns:Foo"/>`).
   - Prolog and epilog comments and processing instructions are children of
     the Document node (`/comment()`, `/processing-instruction()`).
   - XDM 3.1 (§6.7) forbids empty `Text ""` nodes and adjacent `Text`
     siblings, and merges CDATA sections into character data.
   - `fn:base-uri()` and `fn:id()` require `xml:base` resolution and
     attribute types (`ID`/`IDREF` from DTDs and `xml:id`).
   - XPath needs parent, ancestor and sibling axes, yet embedding cyclic
     parent `ref` pointers in the ADT destroys SML '97 immutability, pattern
     matching and polymorphic equality (`=`).
   *Resolution:* Keep `Xml.document`, `Xml.element` and `Xml.node` pure,
   cycle-free, **equality-admitting** SML '97 values with expanded `qname`s
   (retaining `prefix`), separate `namespaces` and `attributes`, prolog and
   epilog `misc` lists, DTD notation/unparsed-entity/attribute-type metadata,
   and XDM-coalesced non-empty `Text` nodes. Pair them with a pure **Huet
   zipper (`XmlCursor`)** providing O(1) parent/sibling movement, all 13
   XPath axes, `inScopeNamespaces`, `resolveQName`, `baseUri` and `findById`.

6. **Objection: Strict XML 1.0 / 1.1 parsing is still vulnerable to XXE and Billion Laughs unless bounded in `config` (`D8`, `D9`, `D10`).**
   A 1 KiB strictly well-formed internal DTD (`<!ENTITY a "&b;&b;...">`)
   expands to gigabytes of text, and external `SYSTEM` entities trigger
   arbitrary local file reads or network requests if resolved implicitly.
   *Resolution:* `lib/xml` must perform **no implicit filesystem or network
   I/O** (`resolver = Deny` by default; callers opt into `W3cCatalog` or
   supply a `Custom` resolver callback) and must enforce configurable
   resource bounds (`maxElementDepth`, `maxEntityDepth`,
   `maxEntityExpansions`, `maxExpandedBytes`, `maxAttributes`,
   `maxTokenBytes`, `maxDtdStates`) from `M4` onward.

7. **Objection: Streaming multi-gigabyte XML in SML '97 has three non-obvious pitfalls, and `lib/unicode` must not absorb XML or entity tables (`D1`, `D5`, `D8`, `D10`).**
     - **31-bit integer overflow:** On 32-bit SML/NJ (`smlnj32`,
     `Int.maxInt = SOME 1073741823`), tracking stream byte offsets or
     expanded bytes in `int` raises `Overflow` at 1.07 GiB. Because Poly/ML's
     Basis lacks `Int64`, all stream offsets and byte counters use
     `IntInf.int` (present on all seven SML systems, with explicit `IntInf`
     operations per [building.md](../../building.md)), keeping inner chunk
     indices in fast `int`.
   - **Giant single text nodes:** Coalescing a 2 GiB `<payload>` into one
     `Characters` string blows up heap even in a pull parser. Raw streaming
     must emit bounded text chunks when `coalesceText = false`, while
     Infoset/ADT building coalesces text (subject to `maxTokenBytes` when
     configured).
   - **DTD `ID`/`IDREF` memory bound:** Non-validating streaming runs in
     $O(\text{depth} + |\text{DTD}|)$ memory and Glushkov content-model
     validation needs only one DFA state integer per open element, **except**
     `VC: ID` and `VC: IDREF`, which inherently require remembering every
     seen `ID`/`IDREF` across the document ($O(|\text{IDs}|)$ memory).
     Non-validating streaming must therefore remain the default, with DTD
     validation opt-in.
   - **Keep `lib/unicode` untouched:** Every file in `lib/unicode` is in
     `rune.plan` (compiled by all seven SML hosts to build the compiler).
     XML 1.0 5e and XML 1.1 2e replaced the old Unicode 2.0 Appendix B
     character tables with 24 fixed code-point ranges (`NameStartChar` /
     `NameChar`). Adding multi-kilobyte encoding or entity tables to
     `lib/unicode` would slow every compiler bootstrap for zero benefit to
     the compiler; they belong in standalone libraries (`lib/encoding`,
     `lib/uri`, `lib/entities`).

## Where we are

What the inspected tree already provides:

| Component | Current state in Rune | Relevance to this roadmap |
|---|---|---|
| `lib/unicode` ([README.md](../../../lib/unicode/README.md)) | Strict `Utf8` (`decode`, `encode`, `isScalar`, `isValid`), `Normalize` (`nfc`, `nfd`, `quickCheck`, `isNFC`, `combiningClass`, Unicode 18.0.0), `DisplayWidth`, `Grapheme`, `Identifier`, `UnicodeSecurity`, `CodePoint`. Listed in `rune.plan`. | `lib/xml` and `lib/encoding` build directly on `Utf8`; XML 1.1 §2.13 normalization checking uses `Normalize.quickCheck`, `Normalize.isNFC` and `Normalize.combiningClass`. `lib/unicode` itself needs no changes. |
| `lib/pretty` ([pretty_sig.sml](../../../lib/pretty/pretty_sig.sml)) | Wadler–Lindig `'a Pretty.doc` with `group`, `nest`, `align`, `break`, `sequence`, `bound`, `annotate`, `render`, `renderWith`. | Backs `Xml.toDoc` and `Xml.pretty`, including syntax-role annotations for terminal/REPL display just as `Markdown.toDoc` does. |
| `lib/markdown` ([entities.sml](../../../lib/markdown/entities.sml)) | Private 2,132-line `MarkdownEntities.table` (2,125 HTML5/W3C entities), generated by `bin/rune-generate entities` from `tools/generate/data/html-entities-v1.tsv` ([fixtures.sml](../../../tools/generate/fixtures.sml)). | Demonstrates both the pinned-SHA-256 pure-SML generator workflow ([tools/generate/README.md](../../../tools/generate/README.md)) and an immediate consumer to migrate onto `lib/entities` in `M3`. |
| `lib/json` ([json_sig.sml](../../../lib/json/json_sig.sml)) and `lib/jsonrpc` ([framing_sig.sml](../../../lib/jsonrpc/framing_sig.sml)) | Strict UTF-8 `Json` parser with `maxDepth`, plus pure incremental `Framing.feed : reader * string -> string list * reader` with `Limit` bounds. | Sets Rune's conventions for strict data-format signatures, resource limits and pure incremental chunk feeding. |
| `lib/lsp` ([uri_sig.sml](../../../lib/lsp/uri_sig.sml)) | `LspUri` handles LSP client URIs and POSIX/Windows file-path conversion (including Windows WTF-8). | Specialized to LSP file paths; does not implement RFC 3986 §5.2 relative reference resolution (`resolve`) or RFC 3987 IRI syntax needed by XML Base, Infoset `[base URI]` and Namespaces 1.1. |
| `examples/benchmarks/fxp` ([PROVENANCE.md](../../../examples/benchmarks/fxp/PROVENANCE.md)) & [fxp.sml](../../../tools/generate/fxp.sml) | Andreas Neumann's 2001 FXP 1.4.4 monolith (778 KiB): XML 1.0 2nd Edition only, SAX push functors, 32-bit `UniChar.Vector` strings. Accompanied by a deterministic XML workload generator (8 KiB / 1.2 MiB / 4.8 MiB). | Useful as an SML-to-SML differential oracle for XML 1.0 and as a throughput/allocation baseline in `M9` and `M10`. |
| Library build, docs, install & test runner | `library.build` (`requires`, `exports`, [build.md](../../build.md)); `scripts/install.sh` ([install.sh](../../../scripts/install.sh)) automatically installs every `lib/*/library.build`; `Makefile` (`REPL_LIBS`, `DOC_LIBS`, `DOCS_OVERVIEW`) and `tests/runner/tools.sml` wire `runedoc` ([doc-comments.md](../../doc-comments.md)), `lib-basis-check` and `lib-examples`. | Each new library registers in `Makefile`, `tests/runner/tools.sml` and `tests/runner/libhosts.sml` ([libhosts.sml](../../../tests/runner/libhosts.sml)) for `make test-lib`, `make docs` and `make test-lib-hosts`. |
| Example inventory ([exampleprojects.sml](../../../tests/runner/exampleprojects.sml)) | `ExampleProjects` scans `examples/*.sml` and `examples/<dir>/*.build`; library-using examples in subdirectories require `.build` entrypoints listed in `ExampleProjects.projects` (`gate = Ordinary`). | Every project under `examples/xml/` gets compiled across all seven SML compilers (`check-cross`) once registered. |
| Baseline machine XML tools | `python3` with `xml.parsers.expat` (`expat_2.6.1`), `xml.sax` and `xml.etree.ElementTree` is installed in the standard environment; `xmllint`, `rxp`, `jing` and `saxon` are not pre-installed. | `expat` via `python3` serves as an always-available differential oracle in `test-lib`; `xmllint`, `rxp`, `jing` and `saxon` integrate as optional `Test.requires` / `bin/rune-external` oracles. |

**Portability rules (`AGENTS.md`, [building.md](../../building.md)).** Every
library under `lib/` besides `lib/language/haskell` must be pure SML '97 over
the Basis Library: no `_prim`, ASCII-only source files in `lib/`, no reliance
on `Int` width (must work on 31-bit `smlnj32` as well as 64-bit Rune/MLton),
deterministic iteration, and **never working around bugs of non-Rune SML
compilers** (host failures are documented as `HOST-BUG` in
`tests/lib/deviations.txt` with a report under `docs/bugreport/`).

## What the specifications say

### XML 1.0 (Fifth Edition) vs XML 1.1 (Second Edition)

| Aspect | XML 1.0 (5th Edition, 26 Nov 2008) | XML 1.1 (2nd Edition, 16 Aug 2006) | Implementation consequence |
|---|---|---|---|
| `XMLDecl` presence | Optional; omitted XMLDecl means XML 1.0 | Mandatory (`<?xml version="1.1"...?>`); no XMLDecl means 1.0 | Auto-detection checks `XMLDecl` first, defaulting to `V1_0`. |
| `[26] VersionNum` | `'1.' [0-9]+` (unknown `1.x` treated as 1.0 by a pure 1.0 5e processor) | `'1.1'` only; any version other than `1.0` or `1.1` is a fatal error (§2.8) | Controlled by `XmlConfig.version_mode` (`Auto` rejects `1.2+`; `Strict1_0_5e` accepts `1.x` as 1.0). |
| `[2] Char` | `#x9 \| #xA \| #xD \| [#x20-#xD7FF] \| [#xE000-#xFFFD] \| [#x10000-#x10FFFF]` | `[#x1-#xD7FF] \| [#xE000-#xFFFD] \| [#x10000-#x10FFFF]` (`#x0` still forbidden everywhere) | Version-parameterized `XmlName.isChar (v, cp)`. Surrogates, `#x0`, `#xFFFE`, `#xFFFF` are fatal in both versions, raw or via `&#...;`. |
| `[2a] RestrictedChar` | None (`#x1-#x8, #xB-#xC, #xE-#x1F` forbidden everywhere; C1 `#x7F-#x9F` allowed raw and via `&#...;`) | `[#x1-#x8] \| [#xB-#xC] \| [#xE-#x1F] \| [#x7F-#x84] \| [#x86-#x9F]` — **forbidden raw**, **allowed only via `&#...;`** | Scanner rejects raw `RestrictedChar` in 1.1 (note `#x85` NEL is excluded because it is an EOL), while character-reference decoder accepts them in 1.1 and rejects C0 controls in 1.0. |
| End-of-line handling (§2.11) | `#xD #xA` -> `#xA`; standalone `#xD` -> `#xA`. `#x85` and `#x2028` are ordinary chars. | `#xD #xA`, `#xD #x85`, `#x85`, `#x2028`, and standalone `#xD` -> `#xA`. | Runs in the pre-parse input filter per active entity's version, *before* markup lexing and *never* on the output of character references (`&#xD;`, `&#x85;`, `&#x2028;`). |
| `[4] NameStartChar` & `[4a] NameChar` | Unified 24-range definition (Appendix B obsolete in 5e) | Identical 24-range definition | Single table: 128-byte ASCII lookup + 15 range tests for `NameStartChar` and +6 for `NameChar`. Note: `xmlconf` marks old pre-5e Appendix B tests with `EDITION="1 2 3 4"`. |
| External entity versions (§4.3.4) | XML 1.0 document **must reject** an XML 1.1 external entity | XML 1.1 document **may** include XML 1.0 or 1.1 external entities; entity without version in `TextDecl` (or no `TextDecl`) defaults to 1.0 | Each entry on the entity input stack carries its own `version`, EOL filter and `RestrictedChar` rule. |
| Normalization checking (§2.13) | Not specified | Processors **should** provide an option to verify *fully-normalized* form (W3C CharMod-Norm: NFC + no construct starting with a composing character) | Enabled by `XmlConfig.withCheckNormalization true`, implemented via `Normalize.quickCheck`, `Normalize.isNFC` and `Normalize.combiningClass`. |
| Attribute-value normalization (§3.3.3) | Literal `#x9`, `#xA`, `#xD` (post-EOL) -> `#x20`; `&#...;` expands to literal char (not normalized to `#x20`); non-`CDATA` declared types additionally trim leading/trailing `#x20` and collapse `#x20+` runs | Same algorithm over XML 1.1 post-EOL characters | Requires tracking whether each character came from a character reference vs literal/entity expansion, and consulting DTD `ATTLIST` type (`CDATA` vs non-`CDATA`). |
| Character encodings (§4.3.3 & Appendix F) | UTF-8 and UTF-16 (BE & LE) mandatory; BOM mandatory for UTF-16, optional for UTF-8; EncodingDecl/BOM/transport conflicts are fatal | Same | Handled by `lib/encoding` + XML Appendix F byte sniffer before decoding `XMLDecl`/`TextDecl`. |

### Namespaces in XML 1.0 (Third Edition) vs Namespaces in XML 1.1 (Second Edition)

| Aspect | Namespaces in XML 1.0 (3e, 8 Dec 2009) | Namespaces in XML 1.1 (2e, 16 Aug 2006) |
|---|---|---|
| Local names & prefixes | `NCName` (`Name` minus `':'`); PI targets, entity names and notation names must also be `NCName`s (`<?a:b?>` is namespace-ill-formed) | Identical |
| Default namespace undeclaring (`xmlns=""`) | Legal; unprefixed elements revert to no namespace (`uri = NONE`) | Identical |
| Prefix undeclaring (`xmlns:p=""`) | **Fatal namespace error** | **Legal**; removes prefix `p` from the in-scope bindings of that element and its descendants |
| Namespace identifier syntax | RFC 3986 URI reference (relative URI references deprecated; exact code-point comparison, no percent-decoding) | RFC 3987 IRI reference (exact code-point comparison, no percent-decoding or Unicode normalization) |
| Reserved `xml` prefix | Bound by definition to `http://www.w3.org/XML/1998/namespace`; may be redeclared only to that exact URI; no other prefix may bind it | Identical |
| Reserved `xmlns` prefix | Bound by definition to `http://www.w3.org/2000/xmlns/`; **must never** be declared (`xmlns:xmlns=...`), and no prefix or default `xmlns` may bind that URI | Identical |
| Attribute scoping & uniqueness | Start-tag `xmlns` / `xmlns:*` declarations apply to the start-tag itself regardless of attribute order (`<e a:x="1" xmlns:a="urn:u"/>`). Unprefixed attributes have `uri = NONE`. Expanded `(uri, localName)` must be unique (`NSC: Attributes Unique`). | Identical |

### XML Information Set (Second Edition), XML Base (2e) and `xml:id` (1.0)

Every one of the eleven Information Item kinds defined by the XML Information
Set (Second Edition, 4 Feb 2004) has a concrete representation across
`XmlStream`, `Xml` and `XmlCursor`:

| Infoset Information Item | Infoset § | Representation in `lib/xml` |
|---|---|---|
| Document | §2.1 | `Xml.document` (`version`, `encoding`, `standalone`, `baseUri`, `prolog`, `doctype`, `root`, `epilog`) |
| Element | §2.2 | `Xml.element` (`name : qname`, `namespaces`, `attributes`, `children`) |
| Attribute | §2.3 | `Xml.attribute` (`name : qname`, `value`, `attrType`, `specified`; `xmlns` declarations held separately in `namespaces`) |
| Processing Instruction | §2.4 | `Xml.PI {target, data}` / `Xml.PrologPI {target, data}` |
| Unexpanded Entity Reference | §2.5 | `Xml.UnexpandedEntity name` (emitted only in non-validating mode when an external subset was unread and a general entity reference in content is undeclared) |
| Character | §2.6 | UTF-8 scalars coalesced into `Xml.Text string` (with `ignorable` element-content-whitespace flag available on `XmlStream.Characters`) |
| Comment | §2.7 | `Xml.Comment string` / `Xml.PrologComment string` |
| Document Type Declaration | §2.8 | `Xml.doctype_decl` (`name`, `publicId`, `systemId`, `notations`, `unparsedEntities`) |
| Unparsed Entity | §2.9 | `XmlDtd.unparsed_entity_info` on `doctype_decl` |
| Notation | §2.10 | `XmlDtd.notation_info` on `doctype_decl` |
| Namespace | §2.11 | Reconstructed on demand via `XmlCursor.inScopeNamespaces` from ancestor `namespaces` declarations plus implicit `xml` binding |

`xml:base` (XML Base 2e, 28 Jan 2009) is resolved along the element stack
using `Uri.resolve` (`lib/uri`); `xml:space` (`"default"` | `"preserve"`) and
`xml:lang` inherit down `XmlCursor`; and `xml:id` (1.0, 9 Sep 2005) assigns
`attrType = XmlDtd.Id` and enforces `NCName` / uniqueness checking when
`xmlIdProcessing` is active.

### XML Entity Definitions for Characters (Third Edition)

W3C *XML Entity Definitions for Characters (Third Edition, 7 Mar 2023)*
(`https://www.w3.org/TR/xml-entity-names/`) defines the canonical character
entity collections generated from David Carlisle's master `unicode.xml`:
the flattened 2,125-entry HTML+MathML set (`htmlmathml-f.ent` / HTML5 named
character references), the full combined `w3centities-f.ent` set, and the
modular ISO 8879 / ISO 9573-13 / XHTML 1.0 / MathML `.ent` subsets.

One subtle specification fact shapes the SML type: **several W3C character
entities expand to two Unicode scalar values** (for example `bne` ->
`U+003D U+20E5`, `fjlig` -> `U+0066 U+006A`, `ThickSpace` ->
`U+205F U+200A`). Entity tables must therefore map `string -> string` (UTF-8
byte strings), never `string -> int` (single code points).

### Forward-compatibility with XDM 3.1 (XPath 3.1, XSLT, XQuery and XML Schema)

Although XPath 3.1 (`https://www.w3.org/TR/xpath-31/`), XSLT, XQuery and XML
Schema are separate future roadmaps, their shared data model — **XDM 3.1**
(`https://www.w3.org/TR/xpath-datamodel-31/`) — relies on properties that are
expensive or impossible to retrofit onto a naive XML library. `lib/xml`
guarantees every prerequisite up front:

| XDM 3.1 / future consumer requirement | How `lib/xml` satisfies it now |
|---|---|
| 7 node kinds (Document, Element, Attribute, Namespace, Text, Comment, PI) | Distinct types/constructors across `Xml.document`, `Xml.element`, `Xml.attribute`, `XmlStream.ns_decl`, `Xml.Text`, `Xml.Comment`, `Xml.PI`. |
| No empty `Text ""` and no adjacent `Text` siblings; CDATA transparent | Enforced by both the `Xml` tree builder and `XmlBuild.frag`. |
| `@*` excludes `xmlns` / `xmlns:*`, while `namespace::` and QNames-in-content (`xs:QName`, `match="p:x"`) need in-scope prefix maps | `namespaces` stored separately from `attributes` on every `Xml.element`; `XmlCursor.inScopeNamespaces` and `XmlCursor.resolveQName (c, {useDefault}, qstr)` resolve both defaulted (element/type) and non-defaulted (attribute/variable) QNames. |
| 13 XPath navigation axes (`parent`, `ancestor`, `preceding-sibling`, `following-sibling`, `preceding`, `following`, ...) and document order | `XmlCursor` provides O(1) Huet-zipper movement and document-order axis traversals without cyclic `ref`s in `Xml.node`. |
| `fn:base-uri()`, `fn:lang()`, `fn:id()`, `fn:idref()`, `fn:unparsed-entity-uri()` | `XmlCursor.baseUri`, `XmlCursor.xmlLang`, `XmlCursor.findById`, DTD `attrType` (`Id`/`IdRef`/`IdRefs`), `xml:id`, and `doctype_decl.unparsedEntities`. |
| `xsl:strip-space` / `xml:space="preserve"` | `XmlCursor.preserveSpace` plus `XmlStream.Characters {ignorable, ...}` for DTD element-content whitespace. |
| Schema validation diagnostics and PSVI annotations (future XML Schema) | `XmlStream` delivers exact `XmlPos.span` on every event so a future schema validator can stream-validate directly over `XmlStream` or attach a side-table keyed by path/preorder index without mutating `Xml.node`. |

## What the literature and implementations do

### In Standard ML

- **FXP 1.4.4** (Andreas Neumann, University of Trier, 1999–2001; vendored as
  a benchmark in `examples/benchmarks/fxp`): A full DTD-validating XML 1.0
  2nd-Edition parser written in SML '97 using a functorized SAX push-hook
  interface (`Hooks`), 32-bit `word vector` (`UniChar.Vector`) text buffers,
  internal encoding/URI modules, and Glushkov/Berry–Sethi content-model
  automata. *Lesson for Rune:* FXP's Glushkov DTD validation and thorough
  conformance are admirable, but representing every string as a 32-bit word
  vector quadruples memory and cuts off interop with `Basis.String`,
  `lib/unicode` and `lib/pretty`; SAX functor hooks force callers into
  mutable-`ref` state machines; and FXP stops at XML 1.0 2nd Edition (no 5e,
  no 1.1, no Namespaces 1.1, no combinators or pull streaming).
- **SML/NJ `smlnj-lib` (`HTML4`, `XML`)**: Provides tree parsing and printing
  for simple XML/HTML documents, but lacks XML 1.1, full Namespaces 1.0/1.1,
  DTD validation and bounded-memory streaming.

### Elsewhere

- **OCaml — `Xmlm` (Daniel Bünzli), `Markup.ml` (Anton Bachin) and `TyXML`:**
  `Xmlm` pioneered the clean functional pull-signal API (`signal` stream
  following a strict depth-first tree grammar with automatic namespace
  expansion and symmetric `input`/`output` codecs). `Markup.ml` adds
  non-blocking incremental streaming and strict encoding handling. `TyXML`
  demonstrates composable, injection-safe combinators.
- **Haskell — `xml-conduit` (Michael Snoyman), `HaXml` (Wallace & Runciman,
  ICFP '99) and `xeno`:** `xml-conduit` pairs a streaming `Event` parser with
  an Infoset-aligned `Document` ADT and a pure zipper (`Text.XML.Cursor`)
  that makes navigating XML trees effortless in functional code. `xeno`
  demonstrates fast ASCII scanning over UTF-8 byte slices without per-byte
  allocation.
- **Rust — `quick-xml` and `roxmltree`:** `quick-xml` shows how a pull reader
  with configurable chunk buffering handles multi-gigabyte XML at high speed;
  `roxmltree` demonstrates compact namespace-aware read-only trees built for
  XPath.
- **C and Java — Expat (James Clark), `libxml2`, RXP (Richard Tobin) and
  Saxon (Michael Kay):** Expat sets the industry standard for streaming push
  state machines and entity-amplification accounting (defending against
  Billion Laughs with an explicit amplification factor + byte cap). Richard
  Tobin's RXP is the reference validator for XML 1.0 5e, XML 1.1 2e and
  Namespaces 1.0/1.1 (Tobin authored the `eduni` suites in `xmlconf`).
  Saxon's XDM architecture highlights QName interning and retaining prefix
  plus in-scope namespaces.

### Core algorithms adopted

- **Brüggemann-Klein (1993, *Regular Expressions into Finite Automata*,
  Theoretical Computer Science 120(2)):** XML 1.0 §3.2.1 and Appendix E
  define *deterministic* (1-unambiguous) DTD content models using
  Brüggemann-Klein's exact criterion. Numbering each symbol occurrence $1..m$
  and computing `nullable`, `firstpos`, `lastpos` and `followpos` detects
  ambiguity (two distinct positions with the same element name reachable in
  `firstpos` or any `followpos(i)`) in $O(m^2)$ time and produces a
  deterministic Glushkov automaton directly, with at most $m+1$ states and
  no exponential subset construction. During streaming validation, each open
  element on the stack holds a single `int` state index!
- **Huet (1997, *The Zipper*, JFP 7(5)):** A pure functional cursor storing
  the focused node plus a path of `(parentElementContext, leftSiblingsRev,
  rightSiblings)` frames gives $O(1)$ movement up, down, left and right while
  maintaining immutable equality-admitting trees.
- **Wadler (2003) & Lindig (2000):** Already implemented in `lib/pretty`
  (`Pretty.doc`), reused directly for `Xml.toDoc` and `Xml.pretty`.

## Architecture and public interfaces

### Library dependency graph

```
                      lib/basis
             ┌───────────┴───────────┐
             ▼                       ▼
        lib/unicode             lib/entities ──────────► lib/markdown
      ┌──────┼──────┐                │                 (retires private
      ▼      ▼      ▼                │                   entities.sml)
lib/encoding lib/uri lib/pretty      │
      └──────┴──┬───┴────────────────┘
                ▼
             lib/xml
   (XmlPos, XmlName, XmlDtd, XmlConfig,
    XmlStream, Xml, XmlBuild, XmlCursor)
```

- `lib/unicode` is **untouched**, so `rune.plan` (the bootstrap compiler's
  source list) does not change.
- Every new library uses a `library.build` header with explicit `requires`
  and `exports`, ASCII identifiers, and `demand` loading ([build.md](../../build.md)).
- Inside `lib/xml`, module dependencies are strictly acyclic:
  `XmlPos` -> `XmlName` -> `XmlDtd` -> `XmlConfig` -> `XmlStream` -> `Xml` ->
  `XmlBuild` and `XmlCursor`.

### Performance and memory invariants

- **UTF-8 fast path:** Internal text is strict UTF-8 `string` throughout. The
  scanner advances over ASCII runs (`< 0x80`) inside `Word8VectorSlice.slice`
  / `Substring.substring` using byte checks without per-character decoding,
  invoking `Utf8.decode` only for bytes `>= 0x80`.
- **Per-parser QName interning:** A bounded string/QName intern table inside
  each parser instance reuses shared `string` and `qname` allocations across
  millions of repeated tags in large streaming documents.
- **31-bit safe positions:** Stream byte offsets and entity-expansion byte
  totals use `IntInf.int` (portable across all seven SML compilers, including
  Poly/ML which lacks `Int64`); chunk-local indices use `int`.
- **Equality-admitting ADT:** `Xml.document`, `Xml.element`, `Xml.node`,
  `Xml.attribute`, `Xml.doctype_decl` and `XmlName.qname` contain no
  functions, refs or abstract non-equality maps, so SML '97 polymorphic `=`
  works directly in `runedoc` `Example:` / `Law:` checks, `Expect.equal` and
  `lib/test/property`.

### Public SML '97 signatures

#### 1. `lib/encoding`: `ENCODING` (`lib/encoding/encoding_sig.sml`)

```sml
signature ENCODING =
sig
  datatype scheme =
      Utf8
    | Utf16
    | Utf16BE
    | Utf16LE
    | Utf32
    | Utf32BE
    | Utf32LE
    | Ascii
    | Iso8859_1
    | Iso8859_15
    | Windows1252

  datatype bom =
      BomUtf8
    | BomUtf16BE
    | BomUtf16LE
    | BomUtf32BE
    | BomUtf32LE

  exception EncodingError of {
    offset : IntInf.int,
    scheme : scheme,
    message : string
  }

  (* Case-insensitive IANA charset name and alias lookup. *)
  val fromName : string -> scheme option
  val name : scheme -> string

  (* Detect a leading BOM and return (bom, byteLength). *)
  val sniffBom : Word8VectorSlice.slice -> (bom * int) option

  (* Immutable streaming decoder state carrying up to 3 trailing bytes,
     any pending UTF-16 high surrogate, resolved endianness and byte offset. *)
  type decoder

  val decoder : scheme -> decoder
  val decodeChunk : decoder * Word8VectorSlice.slice -> string * decoder
  val finishDecode : decoder -> string

  (* Whole-buffer convenience codecs. *)
  val decodeBytes : scheme * Word8Vector.vector -> string
  val encodeString : scheme * string -> Word8Vector.vector
end
```

#### 2. `lib/uri`: `URI` (`lib/uri/uri_sig.sml`)

```sml
signature URI =
sig
  (* RFC 3986 ASCII URI references vs RFC 3987 Unicode IRI references. *)
  datatype syntax = Rfc3986 | Rfc3987

  type t

  type components = {
    scheme : string option,
    authority : string option,
    path : string,
    query : string option,
    fragment : string option
  }

  exception InvalidUri of int * string

  val parse : syntax * string -> t
  val isValid : syntax * string -> bool
  val hasScheme : t -> bool
  val isAbsolute : t -> bool
  val components : t -> components
  val toString : t -> string

  (* RFC 3986 section 5.2 relative reference resolution with dot-segment
     removal (required by XML Base and external entity SYSTEM resolution). *)
  val resolve : {base : t, reference : t} -> t

  (* RFC 3987 section 3.1 mapping from IRI to ASCII URI. *)
  val iriToUri : t -> t
end
```

#### 3. `lib/entities`: `ENTITIES` (`lib/entities/entities_sig.sml`)

```sml
signature ENTITIES =
sig
  (* Pinned edition of W3C XML Entity Definitions for Characters. *)
  val version : string

  (* Standard W3C named entity sets from xml-entity-names (3e). *)
  datatype set =
      HtmlMathMl
    | W3cAll
    | Xhtml1Lat1
    | Xhtml1Symbol
    | Xhtml1Special
    | IsoLat1
    | IsoLat2
    | IsoNum
    | IsoPub
    | IsoTech
    | IsoDia
    | IsoBox
    | IsoGrk1
    | IsoGrk2
    | IsoGrk3
    | IsoGrk4
    | IsoCyr1
    | IsoCyr2
    | IsoAmsA
    | IsoAmsB
    | IsoAmsC
    | IsoAmsN
    | IsoAmsO
    | IsoAmsR
    | MmlExtra
    | MmlAlias

  (* Lookup an entity name (without '&' or ';') in the HTML/MathML table,
     returning its UTF-8 replacement string (1 or 2 Unicode scalar values). *)
  val lookup : string -> string option
  val lookupIn : set * string -> string option

  (* Sorted (name, utf8Value) vectors for catalog synthesis and inspection. *)
  val entries : (string * string) vector
  val setEntries : set -> (string * string) vector

  (* Offline catalog matching standard W3C Public IDs and
     http://www.w3.org/2003/entities/2007/*.ent System URIs. *)
  val resolveCatalog : {publicId : string option, systemId : string} -> set option
end
```

#### 4. `lib/xml`: `XML_POS` and `XML_NAME` (`lib/xml/xml_pos_sig.sml`, `lib/xml/xml_name_sig.sml`)

```sml
signature XML_POS =
sig
  (* 1-based line and Unicode scalar column; arbitrary-precision byte offset for >1 GiB streams. *)
  type pos = {byteOffset : IntInf.int, line : int, column : int}
  type span = {source : string option, startPos : pos, endPos : pos}

  datatype error_category =
      Lexical
    | WellFormedness
    | Namespace
    | Validity
    | Encoding
    | Normalization
    | Limit
    | ExternalEntity
    | Serialization

  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    entityStack : string list
  }

  exception XmlError of error

  val start : pos
  val formatPos : pos -> string
  val formatError : error -> string
end

signature XML_NAME =
sig
  datatype version = V1_0 | V1_1

  (* Infoset / XDM expanded name retaining its lexical prefix. *)
  type qname = {
    uri : string option,
    localName : string,
    prefix : string option
  }

  val xmlNamespace : string    (* "http://www.w3.org/XML/1998/namespace" *)
  val xmlnsNamespace : string  (* "http://www.w3.org/2000/xmlns/" *)

  (* Character-class predicates for XML 1.0 5e and XML 1.1 2e. *)
  val isChar : version * int -> bool
  val isRestrictedChar : version * int -> bool
  val isWhitespace : int -> bool
  val isNameStartChar : int -> bool
  val isNameChar : int -> bool

  (* Name predicates over UTF-8 strings. *)
  val isName : string -> bool
  val isNmtoken : string -> bool
  val isNCName : string -> bool
  val splitQName : string -> (string option * string) option

  (* Expanded-name equality and ordering: compares (uri, localName) only. *)
  val equalExpanded : qname * qname -> bool
  val compareExpanded : qname * qname -> order
  val qualifiedName : qname -> string
end
```

#### 5. `lib/xml`: `XML_DTD` (`lib/xml/xml_dtd_sig.sml`)

```sml
signature XML_DTD =
sig
  datatype attr_type =
      CData
    | Id
    | IdRef
    | IdRefs
    | Entity
    | Entities
    | Nmtoken
    | Nmtokens
    | NotationAttr of string list
    | Enumeration of string list

  datatype default_decl =
      Required
    | Implied
    | Default of string
    | Fixed of string

  datatype content_particle =
      NameCp of string
    | ChoiceCp of content_particle list
    | SeqCp of content_particle list
    | OptCp of content_particle
    | StarCp of content_particle
    | PlusCp of content_particle

  datatype content_spec =
      EmptySpec
    | AnySpec
    | MixedSpec of string list
    | ChildrenSpec of content_particle

  type notation_info = {
    name : string,
    publicId : string option,
    systemId : string option,
    baseUri : string option
  }

  type unparsed_entity_info = {
    name : string,
    publicId : string option,
    systemId : string,
    notationName : string,
    baseUri : string option
  }

  (* Compiled DTD holding element DFAs, ATTLISTs, entities and notations. *)
  type dtd

  val empty : dtd
  val notations : dtd -> notation_info list
  val unparsedEntities : dtd -> unparsed_entity_info list
  val allDeclarationsProcessed : dtd -> bool
end
```

#### 6. `lib/xml`: `XML_CONFIG` (`lib/xml/xml_config_sig.sml`)

```sml
signature XML_CONFIG =
sig
  (* Reserved for future lenient/recovery parsing without breaking callers. *)
  datatype mode = Strict

  datatype version_mode =
      Auto
    | Force1_0
    | Force1_1
    | Strict1_0_5e

  datatype validation =
      NonValidating
    | Validating

  type external_id = {
    publicId : string option,
    systemId : string,
    baseUri : string option
  }

  datatype external_input =
      Bytes of {
        bytes : Word8Vector.vector,
        encoding : Encoding.scheme option,
        systemId : string option
      }
    | Stream of {
        stream : BinIO.instream,
        close : bool,
        encoding : Encoding.scheme option,
        systemId : string option
      }

  datatype resolver =
      Deny
    | W3cCatalog
    | Custom of external_id -> external_input option

  type limits = {
    maxElementDepth : int option,
    maxEntityDepth : int option,
    maxEntityExpansions : IntInf.int option,
    maxExpandedBytes : IntInf.int option,
    maxAttributes : int option,
    maxTokenBytes : int option,
    maxDtdStates : int option
  }

  type config

  val default : config
  val defaultLimits : limits
  val unlimited : limits

  val withMode : mode -> config -> config
  val withVersionMode : version_mode -> config -> config
  val withValidation : validation -> config -> config
  val withNamespaces : bool -> config -> config
  val withXmlId : bool -> config -> config
  val withCheckNormalization : bool -> config -> config
  val withCoalesceText : bool -> config -> config
  val withReportComments : bool -> config -> config
  val withReportPIs : bool -> config -> config
  val withReportDtd : bool -> config -> config
  val withBaseUri : string option -> config -> config
  val withSourceName : string option -> config -> config
  val withEncoding : Encoding.scheme option -> config -> config
  val withResolver : resolver -> config -> config
  val withPredefinedEntities : (string * string) list -> config -> config
  val withLimits : limits -> config -> config

  (* Read-only view of the active configuration. *)
  val modeOf : config -> mode
  val versionModeOf : config -> version_mode
  val validationOf : config -> validation
  val namespacesOf : config -> bool
  val limitsOf : config -> limits
end
```

#### 7. `lib/xml`: `XML_STREAM` (`lib/xml/xml_stream_sig.sml`)

```sml
signature XML_STREAM =
sig
  type ns_decl = {prefix : string option, uri : string}

  type raw_attr = {
    name : XmlName.qname,
    value : string,
    attrType : XmlDtd.attr_type,
    specified : bool
  }

  datatype event =
      XmlDecl of {
        version : XmlName.version,
        encoding : string option,
        standalone : bool option
      }
    | Doctype of {
        name : string,
        publicId : string option,
        systemId : string option,
        dtd : XmlDtd.dtd
      }
    | StartElement of {
        name : XmlName.qname,
        namespaces : ns_decl list,
        attributes : raw_attr list,
        empty : bool
      }
    | EndElement of XmlName.qname
    | Characters of {text : string, ignorable : bool, cdata : bool}
    | Comment of string
    | PI of {target : string, data : string}
    | UnexpandedEntity of string

  (* ---- Pull reader (primary streaming API) ---- *)
  type reader

  val fromString : XmlConfig.config -> string -> reader
  val fromSubstring : XmlConfig.config -> Substring.substring -> reader
  val fromBytes : XmlConfig.config -> Word8Vector.vector -> reader
  val fromBinStream : XmlConfig.config -> BinIO.instream -> reader
  val fromTextStream : XmlConfig.config -> TextIO.instream -> reader
  val fromChunks : XmlConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  val next : reader -> (event * XmlPos.span) option
  val fold : (event * XmlPos.span * 'a -> 'a) -> 'a -> reader -> 'a
  val app : (event * XmlPos.span -> unit) -> reader -> unit

  (* ---- Pure incremental push decoder (for non-blocking I/O loops) ---- *)
  type push_decoder

  val pushDecoder : XmlConfig.config -> push_decoder
  val feed : push_decoder * Word8VectorSlice.slice -> (event * XmlPos.span) list * push_decoder
  val finishPush : push_decoder -> (event * XmlPos.span) list

  (* ---- Symmetric bounded-memory streaming writer ---- *)
  type writer

  type write_options = {
    version : XmlName.version,
    writeXmlDecl : bool,
    encoding : Encoding.scheme,
    emptyElementSyntax : bool
  }

  val defaultWriteOptions : write_options
  val writerToSink : write_options -> (string -> unit) -> writer
  val writerToTextStream : write_options -> TextIO.outstream -> writer
  val writerToBinStream : write_options -> BinIO.outstream -> writer
  val writeEvent : writer * event -> unit
  val finishWriter : writer -> unit
end
```

#### 8. `lib/xml`: `XML` (`lib/xml/xml_sig.sml`)

```sml
signature XML =
sig
  type attribute = {
    name : XmlName.qname,
    value : string,
    attrType : XmlDtd.attr_type,
    specified : bool
  }

  (* Pure, cycle-free, equality-admitting Infoset/XDM tree.
     SML '97 forbids `withtype` inside signatures, so `element_data` is
     parameterized by the child node type and instantiated below. *)
  type 'node element_data = {
    name : XmlName.qname,
    namespaces : XmlStream.ns_decl list,
    attributes : attribute list,
    children : 'node list
  }

  datatype node =
      Element of node element_data
    | Text of string
    | Comment of string
    | PI of {target : string, data : string}
    | UnexpandedEntity of string

  type element = node element_data

  datatype prolog_item =
      PrologComment of string
    | PrologPI of {target : string, data : string}

  type doctype_decl = {
    name : string,
    publicId : string option,
    systemId : string option,
    notations : XmlDtd.notation_info list,
    unparsedEntities : XmlDtd.unparsed_entity_info list
  }

  type document = {
    version : XmlName.version,
    encoding : string option,
    standalone : bool option,
    baseUri : string option,
    prolog : prolog_item list,
    doctype : doctype_decl option,
    root : element,
    epilog : prolog_item list
  }

  (* ---- Parsing (built directly on XmlStream) ---- *)
  val parse : string -> document
  val parseWith : XmlConfig.config -> string -> document
  val parseBytes : XmlConfig.config -> Word8Vector.vector -> document
  val parseBinStream : XmlConfig.config -> BinIO.instream -> document
  val parseFile : XmlConfig.config -> string -> document

  (* Parse an external parsed general entity / XML fragment ([78] extParsedEnt). *)
  val parseFragment : XmlConfig.config -> string -> node list

  (* ---- Lossless serialization ---- *)
  type write_config = {
    writeXmlDecl : bool,
    emptyElementSyntax : bool,
    escapeNonAscii : bool
  }

  val defaultWriteConfig : write_config
  val toString : document -> string
  val write : write_config -> document -> string
  val writeFragment : write_config -> XmlName.version -> node list -> string
  val writeTo : write_config * TextIO.outstream * document -> unit

  (* ---- Pretty printing over lib/pretty ---- *)
  datatype role =
      TagRole
    | AttrNameRole
    | AttrValueRole
    | CommentRole
    | PIRole
    | DeclRole
    | EntityRole

  type pretty_config = {
    indent : int,
    writeXmlDecl : bool,
    emptyElementSyntax : bool,
    trimIgnorableWhitespace : bool
  }

  val defaultPrettyConfig : pretty_config
  val toDoc : pretty_config -> document -> role Pretty.doc
  val pretty : int -> document -> string
  val prettyWith : pretty_config -> int -> document -> string

  (* ---- Canonical XML (for deterministic output and xmlconf oracles) ---- *)
  datatype canonical_form =
      JamesClarkXmlTest
    | W3cC14n1_0 of {withComments : bool}
    | W3cC14n1_1 of {withComments : bool}

  val canonical : canonical_form -> document -> string
end
```

#### 9. `lib/xml`: `XML_BUILD` (`lib/xml/xml_build_sig.sml`)

```sml
signature XML_BUILD =
sig
  (* Unified attribute/namespace-declaration item for element combinators. *)
  datatype attr_item =
      Attr of Xml.attribute
    | NsDecl of XmlStream.ns_decl

  (* Validated QName helpers. *)
  val uname : string -> XmlName.qname
  val qname : {uri : string option, prefix : string option, localName : string} -> XmlName.qname

  (* Scoped namespace factory for concise prefixed or default-NS construction. *)
  val ns : {prefix : string option, uri : string} -> {
    decl : attr_item,
    qname : string -> XmlName.qname,
    el : string -> attr_item list -> Xml.node list -> Xml.element,
    node : string -> attr_item list -> Xml.node list -> Xml.node,
    attr : string * string -> attr_item
  }

  (* Attributes and standard xml:* helpers. *)
  val attr : string * string -> attr_item
  val attrQ : XmlName.qname * string -> attr_item
  val xmlns : string -> attr_item
  val xmlnsPrefix : string * string -> attr_item
  val xmlLang : string -> attr_item
  val xmlSpace : bool -> attr_item
  val xmlBase : string -> attr_item
  val xmlId : string -> attr_item

  (* Element, text, comment, PI, fragment and document constructors.
     All constructors validate XML name/lexical invariants so serialized
     output is guaranteed well-formed. *)
  val el : string -> attr_item list -> Xml.node list -> Xml.element
  val elQ : XmlName.qname -> attr_item list -> Xml.node list -> Xml.element
  val node : Xml.element -> Xml.node
  val txt : string -> Xml.node
  val intText : int -> Xml.node
  val comment : string -> Xml.node
  val pi : string * string -> Xml.node

  (* Coalesce adjacent Text nodes and drop Text "" to preserve XDM invariants. *)
  val frag : Xml.node list -> Xml.node list

  val doc : Xml.element -> Xml.document
  val docWith : {
    version : XmlName.version,
    standalone : bool option,
    prolog : Xml.prolog_item list,
    doctype : Xml.doctype_decl option,
    epilog : Xml.prolog_item list
  } -> Xml.element -> Xml.document
end
```

#### 10. `lib/xml`: `XML_CURSOR` (`lib/xml/xml_cursor_sig.sml`)

```sml
signature XML_CURSOR =
sig
  (* Pure Huet zipper positioned at a node inside an Xml.document or Xml.element. *)
  type cursor

  val fromDocument : Xml.document -> cursor
  val fromElement : Xml.element -> cursor

  (* Focus inspection and O(1) local navigation. *)
  val current : cursor -> Xml.node
  val currentElement : cursor -> Xml.element option
  val parent : cursor -> cursor option
  val root : cursor -> cursor
  val firstChild : cursor -> cursor option
  val lastChild : cursor -> cursor option
  val nextSibling : cursor -> cursor option
  val prevSibling : cursor -> cursor option

  (* XPath-aligned axes in document order (or reverse document order where
     noted by the spec; callers can reverse for reverse-axis indexing). *)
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

  (* Inherited Infoset / XDM context computed along the zipper path. *)
  val inScopeNamespaces : cursor -> (string option * string) list
  val lookupNamespaceUri : cursor * string option -> string option
  val resolveQName : cursor * {useDefault : bool} * string -> XmlName.qname option
  val baseUri : cursor -> Uri.t option
  val xmlLang : cursor -> string option
  val preserveSpace : cursor -> bool

  (* Lookup an element by DTD ID attribute or xml:id. *)
  val findById : Xml.document * string -> cursor option

  (* Functional editing and tree reconstruction. *)
  val replace : Xml.node -> cursor -> cursor
  val toElement : cursor -> Xml.element
end
```

## Decisions

The owner decided `D1` to `D14` on 2026-12-06, every one as recommended.
(Two SML '97 portability refinements applied during implementation: `IntInf.int`
replaces `Int64.int` in `D10` because Poly/ML's Basis lacks `Int64`, and
`signature XML` expresses `element` via `'node element_data` because SML '97
forbids `withtype` inside signatures.)

| Decision | Recommended | Chosen |
|---|---|---|
| D1. Library decomposition | A: Four libraries (`lib/encoding`, `lib/uri`, `lib/entities`, `lib/xml`), leaving `lib/unicode` untouched and migrating `lib/markdown` onto `lib/entities` | A |
| D2. `xml-entity-names` integration | A: Shared `lib/entities` + `XmlConfig.W3cCatalog` + explicit opt-in `predefinedEntities` (empty by default in strict XML) | A |
| D3. XML 1.0 5e vs 1.1 2e `VersionNum` conflict | A: `version_mode = Auto \| Force1_0 \| Force1_1 \| Strict1_0_5e`, defaulting to `Auto` (rejects `1.2+` per XML 1.1 §2.8) | A |
| D4. Configuration API for future lenient mode | B: Abstract `XmlConfig.config` + `default` + `with*` modifiers + read-only accessors (`modeOf`, `limitsOf`, ...) + `datatype mode = Strict` | B |
| D5. Streaming parser model | A: Pull `reader` over chunk sources as primary, plus pure incremental `push_decoder` (`feed`) and symmetric streaming `writer` | A |
| D6. Internal character representation | A: Strict UTF-8 `string` everywhere inside `lib/xml`, transcoded ahead of the scanner by `lib/encoding` | A |
| D7. QName and namespace representation | A: `qname = {uri, localName, prefix}` retaining `prefix`, with `namespaces` stored separately from `attributes` | A |
| D8. DTD processing and validation | A: `NonValidating` default (still processing internal subset per XML §5.1); `Validating` opt-in with Brüggemann-Klein Glushkov DFAs | A |
| D9. External entity resolution and XXE | A: `resolver = Deny` by default; zero implicit filesystem/network I/O in `lib/xml`; explicit `W3cCatalog` and `Custom` callback | A |
| D10. Resource bounds and 31-bit host safety | A: Configurable `XmlConfig.limits` (Billion Laughs, depth, token bytes, attributes, DFA states) + `IntInf.int` stream/byte counters | A |
| D11. Infoset ADT and XPath/XSLT/XSD readiness | A: Pure equality-admitting `Xml.document`/`Xml.node` with XDM text coalescing + `XmlCursor` Huet zipper instead of cyclic parent `ref`s | A |
| D12. Serialization, pretty printing and C14N | A: Lossless `Xml.write` default; `Xml.pretty` over `lib/pretty` preserving `xml:space="preserve"` and mixed content; James Clark + W3C C14N | A |
| D13. Combinator well-formedness | A: Validating smart constructors in `XmlBuild` + serializer validation guaranteeing well-formed XML output | A |
| D14. Conformance corpora and oracles | A: In-tree unit/property/regression tests in `make check`; pinned W3C `xmlts20130923` harness + `expat`/`fxp` + optional `xmllint`/`rxp`/`jing` | A |

### D1. Library decomposition

- **Option A (Recommended):** Create three small reusable libraries
  (`lib/encoding`, `lib/uri`, `lib/entities`) plus `lib/xml`. Leave
  `lib/unicode` untouched so `rune.plan` stays small. Migrate `lib/markdown`
  to depend on `lib/entities` and delete `lib/markdown/entities.sml`.
- **Option B:** Put encodings, URIs and entity tables inside `lib/unicode`.
  Rejected because every file of `lib/unicode` is in `rune.plan` and built
  by all seven SML hosts during compiler bootstrap.
- **Option C:** Keep encodings, URIs and entity tables private inside
  `lib/xml`. Rejected because the brief explicitly asks to extract highly
  reusable parts, and `lib/markdown` already duplicates the 2,125-entry W3C
  entity table.

### D2. Integrating `xml-entity-names`

- **Option A (Recommended):** Keep strict XML 1.0 / 1.1 parsing to the five
  predefined XML entities (`lt`, `gt`, `amp`, `apos`, `quot`). Expose
  `lib/entities` in `lib/xml` via (1) `XmlConfig.W3cCatalog` for resolving
  standard W3C `.ent` Public/System DTD declarations offline, and (2)
  `XmlConfig.withPredefinedEntities` for callers explicitly wanting HTML/MathML
  entities without a DTD.
- **Option B:** Predeclare all 2,125 W3C entities by default. Rejected
  because it breaks XML 1.0/1.1 §4.1 WFC: *Entity Declared* and fails W3C
  `xmlconf`.

### D3. Resolving the XML 1.0 5e vs XML 1.1 2e `VersionNum` conflict

- **Option A (Recommended):** `Auto` (default) accepts `1.0` (or no
  XMLDecl) as 1.0 5e, `1.1` as 1.1 2e, and rejects `1.2+` as a fatal error
  per XML 1.1 §2.8; `Strict1_0_5e` accepts `1.x` as 1.0 per XML 1.0 5e
  production `[26]`; `Force1_0` and `Force1_1` pin a single version.
- **Option B:** Always accept `1.2+` as 1.0. Rejected because it fails
  XML 1.1 conformance tests in `xmlconf`.

### D4. Forward-compatible configuration in SML '97

- **Option A:** Export `type config = {mode : mode, ...}` directly. Rejected
  because SML '97 lacks record-update syntax and adding a field later for
  lenient parsing breaks existing callers.
- **Option B (Recommended):** Export an abstract `XmlConfig.config` with
  `XmlConfig.default`, composable `with*` updaters, accessor functions, and
  `datatype mode = Strict` ready for future `Lenient of lenient_options`.

### D5. Streaming parser model

- **Option A (Recommended):** Provide a pull `reader` (`next`, `fold`, `app`)
  over `string`, `Substring`, `Word8Vector`, `BinIO.instream`,
  `TextIO.instream` and arbitrary chunk functions as the primary API (as in
  OCaml's `Xmlm` and Rust's `quick-xml`), plus a pure incremental
  `push_decoder` (`feed` / `finishPush`, matching `lib/jsonrpc`'s `Framing`)
  built on the exact same internal state machine, and a symmetric streaming
  `writer`.
- **Option B:** Functorized SAX push callbacks (as in FXP). Rejected as the
  primary API because push callbacks invert control, force mutable `ref`
  accumulators, and prevent clean early exit on huge streams.

### D6. Internal character representation

- **Option A (Recommended):** Strict UTF-8 `string` everywhere inside
  `lib/xml`, transcoded from raw byte streams (`UTF-16BE/LE`, `UTF-32BE/LE`,
  `ISO-8859-1`, `US-ASCII`, ...) by `lib/encoding`. Matches `lib/unicode`,
  `lib/json`, `lib/markdown` and `lib/pretty`, uses 4x less memory than
  FXP's 32-bit `UniChar.Vector`, and avoids UTF-8/WideString conversions.
- **Option B:** `WideString.string` (UTF-32). Rejected because host SML
  compilers (`mlton`, `smlnj`, `polyml`, `mlkit`) have inconsistent or absent
  `WideString` support and UTF-32 quadruples heap usage on ASCII-heavy XML.

### D7. QName and namespace separation

- **Option A (Recommended):** Represent names as `qname = {uri : string option,
  localName : string, prefix : string option}` and store `namespaces`
  (`xmlns`, `xmlns:*`) separately from ordinary `attributes` on every
  `element`, matching Infoset §2.2 and XDM 3.1. When `namespaces = false`,
  `uri = NONE`, `prefix = NONE`, and `localName` holds the raw XML `Name`.
- **Option B:** Discard prefixes or merge `xmlns` declarations into
  `attributes`. Rejected because it breaks XPath `@*`, `xs:QName` resolution
  and lossless namespace prefix serialization.

### D8. DTD processing and validation

- **Option A (Recommended):** `NonValidating` is the default, while still
  parsing the internal DTD subset (up to the first unread parameter entity,
  per XML §5.1) for internal entity declarations, attribute defaults, and
  attribute types needed for §3.3.3 normalization and `ID` infoset metadata.
  `Validating` reads external subsets (through the configured resolver) and
  enforces every Validity Constraint using Brüggemann-Klein 1-unambiguous
  Glushkov DFAs.
- **Option B:** Skip DTDs entirely. Rejected because XML 1.0/1.1 require even
  non-validating processors to process internal DTD subsets, and W3C
  `xmlconf` tests both non-validating and validating compliance.

### D9. External entity resolution and XXE prevention

- **Option A (Recommended):** Default `resolver = Deny`. `lib/xml` performs
  zero implicit file or network I/O. Standard W3C character entity subsets
  can be enabled safely offline with `W3cCatalog`, and applications or test
  harnesses needing local file resolution pass an explicit `Custom` callback.
- **Option B:** Open `file://` or relative paths automatically from
  `SYSTEM` identifiers. Rejected as an XXE security vulnerability by default.

### D10. Resource bounds and 31-bit host safety

- **Option A (Recommended):** Enforce `XmlConfig.limits` by default
  (sensible caps such as `maxElementDepth = SOME 512`,
  `maxEntityDepth = SOME 32`, `maxEntityExpansions = SOME 10000`,
  `maxExpandedBytes = SOME (16 * 1024 * 1024)`, `maxAttributes = SOME 4096`,
  `maxTokenBytes = SOME (16 * 1024 * 1024)`, `maxDtdStates = SOME 4096`),
  with `XmlConfig.unlimited` available when parsing trusted massive inputs,
  and track all stream byte offsets and expansion totals in `IntInf.int`
  (chosen over `Int64.int` because Poly/ML's Basis lacks `Int64`).
- **Option B:** Unbounded expansion and `int` offsets. Rejected because
  Billion Laughs exhausts memory and 31-bit `smlnj32` overflows at 1.07 GiB.

### D11. Infoset ADT and XPath/XSLT/XSD readiness

- **Option A (Recommended):** Pure, immutable, equality-admitting
  `Xml.document` / `Xml.element` / `Xml.node` with XDM text coalescing,
  paired with `XmlCursor` (Huet zipper) for upward/sideways axes and
  inherited Infoset properties.
- **Option B:** Mutable DOM nodes with parent `ref` pointers. Rejected
  because it breaks SML '97 pattern matching, structural equality and
  referential transparency.

### D12. Serialization, pretty printing and Canonical XML

- **Option A (Recommended):** Three explicit serializers with distinct
  contracts: (1) `Xml.toString` / `Xml.write` (and streaming
  `XmlStream.writer`), exact and lossless — escaping `<`, `&`, `]]>` in text,
  quotes plus `\t`/`\n`/`\r` in attributes, and `RestrictedChar`s in XML 1.1;
  (2) `Xml.toDoc` / `Xml.pretty` built on `lib/pretty`, indenting only
  element-only containers outside `xml:space="preserve"`; (3)
  `Xml.canonical` supporting James Clark's `xmlconf` canonical XML and W3C
  C14N 1.0 / 1.1.
- **Option B:** One pretty-printer that freely re-indents all elements.
  Rejected because it silently corrupts mixed-content XML documents.

### D13. Combinator well-formedness

- **Option A (Recommended):** `XmlBuild` smart constructors validate names
  (`Name`/`NCName`), comments (no `"--"`, no trailing `"-"`), PIs (no `"?>"`,
  target not case-insensitive `"xml"`), and scalar validity, and the
  serializer re-validates raw ADT values so no call to `Xml.write` can ever
  produce ill-formed XML.
- **Option B:** Unchecked constructors that emit raw strings. Rejected
  because broken comments/PIs/names break round-trip laws and allow markup
  injection.

### D14. Conformance datasets and external oracles

- **Option A (Recommended):** Keep fast, deterministic unit tests, property
  laws (`lib/test/property`), security negative cases and curated regression
  vectors in `tests/lib/{encoding,uri,entities,xml}` under `make test-lib`
  and `make check` (zero network access). Drive the full ~2,900-case W3C
  `xmlts20130923` suite from a pinned archive/directory through a pure-SML
  `xmlconf.xml` runner (using `lib/xml` itself!), run differential fuzzing
  against Python's `expat` and `examples/benchmarks/fxp`, and gate optional
  `xmllint`, `rxp`, `jing` and `saxon` cross-checks behind `Test.requires` /
  `bin/rune-external`.
- **Option B:** Commit the entire unpacked `xmlts20130923` archive directly
  into `tests/lib/xml/` or require network access during `make check`.
  Rejected: `make check` must stay offline and fast, and external corpora
  follow Rune's pinned external-conformance policy (`tests/external/`).

## Testing and verification

Verification spans four complementary layers integrated with `bin/rune-test`
([testing.md](../../testing.md)):

### 1. Unit and specification suites (`tests/lib/{encoding,uri,entities,xml}`)

Written on `lib/test/unit` and registered in `tests/runner/tools.sml`
(`make test-lib`, `make check`):

- **`lib/encoding`:** UTF-8/UTF-16/UTF-32/ASCII/Latin-1/Windows-1252 valid
  and malformed vectors (overlongs, lone surrogates, truncated trailing bytes
  at every chunk offset, BOM/endianness conflicts, non-ASCII rejection in
  `Ascii`, round-trip encode/decode).
- **`lib/uri`:** All RFC 3986 §5.4 normal and abnormal reference-resolution
  test vectors (`"g:h"`, `"g"`, `"./g"`, `"../../../g"`, `"g?y#s"`, ...),
  IPv6/IPv4/percent-encoding edge cases, and RFC 3987 IRI `ucschar` /
  `iriToUri` vectors.
- **`lib/entities`:** Exact SHA-256 verification of pinned W3C input in
  `bin/rune-generate`, single- and two-scalar entities (`bne`, `fjlig`,
  `ThickSpace`), catalog Public/System lookup, and full CommonMark 0.31.2
  regression via `tests/lib/markdown/spec.sml` after migrating `lib/markdown`.
- **`lib/xml`:** Every Well-Formedness Constraint, Namespace Constraint and
  Validity Constraint; XML 1.0 5e vs XML 1.1 2e control characters and EOL
  normalization (`#xD #x85`, `#x85`, `#x2028`); external entity version mixing
  (§4.3.4); XML 1.1 §2.13 normalization checking; §3.3.3 attribute
  normalization for `CDATA` vs non-`CDATA` and character references; `xml:base`,
  `xml:space`, `xml:lang`, `xml:id`; `XmlCursor` axes; `XmlBuild` rejection
  of `"--"`, `"?>"`, invalid names and NUL; and every `runedoc` `Example:`
  and `Law:` claim.

### 2. Property-based laws (`lib/test/property`)

Generators with shrinking for valid XML 1.0 and 1.1 documents (nested
elements, namespaces including 1.1 prefix undeclaring, attributes with
`\t`/`\n`/`\r`/quotes, mixed text containing `]]>`, comments, PIs and
internal entities) verify five core laws:

1. **Lossless round-trip (1.0 & 1.1):**
   `Xml.parseWith cfg (Xml.toString doc) = doc` for all generated `doc`.
2. **Chunk-boundary invariance:**
   Feeding `XmlStream` random splits of 1 to 4,096 bytes produces the exact
   same event list as whole-buffer parsing (exposing split UTF-8/UTF-16
   surrogates, split `\r\n` / `\r\u0085`, split `<!--`, `<![CDATA[`, `]]>`
   and `&entity;`).
3. **Pretty-printing safety:**
   On mixed-content elements and `xml:space="preserve"` subtrees,
   `Xml.parse (Xml.pretty w doc)` preserves every text node byte-for-byte; on
   element-only documents, stripping element-content whitespace yields
   identical trees.
4. **Streaming codec symmetry:**
   Piping `XmlStream` events from `doc` into `XmlStream.writer` and
   re-parsing recovers `doc`.
5. **Glushkov determinism & equivalence:**
   For generated 1-unambiguous content models, the compiled Glushkov DFA
   accepts the exact same sequences as a reference Brzozowski derivative
   matcher; planted ambiguous models (`(a, b) | (a, c)`, `(a?, a)`,
   `(a | b)*, a`) are always rejected with `Validity`.

### 3. W3C and security conformance corpora

- **W3C XML Conformance Test Suite (`xmlts20130923`, ~2,900 cases):**
  Covers James Clark's `xmltest`, Sun, OASIS/NIST, IBM 1.0 & 1.1, and
  Edinburgh `eduni` (errata 2e/3e/4e, XML 1.1, Namespaces 1.0 & 1.1). The
  test harness is written in Rune SML and parses `xmlconf.xml` with `lib/xml`
  itself, respecting every catalog attribute:
  - `TYPE="valid"` -> must pass in both non-validating and validating modes,
    and where `OUTPUT="..."` is given, `Xml.canonical JamesClarkXmlTest` must
    match the expected canonical file byte-for-byte;
  - `TYPE="invalid"` -> must pass in non-validating mode and fail with
    `Validity` in validating mode;
  - `TYPE="not-wf"` -> must fail with `WellFormedness` / `Lexical` /
    `Namespace` / `Encoding` in all modes;
  - `TYPE="error"` -> recorded and checked against optional-error policy;
  - `EDITION` -> tests restricted to `EDITION="1 2 3 4"` (pre-5e Appendix B
    name rules intentionally relaxed by Fifth Edition) are filtered properly
    when running in 5e mode rather than miscounted as regressions;
  - `VERSION` (`1.0` / `1.1`), `NAMESPACE` (`yes` / `no`) and `ENTITIES`
    (`both` / `general` / `parameter` / `none`).
- **W3C XML Base, `xml:id` and C14N 1.0/1.1 test vectors.**
- **Security negative suite:** Billion Laughs (`lol9`), quadratic entity
  blowup, cyclic general/parameter entity recursion, deeply nested elements
  (10,000 levels), XXE `file://` / `http://` probes (verified denied by
  default without opening any file).

### 4. Differential oracles, cross-host matrix and streaming benchmarks

- **Differential fuzzing against real implementations:**
  - **Expat** (`python3`'s `xml.parsers.expat`, `expat_2.6.1` in baseline
    env): compare well-formedness verdicts and normalized XML 1.0 +
    Namespaces 1.0 event streams over thousands of generated and mutated
    documents.
  - **FXP 1.4.4** (`examples/benchmarks/fxp`): SML-to-SML comparison on
    XML 1.0 + DTD validation cases and the `bin/rune-generate fxp` workloads.
  - **Optional external validators (`xmllint`, `rxp`, `jing`, `saxon`):**
    Wired as optional `Test.requires` / `bin/rune-external` checks (e.g.
    `rxp -V -x` for XML 1.1 + Namespaces 1.1 differential verification).
- **Cross-host SML '97 verification:** Register all new library suites in
  `tests/runner/libhosts.sml` so `make test-lib-hosts` exercises MLton,
  SML/NJ 110.99.9 (64-bit & 32-bit), SML/NJ 2026.2, Poly/ML and MLKit, and
  `check-cross` checks byte-for-byte identical bytecode across all seven
  compilers on `examples/xml/*.build`.
- **Bounded-memory streaming & throughput benchmark:**
  - Generate a >= 256 MiB streaming XML payload (extending
    `bin/rune-generate fxp` or a dedicated streaming generator) and run
    `XmlStream.fold` under a capped `runevm --heap-size 16777216` (16 MiB
    semispace), proving peak live heap stays constant ($O(\text{depth})$) and
    `Int64` byte offsets work cleanly.
  - Benchmark `XmlStream` and `Xml.parse` throughput and allocation against
    `examples/benchmarks/fxp` on the 1.2 MiB (`normal`) and 4.8 MiB (`large`)
    FXP workloads.

## Example programs

Four self-contained example projects live directly under `examples/xml/` (one
directory deep so `ExampleProjects.paths` in `tests/runner/exampleprojects.sml`
discovers them automatically), each with its own `.build` entrypoint registered
in `ExampleProjects.projects` (`gate = Ordinary`) so every example compiles
across all seven SML compilers and runs in the test suite:

1. **`examples/xml/outline.build` (`examples/xml/outline.sml`):**
   Constant-memory streaming XML census and subtree extractor over
   `BinIO.stdIn` / files using `XmlStream.fromBinStream` and `XmlStream.fold`.
   Counts elements by expanded QName, measures maximum nesting depth, and
   optionally extracts matching subtrees with early exit without building a
   full document tree.
2. **`examples/xml/feed.build` (`examples/xml/feed.sml`):**
   Atom 1.0 and RSS 2.0 reader and Atom feed generator. Exercises Namespaces
   in XML (`atom:`, `dc:`, `xhtml:`), `xml:base` relative link resolution via
   `XmlCursor.baseUri`, `XmlCursor` navigation, and `XmlBuild.ns` combinators
   to emit a valid Atom feed.
3. **`examples/xml/svg.build` (`examples/xml/svg.sml`):**
   Declarative SVG diagram generator built with `XmlBuild` combinators and
   formatted cleanly via `Xml.pretty` (`lib/pretty`), demonstrating safe
   escaping and width-aware XML layout.
4. **`examples/xml/lint.build` (`examples/xml/lint.sml`):**
   An `xmllint`-style CLI tool in pure SML supporting `--valid` (DTD
   validation), `--1.0` / `--1.1`, `--c14n` (Canonical XML), `--pretty WIDTH`,
   `--stream`, `--check-norm` (XML 1.1 §2.13), and clear `file:line:col`
   error reporting.

## Milestones and completion gates

### M1: `lib/encoding` — byte-stream transcoding and BOM sniffing

- **Scope:** Create `lib/encoding/{README.md, library.build, encoding_sig.sml, encoding.sml}`, unit & property tests in `tests/lib/encoding/{suite.sml, props.sml}`, and register in `Makefile`, `tests/runner/tools.sml` and `tests/runner/libhosts.sml`. Implement strict streaming and whole-buffer codecs for `Utf8`, `Utf16`, `Utf16BE`, `Utf16LE`, `Utf32`, `Utf32BE`, `Utf32LE`, `Ascii`, `Iso8859_1`, `Iso8859_15`, `Windows1252`, BOM sniffing (`sniffBom`), and IANA alias lookup (`fromName`).
- **Pitfalls:** Distinguish `FF FE 00 00` (UTF-32LE BOM) from `FF FE xx yy` (UTF-16LE BOM) across chunk splits; reject lone UTF-16 surrogates split across chunks; track `offset` in `Int64.int`.
- **Gate:** `make test-lib` (`lib/encoding/*`), `make test-lib-hosts` for `encoding.*`, `make docs && make check-docs`.

### M2: `lib/uri` — RFC 3986 URIs, RFC 3987 IRIs and reference resolution

- **Scope:** Create `lib/uri/{README.md, library.build, uri_sig.sml, uri.sml}`, tests in `tests/lib/uri/{suite.sml, props.sml}`, and register in `Makefile`, `tests/runner/tools.sml` and `tests/runner/libhosts.sml`. Implement RFC 3986 URI and RFC 3987 IRI validation, component parsing, `resolve` (§5.2 + `remove_dot_segments`), and `iriToUri`.
- **Pitfalls:** Pass every normal and abnormal case of RFC 3986 §5.4 (including empty path, leading `..`, query-only references, and `http://a/b/c/..g`); reject surrogates and `iprivate` outside query in RFC 3987.
- **Gate:** `make test-lib` (`lib/uri/*`), `make test-lib-hosts` for `uri.*`, `make docs && make check-docs`.

### M3: `lib/entities` — W3C `xml-entity-names` (3e) and `lib/markdown` migration

- **Scope:** Pin W3C `xml-entity-names` (3e) source data with SHA-256 digests in `tools/generate/data/fixtures.json`; extend `bin/rune-generate` (`tools/generate/fixtures.sml`) to generate `lib/entities/entities_data.sml`; create `lib/entities/{README.md, library.build, entities_sig.sml, entities.sml}` with `lookup`, `setEntries` and `resolveCatalog`; update `lib/markdown/library.build` to `requires pretty unicode entities end`, update `lib/markdown/markdown.sml` to use `Entities.lookup`, and delete `lib/markdown/entities.sml`.
- **Pitfalls:** Preserve exact CommonMark 0.31.2 behavior on all 652 examples in `tests/lib/markdown/spec.sml`; ensure multi-scalar W3C entities decode cleanly as UTF-8 strings.
- **Gate:** `make test-lib` (`lib/entities/*` and `lib/markdown/*`), `make test-lib-hosts` for `entities.*` and `markdown.spec`, `make docs && make check-docs`.

### M4: `lib/xml` streaming core (XML 1.0 5e & XML 1.1 2e)

- **Scope:** Create `lib/xml/{README.md, library.build, xml_pos_sig.sml, xml_pos.sml, xml_name_sig.sml, xml_name.sml, xml_dtd_sig.sml, xml_dtd.sml (stub), xml_config_sig.sml, xml_config.sml, xml_stream_sig.sml, xml_stream.sml}` plus internal Appendix F byte sniffer, EOL normalizer and lexer/parser state machine. Implement pull (`fromString`, `fromSubstring`, `fromBytes`, `fromBinStream`, `fromTextStream`, `fromChunks`) and incremental (`pushDecoder`, `feed`, `finishPush`) parsing for XML 1.0 5e and XML 1.1 2e (prolog, `XMLDecl`, comments, PIs, CDATA, elements, attributes, character references, the 5 predefined entities, resource limits, `Int64.int` positions).
- **Pitfalls:** Enforce BOM vs `EncodingDecl` consistency; keep `&#xD;` / `&#x85;` / `&#x2028;` exempt from EOL normalization; reject `]]>` in ordinary text, `--` inside comments, and `<?xml` anywhere except position 0; test every construct split across 1-byte chunks via `lib/test/property`.
- **Gate:** `tests/lib/xml/stream.sml` and `tests/lib/xml/chunk_props.sml` green under `make test-lib` and `make test-lib-hosts`.

### M5: Namespaces 1.0 (3e) & 1.1 (2e), `xml:*` attributes and XML 1.1 §2.13 normalization

- **Scope:** Implement namespace scope stack, two-pass start-tag attribute resolution, reserved `xml`/`xmlns` checks, `NCName` checks on elements/attributes/PI targets, Namespaces 1.0 rejection vs Namespaces 1.1 acceptance of `xmlns:p=""`, URI/IRI validation hooks over `lib/uri`, `xml:space`/`xml:lang`/`xml:base`/`xml:id` tracking, and opt-in XML 1.1 §2.13 full-normalization checking over `lib/unicode`'s `Normalize`.
- **Pitfalls:** Unprefixed attributes never inherit the default namespace; `xmlns` attributes declared *after* a prefixed attribute on the same start-tag still bind it; namespace equality is exact code-point equality after attribute normalization, never percent-decoded.
- **Gate:** `tests/lib/xml/namespaces.sml` and `tests/lib/xml/xml11.sml` green under `make test-lib` and `make test-lib-hosts`.

### M6: Internal & external DTDs, catalogs and Brüggemann-Klein Glushkov validation

- **Scope:** Complete `lib/xml/xml_dtd.sml` and integrate DTD parsing and validation into `XmlStream`: `<!ELEMENT>`, `<!ATTLIST>`, `<!ENTITY>` (general, parameter, unparsed `NDATA`), `<!NOTATION>`, conditional `INCLUDE`/`IGNORE` sections in external subsets, parameter entity inclusion with proper space insertion (XML §4.4.8), entity nesting/loop detection and Billion Laughs expansion/byte accounting, §3.3.3 non-`CDATA` attribute normalization & defaulting, standalone declaration checks (§2.9), `XmlConfig.W3cCatalog` over `lib/entities`, `Custom` resolver support, and `Validating` mode with Brüggemann-Klein 1-unambiguous Glushkov DFA checking plus `ID`/`IDREF`/`IDREFS`/`ENTITY`/`ENTITIES`/`NMTOKEN`/`NMTOKENS`/`NOTATION`/enumeration validation.
- **Pitfalls:** First declaration wins for duplicate `<!ENTITY>` and `<!ATTLIST>` attributes; parameter entity references inside internal subset markup declarations are forbidden (`WFC: PEs in Internal Subset`); external entity version mixing (§4.3.4) must reject 1.1 entities from 1.0 documents; DTD `VC: Proper Group/PE Nesting` and `VC: Proper Declaration/PE Nesting`.
- **Gate:** `tests/lib/xml/dtd.sml`, `tests/lib/xml/security.sml` and Glushkov DFA property tests green under `make test-lib` and `make test-lib-hosts`.

### M7: Infoset SML '97 ADT (`Xml`) and `XmlCursor` zipper

- **Scope:** Create `lib/xml/{xml_sig.sml, xml.sml, xml_cursor_sig.sml, xml_cursor.sml}`. Build `Xml.parse*` and `Xml.parseFragment` directly over `XmlStream`, enforcing XDM text coalescing (no empty `Text ""`, no adjacent `Text` siblings) and populating all Infoset document/doctype/element/attribute fields. Implement `XmlCursor` with all navigation axes, `inScopeNamespaces`, `lookupNamespaceUri`, `resolveQName`, `baseUri`, `xmlLang`, `preserveSpace`, `findById` and `replace`/`toElement`.
- **Pitfalls:** Verify `Xml.document`, `Xml.element` and `Xml.node` remain equality types (`=`); handle `UnexpandedEntity` cleanly in non-validating mode when an external subset was unread; resolve stacked relative `xml:base` attributes against `document.baseUri` via `Uri.resolve`.
- **Gate:** `tests/lib/xml/infoset.sml` and `tests/lib/xml/cursor.sml` green under `make test-lib` and `make test-lib-hosts`.

### M8: Serialization, `Pretty` layout, Canonical XML, streaming writer and `XmlBuild`

- **Scope:** Complete lossless `Xml.write` / `Xml.toString` / `Xml.writeFragment` / `Xml.writeTo`, streaming `XmlStream.writer`, `lib/pretty`-backed `Xml.toDoc` / `Xml.pretty`, `Xml.canonical` (James Clark `xmlconf` canonical XML + W3C C14N 1.0 / 1.1), and `lib/xml/{xml_build_sig.sml, xml_build.sml}`.
- **Pitfalls:** Always escape `\t`, `\n`, `\r` in attribute values (`&#x9;`, `&#xA;`, `&#xD;`), `]]>` in text (`]]&gt;`), and XML 1.1 `RestrictedChar`s as `&#x...;`; never inject indentation inside mixed content or `xml:space="preserve"`; validate comments/PIs/names in both `XmlBuild` and the serializers so ill-formed output is impossible.
- **Gate:** `tests/lib/xml/print.sml`, `tests/lib/xml/combinators.sml` and full QuickCheck round-trip/pretty/streaming-writer laws (`tests/lib/xml/roundtrip_props.sml`) green under `make test-lib` and `make test-lib-hosts`.

### M9: W3C `xmlconf` conformance suite and differential oracles

- **Scope:** Write the pure-SML `xmlconf.xml` driver (eating our own dogfood via `lib/xml`) and wire it into `tests/external/` / `bin/rune-external` against pinned `xmlts20130923`. Add differential fuzzing against Python `xml.parsers.expat` and `examples/benchmarks/fxp`, plus optional `Test.requires` harnesses for `xmllint`, `rxp` and `jing`. Fix every specification corner case uncovered; any intentional spec-erratum nuance must be documented explicitly with its `xmlconf` test ID.
- **Gate:** 100% pass on applicable `xmlts20130923` XML 1.0 5e, XML 1.1 2e, Namespaces 1.0 3e and Namespaces 1.1 2e tests (both non-validating and DTD-validating modes, including canonical `OUTPUT=` comparisons); zero unexplained disagreements with `expat` and `fxp`.

### M10: Bounded-memory streaming proofs, performance tuning and `examples/xml/*`

- **Scope:** Add the >= 256 MiB capped-heap (`--heap-size 16777216`) streaming memory test and `fxp` throughput comparison; profile and tune ASCII scanning and QName interning. Implement and test all four example projects under `examples/xml/{outline,feed,svg,lint}/` and register their `.build` files in `tests/runner/exampleprojects.sml`.
- **Gate:** Bounded-memory streaming test passes within 16 MiB semispace; `ExampleProjects.audit ()` and all four `examples/xml/*` builds pass across all seven SML compilers (`check-cross`).

### M11: Documentation, Rune-target verification and final `make check`

- **Scope:** Complete full `runedoc` doc comments (usage heads, `Raises:`, `Law:`, executable `Example:` claims) across `lib/encoding`, `lib/uri`, `lib/entities` and `lib/xml`; regenerate `docs/lib/` via `make docs`; verify `scripts/install.sh` installs all four libraries cleanly (`make test-install`). Because `lib/encoding`, `lib/uri`, `lib/entities` and `lib/xml` are not used by the Rune compiler (`rune.build`), they are not expected to compile on the non-Rune SML hosts (`mlton`, `smlnj*`, `polyml`, `mlkit`) and are not added as standalone suites in `tests/runner/libhosts.sml` (`lib/entities` is pulled in transitively by the existing `markdown.spec` entry and remains portable across all six hosts).
- **Gate:** `make docs`, `make check-docs`, `make test-lib`, `make check-cross` (all seven builds of the Rune compiler agreeing byte-for-byte on `examples/xml/*`), and full `make check` green.

## At the close

All twelve milestones (`M0`–`M11`) are implemented and verified.

### Delivered libraries, tools and examples

- **`lib/encoding`** (`Encoding`, [README.md](../../../lib/encoding/README.md)): streaming byte decoders/encoders, BOM sniffing, IANA charset aliases (`UTF-8`, `UTF-16BE`/`LE`, `UTF-32BE`/`LE`, `US-ASCII`, `ISO-8859-1`..`16`, `Windows-1252`), and `docs/lib/encoding` (20 generated pages).
- **`lib/uri`** (`Uri`, [README.md](../../../lib/uri/README.md)): RFC 3986 URI and RFC 3987 IRI parser, §5.2 relative reference resolution (all 41 RFC 3986 §5.4 vectors), percent-encoding, and `docs/lib/uri` (17 generated pages).
- **`lib/entities`** (`Entities`, [README.md](../../../lib/entities/README.md)): pinned W3C XML Entity Definitions for Characters (`3e-20230307`, 2,237 rows in `tools/generate/data/xml-entities-v1.tsv`, SHA-256 `fff987ad97e6ddd8700b164ad5381136f306b32784b9188901168eea66b4463e`, generated from W3C `w3centities-f.ent` SHA-256 `bc16c6d34b68b7f3194e035ada8cfedc01927859b541d88cf681dd1db81a4658`), packed as a continuation string literal in `lib/entities/entities_data.sml` decoded lazily on first use. Retired `lib/markdown/entities.sml` by moving `lib/markdown` onto `Entities.lookup` (all 652 CommonMark spec tests pass). Generated `docs/lib/entities` (20 pages) and refreshed `docs/lib/markdown` (24 pages).
- **`lib/xml`** (`XmlPos`, `XmlName`, `XmlDtd`, `XmlConfig`, `XmlStream`, `Xml`, `XmlBuild`, `XmlCursor`, [README.md](../../../lib/xml/README.md)):
  - XML 1.0 5e and XML 1.1 2e pull reader and pure incremental `push_decoder`, Appendix F encoding sniffing, RFC 7303 transport override, §2.11 EOL normalization, Namespaces 1.0 3e & 1.1 2e, `xml:id`, and opt-in XML 1.1 §2.13 normalization checking.
  - Internal & external DTD subsets, `INCLUDE`/`IGNORE` conditional sections, `frameId`-tracked PE nesting checks, §3.3.3 attribute normalization/defaulting, `W3cCatalog` & `Custom` resolvers, XXE-safe `Deny` default with configurable Billion Laughs / depth / token limits, and Brüggemann-Klein 1-unambiguous Glushkov DFA validation.
  - Pure equality-admitting Infoset/XDM tree (`Xml.document`, `Xml.element`, `Xml.node`), Huet zipper (`XmlCursor`) with `xml:base` / `xml:lang` / `xml:space` / `findById`, lossless serializers, bounded-memory `XmlStream.writer`, `lib/pretty`-backed `Xml.toDoc` / `Xml.pretty` preserving mixed content and `xml:space="preserve"`, James Clark Second Canonical Form and W3C C14N 1.0/1.1, validating `XmlBuild` combinators, and `docs/lib/xml` (45 generated pages).
- **Examples:** four projects registered under `examples/xml/{outline,feed,svg,lint}.{build,sml}` in `tests/runner/exampleprojects.sml` (`gate = Ordinary`), verified by `ExampleProjects.audit ()`, `positions/examples/xml/*`, and `cross/examples/xml/*`.

### Conformance and differential oracles

- **W3C `xmlconf` (`xmlts20130923`, SHA-256 `9b61db9f5dbffa545f4b8d78422167083a8568c59bd1129f94138f936cf6fc1f`):** pure-SML runner `bin/rune-external xmlconf` (`tests/runner/xmlconf.sml`, parsing `xmlconf.xml` with `lib/xml` itself):
  `PASS xmlconf: 2240 pass, 0 fail, 313 skipped (pre-5e), 32 skipped (type=error), 2585 total` (**100.00% pass, 0 failures**, 14 s).
- **Python `xml.parsers.expat` differential oracle (`tests/lib/xml/diff_expat.sml`):** `200/200 PASS` (160 generated well-formed XML 1.0 + NS 1.0 documents and 40 ill-formed documents).
- **`examples/benchmarks/fxp` (1.4.4) differential oracle (`tests/lib/xml/fxp_diff.sml`):** exact start-tag / end-tag / attribute count agreement on `smoke` (`79 / 79 / 131`), `normal` (`11362 / 11362 / 17000`), and `large` (`45290 / 45290 / 67933`).

### Bounded-memory proof and `fxp` benchmark

- **256 MiB streaming proof (`tests/runner/xml-stream-bound.sml`):** streamed `268,447,258` bytes (`6,055,201` elements, `maxOffset = 268,447,257`) under `bin/runevm --heap-size 16777216 --heap-limit 16777216 --stats`: max live heap `15,763,968` bytes (`15.0 MiB`), peak RSS `33,484 KB` (`32.7 MiB`), GC total `0.358 s` (longest pause `12.2 ms`), wall `80.64 s`. Also wired as `lib/xml/@stream-bound` (32 MiB inside 16 MiB capped heap) in `make test-lib`.
- **`lib/xml` vs `examples/benchmarks/fxp` (1.4.4) on Rune register VM (`-O2`, `--count`):**

| Workload | Parser | Wall | Instructions | Allocated bytes | Allocated objects |
|---|---|---:|---:|---:|---:|
| `normal` (1.2 MiB) | `fxp` 1.4.4 | 0.61 s | 170,174,627 | 347,458,408 | 10,182,408 |
| `normal` (1.2 MiB) | `lib/xml` `XmlStream` | 0.43 s (1.42x faster) | 156,698,819 | 120,985,592 (2.87x less) | 2,818,835 (3.61x fewer) |
| `normal` (1.2 MiB) | `lib/xml` `Xml.parseFile` | 0.77 s | 159,433,132 | 133,913,888 (2.59x less) | 3,234,695 (3.15x fewer) |
| `large` (4.8 MiB) | `fxp` 1.4.4 | 1.81 s | 680,351,346 | 1,389,089,408 | 40,705,352 |
| `large` (4.8 MiB) | `lib/xml` `XmlStream` | 1.17 s (1.55x faster) | 626,847,649 | 483,070,112 (2.88x less) | 11,238,724 (3.62x fewer) |
| `large` (4.8 MiB) | `lib/xml` `Xml.parseFile` | 2.17 s | 637,788,794 | 534,851,512 (2.60x less) | 12,904,360 (3.15x fewer) |

### Repository verification gates

- **Library scope:** Per owner guidance, because `lib/encoding`, `lib/uri`, `lib/entities` and `lib/xml` are not used by the Rune compiler (`rune.build`), they are verified on Rune (`make test-lib`, `make docs`, `make check`) and are not registered as standalone non-Rune host suites in `tests/runner/libhosts.sml` (which retains its 42-entry inventory, with `markdown.spec` depending on `lib/entities`).
- **Documentation:** `make docs` and `bin/rune-test run --tier docs-consistency` passed (`11 of 11 PASS`).
- **Full `make check`:** `33,638` of `33,639` non-skipped tests passed (11 standard skips: native interrupt/limit unsupported and optional external corpora), including all 15 `lib/xml/*` tests, all `encoding`/`uri`/`entities`/`markdown` tests, all four `cross/examples/xml/*` (seven Rune compiler builds emitting identical bytecode) and `positions/examples/xml/*` checks, `test-install`, `test-repl`, and `runner/migration-*`; the single initial failure (`runner/host-adapter` on `LibHosts.tests` length) was fixed by removing the 16 non-compiler rows from `tests/runner/libhosts.sml` and verified passing via `bin/rune-test run --failed` (`6 of 6 PASS`).

## References

### W3C Recommendations and Data Models

- **XML 1.0 (Fifth Edition)**, 26 November 2008: https://www.w3.org/TR/xml/
- **XML 1.1 (Second Edition)**, 16 August 2006: https://www.w3.org/TR/xml11/
- **Namespaces in XML 1.0 (Third Edition)**, 8 December 2009: https://www.w3.org/TR/xml-names/
- **Namespaces in XML 1.1 (Second Edition)**, 16 August 2006: https://www.w3.org/TR/xml-names11/
- **XML Information Set (Second Edition)**, 4 February 2004: https://www.w3.org/TR/xml-infoset/
- **XML Entity Definitions for Characters (Third Edition)**, 7 March 2023: https://www.w3.org/TR/xml-entity-names/ (master source `unicode.xml`: https://www.w3.org/Math/characters/unicode.xml)
- **XML Base (Second Edition)**, 28 January 2009: https://www.w3.org/TR/xmlbase/
- **xml:id Version 1.0**, 9 September 2005: https://www.w3.org/TR/xml-id/
- **Canonical XML Version 1.0 / 1.1**: https://www.w3.org/TR/xml-c14n/ and https://www.w3.org/TR/xml-c14n11/
- **XPath 3.1** and **XPath and XQuery Data Model 3.1 (XDM 3.1)**: https://www.w3.org/TR/xpath-31/ and https://www.w3.org/TR/xpath-datamodel-31/

### IETF, Unicode and Conformance Corpora

- **RFC 3986** — Uniform Resource Identifier (URI): Generic Syntax: https://datatracker.ietf.org/doc/html/rfc3986
- **RFC 3987** — Internationalized Resource Identifiers (IRIs): https://datatracker.ietf.org/doc/html/rfc3987
- **RFC 7303** — XML Media Types (transport encoding precedence): https://datatracker.ietf.org/doc/html/rfc7303
- **Unicode Standard Annex #15** — Unicode Normalization Forms: https://www.unicode.org/reports/tr15/
- **W3C XML Conformance Test Suite (`xmlts20130923`)**: https://www.w3.org/XML/Test/

### Literature and Reference Implementations

- Anne Brüggemann-Klein (1993), *Regular Expressions into Finite Automata*, Theoretical Computer Science 120(2), 197–213.
- Gérard Huet (1997), *Functional Pearl: The Zipper*, Journal of Functional Programming 7(5), 549–554.
- Malcolm Wallace & Colin Runciman (1999), *Haskell and XML: Generic Combinators or Type-Based Translation?*, ICFP '99.
- Christian Lindig (2000), *Strictly Pretty*, Technical Note.
- Philip Wadler (2003), *A Prettier Printer*, in *The Fun of Programming*.
- Andreas Neumann, **FXP** (Functional XML Parser in Standard ML; vendored in `examples/benchmarks/fxp`).
- Daniel Bünzli, **Xmlm** (streaming XML codec for OCaml); Anton Bachin, **Markup.ml**; Michael Snoyman, **xml-conduit** (`Text.XML.Cursor`); **quick-xml** / **roxmltree** (Rust); James Clark, **Expat**; Daniel Veillard / Nick Wellnhofer, **libxml2**; Richard Tobin, **RXP**; Michael Kay, **Saxon**.

### Related Rune documents

- [architecture.md](../../architecture.md), [build.md](../../build.md), [building.md](../../building.md), [doc-comments.md](../../doc-comments.md), [testing.md](../../testing.md)
- [utf8.md](../utf8.md), [quickcheck.md](../quickcheck.md), [repl.md](../repl.md), [unit-testing.md](../unit-testing.md), [win32.md](../ffi/win32.md)
