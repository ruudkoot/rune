# Roadmap: Full ISO 8879 SGML Reading, Streaming, Validation, Creation & Lossless Updating (`lib/sgml`)

Rune has a mature, pure-SML markup, data-format, encoding, and document
ecosystem covering XML 1.0/1.1 through XProc 3.0
([lib/xml](../../../lib/xml/README.md) through
[lib/xproc](../../../lib/xproc/README.md)), W3C/ISO named character entities
([lib/entities](../../../lib/entities/README.md)), character encodings
([lib/encoding](../../../lib/encoding/README.md)), URIs/IRIs
([lib/uri](../../../lib/uri/README.md)), Unicode 18.0.0
([lib/unicode](../../../lib/unicode/README.md)), Wadler-Lindig pretty printing
([lib/pretty](../../../lib/pretty/README.md)), ASN.1 X.680-X.697
([lib/asn1](../../../lib/asn1/README.md)), Scheme
([lib/language/scheme](../../../lib/language/scheme/README.md)), Markdown
([lib/markdown](../../../lib/markdown/README.md)), JSON
([lib/json](../../../lib/json/README.md)), YAML
([lib/yaml](../../../lib/yaml/README.md)), TOML
([lib/toml](../../../lib/toml/README.md)), and INI
([lib/ini](../../../lib/ini/README.md)). Rune currently has no SGML library.

Building cleanly on those sealed foundations -- with zero modifications to
`lib/collections`, `lib/unicode`, `lib/encoding`, `lib/uri`, `lib/entities`,
`lib/pretty`, `lib/xml`, `lib/compiler`, `rune.plan`, `runedoc.plan`,
`runeopt.plan`, `runeisa.plan`, `runeffi.plan`, or
[libhosts.sml](../../../tests/runner/libhosts.sml) -- this roadmap specifies
**`lib/sgml` (`Area: XML and Web`)**, a from-scratch, pure 7-bit ASCII
Standard ML '97, zero-`_prim`, **Rune-only** implementation of **Full SGML**
covering reading, validating, streaming, creating, querying, converting, and
**lossless minimal-diff updating** of SGML documents:

- **Full ISO 8879:1986 + Amendment 1 (1988) + Technical Corrigendum 1 (1996) + Technical Corrigendum 2 (1999) (`M1`-`M6`):**
  1. **Complete SGML Declaration (`SgmlDecl`):** arbitrary `CHARSET`
     (`BASESET`/`DESCSET`/`UNUSED`), `CAPACITY` (all 17 capacity points +
     TC2 `NONE`), `SCOPE` (`DOCUMENT` and `INSTANCE`), arbitrary concrete
     `SYNTAX` (`SHUNCHAR`, `FUNCTION` including custom `SEPCHAR`/`FUNCHAR`/
     `MSOCHAR`/`MSICHAR`/`MSSCHAR`, `NAMING` with TC1 Annex J Extended Naming
     Rules `NAMESTRT`/`NAMECHAR` ranges and `NAMECASE GENERAL`/`ENTITY`, full
     redefinable `DELIM GENERAL` + `SHORTREF` including TC2 `HCRO`/`NESTC`,
     redefinable `NAMES`, `QUANTITY` + TC2 `NONE`, `SWITCHES`, TC2 syntax
     `ENTITIES`), `APPINFO`, TC2 `SEEALSO`, and eight curated built-in
     declarations (`reference`, `basic`, `openspImplied`, `html4`, `docbook4`,
     `iso15445`, `webSgml`, `xml10`).
  2. **All 11 ISO 8879 Optional `FEATURES` + Core `SHORTREF`/`USEMAP`:**
     - **`MINIMIZE`:** `OMITTAG` (full cascading start-tag and end-tag
       inference), `SHORTTAG` (empty `<>`/`</>`, unclosed `<a<b`, `NET`
       `<e/.../`, omitted attribute names `<td nowrap>`, unquoted attribute
       values, plus TC2 Annex K granular `STARTTAG`/`ENDTAG`/`ATTRIB` and
       `NETENABL IMMEDNET` / `EMPTYNRM`), `RANK` (ranked element stems and
       inherited rank suffixes), and **`DATATAG`** (ISO 8879 Clause 7.3.1.1 /
       11.2.4.1 data-tag groups and templates -- implemented in full even
       though OpenSP omits `DATATAG`).
     - **`SHORTREF` & `USEMAP`:** core short-reference delimiter maps,
       element-bound `USEMAP`, and instance `USEMAP` / `#EMPTY` / `#RESTORE`.
     - **`LINK`:** `SIMPLE n`, `IMPLICIT`, and multi-stage `EXPLICIT n` Link
       Process Definitions (`<!LINKTYPE ...>`, `<!LINK ...>`, `<!IDLINK ...>`,
       `<!USELINK ...>`).
     - **`OTHER`:** `CONCUR n` (concurrent document types `<(d1|d2)p>`),
       `SUBDOC n` (nested external subdocument entities with isolated ID
       namespaces), and `FORMAL` (strict ISO 8879 Clause 10.2.2 Formal Public
       Identifier validation).
     - **TC2 Annex K (WebSGML Adaptations):** `IMPLYDEF` (`DOCTYPE`, `ELEMENT`
       `YES`/`ANYOTHER`, `ATTLIST`, `ENTITY`, `NOTATION`), `KEEPRSRE`,
       `VALIDITY TYPE|NOASSERT`, `ENTITIES REF/INTEGRAL`, `URN`, `#ALL` /
       `#IMPLICIT` attlists, `DATA` notation attributes, multiple merged
       `ATTLIST`s, and `<!SGML "ISO 8879:1986 (WWW)">`.
  3. **Full ISO 8879 DTD & Content-Model Engine (`SgmlDtd`):**
     - Exact `RS`/`RE` record-boundary rules per ISO 8879 Clause 7.6.1 (plus
       TC2 `KEEPRSRE YES`).
     - Content models with `,` (SEQ), `|` (OR), **`&` (AND)**, `?`, `*`, `+`,
       inherited **inclusions `+(...)`** and **exclusions `-(...)`**,
       `EMPTY`, `ANY`, `CDATA`, `RCDATA` declared content, arbitrary `#PCDATA`
       mixed models, and ISO 8879 Clause 11.2.4.3 unambiguity verification via
       a bounded deterministic Glushkov + factorized-AND automaton.
     - All 15 ISO 8879 attribute types (`CDATA`, `ENTITY`/`ENTITIES`,
       `ID`/`IDREF`/`IDREFS`, `NAME`/`NAMES`, `NMTOKEN`/`NMTOKENS`,
       `NUMBER`/`NUMBERS`, `NUTOKEN`/`NUTOKENS`, `NOTATION`, name-token groups,
       plus TC2 `DATA`), all 6 defaults (`#REQUIRED`, `#IMPLIED`,
       **`#CURRENT`**, **`#CONREF`**, default literal, `#FIXED`), and
       `<!ATTLIST #NOTATION ...>` data attributes.
     - All entity types (internal default, `CDATA`, **`SDATA`**, `PI`,
       `STARTTAG`, `ENDTAG`, `MS`, `MD`; external parsed, `NDATA`, `CDATA`,
       `SDATA`, `SUBDOC`; `#DEFAULT` fallback entity; `REFC` `;` omission
       rules), all 5 marked section statuses (`INCLUDE`, `IGNORE`, `CDATA`,
       `RCDATA`, `TEMP`) with parameter-entity status keywords and nesting, and
       multi-comment declarations (`<! -- a -- -- b -- >`, `<!>`).
     - **OASIS TR 9401:1997 (SGML Open Catalog)** resolver (`SgmlCatalog`)
       wired to `lib/uri` and `lib/entities` (offline ISO 8879 entity sets),
       with XXE-safe `Deny` default.
- **Four Composable API Layers -- Streaming, Grove-Ready Tree + Bridges, Builders & Lossless CST (`M5`-`M10`):**
  1. **Streaming (`SgmlStream`):** $O(\text{depth} + \text{DTD})$ pull reader
     (`fromString`, `fromSubstring`, `fromBytes`, `fromBinStream`,
     `fromTextStream`, `fromChunks`, `next`, `fold`, `app`, `toList`), pure
     1-byte-chunk-invariant incremental push decoder (`pushDecoder`, `feed`,
     `finishPush`) over `lib/encoding` + `lib/unicode`, ESIS-complete +
     optional lexical boundary events, and symmetric syntax-aware streaming
     writer.
  2. **Grove-Ready Tree, Standard Outputs & Creation (`Sgml`, `SgmlBuild`):**
     pure immutable, cycle-free `Sgml.document` preserving full ISO 8879
     structure, normalized SGML emitter (`toString`/`write`, mirroring
     `osgmlnorm`), mixed-content-safe `lib/pretty` layout (`toDoc`/`pretty`),
     exact **OpenSP ESIS** codec (`toEsis`/`parseEsis`), exact **ISO/IEC 13673
     RAST** serializer (`toRast`), bidirectional **`lib/xml`** bridge
     (`toXml`/`fromXml`, mirroring `osx`), atomic POSIX `writeFile`, and
     syntax/DTD-validating SML '97 combinators (`SgmlBuild`).
  3. **Lossless Minimal-Diff CST Updater & Pure Huet Zipper (`SgmlPath`, `SgmlDoc`, `SgmlCursor`):**
     dual physical/logical byte-span-preserving CST (`SgmlDoc`) retaining
     verbatim bytes for BOM, character encoding, CRLF/LF, `<!SGML ...>`
     declaration, `<!DOCTYPE ... [ ... ]>` internal subset, comments, PIs,
     marked sections, unexpanded entity references, `SHORTREF` shorthands,
     omitted start/end tags, `SHORTTAG` forms, attribute quote styles, and
     case. Zero-edit identities `SgmlDoc.toString (SgmlDoc.parseWith cfg s) = s`
     and `SgmlDoc.toBytes (SgmlDoc.parseBytes cfg b) = b` hold byte-for-byte.
     Supports surgical attribute, text, child, element, comment, PI, marked
     section status (`IGNORE` <-> `INCLUDE`), and internal DTD entity updates,
     explicit `EntityBoundary` safety guards, `diffStats`, atomic `writeFile`/
     `updateFile`, structural `SgmlPath` addressing (`#id`, `/gi[n]/@attr`,
     `^(dtd)/...`, HyTime `treeloc`), and a pure Huet zipper (`SgmlCursor`).
- **Prepared for Future Roadmaps: DSSSL, HyTime & SDIF (Explicit Non-Goals Here):**
  - **DSSSL (ISO/IEC 10179:1996)**, **HyTime (ISO/IEC 10744:1997)**, and
    **SDIF (ISO 9069:1988)** are separate future roadmaps and are *not*
    implemented in `lib/sgml`.
  - However, `lib/sgml` retains every property required by the ISO/IEC
    10179/10744 SGML Property Set (groves), `APPINFO`/`PI`/`NOTATION` data
    attributes for HyTime AFDR architectural forms, FSI-ready external entity
    resolution hooks, `treeloc`/`nameloc` path compatibility, and a complete
    entity-access inventory so a future `lib/sdif` can package multi-entity
    SGML documents directly over Rune's existing **`lib/asn1`** BER engine
    with zero rewrites to `lib/sgml`.
  - Compilation on non-Rune SML '97 host compilers (`MLton`, `SML/NJ`,
    `Poly/ML`, `MLKit`) is outside scope (`D1`, matching `lib/yaml`,
    `lib/toml`, `lib/markdown`, `lib/asn1`, and `lib/ini`).
- **Four-Layer Conformance, Live OpenSP Differential & Security Verification Bar (`M11`-`M14`):**
  1. **Live Pre-Installed OpenSP 1.5.2 Reference Suite (`bin/rune-external sgmlconf`):**
     differential verification against pre-installed **`onsgmls` 1.5.2** (both
     **ESIS** and **ISO/IEC 13673 RAST** `-t` byte-for-byte comparison!),
     **`osgmlnorm`**, **`osx`** (cross-checked with `lib/xml`), and
     **`ospam`**, plus pre-installed real-world system corpora (**DocBook SGML
     4.5**, **HTML 4.01 / 3.2 / 2.0**, **ISO/IEC 15445**, **OpenJade DSSSL
     DTDs**, **ISO 8879:1986 entity sets**, and `/usr/share/doc/opensp/*.htm`).
  2. **Well-Known External Conformance Suites:** OpenSP upstream `tests/`,
     W3C Markup Validator SGML test suite (`w3c/markup-validator`), W3C XML
     Conformance Test Suite (`xmlts20130923`) under TC2 `xml.dcl`, ISO 8879
     clause-by-clause & NIST SGML Test Suite categories (including direct
     ISO 8879 Clause 7.3.1.1 vectors for `DATATAG`), plus deterministic
     `--no-oracle` offline mode.
  3. **Embedded Offline Suites & QuickCheck Laws (`tests/lib/sgml/`):**
     five dedicated test suites plus `lib/test/property` QuickCheck laws
     (1-byte chunk push invariance, ESIS/RAST round-trips, zero-edit CST
     identity, minimal-diff preservation, cursor zipper laws, XML bridge).
  4. **16 MiB Fixed-Heap Bomb Proof, 256 MiB Stream Proof, Benchmarks & Examples:**
     `sgml/@bomb-bound` (16 adversarial SGML/DTD/entity/AND-model/catalog bomb
     classes rejected inside 16 MiB VM heap), `sgml/@stream-bound` (>= 256 MiB
     SGML stream in 16 MiB VM heap), `-O2 --count` benchmarks, 3 standalone
     `RuneOnly` examples under `examples/sgml/`, and full `runedoc` pages in
     `docs/lib/sgml/`.

Written on 2026-12-12 on top of `614651c4a0` (after XML Part 1 & 2, Calendar,
SQLite, RealInf, Scheme, YAML, TOML, Markdown, upgraded JSON, ASN.1, and INI).
Implementation progress is tracked in `## Status` below.

What it rests on:

- **The codebase.** Inspection of
  [lib/xml/library.build](../../../lib/xml/library.build),
  [lib/xml/xml_pos_sig.sml](../../../lib/xml/xml_pos_sig.sml),
  [lib/xml/xml_config_sig.sml](../../../lib/xml/xml_config_sig.sml),
  [lib/xml/xml_dtd_sig.sml](../../../lib/xml/xml_dtd_sig.sml),
  [lib/xml/xml_dtd.sml](../../../lib/xml/xml_dtd.sml),
  [lib/xml/xml_stream_sig.sml](../../../lib/xml/xml_stream_sig.sml),
  [lib/xml/xml_sig.sml](../../../lib/xml/xml_sig.sml),
  [lib/xml/xml_build_sig.sml](../../../lib/xml/xml_build_sig.sml),
  [lib/xml/xml_cursor_sig.sml](../../../lib/xml/xml_cursor_sig.sml),
  [lib/entities/entities_sig.sml](../../../lib/entities/entities_sig.sml),
  [lib/encoding/encoding_sig.sml](../../../lib/encoding/encoding_sig.sml),
  [lib/uri/uri_sig.sml](../../../lib/uri/uri_sig.sml),
  [lib/asn1/library.build](../../../lib/asn1/library.build),
  [docs/plans/lib/xml.md](xml.md), [docs/plans/lib/ini.md](ini.md),
  [docs/lib/README.md](../../lib/README.md),
  [tests/runner/external-main.sml](../../../tests/runner/external-main.sml),
  [docs/doc-comments.md](../../doc-comments.md), and
  [AGENTS.md](../../../AGENTS.md).
- **The specifications.** ISO 8879:1986 (*Standard Generalized Markup
  Language*), ISO 8879:1986/Amd.1:1988, ISO 8879:1986/Cor.1:1996 (Annex J:
  Extended Naming Rules), ISO 8879:1986/Cor.2:1999 (Annex K: WebSGML
  Adaptations, Annex L: XML SGML Declaration), ISO/IEC 13673:2000 (RAST:
  Reference Application for SGML Testing), OASIS Technical Resolution
  9401:1997 (Entity Management / SGML Open Catalogs), ISO/IEC 15445:2000
  (ISO-HTML), W3C HTML 4.01, DocBook 4.5, and future companion specifications
  ISO/IEC 10179:1996 (DSSSL & SGML Property Set), ISO/IEC 10744:1997 (HyTime,
  AFDR Annex A.3, FSIs Annex A.6), and ISO 9069:1988 (SDIF over ASN.1 BER).
- **The literature, reference implementations & test suites.** Charles F.
  Goldfarb's *The SGML Handbook* (1990), James Clark's `sgmls` / `SP` and the
  OpenJade Group's **OpenSP 1.5.2** (`onsgmls`, `osgmlnorm`, `osx`, `ospam`,
  and `/usr/share/doc/opensp/*.htm`), Anne Brueggemann-Klein's 1-unambiguous
  Glushkov automata (1993) extended for SGML `&` (AND) connectors, NIST SGML
  Test Suite evaluation criteria (NISTIR / FIPS PUB 152), W3C Markup Validator
  SGML corpus, W3C `xmlconf` (`xmlts20130923`), and Gerard Huet's Zipper
  (JFP 1997).

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap ([sgml.md](sgml.md): Rune library & OpenSP 1.5.2 host audit, 12 ISO 8879 design traps, full ISO 8879 + Amd 1 + TC1 + TC2 matrix, DSSSL/HyTime/SDIF readiness contract, `D1`-`D13`, 11 complete SML '97 public signatures, lossless CST & `M0`-`M14` DAG) | `614651c4a0` | done 2026-12-12 |
| M1 | `lib/sgml` scaffold (`library.build`, `README.md`), `SgmlPos` (`sgml_pos{_sig,}.sml`), and `SgmlDecl` (`sgml_decl{_sig,}.sml`: full ISO 8879 + Amd 1 + TC1 Annex J + TC2 Annex K SGML Declaration parser, serializer, `CHARSET`/`CAPACITY`/`SCOPE`/`SYNTAX`/`FEATURES`/`APPINFO`/`SEEALSO` model, and 8 curated built-in declarations) | M0 | done 2026-12-12 |
| M2 | `SgmlCatalog` (`sgml_catalog{_sig,}.sml`: OASIS TR 9401:1997 SGML Open Catalog parser & resolver, ISO 8879 Clause 10.2.2 FPI parser/validator, `lib/uri` & `lib/entities` offline ISO entity bridge) and `SgmlConfig` (`sgml_config{_sig,}.sml`: opaque `config`, presets, XXE-safe resolvers, active CONCUR/LINK hooks, DoS `limits`) | M1 | done 2026-12-12 |
| M3 | Concrete-syntax-driven input adapter & lexical scanner (`sgml_input.sml`, `sgml_lexer.sml` over `lib/encoding` + `lib/unicode`): BOM/encoding decoding, `CHARSET` mapping, `SHUNCHAR`/`UNUSED`, physical `RS`/`RE` framing, arbitrary `DELIM GENERAL` & `SHORTREF` longest-match recognition, recognition modes (`CON`/`PRO`/`TAG`/`MD`/`DS`/`CXT`/`LIT`/`PI`/`MS`/`COM`), `NAMECASE` folding, `CRO`/`HCRO`/`ERO`/`PERO` + `REFC` omission, multi-comment declarations, and marked sections (`INCLUDE`/`IGNORE`/`CDATA`/`RCDATA`/`TEMP`) | M1, M2 | done 2026-12-12 |
| M4 | `SgmlDtd` (`sgml_dtd_parse.sml`, `sgml_model.sml`, `sgml_dtd{_sig,}.sml`): full DTD & LPD parser (`ELEMENT`, `ATTLIST`, `ENTITY`, `NOTATION`, `SHORTREF`, `USEMAP`, `LINKTYPE`, `LINK`, `IDLINK`, `USELINK`, parameter entity expansion, `#ALL`/`#IMPLICIT`, `DATA` attrs, `#NOTATION` data attrs, `CAPACITY`/`QUANTITY` accounting) and deterministic content-model engine (Glushkov + factorized `&` AND-connector, inclusions `+(...)`, exclusions `-(...)`, ISO 8879 Clause 11.2.4.3 unambiguity checker, OMITTAG inference tables, `RANK` stem tables, `DATATAG` templates) | M3 | done 2026-12-12 |
| M5 | Core SGML instance parser & `SgmlStream` (`sgml_parser.sml`, `sgml_stream{_sig,}.sml`): Clause 7.6.1 `RS`/`RE` ignoring (plus `KEEPRSRE`), `OMITTAG` cascading start/end inference, full `SHORTTAG` (incl. TC2 granular `NETENABL`/`EMPTYNRM`), `SHORTREF`/`USEMAP`, `CDATA`/`RCDATA`/`EMPTY`/`ANY` content, `#CURRENT`/`#CONREF`, `SDATA`/`#DEFAULT` entities, `IMPLYDEF` DTD-less WebSGML, pull reader (`fromString`..`fromChunks`, `next`, `fold`, `app`, `toList`), 1-byte-chunk-invariant pure push decoder (`pushDecoder`, `feed`, `finishPush`), and syntax-aware streaming writer | M4 | done 2026-12-12 |
| M6 | Full ISO 8879 optional feature engines (`sgml_features.sml` integrated into `SgmlStream`/`Sgml`): `RANK` inheritance, `DATATAG` data-tag recognition & splitting, `SUBDOC` nested independent subdocuments, `CONCUR` concurrent multi-DTD parsing & tag qualification `<(d1\|d2)gi>`, `LINK` (`SIMPLE`, `IMPLICIT`, multi-stage `EXPLICIT` LPDs + `IDLINK`/`USELINK`), and `SCOPE INSTANCE` prolog/instance syntax switching | M5 | done 2026-12-12 |
| M7 | Grove-ready tree ADT `Sgml` (`sgml_esis.sml`, `sgml_rast.sml`, `sgml_xml.sml`, `sgml_emit.sml`, `sgml_sig.sml`, `sgml.sml`): immutable `document`/`element`/`node` + entity inventory, normalized SGML writer (`osgmlnorm`-equivalent), mixed-content-safe `lib/pretty` layout, exact OpenSP ESIS (`toEsis`/`parseEsis`), exact ISO/IEC 13673 RAST (`toRast`), bidirectional `lib/xml` bridge (`toXml`/`fromXml`, `osx`-equivalent), atomic `writeFile`, and validating `SgmlBuild` (`sgml_build{_sig,}.sml`) combinators | M5, M6 | done 2026-12-12 |
| M8 | `SgmlDoc` lossless CST read layer (`sgml_cst.sml`): dual physical-token/span tree + logical element/DTD index capturing exact source bytes for BOM, encoding, CRLF/LF, `<!SGML>`, `<!DOCTYPE>` internal subset, comments, PIs, marked sections, unexpanded entity refs, `SHORTREF`, omitted tags, `SHORTTAG`, quote style, and case; exact zero-edit identities `toString (parseWith cfg s) = s` and `toBytes (parseBytes cfg b) = b` | M5, M7 | done 2026-12-12 |
| M9 | `SgmlPath` (`sgml_path{_sig,}.sml`: `#id`, `/gi[n]/@attr`, `^(dtd)/...`, HyTime `treeloc`) and `SgmlDoc` (`sgml_doc{_sig,}.sml`) surgical minimal-diff updates (`setAttr`, `removeAttr`, `setBoolAttr`, `setText`, `appendChild`, `prependChild`, `insertBefore`, `insertAfter`, `replaceNode`, `deleteNode`, `renameElement`, `setComment`, `setPI`, `setMarkedSectionStatus`, `setInternalEntity`, `addInternalEntity`, `deleteInternalEntity`, entity-boundary guard, `validate`, `diffStats`, atomic `writeFile`/`updateFile`) | M7, M8 | done 2026-12-12 |
| M10 | `SgmlCursor` (`sgml_cursor{_sig,}.sml`): pure functional Huet zipper over `SgmlDoc.doc` and `Sgml.document` ($O(1)$ parent/child/sibling navigation, axes, `findById`, inherited `USEMAP`/`USELINK`/inclusions/exclusions, local lossless edits, `toDoc`) | M9 | done 2026-12-12 |
| M11 | Core offline test suites & QuickCheck property laws (`tests/lib/sgml/{decl_dtd_suite,features_suite,websgml_suite,update_suite,combinators,props}.sml`): ISO 8879 + Amd 1 + TC1 + TC2 coverage, Clause 7.6.1 `RS`/`RE`, all 11 features (incl. `DATATAG`, `RANK`, `LINK`, `CONCUR`, `SUBDOC`), minimal-diff goldens (DocBook 4.5, HTML 4.01, ISO-15445, custom syntax), and `lib/test/property` laws | M6, M7, M10 | done 2026-12-12 |
| M12 | External conformance & multi-oracle runner `bin/rune-external sgmlconf` (`tests/runner/sgmlconf.sml` + `tests/runner/external-main.sml`): live **OpenSP 1.5.2** differential suites (`onsgmls` ESIS & ISO/IEC 13673 RAST `-t`, `osgmlnorm`, `osx`, `ospam`), real-world system DTD corpora (DocBook 4.5, HTML 4.01/3.2/2.0, ISO-15445, OpenJade DSSSL DTDs, `/usr/share/doc/opensp/*.htm`), OpenSP upstream `tests/`, W3C Markup Validator SGML suite, W3C `xmlconf` under `xml.dcl`, ISO 8879 Clause 7.3.1.1 `DATATAG` vectors, and offline `--no-oracle` mode | M11 | done 2026-12-12 |
| M13 | Adversarial security & bounded-memory proofs (`tests/runner/sgml-bomb-bound.sml` -> `sgml/@bomb-bound` inside 16 MiB fixed VM heap; `tests/runner/sgml-stream-bound.sml` -> `sgml/@stream-bound` >= 256 MiB inside 16 MiB VM heap), `-O2 --count` benchmarks (`tests/lib/sgml/bench.sml`), and 3 standalone `RuneOnly` examples under `examples/sgml/` | M10, M12 | done 2026-12-12 |
| M14 | Full `runedoc` pages (`docs/lib/sgml/`, refreshed `docs/lib/README.md`), repository wiring (`Makefile`, `tests/runner/tools.sml`, `tests/runner/exampleprojects.sml`, `tests/runner/external-main.sml`, `AGENTS.md`), and final verification sign-off (`make docs`, `make check-docs`, `lib/sgml/*`, `lib/examples/sgml/*`, `bin/rune-external sgmlconf`) | M12, M13 | done 2026-12-12 |

```mermaid
flowchart TD
  M0["M0: Roadmap & 11 SML '97 signatures"]
  M1["M1: SgmlPos & SgmlDecl (ISO 8879+Amd1+TC1+TC2)"]
  M2["M2: SgmlCatalog (TR 9401, FPI) & SgmlConfig"]
  M3["M3: Encoding/CHARSET adapter & table-driven lexer"]
  M4["M4: SgmlDtd parser & Glushkov+AND automaton"]
  M5["M5: Core parser & SgmlStream (OMITTAG/SHORTTAG/SHORTREF/WebSGML)"]
  M6["M6: RANK, DATATAG, SUBDOC, CONCUR, LINK & SCOPE INSTANCE"]
  M7["M7: Sgml ADT, ESIS, RAST, Xml/Pretty bridges & SgmlBuild"]
  M8["M8: SgmlDoc dual physical/logical lossless CST"]
  M9["M9: SgmlPath & SgmlDoc surgical minimal-diff updates"]
  M10["M10: SgmlCursor Huet zipper"]
  M11["M11: Offline ISO 8879/TC2, update & QuickCheck suites"]
  M12["M12: sgmlconf (OpenSP ESIS/RAST/osx, DocBook/HTML/xmlconf)"]
  M13["M13: 16 MiB bomb/256 MiB stream proofs, bench & 3 examples"]
  M14["M14: runedoc pages, repo wiring & final sign-off"]

  M0 --> M1
  M1 --> M2
  M1 --> M3
  M2 --> M3
  M3 --> M4
  M4 --> M5
  M5 --> M6
  M5 --> M7
  M6 --> M7
  M5 --> M8
  M7 --> M8
  M7 --> M9
  M8 --> M9
  M9 --> M10
  M6 --> M11
  M7 --> M11
  M10 --> M11
  M11 --> M12
  M10 --> M13
  M12 --> M13
  M12 --> M14
  M13 --> M14
```

Parallelism in the DAG:

- After `M5` lands the core `SgmlStream` parser, **`M6` (optional features: `RANK`, `DATATAG`, `SUBDOC`, `CONCUR`, `LINK`, `SCOPE INSTANCE`)** and the base parts of **`M7` (`Sgml` ADT, ESIS/RAST/XML/Pretty, `SgmlBuild`)** + **`M8` (`SgmlDoc` CST read layer)** progress tightly with clear interfaces.
- After `M10` completes `SgmlCursor`, **`M13` (16 MiB bomb-bound & 256 MiB stream-bound)** can be developed in parallel with **`M11` -> `M12` (`sgmlconf`)** before `M14` documentation and final sign-off.

---

## Critical Audit of Requirements & Real-World SGML Design Traps

The request asks for a **full SGML (ISO 8879:1986, Amendment 1, TC 1 & TC 2)**
library under `lib/sgml` that can **read, create, and update SGML files**, is
**tested against well-known SGML test suites and implementations**, **fits
cleanly into Rune's existing `lib/` ecosystem**, and leaves **DSSSL, HyTime,
and SDIF** as future roadmaps. Twelve notorious pitfalls of real ISO 8879 SGML
shape this architecture up front:

1. **SGML is NOT "sloppy XML" -- concrete syntax is programmable (`D2`, `D3`).**
   Hard-coding `<`, `>`, `&`, `;`, or case sensitivity breaks the moment a
   document supplies a custom `<!SGML ...>` declaration (switching delimiters,
   enabling `NAMECASE GENERAL YES` vs `NO`, declaring `SCOPE INSTANCE`, adding
   `HCRO "&#x"` or `NESTC "/"` + `NET ">"`, or adding custom `SHORTREF`
   delimiters).
   *Resolution:* `SgmlDecl.syntax` compiles into a fast delimiter-trie and
   character-class table consumed by `sgml_lexer.sml`, with specialized fast
   paths for Reference Concrete Syntax and WebSGML/XML concrete syntax.

2. **ISO 8879 Clause 7.6.1 `RS`/`RE` record-boundary ignoring is subtle and pervasive (`D3`, `D7`).**
   Unlike XML (which simply normalizes `\r\n` -> `\n` and passes every newline
   through as character data), SGML frames physical lines with `RS` and `RE`
   and **ignores** specific `RE` characters: an `RE` immediately after a
   start-tag (with only non-data markup such as comments, PIs, ignored marked
   sections, or `USEMAP` intervening), an `RE` immediately before an end-tag,
   and `RE`s in element-only content or on markup-only lines (unless a data
   character, `SDATA`, or proper sub-element appeared, or TC2 `KEEPRSRE YES` is
   set). Getting even one case wrong causes immediate diffs against `onsgmls`
   on almost every DocBook and HTML document.
   *Resolution:* Model the Clause 7.6.1 pending-`RE` state machine explicitly
   on every open element frame (`NoPendingRe | PendingAfterStart | PendingDataRe`
   plus `seenDataOrElement` flag), and test every Clause 7.6.1 combination
   differentially against `onsgmls` ESIS and ISO/IEC 13673 RAST.

3. **SGML content models have `&` (AND), inclusions `+(...)`, exclusions `-(...)`, and `OMITTAG` (`D4`).**
   `lib/xml`'s Glushkov DFA (`lib/xml/xml_dtd.sml`) handles XML's `,`, `|`, `?`,
   `*`, `+`, which is insufficient for SGML:
   - `(a & b & c)` requires each branch in any order, and naive subset expansion
     of `(a1 & a2 & ... & a20)` explodes to $2^{20}$ states.
   - Inclusions `+(indexterm|fn)` allow `indexterm` at any state of any
     descendant element (except inside `CDATA`/`RCDATA`/`EMPTY` or where
     excluded), without advancing the enclosing element's content model state.
   - Exclusions `-(a|form)` propagate down the stack and forbid `a` even when
     explicitly permitted by a descendant's content model (and interact subtly
     with optionality and `OMITTAG`).
   - `OMITTAG` requires deterministic single-path lookahead to infer omitted
     start-tags (cascading through multiple levels, e.g. `html` -> `head` ->
     `</head>` -> `body`) and omitted end-tags without infinite loops on
     recursive DTDs.
   *Resolution:* Build a dedicated `sgml_model.sml` combining Glushkov automata
   with factorized per-AND-group bitset/counter frames (capping compile-time
   state expansion by `maxDtdStates`), explicit inherited inclusion/exclusion
   sets on the element stack, ISO 8879 Clause 11.2.4.3 unambiguity checking,
   and cycle-guarded OMITTAG inference.

4. **`CDATA` and `RCDATA` declared content & marked sections do NOT behave like XML `<![CDATA[...]]>` (`D2`, `D4`).**
   In SGML, `<!ELEMENT script - - CDATA>` and `<!ELEMENT title - - RCDATA>`
   terminate ONLY at `ETAGO` followed by a name-start character (`</x`), an
   empty end-tag (`</>`), or a matching `NET` if opened with a NET-enabling
   start-tag. Crucially, `</foo>` inside `<script>` closes `script` *even if
   `foo` is not `script`* (the historical reason HTML 4.01 requires `<\/script>`
   inside inline JS), while `<div` and `<!--` inside `CDATA` are literal text.
   In `RCDATA`, general entity & character references ARE expanded, while
   start-tags are NOT recognized.
   *Resolution:* Dedicated `CdataContent` and `RcdataContent` lexer recognition
   modes driven directly by the top open element's declared content (and marked
   section stack).

5. **`SHORTREF`, `RANK`, `DATATAG`, `LINK`, `CONCUR`, and `SUBDOC` interact with core parsing (`D2`, `D6`).**
   Bolting `CONCUR`, `LINK`, `SHORTREF`, `RANK`, `DATATAG`, or `SUBDOC` onto a
   parser designed without them leads to invasive rewrites:
   - `SHORTREF` changes tokenization dynamically per open element (`USEMAP`)
     and injects entity expansions directly into the input entity stack (which
     can themselves contain start-tags, e.g. blank line -> `<p>`).
   - `CONCUR` runs up to `N` parallel DTD validator stacks over one shared
     character stream, dispatching `<(d1)gi>` / `</(d1|d2)gi>` tags to their
     targeted instances.
   - `LINK` attaches parallel link-process state (active link set, `#INITIAL`,
     `USELINK`, `IDLINK`, source-to-result element mapping for `EXPLICIT`) to
     each element open/close event.
   - `DATATAG` matches data-tag patterns inside content, splitting the matched
     substring so it acts as both character data AND an implicit end-tag (and
     optional next start-tag).
   - `SUBDOC` forks a fresh nested parser context (new prolog, new ID/IDREF
     table, shared resolver/limits, incremented `subdocDepth`).
   *Resolution:* Design `sgml_parser.sml` from `M5` with clean slots for active
   `USEMAP` stack, `CONCUR` instance list, `LINK` process chain, `RANK` stem
   table, and `DATATAG` active templates, then implement and verify all six
   engines cleanly in `M6`.

6. **Entity reference termination (`REFC` `;` omission) and `SDATA` vs `CDATA` entities (`D2`, `D3`).**
   - In SGML, `&amp` followed by space, `<`, or `RE` terminates the entity
     reference *without* `;`; when terminated by `RE`, that `RE` is consumed as
     the reference end.
   - ISO 8879 entity sets (`ISOlat1.ent`, etc.) declare `<!ENTITY eacute SDATA
     "[eacute]">`. `SDATA` is **system-specific character data**, NOT ordinary
     `CDATA` text -- ESIS brackets it with `\|...\|`, RAST emits
     `#SDATA-LEN`/`#SDATA-TEXT`, and XML conversion maps it via `lib/entities`
     (or a configurable fallback PI).
   *Resolution:* Represent `Sdata of {entityName : string, text : string}` as a
   first-class event in `SgmlStream` and node in `Sgml`, never conflating it
   with plain `Text`.

7. **OASIS TR 9401 catalogs are mandatory for real-world SGML (`D5`, `D6`).**
   Real DocBook 4.5, HTML 4.01, and ISO-15445 documents reference DTDs and
   entity sets exclusively by Formal Public Identifier (`"-//OASIS//DTD DocBook
   V4.5//EN"`, `"-//W3C//DTD HTML 4.01//EN"`, `"ISO 8879:1986//ENTITIES Added
   Latin 1//EN"`), often with NO `SYSTEM` identifier at all.
   *Resolution:* Implement full OASIS TR 9401:1997 (`SgmlCatalog`) in `M2`
   (including `SGMLDECL`, `DTDDECL`, `CATALOG`, `DELEGATE`, `OVERRIDE`, `BASE`,
   `PUBLIC`, `SYSTEM`, `ENTITY`, `DOCTYPE`, `LINKTYPE`, `NOTATION`, `DOCUMENT`),
   while keeping `SgmlConfig.default`'s resolver strictly `Deny` for XXE safety
   and offering one-line opt-in via `SgmlConfig.withCatalog`.

8. **Lossless minimal-diff SGML updating (`SgmlDoc`) must respect entity boundaries & omitted tags (`D9`).**
   Real SGML files contain unexpanded `&entity;` references, `SHORTREF`s,
   `<![ %draft; [ ... ]]>` marked sections, omitted tags (`<p>one<p>two`), and
   `<!DOCTYPE ... [ <!ENTITY ver "4.5"> ]>` internal subsets.
   - Replacing text inside an element that came from an external/internal entity
     cannot safely patch bytes in the primary document without either expanding
     the entity or rejecting the edit.
   - Renaming an element whose end-tag was omitted (`<p>hello<p>world`) or
     minimized (`</>`) must preserve validity (materializing an explicit end-tag
     only where minimization would become invalid).
   *Resolution:* `SgmlDoc` keeps exact primary-entity byte spans (`Clean` slices
   into `source`) alongside origin metadata (`FromPrimary` vs
   `FromEntity of string`), rejects edits across non-primary entity spans with
   `EntityBoundary` unless `expandEntityOnEdit = true`, and adjusts omitted/
   minimized tags minimally when a surgical rename or insertion requires it.

9. **SGML has even richer DoS / bomb vectors than XML (`D11`).**
   Beyond classic Billion Laughs general & parameter entity expansion, SGML
   adds: `SHORTREF`-triggered entity bombs, exponential AND-connector `(a & b &
   ... & z)` content-model compilation bombs, cyclic `OMITTAG` DTD graphs,
   nested `SUBDOC` / `EXPLICIT LINK` recursion, and cyclic TR 9401 `CATALOG` /
   `DELEGATE` files.
   *Resolution:* Enforce `SgmlConfig.limits` across every one of those axes
   before allocating unbounded structures, and prove rejection inside a hard
   16 MiB VM heap in `sgml/@bomb-bound`.

10. **OpenSP (`onsgmls`) omits `DATATAG`, while supporting every other ISO 8879 feature (`D12`).**
    OpenSP 1.5.2's own documentation (`/usr/share/doc/opensp/features.htm`)
    explicitly notes: *"Only DATATAG not supported."* All other features
    (`OMITTAG`, `SHORTTAG`, `RANK`, `SHORTREF`, `LINK` SIMPLE/IMPLICIT/EXPLICIT,
    `CONCUR`, `SUBDOC`, `FORMAL`, arbitrary concrete syntaxes, TC1 Annex J, TC2
    Annex K WebSGML) ARE supported by `onsgmls` (with both ESIS and ISO/IEC
    13673 RAST `-t` output).
    *Resolution:* Verify all 10 OpenSP-supported features + TC1/TC2
    differentially against live `onsgmls` ESIS & RAST, and verify `DATATAG`
    directly against ISO 8879 Clause 7.3.1.1 / 11.2.4.1 & Annex C normative
    vectors plus `SgmlDoc` round-trip/QuickCheck tests.

11. **Future DSSSL, HyTime, and SDIF roadmaps impose clear data-retention invariants *today* (`D10`).**
    Dropping `APPINFO`, `#NOTATION` data attributes, `SDATA` entity names,
    `omitted`/`included` flags, `CONCUR`/`LINK` tables, or the accessed entity
    inventory from `Sgml.document` would force breaking rewrites when building
    DSSSL groves, HyTime AFDR/FSIs, or ISO 9069 SDIF packagers later.
    *Resolution:* Retain all of those cleanly as lightweight immutable fields
    on `Sgml.document` / `Sgml.element` / `SgmlDtd.dtd` from day one, without
    pulling any DSSSL, HyTime, or SDIF runtime logic into `lib/sgml`.

12. **SML '97 `eqtype`, abstract config, and atomic persistence (`D1`, `D5`, `D9`).**
    - `SgmlConfig.config`, `SgmlDecl.decl`, `SgmlCatalog.catalog`, and
      `SgmlDtd.dtd` are abstract types with functional `with*` modifiers and
      accessors so future extensions never break callers.
    - No `withtype` inside any signature; pure 7-bit ASCII across all files;
      `SgmlPos.span`, `SgmlStream.event`, and `Sgml.node` are clean SML '97
      immutable ADTs with deterministic `equal`.
    - `Sgml.writeFile`, `SgmlDoc.writeFile`, and `SgmlDoc.updateFile` persist
      atomically via sibling temp file + `Posix.IO.fsync` + `OS.FileSys.rename`.

---

## Where We Are: Rune Platform Inventory & Pre-Installed SGML Oracles

### Existing Rune libraries reused (zero modifications required)

| Rune Library | Used in `lib/sgml` For |
|---|---|
| [lib/collections](../../../lib/collections/README.md) | `StringMap`, `IntMap`, `CharBuf`, `DynArray`, `ListSort` (symbol tables, DFA transitions, catalog indices, attribute maps) |
| [lib/unicode](../../../lib/unicode/README.md) | `Utf8` strict scalar decoding/encoding/validation, `Ascii` predicates, case folding for `NAMECASE` |
| [lib/encoding](../../../lib/encoding/README.md) | Streaming & whole-buffer `Encoding.sniffBom`, `decodeChunk`, `decodeBytes`, `encodeString` (UTF-8, UTF-16BE/LE, UTF-32BE/LE, US-ASCII, ISO-8859-1, ISO-8859-15, Windows-1252) |
| [lib/uri](../../../lib/uri/README.md) | RFC 3986 / 3987 URI/IRI parsing and relative `SYSTEM` / catalog `BASE` resolution |
| [lib/entities](../../../lib/entities/README.md) | Offline W3C/ISO 8879 named entity lookup (2,237 entities across `IsoLat1`..`IsoAmsR` + `HtmlMathMl`) for offline SDATA-to-Unicode mapping & catalog fallback |
| [lib/pretty](../../../lib/pretty/README.md) | Syntax-role-annotated Wadler-Lindig `role Pretty.doc` (`Sgml.toDoc`, `Sgml.pretty`, `SgmlDecl.toDoc`) |
| [lib/xml](../../../lib/xml/README.md) | Bidirectional `Sgml.toXml` / `Sgml.fromXml` bridge (`Xml.document`, `Xml.element`) and WebSGML/XML differential verification |
| [lib/basis](../../../lib/basis/README.md) | 63-bit immediate `int` offsets, `BinIO`/`TextIO`, `Posix.IO.fsync`, `OS.FileSys.rename` |

*(Future roadmap synergy: `lib/sdif` will combine `lib/sgml` + `lib/asn1`;
`lib/dsssl` will combine `lib/sgml` + `lib/language/scheme` + `lib/font`/
`lib/draw`/`lib/pdf`; `lib/hytime` will combine `lib/sgml` + `lib/uri` +
`lib/calendar`.)*

### Verified pre-installed host SGML reference implementations & real-world corpora

Audit of the current Linux host confirms a complete, gold-standard SGML
reference stack and real-world DTD/document corpora are **already pre-installed**
with zero extra packages required:

| Oracle / Corpus | Host Path / Version | Role in `lib/sgml` Verification |
|---|---|---|
| **OpenSP `onsgmls` 1.5.2** | `/usr/bin/onsgmls` | Primary live differential oracle: **ESIS** output AND **ISO/IEC 13673 RAST** (`-t FILE`) byte-for-byte comparison, plus `-a` (`CONCUR`/`LINK`), `-c` (TR 9401 catalogs), `-p` (prolog-only), and strict validity verdicts |
| **OpenSP `osgmlnorm` 1.5.2** | `/usr/bin/osgmlnorm` | Live differential oracle for normalized SGML emission (`Sgml.toString` expanding `OMITTAG`/`SHORTTAG`/`SHORTREF`) |
| **OpenSP `osx` 1.5.2** | `/usr/bin/osx` | Live differential oracle for SGML-to-XML conversion (`Sgml.toXml` cross-checked via `lib/xml`) |
| **OpenSP `ospam` 1.5.2** | `/usr/bin/ospam` | Reference markup stream editor for comparing lossless source preservation against `SgmlDoc` |
| **DocBook SGML 2.4.1 - 4.5** | `/usr/share/sgml/docbook/dtd/4.5/` (`docbook.dcl`, `docbook.dtd`, 247 KiB `dbpoolx.mod`, CALS tables) | Real-world large-scale SGML DTD compilation, validation, ESIS/RAST parity, and surgical `SgmlDoc` update goldens |
| **W3C HTML 2.0 / 3.2 / 4.0 / 4.01 & ISO/IEC 15445** | `/usr/share/sgml/html/dtd/` (`HTML4.decl`, `4.01/{strict,loose,frameset}.dtd`, `iso-15445/15445.{dcl,dtd}`) | Real-world `OMITTAG`/`SHORTTAG`/HTML SGML conformance and minimal-diff editing goldens |
| **ISO 8879:1986 & ISO 9573-13:1991 Entities** | `/usr/share/sgml/entities/sgml-iso-entities-8879.1986/` (19 `.ent` files + catalog) | Real-world `SDATA` entity set parsing, TR 9401 catalog resolution, and `lib/entities` Unicode mapping |
| **Reference Declarations & OpenJade DSSSL DTDs** | `/usr/share/sgml/declaration/{sgml,opensp-implied,xml}.dcl`, `/usr/share/sgml/OpenJade/*.dtd`, `/etc/sgml/catalog` | Real-world SGML declarations (ISO 8879, TC1 Annex J, TC2 Annex L.2 `xml.dcl`), supercatalog chaining, and `/usr/share/doc/opensp/*.htm` real documents |
| **External Conformance Corpora (`sgmlconf`)** | OpenSP upstream `tests/`, W3C `w3c/markup-validator` SGML tests, W3C `xmlconf` (`xmlts20130923`) via `xml.dcl`, ISO 8879/NIST vectors (incl. `DATATAG`) | Comprehensive conformance coverage with `--no-oracle` deterministic offline fallback |

---

## What the Specifications Say: Full ISO 8879 Semantics & Algorithms

### Specification Revision Coverage Matrix

| Standard / Amendment | Normative Additions Covered in `lib/sgml` |
|---|---|
| **ISO 8879:1986** | Complete core grammar: document & syntax character sets (`CHARSET`, `SYNTAX`), `CAPACITY`, `SCOPE` (`DOCUMENT`/`INSTANCE`), `APPINFO`, `RS`/`RE` (Clause 7.6.1), `DOCTYPE`, `ELEMENT` (`,`, `\|`, `&`, `?`, `*`, `+`, `+(...)`, `-(...)`, `EMPTY`, `ANY`, `CDATA`, `RCDATA`, `#PCDATA`), `ATTLIST` (all 15 declared types, all 6 defaults incl. `#CURRENT`/`#CONREF`, `#NOTATION` data attrs), `ENTITY` (general/parameter, internal/external, `CDATA`/`SDATA`/`PI`/`STARTTAG`/`ENDTAG`/`MS`/`MD`/`NDATA`/`SUBDOC`, `#DEFAULT`), `NOTATION`, `SHORTREF`/`USEMAP`, marked sections (`INCLUDE`/`IGNORE`/`CDATA`/`RCDATA`/`TEMP`), multi-comment declarations, and all 11 optional `FEATURES` (`DATATAG`, `OMITTAG`, `RANK`, `SHORTTAG`, `SIMPLE`, `IMPLICIT`, `EXPLICIT`, `CONCUR`, `SUBDOC`, `FORMAL`) |
| **ISO 8879:1986 / Amd.1:1988** | Refined `RS`/`RE` rules, `CDATA`/`RCDATA` end-tag recognition (`ETAGO` + name-start / `</>` / `NET`), `#CURRENT` & `#CONREF` semantics, bracketed internal entity rules, `SHORTREF`/`DATATAG` fixes, and FPI corrections |
| **ISO 8879:1986 / Cor.1:1996 (TC1)** | **Annex J (Extended Naming Rules):** character-number ranges in `NAMESTRT`, `NAMECHAR`, `UCNMSTRT`, `LCNMSTRT`, `UCNMCHAR`, `LCNMCHAR`, enabling full ISO/IEC 10646 (Unicode) names |
| **ISO 8879:1986 / Cor.2:1999 (TC2)** | **Annex K (WebSGML Adaptations) & Annex L:** `"ISO 8879:1986 (WWW)"`, `HCRO`, `NESTC`, `CAPACITY NONE`, `QUANTITY NONE`, syntax `ENTITIES`, granular `SHORTTAG` (`STARTTAG`/`ENDTAG`/`ATTRIB`, `NETENABL IMMEDNET`), `EMPTYNRM`, `IMPLYDEF` (`DOCTYPE`/`ELEMENT`/`ATTLIST`/`ENTITY`/`NOTATION`), `KEEPRSRE`, `VALIDITY TYPE\|NOASSERT`, `ENTITIES REF/INTEGRAL`, `URN`, `SEEALSO`, `#ALL`/`#IMPLICIT` attlists, `DATA` notation attributes, multiple merged `ATTLIST` declarations |
| **OASIS TR 9401:1997** | Full SGML Open Catalogs (`PUBLIC`, `SYSTEM`, `ENTITY`, `DOCTYPE`, `LINKTYPE`, `NOTATION`, `SGMLDECL`, `DTDDECL`, `DOCUMENT`, `CATALOG`, `DELEGATE`, `BASE`, `OVERRIDE`) |
| **ISO/IEC 13673:2000** | RAST (Reference Application for SGML Testing) canonical test output (`Sgml.toRast`) matching `onsgmls -t` |

### Key Core Algorithms Pinned Down Precisely

1. **ISO 8879 Clause 7.6.1 `RS`/`RE` Record-Boundary State Machine (`sgml_parser.sml`):**
   - Physical lines entering an entity are normalized into logical records:
     `\r\n`, `\n`, and `\r` end a record (`RE`) and implicitly begin the next
     record (`RS`). (`RS` is ignored in data; only `RE` can ever become data
     `\n`.)
   - Unless TC2 `KEEPRSRE YES` is active, each open element frame carries:
     - `seenDataOrChild : bool` (whether any character data, `SDATA`,
       character reference, or proper sub-element has occurred in this element,
       excluding comments, PIs, ignored marked sections, `USEMAP`, `USELINK`,
       and inclusions);
     - `pendingRe : bool` (an `RE` was seen after content and is deferred until
       we see whether the next significant event is an end-tag or more content);
     - `afterStartTag : bool` (true immediately after opening the start-tag
       until a non-markup token or `RE` arrives).
   - Rules executed deterministically:
     1. In `afterStartTag`: an `RE` (even after intervening comments/PIs/
        ignored MSs/inclusions) is **ignored** and clears `afterStartTag`.
     2. Outside `afterStartTag`: if `RE` occurs on a line containing *only*
        markup (comments, PIs, inclusions, empty tags) and no data/proper
        child on that record, it is **ignored**; otherwise it sets
        `pendingRe := true` (flushing any earlier `pendingRe` as a `\n` data
        character).
     3. Before any data character, `SDATA`, or proper child start-tag: if
        `pendingRe = true`, flush `\n` first, clear `pendingRe`, and set
        `seenDataOrChild := true`.
     4. On element end-tag (explicit or omitted): **discard** `pendingRe`
        (an `RE` immediately preceding an end-tag is ignored per Clause 7.6.1).
     5. In `CDATA` / `RCDATA` declared content, the same first-`RE` and
        last-`RE` rules apply per ISO 8879 Clause 7.6.1.
     6. Numeric character references to `RE` (`&#13;` / `&#RE;`) are **data**
        (never ignored as record boundaries!).

2. **Extended Glushkov + Factorized `&` (AND-Connector) Content-Model Automaton (`sgml_model.sml`):**
   - Pure `,` / `|` / `?` / `*` / `+` subtrees compile directly to
     1-unambiguous Glushkov DFAs (identical in spirit to `lib/xml/xml_dtd.sml`,
     checking ISO 8879 Clause 11.2.4.3 unambiguity: no two distinct numbered
     leaf positions reachable in the same `firstpos` or `followpos` may share
     the same token label!).
   - An **`AndCp [p1, ..., pk]`** node is NOT naively expanded into $2^k$
     global states when `k` is large; instead it is represented as a factorized
     AND-frame `(visitedMask : word vector, activeBranch : (int * subState) option)`:
     - Unambiguity requires that `firstpos(pi)` and `firstpos(pj)` are pairwise
       disjoint across all branches `i <> j` of the AND-group, and if any
       branch is nullable or repeatable, its `followpos` cannot collide with
       any other branch's `firstpos`.
     - Entering a branch `i` transitions into `pi`'s Glushkov state; when `pi`
       reaches an accepting state and the next token matches an unvisited
       branch `j`, branch `i` completes (setting bit `i` in `visitedMask`) and
       branch `j` begins. The AND-group is accepting iff every non-optional
       branch is in `visitedMask` (and any active branch is accepting).
     - Total compile-time states stay linear in the size of the DTD (`O(|model|)`
       instead of $O(2^k)$!), eliminating exponential AND-model bombs while
       preserving exact ISO 8879 validation and `OMITTAG` lookahead!
   - **Inclusions `+(x|y)` & Exclusions `-(u|v)`:**
     - Each open element stack frame inherits `inclusions = union(parent.inclusions, decl.inclusions)`
       and `exclusions = union(parent.exclusions, decl.exclusions)`.
     - Before testing a child `gi` against the current content-model state:
       1. If `gi` is in `exclusions`, **reject** immediately (exclusions beat
          everything, including inclusions and explicit content-model tokens!).
       2. Try advancing the current content-model state with `gi` first.
       3. If the content model cannot accept `gi`, check if `gi` is in
          `inclusions` (and current declared content is a model spec, not
          `EMPTY`/`CDATA`/`RCDATA`): if so, open `gi` with `included = true`
          *without* advancing the parent's content-model state!

3. **Cycle-Guarded `OMITTAG` Start-Tag & End-Tag Inference (`sgml_model.sml`, `sgml_parser.sml`):**
   - **Start-tag omission:** Given incoming token `tok` (either `#PCDATA` or
     start-tag `gi`) not directly accepted by the current content-model state
     `s`, examine the set of element types `E` directly transitionable from `s`:
     - Per ISO 8879 Clause 7.3.1, an omitted start-tag `e` may be inferred ONLY
       when `e` is **contextually required** (every non-empty path from `s`
       must pass through `e`, i.e., `E = {e}` is a singleton and `s` is not
       currently accepting -- or `s` requires `e` before accepting), `e`'s
       `startMin = OmissibleTag`, `e` has no `#REQUIRED` attributes, and `e`
       is not excluded.
     - Recurse (bounded by `maxElementDepth` and a visited-GI cycle set!) so
       multi-level omissions like `HTML` -> `HEAD` -> `BODY` resolve cleanly.
   - **End-tag omission:** When `tok` (data, start-tag `gi`, or enclosing
     end-tag `</parent>`) cannot be accepted in the current element `cur` (nor
     via start-tag omission):
     - If `cur`'s content model is currently accepting AND `cur.endMin =
       OmissibleTag`, emit `EndElement {gi = cur.gi, omitted = true}`, pop
       `cur`, and retry `tok` against the parent frame!

4. **OASIS TR 9401:1997 Catalog Resolution Order (`sgml_catalog.sml`):**
   - Catalog files support `-- ... --` comments, quoted (`"..."`, `'...'`) and
     unquoted tokens, `BASE`, `OVERRIDE YES|NO`, `CATALOG` (chained depth-first
     with cycle detection capped by `maxCatalogDepth`), and `DELEGATE prefix
     sysid` (longest matching prefix delegation).
   - Resolution order for an external identifier `(publicIdOpt, systemIdOpt)`:
     1. If `systemIdOpt = SOME sys`, check `SYSTEM` entries first (independent
        of `OVERRIDE`).
     2. If `publicIdOpt = SOME pub` (normalized by collapsing runs of ASCII
        whitespace and trimming per TR 9401 Clause 5.1): check `PUBLIC` entries
        (honoring `OVERRIDE YES` when `systemIdOpt = SOME _` is present; always
        matching when `systemIdOpt = NONE`), then longest-prefix `DELEGATE`.
     3. For `ENTITY`/`DOCTYPE`/`LINKTYPE`/`NOTATION`/`SGMLDECL`/`DTDDECL`/
        `DOCUMENT`, match the corresponding directive under active `OVERRIDE`.
     4. Resolve relative storage object identifiers against active `BASE` (or
        the catalog file's directory URI) via `lib/uri`.

5. **OpenSP ESIS & ISO/IEC 13673 RAST Wire Formats (`sgml_esis.sml`, `sgml_rast.sml`):**
   - **ESIS** (matching `onsgmls` `/usr/share/doc/opensp/sgmlsout.htm`):
     - `Aname IMPLIED | CDATA val | TOKEN toks | NOTATION n | ENTITY ents`
     - `(GI` / `)GI`, `-data` (with `\\`, `\n`, `\|sdata\|`, `\#dec;` escapes),
       `?pi`, `&extdata`, `Nnot`, `Eent ...`, `Ssubdoc`, `{subdoc` / `}subdoc`,
       and trailing `C` (conforming document marker).
   - **ISO/IEC 13673 RAST** (matching `onsgmls -t`):
     - `[GI]` / `[/GI]` (with `[GI\nattr=...\n]` sorted attribute lines and
       `#IMPLIED`), `|data|` lines, `#SDATA-LEN`/`#SDATA-TEXT`, `#PI-LEN`/
       `#PI-TEXT`, `#SUBDOC-START`/`#SUBDOC-END`, `#LINK-SET-INFO`, `#ERROR`
       on invalid documents, and `#CONFORMING` / `#GOVERNING` markers.

6. **Lossless Dual Physical/Logical CST & Entity-Boundary Safety (`sgml_cst.sml`, `sgml_doc.sml`):**
   - While parsing the primary document entity, `sgml_cst.sml` records a
     physical token/span tree covering every byte `[0, String.size source)`:
     - Prolog items (`<!SGML ...>`, `<!DOCTYPE ... [ ... ]>` with individual
       internal `<!ENTITY>` spans, comments, PIs, whitespace),
     - Element spans (`startTagSpan` with per-attribute `(nameSpan, eqSpan,
       valueSpan, quoteStyle, minimized)` or `OmittedStart`, child CST nodes,
       `endTagSpan` with `ExplicitEnd | EmptyEnd | NetEnd | OmittedEnd`),
     - Unexpanded general entity reference spans (`&name;`) and `SHORTREF`
       spans, marked section spans (`statusKeywordSpan` + `bodySpan`), comments,
       PIs, and raw text spans.
   - Untouched nodes stay `Clean (startOff, endOff)` byte slices into `source`,
     giving exact zero-edit identity `toString (parseWith cfg s) = s` and
     `toBytes (parseBytes cfg b) = b` (preserving `Encoding.scheme`, BOM, and
     line endings).
   - Every CST node carries `origin : FromPrimary | FromEntity of string`.
     Attempting to mutate a node with `FromEntity name` raises
     `SgmlPos.SgmlError` (`EntityBoundary`) by default, or expands the
     enclosing reference inline when `expandEntityOnEdit = true`.

### Forward-Compatibility Contract for Future Roadmaps

| Future Standard | How `lib/sgml` Prepares for It (Without Baking It In) |
|---|---|
| **DSSSL (ISO/IEC 10179:1996)** | `Sgml.document` + `SgmlDtd.dtd` expose every class/property of the SGML Property Set (`baseabs`, `prlgabs0`, `prlgabs1`, `instabs`, `subdcabs`, `linkabs`): `decl`, `appinfo`, `dtd`, `notations`, `entities`, `shortrefMaps`, `linktypes`, `omitted`/`included`/`specified`/`attrType` flags, distinct `Sdata` nodes, `Subdoc` nodes, and $O(1)$ Huet zipper `SgmlCursor` ready to back DSSSL groves over `lib/language/scheme` |
| **HyTime (ISO/IEC 10744:1997)** | Preserves `APPINFO`, verbatim `PI`s (`<?IS10744:arch ...?>`), `NOTATION` declarations, and `#NOTATION` data attributes for AFDR (Annex A.3) architectural-form projection; isolates external entity fetching behind an FSI-ready `SgmlConfig.resolver` (Annex A.6); supports `#id` (`nameloc`) and 1-based integer `treeloc` paths in `SgmlPath` |
| **SDIF (ISO 9069:1988)** | Records complete entity-access inventory (`document.entityInventory`: document entity, external DTD/LPD/entity/subdoc entries with FPI, system ID, encoding, entity kind, notation, and data attributes) and accepts in-memory entity maps (`SgmlConfig.InMemory`), letting a future `lib/sdif` package/unpack ISO 9069 ASN.1 BER streams directly over Rune's existing **`lib/asn1`** |

---

## Decisions (`D1`-`D13`)

| ID | Topic | Recommendation | Rationale |
|---|---|---|---|
| **D1** | Target policy & library placement | `lib/sgml` (`Area: XML and Web`), **Rune-only** (`RuneOnly`), zero modifications to existing libraries, host `.plan` files, or `libhosts.sml`. | Matches `lib/yaml`, `lib/toml`, `lib/markdown`, `lib/asn1`, and `lib/ini`; reuses `collections`, `unicode`, `encoding`, `uri`, `entities`, `pretty`, `xml` cleanly. |
| **D2** | ISO 8879 revision & feature scope | Full ISO 8879:1986 + Amd 1 + TC1 (Annex J) + TC2 (Annex K WebSGML), including **all 11 optional features** (`DATATAG`, `OMITTAG`, `RANK`, `SHORTTAG`, `SIMPLE`, `IMPLICIT`, `EXPLICIT`, `CONCUR`, `SUBDOC`, `FORMAL`) + core `SHORTREF`/`USEMAP`. | Satisfies full-SGML conformance completely with zero silently unimplemented features. |
| **D3** | Character set & concrete syntax model | Internal Unicode scalar values (`int` / UTF-8) with explicit `CHARSET` `DESCSET` character-number mapping tables, `SHUNCHAR`/`UNUSED` validation, and table-driven delimiter/function/naming lexer with fast paths for Reference & WebSGML syntaxes. | Handles arbitrary ISO 8879 concrete syntaxes (incl. ISO 646, ISO 8859-1, ISO 10646 UCS-4) cleanly over `lib/encoding` and `lib/unicode`. |
| **D4** | Content-model & OMITTAG engine | Extended 1-unambiguous Glushkov + factorized `&` (AND-connector) automaton with inherited `+(...)` inclusions, `-(...)` exclusions, ISO 8879 Clause 11.2.4.3 unambiguity checking, bounded `maxDtdStates`, and cycle-guarded OMITTAG inference. | Prevents $2^k$ blowup on large AND groups while matching ISO 8879 & OpenSP validation and tag inference accurately. |
| **D5** | Configuration & XXE safety | Abstract `SgmlConfig.config` with composable `with*` modifiers, curated presets (`default`, `strictIso8879`, `webSgml`, `html4`, `docbook4`, `iso15445`, `xml10`), and **XXE-safe `Deny` external entity resolution by default**. | SML '97 forward-compatibility (matches `XmlConfig`/`IniConfig`/`Asn1Config`) and secure-by-default entity handling. |
| **D6** | Catalogs & ISO entity sets | Dedicated `SgmlCatalog` implementing full OASIS TR 9401:1997 + ISO 8879 FPI validation + optional offline `lib/entities` bridge for ISO 8879 `SDATA` sets. | Required for real-world DocBook 4.5, HTML 4.01, ISO-15445, and OpenSP corpora without duplicating Rune's `lib/entities` tables. |
| **D7** | Streaming architecture | `SgmlStream` providing $O(\text{depth} + \text{DTD})$ pull reader, pure 1-byte-chunk-invariant incremental push decoder, ESIS-complete + optional lexical boundary events, and symmetric syntax-aware writer. | Matches `XmlStream`/`YamlStream`/`TomlStream`/`JsonStream`/`IniStream`/`Asn1Stream` and proves > 256 MiB streaming in 16 MiB heap. |
| **D8** | Tree ADT, ESIS/RAST/XML bridges & builders | Pure immutable grove-ready `Sgml.document`, normalized writer (`osgmlnorm`-style), mixed-content-safe `lib/pretty`, exact OpenSP `toEsis`/`parseEsis`, exact ISO/IEC 13673 `toRast`, bidirectional `lib/xml` (`toXml`/`fromXml`), and validating `SgmlBuild`. | Enables direct byte-for-byte RAST/ESIS oracle verification, seamless interop with Rune's XML/XPath/XSLT stack, and safe SML '97 document authoring. |
| **D9** | Lossless CST updating & Huet zipper | `SgmlPath` (`#id`, `/gi[n]/@attr`, `^(dtd)/...`, `treeloc`), dual physical/logical byte-span CST `SgmlDoc` (verbatim zero-edit `toString` & `toBytes`, surgical edits incl. marked sections & internal DTD entities, explicit `EntityBoundary` safety, atomic `writeFile`/`updateFile`), and pure Huet zipper `SgmlCursor`. | Delivers true minimal-diff updating of real DocBook/HTML/SGML files without destroying comments, entities, marked sections, or minimization style. |
| **D10** | DSSSL / HyTime / SDIF readiness | Retain SGML Property Set fields, `APPINFO`/`PI`/`#NOTATION` data attrs, FSI-ready resolver, `treeloc` paths, and `entityInventory` in `lib/sgml`; defer DSSSL, HyTime, and SDIF engines to their own future roadmaps. | Keeps `lib/sgml` focused while guaranteeing zero breaking rewrites for `lib/dsssl`, `lib/hytime`, and `lib/sdif`. |
| **D11** | Adversarial security & memory bounds | Default DoS caps (`maxElementDepth`, `maxEntityDepth`, `maxEntityExpansions`, `maxExpandedBytes`, `maxDtdStates`, `maxSubdocDepth`, `maxConcurInstances`, `maxTokenBytes`, `maxCatalogDepth`) proved in 16 MiB fixed-heap `sgml/@bomb-bound` and `sgml/@stream-bound`. | Matches Rune's 16 MiB security proof standard across `yaml`, `toml`, `markdown`, `json`, `asn1`, and `ini`. |
| **D12** | Conformance & live oracle harness | `bin/rune-external sgmlconf` running live OpenSP 1.5.2 (`onsgmls` ESIS & RAST `-t`, `osgmlnorm`, `osx`, `ospam`), real-world system DTDs (DocBook 4.5, HTML 4.01/3.2/2.0, ISO-15445, OpenJade), OpenSP upstream `tests/`, W3C Markup Validator SGML suite, W3C `xmlconf` under `xml.dcl`, ISO 8879 `DATATAG` vectors, and offline `--no-oracle` mode. | Verifies both full ISO 8879 conformance and practical real-world SGML compatibility against the industry gold-standard parser. |
| **D13** | Module decomposition & roadmap path | 11 sealed public modules (`SgmlPos`, `SgmlDecl`, `SgmlCatalog`, `SgmlConfig`, `SgmlDtd`, `SgmlStream`, `Sgml`, `SgmlBuild`, `SgmlPath`, `SgmlDoc`, `SgmlCursor`) + unexported internal helpers in `lib/sgml/library.build`; 15 milestones (`M0`-`M14`); roadmap at `docs/plans/lib/sgml.md`. | Clean demand-loaded layering with concise, well-documented SML '97 signatures matching Rune's conventions. |

---

## Architecture & Module Layout (`lib/sgml/library.build`)

```sml
(* The SGML library (docs/plans/lib/sgml.md): full ISO 8879:1986 + Amendment 1
   + TC1 (Annex J) + TC2 (Annex K WebSGML) streaming, validation, OASIS TR 9401
   catalogs, grove-ready ADT, ESIS/RAST/XML/Pretty bridges, validating builders,
   structural paths, lossless minimal-diff CST updating, and pure Huet zipper. *)
requires collections unicode encoding uri entities pretty xml end
exports (structure SgmlPos, signature SGML_POS,
         structure SgmlDecl, signature SGML_DECL,
         structure SgmlCatalog, signature SGML_CATALOG,
         structure SgmlConfig, signature SGML_CONFIG,
         structure SgmlDtd, signature SGML_DTD,
         structure SgmlStream, signature SGML_STREAM,
         structure Sgml, signature SGML,
         structure SgmlBuild, signature SGML_BUILD,
         structure SgmlPath, signature SGML_PATH,
         structure SgmlDoc, signature SGML_DOC,
         structure SgmlCursor, signature SGML_CURSOR)
annotate "demand" in
  sgml_pos_sig.sml
  sgml_pos.sml
  sgml_decl_sig.sml
  sgml_decl.sml
  sgml_catalog_sig.sml
  sgml_catalog.sml
  sgml_config_sig.sml
  sgml_config.sml
  sgml_input.sml
  sgml_lexer.sml
  sgml_model.sml
  sgml_dtd_parse.sml
  sgml_dtd_sig.sml
  sgml_dtd.sml
  sgml_features.sml
  sgml_parser.sml
  sgml_stream_sig.sml
  sgml_stream.sml
  sgml_esis.sml
  sgml_rast.sml
  sgml_xml.sml
  sgml_emit.sml
  sgml_sig.sml
  sgml.sml
  sgml_build_sig.sml
  sgml_build.sml
  sgml_path_sig.sml
  sgml_path.sml
  sgml_cst.sml
  sgml_doc_sig.sml
  sgml_doc.sml
  sgml_cursor_sig.sml
  sgml_cursor.sml
end
```

---

## Complete Public SML '97 Signatures (11 Sealed Modules)

*(Pure 7-bit ASCII Standard ML '97; zero `withtype` inside signatures; every
member documented per `docs/doc-comments.md`; every structure sealed with `:>`
in `lib/sgml/`.)*

### 1. `SGML_POS` (`lib/sgml/sgml_pos_sig.sml`)

```sml
(* Source positions, spans, and structured diagnostics for ISO 8879 SGML.

   Byte offsets use Rune's 63-bit `int` so streaming multi-gigabyte SGML
   documents works without overflow or heap allocation. Line and column
   numbers are 1-based, with columns counted in Unicode scalar values.

   Area: XML and Web *)
signature SGML_POS =
sig
  (* A point in an SGML input stream: 0-based byte offset and 1-based line
     and column. *)
  type pos = {byteOffset : int, line : int, column : int}

  (* A source range between `startPos` and `endPos`, optionally tagged with
     an entity or file name. *)
  type span = {source : string option, startPos : pos, endPos : pos}

  (* Classification of an SGML error. *)
  datatype error_category =
      Lexical
    | Syntax
    | Declaration
    | Dtd
    | Validity
    | Entity
    | Catalog
    | Link
    | Concur
    | Encoding
    | Limit
    | EntityBoundary
    | Serialization

  (* A structured SGML diagnostic carrying category, machine code, human
     message, source span, and active entity expansion stack. *)
  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    entityStack : string list
  }

  (* Raised by SGML parsers, validators, builders, CST updaters, and writers. *)
  exception SgmlError of error

  (* The initial position at byte offset 0, line 1, column 1. *)
  val start : pos

  (* `spanAt (source, p)` builds a zero-width span at `p`. *)
  val spanAt : string option * pos -> span

  (* `spanBetween (s1, s2)` builds the span from `#startPos s1` to `#endPos s2`. *)
  val spanBetween : span * span -> span

  (* `formatPos p` formats `p` as `"line:column"`. *)
  val formatPos : pos -> string

  (* `formatError e` formats `e` as a concise single-line diagnostic. *)
  val formatError : error -> string

  (* `formatErrorWithSource src e` formats `e` with a caret snippet from `src`. *)
  val formatErrorWithSource : string -> error -> string
end
```

### 2. `SGML_DECL` (`lib/sgml/sgml_decl_sig.sml`)

```sml
(* Complete ISO 8879:1986 + Amendment 1 + TC1 (Annex J) + TC2 (Annex K WebSGML)
   SGML Declaration representation, parser, serializer, and curated built-in
   declarations.

   Area: XML and Web *)
signature SGML_DECL =
sig
  (* Mapping target of a character range in a `CHARSET` or `SYNTAX` `DESCSET`. *)
  datatype desc_target =
      BaseChar of int
    | Unused
    | LiteralDesc of string

  (* A contiguous character-number range inside `DESCSET`. *)
  type desc_range = {
    first : int,
    count : int,
    target : desc_target
  }

  (* A `BASESET` public identifier paired with its `DESCSET` character ranges. *)
  type baseset_block = {
    publicId : string,
    ranges : desc_range list
  }

  (* A complete `CHARSET` character-set description. *)
  type charset = baseset_block list

  (* `CAPACITY` specification (classic `SGMLREF`/`PUBLIC` or TC2 `NONE`). *)
  datatype capacity =
      CapacityNone
    | CapacityPublic of string
    | CapacityTable of (string * int) list

  (* `SCOPE` of the declared concrete syntax (`DOCUMENT` or `INSTANCE`). *)
  datatype scope = ScopeDocument | ScopeInstance

  (* `SHUNCHAR` specification. *)
  datatype shunchar =
      ShuncharNone
    | ShuncharSpec of {controls : bool, chars : int list}

  (* Function-character classes declared in `SYNTAX FUNCTION`. *)
  datatype function_class =
      FunChar | MsiChar | MsoChar | MssChar | SepChar

  (* `SYNTAX FUNCTION` bindings (`RE`, `RS`, `SPACE`, plus custom classes). *)
  type function_set = {
    re : int,
    rs : int,
    space : int,
    extras : (string * function_class * int) list
  }

  (* Inclusive Unicode/character-number code range `(lo, hi)`. *)
  type code_range = int * int

  (* `SYNTAX NAMING` including TC1 Annex J Extended Naming Rules (`NAMESTRT`/
     `NAMECHAR` ranges) and `NAMECASE` folding policies. *)
  type naming = {
    lcnmstrt : int list,
    ucnmstrt : int list,
    lcnmchar : int list,
    ucnmchar : int list,
    namestrtRanges : code_range list,
    namecharRanges : code_range list,
    generalCaseFold : bool,
    entityCaseFold : bool
  }

  (* All ISO 8879 + TC2 general delimiter roles. *)
  datatype delim_role =
      AND | COM | CRO | DSC | DSO | DTGC | DTGO | ERO | ETAGO
    | GRPC | GRPO | HCRO | LIT | LITA | MDC | MDO | MINUS | MSC
    | NESTC | NET | OPT | OR | PERO | PIC | PIO | PLUS | REFC
    | REP | RNI | SEQ | STAGO | TAGC | VI

  (* `SYNTAX DELIM` general and short-reference delimiter table. *)
  type delim_set = {
    general : (delim_role * string) list,
    shortrefNone : bool,
    shortrefAdd : string list
  }

  (* `SYNTAX QUANTITY` limits (classic table or TC2 `NONE`). *)
  datatype quantity =
      QuantityNone
    | QuantityTable of (string * int) list

  (* Complete concrete `SYNTAX` specification. *)
  type syntax = {
    publicId : string option,
    shunchar : shunchar,
    charset : charset,
    functions : function_set,
    naming : naming,
    delims : delim_set,
    reservedNames : (string * string) list,
    quantity : quantity,
    switches : (int * int) list,
    syntaxEntities : (string * int) list
  }

  (* TC2 Annex K `SHORTTAG STARTTAG NETENABL` setting. *)
  datatype netenabl = NetNone | NetImmed | NetAll

  (* TC2 Annex K `IMPLYDEF ELEMENT` setting. *)
  datatype imply_element = ImplyElemNo | ImplyElemYes | ImplyElemAnyOther

  (* TC2 Annex K `OTHER VALIDITY` setting. *)
  datatype validity_mode = ValidityType | ValidityNoAssert

  (* TC2 Annex K `OTHER ENTITIES REF` setting. *)
  datatype ent_ref_mode = EntRefAny | EntRefInternal | EntRefNone

  (* Granular `SHORTTAG` feature flags (subsuming classic `SHORTTAG YES|NO`). *)
  type shorttag_spec = {
    startEmpty : bool,
    startUnclosed : bool,
    startNetenabl : netenabl,
    endEmpty : bool,
    endUnclosed : bool,
    attrDefault : bool,
    attrOmitName : bool,
    attrValue : bool
  }

  (* TC2 Annex K `IMPLYDEF` flags for DTD-less / partial-DTD WebSGML. *)
  type implydef_spec = {
    attlist : bool,
    doctype : bool,
    element : imply_element,
    entity : bool,
    notation : bool
  }

  (* Complete `FEATURES` specification covering ISO 8879 + Amd 1 + TC2. *)
  type features = {
    datatag : bool,
    omittag : bool,
    rank : bool,
    shorttag : shorttag_spec,
    emptynrm : bool,
    implydef : implydef_spec,
    linkSimple : int option,
    linkImplicit : bool,
    linkExplicit : int option,
    concur : int option,
    subdoc : int option,
    formal : bool,
    urn : bool,
    keepRsRe : bool,
    validity : validity_mode,
    entitiesRef : ent_ref_mode,
    entitiesIntegral : bool
  }

  (* An immutable SGML Declaration (`<!SGML ...>`). *)
  type decl

  (* ISO 8879 Reference Concrete Syntax declaration (minimal features off). *)
  val reference : decl

  (* Basic SGML document declaration (`OMITTAG YES`, `SHORTTAG YES`). *)
  val basic : decl

  (* OpenSP implied SGML declaration (relaxed quantities, full Unicode data). *)
  val openspImplied : decl

  (* W3C HTML 4.01 SGML declaration (`HTML4.decl`). *)
  val html4 : decl

  (* OASIS DocBook 4.5 SGML declaration (`docbook.dcl`). *)
  val docbook4 : decl

  (* ISO/IEC 15445:2000 (ISO-HTML) SGML declaration (`15445.dcl`). *)
  val iso15445 : decl

  (* ISO 8879 TC2 Annex K WebSGML declaration with `IMPLYDEF` enabled. *)
  val webSgml : decl

  (* ISO 8879 TC2 Annex L.2 SGML declaration for XML 1.0 (`xml.dcl`). *)
  val xml10 : decl

  (* `parse s` parses an SGML declaration `<!SGML ...>` from `s`. *)
  val parse : string -> decl

  (* `toString d` serializes `d` as a conformant `<!SGML ...>` declaration. *)
  val toString : decl -> string

  (* `isoVersionOf d` returns the minimum literal version (e.g. `"ISO 8879:1986"`). *)
  val isoVersionOf : decl -> string

  (* `charsetOf d` returns the document `CHARSET` of `d`. *)
  val charsetOf : decl -> charset

  (* `capacityOf d` returns the `CAPACITY` set of `d`. *)
  val capacityOf : decl -> capacity

  (* `scopeOf d` returns the `SCOPE` (`ScopeDocument` or `ScopeInstance`). *)
  val scopeOf : decl -> scope

  (* `syntaxOf d` returns the declared concrete `SYNTAX` of `d`. *)
  val syntaxOf : decl -> syntax

  (* `featuresOf d` returns the enabled `FEATURES` of `d`. *)
  val featuresOf : decl -> features

  (* `appinfoOf d` returns the `APPINFO` string, or `NONE` for `APPINFO NONE`. *)
  val appinfoOf : decl -> string option

  (* `seeAlsoOf d` returns any TC2 `SEEALSO` public identifiers. *)
  val seeAlsoOf : decl -> string list

  (* `withFeatures f d` returns `d` with features replaced by `f`. *)
  val withFeatures : features -> decl -> decl

  (* `withSyntax s d` returns `d` with concrete syntax replaced by `s`. *)
  val withSyntax : syntax -> decl -> decl

  (* `withScope sc d` returns `d` with scope replaced by `sc`. *)
  val withScope : scope -> decl -> decl

  (* `withAppinfo a d` returns `d` with `APPINFO` replaced by `a`. *)
  val withAppinfo : string option -> decl -> decl

  (* `delimOf (syn, role)` returns the concrete delimiter string for `role`. *)
  val delimOf : syntax * delim_role -> string option

  (* `foldGeneralName syn s` applies `NAMECASE GENERAL` folding to `s`. *)
  val foldGeneralName : syntax -> string -> string

  (* `foldEntityName syn s` applies `NAMECASE ENTITY` folding to `s`. *)
  val foldEntityName : syntax -> string -> string

  (* `isNameStart (syn, cp)` tests whether code point `cp` is a name start char. *)
  val isNameStart : syntax * int -> bool

  (* `isNameChar (syn, cp)` tests whether code point `cp` is a name char. *)
  val isNameChar : syntax * int -> bool
end
```

### 3. `SGML_CATALOG` (`lib/sgml/sgml_catalog_sig.sml`)

```sml
(* OASIS TR 9401:1997 (SGML Open Catalog) parser and resolver, ISO 8879
   Clause 10.2.2 Formal Public Identifier (FPI) parser/validator, and offline
   ISO 8879 entity-set bridge over `lib/entities`.

   Area: XML and Web *)
signature SGML_CATALOG =
sig
  (* Owner identifier class of a Formal Public Identifier (ISO 8879 10.2.2). *)
  datatype owner_kind = IsoOwner | RegisteredOwner | UnregisteredOwner

  (* Parsed Formal Public Identifier components. *)
  type fpi = {
    ownerKind : owner_kind,
    ownerId : string,
    textClass : string,
    unavailable : bool,
    description : string,
    language : string,
    displayVersion : string option
  }

  (* `parseFpi s` validates and splits `s` per ISO 8879 Clause 10.2.2, or
     returns `NONE` if `s` is not a valid Formal Public Identifier. *)
  val parseFpi : string -> fpi option

  (* `normalizePublicId s` collapses ASCII whitespace runs and trims `s` per
     OASIS TR 9401 Clause 5.1. *)
  val normalizePublicId : string -> string

  (* `formatFpi f` formats `f` back into canonical FPI string form. *)
  val formatFpi : fpi -> string

  (* A single OASIS TR 9401:1997 catalog entry. *)
  datatype entry =
      Public of string * string
    | System of string * string
    | Entity of string * string
    | Doctype of string * string
    | Linktype of string * string
    | Notation of string * string
    | SgmlDecl of string
    | DtdDecl of string * string
    | Document of string
    | Catalog of string
    | Delegate of string * string
    | Base of string
    | Override of bool

  (* An immutable parsed SGML Open Catalog. *)
  type catalog

  (* The empty catalog with no entries. *)
  val empty : catalog

  (* `parse {baseUri} text` parses an OASIS TR 9401 catalog from `text`. *)
  val parse : {baseUri : string option} -> string -> catalog

  (* `parseFile path` reads and parses an OASIS TR 9401 catalog file (following
     nested `CATALOG` entries safely up to cycle/depth bounds). *)
  val parseFile : string -> catalog

  (* `merge cats` combines `cats` in search priority order. *)
  val merge : catalog list -> catalog

  (* `entries cat` lists the parsed entries of `cat` in document order. *)
  val entries : catalog -> entry list

  (* Kind of catalog query. *)
  datatype lookup_kind =
      LookupPublic of string
    | LookupSystem of string
    | LookupEntity of string
    | LookupDoctype of string
    | LookupLinktype of string
    | LookupNotation of string
    | LookupSgmlDecl
    | LookupDtdDecl of string
    | LookupDocument

  (* `resolve cat q` resolves `q` according to OASIS TR 9401 precedence,
     `OVERRIDE`, `BASE`, and `DELEGATE` rules. *)
  val resolve : catalog -> {
    publicId : string option,
    systemId : string option,
    kind : lookup_kind
  } -> string option

  (* `resolveIsoEntities pubId` matches an ISO 8879 / W3C character entity
     public identifier to an offline `lib/entities` set. *)
  val resolveIsoEntities : string -> Entities.set option
end
```

### 4. `SGML_CONFIG` (`lib/sgml/sgml_config_sig.sml`)

```sml
(* Abstract parser, validator, and entity-resolution configuration for `lib/sgml`.

   By default, external entity fetching is disabled (`Deny`) for XXE safety and
   configurable DoS limits guard entity expansion, nesting, and DFA compilation.

   Area: XML and Web *)
signature SGML_CONFIG =
sig
  (* Role of an entity being requested or recorded in an entity inventory. *)
  datatype entity_kind =
      DocumentEntity
    | DtdEntity
    | LpdEntity
    | GeneralEntity
    | ParameterEntity
    | SubdocEntity
    | DataEntity

  (* FSI-ready external entity request (ISO 8879 + future ISO/IEC 10744 A.6). *)
  type external_request = {
    kind : entity_kind,
    name : string option,
    publicId : string option,
    systemId : string option,
    baseUri : string option
  }

  (* Input payload returned by an external entity resolver. *)
  datatype external_input =
      Bytes of {
        bytes : Word8Vector.vector,
        encoding : Encoding.scheme option,
        systemId : string option
      }
    | Text of {
        text : string,
        systemId : string option
      }
    | Stream of {
        stream : BinIO.instream,
        close : bool,
        encoding : Encoding.scheme option,
        systemId : string option
      }

  (* External entity resolution policy. `Deny` is the XXE-safe default;
     `InMemory` directly supports isolated tests and future SDIF unpacking. *)
  datatype resolver =
      Deny
    | Catalog of {
        catalog : SgmlCatalog.catalog,
        allowFilesystem : bool,
        offlineIsoEntities : bool
      }
    | InMemory of {
        byPublic : (string * string) list,
        bySystem : (string * string) list,
        byEntity : (string * string) list
      }
    | Custom of external_request -> external_input option

  (* Resource caps preventing entity/AND-model/recursion DoS attacks. *)
  type limits = {
    maxElementDepth : int option,
    maxEntityDepth : int option,
    maxEntityExpansions : int option,
    maxExpandedBytes : int option,
    maxAttributes : int option,
    maxTokenBytes : int option,
    maxDtdStates : int option,
    maxSubdocDepth : int option,
    maxConcurInstances : int option,
    maxCatalogDepth : int option
  }

  (* Immutable parser and validator configuration. *)
  type config

  (* Default configuration (`openspImplied` declaration, `Deny` resolver,
     `defaultLimits`). *)
  val default : config

  (* Strict ISO 8879:1986 Reference Concrete Syntax preset with `CAPACITY`/
     `QUANTITY` checking enabled. *)
  val strictIso8879 : config

  (* ISO 8879 TC2 Annex K WebSGML preset (`IMPLYDEF` enabled). *)
  val webSgml : config

  (* W3C HTML 4.01 SGML preset (`SgmlDecl.html4`). *)
  val html4 : config

  (* OASIS DocBook 4.5 SGML preset (`SgmlDecl.docbook4`). *)
  val docbook4 : config

  (* ISO/IEC 15445:2000 (ISO-HTML) SGML preset (`SgmlDecl.iso15445`). *)
  val iso15445 : config

  (* XML 1.0 as a WebSGML profile (`SgmlDecl.xml10`). *)
  val xml10 : config

  (* Default bounded resource caps. *)
  val defaultLimits : limits

  (* All resource caps disabled (`NONE`), for trusted inputs only. *)
  val unlimited : limits

  (* `withDecl d cfg` sets the implied SGML declaration to `d`. *)
  val withDecl : SgmlDecl.decl -> config -> config

  (* `withAllowInlineDecl b cfg` allows or forbids an inline `<!SGML ...>`
     declaration at the start of the document entity (default `true`). *)
  val withAllowInlineDecl : bool -> config -> config

  (* `withResolver r cfg` sets the external entity resolver to `r`. *)
  val withResolver : resolver -> config -> config

  (* `withCatalog cat cfg` enables filesystem + offline ISO entity resolution
     through OASIS TR 9401 catalog `cat`. *)
  val withCatalog : SgmlCatalog.catalog -> config -> config

  (* `withBaseUri u cfg` sets the initial base URI for relative `SYSTEM` IDs. *)
  val withBaseUri : string option -> config -> config

  (* `withSourceName s cfg` sets the diagnostic label for the document entity. *)
  val withSourceName : string option -> config -> config

  (* `withEncoding e cfg` overrides input byte-stream encoding detection. *)
  val withEncoding : Encoding.scheme option -> config -> config

  (* `withActiveDoctypes names cfg` activates concurrent DTDs (`CONCUR`,
     mirroring `onsgmls -a`). *)
  val withActiveDoctypes : string list -> config -> config

  (* `withActiveLinktypes names cfg` activates Link Process Definitions
     (`LINK`, mirroring `onsgmls -a`). *)
  val withActiveLinktypes : string list -> config -> config

  (* `withIncludeEntities names cfg` predeclares parameter entities as
     `"INCLUDE"` (mirroring `onsgmls -i`). *)
  val withIncludeEntities : string list -> config -> config

  (* `withCheckCapacity b cfg` enables strict Clause 13.2 `CAPACITY` checking. *)
  val withCheckCapacity : bool -> config -> config

  (* `withCheckQuantity b cfg` enables strict `QUANTITY` enforcement. *)
  val withCheckQuantity : bool -> config -> config

  (* `withReportComments b cfg` controls comment event emission (default `true`). *)
  val withReportComments : bool -> config -> config

  (* `withReportPIs b cfg` controls PI event emission (default `true`). *)
  val withReportPIs : bool -> config -> config

  (* `withReportLexical b cfg` emits `EntityRefStart`/`End` and
     `MarkedSectionStart`/`End` events (default `false`). *)
  val withReportLexical : bool -> config -> config

  (* `withCoalesceText b cfg` coalesces adjacent character runs in `SgmlStream`. *)
  val withCoalesceText : bool -> config -> config

  (* `withLimits l cfg` sets DoS resource limits `l`. *)
  val withLimits : limits -> config -> config

  (* `declOf cfg` returns the implied SGML declaration of `cfg`. *)
  val declOf : config -> SgmlDecl.decl

  (* `resolverOf cfg` returns the external entity resolver of `cfg`. *)
  val resolverOf : config -> resolver

  (* `activeDoctypesOf cfg` returns active `CONCUR` doctype names. *)
  val activeDoctypesOf : config -> string list

  (* `activeLinktypesOf cfg` returns active `LINK` linktype names. *)
  val activeLinktypesOf : config -> string list

  (* `limitsOf cfg` returns the active resource limits of `cfg`. *)
  val limitsOf : config -> limits
end
```

### 5. `SGML_DTD` (`lib/sgml/sgml_dtd_sig.sml`)

```sml
(* Full ISO 8879 DTD & LPD representation: element content models (including
   AND `&`, inclusions `+(...)`, exclusions `-(...)`, RANK, DATATAG), all 15
   attribute types & 6 defaults (`#CURRENT`, `#CONREF`, `DATA`, `#NOTATION`),
   all entity kinds, notations, SHORTREF/USEMAP, and LINKTYPEs.

   Area: XML and Web *)
signature SGML_DTD =
sig
  (* All 15 ISO 8879 attribute declared values plus TC2 `DATA notation`. *)
  datatype attr_type =
      CData
    | Entity
    | Entities
    | Id
    | IdRef
    | IdRefs
    | Name
    | Names
    | Nmtoken
    | Nmtokens
    | Number
    | Numbers
    | Nutoken
    | Nutokens
    | NotationAttr of string list
    | NameTokenGroup of string list
    | DataNotation of string

  (* All 6 ISO 8879 attribute default-value specifications. *)
  datatype default_decl =
      Required
    | Implied
    | Current
    | ConRef
    | Default of string
    | Fixed of string

  (* A single attribute definition inside `<!ATTLIST ...>`. *)
  type attr_decl = {
    name : string,
    attrType : attr_type,
    default : default_decl
  }

  (* Start-tag or end-tag omission minimization flag (`-` vs `O`). *)
  datatype tag_min = RequiredTag | OmissibleTag

  (* A content-model particle, including SGML `&` (`AndCp`) and `DATATAG`. *)
  datatype content_particle =
      PcDataCp
    | NameCp of string
    | DataTagCp of {gi : string, templates : string list}
    | SeqCp of content_particle list
    | ChoiceCp of content_particle list
    | AndCp of content_particle list
    | OptCp of content_particle
    | StarCp of content_particle
    | PlusCp of content_particle

  (* Declared content or content model with inclusions & exclusions. *)
  datatype content_spec =
      EmptySpec
    | AnySpec
    | CDataSpec
    | RCDataSpec
    | ModelSpec of {
        model : content_particle,
        inclusions : string list,
        exclusions : string list
      }

  (* An `<!ELEMENT ...>` declaration (including optional `RANK` stem/suffix). *)
  type element_decl = {
    gi : string,
    rankStem : string option,
    rankSuffix : string option,
    startMin : tag_min,
    endMin : tag_min,
    content : content_spec
  }

  (* Kind of an internal general or parameter entity. *)
  datatype internal_entity_kind =
      GeneralText
    | CDataEntity
    | SDataEntity
    | PIEntity
    | StartTagEntity
    | EndTagEntity
    | MSEntity
    | MDEntity

  (* Kind of an external entity. *)
  datatype external_entity_kind =
      ParsedExternal
    | NDataExternal of string
    | CDataExternal of string
    | SDataExternal of string
    | SubdocExternal

  (* External identifier (`PUBLIC` and/or `SYSTEM`). *)
  type external_id = {
    publicId : string option,
    systemId : string option
  }

  (* Replacement value or external reference of an entity declaration. *)
  datatype entity_value =
      InternalEntity of {kind : internal_entity_kind, text : string}
    | ExternalEntity of {
        extId : external_id,
        kind : external_entity_kind,
        dataAttrs : (string * string) list
      }

  (* An `<!ENTITY ...>` declaration (including `#DEFAULT`). *)
  type entity_decl = {
    name : string,
    isParameter : bool,
    isDefault : bool,
    value : entity_value
  }

  (* A `<!NOTATION ...>` declaration together with any `#NOTATION` data attrs. *)
  type notation_decl = {
    name : string,
    publicId : string option,
    systemId : string option,
    dataAttrDecls : attr_decl list
  }

  (* A `<!SHORTREF ...>` delimiter-to-entity mapping table. *)
  type shortref_map = {
    name : string,
    mappings : (string * string) list
  }

  (* Link process kind (`SIMPLE`, `IMPLICIT`, or `EXPLICIT`). *)
  datatype link_kind =
      SimpleLink
    | ImplicitLink of {sourceDoctype : string}
    | ExplicitLink of {sourceDoctype : string, resultDoctype : string}

  (* A `<!LINK ...>` or `<!IDLINK ...>` rule. *)
  type link_rule = {
    sourceGi : string,
    resultGi : string option,
    linkAttrs : (string * string) list,
    postLinkSet : string option
  }

  (* A `<!LINKTYPE ...>` Link Process Definition (LPD). *)
  type linktype_decl = {
    name : string,
    kind : link_kind,
    linkSets : (string * link_rule list) list,
    idLinks : (string * link_rule list) list,
    attlists : (string * attr_decl list) list
  }

  (* Opaque compiled DTD holding Glushkov+AND DFAs, OMITTAG tables, entities,
     notations, shortref maps, and LPDs. *)
  type dtd

  (* The empty DTD containing no declarations. *)
  val empty : dtd

  (* `parseDtd cfg text` parses and compiles a standalone DTD subset from `text`. *)
  val parseDtd : SgmlConfig.config -> string -> dtd

  (* `doctypeName d` returns the declared document type name, if any. *)
  val doctypeName : dtd -> string option

  (* `elements d` lists every element declaration in `d`, ordered by GI. *)
  val elements : dtd -> element_decl list

  (* `lookupElement (d, gi)` looks up element declaration `gi` in `d`. *)
  val lookupElement : dtd * string -> element_decl option

  (* `attlistOf (d, gi)` returns the merged attribute declarations for `gi`
     (including `#ALL` and `#IMPLICIT` defaults where applicable). *)
  val attlistOf : dtd * string -> attr_decl list

  (* `generalEntities d` lists all general entities declared in `d`. *)
  val generalEntities : dtd -> entity_decl list

  (* `parameterEntities d` lists all parameter entities declared in `d`. *)
  val parameterEntities : dtd -> entity_decl list

  (* `defaultEntity d` returns the `#DEFAULT` entity declaration, if declared. *)
  val defaultEntity : dtd -> entity_decl option

  (* `notations d` lists all notations declared in `d`. *)
  val notations : dtd -> notation_decl list

  (* `shortrefMaps d` lists all `SHORTREF` maps declared in `d`. *)
  val shortrefMaps : dtd -> shortref_map list

  (* `useMapOf (d, gi)` returns the DTD-bound `USEMAP` name for element `gi`. *)
  val useMapOf : dtd * string -> string option

  (* `linktypes d` lists all `LINKTYPE` LPDs compiled with `d`. *)
  val linktypes : dtd -> linktype_decl list

  (* `capacityTotals d` returns ISO 8879 Clause 13.2 capacity point totals. *)
  val capacityTotals : dtd -> (string * int) list
end
```

### 6. `SGML_STREAM` (`lib/sgml/sgml_stream_sig.sml`)

```sml
(* Bounded-memory streaming ISO 8879 SGML pull reader, pure 1-byte-chunk-
   invariant push decoder, and syntax-aware streaming writer.

   Area: XML and Web *)
signature SGML_STREAM =
sig
  (* An attribute value reported on `StartElement`. *)
  type attr_value = {
    name : string,
    value : string,
    attrType : SgmlDtd.attr_type,
    specified : bool
  }

  (* Active status of an SGML marked section `<![ status [ ... ]]>`. *)
  datatype marked_section_status =
      MsInclude | MsIgnore | MsCData | MsRCData | MsTemp

  (* An SGML event emitted in depth-first document order. *)
  datatype event =
      SgmlDeclEvent of SgmlDecl.decl
    | Doctype of {
        name : string,
        publicId : string option,
        systemId : string option,
        dtd : SgmlDtd.dtd
      }
    | Linktype of SgmlDtd.linktype_decl
    | StartElement of {
        gi : string,
        concurDoctype : string option,
        attributes : attr_value list,
        linkAttributes : (string * attr_value list) list,
        omitted : bool,
        included : bool,
        empty : bool
      }
    | EndElement of {
        gi : string,
        concurDoctype : string option,
        omitted : bool
      }
    | Characters of {text : string, ignorable : bool}
    | Sdata of {entityName : string, text : string}
    | ExternalDataEntity of string
    | SubdocStart of string
    | SubdocEnd of string
    | PI of string
    | Comment of string
    | EntityRefStart of string
    | EntityRefEnd of string
    | MarkedSectionStart of marked_section_status
    | MarkedSectionEnd
    | UseMap of string option
    | UseLink of {linkSet : string option, linkType : string}

  (* Stateful bounded-memory pull reader over an SGML input source. *)
  type reader

  (* `fromString cfg s` opens a pull reader over UTF-8 string `s`. *)
  val fromString : SgmlConfig.config -> string -> reader

  (* `fromSubstring cfg ss` opens a pull reader over UTF-8 substring `ss`. *)
  val fromSubstring : SgmlConfig.config -> Substring.substring -> reader

  (* `fromBytes cfg bv` opens a pull reader over raw bytes `bv`. *)
  val fromBytes : SgmlConfig.config -> Word8Vector.vector -> reader

  (* `fromBinStream cfg ins` opens a bounded-memory pull reader over `ins`. *)
  val fromBinStream : SgmlConfig.config -> BinIO.instream -> reader

  (* `fromTextStream cfg ins` opens a bounded-memory pull reader over `ins`. *)
  val fromTextStream : SgmlConfig.config -> TextIO.instream -> reader

  (* `fromChunks cfg refill` opens a pull reader pulling byte slices from `refill`. *)
  val fromChunks : SgmlConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  (* `next r` returns the next `(event, span)` from `r`, or `NONE` at EOF. *)
  val next : reader -> (event * SgmlPos.span) option

  (* `fold f init r` folds `f (ev, span, acc)` over every event of `r`. *)
  val fold : (event * SgmlPos.span * 'a -> 'a) -> 'a -> reader -> 'a

  (* `app f r` applies `f (ev, span)` to every event of `r` in document order. *)
  val app : (event * SgmlPos.span -> unit) -> reader -> unit

  (* `toList r` materializes every remaining `(event, span)` of `r`. *)
  val toList : reader -> (event * SgmlPos.span) list

  (* Pure immutable 1-byte-chunk-invariant incremental push decoder. *)
  type push_decoder

  (* `pushDecoder cfg` creates an initial incremental push decoder. *)
  val pushDecoder : SgmlConfig.config -> push_decoder

  (* `feed (d, chunk)` advances `d` by raw byte slice `chunk`, returning all
     complete `(event, span)` pairs produced so far and the updated decoder. *)
  val feed : push_decoder * Word8VectorSlice.slice -> (event * SgmlPos.span) list * push_decoder

  (* `finishPush d` signals end of input and flushes any remaining events. *)
  val finishPush : push_decoder -> (event * SgmlPos.span) list

  (* Stateful streaming SGML writer honoring active concrete syntax delimiters. *)
  type writer

  (* Options controlling `SgmlStream.writer` output. *)
  type write_options = {
    decl : SgmlDecl.decl,
    writeDecl : bool,
    encoding : Encoding.scheme
  }

  (* Default writer options (`SgmlDecl.basic`, UTF-8, omit `<!SGML>`). *)
  val defaultWriteOptions : write_options

  (* `writerToSink opts emit` creates a streaming writer emitting UTF-8 chunks. *)
  val writerToSink : write_options -> (string -> unit) -> writer

  (* `writerToTextStream opts outs` creates a streaming writer to `outs`. *)
  val writerToTextStream : write_options -> TextIO.outstream -> writer

  (* `writerToBinStream opts outs` creates a streaming writer encoding bytes to `outs`. *)
  val writerToBinStream : write_options -> BinIO.outstream -> writer

  (* `writeEvent (w, ev)` validates and emits `ev` to `w`. *)
  val writeEvent : writer * event -> unit

  (* `finishWriter w` flushes buffered output and verifies balanced tags. *)
  val finishWriter : writer -> unit
end
```

### 7. `SGML` (`lib/sgml/sgml_sig.sml`)

```sml
(* Grove-ready ISO 8879 SGML ADT, normalized emission, Wadler-Lindig Pretty
   layout, OpenSP ESIS, ISO/IEC 13673 RAST, and bidirectional `lib/xml` bridge.

   Retains every SGML Property Set field needed by future DSSSL, HyTime, and
   SDIF roadmaps while staying pure, immutable, and cycle-free.

   Area: XML and Web *)
signature SGML =
sig
  (* An element attribute value with type and specification metadata. *)
  type attribute = SgmlStream.attr_value

  (* Element record parameterized by its child node type (SML '97 avoids
     `withtype` inside signatures). *)
  type 'node element_data = {
    gi : string,
    attributes : attribute list,
    linkAttributes : (string * attribute list) list,
    children : 'node list,
    omittedStart : bool,
    omittedEnd : bool,
    included : bool
  }

  (* An accessed entity recorded for future SDIF (ISO 9069) & FSI packaging. *)
  type entity_record = {
    name : string,
    kind : SgmlConfig.entity_kind,
    publicId : string option,
    systemId : string option,
    encoding : Encoding.scheme option,
    notation : string option,
    dataAttrs : (string * string) list
  }

  (* A comment or processing instruction in the prolog or epilog. *)
  datatype prolog_item =
      PrologComment of string
    | PrologPI of string

  (* A node in SGML element content, mutually recursive with `SUBDOC` documents. *)
  datatype node =
      Element of node element_data
    | Text of string
    | Sdata of {entityName : string, text : string}
    | ExternalData of string
    | Subdoc of {entityName : string, doc : document_rec}
    | Comment of string
    | PI of string

  (* A complete SGML document (or subdocument). *)
  and document_rec = DocumentRec of {
    decl : SgmlDecl.decl,
    encoding : Encoding.scheme option,
    baseUri : string option,
    prolog : prolog_item list,
    doctypeName : string option,
    publicId : string option,
    systemId : string option,
    dtd : SgmlDtd.dtd,
    root : node element_data,
    concur : (string * node element_data) list,
    epilog : prolog_item list,
    entityInventory : entity_record list
  }

  (* An SGML element node payload. *)
  type element = node element_data

  (* A parsed or constructed SGML document. *)
  type document = document_rec

  (* ---- Parsing ---- *)

  (* `parse s` parses UTF-8 SGML document `s` using `SgmlConfig.default`. *)
  val parse : string -> document

  (* `parseWith cfg s` parses UTF-8 SGML document `s` using `cfg`. *)
  val parseWith : SgmlConfig.config -> string -> document

  (* `parseBytes cfg bv` parses raw bytes `bv` using `cfg`. *)
  val parseBytes : SgmlConfig.config -> Word8Vector.vector -> document

  (* `parseBinStream cfg ins` parses an SGML document from binary stream `ins`. *)
  val parseBinStream : SgmlConfig.config -> BinIO.instream -> document

  (* `parseFile cfg path` reads and parses the SGML file at `path`. *)
  val parseFile : SgmlConfig.config -> string -> document

  (* ---- Inspection & equality ---- *)

  (* `declOf d` returns the active `SgmlDecl.decl` of `d`. *)
  val declOf : document -> SgmlDecl.decl

  (* `dtdOf d` returns the compiled governing `SgmlDtd.dtd` of `d`. *)
  val dtdOf : document -> SgmlDtd.dtd

  (* `rootOf d` returns the governing root element of `d`. *)
  val rootOf : document -> element

  (* `concurOf d` returns any concurrent (`CONCUR`) document instances. *)
  val concurOf : document -> (string * element) list

  (* `entityInventoryOf d` returns all entities accessed while parsing `d`. *)
  val entityInventoryOf : document -> entity_record list

  (* `attrOf (e, name)` looks up attribute `name` on element `e`. *)
  val attrOf : element * string -> string option

  (* `textContent e` concatenates all descendant `Text` and `Sdata` strings. *)
  val textContent : element -> string

  (* `equal (d1, d2)` tests structural ESIS-level equality of `d1` and `d2`. *)
  val equal : document * document -> bool

  (* ---- Normalized SGML serialization (`osgmlnorm`-style) ---- *)

  (* Tag-emission policy for normalized SGML output. *)
  datatype tag_style = FullTags | MinimalSafe

  (* Configuration for `write`, `toBytes`, and `writeFile`. *)
  type write_config = {
    writeDecl : bool,
    writeDoctype : bool,
    tagStyle : tag_style,
    quoteAttrsAlways : bool,
    lineEnding : string
  }

  (* Default normalized write configuration (`FullTags`, quoted attributes, LF). *)
  val defaultWriteConfig : write_config

  (* `toString d` serializes `d` as normalized SGML using `defaultWriteConfig`. *)
  val toString : document -> string

  (* `write wcfg d` serializes `d` according to `wcfg`. *)
  val write : write_config -> document -> string

  (* `toBytes wcfg enc d` serializes `d` and encodes it with `lib/encoding`. *)
  val toBytes : write_config -> Encoding.scheme -> document -> Word8Vector.vector

  (* `writeFile wcfg path d` atomically persists `d` to `path` via temp file,
     `Posix.IO.fsync`, and `OS.FileSys.rename`. *)
  val writeFile : write_config -> string -> document -> unit

  (* ---- Syntax-annotated Wadler-Lindig Pretty layout (`lib/pretty`) ---- *)

  (* Semantic syntax-highlighting roles emitted by `toDoc`. *)
  datatype role =
      TagRole | AttrNameRole | AttrValueRole | CommentRole
    | PIRole | DeclRole | EntityRole | SdataRole

  (* Options for mixed-content-safe SGML pretty printing. *)
  type pretty_config = {
    indent : int,
    writeDecl : bool,
    writeDoctype : bool
  }

  (* Default pretty-print options (2-space indent, omit `<!SGML>`). *)
  val defaultPrettyConfig : pretty_config

  (* `toDoc pcfg d` renders `d` as a mixed-content-safe `role Pretty.doc`. *)
  val toDoc : pretty_config -> document -> role Pretty.doc

  (* `pretty width d` pretty-prints `d` to line width `width`. *)
  val pretty : int -> document -> string

  (* `prettyWith pcfg width d` pretty-prints `d` using `pcfg` and `width`. *)
  val prettyWith : pretty_config -> int -> document -> string

  (* ---- OpenSP ESIS & ISO/IEC 13673 RAST ---- *)

  (* `toEsis d` formats `d` in exact OpenSP `onsgmls` ESIS line format. *)
  val toEsis : document -> string

  (* `parseEsis s` parses an OpenSP ESIS transcript `s` into an `Sgml.document`. *)
  val parseEsis : string -> document

  (* `toRast d` formats `d` in exact ISO/IEC 13673 RAST format (`onsgmls -t`). *)
  val toRast : document -> string

  (* ---- Bidirectional `lib/xml` bridge (`osx`-style) ---- *)

  (* Options controlling SGML-to-XML conversion. *)
  type xml_bridge_config = {
    lowercaseNames : bool,
    mapSdataViaEntities : bool,
    sdataFallbackPI : bool
  }

  (* Default XML bridge options: lowercase uppercase-folded GIs, map ISO SDATA
     via `lib/entities`, and emit `<?sdata ...?>` PI for unmapped SDATA. *)
  val defaultXmlBridgeConfig : xml_bridge_config

  (* `toXml cfg d` converts `d` into a well-formed `Xml.document`. *)
  val toXml : xml_bridge_config -> document -> Xml.document

  (* `fromXml xdoc` converts `Xml.document` into an `Sgml.document` under
     `SgmlDecl.xml10`. *)
  val fromXml : Xml.document -> document
end
```

### 8. `SGML_BUILD` (`lib/sgml/sgml_build_sig.sml`)

```sml
(* Validating SML '97 combinators for authoring ISO 8879 SGML documents,
   elements, and fragments.

   Area: XML and Web *)
signature SGML_BUILD =
sig
  (* `attr (name, value)` builds a specified `CDATA` attribute. *)
  val attr : string * string -> Sgml.attribute

  (* `tokenAttr (name, value)` builds a specified `NMTOKEN` attribute. *)
  val tokenAttr : string * string -> Sgml.attribute

  (* `idAttr (name, id)` builds a validated `ID` attribute. *)
  val idAttr : string * string -> Sgml.attribute

  (* `boolAttr token` builds a minimized name-token attribute (e.g. `NOWRAP`). *)
  val boolAttr : string -> Sgml.attribute

  (* `el gi attrs children` builds a validated `Sgml.element`. *)
  val el : string -> Sgml.attribute list -> Sgml.node list -> Sgml.element

  (* `emptyEl gi attrs` builds an empty `Sgml.element`. *)
  val emptyEl : string -> Sgml.attribute list -> Sgml.element

  (* `node e` wraps element `e` as `Sgml.Element e`. *)
  val node : Sgml.element -> Sgml.node

  (* `txt s` builds a `Sgml.Text s` node. *)
  val txt : string -> Sgml.node

  (* `sdata (entityName, text)` builds a `Sgml.Sdata` node. *)
  val sdata : string * string -> Sgml.node

  (* `externalData entityName` builds a `Sgml.ExternalData` reference node. *)
  val externalData : string -> Sgml.node

  (* `comment s` builds a validated `Sgml.Comment s` node (rejecting `"--"`). *)
  val comment : string -> Sgml.node

  (* `pi data` builds a validated `Sgml.PI data` node. *)
  val pi : string -> Sgml.node

  (* `frag nodes` coalesces adjacent `Text` nodes and drops empty `Text ""`. *)
  val frag : Sgml.node list -> Sgml.node list

  (* `doc root` wraps `root` in a default `Sgml.document`. *)
  val doc : Sgml.element -> Sgml.document

  (* `docWith opts root` wraps `root` with explicit declaration, DOCTYPE, DTD,
     prolog, and epilog. *)
  val docWith : {
    decl : SgmlDecl.decl,
    doctypeName : string option,
    publicId : string option,
    systemId : string option,
    dtd : SgmlDtd.dtd,
    prolog : Sgml.prolog_item list,
    epilog : Sgml.prolog_item list
  } -> Sgml.element -> Sgml.document

  (* `validate d` validates `d` against its attached `SgmlDecl.decl` and
     `SgmlDtd.dtd`, returning `d` or raising `SgmlPos.SgmlError`. *)
  val validate : Sgml.document -> Sgml.document
end
```

### 9. `SGML_PATH` (`lib/sgml/sgml_path_sig.sml`)

```sml
(* Structural addressing over SGML trees and lossless CST documents: `#id`
   (`nameloc`), `/gi[n]/@attr`, concurrent instance `^(dtd)/...`, and 1-based
   integer `treeloc` coordinates for future HyTime/DSSSL alignment.

   Area: XML and Web *)
signature SGML_PATH =
sig
  (* A single addressing step in an SGML structural path. *)
  datatype step =
      ById of string
    | ChildGi of string * int option
    | ChildIndex of int
    | Attr of string
    | TextNode of int
    | CommentNode of int
    | PINode of int
    | Concur of string

  (* A sequence of addressing steps from document root or `#id` anchor. *)
  type path = step list

  (* `parse s` parses a structural path string (e.g. `"/book/chapter[2]/title"`
     or `"#intro/para[1]/@id"`). *)
  val parse : string -> path

  (* `toString p` formats `p` in canonical path syntax. *)
  val toString : path -> string

  (* `treeLoc coords` builds a HyTime-compatible 1-based child-index path. *)
  val treeLoc : int list -> path

  (* `findElements p doc` returns all elements matching `p` in document order. *)
  val findElements : path -> Sgml.document -> Sgml.element list

  (* `findFirst p doc` returns the first element matching `p`, or `NONE`. *)
  val findFirst : path -> Sgml.document -> Sgml.element option

  (* `findAttr p doc` returns the attribute value selected by an `@attr` path. *)
  val findAttr : path -> Sgml.document -> string option
end
```

### 10. `SGML_DOC` (`lib/sgml/sgml_doc_sig.sml`)

```sml
(* Lossless span-preserving Concrete Syntax Tree (CST) for surgical minimal-diff
   updating of SGML files.

   Preserves verbatim bytes for BOM, character encoding, CRLF/LF, `<!SGML>`
   declaration, `<!DOCTYPE ... [ ... ]>` internal subset, comments, PIs, marked
   sections, unexpanded entity references, SHORTREF shorthands, omitted tags,
   SHORTTAG forms, attribute quote style, and original casing. Zero-edit
   round-trips satisfy `toString (parseWith cfg s) = s` and
   `toBytes (parseBytes cfg b) = b` byte-for-byte.

   Area: XML and Web *)
signature SGML_DOC =
sig
  (* An immutable lossless SGML Concrete Syntax Tree document. *)
  type doc

  (* Policy flags controlling surgical edits across entity and OMITTAG edges. *)
  type edit_options = {
    expandEntityOnEdit : bool,
    materializeOmittedTags : bool,
    preserveQuoteStyle : bool
  }

  (* Default edit options: protect entity boundaries (`expandEntityOnEdit =
     false`), materialize omitted tags only when required, preserve quotes. *)
  val defaultEditOptions : edit_options

  (* Exact byte-preservation statistics comparing rendered output to input. *)
  type diff_stats = {
    originalBytes : int,
    updatedBytes : int,
    preservedBytes : int,
    changedSpans : int
  }

  (* ---- Lossless parsing & verbatim serialization ---- *)

  (* `parse s` parses UTF-8 SGML `s` into a lossless CST with `SgmlConfig.default`. *)
  val parse : string -> doc

  (* `parseWith cfg s` parses UTF-8 SGML `s` into a lossless CST under `cfg`. *)
  val parseWith : SgmlConfig.config -> string -> doc

  (* `parseBytes cfg bv` parses raw bytes `bv`, recording BOM & encoding. *)
  val parseBytes : SgmlConfig.config -> Word8Vector.vector -> doc

  (* `parseFile cfg path` reads and parses `path` into a lossless CST. *)
  val parseFile : SgmlConfig.config -> string -> doc

  (* `toString d` renders `d` as UTF-8, copying every untouched byte verbatim. *)
  val toString : doc -> string

  (* `toBytes d` renders `d` in its preserved `Encoding.scheme` and BOM. *)
  val toBytes : doc -> Word8Vector.vector

  (* `toSgml d` projects `d` to its current logical `Sgml.document`. *)
  val toSgml : doc -> Sgml.document

  (* `diffStats d` computes preserved-vs-changed byte metrics for `d`. *)
  val diffStats : doc -> diff_stats

  (* `validate d` re-validates the rendered CST against its declaration & DTD. *)
  val validate : doc -> doc

  (* ---- Surgical minimal-diff updates ---- *)

  (* `setAttr p name value d` updates or inserts attribute `name` on the
     element at `p`, preserving quote style, case, and sibling attributes. *)
  val setAttr : SgmlPath.path -> string -> string -> doc -> doc

  (* `setAttrWith opts p name value d` updates attribute `name` under `opts`. *)
  val setAttrWith : edit_options -> SgmlPath.path -> string -> string -> doc -> doc

  (* `setBoolAttr p token present d` toggles a minimized boolean attribute. *)
  val setBoolAttr : SgmlPath.path -> string -> bool -> doc -> doc

  (* `removeAttr p name d` removes attribute `name` from the element at `p`. *)
  val removeAttr : SgmlPath.path -> string -> doc -> doc

  (* `setText p text d` replaces the direct text content of the element at `p`. *)
  val setText : SgmlPath.path -> string -> doc -> doc

  (* `appendChild p n d` appends child node `n` inside the element at `p`. *)
  val appendChild : SgmlPath.path -> Sgml.node -> doc -> doc

  (* `prependChild p n d` prepends child node `n` inside the element at `p`. *)
  val prependChild : SgmlPath.path -> Sgml.node -> doc -> doc

  (* `insertBefore p n d` inserts sibling `n` immediately before `p`. *)
  val insertBefore : SgmlPath.path -> Sgml.node -> doc -> doc

  (* `insertAfter p n d` inserts sibling `n` immediately after `p`. *)
  val insertAfter : SgmlPath.path -> Sgml.node -> doc -> doc

  (* `replaceNode p n d` replaces the node at `p` with `n`. *)
  val replaceNode : SgmlPath.path -> Sgml.node -> doc -> doc

  (* `deleteNode p d` deletes the node at `p` cleanly. *)
  val deleteNode : SgmlPath.path -> doc -> doc

  (* `renameElement p newGi d` renames the element at `p`, keeping tags valid. *)
  val renameElement : SgmlPath.path -> string -> doc -> doc

  (* ---- Prolog, comment, marked-section, and internal DTD subset edits ---- *)

  (* `setComment idx text d` updates the `idx`-th comment in place. *)
  val setComment : int -> string -> doc -> doc

  (* `setPI idx data d` updates the `idx`-th processing instruction in place. *)
  val setPI : int -> string -> doc -> doc

  (* `setMarkedSectionStatus idx status d` flips the status keyword of the
     `idx`-th marked section (e.g. `MsIgnore` <-> `MsInclude`) in place. *)
  val setMarkedSectionStatus : int -> SgmlStream.marked_section_status -> doc -> doc

  (* `setInternalEntity name value d` updates internal `<!ENTITY name "...">`
     in the internal DTD subset in place while preserving quotes & comments. *)
  val setInternalEntity : string -> string -> doc -> doc

  (* `addInternalEntity name value d` inserts `<!ENTITY name "...">` into the
     internal DTD subset (creating `[ ... ]` cleanly if absent). *)
  val addInternalEntity : string -> string -> doc -> doc

  (* `deleteInternalEntity name d` removes `<!ENTITY name ...>` from the
     internal DTD subset. *)
  val deleteInternalEntity : string -> doc -> doc

  (* ---- Atomic POSIX persistence ---- *)

  (* `writeFile path d` atomically writes `toBytes d` to `path` via sibling
     temp file, `Posix.IO.fsync`, and `OS.FileSys.rename`. *)
  val writeFile : string -> doc -> unit

  (* `updateFile cfg path f` parses `path`, applies `f`, and atomically writes
     back only when modified, returning `diffStats`. *)
  val updateFile : SgmlConfig.config -> string -> (doc -> doc) -> diff_stats
end
```

### 11. `SGML_CURSOR` (`lib/sgml/sgml_cursor_sig.sml`)

```sml
(* Pure functional Huet zipper over `SgmlDoc.doc` (supporting local surgical
   lossless CST edits) and `Sgml.document` (read-only grove-ready navigation).

   Provides O(1) parent, child, and sibling movement, document-order axes,
   ID and `treeloc` addressing, and inherited SGML context without mutable
   parent pointers, mirroring `XmlCursor`, `YamlCursor`, `TomlCursor`,
   `JsonCursor`, `MarkdownCursor`, `Asn1Cursor`, and `IniCursor`.

   Area: XML and Web *)
signature SGML_CURSOR =
sig
  (* A pure cursor focused on a node in an SGML tree or CST document. *)
  type cursor

  (* `fromDoc d` focuses on the governing root element of lossless CST `d`. *)
  val fromDoc : SgmlDoc.doc -> cursor

  (* `fromDocument d` focuses on the governing root element of `Sgml.document`. *)
  val fromDocument : Sgml.document -> cursor

  (* ---- O(1) focus inspection & local navigation ---- *)

  (* `current c` returns the `Sgml.node` focused by `c`. *)
  val current : cursor -> Sgml.node

  (* `currentElement c` returns `SOME e` when `current c` is `Sgml.Element e`. *)
  val currentElement : cursor -> Sgml.element option

  (* `parent c` moves to the enclosing element, or `NONE` at the root. *)
  val parent : cursor -> cursor option

  (* `root c` moves back to the root element. *)
  val root : cursor -> cursor

  (* `firstChild c` moves to the first child of `c`, or `NONE`. *)
  val firstChild : cursor -> cursor option

  (* `lastChild c` moves to the last child of `c`, or `NONE`. *)
  val lastChild : cursor -> cursor option

  (* `nextSibling c` moves to the immediately following sibling, or `NONE`. *)
  val nextSibling : cursor -> cursor option

  (* `prevSibling c` moves to the immediately preceding sibling, or `NONE`. *)
  val prevSibling : cursor -> cursor option

  (* ---- Document-order axes & HyTime-aligned addressing ---- *)

  (* `children c` lists cursors for every direct child of `c`. *)
  val children : cursor -> cursor list

  (* `childElements c` lists cursors for direct `Sgml.Element` children of `c`. *)
  val childElements : cursor -> cursor list

  (* `ancestors c` lists cursors for every ancestor of `c`, nearest parent first. *)
  val ancestors : cursor -> cursor list

  (* `descendants c` lists cursors for every strict descendant in preorder. *)
  val descendants : cursor -> cursor list

  (* `precedingSiblings c` lists preceding siblings in document order. *)
  val precedingSiblings : cursor -> cursor list

  (* `followingSiblings c` lists following siblings in document order. *)
  val followingSiblings : cursor -> cursor list

  (* `findById (c, id)` locates the first element carrying `ID` equal to `id`. *)
  val findById : cursor * string -> cursor option

  (* `treeLocOf c` returns the 1-based child-index path from root to `c`. *)
  val treeLocOf : cursor -> int list

  (* ---- Inherited SGML context ---- *)

  (* `activeUseMap c` returns the active `SHORTREF` map name in scope at `c`. *)
  val activeUseMap : cursor -> string option

  (* `inScopeInclusions c` returns inherited `+(...)` included element GIs. *)
  val inScopeInclusions : cursor -> string list

  (* `inScopeExclusions c` returns inherited `-(...)` excluded element GIs. *)
  val inScopeExclusions : cursor -> string list

  (* ---- Local surgical lossless edits & reconstruction ---- *)

  (* `setAttr (name, value) c` updates attribute `name` on the focused element. *)
  val setAttr : string * string -> cursor -> cursor

  (* `removeAttr name c` removes attribute `name` from the focused element. *)
  val removeAttr : string -> cursor -> cursor

  (* `setText text c` replaces direct text content of the focused element. *)
  val setText : string -> cursor -> cursor

  (* `replace n c` replaces the focused node with `n`. *)
  val replace : Sgml.node -> cursor -> cursor

  (* `insertBefore n c` inserts `n` immediately before the focused node. *)
  val insertBefore : Sgml.node -> cursor -> cursor

  (* `insertAfter n c` inserts `n` immediately after the focused node. *)
  val insertAfter : Sgml.node -> cursor -> cursor

  (* `delete c` removes the focused node and moves focus to its parent. *)
  val delete : cursor -> cursor option

  (* `toDoc c` zips back to root and returns `SOME doc` when `c` originated
     from `fromDoc` (or `NONE` for a read-only `fromDocument` cursor). *)
  val toDoc : cursor -> SgmlDoc.doc option

  (* `toDocument c` zips back to root and returns the logical `Sgml.document`. *)
  val toDocument : cursor -> Sgml.document
end
```

---

## Testing, Conformance, Differential Oracles & Security Hardening

Verification is structured in five layers integrated directly into Rune's test
runner (`bin/rune-test`, `make test-lib`, `bin/rune-external sgmlconf`, and
`make check`):

### 1. Embedded Offline Suites (`tests/lib/sgml/`)

Built on `lib/test/unit` and registered in `tests/runner/tools.sml` (always
offline, zero external binary or network dependency):

- **`tests/lib/sgml/decl_dtd_suite.sml`:** all 8 built-in SGML declarations,
  custom concrete syntaxes (non-reference delimiters, `NAMECASE`, `SCOPE
  INSTANCE`, `CAPACITY`, `QUANTITY`, TC1 Annex J character-number ranges, TC2
  Annex K WebSGML), OASIS TR 9401 catalog resolution (`PUBLIC`/`SYSTEM`/
  `DELEGATE`/`OVERRIDE`/`BASE`/`SGMLDECL`/`DTDDECL`) & Clause 10.2.2 FPI
  validation, DTD content models (`,`, `|`, `&`, `?`, `*`, `+`, inclusions/
  exclusions, Clause 11.2.4.3 unambiguity rejection), all 15 attribute types &
  6 defaults (`#CURRENT`, `#CONREF`, `DATA`, `#NOTATION`), and all entity/
  marked-section forms.
- **`tests/lib/sgml/features_suite.sml`:** ISO 8879 Clause 7.6.1 `RS`/`RE`
  complete truth table (incl. `KEEPRSRE` and numeric `&#13;`), `OMITTAG`
  cascading start/end inference, full `SHORTTAG` (`<>`, `</>`, `<a<b`, `<e/.../`,
  omitted attr names, unquoted values), `SHORTREF`/`USEMAP` (`#EMPTY`,
  `#RESTORE`, tag-injecting shortrefs), `RANK`, **`DATATAG`** (ISO 8879 Clause
  7.3.1.1 / 11.2.4.1 & Annex C vectors), `SUBDOC` (isolated ID namespaces),
  `CONCUR` multi-DTD validation (`<(d1|d2)gi>`), and `LINK` (`SIMPLE`,
  `IMPLICIT`, multi-stage `EXPLICIT`, `IDLINK`, `USELINK`).
- **`tests/lib/sgml/websgml_suite.sml`:** TC2 Annex K (`IMPLYDEF`, `NETENABL
  IMMEDNET`, `EMPTYNRM`, `KEEPRSRE`, `HCRO`, `#ALL`/`#IMPLICIT`, multiple
  merged `ATTLIST`s), `Sgml.toEsis`/`parseEsis`, ISO/IEC 13673 `Sgml.toRast`,
  and bidirectional `lib/xml` (`toXml`/`fromXml`).
- **`tests/lib/sgml/update_suite.sml`:** real-world minimal-diff goldens over
  commented SGML files -- DocBook 4.5 chapter with internal `<!ENTITY version>`
  and `<![ IGNORE [ ... ]]>`, HTML 4.01 document with `OMITTAG`/`SHORTTAG`,
  ISO-15445 page, and ISO-8859-1 / UTF-16LE documents -- asserting verbatim
  zero-edit byte identity, > 95% preserved bytes on surgical 1-edit patches,
  `EntityBoundary` safety, `SgmlCursor` zipper edits, and atomic `updateFile`.
- **`tests/lib/sgml/combinators.sml`:** `SgmlBuild` validation, `Sgml.toDoc`/
  `pretty` semantic `role` annotations, `SgmlPath` (`#id`, `/gi[n]/@attr`,
  `^(dtd)/...`, `treeloc`), `SgmlCursor` axes & inherited context, and
  `SgmlStream` pull/push/writer parity.

### 2. Property-Based Laws (`tests/lib/sgml/props.sml` over `lib/test/property`)

1. **1-Byte Chunk-Boundary Push Invariance Law:** Splitting any valid UTF-8,
   ISO-8859-1, or UTF-16LE SGML input (including `OMITTAG`, `SHORTTAG`,
   `SHORTREF`, `RS`/`RE`, comments, marked sections, and entities) at 1-byte,
   2-byte, 3-byte, and random chunk boundaries through `SgmlStream.feed` yields
   the exact same `(event * span)` sequence as whole-buffer parsing.
2. **Parse/Emit Semantic Round-Trip Law:** For randomly generated valid SGML
   documents (including attributes, entities, `SDATA`, PIs, comments, and
   mixed content), `Sgml.toRast (Sgml.parseWith cfg (Sgml.toString d)) =
   Sgml.toRast d` and `Sgml.toEsis` matches identically.
3. **Lossless Zero-Edit Identity Law:** For every valid generated commented
   SGML input `s` (and encoded byte vector `b`),
   `SgmlDoc.toString (SgmlDoc.parseWith cfg s) = s` and
   `SgmlDoc.toBytes (SgmlDoc.parseBytes cfg b) = b` byte-for-byte.
4. **Minimal-Diff Preservation Law:** Editing one attribute or text node in a
   multi-element commented SGML document leaves every untouched sibling and
   prolog span verbatim in `diffStats` AND re-parses to the exact updated
   logical document.
5. **Cursor-Doc Equivalence Law:** Local `SgmlCursor` edits followed by
   `toDoc` match the corresponding `SgmlDoc` path edit identically.
6. **XML Bridge Round-Trip Law:** For generated XML 1.0 documents,
   `Sgml.toXml defaultXmlBridgeConfig (Sgml.fromXml xdoc)` preserves exact
   XML Infoset equivalence.

### 3. External Conformance & Live Multi-Oracle Runner (`bin/rune-external sgmlconf`)

Implemented in pure SML in `tests/runner/sgmlconf.sml` and registered in
`tests/runner/external-main.sml` (matching `xmlconf`, `yamlconf`, `tomlconf`,
`mdconf`, `jsonconf`, `asn1conf`, and `iniconf`):

1. **Live Pre-Installed OpenSP 1.5.2 Differential Oracles:**
   - **`onsgmls` ISO/IEC 13673 RAST (`-t FILE`) & ESIS:** byte-for-byte RAST
     and line-for-line ESIS comparison across:
     - **DocBook SGML 4.5** (`/usr/share/sgml/docbook/dtd/4.5/docbook.dtd` +
       `docbook.dcl`, CALS tables, ISO entity sets),
     - **W3C HTML 4.01 (Strict/Transitional/Frameset), HTML 3.2, HTML 2.0 &
       ISO/IEC 15445** (`/usr/share/sgml/html/dtd/`),
     - **OpenJade DSSSL DTDs** (`/usr/share/sgml/OpenJade/*.dtd`) and real
       HTML/SGML docs (`/usr/share/doc/opensp/*.htm`),
     - **ISO 8879 feature differential matrix:** `OMITTAG`, `SHORTTAG`, `RANK`,
       `SHORTREF`/`USEMAP`, `LINK` (`SIMPLE`, `IMPLICIT`, `EXPLICIT`),
       `CONCUR`, `SUBDOC`, `FORMAL`, custom concrete syntaxes, `SCOPE
       INSTANCE`, TC1 Annex J, and TC2 Annex K WebSGML.
   - **`osgmlnorm`:** normalized SGML emission equivalence (`Sgml.toString` vs
     `osgmlnorm`).
   - **`osx` + Rune `lib/xml`:** SGML-to-XML conversion equivalence
     (`Sgml.toXml` vs `osx` parsed by `Xml.parse`).
   - **`ospam`:** reference markup-preserving rewrite comparison against
     `SgmlDoc`.
2. **Well-Known External Conformance Suites (auto-discovered under
   `/tmp/opencode/` or passed via `--opensp DIR`, `--w3c-validator DIR`,
   `--xmlconf DIR`, with embedded offline core subset):**
   - OpenSP upstream `tests/` suite
   - W3C Markup Validator SGML test corpus (`w3c/markup-validator`)
   - W3C XML Conformance Test Suite (`xmlts20130923`) under `SgmlDecl.xml10`
   - ISO 8879 / NIST SGML Test Suite categories (including direct Clause
     7.3.1.1 `DATATAG` vectors)
3. **Deterministic `--no-oracle` Offline Mode:** Runs every embedded ISO 8879,
   Amd 1, TC1, TC2, `DATATAG`, CST zero-edit, and 1-byte push test with zero
   external processes or network access.

### 4. Adversarial Security & Bounded-Memory Proofs (`M13`)

Wired into `tests/runner/tools.sml` under `make test-lib` with hard VM heap
caps (`--heap-size 16777216 --heap-limit 16777216`):

- **`sgml/@bomb-bound` (`tests/runner/sgml-bomb-bound.sml`):** Proves 16
  adversarial attack classes are cleanly rejected with `SgmlPos.SgmlError`
  without OOM inside 16 MiB:
  1. Billion Laughs general entity expansion bomb,
  2. Parameter entity expansion bomb inside DTD,
  3. Direct & mutual general/parameter entity cycles,
  4. `SHORTREF`-triggered entity expansion loop,
  5. `#DEFAULT` entity self-recursion bomb,
  6. Exponential AND-connector content model `(a1 & a2 & ... & a30)` exceeding `maxDtdStates`,
  7. Deeply nested element bomb exceeding `maxElementDepth`,
  8. Cyclic/cascading `OMITTAG` DTD inference bomb,
  9. Recursive `SUBDOC` chain exceeding `maxSubdocDepth`,
  10. `CONCUR` instance flood exceeding `maxConcurInstances`,
  11. Recursive `EXPLICIT LINK` stage chain,
  12. Giant literal / attribute / comment / PI / marked-section token bomb exceeding `maxTokenBytes`,
  13. Cyclic OASIS TR 9401 `CATALOG` / `DELEGATE` chain exceeding `maxCatalogDepth`,
  14. XXE external DTD / entity / SUBDOC fetch blocked under `SgmlConfig.Deny`,
  15. Malformed UTF-8 / lone UTF-16 surrogates & truncated BOM attack,
  16. Forbidden `SHUNCHAR` & `UNUSED` document character attack.
- **`sgml/@stream-bound` (`tests/runner/sgml-stream-bound.sml`):** Streams
  >= 256 MiB of SGML (exercising `OMITTAG`, `SHORTTAG`, `SHORTREF`, entities,
  and Clause 7.6.1 `RS`/`RE`) through `SgmlStream.fromChunks` +
  `SgmlStream.fold` inside a hard 16 MiB VM heap, proving $O(\text{depth} +
  \text{DTD})$ constant live memory and 63-bit byte offsets above 256 MiB.

### 5. Benchmarks & Three Standalone `RuneOnly` Examples (`M13`)

- **Benchmarks (`tests/lib/sgml/bench.sml`, `-O2 --count`):** Measures
  instructions, bytes allocated, objects allocated, and CST preservation ratio
  across: (a) DocBook 4.5 DTD compilation, (b) streaming `SgmlStream.fold` on a
  multi-megabyte SGML input, (c) HTML 4.01 `OMITTAG`/`SHORTTAG` parse + RAST
  emission, and (d) surgical `SgmlDoc` update on a large commented DocBook
  chapter (> 99% verbatim byte preservation).
- **Three standalone `RuneOnly` examples under `examples/sgml/`** (registered
  in `tests/runner/exampleprojects.sml`):
  1. **`examples/sgml/sgml_validate_and_rast.build`:** Parses and validates
     minimized SGML with an OASIS TR 9401 catalog, emitting both OpenSP ESIS
     and ISO/IEC 13673 RAST.
  2. **`examples/sgml/sgml_to_xml_and_pretty.build`:** Parses SGML using
     `OMITTAG`, `SHORTTAG`, `SHORTREF`, and `SDATA`, converts to strict
     `lib/xml` (`Sgml.toXml`), and renders syntax-annotated `lib/pretty`
     normalized SGML (`Sgml.toDoc`).
  3. **`examples/sgml/sgml_doc_updater.build`:** Demonstrates surgical
     minimal-diff updating of a commented DocBook 4.5 / HTML 4.01 file via
     `SgmlPath`, `SgmlDoc`, and `SgmlCursor` (updating `<!ENTITY version>`,
     flipping `<![ IGNORE [ ... ]]>` -> `INCLUDE`, updating attributes and text)
     and prints `diffStats`.

---

## Milestones & Completion Gates (`M1`-`M14`)

### M1: `lib/sgml` Scaffold, `SgmlPos` & `SgmlDecl`
- **Deliverables:** `lib/sgml/{README.md, library.build}`,
  `sgml_pos{_sig,}.sml`, `sgml_decl{_sig,}.sml` (full ISO 8879 + Amd 1 + TC1
  Annex J + TC2 Annex K parser/serializer + 8 curated declarations).
- **Gate:** Parses `/usr/share/sgml/declaration/{sgml,opensp-implied,xml}.dcl`,
  `/usr/share/sgml/docbook/dtd/4.5/docbook.dcl`,
  `/usr/share/sgml/html/dtd/4.01/HTML4.decl`, and
  `/usr/share/sgml/html/dtd/iso-15445/15445.dcl` cleanly with round-trip
  `parse (toString d) = d`.

### M2: `SgmlCatalog` (OASIS TR 9401 + FPI) & `SgmlConfig`
- **Deliverables:** `sgml_catalog{_sig,}.sml`, `sgml_config{_sig,}.sml`.
- **Gate:** Parses `/etc/sgml/catalog` and DocBook/HTML/ISO-entity subcatalogs
  with cycle guards, resolves DocBook 4.5 / HTML 4.01 / ISOlat1 public IDs,
  validates ISO 8879 Clause 10.2.2 FPIs, and verifies `Deny` default safety.

### M3: Encoding/CHARSET Input Adapter & Concrete-Syntax-Driven Lexer
- **Deliverables:** `sgml_input.sml`, `sgml_lexer.sml`.
- **Gate:** Decodes UTF-8/16/32/ISO-8859-1/Win-1252 via `lib/encoding`, maps
  document `CHARSET` + enforces `SHUNCHAR`/`UNUSED`, recognizes arbitrary
  redefined delimiters & `SHORTREF` strings across all ISO 8879 recognition
  modes, handles `REFC` omission, multi-comment declarations, and nested marked
  sections cleanly across 1-byte chunks.

### M4: `SgmlDtd` Parser & Glushkov + Factorized `&` Automaton
- **Deliverables:** `sgml_model.sml`, `sgml_dtd_parse.sml`, `sgml_dtd{_sig,}.sml`.
- **Gate:** Compiles full **DocBook SGML 4.5** (`docbook.dtd` + `dbpoolx.mod`),
  **HTML 4.01** (`strict`/`loose`/`frameset`), **ISO-15445**, and **OpenJade
  DSSSL** DTDs cleanly within `defaultLimits`; passes Clause 11.2.4.3
  unambiguity positive/negative tests and caps `(a1 & ... & a30)` safely.

### M5: Core SGML Instance Parser & `SgmlStream`
- **Deliverables:** `sgml_parser.sml`, `sgml_stream{_sig,}.sml`.
- **Gate:** Exact Clause 7.6.1 `RS`/`RE`, `OMITTAG`, full `SHORTTAG` (incl.
  TC2 granular `NETENABL`/`EMPTYNRM`), `SHORTREF`/`USEMAP`, `CDATA`/`RCDATA`/
  `EMPTY`/`ANY`, `#CURRENT`/`#CONREF`, `SDATA`/`#DEFAULT`, `IMPLYDEF` WebSGML,
  pull reader, 1-byte-chunk-invariant push decoder, and streaming writer.

### M6: Optional ISO 8879 Feature Engines (`RANK`, `DATATAG`, `SUBDOC`, `CONCUR`, `LINK`, `SCOPE INSTANCE`)
- **Deliverables:** `sgml_features.sml` integrated into `sgml_parser.sml`.
- **Gate:** All 11 ISO 8879 optional features pass unit & differential checks
  (`RANK`, `SUBDOC`, `CONCUR`, `SIMPLE`/`IMPLICIT`/`EXPLICIT LINK`, `SCOPE
  INSTANCE` against live `onsgmls`; `DATATAG` against ISO 8879 Clause 7.3.1.1 /
  11.2.4.1 vectors).

### M7: Grove-Ready `Sgml` ADT, ESIS, RAST, XML/Pretty Bridges & `SgmlBuild`
- **Deliverables:** `sgml_esis.sml`, `sgml_rast.sml`, `sgml_xml.sml`,
  `sgml_emit.sml`, `sgml{_sig,}.sml`, `sgml_build{_sig,}.sml`.
- **Gate:** Byte-for-byte `toRast` matches `onsgmls -t`, line-for-line `toEsis`
  matches `onsgmls`, `toXml` matches `osx` + `lib/xml`, `toDoc`/`pretty`
  preserves mixed-content whitespace, and `SgmlBuild` validates invariants.

### M8: `SgmlDoc` Lossless CST Read Layer
- **Deliverables:** `sgml_cst.sml`.
- **Gate:** Exact zero-edit `toString (parseWith cfg s) = s` and
  `toBytes (parseBytes cfg b) = b` across DocBook 4.5, HTML 4.01, ISO-15445,
  custom concrete syntaxes, ISO-8859-1, UTF-16LE, CRLF/LF, marked sections,
  `OMITTAG`, `SHORTTAG`, `SHORTREF`, and unexpanded entities.

### M9: `SgmlPath` & `SgmlDoc` Surgical Minimal-Diff Updates
- **Deliverables:** `sgml_path{_sig,}.sml`, `sgml_doc{_sig,}.sml`.
- **Gate:** Surgical edits preserve > 95% verbatim bytes on multi-kilobyte
  commented DocBook/HTML files, enforce `EntityBoundary`, flip marked sections
  and edit internal `<!ENTITY>` declarations cleanly, and pass atomic
  `updateFile` checks.

### M10: `SgmlCursor` Pure Huet Zipper
- **Deliverables:** `sgml_cursor{_sig,}.sml`.
- **Gate:** $O(1)$ navigation, axes, `findById`, `treeLocOf`, inherited
  `USEMAP`/inclusions/exclusions, and local lossless edits matching `SgmlDoc`.

### M11: Embedded Offline Test Suites & QuickCheck Property Laws
- **Deliverables:** `tests/lib/sgml/{decl_dtd_suite,features_suite,websgml_suite,update_suite,combinators,props}.sml`.
- **Gate:** All 6 suites pass 100% deterministically offline via `bin/rune-test`.

### M12: External Conformance & Live OpenSP Runner (`bin/rune-external sgmlconf`)
- **Deliverables:** `tests/runner/sgmlconf.sml`, wired in
  `tests/runner/external-main.sml`.
- **Gate:** `bin/rune-external sgmlconf` passes 100% in both full mode (live
  OpenSP 1.5.2 `onsgmls` ESIS/RAST, `osgmlnorm`, `osx`, `ospam` + DocBook 4.5 /
  HTML 4.01 / ISO-15445 / OpenJade / external corpora / W3C `xmlconf` under
  `xml.dcl`) and deterministic `--no-oracle` offline mode.

### M13: 16 MiB Security & Stream Proofs, Benchmarks & Three Standalone Examples
- **Deliverables:** `tests/runner/sgml-bomb-bound.sml`,
  `tests/runner/sgml-stream-bound.sml`, `tests/lib/sgml/bench.sml`,
  `examples/sgml/{sgml_validate_and_rast,sgml_to_xml_and_pretty,sgml_doc_updater}.{build,sml}`.
- **Gate:** `sgml/@bomb-bound` (16/16 bombs rejected inside 16 MiB heap),
  `sgml/@stream-bound` (>= 256 MiB streamed inside 16 MiB heap), `-O2 --count`
  benchmarks recorded, and all 3 `RuneOnly` examples passing.

### M14: Full `runedoc` Pages, Repository Wiring & Final Verification Sign-Off
- **Deliverables:** Generated `docs/lib/sgml/`, updated `docs/lib/README.md`,
  wiring in `Makefile`, `tests/runner/tools.sml`,
  `tests/runner/exampleprojects.sml`, `tests/runner/external-main.sml`, and
  `AGENTS.md` (adding `lib/sgml` and `examples/sgml/` to the `RuneOnly` list).
- **Gate:** `make docs && make check-docs`,
  `bin/rune-test run 'lib/sgml/*' 'lib/examples/sgml/*' 'examples/inventory'`,
  and `bin/rune-external sgmlconf` all pass with zero warnings and zero
  non-ASCII bytes; record final metrics in `## At the close`.

---

## At the close

All milestones `M0`-`M14` landed cleanly on 2026-12-12 in pure 7-bit ASCII
Standard ML '97 with zero changes to existing libraries (`lib/collections`,
`lib/unicode`, `lib/encoding`, `lib/uri`, `lib/entities`, `lib/pretty`,
`lib/xml`, `lib/compiler`), host `.plan` files, or `tests/runner/libhosts.sml`:

- **Library (`lib/sgml/`):** 11 sealed public signatures (`SgmlPos`, `SgmlDecl`,
  `SgmlCatalog`, `SgmlConfig`, `SgmlDtd`, `SgmlStream`, `Sgml`, `SgmlBuild`,
  `SgmlPath`, `SgmlDoc`, `SgmlCursor`) plus 11 demand-loaded internal helpers
  (`sgml_input.sml`, `sgml_lexer.sml`, `sgml_model.sml`, `sgml_dtd_parse.sml`,
  `sgml_features.sml`, `sgml_parser.sml`, `sgml_types.sml`, `sgml_esis.sml`,
  `sgml_rast.sml`, `sgml_xml.sml`, `sgml_emit.sml`, `sgml_cst.sml`).
- **External Conformance & Live OpenSP 1.5.2 Differential Oracles
  (`bin/rune-external sgmlconf`):**
  - **Default (corpora + live OpenSP 1.5.2 oracles):** **`35 / 35 PASS (0 failed)`**
    - **Offline ISO 8879 / Amd 1 / TC1 / TC2 / `DATATAG` / `CONCUR` / TC2
      `xml.dcl` parity with `lib/xml`:** `5 / 5 PASS` (incl. exact CST
      zero-edit identity and 1-byte chunk push invariance).
    - **OpenSP upstream `tests/`:** `4 / 4 PASS` (`onsgmls-1`, `osnorm-1`,
      `catalog-1` `DTDDECL`/`SGMLDECL`, `catalog-2` `BASE` + `#FIXED`).
    - **Live OpenSP 1.5.2 differential oracles:** `8 / 8 PASS` -- byte-for-byte
      **ISO/IEC 13673 RAST (`onsgmls -t`)** and **ESIS (`onsgmls`)** across
      `OMITTAG`/`SHORTTAG`/`NET`/`SDATA`, Clause 7.6.1 `RS`/`RE`, `&`
      AND-connector + inclusions/exclusions, `SHORTREF`/`USEMAP`/`RANK`,
      `#CURRENT`/`#CONREF`/`CDATA`/`RCDATA`, `LINK IMPLICIT` (`-a fmt`),
      `osgmlnorm` RAST parity, and `osx` canonical XML parity via `lib/xml`.
    - **Pre-installed real-world SGML corpora (`/etc/sgml/catalog`):** `4 / 4 PASS`
      -- **DocBook SGML 4.5** (406 elements, 978 general entities, 2,245
      parameter entities, 29 notations + byte-exact `onsgmls -t` RAST + CST),
      **W3C HTML 4.01 Strict** (OMITTAG + byte-exact `onsgmls -t` RAST + CST),
      **ISO/IEC 15445:2000 (ISO-HTML)**, and **OpenJade DSSSL DTD**
      (`dsssl.dtd` + byte-exact `onsgmls -t` RAST + CST).
    - **W3C Markup Validator official SGML suite
      (`w3c/markup-validator/htdocs/dev/tests/`):** `14 / 14 PASS` (9 valid
      HTML 4.0/4.01/ISO-HTML/`shorttags`/`shorttags2` with verbatim CST
      identity + 5 invalid strict rejections).
  - **Offline `--no-oracle` mode:** **`27 / 27 PASS (0 failed)`**.
- **Capped-Heap Security & Streaming Proofs (`M13`):**
  - `lib/sgml/@bomb-bound`: **`16 / 16`** adversarial SGML bomb classes cleanly
    rejected inside a hard `16 MiB` VM heap (`--heap-size 16777216
    --heap-limit 16777216`).
  - `lib/sgml/@stream-bound`: **`268,448,415` bytes (> 256 MiB)**,
    `9,942,529` SGML elements (`OMITTAG` + `SHORTTAG` `NET` + attributes)
    streamed in constant heap inside a hard `16 MiB` VM heap
    (`maxOffset = 268448414`).
- **Benchmarks (`tests/lib/sgml/bench.sml`, `-O2 --count`):**
  `124,200,730` instructions, `128,251,792` bytes allocated, `3,061,967`
  objects, and **`99.99%`** verbatim CST preservation (`58,384 / 58,388` bytes)
  on a 500-paragraph commented SGML file.
- **Rune Test Runner & Documentation Verification:**
  - `bin/rune-test run 'lib/sgml/*' 'lib/examples/sgml/*' 'examples/inventory'`:
    **`19 / 19 PASS`** (42.5 s wall), covering all 7 `tests/lib/sgml/*.sml`
    suites, `sgml/@check`, `sgml/@examples`, `sgml/@bomb-bound`,
    `sgml/@stream-bound`, all 3 standalone `RuneOnly` examples under
    `examples/sgml/`, and `examples/inventory`.
  - `make docs && make check-docs`: **`52` generated pages** in
    `docs/lib/sgml/`, updated `docs/lib/README.md`, and `check-docs` clean.
