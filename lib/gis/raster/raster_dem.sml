(* Digital Elevation Model (DEM) terrain derivatives, Marching Squares
   elevation contours and filled contour bands, line-of-sight viewshed, and
   D8 hydrological modeling (docs/plans/lib/gis.md, M14).

   Implements: RASTER_DEM *)
structure RasterDem :> RASTER_DEM =
struct
  structure E = GisError
  structure G = GeoGeom
  structure GO = GeoOverlay
  structure GR = GeoRaster
  structure B = Binary
  structure PQ = PriorityQueue
  structure DA = DynArray
  structure AS = ArraySort

  datatype slope_method = Horn | ZevenbergenThorne
  datatype slope_unit = Degrees | Radians | Percent

  type contour_band = {
    low : real,
    high : real,
    geom : G.t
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

  fun clampRoundInt (lo : int, hi : int, x : real) : int =
    if Real.isNan x then lo
    else if x <= Real.fromInt lo then lo
    else if x >= Real.fromInt hi then hi
    else
      let val r = Real.round x in
        if r < lo then lo else if r > hi then hi else r
      end

  fun realToInt32 (x : real) : Int32.int =
    if Real.isNan x then Int32.fromInt 0
    else if x <= ~2147483648.0 then valOf Int32.minInt
    else if x >= 2147483647.0 then valOf Int32.maxInt
    else Int32.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST x)

  fun packF64 (arr : real array) : GR.band_data =
    Tiff.BandF64 (Vector.tabulate (Array.length arr, fn i => Array.sub (arr, i)))

  fun packU8 (arr : int array) : GR.band_data =
    Tiff.BandU8 (Word8Vector.tabulate (Array.length arr, fn i =>
      Word8.fromInt (Int.max (0, Int.min (255, Array.sub (arr, i))))))

  fun packS32 (arr : int array) : GR.band_data =
    Tiff.BandS32 (Vector.tabulate (Array.length arr, fn i =>
      Int32.fromInt (Array.sub (arr, i))))

  fun extractDem (dem : GR.t, band : int) : int * int * real array * bool array * real =
    let
      val w = GR.width dem
      val h = GR.height dem
      val bd = GR.band (dem, band)
      val ndOpt = GR.noData (dem, band)
      val npix = w * h
      val vals = Array.tabulate (npix, fn i => readBandVal (bd, i))
      val valid = Array.tabulate (npix, fn i =>
        let val v = Array.sub (vals, i) in
          isFiniteReal v andalso not (GR.isNoDataValue (ndOpt, v))
        end)
      val outNd = case ndOpt of SOME v => if isFiniteReal v then v else ~9999.0 | NONE => ~9999.0
    in
      (w, h, vals, valid, outNd)
    end

  fun makeFloatRaster (template : GR.t, outNd : real, arr : real array) : GR.t =
    let
      val meta : GR.band_meta = {
        name = NONE,
        noData = SOME outNd,
        scale = 1.0,
        offset = 0.0,
        unit = NONE
      }
    in
      GR.make {
        width = GR.width template,
        height = GR.height template,
        geotransform = GR.geotransform template,
        crs = GR.crs template,
        bands = Vector.fromList [packF64 arr],
        meta = SOME (Vector.fromList [meta]),
        overviews = []
      }
    end

  type grad_xform = {
    m00 : real, m01 : real,
    m10 : real, m11 : real
  }

  fun precomputeGradTransform (gt : GR.geotransform) : grad_xform =
    let
      val _ = ignore (GR.worldToPixel gt (0.0, 0.0))
      val a = #pixelWidth gt
      val b = #rotX gt
      val c = #rotY gt
      val d = #pixelHeight gt
    in
      if Real.== (b, 0.0) andalso Real.== (c, 0.0) then
        if Real.== (a, 0.0) orelse Real.== (d, 0.0) then
          E.fail (E.InvalidGeometry, "DEM pixel spacing must be positive")
        else
          {m00 = 1.0 / a, m01 = 0.0, m10 = 0.0, m11 = 1.0 / d}
      else
        let val det = a * d - b * c in
          if not (isFiniteReal det) orelse Real.abs det <= 1.0e~30 then
            E.fail (E.InvalidGeometry, "DEM geotransform is singular")
          else
            {m00 = d / det, m01 = ~c / det, m10 = ~b / det, m11 = a / det}
        end
    end

  (* Compute local terrain partial derivatives (dz/dX_east, dz/dY_north) via J^{-T} *)
  fun cellGradient (w : int, h : int, vals : real array, valid : bool array,
                    gxform : grad_xform, method : slope_method, zScale : real,
                    c : int, r : int) : real * real =
    let
      val zc = Array.sub (vals, r * w + c)
      fun zAt (cc, rr) =
        if cc < 0 orelse cc >= w orelse rr < 0 orelse rr >= h then zc
        else
          let val idx = rr * w + cc in
            if Array.sub (valid, idx) then Array.sub (vals, idx) else zc
          end
      val (dzdCol, dzdRow) =
        case method of
          Horn =>
            let
              val zNW = zAt (c - 1, r - 1)
              val zN  = zAt (c,     r - 1)
              val zNE = zAt (c + 1, r - 1)
              val zW  = zAt (c - 1, r)
              val zE  = zAt (c + 1, r)
              val zSW = zAt (c - 1, r + 1)
              val zS  = zAt (c,     r + 1)
              val zSE = zAt (c + 1, r + 1)
              val s8 = 0.125 * zScale
            in
              (((zNE + 2.0 * zE + zSE) - (zNW + 2.0 * zW + zSW)) * s8,
               ((zSW + 2.0 * zS + zSE) - (zNW + 2.0 * zN + zNE)) * s8)
            end
        | ZevenbergenThorne =>
            let
              val zN = zAt (c, r - 1)
              val zS = zAt (c, r + 1)
              val zW = zAt (c - 1, r)
              val zE = zAt (c + 1, r)
              val s2 = 0.5 * zScale
            in
              ((zE - zW) * s2, (zS - zN) * s2)
            end
    in
      (#m00 gxform * dzdCol + #m01 gxform * dzdRow,
       #m10 gxform * dzdCol + #m11 gxform * dzdRow)
    end

  fun checkSpacing (gt : GR.geotransform) : unit =
    let
      val _ = ignore (GR.worldToPixel gt (0.0, 0.0))
      val dx = Math.sqrt (#pixelWidth gt * #pixelWidth gt + #rotY gt * #rotY gt)
      val dy = Math.sqrt (#rotX gt * #rotX gt + #pixelHeight gt * #pixelHeight gt)
    in
      if dx <= 0.0 orelse dy <= 0.0 then
        E.fail (E.InvalidGeometry, "DEM pixel spacing must be positive")
      else ()
    end

  fun slope {dem, band, method, unit, zFactor} : GR.t =
    if not (isFiniteReal zFactor) orelse zFactor <= 0.0 then
      E.fail (E.InvalidGeometry, "slope: zFactor must be finite and positive")
    else
      let
        val gt = GR.geotransform dem
        val gxform = precomputeGradTransform gt
        val (w, h, vals, valid, outNd) = extractDem (dem, band)
        val out = Array.array (w * h, outNd)
        val radToDeg = 180.0 / Math.pi
        fun rLoop r =
          if r >= h then ()
          else
            let
              val rowOff = r * w
              fun cLoop c =
                if c >= w then ()
                else
                  let val idx = rowOff + c in
                    if Array.sub (valid, idx) then
                      let
                        val (gx, gy) = cellGradient (w, h, vals, valid, gxform, method, zFactor, c, r)
                        val mag = Math.sqrt (gx * gx + gy * gy)
                        val v =
                          case unit of
                            Percent => mag * 100.0
                          | Radians => Math.atan mag
                          | Degrees => Math.atan mag * radToDeg
                      in
                        Array.update (out, idx, v)
                      end
                    else ();
                    cLoop (c + 1)
                  end
            in
              cLoop 0;
              rLoop (r + 1)
            end
        val _ = rLoop 0
      in
        makeFloatRaster (dem, outNd, out)
      end

  fun aspect {dem, band, method, zFactor} : GR.t =
    if not (isFiniteReal zFactor) orelse zFactor <= 0.0 then
      E.fail (E.InvalidGeometry, "aspect: zFactor must be finite and positive")
    else
      let
        val gt = GR.geotransform dem
        val gxform = precomputeGradTransform gt
        val (w, h, vals, valid, outNd) = extractDem (dem, band)
        val out = Array.array (w * h, outNd)
        val radToDeg = 180.0 / Math.pi
        fun rLoop r =
          if r >= h then ()
          else
            let
              val rowOff = r * w
              fun cLoop c =
                if c >= w then ()
                else
                  let val idx = rowOff + c in
                    if Array.sub (valid, idx) then
                      let
                        val (gx, gy) = cellGradient (w, h, vals, valid, gxform, method, 1.0, c, r)
                        val magSq = gx * gx + gy * gy
                      in
                        if magSq < 1.0e~24 then
                          Array.update (out, idx, ~1.0)
                        else
                          let
                            val deg = Math.atan2 (~gx, ~gy) * radToDeg
                            val az = if deg < 0.0 then deg + 360.0 else deg
                          in
                            Array.update (out, idx, if az >= 360.0 then 0.0 else az)
                          end
                      end
                    else ();
                    cLoop (c + 1)
                  end
            in
              cLoop 0;
              rLoop (r + 1)
            end
        val _ = rLoop 0
      in
        makeFloatRaster (dem, outNd, out)
      end

  fun hillshadeForDir (w : int, h : int, vals : real array, valid : bool array,
                       gxform : grad_xform, zScale : real,
                       azDeg : real, altDeg : real, outNd : real) : real array =
    let
      val degToRad = Math.pi / 180.0
      val azRad = azDeg * degToRad
      val altRad = altDeg * degToRad
      val cosAlt = Math.cos altRad
      val sinAlt = Math.sin altRad
      val sunE = Math.sin azRad * cosAlt
      val sunN = Math.cos azRad * cosAlt
      val out = Array.array (w * h, outNd)
      fun rLoop r =
        if r >= h then ()
        else
          let
            val rowOff = r * w
            fun cLoop c =
              if c >= w then ()
              else
                let val idx = rowOff + c in
                  if Array.sub (valid, idx) then
                    let
                      val (gx, gy) = cellGradient (w, h, vals, valid, gxform, Horn, zScale, c, r)
                      val norm = Math.sqrt (1.0 + gx * gx + gy * gy)
                      val dot = ((~gx) * sunE + (~gy) * sunN + sinAlt) / norm
                      val shade = 255.0 * Real.max (0.0, Real.min (1.0, dot))
                    in
                      Array.update (out, idx, shade)
                    end
                  else ();
                  cLoop (c + 1)
                end
          in
            cLoop 0;
            rLoop (r + 1)
          end
      val _ = rLoop 0
    in
      out
    end

  fun hillshade {dem, band, azimuthDeg, altitudeDeg, zFactor, scale} : GR.t =
    if not (isFiniteReal azimuthDeg andalso isFiniteReal altitudeDeg
            andalso isFiniteReal zFactor andalso isFiniteReal scale)
       orelse zFactor <= 0.0 orelse scale <= 0.0
       orelse altitudeDeg < 0.0 orelse altitudeDeg > 90.0
    then E.fail (E.InvalidGeometry, "hillshade: invalid illumination or scale parameters")
    else
      let
        val gt = GR.geotransform dem
        val gxform = precomputeGradTransform gt
        val (w, h, vals, valid, outNd) = extractDem (dem, band)
        val out = hillshadeForDir (w, h, vals, valid, gxform, zFactor / scale, azimuthDeg, altitudeDeg, outNd)
      in
        makeFloatRaster (dem, outNd, out)
      end

  fun hillshadeMulti {dem, band, altitudeDeg, zFactor, scale} : GR.t =
    if not (isFiniteReal altitudeDeg andalso isFiniteReal zFactor andalso isFiniteReal scale)
       orelse zFactor <= 0.0 orelse scale <= 0.0
       orelse altitudeDeg < 0.0 orelse altitudeDeg > 90.0
    then E.fail (E.InvalidGeometry, "hillshadeMulti: invalid illumination or scale parameters")
    else
      let
        val gt = GR.geotransform dem
        val gxform = precomputeGradTransform gt
        val (w, h, vals, valid, outNd) = extractDem (dem, band)
        val zScale = zFactor / scale
        val degToRad = Math.pi / 180.0
        val altRad = altitudeDeg * degToRad
        val cosAlt = Math.cos altRad
        val sinAlt = Math.sin altRad
        fun sunVec azDeg =
          let val a = azDeg * degToRad in (Math.sin a * cosAlt, Math.cos a * cosAlt) end
        val (s1E, s1N) = sunVec 225.0
        val (s2E, s2N) = sunVec 270.0
        val (s3E, s3N) = sunVec 315.0
        val (s4E, s4N) = sunVec 360.0
        val out = Array.array (w * h, outNd)
        fun clamp01 x = if x <= 0.0 then 0.0 else if x >= 1.0 then 1.0 else x
        fun rLoop r =
          if r >= h then ()
          else
            let
              val rowOff = r * w
              fun cLoop c =
                if c >= w then ()
                else
                  let val idx = rowOff + c in
                    if Array.sub (valid, idx) then
                      let
                        val (gx, gy) = cellGradient (w, h, vals, valid, gxform, Horn, zScale, c, r)
                        val invNorm = 1.0 / Math.sqrt (1.0 + gx * gx + gy * gy)
                        val nx = ~gx
                        val ny = ~gy
                        val d1 = clamp01 ((nx * s1E + ny * s1N + sinAlt) * invNorm)
                        val d2 = clamp01 ((nx * s2E + ny * s2N + sinAlt) * invNorm)
                        val d3 = clamp01 ((nx * s3E + ny * s3N + sinAlt) * invNorm)
                        val d4 = clamp01 ((nx * s4E + ny * s4N + sinAlt) * invNorm)
                      in
                        Array.update (out, idx, 63.75 * (d1 + d2 + d3 + d4))
                      end
                    else ();
                    cLoop (c + 1)
                  end
            in
              cLoop 0;
              rLoop (r + 1)
            end
        val _ = rLoop 0
      in
        makeFloatRaster (dem, outNd, out)
      end

  val nbrs8Dc = Vector.fromList [~1, 0, 1, ~1, 1, ~1, 0, 1]
  val nbrs8Dr = Vector.fromList [~1, ~1, ~1, 0, 0, 1, 1, 1]

  fun tri {dem, band} : GR.t =
    let
      val (w, h, vals, valid, outNd) = extractDem (dem, band)
      val out = Array.array (w * h, outNd)
      fun rLoop r =
        if r >= h then ()
        else
          let
            val rowOff = r * w
            fun cLoop c =
              if c >= w then ()
              else
                let val idx = rowOff + c in
                  if Array.sub (valid, idx) then
                    let
                      val zc = Array.sub (vals, idx)
                      fun kLoop (k, acc) =
                        if k >= 8 then acc
                        else
                          let
                            val nc = c + Vector.sub (nbrs8Dc, k)
                            val nr = r + Vector.sub (nbrs8Dr, k)
                          in
                            if nc >= 0 andalso nc < w andalso nr >= 0 andalso nr < h then
                              let val ni = nr * w + nc in
                                if Array.sub (valid, ni) then
                                  let val d = Array.sub (vals, ni) - zc in
                                    kLoop (k + 1, acc + d * d)
                                  end
                                else kLoop (k + 1, acc)
                              end
                            else kLoop (k + 1, acc)
                          end
                    in
                      Array.update (out, idx, Math.sqrt (kLoop (0, 0.0)))
                    end
                  else ();
                  cLoop (c + 1)
                end
          in
            cLoop 0;
            rLoop (r + 1)
          end
      val _ = rLoop 0
    in
      makeFloatRaster (dem, outNd, out)
    end

  fun tpi {dem, band} : GR.t =
    let
      val (w, h, vals, valid, outNd) = extractDem (dem, band)
      val out = Array.array (w * h, outNd)
      fun rLoop r =
        if r >= h then ()
        else
          let
            val rowOff = r * w
            fun cLoop c =
              if c >= w then ()
              else
                let val idx = rowOff + c in
                  if Array.sub (valid, idx) then
                    let
                      val zc = Array.sub (vals, idx)
                      fun kLoop (k, s, cnt) =
                        if k >= 8 then (s, cnt)
                        else
                          let
                            val nc = c + Vector.sub (nbrs8Dc, k)
                            val nr = r + Vector.sub (nbrs8Dr, k)
                          in
                            if nc >= 0 andalso nc < w andalso nr >= 0 andalso nr < h then
                              let val ni = nr * w + nc in
                                if Array.sub (valid, ni) then
                                  kLoop (k + 1, s + Array.sub (vals, ni), cnt + 1)
                                else kLoop (k + 1, s, cnt)
                              end
                            else kLoop (k + 1, s, cnt)
                          end
                      val (sum, cnt) = kLoop (0, 0.0, 0)
                      val v = if cnt = 0 then 0.0 else zc - sum / Real.fromInt cnt
                    in
                      Array.update (out, idx, v)
                    end
                  else ();
                  cLoop (c + 1)
                end
          in
            cLoop 0;
            rLoop (r + 1)
          end
      val _ = rLoop 0
    in
      makeFloatRaster (dem, outNd, out)
    end

  fun roughness {dem, band} : GR.t =
    let
      val (w, h, vals, valid, outNd) = extractDem (dem, band)
      val out = Array.array (w * h, outNd)
      fun rLoop r =
        if r >= h then ()
        else
          let
            val rowOff = r * w
            fun cLoop c =
              if c >= w then ()
              else
                let val idx = rowOff + c in
                  if Array.sub (valid, idx) then
                    let
                      val zc = Array.sub (vals, idx)
                      fun kLoop (k, lo, hi) =
                        if k >= 8 then (lo, hi)
                        else
                          let
                            val nc = c + Vector.sub (nbrs8Dc, k)
                            val nr = r + Vector.sub (nbrs8Dr, k)
                          in
                            if nc >= 0 andalso nc < w andalso nr >= 0 andalso nr < h then
                              let val ni = nr * w + nc in
                                if Array.sub (valid, ni) then
                                  let val z = Array.sub (vals, ni) in
                                    kLoop (k + 1, Real.min (lo, z), Real.max (hi, z))
                                  end
                                else kLoop (k + 1, lo, hi)
                              end
                            else kLoop (k + 1, lo, hi)
                          end
                      val (mn, mx) = kLoop (0, zc, zc)
                    in
                      Array.update (out, idx, mx - mn)
                    end
                  else ();
                  cLoop (c + 1)
                end
          in
            cLoop 0;
            rLoop (r + 1)
          end
      val _ = rLoop 0
    in
      makeFloatRaster (dem, outNd, out)
    end

  (* ---- Contours (Marching Squares with exact edge-key stitching) ---- *)

  fun contours {dem, band, interval, base} : (real * G.t) list =
    if not (isFiniteReal interval andalso isFiniteReal base) orelse interval <= 0.0 then
      E.fail (E.InvalidGeometry, "contours: interval must be finite and positive")
    else
      let
        val (w, h, vals, valid, _) = extractDem (dem, band)
        val gt = GR.geotransform dem
        val sridOpt = Option.mapPartial Crs.epsgCode (GR.crs dem)
        val npix = w * h
        val minmax =
          let
            fun loop (i, acc) =
              if i >= npix then acc
              else if Array.sub (valid, i) then
                let val z = Array.sub (vals, i) in
                  case acc of
                    NONE => loop (i + 1, SOME (z, z))
                  | SOME (lo, hi) => loop (i + 1, SOME (Real.min (lo, z), Real.max (hi, z)))
                end
              else loop (i + 1, acc)
          in
            loop (0, NONE)
          end
      in
        case minmax of
          NONE => []
        | SOME (minZ, maxZ) =>
            if w < 2 orelse h < 2 then []
            else
              let
                val maxContourLevels = 65536
                val loR = (minZ - base) / interval
                val hiR = (maxZ - base) / interval
                val () =
                  if not (isFiniteReal loR andalso isFiniteReal hiR
                          andalso isFiniteReal (hiR - loR))
                     orelse hiR - loR > Real.fromInt maxContourLevels + 2.0
                  then
                    E.fail (E.LimitExceeded, "contours: elevation range / interval exceeds limit")
                  else ()
                val kMinInf = Real.toLargeInt IEEEReal.TO_POSINF loR
                val kMaxInf = Real.toLargeInt IEEEReal.TO_NEGINF hiR
                val levels =
                  if IntInf.> (kMinInf, kMaxInf) then []
                  else
                    let
                      val countInf = IntInf.+ (IntInf.- (kMaxInf, kMinInf), IntInf.fromInt 1)
                    in
                      if IntInf.> (countInf, IntInf.fromInt maxContourLevels) then
                        E.failDetail (E.LimitExceeded, "contours: level count exceeds limit",
                          IntInf.toString countInf)
                      else
                        List.tabulate (IntInf.toInt countInf, fn i =>
                          base + Real.fromLargeInt (IntInf.+ (kMinInf, IntInf.fromInt i)) * interval)
                    end
                (* Edge key encoding:
                   Horizontal edge between (c, r) and (c+1, r): 2 * (r * w + c)
                   Vertical   edge between (c, r) and (c, r+1): 2 * (r * w + c) + 1 *)
                fun hEdge (c, r) = 2 * (r * w + c)
                fun vEdge (c, r) = 2 * (r * w + c) + 1
                val maxEdgeKey = 2 * w * h
                val adj1 = Array.array (maxEdgeKey, ~1)
                val adj2 = Array.array (maxEdgeKey, ~1)
                val visited = Array.array (maxEdgeKey, false)
                val edgeCoord = Array.array (maxEdgeKey, (0.0, 0.0))
                val usedEdgeKeys = DA.new (128, 0)

                fun addSegment (ek1 : int, p1 : real * real, ek2 : int, p2 : real * real) =
                  let
                    fun addAdj (ek, nbr, pt) =
                      if Array.sub (adj1, ek) = ~1 then (
                        Array.update (adj1, ek, nbr);
                        Array.update (edgeCoord, ek, pt);
                        DA.push (usedEdgeKeys, ek)
                      ) else if Array.sub (adj2, ek) = ~1 then
                        Array.update (adj2, ek, nbr)
                      else ()
                  in
                    if ek1 = ek2 then ()
                    else (
                      addAdj (ek1, ek2, p1);
                      addAdj (ek2, ek1, p2)
                    )
                  end

                fun extractLevel (level : real) : (real * G.t) option =
                  let
                    val _ = DA.app (fn ek => (
                      Array.update (adj1, ek, ~1);
                      Array.update (adj2, ek, ~1);
                      Array.update (visited, ek, false)
                    )) usedEdgeKeys
                    val _ = DA.clear usedEdgeKeys

                    fun interp (c0, r0, z0, c1, r1, z1) : real * real =
                      let
                        val dz = z1 - z0
                        val t = if Real.abs dz < 1.0e~18 then 0.5 else Real.max (0.0, Real.min (1.0, (level - z0) / dz))
                        val fc = Real.fromInt c0 + t * Real.fromInt (c1 - c0) + 0.5
                        val fr = Real.fromInt r0 + t * Real.fromInt (r1 - r0) + 0.5
                      in
                        GR.pixelToWorld gt (fc, fr)
                      end

                    fun quadLoop r =
                      if r + 1 >= h then ()
                      else
                        let
                          fun cLoop c =
                            if c + 1 >= w then ()
                            else
                              let
                                val i00 = r * w + c
                                val i10 = r * w + (c + 1)
                                val i11 = (r + 1) * w + (c + 1)
                                val i01 = (r + 1) * w + c
                              in
                                if Array.sub (valid, i00) andalso Array.sub (valid, i10)
                                   andalso Array.sub (valid, i11) andalso Array.sub (valid, i01)
                                then
                                  let
                                    val z00 = Array.sub (vals, i00)
                                    val z10 = Array.sub (vals, i10)
                                    val z11 = Array.sub (vals, i11)
                                    val z01 = Array.sub (vals, i01)
                                    val b00 = if z00 >= level then 8 else 0
                                    val b10 = if z10 >= level then 4 else 0
                                    val b11 = if z11 >= level then 2 else 0
                                    val b01 = if z01 >= level then 1 else 0
                                    val code = b00 + b10 + b11 + b01
                                  in
                                    if code = 0 orelse code = 15 then ()
                                    else
                                      let
                                        fun topEdge () = (hEdge (c, r), interp (c, r, z00, c + 1, r, z10))
                                        fun rightEdge () = (vEdge (c + 1, r), interp (c + 1, r, z10, c + 1, r + 1, z11))
                                        fun botEdge () = (hEdge (c, r + 1), interp (c, r + 1, z01, c + 1, r + 1, z11))
                                        fun leftEdge () = (vEdge (c, r), interp (c, r, z00, c, r + 1, z01))
                                        fun emit (e1, e2) =
                                          let
                                            val (k1, p1) = e1 ()
                                            val (k2, p2) = e2 ()
                                          in
                                            addSegment (k1, p1, k2, p2)
                                          end
                                      in
                                        case code of
                                          1  => emit (leftEdge, botEdge)
                                        | 14 => emit (leftEdge, botEdge)
                                        | 2  => emit (botEdge, rightEdge)
                                        | 13 => emit (botEdge, rightEdge)
                                        | 3  => emit (leftEdge, rightEdge)
                                        | 12 => emit (leftEdge, rightEdge)
                                        | 4  => emit (topEdge, rightEdge)
                                        | 11 => emit (topEdge, rightEdge)
                                        | 6  => emit (topEdge, botEdge)
                                        | 9  => emit (topEdge, botEdge)
                                        | 7  => emit (leftEdge, topEdge)
                                        | 8  => emit (leftEdge, topEdge)
                                        | 5  =>
                                            let val zc = 0.25 * (z00 + z10 + z11 + z01) in
                                              if zc >= level then (
                                                emit (leftEdge, topEdge);
                                                emit (botEdge, rightEdge)
                                              ) else (
                                                emit (leftEdge, botEdge);
                                                emit (topEdge, rightEdge)
                                              )
                                            end
                                        | 10 =>
                                            let val zc = 0.25 * (z00 + z10 + z11 + z01) in
                                              if zc >= level then (
                                                emit (leftEdge, botEdge);
                                                emit (topEdge, rightEdge)
                                              ) else (
                                                emit (leftEdge, topEdge);
                                                emit (botEdge, rightEdge)
                                              )
                                            end
                                        | _ => ()
                                      end
                                  end
                                else ();
                                cLoop (c + 1)
                              end
                        in
                          cLoop 0;
                          quadLoop (r + 1)
                        end

                    val _ = quadLoop 0
                    val numKeys = DA.length usedEdgeKeys
                  in
                    if numKeys = 0 then NONE
                    else
                      let
                        val lines = ref []
                        fun traceChain (startK : int, closeLoop : bool) =
                          let
                            val pts = DA.new (32, G.xy (0.0, 0.0))
                            fun pushUnique (wx, wy) =
                              let val c = G.xy (wx, wy) in
                                if DA.length pts = 0 then DA.push (pts, c)
                                else
                                  let val prev = DA.sub (pts, DA.length pts - 1) in
                                    if Real.abs (#x prev - wx) > 1.0e~12
                                       orelse Real.abs (#y prev - wy) > 1.0e~12
                                    then DA.push (pts, c)
                                    else ()
                                  end
                              end
                            fun step (prevK, curK) =
                              let
                                val _ = Array.update (visited, curK, true)
                                val (wx, wy) = Array.sub (edgeCoord, curK)
                                val _ = pushUnique (wx, wy)
                                val n1 = Array.sub (adj1, curK)
                                val n2 = Array.sub (adj2, curK)
                                val nextK =
                                  if n1 <> ~1 andalso n1 <> prevK andalso not (Array.sub (visited, n1)) then n1
                                  else if n2 <> ~1 andalso n2 <> prevK andalso not (Array.sub (visited, n2)) then n2
                                  else ~1
                              in
                                if nextK <> ~1 then step (curK, nextK) else ()
                              end
                          in
                            step (~1, startK);
                            if closeLoop andalso DA.length pts >= 3 then
                              let
                                val firstC = DA.sub (pts, 0)
                                val lastC = DA.sub (pts, DA.length pts - 1)
                              in
                                if Real.abs (#x firstC - #x lastC) > 1.0e~12
                                   orelse Real.abs (#y firstC - #y lastC) > 1.0e~12
                                then DA.push (pts, firstC)
                                else ()
                              end
                            else ();
                            if DA.length pts >= 2 then
                              lines := DA.toVector pts :: !lines
                            else ()
                          end

                        (* Pass 1: trace all open boundary chains starting at degree-1 keys *)
                        val _ = DA.app (fn ek =>
                          if not (Array.sub (visited, ek)) andalso Array.sub (adj2, ek) = ~1 then
                            traceChain (ek, false)
                          else ()) usedEdgeKeys
                        (* Pass 2: trace all closed interior loops *)
                        val _ = DA.app (fn ek =>
                          if not (Array.sub (visited, ek)) then
                            traceChain (ek, true)
                          else ()) usedEdgeKeys

                        val lineList = List.rev (!lines)
                      in
                        case lineList of
                          [] => NONE
                        | [single] => SOME (level, G.make sridOpt G.XY (G.LineString single))
                        | many => SOME (level, G.make sridOpt G.XY (G.MultiLineString (Vector.fromList many)))
                      end
                  end
              in
                List.mapPartial extractLevel levels
              end
      end

  (* Clip a triangle of (x, y, z) vertices against half-space z >= low or z <= high *)
  fun clipTriangleHalfSpace (pts : (real * real * real) list, isMin : bool, thresh : real)
        : (real * real * real) list =
    let
      fun inside z = if isMin then z >= thresh else z <= thresh
      fun intersect (a as (ax, ay, az), b as (bx, by, bz)) =
        let
          val dz = bz - az
          val t = if Real.abs dz < 1.0e~18 then 0.5 else (thresh - az) / dz
        in
          (ax + t * (bx - ax), ay + t * (by - ay), thresh)
        end
      val vec = Vector.fromList pts
      val n = Vector.length vec
    in
      if n < 3 then []
      else
        let
          val out = ref []
          fun loop i =
            if i >= n then ()
            else
              let
                val cur = Vector.sub (vec, i)
                val prev = Vector.sub (vec, (i - 1 + n) mod n)
                val inCur = inside (#3 cur)
                val inPrev = inside (#3 prev)
              in
                if inCur then (
                  if not inPrev then out := intersect (prev, cur) :: !out else ();
                  out := cur :: !out
                ) else if inPrev then
                  out := intersect (prev, cur) :: !out
                else ();
                loop (i + 1)
              end
          val _ = loop 0
        in
          List.rev (!out)
        end
    end

  fun dedupRingPts (pts : (real * real) list) : (real * real) list =
    let
      fun distSq ((x1, y1), (x2, y2)) = (x1 - x2) * (x1 - x2) + (y1 - y2) * (y1 - y2)
      fun go [] acc = List.rev acc
        | go (p :: ps) [] = go ps [p]
        | go (p :: ps) (acc as (q :: _)) =
            if distSq (p, q) < 1.0e~20 then go ps acc else go ps (p :: acc)
      val cleaned = go pts []
    in
      case cleaned of
        [] => []
      | p0 :: rest =>
          let
            fun dropLast [] = []
              | dropLast [x] = if distSq (x, p0) < 1.0e~20 then [] else [x]
              | dropLast (x :: xs) = x :: dropLast xs
          in
            dropLast cleaned
          end
    end

  fun contourBands {dem, band, levels} : contour_band list =
    let
      val nLev = Vector.length levels
      val _ = if nLev < 2 then E.fail (E.InvalidGeometry, "contourBands: at least 2 levels required") else ()
      val _ =
        let
          fun checkMono i =
            if i + 1 >= nLev then ()
            else
              let
                val a = Vector.sub (levels, i)
                val b = Vector.sub (levels, i + 1)
              in
                if not (isFiniteReal a andalso isFiniteReal b) orelse a >= b then
                  E.fail (E.InvalidGeometry, "contourBands: levels must be finite and strictly increasing")
                else checkMono (i + 1)
              end
        in
          checkMono 0
        end
      val (w, h, vals, valid, _) = extractDem (dem, band)
      val gt = GR.geotransform dem
      val sridOpt = Option.mapPartial Crs.epsgCode (GR.crs dem)
    in
      if w < 2 orelse h < 2 then []
      else
        let
          fun buildBand (low : real, high : real, isLastBand : bool) : contour_band =
            let
              val polys = DA.new (64, G.empty G.XY (G.Polygon NONE))
              fun worldPt (fc, fr) =
                let val (wx, wy) = GR.pixelToWorld gt (fc + 0.5, fr + 0.5) in
                  G.xy (wx, wy)
                end
              fun ringTwiceArea (pts : (real * real) list) : real =
                let
                  val v = Vector.fromList pts
                  val n = Vector.length v
                  fun go (i, acc) =
                    if i >= n then acc
                    else
                      let
                        val (x0, y0) = Vector.sub (v, i)
                        val (x1, y1) = Vector.sub (v, (i + 1) mod n)
                      in
                        go (i + 1, acc + (x0 * y1 - x1 * y0))
                      end
                in
                  go (0, 0.0)
                end
              fun addWorldPoly (pts : (real * real) list) =
                let
                  val d = dedupRingPts pts
                in
                  if List.length d >= 3 andalso Real.abs (ringTwiceArea d) > 1.0e~18 then
                    let
                      val coords = List.map worldPt d
                      val closed = coords @ [hd coords]
                      val p = G.normalize (G.polygon {
                        exterior = Vector.fromList closed,
                        holes = Vector.fromList []
                      })
                    in
                      DA.push (polys, p)
                    end
                  else ()
                end
              fun clipTri (a, b, c) =
                let
                  val s1 = clipTriangleHalfSpace ([a, b, c], true, low)
                  val s2 = clipTriangleHalfSpace (s1, false, high)
                in
                  if List.length s2 >= 3 then
                    addWorldPoly (List.map (fn (x, y, _) => (x, y)) s2)
                  else ()
                end
              fun rLoop r =
                if r + 1 >= h then ()
                else
                  let
                    fun flushRun (runStartOpt, cEnd) =
                      case runStartOpt of
                        NONE => ()
                      | SOME cStart =>
                          let
                            val fc0 = Real.fromInt cStart
                            val fc1 = Real.fromInt cEnd
                            val fr0 = Real.fromInt r
                            val fr1 = Real.fromInt (r + 1)
                          in
                            addWorldPoly [(fc0, fr0), (fc1, fr0), (fc1, fr1), (fc0, fr1)]
                          end
                    fun cLoop (c, runStartOpt) =
                      if c + 1 >= w then flushRun (runStartOpt, c)
                      else
                        let
                          val i00 = r * w + c
                          val i10 = r * w + (c + 1)
                          val i11 = (r + 1) * w + (c + 1)
                          val i01 = (r + 1) * w + c
                        in
                          if Array.sub (valid, i00) andalso Array.sub (valid, i10)
                             andalso Array.sub (valid, i11) andalso Array.sub (valid, i01)
                          then
                            let
                              val z00 = Array.sub (vals, i00)
                              val z10 = Array.sub (vals, i10)
                              val z11 = Array.sub (vals, i11)
                              val z01 = Array.sub (vals, i01)
                              val minQ = Real.min (Real.min (z00, z10), Real.min (z11, z01))
                              val maxQ = Real.max (Real.max (z00, z10), Real.max (z11, z01))
                              val belowBand =
                                maxQ < low orelse (Real.== (maxQ, low) andalso minQ < low)
                              val aboveBand =
                                minQ > high orelse (Real.== (minQ, high) andalso (not isLastBand orelse maxQ > high))
                            in
                              if belowBand orelse aboveBand then (
                                flushRun (runStartOpt, c);
                                cLoop (c + 1, NONE)
                              ) else if minQ >= low andalso maxQ <= high then
                                case runStartOpt of
                                  NONE => cLoop (c + 1, SOME c)
                                | SOME _ => cLoop (c + 1, runStartOpt)
                              else (
                                flushRun (runStartOpt, c);
                                let
                                  val fc = Real.fromInt c
                                  val fr = Real.fromInt r
                                  val zc = 0.25 * (z00 + z10 + z11 + z01)
                                  val p00 = (fc, fr, z00)
                                  val p10 = (fc + 1.0, fr, z10)
                                  val p11 = (fc + 1.0, fr + 1.0, z11)
                                  val p01 = (fc, fr + 1.0, z01)
                                  val pc  = (fc + 0.5, fr + 0.5, zc)
                                in
                                  clipTri (p00, p10, pc);
                                  clipTri (p10, p11, pc);
                                  clipTri (p11, p01, pc);
                                  clipTri (p01, p00, pc)
                                end;
                                cLoop (c + 1, NONE)
                              )
                            end
                          else (
                            flushRun (runStartOpt, c);
                            cLoop (c + 1, NONE)
                          )
                        end
                  in
                    cLoop (0, NONE);
                    rLoop (r + 1)
                  end
              val _ = rLoop 0
              val merged =
                if DA.length polys = 0 then G.empty G.XY (G.MultiPolygon (Vector.fromList []))
                else GO.cascadedUnion (DA.toVector polys)
            in
              {low = low, high = high, geom = G.withSrid sridOpt merged}
            end
        in
          List.tabulate (nLev - 1, fn i =>
            buildBand (Vector.sub (levels, i), Vector.sub (levels, i + 1), i = nLev - 2))
        end
    end

  (* ---- Line-of-sight Viewshed ---- *)

  fun viewshed {dem, band, observerX, observerY, observerHeight, targetHeight,
                maxRadius, earthCurvature, refractionCoeff} : GR.t =
    if not (isFiniteReal observerX andalso isFiniteReal observerY
            andalso isFiniteReal observerHeight andalso isFiniteReal targetHeight
            andalso isFiniteReal refractionCoeff)
       orelse observerHeight < 0.0 orelse targetHeight < 0.0
    then E.fail (E.InvalidGeometry, "viewshed: invalid observer or target parameters")
    else
      let
        val gt = GR.geotransform dem
        val (w, h, vals, valid, _) = extractDem (dem, band)
        val (oxPix, oyPix) = GR.worldToPixel gt (observerX, observerY)
        val wR = Real.fromInt w
        val hR = Real.fromInt h
        val _ =
          if not (isFiniteReal oxPix andalso isFiniteReal oyPix)
             orelse oxPix < 0.0 orelse oxPix >= wR orelse oyPix < 0.0 orelse oyPix >= hR
          then E.fail (E.InvalidGeometry, "viewshed: observer lies outside DEM extent")
          else ()
        val oc = Real.floor oxPix
        val or = Real.floor oyPix
        val _ =
          if oc < 0 orelse oc >= w orelse or < 0 orelse or >= h then
            E.fail (E.InvalidGeometry, "viewshed: observer lies outside DEM extent")
          else if not (Array.sub (valid, or * w + oc)) then
            E.fail (E.InvalidGeometry, "viewshed: observer lies on NoData cell")
          else ()
        val maxR =
          case maxRadius of
            NONE => Real.posInf
          | SOME r =>
              if not (isFiniteReal r) orelse r <= 0.0 then
                E.fail (E.InvalidGeometry, "viewshed: maxRadius must be finite and positive")
              else r
        val (obsWx, obsWy) = GR.pixelCenterToWorld gt (oc, or)
        val (tcMin, tcMax, trMin, trMax) =
          case maxRadius of
            NONE => (0, w - 1, 0, h - 1)
          | SOME r =>
              let
                val (c0, r0) = GR.worldToPixel gt (obsWx - r, obsWy - r)
                val (c1, r1) = GR.worldToPixel gt (obsWx + r, obsWy - r)
                val (c2, r2) = GR.worldToPixel gt (obsWx - r, obsWy + r)
                val (c3, r3) = GR.worldToPixel gt (obsWx + r, obsWy + r)
                val lc = Real.min (Real.min (c0, c1), Real.min (c2, c3))
                val hc = Real.max (Real.max (c0, c1), Real.max (c2, c3))
                val lr = Real.min (Real.min (r0, r1), Real.min (r2, r3))
                val hr = Real.max (Real.max (r0, r1), Real.max (r2, r3))
                val x0 = if not (isFiniteReal lc) orelse lc <= 1.0 then 0 else Int.max (0, Real.floor (Real.min (wR, lc)) - 1)
                val x1 = if not (isFiniteReal hc) orelse hc >= wR - 1.0 then w - 1 else Int.min (w - 1, Real.ceil (Real.max (0.0, hc)) + 1)
                val y0 = if not (isFiniteReal lr) orelse lr <= 1.0 then 0 else Int.max (0, Real.floor (Real.min (hR, lr)) - 1)
                val y1 = if not (isFiniteReal hr) orelse hr >= hR - 1.0 then h - 1 else Int.min (h - 1, Real.ceil (Real.max (0.0, hr)) + 1)
              in
                (x0, x1, y0, y1)
              end
        val zObs = Array.sub (vals, or * w + oc) + observerHeight
        val earthDiam = 2.0 * 6371000.0
        val curvScale = if earthCurvature then (1.0 - refractionCoeff) / earthDiam else 0.0
        val out = Array.array (w * h, 255)

        fun sampleBilinear (sx : real, sy : real) : real option =
          if sx < 0.0 orelse sx >= Real.fromInt w orelse sy < 0.0 orelse sy >= Real.fromInt h then NONE
          else
            let
              val cx = sx - 0.5
              val cy = sy - 0.5
              val x0 = Real.floor cx
              val y0 = Real.floor cy
              val fx = cx - Real.fromInt x0
              val fy = cy - Real.fromInt y0
              fun at (c, r) =
                if c < 0 orelse c >= w orelse r < 0 orelse r >= h then NONE
                else
                  let val idx = r * w + c in
                    if Array.sub (valid, idx) then SOME (Array.sub (vals, idx)) else NONE
                  end
              fun acc (c, r, wt, (sv, sw)) =
                if wt <= 0.0 then (sv, sw)
                else case at (c, r) of
                  NONE => (sv, sw)
                | SOME v => (sv + v * wt, sw + wt)
              val a1 = acc (x0, y0, (1.0 - fx) * (1.0 - fy), (0.0, 0.0))
              val a2 = acc (x0 + 1, y0, fx * (1.0 - fy), a1)
              val a3 = acc (x0, y0 + 1, (1.0 - fx) * fy, a2)
              val (sv, sw) = acc (x0 + 1, y0 + 1, fx * fy, a3)
            in
              if sw > 1.0e~12 then SOME (sv / sw) else NONE
            end

        fun rLoop tr =
          if tr > trMax then ()
          else
            let
              fun cLoop tc =
                if tc > tcMax then ()
                else
                  let val idx = tr * w + tc in
                    if Array.sub (valid, idx) then
                      if tc = oc andalso tr = or then Array.update (out, idx, 1)
                      else
                        let
                          val (twx, twy) = GR.pixelCenterToWorld gt (tc, tr)
                          val dxW = twx - obsWx
                          val dyW = twy - obsWy
                          val dist = Math.sqrt (dxW * dxW + dyW * dyW)
                        in
                          if dist > maxR then ()
                          else
                            let
                              val zTgt = Array.sub (vals, idx) + targetHeight - curvScale * dist * dist
                              val tanTgt = (zTgt - zObs) / dist
                              val dc = Real.fromInt (tc - oc)
                              val dr = Real.fromInt (tr - or)
                              val pixDist = Math.sqrt (dc * dc + dr * dr)
                              val steps = Int.max (2, Real.ceil (2.0 * pixDist))
                              val obsCx = Real.fromInt oc + 0.5
                              val obsCy = Real.fromInt or + 0.5
                              fun rayLoop s =
                                if s >= steps then true
                                else
                                  let
                                    val t = Real.fromInt s / Real.fromInt steps
                                    val sx = obsCx + t * dc
                                    val sy = obsCy + t * dr
                                    val sd = t * dist
                                  in
                                    case sampleBilinear (sx, sy) of
                                      NONE => rayLoop (s + 1)
                                    | SOME zs =>
                                        let
                                          val zEff = zs - curvScale * sd * sd
                                          val tanS = (zEff - zObs) / sd
                                        in
                                          if tanS > tanTgt + 1.0e~12 then false
                                          else rayLoop (s + 1)
                                        end
                                  end
                            in
                              Array.update (out, idx, if rayLoop 1 then 1 else 0)
                            end
                        end
                    else ();
                    cLoop (tc + 1)
                  end
            in
              cLoop tcMin;
              rLoop (tr + 1)
            end
        val _ = rLoop trMin
        val meta : GR.band_meta = {
          name = SOME "visibility",
          noData = SOME 255.0,
          scale = 1.0,
          offset = 0.0,
          unit = NONE
        }
      in
        GR.make {
          width = w,
          height = h,
          geotransform = gt,
          crs = GR.crs dem,
          bands = Vector.fromList [packU8 out],
          meta = SOME (Vector.fromList [meta]),
          overviews = []
        }
      end

  (* ---- D8 Hydrology ---- *)

  (* D8 codes: 1=E, 2=SE, 4=S, 8=SW, 16=W, 32=NW, 64=N, 128=NE *)
  val d8Offsets = Vector.fromList [
    (1, 0, 1), (1, 1, 2), (0, 1, 4), (~1, 1, 8),
    (~1, 0, 16), (~1, ~1, 32), (0, ~1, 64), (1, ~1, 128)
  ]

  fun d8CodeToDelta (code : int) : (int * int) option =
    case code of
      1 => SOME (1, 0)
    | 2 => SOME (1, 1)
    | 4 => SOME (0, 1)
    | 8 => SOME (~1, 1)
    | 16 => SOME (~1, 0)
    | 32 => SOME (~1, ~1)
    | 64 => SOME (0, ~1)
    | 128 => SOME (1, ~1)
    | _ => NONE

  fun deltaToD8Code (dc : int, dr : int) : int =
    case (dc, dr) of
      (1, 0) => 1
    | (1, 1) => 2
    | (0, 1) => 4
    | (~1, 1) => 8
    | (~1, 0) => 16
    | (~1, ~1) => 32
    | (0, ~1) => 64
    | (1, ~1) => 128
    | _ => 0

  fun fillSinks {dem, band} : GR.t =
    let
      val (w, h, vals, valid, outNd) = extractDem (dem, band)
      val npix = w * h
      val out = Array.tabulate (npix, fn i =>
        if Array.sub (valid, i) then Array.sub (vals, i) else outNd)
      val closed = Array.array (npix, false)
      fun cmp (e1 : real, i1 : int) (e2 : real, i2 : int) =
        case Real.compare (e1, e2) of
          EQUAL => Int.compare (i1, i2)
        | ord => ord
      val pq = PQ.new (fn (a, b) => cmp a b)
      (* Barnes et al. (2014) Algorithm 2 FIFO pit queue avoids O(log N) heap ops on filled cells *)
      val pitElev = Array.array (npix, 0.0)
      val pitIdx = Array.array (npix, 0)
      val pitHead = ref 0
      val pitTail = ref 0

      fun isBoundaryOrNoDataAdj (c, r) =
        if c = 0 orelse c = w - 1 orelse r = 0 orelse r = h - 1 then true
        else
          let
            fun kLoop k =
              if k >= 8 then false
              else
                let
                  val nc = c + Vector.sub (nbrs8Dc, k)
                  val nr = r + Vector.sub (nbrs8Dr, k)
                in
                  if nc >= 0 andalso nc < w andalso nr >= 0 andalso nr < h
                     andalso not (Array.sub (valid, nr * w + nc))
                  then true
                  else kLoop (k + 1)
                end
          in
            kLoop 0
          end

      val _ =
        let
          fun rLoop r =
            if r >= h then ()
            else
              let
                val rowOff = r * w
                fun cLoop c =
                  if c >= w then ()
                  else
                    let val idx = rowOff + c in
                      if Array.sub (valid, idx) andalso isBoundaryOrNoDataAdj (c, r) then (
                        Array.update (closed, idx, true);
                        PQ.push (pq, (Array.sub (vals, idx), idx))
                      ) else ();
                      cLoop (c + 1)
                    end
              in
                cLoop 0;
                rLoop (r + 1)
              end
        in
          rLoop 0
        end

      fun processNeighbors (e : real, idx : int) : unit =
        let
          val c = idx mod w
          val r = idx div w
          fun kLoop k =
            if k >= 8 then ()
            else
              let
                val nc = c + Vector.sub (nbrs8Dc, k)
                val nr = r + Vector.sub (nbrs8Dr, k)
              in
                if nc >= 0 andalso nc < w andalso nr >= 0 andalso nr < h then
                  let val ni = nr * w + nc in
                    if Array.sub (valid, ni) andalso not (Array.sub (closed, ni)) then
                      let val zv = Array.sub (vals, ni) in
                        Array.update (closed, ni, true);
                        if zv <= e then (
                          Array.update (out, ni, e);
                          Array.update (pitElev, !pitTail, e);
                          Array.update (pitIdx, !pitTail, ni);
                          pitTail := !pitTail + 1
                        ) else (
                          Array.update (out, ni, zv);
                          PQ.push (pq, (zv, ni))
                        )
                      end
                    else ()
                  end
                else ();
                kLoop (k + 1)
              end
        in
          kLoop 0
        end

      fun flood () =
        if !pitHead < !pitTail then
          let
            val hIdx = !pitHead
            val e = Array.sub (pitElev, hIdx)
            val idx = Array.sub (pitIdx, hIdx)
          in
            pitHead := hIdx + 1;
            processNeighbors (e, idx);
            flood ()
          end
        else
          case PQ.pop pq of
            NONE => ()
          | SOME (e, idx) => (processNeighbors (e, idx); flood ())
      val _ = flood ()
    in
      makeFloatRaster (dem, outNd, out)
    end

  fun flowDirection {dem, band} : GR.t =
    let
      val gt = GR.geotransform dem
      val _ = checkSpacing gt
      val dx = Math.sqrt (#pixelWidth gt * #pixelWidth gt + #rotY gt * #rotY gt)
      val dy = Math.sqrt (#rotX gt * #rotX gt + #pixelHeight gt * #pixelHeight gt)
      val dDiag = Math.sqrt (dx * dx + dy * dy)
      val (w, h, vals, valid, _) = extractDem (dem, band)
      val npix = w * h
      (* ~1 = unresolved, 0 = outlet/pit, 1..128 = D8 direction, 255 = NoData *)
      val dirArr = Array.array (npix, 255)
      val qArr = Array.array (npix, 0)
      val qHead = ref 0
      val qTail = ref 0
      fun qPush x = (Array.update (qArr, !qTail, x); qTail := !qTail + 1)

      fun stepDist (dc, dr) =
        if dc <> 0 andalso dr <> 0 then dDiag
        else if dc <> 0 then dx
        else dy

      val _ =
        let
          fun rLoop r =
            if r >= h then ()
            else
              let
                fun cLoop c =
                  if c >= w then ()
                  else
                    let val idx = r * w + c in
                      if Array.sub (valid, idx) then
                        let
                          val zc = Array.sub (vals, idx)
                          val bestSlope = ref 0.0
                          val bestCode = ref ~1
                          val adjNoData = ref false
                          val _ = Vector.app (fn (dc, dr, code) =>
                            let
                              val nc = c + dc
                              val nr = r + dr
                            in
                              if nc >= 0 andalso nc < w andalso nr >= 0 andalso nr < h then
                                let val ni = nr * w + nc in
                                  if Array.sub (valid, ni) then
                                    let
                                      val s = (zc - Array.sub (vals, ni)) / stepDist (dc, dr)
                                    in
                                      if s > !bestSlope then (
                                        bestSlope := s;
                                        bestCode := code
                                      ) else ()
                                    end
                                  else adjNoData := true
                                end
                              else ()
                            end) d8Offsets
                        in
                          if !bestCode > 0 then (
                            Array.update (dirArr, idx, !bestCode);
                            qPush idx
                          ) else if c = 0 orelse c = w - 1 orelse r = 0 orelse r = h - 1 orelse !adjNoData then (
                            Array.update (dirArr, idx, 0);
                            qPush idx
                          ) else
                            Array.update (dirArr, idx, ~1)
                        end
                      else ();
                      cLoop (c + 1)
                    end
              in
                cLoop 0;
                rLoop (r + 1)
              end
        in
          rLoop 0
        end

      (* Multi-source BFS to route flat regions toward resolved flat outlets without cycles *)
      val _ =
        while !qHead < !qTail do
          let
            val v = Array.sub (qArr, !qHead)
            val _ = qHead := !qHead + 1
            val vc = v mod w
            val vr = v div w
            val zv = Array.sub (vals, v)
          in
            Vector.app (fn (dc, dr, _) =>
              let
                val uc = vc + dc
                val ur = vr + dr
              in
                if uc >= 0 andalso uc < w andalso ur >= 0 andalso ur < h then
                  let val u = ur * w + uc in
                    if Array.sub (valid, u)
                       andalso Array.sub (dirArr, u) = ~1
                       andalso Real.== (Array.sub (vals, u), zv)
                    then (
                      Array.update (dirArr, u, deltaToD8Code (~dc, ~dr));
                      qPush u
                    ) else ()
                  end
                else ()
              end) d8Offsets
          end

      (* Any remaining unresolved cell is a true enclosed pit -> 0 *)
      val _ =
        let
          fun loop i =
            if i >= npix then ()
            else
              (if Array.sub (dirArr, i) = ~1 then Array.update (dirArr, i, 0) else ();
               loop (i + 1))
        in
          loop 0
        end

      val meta : GR.band_meta = {
        name = SOME "flow_direction",
        noData = SOME 255.0,
        scale = 1.0,
        offset = 0.0,
        unit = NONE
      }
    in
      GR.make {
        width = w,
        height = h,
        geotransform = gt,
        crs = GR.crs dem,
        bands = Vector.fromList [packU8 dirArr],
        meta = SOME (Vector.fromList [meta]),
        overviews = []
      }
    end

  fun parseFlowDirGrid (flowDir : GR.t) : int * int * int array * int array =
    let
      val w = GR.width flowDir
      val h = GR.height flowDir
      val bd = GR.band (flowDir, 0)
      val ndOpt = GR.noData (flowDir, 0)
      val npix = w * h
      val codes = Array.array (npix, 255)
      val target = Array.array (npix, ~1)
      fun rLoop r =
        if r >= h then ()
        else
          let
            fun cLoop c =
              if c >= w then ()
              else
                let
                  val idx = r * w + c
                  val v = readBandVal (bd, idx)
                in
                  if not (isFiniteReal v) orelse GR.isNoDataValue (ndOpt, v) then ()
                  else if v < 0.0 orelse v > 255.0 orelse not (Real.== (v, Real.realRound v)) then
                    E.fail (E.InvalidGeometry, "invalid D8 flow direction code: " ^ Real.toString v)
                  else
                    let val code = Real.round v in
                      if code = 255 then ()
                      else if code = 0 then Array.update (codes, idx, 0)
                      else
                        case d8CodeToDelta code of
                          NONE => E.fail (E.InvalidGeometry, "invalid D8 flow direction code: " ^ Int.toString code)
                        | SOME (dc, dr) =>
                            let
                              val nc = c + dc
                              val nr = r + dr
                            in
                              Array.update (codes, idx, code);
                              if nc >= 0 andalso nc < w andalso nr >= 0 andalso nr < h then
                                let val ni = nr * w + nc in
                                  Array.update (target, idx, ni)
                                end
                              else ()
                            end
                    end;
                  cLoop (c + 1)
                end
          in
            cLoop 0;
            rLoop (r + 1)
          end
      val _ = rLoop 0
      (* Clear targets pointing to NoData cells *)
      val _ =
        let
          fun loop i =
            if i >= npix then ()
            else
              let val t = Array.sub (target, i) in
                if t >= 0 andalso Array.sub (codes, t) = 255 then
                  Array.update (target, i, ~1)
                else ();
                loop (i + 1)
              end
        in
          loop 0
        end
    in
      (w, h, codes, target)
    end

  fun flowAccumulation {flowDir} : GR.t =
    let
      val (w, h, codes, target) = parseFlowDirGrid flowDir
      val npix = w * h
      val inDeg = Array.array (npix, 0)
      val accum = Array.tabulate (npix, fn i =>
        if Array.sub (codes, i) = 255 then ~1.0 else 1.0)
      val validCount = ref 0
      val _ =
        let
          fun loop i =
            if i >= npix then ()
            else
              (if Array.sub (codes, i) <> 255 then (
                 validCount := !validCount + 1;
                 let val t = Array.sub (target, i) in
                   if t >= 0 then Array.update (inDeg, t, Array.sub (inDeg, t) + 1) else ()
                 end
               ) else ();
               loop (i + 1))
        in
          loop 0
        end
      val qArr = Array.array (npix, 0)
      val qHead = ref 0
      val qTail = ref 0
      fun qPush x = (Array.update (qArr, !qTail, x); qTail := !qTail + 1)
      val _ =
        let
          fun loop i =
            if i >= npix then ()
            else
              (if Array.sub (codes, i) <> 255 andalso Array.sub (inDeg, i) = 0 then
                 qPush i
               else ();
               loop (i + 1))
        in
          loop 0
        end
      val processed = ref 0
      val _ =
        while !qHead < !qTail do
          let
            val u = Array.sub (qArr, !qHead)
            val _ = qHead := !qHead + 1
          in
            processed := !processed + 1;
            let val v = Array.sub (target, u) in
              if v >= 0 then (
                Array.update (accum, v, Array.sub (accum, v) + Array.sub (accum, u));
                let val d = Array.sub (inDeg, v) - 1 in
                  Array.update (inDeg, v, d);
                  if d = 0 then qPush v else ()
                end
              ) else ()
            end
          end
      val _ =
        if !processed <> !validCount then
          E.fail (E.TopologyError, "flowAccumulation: cycle detected in flowDir graph")
        else ()
    in
      makeFloatRaster (flowDir, ~1.0, accum)
    end

  fun extractStreams {flowAccum, flowDir, threshold} : G.t =
    if not (isFiniteReal threshold) orelse threshold <= 0.0 then
      E.fail (E.InvalidGeometry, "extractStreams: threshold must be finite and positive")
    else
      let
        val (w, h, codes, target) = parseFlowDirGrid flowDir
        val _ =
          if GR.width flowAccum <> w orelse GR.height flowAccum <> h then
            E.fail (E.InvalidGeometry, "extractStreams: flowAccum and flowDir dimensions must match")
          else ()
        val gt = GR.geotransform flowDir
        val sridOpt = Option.mapPartial Crs.epsgCode (GR.crs flowDir)
        val accBand = GR.band (flowAccum, 0)
        val accNd = GR.noData (flowAccum, 0)
        val npix = w * h
        val isStream = Array.tabulate (npix, fn i =>
          if Array.sub (codes, i) = 255 then false
          else
            let val v = readBandVal (accBand, i) in
              isFiniteReal v andalso not (GR.isNoDataValue (accNd, v)) andalso v >= threshold
            end)
        val streamInDeg = Array.array (npix, 0)
        val _ =
          let
            fun loop i =
              if i >= npix then ()
              else
                (if Array.sub (isStream, i) then
                   let val t = Array.sub (target, i) in
                     if t >= 0 andalso Array.sub (isStream, t) then
                       Array.update (streamInDeg, t, Array.sub (streamInDeg, t) + 1)
                     else ()
                   end
                 else ();
                 loop (i + 1))
          in
            loop 0
          end
        fun pixCoord (idx : int) : G.coord =
          let
            val c = idx mod w
            val r = idx div w
            val (wx, wy) = GR.pixelCenterToWorld gt (c, r)
          in
            G.xy (wx, wy)
          end
        val reaches = ref []
        val _ =
          let
            fun loop i =
              if i >= npix then ()
              else
                (if Array.sub (isStream, i)
                    andalso (Array.sub (streamInDeg, i) = 0 orelse Array.sub (streamInDeg, i) >= 2)
                 then
                   let
                     val t0 = Array.sub (target, i)
                   in
                     if t0 >= 0 andalso Array.sub (isStream, t0) then
                       let
                         val pts = DA.new (16, G.xy (0.0, 0.0))
                         val _ = DA.push (pts, pixCoord i)
                         fun walk (u, steps) =
                           if steps > npix then
                             E.fail (E.TopologyError, "extractStreams: cycle detected in flowDir graph")
                           else
                             let val v = Array.sub (target, u) in
                               if v >= 0 andalso Array.sub (isStream, v) then (
                                 DA.push (pts, pixCoord v);
                                 if Array.sub (streamInDeg, v) >= 2 then () else walk (v, steps + 1)
                               ) else ()
                             end
                       in
                         walk (i, 0);
                         if DA.length pts >= 2 then
                           reaches := DA.toVector pts :: !reaches
                         else ()
                       end
                     else ()
                   end
                 else ();
                 loop (i + 1))
          in
            loop 0
          end
      in
        case List.rev (!reaches) of
          [] => G.make sridOpt G.XY (G.MultiLineString (Vector.fromList []))
        | [single] => G.make sridOpt G.XY (G.LineString single)
        | many => G.make sridOpt G.XY (G.MultiLineString (Vector.fromList many))
      end

  fun watersheds {flowDir, pourPoints} : GR.t =
    let
      val (w, h, codes, target) = parseFlowDirGrid flowDir
      val gt = GR.geotransform flowDir
      val npix = w * h
      val basin = Array.array (npix, ~1)
      val seeds = ref []
      val wR = Real.fromInt w
      val hR = Real.fromInt h
      val maxBidInf = IntInf.fromLarge (Int32.toLarge (valOf Int32.maxInt))
      val _ = List.app (fn (bid, pt : G.coord) =>
        if bid < 0 orelse IntInf.> (IntInf.fromInt bid, maxBidInf) then
          E.fail (E.InvalidGeometry, "watersheds: pour point basin ID must be non-negative 32-bit integer")
        else if isFiniteReal (#x pt) andalso isFiniteReal (#y pt) then
          let
            val (px, py) = GR.worldToPixel gt (#x pt, #y pt)
          in
            if isFiniteReal px andalso isFiniteReal py
               andalso px >= 0.0 andalso px < wR andalso py >= 0.0 andalso py < hR
            then
              let
                val c = Real.floor px
                val r = Real.floor py
                val idx = r * w + c
              in
                if Array.sub (codes, idx) <> 255 then (
                  Array.update (basin, idx, bid);
                  Array.update (target, idx, ~1);
                  seeds := (idx, bid) :: !seeds
                ) else ()
              end
            else ()
          end
        else ()) pourPoints

      (* Build CSR-like reverse adjacency (u -> v becomes head[v] -> next[u]) *)
      val revHead = Array.array (npix, ~1)
      val revNext = Array.array (npix, ~1)
      val _ =
        let
          fun loop i =
            if i >= npix then ()
            else
              let val t = Array.sub (target, i) in
                if t >= 0 andalso Array.sub (codes, i) <> 255 then (
                  Array.update (revNext, i, Array.sub (revHead, t));
                  Array.update (revHead, t, i)
                ) else ();
                loop (i + 1)
              end
        in
          loop 0
        end

      val qArr = Array.array (npix, 0)
      val qHead = ref 0
      val qTail = ref 0
      fun qPush x = (Array.update (qArr, !qTail, x); qTail := !qTail + 1)
      val _ = List.app (fn (idx, _) => qPush idx) (!seeds)
      val _ =
        while !qHead < !qTail do
          let
            val v = Array.sub (qArr, !qHead)
            val _ = qHead := !qHead + 1
            val bid = Array.sub (basin, v)
            fun walkUp u =
              if u = ~1 then ()
              else (
                if Array.sub (basin, u) = ~1 then (
                  Array.update (basin, u, bid);
                  qPush u
                ) else ();
                walkUp (Array.sub (revNext, u))
              )
          in
            walkUp (Array.sub (revHead, v))
          end

      val meta : GR.band_meta = {
        name = SOME "watershed",
        noData = SOME ~1.0,
        scale = 1.0,
        offset = 0.0,
        unit = NONE
      }
    in
      GR.make {
        width = w,
        height = h,
        geotransform = gt,
        crs = GR.crs flowDir,
        bands = Vector.fromList [packS32 basin],
        meta = SOME (Vector.fromList [meta]),
        overviews = []
      }
    end
end
