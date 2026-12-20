(* Curved text placement along arbitrary Geom2d paths and splines, supporting
   single-line shaped glyph runs, multi-line/mixed-math paragraphs, normal
   offsets, alignment, and automatic upright readability flipping.

   Area: Graphics *)
signature DRAW_TEXT_PATH =
sig
  (* ---- Path text placement ---- *)

  (* `placeGlyphsAlongPath cfg` places `glyphs` sequentially along `path` starting at `startOffsetPt`.

     Shifts baselines along the path's left-up normal by `normalOffsetPt` and reverses right-to-left paths when `upright` is `true`.

     Example: `let val b = FontBook.default () val gs = FontShape.shapeRun (b, FontBook.defaultQuery, FontShape.defaultOptions 10.0, "Hi") val n = placeGlyphsAlongPath {path = [Geom2d.SegLine (Geom2d.pt (0.0, 20.0), Geom2d.pt (80.0, 20.0))], glyphs = gs, paint = Draw.Solid Color.black, startOffsetPt = 4.0, normalOffsetPt = 2.0, upright = true} in case Draw.bounds n of Geom2d.Box _ => true | Geom2d.EmptyBox => false end` *)
  val placeGlyphsAlongPath : {
    path : Geom2d.segment list,
    glyphs : FontShape.shaped_glyph list,
    paint : Draw.paint,
    startOffsetPt : real,
    normalOffsetPt : real,
    upright : bool
  } -> Draw.node

  (* `placeParagraphAlongPath cfg` places laid-out prose and inline math `paragraph` along `path`.

     Aligns each line along `path` according to `align`, offsets by `normalOffsetPt`, and reverses right-to-left paths when `upright` is `true`.

     Example: `let val b = FontBook.default () val p = FontLayout.layoutParagraph {book = b, typeface = FontBook.latinModernPair, sizePt = 10.0, maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirLtr, wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true} "Edge" val n = placeParagraphAlongPath {path = [Geom2d.SegLine (Geom2d.pt (0.0, 30.0), Geom2d.pt (100.0, 30.0))], paragraph = p, paint = Draw.Solid Color.black, align = FontLayout.AlignCenter, normalOffsetPt = 0.0, upright = true} in case Draw.bounds n of Geom2d.Box _ => true | Geom2d.EmptyBox => false end` *)
  val placeParagraphAlongPath : {
    path : Geom2d.segment list,
    paragraph : FontLayout.paragraph,
    paint : Draw.paint,
    align : FontLayout.align,
    normalOffsetPt : real,
    upright : bool
  } -> Draw.node
end
