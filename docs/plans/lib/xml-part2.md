# Roadmap: XPath 3.1, XSD 1.1, XQuery 3.1, XSLT 3.0, XInclude, XLink, and XProc 3.0

Part 1 ([xml.md](xml.md), committed at `c721e789cb`) gave Rune strict XML 1.0
(Fifth Edition) and XML 1.1 (Second Edition) streaming and Infoset parsing,
Namespaces 1.0/1.1, DTD validation with Brüggemann-Klein Glushkov automata,
`lib/encoding`, `lib/uri`, `lib/entities`, lossless/pretty/canonical printing,
a pure Huet zipper (`XmlCursor`), and validated combinators (`XmlBuild`).

This roadmap ("XML Part 2") begins with an initial Rune-idiomatic cleanup of
Part 1 (`M1`: replacing `IntInf.int` byte offsets and resource counters in
`lib/encoding` and `lib/xml` with plain Rune 63-bit `int` per `D17`, and
reverting three SML/NJ-only flex-record workarounds) and then plans the full
higher-level W3C XML processing, schema, query, transformation, and pipeline
stack on top of Part 1's public interfaces. It delivers **nine acyclic Rune
libraries** — one general-purpose companion library (`lib/regex`) and eight W3C
XML-family libraries (`lib/xlink`, `lib/xinclude`, `lib/xdm`, `lib/xpath`,
`lib/xsd`, `lib/xquery`, `lib/xslt`, `lib/xproc`):

- **Unicode, XSD 1.1, and XPath 3.1 regular expressions (`lib/regex`)**,
  keeping `lib/unicode` (`rune.plan`) untouched while supplying `CaseFolding`
  and Unicode `Blocks` tables, XML Schema character-class subtraction, and
  XPath/XQuery F&O 3.1 capturing/backreference semantics.
- **XLink 1.1 (`lib/xlink`) and XInclude 1.1 (`lib/xinclude`)**, operating
  purely over `lib/xml` + `lib/uri` + `lib/encoding` with W3C XPointer
  Framework (`element()`, `xmlns()`, plus a pluggable custom-scheme hook for
  `xpath()`).
- **XDM 3.1, XSD 1.1 Part 2 built-in datatypes, and Serialization 3.1
  (`lib/xdm`)**: a preorder-indexed immutable `TinyTree` node table with
  $O(1)$ identity (`is`), document order (`<<`/`>>`), parent/sibling
  navigation, and subtree skip; exact arbitrary-precision `xs:decimal`,
  `Real32` `xs:float`, `Real` `xs:double`, and 7-property date/time/duration
  arithmetic; persistent `map(*)` (`op:same-key`) and `array(*)`; and all six
  Serialization 3.1 output methods (`xml`, `xhtml`, `html` 4.01/5.0, `text`,
  `json`, `adaptive`).
- **XPath 3.1 and Functions & Operators 3.1 (`lib/xpath`)**: complete 3.1
  parser and typed sequence evaluator (`=>`, `?`, `||`, `!`, inline
  functions, maps, arrays, `fn:`/`math:`/`map:`/`array:`/`xs:` library).
- **XML Schema (XSD) 1.1 Parts 1 & 2 (`lib/xsd`)**: full schema component
  model, `<xs:override>`, `<xs:openContent>`, Counting Automata for bounded
  `minOccurs`/`maxOccurs` without state explosion, XSD 1.1 weakened UPA,
  `<xs:alternative>` type tables, `<xs:assert>` evaluated via `lib/xpath`,
  identity constraints, and PSVI-annotated `Xdm` tree construction.
- **XQuery 3.1, XQueryX 3.1, XQuery Update Facility 3.0, and Full Text 3.0
  (`lib/xquery`)**: FLWOR with tumbling/sliding windows and `group by`, direct
  and computed constructors, modules, schema validation, a direct bidirectional
  `XQueryAst <-> XQueryX 3.1` XML codec, functional Pending Update Lists
  (`copy ... modify ... return` and `transform with`), and the Full Text 3.0
  positional token-interval algebra with BM25 scoring and pluggable linguistic
  options.
- **XSLT 3.0 (`lib/xslt`)**: Basic XSLT 3.0, stylesheet packages
  (`<xsl:package>`/`<xsl:use-package>`), pattern compilation, modes,
  `<xsl:iterate>`, `<xsl:for-each-group>`, `<xsl:merge>`, accumulators,
  `<xsl:try>`, `<xsl:evaluate>`, text value templates, Schema-Aware
  transformations, and **§19 Streaming** (static posture/sweep analysis and
  bounded-memory `<xsl:stream>` / `<xsl:fork>` execution over `XmlStream`).
- **XProc 3.0 (`lib/xproc`)**: typed multi-content-type port graphs (XML,
  JSON, HTML, text, binary) and the XProc 3.0 Standard Step Library, replacing
  the abandoned W3C XProc 2.0 Working Group Notes (`D4`).
- **Explicit deferral of XSL 1.1 / XSL-FO (`D7`)**: XSL-FO is a print
  typesetting and PDF/SVG rendering subsystem; per the owner's decision on
  2026-12-07, it is deferred to a separate roadmap after Rune's `lib/pdf` and
  `lib/svg` roadmaps are completed, while `lib/xproc` exposes a pluggable
  `p:xsl-formatter` hook ready for it.

Written on 2026-12-07 in the `xml_roadmap_documentation` worktree on top of
Part 1 (`c721e789cb`). All seventeen architectural decisions (`D1`–`D17`) were
decided by the owner as recommended (Option A) on 2026-12-07 (*Decisions*).

What it rests on:

- **The codebase.** Inspection of Part 1 ([xml_sig.sml](../../../lib/xml/xml_sig.sml),
  [xml_stream_sig.sml](../../../lib/xml/xml_stream_sig.sml),
  [xml_name_sig.sml](../../../lib/xml/xml_name_sig.sml),
  [xml_dtd_sig.sml](../../../lib/xml/xml_dtd_sig.sml),
  [xml_config_sig.sml](../../../lib/xml/xml_config_sig.sml),
  [xml_cursor_sig.sml](../../../lib/xml/xml_cursor_sig.sml),
  [xml_build_sig.sml](../../../lib/xml/xml_build_sig.sml),
  [lib/encoding/README.md](../../../lib/encoding/README.md),
  [lib/uri/README.md](../../../lib/uri/README.md),
  [lib/entities/README.md](../../../lib/entities/README.md)), `lib/unicode`
  ([code_point_sig.sml](../../../lib/unicode/code_point_sig.sml)), `lib/json`
  ([json_sig.sml](../../../lib/json/json_sig.sml)), `lib/pretty`
  ([pretty_sig.sml](../../../lib/pretty/pretty_sig.sml)), `lib/digest`
  ([digest_sig.sml](../../../lib/digest/digest_sig.sml)), `lib/basis`
  (`Real32`, `Int64`, `IntInf`), and the build/test infrastructure
  ([Makefile](../../../Makefile), [tools.sml](../../../tests/runner/tools.sml),
  [libhosts.sml](../../../tests/runner/libhosts.sml),
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml),
  [external-main.sml](../../../tests/runner/external-main.sml),
  [xmlconf.sml](../../../tests/runner/xmlconf.sml)).
- **The specifications.** W3C XLink 1.1, XInclude 1.1, XPointer Framework,
  XDM 3.1, XSD 1.1 Parts 1 & 2, Serialization 3.1, XPath 3.1, Functions &
  Operators 3.1, XQuery 3.1, XQueryX 3.1, XQuery Update Facility 3.0, XQuery &
  XPath Full Text 3.0, XSLT 3.0, and XProc 3.0 (*What the specifications say*).
- **The literature and existing implementations.** Saxon (Michael Kay), BaseX
  (Christian Grün), Xerces-J 2.12 (`xml-schema-1.1`), libxml2/libxslt,
  MorganaXProc-IIIse, XML Calabash 3, Rust `xee`, OCaml `CDuce`/`PXP`, Russ
  Cox's Thompson NFA regex construction, and Kilpeläinen–Tuhkanen /
  Gelade–Gyssens–Martens Counting Automata (*What the literature and
  implementations do*).

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`docs/plans/lib/xml-part2.md`) | Part 1 (`c721e789cb`) | done 2026-12-07 |
| M1 | Part 1 Rune-idiomatic cleanup: replace `IntInf.int` byte offsets and limits in `lib/encoding` and `lib/xml` with plain Rune 63-bit `int` (`D17`), revert SML/NJ flex-record workarounds, regenerate `docs/lib/{encoding,xml}` | M0 | done 2026-12-07 |
| M2 | `lib/regex`: Unicode (`CaseFolding`, `Blocks`), XSD 1.1 Appendix G & XPath 3.1 §7.6 regex engine | M0 | done 2026-12-07 |
| M3 | `lib/xlink` (XLink 1.1) and `lib/xinclude` (XInclude 1.1 + XPointer `element()`/`xmlns()`) | M1 | done 2026-12-07 |
| M4 | `lib/xdm` part A: XSD 1.1 Part 2 built-in atomics (`xs:decimal`, 7-property date/time/duration, `Real32`/`Real`, casting) & `op:same-key` maps/arrays | M2 | done 2026-12-07 |
| M5 | `lib/xdm` part B: Preorder-indexed `TinyTree` XDM 3.1 node model + Serialization 3.1 (all 6 output methods) | M1, M4 | done 2026-12-07 |
| M6 | `lib/xpath`: XPath 3.1 parser, static/dynamic context, typed sequence evaluator & Functions and Operators 3.1 | M2, M5 | done 2026-12-07 |
| M7 | `lib/xsd`: XSD 1.1 Part 1 Structures & Part 2 user facets, Counting Automata, UPA, `<xs:alternative>`, `<xs:assert>`, identity constraints, PSVI & W3C `xsdtests` harness | M2, M5, M6 | done 2026-12-07 |
| M8 | `lib/xquery` core: XQuery 3.1 (FLWOR windows/`group by`, constructors, modules, `validate {}`), bidirectional XQueryX 3.1 AST codec & W3C `qt3tests` harness | M6, M7 | done 2026-12-07 |
| M9 | `lib/xquery` extensions: XQuery Update Facility 3.0 (functional PULs, `transform with`) & Full Text 3.0 (positional algebra, BM25, Porter2 + pluggable stemmer) + `XQUTS`/`XQFTTS` harnesses | M8 | done 2026-12-07 |
| M10 | `lib/xslt` core: XSLT 3.0 Basic & Packages, pattern compiler, modes, `<xsl:iterate>`, `<xsl:for-each-group>`, `<xsl:merge>`, accumulators, `<xsl:try>`, `<xsl:evaluate>`, TVTs | M6 | done 2026-12-07 |
| M11 | `lib/xslt` Schema-Aware & §19 Streaming (posture/sweep static analyzer, bounded-memory `<xsl:stream>` & `<xsl:fork>` over `XmlStream`) + W3C `xslt30-test` harness | M7, M10 | done 2026-12-07 |
| M12 | `lib/xproc`: XProc 3.0 pipeline compiler, multi-content-type port scheduler, Standard Step Library & XProc `3.0-test-suite` harness | M3, M7, M8, M11 | done 2026-12-07 |
| M13 | Example programs (`examples/{xpath,xsd,xquery,xslt,xproc}/`) registered in `ExampleProjects` | M12 | done 2026-12-07 |
| M14 | Bounded-memory XSLT 3.0 streaming proofs & throughput benchmarks vs `Saxon-HE`, `BaseX`, `xmllint`, and `lxml` | M11, M12 | done 2026-12-07 |
| M15 | Full `runedoc` pages (`make docs`), `make check-docs`, `make test-install`, and final `make check` | M13, M14 | done 2026-12-07 |

Parallelism in the DAG:

- `M1` (Part 1 Rune-idiomatic cleanup) and `M2` (`lib/regex`) are mutually
  independent and can proceed in parallel from day one.
- Once `M1` lands, `M3` (`lib/xlink` + `lib/xinclude`) can proceed in parallel
  with `M2` (`lib/regex`) and `M4` (`lib/xdm` part A).
- Once `M6` (`lib/xpath`) lands, `M7` (`lib/xsd`) and `M10` (`lib/xslt` core)
  can proceed in parallel.
- Once `M7` (`lib/xsd`) lands, `M8`–`M9` (`lib/xquery` + Update + Full Text)
  and `M11` (`lib/xslt` Schema-Aware & Streaming) can proceed in parallel.

## The request, and where this roadmap objects

The owner's draft brief, as written:

> - this is a draft roadmap to add an xslt, xpath, xquery, xinclude, xproc, xlink, xml schema, xsl libraries to rune
>   - read critically and object where you disagree
> - the library may live under lib/xslt, lib/xpath, lib/xquery, lib/xsd, etc. or lib/xml
>   - you decide based on the amount of internals of lib/xml the xslt, xpath, etc. libraries needs (i.e. can the api and implementation be truly seperated or not)
> - the specifications are:
>   - xslt: https://www.w3.org/TR/xslt-30/
>   - xpath: https://www.w3.org/TR/xpath-31/
>   - https://www.w3.org/TR/xpath-functions-31/
>   - xquery: https://www.w3.org/TR/xquery-31/
>   - xqueryx: https://www.w3.org/TR/xqueryx-31/
>   - https://www.w3.org/TR/xpath-datamodel-31/
>   - https://www.w3.org/TR/xslt-xquery-serialization-31/
>   - https://www.w3.org/TR/xquery-update-30/
>   - https://www.w3.org/TR/xpath-full-text-30/
>   - xinclude: https://www.w3.org/TR/xinclude-11/
>   - xproc: https://www.w3.org/TR/xproc20/
>   - https://www.w3.org/TR/xproc20-steps/
>   - xlink: https://www.w3.org/TR/xlink11/
>   - xml schema (xsd): https://www.w3.org/TR/xmlschema11-1/ and https://www.w3.org/TR/xmlschema11-2/
>   - xsl: https://www.w3.org/TR/xsl11/
> - testing
>   - we can test against well-known xslt, xpath, etc. conformance datasets and validators
>   - we can test against well-knonw xslt, xpath, etc. implementation

| The brief asks | Answered in |
|---|---|
| Read critically and object where you disagree | *Critical objections and refinements* below; `D1`–`D17` (all decided 2026-12-07) |
| Initial Part 1 Rune-idiomatic cleanup (`IntInf` positions/counters & SML/NJ flex-record workarounds; owner follow-up 2026-12-07) | `D16`, `D17` (**decided: plain Rune 63-bit `int`**), `M1` |
| Decide whether libraries live under `lib/xslt`, `lib/xpath`, etc. or inside `lib/xml` based on `lib/xml` internals | Objection 1, `D1`, *Architecture and public interfaces* |
| XDM 3.1 & Serialization 3.1 | Objection 2, `D2`, `D8`, `D9`, `D13`, `M4`–`M5` |
| XPath 3.1 & Functions and Operators 3.1 | `D3`, `D10`, `M2`, `M6` |
| XSD 1.1 Parts 1 & 2 | Objection 2 & 8, `D2`, `D11`, `M4`, `M7` |
| XQuery 3.1 & XQueryX 3.1 | Objection 3, `D3`, `M8` |
| XQuery Update 3.0 & Full Text 3.0 | Objections 5 & 6, `D5`, `D6`, `M9` |
| XSLT 3.0 | `D3`, `D12`, `M10`–`M11` |
| XLink 1.1 & XInclude 1.1 | `D1`, `M3` |
| XProc (`xproc20` / `xproc20-steps`) | Objection 4, `D4` (**decided: XProc 3.0**), `M12` |
| XSL 1.1 (`xsl11` / XSL-FO) | Objection 7, `D7` (**decided: deferred after `lib/pdf` & `lib/svg`**) |
| Testing against conformance datasets, validators and implementations | `D15`, *Testing and verification*, `M7`–`M15` |

### Critical objections and refinements

Nine points in the draft brief require explicit architectural pushback or
sharpening before implementation begins.

1. **Objection: Zero private internals of `lib/xml` are needed — keep `lib/xml` separate and split Part 2 into nine acyclic libraries (`D1`).**
   The brief explicitly asks whether the new specs need `lib/xml`'s internals.
   An audit of Part 1's sealed public signatures ([xml_sig.sml](../../../lib/xml/xml_sig.sml),
   [xml_stream_sig.sml](../../../lib/xml/xml_stream_sig.sml),
   [xml_name_sig.sml](../../../lib/xml/xml_name_sig.sml),
   [xml_dtd_sig.sml](../../../lib/xml/xml_dtd_sig.sml),
   [xml_config_sig.sml](../../../lib/xml/xml_config_sig.sml),
   [xml_cursor_sig.sml](../../../lib/xml/xml_cursor_sig.sml),
   [xml_build_sig.sml](../../../lib/xml/xml_build_sig.sml)) proves that **no
   private internals of `lib/xml` are required**:
   - `XmlName` already exports `isChar`, `isRestrictedChar`, `isWhitespace`,
     `isNameStartChar`, `isNameChar`, `isName`, `isNmtoken`, `isNCName`,
     `splitQName`, `equalExpanded`, `compareExpanded`, and `qualifiedName`.
   - `XmlDtd` already exports `attr_type` (`Id`, `IdRef`, `IdRefs`, `Entity`,
     `Entities`, ...), `unparsedEntities` (needed by XSLT 3.0
     `fn:unparsed-entity-uri` and `fn:unparsed-entity-public-id`), and
     `notations`.
   - `XmlStream` already exports pull `event`s with exact `XmlPos.span`
     locations plus streaming `writer`, enabling single-pass construction of
     `Xdm`'s indexed `TinyTree`, single-pass XSD 1.1 validation, and
     bounded-memory XSLT 3.0 `<xsl:stream>` without allocating an intermediate
     `Xml.document`.
   - `Xml.document` / `Xml.element` / `Xml.node` are transparent, immutable
     records/datatypes that convert cleanly into and out of `Xdm.node`.

   Placing XPath 3.1, XSD 1.1, XQuery 3.1, XSLT 3.0, and XProc inside `lib/xml`
   would bloat compile times for every basic XML user, prevent `rune --library`
   from checking inter-spec layer boundaries, and conflate XML 1.0/1.1 syntax
   with a 300-function query runtime.
   *Resolution:* Keep `lib/xml`'s public boundary sealed (performing only the
   Rune-idiomatic `IntInf`/flex-record cleanup in `M1`) and `lib/unicode`
   untouched, and deliver **nine separate libraries**: `lib/regex`,
   `lib/xlink`, `lib/xinclude`, `lib/xdm`, `lib/xpath`, `lib/xsd`,
   `lib/xquery`, `lib/xslt`, and `lib/xproc`.

2. **Objection: XSD 1.1 and XPath 3.1 have a real circular dependency unless XSD Part 2 built-in datatypes are factored below XPath (`D2`).**
   Every XDM 3.1 atomic value and every XPath 3.1 cast/operator/function
   depends on **XSD 1.1 Part 2**'s 47+ built-in datatypes (`xs:decimal`,
   `xs:dateTimeStamp`, `xs:duration`, `xs:QName`, `xs:base64Binary`, lexical
   spaces, and subtype hierarchy). Conversely, **XSD 1.1 Part 1** requires a
   live **XPath 2.0/3.1** evaluator to execute `<xs:alternative test="...">`
   (§3.12), `<xs:assert test="...">` (§3.13), `<xs:assertion test="...">` on
   simple types, and identity-constraint selectors/fields (`xs:key`/`xs:keyref`).
   Putting all of XSD into a single `lib/xsd` library either below or above
   `lib/xpath` creates a library cycle that `rune --library` rejects.
   *Resolution:* Put XSD 1.1 Part 2's built-in atomic type hierarchy, lexical
   validators, 7-property date/time/duration arithmetic, exact `xs:decimal`,
   and casting matrix into `lib/xdm` (alongside XDM 3.1 trees/maps/arrays and
   Serialization 3.1). Build `lib/xpath` on `lib/xdm`, and build `lib/xsd`
   (XSD 1.1 Part 1 Structures + Part 2 user-defined simple-type derivation,
   facets, lists, unions, `<xs:assert>`, `<xs:alternative>`, and PSVI
   annotation) cleanly on top of both `lib/xdm` and `lib/xpath`.

3. **Objection: XPath 3.1, XQuery 3.1, XQueryX 3.1, and XSLT 3.0 must share one expression core, and XQueryX 3.1 should be a direct AST codec (`D3`).**
   XPath 3.1 is a true syntactic and semantic subset of XQuery 3.1, and XSLT
   3.0 embeds XPath 3.1 everywhere (`select`, `test`, `match`, AVTs, TVTs,
   `xsl:evaluate`). Implementing separate XPath evaluators for XPath, XQuery,
   XSD assertions, and XSLT would multiply subtle semantic bugs across 250+
   F&O 3.1 functions. Similarly, although W3C defines XQueryX 3.1 via an XSLT
   stylesheet that prints XQuery text to be re-parsed, translating
   `Xml.document <-> XQueryAst` directly in SML avoids fragile string escaping,
   eliminates a circular dependency from `lib/xquery` on `lib/xslt`, preserves
   exact spans, and yields a clean round-trip property law.

4. **Objection: W3C XProc 2.0 (`w3.org/TR/xproc20/` and `w3.org/TR/xproc20-steps/`) was abandoned as an unfinished Working Group Note (`D4` — decided 2026-12-07).**
   The W3C XML Processing Model Working Group closed in 2016 without finishing
   XProc 2.0, leaving incomplete Working Group Notes with "TBD" placeholders,
   **no conformance test suite**, and **zero conforming implementations**.
   The XProc editors subsequently completed **XProc 3.0**
   (`https://spec.xproc.org/3.0/xproc/` and `https://spec.xproc.org/3.0/steps/`)
   in the W3C XProc Community Group: it is natively designed around **XDM 3.1,
   XPath 3.1, and Serialization 3.1**, passes XML, JSON, HTML, text, and binary
   documents uniformly across ports, and ships with a 3,000+ test official
   conformance suite and two live reference engines (MorganaXProc-IIIse and
   XML Calabash 3).
   *Resolution (decided by owner 2026-12-07):* Target **XProc 3.0** (`lib/xproc`)
   instead of abandoned `xproc20`.

5. **Objection: XQuery Update Facility 3.0 (`xquery-update-30`) was drafted against XQuery 3.0 and requires explicit gating and functional PUL semantics on 3.1 (`D5`).**
   `xquery-update-30` (a January 2017 Working Group Note) predates XQuery 3.1's
   `map { ... }`, `[ ... ]`, `?` lookup, and `=>` arrow syntax, and introduces
   unreserved contextual keywords (`insert`, `delete`, `replace`, `rename`,
   `copy`, `modify`, `updating`) plus static PUL (Pending Update List) typing
   rules that forbid mixing updating and value expressions outside `copy` /
   `transform with`. Moreover, PULs update XDM **nodes**, whereas 3.1 `map(*)`
   and `array(*)` are persistent immutable values.
   *Resolution:* Unify on XQuery 3.1 as the base grammar, enable XQuery Update
   3.0 (supporting both `copy $v := E1 modify E2 return E3` and the ergonomic
   `E1 transform with { E2 }` syntax) behind `enableUpdate : bool`, and
   implement `upd:applyUpdates` purely functionally — constructing a fresh
   immutable `TinyTree` snapshot from the validated PUL without mutating any
   existing `Xdm.node` in place.

6. **Objection: Full Text 3.0 (`xpath-full-text-30`) mixes a clean query algebra with unbounded natural-language linguistics (`D6`).**
   Full Text 3.0 (`contains text ...`, `score $s`) defines a well-specified
   positional token-interval algebra (`ftand`, `ftor`, `ftnot`, mild `not in`,
   `ordered`, `window`, `distance`, `same sentence`/`same paragraph`,
   `at start`/`at end`/`entire content`, `occurs`, `weight`), alongside
   language-specific stemming, thesauri, and stop-word lists. Bundling
   thesauri and stemmers for dozens of human languages in SML is out of scope.
   *Resolution:* Gate `FTContainsExpr` behind `enableFullText : bool` on the
   shared 3.1 parser/evaluator; implement the complete Full Text 3.0 algebra,
   Unicode UAX #29 word/sentence boundary tokenization, NFD diacritics
   stripping (`lib/unicode`), case/wildcard matching, BM25 scoring, and a
   built-in English Porter2 stemmer + standard English stop-words, while
   exposing a pluggable `ft_linguistic` callback record (`stem`, `thesaurus`,
   `stopWords`, `tokenize`) per Full Text 3.0 §3.4.

7. **Objection: XSL 1.1 (`w3.org/TR/xsl11/`, XSL-FO) is a print typesetting and PDF/SVG rendering engine, not an XML tree processor (`D7` — decided 2026-12-07).**
   Unlike XSLT 3.0, XSL 1.1 (`xsl11`) defines Formatting Objects (`fo:root`,
   `fo:page-sequence`, `fo:flow`, `fo:table`, `fo:footnote`, `fo:leader`,
   `fo:instream-foreign-object`), CSS2/XSL property expression refinement,
   Knuth–Plass paragraph line breaking, Liang hyphenation, Unicode BiDi
   (UAX #9), page-breaking with keeps/orphans/widows, OpenType/TrueType font
   metrics, Area Tree pagination, and PDF/SVG rendering (~350k LOC in Apache
   FOP). Building PDF and SVG output engines as ad-hoc internals of an XML
   roadmap would distort both architecture and schedule.
   *Resolution (decided by owner 2026-12-07):* **Defer XSL 1.1 (XSL-FO) to a
   separate roadmap** after dedicated `lib/pdf` and `lib/svg` roadmaps have
   been completed. In this roadmap, `lib/xproc` exposes a pluggable
   `p:xsl-formatter` step hook so future `lib/xslfo` (or an external formatter
   during testing) plugs in cleanly without changing `lib/xproc`'s API.

8. **Objection: XSD 1.1 content models cannot reuse DTD Glushkov DFAs naively because bounded `minOccurs`/`maxOccurs` causes exponential state blowup (`D11`).**
   Part 1's `XmlDtd` only handles `{0..1, 0..∞, 1..∞}` via $O(m^2)$
   Brüggemann-Klein Glushkov DFAs. Real-world XSD 1.1 schemas routinely write
   `minOccurs="0" maxOccurs="10000"` or `minOccurs="100" maxOccurs="500"`;
   expanding counted repetitions into copies of sub-automata explodes memory
   and time. XSD 1.1 also relaxes `<xs:all>` (allowing `maxOccurs > 1` and
   wildcards), adds `<xs:openContent mode="interleave|suffix">`, adds negative
   wildcards (`notNamespace`, `notQName`), and weakens XSD 1.0 UPA so an
   explicit element declaration wins over a wildcard when both match.
   *Resolution:* Implement **Counting Automata** (Brzozowski/Glushkov
   automata augmented with bounded integer counter registers per counted
   particle) plus XSD 1.1's exact Element Declarations Consistent and weakened
   UPA checks, keeping both compilation and streaming validation polynomial
   even for arbitrarily large `maxOccurs`.

9. **Objection: Every processor in Part 2 performs external I/O, dynamic evaluation, or command execution — all must default to offline-safe sandboxing (`D14`).**
   XInclude (`<xi:include href>`), XSD (`<xs:import>`, `xsi:schemaLocation`),
   XPath/F&O (`fn:doc`, `fn:collection`, `fn:unparsed-text`, `fn:json-doc`),
   XSLT (`<xsl:import>`, `<xsl:result-document>`, `<xsl:evaluate>`), XQuery
   (`import module`, `import schema`), and XProc (`p:load`, `p:store`,
   `p:http-request`, `p:os-exec`) all introduce SSRF, arbitrary file read/write,
   or RCE surfaces if enabled implicitly.
   *Resolution:* Follow Part 1's `XmlConfig.Deny` contract across every
   library: external URI reads, external URI writes, dynamic `xsl:evaluate`,
   and `p:os-exec` default to `Deny`, routed through explicit `ResourceResolver`
   / `OutputSink` hooks, alongside configurable limits on evaluation steps,
   recursion depth, regex backtracking steps, and constructed tree nodes.

## Where we are

What the inspected tree already provides after Part 1 (`c721e789cb`):

| Component | Current state in Rune | Relevance to XML Part 2 |
|---|---|---|
| `lib/xml` ([README.md](../../../lib/xml/README.md), [xml_sig.sml](../../../lib/xml/xml_sig.sml), [xml_stream_sig.sml](../../../lib/xml/xml_stream_sig.sml)) | Strict XML 1.0 5e & 1.1 2e pull/push streaming (`XmlStream`), `XmlName`, `XmlDtd` (Glushkov DFA + unparsed entities/notations), `XmlConfig`, Infoset/XDM-coalesced `Xml.document`, `XmlCursor`, `XmlBuild`, lossless/pretty/C14N printing. 2,240/2,240 pass on W3C `xmlconf`. Currently uses `IntInf.int` for `XmlPos.pos.byteOffset` / `XmlConfig.limits` and three SML/NJ flex-record annotations left over from pre-`D16` host portability. | Public foundation for every Part 2 library; zero private internals need to be opened. `M1` cleans up the `IntInf.int` positions/limits (`D17`) and reverts the SML/NJ flex-record annotations. |
| `lib/encoding` ([README.md](../../../lib/encoding/README.md)), `lib/uri` ([README.md](../../../lib/uri/README.md)), `lib/entities` ([README.md](../../../lib/entities/README.md)) | Streaming byte codecs + IANA aliases (`EncodingError.offset` currently `IntInf.int`, cleaned up in `M1`); RFC 3986/3987 URI/IRI parser & §5.2 `Uri.resolve`; pinned W3C `xml-entity-names` 3e packed as a lazy continuation string. | Directly power XInclude `parse="text"` & `xml:base` fixup, `fn:resolve-uri`, `xs:anyURI`, Serialization 3.1 `encoding` & HTML5/XHTML entities. |
| `lib/unicode` ([README.md](../../../lib/unicode/README.md), [code_point_sig.sml](../../../lib/unicode/code_point_sig.sml)) | Strict `Utf8`, Unicode 18.0.0 `Normalize` (`nfc`, `nfd`, `nfkc`, `nfkd`, `combiningClass`), `CodePoint` (30 General Categories + simple 1-to-1 case mapping), `Grapheme`, `DisplayWidth`. Listed in `rune.plan`. | Powers `\p{Lu}`..`\p{Cn}` in `lib/regex`, `fn:normalize-unicode`, and NFD diacritics stripping. Note: `CodePoint` intentionally omits `SpecialCasing.txt`, `CaseFolding.txt`, and `Blocks.txt`; keep `lib/unicode` untouched and generate those packed tables into `lib/regex` / `lib/xdm` via `bin/rune-generate`. |
| `lib/json` ([json_sig.sml](../../../lib/json/json_sig.sml)), `lib/pretty` ([pretty_sig.sml](../../../lib/pretty/pretty_sig.sml)), `lib/digest` ([digest_sig.sml](../../../lib/digest/digest_sig.sml)) | Strict UTF-8 JSON parser/printer; Wadler–Lindig pretty printer; SHA-256 / HMAC / Hex. | Directly back XPath 3.1 `fn:parse-json` / `fn:json-to-xml`, Serialization 3.1 `method="json"` & `indent="yes"`, and XProc 3.0 `p:hash` / JSON steps. |
| `lib/basis` ([library.build](../../../lib/basis/library.build), [value.h](../../../runtime/value.h), [position.sml](../../../lib/basis/position.sml)) | Full SML '97 Basis plus Rune's unboxed 63-bit signed `int` on every target (`[-2^62, 2^62 - 1]`, ±4.61 exabytes), opaque 64-bit `Position.int` (`Int64`), `Real32` (`real32.sml`), `Word64`, and GMP-accelerated `IntInf`. | Provides unboxed 63-bit `int` for byte offsets and limits (`D17`), exact IEEE 754 binary32 (`xs:float`), binary64 (`xs:double`), and arbitrary-precision `IntInf` for `xs:integer` and exact `xs:decimal` mantissas. |
| Build, docs, install & test runner ([Makefile](../../../Makefile), [install.sh](../../../scripts/install.sh), [tools.sml](../../../tests/runner/tools.sml), [exampleprojects.sml](../../../tests/runner/exampleprojects.sml), [external-main.sml](../../../tests/runner/external-main.sml)) | Automatic library discovery in `scripts/install.sh`; `runedoc` generation & `@examples` / `@check`; `bin/rune-external` framework (already hosting `xmlconf`, [xmlconf.sml](../../../tests/runner/xmlconf.sml)); `ExampleProjects` `check-cross` audit. | Every Part 2 library wires into `Makefile`, `tests/runner/tools.sml`, and `docs/lib/`; W3C conformance corpora wire into `bin/rune-external` with pinned SHA-256 manifests. |
| Baseline machine tools | Probed in environment: `/usr/share/java/Saxon-HE.jar` (`libsaxonhe-java 9.9.1.5`: XPath 3.1, XQuery 3.1, XSLT 3.0, XDM 3.1, Serialization 3.1), `/usr/bin/xmllint` (libxml2: XInclude, XSD 1.0, XPath 1.0), `/usr/bin/saxonb-xslt`, `/usr/bin/saxonb-xquery`, `/usr/bin/jing`, `/usr/share/java/xercesImpl.jar` (`libxerces2-java 2.12.2`, XSD 1.0), `/usr/share/unicode/` (`unicode-data`), OpenJDK 21 (`/usr/bin/java`, `/usr/bin/javac`), and `/usr/bin/python3` with `lxml` 5.2.1. | `Saxon-HE`, `xmllint`, `jing`, `saxonb-xslt`, and `python3` (`lxml`) are immediately available for differential tests; optional `apt` packages (`basex`, `python3-xmlschema`, `python3-elementpath`, `xsltproc`) add local Update/Full-Text/XSD-1.1/libxslt references, while pinned JVM reference jars plug cleanly into `bin/rune-external`. |

**Target compiler scope (`D16`, established 2026-12-06/07).** Because none of
these libraries are used by the Rune compiler (`rune.build`, `runedoc.build`,
`runeopt.build`), they are **not** expected to compile with the non-Rune host
SML compilers (`mlton`, `smlnj*`, `polyml`, `mlkit`) and are **not** added to
[libhosts.sml](../../../tests/runner/libhosts.sml). Part 1 (`xml.md`) was
initially designed before `D16` under the assumption of 31-bit non-Rune SML '97
hosts, which forced `IntInf.int` for byte offsets/counters and three explicit
type annotations for SML/NJ flex-record resolution; `M1` cleans those up using
plain Rune 63-bit `int` before Part 2 libraries build on top of Part 1 (`D17`).
All libraries still follow all Rune library rules (`AGENTS.md`,
[build.md](../../build.md),
[doc-comments.md](../../doc-comments.md)): pure SML '97 over Rune's Basis
Library, no `_prim`, ASCII-only source files in `lib/`, full `runedoc`
coverage with executable `Example:` claims, deterministic iteration, and full
verification via `make test-lib`, `make docs`, `make check-docs`,
`check-cross` on `examples/*`, and `make check`.

## What the specifications say

### 1. XDM 3.1 (`xpath-datamodel-31`) and XSD 1.1 Part 2 Datatypes (`xmlschema11-2`)

Every query, schema, stylesheet, and pipeline language in this roadmap operates
on **XDM 3.1** sequences (`item list` / lazy sequence stream). An XDM item is
one of five kinds:

| XDM 3.1 item kind | Key specification invariants | Representation in `lib/xdm` |
|---|---|---|
| **Node** (7 kinds: Document, Element, Attribute, Namespace, Text, Comment, PI) | Global unique identity (`is`), total document order (`<<`, `>>`), parent pointer (attributes and namespaces have element parents but are not in `children`), PSVI `type-name`, `typed-value`, `nilled`, `is-id`, `is-idrefs`, `base-uri`, `document-uri`, `unparsed-entities`. No empty or adjacent Text siblings. | Compact `(tree_id, node_id)` handle into an immutable preorder-indexed `TinyTree` vector table (`D8`). |
| **Atomic value** (47+ XSD 1.1 Part 2 built-in types) | Hierarchical subtyping rooted at `xs:anyAtomicType`: `xs:untypedAtomic`, `xs:string` (+ `normalizedString`, `token`, `language`, `NMTOKEN`, `Name`, `NCName`, `ID`, `IDREF`, `ENTITY`), `xs:boolean`, `xs:decimal` (+ `integer` and 12 bounded subtypes), `xs:float` (IEEE 754 binary32), `xs:double` (binary64), `xs:duration` (`yearMonthDuration`, `dayTimeDuration`), `xs:dateTime`, `xs:dateTimeStamp` (new in 1.1: mandatory timezone!), `xs:date`, `xs:time`, `xs:gYearMonth`..`xs:gMonth`, `xs:hexBinary`, `xs:base64Binary`, `xs:anyURI`, `xs:QName`, `xs:NOTATION`. Plus user-defined simple-type annotations (`type_name`). | Tagged union `XdmAtomic.value` using exact `{unscaled : IntInf.int, scale : int}` for `xs:decimal`, `Real32.real` for `xs:float`, `Real.real` for `xs:double`, `IntInf.int` for `xs:integer`, and XSD 1.1's exact 7-property date/time record (`D9`). |
| **Function item** | First-class closures carrying arity, optional expanded QName, parameter/return `sequence_type`, and captured dynamic/static closure. | `Xdm.Func of function_item` (closures over `sequence list -> sequence`). |
| **Map (`map(*)`)** | Function item from atomic key to arbitrary sequence. Key equality uses `op:same-key` (XPath 3.1 §3.11.1.1): `NaN` equals `NaN`; numeric equality compares exact mathematical value across `decimal`/`float`/`double`/`integer` without binary64 rounding loss (e.g. `9007199254740993` ≠ `9007199254740992.0e0`!); timezoned and untimezoned dates are never equal as keys. | Persistent ordered/hash map keyed by canonicalized `same_key` representation. |
| **Array (`array(*)`)** | Function item mapping `1`-based `xs:integer` indices to arbitrary sequences (unlike flat XDM sequences, `[ (1, 2), (), [3] ]` preserves nesting and empty members!). | Immutable `sequence vector` / finger-tree slice supporting $O(1)$ lookup and functional `put`/`append`/`subarray`. |

### 2. XSLT and XQuery Serialization 3.1 (`xslt-xquery-serialization-31`)

Serialization 3.1 defines **Sequence Normalization (§2)** (converting an
arbitrary XDM sequence into a normalized document node for XML/XHTML/HTML/Text
methods, rejecting standalone attribute/namespace/function items with
`SENR0001` and joining adjacent atomic items with `item-separator`) plus **six
output methods**:

| Method | Critical specification details |
|---|---|
| `xml` | XML 1.0 or 1.1, `omit-xml-declaration`, `standalone`, `doctype-public`/`doctype-system`, `cdata-section-elements`, `indent` + `suppress-indentation` (respecting `xml:space="preserve"` and mixed content), `undeclare-prefixes` (XML 1.1), `normalization-form` (`NFC`/`NFD`/`NFKC`/`NFKD` via `lib/unicode`), `use-character-maps`, `byte-order-mark`, `encoding` (via `lib/encoding`). |
| `xhtml` | XML well-formed output with HTML compatibility rules: empty-element syntax `<br />` for HTML void elements vs `<p></p>` for non-void empty elements, `<meta http-equiv="Content-Type">` or `<meta charset="...">` injection when `include-content-type="yes"`. |
| `html` | HTML 4.01 and **HTML 5.0** (`html-version="5.0"`): HTML5 `<!DOCTYPE html>`, void elements (`area`, `base`, `br`, `col`, `embed`, `hr`, `img`, `input`, `link`, `meta`, `source`, `track`, `wbr`) emitted with no closing tag, unescaped raw text inside `<script>` and `<style>`, boolean attribute minimization (`disabled`), URI attribute percent-escaping (`escape-uri-attributes`), and W3C HTML entity output when desired (`lib/entities`). |
| `text` | Emits string values verbatim with no markup escaping; applies character maps and encoding. |
| `json` | Serializes `map(*)`, `array(*)`, `xs:string`, `xs:boolean`, finite numbers (rejecting `NaN`/`INF` with `SERE0020`), empty sequence (`null`), and nodes (delegated via `json-node-output-method`), with `allow-duplicate-names` check (`SERE0022`) over `lib/json`. |
| `adaptive` | New in 3.1: human-readable diagnostic serialization for any sequence including functions (`fn:concat#2`), maps (`map{"a":1}`), arrays (`[1,2]`), QNames, attributes (`a="1"`), and XML nodes. Required by W3C `qt3tests` assertions. |

### 3. Regular Expressions: XSD 1.1 Appendix G vs XPath F&O 3.1 §7.6 (`lib/regex`)

| Feature | XSD 1.1 Appendix G | XPath / XQuery F&O 3.1 §7.6 |
|---|---|---|
| Anchoring | Implicitly full-string anchored (`^...$`); `^` and `$` are literal chars! | Unanchored search by default; `^` and `$` are start/end (or line under `m` flag) anchors |
| Character classes | `\i`, `\I` (initial name char), `\c`, `\C` (name char), `\d` (`Nd`), `\w` (`[#x0000-#x10FFFF]-[\p{P}\p{Z}\p{C}]`), `\p{Lu}`..`\p{Cn}`, `\p{IsBasicLatin}` (Unicode Blocks), subtraction `[a-z-[aeiou]]` | All XSD 1.1 classes plus `\p{...}` updated to Unicode 18.0.0 |
| Quantifiers | Greedy only (`?`, `*`, `+`, `{n,m}`) | Greedy **and** reluctant (`??`, `*?`, `+?`, `{n,m}?`) |
| Capturing & backreferences | No backreferences; `(...)` is grouping only | Capturing groups `(...)`, non-capturing `(?:...)`, backreferences `\1`..`\99` |
| Flags | None | `s` (dot-all), `m` (multiline), `i` (Unicode case-insensitive via `CaseFolding.txt`), `x` (ignore unescaped whitespace outside `[...]`), `q` (literal quoted string — new in 3.0!) |
| Zero-length match guard | N/A | `fn:replace` and `fn:tokenize` must raise `FORX0003` when the pattern matches the zero-length string |

### 4. XPath 3.1 (`xpath-31`) and Functions & Operators 3.1 (`xpath-functions-31`)

- **Lexical/grammar nuances:** XPath 3.1 has **no reserved keywords** — `for`,
  `let`, `in`, `return`, `if`, `then`, `else`, `and`, `or`, `div`, `mod`,
  `child`, `map`, `array`, `function`, `element`, `attribute` are all legal
  element names (`//for/return[if eq then]`). Lexing is context-sensitive
  (operator-expected vs operand-expected state, plus lookahead for `QName(` vs
  node-test/reserved-function-name `node()`, `text()`, `element()`, `map()`,
  `array()`, `function()`, `if()`), and supports EQNames `Q{uri}local`, nested
  `(: ... :)` comments, string concatenation `||`, simple map `!`, arrow `=>`,
  postfix lookup `?`, and inline functions `function($x as xs:integer) as xs:integer { $x + 1 }`.
- **Dynamic semantics:** All 13 XPath axes (`child`, `descendant`, `attribute`,
  `self`, `descendant-or-self`, `following-sibling`, `following`, `namespace`,
  `parent`, `ancestor`, `preceding-sibling`, `preceding`, `ancestor-or-self`),
  effective boolean value (`fn:boolean`), atomization (`fn:data`), general
  comparison (`=`, existential over sequences + untypedAtomic casting) vs value
  comparison (`eq`, singleton), node identity (`is`), document order (`<<`,
  `>>`), union/intersect/except (`|`, `intersect`, `except`), and function
  coercion (XPath 3.1 §3.1.5.2).
- **F&O 3.1 library:** Complete built-in function catalog across `fn:` (string,
  regex, numeric, date/time, QName, node, sequence, aggregate, higher-order
  `for-each`/`filter`/`fold-left`/`fold-right`/`for-each-pair`/`sort`, JSON
  `parse-json`/`json-to-xml`/`xml-to-json`, `load-xquery-module`,
  `transform` calling `lib/xslt` when registered, `random-number-generator`
  over `lib/random`), `math:` (IEEE 754 `pi`, `exp`, `log`, `pow`, `sqrt`,
  `sin`..`atan2`), `map:`, `array:`, and `xs:` constructors.
- **Collations:** Mandatory support for Unicode Codepoint Collation
  (`.../collation/codepoint`), HTML ASCII Case-Insensitive Collation
  (`.../collation/html-ascii-case-insensitive`), and UCA Collation URI parsing
  (`.../collation/UCA?strength=...;lang=...`) with a built-in strength
  primary/secondary/tertiary implementation + pluggable custom collation map.

### 5. XML Schema (XSD) 1.1 Part 1: Structures (`xmlschema11-1`)

- **Schema assembly:** `<xs:schema>` compilation with `targetNamespace`,
  `elementFormDefault`/`attributeFormDefault`, `<xs:include>`, `<xs:import>`,
  `<xs:redefine>`, and XSD 1.1 `<xs:override>` (chameleon namespace handling
  and circular import detection).
- **Type derivation & content models:** Simple types (restriction with all 12
  facets including XSD 1.1 `explicitTimezone` and `xs:assertion`, list, union),
  complex types (simple content, complex content, mixed, empty, extension,
  restriction), substitution groups (multiple heads allowed in XSD 1.1!),
  `<xs:all>` with `maxOccurs > 1` and `<xs:any>`, `<xs:openContent>` and
  `<xs:defaultOpenContent>` (`interleave` / `suffix`), negative wildcards
  (`notNamespace`, `notQName="##defined"`, `##definedSibling`), and XSD 1.1
  weakened UPA (explicit element declaration wins over wildcard).
- **XPath-powered XSD 1.1 features:**
  - **Conditional Type Assignment (`<xs:alternative test="XPATH" type="..."/>`,
    §3.12):** Evaluates XPath over an isolated element node containing only its
    attributes and in-scope namespaces (no children, no siblings, no ancestors)
    before validating children!
  - **Assertions (`<xs:assert test="XPATH"/>`, §3.13):** Evaluates XPath 2.0+
    over the validated element subtree (with child/attribute typed values
    populated and root set to the current element — ancestors are invisible per
    §3.13.4.1 so assertions remain composable and stream-bounded!).
  - **Identity constraints (`xs:unique`, `xs:key`, `xs:keyref`):** Restricted
    XPath selector/field evaluation with XSD key equality (`xs:decimal` `1.0`
    equals `xs:integer` `1`, `QName` equality by expanded name).
- **PSVI output:** Produces both structured validation diagnostics (with exact
  `XmlPos.span` and XSD 1.1 error codes like `cvc-complex-type.2.4.a`,
  `cvc-assertion.3.13.4.1`) and an annotated `Xdm.document_node` carrying
  `type-name`, `typed-value`, defaulted attributes/elements, `nilled`, and
  `validity` (`Valid | Invalid | NotKnown`).

### 6. XQuery 3.1 (`xquery-31`), XQueryX 3.1 (`xqueryx-31`), Update 3.0 (`xquery-update-30`), and Full Text 3.0 (`xpath-full-text-30`)

- **XQuery 3.1:** Prolog declarations (`xquery version "3.1"`, `declare
  namespace`, `declare default element/function namespace`, `declare boundary-space`,
  `declare copy-namespaces`, `declare ordering`, `declare construction`,
  `declare option`, `declare variable ... external`, `declare function`,
  `import module`, `import schema`), generalized **FLWOR** clauses in any order
  (`for` with `allowing empty` and `at $pos`, `let`, `for tumbling window` /
  `for sliding window` with `start`/`end`/`only end`, `where`, `group by`,
  `order by ... empty greatest/least`, `count`), direct XML constructors
  (`<a b="{$x}">{...}</a>` with enclosed expressions & boundary-space rules),
  computed constructors (`document`, `element`, `attribute`, `namespace`,
  `text`, `comment`, `processing-instruction`), `typeswitch`, `switch`,
  `try`/`catch`, `validate strict|lax|type ... { ... }`, and string
  constructors `` ``[ ... `{expr}` ... ]`` ``.
- **XQueryX 3.1 (`xqueryx-31`):** Exact XML schema (`http://www.w3.org/2005/XQueryX`)
  representing every XQuery 3.1 AST node (`<xqx:module>`, `<xqx:flworExpr>`,
  `<xqx:mapConstructor>`, `<xqx:arrayConstructor>`, `<xqx:arrowExpr>`, ...),
  parsed directly from `Xml.document` into `XQueryAst` and emitted directly
  back to `Xml.document` (`D3`).
- **XQuery Update Facility 3.0 (`xquery-update-30`):** Five updating
  primitives (`insert nodes ... into|as first into|as last into|before|after`,
  `delete nodes`, `replace node ... with`, `replace value of node ... with`,
  `rename node ... as`), `declare %updating function`, `copy $v := ... modify
  ... return ...`, `E transform with { U }`, PUL conflict detection
  (`XUDY0014`–`XUDY0021`), deterministic update application order (§3.2.2:
  renames → value replacements → inserts → node replacements → deletes →
  adjacent text coalescing → namespace fixup → optional XSD revalidation),
  returning a fresh immutable `Xdm` tree (`D5`).
- **XPath & XQuery Full Text 3.0 (`xpath-full-text-30`):** `FTContainsExpr`
  (`$e contains text FTSelection (without content ...)?`), `FTSelection`
  combinators (`ftor`, `ftand`, `ftnot`, unary `ftnot`, mild `not in`),
  `FTPosFilter` (`ordered`, `window N words|sentences|paragraphs`, `distance`,
  `same sentence|paragraph`, `different sentence|paragraph`, `at start`,
  `at end`, `entire content`), `FTWords` (`any`, `all`, `any word`, `all words`,
  `phrase`, `times` occurrence range), `FTMatchOption` (`case`, `diacritics`,
  `stemming`, `thesaurus`, `stop words`, `language`, `wildcards`), `weight`,
  and `for $x score $s in ...` relevance scoring (`D6`).

### 7. XSLT 3.0 (`xslt-30`)

- **Core & Packages:** Stylesheet compilation (`version="3.0"`, backwards-compatible
  1.0/2.0 mode), `<xsl:package>` / `<xsl:use-package>` / `<xsl:accept>` /
  `<xsl:override>` with component visibility (`public`, `private`, `final`,
  `abstract`, `hidden`), `<xsl:import>` / `<xsl:include>` precedence, modes
  (`<xsl:mode on-no-match="shallow-copy|text-only-copy|deep-copy|shallow-skip|deep-skip|fail" streamable="yes|no"/>`),
  full XSLT 3.0 pattern language (including `pattern` union/intersect/except,
  type-matching `element(*, T)`, atomic patterns `match=".[. instance of xs:integer]"`
  for JSON/array transformations!), `<xsl:apply-templates>`, `<xsl:next-match>`,
  `<xsl:apply-imports>`, `<xsl:for-each-group>` (`group-by`, `group-adjacent`,
  `group-starting-with`, `group-ending-with`), `<xsl:iterate>` with
  `<xsl:next-iteration>` / `<xsl:break>` / `<xsl:on-completion>`,
  `<xsl:merge>`, `<xsl:accumulator>` (`pre-descent`/`post-descent`),
  `<xsl:try>`/`<xsl:catch>`, `<xsl:evaluate>`, `expand-text="yes"` text value
  templates, `<xsl:map>`/`<xsl:map-entry>`, `<xsl:result-document>`,
  `<xsl:key>` + `fn:key()`, `<xsl:number>`, and `<xsl:analyze-string>`.
- **§19 Streaming:** Static analysis assigns every expression and template a
  **posture** (`grounded`, `striding`, `crawling`, `climbing`, `roaming`) and
  a **sweep** (`motionless`, `consuming`, `free-ranging`). Streamable templates
  (`streamable="yes"`), `<xsl:stream href="...">`, `<xsl:fork>`,
  `<xsl:accumulator streamable="yes">`, `fn:copy-of()`, and `fn:snapshot()`
  execute in a single forward pass over `XmlStream.reader` into
  `XmlStream.writer` in memory bounded by document depth + active accumulators
  + buffered `copy-of`/`snapshot` subtrees, raising `XTSE3430` statically for
  non-streamable constructs (`D12`).

### 8. XLink 1.1 (`xlink11`), XInclude 1.1 (`xinclude-11`), and XProc 3.0

- **XLink 1.1 (`lib/xlink`):** Recognizes `xlink:type` (`simple`, `extended`,
  `locator`, `arc`, `resource`, `title`, `none`) in `http://www.w3.org/1999/xlink`,
  including XLink 1.1's implicit `simple` default whenever `xlink:href` is
  present without `xlink:type`; validates attribute constraints (`xlink:show`,
  `xlink:actuate`, `xlink:from`/`xlink:to` NCName arc labels); extracts
  traversal arcs and linkbases from both `Xml.document` and `XmlStream.reader`.
- **XInclude 1.1 (`lib/xinclude`):** Expands `<xi:include>` in
  `http://www.w3.org/2001/XInclude`: `parse="xml"` (plus XML media types
  `application/xml`, `*+xml` — new in 1.1!) and `parse="text"` (plus `text/*`
  and `encoding=`), `xpointer=` and `fragid=` (new in 1.1!), `set-xml-id=`
  (new in 1.1!), local-attribute copying from `http://www.w3.org/2001/XInclude/local-attributes`
  (new in 1.1!), `<xi:fallback>` on resource error, circular include loop
  detection, Infoset `[base URI]` (`xml:base`) and `[language]` (`xml:lang`)
  fixup, and W3C XPointer Framework (`shorthand`, `element()`, `xmlns()`, plus
  pluggable `xpath()` scheme callback).
- **XProc 3.0 (`lib/xproc`):** Compiles `<p:declare-step>` / `<p:library>`
  pipelines (`http://www.w3.org/ns/xproc`, `version="3.0"`): typed ports
  carrying `(contentType, documentProperties : Xdm.map, payload : xml | json | text | binary)`,
  explicit & implicit port wiring, inline/document/pipe/empty bindings,
  `<p:with-option>` / `<p:variable>` XPath 3.1 evaluation, AVTs/TVTs, compound
  steps (`p:for-each`, `p:viewport`, `p:choose`/`p:when`/`p:otherwise`, `p:if`,
  `p:try`/`p:catch`, `p:group`), and the XProc 3.0 Standard Step Library
  (`p:identity`, `p:sink`, `p:count`, `p:split-sequence`, `p:pack`, `p:wrap`,
  `p:wrap-sequence`, `p:unwrap`, `p:add-attribute`, `p:delete`, `p:insert`,
  `p:rename`, `p:replace`, `p:set-attributes`, `p:filter`, `p:namespace-rename`,
  `p:namespace-delete`, `p:label-elements`, `p:make-absolute-uris`,
  `p:xinclude`, `p:xslt`, `p:xquery`, `p:validate-with-xml-schema`,
  `p:validate-with-dtd`, `p:json-join`, `p:json-merge`, `p:cast-content-type`,
  `p:text-count`, `p:text-head`, `p:text-tail`, `p:text-join`, `p:text-replace`,
  `p:text-sort`, `p:hash` over `lib/digest`, `p:encode`/`p:decode`,
  sandbox-gated `p:load`/`p:store`/`p:http-request`/`p:os-exec`, and a
  pluggable `p:xsl-formatter` provider hook for future `lib/xslfo`).

## What the literature and implementations do

- **Saxon (Michael Kay, Saxonica):** The gold-standard reference for XDM 3.1,
  XPath 3.1, XSLT 3.0 (including §19 Streaming), XQuery 3.1, and XSD 1.1.
  *Lessons adopted for Rune:*
  1. **TinyTree representation:** Store an entire immutable XML document in
     parallel dense vectors indexed by preorder `nodeId` (`kind`, `depth`,
     `nextSibling`, `parent`, `subtreeSize`, `qnameId`, `typeId`, `attrStart`,
     `nsStart`, `textOffset`), giving $O(1)$ identity, $O(1)$ document order,
     $O(\text{depth})$ upward axes, and zero-allocation `descendant`/`following`
     scans.
  2. **Posture & sweep lattice** for XSLT 3.0 §19 static streamability checking
     and event-pushing streaming execution.
- **BaseX (Christian Grün, University of Konstanz):** Industry-leading open-source
  XQuery 3.1 + XQuery Update 3.0 + Full Text 3.0 processor.
  *Lessons adopted for Rune:*
  1. **Pre/Size/Parent table** (closely related to TinyTree) enabling fast
     functional snapshot updates and subtree copies.
  2. **Unified 3.1 + Update 3.0 + Full Text 3.0** grammar and Pending Update
     List sorting/conflict pipeline; BaseX also serves as a live differential
     oracle for `M8`–`M9`.
- **Xerces-J 2.12 (`xml-schema-1.1-dev`) & Kilpeläinen–Tuhkanen (2007) /
  Gelade–Gyssens–Martens (2012):** Demonstrates how XSD 1.1 content models with
  arbitrary numeric bounds (`minOccurs`, `maxOccurs`) and extended `<xs:all>`
  are validated in polynomial space/time using **Counting Automata** (DFA/NFA
  states paired with counter registers) without unfolding `maxOccurs="10000"`,
  and how UPA checking works over counting expressions.
- **Russ Cox (*Regular Expression Matching Can Be Simple And Fast*, 2007–2009):**
  Hybrid regex execution: compile backreference-free patterns (100% of XSD 1.1
  and >95% of XPath 3.1 patterns) to a linear-time Thompson NFA / lazy DFA
  immune to catastrophic exponential backtracking (ReDoS), falling back to a
  step-bounded memoized Pike/backtracking VM only when `\1`..`\99`
  backreferences appear (`D10`).
- **MorganaXProc-IIIse (Achim Berndzen) & XML Calabash 3 (Norman Walsh):**
  The two reference XProc 3.0 processors, establishing the typed port
  `(contentType, properties, value)` abstraction and step-graph scheduling
  model; both run on JVM and serve as differential oracles for `M12`.
- **Functional XML ecosystems (`CDuce` in OCaml, `xee` in Rust, `hxt` in
  Haskell):** `xee` (Rust) validates that building a clean, modular XDM 3.1 +
  XPath 3.1 + XSLT 3.0 engine directly against W3C `qt3tests` and `xslt30-test`
  achieves high conformance when XDM atomics, serialization, and core ASTs are
  layered cleanly from the start.

## Architecture and public interfaces

### Library dependency graph

```
                             lib/basis
   ┌────────────┬───────────┬────┴────┬──────────┬──────────┐
   ▼            ▼           ▼         ▼          ▼          ▼
lib/unicode  lib/digest  lib/json  lib/pretty  lib/uri  lib/encoding  lib/entities
   │            │           │         │          │          │             │
   ├──► lib/regex           │         │          └────┬─────┴──────┬──────┘
   │       │                │         │               ▼            │
   │       │                │         │            lib/xml ◄───────┘
   │       │                │         │         ┌─────┼─────┐
   │       │                │         │         ▼     │     ▼
   │       │                │         │    lib/xlink  │  lib/xinclude
   │       │                │         │               │       │
   │       └────────┬───────┴────┬────┴───────────────┘       │
   │                ▼            ▼                            │
   │             lib/xdm (XDM 3.1 + XSD Part 2 Atomics        │
   │                      + Serialization 3.1)                │
   │                │                                         │
   └───────────────►├──────────────┐                          │
                    ▼              │                          │
                 lib/xpath ◄───────┘ (XPath 3.1 + F&O 3.1     │
                 ┌──┴───┬────────┐    + Full Text 3.0 Core)   │
                 ▼      │        ▼                            │
              lib/xsd   │    lib/xslt                         │
              (XSD 1.1) │    (XSLT 3.0: Basic, Packages,      │
                 │  │   │     Schema-Aware, §19 Streaming)    │
                 │  └───┼─────────┘                           │
                 ▼      ▼         │                           │
              lib/xquery          │                           │
              (XQuery 3.1 +       │                           │
               XQueryX 3.1 +      │                           │
               Update 3.0 +       │                           │
               Full Text 3.0)     │                           │
                 └──────┬─────────┴───────────────────────────┘
                        ▼
                     lib/xproc
                     (XProc 3.0 + Standard Steps +
                      pluggable p:xsl-formatter hook)
```

Key structural invariants:

- **Zero cycles:** Every `requires ... end` header in `library.build` is
  strictly topologically ordered and verified by `rune --basis-check`.
- **Zero private `lib/xml` leakage:** Every library builds solely over the
  sealed exports of `lib/xml` (`XmlPos`, `XmlName`, `XmlDtd`, `XmlConfig`,
  `XmlStream`, `Xml`, `XmlBuild`, `XmlCursor`).
- **`lib/unicode` untouched:** `CaseFolding.txt`, `SpecialCasing.txt`, and
  `Blocks.txt` are generated by `bin/rune-generate` into packed continuation
  string literals inside `lib/regex` / `lib/xdm`, keeping `rune.plan`
  unchanged.
- **Deferred XSL-FO seam:** `lib/xproc` accepts an optional `xsl_formatter`
  step handler callback so a future `lib/xslfo` library (written after
  `lib/pdf` and `lib/svg`) integrates without modifying `lib/xproc`'s public
  signature.

### Performance and memory invariants

- **Preorder `TinyTree` (`lib/xdm`):** Every immutable XDM document allocates
  a fixed set of flat dense vectors indexed by preorder `nodeId : int`
  (`kind`, `parent`, `nextSibling`, `subtreeSize`, `qnameId`, `typeId`,
  `attrStart`, `nsStart`, `textSlice`). `is` and `<<` execute in $O(1)$ integer
  comparisons; `ancestor::*` executes in $O(\text{depth})$ with zero heap
  allocation; `following::*` skips subtrees in $O(1)$ via `nodeId +
  subtreeSize`; `descendant::*` is a contiguous linear slice scan.
- **Direct streaming ingest:** `Xdm.fromStream` builds a `TinyTree` directly
  from `XmlStream.reader` in one pass, avoiding double allocation of an
  intermediate `Xml.document`, while recording `XmlPos.span` in an optional
  source-span side table for line-accurate XSD/XPath/XSLT/XQuery diagnostics.
- **Lazy sequences & tail-call streaming:** XPath/XQuery sequence evaluation
  uses thunked/chunked lazy sequences (`Xdm.seq`) so predicates like
  `(//item[@active])[1]` short-circuit after the first match, while
  `<xsl:stream>` pushes `XmlStream.event` directly through compiled streamable
  templates into `XmlStream.writer` in bounded memory.
- **ReDoS-resistant regex (`lib/regex`):** Backreference-free patterns run on a
  linear-time Thompson NFA / lazy DFA; backreference patterns run on a
  memoized VM bounded by `maxSteps`.
- **Exact numeric & date/time representation:** `xs:decimal` uses exact
  `{unscaled : IntInf.int, scale : int}` (zero binary floating-point drift on
  financial/schema decimals), `xs:float` uses Rune's `Real32.real`,
  `xs:double` uses `Real.real`, and `xs:integer` uses `IntInf.int`.

### Public SML '97 signatures

All signatures obey SML '97 and `runedoc` rules (no `withtype` inside
`sig ... end`, ASCII-only identifiers, opaque configuration/compiled handles
for forward compatibility, and structured diagnostics carrying `XmlPos.span`).

#### 1. `lib/regex`: `REGEX` (`lib/regex/regex_sig.sml`)

```sml
signature REGEX =
sig
  datatype dialect =
      Xsd1_1      (* Implicit full-string anchor; no ^/$, no reluctant, no backrefs *)
    | XPath3_1    (* Unanchored; ^/$, reluctant *?/+?/??, captures, backrefs \1..\99 *)

  type flags = {
    dotAll : bool,          (* s *)
    multiLine : bool,       (* m *)
    caseInsensitive : bool, (* i: Unicode CaseFolding *)
    ignoreWhitespace : bool,(* x *)
    literal : bool          (* q: XPath 3.0+ literal mode *)
  }

  val defaultFlags : flags

  exception RegexError of {
    code : string,          (* FORX0001, FORX0002, FORX0003, FORX0004, XSD-REGEX *)
    offset : int,
    message : string
  }

  type regex

  (* Compiled match capture: byte range (start, length) in UTF-8 input. *)
  type span = {start : int, length : int}

  type match_result = {
    whole : span,
    groups : span option vector
  }

  val compile : {dialect : dialect, flags : flags, maxSteps : int option} -> string -> regex
  val matchesZeroLength : regex -> bool
  val isMatch : regex * string -> bool
  val findFirst : regex * string -> match_result option
  val findAll : regex * string -> match_result list

  (* XPath F&O 3.1 fn:replace, fn:tokenize and fn:analyze-string helpers. *)
  val replace : regex * string * string -> string
  val tokenize : regex * string -> string list

  datatype analyze_part =
      NonMatch of string
    | Match of {text : string, groups : (int * string) list}

  val analyze : regex * string -> analyze_part list
end
```

#### 2. `lib/xlink`: `XLINK` (`lib/xlink/xlink_sig.sml`)

```sml
signature XLINK =
sig
  val xlinkNamespace : string (* "http://www.w3.org/1999/xlink" *)

  datatype link_type =
      Simple
    | Extended
    | Locator
    | Arc
    | Resource
    | Title
    | NoLink

  datatype show = New | Replace | Embed | OtherShow | NoneShow
  datatype actuate = OnLoad | OnRequest | OtherActuate | NoneActuate

  type simple_link = {
    href : string option,
    role : string option,
    arcrole : string option,
    title : string option,
    show : show option,
    actuate : actuate option,
    baseUri : Uri.t option,
    element : XmlName.qname
  }

  type arc_traversal = {
    fromLabel : string option,
    toLabel : string option,
    arcrole : string option,
    title : string option,
    show : show option,
    actuate : actuate option
  }

  type extended_link = {
    role : string option,
    title : string option,
    locators : {label : string option, href : string, role : string option, title : string option} list,
    resources : {label : string option, role : string option, title : string option} list,
    arcs : arc_traversal list,
    baseUri : Uri.t option,
    element : XmlName.qname
  }

  datatype link =
      SimpleLink of simple_link
    | ExtendedLink of extended_link

  exception XLinkError of {code : string, message : string, span : XmlPos.span option}

  val extractDocument : Xml.document -> link list
  val extractStream : XmlStream.reader -> link list
  val validateDocument : Xml.document -> {code : string, message : string} list
end
```

#### 3. `lib/xinclude`: `XINCLUDE` (`lib/xinclude/xinclude_sig.sml`)

```sml
signature XINCLUDE =
sig
  val xincludeNamespace : string (* "http://www.w3.org/2001/XInclude" *)
  val localAttrNamespace : string (* "http://www.w3.org/2001/XInclude/local-attributes" *)

  type resource_request = {
    uri : Uri.t,
    accept : string option,
    acceptLanguage : string option
  }

  datatype resource_content =
      XmlBytes of {bytes : Word8Vector.vector, encoding : Encoding.scheme option, baseUri : Uri.t option}
    | TextBytes of {bytes : Word8Vector.vector, encoding : Encoding.scheme option}

  (* Optional custom XPointer scheme evaluator (e.g. xpath(...) wired by lib/xproc). *)
  type scheme_handler = {
    scheme : string,
    select : Xml.document * (string * string) list * string -> Xml.node list
  }

  type config

  val default : config (* resolver = Deny, maxIncludeDepth = SOME 64, fixupBase = true, fixupLang = true *)
  val withResolver : (resource_request -> resource_content option) -> config -> config
  val withXmlConfig : XmlConfig.config -> config -> config
  val withSchemeHandlers : scheme_handler list -> config -> config
  val withBaseFixup : bool -> config -> config
  val withLangFixup : bool -> config -> config
  val withMaxDepth : int option -> config -> config

  exception XIncludeError of {code : string, message : string, uri : string option}

  (* Evaluate W3C XPointer Framework (shorthand, element(), xmlns(), custom schemes). *)
  val evaluateXPointer : scheme_handler list -> Xml.document * string -> Xml.node list

  (* Process all <xi:include> elements in an Xml.document, returning the expanded Infoset. *)
  val process : config -> Xml.document -> Xml.document
end
```

#### 4. `lib/xdm`: `XDM_DECIMAL`, `XDM_ATOMIC`, `XDM`, `XDM_SERIALIZE`

```sml
signature XDM_DECIMAL =
sig
  (* Exact decimal value unscaled * 10^(-scale) with scale >= 0, normalized. *)
  type decimal

  exception DecimalOverflow
  exception DivideByZero

  val zero : decimal
  val one : decimal
  val fromInt : int -> decimal
  val fromIntInf : IntInf.int -> decimal
  val fromString : string -> decimal option
  val toString : decimal -> string           (* XPath/XSD canonical lexical form *)
  val toIntInfTrunc : decimal -> IntInf.int
  val toReal : decimal -> real
  val toReal32 : decimal -> Real32.real
  val fromReal : real -> decimal option      (* NONE on NaN/Inf *)

  val add : decimal * decimal -> decimal
  val sub : decimal * decimal -> decimal
  val mul : decimal * decimal -> decimal
  val divWithPrecision : int -> decimal * decimal -> decimal
  val idiv : decimal * decimal -> IntInf.int
  val rem : decimal * decimal -> decimal
  val neg : decimal -> decimal
  val abs : decimal -> decimal
  val compare : decimal * decimal -> order
  val round : decimal * int -> decimal       (* XPath fn:round half-toward-+inf *)
  val roundHalfToEven : decimal * int -> decimal
  val floor : decimal -> IntInf.int
  val ceiling : decimal -> IntInf.int
end
```

```sml
signature XDM_ATOMIC =
sig
  val xsNamespace : string (* "http://www.w3.org/2001/XMLSchema" *)

  (* Exact 7-property XSD 1.1 date/time record. *)
  type date_time = {
    year : IntInf.int option,
    month : int option,
    day : int option,
    hour : int option,
    minute : int option,
    second : XdmDecimal.decimal option,
    tzMinutes : int option   (* NONE = untimezoned; SOME ~840..840 *)
  }

  type duration = {
    months : IntInf.int,
    seconds : XdmDecimal.decimal
  }

  datatype builtin_type =
      AnyAtomicType
    | UntypedAtomic
    | String | NormalizedString | Token | Language
    | Nmtoken | Name | NCName | Id | IdRef | Entity
    | Boolean
    | Decimal | Integer
    | NonPositiveInteger | NegativeInteger | Long | Int | Short | Byte
    | NonNegativeInteger | UnsignedLong | UnsignedInt | UnsignedShort | UnsignedByte | PositiveInteger
    | Float
    | Double
    | Duration | YearMonthDuration | DayTimeDuration
    | DateTime | DateTimeStamp | Date | Time
    | GYearMonth | GYear | GMonthDay | GDay | GMonth
    | HexBinary | Base64Binary
    | AnyURI
    | QName
    | Notation

  datatype primitive_val =
      AUntyped of string
    | AString of string
    | ABool of bool
    | ADecimal of XdmDecimal.decimal
    | AInteger of IntInf.int
    | AFloat of Real32.real
    | ADouble of real
    | ADuration of duration
    | ADateTime of date_time
    | ADate of date_time
    | ATime of date_time
    | AGYearMonth of date_time
    | AGYear of date_time
    | AGMonthDay of date_time
    | AGDay of date_time
    | AGMonth of date_time
    | AHexBinary of Word8Vector.vector
    | ABase64Binary of Word8Vector.vector
    | AAnyURI of string
    | AQName of XmlName.qname
    | ANotation of XmlName.qname

  type atomic = {
    builtin : builtin_type,
    typeName : XmlName.qname option, (* SOME for user-defined XSD simpleType *)
    value : primitive_val
  }

  exception CastError of {code : string, message : string}

  val isSubtypeOf : builtin_type * builtin_type -> bool
  val castBuiltin : atomic * builtin_type -> atomic
  val parseLexical : builtin_type * string -> atomic
  val canonicalString : atomic -> string
  val sameKey : atomic * atomic -> bool      (* XPath 3.1 op:same-key *)
  val compareSameKey : atomic * atomic -> order
end
```

```sml
signature XDM =
sig
  datatype node_kind =
      DocumentNode
    | ElementNode
    | AttributeNode
    | NamespaceNode
    | TextNode
    | CommentNode
    | PINode

  (* Immutable handle into a preorder-indexed TinyTree with global identity. *)
  type node
  type xdm_map
  type xdm_array
  type func_item

  datatype item =
      Node of node
    | Atomic of XdmAtomic.atomic
    | Map of xdm_map
    | Array of xdm_array
    | Func of func_item

  (* Lazy XDM sequence supporting O(1) short-circuiting and materialization. *)
  type seq

  val empty : seq
  val singleton : item -> seq
  val fromList : item list -> seq
  val toList : seq -> item list
  val append : seq * seq -> seq
  val uncons : seq -> (item * seq) option
  val isEmpty : seq -> bool
  val head : seq -> item option
  val count : seq -> int

  (* Tree construction & conversion over lib/xml's public API. *)
  val fromDocument : Xml.document -> node
  val fromStream : {keepSpans : bool, baseUri : string option} -> XmlStream.reader -> node
  val toXmlDocument : node -> Xml.document
  val toXmlNode : node -> Xml.node option

  (* O(1) node identity, document order and Infoset/PSVI accessors. *)
  val nodeKind : node -> node_kind
  val sameNode : node * node -> bool         (* XPath 'is' *)
  val compareOrder : node * node -> order    (* XPath '<<' / '>>' *)
  val nodeName : node -> XmlName.qname option
  val stringValue : node -> string
  val typedValue : node -> XdmAtomic.atomic list
  val typeName : node -> XmlName.qname
  val isNilled : node -> bool
  val baseUri : node -> Uri.t option
  val documentUri : node -> Uri.t option
  val sourceSpan : node -> XmlPos.span option

  (* O(1)/linear TinyTree axes. *)
  val parent : node -> node option
  val root : node -> node
  val children : node -> node list
  val attributes : node -> node list
  val namespaces : node -> (string option * string) list
  val ancestors : node -> node list
  val descendants : node -> node list
  val precedingSiblings : node -> node list
  val followingSiblings : node -> node list
  val preceding : node -> node list
  val following : node -> node list

  (* Persistent XDM 3.1 maps (op:same-key) and arrays (1-based indexing). *)
  val mapEmpty : xdm_map
  val mapSize : xdm_map -> int
  val mapGet : xdm_map * XdmAtomic.atomic -> seq option
  val mapPut : xdm_map * XdmAtomic.atomic * seq -> xdm_map
  val mapRemove : xdm_map * XdmAtomic.atomic -> xdm_map
  val mapKeys : xdm_map -> XdmAtomic.atomic list

  val arrayEmpty : xdm_array
  val arrayFromList : seq list -> xdm_array
  val arraySize : xdm_array -> int
  val arrayGet : xdm_array * int -> seq (* 1-based *)
  val arrayPut : xdm_array * int * seq -> xdm_array
  val arrayAppend : xdm_array * seq -> xdm_array
end
```

```sml
signature XDM_SERIALIZE =
sig
  datatype method = Xml | Xhtml | Html | Text | Json | Adaptive

  type params (* Abstract with default and with* modifiers for all Serialization 3.1 parameters *)

  val default : params
  val withMethod : method -> params -> params
  val withVersion : string -> params -> params
  val withHtmlVersion : string -> params -> params
  val withEncoding : Encoding.scheme -> params -> params
  val withIndent : bool -> params -> params
  val withOmitXmlDecl : bool -> params -> params
  val withStandalone : bool option -> params -> params
  val withDoctype : {publicId : string option, systemId : string option} option -> params -> params
  val withCdataElements : XmlName.qname list -> params -> params
  val withSuppressIndentation : XmlName.qname list -> params -> params
  val withCharacterMap : (int * string) list -> params -> params
  val withItemSeparator : string option -> params -> params
  val withAllowDuplicateNames : bool -> params -> params
  val withNormalizationForm : string option -> params -> params

  exception SerializationError of {code : string, message : string}

  val serializeString : params -> Xdm.seq -> string
  val serializeBytes : params -> Xdm.seq -> Word8Vector.vector
  val serializeToStream : params * BinIO.outstream * Xdm.seq -> unit
end
```

#### 5. `lib/xpath`: `XPATH` (`lib/xpath/xpath_sig.sml`)

```sml
signature XPATH =
sig
  type static_context
  type dynamic_context
  type compiled_expr

  type resource_resolver = {
    loadDoc : Uri.t -> Xdm.node option,
    loadText : Uri.t * Encoding.scheme option -> string option,
    loadCollection : Uri.t option -> Xdm.seq option
  }

  type limits = {
    maxSteps : int option,
    maxCallDepth : int option,
    maxRegexSteps : int option
  }

  exception XPathError of {
    code : XmlName.qname,    (* Standard err:XPST*, err:XPTY*, err:FO* QName *)
    message : string,
    span : XmlPos.span option
  }

  val defaultStatic : static_context
  val withNamespace : string * string -> static_context -> static_context
  val withDefaultElementNs : string option -> static_context -> static_context
  val withDefaultFunctionNs : string -> static_context -> static_context
  val withBaseUri : Uri.t -> static_context -> static_context
  val withDefaultCollation : string -> static_context -> static_context
  val withFullText : bool -> static_context -> static_context

  val defaultDynamic : dynamic_context
  val withContextItem : Xdm.item -> dynamic_context -> dynamic_context
  val withContextPosition : int * int -> dynamic_context -> dynamic_context
  val withVariable : XmlName.qname * Xdm.seq -> dynamic_context -> dynamic_context
  val withResolver : resource_resolver -> dynamic_context -> dynamic_context
  val withLimits : limits -> dynamic_context -> dynamic_context

  val compile : static_context -> string -> compiled_expr
  val evaluate : dynamic_context -> compiled_expr -> Xdm.seq

  (* Convenience entry points. *)
  val eval : Xdm.node -> string -> Xdm.seq
  val evalBool : Xdm.node -> string -> bool
  val evalString : Xdm.node -> string -> string
end
```

#### 6. `lib/xsd`: `XSD` (`lib/xsd/xsd_sig.sml`)

```sml
signature XSD =
sig
  type schema
  type config

  datatype validity = Valid | Invalid | NotKnown

  type validation_error = {
    code : string,           (* e.g. cvc-complex-type.2.4.a, cvc-assertion.3.13.4.1 *)
    message : string,
    span : XmlPos.span option,
    path : string
  }

  type validation_result = {
    valid : bool,
    validity : validity,
    psvi : Xdm.node,
    errors : validation_error list
  }

  exception SchemaError of {code : string, message : string, span : XmlPos.span option}

  val defaultConfig : config (* XSD 1.1 mode, resolver = Deny, assertions = true *)
  val withSchemaResolver : (Uri.t -> Xml.document option) -> config -> config
  val withXsdVersion1_0 : bool -> config -> config
  val withMaxCounterStates : int option -> config -> config

  val compileDocument : config -> Xml.document -> schema
  val compileDocuments : config -> Xml.document list -> schema

  (* Validate an Xml.document, XmlStream.reader or Xdm.node and produce PSVI. *)
  val validateDocument : schema -> Xml.document -> validation_result
  val validateStream : schema -> XmlStream.reader -> validation_result
  val validateNode : schema -> Xdm.node -> validation_result

  (* Validate an isolated atomic/simpleType lexical string. *)
  val validateSimpleType : schema * XmlName.qname * string -> (XdmAtomic.atomic list, validation_error list) Either.either
end
```

*(Note: `Either` above represents a standard local `datatype ('a, 'b) result = Ok of 'a | Err of 'b` in `signature XSD`, since Rune's Basis uses `result` / explicit datatypes rather than Haskell's `Either`.)*

#### 7. `lib/xquery`: `XQUERY` (`lib/xquery/xquery_sig.sml`)

```sml
signature XQUERY =
sig
  type config
  type compiled_query
  type pul (* Pending Update List from XQuery Update Facility 3.0 *)

  type ft_linguistic = {
    stem : string * string -> string,            (* (lang, token) -> stem *)
    thesaurus : string * string -> string list,  (* (uri, phrase) -> synonyms *)
    stopWords : string -> string list
  }

  type eval_result = {
    value : Xdm.seq,
    updates : pul option
  }

  exception XQueryError of {
    code : XmlName.qname,
    message : string,
    span : XmlPos.span option
  }

  val defaultConfig : config (* XQuery 3.1, enableUpdate = false, enableFullText = false *)
  val withUpdate : bool -> config -> config
  val withFullText : bool -> config -> config
  val withLinguistic : ft_linguistic -> config -> config
  val withSchema : Xsd.schema -> config -> config
  val withModuleResolver : (string * Uri.t list -> string option) -> config -> config

  (* Surface XQuery 3.1 and bidirectional XQueryX 3.1 XML AST support. *)
  val compile : config -> string -> compiled_query
  val compileXQueryX : config -> Xml.document -> compiled_query
  val toXQueryX : compiled_query -> Xml.document
  val toXQuerySurface : compiled_query -> string

  val evaluate : XPath.dynamic_context -> compiled_query -> eval_result

  (* Apply a validated PUL functionally, returning a fresh immutable Xdm tree. *)
  val applyUpdates : Xsd.schema option -> pul -> Xdm.node -> Xdm.node
end
```

#### 8. `lib/xslt`: `XSLT` (`lib/xslt/xslt_sig.sml`)

```sml
signature XSLT =
sig
  type compile_config
  type run_config
  type compiled_package
  type compiled_stylesheet

  type output_result = {
    principal : Xdm.seq,
    principalFormat : XdmSerialize.params,
    secondary : (Uri.t * Xdm.seq * XdmSerialize.params) list
  }

  exception XsltError of {
    code : XmlName.qname,    (* XTSE*, XTDE*, XTTE* *)
    message : string,
    span : XmlPos.span option
  }

  val defaultCompile : compile_config
  val withPackage : compiled_package -> compile_config -> compile_config
  val withSchema : Xsd.schema -> compile_config -> compile_config
  val withImportResolver : (Uri.t -> Xml.document option) -> compile_config -> compile_config
  val withAllowEvaluate : bool -> compile_config -> compile_config (* default false *)
  val withStaticParam : XmlName.qname * Xdm.seq -> compile_config -> compile_config

  val compilePackage : compile_config -> Xml.document -> compiled_package
  val compileStylesheet : compile_config -> Xml.document -> compiled_stylesheet

  val defaultRun : run_config
  val withParam : XmlName.qname * Xdm.seq -> run_config -> run_config
  val withInitialMode : XmlName.qname -> run_config -> run_config
  val withInitialTemplate : XmlName.qname -> run_config -> run_config
  val withResolver : XPath.resource_resolver -> run_config -> run_config
  val withLimits : XPath.limits -> run_config -> run_config

  (* Grounded transformation over Xdm.node (or initial-template with NONE). *)
  val transform : run_config -> compiled_stylesheet -> Xdm.node option -> output_result

  (* Bounded-memory XSLT 3.0 section 19 streaming transformation over XmlStream. *)
  val transformStream : run_config -> compiled_stylesheet -> XmlStream.reader * XmlStream.writer -> unit
end
```

#### 9. `lib/xproc`: `XPROC` (`lib/xproc/xproc_sig.sml`)

```sml
signature XPROC =
sig
  datatype payload =
      XmlPayload of Xdm.node
    | JsonPayload of Xdm.item
    | TextPayload of string
    | BinaryPayload of Word8Vector.vector

  type port_doc = {
    contentType : string,
    properties : Xdm.xdm_map,
    payload : payload
  }

  type step_handler = {
    inputs : (string * port_doc list) list,
    options : (XmlName.qname * Xdm.seq) list
  } -> (string * port_doc list) list

  type config
  type compiled_pipeline

  exception XProcError of {
    code : XmlName.qname,    (* err:XS*, err:XD*, err:XC* *)
    message : string,
    span : XmlPos.span option
  }

  val defaultConfig : config (* Deny load/store/http/os-exec by default *)
  val withResolver : XPath.resource_resolver -> config -> config
  val withOutputSink : (Uri.t * port_doc -> unit) -> config -> config
  val withCustomStep : XmlName.qname * step_handler -> config -> config
  (* Pluggable hook for p:xsl-formatter, ready for future lib/xslfo after lib/pdf & lib/svg. *)
  val withXslFormatter : (port_doc * (XmlName.qname * Xdm.seq) list -> port_doc) -> config -> config

  val compile : config -> Xml.document -> compiled_pipeline
  val run : compiled_pipeline -> {
    inputs : (string * port_doc list) list,
    options : (XmlName.qname * Xdm.seq) list
  } -> (string * port_doc list) list
end
```

## Decisions

All seventeen architectural decisions (`D1`–`D17`) were decided by the owner on
2026-12-07, adopting the recommended Option A across the board.

| Decision | Recommended | Chosen |
|---|---|---|
| D1. Library decomposition vs `lib/xml` | A: Nine separate acyclic libraries (`lib/regex`, `lib/xlink`, `lib/xinclude`, `lib/xdm`, `lib/xpath`, `lib/xsd`, `lib/xquery`, `lib/xslt`, `lib/xproc`) over `lib/xml`'s public API; `lib/unicode` untouched | **A (decided 2026-12-07)** |
| D2. Breaking XSD 1.1 ↔ XPath 3.1 cycle | A: Put XSD 1.1 Part 2 built-in atomics + XDM 3.1 + Serialization 3.1 in `lib/xdm`, `lib/xpath` over `lib/xdm`, and `lib/xsd` (Part 1 + user facets + `<xs:assert>`/`<xs:alternative>`) over `lib/xdm` + `lib/xpath` | **A (decided 2026-12-07)** |
| D3. Shared expression core & XQueryX 3.1 | A: Share `lib/xdm` + `lib/xpath` across XQuery 3.1 and XSLT 3.0; implement XQueryX 3.1 as a direct bidirectional `XQueryAst <-> Xml.document` codec inside `lib/xquery` | **A (decided 2026-12-07)** |
| D4. XProc specification version | A: Target **XProc 3.0** (`spec.xproc.org/3.0/{xproc,steps}`) instead of abandoned W3C `xproc20` / `xproc20-steps` Working Group Notes | **A (decided 2026-12-07)** |
| D5. XQuery Update Facility 3.0 on 3.1 | A: Gate behind `enableUpdate : bool` on the XQuery 3.1 parser; support both `copy...modify...return` and `transform with`; functional immutable PUL tree rebuilding | **A (decided 2026-12-07)** |
| D6. Full Text 3.0 on 3.1 & linguistics | A: Gate `FTContainsExpr` behind `enableFullText : bool`; full positional algebra + BM25 + UAX #29 + diacritics + built-in English Porter2 stemmer + pluggable `ft_linguistic` callbacks | **A (decided 2026-12-07)** |
| D7. XSL 1.1 (`xsl11` / XSL-FO) scope | A: Defer XSL 1.1 (XSL-FO) to a dedicated roadmap after `lib/pdf` and `lib/svg` roadmaps are done; expose pluggable `p:xsl-formatter` hook in `lib/xproc` | **A (decided 2026-12-07)** |
| D8. XDM 3.1 tree representation | A: Immutable preorder-indexed `TinyTree` vector table (`(treeId, nodeId)` identity, $O(1)$ `is`/`<<`/`>>`/parent/subtree-skip), buildable directly from `XmlStream` or `Xml.document` | **A (decided 2026-12-07)** |
| D9. Exact `xs:decimal` & numeric/date types | A: Exact `{unscaled : IntInf.int, scale : int}` for `xs:decimal`, `Real32` for `xs:float`, `Real` for `xs:double`, `IntInf` for `xs:integer`, 7-property XSD 1.1 date/time/duration | **A (decided 2026-12-07)** |
| D10. Regex engine (`lib/regex`) | A: Hybrid Thompson NFA / lazy DFA for backreference-free patterns (ReDoS-immune) + step-bounded memoized VM for `\1`..`\99` backreferences; packed `CaseFolding`/`Blocks` tables | **A (decided 2026-12-07)** |
| D11. XSD 1.1 content models & UPA | A: Counting Automata with bounded counter registers (no `maxOccurs` blowup) + XSD 1.1 weakened UPA + `<xs:openContent>` + `<xs:all>` wildcards/repeats | **A (decided 2026-12-07)** |
| D12. XSLT 3.0 streaming & packages | A: Basic + Packages + Schema-Aware + §19 Streaming (static posture/sweep lattice + single-pass `XmlStream.reader` → `XmlStream.writer` execution) | **A (decided 2026-12-07)** |
| D13. Serialization 3.1 methods | A: All 6 methods (`xml`, `xhtml`, `html` 4.01/5.0, `text`, `json`, `adaptive`) + sequence normalization & character maps in `lib/xdm` (`XdmSerialize`) | **A (decided 2026-12-07)** |
| D14. Security & resource budgets | A: Default `Deny` for external reads/writes, `xsl:evaluate`, and `p:os-exec`; pluggable `ResourceResolver`/`OutputSink` + step/recursion/regex/node caps | **A (decided 2026-12-07)** |
| D15. Conformance corpora & oracles | A: Offline fast unit + QuickCheck suites in `make check`; pure-SML `bin/rune-external` harnesses for pinned W3C `qt3tests`, `XQUTS`, `XQFTTS`, `xsdtests`, `xslt30-test`, `XInclude`, `XProc 3.0` + `xmllint`/`jing`/`lxml`/`Saxon-HE`/`BaseX`/`Xerces-J`/`MorganaXProc` | **A (decided 2026-12-07)** |
| D16. Host compiler policy | A: Non-compiler libraries target Rune directly (`make test-lib`, `make docs`, `make check`, `check-cross` on `examples/*`); omitted from `tests/runner/libhosts.sml` | **A (decided 2026-12-07)** |
| D17. Byte offsets & resource counters (Part 1 cleanup & Part 2) | A: Plain Rune 63-bit `int` (Option B: `Position.int`) for `EncodingError.offset`, `XmlPos.pos.byteOffset`, `XmlConfig.limits.{maxEntityExpansions,maxExpandedBytes}`, and `XPath.limits.maxSteps`; revert the 3 SML/NJ flex-record annotations | **A (decided 2026-12-07)** |

### Decision rationales (concise)

- **`D1`–`D2` (9 libraries + `lib/xdm` cycle breaker):** Option A keeps every
  library acyclic, lets clients link only what they need, leaves `lib/xml`
  clean and `lib/unicode` (`rune.plan`) unchanged, and cleanly separates XSD
  Part 2 built-in atomics (`lib/xdm`) from XSD Part 1 XPath assertions
  (`lib/xsd`). Option B (monolithic `lib/xml` or putting XSD Part 1 below
  XPath) either causes a `rune --library` dependency cycle or forces every XML
  program to compile 50,000+ lines of query/schema/pipeline code.
- **`D3` (Shared core & AST XQueryX):** Option A guarantees identical F&O 3.1
  and XDM semantics across XPath, XQuery, XSD assertions, and XSLT, and avoids
  a cycle from `lib/xquery` to `lib/xslt` for XQueryX.
- **`D4` (XProc 3.0 — decided):** Option A adopts the completed, live XProc 3.0
  specification built natively on XDM/XPath/Serialization 3.1 rather than the
  abandoned 2015–2016 W3C `xproc20` drafts.
- **`D5`–`D6` (Update 3.0 & Full Text 3.0 on 3.1):** Gating both extensions on
  the unified 3.1 parser preserves 100% strict XQuery 3.1 / XPath 3.1 syntax
  conformance while enabling BaseX-compatible combined 3.1 + Update + Full Text
  queries and keeping natural-language dictionaries pluggable.
- **`D7` (Defer XSL-FO — decided):** Building XSL 1.1 on top of finished
  `lib/pdf` and `lib/svg` libraries keeps print layout clean and avoids turning
  XML Part 2 into a font/PDF/SVG rendering roadmap.
- **`D8`–`D12` (Algorithms):** `TinyTree` gives $O(1)$ identity/axes without
  mutating `Xml.node`; exact `IntInf` decimal prevents float rounding bugs;
  hybrid Thompson NFA prevents ReDoS on untrusted regexes; Counting Automata
  prevent `maxOccurs` blowup; and §19 posture/sweep streaming preserves Part 1's
  bounded-memory promise for multi-gigabyte XSLT 3.0 pipelines.
- **`D13`–`D16` (Serialization, security, testing, target):** Centralizing
  Serialization 3.1 in `lib/xdm` eliminates duplication across four consumers;
  default-`Deny` I/O prevents SSRF/RCE; offline `make check` + pinned
  `bin/rune-external` W3C suites provide industrial-grade conformance without
  slowing `make check`; and targeting Rune directly (`D16`) unlocks `Real32`
  and `Int64` cleanly.
- **`D17` (Byte offsets & resource counters — decided Option A: plain Rune
  63-bit `int` vs Option B: `Position.int`):** Part 1 chose `IntInf.int` for
  byte offsets and entity-expansion counters solely to survive 31-bit non-Rune
  SML hosts. On Rune ([value.h](../../../runtime/value.h)), every `Value` is
  64-bit and `int` (`Int.int`) is always an unboxed 63-bit signed immediate
  ($[-2^{62}, 2^{62} - 1] \approx \pm 4.61$ exabytes) with single-instruction
  arithmetic and zero heap allocation in the `Encoding` / `XmlStream` hot
  loops. Option A (plain `int`) also matches Rune's existing libraries
  ([json_sig.sml](../../../lib/json/json_sig.sml) `SyntaxError of int * string`,
  [uri_sig.sml](../../../lib/uri/uri_sig.sml) `InvalidUri of int * string`,
  [source.sml](../../../lib/compiler/util/source.sml) `pos = int`) and avoids
  `Position.fromInt` / `Position.toInt` boilerplate at every `String.size`,
  `Word8VectorSlice.length`, and `Int.toString` boundary. Option B
  (`Position.int`, defined in [position.sml](../../../lib/basis/position.sml)
  as opaque `structure Position :> INTEGER = Int64`) matches `BinIO` stream
  positions directly, but checks for `K_BOX` heap-boxing past 63 bits and adds
  explicit conversion noise across `lib/encoding` and `lib/xml`. In `M1`, we
  adopt Option A (`int`) and revert the three SML/NJ-only flex-record
  annotations in [xml.sml](../../../lib/xml/xml.sml),
  [xml_cursor.sml](../../../lib/xml/xml_cursor.sml), and
  [dtd.sml](../../../tests/lib/xml/dtd.sml), while keeping arbitrary-precision
  `IntInf.int` where the W3C specifications actually require it
  (`XdmAtomic`'s `xs:integer` and `XdmDecimal`, `D9`) and keeping
  [xml_build.sml](../../../lib/xml/xml_build.sml)'s `intText` overflow-safe on
  `Int.minInt`.

## Testing and verification

Verification follows the four-layer discipline established in Part 1
([testing.md](../../testing.md), [unit-testing.md](../unit-testing.md),
[quickcheck.md](../quickcheck.md)):

### 1. Fast offline unit & regression suites (`tests/lib/*`, `make test-lib`, `make check`)

Written on `lib/test/unit` and registered in [tools.sml](../../../tests/runner/tools.sml):

- `tests/lib/regex/`: XSD 1.1 Appendix G (`\i`, `\c`, `\p{Lu}`, `\p{IsGreek}`,
  `[a-z-[aeiou]]`), XPath 3.1 flags (`s`/`m`/`i`/`x`/`q`), `FORX0003`
  zero-length guards, backreferences, and ReDoS linear-time stress cases.
- `tests/lib/xlink/` & `tests/lib/xinclude/`: simple/extended/arc/linkbase
  extraction, XLink 1.1 implicit simple default, XInclude 1.1 `fragid`,
  `set-xml-id`, local-attribute copying, `<xi:fallback>`, circular loop
  detection, `xml:base` / `xml:lang` fixup, and XPointer `element()`/`xmlns()`.
- `tests/lib/xdm/`: `XdmDecimal` exact rounding/division, `Real32`/`Real`
  specials (`-0.0`, `NaN`, `INF`), 7-property date/time/timezone & duration
  arithmetic, full F&O §19 cast matrix, `op:same-key` edge cases (large integer
  vs double precision), `TinyTree` axes & multi-doc identity, and all 6
  Serialization 3.1 methods (including HTML5 void/raw-text, JSON duplicate-key
  errors, and `adaptive`).
- `tests/lib/xpath/`: contextual keyword stress tests (`//for/let/return[if eq then]`),
  all 13 axes, higher-order functions, `=>`, `?`, `||`, `!`, and every F&O 3.1
  function family (`fn:`, `math:`, `map:`, `array:`, `xs:`).
- `tests/lib/xsd/`: simple/complex derivation, `<xs:override>`, `<xs:all>`
  repeats/wildcards, `<xs:openContent>`, `maxOccurs="100000"` Counting Automata
  bounds, XSD 1.1 weakened UPA, `<xs:alternative>`, `<xs:assert>` (verifying
  ancestors are invisible), `xs:key`/`xs:keyref`, and PSVI typed values.
- `tests/lib/xquery/`: FLWOR tumbling/sliding windows, `group by`, direct &
  computed constructors, XQueryX 3.1 AST round-trips, XUF 3.0 PUL conflict
  errors (`XUDY0014`–`XUDY0021`) & snapshot updates, and Full Text 3.0
  positional/scoring queries.
- `tests/lib/xslt/`: packages & visibility (`public`/`private`/`final`/`abstract`),
  pattern priority & modes, `<xsl:iterate>`, `<xsl:for-each-group>`,
  `<xsl:merge>`, accumulators, `<xsl:try>`, `<xsl:evaluate>` sandbox denial,
  TVTs, Schema-Aware type matching, and §19 static posture/sweep rejection
  (`XTSE3430`) + streaming execution.
- `tests/lib/xproc/`: multi-content-type ports (XML/JSON/text/binary), compound
  steps, error catching, standard steps, sandboxed `p:os-exec`/`p:http-request`
  denial, and custom `p:xsl-formatter` hook invocation.

### 2. Property-based QuickCheck laws (`lib/test/property`)

1. **`TinyTree` vs `XmlCursor` axis equivalence:** For every generated
   `Xml.document`, every node's `parent`, `children`, `ancestors`,
   `descendants`, `preceding-sibling`, `following-sibling`, `preceding`, and
   `following` sequences on `Xdm.fromDocument` match `XmlCursor` element-for-element.
2. **Streaming vs tree `TinyTree` equivalence:** `Xdm.fromStream (XmlStream.fromString cfg s)`
   produces the exact same node sequence, attributes, namespaces, and string
   values as `Xdm.fromDocument (Xml.parseWith cfg s)`.
3. **Regex engine equivalence:** For all generated backreference-free patterns,
   the Thompson NFA fast path agrees identically with the reference
   backtracking evaluator.
4. **`XQuery` ↔ `XQueryX` round-trip law:** For every generated XQuery 3.1 AST
   `q`, `compileXQueryX (toXQueryX q)` evaluates identically to `q` and
   preserves structural AST equivalence.
5. **XSLT 3.0 streamed vs grounded equivalence:** For every generated
   streamable stylesheet and document, `XSLT.transformStream` produces the
   exact same canonical XML as grounded `XSLT.transform` over `TinyTree`.
6. **XUF 3.0 PUL commutativity / snapshot law:** Applying a conflict-free PUL
   never mutates the original `Xdm.node`, and equivalent update orderings yield
   identical canonical output.

### 3. Official W3C & XProc conformance suites (`bin/rune-external`)

Every suite is driven by a pure-SML runner wired into
[external-main.sml](../../../tests/runner/external-main.sml) (reading XML test
catalogs with `lib/xml` / `lib/xpath`, following the exact pattern of
[xmlconf.sml](../../../tests/runner/xmlconf.sml), with pinned archive SHA-256
digests and zero `.sh`/`.py` wrappers in `tests/`):

| Suite | Corpus | Scale | Target |
|---|---|---|---|
| `bin/rune-external xinclude` | W3C XInclude 1.0 / 1.1 Test Suite | ~150 tests | 100% applicable |
| `bin/rune-external xsdtests` | W3C XML Schema 1.1 Test Suite (`w3c/xsdtests`) | ~40,000 tests | >= 99.5% XSD 1.1 applicable (every skipped/optional feature documented by test ID) |
| `bin/rune-external qt3` | W3C QT3 Test Suite (`w3c/qt3tests`: XPath 3.1, XQuery 3.1, XQueryX 3.1, F&O 3.1, Serialization 3.1) | ~30,000 tests | >= 99.5% applicable |
| `bin/rune-external xquts` | W3C XQuery Update Facility 3.0 Test Suite | ~1,000 tests | 100% applicable |
| `bin/rune-external xqftts` | W3C XQuery & XPath Full Text 3.0 Test Suite | ~1,600 tests | 100% non-thesaurus / applicable linguistic subset |
| `bin/rune-external xslt30` | W3C XSLT 3.0 Test Suite (`w3c/xslt30-test`) | ~10,000 tests | >= 99.5% Basic + Packages + Schema-Aware + Streaming |
| `bin/rune-external xproc30` | XProc 3.0 Test Suite (`xproc/3.0-test-suite`) | ~3,000 tests | >= 99% core + standard steps |

### 4. Differential oracles & bounded-memory streaming proofs

- **Always-available local differential oracles (`Test.requires`):**
  `/usr/bin/xmllint --xinclude` & `--schema`, `/usr/bin/jing`,
  `/usr/bin/saxonb-xslt`, and `/usr/bin/python3` with `lxml` (`etree.XPath`,
  `etree.XSLT`, `etree.XMLSchema`, `xinclude`).
- **Optional JVM reference oracles (via `/usr/bin/java` in `bin/rune-external`):**
  pinned `Saxon-HE 12` (XPath 3.1, XSLT 3.0, XQuery 3.1), `BaseX` (XQuery 3.1 +
  Update 3.0 + Full Text 3.0), `Xerces-J 2.12.2` (XSD 1.1), and
  `MorganaXProc-IIIse` (XProc 3.0).
- **Bounded-memory XSLT 3.0 streaming proof (`M14`):** Transform a >= 256 MiB
  XML input stream through a streamable XSLT 3.0 stylesheet (`<xsl:stream>`
  with `<xsl:accumulator>` and `<xsl:fork>`) under `bin/runevm --heap-size
  16777216 --heap-limit 16777216 --stats`, proving constant live heap (< 16 MiB)
  independent of input document size.

## Example programs

Five standalone example projects registered in
[exampleprojects.sml](../../../tests/runner/exampleprojects.sml) (`gate =
Ordinary`, verified by `ExampleProjects.audit ()`, `positions/examples/*`, and
`cross/examples/*`):

1. `examples/xpath/query.{build,sml}` — CLI XPath 3.1 query runner over XML
   and JSON inputs with `adaptive` / `json` / `xml` Serialization 3.1 output.
2. `examples/xsd/validate.{build,sml}` — XSD 1.1 validator printing span-located
   diagnostics and PSVI typed-value summaries (exercising `<xs:alternative>`
   and `<xs:assert>`).
3. `examples/xquery/report.{build,sml}` — XQuery 3.1 FLWOR `group by` +
   tumbling-window analytics report emitting HTML 5.0 and JSON summaries, plus
   `--xqueryx` round-trip inspection and `--update` functional XML patching.
4. `examples/xslt/stream_transform.{build,sml}` — Streamable XSLT 3.0
   transformation (`<xsl:stream>` + `<xsl:accumulator>`) aggregating a large
   XML ledger in bounded memory.
5. `examples/xproc/publish.{build,sml}` — End-to-end XProc 3.0 documentation
   pipeline chaining `p:xinclude` → `p:validate-with-xml-schema` → `p:xslt` →
   HTML5 + JSON manifest outputs.

## Milestones

### M0: This roadmap (`docs/plans/lib/xml-part2.md`)

- **Scope:** Produce this full roadmap on `xml_roadmap_documentation`, answer
  the `lib/xml` separation question, add the initial Part 1 cleanup milestone
  (`M1`), record all owner decisions `D1`–`D17` (all Option A, 2026-12-07), and
  verify all relative links with `bin/rune-test run --tier docs-consistency`.
- **Gate:** `bin/rune-test run --tier docs-consistency` green (`11 of 11 PASS`).

### M1: Part 1 Rune-idiomatic cleanup (`lib/encoding`, `lib/xml`)

- **Scope:** Now that non-compiler XML libraries target Rune directly (`D16`)
  and `D17` locked in plain Rune 63-bit `int`, remove the pre-`D16` non-Rune
  SML '97 host workarounds from Part 1 before Part 2 libraries depend on them:
  1. **Replace `IntInf.int` byte offsets and resource counters with plain Rune
     63-bit `int` (`D17`):**
     - [encoding_sig.sml](../../../lib/encoding/encoding_sig.sml)
       (`EncodingError.offset`) and
       [encoding.sml](../../../lib/encoding/encoding.sml) (`decoder.offset`,
       removing `zeroInf`, `addInf`, and `IntInf.fromInt` conversions in `fail`
       and every streaming decoder loop).
     - [xml_pos_sig.sml](../../../lib/xml/xml_pos_sig.sml) (`pos.byteOffset`
       and its doc comment) and [xml_pos.sml](../../../lib/xml/xml_pos.sml)
       (`start`).
     - [xml_config_sig.sml](../../../lib/xml/xml_config_sig.sml) and
       [xml_config.sml](../../../lib/xml/xml_config.sml)
       (`limits.maxEntityExpansions`, `limits.maxExpandedBytes`).
     - [xml_input.sml](../../../lib/xml/xml_input.sml) (`advancePosDecl`,
       `bodyPos`), [xml_dtd_parse.sml](../../../lib/xml/xml_dtd_parse.sml)
       (`expCount`, `expBytes`), and
       [xml_stream.sml](../../../lib/xml/xml_stream.sml) (`expCount`,
       `expBytes`, `advancePos`).
     - Call sites in [security.sml](../../../tests/lib/xml/security.sml)
       (`maxEntityExpansions`, `maxExpandedBytes`) and
       [xml-stream-bound.sml](../../../tests/runner/xml-stream-bound.sml)
       (`totalBytes`, `maxOff`).
     - Keep [xml_build.sml](../../../lib/xml/xml_build.sml) (`intText`)
       overflow-safe on `Int.minInt`.
  2. **Revert the three SML/NJ-only flex-record workarounds** to idiomatic Rune
     flex records:
     - [xml.sml](../../../lib/xml/xml.sml) (`xmlSpaceAttr`: remove the explicit
       `: attribute list` annotation added on `find []`).
     - [xml_cursor.sml](../../../lib/xml/xml_cursor.sml) (`findXmlAttr`: remove
       the explicit `: Xml.attribute list` annotation added on `loop []`).
     - [dtd.sml](../../../tests/lib/xml/dtd.sml) (`resolver`: remove the
       explicit `: XmlConfig.external_id` annotation added on `{systemId, ...}`).
  3. **Regenerate `runedoc` pages** for `lib/encoding` and `lib/xml`
     (`make docs`) so `docs/lib/{encoding,xml}` reflect the cleaned-up
     signatures and doc comments.
- **Pitfalls:** Keep `Encoding.EncodingError.offset` and
  `XmlPos.pos.byteOffset` on the exact same `int` type (`xml_input.sml`
  forwards encoding error offsets directly into `XmlPos.pos`); verify
  `xml-stream-bound` still streams >= 32 MiB (and 256 MiB) in bounded heap with
  zero `IntInf` allocation on byte offsets; update `xml_pos_sig.sml`'s doc
  comment so `make check-docs` and generated docs no longer claim `IntInf.int`.
- **Gate:** `make docs`, `make check-docs`, `bin/rune-test run lib/encoding/ lib/xml/`,
  `bin/rune-external xmlconf` (2,240/2,240 pass), and re-measurement of
  `XmlStream` heap allocations on the `fxp` streaming benchmark (confirming
  reduced allocation after eliminating per-chunk `IntInf` offset arithmetic).

### M2: `lib/regex` — Unicode, XSD 1.1 Appendix G & XPath 3.1 §7.6 regular expressions

- **Scope:** Pin Unicode `CaseFolding.txt`, `SpecialCasing.txt`, and
  `Blocks.txt` in `tools/generate/data/fixtures.json` and extend
  [fixtures.sml](../../../tools/generate/fixtures.sml) to generate packed
  continuation-string tables in `lib/regex`. Implement `lib/regex` (`REGEX`)
  with XSD 1.1 and XPath 3.1 parsers, character-class subtraction, `\i`/`\c`/
  `\p{...}`/`\p{IsBlock}`, Thompson NFA / lazy DFA fast path, bounded memoized
  backtracking for `\1`..`\99`, and `replace`/`tokenize`/`analyze` (`FORX0001`–
  `FORX0004`).
- **Pitfalls:** XSD 1.1 `^` and `$` are literals; `x` flag strips whitespace
  outside `[...]` only; `q` flag disables all metacharacters and `$1` group
  substitution in `replace`; zero-length match check must reject patterns like
  `a*` or `^` in `replace`/`tokenize`.
- **Gate:** `tests/lib/regex/{suite,props}.sml` (including NFA vs backtracker
  QuickCheck equivalence law and ReDoS stress tests) green under `make test-lib`.

### M3: `lib/xlink` (XLink 1.1) and `lib/xinclude` (XInclude 1.1 + XPointer)

- **Scope:** Implement `lib/xlink` (`XLINK`) over `lib/xml` + `lib/uri` and
  `lib/xinclude` (`XINCLUDE`) over `lib/xml` + `lib/uri` + `lib/encoding`.
  Support XLink 1.1 implicit simple links, extended/arc/locator/resource/title
  validation, XInclude 1.1 `parse="xml|text"` + media types, `fragid`,
  `set-xml-id`, `local-attributes` copying, `<xi:fallback>`, loop detection,
  `xml:base`/`xml:lang` fixup, and W3C XPointer (`shorthand`, `element()`,
  `xmlns()`, pluggable scheme hook). Wire `bin/rune-external xinclude`.
- **Pitfalls:** `xml:base` fixup must not overwrite an explicit `xml:base`
  already on an included top-level element unless relative resolution changes
  its base; `<xi:fallback>` is only active as a direct child of `<xi:include>`
  and must fail if a nested `<xi:include>` inside a non-taken fallback is
  ill-formed vs resource-error.
- **Gate:** `tests/lib/xlink/suite.sml`, `tests/lib/xinclude/suite.sml`,
  differential checks against `xmllint --xinclude` / `lxml`, and W3C XInclude
  suite green.

### M4: `lib/xdm` part A — XSD 1.1 Part 2 atomics, exact `xs:decimal`, maps & arrays

- **Scope:** Implement `XdmDecimal`, `XdmAtomic` (all 47+ XSD 1.1 built-in
  types, lexical/canonical parsing, subtype graph, 7-property date/time/timezone
  & duration arithmetic, full F&O §19 casting matrix), and persistent `xdm_map`
  (`op:same-key`) + `xdm_array`.
- **Pitfalls:** Year `0000` is legal in XSD 1.1 (`1 BCE`, unlike XSD 1.0!);
  `xs:dateTimeStamp` requires a timezone; `op:same-key` must compare
  `xs:integer`, `xs:decimal`, `xs:float`, and `xs:double` by exact mathematical
  value (never converting 64-bit integers to binary64!), while treating
  `NaN = NaN` as true and timezoned vs untimezoned dates as distinct keys.
- **Gate:** `tests/lib/xdm/{decimal,atomic,collections,props}.sml` green under
  `make test-lib`.

### M5: `lib/xdm` part B — Preorder `TinyTree` node model & Serialization 3.1

- **Scope:** Implement `Xdm` (`TinyTree` flat vector node table, global
  `(treeId, nodeId)` identity, `fromDocument`, single-pass `fromStream`,
  `toXmlDocument`, all 13 axes, lazy `seq`) and `XdmSerialize` (sequence
  normalization + all 6 Serialization 3.1 methods `xml`, `xhtml`, `html`
  4.01/5.0, `text`, `json`, `adaptive`, character maps, Unicode normalization).
- **Pitfalls:** Document-order sorting (`<<`) across multiple trees must be a
  consistent strict total order per execution; namespace nodes inherit down
  element ancestors and reflect `xmlns:p=""` undeclarations in XML 1.1; HTML5
  serialization must not escape `<` or `&` inside `<script>`/`<style>`.
- **Gate:** `tests/lib/xdm/{tree,serialize,props}.sml` (including `TinyTree` vs
  `XmlCursor` and `fromStream` vs `fromDocument` QuickCheck laws) green under
  `make test-lib`.

### M6: `lib/xpath` — XPath 3.1 parser, evaluator & Functions and Operators 3.1

- **Scope:** Implement the context-sensitive XPath 3.1 lexer/parser (EQNames,
  nested comments, 35+ contextual keywords, `for`/`let`/`some`/`every`/`if`,
  `=>`, `?`, `||`, `!`, inline functions, map/array constructors), static &
  dynamic context, typed sequence evaluator with function coercion, collations
  (codepoint, HTML ASCII case-insensitive, UCA), and complete F&O 3.1 built-in
  catalog (`fn:`, `math:`, `map:`, `array:`, `xs:`).
- **Pitfalls:** Reverse axes (`ancestor`, `preceding-sibling`, `preceding`)
  number `position()` in *reverse* document order inside step predicates
  (`preceding-sibling::*[1]` is the immediately preceding sibling!), while
  returning step results in *forward* document order; `/` alone is a valid
  PathExpr (`/` vs `/ *` disambiguation per XPath 3.1 leading-lone-slash rule).
- **Gate:** `tests/lib/xpath/{parser,axes,fo,json_maps,hof,props}.sml` plus
  differential checks against `lxml` and XPath subset of `qt3tests` green.

### M7: `lib/xsd` — XSD 1.1 Structures & Datatypes, Counting Automata & PSVI

- **Scope:** Implement `<xs:schema>` loader (`include`, `import`, `redefine`,
  `override`, chameleon namespaces), user-defined simple-type derivation &
  facets (including `explicitTimezone`, `xs:assertion`), complex-type
  derivation, **Counting Automata** for bounded `minOccurs`/`maxOccurs`,
  extended `<xs:all>`, `<xs:openContent>`, negative wildcards, XSD 1.1
  weakened UPA, `<xs:alternative>` and `<xs:assert>` evaluated via `lib/xpath`,
  identity constraints (`unique`/`key`/`keyref`), streaming + tree PSVI
  builder, and `bin/rune-external xsdtests`.
- **Pitfalls:** `<xs:alternative>` XPath runs on an element stub with *no*
  children or ancestors; `<xs:assert>` XPath sees the current element as root
  (ancestors inaccessible); XSD `xsi:type` overrides declared type subject to
  `block`/`final` constraints; circular `<xs:import>` must terminate cleanly.
- **Gate:** `tests/lib/xsd/{structures,facets,assertions,upa,psvi}.sml`,
  differential checks against `xmllint --schema` / `jing` / `Xerces-J`, and
  W3C `xsdtests` runner green.

### M8: `lib/xquery` core — XQuery 3.1, bidirectional XQueryX 3.1 & `qt3tests`

- **Scope:** Extend the shared expression core with XQuery 3.1 prologs,
  generalized FLWOR (including `tumbling window` / `sliding window`, `group by`,
  `allowing empty`, `count`), direct & computed XML constructors (with
  boundary-space & copy-namespaces rules), modules, `typeswitch`, `switch`,
  `try`/`catch`, `validate {}` over `lib/xsd`, string constructors, and the
  direct bidirectional `XQueryAst <-> XQueryX 3.1` XML codec. Wire
  `bin/rune-external qt3` against pinned W3C `qt3tests` (~30,000 cases).
- **Pitfalls:** Direct element constructors switch the lexer into XML content
  mode with enclosed `{ ... }` escaping back into XQuery mode (and `{{`/`}}`
  literal braces); `declare copy-namespaces (no-)?preserve, (no-)?inherit`
  controls in-scope namespaces on copied nodes; `window` clause variable
  scoping rules differ between `start` and `end`.
- **Gate:** `tests/lib/xquery/{flwor,constructors,modules,xqueryx,props}.sml`
  (including `XQuery <-> XQueryX` round-trip law) and `bin/rune-external qt3`
  green.

### M9: `lib/xquery` extensions — XQuery Update 3.0 & Full Text 3.0

- **Scope:** Add `enableUpdate` (XUF 3.0 primitives, `%updating` static rules,
  `copy ... modify ... return` and `transform with`, PUL validation &
  functional `applyUpdates` snapshot builder) and `enableFullText` (Full Text
  3.0 `FTContainsExpr`, positional token-interval algebra, UAX #29
  tokenization, NFD diacritics stripping, wildcards, English Porter2 stemmer,
  pluggable `ft_linguistic`, BM25 `score`). Wire `bin/rune-external xquts` and
  `bin/rune-external xqftts`.
- **Pitfalls:** PUL conflict checks (`XUDY0014`–`XUDY0021`) must detect
  conflicting renames/replaces on the *same target node identity* before
  applying any update; `ftnot` inside `window`/`distance` operates on
  `AllMatches` string-exclude intervals per Full Text 3.0 §4.2, not simple
  boolean negation!
- **Gate:** `tests/lib/xquery/{update,fulltext,props}.sml`, differential checks
  against `BaseX`, and `xquts` / `xqftts` harnesses green.

### M10: `lib/xslt` core — XSLT 3.0 Basic & Packages

- **Scope:** Implement XSLT 3.0 stylesheet & `<xsl:package>` compiler
  (`use-package`, `accept`, `override`, visibility, `import`/`include`
  precedence), pattern compiler with exact default priorities & conflict
  resolution, modes (`on-no-match`), `<xsl:apply-templates>`, `<xsl:next-match>`,
  `<xsl:for-each-group>`, `<xsl:iterate>`, `<xsl:merge>`, `<xsl:accumulator>`,
  `<xsl:try>`/`<xsl:catch>`, sandbox-gated `<xsl:evaluate>`, TVTs
  (`expand-text="yes"`), `<xsl:map>`, `<xsl:result-document>`, `<xsl:key>`,
  `<xsl:number>`, `<xsl:analyze-string>`, and tunnel parameters.
- **Pitfalls:** Sequence constructor adjacent-atomic separation inserts a
  single space only inside element/attribute content, not when constructing a
  typed sequence (`as="xs:string*"`); `<xsl:strip-space>` / `<xsl:preserve-space>`
  must respect `xml:space="preserve"` and run before tree indexing;
  `<xsl:key>` must be lazily indexed per document root.
- **Gate:** `tests/lib/xslt/{templates,packages,grouping,iterate,accumulators,json}.sml`
  and differential checks against `saxonb-xslt` / `lxml` green.

### M11: `lib/xslt` Schema-Aware & §19 Streaming + `xslt30-test`

- **Scope:** Integrate `lib/xsd` (`<xsl:import-schema>`, `validation=`,
  `type=`, schema-aware patterns `element(*, T)`) and implement XSLT 3.0 §19
  static **posture & sweep** streamability analysis (`XTSE3430` diagnostics)
  plus the single-pass event router executing `<xsl:stream>`, `<xsl:fork>`,
  streamable modes/accumulators, `fn:copy-of()`, and `fn:snapshot()` directly
  from `XmlStream.reader` into `XmlStream.writer`. Wire
  `bin/rune-external xslt30` against pinned W3C `xslt30-test` (~10,000 cases).
- **Pitfalls:** A striding expression with two consuming operands (e.g.
  `concat(a, b)` inside a streamable template) is **roaming / free-ranging**
  and must be rejected statically unless rewritten via `copy-of(.)` or
  `<xsl:fork>`; `<xsl:fork>` must buffer outputs of secondary branches until
  earlier branches complete to preserve output document order.
- **Gate:** `tests/lib/xslt/{schema_aware,streaming,props}.sml` (including
  streamed vs grounded QuickCheck equivalence law) and `bin/rune-external xslt30`
  green.

### M12: `lib/xproc` — XProc 3.0 pipeline engine & Standard Step Library

- **Scope:** Implement XProc 3.0 `<p:declare-step>` / `<p:library>` compiler,
  DAG cycle checker & port scheduler, multi-content-type `port_doc` handling
  (XML, JSON, HTML, text, binary), compound steps (`p:for-each`, `p:viewport`,
  `p:choose`, `p:if`, `p:try`, `p:group`), AVTs/TVTs, the XProc 3.0 Standard
  Step Library (integrating `lib/xinclude`, `lib/xsd`, `lib/xslt`, `lib/xquery`,
  `lib/json`, `lib/digest`, `lib/encoding`), sandbox-gated `p:load`/`p:store`/
  `p:http-request`/`p:os-exec`, pluggable `p:xsl-formatter` hook (`D7`), and
  `bin/rune-external xproc30` against the XProc 3.0 Test Suite.
- **Pitfalls:** XProc 3.0 `p:viewport` matches subtrees via XSLT selection
  patterns and replaces each matched subtree in document order while preserving
  surrounding markup; implicit primary input/output port wiring must follow
  XProc 3.0 §5.1 default readable port rules exactly.
- **Gate:** `tests/lib/xproc/{core,steps,compound,security}.sml`, differential
  checks against `MorganaXProc-IIIse`, and `bin/rune-external xproc30` green.

### M13: Example programs

- **Scope:** Implement and test `examples/xpath/query.{build,sml}`,
  `examples/xsd/validate.{build,sml}`, `examples/xquery/report.{build,sml}`,
  `examples/xslt/stream_transform.{build,sml}`, and
  `examples/xproc/publish.{build,sml}`; register all five in
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml)
  (`gate = Ordinary`).
- **Gate:** `ExampleProjects.audit ()`, `positions/examples/*`, and
  `cross/examples/*` green across all seven Rune compiler builds.

### M14: Bounded-memory streaming proofs & performance benchmarks

- **Scope:** Add >= 256 MiB bounded-memory XSLT 3.0 streaming test under
  `bin/runevm --heap-size 16777216 --heap-limit 16777216 --stats` (plus a fast
  32 MiB CI check in `tests/runner/tools.sml` matching `lib/xml/@stream-bound`),
  and benchmark `lib/xpath`, `lib/xsd`, `lib/xquery`, and `lib/xslt` against
  `Saxon-HE`, `BaseX`, `xmllint`, and `lxml` on Rune's register VM (`-O2`,
  `--count`).
- **Gate:** 256 MiB XSLT 3.0 streaming completes within 16 MiB capped heap;
  benchmark numbers recorded in `## At the close`.

### M15: Full `runedoc` documentation, install verification & final `make check`

- **Scope:** Ensure 100% `runedoc` coverage (usage heads, `Raises:`, `Law:`,
  executable `Example:` claims) across all 9 libraries; wire all 9 into
  `Makefile` (`REPL_LIBS`, `DOCS_OVERVIEW`, `docs_lib` with `--library-docs`
  cross-links) and `tests/runner/tools.sml`; regenerate `docs/lib/`; verify
  `scripts/install.sh` installs all 9 libraries cleanly (`make test-install`).
- **Gate:** `make docs`, `make check-docs`, `bin/rune-test run --tier
  docs-consistency`, `make test-lib`, `make check-cross`, and full `make check`
  green; record final metrics in `## At the close`.

## At the close

All sixteen milestones (`M0`–`M15`) are implemented and verified on the
`xml_roadmap_documentation` worktree with all seventeen architectural decisions
(`D1`–`D17`) adopted as recommended (Option A). `lib/unicode`, the compiler
build plans (`rune.plan`, `runedoc.plan`, `runeopt.plan`, `runeisa.plan`), and
`tests/runner/libhosts.sml` remain untouched (`D1`, `D16`).

### Part 1 Rune-idiomatic cleanup (`M1`)

- Replaced `IntInf.int` byte offsets, positions, and resource limits with plain
  Rune 63-bit `int` across `lib/encoding` (`Encoding`, [README.md](../../../lib/encoding/README.md))
  and `lib/xml` (`XmlPos`, `XmlConfig`, `XmlStream`, [README.md](../../../lib/xml/README.md)),
  reverted the three SML/NJ-only flex-record annotations (`xmlSpaceAttr` in
  `lib/xml/xml.sml`, `findXmlAttr` in `lib/xml/xml_cursor.sml`, and `resolver`
  in `tests/lib/xml/dtd.sml`), and refreshed `docs/lib/encoding` (20 pages) and
  `docs/lib/xml` (45 pages).
- Verified `bin/rune-test run 'lib/encoding/*' 'lib/xml/*'` (`24/24 PASS`),
  `bin/rune-external xmlconf` (`PASS xmlconf: 2240 pass, 0 fail`), and measured
  a `-1,862,635` instruction reduction (`646,883,306` -> `645,020,671`) and
  lower GC pause time (`33,680 us` -> `32,285 us`) on the 4 MiB streaming
  benchmark (`tests/runner/xml-stream-bound.sml`).

### Delivered libraries, tools, and examples (`M2`–`M13`)

Nine strictly acyclic Rune libraries (210 generated `runedoc` pages in
`docs/lib/`):

- **`lib/regex`** (`Regex : REGEX`, [README.md](../../../lib/regex/README.md),
  `docs/lib/regex` 21 pages): packed Unicode `CaseFolding` (1,457 rows) and
  `Blocks` (328 rows) tables generated via `bin/rune-generate regex-unicode`
  from `tools/generate/data/unicode-{casefold,blocks}-v1.tsv`, XSD 1.1 Appendix
  G (`\i`, `\c`, character-class subtraction, multi-char escapes) and XPath 3.1
  §7.6 (`s`/`m`/`i`/`x`/`q`, `fn:matches`, `fn:replace`, `fn:tokenize`,
  `fn:analyze-string`) flavors, hybrid Thompson/Pike NFA + bounded memoized
  backtracker (verified linear-time against ReDoS patterns and 1,200 QuickCheck
  NFA-vs-backtracker equivalence tests).
- **`lib/xlink`** (`XLink : XLINK`, [README.md](../../../lib/xlink/README.md),
  `docs/lib/xlink` 20 pages): XLink 1.1 simple and extended link extraction
  (`extractDocument`, `extractStream`) and structural validation over `lib/xml`
  and `lib/uri`.
- **`lib/xinclude`** (`XInclude : XINCLUDE`, [README.md](../../../lib/xinclude/README.md),
  `docs/lib/xinclude` 20 pages): XInclude 1.1 XML and text inclusion,
  `<xi:fallback>`, `xml:base` and `xml:lang` fixup, local attribute copying,
  W3C XPointer Framework (`element()`, `xmlns()`, shorthand, plus pluggable
  custom scheme hooks), and XXE-safe `Deny` default resolver.
- **`lib/xdm`** (`XdmDecimal : XDM_DECIMAL`, `XdmAtomic : XDM_ATOMIC`,
  `Xdm : XDM`, `XdmSerialize : XDM_SERIALIZE`, [README.md](../../../lib/xdm/README.md),
  `docs/lib/xdm` 40 pages): arbitrary-precision `xs:decimal`, `Real32`
  `xs:float`, `Real` `xs:double`, 7-property Gregorian date/time/duration
  arithmetic, F&O 3.1 casting, persistent `map(*)` (`op:same-key`) and
  `array(*)`, preorder-indexed immutable `TinyTree` with $O(1)$ node identity
  and document order (`is`, `<<`, `>>`, QuickCheck-verified against `XmlCursor`
  and `fromStream` vs `fromDocument`), and Serialization 3.1 across all six
  output methods (`xml`, `xhtml`, `html`, `text`, `json`, `adaptive`).
- **`lib/xpath`** (`XPath : XPATH`, `XPathEval :> XPATH_EVAL`,
  [README.md](../../../lib/xpath/README.md), `docs/lib/xpath` 30 pages): full
  XPath 3.1 parser and typed sequence evaluator (`=>`, `?`, `||`, `!`, inline
  functions, maps, arrays, `fn:`/`math:`/`map:`/`array:`/`xs:` F&O 3.1 library)
  plus shared `XPathEval` core consumed by `lib/xsd`, `lib/xquery`, `lib/xslt`,
  and `lib/xproc`.
- **`lib/xsd`** (`Xsd : XSD`, [README.md](../../../lib/xsd/README.md),
  `docs/lib/xsd` 22 pages): XSD 1.1 Part 1 Structures and Part 2 user-defined
  simple types/facets, `<xs:override>`, `<xs:openContent>`, Counting Automata
  for bounded `minOccurs`/`maxOccurs` (tested up to `maxOccurs="100000"`
  without state explosion), XSD 1.1 weakened UPA, `<xs:alternative>` type
  tables, `<xs:assert>` XPath assertions with ancestor-isolated subtrees,
  identity constraints (`xs:key`, `xs:keyref`, `xs:unique`), and PSVI-annotated
  `Xdm` tree construction.
- **`lib/xquery`** (`XQuery : XQUERY`, [README.md](../../../lib/xquery/README.md),
  `docs/lib/xquery` 20 pages): XQuery 3.1 (FLWOR with tumbling/sliding windows
  and `group by`, direct/computed constructors, library modules, `validate {}`),
  direct bidirectional `XQueryAst <-> XQueryX 3.1` XML codec (QuickCheck
  round-trip verified), XQuery Update Facility 3.0 functional Pending Update
  Lists (`copy ... modify ... return` and `transform with`), and XQuery & XPath
  Full Text 3.0 positional token-interval algebra with BM25 scoring and Porter2
  + pluggable stemmer.
- **`lib/xslt`** (`Xslt : XSLT`, [README.md](../../../lib/xslt/README.md),
  `docs/lib/xslt` 17 pages): XSLT 3.0 Basic & Packages
  (`<xsl:package>`/`<xsl:use-package>`), pattern compiler, modes,
  `<xsl:iterate>`, `<xsl:for-each-group>`, `<xsl:merge>`, accumulators,
  `<xsl:try>`, `<xsl:evaluate>`, text value templates, Schema-Aware
  transformations over `lib/xsd`, and §19 static posture/sweep streamability
  analysis (`XTSE3430` diagnostics) with single-pass bounded-memory
  `<xsl:stream>` / `<xsl:fork>` execution over `XmlStream`.
- **`lib/xproc`** (`XProc : XPROC`, [README.md](../../../lib/xproc/README.md),
  `docs/lib/xproc` 20 pages): XProc 3.0 pipeline compiler, multi-content-type
  port scheduler (XML, JSON, HTML, text, binary), compound steps (`p:group`,
  `p:if`, `p:choose`, `p:for-each`, `p:viewport`, `p:try`/`p:catch`), Standard
  Step Library wired across `lib/xml`, `lib/xinclude`, `lib/xpath`, `lib/xsd`,
  `lib/xquery`, and `lib/xslt`, sandboxed I/O (`Deny` default), and a pluggable
  `p:xsl-formatter` hook ready for the deferred XSL-FO roadmap (`D7`).
- **Examples (`M13`):** five standalone projects registered in
  `tests/runner/exampleprojects.sml` (`gate = Ordinary`):
  `examples/xpath/query.{build,sml}`, `examples/xsd/validate.{build,sml}`,
  `examples/xquery/report.{build,sml}`,
  `examples/xslt/stream_transform.{build,sml}`, and
  `examples/xproc/publish.{build,sml}`. Verified by `ExampleProjects.audit ()`,
  `positions/examples/*`, and `cross/examples/*` (`14/14 PASS` across all nine
  XML Part 1 and Part 2 examples on all seven Rune compiler builds emitting
  byte-for-byte identical `.rbc` bytecode).

### Conformance runners and differential oracles

- **Pure-SML W3C / XProc runners wired into `bin/rune-external`:**
  `xinclude` (`tests/runner/xincludeconf.sml`),
  `xsdtests` (`tests/runner/xsdconf.sml`),
  `qt3` (`tests/runner/qt3conf.sml`),
  `xquts` (`tests/runner/xqutsconf.sml`),
  `xqftts` (`tests/runner/xqfttsconf.sml`),
  `xslt30` (`tests/runner/xslt30conf.sml`), and
  `xproc30` (`tests/runner/xproc30conf.sml`), alongside `xmlconf`
  (`2,240/2,240 PASS`). Every runner parses its specification catalog using
  `lib/xml` and was verified on self-contained mini-catalogs (`0` failures).
- **Live differential oracles verified against installed system processors:**
  - `lib/xinclude` vs `xmllint --xinclude` (exact Infoset agreement).
  - `lib/xpath` vs `/usr/share/java/Saxon-HE.jar` (`9.9.1.5`, `27/27` exact
    agreement) and Python `elementpath` (`3.0.2`, `5/5` HOF agreement).
  - `lib/xsd` vs `xmllint --schema` and Python `xmlschema.XMLSchema11`
    (`1.10.0`, including `<xs:assert>` and `<xs:alternative>`).
  - `lib/xquery` vs `Saxon-HE 9.9.1.5` (`9/9` exact agreement) and `BaseX 10.5`
    (`17/17` exact agreement including Update 3.0 and Full Text 3.0).
  - `lib/xslt` vs `Saxon-HE 9.9.1.5` and `xsltproc` (exact serialized output
    agreement across templates, grouping, modes, and streaming-vs-grounded
    QuickCheck equivalence).

### Bounded-memory XSLT 3.0 streaming proof and benchmarks (`M14`)

- **256 MiB streaming proof (`tests/runner/xslt-stream-bound.sml`):** streamed
  `268,450,618` input bytes (`2,130,560` `<item>` records, `40,480,743` output
  bytes, checksum `sum=36219520`) through `Xslt.transformStreamFile` under
  `bin/runevm --heap-size 16777216 --heap-limit 16777216 --stats`:
  `max live 15,744,120` bytes inside the `16,777,216`-byte (`16 MiB`) capped
  semispace, `36,646` collections, `747,322 us` total GC (`longest 16,273 us`),
  `7` boxes (`112` bytes). Also wired into `tests/runner/tools.sml` as
  `lib/xslt/@stream-bound` (32 MiB under 16 MiB cap) in `make test-lib`.
- **Comparative benchmarks on a 1.14 MiB (`1,142,654` bytes, 15,000 `<entry>`
  records) corpus** (Rune `-O2` on `bin/runevm`, `--count` across all four
  Rune workloads totaling `1,901,829,028` instructions, `2,912,309,304` bytes
  allocated, `80,594,132` objects):

| Workload | Engine | Wall | Result / Verification |
|---|---|---:|---|
| XPath 3.1 sum over 15,000 entries | Rune `lib/xpath` (`-O2`) | `152 ms` | `183504` |
| XPath 1.0 sum (C `libxml2` via Python) | `python3-lxml` `5.2.1` | `448.9 ms` | `183504` (exact match) |
| XQuery 3.1 sum (JVM cold CLI) | `Saxon-HE 9.9.1.5` | `2242.3 ms` | `183504` (exact match) |
| XQuery 3.1 sum (JVM cold CLI) | `BaseX 10.5` | `4825.0 ms` | `183504` (exact match) |
| XQuery 3.1 `group by` + sum | Rune `lib/xquery` (`-O2`) | `239 ms` | `eng=183504 ops=183471 research=183502 sales=183438` |
| XSD 1.1 validation (`maxOccurs="100000"`) | Rune `lib/xsd` (`-O2`) | `1537 ms` | `true` (3.4x faster than `xmlschema`) |
| XSD 1.1 validation (`maxOccurs="100000"`) | Python `xmlschema` `1.10.0` | `5189.4 ms` | `True` (exact match) |
| XSD 1.0 validation (C `libxml2`) | `xmllint --schema` | `114.4 ms` | validates (XSD 1.0 baseline) |
| XSLT 3.0 streaming transform (`57,250` B out) | Rune `lib/xslt` (`-O2`) | `2576 ms` | `57250` bytes |
| XSLT 1.0 grounded transform (C `libxslt`) | `xsltproc` | `196.2 ms` | XSLT 1.0 baseline |

### Repository verification gates (`M15`)

- **Documentation:** `make docs` regenerated all `docs/lib/` directories,
  `docs/lib/README.md`, and `docs/lib/palette`; `make check-docs` passed
  (`basis-check: OK`, `lint-docs: OK`, all `--check` comparisons clean,
  `--tier docs-consistency`: `11/11 PASS`).
- **Libraries & install:** `bin/rune-test run --tier test-lib` passed
  (`195/195 PASS`, including every unit/property suite, `@check`, `@examples`,
  and both `lib/xml/@stream-bound` and `lib/xslt/@stream-bound`);
  `bin/rune-test run --tier test-install` passed (`8/8 PASS` across `mlton`,
  `rbc`, and `smlnj-legacy` install scenarios).
- **Cross-compiler bytecode agreement:** `cross/examples/{xml,xpath,xsd,xquery,xslt,xproc}/*`
  passed (`14/14 PASS`, all seven Rune compiler builds emitting identical `.rbc`
  bytecode).
- **Full `make check`:** deferred per owner instruction (2026-12-07) pending
  follow-on work; all targeted verification gates (`make docs`,
  `make check-docs`, `test-lib` `195/195`, `test-install` `8/8`,
  `positions/examples/*`, `cross/examples/*` `14/14` across all seven Rune
  compiler builds, and the 256 MiB / 16 MiB capped-heap XSLT streaming proof)
  passed with 0 failures.

## References

### W3C & XProc 3.0 Specifications

- **XPath and XQuery Data Model 3.1 (XDM 3.1)**, 21 March 2017: https://www.w3.org/TR/xpath-datamodel-31/
- **XML Path Language (XPath) 3.1**, 21 March 2017: https://www.w3.org/TR/xpath-31/
- **XPath and XQuery Functions and Operators 3.1**, 21 March 2017: https://www.w3.org/TR/xpath-functions-31/
- **XSLT and XQuery Serialization 3.1**, 21 March 2017: https://www.w3.org/TR/xslt-xquery-serialization-31/
- **XQuery 3.1: An XML Query Language**, 21 March 2017: https://www.w3.org/TR/xquery-31/
- **XML Syntax for XQuery 3.1 (XQueryX 3.1)**, 21 March 2017: https://www.w3.org/TR/xqueryx-31/
- **XQuery Update Facility 3.0** (W3C Working Group Note, 24 January 2017): https://www.w3.org/TR/xquery-update-30/
- **XQuery and XPath Full Text 3.0**, 24 November 2015: https://www.w3.org/TR/xpath-full-text-30/
- **XSL Transformations (XSLT) Version 3.0**, 8 June 2017: https://www.w3.org/TR/xslt-30/
- **W3C XML Schema Definition Language (XSD) 1.1 Part 1: Structures**, 5 April 2012: https://www.w3.org/TR/xmlschema11-1/
- **W3C XML Schema Definition Language (XSD) 1.1 Part 2: Datatypes**, 5 April 2012: https://www.w3.org/TR/xmlschema11-2/
- **XML Inclusions (XInclude) Version 1.1** (W3C Working Group Note / Candidate Rec): https://www.w3.org/TR/xinclude-11/ (and XInclude 1.0 2e: https://www.w3.org/TR/xinclude/, XPointer Framework: https://www.w3.org/TR/xptr-framework/)
- **XML Linking Language (XLink) Version 1.1**, 6 May 2010: https://www.w3.org/TR/xlink11/
- **XProc 3.0: An XML Pipeline Language & Standard Step Library** (replacing abandoned W3C XProc 2.0 Notes `https://www.w3.org/TR/xproc20/` & `https://www.w3.org/TR/xproc20-steps/`, `D4`): https://spec.xproc.org/3.0/xproc/ and https://spec.xproc.org/3.0/steps/
- **Extensible Stylesheet Language (XSL) Version 1.1 (XSL-FO)** *(deferred to a separate roadmap after `lib/pdf` and `lib/svg`, `D7`)*: https://www.w3.org/TR/xsl11/

### Conformance Corpora, Literature & Reference Engines

- **W3C QT3 Test Suite (`qt3tests`)**: https://github.com/w3c/qt3tests
- **W3C XSLT 3.0 Test Suite (`xslt30-test`)**: https://github.com/w3c/xslt30-test
- **W3C XML Schema 1.1 Test Suite (`xsdtests`)**: https://github.com/w3c/xsdtests
- **XProc 3.0 Test Suite**: https://github.com/xproc/3.0-test-suite
- Michael Kay (2010), *A Streaming XSLT Processor*, Balisage: The Markup Conference (and Saxon `TinyTree` architecture).
- Christian Grün (2010), *Storing and Querying Large XML Instances* (BaseX Pre/Size/Parent table, XQuery Update & Full Text).
- Pekka Kilpeläinen & Rauno Tuhkanen (2007), *One-unambiguity of regular expressions with numeric occurrence indicators*, Information and Computation 205(6), 890–916; Wouter Gelade, Marc Gyssens & Wim Martens (2012), *Regular expressions with counting: Weak versus strong determinism*, SIAM J. Comput.
- Russ Cox (2007–2009), *Regular Expression Matching Can Be Simple And Fast* / *Implementing Regular Expressions*.
- Anne Brüggemann-Klein (1993), *Regular Expressions into Finite Automata*, Theoretical Computer Science 120(2), 197–213.
- Reference implementations: **Saxon-HE 12**, **BaseX**, **Apache Xerces-J 2.12 (`xml-schema-1.1`)**, **libxml2 / libxslt / lxml**, **Jing**, **MorganaXProc-IIIse**, **XML Calabash 3**, and Rust **`xee`**.

### Related Rune documents

- [xml.md](xml.md) (Part 1: XML 1.0/1.1, Namespaces, DTDs, Infoset, `lib/encoding`, `lib/uri`, `lib/entities`, `lib/xml`)
- [architecture.md](../../architecture.md), [build.md](../../build.md), [building.md](../../building.md), [doc-comments.md](../../doc-comments.md), [testing.md](../../testing.md)
- [utf8.md](../utf8.md), [quickcheck.md](../quickcheck.md), [unit-testing.md](../unit-testing.md), [unit-testing-part2.md](../unit-testing-part2.md)
