(* Immutable algebraic 2D scalable vector scene DAG, analytical bounds,
   geometric hit testing, and stroke flattening (docs/plans/lib/plot.md, M8). *)

(* Implements: DRAW *)
structure Draw :> DRAW =
struct
  structure G = Geom2d
  structure K = DrawKurbo

  datatype fill_rule = NonZero | EvenOdd

  datatype blend_mode =
      SrcOver
    | Multiply
    | Screen
    | Overlay
    | Darken
    | Lighten

  type gradient_stop = {offset : real, color : Color.t}

  datatype paint =
      Solid of Color.t
    | LinearGradient of {
        p0 : G.point,
        p1 : G.point,
        space : ColorPalette.interp_space,
        stops : gradient_stop list
      }
    | RadialGradient of {
        center : G.point,
        focal : G.point,
        radius : real,
        space : ColorPalette.interp_space,
        stops : gradient_stop list
      }
    | ImagePattern of {
        image : Image.t,
        transform : G.matrix,
        bilinear : bool
      }

  datatype mask_mode = MaskAlpha | MaskLuminance

  datatype node =
      Empty
    | Fill of {
        contours : G.segment list list,
        rule : fill_rule,
        paint : paint
      }
    | Stroke of {
        contours : G.segment list list,
        style : DrawPath.stroke_style,
        paint : paint
      }
    | FillAndStroke of {
        contours : G.segment list list,
        rule : fill_rule,
        fill : paint,
        style : DrawPath.stroke_style,
        stroke : paint
      }
    | GlyphRun of {
        origin : G.point,
        glyphs : FontShape.shaped_glyph list,
        paint : paint
      }
    | Paragraph of {
        origin : G.point,
        paragraph : FontLayout.paragraph,
        paint : paint
      }
    | Math of {
        origin : G.point,
        mathBox : FontMath.math_box,
        paint : paint
      }
    | Raster of {
        image : Image.t,
        dest : G.box,
        bilinear : bool
      }
    | Tagged of {id : int, role : string, child : node}
    | Group of node list
    | Transform of G.matrix * node
    | Clip of {contours : G.segment list list, rule : fill_rule, child : node}
    | Mask of {mode : mask_mode, mask : node, child : node}
    | Opacity of real * node
    | Blend of blend_mode * node

  type scene = {
    widthPt : real,
    heightPt : real,
    background : Color.t option,
    root : node
  }

  val maxSceneDepth : int = 256

  fun isFiniteMat ({a, b, c, d, e, f} : G.matrix) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.isFinite c
    andalso Real.isFinite d andalso Real.isFinite e andalso Real.isFinite f

  fun isFiniteBox ({minX, minY, maxX, maxY} : G.box) : bool =
    Real.isFinite minX andalso Real.isFinite minY
    andalso Real.isFinite maxX andalso Real.isFinite maxY

  fun normBox ({minX, minY, maxX, maxY} : G.box) : G.box = {
    minX = Real.min (minX, maxX),
    minY = Real.min (minY, maxY),
    maxX = Real.max (minX, maxX),
    maxY = Real.max (minY, maxY)
  }

  fun transformContours (m : G.matrix, contours : G.segment list list) : G.segment list list =
    if not (isFiniteMat m) then []
    else
      List.map (fn segs =>
        List.mapPartial (fn s =>
          if K.isFiniteSeg s then
            let val s' = G.transformSegment (m, s)
            in if K.isFiniteSeg s' then SOME s' else NONE end
          else NONE) segs) contours

  fun contoursBounds (m : G.matrix, contours : G.segment list list) : G.bbox =
    if not (isFiniteMat m) then G.EmptyBox
    else
      List.foldl (fn (segs, bb0) =>
        List.foldl (fn (s, bb) =>
          if not (K.isFiniteSeg s) then bb
          else
            let
              val s' = G.transformSegment (m, s)
            in
              if not (K.isFiniteSeg s') then bb
              else
                let val sb = G.segmentBounds s'
                in if isFiniteBox sb then G.unionBBox (bb, G.Box sb) else bb end
            end) bb0 segs) G.EmptyBox contours

  fun intersectBBox (G.EmptyBox, _) = G.EmptyBox
    | intersectBBox (_, G.EmptyBox) = G.EmptyBox
    | intersectBBox (G.Box a, G.Box b) =
        (case G.intersectBox (a, b) of
           NONE => G.EmptyBox
         | SOME c => G.Box c)

  fun glyphRunBounds (origin : G.point, glyphs : FontShape.shaped_glyph list) : G.bbox =
    if not (K.isFinitePt origin) then G.EmptyBox
    else
      let
        val m = FontShape.measureRun glyphs
      in
        case #bboxPt m of
          G.Box b =>
            G.Box {
              minX = #x origin + #minX b,
              maxX = #x origin + #maxX b,
              minY = #y origin - #maxY b,
              maxY = #y origin - #minY b
            }
        | G.EmptyBox =>
            if #advancePt m > 0.0 andalso (#ascentPt m + #descentPt m) > 0.0 then
              G.Box {
                minX = #x origin,
                maxX = #x origin + #advancePt m,
                minY = #y origin - #ascentPt m,
                maxY = #y origin + #descentPt m
              }
            else G.EmptyBox
      end

  fun paragraphBounds (origin : G.point, para : FontLayout.paragraph) : G.bbox =
    if not (K.isFinitePt origin) then G.EmptyBox
    else
      let
        val ox = #x origin
        val oy = #y origin
        fun lineBBox (ln : FontLayout.line, bb0) =
          let
            val baseY = oy + #baselineYPt ln
            fun addGlyph (g : FontLayout.positioned_glyph, bb) =
              let
                val fm = OpenType.metrics (#font g)
                val upm = Real.fromInt (Int.max (1, #unitsPerEm fm))
                val s = #sizePt g / upm
                val out = OpenTypeOutline.glyphOutline (#font g, #glyphId g)
              in
                case #bbox out of
                  G.Box gb =>
                    let
                      val gx = ox + #xPt g
                      val gy = baseY - #yPt g
                    in
                      G.unionBBox (bb, G.Box {
                        minX = gx + #minX gb * s,
                        maxX = gx + #maxX gb * s,
                        minY = gy - #maxY gb * s,
                        maxY = gy - #minY gb * s
                      })
                    end
                | G.EmptyBox => bb
              end
              handle OpenType.OpenTypeError _ => bb
            fun addRule (r : FontLayout.rule_box, bb) =
              if #widthPt r <= 0.0 orelse #heightPt r <= 0.0 then bb
              else
                let
                  val x0 = ox + #xPt r
                  val y1 = baseY - #yPt r
                  val y0 = y1 - #heightPt r
                in
                  G.unionBBox (bb, G.Box {minX = x0, minY = y0, maxX = x0 + #widthPt r, maxY = y1})
                end
            val bb1 = List.foldl addGlyph bb0 (#glyphs ln)
          in
            List.foldl addRule bb1 (#rules ln)
          end
        val tight = List.foldl lineBBox G.EmptyBox (#lines para)
      in
        case tight of
          G.Box _ => tight
        | G.EmptyBox =>
            if #widthPt para > 0.0 andalso #heightPt para > 0.0 then
              G.Box {minX = ox, minY = oy, maxX = ox + #widthPt para, maxY = oy + #heightPt para}
            else G.EmptyBox
      end

  fun mathBounds (origin : G.point, mb : FontMath.math_box) : G.bbox =
    if not (K.isFinitePt origin) then G.EmptyBox
    else
      let
        val outlines = FontMath.toOutlinesPt mb
        val toDown = G.mul (G.translate (#x origin, #y origin), G.scale (1.0, ~1.0))
        val tight = contoursBounds (toDown, outlines)
      in
        case tight of
          G.Box _ => tight
        | G.EmptyBox =>
            if #widthPt mb > 0.0 andalso (#ascentPt mb + #descentPt mb) > 0.0 then
              G.Box {
                minX = #x origin,
                maxX = #x origin + #widthPt mb,
                minY = #y origin - #ascentPt mb,
                maxY = #y origin + #descentPt mb
              }
            else G.EmptyBox
      end

  fun strokeBounds (m : G.matrix, style : DrawPath.stroke_style, contours : G.segment list list) : G.bbox =
    let
      val segCount = List.foldl (fn (c, n) => n + List.length c) 0 contours
    in
      if not (Real.isFinite (#widthPt style)) orelse #widthPt style <= 0.0 then G.EmptyBox
      else if segCount <= 4096 then
        contoursBounds (m, DrawPath.strokeToFill style contours)
      else
        let
          val factor =
            case #join style of
              DrawPath.JoinMiter lim => Real.max (1.0, if Real.isFinite lim then lim else 1.0)
            | _ => 1.0
          val pad = 0.5 * #widthPt style * factor
          val localBb = G.padBBox pad (contoursBounds (G.identity, contours))
        in
          G.applyBBox (m, localBb)
        end
    end

  fun boundsAt (depth : int, m : G.matrix, n : node) : G.bbox =
    if depth > maxSceneDepth orelse not (isFiniteMat m) then G.EmptyBox
    else
      case n of
        Empty => G.EmptyBox
      | Fill {contours, ...} => contoursBounds (m, contours)
      | Stroke {contours, style, ...} => strokeBounds (m, style, contours)
      | FillAndStroke {contours, style, ...} =>
          G.unionBBox (contoursBounds (m, contours), strokeBounds (m, style, contours))
      | GlyphRun {origin, glyphs, ...} => G.applyBBox (m, glyphRunBounds (origin, glyphs))
      | Paragraph {origin, paragraph, ...} => G.applyBBox (m, paragraphBounds (origin, paragraph))
      | Math {origin, mathBox, ...} => G.applyBBox (m, mathBounds (origin, mathBox))
      | Raster {dest, ...} =>
          if isFiniteBox dest then G.applyBBox (m, G.Box (normBox dest)) else G.EmptyBox
      | Tagged {child, ...} => boundsAt (depth + 1, m, child)
      | Group ns =>
          List.foldl (fn (c, acc) => G.unionBBox (acc, boundsAt (depth + 1, m, c))) G.EmptyBox ns
      | Transform (tm, child) =>
          if isFiniteMat tm then boundsAt (depth + 1, G.mul (m, tm), child) else G.EmptyBox
      | Clip {contours, child, ...} =>
          intersectBBox (contoursBounds (m, contours), boundsAt (depth + 1, m, child))
      | Mask {mask, child, ...} =>
          intersectBBox (boundsAt (depth + 1, m, mask), boundsAt (depth + 1, m, child))
      | Opacity (_, child) => boundsAt (depth + 1, m, child)
      | Blend (_, child) => boundsAt (depth + 1, m, child)

  fun bounds (n : node) : G.bbox = boundsAt (0, G.identity, n)

  (* ---- Geometric Hit Testing ---- *)

  fun flattenEdges (closeSubpath : bool, tol : real, contours : G.segment list list)
      : (real * real * real * real) list =
    let
      fun contourEdges (segs : G.segment list) =
        let
          fun collectPts ([], acc) = List.rev acc
            | collectPts (s :: rest, acc) =
                if not (K.isFiniteSeg s) then collectPts (rest, acc)
                else
                  let
                    val pts = G.flattenSegment (tol, s)
                    val ptsToAdd =
                      case (acc, pts) of
                        (_ :: _, _ :: tl) => tl
                      | _ => pts
                  in
                    collectPts (rest, List.revAppend (ptsToAdd, acc))
                  end
          val pts = collectPts (segs, [])
          fun toPairs ([], acc) = List.rev acc
            | toPairs ([_], acc) = List.rev acc
            | toPairs (p0 :: (rest as (p1 :: _)), acc) =
                toPairs (rest, (#x p0, #y p0, #x p1, #y p1) :: acc)
          val baseEdges = toPairs (pts, [])
        in
          if closeSubpath then
            case pts of
              first :: _ =>
                let
                  fun lastOf [x] = x
                    | lastOf (_ :: xs) = lastOf xs
                    | lastOf [] = first
                  val last = lastOf pts
                in
                  if G.dist (first, last) > 1.0e~9 then
                    baseEdges @ [(#x last, #y last, #x first, #y first)]
                  else baseEdges
                end
            | [] => []
          else baseEdges
        end
    in
      List.concat (List.map contourEdges contours)
    end

  fun windingNumber (pt : G.point, edges : (real * real * real * real) list) : int =
    let
      val px = #x pt
      val py = #y pt
      fun step ((x0, y0, x1, y1), w) =
        if y0 <= py then
          if y1 > py andalso (x1 - x0) * (py - y0) - (px - x0) * (y1 - y0) > 0.0 then w + 1
          else w
        else
          if y1 <= py andalso (x1 - x0) * (py - y0) - (px - x0) * (y1 - y0) < 0.0 then w - 1
          else w
    in
      List.foldl step 0 edges
    end

  fun pointInContours (rule : fill_rule, contours : G.segment list list, pt : G.point) : bool =
    let
      val edges = flattenEdges (true, 0.05, contours)
      val w = windingNumber (pt, edges)
    in
      case rule of
        NonZero => w <> 0
      | EvenOdd => (Int.abs w) mod 2 = 1
    end

  fun pointToSegDistSq (px : real, py : real, x0 : real, y0 : real, x1 : real, y1 : real) : real =
    let
      val dx = x1 - x0
      val dy = y1 - y0
      val lenSq = dx * dx + dy * dy
    in
      if lenSq <= 1.0e~18 then
        let val ex = px - x0; val ey = py - y0 in ex * ex + ey * ey end
      else
        let
          val tRaw = ((px - x0) * dx + (py - y0) * dy) / lenSq
          val t = if tRaw <= 0.0 then 0.0 else if tRaw >= 1.0 then 1.0 else tRaw
          val ex = px - (x0 + t * dx)
          val ey = py - (y0 + t * dy)
        in
          ex * ex + ey * ey
        end
    end

  fun pointNearEdges (pt : G.point, tol : real, edges : (real * real * real * real) list) : bool =
    let
      val tolSq = tol * tol
      val px = #x pt
      val py = #y pt
    in
      List.exists (fn (x0, y0, x1, y1) => pointToSegDistSq (px, py, x0, y0, x1, y1) <= tolSq) edges
    end

  fun hitBox (m : G.matrix, boxOpt : G.bbox, worldPt : G.point, tol : real) : bool =
    case boxOpt of
      G.EmptyBox => false
    | G.Box b =>
        let
          val nb = normBox b
        in
          case G.inverse m of
            SOME invM =>
              let
                val lp = G.applyPoint (invM, worldPt)
                (* Also check transformed box proximity for tolerance in world space *)
                val inLocal = G.containsPoint (nb, lp)
              in
                if inLocal then true
                else if tol <= 0.0 then false
                else
                  let
                    val rectContours = transformContours (m, DrawPath.rect nb)
                  in
                    pointNearEdges (worldPt, tol, flattenEdges (true, 0.2, rectContours))
                  end
              end
          | NONE => false
        end

  fun hitStroke (m : G.matrix, contours : G.segment list list,
                 style : DrawPath.stroke_style, worldPt : G.point, tol : real) : bool =
    if not (Real.isFinite (#widthPt style)) orelse #widthPt style <= 0.0 then false
    else
      let
        val filled = DrawPath.strokeToFill style contours
        val xFilled = transformContours (m, filled)
      in
        if pointInContours (NonZero, xFilled, worldPt) then true
        else if tol <= 0.0 then false
        else
          let
            val dashed =
              if List.null (#dash style) then contours
              else DrawPath.dashContours (#dash style, #dashOffset style) contours
            val xDashed = transformContours (m, dashed)
          in
            pointNearEdges (worldPt, tol, flattenEdges (false, 0.1, xDashed))
            orelse pointNearEdges (worldPt, tol, flattenEdges (true, 0.1, xFilled))
          end
      end

  fun dedupPreserveOrder (xs : int list) : int list =
    let
      fun mem (_, []) = false
        | mem (y, z :: zs) = (y = z) orelse mem (y, zs)
      fun loop ([], acc) = List.rev acc
        | loop (y :: ys, acc) =
            if mem (y, acc) then loop (ys, acc) else loop (ys, y :: acc)
    in
      loop (xs, [])
    end

  fun hitTest (sc : scene, pt : G.point, tolPt : real) : int list =
    if not (K.isFinitePt pt) orelse not (Real.isFinite tolPt) then []
    else
      let
        val tol = Real.max (0.0, tolPt)

        fun walk (depth : int, m : G.matrix, n : node) : bool * int list =
          if depth > maxSceneDepth orelse not (isFiniteMat m) then (false, [])
          else
            case n of
              Empty => (false, [])
            | Fill {contours, rule, ...} =>
                let
                  val xc = transformContours (m, contours)
                  val h = pointInContours (rule, xc, pt)
                in
                  (h, [])
                end
            | Stroke {contours, style, ...} =>
                (hitStroke (m, contours, style, pt, tol), [])
            | FillAndStroke {contours, rule, style, ...} =>
                let
                  val xc = transformContours (m, contours)
                  val h =
                    pointInContours (rule, xc, pt)
                    orelse hitStroke (m, contours, style, pt, tol)
                in
                  (h, [])
                end
            | GlyphRun {origin, glyphs, ...} =>
                (hitBox (m, glyphRunBounds (origin, glyphs), pt, tol), [])
            | Paragraph {origin, paragraph, ...} =>
                (hitBox (m, paragraphBounds (origin, paragraph), pt, tol), [])
            | Math {origin, mathBox, ...} =>
                (hitBox (m, mathBounds (origin, mathBox), pt, tol), [])
            | Raster {dest, ...} =>
                if isFiniteBox dest then
                  (hitBox (m, G.Box (normBox dest), pt, tol), [])
                else (false, [])
            | Tagged {id, child, ...} =>
                let
                  val (h, innerIds) = walk (depth + 1, m, child)
                in
                  if h then (true, innerIds @ [id]) else (false, [])
                end
            | Group ns =>
                (* Traverse in reverse paint order so topmost children appear first *)
                let
                  fun foldRev ([], anyHit, accRev) = (anyHit, accRev)
                    | foldRev (c :: rest, anyHit, accRev) =
                        let
                          val (h, ids) = walk (depth + 1, m, c)
                        in
                          foldRev (rest, anyHit orelse h, accRev @ ids)
                        end
                in
                  foldRev (List.rev ns, false, [])
                end
            | Transform (tm, child) =>
                if isFiniteMat tm then walk (depth + 1, G.mul (m, tm), child)
                else (false, [])
            | Clip {contours, rule, child} =>
                let
                  val xc = transformContours (m, contours)
                in
                  if pointInContours (rule, xc, pt) then
                    walk (depth + 1, m, child)
                  else
                    (false, [])
                end
            | Mask {child, ...} => walk (depth + 1, m, child)
            | Opacity (_, child) => walk (depth + 1, m, child)
            | Blend (_, child) => walk (depth + 1, m, child)

        val (_, rawIds) = walk (0, G.identity, #root sc)
      in
        dedupPreserveOrder rawIds
      end

  (* ---- Stroke Flattening & Convenience Transform Wrappers ---- *)

  fun flattenNode (depth : int, n : node) : node =
    if depth > maxSceneDepth then n
    else
      case n of
        Empty => Empty
      | Fill _ => n
      | Stroke {contours, style, paint} =>
          Fill {
            contours = DrawPath.strokeToFill style contours,
            rule = NonZero,
            paint = paint
          }
      | FillAndStroke {contours, rule, fill, style, stroke} =>
          Group [
            Fill {contours = contours, rule = rule, paint = fill},
            Fill {
              contours = DrawPath.strokeToFill style contours,
              rule = NonZero,
              paint = stroke
            }
          ]
      | GlyphRun _ => n
      | Paragraph _ => n
      | Math _ => n
      | Raster _ => n
      | Tagged {id, role, child} =>
          Tagged {id = id, role = role, child = flattenNode (depth + 1, child)}
      | Group ns =>
          Group (List.map (fn c => flattenNode (depth + 1, c)) ns)
      | Transform (m, child) =>
          Transform (m, flattenNode (depth + 1, child))
      | Clip {contours, rule, child} =>
          Clip {contours = contours, rule = rule, child = flattenNode (depth + 1, child)}
      | Mask {mode, mask, child} =>
          Mask {
            mode = mode,
            mask = flattenNode (depth + 1, mask),
            child = flattenNode (depth + 1, child)
          }
      | Opacity (a, child) => Opacity (a, flattenNode (depth + 1, child))
      | Blend (bm, child) => Blend (bm, flattenNode (depth + 1, child))

  fun flattenStrokes (sc : scene) : scene = {
    widthPt = #widthPt sc,
    heightPt = #heightPt sc,
    background = #background sc,
    root = flattenNode (0, #root sc)
  }

  fun translate (tx, ty) n = Transform (G.translate (tx, ty), n)
  fun scale (sx, sy) n = Transform (G.scale (sx, sy), n)
  fun rotateDeg deg n = Transform (G.rotateDeg deg, n)
end
