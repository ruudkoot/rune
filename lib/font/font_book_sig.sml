(* CSS Fonts Level 4 font discovery, pure-SML embedded OpenType fallback
   fonts, and per-codepoint fallback cascade.

   Includes a geometric sans-serif and math fallback font, optical-size
   matching, and host font directory scanning.

   Area: Graphics *)
signature FONT_BOOK =
sig
  (* ---- Types ---- *)

  (* Font posture style matching CSS `font-style`. *)
  datatype slant =
      Upright (* Upright roman posture. *)
    | Italic  (* True italic posture. *)
    | Oblique (* Slanted oblique posture. *)

  (* Font width classification matching CSS `font-stretch`. *)
  datatype stretch =
      UltraCondensed (* 50% width class. *)
    | ExtraCondensed (* 62.5% width class. *)
    | Condensed      (* 75% width class. *)
    | SemiCondensed  (* 87.5% width class. *)
    | NormalStretch  (* 100% normal width class. *)
    | SemiExpanded   (* 112.5% width class. *)
    | Expanded       (* 125% width class. *)
    | ExtraExpanded  (* 150% width class. *)
    | UltraExpanded  (* 200% width class. *)

  (* CSS Fonts Level 4 font selection query with ordered family cascade. *)
  type query = {
    families : string list,
    weight : int,
    slant : slant,
    stretch : stretch,
    monospace : bool
  }

  (* Summary metadata for one loaded OpenType font face. *)
  type face_info = {
    family : string,
    style : string,
    weight : int,
    slant : slant,
    monospace : bool,
    opticalSizePt : real option,
    hasMathTable : bool
  }

  (* Coordinated prose-and-math superfamily pair for seamless LaTeX typography. *)
  type typeface_pair = {
    prose : query,
    mathFamily : string,
    scaleMathToExHeight : bool
  }

  (* An immutable collection of loaded OpenType faces with an embedded fallback font. *)
  type t

  (* ---- Standard queries and typeface pairs ---- *)

  (* Default upright sans-serif prose query targeting the embedded fallback font.

     Example: `#weight defaultQuery = 400 andalso #slant defaultQuery = Upright` *)
  val defaultQuery : query

  (* Default math font query preferring Latin Modern Math and DejaVu Math TeX Gyre.

     Example: `not (List.null (#families mathQuery))` *)
  val mathQuery : query

  (* Coordinated Latin Modern Roman and Latin Modern Math typeface pair with optical-size selection.

     Example: `#mathFamily latinModernPair = "Latin Modern Math"` *)
  val latinModernPair : typeface_pair

  (* Coordinated DejaVu Serif and DejaVu Math TeX Gyre typeface pair with x-height matching.

     Example: `#scaleMathToExHeight dejaVuPair` *)
  val dejaVuPair : typeface_pair

  (* ---- Constructing and populating font books ---- *)

  (* `default ()` returns a font book containing only the pure-SML embedded text and math fallback font.

     Example: `List.length (faces (default ())) = 1` *)
  val default : unit -> t

  (* `withSystemFonts ()` returns a font book populated with embedded and discovered host system fonts.

     Scans Latin Modern, DejaVu, and standard `/usr/share/fonts` directories when present on the host. *)
  val withSystemFonts : unit -> t

  (* `addFont (book, font)` returns `book` extended with parsed OpenType face `font`. *)
  val addFont : t * OpenType.font -> t

  (* `addFontBytes (book, bytes)` parses a single sfnt or TTC/OTC collection from `bytes` and adds all faces to `book`.

     Raises: `OpenType.OpenTypeError` if `bytes` is not a valid OpenType or TrueType font container. *)
  val addFontBytes : t * Word8Vector.vector -> t

  (* `addDirectory (book, dir)` recursively scans `dir` for TTF, OTF, TTC, and OTC files and adds valid faces to `book`. *)
  val addDirectory : t * string -> t

  (* ---- Querying and resolving faces ---- *)

  (* `faces book` returns metadata records for all faces currently loaded in `book`.

     Example: `List.all (fn f => #hasMathTable f) (faces (default ()))` *)
  val faces : t -> face_info list

  (* `resolve (book, q)` selects the best-matching face in `book` for query `q` using CSS Fonts Level 4 matching.

     Example: `let val b = default () val f = resolve (b, defaultQuery) in Option.isSome (OpenType.glyphId (f, 65)) end` *)
  val resolve : t * query -> OpenType.font

  (* `resolveOptical (book, q, sizePt)` selects the best-matching face for `q` whose optical design size is closest to `sizePt`.

     Example: `let val b = default () val f = resolveOptical (b, defaultQuery, 10.0) in #unitsPerEm (OpenType.metrics f) > 0 end` *)
  val resolveOptical : t * query * real -> OpenType.font

  (* `resolveForCodepoint (book, q, cp)` selects the best-matching face for `q` that provides a glyph for Unicode code point `cp`.

     Example: `let val b = default () val f = resolveForCodepoint (b, defaultQuery, 0x03B1) in Option.isSome (OpenType.glyphId (f, 0x03B1)) end` *)
  val resolveForCodepoint : t * query * int -> OpenType.font

  (* `resolveMath (book, pair, sizePt)` resolves the math font for `pair` and computes its x-height-matched effective point size.

     Example: `let val b = default () val r = resolveMath (b, latinModernPair, 12.0) in #effectiveSizePt r > 0.0 end` *)
  val resolveMath : t * typeface_pair * real -> {font : OpenType.font, effectiveSizePt : real}

  (* `mathFont book` returns the preferred math-capable OpenType font in `book`.

     Example: `Option.isSome (OpenType.rawTable (mathFont (default ()), "MATH"))` *)
  val mathFont : t -> OpenType.font
end
