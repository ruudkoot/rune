(* PDF Standard 14 and subsetted OpenType Unicode /Type0 CIDFont embedding with
   /Identity-H and Adobe /ToUnicode CMap generation.

   Supports the 14 standard PDF Type 1 fonts (with WinAnsi encoding and built-in
   AFM advance widths) and full Unicode OpenType TrueType (`/CIDFontType2` +
   `/FontFile2`) and CFF/CFF2 (`/CIDFontType0` + `/FontFile3` `/OpenType`) font
   embedding with automatic glyph subsetting, kerning, and Adobe Tech Note #5411
   `/ToUnicode` CMap generation (including UTF-16BE surrogate pairs for astral
   code points).

   Area: Graphics *)
signature PDF_FONT =
sig
  (* ---- Types ---- *)

  (* The 14 standard PDF built-in Type 1 font faces (ISO 32000-2 section 9.6.2.2). *)
  datatype standard14 =
      Courier            (* Courier regular monospace. *)
    | CourierBold        (* Courier bold monospace. *)
    | CourierOblique     (* Courier oblique monospace. *)
    | CourierBoldOblique (* Courier bold oblique monospace. *)
    | Helvetica          (* Helvetica regular sans-serif. *)
    | HelveticaBold      (* Helvetica bold sans-serif. *)
    | HelveticaOblique   (* Helvetica oblique sans-serif. *)
    | HelveticaBoldOblique (* Helvetica bold oblique sans-serif. *)
    | TimesRoman         (* Times Roman regular serif. *)
    | TimesBold          (* Times bold serif. *)
    | TimesItalic        (* Times italic serif. *)
    | TimesBoldItalic    (* Times bold italic serif. *)
    | Symbol             (* Adobe Symbol Greek and mathematical font. *)
    | ZapfDingbats       (* ITC Zapf Dingbats ornamental symbol font. *)

  (* An opaque handle to a PDF font (Standard 14 or OpenType face) that tracks used glyphs for subsetting. *)
  type font_handle

  (* ---- Font constructors, encoding, and measurement ---- *)

  (* `standard14Font f` creates a font handle for Standard 14 font `f`.

     Example: `Word8Vector.length (encodeUtf8 (standard14Font Helvetica, "PDF")) = 3` *)
  val standard14Font : standard14 -> font_handle

  (* `fromOpenType ot` creates a Unicode `/Type0` font handle backed by OpenType face `ot`.

     Glyphs encoded through `encodeUtf8` and `encodeKerningUtf8` are recorded on the
     handle so `embedIntoStore` emits a minimal subsetted font stream. *)
  val fromOpenType : OpenType.font -> font_handle

  (* `encodeUtf8 (fh, text)` encodes UTF-8 `text` as raw PDF string bytes for `fh`.

     Emits WinAnsi / font-specific single-byte codes for Standard 14 fonts and
     big-endian 2-byte glyph IDs (`/Identity-H`) for OpenType fonts while recording
     used `(gid, codepoint)` mappings on `fh`. *)
  val encodeUtf8 : font_handle * string -> Word8Vector.vector

  (* `encodeKerningUtf8 (fh, text)` encodes UTF-8 `text` into `TJ` items with OpenType kerning adjustments.

     Applies `OpenTypeLayout.kerningPair` between adjacent glyphs and negates
     kerning values into thousandths of a text-space unit per ISO 32000-2 section 9.4.3. *)
  val encodeKerningUtf8 : font_handle * string -> PdfContent.tj_item list

  (* `measureUtf8 (fh, fontSizePt, text)` computes the horizontal advance width of `text` in points at `fontSizePt`.

     Uses built-in AFM widths for Standard 14 fonts and `hmtx` advances plus
     `OpenTypeLayout.kerningPair` adjustments for OpenType fonts.

     Example: `Real.abs (measureUtf8 (standard14Font Courier, 10.0, "ABCD") - 24.0) < 1.0e~6` *)
  val measureUtf8 : font_handle * real * string -> real

  (* ---- Adobe /ToUnicode CMap codec and COS embedding ---- *)

  (* `buildToUnicodeCMap pairs` generates an Adobe Tech Note #5411 `/ToUnicode` CMap from `(gid, codepoint)` pairs.

     Emits chunks of at most 100 `beginbfchar` entries and encodes non-BMP code
     points above `0xFFFF` as 8-hex-digit UTF-16BE surrogate pairs.

     Example: `parseToUnicodeCMap (buildToUnicodeCMap [(1, 65), (2, 0x1F600)]) = [(1, [65]), (2, [0x1F600])]` *)
  val buildToUnicodeCMap : (int * int) list -> Word8Vector.vector

  (* `parseToUnicodeCMap bytes` parses `beginbfchar` and `beginbfrange` mappings from a `/ToUnicode` CMap stream.

     Supports single-character, multi-character ligature, array-target `beginbfrange`,
     and UTF-16BE surrogate-pair Unicode destinations, returning pairs sorted by source code. *)
  val parseToUnicodeCMap : Word8Vector.vector -> (int * int list) list

  (* `embedIntoStore (st, fh)` embeds font `fh` and any required descriptor, subset font file, and `/ToUnicode` CMap into `st`.

     Standard 14 fonts emit a `/Type1` dictionary; OpenType fonts emit a `/Type0`
     `/Identity-H` font backed by a deterministically tagged subsetted `/CIDFontType2`
     (`/FontFile2`) or `/CIDFontType0` (`/FontFile3` `/OpenType`) stream. *)
  val embedIntoStore : PdfCos.store * font_handle -> PdfCos.store * PdfCos.obj_ref
end
