(* Vector glyph outline extraction for TrueType and OpenType CFF/CFF2 fonts,
   plus from-scratch TrueType and CFF font authoring.

   Area: Graphics *)
signature OPENTYPE_OUTLINE =
sig
  (* ---- Types ---- *)

  (* Extracted outline, tight bounding box, and horizontal metrics for a single glyph. *)
  type glyph_outline = {
    glyphId : int,
    advanceWidth : int,
    lsb : int,
    bbox : Geom2d.bbox,
    contours : Geom2d.segment list list
  }

  (* Authoring specification for a single glyph in `createTrueType` and `createCff`. *)
  type glyph_spec = {
    name : string,
    codepoints : int list,
    advanceWidth : int,
    lsb : int,
    contours : Geom2d.segment list list
  }

  (* Font-wide authoring specification for `createTrueType` and `createCff`. *)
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

  (* ---- Outline extraction and authoring ---- *)

  (* `glyphOutline (font, gid)` extracts the closed vector contours and tight bounding box of glyph `gid`.

     Supports TrueType `glyf`/`loca` (simple and recursive `F2Dot14` composites up to depth 32)
     and OpenType `CFF `/`CFF2` Type 2 charstrings (subroutine depth up to 64).

     A font with bitmaps alone, such as a colour font with `CBDT`/`CBLC` and neither `glyf` nor `CFF `/`CFF2`,
     has no vector outline (OpenType's bitmaps come "in addition to outlines"; fontTools likewise refuses its glyph set).

     Raises: `OpenType.OpenTypeError` if `gid` is out of range, the font has no outline table of its flavour
     (`MissingRequiredTable`), outline tables are corrupt, or a recursion limit is exceeded. *)
  val glyphOutline : OpenType.font * int -> glyph_outline

  (* `createTrueType spec` authors a valid TrueType sfnt font (`0x00010000`) from `spec`.

     Automatically prepends a `.notdef` glyph at GID 0 if the first glyph is not named `".notdef"`.
     Cubic Beziers and elliptical arcs are adaptively converted to quadratic curves.

     Example: `let val f = createTrueType {familyName = "Demo", styleName = "Regular", postScriptName = "Demo-Regular", unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0, glyphs = [{name = "A", codepoints = [65], advanceWidth = 600, lsb = 0, contours = []}]} in OpenType.glyphCount f = 2 andalso OpenType.glyphId (f, 65) = SOME 1 andalso OpenType.verifyChecksums (OpenType.toBytes f) end` *)
  val createTrueType : font_spec -> OpenType.font

  (* `createCff spec` authors a valid OpenType CFF 1.0 sfnt font (`OTTO`) from `spec`.

     Automatically prepends a `.notdef` glyph at GID 0 if absent and elevates quadratic Beziers
     and elliptical arcs to cubic Type 2 charstrings.

     Example: `let val f = createCff {familyName = "Demo", styleName = "Regular", postScriptName = "Demo-Regular", unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0, glyphs = [{name = "A", codepoints = [65], advanceWidth = 500, lsb = 0, contours = []}]} val out = glyphOutline (f, 0) in OpenType.glyphCount f = 2 andalso List.length (#contours out) = 1 end` *)
  val createCff : font_spec -> OpenType.font

  (* `replaceGlyph (font, gid, {advanceWidth, lsb, contours})` replaces the outline and horizontal metrics of glyph `gid`.

     Preserves all other glyphs, tables, and the font's TrueType or CFF flavor.

     Raises: `OpenType.OpenTypeError` if `gid` is outside `0 .. OpenType.glyphCount font - 1`. *)
  val replaceGlyph : OpenType.font * int * {
    advanceWidth : int,
    lsb : int,
    contours : Geom2d.segment list list
  } -> OpenType.font
end
