(* OpenType 1.9.1 and Apple TrueType sfnt / TTC container reader, inspector,
   table-preserving modifier, and writer.

   Area: Graphics *)
signature OPENTYPE =
sig
  (* ---- Types ---- *)

  (* A parsed OpenType or TrueType font face with cached tables, metrics, names, and cmap. *)
  type font

  (* Outline table flavor identified from the sfnt version and outline tables. *)
  datatype flavor =
      TrueType (* TrueType quadratic outlines (`glyf`/`loca`, sfnt `0x00010000` or `true`). *)
    | Cff      (* OpenType CFF 1.0 cubic outlines (`CFF `, sfnt `OTTO`). *)
    | Cff2     (* OpenType CFF2 variable cubic outlines (`CFF2`, sfnt `OTTO`). *)

  (* Font-wide vertical, horizontal, and typographic metrics from `head`, `hhea`, `maxp`, `post`, and `OS/2`. *)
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

  (* Horizontal advance width and left side bearing of a glyph from `hmtx`. *)
  type hmetric = {advanceWidth : int, lsb : int}

  (* Vertical advance height and top side bearing of a glyph from `vmtx`. *)
  type vmetric = {advanceHeight : int, tsb : int}

  (* A single decoded record from the `name` table. *)
  type name_record = {
    platformId : int,
    encodingId : int,
    languageId : int,
    nameId : int,
    text : string
  }

  (* Decoded `OS/2.fsType` embedding and subsetting permissions. *)
  type permissions = {
    fsType : int,
    embeddable : bool,
    subsettable : bool,
    bitmapOnly : bool
  }

  (* Structured diagnostic categories carried by `OpenTypeError`. *)
  datatype error_code =
      InvalidHeader          (* Unrecognized or invalid sfnt or TTC header signature. *)
    | InvalidTableDirectory  (* Malformed sfnt table directory or invalid 4-byte tag. *)
    | InvalidChecksum        (* Table or whole-file checksum mismatch. *)
    | MissingRequiredTable   (* A required table such as `head`, `hhea`, `maxp`, or `hmtx` is absent. *)
    | CorruptTable           (* Semantically invalid or inconsistent table payload. *)
    | UnsupportedFormat      (* Unsupported container or table format version. *)
    | RecursionLimitExceeded (* Composite glyph or CFF subroutine nesting exceeded the safety limit. *)
    | TruncatedData          (* Input ended before the expected table or record length. *)

  (* Raised when parsing, decoding, validating, or serializing OpenType data fails. *)
  exception OpenTypeError of {code : error_code, offset : int option, message : string}

  (* ---- Parsing and serialization ---- *)

  (* `parse bytes` parses a single sfnt OpenType or TrueType font from `bytes`.

     Raises: `OpenTypeError` if the header, directory, or required tables are invalid or truncated.

     Example: `(ignore (parse (Word8Vector.fromList [])); false) handle OpenTypeError {code = TruncatedData, ...} => true | OpenTypeError _ => false` *)
  val parse : Word8Vector.vector -> font

  (* `parseCollection bytes` parses a `.ttc`/`.otc` collection or a single sfnt face.

     A single sfnt font is returned as a one-element vector.

     Raises: `OpenTypeError` if the container or any contained face is malformed. *)
  val parseCollection : Word8Vector.vector -> font vector

  (* `toBytes font` serializes `font` as a valid sfnt binary with sorted tags and checksums.

     Computes per-table checksums and sets the `head` checkSumAdjustment field so the whole-file sum is `0xB1B0AFBA`. *)
  val toBytes : font -> Word8Vector.vector

  (* `toCollectionBytes fonts` serializes one or more faces as a version 1 `ttcf` collection.

     Identical table payloads across faces are shared on 4-byte aligned boundaries.

     Raises: `OpenTypeError` if `fonts` is empty. *)
  val toCollectionBytes : font vector -> Word8Vector.vector

  (* ---- Font metadata, metrics, and cmap queries ---- *)

  (* `flavor font` returns whether `font` uses TrueType, CFF 1.0, or CFF2 outlines. *)
  val flavor : font -> flavor

  (* `metrics font` returns the parsed font-wide metrics record of `font`. *)
  val metrics : font -> metrics

  (* `glyphCount font` returns the total number of glyphs (`maxp` numGlyphs) in `font`. *)
  val glyphCount : font -> int

  (* `glyphId (font, cp)` maps Unicode code point `cp` to its glyph ID, or `NONE` if unmapped. *)
  val glyphId : font * int -> int option

  (* `glyphIdVariation (font, cp, vs)` resolves a Format 14 Unicode Variation Sequence `(cp, vs)`. *)
  val glyphIdVariation : font * int * int -> int option

  (* `cmapEntries font` returns all mapped `(codePoint, glyphId)` pairs in ascending code-point order. *)
  val cmapEntries : font -> (int * int) list

  (* `horizontalMetric (font, gid)` returns the horizontal advance width and left side bearing for `gid`.

     Raises: `OpenTypeError` if `gid` is outside `0 .. glyphCount font - 1`. *)
  val horizontalMetric : font * int -> hmetric

  (* `verticalMetric (font, gid)` returns the vertical metric for `gid` if `vhea` and `vmtx` exist. *)
  val verticalMetric : font * int -> vmetric option

  (* `glyphName (font, gid)` returns the PostScript glyph name for `gid` from `post` v1.0, v2.0, or v2.5. *)
  val glyphName : font * int -> string option

  (* `names font` returns all decoded records from the `name` table. *)
  val names : font -> name_record list

  (* `familyName font` returns the preferred font family name (`nameID = 1`), if present. *)
  val familyName : font -> string option

  (* `styleName font` returns the preferred font subfamily name (`nameID = 2`), if present. *)
  val styleName : font -> string option

  (* `postScriptName font` returns the preferred PostScript name (`nameID = 6`), if present. *)
  val postScriptName : font -> string option

  (* `embeddingPermissions font` returns the decoded `OS/2.fsType` embedding and subsetting flags. *)
  val embeddingPermissions : font -> permissions

  (* ---- Table access and table-preserving modification ---- *)

  (* `tableTags font` returns the sorted list of 4-byte ASCII table tags in `font`. *)
  val tableTags : font -> string list

  (* `rawTable (font, tag)` returns the raw payload bytes of table `tag`, or `NONE` if absent. *)
  val rawTable : font * string -> Word8Vector.vector option

  (* `withRawTable (font, tag, data)` replaces or inserts table `tag` and refreshes parsed caches.

     Raises: `OpenTypeError` if `tag` is not exactly 4 bytes long. *)
  val withRawTable : font * string * Word8Vector.vector -> font

  (* `removeTable (font, tag)` removes table `tag` if present and refreshes parsed caches. *)
  val removeTable : font * string -> font

  (* `withNames (font, recs)` encodes `recs` into a Format 0 `name` table and updates `font`. *)
  val withNames : font * name_record list -> font

  (* `withCmapEntries (font, entries)` encodes `entries` as Format 4 (plus Format 12 if needed) and updates `font`. *)
  val withCmapEntries : font * (int * int) list -> font

  (* `verifyChecksums bytes` reports whether every sfnt table checksum and the `0xB1B0AFBA` file sum hold.

     Example: `not (verifyChecksums (Word8Vector.fromList [0w0, 0w1, 0w2, 0w3]))` *)
  val verifyChecksums : Word8Vector.vector -> bool
end
