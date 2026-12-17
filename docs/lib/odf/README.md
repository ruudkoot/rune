# OpenDocument Format

Pure Standard ML '97 implementation of OASIS OpenDocument Format 1.2, 1.3
(ISO/IEC 26300:2025), and 1.4 across all four normative parts: Packages
(ZIP with byte-offset-30 `mimetype`, `META-INF/manifest.xml`, embedded
subdocuments, bidirectional Flat XML `.fodt`/`.fods`/`.fodp`/`.fodg`,
per-entry Blowfish-CFB / AES-256-CBC W3C-pad / ODF 1.4 AES-256-GCM + RFC 9106
Argon2id encryption, XMLDSig + ETSI XAdES-BES over `lib/xmldsig`, and
`manifest.rdf` metadata), Schema (styles cascade, `number:*` data styles,
MathML \<-\> `lib/font` `FontMath`, Charts, Drawings over `lib/svg`/`lib/geom2d`/
`lib/geom3d`, Text `.odt`, Spreadsheets `.ods` \+ \$O(1)\$-memory [`OdfOdsStream`](str/OdfOdsStream.md),
and Presentations/Drawings `.odp`/`.odg`), Part 4 OpenFormula (`of:=...`)
evaluation, preservation-first lossless surgical editing, and three-tier
validation including direct pure-SML OASIS RELAX NG validation via
`lib/relaxng`.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md) &middot; index: [a](index/a.md) [b](index/b.md) [c](index/c.md) [d](index/d.md) [e](index/e.md) [f](index/f.md) [g](index/g.md) [h](index/h.md) [i](index/i.md) [k](index/k.md) [l](index/l.md) [m](index/m.md) [n](index/n.md) [o](index/o.md) [p](index/p.md) [r](index/r.md) [s](index/s.md) [t](index/t.md) [u](index/u.md) [v](index/v.md) [w](index/w.md) [x](index/x.md) [z](index/z.md)

## Data formats

| Signature |  |
| --- | --- |
| [`ODF`](sig/ODF.md) | Unified OASIS OpenDocument Format (`lib/odf`) convenience facade: auto-detection, summary inspection, plain-text extraction across `.odt`/ `.ods`/`.odp`/`.odg` and Flat XML `.fodt`/`.fods`/`.fodp`/`.fodg`, Flat XML conversion, and `Pretty.doc` rendering. |
| [`ODF_CHART`](sig/ODF_CHART.md) | OASIS ODF Part 3 section 11 Charts (`<office:chart>` / `.odc` / `Object N/`). |
| [`ODF_CRYPTO`](sig/ODF_CRYPTO.md) | OASIS ODF Part 2 sections 3.4 and 4.8 per-entry package encryption across all three ODF cryptographic eras: Blowfish-CFB-64 + PBKDF2-SHA1, AES-256-CBC (W3C pad) + PBKDF2-SHA1/SHA256, and ODF 1.3/1.4 AES-256-GCM + RFC 9106 Argon2id. |
| [`ODF_DATA_STYLE`](sig/ODF_DATA_STYLE.md) | ODF Part 3 section 16.29 `number:*` Data Style Compiler and Formatter (numbers, currency, percentages, dates, times, booleans, and text). |
| [`ODF_DRAW`](sig/ODF_DRAW.md) | OASIS ODF Part 3 section 10 Drawing Shapes and 3D Scenes (`draw:*`, `dr3d:*`), bridging `svg:d` to `lib/svg` `SvgPath` / `lib/geom2d`, `dr3d:scene` to `lib/geom3d`, and raster images to `lib/png`/`lib/jpeg`/`lib/tiff`. |
| [`ODF_FORMULA`](sig/ODF_FORMULA.md) | OASIS ODF Part 4 Recalculated Formula (OpenFormula `of:=...`) lexer, parser, AST, serializer, relative address shifter, Excel A1 syntax converter, and pure-SML evaluator with configurable `<table:null-date>`. |
| [`ODF_MATH`](sig/ODF_MATH.md) | W3C MathML 2.0/3.0 Presentation Markup embedded in ODF (`Object N/content.xml` or `.odf`) bridged bidirectionally to `lib/font` `FontMath.math_ast` and LaTeX. |
| [`ODF_META`](sig/ODF_META.md) | ODF Part 3 section 4 Metadata (meta.xml), settings.xml config helpers, and Part 2 section 3.6 manifest.rdf / RDFa metadata codecs. |
| [`ODF_NS`](sig/ODF_NS.md) | OASIS OpenDocument 1.0/1.1/1.2/1.3/1.4 namespace, MIME media-type, version, and foreign-extension (`loext:`, `calcext:`) registry. |
| [`ODF_ODP`](sig/ODF_ODP.md) | OASIS ODF Part 3 Presentations (`.odp`, `.otp`, `.fodp`) and Drawings (`.odg`, `.otg`, `.fodg`): `<draw:page>` reader, Master Pages, vector shapes via [`OdfDraw`](str/OdfDraw.md)/`lib/svg`, speaker notes, SMIL transitions, RELAX-NG-valid creation, and lossless surgical editor. |
| [`ODF_ODS`](sig/ODF_ODS.md) | OASIS ODF Part 3 Spreadsheets (`.ods`, `.ots`, `.fods`): all 8 `office:value-type`s, bounded repetition defense, `<table:null-date>`, named expressions, OpenFormula evaluation with cycle detection, RELAX-NG-valid creation, and lossless surgical updating with automatic `table:number-rows-repeated` / `table:number-columns-repeated` splitting. |
| [`ODF_ODS_STREAM`](sig/ODF_ODS_STREAM.md) | Constant-memory (\$O(1)\$) streaming `.ods` spreadsheet reader and writer. |
| [`ODF_ODT`](sig/ODF_ODT.md) | OASIS ODF Part 3 Text Documents (`.odt`, `.ott`, `.fodt`, `.odm`): exact section 6.1.2 `<text:s>`/`<text:tab/>`/`<text:line-break/>` whitespace codec, rich block reader, RELAX-NG-valid creator, and preservation-first lossless surgical editor over [`OdfPackage.editor`](sig/ODF_PACKAGE.md#type-editor). |
| [`ODF_PACKAGE`](sig/ODF_PACKAGE.md) | OASIS ODF Part 2 Package container: ZIP (`mimetype` at byte offset 30), `META-INF/manifest.xml`, per-entry encryption, embedded subdocuments (`Object N/`), XMLDSig/XAdES, bidirectional Flat XML ODF, and lossless surgical editor over `ZipEditor`. |
| [`ODF_SIG`](sig/ODF_SIG.md) | OASIS ODF Part 2 sections 3.5 and 5 Digital Signatures (`META-INF/documentsignatures.xml` and `META-INF/macrosignatures.xml`) with ETSI XAdES-BES over `lib/xmldsig`. |
| [`ODF_STYLE`](sig/ODF_STYLE.md) | ODF Part 3 sections 16-20 Style Registry, Inheritance Cascade (`default-style -> parent-style -> automatic-style`), Master Pages, Page Layouts, List Styles, and Font Face Declarations. |
| [`ODF_UNIT`](sig/ODF_UNIT.md) | Exact CSS/XSL-FO length, angle, percentage, ISO 8601 duration, and `lib/color` codecs for OpenDocument properties. |
| [`ODF_VALIDATE`](sig/ODF_VALIDATE.md) | Three-tier OASIS ODF validator: \- Tier 1: Package (`mimetype` offset 30, `META-INF/manifest.xml`, encryption, XMLDSig/XAdES) \- Tier 2: Semantic &amp; security audit (external `xlink:href` links, StarBasic/Python macros, event listeners) \- Tier 3: Direct pure-SML OASIS ODF RELAX NG schema validation via `lib/relaxng` (`RelaxNg.schema`) |

---

<sub>Generated by runedoc; do not edit.</sub>
