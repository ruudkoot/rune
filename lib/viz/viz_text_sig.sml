(* Shared visualization text layout, legend positions, halos, and raster
   export options across `viz`, `plot`, `graphviz`, and `gis/viz`.

   Area: Graphics

   Equivalents: D3 `d3-text` / legend positioning; Matplotlib `Text` / `patheffects.withStroke`; ggplot2 `element_text`. *)
signature VIZ_TEXT =
sig
  (* ---- Types ---- *)

  (* Canonical legend placement position shared by `Plot`, `GraphViz`, and `GeoMap`. *)
  datatype legend_pos =
      LegendAuto          (* Automatic legend placement choosing inside or outside margin based on crowding. *)
    | LegendNone          (* Suppresses legend rendering even when legend entries are present. *)
    | LegendTopRight      (* Inside upper-right corner of the panel or viewport. *)
    | LegendTopLeft       (* Inside upper-left corner of the panel or viewport. *)
    | LegendBottomRight   (* Inside lower-right corner of the panel or viewport. *)
    | LegendBottomLeft    (* Inside lower-left corner of the panel or viewport. *)
    | LegendOutsideRight  (* Outside to the right of the viewport in reserved margin space. *)
    | LegendOutsideBottom (* Outside below the viewport in reserved margin space. *)

  (* Standard raster export configuration shared across all visualization libraries. *)
  type image_options = {
    dpi : real,       (* Output resolution in dots per inch (must be finite and positive). *)
    supersample : int (* Spatial supersampling factor (`>= 1`; `1` disables supersampling). *)
  }

  (* ---- Defaults and helpers ---- *)

  (* Default raster export options (`dpi = 144.0`, `supersample = 1`).

     Example: `Real.== (#dpi defaultImageOptions, 144.0) andalso #supersample defaultImageOptions = 1` *)
  val defaultImageOptions : image_options

  (* `layoutText cfg text` shapes single-line or wrapped `text` using `FontLayout` under `theme`.

     Supports inline `$...$` LaTeX math via `FontLayout.layoutMixedMath` with plain-prose fallback.

     Example: `let val p = layoutText {book = FontBook.default (), theme = VizTheme.publication, sizePt = 10.0, maxWidthPt = NONE, align = FontLayout.AlignLeft, tabularNums = true} "Hello" in #widthPt p > 0.0 andalso #heightPt p > 0.0 end` *)
  val layoutText : {
    book : FontBook.t,
    theme : VizTheme.t,
    sizePt : real,
    maxWidthPt : real option,
    align : FontLayout.align,
    tabularNums : bool
  } -> string -> FontLayout.paragraph

  (* `drawText cfg text` shapes and builds a positioned `Draw.node` anchored at `origin`.

     Shifts origin by `(-anchorX * width, -anchorY * height)` where `0.0` is left/top, `0.5` is center, and `1.0` is right/bottom.

     Example: `let val n = drawText {book = FontBook.default (), theme = VizTheme.publication, sizePt = 10.0, color = Color.black, origin = Geom2d.pt (50.0, 40.0), anchorX = 0.5, anchorY = 0.5, maxWidthPt = NONE, align = FontLayout.AlignCenter, tabularNums = true} "Label" in case Draw.bounds n of Geom2d.Box _ => true | Geom2d.EmptyBox => false end` *)
  val drawText : {
    book : FontBook.t,
    theme : VizTheme.t,
    sizePt : real,
    color : Color.t,
    origin : Geom2d.point,
    anchorX : real,
    anchorY : real,
    maxWidthPt : real option,
    align : FontLayout.align,
    tabularNums : bool
  } -> string -> Draw.node

  (* `haloNode cfg` wraps text `node` with a legible stroked outline halo in `haloColor`.

     Supports `Draw.Paragraph`, `DrawTextPath` outputs, `Draw.GlyphRun`, `Draw.Math`, and nested `Draw.Group` nodes.

     Example: `let val n = drawText {book = FontBook.default (), theme = VizTheme.publication, sizePt = 10.0, color = Color.black, origin = Geom2d.pt (10.0, 10.0), anchorX = 0.0, anchorY = 0.0, maxWidthPt = NONE, align = FontLayout.AlignLeft, tabularNums = true} "A" in case haloNode {haloColor = Color.white, haloWidthPt = 1.5, node = n} of Draw.Group _ => true | _ => false end` *)
  val haloNode : {haloColor : Color.t, haloWidthPt : real, node : Draw.node} -> Draw.node
end
