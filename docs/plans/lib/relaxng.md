# Roadmap: RELAX NG (ISO/IEC 19757-2), Compact Syntax, DTD Compatibility (`lib/relaxng`), `lib/xsd` Datatypes Export, and XProc 3.0 Integration

**Status:** Completed (`M0`-`M10`, 2026-12-14; owner confirmed `D1`-`D10` with `D5 = RuneOnly` and Schematron/NVDL/translation noted as future roadmaps). Verified with `1,052/1,052` official James Clark `spectest.xml` + `compacttest.xml`, `22/22` live `Jing 20220510` + `libxml2 2.9.14` (`xmllint --relaxng`), `10/10` giant real-world schemas (OASIS ODF 1.3 6,414-line `.rnc` compiled in 142 ms + exact 9/9 LibreOffice 24.2 `.fodt` parity with `Jing`; DocBook 5 15,580-line `.rng` compiled in 143 ms; 30-file modular `xhtml.rnc`; `relaxng.rnc` self-validation), 16 MiB fixed-heap 50 MiB streaming/bomb proof, `lib/xproc` `p:validate-with-relax-ng`, 3 `RuneOnly` examples, and `-O2 --count` benchmark (`34,625,481 instructions, 39,379,800 bytes, 1,059,083 objects`).

Rune's W3C XML stack ([xml.md](xml.md), [xml-part2.md](xml-part2.md)) already
provides strict XML 1.0/1.1 streaming & Infoset parsing (`lib/xml`), RFC 3986
URI resolution (`lib/uri`), XSD/XPath Unicode regular expressions (`lib/regex`),
XDM 3.1 & all 46 XML Schema 1.1 Part 2 built-in atomic types (`lib/xdm`), full
XSD 1.1 validation (`lib/xsd`), XPath 3.1 (`lib/xpath`), XQuery 3.1 (`lib/xquery`),
XSLT 3.0 (`lib/xslt`), and XProc 3.0 (`lib/xproc`). What is missing is the
**ISO/IEC 19757-2 RELAX NG** schema language -- the normative schema language
for OASIS OpenDocument Format (ODF 1.2/1.3/1.4, ~18,000-line schemas,
[odf.md](odf.md)), DocBook 5, TEI P5, Atom (RFC 4287), HTML5/Nu Validator, and
the third standard validation step of W3C XProc 3.0 (`p:validate-with-relax-ng`).

Building directly on Rune's existing XML stack -- with one clean, non-breaking
refactor in `lib/xsd` and direct step wiring in `lib/xproc`, while requiring
zero breaking changes to `lib/xml` -- this roadmap delivers **`lib/relaxng`
(`RuneOnly`, `Area: XML and Web`)** covering the entire RELAX NG specification
suite:

1. **Non-Breaking `lib/xsd` Refactor (`XsdDatatypes :> XSD_DATATYPES`, `M1`):**
   Expose `lib/xsd`'s already-implemented W3C XML Schema Part 2 datatype
   validation, constraining facet parameter checks (all 10 RELAX NG `<param>`
   facets, with ANDed `<param name="pattern">` semantics per OASIS Guidelines),
   exact value-space equality (`xsdValueEqual`), QName / NOTATION / ENTITY
   context validation, the 3 built-in XSD list types (`NMTOKENS`, `IDREFS`,
   `ENTITIES` -- completing all 49 named XSD Part 2 datatypes), and
   `ID`/`IDREF`/`IDREFS` classification as a public `XsdDatatypes` structure --
   giving `lib/relaxng` 100% spec-conformant XSD Part 2 datatypes with **zero
   duplicated date/decimal/float/facet code**.
2. **Full ISO/IEC 19757-2:2008 / OASIS RELAX NG 1.0 XML Syntax (`M2`-`M4`):**
   - Complete **28-element** XML syntax parser & serializer
     (`http://relaxng.org/ns/structure/1.0`: 19 pattern elements, 4 grammar-
     content elements, 3 name-class-only elements, and 2 auxiliary elements,
     with `choice` and `except` shared across contexts), arbitrary Boolean Name
     Classes (`name`, `anyName`, `nsName`, `choice`, recursive `except`),
     universal `ns` / `datatypeLibrary` / `xml:base` inheritance on every RELAX
     NG element, `<externalRef>`, `<include>` overrides, `<combine>`,
     `<parentRef>`, exact source spans via `XmlStream`, lossless foreign-
     annotation preservation, and Appendix A self-hosting (`relaxng.rng`
     validates itself!).
   - Complete **22-step normative simplification (section 4.1-4.22)** and **all
     four static restriction families (section 7.1 prohibited paths, section
     7.2 `contentType` 3-point lattice, section 7.3 attribute overlap /
     infinite name class / `xmlns` bans, and section 7.4 `<interleave>` element
     & `<text/>` overlap)**.
   - **James Clark's Hash-Consed Memoized Brzozowski Derivative Validator**:
     O(1) per-element amortized speed after warm-up (capable of compiling and
     validating real 18,000-line OASIS ODF 1.3 and DocBook 5 schemas!), bounded
     memo-cache eviction, comment/PI-transparent character coalescing with an
     O(1)-space zero-buffer `<text/>` fast path, true **$O(\text{depth})$
     constant-memory streaming validation** over `XmlStream.reader`,
     `Xml.document` and `Xdm.node` validation, and rich human-readable
     expected-set diagnostics with multi-error recovery.
3. **Full ISO/IEC 19757-2 Annex C Compact Syntax (`.rnc`, `M5`):**
   - Normative Stage-0 `\x{H+}` (and multi-`x` reduction) Unicode escape
     pre-pass with source-position mapping, complete `.rnc` lexer & parser (all
     declarations, quoted `\keyword` identifiers, single/double/triple-quoted
     strings, `~` concatenation, `##` doc comments, `[...]` prefix and `>>`
     following annotations), Wadler-Lindig `lib/pretty` formatter, and
     **lossless bidirectional `.rng <-> .rnc` transcoding**.
4. **Full OASIS RELAX NG DTD Compatibility 1.0 (`M6`):**
   - Level 1 `a:documentation` (`##` in `.rnc`), Level 2 `a:defaultValue` static
     compatibility checks + immutable `XmlCursor`-based default-attribute
     Infoset augmentation (`specified = false`), and Level 3
     `ID`/`IDREF`/`IDREFS` static schema checks + document-wide uniqueness and
     referential integrity checking (working in both tree and streaming modes).
5. **XProc 3.0 Integration (`M7`):**
   - Wire W3C XProc 3.0 **`p:validate-with-relax-ng`** into `lib/xproc`
     (accepting XML `.rng` or text Compact Syntax `.rnc` schemas,
     `dtd-attribute-values`, `dtd-id-idref-warnings`, `assert-valid`, emitting
     `result` + XVRL `<xvrl:report>` via existing `makeXvrlReport`), completing
     XProc 3.0's validation triad beside `p:validate-with-xml-schema` and
     `p:validate-with-dtd`.
6. **Authoritative Conformance & Multi-Engine Differential Testing (`M8`-`M10`):**
   - **James Clark's official RELAX NG Conformance Test Suite (`spectest.xml`
     and `cspectest.xml`, 380+ official spec tests)**, live differential
     verification against BOTH **`Jing 20220510`** (`/usr/bin/jing`, James
     Clark's reference engine for `.rng`, `.rnc -c`, and DTD Compatibility
     `-i`) AND **`libxml2 2.9.14` (`xmllint --relaxng`)**, live validation of
     real **OASIS ODF 1.3 (`OpenDocument-v1.3-schema.rng`, ~18,000 lines)** and
     Atom/DocBook schemas (directly enabling pure-SML ODF validation in
     [odf.md](odf.md)!), 16 MiB fixed-heap streaming & bomb proof
     (`relaxng/@stream-bound`), 3 `RuneOnly` examples (`examples/relaxng/*`),
     and `-O2 --count` performance baselines.

What this roadmap rests on:

- **The Rune codebase.** Direct inspection of
  `lib/xsd/{library.build,xsd_sig.sml,xsd.sml,xsd_simple.sml,xsd_model.sml,README.md}`,
  `lib/xdm/{library.build,xdm_atomic_sig.sml,xdm_atomic.sml,xdm_sig.sml}`,
  `lib/xml/{library.build,xml_sig.sml,xml_stream_sig.sml,xml_stream.sml,xml_cursor_sig.sml,xml_name_sig.sml,xml_dtd_sig.sml,xml_config_sig.sml}`,
  `lib/regex/regex_sig.sml`, `lib/uri/uri_sig.sml`, `lib/pretty/pretty_sig.sml`,
  `lib/collections/library.build`,
  `lib/xproc/{library.build,xproc_sig.sml,xproc_ast.sml,xproc_steps_extra.sml,README.md}`,
  `tests/runner/{tools.sml,exampleprojects.sml,external-main.sml,libhosts.sml,xsdconf.sml,xproc30conf.sml}`,
  `docs/lib/README.md`, and `docs/plans/lib/{xml,xml-part2,ooxml,odf}.md`.
- **The specifications.**
  - ISO/IEC 19757-2:2008 (Second Edition) / OASIS RELAX NG Specification 1.0
    (3 December 2001, incl. Appendix A Schema for RELAX NG)
  - ISO/IEC 19757-2 Annex C / OASIS RELAX NG Compact Syntax 1.0 (21 November 2002)
  - OASIS RELAX NG DTD Compatibility 1.0 (3 December 2001)
  - OASIS Guidelines for Using W3C XML Schema Datatypes with RELAX NG
    (7 September 2001)
  - W3C XML Schema Part 2: Datatypes (1.0 2nd Ed & 1.1) and W3C XProc 3.0
    `p:validate-with-relax-ng`
- **The live host environment (verified 2026-12-13 on WSL2 `ThinkStation`).**
  - **Jing 20220510** (`/usr/bin/jing`): live reference validator supporting
    XML `.rng`, Compact `.rnc` (`-c`), and DTD Compatibility (`-i`).
  - **libxml2 2.9.14** (`/usr/bin/xmllint --relaxng`): independent C reference
    validator.
  - OpenJDK 21.0.13.1, Python 3.12.3 (`lxml`), LibreOffice 24.2.7.2.
- **The literature and implementations.** James Clark, *"An Algorithm for RELAX
  NG Validation"* (2002), James Clark & Murata Makoto (OASIS RELAX NG spec &
  `jing`/`trang`), David Tolpin's `rnv` (C derivative engine), Daniel Veillard's
  `libxml2` `xmlrelaxng.c`, and Eric van der Vlist's *RELAX NG* (O'Reilly).

---

## Status & Milestone DAG

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`docs/plans/lib/relaxng.md`): full ISO/IEC 19757-2 + Compact Syntax + DTD Compatibility audit, `D1`-`D10`, `lib/xsd` + `lib/xproc` refactor plan, pure SML '97 signatures, Clark derivative equations, `spectest` & `jing`/`xmllint`/ODF-1.3 verification plan | `odf.md` (`c0fcedb11d`) | done 2026-12-14 |
| M1 | Non-breaking `lib/xsd` refactor (`XsdDatatypes :> XSD_DATATYPES`): expose W3C XSD Part 2 datatype validation (46 atomic + 3 built-in list types `NMTOKENS`/`IDREFS`/`ENTITIES`), OASIS `<param>` facet checking (ANDed `pattern`, `whiteSpace`/`enumeration` ban), exact value-space equality, QName/NOTATION/ENTITY context hooks, and `ID`/`IDREF`/`IDREFS` classification over existing `XsdSimple` & `XdmAtomic`; add `tests/lib/xsd/datatypes.sml` | M0 | done 2026-12-14 |
| M2 | `lib/relaxng` core AST, Name Classes, Datatype Registry, Config & XML Syntax (`RngAst`, `RngNameClass`, `RngDatatype`, `RngConfig`, `RngXml`): uniform `meta` (`ns`, `datatypeLibrary`, `baseUri`, `ann`, `span`) on every node, exact witness-based Boolean name-class algebra (`contains`, `overlap`, `isInfinite`), built-in + `XsdDatatypes` + custom library registry, 28-element `.rng` stream/tree parser (exact spans + `xml:base`) & serializer | M1 | done 2026-12-14 |
| M3 | Full 22-step normative simplification (section 4.1-4.22) & section 7.1-7.4 static restrictions (`RngSimplify`): `externalRef`/`include` cycle detection & override rules, section 4.8 `<attribute name="...">` `ns=""` rule, section 4.4 untyped `<value>` `datatypeLibrary=""` rule, `combine` merging, `grammar` flattening & `parentRef`, `notAllowed`/`empty` fixed-point folding, non-element recursion ban, section 7.1 prohibited paths, section 7.2 `contentType` lattice, section 7.3 attribute overlap / infinite name class / `xmlns` bans, section 7.4 `<interleave>` element & `<text/>` overlap | M2 | done 2026-12-14 |
| M4 | Hash-consed memoized Brzozowski derivative engine & unified validator (`RngDeriv`, `RelaxNg`): hash-consed `int`-ID pattern DAG, indirect `elem_id` table, bounded memo caches (`maxMemoEntries`), Clark derivatives (`startTagOpen`, `att`, `startTagClose`, `text`, `list`, `endTag`), comment/PI-transparent character coalescing + zero-buffer `<text/>` fast path, rich expected-set error diagnosis & recovery, `validateDocument`, O(depth) `validateStream`, `validateBytes`, `validateFile`, `validateXdmNode`, and Appendix A self-validation (`relaxng.rng` validates itself!) | M3 | done 2026-12-14 |
| M5 | Full ISO/IEC 19757-2 Annex C Compact Syntax (`.rnc`) lexer, parser, `lib/pretty` formatter & bidirectional `.rng <-> .rnc` converter (`RngCompact`): Stage-0 `\x{H+}` multi-`x` escape decoder with position map, all declarations/operators/quoted identifiers/triple-quoted strings/`~`/annotations (`##`, `[...]`, `>>`), lossless round-trip | M2, M3 | done 2026-12-14 |
| M6 | OASIS RELAX NG DTD Compatibility 1.0 (`RngDtdCompat`): `a:documentation`, `a:defaultValue` static compatibility checks + `XmlCursor`-based Infoset default-attribute augmentation (`specified = false`), `ID`/`IDREF`/`IDREFS` static checks + document-wide uniqueness & referential integrity (both tree and single-pass stream modes) | M4, M5 | done 2026-12-14 |
| M7 | XProc 3.0 `p:validate-with-relax-ng` step wired into `lib/xproc` (XML `.rng` & text `.rnc` schemas, `dtd-attribute-values`, `dtd-id-idref-warnings`, `assert-valid`, `result` + XVRL `report`), updating `lib/xproc/{library.build,xproc_ast.sml,xproc_steps_extra.sml,README.md}`, `tests/runner/tools.sml`, and `tests/lib/xproc/` | M6 | done 2026-12-14 |
| M8 | Unit suites (`tests/lib/relaxng/*`), QuickCheck properties (`lib/test/property`), & 16 MiB fixed-heap streaming & bomb proof (`tests/runner/relaxng-stream-bound.sml`, `relaxng/@stream-bound`: 50 MB streaming XML validation + circular include/externalRef + interleave/memo cap + giant `<list>` & giant `<data>` text bombs) | M6, M7 | done 2026-12-14 |
| M9 | Pure-SML conformance & multi-engine differential runner (`bin/rune-external rngconf`): offline golden (`--no-oracle`), **James Clark's official `spectest.xml` & `cspectest.xml` (380+ tests)**, live `/usr/bin/jing 20220510` (`.rng`, `.rnc -c`, DTD Compat `-i`) & `/usr/bin/xmllint --relaxng`, plus live validation of **real 18,000-line OASIS ODF 1.3 `OpenDocument-v1.3-schema.rng`** & DocBook/Atom schemas | M6, M8 | done 2026-12-14 |
| M10 | Three standalone `RuneOnly` examples (`examples/relaxng/{validate_stream,rnc_to_rng_converter,odf_schema_check}`), deterministic `-O2 --count` benchmarks (`tests/lib/relaxng/bench.sml`), full `runedoc` pages (`docs/lib/{xsd,relaxng,xproc}` + `docs/lib/README.md`), `make check-docs`, `make test-lib`, and wiring in `Makefile`/`AGENTS.md`/`tests/runner/*` (plus updating `docs/plans/lib/odf.md` `D6` for pure-SML ODF `.rng` validation!) | M8, M9 | done 2026-12-14 |

Parallelism in the DAG:

```mermaid
flowchart TD
  M0["M0: Roadmap & verified signatures"]
  M1["M1: lib/xsd XsdDatatypes export"]
  M2["M2: RngAst + RngNameClass + RngDatatype + RngConfig + RngXml"]
  M3["M3: RngSimplify (22 steps + sec 7.1-7.4 restrictions)"]
  M4["M4: RngDeriv (hash-consed memoized Clark derivatives) + RelaxNg"]
  M5["M5: RngCompact (.rnc lexer/parser/pretty + .rng<->.rnc)"]
  M6["M6: RngDtdCompat (a:defaultValue + ID/IDREF/IDREFS)"]
  M7["M7: lib/xproc p:validate-with-relax-ng"]
  M8["M8: Unit/property tests + 16 MiB stream/bomb proof"]
  M9["M9: rngconf (spectest.xml, Jing, xmllint, ODF 1.3 18k-line RNG)"]
  M10["M10: 3 RuneOnly examples, --count benches, runedoc & sign-off"]

  M0 --> M1
  M1 --> M2
  M2 --> M3
  M3 --> M4
  M3 --> M5
  M4 --> M6
  M5 --> M6
  M6 --> M7
  M6 --> M8
  M7 --> M8
  M6 --> M9
  M8 --> M9
  M8 --> M10
  M9 --> M10
```

Once `M3` lands, `M4` (the Brzozowski derivative validator) and `M5` (Compact
Syntax `.rnc` parser/pretty-printer/converter) have zero mutual dependencies
and proceed in parallel.

---

## The Request, and Critical Objections & Refinements

The owner's request:

> - create `rune/docs/plans/lib/relaxng.md` - a roadmap to add a relaxng library to rune
> - covering the full spec
> - fits in with the existing rune libraries under rune/lib such as lib/xml (and refactor them if needed)

| The request asks | Answered in |
|---|---|
| Roadmap at `docs/plans/lib/relaxng.md` | Written in Plan mode to `/home/ruud/.opencode/plan/relaxng.md` for promotion to `docs/plans/lib/relaxng.md` |
| Covering the full spec | ISO/IEC 19757-2:2008 XML syntax (all 28 elements + Appendix A self-validation), all 22 simplification steps (section 4.1-4.22), all section 7.1-7.4 static restrictions, Annex C Compact Syntax (`.rnc`) + bidirectional `.rng <-> .rnc`, DTD Compatibility 1.0 (`a:documentation`, `a:defaultValue`, `ID`/`IDREF`/`IDREFS`), built-in + W3C XSD Part 2 (49 types) + pluggable datatypes |
| Fit with existing `lib/*` & refactor if needed | `M1` (`lib/xsd` `XsdDatatypes` export eliminating XSD datatype duplication), `M7` (`lib/xproc` `p:validate-with-relax-ng`), zero breaking changes needed in `lib/xml` (reusing `Xml`, `XmlStream`, `XmlCursor`, `XmlDtd.notations`/`unparsedEntities`, `XmlName`, `XmlPos`, `XmlConfig`), `lib/xdm`, `lib/regex`, `lib/uri`, `lib/encoding`, `lib/pretty`, `lib/collections`; `lib/relaxng` is `RuneOnly` (unlocking pure-SML RELAX NG validation for `lib/odf`) |

### Critical Objections and Refinements

Eight deep technical realities of ISO/IEC 19757-2 and Rune's XML stack shape
this design:

1. **Objection: Duplicating W3C XSD Part 2 datatypes inside `lib/relaxng` would duplicate 1,200+ lines already audited inside `lib/xsd` + `lib/xdm` (`D1`).**
   `lib/xdm` (`XdmAtomic`, `XdmDecimal`) and `lib/xsd` (`XsdSimple`) ALREADY
   implement all 46 XSD built-in atomic types, 7-property proleptic Gregorian
   date/time arithmetic, all 12 constraining facets (incl. `pattern` via
   `Regex.Xsd1_1`), and exact XSD value-space equality (`xsdValueEqual`). They
   are simply internal to `Xsd` and require a compiled `<xs:schema>` today.
   Furthermore, OASIS *"Guidelines for Using W3C XML Schema Datatypes with
   RELAX NG"* has three specific nuances:
   - Multiple `<param name="pattern">` facets on a single `<data>` are
     **ANDed** (must match ALL patterns, unlike `<xs:pattern>` inside one
     `<xs:restriction>` which ORs them);
   - `whiteSpace` and `enumeration` are **forbidden** as `<param>` names;
   - The 3 built-in XSD list types (`NMTOKENS`, `IDREFS`, `ENTITIES`) must be
     supported alongside the 46 atomic types (while abstract `anySimpleType` /
     `anyAtomicType` are excluded), with `ENTITY`/`ENTITIES` checked against
     DTD unparsed entities (`XmlDtd.unparsedEntities`) and `NOTATION` against
     DTD notations (`XmlDtd.notations`), both already extracted by `lib/xml`!
   *Resolution:* Export `XsdDatatypes :> XSD_DATATYPES` from `lib/xsd` (`M1`)
   -- strictly additive, zero breaking changes -- and plug it straight into
   `lib/relaxng`'s open `RngDatatype.library` registry.

2. **Objection: Naive recursive-descent / backtracking RELAX NG matching blows up exponentially on `<interleave>`, `<choice>`, and 18,000-line schemas like OASIS ODF 1.3 (`D3`).**
   Real-world schemas such as `OpenDocument-v1.3-schema.rng` (~18,000 lines,
   hundreds of `<define combine="choice">` definitions, deeply nested
   `<interleave>` across 40+ optional properties) and DocBook 5 completely
   destroy backtracking validators and un-memoized tree automata.
   *Resolution:* Implement **James Clark's Hash-Consed Memoized Brzozowski
   Derivative Algorithm** (`M4`):
   - Intern every simplified pattern node to a unique `int` ID with algebraic
     smart constructors (`NotAllowed` / `Empty` / deduplicated `Choice` /
     `After` simplification);
   - Represent `<element>` definitions via an indirect `elem_id` table so
     recursive schemas are finite acyclic `int` graphs;
   - Memoize ONLY structural `(patId, qnameId) -> patId` transitions (never
     raw `<data>`/`<value>` leaf strings!) with a configurable cache-eviction
     cap (`maxMemoEntries`, default `65536`) so memory stays strictly bounded
     even under adversarial inputs, while real schemas run at O(1)-per-element
     DFA speed!

3. **Objection: RELAX NG's section 4.1-4.22 simplification and section 7.1-7.4 static restrictions contain notorious edge cases that account for half of James Clark's `spectest.xml` (`D2`).**
   Subtle rules that naive implementations get wrong:
   - **Any** RELAX NG element (even `<group>`, `<choice>`, `<div>`, `<define>`)
     may carry `ns="..."`, `datatypeLibrary="..."`, and `xml:base="..."`;
   - The shorthand attribute `<attribute name="foo">` (unprefixed, without an
     explicit `ns` on `<attribute>`) defaults to **`ns=""`** (does NOT inherit
     enclosing `ns`!), whereas `<attribute><name>foo</name></attribute>` and
     `<element name="foo">` DO inherit enclosing `ns`! (section 4.8);
   - `<attribute name="foo"/>` with no child pattern expands to
     `<attribute name="foo"><text/></attribute>`, NOT `<empty/>`! (section 4.12);
   - `<value>foo</value>` (without explicit `type`) defaults to `type="token"`
     with **`datatypeLibrary=""`**, ignoring any enclosing `datatypeLibrary`!
     (section 4.4);
   - Exact Boolean name-class overlap (`overlap (nc1, nc2)`) with arbitrary
     nested `<except>` requires testing finite witness representatives (all
     explicitly mentioned `(ns, local)` pairs, plus one fresh local name per
     mentioned `ns`, plus one fresh `(freshNs, freshLocal)` pair) -- ~40 lines
     of mathematically complete, exact SML!
   - Non-element recursion (any `<ref>` cycle not passing through `<element>`)
     must be rejected (section 4.19);
   - Attribute `<name ns="">xmlns</name>`, `<name ns="http://www.w3.org/2000/xmlns/">...</name>`,
     and `<nsName ns="http://www.w3.org/2000/xmlns/"/>` are forbidden (section
     7.3), whereas `<anyName/>` is permitted.
   *Resolution:* Attach a uniform `meta` record (`ns`, `datatypeLibrary`,
   `baseUri`, `ann`, `span`) to every `RngAst` node, execute the exact 22-step
   simplification pipeline in `RngSimplify` (`M3`), implement exact witness-
   based `overlap`/`isInfinite`, and gate `M3` directly on every invalid-schema
   case in `spectest.xml`.

4. **Objection: Comments, Processing Instructions, empty elements, and huge text nodes break naive streaming validators (`D3`, `D8`).**
   Per ISO/IEC 19757-2 section 6.2, comments and PIs are invisible to RELAX NG:
   `<a>12<!-- note -->34</a>` has ONE text string `"1234"`, which MUST match
   `<data type="integer"/>` and `<value>1234</value>`! Meanwhile `<a/>` has
   empty text `""` (matching `<data type="string"/>` and `<list><empty/></list>`),
   and `<a>   </a>` preserves `"   "` for `<data type="string"/>` while acting
   as ignorable whitespace for `<empty/>` or element-only content. Conversely,
   buffering a 50 MB text node inside `<text/>` would blow a 16 MiB heap!
   *Resolution:* In `validateStream` (`M4`), ignore `Comment`/`PI` events,
   check whether the current derivative pattern contains any active `<data>`,
   `<value>`, or `<list>` leaf (`needsTextBuffer pat`):
   - When `false` (element-only or `<text/>` mixed content), validate text
     chunks in **O(1) space** (tracking only whether any non-whitespace byte
     appeared -- never allocating a text buffer!);
   - When `true`, coalesce consecutive `Characters` chunks across comments/PIs
     up to `maxTextBytes` (default 16 MiB, configurable) and feed the single
     coalesced string to `textDeriv`!

5. **Objection: Compact Syntax `.rnc` `\x{H+}` escapes happen BEFORE lexing (NOT inside string literals only!) (`D4`).**
   Per ISO/IEC 19757-2 Annex C section 1, `\x{65}lement` is the keyword
   `element`, `\x{22}` is a quote character, and `\xx{65}` becomes `\x{65}`
   (reducing a run of `n >= 2` `x`s before `{H+}` to `n - 1` `x`s!). Treating
   `\x{...}` as a string-only escape fails dozens of official `cspectest.xml`
   conformance tests.
   *Resolution:* Implement the exact Annex C section 1 `\x{H+}` decoder as
   Stage 0 of `RngCompact` (preserving line/column position maps for pinpoint
   diagnostics!) before lexing tokens.

6. **Objection: `lib/xml` needs NO breaking refactors, and `lib/relaxng` follows Rune's `RuneOnly` library policy (`D5`).**
   Inspection of `lib/xml` confirms it already provides everything needed:
   - `XmlStream.reader` delivers `StartElement`, `EndElement` (including for
     `empty = true`), `Characters`, `Doctype` (with `XmlDtd.unparsedEntities`
     and `XmlDtd.notations`), namespaces, and exact `XmlPos.span`;
   - `XmlCursor` delivers `inScopeNamespaces`, `baseUri`, `setAttr`, and
     `toDocument` for lossless `a:defaultValue` Infoset augmentation!
   - By having `RngXml` parse `.rng` schemas via `XmlStream` (for `parseString`
     / `parseFile`) as well as supporting `parseDocument`, we get exact
     line/column spans on every AST node with zero bloat in `Xml.document`.
   - Per owner decision `D5`, `lib/relaxng` and `examples/relaxng/*` use the
     `RuneOnly` policy (Rune builds and tests them via `make test-lib` and
     `test-lib/examples`, while `make test-lib-hosts` leaves them out; `lib/xsd`
     and `lib/xproc` keep clean, deterministic SML '97 compatibility).

7. **Objection: Unchecked `<externalRef>` / `<include>` URI loading is an SSRF / local-file-disclosure vulnerability (`D8`).**
   Resolving arbitrary `href="..."` paths off disk or network by default is
   unsafe on untrusted schemas.
   *Resolution:* `RngConfig.default` denies external schema resolution
   (`ResolverDeny`), requiring an explicit caller-supplied resolver
   (`withSchemaResolver` / `withDirectoryResolver`), rejecting fragment
   identifiers on `href` per section 4.5, detecting circular `include` /
   `externalRef` cycles, and enforcing hard bounds (`maxIncludeDepth`,
   `maxPatternNodes`, `maxMemoEntries`, `maxListTokens`, `maxTextBytes`,
   `maxIdEntries`, `maxErrors`).

8. **Objection: Explicit scope boundary & future roadmaps keep `lib/relaxng` sharp (`D10`).**
   - **Schematron (ISO/IEC 19757-3)** embedded inside RELAX NG annotations,
     **NVDL (ISO/IEC 19757-4)** namespace-based dispatch, and **`.rng -> .xsd`
     / `.dtd` schema translation** (as in `trang`) are planned as **separate
     future roadmaps**. Foreign annotations (`<sch:rule>`, etc.) are preserved
     intact in `RngAst` so those future roadmaps can build cleanly on top of
     `lib/relaxng`, while this roadmap delivers lossless bidirectional
     **`.rng <-> .rnc`** transcoding!

---

## Architecture & Key Design Decisions (`D1`-`D10`)

| ID | Decision | Recommended Choice | Alternatives Considered |
|---|---|---|---|
| **D1** | W3C XSD Part 2 datatype library | Export **`XsdDatatypes :> XSD_DATATYPES`** from `lib/xsd` (`M1`), reusing `XsdSimple` + `XdmAtomic` + `Regex.Xsd1_1` (46 atomic + 3 list types, OASIS `<param>` rules) with zero duplication; plug into `lib/relaxng`'s open `RngDatatype.library` registry | Re-implement 49 XSD types and facets inside `lib/relaxng` |
| **D2** | Schema compilation pipeline | Uniform `meta` (`ns`, `datatypeLibrary`, `baseUri`, `ann`, `span`) on every `RngAst` node -> exact **22-step normative simplification (section 4.1-4.22)** -> exact witness-based `NameClass.overlap`/`isInfinite` -> full **section 7.1-7.4 static restrictions** before derivative compilation | Partial ad-hoc simplification (fails `spectest.xml`) |
| **D3** | Validation algorithm | **James Clark's Hash-Consed Memoized Brzozowski Derivatives** with indirect `elem_id` table, algebraic smart constructors, bounded structural memo-cache eviction, comment/PI coalescing + zero-buffer `<text/>` O(depth) streaming over `XmlStream`, and expected-set error recovery | Backtracking matcher (exponential blowup on ODF 1.3 `<interleave>`) |
| **D4** | Compact Syntax (`.rnc`) | Full ISO/IEC 19757-2 Annex C support (Stage-0 `\x{H+}` multi-`x` decoding, all declarations/operators/annotations) + `lib/pretty` formatter + lossless bidirectional **`.rng <-> .rnc`** converter | XML `.rng` only |
| **D5** | Portability tier & `lib/xml` impact | **`RuneOnly` (owner decision 2026-12-14)**: Rune builds and tests `lib/relaxng` and its 3 `gate = RuneOnly` examples under `examples/relaxng/` (`make test-lib` / `test-lib/examples`), while `make test-lib-hosts` leaves `lib/relaxng` out; zero breaking changes to `lib/xml` | Tier B 6-host `Ordinary` |
| **D6** | DTD Compatibility 1.0 | Full OASIS RELAX NG DTD Compatibility (`a:documentation`, `a:defaultValue` static checks + `XmlCursor` Infoset augmentation, `ID`/`IDREF`/`IDREFS` static & runtime checks in tree and stream modes), opt-in via `RngConfig` (matching `jing -i`) | Omitting DTD Compatibility (fails `spectest` & XProc `dtd-attribute-values` / `dtd-id-idref-warnings`) |
| **D7** | XProc 3.0 integration | Wire **`p:validate-with-relax-ng`** into `lib/xproc` (`M7`) over `lib/relaxng` (keeping dependency graph acyclic: `xml -> xdm -> xsd -> relaxng -> xproc`) | Leave `p:validate-with-relax-ng` unimplemented in `lib/xproc` |
| **D8** | Security & resource bounds | Default `ResolverDeny` (no implicit disk/network I/O on `include`/`externalRef`), circular-include/externalRef detection, `maxIncludeDepth`, `maxPatternNodes`, `maxMemoEntries`, `maxListTokens`, `maxTextBytes`, `maxIdEntries`, `maxErrors`, proven inside 16 MiB fixed VM heap (`relaxng/@stream-bound`) | Implicit file I/O or unbounded memo/text buffers |
| **D9** | Conformance & live oracles | `bin/rune-external rngconf`: (1) offline golden (`--no-oracle`), (2) **James Clark's official `spectest.xml` & `cspectest.xml` (380+ tests)**, (3) live **`/usr/bin/jing 20220510`** (`.rng`, `.rnc -c`, DTD Compat `-i`) + **`/usr/bin/xmllint --relaxng`** differential parity, (4) real **18,000-line OASIS ODF 1.3 `OpenDocument-v1.3-schema.rng`** + Atom/DocBook schemas | Hand-written unit tests only |
| **D10** | Future roadmaps (out of scope here) | **Schematron (ISO/IEC 19757-3)**, **NVDL (ISO/IEC 19757-4)**, and **`.rng -> .xsd`/`.dtd` schema translation** are planned as **future roadmaps** (foreign annotations are preserved intact in `RngAst` ready for them) | Bundling all of ISO DSDL and schema translation into one library |

---

## Normative Specification Coverage Details

### 1. The 22-Step Normative Simplification Pipeline (`RngSimplify`, `M3`)

`RngSimplify` transforms any unsimplified `RngAst.schema_doc` into ISO/IEC
19757-2 Simple Syntax normal form strictly following OASIS RELAX NG sections
4.1-4.22 (verifying schema-for-schemas structural constraints along the way):

1. **4.1 Annotations:** Strip foreign attributes and foreign elements (after
   validating foreign attributes do not have namespace `""` or `rngNamespace`,
   and foreign elements do not have `rngNamespace`; preserving them on `RngAst`
   for `.rng <-> .rnc` and DTD Compatibility extraction).
2. **4.2 Whitespace:** Strip whitespace-only text nodes everywhere except
   `<value>` and `<param>`; reject non-whitespace text anywhere except `<name>`,
   `<value>`, and `<param>`.
3. **4.3 `datatypeLibrary` attribute:** Inherit `datatypeLibrary` down every
   element (default `""`), verifying each non-empty value is a valid absolute
   URI without `#fragment` via `lib/uri`, and stripping it everywhere except
   `<data>` and `<value>`.
4. **4.4 `type` attribute of `<value>`:** If `<value>` lacks `type`, set
   `type = "token"` AND `datatypeLibrary = ""` (overriding any inherited
   `datatypeLibrary`!).
5. **4.5 `href` attribute:** Resolve `href` on `<externalRef>` and `<include>`
   against effective `xml:base` / `baseUri` via `Uri.resolve`; reject any
   `href` containing a `#fragment`.
6. **4.6 `<externalRef>`:** Load via `schemaResolver` (rejecting under
   `ResolverDeny` or circular loops!), recursively simplify target, inherit
   `ns` onto root if absent, and splice in place.
7. **4.7 `<include>`:** Load target, verify it simplifies to `<grammar>`,
   recursively simplify, verify every overriding `<start>` / `<define name="N">`
   matches at least one corresponding component in the included grammar, drop
   overridden components from the included grammar, inherit `ns`, and replace
   `<include>` with `<div>`.
8. **4.8 `name` attribute of `<element>` / `<attribute>`:** Convert `name="Q"`
   to child `<name>Q</name>`. **Critical rule:** for `<attribute name="Q">`
   when `Q` is unprefixed and `<attribute>` lacks an explicit `ns` attribute,
   attach `ns=""` directly to the synthesized `<name>` so it does NOT inherit
   enclosing `ns`!
9. **4.9 & 4.10 `ns` attribute & QNames:** Resolve prefixed QNames in `<name>`
   against in-scope `xmlns` bindings (error if unbound), inherit nearest `ns`
   (default `""`) for unprefixed `<name>` and `<nsName>`, verify every local
   name is a valid `XmlName.isNCName`, and strip `ns` from all other elements.
10. **4.11 `<div>`:** Recursively unwrap all `<div>` wrappers.
11. **4.12 Number of child elements:** Wrap >1 body patterns in `<group>`
    (`<define>`, `<oneOrMore>`, `<zeroOrMore>`, `<optional>`, `<list>`,
    `<mixed>`, `<element>`); insert `<text/>` into 1-child `<attribute>`; wrap
    >1 `<except>` children in `<choice>`; unwrap 1-child and left-binarize
    >2-child `<group>`, `<interleave>`, `<choice>` (patterns & name classes).
12. **4.13 `<mixed>`:** `<mixed>p</mixed>` -> `<interleave><text/> p</interleave>`.
13. **4.14 `<optional>`:** `<optional>p</optional>` -> `<choice>p <empty/></choice>`.
14. **4.15 `<zeroOrMore>`:** `<zeroOrMore>p</zeroOrMore>` -> `<choice><oneOrMore>p</oneOrMore> <empty/></choice>`.
15. **4.16 Constraints:** Verify valid `NCName`s on `define`/`ref`/`parentRef`/
    `param`/`data/@type`/`value/@type`, valid datatype library URIs & type
    names, and valid `<param>` facets via `RngDatatype.checkParams`.
16. **4.17 `combine` attribute:** Within each grammar, verify at most one
    `<start>` (and at most one `<define name="N">`) lacks `combine`, verify all
    `combine` values for the same name agree (`choice` or `interleave`), and
    fold multiple definitions into one.
17. **4.18 `<grammar>`:** Alpha-rename all `<define>`s globally, resolve `<ref>`
    to enclosing grammar and `<parentRef>` to parent grammar (rejecting
    `<parentRef>` at outermost grammar or unresolved targets), hoist all
    `<define>`s into one top-level `<grammar>`.
18. **4.19 `<define>` and `<ref>`:** Hoist every `<element>` into its own
    `<define>`, inline all non-`<element>` `<define>`s while rejecting any
    **non-element recursion cycle**, and remove unreachable `<define>`s.
19. **4.20 `<notAllowed>`:** Propagate `<notAllowed/>` to fixed point
    (`<attribute>nc <notAllowed/></attribute> -> <notAllowed/>`,
    `<list><notAllowed/></list> -> <notAllowed/>`,
    `<group>/<interleave>/<oneOrMore>` absorbing `<notAllowed/>`, `<choice>`
    dropping `<notAllowed/>`, `<except><notAllowed/></except>` removing
    `<except>`; NOTE `<element>nc <notAllowed/></element>` is NOT collapsed!),
    then prune newly unreachable `<define>`s.
20. **4.21 `<empty>`:** Propagate `<empty/>` to fixed point (`<group>` /
    `<interleave>` dropping `<empty/>`, `<oneOrMore><empty/></oneOrMore> ->
    <empty/>`, `<choice><empty/> p</choice> -> <choice>p <empty/></choice>`).
21. **4.22 Normal form:** Verify top-level `<grammar>` has a `<start>` and
    every `<define>` body is a single `<element>`.

### 2. Static Restrictions (Section 7.1-7.4)

Checked immediately after section 4.22 normal form:

- **Section 7.1 Prohibited paths:**
  - Inside `attribute`: no `ref` (`element`), no `attribute`.
  - Inside `list`: no `list`, `ref`, `attribute`, `text`.
  - Inside `data/except`: no `attribute`, `ref`, `text`, `list`, `group`,
    `interleave`, `oneOrMore`, `empty`.
  - Inside `start` (not under `ref`): no `attribute`, `data`, `value`, `text`,
    `list`, `empty`, `group`, `interleave`, `oneOrMore` (only `ref`, `choice`,
    `notAllowed`).
  - Inside `anyName/except`: no `anyName`.
  - Inside `nsName/except`: no `anyName`, no `nsName`.
- **Section 7.2 String sequences (`contentType`):**
  Three-point lattice `Empty < Complex < Simple` (computed per pattern without
  crossing `ref` or `list`): `empty`/`attribute` = `Empty`; `ref`/`text` =
  `Complex`; `data`/`value`/`list` = `Simple`; `choice(a, b) = max(a, b)`;
  `group(a, b)` and `interleave(a, b)` require `groupable(a, b)` (allowed ONLY
  when one side is `Empty`, or both sides are `Complex`); `oneOrMore(a)`
  requires `groupable(a, a)` (forbidding `oneOrMore` of `Simple` outside `list`).
- **Section 7.3 Attributes:**
  - No overlapping attribute name classes across the two branches of `group` or
    `interleave` (exact witness-based `RngNameClass.overlap`);
  - Every `attribute` inside `oneOrMore` (without intervening `element`) MUST
    have an infinite name class (`RngNameClass.isInfinite nc = true`);
  - Attribute name classes may not explicitly name `{uri = "", localName = "xmlns"}`
    or any `<name>`/`<nsName>` with `uri = "http://www.w3.org/2000/xmlns/"`.
- **Section 7.4 `<interleave>`:**
  - Element name classes reachable in branch 1 and branch 2 (without crossing
    `element`) MUST NOT overlap (`RngNameClass.overlap = false`);
  - `<text/>` may NOT appear in both branch 1 and branch 2 (without crossing
    `element`).

### 3. James Clark Hash-Consed Memoized Brzozowski Derivatives (`RngDeriv`, `M4`)

Compiled patterns are hash-consed into a dense `int`-ID table (`RngPattern`):
`NotAllowed`, `Empty`, `Text`, `Choice(a, b)`, `Interleave(a, b)`, `Group(a, b)`,
`OneOrMore(p)`, `List(p)`, `Data(dt, exceptOpt)`, `Value(dt, ctx, lex)`,
`Attribute(nc, p)`, `ElementRef(elemId)`, and the continuation combinator
`After(head, tail)` representing "finish matching `head` inside the current
element, then match `tail` among following siblings"!

Every smart constructor enforces algebraic canonicalization (`NotAllowed`
annihilation, `Empty` identity, idempotent `Choice`, `After` normalization)
and caches `nullable : bool`, `containsText : bool`, and `needsTextBuffer : bool`
in O(1) arrays indexed by `patId`:

- `startTagOpenDeriv (p, qname)` -> transforms matching `ElementRef(nc, body)`
  into `After(body, Empty)`, lifting through `Choice`, `Group`, `Interleave`,
  `OneOrMore`, and `After`! Memoized on `(patId, internedQNameId)`.
- `attDeriv (ctx, p, qname, value)` -> derives each attribute on the open tag
  against `Attribute(nc, valPat)` (using `valueMatch (ctx, valPat, value)`).
- `startTagCloseDeriv p` -> strips remaining required `Attribute` branches (turning
  unmatched required `Attribute` into `NotAllowed` while preserving `Choice` /
  `Empty` alternatives!). Memoized on `patId`.
- `textDeriv (ctx, p, s)`:
  - When `isXmlWhitespace s`: returns `Choice(p, textOnlyDeriv(ctx, p, s))`
    (so whitespace is ignored for `<empty/>` / element-only models, yet
    preserved verbatim for `<data type="string"/>`!).
  - When non-whitespace: matches `<text/>` (preserving `Text`), `<data>`,
    `<value>`, and `<list>` (splitting `s` on XML whitespace into at most
    `maxListTokens` tokens and stepping `listDeriv`).
  - **O(1)-space streaming fast path:** When `not (needsTextBuffer p)`, text
    chunks are never buffered -- we only pass `""` (if whitespace) or a single
    sentinel `"x"` (if non-whitespace) to `textDeriv`, keeping streaming memory
    strictly $O(\text{depth})$ even on 50 MB text nodes!
- `endTagDeriv p` -> if the element had zero child elements and zero text
  events, first applies `textDeriv (ctx, p, "")`; then resolves every
  `After(head, tail)` to `tail` when `nullable head` (else `NotAllowed`)!
  Memoized on `patId`.
- **Expected-set error diagnosis & multi-error recovery:** When a derivative
  collapses to `NotAllowed`, `expectedSet p` collects the human-readable next
  allowed element/attribute name classes or datatype descriptions from `p`
  before the failing step, records a `validation_error` with exact `XmlPos.span`
  and element path, and recovers cleanly (staying at the enclosing `After`
  continuation on `EndElement`) so multiple errors are reported up to
  `maxErrors`!

---

## Detailed Refactor Plan for Existing Libraries (`M1` & `M7`)

### 1. `lib/xsd` Refactor (`M1` -- Non-Breaking, Additive)

Add `lib/xsd/xsd_datatypes_sig.sml` and `lib/xsd/xsd_datatypes.sml`, and export
`(structure XsdDatatypes, signature XSD_DATATYPES)` in `lib/xsd/library.build`
(placed after `xsd_sig.sml` and `xsd.sml` so it shares `Xsd.result` directly):

```sml
(* Standalone W3C XML Schema 1.0 / 1.1 Part 2 built-in datatype validation,
   constraining facet parameters, exact value-space equality, and ID-type
   classification over `XsdSimple` and `XdmAtomic`.

   Implements the 46 built-in atomic XSD datatypes plus the 3 built-in list
   types (`NMTOKENS`, `IDREFS`, `ENTITIES`), enforcing OASIS Guidelines for
   Using W3C XML Schema Datatypes with RELAX NG (ANDed `pattern` params,
   per-type facet applicability, and rejecting `whiteSpace`/`enumeration`
   params).

   Area: XML Schema *)
signature XSD_DATATYPES =
sig
  (* The W3C XML Schema Part 2 datatype library URI
     (`"http://www.w3.org/2001/XMLSchema-datatypes"`). *)
  val datatypesUri : string

  (* DTD-Compatibility ID classification for an XSD Part 2 datatype. *)
  datatype id_kind = IdNone | IdType | IdRefType | IdRefsType

  (* Evaluation context for context-sensitive XSD types (`QName`, `NOTATION`, `ENTITY`, `ENTITIES`). *)
  type datatype_context = {
    namespaces : (string option * string) list,
    unparsedEntities : string list,
    notations : string list
  }

  (* Empty datatype context. *)
  val emptyContext : datatype_context

  (* `isKnownType name` is `true` iff `name` is one of the 46 built-in atomic
     XSD datatypes (excluding abstract `anySimpleType`/`anyAtomicType`) or the
     3 built-in list types (`NMTOKENS`, `IDREFS`, `ENTITIES`). *)
  val isKnownType : string -> bool

  (* `idKindOf name` returns `IdType` for `"ID"`, `IdRefType` for `"IDREF"`,
     `IdRefsType` for `"IDREFS"`, and `IdNone` otherwise. *)
  val idKindOf : string -> id_kind

  (* `isContextDependent name` is `true` for `"QName"`, `"NOTATION"`, `"ENTITY"`, and `"ENTITIES"`. *)
  val isContextDependent : string -> bool

  (* `checkParams {xsd1_0, typeName, params}` validates constraining facet
     `(name, value)` pairs for `typeName` per W3C XML Schema Part 2 & OASIS
     RELAX NG XSD Guidelines. *)
  val checkParams : {
    xsd1_0 : bool,
    typeName : string,
    params : (string * string) list
  } -> (unit, string) Xsd.result

  (* `validate {xsd1_0, typeName, params, context} lexical` checks whether
     `lexical` is valid for `typeName` restricted by `params` under `context`. *)
  val validate : {
    xsd1_0 : bool,
    typeName : string,
    params : (string * string) list,
    context : datatype_context
  } -> string -> (unit, string) Xsd.result

  (* `valueEqual` tests exact W3C XSD Part 2 value-space equality between two
     lexical values (e.g. `xs:decimal "1.0"` equals `"01.00"`, `xs:QName`
     resolves prefixes via each context, `xs:float`/`xs:double` treat
     `NaN = NaN` and `-0.0 = 0.0`). *)
  val valueEqual : {
    xsd1_0 : bool,
    typeName : string,
    context1 : datatype_context,
    value1 : string,
    context2 : datatype_context,
    value2 : string
  } -> bool
end
```

### 2. `lib/xproc` Integration (`M7` -- Additive Standard Step)

- Add `relaxng` to `lib/xproc/library.build` `requires` (strictly acyclic:
  `xml -> xdm -> xsd -> relaxng -> xproc`!) and to `tests/runner/tools.sml`
  (`xproc` library dependency table + `replLibs`).
- Register **`p:validate-with-relax-ng`** in `lib/xproc/xproc_ast.sml` right
  below `p:validate-with-dtd`:
  `mkStep ("validate-with-relax-ng", [stdSrc1, mkIn ("schema", false, false, false)], [stdRes1, mkOut ("report", false, true)], [])`
- Implement `stepValidateRelaxNg` in `lib/xproc/xproc_steps_extra.sml`:
  - Inputs: `source` (XML document), `schema` (XML `.rng` OR text Compact
    Syntax `.rnc` auto-detected by `payload` / `contentType`!).
  - Options: `dtd-attribute-values : bool` (default `false`),
    `dtd-id-idref-warnings : bool` (default `false`), `assert-valid : bool`
    (default `true`), `report-format : string` (`"xvrl"`).
  - Resolves external `<include>`/`<externalRef>` through `#importResolver` /
    `#resolver` of `#config ctx` (keeping sandboxed default-deny!).
  - Outputs: `result` (augmented `Xdm.fromDocument` when `dtd-attribute-values`
    is `true`, else input verbatim), `report` (XVRL `<xvrl:report>` via
    existing `makeXvrlReport`), raising `XC0152` on invalid schema and `XC0155`
    when `assert-valid = true` and invalid!

---

## Public Signatures for `lib/relaxng` (Pure SML '97)

```text
(* lib/relaxng/library.build *)
requires collections binary unicode encoding uri pretty xml xdm xsd regex end
exports (signature RNG_NAME_CLASS, structure RngNameClass,
         signature RNG_DATATYPE, structure RngDatatype,
         signature RNG_AST, structure RngAst,
         signature RNG_CONFIG, structure RngConfig,
         signature RNG_XML, structure RngXml,
         signature RNG_COMPACT, structure RngCompact,
         signature RNG_DTD_COMPAT, structure RngDtdCompat,
         signature RELAX_NG, structure RelaxNg)
```

*(Library README: `lib/relaxng/README.md` with `<!-- Area: XML and Web -->`.
Internal implementation files: `rng_simplify.sml` for the 22-step
simplification & section 7.1-7.4 static restrictions, and `rng_deriv.sml` for
the hash-consed memoized Brzozowski derivative engine.)*

### 1. `RNG_NAME_CLASS` (`lib/relaxng/rng_name_class_sig.sml`)

```sml
(* ISO/IEC 19757-2 RELAX NG Name Classes with exact Boolean algebra
   (`contains`, `overlap`, `isInfinite`) and human-readable formatting.

   Area: RELAX NG *)
signature RNG_NAME_CLASS =
sig
  (* A simplified RELAX NG name class (ISO/IEC 19757-2 section 6.1). *)
  datatype name_class =
      NcAnyName
    | NcAnyNameExcept of name_class
    | NcNsName of string
    | NcNsNameExcept of string * name_class
    | NcName of {uri : string, localName : string}
    | NcChoice of name_class * name_class

  (* `contains (nc, {uri, localName})` is whether expanded name `(uri, localName)` belongs to `nc`.

     Example: `contains (NcAnyNameExcept (NcNsName "urn:a"), {uri = "urn:b", localName = "x"})` *)
  val contains : name_class * {uri : string, localName : string} -> bool

  (* `overlap (nc1, nc2)` is `true` iff there exists ANY expanded name `(uri, localName)`
     belonging to both `nc1` and `nc2` (exact witness-point decision procedure for sections 7.3 & 7.4). *)
  val overlap : name_class * name_class -> bool

  (* `isInfinite nc` is `true` iff `nc` matches infinitely many distinct expanded names
     (required by section 7.3 for attributes inside `<oneOrMore>`). *)
  val isInfinite : name_class -> bool

  (* `equal (a, b)` is structural equality on name classes. *)
  val equal : name_class * name_class -> bool

  (* `format nc` renders `nc` in readable RELAX NG Compact Syntax for error diagnostics. *)
  val format : name_class -> string
end
```

### 2. `RNG_DATATYPE` (`lib/relaxng/rng_datatype_sig.sml`)

```sml
(* RELAX NG pluggable datatype library interface, built-in `""` library
   (`string`, `token`), and W3C XML Schema Part 2 library over `XsdDatatypes`.

   Area: RELAX NG *)
signature RNG_DATATYPE =
sig
  datatype id_kind = datatype XsdDatatypes.id_kind
  type context = XsdDatatypes.datatype_context

  (* A pluggable RELAX NG datatype library implementation. *)
  type library = {
    uri : string,
    isKnownType : string -> bool,
    idKindOf : string -> id_kind,
    isContextDependent : string -> bool,
    checkParams : {typeName : string, params : (string * string) list} -> (unit, string) Xsd.result,
    validate : {typeName : string, params : (string * string) list, context : context} -> string -> (unit, string) Xsd.result,
    valueEqual : {typeName : string, context1 : context, value1 : string, context2 : context, value2 : string} -> bool
  }

  (* Immutable map from datatype library URI to `library`. *)
  type registry

  (* ISO/IEC 19757-2 built-in datatype library (`uri = ""`: `string` and `token`). *)
  val builtinLibrary : library

  (* W3C XML Schema Part 2 datatype library (`http://www.w3.org/2001/XMLSchema-datatypes`) via `XsdDatatypes`. *)
  val xsdLibrary : library

  (* W3C XML Schema 1.1 Part 2 datatype library (allows XSD 1.1 year `0000`, `dateTimeStamp`, etc.). *)
  val xsd11Library : library

  (* Default registry containing `builtinLibrary` and `xsdLibrary`. *)
  val defaultRegistry : registry

  (* `register (reg, lib)` adds or overrides `lib` in `reg` by `#uri lib`. *)
  val register : registry * library -> registry

  (* `find (reg, uri)` looks up the datatype library registered for `uri`. *)
  val find : registry * string -> library option
end
```

### 3. `RNG_AST` (`lib/relaxng/rng_ast_sig.sml`)

```sml
(* Unsimplified RELAX NG 1.0 AST shared by XML syntax (`RngXml`), Compact
   Syntax (`RngCompact`), DTD Compatibility (`RngDtdCompat`), and simplification.

   Every node carries a uniform `meta` record (`ns`, `datatypeLibrary`,
   `baseUri`, foreign annotations, `a:documentation`, `a:defaultValue`, and
   exact source `span`) so all 22 simplification rules and lossless
   `.rng <-> .rnc` transcoding work without losing information.

   Area: RELAX NG *)
signature RNG_AST =
sig
  val rngNamespace : string            (* "http://relaxng.org/ns/structure/1.0" *)
  val compatNamespace : string         (* "http://relaxng.org/ns/compatibility/annotations/1.0" *)

  datatype combine = CombineChoice | CombineInterleave

  (* Preserved foreign annotation attribute (e.g. `a:defaultValue`, Schematron attrs). *)
  type annotation_attr = {
    name : XmlName.qname,
    value : string
  }

  (* Preserved foreign annotation element or text node (e.g. `a:documentation`, `<sch:rule>`). *)
  datatype annotation_node =
      AnnElement of {
        name : XmlName.qname,
        attrs : annotation_attr list,
        children : annotation_node list
      }
    | AnnText of string

  type annotations = {
    docComments : string list,          (* `a:documentation` / `##` *)
    attrs : annotation_attr list,
    elems : annotation_node list,
    followElems : annotation_node list
  }

  val emptyAnnotations : annotations

  (* Uniform inherited/diagnostic metadata attached to every RELAX NG AST node. *)
  type meta = {
    ns : string option,
    datatypeLibrary : string option,
    baseUri : string option,
    ann : annotations,
    span : XmlPos.span option
  }

  val emptyMeta : meta

  datatype name_class =
      NcName of {
        qnameRaw : string,              (* lexical QName or NCName before section 4.9/4.10 *)
        inScopeNs : (string option * string) list,
        fromAttrShorthand : bool,       (* true for `<attribute name="..."/>` section 4.8 rule *)
        meta : meta
      }
    | NcAnyName of {except : name_class option, meta : meta}
    | NcNsName of {except : name_class option, meta : meta}
    | NcChoice of name_class list * meta

  datatype pattern =
      PElement of {nameClass : name_class, body : pattern list, meta : meta}
    | PAttribute of {nameClass : name_class, body : pattern option, meta : meta}
    | PGroup of pattern list * meta
    | PInterleave of pattern list * meta
    | PChoice of pattern list * meta
    | POptional of pattern list * meta
    | PZeroOrMore of pattern list * meta
    | POneOrMore of pattern list * meta
    | PList of pattern list * meta
    | PMixed of pattern list * meta
    | PRef of {name : string, meta : meta}
    | PParentRef of {name : string, meta : meta}
    | PEmpty of meta
    | PText of meta
    | PNotAllowed of meta
    | PValue of {
        typeName : string option,
        value : string,
        inScopeNs : (string option * string) list,
        meta : meta
      }
    | PData of {
        typeName : string,
        params : (string * string * meta) list,
        except : pattern option,
        inScopeNs : (string option * string) list,
        meta : meta
      }
    | PExternalRef of {href : string, meta : meta}
    | PGrammar of {components : grammar_content list, meta : meta}

  and grammar_content =
      GStart of {combine : combine option, body : pattern, meta : meta}
    | GDefine of {name : string, combine : combine option, body : pattern list, meta : meta}
    | GDiv of {components : grammar_content list, meta : meta}
    | GInclude of {href : string, overrides : grammar_content list, meta : meta}

  (* Top-level schema document with namespace & datatype prefix declarations (for clean `.rnc` / `.rng` output). *)
  type schema_doc = {
    defaultNs : string option,
    namespaces : (string * string) list,
    datatypes : (string * string) list,
    baseUri : string option,
    pattern : pattern
  }
end
```

### 4. `RNG_CONFIG`, `RNG_XML`, `RNG_COMPACT`, `RNG_DTD_COMPAT`, `RELAX_NG`

```sml
(* Immutable configuration for RELAX NG schema compilation and validation.

   Area: RELAX NG *)
signature RNG_CONFIG =
sig
  datatype schema_syntax = SyntaxAuto | SyntaxXml | SyntaxCompact

  (* External schema loaded by a resolver callback for `<include>` and `<externalRef>`. *)
  datatype resolved_schema =
      ResolvedXml of Xml.document
    | ResolvedCompact of {source : string, baseUri : string option}
    | ResolvedBytes of {bytes : Word8Vector.vector, syntax : schema_syntax, baseUri : string option}

  (* Resource caps guarding compilation and streaming validation. *)
  type limits = {
    maxIncludeDepth : int,
    maxPatternNodes : int,
    maxMemoEntries : int,
    maxListTokens : int,
    maxTextBytes : int,
    maxIdEntries : int,
    maxErrors : int
  }

  type config

  val default : config
  val defaultLimits : limits
  val withDatatypeRegistry : RngDatatype.registry -> config -> config
  val withDatatypeLibrary : RngDatatype.library -> config -> config
  val withSchemaResolver : (string -> resolved_schema option) -> config -> config
  val withDirectoryResolver : string -> config -> config
  val withXmlConfig : XmlConfig.config -> config -> config
  val withDtdCompatibility : bool -> config -> config
  val withCheckIdIdref : bool -> config -> config
  val withApplyDefaultValues : bool -> config -> config
  val withLimits : limits -> config -> config
  val withBaseUri : string option -> config -> config

  val datatypeRegistryOf : config -> RngDatatype.registry
  val schemaResolverOf : config -> (string -> resolved_schema option) option
  val xmlConfigOf : config -> XmlConfig.config
  val dtdCompatibilityOf : config -> bool
  val checkIdIdrefOf : config -> bool
  val applyDefaultValuesOf : config -> bool
  val limitsOf : config -> limits
  val baseUriOf : config -> string option
end

(* ISO/IEC 19757-2 XML Syntax (`.rng`) parser and serializer.

   Area: RELAX NG *)
signature RNG_XML =
sig
  val parseDocument : Xml.document -> RngAst.schema_doc
  val parseStream : {baseUri : string option} -> XmlStream.reader -> RngAst.schema_doc
  val parseString : string -> RngAst.schema_doc
  val parseFile : string -> RngAst.schema_doc
  val toXmlDocument : RngAst.schema_doc -> Xml.document
  val toString : RngAst.schema_doc -> string
end

(* ISO/IEC 19757-2 Annex C Compact Syntax (`.rnc`) lexer, parser, `lib/pretty`
   formatter, and bidirectional `.rng <-> .rnc` converter.

   Area: RELAX NG *)
signature RNG_COMPACT =
sig
  datatype role = Keyword | Ident | Literal | Operator | Annotation | Comment

  val parseString : {baseUri : string option} -> string -> RngAst.schema_doc
  val parseFile : string -> RngAst.schema_doc
  val toDoc : RngAst.schema_doc -> role Pretty.doc
  val toString : RngAst.schema_doc -> string
  val pretty : int -> RngAst.schema_doc -> string

  (* Direct bidirectional conversions between XML `.rng` and Compact `.rnc`. *)
  val xmlToCompact : Xml.document -> string
  val compactToXml : {baseUri : string option} -> string -> Xml.document
end

(* OASIS RELAX NG DTD Compatibility 1.0 (`a:defaultValue`, `ID`/`IDREF`/`IDREFS`,
   `a:documentation`) static checker and Infoset augmenter.

   Area: RELAX NG *)
signature RNG_DTD_COMPAT =
sig
  type default_attr = {
    elemUri : string,
    elemLocal : string,
    attrUri : string,
    attrLocal : string,
    value : string
  }

  type compat_info

  val checkAndExtract : RngDatatype.registry -> RngAst.schema_doc -> (compat_info, string list) Xsd.result
  val defaultAttributes : compat_info -> default_attr list
  val augmentDocument : compat_info -> Xml.document -> Xml.document
end

(* Primary RELAX NG facade: compiling XML (`.rng`) and Compact (`.rnc`) schemas,
   full section 4 simplification and section 7 restriction checking, and
   hash-consed memoized Brzozowski derivative validation over documents,
   streams, and XDM trees.

   Area: RELAX NG *)
signature RELAX_NG =
sig
  (* A compiled, immutable, hash-consed RELAX NG schema ready for repeated validation. *)
  type schema

  (* Structured schema-compilation error (section 4 / section 7 / syntax / DTD compatibility). *)
  exception SchemaError of {
    code : string,
    message : string,
    span : XmlPos.span option
  }

  (* One structured validation error with machine code, human message, expected set, span, and path. *)
  type validation_error = {
    code : string,
    message : string,
    expected : string list,
    span : XmlPos.span option,
    path : string
  }

  type validation_result = {
    valid : bool,
    errors : validation_error list,
    warnings : validation_error list,
    augmented : Xml.document option    (* populated when `applyDefaultValues = true` *)
  }

  (* ---- Schema Compilation ---- *)

  val compileAst : RngConfig.config -> RngAst.schema_doc -> schema
  val compileXmlDocument : RngConfig.config -> Xml.document -> schema
  val compileXmlString : RngConfig.config -> string -> schema
  val compileCompactString : RngConfig.config -> string -> schema
  val compileFile : RngConfig.config -> string -> schema

  (* Inspect canonical ISO/IEC 19757-2 section 4.22 simplified normal form. *)
  val simplifiedXml : schema -> Xml.document

  (* Format one `validation_error` with path, span, message, and expected names. *)
  val formatError : validation_error -> string

  (* ---- Instance Validation ---- *)

  val validateDocument : schema -> Xml.document -> validation_result
  val validateString : schema -> string -> validation_result
  val validateBytes : schema -> Word8Vector.vector -> validation_result
  val validateFile : schema -> string -> validation_result

  (* True $O(\text{depth})$-memory single-pass streaming validation over `XmlStream.reader`. *)
  val validateStream : schema -> XmlStream.reader -> validation_result

  (* Validate an `Xdm.node` directly (used by `lib/xproc` `p:validate-with-relax-ng`). *)
  val validateXdmNode : schema -> Xdm.node -> validation_result
end
```

---

## Verification, Conformance & Multi-Engine Differential Testing Plan (`M8`-`M10`)

### 1. Conformance Runner: `bin/rune-external rngconf`

| Tier | Mode / Flag | Tools & Corpora | What It Verifies |
|---|---|---|---|
| **1. Offline Golden** | `--no-oracle` (runs in `make check`!) | 50+ embedded golden schema + instance cases in `tests/runner/rngconf.sml` + embedded Appendix A `relaxng.rng` self-validation | All 22 simplification steps, all section 7.1-7.4 static restrictions (prohibited paths, `contentType`, attribute overlap, infinite name class, `xmlns` ban, `<interleave>` overlap & double `<text/>`), `<list>`, `<data>`/`<param>`/`<except>` (builtin + XSD Part 2), Compact Syntax `\x{H+}` + `.rnc <-> .rng`, DTD Compatibility (`a:defaultValue` + `ID`/`IDREF`/`IDREFS`), comment/PI coalescing, O(depth) `validateStream`, and Appendix A `relaxng.rng` validating itself! |
| **2. Official `spectest.xml` & `cspectest.xml`** | `--spectest PATH` | **James Clark's official RELAX NG Conformance Test Suite** (`relaxng/jing-trang` `test/spectest.xml` + `test/cspectest.xml`, 380+ official spec test cases!) | 100% agreement on every valid schema, invalid schema (`incorrect`), valid instance, invalid instance, Compact Syntax test, and DTD Compatibility test |
| **3. Live `Jing` & `xmllint`** | `--jing` / `--xmllint` (ALREADY INSTALLED: `/usr/bin/jing 20220510`, `/usr/bin/xmllint 2.9.14`!) | Differential comparison across `spectest`, Compact Syntax (`jing -c`), DTD Compatibility (`jing -i`), and `xmllint --relaxng` | Verifies 100% verdict parity across Rune `RelaxNg`, James Clark's `Jing`, and `libxml2` on valid/invalid schemas, `.rng <-> .rnc` conversions, and instances |
| **4. Real-World Giant Schemas** | `--real-schemas DIR` | **OASIS ODF 1.3 `OpenDocument-v1.3-schema.rng` (~18,000 lines)** + `manifest`/`dsig` `.rng`, Atom RFC 4287 `.rnc`, DocBook 5 `.rng` | Proves `lib/relaxng` compiles and validates giant real-world schemas with 0 errors and agrees 100% with `jing` -- directly unlocking pure-SML RELAX NG validation for `lib/odf`! |

### 2. Property Testing, 16 MiB Streaming/Bomb Proof, Benchmarks & Examples

- **Property tests (`tests/lib/relaxng/props.sml`):**
  - `RngNameClass.overlap (a, b) = RngNameClass.overlap (b, a)`, soundness
    (`contains (a, x) andalso contains (b, x) ==> overlap (a, b)`), and
    `isInfinite` invariants.
  - `.rng -> .rnc -> .rng` round-trip semantic equivalence (both compiled
    schemas accept/reject identical instance sets).
  - Tree-vs-stream parity: `validateDocument s (Xml.parse x)` agrees with
    `validateStream s (XmlStream.fromChunks ... 1-byte chunks)` including
    comments/PIs splitting text runs!
- **16 MiB Fixed-Heap Streaming & Bomb Proof (`tests/runner/relaxng-stream-bound.sml`, `relaxng/@stream-bound`):**
  1. Circular `<include>` and circular `<externalRef>` loop rejection
  2. External URI resolution denied under `RngConfig.default` (`ResolverDeny`)
  3. Deeply nested schema exceeding `maxPatternNodes` / `maxIncludeDepth` rejected cleanly
  4. Exponential `<interleave>` / `<choice>` blowup bounded cleanly by `maxMemoEntries` eviction
  5. Giant `<list>` token bomb (`maxListTokens`) & giant `<data>` text bomb (`maxTextBytes`) rejected cleanly
  6. **Streaming proof**: single-pass `RelaxNg.validateStream` of a **50 MB XML document** (100,000 elements + multi-MB `<text/>` content) inside a strict **16 MiB fixed VM heap**!
- **Deterministic `-O2 --count` Benchmarks (`tests/lib/relaxng/bench.sml`):**
  Measures schema compilation (including a multi-`interleave` ODF-like grammar),
  `.rnc <-> .rng` transcoding, and warm-cache streaming throughput!
- **Three Standalone `RuneOnly` Examples (`examples/relaxng/`):**
  1. `validate_stream` -- Compiling a schema and validating streamed XML with rich error diagnostics and `a:defaultValue` augmentation.
  2. `rnc_to_rng_converter` -- Bidirectional Compact Syntax `.rnc <-> .rng` formatter and converter (`lib/pretty`).
  3. `odf_schema_check` -- Validating an OpenDocument-style XML document with `<interleave>`, XSD Part 2 datatypes, and `ID`/`IDREF` DTD Compatibility.

---

## Risk Register & Mitigations

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| ODF 1.3 `OpenDocument-v1.3-schema.rng` (~18,000 lines, massive `<define combine="choice">` and `<interleave>`) causing slow compile or memory bloat | High | High | Use hash-consed `int`-ID DAGs from day one (`M4`), `IntTable` / `StringTable` (never $O(n)$ list scans) during section 4 simplification, and benchmark directly against the real 18,000-line ODF 1.3 `.rng` early in `M4`/`M9` |
| Subtle section 7.1-7.4 restriction edge cases (`attribute` inside `oneOrMore` with `nsName`/`except`, `contentType` through recursive `ref` fixed points) | Medium | High | Compute `contentType` and `nullable` via standard monotonic least fixed point over `<define>` IDs and gate `M3` directly on all 380+ tests of James Clark's `spectest.xml` |
| Compact Syntax `\x{H+}` multi-`x` escapes or ambiguous annotation attachment (`[...]` vs `>>`) | Medium | Medium | Implement Annex C section 1 `\x{H+}` as an explicit Stage-0 pre-lex pass and differentially test `.rnc -> .rng` output against `jing -c` on `cspectest.xml` |
| XSD Part 2 `xs:QName` / `xs:NOTATION` / `xs:ENTITY` context-sensitive `<value>` equality in `XsdDatatypes` | Medium | Medium | Carry explicit `inScopeNs` on `PValue` and pass both schema & instance `datatype_context` (including `XmlDtd.notations` and `XmlDtd.unparsedEntities`) into `XsdDatatypes`, verified by `spectest.xml` |
| Memoization cache or text buffer growing unboundedly during 50 MB streaming validation | Medium | Medium | Memoize ONLY structural `(patId, qnameId)` transitions (never leaf text strings), enforce `maxMemoEntries` clear-on-overflow, and use the zero-buffer `<text/>` fast path + `maxTextBytes` cap |
| Determinism across Rune compiler builds when `lib/xproc` imports `lib/relaxng` | Low | Medium | Keep `lib/relaxng` strictly deterministic (ordered maps/sets, no pointer-address hashing, pure Basis + XML stack) so `examples/xproc/publish.build` compiles identically across all 7 compiler builds |

---

## At the Close

When `M1`-`M10` are complete:

1. `lib/xsd` exports `XsdDatatypes :> XSD_DATATYPES` with unit tests in `tests/lib/xsd/datatypes.sml`.
2. `lib/relaxng` exports all 8 sealed signatures/structures with `lib/relaxng/README.md` (`<!-- Area: XML and Web -->`), full unit & property tests in `tests/lib/relaxng/`, and `tests/lib/relaxng/bench.sml`.
3. `lib/xproc` wires `p:validate-with-relax-ng` (`.rng` and `.rnc`, DTD Compatibility options, XVRL report) with tests in `tests/lib/xproc/`.
4. `tests/runner/tools.sml` wires `relaxng` (dependencies, `replLibs`, `relaxng/@stream-bound` 16 MiB gate, `rngconf --no-oracle`), updates `xproc` dependencies; `tests/runner/external-main.sml` wires `bin/rune-external rngconf`; `tests/runner/exampleprojects.sml` registers the 3 `RuneOnly` examples under `examples/relaxng/`; `AGENTS.md` notes `lib/relaxng` and `examples/relaxng/` as `RuneOnly`.
5. `make docs && make check-docs`, `make test-lib`, and `bin/rune-external rngconf` (offline golden + `spectest.xml` + live `Jing` + live `xmllint` + real 18,000-line OASIS ODF 1.3 `.rng`) all pass with zero failures.
6. Update `docs/plans/lib/odf.md` `D6` so `lib/odf`'s `OdfValidate` uses `lib/relaxng` directly for pure-SML OASIS ODF 1.2/1.3/1.4 RELAX NG schema validation!
