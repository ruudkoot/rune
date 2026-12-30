(* Unit-sphere S^2 spherical geometry, adaptive/exact IntInf predicates,
   regions, and full spherical boolean algebra engine (docs/plans/lib/gis.md, M5).

   Implements: GEO_SPHERE *)
structure GeoSphere :> GEO_SPHERE =
struct
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom

  (* ---- Constants and low-level helpers ---- *)

  val earthAuthalicRadius : real = 6371008.7714
  val pi = Math.pi
  val twoPi = 2.0 * pi
  val halfPi = 0.5 * pi
  val fourPi = 4.0 * pi
  val degToRad = pi / 180.0
  val radToDeg = 180.0 / pi

  type s2_point = {x : real, y : real, z : real}

  fun failInvalid msg = E.fail (E.InvalidGeometry, msg)

  fun isFinitePt ({x, y, z} : s2_point) : bool =
    Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z

  fun dot (a : s2_point, b : s2_point) : real =
    #x a * #x b + #y a * #y b + #z a * #z b

  fun cross (a : s2_point, b : s2_point) : {x : real, y : real, z : real} =
    {x = #y a * #z b - #z a * #y b,
     y = #z a * #x b - #x a * #z b,
     z = #x a * #y b - #y a * #x b}

  fun normSq (v : {x : real, y : real, z : real}) : real =
    #x v * #x v + #y v * #y v + #z v * #z v

  fun norm (v : {x : real, y : real, z : real}) : real =
    Math.sqrt (normSq v)

  fun normalize (v : {x : real, y : real, z : real}) : s2_point =
    if not (isFinitePt v) then
      failInvalid "GeoSphere.normalize: non-finite vector"
    else
      let
        val len = norm v
      in
        if not (Real.isFinite len) orelse len <= 0.0 then
          failInvalid "GeoSphere.normalize: zero or overflow vector"
        else
          {x = #x v / len, y = #y v / len, z = #z v / len}
      end

  fun cleanZero x = if Real.== (x, 0.0) then 0.0 else x

  fun wrapLonRad (lon : real) : real =
    if lon >= ~pi andalso lon <= pi then cleanZero lon
    else
      let
        val r = Real.rem (lon + pi, twoPi)
        val r' = if r < 0.0 then r + twoPi else r
        val w = r' - pi
      in
        if Real.== (w, ~pi) andalso lon > 0.0 then pi else cleanZero w
      end

  fun fromLonLatRad (lonRad : real, latRad : real) : s2_point =
    if not (Real.isFinite lonRad andalso Real.isFinite latRad) then
      failInvalid "GeoSphere.fromLonLatRad: non-finite coordinate"
    else if latRad < ~halfPi - 1.0e~12 orelse latRad > halfPi + 1.0e~12 then
      failInvalid "GeoSphere.fromLonLatRad: latitude out of range [-pi/2, pi/2]"
    else
      let
        val lat = Real.max (~halfPi, Real.min (halfPi, latRad))
        val lon = wrapLonRad lonRad
      in
        if Real.== (lat, halfPi) then {x = 0.0, y = 0.0, z = 1.0}
        else if Real.== (lat, ~halfPi) then {x = 0.0, y = 0.0, z = ~1.0}
        else
          let
            val cosLat = if Real.== (lat, 0.0) then 1.0 else Math.cos lat
            val sinLat = if Real.== (lat, 0.0) then 0.0 else Math.sin lat
            val (cosLon, sinLon) =
              if Real.== (Real.abs lon, pi) then (~1.0, 0.0)
              else if Real.== (lon, 0.0) then (1.0, 0.0)
              else if Real.== (lon, halfPi) then (0.0, 1.0)
              else if Real.== (lon, ~halfPi) then (0.0, ~1.0)
              else (Math.cos lon, Math.sin lon)
          in
            normalize {x = cosLat * cosLon, y = cosLat * sinLon, z = sinLat}
          end
      end

  fun fromLonLatDeg (lonDeg : real, latDeg : real) : s2_point =
    if not (Real.isFinite lonDeg andalso Real.isFinite latDeg) then
      failInvalid "GeoSphere.fromLonLatDeg: non-finite coordinate"
    else if latDeg < ~90.0 - 1.0e~11 orelse latDeg > 90.0 + 1.0e~11 then
      failInvalid "GeoSphere.fromLonLatDeg: latitude out of range [-90, 90]"
    else if Real.== (latDeg, 90.0) then {x = 0.0, y = 0.0, z = 1.0}
    else if Real.== (latDeg, ~90.0) then {x = 0.0, y = 0.0, z = ~1.0}
    else
      let
        val latClamped = Real.max (~90.0, Real.min (90.0, latDeg))
        val lonWrapped =
          let
            val r = Real.rem (lonDeg + 180.0, 360.0)
            val r' = if r < 0.0 then r + 360.0 else r
            val w = r' - 180.0
          in
            if Real.== (Real.abs lonDeg, 180.0) then 180.0
            else if Real.== (w, ~180.0) andalso lonDeg > 0.0 then 180.0
            else cleanZero w
          end
        val latRad = latClamped * degToRad
        val lonRad = lonWrapped * degToRad
        val (cosLat, sinLat) =
          if Real.== (latClamped, 0.0) then (1.0, 0.0)
          else (Math.cos latRad, Math.sin latRad)
        val (cosLon, sinLon) =
          if Real.== (Real.abs lonWrapped, 180.0) then (~1.0, 0.0)
          else if Real.== (lonWrapped, 0.0) then (1.0, 0.0)
          else if Real.== (lonWrapped, 90.0) then (0.0, 1.0)
          else if Real.== (lonWrapped, ~90.0) then (0.0, ~1.0)
          else (Math.cos lonRad, Math.sin lonRad)
      in
        normalize {x = cosLat * cosLon, y = cosLat * sinLon, z = sinLat}
      end

  fun toLonLatRad (p : s2_point) : real * real =
    let
      val rxy = Math.sqrt (#x p * #x p + #y p * #y p)
      val lat =
        if Real.== (rxy, 0.0) then
          (if #z p >= 0.0 then halfPi else ~halfPi)
        else
          Math.atan2 (#z p, rxy)
      val lon =
        if Real.== (#x p, 0.0) andalso Real.== (#y p, 0.0) then 0.0
        else cleanZero (Math.atan2 (#y p, #x p))
    in
      (lon, lat)
    end

  fun toLonLatDeg (p : s2_point) : real * real =
    let
      val (lon, lat) = toLonLatRad p
      val lonDeg =
        if Real.== (Real.abs lon, pi) then
          (if #y p < 0.0 then ~180.0 else 180.0)
        else
          cleanZero (lon * radToDeg)
      val latDeg =
        if Real.== (lat, halfPi) then 90.0
        else if Real.== (lat, ~halfPi) then ~90.0
        else cleanZero (lat * radToDeg)
    in
      (lonDeg, latDeg)
    end

  fun pointEqual (a : s2_point, b : s2_point) : bool =
    Real.== (#x a, #x b) andalso Real.== (#y a, #y b) andalso Real.== (#z a, #z b)

  fun angleRad (a : s2_point, b : s2_point) : real =
    let
      val dx = #x a - #x b
      val dy = #y a - #y b
      val dz = #z a - #z b
      val dMinus = Math.sqrt (dx * dx + dy * dy + dz * dz)
      val sx = #x a + #x b
      val sy = #y a + #y b
      val sz = #z a + #z b
      val dPlus = Math.sqrt (sx * sx + sy * sy + sz * sz)
    in
      2.0 * Math.atan2 (dMinus, dPlus)
    end

  fun pointApproxEqual (eps : real) (a : s2_point, b : s2_point) : bool =
    angleRad (a, b) <= eps

  fun interpolate (t : real) (a : s2_point, b : s2_point) : s2_point =
    if Real.<= (t, 0.0) then a
    else if Real.>= (t, 1.0) then b
    else
      let
        val theta = angleRad (a, b)
      in
        if theta < 1.0e~12 then
          normalize {
            x = (1.0 - t) * #x a + t * #x b,
            y = (1.0 - t) * #y a + t * #y b,
            z = (1.0 - t) * #z a + t * #z b
          }
        else if pi - theta < 1.0e~12 then
          let
            val ortho =
              if Real.abs (#x a) < 0.9 then cross (a, {x = 1.0, y = 0.0, z = 0.0})
              else cross (a, {x = 0.0, y = 1.0, z = 0.0})
            val u = normalize ortho
            val ang = t * theta
          in
            normalize {
              x = Math.cos ang * #x a + Math.sin ang * #x u,
              y = Math.cos ang * #y a + Math.sin ang * #y u,
              z = Math.cos ang * #z a + Math.sin ang * #z u
            }
          end
        else
          let
            val s = Math.sin theta
            val wA = Math.sin ((1.0 - t) * theta) / s
            val wB = Math.sin (t * theta) / s
          in
            normalize {
              x = wA * #x a + wB * #x b,
              y = wA * #y a + wB * #y b,
              z = wA * #z a + wB * #z b
            }
          end
      end

  (* ---- Exact dyadic IntInf arithmetic and Simulation of Simplicity ---- *)

  type dyadic = IntInf.int * int

  val zeroI = IntInf.fromInt 0

  fun realToDyadic (x : real) : dyadic =
    if Real.== (x, 0.0) then (zeroI, 0)
    else
      let
        val {man, exp} = Real.toManExp x
        val scaled = Real.fromManExp {man = man, exp = 53}
        val m = IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST scaled)
      in
        (m, exp - 53)
      end

  fun dAdd ((m1, e1) : dyadic, (m2, e2) : dyadic) : dyadic =
    if m1 = zeroI then (m2, e2)
    else if m2 = zeroI then (m1, e1)
    else if e1 >= e2 then (IntInf.+ (IntInf.<< (m1, Word.fromInt (e1 - e2)), m2), e2)
    else (IntInf.+ (m1, IntInf.<< (m2, Word.fromInt (e2 - e1))), e1)

  fun dSub (a : dyadic, (m2, e2) : dyadic) : dyadic =
    dAdd (a, (IntInf.~ m2, e2))

  fun dMul ((m1, e1) : dyadic, (m2, e2) : dyadic) : dyadic =
    if m1 = zeroI orelse m2 = zeroI then (zeroI, 0)
    else (IntInf.* (m1, m2), e1 + e2)

  fun dSign ((m, _) : dyadic) : int =
    if m > zeroI then 1 else if m < zeroI then ~1 else 0

  fun ptToDyadic (p : s2_point) =
    (realToDyadic (#x p), realToDyadic (#y p), realToDyadic (#z p))

  fun dCross ((ax, ay, az), (bx, by, bz)) =
    (dSub (dMul (ay, bz), dMul (az, by)),
     dSub (dMul (az, bx), dMul (ax, bz)),
     dSub (dMul (ax, by), dMul (ay, bx)))

  fun dDot ((ax, ay, az), (bx, by, bz)) =
    dAdd (dAdd (dMul (ax, bx), dMul (ay, by)), dMul (az, bz))

  fun dyadicToReal ((m, e) : dyadic) : real =
    if m = zeroI then 0.0
    else
      let
        val pos = m > zeroI
        val absM = IntInf.abs m
        val bits = IntInf.log2 absM + 1
        val rAbs =
          if bits <= 60 then
            Real.fromManExp {man = Real.fromLargeInt (IntInf.toLarge absM), exp = e}
          else
            let
              val shift = bits - 60
              val top = IntInf.~>> (absM, Word.fromInt shift)
            in
              Real.fromManExp {man = Real.fromLargeInt (IntInf.toLarge top), exp = e + shift}
            end
        val mag =
          if not (Real.isFinite rAbs) then Real.maxFinite
          else if Real.== (rAbs, 0.0) then Real.minPos
          else rAbs
      in
        if pos then mag else ~mag
      end

  fun robustCrossProd (a : s2_point, b : s2_point) : s2_point =
    let
      val diff = {x = #x b - #x a, y = #y b - #y a, z = #z b - #z a}
      val sum = {x = #x b + #x a, y = #y b + #y a, z = #z b + #z a}
      (* (b - a) x (b + a) = 2 * (b x a), wait: we want a x b = 0.5 * (b + a) x (b - a) *)
      val approx = cross (sum, diff)
      val n2 = normSq approx
    in
      if Real.isFinite n2 andalso n2 > 1.0e~26 then
        normalize approx
      else
        let
          val (cx, cy, cz) = dCross (ptToDyadic a, ptToDyadic b)
          val rx = dyadicToReal cx
          val ry = dyadicToReal cy
          val rz = dyadicToReal cz
          val n = norm {x = rx, y = ry, z = rz}
        in
          if n > 0.0 andalso Real.isFinite n then
            {x = rx / n, y = ry / n, z = rz / n}
          else
            (* Exact antipodal or identical fallback: pick arbitrary unit normal orthogonal to a *)
            let
              val cand =
                if Real.abs (#x a) < 0.9 then cross (a, {x = 1.0, y = 0.0, z = 0.0})
                else cross (a, {x = 0.0, y = 1.0, z = 0.0})
            in
              normalize cand
            end
        end
    end

  fun cmpPt (p : s2_point, q : s2_point) : order =
    case Real.compare (#x p, #x q) of
      EQUAL =>
        (case Real.compare (#y p, #y q) of
           EQUAL => Real.compare (#z p, #z q)
         | ord => ord)
    | ord => ord

  (* Edelsbrunner-Mucke Simulation-of-Simplicity symbolic perturbation sign for
     3 distinct points when det([a, b, c]) = 0 exactly. *)
  fun sosSign (a : s2_point, b : s2_point, c : s2_point) : int =
    let
      val (p0, p1, s1) =
        if cmpPt (a, b) = GREATER then (b, a, ~1) else (a, b, 1)
      val (p1', p2, s2) =
        if cmpPt (p1, c) = GREATER then (c, p1, ~s1) else (p1, c, s1)
      val (p0', p1'', s) =
        if cmpPt (p0, p1') = GREATER then (p1', p0, ~s2) else (p0, p1', s2)
      val d0 = ptToDyadic p0'
      val d1 = ptToDyadic p1''
      val d2 = ptToDyadic p2
      val (c01x, c01y, c01z) = dCross (d0, d1)
      val sz1 = dSign c01z
    in
      if sz1 <> 0 then s * sz1
      else
        let
          val sy1 = dSign c01y
        in
          if sy1 <> 0 then s * sy1
          else
            let
              val sx1 = dSign c01x
            in
              if sx1 <> 0 then s * sx1
              else
                let
                  val (c20x, c20y, c20z) = dCross (d2, d0)
                  val sz2 = dSign c20z
                in
                  if sz2 <> 0 then s * sz2
                  else
                    let
                      val sy2 = dSign c20y
                    in
                      if sy2 <> 0 then s * sy2
                      else
                        let
                          val sx2 = dSign c20x
                        in
                          if sx2 <> 0 then s * sx2
                          else
                            let
                              val (p0x, p0y, p0z) = d0
                              val sx0 = dSign p0x
                            in
                              if sx0 <> 0 then s * sx0
                              else
                                let
                                  val sy0 = dSign p0y
                                in
                                  if sy0 <> 0 then ~(s * sy0)
                                  else
                                    let
                                      val sz0 = dSign p0z
                                    in
                                      if sz0 <> 0 then s * sz0
                                      else ~s
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

  fun s2SignExactNoSos (a : s2_point, b : s2_point, c : s2_point) : int =
    dSign (dDot (dCross (ptToDyadic a, ptToDyadic b), ptToDyadic c))

  fun s2Sign (a : s2_point, b : s2_point, c : s2_point) : int =
    if not (isFinitePt a andalso isFinitePt b andalso isFinitePt c) then 0
    else if pointEqual (a, b) orelse pointEqual (b, c) orelse pointEqual (c, a) then 0
    else
      let
        val t1x = #y a * #z b
        val t2x = #z a * #y b
        val cx = t1x - t2x
        val t1y = #z a * #x b
        val t2y = #x a * #z b
        val cy = t1y - t2y
        val t1z = #x a * #y b
        val t2z = #y a * #x b
        val cz = t1z - t2z
        val det = cx * #x c + cy * #y c + cz * #z c
        val errSum =
          (Real.abs t1x + Real.abs t2x) * Real.abs (#x c)
          + (Real.abs t1y + Real.abs t2y) * Real.abs (#y c)
          + (Real.abs t1z + Real.abs t2z) * Real.abs (#z c)
        val errBound = 16.0 * 1.1102230246251565e~16 * errSum + 1.0e~300
      in
        if Real.isFinite det andalso Real.isFinite errBound andalso Real.abs det > errBound then
          (if det > 0.0 then 1 else ~1)
        else
          let
            val s = s2SignExactNoSos (a, b, c)
          in
            if s <> 0 then s else sosSign (a, b, c)
          end
      end

  fun orderedCCW (a : s2_point, b : s2_point, c : s2_point, oPt : s2_point) : bool =
    let
      val n1 = if s2Sign (a, b, oPt) > 0 then 1 else 0
      val n2 = if s2Sign (b, c, oPt) > 0 then 1 else 0
      val n3 = if s2Sign (c, a, oPt) > 0 then 1 else 0
    in
      n1 + n2 + n3 >= 2
    end

  fun refPoint (p : s2_point) : s2_point =
    let
      val axis =
        if Real.abs (#x p) < 0.8 then {x = 1.0, y = 0.0, z = 0.0}
        else {x = 0.0, y = 1.0, z = 0.0}
    in
      normalize (cross (p, axis))
    end

  fun simpleCrossing (a : s2_point, b : s2_point, c : s2_point, d : s2_point) : bool =
    let
      val acb = ~(s2Sign (a, b, c))
      val bda = s2Sign (a, b, d)
      val cbd = ~(s2Sign (c, d, b))
      val dac = s2Sign (c, d, a)
    in
      acb <> 0 andalso acb = bda andalso acb = cbd andalso acb = dac
    end

  fun edgeCross (a : s2_point, b : s2_point, c : s2_point, d : s2_point) : bool =
    if pointEqual (a, b) orelse pointEqual (c, d)
       orelse pointEqual (a, c) orelse pointEqual (a, d)
       orelse pointEqual (b, c) orelse pointEqual (b, d) then
      false
    else
      simpleCrossing (a, b, c, d)

  fun edgeOrVertexCross (a : s2_point, b : s2_point, c : s2_point, d : s2_point) : bool =
    if pointEqual (a, b) orelse pointEqual (c, d) then false
    else if (pointEqual (a, c) andalso pointEqual (b, d))
            orelse (pointEqual (a, d) andalso pointEqual (b, c)) then false
    else if pointEqual (a, c) then orderedCCW (refPoint a, d, b, a)
    else if pointEqual (b, d) then orderedCCW (refPoint b, c, a, b)
    else if pointEqual (a, d) then orderedCCW (refPoint a, c, b, a)
    else if pointEqual (b, c) then orderedCCW (refPoint b, d, a, b)
    else simpleCrossing (a, b, c, d)

  fun edgeIntersection (a : s2_point, b : s2_point, c : s2_point, d : s2_point) : s2_point option =
    if not (edgeCross (a, b, c, d)) then NONE
    else
      let
        (* Use exact IntInf (a x b) x (c x d) when float cross product could cancel *)
        val n1 = robustCrossProd (a, b)
        val n2 = robustCrossProd (c, d)
        val xCand = cross (n1, n2)
        val xUnit =
          if normSq xCand > 1.0e~24 then
            normalize xCand
          else
            let
              val (n1x, n1y, n1z) = dCross (ptToDyadic a, ptToDyadic b)
              val (n2x, n2y, n2z) = dCross (ptToDyadic c, ptToDyadic d)
              val (xx, xy, xz) = dCross ((n1x, n1y, n1z), (n2x, n2y, n2z))
              val rx = dyadicToReal xx
              val ry = dyadicToReal xy
              val rz = dyadicToReal xz
              val l = norm {x = rx, y = ry, z = rz}
            in
              if l > 0.0 andalso Real.isFinite l then {x = rx / l, y = ry / l, z = rz / l}
              else robustCrossProd (n1, n2)
            end
        val abSum = {x = #x a + #x b, y = #y a + #y b, z = #z a + #z b}
        val cdSum = {x = #x c + #x d, y = #y c + #y d, z = #z c + #z d}
        val flip =
          if normSq abSum > 1.0e~20 then dot (xUnit, abSum) < 0.0
          else if normSq cdSum > 1.0e~20 then dot (xUnit, cdSum) < 0.0
          else s2Sign (a, b, xUnit) < 0
      in
        SOME (if flip then {x = ~(#x xUnit), y = ~(#y xUnit), z = ~(#z xUnit)} else xUnit)
      end

  fun pointToEdgeDistanceRad (p : s2_point, (a : s2_point, b : s2_point)) : real =
    if pointEqual (a, b) then angleRad (p, a)
    else
      let
        val n = robustCrossProd (a, b)
        val na = cross (n, a)
        val bn = cross (b, n)
      in
        if dot (p, na) >= 0.0 andalso dot (p, bn) >= 0.0 then
          let
            val dDot = Real.abs (dot (p, n))
            val dCross = norm (cross (p, n))
          in
            Math.atan2 (dDot, dCross)
          end
        else
          Real.min (angleRad (p, a), angleRad (p, b))
      end

  fun edgeDistanceRad ((a : s2_point, b : s2_point), (c : s2_point, d : s2_point)) : real =
    if edgeCross (a, b, c, d)
       orelse pointEqual (a, c) orelse pointEqual (a, d)
       orelse pointEqual (b, c) orelse pointEqual (b, d) then
      0.0
    else
      Real.min
        (Real.min (pointToEdgeDistanceRad (a, (c, d)), pointToEdgeDistanceRad (b, (c, d))),
         Real.min (pointToEdgeDistanceRad (c, (a, b)), pointToEdgeDistanceRad (d, (a, b))))

  (* ---- Latitude-longitude rectangles ---- *)

  type s2_lat_lng_rect = {
    loLat : real,
    hiLat : real,
    loLon : real,
    hiLon : real,
    empty : bool
  }
  type s2_rect = s2_lat_lng_rect

  val emptyRect : s2_lat_lng_rect = {
    loLat = 1.0, hiLat = ~1.0, loLon = pi, hiLon = ~pi, empty = true
  }

  val fullRect : s2_lat_lng_rect = {
    loLat = ~halfPi, hiLat = halfPi, loLon = ~pi, hiLon = pi, empty = false
  }

  fun rectIsEmpty (r : s2_lat_lng_rect) : bool = #empty r

  fun rectIsFullLon (r : s2_lat_lng_rect) : bool =
    not (#empty r) andalso Real.== (#loLon r, ~pi) andalso Real.== (#hiLon r, pi)

  fun rectIsFull (r : s2_lat_lng_rect) : bool =
    not (#empty r)
    andalso Real.== (#loLat r, ~halfPi) andalso Real.== (#hiLat r, halfPi)
    andalso rectIsFullLon r

  fun rectIsInverted (r : s2_lat_lng_rect) : bool =
    not (#empty r) andalso #loLon r > #hiLon r

  fun rectFromRad {loLon : real, loLat : real, hiLon : real, hiLat : real} : s2_lat_lng_rect =
    if not (Real.isFinite loLon andalso Real.isFinite loLat
            andalso Real.isFinite hiLon andalso Real.isFinite hiLat) then
      failInvalid "GeoSphere.rectFromRad: non-finite bound"
    else if loLat < ~halfPi - 1.0e~12 orelse hiLat > halfPi + 1.0e~12
            orelse hiLat < ~halfPi - 1.0e~12 orelse loLat > halfPi + 1.0e~12 then
      failInvalid "GeoSphere.rectFromRad: latitude out of [-pi/2, pi/2]"
    else if loLat > hiLat then
      emptyRect
    else
      let
        val loLatC = Real.max (~halfPi, Real.min (halfPi, loLat))
        val hiLatC = Real.max (~halfPi, Real.min (halfPi, hiLat))
        val fullSpan =
          (hiLon >= loLon andalso hiLon - loLon >= twoPi - 1.0e~12)
          orelse (Real.== (loLon, ~pi) andalso Real.== (hiLon, pi))
        val (loL, hiL) =
          if fullSpan then (~pi, pi)
          else
            let
              val l = wrapLonRad loLon
              val h = wrapLonRad hiLon
              val l' = if Real.== (l, pi) andalso Real.!= (h, pi) then ~pi else l
              val h' = if Real.== (h, ~pi) andalso Real.!= (l', ~pi) then pi else h
            in
              (l', h')
            end
      in
        {loLat = loLatC, hiLat = hiLatC, loLon = loL, hiLon = hiL, empty = false}
      end

  fun rectFromDeg {loLon : real, loLat : real, hiLon : real, hiLat : real} : s2_lat_lng_rect =
    if not (Real.isFinite loLon andalso Real.isFinite loLat
            andalso Real.isFinite hiLon andalso Real.isFinite hiLat) then
      failInvalid "GeoSphere.rectFromDeg: non-finite bound"
    else if loLat < ~90.0 - 1.0e~11 orelse hiLat > 90.0 + 1.0e~11
            orelse hiLat < ~90.0 - 1.0e~11 orelse loLat > 90.0 + 1.0e~11 then
      failInvalid "GeoSphere.rectFromDeg: latitude out of [-90, 90]"
    else if loLat > hiLat then
      emptyRect
    else if hiLon >= loLon andalso hiLon - loLon >= 360.0 - 1.0e~11 then
      rectFromRad {loLon = ~pi, loLat = loLat * degToRad, hiLon = pi, hiLat = hiLat * degToRad}
    else
      rectFromRad {
        loLon = loLon * degToRad,
        loLat = loLat * degToRad,
        hiLon = hiLon * degToRad,
        hiLat = hiLat * degToRad
      }

  fun rectBoundsRad (r : s2_lat_lng_rect) =
    {loLon = #loLon r, loLat = #loLat r, hiLon = #hiLon r, hiLat = #hiLat r}

  fun rectBoundsDeg (r : s2_lat_lng_rect) =
    if #empty r then
      {loLon = 180.0, loLat = 90.0, hiLon = ~180.0, hiLat = ~90.0}
    else
      {loLon = cleanZero (#loLon r * radToDeg),
       loLat = cleanZero (#loLat r * radToDeg),
       hiLon = cleanZero (#hiLon r * radToDeg),
       hiLat = cleanZero (#hiLat r * radToDeg)}

  fun lonContains (lo : real, hi : real, lon : real) : bool =
    let
      val l = wrapLonRad lon
      val lAlt = if Real.== (Real.abs l, pi) then (if l > 0.0 then ~pi else pi) else l
      fun chk x =
        if lo <= hi then x >= lo andalso x <= hi
        else x >= lo orelse x <= hi
    in
      (Real.== (lo, ~pi) andalso Real.== (hi, pi))
      orelse chk l orelse chk lAlt
    end

  fun rectContainsLatLonRad (r : s2_lat_lng_rect, (lon : real, lat : real)) : bool =
    if #empty r then false
    else if lat < #loLat r - 1.0e~15 orelse lat > #hiLat r + 1.0e~15 then false
    else if Real.abs (Real.abs lat - halfPi) < 1.0e~15 then true
    else lonContains (#loLon r, #hiLon r, lon)

  fun rectContainsLatLonDeg (r : s2_lat_lng_rect, (lonDeg : real, latDeg : real)) : bool =
    rectContainsLatLonRad (r, (lonDeg * degToRad, latDeg * degToRad))

  fun rectContains (r : s2_lat_lng_rect, p : s2_point) : bool =
    rectContainsLatLonRad (r, toLonLatRad p)

  fun lonIntervalContains ((aLo, aHi), (bLo, bHi)) : bool =
    if Real.== (aLo, ~pi) andalso Real.== (aHi, pi) then true
    else if Real.== (bLo, ~pi) andalso Real.== (bHi, pi) then false
    else
      let
        val aInv = aLo > aHi
        val bInv = bLo > bHi
      in
        case (aInv, bInv) of
          (false, false) => bLo >= aLo andalso bHi <= aHi
        | (true, true) => bLo >= aLo andalso bHi <= aHi
        | (true, false) => bLo >= aLo orelse bHi <= aHi
        | (false, true) => false
      end

  fun rectContainsRect (a : s2_lat_lng_rect, b : s2_lat_lng_rect) : bool =
    if #empty b then true
    else if #empty a then false
    else
      #loLat b >= #loLat a andalso #hiLat b <= #hiLat a
      andalso lonIntervalContains ((#loLon a, #hiLon a), (#loLon b, #hiLon b))

  fun lonIntervalIntersects ((aLo, aHi), (bLo, bHi)) : bool =
    let
      val aInv = aLo > aHi
      val bInv = bLo > bHi
    in
      case (aInv, bInv) of
        (false, false) =>
          (aLo <= bHi andalso bLo <= aHi)
          orelse ((Real.== (aLo, ~pi) orelse Real.== (bLo, ~pi))
                  andalso (Real.== (aHi, pi) orelse Real.== (bHi, pi)))
      | (true, true) => true
      | (true, false) => bHi >= aLo orelse bLo <= aHi
      | (false, true) => aHi >= bLo orelse aLo <= bHi
    end

  fun rectIntersects (a : s2_lat_lng_rect, b : s2_lat_lng_rect) : bool =
    if #empty a orelse #empty b then false
    else
      #loLat a <= #hiLat b andalso #loLat b <= #hiLat a
      andalso lonIntervalIntersects ((#loLon a, #hiLon a), (#loLon b, #hiLon b))

  fun lonSpan (lo : real, hi : real) : real =
    if Real.== (lo, ~pi) andalso Real.== (hi, pi) then twoPi
    else if lo <= hi then hi - lo
    else twoPi - (lo - hi)

  fun rectAreaSteradians (r : s2_lat_lng_rect) : real =
    if #empty r then 0.0
    else lonSpan (#loLon r, #hiLon r) * (Math.sin (#hiLat r) - Math.sin (#loLat r))

  fun rectCenter (r : s2_lat_lng_rect) : s2_point =
    if #empty r then failInvalid "GeoSphere.rectCenter: empty rect"
    else
      let
        val midLat = 0.5 * (#loLat r + #hiLat r)
        val midLon =
          if #loLon r <= #hiLon r then 0.5 * (#loLon r + #hiLon r)
          else wrapLonRad (0.5 * (#loLon r + #hiLon r) + pi)
      in
        fromLonLatRad (midLon, midLat)
      end

  fun posDistCCW (a : real, b : real) : real =
    let val d = b - a in if d >= 0.0 then d else d + twoPi end

  fun lonIntervalUnion ((aLo, aHi), (bLo, bHi)) : real * real =
    if (Real.== (aLo, ~pi) andalso Real.== (aHi, pi))
       orelse (Real.== (bLo, ~pi) andalso Real.== (bHi, pi)) then (~pi, pi)
    else if lonIntervalContains ((aLo, aHi), (bLo, bHi)) then (aLo, aHi)
    else if lonIntervalContains ((bLo, bHi), (aLo, aHi)) then (bLo, bHi)
    else if lonIntervalIntersects ((aLo, aHi), (bLo, bHi)) then
      if (lonContains (aLo, aHi, bLo) andalso lonContains (aLo, aHi, bHi))
         orelse (lonContains (bLo, bHi, aLo) andalso lonContains (bLo, bHi, aHi)) then
        (~pi, pi)
      else
        let
          val lo = if lonContains (aLo, aHi, bLo) then aLo else bLo
          val hi = if lonContains (aLo, aHi, bHi) then aHi else bHi
        in
          if Real.== (lo, hi) then (~pi, pi) else (lo, hi)
        end
    else
      (* Disjoint intervals: pick shorter connecting gap *)
      let
        val gapAB = posDistCCW (aHi, bLo)
        val gapBA = posDistCCW (bHi, aLo)
      in
        if gapAB <= gapBA then (aLo, bHi) else (bLo, aHi)
      end

  fun rectExpand (r : s2_lat_lng_rect, p : s2_point) : s2_lat_lng_rect =
    let
      val (lon, lat) = toLonLatRad p
    in
      if #empty r then
        {loLat = lat, hiLat = lat,
         loLon = if Real.abs (Real.abs (#z p) - 1.0) < 1.0e~15 then ~pi else lon,
         hiLon = if Real.abs (Real.abs (#z p) - 1.0) < 1.0e~15 then pi else lon,
         empty = false}
      else
        let
          val loLat = Real.min (#loLat r, lat)
          val hiLat = Real.max (#hiLat r, lat)
          val (loLon, hiLon) =
            if Real.abs (Real.abs (#z p) - 1.0) < 1.0e~15 then (#loLon r, #hiLon r)
            else lonIntervalUnion ((#loLon r, #hiLon r), (lon, lon))
        in
          {loLat = loLat, hiLat = hiLat, loLon = loLon, hiLon = hiLon, empty = false}
        end
    end

  fun rectUnion (a : s2_lat_lng_rect, b : s2_lat_lng_rect) : s2_lat_lng_rect =
    if #empty a then b
    else if #empty b then a
    else
      let
        val (loLon, hiLon) = lonIntervalUnion ((#loLon a, #hiLon a), (#loLon b, #hiLon b))
      in
        {loLat = Real.min (#loLat a, #loLat b),
         hiLat = Real.max (#hiLat a, #hiLat b),
         loLon = loLon,
         hiLon = hiLon,
         empty = false}
      end

  (* ---- Spherical caps ---- *)

  type s2_cap = {axis : s2_point, height : real}

  val emptyCap : s2_cap = {axis = {x = 1.0, y = 0.0, z = 0.0}, height = ~1.0}
  val fullCap : s2_cap = {axis = {x = 1.0, y = 0.0, z = 0.0}, height = 2.0}

  fun capAxis (c : s2_cap) : s2_point = #axis c
  fun capHeight (c : s2_cap) : real = #height c
  fun capIsEmpty (c : s2_cap) : bool = #height c < 0.0
  fun capIsFull (c : s2_cap) : bool = #height c >= 2.0

  fun capFromAxisHeight (axis : s2_point, height : real) : s2_cap =
    if not (Real.isFinite height) then
      failInvalid "GeoSphere.capFromAxisHeight: non-finite height"
    else if height < 0.0 then emptyCap
    else
      let val a = normalize axis
      in {axis = a, height = Real.min (2.0, height)} end

  fun capFromAxisAngle (axis : s2_point, ang : real) : s2_cap =
    if not (Real.isFinite ang) then
      failInvalid "GeoSphere.capFromAxisAngle: non-finite angle"
    else if ang < 0.0 then emptyCap
    else if ang >= pi then {axis = normalize axis, height = 2.0}
    else
      let
        val s = Math.sin (0.5 * ang)
      in
        {axis = normalize axis, height = Real.min (2.0, 2.0 * s * s)}
      end

  fun capFromAxisArea (axis : s2_point, areaSr : real) : s2_cap =
    if not (Real.isFinite areaSr) then
      failInvalid "GeoSphere.capFromAxisArea: non-finite area"
    else if areaSr < 0.0 then emptyCap
    else if areaSr >= fourPi then {axis = normalize axis, height = 2.0}
    else {axis = normalize axis, height = areaSr / twoPi}

  fun capRadiusRad (c : s2_cap) : real =
    if capIsEmpty c then ~1.0
    else if capIsFull c then pi
    else 2.0 * Math.asin (Real.min (1.0, Math.sqrt (0.5 * #height c)))

  fun capContains (c : s2_cap, p : s2_point) : bool =
    if capIsEmpty c then false
    else if capIsFull c then true
    else
      let
        val dx = #x p - #x (#axis c)
        val dy = #y p - #y (#axis c)
        val dz = #z p - #z (#axis c)
      in
        0.5 * (dx * dx + dy * dy + dz * dz) <= #height c + 1.0e~15
      end

  fun capContainsCap (a : s2_cap, b : s2_cap) : bool =
    if capIsEmpty b then true
    else if capIsEmpty a then false
    else if capIsFull a then true
    else if capIsFull b then false
    else
      let
        val ra = capRadiusRad a
        val rb = capRadiusRad b
      in
        ra >= rb andalso angleRad (#axis a, #axis b) + rb <= ra + 1.0e~13
      end

  fun capIntersects (a : s2_cap, b : s2_cap) : bool =
    if capIsEmpty a orelse capIsEmpty b then false
    else if capIsFull a orelse capIsFull b then true
    else angleRad (#axis a, #axis b) <= capRadiusRad a + capRadiusRad b + 1.0e~13

  fun capAddPoint (c : s2_cap, p : s2_point) : s2_cap =
    let
      val u = normalize p
    in
      if capIsEmpty c then {axis = u, height = 0.0}
      else
        let
          val dx = #x u - #x (#axis c)
          val dy = #y u - #y (#axis c)
          val dz = #z u - #z (#axis c)
          val h = 0.5 * (dx * dx + dy * dy + dz * dz)
        in
          {axis = #axis c, height = Real.min (2.0, Real.max (#height c, h))}
        end
    end

  fun capExpand (c : s2_cap, ang : real) : s2_cap =
    if not (Real.isFinite ang) then
      failInvalid "GeoSphere.capExpand: non-finite angle"
    else if capIsEmpty c then emptyCap
    else capFromAxisAngle (#axis c, capRadiusRad c + ang)

  fun capAreaSteradians (c : s2_cap) : real =
    if capIsEmpty c then 0.0
    else twoPi * Real.min (2.0, #height c)

  fun capGetRectBound (c : s2_cap) : s2_lat_lng_rect =
    if capIsEmpty c then emptyRect
    else if capIsFull c then fullRect
    else
      let
        val (_, centerLat) = toLonLatRad (#axis c)
        val r = capRadiusRad c
        val loLat = centerLat - r
        val hiLat = centerLat + r
        val coversNorth = hiLat >= halfPi - 1.0e~14
        val coversSouth = loLat <= ~halfPi + 1.0e~14
        val loLatC = Real.max (~halfPi, loLat)
        val hiLatC = Real.min (halfPi, hiLat)
      in
        if coversNorth orelse coversSouth then
          {loLat = loLatC, hiLat = hiLatC, loLon = ~pi, hiLon = pi, empty = false}
        else
          let
            val sinR = Math.sin r
            val cosLat = Math.cos centerLat
            val (centerLon, _) = toLonLatRad (#axis c)
            val dLon =
              if cosLat <= sinR then pi
              else Math.asin (Real.min (1.0, sinR / cosLat))
          in
            if dLon >= pi - 1.0e~14 then
              {loLat = loLatC, hiLat = hiLatC, loLon = ~pi, hiLon = pi, empty = false}
            else
              rectFromRad {
                loLon = centerLon - dLon,
                loLat = loLatC,
                hiLon = centerLon + dLon,
                hiLat = hiLatC
              }
          end
      end

  fun rectGetCapBound (r : s2_lat_lng_rect) : s2_cap =
    if #empty r then emptyCap
    else if rectIsFull r then fullCap
    else
      let
        (* Candidate 1: cap centered at the closer pole. *)
        val poleCap =
          if #loLat r + #hiLat r < 0.0 then
            capFromAxisAngle ({x = 0.0, y = 0.0, z = ~1.0}, halfPi + #hiLat r)
          else
            capFromAxisAngle ({x = 0.0, y = 0.0, z = 1.0}, halfPi - #loLat r)
        (* Candidate 2: cap centered at rectCenter, including analytical interior
           latitude extremum on the boundary meridians when lonSpan > pi. *)
        val center = rectCenter r
        val midLat = 0.5 * (#loLat r + #hiLat r)
        val span = lonSpan (#loLon r, #hiLon r)
        val halfSpan = Real.min (pi, 0.5 * span)
        val midLon =
          if rectIsFullLon r then 0.0
          else if #loLon r <= #hiLon r then 0.5 * (#loLon r + #hiLon r)
          else wrapLonRad (0.5 * (#loLon r + #hiLon r) + pi)
        val aCoeff = Math.sin midLat
        val bCoeff = Math.cos midLat * Math.cos halfSpan
        val latMin = Math.atan2 (~aCoeff, ~bCoeff)
        val candLats =
          if latMin >= #loLat r andalso latMin <= #hiLat r then
            [#loLat r, #hiLat r, latMin]
          else [#loLat r, #hiLat r]
        val cands =
          List.foldl (fn (lat, acc) =>
            fromLonLatRad (midLon - halfSpan, lat)
            :: fromLonLatRad (midLon + halfSpan, lat)
            :: acc) [] candLats
        val centerCap =
          List.foldl (fn (pt, acc) => capAddPoint (acc, pt)) {axis = center, height = 0.0} cands
      in
        if #height poleCap < #height centerCap then poleCap else centerCap
      end

  (* ---- Spherical loops ---- *)

  type s2_loop = {
    verts : s2_point vector,
    origin : s2_point,
    originInside : bool,
    area : real,
    rectBound : s2_lat_lng_rect
  }

  fun loopVertex (v : s2_point vector, i : int) : s2_point =
    let
      val n = Vector.length v
      val k = i mod n
    in
      Vector.sub (v, if k < 0 then k + n else k)
    end

  fun chooseOrigin (verts : s2_point vector) : s2_point =
    let
      val cands = [
        normalize {x = 0.0123456789123, y = 0.0234567891234, z = 0.99964802},
        normalize {x = ~0.31415926, y = 0.27182818, z = 0.90963},
        normalize {x = 0.61803398, y = ~0.46692016, z = 0.63245553}
      ]
      fun ok p =
        Vector.all (fn v =>
          not (pointEqual (p, v))
          andalso not (pointEqual (p, {x = ~(#x v), y = ~(#y v), z = ~(#z v)}))) verts
      fun find [] = normalize {x = 0.13579, y = 0.2468, z = ~0.9595}
        | find (c :: cs) = if ok c then c else find cs
    in
      find cands
    end

  fun computeOriginInside (verts : s2_point vector, orig : s2_point) : bool =
    let
      val n = Vector.length verts
      val v0 = Vector.sub (verts, 0)
      val v1 = Vector.sub (verts, 1)
      val v2 = Vector.sub (verts, 2)
      val initInside = orderedCCW (v2, orig, v0, v1)
      fun loop (k, inside) =
        if k >= n then inside
        else
          let
            val a = Vector.sub (verts, k)
            val b = Vector.sub (verts, if k + 1 = n then 0 else k + 1)
            val crossed = edgeOrVertexCross (v1, orig, a, b)
          in
            loop (k + 1, if crossed then not inside else inside)
          end
    in
      loop (2, initInside)
    end

  fun erikssonSignedTriangleArea (a : s2_point, b : s2_point, c : s2_point) : real =
    let
      val bax = #x b - #x a
      val bay = #y b - #y a
      val baz = #z b - #z a
      val cax = #x c - #x a
      val cay = #y c - #y a
      val caz = #z c - #z a
      val det =
        (bay * caz - baz * cay) * #x a
        + (baz * cax - bax * caz) * #y a
        + (bax * cay - bay * cax) * #z a
      val denom = 1.0 + dot (a, b) + dot (b, c) + dot (c, a)
    in
      if denom <= 1.0e~12 then
        let
          val s = s2SignExactNoSos (a, b, c)
        in
          if s = 0 then 0.0
          else Real.fromInt s * (2.0 * Math.atan2 (Real.abs det, denom))
        end
      else
        2.0 * Math.atan2 (det, denom)
    end

  fun girardArea (verts : s2_point vector) : real =
    let
      val n = Vector.length verts
      fun turn i =
        let
          val prev = loopVertex (verts, i - 1)
          val curr = Vector.sub (verts, i)
          val next = loopVertex (verts, i + 1)
          val inN = robustCrossProd (prev, curr)
          val outN = robustCrossProd (curr, next)
          val s = dot (cross (inN, outN), curr)
          val c = dot (inN, outN)
        in
          Math.atan2 (s, c)
        end
      fun sumTurns (i, acc) =
        if i >= n then acc else sumTurns (i + 1, acc + turn i)
      val a = twoPi - sumTurns (0, 0.0)
    in
      if a < 0.0 then a + fourPi
      else if a > fourPi then a - fourPi
      else a
    end

  fun computeLoopArea (verts : s2_point vector) : real =
    let
      val n = Vector.length verts
      val gArea = girardArea verts
    in
      (* Gauss-Bonnet (girardArea) is exact even when opposite vertices are antipodal or
         the loop is non-convex; fall back to Eriksson triangle fan only for tiny loops
         (or tiny holes near 4*pi) lying strictly inside one open hemisphere around v0,
         where 2*pi - sumTurns suffers cancellation. *)
      if gArea < 0.01 orelse gArea > fourPi - 0.01 then
        let
          val p0 = Vector.sub (verts, 0)
        in
          if Vector.all (fn v => dot (p0, v) > 0.0) verts then
            let
              fun sumFan (i, acc) =
                if i >= n - 1 then acc
                else
                  let
                    val v1 = Vector.sub (verts, i)
                    val v2 = Vector.sub (verts, i + 1)
                  in
                    sumFan (i + 1, acc + erikssonSignedTriangleArea (p0, v1, v2))
                  end
              val fan = sumFan (1, 0.0)
              val fanMod =
                if fan < 0.0 then Real.min (fourPi, fan + fourPi)
                else if fan > fourPi then Real.max (0.0, fan - fourPi)
                else fan
              val rawDiff = Real.abs (fanMod - gArea)
              val circDiff = Real.min (rawDiff, fourPi - rawDiff)
            in
              if circDiff < 1.0e~3 then fanMod else gArea
            end
          else gArea
        end
      else gArea
    end

  fun loopContainsPointRaw (verts : s2_point vector, orig : s2_point, origInside : bool, p : s2_point) : bool =
    let
      val n = Vector.length verts
      fun findVertex i =
        if i >= n then NONE
        else if pointEqual (p, Vector.sub (verts, i)) then SOME i
        else findVertex (i + 1)
    in
      case findVertex 0 of
        SOME i =>
          let
            val prev = loopVertex (verts, i - 1)
            val curr = Vector.sub (verts, i)
            val next = loopVertex (verts, i + 1)
          in
            orderedCCW (next, refPoint curr, prev, curr)
          end
      | NONE =>
          if pointEqual (p, orig) then origInside
          else
            let
              fun countRay (a, b, start) =
                let
                  fun step (i, inside) =
                    if i >= n then inside
                    else
                      let
                        val u = Vector.sub (verts, i)
                        val v = Vector.sub (verts, if i + 1 = n then 0 else i + 1)
                        val c = edgeOrVertexCross (a, b, u, v)
                      in
                        step (i + 1, if c then not inside else inside)
                      end
                in
                  step (0, start)
                end
            in
              if dot (orig, p) >= ~0.5 then
                countRay (orig, p, origInside)
              else
                (* Split ray via an orthogonal waypoint so each segment has length <= 3*pi/4 < pi *)
                let
                  val midCands = [
                    {x = 1.0, y = 0.0, z = 0.0},
                    {x = 0.0, y = 1.0, z = 0.0},
                    {x = ~1.0, y = 0.0, z = 0.0},
                    {x = 0.0, y = ~1.0, z = 0.0},
                    normalize {x = 0.5, y = 0.5, z = 0.0},
                    normalize {x = ~0.5, y = 0.5, z = 0.0}
                  ]
                  fun okMid m =
                    dot (orig, m) > ~0.5 andalso dot (m, p) > ~0.5
                    andalso not (pointEqual (m, orig)) andalso not (pointEqual (m, p))
                    andalso Vector.all (fn v => not (pointEqual (m, v))) verts
                  val mid =
                    case List.find okMid midCands of
                      SOME m => m
                    | NONE => normalize (cross (orig, if Real.abs (#x orig) < 0.8 then {x = 1.0, y = 0.0, z = 0.0} else {x = 0.0, y = 1.0, z = 0.0}))
                  val afterMid = countRay (orig, mid, origInside)
                in
                  countRay (mid, p, afterMid)
                end
            end
    end

  fun computeLoopRectBound (verts : s2_point vector, orig : s2_point, origInside : bool) : s2_lat_lng_rect =
    let
      val n = Vector.length verts
      (* Compute each geodesic edge's own minimal bounding rect first, then union
         into the accumulator so wide > 180 deg loops never invert across the gap. *)
      fun edgeRect (a : s2_point, b : s2_point) : s2_lat_lng_rect =
        let
          val r0 = rectExpand (rectExpand (emptyRect, a), b)
          val nVec = cross (a, b)
          val nLen = norm nVec
        in
          if nLen <= 1.0e~15 then r0
          else
            let
              val nu = {x = #x nVec / nLen, y = #y nVec / nLen, z = #z nVec / nLen}
              (* Poleward extremum along great circle nu . p = 0 has z = +-sqrt(nx^2 + ny^2) *)
              val xy = Math.sqrt (#x nu * #x nu + #y nu * #y nu)
            in
              if xy <= 1.0e~15 then r0
              else
                let
                  val pMax = {
                    x = ~(#x nu) * #z nu / xy,
                    y = ~(#y nu) * #z nu / xy,
                    z = xy
                  }
                  val pMin = {x = ~(#x pMax), y = ~(#y pMax), z = ~(#z pMax)}
                  val na = cross (nu, a)
                  val bn = cross (b, nu)
                  fun onArc q = dot (q, na) >= ~1.0e~14 andalso dot (q, bn) >= ~1.0e~14
                  val r1 = if onArc pMax then rectExpand (r0, pMax) else r0
                  val r2 = if onArc pMin then rectExpand (r1, pMin) else r1
                in
                  r2
                end
            end
        end
      fun loop (i, acc) =
        if i >= n then acc
        else
          let
            val a = Vector.sub (verts, i)
            val b = Vector.sub (verts, if i + 1 = n then 0 else i + 1)
          in
            loop (i + 1, rectUnion (acc, edgeRect (a, b)))
          end
      val r0 = loop (0, emptyRect)
      val hasNorth = loopContainsPointRaw (verts, orig, origInside, {x = 0.0, y = 0.0, z = 1.0})
      val hasSouth = loopContainsPointRaw (verts, orig, origInside, {x = 0.0, y = 0.0, z = ~1.0})
      val r1 =
        if hasNorth then
          {loLat = #loLat r0, hiLat = halfPi, loLon = ~pi, hiLon = pi, empty = false}
        else r0
      val r2 =
        if hasSouth then
          {loLat = ~halfPi, hiLat = #hiLat r1, loLon = ~pi, hiLon = pi, empty = false}
        else r1
    in
      if rectIsFullLon r2 then r2
      else
        let
          val midLat = 0.5 * (#loLat r2 + #hiLat r2)
          val midLon =
            if #loLon r2 <= #hiLon r2 then 0.5 * (#loLon r2 + #hiLon r2)
            else wrapLonRad (0.5 * (#loLon r2 + #hiLon r2) + pi)
          val outPt = fromLonLatRad (wrapLonRad (midLon + pi), midLat)
        in
          if loopContainsPointRaw (verts, orig, origInside, outPt) then
            {loLat = #loLat r2, hiLat = #hiLat r2, loLon = ~pi, hiLon = pi, empty = false}
          else r2
        end
    end

  fun cleanCycle (pts : s2_point list) : s2_point list =
    let
      (* Remove consecutive duplicates *)
      fun dedup [] = []
        | dedup [x] = [x]
        | dedup (x :: (y :: rest)) =
            if pointEqual (x, y) then dedup (y :: rest)
            else x :: dedup (y :: rest)
      val d0 = dedup pts
      val d1 =
        case d0 of
          x :: _ =>
            let
              val rev = List.rev d0
            in
              case rev of
                y :: rest => if pointEqual (x, y) then List.rev rest else d0
              | [] => []
            end
        | [] => []
      (* Remove immediate backtracking spikes a -> b -> a *)
      fun removeSpikes xs =
        let
          val n = List.length xs
        in
          if n < 3 then xs
          else
            let
              val v = Vector.fromList xs
              fun findSpike i =
                if i >= n then NONE
                else
                  let
                    val prev = Vector.sub (v, if i = 0 then n - 1 else i - 1)
                    val next = Vector.sub (v, if i + 1 = n then 0 else i + 1)
                  in
                    if pointEqual (prev, next) then SOME i else findSpike (i + 1)
                  end
            in
              case findSpike 0 of
                NONE => xs
              | SOME idx =>
                  let
                    val prevIdx = if idx = 0 then n - 1 else idx - 1
                    fun keep (i, acc) =
                      if i >= n then List.rev acc
                      else if i = idx orelse i = prevIdx then keep (i + 1, acc)
                      else keep (i + 1, Vector.sub (v, i) :: acc)
                  in
                    removeSpikes (keep (0, []))
                  end
            end
        end
    in
      removeSpikes d1
    end

  fun loopFromPoints (pts : s2_point vector) : s2_loop =
    let
      val raw = Vector.foldr (fn (p, acc) =>
        if not (isFinitePt p) then failInvalid "GeoSphere.loopFromPoints: non-finite point"
        else normalize p :: acc) [] pts
      val cleaned = cleanCycle raw
      val n = List.length cleaned
    in
      if n < 3 then
        failInvalid "GeoSphere.loopFromPoints: loop requires at least 3 distinct vertices"
      else
        let
          val verts = Vector.fromList cleaned
          (* Check no consecutive antipodal vertices *)
          val _ =
            Vector.appi (fn (i, u) =>
              let val v = Vector.sub (verts, if i + 1 = n then 0 else i + 1)
              in
                if pointEqual (u, {x = ~(#x v), y = ~(#y v), z = ~(#z v)}) then
                  failInvalid "GeoSphere.loopFromPoints: antipodal consecutive vertices"
                else ()
              end) verts
          val orig = chooseOrigin verts
          val origInside = computeOriginInside (verts, orig)
          val area = computeLoopArea verts
          val rectB = computeLoopRectBound (verts, orig, origInside)
        in
          {verts = verts, origin = orig, originInside = origInside, area = area, rectBound = rectB}
        end
    end

  fun loopVertices (l : s2_loop) : s2_point vector = #verts l
  fun loopVertexCount (l : s2_loop) : int = Vector.length (#verts l)
  fun loopAreaSteradians (l : s2_loop) : real = #area l
  fun loopIsHole (l : s2_loop) : bool = #area l > twoPi

  fun loopLengthRadians (l : s2_loop) : real =
    let
      val vs = #verts l
      val n = Vector.length vs
      fun sum (i, acc) =
        if i >= n then acc
        else
          let
            val a = Vector.sub (vs, i)
            val b = Vector.sub (vs, if i + 1 = n then 0 else i + 1)
          in
            sum (i + 1, acc + angleRad (a, b))
          end
    in
      sum (0, 0.0)
    end

  fun loopContainsPoint (l : s2_loop, p : s2_point) : bool =
    if not (rectContains (#rectBound l, p)) then false
    else loopContainsPointRaw (#verts l, #origin l, #originInside l, p)

  fun loopInvert (l : s2_loop) : s2_loop =
    let
      val vs = #verts l
      val n = Vector.length vs
      val rev = Vector.tabulate (n, fn i => Vector.sub (vs, n - 1 - i))
      val orig = #origin l
      val origInside = not (#originInside l)
      val area = Real.max (0.0, Real.min (fourPi, fourPi - #area l))
      val rectB = computeLoopRectBound (rev, orig, origInside)
    in
      {verts = rev, origin = orig, originInside = origInside, area = area, rectBound = rectB}
    end

  fun loopNormalize (l : s2_loop) : s2_loop =
    if loopIsHole l then loopInvert l else l

  fun loopGetRectBound (l : s2_loop) : s2_lat_lng_rect = #rectBound l

  fun loopGetCapBound (l : s2_loop) : s2_cap =
    if #area l >= fourPi - 1.0e~12 then fullCap
    else
      let
        val rc = rectGetCapBound (#rectBound l)
      in
        if #area l <= twoPi then rc
        else fullCap
      end

  fun loopContainsLoop (a : s2_loop, b : s2_loop) : bool =
    let
      val va = #verts a
      val vb = #verts b
      val na = Vector.length va
      val nb = Vector.length vb
      fun anyCrossing i =
        if i >= na then false
        else
          let
            val a0 = Vector.sub (va, i)
            val a1 = Vector.sub (va, if i + 1 = na then 0 else i + 1)
            fun inner j =
              if j >= nb then false
              else
                let
                  val b0 = Vector.sub (vb, j)
                  val b1 = Vector.sub (vb, if j + 1 = nb then 0 else j + 1)
                in
                  edgeCross (a0, a1, b0, b1) orelse inner (j + 1)
                end
          in
            inner 0 orelse anyCrossing (i + 1)
          end
    in
      if anyCrossing 0 then false
      else
        (* Pick a point of b not equal to any vertex of a if possible, else test all vertices of b *)
        Vector.all (fn p => loopContainsPoint (a, p)) vb
        andalso (#area a >= #area b - 1.0e~12)
    end

  (* ---- Spherical polygons ---- *)

  (* Representation:
     - empty: full = false, loops = #[]
     - full:  full = true,  loops = #[]
     - general: each loop is oriented with polygon interior on the LEFT of every edge
       (shells CCW, holes CW), paired with nesting depth (even = shell, odd = hole). *)
  type s2_polygon = {
    full : bool,
    items : (s2_loop * int) vector
  }

  val emptyPolygon : s2_polygon = {full = false, items = Vector.fromList []}
  val fullPolygon : s2_polygon = {full = true, items = Vector.fromList []}

  fun polygonIsEmpty (p : s2_polygon) : bool =
    not (#full p) andalso Vector.length (#items p) = 0

  fun polygonIsFull (p : s2_polygon) : bool =
    #full p andalso Vector.length (#items p) = 0

  fun loops (p : s2_polygon) : s2_loop vector =
    Vector.map #1 (#items p)

  fun fromLoops (ls : s2_loop vector) : s2_polygon =
    let
      val k = Vector.length ls
    in
      if k = 0 then emptyPolygon
      else if k = 1 then
        let val l = Vector.sub (ls, 0)
        in {full = false, items = Vector.fromList [(l, 0)]} end
      else
        let
          (* Determine canonical bounded region for nesting detection, while
             preserving explicit hole orientation when a CW loop lies inside a shell. *)
          val bounded = Vector.map loopNormalize ls
          fun countParents i =
            let
              val bi = Vector.sub (bounded, i)
              fun step (j, cnt) =
                if j >= k then cnt
                else if j = i then step (j + 1, cnt)
                else
                  let
                    val bj = Vector.sub (bounded, j)
                  in
                    if #area bj > #area bi + 1.0e~12 andalso loopContainsLoop (bj, bi) then
                      step (j + 1, cnt + 1)
                    else
                      step (j + 1, cnt)
                  end
            in
              step (0, 0)
            end
          val items =
            Vector.tabulate (k, fn i =>
              let
                val orig = Vector.sub (ls, i)
                val depth = countParents i
                val isHoleDepth = (depth mod 2 = 1)
                val oriented =
                  if isHoleDepth then
                    (if loopIsHole orig then orig else loopInvert orig)
                  else
                    (if loopIsHole orig then loopInvert orig else orig)
              in
                (oriented, depth)
              end)
        in
          {full = false, items = items}
        end
    end

  fun containsPoint (poly : s2_polygon, p : s2_point) : bool =
    if #full poly then true
    else
      let
        val items = #items poly
        val k = Vector.length items
      in
        if k = 0 then false
        else
          let
            (* Every loop is oriented with interior on its LEFT:
               even-depth shell contributes `loopContainsPoint`,
               odd-depth hole removes `not (loopContainsPoint)` -> parity!
               Check: for 1 shell S (CCW) and 1 hole H (CW):
               - outside S: S=F, H=T -> S=T? No: (not H) = F -> F xor F = F
               - inside S\H: S=T, H=T -> (not H) = F -> T xor F = T
               - inside H: S=T, H=F -> (not H) = T -> T xor T = F! *)
            fun step (i, inside) =
              if i >= k then inside
              else
                let
                  val (l, depth) = Vector.sub (items, i)
                  val inL = loopContainsPoint (l, p)
                  val flips = if depth mod 2 = 1 then not inL else inL
                in
                  step (i + 1, if flips then not inside else inside)
                end
          in
            step (0, false)
          end
      end

  fun areaSteradians (poly : s2_polygon) : real =
    if #full poly then fourPi
    else
      let
        val items = #items poly
        val k = Vector.length items
        fun step (i, acc) =
          if i >= k then acc
          else
            let
              val (l, depth) = Vector.sub (items, i)
              val da =
                if depth mod 2 = 1 then loopAreaSteradians (loopInvert l)
                else loopAreaSteradians l
              val acc' = if depth mod 2 = 1 then acc - da else acc + da
            in
              step (i + 1, acc')
            end
      in
        Real.max (0.0, Real.min (fourPi, step (0, 0.0)))
      end

  fun areaSqMeters (radiusMeters : real) (poly : s2_polygon) : real =
    if not (Real.isFinite radiusMeters) orelse radiusMeters < 0.0 then
      failInvalid "GeoSphere.areaSqMeters: radius must be non-negative and finite"
    else
      radiusMeters * radiusMeters * areaSteradians poly

  fun lengthRadians (poly : s2_polygon) : real =
    Vector.foldl (fn ((l, _), acc) => acc + loopLengthRadians l) 0.0 (#items poly)

  fun centroid (poly : s2_polygon) : s2_point option =
    if #full poly orelse Vector.length (#items poly) = 0 then NONE
    else
      let
        (* Boundary Stokes integral: 0.5 * sum_{(u,v)} angle(u, v) * normalize(u x v) *)
        fun addLoop ((l, _), (sx, sy, sz)) =
          let
            val vs = #verts l
            val n = Vector.length vs
            fun step (i, ax, ay, az) =
              if i >= n then (ax, ay, az)
              else
                let
                  val u = Vector.sub (vs, i)
                  val v = Vector.sub (vs, if i + 1 = n then 0 else i + 1)
                  val ang = angleRad (u, v)
                  val nuv = robustCrossProd (u, v)
                  val w = 0.5 * ang
                in
                  step (i + 1, ax + w * #x nuv, ay + w * #y nuv, az + w * #z nuv)
                end
          in
            step (0, sx, sy, sz)
          end
        val (cx, cy, cz) = Vector.foldl addLoop (0.0, 0.0, 0.0) (#items poly)
        val len = norm {x = cx, y = cy, z = cz}
      in
        if len <= 1.0e~15 orelse not (Real.isFinite len) then NONE
        else SOME {x = cx / len, y = cy / len, z = cz / len}
      end

  fun complement (poly : s2_polygon) : s2_polygon =
    if #full poly then emptyPolygon
    else if Vector.length (#items poly) = 0 then fullPolygon
    else
      let
        val items = Vector.map (fn (l, d) => (loopInvert l, d)) (#items poly)
        (* Recompute depths via fromLoops?Wait: if complement of a single small loop S
           is S_cw, fromLoops([S_cw]) produces S_cw at depth 0, which has area 4*pi - A_S!
           Wait: if S (CCW) had hole H (CW), complement(S\H) = (S^2 \ S) U H!
           Both S_cw (area 4*pi - A_S) and H_ccw (area A_H) are disjoint depth-0 shells! *)
        val revLoops = Vector.map #1 items
      in
        if Vector.length revLoops = 1 then
          {full = false, items = Vector.fromList [(Vector.sub (revLoops, 0), 0)]}
        else
          let
            (* Every loop that was depth 0 becomes a >2*pi complement shell (if originally <2*pi)
               or <2*pi shell; every depth-1 hole becomes a <2*pi shell inside the hole!
               Actually, notice: for any edge in items, reversing every edge preserves
               disjointness, and shells at depth 0 with area > 2*pi plus holes at depth 1
               have depth 0! Let's check area: if we negate depth parity:
               wait: depth 0 became >2*pi (depth 0 shell of area 4*pi - A_S), and depth 1
               became <2*pi (depth 0 shell of area A_H) -> wait: if we kept depth 1 on H_ccw,
               areaSteradians would SUBTRACT loopInvert(H_ccw)! That would be WRONG!
               Instead: if original depth 0 had area < 2*pi and had 1 hole H:
               complement is (S_cw, depth 0) and (H_ccw, depth 0) -> area = (4*pi - A_S) + A_H!
               More generally, let's check: any depth-0 shell S_cw and depth-1 hole H_ccw:
               S_cw encloses everything outside S, including H_ccw's interior? No: H is INSIDE S,
               so S_cw (outside S) and H_ccw (inside H) are DISJOINT! *)
            val n = Vector.length items
            fun rebuild () =
              let
                val largeIdx = ref NONE
                val res =
                  Vector.tabulate (n, fn i =>
                    let
                      val (lInv, d) = Vector.sub (items, i)
                    in
                      if d = 0 andalso loopIsHole lInv then
                        case !largeIdx of
                          NONE => (largeIdx := SOME i; (lInv, 0))
                        | SOME _ => (lInv, 1)
                      else if d >= 1 then
                        (lInv, d - 1)
                      else
                        (lInv, 0)
                    end)
              in
                {full = false, items = res}
              end
          in
            rebuild ()
          end
      end

  fun polyIntersects (a : s2_polygon, b : s2_polygon) : bool =
    if polygonIsEmpty a orelse polygonIsEmpty b then false
    else if #full a orelse #full b then true
    else
      let
        val la = #items a
        val lb = #items b
        val ka = Vector.length la
        val kb = Vector.length lb
        fun checkCrossings i =
          if i >= ka then false
          else
            let
              val va = #verts (#1 (Vector.sub (la, i)))
              val na = Vector.length va
              fun loopA ia =
                if ia >= na then false
                else
                  let
                    val a0 = Vector.sub (va, ia)
                    val a1 = Vector.sub (va, if ia + 1 = na then 0 else ia + 1)
                    fun loopB jb =
                      if jb >= kb then false
                      else
                        let
                          val vb = #verts (#1 (Vector.sub (lb, jb)))
                          val nb = Vector.length vb
                          fun inner ib =
                            if ib >= nb then false
                            else
                              let
                                val b0 = Vector.sub (vb, ib)
                                val b1 = Vector.sub (vb, if ib + 1 = nb then 0 else ib + 1)
                              in
                                edgeCross (a0, a1, b0, b1)
                                orelse pointEqual (a0, b0)
                                orelse inner (ib + 1)
                              end
                        in
                          inner 0 orelse loopB (jb + 1)
                        end
                  in
                    loopB 0 orelse loopA (ia + 1)
                  end
            in
              loopA 0 orelse checkCrossings (i + 1)
            end
        fun anyVertIn (p1, p2) =
          Vector.exists (fn (l, _) =>
            Vector.exists (fn pt => containsPoint (p2, pt)) (#verts l)) (#items p1)
      in
        checkCrossings 0 orelse anyVertIn (a, b) orelse anyVertIn (b, a)
      end

  val intersects = polyIntersects

  fun distanceRad (a : s2_polygon, b : s2_polygon) : real =
    if polygonIsEmpty a orelse polygonIsEmpty b then Real.posInf
    else if polyIntersects (a, b) then 0.0
    else
      let
        val la = #items a
        val lb = #items b
        val best = ref pi
        val () =
          Vector.app (fn (loopA, _) =>
            let
              val va = #verts loopA
              val na = Vector.length va
            in
              Vector.appi (fn (ia, a0) =>
                let
                  val a1 = Vector.sub (va, if ia + 1 = na then 0 else ia + 1)
                in
                  Vector.app (fn (loopB, _) =>
                    let
                      val vb = #verts loopB
                      val nb = Vector.length vb
                    in
                      Vector.appi (fn (ib, b0) =>
                        let
                          val b1 = Vector.sub (vb, if ib + 1 = nb then 0 else ib + 1)
                          val d = edgeDistanceRad ((a0, a1), (b0, b1))
                        in
                          if d < !best then best := d else ()
                        end) vb
                    end) lb
                end) va
            end) la
      in
        !best
      end

  fun densify (maxEdgeRad : real) (poly : s2_polygon) : s2_polygon =
    if not (Real.isFinite maxEdgeRad) orelse maxEdgeRad <= 0.0 then
      failInvalid "GeoSphere.densify: maxEdgeRad must be positive and finite"
    else if #full poly orelse Vector.length (#items poly) = 0 then poly
    else
      let
        val maxCoords = #maxCoords L.defaults
        val maxCoordsR = Real.fromInt maxCoords
        val totalPts = ref 0
        fun densifyLoop (l : s2_loop) : s2_loop =
          let
            val vs = #verts l
            val n = Vector.length vs
            fun addEdge (i, acc) =
              if i >= n then Vector.fromList (List.rev acc)
              else
                let
                  val a = Vector.sub (vs, i)
                  val b = Vector.sub (vs, if i + 1 = n then 0 else i + 1)
                  val ang = angleRad (a, b)
                  val ratio = ang / maxEdgeRad
                  val steps =
                    if not (Real.isFinite ratio) orelse ratio > maxCoordsR then
                      E.failDetail (E.LimitExceeded, "GeoSphere.densify: maxCoords exceeded",
                        "edge subdivision exceeds maxCoords")
                    else Int.max (1, Real.ceil ratio)
                  val () =
                    if !totalPts > maxCoords - steps then
                      E.failDetail (E.LimitExceeded, "GeoSphere.densify: maxCoords exceeded",
                        "total densified coordinates exceed " ^ Int.toString maxCoords)
                    else totalPts := !totalPts + steps
                  fun addSteps (s, accS) =
                    if s >= steps then accS
                    else
                      let val p = interpolate (Real.fromInt s / Real.fromInt steps) (a, b)
                      in addSteps (s + 1, p :: accS) end
                in
                  addEdge (i + 1, addSteps (1, a :: acc))
                end
            val vs' = addEdge (0, [])
          in
            {verts = vs', origin = #origin l, originInside = #originInside l,
             area = #area l, rectBound = #rectBound l}
          end
      in
        {full = false, items = Vector.map (fn (l, d) => (densifyLoop l, d)) (#items poly)}
      end

  (* ---- Exact S^2 Boolean Algebra Engine ---- *)

  datatype bool_op = OpUnion | OpInter | OpDiff | OpXor

  fun evalOp (OpUnion, a, b) = a orelse b
    | evalOp (OpInter, a, b) = a andalso b
    | evalOp (OpDiff, a, b) = a andalso not b
    | evalOp (OpXor, a, b) = a <> b

  type edge_box = {
    minX : real, minY : real, minZ : real,
    maxX : real, maxY : real, maxZ : real
  }

  fun mkEdgeBox (a : s2_point, b : s2_point) : edge_box =
    let
      val mx = 0.5 * (#x a + #x b)
      val my = 0.5 * (#y a + #y b)
      val mz = 0.5 * (#z a + #z b)
      val mLen = Math.sqrt (mx * mx + my * my + mz * mz)
      val sag = Real.max (1.0e~12, 1.0 - mLen + 1.0e~12)
    in
      {minX = Real.min (#x a, #x b) - sag,
       minY = Real.min (#y a, #y b) - sag,
       minZ = Real.min (#z a, #z b) - sag,
       maxX = Real.max (#x a, #x b) + sag,
       maxY = Real.max (#y a, #y b) + sag,
       maxZ = Real.max (#z a, #z b) + sag}
    end

  fun boxesOverlap (a : edge_box, b : edge_box) : bool =
    #minX a <= #maxX b andalso #maxX a >= #minX b
    andalso #minY a <= #maxY b andalso #maxY a >= #minY b
    andalso #minZ a <= #maxZ b andalso #maxZ a >= #minZ b

  fun extractEdges (poly : s2_polygon) : (s2_point * s2_point) vector =
    let
      val acc = ref []
      val () =
        Vector.app (fn (l, _) =>
          let
            val vs = #verts l
            val n = Vector.length vs
          in
            Vector.appi (fn (i, u) =>
              let val v = Vector.sub (vs, if i + 1 = n then 0 else i + 1)
              in if not (pointEqual (u, v)) then acc := (u, v) :: !acc else () end) vs
          end) (#items poly)
    in
      Vector.fromList (List.rev (!acc))
    end

  fun polyClipBoxOverlap (a : s2_polygon, b : s2_polygon) : bool =
    Vector.exists (fn (la, _) =>
      Vector.exists (fn (lb, _) =>
        rectIntersects (#rectBound la, #rectBound lb)) (#items b)) (#items a)

  (* Vertex table with tolerance snapping (1e-13 rad) so shared intersections and
     T-junction vertices map to bit-identical s2_point IDs. *)
  fun runBoolean (opKind : bool_op, polyA : s2_polygon, polyB : s2_polygon) : s2_polygon =
    if polygonIsEmpty polyA then
      (case opKind of
         OpUnion => polyB
       | OpInter => emptyPolygon
       | OpDiff => emptyPolygon
       | OpXor => polyB)
    else if polygonIsEmpty polyB then
      (case opKind of
         OpUnion => polyA
       | OpInter => emptyPolygon
       | OpDiff => polyA
       | OpXor => polyA)
    else if #full polyA then
      (case opKind of
         OpUnion => fullPolygon
       | OpInter => polyB
       | OpDiff => complement polyB
       | OpXor => complement polyB)
    else if #full polyB then
      (case opKind of
         OpUnion => fullPolygon
       | OpInter => polyA
       | OpDiff => emptyPolygon
       | OpXor => complement polyA)
    else
      let
        val edgesA = extractEdges polyA
        val edgesB = extractEdges polyB
        val nA = Vector.length edgesA
        val nB = Vector.length edgesB
        val boxesA = Vector.map mkEdgeBox edgesA
        val boxesB = Vector.map mkEdgeBox edgesB
        val splitsA = Array.array (nA, ([] : s2_point list))
        val splitsB = Array.array (nB, ([] : s2_point list))
        val snapEps = 1.0e~13

        (* Collect exact crossings & point-on-edge incidences *)
        fun recordSplit (arr, idx, pt) =
          Array.update (arr, idx, pt :: Array.sub (arr, idx))

        fun checkPair (ia, ib) =
          if not (boxesOverlap (Vector.sub (boxesA, ia), Vector.sub (boxesB, ib))) then ()
          else
            let
              val (a0, a1) = Vector.sub (edgesA, ia)
              val (b0, b1) = Vector.sub (edgesB, ib)
            in
              case edgeIntersection (a0, a1, b0, b1) of
                SOME x =>
                  (if angleRad (x, a0) > snapEps andalso angleRad (x, a1) > snapEps then
                     recordSplit (splitsA, ia, x)
                   else ();
                   if angleRad (x, b0) > snapEps andalso angleRad (x, b1) > snapEps then
                     recordSplit (splitsB, ib, x)
                   else ())
              | NONE =>
                  (* Check endpoints lying on interior of the other edge *)
                  (if angleRad (b0, a0) > snapEps andalso angleRad (b0, a1) > snapEps
                      andalso pointToEdgeDistanceRad (b0, (a0, a1)) <= snapEps then
                     recordSplit (splitsA, ia, b0)
                   else ();
                   if angleRad (b1, a0) > snapEps andalso angleRad (b1, a1) > snapEps
                      andalso pointToEdgeDistanceRad (b1, (a0, a1)) <= snapEps then
                     recordSplit (splitsA, ia, b1)
                   else ();
                   if angleRad (a0, b0) > snapEps andalso angleRad (a0, b1) > snapEps
                      andalso pointToEdgeDistanceRad (a0, (b0, b1)) <= snapEps then
                     recordSplit (splitsB, ib, a0)
                   else ();
                   if angleRad (a1, b0) > snapEps andalso angleRad (a1, b1) > snapEps
                      andalso pointToEdgeDistanceRad (a1, (b0, b1)) <= snapEps then
                     recordSplit (splitsB, ib, a1)
                   else ())
            end

        val () =
          let
            fun outer ia =
              if ia >= nA then ()
              else
                let
                  fun inner ib =
                    if ib >= nB then ()
                    else (checkPair (ia, ib); inner (ib + 1))
                in
                  inner 0; outer (ia + 1)
                end
          in
            outer 0
          end

        (* Canonicalize all vertices within snapEps, preferring existing vertices of A and B *)
        val canonPts : s2_point list ref = ref []
        fun internPt (p : s2_point) : int * s2_point =
          let
            fun search ([], _) =
              let
                val idx = List.length (!canonPts)
              in
                canonPts := p :: !canonPts;
                (idx, p)
              end
              | search (q :: qs, idxRev) =
                  if pointEqual (p, q) orelse angleRad (p, q) <= snapEps then
                    (idxRev, q)
                  else
                    search (qs, idxRev - 1)
            val total = List.length (!canonPts)
          in
            search (!canonPts, total - 1)
          end

        (* Pre-intern original endpoints of A and B so original vertices are stable anchors *)
        val () = Vector.app (fn (u, v) => (ignore (internPt u); ignore (internPt v))) edgesA
        val () = Vector.app (fn (u, v) => (ignore (internPt u); ignore (internPt v))) edgesB

        (* Split each edge (u, v) along its ordered split points using s2Sign ordering *)
        fun splitEdgeList (edges, splitsArr) =
          let
            val n = Vector.length edges
            fun buildEdge (i, acc) =
              if i >= n then List.rev acc
              else
                let
                  val (u0, v0) = Vector.sub (edges, i)
                  val (iu, u) = internPt u0
                  val (iv, v) = internPt v0
                  val rawSplits = Array.sub (splitsArr, i)
                  val internedSplits =
                    List.foldl (fn (p, sAcc) =>
                      let val (id, pt) = internPt p
                      in
                        if id = iu orelse id = iv then sAcc
                        else if List.exists (fn (id', _) => id' = id) sAcc then sAcc
                        else (id, pt) :: sAcc
                      end) [] rawSplits
                  val normal = robustCrossProd (u, v)
                  fun cmpAlong ((_, p), (_, q)) =
                    let
                      val dp = angleRad (u, p)
                      val dq = angleRad (u, q)
                    in
                      if Real.abs (dp - dq) > 1.0e~12 then Real.compare (dp, dq)
                      else
                        let val s = s2Sign (normal, p, q)
                        in if s > 0 then LESS else if s < 0 then GREATER else EQUAL end
                    end
                  val sorted = ListSort.sort cmpAlong internedSplits
                  fun mkSegs (curId, curPt, [], sAcc) =
                        if curId = iv then sAcc
                        else (curId, iv, curPt, v) :: sAcc
                    | mkSegs (curId, curPt, (nid, npt) :: rest, sAcc) =
                        let val sAcc' = if curId = nid then sAcc else (curId, nid, curPt, npt) :: sAcc
                        in mkSegs (nid, npt, rest, sAcc') end
                in
                  buildEdge (i + 1, mkSegs (iu, u, sorted, acc))
                end
          in
            buildEdge (0, [])
          end

        val segsA = splitEdgeList (edgesA, splitsA)
        val segsB = splitEdgeList (edgesB, splitsB)

        (* Edge lookup helpers for coincident segments (same or opposite direction) *)
        fun edgeKey (u : int, v : int) : string =
          Int.toString u ^ ":" ^ Int.toString v

        val setB = StringTable.new (Int.max (16, List.length segsB * 2))
        val () = List.app (fn (u, v, _, _) => StringTable.insert (setB, edgeKey (u, v), ())) segsB
        val setA = StringTable.new (Int.max (16, List.length segsA * 2))
        val () = List.app (fn (u, v, _, _) => StringTable.insert (setA, edgeKey (u, v), ())) segsA

        fun hasB (u, v) = StringTable.member (setB, edgeKey (u, v))
        fun hasA (u, v) = StringTable.member (setA, edgeKey (u, v))

        val kept : (int * int * s2_point * s2_point) list ref = ref []
        fun emit (u, v, pu, pv) =
          if u <> v then kept := (u, v, pu, pv) :: !kept else ()

        (* Classify segments from A *)
        val () =
          List.app (fn (u, v, pu, pv) =>
            if hasB (u, v) then
              (* Coincident same direction: left in both, right in neither *)
              (case opKind of
                 OpUnion => emit (u, v, pu, pv)
               | OpInter => emit (u, v, pu, pv)
               | OpDiff => ()
               | OpXor => ())
            else if hasB (v, u) then
              (* Coincident opposite direction: left in A\B, right in B\A *)
              (case opKind of
                 OpUnion => ()
               | OpInter => ()
               | OpDiff => emit (u, v, pu, pv)
               | OpXor => ())
            else
              let
                val mid = interpolate 0.5 (pu, pv)
                val inB = containsPoint (polyB, mid)
              in
                case opKind of
                  OpUnion => if not inB then emit (u, v, pu, pv) else ()
                | OpInter => if inB then emit (u, v, pu, pv) else ()
                | OpDiff => if not inB then emit (u, v, pu, pv) else ()
                | OpXor => if not inB then emit (u, v, pu, pv) else emit (v, u, pv, pu)
              end) segsA

        (* Classify non-coincident segments from B *)
        val () =
          List.app (fn (u, v, pu, pv) =>
            if hasA (u, v) orelse hasA (v, u) then ()
            else
              let
                val mid = interpolate 0.5 (pu, pv)
                val inA = containsPoint (polyA, mid)
              in
                case opKind of
                  OpUnion => if not inA then emit (u, v, pu, pv) else ()
                | OpInter => if inA then emit (u, v, pu, pv) else ()
                | OpDiff => if inA then emit (v, u, pv, pu) else ()
                | OpXor => if not inA then emit (u, v, pu, pv) else emit (v, u, pv, pu)
              end) segsB

        val keptEdges = List.rev (!kept)
      in
        if null keptEdges then
          let
            val probe = normalize {x = 0.37123, y = ~0.51987, z = 0.76942}
            val inRes = evalOp (opKind, containsPoint (polyA, probe), containsPoint (polyB, probe))
          in
            if inRes then fullPolygon else emptyPolygon
          end
        else
          (* Assemble Eulerian directed segments into simple non-crossing loops *)
          let
            val nVerts = List.length (!canonPts)
            val ptArr = Array.fromList (List.rev (!canonPts))
            val outAdj = Array.array (nVerts, ([] : (int * int) list))
            val nEdges = List.length keptEdges
            val edgeTarget = Array.array (nEdges, 0)
            val edgeUsed = Array.array (nEdges, false)
            val () =
              let
                fun populate (_, []) = ()
                  | populate (eid, (u, v, _, _) :: rest) =
                      (Array.update (edgeTarget, eid, v);
                       Array.update (outAdj, u, (eid, v) :: Array.sub (outAdj, u));
                       populate (eid + 1, rest))
              in
                populate (0, keptEdges)
              end

            (* Pick unused outgoing edge from `curr` that is first CW from `curr -> prev` *)
            fun pickNext (prevId, currId) : (int * int) option =
              let
                val cands = List.filter (fn (eid, _) => not (Array.sub (edgeUsed, eid)))
                              (Array.sub (outAdj, currId))
                val pCurr = Array.sub (ptArr, currId)
                val pPrev = Array.sub (ptArr, prevId)
                fun better ((_, w1), (_, w2)) =
                  let
                    val pw1 = Array.sub (ptArr, w1)
                    val pw2 = Array.sub (ptArr, w2)
                  in
                    if w1 = w2 then false
                    else if w1 = prevId then true
                    else if w2 = prevId then false
                    else orderedCCW (pPrev, pw2, pw1, pCurr)
                  end
              in
                case cands of
                  [] => NONE
                | c :: cs =>
                    SOME (List.foldl (fn (x, best) => if better (x, best) then x else best) c cs)
              end

            fun traceLoop (startEdgeId, startU, firstV) : s2_point list option =
              let
                val () = Array.update (edgeUsed, startEdgeId, true)
                fun walk (prevId, currId, accIds) =
                  if currId = startU then SOME (List.rev accIds)
                  else
                    case pickNext (prevId, currId) of
                      NONE => NONE
                    | SOME (eid, nextId) =>
                        (Array.update (edgeUsed, eid, true);
                         walk (currId, nextId, nextId :: accIds))
              in
                case walk (startU, firstV, [firstV]) of
                  NONE => NONE
                | SOME ids =>
                    let
                      val pts = List.map (fn id => Array.sub (ptArr, id)) ids
                      val cleaned = cleanCycle pts
                    in
                      if List.length cleaned < 3 then NONE
                      else SOME cleaned
                    end
              end

            val assembledLoops : s2_loop list ref = ref []
            val () =
              let
                fun scanEdges (eid, rest) =
                  case rest of
                    [] => ()
                  | (u, v, _, _) :: tl =>
                      (if not (Array.sub (edgeUsed, eid)) then
                         case traceLoop (eid, u, v) of
                           NONE => ()
                         | SOME pts =>
                             let
                               val loop = loopFromPoints (Vector.fromList pts)
                               val a = loopAreaSteradians loop
                             in
                               if a > 1.0e~20 andalso a < fourPi - 1.0e~20 then
                                 assembledLoops := loop :: !assembledLoops
                               else ()
                             end
                       else ();
                       scanEdges (eid + 1, tl))
              in
                scanEdges (0, keptEdges)
              end
            val ls = List.rev (!assembledLoops)
          in
            if null ls then
              let
                val probe = normalize {x = 0.37123, y = ~0.51987, z = 0.76942}
                val inRes = evalOp (opKind, containsPoint (polyA, probe), containsPoint (polyB, probe))
              in
                if inRes then fullPolygon else emptyPolygon
              end
            else
              (* Every loop already has interior on its LEFT (shells CCW, holes CW).
                 Classify depth using loopContainsLoop on normalized regions. *)
              let
                val k = List.length ls
                val lVec = Vector.fromList ls
                val normVec = Vector.map loopNormalize lVec
                val depths =
                  Vector.tabulate (k, fn i =>
                    let
                      val bi = Vector.sub (normVec, i)
                      val li = Vector.sub (lVec, i)
                      val iIsHole = loopIsHole li
                      fun count (j, acc) =
                        if j >= k then acc
                        else if j = i then count (j + 1, acc)
                        else
                          let
                            val bj = Vector.sub (normVec, j)
                            val lj = Vector.sub (lVec, j)
                          in
                            if not (loopIsHole lj) andalso #area bj > #area bi + 1.0e~12
                               andalso loopContainsLoop (bj, bi) then
                              count (j + 1, acc + 1)
                            else if loopIsHole lj andalso iIsHole andalso #area bj < #area bi - 1.0e~12 then
                              count (j + 1, acc)
                            else
                              count (j + 1, acc)
                          end
                      val rawCnt = count (0, 0)
                      val d =
                        if rawCnt = 0 then 0
                        else if iIsHole then (if rawCnt mod 2 = 1 then rawCnt else rawCnt + 1)
                        else (if rawCnt mod 2 = 0 then rawCnt else rawCnt + 1)
                    in
                      (li, d)
                    end)
                (* Special case: multiple > 2*pi loops (e.g. S^2 \ (A U B)) *)
                val largeCount =
                  Vector.foldl (fn ((l, d), c) => if d = 0 andalso loopIsHole l then c + 1 else c) 0 depths
                val finalItems =
                  if largeCount <= 1 then depths
                  else
                    let
                      val firstLarge = ref true
                    in
                      Vector.map (fn (l, d) =>
                        if d = 0 andalso loopIsHole l then
                          if !firstLarge then (firstLarge := false; (l, 0))
                          else (l, 1)
                        else (l, d)) depths
                    end
              in
                {full = false, items = finalItems}
              end
          end
      end

  fun union (a, b) = runBoolean (OpUnion, a, b)
  fun intersection (a, b) = runBoolean (OpInter, a, b)
  fun difference (a, b) = runBoolean (OpDiff, a, b)
  fun symDifference (a, b) = runBoolean (OpXor, a, b)

  fun unionAll ([] : s2_polygon list) : s2_polygon = emptyPolygon
    | unionAll [p] = p
    | unionAll ps =
        let
          fun pairMerge [] = []
            | pairMerge [x] = [x]
            | pairMerge (x :: y :: rest) = union (x, y) :: pairMerge rest
          fun loop [x] = x
            | loop xs = loop (pairMerge xs)
        in
          loop ps
        end

  (* ---- Spherical buffer ---- *)

  fun edgeCapsuleLoop (a : s2_point, b : s2_point, r : real) : s2_loop =
    let
      val ang = angleRad (a, b)
      val cosR = Math.cos r
      val sinR = Math.sin r
      val n = robustCrossProd (a, b)
      val segSteps = Int.max (1, Real.ceil (ang / (pi / 16.0)))
      val capSteps = 8
      fun ptAt (p, dir) =
        normalize {
          x = cosR * #x p + sinR * #x dir,
          y = cosR * #y p + sinR * #y dir,
          z = cosR * #z p + sinR * #z dir
        }
      val negN = {x = ~(#x n), y = ~(#y n), z = ~(#z n)}
      (* CCW boundary: right side (a -> b) with interior on left *)
      fun rightSide (i, acc) =
        if i > segSteps then acc
        else
          let val p = interpolate (Real.fromInt i / Real.fromInt segSteps) (a, b)
          in rightSide (i + 1, ptAt (p, negN) :: acc) end
      (* Semicircle around b from -n through fwdB to +n (CCW) *)
      val fwdB = normalize (cross (n, b))
      fun capB (i, acc) =
        if i >= capSteps then acc
        else
          let
            val phi = pi * Real.fromInt i / Real.fromInt capSteps
            val dir = normalize {
              x = Math.cos phi * #x negN + Math.sin phi * #x fwdB,
              y = Math.cos phi * #y negN + Math.sin phi * #y fwdB,
              z = Math.cos phi * #z negN + Math.sin phi * #z fwdB
            }
          in
            capB (i + 1, ptAt (b, dir) :: acc)
          end
      (* Left side (b -> a) with interior on left *)
      fun leftSide (i, acc) =
        if i > segSteps then acc
        else
          let val p = interpolate (Real.fromInt i / Real.fromInt segSteps) (b, a)
          in leftSide (i + 1, ptAt (p, n) :: acc) end
      (* Semicircle around a from +n through bwdA to -n (CCW) *)
      val bwdA = normalize (cross (a, n))
      fun capA (i, acc) =
        if i >= capSteps then acc
        else
          let
            val phi = pi * Real.fromInt i / Real.fromInt capSteps
            val dir = normalize {
              x = Math.cos phi * #x n + Math.sin phi * #x bwdA,
              y = Math.cos phi * #y n + Math.sin phi * #y bwdA,
              z = Math.cos phi * #z n + Math.sin phi * #z bwdA
            }
          in
            capA (i + 1, ptAt (a, dir) :: acc)
          end
      val pts = capA (1, leftSide (0, capB (1, rightSide (0, []))))
    in
      loopFromPoints (Vector.fromList (List.rev pts))
    end

  fun bufferRad (radiusRad : real) (poly : s2_polygon) : s2_polygon =
    if not (Real.isFinite radiusRad) then
      failInvalid "GeoSphere.bufferRad: non-finite radius"
    else if polygonIsEmpty poly then
      emptyPolygon
    else if Real.== (radiusRad, 0.0) then
      poly
    else if radiusRad < 0.0 then
      complement (bufferRad (Real.abs radiusRad) (complement poly))
    else if #full poly orelse radiusRad >= pi then
      fullPolygon
    else if radiusRad > 1.2 then
      bufferRad (0.5 * radiusRad) (bufferRad (0.5 * radiusRad) poly)
    else
      let
        val capsules = ref [poly]
        val () =
          Vector.app (fn (l, _) =>
            let
              val vs = #verts l
              val n = Vector.length vs
            in
              Vector.appi (fn (i, a) =>
                let
                  val b = Vector.sub (vs, if i + 1 = n then 0 else i + 1)
                  val cl = edgeCapsuleLoop (a, b, radiusRad)
                in
                  capsules := fromLoops (Vector.fromList [cl]) :: !capsules
                end) vs
            end) (#items poly)
      in
        unionAll (List.rev (!capsules))
      end

  (* ---- GeoGeom <-> s2_polygon conversion ---- *)

  fun ringToLoop (normalizeCCW : bool) (ring : G.coord vector) : s2_loop option =
    let
      val pts = Vector.foldr (fn (c, acc) =>
        if not (G.isFiniteCoord c) then
          failInvalid "GeoSphere.fromGeoGeom: non-finite coordinate"
        else
          fromLonLatDeg (#x c, #y c) :: acc) [] ring
      val cleaned = cleanCycle pts
    in
      if List.length cleaned < 3 then NONE
      else
        let
          val l = loopFromPoints (Vector.fromList cleaned)
        in
          SOME (if normalizeCCW then loopNormalize l else l)
        end
    end

  fun fromGeoGeom (g : G.t) : s2_polygon =
    let
      fun conv (gm : G.geom) : s2_polygon =
        case gm of
          G.Point NONE => emptyPolygon
        | G.Point (SOME _) => failInvalid "GeoSphere.fromGeoGeom: Point is not an areal geometry"
        | G.LineString cs =>
            if Vector.length cs = 0 then emptyPolygon
            else failInvalid "GeoSphere.fromGeoGeom: LineString is not an areal geometry"
        | G.MultiPoint cs =>
            if Vector.length cs = 0 then emptyPolygon
            else failInvalid "GeoSphere.fromGeoGeom: MultiPoint is not an areal geometry"
        | G.MultiLineString ls =>
            if Vector.length ls = 0 then emptyPolygon
            else failInvalid "GeoSphere.fromGeoGeom: MultiLineString is not an areal geometry"
        | G.Polygon NONE => emptyPolygon
        | G.Polygon (SOME {exterior, holes}) =>
            (case ringToLoop true exterior of
               NONE => emptyPolygon
             | SOME extL =>
                 let
                   val holeLs =
                     Vector.foldr (fn (h, acc) =>
                       case ringToLoop false h of
                         NONE => acc
                       | SOME hl =>
                           let
                             val hNorm = loopNormalize hl
                           in
                             loopInvert hNorm :: acc
                           end) [] holes
                 in
                   fromLoops (Vector.fromList (extL :: holeLs))
                 end)
        | G.MultiPolygon ps =>
            let
              val polys = Vector.foldr (fn (p, acc) => conv (G.Polygon (SOME p)) :: acc) [] ps
            in
              unionAll polys
            end
        | G.GeometryCollection gs =>
            let
              val polys = Vector.foldr (fn (sub, acc) => conv sub :: acc) [] gs
            in
              unionAll polys
            end
    in
      conv (#geom g)
    end

  fun loopToRing (l : s2_loop) : G.coord vector =
    let
      val vs = #verts l
      val n = Vector.length vs
    in
      Vector.tabulate (n + 1, fn i =>
        let
          val p = Vector.sub (vs, if i = n then 0 else i)
          val (lon, lat) = toLonLatDeg p
        in
          G.xy (lon, lat)
        end)
    end

  fun toGeoGeom (poly : s2_polygon) : G.t =
    if polygonIsEmpty poly then
      G.make (SOME 4326) G.XY (G.Polygon NONE)
    else if #full poly then
      let
        val ring = Vector.fromList [
          G.xy (~180.0, ~90.0), G.xy (180.0, ~90.0),
          G.xy (180.0, 90.0), G.xy (~180.0, 90.0), G.xy (~180.0, ~90.0)
        ]
      in
        G.make (SOME 4326) G.XY (G.Polygon (SOME {exterior = ring, holes = Vector.fromList []}))
      end
    else
      let
        val items = #items poly
        val k = Vector.length items
        val shells = ref []
        val holes = ref []
        val () =
          Vector.app (fn (l, d) =>
            if d mod 2 = 0 then shells := (l, ref []) :: !shells
            else holes := l :: !holes) items
        val shellList = List.rev (!shells)
        val () =
          List.app (fn h =>
            let
              val hPos = loopNormalize h
              fun assign [] = ()
                | assign [(s, hs)] = hs := loopToRing h :: !hs
                | assign ((s, hs) :: rest) =
                    if loopContainsLoop (s, hPos) then hs := loopToRing h :: !hs
                    else assign rest
            in
              assign shellList
            end) (List.rev (!holes))
        val polyRecords =
          List.map (fn (s, hs) => {exterior = loopToRing s, holes = Vector.fromList (List.rev (!hs))})
            shellList
      in
        case polyRecords of
          [] => G.make (SOME 4326) G.XY (G.Polygon NONE)
        | [p] => G.make (SOME 4326) G.XY (G.Polygon (SOME p))
        | ps => G.make (SOME 4326) G.XY (G.MultiPolygon (Vector.fromList ps))
      end
end
