(* Blind geometric-asterism astronomical plate solving: Lang et al. (2010)
   4-star quad hash index builder & FITS-BINTABLE codec, Groth (1986) 3-star
   triangle similarity fallback, read-only upstream astrometry.net FITS index
   loader (`index-41xx`/`index-52xx`), Bayesian log-odds verification, and
   iterative `TAN` + `SIP` WCS fitting.

   Implements: ASTRO_SOLVE *)
structure AstroSolve :> ASTRO_SOLVE =
struct
  (* ---- Public Types ---- *)

  type catalog_star = {
    id : Int64.int,
    raDeg : real,
    decDeg : real,
    mag : real
  }

  type image_star = {
    x : real,
    y : real,
    flux : real
  }

  type index_info = {
    name : string,
    format : string,
    healpixNside : int,
    scaleLoArcmin : real,
    scaleHiArcmin : real,
    starCount : int,
    quadCount : int
  }

  type build_config = {
    name : string,
    healpixNside : int,
    scaleLoArcmin : real,
    scaleHiArcmin : real,
    maxStarsPerCell : int,
    maxQuadsPerCell : int,
    limits : AstroLimits.t
  }

  type solve_config = {
    imageWidth : int,
    imageHeight : int,
    scaleLoArcsecPix : real option,
    scaleHiArcsecPix : real option,
    centerHintOpt : {center : AstroFrame.sky_coord, radius : AstroConst.angle} option,
    sipOrder : int option,
    matchTolPix : real,
    logOddsThreshold : real,
    maxImageStars : int,
    enableTriangleFallback : bool,
    limits : AstroLimits.t
  }

  type star_match = {
    imageIdx : int,
    catalogStar : catalog_star,
    predictedX : real,
    predictedY : real,
    residPix : real
  }

  type solve_result = {
    wcs : Wcs.t,
    logOdds : real,
    pixelScaleArcsec : real,
    parityFlipped : bool,
    rmsArcsec : real,
    matchedStars : star_match vector
  }

  (* ---- Internal Types ---- *)

  type quad_rec = {
    iA : int,
    iB : int,
    iC : int,
    iD : int,
    c0 : real,
    c1 : real,
    c2 : real,
    c3 : real,
    scaleRad : real,
    mx : real,
    my : real,
    mz : real
  }

  type raw_quad = quad_rec

  type star_kdtree = Geom3dSpatial.kdtree

  type quad_kdtree = Geom3dSpatial.kdtree

  type quad_index = {
    info : index_info,
    stars : catalog_star vector,
    ux : real vector,
    uy : real vector,
    uz : real vector,
    starTree : star_kdtree option,
    quads : quad_rec vector,
    quadTree : quad_kdtree option
  }

  (* ---- Constants & Error Helpers ---- *)

  val pi = AstroConst.pi
  val halfPi = 0.5 * pi
  val twoPi = AstroConst.twoPi
  val degToRad = AstroConst.degToRad
  val radToDeg = AstroConst.radToDeg
  val radToArcsec = AstroConst.radToArcsec
  val arcsecToRad = AstroConst.arcsecToRad
  val arcminToRad = AstroConst.degToRad / 60.0
  val radToArcmin = 60.0 * AstroConst.radToDeg

  fun fail (code, ctx, msg) =
    raise AstroError.Error {
      code = code,
      context = ctx,
      message = msg
    }

  fun invalidArg (ctx, msg) = fail (AstroError.InvalidArgument, ctx, msg)
  fun limitErr (ctx, msg) = fail (AstroError.LimitExceeded, ctx, msg)

  fun ensureFinite (ctx, name, x) =
    if Real.isFinite x then x
    else invalidArg (ctx, name ^ " must be finite")

  fun clamp (lo : real, hi : real, x : real) : real =
    if x < lo then lo else if x > hi then hi else x

  fun hypot2 (a : real, b : real) : real =
    let
      val aa = Real.abs a
      val ab = Real.abs b
      val m = Real.max (aa, ab)
    in
      if Real.== (m, 0.0) then 0.0
      else
        let
          val ra = aa / m
          val rb = ab / m
        in
          m * Math.sqrt (ra * ra + rb * rb)
        end
    end

  fun radecToUnit (raDeg : real, decDeg : real) : real * real * real =
    let
      val ra = raDeg * degToRad
      val dec = decDeg * degToRad
      val cd = Math.cos dec
    in
      (cd * Math.cos ra, cd * Math.sin ra, Math.sin dec)
    end

  fun chord2ToAngleRad (d2 : real) : real =
    let
      val s = clamp (0.0, 1.0, 0.5 * Math.sqrt (Real.max (0.0, d2)))
    in
      2.0 * Math.asin s
    end

  fun unitSepRad (x1, y1, z1, x2, y2, z2) : real =
    let
      val dx = x1 - x2
      val dy = y1 - y2
      val dz = z1 - z2
    in
      chord2ToAngleRad (dx * dx + dy * dy + dz * dz)
    end

  (* ---- 3D Unit-Sphere KD-Tree via Geom3dSpatial ---- *)

  fun buildStarKdTree (ux : real vector, uy : real vector, uz : real vector) : star_kdtree option =
    let
      val n = Vector.length ux
    in
      if n = 0 then NONE
      else
        let
          val pts = Vector.tabulate (n, fn i =>
            (i, Geom3d.pt3 (Vector.sub (ux, i), Vector.sub (uy, i), Vector.sub (uz, i))))
        in
          SOME (Geom3dSpatial.buildKdTree pts)
        end
    end

  fun coneSearchStars (_ : real vector, _ : real vector, _ : real vector,
                       treeOpt : star_kdtree option,
                       qx : real, qy : real, qz : real, rad : real) : int list =
    case treeOpt of
      NONE => []
    | SOME tree =>
        let
          val maxChord =
            if rad >= pi then 2.0001
            else if rad <= 0.0 then 1.0e~12
            else 2.0 * Math.sin (0.5 * rad) * (1.0 + 1.0e~12) + 1.0e~12
        in
          List.map #1 (Geom3dSpatial.kdQueryRadius (tree, Geom3d.pt3 (qx, qy, qz), maxChord))
        end

  fun nearestKStars (_ : real vector, _ : real vector, _ : real vector,
                     treeOpt : star_kdtree option,
                     qx : real, qy : real, qz : real, kMax : int, maxRad : real) : int list =
    if kMax <= 0 then []
    else
      case treeOpt of
        NONE => []
      | SOME tree =>
          let
            val maxChord =
              if maxRad >= pi then 2.0001
              else 2.0 * Math.sin (0.5 * maxRad) * (1.0 + 1.0e~12) + 1.0e~12
            val hits = Geom3dSpatial.kdNearestK (tree, Geom3d.pt3 (qx, qy, qz), kMax)
            fun keep [] = []
              | keep ((idx, d) :: rest) =
                  if d <= maxChord then idx :: keep rest else keep rest
          in
            keep hits
          end

  (* ---- 3D Quad-Code KD-Tree via Geom3dSpatial (c0, c1, c2) + c3/scale/center filter ---- *)

  fun buildQuadKdTree (quads : quad_rec vector) : quad_kdtree option =
    let
      val n = Vector.length quads
    in
      if n = 0 then NONE
      else
        let
          val pts = Vector.tabulate (n, fn i =>
            let val q = Vector.sub (quads, i)
            in (i, Geom3d.pt3 (#c0 q, #c1 q, #c2 q)) end)
        in
          SOME (Geom3dSpatial.buildKdTree pts)
        end
    end

  fun queryQuadKdTree (idx : quad_index,
                       q0 : real, q1 : real, q2 : real, q3 : real,
                       tol : real,
                       scaleLoRad : real, scaleHiRad : real,
                       centerHint : (real * real * real * real) option,
                       maxHits : int) : int list =
    case #quadTree idx of
      NONE => []
    | SOME tree =>
        let
          val quads = #quads idx
          val box : Geom3d.box3 = {
            minX = q0 - tol, maxX = q0 + tol,
            minY = q1 - tol, maxY = q1 + tol,
            minZ = q2 - tol, maxZ = q2 + tol
          }
          val cand = Geom3dSpatial.kdQueryBox (tree, box)
          fun centerOk (q : quad_rec) : bool =
            case centerHint of
              NONE => true
            | SOME (hx, hy, hz, minDot) =>
                #mx q * hx + #my q * hy + #mz q * hz >= minDot
          fun filterHits ([], _, acc) = acc
            | filterHits (_, 0, acc) = acc
            | filterHits (qi :: rest, rem, acc) =
                let
                  val q = Vector.sub (quads, qi)
                in
                  if #scaleRad q >= scaleLoRad andalso #scaleRad q <= scaleHiRad
                     andalso Real.abs (#c3 q - q3) <= tol
                     andalso centerOk q
                  then
                    filterHits (rest, rem - 1, qi :: acc)
                  else
                    filterHits (rest, rem, acc)
                end
        in
          filterHits (cand, maxHits, [])
        end

  (* ---- Tangent Plane & Canonical Quad Geometry (Lang et al. 2010) ---- *)

  fun tangentBasis (nx : real, ny : real, nz : real) : (real * real * real) * (real * real * real) =
    let
      val h = hypot2 (nx, ny)
      val (ex, ey, ez) =
        if h > 1.0e~12 then (~ny / h, nx / h, 0.0)
        else (0.0, 1.0, 0.0)
      (* north = n0 x east *)
      val rx = ny * ez - nz * ey
      val ry = nz * ex - nx * ez
      val rz = nx * ey - ny * ex
      val rn = Math.sqrt (rx * rx + ry * ry + rz * rz)
      val (nx', ny', nz') =
        if rn > 1.0e~15 then (rx / rn, ry / rn, rz / rn) else (0.0, 0.0, 1.0)
    in
      ((ex, ey, ez), (nx', ny', nz'))
    end

  fun projectGnomonic (n0x : real, n0y : real, n0z : real,
                       ex : real, ey : real, ez : real,
                       nx : real, ny : real, nz : real,
                       ux : real, uy : real, uz : real) : (real * real) option =
    let
      val denom = ux * n0x + uy * n0y + uz * n0z
    in
      if denom <= 0.05 then NONE
      else
        SOME ((ux * ex + uy * ey + uz * ez) / denom,
              (ux * nx + uy * ny + uz * nz) / denom)
    end

  fun canonicalizeQuad2d (p0 : int * real * real,
                          p1 : int * real * real,
                          p2 : int * real * real,
                          p3 : int * real * real)
      : {tA : int, tB : int, tC : int, tD : int,
         c0 : real, c1 : real, c2 : real, c3 : real,
         diam : real} option =
    let
      val pts = Vector.fromList [p0, p1, p2, p3]
      fun d2 (i, j) =
        let
          val (_, xi, yi) = Vector.sub (pts, i)
          val (_, xj, yj) = Vector.sub (pts, j)
          val dx = xj - xi
          val dy = yj - yi
        in
          dx * dx + dy * dy
        end
      val pairs = [(0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3)]
      val (bestI, bestJ, d2Max) =
        List.foldl (fn ((i, j), (bi, bj, bd)) =>
          let val v = d2 (i, j)
          in if v > bd then (i, j, v) else (bi, bj, bd) end)
          (0, 1, ~1.0) pairs
    in
      if d2Max <= 1.0e~24 then NONE
      else
        let
          val (other1, other2) =
            let
              fun pick (k, acc) =
                if k >= 4 then acc
                else if k = bestI orelse k = bestJ then pick (k + 1, acc)
                else pick (k + 1, k :: acc)
            in
              case pick (0, []) of
                [k2, k1] => (k1, k2)
              | _ => (2, 3)
            end
          val (tA0, xA, yA) = Vector.sub (pts, bestI)
          val (tB0, xB, yB) = Vector.sub (pts, bestJ)
          val (tC0, xC0, yC0) = Vector.sub (pts, other1)
          val (tD0, xD0, yD0) = Vector.sub (pts, other2)
          val mx = 0.5 * (xA + xB)
          val my = 0.5 * (yA + yB)
          val r2Lim = 0.25 * d2Max * (1.0 + 1.0e~7)
          val d2C = (xC0 - mx) * (xC0 - mx) + (yC0 - my) * (yC0 - my)
          val d2D = (xD0 - mx) * (xD0 - mx) + (yD0 - my) * (yD0 - my)
        in
          if d2C > r2Lim orelse d2D > r2Lim then NONE
          else
            let
              val dx = xB - xA
              val dy = yB - yA
              fun toLocal (px, py) =
                let
                  val ux = px - xA
                  val uy = py - yA
                  val along = (ux * dx + uy * dy) / d2Max
                  val perp = (~ux * dy + uy * dx) / d2Max
                in
                  (along - perp, along + perp)
                end
              val (lcx0, lcy0) = toLocal (xC0, yC0)
              val (ldx0, ldy0) = toLocal (xD0, yD0)
              val (tA, tB, lcx1, lcy1, ldx1, ldy1) =
                if lcx0 + ldx0 > 1.0 then
                  (tB0, tA0, 1.0 - lcx0, 1.0 - lcy0, 1.0 - ldx0, 1.0 - ldy0)
                else
                  (tA0, tB0, lcx0, lcy0, ldx0, ldy0)
              val (tC, tD, c0, c1, c2, c3) =
                if lcx1 > ldx1 orelse (Real.== (lcx1, ldx1) andalso lcy1 > ldy1) then
                  (tD0, tC0, ldx1, ldy1, lcx1, lcy1)
                else
                  (tC0, tD0, lcx1, lcy1, ldx1, ldy1)
            in
              SOME {
                tA = tA, tB = tB, tC = tC, tD = tD,
                c0 = c0, c1 = c1, c2 = c2, c3 = c3,
                diam = Math.sqrt d2Max
              }
            end
        end
    end

  fun makeSkyQuad (ux : real vector, uy : real vector, uz : real vector,
                   s0 : int, s1 : int, s2 : int, s3 : int,
                   scaleLoRad : real, scaleHiRad : real) : quad_rec option =
    let
      val ids = Vector.fromList [s0, s1, s2, s3]
      fun chord2 (i, j) =
        let
          val a = Vector.sub (ids, i)
          val b = Vector.sub (ids, j)
          val dx = Vector.sub (ux, b) - Vector.sub (ux, a)
          val dy = Vector.sub (uy, b) - Vector.sub (uy, a)
          val dz = Vector.sub (uz, b) - Vector.sub (uz, a)
        in
          dx * dx + dy * dy + dz * dz
        end
      val pairs = [(0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3)]
      val (bi, bj, d2Max) =
        List.foldl (fn ((i, j), (ci, cj, cd)) =>
          let val v = chord2 (i, j)
          in if v > cd then (i, j, v) else (ci, cj, cd) end)
          (0, 1, ~1.0) pairs
      val angMax = chord2ToAngleRad d2Max
    in
      if angMax < scaleLoRad orelse angMax > scaleHiRad orelse angMax > halfPi then NONE
      else
        let
          val aIdx = Vector.sub (ids, bi)
          val bIdx = Vector.sub (ids, bj)
          val sx = Vector.sub (ux, aIdx) + Vector.sub (ux, bIdx)
          val sy = Vector.sub (uy, aIdx) + Vector.sub (uy, bIdx)
          val sz = Vector.sub (uz, aIdx) + Vector.sub (uz, bIdx)
          val sn = Math.sqrt (sx * sx + sy * sy + sz * sz)
        in
          if sn <= 1.0e~12 then NONE
          else
            let
              val mx = sx / sn and my = sy / sn and mz = sz / sn
              val ((ex, ey, ez), (nx, ny, nz)) = tangentBasis (mx, my, mz)
              fun proj k =
                let val si = Vector.sub (ids, k)
                in
                  case projectGnomonic (mx, my, mz, ex, ey, ez, nx, ny, nz,
                                        Vector.sub (ux, si), Vector.sub (uy, si), Vector.sub (uz, si)) of
                    SOME (px, py) => SOME (si, px, py)
                  | NONE => NONE
                end
            in
              case (proj 0, proj 1, proj 2, proj 3) of
                (SOME q0, SOME q1, SOME q2, SOME q3) =>
                  (case canonicalizeQuad2d (q0, q1, q2, q3) of
                     NONE => NONE
                   | SOME cq =>
                       let
                         val abSep = unitSepRad (
                           Vector.sub (ux, #tA cq), Vector.sub (uy, #tA cq), Vector.sub (uz, #tA cq),
                           Vector.sub (ux, #tB cq), Vector.sub (uy, #tB cq), Vector.sub (uz, #tB cq))
                         val msx = Vector.sub (ux, #tA cq) + Vector.sub (ux, #tB cq)
                         val msy = Vector.sub (uy, #tA cq) + Vector.sub (uy, #tB cq)
                         val msz = Vector.sub (uz, #tA cq) + Vector.sub (uz, #tB cq)
                         val msn = Math.sqrt (msx * msx + msy * msy + msz * msz)
                       in
                         if msn <= 1.0e~12 orelse abSep < scaleLoRad orelse abSep > scaleHiRad then NONE
                         else
                           SOME {
                             iA = #tA cq,
                             iB = #tB cq,
                             iC = #tC cq,
                             iD = #tD cq,
                             c0 = #c0 cq,
                             c1 = #c1 cq,
                             c2 = #c2 cq,
                             c3 = #c3 cq,
                             scaleRad = abSep,
                             mx = msx / msn,
                             my = msy / msn,
                             mz = msz / msn
                           }
                       end)
              | _ => NONE
            end
        end
    end

  fun makeSkyQuadCode {ux, uy, uz, s0, s1, s2, s3, scaleLoRad, scaleHiRad} : raw_quad option =
    let
      val ctx = "AstroSolve.makeSkyQuadCode"
      val n = Vector.length ux
      val () =
        if Vector.length uy <> n orelse Vector.length uz <> n then
          invalidArg (ctx, "ux, uy, uz vectors must have equal length")
        else ()
      val lo = ensureFinite (ctx, "scaleLoRad", scaleLoRad)
      val hi = ensureFinite (ctx, "scaleHiRad", scaleHiRad)
      val () =
        if lo < 0.0 orelse hi < lo then
          invalidArg (ctx, "scaleLoRad must be >= 0 and <= scaleHiRad")
        else ()
      fun chkIdx (name, idx) =
        if idx < 0 orelse idx >= n then
          invalidArg (ctx, name ^ " index out of bounds")
        else
          let
            val _ = ensureFinite (ctx, name ^ ".ux", Vector.sub (ux, idx))
            val _ = ensureFinite (ctx, name ^ ".uy", Vector.sub (uy, idx))
            val _ = ensureFinite (ctx, name ^ ".uz", Vector.sub (uz, idx))
          in () end
      val () = (chkIdx ("s0", s0); chkIdx ("s1", s1); chkIdx ("s2", s2); chkIdx ("s3", s3))
    in
      if s0 = s1 orelse s0 = s2 orelse s0 = s3 orelse s1 = s2 orelse s1 = s3 orelse s2 = s3 then
        NONE
      else
        makeSkyQuad (ux, uy, uz, s0, s1, s2, s3, lo, hi)
    end

  (* ---- buildIndex ---- *)

  fun sortAndDedupQuads (quadList : quad_rec list) : quad_rec vector =
    case quadList of
      [] => Vector.fromList []
    | _ =>
        let
          val arr = Array.fromList quadList
          fun quadKey (q : quad_rec) =
            let
              val a = Int.min (#iA q, #iB q)
              val b = Int.max (#iA q, #iB q)
              val c = Int.min (#iC q, #iD q)
              val d = Int.max (#iC q, #iD q)
              val s0 = Int.min (a, c)
              val s3 = Int.max (b, d)
              val m1 = Int.max (a, c)
              val m2 = Int.min (b, d)
            in
              (s0, Int.min (m1, m2), Int.max (m1, m2), s3)
            end
          fun cmpKey ((a0, a1, a2, a3), (b0, b1, b2, b3)) =
            case Int.compare (a0, b0) of
              EQUAL =>
                (case Int.compare (a1, b1) of
                   EQUAL =>
                     (case Int.compare (a2, b2) of
                        EQUAL => Int.compare (a3, b3)
                      | ord => ord)
                 | ord => ord)
            | ord => ord
          val () = ArraySort.sort (fn (qa, qb) => cmpKey (quadKey qa, quadKey qb)) arr
          val n = Array.length arr
          fun dedup (i, prevOpt, acc) =
            if i >= n then Vector.fromList (List.rev acc)
            else
              let
                val q = Array.sub (arr, i)
                val k = quadKey q
              in
                case prevOpt of
                  SOME pk =>
                    if cmpKey (k, pk) = EQUAL then dedup (i + 1, prevOpt, acc)
                    else dedup (i + 1, SOME k, q :: acc)
                | NONE => dedup (i + 1, SOME k, q :: acc)
              end
        in
          dedup (0, NONE, [])
        end

  fun buildIndex (cfg : build_config) (stars : catalog_star vector) : quad_index =
    let
      val ctx = "AstroSolve.buildIndex"
      val () = AstroLimits.validate (#limits cfg)
      val lim = #limits cfg
      val nside = #healpixNside cfg
      val nside64 = Int64.fromInt nside
      val _ =
        case AstroHealpixCore.nsideToOrder nside64 of
          NONE => invalidArg (ctx, "healpixNside must be a power of 2 in [1, 2^29]")
        | SOME _ => ()
      val scaleLo = ensureFinite (ctx, "scaleLoArcmin", #scaleLoArcmin cfg)
      val scaleHi = ensureFinite (ctx, "scaleHiArcmin", #scaleHiArcmin cfg)
      val () =
        if scaleLo <= 0.0 orelse scaleHi <= scaleLo then
          invalidArg (ctx, "scaleLoArcmin must be > 0 and < scaleHiArcmin")
        else ()
      val () =
        if #maxStarsPerCell cfg < 4 orelse #maxQuadsPerCell cfg < 1 then
          invalidArg (ctx, "maxStarsPerCell >= 4 and maxQuadsPerCell >= 1 required")
        else ()
      val nStars = Vector.length stars
      val () =
        if nStars > #maxSources lim then
          limitErr (ctx, "catalog star count exceeds limits.maxSources")
        else ()
      val () = Vector.app (fn (s : catalog_star) =>
        let
          val _ = ensureFinite (ctx, "raDeg", #raDeg s)
          val d = ensureFinite (ctx, "decDeg", #decDeg s)
          val _ = ensureFinite (ctx, "mag", #mag s)
        in
          if d < ~90.0 orelse d > 90.0 then
            invalidArg (ctx, "catalog star decDeg outside [-90, 90]")
          else ()
        end) stars

      val ux = Vector.tabulate (nStars, fn i => #1 (radecToUnit (#raDeg (Vector.sub (stars, i)), #decDeg (Vector.sub (stars, i)))))
      val uy = Vector.tabulate (nStars, fn i => #2 (radecToUnit (#raDeg (Vector.sub (stars, i)), #decDeg (Vector.sub (stars, i)))))
      val uz = Vector.tabulate (nStars, fn i => #3 (radecToUnit (#raDeg (Vector.sub (stars, i)), #decDeg (Vector.sub (stars, i)))))

      val starTree = buildStarKdTree (ux, uy, uz)
      val scaleLoRad = scaleLo * arcminToRad
      val scaleHiRad = scaleHi * arcminToRad
      val cellResRad = AstroHealpixCore.nsideToResolutionRad nside64

      (* Assign each star to its HEALPix NESTED pixel, sort by (pix, mag) *)
      val entries = Array.tabulate (nStars, fn i =>
        let
          val s = Vector.sub (stars, i)
          val pix = AstroHealpixCore.lonLat2pixNest nside64 {
            lon = AstroConst.deg (#raDeg s),
            lat = AstroConst.deg (#decDeg s)
          }
        in
          (pix, #mag s, i)
        end)
      val () = ArraySort.sort (fn ((p1, m1, i1), (p2, m2, i2)) =>
        case Word64.compare (p1, p2) of
          EQUAL =>
            (case Real.compare (m1, m2) of
               EQUAL => Int.compare (i1, i2)
             | ord => ord)
        | ord => ord) entries

      val maxStarsCell = #maxStarsPerCell cfg
      val maxQuadsCell = #maxQuadsPerCell cfg

      (* Group occupied cells *)
      fun collectCells (i, curPixOpt, curAcc, cellsAcc) =
        if i >= nStars then
          case curPixOpt of
            NONE => List.rev cellsAcc
          | SOME p => List.rev ((p, List.rev curAcc) :: cellsAcc)
        else
          let
            val (p, _, sIdx) = Array.sub (entries, i)
          in
            case curPixOpt of
              NONE => collectCells (i + 1, SOME p, [sIdx], cellsAcc)
            | SOME cp =>
                if p = cp then
                  collectCells (i + 1, SOME cp, sIdx :: curAcc, cellsAcc)
                else
                  collectCells (i + 1, SOME p, [sIdx], (cp, List.rev curAcc) :: cellsAcc)
          end
      val occupiedCells = collectCells (0, NONE, [], [])

      fun takeUpTo (xs, k) =
        if k <= 0 then []
        else case xs of [] => [] | y :: ys => y :: takeUpTo (ys, k - 1)

      val seenStarArr = Array.array (Int.max (1, nStars), ~1)
      val stampRef = ref 0
      val rawQuadCountRef = ref 0
      val maxRawQuads = IntInf.max (IntInf.fromInt 100000, IntInf.* (IntInf.fromInt 16, IntInf.fromInt (#maxTableRows lim)))

      fun quadsForCell ((cellPix, cellStars), accQuads) =
        let
          val stamp = !stampRef + 1
          val () = stampRef := stamp
          val ownTop = takeUpTo (cellStars, maxStarsCell)
          val () = List.app (fn si => Array.update (seenStarArr, si, stamp)) ownTop
          val ownCnt = List.length ownTop
          val pool =
            if ownCnt >= maxStarsCell andalso scaleHiRad <= 0.5 * cellResRad then
              ownTop
            else
              let
                val pv = AstroHealpixCore.pix2vecNest nside64 cellPix
                val searchRad = Real.min (pi, scaleHiRad + 0.85 * cellResRad)
                val nbrRaw = coneSearchStars (ux, uy, uz, starTree, #x pv, #y pv, #z pv, searchRad)
                val nbrUnseen = List.filter (fn si => Array.sub (seenStarArr, si) <> stamp) nbrRaw
                val nbrSorted = ListSort.sort (fn (a, b) =>
                  Real.compare (#mag (Vector.sub (stars, a)), #mag (Vector.sub (stars, b)))) nbrUnseen
                val need = Int.max (0, maxStarsCell - ownCnt)
                val extra =
                  if need > 0 then takeUpTo (nbrSorted, need)
                  else if scaleHiRad > 0.5 * cellResRad then
                    takeUpTo (nbrSorted, Int.max (4, maxStarsCell div 2))
                  else []
              in
                ListSort.sort (fn (a, b) =>
                  Real.compare (#mag (Vector.sub (stars, a)), #mag (Vector.sub (stars, b))))
                  (ownTop @ extra)
              end
          val poolVec = Vector.fromList (takeUpTo (pool, Int.max (maxStarsCell, 4)))
          val m = Vector.length poolVec
          fun enumQuads (i3, emitted, acc) =
            if i3 >= m orelse emitted >= maxQuadsCell then acc
            else
              let
                val s3 = Vector.sub (poolVec, i3)
                fun loop2 (i2, em2, acc2) =
                  if i2 >= i3 orelse em2 >= maxQuadsCell then (em2, acc2)
                  else
                    let
                      val s2 = Vector.sub (poolVec, i2)
                      fun loop1 (i1, em1, acc1) =
                        if i1 >= i2 orelse em1 >= maxQuadsCell then (em1, acc1)
                        else
                          let
                            val s1 = Vector.sub (poolVec, i1)
                            fun loop0 (i0, em0, acc0) =
                              if i0 >= i1 orelse em0 >= maxQuadsCell then (em0, acc0)
                              else
                                let
                                  val s0 = Vector.sub (poolVec, i0)
                                in
                                  case makeSkyQuad (ux, uy, uz, s0, s1, s2, s3, scaleLoRad, scaleHiRad) of
                                    NONE => loop0 (i0 + 1, em0, acc0)
                                  | SOME q =>
                                      let
                                        val rc = !rawQuadCountRef + 1
                                        val () = rawQuadCountRef := rc
                                        val () =
                                          if IntInf.fromInt rc > maxRawQuads then
                                            limitErr (ctx, "generated quad count exceeds limits.maxTableRows")
                                          else ()
                                      in
                                        loop0 (i0 + 1, em0 + 1, q :: acc0)
                                      end
                                end
                            val (em1', acc1') = loop0 (0, em1, acc1)
                          in
                            loop1 (i1 + 1, em1', acc1')
                          end
                      val (em2', acc2') = loop1 (0, em2, acc2)
                    in
                      loop2 (i2 + 1, em2', acc2')
                    end
                val (emitted', acc') = loop2 (0, emitted, acc)
              in
                enumQuads (i3 + 1, emitted', acc')
              end
        in
          if m < 4 then accQuads
          else enumQuads (3, 0, accQuads)
        end

      val rawQuads = List.foldl quadsForCell [] occupiedCells
      val quads = sortAndDedupQuads rawQuads
      val () =
        if Vector.length quads > #maxTableRows lim then
          limitErr (ctx, "generated quad count exceeds limits.maxTableRows")
        else ()
      val quadTree = buildQuadKdTree quads
      val info : index_info = {
        name = #name cfg,
        format = "rune-quad-v1",
        healpixNside = nside,
        scaleLoArcmin = scaleLo,
        scaleHiArcmin = scaleHi,
        starCount = nStars,
        quadCount = Vector.length quads
      }
    in
      {
        info = info,
        stars = stars,
        ux = ux,
        uy = uy,
        uz = uz,
        starTree = starTree,
        quads = quads,
        quadTree = quadTree
      }
    end

  fun indexInfo (idx : quad_index) : index_info = #info idx
  fun indexStars (idx : quad_index) : catalog_star vector = #stars idx
  fun indexQuads (idx : quad_index) : raw_quad vector = #quads idx

  fun fromRawIndex {info : index_info, stars : catalog_star vector, quads : raw_quad vector} : quad_index =
    let
      val ctx = "AstroSolve.fromRawIndex"
      val nStars = Vector.length stars
      val nQuads = Vector.length quads
      val scaleLo = ensureFinite (ctx, "info.scaleLoArcmin", #scaleLoArcmin info)
      val scaleHi = ensureFinite (ctx, "info.scaleHiArcmin", #scaleHiArcmin info)
      val () =
        if scaleLo < 0.0 orelse scaleHi < scaleLo then
          invalidArg (ctx, "invalid index_info scale bounds")
        else if #healpixNside info < 1 then
          invalidArg (ctx, "index_info.healpixNside must be >= 1")
        else if #starCount info <> nStars orelse #quadCount info <> nQuads then
          invalidArg (ctx, "index_info counts do not match stars/quads vector lengths")
        else ()
      val () = Vector.app (fn (s : catalog_star) =>
        let
          val _ = ensureFinite (ctx, "stars.raDeg", #raDeg s)
          val d = ensureFinite (ctx, "stars.decDeg", #decDeg s)
          val _ = ensureFinite (ctx, "stars.mag", #mag s)
        in
          if d < ~90.0 orelse d > 90.0 then
            invalidArg (ctx, "catalog star decDeg outside [-90, 90]")
          else ()
        end) stars
      val () = Vector.app (fn (q : raw_quad) =>
        let
          fun chkI idx =
            if idx < 0 orelse idx >= nStars then
              invalidArg (ctx, "quad star index out of bounds")
            else ()
          val () = (chkI (#iA q); chkI (#iB q); chkI (#iC q); chkI (#iD q))
          val _ = ensureFinite (ctx, "quad.c0", #c0 q)
          val _ = ensureFinite (ctx, "quad.c1", #c1 q)
          val _ = ensureFinite (ctx, "quad.c2", #c2 q)
          val _ = ensureFinite (ctx, "quad.c3", #c3 q)
          val sr = ensureFinite (ctx, "quad.scaleRad", #scaleRad q)
          val _ = ensureFinite (ctx, "quad.mx", #mx q)
          val _ = ensureFinite (ctx, "quad.my", #my q)
          val _ = ensureFinite (ctx, "quad.mz", #mz q)
        in
          if sr < 0.0 then invalidArg (ctx, "quad.scaleRad must be >= 0") else ()
        end) quads
      val ux = Vector.tabulate (nStars, fn i => #1 (radecToUnit (#raDeg (Vector.sub (stars, i)), #decDeg (Vector.sub (stars, i)))))
      val uy = Vector.tabulate (nStars, fn i => #2 (radecToUnit (#raDeg (Vector.sub (stars, i)), #decDeg (Vector.sub (stars, i)))))
      val uz = Vector.tabulate (nStars, fn i => #3 (radecToUnit (#raDeg (Vector.sub (stars, i)), #decDeg (Vector.sub (stars, i)))))
    in
      {
        info = info,
        stars = stars,
        ux = ux,
        uy = uy,
        uz = uz,
        starTree = buildStarKdTree (ux, uy, uz),
        quads = quads,
        quadTree = buildQuadKdTree quads
      }
    end

  (* ---- Default Solve Configuration & Validation ---- *)

  fun defaultSolveConfig {imageWidth : int, imageHeight : int} : solve_config =
    let
      val ctx = "AstroSolve.defaultSolveConfig"
      val () =
        if imageWidth <= 0 orelse imageHeight <= 0 then
          invalidArg (ctx, "imageWidth and imageHeight must be positive")
        else ()
    in
      {
        imageWidth = imageWidth,
        imageHeight = imageHeight,
        scaleLoArcsecPix = NONE,
        scaleHiArcsecPix = NONE,
        centerHintOpt = NONE,
        sipOrder = NONE,
        matchTolPix = 2.5,
        logOddsThreshold = 20.0,
        maxImageStars = 120,
        enableTriangleFallback = true,
        limits = AstroLimits.default
      }
    end

  fun validateSolveConfig (ctx : string, cfg : solve_config) =
    let
      val () = AstroLimits.validate (#limits cfg)
      val () =
        if #imageWidth cfg <= 0 orelse #imageHeight cfg <= 0 then
          invalidArg (ctx, "imageWidth and imageHeight must be positive")
        else ()
      val _ = ensureFinite (ctx, "matchTolPix", #matchTolPix cfg)
      val _ = ensureFinite (ctx, "logOddsThreshold", #logOddsThreshold cfg)
      val () =
        if #matchTolPix cfg <= 0.0 then
          invalidArg (ctx, "matchTolPix must be positive")
        else if #logOddsThreshold cfg <= 0.0 then
          invalidArg (ctx, "logOddsThreshold must be positive")
        else if #maxImageStars cfg < 3 then
          invalidArg (ctx, "maxImageStars must be >= 3")
        else ()
      val () =
        case (#scaleLoArcsecPix cfg, #scaleHiArcsecPix cfg) of
          (SOME lo, SOME hi) =>
            let
              val _ = ensureFinite (ctx, "scaleLoArcsecPix", lo)
              val _ = ensureFinite (ctx, "scaleHiArcsecPix", hi)
            in
              if lo <= 0.0 orelse hi < lo then
                invalidArg (ctx, "invalid scaleLoArcsecPix / scaleHiArcsecPix bounds")
              else ()
            end
        | (SOME lo, NONE) =>
            if not (Real.isFinite lo) orelse lo <= 0.0 then
              invalidArg (ctx, "scaleLoArcsecPix must be finite and positive")
            else ()
        | (NONE, SOME hi) =>
            if not (Real.isFinite hi) orelse hi <= 0.0 then
              invalidArg (ctx, "scaleHiArcsecPix must be finite and positive")
            else ()
        | (NONE, NONE) => ()
      val () =
        case #sipOrder cfg of
          NONE => ()
        | SOME k =>
            if k < 2 orelse k > 9 then
              invalidArg (ctx, "sipOrder must be in [2, 9]")
            else ()
      val () =
        case #centerHintOpt cfg of
          NONE => ()
        | SOME {center, radius} =>
            let
              val radR = AstroConst.toRad radius
              val latR = AstroConst.toRad (#lat center)
            in
              if radR < 0.0 then
                invalidArg (ctx, "centerHintOpt radius must be >= 0")
              else if latR < ~halfPi - 1.0e~12 orelse latR > halfPi + 1.0e~12 then
                invalidArg (ctx, "centerHintOpt center lat outside [-pi/2, pi/2]")
              else ()
            end
    in
      ()
    end

  (* ---- Zero-Allocation 3x3 Linear Solver (Gaussian Elimination with Partial Pivoting) ---- *)

  fun solve3x3 (a00, a01, a02, a10, a11, a12, a20, a21, a22, b0, b1, b2) : (real * real * real) option =
    let
      val r0Init = (a00, a01, a02, b0)
      val r1Init = (a10, a11, a12, b1)
      val r2Init = (a20, a21, a22, b2)
      val m0 = Real.abs a00
      val m1 = Real.abs a10
      val m2 = Real.abs a20
      val (r0, r1, r2) =
        if m1 >= m0 andalso m1 >= m2 then (r1Init, r0Init, r2Init)
        else if m2 >= m0 andalso m2 >= m1 then (r2Init, r1Init, r0Init)
        else (r0Init, r1Init, r2Init)
      val (p0, u01, u02, y0) = r0
    in
      if not (Real.isFinite p0) orelse Real.abs p0 <= 1.0e~30 then NONE
      else
        let
          val (r10, r11, r12, r13) = r1
          val (r20, r21, r22, r23) = r2
          val f1 = r10 / p0
          val e11 = r11 - f1 * u01
          val e12 = r12 - f1 * u02
          val e13 = r13 - f1 * y0
          val f2 = r20 / p0
          val e21 = r21 - f2 * u01
          val e22 = r22 - f2 * u02
          val e23 = r23 - f2 * y0
          val ((p1, u12, y1), (q1, q2, q3)) =
            if Real.abs e21 > Real.abs e11 then ((e21, e22, e23), (e11, e12, e13))
            else ((e11, e12, e13), (e21, e22, e23))
        in
          if not (Real.isFinite p1) orelse Real.abs p1 <= 1.0e~30 then NONE
          else
            let
              val f21 = q1 / p1
              val p2 = q2 - f21 * u12
              val y2 = q3 - f21 * y1
            in
              if not (Real.isFinite p2) orelse Real.abs p2 <= 1.0e~30 then NONE
              else
                let
                  val x2 = y2 / p2
                  val x1 = (y1 - u12 * x2) / p1
                  val x0 = (y0 - u01 * x1 - u02 * x2) / p0
                in
                  if Real.isFinite x0 andalso Real.isFinite x1 andalso Real.isFinite x2 then
                    SOME (x0, x1, x2)
                  else NONE
                end
            end
        end
    end

  type tan_frame = {
    n0x : real, n0y : real, n0z : real,
    ex : real, ey : real, ez : real,
    nx : real, ny : real, nz : real,
    crpixX0 : real, crpixY0 : real, (* 0-based *)
    cd11 : real, cd12 : real,
    cd21 : real, cd22 : real,
    inv11 : real, inv12 : real,
    inv21 : real, inv22 : real,
    scaleArcsec : real
  }

  fun fitFastTan (pairs : (real * real * real * real * real) list,
                  scaleLoOpt : real option, scaleHiOpt : real option,
                  imgW : int, imgH : int) : tan_frame option =
    let
      val n = List.length pairs
    in
      if n < 3 then NONE
      else
        let
          val (sx, sy, sz, cx0, cy0) =
            List.foldl (fn ((px, py, ux, uy, uz), (ax, ay, az, apx, apy)) =>
              (ax + ux, ay + uy, az + uz, apx + px, apy + py))
              (0.0, 0.0, 0.0, 0.0, 0.0) pairs
          val sn = Math.sqrt (sx * sx + sy * sy + sz * sz)
        in
          if sn <= 1.0e~12 then NONE
          else
            let
              val n0x = sx / sn and n0y = sy / sn and n0z = sz / sn
              val crpixX0 = cx0 / Real.fromInt n
              val crpixY0 = cy0 / Real.fromInt n
              val ((ex, ey, ez), (nx, ny, nz)) = tangentBasis (n0x, n0y, n0z)
              fun buildNormal (lst, s00, s01, s02, s11, s12, s22, rx0, rx1, rx2, ry0, ry1, ry2) =
                case lst of
                  [] => SOME (s00, s01, s02, s11, s12, s22, rx0, rx1, rx2, ry0, ry1, ry2)
                | (px, py, ux, uy, uz) :: rest =>
                    (case projectGnomonic (n0x, n0y, n0z, ex, ey, ez, nx, ny, nz, ux, uy, uz) of
                       NONE => NONE
                     | SOME (xiRad, etaRad) =>
                         let
                           val xiDeg = xiRad * radToDeg
                           val etaDeg = etaRad * radToDeg
                           val u = px - crpixX0
                           val v = py - crpixY0
                         in
                           buildNormal (rest,
                             s00 + 1.0, s01 + u, s02 + v,
                             s11 + u * u, s12 + u * v, s22 + v * v,
                             rx0 + xiDeg, rx1 + u * xiDeg, rx2 + v * xiDeg,
                             ry0 + etaDeg, ry1 + u * etaDeg, ry2 + v * etaDeg)
                         end)
            in
              case buildNormal (pairs, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0) of
                NONE => NONE
              | SOME (s00, s01, s02, s11, s12, s22, rx0, rx1, rx2, ry0, ry1, ry2) =>
                  (case (solve3x3 (s00, s01, s02, s01, s11, s12, s02, s12, s22, rx0, rx1, rx2),
                         solve3x3 (s00, s01, s02, s01, s11, s12, s02, s12, s22, ry0, ry1, ry2)) of
                     (SOME (offX, cd11, cd12), SOME (offY, cd21, cd22)) =>
                       let
                         val det = cd11 * cd22 - cd12 * cd21
                         val sxArcsec = hypot2 (cd11, cd21) * 3600.0
                         val syArcsec = hypot2 (cd12, cd22) * 3600.0
                         val avgScale = 0.5 * (sxArcsec + syArcsec)
                         val aspectOk =
                           sxArcsec > 1.0e~6 andalso syArcsec > 1.0e~6
                           andalso Real.max (sxArcsec, syArcsec) <= 1.6 * Real.min (sxArcsec, syArcsec)
                         val scaleLoOk =
                           case scaleLoOpt of SOME lo => avgScale >= 0.88 * lo | NONE => true
                         val scaleHiOk =
                           case scaleHiOpt of SOME hi => avgScale <= 1.12 * hi | NONE => true
                       in
                         if not (Real.isFinite det) orelse Real.abs det <= 1.0e~24
                            orelse not aspectOk orelse not scaleLoOk orelse not scaleHiOk
                         then NONE
                         else
                           let
                             (* Shift tangent center to image center (0.5*W, 0.5*H) *)
                             val midX0 = 0.5 * Real.fromInt imgW
                             val midY0 = 0.5 * Real.fromInt imgH
                             val du = midX0 - crpixX0
                             val dv = midY0 - crpixY0
                             val xiC = (offX + cd11 * du + cd12 * dv) * degToRad
                             val etaC = (offY + cd21 * du + cd22 * dv) * degToRad
                             val cx = n0x + xiC * ex + etaC * nx
                             val cy = n0y + xiC * ey + etaC * ny
                             val cz = n0z + xiC * ez + etaC * nz
                             val cn = Math.sqrt (cx * cx + cy * cy + cz * cz)
                             val (c0x, c0y, c0z) =
                               if cn > 1.0e~12 then (cx / cn, cy / cn, cz / cn) else (n0x, n0y, n0z)
                             val ((cex, cey, cez), (cnx, cny, cnz)) = tangentBasis (c0x, c0y, c0z)
                             (* Re-fit linear tangent-plane model in the new (c0, ce, cn) basis so
                                polar fields (where tangentBasis rotates strongly between n0 and c0)
                                and wide off-center quads remain accurate. *)
                             fun buildCenterRhs (lst, cx0, cx1, cx2, cy0, cy1, cy2) =
                               case lst of
                                 [] => SOME (cx0, cx1, cx2, cy0, cy1, cy2)
                               | (px, py, ux, uy, uz) :: rest =>
                                   (case projectGnomonic (c0x, c0y, c0z, cex, cey, cez, cnx, cny, cnz, ux, uy, uz) of
                                      NONE => NONE
                                    | SOME (xiR, etaR) =>
                                        let
                                          val xiD = xiR * radToDeg
                                          val etaD = etaR * radToDeg
                                          val u = px - crpixX0
                                          val v = py - crpixY0
                                        in
                                          buildCenterRhs (rest,
                                            cx0 + xiD, cx1 + u * xiD, cx2 + v * xiD,
                                            cy0 + etaD, cy1 + u * etaD, cy2 + v * etaD)
                                        end)
                           in
                             case buildCenterRhs (pairs, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0) of
                               NONE => NONE
                             | SOME (cx0, cx1, cx2, cy0, cy1, cy2) =>
                                 (case (solve3x3 (s00, s01, s02, s01, s11, s12, s02, s12, s22, cx0, cx1, cx2),
                                        solve3x3 (s00, s01, s02, s01, s11, s12, s02, s12, s22, cy0, cy1, cy2)) of
                                    (SOME (cOffX, cCd11, cCd12), SOME (cOffY, cCd21, cCd22)) =>
                                      let
                                        val cDet = cCd11 * cCd22 - cCd12 * cCd21
                                        val csx = hypot2 (cCd11, cCd21) * 3600.0
                                        val csy = hypot2 (cCd12, cCd22) * 3600.0
                                        val cAvgScale = 0.5 * (csx + csy)
                                        val cAspectOk =
                                          csx > 1.0e~6 andalso csy > 1.0e~6
                                          andalso Real.max (csx, csy) <= 1.6 * Real.min (csx, csy)
                                      in
                                        if not (Real.isFinite cDet) orelse Real.abs cDet <= 1.0e~24
                                           orelse not cAspectOk then NONE
                                        else
                                          let
                                            val inv11 = cCd22 / cDet
                                            val inv12 = ~cCd12 / cDet
                                            val inv21 = ~cCd21 / cDet
                                            val inv22 = cCd11 / cDet
                                            val xiMid = cOffX + cCd11 * du + cCd12 * dv
                                            val etaMid = cOffY + cCd21 * du + cCd22 * dv
                                            val crX0 = midX0 - (inv11 * xiMid + inv12 * etaMid)
                                            val crY0 = midY0 - (inv21 * xiMid + inv22 * etaMid)
                                            val anchorOk =
                                              List.all (fn (px, py, ux, uy, uz) =>
                                                case projectGnomonic (c0x, c0y, c0z, cex, cey, cez, cnx, cny, cnz, ux, uy, uz) of
                                                  NONE => false
                                                | SOME (xiR, etaR) =>
                                                    let
                                                      val xiD = xiR * radToDeg
                                                      val etaD = etaR * radToDeg
                                                      val predX = crX0 + inv11 * xiD + inv12 * etaD
                                                      val predY = crY0 + inv21 * xiD + inv22 * etaD
                                                      val err = hypot2 (predX - px, predY - py)
                                                    in
                                                      err <= 45.0
                                                    end) pairs
                                          in
                                            if not anchorOk then NONE
                                            else
                                              SOME {
                                                n0x = c0x, n0y = c0y, n0z = c0z,
                                                ex = cex, ey = cey, ez = cez,
                                                nx = cnx, ny = cny, nz = cnz,
                                                crpixX0 = crX0, crpixY0 = crY0,
                                                cd11 = cCd11, cd12 = cCd12,
                                                cd21 = cCd21, cd22 = cCd22,
                                                inv11 = inv11, inv12 = inv12,
                                                inv21 = inv21, inv22 = inv22,
                                                scaleArcsec = cAvgScale
                                              }
                                          end
                                      end
                                  | _ => NONE)
                           end
                       end
                   | _ => NONE)
            end
        end
    end

  (* ---- Bayesian Log-Odds Verification & Iterative WCS Refinement ---- *)

  fun bayesianLogOdds (imgW : int, imgH : int, nCatField : int, matchTolPix : real,
                       matchedResids : real vector, isMatched : bool vector,
                       dofPenalty : real) : real =
    let
      val nImg = Vector.length isMatched
      val areaImg = Real.fromInt imgW * Real.fromInt imgH
      val kCat = Real.fromInt (Int.max (1, nCatField))
      val sigma = Real.max (0.35, 0.5 * matchTolPix)
      val twoPiSig2 = twoPi * sigma * sigma
      val invTwoSig2 = 0.5 / (sigma * sigma)
      val pBg = 0.5
      val fgScale = (1.0 - pBg) * (areaImg / (kCat * twoPiSig2))
      val logBg = Math.ln pBg

      (* Lang et al. (2010): evaluate cumulative log-odds prefix over brightest-first
         image stars and take maximum over prefix m so faint uncataloged stars
         do not penalize a valid lock. *)
      fun loop (i, curSum, maxSum) =
        if i >= nImg then maxSum
        else
          let
            val delta =
              if Vector.sub (isMatched, i) then
                let
                  val r = Vector.sub (matchedResids, i)
                  val bf = pBg + fgScale * Math.exp (~r * r * invTwoSig2)
                in
                  Math.ln bf
                end
              else
                logBg
            val s' = curSum + delta
          in
            loop (i + 1, s', Real.max (maxSum, s'))
          end
      val peak = loop (0, ~dofPenalty, ~dofPenalty)
    in
      peak
    end

  fun greedyMatchFast (tf : tan_frame,
                       sortedImg : (int * image_star) vector,
                       ux : real vector, uy : real vector, uz : real vector,
                       catCand : int list,
                       imgW : int, imgH : int, tolPix : real)
      : (int * int * real) list * int =
    let
      val margin = tolPix + 2.0
      val fw = Real.fromInt imgW
      val fh = Real.fromInt imgH
      fun projectCat ([], acc, fieldCnt) = (acc, fieldCnt)
        | projectCat (ci :: rest, acc, fieldCnt) =
            case projectGnomonic (#n0x tf, #n0y tf, #n0z tf,
                                  #ex tf, #ey tf, #ez tf,
                                  #nx tf, #ny tf, #nz tf,
                                  Vector.sub (ux, ci), Vector.sub (uy, ci), Vector.sub (uz, ci)) of
              NONE => projectCat (rest, acc, fieldCnt)
            | SOME (xiR, etaR) =>
                let
                  val xiD = xiR * radToDeg
                  val etaD = etaR * radToDeg
                  val px = #crpixX0 tf + #inv11 tf * xiD + #inv12 tf * etaD
                  val py = #crpixY0 tf + #inv21 tf * xiD + #inv22 tf * etaD
                in
                  if px >= ~margin andalso px <= fw + margin
                     andalso py >= ~margin andalso py <= fh + margin then
                    projectCat (rest, (ci, px, py) :: acc, fieldCnt + 1)
                  else
                    projectCat (rest, acc, fieldCnt)
                end
      val (projList, nField) = projectCat (catCand, [], 0)
      val projArr = Array.fromList projList
      val () = ArraySort.sort (fn ((_, x1, _), (_, x2, _)) => Real.compare (x1, x2)) projArr
      val projVec = Array.vector projArr
      val np = Vector.length projVec
      val usedCat = Array.array (Int.max (1, np), false)
      val tol2 = tolPix * tolPix
      val tolX = tolPix + 1.0e~6
      val nImg = Vector.length sortedImg
      fun lowerBoundX (targetX : real) : int =
        let
          fun bs (lo, hi) =
            if lo >= hi then lo
            else
              let val mid = lo + (hi - lo) div 2 in
                if #2 (Vector.sub (projVec, mid)) < targetX then bs (mid + 1, hi)
                else bs (lo, mid)
              end
        in
          bs (0, np)
        end
      fun matchImg (i, acc) =
        if i >= nImg then List.rev acc
        else
          let
            val (_, st) = Vector.sub (sortedImg, i)
            val ix = #x st and iy = #y st
            val xHi = ix + tolX
            val j0 = lowerBoundX (ix - tolX)
            fun findBest (j, bestJ, bestD2) =
              if j >= np then (bestJ, bestD2)
              else
                let val (_, cx, cy) = Vector.sub (projVec, j) in
                  if cx > xHi then (bestJ, bestD2)
                  else if Array.sub (usedCat, j) then findBest (j + 1, bestJ, bestD2)
                  else
                    let
                      val dx = cx - ix
                      val dy = cy - iy
                      val d2 = dx * dx + dy * dy
                    in
                      if d2 < bestD2 then findBest (j + 1, j, d2)
                      else findBest (j + 1, bestJ, bestD2)
                    end
                end
            val (bj, bd2) = findBest (j0, ~1, tol2 + 1.0e~12)
          in
            if bj >= 0 then (
              Array.update (usedCat, bj, true);
              matchImg (i + 1, (i, #1 (Vector.sub (projVec, bj)), Math.sqrt bd2) :: acc)
            ) else
              matchImg (i + 1, acc)
          end
    in
      (matchImg (0, []), nField)
    end

  fun greedyMatchWcs (obsCtx : AstroFrame.obs_context,
                      wcs : Wcs.t,
                      sortedImg : (int * image_star) vector,
                      stars : catalog_star vector,
                      catCand : int list,
                      imgW : int, imgH : int, tolPix : real)
      : (int * int * real * real * real) list * int =
    let
      val margin = tolPix + 2.0
      val fw = Real.fromInt imgW
      val fh = Real.fromInt imgH
      fun projectCat ([], acc, fieldCnt) = (acc, fieldCnt)
        | projectCat (ci :: rest, acc, fieldCnt) =
            let
              val cs = Vector.sub (stars, ci)
              val sky = AstroFrame.icrsDeg (#raDeg cs, #decDeg cs)
              val projOpt = SOME (Wcs.skyToPix Wcs.ZeroBased obsCtx wcs sky)
                            handle AstroError.Error _ => NONE
            in
              case projOpt of
                NONE => projectCat (rest, acc, fieldCnt)
              | SOME (px, py) =>
                  if Real.isFinite px andalso Real.isFinite py
                     andalso px >= ~margin andalso px <= fw + margin
                     andalso py >= ~margin andalso py <= fh + margin then
                    projectCat (rest, (ci, px, py) :: acc, fieldCnt + 1)
                  else
                    projectCat (rest, acc, fieldCnt)
            end
      val (projList, nField) = projectCat (catCand, [], 0)
      val projArr = Array.fromList projList
      val () = ArraySort.sort (fn ((_, x1, _), (_, x2, _)) => Real.compare (x1, x2)) projArr
      val projVec = Array.vector projArr
      val np = Vector.length projVec
      val usedCat = Array.array (Int.max (1, np), false)
      val tol2 = tolPix * tolPix
      val tolX = tolPix + 1.0e~6
      val nImg = Vector.length sortedImg
      fun lowerBoundX (targetX : real) : int =
        let
          fun bs (lo, hi) =
            if lo >= hi then lo
            else
              let val mid = lo + (hi - lo) div 2 in
                if #2 (Vector.sub (projVec, mid)) < targetX then bs (mid + 1, hi)
                else bs (lo, mid)
              end
        in
          bs (0, np)
        end
      fun matchImg (i, acc) =
        if i >= nImg then List.rev acc
        else
          let
            val (_, st) = Vector.sub (sortedImg, i)
            val ix = #x st and iy = #y st
            val xHi = ix + tolX
            val j0 = lowerBoundX (ix - tolX)
            fun findBest (j, bestJ, bestD2) =
              if j >= np then (bestJ, bestD2)
              else
                let val (_, cx, cy) = Vector.sub (projVec, j) in
                  if cx > xHi then (bestJ, bestD2)
                  else if Array.sub (usedCat, j) then findBest (j + 1, bestJ, bestD2)
                  else
                    let
                      val dx = cx - ix
                      val dy = cy - iy
                      val d2 = dx * dx + dy * dy
                    in
                      if d2 < bestD2 then findBest (j + 1, j, d2)
                      else findBest (j + 1, bestJ, bestD2)
                    end
                end
            val (bj, bd2) = findBest (j0, ~1, tol2 + 1.0e~12)
          in
            if bj >= 0 then
              let val (ci, px, py) = Vector.sub (projVec, bj)
              in
                Array.update (usedCat, bj, true);
                matchImg (i + 1, (i, ci, px, py, Math.sqrt bd2) :: acc)
              end
            else
              matchImg (i + 1, acc)
          end
    in
      (matchImg (0, []), nField)
    end

  fun verifyAndRefine (cfg : solve_config,
                       obsCtx : AstroFrame.obs_context,
                       sortedImg : (int * image_star) vector,
                       stars : catalog_star vector,
                       ux : real vector, uy : real vector, uz : real vector,
                       starTree : star_kdtree option,
                       tf : tan_frame,
                       minMatch : int) : solve_result option =
    let
      val imgW = #imageWidth cfg
      val imgH = #imageHeight cfg
      val diagPix = hypot2 (Real.fromInt imgW, Real.fromInt imgH)
      val fieldRad = Real.min (halfPi, 0.58 * diagPix * (#scaleArcsec tf) * arcsecToRad)
      val catCand = coneSearchStars (ux, uy, uz, starTree, #n0x tf, #n0y tf, #n0z tf, fieldRad)
      val nImg = Vector.length sortedImg
      val matchTol = #matchTolPix cfg
      val initTol =
        case #sipOrder cfg of
          NONE => Real.max (matchTol * 1.6, 4.0)
        | SOME _ => Real.max (matchTol * 3.0, Real.min (30.0, 0.015 * diagPix))
      val (initMatches, _) = greedyMatchFast (tf, sortedImg, ux, uy, uz, catCand, imgW, imgH, initTol)
    in
      if List.length initMatches < minMatch then NONE
      else
        let
          val crpix1 = (0.5 * Real.fromInt imgW) + 0.5
          val crpix2 = (0.5 * Real.fromInt imgH) + 0.5
          fun fitPairs (matches : (int * int * real) list, sipOrd : int option) : Wcs.t option =
            let
              val pairs = Vector.fromList (List.map (fn (si, ci, _) =>
                let
                  val (_, st) = Vector.sub (sortedImg, si)
                  val cs = Vector.sub (stars, ci)
                in
                  ((#x st + 1.0, #y st + 1.0), AstroFrame.icrsDeg (#raDeg cs, #decDeg cs))
                end) matches)
            in
              SOME (#wcs (Wcs.fitTanSip {
                frame = AstroFrame.ICRS,
                pairs = pairs,
                sipOrder = sipOrd,
                crpixOpt = SOME (crpix1, crpix2)
              }))
              handle AstroError.Error _ => NONE
            end
          fun fitPairsFull (matches : (int * int * real * real * real) list, sipOrd : int option) : Wcs.t option =
            fitPairs (List.map (fn (si, ci, _, _, d) => (si, ci, d)) matches, sipOrd)

          (* Step 1: initial TAN fit *)
          val wcs0Opt = fitPairs (initMatches, NONE)
        in
          case wcs0Opt of
            NONE => NONE
          | SOME wcs0 =>
              let
                (* Step 2: optional progressive SIP fitting *)
                val wcsFinal =
                  case #sipOrder cfg of
                    NONE =>
                      let
                        val (m1, _) = greedyMatchWcs (obsCtx, wcs0, sortedImg, stars, catCand, imgW, imgH, matchTol)
                      in
                        if List.length m1 >= 3 then getOpt (fitPairsFull (m1, NONE), wcs0)
                        else wcs0
                      end
                  | SOME targetOrd =>
                      let
                        val tolStage1 = Real.max (matchTol * 2.5, 12.0)
                        val (mStage1, _) = greedyMatchWcs (obsCtx, wcs0, sortedImg, stars, catCand, imgW, imgH, tolStage1)
                        val n1 = List.length mStage1
                        fun maxAllowedOrder cnt =
                          if cnt >= 25 andalso targetOrd >= 4 then SOME 4
                          else if cnt >= 14 andalso targetOrd >= 3 then SOME 3
                          else if cnt >= 9 andalso targetOrd >= 2 then SOME 2
                          else NONE
                        val wcs1 =
                          case maxAllowedOrder n1 of
                            SOME o1 => getOpt (fitPairsFull (mStage1, SOME (Int.min (2, o1))), wcs0)
                          | NONE => wcs0
                        val tolStage2 = Real.max (matchTol * 1.5, 4.0)
                        val (mStage2, _) = greedyMatchWcs (obsCtx, wcs1, sortedImg, stars, catCand, imgW, imgH, tolStage2)
                        val n2 = List.length mStage2
                        val reqCoeffs = ((targetOrd + 1) * (targetOrd + 2)) div 2
                        val ord2 =
                          if n2 >= reqCoeffs + 3 then SOME targetOrd
                          else maxAllowedOrder n2
                        val wcs2 =
                          case ord2 of
                            SOME k => getOpt (fitPairsFull (mStage2, SOME k), wcs1)
                          | NONE =>
                              if n2 >= 3 then getOpt (fitPairsFull (mStage2, NONE), wcs1)
                              else wcs1
                        val (mStage3, _) = greedyMatchWcs (obsCtx, wcs2, sortedImg, stars, catCand, imgW, imgH, matchTol)
                        val n3 = List.length mStage3
                        val ord3 =
                          if n3 >= reqCoeffs + 3 then SOME targetOrd
                          else maxAllowedOrder n3
                      in
                        case ord3 of
                          SOME k => getOpt (fitPairsFull (mStage3, SOME k), wcs2)
                        | NONE =>
                            if n3 >= 3 then getOpt (fitPairsFull (mStage3, NONE), wcs2)
                            else wcs2
                      end

                (* Check scale & center constraints on final WCS *)
                val (sx, sy) = Wcs.pixelScaleArcsec wcsFinal
                val pixScale = 0.5 * (sx + sy)
                val scaleOk =
                  (case #scaleLoArcsecPix cfg of SOME lo => pixScale >= lo | NONE => true)
                  andalso (case #scaleHiArcsecPix cfg of SOME hi => pixScale <= hi | NONE => true)
                val centerOk =
                  case #centerHintOpt cfg of
                    NONE => true
                  | SOME {center, radius} =>
                      (let
                         val imgCenterSky = Wcs.pixToSky Wcs.ZeroBased wcsFinal (0.5 * Real.fromInt imgW, 0.5 * Real.fromInt imgH)
                         val cIcrs = AstroFrame.transform obsCtx AstroFrame.ICRS center
                         val sep = AstroConst.toRad (AstroFrame.separation (imgCenterSky, cIcrs))
                         val limRad = AstroConst.toRad radius + 0.1 * diagPix * pixScale * arcsecToRad
                       in
                         sep <= limRad
                       end
                       handle AstroError.Error _ => false)
              in
                if not scaleOk orelse not centerOk then NONE
                else
                  let
                    val (finalMatches, nCatField) =
                      greedyMatchWcs (obsCtx, wcsFinal, sortedImg, stars, catCand, imgW, imgH, matchTol)
                    val nFin = List.length finalMatches
                  in
                    if nFin < minMatch then NONE
                    else
                      let
                        val isMatchedArr = Array.array (nImg, false)
                        val residArr = Array.array (nImg, 0.0)
                        val () = List.app (fn (si, _, _, _, r) => (
                          Array.update (isMatchedArr, si, true);
                          Array.update (residArr, si, r)
                        )) finalMatches
                        val dofPen =
                          case #sipOrder cfg of
                            NONE => 14.0
                          | SOME k => 14.0 + Real.fromInt (k * (k + 1))
                        val logOdds = bayesianLogOdds (
                          imgW, imgH, nCatField, matchTol,
                          Array.vector residArr, Array.vector isMatchedArr, dofPen)
                        val ((cd11, cd12), (cd21, cd22)) = Wcs.cdMatrix2d wcsFinal
                        val detCd = cd11 * cd22 - cd12 * cd21
                        val parityFlipped = detCd > 0.0
                        val matchedVec = Vector.fromList (List.map (fn (si, ci, px, py, rPix) =>
                          let val (origIdx, _) = Vector.sub (sortedImg, si)
                          in
                            {
                              imageIdx = origIdx,
                              catalogStar = Vector.sub (stars, ci),
                              predictedX = px,
                              predictedY = py,
                              residPix = rPix
                            }
                          end) finalMatches)
                        val rmsSq = Vector.foldl (fn (m : star_match, s2) =>
                          let val rArc = #residPix m * pixScale
                          in s2 + rArc * rArc end) 0.0 matchedVec
                        val rmsArcsec = Math.sqrt (rmsSq / Real.fromInt nFin)
                      in
                        SOME {
                          wcs = wcsFinal,
                          logOdds = logOdds,
                          pixelScaleArcsec = pixScale,
                          parityFlipped = parityFlipped,
                          rmsArcsec = rmsArcsec,
                          matchedStars = matchedVec
                        }
                      end
                  end
              end
        end
    end

  (* ---- 4-Star Quad Solver ---- *)

  fun solveQuadsOnIndex (cfg : solve_config,
                         obsCtx : AstroFrame.obs_context,
                         idx : quad_index,
                         sortedImg : (int * image_star) vector,
                         rng : Random.gen) : solve_result option * Random.gen =
    let
      val nImg = Vector.length sortedImg
      val info = #info idx
    in
      if nImg < 4 orelse #quadCount info = 0 then (NONE, rng)
      else
        let
          val imgW = #imageWidth cfg
          val imgH = #imageHeight cfg
          val diagPix = hypot2 (Real.fromInt imgW, Real.fromInt imgH)
          val idxScaleLoRad = #scaleLoArcmin info * arcminToRad
          val idxScaleHiRad = #scaleHiArcmin info * arcminToRad
          val scaleLoArcsecOpt = #scaleLoArcsecPix cfg
          val scaleHiArcsecOpt = #scaleHiArcsecPix cfg

          val centerHint =
            case #centerHintOpt cfg of
              NONE => NONE
            | SOME {center, radius} =>
                let
                  val cIcrs = AstroFrame.transform obsCtx AstroFrame.ICRS center
                  val (hx, hy, hz) = radecToUnit (AstroConst.toDeg (#lon cIcrs), AstroConst.toDeg (#lat cIcrs))
                  val maxSep = Real.min (pi, AstroConst.toRad radius + 0.65 * idxScaleHiRad + 0.05)
                in
                  SOME (hx, hy, hz, Math.cos maxSep)
                end

          val thresh = #logOddsThreshold cfg
          val bestResRef : solve_result option ref = ref NONE
          val bestOddsRef = ref ~1.0e30
          val earlyStopRef = ref false
          val testedPairsRef = ref 0

          fun tryCandidate (iA : int, iB : int, iC : int, iD : int, qi : int) =
            if !earlyStopRef then ()
            else
              let
                val q = Vector.sub (#quads idx, qi)
                val (_, stA) = Vector.sub (sortedImg, iA)
                val (_, stB) = Vector.sub (sortedImg, iB)
                val (_, stC) = Vector.sub (sortedImg, iC)
                val (_, stD) = Vector.sub (sortedImg, iD)
                val imgDiam = hypot2 (#x stB - #x stA, #y stB - #y stA)
                val approxScaleArcsec = (#scaleRad q * radToArcsec) / Real.max (1.0e~6, imgDiam)
                val loOk = case scaleLoArcsecOpt of SOME lo => approxScaleArcsec >= 0.85 * lo | NONE => true
                val hiOk = case scaleHiArcsecOpt of SOME hi => approxScaleArcsec <= 1.15 * hi | NONE => true
              in
                if not loOk orelse not hiOk then ()
                else
                  let
                    val pairs = [
                      (#x stA, #y stA, Vector.sub (#ux idx, #iA q), Vector.sub (#uy idx, #iA q), Vector.sub (#uz idx, #iA q)),
                      (#x stB, #y stB, Vector.sub (#ux idx, #iB q), Vector.sub (#uy idx, #iB q), Vector.sub (#uz idx, #iB q)),
                      (#x stC, #y stC, Vector.sub (#ux idx, #iC q), Vector.sub (#uy idx, #iC q), Vector.sub (#uz idx, #iC q)),
                      (#x stD, #y stD, Vector.sub (#ux idx, #iD q), Vector.sub (#uy idx, #iD q), Vector.sub (#uz idx, #iD q))
                    ]
                  in
                    case fitFastTan (pairs, scaleLoArcsecOpt, scaleHiArcsecOpt, imgW, imgH) of
                      NONE => ()
                    | SOME tf =>
                        (case verifyAndRefine (cfg, obsCtx, sortedImg, #stars idx,
                                               #ux idx, #uy idx, #uz idx, #starTree idx, tf, 4) of
                           NONE => ()
                         | SOME res =>
                             if #logOdds res > !bestOddsRef then (
                               bestOddsRef := #logOdds res;
                               bestResRef := SOME res
                             ) else ())
                  end
              end

          fun canonicalVariants (tA, tB, tC, tD, c0, c1, c2, c3, tol) =
            let
              val v0 = (tA, tB, tC, tD, c0, c1, c2, c3)
              val nearSwapAB = 1.0 - (c0 + c2) <= 2.0 * tol
              val nearSwapCD = (c2 - c0) <= 2.0 * tol
              val v1 =
                if nearSwapAB then
                  let
                    val nc0 = 1.0 - c0 and nc1 = 1.0 - c1
                    val nc2 = 1.0 - c2 and nc3 = 1.0 - c3
                  in
                    if nearSwapCD then
                      [(tB, tA, tD, tC, nc2, nc3, nc0, nc1),
                       (tB, tA, tC, tD, nc0, nc1, nc2, nc3)]
                    else if nc0 > nc2 then [(tB, tA, tD, tC, nc2, nc3, nc0, nc1)]
                    else [(tB, tA, tC, tD, nc0, nc1, nc2, nc3)]
                  end
                else []
              val v2 =
                if nearSwapCD then [(tA, tB, tD, tC, c2, c3, c0, c1)]
                else []
            in
              v0 :: (v1 @ v2)
            end

          fun reflectQuad (tA, tB, tC, tD, c0, c1, c2, c3) =
            let
              (* Reflection across AB swaps x <-> y in (0,0)-(1,1) frame *)
              val r0 = c1 and r1 = c0 and r2 = c3 and r3 = c2
              val (nA, nB, f0, f1, f2, f3) =
                if r0 + r2 > 1.0 then (tB, tA, 1.0 - r0, 1.0 - r1, 1.0 - r2, 1.0 - r3)
                else (tA, tB, r0, r1, r2, r3)
            in
              if f0 > f2 orelse (Real.== (f0, f2) andalso f1 > f3) then
                (nA, nB, tD, tC, f2, f3, f0, f1)
              else
                (nA, nB, tC, tD, f0, f1, f2, f3)
            end

          fun testImgQuad (i0, i1, i2, i3) =
            if !earlyStopRef then ()
            else
              let
                fun mkPt i =
                  let val (_, st) = Vector.sub (sortedImg, i)
                  in (i, #x st, #y st) end
              in
                case canonicalizeQuad2d (mkPt i0, mkPt i1, mkPt i2, mkPt i3) of
                  NONE => ()
                | SOME cq =>
                    let
                      val diam = #diam cq
                      val minDiam = Real.max (4.0, 0.03 * diagPix)
                    in
                      if diam < minDiam then ()
                      else
                        let
                          val qScaleLoRad =
                            case scaleLoArcsecOpt of
                              SOME lo => Real.max (idxScaleLoRad, 0.88 * diam * lo * arcsecToRad)
                            | NONE => idxScaleLoRad
                          val qScaleHiRad =
                            case scaleHiArcsecOpt of
                              SOME hi => Real.min (idxScaleHiRad, 1.12 * diam * hi * arcsecToRad)
                            | NONE => idxScaleHiRad
                        in
                          if qScaleLoRad > qScaleHiRad then ()
                          else
                            let
                              val baseTol = Real.max (0.025, 4.0 * (#matchTolPix cfg) / diam + 0.015)
                              val codeTol =
                                case #sipOrder cfg of
                                  SOME _ => Real.min (0.08, baseTol + 0.03)
                                | NONE => Real.min (0.06, baseTol)
                              val normalVars = canonicalVariants (#tA cq, #tB cq, #tC cq, #tD cq,
                                                                  #c0 cq, #c1 cq, #c2 cq, #c3 cq, codeTol)
                              val (rA, rB, rC, rD, rc0, rc1, rc2, rc3) =
                                reflectQuad (#tA cq, #tB cq, #tC cq, #tD cq, #c0 cq, #c1 cq, #c2 cq, #c3 cq)
                              val reflVars = canonicalVariants (rA, rB, rC, rD, rc0, rc1, rc2, rc3, codeTol)
                              val allVars = normalVars @ reflVars
                            in
                              testedPairsRef := !testedPairsRef + 1;
                              List.app (fn (a, b, c, d, q0, q1, q2, q3) =>
                                let
                                  val hits = queryQuadKdTree (
                                    idx, q0, q1, q2, q3, codeTol,
                                    qScaleLoRad, qScaleHiRad, centerHint, 32)
                                in
                                  List.app (fn qi => tryCandidate (a, b, c, d, qi)) hits
                                end) allVars;
                              if !bestOddsRef >= thresh then earlyStopRef := true else ()
                            end
                        end
                    end
              end

          (* Brightest-first deterministic quad sweep *)
          val mDet = Int.min (nImg, 28)
          val maxDetQuads = 3000
          fun detLoop3 i3 =
            if i3 >= mDet orelse !earlyStopRef orelse !testedPairsRef >= maxDetQuads then ()
            else
              let
                fun detLoop2 i2 =
                  if i2 >= i3 orelse !earlyStopRef orelse !testedPairsRef >= maxDetQuads then ()
                  else
                    let
                      fun detLoop1 i1 =
                        if i1 >= i2 orelse !earlyStopRef orelse !testedPairsRef >= maxDetQuads then ()
                        else
                          let
                            fun detLoop0 i0 =
                              if i0 >= i1 orelse !earlyStopRef orelse !testedPairsRef >= maxDetQuads then ()
                              else (
                                testImgQuad (i0, i1, i2, i3);
                                detLoop0 (i0 + 1)
                              )
                          in
                            detLoop0 0;
                            detLoop1 (i1 + 1)
                          end
                    in
                      detLoop1 0;
                      detLoop2 (i2 + 1)
                    end
              in
                detLoop2 0;
                detLoop3 (i3 + 1)
              end
          val () = detLoop3 3

          (* Optional randomized RANSAC quad sampling if nImg > mDet and not locked *)
          fun sample4Distinct g =
            let
              val (a, g1) = Random.int (0, nImg - 1) g
              val (b, g2) = Random.int (0, nImg - 1) g1
              val (c, g3) = Random.int (0, nImg - 1) g2
              val (d, g4) = Random.int (0, nImg - 1) g3
            in
              if a <> b andalso a <> c andalso a <> d andalso b <> c andalso b <> d andalso c <> d then
                (a, b, c, d, g4)
              else sample4Distinct g4
            end
          fun randLoop (iter, g) =
            if iter >= 1200 orelse !earlyStopRef orelse nImg <= mDet then g
            else
              let
                val (a, b, c, d, g') = sample4Distinct g
              in
                testImgQuad (a, b, c, d);
                randLoop (iter + 1, g')
              end
          val rng' =
            if !earlyStopRef orelse nImg <= mDet then rng
            else randLoop (0, rng)
        in
          (!bestResRef, rng')
        end
    end

  (* ---- Groth (1986) 3-Star Triangle Similarity Solver ---- *)

  type tri_rec = {
    v1 : int,
    v2 : int,
    v3 : int,
    rVal : real,    (* r3 / r2 >= 1.0 *)
    cVal : real,    (* cos(theta) at v1 *)
    scaleRad : real (* r3 in radians or pixels *)
  }

  datatype kd2_node =
      Kd2Leaf of int * int
    | Kd2Split of {
        dim : int,
        split : real,
        minR : real, maxR : real,
        minC : real, maxC : real,
        minS : real, maxS : real,
        left : kd2_node,
        right : kd2_node
      }

  fun buildTriKdTree (tris : tri_rec vector) : (int vector * kd2_node) option =
    let
      val n = Vector.length tris
    in
      if n = 0 then NONE
      else
        let
          val permArr = Array.tabulate (n, fn i => i)
          fun coord (dim, idx) =
            let val t = Vector.sub (tris, idx)
            in if dim = 0 then #rVal t else #cVal t end
          fun bounds (lo, hi) =
            let
              val t0 = Vector.sub (tris, Array.sub (permArr, lo))
              fun loop (k, mnR, mxR, mnC, mxC, mnS, mxS) =
                if k >= hi then (mnR, mxR, mnC, mxC, mnS, mxS)
                else
                  let val t = Vector.sub (tris, Array.sub (permArr, k))
                  in
                    loop (k + 1,
                          Real.min (mnR, #rVal t), Real.max (mxR, #rVal t),
                          Real.min (mnC, #cVal t), Real.max (mxC, #cVal t),
                          Real.min (mnS, #scaleRad t), Real.max (mxS, #scaleRad t))
                  end
            in
              loop (lo + 1, #rVal t0, #rVal t0, #cVal t0, #cVal t0, #scaleRad t0, #scaleRad t0)
            end
          fun build (lo, hi) =
            if hi - lo <= 16 then Kd2Leaf (lo, hi)
            else
              let
                val (mnR, mxR, mnC, mxC, mnS, mxS) = bounds (lo, hi)
                val dim = if (mxR - mnR) >= (mxC - mnC) then 0 else 1
                val len = hi - lo
                val () =
                  ArraySort.sortSlice (fn (a, b) =>
                    Real.compare (coord (dim, a), coord (dim, b)))
                    (permArr, lo, len)
                val mid = lo + len div 2
                val sp = coord (dim, Array.sub (permArr, mid))
              in
                Kd2Split {
                  dim = dim, split = sp,
                  minR = mnR, maxR = mxR,
                  minC = mnC, maxC = mxC,
                  minS = mnS, maxS = mxS,
                  left = build (lo, mid),
                  right = build (mid, hi)
                }
              end
          val root = build (0, n)
        in
          SOME (Array.vector permArr, root)
        end
    end

  (* Canonicalize 3 points by side lengths r1 <= r2 <= r3:
     v1 = vertex between r2 and r3 (opposite r1, shortest side)
     v2 = vertex between r3 and r1 (opposite r2, middle side)
     v3 = vertex between r1 and r2 (opposite r3, longest side) *)
  fun makeTriangle (p0 : int * real, p1 : int * real, p2 : int * real,
                    d01 : real, d02 : real, d12 : real) : tri_rec option =
    let
      (* Pair (side, oppVertex, adjA, adjB) *)
      val s0 = (d12, #1 p0, #1 p1, #1 p2)
      val s1 = (d02, #1 p1, #1 p0, #1 p2)
      val s2 = (d01, #1 p2, #1 p0, #1 p1)
      val (sa, sb, sc) =
        let
          fun cmp ((da, _, _, _), (db, _, _, _)) = da <= db
        in
          if cmp (s0, s1) then
            if cmp (s1, s2) then (s0, s1, s2)
            else if cmp (s0, s2) then (s0, s2, s1)
            else (s2, s0, s1)
          else
            if cmp (s0, s2) then (s1, s0, s2)
            else if cmp (s1, s2) then (s1, s2, s0)
            else (s2, s1, s0)
        end
      val (r1, v1, _, _) = sa
      val (r2, v2, _, _) = sb
      val (r3, v3, _, _) = sc
      val _ = (#2 p0, #2 p1, #2 p2)
    in
      if r1 <= 1.0e~12 orelse r2 <= 1.0e~12 then NONE
      else
        let
          val rVal = r3 / r2
          val cVal = clamp (~1.0, 1.0, (r2 * r2 + r3 * r3 - r1 * r1) / (2.0 * r2 * r3))
        in
          if Real.abs cVal > 0.995 orelse r3 / r1 > 12.0 then NONE
          else SOME {v1 = v1, v2 = v2, v3 = v3, rVal = rVal, cVal = cVal, scaleRad = r3}
        end
    end

  fun solveTrianglesCore (cfg : solve_config,
                          obsCtx : AstroFrame.obs_context,
                          stars : catalog_star vector,
                          ux : real vector, uy : real vector, uz : real vector,
                          starTree : star_kdtree option,
                          sortedImg : (int * image_star) vector) : solve_result option =
    let
      val nCat = Vector.length stars
      val nImg = Vector.length sortedImg
    in
      if nCat < 3 orelse nImg < 3 then NONE
      else
        let
          val imgW = #imageWidth cfg
          val imgH = #imageHeight cfg
          val diagPix = hypot2 (Real.fromInt imgW, Real.fromInt imgH)
          val scaleLoOpt = #scaleLoArcsecPix cfg
          val scaleHiOpt = #scaleHiArcsecPix cfg
          val minSkyScaleRad =
            case scaleLoOpt of
              SOME lo => Real.max (1.0e~6, 0.04 * diagPix * lo * arcsecToRad)
            | NONE => 1.0e~6
          val maxSkyScaleRad =
            case scaleHiOpt of
              SOME hi => Real.min (halfPi, 1.15 * diagPix * hi * arcsecToRad)
            | NONE => halfPi

          (* Filter candidate catalog stars by centerHintOpt if provided *)
          val catIndices : int list =
            case #centerHintOpt cfg of
              NONE => List.tabulate (nCat, fn i => i)
            | SOME {center, radius} =>
                let
                  val cIcrs = AstroFrame.transform obsCtx AstroFrame.ICRS center
                  val (hx, hy, hz) = radecToUnit (AstroConst.toDeg (#lon cIcrs), AstroConst.toDeg (#lat cIcrs))
                  val searchRad =
                    Real.min (pi, AstroConst.toRad radius + 0.6 * maxSkyScaleRad + 0.05)
                  val hits = coneSearchStars (ux, uy, uz, starTree, hx, hy, hz, searchRad)
                in
                  if List.null hits then List.tabulate (nCat, fn i => i) else hits
                end

          val catTrisRaw = DynArray.new (256, {v1 = 0, v2 = 0, v3 = 0, rVal = 1.0, cVal = 0.0, scaleRad = 0.0})
          val nCand = List.length catIndices

          fun addSkyTri (a, b, c) =
            let
              val dAB = unitSepRad (Vector.sub (ux, a), Vector.sub (uy, a), Vector.sub (uz, a),
                                    Vector.sub (ux, b), Vector.sub (uy, b), Vector.sub (uz, b))
              val dAC = unitSepRad (Vector.sub (ux, a), Vector.sub (uy, a), Vector.sub (uz, a),
                                    Vector.sub (ux, c), Vector.sub (uy, c), Vector.sub (uz, c))
              val dBC = unitSepRad (Vector.sub (ux, b), Vector.sub (uy, b), Vector.sub (uz, b),
                                    Vector.sub (ux, c), Vector.sub (uy, c), Vector.sub (uz, c))
            in
              case makeTriangle ((a, 0.0), (b, 0.0), (c, 0.0), dAB, dAC, dBC) of
                NONE => ()
              | SOME t =>
                  if #scaleRad t >= minSkyScaleRad andalso #scaleRad t <= maxSkyScaleRad then
                    DynArray.push (catTrisRaw, t)
                  else ()
            end

          val () =
            if nCand <= 36 then
              let
                val v = Vector.fromList catIndices
                fun l2 i2 =
                  if i2 >= nCand then ()
                  else
                    let
                      val s2 = Vector.sub (v, i2)
                      fun l1 i1 =
                        if i1 >= i2 then ()
                        else
                          let
                            val s1 = Vector.sub (v, i1)
                            fun l0 i0 =
                              if i0 >= i1 then ()
                              else (addSkyTri (Vector.sub (v, i0), s1, s2); l0 (i0 + 1))
                          in
                            l0 0; l1 (i1 + 1)
                          end
                    in
                      l1 0; l2 (i2 + 1)
                    end
              in
                l2 2
              end
            else
              let
                (* Brightest 30 stars globally + 10 nearest neighbors per candidate star *)
                val sortedCat = ListSort.sort (fn (a, b) =>
                  Real.compare (#mag (Vector.sub (stars, a)), #mag (Vector.sub (stars, b)))) catIndices
                val topBright = Vector.fromList (List.take (sortedCat, Int.min (24, nCand)))
                val nb = Vector.length topBright
                fun lb2 i2 =
                  if i2 >= nb then ()
                  else
                    let
                      val s2 = Vector.sub (topBright, i2)
                      fun lb1 i1 =
                        if i1 >= i2 then ()
                        else
                          let
                            val s1 = Vector.sub (topBright, i1)
                            fun lb0 i0 =
                              if i0 >= i1 then ()
                              else (addSkyTri (Vector.sub (topBright, i0), s1, s2); lb0 (i0 + 1))
                          in lb0 0; lb1 (i1 + 1) end
                    in lb1 0; lb2 (i2 + 1) end
                val () = lb2 2
                val maxSeeds = Int.min (nCand, 1600)
                val seeds = List.take (sortedCat, maxSeeds)
                val () = List.app (fn si =>
                  let
                    val nbrs = nearestKStars (ux, uy, uz, starTree,
                      Vector.sub (ux, si), Vector.sub (uy, si), Vector.sub (uz, si),
                      8, maxSkyScaleRad)
                    val nv = Vector.fromList (List.filter (fn x => x > si) nbrs)
                    val m = Vector.length nv
                    fun ln1 j1 =
                      if j1 >= m then ()
                      else
                        let
                          val sj = Vector.sub (nv, j1)
                          fun ln0 j0 =
                            if j0 >= j1 then ()
                            else (
                              addSkyTri (si, sj, Vector.sub (nv, j0));
                              ln0 (j0 + 1)
                            )
                        in ln0 0; ln1 (j1 + 1) end
                  in
                    ln1 0
                  end) seeds
                (* Also add brightest-per-HEALPix-cell wide triangles for sparse wide-field catalogs *)
                val () =
                  if maxSkyScaleRad >= 0.08 then
                    let
                      val nside64 = Int64.fromInt 4
                      val cellMap : int list Array.array = Array.array (192, [])
                      val () = List.app (fn si =>
                        let
                          val st = Vector.sub (stars, si)
                          val pix = AstroHealpixCore.lonLat2pixNest nside64 {
                            lon = AstroConst.deg (#raDeg st),
                            lat = AstroConst.deg (#decDeg st)
                          }
                          val pIdx = Word64.toInt pix
                        in
                          if pIdx >= 0 andalso pIdx < 192 then
                            let val cur = Array.sub (cellMap, pIdx)
                            in if List.length cur < 8 then Array.update (cellMap, pIdx, si :: cur) else () end
                          else ()
                        end) sortedCat
                      fun cellLoop p =
                        if p >= 192 then ()
                        else
                          let
                            val pv = AstroHealpixCore.pix2vecNest nside64 (Word64.fromInt p)
                            val near = coneSearchStars (ux, uy, uz, starTree, #x pv, #y pv, #z pv, Real.min (0.45, maxSkyScaleRad))
                            val nearBright = List.take (ListSort.sort (fn (a, b) =>
                              Real.compare (#mag (Vector.sub (stars, a)), #mag (Vector.sub (stars, b)))) near,
                              Int.min (9, List.length near))
                            val pool = Vector.fromList nearBright
                            val np = Vector.length pool
                            fun lc2 i2 =
                              if i2 >= np then ()
                              else
                                let
                                  val s2 = Vector.sub (pool, i2)
                                  fun lc1 i1 =
                                    if i1 >= i2 then ()
                                    else
                                      let
                                        val s1 = Vector.sub (pool, i1)
                                        fun lc0 i0 =
                                          if i0 >= i1 then ()
                                          else (addSkyTri (Vector.sub (pool, i0), s1, s2); lc0 (i0 + 1))
                                      in lc0 0; lc1 (i1 + 1) end
                                in lc1 0; lc2 (i2 + 1) end
                          in
                            if List.null (Array.sub (cellMap, p)) orelse np < 3 then ()
                            else lc2 2;
                            cellLoop (p + 1)
                          end
                    in
                      cellLoop 0
                    end
                  else ()
              in
                ()
              end

          val catTris = DynArray.toVector catTrisRaw
          val kd2Opt = buildTriKdTree catTris
          val mImg = Int.min (nImg, 16)
          val thresh = #logOddsThreshold cfg
          val bestResRef : solve_result option ref = ref NONE
          val bestOddsRef = ref ~1.0e30
          val earlyStopRef = ref false
          val minMatch = if nImg <= 4 then 3 else 4

          fun queryTriKd (rQ : real, cQ : real, tolR : real, tolC : real,
                          sLo : real, sHi : real, maxHits : int) : int list =
            case kd2Opt of
              NONE => []
            | SOME (perm, root) =>
                let
                  val loR = rQ - tolR and hiR = rQ + tolR
                  val loC = cQ - tolC and hiC = cQ + tolC
                  val hits = ref []
                  val cnt = ref 0
                  fun visit node =
                    if !cnt >= maxHits then ()
                    else
                      case node of
                        Kd2Leaf (lo, hi) =>
                          let
                            fun loop k =
                              if k >= hi orelse !cnt >= maxHits then ()
                              else
                                let
                                  val ti = Vector.sub (perm, k)
                                  val t = Vector.sub (catTris, ti)
                                in
                                  if #scaleRad t >= sLo andalso #scaleRad t <= sHi
                                     andalso Real.abs (#rVal t - rQ) <= tolR
                                     andalso Real.abs (#cVal t - cQ) <= tolC
                                  then (hits := ti :: !hits; cnt := !cnt + 1)
                                  else ();
                                  loop (k + 1)
                                end
                          in
                            loop lo
                          end
                      | Kd2Split s =>
                          if #maxS s < sLo orelse #minS s > sHi
                             orelse #maxR s < loR orelse #minR s > hiR
                             orelse #maxC s < loC orelse #minC s > hiC
                          then ()
                          else (
                            visit (#left s);
                            if !cnt < maxHits then visit (#right s) else ()
                          )
                in
                  visit root;
                  !hits
                end

          fun tryImgTri (i0, i1, i2) =
            if !earlyStopRef then ()
            else
              let
                val (_, st0) = Vector.sub (sortedImg, i0)
                val (_, st1) = Vector.sub (sortedImg, i1)
                val (_, st2) = Vector.sub (sortedImg, i2)
                val d01 = hypot2 (#x st1 - #x st0, #y st1 - #y st0)
                val d02 = hypot2 (#x st2 - #x st0, #y st2 - #y st0)
                val d12 = hypot2 (#x st2 - #x st1, #y st2 - #y st1)
              in
                case makeTriangle ((i0, 0.0), (i1, 0.0), (i2, 0.0), d01, d02, d12) of
                  NONE => ()
                | SOME it =>
                    let
                      val diamPix = #scaleRad it
                      val sLo =
                        case scaleLoOpt of
                          SOME lo => Real.max (minSkyScaleRad, 0.85 * diamPix * lo * arcsecToRad)
                        | NONE => minSkyScaleRad
                      val sHi =
                        case scaleHiOpt of
                          SOME hi => Real.min (maxSkyScaleRad, 1.15 * diamPix * hi * arcsecToRad)
                        | NONE => maxSkyScaleRad
                    in
                      if sLo > sHi then ()
                      else
                        let
                          val tolR = Real.max (0.015, 3.0 * (#matchTolPix cfg) / Real.max (10.0, diamPix) + 0.01)
                          val tolC = Real.max (0.015, 3.0 * (#matchTolPix cfg) / Real.max (10.0, diamPix) + 0.01)
                          val hits = queryTriKd (#rVal it, #cVal it, tolR, tolC, sLo, sHi, 256)
                          val iv1 = #v1 it and iv2 = #v2 it and iv3 = #v3 it
                        in
                          List.app (fn ci =>
                            let
                              val ct = Vector.sub (catTris, ci)
                              fun tryAssign (a, b, c) =
                                let
                                  val (_, sa) = Vector.sub (sortedImg, a)
                                  val (_, sb) = Vector.sub (sortedImg, b)
                                  val (_, sc) = Vector.sub (sortedImg, c)
                                  val cv1 = #v1 ct and cv2 = #v2 ct and cv3 = #v3 ct
                                  val pairs = [
                                    (#x sa, #y sa, Vector.sub (ux, cv1), Vector.sub (uy, cv1), Vector.sub (uz, cv1)),
                                    (#x sb, #y sb, Vector.sub (ux, cv2), Vector.sub (uy, cv2), Vector.sub (uz, cv2)),
                                    (#x sc, #y sc, Vector.sub (ux, cv3), Vector.sub (uy, cv3), Vector.sub (uz, cv3))
                                  ]
                                in
                                  case fitFastTan (pairs, scaleLoOpt, scaleHiOpt, imgW, imgH) of
                                    NONE => ()
                                  | SOME tf =>
                                      (case verifyAndRefine (cfg, obsCtx, sortedImg, stars,
                                                             ux, uy, uz, starTree, tf, minMatch) of
                                         NONE => ()
                                       | SOME res =>
                                           if #logOdds res > !bestOddsRef then (
                                             bestOddsRef := #logOdds res;
                                             bestResRef := SOME res
                                           ) else ())
                                end
                            in
                              tryAssign (iv1, iv2, iv3);
                              (* Handle near-isosceles triangles where two sides are nearly equal *)
                              if (#rVal it - 1.0) <= 2.0 * tolR then tryAssign (iv2, iv1, iv3) else ()
                            end) hits;
                          if !bestOddsRef >= thresh then earlyStopRef := true else ()
                        end
                    end
              end

          (* Local nearest-neighbor image triangles first (match local catalog triangles) *)
          val nLocSeed = Int.min (nImg, 16)
          fun imgLocalLoop i =
            if i >= nLocSeed orelse !earlyStopRef then ()
            else
              let
                val (_, si) = Vector.sub (sortedImg, i)
                val dists = List.tabulate (nImg, fn j =>
                  let
                    val (_, sj) = Vector.sub (sortedImg, j)
                    val dx = #x sj - #x si and dy = #y sj - #y si
                  in (j, dx * dx + dy * dy) end)
                val sortedNbr = ListSort.sort (fn ((_, a), (_, b)) => Real.compare (a, b))
                  (List.filter (fn (j, _) => j <> i) dists)
                val nbrs = Vector.fromList (List.map #1 (List.take (sortedNbr, Int.min (6, List.length sortedNbr))))
                val m = Vector.length nbrs
                fun l1 j1 =
                  if j1 >= m orelse !earlyStopRef then ()
                  else
                    let
                      val sj = Vector.sub (nbrs, j1)
                      fun l0 j0 =
                        if j0 >= j1 orelse !earlyStopRef then ()
                        else (
                          tryImgTri (i, sj, Vector.sub (nbrs, j0));
                          l0 (j0 + 1)
                        )
                    in l0 0; l1 (j1 + 1) end
              in
                l1 0;
                imgLocalLoop (i + 1)
              end
          val () = imgLocalLoop 0

          (* Brightest-first wide image triangles *)
          val maxImgTris = 400
          val triedRef = ref 0
          fun imgLoop2 i2 =
            if i2 >= mImg orelse !earlyStopRef orelse !triedRef >= maxImgTris then ()
            else
              let
                fun imgLoop1 i1 =
                  if i1 >= i2 orelse !earlyStopRef orelse !triedRef >= maxImgTris then ()
                  else
                    let
                      fun imgLoop0 i0 =
                        if i0 >= i1 orelse !earlyStopRef orelse !triedRef >= maxImgTris then ()
                        else (
                          triedRef := !triedRef + 1;
                          tryImgTri (i0, i1, i2);
                          imgLoop0 (i0 + 1)
                        )
                    in
                      imgLoop0 0;
                      imgLoop1 (i1 + 1)
                    end
              in
                imgLoop1 0;
                imgLoop2 (i2 + 1)
              end
          val () = imgLoop2 2
        in
          case !bestResRef of
            SOME res => if #logOdds res >= thresh then SOME res else NONE
          | NONE => NONE
        end
    end

  (* ---- Public Solve Entrypoints ---- *)

  fun prepareImageStars (ctx : string, cfg : solve_config, stars : image_star vector)
      : (int * image_star) vector =
    let
      val n = Vector.length stars
      val () =
        if n > #maxSources (#limits cfg) then
          limitErr (ctx, "image star count exceeds limits.maxSources")
        else ()
      val indexed = Array.tabulate (n, fn i =>
        let
          val s = Vector.sub (stars, i)
          val _ = ensureFinite (ctx, "image_star.x", #x s)
          val _ = ensureFinite (ctx, "image_star.y", #y s)
          val _ = ensureFinite (ctx, "image_star.flux", #flux s)
        in
          (i, s)
        end)
      val () = ArraySort.sort (fn ((i1, s1), (i2, s2)) =>
        case Real.compare (#flux s2, #flux s1) of
          EQUAL => Int.compare (i1, i2)
        | ord => ord) indexed
      val takeN = Int.min (n, #maxImageStars cfg)
    in
      Vector.tabulate (takeN, fn i => Array.sub (indexed, i))
    end

  fun solve (cfg : solve_config)
            {indexes : quad_index list, stars : image_star vector, rng : Random.gen}
      : solve_result option * Random.gen =
    let
      val ctx = "AstroSolve.solve"
      val () = validateSolveConfig (ctx, cfg)
      val sortedImg = prepareImageStars (ctx, cfg, stars)
      val obsCtx = AstroFrame.defaultObsContext AstroTime.j2000TT
      val thresh = #logOddsThreshold cfg

      fun indexCompatible (idx : quad_index) =
        let
          val info = #info idx
          val diagPix = hypot2 (Real.fromInt (#imageWidth cfg), Real.fromInt (#imageHeight cfg))
          val loOk =
            case #scaleHiArcsecPix cfg of
              SOME hi => #scaleLoArcmin info <= 1.25 * (diagPix * hi / 60.0)
            | NONE => true
          val hiOk =
            case #scaleLoArcsecPix cfg of
              SOME lo => #scaleHiArcmin info >= 0.02 * (diagPix * lo / 60.0)
            | NONE => true
        in
          loOk andalso hiOk
        end

      val compatIndexes = List.filter indexCompatible indexes

      fun runQuads ([], bestOpt, g) = (bestOpt, g)
        | runQuads (idx :: rest, bestOpt, g) =
            let
              val (resOpt, g') = solveQuadsOnIndex (cfg, obsCtx, idx, sortedImg, g)
              val best' =
                case (resOpt, bestOpt) of
                  (NONE, b) => b
                | (SOME r, NONE) => SOME r
                | (SOME r, SOME b) => if #logOdds r > #logOdds b then SOME r else SOME b
            in
              case best' of
                SOME r =>
                  if #logOdds r >= thresh then (SOME r, g')
                  else runQuads (rest, best', g')
              | NONE => runQuads (rest, best', g')
            end

      val (quadBestOpt, rng') = runQuads (compatIndexes, NONE, rng)
      val lockedOpt =
        case quadBestOpt of
          SOME r => if #logOdds r >= thresh then SOME r else NONE
        | NONE => NONE
    in
      case lockedOpt of
        SOME r => (SOME r, rng')
      | NONE =>
          if not (#enableTriangleFallback cfg) orelse Vector.length sortedImg < 3 then
            (NONE, rng')
          else
            let
              fun tryTri [] = NONE
                | tryTri (idx :: rest) =
                    case solveTrianglesCore (cfg, obsCtx, #stars idx,
                                             #ux idx, #uy idx, #uz idx, #starTree idx, sortedImg) of
                      SOME r => SOME r
                    | NONE => tryTri rest
            in
              (tryTri compatIndexes, rng')
            end
    end

  fun solveFromPhotSources (cfg : solve_config)
                           {indexes : quad_index list, sources : AstroPhot.source vector, rng : Random.gen}
      : solve_result option * Random.gen =
    let
      val stars = Vector.map (fn (s : AstroPhot.source) =>
        {x = #x s, y = #y s, flux = #flux s}) sources
    in
      solve cfg {indexes = indexes, stars = stars, rng = rng}
    end

  fun solveTriangleInMemory (cfg : solve_config)
                            {catalog : catalog_star vector, stars : image_star vector}
      : solve_result option =
    let
      val ctx = "AstroSolve.solveTriangleInMemory"
      val () = validateSolveConfig (ctx, cfg)
      val lim = #limits cfg
      val nCat = Vector.length catalog
      val () =
        if nCat > #maxSources lim then
          limitErr (ctx, "catalog size exceeds limits.maxSources")
        else ()
      val () = Vector.app (fn (s : catalog_star) =>
        let
          val _ = ensureFinite (ctx, "catalog.raDeg", #raDeg s)
          val d = ensureFinite (ctx, "catalog.decDeg", #decDeg s)
          val _ = ensureFinite (ctx, "catalog.mag", #mag s)
        in
          if d < ~90.0 orelse d > 90.0 then
            invalidArg (ctx, "catalog star decDeg outside [-90, 90]")
          else ()
        end) catalog
      val sortedImg = prepareImageStars (ctx, cfg, stars)
      val obsCtx = AstroFrame.defaultObsContext AstroTime.j2000TT
      val ux = Vector.tabulate (nCat, fn i => #1 (radecToUnit (#raDeg (Vector.sub (catalog, i)), #decDeg (Vector.sub (catalog, i)))))
      val uy = Vector.tabulate (nCat, fn i => #2 (radecToUnit (#raDeg (Vector.sub (catalog, i)), #decDeg (Vector.sub (catalog, i)))))
      val uz = Vector.tabulate (nCat, fn i => #3 (radecToUnit (#raDeg (Vector.sub (catalog, i)), #decDeg (Vector.sub (catalog, i)))))
      val starTree = buildStarKdTree (ux, uy, uz)
    in
      solveTrianglesCore (cfg, obsCtx, catalog, ux, uy, uz, starTree, sortedImg)
    end
end
