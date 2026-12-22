(* Immutable algebraic 2D scalable vector scene DAG with paint shaders,
   Porter-Duff / W3C SVG blend modes, clipping, masking, and rich text/math.

   Area: Graphics *)
signature DRAW =
sig
  (* ---- Types ---- *)

  (* Winding rule determining interior regions of filled and clipped paths. *)
  datatype fill_rule = datatype Geom2dRaster.fill_rule

  (* Compositing and W3C SVG separable blend modes evaluated in linear sRGB. *)
  datatype blend_mode =
      SrcOver  (* Standard Porter-Duff source-over compositing. *)
    | Multiply (* Multiplies source and backdrop linear RGB channels. *)
    | Screen   (* Inverts, multiplies, and reinverts source and backdrop channels. *)
    | Overlay  (* Applies Multiply on dark backdrops and Screen on bright backdrops. *)
    | Darken   (* Selects the darker linear RGB channel of source and backdrop. *)
    | Lighten  (* Selects the lighter linear RGB channel of source and backdrop. *)

  (* Single color stop at normalized position `offset` in `[0.0, 1.0]`. *)
  type gradient_stop = {offset : real, color : Color.t}

  (* Surface paint shader applied to filled, stroked, and text geometry. *)
  datatype paint =
      Solid of Color.t (* Uniform solid color paint. *)
    | LinearGradient of {
        p0 : Geom2d.point,
        p1 : Geom2d.point,
        space : ColorPalette.interp_space,
        stops : gradient_stop list
      } (* Linear gradient along axis `p0` to `p1` interpolated in `space`. *)
    | RadialGradient of {
        center : Geom2d.point,
        focal : Geom2d.point,
        radius : real,
        space : ColorPalette.interp_space,
        stops : gradient_stop list
      } (* Radial gradient centered at `center` with focal point `focal` and `radius`. *)
    | ImagePattern of {
        image : Image.t,
        transform : Geom2d.matrix,
        bilinear : bool
      } (* Repeating tiled raster image pattern with affine `transform` and optional bilinear filtering. *)

  (* Channel function converting a rendered mask subtree into scalar coverage. *)
  datatype mask_mode =
      MaskAlpha     (* Uses the mask subtree's alpha channel directly as coverage. *)
    | MaskLuminance (* Uses ITU-R BT.709 linear luminance weighted by alpha as coverage. *)

  (* Algebraic 2D scene graph node in top-down point coordinates. *)
  datatype node =
      Empty (* No-op node with empty bounds. *)
    | Fill of {
        contours : Geom2d.segment list list,
        rule : fill_rule,
        paint : paint
      } (* Filled vector contours under `rule` shaded with `paint`. *)
    | Stroke of {
        contours : Geom2d.segment list list,
        style : DrawPath.stroke_style,
        paint : paint
      } (* Stroked vector contours expanded with `style` and shaded with `paint`. *)
    | FillAndStroke of {
        contours : Geom2d.segment list list,
        rule : fill_rule,
        fill : paint,
        style : DrawPath.stroke_style,
        stroke : paint
      } (* Vector contours filled with `fill` then stroked on top with `stroke`. *)
    | GlyphRun of {
        origin : Geom2d.point,
        glyphs : FontShape.shaped_glyph list,
        paint : paint
      } (* Single-line shaped glyph run with baseline starting at `origin`. *)
    | Paragraph of {
        origin : Geom2d.point,
        paragraph : FontLayout.paragraph,
        paint : paint
      } (* Multi-line laid-out paragraph with top-left corner at `origin`. *)
    | Math of {
        origin : Geom2d.point,
        mathBox : FontMath.math_box,
        paint : paint
      } (* Laid-out OpenType MATH formula with baseline starting at `origin`. *)
    | Raster of {
        image : Image.t,
        dest : Geom2d.box,
        bilinear : bool
      } (* Raster image mapped into destination rectangle `dest`. *)
    | Tagged of {id : int, role : string, child : node} (* Semantic picking identity attached to `child` for `hitTest`. *)
    | Group of node list (* Ordered sequence of child nodes rendered back-to-front. *)
    | Transform of Geom2d.matrix * node (* Child node transformed by 2D affine matrix. *)
    | Clip of {contours : Geom2d.segment list list, rule : fill_rule, child : node} (* Child node clipped to vector `contours` under `rule`. *)
    | Mask of {mode : mask_mode, mask : node, child : node} (* Child node modulated by rendered `mask` subtree under `mode`. *)
    | Opacity of real * node (* Isolated group opacity multiplier in `[0.0, 1.0]` applied to `child`. *)
    | Blend of blend_mode * node (* Isolated group composited onto backdrop with `blend_mode`. *)
    | DropShadow of {
        dxPt : real,
        dyPt : real,
        blurRadiusPt : real,
        color : Color.t,
        child : node
      } (* Gaussian drop shadow rendered behind `child` offset by `(dxPt, dyPt)` with `blurRadiusPt`. *)

  (* Root 2D vector drawing canvas with point dimensions and optional background fill. *)
  type scene = {
    widthPt : real,
    heightPt : real,
    background : Color.t option,
    root : node
  }

  (* ---- Scene queries, picking, and transformations ---- *)

  (* `bounds n` computes the tight analytical axis-aligned bounding box of `n`.

     Example: `case bounds (Fill {contours = DrawPath.rect {minX = 2.0, minY = 3.0, maxX = 12.0, maxY = 18.0}, rule = NonZero, paint = Solid Color.black}) of Geom2d.Box b => Real.== (#minX b, 2.0) andalso Real.== (#maxY b, 18.0) | Geom2d.EmptyBox => false` *)
  val bounds : node -> Geom2d.bbox

  (* `hitTest (sc, pt, tolPt)` returns matching `Tagged` IDs at `pt` in topmost-first order.

     Honors nested `Transform` and `Clip` scopes, exact `NonZero`/`EvenOdd` inclusion on fills, and `tolPt` proximity on strokes.

     Example: `let val n = Tagged {id = 7, role = "box", child = Fill {contours = DrawPath.rect {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0}, rule = NonZero, paint = Solid Color.black}} val sc = {widthPt = 20.0, heightPt = 20.0, background = NONE, root = n} in hitTest (sc, Geom2d.pt (5.0, 5.0), 0.5) = [7] end` *)
  val hitTest : scene * Geom2d.point * real -> int list

  (* `flattenStrokes sc` rewrites all `Stroke` and `FillAndStroke` nodes in `sc` into `Fill` nodes.

     Uses `DrawPath.strokeToFill` so downstream backends see filled contours only.

     Example: `let val n = Stroke {contours = DrawPath.polyline (Vector.fromList [Geom2d.origin, Geom2d.pt (10.0, 0.0)]), style = DrawPath.defaultStroke, paint = Solid Color.black} val sc = flattenStrokes {widthPt = 20.0, heightPt = 20.0, background = NONE, root = n} in case #root sc of Fill _ => true | _ => false end` *)
  val flattenStrokes : scene -> scene

  (* `translate (tx, ty) n` wraps `n` in a translation `Transform` by `(tx, ty)`.

     Example: `case bounds (translate (5.0, 10.0) (Fill {contours = DrawPath.rect {minX = 0.0, minY = 0.0, maxX = 2.0, maxY = 3.0}, rule = NonZero, paint = Solid Color.black})) of Geom2d.Box b => Real.== (#minX b, 5.0) andalso Real.== (#maxY b, 13.0) | Geom2d.EmptyBox => false` *)
  val translate : real * real -> node -> node

  (* `scale (sx, sy) n` wraps `n` in a scaling `Transform` by `(sx, sy)`.

     Example: `case bounds (scale (2.0, 3.0) (Fill {contours = DrawPath.rect {minX = 1.0, minY = 1.0, maxX = 4.0, maxY = 5.0}, rule = NonZero, paint = Solid Color.black})) of Geom2d.Box b => Real.== (#maxX b, 8.0) andalso Real.== (#maxY b, 15.0) | Geom2d.EmptyBox => false` *)
  val scale : real * real -> node -> node

  (* `rotateDeg deg n` wraps `n` in a rotation `Transform` by `deg` degrees around the origin.

     Example: `case bounds (rotateDeg 90.0 (Fill {contours = DrawPath.rect {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 0.0}, rule = NonZero, paint = Solid Color.black})) of Geom2d.Box b => Real.abs (#maxY b - 10.0) < 1.0e~9 | Geom2d.EmptyBox => false` *)
  val rotateDeg : real -> node -> node

  (* `sortGradientStops stops` filters non-finite offsets, clamps offsets to `[0.0, 1.0]`, and stably sorts `stops` by offset.

     Example: `List.length (sortGradientStops [{offset = 1.5, color = Color.white}, {offset = 0.0 / 0.0, color = Color.transparent}, {offset = ~0.2, color = Color.black}]) = 2` *)
  val sortGradientStops : gradient_stop list -> (real * Color.t) list

  (* `labelHalo {haloColor, haloWidthPt, node}` wraps `node` with a soft background outline halo for legibility over edges.

     Extracts geometry and glyph outlines from `node` and strokes a `2.0 * haloWidthPt` rounded halo in `haloColor` behind `node`.

     Example: `case labelHalo {haloColor = Color.white, haloWidthPt = 1.5, node = Fill {contours = DrawPath.rect {minX = 0.0, minY = 0.0, maxX = 4.0, maxY = 4.0}, rule = NonZero, paint = Solid Color.black}} of Group _ => true | _ => false` *)
  val labelHalo : {haloColor : Color.t, haloWidthPt : real, node : node} -> node
end
