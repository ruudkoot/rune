(* Vector-to-raster and raster-to-vector bridges, zonal statistics, point and
   transect sampling, band math, focal filters, and NoData interpolation
   (docs/plans/lib/gis.md, M14).

   Implements: RASTER_OPS *)
structure RasterOps :> RASTER_OPS =
struct
  structure E = GisError
  structure G = GeoGeom
  structure GT = GeoTopo
  structure GR = GeoRaster
  structure B = Binary
  structure AS = ArraySort
  structure DA = DynArray

  type zonal_stat = {
    count : int,
    sum : real,
    min : real,
    max : real,
    mean : real,
    stdDev : real,
    median : real,
    p25 : real,
    p75 : real
  }

  type profile_sample = {
    dist : real,
    coord : G.coord,
    value : real option
  }

  fun isFiniteReal x = Real.isFinite x

  fun readBandVal (bd : GR.band_data, idx : int) : real =
    case bd of
      Tiff.BandU8 v => Real.fromInt (Word8.toInt (Word8Vector.sub (v, idx)))
    | Tiff.BandS8 v => Real.fromInt (Vector.sub (v, idx))
    | Tiff.BandU16 v => Real.fromInt (Vector.sub (v, idx))
    | Tiff.BandS16 v => Real.fromInt (Vector.sub (v, idx))
    | Tiff.BandU32 v => B.word32ToReal (Vector.sub (v, idx))
    | Tiff.BandS32 v => Real.fromLargeInt (Int32.toLarge (Vector.sub (v, idx)))
    | Tiff.BandF32 v => Vector.sub (v, idx)
    | Tiff.BandF64 v => Vector.sub (v, idx)

  fun clampInt (lo : int, hi : int, x : int) : int =
    if x < lo then lo else if x > hi then hi else x

  fun clampRoundInt (lo : int, hi : int, x : real) : int =
    if Real.isNan x then lo
    else if x <= Real.fromInt lo then lo
    else if x >= Real.fromInt hi then hi
    else
      let val r = Real.round x in
        if r < lo then lo else if r > hi then hi else r
      end

  fun realToWord32 (x : real) : Word32.word =
    if Real.isNan x orelse x <= 0.0 then 0w0
    else if x >= 4294967295.0 then 0wxFFFFFFFF
    else
      let
        val iv = Real.toLargeInt IEEEReal.TO_NEAREST x
        val lo = IntInf.toInt (IntInf.mod (iv, IntInf.fromInt 65536))
        val hi = IntInf.toInt (IntInf.div (iv, IntInf.fromInt 65536))
      in
        Word32.orb (Word32.<< (Word32.fromInt hi, 0w16), Word32.fromInt lo)
      end

  fun realToInt32 (x : real) : Int32.int =
    if Real.isNan x then Int32.fromInt 0
    else if x <= ~2147483648.0 then valOf Int32.minInt
    else if x >= 2147483647.0 then valOf Int32.maxInt
    else Int32.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST x)

  fun packBand (bt : GR.band_type, arr : real array) : GR.band_data =
    let
      val n = Array.length arr
    in
      case bt of
        GR.U8 => Tiff.BandU8 (Word8Vector.tabulate (n, fn i =>
          Word8.fromInt (clampRoundInt (0, 255, Array.sub (arr, i)))))
      | GR.S8 => Tiff.BandS8 (Vector.tabulate (n, fn i =>
          clampRoundInt (~128, 127, Array.sub (arr, i))))
      | GR.U16 => Tiff.BandU16 (Vector.tabulate (n, fn i =>
          clampRoundInt (0, 65535, Array.sub (arr, i))))
      | GR.S16 => Tiff.BandS16 (Vector.tabulate (n, fn i =>
          clampRoundInt (~32768, 32767, Array.sub (arr, i))))
      | GR.U32 => Tiff.BandU32 (Vector.tabulate (n, fn i =>
          realToWord32 (Array.sub (arr, i))))
      | GR.S32 => Tiff.BandS32 (Vector.tabulate (n, fn i =>
          realToInt32 (Array.sub (arr, i))))
      | GR.F32 => Tiff.BandF32 (Vector.tabulate (n, fn i =>
          Array.sub (arr, i)))
      | GR.F64 => Tiff.BandF64 (Vector.tabulate (n, fn i =>
          Array.sub (arr, i)))
    end

  fun defaultNoDataForType (bt : GR.band_type) : real =
    case bt of
      GR.U8 => 0.0
    | GR.S8 => ~128.0
    | GR.U16 => 0.0
    | GR.S16 => ~32768.0
    | GR.U32 => 0.0
    | GR.S32 => ~2147483648.0
    | GR.F32 => ~9999.0
    | GR.F64 => ~9999.0

  (* ---- Rasterize ---- *)

  fun burnPixel (arr : real array, w : int, h : int, c : int, r : int, v : real) : unit =
    if c >= 0 andalso c < w andalso r >= 0 andalso r < h then
      Array.update (arr, r * w + c, v)
    else ()

  (* Liang-Barsky segment clipping against [xMin, xMax] x [yMin, yMax]. *)
  fun clipSegmentToBox (xMin : real, yMin : real, xMax : real, yMax : real,
                        x0 : real, y0 : real, x1 : real, y1 : real)
      : (real * real * real * real) option =
    if not (isFiniteReal x0 andalso isFiniteReal y0 andalso isFiniteReal x1 andalso isFiniteReal y1) then
      NONE
    else
      let
        val dx = x1 - x0
        val dy = y1 - y0
        fun clipEdge (p : real, q : real, t0 : real, t1 : real) : (real * real) option =
          if Real.== (p, 0.0) then
            if q < 0.0 then NONE else SOME (t0, t1)
          else
            let val r = q / p in
              if p < 0.0 then
                if r > t1 then NONE else SOME (Real.max (t0, r), t1)
              else
                if r < t0 then NONE else SOME (t0, Real.min (t1, r))
            end
      in
        case clipEdge (~dx, x0 - xMin, 0.0, 1.0) of
          NONE => NONE
        | SOME (t0, t1) =>
            (case clipEdge (dx, xMax - x0, t0, t1) of
               NONE => NONE
             | SOME (t0', t1') =>
                 (case clipEdge (~dy, y0 - yMin, t0', t1') of
                    NONE => NONE
                  | SOME (t0'', t1'') =>
                      (case clipEdge (dy, yMax - y0, t0'', t1'') of
                         NONE => NONE
                       | SOME (ta, tb) =>
                           SOME (x0 + ta * dx, y0 + ta * dy, x0 + tb * dx, y0 + tb * dy))))
      end

  (* Amanatides-Woo grid traversal in continuous pixel coordinates (cx, cy).
     Burns every pixel touched by the segment (x0, y0) -> (x1, y1). *)
  fun rasterizeLineAllTouched (arr : real array, w : int, h : int,
                               x0In : real, y0In : real, x1In : real, y1In : real,
                               burnVal : real) : unit =
    case clipSegmentToBox (0.0, 0.0, Real.fromInt w, Real.fromInt h, x0In, y0In, x1In, y1In) of
      NONE => ()
    | SOME (x0, y0, x1, y1) =>
        let
          val dx = x1 - x0
          val dy = y1 - y0
          val eps = 1.0e~12
          val cStart = Real.floor x0
          val rStart = Real.floor y0
          val cEnd = Real.floor x1
          val rEnd = Real.floor y1
          val _ = burnPixel (arr, w, h, cStart, rStart, burnVal)
          val _ = burnPixel (arr, w, h, cEnd, rEnd, burnVal)
        in
          if Real.abs dx <= eps andalso Real.abs dy <= eps then ()
          else
            let
              val stepX = if dx > 0.0 then 1 else if dx < 0.0 then ~1 else 0
              val stepY = if dy > 0.0 then 1 else if dy < 0.0 then ~1 else 0
              val tDeltaX = if stepX = 0 then Real.posInf else Real.abs (1.0 / dx)
              val tDeltaY = if stepY = 0 then Real.posInf else Real.abs (1.0 / dy)
              val nextGridX =
                if stepX > 0 then Real.fromInt (cStart + 1)
                else if stepX < 0 then Real.fromInt cStart
                else x0
              val nextGridY =
                if stepY > 0 then Real.fromInt (rStart + 1)
                else if stepY < 0 then Real.fromInt rStart
                else y0
              val tMaxX0 = if stepX = 0 then Real.posInf else (nextGridX - x0) / dx
              val tMaxY0 = if stepY = 0 then Real.posInf else (nextGridY - y0) / dy
              val maxSteps = Int.abs (cEnd - cStart) + Int.abs (rEnd - rStart) + 4
              fun walk (c, r, tx, ty, steps) =
                if steps > maxSteps orelse (c = cEnd andalso r = rEnd) then ()
                else if tx < ty then
                  if tx > 1.0 + 1.0e~9 then ()
                  else
                    let val c' = c + stepX in
                      burnPixel (arr, w, h, c', r, burnVal);
                      walk (c', r, tx + tDeltaX, ty, steps + 1)
                    end
                else if ty < tx then
                  if ty > 1.0 + 1.0e~9 then ()
                  else
                    let val r' = r + stepY in
                      burnPixel (arr, w, h, c, r', burnVal);
                      walk (c, r', tx, ty + tDeltaY, steps + 1)
                    end
                else
                  if tx > 1.0 + 1.0e~9 then ()
                  else
                    let
                      val c' = c + stepX
                      val r' = r + stepY
                    in
                      burnPixel (arr, w, h, c', r, burnVal);
                      burnPixel (arr, w, h, c, r', burnVal);
                      burnPixel (arr, w, h, c', r', burnVal);
                      walk (c', r', tx + tDeltaX, ty + tDeltaY, steps + 2)
                    end
            in
              walk (cStart, rStart, tMaxX0, tMaxY0, 0)
            end
        end

  (* Standard Bresenham line between pixel cells containing endpoints. *)
  fun rasterizeLineBresenham (arr : real array, w : int, h : int,
                              x0In : real, y0In : real, x1In : real, y1In : real,
                              burnVal : real) : unit =
    case clipSegmentToBox (~0.5, ~0.5, Real.fromInt w + 0.5, Real.fromInt h + 0.5, x0In, y0In, x1In, y1In) of
      NONE => ()
    | SOME (x0, y0, x1, y1) =>
        let
          val c0 = Real.floor x0
          val r0 = Real.floor y0
          val c1 = Real.floor x1
          val r1 = Real.floor y1
          val dx = Int.abs (c1 - c0)
          val sx = if c0 < c1 then 1 else ~1
          val dy = ~(Int.abs (r1 - r0))
          val sy = if r0 < r1 then 1 else ~1
          fun loop (c, r, err) =
            (burnPixel (arr, w, h, c, r, burnVal);
             if c = c1 andalso r = r1 then ()
             else
               let
                 val e2 = 2 * err
                 val (c', err1) = if e2 >= dy then (c + sx, err + dy) else (c, err)
                 val (r', err2) = if e2 <= dx then (r + sy, err1 + dx) else (r, err1)
               in
                 loop (c', r', err2)
               end)
        in
          loop (c0, r0, dx + dy)
        end

  (* Scanline even-odd polygon fill at pixel centers (c + 0.5, r + 0.5). *)
  fun rasterizePolygonRings (arr : real array, w : int, h : int,
                             rings : (real * real) vector list,
                             allTouched : bool, burnVal : real) : unit =
    let
      val wR = Real.fromInt w
      val hR = Real.fromInt h
      val (minR, maxR) =
        let
          val minYRef = ref Real.posInf
          val maxYRef = ref Real.negInf
          val _ = List.app (fn ring =>
            Vector.app (fn (_, y) =>
              if isFiniteReal y then (
                if y < !minYRef then minYRef := y else ();
                if y > !maxYRef then maxYRef := y else ()
              ) else ()) ring) rings
          val minY = !minYRef
          val maxY = !maxYRef
        in
          if not (isFiniteReal minY andalso isFiniteReal maxY)
             orelse maxY < 0.0 orelse minY > hR
          then (1, 0)
          else
            let
              val lo = if minY <= 1.0 then 0 else Int.max (0, Real.floor (Real.min (hR, minY)) - 1)
              val hi = if maxY >= hR - 1.0 then h - 1 else Int.min (h - 1, Real.floor (Real.max (0.0, maxY)) + 1)
            in
              (lo, hi)
            end
        end
      val xsBuf = DA.new (64, 0.0)
      fun scanRow r =
        let
          val cy = Real.fromInt r + 0.5
          val _ = DA.clear xsBuf
          val _ = List.app (fn ring =>
            let
              val n = Vector.length ring
              fun edgeLoop i =
                if i + 1 >= n then ()
                else
                  let
                    val (x0, y0) = Vector.sub (ring, i)
                    val (x1, y1) = Vector.sub (ring, i + 1)
                    val cond = (y0 <= cy andalso y1 > cy) orelse (y1 <= cy andalso y0 > cy)
                  in
                    if cond then
                      let
                        val xInt = x0 + (cy - y0) * (x1 - x0) / (y1 - y0)
                      in
                        if isFiniteReal xInt then DA.push (xsBuf, xInt) else ()
                      end
                    else ();
                    edgeLoop (i + 1)
                  end
            in
              if n >= 2 then edgeLoop 0 else ()
            end) rings
          val m = DA.length xsBuf
        in
          if m >= 2 then
            let
              val xsArr = Array.tabulate (m, fn i => DA.sub (xsBuf, i))
              val _ = AS.sort Real.compare xsArr
              fun fillPairs i =
                if i + 1 >= m then ()
                else
                  let
                    val xl = Array.sub (xsArr, i)
                    val xr = Array.sub (xsArr, i + 1)
                  in
                    if xr < 0.5 orelse xl > wR - 0.5 then ()
                    else
                      let
                        val cStart =
                          if xl <= 0.5 then 0
                          else Real.ceil (Real.min (wR, xl - 0.5))
                        val cEnd =
                          if xr >= wR - 0.5 then w - 1
                          else Real.floor (Real.max (0.0, xr - 0.5))
                        fun cLoop c =
                          if c > cEnd then ()
                          else (Array.update (arr, r * w + c, burnVal); cLoop (c + 1))
                      in
                        if cStart <= cEnd then cLoop cStart else ()
                      end;
                    fillPairs (i + 2)
                  end
            in
              fillPairs 0
            end
          else ()
        end
      fun rowLoop r =
        if r > maxR then ()
        else (scanRow r; rowLoop (r + 1))
      val _ = if minR <= maxR then rowLoop minR else ()
    in
      if allTouched then
        List.app (fn ring =>
          let
            val n = Vector.length ring
            fun eLoop i =
              if i + 1 >= n then ()
              else
                let
                  val (x0, y0) = Vector.sub (ring, i)
                  val (x1, y1) = Vector.sub (ring, i + 1)
                in
                  rasterizeLineAllTouched (arr, w, h, x0, y0, x1, y1, burnVal);
                  eLoop (i + 1)
                end
          in
            eLoop 0
          end) rings
      else ()
    end

  fun rasterize {geoms, width, height, geotransform, crs, burnDefault, noData, allTouched} : GR.t =
    let
      val _ = GR.checkDimensions (GR.defaultLimits, width, height, 1)
      val _ = ignore (GR.worldToPixel geotransform (0.0, 0.0))
      val arr = Array.array (width * height, burnDefault)
      val wR = Real.fromInt width
      val hR = Real.fromInt height
      fun burnPointPix (px : real, py : real, v : real) : unit =
        if isFiniteReal px andalso isFiniteReal py
           andalso px >= 0.0 andalso px < wR andalso py >= 0.0 andalso py < hR
        then burnPixel (arr, width, height, Real.floor px, Real.floor py, v)
        else ()
      fun toPix (c : G.coord) : real * real =
        if G.isFiniteCoord c then GR.worldToPixel geotransform (#x c, #y c)
        else E.fail (E.InvalidGeometry, "rasterize: non-finite geometry coordinate")
      fun closeRing (ring : G.coord vector) : (real * real) vector =
        let
          val n = Vector.length ring
        in
          if n = 0 then Vector.fromList []
          else
            let
              val p0 = Vector.sub (ring, 0)
              val pLast = Vector.sub (ring, n - 1)
              val pts = List.tabulate (n, fn i => toPix (Vector.sub (ring, i)))
            in
              if Real.== (#x p0, #x pLast) andalso Real.== (#y p0, #y pLast) then
                Vector.fromList pts
              else
                Vector.fromList (pts @ [toPix p0])
            end
        end
      fun burnLine (cs : G.coord vector, v : real) =
        let
          val n = Vector.length cs
          fun loop i =
            if i + 1 >= n then ()
            else
              let
                val (x0, y0) = toPix (Vector.sub (cs, i))
                val (x1, y1) = toPix (Vector.sub (cs, i + 1))
              in
                if allTouched then
                  rasterizeLineAllTouched (arr, width, height, x0, y0, x1, y1, v)
                else
                  rasterizeLineBresenham (arr, width, height, x0, y0, x1, y1, v);
                loop (i + 1)
              end
        in
          if n = 1 then
            let val (x0, y0) = toPix (Vector.sub (cs, 0)) in
              burnPointPix (x0, y0, v)
            end
          else loop 0
        end
      fun burnGeom (gm : G.geom, v : real) : unit =
        case gm of
          G.Point NONE => ()
        | G.Point (SOME c) =>
            let val (px, py) = toPix c in
              burnPointPix (px, py, v)
            end
        | G.LineString cs => burnLine (cs, v)
        | G.Polygon NONE => ()
        | G.Polygon (SOME {exterior, holes}) =>
            let
              val extR = closeRing exterior
              val holeRs = List.tabulate (Vector.length holes, fn i =>
                closeRing (Vector.sub (holes, i)))
            in
              rasterizePolygonRings (arr, width, height, extR :: holeRs, allTouched, v)
            end
        | G.MultiPoint cs =>
            Vector.app (fn c =>
              let val (px, py) = toPix c in
                burnPointPix (px, py, v)
              end) cs
        | G.MultiLineString ls =>
            Vector.app (fn cs => burnLine (cs, v)) ls
        | G.MultiPolygon ps =>
            Vector.app (fn {exterior, holes} =>
              let
                val extR = closeRing exterior
                val holeRs = List.tabulate (Vector.length holes, fn i =>
                  closeRing (Vector.sub (holes, i)))
              in
                rasterizePolygonRings (arr, width, height, extR :: holeRs, allTouched, v)
              end) ps
        | G.GeometryCollection gs =>
            Vector.app (fn sub => burnGeom (sub, v)) gs
      val _ = List.app (fn (g, v) => burnGeom (#geom g, v)) geoms
      val band = Tiff.BandF64 (Vector.tabulate (width * height, fn i => Array.sub (arr, i)))
      val meta : GR.band_meta = {
        name = NONE,
        noData = noData,
        scale = 1.0,
        offset = 0.0,
        unit = NONE
      }
    in
      GR.make {
        width = width,
        height = height,
        geotransform = geotransform,
        crs = crs,
        bands = Vector.fromList [band],
        meta = SOME (Vector.fromList [meta]),
        overviews = []
      }
    end

  (* ---- Polygonize ---- *)

  fun polygonize {raster, band, eightConnected, maskNoData} : (real * G.t) list =
    let
      val w = GR.width raster
      val h = GR.height raster
      val gt = GR.geotransform raster
      val _ = ignore (GR.worldToPixel gt (0.0, 0.0))
      val bd = GR.band (raster, band)
      val ndOpt = GR.noData (raster, band)
      val npix = w * h
      val vals = Array.tabulate (npix, fn i => readBandVal (bd, i))
      val validMask = Array.tabulate (npix, fn i =>
        let val v = Array.sub (vals, i) in
          isFiniteReal v andalso (not maskNoData orelse not (GR.isNoDataValue (ndOpt, v)))
        end)
      val compOf = Array.array (npix, ~1)
      val compValDyn = DA.new (64, 0.0)
      val compPixelsDyn = DA.new (64, [])
      val queueArr = Array.array (npix, 0)
      val dirs4 = [(1, 0), (0, 1), (~1, 0), (0, ~1)]
      val dirs8 = [(1, 0), (1, 1), (0, 1), (~1, 1), (~1, 0), (~1, ~1), (0, ~1), (1, ~1)]
      val dirs = if eightConnected then dirs8 else dirs4

      fun floodFill (startIdx : int, cid : int) : int list =
        let
          val targetV = Array.sub (vals, startIdx)
          val _ = Array.update (compOf, startIdx, cid)
          val _ = Array.update (queueArr, 0, startIdx)
          val head = ref 0
          val tail = ref 1
          val pixAcc = ref [startIdx]
        in
          while !head < !tail do
            let
              val cur = Array.sub (queueArr, !head)
              val _ = head := !head + 1
              val cx = cur mod w
              val cy = cur div w
            in
              List.app (fn (dx, dy) =>
                let
                  val nx = cx + dx
                  val ny = cy + dy
                in
                  if nx >= 0 andalso nx < w andalso ny >= 0 andalso ny < h then
                    let
                      val ni = ny * w + nx
                    in
                      if Array.sub (compOf, ni) = ~1
                         andalso Array.sub (validMask, ni)
                         andalso Real.== (Array.sub (vals, ni), targetV)
                      then (
                        Array.update (compOf, ni, cid);
                        Array.update (queueArr, !tail, ni);
                        tail := !tail + 1;
                        pixAcc := ni :: !pixAcc
                      )
                      else ()
                    end
                  else ()
                end) dirs
            end;
          !pixAcc
        end

      val _ =
        let
          fun loop i =
            if i >= npix then ()
            else
              (if Array.sub (compOf, i) = ~1 andalso Array.sub (validMask, i) then
                 let
                   val cid = DA.length compValDyn
                   val pix = floodFill (i, cid)
                 in
                   DA.push (compValDyn, Array.sub (vals, i));
                   DA.push (compPixelsDyn, pix)
                 end
               else ();
               loop (i + 1))
        in
          loop 0
        end

      (* Boundary half-edges for a component in pixel-corner coords (vx, vy):
         vy runs 0..h (downwards), vx runs 0..w (rightwards).
         To have consistent orientation, we orient edges around each pixel (c, r):
         dir 0: Right (c, r+1) -> (c+1, r+1)   (bottom edge of pixel, pixel is above)
         dir 1: Up    (c+1, r+1) -> (c+1, r)   (right edge of pixel, pixel is left)
         dir 2: Left  (c+1, r) -> (c, r)       (top edge of pixel, pixel is below)
         dir 3: Down  (c, r) -> (c, r+1)       (left edge of pixel, pixel is right)
      *)
      val gw = w + 1
      val gh = h + 1
      val gverts = gw * gh
      (* Bitmask per vertex for outgoing boundary edges: bit d for direction d (0..3) *)
      val outMask = Array.array (gverts, 0)
      (* O(1) index of each grid vertex inside the active DFS path (~1 = not in path) *)
      val posInPath = Array.array (gverts, ~1)

      fun vIdx (vx, vy) = vy * gw + vx

      fun stepVertex (vx, vy, d) =
        case d of
          0 => (vx + 1, vy)
        | 1 => (vx, vy - 1)
        | 2 => (vx - 1, vy)
        | _ => (vx, vy + 1)

      fun setEdge (vx, vy, d) =
        let
          val vi = vIdx (vx, vy)
          val bit = Word.toInt (Word.<< (0w1, Word.fromInt d))
        in
          Array.update (outMask, vi, Word.toInt (Word.orb (Word.fromInt (Array.sub (outMask, vi)), Word.fromInt bit)))
        end

      fun hasEdge (vx, vy, d) =
        let
          val vi = vIdx (vx, vy)
          val bit = Word.<< (0w1, Word.fromInt d)
        in
          Word.andb (Word.fromInt (Array.sub (outMask, vi)), bit) <> 0w0
        end

      fun clearEdge (vx, vy, d) =
        let
          val vi = vIdx (vx, vy)
          val bit = Word.<< (0w1, Word.fromInt d)
        in
          Array.update (outMask, vi, Word.toInt (Word.andb (Word.fromInt (Array.sub (outMask, vi)), Word.notb bit)))
        end

      fun popLowestOutEdge (vx, vy) : int option =
        let
          val m = Array.sub (outMask, vIdx (vx, vy))
        in
          if m = 0 then NONE
          else if hasEdge (vx, vy, 0) then (clearEdge (vx, vy, 0); SOME 0)
          else if hasEdge (vx, vy, 1) then (clearEdge (vx, vy, 1); SOME 1)
          else if hasEdge (vx, vy, 2) then (clearEdge (vx, vy, 2); SOME 2)
          else (clearEdge (vx, vy, 3); SOME 3)
        end

      (* Choose tightest left turn in screen-flipped math space (i.e. +x right, -y up):
         given incoming direction prevD, check (prevD + 1) mod 4, prevD, (prevD + 3) mod 4, (prevD + 2) mod 4 *)
      fun chooseNextEdge (vx, vy, prevD) : int option =
        let
          val cand = [(prevD + 1) mod 4, prevD, (prevD + 3) mod 4, (prevD + 2) mod 4]
          fun find [] = NONE
            | find (d :: ds) =
                if hasEdge (vx, vy, d) then (clearEdge (vx, vy, d); SOME d)
                else find ds
        in
          find cand
        end

      fun simplifyPixLoop (pts : (int * int) list) : (int * int) list =
        let
          (* pts is closed or unclosed distinct vertices; let's work on cyclic ring without closing duplicate *)
          fun dropCollinear (xs : (int * int) list) : (int * int) list =
            let
              val arr = Vector.fromList xs
              val n = Vector.length arr
            in
              if n <= 3 then xs
              else
                let
                  val kept = List.foldr (fn (i, acc) =>
                    let
                      val (ax, ay) = Vector.sub (arr, (i - 1 + n) mod n)
                      val (bx, by) = Vector.sub (arr, i)
                      val (cx, cy) = Vector.sub (arr, (i + 1) mod n)
                      val cross = (bx - ax) * (cy - by) - (by - ay) * (cx - bx)
                    in
                      if cross = 0 then acc else (bx, by) :: acc
                    end) [] (List.tabulate (n, fn i => i))
                in
                  if List.length kept = n then kept else dropCollinear kept
                end
            end
        in
          dropCollinear pts
        end

      fun traceComponentPolygons (cid : int, pixList : int list) : G.t =
        let
          fun inComp (c, r) =
            c >= 0 andalso c < w andalso r >= 0 andalso r < h
            andalso Array.sub (compOf, r * w + c) = cid
          val activeVerts = ref []
          val _ = List.app (fn idx =>
            let
              val c = idx mod w
              val r = idx div w
            in
              if not (inComp (c, r + 1)) then (setEdge (c, r + 1, 0); activeVerts := (c, r + 1) :: !activeVerts) else ();
              if not (inComp (c + 1, r)) then (setEdge (c + 1, r + 1, 1); activeVerts := (c + 1, r + 1) :: !activeVerts) else ();
              if not (inComp (c, r - 1)) then (setEdge (c + 1, r, 2); activeVerts := (c + 1, r) :: !activeVerts) else ();
              if not (inComp (c - 1, r)) then (setEdge (c, r, 3); activeVerts := (c, r) :: !activeVerts) else ()
            end) pixList

          (* Extract Eulerian loops and split at any repeated vertex into simple Jordan loops in O(P) *)
          val simpleLoops = ref []
          val _ = List.app (fn (svx, svy) =>
            let
              fun drainVertex () =
                case popLowestOutEdge (svx, svy) of
                  NONE => ()
                | SOME d0 =>
                    let
                      val path = DA.new (32, (0, 0))
                      fun pushV (vx, vy) =
                        let val pos = DA.length path in
                          DA.push (path, (vx, vy));
                          Array.update (posInPath, vIdx (vx, vy), pos)
                        end
                      fun clearFrom idx =
                        let
                          val plen = DA.length path
                          fun clr i =
                            if i >= plen then ()
                            else
                              let val (px, py) = DA.sub (path, i) in
                                Array.update (posInPath, vIdx (px, py), ~1);
                                clr (i + 1)
                              end
                        in
                          clr idx;
                          DA.truncate (path, idx)
                        end
                      val _ = pushV (svx, svy)
                      val (nx0, ny0) = stepVertex (svx, svy, d0)
                      fun walk (vx, vy, prevD) =
                        let
                          val vi = vIdx (vx, vy)
                          val dupIdx = Array.sub (posInPath, vi)
                        in
                          if dupIdx >= 0 then
                            let
                              val plen = DA.length path
                              val sub = List.tabulate (plen - dupIdx, fn k => DA.sub (path, dupIdx + k))
                            in
                              if List.length sub >= 4 then
                                simpleLoops := sub :: !simpleLoops
                              else ();
                              clearFrom dupIdx
                            end
                          else ();
                          pushV (vx, vy);
                          case chooseNextEdge (vx, vy, prevD) of
                            NONE => ()
                          | SOME dNext =>
                              let val (nx, ny) = stepVertex (vx, vy, dNext) in
                                walk (nx, ny, dNext)
                              end
                        end
                    in
                      walk (nx0, ny0, d0);
                      clearFrom 0;
                      drainVertex ()
                    end
            in
              drainVertex ()
            end) (!activeVerts)

          (* Convert pixel-corner loops to world rings and classify shells vs holes in pixel math space *)
          fun ringToWorld (pts : (int * int) list) : G.coord vector * real =
            let
              val simp = simplifyPixLoop pts
              val closed = case simp of [] => [] | p0 :: _ => simp @ [p0]
              val pvec = Vector.fromList closed
              val pn = Vector.length pvec
              fun pixShoelace (i, acc) =
                if i + 1 >= pn then 0.5 * acc
                else
                  let
                    val (ax, ay) = Vector.sub (pvec, i)
                    val (bx, by) = Vector.sub (pvec, i + 1)
                    val ya = Real.fromInt (~ay)
                    val yb = Real.fromInt (~by)
                  in
                    pixShoelace (i + 1, acc + (Real.fromInt ax * yb - Real.fromInt bx * ya))
                  end
              val vec = Vector.fromList (List.map (fn (vx, vy) =>
                let val (wx, wy) = GR.pixelToWorld gt (Real.fromInt vx, Real.fromInt vy) in
                  G.xy (wx, wy)
                end) closed)
            in
              (vec, pixShoelace (0, 0.0))
            end

          val ringsWithArea = List.map ringToWorld (!simpleLoops)
          val shells = List.filter (fn (_, a) => a > 0.0) ringsWithArea
          val holes = List.filter (fn (_, a) => a < 0.0) ringsWithArea
          (* Sort shells ascending by area so smallest enclosing shell is matched first *)
          val sortedShells = ListSort.sort (fn ((_, a1), (_, a2)) => Real.compare (a1, a2)) shells
          val shellHoles = Array.array (List.length sortedShells, [])
          val shellVec = Vector.fromList sortedShells

          fun findEnclosingShell (holeRing : G.coord vector, holeAreaAbs : real) : int option =
            if Vector.length holeRing < 4 then NONE
            else
              let
                val holePoly = G.normalize (G.polygon {exterior = holeRing, holes = Vector.fromList []})
                val probeOpt = GT.pointOnSurface holePoly
              in
                case probeOpt of
                  NONE => NONE
                | SOME c =>
                    let
                      val probe = G.point c
                      val ns = Vector.length shellVec
                      fun loop i =
                        if i >= ns then NONE
                        else
                          let
                            val (ext, sArea) = Vector.sub (shellVec, i)
                          in
                            if sArea <= holeAreaAbs then loop (i + 1)
                            else
                              let
                                val poly = G.normalize (G.polygon {exterior = ext, holes = Vector.fromList []})
                              in
                                if GT.covers (poly, probe) then SOME i else loop (i + 1)
                              end
                          end
                    in
                      loop 0
                    end
              end

          val _ = List.app (fn (hr, ha) =>
            case findEnclosingShell (hr, Real.abs ha) of
              SOME si => Array.update (shellHoles, si, hr :: Array.sub (shellHoles, si))
            | NONE => ()) holes

          val polys = Vector.tabulate (Vector.length shellVec, fn i =>
            let val (ext, _) = Vector.sub (shellVec, i) in
              {exterior = ext, holes = Vector.fromList (List.rev (Array.sub (shellHoles, i)))}
            end)
          val rawGeom =
            if Vector.length polys = 0 then G.empty G.XY (G.Polygon NONE)
            else if Vector.length polys = 1 then
              G.make NONE G.XY (G.Polygon (SOME (Vector.sub (polys, 0))))
            else
              G.make NONE G.XY (G.MultiPolygon polys)
        in
          G.withSrid (Option.mapPartial Crs.epsgCode (GR.crs raster)) (G.normalize rawGeom)
        end

      val numComps = DA.length compValDyn
    in
      List.tabulate (numComps, fn cid =>
        let
          val v = DA.sub (compValDyn, cid)
          val pix = DA.sub (compPixelsDyn, cid)
        in
          (v, traceComponentPolygons (cid, pix))
        end)
    end

  (* ---- Zonal stats and sampling ---- *)

  fun emptyZonalStat () : zonal_stat = {
    count = 0, sum = 0.0, min = 0.0, max = 0.0,
    mean = 0.0, stdDev = 0.0, median = 0.0, p25 = 0.0, p75 = 0.0
  }

  fun quantileSorted (arr : real array, q : real) : real =
    let
      val n = Array.length arr
    in
      if n = 0 then 0.0
      else if n = 1 then Array.sub (arr, 0)
      else
        let
          val pos = q * Real.fromInt (n - 1)
          val lo = Real.floor pos
          val hi = Real.ceil pos
          val frac = pos - Real.fromInt lo
          val vlo = Array.sub (arr, lo)
          val vhi = Array.sub (arr, hi)
        in
          vlo + frac * (vhi - vlo)
        end
    end

  fun zonalStats {raster, band, zones} : (int * zonal_stat) list =
    let
      val w = GR.width raster
      val h = GR.height raster
      val gt = GR.geotransform raster
      val bd = GR.band (raster, band)
      val ndOpt = GR.noData (raster, band)
      fun computeZone (zid : int, geom : G.t) : int * zonal_stat =
        if G.isEmpty geom then (zid, emptyZonalStat ())
        else
          case G.envelope geom of
            NONE => (zid, emptyZonalStat ())
          | SOME env =>
              let
                val corners = [
                  (#minX env, #minY env), (#maxX env, #minY env),
                  (#maxX env, #maxY env), (#minX env, #maxY env)
                ]
                val pixC = List.map (GR.worldToPixel gt) corners
                val initBox =
                  case pixC of
                    (c0, r0) :: _ => (c0, c0, r0, r0)
                  | [] => (0.0, 0.0, 0.0, 0.0)
                val (lc, hc, lr, hr) =
                  List.foldl (fn ((c, r), (a, b, d, e)) =>
                    (Real.min (a, c), Real.max (b, c), Real.min (d, r), Real.max (e, r)))
                    initBox (tl pixC)
                val wR = Real.fromInt w
                val hR = Real.fromInt h
                val disjoint =
                  not (isFiniteReal lc andalso isFiniteReal hc
                       andalso isFiniteReal lr andalso isFiniteReal hr)
                  orelse hc < ~1.0 orelse lc > wR orelse hr < ~1.0 orelse lr > hR
                val c0 = if disjoint orelse lc <= 1.0 then 0 else Int.max (0, Real.floor (Real.min (wR, lc)) - 1)
                val c1 = if disjoint then ~1
                         else if hc >= wR - 1.0 then w - 1
                         else Int.min (w - 1, Real.ceil (Real.max (0.0, hc)) + 1)
                val r0 = if disjoint orelse lr <= 1.0 then 0 else Int.max (0, Real.floor (Real.min (hR, lr)) - 1)
                val r1 = if disjoint then ~1
                         else if hr >= hR - 1.0 then h - 1
                         else Int.min (h - 1, Real.ceil (Real.max (0.0, hr)) + 1)
                val valsBuf = DA.new (64, 0.0)
                fun rLoop r =
                  if r > r1 then ()
                  else
                    let
                      fun cLoop c =
                        if c > c1 then ()
                        else
                          let
                            val v = readBandVal (bd, r * w + c)
                          in
                            if isFiniteReal v andalso not (GR.isNoDataValue (ndOpt, v)) then
                              let
                                val (wx, wy) = GR.pixelCenterToWorld gt (c, r)
                              in
                                if wx >= #minX env andalso wx <= #maxX env
                                   andalso wy >= #minY env andalso wy <= #maxY env
                                   andalso GT.covers (geom, G.point (G.xy (wx, wy)))
                                then DA.push (valsBuf, v)
                                else ()
                              end
                            else ();
                            cLoop (c + 1)
                          end
                    in
                      cLoop c0;
                      rLoop (r + 1)
                    end
                val _ = if c0 <= c1 andalso r0 <= r1 then rLoop r0 else ()
                val n = DA.length valsBuf
              in
                if n = 0 then (zid, emptyZonalStat ())
                else
                  let
                    val arr = Array.tabulate (n, fn i => DA.sub (valsBuf, i))
                    val _ = AS.sort Real.compare arr
                    val sum = Array.foldl (fn (x, s) => s + x) 0.0 arr
                    val mean = sum / Real.fromInt n
                    val mn = Array.sub (arr, 0)
                    val mx = Array.sub (arr, n - 1)
                    val m2 = Array.foldl (fn (x, acc) =>
                      let val d = x - mean in acc + d * d end) 0.0 arr
                    val stdDev = Math.sqrt (m2 / Real.fromInt n)
                  in
                    (zid, {
                      count = n,
                      sum = sum,
                      min = mn,
                      max = mx,
                      mean = mean,
                      stdDev = stdDev,
                      median = quantileSorted (arr, 0.5),
                      p25 = quantileSorted (arr, 0.25),
                      p75 = quantileSorted (arr, 0.75)
                    })
                  end
              end
    in
      List.map computeZone zones
    end

  fun sampleOne (bd : GR.band_data, w : int, h : int, gt : GR.geotransform,
                 ndOpt : real option, bilinear : bool, x : real, y : real) : real option =
    if not (isFiniteReal x andalso isFiniteReal y) then NONE
    else
      let
        val (sx, sy) = GR.worldToPixel gt (x, y)
      in
        if not (isFiniteReal sx andalso isFiniteReal sy)
           orelse sx < 0.0 orelse sx >= Real.fromInt w
           orelse sy < 0.0 orelse sy >= Real.fromInt h
        then NONE
        else
          let
            fun at (c, r) =
              if c < 0 orelse c >= w orelse r < 0 orelse r >= h then NONE
              else
                let val v = readBandVal (bd, r * w + c) in
                  if not (isFiniteReal v) orelse GR.isNoDataValue (ndOpt, v) then NONE
                  else SOME v
                end
            val cNear = clampInt (0, w - 1, Real.floor sx)
            val rNear = clampInt (0, h - 1, Real.floor sy)
          in
            if not bilinear then at (cNear, rNear)
            else
              case at (cNear, rNear) of
                NONE => NONE
              | SOME _ =>
                  let
                    val cx = sx - 0.5
                    val cy = sy - 0.5
                    val x0 = Real.floor cx
                    val y0 = Real.floor cy
                    val fx = cx - Real.fromInt x0
                    val fy = cy - Real.fromInt y0
                    fun acc (c, r, wt, (sv, sw)) =
                      if wt <= 0.0 then (sv, sw)
                      else case at (c, r) of
                        NONE => (sv, sw)
                      | SOME v => (sv + v * wt, sw + wt)
                    val a0 = (0.0, 0.0)
                    val a1 = acc (x0, y0, (1.0 - fx) * (1.0 - fy), a0)
                    val a2 = acc (x0 + 1, y0, fx * (1.0 - fy), a1)
                    val a3 = acc (x0, y0 + 1, (1.0 - fx) * fy, a2)
                    val (sv, sw) = acc (x0 + 1, y0 + 1, fx * fy, a3)
                  in
                    if sw > 1.0e~12 then SOME (sv / sw) else NONE
                  end
          end
      end

  fun samplePoints {raster, band, pts, bilinear} : real option vector =
    let
      val w = GR.width raster
      val h = GR.height raster
      val gt = GR.geotransform raster
      val bd = GR.band (raster, band)
      val ndOpt = GR.noData (raster, band)
    in
      Vector.map (fn c => sampleOne (bd, w, h, gt, ndOpt, bilinear, #x c, #y c)) pts
    end

  fun sampleProfile {raster, band, line, stepDist, bilinear} : profile_sample vector =
    if not (isFiniteReal stepDist) orelse stepDist <= 0.0 then
      E.fail (E.InvalidGeometry, "sampleProfile: stepDist must be finite and positive")
    else
      let
        val w = GR.width raster
        val h = GR.height raster
        val gt = GR.geotransform raster
        val bd = GR.band (raster, band)
        val ndOpt = GR.noData (raster, band)
        val parts =
          case #geom line of
            G.LineString cs => if Vector.length cs > 0 then [cs] else []
          | G.MultiLineString ls =>
              List.filter (fn cs => Vector.length cs > 0)
                (List.tabulate (Vector.length ls, fn i => Vector.sub (ls, i)))
          | _ => E.fail (E.InvalidGeometry, "sampleProfile: geometry must be LineString or MultiLineString")
        val maxProfileSamples = 1048576
        val estSamplesRef = ref 0.0
        val _ = List.app (fn cs =>
          let
            val n = Vector.length cs
            fun checkLoop (i, lenAcc) =
              if i >= n then lenAcc
              else
                let val c = Vector.sub (cs, i) in
                  if not (G.isFiniteCoord c) then
                    E.fail (E.InvalidGeometry, "sampleProfile: non-finite line coordinate")
                  else if i + 1 < n then
                    let
                      val b = Vector.sub (cs, i + 1)
                      val dx = #x b - #x c
                      val dy = #y b - #y c
                      val sl = Math.sqrt (dx * dx + dy * dy)
                    in
                      if not (isFiniteReal sl) then
                        E.fail (E.InvalidGeometry, "sampleProfile: segment length overflow")
                      else checkLoop (i + 1, lenAcc + sl)
                    end
                  else lenAcc
                end
            val partLen = checkLoop (0, 0.0)
            val partSamples = partLen / stepDist + 2.0
          in
            estSamplesRef := !estSamplesRef + partSamples;
            if not (isFiniteReal (!estSamplesRef))
               orelse !estSamplesRef > Real.fromInt maxProfileSamples
            then E.fail (E.LimitExceeded, "sampleProfile: sample count exceeds limit")
            else ()
          end) parts
        val out = DA.new (64, {dist = 0.0, coord = G.xy (0.0, 0.0), value = NONE})
        fun emit (d, c : G.coord) =
          DA.push (out, {
            dist = d,
            coord = c,
            value = sampleOne (bd, w, h, gt, ndOpt, bilinear, #x c, #y c)
          })
        fun interpOpt (t : real, a : real option, b : real option) : real option =
          case (a, b) of
            (SOME va, SOME vb) => SOME (va + t * (vb - va))
          | _ => NONE
        fun lerpCoord (a : G.coord, b : G.coord, t : real) : G.coord = {
          x = #x a + t * (#x b - #x a),
          y = #y a + t * (#y b - #y a),
          z = interpOpt (t, #z a, #z b),
          m = interpOpt (t, #m a, #m b)
        }
        val _ = List.app (fn cs =>
          let
            val n = Vector.length cs
            val cumDist = ref 0.0
            val stepIdx = ref 1
            val _ = emit (0.0, Vector.sub (cs, 0))
            fun segLoop i =
              if i + 1 >= n then ()
              else
                let
                  val a = Vector.sub (cs, i)
                  val b = Vector.sub (cs, i + 1)
                  val dx = #x b - #x a
                  val dy = #y b - #y a
                  val segLen = Math.sqrt (dx * dx + dy * dy)
                  val dStart = !cumDist
                  val dEnd = dStart + segLen
                in
                  if segLen > 1.0e~12 then
                    let
                      fun emitSteps () =
                        let val target = Real.fromInt (!stepIdx) * stepDist in
                          if target <= dEnd + 1.0e~12 then
                            let
                              val t = Real.min (1.0, Real.max (0.0, (target - dStart) / segLen))
                              val c = lerpCoord (a, b, t)
                            in
                              emit (target, c);
                              stepIdx := !stepIdx + 1;
                              emitSteps ()
                            end
                          else ()
                        end
                    in
                      emitSteps ()
                    end
                  else ();
                  cumDist := dEnd;
                  segLoop (i + 1)
                end
            val _ = segLoop 0
            val lastC = Vector.sub (cs, n - 1)
          in
            if DA.length out = 0 orelse Real.abs (#dist (DA.sub (out, DA.length out - 1)) - !cumDist) > 1.0e~9 then
              emit (!cumDist, lastC)
            else ()
          end) parts
      in
        DA.toVector out
      end

  (* ---- Map algebra, indices, focal kernels, and IDW filling ---- *)

  fun mapBands {rasters, bandIndices, outBandType, noData, f} : GR.t =
    if List.null rasters orelse List.length rasters <> List.length bandIndices then
      E.fail (E.InvalidGeometry, "mapBands: rasters and bandIndices must be non-empty and equal length")
    else
      let
        val r0 = hd rasters
        val w = GR.width r0
        val h = GR.height r0
        val gt = GR.geotransform r0
        val crs = GR.crs r0
        val npix = w * h
        val pairs = ListPair.zip (rasters, bandIndices)
        val bandInfos = List.map (fn (r, bi) =>
          if GR.width r <> w orelse GR.height r <> h then
            E.fail (E.InvalidGeometry, "mapBands: all rasters must have matching width and height")
          else (GR.band (r, bi), GR.noData (r, bi))) pairs
        val outNd =
          case noData of
            SOME v => v
          | NONE => defaultNoDataForType outBandType
        val outArr = Array.array (npix, outNd)
        val k = List.length bandInfos
        val buf = Array.array (k, 0.0)
        fun pixLoop i =
          if i >= npix then ()
          else
            let
              fun readAll ([], _) = true
                | readAll ((bd, ndOpt) :: rest, j) =
                    let val v = readBandVal (bd, i) in
                      if not (isFiniteReal v) orelse GR.isNoDataValue (ndOpt, v) then false
                      else (Array.update (buf, j, v); readAll (rest, j + 1))
                    end
            in
              if readAll (bandInfos, 0) then
                let
                  val vec = Vector.tabulate (k, fn j => Array.sub (buf, j))
                  val res = f vec
                in
                  if isFiniteReal res then Array.update (outArr, i, res) else ()
                end
              else ();
              pixLoop (i + 1)
            end
        val _ = pixLoop 0
        val outMeta : GR.band_meta = {
          name = NONE,
          noData = SOME outNd,
          scale = 1.0,
          offset = 0.0,
          unit = NONE
        }
      in
        GR.make {
          width = w,
          height = h,
          geotransform = gt,
          crs = crs,
          bands = Vector.fromList [packBand (outBandType, outArr)],
          meta = SOME (Vector.fromList [outMeta]),
          overviews = []
        }
      end

  fun normalizedDiffIndex (rA : GR.t, bA : int, rB : GR.t, bB : int) : GR.t =
    let
      val w = GR.width rA
      val h = GR.height rA
      val _ =
        if GR.width rB <> w orelse GR.height rB <> h then
          E.fail (E.InvalidGeometry, "normalized difference rasters must have matching width and height")
        else ()
      val bdA = GR.band (rA, bA)
      val ndA = GR.noData (rA, bA)
      val bdB = GR.band (rB, bB)
      val ndB = GR.noData (rB, bB)
      val npix = w * h
      val outNd = ~9999.0
      val outArr = Array.array (npix, outNd)
      fun loop i =
        if i >= npix then ()
        else
          let
            val va = readBandVal (bdA, i)
          in
            if isFiniteReal va andalso not (GR.isNoDataValue (ndA, va)) then
              let val vb = readBandVal (bdB, i) in
                if isFiniteReal vb andalso not (GR.isNoDataValue (ndB, vb)) then
                  let val denom = va + vb in
                    if Real.abs denom >= 1.0e~12 then
                      let val res = (va - vb) / denom in
                        if isFiniteReal res then Array.update (outArr, i, res) else ()
                      end
                    else ()
                  end
                else ()
              end
            else ();
            loop (i + 1)
          end
      val _ = loop 0
      val outMeta : GR.band_meta = {
        name = NONE,
        noData = SOME outNd,
        scale = 1.0,
        offset = 0.0,
        unit = NONE
      }
    in
      GR.make {
        width = w,
        height = h,
        geotransform = GR.geotransform rA,
        crs = GR.crs rA,
        bands = Vector.fromList [packBand (GR.F32, outArr)],
        meta = SOME (Vector.fromList [outMeta]),
        overviews = []
      }
    end

  fun ndvi {red, redBand, nir, nirBand} : GR.t =
    normalizedDiffIndex (nir, nirBand, red, redBand)

  fun ndwi {green, greenBand, nir, nirBand} : GR.t =
    normalizedDiffIndex (green, greenBand, nir, nirBand)

  fun focalKernel {raster, band, kernel, normalize} : GR.t =
    let
      val kh = Vector.length kernel
      val _ = if kh = 0 then E.fail (E.InvalidGeometry, "focalKernel: kernel cannot be empty") else ()
      val kw = Vector.length (Vector.sub (kernel, 0))
      val _ = if kw = 0 then E.fail (E.InvalidGeometry, "focalKernel: kernel rows cannot be empty") else ()
      val _ = Vector.app (fn row =>
        if Vector.length row <> kw then
          E.fail (E.InvalidGeometry, "focalKernel: kernel must be rectangular")
        else
          Vector.app (fn wt =>
            if isFiniteReal wt then ()
            else E.fail (E.InvalidGeometry, "focalKernel: kernel weights must be finite")) row) kernel
      val w = GR.width raster
      val h = GR.height raster
      val bd = GR.band (raster, band)
      val ndOpt = GR.noData (raster, band)
      val outNd = case ndOpt of SOME v => v | NONE => ~9999.0
      val halfW = kw div 2
      val halfH = kh div 2
      val arr = Array.array (w * h, outNd)
      fun at (c, r) =
        if c < 0 orelse c >= w orelse r < 0 orelse r >= h then NONE
        else
          let val v = readBandVal (bd, r * w + c) in
            if not (isFiniteReal v) orelse GR.isNoDataValue (ndOpt, v) then NONE
            else SOME v
          end
      fun rLoop r =
        if r >= h then ()
        else
          let
            fun cLoop c =
              if c >= w then ()
              else
                (case at (c, r) of
                  NONE => ()
                | SOME _ =>
                    let
                      fun kyLoop (ky, sv, sw) =
                        if ky >= kh then (sv, sw)
                        else
                          let
                            val krow = Vector.sub (kernel, ky)
                            val sr = r + ky - halfH
                            fun kxLoop (kx, sv', sw') =
                              if kx >= kw then (sv', sw')
                              else
                                let
                                  val wt = Vector.sub (krow, kx)
                                  val sc = c + kx - halfW
                                in
                                  case at (sc, sr) of
                                    NONE => kxLoop (kx + 1, sv', sw')
                                  | SOME v => kxLoop (kx + 1, sv' + v * wt, sw' + wt)
                                end
                            val (sv', sw') = kxLoop (0, sv, sw)
                          in
                            kyLoop (ky + 1, sv', sw')
                          end
                      val (sv, sw) = kyLoop (0, 0.0, 0.0)
                    in
                      if normalize then
                        if Real.abs sw > 1.0e~12 then
                          let val res = sv / sw in
                            if isFiniteReal res then Array.update (arr, r * w + c, res) else ()
                          end
                        else ()
                      else if isFiniteReal sv then
                        Array.update (arr, r * w + c, sv)
                      else ()
                    end;
                 cLoop (c + 1))
          in
            cLoop 0;
            rLoop (r + 1)
          end
      val _ = rLoop 0
      val outMeta : GR.band_meta = {
        name = #name (GR.bandMeta (raster, band)),
        noData = SOME outNd,
        scale = 1.0,
        offset = 0.0,
        unit = #unit (GR.bandMeta (raster, band))
      }
    in
      GR.make {
        width = w,
        height = h,
        geotransform = GR.geotransform raster,
        crs = GR.crs raster,
        bands = Vector.fromList [packBand (GR.F64, arr)],
        meta = SOME (Vector.fromList [outMeta]),
        overviews = []
      }
    end

  fun fillNoData {raster, band, maxSearchDist, smoothingPasses} : GR.t =
    if not (isFiniteReal maxSearchDist) orelse maxSearchDist < 0.0 orelse smoothingPasses < 0 then
      E.fail (E.InvalidGeometry, "fillNoData: maxSearchDist and smoothingPasses must be non-negative")
    else
      let
        val w = GR.width raster
        val h = GR.height raster
        val bd = GR.band (raster, band)
        val meta = GR.bandMeta (raster, band)
        val ndOpt = #noData meta
        val outNd = case ndOpt of SOME v => v | NONE => defaultNoDataForType (GR.bandType bd)
        val npix = w * h
        val srcVals = Array.tabulate (npix, fn i => readBandVal (bd, i))
        val valid = Array.tabulate (npix, fn i =>
          let val v = Array.sub (srcVals, i) in
            isFiniteReal v andalso not (GR.isNoDataValue (ndOpt, v))
          end)
        val outArr = Array.tabulate (npix, fn i =>
          if Array.sub (valid, i) then Array.sub (srcVals, i) else outNd)
        val filledMask = Array.array (npix, false)
        val filledIndices = DA.new (64, 0)
        val wR = Real.fromInt w
        val wSqR = wR * wR
        val maxDim = Int.max (w, h)
        val maxR =
          if maxSearchDist >= Real.fromInt maxDim then maxDim
          else Real.ceil maxSearchDist
        val maxDistSq = maxSearchDist * maxSearchDist
        fun fillCell (c, r) =
          let
            val idx = r * w + c
            val r0 = Int.max (0, r - maxR)
            val r1 = Int.min (h - 1, r + maxR)
            fun rLoop (sr, sv, sw) =
              if sr > r1 then (sv, sw)
              else
                let
                  val dy = Real.fromInt (sr - r)
                  val dy2 = dy * dy
                  val rem2 = maxDistSq - dy2
                in
                  if rem2 < 0.0 then rLoop (sr + 1, sv, sw)
                  else
                    let
                      val maxDx =
                        if rem2 >= wSqR then w
                        else Real.floor (Math.sqrt rem2)
                      val c0 = Int.max (0, c - maxDx)
                      val c1 = Int.min (w - 1, c + maxDx)
                      val rowOff = sr * w
                      fun cLoop (sc, sv', sw') =
                        if sc > c1 then (sv', sw')
                        else
                          let
                            val dx = Real.fromInt (sc - c)
                            val d2 = dx * dx + dy2
                            val si = rowOff + sc
                          in
                            if d2 > 0.0 andalso d2 <= maxDistSq andalso Array.sub (valid, si) then
                              let val wt = 1.0 / d2 in
                                cLoop (sc + 1, sv' + Array.sub (srcVals, si) * wt, sw' + wt)
                              end
                            else cLoop (sc + 1, sv', sw')
                          end
                      val (sv', sw') = cLoop (c0, sv, sw)
                    in
                      rLoop (sr + 1, sv', sw')
                    end
                end
            val (sv, sw) = rLoop (r0, 0.0, 0.0)
          in
            if sw > 0.0 then (
              Array.update (outArr, idx, sv / sw);
              Array.update (filledMask, idx, true);
              DA.push (filledIndices, idx)
            ) else ()
          end
        val _ =
          let
            fun rLoop r =
              if r >= h then ()
              else
                let
                  fun cLoop c =
                    if c >= w then ()
                    else
                      (if not (Array.sub (valid, r * w + c)) then fillCell (c, r) else ();
                       cLoop (c + 1))
                in
                  cLoop 0;
                  rLoop (r + 1)
                end
          in
            rLoop 0
          end
        val nFilled = DA.length filledIndices
        val _ =
          if nFilled > 0 andalso smoothingPasses > 0 then
            let
              val tmpArr = Array.array (nFilled, 0.0)
              fun hasVal idx = Array.sub (valid, idx) orelse Array.sub (filledMask, idx)
              fun smoothPass () =
                let
                  fun compute i =
                    if i >= nFilled then ()
                    else
                      let
                        val idx = DA.sub (filledIndices, i)
                        val r = idx div w
                        val c = idx mod w
                        fun accNbr (nr, nc, sv, cnt) =
                          if nr >= 0 andalso nr < h andalso nc >= 0 andalso nc < w then
                            let val ni = nr * w + nc in
                              if hasVal ni then (sv + Array.sub (outArr, ni), cnt + 1)
                              else (sv, cnt)
                            end
                          else (sv, cnt)
                        val (s0, k0) = (Array.sub (outArr, idx), 1)
                        val (s1, k1) = accNbr (r - 1, c, s0, k0)
                        val (s2, k2) = accNbr (r + 1, c, s1, k1)
                        val (s3, k3) = accNbr (r, c - 1, s2, k2)
                        val (s4, k4) = accNbr (r, c + 1, s3, k3)
                      in
                        Array.update (tmpArr, i, s4 / Real.fromInt k4);
                        compute (i + 1)
                      end
                  fun writeBack i =
                    if i >= nFilled then ()
                    else (
                      Array.update (outArr, DA.sub (filledIndices, i), Array.sub (tmpArr, i));
                      writeBack (i + 1)
                    )
                in
                  compute 0;
                  writeBack 0
                end
              fun runSmooth p =
                if p >= smoothingPasses then ()
                else (smoothPass (); runSmooth (p + 1))
            in
              runSmooth 0
            end
          else ()
      in
        GR.make {
          width = w,
          height = h,
          geotransform = GR.geotransform raster,
          crs = GR.crs raster,
          bands = Vector.fromList [packBand (GR.bandType bd, outArr)],
          meta = SOME (Vector.fromList [meta]),
          overviews = []
        }
      end
end
