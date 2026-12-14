# PDF 1.7 and PDF 2.0

<!-- Area: Graphics -->

Pure Standard ML Portable Document Format (ISO 32000-2:2020) reader, author,
structural editor, and PDF/A-4 validator.

`PdfCos` implements the PDF Carousel Object System (COS) object model, cycle-safe
indirect object store, non-exponential ASCII real formatting, `#XX`-escaped names,
literal and hexadecimal strings, and UTF-8 / UTF-16BE / `PDFDocEncoding` text
string codecs. `PdfFilter` decodes and encodes bounded PDF stream filter
pipelines (`FlateDecode`, `LZWDecode`, `ASCIIHexDecode`, `ASCII85Decode`,
`RunLengthDecode`, `CCITTFaxDecode`, and `DCTDecode`) with predictor support and
decompression-bomb limits. `PdfContent` provides a bidirectional parser and
serializer for PDF page and Form XObject graphics content streams, including
inline images (`BI`/`ID`/`EI`), `Geom2d` curve and arc conversion, and `Color`
operators.

`PdfFont` embeds Standard 14 Type 1 fonts and subsetted Unicode OpenType
TrueType (`/CIDFontType2` + `/FontFile2`) and CFF (`/CIDFontType0` +
`/FontFile3` `/OpenType`) fonts with `/Identity-H`, OpenType kerning, and Adobe
Tech Note #5411 `/ToUnicode` CMaps (including UTF-16BE surrogate pairs).
`PdfImage` embeds and extracts color-managed images with `/SMask` alpha
separation, `/ICCBased` color profiles, zero-recompression JPEG `/DCTDecode`
(including Adobe inverted CMYK `/Decode`), and zero-recompression bilevel TIFF
CCITT Group 4 `/CCITTFaxDecode`. `PdfPage` and `Pdf` provide high-level PDF 1.7
and PDF 2.0 document reading and authoring with classic `xref`, `/XRef` streams,
`/ObjStm`, exact-prefix incremental updates, XMP `/Metadata` over `lib/xml`,
`/OutputIntents`, `/Outlines`, `/Link` annotations, Tagged PDF `/StructTreeRoot`,
and Unicode text extraction. `PdfEdit` implements collision-free document
merging, page extraction, reordering, rotation, Form XObject imposition and
stamping, and unreachable-object garbage collection. `PdfValidate` checks
conformance against PDF 1.7, PDF 2.0, and PDF/A-4 profiles.
