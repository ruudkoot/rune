(* Deterministic TrueType and CFF font subsetting with transitive composite
   closure for compact PDF /FontFile2 and /FontFile3 embedding.

   Area: Graphics *)
signature OPENTYPE_SUBSET =
sig
  (* ---- Types ---- *)

  (* Configuration options controlling GID retention and hinting table removal during subsetting. *)
  type options = {retainGids : bool, dropHinting : bool}

  (* Subsetting output containing the subset font, serialized sfnt bytes, and GID mappings. *)
  type subset_result = {
    font : OpenType.font,
    bytes : Word8Vector.vector,
    oldToNewGid : (int * int) list,
    retainedGids : int vector
  }

  (* ---- Defaults and subsetting ---- *)

  (* Default subsetting options (`{retainGids = false, dropHinting = true}`).

     Example: `not (#retainGids defaultOptions) andalso #dropHinting defaultOptions` *)
  val defaultOptions : options

  (* `subsetByCodepoints opts (font, codepoints)` subsets `font` to `.notdef` plus glyphs mapped from `codepoints`.

     Computes transitive composite glyph closure for TrueType fonts and emits checksum-valid sfnt bytes.

     Example: `let val f = OpenTypeOutline.createTrueType {familyName = "Sub", styleName = "Regular", postScriptName = "Sub-Regular", unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0, glyphs = [{name = "A", codepoints = [65], advanceWidth = 500, lsb = 0, contours = []}, {name = "B", codepoints = [66], advanceWidth = 500, lsb = 0, contours = []}]} val r = subsetByCodepoints defaultOptions (f, [66]) in OpenType.glyphCount (#font r) = 2 andalso OpenType.verifyChecksums (#bytes r) end` *)
  val subsetByCodepoints : options -> OpenType.font * int list -> subset_result

  (* `subsetByGlyphIds opts (font, gids)` subsets `font` to `.notdef` (GID 0) plus all requested `gids`.

     When `retainGids` is true, original GIDs `0..maxRetainedGid` are preserved with empty slots for unused glyphs;
     when false, GIDs are compacted to `0..k-1` with composite component IDs and `cmap` remapped. *)
  val subsetByGlyphIds : options -> OpenType.font * int list -> subset_result
end
