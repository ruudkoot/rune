(* Immutable algebraic 2D scalable vector scene DAG, analytical bounds,
   geometric hit testing, and stroke flattening (docs/plans/lib/plot.md, M8). *)

(* Implements: DRAW *)
structure Draw :> DRAW =
struct
  structure G = Geom2d
  structure K = DrawKurbo

  datatype fill_rule = datatype Geom2dRaster.fill_rule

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
    | DropShadow of {
        dxPt : real,
        dyPt : real,
        blurRadiusPt : real,
        color : Color.t,
        child : node
      }

  type scene = {
    widthPt : real,
    heightPt : real,
    background : Color.t option,
    root : node
  }

  val maxSceneDepth : int = 256

  val isFiniteMat = G.isFiniteMatrix

  fun isFiniteBox ({minX, minY, maxX, maxY} : G.box) : bool =
    Real.isFinite minX andalso Real.isFinite minY
    andalso Real.isFinite maxX andalso Real.isFinite maxY

  fun normBox ({minX, minY, maxX, maxY} : G.box) : G.box = {
    minX = Real.min (minX, maxX),
    minY = Real.min (minY, maxY),
    maxX = Real.max (minX, maxX),
    maxY = Real.max (minY, maxY)
  }

  val transformContours = G.transformContours

  fun contoursBounds (m : G.matrix, contours : G.segment list list) : G.bbox =
    G.contoursBounds (G.transformContours (m, contours))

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
              if not (Real.isFinite (#sizePt g)) orelse #sizePt g <= 0.0
                 orelse not (Real.isFinite (#xPt g)) orelse not (Real.isFinite (#yPt g)) then bb
              else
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
                        val b : G.box = {
                          minX = gx + #minX gb * s,
                          maxX = gx + #maxX gb * s,
                          minY = gy - #maxY gb * s,
                          maxY = gy - #minY gb * s
                        }
                      in
                        if isFiniteBox b then G.unionBBox (bb, G.Box b) else bb
                      end
                  | G.EmptyBox => bb
                end
                handle OpenType.OpenTypeError _ => bb
            fun addRule (r : FontLayout.rule_box, bb) =
              if not (Real.isFinite (#widthPt r)) orelse not (Real.isFinite (#heightPt r))
                 orelse not (Real.isFinite (#xPt r)) orelse not (Real.isFinite (#yPt r))
                 orelse #widthPt r <= 0.0 orelse #heightPt r <= 0.0 then bb
              else
                let
                  val x0 = ox + #xPt r
                  val y1 = baseY - #yPt r
                  val y0 = y1 - #heightPt r
                  val b : G.box = {minX = x0, minY = y0, maxX = x0 + #widthPt r, maxY = y1}
                in
                  if isFiniteBox b then G.unionBBox (bb, G.Box b) else bb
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
      | DropShadow {dxPt, dyPt, blurRadiusPt, child, ...} =>
          let
            val childWorld = boundsAt (depth + 1, m, child)
          in
            case childWorld of
              G.EmptyBox => G.EmptyBox
            | G.Box b =>
                if Real.isFinite dxPt andalso Real.isFinite dyPt andalso Real.isFinite blurRadiusPt then
                  let
                    val pad = 3.0 * Real.max (0.0, blurRadiusPt)
                    val dxW = #a m * dxPt + #c m * dyPt
                    val dyW = #b m * dxPt + #d m * dyPt
                    val padX = pad * (Real.abs (#a m) + Real.abs (#c m))
                    val padY = pad * (Real.abs (#b m) + Real.abs (#d m))
                    val sb : G.box = {
                      minX = #minX b + dxW - padX,
                      minY = #minY b + dyW - padY,
                      maxX = #maxX b + dxW + padX,
                      maxY = #maxY b + dyW + padY
                    }
                  in
                    if isFiniteBox sb then G.unionBBox (childWorld, G.Box sb)
                    else childWorld
                  end
                else childWorld
          end

  fun bounds (n : node) : G.bbox = boundsAt (0, G.identity, n)

  (* ---- Geometric Hit Testing (via Geom2d helpers) ---- *)

  fun flattenOpenEdges (tol : real, contours : G.segment list list) : (G.point * G.point) list =
    let
      fun contourEdges (segs : G.segment list, acc : (G.point * G.point) list) =
        let
          fun collectPts ([], ptsRev) = List.rev ptsRev
            | collectPts (s :: rest, ptsRev) =
                if not (K.isFiniteSeg s) then collectPts (rest, ptsRev)
                else
                  let
                    val pts = G.flattenSegment (tol, s)
                    val ptsToAdd =
                      case (ptsRev, pts) of
                        (prev :: _, first :: tl) =>
                          if G.dist (prev, first) <= 1.0e~12 then tl else pts
                      | _ => pts
                  in
                    collectPts (rest, List.revAppend (ptsToAdd, ptsRev))
                  end
          fun toPairs ([], a) = a
            | toPairs ([_], a) = a
            | toPairs (p0 :: (rest as (p1 :: _)), a) = toPairs (rest, (p0, p1) :: a)
        in
          toPairs (collectPts (segs, []), acc)
        end
    in
      List.rev (List.foldl contourEdges [] contours)
    end

  fun pointInContours (rule : fill_rule, contours : G.segment list list, pt : G.point) : bool =
    let
      val edges = G.flattenContours (0.05, contours)
      val w = G.windingNumber (pt, edges)
    in
      case rule of
        NonZero => w <> 0
      | EvenOdd => (Int.abs w) mod 2 = 1
    end

  fun pointNearEdges (pt : G.point, tol : real, edges : (G.point * G.point) list) : bool =
    let
      val tolSq = tol * tol
    in
      List.exists (fn (p0, p1) => G.pointToSegDistSq (pt, p0, p1) <= tolSq) edges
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
                    pointNearEdges (worldPt, tol, G.flattenContours (0.2, rectContours))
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
            pointNearEdges (worldPt, tol, flattenOpenEdges (0.1, xDashed))
            orelse pointNearEdges (worldPt, tol, G.flattenContours (0.1, xFilled))
          end
      end

  fun dedupPreserveOrder (xs : int list) : int list =
    let
      fun loop ([], _, acc) = List.rev acc
        | loop (y :: ys, seen, acc) =
            if IntSet.member (seen, y) then loop (ys, seen, acc)
            else loop (ys, IntSet.add (seen, y), y :: acc)
    in
      loop (xs, IntSet.empty, [])
    end

  fun hitTest (sc : scene, pt : G.point, tolPt : real) : int list =
    if not (K.isFinitePt pt) orelse not (Real.isFinite tolPt) then []
    else
      let
        val tol = Real.max (0.0, tolPt)

        fun walk (depth : int, m : G.matrix, n : node, accRev : int list) : bool * int list =
          if depth > maxSceneDepth orelse not (isFiniteMat m) then (false, accRev)
          else
            case n of
              Empty => (false, accRev)
            | Fill {contours, rule, ...} =>
                let
                  val xc = transformContours (m, contours)
                  val h = pointInContours (rule, xc, pt)
                in
                  (h, accRev)
                end
            | Stroke {contours, style, ...} =>
                (hitStroke (m, contours, style, pt, tol), accRev)
            | FillAndStroke {contours, rule, style, ...} =>
                let
                  val xc = transformContours (m, contours)
                  val h =
                    pointInContours (rule, xc, pt)
                    orelse hitStroke (m, contours, style, pt, tol)
                in
                  (h, accRev)
                end
            | GlyphRun {origin, glyphs, ...} =>
                (hitBox (m, glyphRunBounds (origin, glyphs), pt, tol), accRev)
            | Paragraph {origin, paragraph, ...} =>
                (hitBox (m, paragraphBounds (origin, paragraph), pt, tol), accRev)
            | Math {origin, mathBox, ...} =>
                (hitBox (m, mathBounds (origin, mathBox), pt, tol), accRev)
            | Raster {dest, ...} =>
                if isFiniteBox dest then
                  (hitBox (m, G.Box (normBox dest), pt, tol), accRev)
                else (false, accRev)
            | Tagged {id, child, ...} =>
                let
                  val (h, acc1) = walk (depth + 1, m, child, accRev)
                in
                  if h then (true, id :: acc1) else (false, accRev)
                end
            | Group ns =>
                (* Traverse in reverse paint order so topmost children appear first *)
                let
                  fun foldRev ([], anyHit, acc) = (anyHit, acc)
                    | foldRev (c :: rest, anyHit, acc) =
                        let
                          val (h, acc') = walk (depth + 1, m, c, acc)
                        in
                          foldRev (rest, anyHit orelse h, acc')
                        end
                in
                  foldRev (List.rev ns, false, accRev)
                end
            | Transform (tm, child) =>
                if isFiniteMat tm then walk (depth + 1, G.mul (m, tm), child, accRev)
                else (false, accRev)
            | Clip {contours, rule, child} =>
                let
                  val xc = transformContours (m, contours)
                in
                  if pointInContours (rule, xc, pt) then
                    walk (depth + 1, m, child, accRev)
                  else
                    (false, accRev)
                end
            | Mask {child, ...} => walk (depth + 1, m, child, accRev)
            | Opacity (_, child) => walk (depth + 1, m, child, accRev)
            | Blend (_, child) => walk (depth + 1, m, child, accRev)
            | DropShadow {child, ...} => walk (depth + 1, m, child, accRev)

        val (_, rawIdsRev) = walk (0, G.identity, #root sc, [])
      in
        dedupPreserveOrder (List.rev rawIdsRev)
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
      | DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
          DropShadow {
            dxPt = dxPt,
            dyPt = dyPt,
            blurRadiusPt = blurRadiusPt,
            color = color,
            child = flattenNode (depth + 1, child)
          }

  fun flattenStrokes (sc : scene) : scene = {
    widthPt = #widthPt sc,
    heightPt = #heightPt sc,
    background = #background sc,
    root = flattenNode (0, #root sc)
  }

  fun translate (tx, ty) n = Transform (G.translate (tx, ty), n)
  fun scale (sx, sy) n = Transform (G.scale (sx, sy), n)
  fun rotateDeg deg n = Transform (G.rotateDeg deg, n)

  fun sortGradientStops (stops : gradient_stop list) : (real * Color.t) list =
    let
      fun clamp01 x =
        if x <= 0.0 then 0.0 else if x >= 1.0 then 1.0 else x
      val pairs =
        List.mapPartial (fn {offset, color} =>
          if Real.isFinite offset then SOME (clamp01 offset, color) else NONE) stops
    in
      ListSort.sort (fn ((ox, _), (oy, _)) => Real.compare (ox, oy)) pairs
    end

  fun labelHalo ({haloColor, haloWidthPt, node = n}
                 : {haloColor : Color.t, haloWidthPt : real, node : node}) : node =
    if not (Real.isFinite haloWidthPt) orelse haloWidthPt <= 0.0
       orelse Color.alpha haloColor <= 1.0e~9 then
      n
    else
      let
        val haloStyle : DrawPath.stroke_style = {
          widthPt = 2.0 * haloWidthPt,
          cap = DrawPath.CapRound,
          join = DrawPath.JoinRound,
          dash = [],
          dashOffset = 0.0
        }
        fun glyphOutlines (font : OpenType.font, gid : int, sizePt : real, gx : real, gy : real)
            : G.segment list list =
          if not (Real.isFinite sizePt) orelse sizePt <= 0.0
             orelse not (Real.isFinite gx) orelse not (Real.isFinite gy) then []
          else
            let
              val fm = OpenType.metrics font
              val upm = Real.fromInt (Int.max (1, #unitsPerEm fm))
              val s = sizePt / upm
              val out = OpenTypeOutline.glyphOutline (font, gid)
              val mat = G.mul (G.translate (gx, gy), G.scale (s, ~s))
            in
              transformContours (mat, #contours out)
            end
            handle OpenType.OpenTypeError _ => []

        fun collectContours (depth : int, m : G.matrix, nd : node) : G.segment list list =
          if depth > maxSceneDepth orelse not (isFiniteMat m) then []
          else
            case nd of
              Empty => []
            | Fill {contours, ...} => transformContours (m, contours)
            | Stroke {contours, style, ...} =>
                if not (Real.isFinite (#widthPt style)) orelse #widthPt style <= 0.0 then []
                else transformContours (m, DrawPath.strokeToFill style contours)
            | FillAndStroke {contours, style, ...} =>
                let
                  val f = transformContours (m, contours)
                  val s =
                    if not (Real.isFinite (#widthPt style)) orelse #widthPt style <= 0.0 then []
                    else transformContours (m, DrawPath.strokeToFill style contours)
                in
                  f @ s
                end
            | GlyphRun {origin, glyphs, ...} =>
                if not (K.isFinitePt origin) then []
                else
                  let
                    fun step ([], _, _, accRev) = List.rev accRev
                      | step ((g : FontShape.shaped_glyph) :: rest, px, py, accRev) =
                          let
                            val cs = glyphOutlines (#font g, #glyphId g, #sizePt g,
                                                    px + #xOffsetPt g, py - #yOffsetPt g)
                          in
                            step (rest, px + #xAdvancePt g, py - #yAdvancePt g,
                                  List.revAppend (cs, accRev))
                          end
                  in
                    transformContours (m, step (glyphs, #x origin, #y origin, []))
                  end
            | Paragraph {origin, paragraph, ...} =>
                if not (K.isFinitePt origin) then []
                else
                  let
                    val ox = #x origin
                    val oy = #y origin
                    fun lineCs (ln : FontLayout.line) =
                      let
                        val baseY = oy + #baselineYPt ln
                        val gCs =
                          List.concat (List.map (fn (g : FontLayout.positioned_glyph) =>
                            glyphOutlines (#font g, #glyphId g, #sizePt g,
                                           ox + #xPt g, baseY - #yPt g)) (#glyphs ln))
                        val rCs =
                          List.concat (List.map (fn (r : FontLayout.rule_box) =>
                            if #widthPt r <= 0.0 orelse #heightPt r <= 0.0 then []
                            else
                              let val x0 = ox + #xPt r; val y1 = baseY - #yPt r
                              in DrawPath.rect {minX = x0, minY = y1 - #heightPt r, maxX = x0 + #widthPt r, maxY = y1} end)
                            (#rules ln))
                      in
                        gCs @ rCs
                      end
                  in
                    transformContours (m, List.concat (List.map lineCs (#lines paragraph)))
                  end
            | Math {origin, mathBox, ...} =>
                if not (K.isFinitePt origin) then []
                else
                  let
                    val toDown = G.mul (G.translate (#x origin, #y origin), G.scale (1.0, ~1.0))
                  in
                    transformContours (G.mul (m, toDown), FontMath.toOutlinesPt mathBox)
                  end
            | Raster {dest, ...} =>
                if isFiniteBox dest then transformContours (m, DrawPath.rect (normBox dest))
                else []
            | Tagged {child, ...} => collectContours (depth + 1, m, child)
            | Group ns => List.concat (List.map (fn c => collectContours (depth + 1, m, c)) ns)
            | Transform (tm, child) =>
                if isFiniteMat tm then collectContours (depth + 1, G.mul (m, tm), child) else []
            | Clip {child, ...} => collectContours (depth + 1, m, child)
            | Mask {child, ...} => collectContours (depth + 1, m, child)
            | Opacity (_, child) => collectContours (depth + 1, m, child)
            | Blend (_, child) => collectContours (depth + 1, m, child)
            | DropShadow {child, ...} => collectContours (depth + 1, m, child)

        fun buildWithTag (Tagged {id, role, child}) =
              Tagged {id = id, role = role, child = buildWithTag child}
          | buildWithTag inner =
              let
                val cs = collectContours (0, G.identity, inner)
              in
                if List.null cs then inner
                else
                  let
                    val a = Color.alpha haloColor
                    val haloLeaf =
                      if a >= 1.0 - 1.0e~6 then
                        Stroke {contours = cs, style = haloStyle, paint = Solid haloColor}
                      else
                        Opacity (a, Stroke {
                          contours = cs,
                          style = haloStyle,
                          paint = Solid (Color.withAlpha 1.0 haloColor)
                        })
                  in
                    Group [haloLeaf, inner]
                  end
              end
      in
        buildWithTag n
      end
end
