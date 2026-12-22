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
    limits : AstroError.limits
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
    limits : AstroError.limits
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

  datatype kd3_node =
      Kd3Leaf of int * int
    | Kd3Split of {
        dim : int,
        split : real,
        min0 : real, max0 : real,
        min1 : real, max1 : real,
        min2 : real, max2 : real,
        left : kd3_node,
        right : kd3_node
      }

  type star_kdtree = {
    perm : int vector,
    root : kd3_node
  }

  datatype kd4_node =
      Kd4Leaf of int * int
    | Kd4Split of {
        dim : int,
        split : real,
        min0 : real, max0 : real,
        min1 : real, max1 : real,
        min2 : real, max2 : real,
        min3 : real, max3 : real,
        minScale : real,
        maxScale : real,
        left : kd4_node,
        right : kd4_node
      }

  type quad_kdtree = {
    perm : int vector,
    root : kd4_node
  }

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
    raise AstroError.AstroError {
      code = code,
      context = ctx,
      message = msg
    }

  fun invalidArg (ctx, msg) = fail (AstroError.InvalidArgument, ctx, msg)
  fun formatErr (ctx, msg) = fail (AstroError.FormatError, ctx, msg)
  fun limitErr (ctx, msg) = fail (AstroError.LimitExceeded, ctx, msg)
  fun checksumErr (ctx, msg) = fail (AstroError.ChecksumMismatch, ctx, msg)
  fun missingErr (ctx, msg) = fail (AstroError.MissingData, ctx, msg)
  fun outOfRangeErr (ctx, msg) = fail (AstroError.OutOfRange, ctx, msg)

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

  fun unitToRadec (x : real, y : real, z : real) : real * real =
    let
      val r = Math.sqrt (x * x + y * y + z * z)
    in
      if r <= 1.0e~30 then (0.0, 0.0)
      else
        let
          val zn = clamp (~1.0, 1.0, z / r)
          val decDeg = Math.asin zn * radToDeg
          val raRad0 = Math.atan2 (y, x)
          val raRad = if raRad0 < 0.0 then raRad0 + twoPi else raRad0
        in
          (raRad * radToDeg, decDeg)
        end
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

  (* ---- 3D Unit-Sphere KD-Tree ---- *)

  fun buildStarKdTree (ux : real vector, uy : real vector, uz : real vector) : star_kdtree option =
    let
      val n = Vector.length ux
    in
      if n = 0 then NONE
      else
        let
          val permArr = Array.tabulate (n, fn i => i)
          fun coord (dim, idx) =
            case dim of
              0 => Vector.sub (ux, idx)
            | 1 => Vector.sub (uy, idx)
            | _ => Vector.sub (uz, idx)
          fun computeBounds (lo, hi) =
            let
              val i0 = Array.sub (permArr, lo)
              val x0 = Vector.sub (ux, i0)
              val y0 = Vector.sub (uy, i0)
              val z0 = Vector.sub (uz, i0)
              fun loop (k, mn0, mx0, mn1, mx1, mn2, mx2) =
                if k >= hi then (mn0, mx0, mn1, mx1, mn2, mx2)
                else
                  let
                    val idx = Array.sub (permArr, k)
                    val x = Vector.sub (ux, idx)
                    val y = Vector.sub (uy, idx)
                    val z = Vector.sub (uz, idx)
                  in
                    loop (k + 1,
                          Real.min (mn0, x), Real.max (mx0, x),
                          Real.min (mn1, y), Real.max (mx1, y),
                          Real.min (mn2, z), Real.max (mx2, z))
                  end
            in
              loop (lo + 1, x0, x0, y0, y0, z0, z0)
            end
          fun build (lo, hi) =
            if hi - lo <= 16 then Kd3Leaf (lo, hi)
            else
              let
                val (mn0, mx0, mn1, mx1, mn2, mx2) = computeBounds (lo, hi)
                val s0 = mx0 - mn0
                val s1 = mx1 - mn1
                val s2 = mx2 - mn2
                val dim =
                  if s0 >= s1 andalso s0 >= s2 then 0
                  else if s1 >= s2 then 1
                  else 2
                val len = hi - lo
                val () =
                  ArraySort.sortSlice (fn (a, b) =>
                    Real.compare (coord (dim, a), coord (dim, b)))
                    (permArr, lo, len)
                val mid = lo + len div 2
                val splitVal = coord (dim, Array.sub (permArr, mid))
                val lNode = build (lo, mid)
                val rNode = build (mid, hi)
              in
                Kd3Split {
                  dim = dim,
                  split = splitVal,
                  min0 = mn0, max0 = mx0,
                  min1 = mn1, max1 = mx1,
                  min2 = mn2, max2 = mx2,
                  left = lNode,
                  right = rNode
                }
              end
          val root = build (0, n)
        in
          SOME {perm = Array.vector permArr, root = root}
        end
    end

  fun coneSearchStars (ux : real vector, uy : real vector, uz : real vector,
                       treeOpt : star_kdtree option,
                       qx : real, qy : real, qz : real, rad : real) : int list =
    case treeOpt of
      NONE => []
    | SOME {perm, root} =>
        let
          val c2 =
            if rad >= pi then 4.1
            else if rad <= 0.0 then 0.0
            else
              let val s = Math.sin (0.5 * rad)
              in 4.0 * s * s end
          val c2Tol = c2 * (1.0 + 1.0e~12) + 1.0e~24
          fun boxDist2 (mn0, mx0, mn1, mx1, mn2, mx2) =
            let
              val dx = if qx < mn0 then mn0 - qx else if qx > mx0 then qx - mx0 else 0.0
              val dy = if qy < mn1 then mn1 - qy else if qy > mx1 then qy - mx1 else 0.0
              val dz = if qz < mn2 then mn2 - qz else if qz > mx2 then qz - mx2 else 0.0
            in
              dx * dx + dy * dy + dz * dz
            end
          fun visit (node, acc) =
            case node of
              Kd3Leaf (lo, hi) =>
                let
                  fun loop (k, a) =
                    if k >= hi then a
                    else
                      let
                        val idx = Vector.sub (perm, k)
                        val dx = Vector.sub (ux, idx) - qx
                        val dy = Vector.sub (uy, idx) - qy
                        val dz = Vector.sub (uz, idx) - qz
                        val d2 = dx * dx + dy * dy + dz * dz
                      in
                        if d2 <= c2Tol then loop (k + 1, idx :: a)
                        else loop (k + 1, a)
                      end
                in
                  loop (lo, acc)
                end
            | Kd3Split s =>
                if boxDist2 (#min0 s, #max0 s, #min1 s, #max1 s, #min2 s, #max2 s) > c2Tol then acc
                else
                  let
                    val qv = case #dim s of 0 => qx | 1 => qy | _ => qz
                  in
                    if qv <= #split s then
                      visit (#right s, visit (#left s, acc))
                    else
                      visit (#left s, visit (#right s, acc))
                  end
        in
          visit (root, [])
        end

  fun nearestKStars (ux : real vector, uy : real vector, uz : real vector,
                     treeOpt : star_kdtree option,
                     qx : real, qy : real, qz : real, kMax : int, maxRad : real) : int list =
    if kMax <= 0 then []
    else
      case treeOpt of
        NONE => []
      | SOME {perm, root} =>
          let
            val maxC2 =
              if maxRad >= pi then 4.1
              else
                let val s = Math.sin (0.5 * maxRad)
                in 4.0 * s * s * (1.0 + 1.0e~12) + 1.0e~24 end
            val bestRef : (int * real) list ref = ref []
            val bestCountRef = ref 0
            val worstD2Ref = ref maxC2

            fun insertCandidate (idx : int, d2 : real) =
              let
                fun ins ([], _) = [(idx, d2)]
                  | ins ((h as (_, hd)) :: t, rem) =
                      if d2 < hd then (idx, d2) :: h :: t
                      else h :: ins (t, rem - 1)
                fun takeN (_, 0) = []
                  | takeN ([], _) = []
                  | takeN (x :: xs, n) = x :: takeN (xs, n - 1)
                val updated = takeN (ins (!bestRef, kMax), kMax)
                val cnt = Int.min (!bestCountRef + 1, kMax)
              in
                bestRef := updated;
                bestCountRef := cnt;
                if cnt >= kMax then
                  case List.rev updated of
                    (_, wd2) :: _ => worstD2Ref := Real.min (maxC2, wd2)
                  | [] => ()
                else ()
              end

            fun boxDist2 (mn0, mx0, mn1, mx1, mn2, mx2) =
              let
                val dx = if qx < mn0 then mn0 - qx else if qx > mx0 then qx - mx0 else 0.0
                val dy = if qy < mn1 then mn1 - qy else if qy > mx1 then qy - mx1 else 0.0
                val dz = if qz < mn2 then mn2 - qz else if qz > mx2 then qz - mx2 else 0.0
              in
                dx * dx + dy * dy + dz * dz
              end

            fun visit node =
              case node of
                Kd3Leaf (lo, hi) =>
                  let
                    fun loop i =
                      if i >= hi then ()
                      else
                        let
                          val idx = Vector.sub (perm, i)
                          val dx = Vector.sub (ux, idx) - qx
                          val dy = Vector.sub (uy, idx) - qy
                          val dz = Vector.sub (uz, idx) - qz
                          val d2 = dx * dx + dy * dy + dz * dz
                        in
                          if d2 <= !worstD2Ref then insertCandidate (idx, d2) else ();
                          loop (i + 1)
                        end
                  in
                    loop lo
                  end
              | Kd3Split s =>
                  if boxDist2 (#min0 s, #max0 s, #min1 s, #max1 s, #min2 s, #max2 s) > !worstD2Ref then ()
                  else
                    let
                      val qv = case #dim s of 0 => qx | 1 => qy | _ => qz
                      val (first, second) =
                        if qv <= #split s then (#left s, #right s)
                        else (#right s, #left s)
                    in
                      visit first;
                      if boxDist2 (#min0 s, #max0 s, #min1 s, #max1 s, #min2 s, #max2 s) <= !worstD2Ref then
                        visit second
                      else ()
                    end
          in
            visit root;
            List.map #1 (!bestRef)
          end

  (* ---- 4D Quad-Code KD-Tree ---- *)

  fun buildQuadKdTree (quads : quad_rec vector) : quad_kdtree option =
    let
      val n = Vector.length quads
    in
      if n = 0 then NONE
      else
        let
          val permArr = Array.tabulate (n, fn i => i)
          fun coord (dim, idx) =
            let val q = Vector.sub (quads, idx)
            in
              case dim of
                0 => #c0 q
              | 1 => #c1 q
              | 2 => #c2 q
              | _ => #c3 q
            end
          fun computeBounds (lo, hi) =
            let
              val q0 = Vector.sub (quads, Array.sub (permArr, lo))
              fun loop (k, mn0, mx0, mn1, mx1, mn2, mx2, mn3, mx3, mnS, mxS) =
                if k >= hi then (mn0, mx0, mn1, mx1, mn2, mx2, mn3, mx3, mnS, mxS)
                else
                  let
                    val q = Vector.sub (quads, Array.sub (permArr, k))
                  in
                    loop (k + 1,
                          Real.min (mn0, #c0 q), Real.max (mx0, #c0 q),
                          Real.min (mn1, #c1 q), Real.max (mx1, #c1 q),
                          Real.min (mn2, #c2 q), Real.max (mx2, #c2 q),
                          Real.min (mn3, #c3 q), Real.max (mx3, #c3 q),
                          Real.min (mnS, #scaleRad q), Real.max (mxS, #scaleRad q))
                  end
            in
              loop (lo + 1,
                    #c0 q0, #c0 q0, #c1 q0, #c1 q0,
                    #c2 q0, #c2 q0, #c3 q0, #c3 q0,
                    #scaleRad q0, #scaleRad q0)
            end
          fun build (lo, hi) =
            if hi - lo <= 16 then Kd4Leaf (lo, hi)
            else
              let
                val (mn0, mx0, mn1, mx1, mn2, mx2, mn3, mx3, mnS, mxS) = computeBounds (lo, hi)
                val s0 = mx0 - mn0
                val s1 = mx1 - mn1
                val s2 = mx2 - mn2
                val s3 = mx3 - mn3
                val dim =
                  if s0 >= s1 andalso s0 >= s2 andalso s0 >= s3 then 0
                  else if s1 >= s2 andalso s1 >= s3 then 1
                  else if s2 >= s3 then 2
                  else 3
                val len = hi - lo
                val () =
                  ArraySort.sortSlice (fn (a, b) =>
                    Real.compare (coord (dim, a), coord (dim, b)))
                    (permArr, lo, len)
                val mid = lo + len div 2
                val splitVal = coord (dim, Array.sub (permArr, mid))
              in
                Kd4Split {
                  dim = dim,
                  split = splitVal,
                  min0 = mn0, max0 = mx0,
                  min1 = mn1, max1 = mx1,
                  min2 = mn2, max2 = mx2,
                  min3 = mn3, max3 = mx3,
                  minScale = mnS,
                  maxScale = mxS,
                  left = build (lo, mid),
                  right = build (mid, hi)
                }
              end
          val root = build (0, n)
        in
          SOME {perm = Array.vector permArr, root = root}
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
    | SOME {perm, root} =>
        let
          val quads = #quads idx
          val lo0 = q0 - tol and hi0 = q0 + tol
          val lo1 = q1 - tol and hi1 = q1 + tol
          val lo2 = q2 - tol and hi2 = q2 + tol
          val lo3 = q3 - tol and hi3 = q3 + tol
          val hits : int list ref = ref []
          val count = ref 0
          fun centerOk (q : quad_rec) : bool =
            case centerHint of
              NONE => true
            | SOME (hx, hy, hz, minDot) =>
                #mx q * hx + #my q * hy + #mz q * hz >= minDot
          fun visit node =
            if !count >= maxHits then ()
            else
              case node of
                Kd4Leaf (lo, hi) =>
                  let
                    fun loop i =
                      if i >= hi orelse !count >= maxHits then ()
                      else
                        let
                          val qi = Vector.sub (perm, i)
                          val q = Vector.sub (quads, qi)
                        in
                          if #scaleRad q >= scaleLoRad andalso #scaleRad q <= scaleHiRad
                             andalso Real.abs (#c0 q - q0) <= tol
                             andalso Real.abs (#c1 q - q1) <= tol
                             andalso Real.abs (#c2 q - q2) <= tol
                             andalso Real.abs (#c3 q - q3) <= tol
                             andalso centerOk q
                          then (
                            hits := qi :: !hits;
                            count := !count + 1
                          ) else ();
                          loop (i + 1)
                        end
                  in
                    loop lo
                  end
              | Kd4Split s =>
                  if #maxScale s < scaleLoRad orelse #minScale s > scaleHiRad
                     orelse #max0 s < lo0 orelse #min0 s > hi0
                     orelse #max1 s < lo1 orelse #min1 s > hi1
                     orelse #max2 s < lo2 orelse #min2 s > hi2
                     orelse #max3 s < lo3 orelse #min3 s > hi3
                  then ()
                  else (
                    visit (#left s);
                    if !count < maxHits then visit (#right s) else ()
                  )
        in
          visit root;
          !hits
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

  (* ---- Index Integrity Hash (Xxh64) ---- *)

  fun computeIndexHash (name : string, nside : int, scaleLo : real, scaleHi : real,
                        stars : catalog_star vector, quads : quad_rec vector) : Word64.word =
    let
      val st0 = Xxh64.init 0wx415354524F534F4C (* "ASTROSOL" *)
      val hdrBuf = ByteBuf.new 64
      val () = ByteBuf.pushString (hdrBuf, name)
      val () = ByteBuf.pushU32BE (hdrBuf, Word32.fromInt nside)
      val () = ByteBuf.pushF64BE (hdrBuf, scaleLo)
      val () = ByteBuf.pushF64BE (hdrBuf, scaleHi)
      val st1 = Xxh64.update (st0, ByteBuf.toVector hdrBuf)
      val st2 = Vector.foldl (fn (s : catalog_star, st) =>
        let
          val b = ByteBuf.new 32
        in
          ByteBuf.pushU64BE (b, Int64.toLarge (#id s));
          ByteBuf.pushF64BE (b, #raDeg s);
          ByteBuf.pushF64BE (b, #decDeg s);
          ByteBuf.pushF64BE (b, #mag s);
          Xxh64.update (st, ByteBuf.toVector b)
        end) st1 stars
      val st3 = Vector.foldl (fn (q : quad_rec, st) =>
        let
          val b = ByteBuf.new 48
        in
          ByteBuf.pushU32BE (b, Word32.fromInt (#iA q));
          ByteBuf.pushU32BE (b, Word32.fromInt (#iB q));
          ByteBuf.pushU32BE (b, Word32.fromInt (#iC q));
          ByteBuf.pushU32BE (b, Word32.fromInt (#iD q));
          ByteBuf.pushF64BE (b, #c0 q);
          ByteBuf.pushF64BE (b, #c1 q);
          ByteBuf.pushF64BE (b, #c2 q);
          ByteBuf.pushF64BE (b, #c3 q);
          Xxh64.update (st, ByteBuf.toVector b)
        end) st2 quads
    in
      Xxh64.finish st3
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
      val () = AstroError.validateLimits (#limits cfg)
      val lim = #limits cfg
      val nside = #healpixNside cfg
      val nside64 = Int64.fromInt nside
      val _ =
        case Healpix.nsideToOrder nside64 of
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
      val cellResRad = Healpix.nsideToResolutionRad nside64

      (* Assign each star to its HEALPix NESTED pixel, sort by (pix, mag) *)
      val entries = Array.tabulate (nStars, fn i =>
        let
          val s = Vector.sub (stars, i)
          val pix = Healpix.lonLat2pix (Healpix.Nested, nside64) {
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
                val pv = Healpix.pix2vec (Healpix.Nested, nside64) cellPix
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
                                  | SOME q => loop0 (i0 + 1, em0 + 1, q :: acc0)
                                end
                            val (em1', acc1') = loop0 (0, em1, acc1)
                          in
                            loop1 (i1 + 1, em1', acc1')
                          end
                      val (em2', acc2') = loop1 (0, em2, acc2)
                    in
                      loop2 (i2 + 1, em2', acc2')
                    end
                val (_, acc') = loop2 (0, emitted, acc)
              in
                enumQuads (i3 + 1, List.length acc' - List.length acc + emitted, acc')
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

  (* ---- Rune FITS-BINTABLE Codec (`writeIndex`, `readIndex`) ---- *)

  fun mkSimpleColSpec (name : string, ct : FitsTable.col_type, rep : FitsTable.repeat) : FitsTable.column_spec = {
    name = name,
    colType = ct,
    repeat = rep,
    tdim = NONE,
    unit = NONE,
    tscale = NONE,
    tzero = NONE,
    tnull = NONE,
    tdisp = NONE,
    comment = NONE
  }

  fun writeIndex (idx : quad_index, sink : ByteSink.sink) : unit =
    let
      val info = #info idx
      val stars = #stars idx
      val quads = #quads idx
      val hash64 = computeIndexHash (
        #name info, #healpixNside info, #scaleLoArcmin info, #scaleHiArcmin info,
        stars, quads)
      val hashHex = Word64.fmt StringCvt.HEX hash64
      val primHdr = Fits.headerFromCards [
        Fits.KeyCard {keyword = "FORMAT", value = Fits.ValString "rune-quad-v1", comment = SOME "Rune geometric quad index"},
        Fits.KeyCard {keyword = "INDEXID", value = Fits.ValString (#name info), comment = SOME "Index name"},
        Fits.KeyCard {keyword = "NSIDE", value = Fits.ValInt (IntInf.fromInt (#healpixNside info)), comment = SOME "HEALPix Nside"},
        Fits.KeyCard {keyword = "SCALELO", value = Fits.ValReal (#scaleLoArcmin info), comment = SOME "Minimum quad scale (arcmin)"},
        Fits.KeyCard {keyword = "SCALEHI", value = Fits.ValReal (#scaleHiArcmin info), comment = SOME "Maximum quad scale (arcmin)"},
        Fits.KeyCard {keyword = "QUADHASH", value = Fits.ValString hashHex, comment = SOME "Xxh64 index integrity hash"}
      ]
      val primHdu = Fits.primaryHdu (primHdr, NONE)

      val starsTbl = FitsTable.fromColumns [
        {spec = mkSimpleColSpec ("ID", FitsTable.ColInt64, FitsTable.Fixed 1),
         cells = Vector.map (fn (s : catalog_star) => FitsTable.Int64Cell (Vector.fromList [#id s])) stars},
        {spec = mkSimpleColSpec ("RA", FitsTable.ColFloat64, FitsTable.Fixed 1),
         cells = Vector.map (fn (s : catalog_star) => FitsTable.Float64Cell (Vector.fromList [#raDeg s])) stars},
        {spec = mkSimpleColSpec ("DEC", FitsTable.ColFloat64, FitsTable.Fixed 1),
         cells = Vector.map (fn (s : catalog_star) => FitsTable.Float64Cell (Vector.fromList [#decDeg s])) stars},
        {spec = mkSimpleColSpec ("MAG", FitsTable.ColFloat64, FitsTable.Fixed 1),
         cells = Vector.map (fn (s : catalog_star) => FitsTable.Float64Cell (Vector.fromList [#mag s])) stars}
      ]
      val starsHdu = Fits.binTableHdu (SOME "STARS", Fits.emptyHeader, starsTbl)

      val quadsTbl = FitsTable.fromColumns [
        {spec = mkSimpleColSpec ("STARS", FitsTable.ColInt32, FitsTable.Fixed 4),
         cells = Vector.map (fn (q : quad_rec) =>
           FitsTable.Int32Cell (Vector.fromList [
             Int32.fromInt (#iA q), Int32.fromInt (#iB q),
             Int32.fromInt (#iC q), Int32.fromInt (#iD q)
           ])) quads},
        {spec = mkSimpleColSpec ("CODE", FitsTable.ColFloat64, FitsTable.Fixed 4),
         cells = Vector.map (fn (q : quad_rec) =>
           FitsTable.Float64Cell (Vector.fromList [#c0 q, #c1 q, #c2 q, #c3 q])) quads}
      ]
      val quadsHdu = Fits.binTableHdu (SOME "QUADS", Fits.emptyHeader, quadsTbl)

      val doc = Vector.fromList [primHdu, starsHdu, quadsHdu]
      val wOpts : Fits.write_options = {writeChecksums = true, gzipOutput = false}
    in
      Fits.writeSink wOpts (doc, sink)
    end

  fun summaryUpperExtname (s : Fits.hdu_summary) : string option =
    case #extname s of
      SOME nm => SOME (String.map Char.toUpper nm)
    | NONE => NONE

  fun findSummaryExt (summaries : Fits.hdu_summary vector, name : string) : Fits.hdu_summary option =
    let
      val target = String.map Char.toUpper name
      val n = Vector.length summaries
      fun loop i =
        if i >= n then NONE
        else
          let val s = Vector.sub (summaries, i)
          in
            case summaryUpperExtname s of
              SOME nm => if nm = target then SOME s else loop (i + 1)
            | NONE => loop (i + 1)
          end
    in
      loop 0
    end

  fun checkSummaryTableLimits (ctx : string, lim : AstroError.limits, s : Fits.hdu_summary, isStarTable : bool) : unit =
    let
      val hdr = #header s
      val () =
        if #dataBytes s > #maxFileBytes lim then
          limitErr (ctx, "HDU data size exceeds limits.maxFileBytes")
        else ()
      val naxis2Opt = Fits.getInt64 (hdr, "NAXIS2")
      val naxis1Opt = Fits.getInt64 (hdr, "NAXIS1")
      val () =
        case naxis2Opt of
          NONE => ()
        | SOME r =>
            if r < 0 then formatErr (ctx, "negative NAXIS2")
            else if Int64.toLarge r > IntInf.fromInt (#maxTableRows lim) then
              limitErr (ctx, "NAXIS2 exceeds limits.maxTableRows")
            else if isStarTable andalso Int64.toLarge r > IntInf.fromInt (#maxSources lim) then
              limitErr (ctx, "star table rows exceed limits.maxSources")
            else ()
      val () =
        case (naxis1Opt, naxis2Opt) of
          (SOME r1, SOME r2) =>
            if r1 < 0 orelse r2 < 0 then formatErr (ctx, "negative NAXIS1/NAXIS2")
            else if IntInf.* (Int64.toLarge r1, Int64.toLarge r2) > #maxFileBytes lim then
              limitErr (ctx, "table byte count exceeds limits.maxFileBytes")
            else ()
        | _ => ()
    in
      ()
    end

  fun readIndex (lim : AstroError.limits) (src : ByteSource.source) : quad_index =
    let
      val ctx = "AstroSolve.readIndex"
      val () = AstroError.validateLimits lim
      val opts : Fits.read_options = {
        limits = lim,
        strict = false,
        verifyChecksums = true,
        autoGunzip = true,
        decompressTiles = true
      }
      val summaries = Fits.inspectSource opts src
      val () =
        if Vector.length summaries = 0 then
          formatErr (ctx, "empty FITS file")
        else ()
      val primSummary = Vector.sub (summaries, 0)
      val primHdr = #header primSummary
      val fmt =
        case Fits.getString (primHdr, "FORMAT") of
          SOME f => f
        | NONE => formatErr (ctx, "missing FORMAT keyword in primary header")
      val () =
        if fmt <> "rune-quad-v1" then
          formatErr (ctx, "unsupported quad index format '" ^ fmt ^ "'")
        else ()
      val idxName =
        case Fits.getString (primHdr, "INDEXID") of
          SOME s => s
        | NONE =>
            (case Fits.getInt (primHdr, "INDEXID") of
               SOME k => Int.toString k
             | NONE => "unnamed")
      val nside =
        case Fits.getInt (primHdr, "NSIDE") of
          SOME n =>
            (case Healpix.nsideToOrder (Int64.fromInt n) of
               SOME _ => n
             | NONE => formatErr (ctx, "invalid HEALPix NSIDE"))
        | NONE => formatErr (ctx, "missing NSIDE keyword")
      val scaleLo =
        case Fits.getReal (primHdr, "SCALELO") of
          SOME r => if Real.isFinite r andalso r > 0.0 then r else formatErr (ctx, "invalid SCALELO")
        | NONE => formatErr (ctx, "missing SCALELO")
      val scaleHi =
        case Fits.getReal (primHdr, "SCALEHI") of
          SOME r => if Real.isFinite r andalso r > scaleLo then r else formatErr (ctx, "invalid SCALEHI")
        | NONE => formatErr (ctx, "missing SCALEHI")

      val starsSummary =
        case findSummaryExt (summaries, "STARS") of
          SOME s => s
        | NONE => formatErr (ctx, "missing STARS extension")
      val quadsSummary =
        case findSummaryExt (summaries, "QUADS") of
          SOME s => s
        | NONE => formatErr (ctx, "missing QUADS extension")

      val () = checkSummaryTableLimits (ctx, lim, starsSummary, true)
      val () = checkSummaryTableLimits (ctx, lim, quadsSummary, false)

      val starsTbl =
        case #data (Fits.readHduFromSource opts (src, starsSummary)) of
          Fits.TableData t => t
        | _ => formatErr (ctx, "STARS extension is not a table")
      val quadsTbl =
        case #data (Fits.readHduFromSource opts (src, quadsSummary)) of
          Fits.TableData t => t
        | _ => formatErr (ctx, "QUADS extension is not a table")

      val nStars = FitsTable.nrows starsTbl
      val () =
        if nStars > #maxSources lim then
          limitErr (ctx, "star count exceeds limits.maxSources")
        else ()
      val idVec = FitsTable.getInt64s (starsTbl, "ID")
      val raVec = FitsTable.getReals (starsTbl, "RA")
      val decVec = FitsTable.getReals (starsTbl, "DEC")
      val magVec = FitsTable.getReals (starsTbl, "MAG")
      val stars = Vector.tabulate (nStars, fn i =>
        let
          val idv =
            case Vector.sub (idVec, i) of
              SOME v => v
            | NONE => formatErr (ctx, "null star ID")
          val rav =
            case Vector.sub (raVec, i) of
              SOME v => if Real.isFinite v then v else formatErr (ctx, "non-finite RA")
            | NONE => formatErr (ctx, "null RA")
          val decv =
            case Vector.sub (decVec, i) of
              SOME v => if Real.isFinite v andalso v >= ~90.0 andalso v <= 90.0 then v
                        else formatErr (ctx, "invalid DEC")
            | NONE => formatErr (ctx, "null DEC")
          val magv =
            case Vector.sub (magVec, i) of
              SOME v => if Real.isFinite v then v else formatErr (ctx, "non-finite MAG")
            | NONE => formatErr (ctx, "null MAG")
        in
          {id = idv, raDeg = rav, decDeg = decv, mag = magv}
        end)

      val ux = Vector.tabulate (nStars, fn i => #1 (radecToUnit (#raDeg (Vector.sub (stars, i)), #decDeg (Vector.sub (stars, i)))))
      val uy = Vector.tabulate (nStars, fn i => #2 (radecToUnit (#raDeg (Vector.sub (stars, i)), #decDeg (Vector.sub (stars, i)))))
      val uz = Vector.tabulate (nStars, fn i => #3 (radecToUnit (#raDeg (Vector.sub (stars, i)), #decDeg (Vector.sub (stars, i)))))

      val nQuads = FitsTable.nrows quadsTbl
      val starCol = FitsTable.getColumn (quadsTbl, "STARS")
      val codeCol = FitsTable.getColumn (quadsTbl, "CODE")

      fun extractQuadRow i =
        let
          val (iA, iB, iC, iD) =
            case Vector.sub (starCol, i) of
              FitsTable.Int32Cell v =>
                if Vector.length v = 4 then
                  (Int32.toInt (Vector.sub (v, 0)), Int32.toInt (Vector.sub (v, 1)),
                   Int32.toInt (Vector.sub (v, 2)), Int32.toInt (Vector.sub (v, 3)))
                else formatErr (ctx, "STARS cell must have length 4")
            | FitsTable.Int64Cell v =>
                if Vector.length v = 4 then
                  (Int64.toInt (Vector.sub (v, 0)), Int64.toInt (Vector.sub (v, 1)),
                   Int64.toInt (Vector.sub (v, 2)), Int64.toInt (Vector.sub (v, 3)))
                else formatErr (ctx, "STARS cell must have length 4")
            | _ => formatErr (ctx, "invalid STARS column type in QUADS")
          val () =
            if iA < 0 orelse iA >= nStars orelse iB < 0 orelse iB >= nStars
               orelse iC < 0 orelse iC >= nStars orelse iD < 0 orelse iD >= nStars then
              outOfRangeErr (ctx, "quad star index out of bounds")
            else if iA = iB orelse iA = iC orelse iA = iD orelse iB = iC orelse iB = iD orelse iC = iD then
              formatErr (ctx, "duplicate star index in quad")
            else ()
          val (c0, c1, c2, c3) =
            case Vector.sub (codeCol, i) of
              FitsTable.Float64Cell v =>
                if Vector.length v = 4 then
                  (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2), Vector.sub (v, 3))
                else formatErr (ctx, "CODE cell must have length 4")
            | FitsTable.Float32Cell v =>
                if Vector.length v = 4 then
                  (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2), Vector.sub (v, 3))
                else formatErr (ctx, "CODE cell must have length 4")
            | _ => formatErr (ctx, "invalid CODE column type in QUADS")
          val () =
            if not (Real.isFinite c0 andalso Real.isFinite c1 andalso Real.isFinite c2 andalso Real.isFinite c3) then
              formatErr (ctx, "non-finite quad code")
            else ()
          val abSep = unitSepRad (
            Vector.sub (ux, iA), Vector.sub (uy, iA), Vector.sub (uz, iA),
            Vector.sub (ux, iB), Vector.sub (uy, iB), Vector.sub (uz, iB))
          val msx = Vector.sub (ux, iA) + Vector.sub (ux, iB)
          val msy = Vector.sub (uy, iA) + Vector.sub (uy, iB)
          val msz = Vector.sub (uz, iA) + Vector.sub (uz, iB)
          val msn = Math.sqrt (msx * msx + msy * msy + msz * msz)
          val (mx, my, mz) = if msn > 1.0e~12 then (msx / msn, msy / msn, msz / msn) else (1.0, 0.0, 0.0)
        in
          {
            iA = iA, iB = iB, iC = iC, iD = iD,
            c0 = c0, c1 = c1, c2 = c2, c3 = c3,
            scaleRad = abSep,
            mx = mx, my = my, mz = mz
          }
        end

      val quads = Vector.tabulate (nQuads, extractQuadRow)
      val () =
        case Fits.getString (primHdr, "QUADHASH") of
          NONE => ()
        | SOME expectedHex =>
            let
              val actual = computeIndexHash (idxName, nside, scaleLo, scaleHi, stars, quads)
              val actualHex = Word64.fmt StringCvt.HEX actual
            in
              if String.map Char.toUpper actualHex <> String.map Char.toUpper expectedHex then
                checksumErr (ctx, "QUADHASH mismatch on index '" ^ idxName ^ "'")
              else ()
            end
    in
      {
        info = {
          name = idxName,
          format = fmt,
          healpixNside = nside,
          scaleLoArcmin = scaleLo,
          scaleHiArcmin = scaleHi,
          starCount = nStars,
          quadCount = nQuads
        },
        stars = stars,
        ux = ux,
        uy = uy,
        uz = uz,
        starTree = buildStarKdTree (ux, uy, uz),
        quads = quads,
        quadTree = buildQuadKdTree quads
      }
    end

  (* ---- Upstream astrometry.net FITS Index Reader ---- *)

  fun readAstrometryNetIndex (lim : AstroError.limits) (src : ByteSource.source) : quad_index =
    let
      val ctx = "AstroSolve.readAstrometryNetIndex"
      val () = AstroError.validateLimits lim
      val opts : Fits.read_options = {
        limits = lim,
        strict = false,
        verifyChecksums = false,
        autoGunzip = true,
        decompressTiles = true
      }
      val summaries = Fits.inspectSource opts src
      val nHdus = Vector.length summaries
      val () =
        if nHdus = 0 then formatErr (ctx, "empty FITS file")
        else if nHdus > #maxHdus lim then limitErr (ctx, "HDU count exceeds limits.maxHdus")
        else ()

      (* Pre-allocation DoS and dimension validation across ALL HDU summaries *)
      fun preValidateSummary (s : Fits.hdu_summary) =
        let
          val hdr = #header s
          val ext = summaryUpperExtname s
          val isKdtree =
            case ext of
              SOME nm =>
                String.isPrefix "KDTREE" nm orelse nm = "STARS" orelse nm = "TAGALONG"
            | NONE => false
          val isQuadOrCode =
            case ext of
              SOME nm => nm = "QUADS" orelse nm = "CODES"
            | NONE => false
          val () =
            if #dataBytes s > #maxFileBytes lim then
              limitErr (ctx, "HDU payload exceeds limits.maxFileBytes")
            else ()
          val naxis = getOpt (Fits.getInt (hdr, "NAXIS"), 0)
          val () =
            if naxis < 0 orelse naxis > #maxAxes lim then
              limitErr (ctx, "NAXIS out of limits")
            else ()
          val naxis1 = getOpt (Fits.getInt64 (hdr, "NAXIS1"), 0)
          val naxis2 = getOpt (Fits.getInt64 (hdr, "NAXIS2"), 0)
          val () =
            if naxis >= 2 andalso (naxis1 < 0 orelse naxis2 < 0) then
              formatErr (ctx, "negative NAXIS1/NAXIS2")
            else ()
          val elemCount = IntInf.* (Int64.toLarge naxis1, Int64.toLarge naxis2)
          val () =
            if elemCount > #maxFileBytes lim then
              limitErr (ctx, "HDU byte size exceeds limits.maxFileBytes")
            else ()
          val () =
            case Fits.getInt64 (hdr, "PCOUNT") of
              SOME pc =>
                if pc < 0 then formatErr (ctx, "negative PCOUNT")
                else if Int64.toLarge pc > #maxHeapBytes lim then
                  limitErr (ctx, "PCOUNT exceeds limits.maxHeapBytes")
                else ()
            | NONE => ()
          val () =
            case Fits.getInt (hdr, "TFIELDS") of
              SOME tf =>
                if tf < 0 orelse tf > #maxTableCols lim then
                  limitErr (ctx, "TFIELDS exceeds limits.maxTableCols")
                else ()
            | NONE => ()
          val () =
            case Fits.getInt (hdr, "KDT_NDIM") of
              SOME nd =>
                if nd <= 0 then formatErr (ctx, "KDT_NDIM must be positive")
                else if nd > 16 then limitErr (ctx, "KDT_NDIM exceeds supported dimension bound")
                else ()
            | NONE =>
                (case Fits.getInt (hdr, "NDIM") of
                   SOME nd =>
                     if nd <= 0 then formatErr (ctx, "NDIM must be positive")
                     else if nd > 16 then limitErr (ctx, "NDIM exceeds supported dimension bound")
                     else ()
                 | NONE => ())
          val () =
            case Fits.getInt64 (hdr, "KDT_NDAT") of
              SOME ndat =>
                if ndat < 0 then formatErr (ctx, "negative KDT_NDAT")
                else if Int64.toLarge ndat > IntInf.fromInt (#maxSources lim) then
                  limitErr (ctx, "KDT_NDAT exceeds limits.maxSources")
                else ()
            | NONE =>
                (case Fits.getInt64 (hdr, "NDATA") of
                   SOME ndat =>
                     if ndat < 0 then formatErr (ctx, "negative NDATA")
                     else if Int64.toLarge ndat > IntInf.fromInt (#maxSources lim) then
                       limitErr (ctx, "NDATA exceeds limits.maxSources")
                     else ()
                 | NONE => ())
          val () =
            case Fits.getInt64 (hdr, "KDT_NNOD") of
              SOME nnod =>
                if nnod < 0 then formatErr (ctx, "negative KDT_NNOD")
                else if Int64.toLarge nnod > IntInf.* (2, IntInf.fromInt (#maxSources lim)) then
                  limitErr (ctx, "KDT_NNOD exceeds limits.maxSources bound")
                else ()
            | NONE =>
                (case Fits.getInt64 (hdr, "NNODES") of
                   SOME nnod =>
                     if nnod < 0 then formatErr (ctx, "negative NNODES")
                     else if Int64.toLarge nnod > IntInf.* (2, IntInf.fromInt (#maxSources lim)) then
                       limitErr (ctx, "NNODES exceeds limits.maxSources bound")
                     else ()
                 | NONE => ())
          val () =
            if isKdtree then (
              if Int64.toLarge naxis2 > IntInf.fromInt (#maxSources lim) then
                limitErr (ctx, "KDTREE/STARS row count exceeds limits.maxSources")
              else if Int64.toLarge naxis2 > IntInf.fromInt (#maxTableRows lim) then
                limitErr (ctx, "KDTREE/STARS row count exceeds limits.maxTableRows")
              else ()
            ) else if isQuadOrCode then (
              if Int64.toLarge naxis2 > IntInf.fromInt (#maxTableRows lim) then
                limitErr (ctx, "QUADS/CODES row count exceeds limits.maxTableRows")
              else ()
            ) else ()
          (* Validate TFORM1 repeat counts on KDTREE extensions before reading *)
          val () =
            if isKdtree then
              case Fits.getString (hdr, "TFORM1") of
                SOME tf =>
                  let val (_, rep) = FitsTable.parseTform tf
                  in
                    case rep of
                      FitsTable.Fixed r =>
                        if r > 64 andalso IntInf.* (IntInf.fromInt r, Int64.toLarge naxis2) > #maxElements lim then
                          limitErr (ctx, "KDTREE TFORM1 element count exceeds limits.maxElements")
                        else ()
                    | _ => ()
                  end
              | NONE => ()
            else ()
        in
          ()
        end

      val () = Vector.app preValidateSummary summaries

      (* Helper to collect all summaries matching an EXTNAME *)
      fun findAllExt (name : string) : Fits.hdu_summary list =
        let
          val target = String.map Char.toUpper name
          fun loop (i, acc) =
            if i >= nHdus then List.rev acc
            else
              let val s = Vector.sub (summaries, i)
              in
                case summaryUpperExtname s of
                  SOME nm => if nm = target then loop (i + 1, s :: acc) else loop (i + 1, acc)
                | NONE => loop (i + 1, acc)
              end
        in
          loop (0, [])
        end

      fun headerCardInAny (key : string) : Fits.card_value option =
        let
          fun loop i =
            if i >= nHdus then NONE
            else
              case Fits.getCard (#header (Vector.sub (summaries, i)), key) of
                SOME (v, _) => SOME v
              | NONE => loop (i + 1)
        in
          loop 0
        end

      fun anyHeaderString key =
        case headerCardInAny key of
          SOME (Fits.ValString s) => SOME s
        | _ => NONE

      fun anyHeaderInt key =
        case headerCardInAny key of
          SOME (Fits.ValInt n) => SOME (IntInf.toInt n)
        | _ => NONE

      fun anyHeaderReal key =
        case headerCardInAny key of
          SOME (Fits.ValReal r) => SOME r
        | SOME (Fits.ValInt n) => SOME (Real.fromLargeInt n)
        | _ => NONE

      (* Extract table/array rows from a BINTABLE or 2D IMAGE HDU *)
      fun extractFloatVectors (h : Fits.hdu, expectedCols : int, colNames : string list) : real vector vector =
        case #data h of
          Fits.TableData tbl =>
            let
              val nr = FitsTable.nrows tbl
              val nc = FitsTable.ncols tbl
              fun findCol [] = NONE
                | findCol (nm :: rest) =
                    case FitsTable.columnIndex (tbl, nm) of
                      SOME _ => SOME nm
                    | NONE => findCol rest
              val targetColOpt =
                case findCol colNames of
                  SOME nm => SOME nm
                | NONE =>
                    if nc = 1 then
                      (case FitsTable.schema tbl of sp :: _ => SOME (#name sp) | [] => NONE)
                    else NONE
            in
              case targetColOpt of
                SOME nm =>
                  let
                    val col = FitsTable.getColumn (tbl, nm)
                  in
                    Vector.tabulate (nr, fn r =>
                      case Vector.sub (col, r) of
                        FitsTable.Float64Cell v => v
                      | FitsTable.Float32Cell v => v
                      | FitsTable.Int32Cell v => Vector.map (fn x => Real.fromLargeInt (Int32.toLarge x)) v
                      | FitsTable.Int16Cell v => Vector.map Real.fromInt v
                      | _ => formatErr (ctx, "unexpected vector column type in '" ^ nm ^ "'"))
                  end
              | NONE =>
                  (* Maybe split scalar columns *)
                  if nc >= expectedCols then
                    let
                      val specs = FitsTable.schema tbl
                      val cols = List.take (specs, expectedCols)
                      val realsCols = List.map (fn sp => FitsTable.getReals (tbl, #name sp)) cols
                    in
                      Vector.tabulate (nr, fn r =>
                        Vector.fromList (List.map (fn rv =>
                          case Vector.sub (rv, r) of
                            SOME x => x
                          | NONE => formatErr (ctx, "null numeric entry in astrometry.net table")) realsCols))
                    end
                  else formatErr (ctx, "missing expected vector column")
            end
        | Fits.ImageData arr =>
            (case FitsArray.shape arr of
               [w, hRows] =>
                 if w <> expectedCols then
                   formatErr (ctx, "IMAGE width does not match expected dimension")
                 else
                   Vector.tabulate (hRows, fn r =>
                     Vector.tabulate (w, fn c => FitsArray.getPhysical2d (arr, c, r)))
             | _ => formatErr (ctx, "expected 2D IMAGE for astrometry.net table"))
        | _ => formatErr (ctx, "HDU has no table or image payload")

      fun extractIntVectors (h : Fits.hdu, expectedCols : int, colNames : string list) : int vector vector =
        case #data h of
          Fits.TableData tbl =>
            let
              val nr = FitsTable.nrows tbl
              val nc = FitsTable.ncols tbl
              fun findCol [] = NONE
                | findCol (nm :: rest) =
                    case FitsTable.columnIndex (tbl, nm) of
                      SOME _ => SOME nm
                    | NONE => findCol rest
              val targetColOpt =
                case findCol colNames of
                  SOME nm => SOME nm
                | NONE =>
                    if nc = 1 then
                      (case FitsTable.schema tbl of sp :: _ => SOME (#name sp) | [] => NONE)
                    else NONE
            in
              case targetColOpt of
                SOME nm =>
                  let
                    val col = FitsTable.getColumn (tbl, nm)
                  in
                    Vector.tabulate (nr, fn r =>
                      case Vector.sub (col, r) of
                        FitsTable.Int32Cell v => Vector.map Int32.toInt v
                      | FitsTable.Int64Cell v => Vector.map Int64.toInt v
                      | FitsTable.Int16Cell v => v
                      | FitsTable.ByteCell v => Vector.tabulate (Word8Vector.length v, fn k => Word8.toInt (Word8Vector.sub (v, k)))
                      | _ => formatErr (ctx, "unexpected integer vector column type in '" ^ nm ^ "'"))
                  end
              | NONE =>
                  if nc >= expectedCols then
                    let
                      val specs = FitsTable.schema tbl
                      val cols = List.take (specs, expectedCols)
                      val intCols = List.map (fn sp => FitsTable.getInt64s (tbl, #name sp)) cols
                    in
                      Vector.tabulate (nr, fn r =>
                        Vector.fromList (List.map (fn iv =>
                          case Vector.sub (iv, r) of
                            SOME x => Int64.toInt x
                          | NONE => formatErr (ctx, "null integer entry in astrometry.net table")) intCols))
                    end
                  else formatErr (ctx, "missing expected integer column")
            end
        | Fits.ImageData arr =>
            (case FitsArray.shape arr of
               [w, hRows] =>
                 if w <> expectedCols then
                   formatErr (ctx, "IMAGE width does not match expected columns")
                 else
                   Vector.tabulate (hRows, fn r =>
                     Vector.tabulate (w, fn c =>
                       Int64.toInt (FitsArray.getRawInt64 (arr, [c, r]))))
             | _ => formatErr (ctx, "expected 2D IMAGE for integer array"))
        | _ => formatErr (ctx, "HDU has no table or image payload")

      (* Validate KDTREE_LR, KDTREE_SPLIT, KDTREE_BB extensions if present *)
      fun validateAuxKdExt (s : Fits.hdu_summary) : unit =
        let
          val h = Fits.readHduFromSource opts (src, s)
          val ext = getOpt (summaryUpperExtname s, "")
        in
          case #data h of
            Fits.TableData tbl =>
              let
                val nr = FitsTable.nrows tbl
                val () =
                  if nr > 2 * #maxSources lim then
                    limitErr (ctx, ext ^ " rows exceed limits.maxSources")
                  else ()
              in
                case FitsTable.schema tbl of
                  sp :: _ =>
                    let
                      val col = FitsTable.getColumn (tbl, #name sp)
                      fun checkFiniteVec v =
                        Vector.app (fn x =>
                          if Real.isFinite x then ()
                          else formatErr (ctx, "non-finite value in " ^ ext)) v
                    in
                      if ext = "KDTREE_SPLIT" orelse ext = "KDTREE_BB" then
                        Vector.app (fn cell =>
                          case cell of
                            FitsTable.Float64Cell v => checkFiniteVec v
                          | FitsTable.Float32Cell v => checkFiniteVec v
                          | _ => ()) col
                      else if ext = "KDTREE_LR" then
                        Vector.app (fn cell =>
                          case cell of
                            FitsTable.Int32Cell v =>
                              Vector.app (fn x =>
                                if Int32.toInt x < ~1 then formatErr (ctx, "invalid negative index in KDTREE_LR")
                                else ()) v
                          | FitsTable.Int64Cell v =>
                              Vector.app (fn x =>
                                if x < ~1 then formatErr (ctx, "invalid negative index in KDTREE_LR")
                                else ()) v
                          | _ => ()) col
                      else ()
                    end
                | [] => ()
              end
          | Fits.ImageData arr =>
              if FitsArray.length arr > 4 * #maxSources lim then
                limitErr (ctx, ext ^ " size exceeds limits.maxSources")
              else ()
          | _ => ()
        end

      val () = List.app validateAuxKdExt (findAllExt "KDTREE_LR")
      val () = List.app validateAuxKdExt (findAllExt "KDTREE_SPLIT")
      val () = List.app validateAuxKdExt (findAllExt "KDTREE_BB")

      (* Load STARS: either from STARS BINTABLE or 3D KDTREE_DATA *)
      val kdtreeDataSums = findAllExt "KDTREE_DATA"
      fun isStarKdSummary (s : Fits.hdu_summary) =
        let val hdr = #header s
        in
          case Fits.getString (hdr, "KDT_NAME") of
            SOME nm => String.map Char.toUpper nm = "STARS"
          | NONE =>
              (case Fits.getInt (hdr, "KDT_NDIM") of
                 SOME 3 => true
               | _ => Fits.getInt (hdr, "NDIM") = SOME 3)
        end
      fun isCodeKdSummary (s : Fits.hdu_summary) =
        let val hdr = #header s
        in
          case Fits.getString (hdr, "KDT_NAME") of
            SOME nm => String.map Char.toUpper nm = "CODES"
          | NONE =>
              (case Fits.getInt (hdr, "KDT_NDIM") of
                 SOME 4 => true
               | _ => Fits.getInt (hdr, "NDIM") = SOME 4)
        end

      val tagalongMagOpt : real vector option =
        case findAllExt "TAGALONG" of
          s :: _ =>
            (case #data (Fits.readHduFromSource opts (src, s)) of
               Fits.TableData tbl =>
                 (case FitsTable.columnIndex (tbl, "MAG") of
                    SOME _ =>
                      SOME (Vector.map (fn x => getOpt (x, 0.0)) (FitsTable.getReals (tbl, "MAG")))
                  | NONE => NONE)
             | _ => NONE)
        | [] => NONE

      val stars : catalog_star vector =
        case findAllExt "STARS" of
          s :: _ =>
            (case #data (Fits.readHduFromSource opts (src, s)) of
               Fits.TableData tbl =>
                 let
                   val nr = FitsTable.nrows tbl
                   val () = if nr > #maxSources lim then limitErr (ctx, "STARS exceeds maxSources") else ()
                 in
                   case (FitsTable.columnIndex (tbl, "RA"), FitsTable.columnIndex (tbl, "DEC")) of
                     (SOME _, SOME _) =>
                       let
                         val ras = FitsTable.getReals (tbl, "RA")
                         val decs = FitsTable.getReals (tbl, "DEC")
                         val magsOpt =
                           case FitsTable.columnIndex (tbl, "MAG") of
                             SOME _ => SOME (FitsTable.getReals (tbl, "MAG"))
                           | NONE => NONE
                         val idsOpt =
                           case FitsTable.columnIndex (tbl, "ID") of
                             SOME _ => SOME (FitsTable.getInt64s (tbl, "ID"))
                           | NONE => NONE
                       in
                         Vector.tabulate (nr, fn i =>
                           let
                             val ra = case Vector.sub (ras, i) of SOME x => x | NONE => formatErr (ctx, "null RA in STARS")
                             val dec = case Vector.sub (decs, i) of SOME x => x | NONE => formatErr (ctx, "null DEC in STARS")
                             val _ = ensureFinite (ctx, "RA", ra)
                             val _ = ensureFinite (ctx, "DEC", dec)
                             val () = if dec < ~90.0 orelse dec > 90.0 then formatErr (ctx, "DEC out of range in STARS") else ()
                             val mag =
                               case magsOpt of
                                 SOME mv => getOpt (Vector.sub (mv, i), 0.0)
                               | NONE =>
                                   (case tagalongMagOpt of
                                      SOME tmv => if i < Vector.length tmv then Vector.sub (tmv, i) else 0.0
                                    | NONE => 0.0)
                             val idv =
                               case idsOpt of
                                 SOME iv => getOpt (Vector.sub (iv, i), Int64.fromInt i)
                               | NONE => Int64.fromInt i
                           in
                             {id = idv, raDeg = ra, decDeg = dec, mag = mag}
                           end)
                       end
                   | _ =>
                       (* STARS HDU may store 3D unit vectors directly *)
                       let
                         val vecs = extractFloatVectors ({kind = Fits.BinTableExt, header = #header s, data = Fits.TableData tbl}, 3, ["DATA", "XYZ", "POS"])
                       in
                         Vector.tabulate (Vector.length vecs, fn i =>
                           let
                             val v = Vector.sub (vecs, i)
                             val _ = if Vector.length v <> 3 then formatErr (ctx, "expected 3D star vector") else ()
                             val (ra, dec) = unitToRadec (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2))
                             val mag =
                               case tagalongMagOpt of
                                 SOME tmv => if i < Vector.length tmv then Vector.sub (tmv, i) else 0.0
                               | NONE => 0.0
                           in
                             {id = Int64.fromInt i, raDeg = ra, decDeg = dec, mag = mag}
                           end)
                       end
                 end
             | Fits.ImageData arr =>
                 let
                   val vecs = extractFloatVectors ({kind = Fits.ImageExt, header = #header s, data = Fits.ImageData arr}, 3, [])
                 in
                   Vector.tabulate (Vector.length vecs, fn i =>
                     let
                       val v = Vector.sub (vecs, i)
                       val (ra, dec) = unitToRadec (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2))
                     in
                       {id = Int64.fromInt i, raDeg = ra, decDeg = dec, mag = 0.0}
                     end)
                 end
             | _ => formatErr (ctx, "unsupported STARS extension type"))
        | [] =>
            (case List.find isStarKdSummary kdtreeDataSums of
               SOME s =>
                 let
                   val hdr = #header s
                   val h = Fits.readHduFromSource opts (src, s)
                   val vecs = extractFloatVectors (h, 3, ["DATA", "KDTREE_DATA", "XYZ"])
                   val n = Vector.length vecs
                   val () = if n > #maxSources lim then limitErr (ctx, "KDTREE_DATA stars exceed maxSources") else ()
                   fun optScale (dimIdx) =
                     let val k = Int.toString dimIdx
                     in (getOpt (Fits.getReal (hdr, "KDT_MIN" ^ k), 0.0),
                         getOpt (Fits.getReal (hdr, "KDT_SCA" ^ k), 1.0))
                     end
                   val hasQuant = isSome (Fits.getReal (hdr, "KDT_SCA0"))
                   val (mn0, sc0) = optScale 0
                   val (mn1, sc1) = optScale 1
                   val (mn2, sc2) = optScale 2
                 in
                   Vector.tabulate (n, fn i =>
                     let
                       val v = Vector.sub (vecs, i)
                       val _ = if Vector.length v <> 3 then formatErr (ctx, "KDTREE_DATA star vector must have 3 dims") else ()
                       val x0 = Vector.sub (v, 0)
                       val y0 = Vector.sub (v, 1)
                       val z0 = Vector.sub (v, 2)
                       val _ =
                         if Real.isFinite x0 andalso Real.isFinite y0 andalso Real.isFinite z0 then ()
                         else formatErr (ctx, "non-finite star coordinate in KDTREE_DATA")
                       val (x, y, z) =
                         if hasQuant then (mn0 + sc0 * x0, mn1 + sc1 * y0, mn2 + sc2 * z0)
                         else (x0, y0, z0)
                       val (ra, dec) = unitToRadec (x, y, z)
                       val mag =
                         case tagalongMagOpt of
                           SOME tmv => if i < Vector.length tmv then Vector.sub (tmv, i) else 0.0
                         | NONE => 0.0
                     in
                       {id = Int64.fromInt i, raDeg = ra, decDeg = dec, mag = mag}
                     end)
                 end
             | NONE => formatErr (ctx, "missing STARS and 3D KDTREE_DATA extensions"))

      val nStars = Vector.length stars
      val ux = Vector.tabulate (nStars, fn i => #1 (radecToUnit (#raDeg (Vector.sub (stars, i)), #decDeg (Vector.sub (stars, i)))))
      val uy = Vector.tabulate (nStars, fn i => #2 (radecToUnit (#raDeg (Vector.sub (stars, i)), #decDeg (Vector.sub (stars, i)))))
      val uz = Vector.tabulate (nStars, fn i => #3 (radecToUnit (#raDeg (Vector.sub (stars, i)), #decDeg (Vector.sub (stars, i)))))

      (* Load QUADS *)
      val quadIdxVecs : int vector vector =
        case findAllExt "QUADS" of
          s :: _ =>
            let val h = Fits.readHduFromSource opts (src, s)
            in extractIntVectors (h, 4, ["STARS", "QUAD", "QUADS", "INDICES"]) end
        | [] => formatErr (ctx, "missing QUADS extension")

      val nQuads = Vector.length quadIdxVecs

      (* Load CODES (either CODES extension, 4D KDTREE_DATA, or derive from QUADS) *)
      val codeVecsOpt : real vector vector option =
        case findAllExt "CODES" of
          s :: _ =>
            let
              val h = Fits.readHduFromSource opts (src, s)
              val vecs = extractFloatVectors (h, 4, ["CODE", "CODES", "DATA"])
            in
              if Vector.length vecs <> nQuads then
                formatErr (ctx, "CODES row count does not match QUADS row count")
              else SOME vecs
            end
        | [] =>
            (case List.find isCodeKdSummary kdtreeDataSums of
               SOME s =>
                 let
                   val h = Fits.readHduFromSource opts (src, s)
                   val vecs = extractFloatVectors (h, 4, ["DATA", "KDTREE_DATA", "CODE", "CODES"])
                 in
                   if Vector.length vecs <> nQuads then
                     formatErr (ctx, "4D KDTREE_DATA row count does not match QUADS row count")
                   else
                     (* Reorder via KDTREE_PERM if present *)
                     (case findAllExt "KDTREE_PERM" of
                        ps :: _ =>
                          let
                            val ph = Fits.readHduFromSource opts (src, ps)
                            val pVecs = extractIntVectors (ph, 1, ["PERM", "DATA", "KDTREE_PERM"])
                          in
                            if Vector.length pVecs = nQuads then
                              let
                                val out = Array.array (nQuads, Vector.fromList [0.0, 0.0, 0.0, 0.0])
                                fun loop i =
                                  if i >= nQuads then ()
                                  else
                                    let
                                      val pv = Vector.sub (pVecs, i)
                                      val qid = if Vector.length pv >= 1 then Vector.sub (pv, 0) else ~1
                                    in
                                      if qid < 0 orelse qid >= nQuads then
                                        formatErr (ctx, "KDTREE_PERM index out of range")
                                      else Array.update (out, qid, Vector.sub (vecs, i));
                                      loop (i + 1)
                                    end
                              in
                                loop 0;
                                SOME (Array.vector out)
                              end
                            else SOME vecs
                          end
                      | [] => SOME vecs)
                 end
             | NONE => NONE)

      val quads = Vector.tabulate (nQuads, fn i =>
        let
          val qv = Vector.sub (quadIdxVecs, i)
          val () = if Vector.length qv <> 4 then formatErr (ctx, "QUADS row must have 4 star indices") else ()
          val iA = Vector.sub (qv, 0)
          val iB = Vector.sub (qv, 1)
          val iC = Vector.sub (qv, 2)
          val iD = Vector.sub (qv, 3)
          val () =
            if iA < 0 orelse iA >= nStars orelse iB < 0 orelse iB >= nStars
               orelse iC < 0 orelse iC >= nStars orelse iD < 0 orelse iD >= nStars then
              outOfRangeErr (ctx, "QUADS star index out of range")
            else if iA = iB orelse iA = iC orelse iA = iD orelse iB = iC orelse iB = iD orelse iC = iD then
              formatErr (ctx, "duplicate star index in QUADS")
            else ()
          val (c0, c1, c2, c3) =
            case codeVecsOpt of
              SOME cv =>
                let
                  val row = Vector.sub (cv, i)
                  val () = if Vector.length row <> 4 then formatErr (ctx, "CODES row must have 4 coordinates") else ()
                  val x0 = Vector.sub (row, 0)
                  val x1 = Vector.sub (row, 1)
                  val x2 = Vector.sub (row, 2)
                  val x3 = Vector.sub (row, 3)
                  val () =
                    if Real.isFinite x0 andalso Real.isFinite x1 andalso Real.isFinite x2 andalso Real.isFinite x3 then ()
                    else formatErr (ctx, "non-finite code in CODES")
                in
                  (x0, x1, x2, x3)
                end
            | NONE =>
                (case makeSkyQuad (ux, uy, uz, iA, iB, iC, iD, 0.0, pi) of
                   SOME q => (#c0 q, #c1 q, #c2 q, #c3 q)
                 | NONE => formatErr (ctx, "cannot derive code from degenerate QUADS entry"))
          val abSep = unitSepRad (
            Vector.sub (ux, iA), Vector.sub (uy, iA), Vector.sub (uz, iA),
            Vector.sub (ux, iB), Vector.sub (uy, iB), Vector.sub (uz, iB))
          val msx = Vector.sub (ux, iA) + Vector.sub (ux, iB)
          val msy = Vector.sub (uy, iA) + Vector.sub (uy, iB)
          val msz = Vector.sub (uz, iA) + Vector.sub (uz, iB)
          val msn = Math.sqrt (msx * msx + msy * msy + msz * msz)
          val (mx, my, mz) = if msn > 1.0e~12 then (msx / msn, msy / msn, msz / msn) else (1.0, 0.0, 0.0)
        in
          {
            iA = iA, iB = iB, iC = iC, iD = iD,
            c0 = c0, c1 = c1, c2 = c2, c3 = c3,
            scaleRad = abSep,
            mx = mx, my = my, mz = mz
          }
        end)

      val (minQScaleRad, maxQScaleRad) =
        if nQuads = 0 then (1.0 * arcminToRad, 60.0 * arcminToRad)
        else
          Vector.foldl (fn (q : quad_rec, (lo, hi)) =>
            (Real.min (lo, #scaleRad q), Real.max (hi, #scaleRad q)))
            (pi, 0.0) quads

      val scaleLoArcmin =
        case anyHeaderReal "SCALELO" of
          SOME r => if Real.isFinite r andalso r > 0.0 then r else minQScaleRad * radToArcmin
        | NONE =>
            (case anyHeaderReal "SCALEL" of
               SOME r => if Real.isFinite r andalso r > 0.0 then r / 60.0 else minQScaleRad * radToArcmin
             | NONE => minQScaleRad * radToArcmin)
      val scaleHiArcmin =
        case anyHeaderReal "SCALEHI" of
          SOME r => if Real.isFinite r andalso r > scaleLoArcmin then r else maxQScaleRad * radToArcmin
        | NONE =>
            (case anyHeaderReal "SCALEU" of
               SOME r => if Real.isFinite r andalso r > 0.0 then r / 60.0 else maxQScaleRad * radToArcmin
             | NONE => Real.max (scaleLoArcmin + 1.0e~3, maxQScaleRad * radToArcmin))

      val nside =
        case anyHeaderInt "HPNSIDE" of
          SOME n => if n > 0 then n else 1
        | NONE =>
            (case anyHeaderInt "NSIDE" of
               SOME n => if n > 0 then n else 1
             | NONE => 1)

      val name =
        case anyHeaderString "INDEXNAM" of
          SOME s => s
        | NONE =>
            (case anyHeaderString "AN_FILE" of
               SOME s => s
             | NONE =>
                 (case anyHeaderInt "INDEXID" of
                    SOME k => "index-" ^ Int.toString k
                  | NONE => "astrometry.net"))
    in
      {
        info = {
          name = name,
          format = "astrometry.net",
          healpixNside = nside,
          scaleLoArcmin = scaleLoArcmin,
          scaleHiArcmin = scaleHiArcmin,
          starCount = nStars,
          quadCount = nQuads
        },
        stars = stars,
        ux = ux,
        uy = uy,
        uz = uz,
        starTree = buildStarKdTree (ux, uy, uz),
        quads = quads,
        quadTree = buildQuadKdTree quads
      }
    end

  (* ---- catalogFromFitsTable ---- *)

  fun catalogFromFitsTable {table : FitsTable.t,
                            raCol : string,
                            decCol : string,
                            magCol : string,
                            idColOpt : string option} : catalog_star vector =
    let
      val n = FitsTable.nrows table
      val ras = FitsTable.getReals (table, raCol)
      val decs = FitsTable.getReals (table, decCol)
      val mags = FitsTable.getReals (table, magCol)
      val idsOpt = Option.map (fn col => FitsTable.getInt64s (table, col)) idColOpt
      fun collect (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          case (Vector.sub (ras, i), Vector.sub (decs, i)) of
            (SOME ra, SOME dec) =>
              if Real.isFinite ra andalso Real.isFinite dec andalso dec >= ~90.0 andalso dec <= 90.0 then
                let
                  val mag =
                    case Vector.sub (mags, i) of
                      SOME m => if Real.isFinite m then m else 99.0
                    | NONE => 99.0
                  val idv =
                    case idsOpt of
                      SOME iv => getOpt (Vector.sub (iv, i), Int64.fromInt i)
                    | NONE => Int64.fromInt i
                  val s : catalog_star = {id = idv, raDeg = ra, decDeg = dec, mag = mag}
                in
                  collect (i + 1, s :: acc)
                end
              else collect (i + 1, acc)
          | _ => collect (i + 1, acc)
    in
      collect (0, [])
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
        limits = AstroError.defaultLimits
      }
    end

  fun validateSolveConfig (ctx : string, cfg : solve_config) =
    let
      val () = AstroError.validateLimits (#limits cfg)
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
    in
      ()
    end

  (* ---- Fast 3x3 Linear Solver & Initial TAN Hypothesis ---- *)

  fun solve3x3 (a00, a01, a02, a10, a11, a12, a20, a21, a22, b0, b1, b2) : (real * real * real) option =
    let
      val det =
        a00 * (a11 * a22 - a12 * a21)
        - a01 * (a10 * a22 - a12 * a20)
        + a02 * (a10 * a21 - a11 * a20)
    in
      if not (Real.isFinite det) orelse Real.abs det <= 1.0e~26 then NONE
      else
        let
          val x0 =
            (b0 * (a11 * a22 - a12 * a21)
             - a01 * (b1 * a22 - a12 * b2)
             + a02 * (b1 * a21 - a11 * b2)) / det
          val x1 =
            (a00 * (b1 * a22 - a12 * b2)
             - b0 * (a10 * a22 - a12 * a20)
             + a02 * (a10 * b2 - b1 * a20)) / det
          val x2 =
            (a00 * (a11 * b2 - b1 * a21)
             - a01 * (a10 * b2 - b1 * a20)
             + b0 * (a10 * a21 - a11 * a20)) / det
        in
          if Real.isFinite x0 andalso Real.isFinite x1 andalso Real.isFinite x2 then
            SOME (x0, x1, x2)
          else NONE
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
                             val inv11 = cd22 / det
                             val inv12 = ~cd12 / det
                             val inv21 = ~cd21 / det
                             val inv22 = cd11 / det
                             (* Check residuals on anchor pairs using fast center projection *)
                             val anchorOk =
                               List.all (fn (px, py, ux, uy, uz) =>
                                 case projectGnomonic (c0x, c0y, c0z, cex, cey, cez, cnx, cny, cnz, ux, uy, uz) of
                                   NONE => false
                                 | SOME (xiR, etaR) =>
                                     let
                                       val xiD = xiR * radToDeg
                                       val etaD = etaR * radToDeg
                                       val predX = midX0 + inv11 * xiD + inv12 * etaD
                                       val predY = midY0 + inv21 * xiD + inv22 * etaD
                                       val err = hypot2 (predX - px, predY - py)
                                     in
                                       err <= 45.0
                                     end) pairs
                             val _ = (offX, offY)
                           in
                             if not anchorOk then NONE
                             else
                               SOME {
                                 n0x = c0x, n0y = c0y, n0z = c0z,
                                 ex = cex, ey = cey, ez = cez,
                                 nx = cnx, ny = cny, nz = cnz,
                                 crpixX0 = midX0, crpixY0 = midY0,
                                 cd11 = cd11, cd12 = cd12,
                                 cd21 = cd21, cd22 = cd22,
                                 inv11 = inv11, inv12 = inv12,
                                 inv21 = inv21, inv22 = inv22,
                                 scaleArcsec = avgScale
                               }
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
      val projVec = Vector.fromList projList
      val np = Vector.length projVec
      val usedCat = Array.array (Int.max (1, np), false)
      val tol2 = tolPix * tolPix
      val nImg = Vector.length sortedImg
      fun matchImg (i, acc) =
        if i >= nImg then List.rev acc
        else
          let
            val (_, st) = Vector.sub (sortedImg, i)
            val ix = #x st and iy = #y st
            fun findBest (j, bestJ, bestD2) =
              if j >= np then (bestJ, bestD2)
              else if Array.sub (usedCat, j) then findBest (j + 1, bestJ, bestD2)
              else
                let
                  val (_, cx, cy) = Vector.sub (projVec, j)
                  val dx = cx - ix
                  val dy = cy - iy
                  val d2 = dx * dx + dy * dy
                in
                  if d2 < bestD2 then findBest (j + 1, j, d2)
                  else findBest (j + 1, bestJ, bestD2)
                end
            val (bj, bd2) = findBest (0, ~1, tol2 + 1.0e~12)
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
                            handle AstroError.AstroError _ => NONE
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
      val projVec = Vector.fromList projList
      val np = Vector.length projVec
      val usedCat = Array.array (Int.max (1, np), false)
      val tol2 = tolPix * tolPix
      val nImg = Vector.length sortedImg
      fun matchImg (i, acc) =
        if i >= nImg then List.rev acc
        else
          let
            val (_, st) = Vector.sub (sortedImg, i)
            val ix = #x st and iy = #y st
            fun findBest (j, bestJ, bestD2) =
              if j >= np then (bestJ, bestD2)
              else if Array.sub (usedCat, j) then findBest (j + 1, bestJ, bestD2)
              else
                let
                  val (_, cx, cy) = Vector.sub (projVec, j)
                  val dx = cx - ix
                  val dy = cy - iy
                  val d2 = dx * dx + dy * dy
                in
                  if d2 < bestD2 then findBest (j + 1, j, d2)
                  else findBest (j + 1, bestJ, bestD2)
                end
            val (bj, bd2) = findBest (0, ~1, tol2 + 1.0e~12)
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
              handle AstroError.AstroError _ => NONE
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
                      let
                        val imgCenterSky = Wcs.pixToSky Wcs.ZeroBased wcsFinal (0.5 * Real.fromInt imgW, 0.5 * Real.fromInt imgH)
                        val cIcrs = AstroFrame.transform obsCtx AstroFrame.ICRS center
                        val sep = AstroConst.toRad (AstroFrame.separation (imgCenterSky, cIcrs))
                        val limRad = AstroConst.toRad radius + 0.1 * diagPix * pixScale * arcsecToRad
                      in
                        sep <= limRad
                      end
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
                               bestResRef := SOME res;
                               if #logOdds res >= thresh then earlyStopRef := true else ()
                             ) else ())
                  end
              end

          fun canonicalVariants (tA, tB, tC, tD, c0, c1, c2, c3, tol) =
            let
              val v0 = (tA, tB, tC, tD, c0, c1, c2, c3)
              val v1 =
                if 1.0 - (c0 + c2) <= 2.0 * tol then
                  let
                    val nc0 = 1.0 - c0 and nc1 = 1.0 - c1
                    val nc2 = 1.0 - c2 and nc3 = 1.0 - c3
                  in
                    if nc0 > nc2 then [(tB, tA, tD, tC, nc2, nc3, nc0, nc1)]
                    else [(tB, tA, tC, tD, nc0, nc1, nc2, nc3)]
                  end
                else []
              val v2 =
                if (c2 - c0) <= 2.0 * tol then [(tA, tB, tD, tC, c2, c3, c0, c1)]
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
                                if !earlyStopRef then ()
                                else
                                  let
                                    val hits = queryQuadKdTree (
                                      idx, q0, q1, q2, q3, codeTol,
                                      qScaleLoRad, qScaleHiRad, centerHint, 32)
                                  in
                                    List.app (fn qi => tryCandidate (a, b, c, d, qi)) hits
                                  end) allVars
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
                          val pix = Healpix.lonLat2pix (Healpix.Nested, nside64) {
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
                            val pv = Healpix.pix2vec (Healpix.Nested, nside64) (Word64.fromInt p)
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
                            if !earlyStopRef then ()
                            else
                              let
                                val ct = Vector.sub (catTris, ci)
                                fun tryAssign (a, b, c) =
                                  if !earlyStopRef then ()
                                  else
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
                                                 bestResRef := SOME res;
                                                 if #logOdds res >= thresh then earlyStopRef := true else ()
                                               ) else ())
                                    end
                              in
                                tryAssign (iv1, iv2, iv3);
                                (* Handle near-isosceles triangles where two sides are nearly equal *)
                                if (#rVal it - 1.0) <= 2.0 * tolR then tryAssign (iv2, iv1, iv3) else ()
                              end) hits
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
