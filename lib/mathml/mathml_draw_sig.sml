(* Multi-backend renderer bridging `MathmlLayout` to `Draw.scene`,
   `Svg.document`, `Image.t` rasterization, `FontMath.math_box`, and downstream
   PDF 2.0 exporters.

   Area: XML and Web

   See also: `MATHML_LAYOUT`, `DRAW`, `SVG_DRAW`, `DRAW_RASTER` *)
signature MATHML_DRAW =
sig
  (* `boxToDraw {paddingPt, background} box` converts a laid-out `MathmlLayout.layout_box` into a top-down `Draw.scene` preserving `Tagged` semantic IDs. *)
  val boxToDraw : {paddingPt : real, background : Color.t option} -> MathmlLayout.layout_box -> Draw.scene

  (* `toDraw (book, cfg) doc` lays out `doc` and builds a `Draw.scene` ready for `SvgDraw`, `DrawRaster`, or downstream PDF exporters. *)
  val toDraw : FontBook.t * MathmlLayout.layout_config -> MathmlTypes.document -> Draw.scene

  (* `toSvg (book, cfg) doc` lays out `doc` and exports a self-contained SVG 2 `Svg.document`. *)
  val toSvg : FontBook.t * MathmlLayout.layout_config -> MathmlTypes.document -> Svg.document

  (* `toImage (book, cfg, {dpi, background}) doc` lays out and software-rasterizes `doc` into an `Image.t`. *)
  val toImage : FontBook.t * MathmlLayout.layout_config * {dpi : real, background : Color.t option} -> MathmlTypes.document -> Image.t

  (* `toFontMathBox box` projects glyphs and rules from `box` into a `FontMath.math_box`. *)
  val toFontMathBox : MathmlLayout.layout_box -> FontMath.math_box
end
