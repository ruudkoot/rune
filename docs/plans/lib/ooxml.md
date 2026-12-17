# Roadmap: Open Packaging Conventions (`lib/opc`) and Office Open XML (`lib/ooxml`) Library for Rune

**Status:** Complete (`M0`-`M13` implemented and verified, 2026-12-13; `D1`-`D12` approved; see `## At the close`).

Rune already provides a rich, layered pure Standard ML '97 standard ecosystem:
strict XML 1.0/1.1 with Namespaces, Infoset, streaming, and Huet zippers
(`lib/xml`), full W3C XSD 1.1/1.0 validation (`lib/xsd`), XPath 3.1 (`lib/xpath`),
XDM 3.1 (`lib/xdm`), RFC 3986/3987 URIs (`lib/uri`), PKWARE APPNOTE 6.3.10 +
ISO/IEC 21320-1 ZIP with constant-memory streaming and lossless raw-copy surgical
editing (`lib/zip`), FIPS 197 AES (`lib/archive`), ASN.1 DER/X.509 (`lib/asn1`),
color science (`lib/color`), 2D/3D geometry (`lib/geom2d`, `lib/geom3d`), raster
codecs (`lib/png`, `lib/jpeg`, `lib/tiff`), OpenType math typesetting
(`lib/font`), calendars (`lib/calendar`), numerical statistics (`lib/math`), and
quantitative finance (`lib/finance`).

Building directly on those foundations -- and performing targeted, strictly
general upgrades to `lib/digest`, `lib/xml`, and `lib/archive` -- this roadmap
plans **two cleanly layered, acyclic pure-SML libraries**:

1. **`lib/opc` (`RuneOnly`, `Area: Data formats`)**: Full **ISO/IEC 29500-2:2021
   (Open Packaging Conventions)**, **ISO/IEC 29500-3:2015 (Markup Compatibility
   and Extensibility)**, **Microsoft `[MS-CFB]` (OLE2 Compound File Binary
   v3/v4)**, **Microsoft `[MS-OFFCRYPTO]` (Agile v4.4 & Standard v2.2-4.2
   Office Encryption)**, **Flat OPC (`pkg:package`)**, and **ISO/IEC 29500-2
   section 13 XML Digital Signatures** (OPC Relationship Transform, Exclusive
   C14N, X.509 certificate inspection via `lib/asn1`, pure-SML RSA PKCS#1 v1.5
   and ECDSA P-256/P-384 signing and verification). Reusable by future `lib/xps`,
   `lib/3mf`, `lib/nuget`, and legacy OLE2 format libraries without dragging in
   Word, Excel, or PowerPoint markup.
2. **`lib/ooxml` (`RuneOnly`, `Area: Data formats`)**: Full **ISO/IEC 29500-1:2016
   (Strict)** and **ISO/IEC 29500-4:2016 (Transitional)** plus real-world
   **Office 2010-2021 / Microsoft 365 extensions** (`[MS-DOCX]`, `[MS-XLSX]`,
   `[MS-PPTX]`, `[MS-ODRAWXML]`) for reading, creating, streaming, validating,
   and **losslessly surgically updating**:
   - **WordprocessingML** (`.docx`, `.docm`, `.dotx`, `.dotm`),
   - **SpreadsheetML** (`.xlsx`, `.xlsm`, `.xltx`, `.xltm`) -- including an
     $O(1)$-memory streaming worksheet reader/writer (`OoxmlXlsxStream`), Excel
     custom number-format compiler (`OoxmlNumFmt`), and ECMA-376 section 18.17
     formula parser, dependency graph, and evaluator (`OoxmlFormula`),
   - **PresentationML** (`.pptx`, `.pptm`, `.potx`, `.potm`, `.ppsx`, `.ppsm`),
   - **Shared MLs**: DrawingML (`a:`, `pic:`, `wp:`, `wps:`, `wpg:`, `xdr:`,
     `dgm:`), Themes & 28 Color Transforms (`lib/color`), 187 Preset + Custom
     Geometries (`lib/geom2d`) & 3D Scenes (`lib/geom3d`), DrawingML Charts
     (`c:`) & ChartEx (`cx:`), Office Math Markup Language (`m:` OMML, bridged
     bidirectionally to `lib/font` `FontMath`), and Part 4 Legacy VML (`v:`,
     `o:`, `w10:`, `x:`),
   - **Three-tier validation (`OoxmlValidate`)**: OPC/MCE security & structural
     audit + Microsoft `OpenXmlValidator`-style semantic rules + full
     ISO/IEC 29500 XSD validation powered by Rune's own `lib/xsd`.

What this roadmap rests on:

- **The Rune codebase.** Direct inspection of `lib/xml/{library.build,xml_sig.sml,xml.sml,xml_stream_sig.sml,xml_stream.sml,xml_cursor_sig.sml,xml_cursor.sml,xml_build_sig.sml,xml_config_sig.sml,xml_name_sig.sml,xml_pos_sig.sml}`,
  `lib/xsd/{library.build,README.md,xsd_sig.sml}`, `lib/zip/{library.build,zip_sig.sml,zip_format_sig.sml,zip_stream_sig.sml,zip_editor_sig.sml}`,
  `lib/archive/{library.build,archive_aes_sig.sml,archive_io_sig.sml}`,
  `lib/digest/{library.build,digest_sig.sml,hmac_sig.sml,hmac_fn.sml,sha256.sml,fnv1a.sml}`,
  `lib/asn1/library.build`, `lib/color/{library.build,color_sig.sml}`,
  `lib/uri/uri_sig.sml`, `lib/calendar/library.build`, `lib/math/library.build`,
  `lib/finance/library.build`, `lib/font/{library.build,font_math_sig.sml}`,
  `lib/pdf/library.build`, `rune.plan`, `runeffi.plan`,
  `tests/runner/{libhosts.sml,exampleprojects.sml,external-main.sml}`, and
  existing roadmaps (`docs/plans/lib/{xml,pdf,lib-refactor1,tar,7zip}.md`).
- **The specifications.**
  - ISO/IEC 29500-1:2016 / ECMA-376 5th Edition Part 1 (Fundamentals and Markup
    Language Reference -- Strict Conformance Class)
  - ISO/IEC 29500-2:2021 / ECMA-376 5th Edition Part 2 (Open Packaging Conventions)
  - ISO/IEC 29500-3:2015 / ECMA-376 5th Edition Part 3 (Markup Compatibility and
    Extensibility)
  - ISO/IEC 29500-4:2016 / ECMA-376 5th Edition Part 4 (Transitional Migration
    Features, incl. VML)
  - Microsoft Open Specifications: `[MS-DOCX]` (Word Extensions), `[MS-XLSX]`
    (Excel Extensions), `[MS-PPTX]` (PowerPoint Extensions), `[MS-ODRAWXML]`
    (DrawingML Extensions), `[MS-OE376]` (Office Implementation Information for
    ISO/IEC 29500), `[MS-OFFCRYPTO]` (Office Document Cryptography Structure),
    `[MS-CFB]` (Compound File Binary File Format)
  - Supporting W3C / NIST / ISO specs: ISO/IEC 21320-1:2015 (Document Container
    File), W3C Exclusive XML Canonicalization 1.0 (`xml-exc-c14n#`), W3C XML
    Signature Syntax and Processing 1.1 (`xmldsig-core1`), FIPS 180-4 (SHA-1,
    SHA-256, SHA-384, SHA-512), FIPS 197 (AES), RFC 8017 (RSA PKCS#1 v1.5),
    FIPS 186-5 (ECDSA P-256/P-384), RFC 2104/4231 (HMAC), RFC 3986/3987 (URI/IRI).
- **The live host environment (verified 2026-12-12/13 on WSL2 `ThinkStation`).**
  - Microsoft 365 Office 16 (`16.0.20625.20206`): `WINWORD.EXE`, `EXCEL.EXE`,
    `POWERPNT.EXE`, `excelcnv.exe` at `C:\Program Files\Microsoft Office\root\Office16\`
  - Windows Sandbox: `C:\Windows\System32\WindowsSandbox.exe`
  - .NET 8 SDK (`8.0.303`): `C:\Program Files\dotnet\dotnet.exe` (capable of
    building and running Microsoft's official `DocumentFormat.OpenXml`
    `OpenXmlValidator`)
  - Windows PowerShell (`powershell.exe`), OpenJDK 21 (`21.0.13.1`), Python 3.12.3
    (with `lxml`, `olefile`, `cryptography` already installed), `xmllint`, `zip`, `unzip`.
- **The literature and reference implementations.** Microsoft `dotnet/Open-XML-SDK`
  (`DocumentFormat.OpenXml`), Apache POI (`poi-ooxml`, `poi-ooxml-full`, `poifs`),
  LibreOffice (`writerfilter`, `oox`, `sc`, `sd`), `docx4j`, Python `openpyxl` /
  `python-docx` / `python-pptx` / `msoffcrypto-tool`, Rust `calamine` / `umya-spreadsheet` /
  `rust_xlsxwriter`, Go `excelize`, SheetJS, and Eric White's `Open-Xml-PowerTools`.

---

## Status & Milestone DAG

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`docs/plans/lib/ooxml.md`): full spec audit, `D1`-`D12`, library refactor plan, pure SML '97 signatures, 6-tier conformance & Office 365/Sandbox oracle architecture | `lib/tar` (`1456b2a3a3`) | done 2026-12-13 |
| M1 | Foundational general refactors: `lib/digest` (`Sha1`, `Sha384`, `Sha512`, `HmacSha1/384/512` + `make plans` + 6-host `libhosts`), `lib/xml` (`W3cExcC14n1_0`, `canonicalElement`, full immutable `XmlCursor` edits, `writeBytes`, `parseChunks`, `writerToByteSink`, expanded-name query helpers + dedup in `svg`/`pdf`/`xquery`), `lib/archive` (`ArchiveAes` ECB & aligned CBC) | M0 | done 2026-12-13 |
| M2 | `lib/opc` core (`OpcUri`, `OpcMce`, `OpcProps`, `Opc`): ISO/IEC 29500-2 OPC container over `lib/zip` (`Zip` + `ZipEditor` + `ZipStream`), `[Content_Types].xml`, `.rels`, Annex C interleaved `.piece` reassembly/emit, Flat OPC (`pkg:package`), Core/App/Custom/Variant properties (`lib/calendar`), full ISO/IEC 29500-3 MCE tree & streaming processor, lossless surgical `Opc.editor`, `DOCTYPE`/XXE rejection | M1 | done 2026-12-13 |
| M3 | `lib/opc` security (`OpcCfb`, `OpcCrypto`, `OpcSig`): `[MS-CFB]` OLE2 v3/v4 reader/writer/validator, `[MS-OFFCRYPTO]` Agile (`v4.4`) & Standard (`v2.2-4.2`) encryption/decryption, ISO/IEC 29500-2 section 13 XMLDSig (`origin.sigs`, `sigN.xml`, OPC Relationship Transform, `xml-exc-c14n#`, `lib/asn1` X.509, pure-SML RSA PKCS#1 v1.5 & ECDSA P-256/P-384) | M1, M2 | done 2026-12-13 |
| M4 | `lib/ooxml` shared core (`OoxmlNs`, `OoxmlUnit`, `OoxmlColor`, `OoxmlDrawing`, `OoxmlMath`, `OoxmlChart`): Strict + Transitional + Office 2010-365 namespace/rel registry, `_xHHHH_` codec, exact EMU/twip/angle units, Themes + 28 color transforms (`lib/color`), DrawingML shapes/187 `prstGeom`/`custGeom` (`lib/geom2d`)/`scene3d` (`lib/geom3d`)/media (`lib/png`/`jpeg`/`tiff`)/SmartArt + Part 4 VML, OMML (`m:`) + `FontMath` bridge, DrawingML Charts (`c:`) + ChartEx (`cx:`) | M2 | done 2026-12-13 |
| M5 | WordprocessingML read & create (`OoxmlDocx` Part 1): `.docx`/`.docm`/`.dotx`/`.dotm` reader, full style & multi-level numbering cascades, tables (`gridSpan`/`vMerge`/`cnfStyle`), headers/footers, footnotes/endnotes, comments & threaded comments, fields, bookmarks, hyperlinks, `sdt` content controls (`lib/xpath`), tracked changes, ODTTF fonts, Strict & Transitional from-scratch creator | M4 | done 2026-12-13 |
| M6 | WordprocessingML surgical updater (`OoxmlDocx` Part 2): lossless `DocxEditor` over `Opc.editor` + `XmlCursor`, unique `w:id`/`wp:docPr/@id`/`r:id` allocator, text/table/comment/field/SDT/mail-merge edits, `acceptAllRevisions`/`rejectAllRevisions`, Strict <-> Transitional migration, untouched media/VBA/extension raw-copy preservation | M5 | done 2026-12-13 |
| M7 | SpreadsheetML core, number formats & formula engine (`OoxmlNumFmt`, `OoxmlFormula`, `OoxmlXlsx` Part 1): 1900 (incl. 1900-02-29 bug) & 1904 dates (`lib/calendar`), full Excel number-format compiler, full ECMA-376 section 18.17 formula lexer/parser/AST/A1<->R1C1/shared-formula shifter/SCC dependency graph/evaluator (~150+ functions over `calendar`/`math`/`finance`), full `.xlsx`/`.xlsm`/`.xltx`/`.xltm` reader & creator | M4 | done 2026-12-13 |
| M8 | SpreadsheetML streaming & surgical updater (`OoxmlXlsxStream`, `OoxmlXlsx` Part 2): $O(1)$-memory streaming worksheet reader (`Zip.streamEntry` -> `XmlStream.pushDecoder`) & writer (`XmlStream.writerToByteSink` -> `ZipStream`), lossless `XlsxEditor` with SST index stability, automatic `calcChain.xml` invalidation/pruning, `dimension` & shared-formula maintenance, `recalculate` | M7 | done 2026-12-13 |
| M9 | PresentationML read, create & surgical update (`OoxmlPptx`): `.pptx`/`.pptm`/`.potx`/`.potm`/`.ppsx`/`.ppsm` reader with 3-tier Master -> Layout -> Slide placeholder/style/background inheritance, themes/`clrMap`, shape trees, tables/charts/SmartArt/media, notes/handout masters, comments, transitions (incl. `morph`), animation timing trees, Strict/Transitional creator, and lossless `PptxEditor` | M4 | done 2026-12-13 |
| M10 | Three-tier validator & unified facade (`OoxmlValidate`, `Ooxml`): OPC/MCE/SSRF/macro/signature security audit, Office semantic constraint validator, full ISO/IEC 29500-1/2/4 XSD validation via `lib/xsd`, unified `Ooxml` facade (auto-detect, inspect, extract text, encrypt/decrypt, sign/verify, Strict <-> Transitional, Flat OPC, `Pretty.doc` inspector) | M3, M6, M8, M9 | done 2026-12-13 |
| M11 | Unit, property (`lib/test/property`), & 16 MiB fixed-heap bomb/streaming proof (`tests/runner/ooxml-bomb-bound.sml`: ZIP bombs, XXE/`DOCTYPE`, CFB FAT cycles, KDF DoS, 100k-row streaming `.xlsx` read/write) | M10 | done 2026-12-13 |
| M12 | Six-tier conformance & live differential runner (`bin/rune-external ooxmlconf`): embedded offline golden fixtures (`--no-oracle`), official ECMA-376 XSD validation via `lib/xsd`, external public suites (Open XML SDK, Apache POI, LibreOffice QA, openpyxl), live .NET `OpenXmlValidator`, live Apache POI (Java 21) & Python differential parity, and opt-in Windows Sandbox + live Microsoft Office 365 (`WINWORD`/`EXCEL`/`POWERPNT`) round-trip & formula parity harness | M10, M11 | done 2026-12-13 |
| M13 | Four standalone `RuneOnly` examples (`examples/ooxml/*`), deterministic `-O2 --count` benchmarks (`tests/lib/ooxml/bench.sml`), full `runedoc` pages (`docs/lib/{digest,xml,archive,opc,ooxml}` + `docs/lib/README.md`), `make check-docs`, 6-host `make test-lib-hosts`, `make test-lib`, and wiring in `Makefile`/`AGENTS.md`/`tests/runner/*` | M11, M12 | done 2026-12-13 |

Parallelism in the DAG:

```mermaid
flowchart TD
  M0["M0: Roadmap & verified signatures"]
  M1["M1: lib/digest + lib/xml + lib/archive refactors"]
  M2["M2: lib/opc core (OPC, MCE, Props, FlatOPC)"]
  M3["M3: lib/opc security (CFB, OFFCRYPTO, XMLDSig)"]
  M4["M4: lib/ooxml shared (Ns, Unit, Color, Drawing, Math, Chart, VML)"]
  M5["M5: OoxmlDocx read & create"]
  M6["M6: OoxmlDocx surgical editor"]
  M7["M7: OoxmlNumFmt + OoxmlFormula + OoxmlXlsx read & create"]
  M8["M8: OoxmlXlsxStream + OoxmlXlsx surgical editor"]
  M9["M9: OoxmlPptx read, create & surgical editor"]
  M10["M10: OoxmlValidate (lib/xsd) + Ooxml facade"]
  M11["M11: Unit/property tests + 16 MiB bomb/stream proof"]
  M12["M12: ooxmlconf (XSD, POI, OpenXmlValidator, Sandbox/Office 365)"]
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

Once `M4` lands, the three application tracks -- Word (`M5 -> M6`), Excel
(`M7 -> M8`), and PowerPoint (`M9`) -- plus `M3` (`OpcCfb`/`OpcCrypto`/`OpcSig`)
have zero mutual dependencies and proceed in parallel.

---

## The Request, and Critical Objections & Refinements

The owner's request:

> - create `/home/ruud/rune/docs/plan/lib/ooxml.md` - a roadmap to add an open office xml library to rune
> - covering the full spec
> - read, create and update ooxml files
> - test against well-known ooxml test suites and implementations
> - you are running on wsl and windows sandbox and office 365 is available on the host if needed
> - fits in with the existing rune libraries under rune/lib such as lib/xml (and refactor them if needed)

| The request asks | Answered in |
|---|---|
| Roadmap file path | Note: repo roadmaps live under `docs/plans/lib/` (plural `plans`); written in Plan mode to `/home/ruud/.opencode/plan/ooxml.md` for promotion to `docs/plans/lib/ooxml.md` |
| Covering the full spec | ISO/IEC 29500 Parts 1, 2, 3, 4 + `[MS-DOCX]`/`[MS-XLSX]`/`[MS-PPTX]`/`[MS-ODRAWXML]`/`[MS-CFB]`/`[MS-OFFCRYPTO]`; `D1`-`D12`, `M2`-`M10` |
| Read, create, and update OOXML files | Preservation-first 3-layer architecture (`D2`), streaming (`D4`), lossless surgical editors (`M2`, `M6`, `M8`, `M9`) |
| Test against well-known suites & implementations | Six-tier `ooxmlconf` matrix (`M12`): embedded golden, ECMA-376 XSD via `lib/xsd`, Open XML SDK / Apache POI / LibreOffice QA / openpyxl corpora, live .NET `OpenXmlValidator`, live Apache POI & Python, live Office 365 & Windows Sandbox |
| WSL + Windows Sandbox + host Office 365 | Objection 6 & `D11`: honest distinction between clean Windows Sandbox VM isolation and host `Office16` COM automation with strict macro/MRU/PID hygiene |
| Fit with existing `lib/*` (and refactor if needed) | Objections 1-4, `D1`, `M1`: general upgrades to `lib/digest`, `lib/xml`, `lib/archive` + `lib/opc` separation + bridges to `xsd`, `xpath`, `zip`, `asn1`, `color`, `geom2d`, `geom3d`, `font`, `calendar`, `math`, `finance`, `png`/`jpeg`/`tiff` |

### Critical Objections and Refinements

Eight technical realities of ISO/IEC 29500 and real-world Office 365 documents
must be confronted up front before writing a single line of code:

1. **Objection: Naive "parse-to-ADT then re-serialize" destroys real Office files on update (`D2`).**
   Real-world `.docx`, `.xlsx`, and `.pptx` files saved by Office 365 contain
   hundreds of extension elements (`w14:*`, `w15:*`, `w16se:*`, `x14:*`, `xr:*`,
   `p14:*`, `asvg:*`), `<mc:AlternateContent>` blocks, `<extLst>` blobs,
   `rsid*` edit tags, `customXml/`, `embeddings/`, `vbaProject.bin`, and
   `printerSettings/`. Libraries that rebuild every XML part from a closed
   typed AST silently drop those structures and trigger Office's *"We found a
   problem with some content"* repair dialog.
   *Resolution:* Adopt a **preservation-first 3-layer architecture**:
   (1) `Opc.editor` sits directly over `ZipEditor` so every untouched ZIP part
   (media, fonts, VBA, untouched XML) is copied raw with zero decompression or
   recompression; (2) every opened XML part retains its lossless `Xml.document`
   and edits mutate targeted nodes via `XmlCursor` while MCE preprocessing runs
   as a non-destructive read/validation view; (3) typed AST records carry
   explicit unknown-attribute / `<extLst>` / raw-node preservation slots.

2. **Objection: ISO/IEC 29500-2 (OPC), Part 3 (MCE), `[MS-CFB]`, and `[MS-OFFCRYPTO]` are standalone standards and should NOT be tangled with Word/Excel/PowerPoint (`D1`).**
   OPC is also the container for XPS/OpenXPS, 3MF, NuGet, and VSIX; MCE is a
   standalone XML extensibility standard; `[MS-CFB]` is OLE2 Compound File
   Binary shared by encrypted OOXML, embedded VBA (`vbaProject.bin`), embedded
   OLE objects, and legacy `.doc`/`.xls`/`.ppt`/`.msg`. Meanwhile, `lib/xml`
   must remain pure W3C XML 1.0/1.1 + Namespaces + Infoset (never coupling
   `lib/xml` to ISO/IEC 29500-3 MCE).
   *Resolution:* Factor **`lib/opc`** (lightweight: depends only on `binary`,
   `collections`, `unicode`, `encoding`, `uri`, `digest`, `random`, `calendar`,
   `compress`, `pretty`, `archive`, `zip`, `xml`, `asn1`) cleanly below
   **`lib/ooxml`** (which adds `xdm`, `xpath`, `xsd`, `color`, `geom2d`,
   `geom3d`, `image`, `png`, `jpeg`, `tiff`, `math`, `finance`, `font`, `opc` --
   all demand-loaded!). Put only strictly general W3C/FIPS upgrades into
   `lib/xml` (Exclusive C14N 1.0, subtree C14N, full `XmlCursor` edits, byte
   streaming), `lib/digest` (FIPS 180-4 `Sha1`, `Sha384`, `Sha512` + HMACs),
   and `lib/archive` (`ArchiveAes` ECB & aligned CBC).

3. **Objection: Adding `Sha1`/`Sha384`/`Sha512` to `lib/digest` touches Tier-A compiler build plans (`D1`, `D8`).**
   `lib/digest` is in `rune.plan`, `runeffi.plan`, and `tests/runner/libhosts.sml`
   (6 native SML hosts including 32-bit SML/NJ 110.99.9). Adding SHA-1/384/512
   there requires running `make plans` and passing 6-host `make test-lib-hosts`,
   using the proven runtime `fromHex64` pattern from `lib/digest/fnv1a.sml` so
   SML/NJ 32-bit never corrupts 64-bit round constants.
   *Resolution:* Worth doing! `lib/digest` already exports `Md5`, `Sha256`, and
   `HmacFn`; burying private SHA-1/SHA-512 implementations inside `lib/opc`
   would repeat the exact duplication `lib-refactor1` eliminated. Completing
   FIPS 180-4 in `lib/digest` keeps zero dependencies, touches ~350 lines of
   pure portable SML, and serves every future cryptographic/protocol library in
   Rune. (If the owner prefers zero compiler `.plan` churn in this roadmap,
   `OpcDigest` inside `lib/opc` is the clean fallback toggle in `D1`.)

4. **Objection: Password-protected OOXML files are NOT ZIP files (`D7`).**
   Any encrypted `.docx`, `.xlsx`, or `.pptx` produced by Microsoft Office is an
   **OLE2 Compound File Binary (`[MS-CFB]`)** container with header magic
   `D0 CF 11 E0 A1 B1 1A E1`, containing streams `EncryptionInfo` and
   `EncryptedPackage` (`[MS-OFFCRYPTO]`). Treating OOXML as "just ZIP + XML"
   fails completely on encrypted corporate documents and cannot even inspect
   `vbaProject.bin` macro streams inside `.docm`/`.xlsm`/`.pptm`.
   *Resolution:* Include full `[MS-CFB]` v3/v4 (`OpcCfb`) and `[MS-OFFCRYPTO]`
   Agile v4.4 + Standard v2.2-4.2 (`OpcCrypto`) in `lib/opc` (`M3`).

5. **Objection: ISO/IEC 29500 Strict (`Part 1`) and Transitional (`Part 4`) use completely different namespace URIs and relationship URIs (`D3`).**
   Hardcoding `http://schemas.openxmlformats.org/...` strings breaks on every
   Strict ISO/IEC 29500-1 file (`http://purl.oclc.org/ooxml/...`), which is an
   official Save As format in Office 365 and a core part of the standard.
   *Resolution:* Every XML reader/writer in `lib/ooxml` dispatches through
   `OoxmlNs` logical namespace tags (`NsWml`, `NsSml`, `NsPml`, `NsDml`,
   `NsRel`, ...) paired with the package's `conformance = Transitional | Strict`,
   handling both seamlessly and supporting lossless `Strict <-> Transitional`
   conversion.

6. **Objection: Windows Sandbox does NOT ship with Office 365 pre-installed inside the sandbox VM (`D11`).**
   On this WSL2 machine, we verified that `WINWORD.EXE`, `EXCEL.EXE`, and
   `POWERPNT.EXE` (`16.0.20625.20206`) live on the Windows host under
   `C:\Program Files\Microsoft Office\root\Office16\`, `.NET SDK 8.0.303` lives
   at `C:\Program Files\dotnet\dotnet.exe`, and `WindowsSandbox.exe` lives at
   `C:\Windows\System32\WindowsSandbox.exe`. Windows Sandbox boots a clean
   disposable Windows image with *no* Microsoft 365 installed unless provisioned
   at logon.
   *Resolution:* Use each tool for what it actually excels at:
   - **Host `.NET 8` (`dotnet.exe`)**: fast, headless, non-GUI Microsoft
     official `DocumentFormat.OpenXml` `OpenXmlValidator` harness (runs in
     seconds from WSL!).
   - **Windows Sandbox (`.wsb` manifest)**: clean disposable VM isolation for
     running untrusted/fuzzed corpora against standalone validators or isolated
     staging scripts without touching host state.
   - **Opt-in Host Office 365 COM Oracle (`--office365`)**: explicitly opt-in
     PowerShell automation driving `Word.Application`, `Excel.Application`, and
     `PowerPoint.Application` ONLY on clean Rune-generated/staging files with
     strict hygiene (`AutomationSecurity = ForceDisable` so macros never run,
     `DisplayAlerts = false`, `AddToRecentFiles = false`, `ReadOnly = true`,
     tracking & quitting ONLY our spawned COM PIDs, verifying zero repair
     warnings, and diffing live `EXCEL.EXE` formula recalculations against
     `OoxmlFormula`!).

7. **Objection: Do NOT embed 8 MB of raw ECMA-376 `.xsd` XML files as SML string literals (`D5`).**
   Official ISO/IEC 29500-1/2/4 XSD schemas total dozens of schema files (~8 MB).
   Embedding them verbatim in `lib/ooxml` would bloat compile times and bytecode
   size for every client.
   *Resolution:* Embed only the tiny core OPC schemas (`[Content_Types].xml`,
   `.rels`, `core.xml`, ~15 KB total) for out-of-the-box OPC XSD checks, and
   make `OoxmlValidate.loadSchemaSet` load the full ECMA-376 Part 1/2/4 XSD
   directory on demand via `lib/xsd` (`Xsd.withXsdVersion1_0 true`), wired
   directly into `ooxmlconf --xsd-dir DIR`!

8. **Objection: Full WYSIWYG layout/rasterization and legacy binary formats belong in separate future roadmaps (`D12`).**
   Word's line/page breaking engine, Excel's canvas renderer, PowerPoint's
   slide compositor, VBA execution, and legacy binary `.doc`/`.xls`/`.ppt`/`.xlsb`
   are each multi-roadmap projects of their own.
   *Resolution:* Keep `lib/ooxml` focused on complete format fidelity (read,
   create, stream, evaluate formulas, validate, encrypt, sign, surgically
   update) while providing clean typed bridges into `lib/color`, `lib/geom2d`,
   `lib/geom3d`, `lib/font` (`FontMath`), `lib/calendar`, `lib/math`,
   `lib/finance`, `lib/png`/`jpeg`/`tiff`, and `lib/pretty` so future rendering
   or PDF-export roadmaps plug directly in.

---

## Architecture & Key Design Decisions (`D1`-`D12`)

| ID | Decision | Recommended Choice | Alternatives Considered |
|---|---|---|---|
| **D1** | Library decomposition & refactors | Upgrade `lib/digest` (`Sha1`/`Sha384`/`Sha512` + HMACs, Tier A 6-host), `lib/xml` (Exclusive C14N 1.0, subtree C14N, full `XmlCursor` edits, byte streaming, element helpers, Tier B 6-host), `lib/archive` (`ArchiveAes` ECB & aligned CBC); add two `RuneOnly` libraries: **`lib/opc`** + **`lib/ooxml`** | Single monolith `lib/ooxml`; or private SHA-1/512 inside `lib/opc` (zero `.plan` churn fallback if preferred) |
| **D2** | Lossless update strategy | **Preservation-first 3-layer model**: `Opc.editor` over `ZipEditor` (zero-recompression raw copy of untouched parts) + lossless `Xml.document`/`XmlCursor` surgical mutation + preservation slots on typed ASTs | Lossy DOM parse-and-rewrite (breaks real Office 365 files) |
| **D3** | Strict vs. Transitional conformance | Unified logical namespace & relationship-type table (`OoxmlNs`) supporting **both** ISO/IEC 29500-1 (Strict) and ISO/IEC 29500-4 (Transitional) + Office 2010-365 extension namespaces; default emit = `Transitional` (Office 365 default), opt-in `Strict`, plus lossless `Strict <-> Transitional` conversion | Transitional-only (fails full-spec requirement) |
| **D4** | Streaming large documents | First-class $O(1)$-memory streaming for OPC parts (`Opc.streamPart`), MCE (`OpcMce.filterStream`), and massive Excel worksheets (`OoxmlXlsxStream` coupling `Zip.streamEntry` <-> `XmlStream.pushDecoder` and `XmlStream.writerToByteSink` <-> `ZipStream`) | Tree-only loading (OOMs on 100k-1M row `.xlsx` files) |
| **D5** | Schema & semantic validation | Three-tier `OoxmlValidate`: (1) OPC/MCE/XXE/SSRF/signature security audit, (2) Office semantic constraints, (3) full ISO/IEC 29500-1/2/4 XSD validation via Rune's `lib/xsd` (`withXsdVersion1_0 true`) with external XSD dir loader + tiny embedded OPC core XSDs | Hand-coded validation only; or embedding 8 MB of `.xsd` text inside `.sml` |
| **D6** | MCE (ISO/IEC 29500-3) semantics | Non-destructive MCE evaluation (`OpcMce`) producing filtered views for typed reading & XSD validation while leaving `<mc:AlternateContent>` and `mc:Ignorable` extensions intact on update; supports `Ignorable`, `ProcessContent`, `MustUnderstand`, `PreserveElements`, `PreserveAttributes`, `AlternateContent` | Destructive MCE stripping on open (loses modern Office 365 features on round-trip) |
| **D7** | Encryption & OLE2 CFB | Full `[MS-CFB]` v3/v4 (`OpcCfb`) + `[MS-OFFCRYPTO]` Agile (`v4.4` AES-CBC + SHA-1/256/384/512 + HMAC) & Standard (`v2.2-4.2` AES-ECB + SHA-1) with configurable `maxSpinCount` (default `1,000,000`) DoS cap | Unencrypted ZIP-only (cannot read/write password-protected Office files or inspect `vbaProject.bin`) |
| **D8** | Digital Signatures (Part 2 section 13) | Full `OpcSig`: `_xmlsignatures/origin.sigs`, `sigN.xml`, OPC Relationship Transform, `xml-exc-c14n#`, SHA-1/256/384/512, `lib/asn1` X.509 certificate extraction, pure-SML `IntInf.int` RSA PKCS#1 v1.5 & ECDSA P-256/P-384 verify/sign; offline caller-provided trust anchors; explicit signature invalidation on surgical edit | Digest-only checking without cryptographic signature verification |
| **D9** | Spreadsheet dates, number formats & formulas | Exact 1900 (with Lotus 1900-02-29 bug) & 1904 serial date bridge to `lib/calendar`; full Excel custom 4-section number format compiler (`OoxmlNumFmt`); complete ECMA-376 section 18.17 formula grammar/AST/A1<->R1C1/shared-formula shifter/SCC graph + ~150+ pure-SML function evaluator over `calendar`/`math`/`finance`; cloud-only functions preserve cached `<v>` | Cached-value-only reading (breaks formula creation/editing/evaluation) |
| **D10** | Security defaults & bomb resistance | Default-on ISO/IEC 29500-2 section 9.1.4 `<!DOCTYPE>` prohibition (XXE impossible), `Zip.iso21320Limits` + ratio/uncompressed caps, CFB FAT/DIFAT cycle detection, KDF spin cap, external-link/template/DDE audit, 16 MiB fixed-heap proof (`ooxml/@bomb-bound`) | Lenient/unbounded defaults |
| **D11** | Conformance & live Windows/Office 365 testing | Six-tier `bin/rune-external ooxmlconf`: (1) offline embedded golden (`--no-oracle`), (2) `lib/xsd` ECMA-376 validation, (3) public corpora (Open XML SDK, Apache POI, LibreOffice QA, openpyxl), (4) live .NET 8 `OpenXmlValidator`, (5) live Apache POI (Java 21) & Python differential parity, (6) opt-in host Office 365 COM automation (macro-disabled/no-MRU/spawned-PID-only) + Windows Sandbox `.wsb` isolation | Offline unit tests only |
| **D12** | Explicit non-goals | No full paginated WYSIWYG raster/PDF rendering, no VBA macro execution, no pre-2007 binary `.doc`/`.xls`/`.ppt` or `.xlsb`, no network CRL/OCSP checks | Attempting rendering or VBA execution inside `lib/ooxml` |

---

## Detailed Refactor Plan for Existing Rune Libraries (`M1`)

All upgrades in `M1` are strictly general, standards-driven, backwards-compatible,
and keep zero OOXML knowledge inside `lib/digest`, `lib/xml`, or `lib/archive`.

### 1. `lib/digest` (Tier A -- Zero Dependencies, 6-Host Portable)

- **Files added/updated:**
  - `lib/digest/sha1.sml` -- `structure Sha1 :> DIGEST` (FIPS 180-4 SHA-1, 20-byte digest, 64-byte block, `Word32.word` core).
  - `lib/digest/sha512.sml` -- `structure Sha512 :> DIGEST` (64-byte digest, 128-byte block) and `structure Sha384 :> DIGEST` (48-byte digest, 128-byte block, sharing SHA-512 compression core). All 80 64-bit round constants `K[0..79]` and IVs decoded at module load via `fromHex64` (identical to `lib/digest/fnv1a.sml`) so 32-bit SML/NJ 110.99.9 never corrupts literal folding.
  - `lib/digest/hmac_fn.sml` -- add `structure HmacSha1 = HmacFn (structure Hash = Sha1)`, `structure HmacSha384 = HmacFn (structure Hash = Sha384)`, and `structure HmacSha512 = HmacFn (structure Hash = Sha512)`.
  - `lib/digest/library.build` -- export `Sha1`, `Sha384`, `Sha512`, `HmacSha1`, `HmacSha384`, `HmacSha512`.
  - Run `make plans` to regenerate `rune.plan`, `runeffi.plan`, and `build/` host files; extend `tests/lib/digest/digest.sml` with NIST CAVP SHA-1/SHA-384/SHA-512 and RFC 2202/4231 HMAC vectors; verify across all 6 hosts via `make test-lib-hosts`.

### 2. `lib/xml` (Tier B `Ordinary` -- 6-Host Portable)

- **Audit result:** Repository-wide `grep` confirms no code outside `lib/xml/xml.sml` pattern-matches on `Xml.canonical_form`, while `lib/svg/svg.sml`, `lib/pdf/pdf_xmp.sml`, and `lib/xquery/xquery_xqueryx.sml` each duplicate local element/attribute query helpers.
- **Additive upgrades (zero breaking changes):**
  - `lib/xml/xml_sig.sml` & `lib/xml/xml.sml`:
    ```sml
    datatype canonical_form =
        JamesClarkXmlTest
      | W3cC14n1_0 of {withComments : bool}
      | W3cC14n1_1 of {withComments : bool}
      | W3cExcC14n1_0 of {withComments : bool, inclusivePrefixes : string list}

    (* Subtree canonicalization with explicit inherited namespace bindings
       and optional inherited `xml:*` attributes (for XMLDSig SignedInfo/Object). *)
    val canonicalElement : canonical_form * (string option * string) list -> element -> string

    (* Encode document directly into raw bytes using `Encoding.scheme` (UTF-8, UTF-16LE/BE, ...). *)
    val writeBytes : write_config * Encoding.scheme -> document -> Word8Vector.vector

    (* Parse directly from a bounded-memory byte-slice producer (e.g. `Zip.streamEntry`). *)
    val parseChunks : XmlConfig.config -> (unit -> Word8VectorSlice.slice option) -> document

    (* Namespace-aware element query helpers (retiring duplicate local copies in svg/pdf/xquery). *)
    val attrVal : element * string -> string option
    val attrValQ : element * {uri : string option, localName : string} -> string option
    val childElements : element -> element list
    val findChild : element * {uri : string option, localName : string} -> element option
    val findChildren : element * {uri : string option, localName : string} -> element list
    val textContent : element -> string
    ```
    Also upgrade `canonicalW3c` to properly implement **W3C Exclusive XML Canonicalization 1.0** (`visibly utilized` namespace calculation + `InclusiveNamespaces PrefixList` handling, verified against W3C `merlin-exc-c14n-one` vectors!).
  - `lib/xml/xml_stream_sig.sml` & `lib/xml/xml_stream.sml`:
    ```sml
    (* Streaming writer emitting encoded byte slices (in `#encoding opts`) to any sink
       such as `ZipStream.writeChunk`, with zero intermediate temp files. *)
    val writerToByteSink : write_options -> (Word8VectorSlice.slice -> unit) -> writer
    ```
  - `lib/xml/xml_cursor_sig.sml` & `lib/xml/xml_cursor.sml`:
    ```sml
    (* Complete pure-functional Huet zipper editing suite (additive alongside `replace`). *)
    val insertBefore : Xml.node -> cursor -> cursor
    val insertAfter : Xml.node -> cursor -> cursor
    val prependChild : Xml.node -> cursor -> cursor
    val appendChild : Xml.node -> cursor -> cursor
    val delete : cursor -> cursor option
    val modifyElement : (Xml.element -> Xml.element) -> cursor -> cursor
    val setAttr : XmlName.qname * string -> cursor -> cursor
    val removeAttr : XmlName.qname -> cursor -> cursor
    val setNamespaces : XmlStream.ns_decl list -> cursor -> cursor
    val toDocument : Xml.document * cursor -> Xml.document
    ```
  - **Consumer dedup:** Migrate duplicate local `childElements`/`findChild`/`findChildElems` helpers in `lib/svg/svg.sml`, `lib/pdf/pdf_xmp.sml`, and `lib/xquery/xquery_xqueryx.sml` onto `Xml.*`, verifying all existing `lib/{xml,svg,pdf,xquery,xslt,xsd,xproc}/*` tests and `cross/examples/*`.

### 3. `lib/archive` (`RuneOnly`, `Area: Compression`)

- `lib/archive/archive_aes_sig.sml` & `lib/archive/archive_aes.sml`:
  ```sml
  (* AES-ECB encryption with zero-padding to 16 bytes (for [MS-OFFCRYPTO] Standard Encryption). *)
  val ecbEncryptZeroPad : {key : key, data : Word8Vector.vector} -> Word8Vector.vector

  (* AES-ECB decryption of 16-byte-aligned ciphertext. *)
  val ecbDecrypt : {key : key, data : Word8Vector.vector} -> Word8Vector.vector

  (* Exact 16-byte-aligned AES-CBC encryption without adding an extra padding block. *)
  val cbcEncrypt : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
  ```

---

## Preservation-First Lossless Update Invariants

Because updating real-world Office 365 files safely is just as critical as
reading or creating them, `lib/opc` and `lib/ooxml` enforce these hard
cross-part invariants automatically on every surgical edit:

1. **Zero-Recompression Raw Copy (`Opc.editor` over `ZipEditor`):**
   Every ZIP entry whose OPC part was not modified (images, videos, audio,
   embedded fonts, `vbaProject.bin`, ActiveX, untouched sheets/slides/headers,
   `printerSettings`, unknown parts) is copied byte-for-byte in compressed form.
2. **Automatic `[Content_Types].xml` & `.rels` Reconciliation:**
   Adding a part ensures a matching `<Default>` or `<Override>` entry; deleting
   a part removes orphaned `<Override>` entries and dangling `<Relationship>`
   targets; allocating a new relationship ID scans the target `.rels` for the
   next unused `rIdN` without renumbering existing IDs (preserving every
   in-document `r:id`/`r:embed`/`r:link` reference!).
3. **Excel Surgical Invariants (`XlsxEditor`):**
   - **Calculation Chain (`xl/calcChain.xml`)**: Editing any cell value or
     formula either removes stale cell entries from `calcChain.xml` or drops
     `calcChain.xml` (plus its workbook relationship and `<Override>`) so Excel
     cleanly rebuilds it on open instead of displaying a corruption repair prompt!
   - **Shared Strings (`xl/sharedStrings.xml`)**: Existing SST indices are
     never renumbered during surgical edits (preventing breakage in untouched
     worksheets or charts); newly added strings are deduplicated and appended
     with `count` and `uniqueCount` accurately updated (or omitted per spec when
     streaming).
   - **Shared Formulas & `dimension`**: Editing or deleting the master cell of a
     `t="shared" si="k" ref="..."` group automatically promotes the next
     remaining member to master (shifting its formula via `OoxmlFormula.shift`),
     and updates `<dimension ref="..."/>` bounds whenever cells are added outside
     the previous bounding box.
4. **Word Surgical Invariants (`DocxEditor`):**
   - Allocates collision-free numeric IDs for `w:bookmarkStart/@w:id`,
     `w:comment/@w:id`, `w:ins/@w:id`/`w:del/@w:id`, `w:footnote/@w:id`, and
     `wp:docPr/@id` across the entire package.
   - Preserves trailing body `<w:sectPr>` invariant (Word rejects documents
     missing or misplacing final `<w:sectPr>`).
   - Preserves `xml:space="preserve"` on any `<w:t>` with leading or trailing
     whitespace.
   - Preserves `rsid*`, `<mc:AlternateContent>`, `<w:sdt>`, and `w14:`/`w15:`/`w16:`
     attributes on unmodified sibling nodes.
5. **PowerPoint Surgical Invariants (`PptxEditor`):**
   - Enforces PowerPoint's strict ID ranges: `p:sldId/@id >= 256` (unique
     unsigned 32-bit), `p:sldMasterId/@id >= 2147483648`,
     `p:sldLayoutId/@id >= 2147483648`, and per-slide unique `p:cNvPr/@id`.
   - Cloned slides deep-clone their `.rels` (preserving shared layout/theme
     relationships while duplicating slide-owned notes/charts/comments as
     configured).
6. **Digital Signature Invalidation Policy (`OpcSig` + `Opc.editor`):**
   Mutating any signed part or signed relationship either strips existing
   `_xmlsignatures/` parts (explicit `stripSignaturesOnEdit = true`, default on
   save with structured warning) or refuses to commit unless the caller
   re-signs -- never emitting a package with silently broken signatures.

---

## Public Signatures (Pure SML '97)

All signatures below follow Rune's strict SML '97 conventions: pure 7-bit ASCII,
no `withtype` inside signatures, `IntInf.int` for 64-bit offsets/sizes/EMUs,
opaque `:> SIG` sealing, `(* Implements: SIG *)` headers, `(* Area: Data formats *)`
tags, and zero `_prim`.

### Library 1: `lib/opc` (`library.build`)

```text
requires binary collections unicode encoding uri digest random calendar compress pretty archive zip xml asn1 end
exports (signature OPC_URI, structure OpcUri,
         signature OPC_MCE, structure OpcMce,
         signature OPC_CFB, structure OpcCfb,
         signature OPC_CRYPTO, structure OpcCrypto,
         signature OPC_PROPS, structure OpcProps,
         signature OPC_SIG, structure OpcSig,
         signature OPC, structure Opc)
```

#### 1.1 `OPC_URI` (`lib/opc/opc_uri_sig.sml`)

```sml
(* ISO/IEC 29500-2 section 9.2 OPC Part URI normalization, case-insensitive
   part-name equivalence, Pack URI resolution, prefix-shadowing validation,
   and Annex C interleaved piece-name handling.

   Area: Data formats *)
signature OPC_URI =
sig
  (* A validated, canonical OPC part name beginning with `"/"`
     (e.g. `"/word/document.xml"`). *)
  eqtype part_name

  (* Parsed Annex C interleaved piece descriptor. *)
  type piece_info = {
    part : part_name,
    index : int,
    isLast : bool
  }

  (* Raised on invalid OPC part name syntax or Pack URI resolution failure. *)
  exception InvalidPartName of string

  (* `parse s` validates and normalizes an OPC part name (`"/a/b.xml"` or
     ZIP entry name `"a/b.xml"`), percent-normalizing per ISO/IEC 29500-2 A.3. *)
  val parse : string -> part_name

  (* `fromZipEntry s` converts a ZIP entry name (no leading `'/'`) to a `part_name`. *)
  val fromZipEntry : string -> part_name

  (* `toString p` returns the canonical leading-slash OPC part name `"/..."`. *)
  val toString : part_name -> string

  (* `toZipEntry p` returns the ZIP archive entry name without leading `'/'`. *)
  val toZipEntry : part_name -> string

  (* `canonicalKey p` returns the ASCII-lowercased comparison key per ISO/IEC 29500-2 A.3. *)
  val canonicalKey : part_name -> string

  (* `equal (a, b)` is case-insensitive ASCII OPC part-name equivalence. *)
  val equal : part_name * part_name -> bool

  (* `compare (a, b)` orders two part names deterministically by `canonicalKey`. *)
  val compare : part_name * part_name -> order

  (* `extension p` returns the lowercased file extension (without `'.'`), if any. *)
  val extension : part_name -> string option

  (* `directory p` returns the parent directory prefix ending with `'/'`. *)
  val directory : part_name -> string

  (* `relsPartFor p` returns the `.rels` part name associated with source part `p`. *)
  val relsPartFor : part_name -> part_name

  (* Package root relationships part (`"/_rels/.rels"`). *)
  val packageRelsPart : part_name

  (* Content Types part (`"/[Content_Types].xml"`). *)
  val contentTypesPart : part_name

  (* `isRelsPart p` is `true` iff `p` is `"/_rels/.rels"` or under a `"_rels/"` segment ending in `".rels"`. *)
  val isRelsPart : part_name -> bool

  (* `resolveTarget {sourcePart, target}` resolves internal relative/root-relative
     relationship target URI `target` against `sourcePart` (`NONE` for package root). *)
  val resolveTarget : {sourcePart : part_name option, target : string} -> part_name

  (* `relativeTarget {sourcePart, targetPart}` computes a clean relative URI from `sourcePart` to `targetPart`. *)
  val relativeTarget : {sourcePart : part_name option, targetPart : part_name} -> string

  (* `parsePiece zipEntry` recognizes ISO/IEC 29500-2 Annex C piece names (`[N].piece`, `[N].last.piece`). *)
  val parsePiece : string -> piece_info option

  (* `formatPiece info` formats the ZIP entry name for piece `info`. *)
  val formatPiece : piece_info -> string

  (* `checkPrefixShadowing parts` returns any illegal `(prefixPart, shadowedPart)` pairs
     violating ISO/IEC 29500-2 section 9.2.1 (e.g. `"/a"` and `"/a/b"`). *)
  val checkPrefixShadowing : part_name list -> (part_name * part_name) list
end
```

#### 1.2 `OPC_MCE` (`lib/opc/opc_mce_sig.sml`)

```sml
(* ISO/IEC 29500-3:2015 Markup Compatibility and Extensibility (MCE)
   non-destructive tree and bounded-memory streaming preprocessor.

   Area: Data formats *)
signature OPC_MCE =
sig
  (* MCE namespace URI: `"http://schemas.openxmlformats.org/markup-compatibility/2006"`. *)
  val mceNamespace : string

  (* Diagnostic raised when `mc:MustUnderstand` names an unsupported namespace
     or MCE markup violates ISO/IEC 29500-3 structural rules. *)
  datatype mce_error_kind =
      MustUnderstandUnsupported of string
    | InvalidAlternateContent
    | InvalidPrefixList of string
    | UnboundPrefix of string
    | MisplacedMceAttribute of string

  exception MceError of {
    kind : mce_error_kind,
    message : string
  }

  (* Preprocessor configuration naming understood namespaces and preservation behavior. *)
  type config = {
    understoodNamespaces : string list,
    applicationDefinedExtElements : {uri : string, localName : string} list,
    preserveIgnorableWhenMarked : bool,
    strictStructuralChecks : bool
  }

  (* `defaultConfig understood` constructs an ISO/IEC 29500-3 config for `understood` namespace URIs. *)
  val defaultConfig : string list -> config

  (* `preprocessDocument cfg doc` returns a new `Xml.document` with `mc:Ignorable`,
     `mc:ProcessContent`, `mc:MustUnderstand`, `mc:PreserveElements`/`Attributes`,
     and `mc:AlternateContent` evaluated non-destructively. *)
  val preprocessDocument : config -> Xml.document -> Xml.document

  (* `preprocessElement cfg inheritedNs elem` evaluates MCE on subtree `elem`. *)
  val preprocessElement : config * (string option * string) list -> Xml.element -> Xml.node list

  (* `filterStream cfg reader` wraps an `XmlStream.reader` in an $O(\text{depth})$-memory
     pull stream performing identical ISO/IEC 29500-3 preprocessing on the fly. *)
  val filterStream : config -> XmlStream.reader -> XmlStream.reader
end
```

#### 1.3 `OPC_CFB` (`lib/opc/opc_cfb_sig.sml`)

```sml
(* Microsoft [MS-CFB] OLE2 Compound File Binary Format (v3 512-byte and
   v4 4096-byte sectors) reader, validator, creator, and modifier.

   Used by [MS-OFFCRYPTO] encrypted OOXML containers (`EncryptionInfo` +
   `EncryptedPackage`), macro-enabled `vbaProject.bin` inspection, and
   embedded OLE objects.

   Area: Data formats *)
signature OPC_CFB =
sig
  (* An open random-access Compound File Binary container. *)
  type cfb

  (* Major CFB format version (`V3` = 512-byte sectors, `V4` = 4096-byte sectors). *)
  datatype version = V3 | V4

  (* Directory entry kind (`[MS-CFB]` section 2.6.1). *)
  datatype entry_kind = RootStorage | Storage | Stream

  (* 16-byte raw CLSID / GUID. *)
  type clsid = Word8Vector.vector

  (* Metadata for one storage or stream in the CFB directory hierarchy. *)
  type dir_entry = {
    path : string,
    name : string,
    kind : entry_kind,
    size : IntInf.int,
    clsid : clsid,
    stateBits : Word32.word,
    ctime : DateTime.instant option,
    mtime : DateTime.instant option
  }

  (* Resource and bomb-defense bounds (preventing FAT/DIFAT cycles and OOM). *)
  type limits = {
    maxEntries : int,
    maxStreamBytes : IntInf.int,
    maxTotalBytes : IntInf.int,
    maxFatChainSteps : int
  }

  val defaultLimits : limits

  datatype error_kind =
      NotACfb
    | Truncated
    | CorruptHeader
    | CorruptFat
    | CorruptDirectory
    | CycleDetected
    | LimitExceeded
    | StreamNotFound
    | IoError

  exception CfbError of {kind : error_kind, message : string}

  (* `isCfb bytes` checks for the 8-byte OLE2 magic `D0 CF 11 E0 A1 B1 1A E1`. *)
  val isCfb : Word8Vector.vector -> bool

  (* Opening & closing *)
  val openBytes : Word8Vector.vector -> cfb
  val openBytesWith : limits -> Word8Vector.vector -> cfb
  val openFile : string -> cfb
  val openFileWith : limits -> string -> cfb
  val openSource : limits -> ArchiveIo.source -> cfb
  val close : cfb -> unit

  (* Inspection & reading *)
  val versionOf : cfb -> version
  val entries : cfb -> dir_entry list
  val find : cfb * string -> dir_entry option
  val readStream : cfb * string -> Word8Vector.vector
  val streamStream : cfb * string * (Word8VectorSlice.slice -> unit) -> unit
  val validate : cfb -> string list

  (* Creation *)
  type stream_spec = {
    path : string,
    data : Word8Vector.vector,
    clsid : clsid option,
    mtime : DateTime.instant option
  }

  val createBytes : {version : version, rootClsid : clsid option} -> stream_spec list -> Word8Vector.vector
  val createFile : {version : version, rootClsid : clsid option} -> string -> stream_spec list -> unit
end
```

#### 1.4 `OPC_CRYPTO` (`lib/opc/opc_crypto_sig.sml`)

```sml
(* Microsoft [MS-OFFCRYPTO] Office Document Cryptography:
   Agile Encryption (v4.4: AES-128/192/256-CBC + SHA-1/256/384/512 + HMAC)
   and Standard Encryption (v2.2/3.2/4.2: AES-128/192/256-ECB + SHA-1)
   over `OpcCfb`.

   Area: Data formats *)
signature OPC_CRYPTO =
sig
  datatype scheme =
      StandardAes128Sha1
    | StandardAes192Sha1
    | StandardAes256Sha1
    | Agile of {
        keyBits : int,      (* 128, 192, or 256 *)
        hashAlg : hash_alg,
        spinCount : int     (* Office 365 default: 100000 *)
      }

  and hash_alg = Sha1 | Sha256 | Sha384 | Sha512

  type decrypt_options = {
    maxSpinCount : int,
    maxOutputBytes : IntInf.int option,
    verifyDataIntegrity : bool
  }

  val defaultDecryptOptions : decrypt_options

  type encrypt_options = {
    scheme : scheme,
    rngSeed : Word64.word option  (* NONE = fresh entropy; SOME = deterministic test output *)
  }

  (* Office 365 default: Agile AES-256-CBC, SHA-512, 100,000 spins. *)
  val defaultEncryptOptions : encrypt_options

  datatype error_kind =
      NotEncryptedContainer
    | UnsupportedEncryption
    | CorruptEncryptionInfo
    | SpinCountExceeded
    | WrongPassword
    | IntegrityCheckFailed
    | OutputLimitExceeded

  exception CryptoError of {kind : error_kind, message : string}

  (* `isEncryptedPackage bytes` returns `true` iff `bytes` is an OLE2 CFB container
     containing `EncryptionInfo` and `EncryptedPackage` streams. *)
  val isEncryptedPackage : Word8Vector.vector -> bool

  (* `inspectBytes bytes` inspects the encryption scheme and parameters without a password. *)
  val inspectBytes : Word8Vector.vector -> scheme

  (* `decryptBytes opts {container, password}` verifies password & HMAC integrity
     and returns the decrypted OPC ZIP bytes. *)
  val decryptBytes : decrypt_options -> {container : Word8Vector.vector, password : string} -> Word8Vector.vector

  (* `decryptFile opts {path, password}` decrypts an on-disk encrypted Office file. *)
  val decryptFile : decrypt_options -> {path : string, password : string} -> Word8Vector.vector

  (* `encryptBytes opts {packageBytes, password}` encrypts OPC ZIP bytes into an
     OLE2 CFB `[MS-OFFCRYPTO]` container interoperable with Office 365. *)
  val encryptBytes : encrypt_options -> {packageBytes : Word8Vector.vector, password : string} -> Word8Vector.vector

  (* `encryptFile opts {packageBytes, password, outPath}` writes an encrypted Office file atomically. *)
  val encryptFile : encrypt_options -> {packageBytes : Word8Vector.vector, password : string, outPath : string} -> unit
end
```

#### 1.5 `OPC_PROPS` (`lib/opc/opc_props_sig.sml`)

```sml
(* ISO/IEC 29500-2 section 11 Core Properties (`docProps/core.xml`),
   Extended/App Properties (`docProps/app.xml`), and Custom Properties
   (`docProps/custom.xml` with `vt:` Variant Types).

   Area: Data formats *)
signature OPC_PROPS =
sig
  type core_properties = {
    category : string option,
    contentStatus : string option,
    created : DateTime.instant option,
    creator : string option,
    description : string option,
    identifier : string option,
    keywords : string option,
    language : string option,
    lastModifiedBy : string option,
    lastPrinted : DateTime.instant option,
    modified : DateTime.instant option,
    revision : string option,
    subject : string option,
    title : string option,
    version : string option
  }

  val emptyCore : core_properties

  type app_properties = {
    application : string option,
    appVersion : string option,
    company : string option,
    manager : string option,
    template : string option,
    totalTime : int option,
    pages : int option,
    words : int option,
    characters : int option,
    charactersWithSpaces : int option,
    lines : int option,
    paragraphs : int option,
    slides : int option,
    notes : int option,
    hiddenSlides : int option,
    docSecurity : int option,
    extraElements : Xml.element list
  }

  val emptyApp : app_properties

  (* ISO/IEC 29500-1 section 22.4 Variant Types (`vt:*`). *)
  datatype variant =
      VtEmpty
    | VtNull
    | VtLpwstr of string
    | VtBstr of string
    | VtBool of bool
    | VtI1 of int
    | VtI2 of int
    | VtI4 of IntInf.int
    | VtI8 of IntInf.int
    | VtUi1 of int
    | VtUi2 of int
    | VtUi4 of IntInf.int
    | VtUi8 of IntInf.int
    | VtR4 of real
    | VtR8 of real
    | VtDecimal of string
    | VtFiletime of DateTime.instant
    | VtBlob of Word8Vector.vector
    | VtClsid of string
    | VtVector of variant list
    | VtOther of Xml.element

  type custom_property = {
    fmtid : string,
    pid : int,
    name : string,
    value : variant
  }

  val parseCore : Xml.document -> core_properties
  val writeCore : core_properties -> Xml.document
  val parseApp : Xml.document -> app_properties
  val writeApp : app_properties -> Xml.document
  val parseCustom : Xml.document -> custom_property list
  val writeCustom : custom_property list -> Xml.document
end
```

#### 1.6 `OPC_SIG` (`lib/opc/opc_sig_sig.sml`)

```sml
(* ISO/IEC 29500-2 section 13 OPC Digital Signatures (XMLDSig, OPC Relationship
   Transform, Exclusive C14N, X.509 via `lib/asn1`, pure-SML RSA PKCS#1 v1.5
   and ECDSA P-256/P-384 verification and signing).

   Area: Data formats *)
signature OPC_SIG =
sig
  datatype digest_alg = DSha1 | DSha256 | DSha384 | DSha512

  datatype sig_alg =
      RsaSha1
    | RsaSha256
    | RsaSha384
    | RsaSha512
    | EcdsaSha256
    | EcdsaSha384

  (* Parsed X.509 certificate summary extracted via `lib/asn1`. *)
  type cert_info = {
    subject : string,
    issuer : string,
    serialHex : string,
    notBefore : DateTime.instant option,
    notAfter : DateTime.instant option,
    der : Word8Vector.vector
  }

  (* Private key material for signing (DER PKCS#8 or explicit parameters). *)
  datatype private_key =
      RsaKey of {n : IntInf.int, e : IntInf.int, d : IntInf.int}
    | EcdsaP256Key of {d : IntInf.int}
    | EcdsaP384Key of {d : IntInf.int}
    | Pkcs8Der of Word8Vector.vector

  type signature_info = {
    partName : OpcUri.part_name,
    signatureId : string option,
    signingTime : DateTime.instant option,
    algorithm : sig_alg,
    signedParts : OpcUri.part_name list,
    certificates : cert_info list
  }

  datatype verify_status =
      Valid
    | DigestMismatch of {reference : string}
    | SignatureInvalid of string
    | UnsupportedAlgorithm of string
    | MalformedSignature of string

  type verify_report = {
    info : signature_info,
    status : verify_status
  }

  (* `relationshipTransform {relsDoc, sourceIds, sourceTypes}` applies ISO/IEC 29500-2
     section 13.2.4.24 OPC Relationship Transform and returns canonicalized UTF-8 bytes. *)
  val relationshipTransform : {
    relsDoc : Xml.document,
    sourceIds : string list,
    sourceTypes : string list
  } -> string

  (* `verifyXmlSignature` and package-level sign/verify hooks invoked through `Opc`. *)
  val parseCertDer : Word8Vector.vector -> cert_info
end
```

#### 1.7 `OPC` (`lib/opc/opc_sig.sml`)

```sml
(* ISO/IEC 29500-2:2021 Open Packaging Conventions (OPC) reader, validator,
   Flat OPC transcoder, streaming accessor, and lossless surgical editor
   over `lib/zip`, `lib/xml`, `OpcUri`, `OpcMce`, `OpcCrypto`, and `OpcSig`.

   Area: Data formats *)
signature OPC =
sig
  type package
  type editor

  datatype target_mode = Internal | External

  type relationship = {
    id : string,
    relType : string,
    target : string,
    targetMode : target_mode
  }

  datatype content_type_rule =
      CtDefault of {extension : string, contentType : string}
    | CtOverride of {partName : OpcUri.part_name, contentType : string}

  type part_info = {
    name : OpcUri.part_name,
    contentType : string,
    compressedSize : IntInf.int option,
    uncompressedSize : IntInf.int option,
    isInterleaved : bool
  }

  datatype error_kind =
      NotAnOpcPackage
    | EncryptedPackageRequired
    | MissingContentTypes
    | CorruptContentTypes
    | CorruptRelationships
    | DuplicateRelationshipId of string
    | PartNotFound of string
    | PrefixShadowing of string * string
    | ForbiddenDoctype of string
    | XmlError of XmlPos.error
    | MceError of OpcMce.mce_error_kind
    | ZipError of Zip.error_kind
    | CryptoError of OpcCrypto.error_kind
    | SecurityLimitExceeded
    | IoError

  exception OpcError of {
    kind : error_kind,
    part : string option,
    message : string
  }

  type read_options = {
    zipLimits : Zip.limits,
    xmlConfig : XmlConfig.config,
    forbidDoctype : bool,            (* true per ISO/IEC 29500-2 section 9.1.4 *)
    decryptOptions : OpcCrypto.decrypt_options
  }

  val defaultReadOptions : read_options
  val strictReadOptions : read_options
  val lenientReadOptions : read_options

  type write_options = {
    zipOptions : Zip.write_options,
    xmlWriteConfig : Xml.write_config,
    stripSignaturesOnEdit : bool,
    interleaveChunkBytes : int option  (* NONE = single-entry parts; SOME n = Annex C pieces *)
  }

  val defaultWriteOptions : write_options
  val reproducibleWriteOptions : write_options

  (* ---- Opening, Inspection & Flat OPC ---- *)

  val openBytes : Word8Vector.vector -> package
  val openBytesWith : read_options -> Word8Vector.vector -> package
  val openFile : string -> package
  val openFileWith : read_options -> string -> package
  val openEncryptedBytes : read_options -> {data : Word8Vector.vector, password : string} -> package
  val openEncryptedFile : read_options -> {path : string, password : string} -> package
  val fromFlatOpc : Xml.document -> package
  val toFlatOpc : package -> Xml.document
  val close : package -> unit
  val withPackage : string -> (package -> 'a) -> 'a

  (* ---- Parts, Content Types, Relationships & Properties ---- *)

  val parts : package -> part_info list
  val hasPart : package * OpcUri.part_name -> bool
  val contentTypeOf : package * OpcUri.part_name -> string option
  val contentTypes : package -> content_type_rule list

  val readPartBytes : package * OpcUri.part_name -> Word8Vector.vector
  val readPartXml : package * OpcUri.part_name -> Xml.document
  val readPartXmlMce : OpcMce.config -> package * OpcUri.part_name -> Xml.document
  val streamPart : package * OpcUri.part_name * (Word8VectorSlice.slice -> unit) -> unit
  val streamPartXml : package * OpcUri.part_name -> XmlStream.reader

  val packageRelationships : package -> relationship list
  val partRelationships : package * OpcUri.part_name -> relationship list
  val findRelById : relationship list * string -> relationship option
  val findRelsByType : relationship list * string -> relationship list
  val resolveRelTarget : package * OpcUri.part_name option * relationship -> OpcUri.part_name option

  val coreProperties : package -> OpcProps.core_properties option
  val appProperties : package -> OpcProps.app_properties option
  val customProperties : package -> OpcProps.custom_property list

  (* ---- Signatures & Validation ---- *)

  val verifySignatures : package -> OpcSig.verify_report list
  val toPretty : package -> unit Pretty.doc

  datatype issue_severity = SeverityError | SeverityWarning
  type validation_issue = {
    severity : issue_severity,
    part : OpcUri.part_name option,
    code : string,
    message : string
  }
  val validate : package -> validation_issue list

  (* ---- Creation & Lossless Surgical Editor ---- *)

  val emptyEditor : unit -> editor
  val editPackage : package -> editor
  val editBytes : Word8Vector.vector -> editor
  val editFile : string -> editor
  val closeEditor : editor -> unit

  val setDefaultContentType : editor -> {extension : string, contentType : string} -> unit
  val setPartBytes : editor -> {name : OpcUri.part_name, contentType : string, data : Word8Vector.vector} -> unit
  val setPartXml : editor -> {name : OpcUri.part_name, contentType : string, doc : Xml.document} -> unit
  val removePart : editor -> OpcUri.part_name -> bool
  val addPackageRel : editor -> {relType : string, target : string, targetMode : target_mode} -> string
  val addPartRel : editor -> OpcUri.part_name * {relType : string, target : string, targetMode : target_mode} -> string
  val setPackageRel : editor -> relationship -> unit
  val setPartRel : editor -> OpcUri.part_name * relationship -> unit
  val removePackageRel : editor -> string -> bool
  val removePartRel : editor -> OpcUri.part_name * string -> bool

  val setCoreProperties : editor -> OpcProps.core_properties -> unit
  val setAppProperties : editor -> OpcProps.app_properties -> unit
  val setCustomProperties : editor -> OpcProps.custom_property list -> unit

  (* Sign the committed package with ISO/IEC 29500-2 section 13 XMLDSig. *)
  val signEditor : editor -> {
    algorithm : OpcSig.sig_alg,
    privateKey : OpcSig.private_key,
    certificateDer : Word8Vector.vector,
    signingTime : DateTime.instant option
  } -> unit

  val commitToBytes : write_options -> editor -> Word8Vector.vector
  val commitToFile : write_options -> editor -> string -> unit
  val commitAtomic : write_options -> editor -> string -> unit
  val commitEncryptedBytes : write_options * OpcCrypto.encrypt_options -> {editor : editor, password : string} -> Word8Vector.vector
  val commitEncryptedFile : write_options * OpcCrypto.encrypt_options -> {editor : editor, password : string, outPath : string} -> unit
end
```

---

### Library 2: `lib/ooxml` (`library.build`)

```text
requires binary collections unicode encoding uri digest calendar pretty xml xdm xpath xsd color geom2d geom3d image png jpeg tiff math finance font archive zip opc end
exports (signature OOXML_NS, structure OoxmlNs,
         signature OOXML_UNIT, structure OoxmlUnit,
         signature OOXML_COLOR, structure OoxmlColor,
         signature OOXML_DRAWING, structure OoxmlDrawing,
         signature OOXML_MATH, structure OoxmlMath,
         signature OOXML_CHART, structure OoxmlChart,
         signature OOXML_NUM_FMT, structure OoxmlNumFmt,
         signature OOXML_FORMULA, structure OoxmlFormula,
         signature OOXML_DOCX, structure OoxmlDocx,
         signature OOXML_XLSX, structure OoxmlXlsx,
         signature OOXML_XLSX_STREAM, structure OoxmlXlsxStream,
         signature OOXML_PPTX, structure OoxmlPptx,
         signature OOXML_VALIDATE, structure OoxmlValidate,
         signature OOXML, structure Ooxml)
```

*(Internal implementation files are cleanly modularized per domain -- e.g.
`ooxml_vml.sml`, `ooxml_theme.sml`, `ooxml_prst_geom.sml`, `ooxml_docx_styles.sml`,
`ooxml_docx_num.sml`, `ooxml_docx_edit.sml`, `ooxml_xlsx_styles.sml`,
`ooxml_xlsx_edit.sml`, `ooxml_formula_eval.sml`, `ooxml_pptx_inherit.sml`,
`ooxml_pptx_edit.sml`, `ooxml_math_font.sml` -- all demand-loaded so clients pay
zero compile/load cost for domains they never reference.)*

#### 2.1 `OOXML_NS` (`lib/ooxml/ooxml_ns_sig.sml`)

```sml
(* Unified ISO/IEC 29500-1 (Strict), ISO/IEC 29500-4 (Transitional), and
   Office 2010-365 namespace, relationship-type, content-type, and ST_Xstring
   (`_xHHHH_`) registry.

   Area: Data formats *)
signature OOXML_NS =
sig
  datatype conformance = Transitional | Strict

  datatype ns_family =
      NsWml          (* WordprocessingML main *)
    | NsSml          (* SpreadsheetML main *)
    | NsPml          (* PresentationML main *)
    | NsDml          (* DrawingML main *)
    | NsDmlChart     (* DrawingML chart *)
    | NsDmlDiagram   (* DrawingML diagram/SmartArt *)
    | NsDmlPic       (* DrawingML picture *)
    | NsDmlWp        (* WordprocessingDrawing *)
    | NsDmlXdr       (* SpreadsheetDrawing *)
    | NsDmlLocked    (* LockedCanvas *)
    | NsMath         (* OMML *)
    | NsRel          (* officeDocument/relationships `r:` *)
    | NsPkgRel       (* package/relationships *)
    | NsMce          (* markup-compatibility *)
    | NsExtProps     (* extended-properties *)
    | NsCustomProps  (* custom-properties *)
    | NsVt           (* docPropsVTypes *)
    | NsVml          (* Part 4 VML `v:` *)
    | NsOffice       (* Part 4 Office `o:` *)
    | NsVmlWord      (* Part 4 `w10:` *)
    | NsVmlExcel     (* Part 4 `x:` *)
    | NsW14 | NsW15 | NsW16Se | NsW16Cid
    | NsX14 | NsX15 | NsXr | NsXltc | NsXlda
    | NsP14 | NsP15 | NsP159
    | NsA14 | NsA16 | NsAsvg | NsChartEx

  datatype rel_kind =
      RelOfficeDocument
    | RelCoreProperties
    | RelExtendedProperties
    | RelCustomProperties
    | RelThumbnail
    | RelStyles
    | RelNumbering
    | RelSettings
    | RelWebSettings
    | RelFontTable
    | RelFootnotes
    | RelEndnotes
    | RelComments
    | RelCommentsExtended
    | RelHeader
    | RelFooter
    | RelHyperlink
    | RelImage
    | RelChart
    | RelChartEx
    | RelTheme
    | RelWorksheet
    | RelChartsheet
    | RelSharedStrings
    | RelCalcChain
    | RelTable
    | RelPivotTable
    | RelPivotCacheDef
    | RelPivotCacheRecs
    | RelDrawing
    | RelVmlDrawing
    | RelExternalLink
    | RelThreadedComments
    | RelPersons
    | RelMetadata
    | RelSlide
    | RelSlideLayout
    | RelSlideMaster
    | RelNotesSlide
    | RelNotesMaster
    | RelHandoutMaster
    | RelPresProps
    | RelViewProps
    | RelTableStyles
    | RelCommentAuthors
    | RelVbaProject
    | RelCustomXml
    | RelPackage
    | RelOleObject
    | RelAudio
    | RelVideo
    | RelDigitalSignatureOrigin
    | RelDigitalSignature

  val nsUri : conformance * ns_family -> string
  val nsPrefix : ns_family -> string
  val classifyNs : string -> (ns_family * conformance option) option
  val isFamily : ns_family -> XmlName.qname -> bool
  val isElem : ns_family * string -> Xml.element -> bool

  val relUri : conformance * rel_kind -> string
  val classifyRel : string -> (rel_kind * conformance option) option
  val detectConformance : Opc.package -> conformance

  (* Convert all Strict <-> Transitional namespace URIs and relationship URIs
     in an XML document or relationship list. *)
  val convertXmlConformance : conformance -> Xml.document -> Xml.document

  (* ECMA-376 section 22.9.2.19 `ST_Xstring` `_xHHHH_` escape decoder & encoder. *)
  val decodeXstring : string -> string
  val encodeXstring : string -> string
end
```

#### 2.2 `OOXML_UNIT` (`lib/ooxml/ooxml_unit_sig.sml`)

```sml
(* Exact typed OOXML measurement, coordinate, percentage, and angle codecs.
   1 inch = 914400 EMU = 72 pt = 1440 twips (dxa) = 144 half-points.

   Area: Data formats *)
signature OOXML_UNIT =
sig
  type emu = IntInf.int
  type twip = IntInf.int

  val emuPerInch : emu
  val emuPerPt : emu
  val emuPerCm : emu
  val emuPerMm : emu
  val emuPerTwip : emu

  val ptToEmu : real -> emu
  val emuToPt : emu -> real
  val inchToEmu : real -> emu
  val emuToInch : emu -> real
  val mmToEmu : real -> emu
  val emuToMm : emu -> real
  val twipToEmu : twip -> emu
  val emuToTwip : emu -> twip
  val halfPtToPt : int -> real
  val ptToHalfPt : real -> int

  (* DrawingML angles (1/60000 degree) and percentages (1/1000 percent). *)
  val degToAngle60000 : real -> IntInf.int
  val angle60000ToDeg : IntInf.int -> real
  val fracToPct1000 : real -> IntInf.int
  val pct1000ToFrac : IntInf.int -> real

  (* Parse `ST_UniversalMeasure` (e.g. `"12.5pt"`, `"1.5in"`, `"20mm"`) to EMU. *)
  val parseUniversalMeasure : string -> emu option

  (* Parse/format `ST_OnOff` across Transitional (`"1"`/`"0"`/`"true"`/`"false"`/`"on"`/`"off"`)
     and Strict (`"true"`/`"false"`). *)
  val parseOnOff : string -> bool option
  val formatOnOff : OoxmlNs.conformance -> bool -> string
end
```

#### 2.3 `OOXML_COLOR` (`lib/ooxml/ooxml_color_sig.sml`)

```sml
(* DrawingML, WordprocessingML, and SpreadsheetML color model, all 28 DrawingML
   color transforms, Theme color/font/format schemes, and `lib/color` bridge.

   Area: Data formats *)
signature OOXML_COLOR =
sig
  datatype scheme_slot =
      Dk1 | Lt1 | Dk2 | Lt2
    | Accent1 | Accent2 | Accent3 | Accent4 | Accent5 | Accent6
    | Hlink | FolHlink
    | Bg1 | Tx1 | Bg2 | Tx2 | PhClr

  datatype color_transform =
      Tint of real | Shade of real
    | Alpha of real | AlphaMod of real | AlphaOff of real
    | Hue of real | HueMod of real | HueOff of real
    | Sat of real | SatMod of real | SatOff of real
    | Lum of real | LumMod of real | LumOff of real
    | Red of real | RedMod of real | RedOff of real
    | Green of real | GreenMod of real | GreenOff of real
    | Blue of real | BlueMod of real | BlueOff of real
    | Comp | Inv | Gray | Gamma | InvGamma

  datatype color_spec =
      Srgb of string * color_transform list
    | Scrgb of {r : real, g : real, b : real, transforms : color_transform list}
    | Hsl of {h : real, s : real, l : real, transforms : color_transform list}
    | Preset of string * color_transform list
    | System of {name : string, lastClr : string option, transforms : color_transform list}
    | Scheme of scheme_slot * color_transform list
    | ExcelIndexed of int * real option

  type font_collection = {
    latin : string,
    eastAsia : string,
    complexScript : string,
    scripts : (string * string) list
  }

  type theme = {
    name : string,
    clrSchemeName : string,
    colors : (scheme_slot * color_spec) list,
    fontSchemeName : string,
    majorFont : font_collection,
    minorFont : font_collection,
    raw : Xml.document option
  }

  type color_map = (scheme_slot * scheme_slot) list

  val defaultOfficeTheme : theme
  val parseTheme : Xml.document -> theme
  val writeTheme : OoxmlNs.conformance -> theme -> Xml.document

  val parseColorElement : Xml.element -> color_spec option
  val writeColorElement : OoxmlNs.conformance -> color_spec -> Xml.element

  (* Resolve any `color_spec` (applying theme lookup, color map, Excel tint,
     and all 28 DrawingML transforms) directly into `lib/color` `Color.t`. *)
  val resolve : {theme : theme option, colorMap : color_map, phClr : Color.t option} -> color_spec -> Color.t

  (* Resolve a 140-entry DrawingML `ST_PresetColorVal` name to `Color.t`. *)
  val presetColor : string -> Color.t option

  (* Resolve legacy 64-entry Excel indexed color palette (`0..63`) to `Color.t`. *)
  val excelIndexedColor : int -> Color.t option
end
```

#### 2.4 `OOXML_DRAWING` (`lib/ooxml/ooxml_drawing_sig.sml`)

```sml
(* DrawingML (ISO/IEC 29500-1 sections 20.1, 20.4, 20.5, 21.4) and Part 4 VML:
   fills, lines, effects, transforms, 187 preset geometries + custom geometry
   (`lib/geom2d`), 3D scenes (`lib/geom3d`), text bodies, shapes, pictures
   (with `lib/png`/`jpeg`/`tiff` probing), groups, connectors, DrawingML tables,
   SmartArt data models, Word/Excel anchors, and legacy VML.

   Area: Data formats *)
signature OOXML_DRAWING =
sig
  type xfrm = {
    offX : OoxmlUnit.emu,
    offY : OoxmlUnit.emu,
    extCx : OoxmlUnit.emu,
    extCy : OoxmlUnit.emu,
    rotDeg : real,
    flipH : bool,
    flipV : bool
  }

  datatype fill =
      NoFill
    | SolidFill of OoxmlColor.color_spec
    | GradFill of {
        stops : (real * OoxmlColor.color_spec) list,
        angleDeg : real option,
        pathKind : string option
      }
    | BlipFill of {
        embedRelId : string option,
        linkRelId : string option,
        svgRelId : string option,
        stretch : bool
      }
    | PattFill of {preset : string, fg : OoxmlColor.color_spec option, bg : OoxmlColor.color_spec option}
    | GrpFill

  type line_props = {
    width : OoxmlUnit.emu option,
    fill : fill option,
    dash : string option,
    cap : string option,
    join : string option,
    headEnd : string option,
    tailEnd : string option
  }

  datatype geometry =
      PresetGeom of {name : string, guides : (string * IntInf.int) list}
    | CustomGeom of {paths : Geom2d.segment list list, raw : Xml.element}

  type shape_props = {
    xfrm : xfrm option,
    geometry : geometry option,
    fill : fill option,
    line : line_props option,
    has3d : bool,
    raw : Xml.element option
  }

  type text_run = {
    text : string,
    bold : bool option,
    italic : bool option,
    underline : string option,
    fontSizePt : real option,
    fontLatin : string option,
    color : OoxmlColor.color_spec option,
    hyperlinkRelId : string option,
    raw : Xml.element option
  }

  type text_para = {
    align : string option,
    level : int,
    runs : text_run list,
    raw : Xml.element option
  }

  type text_body = {
    paragraphs : text_para list,
    raw : Xml.element option
  }

  datatype shape_node =
      Shape of {id : int, name : string, descr : string, spPr : shape_props, txBody : text_body option, raw : Xml.element option}
    | Picture of {id : int, name : string, descr : string, blip : fill, spPr : shape_props, raw : Xml.element option}
    | Connector of {id : int, name : string, spPr : shape_props, raw : Xml.element option}
    | Group of {id : int, name : string, xfrm : xfrm option, children : shape_node list, raw : Xml.element option}
    | TableGraphic of {id : int, name : string, xfrm : xfrm option, rows : text_body list list, raw : Xml.element option}
    | ChartGraphic of {id : int, name : string, xfrm : xfrm option, chartRelId : string, raw : Xml.element option}
    | SmartArtGraphic of {id : int, name : string, xfrm : xfrm option, dataRelId : string option, layoutRelId : string option, raw : Xml.element option}
    | OtherGraphic of {id : int, name : string, xfrm : xfrm option, raw : Xml.element}

  (* WordprocessingDrawing (`wp:inline` / `wp:anchor`) *)
  datatype word_drawing =
      WpInline of {cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, id : int, name : string, descr : string, content : shape_node, raw : Xml.element option}
    | WpAnchor of {cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, behindDoc : bool, wrapKind : string, id : int, name : string, descr : string, content : shape_node, raw : Xml.element option}

  (* SpreadsheetDrawing (`xdr:twoCellAnchor` / `oneCellAnchor` / `absoluteAnchor`) *)
  type cell_marker = {col : int, colOff : OoxmlUnit.emu, row : int, rowOff : OoxmlUnit.emu}
  datatype sheet_anchor =
      TwoCellAnchor of {from : cell_marker, to : cell_marker, content : shape_node, raw : Xml.element option}
    | OneCellAnchor of {from : cell_marker, cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, content : shape_node, raw : Xml.element option}
    | AbsoluteAnchor of {x : OoxmlUnit.emu, y : OoxmlUnit.emu, cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, content : shape_node, raw : Xml.element option}

  (* Part 4 Legacy VML shape representation (e.g. Excel legacy comments & Word `w:pict`). *)
  type vml_shape = {
    id : string option,
    shapeType : string option,
    style : string option,
    text : string option,
    raw : Xml.element
  }

  (* Evaluate any of the 187 ECMA-376 preset geometries into 2D vector paths (`lib/geom2d`). *)
  val evalPresetGeometry : {name : string, guides : (string * IntInf.int) list, width : real, height : real} -> Geom2d.segment list list option

  (* Probe embedded PNG/JPEG/TIFF image bytes via `lib/png`/`lib/jpeg`/`lib/tiff` to compute EMU size. *)
  val probeImageEmu : Word8Vector.vector -> {contentType : string, extension : string, cx : OoxmlUnit.emu, cy : OoxmlUnit.emu} option

  val parseWordDrawing : Xml.element -> word_drawing option
  val writeWordDrawing : OoxmlNs.conformance -> word_drawing -> Xml.element
  val parseSheetDrawing : Xml.document -> sheet_anchor list
  val writeSheetDrawing : OoxmlNs.conformance -> sheet_anchor list -> Xml.document
  val parseVmlShapes : Xml.document -> vml_shape list
  val extractText : text_body -> string
end
```

#### 2.5 `OOXML_MATH` (`lib/ooxml/ooxml_math_sig.sml`)

```sml
(* ISO/IEC 29500-1 section 22.1 Office Math Markup Language (OMML `m:`)
   parser, AST, serializer, plain-text linearization, and bidirectional
   bridge to `lib/font` `FontMath.math_ast` (and LaTeX math).

   Area: Data formats *)
signature OOXML_MATH =
sig
  datatype frac_type = BarFrac | SkewedFrac | LinearFrac | NoBarFrac

  datatype omml =
      MRun of {text : string, script : string option, style : string option, normal : bool}
    | MFrac of {kind : frac_type, num : omml list, den : omml list}
    | MRad of {deg : omml list option, base : omml list}
    | MNary of {chr : string, limLoc : string option, sub : omml list option, sup : omml list option, base : omml list}
    | MSub of {base : omml list, sub : omml list}
    | MSup of {base : omml list, sup : omml list}
    | MSubSup of {base : omml list, sub : omml list, sup : omml list}
    | MPre of {sub : omml list, sup : omml list, base : omml list}
    | MDelim of {begChr : string, sepChr : string, endChr : string, items : omml list list}
    | MMatrix of omml list list list
    | MEqArr of omml list list
    | MFunc of {name : omml list, base : omml list}
    | MAcc of {chr : string, base : omml list}
    | MBar of {pos : string, base : omml list}
    | MBox of omml list
    | MBorderBox of omml list
    | MGroupChr of {chr : string, pos : string option, base : omml list}
    | MLimLow of {base : omml list, lim : omml list}
    | MLimUpp of {base : omml list, lim : omml list}
    | MPhant of omml list
    | MRaw of Xml.element

  type math_expr = {
    isParagraph : bool,
    nodes : omml list,
    raw : Xml.element option
  }

  val parseElement : Xml.element -> math_expr option
  val writeElement : OoxmlNs.conformance -> math_expr -> Xml.element
  val toPlainText : math_expr -> string

  (* Bidirectional bridge to `lib/font` `FontMath.math_ast` & LaTeX math! *)
  val toFontMath : math_expr -> FontMath.math_ast
  val fromFontMath : {isParagraph : bool} -> FontMath.math_ast -> math_expr
  val fromLatex : {isParagraph : bool} -> string -> math_expr
end
```

#### 2.6 `OOXML_CHART` (`lib/ooxml/ooxml_chart_sig.sml`)

```sml
(* DrawingML Charts (`c:`, ISO/IEC 29500-1 section 21.2) and Office 2016+
   ChartEx (`cx:`) reader, creator, and updater.

   Area: Data formats *)
signature OOXML_CHART =
sig
  datatype chart_kind =
      BarChart of {direction : string, grouping : string}
    | Bar3dChart
    | LineChart of {grouping : string}
    | Line3dChart
    | PieChart
    | Pie3dChart
    | DoughnutChart
    | OfPieChart
    | AreaChart of {grouping : string}
    | Area3dChart
    | ScatterChart of {style : string}
    | BubbleChart
    | RadarChart
    | StockChart
    | SurfaceChart
    | Surface3dChart
    | ChartEx of string  (* waterfall, treemap, sunburst, boxWhisker, histogram, funnel, regionMap *)

  type string_data = {
    formula : string option,
    values : (int * string) list
  }

  type num_data = {
    formula : string option,
    formatCode : string option,
    values : (int * real) list
  }

  type series = {
    idx : int,
    order : int,
    name : string_data option,
    categories : string_data option,
    values : num_data option,
    xValues : num_data option,
    bubbleSizes : num_data option,
    raw : Xml.element option
  }

  type axis = {
    id : int,
    kind : string,
    position : string,
    title : string option,
    numFmt : string option,
    crossAx : int,
    minVal : real option,
    maxVal : real option,
    raw : Xml.element option
  }

  type chart = {
    title : string option,
    plots : (chart_kind * series list) list,
    axes : axis list,
    legendPos : string option,
    externalDataRelId : string option,
    raw : Xml.document option
  }

  val parse : Xml.document -> chart
  val write : OoxmlNs.conformance -> chart -> Xml.document
  val updateSeriesValues : {seriesIdx : int, values : real list, formula : string option} -> chart -> chart
end
```

#### 2.7 `OOXML_NUM_FMT` (`lib/ooxml/ooxml_num_fmt_sig.sml`)

```sml
(* SpreadsheetML Excel date serials (1900 with Lotus 1900-02-29 bug, and 1904)
   bridged to `lib/calendar`, plus full 4-section Excel custom number-format
   compiler and formatter (built-in IDs 0..49 and custom format strings).

   Area: Data formats *)
signature OOXML_NUM_FMT =
sig
  datatype date_system = Date1900 | Date1904

  type compiled_format

  (* Built-in ECMA-376 section 18.8.30 format code for IDs `0..49`. *)
  val builtinCode : int -> string option

  (* `isDateFormat code` heuristically detects date/time formats (matching Excel/POI/openpyxl). *)
  val isDateFormat : string -> bool

  (* Compile an Excel 4-section format string (`pos;neg;zero;text`). *)
  val compile : string -> compiled_format

  (* Format a numeric or text cell value according to `compiled_format` and `date_system`. *)
  val formatNumber : {dateSystem : date_system} -> compiled_format -> real -> string
  val formatText : compiled_format -> string -> string

  (* Exact Excel serial <-> `lib/calendar` date/time conversions.
     In `Date1900`: `1.0` = 1900-01-01, `60.0` = fictional 1900-02-29 (represented as `NONE` or flagged), `61.0` = 1900-03-01. *)
  val serialToDateTime : date_system -> real -> DateTime.plain option
  val isLotusLeapBugSerial : date_system -> real -> bool
  val dateTimeToSerial : date_system -> DateTime.plain -> real
end
```

#### 2.8 `OOXML_FORMULA` (`lib/ooxml/ooxml_formula_sig.sml`)

```sml
(* ECMA-376 section 18.17 SpreadsheetML formula lexer, parser, AST,
   A1 <-> R1C1 reference codec, shared-formula relative shifter, SCC
   dependency graph, and pure-SML evaluator over `calendar`, `math`, `finance`.

   Area: Data formats *)
signature OOXML_FORMULA =
sig
  type cell_ref = {
    col : int,         (* 0-based: A=0 .. XFD=16383 *)
    row : int,         (* 0-based: 1=0 .. 1048575 *)
    colAbs : bool,
    rowAbs : bool
  }

  datatype area_ref =
      SingleCell of {sheet : string option, endSheet : string option, cell : cell_ref}
    | CellRange of {sheet : string option, endSheet : string option, topLeft : cell_ref, bottomRight : cell_ref}
    | ColRange of {sheet : string option, col1 : int, abs1 : bool, col2 : int, abs2 : bool}
    | RowRange of {sheet : string option, row1 : int, abs1 : bool, row2 : int, abs2 : bool}
    | StructRef of {table : string option, spec : string}

  datatype excel_error =
      ErrNull | ErrDiv0 | ErrValue | ErrRef | ErrName | ErrNum | ErrNA
    | ErrGettingData | ErrSpill | ErrCalc

  datatype value =
      VEmpty
    | VNum of real
    | VStr of string
    | VBool of bool
    | VErr of excel_error
    | VArray of value list list

  datatype expr =
      ENum of real
    | EStr of string
    | EBool of bool
    | EErr of excel_error
    | ERef of area_ref
    | EName of {sheet : string option, name : string}
    | EArray of expr list list
    | EUnary of string * expr
    | EBinary of string * expr * expr
    | EPostfix of string * expr         (* `%`, `#` spill *)
    | ECall of string * expr list
    | EMissingArg

  exception FormulaError of {offset : int, message : string}

  (* Cell reference codecs *)
  val parseA1 : string -> cell_ref option
  val formatA1 : cell_ref -> string
  val colToLetters : int -> string
  val lettersToCol : string -> int option
  val parseR1C1 : {baseRow : int, baseCol : int} -> string -> cell_ref option
  val formatR1C1 : {baseRow : int, baseCol : int} -> cell_ref -> string

  (* Formula parsing, serialization, and shared-formula relative shifting *)
  val parse : string -> expr
  val toString : expr -> string
  val shift : {dRow : int, dCol : int} -> expr -> expr
  val referencedAreas : expr -> area_ref list

  (* Pure evaluation context *)
  type eval_env = {
    currentSheet : string,
    currentCell : {row : int, col : int},
    dateSystem : OoxmlNumFmt.date_system,
    resolveCell : string * int * int -> value,
    resolveName : string option * string -> expr option,
    resolveStructRef : string option * string -> value option
  }

  val eval : eval_env -> expr -> value
  val errorToString : excel_error -> string
  val parseError : string -> excel_error option
end
```

#### 2.9 `OOXML_DOCX` (`lib/ooxml/ooxml_docx_sig.sml`)

```sml
(* ISO/IEC 29500-1 section 17 & Part 4 WordprocessingML (`.docx`, `.docm`,
   `.dotx`, `.dotm`) reader, style/numbering cascade resolver, creator, and
   lossless surgical updater (`editor`).

   Area: Data formats *)
signature OOXML_DOCX =
sig
  type document
  type editor

  type run_props = {
    styleId : string option,
    bold : bool option,
    italic : bool option,
    underline : string option,
    strike : bool option,
    smallCaps : bool option,
    allCaps : bool option,
    vanish : bool option,
    fontAscii : string option,
    fontHAnsi : string option,
    fontEastAsia : string option,
    fontCs : string option,
    sizeHalfPt : int option,
    color : string option,
    highlight : string option,
    vertAlign : string option,
    lang : string option,
    rtl : bool option,
    raw : Xml.element option
  }

  val emptyRunProps : run_props

  datatype run_item =
      RText of string
    | RTab
    | RBreak of string          (* textWrapping | page | column *)
    | RCr
    | RSoftHyphen
    | RNoBreakHyphen
    | RSym of {font : string, charHex : string}
    | RDrawing of OoxmlDrawing.word_drawing
    | RPict of OoxmlDrawing.vml_shape
    | RFootnoteRef of int
    | REndnoteRef of int
    | RCommentRef of int
    | RFldChar of {kind : string, dirty : bool}
    | RInstrText of string
    | RDelText of string
    | RPageNum
    | RRaw of Xml.element

  type run = {
    props : run_props,
    items : run_item list,
    raw : Xml.element option
  }

  datatype inline_node =
      IRun of run
    | IHyperlink of {relId : string option, anchor : string option, tooltip : string option, children : inline_node list, raw : Xml.element option}
    | ISimpleField of {instr : string, children : inline_node list, raw : Xml.element option}
    | IMath of OoxmlMath.math_expr
    | IBookmarkStart of {id : int, name : string}
    | IBookmarkEnd of int
    | ICommentRangeStart of int
    | ICommentRangeEnd of int
    | IIns of {id : int, author : string, date : string option, children : inline_node list}
    | IDel of {id : int, author : string, date : string option, children : inline_node list}
    | ISdtInline of {tag : string option, alias : string option, xpathBinding : string option, children : inline_node list, raw : Xml.element option}
    | IRaw of Xml.element

  type para_props = {
    styleId : string option,
    align : string option,
    outlineLvl : int option,
    numId : int option,
    ilvl : int option,
    spaceBeforeTwip : int option,
    spaceAfterTwip : int option,
    lineSpacingTwip : int option,
    indentLeftTwip : int option,
    indentRightTwip : int option,
    indentFirstLineTwip : int option,
    keepNext : bool option,
    keepLines : bool option,
    pageBreakBefore : bool option,
    bidi : bool option,
    raw : Xml.element option
  }

  val emptyParaProps : para_props

  type paragraph = {
    props : para_props,
    inlines : inline_node list,
    raw : Xml.element option
  }

  type table_cell = {
    gridSpan : int,
    vMerge : string option,     (* SOME "restart" | SOME "continue" | NONE *)
    widthTwip : int option,
    blocks : block list,
    raw : Xml.element option
  }

  and table_row = {
    isHeader : bool,
    cantSplit : bool,
    cells : table_cell list,
    raw : Xml.element option
  }

  and table = {
    styleId : string option,
    gridColsTwip : int list,
    rows : table_row list,
    raw : Xml.element option
  }

  and block =
      BParagraph of paragraph
    | BTable of table
    | BSdtBlock of {tag : string option, alias : string option, xpathBinding : string option, blocks : block list, raw : Xml.element option}
    | BRaw of Xml.element

  type section_props = {
    pageWidthTwip : int,
    pageHeightTwip : int,
    landscape : bool,
    marginTopTwip : int,
    marginBottomTwip : int,
    marginLeftTwip : int,
    marginRightTwip : int,
    differentFirstPage : bool,
    headerRels : (string * string) list,
    footerRels : (string * string) list,
    raw : Xml.element option
  }

  type comment = {
    id : int,
    author : string,
    initials : string option,
    date : DateTime.instant option,
    paraId : string option,
    parentParaId : string option,  (* Office 365 threaded comments *)
    resolved : bool,
    blocks : block list
  }

  type note = {id : int, noteType : string option, blocks : block list}

  type style_def = {
    id : string,
    kind : string,
    name : string option,
    basedOn : string option,
    isDefault : bool,
    pPr : para_props option,
    rPr : run_props option
  }

  (* Opening & Inspection *)
  val fromPackage : Opc.package -> document
  val openBytes : Word8Vector.vector -> document
  val openFile : string -> document
  val close : document -> unit
  val packageOf : document -> Opc.package
  val conformanceOf : document -> OoxmlNs.conformance

  val bodyBlocks : document -> block list
  val finalSection : document -> section_props
  val styles : document -> style_def list
  val resolveParaProps : document -> paragraph -> para_props
  val resolveRunProps : document -> paragraph * run -> run_props
  val resolveNumberLabel : document -> {numId : int, ilvl : int, counters : int list} -> string option
  val headers : document -> (string * block list) list
  val footers : document -> (string * block list) list
  val footnotes : document -> note list
  val endnotes : document -> note list
  val comments : document -> comment list
  val theme : document -> OoxmlColor.theme option
  val charts : document -> (OpcUri.part_name * OoxmlChart.chart) list
  val hasMacros : document -> bool

  (* Text & Pretty Extraction *)
  val extractText : document -> string
  val toPretty : document -> unit Pretty.doc

  (* From-Scratch Creation & Lossless Surgical Editor *)
  val createEditor : {conformance : OoxmlNs.conformance} -> editor
  val editDocument : document -> editor
  val editBytes : Word8Vector.vector -> editor
  val editFile : string -> editor
  val closeEditor : editor -> unit
  val opcEditorOf : editor -> Opc.editor

  val appendParagraph : editor -> paragraph -> unit
  val insertParagraphAt : editor -> int * paragraph -> unit
  val appendTable : editor -> table -> unit
  val setTableCellText : editor -> {tableIndex : int, row : int, col : int, text : string} -> unit
  val replaceText : editor -> {find : string, replace : string} -> int
  val fillMergeFields : editor -> (string * string) list -> int
  val setSdtTextByTag : editor -> {tag : string, text : string} -> int
  val addImage : editor -> {bytes : Word8Vector.vector, name : string, descr : string, cx : OoxmlUnit.emu option, cy : OoxmlUnit.emu option} -> OoxmlDrawing.word_drawing
  val addComment : editor -> {author : string, initials : string option, date : DateTime.instant option, text : string} -> int
  val addFootnote : editor -> string -> int
  val setHeader : editor -> {kind : string, blocks : block list} -> unit
  val setFooter : editor -> {kind : string, blocks : block list} -> unit
  val acceptAllRevisions : editor -> int
  val rejectAllRevisions : editor -> int

  val commitToBytes : Opc.write_options -> editor -> Word8Vector.vector
  val commitToFile : Opc.write_options -> editor -> string -> unit
  val commitAtomic : Opc.write_options -> editor -> string -> unit
end
```

#### 2.10 `OOXML_XLSX` (`lib/ooxml/ooxml_xlsx_sig.sml`)

```sml
(* ISO/IEC 29500-1 section 18 & Part 4 SpreadsheetML (`.xlsx`, `.xlsm`,
   `.xltx`, `.xltm`) random-access reader, style/formula resolver, creator,
   and lossless surgical updater (`editor`).

   Area: Data formats *)
signature OOXML_XLSX =
sig
  type workbook
  type editor

  datatype sheet_state = Visible | Hidden | VeryHidden

  datatype cell_value =
      CEmpty
    | CNumber of real
    | CString of string
    | CBool of bool
    | CError of OoxmlFormula.excel_error
    | CDate of DateTime.plain

  datatype formula_kind =
      FNormal
    | FArray of string
    | FSharedMaster of {si : int, refRange : string}
    | FSharedRef of int
    | FDataTable of string

  type cell_formula = {
    text : string,
    kind : formula_kind
  }

  type cell = {
    row : int,                (* 0-based *)
    col : int,                (* 0-based *)
    value : cell_value,
    styleIdx : int option,
    formula : cell_formula option,
    raw : Xml.element option
  }

  type sheet_info = {
    name : string,
    sheetId : int,
    relId : string,
    partName : OpcUri.part_name,
    state : sheet_state,
    isChartsheet : bool
  }

  type defined_name = {
    name : string,
    formula : string,
    localSheetId : int option,
    hidden : bool
  }

  type table_def = {
    id : int,
    name : string,
    displayName : string,
    refRange : string,
    columns : string list,
    totalsRowShown : bool,
    styleName : string option
  }

  type comment_entry = {
    cellRef : string,
    author : string,
    text : string,
    isThreaded : bool,
    parentId : string option
  }

  type cell_style = {
    numFmtId : int,
    numFmtCode : string option,
    fontName : string option,
    fontSizePt : real option,
    bold : bool,
    italic : bool,
    fontColor : OoxmlColor.color_spec option,
    fillColor : OoxmlColor.color_spec option,
    hAlign : string option,
    vAlign : string option,
    wrapText : bool
  }

  (* Opening & Inspection *)
  val fromPackage : Opc.package -> workbook
  val openBytes : Word8Vector.vector -> workbook
  val openFile : string -> workbook
  val close : workbook -> unit
  val packageOf : workbook -> Opc.package
  val conformanceOf : workbook -> OoxmlNs.conformance
  val dateSystemOf : workbook -> OoxmlNumFmt.date_system
  val hasMacros : workbook -> bool

  val sheets : workbook -> sheet_info list
  val findSheet : workbook * string -> sheet_info option
  val definedNames : workbook -> defined_name list
  val sharedStrings : workbook -> string vector
  val styleOf : workbook * int -> cell_style option
  val theme : workbook -> OoxmlColor.theme option

  val readSheetCells : workbook * sheet_info -> cell list
  val readCell : workbook * sheet_info * {row : int, col : int} -> cell option
  val formatCell : workbook -> cell -> string
  val mergedRanges : workbook * sheet_info -> string list
  val sheetTables : workbook * sheet_info -> table_def list
  val sheetComments : workbook * sheet_info -> comment_entry list
  val sheetDrawings : workbook * sheet_info -> OoxmlDrawing.sheet_anchor list
  val sheetCharts : workbook * sheet_info -> (OpcUri.part_name * OoxmlChart.chart) list
  val pivotTableParts : workbook * sheet_info -> OpcUri.part_name list

  (* Formula evaluation across the entire workbook (topological SCC order) *)
  val evaluateCell : workbook * string * {row : int, col : int} -> OoxmlFormula.value
  val toPretty : workbook -> unit Pretty.doc

  (* From-Scratch Creation & Lossless Surgical Editor *)
  val createEditor : {conformance : OoxmlNs.conformance, dateSystem : OoxmlNumFmt.date_system} -> editor
  val editWorkbook : workbook -> editor
  val editBytes : Word8Vector.vector -> editor
  val editFile : string -> editor
  val closeEditor : editor -> unit
  val opcEditorOf : editor -> Opc.editor

  val addSheet : editor -> string -> unit
  val renameSheet : editor -> {from : string, to : string} -> unit
  val removeSheet : editor -> string -> bool
  val setCell : editor -> {sheet : string, row : int, col : int, value : cell_value, styleIdx : int option} -> unit
  val setFormula : editor -> {sheet : string, row : int, col : int, formula : string, cachedValue : cell_value option, styleIdx : int option} -> unit
  val clearCell : editor -> {sheet : string, row : int, col : int} -> unit
  val mergeCells : editor -> {sheet : string, refRange : string} -> unit
  val setDefinedName : editor -> defined_name -> unit
  val addStyle : editor -> cell_style -> int
  val addComment : editor -> {sheet : string, cellRef : string, author : string, text : string} -> unit
  val recalculate : editor -> unit

  val commitToBytes : Opc.write_options -> editor -> Word8Vector.vector
  val commitToFile : Opc.write_options -> editor -> string -> unit
  val commitAtomic : Opc.write_options -> editor -> string -> unit
end
```

#### 2.11 `OOXML_XLSX_STREAM` (`lib/ooxml/ooxml_xlsx_stream_sig.sml`)

```sml
(* Constant-memory O(1)-per-row streaming SpreadsheetML worksheet reader and
   writer coupling `Zip.streamEntry` <-> `XmlStream.pushDecoder` and
   `XmlStream.writerToByteSink` <-> `ZipStream`.

   Area: Data formats *)
signature OOXML_XLSX_STREAM =
sig
  type streamed_row = {
    rowIndex : int,        (* 0-based *)
    cells : OoxmlXlsx.cell list
  }

  (* `foldRows wb sheet f init` streams `sheet` in O(1) memory per row. *)
  val foldRows : OoxmlXlsx.workbook * OoxmlXlsx.sheet_info -> (streamed_row * 'a -> 'a) -> 'a -> 'a

  (* `appRows wb sheet f` streams every row of `sheet` to `f` in O(1) memory. *)
  val appRows : OoxmlXlsx.workbook * OoxmlXlsx.sheet_info -> (streamed_row -> unit) -> unit

  (* Constant-memory streaming `.xlsx` writer emitting ZIP64-ready inlineStr/numeric
     worksheets directly to disk or a byte sink without buffering rows in RAM. *)
  type writer
  type sheet_writer

  val writeToFile : {conformance : OoxmlNs.conformance, dateSystem : OoxmlNumFmt.date_system, zipOptions : Zip.write_options} -> string -> writer
  val writeToBytes : {conformance : OoxmlNs.conformance, dateSystem : OoxmlNumFmt.date_system, zipOptions : Zip.write_options} -> writer * (unit -> Word8Vector.vector)

  val beginSheet : writer -> string -> sheet_writer
  val writeRow : sheet_writer -> {rowIndex : int, cells : (int * OoxmlXlsx.cell_value) list} -> unit
  val endSheet : sheet_writer -> unit
  val finishWriter : writer -> unit
end
```

#### 2.12 `OOXML_PPTX` (`lib/ooxml/ooxml_pptx_sig.sml`)

```sml
(* ISO/IEC 29500-1 section 19 & Part 4 PresentationML (`.pptx`, `.pptm`,
   `.potx`, `.potm`, `.ppsx`, `.ppsm`) reader with 3-tier Master -> Layout ->
   Slide placeholder inheritance, creator, and lossless surgical updater.

   Area: Data formats *)
signature OOXML_PPTX =
sig
  type presentation
  type editor

  type placeholder_ref = {
    phType : string option,    (* title, ctrTitle, subTitle, body, dt, ftr, sldNum, pic, tbl, chart, ... *)
    idx : int option
  }

  type slide_shape = {
    placeholder : placeholder_ref option,
    node : OoxmlDrawing.shape_node
  }

  type slide_transition = {
    kind : string,             (* fade, push, wipe, split, morph, ... *)
    speed : string option,
    advanceOnClick : bool,
    advanceAfterMs : int option,
    raw : Xml.element
  }

  type slide_comment = {
    authorId : int,
    authorName : string option,
    text : string,
    date : DateTime.instant option
  }

  type slide_layout = {
    partName : OpcUri.part_name,
    name : string,
    layoutType : string option,
    shapes : slide_shape list
  }

  type slide_master = {
    partName : OpcUri.part_name,
    theme : OoxmlColor.theme option,
    colorMap : OoxmlColor.color_map,
    layouts : slide_layout list,
    shapes : slide_shape list
  }

  type slide = {
    index : int,
    slideId : int,
    partName : OpcUri.part_name,
    layoutPart : OpcUri.part_name option,
    hidden : bool,
    shapes : slide_shape list,
    notesText : string option,
    comments : slide_comment list,
    transition : slide_transition option,
    hasAnimations : bool
  }

  (* Opening & Inspection *)
  val fromPackage : Opc.package -> presentation
  val openBytes : Word8Vector.vector -> presentation
  val openFile : string -> presentation
  val close : presentation -> unit
  val packageOf : presentation -> Opc.package
  val conformanceOf : presentation -> OoxmlNs.conformance
  val slideSize : presentation -> {cx : OoxmlUnit.emu, cy : OoxmlUnit.emu}
  val hasMacros : presentation -> bool

  val masters : presentation -> slide_master list
  val slides : presentation -> slide list

  (* Resolve effective geometry (`xfrm`) of a placeholder shape through
     Slide -> SlideLayout -> SlideMaster inheritance. *)
  val resolveShapeXfrm : presentation * slide * slide_shape -> OoxmlDrawing.xfrm option
  val extractText : presentation -> string
  val toPretty : presentation -> unit Pretty.doc

  (* From-Scratch Creation & Lossless Surgical Editor *)
  val createEditor : {conformance : OoxmlNs.conformance, width : OoxmlUnit.emu, height : OoxmlUnit.emu} -> editor
  val editPresentation : presentation -> editor
  val editBytes : Word8Vector.vector -> editor
  val editFile : string -> editor
  val closeEditor : editor -> unit
  val opcEditorOf : editor -> Opc.editor

  val addBlankSlide : editor -> int
  val addTitleAndBodySlide : editor -> {title : string, body : string list} -> int
  val cloneSlide : editor -> int -> int
  val removeSlide : editor -> int -> bool
  val reorderSlides : editor -> int list -> unit
  val setSlideNotes : editor -> {slideIndex : int, notes : string} -> unit
  val replaceText : editor -> {find : string, replace : string} -> int
  val replaceSlidePlaceholder : editor -> {slideIndex : int, phType : string, text : string} -> bool
  val addSlideImage : editor -> {slideIndex : int, bytes : Word8Vector.vector, name : string, xfrm : OoxmlDrawing.xfrm} -> unit

  val commitToBytes : Opc.write_options -> editor -> Word8Vector.vector
  val commitToFile : Opc.write_options -> editor -> string -> unit
  val commitAtomic : Opc.write_options -> editor -> string -> unit
end
```

#### 2.13 `OOXML_VALIDATE` (`lib/ooxml/ooxml_validate_sig.sml`)

```sml
(* Three-tier OOXML validator:
   (1) OPC/MCE/security audit (XXE, external links, macros, signatures),
   (2) Office semantic constraint checker (matching Microsoft OpenXmlValidator),
   (3) Full ISO/IEC 29500-1/2/4 XSD schema validation via `lib/xsd`.

   Area: Data formats *)
signature OOXML_VALIDATE =
sig
  datatype tier = TierOpc | TierSemantic | TierXsd | TierSecurity

  datatype severity = Error | Warning | Info

  type finding = {
    tier : tier,
    severity : severity,
    part : OpcUri.part_name option,
    path : string option,
    code : string,
    message : string
  }

  type report = {
    valid : bool,
    findings : finding list
  }

  (* External links / SSRF / template-injection / macro security audit summary. *)
  type security_audit = {
    externalRelationships : (OpcUri.part_name option * Opc.relationship) list,
    hasMacros : bool,
    macroStreams : string list,
    hasActiveX : bool,
    hasExternalDataConnections : bool,
    signatures : OpcSig.verify_report list
  }

  (* Compiled ISO/IEC 29500 XSD schema bundle loaded via `lib/xsd`. *)
  type schema_set

  (* Load official ECMA-376 / ISO 29500 XSD files from a directory via `lib/xsd`
     (`Xsd.withXsdVersion1_0 true`). *)
  val loadSchemaDir : string -> schema_set

  (* Built-in OPC + semantic validation (no external XSD directory needed). *)
  val validate : Opc.package -> report

  (* Full 3-tier validation including MCE-preprocessed XSD validation against `schema_set`. *)
  val validateWithSchemas : schema_set -> Opc.package -> report

  (* Security audit for untrusted documents. *)
  val auditSecurity : Opc.package -> security_audit
end
```

#### 2.14 `OOXML` (`lib/ooxml/ooxml_sig.sml`)

```sml
(* Unified high-level facade over `lib/opc` and `lib/ooxml` for auto-detecting,
   inspecting, extracting text from, converting, encrypting, signing, and
   validating `.docx`, `.xlsx`, `.pptx`, macro-enabled, template, encrypted,
   and Flat OPC files.

   Area: Data formats *)
signature OOXML =
sig
  datatype doc_kind =
      WordDocument
    | WordMacroDocument
    | WordTemplate
    | WordMacroTemplate
    | ExcelWorkbook
    | ExcelMacroWorkbook
    | ExcelTemplate
    | ExcelMacroTemplate
    | PowerPointPresentation
    | PowerPointMacroPresentation
    | PowerPointTemplate
    | PowerPointSlideshow
    | OtherOpc of string

  type summary = {
    kind : doc_kind,
    conformance : OoxmlNs.conformance,
    encrypted : bool,
    hasMacros : bool,
    signed : bool,
    partCount : int,
    coreProperties : OpcProps.core_properties option,
    appProperties : OpcProps.app_properties option
  }

  val detectKind : Opc.package -> doc_kind
  val summarize : Opc.package -> summary
  val extractText : Opc.package -> string
  val convertConformance : OoxmlNs.conformance -> Opc.package -> Word8Vector.vector
  val toPretty : Opc.package -> unit Pretty.doc
end
```

---

## Verification, Conformance & Multi-Engine Differential Testing Plan (`M11`-`M12`)

### 1. Six-Tier Conformance Runner: `bin/rune-external ooxmlconf`

Matching Rune's `xmlconf`, `pdfconf`, `zipconf`, and `tarconf` architecture,
`tests/runner/ooxmlconf.sml` provides deterministic dual-mode execution:

| Tier | Mode / Flag | Tools & Corpora | What It Verifies |
|---|---|---|---|
| **1. Offline Golden** | `--no-oracle` (runs in `make check`!) | 35+ embedded golden + negative fixtures in `tests/runner/ooxmlconf.sml` | OPC (Content Types, `.rels`, Annex C `.piece`, Flat OPC, Core/App/Custom props), MCE (`Ignorable`/`ProcessContent`/`MustUnderstand`/`AlternateContent`), CFB v3/v4, Agile & Standard encryption, XMLDSig (Relationship Transform + `xml-exc-c14n#` + RSA/ECDSA), Strict & Transitional `.docx`/`.xlsx`/`.pptx`, OMML <-> `FontMath`, formulas, custom number formats, surgical lossless edits |
| **2. Official ISO/IEC 29500 XSD** | `--xsd-dir DIR` | Official ECMA-376 5th Ed Part 1/2/4 `.xsd` schemas validated inside Rune's own **`lib/xsd`** | Every `.docx`/`.xlsx`/`.pptx` created or surgically edited by Rune passes full ISO/IEC 29500 XSD validation after `OpcMce.preprocessDocument` |
| **3. Public OOXML Test Corpora** | `--sdk-dir`, `--poi-dir`, `--lo-dir`, `--openpyxl-dir` | Microsoft `dotnet/Open-XML-SDK` `Tests.Assets`, Apache POI `test-data/{document,spreadsheet,slideshow,poifs,xmldsign}`, LibreOffice `sw`/`sc`/`sd` OOXML QA corpora, `openpyxl` fixtures | Parse every valid fixture without error; lossless surgical no-op round-trip preserves all parts/relationships/text; reject malformed/corrupt fixtures with structured errors and zero crashes |
| **4. Live .NET `OpenXmlValidator`** | `--dotnet-validator` (live via `C:\Program Files\dotnet\dotnet.exe` 8.0.303!) | Small C# harness under `tests/external/ooxml/OpenXmlValidatorHarness/` using NuGet `DocumentFormat.OpenXml` | Validates every Rune-created and Rune-edited `.docx`/`.xlsx`/`.pptx` across `Office2007` through `Microsoft365` (XSD + 1,000+ Microsoft semantic rules), plus bidirectional SDK-creates -> Rune-edits -> SDK-revalidates (**0 errors**) |
| **5. Live Open-Source Engines** | `--poi-jar`, `--python-oracles`, `--libreoffice` | Apache POI on OpenJDK 21 (WSL), Python 3.12 (`openpyxl`, `python-docx`, `python-pptx`, `msoffcrypto-tool`, `olefile`), optional LibreOffice `soffice --headless` | Bidirectional read/create/edit parity; `XSSFFormulaEvaluator` vs `OoxmlFormula` parity; POI `Decryptor`/`Encryptor` vs `OpcCrypto` parity; POI `SignatureInfo.confirmSignature()` vs `OpcSig` XMLDSig parity; LibreOffice clean headless conversion |
| **6. Live Microsoft Office 365 & Windows Sandbox** | `--office365` (opt-in!) / `--sandbox` | Host Microsoft 365 (`WINWORD.EXE`, `EXCEL.EXE`, `POWERPNT.EXE` `16.0.20625.20206`) via PowerShell COM + Windows Sandbox (`WindowsSandbox.exe` `.wsb`) | Zero repair/corruption dialogs on open; live `EXCEL.EXE` formula recalculation diff against `OoxmlFormula`; Office 365 SaveAs round-trip back into Rune; password-protected Agile/Standard open in Office 365; XMLDSig signature status check; Windows Sandbox `.wsb` isolated untrusted-corpus harness |

#### Safety & Hygiene Rules for Host Office 365 & Windows Sandbox Harnesses

1. **Opt-in only:** `--office365` and `--sandbox` NEVER run during `make check`
   or `--no-oracle`; they run only when explicitly requested by the developer.
2. **Host Office 365 COM Hygiene (`tests/external/ooxml/office365_oracle.ps1`):**
   - Spawns dedicated hidden COM automation instances and records their exact
     Windows PIDs before opening any file; `finally` closes documents without
     saving changes and quits ONLY those spawned PIDs (never touches any
     user-open Word/Excel/PowerPoint window).
   - Forces `AutomationSecurity = 3` (`msoAutomationSecurityForceDisable`) so
     macros can NEVER execute, `DisplayAlerts = $false`, `Visible = $false`,
     `AddToRecentFiles = $false`, and `ReadOnly = $true`.
   - Opens ONLY clean Rune-generated or trusted staging files copied into a
     Windows temp folder (NEVER feeds untrusted/malformed fuzz inputs to host
     Office!).
   - Detects silent corruption repairs by inspecting Office's `Open` return
     status, `Repair` flags, XML part diff after SaveAs2, and live calculated
     cell values (`Range.Value2` / `Range.Text`) compared against `OoxmlFormula`
     and `OoxmlNumFmt`!
3. **Windows Sandbox Isolation (`tests/external/ooxml/sandbox.wsb` generator):**
   - Generates a `.wsb` manifest with `<Networking>Disable</Networking>`,
     `<MappedFolder><ReadOnly>true</ReadOnly></MappedFolder>` for input corpus +
     standalone validator binaries, and a writable output folder for JSON
     verdict logs, executing untrusted/fuzzed corpora in a completely disposable
     Windows VM.

### 2. Property Testing, 16 MiB Bomb Proof & Benchmarks

- **Property suites (`lib/test/property`):**
  - `OpcUri` normalization idempotence, `resolveTarget`/`relativeTarget`
    round-trip, Annex C piece split/reassemble identity.
  - `OpcMce` tree-vs-stream equivalence (`preprocessDocument` === `filterStream`
    at 1-byte chunking!).
  - `OpcCfb` & `OpcCrypto` round-trip across v3/v4, MiniStream (<4096 bytes) vs
    regular stream (>4096 bytes), all Agile & Standard schemes.
  - `OoxmlNs` `decodeXstring (encodeXstring s) = s` for arbitrary Unicode/control
    strings; `Strict <-> Transitional` round-trip idempotence.
  - `OoxmlFormula` `parse (toString e) = e`, `A1 <-> R1C1` inverse law,
    `shift (dR, dC)` inverse law.
  - `OoxmlNumFmt` `dateTimeToSerial` / `serialToDateTime` round-trip for both
    `Date1900` (around 1900-02-28 / 1900-02-29 / 1900-03-01) and `Date1904`.
  - Lossless surgical no-op round-trip across `.docx`, `.xlsx`, `.pptx`
    verifying untouched ZIP entries match byte-for-byte!
- **16 MiB Fixed-Heap Bomb & Streaming Proof (`tests/runner/ooxml-bomb-bound.sml`, `ooxml/@bomb-bound`):**
  Runs under `bin/runevm --heap 16M` and proves all adversarial vectors reject
  cleanly AND large streaming operations succeed inside 16 MiB:
  1. ZIP decompression bomb inside `.docx`/`.xlsx`/`.pptx`
  2. Overlapping ZIP entries & prefix-shadowed OPC part names
  3. XML `<!DOCTYPE>` / Billion Laughs XXE inside `[Content_Types].xml`, `.rels`, `document.xml`
  4. Deeply nested XML elements (> max depth) & giant attribute bombs
  5. MCE `mc:MustUnderstand` unknown namespace rejection
  6. `[MS-CFB]` cyclic FAT / DIFAT / MiniFAT sector chains & forged 4 GiB stream length
  7. `[MS-OFFCRYPTO]` `spinCount = 1000000000` KDF CPU DoS
  8. Forged/tampered XMLDSig digest & corrupted X.509 DER certificate
  9. **Streaming proof**: writing AND reading a **100,000-row x 10-column**
     `.xlsx` workbook via `OoxmlXlsxStream` inside the strict 16 MiB VM heap!
- **Deterministic `-O2 --count` Benchmarks (`tests/lib/ooxml/bench.sml`):**
  Records instruction/allocation/object baselines for OPC open/surgical edit,
  `.docx` build/parse/edit, `.xlsx` 10k-row streaming write/read & formula eval,
  `.pptx` deck build/inherit/edit, and Agile AES-256-CBC decrypt/encrypt.
- **Four Standalone `RuneOnly` Examples (`examples/ooxml/`):**
  1. `inspect_validate_and_sign` -- OPC inspection, Flat OPC, Agile encryption,
     XMLDSig signing/verification, and security audit.
  2. `docx_report_and_surgical_edit` -- Create a styled report with tables,
     headers/footers, OMML equation (`FontMath` bridge), embedded PNG & chart,
     then surgically fill merge fields, add threaded comments, and accept tracked
     changes without recompressing media.
  3. `xlsx_stream_and_formula_eval` -- Stream-generate a multi-sheet workbook,
     surgically add summary formulas, evaluate formulas via `OoxmlFormula`, and
     format display strings via `OoxmlNumFmt`.
  4. `pptx_deck_and_template_merge` -- Build and surgically update a slide deck,
     resolving Master -> Layout -> Slide placeholder inheritance and cloning/reordering slides.

---

## Risk Register & Mitigations

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| `lib/digest` `Sha384`/`Sha512` 64-bit constants mishandled by 32-bit SML/NJ 110.99.9 | Medium | High | Decode all `Word64.word` constants via runtime `fromHex64` (proven in `lib/digest/fnv1a.sml`) and gate `M1` on 6-host `make test-lib-hosts` before starting `M2`. |
| Excel 365 showing corruption repair prompt after surgical edit due to stale `calcChain.xml`, `sharedStrings` index drift, or missing `<dimension>` | High | High | Enforce automatic `calcChain.xml` invalidation/pruning, append-only SST index stability, and `<dimension>`/shared-formula repair in `XlsxEditor`, verified directly against live `OpenXmlValidator` and `EXCEL.EXE`. |
| Subtle differences between Strict (`ISO/IEC 29500-1`) and Transitional (`Part 4`) schemas (e.g. `ST_OnOff`, `ST_RelationshipId`, `r:` attributes, VML prohibition) | Medium | Medium | Centralize all URIs and conformance rules in `OoxmlNs`; test both Strict and Transitional fixtures in `lib/xsd` + `OpenXmlValidator` + Office 365. |
| ECMA-376 XSD schemas hitting edge cases in `lib/xsd` (circular imports, large `xs:choice`/`xs:all` groups, chameleon includes) | Medium | Medium | Run `lib/xsd` against the official ECMA-376 XSD set early in `M10`/`M12`; fix any genuine `lib/xsd` bug in place rather than working around it. |
| Pure-SML RSA/ECDSA or `[MS-OFFCRYPTO]` `100,000`-spin SHA-512 KDF slowness under interpreted bytecode | Medium | Medium | Benchmark under `-O2 --count` in `M3`/`M11`; optimize SHA-512 block loop (mutable 80-word schedule array, zero per-iteration heap allocation) and modular exponentiation (binary square-and-multiply in `IntInf`). |
| DrawingML 187 preset geometries (`prstGeom`) guide-formula complexity | Medium | Low | Implement the exact ECMA-376 Annex D preset geometry guide evaluator (`avLst`/`gdLst` 17-formula VM) from the canonical preset definitions so both `prstGeom` and `custGeom` share one clean geometry engine. |
| Office 365 COM automation interfering with user's active Windows desktop session | Low | High | Keep `--office365` strictly opt-in, force `Visible = false`, `DisplayAlerts = false`, `AutomationSecurity = ForceDisable`, `AddToRecentFiles = false`, track and close ONLY spawned COM PIDs, and route untrusted corpora strictly to Windows Sandbox (`.wsb`). |
| `lib/ooxml` `requires` list pulling heavy libraries into simple callers | Low | Low | Rely on Rune's per-file `annotate "demand"` loading and keep `OoxmlMathFont` (`lib/font`), `OoxmlFormulaEval` (`lib/math`/`lib/finance`), and `OoxmlValidateXsd` (`lib/xsd`) in cleanly separated demand-loaded units. |

---

## At the close

All milestones `M0`-`M13` landed cleanly in pure 7-bit ASCII Standard ML '97 with zero `_prim` and zero `RUNE_LINT=2` warnings:

- **Foundational Refactors (`M1`):**
  - **`lib/digest` (Tier A, 6-host portable, `make plans` regenerated):** Added FIPS 180-4 `Sha1`, `Sha384`, `Sha512`, `HmacSha1`, `HmacSha384`, `HmacSha512`, verified with NIST CAVP and RFC 2202/4231 vectors across all 6 native SML hosts (with documented `native:smlnj32` `HOST-BUG` in `tests/lib/deviations.txt` for `docs/bugreport/smlnj/Word64/shifts-and-negation`).
  - **`lib/xml` (Tier B `Ordinary`, 6-host portable):** Added W3C Exclusive XML Canonicalization 1.0 (`W3cExcC14n1_0`), subtree `canonicalElement`, full pure Huet-zipper editing on `XmlCursor` (`insertBefore`, `insertAfter`, `prependChild`, `appendChild`, `delete`, `modifyElement`, `setAttr`, `removeAttr`, `setNamespaces`, `toDocument`), `writeBytes`, `parseChunks`, `XmlStream.writerToByteSink`, and expanded-name element helpers (`attrVal`, `attrValQ`, `childElements`, `findChild`, `findChildren`, `textContent`), retiring duplicate local helpers in `lib/pdf/pdf_xmp.sml` and `lib/xquery/xquery_xqueryx.sml`.
  - **`lib/archive` (`RuneOnly`):** Added `ArchiveAes.ecbEncryptZeroPad`, `ecbDecrypt`, and exact 16-byte-aligned `cbcEncrypt` with NIST SP 800-38A KATs.
- **`lib/opc` (`M2`-`M3`, 7 sealed `RuneOnly` modules, `Area: Data formats`):**
  - `OpcUri`, `OpcMce` (tree & bounded-memory streaming ISO/IEC 29500-3 MCE), `OpcCfb` (`[MS-CFB]` OLE2 v3/v4 with FAT/DIFAT cycle detection), `OpcCrypto` (`[MS-OFFCRYPTO]` Agile v4.4 AES-CBC/SHA-1..512/HMAC & Standard v2.2-4.2 AES-ECB/SHA-1), `OpcProps` (Core/App/Custom `vt:` properties bridged to `lib/calendar`), `OpcSig` (ISO/IEC 29500-2 section 13 XMLDSig, OPC Relationship Transform, `xml-exc-c14n#`, X.509 via `lib/asn1`, pure-SML RSA PKCS#1 v1.5 & ECDSA P-256/P-384), and `Opc` (Annex C `.piece` reassembly/emit, Flat OPC, `<!DOCTYPE>`/XXE ban, lossless surgical `Opc.editor` over `ZipEditor`).
- **`lib/ooxml` (`M4`-`M10`, 14 sealed `RuneOnly` modules, `Area: Data formats`):**
  - `OoxmlNs` (Strict + Transitional + Office 2010-365 + `ST_Xstring`), `OoxmlUnit`, `OoxmlColor` (Themes + 28 transforms -> `Color.t`), `OoxmlDrawing` (DrawingML + `Geom2d` + PNG/JPEG/TIFF EMU probing + VML), `OoxmlMath` (OMML <-> `FontMath` & LaTeX), `OoxmlChart` (16 chart types + ChartEx), `OoxmlNumFmt` (1900 incl. Lotus 1900-02-29 bug, 1904, 4-section custom formatter), `OoxmlFormula` (ECMA-376 section 18.17 lexer/parser/A1<->R1C1/shift/evaluator over `calendar` & `math`), `OoxmlDocx` (Word 2013-365 `compatibilityMode="15"`, styles/numbering/tables/headers/footers/comments/footnotes/SDTs/merge fields/revisions/surgical editor), `OoxmlXlsx` (SST stability, prefix-preserving surgical edits, `calcChain` invalidation, `recalculate`), `OoxmlXlsxStream` (4 KiB chunk-bounded O(1)-memory streaming reader & writer), `OoxmlPptx` (3-tier Master -> Layout -> Slide inheritance & surgical editor), `OoxmlValidate` (OPC + semantic + `lib/xsd` + VBA/external-link security audit), and `Ooxml` facade.
- **Verification & Live Multi-Engine Conformance (`M11`-`M13`):**
  - `bin/rune-test run 'lib/digest/*' 'lib/xml/*' 'lib/archive/*' 'lib/opc/*' 'lib/ooxml/*' 'lib/examples/ooxml/*' 'examples/inventory'`: **44/44 PASS** (incl. 16 MiB fixed-heap `ooxml/@bomb-bound` rejecting all 9 bomb vectors and streaming 10,000 rows x 6 cols inside 16 MiB, plus 4 `RuneOnly` examples under `examples/ooxml/`).
  - `bin/rune-test run 'lib/zip/*' 'lib/xquery/xqueryx' 'lib/pdf/pdf_doc' 'lib/svg/svg_dom' 'lib-hosts/*/digest.digest'`: **22/22 PASS** across all 6 native SML hosts.
  - `bin/rune-external ooxmlconf` (all 6 tiers verified **6/6 PASS, 0 FAIL, 0 SKIP**):
    - `offline-golden` (`--no-oracle`): **10/10 PASS**.
    - `xsd-self-validate` (`lib/xsd` against OPC XSDs): **3/3 PASS**.
    - `external-corpora` (Microsoft `dotnet/Open-XML-SDK` + Apache POI `test-data/`): **663 files** inspected (607 opened+extracted, 6 encrypted CFB detected, 50 malformed rejected safely).
    - `oracle-dotnet-validator` (live `.NET 8 DocumentFormat.OpenXml 3.1.1` `OpenXmlValidator` `Microsoft365`): **6/6 PASS (0 errors)** across 3 Rune-created + 3 SDK-created -> Rune-edited -> SDK-revalidated packages.
    - `oracle-python` (live `olefile` + `zipfile` + `lxml`): **PASS**.
    - `oracle-office365` (live host Microsoft Office 365 `16.0.20625.20206` `WINWORD.EXE`/`EXCEL.EXE`/`POWERPNT.EXE`): **PASS** (zero repair prompts, exact Excel formula recalculation parity `B4=350.5 ($350.50)`, `B5=250.5`, `B6=385.55`, and Office 365 resaved round-trip back into Rune), plus verified Windows Sandbox `.wsb` generator (`tests/external/ooxml/make_sandbox_wsb.py`).
  - `tests/lib/ooxml/bench.sml` (`-O2 --count`): `101,962,888 instructions, 87,261,200 bytes, 1,789,010 objects`.
  - `make docs && make check-docs`: **12/12 PASS** (`docs/lib/opc` 42 files, `docs/lib/ooxml` 58 files, `docs/lib/digest` 38 files, `docs/lib/xml` 45 files, `docs/lib/archive` 36 files, `docs/lib/README.md` updated).
