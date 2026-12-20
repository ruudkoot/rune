(* Shared discrete swatch/shape/line legends, continuous Oklab colorbars,
   and nested bubble/node-size legends with interactive picking tags.

   Area: Graphics *)
signature VIZ_LEGEND =
sig
  (* ---- Types ---- *)

  (* Glyph shape drawn inside discrete legend entries. *)
  datatype marker_shape =
      MarkerCircle   (* Filled circular point marker. *)
    | MarkerSquare   (* Filled axis-aligned square marker. *)
    | MarkerTriangle (* Filled upward equilateral triangle marker. *)
    | MarkerDiamond  (* Filled rotated diamond marker. *)
    | MarkerPlus     (* Stroked horizontal-and-vertical plus crosshair. *)
    | MarkerCross    (* Stroked diagonal cross marker. *)
    | MarkerNone     (* Suppresses point markers. *)

  (* Single discrete legend item describing label, color, dash pattern, patch vs. line swatch, marker, and optional picking tag ID. *)
  type entry = {
    label : string,
    color : Color.t,
    dash : real list,
    isPatch : bool,
    marker : marker_shape,
    tagId : int
  }

  (* Pre-measured discrete legend card geometry and laid-out entry labels. *)
  type measured = {
    widthPt : real,
    heightPt : real,
    items : (entry * FontLayout.paragraph) list
  }

  (* Axis orientation for continuous gradient colorbars. *)
  datatype orientation =
      Vertical   (* Vertical bar from bottom (`minVal`) to top (`maxVal`) with ticks on the right. *)
    | Horizontal (* Horizontal bar from left (`minVal`) to right (`maxVal`) with ticks below. *)

  (* Specification for a continuous perceptual Oklab colorbar. *)
  type colorbar_spec = {
    colorScale : VizScale.color_scale,
    minVal : real,
    maxVal : real,
    label : string option,
    orientation : orientation
  }

  (* Specification for a nested bubble or node-size legend. *)
  type size_legend_spec = {
    sizeScale : VizScale.size_scale,
    domain : real * real,
    radiusRangePt : real * real,
    values : real list,
    title : string option,
    fillColor : Color.t,
    strokeColor : Color.t
  }

  (* ---- Discrete legends, colorbars, and size legends ---- *)

  (* `markerNode (shape, pt, radiusPt, fillCol, strokeCol, strokeW)` builds a `Draw.node` for `shape` centered at `pt`. *)
  val markerNode : marker_shape * Geom2d.point * real * Color.t * Color.t * real -> Draw.node

  (* `measure cfg` shapes all legend labels and computes the discrete legend card dimensions.

     Example: `let val m = measure {book = FontBook.default (), theme = VizTheme.publication, fontSizePt = 8.5, entries = [{label = "A", color = Color.black, dash = [], isPatch = false, marker = MarkerCircle, tagId = 1}]} in #widthPt m > 20.0 andalso #heightPt m > 15.0 end` *)
  val measure : {
    book : FontBook.t,
    theme : VizTheme.t,
    fontSizePt : real,
    entries : entry list
  } -> measured

  (* `build cfg` renders a measured discrete legend card at `#origin cfg` with `Draw.Tagged` picking boxes when `#tagId >= 0`.

     Figure: Combined discrete swatch/line legend, vertical Oklab colorbar, and nested size legend.

         let
           val book = FontBook.default ()
           val th = VizTheme.publication
           val entries = [
             {label = "Observed", color = Vector.sub (#palette th, 4), dash = [], isPatch = false, marker = MarkerCircle, tagId = 1},
             {label = "Model fit", color = Vector.sub (#palette th, 5), dash = [4.0, 3.0], isPatch = false, marker = MarkerNone, tagId = 2},
             {label = "95% band", color = Vector.sub (#palette th, 1), dash = [], isPatch = true, marker = MarkerNone, tagId = 3}
           ]
           val m = measure {book = book, theme = th, fontSizePt = 8.5, entries = entries}
           val legN = build {theme = th, origin = Geom2d.pt (12.0, 14.0), fontSizePt = 8.5, measured = m}
           val cbN = buildColorbar {
             book = book, theme = th,
             rect = {minX = 140.0, minY = 14.0, maxX = 154.0, maxY = 124.0},
             fontSizePt = 8.0,
             spec = {colorScale = VizScale.Sequential ColorPalette.viridis, minVal = 0.0, maxVal = 1.0, label = SOME "Score", orientation = Vertical}
           }
           val sz = buildSizeLegend {
             book = book, theme = th,
             origin = Geom2d.pt (235.0, 14.0),
             fontSizePt = 8.0,
             spec = {
               sizeScale = VizScale.AreaLinear, domain = (10.0, 100.0), radiusRangePt = (4.0, 18.0),
               values = [10.0, 50.0, 100.0], title = SOME "Weight",
               fillColor = Color.withAlpha 0.35 (Vector.sub (#palette th, 4)),
               strokeColor = Vector.sub (#palette th, 4)
             }
           }
         in
           {
             widthPt = 360.0,
             heightPt = 142.0,
             background = SOME (#background th),
             root = Draw.Group [legN, cbN, #node sz]
           }
         end *)
  val build : {
    theme : VizTheme.t,
    origin : Geom2d.point,
    fontSizePt : real,
    measured : measured
  } -> Draw.node

  (* `buildColorbar cfg` renders a vertical or horizontal perceptual Oklab colorbar inside `#rect cfg` with Talbot-Lin-Hanrahan ticks.

     Figure: Vertical and horizontal perceptual Oklab colorbars for `Sequential` and `Diverging` ramps.

         let
           val book = FontBook.default ()
           val th = VizTheme.publication
           val cb1 = buildColorbar {
             book = book, theme = th,
             rect = {minX = 24.0, minY = 20.0, maxX = 220.0, maxY = 34.0},
             fontSizePt = 8.0,
             spec = {colorScale = VizScale.Sequential ColorPalette.viridis, minVal = 0.0, maxVal = 100.0, label = SOME "Viridis (0..100)", orientation = Horizontal}
           }
           val cb2 = buildColorbar {
             book = book, theme = th,
             rect = {minX = 24.0, minY = 82.0, maxX = 220.0, maxY = 96.0},
             fontSizePt = 8.0,
             spec = {colorScale = VizScale.Diverging {cmap = ColorPalette.coolwarm, pivot = 0.0}, minVal = ~2.0, maxVal = 2.0, label = SOME "Diverging (pivot = 0)", orientation = Horizontal}
           }
           val cb3 = buildColorbar {
             book = book, theme = th,
             rect = {minX = 268.0, minY = 20.0, maxX = 282.0, maxY = 128.0},
             fontSizePt = 8.0,
             spec = {colorScale = VizScale.Sequential ColorPalette.plasma, minVal = 0.0, maxVal = 1.0, label = SOME "Plasma", orientation = Vertical}
           }
         in
           {
             widthPt = 356.0,
             heightPt = 148.0,
             background = SOME (#background th),
             root = Draw.Group [cb1, cb2, cb3]
           }
         end

     Example: `let val n = buildColorbar {book = FontBook.default (), theme = VizTheme.publication, rect = {minX = 0.0, minY = 0.0, maxX = 14.0, maxY = 100.0}, fontSizePt = 8.0, spec = {colorScale = VizScale.Sequential ColorPalette.viridis, minVal = 0.0, maxVal = 10.0, label = NONE, orientation = Vertical}} in case Draw.bounds n of Geom2d.Box _ => true | Geom2d.EmptyBox => false end` *)
  val buildColorbar : {
    book : FontBook.t,
    theme : VizTheme.t,
    rect : Geom2d.box,
    fontSizePt : real,
    spec : colorbar_spec
  } -> Draw.node

  (* `buildSizeLegend cfg` renders a nested bubble or node-size legend card at `#origin cfg`, returning its node and measured bounds.

     Example: `let val res = buildSizeLegend {book = FontBook.default (), theme = VizTheme.publication, origin = Geom2d.pt (0.0, 0.0), fontSizePt = 8.0, spec = {sizeScale = VizScale.AreaLinear, domain = (1.0, 100.0), radiusRangePt = (3.0, 15.0), values = [1.0, 25.0, 100.0], title = SOME "Size", fillColor = Color.fromRgb8 (140, 140, 140), strokeColor = Color.black}} in #widthPt res > 20.0 andalso #heightPt res > 20.0 end` *)
  val buildSizeLegend : {
    book : FontBook.t,
    theme : VizTheme.t,
    origin : Geom2d.point,
    fontSizePt : real,
    spec : size_legend_spec
  } -> {node : Draw.node, widthPt : real, heightPt : real}
end
