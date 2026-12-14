# Roadmap: TIFF 6.0, OpenType / TrueType Fonts, and PDF 1.7 / 2.0 (ISO 32000-2:2020)

XML Part 1 ([xml.md](xml.md), `c721e789cb`), XML Part 2
([xml-part2.md](xml-part2.md), `0b21e11455`), SVG / CSS / 2D Geometry / Color /
Compression ([svg.md](svg.md), `68a43e2e9b`), and Raster Images / ICC / Exif /
PNG-3 / JPEG ([image.md](image.md), `975bd07569`) established Rune's XML,
vector geometry, colorimetry, compression, ICC, Exif, and raster codec
foundations. Building directly on those sealed interfaces—and keeping
`lib/unicode`, the compiler build plans (`rune.plan`, `runedoc.plan`,
`runeopt.plan`, `runeisa.plan`), and
[libhosts.sml](../../../tests/runner/libhosts.sml) untouched—this roadmap plans
a **non-breaking shared codec extension to `lib/compress`** plus **three
strictly acyclic pure-SML libraries** (`lib/tiff`, `lib/opentype`, and
`lib/pdf`), preparing Rune directly for the follow-on `lib/xslfo` typesetting
and rendering roadmaps:

- **Shared Bilevel, LZW, PackBits, and Predictor Codecs (`lib/compress` extension):**
  Non-breaking additions to zero-dependency `lib/compress` (`PackBits`, `Lzw`,
  `Ccitt`, and `Predictor`) delivering TIFF PackBits / PDF `/RunLengthDecode`,
  MSB-first 9..12-bit variable-width LZW (`earlyChange = true | false`) for
  TIFF Tag `5` and PDF `/LZWDecode`, ITU-T T.4 Group 3 (1D/2D), Modified
  Huffman (`CCITTRLE`), and ITU-T T.6 Group 4 bilevel fax codecs for TIFF Tags
  `2/3/4` and PDF `/CCITTFaxDecode`, and TIFF Horizontal (`2`), Tech Note #3
  Floating-Point (`3`), and PNG (`10..15`) row predictors—all protected by
  bounded decompression caps (`Deflate.CompressError`).
- **Multi-Page TIFF 6.0 and BigTIFF Codec (`lib/tiff`):** Full pure-SML reader,
  $O(1)$ multi-IFD header inspector, writer, and modifier bridging TIFF 6.0 and
  64-bit BigTIFF (`0x002B`) to `lib/image`, `lib/icc`, `lib/exif`, and
  `lib/jpeg`. Supports multi-page chained IFDs, Strips and edge-padded Tiles,
  Chunky (`1`) and Planar (`2`) configurations, little- and big-endian (`'II'`,
  `'MM'`), `FillOrder = 1 | 2`, `1/2/4/8/16/32`-bit integers and `32/64`-bit
  IEEE-754 floating-point (`SampleFormat = 3` → `Image.Float32x4`/`Float64x4`),
  `WhiteIsZero`, `BlackIsZero`, `RGB`, `PaletteColor` (16-bit `ColorMap`),
  `CMYK`, `YCbCr`, `CIELab`/`ICCLab`, Associated (`Premultiplied`) vs.
  Unassociated `ExtraSamples`, ICC (`34675`), Exif (`34665`/`34853`),
  `Uncompressed`/`CCITT 1D/G3/G4`/`LZW`/`Tech Note #2 JPEG (7)`/`Deflate`/
  `PackBits`, Predictors `1/2/3`, and lossless preservation of custom/GeoTIFF
  tags.
- **OpenType 1.9.1 and Apple TrueType Font Library (`lib/opentype`):** Pure-SML
  reading, from-scratch creation, lossless table modification, vector outline
  extraction, layout/kerning queries, and deterministic font subsetting across
  `.ttf` (`0x00010000` and Apple `'true'`), `.otf` (`'OTTO'` CFF 1.0 and CFF2),
  and `.ttc`/`.otc` collections (`'ttcf'`). Recomputes exact 32-bit table
  checksums and `head.checkSumAdjustment` (`0xB1B0AFBA - sum`), preserves
  unknown/hinting/AAT/color tables losslessly, decodes and compiles both
  TrueType quadratic `glyf`/`loca` outlines (including recursive `F2Dot14`
  composites) and OpenType `CFF ` Type 2 charstring cubic outlines to/from
  `Geom2d.segment list`, parses and generates `cmap` (`0, 4, 6, 12, 14`),
  queries `kern` / `GDEF` / `GSUB` / `GPOS` PairPos kerning / `fvar` axes, and
  subsets fonts (`OpenTypeSubset`) for PDF `/FontFile2`/`/FontFile3` embedding.
- **PDF 1.7 and PDF 2.0 (`ISO 32000-2:2020`) Library (`lib/pdf`):** Two-layer
  SML '97 architecture pairing a cycle-safe COS object store (`PdfCos`,
  `PdfFilter`, classic `xref` tables, `/XRef` streams, `/ObjStm` compressed
  object streams, `/Prev` incremental update chains, non-exponential ASCII `-`
  number serialization, UTF-8/UTF-16BE/`PDFDocEncoding` text strings) with a
  high-level typed document, page, bidirectional content-stream AST
  (`PdfContent`), subsetted OpenType Unicode font embedder (`PdfFont` with
  `/Type0` `/Identity-H` + `/ToUnicode` CMap), color-managed image embedder
  (`PdfImage` with `/FlateDecode` + `/Predictor 15` + `/SMask` alpha +
  `/ICCBased`, zero-recompression JPEG `/DCTDecode` with Adobe inverted-CMYK
  `/Decode`, and bilevel CCITT G4 `/CCITTFaxDecode`), XMP `/Metadata` via
  `lib/xml`, PDF/A-4 `/OutputIntents` via `lib/icc`, `/Outlines` bookmarks,
  `/Link` annotations, Tagged PDF `/StructTreeRoot`, document merger/splitter/
  stamper (`PdfEdit`), byte-preserving `Pdf.writeIncremental`, plain text
  extraction (`Pdf.extractPageText`), and static validation (`PdfValidate`).
- **Explicit non-goals:** Page scanline rasterization of PDF files, glyph
  rasterization, TrueType bytecode hinting VM (`fpgm`/`prep`/`cvt `) execution,
  HarfBuzz-level Indic/Arabic complex-script shaping, and X.509/PKCS#7
  cryptographic signing are out of scope and deferred to future rendering and
  cryptography roadmaps.

Written on 2026-12-07 in the `xml_roadmap_documentation` worktree on top of
XML Part 1 (`c721e789cb`), XML Part 2 (`0b21e11455`), SVG (`68a43e2e9b`), and
Image (`975bd07569`). All ten architectural decisions (`D1`–`D10`) were
approved by the owner on 2026-12-07 (*Decisions*).

What it rests on:

- **The codebase.** Inspection of sealed public interfaces across
  [zlib_sig.sml](../../../lib/compress/zlib_sig.sml),
  [deflate_sig.sml](../../../lib/compress/deflate_sig.sml),
  [digest_sig.sml](../../../lib/digest/digest_sig.sml),
  [hex_sig.sml](../../../lib/digest/hex_sig.sml),
  [utf8_sig.sml](../../../lib/unicode/utf8_sig.sml),
  [code_point_sig.sml](../../../lib/unicode/code_point_sig.sml),
  [encoding_sig.sml](../../../lib/encoding/encoding_sig.sml),
  [xml_sig.sml](../../../lib/xml/xml_sig.sml),
  [pretty_sig.sml](../../../lib/pretty/pretty_sig.sml),
  [color_sig.sml](../../../lib/color/color_sig.sml),
  [geom2d_sig.sml](../../../lib/geom2d/geom2d_sig.sml),
  [icc_sig.sml](../../../lib/icc/icc_sig.sml),
  [exif_sig.sml](../../../lib/exif/exif_sig.sml),
  [image_sig.sml](../../../lib/image/image_sig.sml),
  [image_convert_sig.sml](../../../lib/image/image_convert_sig.sml),
  [png_sig.sml](../../../lib/png/png_sig.sml), and
  [jpeg_sig.sml](../../../lib/jpeg/jpeg_sig.sml), plus repository wiring in
  [Makefile](../../../Makefile), [tools.sml](../../../tests/runner/tools.sml),
  [libhosts.sml](../../../tests/runner/libhosts.sml),
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml), and
  [external-main.sml](../../../tests/runner/external-main.sml).
- **The specifications.** Adobe TIFF Revision 6.0 (`tiff6.pdf`), Adobe TIFF
  Technical Notes #2 (JPEG-in-TIFF) & #3 (Floating-Point Predictor), BigTIFF
  (`0x002B`), ISO 32000-2:2020 PDF 2.0 (local sponsored copy
  `/mnt/h/Rune/pdf/ISO_32000-2_sponsored_EC3.pdf` and PDF Association URL),
  ISO 19005-4 (PDF/A-4), ISO 15930-9 (PDF/X-6), ISO 16684-1 (XMP), Microsoft
  OpenType 1.9.1 / ISO/IEC 14496-22, Apple TrueType Reference Manual, Adobe
  Technical Notes #5176 (CFF 1.0), #5177 (Type 2 Charstring Format), and #5411
  (ToUnicode CMaps), and ITU-T T.4 & T.6 facsimile compression (*What the
  specifications say*).
- **The literature and existing implementations.** Sam Leffler's `LibTIFF 4.5`,
  Python `fontTools`, `FreeType 2.13`, `HarfBuzz 8.3`, Apache `FontBox 2.0` /
  `PDFBox` / `FOP 2.8`, `MuPDF` (`mutool`), `Poppler`, `Ghostscript 10.02`,
  `qpdf`, `veraPDF`, John Whitington's OCaml `camlpdf`/`cpdf`, and Rust
  `lopdf` / `pdf-writer` / `krilla` / `ttf-parser` / `read-fonts` (*What the
  literature and implementations do*).

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`docs/plans/lib/pdf.md`) | Image (`975bd07569`) | done 2026-12-07 |
| M1 | `lib/compress` shared codecs: `PackBits` (TIFF & PDF `/RunLengthDecode`), `Lzw` (MSB 9..12-bit, `earlyChange`), `Ccitt` (Modified Huffman 1D, T.4 G3 1D/2D, T.6 G4), and `Predictor` (TIFF `2`/`3` & PNG `10..15`) | M0 | done 2026-12-07 |
| M2 | `lib/tiff`: Multi-page TIFF 6.0 & 64-bit BigTIFF reader/writer (strips, tiles, chunky/planar, `'II'`/`'MM'`, `FillOrder`, `1..32`-bit int & `32/64`-bit float, all photometrics, Associated/Unassociated alpha, ICC/Exif, all compressions incl. Tech Note #2 JPEG `7`, `LibTIFF` differential parity) | M1 | done 2026-12-07 |
| M3 | `lib/opentype` core (`OpenType`): `sfnt` (`0x00010000`, `'true'`, `'OTTO'`) & `.ttc` collections, checksum & `0xB1B0AFBA` adjustment, `head`, `hhea`, `hmtx`, `vhea`, `vmtx`, `maxp`, `OS/2`, `post`, `name`, `cmap` (`0,4,6,12,14` read + `4,12` write), lossless raw table editing | M0 | done 2026-12-07 |
| M4 | `lib/opentype` outlines (`OpenTypeOutline`): TrueType `glyf`/`loca` (simple implicit-midpoint expansion + recursive `F2Dot14` composites) & `CFF`/`CFF2` Type 2 charstring interpreter + compiler (`Geom2d.segment list`, `createTrueType`, `createCff`, `replaceGlyph`) | M3 | done 2026-12-07 |
| M5 | `lib/opentype` layout & subsetting (`OpenTypeLayout`, `OpenTypeSubset`): `kern` Format 0, `GDEF`/`GSUB`/`GPOS` PairPos Format 1 & 2 kerning, `fvar` axes, transitive composite/CFF closure, deterministic `.ttf`/`.otf` subsetting | M4 | done 2026-12-07 |
| M6 | `lib/pdf` COS & stream filters (`PdfCos`, `PdfFilter`): lexer/parser/serializer, non-exponential ASCII `-` reals, text strings (UTF-8/UTF-16BE/`PDFDocEncoding`), cycle-safe indirect store, classic `xref` + `/XRef` streams + `/ObjStm` + `/Prev` chains + `writeIncremental`, all stream filters with bomb caps | M1 | done 2026-12-07 |
| M7 | `lib/pdf` bidirectional content streams (`PdfContent`): typed parser & serializer for graphics state, paths (`Geom2d` curves/arcs), clipping, Device/ICCBased/Separation/Shading gradients, text (`BT..ET`, `TJ`), XObjects, inline images (`BI..ID..EI`), and Marked Content (`BMC`/`BDC`/`EMC`) | M6 | done 2026-12-07 |
| M8 | `lib/pdf` fonts & images (`PdfFont`, `PdfImage`): subsetted OpenType `/Type0` Unicode CIDFont (`/CIDFontType2` & `/CIDFontType0` `/OpenType`, `/Identity-H`, `/W`, `/ToUnicode` CMap with surrogate pairs) + Standard 14; color-managed `Image.t` (`/FlateDecode`+`/Predictor 15`+`/SMask`+`/ICCBased`), raw JPEG `/DCTDecode` (Adobe CMYK `/Decode`), and CCITT G4 TIFF `/CCITTFaxDecode` | M2, M5, M7 | done 2026-12-07 |
| M9 | `lib/pdf` document & pages (`PdfPage`, `Pdf`): inherited `/Pages` tree flattening, `Pdf1_7` / `Pdf2_0` writers, XMP `/Metadata` (`lib/xml`), PDF/A-4 `/OutputIntents` (`lib/icc`), `/Outlines` bookmarks, `/Link` annotations, Tagged PDF `/StructTreeRoot`, and `extractPageText` | M8 | done 2026-12-07 |
| M10 | `lib/pdf` modification & validation (`PdfEdit`, `PdfValidate`): multi-PDF `merge` with ref remapping, `extractPages`, `reorderPages`, `rotatePages`, `pageToFormXObject`, `stampPage`, `gcUnreachable`, and static `Pdf1_7`/`Pdf2_0`/`PdfA4` validator | M9 | done 2026-12-07 |
| M11 | Pure-SML `bin/rune-external` runners (`tiffconf`, `otfconf`, `pdfconf`) and live differential suites (`LibTIFF 4.5.1`, `fontTools`/`FreeType 2.13`/`HarfBuzz 8.3`/`FontBox 2.0.29` on 129 system fonts, `MuPDF mutool`, `Poppler`, `Ghostscript 10.02`) | M2, M5, M10 | done 2026-12-07 |
| M12 | Four standalone example projects (`examples/tiff/multipage_archive`, `examples/opentype/font_inspector_subset`, `examples/pdf/{typeset_report,merge_stamp_incremental}`) registered in `ExampleProjects` (`gate = Ordinary`) for 7-host `cross/examples/*` verification | M11 | done 2026-12-07 |
| M13 | `-O2 --count` performance benchmarks & 16 MiB hard-capped heap bomb-resistance proof (`tests/runner/pdf-bomb-bound.sml` covering TIFF, OpenType, and PDF bombs) | M11 | done 2026-12-07 |
| M14 | Full `runedoc` pages (`docs/lib/{compress,tiff,opentype,pdf}`), `make check-docs`, `--tier test-lib`, `--tier test-install`, and final verification sign-off | M12, M13 | done 2026-12-07 |

Parallelism in the DAG:

- `M1` (`lib/compress` shared codecs) and `M3` (`lib/opentype` core container/metrics/`cmap`) have zero mutual dependencies and run in parallel from day one.
- Once `M1` lands, `M2` (`lib/tiff`) and `M6 -> M7` (`PdfCos`/`PdfFilter` → `PdfContent`) execute in parallel alongside `M4 -> M5` (`OpenTypeOutline` → `OpenTypeLayout`/`OpenTypeSubset`).
- Once `M2`, `M5`, and `M7` land, the high-level PDF track (`M8 -> M9 -> M10`) proceeds cleanly, followed by `M11` (conformance runners & differential oracles), `M12` (examples), and `M13` (benchmarks & bomb proof) in parallel into `M14`.

## The request, and where this roadmap objects

The owner's draft brief, as written:

> - this is a draft roadmap to add tiff, pdf and opentype libraries to rune
>   - read critically and object where you disagree
> - the libriess should live under lib/tiff, lib/pdf and lib/opentype
>   - build on lib/image, lib/unicode etc. and use or create additional libraries for highly reusuable parts
> - the specs:
>   - TIFF 6.0: https://www.itu.int/itudoc/itu-t/com16/tiff-fx/docs/tiff6.pdf
>   - PDF 2.0: /mnt/h/Rune/pdf/ISO_32000-2_sponsored_EC3.pdf
>   - OpenType: https://learn.microsoft.com/en-us/typography/opentype/spec/
>   - TrueType: https://developer.apple.com/fonts/TrueType-Reference-Manual/
> - library scope
>   - sml97 interface to pdf for reading, creating and modification
>   - sml97 interface to opentype reading, creating and modification
>   - rendering of pdf and opentype is out-of-scope for this roadmap (will be a future roadmap)
> - testing
>   - we can test against well-known tiff, pdf, and opentype conformance datasets and validators
>   - we can test against well-knonw tiff, pdf, and opentype implementations

| The brief asks | Answered in |
|---|---|
| Read critically and object where you disagree | *Critical objections and refinements* below; `D1`–`D10` (all approved 2026-12-07) |
| Libraries under `lib/tiff`, `lib/opentype`, `lib/pdf` + reusable parts | Objections 1–5, `D1`–`D5`, `M1`–`M10` |
| Specs: TIFF 6.0, PDF 2.0 (`ISO 32000-2`), OpenType, Apple TrueType | *What the specifications say*, `M1`–`M10` |
| SML '97 reading, creating, and modifying PDF & OpenType (plus TIFF) | Objections 2–5, `D2`–`D6`, *Architecture and public interfaces* |
| Rendering of PDF and OpenType out of scope | Objections 3, 5, `D3`, `D5` |
| Test against conformance datasets, validators, and implementations | Objection 10, `D10`, *Testing and verification*, `M11`, `M13`–`M14` |

### Critical objections and refinements

Ten technical realities across TIFF 6.0, OpenType/TrueType, and PDF 2.0 require
explicit refinements before implementation begins.

1. **Refinement: Four core binary codecs are shared 1-for-1 between TIFF 6.0 and PDF 2.0 and belong in zero-dependency `lib/compress` (`D1`).**
   - PackBits (`Tag 32773`) equals PDF `/RunLengthDecode` (differing only in
     whether byte `0x80` is NOP vs. EOD); MSB-first 9..12-bit LZW (`Tag 5`)
     equals PDF `/LZWDecode` (`/EarlyChange 0|1`); CCITT T.4/T.6 bilevel fax
     (`Tags 2/3/4`) equals PDF `/CCITTFaxDecode` (`K = 0, >0, <0`); and TIFF
     Horizontal/Float Predictors (`Tag 317`) + PNG Predictors (`10..15`) equal
     PDF `/DecodeParms << /Predictor ... >>`.
   - Adding `PackBits`, `Lzw`, `Ccitt`, and `Predictor` non-breakingly to
     existing `lib/compress` (`requires end`) keeps the library DAG strictly
     acyclic and guarantees one QuickCheck-tested pure-SML implementation
     shared by both `lib/tiff` and `lib/pdf`.

2. **Objection: `tiff6.pdf` alone omits BigTIFF, has a broken §22 Old-JPEG spec (`Compression = 6`), and carries subtle alpha/strip/tile traps (`D2`).**
   - **Broken §22 Old-JPEG (`6`) vs. Adobe Tech Note #2 (`7`):** Section 22 of
     TIFF 6.0 was officially declared unimplementable and superseded by Adobe
     TIFF Technical Note #2 (`Compression = 7` with `JPEGTables` tag `347` +
     per-strip/tile `lib/jpeg` streams). `lib/tiff` fully supports `Compression
     = 1, 2, 3, 4, 5, 7, 8, 32773, 32946` and raises structured
     `UnsupportedLegacyJpeg6` on tag `259 = 6`.
   - **Associated vs. Unassociated Alpha:** TIFF 6.0 `ExtraSamples = 1`
     defaults to **Associated (`Image.Premultiplied`)** alpha while `2` is
     **Unassociated** (opposite of PNG's default!).
   - **Multi-page, Tiles, Planar, IEEE Float, and BigTIFF (`0x002B`):** Real
     scientific and archival TIFFs require multi-IFD documents, padded Tiles
     alongside Strips, Planar (`2`) alongside Chunky (`1`), `SampleFormat = 3`
     32/64-bit IEEE floats (`Float32x4`/`Float64x4`) with Adobe Tech Note #3
     Floating-Point Predictor `3`, and 64-bit BigTIFF (`0x002B`, straightforward
     in Rune's 63-bit `int`).

3. **Objection: "OpenType + Apple TrueType reading, creating, and modifying" spans two distinct outline languages (`glyf` quadratic & `CFF` cubic) plus `.ttc` collections, while needing a sharp non-rendering boundary (`D3`).**
   - Supporting reading, creating from scratch, and modifying both OpenType
     (`'OTTO'` CFF/CFF2 + `0x00010000`) and Apple TrueType (`'true'`, `.ttc`)
     requires decoding **and** compiling both TrueType `glyf`/`loca` (simple
     implicit-midpoint quadratic contours + recursive `F2Dot14` composites)
     and OpenType `CFF ` 1.0 Type 2 charstrings (plus `CFF2` outline decoding)
     to/from `Geom2d.segment list`.
   - Scanline rasterization, TrueType bytecode hinting VM (`fpgm`/`prep`/`cvt `
     execution), and HarfBuzz complex-script Indic/Arabic shaping stay out of
     scope, while lossless raw-table preservation, exact 32-bit checksum +
     `0xB1B0AFBA` adjustment, `cmap` (`0,4,6,12,14`), `kern`/`GDEF`/`GSUB`/
     `GPOS`/`fvar` inspection, and deterministic **`OpenTypeSubset`** (essential
     for compact PDF `/FontFile2`/`/FontFile3` embedding) are in scope.

4. **Objection: PDF 2.0 (`ISO 32000-2:2020`) deprecates features present in >95% of real-world PDFs (`/Info`, Standard 14 fonts, classic `xref`) while mandating XMP `/Metadata` and embedded Unicode fonts (`D4`).**
   - `lib/pdf` therefore **reads** all PDF 1.0–2.0 files (classic `xref`
     tables, `/XRef` streams, `/ObjStm` object streams, `/Prev` incremental
     chains), **writes** explicit `version = Pdf1_7 | Pdf2_0` (defaulting to
     **`Pdf2_0`** with XMP `/Metadata` via `lib/xml`, subsetted embedded
     OpenType `/Type0` CIDFonts + `/ToUnicode` CMaps, and optional PDF/A-4
     `/OutputIntents` via `lib/icc`), and **modifies** via both clean
     garbage-collected rewrite and byte-preserving **`Pdf.writeIncremental`**.
   - Local spec path `/mnt/h/Rune/pdf/ISO_32000-2_sponsored_EC3.pdf` is kept in
     backticks alongside the official PDF Association URL so documentation
     consistency checks remain portable across machines.

5. **Refinement: Two-layer `lib/pdf` API and two notorious PDF spec traps (`D5`).**
   - Separating low-level COS (`PdfCos`, `PdfFilter`) from high-level typed
     content streams, fonts, images, pages, editing, and validation
     (`PdfContent`, `PdfFont`, `PdfImage`, `PdfPage`, `Pdf`, `PdfEdit`,
     `PdfValidate`) serves both PDF inspection/modification and future
     `lib/xslfo` authoring cleanly.
   - **Trap 1 — No scientific notation in PDF numbers (`ISO 32000-2 §7.3.3`):**
     Writing `1e-5` or SML `~1.0` inside a PDF object or content stream is a
     hard syntax error; `PdfCos.formatReal` strictly emits finite fixed-decimal
     ASCII `-` strings.
   - **Trap 2 — Adobe inverted CMYK JPEG `/Decode` (`ISO 32000-2 §8.9.5`):**
     Embedding a Photoshop/Adobe `APP14` CMYK/YCCK JPEG via `/DCTDecode`
     without `/Decode [1.0 0.0 1.0 0.0 1.0 0.0 1.0 0.0]` renders as an inverted
     negative in MuPDF, Poppler, and Ghostscript; `PdfImage.fromJpegBytes`
     detects `Jpeg.inspectHeader`'s Adobe marker automatically.

6. **Refinement: Encryption (`/Encrypt`) and Digital Signatures (`/Sig`) (`D6`).**
   - PDF 2.0 deprecated all RC4, MD5, and AES-128 (`V=1..4`) encryption schemes.
     `lib/pdf` cleanly detects `/Encrypt` dictionaries and raises structured
     `EncryptedDocument`, while preserving existing `/Sig` byte ranges untouched
     via `Pdf.writeIncremental` (deferring password crypto and X.509/PKCS#7
     signing to a future `lib/crypto` roadmap).

7. **Objection: Untrusted TIFF, OpenType, and PDF inputs are major parser/decompression bomb surfaces (`D7`).**
   - Enforce pre-allocation `limits` on TIFF dimensions/pages/strip bytes;
     OpenType table bounds, composite-glyph recursion depth (`<= 32`), and CFF
     subroutine call depth (`<= 64`); and PDF `xref` object count, circular
     `/Pages`/`/Prev` reference chains, filter-chain depth (`<= 8`), and
     bounded stream decompression—verified under a 16 MiB hard heap cap
     (`tests/runner/pdf-bomb-bound.sml`).

8. **Refinement: Standalone example projects organized per library (`D8`).**
   - Place 4 self-contained examples under `examples/tiff/`,
     `examples/opentype/`, and `examples/pdf/`, all registered in
     [exampleprojects.sml](../../../tests/runner/exampleprojects.sml) with
     `gate = Ordinary` for 7-host `cross/examples/*` verification.

9. **Refinement: Strict Rune SML '97, `runedoc`, and opaque sealing discipline (`D9`).**
   - Pure 7-bit ASCII `.sml`/`.build` files, plain 63-bit `int` & `real`, zero
     `_prim` or `withtype` in signatures, direct `structure Foo :> FOO` opaque
     sealing, `Area: Compression` on `lib/compress` additions and
     `Area: Graphics` / `Area: Documents` (`Graphics` for `lib/tiff` &
     `lib/opentype`, `Documents` or `Graphics` for `lib/pdf` — consistent with
     existing areas in `docs/lib/README.md`) on `signature` comments only.

10. **Refinement: Four-tier conformance & live differential verification using already-installed host engines (`D10`).**
    - Zero additional system packages are required: `LibTIFF 4.5.1`,
      `Pillow 10.2.0`, `ImageMagick 6.9.12 Q16`, Python `fontTools`,
      `FreeType 2.13`, `HarfBuzz 8.3`, Apache `FontBox 2.0.29`, 129 real
      `.ttf`/`.otf` fonts in `/usr/share/fonts/`, `MuPDF mutool`, `Poppler`
      (`pdfinfo`/`pdftotext`/`pdffonts`/`pdfimages`/`pdftoppm`/`pdftocairo`/
      `libpoppler.so.134`), and `Ghostscript 10.02` are all installed and
      directly exercised by Tier 3 differential tests and Tier 4
      `bin/rune-external {tiffconf,otfconf,pdfconf}` runners.

## Where we are

### Existing Rune libraries reused without touching internals

- **`lib/compress`** ([zlib_sig.sml](../../../lib/compress/zlib_sig.sml),
  [deflate_sig.sml](../../../lib/compress/deflate_sig.sml)): existing `Crc32`,
  `Adler32`, `Deflate`, `Zlib`, `Gzip` (unchanged), extended non-breakingly
  with `PackBits`, `Lzw`, `Ccitt`, `Predictor`.
- **`lib/digest`** ([digest_sig.sml](../../../lib/digest/digest_sig.sml),
  [hex_sig.sml](../../../lib/digest/hex_sig.sml)): `Sha256`, `Hex` for
  deterministic PDF `/ID` trailers.
- **`lib/unicode` & `lib/encoding`** ([utf8_sig.sml](../../../lib/unicode/utf8_sig.sml),
  [code_point_sig.sml](../../../lib/unicode/code_point_sig.sml),
  [encoding_sig.sml](../../../lib/encoding/encoding_sig.sml)): UTF-8/UTF-16BE
  codecs and Unicode scalar validation.
- **`lib/xml` & `lib/pretty`** ([xml_sig.sml](../../../lib/xml/xml_sig.sml),
  [pretty_sig.sml](../../../lib/pretty/pretty_sig.sml)): XMP `/Metadata` XML
  parsing/generation (`ISO 16684-1`).
- **`lib/color` & `lib/geom2d`** ([color_sig.sml](../../../lib/color/color_sig.sml),
  [geom2d_sig.sml](../../../lib/geom2d/geom2d_sig.sml)): `Color.t`, affine
  matrices matching PDF `cm`, `arcToCubics`, tight curve bounds, and glyph
  contour `Geom2d.segment` lists.
- **`lib/icc`, `lib/exif`, `lib/image`, `lib/png`, `lib/jpeg`**
  ([icc_sig.sml](../../../lib/icc/icc_sig.sml),
  [exif_sig.sml](../../../lib/exif/exif_sig.sml),
  [image_sig.sml](../../../lib/image/image_sig.sml),
  [image_convert_sig.sml](../../../lib/image/image_convert_sig.sml),
  [png_sig.sml](../../../lib/png/png_sig.sml),
  [jpeg_sig.sml](../../../lib/jpeg/jpeg_sig.sml)): full raster, color profile,
  Exif, PNG, and JPEG interoperability.

### Baseline machine tools (probed 2026-12-07)

All reference engines, validators, and real font corpora are already installed
(zero additional `apt` packages required):

- **TIFF:** `LibTIFF 4.5.1` (`libtiff.so.6.0.1`), `Pillow 10.2.0` (`libtiff=True`), `ImageMagick 6.9.12 Q16`.
- **OpenType / TrueType:** Python `fontTools` (`TTFont`, `subset`, `pens`, `cffLib`), `FreeType 2.13` (`libfreetype.so.6.20.1`), `HarfBuzz 8.3` (`libharfbuzz.so.0`, `libharfbuzz-subset.so.0`), Apache `FontBox 2.0.29` (`/usr/share/java/fontbox2.jar`), and **129 real `.ttf`/`.otf` system fonts** across `/usr/share/fonts/{opentype/urw-base35,truetype/{dejavu,droid,lato,liberation,lyx,noto,ubuntu}}`.
- **PDF 1.7 & 2.0:** `MuPDF` (`/usr/bin/mutool`), `Poppler` (`libpoppler.so.134`, `/usr/bin/pdfinfo`, `/usr/bin/pdftotext`, `/usr/bin/pdffonts`, `/usr/bin/pdfimages`, `/usr/bin/pdftoppm`, `/usr/bin/pdftocairo`, `/usr/bin/pdfdetach`), and `Ghostscript 10.02` (`/usr/bin/gs`, `libgs.so.10.02`).

## What the specifications say

### 1. Shared Stream Codecs (`lib/compress`: `PackBits`, `Lzw`, `Ccitt`, `Predictor`)

- **PackBits (`tiff6.pdf §9`) vs. PDF `/RunLengthDecode` (`ISO 32000-2 §7.4.5`):**
  For header byte $b \in [0..255]$:
  - `0 <= b <= 127`: copy the next `b + 1` literal bytes.
  - `129 <= b <= 255`: repeat the single following byte `257 - b` times (`2..128`).
  - **`b = 128` (`0x80`) spec divergence:** in TIFF PackBits, `128` is a
    **no-op**; in PDF `/RunLengthDecode`, `128` is **End-Of-Data (EOD)**.
    `PackBits` exposes explicit `eodOn128 : bool` (plus convenience functions
    `decompress` for TIFF and `decompressPdfRunLength` for PDF) so both specs
    are exact.
- **MSB-first LZW (`tiff6.pdf §13` & `ISO 32000-2 §7.4.4`):**
  - 9-bit initial code width, MSB-first bit packing, `Clear = 256`, `EOI = 257`,
    first dictionary entry `258`, maximum table size `4096` (12-bit).
  - **`earlyChange` width transitions:** when `earlyChange = true` (TIFF 6.0
    & PDF default `/EarlyChange 1`), bit width increases to 10/11/12 after
    inserting entry `511`/`1023`/`2047`; when `earlyChange = false` (PDF
    `/EarlyChange 0`), bit width increases after `512`/`1024`/`2048`.
  - Encoder emits leading `Clear` (`256`), clears dictionary on reaching `4095`
    (`earlyChange = true`) or `4096` (`false`), and terminates with `EOI` (`257`);
    decoder tolerates legacy TIFF strips that reach exact strip byte length
    without a trailing `EOI`.
- **CCITT T.4 & T.6 Bilevel Fax (`tiff6.pdf §§10–11` & `ISO 32000-2 §7.4.6`):**
  - Complete White and Black terminating (`0..63`) and make-up (`64..2560`)
    prefix-free Huffman tables (`ITU-T T.4 Tables 1 & 2`).
  - `ModifiedHuffman1D` (TIFF Tag `2`, `CCITTRLE`): 1D runs byte-aligned at end
    of every scanline, no `EOL` codes.
  - `Group3_1D` (TIFF Tag `3`, `T4Options` bit 0 clear; PDF `K = 0`) &
    `Group3_2D` (`T4Options` bit 0 set; PDF `K > 0`): `EOL` = `000000000001`
    (preceded by optional fill zeros), tag bit (`1` = 1D row, `0` = 2D row),
    `RTC` = 6 × `EOL`.
  - `Group4` (TIFF Tag `4`, ITU-T T.6 MMR; PDF `K < 0`): imaginary all-white
    initial reference line, 2D mode codes relative to reference changing
    elements $b_1, b_2$: `Pass` (`0001`, $a_0 \leftarrow b_2$), `Horizontal`
    (`001` + $M(a_0 a_1)$ + $M(a_1 a_2)$), `V(0)` (`1`), `VR(1..3)`
    (`011`, `000011`, `0000011`), `VL(1..3)` (`010`, `000010`, `0000010`), and
    optional `EOFB` (`000000000001` × 2).
  - Support `blackIs1` polarity inversion and `lsbFirst` (`FillOrder = 2`)
    256-entry bit-reversal LUT.
- **Predictors (`tiff6.pdf §14`, Tech Note #3, & `ISO 32000-2 §7.4.4.4`):**
  - `TiffHorizontal` (`2`): per-row sample-wise horizontal differencing
    $\Delta_i = (s_i - s_{i - c}) \bmod 2^{\text{bps}}$ for 1, 2, 4, 8, and 16
    bits/component.
  - `TiffFloat` (`3`, Adobe Tech Note #3): for $b \in \{4, 8\}$ bytes/sample
    over $W \times C$ samples per row, encode runs byte-wise horizontal delta
    on big-endian sample bytes followed by byte-plane transposition (all MSBs
    first, ..., all LSBs last); decode reverses horizontal accumulation then
    re-interleaves sample bytes!
  - `PngNone`/`PngSub`/`PngUp`/`PngAverage`/`PngPaeth`/`PngOptimum`
    (`10..15`): per-row leading filter tag byte identical to PNG-3 §9 (used in
    PDF `/FlateDecode` and `/XRef` streams!).

### 2. TIFF 6.0 and 64-Bit BigTIFF (`lib/tiff`)

- **Classic TIFF (`0x002A`) vs. BigTIFF (`0x002B`):**
  - Classic: `[II|MM:2][0x002A:2][ifd0:u32]`; IFD = `[count:u16][12B entries...][nextIfd:u32]`, inline threshold `<= 4` bytes.
  - BigTIFF: `[II|MM:2][0x002B:2][offsetSize=8:u16][0:u16][ifd0:u64]`; IFD = `[count:u64][20B entries: tag:u16, type:u16, count:u64, valOrOff:8B][nextIfd:u64]`, inline threshold `<= 8` bytes, plus BigTIFF field types `16=LONG8`, `17=SLONG8`, `18=IFD8`.
- **Storage geometry & color tags:**
  - **Strips** (`273 StripOffsets`, `278 RowsPerStrip`, `279 StripByteCounts`)
    vs. **Tiles** (`322 TileWidth`, `323 TileLength`, `324 TileOffsets`,
    `325 TileByteCounts`): $\text{tilesAcross} = \lceil W / TW \rceil$,
    $\text{tilesDown} = \lceil H / TH \rceil$; right/bottom boundary tiles are
    padded to full $TW \times TH$ in the file and cropped on decode.
  - **PlanarConfiguration (`284`):** `1` = chunky interleaved; `2` = planar
    (`samplesPerPixel` separate contiguous planes of strips/tiles).
  - **PhotometricInterpretation (`262`) & SampleFormat (`339`):**
    - `0 WhiteIsZero` / `1 BlackIsZero` → `Gray8`/`16` or `GrayAlpha8`/`16` (or
      `Float32x4`/`Float64x4` when `SampleFormat = 3`!).
    - `2 RGB` → `Rgb8`/`16`, `Rgba8`/`16`, `Float32x4`/`Float64x4`.
    - `3 PaletteColor` + `ColorMap` (`320`, `3 * 2^bps` 16-bit R, G, B planes,
      scaled to 8-bit `Indexed8` palette).
    - `5 Separated` (`CMYK`) → `Cmyk8`/`16`.
    - `6 YCbCr` (`530 YCbCrSubSampling`, `531 YCbCrPositioning`, `529 YCbCrCoefficients`) → `Rgb8` `SRgb`.
    - `8 CIELab` (signed 8/16-bit two's-complement $a^*, b^*$) and `9 ICCLab`
      (unsigned $a^* + 128, b^* + 128$) → `Float32x4` `CieLabD50`!
  - **ExtraSamples (`338`):** `1` = `Image.Premultiplied` (Associated alpha),
    `2` = `Image.Unassociated`.
  - **Modern JPEG-in-TIFF (`Compression = 7`, Adobe Tech Note #2):** When tag
    `347 JPEGTables` (`SOI ... tables ... EOI`) is present, strip its trailing
    `EOI` and each strip/tile's leading `SOI` and concatenate into a complete
    stream decoded directly by `Jpeg.decodeWith`; on encode, write full
    self-contained `Jpeg.encodeWith` per strip/tile (or shared `JPEGTables`!).
  - **Metadata tags:** `34675 InterColorProfile` (`Icc.parse`), `34665 ExifIFD`
    & `34853 GPSIFD` (`Exif`), `282/283/296` DPI, `274` Orientation, and
    lossless `rawTags` preservation for arbitrary/GeoTIFF tags.

### 3. OpenType 1.9.1 & Apple TrueType (`lib/opentype`)

- **`sfnt` & `.ttc` Container Rules:**
  - `sfntVersion`: `0x00010000` (TrueType), `0x74727565` (`'true'`, Apple
    TrueType), `0x4F54544F` (`'OTTO'`, OpenType CFF/CFF2).
  - Table records sorted lexicographically by 4-byte ASCII tag; every table
    padded to a 4-byte boundary with `0x00`; table checksum = sum of big-endian
    `Word32.word`s mod $2^{32}$; `head.checkSumAdjustment` (offset 8 of `head`)
    temporarily zeroed, then set to `(0wxB1B0AFBA - totalFileChecksum) mod 2^32`.
  - Binary search header: `searchRange = maxPow2(numTables) * 16`,
    `entrySelector = log2(maxPow2(numTables))`,
    `rangeShift = numTables * 16 - searchRange`.
  - `.ttc`/`.otc` (`'ttcf'`): `majorVersion = 1 | 2`, `numFonts`, array of
    offset-table offsets sharing table byte ranges across faces.
- **Core Metrics & Naming Tables:**
  - `head` (54B): `unitsPerEm`, `xMin/yMin/xMax/yMax`, `macStyle`,
    `indexToLocFormat` (`0` = short `u16*2`, `1` = long `u32`).
  - `hhea` (36B) & `hmtx`: `numberOfHMetrics` pairs `(advanceWidth : u16, lsb : i16)`
    followed by `(numGlyphs - numberOfHMetrics)` trailing `lsb : i16` entries
    reusing the last `advanceWidth`! Same layout for optional `vhea`/`vmtx`.
  - `maxp`: v0.5 (`0x00005000`, 6B, CFF) vs. v1.0 (`0x00010000`, 32B, TrueType
    `maxPoints`, `maxContours`, `maxCompositePoints`, `maxComponentDepth`).
  - `OS/2` (v0..v5): `usWeightClass`, `fsType` (embedding/subsetting bitmask:
    bit 1 restricted license, bit 8 no subsetting!), `sTypoAscender/Descender/
    LineGap`, `usWinAscent/Descent`, `sxHeight`, `sCapHeight`.
  - `post`: v1.0 (258 standard Mac names), v2.0 (index array + Pascal custom
    names), v3.0 (no names).
  - `name`: v0/v1 decoding Platform 3 (Windows Unicode BMP/UCS-4 UTF-16BE),
    Platform 0 (Unicode UTF-16BE), and Platform 1 (Mac Roman).
- **`cmap` Character-to-Glyph Mapping:**
  - Parse formats `0` (byte encoding), `4` (BMP segmented delta/range, with
    exact `glyphIdArray` pointer math when `idRangeOffset <> 0`), `6` (trimmed
    table), `12` (full 32-bit UCS-4 `(startChar, endChar, startGlyph)` binary
    search), and `14` (Unicode Variation Sequences `UVS`).
  - On creation/modification/subsetting, emit optimal Format `4` (BMP) +
    Format `12` (when any codepoint `> 0xFFFF` exists), preferring Platform 3
    Encoding 1/10 and Platform 0 Encoding 3/4.
- **TrueType Outlines (`loca` + `glyf`):**
  - Empty glyph when `loca[gid] = loca[gid + 1]`.
  - Simple glyph (`numberOfContours >= 0`): unpack flag RLE (`REPEAT_FLAG`,
    `X_SHORT_VECTOR`, `Y_SHORT_VECTOR`, `X_IS_SAME_OR_POSITIVE_X_SHORT_VECTOR`,
    `Y_IS_SAME_OR_POSITIVE_Y_SHORT_VECTOR`) into contour rings; expand
    consecutive off-curve control points by inserting implicit on-curve
    midpoints $((x_i + x_{i+1})/2, (y_i + y_{i+1})/2)$ to emit exact
    `Geom2d.SegLine` and `Geom2d.SegQuad` closed contours!
  - Composite glyph (`numberOfContours = -1`): recursively resolve component
    GIDs (depth cap `<= 32`), applying `F2Dot14` ($i_{16} / 16384.0$) 2×2 scale/
    affine matrix and `(dx, dy)` translation (or matched point alignment!).
  - Authoring (`createTrueType`, `replaceGlyph`): convert `Geom2d.SegCubic`
    (via adaptive quadratic approximation if passed) and `Geom2d.SegQuad` /
    `SegLine` contours into compact `glyf` bytes, compute `xMin..yMax` and
    `maxp`, and emit short (`loca` even-padded when max offset `< 131072`) or
    long `loca`.
- **OpenType CFF 1.0 (`CFF `) & `CFF2` Outlines:**
  - Parse Header (`major=1, minor=0, hdrSize, offSize`), Name INDEX, Top DICT
    INDEX, String INDEX (391 standard SIDs + custom SIDs), Global Subr INDEX,
    Charsets (formats `0, 1, 2`), CharStrings INDEX, Private DICT + Local Subrs,
    and CID-keyed `FDArray` + `FDSelect` (formats `0, 3`).
  - **Type 2 Charstring Interpreter (`Adobe Tech Note #5177`):** 48-slot operand
    stack, width detection on first stack-clearing operator (odd/even remainder
    added to `nominalWidthX`, else `defaultWidthX`), stem hint counting for
    `hintmask`/`cntrmask` mask byte skipping (`(numStems + 7) div 8`),
    subroutine bias (`n < 1240 -> 107`, `n < 33900 -> 1131`, else `32768`,
    recursion cap `<= 64`), and all drawing ops (`rmoveto`, `hmoveto`, `vmoveto`,
    `rlineto`, `hlineto`, `vlineto`, `rrcurveto`, `hhcurveto`, `hvcurveto`,
    `vvcurveto`, `vhcurveto`, `rcurveline`, `rlinecurve`, `flex`/`hflex`/
    `hflex1`/`flex1`, `endchar`) emitting `Geom2d.SegLine` and `Geom2d.SegCubic`!
  - **Type 2 Charstring & CFF Compiler (`createCff`, `replaceGlyph`, `OpenTypeSubset`):**
    Compiles `Geom2d.segment list list` (elevating `SegQuad` to exact cubic)
    into compact Type 2 charstrings and writes a self-contained single-font
    `CFF ` table (`'OTTO'`, `maxp` v0.5, `post` v3.0).
- **Layout Queries & Subsetting (`OpenTypeLayout`, `OpenTypeSubset`):**
  - `kern` Format 0 binary search + `GPOS` Lookup Type `2` PairPos Format 1
    (direct pair sets) and Format 2 (`ClassDef` Format 1/2 class matrix)
    `xAdvance` kerning queries, `GDEF` glyph classes, `GSUB` Types `1, 2, 4`
    (Single/Multiple/Ligature) lookup queries, and `fvar` variation axes.
  - `OpenTypeSubset`: starts from `.notdef` (GID 0) + requested GIDs/codepoints,
    computes transitive composite-glyph closure (`glyf`), and either compacts
    GIDs (`retainGids = false`) or preserves original GIDs with empty slots for
    unused glyphs (`retainGids = true`, ideal for PDF `/CIDToGIDMap /Identity`!).

### 4. PDF 1.7 and PDF 2.0 (`ISO 32000-2:2020`) (`lib/pdf`)

- **COS Lexer, Numbers, Strings, and Streams (`ISO 32000-2 §7.2–7.3`):**
  - Whitespace: `0x00, 0x09, 0x0A, 0x0C, 0x0D, 0x20`; delimiters: `()<>[]{}/%`;
    `%...` comments until CR/LF.
  - **Numbers (`§7.3.3`):** Integers fit in 63-bit `int`; real numbers MUST
    serialize in fixed-decimal ASCII `-` format (zero `~`, zero scientific
    `1e-5` notation, trimming trailing fractional zeros!).
  - **Names (`§7.3.5`):** `#XX` hex escape decoding/encoding for whitespace,
    delimiters, `#`, and bytes `< 0x21` or `> 0x7E` (UTF-8 byte sequences in
    PDF 2.0).
  - **Strings (`§7.3.4`, `§7.9.2.2`):** Literal `(...)` (nested balanced parens,
    `\n`, `\r`, `\t`, `\b`, `\f`, `\(`, `\)`, `\\`, `\<eol>` continuation,
    1–3 digit octal `\ddd`) and hex `<...>` (ignoring whitespace, padding odd
    trailing nibble with `0`). Text strings decode/encode UTF-8 BOM
    (`EF BB BF`, PDF 2.0), UTF-16BE BOM (`FE FF`, surrogate-pair aware), and
    256-entry `PDFDocEncoding`.
  - **Streams (`§7.3.8`):** `stream` followed by `\r\n` or `\n`, exact `/Length`
    bytes (resolving indirect `/Length n 0 R` cleanly!), followed by optional
    EOL and `endstream`.
- **File Structure, Cross-References, Object Streams & Incremental Updates (`§7.5`):**
  - Header `%PDF-1.7\n%<4 high bytes>\n` or `%PDF-2.0\n%<4 high bytes>\n`.
  - Locate `startxref` scanning backward from EOF (last 1024+ bytes); parse
    classic ASCII `xref` subsections (`20`-byte `oooooooooo ggggg n/f\r\n`
    entries + `trailer << ... >>`) **and** PDF 1.5/2.0 `/Type /XRef` streams
    (`/W [w1 w2 w3]`, `/Index`, `/Filter` with `/Predictor`, types `0` free,
    `1` uncompressed byte offset, `2` compressed inside `/Type /ObjStm` object
    `field2` at index `field3`).
  - Walk `/Prev` chains (with visited-offset cycle guard!) so newer updates
    override older generations, and transparently unpack `/Type /ObjStm`
    streams (`/N`, `/First` header pairs).
  - `Pdf.writeIncremental`: preserves original bytes verbatim, appends only new/
    modified objects plus a delta `xref` (or `/XRef` stream matching the source
    file's xref style) with `/Prev origStartXref`, keeping prior byte ranges
    and digital signatures intact!
- **Content Streams, Graphics & Curves (`§8–9`):**
  - Full bidirectional `PdfContent` parser & serializer.
  - `fromGeom2dSegments` automatically converts `Geom2d.SegArc` via
    `Geom2d.arcToCubics` and elevates `Geom2d.SegQuad (p0, q1, p2)` to exact
    cubic `CurveTo` ($c_1 = p_0 + \frac{2}{3}(q_1 - p_0)$,
    $c_2 = p_2 + \frac{2}{3}(q_1 - p_2)$).
  - Supports `ExtGState` (`/ca`, `/CA`, `/BM`, `/UseBlackPtComp`), axial
    (`/ShadingType 2`) & radial (`/ShadingType 3`) gradients, Form XObjects
    (`/Subtype /Form`), inline images (`BI .. ID .. EI`), and Marked Content
    (`BMC`, `BDC`, `EMC`).
- **Unicode OpenType Fonts & `/ToUnicode` CMaps (`§9.7`, `§9.10.3`):**
  - Embeds subsetted TrueType as `/Type /Font /Subtype /Type0 /Encoding /Identity-H`
    with `/DescendantFonts [<< /Subtype /CIDFontType2 /CIDToGIDMap /Identity ... >>]`
    and `/FontFile2`, or subsetted CFF as `/CIDFontType0` + `/FontFile3 /Subtype /OpenType`
    (or `/CIDFontType0C`).
  - Scales glyph advances to 1000-unit glyph space (`round(adv * 1000 / unitsPerEm)`)
    into `/DW` and compacted `/W [gid [w1 w2 ...]]`.
  - Generates Adobe Tech Note #5411 `/ToUnicode` CMap streams (`1 begincodespacerange <0000> <FFFF> endcodespacerange`, `beginbfchar`/`endbfchar` in chunks of `<= 100` entries, encoding codepoints `> U+FFFF` as 4-byte UTF-16BE surrogate pairs `<D8xxDCxx>`!).
- **Color-Managed Images, XMP, PDF/A-4, Navigation & Tagged PDF:**
  - `PdfImage.fromImage`: separates alpha into 8/16-bit `/DeviceGray` `/SMask`,
    attaches `/ICCBased` color space streams for `IccProfile`/`DisplayP3`/
    `AdobeRgb1998`, and encodes pixels via `/FlateDecode` + `/Predictor 15`.
  - `PdfImage.fromJpegBytes`: zero-recompression `/DCTDecode` passthrough;
    automatically sets `/Decode [1 0 1 0 1 0 1 0]` when `Jpeg.inspectHeader`
    reports Adobe `APP14` inverted `CMYK`/`YCCK`!
  - `PdfImage.fromTiffBilevelG4`: zero-recompression `/CCITTFaxDecode` (`/K -1`).
  - XMP `/Metadata` uncompressed UTF-8 XML stream built via `lib/xml`
    (`dc:title`, `dc:creator`, `xmp:CreatorTool`, `pdf:Producer`, `pdfaid:part`
    for PDF/A-4), `/OutputIntents` with `lib/icc` ICC v4 profiles, doubly-linked
    `/Outlines` bookmarks, `/Annots` `/Link`, and Tagged PDF `/StructTreeRoot`
    + `/ParentTree`.

## What the literature and implementations do

- **Sam Leffler's `LibTIFF` (`libtiff 4.5`):** Confirms separating strip/tile
  addressing, planar unpacking, predictor filtering, and compression codecs,
  and strictly avoiding broken legacy TIFF 6.0 §22 Old-JPEG (`6`) in favor of
  Adobe Tech Note #2 (`7`).
- **Python `fontTools` (`ttLib`, `subset`), `FreeType 2.13`, and `HarfBuzz` (`hb-subset`):**
  Demonstrate clean table-oriented `sfnt` round-tripping (preserving unknown
  tables while recalculating checksums), exact Type 2 charstring stack-width
  semantics, and transitive composite-glyph closure during subsetting.
- **MuPDF (`libmupdf`), Poppler, Ghostscript 10, `qpdf`, and `veraPDF`:**
  Define the strict cross-validation gold standard for PDF 1.7 & PDF 2.0:
  handling hybrid/stream cross-references, `/ObjStm`, `/ToUnicode` surrogate
  pairs, non-exponential numbers, Adobe CMYK `/Decode`, XMP packets, and
  byte-preserving incremental updates.
- **John Whitington's OCaml `camlpdf` / `cpdf` and Rust `lopdf` / `pdf-writer` / `krilla`:**
  Validate separating a lossless COS indirect object store (ideal for merging,
  stamping, and incremental editing) from a typed high-level content-stream,
  font-subsetting, and document-authoring API.

## Architecture and public interfaces

### Dependency DAG

```mermaid
flowchart BT
  compress["lib/compress (existing Zlib/Deflate/Crc32 + NEW PackBits, Lzw, Ccitt, Predictor)"]
  unicode["lib/unicode & lib/encoding (existing)"]
  digest["lib/digest (existing: Sha256, Hex)"]
  pretty["lib/pretty & lib/xml (existing)"]
  color["lib/color & lib/geom2d (existing)"]
  imgstack["lib/icc, lib/exif, lib/image, lib/png, lib/jpeg (existing)"]

  tiff["lib/tiff (Tiff: multi-page TIFF 6.0 & BigTIFF)"]
  opentype["lib/opentype (OpenType, OpenTypeOutline, OpenTypeLayout, OpenTypeSubset)"]
  pdf["lib/pdf (PdfCos, PdfFilter, PdfContent, PdfFont, PdfImage, PdfPage, Pdf, PdfEdit, PdfValidate)"]

  tiff --> compress
  tiff --> imgstack

  opentype --> unicode
  opentype --> compress
  opentype --> color

  pdf --> unicode
  pdf --> digest
  pdf --> compress
  pdf --> pretty
  pdf --> color
  pdf --> imgstack
  pdf --> tiff
  pdf --> opentype
```

### Library file layout and `library.build` headers

Every exported structure is opaquely sealed (`:>`) directly at its declaration
site, while internal helper structures are omitted from `exports (...)` in
`library.build` (`docs/build.md`, `make docs` invariant).

1. **`lib/compress/` (non-breaking extension; `requires end`):**
   - Existing exports preserved unchanged: `Crc32`, `CRC32`, `Adler32`,
     `ADLER32`, `Deflate`, `DEFLATE`, `Zlib`, `ZLIB`, `Gzip`, `GZIP`.
   - New exports added to `library.build`: `PackBits`, `PACK_BITS`, `Lzw`,
     `LZW`, `Ccitt`, `CCITT`, `Predictor`, `PREDICTOR`.
   - New files: `packbits_sig.sml`, `packbits.sml`, `lzw_sig.sml`, `lzw.sml`,
     `ccitt_tables.sml`, `ccitt_sig.sml`, `ccitt.sml`, `predictor_sig.sml`,
     `predictor.sml`.
2. **`lib/tiff/` (`requires compress icc exif image jpeg end`; exports `Tiff`, `TIFF`):**
   - `library.build`, `README.md` (`<!-- Area: Graphics -->`)
   - Internal helpers: `tiff_ifd.sml` (Classic `0x002A` & BigTIFF `0x002B`
     binary IFD parser/writer with cycle & bounds guards), `tiff_sample.sml`
     (strip/tile assembly, chunky/planar, bit-depth/float/Lab/YCbCr/CMYK
     unpacking & packing)
   - Public interface: `tiff_sig.sml`, `tiff.sml` (`structure Tiff :> TIFF`).
3. **`lib/opentype/` (`requires unicode compress geom2d end`; exports `OpenType`, `OPENTYPE`, `OpenTypeOutline`, `OPENTYPE_OUTLINE`, `OpenTypeLayout`, `OPENTYPE_LAYOUT`, `OpenTypeSubset`, `OPENTYPE_SUBSET`):**
   - `library.build`, `README.md` (`<!-- Area: Graphics -->`)
   - Internal helpers: `ot_bin.sml` (big-endian readers/writers, 32-bit table
     checksums, `0xB1B0AFBA` adjustment), `ot_cmap.sml` (`cmap` formats
     `0, 4, 6, 12, 14` & Format 4/12 writer), `ot_glyf.sml` (TrueType `loca`/
     `glyf` simple & recursive `F2Dot14` composite decoder + compiler),
     `ot_cff.sml` (CFF 1.0 / CFF2 INDEX/DICT & Type 2 charstring interpreter +
     compiler)
   - Public interfaces: `opentype_sig.sml`, `opentype.sml`,
     `opentype_outline_sig.sml`, `opentype_outline.sml`,
     `opentype_layout_sig.sml`, `opentype_layout.sml`,
     `opentype_subset_sig.sml`, `opentype_subset.sml`.
4. **`lib/pdf/` (`requires unicode encoding digest compress pretty xml color geom2d icc image png jpeg tiff opentype end`; exports `PdfCos`, `PDF_COS`, `PdfFilter`, `PDF_FILTER`, `PdfContent`, `PDF_CONTENT`, `PdfFont`, `PDF_FONT`, `PdfImage`, `PDF_IMAGE`, `PdfPage`, `PDF_PAGE`, `Pdf`, `PDF`, `PdfEdit`, `PDF_EDIT`, `PdfValidate`, `PDF_VALIDATE`):**
   - `library.build`, `README.md` (`<!-- Area: Graphics -->`)
   - Internal helpers: `pdf_lex.sml` (COS lexer & parser), `pdf_xref.sml`
     (classic `xref`, `/XRef` streams, `/ObjStm`, `/Prev` chains, incremental
     append), `pdf_cmap.sml` (Adobe `/ToUnicode` CMap builder & parser +
     `PDFDocEncoding` / WinAnsi / MacRoman tables), `pdf_xmp.sml` (XMP packet
     builder & parser over `lib/xml`)
   - Public interfaces: `pdf_cos_sig.sml`, `pdf_cos.sml`, `pdf_filter_sig.sml`,
     `pdf_filter.sml`, `pdf_content_sig.sml`, `pdf_content.sml`,
     `pdf_font_sig.sml`, `pdf_font.sml`, `pdf_image_sig.sml`, `pdf_image.sml`,
     `pdf_page_sig.sml`, `pdf_page.sml`, `pdf_sig.sml`, `pdf.sml`,
     `pdf_edit_sig.sml`, `pdf_edit.sml`, `pdf_validate_sig.sml`,
     `pdf_validate.sml`.

### Public SML '97 Signatures

All seventeen signatures below obey Rune's SML '97 and `runedoc` rules: pure
7-bit ASCII, no `_prim`, no `withtype` inside `sig ... end`, plain Rune 63-bit
`int` and `real`, `Area:` on `signature` comments only, and `Implements:` on
`structure` comments only.

#### 1. `lib/compress` Additions: `PACK_BITS`, `LZW`, `CCITT`, `PREDICTOR`

```sml
(* TIFF PackBits (Tag 32773) and PDF RunLengthDecode (ISO 32000-2 section 7.4.5)
   byte-oriented run-length codec. Raises Deflate.CompressError on malformed
   streams or exceeded output caps.

   Area: Compression *)
signature PACK_BITS =
sig
  val compress : Word8Vector.vector -> Word8Vector.vector
  val compressPdfRunLength : Word8Vector.vector -> Word8Vector.vector
  val decompress : Word8Vector.vector -> Word8Vector.vector
  val decompressPdfRunLength : Word8Vector.vector -> Word8Vector.vector
  val decompressWith : {eodOn128 : bool, maxOutput : int option}
                       -> Word8Vector.vector -> Word8Vector.vector
end

(* MSB-first 9..12-bit variable-width LZW codec shared by TIFF 6.0 (Tag 5) and
   PDF LZWDecode (ISO 32000-2 section 7.4.4).

   Area: Compression *)
signature LZW =
sig
  type options = {earlyChange : bool, maxOutput : int option}
  val defaultOptions : options
  val compress : {earlyChange : bool} -> Word8Vector.vector -> Word8Vector.vector
  val decompress : options -> Word8Vector.vector -> Word8Vector.vector
end

(* ITU-T T.4 (Group 3 1D/2D), Modified Huffman (CCITTRLE), and ITU-T T.6
   (Group 4 MMR) bilevel facsimile codec shared by TIFF 6.0 (Tags 2, 3, 4) and
   PDF CCITTFaxDecode (ISO 32000-2 section 7.4.6).

   Area: Compression *)
signature CCITT =
sig
  datatype mode =
      ModifiedHuffman1D
    | Group3_1D
    | Group3_2D of int
    | Group4

  type params = {
    mode : mode,
    columns : int,
    rows : int option,
    blackIs1 : bool,
    endOfLine : bool,
    encodedByteAlign : bool,
    endOfBlock : bool,
    lsbFirst : bool,
    maxOutput : int option
  }

  val defaultGroup4 : {columns : int, rows : int option} -> params
  val defaultGroup3 : {columns : int, rows : int option} -> params
  val decode : params -> Word8Vector.vector -> Word8Vector.vector
  val encode : params -> Word8Vector.vector -> Word8Vector.vector
end

(* Row differencing predictors shared by TIFF 6.0 (Horizontal 2, Tech Note 3
   Floating-Point 3) and PDF DecodeParms (TIFF 2 and PNG 10..15).

   Area: Compression *)
signature PREDICTOR =
sig
  datatype kind =
      PredNone
    | TiffHorizontal
    | TiffFloat
    | PngNone
    | PngSub
    | PngUp
    | PngAverage
    | PngPaeth
    | PngOptimum

  type params = {
    kind : kind,
    columns : int,
    colors : int,
    bitsPerComponent : int
  }

  val fromPdfCode : int -> kind option
  val toPdfCode : kind -> int
  val apply : params -> Word8Vector.vector -> Word8Vector.vector
  val unapply : params -> Word8Vector.vector -> Word8Vector.vector
end
```

#### 2. `lib/tiff`: `TIFF`

```sml
(* Multi-page TIFF 6.0 and 64-bit BigTIFF image reader, header inspector,
   writer, and tag-preserving modifier over lib/image.

   Area: Graphics *)
signature TIFF =
sig
  datatype byte_order = LittleEndian | BigEndian

  datatype compression =
      Uncompressed
    | Ccitt1D
    | CcittGroup3
    | CcittGroup4
    | Lzw
    | Jpeg
    | Deflate
    | PackBits

  datatype predictor = PredNone | PredHorizontal | PredFloatingPoint

  datatype storage =
      Strips of int
    | Tiles of {tileWidth : int, tileHeight : int}

  type raw_tag = {
    tag : int,
    fieldType : int,
    count : int,
    bytes : Word8Vector.vector
  }

  type page_info = {
    width : int,
    height : int,
    samplesPerPixel : int,
    bitsPerSample : int vector,
    sampleFormat : int,
    photometric : int,
    compression : compression,
    planar : bool,
    tiled : bool,
    orientation : int option
  }

  type page = {
    image : Image.t,
    info : page_info,
    exif : Exif.t option,
    icc : Icc.profile option,
    dpi : {x : real, y : real} option,
    rawTags : raw_tag list
  }

  type document = {
    byteOrder : byte_order,
    bigTiff : bool,
    pages : page vector
  }

  type limits = {
    maxWidth : int,
    maxHeight : int,
    maxPixels : int,
    maxPages : int,
    maxMetadataBytes : int
  }

  type encode_options = {
    byteOrder : byte_order,
    bigTiff : bool,
    compression : compression,
    predictor : predictor,
    storage : storage,
    jpegQuality : int,
    dpi : {x : real, y : real} option,
    orientation : int option,
    exif : Exif.t option,
    icc : Icc.profile option,
    extraTags : raw_tag list
  }

  datatype error_code =
      InvalidHeader
    | InvalidIfd
    | CyclicIfd
    | MissingRequiredTag
    | UnsupportedCompression
    | UnsupportedLegacyJpeg6
    | UnsupportedPhotometric
    | UnsupportedBitDepth
    | DecompressionFailed
    | LimitExceeded
    | TruncatedData

  exception TiffError of {code : error_code, offset : int option, message : string}

  val defaultLimits : limits
  val defaultEncodeOptions : encode_options

  val inspectHeaders : Word8Vector.vector -> page_info vector
  val decode : Word8Vector.vector -> Image.t
  val decodeWithLimits : limits -> Word8Vector.vector -> Image.t
  val decodeDocument : Word8Vector.vector -> document
  val decodeDocumentWithLimits : limits -> Word8Vector.vector -> document
  val extractRawBilevelG4 : Word8Vector.vector -> {
    width : int, height : int, blackIs1 : bool, data : Word8Vector.vector
  } option

  val encode : Image.t -> Word8Vector.vector
  val encodeWith : encode_options -> Image.t -> Word8Vector.vector
  val encodeDocument : (encode_options * Image.t) list -> Word8Vector.vector
end
```

#### 3. `lib/opentype`: `OPENTYPE`, `OPENTYPE_OUTLINE`, `OPENTYPE_LAYOUT`, `OPENTYPE_SUBSET`

```sml
(* OpenType 1.9.1 and Apple TrueType sfnt / TTC container reader, inspector,
   table-preserving modifier, and writer.

   Area: Graphics *)
signature OPENTYPE =
sig
  type font

  datatype flavor = TrueType | Cff | Cff2

  type metrics = {
    unitsPerEm : int,
    ascender : int,
    descender : int,
    lineGap : int,
    xMin : int,
    yMin : int,
    xMax : int,
    yMax : int,
    numGlyphs : int,
    macStyle : int,
    italicAngle : real,
    capHeight : int option,
    xHeight : int option,
    weightClass : int option
  }

  type hmetric = {advanceWidth : int, lsb : int}
  type vmetric = {advanceHeight : int, tsb : int}

  type name_record = {
    platformId : int,
    encodingId : int,
    languageId : int,
    nameId : int,
    text : string
  }

  type permissions = {
    fsType : int,
    embeddable : bool,
    subsettable : bool,
    bitmapOnly : bool
  }

  datatype error_code =
      InvalidHeader
    | InvalidTableDirectory
    | InvalidChecksum
    | MissingRequiredTable
    | CorruptTable
    | UnsupportedFormat
    | RecursionLimitExceeded
    | TruncatedData

  exception OpenTypeError of {code : error_code, offset : int option, message : string}

  val parse : Word8Vector.vector -> font
  val parseCollection : Word8Vector.vector -> font vector
  val toBytes : font -> Word8Vector.vector
  val toCollectionBytes : font vector -> Word8Vector.vector

  val flavor : font -> flavor
  val metrics : font -> metrics
  val glyphCount : font -> int
  val glyphId : font * int -> int option
  val glyphIdVariation : font * int * int -> int option
  val cmapEntries : font -> (int * int) list
  val horizontalMetric : font * int -> hmetric
  val verticalMetric : font * int -> vmetric option
  val glyphName : font * int -> string option
  val names : font -> name_record list
  val familyName : font -> string option
  val styleName : font -> string option
  val postScriptName : font -> string option
  val embeddingPermissions : font -> permissions

  val tableTags : font -> string list
  val rawTable : font * string -> Word8Vector.vector option
  val withRawTable : font * string * Word8Vector.vector -> font
  val removeTable : font * string -> font
  val withNames : font * name_record list -> font
  val withCmapEntries : font * (int * int) list -> font
  val verifyChecksums : Word8Vector.vector -> bool
end

(* Vector glyph outline extraction (TrueType glyf simple/composite and OpenType
   CFF / CFF2 Type 2 charstrings) and from-scratch TrueType / CFF authoring.

   Area: Graphics *)
signature OPENTYPE_OUTLINE =
sig
  type glyph_outline = {
    glyphId : int,
    advanceWidth : int,
    lsb : int,
    bbox : Geom2d.bbox,
    contours : Geom2d.segment list list
  }

  type glyph_spec = {
    name : string,
    codepoints : int list,
    advanceWidth : int,
    lsb : int,
    contours : Geom2d.segment list list
  }

  type font_spec = {
    familyName : string,
    styleName : string,
    postScriptName : string,
    unitsPerEm : int,
    ascender : int,
    descender : int,
    lineGap : int,
    glyphs : glyph_spec list
  }

  val glyphOutline : OpenType.font * int -> glyph_outline
  val createTrueType : font_spec -> OpenType.font
  val createCff : font_spec -> OpenType.font
  val replaceGlyph : OpenType.font * int * {
    advanceWidth : int, lsb : int, contours : Geom2d.segment list list
  } -> OpenType.font
end

(* OpenType kern, GDEF, GSUB, GPOS kerning/substitution queries and fvar
   variable-font axis inspection.

   Area: Graphics *)
signature OPENTYPE_LAYOUT =
sig
  datatype glyph_class = ClassUnassigned | ClassBase | ClassLigature | ClassMark | ClassComponent

  type variation_axis = {
    tag : string,
    minValue : real,
    defaultValue : real,
    maxValue : real,
    nameId : int
  }

  val kerningPair : OpenType.font * int * int -> int
  val glyphClass : OpenType.font * int -> glyph_class
  val featureTags : OpenType.font -> {gsub : string list, gpos : string list}
  val variationAxes : OpenType.font -> variation_axis list
  val applySimpleSubstitutions : OpenType.font * string list * int list -> int list
end

(* Deterministic TrueType and CFF font subsetting with transitive composite
   closure for compact PDF /FontFile2 and /FontFile3 embedding.

   Area: Graphics *)
signature OPENTYPE_SUBSET =
sig
  type options = {retainGids : bool, dropHinting : bool}

  type subset_result = {
    font : OpenType.font,
    bytes : Word8Vector.vector,
    oldToNewGid : (int * int) list,
    retainedGids : int vector
  }

  val defaultOptions : options
  val subsetByCodepoints : options -> OpenType.font * int list -> subset_result
  val subsetByGlyphIds : options -> OpenType.font * int list -> subset_result
end
```

#### 4. `lib/pdf`: `PDF_COS`, `PDF_FILTER`, `PDF_CONTENT`, `PDF_FONT`, `PDF_IMAGE`, `PDF_PAGE`, `PDF`, `PDF_EDIT`, `PDF_VALIDATE`

```sml
(* Low-level PDF COS (Carousel Object System) object model, cycle-safe indirect
   object store, non-exponential number formatting, and text string codecs.

   Area: Graphics *)
signature PDF_COS =
sig
  type obj_ref = {objNum : int, gen : int}

  datatype obj =
      Null
    | Bool of bool
    | Int of int
    | Real of real
    | Str of Word8Vector.vector
    | Name of string
    | Array of obj vector
    | Dict of (string * obj) list
    | Stream of {dict : (string * obj) list, rawData : Word8Vector.vector}
    | Ref of obj_ref

  type store

  datatype error_code =
      SyntaxError
    | InvalidHeader
    | InvalidXref
    | InvalidObjectStream
    | CyclicReference
    | MissingObject
    | InvalidStreamFilter
    | EncryptedDocument
    | LimitExceeded
    | TruncatedData

  exception PdfError of {code : error_code, offset : int option, message : string}

  val emptyStore : store
  val lookup : store * obj_ref -> obj option
  val resolve : store * obj -> obj
  val resolveMax : int -> store * obj -> obj
  val alloc : store * obj -> store * obj_ref
  val update : store * obj_ref * obj -> store
  val remove : store * obj_ref -> store
  val objectRefs : store -> obj_ref list

  val dictGet : (string * obj) list * string -> obj option
  val dictSet : (string * obj) list * string * obj -> (string * obj) list
  val dictRemove : (string * obj) list * string -> (string * obj) list
  val asInt : obj -> int option
  val asReal : obj -> real option
  val asName : obj -> string option
  val asStr : obj -> Word8Vector.vector option
  val asArray : obj -> obj vector option
  val asDict : obj -> (string * obj) list option

  val formatReal : real -> string
  val encodeUtf8TextString : string -> Word8Vector.vector
  val encodeUtf16BeTextString : string -> Word8Vector.vector
  val decodeTextString : Word8Vector.vector -> string
  val parseSingleObject : Word8Vector.vector -> obj
  val serializeObject : obj -> Word8Vector.vector
end

(* PDF 1.7 / 2.0 stream filter pipelines with bounded output and chain-depth
   protection against decompression bombs.

   Area: Graphics *)
signature PDF_FILTER =
sig
  type limits = {maxOutputBytes : int, maxChainDepth : int}
  val defaultLimits : limits

  val decodeStream : limits -> PdfCos.store * (string * PdfCos.obj) list * Word8Vector.vector -> Word8Vector.vector
  val flateEncode : {level : Deflate.level, predictor : Predictor.params option}
                    -> Word8Vector.vector -> Word8Vector.vector
  val asciiHexEncode : Word8Vector.vector -> Word8Vector.vector
  val asciiHexDecode : int option -> Word8Vector.vector -> Word8Vector.vector
  val ascii85Encode : Word8Vector.vector -> Word8Vector.vector
  val ascii85Decode : int option -> Word8Vector.vector -> Word8Vector.vector
end

(* Bidirectional PDF page and Form XObject graphics content-stream AST.

   Area: Graphics *)
signature PDF_CONTENT =
sig
  datatype tj_item =
      TjText of Word8Vector.vector
    | TjAdjust of real

  datatype op_code =
      Save
    | Restore
    | ConcatMatrix of Geom2d.matrix
    | SetLineWidth of real
    | SetLineCap of int
    | SetLineJoin of int
    | SetMiterLimit of real
    | SetDash of real list * real
    | SetRenderingIntent of string
    | SetFlatness of real
    | SetExtGState of string
    | MoveTo of real * real
    | LineTo of real * real
    | CurveTo of real * real * real * real * real * real
    | CurveToV of real * real * real * real
    | CurveToY of real * real * real * real
    | Rect of real * real * real * real
    | ClosePath
    | Stroke
    | CloseStroke
    | Fill
    | FillEvenOdd
    | FillStroke
    | FillStrokeEvenOdd
    | CloseFillStroke
    | CloseFillStrokeEvenOdd
    | EndPath
    | Clip
    | ClipEvenOdd
    | SetFillGray of real
    | SetStrokeGray of real
    | SetFillRgb of real * real * real
    | SetStrokeRgb of real * real * real
    | SetFillCmyk of real * real * real * real
    | SetStrokeCmyk of real * real * real * real
    | SetFillColorSpace of string
    | SetStrokeColorSpace of string
    | SetFillColorN of real list * string option
    | SetStrokeColorN of real list * string option
    | PaintShading of string
    | PaintXObject of string
    | InlineImage of {dict : (string * PdfCos.obj) list, data : Word8Vector.vector}
    | BeginText
    | EndText
    | SetCharSpacing of real
    | SetWordSpacing of real
    | SetHorizScale of real
    | SetLeading of real
    | SetFont of string * real
    | SetTextRenderMode of int
    | SetTextRise of real
    | MoveText of real * real
    | MoveTextSetLeading of real * real
    | SetTextMatrix of Geom2d.matrix
    | NextLine
    | ShowText of Word8Vector.vector
    | NextLineShowText of Word8Vector.vector
    | NextLineSpacingShowText of real * real * Word8Vector.vector
    | ShowTextAdjusted of tj_item list
    | BeginMarked of string
    | BeginMarkedProps of string * PdfCos.obj
    | EndMarked
    | RawOp of string * PdfCos.obj list

  val parse : Word8Vector.vector -> op_code list
  val serialize : op_code list -> Word8Vector.vector
  val fromGeom2dSegments : Geom2d.segment list -> op_code list
  val setFillColor : Color.t -> op_code
  val setStrokeColor : Color.t -> op_code
end

(* PDF Standard 14 and subsetted OpenType Unicode /Type0 CIDFont embedding with
   /Identity-H and Adobe /ToUnicode CMap generation.

   Area: Graphics *)
signature PDF_FONT =
sig
  datatype standard14 =
      Courier | CourierBold | CourierOblique | CourierBoldOblique
    | Helvetica | HelveticaBold | HelveticaOblique | HelveticaBoldOblique
    | TimesRoman | TimesBold | TimesItalic | TimesBoldItalic
    | Symbol | ZapfDingbats

  type font_handle

  val standard14Font : standard14 -> font_handle
  val fromOpenType : OpenType.font -> font_handle
  val encodeUtf8 : font_handle * string -> Word8Vector.vector
  val encodeKerningUtf8 : font_handle * string -> PdfContent.tj_item list
  val measureUtf8 : font_handle * real * string -> real
  val buildToUnicodeCMap : (int * int) list -> Word8Vector.vector
  val parseToUnicodeCMap : Word8Vector.vector -> (int * int list) list
  val embedIntoStore : PdfCos.store * font_handle -> PdfCos.store * PdfCos.obj_ref
end

(* Color-managed PDF Image XObject embedding (/FlateDecode + /Predictor 15 +
   /SMask + /ICCBased, raw JPEG /DCTDecode, and bilevel CCITT G4) and extraction.

   Area: Graphics *)
signature PDF_IMAGE =
sig
  val embedImage : PdfCos.store * Image.t -> PdfCos.store * PdfCos.obj_ref
  val embedJpegBytes : PdfCos.store * Word8Vector.vector -> PdfCos.store * PdfCos.obj_ref
  val embedTiffBilevelG4 : PdfCos.store * Word8Vector.vector -> PdfCos.store * PdfCos.obj_ref
  val extractImage : PdfCos.store * PdfCos.obj_ref -> Image.t
end

(* Typed PDF page geometry, resources, annotations, and content-stream access.

   Area: Graphics *)
signature PDF_PAGE =
sig
  type box = {llx : real, lly : real, urx : real, ury : real}

  datatype annotation =
      LinkUri of {rect : box, uri : string}
    | LinkPage of {rect : box, targetPage : int, targetY : real option}
    | RawAnnot of PdfCos.obj_ref

  type page

  val a4 : box
  val a3 : box
  val letter : box
  val legal : box

  val mediaBox : page -> box
  val cropBox : page -> box option
  val rotation : page -> int
  val withMediaBox : box -> page -> page
  val withCropBox : box option -> page -> page
  val withRotation : int -> page -> page
  val contentBytes : page -> Word8Vector.vector
  val parseContents : page -> PdfContent.op_code list
  val withContents : PdfContent.op_code list -> page -> page
  val appendOps : PdfContent.op_code list -> page -> page
  val annotations : page -> annotation list
  val withAnnotations : annotation list -> page -> page
  val pageRef : page -> PdfCos.obj_ref
end

(* High-level PDF 1.7 and PDF 2.0 (ISO 32000-2:2020) document reader, author,
   XMP/OutputIntent/Outline/StructTree builder, and text extractor.

   Area: Graphics *)
signature PDF =
sig
  datatype version = Pdf1_7 | Pdf2_0
  datatype xref_mode = ClassicXref | XrefStream of {useObjectStreams : bool}

  type xmp_info = {
    title : string option,
    authors : string list,
    subject : string option,
    keywords : string list,
    creatorTool : string option,
    producer : string option,
    createDate : string option,
    modifyDate : string option,
    pdfaPart : (int * string) option
  }

  datatype outline_item = OutlineItem of {
    title : string,
    targetPage : int,
    targetY : real option,
    openByDefault : bool,
    children : outline_item list
  }

  type output_intent = {
    subtype : string,
    outputConditionIdentifier : string,
    info : string,
    registryName : string option,
    destOutputProfile : Icc.profile
  }

  datatype struct_elem = StructElem of {
    role : string,
    lang : string option,
    altText : string option,
    pageIndex : int option,
    mcid : int option,
    children : struct_elem list
  }

  type limits = {
    maxObjects : int,
    maxPages : int,
    maxStreamBytes : int,
    maxFilterDepth : int,
    maxRefDepth : int
  }

  type write_options = {
    version : version,
    xref : xref_mode,
    compressStreams : bool,
    deterministicId : bool
  }

  type document

  val defaultLimits : limits
  val defaultWriteOptions : write_options
  val emptyXmp : xmp_info

  val empty : unit -> document
  val parse : Word8Vector.vector -> document
  val parseWithLimits : limits -> Word8Vector.vector -> document
  val write : document -> Word8Vector.vector
  val writeWith : write_options -> document -> Word8Vector.vector
  val writeIncremental : {original : Word8Vector.vector, modified : document} -> Word8Vector.vector

  val version : document -> version
  val store : document -> PdfCos.store
  val withStore : PdfCos.store -> document -> document
  val catalogRef : document -> PdfCos.obj_ref
  val pageCount : document -> int
  val pages : document -> PdfPage.page vector
  val getPage : document * int -> PdfPage.page
  val addBlankPage : document * PdfPage.box -> document * int
  val addFont : document * string * PdfFont.font_handle -> document * string
  val addImage : document * string * Image.t -> document * string
  val addJpeg : document * string * Word8Vector.vector -> document * string
  val addTiffG4 : document * string * Word8Vector.vector -> document * string
  val updatePage : document * int * (PdfPage.page -> PdfPage.page) -> document

  val xmpMetadata : document -> xmp_info option
  val withXmpMetadata : xmp_info -> document -> document
  val withOutputIntents : output_intent list -> document -> document
  val withOutlines : outline_item list -> document -> document
  val withStructTree : struct_elem -> document -> document
  val extractPageText : document * int -> string
  val buildXmpPacket : xmp_info -> Word8Vector.vector
  val parseXmpPacket : Word8Vector.vector -> xmp_info
end

(* PDF structural modification: merging, splitting, reordering, Form XObject
   imposition/stamping, and unreachable-object garbage collection.

   Area: Graphics *)
signature PDF_EDIT =
sig
  datatype layer = Underlay | Overlay

  val merge : Pdf.document list -> Pdf.document
  val extractPages : Pdf.document * int list -> Pdf.document
  val reorderPages : Pdf.document * int list -> Pdf.document
  val rotatePages : Pdf.document * int list * int -> Pdf.document
  val pageToFormXObject : Pdf.document * Pdf.document * int -> Pdf.document * PdfCos.obj_ref
  val stampPage : {
    doc : Pdf.document,
    pageIndex : int,
    layer : layer,
    ops : PdfContent.op_code list
  } -> Pdf.document
  val stampFormXObject : {
    doc : Pdf.document,
    pageIndex : int,
    layer : layer,
    formRef : PdfCos.obj_ref,
    transform : Geom2d.matrix
  } -> Pdf.document
  val gcUnreachable : Pdf.document -> Pdf.document
end

(* Profile-aware static validation for PDF 1.7, PDF 2.0, and PDF/A-4 documents.

   Area: Graphics *)
signature PDF_VALIDATE =
sig
  datatype profile = ProfilePdf1_7 | ProfilePdf2_0 | ProfilePdfA4
  datatype severity = SeverityError | SeverityWarning

  type diagnostic = {
    severity : severity,
    code : string,
    objRef : PdfCos.obj_ref option,
    message : string
  }

  val validate : profile -> Pdf.document -> diagnostic list
  val isValid : profile -> Pdf.document -> bool
end
```

## Decisions

All ten architectural decisions (`D1`–`D10`) were approved by the owner on
2026-12-07.

| Decision | Recommended | Chosen |
|---|---|---|
| D1. Shared stream codecs | A: Non-breakingly extend zero-dependency `lib/compress` with `PackBits`, `Lzw`, `Ccitt`, `Predictor`; keep new libraries to `lib/tiff`, `lib/opentype`, `lib/pdf` | **A (decided 2026-12-07)** |
| D2. `lib/tiff` scope | A: Multi-page TIFF 6.0 + 64-bit BigTIFF, strips & tiles, chunky & planar, `1..32`-bit int & `32/64`-bit float, all photometrics, Associated/Unassociated alpha, ICC+Exif, compressions `1/2/3/4/5/7/8/32773/32946`, structured error on broken Old-JPEG `6` | **A (decided 2026-12-07)** |
| D3. `lib/opentype` scope | A: `.ttf` (`0x00010000` & `'true'`), `.otf` (`'OTTO'` CFF/CFF2), `.ttc`: lossless unknown-table preservation & checksums, read/create/modify metrics + `cmap` + `glyf`/`loca` quadratic & `CFF` cubic outlines (`Geom2d.segment`), `kern`/`GDEF`/`GSUB`/`GPOS`/`fvar`, `OpenTypeSubset`; exclude rasterization/hinting/complex shaping | **A (decided 2026-12-07)** |
| D4. `lib/pdf` versions | A: Read PDF 1.0–2.0 (`xref`, `/XRef`, `/ObjStm`, `/Prev`); write `Pdf2_0` default (XMP via `lib/xml`, embedded subsetted OpenType `/Identity-H` + `/ToUnicode`, PDF/A-4 `OutputIntents` via `lib/icc`, plus `Pdf1_7` option); support both GC rewrite & byte-preserving `writeIncremental` | **A (decided 2026-12-07)** |
| D5. `lib/pdf` API layering | A: Two-layer API (`PdfCos` + `PdfFilter` + bidirectional `PdfContent` AST + `PdfFont`/`PdfImage`/`PdfPage`/`Pdf`/`PdfEdit`/`PdfValidate`), non-exponential ASCII `-` numbers, automatic Adobe CMYK `/Decode` | **A (decided 2026-12-07)** |
| D6. PDF `/Encrypt` & `/Sig` | A: Structured `EncryptedDocument` error on `/Encrypt` and byte-range preservation of `/Sig` via `writeIncremental` (defer password crypto & PKCS#7 signing) | **A (decided 2026-12-07)** |
| D7. Security & bomb caps | A: Pre-allocation caps on TIFF strips/tiles, OpenType composite/CFF-subr recursion, PDF objects/cycles/filter chains, proven under 16 MiB `--heap-limit` | **A (decided 2026-12-07)** |
| D8. Example directories | A: 4 projects split cleanly under `examples/tiff/`, `examples/opentype/`, and `examples/pdf/` (`gate = Ordinary`) | **A (decided 2026-12-07)** |
| D9. SML '97 / `runedoc` | A: Pure 7-bit ASCII, plain 63-bit `int`/`real`, direct `:>` sealing, `Area:` on `signature` comments only, untouched `lib/unicode`/`*.plan`/`libhosts.sml` | **A (decided 2026-12-07)** |
| D10. 4-tier verification | A: Unit + QuickCheck + live differential suites (`LibTIFF 4.5.1`, `fontTools`/`FreeType 2.13`/`HarfBuzz 8.3` on 129 fonts, `MuPDF`/`Poppler`/`Ghostscript 10.02`) + `bin/rune-external {tiffconf,otfconf,pdfconf}` | **A (decided 2026-12-07)** |

## Testing and verification

### Tier 1 — In-tree unit suites (`tests/lib/{compress,tiff,opentype,pdf}/*.sml`)

Always run inside sandboxed `make test-lib` and `make check`:

- `tests/lib/compress/{packbits,lzw,ccitt,predictor}.sml`: TIFF vs. PDF `0x80`
  PackBits semantics, LZW `earlyChange = true | false` width transitions at
  `511/512/1023/1024/2047/2048` + dictionary resets, CCITT 1D/G3/G4 all coding
  modes (`Pass`, `Horizontal`, `V(0)`, `VR(1..3)`, `VL(1..3)`, `FillOrder = 2`,
  `blackIs1`), TIFF Predictor `2`/`3` (float byte-shuffle!) & PNG `10..15`,
  and `OUTPUT-LIMIT` bomb guards.
- `tests/lib/tiff/{ifd,strips_tiles,photometrics,compressions,bigtiff,multipage,security,props}.sml`:
  `'II'`/`'MM'`, BigTIFF `0x002B`, strips & padded tiles, chunky & planar,
  `1..32`-bit int & `32/64`-bit IEEE float, all photometrics (`Gray`, `RGB`,
  `Palette`, `CMYK`, `YCbCr`, `CIELab`/`ICCLab`), Associated vs. Unassociated
  alpha, ICC (`34675`), Exif, Tech Note #2 JPEG (`7`), Old-JPEG `6` rejection,
  multi-page edit, and cyclic/bomb IFDs.
- `tests/lib/opentype/{sfnt_ttc,metrics_cmap,glyf,cff,layout,subset,author,security,props}.sml`:
  `0x00010000`/`'true'`/`'OTTO'`/`'ttcf'`, 32-bit checksum & `0xB1B0AFBA`,
  `cmap` Formats `0/4/6/12/14`, simple & recursive `F2Dot14` composite `glyf`,
  CFF 1.0 & CFF2 Type 2 charstrings (subroutine biases `107/1131/32768`,
  `hintmask`, `flex`), `createTrueType` & `createCff` authoring, `replaceGlyph`,
  `kern` & `GPOS` PairPos Format 1/2, `GSUB` ligatures, `fvar`,
  `OpenTypeSubset`, and composite/subr recursion-bomb rejection.
- `tests/lib/pdf/{cos,xref_objstm,filters,content,fonts,images,document,edit,validate,security,props}.sml`:
  non-exponential real formatting, `#xx` names, UTF-8/UTF-16BE/`PDFDocEncoding`,
  classic `xref`, `/XRef` streams, `/ObjStm`, `/Prev` chains, `writeIncremental`,
  all 7 filters, bidirectional `PdfContent`, subsetted TrueType & CFF `/Type0`
  fonts + `/ToUnicode` surrogate pairs, `/SMask` + `/ICCBased` + `/DCTDecode`
  (Adobe CMYK `/Decode`) + `/CCITTFaxDecode`, XMP `/Metadata`, PDF/A-4
  `/OutputIntents`, `/Outlines`, `/Link`, Tagged PDF, `PdfEdit` merge/split/
  stamp/GC, `PdfValidate`, `/Encrypt` detection, and filter/cycle bombs.

### Tier 2 — QuickCheck property laws (`lib/test/property`)

- **Shared codecs:** `PackBits`, `Lzw` (`earlyChange = true | false`),
  `Ccitt` (`ModifiedHuffman1D`, `Group3_1D`, `Group4`), and `Predictor`
  (`TiffHorizontal`, `TiffFloat`, `Png*`) exact round-trip invertibility on
  random byte vectors and bilevel bitmaps.
- **TIFF:** Exact pixel round-trip across `'II'`/`'MM'`, Classic/BigTIFF,
  Strips/Tiles, Chunky/Planar, and all lossless compressions (`Uncompressed`,
  `PackBits`, `Lzw`, `Deflate`, `CcittGroup4`).
- **OpenType:** `sfnt` table round-trip preserves checksums (`verifyChecksums =
  true`); `createTrueType`/`createCff` → `parse` → `glyphOutline` reproduces
  exact contours & metrics; `OpenTypeSubset` preserves exact outlines and
  advance widths for every retained codepoint.
- **PDF:** `PdfCos.parseSingleObject (PdfCos.serializeObject obj) = obj` (zero
  scientific notation); `PdfContent.parse (PdfContent.serialize ops) = ops`;
  `Pdf.write` / `Pdf.writeIncremental` → `Pdf.parse` preserves page count,
  text (`extractPageText`), and XMP metadata; `PdfEdit.merge [a, b]` has
  `pageCount = pageCount a + pageCount b`.

### Tier 3 — Live differential oracles (already installed on host)

- **`lib/tiff` vs. `LibTIFF 4.5.1` (`libtiff.so.6`), `Pillow 10.2.0`, and `ImageMagick 6.9.12 Q16`:**
  Bidirectional 0-bit pixel parity across strips, tiles, chunky/planar, 1/8/16-bit
  int & 32-bit float, Gray/RGB/Palette/CMYK/Lab, Associated/Unassociated alpha,
  CCITT G3/G4, LZW, PackBits, Deflate, Predictors `2`/`3`, Tech Note #2 JPEG
  (`7`), multi-page TIFFs, and BigTIFF.
- **`lib/opentype` vs. `fontTools`, `FreeType 2.13`, `HarfBuzz 8.3`, and Apache `FontBox 2.0.29`:**
  Parse **all 129 real `.ttf`/`.otf` system fonts under `/usr/share/fonts/`**;
  verify exact `cmap` codepoint→GID parity, exact `hmtx` advance/lsb parity,
  extracted `glyf`/`CFF` outline bounding-box parity against `FreeType 2.13` &
  `fontTools` pens, `GPOS`/`kern` kerning parity against `HarfBuzz`, and verify
  every Rune-authored and Rune-subsetted `.ttf`/`.otf` loads cleanly with zero
  errors in `fontTools.ttLib.TTFont` and `FreeType 2.13`.
- **`lib/pdf` vs. `MuPDF mutool`, `Poppler` (`pdfinfo`/`pdftotext`/`pdffonts`/`pdfimages`/`pdftoppm`), and `Ghostscript 10.02`:**
  Verify every Rune-created, modified, merged, and incrementally updated PDF 1.7
  & PDF 2.0 file passes `mutool info`/`mutool clean -gggg`, `pdfinfo`,
  `pdffonts`, and `gs -dNODISPLAY -dBATCH -dNOPAUSE` with zero errors; verify
  exact Unicode text extraction via `pdftotext` & `mutool draw -F stext`
  matching `Pdf.extractPageText`; verify embedded images via `pdfimages`; and
  verify Rune reads PDFs generated by `Ghostscript`, `MuPDF`, and `Poppler`
  (`pdftocairo`).

### Tier 4 — External conformance corpora (`bin/rune-external`)

Wired into [external-main.sml](../../../tests/runner/external-main.sml),
[tools.sml](../../../tests/runner/tools.sml), and [Makefile](../../../Makefile):

- **`bin/rune-external tiffconf`** (`tests/runner/tiffconf.sml`): Scans an
  external `libtiff` `pics` / conformance directory or self-generates a ~120-file
  positive + negative TIFF 6.0 / BigTIFF corpus verified bidirectionally against
  `LibTIFF 4.5.1` and `ImageMagick Q16`.
- **`bin/rune-external otfconf`** (`tests/runner/otfconf.sml`): Scans an
  external font directory or defaults to all **129 real system `.ttf`/`.otf`
  fonts in `/usr/share/fonts/`** plus Rune-authored `.ttf`/`.otf`/`.ttc` and
  malformed negative fonts, cross-checked against `fontTools` and `FreeType 2.13`.
- **`bin/rune-external pdfconf`** (`tests/runner/pdfconf.sml`): Scans an
  external PDF 1.7/2.0 corpus (e.g. PDF Association / veraPDF / qpdf / `pdf.js`
  test suites) or self-generates a ~100-file PDF 1.7, PDF 2.0, PDF/A-4,
  incremental-update, `/ObjStm`+`/XRef`, subsetted-Unicode-font, and malformed/
  encrypted/bomb negative corpus cross-checked against `MuPDF`, `Poppler`, and
  `Ghostscript 10.02`.

## Example programs

Four standalone projects registered in
[exampleprojects.sml](../../../tests/runner/exampleprojects.sml) with
`gate = Ordinary` for 7-host `cross/examples/*` verification:

1. **`examples/tiff/multipage_archive.{build,sml}`** (`libraries: icc exif image tiff`):
   Builds a 3-page TIFF 6.0 (CCITT G4 bilevel + 16-bit tiled AdobeRGB LZW/Pred2
   with ICC v4.4 + 32-bit IEEE float Deflate/Pred3), inspects headers in $O(1)$,
   modifies Page 2 metadata, and verifies lossless pixel parity.
2. **`examples/opentype/font_inspector_subset.{build,sml}`** (`libraries: geom2d opentype`):
   Authors geometric TrueType (`.ttf`) and CFF (`.otf`) fonts from `Geom2d`
   contours with BMP + astral Unicode `cmap` (Format 4 + 12), extracts outlines
   and exact tight bounding boxes, subsets via `OpenTypeSubset`, and reports
   table checksums and byte savings.
3. **`examples/pdf/typeset_report.{build,sml}`** (`libraries: color geom2d icc image png jpeg tiff opentype pdf`):
   Generates a multi-page PDF 2.0 (`%PDF-2.0`, PDF/A-4 `/OutputIntents`) report
   with subsetted OpenType Unicode fonts (`/Identity-H` + `/ToUnicode`),
   `Geom2d` vector curves & axial gradients, PNG `/SMask` + JPEG `/DCTDecode` +
   TIFF CCITT G4 images, `/Outlines` bookmarks, `/Link` annotations, Tagged PDF
   `/StructTreeRoot`, and XMP `/Metadata`, then validates via `PdfValidate` and
   verifies `Pdf.extractPageText`.
4. **`examples/pdf/merge_stamp_incremental.{build,sml}`** (`libraries: geom2d opentype pdf`):
   Reads PDF 1.7 (classic `xref`) and PDF 2.0 (`/ObjStm` + `/XRef` stream)
   documents, inspects `PdfContent` operators, merges pages (`PdfEdit.merge`),
   stamps a vector Form XObject watermark (`PdfEdit.stampFormXObject`), and
   emits both garbage-collected `/XRef` output and byte-preserving
   `Pdf.writeIncremental`.

## Milestones

### M0: This roadmap (`docs/plans/lib/pdf.md`) — `done 2026-12-07`

- Record critical review (`D1`–`D10`), exact binary/mathematical specifications,
  acyclic library DAG, all 17 SML '97 public signatures, 4-tier testing, 4
  examples, and milestones `M0`–`M14`.
- Verify `bin/rune-test run --tier docs-consistency` passes with 0 broken links.

### M1: `lib/compress` Shared Codecs (`PackBits`, `Lzw`, `Ccitt`, `Predictor`) — `done 2026-12-07`

- **Deliverables:** `lib/compress/{packbits_sig,packbits,lzw_sig,lzw,ccitt_tables,ccitt_sig,ccitt,predictor_sig,predictor}.sml`, updated `lib/compress/library.build` & `README.md`, and `tests/lib/compress/{packbits,lzw,ccitt,predictor}.sml`.
- **Acceptance:** Exact TIFF vs. PDF PackBits `0x80`, LZW `earlyChange`, CCITT
  1D/G3/G4, and Predictor `2`/`3`/`10..15` round-trips, QuickCheck laws, and
  `OUTPUT-LIMIT` bomb caps; all existing `lib/compress` tests remain untouched
  and green.

### M2: `lib/tiff` — Multi-Page TIFF 6.0 & BigTIFF Codec — `done 2026-12-07`

- **Deliverables:** `lib/tiff/{library.build,README.md,tiff_ifd.sml,tiff_sample.sml,tiff_sig.sml,tiff.sml}` and `tests/lib/tiff/*.sml`.
- **Acceptance:** Reads, inspects, writes, and modifies Classic TIFF & BigTIFF
  (strips, tiles, chunky/planar, `1..32`-bit int & `32/64`-bit float, all
  photometrics, Associated/Unassociated alpha, ICC/Exif, all compressions incl.
  Tech Note #2 JPEG `7`); 0-bit pixel diff vs. `LibTIFF 4.5.1`, `Pillow 10.2.0`,
  and `ImageMagick Q16`.

### M3: `lib/opentype` Core (`OpenType`) — `sfnt`/`.ttc`, Checksums, Metrics & `cmap` — `done 2026-12-07`

- **Deliverables:** `lib/opentype/{library.build,README.md,ot_bin.sml,ot_cmap.sml,opentype_sig.sml,opentype.sml}` and `tests/lib/opentype/{sfnt_ttc,metrics_cmap}.sml`.
- **Acceptance:** Parses all 129 system `.ttf`/`.otf` fonts in
  `/usr/share/fonts/` with exact `cmap` & `hmtx` parity against `fontTools` and
  `FreeType 2.13`; lossless raw-table round-trips pass `verifyChecksums = true`.

### M4: `lib/opentype` Outlines (`OpenTypeOutline`) — `glyf`/`loca` & `CFF`/`CFF2` — `done 2026-12-07`

- **Deliverables:** `lib/opentype/{ot_glyf.sml,ot_cff.sml,opentype_outline_sig.sml,opentype_outline.sml}` and `tests/lib/opentype/{glyf,cff,author}.sml`.
- **Acceptance:** Extracts exact `Geom2d.segment list list` contours & bounding
  boxes for both TrueType (`glyf` simple + recursive `F2Dot14` composite) and
  CFF/CFF2 Type 2 charstrings matching `FreeType 2.13` / `fontTools`;
  `createTrueType`, `createCff`, and `replaceGlyph` emit fonts accepted cleanly
  by `fontTools` and `FreeType 2.13`.

### M5: `lib/opentype` Layout & Subsetting (`OpenTypeLayout`, `OpenTypeSubset`) — `done 2026-12-07`

- **Deliverables:** `lib/opentype/{opentype_layout_sig.sml,opentype_layout.sml,opentype_subset_sig.sml,opentype_subset.sml}` and `tests/lib/opentype/{layout,subset,security,props,diff_oracles}.sml`.
- **Acceptance:** `kern` & `GPOS` PairPos Format 1/2 kerning matches `HarfBuzz`
  & `fontTools`; `OpenTypeSubset` produces compact `.ttf`/`.otf` subsets
  preserving exact outlines and metrics across `fontTools` and `FreeType 2.13`.

### M6: `lib/pdf` COS Store & Stream Filters (`PdfCos`, `PdfFilter`) — `done 2026-12-07`

- **Deliverables:** `lib/pdf/{library.build,README.md,pdf_lex.sml,pdf_xref.sml,pdf_cos_sig.sml,pdf_cos.sml,pdf_filter_sig.sml,pdf_filter.sml}` and `tests/lib/pdf/{cos,xref_objstm,filters}.sml`.
- **Acceptance:** Parses and writes classic `xref`, `/XRef` streams, `/ObjStm`,
  `/Prev` chains, `writeIncremental`, non-exponential reals, UTF-8/UTF-16BE/
  `PDFDocEncoding`, and all 7 stream filters with bomb caps.

### M7: `lib/pdf` Bidirectional Content Streams (`PdfContent`) — `done 2026-12-07`

- **Deliverables:** `lib/pdf/{pdf_content_sig.sml,pdf_content.sml}` and `tests/lib/pdf/content.sml`.
- **Acceptance:** Lossless parse/serialize round-trip on all graphics, curve/
  arc (`Geom2d`), color, gradient, text, XObject, inline-image, and Marked
  Content operators.

### M8: `lib/pdf` Fonts & Images (`PdfFont`, `PdfImage`) — `done 2026-12-07`

- **Deliverables:** `lib/pdf/{pdf_cmap.sml,pdf_font_sig.sml,pdf_font.sml,pdf_image_sig.sml,pdf_image.sml}` and `tests/lib/pdf/{fonts,images}.sml`.
- **Acceptance:** Embedded subsetted TrueType & CFF `/Type0` fonts extract
  exact Unicode (including astral surrogate pairs) via `pdftotext` & `mutool`;
  `PdfImage` embeds alpha `/SMask`, `/ICCBased`, raw JPEG `/DCTDecode` (incl.
  Adobe CMYK `/Decode`), and CCITT G4 TIFF `/CCITTFaxDecode` cleanly.

### M9: `lib/pdf` High-Level Document & Pages (`PdfPage`, `Pdf`) — `done 2026-12-07`

- **Deliverables:** `lib/pdf/{pdf_xmp.sml,pdf_page_sig.sml,pdf_page.sml,pdf_sig.sml,pdf.sml}` and `tests/lib/pdf/document.sml`.
- **Acceptance:** Emits spec-compliant `%PDF-1.7` & `%PDF-2.0` documents with
  XMP `/Metadata` (`lib/xml`), PDF/A-4 `/OutputIntents` (`lib/icc`), `/Outlines`,
  `/Link`, and Tagged PDF `/StructTreeRoot`; `extractPageText` matches
  `pdftotext` across multi-page Unicode documents.

### M10: `lib/pdf` Editing & Static Validation (`PdfEdit`, `PdfValidate`) — `done 2026-12-07`

- **Deliverables:** `lib/pdf/{pdf_edit_sig.sml,pdf_edit.sml,pdf_validate_sig.sml,pdf_validate.sml}` and `tests/lib/pdf/{edit,validate,security,props,diff_oracles}.sml`.
- **Acceptance:** `merge`, `extractPages`, `reorderPages`, `rotatePages`,
  `pageToFormXObject`, `stampPage`, `stampFormXObject`, `gcUnreachable`, and
  `PdfValidate` (`ProfilePdf1_7`/`ProfilePdf2_0`/`ProfilePdfA4`) pass live
  `MuPDF`, `Poppler`, and `Ghostscript 10.02` differential checks.

### M11: Conformance Runners (`bin/rune-external`) & Live Differential Suites — `done 2026-12-07`

- **Deliverables:** `tests/runner/{tiffconf,otfconf,pdfconf}.sml` and wiring in
  [external-main.sml](../../../tests/runner/external-main.sml),
  [tools.sml](../../../tests/runner/tools.sml), and [Makefile](../../../Makefile).
- **Acceptance:** `bin/rune-external tiffconf`, `otfconf`, and `pdfconf` pass
  100% with 0 failures against `LibTIFF 4.5.1`, `fontTools`/`FreeType 2.13`
  (129 system fonts), and `MuPDF`/`Poppler`/`Ghostscript 10.02`.

### M12: Standalone Example Projects (`examples/{tiff,opentype,pdf}/`) — `done 2026-12-07`

- **Deliverables:** `examples/tiff/multipage_archive.{build,sml}`,
  `examples/opentype/font_inspector_subset.{build,sml}`,
  `examples/pdf/{typeset_report,merge_stamp_incremental}.{build,sml}`, and
  registration in [exampleprojects.sml](../../../tests/runner/exampleprojects.sml).
- **Acceptance:** All 4 examples execute deterministically and pass 7-host
  `cross/examples/{tiff,opentype,pdf}/*` with byte-for-byte identical `.rbc`.

### M13: Performance Benchmarks & 16 MiB Capped-Heap Bomb Proof — `done 2026-12-07`

- **Deliverables:** `tests/lib/pdf/bench.sml` (`-O2 --count` measurements for
  multi-page TIFF, 129-font OpenType parsing/subsetting, and 100-page PDF 2.0
  generation/parsing) and `tests/runner/pdf-bomb-bound.sml` (`pdf/@bomb-bound`
  proving 16 MiB hard-capped rejection of TIFF strip/tile bombs, OpenType
  composite/CFF-subr recursion bombs, and PDF `/FlateDecode`/`/LZWDecode`/
  circular-`/Pages` bombs).

### M14: Full `runedoc` Pages, Install Verification & Final Verification Gates — `done 2026-12-07`

- **Deliverables:** Generated `docs/lib/{compress,tiff,opentype,pdf}/` and
  refreshed `docs/lib/README.md`.
- **Acceptance:** `make docs`, `docs-consistency` (`11/11`), `test-lib`,
  7-host `cross/examples/*`, and `test-install` (`8/8`) all pass cleanly.

## Outcome

All fourteen milestones (`M1`–`M14`) were implemented in pure 7-bit ASCII
Standard ML '97 without modifying `lib/unicode`, any compiler build plan
(`*.plan`), or [libhosts.sml](../../../tests/runner/libhosts.sml).

### Libraries, documentation, and example projects

- **`lib/compress` extension** (9 new source files:
  [packbits_sig.sml](../../../lib/compress/packbits_sig.sml),
  [packbits.sml](../../../lib/compress/packbits.sml),
  [lzw_sig.sml](../../../lib/compress/lzw_sig.sml),
  [lzw.sml](../../../lib/compress/lzw.sml),
  [ccitt_sig.sml](../../../lib/compress/ccitt_sig.sml),
  [ccitt.sml](../../../lib/compress/ccitt.sml),
  [predictor_sig.sml](../../../lib/compress/predictor_sig.sml),
  [predictor.sml](../../../lib/compress/predictor.sml), plus internal
  `ccitt_tables.sml`, updated
  [library.build](../../../lib/compress/library.build) and
  [README.md](../../../lib/compress/README.md)):
  43 generated `runedoc` pages under `docs/lib/compress/`; 9 test suites under
  `tests/lib/compress/` (46/46 tests, 600+ QuickCheck cases, 26/26 doc
  examples, and bidirectional `LibTIFF 4.5.1` parity on PackBits, LZW,
  CCITT 1D/G3/G4/`FillOrder = 2`, and Predictors `2` and `3`).
- **`lib/tiff`** (6 source/doc files:
  [README.md](../../../lib/tiff/README.md),
  [library.build](../../../lib/tiff/library.build),
  [tiff_sig.sml](../../../lib/tiff/tiff_sig.sml),
  [tiff.sml](../../../lib/tiff/tiff.sml), plus internal `tiff_ifd.sml` and
  `tiff_sample.sml`):
  23 generated `runedoc` pages under `docs/lib/tiff/`; 9 test suites under
  `tests/lib/tiff/` (29/29 tests, 220 QuickCheck cases, 6/6 doc examples, and
  bidirectional **0-bit pixel parity** against `LibTIFF 4.5.1`
  (`libtiff.so.6`), `Pillow 10.2.0`, and `ImageMagick 6.9.12 Q16` across
  Classic TIFF & 64-bit BigTIFF, `'II'`/`'MM'`, strips & odd-boundary tiles,
  chunky & planar, `1..32`-bit integer & `32/64`-bit IEEE float, all
  photometrics, Associated/Unassociated alpha, ICC/Exif, all compressions
  including Adobe Tech Note #2 JPEG `7`, and Predictors `2`/`3`).
- **`lib/opentype`** (14 source/doc files:
  [README.md](../../../lib/opentype/README.md),
  [library.build](../../../lib/opentype/library.build),
  [opentype_sig.sml](../../../lib/opentype/opentype_sig.sml),
  [opentype.sml](../../../lib/opentype/opentype.sml),
  [opentype_outline_sig.sml](../../../lib/opentype/opentype_outline_sig.sml),
  [opentype_outline.sml](../../../lib/opentype/opentype_outline.sml),
  [opentype_layout_sig.sml](../../../lib/opentype/opentype_layout_sig.sml),
  [opentype_layout.sml](../../../lib/opentype/opentype_layout.sml),
  [opentype_subset_sig.sml](../../../lib/opentype/opentype_subset_sig.sml),
  [opentype_subset.sml](../../../lib/opentype/opentype_subset.sml), plus
  internal `ot_bin.sml`, `ot_cmap.sml`, `ot_glyf.sml`, `ot_cff.sml`):
  35 generated `runedoc` pages under `docs/lib/opentype/`; 10 test suites under
  `tests/lib/opentype/` (25/25 tests, 230 QuickCheck cases, 8/8 doc examples,
  and live differential verification across **129/129** real system
  `.ttf`/`.otf` fonts in `/usr/share/fonts/` against `fontTools 4.46.0`,
  `FreeType 2.13`, and `HarfBuzz`: 1,935/1,935 `cmap`, 764/764 `hmtx`,
  764/764 outline bboxes, 636/636 `HarfBuzz` kerning pairs, 36/36 `fvar` axes,
  and 100% clean `fontTools`/`FreeType` validation of authored and subsetted
  `.ttf`/`.otf`/`.ttc` files).
- **`lib/pdf`** (24 source/doc files:
  [README.md](../../../lib/pdf/README.md),
  [library.build](../../../lib/pdf/library.build),
  [pdf_cos_sig.sml](../../../lib/pdf/pdf_cos_sig.sml),
  [pdf_cos.sml](../../../lib/pdf/pdf_cos.sml),
  [pdf_filter_sig.sml](../../../lib/pdf/pdf_filter_sig.sml),
  [pdf_filter.sml](../../../lib/pdf/pdf_filter.sml),
  [pdf_content_sig.sml](../../../lib/pdf/pdf_content_sig.sml),
  [pdf_content.sml](../../../lib/pdf/pdf_content.sml),
  [pdf_font_sig.sml](../../../lib/pdf/pdf_font_sig.sml),
  [pdf_font.sml](../../../lib/pdf/pdf_font.sml),
  [pdf_image_sig.sml](../../../lib/pdf/pdf_image_sig.sml),
  [pdf_image.sml](../../../lib/pdf/pdf_image.sml),
  [pdf_page_sig.sml](../../../lib/pdf/pdf_page_sig.sml),
  [pdf_page.sml](../../../lib/pdf/pdf_page.sml),
  [pdf_sig.sml](../../../lib/pdf/pdf_sig.sml),
  [pdf.sml](../../../lib/pdf/pdf.sml),
  [pdf_edit_sig.sml](../../../lib/pdf/pdf_edit_sig.sml),
  [pdf_edit.sml](../../../lib/pdf/pdf_edit.sml),
  [pdf_validate_sig.sml](../../../lib/pdf/pdf_validate_sig.sml),
  [pdf_validate.sml](../../../lib/pdf/pdf_validate.sml), plus internal
  `pdf_lex.sml`, `pdf_xref.sml`, `pdf_cmap.sml`, `pdf_xmp.sml`):
  48 generated `runedoc` pages under `docs/lib/pdf/`; 13 test suites under
  `tests/lib/pdf/` (60/60 tests including `bench.sml`, 33/33 doc examples, and
  bidirectional differential verification against `MuPDF mutool`, `Poppler`
  `pdfinfo`/`pdffonts`/`pdfimages`/`pdftotext`/`pdftocairo`, and
  `Ghostscript 10.02` with exact Unicode extraction parity across ASCII,
  accented Latin, Greek, Cyrillic, Euro, and astral `U+1F600` surrogate pairs).
- **Four standalone example projects** (registered in
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml) with
  `gate = Ordinary`):
  [multipage_archive.sml](../../../examples/tiff/multipage_archive.sml),
  [font_inspector_subset.sml](../../../examples/opentype/font_inspector_subset.sml),
  [typeset_report.sml](../../../examples/pdf/typeset_report.sml), and
  [merge_stamp_incremental.sml](../../../examples/pdf/merge_stamp_incremental.sml).

### External conformance runners (`M11`)

Wired into `bin/rune-external` ([external-main.sml](../../../tests/runner/external-main.sml),
[Makefile](../../../Makefile)):

- `bin/rune-external tiffconf` ([tiffconf.sml](../../../tests/runner/tiffconf.sml)):
  **`PASS tiffconf: 119 pass, 0 fail, 0 skipped (119 total)`** (52 Rune + 43
  external `LibTIFF 4.5.1`/`Pillow 10.2.0`/`ImageMagick Q16` positives + 24
  malformed/cyclic/Old-JPEG-6/bomb negatives).
- `bin/rune-external otfconf` ([otfconf.sml](../../../tests/runner/otfconf.sml)):
  **`PASS otfconf: 173 pass, 0 fail, 0 skipped (173 total)`** (all 129 real
  system `.ttf`/`.otf` fonts in `/usr/share/fonts/` + 26 Rune-authored &
  subsetted `.ttf`/`.otf`/`.ttc` fonts + 18 malformed/recursion-bomb negatives
  cross-checked against `fontTools` and `FreeType 2.13`).
- `bin/rune-external pdfconf` ([pdfconf.sml](../../../tests/runner/pdfconf.sml)):
  **`PASS pdfconf: 100 pass, 0 fail, 0 skipped (100 total)`** (80 positive
  PDF 1.7, PDF 2.0, PDF/A-4, `/XRef`+`/ObjStm`, incremental, Unicode-font,
  image, editing, and Ghostscript/MuPDF/Poppler round-trip files + 20
  malformed/cyclic/encrypted/bomb negatives cross-checked against `MuPDF`,
  `Poppler`, and `Ghostscript 10.02`).

### Performance benchmarks and 16 MiB capped-heap bomb proof (`M13`)

Measured under `-O2` on `bin/runevm --count` (`tests/lib/pdf/bench.sml --bench`):

| Workload | Scope | Elapsed | Throughput | Output / Details |
|---|---|---|---|---|
| `TIFF encode Rgb8 LZW+Pred2` | 1024×1024 | `578.4 ms` | `1.81 MP/s` | `532,620 B` |
| `TIFF decode Rgb8 LZW+Pred2` | 1024×1024 | `543.6 ms` | `1.93 MP/s` | lossless |
| `TIFF encode Bilevel CCITT Group 4` | 1024×1024 | `146.3 ms` | `7.17 MP/s` | `30,036 B` |
| `TIFF decode Bilevel CCITT Group 4` | 1024×1024 | `134.7 ms` | `7.78 MP/s` | lossless |
| `TIFF encode Float32x4 Deflate+Pred3` | 512×512 | `504.9 ms` | `0.52 MP/s` | `54,588 B` |
| `TIFF decode Float32x4 Deflate+Pred3` | 512×512 | `400.0 ms` | `0.66 MP/s` | lossless |
| `TIFF encodeDocument / decodeDocument` | 3p mixed | `1229.5` / `1016.1 ms` | `1.92` / `2.32 MP/s` | `617,228 B`, 3 pages verified |
| `OpenType parse+metrics+cmap` | 129 system fonts | `190.3 ms` | `677.8 fonts/s` | `47.5 MiB`, 301,937 glyphs, 250,702 cmap |
| `OpenTypeSubset TrueType (DejaVuSans.ttf)` | `6253 -> 117 g` | `14.0 ms` | `52,974.9 KiB/s` | `759,720 -> 25,512 B` (96.6% smaller) |
| `OpenTypeSubset CFF (NimbusSans-Regular.otf)` | `855 -> 114 g` | `31.8 ms` | `2,528.8 KiB/s` | `82,264 -> 10,912 B` (86.7% smaller) |
| `PDF 2.0 generate+write (/XRef+/ObjStm)` | 100 pages | `269.2 ms` | `371.5 pg/s` | `84,458 B` (subset font + vectors) |
| `PDF 2.0 Pdf.parse` | 100 pages | `43.8 ms` | `2,285.5 pg/s` | 100 pages |
| `PDF 2.0 Pdf.extractPageText` | 100 pages | `73.4 ms` | `1,362.6 pg/s` | `23,421` UTF-8 bytes extracted |

- **16 MiB capped-heap bomb proof (`lib/pdf/@bomb-bound`,
  [pdf-bomb-bound.sml](../../../tests/runner/pdf-bomb-bound.sml)):**
  Under `bin/runevm --heap-size 16777216 --heap-limit 16777216`, rejected all 6
  malicious payloads (TIFF `65535×65535` gigapixel Classic/BigTIFF IFD bomb,
  TIFF 64 MiB zero-ZLIB strip decompression bomb, OpenType deep/cyclic
  composite `glyf` recursion bomb `> 32`, OpenType CFF Type 2 `callsubr`
  infinite-recursion bomb `> 64`, PDF 64 MiB `/FlateDecode` stream + 12-stage
  filter-chain bomb, and PDF circular `/Pages` `/Kids` + circular `/Prev` xref
  bomb) cleanly with structured errors in `0.235 s` (`78,928,591` instructions,
  `10,661,736` bytes allocated, 0 OOM).

### Repository verification gates (`M14`)

- **Pure 7-bit ASCII:** 0 non-ASCII bytes across all 119 created/modified `.sml`,
  `.build`, and `lib/*/README.md` files.
- **Documentation & consistency:** `make docs` wrote 149 files across
  `docs/lib/{compress,tiff,opentype,pdf}/` and refreshed `docs/lib/README.md`;
  `make check-docs-generated` (`basis-check: OK`, `lint-docs: OK`, all docs up
  to date) and `bin/rune-test run --tier docs-consistency` (`11/11 PASS`) both
  passed cleanly.
- **Library suite:** `bin/rune-test run --tier test-lib` passed
  (**`336/336 PASS`**, 0 failures — including all `compress`, `tiff`,
  `opentype`, `pdf`, `pdf/@bomb-bound`, `@check`, and `@examples` jobs).
- **7-host cross-compiler & position agreement:**
  `bin/rune-test run 'cross/examples/tiff/*' 'cross/examples/opentype/*' 'cross/examples/pdf/*' 'positions/examples/tiff/*' 'positions/examples/opentype/*' 'positions/examples/pdf/*' 'cross/example-projects'`
  passed (**`13/13 PASS`**, all 7 Rune bootstrap compilers emitting
  byte-for-byte identical `.rbc` bytecode across all 4 new example projects).
- **Install suite:** `bin/rune-test run --tier test-install` passed
  (**`8/8 PASS`** across `mlton`, `rbc`, and `smlnj-legacy`).

## References

### Primary Specifications

- **Adobe TIFF Revision 6.0**: https://www.itu.int/itudoc/itu-t/com16/tiff-fx/docs/tiff6.pdf
- **ISO 32000-2:2020 (PDF 2.0, Sponsored Edition)**: https://pdfa.org/resource/iso-32000-2/ (local reference `/mnt/h/Rune/pdf/ISO_32000-2_sponsored_EC3.pdf`)
- **Microsoft OpenType Specification (v1.9.1 / ISO/IEC 14496-22)**: https://learn.microsoft.com/en-us/typography/opentype/spec/
- **Apple TrueType Reference Manual**: https://developer.apple.com/fonts/TrueType-Reference-Manual/

### Companion Specifications

- **Adobe TIFF Technical Note #2** (JPEG-in-TIFF, `Compression = 7`) & **Technical Note #3** (Floating-Point Predictor `3`).
- **BigTIFF Specification** (`0x002B`, 64-bit offsets and `LONG8`/`IFD8`).
- **Adobe Technical Notes #5176** (Compact Font Format `CFF ` 1.0), **#5177** (Type 2 Charstring Format), and **#5411** (ToUnicode Mapping File Tutorial).
- **ISO 19005-4** (PDF/A-4), **ISO 15930-9** (PDF/X-6), **ISO 16684-1** (XMP).
- **ITU-T Recommendations T.4 & T.6** (Group 3 & Group 4 facsimile coding).

### Conformance Corpora, Literature & Reference Implementations

- **`LibTIFF 4.5.1` (`libtiff`)** & `libtiff-pics` test images.
- **Python `fontTools` (`ttLib`, `subset`)**, **`FreeType 2.13`**, **`HarfBuzz 8.3` (`hb-subset`)**, and **Apache `FontBox 2.0.29`**.
- **MuPDF (`mutool`)**, **Poppler**, **Ghostscript 10.02**, **`qpdf`**, **veraPDF**, **John Whitington's OCaml `camlpdf`/`cpdf`**, and **Rust `lopdf`/`pdf-writer`/`krilla`/`ttf-parser`**.

### Related Rune documents

- [xml.md](xml.md) (XML Part 1: `lib/encoding`, `lib/uri`, `lib/entities`, `lib/xml`)
- [xml-part2.md](xml-part2.md) (XML Part 2: `lib/regex`, `lib/xlink`, `lib/xinclude`, `lib/xdm`, `lib/xpath`, `lib/xsd`, `lib/xquery`, `lib/xslt`, `lib/xproc`)
- [svg.md](svg.md) (SVG 1.1 & SVG 2: `lib/compress`, `lib/color`, `lib/geom2d`, `lib/css`, `lib/svg`)
- [image.md](image.md) (Raster Images: `lib/icc`, `lib/exif`, `lib/image`, `lib/png`, `lib/jpeg`)
- [architecture.md](../../architecture.md), [build.md](../../build.md), [building.md](../../building.md), [doc-comments.md](../../doc-comments.md), [testing.md](../../testing.md)
- [utf8.md](../utf8.md), [quickcheck.md](../quickcheck.md), [unit-testing.md](../unit-testing.md), [unit-testing-part2.md](../unit-testing-part2.md)
