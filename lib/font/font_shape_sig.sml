(* HarfBuzz-model OpenType GDEF, GSUB (Lookups 1..8), and GPOS (Lookups 1..9)
   shaping engine with kern fallback, Arabic joining, and tabular numerals.

   Area: Graphics *)
signature FONT_SHAPE =
sig
  (* ---- Types ---- *)

  (* An OpenType feature tag (4 ASCII characters) and integer parameter value (`0` disables, `>= 1` enables). *)
  type feature = {tag : string, value : int}

  (* A single shaped and positioned glyph in visual order with advances and offsets in typographic points. *)
  type shaped_glyph = {
    font : OpenType.font,
    glyphId : int,
    codepoint : int option,
    cluster : int,
    sizePt : real,
    xAdvancePt : real,
    yAdvancePt : real,
    xOffsetPt : real,
    yOffsetPt : real
  }

  (* Configuration controlling script, language, direction, OpenType features, and tabular numerals. *)
  type shape_options = {
    sizePt : real,
    script : string option,
    language : string option,
    dir : FontBidi.dir,
    features : feature list,
    tabularNums : bool
  }

  (* Aggregate advance, vertical line metrics, and tight outline bounding box of a shaped run in points. *)
  type run_metrics = {
    advancePt : real,
    ascentPt : real,
    descentPt : real,
    bboxPt : Geom2d.bbox
  }

  (* ---- Shaping, measurement, and outline extraction ---- *)

  (* `defaultOptions sizePt` returns default LTR shaping options at `sizePt` points with tabular numerals enabled.

     Example: `Real.== (#sizePt (defaultOptions 12.0), 12.0) andalso #tabularNums (defaultOptions 12.0)` *)
  val defaultOptions : real -> shape_options

  (* `shapeRun (book, query, opts, text)` shapes UTF-8 `text` into positioned glyphs using OpenType `GDEF`, `GSUB`, `GPOS`, and `kern`.

     Applies per-codepoint font fallback, BiDi mirroring for RTL runs, Arabic contextual joining,
     monotonic byte clusters, lookup recursion cap `<= 64`, and expansion cap `<= 8x`.

     Example: `let val b = FontBook.default () val gs = shapeRun (b, FontBook.defaultQuery, defaultOptions 12.0, "Hello") in List.length gs = 5 end` *)
  val shapeRun : FontBook.t * FontBook.query * shape_options * string -> shaped_glyph list

  (* `measureRun glyphs` computes total horizontal advance, maximum ascent, maximum descent, and tight outline bounding box in points.

     Example: `let val b = FontBook.default () val m = measureRun (shapeRun (b, FontBook.defaultQuery, defaultOptions 12.0, "Hi")) in #advancePt m > 0.0 andalso #ascentPt m > 0.0 end` *)
  val measureRun : shaped_glyph list -> run_metrics

  (* `glyphOutlinePt g` extracts the vector outline contours of shaped glyph `g` scaled to points at `#sizePt g`.

     Example: `let val b = FontBook.default () val gs = shapeRun (b, FontBook.defaultQuery, defaultOptions 12.0, "A") in not (List.null (glyphOutlinePt (List.hd gs))) end` *)
  val glyphOutlinePt : shaped_glyph -> Geom2d.segment list list
end
