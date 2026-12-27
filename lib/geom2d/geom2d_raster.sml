(* Analytical signed-trapezoid scanline rasterizer (ftgrays/zeno model)
   shared by `lib/font` and `lib/draw` (docs/plans/lib/lib-refactor1.md, M5). *)

(* Implements: GEOM2D_RASTER *)
structure Geom2dRaster :> GEOM2D_RASTER =
struct
  datatype fill_rule = NonZero | EvenOdd

  type edge = {x0 : real, y0 : real, x1 : real, y1 : real}
  type region = {x0 : int, y0 : int, width : int, height : int}

  fun clamp01 (x : real) : real =
    if Real.isNan x orelse x <= 0.0 then 0.0
    else if x >= 1.0 then 1.0
    else x

  fun interpAt (a0 : real, b0 : real, a1 : real, b1 : real, a : real) : real =
    let
      val da = a1 - a0
      val db = b1 - b0
      val slope = db / da
      fun safeLerp () =
        let
          val halfDa = 0.5 * a1 - 0.5 * a0
          val t = (0.5 * a - 0.5 * a0) / halfDa
          val tc = if t <= 0.0 then 0.0 else if t >= 1.0 then 1.0 else t
        in
          (1.0 - tc) * b0 + tc * b1
        end
    in
      if Real.isFinite da andalso Real.isFinite slope then
        let val res = b0 + (a - a0) * slope
        in if Real.isFinite res then res else safeLerp () end
      else safeLerp ()
    end

  fun rasterizeEdges {region = {x0 = rx0, y0 = ry0, width = rw, height = rh},
                      fillRule,
                      edges} : real array =
    if rw < 0 orelse rh < 0 then raise Domain
    else if rw = 0 orelse rh = 0 then Array.array (0, 0.0)
    else if rw > Array.maxLen div rh then raise Size
    else
      let
        val nPix = rw * rh
      in
        case edges of
          [] => Array.array (nPix, 0.0)
        | _ =>
            let
              (* Reuses `cover` in-place as the returned coverage array during sweep. *)
              val cover = Array.array (nPix, 0.0)
              val area = Array.array (nPix, 0.0)
              val leftCover = Array.array (rh, 0.0)
              val rx1 = rx0 + rw
              val ry1 = ry0 + rh
              val rx0F = Real.fromInt rx0
              val rx1F = Real.fromInt rx1
              val ry0F = Real.fromInt ry0
              val ry1F = Real.fromInt ry1

              fun addCell (ly : int, rowOff : int, gx : int,
                           cx0 : real, cx1 : real, cdy : real) : unit =
                if gx < rx0 then
                  Array.update (leftCover, ly, Array.sub (leftCover, ly) + cdy)
                else if gx >= rx1 then ()
                else
                  let
                    val fx0 = cx0 - Real.fromInt gx
                    val fx1 = cx1 - Real.fromInt gx
                    val idx = rowOff + (gx - rx0)
                  in
                    Array.update (cover, idx, Array.sub (cover, idx) + cdy);
                    Array.update (area, idx, Array.sub (area, idx) + cdy * 0.5 * (fx0 + fx1))
                  end

              fun depositRowSeg (gy : int, x0 : real, y0 : real, x1 : real, y1 : real) : unit =
                if not (Real.isFinite x0 andalso Real.isFinite y0
                        andalso Real.isFinite x1 andalso Real.isFinite y1) then ()
                else
                let
                  val dy = y1 - y0
                  val ly = gy - ry0
                in
                  if Real.abs dy < 1.0e~12 orelse ly < 0 orelse ly >= rh then ()
                  else if x0 <= rx0F andalso x1 <= rx0F then
                    Array.update (leftCover, ly, Array.sub (leftCover, ly) + dy)
                  else if x0 >= rx1F andalso x1 >= rx1F then ()
                  else
                    let
                      val rowOff = ly * rw
                      val dx = x1 - x0
                    in
                      if Real.abs dx < 1.0e~12 then
                        addCell (ly, rowOff, Real.floor x0, x0, x1, dy)
                      else
                        let
                          val goingRight = x1 > x0
                          val slopeY = dy / dx
                          val fastSlopeY = Real.isFinite dx andalso Real.isFinite slopeY
                          fun yAt x =
                            if fastSlopeY then y0 + (x - x0) * slopeY
                            else interpAt (x0, y0, x1, y1, x)
                          (* Clip horizontally against [rx0F, rx1F] while crediting leftCover *)
                          val (sx0, sy0, sx1, sy1) =
                            if goingRight then
                              let
                                val (a0, b0) =
                                  if x0 < rx0F then
                                    let
                                      val ym = yAt rx0F
                                      val () = Array.update (leftCover, ly, Array.sub (leftCover, ly) + (ym - y0))
                                    in (rx0F, ym) end
                                  else (x0, y0)
                                val (a1, b1) =
                                  if x1 > rx1F then (rx1F, yAt rx1F)
                                  else (x1, y1)
                              in (a0, b0, a1, b1) end
                            else
                              let
                                val (a0, b0) =
                                  if x0 > rx1F then (rx1F, yAt rx1F)
                                  else (x0, y0)
                                val (a1, b1) =
                                  if x1 < rx0F then
                                    let
                                      val ym = yAt rx0F
                                      val () = Array.update (leftCover, ly, Array.sub (leftCover, ly) + (y1 - ym))
                                    in (rx0F, ym) end
                                  else (x1, y1)
                              in (a0, b0, a1, b1) end
                          val sdy = sy1 - sy0
                        in
                          if not (Real.isFinite sx0 andalso Real.isFinite sy0
                                  andalso Real.isFinite sx1 andalso Real.isFinite sy1)
                             orelse Real.abs sdy < 1.0e~12 then ()
                          else
                            let
                              val stepX = if goingRight then 1 else ~1
                              val firstGx =
                                if goingRight then Int.max (rx0, Int.min (rx1 - 1, Real.floor sx0))
                                else
                                  let
                                    val fl = Real.floor sx0
                                    val raw = if Real.== (Real.fromInt fl, sx0) then fl - 1 else fl
                                  in Int.max (rx0, Int.min (rx1 - 1, raw)) end
                              val lastGx =
                                if goingRight then
                                  let
                                    val fl = Real.floor sx1
                                    val raw = if Real.== (Real.fromInt fl, sx1) then fl - 1 else fl
                                  in Int.max (rx0, Int.min (rx1 - 1, raw)) end
                                else Int.max (rx0, Int.min (rx1 - 1, Real.floor sx1))

                              fun walkCols (gx : int, curX : real, curY : real) =
                                if (goingRight andalso gx >= lastGx)
                                   orelse (not goingRight andalso gx <= lastGx) then
                                  addCell (ly, rowOff, gx, curX, sx1, sy1 - curY)
                                else
                                  let
                                    val nextX = Real.fromInt (if goingRight then gx + 1 else gx)
                                    val nextY = yAt nextX
                                  in
                                    addCell (ly, rowOff, gx, curX, nextX, nextY - curY);
                                    walkCols (gx + stepX, nextX, nextY)
                                  end
                            in
                              if firstGx = lastGx then addCell (ly, rowOff, firstGx, sx0, sx1, sdy)
                              else walkCols (firstGx, sx0, sy0)
                            end
                        end
                    end
                end

              fun rasterEdge ({x0, y0, x1, y1} : edge) : unit =
                if not (Real.isFinite x0 andalso Real.isFinite y0
                        andalso Real.isFinite x1 andalso Real.isFinite y1) then ()
                else
                  let val dy = y1 - y0
                  in
                    if Real.abs dy < 1.0e~12 then ()
                    else
                      let
                        val minY = Real.min (y0, y1)
                        val maxY = Real.max (y0, y1)
                      in
                        if maxY <= ry0F orelse minY >= ry1F then ()
                        else
                          let
                            val goingDown = y1 > y0
                            val dx = x1 - x0
                            val slopeX = dx / dy
                            val fastSlopeX = Real.isFinite dy andalso Real.isFinite dx andalso Real.isFinite slopeX
                            fun xAt y =
                              if fastSlopeX then x0 + (y - y0) * slopeX
                              else interpAt (y0, x0, y1, x1, y)
                            val (cy0, cx0) =
                              if goingDown then
                                if y0 < ry0F then (ry0F, xAt ry0F) else (y0, x0)
                              else
                                if y0 > ry1F then (ry1F, xAt ry1F) else (y0, x0)
                            val (cy1, cx1) =
                              if goingDown then
                                if y1 > ry1F then (ry1F, xAt ry1F) else (y1, x1)
                              else
                                if y1 < ry0F then (ry0F, xAt ry0F) else (y1, x1)
                          in
                            if not (Real.isFinite cx0 andalso Real.isFinite cy0
                                    andalso Real.isFinite cx1 andalso Real.isFinite cy1)
                               orelse Real.abs (cy1 - cy0) < 1.0e~12 then ()
                            else
                              let
                                val firstGy =
                                  if goingDown then Int.max (ry0, Int.min (ry1 - 1, Real.floor cy0))
                                  else
                                    let
                                      val fl = Real.floor cy0
                                      val raw = if Real.== (Real.fromInt fl, cy0) then fl - 1 else fl
                                    in Int.max (ry0, Int.min (ry1 - 1, raw)) end
                                val lastGy =
                                  if goingDown then
                                    let
                                      val fl = Real.floor cy1
                                      val raw = if Real.== (Real.fromInt fl, cy1) then fl - 1 else fl
                                    in Int.max (ry0, Int.min (ry1 - 1, raw)) end
                                  else Int.max (ry0, Int.min (ry1 - 1, Real.floor cy1))
                                val stepY = if goingDown then 1 else ~1

                                fun walkRows (gy : int, curX : real, curY : real) =
                                  if (goingDown andalso gy >= lastGy)
                                     orelse (not goingDown andalso gy <= lastGy) then
                                    depositRowSeg (gy, curX, curY, cx1, cy1)
                                  else
                                    let
                                      val nextY = Real.fromInt (if goingDown then gy + 1 else gy)
                                      val nextX = xAt nextY
                                    in
                                      depositRowSeg (gy, curX, curY, nextX, nextY);
                                      walkRows (gy + stepY, nextX, nextY)
                                    end
                              in
                                if firstGy = lastGy then depositRowSeg (firstGy, cx0, cy0, cx1, cy1)
                                else walkRows (firstGy, cx0, cy0)
                              end
                          end
                      end
                  end

              val () = List.app rasterEdge edges

              val () =
                case fillRule of
                  NonZero =>
                    let
                      fun sweepRow ly =
                        if ly >= rh then ()
                        else
                          let
                            val rowOff = ly * rw
                            val rowEnd = rowOff + rw
                            fun sweepCol (idx, pref) =
                              if idx >= rowEnd then ()
                              else
                                let
                                  val c = Array.sub (cover, idx)
                                  val a = Array.sub (area, idx)
                                  val pref' = pref + c
                                  val w = pref' - a
                                  val cov = clamp01 (Real.abs w)
                                in
                                  Array.update (cover, idx, cov);
                                  sweepCol (idx + 1, pref')
                                end
                          in
                            sweepCol (rowOff, Array.sub (leftCover, ly));
                            sweepRow (ly + 1)
                          end
                    in
                      sweepRow 0
                    end
                | EvenOdd =>
                    let
                      fun sweepRow ly =
                        if ly >= rh then ()
                        else
                          let
                            val rowOff = ly * rw
                            val rowEnd = rowOff + rw
                            fun sweepCol (idx, pref) =
                              if idx >= rowEnd then ()
                              else
                                let
                                  val c = Array.sub (cover, idx)
                                  val a = Array.sub (area, idx)
                                  val pref' = pref + c
                                  val av = Real.abs (pref' - a)
                                  val m = 2.0 * Real.realMod (av * 0.5)
                                  val cov = clamp01 (if m <= 1.0 then m else 2.0 - m)
                                in
                                  Array.update (cover, idx, cov);
                                  sweepCol (idx + 1, pref')
                                end
                          in
                            sweepCol (rowOff, Array.sub (leftCover, ly));
                            sweepRow (ly + 1)
                          end
                    in
                      sweepRow 0
                    end
            in
              cover
            end
      end

  fun rasterizeContours {region, fillRule, tolerance, contours} : real array =
    let
      val pairs = Geom2d.flattenContours (tolerance, contours)
      val edges =
        List.map (fn (p0, p1) => {x0 = #x p0, y0 = #y p0, x1 = #x p1, y1 = #y p1}) pairs
    in
      rasterizeEdges {region = region, fillRule = fillRule, edges = edges}
    end
end
