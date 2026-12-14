(* OpenType kern, GDEF, GSUB, GPOS kerning and substitution queries and fvar
   variable-font axis inspection.

   Area: Graphics *)
signature OPENTYPE_LAYOUT =
sig
  (* ---- Types ---- *)

  (* Glyph classification from the OpenType `GDEF` GlyphClassDef table. *)
  datatype glyph_class =
      ClassUnassigned (* Glyph has no assigned `GDEF` class (class 0 or table absent). *)
    | ClassBase       (* Single character spacing glyph (class 1). *)
    | ClassLigature   (* Multiple character ligature glyph (class 2). *)
    | ClassMark       (* Non-spacing combining mark glyph (class 3). *)
    | ClassComponent  (* Part of a single character or ligature component (class 4). *)

  (* A single design-variation axis from the `fvar` table. *)
  type variation_axis = {
    tag : string,
    minValue : real,
    defaultValue : real,
    maxValue : real,
    nameId : int
  }

  (* ---- Layout and variable-font queries ---- *)

  (* `kerningPair (font, leftGid, rightGid)` returns the horizontal kerning adjustment in font units.

     Queries `GPOS` `kern` PairPos Format 1 and Format 2 lookups (including Extension Type 9),
     falling back to the legacy `kern` Format 0 table when no `GPOS` `kern` lookup exists.

     Example: `let val f = OpenTypeOutline.createTrueType {familyName = "K", styleName = "Regular", postScriptName = "K-Regular", unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0, glyphs = []} in kerningPair (f, 0, 0) = 0 end` *)
  val kerningPair : OpenType.font * int * int -> int

  (* `glyphClass (font, gid)` returns the `GDEF` glyph class of `gid`, or `ClassUnassigned` if absent.

     Example: `let val f = OpenTypeOutline.createTrueType {familyName = "G", styleName = "Regular", postScriptName = "G-Regular", unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0, glyphs = []} in glyphClass (f, 0) = ClassUnassigned end` *)
  val glyphClass : OpenType.font * int -> glyph_class

  (* `featureTags font` returns the sorted, deduplicated 4-byte feature tags in `GSUB` and `GPOS`. *)
  val featureTags : OpenType.font -> {gsub : string list, gpos : string list}

  (* `variationAxes font` returns all design-variation axes declared in the `fvar` table, or `[]` if absent. *)
  val variationAxes : OpenType.font -> variation_axis list

  (* `applySimpleSubstitutions (font, features, gids)` applies `GSUB` Single, Multiple, and Ligature lookups for `features`.

     Supports `GSUB` Lookup Types 1, 2, and 4 as well as Lookup Type 7 Extension wrappers in LookupList order. *)
  val applySimpleSubstitutions : OpenType.font * string list * int list -> int list
end
