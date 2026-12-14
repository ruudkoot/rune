# Roadmap: Shared XML Digital Signatures (`lib/xmldsig`), Foundational Crypto/ZIP Refactors, and OASIS OpenDocument Format (`lib/odf`) Library for Rune

**Status:** **Complete (`M0`–`M13`, 2026-12-14).** All four M1 cross-library refactors (`lib/digest` `Pbkdf2Fn` + `Pbkdf2Sha1/256/512` 6-host portable, `lib/archive` AES-GCM/W3C-pad/PKCS#7, `lib/zip` `prependStoredRaw`/`addStoredRaw` + private SHA-1/PBKDF2 deduplication, and shared `lib/xmldsig` deduplicating `lib/opc`), the full 18-module OASIS ODF 1.2/1.3/1.4 `lib/odf` library (including direct pure-SML `lib/relaxng` validation), 16 MiB fixed-heap bomb/streaming proof (`odf/@bomb-bound`), live `bin/rune-external odfconf` (`lib/relaxng` + `Jing 20220510` 16/16 exact parity against 6,414-line OASIS `OpenDocument-schema-v1.3.rnc`, live `LibreOffice 24.2.7.2` Writer/Calc/Impress/Draw & Calc 5/5 OpenFormula parity + surgical round-trip, and live Microsoft Office 365 Word/Excel/PowerPoint `.odt`/`.ods`/`.odp` interop), 4 standalone examples (`examples/odf/*`), `-O2 --count` benchmark, and `runedoc` pages are implemented and verified.

Rune now provides a deep, layered pure Standard ML '97 document and web stack:
strict XML 1.0/1.1 with Namespaces, Exclusive C14N 1.0, streaming, and full
immutable `XmlCursor` editing (`lib/xml`), W3C XLink 1.1 (`lib/xlink`), W3C
XSD 1.1/1.0 (`lib/xsd`), SVG path & transform algebra (`lib/svg`), CSS
(`lib/css`), Color Level 4 (`lib/color`), 2D/3D geometry (`lib/geom2d`,
`lib/geom3d`), raster codecs (`lib/png`, `lib/jpeg`, `lib/tiff`), OpenType math
typesetting (`lib/font`), calendars (`lib/calendar`), statistics (`lib/math`),
finance (`lib/finance`), FIPS 180-4 SHA-1/256/384/512 + HMAC (`lib/digest`),
ASN.1 DER/X.509 (`lib/asn1`), FIPS 197 AES (`lib/archive`), ZIP/ZIP64 with
streaming and surgical editing (`lib/zip`), and Open Packaging Conventions /
OOXML (`lib/opc`, `lib/ooxml`).

Building directly on those foundations -- and performing four clean, high-value
cross-library refactors that retire existing crypto and XMLDSig duplication --
this roadmap plans:

1. **Four Strictly General Refactors to Existing Libraries (`M1`):**
   - **`lib/digest` (Tier A, 6-host portable, `make plans`):** Add RFC 2898 /
     RFC 8018 **`Pbkdf2Fn (structure Hmac : HMAC) :> PBKDF2`** plus
     `Pbkdf2Sha1`, `Pbkdf2Sha256`, and `Pbkdf2Sha512`, and **retire the private
     120-line SHA-1 and private PBKDF2 copies inside `lib/zip/zip_crypto.sml`**!
   - **`lib/archive` (`RuneOnly`):** Extend `ArchiveAes` with **NIST SP 800-38D
     AES-128/192/256-GCM** (`gcmEncrypt`/`gcmDecrypt` with GHASH and
     constant-time authentication tag checks), **W3C XML Encryption 1.1
     padding** (`cbcEncryptW3cPad`/`cbcDecryptW3cPad`), and **PKCS#7 padding**
     (`cbcEncryptPkcs7`/`cbcDecryptPkcs7`).
   - **`lib/zip` (`RuneOnly`):** Add `ZipEditor.prependStoredRaw` so any
     OASIS/W3C ZIP container (ODF, EPUB, Krita, OpenRaster) can guarantee
     entry 0 (`mimetype`) is stored uncompressed (`Store`), with **zero extra
     fields** (`extra = []`, no `0x5455` Extended Timestamp) and **no Data
     Descriptor** (`bit 3 = 0`) at exact byte offset 30, while raw-copying all
     untouched entries.
   - **`lib/xmldsig` (NEW shared `RuneOnly` library, `Area: XML and Web`):**
     Extract W3C XML Digital Signatures 1.1, XAdES-BES (`<xades:QualifyingProperties>`),
     X.509 DER parsing (`lib/asn1`), and pure-SML `IntInf.int` RSA PKCS#1 v1.5
     and ECDSA P-256/P-384 signing/verification from `lib/opc/opc_dsig.sml`
     into a reusable library shared by BOTH `lib/opc` (~850 LOC deduplicated!)
     and `lib/odf`!
2. **`lib/odf` (`RuneOnly`, `Area: Data formats`):** Full pure Standard ML '97
   implementation of **OASIS OpenDocument Format 1.2, 1.3 (ISO/IEC 26300:2025),
   and 1.4** across all four normative parts:
   - **Part 2 (Packages):** Packaged ZIP (`.odt`/`.ods`/`.odp`/`.odg`/`.odf`/
     `.odc`/`.odm` and templates `.ott`/`.ots`/`.otp`/`.otg`/`.otf`/`.otc`)
     AND **Flat XML ODF** (`.fodt`/`.fods`/`.fodp`/`.fodg`) with bidirectional
     conversion, `mimetype` byte-offset-30 enforcement, `META-INF/manifest.xml`,
     embedded subdocuments (`Object N/`), `manifest.rdf` + RDFa metadata, all
     three ODF encryption eras (legacy Blowfish-CFB + PBKDF2-SHA1, standard
     ODF 1.2/1.3 AES-256-CBC W3C-pad + PBKDF2-SHA1/SHA256 + SHA256/1K, modern
     ODF 1.3/1.4 LibreOffice 24.2+ AES-256-GCM + RFC 9106 Argon2id), and
     `META-INF/documentsignatures.xml` / `macrosignatures.xml` XMLDSig +
     XAdES-BES via `lib/xmldsig`.
   - **Part 3 (Schema):** Full styles & inheritance cascade (`default-style ->
     parent-style -> automatic-style`), page layouts & master pages, list &
     outline styles, `number:*` data style compiler/formatter, Text Documents
     (`.odt` with `<text:s>`/`tab`/`line-break`, tables, fields, indexes,
     headers/footers, footnotes/endnotes, annotations, tracked changes
     accept/reject, forms), Spreadsheets (`.ods` with both random-access DOM
     and $O(1)$-memory streaming `OdfOdsStream` hardened against 17-billion-cell
     `table:number-rows-repeated` bombs!), Presentations & Drawings (`.odp`/`.odg`
     bridging `svg:d` to `lib/svg` `SvgPath` / `lib/geom2d` and `dr3d:scene` to
     `lib/geom3d`, Master Page inheritance, notes, SMIL animations/transitions),
     Charts (`<office:chart>`), and W3C MathML 2.0/3.0 bridged bidirectionally
     to `lib/font` `FontMath.math_ast` & LaTeX!
   - **Part 4 (Recalculated Formula -- OpenFormula `of:=...`):** Complete
     OpenFormula lexer, parser, AST, serializer, relative address shifter,
     Excel A1 syntax bridge, `<table:null-date>` (`1899-12-30` / `1900-01-01` /
     `1904-01-01`) support, and pure-SML evaluator (~130+ functions over
     `lib/calendar`, `lib/math`, `lib/finance`) with cycle detection.
   - **Preservation-First Lossless Surgical Updating:** Raw-copies untouched
     media, embedded objects, StarBasic macros, `Configurations2/`, and
     unknown foreign `loext:*` extensions with zero recompression; properly
     splits `table:number-rows-repeated` / `table:number-columns-repeated`
     spans on surgical spreadsheet edits; strips stale XMLDSig on mutation.

What this roadmap rests on:

- **The Rune codebase.** Inspection of `lib/digest/{library.build,hmac_fn.sml,sha1.sml,sha512.sml}`,
  `lib/archive/{archive_aes_sig.sml,archive_aes.sml}`,
  `lib/zip/{zip_crypto.sml,zip_sig.sml,zip_editor_sig.sml,zip_editor.sml,zip_stream.sml}`,
  `lib/opc/{opc_dsig_sig.sml,opc_dsig.sml,opc_sig.sml,opc.sml}`,
  `lib/ooxml/{ooxml_formula.sml,ooxml_math.sml,ooxml_xlsx_stream.sml}`,
  `lib/xml/{xml_sig.sml,xml_cursor_sig.sml,xml_stream_sig.sml}`,
  `lib/xlink/library.build`, `lib/svg/library.build`, `lib/css/library.build`,
  `lib/color/color_sig.sml`, `lib/geom2d/geom2d_sig.sml`,
  `lib/geom3d/library.build`, `lib/font/font_math_sig.sml`,
  `lib/calendar/library.build`, `lib/math/library.build`,
  `lib/finance/library.build`, `lib/asn1/asn1_sig.sml`, and
  `docs/plans/lib/{ooxml,xml,pdf,lib-refactor1}.md`.
- **The specifications.**
  - OASIS Open Document Format for Office Applications (OpenDocument) Version 1.3
    (ISO/IEC 26300:2025): Part 1 (Introduction), Part 2 (Packages), Part 3
    (OpenDocument Schema), Part 4 (Recalculated Formula / OpenFormula)
  - OASIS OpenDocument Version 1.4 (CS01 / Standard 2024-2025: Argon2id KDF,
    AES-256-GCM AEAD encryption, resolved annotations, enhanced shapes/lists)
  - OASIS OpenDocument Version 1.2 (ISO/IEC 26300:2015, backward compatibility
    for Blowfish-CFB & SHA1/1K)
  - Supporting specs: W3C XMLDSig 1.1 (`xmldsig-core1`), ETSI EN 319 132-1
    XAdES-BES, W3C XML Encryption 1.1 (`xmlenc-core1` padding & AES-GCM), W3C
    MathML 2.0/3.0, W3C XLink 1.1, W3C SVG 1.1, W3C SMIL 2.0, W3C RDF/XML &
    RDFa, RFC 2898 / RFC 8018 (PBKDF2), RFC 9106 (Argon2id), NIST SP 800-38D
    (AES-GCM), ISO/IEC 19757-2 (RELAX NG).
- **The live host environment (verified 2026-12-13 on WSL2 `ThinkStation`).**
  - **LibreOffice 24.2.7.2** (`/usr/bin/libreoffice` / `/usr/bin/soffice`): live
    headless ODF 1.2/1.3/1.4 reference implementation (including ODF 1.4
    AES-256-GCM + Argon2id!).
  - **Jing 20220510** (`/usr/bin/jing`): live normative OASIS RELAX NG
    validator for `OpenDocument-v1.2/1.3/1.4-schema.rng`, `manifest-schema.rng`,
    and `dsig-schema.rng`!
  - **OpenJDK 21.0.13.1** (`/usr/bin/java`, `/usr/bin/javac`): capable of
    running The Document Foundation's official `odfvalidator` and `ODFDOM`.
  - **Microsoft Office 365 (`16.0.20625.20206`)**: cross-vendor ODF 1.3
    interoperability oracle (`WINWORD.EXE`, `EXCEL.EXE`, `POWERPNT.EXE`).
  - **Python 3.12.3** (`lxml`, `cryptography`) and `xmllint`.
- **The literature and reference implementations.** LibreOffice (`xmloff`,
  `package`, `sc`, `sw`, `sd`, `xmlsecurity`), The Document Foundation
  `odftoolkit` (`odfdom`, `odfvalidator`, `simple-odf`), Calligra, AbiWord,
  Gnumeric, Pandoc (`Text.Pandoc.Readers/Writers.ODT`), Python `odfdo`/`odfpy`,
  and the OASIS ODF Interoperability & Conformance TC (`OIC`) test suite.

---

## Status & Milestone DAG

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`docs/plans/lib/odf.md`): full ODF 1.2/1.3/1.4 spec audit, `D1`-`D12`, 4-library refactor plan, pure SML '97 signatures, 6-tier conformance & live LibreOffice/Jing/odfvalidator/Office 365 oracle architecture | `lib/ooxml` (`207720acc4`) | done 2026-12-13 |
| M1 | Foundational general refactors: `lib/digest` (`Pbkdf2Fn`, `Pbkdf2Sha1/256/512` + `make plans` + 6-host `libhosts` + retire private SHA-1/PBKDF2 in `lib/zip/zip_crypto.sml`), `lib/archive` (`ArchiveAes` W3C-pad, PKCS#7-pad, NIST SP 800-38D AES-GCM), `lib/zip` (`ZipEditor.prependStoredRaw`, `ZipStream.addStoredRaw`), and new shared **`lib/xmldsig`** (extracted from `lib/opc/opc_dsig.sml` + XAdES-BES support, refactoring `lib/opc` onto it) | M0 | done 2026-12-14 |
| M2 | `lib/odf` package & metadata core (`OdfNs`, `OdfUnit`, `OdfMeta`, `OdfPackage`): ODF 1.0-1.4 namespaces & media types, CSS/FO units & `lib/color`, `meta.xml` (`lib/calendar`), `settings.xml`, `manifest.rdf` + RDFa, ZIP `mimetype` byte-offset-30 enforcement, `META-INF/manifest.xml`, embedded `Object N/` subdocuments, bidirectional Flat ODF (`.fodt`/`.fods`/`.fodp`/`.fodg`), `<!DOCTYPE>`/XXE ban, lossless raw-copy surgical `OdfPackage.editor` | M1 | done 2026-12-14 |
| M3 | `lib/odf` security (`OdfCrypto`, `OdfSig`): all 3 ODF encryption eras (Blowfish-CFB + PBKDF2-SHA1 + SHA1/1K, AES-256-CBC W3C-pad + PBKDF2-SHA1/256 + SHA256/1K, ODF 1.4 AES-256-GCM + RFC 9106 Argon2id verified against §5.3 KAT) with DoS caps; `META-INF/documentsignatures.xml` & `macrosignatures.xml` XMLDSig + XAdES-BES over `lib/xmldsig` | M1, M2 | done 2026-12-14 |
| M4 | `lib/odf` styles, data styles, MathML & charts (`OdfStyle`, `OdfDataStyle`, `OdfMath`, `OdfChart`): full style inheritance cascade (`default-style -> parent-style -> automatic-style`), page layouts & master pages, list/outline styles, `number:*` data style compiler/formatter, W3C MathML 2.0/3.0 AST + bidirectional `FontMath` / LaTeX bridge, `<office:chart>` reader/creator/updater | M2 | done 2026-12-14 |
| M5 | Text documents read & create (`OdfOdt` Part 1): `.odt`/`.ott`/`.fodt`/`.odm` reader (headings, paragraphs, `<text:s>`/`tab`/`line-break` rules, lists & counter resolution, tables with spans/covered cells/nested tables, headers/footers, footnotes/endnotes, sections, fields, TOC/indexes, annotations, tracked changes, forms, MathML/drawings/charts) and RELAX-NG-valid ODF 1.3/1.4 creator | M4 | done 2026-12-14 |
| M6 | Text documents surgical updater (`OdfOdt` Part 2): lossless `OdtEditor` over `OdfPackage.editor` + `XmlCursor`, paragraph/table/header/footer/note/annotation/user-field edits, `acceptAllChanges`/`rejectAllChanges`, PNG/JPEG/TIFF image embedding, untouched media/macros/foreign `loext:*` raw preservation | M5 | done 2026-12-14 |
| M7 | Spreadsheets & OpenFormula (`OdfFormula`, `OdfOds` Part 1): full ODF Part 4 OpenFormula (`of:=...`) lexer/parser/AST/serializer/shifter/Excel A1 converter/SCC evaluator (~130+ functions over `calendar`/`math`/`finance`, configurable `<table:null-date>`), full `.ods`/`.ots`/`.fods` reader (all 8 `office:value-type`s, safe bounded repetition handling, named expressions, filters, validations, conditional formats, merged cells, DataPilot, comments, charts) and RELAX-NG-valid creator | M4 | done 2026-12-14 |
| M8 | Spreadsheets streaming & surgical updater (`OdfOdsStream`, `OdfOds` Part 2): $O(1)$-memory streaming `.ods` reader (`Zip.streamEntry` -> 4 KiB chunked `XmlStream.pushDecoder`, never expanding trailing repeated-row bombs) and streaming `.ods` writer (`XmlStream.writerToByteSink` -> `ZipStream` with entry-0 `mimetype` at offset 30); lossless `OdsEditor` with automatic `table:number-rows-repeated` / `table:number-columns-repeated` splitting and `recalculate` | M7 | done 2026-12-14 |
| M9 | Presentations & Drawings (`OdfDraw`, `OdfOdp`): full vector shapes (`svg:d` -> `lib/svg` `SvgPath` / `lib/geom2d`, `draw:custom-shape`, `draw:frame`, `draw:g`, `draw:connector`, `dr3d:scene` -> `lib/geom3d`), `.odp`/`.otp`/`.fodp` & `.odg`/`.otg`/`.fodg` reader (Master Page -> Layout -> Slide inheritance, notes, comments, SMIL animations/transitions), RELAX-NG-valid creator, and lossless surgical `OdpEditor` / `OdgEditor` | M4 | done 2026-12-14 |
| M10 | Three-tier validator & unified facade (`OdfValidate`, `Odf`): package (`mimetype` offset 30, manifest, encryption, signatures), semantic (styles/tables/repetitions/OpenFormula/RDF/XLink + macro/external-link security audit), direct pure-SML `lib/relaxng` RELAX NG validation; unified `Odf` facade (auto-detect, inspect, extract text, Flat XML conversion, encrypt/decrypt, sign/verify, `Pretty.doc`) | M3, M6, M8, M9 | done 2026-12-14 |
| M11 | Unit, property (`lib/test/property`), & 16 MiB fixed-heap bomb/streaming proof (`tests/runner/odf-bomb-bound.sml`, `odf/@bomb-bound`: 17-billion-cell `table:number-rows-repeated` bomb, ZIP bomb, `<!DOCTYPE>` XXE, PBKDF2/Argon2id DoS, tampered AES-GCM tag, tampered XAdES XMLDSig, and 10k-row streaming `.ods` write/read inside 16 MiB) | M10 | done 2026-12-14 |
| M12 | Conformance & live differential runner (`bin/rune-external odfconf`): embedded offline golden (`--no-oracle`), direct pure-SML `lib/relaxng` + live `/usr/bin/jing` OASIS ODF 1.3 RELAX NG 16/16 exact parity, external corpus walker (`--corpus-dir`), live `LibreOffice 24.2.7.2` headless round-trip & Calc 5/5 OpenFormula parity, and opt-in live Microsoft Office 365 Word/Excel/PowerPoint ODF 1.3 cross-vendor interop (`--office365`) | M10, M11 | done 2026-12-14 |
| M13 | Four standalone `RuneOnly` examples (`examples/odf/*`), deterministic `-O2 --count` benchmark (`tests/lib/odf/bench.sml`: `51,799,249 instructions, 41,864,200 bytes, 1,111,551 objects`), full `runedoc` pages (`docs/lib/{digest,archive,zip,xmldsig,opc,odf}` + `docs/lib/README.md`), `make check-docs`, 6-host `lib-hosts/*/digest.digest`, `bin/rune-test`, and wiring in `Makefile`/`AGENTS.md`/`tests/runner/*` | M11, M12 | done 2026-12-14 |

Parallelism in the DAG:

```mermaid
flowchart TD
  M0["M0: Roadmap & verified signatures"]
  M1["M1: digest PBKDF2 + zip dedup + archive AES-GCM + lib/xmldsig"]
  M2["M2: lib/odf package core (OdfNs, Unit, Meta, Package, FlatODF)"]
  M3["M3: lib/odf security (Blowfish/AES-CBC/AES-GCM/Argon2id + XAdES)"]
  M4["M4: lib/odf shared (Style, DataStyle, MathML, Chart)"]
  M5["M5: OdfOdt read & create"]
  M6["M6: OdfOdt surgical editor"]
  M7["M7: OdfFormula (OpenFormula) + OdfOds read & create"]
  M8["M8: OdfOdsStream + OdfOds surgical editor"]
  M9["M9: OdfDraw + OdfOdp/Odg read, create & surgical editor"]
  M10["M10: OdfValidate + Odf facade"]
  M11["M11: Unit/property tests + 16 MiB bomb/stream proof"]
  M12["M12: odfconf (Jing RNG, LibreOffice 24.2, odfvalidator, Office 365)"]
  M13["M13: Examples, --count benches, runedoc & sign-off"]

  M0 --> M1
  M1 --> M2
  M2 --> M3
  M2 --> M4
  M4 --> M5
  M5 --> M6
  M4 --> M7
  M7 --> M8
  M4 --> M9
  M3 --> M10
  M6 --> M10
  M8 --> M10
  M9 --> M10
  M10 --> M11
  M10 --> M12
  M11 --> M12
  M11 --> M13
  M12 --> M13
```

---

## The Request, and Critical Objections & Refinements

The owner's request:

> - create `rune/docs/plans/lib/odf.md` - a roadmap to add an open document format library to rune
> - covering the full spec
> - read, create and update odf files
> - test against well-known odf test suites and implementations
> - fits in with the existing rune libraries under rune/lib such as lib/xml (and refactor them if needed)

| The request asks | Answered in |
|---|---|
| Roadmap at `docs/plans/lib/odf.md` | Written in Plan mode to `/home/ruud/.opencode/plan/odf.md` for promotion to `docs/plans/lib/odf.md` |
| Covering the full spec | All 4 parts of OASIS ODF 1.2 / 1.3 (ISO/IEC 26300:2025) / 1.4: Packages (ZIP + Flat XML + Manifest + Blowfish/AES-CBC/AES-GCM/Argon2id + XMLDSig/XAdES + RDF), Schema (ODT, ODS, ODP, ODG, ODF MathML, ODC Chart, Styles, Data Styles), and OpenFormula (`of:=...`) |
| Read, create, and update ODF files | Preservation-first 3-layer architecture (`D2`), streaming (`D5`), lossless surgical editors preserving `mimetype` offset-30, splitting repeated rows/cols, and raw-copying untouched parts (`M2`, `M6`, `M8`, `M9`) |
| Test against well-known suites & implementations | Six-tier `odfconf` (`M12`): offline golden, live `/usr/bin/jing` OASIS ODF 1.2/1.3/1.4 RELAX NG schemas, OASIS/LibreOffice/ODFToolkit public corpora, live TDF `odfvalidator`, live `LibreOffice 24.2.7.2` headless round-trip & Calc formula diff, and opt-in live Office 365 ODF 1.3 interop |
| Fit with existing `lib/*` & refactor if needed | Objections 1-4, `D1`, `M1`: `lib/digest` `Pbkdf2` + retire `lib/zip/zip_crypto.sml` private SHA-1/PBKDF2; `lib/archive` AES-GCM & W3C/PKCS#7 padding; `lib/zip` `prependStoredRaw`; new shared `lib/xmldsig` deduplicating `lib/opc` & `lib/odf`; bridges to `lib/xml`, `lib/xlink`, `lib/svg`, `lib/color`, `lib/geom2d`, `lib/geom3d`, `lib/font`, `lib/calendar`, `lib/math`, `lib/finance`, `lib/png`/`jpeg`/`tiff` |

### Critical Objections and Refinements

Eight technical realities of OASIS ODF and Rune's existing codebase shape this design:

1. **Objection: Duplicating `lib/opc/opc_dsig.sml` (1,052 LOC) or `lib/zip/zip_crypto.sml`'s SHA-1/PBKDF2 inside `lib/odf` violates Rune's Rule of Two (`D1`).**
   Audit of `lib/zip/zip_crypto.sml` shows it still embeds a private 120-line
   SHA-1 and private PBKDF2-HMAC-SHA1 written before `lib/digest` gained `Sha1`.
   Meanwhile `lib/opc/opc_dsig.sml` embeds 850+ lines of general W3C XMLDSig 1.1,
   X.509 DER (`lib/asn1`), RSA PKCS#1 v1.5, and ECDSA P-256/P-384 that ODF Part 2
   section 3.5 (`META-INF/documentsignatures.xml`) needs verbatim.
   *Resolution:* In `M1`, add `Pbkdf2Fn` + `Pbkdf2Sha1/256/512` to `lib/digest`
   and delete `lib/zip/zip_crypto.sml`'s private SHA-1/PBKDF2; add AES-GCM and
   W3C/PKCS#7 padding to `lib/archive` (`ArchiveAes`); and extract **`lib/xmldsig`**
   so both `lib/opc` and `lib/odf` share one audited XMLDSig/XAdES/X.509/RSA/ECDSA
   implementation!

2. **Objection: `Zip.defaultWriteOptions` emits Extended Timestamp (`0x5455`) extra fields, which VIOLATES ODF Part 2 section 3.3 `mimetype` rules (`D1`, `D2`).**
   ODF Part 2 section 3.3 requires `"mimetype"` to be **entry 0**, `Store`
   (method 0), **zero extra fields** (`extraFieldLength = 0`), **no Data
   Descriptor** (`bit 3 = 0`), so the MIME type string begins at exact byte
   offset 38 (local header 30 bytes + 8-byte `"mimetype"`). Any extra field
   breaks `file(1)` magic detection and fails `odfvalidator`.
   *Resolution:* Add general `ZipEditor.prependStoredRaw` to `lib/zip` (`M1`),
   guaranteeing entry-0 uncompressed, zero-extra-field, zero-data-descriptor
   placement while raw-copying all untouched entries (usable by ODF, EPUB,
   Krita, and OpenRaster alike!).

3. **Objection: Naive expansion of `table:number-rows-repeated` / `table:number-columns-repeated` causes an instant 17-billion-cell OOM bomb (`D5`, `D10`).**
   Every real LibreOffice Calc `.ods` file ends each row with
   `<table:table-cell table:number-columns-repeated="16380"/>` and ends each
   sheet with `<table:table-row table:number-rows-repeated="1048500">`. Naive
   expansion explodes memory to gigabytes even on a 5 KB spreadsheet; malicious
   files repeat non-empty cells millions of times.
   *Resolution:* Keep repeated runs compact in the internal representation,
   never materialize trailing empty repeated cells/rows, enforce strict
   `maxExpandedCells`/`maxExpandedRows` caps on non-empty repetitions (proven in
   16 MiB `odf/@bomb-bound`), and split repeated rows/cells surgically inside
   `OdsEditor` when mutating a single coordinate inside a repeated span!

4. **Objection: ODF encrypts PER-ENTRY inside the ZIP (unlike OOXML's outer OLE2 CFB), and spans THREE distinct cryptographic eras (`D7`).**
   In ODF, `mimetype` and `META-INF/manifest.xml` stay unencrypted; every
   encrypted entry is **raw-DEFLATE compressed first**, then encrypted and
   stored with ZIP method `Store` (0). Real-world files span:
   - Legacy ODF 1.0-1.2: Blowfish-CFB-64 + PBKDF2-SHA1 + SHA1/1K checksum
   - Standard ODF 1.2-1.3: AES-256-CBC (W3C XML Encryption random-bytes + length
     padding) + PBKDF2-SHA1 or PBKDF2-SHA256 + SHA256/1K checksum
   - Modern ODF 1.3/1.4 (LibreOffice 24.2+): AES-256-GCM AEAD + RFC 9106 Argon2id!
   *Resolution:* Support all three eras cleanly in `OdfCrypto` (`M3`), reusing
   `ArchiveAes` (AES-CBC W3C-pad + AES-GCM) and `lib/digest` (`Pbkdf2Sha1`/`Sha256`),
   implementing pure-SML Blowfish-CFB-64 and RFC 9106 Argon2id with strict
   `maxIterations` and `maxArgon2MemoryKiB` DoS caps!

5. **Objection: ODF's normative schemas are RELAX NG (ISO/IEC 19757-2), NOT W3C XSD (`D6`).**
   Unlike OOXML (which publishes XSD schemas usable directly with Rune's
   `lib/xsd`), ODF 1.2, 1.3, and 1.4 publish normative **RELAX NG (`.rng`)**
   schemas (~18,000 lines with `<interleave>`, `<define combine="choice">`, and
   XSD datatypes). Building a full ISO/IEC 19757-2 RELAX NG engine is a
   multi-thousand-line XML roadmap of its own (`lib/relaxng`), whereas
   `/usr/bin/jing` (the official OASIS RELAX NG reference validator) is ALREADY
   installed right here on this machine alongside `LibreOffice 24.2.7.2`!
   *Resolution:* Make `OdfValidate` a rock-solid pure-SML package + semantic +
   security validator with a clean pluggable RELAX NG callback hook ready for a
   future `lib/relaxng`, and gate `odfconf` (`M12`) directly on **live
   `/usr/bin/jing`** against official OASIS ODF 1.2/1.3/1.4 `.rng` schemas plus
   TDF's official `odfvalidator`!

6. **Objection: ODF `<text:p>` whitespace collapsing (`<text:s text:c="N"/>`) is a classic subtle conformance trap (`D2`).**
   Per ODF Part 3 section 6.1.2, consecutive ASCII space characters inside
   `<text:p>` / `<text:h>` / `<text:span>` collapse to a SINGLE space; multiple
   spaces MUST be represented using `<text:s text:c="N"/>`, tabs via
   `<text:tab/>`, and line breaks via `<text:line-break/>`. Naive text writers
   silently lose indentation and spacing when opened in LibreOffice or Word!
   *Resolution:* Implement exact ODF section 6.1.2 whitespace collapsing on read
   and automatic `<text:s text:c="N"/>` / `<text:tab/>` / `<text:line-break/>`
   encoding on write!

7. **Objection: ODF Part 4 OpenFormula (`of:=...`) differs materially from Excel OOXML formulas (`D4`).**
   OpenFormula uses `of:=` prefixes, bracketed addresses `[.A1:.B5]` /
   `['Sheet 1'.A1]`, `;` argument separators, `{1;2|3;4}` array separators, `~`
   union, `!` intersection, and defaults to `1899-12-30` with **no** Lotus
   1900-02-29 bug (while supporting configurable `<table:null-date>`).
   Forcing OpenFormula through `OoxmlFormula`'s Excel-specific parser would
   introduce subtle spec bugs and couple `lib/odf` to `lib/ooxml`.
   *Resolution:* Keep `OdfFormula` cleanly inside `lib/odf` with 100% Part 4
   OpenFormula grammar and semantics (reusing `lib/calendar`, `lib/math`,
   `lib/finance`), plus explicit `toExcelA1` / `fromExcelA1` syntax converters!

8. **Objection: Explicit non-goals keep `lib/odf` clean and composable (`D12`).**
   Just like `lib/pdf` and `lib/ooxml`, full paginated WYSIWYG layout/rasterization,
   StarBasic/Python macro execution, HSQLDB/Firebird embedded `.odb` database
   engines, and network OCSP/CRL certificate revocation checks are out of scope
   (embedded macros, `.odb` sub-files, and `Configurations2/` are preserved
   losslessly byte-for-byte on update).

---

## Architecture & Key Design Decisions (`D1`-`D12`)

| ID | Decision | Recommended Choice | Alternatives Considered |
|---|---|---|---|
| **D1** | Cross-library refactors & split | Upgrade `lib/digest` (`Pbkdf2Fn` + `Pbkdf2Sha1/256/512`, Tier A 6-host; retire private SHA-1/PBKDF2 in `lib/zip/zip_crypto.sml`), `lib/archive` (`ArchiveAes` W3C-pad, PKCS#7-pad, AES-GCM), `lib/zip` (`ZipEditor.prependStoredRaw`); extract shared **`lib/xmldsig`** (`RuneOnly`, refactored out of `lib/opc/opc_dsig.sml`); add **`lib/odf`** (`RuneOnly`, `Area: Data formats`) | Duplicate XMLDSig/PBKDF2/AES-GCM inside `lib/odf` (violates Rule of Two); or merge ODF into `lib/ooxml` (wrong domain coupling) |
| **D2** | Lossless update strategy | **Preservation-first 3-layer model**: `OdfPackage.editor` over `ZipEditor` (entry-0 raw `mimetype`, raw-copy untouched media/macros/subdocs) + lossless `Xml.document`/`XmlCursor` surgical mutation preserving `loext:*` foreign markup + automatic repeated-row/col splitting | Lossy parse-to-ADT and re-serialize (destroys LibreOffice extensions, macros, forms, and styles) |
| **D3** | ODF version & Flat XML coverage | Support **ODF 1.2, 1.3 (default emit, ISO/IEC 26300:2025), and 1.4**, both Conforming and Extended classes, in **both Packaged ZIP** (`.odt`/`.ods`/`.odp`/`.odg`/`.odf`/`.odc` + templates) **and Flat XML** (`.fodt`/`.fods`/`.fodp`/`.fodg`) with lossless bidirectional conversion | ODF 1.2-only or packaged-only |
| **D4** | OpenFormula (`of:=...`) engine | Dedicated `OdfFormula` inside `lib/odf` implementing 100% ODF Part 4 OpenFormula grammar, `<table:null-date>` (`1899-12-30` default, no Lotus bug), ~130+ pure-SML functions over `lib/calendar`, `lib/math`, `lib/finance`, SCC cycle detection, plus `toExcelA1`/`fromExcelA1` converters | Coupling `lib/odf` directly to `lib/ooxml` |
| **D5** | Huge `.ods` streaming & repetition defense | $O(1)$-memory `OdfOdsStream` (4 KiB chunked `Zip.streamEntry` -> `XmlStream.pushDecoder` on read; `XmlStream.writerToByteSink` -> `ZipStream` with entry-0 `mimetype` on write); never expand trailing empty repeated cells/rows; hard `maxExpandedCells` bomb caps | Tree-only loading or naive repetition expansion (17-billion-cell OOM bomb) |
| **D6** | RELAX NG schema validation | Pure-SML `OdfValidate` (Tier 1 package/manifest/crypto/sig + Tier 2 semantic/RDF/XLink/OpenFormula/security audit + Tier 3 direct pure-SML RELAX NG validation over `lib/relaxng` (`docs/plans/lib/relaxng.md`), cross-checked against live **`/usr/bin/jing`** and TDF `odfvalidator` in `odfconf`) | External-only `jing` validation without pure-SML schema checking |
| **D7** | All 3 ODF encryption eras | Full read + create + update support for legacy Blowfish-CFB + PBKDF2-SHA1 + SHA1/1K, standard ODF 1.2/1.3 AES-256-CBC (W3C-pad) + PBKDF2-SHA1/SHA256 + SHA256/1K, and modern ODF 1.3/1.4 AES-256-GCM + RFC 9106 Argon2id (with DoS iteration & memory caps) | AES-CBC only (fails on legacy ODF 1.1 and modern LibreOffice 24.2+ ODF 1.4 files) |
| **D8** | Digital signatures & XAdES-BES | Built on shared **`lib/xmldsig`**: `META-INF/documentsignatures.xml` & `macrosignatures.xml`, RSA PKCS#1 v1.5 + ECDSA P-256/P-384, X.509 via `lib/asn1`, XAdES-BES `<xades:QualifyingProperties>`, explicit signature stripping on edit | Skipping XMLDSig or duplicating `OpcSig` |
| **D9** | Graphics, MathML & RDF integration | Bridge `svg:d`/`draw:transform` -> `lib/svg` (`SvgPath`, `SvgTransform`) & `lib/geom2d`; `dr3d:scene` -> `lib/geom3d`; colors -> `lib/color`; images -> `lib/png`/`jpeg`/`tiff`; W3C MathML 2.0/3.0 <-> `lib/font` (`FontMath.math_ast` & LaTeX); `xlink:href` -> `lib/xlink`; full `manifest.rdf` + RDFa support | Leaving shapes/math/RDF as opaque XML blobs |
| **D10** | Security defaults & bomb resistance | Default-on `<!DOCTYPE>`/XXE ban (`XmlConfig.Deny`), `Zip.iso21320Limits`, `maxExpandedCells` repetition-bomb cap, PBKDF2/Argon2id DoS caps, external-link & StarBasic macro audit, 16 MiB fixed-heap proof (`odf/@bomb-bound`) | Lenient defaults |
| **D11** | Conformance & live oracle matrix | Six-tier `bin/rune-external odfconf`: (1) offline golden (`--no-oracle`), (2) live `/usr/bin/jing` OASIS ODF 1.2/1.3/1.4 RELAX NG, (3) public corpora (OASIS, LibreOffice QA, ODFToolkit), (4) live TDF `odfvalidator`, (5) live `LibreOffice 24.2.7.2` headless round-trip & Calc formula diff, (6) opt-in live Microsoft Office 365 ODF 1.3 cross-vendor interop | Offline unit tests only |
| **D12** | Explicit non-goals | No WYSIWYG paginated raster/PDF rendering, no StarBasic/Python macro execution, no `.odb` HSQLDB/Firebird SQL engine, no network CRL/OCSP checks | Scope creep into layout/database/macro VMs |

---

## Detailed Refactor Plan for Existing Rune Libraries (`M1`)

### 1. `lib/digest` (Tier A -- Zero Dependencies, 6-Host Portable) + `lib/zip` Dedup

- Add `lib/digest/pbkdf2_sig.sml` and `lib/digest/pbkdf2_fn.sml`:
  ```sml
  (* RFC 2898 / RFC 8018 Password-Based Key Derivation Function 2 (PBKDF2).

     Area: Digests *)
  signature PBKDF2 =
  sig
    (* `derive {password, salt, iterations, dkLen}` derives a `dkLen`-byte key.
       Raises `Fail` if `iterations <= 0` or `dkLen < 0`. *)
    val derive : {
      password : Word8Vector.vector,
      salt : Word8Vector.vector,
      iterations : int,
      dkLen : int
    } -> Word8Vector.vector
  end
  ```
  - Export `signature PBKDF2`, `functor Pbkdf2Fn`, `structure Pbkdf2Sha1`,
    `structure Pbkdf2Sha256`, `structure Pbkdf2Sha512`.
  - Run `make plans` and verify 6-host `make test-lib-hosts` (`digest.digest`
    with RFC 6070 HMAC-SHA1 and RFC 7914 HMAC-SHA256 KAT vectors).
- **Retire `lib/zip/zip_crypto.sml` duplication:** Delete the private 120-line
  `structure Sha1` and private `pbkdf2Sha1` loop from `lib/zip/zip_crypto.sml`
  and call `Sha1`, `HmacSha1`, and `Pbkdf2Sha1` from `lib/digest` directly!

### 2. `lib/archive` (`RuneOnly`, `Area: Compression`)

- Extend `lib/archive/archive_aes_sig.sml` & `archive_aes.sml`:
  ```sml
  (* PKCS#7 / RFC 5652 padded AES-CBC encryption and decryption. *)
  val cbcEncryptPkcs7 : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
  val cbcDecryptPkcs7 : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* W3C XML Encryption 1.1 section 5.2 padded AES-CBC (ODF 1.2/1.3 default:
     random pad bytes followed by final 1..16 length byte). *)
  val cbcEncryptW3cPad : {key : key, iv : Word8Vector.vector, padBytes : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
  val cbcDecryptW3cPad : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* NIST SP 800-38D AES-128/192/256-GCM AEAD (ODF 1.3/1.4 LibreOffice 24.2+).
     `gcmEncrypt` returns `{ciphertext, tag}` (16-byte authentication tag).
     `gcmDecrypt` verifies `tag` in constant time via `ConstantTime.equalBytes`,
     raising `AesError` with `"AES-GCM-AUTH"` on mismatch. *)
  val gcmEncrypt : {
    key : key, iv : Word8Vector.vector, aad : Word8Vector.vector, plaintext : Word8Vector.vector
  } -> {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}

  val gcmDecrypt : {
    key : key, iv : Word8Vector.vector, aad : Word8Vector.vector,
    ciphertext : Word8Vector.vector, tag : Word8Vector.vector
  } -> Word8Vector.vector
  ```
  Verified against NIST SP 800-38D GCM Test Cases 1-16 (AES-128/192/256,
  96-bit and non-96-bit IVs, empty/non-empty AAD, and tampered tag rejection).

### 3. `lib/zip` (`RuneOnly`, `Area: Compression`)

- Extend `lib/zip/zip_editor_sig.sml` & `zip_editor.sml`:
  ```sml
  (* `prependStoredRaw ed {name, data, dosTime}` places `name` as entry 0 of
     the committed ZIP archive, stored uncompressed (`Store`, method 0) with
     zero extra fields and no Data Descriptor (required by ODF Part 2 section
     3.3 and EPUB OCF `mimetype` magic at byte offset 30). *)
  val prependStoredRaw : editor -> {
    name : string,
    data : Word8Vector.vector,
    dosTime : DateTime.plain option
  } -> unit
  ```

### 4. `lib/xmldsig` (NEW Shared `RuneOnly` Library, `Area: XML and Web`)

- `lib/xmldsig/library.build`:
  `requires binary collections unicode encoding uri digest calendar xml asn1 end`
  `exports (signature XML_DSIG, structure XmlDsig)`
- Consolidates all general W3C XMLDSig 1.1 + XAdES-BES + X.509 (`lib/asn1`) +
  pure-SML `IntInf.int` RSA PKCS#1 v1.5 and ECDSA P-256/P-384 signing and
  verification currently living in `lib/opc/opc_dsig.sml`:
  - `transform_hook = string * Xml.element * Word8Vector.vector -> Word8Vector.vector option`
    so `lib/opc` injects its OPC Relationship Transform cleanly and `lib/odf`
    uses standard C14N / Exc-C14N + XAdES-BES (`<xades:QualifyingProperties>`)!
- Refactor `lib/opc/opc_dsig.sml` to delegate directly to `XmlDsig`, verifying
  all existing `lib/opc/*` and `ooxmlconf` XMLDSig tests pass with zero
  breaking changes!

---

## Preservation-First Lossless ODF Update Invariants

1. **Entry-0 `mimetype` Offset-30 Invariant:**
   `OdfPackage.editor` always commits `mimetype` first via
   `ZipEditor.prependStoredRaw` (uncompressed `Store`, zero extra fields, no
   Data Descriptor, no trailing newline) -- verified by byte-level assertion in
   `OdfValidate` and live `odfvalidator`!
2. **Automatic `META-INF/manifest.xml` Reconciliation:**
   Adding, replacing, encrypting, or removing any package entry updates
   `META-INF/manifest.xml` atomically (preserving `manifest:version`,
   `manifest:preferred-view-mode`, and untouched subdocument entries).
3. **Zero-Recompression Raw Copy (`ZipEditor`):**
   Untouched `Pictures/*`, `Thumbnails/thumbnail.png`, `Basic/*` StarBasic
   macros, `Configurations2/*`, embedded `Object N/*` subdocuments, and
   unmodified XML parts (`styles.xml`, `settings.xml`, `meta.xml`) are copied
   compressed byte-for-byte with zero recompression.
4. **ODF Extended Foreign Markup & `settings.xml` Preservation:**
   Unknown `loext:*` / `calcext:*` / `calligra:*` elements and attributes,
   `<config:config-item-set>` trees in `settings.xml`, and `manifest.rdf` RDF
   triples are preserved verbatim across surgical edits.
5. **ODF Text Whitespace Encoding (`<text:s text:c="N"/>`):**
   Writing text into `<text:p>` / `<text:h>` / `<text:span>` automatically
   encodes runs of 2+ spaces as `" "` + `<text:s text:c="N-1"/>`, `"\t"` as
   `<text:tab/>`, and `"\n"` as `<text:line-break/>`, matching ODF Part 3 section 6.1.2!
6. **Spreadsheet Repeated Row/Column Splitting (`OdsEditor`):**
   Editing cell `(r, c)` inside a `<table:table-row table:number-rows-repeated="100">`
   or `<table:table-cell table:number-columns-repeated="50">` cleanly splits the
   repeated element into `[before-span, mutated-element, after-span]` so no
   adjacent cells are corrupted and trailing empty spans remain compact!
7. **Digital Signature Invalidation Policy:**
   Mutating any signed package strips stale `META-INF/documentsignatures.xml`
   (unless re-signed via `OdfPackage.signEditor`), never emitting silently
   broken signatures.

---

## Public Signatures (Pure SML '97)

### Library 1: `lib/xmldsig` (`lib/xmldsig/xmldsig_sig.sml`)

```sml
(* W3C XML Digital Signatures 1.1 (`xmldsig-core1`), ETSI XAdES-BES
   (`QualifyingProperties`), X.509 DER inspection (`lib/asn1`), and pure-SML
   RSA PKCS#1 v1.5 and deterministic ECDSA P-256/P-384 signing and verification.
   Shared by `lib/opc` and `lib/odf`.

   Area: XML and Web *)
signature XML_DSIG =
sig
  datatype digest_alg = DSha1 | DSha256 | DSha384 | DSha512

  datatype sig_alg =
      RsaSha1 | RsaSha256 | RsaSha384 | RsaSha512
    | EcdsaSha256 | EcdsaSha384

  datatype public_key =
      PubRsa of {n : IntInf.int, e : IntInf.int}
    | PubEcdsaP256 of {x : IntInf.int, y : IntInf.int}
    | PubEcdsaP384 of {x : IntInf.int, y : IntInf.int}
    | PubUnknown of string

  type cert_info = {
    subject : string,
    issuer : string,
    serialHex : string,
    notBefore : DateTime.instant option,
    notAfter : DateTime.instant option,
    publicKey : public_key,
    der : Word8Vector.vector
  }

  datatype private_key =
      RsaKey of {n : IntInf.int, e : IntInf.int, d : IntInf.int}
    | EcdsaP256Key of {d : IntInf.int}
    | EcdsaP384Key of {d : IntInf.int}
    | Pkcs8Der of Word8Vector.vector

  (* Parsed XAdES-BES qualifying properties when present. *)
  type xades_info = {
    signingTime : DateTime.instant option,
    certDigestHex : string option
  }

  datatype verify_status =
      Valid
    | DigestMismatch of {reference : string}
    | SignatureInvalid of string
    | UnsupportedAlgorithm of string
    | MalformedSignature of string

  (* Custom `<ds:Transform>` hook receiving `(algorithmUri, transformElem, inputBytes)`. *)
  type transform_hook = string * Xml.element * Word8Vector.vector -> Word8Vector.vector option

  type verify_result = {
    signatureId : string option,
    algorithm : sig_alg,
    signingTime : DateTime.instant option,
    xades : xades_info option,
    signedUris : string list,
    certificates : cert_info list,
    status : verify_status
  }

  exception SigError of string

  val digestBytes : digest_alg * Word8Vector.vector -> Word8Vector.vector
  val digestUri : digest_alg -> string
  val parseDigestUri : string -> digest_alg option
  val sigUri : sig_alg -> string
  val parseSigUri : string -> sig_alg option
  val sigDigestAlg : sig_alg -> digest_alg

  val parseCertDer : Word8Vector.vector -> cert_info
  val makeSelfSignedCertDer : {subjectCn : string, privateKey : private_key} -> Word8Vector.vector
  val signBytes : sig_alg * private_key * Word8Vector.vector -> Word8Vector.vector
  val verifyBytes : sig_alg * public_key * Word8Vector.vector * Word8Vector.vector -> bool

  val verifySignatureElement : {
    sigElem : Xml.element,
    inheritedNs : (string option * string) list,
    resolveUri : string -> Word8Vector.vector option,
    customTransforms : transform_hook list
  } -> verify_result

  val buildXadesObject : {
    signatureId : string,
    signingTime : DateTime.instant,
    certificateDer : Word8Vector.vector,
    digestAlg : digest_alg
  } -> Xml.element * string
end
```

---

### Library 2: `lib/odf` (`library.build`)

```text
requires binary collections unicode encoding uri digest random calendar compress pretty xml xlink svg css color geom2d geom3d image png jpeg tiff math finance font archive zip asn1 xmldsig end
exports (signature ODF_NS, structure OdfNs,
         signature ODF_UNIT, structure OdfUnit,
         signature ODF_META, structure OdfMeta,
         signature ODF_CRYPTO, structure OdfCrypto,
         signature ODF_SIG, structure OdfSig,
         signature ODF_PACKAGE, structure OdfPackage,
         signature ODF_STYLE, structure OdfStyle,
         signature ODF_DATA_STYLE, structure OdfDataStyle,
         signature ODF_MATH, structure OdfMath,
         signature ODF_CHART, structure OdfChart,
         signature ODF_DRAW, structure OdfDraw,
         signature ODF_FORMULA, structure OdfFormula,
         signature ODF_ODT, structure OdfOdt,
         signature ODF_ODS, structure OdfOds,
         signature ODF_ODS_STREAM, structure OdfOdsStream,
         signature ODF_ODP, structure OdfOdp,
         signature ODF_VALIDATE, structure OdfValidate,
         signature ODF, structure Odf)
```

#### 2.1 `ODF_NS` (`lib/odf/odf_ns_sig.sml`)

```sml
(* OASIS OpenDocument 1.0/1.1/1.2/1.3/1.4 namespace, MIME media-type,
   version, and foreign-extension (`loext:`, `calcext:`) registry.

   Area: Data formats *)
signature ODF_NS =
sig
  datatype odf_version = V1_0 | V1_1 | V1_2 | V1_3 | V1_4

  datatype doc_kind =
      Text            (* .odt / .fodt *)
    | TextTemplate    (* .ott *)
    | TextMaster      (* .odm *)
    | Spreadsheet     (* .ods / .fods *)
    | SpreadsheetTemplate (* .ots *)
    | Presentation    (* .odp / .fodp *)
    | PresentationTemplate (* .otp *)
    | Graphics        (* .odg / .fodg *)
    | GraphicsTemplate (* .otg *)
    | Formula         (* .odf *)
    | Chart           (* .odc *)
    | Image           (* .odi *)
    | Database        (* .odb *)
    | OtherOdf of string

  val versionToString : odf_version -> string
  val parseVersion : string -> odf_version option
  val mimeTypeOf : doc_kind -> string
  val kindFromMimeType : string -> doc_kind

  (* Standard ODF XML namespace URIs *)
  val nsOffice : string
  val nsStyle : string
  val nsText : string
  val nsTable : string
  val nsDraw : string
  val nsFo : string
  val nsXlink : string
  val nsDc : string
  val nsMeta : string
  val nsNumber : string
  val nsSvg : string
  val nsChart : string
  val nsDr3d : string
  val nsMath : string
  val nsForm : string
  val nsScript : string
  val nsConfig : string
  val nsAnim : string
  val nsSmil : string
  val nsPresentation : string
  val nsManifest : string
  val nsDsig : string
  val nsOf : string
  val nsRdf : string
  val nsPkg : string
  val nsOdfRdf : string
  val nsLoext : string
  val nsCalcext : string
end
```

#### 2.2 `ODF_UNIT` (`lib/odf/odf_unit_sig.sml`)

```sml
(* Exact CSS/XSL-FO length, angle, percentage, ISO 8601 duration, and `lib/color`
   codecs for OpenDocument properties.

   Area: Data formats *)
signature ODF_UNIT =
sig
  datatype unit_kind = Cm | Mm | In | Pt | Pc | Px | Em | Pct
  type length = {value : real, unit : unit_kind}

  val parseLength : string -> length option
  val formatLength : length -> string
  val toPt : length -> real
  val toMm : length -> real
  val toIn : length -> real

  val parseColor : string -> Color.t option
  val formatColor : Color.t -> string

  (* ISO 8601 duration (`PT1H23M45.5S` / `P2DT3H`) used by `office:time-value` and `meta:editing-duration`. *)
  val parseIsoDuration : string -> DateTime.duration option
  val formatIsoDuration : DateTime.duration -> string
end
```

#### 2.3 `ODF_META` (`lib/odf/odf_meta_sig.sml`)

```sml
(* ODF Part 3 section 4 Metadata (`meta.xml`), `settings.xml` config trees,
   and Part 2 section 3.6 `manifest.rdf` / RDFa metadata codecs.

   Area: Data formats *)
signature ODF_META =
sig
  datatype user_value =
      UserString of string
    | UserFloat of real
    | UserDate of DateTime.instant
    | UserTime of DateTime.duration
    | UserBool of bool

  type user_defined = {name : string, value : user_value}

  type statistics = {
    tableCount : int option,
    imageCount : int option,
    objectCount : int option,
    pageCount : int option,
    paragraphCount : int option,
    wordCount : int option,
    characterCount : int option,
    cellCount : int option
  }

  type metadata = {
    generator : string option,
    title : string option,
    description : string option,
    subject : string option,
    keywords : string list,
    initialCreator : string option,
    creator : string option,
    printedBy : string option,
    creationDate : DateTime.instant option,
    date : DateTime.instant option,
    printDate : DateTime.instant option,
    language : string option,
    editingCycles : int option,
    editingDuration : DateTime.duration option,
    templateHref : string option,
    statistics : statistics option,
    userDefined : user_defined list
  }

  val emptyMeta : metadata
  val parseMeta : Xml.document -> metadata
  val writeMeta : OdfNs.odf_version -> metadata -> Xml.document

  (* RDF metadata manifest (`manifest.rdf`) entries. *)
  type rdf_part = {
    path : string,
    rdfType : string,
    about : string option
  }

  val parseManifestRdf : Xml.document -> rdf_part list
  val writeManifestRdf : rdf_part list -> Xml.document
end
```

#### 2.4 `ODF_CRYPTO` (`lib/odf/odf_crypto_sig.sml`)

```sml
(* OASIS ODF Part 2 section 3.4 & 4.8 per-entry package encryption across all
   three ODF cryptographic eras:
   - Legacy ODF 1.0-1.2: Blowfish-CFB-64 + PBKDF2-HMAC-SHA1 + SHA1/1K
   - Standard ODF 1.2-1.3: AES-256-CBC (W3C pad) + PBKDF2-SHA1/SHA256 + SHA256/1K
   - Modern ODF 1.3/1.4 (LibreOffice 24.2+): AES-256-GCM + RFC 9106 Argon2id

   Area: Data formats *)
signature ODF_CRYPTO =
sig
  datatype cipher_alg =
      BlowfishCfb
    | Aes128Cbc
    | Aes192Cbc
    | Aes256Cbc
    | Aes256Gcm

  datatype kdf_alg =
      Pbkdf2Sha1 of {iterations : int}
    | Pbkdf2Sha256 of {iterations : int}
    | Argon2id of {iterations : int, memoryKiB : int, lanes : int}

  datatype start_key_alg = StartSha1 | StartSha256 | StartNone

  datatype checksum_alg = ChecksumSha1_1K | ChecksumSha256_1K | ChecksumNone

  type entry_encryption = {
    cipher : cipher_alg,
    kdf : kdf_alg,
    startKey : start_key_alg,
    checksum : checksum_alg,
    checksumBytes : Word8Vector.vector option,
    salt : Word8Vector.vector,
    iv : Word8Vector.vector,
    keySize : int,
    uncompressedSize : IntInf.int
  }

  type decrypt_limits = {
    maxPbkdf2Iterations : int,
    maxArgon2MemoryKiB : int,
    maxArgon2Iterations : int,
    maxUncompressedBytes : IntInf.int option
  }

  val defaultDecryptLimits : decrypt_limits

  type encrypt_profile = {
    cipher : cipher_alg,
    kdf : kdf_alg,
    rngSeed : Word64.word option
  }

  (* ODF 1.3 widely interoperable default: AES-256-CBC + PBKDF2-SHA256 (100,000 iters). *)
  val odf13DefaultProfile : encrypt_profile

  (* ODF 1.4 / LibreOffice 24.2+ modern AEAD default: AES-256-GCM + Argon2id (t=3, m=65536 KiB, p=4). *)
  val odf14AeadProfile : encrypt_profile

  datatype error_kind =
      UnsupportedAlgorithm
    | CorruptEncryptionData
    | LimitExceeded
    | WrongPassword
    | IntegrityCheckFailed

  exception OdfCryptoError of {kind : error_kind, message : string}

  (* Pure-SML RFC 9106 Argon2id KDF (exposed for direct KAT verification). *)
  val argon2id : {
    password : Word8Vector.vector,
    salt : Word8Vector.vector,
    iterations : int,
    memoryKiB : int,
    lanes : int,
    dkLen : int
  } -> Word8Vector.vector

  val parseEncryptionData : Xml.element -> entry_encryption
  val writeEncryptionData : entry_encryption -> Xml.element

  val encryptEntry : encrypt_profile -> {password : string, plaintext : Word8Vector.vector} -> {ciphertext : Word8Vector.vector, meta : entry_encryption}
  val decryptEntry : decrypt_limits -> {password : string, ciphertext : Word8Vector.vector, meta : entry_encryption} -> Word8Vector.vector
end
```

#### 2.5 `ODF_SIG` (`lib/odf/odf_sig_sig.sml`)

```sml
(* OASIS ODF Part 2 section 3.5 & 5 Digital Signatures (`META-INF/documentsignatures.xml`
   and `META-INF/macrosignatures.xml`) with XAdES-BES over `lib/xmldsig`.

   Area: Data formats *)
signature ODF_SIG =
sig
  val documentSignaturesPath : string
  val macroSignaturesPath : string

  val parseAndVerify : {
    sigDoc : Xml.document,
    readEntry : string -> Word8Vector.vector option
  } -> XmlDsig.verify_result list

  val createDocumentSignatures : {
    version : OdfNs.odf_version,
    algorithm : XmlDsig.sig_alg,
    privateKey : XmlDsig.private_key,
    certificateDer : Word8Vector.vector,
    signingTime : DateTime.instant option,
    includeXades : bool,
    entries : (string * Word8Vector.vector) list
  } -> Xml.document
end
```

#### 2.6 `ODF_PACKAGE` (`lib/odf/odf_package_sig.sml`)

```sml
(* OASIS ODF Part 2 Package container: ZIP (`mimetype` at byte offset 30),
   `META-INF/manifest.xml`, per-entry encryption, embedded subdocuments
   (`Object N/`), XMLDSig/XAdES, bidirectional Flat XML ODF, and lossless
   surgical editor over `ZipEditor`.

   Area: Data formats *)
signature ODF_PACKAGE =
sig
  type package
  type editor

  type manifest_entry = {
    fullPath : string,
    mediaType : string,
    version : OdfNs.odf_version option,
    size : IntInf.int option,
    preferredViewMode : string option,
    encryption : OdfCrypto.entry_encryption option
  }

  datatype error_kind =
      NotAnOdfPackage
    | InvalidMimetypeEntry
    | MissingManifest
    | CorruptManifest
    | EntryNotFound of string
    | PasswordRequired
    | ForbiddenDoctype of string
    | XmlError of XmlPos.error
    | ZipError of Zip.error_kind
    | CryptoError of OdfCrypto.error_kind
    | SecurityLimitExceeded
    | IoError

  exception OdfError of {kind : error_kind, entry : string option, message : string}

  type read_options = {
    zipLimits : Zip.limits,
    xmlConfig : XmlConfig.config,
    forbidDoctype : bool,
    password : string option,
    decryptLimits : OdfCrypto.decrypt_limits
  }

  val defaultReadOptions : read_options
  val lenientReadOptions : read_options

  type write_options = {
    zipOptions : Zip.write_options,
    xmlWriteConfig : Xml.write_config,
    stripSignaturesOnEdit : bool,
    encrypt : (OdfCrypto.encrypt_profile * string) option
  }

  val defaultWriteOptions : write_options
  val reproducibleWriteOptions : write_options

  (* Opening, Flat XML & Inspection *)
  val openBytes : Word8Vector.vector -> package
  val openBytesWith : read_options -> Word8Vector.vector -> package
  val openFile : string -> package
  val openFileWith : read_options -> string -> package
  val fromFlatXml : Xml.document -> package
  val toFlatXml : package -> Xml.document
  val close : package -> unit
  val withPackage : string -> (package -> 'a) -> 'a

  val kindOf : package -> OdfNs.doc_kind
  val versionOf : package -> OdfNs.odf_version
  val mimeType : package -> string
  val isEncrypted : package -> bool
  val manifestEntries : package -> manifest_entry list
  val hasEntry : package * string -> bool
  val readEntryBytes : package * string -> Word8Vector.vector
  val readEntryXml : package * string -> Xml.document
  val streamEntry : package * string * (Word8VectorSlice.slice -> unit) -> unit
  val metadata : package -> OdfMeta.metadata option
  val subdocuments : package -> (string * string) list
  val verifySignatures : package -> XmlDsig.verify_result list
  val toPretty : package -> unit Pretty.doc

  (* Creation & Lossless Surgical Editor *)
  val emptyEditor : {kind : OdfNs.doc_kind, version : OdfNs.odf_version} -> editor
  val editPackage : package -> editor
  val editBytes : Word8Vector.vector -> editor
  val editFile : string -> editor
  val closeEditor : editor -> unit

  val setEntryBytes : editor -> {path : string, mediaType : string, data : Word8Vector.vector} -> unit
  val setEntryXml : editor -> {path : string, mediaType : string, doc : Xml.document} -> unit
  val removeEntry : editor -> string -> bool
  val setMetadata : editor -> OdfMeta.metadata -> unit
  val signEditor : editor -> {
    algorithm : XmlDsig.sig_alg,
    privateKey : XmlDsig.private_key,
    certificateDer : Word8Vector.vector,
    signingTime : DateTime.instant option,
    includeXades : bool
  } -> unit

  val commitToBytes : write_options -> editor -> Word8Vector.vector
  val commitToFile : write_options -> editor -> string -> unit
  val commitAtomic : write_options -> editor -> string -> unit
  val commitToFlatXml : editor -> Xml.document
end
```

#### 2.7 `ODF_STYLE` & `ODF_DATA_STYLE` (`odf_style_sig.sml`, `odf_data_style_sig.sml`)

```sml
(* ODF Part 3 sections 16-20 Style Registry, Inheritance Cascade
   (`default-style -> parent-style -> automatic-style`), Master Pages,
   Page Layouts, List Styles, and Font Face Declarations.

   Area: Data formats *)
signature ODF_STYLE =
sig
  datatype style_family =
      FamParagraph | FamText | FamSection | FamTable | FamTableColumn
    | FamTableRow | FamTableCell | FamGraphic | FamPresentation
    | FamDrawingPage | FamChart | FamRuby | FamOther of string

  type text_props = {
    fontName : string option,
    fontSizePt : real option,
    bold : bool option,
    italic : bool option,
    underline : string option,
    strike : string option,
    color : Color.t option,
    backgroundColor : Color.t option,
    language : string option,
    country : string option
  }

  type para_props = {
    align : string option,
    marginTopPt : real option,
    marginBottomPt : real option,
    marginLeftPt : real option,
    marginRightPt : real option,
    textIndentPt : real option,
    lineHeight : string option,
    breakBefore : string option,
    keepWithNext : bool option,
    backgroundColor : Color.t option
  }

  type page_layout = {
    name : string,
    widthMm : real,
    heightMm : real,
    landscape : bool,
    marginTopMm : real,
    marginBottomMm : real,
    marginLeftMm : real,
    marginRightMm : real
  }

  type master_page = {
    name : string,
    pageLayoutName : string option,
    nextStyleName : string option,
    headerXml : Xml.element option,
    footerXml : Xml.element option
  }

  type style_def = {
    name : string,
    displayName : string option,
    family : style_family,
    parentStyleName : string option,
    dataStyleName : string option,
    masterPageName : string option,
    isDefault : bool,
    isAutomatic : bool,
    textProps : text_props,
    paraProps : para_props,
    raw : Xml.element option
  }

  type style_sheet

  val emptyStyleSheet : style_sheet
  val parseStyleSheet : {stylesXml : Xml.document option, contentXml : Xml.document option} -> style_sheet
  val findStyle : style_sheet * style_family * string -> style_def option
  val resolveTextProps : style_sheet * style_family * string option -> text_props
  val resolveParaProps : style_sheet * string option -> para_props
  val pageLayouts : style_sheet -> page_layout list
  val masterPages : style_sheet -> master_page list
end

(* ODF Part 3 section 16.29 `number:*` Data Style Compiler and Formatter.

   Area: Data formats *)
signature ODF_DATA_STYLE =
sig
  type data_style
  type registry

  val emptyRegistry : registry
  val parseRegistry : {stylesXml : Xml.document option, contentXml : Xml.document option} -> registry
  val find : registry * string -> data_style option
  val formatNumber : data_style -> real -> string
  val formatDate : data_style -> DateTime.plain -> string
  val formatDuration : data_style -> DateTime.duration -> string
  val formatBool : data_style -> bool -> string
end
```

#### 2.8 `ODF_MATH`, `ODF_CHART`, `ODF_DRAW`, `ODF_FORMULA`

```sml
(* W3C MathML 2.0/3.0 Presentation Markup embedded in ODF (`Object N/content.xml`
   or `.odf`) bridged bidirectionally to `lib/font` `FontMath.math_ast` & LaTeX.

   Area: Data formats *)
signature ODF_MATH =
sig
  datatype mathml =
      Mi of string | Mn of string | Mo of string | Mtext of string | Mspace
    | Mrow of mathml list
    | Mfrac of {num : mathml, den : mathml, linethickness : string option}
    | Msqrt of mathml list
    | Mroot of {base : mathml, index : mathml}
    | Msub of {base : mathml, sub : mathml}
    | Msup of {base : mathml, sup : mathml}
    | Msubsup of {base : mathml, sub : mathml, sup : mathml}
    | Munder of {base : mathml, under : mathml}
    | Mover of {base : mathml, over : mathml}
    | Munderover of {base : mathml, under : mathml, over : mathml}
    | Mfenced of {openDelim : string, closeDelim : string, separators : string, items : mathml list}
    | Mtable of mathml list list
    | Mstyle of {variant : string option, children : mathml list}
    | MRaw of Xml.element

  val parseDocument : Xml.document -> mathml
  val writeDocument : mathml -> Xml.document
  val toPlainText : mathml -> string
  val toFontMath : mathml -> FontMath.math_ast
  val fromFontMath : FontMath.math_ast -> mathml
  val fromLatex : string -> mathml
end

(* OASIS ODF Part 3 section 11 Charts (`<office:chart>` / `.odc` / `Object N/`).

   Area: Data formats *)
signature ODF_CHART =
sig
  type series = {
    label : string option,
    valuesRange : string option,
    values : real list,
    styleName : string option
  }

  type chart = {
    chartClass : string,
    title : string option,
    subtitle : string option,
    categories : string list,
    series : series list,
    raw : Xml.document option
  }

  val parse : Xml.document -> chart
  val write : OdfNs.odf_version -> chart -> Xml.document
  val updateSeriesValues : {seriesIdx : int, values : real list} -> chart -> chart
end

(* OASIS ODF Part 3 section 10 Drawing Shapes & 3D Scenes (`draw:*`, `dr3d:*`),
   bridging `svg:d` to `lib/svg` `SvgPath` / `lib/geom2d` and `dr3d:scene` to `lib/geom3d`.

   Area: Data formats *)
signature ODF_DRAW =
sig
  type box_mm = {x : real, y : real, width : real, height : real}

  datatype shape =
      Rect of {name : string option, styleName : string option, box : box_mm, text : string option, raw : Xml.element option}
    | Ellipse of {name : string option, styleName : string option, box : box_mm, text : string option, raw : Xml.element option}
    | Line of {name : string option, x1 : real, y1 : real, x2 : real, y2 : real, raw : Xml.element option}
    | Path of {name : string option, box : box_mm, viewBox : string option, svgD : string, segs : Geom2d.segment list, raw : Xml.element option}
    | CustomShape of {name : string option, box : box_mm, shapeType : string option, text : string option, raw : Xml.element option}
    | Frame of {name : string option, styleName : string option, presentationClass : string option, box : box_mm,
                text : string option, imageHref : string option, objectHref : string option, tableXml : Xml.element option, raw : Xml.element option}
    | Group of {name : string option, children : shape list, raw : Xml.element option}
    | Scene3d of {name : string option, box : box_mm, raw : Xml.element}
    | OtherShape of Xml.element

  val parseShapes : Xml.element -> shape list
  val extractShapeText : shape -> string
  val probeImageMm : Word8Vector.vector -> {mediaType : string, extension : string, widthMm : real, heightMm : real} option
end

(* OASIS ODF Part 4 OpenFormula (`of:=...`) lexer, parser, AST, serializer,
   relative shifter, Excel A1 syntax converter, and pure-SML evaluator.

   Area: Data formats *)
signature ODF_FORMULA =
sig
  type cell_ref = {
    sheet : string option,
    sheetAbs : bool,
    col : int,
    row : int,
    colAbs : bool,
    rowAbs : bool
  }

  datatype area_ref =
      SingleCell of cell_ref
    | CellRange of {topLeft : cell_ref, bottomRight : cell_ref}

  datatype formula_error =
      ErrDiv0 | ErrValue | ErrRef | ErrName | ErrNum | ErrNA | ErrNull | ErrCode of int

  datatype value =
      VEmpty | VNum of real | VStr of string | VBool of bool
    | VErr of formula_error | VArray of value list list

  datatype expr =
      ENum of real | EStr of string | EBool of bool | EErr of formula_error
    | ERef of area_ref | EName of string | EArray of expr list list
    | EUnary of string * expr | EBinary of string * expr * expr | EPostfix of string * expr
    | ECall of string * expr list | EMissingArg

  exception FormulaError of {offset : int, message : string}

  val parse : string -> expr
  val toString : expr -> string          (* canonical `of:=...` *)
  val toExcelA1 : expr -> string         (* convert OpenFormula AST to Excel A1 formula *)
  val fromExcelA1 : string -> expr       (* convert Excel A1 formula to OpenFormula AST *)
  val shift : {dRow : int, dCol : int} -> expr -> expr

  type eval_env = {
    currentSheet : string,
    currentCell : {row : int, col : int},
    nullDate : CivilDate.t,              (* ODF default: 1899-12-30, no Lotus bug! *)
    resolveCell : string * int * int -> value,
    resolveName : string -> expr option
  }

  val eval : eval_env -> expr -> value
  val errorToString : formula_error -> string
end
```

#### 2.9 `ODF_ODT`, `ODF_ODS`, `ODF_ODS_STREAM`, `ODF_ODP`, `ODF_VALIDATE`, `ODF`

*(Following the exact same clean `fromPackage` / `openBytes` / `openFile` /
`createEditor` / `edit*` / surgical operations / `commitToBytes` / `commitToFile` /
`commitAtomic` / `commitToFlatXml` ergonomics as `OoxmlDocx`, `OoxmlXlsx`,
`OoxmlXlsxStream`, `OoxmlPptx`, `OoxmlValidate`, and `Ooxml`:)*

- **`ODF_ODT`**: `bodyBlocks` (headings, paragraphs with `<text:s>`/`tab`/`line-break` fidelity, lists, tables with spans/covered cells, sections, TOC/indexes), `styleSheet`, `headers`/`footers`, `footnotes`/`endnotes`, `annotations`, `trackedChanges`, `userFields`, `extractText`, `OdtEditor` (`appendHeading`, `appendParagraph`, `appendList`, `appendTable`, `setTableCellText`, `replaceText`, `setUserField`, `addImage`, `addAnnotation`, `addFootnote`, `setHeader`, `setFooter`, `acceptAllChanges`, `rejectAllChanges`)!
- **`ODF_ODS`**: `sheets`, `findSheet`, `nullDateOf`, `namedExpressions`, `styleSheet`, `dataStyles`, `readSheetCells` (safe bounded repetition!), `readCell`, `formatCell`, `evaluateCell`, `sheetComments`, `sheetCharts`, `sheetDrawings`, `OdsEditor` (`addSheet`, `renameSheet`, `removeSheet`, `setCell`, `setFormula`, `clearCell`, `mergeCells`, `setNamedRange`, `addComment`, `recalculate` -- with automatic repeated row/column splitting!)!
- **`ODF_ODS_STREAM`**: `foldRows`, `appRows` (4 KiB chunked `Zip.streamEntry` -> `XmlStream.pushDecoder`, never expanding trailing empty repetitions!), `writeToFile`, `writeToBytes`, `beginSheet`, `writeRow`, `endSheet`, `finishWriter` (guaranteeing entry-0 `mimetype` at offset 30 in O(1) memory)!
- **`ODF_ODP`**: handles BOTH Presentations (`.odp`/`.otp`/`.fodp`) AND Drawings (`.odg`/`.otg`/`.fodg`)! `pages`, `masters`, `resolveShapeBox`, `extractText`, `OdpEditor` (`addBlankPage`, `addTitleAndBodySlide`, `clonePage`, `removePage`, `reorderPages`, `setSlideNotes`, `replaceText`, `addShape`, `addImage`)!
- **`ODF_VALIDATE`**: `validate`, `validateWithRng` (pluggable RELAX NG callback), `auditSecurity` (external `xlink:href` links, StarBasic `Basic/` scripts, forms/event listeners, XMLDSig/XAdES reports)!
- **`ODF`**: `detectKind`, `summarize`, `extractText`, `toFlatXml`, `fromFlatXml`, `toPretty`!

---

## Verification, Conformance & Six-Tier Multi-Engine Testing Plan (`M11`-`M12`)

### 1. Six-Tier Conformance Runner: `bin/rune-external odfconf`

| Tier | Mode / Flag | Tools & Corpora | What It Verifies |
|---|---|---|---|
| **1. Offline Golden** | `--no-oracle` (runs in `make check`!) | 12+ embedded golden + negative fixtures in `tests/runner/odfconf.sml` | ODF 1.2/1.3/1.4 packaged `.odt`/`.ods`/`.odp`/`.odg`/`.odf` & flat `.fodt`/`.fods`/`.fodp`/`.fodg`, `mimetype` byte-offset-30 check, all 3 encryption eras (Blowfish-CFB, AES-256-CBC W3C-pad + PBKDF2-SHA256, AES-256-GCM + Argon2id), XMLDSig + XAdES-BES, `manifest.rdf`, `<text:s>` whitespace, OpenFormula (`of:=...`), repeated row/col splitting, surgical lossless edits |
| **2. Live OASIS RELAX NG (`jing`)** | `--rng-dir DIR` (live via `/usr/bin/jing 20220510`!) | Official OASIS `OpenDocument-v1.3-schema.rng`, `OpenDocument-v1.3-manifest-schema.rng`, `OpenDocument-v1.3-dsig-schema.rng` (and 1.2/1.4 `.rng`) | Every `.odt`, `.ods`, `.odp`, `.odg`, `.fodt`, `.fods`, `.fodp` created OR surgically edited by Rune validates with **0 RELAX NG errors**! |
| **3. Public ODF Test Corpora** | `--corpus-dir DIR` | OASIS ODF / OpenFormula Conformance Suite, LibreOffice QA (`sw`/`sc`/`sd`/`xmloff`), TDF ODF Toolkit (`odftoolkit`) test resources | Open + inspect + extract text across hundreds of real-world ODF 1.0-1.4 files (valid, encrypted, signed, flat, and deliberately malformed rejected safely with zero crashes) |
| **4. Live TDF `odfvalidator`** | `--odfvalidator-jar PATH` (OpenJDK 21) | The Document Foundation's official `odfvalidator` JAR | Full OASIS package + manifest + RELAX NG + MathML + XMLDSig conformance verdict (`0 errors`) on Rune-created and Rune-edited packages |
| **5. Live `LibreOffice 24.2.7.2`** | `--libreoffice` (ALREADY INSTALLED at `/usr/bin/libreoffice`!) | `/usr/bin/libreoffice --headless --convert-to` | Bidirectional round-trip: Rune -> LibreOffice 24.2 (zero errors, live Calc formula recalculation diff against `OdfFormula`, convert to `.ods`/`.odt`/`.odp`/`.fodt`/`.pdf`) -> Rune re-opens & verifies; LibreOffice 24.2 -> Rune surgical edit -> LibreOffice 24.2 + `jing` (**0 errors**)! |
| **6. Opt-in Live Office 365 ODF 1.3** | `--office365` | Host Microsoft Office 365 (`16.0.20625.20206`) via hygienic local-`%TEMP%` PowerShell COM | Cross-vendor verification that Microsoft Word/Excel/PowerPoint 365 open Rune's `.odt`/`.ods`/`.odp` cleanly with zero repair prompts and matching Calc/Excel formula evaluations! |

### 2. Property Suites, 16 MiB Bomb Proof, Benchmarks & Examples

- **Property suites (`tests/lib/odf/props.sml`):**
  - `Pbkdf2Sha1/256/512`, `ArchiveAes.gcmEncrypt/gcmDecrypt`, and `OdfCrypto.argon2id` round-trip & tamper-detection properties.
  - `OdfOdt` `<text:s>`/`tab`/`line-break` whitespace round-trip on arbitrary strings with multi-space runs.
  - `OdfFormula` `parse (toString e) = e`, `fromExcelA1`/`toExcelA1` round-trip, and `shift` inverse laws.
  - `OdfPackage` Flat XML (`fromFlatXml (toFlatXml p)`) round-trip & byte-offset-30 `mimetype` invariant under arbitrary edits.
- **16 MiB Fixed-Heap Bomb & Streaming Proof (`tests/runner/odf-bomb-bound.sml`, `odf/@bomb-bound`):**
  1. **17-billion-cell repetition bomb** (`table:number-rows-repeated="1048576"` x `table:number-columns-repeated="16384"` with non-empty payload) rejected cleanly in O(1) memory!
  2. ZIP decompression ratio bomb inside `.odt`/`.ods`
  3. Invalid `mimetype` (compressed / extra fields / wrong offset) caught by validator
  4. XML `<!DOCTYPE>` / Billion Laughs XXE rejected in `content.xml`, `styles.xml`, `META-INF/manifest.xml`
  5. Path traversal `../../../etc/passwd` in `META-INF/manifest.xml` rejected
  6. PBKDF2 `iteration-count="999999999"` CPU DoS rejected before KDF
  7. Argon2id `memory="4194304"` (4 GiB) memory DoS rejected before allocation
  8. Tampered AES-256-GCM authentication tag rejected with `IntegrityCheckFailed`
  9. Tampered XMLDSig/XAdES document caught as `DigestMismatch`
  10. **Streaming proof**: writing AND reading a **10,000-row x 6-column** `.ods` spreadsheet via `OdfOdsStream` inside a strict **16 MiB fixed VM heap**!
- **Four Standalone `RuneOnly` Examples (`examples/odf/`):**
  1. `inspect_encrypt_and_sign` -- ODF 1.3/1.4 inspection, Flat XML, AES-256-GCM + Argon2id encryption, XMLDSig/XAdES signing, and security audit.
  2. `odt_report_and_surgical_edit` -- Styled `.odt` report with headings, tables, MathML (`FontMath` bridge), embedded PNG, headers/footers, user fields, tracked changes, and raw-copy surgical editing.
  3. `ods_stream_and_openformula` -- $O(1)$-memory streaming `.ods`, surgical repeated-cell update, OpenFormula (`of:=...`) evaluation, and `number:*` data style formatting.
  4. `odp_deck_and_svg_draw` -- `.odp`/`.odg` deck with vector `svg:d` (`SvgPath`/`Geom2d`) shapes, speaker notes, slide cloning, placeholder editing, and reordering.

---

## Risk Register & Mitigations

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| `lib/xmldsig` extraction breaking `lib/opc` XMLDSig compatibility | Low | High | Preserve `OPC_SIG` signature verbatim, re-run full `lib/opc/*` and `ooxmlconf` immediately at the end of `M1` before starting `M2`. |
| `lib/digest` `Pbkdf2Sha512` hitting 32-bit SML/NJ `Word64` shift bug in `libhosts` | Low | Medium | `digest.digest` already carries the documented `native:smlnj32` `HOST-BUG` line in `tests/lib/deviations.txt`; verify all 5 other native hosts pass `Pbkdf2Sha1/256/512` cleanly. |
| Subtle RELAX NG element/attribute order violations in generated `.odt`/`.ods`/`.odp` | High | High | Run live `/usr/bin/jing` against official OASIS ODF 1.3 `.rng` schemas early during `M5`/`M7`/`M9` (not just at `M12`) so every emitter is 0-error schema-clean from day one. |
| ODF 1.4 Argon2id pure-SML speed under interpreted bytecode (64 MiB default LibreOffice 24.2 `m=65536`) | Medium | Medium | Implement Blake2b + Argon2id G-block mixing with flat mutable `Word64Array` (zero per-block heap allocation!), benchmark under `-O2 --count`, and test smaller `m` in fast unit suites plus real `m=65536` against LibreOffice 24.2 in `odfconf`. |
| LibreOffice Calc vs. ODF `table:number-rows-repeated` trailing empty spans breaking surgical edits | Medium | High | Write dedicated property & unit tests splitting repeated rows/cells at start, middle, and end of repeated blocks, verified live by LibreOffice 24.2 + `jing`. |
| `lib/zip` `ZipEditor.prependStoredRaw` subtly shifting offsets or corrupting ZIP64 Central Directory | Low | High | Add explicit unit tests verifying byte offset 30 = `"mimetype"`, `extraLen = 0`, `flags bit 3 = 0`, `method = 0`, and full `Zip.validate` + `unzip -t` + `odfvalidator` parity. |
| `LibreOffice --headless` profile lock collision when invoked concurrently | Medium | Low | Always pass `-env:UserInstallation=file:///tmp/opencode/lo_prof_<pid>` so headless LibreOffice runs completely isolated with zero lock-file conflicts. |
