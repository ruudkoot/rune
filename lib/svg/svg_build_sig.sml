(* Ergonomic plotting and diagram builder DSL for constructing typed `Svg`
   documents with composable attribute modifiers and a collision-free `<defs>`
   ID registry.

   Modifiers have type `mod_fn = Svg.common -> Svg.common` and are applied
   left-to-right so later modifiers override earlier ones predictably, while
   transform modifiers (`translate`, `scale`, `rotate`, `rotateAround`,
   `matrix`, `transform`) compose in order and `cls` appends distinct class
   names. Paint-server, clipping, masking, filter, and marker reference helpers
   accept either bare IDs (`"grad-1"`) or `url(...)` references.

   Area: Graphics *)
signature SVG_BUILD =
sig
  (* ---- Composable element modifiers ---- *)

  (* A pure modifier transforming an element's `Svg.common` attributes. *)
  type mod_fn = Svg.common -> Svg.common

  (* `id s c` sets the `id` attribute of `c` to `s`.

     Example: `#id (id "box1" Svg.emptyCommon) = SOME "box1"` *)
  val id : string -> mod_fn

  (* `cls name c` appends CSS class `name` to `c` if non-empty and not already present.

     Example: `#classes (cls "dot" (cls "dot" Svg.emptyCommon)) = ["dot"]` *)
  val cls : string -> mod_fn

  (* `classes names c` appends each class name in `names` to `c` left-to-right without duplicates.

     Example: `#classes (classes ["a", "b", "a"] Svg.emptyCommon) = ["a", "b"]` *)
  val classes : string list -> mod_fn

  (* `fill p c` sets the `fill` paint of `c` to `p`.

     Example: `case #fill (#style (fill SvgStyle.PaintCurrentColor Svg.emptyCommon)) of SOME SvgStyle.PaintCurrentColor => true | _ => false` *)
  val fill : SvgStyle.paint -> mod_fn

  (* `fillColor col c` sets the `fill` paint of `c` to solid color `col`.

     Example: `case #fill (#style (fillColor Color.black Svg.emptyCommon)) of SOME (SvgStyle.PaintColor _) => true | _ => false` *)
  val fillColor : Color.t -> mod_fn

  (* `fillHex s c` parses CSS color string `s` via `Color.parse` and sets it as the `fill` of `c`.

     Raises: `Svg.SvgError` with code `"SVG-INVALID-COLOR"` if `s` is not a valid color.

     Example: `case #fill (#style (fillHex "#336699" Svg.emptyCommon)) of SOME (SvgStyle.PaintColor col) => Color.toHex col = "#336699" | _ => false` *)
  val fillHex : string -> mod_fn

  (* `fillRef idStr c` sets the `fill` paint of `c` to `url(#idStr)` paint server reference.

     Example: `case #fill (#style (fillRef "grad1" Svg.emptyCommon)) of SOME (SvgStyle.PaintServer {iri = "#grad1", fallback = NONE}) => true | _ => false` *)
  val fillRef : string -> mod_fn

  (* `noFill c` sets the `fill` paint of `c` to `none`.

     Example: `case #fill (#style (noFill Svg.emptyCommon)) of SOME SvgStyle.PaintNone => true | _ => false` *)
  val noFill : mod_fn

  (* `fillOpacity a c` sets `fill-opacity` of `c` to `a`.

     Example: `case #fillOpacity (#style (fillOpacity 0.5 Svg.emptyCommon)) of SOME v => Real.== (v, 0.5) | NONE => false` *)
  val fillOpacity : real -> mod_fn

  (* `fillRule r c` sets `fill-rule` of `c` to `r`.

     Example: `#fillRule (#style (fillRule SvgStyle.EvenOdd Svg.emptyCommon)) = SOME SvgStyle.EvenOdd` *)
  val fillRule : SvgStyle.fill_rule -> mod_fn

  (* `stroke p c` sets the `stroke` paint of `c` to `p`.

     Example: `case #stroke (#style (stroke SvgStyle.PaintNone Svg.emptyCommon)) of SOME SvgStyle.PaintNone => true | _ => false` *)
  val stroke : SvgStyle.paint -> mod_fn

  (* `strokeColor col c` sets the `stroke` paint of `c` to solid color `col`.

     Example: `case #stroke (#style (strokeColor Color.white Svg.emptyCommon)) of SOME (SvgStyle.PaintColor _) => true | _ => false` *)
  val strokeColor : Color.t -> mod_fn

  (* `strokeHex s c` parses CSS color string `s` via `Color.parse` and sets it as the `stroke` of `c`.

     Raises: `Svg.SvgError` with code `"SVG-INVALID-COLOR"` if `s` is not a valid color.

     Example: `case #stroke (#style (strokeHex "#ff0000" Svg.emptyCommon)) of SOME (SvgStyle.PaintColor col) => Color.toHex col = "#ff0000" | _ => false` *)
  val strokeHex : string -> mod_fn

  (* `strokeWidth w c` sets `stroke-width` of `c` to `w` user units.

     Example: `Option.isSome (#strokeWidth (#style (strokeWidth 2.5 Svg.emptyCommon)))` *)
  val strokeWidth : real -> mod_fn

  (* `strokeOpacity a c` sets `stroke-opacity` of `c` to `a`.

     Example: `case #strokeOpacity (#style (strokeOpacity 0.75 Svg.emptyCommon)) of SOME v => Real.== (v, 0.75) | NONE => false` *)
  val strokeOpacity : real -> mod_fn

  (* `linecap lc c` sets `stroke-linecap` of `c` to `lc`.

     Example: `#strokeLinecap (#style (linecap SvgStyle.RoundCap Svg.emptyCommon)) = SOME SvgStyle.RoundCap` *)
  val linecap : SvgStyle.linecap -> mod_fn

  (* `linejoin lj c` sets `stroke-linejoin` of `c` to `lj`.

     Example: `#strokeLinejoin (#style (linejoin SvgStyle.RoundJoin Svg.emptyCommon)) = SOME SvgStyle.RoundJoin` *)
  val linejoin : SvgStyle.linejoin -> mod_fn

  (* `dash lengths c` sets `stroke-dasharray` of `c` to `lengths` in user units.

     Example: `Option.map List.length (#strokeDasharray (#style (dash [4.0, 2.0] Svg.emptyCommon))) = SOME 2` *)
  val dash : real list -> mod_fn

  (* `dashOffset off c` sets `stroke-dashoffset` of `c` to `off` user units.

     Example: `Option.isSome (#strokeDashoffset (#style (dashOffset 1.5 Svg.emptyCommon)))` *)
  val dashOffset : real -> mod_fn

  (* `opacity a c` sets `opacity` of `c` to `a`.

     Example: `case #opacity (#style (opacity 0.4 Svg.emptyCommon)) of SOME v => Real.== (v, 0.4) | NONE => false` *)
  val opacity : real -> mod_fn

  (* `paintOrder steps c` sets SVG 2 `paint-order` of `c` to `steps`.

     Example: `#paintOrder (#style (paintOrder [SvgStyle.StepStroke, SvgStyle.StepFill] Svg.emptyCommon)) = SOME [SvgStyle.StepStroke, SvgStyle.StepFill]` *)
  val paintOrder : SvgStyle.paint_step list -> mod_fn

  (* `nonScalingStroke c` sets `vector-effect` of `c` to `non-scaling-stroke`.

     Example: `#vectorEffect (#style (nonScalingStroke Svg.emptyCommon)) = SOME SvgStyle.NonScalingStroke` *)
  val nonScalingStroke : mod_fn

  (* `translate (dx, dy) c` appends `translate(dx dy)` to `#transform c`.

     Example: `List.length (#transform (translate (5.0, 10.0) Svg.emptyCommon)) = 1` *)
  val translate : real * real -> mod_fn

  (* `scale (sx, sy) c` appends `scale(sx sy)` to `#transform c`.

     Example: `List.length (#transform (scale (2.0, 3.0) Svg.emptyCommon)) = 1` *)
  val scale : real * real -> mod_fn

  (* `rotate deg c` appends `rotate(deg)` around the origin to `#transform c`.

     Example: `List.length (#transform (rotate 45.0 Svg.emptyCommon)) = 1` *)
  val rotate : real -> mod_fn

  (* `rotateAround (deg, cx, cy) c` appends `rotate(deg cx cy)` around `(cx, cy)` to `#transform c`.

     Example: `List.length (#transform (rotateAround (90.0, 10.0, 20.0) Svg.emptyCommon)) = 1` *)
  val rotateAround : real * real * real -> mod_fn

  (* `matrix m c` appends explicit 2D affine matrix `m` to `#transform c`.

     Example: `List.length (#transform (matrix Geom2d.identity Svg.emptyCommon)) = 1` *)
  val matrix : Geom2d.matrix -> mod_fn

  (* `transform ts c` appends transform list `ts` to `#transform c`.

     Example: `List.length (#transform (transform (SvgTransform.parse "translate(1 2) scale(3)") Svg.emptyCommon)) = 2` *)
  val transform : SvgTransform.t -> mod_fn

  (* `markerStart idStr c` sets `marker-start` of `c`, normalizing bare IDs to `"url(#id)"`.

     Example: `#markerStart (#style (markerStart "arrow" Svg.emptyCommon)) = SOME "url(#arrow)"` *)
  val markerStart : string -> mod_fn

  (* `markerMid idStr c` sets `marker-mid` of `c`, normalizing bare IDs to `"url(#id)"`.

     Example: `#markerMid (#style (markerMid "dot" Svg.emptyCommon)) = SOME "url(#dot)"` *)
  val markerMid : string -> mod_fn

  (* `markerEnd idStr c` sets `marker-end` of `c`, normalizing bare IDs to `"url(#id)"`.

     Example: `#markerEnd (#style (markerEnd "url(#arrow)" Svg.emptyCommon)) = SOME "url(#arrow)"` *)
  val markerEnd : string -> mod_fn

  (* `clipPath idStr c` sets `clip-path` of `c`, normalizing bare IDs to `"url(#id)"`.

     Example: `#clipPath (#style (clipPath "clip-1" Svg.emptyCommon)) = SOME "url(#clip-1)"` *)
  val clipPath : string -> mod_fn

  (* `mask idStr c` sets `mask` of `c`, normalizing bare IDs to `"url(#id)"`.

     Example: `#mask (#style (mask "m1" Svg.emptyCommon)) = SOME "url(#m1)"` *)
  val mask : string -> mod_fn

  (* `filter idStr c` sets `filter` of `c`, normalizing bare IDs to `"url(#id)"`.

     Example: `#filter (#style (filter "shadow" Svg.emptyCommon)) = SOME "url(#shadow)"` *)
  val filter : string -> mod_fn

  (* `fontFamily fam c` sets `font-family` of `c` to `fam`.

     Example: `#fontFamily (#style (fontFamily "sans-serif" Svg.emptyCommon)) = SOME "sans-serif"` *)
  val fontFamily : string -> mod_fn

  (* `fontSize px c` sets `font-size` of `c` to `px` pixels.

     Example: `Option.isSome (#fontSize (#style (fontSize 14.0 Svg.emptyCommon)))` *)
  val fontSize : real -> mod_fn

  (* `fontWeight w c` sets `font-weight` of `c` to `w`.

     Example: `#fontWeight (#style (fontWeight "bold" Svg.emptyCommon)) = SOME "bold"` *)
  val fontWeight : string -> mod_fn

  (* `anchorStart c` sets `text-anchor` of `c` to `start`.

     Example: `#textAnchor (#style (anchorStart Svg.emptyCommon)) = SOME SvgStyle.AnchorStart` *)
  val anchorStart : mod_fn

  (* `anchorMiddle c` sets `text-anchor` of `c` to `middle`.

     Example: `#textAnchor (#style (anchorMiddle Svg.emptyCommon)) = SOME SvgStyle.AnchorMiddle` *)
  val anchorMiddle : mod_fn

  (* `anchorEnd c` sets `text-anchor` of `c` to `end`.

     Example: `#textAnchor (#style (anchorEnd Svg.emptyCommon)) = SOME SvgStyle.AnchorEnd` *)
  val anchorEnd : mod_fn

  (* `baselineMiddle c` sets `dominant-baseline` of `c` to `middle`.

     Example: `#dominantBaseline (#style (baselineMiddle Svg.emptyCommon)) = SOME SvgStyle.BaselineMiddle` *)
  val baselineMiddle : mod_fn

  (* `baselineCentral c` sets `dominant-baseline` of `c` to `central`.

     Example: `#dominantBaseline (#style (baselineCentral Svg.emptyCommon)) = SOME SvgStyle.BaselineCentral` *)
  val baselineCentral : mod_fn

  (* `baselineHanging c` sets `dominant-baseline` of `c` to `hanging`.

     Example: `#dominantBaseline (#style (baselineHanging Svg.emptyCommon)) = SOME SvgStyle.BaselineHanging` *)
  val baselineHanging : mod_fn

  (* `ariaLabel label c` sets `aria-label` of `c` to `label`.

     Example: `#ariaLabel (ariaLabel "Sales chart" Svg.emptyCommon) = SOME "Sales chart"` *)
  val ariaLabel : string -> mod_fn

  (* `role r c` sets the ARIA `role` attribute of `c` to `r`.

     Example: `#role (role "img" Svg.emptyCommon) = SOME "img"` *)
  val role : string -> mod_fn

  (* `data (k, v) c` sets a `data-*` attribute `(k, v)` on `c`, replacing any prior value for `k`.

     Example: `#dataAttrs (data ("series", "A") Svg.emptyCommon) = [("series", "A")]` *)
  val data : string * string -> mod_fn

  (* `rawAttr (k, v) c` attaches an unnamespaced XML attribute `(k, v)` to `#extraAttrs c`.

     Example: `List.length (#extraAttrs (rawAttr ("shape-rendering", "crispEdges") Svg.emptyCommon)) = 1` *)
  val rawAttr : string * string -> mod_fn

  (* ---- Document, container, shape, text, and paint-server constructors ---- *)

  (* `doc {width, height} nodes` constructs an SVG 2 document sized `width` by `height` with matching `viewBox` starting at `(0, 0)`.

     Example: `List.length (#children (#root (doc {width = 100.0, height = 50.0} [rect [fillHex "#000"] {x = 0.0, y = 0.0, width = 10.0, height = 10.0}]))) = 1` *)
  val doc : {width : real, height : real} -> Svg.node list -> Svg.document

  (* `docViewBox {width, height, viewBox} nodes` constructs an SVG 2 document with explicit `viewBox` and optional `width` and `height`.

     Example: `Option.isSome (#viewBox (#root (docViewBox {width = NONE, height = NONE, viewBox = {minX = 0.0, minY = 0.0, width = 200.0, height = 100.0}} [])))` *)
  val docViewBox :
    {width : real option, height : real option, viewBox : Svg.view_box} ->
    Svg.node list -> Svg.document

  (* `g mods nodes` constructs a `<g>` group element with modifiers `mods` and child elements `nodes`.

     Example: `case g [id "layer1"] [] of Svg.Group {common, ...} => #id common = SOME "layer1" | _ => false` *)
  val g : mod_fn list -> Svg.node list -> Svg.node

  (* `defs nodes` constructs a `<defs>` container holding reusable definitions `nodes`.

     Example: `case defs [] of Svg.Defs _ => true | _ => false` *)
  val defs : Svg.node list -> Svg.node

  (* `symbol mods vb nodes` constructs a `<symbol>` with modifiers `mods`, `viewBox` `vb`, and children `nodes`.

     Example: `case symbol [id "icon"] {minX = 0.0, minY = 0.0, width = 16.0, height = 16.0} [] of Svg.Symbol {common, ...} => #id common = SOME "icon" | _ => false` *)
  val symbol : mod_fn list -> Svg.view_box -> Svg.node list -> Svg.node

  (* `use mods {href, x, y}` constructs a `<use>` instance at `(x, y)` referencing `href`.

     Example: `case use [] {href = "#icon", x = 10.0, y = 20.0} of Svg.Use {href = "#icon", ...} => true | _ => false` *)
  val use : mod_fn list -> {href : string, x : real, y : real} -> Svg.node

  (* `anchor mods href nodes` constructs an `<a>` hyperlink element targeting `href` around `nodes`.

     Example: `case anchor [] "https://example.org" [] of Svg.Anchor {href = SOME "https://example.org", ...} => true | _ => false` *)
  val anchor : mod_fn list -> string -> Svg.node list -> Svg.node

  (* `rect mods {x, y, width, height}` constructs a sharp `<rect>` shape with modifiers `mods`.

     Example: `case rect [fillColor Color.black] {x = 1.0, y = 2.0, width = 10.0, height = 5.0} of Svg.Shape {shape = Svg.Rect _, ...} => true | _ => false` *)
  val rect : mod_fn list -> {x : real, y : real, width : real, height : real} -> Svg.node

  (* `roundedRect mods {x, y, width, height, rx, ry}` constructs a rounded `<rect>` shape with corner radii `(rx, ry)`.

     Example: `case roundedRect [] {x = 0.0, y = 0.0, width = 20.0, height = 10.0, rx = 3.0, ry = 3.0} of Svg.Shape {shape = Svg.Rect {rx = SOME _, ry = SOME _, ...}, ...} => true | _ => false` *)
  val roundedRect : mod_fn list -> {x : real, y : real, width : real, height : real, rx : real, ry : real} -> Svg.node

  (* `circle mods {cx, cy, r}` constructs a `<circle>` centered at `(cx, cy)` with radius `r`.

     Example: `case circle [] {cx = 5.0, cy = 6.0, r = 3.0} of Svg.Shape {shape = Svg.Circle _, ...} => true | _ => false` *)
  val circle : mod_fn list -> {cx : real, cy : real, r : real} -> Svg.node

  (* `ellipse mods {cx, cy, rx, ry}` constructs an `<ellipse>` centered at `(cx, cy)` with radii `(rx, ry)`.

     Example: `case ellipse [] {cx = 5.0, cy = 6.0, rx = 4.0, ry = 2.0} of Svg.Shape {shape = Svg.Ellipse _, ...} => true | _ => false` *)
  val ellipse : mod_fn list -> {cx : real, cy : real, rx : real, ry : real} -> Svg.node

  (* `line mods {x1, y1, x2, y2}` constructs a `<line>` segment from `(x1, y1)` to `(x2, y2)`.

     Example: `case line [strokeColor Color.black] {x1 = 0.0, y1 = 0.0, x2 = 10.0, y2 = 10.0} of Svg.Shape {shape = Svg.Line _, ...} => true | _ => false` *)
  val line : mod_fn list -> {x1 : real, y1 : real, x2 : real, y2 : real} -> Svg.node

  (* `polyline mods pts` constructs an open `<polyline>` through vertices `pts`.

     Example: `case polyline [noFill] [Geom2d.pt (0.0, 0.0), Geom2d.pt (10.0, 5.0)] of Svg.Shape {shape = Svg.Polyline _, ...} => true | _ => false` *)
  val polyline : mod_fn list -> Geom2d.point list -> Svg.node

  (* `polygon mods pts` constructs a closed `<polygon>` through vertices `pts`.

     Example: `case polygon [] [Geom2d.pt (0.0, 0.0), Geom2d.pt (10.0, 0.0), Geom2d.pt (5.0, 8.0)] of Svg.Shape {shape = Svg.Polygon _, ...} => true | _ => false` *)
  val polygon : mod_fn list -> Geom2d.point list -> Svg.node

  (* `path mods d` constructs a `<path>` element from command list `d`.

     Example: `case path [] (SvgPath.parse "M 0 0 L 10 10") of Svg.Shape {shape = Svg.Path _, ...} => true | _ => false` *)
  val path : mod_fn list -> SvgPath.t -> Svg.node

  (* `text mods {x, y} s` constructs a `<text>` element at `(x, y)` containing plain text `s`.

     Example: `case text [anchorMiddle] {x = 50.0, y = 20.0} "Title" of Svg.Text {children = [Svg.TextChars "Title"], ...} => true | _ => false` *)
  val text : mod_fn list -> {x : real, y : real} -> string -> Svg.node

  (* `textSpans mods {x, y} spans` constructs a `<text>` element at `(x, y)` with structured `text_child` spans.

     Example: `case textSpans [] {x = 0.0, y = 10.0} [tspan [fontWeight "bold"] "A", tspan [] "B"] of Svg.Text {children, ...} => List.length children = 2 | _ => false` *)
  val textSpans : mod_fn list -> {x : real, y : real} -> Svg.text_child list -> Svg.node

  (* `tspan mods s` constructs a `<tspan>` text child with modifiers `mods` and text `s`.

     Example: `case tspan [fillHex "#333"] "hi" of Svg.TSpan {children = [Svg.TextChars "hi"], ...} => true | _ => false` *)
  val tspan : mod_fn list -> string -> Svg.text_child

  (* `title s` constructs an accessible `<title>` element with text `s`.

     Example: `case title "Chart" of Svg.Title {text = "Chart", ...} => true | _ => false` *)
  val title : string -> Svg.node

  (* `desc s` constructs an accessible `<desc>` element with text `s`.

     Example: `case desc "Monthly totals" of Svg.Desc {text = "Monthly totals", ...} => true | _ => false` *)
  val desc : string -> Svg.node

  (* `styleSheet css` constructs a `<style>` element with parsed CSS rules from `css`.

     Example: `case styleSheet "rect { fill: red; }" of Svg.StyleSheet {sheet, ...} => List.length sheet = 1 | _ => false` *)
  val styleSheet : string -> Svg.node

  (* `linearGradient {id, x1, y1, x2, y2, stops}` constructs a `<linearGradient>` with color stops `(offset, color)`.

     Example: `case linearGradient {id = "g1", x1 = 0.0, y1 = 0.0, x2 = 1.0, y2 = 0.0, stops = [(0.0, Color.black), (1.0, Color.white)]} of Svg.LinearGradient {stops, ...} => List.length stops = 2 | _ => false` *)
  val linearGradient :
    {id : string, x1 : real, y1 : real, x2 : real, y2 : real,
     stops : (real * Color.t) list} -> Svg.node

  (* `radialGradient {id, cx, cy, r, stops}` constructs a `<radialGradient>` with color stops `(offset, color)`.

     Example: `case radialGradient {id = "rg1", cx = 0.5, cy = 0.5, r = 0.5, stops = [(0.0, Color.white), (1.0, Color.black)]} of Svg.RadialGradient {stops, ...} => List.length stops = 2 | _ => false` *)
  val radialGradient :
    {id : string, cx : real, cy : real, r : real,
     stops : (real * Color.t) list} -> Svg.node

  (* `arrowMarker {id, size, paint, bidirectional}` constructs a triangular right-pointing arrowhead `<marker>`.

     Uses `OrientAutoStartReverse` when `bidirectional` is `true` and
     `OrientAuto` otherwise, with `refX` and `refY` centered on the `size` by
     `size` marker box.

     Example: `case arrowMarker {id = "arr", size = 10.0, paint = SvgStyle.PaintColor Color.black, bidirectional = true} of Svg.Marker {orient = SOME Svg.OrientAutoStartReverse, ...} => true | _ => false` *)
  val arrowMarker :
    {id : string, size : real, paint : SvgStyle.paint, bidirectional : bool} -> Svg.node

  (* `clipRect {id, x, y, width, height}` constructs a `<clipPath>` containing a single clipping `<rect>`.

     Example: `case clipRect {id = "c1", x = 0.0, y = 0.0, width = 100.0, height = 50.0} of Svg.ClipPath {children = [_], ...} => true | _ => false` *)
  val clipRect : {id : string, x : real, y : real, width : real, height : real} -> Svg.node

  (* `dropShadowFilter {id, dx, dy, stdDeviation, color}` constructs a `<filter>` with an SVG 2 `<feDropShadow>` primitive.

     Example: `case dropShadowFilter {id = "sh", dx = 2.0, dy = 2.0, stdDeviation = 3.0, color = Color.black} of Svg.Filter {primitives = [Svg.FeDropShadow _], ...} => true | _ => false` *)
  val dropShadowFilter :
    {id : string, dx : real, dy : real, stdDeviation : real,
     color : Color.t} -> Svg.node

  (* ---- Pure collision-free <defs> ID registry ---- *)

  (* Immutable builder accumulating reusable `<defs>` entries with deterministic collision-free XML `NCName` IDs. *)
  type defs_builder

  (* An empty `defs_builder` containing no definitions.

     Example: `List.null (defsNodes emptyDefs)` *)
  val emptyDefs : defs_builder

  (* `addDef prefix mk b` mints a fresh collision-free `NCName` ID starting with `prefix`, builds `mk id`, and appends it to `b`.

     Example: `let val (id1, b1) = addDef "clip" (fn i => clipRect {id = i, x = 0.0, y = 0.0, width = 10.0, height = 10.0}) emptyDefs val (id2, _) = addDef "clip" (fn i => clipRect {id = i, x = 0.0, y = 0.0, width = 5.0, height = 5.0}) b1 in id1 = "clip-1" andalso id2 = "clip-2" end` *)
  val addDef : string -> (string -> Svg.node) -> defs_builder -> string * defs_builder

  (* `addClipRect {x, y, width, height} b` registers a rectangular `<clipPath>` in `b` and returns its minted ID.

     Example: `let val (cid, b1) = addClipRect {x = 0.0, y = 0.0, width = 50.0, height = 50.0} emptyDefs in cid = "clip-1" andalso List.length (defsNodes b1) = 1 end` *)
  val addClipRect :
    {x : real, y : real, width : real, height : real} ->
    defs_builder -> string * defs_builder

  (* `addLinearGradient {x1, y1, x2, y2, stops} b` registers a `<linearGradient>` in `b` and returns its `PaintServer` paint reference.

     Example: `let val (p, b1) = addLinearGradient {x1 = 0.0, y1 = 0.0, x2 = 1.0, y2 = 0.0, stops = [(0.0, Color.black), (1.0, Color.white)]} emptyDefs in (case p of SvgStyle.PaintServer {iri = "#grad-1", fallback = NONE} => true | _ => false) andalso List.length (defsNodes b1) = 1 end` *)
  val addLinearGradient :
    {x1 : real, y1 : real, x2 : real, y2 : real, stops : (real * Color.t) list} ->
    defs_builder -> SvgStyle.paint * defs_builder

  (* `addArrowMarker {size, paint, bidirectional} b` registers an arrowhead `<marker>` in `b` and returns its minted ID.

     Example: `let val (mid, b1) = addArrowMarker {size = 8.0, paint = SvgStyle.PaintColor Color.black, bidirectional = false} emptyDefs in mid = "arrow-1" andalso List.length (defsNodes b1) = 1 end` *)
  val addArrowMarker :
    {size : real, paint : SvgStyle.paint, bidirectional : bool} ->
    defs_builder -> string * defs_builder

  (* `defsNodes b` returns all registered `<defs>` child nodes in registration order.

     Example: `List.length (defsNodes (#2 (addClipRect {x = 0.0, y = 0.0, width = 10.0, height = 10.0} emptyDefs))) = 1` *)
  val defsNodes : defs_builder -> Svg.node list

  (* `buildDoc spec b nodes` builds an SVG 2 document with `spec`, prepending `<defs>` before `nodes` whenever `b` is non-empty.

     Example: `let val (_, b1) = addClipRect {x = 0.0, y = 0.0, width = 10.0, height = 10.0} emptyDefs val d = buildDoc {width = SOME 100.0, height = SOME 100.0, viewBox = {minX = 0.0, minY = 0.0, width = 100.0, height = 100.0}} b1 [circle [] {cx = 50.0, cy = 50.0, r = 10.0}] in List.length (#children (#root d)) = 2 end` *)
  val buildDoc :
    {width : real option, height : real option, viewBox : Svg.view_box} ->
    defs_builder -> Svg.node list -> Svg.document
end
