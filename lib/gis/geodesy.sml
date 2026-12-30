(* Ellipsoidal geodesy (Karney 2013 geodesics, rhumb lines, Haversine,
   Vincenty) and 3D reference-frame transforms (Geodetic, ECEF, ENU, NED) for
   lib/gis (docs/plans/lib/gis.md, M6).

   Implements: GEODESY *)
structure Geodesy :> GEODESY =
struct
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom
  structure S = Special

  type ellipsoid = {
    name : string,
    a : real,
    invF : real
  }

  type ecef = {
    x : real,
    y : real,
    z : real
  }

  type enu = {
    east : real,
    north : real,
    up : real
  }

  type ned = {
    north : real,
    east : real,
    down : real
  }

  val wgs84 : ellipsoid = {name = "WGS 84", a = 6378137.0, invF = 298.257223563}
  val grs80 : ellipsoid = {name = "GRS 1980", a = 6378137.0, invF = 298.257222101}
  val clarke1866 : ellipsoid = {name = "Clarke 1866", a = 6378206.4, invF = 294.9786982138982}
  val bessel1841 : ellipsoid = {name = "Bessel 1841", a = 6377397.155, invF = 299.1528128}
  val airy1830 : ellipsoid = {name = "Airy 1830", a = 6377563.396, invF = 299.3249646}
  val intl1924 : ellipsoid = {name = "International 1924", a = 6378388.0, invF = 297.0}
  val krassowsky1940 : ellipsoid = {name = "Krassowsky 1940", a = 6378245.0, invF = 298.3}
  val everest1830 : ellipsoid = {name = "Everest 1830 (1937 Adjustment)", a = 6377276.345, invF = 300.8017}
  val sphere : ellipsoid = {name = "Sphere", a = 6371008.7714, invF = 0.0}

  (* ---- IEEE-754 & trigonometric helpers ---- *)

  val deg2rad = Math.pi / 180.0
  val rad2deg = 180.0 / Math.pi
  val tol0 = Real.fromManExp {man = 0.5, exp = ~51}
  val tiny = Math.sqrt (Real.fromManExp {man = 0.5, exp = ~1021})
  val tol1 = 200.0 * tol0
  val tol2 = Math.sqrt tol0
  val tolb = tol0 * tol2
  val xthresh = 1000.0 * tol2

  fun atanh x =
    0.5 * (S.log1p x - S.log1p (~x))

  fun asinh x =
    let
      val y = Real.abs x
      val r =
        if y >= 1.0e8 then Math.ln y + Math.ln 2.0
        else S.log1p (y + (y * y) / (1.0 + Math.sqrt (1.0 + y * y)))
    in
      Real.copySign (r, x)
    end

  fun cbrt x =
    if Real.== (x, 0.0) then 0.0
    else Real.copySign (Math.pow (Real.abs x, 1.0 / 3.0), x)

  fun sum2 (u : real, v : real) =
    let
      val s = u + v
      val up = s - v
      val vpp = s - up
      val up2 = up - u
      val vpp2 = vpp - v
    in
      (s, ~(up2 + vpp2))
    end

  fun accAdd ((s, t), y) =
    let
      val (y1, u) = sum2 (y, t)
      val (s1, t1) = sum2 (s, y1)
    in
      if Real.== (s1, 0.0) then (s1 + u, 0.0)
      else (s1, t1 + u)
    end

  fun accResult (s : real, t : real) = s + t

  fun accRem ((s, t), p) =
    let
      val s1 = Real.rem (s, p)
      val (s2, t2) = sum2 (s1, t)
      val s3 = Real.rem (s2, p)
    in
      (s3, t2)
    end

  fun angNormalize x =
    let
      val r = Real.rem (x, 360.0)
      val r1 =
        if r <= ~180.0 then r + 360.0
        else if r > 180.0 then r - 360.0
        else r
    in
      if Real.== (r1, 0.0) then 0.0
      else if Real.== (r1, ~180.0) then 180.0
      else r1
    end

  fun angDiff (x, y) =
    let
      val (d0, t) = sum2 (angNormalize (~x), angNormalize y)
      val d1 = angNormalize d0
      val d2 = if Real.== (d1, 180.0) andalso t > 0.0 then ~180.0 else d1
    in
      sum2 (d2, t)
    end

  fun angRound x =
    let
      val z = 0.0625
      val y = Real.abs x
      val y1 = if y < z then z - (z - y) else y
    in
      if Real.== (x, 0.0) then 0.0
      else if x < 0.0 then ~y1
      else y1
    end

  fun sincosd x =
    let
      val r0 = Real.rem (x, 360.0)
      val q = Real.round (r0 / 90.0)
      val r = (r0 - 90.0 * Real.fromInt q) * deg2rad
      val s = Math.sin r
      val c = Math.cos r
      val (sinx, cosx) =
        case q mod 4 of
          0 => (s, c)
        | 1 => (c, ~s)
        | 2 => (~s, ~c)
        | _ => (~c, s)
    in
      if Real.== (x, 0.0) then (x, 1.0)
      else (0.0 + sinx, 0.0 + cosx)
    end

  fun atan2d (y, x) =
    let
      val (y1, x1, q0) =
        if Real.abs y > Real.abs x then (x, y, 2) else (y, x, 0)
      val (x2, q) =
        if x1 < 0.0 then (~x1, q0 + 1) else (x1, q0)
      val ang = Math.atan2 (y1, x2) * rad2deg
    in
      case q of
        0 => ang
      | 1 => (if Real.signBit y1 then ~180.0 else 180.0) - ang
      | 2 => 90.0 - ang
      | _ => ~90.0 + ang
    end

  fun nonNeg (x : real) =
    if x <= 0.0 then 0.0 else x

  fun norm2 (x, y) =
    let
      val r = S.hypot (x, y)
    in
      if Real.== (r, 0.0) then (0.0, 0.0) else (x / r, y / r)
    end

  (* ---- Domain checks & ellipsoid parameter helpers ---- *)

  fun checkFinite (label, x) =
    if Real.isFinite x then ()
    else E.failDetail (E.ProjectionDomain, "non-finite " ^ label, Real.toString x)

  fun checkLat (label, lat) =
    (checkFinite (label, lat);
     if lat < ~90.0 orelse lat > 90.0 then
       E.failDetail (E.ProjectionDomain, label ^ " out of [-90, 90]", Real.toString lat)
     else ())

  fun validateEllipsoid ({name = _, a, invF} : ellipsoid) =
    if not (Real.isFinite a) orelse a <= 0.0 then
      E.failDetail (E.InvalidCrs, "ellipsoid semi-major axis must be finite and positive", Real.toString a)
    else if not (Real.isFinite invF) orelse (not (Real.== (invF, 0.0)) andalso invF < 1.0) then
      E.failDetail (E.InvalidCrs, "ellipsoid invF must be 0.0 or >= 1.0", Real.toString invF)
    else ()

  fun customEllipsoid (e as {name, a, invF}) =
    (validateEllipsoid e; {name = name, a = a, invF = invF})

  fun flattening (e : ellipsoid) =
    (validateEllipsoid e;
     if Real.== (#invF e, 0.0) then 0.0 else 1.0 / #invF e)

  fun semiMinor (e : ellipsoid) =
    #a e * (1.0 - flattening e)

  fun eccentricitySq (e : ellipsoid) =
    let
      val f = flattening e
    in
      f * (2.0 - f)
    end

  fun secondEccentricitySq (e : ellipsoid) =
    let
      val f = flattening e
      val f1 = 1.0 - f
    in
      if Real.== (f1, 0.0) then Real.posInf
      else f * (2.0 - f) / (f1 * f1)
    end

  fun authalicRadiusSq (e : ellipsoid) =
    let
      val a = #a e
      val f = flattening e
      val f1 = 1.0 - f
      val b = a * f1
      val e2 = f * (2.0 - f)
    in
      if Real.== (e2, 0.0) then a * a
      else if Real.== (f1, 0.0) then 0.5 * a * a
      else
        let
          val ec = Math.sqrt e2
          val q = if ec < 1.0e~4 then 1.0 + e2 / 3.0 + (e2 * e2) / 5.0
                  else atanh ec / ec
        in
          0.5 * (a * a + b * b * q)
        end
    end

  fun authalicRadius e =
    Math.sqrt (authalicRadiusSq e)

  type geod_ctx = {
    a : real,
    f : real,
    f1 : real,
    e2 : real,
    ep2 : real,
    n : real,
    b : real,
    c2 : real,
    etol2 : real,
    a3x : real vector,
    c3x : real vector vector,
    c4x : real vector vector
  }

  fun makeCtx (ell : ellipsoid) : geod_ctx =
    let
      val () = validateEllipsoid ell
      val a = #a ell
      val f = if Real.== (#invF ell, 0.0) then 0.0 else 1.0 / #invF ell
      val f1 = 1.0 - f
      val () =
        if f1 <= 0.0 then
          E.failDetail (E.ProjectionDomain, "degenerate ellipsoid with zero semi-minor axis", #name ell)
        else ()
      val e2 = f * (2.0 - f)
      val ep2 = e2 / (f1 * f1)
      val n = f / (2.0 - f)
      val b = a * f1
      val c2 = authalicRadiusSq ell
      val etol2 = 0.1 * tol2 / Math.sqrt (Real.max (0.001, Real.abs f))
      val n2 = n * n
      val n3 = n2 * n
      val n4 = n2 * n2
      val n5 = n2 * n3
      val a3x = Vector.fromList [
        1.0,
        (n - 1.0) / 2.0,
        ((3.0 * n - 1.0) * n - 2.0) / 8.0,
        ((~n - 3.0) * n - 1.0) / 16.0,
        (~2.0 * n - 3.0) / 64.0,
        ~3.0 / 128.0
      ]
      val c3x = Vector.fromList [
        Vector.fromList [
          (1.0 - n) / 4.0,
          (1.0 - n2) / 8.0,
          (3.0 + 3.0 * n - n2) / 64.0,
          (5.0 + 2.0 * n) / 128.0,
          3.0 / 128.0
        ],
        Vector.fromList [
          0.0,
          (2.0 - 3.0 * n + n2) / 32.0,
          (3.0 - 2.0 * n - 3.0 * n2) / 64.0,
          (3.0 + n) / 128.0,
          5.0 / 256.0
        ],
        Vector.fromList [
          0.0,
          0.0,
          (5.0 - 9.0 * n + 5.0 * n2) / 192.0,
          (9.0 - 10.0 * n) / 384.0,
          7.0 / 512.0
        ],
        Vector.fromList [
          0.0,
          0.0,
          0.0,
          (7.0 - 14.0 * n) / 512.0,
          7.0 / 512.0
        ],
        Vector.fromList [
          0.0,
          0.0,
          0.0,
          0.0,
          21.0 / 2560.0
        ]
      ]
      val c4x = Vector.fromList [
        Vector.fromList [
          2.0 / 3.0 - 4.0 / 15.0 * n + 8.0 / 105.0 * n2 + 4.0 / 315.0 * n3 + 16.0 / 3465.0 * n4 + 20.0 / 9009.0 * n5,
          ~1.0 / 5.0 + 16.0 / 35.0 * n - 32.0 / 105.0 * n2 + 16.0 / 385.0 * n3 + 64.0 / 15015.0 * n4,
          ~2.0 / 105.0 - 32.0 / 315.0 * n + 1088.0 / 3465.0 * n2 - 1184.0 / 5005.0 * n3,
          11.0 / 315.0 - 368.0 / 3465.0 * n - 32.0 / 6435.0 * n2,
          4.0 / 1155.0 + 1088.0 / 45045.0 * n,
          97.0 / 15015.0
        ],
        Vector.fromList [
          0.0,
          1.0 / 45.0 - 16.0 / 315.0 * n + 32.0 / 945.0 * n2 - 16.0 / 3465.0 * n3 - 64.0 / 135135.0 * n4,
          ~2.0 / 105.0 + 64.0 / 945.0 * n - 128.0 / 1485.0 * n2 + 1984.0 / 45045.0 * n3,
          ~1.0 / 105.0 + 16.0 / 2079.0 * n + 5792.0 / 135135.0 * n2,
          4.0 / 1155.0 - 2944.0 / 135135.0 * n,
          1.0 / 9009.0
        ],
        Vector.fromList [
          0.0,
          0.0,
          4.0 / 525.0 - 32.0 / 1575.0 * n + 64.0 / 3465.0 * n2 - 32.0 / 5005.0 * n3,
          ~8.0 / 1575.0 + 128.0 / 5775.0 * n - 256.0 / 6825.0 * n2,
          ~8.0 / 1925.0 + 1856.0 / 225225.0 * n,
          8.0 / 10725.0
        ],
        Vector.fromList [
          0.0,
          0.0,
          0.0,
          8.0 / 2205.0 - 256.0 / 24255.0 * n + 512.0 / 45045.0 * n2,
          ~16.0 / 8085.0 + 1024.0 / 105105.0 * n,
          ~136.0 / 63063.0
        ],
        Vector.fromList [
          0.0,
          0.0,
          0.0,
          0.0,
          64.0 / 31185.0 - 512.0 / 81081.0 * n,
          ~128.0 / 135135.0
        ],
        Vector.fromList [
          0.0,
          0.0,
          0.0,
          0.0,
          0.0,
          128.0 / 99099.0
        ]
      ]
    in
      {
        a = a, f = f, f1 = f1, e2 = e2, ep2 = ep2, n = n, b = b,
        c2 = c2, etol2 = etol2, a3x = a3x, c3x = c3x, c4x = c4x
      }
    end

  (* ---- Karney (2013) 6th-order series ---- *)

  fun sinCosSeries (sinp, sinx, cosx, c : real vector) =
    let
      val ar = 2.0 * (cosx - sinx) * (cosx + sinx)
      fun loop (k, y0, y1) =
        if k < 0 then (y0, y1)
        else loop (k - 1, ar * y0 - y1 + Vector.sub (c, k), y0)
      val (y0, y1) = loop (Vector.length c - 1, 0.0, 0.0)
    in
      if sinp then 2.0 * sinx * cosx * y0 else cosx * (y0 - y1)
    end

  fun a1m1f eps =
    let
      val eps2 = eps * eps
      val t = (((eps2 + 4.0) * eps2 + 64.0) * eps2) / 256.0
    in
      (t + eps) / (1.0 - eps)
    end

  fun c1f eps =
    let
      val eps2 = eps * eps
      val eps3 = eps * eps2
      val eps4 = eps2 * eps2
      val eps5 = eps2 * eps3
      val eps6 = eps3 * eps3
    in
      Vector.fromList [
        ((~1.0 * eps2 + 6.0) * eps2 - 16.0) * eps / 32.0,
        ((~9.0 * eps2 + 64.0) * eps2 - 128.0) * eps2 / 2048.0,
        (9.0 * eps2 - 16.0) * eps3 / 768.0,
        (3.0 * eps2 - 5.0) * eps4 / 512.0,
        ~7.0 * eps5 / 1280.0,
        ~7.0 * eps6 / 2048.0
      ]
    end

  fun c1pf eps =
    let
      val eps2 = eps * eps
      val eps3 = eps * eps2
      val eps4 = eps2 * eps2
      val eps5 = eps2 * eps3
      val eps6 = eps3 * eps3
    in
      Vector.fromList [
        ((205.0 * eps2 - 432.0) * eps2 + 768.0) * eps / 1536.0,
        ((4005.0 * eps2 - 4736.0) * eps2 + 3840.0) * eps2 / 12288.0,
        (116.0 - 225.0 * eps2) * eps3 / 384.0,
        (2695.0 - 7173.0 * eps2) * eps4 / 7680.0,
        3467.0 * eps5 / 7680.0,
        38081.0 * eps6 / 61440.0
      ]
    end

  fun a2m1f eps =
    let
      val eps2 = eps * eps
      val t = ~(((11.0 * eps2 + 28.0) * eps2 + 192.0) * eps2) / 256.0
    in
      (t - eps) / (1.0 + eps)
    end

  fun c2f eps =
    let
      val eps2 = eps * eps
      val eps3 = eps * eps2
      val eps4 = eps2 * eps2
      val eps5 = eps2 * eps3
      val eps6 = eps3 * eps3
    in
      Vector.fromList [
        ((1.0 * eps2 + 2.0) * eps2 + 16.0) * eps / 32.0,
        ((35.0 * eps2 + 64.0) * eps2 + 384.0) * eps2 / 2048.0,
        (15.0 * eps2 + 80.0) * eps3 / 768.0,
        (7.0 * eps2 + 35.0) * eps4 / 512.0,
        63.0 * eps5 / 1280.0,
        77.0 * eps6 / 2048.0
      ]
    end

  fun evalPoly (v, lo, eps) =
    let
      fun loop (k, acc) =
        if k < lo then acc
        else loop (k - 1, acc * eps + Vector.sub (v, k))
    in
      loop (Vector.length v - 1, 0.0)
    end

  fun a3f (ctx : geod_ctx, eps) =
    evalPoly (#a3x ctx, 0, eps)

  fun c3f (ctx : geod_ctx, eps) =
    Vector.tabulate (5, fn m =>
      let
        val row = Vector.sub (#c3x ctx, m)
        val p = evalPoly (row, m, eps)
        fun mulPow (0, acc) = acc
          | mulPow (k, acc) = mulPow (k - 1, acc * eps)
      in
        mulPow (m + 1, p)
      end)

  fun c4f (ctx : geod_ctx, eps) =
    Vector.tabulate (6, fn l =>
      let
        val row = Vector.sub (#c4x ctx, l)
        val p = evalPoly (row, l, eps)
        fun mulPow (0, acc) = acc
          | mulPow (k, acc) = mulPow (k - 1, acc * eps)
      in
        mulPow (l, p)
      end)

  fun lengths (ctx : geod_ctx, eps, sig12, ssig1, csig1, dn1, ssig2, csig2, dn2, cbet1, cbet2, scalep) =
    let
      val c1a = c1f eps
      val c2a = c2f eps
      val a1 = a1m1f eps
      val ab1 = (1.0 + a1) * (sinCosSeries (true, ssig2, csig2, c1a) - sinCosSeries (true, ssig1, csig1, c1a))
      val a2 = a2m1f eps
      val ab2 = (1.0 + a2) * (sinCosSeries (true, ssig2, csig2, c2a) - sinCosSeries (true, ssig1, csig1, c2a))
      val m0x = a1 - a2
      val j12 = m0x * sig12 + (ab1 - ab2)
      val m12b = dn2 * (csig1 * ssig2) - dn1 * (ssig1 * csig2) - csig1 * csig2 * j12
      val s12b = (1.0 + a1) * sig12 + ab1
      val (m12Scale, m21Scale) =
        if scalep then
          let
            val csig12 = csig1 * csig2 + ssig1 * ssig2
            val t = #ep2 ctx * (cbet1 - cbet2) * (cbet1 + cbet2) / (dn1 + dn2)
          in
            (csig12 + (t * ssig2 - csig2 * j12) * ssig1 / dn1,
             csig12 - (t * ssig1 - csig1 * j12) * ssig2 / dn2)
          end
        else (0.0, 0.0)
    in
      (s12b, m12b, m12Scale, m21Scale)
    end

  (* ---- Direct geodesic problem ---- *)

  type direct_line = {
    ctx : geod_ctx,
    lon1Norm : real,
    salp1 : real,
    calp1 : real,
    dn1 : real,
    salp0 : real,
    calp0 : real,
    ssig1 : real,
    csig1 : real,
    somg1 : real,
    comg1 : real,
    k2 : real,
    eps : real,
    a1m1 : real,
    a2m1 : real,
    c1a : real vector,
    c1pa : real vector,
    c2a : real vector,
    c3a : real vector,
    c4a : real vector,
    b11 : real,
    b21 : real,
    b31 : real,
    b41 : real,
    stau1 : real,
    ctau1 : real
  }

  fun prepareDirect (ell, latDeg, lonDeg, aziDeg) : direct_line =
    let
      val () = (checkLat ("latDeg", latDeg);
                checkFinite ("lonDeg", lonDeg);
                checkFinite ("aziDeg", aziDeg))
      val ctx = makeCtx ell
      val azi1 = angRound (angNormalize aziDeg)
      val (salp1, calp1) = sincosd azi1
      val (sbet1a, cbet1a) = sincosd (angRound latDeg)
      val (sbet1, cbet1b) = norm2 (sbet1a * #f1 ctx, cbet1a)
      val cbet1 = Real.max (tiny, cbet1b)
      val dn1 = Math.sqrt (1.0 + #ep2 ctx * sbet1 * sbet1)
      val salp0 = salp1 * cbet1
      val calp0 = S.hypot (calp1, salp1 * sbet1)
      val (ssig1, csig1) =
        norm2 (sbet1, if not (Real.== (sbet1, 0.0)) orelse not (Real.== (calp1, 0.0)) then cbet1 * calp1 else 1.0)
      val somg1 = salp0 * sbet1
      val comg1 = if not (Real.== (sbet1, 0.0)) orelse not (Real.== (calp1, 0.0)) then cbet1 * calp1 else 1.0
      val k2 = calp0 * calp0 * #ep2 ctx
      val eps = k2 / (2.0 * (1.0 + Math.sqrt (1.0 + k2)) + k2)
      val a1m1 = a1m1f eps
      val a2m1 = a2m1f eps
      val c1a = c1f eps
      val c1pa = c1pf eps
      val c2a = c2f eps
      val c3a = c3f (ctx, eps)
      val c4a = c4f (ctx, eps)
      val b11 = sinCosSeries (true, ssig1, csig1, c1a)
      val b21 = sinCosSeries (true, ssig1, csig1, c2a)
      val b31 = sinCosSeries (true, ssig1, csig1, c3a)
      val b41 = sinCosSeries (false, ssig1, csig1, c4a)
      val s = Math.sin b11
      val c = Math.cos b11
      val stau1 = ssig1 * c + csig1 * s
      val ctau1 = csig1 * c - ssig1 * s
    in
      {
        ctx = ctx,
        lon1Norm = angNormalize lonDeg,
        salp1 = salp1,
        calp1 = calp1,
        dn1 = dn1,
        salp0 = salp0,
        calp0 = calp0,
        ssig1 = ssig1,
        csig1 = csig1,
        somg1 = somg1,
        comg1 = comg1,
        k2 = k2,
        eps = eps,
        a1m1 = a1m1,
        a2m1 = a2m1,
        c1a = c1a,
        c1pa = c1pa,
        c2a = c2a,
        c3a = c3a,
        c4a = c4a,
        b11 = b11,
        b21 = b21,
        b31 = b31,
        b41 = b41,
        stau1 = stau1,
        ctau1 = ctau1
      }
    end

  fun directOnLine (line : direct_line, sMeters) =
    let
      val () = checkFinite ("sMeters", sMeters)
      val ctx = #ctx line
      val tau12 = sMeters / (#b ctx * (1.0 + #a1m1 line))
      val s = Math.sin tau12
      val c = Math.cos tau12
      val b12 = sinCosSeries (true, #stau1 line * c + #ctau1 line * s, #ctau1 line * c - #stau1 line * s, #c1pa line)
      val sig12 = tau12 + b12 + #b11 line
      val ssig12 = Math.sin sig12
      val csig12 = Math.cos sig12
      val ssig2 = #ssig1 line * csig12 + #csig1 line * ssig12
      val csig2 = #csig1 line * csig12 - #ssig1 line * ssig12
      val dn2 = Math.sqrt (1.0 + #k2 line * ssig2 * ssig2)
      val c1b = sinCosSeries (true, ssig2, csig2, #c1a line)
      val b22 = sinCosSeries (true, ssig2, csig2, #c2a line)
      val ab1 = (1.0 + #a1m1 line) * (c1b - #b11 line)
      val ab2 = (1.0 + #a2m1 line) * (b22 - #b21 line)
      val j12 = (#a1m1 line - #a2m1 line) * sig12 + (ab1 - ab2)
      val somg2 = #salp0 line * ssig2
      val comg2 = csig2
      val salp2 = #salp0 line
      val calp2 = #calp0 line * csig2
      val omg12 = Math.atan2 (somg2 * #comg1 line - comg2 * #somg1 line,
                              comg2 * #comg1 line + somg2 * #somg1 line)
      val b32 = sinCosSeries (true, ssig2, csig2, #c3a line)
      val lam12 = omg12 - #f ctx * a3f (ctx, #eps line) * #salp0 line * (sig12 + (b32 - #b31 line))
      val lon12 = lam12 * rad2deg
      val lon2 = angNormalize (#lon1Norm line + angNormalize lon12)
      val sbet2 = #calp0 line * ssig2
      val cbet2a = S.hypot (#salp0 line, #calp0 line * csig2)
      val cbet2 = if Real.== (cbet2a, 0.0) then tiny else cbet2a
      val lat2 = atan2d (sbet2, #f1 ctx * cbet2)
      val azi2 = atan2d (salp2, calp2)
      val m12 = #b ctx * (dn2 * (#csig1 line * ssig2) - #dn1 line * (#ssig1 line * csig2) - #csig1 line * csig2 * j12)
      val t = #k2 line * (ssig2 - #ssig1 line) * (ssig2 + #ssig1 line) / (#dn1 line + dn2)
      val m12Scale = csig12 + (t * ssig2 - csig2 * j12) * #ssig1 line / #dn1 line
      val m21Scale = csig12 - (t * #ssig1 line - #csig1 line * j12) * ssig2 / dn2
      val b42 = sinCosSeries (false, ssig2, csig2, #c4a line)
      val (salp12, calp12) =
        if Real.== (#calp0 line, 0.0) orelse Real.== (#salp0 line, 0.0) then
          let
            val salp12a = salp2 * #calp1 line - calp2 * #salp1 line
            val calp12a = calp2 * #calp1 line + salp2 * #salp1 line
          in
            if Real.== (salp12a, 0.0) andalso calp12a < 0.0 then
              (tiny * #calp1 line, ~1.0)
            else (salp12a, calp12a)
          end
        else
          let
            val dsig =
              if csig12 <= 0.0 then #csig1 line * (1.0 - csig12) + ssig12 * #ssig1 line
              else ssig12 * (#csig1 line * ssig12 / (1.0 + csig12) + #ssig1 line)
          in
            (#calp0 line * #salp0 line * dsig,
             #salp0 line * #salp0 line + #calp0 line * #calp0 line * #csig1 line * csig2)
          end
      val area = #c2 ctx * Math.atan2 (salp12, calp12) +
                 #e2 ctx * #a ctx * #a ctx * #calp0 line * #salp0 line * (b42 - #b41 line)
    in
      {
        latDeg = lat2,
        lonDeg = lon2,
        azi2Deg = azi2,
        arcDeg = sig12 * rad2deg,
        m12 = m12,
        M12 = m12Scale,
        M21 = m21Scale,
        S12 = area
      }
    end

  fun direct ell {latDeg, lonDeg, aziDeg, sMeters} =
    directOnLine (prepareDirect (ell, latDeg, lonDeg, aziDeg), sMeters)

  (* ---- Inverse geodesic problem (Karney 2013 Astroid + Newton) ---- *)

  fun astroid (x, y) =
    let
      val p = x * x
      val q = y * y
      val r = (p + q - 1.0) / 6.0
    in
      if Real.== (q, 0.0) andalso r <= 0.0 then 0.0
      else
        let
          val s = p * q / 4.0
          val r2 = r * r
          val r3 = r * r2
          val disc = s * (s + 2.0 * r3)
          val u =
            if disc >= 0.0 then
              let
                val t3a = s + r3
                val t3 = t3a + Real.copySign (Math.sqrt disc, t3a)
                val t = cbrt t3
              in
                r + t + (if Real.== (t, 0.0) then 0.0 else r2 / t)
              end
            else
              let
                val ang = Math.atan2 (Math.sqrt (~disc), ~(s + r3))
              in
                r * (1.0 + 2.0 * Math.cos (ang / 3.0))
              end
          val v = Math.sqrt (u * u + q)
          val uv = if u < 0.0 then q / (v - u) else u + v
          val w = (uv - q) / (2.0 * v)
        in
          uv / (Math.sqrt (uv + w * w) + w)
        end
    end

  fun lambda12 (ctx : geod_ctx, sbet1, cbet1, dn1, sbet2, cbet2, dn2, salp1, calp1In, slam120, clam120, diffp) =
    let
      val calp1 =
        if Real.== (sbet1, 0.0) andalso Real.== (calp1In, 0.0) then ~tiny else calp1In
      val salp0 = salp1 * cbet1
      val calp0 = S.hypot (calp1, salp1 * sbet1)
      val (ssig1, csig1) =
        norm2 (sbet1, if not (Real.== (sbet1, 0.0)) orelse not (Real.== (calp1, 0.0)) then cbet1 * calp1 else 1.0)
      val somg1 = salp0 * sbet1
      val comg1 = if not (Real.== (sbet1, 0.0)) orelse not (Real.== (calp1, 0.0)) then cbet1 * calp1 else 1.0
      val salp2 = if not (Real.== (cbet2, cbet1)) then salp0 / cbet2 else salp1
      val calp2 =
        if not (Real.== (cbet2, cbet1)) orelse not (Real.== (Real.abs sbet2, ~sbet1)) then
          let
            val t =
              if cbet1 < ~sbet1 then (cbet2 - cbet1) * (cbet1 + cbet2)
              else (sbet1 - sbet2) * (sbet1 + sbet2)
          in
            Math.sqrt (Real.max (0.0, (calp1 * cbet1) * (calp1 * cbet1) + t)) / cbet2
          end
        else Real.abs calp1
      val (ssig2, csig2) =
        norm2 (sbet2, if not (Real.== (sbet2, 0.0)) orelse not (Real.== (calp2, 0.0)) then cbet2 * calp2 else 1.0)
      val somg2 = salp0 * sbet2
      val comg2 = if not (Real.== (sbet2, 0.0)) orelse not (Real.== (calp2, 0.0)) then cbet2 * calp2 else 1.0
      val sig12 = Math.atan2 (nonNeg (csig1 * ssig2 - ssig1 * csig2), csig1 * csig2 + ssig1 * ssig2)
      val somg12 = nonNeg (comg1 * somg2 - somg1 * comg2)
      val comg12 = comg1 * comg2 + somg1 * somg2
      val eta = Math.atan2 (somg12 * clam120 - comg12 * slam120, comg12 * clam120 + somg12 * slam120)
      val k2 = calp0 * calp0 * #ep2 ctx
      val eps = k2 / (2.0 * (1.0 + Math.sqrt (1.0 + k2)) + k2)
      val c3a = c3f (ctx, eps)
      val b312 = sinCosSeries (true, ssig2, csig2, c3a) - sinCosSeries (true, ssig1, csig1, c3a)
      val domg12 = ~(#f ctx) * a3f (ctx, eps) * salp0 * (sig12 + b312)
      val lam12 = eta + domg12
      val dlam12 =
        if diffp then
          if Real.== (calp2, 0.0) then ~2.0 * #f1 ctx * dn1 / sbet1
          else
            let
              val (_, dummy, _, _) = lengths (ctx, eps, sig12, ssig1, csig1, dn1, ssig2, csig2, dn2, cbet1, cbet2, false)
            in
              dummy * #f1 ctx / (calp2 * cbet2)
            end
        else 0.0
    in
      (lam12, salp2, calp2, sig12, ssig1, csig1, ssig2, csig2, eps, domg12, dlam12)
    end

  fun inverseStart (ctx : geod_ctx, sbet1, cbet1, sbet2, cbet2, lam12, slam12, clam12) =
    let
      val sbet12 = sbet2 * cbet1 - cbet2 * sbet1
      val cbet12 = cbet2 * cbet1 + sbet2 * sbet1
      val sbet12a = sbet2 * cbet1 + cbet2 * sbet1
      val shortline = cbet12 >= 0.0 andalso sbet12 < 0.5 andalso cbet2 * lam12 < 0.5
      val (somg12, comg12, dnm) =
        if shortline then
          let
            val sbetm2a = (sbet1 + sbet2) * (sbet1 + sbet2)
            val sbetm2 = sbetm2a / (sbetm2a + (cbet1 + cbet2) * (cbet1 + cbet2))
            val d = Math.sqrt (1.0 + #ep2 ctx * sbetm2)
            val omg12 = lam12 / (#f1 ctx * d)
          in
            (Math.sin omg12, Math.cos omg12, d)
          end
        else (slam12, clam12, 0.0)
      val salp1a = cbet2 * somg12
      val calp1a =
        if comg12 >= 0.0 then
          sbet12 + cbet2 * sbet1 * somg12 * somg12 / (1.0 + comg12)
        else
          sbet12a - cbet2 * sbet1 * somg12 * somg12 / (1.0 - comg12)
      val ssig12 = S.hypot (salp1a, calp1a)
      val csig12 = sbet1 * sbet2 + cbet1 * cbet2 * comg12
    in
      if shortline andalso ssig12 < #etol2 ctx then
        let
          val salp2a = cbet1 * somg12
          val calp2a =
            sbet12 - cbet1 * sbet2 *
              (if comg12 >= 0.0 then somg12 * somg12 / (1.0 + comg12) else 1.0 - comg12)
          val (salp2, calp2) = norm2 (salp2a, calp2a)
          val (salp1, calp1) =
            if salp1a <= 0.0 then (1.0, 0.0) else norm2 (salp1a, calp1a)
        in
          (Math.atan2 (ssig12, csig12), salp1, calp1, salp2, calp2, dnm)
        end
      else if Real.abs (#n ctx) > 0.1 orelse csig12 >= 0.0 orelse
              ssig12 >= 6.0 * Real.abs (#n ctx) * Math.pi * cbet1 * cbet1 then
        let
          val (salp1, calp1) =
            if salp1a <= 0.0 then (1.0, 0.0) else norm2 (salp1a, calp1a)
        in
          (~1.0, salp1, calp1, 0.0, 0.0, 0.0)
        end
      else
        let
          val lam12x = Math.atan2 (~slam12, ~clam12)
          val k2 = sbet1 * sbet1 * #ep2 ctx
          val eps = k2 / (2.0 * (1.0 + Math.sqrt (1.0 + k2)) + k2)
          val lamscale = #f ctx * cbet1 * a3f (ctx, eps) * Math.pi
          val betscale = lamscale * cbet1
          val x = lam12x / lamscale
          val y = sbet12a / betscale
          val (salp1b, calp1b) =
            if y > ~tol1 andalso x > ~1.0 - xthresh then
              let
                val sa = Real.min (1.0, ~x)
              in
                (sa, ~(Math.sqrt (Real.max (0.0, 1.0 - sa * sa))))
              end
            else
              let
                val k = astroid (x, y)
                val omg12a = lamscale * (~x * k / (1.0 + k))
                val somg = Math.sin omg12a
                val comg = ~(Math.cos omg12a)
              in
                (cbet2 * somg,
                 sbet12a - cbet2 * sbet1 * somg * somg / (1.0 - comg))
              end
          val (salp1, calp1) =
            if salp1b <= 0.0 then (1.0, 0.0) else norm2 (salp1b, calp1b)
        in
          (~1.0, salp1, calp1, 0.0, 0.0, 0.0)
        end
    end

  fun inverse ell {lat1Deg, lon1Deg, lat2Deg, lon2Deg} =
    let
      val () = (checkLat ("lat1Deg", lat1Deg);
                checkLat ("lat2Deg", lat2Deg);
                checkFinite ("lon1Deg", lon1Deg);
                checkFinite ("lon2Deg", lon2Deg))
      val ctx = makeCtx ell
      val (lon12Raw, lon12Err) = angDiff (lon1Deg, lon2Deg)
      val lonsign0 = if lon12Raw < 0.0 then ~1.0 else 1.0
      val lon12 = Real.abs lon12Raw
      val lon12Err1 = lonsign0 * lon12Err
      val domg = (180.0 - lon12) - lon12Err1
      val (slam12, clam12) =
        if lon12 > 90.0 then
          let val (s, c) = sincosd domg in (s, ~c) end
        else sincosd lon12
      val lam12 = lon12 * deg2rad
      val lat1a = angRound lat1Deg
      val lat2a = angRound lat2Deg
      val (swapp, lonsign1, lat1b, lat2b) =
        if Real.abs lat1a < Real.abs lat2a then (~1.0, ~lonsign0, lat2a, lat1a)
        else (1.0, lonsign0, lat1a, lat2a)
      val latsign = if lat1b > 0.0 then ~1.0 else 1.0
      val lat1 = lat1b * latsign
      val lat2 = lat2b * latsign
      val (sb1, cb1) = sincosd lat1
      val (sbet1, cbet1a) = norm2 (sb1 * #f1 ctx, cb1)
      val cbet1 = Real.max (tiny, cbet1a)
      val (sb2, cb2) = sincosd lat2
      val (sbet2a, cbet2a) = norm2 (sb2 * #f1 ctx, cb2)
      val cbet2b = Real.max (tiny, cbet2a)
      val (sbet2, cbet2) =
        if cbet1 < ~sbet1 then
          (if Real.== (cbet2b, cbet1) then Real.copySign (sbet1, sbet2a) else sbet2a, cbet2b)
        else
          (sbet2a, if Real.== (Real.abs sbet2a, ~sbet1) then cbet1 else cbet2b)
      val dn1 = Math.sqrt (1.0 + #ep2 ctx * sbet1 * sbet1)
      val dn2 = Math.sqrt (1.0 + #ep2 ctx * sbet2 * sbet2)
      val meridian0 = Real.== (lat1, ~90.0) orelse Real.== (slam12, 0.0)

      fun solveGeneral () =
        let
          val (sig12s, salp1s, calp1s, salp2s, calp2s, dnm) =
            inverseStart (ctx, sbet1, cbet1, sbet2, cbet2, lam12, slam12, clam12)
        in
          if sig12s >= 0.0 then
            let
              val s12x = sig12s * #b ctx * dnm
              val m12x = dnm * dnm * #b ctx * Math.sin (sig12s / dnm)
              val sc = Math.cos (sig12s / dnm)
            in
              (s12x, m12x, sc, sc, sig12s * rad2deg, salp1s, calp1s, salp2s, calp2s, false)
            end
          else
            let
              fun newton (numit, salp1, calp1, salp1a, calp1a, salp1b, calp1b, tripn, tripb) =
                let
                  val (v, salp2, calp2, sig12, ssig1, csig1, ssig2, csig2, eps, _, dv) =
                    lambda12 (ctx, sbet1, cbet1, dn1, sbet2, cbet2, dn2, salp1, calp1, slam12, clam12, numit < 990)
                  val tol = (if tripn then 8.0 else 1.0) * tol0
                in
                  if tripb orelse Real.abs v < tol orelse numit >= 1000 then
                    (eps, sig12, ssig1, csig1, ssig2, csig2, salp1, calp1, salp2, calp2)
                  else
                    let
                      val (salp1b', calp1b', salp1a', calp1a') =
                        if v > 0.0 andalso (numit > 50 orelse calp1 / salp1 > calp1b / salp1b) then
                          (salp1, calp1, salp1a, calp1a)
                        else if v < 0.0 andalso (numit > 50 orelse calp1 / salp1 < calp1a / salp1a) then
                          (salp1b, calp1b, salp1, calp1)
                        else
                          (salp1b, calp1b, salp1a, calp1a)
                      val usedNewton =
                        if numit < 990 andalso dv > 0.0 then
                          let
                            val dalp1 = ~v / dv
                            val sdalp1 = Math.sin dalp1
                            val cdalp1 = Math.cos dalp1
                            val nsalp1 = salp1 * cdalp1 + calp1 * sdalp1
                          in
                            if nsalp1 > 0.0 andalso Real.abs dalp1 < Math.pi then
                              let
                                val ncalp1 = calp1 * cdalp1 - salp1 * sdalp1
                                val (sa, ca) = norm2 (nsalp1, ncalp1)
                              in
                                SOME (sa, ca, Real.abs v <= 16.0 * tol0)
                              end
                            else NONE
                          end
                        else NONE
                    in
                      case usedNewton of
                        SOME (sa, ca, tripn') =>
                          newton (numit + 1, sa, ca, salp1a', calp1a', salp1b', calp1b', tripn', false)
                      | NONE =>
                          let
                            val (sa, ca) = norm2 (0.5 * (salp1a' + salp1b'), 0.5 * (calp1a' + calp1b'))
                            val tripb' =
                              Real.abs (salp1a' - sa) + (calp1a' - ca) < tolb orelse
                              Real.abs (sa - salp1b') + (ca - calp1b') < tolb
                          in
                            newton (numit + 1, sa, ca, salp1a', calp1a', salp1b', calp1b', false, tripb')
                          end
                    end
                end
              val (eps, sig12, ssig1, csig1, ssig2, csig2, salp1, calp1, salp2, calp2) =
                newton (0, salp1s, calp1s, tiny, 1.0, tiny, ~1.0, false, false)
              val (s12b, m12b, m12Scale, m21Scale) =
                lengths (ctx, eps, sig12, ssig1, csig1, dn1, ssig2, csig2, dn2, cbet1, cbet2, true)
            in
              (s12b * #b ctx, m12b * #b ctx, m12Scale, m21Scale, sig12 * rad2deg, salp1, calp1, salp2, calp2, false)
            end
        end

      val (s12x, m12x, m12Scale0, m21Scale0, a12, salp1_0, calp1_0, salp2_0, calp2_0, _) =
        if meridian0 then
          let
            val calp1 = clam12
            val salp1 = slam12
            val calp2 = 1.0
            val salp2 = 0.0
            val ssig1 = sbet1
            val csig1 = calp1 * cbet1
            val ssig2 = sbet2
            val csig2 = calp2 * cbet2
            val sig12 = Math.atan2 (nonNeg (csig1 * ssig2 - ssig1 * csig2),
                                    csig1 * csig2 + ssig1 * ssig2)
            val (s12b, m12b, m12Scale, m21Scale) =
              lengths (ctx, #n ctx, sig12, ssig1, csig1, dn1, ssig2, csig2, dn2, cbet1, cbet2, true)
          in
            if sig12 < 1.0 orelse m12b >= 0.0 then
              if sig12 < 3.0 * tiny then
                (0.0, 0.0, 1.0, 1.0, 0.0, salp1, calp1, salp2, calp2, true)
              else
                (s12b * #b ctx, m12b * #b ctx, m12Scale, m21Scale, sig12 * rad2deg, salp1, calp1, salp2, calp2, true)
            else
              solveGeneral ()
          end
        else if Real.== (sbet1, 0.0) andalso (#f ctx <= 0.0 orelse domg >= #f ctx * 180.0) then
          let
            val sig12 = lam12 / #f1 ctx
            val sc = Math.cos sig12
          in
            (#a ctx * lam12, #b ctx * Math.sin sig12, sc, sc, lon12 / #f1 ctx, 1.0, 0.0, 1.0, 0.0, false)
          end
        else
          solveGeneral ()

      (* Area S12 *)
      val salp0 = salp1_0 * cbet1
      val calp0 = S.hypot (calp1_0, salp1_0 * sbet1)
      val area0 =
        if not (Real.== (calp0, 0.0)) andalso not (Real.== (salp0, 0.0)) then
          let
            val (ssig1, csig1) = norm2 (sbet1, calp1_0 * cbet1)
            val (ssig2, csig2) = norm2 (sbet2, calp2_0 * cbet2)
            val k2 = calp0 * calp0 * #ep2 ctx
            val eps = k2 / (2.0 * (1.0 + Math.sqrt (1.0 + k2)) + k2)
            val c4a = c4f (ctx, eps)
            val b41 = sinCosSeries (false, ssig1, csig1, c4a)
            val b42 = sinCosSeries (false, ssig2, csig2, c4a)
            val csig12 = csig1 * csig2 + ssig1 * ssig2
            val ssig12 = csig1 * ssig2 - ssig1 * csig2
            val dsig =
              if csig12 <= 0.0 then csig1 * (1.0 - csig12) + ssig12 * ssig1
              else ssig12 * (csig1 * ssig12 / (1.0 + csig12) + ssig1)
            val salp12 = calp0 * salp0 * dsig
            val calp12 = salp0 * salp0 + calp0 * calp0 * csig1 * csig2
          in
            #c2 ctx * Math.atan2 (salp12, calp12) +
            #e2 ctx * #a ctx * #a ctx * calp0 * salp0 * (b42 - b41)
          end
        else
          let
            val salp12a = salp2_0 * calp1_0 - calp2_0 * salp1_0
            val calp12a = calp2_0 * calp1_0 + salp2_0 * salp1_0
            val (salp12, calp12) =
              if Real.== (salp12a, 0.0) andalso calp12a < 0.0 then
                (tiny * calp1_0, ~1.0)
              else (salp12a, calp12a)
          in
            #c2 ctx * Math.atan2 (salp12, calp12)
          end

      val (salp1, calp1, salp2, calp2, m12Scale, m21Scale) =
        if swapp < 0.0 then (salp2_0, calp2_0, salp1_0, calp1_0, m21Scale0, m12Scale0)
        else (salp1_0, calp1_0, salp2_0, calp2_0, m12Scale0, m21Scale0)
      val azi1 = atan2d (salp1 * swapp * lonsign1, calp1 * swapp * latsign)
      val azi2 = atan2d (salp2 * swapp * lonsign1, calp2 * swapp * latsign)
      val area = area0 * swapp * lonsign1 * latsign
    in
      {
        sMeters = 0.0 + s12x,
        azi1Deg = azi1,
        azi2Deg = azi2,
        arcDeg = 0.0 + a12,
        m12 = 0.0 + m12x,
        M12 = m12Scale,
        M21 = m21Scale,
        S12 = 0.0 + area
      }
    end

  (* ---- Geodesic sampling and polygon area ---- *)

  fun geodesicWaypoints ell {latDeg, lonDeg, aziDeg, sMeters, nSegments} =
    let
      val () =
        if nSegments < 1 then
          E.failDetail (E.InvalidGeometry, "nSegments must be >= 1", Int.toString nSegments)
        else L.checkCoords (L.defaults, nSegments + 1)
      val line = prepareDirect (ell, latDeg, lonDeg, aziDeg)
      val () = checkFinite ("sMeters", sMeters)
      val nReal = Real.fromInt nSegments
      val lon0 = angNormalize lonDeg
    in
      Vector.tabulate (nSegments + 1, fn i =>
        if i = 0 then G.xy (lon0, latDeg)
        else
          let
            val s = sMeters * (Real.fromInt i / nReal)
            val r = directOnLine (line, s)
          in
            G.xy (#lonDeg r, #latDeg r)
          end)
    end

  fun geodesicLine ell {lat1Deg, lon1Deg, lat2Deg, lon2Deg, nSegments} =
    let
      val () =
        if nSegments < 1 then
          E.failDetail (E.InvalidGeometry, "nSegments must be >= 1", Int.toString nSegments)
        else L.checkCoords (L.defaults, nSegments + 1)
      val inv = inverse ell {lat1Deg = lat1Deg, lon1Deg = lon1Deg, lat2Deg = lat2Deg, lon2Deg = lon2Deg}
      val line = prepareDirect (ell, lat1Deg, lon1Deg, #azi1Deg inv)
      val nReal = Real.fromInt nSegments
      val sTotal = #sMeters inv
      val lon1n = angNormalize lon1Deg
      val lon2n = angNormalize lon2Deg
    in
      Vector.tabulate (nSegments + 1, fn i =>
        if i = 0 then G.xy (lon1n, lat1Deg)
        else if i = nSegments then G.xy (lon2n, lat2Deg)
        else
          let
            val r = directOnLine (line, sTotal * (Real.fromInt i / nReal))
          in
            G.xy (#lonDeg r, #latDeg r)
          end)
    end

  fun transit (lon1, lon2) =
    let
      val l1 = angNormalize lon1
      val l2 = angNormalize lon2
      val (lon12, _) = angDiff (l1, l2)
    in
      if l1 <= 0.0 andalso l2 > 0.0 andalso lon12 > 0.0 then 1
      else if l2 <= 0.0 andalso l1 > 0.0 andalso lon12 < 0.0 then ~1
      else 0
    end

  fun polygonArea ell (ring : G.coord vector) =
    let
      val ctx = makeCtx ell
      val area0 = 4.0 * Math.pi * #c2 ctx
      val n = Vector.length ring
      fun checkRing i =
        if i >= n then ()
        else
          let val c = Vector.sub (ring, i)
          in
            checkFinite ("ring.x", #x c);
            checkLat ("ring.y", #y c);
            checkRing (i + 1)
          end
      val () = checkRing 0
    in
      if n < 2 then {areaSqMeters = 0.0, perimeterMeters = 0.0}
      else
        let
          val c0 = Vector.sub (ring, 0)
          val cLast = Vector.sub (ring, n - 1)
          val closed = Real.== (#x c0, #x cLast) andalso Real.== (#y c0, #y cLast)
          val edgeCount = if closed then n - 1 else n
          fun step (i, perimAcc, areaAcc, crossings) =
            if i >= edgeCount then (perimAcc, areaAcc, crossings)
            else
              let
                val a = Vector.sub (ring, i)
                val b = Vector.sub (ring, (i + 1) mod n)
              in
                if Real.== (#x a, #x b) andalso Real.== (#y a, #y b) then
                  step (i + 1, perimAcc, areaAcc, crossings)
                else
                  let
                    val r = inverse ell {lat1Deg = #y a, lon1Deg = #x a, lat2Deg = #y b, lon2Deg = #x b}
                    val cr = transit (#x a, #x b)
                  in
                    step (i + 1,
                          accAdd (perimAcc, #sMeters r),
                          accAdd (areaAcc, #S12 r),
                          crossings + cr)
                  end
              end
          val (perimAcc, areaAcc0, crossings) = step (0, (0.0, 0.0), (0.0, 0.0), 0)
          val areaAcc1 = accRem (areaAcc0, area0)
          val a1 = accResult areaAcc1
          val areaAcc2 =
            if crossings mod 2 <> 0 then
              accAdd (areaAcc1, (if a1 < 0.0 then 1.0 else ~1.0) * 0.5 * area0)
            else areaAcc1
          val a2 = ~(accResult areaAcc2)
          val a3 = Real.rem (a2, area0)
          val a4 =
            if a3 > 0.5 * area0 then a3 - area0
            else if a3 <= ~(0.5 * area0) then a3 + area0
            else a3
          val finalArea = if Real.== (a4, 0.0) then 0.0 else a4
        in
          {areaSqMeters = finalArea, perimeterMeters = accResult perimAcc}
        end
    end

  fun checkCoord (c : G.coord) =
    (checkFinite ("x", #x c); checkLat ("y", #y c))

  fun checkCoordsVec v =
    Vector.app checkCoord v

  fun geomPolygonArea ell (g : G.t) =
    let
      fun polyStats {exterior, holes} =
        let
          val ext = polygonArea ell exterior
          val (holeA, holeP) =
            Vector.foldl (fn (h, (aa, pp)) =>
              let val hr = polygonArea ell h
              in (aa + Real.abs (#areaSqMeters hr), pp + #perimeterMeters hr) end)
              (0.0, 0.0) holes
          val a = Real.max (0.0, Real.abs (#areaSqMeters ext) - holeA)
        in
          (a, #perimeterMeters ext + holeP)
        end
      fun walk gm =
        case gm of
          G.Point NONE => (0.0, 0.0)
        | G.Point (SOME c) => (checkCoord c; (0.0, 0.0))
        | G.LineString cs => (checkCoordsVec cs; (0.0, 0.0))
        | G.MultiPoint cs => (checkCoordsVec cs; (0.0, 0.0))
        | G.MultiLineString ls => (Vector.app checkCoordsVec ls; (0.0, 0.0))
        | G.Polygon NONE => (0.0, 0.0)
        | G.Polygon (SOME p) => polyStats p
        | G.MultiPolygon ps =>
            Vector.foldl (fn (p, (aa, pp)) =>
              let val (pa, pp2) = polyStats p in (aa + pa, pp + pp2) end) (0.0, 0.0) ps
        | G.GeometryCollection gs =>
            Vector.foldl (fn (sub, (aa, pp)) =>
              let val (sa, sp) = walk sub in (aa + sa, pp + sp) end) (0.0, 0.0) gs
      val (area, perim) = walk (#geom g)
    in
      {areaSqMeters = area, perimeterMeters = perim}
    end

  fun geodesicLength ell (g : G.t) =
    let
      fun lineLen (closed, cs) =
        let
          val n = Vector.length cs
          val () = checkCoordsVec cs
        in
          if n < 2 then 0.0
          else
            let
              val edgeCount = if closed then n else n - 1
              fun loop (i, acc) =
                if i >= edgeCount then accResult acc
                else
                  let
                    val a = Vector.sub (cs, i)
                    val b = Vector.sub (cs, (i + 1) mod n)
                  in
                    if Real.== (#x a, #x b) andalso Real.== (#y a, #y b) then
                      loop (i + 1, acc)
                    else
                      let
                        val r = inverse ell {lat1Deg = #y a, lon1Deg = #x a, lat2Deg = #y b, lon2Deg = #x b}
                      in
                        loop (i + 1, accAdd (acc, #sMeters r))
                      end
                  end
            in
              loop (0, (0.0, 0.0))
            end
        end
      fun walk gm =
        case gm of
          G.Point NONE => 0.0
        | G.Point (SOME c) => (checkCoord c; 0.0)
        | G.LineString cs => lineLen (false, cs)
        | G.MultiPoint cs => (checkCoordsVec cs; 0.0)
        | G.MultiLineString ls =>
            Vector.foldl (fn (cs, s) => s + lineLen (false, cs)) 0.0 ls
        | G.Polygon NONE => 0.0
        | G.Polygon (SOME {exterior, holes}) =>
            lineLen (true, exterior) +
            Vector.foldl (fn (h, s) => s + lineLen (true, h)) 0.0 holes
        | G.MultiPolygon ps =>
            Vector.foldl (fn ({exterior, holes}, s) =>
              s + lineLen (true, exterior) +
              Vector.foldl (fn (h, s2) => s2 + lineLen (true, h)) 0.0 holes) 0.0 ps
        | G.GeometryCollection gs =>
            Vector.foldl (fn (sub, s) => s + walk sub) 0.0 gs
    in
      walk (#geom g)
    end

  (* ---- Rhumb lines (ellipsoidal isometric latitude + Karney meridian arc) ---- *)

  fun taupf (e, tau) =
    if Real.== (e, 0.0) then tau
    else
      let
        val tau1 = S.hypot (1.0, tau)
        val sigma = Math.sinh (e * atanh (e * tau / tau1))
      in
        S.hypot (1.0, sigma) * tau - sigma * tau1
      end

  fun tauf (e2, taup) =
    if Real.== (e2, 0.0) then taup
    else
      let
        val e = Math.sqrt e2
        val e2m = 1.0 - e2
        val stol = 1.0e~12 * Real.max (1.0, Real.abs taup)
        fun loop (iter, tau) =
          if iter >= 12 then tau
          else
            let
              val tau1 = S.hypot (1.0, tau)
              val sigma = Math.sinh (e * atanh (e * tau / tau1))
              val taupa = S.hypot (1.0, sigma) * tau - sigma * tau1
              val dtau = (taup - taupa) * (1.0 + e2m * tau * tau) /
                         (e2m * tau1 * S.hypot (1.0, taupa))
              val tau' = tau + dtau
            in
              if Real.abs dtau < stol then tau' else loop (iter + 1, tau')
            end
      in
        loop (0, taup / e2m)
      end

  fun meridianDist (ctx : geod_ctx, latDeg) =
    let
      val (sphi, cphi) = sincosd latDeg
      val (sbet, cbet) = norm2 (sphi * #f1 ctx, cphi)
      val bet = Math.atan2 (sbet, cbet)
      val a1m1 = a1m1f (#n ctx)
      val c1a = c1f (#n ctx)
      val b1 = sinCosSeries (true, sbet, cbet, c1a)
    in
      #b ctx * (1.0 + a1m1) * (bet + b1)
    end

  fun invMeridianDist (ctx : geod_ctx, mMeters) =
    let
      val a1m1 = a1m1f (#n ctx)
      val tau = mMeters / (#b ctx * (1.0 + a1m1))
      val c1pa = c1pf (#n ctx)
      val bet = tau + sinCosSeries (true, Math.sin tau, Math.cos tau, c1pa)
      val sbet = Math.sin bet
      val cbet = Math.cos bet
    in
      atan2d (sbet, #f1 ctx * cbet)
    end

  fun sinXi (ctx : geod_ctx, sphi) =
    if Real.== (#e2 ctx, 0.0) then sphi
    else
      let
        val e = Math.sqrt (#e2 ctx)
        val q = sphi / (1.0 - #e2 ctx * sphi * sphi) + atanh (e * sphi) / e
        val qPole = 1.0 / (1.0 - #e2 ctx) + atanh e / e
      in
        q / qPole
      end

  (* 6-point Gauss-Legendre nodes and weights on [-1, 1] *)
  val gl6Nodes = [
    (~0.9324695142031520278123, 0.1713244923791703450403),
    (~0.6612093864662645136614, 0.3607615730481386075698),
    (~0.2386191860831969086305, 0.4679139345726910473899),
    ( 0.2386191860831969086305, 0.4679139345726910473899),
    ( 0.6612093864662645136614, 0.3607615730481386075698),
    ( 0.9324695142031520278123, 0.1713244923791703450403)
  ]

  (* Exact small-interval (dM, dpsi, dM/dpsi) via 6-point Gauss-Legendre (avoids cancellation) *)
  fun rhumbSmallDiffs (ctx : geod_ctx, lat1Deg, lat2Deg) =
    let
      val mid = 0.5 * (lat1Deg + lat2Deg) * deg2rad
      val half = 0.5 * (lat2Deg - lat1Deg) * deg2rad
      val a = #a ctx
      val e2 = #e2 ctx
      val e2m = 1.0 - e2
      fun accum ((xi, wi), (rmAcc, psiAcc)) =
        let
          val phi = mid + half * xi
          val sp = Math.sin phi
          val cp = Math.cos phi
          val w = 1.0 - e2 * sp * sp
          val rm = a * e2m / (w * Math.sqrt w)
          val psip = e2m / (cp * w)
        in
          (rmAcc + wi * rm, psiAcc + wi * psip)
        end
      val (rmSum, psiSum) = List.foldl accum (0.0, 0.0) gl6Nodes
    in
      (half * rmSum, half * psiSum, rmSum / psiSum)
    end

  fun rhumbSmallDmDpsi (ctx : geod_ctx, lat1Deg, lat2Deg) =
    #3 (rhumbSmallDiffs (ctx, lat1Deg, lat2Deg))

  (* Average of sinXi over isometric latitude psi on [lat1Deg, lat2Deg] *)
  fun rhumbMeanSinXi (ctx : geod_ctx, lat1Deg, lat2Deg) =
    let
      val (sphi1, cphi1) = sincosd lat1Deg
      val (sphi2, cphi2) = sincosd lat2Deg
      val p1 = lat1Deg * deg2rad
      val p2 = lat2Deg * deg2rad
      val e2 = #e2 ctx
      val e = Math.sqrt e2
      val e2m = 1.0 - e2
    in
      if Real.abs (p2 - p1) < 1.0e~4 then
        let
          val mid = 0.5 * (p1 + p2)
          val half = 0.5 * (p2 - p1)
          fun accum ((xi, wi), (numAcc, denAcc)) =
            let
              val phi = mid + half * xi
              val sp = Math.sin phi
              val cp = Math.cos phi
              val psip = e2m / (cp * (1.0 - e2 * sp * sp))
            in
              (numAcc + wi * sinXi (ctx, sp) * psip, denAcc + wi * psip)
            end
          val (numSum, denSum) = List.foldl accum (0.0, 0.0) gl6Nodes
        in
          numSum / denSum
        end
      else
        let
          val taup1 = taupf (e, sphi1 / cphi1)
          val taup2 = taupf (e, sphi2 / cphi2)
          val psi1 = asinh taup1
          val psi2 = asinh taup2
          val chi1 = Math.atan taup1
          val chi2 = Math.atan taup2
          fun lnCoshPsi tp =
            let val atp = Real.abs tp
            in if atp < 1.0e6 then 0.5 * S.log1p (tp * tp) else Math.ln atp end
          val part1 = lnCoshPsi taup2 - lnCoshPsi taup1
          val part2 =
            if Real.== (e2, 0.0) then 0.0
            else
              let
                val mid = 0.5 * (chi1 + chi2)
                val half = 0.5 * (chi2 - chi1)
                fun accum ((xi, wi), acc) =
                  let
                    val chi = mid + half * xi
                    val sc = Math.sin chi
                    val cc = Math.cos chi
                    val tau = tauf (e2, sc / cc)
                    val sp = tau / S.hypot (1.0, tau)
                    val sxi = sinXi (ctx, sp)
                  in
                    acc + wi * ((sxi - sc) / cc)
                  end
              in
                half * List.foldl accum 0.0 gl6Nodes
              end
        in
          (part1 + part2) / (psi2 - psi1)
        end
    end

  fun rhumbDirect ell {latDeg, lonDeg, aziDeg, sMeters} =
    let
      val () = (checkLat ("latDeg", latDeg);
                checkFinite ("lonDeg", lonDeg);
                checkFinite ("aziDeg", aziDeg);
                checkFinite ("sMeters", sMeters))
      val ctx = makeCtx ell
      val azi = angNormalize aziDeg
      val (salp, calp) = sincosd azi
    in
      if Real.== (calp, 0.0) then
        if Real.abs latDeg >= 90.0 then
          {latDeg = latDeg, lonDeg = angNormalize lonDeg, S12 = 0.0}
        else
          let
            val (sphi1, cphi1) = sincosd latDeg
            val lam12 = sMeters * salp / (#a ctx * (cphi1 / Math.sqrt (1.0 - #e2 ctx * sphi1 * sphi1)))
            val lon2 = angNormalize (angNormalize lonDeg + angNormalize (lam12 * rad2deg))
            val area = #c2 ctx * lam12 * sinXi (ctx, sphi1)
          in
            {latDeg = latDeg, lonDeg = lon2, S12 = 0.0 + area}
          end
      else
        let
          val m1 = meridianDist (ctx, latDeg)
          val mMax = meridianDist (ctx, 90.0)
          val m2 = m1 + sMeters * calp
          val () =
            if m2 > mMax + 1.0e~7 orelse m2 < ~mMax - 1.0e~7 then
              E.failDetail (E.ProjectionDomain, "rhumb path extends past pole", Real.toString m2)
            else ()
          val m2Clamped = Real.max (~mMax, Real.min (mMax, m2))
          val lat2 =
            if Real.>= (m2Clamped, mMax) then 90.0
            else if Real.<= (m2Clamped, ~mMax) then ~90.0
            else invMeridianDist (ctx, m2Clamped)
          val e = Math.sqrt (#e2 ctx)
          val (sphi1, cphi1) = sincosd latDeg
          val (sphi2, cphi2) = sincosd lat2
          val dphi = (lat2 - latDeg) * deg2rad
        in
          if Real.abs lat2 >= 90.0 orelse Real.abs latDeg >= 90.0 then
            {latDeg = lat2, lonDeg = angNormalize lonDeg, S12 = 0.0}
          else
            let
              val dmDpsi =
                if Real.abs dphi < 1.0e~4 then
                  rhumbSmallDmDpsi (ctx, latDeg, lat2)
                else
                  let
                    val psi1 = asinh (taupf (e, sphi1 / cphi1))
                    val psi2 = asinh (taupf (e, sphi2 / cphi2))
                  in
                    (m2Clamped - m1) / (psi2 - psi1)
                  end
              val lam12 = (sMeters * salp) / dmDpsi
              val lon2 = angNormalize (angNormalize lonDeg + angNormalize (lam12 * rad2deg))
              val area = #c2 ctx * lam12 * rhumbMeanSinXi (ctx, latDeg, lat2)
            in
              {latDeg = lat2, lonDeg = lon2, S12 = 0.0 + area}
            end
        end
    end

  fun rhumbInverse ell {lat1Deg, lon1Deg, lat2Deg, lon2Deg} =
    let
      val () = (checkLat ("lat1Deg", lat1Deg);
                checkLat ("lat2Deg", lat2Deg);
                checkFinite ("lon1Deg", lon1Deg);
                checkFinite ("lon2Deg", lon2Deg))
      val ctx = makeCtx ell
      val (lon12, lon12Err) = angDiff (lon1Deg, lon2Deg)
      val lam12 = (lon12 + lon12Err) * deg2rad
      val m1 = meridianDist (ctx, lat1Deg)
      val m2 = meridianDist (ctx, lat2Deg)
      val dM = m2 - m1
      val e = Math.sqrt (#e2 ctx)
      val (sphi1, cphi1) = sincosd lat1Deg
      val (sphi2, cphi2) = sincosd lat2Deg
      val dphi = (lat2Deg - lat1Deg) * deg2rad
    in
      if Real.== (lat1Deg, lat2Deg) then
        let
          val cbet = cphi1 / Math.sqrt (1.0 - #e2 ctx * sphi1 * sphi1)
          val sMeters = Real.abs (lam12 * #a ctx * cbet)
          val azi =
            if Real.== (lon12, 0.0) then 0.0
            else if lon12 >= 0.0 then 90.0
            else ~90.0
          val area = #c2 ctx * lam12 * sinXi (ctx, sphi1)
        in
          {sMeters = sMeters, aziDeg = azi, S12 = 0.0 + area}
        end
      else if Real.abs lat1Deg >= 90.0 orelse Real.abs lat2Deg >= 90.0 then
        (* Rhumb to/from a pole: along a meridian *)
        let
          val azi = if lat2Deg > lat1Deg then 0.0 else 180.0
        in
          {sMeters = Real.abs dM, aziDeg = azi, S12 = 0.0}
        end
      else
        let
          val (dMUse, dpsi, dmDpsi) =
            if Real.abs dphi < 1.0e~4 then
              rhumbSmallDiffs (ctx, lat1Deg, lat2Deg)
            else
              let
                val psi1 = asinh (taupf (e, sphi1 / cphi1))
                val psi2 = asinh (taupf (e, sphi2 / cphi2))
                val dp = psi2 - psi1
              in
                (dM, dp, dM / dp)
              end
          val azi = atan2d (lam12, dpsi)
          val sMeters = S.hypot (dMUse, dmDpsi * lam12)
          val area = #c2 ctx * lam12 * rhumbMeanSinXi (ctx, lat1Deg, lat2Deg)
        in
          {sMeters = sMeters, aziDeg = azi, S12 = 0.0 + area}
        end
    end

  (* ---- Haversine and Vincenty approximations ---- *)

  fun haversine {lat1Deg, lon1Deg, lat2Deg, lon2Deg} =
    let
      val () = (checkLat ("lat1Deg", lat1Deg);
                checkLat ("lat2Deg", lat2Deg);
                checkFinite ("lon1Deg", lon1Deg);
                checkFinite ("lon2Deg", lon2Deg))
      val (lon12, lon12Err) = angDiff (lon1Deg, lon2Deg)
      val dlat = (lat2Deg - lat1Deg) * deg2rad
      val dlon = (lon12 + lon12Err) * deg2rad
      val sinDlat = Math.sin (0.5 * dlat)
      val sinDlon = Math.sin (0.5 * dlon)
      val (_, c1) = sincosd lat1Deg
      val (_, c2) = sincosd lat2Deg
      val h = sinDlat * sinDlat + c1 * c2 * sinDlon * sinDlon
      val hClamped = Real.max (0.0, Real.min (1.0, h))
      val c = 2.0 * Math.atan2 (Math.sqrt hClamped, Math.sqrt (Real.max (0.0, 1.0 - hClamped)))
    in
      #a sphere * c
    end

  fun vincentyDirect ell {latDeg, lonDeg, aziDeg, sMeters} =
    let
      val () = (checkLat ("latDeg", latDeg);
                checkFinite ("lonDeg", lonDeg);
                checkFinite ("aziDeg", aziDeg);
                checkFinite ("sMeters", sMeters))
      val ctx = makeCtx ell
      val (sphi1, cphi1) = sincosd latDeg
      val (salp1, calp1) = sincosd aziDeg
      val u1 = Math.atan2 (#f1 ctx * sphi1, cphi1)
      val su1 = Math.sin u1
      val cu1 = Math.cos u1
      val sig1 = Math.atan2 (su1, cu1 * calp1)
      val salp = cu1 * salp1
      val calpSq = 1.0 - salp * salp
      val uSq = calpSq * #ep2 ctx
      val capA = 1.0 + (uSq / 16384.0) * (4096.0 + uSq * (~768.0 + uSq * (320.0 - 175.0 * uSq)))
      val capB = (uSq / 1024.0) * (256.0 + uSq * (~128.0 + uSq * (74.0 - 47.0 * uSq)))
      fun iter (k, sigma) =
        let
          val cos2SigM = Math.cos (2.0 * sig1 + sigma)
          val ssig = Math.sin sigma
          val csig = Math.cos sigma
          val dsig =
            capB * ssig * (cos2SigM + 0.25 * capB *
              (csig * (~1.0 + 2.0 * cos2SigM * cos2SigM) -
               (capB / 6.0) * cos2SigM * (~3.0 + 4.0 * ssig * ssig) * (~3.0 + 4.0 * cos2SigM * cos2SigM)))
          val sigNext = sMeters / (#b ctx * capA) + dsig
        in
          if Real.abs (sigNext - sigma) <= 1.0e~12 orelse k >= 200 then
            (sigNext, Math.cos (2.0 * sig1 + sigNext), Math.sin sigNext, Math.cos sigNext)
          else iter (k + 1, sigNext)
        end
      val (sigma, cos2SigM, ssig, csig) = iter (0, sMeters / (#b ctx * capA))
      val tmp = su1 * ssig - cu1 * csig * calp1
      val lat2 = atan2d (su1 * csig + cu1 * ssig * calp1,
                         #f1 ctx * S.hypot (salp, tmp))
      val lam = Math.atan2 (ssig * salp1, cu1 * csig - su1 * ssig * calp1)
      val c = (#f ctx / 16.0) * calpSq * (4.0 + #f ctx * (4.0 - 3.0 * calpSq))
      val l = lam - (1.0 - c) * #f ctx * salp *
              (sigma + c * ssig * (cos2SigM + c * csig * (~1.0 + 2.0 * cos2SigM * cos2SigM)))
      val lon2 = angNormalize (angNormalize lonDeg + angNormalize (l * rad2deg))
      val azi2 = atan2d (salp, ~tmp)
    in
      {latDeg = lat2, lonDeg = lon2, azi2Deg = azi2}
    end

  fun vincentyInverse ell {lat1Deg, lon1Deg, lat2Deg, lon2Deg} =
    let
      val () = (checkLat ("lat1Deg", lat1Deg);
                checkLat ("lat2Deg", lat2Deg);
                checkFinite ("lon1Deg", lon1Deg);
                checkFinite ("lon2Deg", lon2Deg))
      val ctx = makeCtx ell
      val (lon12, lon12Err) = angDiff (lon1Deg, lon2Deg)
      val capL = (lon12 + lon12Err) * deg2rad
    in
      if Real.== (lat1Deg, lat2Deg) andalso (Real.== (lon12, 0.0) orelse Real.abs lat1Deg >= 90.0) then
        SOME {sMeters = 0.0, azi1Deg = 0.0, azi2Deg = 0.0}
      else
        let
          val (sphi1, cphi1) = sincosd lat1Deg
          val (sphi2, cphi2) = sincosd lat2Deg
          val (su1, cu1) = norm2 (#f1 ctx * sphi1, cphi1)
          val (su2, cu2) = norm2 (#f1 ctx * sphi2, cphi2)
          fun loop (k, lam) =
            if k >= 200 then NONE
            else
              let
                val slam = Math.sin lam
                val clam = Math.cos lam
                val sinSqSig = (cu2 * slam) * (cu2 * slam) +
                               (cu1 * su2 - su1 * cu2 * clam) * (cu1 * su2 - su1 * cu2 * clam)
                val ssig = Math.sqrt sinSqSig
              in
                if Real.== (ssig, 0.0) then
                  SOME (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, lam)
                else
                  let
                    val csig = su1 * su2 + cu1 * cu2 * clam
                    val sigma = Math.atan2 (ssig, csig)
                    val salp = cu1 * cu2 * slam / ssig
                    val calpSq = 1.0 - salp * salp
                    val cos2SigM =
                      if Real.== (calpSq, 0.0) then 0.0
                      else csig - 2.0 * su1 * su2 / calpSq
                    val c = (#f ctx / 16.0) * calpSq * (4.0 + #f ctx * (4.0 - 3.0 * calpSq))
                    val lamNext =
                      capL + (1.0 - c) * #f ctx * salp *
                        (sigma + c * ssig * (cos2SigM + c * csig * (~1.0 + 2.0 * cos2SigM * cos2SigM)))
                  in
                    if Real.abs lamNext > Math.pi then NONE
                    else if Real.abs (lamNext - lam) <= 1.0e~12 then
                      SOME (sigma, ssig, csig, calpSq, cos2SigM, salp, lamNext)
                    else loop (k + 1, lamNext)
                  end
              end
        in
          case loop (0, capL) of
            NONE => NONE
          | SOME (sigma, ssig, csig, calpSq, cos2SigM, _, lam) =>
              if Real.== (ssig, 0.0) then
                (* Exact coincident after reduction or antipodal meridian failure *)
                if Real.abs (lat1Deg - lat2Deg) < 1.0e~12 andalso Real.abs lon12 < 1.0e~12 then
                  SOME {sMeters = 0.0, azi1Deg = 0.0, azi2Deg = 0.0}
                else NONE
              else
                let
                  val uSq = calpSq * #ep2 ctx
                  val capA = 1.0 + (uSq / 16384.0) * (4096.0 + uSq * (~768.0 + uSq * (320.0 - 175.0 * uSq)))
                  val capB = (uSq / 1024.0) * (256.0 + uSq * (~128.0 + uSq * (74.0 - 47.0 * uSq)))
                  val dsig =
                    capB * ssig * (cos2SigM + 0.25 * capB *
                      (csig * (~1.0 + 2.0 * cos2SigM * cos2SigM) -
                       (capB / 6.0) * cos2SigM * (~3.0 + 4.0 * ssig * ssig) * (~3.0 + 4.0 * cos2SigM * cos2SigM)))
                  val sMeters = #b ctx * capA * (sigma - dsig)
                  val slam = Math.sin lam
                  val clam = Math.cos lam
                  val azi1 = atan2d (cu2 * slam, cu1 * su2 - su1 * cu2 * clam)
                  val azi2 = atan2d (cu1 * slam, ~su1 * cu2 + cu1 * su2 * clam)
                in
                  SOME {sMeters = sMeters, azi1Deg = azi1, azi2Deg = azi2}
                end
        end
    end

  (* ---- 3D reference frames: Geodetic <-> ECEF <-> ENU / NED ---- *)

  fun geodeticToEcef ell {latDeg, lonDeg, altMeters} =
    let
      val () = (checkLat ("latDeg", latDeg);
                checkFinite ("lonDeg", lonDeg);
                checkFinite ("altMeters", altMeters);
                validateEllipsoid ell)
      val f = flattening ell
      val () =
        if 1.0 - f <= 0.0 then
          E.failDetail (E.ProjectionDomain, "degenerate ellipsoid with zero semi-minor axis", #name ell)
        else ()
      val a = #a ell
      val e2 = f * (2.0 - f)
      val (sphi, cphi) = sincosd latDeg
      val (slam, clam) = sincosd lonDeg
      val nRad = a / Math.sqrt (1.0 - e2 * sphi * sphi)
      val xy = (nRad + altMeters) * cphi
    in
      {
        x = xy * clam,
        y = xy * slam,
        z = (nRad * (1.0 - e2) + altMeters) * sphi
      }
    end

  fun ecefToGeodetic ell ({x, y, z} : ecef) =
    let
      val () = (checkFinite ("x", x);
                checkFinite ("y", y);
                checkFinite ("z", z))
      val ctx = makeCtx ell
      val a = #a ctx
      val e2 = #e2 ctx
      val e4 = e2 * e2
      val e2m = #f1 ctx * #f1 ctx
      val r = S.hypot (x, y)
      val lon = if not (Real.== (r, 0.0)) then atan2d (y, x) else 0.0
      val d = r / a
      val zx = Real.abs z / a
    in
      if Real.== (d, 0.0) then
        let
          val lat = if Real.== (z, 0.0) then 90.0 else Real.copySign (90.0, z)
          val alt = Real.abs z - #b ctx
        in
          {latDeg = lat, lonDeg = lon, altMeters = alt}
        end
      else
        let
          val p = d * d
          val q = e2m * zx * zx
          val rr = (p + q - e4) / 6.0
        in
          if Real.== (e4 * q, 0.0) andalso rr <= 0.0 then
            let
              val denom = e4 - e2 * p
              val s2 = if denom > 0.0 then Real.max (0.0, Real.min (1.0, (e4 - p) / denom)) else 0.0
              val sphi = Math.sqrt s2
              val cphi = Math.sqrt (Real.max (0.0, 1.0 - s2))
              val lat = atan2d (sphi, cphi)
              val alt = ~a * e2m / Math.sqrt (1.0 - e2 * s2)
            in
              {latDeg = lat, lonDeg = lon, altMeters = alt}
            end
          else
            let
              val s = e4 * p * q / 4.0
              val r2 = rr * rr
              val r3 = rr * r2
              val disc = s * (s + 2.0 * r3)
              val u =
                if disc >= 0.0 then
                  let
                    val t3a = s + r3
                    val t3 = t3a + Real.copySign (Math.sqrt disc, t3a)
                    val t = cbrt t3
                  in
                    rr + t + (if Real.== (t, 0.0) then 0.0 else r2 / t)
                  end
                else
                  let
                    val ang = Math.atan2 (Math.sqrt (~disc), ~(s + r3))
                  in
                    rr + 2.0 * rr * Math.cos (ang / 3.0)
                  end
              val v = Math.sqrt (u * u + e4 * q)
              val uv = if u < 0.0 then (e4 * q) / (v - u) else u + v
              val w = e2 * (uv - q) / (2.0 * v)
              val k = uv / (Math.sqrt (uv + w * w) + w)
              val k1 = k + e2
              val lat = atan2d (Real.copySign (zx * k1, z), d * k)
              val alt = ((k1 - 1.0) / k1) * S.hypot (r, z * k1 / k)
            in
              {latDeg = lat, lonDeg = lon, altMeters = alt}
            end
        end
    end

  fun ecefToEnu ell origin ({x, y, z} : ecef) =
    let
      val () = (checkFinite ("x", x); checkFinite ("y", y); checkFinite ("z", z))
      val org = geodeticToEcef ell origin
      val dx = x - #x org
      val dy = y - #y org
      val dz = z - #z org
      val (sphi, cphi) = sincosd (#latDeg origin)
      val (slam, clam) = sincosd (#lonDeg origin)
    in
      {
        east = ~slam * dx + clam * dy,
        north = ~sphi * clam * dx - sphi * slam * dy + cphi * dz,
        up = cphi * clam * dx + cphi * slam * dy + sphi * dz
      }
    end

  fun enuToEcef ell origin ({east, north, up} : enu) =
    let
      val () = (checkFinite ("east", east); checkFinite ("north", north); checkFinite ("up", up))
      val org = geodeticToEcef ell origin
      val (sphi, cphi) = sincosd (#latDeg origin)
      val (slam, clam) = sincosd (#lonDeg origin)
      val dx = ~slam * east - sphi * clam * north + cphi * clam * up
      val dy = clam * east - sphi * slam * north + cphi * slam * up
      val dz = cphi * north + sphi * up
    in
      {
        x = #x org + dx,
        y = #y org + dy,
        z = #z org + dz
      }
    end

  fun ecefToNed ell origin pt =
    let
      val {east, north, up} = ecefToEnu ell origin pt
    in
      {north = north, east = east, down = ~up}
    end

  fun nedToEcef ell origin ({north, east, down} : ned) =
    enuToEcef ell origin {east = east, north = north, up = ~down}
end
