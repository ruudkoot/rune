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

  (* Pre-parsed `GDEF` table state for glyph-class, mark-attachment, and mark-set queries. *)
  type gdef_info

  (* Header of a `GSUB` or `GPOS` LookupList entry. *)
  type lookup_header = {
    lookupType : int,
    lookupFlag : int,
    subtableOffsets : int list,
    markFilteringSet : int option
  }

  (* Decoded positioning adjustments from a `GPOS` ValueRecord in font units. *)
  type value_record = {
    xPos : int,
    yPos : int,
    xAdv : int,
    yAdv : int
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

  (* `applyGlyphFeature (font, scriptTags, langTagOpt, featureTag, featureVal, gid)`
     applies a `GSUB` lookup for one glyph under `featureTag`.

     Applies `GSUB` Single (Type 1) and Alternate (Type 3) lookups. *)
  val applyGlyphFeature : OpenType.font * string list * string option * string * int * int -> int

  (* `opticalSizeFromGpos font` extracts the optical design size in points from the `GPOS` `'size'` feature, or `NONE`. *)
  val opticalSizeFromGpos : OpenType.font -> real option

  (* `isFixedPitch font` returns `true` when the `post` table marks `font` as fixed-pitch. *)
  val isFixedPitch : OpenType.font -> bool

  (* ---- Low-level OpenType Layout subtable helpers ---- *)

  (* `lookupCoverage (tbl, covOff, gid)` looks up `gid` in a Format 1 or 2 `Coverage` table at `covOff`, returning its coverage index or `NONE`. *)
  val lookupCoverage : Word8Vector.vector * int * int -> int option

  (* `lookupClassDef (tbl, cdOff, gid)` looks up `gid` in a Format 1 or 2 `ClassDef` table at `cdOff`, returning its class (`0` when unassigned). *)
  val lookupClassDef : Word8Vector.vector * int * int -> int

  (* `readGdef font` parses the `GDEF` table of `font` (or an empty descriptor when absent) for repeated queries. *)
  val readGdef : OpenType.font -> gdef_info

  (* `gdefGlyphClass (gdef, gid)` returns the `GDEF` `GlyphClassDef` class of `gid`. *)
  val gdefGlyphClass : gdef_info * int -> glyph_class

  (* `gdefMarkAttachClass (gdef, gid)` returns the `GDEF` `MarkAttachClassDef` value for `gid` (`0` when absent). *)
  val gdefMarkAttachClass : gdef_info * int -> int

  (* `gdefInMarkGlyphSet (gdef, setIdx, gid)` returns `true` when `gid` is in `GDEF` `MarkGlyphSetsDef` set `setIdx`. *)
  val gdefInMarkGlyphSet : gdef_info * int * int -> bool

  (* `collectActiveLookups (tbl, scriptTags, langTagOpt, features)` resolves sorted `(lookupIndex, featureArg)` pairs in `GSUB` or `GPOS` `LookupList` order. *)
  val collectActiveLookups : Word8Vector.vector * string list * string option * (string * int) list -> (int * int) list

  (* `readLookupHeader (tbl, lookupListOff, lookupIndex)` decodes a `LookupList` entry header, or `NONE` if out of bounds. *)
  val readLookupHeader : Word8Vector.vector * int * int -> lookup_header option

  (* `readExtensionSubtable (tbl, subtableOff)` decodes a `GSUB` Type 7 or `GPOS` Type 9 Extension subtable header with overflow-safe 32-bit bounds checking. *)
  val readExtensionSubtable : Word8Vector.vector * int -> {lookupType : int, subtableOffset : int} option

  (* `valueRecordSize valueFormat` returns the byte length of a `GPOS` `ValueRecord` with bitmask `valueFormat`. *)
  val valueRecordSize : int -> int

  (* `readValueRecord (tbl, off, valueFormat)` decodes `xPos`, `yPos`, `xAdv`, `yAdv` from a `GPOS` `ValueRecord`. *)
  val readValueRecord : Word8Vector.vector * int * int -> value_record

  (* `queryPairPosSubtable (tbl, subtableOff, leftGid, rightGid)` evaluates a `GPOS` PairPos Format 1 or 2 subtable for `(leftGid, rightGid)`. *)
  val queryPairPosSubtable : Word8Vector.vector * int * int * int -> {value1 : value_record, value2 : value_record, hasSecond : bool} option

  (* `queryLegacyKern (kernTbl, leftGid, rightGid)` evaluates Microsoft v0 and Apple AAT v1 `kern` Format 0 subtables for `(leftGid, rightGid)`. *)
  val queryLegacyKern : Word8Vector.vector * int * int -> int
end
