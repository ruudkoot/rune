(* 2D vector path builder, shape primitives, arclength dashing, and Kurbo
   stroke-to-fill expansion (docs/plans/lib/plot.md, M8). *)

(* Implements: DRAW_PATH *)
structure DrawPath :> DRAW_PATH =
struct
  structure G = Geom2d
  structure K = DrawKurbo

  datatype line_cap = CapButt | CapRound | CapSquare
  datatype line_join = JoinMiter of real | JoinRound | JoinBevel

  type stroke_style = {
    widthPt : real,
    cap : line_cap,
    join : line_join,
    dash : real list,
    dashOffset : real
  }

  type builder = {
    doneRev : G.segment list list,
    curRev : G.segment list,
    curPt : G.point option,
    startPt : G.point option
  }

  val defaultStroke : stroke_style = {
    widthPt = 1.0,
    cap = CapButt,
    join = JoinMiter 4.0,
    dash = [],
    dashOffset = 0.0
  }

  val empty : builder = {
    doneRev = [],
    curRev = [],
    curPt = NONE,
    startPt = NONE
  }

  fun flushCur (b : builder) : G.segment list list =
    case #curRev b of
      [] => #doneRev b
    | segs => List.rev segs :: #doneRev b

  fun moveTo (p : G.point) (b : builder) : builder = {
    doneRev = flushCur b,
    curRev = [],
    curPt = SOME p,
    startPt = SOME p
  }

  fun lineTo (p : G.point) (b : builder) : builder =
    case #curPt b of
      NONE => moveTo p b
    | SOME cur => {
        doneRev = #doneRev b,
        curRev = G.SegLine (cur, p) :: #curRev b,
        curPt = SOME p,
        startPt = #startPt b
      }

  fun quadTo (c : G.point, p : G.point) (b : builder) : builder =
    let
      val cur = case #curPt b of SOME q => q | NONE => G.origin
      val st = case #startPt b of SOME s => SOME s | NONE => SOME cur
    in
      {
        doneRev = #doneRev b,
        curRev = G.SegQuad (cur, c, p) :: #curRev b,
        curPt = SOME p,
        startPt = st
      }
    end

  fun cubicTo (c1 : G.point, c2 : G.point, p : G.point) (b : builder) : builder =
    let
      val cur = case #curPt b of SOME q => q | NONE => G.origin
      val st = case #startPt b of SOME s => SOME s | NONE => SOME cur
    in
      {
        doneRev = #doneRev b,
        curRev = G.SegCubic (cur, c1, c2, p) :: #curRev b,
        curPt = SOME p,
        startPt = st
      }
    end

  fun closePath (b : builder) : builder =
    case (#curPt b, #startPt b) of
      (SOME cur, SOME st) =>
        let
          val segsRev =
            if List.null (#curRev b) orelse G.dist (cur, st) > 1.0e~9 then
              G.SegLine (cur, st) :: #curRev b
            else
              #curRev b
        in
          {
            doneRev = List.rev segsRev :: #doneRev b,
            curRev = [],
            curPt = SOME st,
            startPt = SOME st
          }
        end
    | _ => b

  fun build (b : builder) : G.segment list list =
    List.rev (flushCur b)

  fun finiteBox ({minX, minY, maxX, maxY} : G.box) : G.box option =
    if Real.isFinite minX andalso Real.isFinite minY
       andalso Real.isFinite maxX andalso Real.isFinite maxY
    then
      SOME {
        minX = Real.min (minX, maxX),
        minY = Real.min (minY, maxY),
        maxX = Real.max (minX, maxX),
        maxY = Real.max (minY, maxY)
      }
    else NONE

  fun rect (box : G.box) : G.segment list list =
    case finiteBox box of
      NONE => []
    | SOME {minX, minY, maxX, maxY} =>
        let
          val p0 = G.pt (minX, minY)
          val p1 = G.pt (maxX, minY)
          val p2 = G.pt (maxX, maxY)
          val p3 = G.pt (minX, maxY)
        in
          [[G.SegLine (p0, p1), G.SegLine (p1, p2), G.SegLine (p2, p3), G.SegLine (p3, p0)]]
        end

  fun roundedRect (box : G.box, rxIn : real, ryIn : real) : G.segment list list =
    case finiteBox box of
      NONE => []
    | SOME {minX, minY, maxX, maxY} =>
        if not (Real.isFinite rxIn) orelse not (Real.isFinite ryIn) then []
        else
          let
            val w = maxX - minX
            val h = maxY - minY
            val rx = Real.max (0.0, Real.min (rxIn, 0.5 * w))
            val ry = Real.max (0.0, Real.min (ryIn, 0.5 * h))
          in
            if rx <= 1.0e~9 orelse ry <= 1.0e~9 then rect box
            else
              let
                val kx = K.kappa * rx
                val ky = K.kappa * ry
                val p0 = G.pt (minX + rx, minY)
                val p1 = G.pt (maxX - rx, minY)
                val p2 = G.pt (maxX, minY + ry)
                val p3 = G.pt (maxX, maxY - ry)
                val p4 = G.pt (maxX - rx, maxY)
                val p5 = G.pt (minX + rx, maxY)
                val p6 = G.pt (minX, maxY - ry)
                val p7 = G.pt (minX, minY + ry)
              in
                [[G.SegLine (p0, p1),
                  G.SegCubic (p1, G.pt (maxX - rx + kx, minY), G.pt (maxX, minY + ry - ky), p2),
                  G.SegLine (p2, p3),
                  G.SegCubic (p3, G.pt (maxX, maxY - ry + ky), G.pt (maxX - rx + kx, maxY), p4),
                  G.SegLine (p4, p5),
                  G.SegCubic (p5, G.pt (minX + rx - kx, maxY), G.pt (minX, maxY - ry + ky), p6),
                  G.SegLine (p6, p7),
                  G.SegCubic (p7, G.pt (minX, minY + ry - ky), G.pt (minX + rx - kx, minY), p0)]]
              end
          end

  fun ellipse (center : G.point, rx : real, ry : real) : G.segment list list =
    if not (K.isFinitePt center) orelse not (Real.isFinite rx) orelse not (Real.isFinite ry)
       orelse rx <= 0.0 orelse ry <= 0.0
    then []
    else
      let
        val cx = #x center
        val cy = #y center
        val kx = K.kappa * rx
        val ky = K.kappa * ry
      in
        if not (Real.isFinite (cx + rx) andalso Real.isFinite (cx - rx)
                andalso Real.isFinite (cy + ry) andalso Real.isFinite (cy - ry))
        then []
        else
          let
            val p0 = G.pt (cx + rx, cy)
            val p1 = G.pt (cx, cy + ry)
            val p2 = G.pt (cx - rx, cy)
            val p3 = G.pt (cx, cy - ry)
          in
            [[G.SegCubic (p0, G.pt (cx + rx, cy + ky), G.pt (cx + kx, cy + ry), p1),
              G.SegCubic (p1, G.pt (cx - kx, cy + ry), G.pt (cx - rx, cy + ky), p2),
              G.SegCubic (p2, G.pt (cx - rx, cy - ky), G.pt (cx - kx, cy - ry), p3),
              G.SegCubic (p3, G.pt (cx + kx, cy - ry), G.pt (cx + rx, cy - ky), p0)]]
          end
      end

  fun circle (center : G.point, r : real) : G.segment list list =
    ellipse (center, r, r)

  fun polyline (pts : G.point vector) : G.segment list list =
    let
      val n = Vector.length pts
    in
      if n < 2 then []
      else
        let
          fun loop (i, acc) =
            if i >= n - 1 then [List.rev acc]
            else
              let
                val a = Vector.sub (pts, i)
                val b = Vector.sub (pts, i + 1)
              in
                loop (i + 1, G.SegLine (a, b) :: acc)
              end
        in
          loop (0, [])
        end
    end

  fun polygon (pts : G.point vector) : G.segment list list =
    let
      val n = Vector.length pts
    in
      if n < 2 then []
      else
        let
          fun loop (i, acc) =
            if i >= n then [List.rev acc]
            else
              let
                val a = Vector.sub (pts, i)
                val b = Vector.sub (pts, (i + 1) mod n)
              in
                loop (i + 1, G.SegLine (a, b) :: acc)
              end
        in
          loop (0, [])
        end
    end

  (* Centripetal Catmull-Rom (alpha = 0.5) converted to exact cubic Beziers. *)
  fun catmullRom (pts : G.point vector, closed : bool) : G.segment list list =
    let
      val n = Vector.length pts
    in
      if n < 2 orelse not (Vector.all K.isFinitePt pts) then []
      else if n = 2 then
        let
          val a = Vector.sub (pts, 0)
          val b = Vector.sub (pts, 1)
        in
          if closed then [[G.SegLine (a, b), G.SegLine (b, a)]]
          else [[G.SegLine (a, b)]]
        end
      else
        let
          fun ptAt i =
            if closed then Vector.sub (pts, ((i mod n) + n) mod n)
            else if i < 0 then
              let
                val p0 = Vector.sub (pts, 0)
                val p1 = Vector.sub (pts, 1)
              in
                G.pt (2.0 * #x p0 - #x p1, 2.0 * #y p0 - #y p1)
              end
            else if i >= n then
              let
                val pn1 = Vector.sub (pts, n - 1)
                val pn2 = Vector.sub (pts, n - 2)
              in
                G.pt (2.0 * #x pn1 - #x pn2, 2.0 * #y pn1 - #y pn2)
              end
            else Vector.sub (pts, i)

          fun dt (a : G.point, b : G.point) : real =
            let val d = G.dist (a, b)
            in if not (Real.isFinite d) orelse d <= 1.0e~12 then 1.0e~6 else Math.sqrt d end

          fun segmentFor (p0 : G.point, p1 : G.point, p2 : G.point, p3 : G.point) : G.segment =
            let
              val t01 = dt (p0, p1)
              val t12 = dt (p1, p2)
              val t23 = dt (p2, p3)
              val t02 = t01 + t12
              val t13 = t12 + t23
              fun tang (pa : G.point, pb : G.point, pc : G.point, dab : real, dbc : real, dac : real) : G.vec =
                let
                  val w1 = dbc / dab
                  val w2 = dbc / dac
                  val tx = w1 * (#x pb - #x pa) - w2 * (#x pc - #x pa) + (#x pc - #x pb)
                  val ty = w1 * (#y pb - #y pa) - w2 * (#y pc - #y pa) + (#y pc - #y pb)
                in
                  {dx = tx, dy = ty}
                end
              val m1 = tang (p0, p1, p2, t01, t12, t02)
              val m2 =
                let
                  val w1 = t12 / t23
                  val w2 = t12 / t13
                  val tx = (#x p2 - #x p1) - w2 * (#x p3 - #x p1) + w1 * (#x p3 - #x p2)
                  val ty = (#y p2 - #y p1) - w2 * (#y p3 - #y p1) + w1 * (#y p3 - #y p2)
                in
                  {dx = tx, dy = ty}
                end
              val c1 = G.pt (#x p1 + #dx m1 / 3.0, #y p1 + #dy m1 / 3.0)
              val c2 = G.pt (#x p2 - #dx m2 / 3.0, #y p2 - #dy m2 / 3.0)
            in
              if K.isFinitePt c1 andalso K.isFinitePt c2 then G.SegCubic (p1, c1, c2, p2)
              else G.SegLine (p1, p2)
            end

          val segCount = if closed then n else n - 1
          fun loop (i, acc) =
            if i >= segCount then [List.rev acc]
            else
              let
                val s = segmentFor (ptAt (i - 1), ptAt i, ptAt (i + 1), ptAt (i + 2))
              in
                loop (i + 1, s :: acc)
              end
        in
          loop (0, [])
        end
    end

  fun toKurboCap CapButt = K.CapButt
    | toKurboCap CapRound = K.CapRound
    | toKurboCap CapSquare = K.CapSquare

  fun toKurboJoin (JoinMiter lim) = K.JoinMiter lim
    | toKurboJoin JoinRound = K.JoinRound
    | toKurboJoin JoinBevel = K.JoinBevel

  fun dashContours (pattern, offset) contours =
    K.dashContours (pattern, offset) contours

  fun strokeToFill (style : stroke_style) contours =
    K.strokeToFill {
      widthPt = #widthPt style,
      cap = toKurboCap (#cap style),
      join = toKurboJoin (#join style),
      dash = #dash style,
      dashOffset = #dashOffset style
    } contours
end
