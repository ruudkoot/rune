(* IAU 2006/2000A (full 1,365-term) and fast IAU 2000B (77-term) precession-
   nutation, CIO-based reference frames (ICRS, GCRS, CIRS, TIRS, ITRS, HADec,
   AltAz), Galactic/Supergalactic/Ecliptic/FK5/FK4 transforms, 6D space motion,
   relativistic aberration & light deflection, and SOFA atmospheric refraction.

   Implements: ASTRO_FRAME *)
structure AstroFrame :> ASTRO_FRAME =
struct
  datatype nutation_model =
      Iau2006_2000A
    | Iau2006_2000B

  datatype ellipsoid =
      Wgs84
    | Grs80
    | CustomEllipsoid of {equatorialRadiusM : real, flattening : real}

  type earth_location = {
    lon : AstroConst.angle,
    lat : AstroConst.angle,
    heightM : real,
    ellipsoid : ellipsoid
  }

  type weather = {
    pressureHpa : real,
    tempC : real,
    relHumidity : real,
    wavelengthUm : real
  }

  type obs_context = {
    time : AstroTime.t,
    timeCtx : AstroTime.context,
    location : earth_location option,
    weather : weather,
    nutation : nutation_model
  }

  datatype frame =
      ICRS
    | GCRS
    | CIRS
    | TIRS
    | ITRS
    | HADec
    | AltAz
    | Galactic
    | Supergalactic
    | GeocentricMeanEcliptic of AstroTime.t
    | GeocentricTrueEcliptic of AstroTime.t
    | HeliocentricMeanEcliptic of AstroTime.t
    | BarycentricMeanEcliptic of AstroTime.t
    | FK5 of AstroTime.t
    | FK4 of AstroTime.t

  type sky_coord = {
    frame : frame,
    lon : AstroConst.angle,
    lat : AstroConst.angle,
    distancePc : real option
  }

  type catalog_star = {
    ra : AstroConst.angle,
    dec : AstroConst.angle,
    pmRaCosDecMasYr : real,
    pmDecMasYr : real,
    parallaxMas : real,
    radialVelKmS : real,
    epoch : AstroTime.t
  }

  type observed_place = {
    azimuth : AstroConst.angle,
    altitude : AstroConst.angle,
    zenithDist : AstroConst.angle,
    hourAngle : AstroConst.angle,
    observedDec : AstroConst.angle,
    observedRa : AstroConst.angle,
    cirsRa : AstroConst.angle,
    cirsDec : AstroConst.angle
  }

  (* ---- Constants & Error Helpers ---- *)

  val pi = AstroConst.pi
  val halfPi = 0.5 * pi
  val twoPi = AstroConst.twoPi
  val degToRad = AstroConst.degToRad
  val arcsecToRad = AstroConst.arcsecToRad
  val masToRad = AstroConst.masToRad
  val turnAs = 1296000.0
  val dj00 = AstroConst.j2000Jd
  val djc = AstroConst.julianCenturyDays
  val djy = AstroConst.julianYearDays
  val u2r = arcsecToRad / 1.0e7
  val pcToAu = AstroConst.pcMeters / AstroConst.auMeters
  val erfaCr = AstroConst.auMeters / (AstroConst.c * AstroConst.secondsPerDay)
  val erfaSrs = (2.0 * AstroConst.gmSun) / (AstroConst.c * AstroConst.c * AstroConst.auMeters)
  val vfKmSToAuYr = (1000.0 * AstroConst.secondsPerDay * djy) / AstroConst.auMeters
  val wfSiderealRadS = (twoPi * 1.00273781191135448) / AstroConst.secondsPerDay

  fun fail (code, ctx, msg) =
    raise AstroError.Error {code = code, context = ctx, message = msg}

  fun invalidArg (ctx, msg) = fail (AstroError.InvalidArgument, ctx, msg)
  fun singularErr (ctx, msg) = fail (AstroError.SingularTransform, ctx, msg)
  fun missingErr (ctx, msg) = fail (AstroError.MissingData, ctx, msg)

  fun ensureFinite (ctx, name, r) =
    if Real.isFinite r then r
    else invalidArg (ctx, name ^ " must be finite")

  fun hypot2 (a, b) =
    let
      val aa = Real.abs a
      val ab = Real.abs b
      val m = Real.max (aa, ab)
    in
      if not (Real.isFinite m) then aa + ab
      else if Real.== (m, 0.0) then 0.0
      else
        let
          val ra = aa / m
          val rb = ab / m
        in
          m * Math.sqrt (ra * ra + rb * rb)
        end
    end

  fun clamp (lo : real, hi : real, x : real) : real =
    if x < lo then lo else if x > hi then hi else x

  (* ---- Default Weather & Observer Locations ---- *)

  val vacuumWeather : weather = {
    pressureHpa = 0.0,
    tempC = 10.0,
    relHumidity = 0.0,
    wavelengthUm = 0.55
  }

  val standardWeather : weather = {
    pressureHpa = 1013.25,
    tempC = 10.0,
    relHumidity = 0.5,
    wavelengthUm = 0.55
  }

  fun makeLocation {lonDeg, latDeg, heightM} =
    let
      val ctx = "AstroFrame.makeLocation"
      val _ = ensureFinite (ctx, "lonDeg", lonDeg)
      val _ = ensureFinite (ctx, "latDeg", latDeg)
      val _ = ensureFinite (ctx, "heightM", heightM)
      val _ =
        if latDeg < ~90.0 orelse latDeg > 90.0 then
          invalidArg (ctx, "latDeg must be in [-90, 90]")
        else ()
    in
      {
        lon = AstroConst.wrapPi (AstroConst.deg lonDeg),
        lat = AstroConst.deg latDeg,
        heightM = heightM,
        ellipsoid = Wgs84
      }
    end

  fun defaultObsContext tm = {
    time = tm,
    timeCtx = AstroTime.defaultContext,
    location = NONE,
    weather = standardWeather,
    nutation = Iau2006_2000A
  }

  (* ---- Geodetic <-> ITRS (ERFA iauEform / iauGd2gce / iauGc2gde) ---- *)

  fun ellipsoidParams (ctx, ellip) =
    case ellip of
      Wgs84 => (AstroConst.earthRadiusWgs84, AstroConst.earthFlatteningWgs84)
    | Grs80 => (AstroConst.earthRadiusWgs84, AstroConst.earthFlatteningGrs80)
    | CustomEllipsoid {equatorialRadiusM, flattening} =>
        let
          val a = ensureFinite (ctx, "equatorialRadiusM", equatorialRadiusM)
          val f = ensureFinite (ctx, "flattening", flattening)
        in
          if a <= 0.0 then invalidArg (ctx, "equatorialRadiusM must be positive")
          else if f < 0.0 orelse f >= 1.0 then invalidArg (ctx, "flattening must be in [0, 1)")
          else (a, f)
        end

  fun geodeticToItrs {lon, lat, heightM, ellipsoid} =
    let
      val ctx = "AstroFrame.geodeticToItrs"
      val (a, f) = ellipsoidParams (ctx, ellipsoid)
      val _ = ensureFinite (ctx, "heightM", heightM)
      val elong = AstroConst.toRad lon
      val phi = AstroConst.toRad lat
      val _ =
        if phi < ~halfPi - 1.0e~12 orelse phi > halfPi + 1.0e~12 then
          invalidArg (ctx, "latitude must be in [-pi/2, pi/2]")
        else ()
      val sp = Math.sin phi
      val cp = Math.cos phi
      val w0 = 1.0 - f
      val w = w0 * w0
      val d = cp * cp + w * sp * sp
      val _ = if d <= 0.0 then singularErr (ctx, "degenerate ellipsoid geometry") else ()
      val ac = a / Math.sqrt d
      val as_ = w * ac
      val r = (ac + heightM) * cp
    in
      AstroConst.vec3 (r * Math.cos elong, r * Math.sin elong, (as_ + heightM) * sp)
    end

  fun itrsToGeodetic (ellip, {x, y, z} : AstroConst.vec3) =
    let
      val ctx = "AstroFrame.itrsToGeodetic"
      val (a, f) = ellipsoidParams (ctx, ellip)
      val _ = ensureFinite (ctx, "x", x)
      val _ = ensureFinite (ctx, "y", y)
      val _ = ensureFinite (ctx, "z", z)
      val e2 = (2.0 - f) * f
      val e4t = e2 * e2 * 1.5
      val ec2 = 1.0 - e2
      val _ = if ec2 <= 0.0 then invalidArg (ctx, "invalid ellipsoid eccentricity") else ()
      val ec = Math.sqrt ec2
      val b = a * ec
      val p = hypot2 (x, y)
      val elon = if p > 0.0 then Math.atan2 (y, x) else 0.0
      val absz = Real.abs z
      val rMax = Real.max (p, absz)
      val (phiAbs, height) =
        if p <= a * 1.0e~16 then
          (halfPi, absz - b)
        else if rMax > a * 1.0e15 then
          let
            val r = hypot2 (p, absz)
            val phi0 = Math.atan2 (absz, p)
            val s = Math.sin phi0
            val h0 = r - a * Math.sqrt (1.0 - e2 * s * s)
          in
            (phi0, h0)
          end
        else
          let
            val s0 = absz / a
            val pn = p / a
            val zc = ec * s0
            val c0 = ec * pn
            val c02 = c0 * c0
            val c03 = c02 * c0
            val s02 = s0 * s0
            val s03 = s02 * s0
            val a02 = c02 + s02
            val a0 = Math.sqrt a02
            val a03 = a02 * a0
            val d0 = zc * a03 + e2 * s03
            val f0 = pn * a03 - e2 * c03
            val b0 = e4t * s02 * c02 * pn * (a0 - ec)
            val s1 = d0 * f0 - b0 * s0
            val cc = ec * (f0 * f0 - b0 * c0)
            val phi0 = Math.atan2 (s1, cc)
            val s12 = s1 * s1
            val cc2 = cc * cc
            val h0 = (p * cc + absz * s1 - a * Math.sqrt (ec2 * s12 + cc2)) / Math.sqrt (s12 + cc2)
          in
            (phi0, h0)
          end
      val phi = if z < 0.0 then ~phiAbs else phiAbs
    in
      {
        lon = AstroConst.rad elon,
        lat = AstroConst.rad phi,
        heightM = height,
        ellipsoid = ellip
      }
    end

  (* ---- Internal Epv00 Earth Position/Velocity (VSOP87E Earth & Sun) ---- *)

  type vsop_term = {a : real, b : real, c : real}

  fun once (build : unit -> 'a) : unit -> 'a =
    let
      val cache = ref NONE
    in
      fn () =>
        case !cache of
          SOME v => v
        | NONE =>
            let
              val v = build ()
            in
              cache := SOME v;
              v
            end
    end

  fun decodeVsopSeries (s : string) : vsop_term vector vector vector =
    let
      val v =
        case Base64.decode s of
          SOME bytes => bytes
        | NONE => raise Fail "AstroFrame: invalid internal epv00 payload"
      val counts = Vector.tabulate (18, fn k =>
        Int32.toInt (Binary.getI32LE (v, k * 4)))
      val off = ref 72
      fun readTerm _ : vsop_term =
        let
          val p = !off
        in
          off := p + 24;
          {
            a = BinaryFloat.getF64LE (v, p),
            b = BinaryFloat.getF64LE (v, p + 8),
            c = BinaryFloat.getF64LE (v, p + 16)
          }
        end
    in
      Vector.tabulate (3, fn c =>
        Vector.tabulate (6, fn a =>
          Vector.tabulate (Vector.sub (counts, c * 6 + a), readTerm)))
    end

  val epv00EarB64 : string =
    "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"

  val epv00SunB64 : string =
    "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"

  val epv00EarThunk : unit -> vsop_term vector vector vector =
    once (fn () => decodeVsopSeries epv00EarB64)

  val epv00SunThunk : unit -> vsop_term vector vector vector =
    once (fn () => decodeVsopSeries epv00SunB64)

  fun evalVsop (series : vsop_term vector vector vector, tdb1 : real, tdb2 : real) : AstroConst.pv3 =
    let
      val t = ((tdb1 - dj00) + tdb2) / 365250.0
      val t2 = t * t
      val t3 = t2 * t
      val t4 = t3 * t
      val t5 = t4 * t
      val tpow = Vector.fromList [1.0, t, t2, t3, t4, t5]
      fun evalCoord ic =
        let
          val alphas = Vector.sub (series, ic)
          fun loopAlpha (it, pAcc, vAcc) =
            if it >= 6 then (pAcc, vAcc / 365250.0)
            else
              let
                val terms = Vector.sub (alphas, it)
                val n = Vector.length terms
                fun loopTerms (j, sp, sv) =
                  if j >= n then (sp, sv)
                  else
                    let
                      val {a, b, c} = Vector.sub (terms, j)
                      val ang = b + c * t
                      val ca = Math.cos ang
                      val sa = Math.sin ang
                    in
                      loopTerms (j + 1, sp + a * ca, sv - a * c * sa)
                    end
                val (sp, sv) = loopTerms (0, 0.0, 0.0)
                val tp = Vector.sub (tpow, it)
                val p' = pAcc + tp * sp
                val v' =
                  if it = 0 then vAcc + tp * sv
                  else vAcc + tp * sv + Real.fromInt it * Vector.sub (tpow, it - 1) * sp
              in
                loopAlpha (it + 1, p', v')
              end
        in
          loopAlpha (0, 0.0, 0.0)
        end
      val (x, vx) = evalCoord 0
      val (y, vy) = evalCoord 1
      val (z, vz) = evalCoord 2
    in
      {pos = AstroConst.vec3 (x, y, z), vel = AstroConst.vec3 (vx, vy, vz)}
    end

  fun rv2m ({x, y, z} : AstroConst.vec3) : AstroConst.mat3 =
    let
      val phi = Math.sqrt (x * x + y * y + z * z)
      val s = Math.sin phi
      val c = Math.cos phi
      val f = 1.0 - c
      val (nx, ny, nz) =
        if phi > 0.0 then (x / phi, y / phi, z / phi)
        else (0.0, 0.0, 0.0)
    in
      {
        r00 = nx * nx * f + c,      r01 = nx * ny * f + nz * s, r02 = nx * nz * f - ny * s,
        r10 = ny * nx * f - nz * s, r11 = ny * ny * f + c,      r12 = ny * nz * f + nx * s,
        r20 = nz * nx * f + ny * s, r21 = nz * ny * f - nx * s, r22 = nz * nz * f + c
      }
    end

  (* ERFA iauFk5hip: orientation of FK5 relative to ICRS at J2000.0 *)
  val fk5HipMat : AstroConst.mat3 =
    rv2m (AstroConst.vec3 (~19.9 * masToRad, ~9.1 * masToRad, 22.9 * masToRad))

  (* IMCCE VSOP87E dynamical ecliptic J2000 -> FK5 J2000 *)
  val vsopToFk5Mat : AstroConst.mat3 = {
    r00 =  1.000000000000, r01 =  0.000000440360, r02 = ~0.000000190919,
    r10 = ~0.000000479966, r11 =  0.917482137087, r12 = ~0.397776982902,
    r20 =  0.000000000000, r21 =  0.397776982902, r22 =  0.917482137087
  }

  val vsopToIcrsMat : AstroConst.mat3 =
    AstroConst.mat3Mul (AstroConst.mat3Transpose fk5HipMat, vsopToFk5Mat)

  fun epv00TdbPair (tdb1 : real, tdb2 : real) : {heliocentric : AstroConst.pv3, barycentric : AstroConst.pv3} =
    let
      val earEcl = evalVsop (epv00EarThunk (), tdb1, tdb2)
      val sunEcl = evalVsop (epv00SunThunk (), tdb1, tdb2)
      val earBary = AstroConst.mat3ApplyPv (vsopToIcrsMat, earEcl)
      val sunBary = AstroConst.mat3ApplyPv (vsopToIcrsMat, sunEcl)
      val helio : AstroConst.pv3 = {
        pos = AstroConst.vecSub (#pos earBary, #pos sunBary),
        vel = AstroConst.vecSub (#vel earBary, #vel sunBary)
      }
    in
      {heliocentric = helio, barycentric = earBary}
    end

  (* ---- Time Scale Helpers ---- *)

  fun toTtPair (timeCtx : AstroTime.context, tm : AstroTime.t) : real * real =
    if AstroTime.scaleOf tm = AstroTime.TT then AstroTime.toJd2 tm
    else AstroTime.toJd2 (AstroTime.convert timeCtx AstroTime.TT tm)

  fun toTdbPair (timeCtx : AstroTime.context, tm : AstroTime.t) : real * real =
    if AstroTime.scaleOf tm = AstroTime.TDB then AstroTime.toJd2 tm
    else AstroTime.toJd2 (AstroTime.convert timeCtx AstroTime.TDB tm)

  (* ---- IERS 2003 Fundamental Arguments (ERFA iauFa*03) ---- *)

  fun fal03 t =
    Real.rem (485868.249036 + t * (1717915923.2178 + t * (31.8792 + t * (0.051635 + t * (~0.00024470)))), turnAs) * arcsecToRad

  fun falp03 t =
    Real.rem (1287104.793048 + t * (129596581.0481 + t * (~0.5532 + t * (0.000136 + t * (~0.00001149)))), turnAs) * arcsecToRad

  fun faf03 t =
    Real.rem (335779.526232 + t * (1739527262.8478 + t * (~12.7512 + t * (~0.001037 + t * 0.00000417))), turnAs) * arcsecToRad

  fun fad03 t =
    Real.rem (1072260.703692 + t * (1602961601.2090 + t * (~6.3706 + t * (0.006593 + t * (~0.00003169)))), turnAs) * arcsecToRad

  fun faom03 t =
    Real.rem (450160.398036 + t * (~6962890.5431 + t * (7.4722 + t * (0.007702 + t * (~0.00005939)))), turnAs) * arcsecToRad

  fun fame03 t = Real.rem (4.402608842 + 2608.7903141574 * t, twoPi)
  fun fave03 t = Real.rem (3.176146697 + 1021.3285546211 * t, twoPi)
  fun fae03 t = Real.rem (1.753470314 + 628.3075849991 * t, twoPi)
  fun fama03 t = Real.rem (6.203480913 + 334.0612426700 * t, twoPi)
  fun faju03 t = Real.rem (0.599546497 + 52.9690962641 * t, twoPi)
  fun fasa03 t = Real.rem (0.874016757 + 21.3299104960 * t, twoPi)
  fun faur03 t = Real.rem (5.481293872 + 7.4781598567 * t, twoPi)
  fun fapa03 t = (0.024381750 + 0.00000538691 * t) * t

  (* ---- IAU 2000A (1,365 terms), 2006/2000A, and 2000B (77 terms) Nutation ---- *)

  fun nut00a (tt1, tt2) =
    let
      val t = ((tt1 - dj00) + tt2) / djc
      val el = fal03 t
      val elp = Real.rem (1287104.79305 + t * (129596581.0481 + t * (~0.5532 + t * (0.000136 + t * (~0.00001149)))), turnAs) * arcsecToRad
      val f = faf03 t
      val d = Real.rem (1072260.70369 + t * (1602961601.2090 + t * (~6.3706 + t * (0.006593 + t * (~0.00003169)))), turnAs) * arcsecToRad
      val om = faom03 t
      val xls = AstroIau2000aData.luniSolarTerms ()
      fun sumLs (i, dpAcc, deAcc) =
        if i < 0 then (dpAcc * u2r, deAcc * u2r)
        else
          let
            val row = Vector.sub (xls, i)
            val arg = Real.rem (
              Real.fromInt (#nl row) * el +
              Real.fromInt (#nlp row) * elp +
              Real.fromInt (#nf row) * f +
              Real.fromInt (#nd row) * d +
              Real.fromInt (#nom row) * om, twoPi)
            val s = Math.sin arg
            val c = Math.cos arg
            val dp' = dpAcc + (#sp row + #spt row * t) * s + #cp row * c
            val de' = deAcc + (#ce row + #cet row * t) * c + #se row * s
          in
            sumLs (i - 1, dp', de')
          end
      val (dpsils, depsls) = sumLs (Vector.length xls - 1, 0.0, 0.0)
      val al = Real.rem (2.35555598 + 8328.6914269554 * t, twoPi)
      val af = Real.rem (1.627905234 + 8433.466158131 * t, twoPi)
      val ad = Real.rem (5.198466741 + 7771.3771468121 * t, twoPi)
      val aom = Real.rem (2.18243920 - 33.757045 * t, twoPi)
      val apa = fapa03 t
      val alme = fame03 t
      val alve = fave03 t
      val alea = fae03 t
      val alma = fama03 t
      val alju = faju03 t
      val alsa = fasa03 t
      val alur = faur03 t
      val alne = Real.rem (5.321159000 + 3.8127774000 * t, twoPi)
      val xpl = AstroIau2000aData.planetaryTerms ()
      fun sumPl (i, dpAcc, deAcc) =
        if i < 0 then (dpAcc * u2r, deAcc * u2r)
        else
          let
            val row = Vector.sub (xpl, i)
            val arg = Real.rem (
              Real.fromInt (#nl row) * al +
              Real.fromInt (#nf row) * af +
              Real.fromInt (#nd row) * ad +
              Real.fromInt (#nom row) * aom +
              Real.fromInt (#nme row) * alme +
              Real.fromInt (#nve row) * alve +
              Real.fromInt (#nea row) * alea +
              Real.fromInt (#nma row) * alma +
              Real.fromInt (#nju row) * alju +
              Real.fromInt (#nsa row) * alsa +
              Real.fromInt (#nur row) * alur +
              Real.fromInt (#nne row) * alne +
              Real.fromInt (#npa row) * apa, twoPi)
            val s = Math.sin arg
            val c = Math.cos arg
            val dp' = dpAcc + #sp row * s + #cp row * c
            val de' = deAcc + #se row * s + #ce row * c
          in
            sumPl (i - 1, dp', de')
          end
      val (dpsipl, depspl) = sumPl (Vector.length xpl - 1, 0.0, 0.0)
    in
      (dpsils + dpsipl, depsls + depspl)
    end

  fun nut06a (tt1, tt2) =
    let
      val t = ((tt1 - dj00) + tt2) / djc
      val fj2 = ~2.7774e~6 * t
      val (dp, de) = nut00a (tt1, tt2)
    in
      (dp + dp * (0.4697e~6 + fj2), de + de * fj2)
    end

  fun nut00b (tt1, tt2) =
    let
      val t = ((tt1 - dj00) + tt2) / djc
      val el = Real.rem (485868.249036 + t * 1717915923.2178, turnAs) * arcsecToRad
      val elp = Real.rem (1287104.79305 + t * 129596581.0481, turnAs) * arcsecToRad
      val f = Real.rem (335779.526232 + t * 1739527262.8478, turnAs) * arcsecToRad
      val d = Real.rem (1072260.70369 + t * 1602961601.2090, turnAs) * arcsecToRad
      val om = Real.rem (450160.398036 - t * 6962890.5431, turnAs) * arcsecToRad
      val xls = AstroIau2000aData.luniSolarTerms ()
      val topIdx = Int.min (76, Vector.length xls - 1)
      fun sumLs (i, dpAcc, deAcc) =
        if i < 0 then (dpAcc * u2r, deAcc * u2r)
        else
          let
            val row = Vector.sub (xls, i)
            val arg = Real.rem (
              Real.fromInt (#nl row) * el +
              Real.fromInt (#nlp row) * elp +
              Real.fromInt (#nf row) * f +
              Real.fromInt (#nd row) * d +
              Real.fromInt (#nom row) * om, twoPi)
            val s = Math.sin arg
            val c = Math.cos arg
            val dp' = dpAcc + (#sp row + #spt row * t) * s + #cp row * c
            val de' = deAcc + (#ce row + #cet row * t) * c + #se row * s
          in
            sumLs (i - 1, dp', de')
          end
      val (dpsils, depsls) = sumLs (topIdx, 0.0, 0.0)
      val dpsipl = ~0.135e~3 * arcsecToRad
      val depspl =  0.388e~3 * arcsecToRad
    in
      (dpsils + dpsipl, depsls + depspl)
    end

  fun nutation (model, tt) =
    let
      val pair = toTtPair (AstroTime.defaultContext, tt)
      val (dp, de) =
        case model of
          Iau2006_2000A => nut06a pair
        | Iau2006_2000B => nut00b pair
    in
      {dPsi = AstroConst.rad dp, dEps = AstroConst.rad de}
    end

  (* ---- IAU 2006 Precession, Obliquity, CIP, C2I, C2T ---- *)

  fun obl06Val (tt1, tt2) =
    let
      val t = ((tt1 - dj00) + tt2) / djc
    in
      (84381.406 +
        (~46.836769 +
          (~0.0001831 +
            (0.00200340 +
              (~0.000000576 +
                (~0.0000000434) * t) * t) * t) * t) * t) * arcsecToRad
    end

  fun meanObliquity06 tt =
    AstroConst.rad (obl06Val (toTtPair (AstroTime.defaultContext, tt)))

  fun pfw06 (tt1, tt2) =
    let
      val t = ((tt1 - dj00) + tt2) / djc
      val gamb = (~0.052928 + (10.556378 + (0.4932044 + (~0.00031238 + (~0.000002788 + 0.0000000260 * t) * t) * t) * t) * t) * arcsecToRad
      val phib = (84381.412819 + (~46.811016 + (0.0511268 + (0.00053289 + (~0.000000440 + (~0.0000000176) * t) * t) * t) * t) * t) * arcsecToRad
      val psib = (~0.041775 + (5038.481484 + (1.5584175 + (~0.00018522 + (~0.000026452 + (~0.0000000148) * t) * t) * t) * t) * t) * arcsecToRad
      val epsa = obl06Val (tt1, tt2)
    in
      (gamb, phib, psib, epsa)
    end

  fun fw2m (gamb, phib, psi, eps) =
    let
      val r0 = AstroConst.mat3RotZ (AstroConst.rad gamb)
      val r1 = AstroConst.mat3Mul (AstroConst.mat3RotX (AstroConst.rad phib), r0)
      val r2 = AstroConst.mat3Mul (AstroConst.mat3RotZ (AstroConst.rad (~psi)), r1)
    in
      AstroConst.mat3Mul (AstroConst.mat3RotX (AstroConst.rad (~eps)), r2)
    end

  fun pmat06 (tt1, tt2) =
    let
      val (gamb, phib, psib, epsa) = pfw06 (tt1, tt2)
    in
      fw2m (gamb, phib, psib, epsa)
    end

  fun pnm06 (model, tt1, tt2) =
    let
      val (gamb, phib, psib, epsa) = pfw06 (tt1, tt2)
      val (dp, de) =
        case model of
          Iau2006_2000A => nut06a (tt1, tt2)
        | Iau2006_2000B =>
            let
              val t = ((tt1 - dj00) + tt2) / djc
              val fj2 = ~2.7774e~6 * t
              val (dp0, de0) = nut00b (tt1, tt2)
            in
              (dp0 + dp0 * (0.4697e~6 + fj2), de0 + de0 * fj2)
            end
    in
      fw2m (gamb, phib, psib + dp, epsa + de)
    end

  val s06S0 : (int * int * int * int * int * int * int * int * real * real) vector = Vector.fromList [
    (0, 0, 0, 0, 1, 0, 0, 0, ~2640.73e~6, 0.39e~6),
    (0, 0, 0, 0, 2, 0, 0, 0, ~63.53e~6, 0.02e~6),
    (0, 0, 2, ~2, 3, 0, 0, 0, ~11.75e~6, ~0.01e~6),
    (0, 0, 2, ~2, 1, 0, 0, 0, ~11.21e~6, ~0.01e~6),
    (0, 0, 2, ~2, 2, 0, 0, 0, 4.57e~6, 0.0),
    (0, 0, 2, 0, 3, 0, 0, 0, ~2.02e~6, 0.0),
    (0, 0, 2, 0, 1, 0, 0, 0, ~1.98e~6, 0.0),
    (0, 0, 0, 0, 3, 0, 0, 0, 1.72e~6, 0.0),
    (0, 1, 0, 0, 1, 0, 0, 0, 1.41e~6, 0.01e~6),
    (0, 1, 0, 0, ~1, 0, 0, 0, 1.26e~6, 0.01e~6),
    (1, 0, 0, 0, ~1, 0, 0, 0, 0.63e~6, 0.0),
    (1, 0, 0, 0, 1, 0, 0, 0, 0.63e~6, 0.0),
    (0, 1, 2, ~2, 3, 0, 0, 0, ~0.46e~6, 0.0),
    (0, 1, 2, ~2, 1, 0, 0, 0, ~0.45e~6, 0.0),
    (0, 0, 4, ~4, 4, 0, 0, 0, ~0.36e~6, 0.0),
    (0, 0, 1, ~1, 1, ~8, 12, 0, 0.24e~6, 0.12e~6),
    (0, 0, 2, 0, 0, 0, 0, 0, ~0.32e~6, 0.0),
    (0, 0, 2, 0, 2, 0, 0, 0, ~0.28e~6, 0.0),
    (1, 0, 2, 0, 3, 0, 0, 0, ~0.27e~6, 0.0),
    (1, 0, 2, 0, 1, 0, 0, 0, ~0.26e~6, 0.0),
    (0, 0, 2, ~2, 0, 0, 0, 0, 0.21e~6, 0.0),
    (0, 1, ~2, 2, ~3, 0, 0, 0, ~0.19e~6, 0.0),
    (0, 1, ~2, 2, ~1, 0, 0, 0, ~0.18e~6, 0.0),
    (0, 0, 0, 0, 0, 8, ~13, ~1, 0.10e~6, ~0.05e~6),
    (0, 0, 0, 2, 0, 0, 0, 0, ~0.15e~6, 0.0),
    (2, 0, ~2, 0, ~1, 0, 0, 0, 0.14e~6, 0.0),
    (0, 1, 2, ~2, 2, 0, 0, 0, 0.14e~6, 0.0),
    (1, 0, 0, ~2, 1, 0, 0, 0, ~0.14e~6, 0.0),
    (1, 0, 0, ~2, ~1, 0, 0, 0, ~0.14e~6, 0.0),
    (0, 0, 4, ~2, 4, 0, 0, 0, ~0.13e~6, 0.0),
    (0, 0, 2, ~2, 4, 0, 0, 0, 0.11e~6, 0.0),
    (1, 0, ~2, 0, ~3, 0, 0, 0, ~0.11e~6, 0.0),
    (1, 0, ~2, 0, ~1, 0, 0, 0, ~0.11e~6, 0.0)
  ]

  val s06S1 : (int * int * int * int * int * int * int * int * real * real) vector = Vector.fromList [
    (0, 0, 0, 0, 2, 0, 0, 0, ~0.07e~6, 3.57e~6),
    (0, 0, 0, 0, 1, 0, 0, 0, 1.73e~6, ~0.03e~6),
    (0, 0, 2, ~2, 3, 0, 0, 0, 0.0, 0.48e~6)
  ]

  val s06S2 : (int * int * int * int * int * int * int * int * real * real) vector = Vector.fromList [
    (0, 0, 0, 0, 1, 0, 0, 0, 743.52e~6, ~0.17e~6),
    (0, 0, 2, ~2, 2, 0, 0, 0, 56.91e~6, 0.06e~6),
    (0, 0, 2, 0, 2, 0, 0, 0, 9.84e~6, ~0.01e~6),
    (0, 0, 0, 0, 2, 0, 0, 0, ~8.85e~6, 0.01e~6),
    (0, 1, 0, 0, 0, 0, 0, 0, ~6.38e~6, ~0.05e~6),
    (1, 0, 0, 0, 0, 0, 0, 0, ~3.07e~6, 0.0),
    (0, 1, 2, ~2, 2, 0, 0, 0, 2.23e~6, 0.0),
    (0, 0, 2, 0, 1, 0, 0, 0, 1.67e~6, 0.0),
    (1, 0, 2, 0, 2, 0, 0, 0, 1.30e~6, 0.0),
    (0, 1, ~2, 2, ~2, 0, 0, 0, 0.93e~6, 0.0),
    (1, 0, 0, ~2, 0, 0, 0, 0, 0.68e~6, 0.0),
    (0, 0, 2, ~2, 1, 0, 0, 0, ~0.55e~6, 0.0),
    (1, 0, ~2, 0, ~2, 0, 0, 0, 0.53e~6, 0.0),
    (0, 0, 0, 2, 0, 0, 0, 0, ~0.27e~6, 0.0),
    (1, 0, 0, 0, 1, 0, 0, 0, ~0.27e~6, 0.0),
    (1, 0, ~2, ~2, ~2, 0, 0, 0, ~0.26e~6, 0.0),
    (1, 0, 0, 0, ~1, 0, 0, 0, ~0.25e~6, 0.0),
    (1, 0, 2, 0, 1, 0, 0, 0, 0.22e~6, 0.0),
    (2, 0, 0, ~2, 0, 0, 0, 0, ~0.21e~6, 0.0),
    (2, 0, ~2, 0, ~1, 0, 0, 0, 0.20e~6, 0.0),
    (0, 0, 2, 2, 2, 0, 0, 0, 0.17e~6, 0.0),
    (2, 0, 2, 0, 2, 0, 0, 0, 0.13e~6, 0.0),
    (2, 0, 0, 0, 0, 0, 0, 0, ~0.13e~6, 0.0),
    (1, 0, 2, ~2, 2, 0, 0, 0, ~0.12e~6, 0.0),
    (0, 0, 2, 0, 0, 0, 0, 0, ~0.11e~6, 0.0)
  ]

  val s06S3 : (int * int * int * int * int * int * int * int * real * real) vector = Vector.fromList [
    (0, 0, 0, 0, 1, 0, 0, 0, 0.30e~6, ~23.42e~6),
    (0, 0, 2, ~2, 2, 0, 0, 0, ~0.03e~6, ~1.46e~6),
    (0, 0, 2, 0, 2, 0, 0, 0, ~0.01e~6, ~0.25e~6),
    (0, 0, 0, 0, 2, 0, 0, 0, 0.0, 0.23e~6)
  ]

  val s06S4 : (int * int * int * int * int * int * int * int * real * real) vector = Vector.fromList [
    (0, 0, 0, 0, 1, 0, 0, 0, ~0.26e~6, ~0.01e~6)
  ]

  fun s06Val (tt1, tt2, x, y) =
    let
      val t = ((tt1 - dj00) + tt2) / djc
      val f0 = fal03 t
      val f1 = falp03 t
      val f2 = faf03 t
      val f3 = fad03 t
      val f4 = faom03 t
      val f5 = fave03 t
      val f6 = fae03 t
      val f7 = fapa03 t
      fun evalSeries (vec, init) =
        let
          fun go (i, acc) =
            if i < 0 then acc
            else
              let
                val (n0, n1, n2, n3, n4, n5, n6, n7, s, c) = Vector.sub (vec, i)
                val a =
                  Real.fromInt n0 * f0 + Real.fromInt n1 * f1 +
                  Real.fromInt n2 * f2 + Real.fromInt n3 * f3 +
                  Real.fromInt n4 * f4 + Real.fromInt n5 * f5 +
                  Real.fromInt n6 * f6 + Real.fromInt n7 * f7
              in
                go (i - 1, acc + s * Math.sin a + c * Math.cos a)
              end
        in
          go (Vector.length vec - 1, init)
        end
      val w0 = evalSeries (s06S0, 94.00e~6)
      val w1 = evalSeries (s06S1, 3808.65e~6)
      val w2 = evalSeries (s06S2, ~122.68e~6)
      val w3 = evalSeries (s06S3, ~72574.11e~6)
      val w4 = evalSeries (s06S4, 27.98e~6)
      val w5 = 15.62e~6
    in
      (w0 + (w1 + (w2 + (w3 + (w4 + w5 * t) * t) * t) * t) * t) * arcsecToRad - x * y / 2.0
    end

  fun cipXY (model, tt) =
    let
      val (tt1, tt2) = toTtPair (AstroTime.defaultContext, tt)
      val rnpb = pnm06 (model, tt1, tt2)
      val x = #r20 rnpb
      val y = #r21 rnpb
      val s = s06Val (tt1, tt2, x, y)
    in
      {x = x, y = y, s = s}
    end

  fun c2ixys (x, y, s) =
    let
      val r2 = x * x + y * y
      val e = if r2 > 0.0 then Math.atan2 (y, x) else 0.0
      val d = Math.atan2 (Math.sqrt r2, Math.sqrt (Real.max (0.0, 1.0 - r2)))
      val r0 = AstroConst.mat3RotZ (AstroConst.rad e)
      val r1 = AstroConst.mat3Mul (AstroConst.mat3RotY (AstroConst.rad d), r0)
    in
      AstroConst.mat3Mul (AstroConst.mat3RotZ (AstroConst.rad (~(e + s))), r1)
    end

  fun c2iMatrix (ctx : obs_context) =
    let
      val (tt1, tt2) = toTtPair (#timeCtx ctx, #time ctx)
      val rnpb = pnm06 (#nutation ctx, tt1, tt2)
      val x0 = #r20 rnpb
      val y0 = #r21 rnpb
      val eop = AstroTime.eopAt (#timeCtx ctx) (#time ctx)
      val x = x0 + #dXMas eop * masToRad
      val y = y0 + #dYMas eop * masToRad
      val s = s06Val (tt1, tt2, x, y)
    in
      c2ixys (x, y, s)
    end

  fun sp00 (tt1, tt2) =
    let
      val t = ((tt1 - dj00) + tt2) / djc
    in
      ~47.0e~6 * t * arcsecToRad
    end

  fun pom00 (xp, yp, sp) =
    let
      val r0 = AstroConst.mat3RotZ (AstroConst.rad sp)
      val r1 = AstroConst.mat3Mul (AstroConst.mat3RotY (AstroConst.rad (~xp)), r0)
    in
      AstroConst.mat3Mul (AstroConst.mat3RotX (AstroConst.rad (~yp)), r1)
    end

  fun tirsToItrsMatrix (ctx : obs_context) =
    let
      val (tt1, tt2) = toTtPair (#timeCtx ctx, #time ctx)
      val sp = sp00 (tt1, tt2)
      val eop = AstroTime.eopAt (#timeCtx ctx) (#time ctx)
    in
      pom00 (#xpArcsec eop * arcsecToRad, #ypArcsec eop * arcsecToRad, sp)
    end

  fun c2tMatrix (ctx : obs_context) =
    let
      val rc2i = c2iMatrix ctx
      val era = AstroConst.toRad (AstroTime.earthRotationAngle (#timeCtx ctx) (#time ctx))
      val rpom = tirsToItrsMatrix ctx
    in
      AstroConst.mat3Mul (rpom, AstroConst.mat3Mul (AstroConst.mat3RotZ (AstroConst.rad era), rc2i))
    end

  (* ---- Galactic & Supergalactic Rotation Matrices ---- *)

  (* ERFA iauIcrs2g: Hipparcos ICRS -> IAU 1958 Galactic System II *)
  val icrsToGalacticMatrix : AstroConst.mat3 = {
    r00 = ~0.054875560416215368492398900454,
    r01 = ~0.873437090234885048760383168409,
    r02 = ~0.483835015548713226831774175116,
    r10 =  0.494109427875583673525222371358,
    r11 = ~0.444829629960011178146614061616,
    r12 =  0.746982244497218890527388004556,
    r20 = ~0.867666149019004701181616534570,
    r21 = ~0.198076373431201528180486091412,
    r22 =  0.455983776175066922272100478348
  }

  (* de Vaucouleurs (1976) Supergalactic: NGP (l=47.37 deg, b=+6.32 deg), node (l=137.37 deg, b=0) *)
  val galacticToSupergalacticMatrix : AstroConst.mat3 =
    let
      val r0 = AstroConst.mat3RotZ (AstroConst.deg 47.37)
      val r1 = AstroConst.mat3Mul (AstroConst.mat3RotY (AstroConst.deg (90.0 - 6.32)), r0)
    in
      AstroConst.mat3Mul (AstroConst.mat3RotZ (AstroConst.deg 90.0), r1)
    end

  (* ---- Ecliptic, FK5 & FK4 Matrices ---- *)

  fun ecm06Mat (timeCtx, epoch) =
    let
      val (tt1, tt2) = toTtPair (timeCtx, epoch)
      val bp = pmat06 (tt1, tt2)
      val eps0 = obl06Val (tt1, tt2)
    in
      AstroConst.mat3Mul (AstroConst.mat3RotX (AstroConst.rad eps0), bp)
    end

  fun trueEclMat (model, timeCtx, epoch) =
    let
      val (tt1, tt2) = toTtPair (timeCtx, epoch)
      val (gamb, phib, psib, epsa) = pfw06 (tt1, tt2)
      val (dp, de) =
        case model of
          Iau2006_2000A => nut06a (tt1, tt2)
        | Iau2006_2000B =>
            let
              val t = ((tt1 - dj00) + tt2) / djc
              val fj2 = ~2.7774e~6 * t
              val (dp0, de0) = nut00b (tt1, tt2)
            in
              (dp0 + dp0 * (0.4697e~6 + fj2), de0 + de0 * fj2)
            end
      val rnpb = fw2m (gamb, phib, psib + dp, epsa + de)
    in
      AstroConst.mat3Mul (AstroConst.mat3RotX (AstroConst.rad (epsa + de)), rnpb)
    end

  (* ERFA iauPmat76 / iauPrec76 from J2000.0 to epoch *)
  fun fk5PrecMat (timeCtx, epoch) =
    let
      val (tt1, tt2) = toTtPair (timeCtx, epoch)
      val t = ((tt1 - dj00) + tt2) / djc
      val zeta = (2306.2181 + (0.30188 + 0.017998 * t) * t) * t * arcsecToRad
      val z = (2306.2181 + (1.09468 + 0.018203 * t) * t) * t * arcsecToRad
      val theta = (2004.3109 + (~0.42665 - 0.041833 * t) * t) * t * arcsecToRad
      val r0 = AstroConst.mat3RotZ (AstroConst.rad (~zeta))
      val r1 = AstroConst.mat3Mul (AstroConst.mat3RotY (AstroConst.rad theta), r0)
    in
      AstroConst.mat3Mul (AstroConst.mat3RotZ (AstroConst.rad (~z)), r1)
    end

  (* ERFA iauPrebn: Newcomb precession in FK4 from B1950.0 to Besselian epoch *)
  fun fk4PrecMat (timeCtx, epoch) =
    let
      val tt =
        if AstroTime.scaleOf epoch = AstroTime.TT then epoch
        else AstroTime.convert timeCtx AstroTime.TT epoch
      val bep = AstroTime.toBesselianEpoch tt
      val t0 = 0.5 (* (1950.0 - 1900.0) / 100.0 *)
      val t = (bep - 1950.0) / 100.0
      val zeta = ((2304.250 + 1.396 * t0) * t + (0.302 + 0.00027 * t0) * t * t + 0.018 * t * t * t) * arcsecToRad
      val z = zeta + ((0.791 + 0.001 * t) * t * t) * arcsecToRad
      val theta = ((2004.682 - 0.853 * t0) * t - (0.426 + 0.00037 * t0) * t * t - 0.042 * t * t * t) * arcsecToRad
      val r0 = AstroConst.mat3RotZ (AstroConst.rad (~zeta))
      val r1 = AstroConst.mat3Mul (AstroConst.mat3RotY (AstroConst.rad theta), r0)
    in
      AstroConst.mat3Mul (AstroConst.mat3RotZ (AstroConst.rad (~z)), r1)
    end

  (* Standish (1982) / Aoki et al. (1983) / ERFA iauFk425 (B1950 -> J2000) position matrix & E-terms *)
  val fk4ToFk5Mat : AstroConst.mat3 = {
    r00 =  0.9999256782, r01 = ~0.0111820611, r02 = ~0.0048579477,
    r10 =  0.0111820610, r11 =  0.9999374784, r12 = ~0.0000271765,
    r20 =  0.0048579479, r21 = ~0.0000271474, r22 =  0.9999881997
  }

  fun mat3Inv (m : AstroConst.mat3) : AstroConst.mat3 =
    let
      val c00 = #r11 m * #r22 m - #r12 m * #r21 m
      val c01 = #r12 m * #r20 m - #r10 m * #r22 m
      val c02 = #r10 m * #r21 m - #r11 m * #r20 m
      val det = #r00 m * c00 + #r01 m * c01 + #r02 m * c02
      val inv = 1.0 / det
    in
      {
        r00 = c00 * inv,
        r01 = (#r02 m * #r21 m - #r01 m * #r22 m) * inv,
        r02 = (#r01 m * #r12 m - #r02 m * #r11 m) * inv,
        r10 = c01 * inv,
        r11 = (#r00 m * #r22 m - #r02 m * #r20 m) * inv,
        r12 = (#r02 m * #r10 m - #r00 m * #r12 m) * inv,
        r20 = c02 * inv,
        r21 = (#r01 m * #r20 m - #r00 m * #r21 m) * inv,
        r22 = (#r00 m * #r11 m - #r01 m * #r10 m) * inv
      }
    end

  val fk5ToFk4Mat : AstroConst.mat3 = mat3Inv fk4ToFk5Mat

  val fk4EtermsVec : AstroConst.vec3 =
    AstroConst.vec3 (~1.62557e~6, ~0.31919e~6, ~0.13843e~6)

  fun addFk4Eterms (u : AstroConst.vec3) : AstroConst.vec3 =
    let
      val w = AstroConst.vecDot (u, fk4EtermsVec)
      val delta = AstroConst.vecSub (fk4EtermsVec, AstroConst.vecScale (w, u))
      val (u', _) = AstroConst.vecUnit (AstroConst.vecAdd (u, delta))
    in
      u'
    end

  fun removeFk4Eterms (uFk4 : AstroConst.vec3) : AstroConst.vec3 =
    let
      fun iter (k, u) =
        if k <= 0 then u
        else
          let
            val w = AstroConst.vecDot (u, fk4EtermsVec)
            val delta = AstroConst.vecSub (fk4EtermsVec, AstroConst.vecScale (w, u))
            val (u', _) = AstroConst.vecUnit (AstroConst.vecSub (uFk4, delta))
          in
            iter (k - 1, u')
          end
    in
      iter (3, uFk4)
    end

  (* ---- Atmospheric Refraction (ERFA iauRefco + Newton Inversion) ---- *)

  fun validateWeather (ctx, {pressureHpa, tempC, relHumidity, wavelengthUm} : weather) =
    let
      val p = ensureFinite (ctx, "pressureHpa", pressureHpa)
      val tc = ensureFinite (ctx, "tempC", tempC)
      val rh = ensureFinite (ctx, "relHumidity", relHumidity)
      val wl = ensureFinite (ctx, "wavelengthUm", wavelengthUm)
      val _ =
        if p < 0.0 then invalidArg (ctx, "pressureHpa must be non-negative")
        else if rh < 0.0 orelse rh > 1.0 then invalidArg (ctx, "relHumidity must be in [0.0, 1.0]")
        else if wl <= 0.0 then invalidArg (ctx, "wavelengthUm must be positive")
        else ()
    in
      {pressureHpa = p, tempC = tc, relHumidity = rh, wavelengthUm = wl}
    end

  fun refractionConstants (w : weather) =
    let
      val ctx = "AstroFrame.refractionConstants"
      val {pressureHpa, tempC, relHumidity, wavelengthUm} = validateWeather (ctx, w)
    in
      if Real.== (pressureHpa, 0.0) then {refa = 0.0, refb = 0.0}
      else
        let
          val t = clamp (~150.0, 200.0, tempC)
          val p = clamp (0.0, 10000.0, pressureHpa)
          val r = clamp (0.0, 1.0, relHumidity)
          val wl = clamp (0.1, 1.0e6, wavelengthUm)
          val optic = wl <= 100.0
          val tk = t + 273.15
          val ps =
            Math.pow (10.0, (0.7859 + 0.03477 * t) / (1.0 + 0.00412 * t)) *
            (1.0 + p * (4.5e~6 + 6.0e~10 * t * t))
          val pw =
            if p <= 0.0 orelse Real.== (r, 0.0) then 0.0
            else
              let
                val denom = 1.0 - (1.0 - r) * ps / p
              in
                if denom <= 0.0 then p
                else Real.min (p, r * ps / denom)
              end
          val g =
            if optic then
              let
                val wlsq = wl * wl
              in
                ((77.53484e~6 + (4.39108e~7 + 3.666e~9 / wlsq) / wlsq) * p - 11.2684e~6 * pw) / tk
              end
            else
              (77.6890e~6 * p - (6.3938e~6 - 0.375463 / tk) * pw) / tk
          val beta0 = 4.4474e~6 * tk
          val beta = if optic then beta0 else beta0 - 0.0074 * pw * beta0
          val refa = g * (1.0 - beta)
          val refb = ~g * (beta - 0.5 * g)
        in
          {refa = refa, refb = refb}
        end
    end

  val selMinRefr = 0.05
  val zMaxRefr = Math.acos selMinRefr
  val tzMaxRefr = Math.sqrt (1.0 - selMinRefr * selMinRefr) / selMinRefr

  fun evalRefrDz (refa, refb, zObs) =
    let
      val cz = Math.cos zObs
      val tz =
        if cz >= selMinRefr then Math.sin zObs / cz
        else tzMaxRefr
    in
      (refa + refb * tz * tz) * tz
    end

  fun removeRefraction (w : weather, appAlt : AstroConst.angle) : AstroConst.angle =
    let
      val ctx = "AstroFrame.removeRefraction"
      val altRad = AstroConst.toRad appAlt
      val _ =
        if altRad < ~halfPi - 1.0e~12 orelse altRad > halfPi + 1.0e~12 then
          invalidArg (ctx, "altitude must be in [-pi/2, pi/2]")
        else ()
      val {refa, refb} = refractionConstants w
      val altClamped = clamp (~halfPi, halfPi, altRad)
    in
      if Real.== (refa, 0.0) andalso Real.== (refb, 0.0) then
        AstroConst.rad altClamped
      else
        let
          val zObs = halfPi - altClamped
          val dz = evalRefrDz (refa, refb, zObs)
        in
          AstroConst.rad (clamp (~halfPi, halfPi, altClamped - dz))
        end
    end

  fun applyRefraction (w : weather, trueAlt : AstroConst.angle) : AstroConst.angle =
    let
      val ctx = "AstroFrame.applyRefraction"
      val altRad = AstroConst.toRad trueAlt
      val _ =
        if altRad < ~halfPi - 1.0e~12 orelse altRad > halfPi + 1.0e~12 then
          invalidArg (ctx, "altitude must be in [-pi/2, pi/2]")
        else ()
      val {refa, refb} = refractionConstants w
      val altClamped = clamp (~halfPi, halfPi, altRad)
    in
      if Real.== (refa, 0.0) andalso Real.== (refb, 0.0) then
        AstroConst.rad altClamped
      else
        let
          val zTrue = halfPi - altClamped
          val dzMax = (refa + refb * tzMaxRefr * tzMaxRefr) * tzMaxRefr
        in
          if zTrue <= 0.0 then AstroConst.rad halfPi
          else if zTrue >= zMaxRefr + dzMax then
            AstroConst.rad (clamp (~halfPi, halfPi, halfPi - (zTrue - dzMax)))
          else
            let
              fun f z =
                let
                  val cz = Math.cos z
                  val tz = Math.sin z / cz
                  val w = refb * tz * tz
                  val fv = z + (refa + w) * tz - zTrue
                  val fp = 1.0 + (refa + 3.0 * w) / (cz * cz)
                in
                  (fv, fp)
                end
              fun solve (iter, lo, hi, z) =
                if iter <= 0 then z
                else
                  let
                    val (fv, fp) = f z
                  in
                    if Real.abs fv <= 1.0e~15 then z
                    else
                      let
                        val (lo', hi') = if fv < 0.0 then (z, hi) else (lo, z)
                        val zNewt = if fp > 0.05 then z - fv / fp else 0.5 * (lo' + hi')
                        val zNext =
                          if zNewt > lo' andalso zNewt < hi' then zNewt
                          else 0.5 * (lo' + hi')
                      in
                        if Real.abs (zNext - z) <= 1.0e~15 then zNext
                        else solve (iter - 1, lo', hi', zNext)
                      end
                  end
              val zInit = clamp (0.0, zMaxRefr, zTrue)
              val zObs = solve (30, 0.0, zMaxRefr, zInit)
            in
              AstroConst.rad (clamp (~halfPi, halfPi, halfPi - zObs))
            end
        end
    end

  (* ---- Light Deflection & Stellar Aberration (ERFA iauLd / iauAb) ---- *)

  fun ld (bm, p, q, e, em, dlim) =
    let
      val qpe = AstroConst.vecAdd (q, e)
      val qdqpe = AstroConst.vecDot (q, qpe)
      val w = (bm * erfaSrs / em) / Real.max (qdqpe, dlim)
      val p1 = AstroConst.vecAdd (p, AstroConst.vecScale (w, AstroConst.vecCross (p, AstroConst.vecCross (e, q))))
      val (u, _) = AstroConst.vecUnit p1
    in
      u
    end

  fun ldSun (p, e, em) =
    let
      val dlim = 1.0e~6 / Real.max (em * em, 1.0)
    in
      ld (1.0, p, p, e, em, dlim)
    end

  fun ldSunInverse (pnat, e, em) =
    let
      val dlim = 1.0e~6 / Real.max (em * em, 1.0)
      fun iter (k, prev) =
        if k <= 0 then prev
        else
          let
            val after = ld (1.0, prev, prev, e, em, dlim)
            val diff = AstroConst.vecSub (pnat, after)
            val (next, _) = AstroConst.vecUnit (AstroConst.vecAdd (prev, diff))
          in
            iter (k - 1, next)
          end
    in
      iter (2, pnat)
    end

  fun ab (pnat, v, s, bm1) =
    let
      val pdv = AstroConst.vecDot (pnat, v)
      val w1 = 1.0 + pdv / (1.0 + bm1)
      val w2 = if s > 0.0 then erfaSrs / s else 0.0
      val term1 = AstroConst.vecScale (bm1, pnat)
      val term2 = AstroConst.vecScale (w1, v)
      val term3 = AstroConst.vecScale (w2, AstroConst.vecSub (v, AstroConst.vecScale (pdv, pnat)))
      val (ppr, _) = AstroConst.vecUnit (AstroConst.vecAdd (term1, AstroConst.vecAdd (term2, term3)))
    in
      ppr
    end

  fun abInverse (ppr, v, s, bm1) =
    let
      fun iter (k, prev) =
        if k <= 0 then prev
        else
          let
            val after = ab (prev, v, s, bm1)
            val diff = AstroConst.vecSub (ppr, after)
            val (next, _) = AstroConst.vecUnit (AstroConst.vecAdd (prev, diff))
          in
            iter (k - 1, next)
          end
    in
      iter (3, ppr)
    end

  (* ---- Astrometry Context Helper ---- *)

  fun astromParams (ctx : obs_context) =
    let
      val (tdb1, tdb2) = toTdbPair (#timeCtx ctx, #time ctx)
      val {heliocentric, barycentric} = epv00TdbPair (tdb1, tdb2)
      val ph = #pos heliocentric
      val em = AstroConst.vecNorm ph
      val eh = AstroConst.vecScale (1.0 / em, ph)
      val pb = #pos barycentric
      val v = AstroConst.vecScale (erfaCr, #vel barycentric)
      val v2 = AstroConst.vecDot (v, v)
      val bm1 = Math.sqrt (Real.max (0.0, 1.0 - v2))
    in
      {tdb1 = tdb1, tdb2 = tdb2, pb = pb, eh = eh, em = em, v = v, bm1 = bm1}
    end

  fun diurabForLoc (loc : earth_location) =
    let
      val {x, y, ...} = geodeticToItrs loc
      val uM = hypot2 (x, y)
    in
      (wfSiderealRadS * uM) / AstroConst.c
    end

  fun applyDiurnalAb (diurab, {x, y, z} : AstroConst.vec3) =
    let
      val f = 1.0 - diurab * y
      val (u, _) = AstroConst.vecUnit (AstroConst.vec3 (f * x, f * (y + diurab), f * z))
    in
      u
    end

  fun removeDiurnalAb (diurab, pApp : AstroConst.vec3) =
    let
      fun iter (k, p) =
        if k <= 0 then p
        else
          let
            val after = applyDiurnalAb (diurab, p)
            val diff = AstroConst.vecSub (pApp, after)
            val (next, _) = AstroConst.vecUnit (AstroConst.vecAdd (p, diff))
          in
            iter (k - 1, next)
          end
    in
      iter (3, pApp)
    end

  (* ---- 6D Space Motion (ERFA iauPmsafe) ---- *)

  fun validateCatalogStar (ctx, star : catalog_star) =
    let
      val _ = ensureFinite (ctx, "pmRaCosDecMasYr", #pmRaCosDecMasYr star)
      val _ = ensureFinite (ctx, "pmDecMasYr", #pmDecMasYr star)
      val _ = ensureFinite (ctx, "parallaxMas", #parallaxMas star)
      val _ = ensureFinite (ctx, "radialVelKmS", #radialVelKmS star)
      val decRad = AstroConst.toRad (#dec star)
      val _ =
        if decRad < ~halfPi - 1.0e~12 orelse decRad > halfPi + 1.0e~12 then
          invalidArg (ctx, "star dec must be in [-pi/2, pi/2]")
        else ()
    in
      ()
    end

  fun propagateSpaceMotion (star : catalog_star, targetEpoch : AstroTime.t) : catalog_star =
    let
      val ctx = "AstroFrame.propagateSpaceMotion"
      val _ = validateCatalogStar (ctx, star)
      val timeCtx = AstroTime.defaultContext
      val dtYears = AstroTime.diffDays timeCtx (targetEpoch, #epoch star) / djy
      val ra0 = AstroConst.toRad (#ra star)
      val dec0 = clamp (~halfPi, halfPi, AstroConst.toRad (#dec star))
      val sra0 = Math.sin ra0
      val cra0 = Math.cos ra0
      val sdec0 = Math.sin dec0
      val cdec0 = Math.cos dec0
      val p0 = AstroConst.vec3 (cdec0 * cra0, cdec0 * sra0, sdec0)
      val eRa0 = AstroConst.vec3 (~sra0, cra0, 0.0)
      val eDec0 = AstroConst.vec3 (~sdec0 * cra0, ~sdec0 * sra0, cdec0)
      val ur0 = #pmRaCosDecMasYr star * masToRad
      val ud0 = #pmDecMasYr star * masToRad
      val pxMas = #parallaxMas star
    in
      if pxMas <= 0.0 then
        let
          val pmVec = AstroConst.vecAdd (AstroConst.vecScale (ur0, eRa0), AstroConst.vecScale (ud0, eDec0))
          val omega = AstroConst.vecNorm pmVec
          val (p1, vTan1) =
            if omega > 0.0 then
              let
                val theta = omega * dtYears
                val uPerp = AstroConst.vecScale (1.0 / omega, pmVec)
                val ct = Math.cos theta
                val st = Math.sin theta
                val pNew = AstroConst.vecAdd (AstroConst.vecScale (ct, p0), AstroConst.vecScale (st, uPerp))
                val vNew = AstroConst.vecAdd (AstroConst.vecScale (~omega * st, p0), AstroConst.vecScale (omega * ct, uPerp))
                val (pUnit, _) = AstroConst.vecUnit pNew
              in
                (pUnit, vNew)
              end
            else
              (p0, AstroConst.vec3 (0.0, 0.0, 0.0))
          val {lon = ra1, lat = dec1} = AstroConst.unitToSpherical p1
          val ra1R = AstroConst.toRad ra1
          val dec1R = AstroConst.toRad dec1
          val sra1 = Math.sin ra1R
          val cra1 = Math.cos ra1R
          val sdec1 = Math.sin dec1R
          val cdec1 = Math.cos dec1R
          val eRa1 = AstroConst.vec3 (~sra1, cra1, 0.0)
          val eDec1 = AstroConst.vec3 (~sdec1 * cra1, ~sdec1 * sra1, cdec1)
        in
          {
            ra = ra1,
            dec = dec1,
            pmRaCosDecMasYr = AstroConst.vecDot (vTan1, eRa1) / masToRad,
            pmDecMasYr = AstroConst.vecDot (vTan1, eDec1) / masToRad,
            parallaxMas = pxMas,
            radialVelKmS = #radialVelKmS star,
            epoch = targetEpoch
          }
        end
      else
        let
          val pxr0 = pxMas * masToRad
          val rAu0 = 1.0 / pxr0
          val vr0 = #radialVelKmS star * vfKmSToAuYr
          val vAuYr = AstroConst.vecAdd (
            AstroConst.vecScale (vr0, p0),
            AstroConst.vecScale (rAu0, AstroConst.vecAdd (AstroConst.vecScale (ur0, eRa0), AstroConst.vecScale (ud0, eDec0))))
          val pAu0 = AstroConst.vecScale (rAu0, p0)
          val pAu1 = AstroConst.vecAdd (pAu0, AstroConst.vecScale (dtYears, vAuYr))
          val rAu1 = AstroConst.vecNorm pAu1
          val _ = if rAu1 <= 0.0 then singularErr (ctx, "star passed through origin") else ()
          val u1 = AstroConst.vecScale (1.0 / rAu1, pAu1)
          val {lon = ra1, lat = dec1} = AstroConst.unitToSpherical u1
          val vr1 = AstroConst.vecDot (u1, vAuYr)
          val vTan1 = AstroConst.vecSub (vAuYr, AstroConst.vecScale (vr1, u1))
          val ra1R = AstroConst.toRad ra1
          val dec1R = AstroConst.toRad dec1
          val sra1 = Math.sin ra1R
          val cra1 = Math.cos ra1R
          val sdec1 = Math.sin dec1R
          val cdec1 = Math.cos dec1R
          val eRa1 = AstroConst.vec3 (~sra1, cra1, 0.0)
          val eDec1 = AstroConst.vec3 (~sdec1 * cra1, ~sdec1 * sra1, cdec1)
        in
          {
            ra = ra1,
            dec = dec1,
            pmRaCosDecMasYr = (AstroConst.vecDot (vTan1, eRa1) / rAu1) / masToRad,
            pmDecMasYr = (AstroConst.vecDot (vTan1, eDec1) / rAu1) / masToRad,
            parallaxMas = (1.0 / rAu1) / masToRad,
            radialVelKmS = vr1 / vfKmSToAuYr,
            epoch = targetEpoch
          }
        end
    end

  (* ---- Complete Astrometric Reduction (ERFA iauAtco13 / iauAtoc13) ---- *)

  fun requireLocation (ctx, obsCtx : obs_context) =
    case #location obsCtx of
      SOME loc => loc
    | NONE => missingErr (ctx, "observer earth_location is required")

  fun catalogToObserved (ctx : obs_context) (star : catalog_star) : observed_place =
    let
      val fctx = "AstroFrame.catalogToObserved"
      val loc = requireLocation (fctx, ctx)
      val _ = validateCatalogStar (fctx, star)
      val _ = validateWeather (fctx, #weather ctx)
      val ap = astromParams ctx
      val (ep1, ep2) = toTdbPair (#timeCtx ctx, #epoch star)
      val dtYears = ((#tdb1 ap - ep1) + (#tdb2 ap - ep2)) / djy
      val ra0 = AstroConst.toRad (#ra star)
      val dec0 = clamp (~halfPi, halfPi, AstroConst.toRad (#dec star))
      val sra0 = Math.sin ra0
      val cra0 = Math.cos ra0
      val sdec0 = Math.sin dec0
      val cdec0 = Math.cos dec0
      val p0 = AstroConst.vec3 (cdec0 * cra0, cdec0 * sra0, sdec0)
      val eRa0 = AstroConst.vec3 (~sra0, cra0, 0.0)
      val eDec0 = AstroConst.vec3 (~sdec0 * cra0, ~sdec0 * sra0, cdec0)
      val ur = #pmRaCosDecMasYr star * masToRad
      val ud = #pmDecMasYr star * masToRad
      val pxr = if #parallaxMas star > 0.0 then #parallaxMas star * masToRad else 0.0
      val pdz = #radialVelKmS star * vfKmSToAuYr * pxr
      val pmVec = AstroConst.vecAdd (AstroConst.vecScale (ur, eRa0), AstroConst.vecScale (ud, eDec0))
      val pSpace = AstroConst.vecAdd (p0, AstroConst.vecScale (dtYears, AstroConst.vecAdd (pmVec, AstroConst.vecScale (pdz, p0))))
      val (pco, _) = AstroConst.vecUnit (AstroConst.vecSub (pSpace, AstroConst.vecScale (pxr, #pb ap)))
      val pnat = ldSun (pco, #eh ap, #em ap)
      val ppr = ab (pnat, #v ap, #em ap, #bm1 ap)
      val c2i = c2iMatrix ctx
      val pCirs = AstroConst.mat3Apply (c2i, ppr)
      val {lon = cirsRa, lat = cirsDec} = AstroConst.unitToSpherical pCirs
      val era = AstroConst.toRad (AstroTime.earthRotationAngle (#timeCtx ctx) (#time ctx))
      val rpom = tirsToItrsMatrix ctx
      val pTirs = AstroConst.mat3Apply (AstroConst.mat3RotZ (AstroConst.rad era), pCirs)
      val pItrs = AstroConst.mat3Apply (rpom, pTirs)
      val elong = AstroConst.toRad (#lon loc)
      val phi = AstroConst.toRad (#lat loc)
      val pHd0 = AstroConst.mat3Apply (AstroConst.mat3RotZ (AstroConst.rad elong), pItrs)
      val diurab = diurabForLoc loc
      val pHd = applyDiurnalAb (diurab, pHd0)
      val hobRad = AstroConst.toRad (AstroConst.wrapPi (AstroConst.rad (Math.atan2 (~(#y pHd), #x pHd))))
      val dobRad = Math.atan2 (#z pHd, hypot2 (#x pHd, #y pHd))
      val robRad = AstroConst.toRad (AstroConst.wrap2Pi (AstroConst.rad (era + elong - hobRad)))
      val sp = Math.sin phi
      val cp = Math.cos phi
      val xa = ~sp * #x pHd + cp * #z pHd
      val ya = #y pHd
      val za = cp * #x pHd + sp * #z pHd
      val rAz = hypot2 (xa, ya)
      val azRad =
        if Real.== (rAz, 0.0) then 0.0
        else AstroConst.toRad (AstroConst.wrap2Pi (AstroConst.rad (Math.atan2 (ya, xa))))
      val altUnr = AstroConst.rad (Math.atan2 (za, rAz))
      val altApp = applyRefraction (#weather ctx, altUnr)
      val zdApp = AstroConst.rad (halfPi - AstroConst.toRad altApp)
    in
      {
        azimuth = AstroConst.rad azRad,
        altitude = altApp,
        zenithDist = zdApp,
        hourAngle = AstroConst.rad hobRad,
        observedDec = AstroConst.rad dobRad,
        observedRa = AstroConst.rad robRad,
        cirsRa = cirsRa,
        cirsDec = cirsDec
      }
    end

  fun observedToIcrs (ctx : obs_context) {azimuth, altitude} : sky_coord =
    let
      val fctx = "AstroFrame.observedToIcrs"
      val loc = requireLocation (fctx, ctx)
      val _ = validateWeather (fctx, #weather ctx)
      val altUnr = AstroConst.toRad (removeRefraction (#weather ctx, altitude))
      val azRad = AstroConst.toRad azimuth
      val ca = Math.cos altUnr
      val xa = ca * Math.cos azRad
      val ya = ca * Math.sin azRad
      val za = Math.sin altUnr
      val phi = AstroConst.toRad (#lat loc)
      val sp = Math.sin phi
      val cp = Math.cos phi
      val pHdApp = AstroConst.vec3 (~sp * xa + cp * za, ya, cp * xa + sp * za)
      val diurab = diurabForLoc loc
      val pHd = removeDiurnalAb (diurab, pHdApp)
      val elong = AstroConst.toRad (#lon loc)
      val pItrs = AstroConst.mat3Apply (AstroConst.mat3RotZ (AstroConst.rad (~elong)), pHd)
      val c2t = c2tMatrix ctx
      val pGcrs = AstroConst.mat3Apply (AstroConst.mat3Transpose c2t, pItrs)
      val ap = astromParams ctx
      val pnat = abInverse (pGcrs, #v ap, #em ap, #bm1 ap)
      val pco = ldSunInverse (pnat, #eh ap, #em ap)
      val {lon, lat} = AstroConst.unitToSpherical pco
    in
      {frame = ICRS, lon = lon, lat = lat, distancePc = NONE}
    end

  (* ---- Frame Transformations (All 15 Frames) ---- *)

  fun sameFrame (a : frame, b : frame) : bool =
    case (a, b) of
      (ICRS, ICRS) => true
    | (GCRS, GCRS) => true
    | (CIRS, CIRS) => true
    | (TIRS, TIRS) => true
    | (ITRS, ITRS) => true
    | (HADec, HADec) => true
    | (AltAz, AltAz) => true
    | (Galactic, Galactic) => true
    | (Supergalactic, Supergalactic) => true
    | (GeocentricMeanEcliptic t1, GeocentricMeanEcliptic t2) =>
        AstroTime.compare AstroTime.defaultContext (t1, t2) = EQUAL
    | (GeocentricTrueEcliptic t1, GeocentricTrueEcliptic t2) =>
        AstroTime.compare AstroTime.defaultContext (t1, t2) = EQUAL
    | (HeliocentricMeanEcliptic t1, HeliocentricMeanEcliptic t2) =>
        AstroTime.compare AstroTime.defaultContext (t1, t2) = EQUAL
    | (BarycentricMeanEcliptic t1, BarycentricMeanEcliptic t2) =>
        AstroTime.compare AstroTime.defaultContext (t1, t2) = EQUAL
    | (FK5 t1, FK5 t2) =>
        AstroTime.compare AstroTime.defaultContext (t1, t2) = EQUAL
    | (FK4 t1, FK4 t2) =>
        AstroTime.compare AstroTime.defaultContext (t1, t2) = EQUAL
    | _ => false

  fun coordToVec (ctx, {lon, lat, distancePc, ...} : sky_coord) =
    let
      val latR = AstroConst.toRad lat
      val _ =
        if latR < ~halfPi - 1.0e~12 orelse latR > halfPi + 1.0e~12 then
          invalidArg (ctx, "latitude must be in [-pi/2, pi/2]")
        else ()
      val u = AstroConst.sphericalToUnit {lon = lon, lat = AstroConst.rad (clamp (~halfPi, halfPi, latR))}
    in
      case distancePc of
        NONE => (u, NONE)
      | SOME d =>
          let
            val _ = ensureFinite (ctx, "distancePc", d)
            val _ = if d <= 0.0 then invalidArg (ctx, "distancePc must be positive") else ()
          in
            (u, SOME (d * pcToAu))
          end
    end

  fun vecToCoord (frm, u, distAuOpt) : sky_coord =
    let
      val {lon, lat} = AstroConst.unitToSpherical u
    in
      {
        frame = frm,
        lon = lon,
        lat = lat,
        distancePc = Option.map (fn rAu => rAu / pcToAu) distAuOpt
      }
    end

  fun shiftOrigin (ctx, u, distAuOpt, deltaAu) =
    case distAuOpt of
      NONE => (u, NONE)
    | SOME dAu =>
        let
          val v = AstroConst.vecAdd (AstroConst.vecScale (dAu, u), deltaAu)
          val (u', d') = AstroConst.vecUnit v
        in
          if d' <= 0.0 then singularErr (ctx, "coordinate coincides with target origin")
          else (u', SOME d')
        end

  fun itrsToHaDecVec (fctx, ctx, u, distAuOpt) =
    let
      val loc = requireLocation (fctx, ctx)
      val xyzObsAu = AstroConst.vecScale (1.0 / AstroConst.auMeters, geodeticToItrs loc)
      val (uTopo, distTopo) = shiftOrigin (fctx, u, distAuOpt, AstroConst.vecScale (~1.0, xyzObsAu))
      val elong = AstroConst.toRad (#lon loc)
      val uHd0 = AstroConst.mat3Apply (AstroConst.mat3RotZ (AstroConst.rad elong), uTopo)
      val useDiurab =
        case distTopo of
          NONE => true
        | SOME dAu => dAu > 1.0e~4
      val uHd = if useDiurab then applyDiurnalAb (diurabForLoc loc, uHd0) else uHd0
    in
      (uHd, distTopo)
    end

  fun haDecToItrsVec (fctx, ctx, uHd, distTopo) =
    let
      val loc = requireLocation (fctx, ctx)
      val useDiurab =
        case distTopo of
          NONE => true
        | SOME dAu => dAu > 1.0e~4
      val uHd0 = if useDiurab then removeDiurnalAb (diurabForLoc loc, uHd) else uHd
      val elong = AstroConst.toRad (#lon loc)
      val uTopo = AstroConst.mat3Apply (AstroConst.mat3RotZ (AstroConst.rad (~elong)), uHd0)
      val xyzObsAu = AstroConst.vecScale (1.0 / AstroConst.auMeters, geodeticToItrs loc)
    in
      shiftOrigin (fctx, uTopo, distTopo, xyzObsAu)
    end

  fun haDecVecToAltAz (fctx, ctx, uHd, distTopo) =
    let
      val loc = requireLocation (fctx, ctx)
      val _ = validateWeather (fctx, #weather ctx)
      val phi = AstroConst.toRad (#lat loc)
      val sp = Math.sin phi
      val cp = Math.cos phi
      val xa = ~sp * #x uHd + cp * #z uHd
      val ya = #y uHd
      val za = cp * #x uHd + sp * #z uHd
      val r = hypot2 (xa, ya)
      val az =
        if Real.== (r, 0.0) then 0.0
        else AstroConst.toRad (AstroConst.wrap2Pi (AstroConst.rad (Math.atan2 (ya, xa))))
      val altApp = applyRefraction (#weather ctx, AstroConst.rad (Math.atan2 (za, r)))
    in
      {
        frame = AltAz,
        lon = AstroConst.rad az,
        lat = altApp,
        distancePc = Option.map (fn dAu => dAu / pcToAu) distTopo
      }
    end

  fun altAzToHaDecVec (fctx, ctx, coord : sky_coord) =
    let
      val loc = requireLocation (fctx, ctx)
      val _ = validateWeather (fctx, #weather ctx)
      val (_, distAuOpt) = coordToVec (fctx, coord)
      val altUnr = AstroConst.toRad (removeRefraction (#weather ctx, #lat coord))
      val az = AstroConst.toRad (#lon coord)
      val ca = Math.cos altUnr
      val xa = ca * Math.cos az
      val ya = ca * Math.sin az
      val za = Math.sin altUnr
      val phi = AstroConst.toRad (#lat loc)
      val sp = Math.sin phi
      val cp = Math.cos phi
      val uHd = AstroConst.vec3 (~sp * xa + cp * za, ya, cp * xa + sp * za)
    in
      (uHd, distAuOpt)
    end

  (* Fast direct transforms inside connected subtrees before falling back to ICRS hub *)
  fun transform (ctx : obs_context) (targetFrame : frame) (coord : sky_coord) : sky_coord =
    let
      val fctx = "AstroFrame.transform"
      val srcFrame = #frame coord
    in
      if sameFrame (srcFrame, targetFrame) then
        (ignore (coordToVec (fctx, coord)); coord)
      else
        case (srcFrame, targetFrame) of
          (* Direct Galactic <-> Supergalactic *)
          (Galactic, Supergalactic) =>
            let val (u, d) = coordToVec (fctx, coord)
            in vecToCoord (targetFrame, AstroConst.mat3Apply (galacticToSupergalacticMatrix, u), d) end
        | (Supergalactic, Galactic) =>
            let val (u, d) = coordToVec (fctx, coord)
            in vecToCoord (targetFrame, AstroConst.mat3Apply (AstroConst.mat3Transpose galacticToSupergalacticMatrix, u), d) end

          (* Direct HADec <-> AltAz *)
        | (HADec, AltAz) =>
            let
              val (uLonLat, d) = coordToVec (fctx, coord)
              val uHd = AstroConst.vec3 (#x uLonLat, ~(#y uLonLat), #z uLonLat)
            in
              haDecVecToAltAz (fctx, ctx, uHd, d)
            end
        | (AltAz, HADec) =>
            let
              val (uHd, d) = altAzToHaDecVec (fctx, ctx, coord)
              val ha = AstroConst.wrap2Pi (AstroConst.rad (Math.atan2 (~(#y uHd), #x uHd)))
              val dec = AstroConst.rad (Math.atan2 (#z uHd, hypot2 (#x uHd, #y uHd)))
            in
              {frame = HADec, lon = ha, lat = dec, distancePc = Option.map (fn x => x / pcToAu) d}
            end

          (* Direct CIO/terrestrial/topocentric subtree without ICRS aberration roundtrip *)
        | (GCRS, CIRS) =>
            let val (u, d) = coordToVec (fctx, coord)
            in vecToCoord (CIRS, AstroConst.mat3Apply (c2iMatrix ctx, u), d) end
        | (CIRS, GCRS) =>
            let val (u, d) = coordToVec (fctx, coord)
            in vecToCoord (GCRS, AstroConst.mat3Apply (AstroConst.mat3Transpose (c2iMatrix ctx), u), d) end
        | (GCRS, TIRS) =>
            let
              val (u, d) = coordToVec (fctx, coord)
              val era = AstroConst.toRad (AstroTime.earthRotationAngle (#timeCtx ctx) (#time ctx))
              val m = AstroConst.mat3Mul (AstroConst.mat3RotZ (AstroConst.rad era), c2iMatrix ctx)
            in vecToCoord (TIRS, AstroConst.mat3Apply (m, u), d) end
        | (TIRS, GCRS) =>
            let
              val (u, d) = coordToVec (fctx, coord)
              val era = AstroConst.toRad (AstroTime.earthRotationAngle (#timeCtx ctx) (#time ctx))
              val m = AstroConst.mat3Mul (AstroConst.mat3RotZ (AstroConst.rad era), c2iMatrix ctx)
            in vecToCoord (GCRS, AstroConst.mat3Apply (AstroConst.mat3Transpose m, u), d) end
        | (GCRS, ITRS) =>
            let val (u, d) = coordToVec (fctx, coord)
            in vecToCoord (ITRS, AstroConst.mat3Apply (c2tMatrix ctx, u), d) end
        | (ITRS, GCRS) =>
            let val (u, d) = coordToVec (fctx, coord)
            in vecToCoord (GCRS, AstroConst.mat3Apply (AstroConst.mat3Transpose (c2tMatrix ctx), u), d) end
        | (CIRS, TIRS) =>
            let
              val (u, d) = coordToVec (fctx, coord)
              val era = AstroConst.toRad (AstroTime.earthRotationAngle (#timeCtx ctx) (#time ctx))
            in vecToCoord (TIRS, AstroConst.mat3Apply (AstroConst.mat3RotZ (AstroConst.rad era), u), d) end
        | (TIRS, CIRS) =>
            let
              val (u, d) = coordToVec (fctx, coord)
              val era = AstroConst.toRad (AstroTime.earthRotationAngle (#timeCtx ctx) (#time ctx))
            in vecToCoord (CIRS, AstroConst.mat3Apply (AstroConst.mat3RotZ (AstroConst.rad (~era)), u), d) end
        | (CIRS, ITRS) =>
            let
              val (u, d) = coordToVec (fctx, coord)
              val era = AstroConst.toRad (AstroTime.earthRotationAngle (#timeCtx ctx) (#time ctx))
              val m = AstroConst.mat3Mul (tirsToItrsMatrix ctx, AstroConst.mat3RotZ (AstroConst.rad era))
            in vecToCoord (ITRS, AstroConst.mat3Apply (m, u), d) end
        | (ITRS, CIRS) =>
            let
              val (u, d) = coordToVec (fctx, coord)
              val era = AstroConst.toRad (AstroTime.earthRotationAngle (#timeCtx ctx) (#time ctx))
              val m = AstroConst.mat3Mul (tirsToItrsMatrix ctx, AstroConst.mat3RotZ (AstroConst.rad era))
            in vecToCoord (CIRS, AstroConst.mat3Apply (AstroConst.mat3Transpose m, u), d) end
        | (TIRS, ITRS) =>
            let val (u, d) = coordToVec (fctx, coord)
            in vecToCoord (ITRS, AstroConst.mat3Apply (tirsToItrsMatrix ctx, u), d) end
        | (ITRS, TIRS) =>
            let val (u, d) = coordToVec (fctx, coord)
            in vecToCoord (TIRS, AstroConst.mat3Apply (AstroConst.mat3Transpose (tirsToItrsMatrix ctx), u), d) end

        | _ =>
            let
              fun isCioBranch frm =
                case frm of
                  GCRS => true
                | CIRS => true
                | TIRS => true
                | ITRS => true
                | HADec => true
                | AltAz => true
                | _ => false

              fun cioBranchToGcrs (frm, c) =
                case frm of
                  GCRS => coordToVec (fctx, c)
                | CIRS =>
                    let val (u, d) = coordToVec (fctx, c)
                    in (AstroConst.mat3Apply (AstroConst.mat3Transpose (c2iMatrix ctx), u), d) end
                | TIRS =>
                    let
                      val (u, d) = coordToVec (fctx, c)
                      val era = AstroConst.toRad (AstroTime.earthRotationAngle (#timeCtx ctx) (#time ctx))
                      val m = AstroConst.mat3Mul (AstroConst.mat3RotZ (AstroConst.rad era), c2iMatrix ctx)
                    in (AstroConst.mat3Apply (AstroConst.mat3Transpose m, u), d) end
                | ITRS =>
                    let val (u, d) = coordToVec (fctx, c)
                    in (AstroConst.mat3Apply (AstroConst.mat3Transpose (c2tMatrix ctx), u), d) end
                | HADec =>
                    let
                      val (uLonLat, d) = coordToVec (fctx, c)
                      val uHd = AstroConst.vec3 (#x uLonLat, ~(#y uLonLat), #z uLonLat)
                      val (uItrs, dItrs) = haDecToItrsVec (fctx, ctx, uHd, d)
                    in (AstroConst.mat3Apply (AstroConst.mat3Transpose (c2tMatrix ctx), uItrs), dItrs) end
                | AltAz =>
                    let
                      val (uHd, dHd) = altAzToHaDecVec (fctx, ctx, c)
                      val (uItrs, dItrs) = haDecToItrsVec (fctx, ctx, uHd, dHd)
                    in (AstroConst.mat3Apply (AstroConst.mat3Transpose (c2tMatrix ctx), uItrs), dItrs) end
                | _ => invalidArg (fctx, "unexpected frame in cioBranchToGcrs")

              fun gcrsToCioBranch (uGcrs, dGcrs, dst) =
                case dst of
                  GCRS => vecToCoord (GCRS, uGcrs, dGcrs)
                | CIRS => vecToCoord (CIRS, AstroConst.mat3Apply (c2iMatrix ctx, uGcrs), dGcrs)
                | TIRS =>
                    let
                      val era = AstroConst.toRad (AstroTime.earthRotationAngle (#timeCtx ctx) (#time ctx))
                      val m = AstroConst.mat3Mul (AstroConst.mat3RotZ (AstroConst.rad era), c2iMatrix ctx)
                    in vecToCoord (TIRS, AstroConst.mat3Apply (m, uGcrs), dGcrs) end
                | ITRS => vecToCoord (ITRS, AstroConst.mat3Apply (c2tMatrix ctx, uGcrs), dGcrs)
                | HADec =>
                    let
                      val uItrs = AstroConst.mat3Apply (c2tMatrix ctx, uGcrs)
                      val (uHd, dHd) = itrsToHaDecVec (fctx, ctx, uItrs, dGcrs)
                      val ha = AstroConst.wrap2Pi (AstroConst.rad (Math.atan2 (~(#y uHd), #x uHd)))
                      val dec = AstroConst.rad (Math.atan2 (#z uHd, hypot2 (#x uHd, #y uHd)))
                    in
                      {frame = HADec, lon = ha, lat = dec, distancePc = Option.map (fn x => x / pcToAu) dHd}
                    end
                | AltAz =>
                    let
                      val uItrs = AstroConst.mat3Apply (c2tMatrix ctx, uGcrs)
                      val (uHd, dHd) = itrsToHaDecVec (fctx, ctx, uItrs, dGcrs)
                    in haDecVecToAltAz (fctx, ctx, uHd, dHd) end
                | _ => invalidArg (fctx, "unexpected frame in gcrsToCioBranch")
            in
              if isCioBranch srcFrame andalso isCioBranch targetFrame then
                let val (uGcrs, dGcrs) = cioBranchToGcrs (srcFrame, coord)
                in gcrsToCioBranch (uGcrs, dGcrs, targetFrame) end
              else
                let
                  (* Hub through ICRS *)
                  fun toIcrsVec () =
                    case srcFrame of
                      ICRS => coordToVec (fctx, coord)
                    | Galactic =>
                        let val (u, d) = coordToVec (fctx, coord)
                        in (AstroConst.mat3Apply (AstroConst.mat3Transpose icrsToGalacticMatrix, u), d) end
                    | Supergalactic =>
                        let
                          val (u, d) = coordToVec (fctx, coord)
                          val m = AstroConst.mat3Mul (galacticToSupergalacticMatrix, icrsToGalacticMatrix)
                        in (AstroConst.mat3Apply (AstroConst.mat3Transpose m, u), d) end
                    | BarycentricMeanEcliptic ep =>
                        let
                          val (u, d) = coordToVec (fctx, coord)
                          val m = ecm06Mat (#timeCtx ctx, ep)
                        in (AstroConst.mat3Apply (AstroConst.mat3Transpose m, u), d) end
                    | HeliocentricMeanEcliptic ep =>
                        let
                          val (u, d) = coordToVec (fctx, coord)
                          val m = ecm06Mat (#timeCtx ctx, ep)
                          val uIcrs = AstroConst.mat3Apply (AstroConst.mat3Transpose m, u)
                        in
                          case d of
                            NONE => (uIcrs, NONE)
                          | SOME _ =>
                              let
                                val (tdb1, tdb2) = toTdbPair (#timeCtx ctx, #time ctx)
                                val {heliocentric, barycentric} = epv00TdbPair (tdb1, tdb2)
                                val sunBary = AstroConst.vecSub (#pos barycentric, #pos heliocentric)
                              in
                                shiftOrigin (fctx, uIcrs, d, sunBary)
                              end
                        end
                    | GeocentricMeanEcliptic ep =>
                        let
                          val (u, d) = coordToVec (fctx, coord)
                          val m = ecm06Mat (#timeCtx ctx, ep)
                          val uIcrs = AstroConst.mat3Apply (AstroConst.mat3Transpose m, u)
                        in
                          case d of
                            NONE => (uIcrs, NONE)
                          | SOME _ =>
                              let
                                val (tdb1, tdb2) = toTdbPair (#timeCtx ctx, #time ctx)
                                val {barycentric, ...} = epv00TdbPair (tdb1, tdb2)
                              in
                                shiftOrigin (fctx, uIcrs, d, #pos barycentric)
                              end
                        end
                    | GeocentricTrueEcliptic ep =>
                        let
                          val (u, d) = coordToVec (fctx, coord)
                          val m = trueEclMat (#nutation ctx, #timeCtx ctx, ep)
                          val uIcrs = AstroConst.mat3Apply (AstroConst.mat3Transpose m, u)
                        in
                          case d of
                            NONE => (uIcrs, NONE)
                          | SOME _ =>
                              let
                                val (tdb1, tdb2) = toTdbPair (#timeCtx ctx, #time ctx)
                                val {barycentric, ...} = epv00TdbPair (tdb1, tdb2)
                              in
                                shiftOrigin (fctx, uIcrs, d, #pos barycentric)
                              end
                        end
                    | FK5 ep =>
                        let
                          val (u, d) = coordToVec (fctx, coord)
                          val pMat = fk5PrecMat (#timeCtx ctx, ep)
                          val uFk5J2000 = AstroConst.mat3Apply (AstroConst.mat3Transpose pMat, u)
                          val uIcrs = AstroConst.mat3Apply (AstroConst.mat3Transpose fk5HipMat, uFk5J2000)
                        in
                          (uIcrs, d)
                        end
                    | FK4 ep =>
                        let
                          val (u, d) = coordToVec (fctx, coord)
                          val pMat = fk4PrecMat (#timeCtx ctx, ep)
                          val uB1950 = AstroConst.mat3Apply (AstroConst.mat3Transpose pMat, u)
                          val uNoE = removeFk4Eterms uB1950
                          val uFk5J2000 = AstroConst.mat3Apply (fk4ToFk5Mat, uNoE)
                          val uIcrs = AstroConst.mat3Apply (AstroConst.mat3Transpose fk5HipMat, uFk5J2000)
                        in
                          (uIcrs, d)
                        end
                    | _ =>
                        let
                          val (uGcrs, dGcrs) = cioBranchToGcrs (srcFrame, coord)
                          val ap = astromParams ctx
                          val uNat = abInverse (uGcrs, #v ap, #em ap, #bm1 ap)
                          val uGeo = ldSunInverse (uNat, #eh ap, #em ap)
                        in
                          shiftOrigin (fctx, uGeo, dGcrs, #pb ap)
                        end

                  val (uIcrs, dIcrs) = toIcrsVec ()

                  fun fromIcrsVec () =
                    case targetFrame of
                      ICRS => vecToCoord (ICRS, uIcrs, dIcrs)
                    | Galactic =>
                        vecToCoord (Galactic, AstroConst.mat3Apply (icrsToGalacticMatrix, uIcrs), dIcrs)
                    | Supergalactic =>
                        let val m = AstroConst.mat3Mul (galacticToSupergalacticMatrix, icrsToGalacticMatrix)
                        in vecToCoord (Supergalactic, AstroConst.mat3Apply (m, uIcrs), dIcrs) end
                    | BarycentricMeanEcliptic ep =>
                        vecToCoord (targetFrame, AstroConst.mat3Apply (ecm06Mat (#timeCtx ctx, ep), uIcrs), dIcrs)
                    | HeliocentricMeanEcliptic ep =>
                        let
                          val (uHelio, dHelio) =
                            case dIcrs of
                              NONE => (uIcrs, NONE)
                            | SOME _ =>
                                let
                                  val (tdb1, tdb2) = toTdbPair (#timeCtx ctx, #time ctx)
                                  val {heliocentric, barycentric} = epv00TdbPair (tdb1, tdb2)
                                  val sunBary = AstroConst.vecSub (#pos barycentric, #pos heliocentric)
                                in
                                  shiftOrigin (fctx, uIcrs, dIcrs, AstroConst.vecScale (~1.0, sunBary))
                                end
                        in
                          vecToCoord (targetFrame, AstroConst.mat3Apply (ecm06Mat (#timeCtx ctx, ep), uHelio), dHelio)
                        end
                    | GeocentricMeanEcliptic ep =>
                        let
                          val (uGeo, dGeo) =
                            case dIcrs of
                              NONE => (uIcrs, NONE)
                            | SOME _ =>
                                let
                                  val (tdb1, tdb2) = toTdbPair (#timeCtx ctx, #time ctx)
                                  val {barycentric, ...} = epv00TdbPair (tdb1, tdb2)
                                in
                                  shiftOrigin (fctx, uIcrs, dIcrs, AstroConst.vecScale (~1.0, #pos barycentric))
                                end
                        in
                          vecToCoord (targetFrame, AstroConst.mat3Apply (ecm06Mat (#timeCtx ctx, ep), uGeo), dGeo)
                        end
                    | GeocentricTrueEcliptic ep =>
                        let
                          val (uGeo, dGeo) =
                            case dIcrs of
                              NONE => (uIcrs, NONE)
                            | SOME _ =>
                                let
                                  val (tdb1, tdb2) = toTdbPair (#timeCtx ctx, #time ctx)
                                  val {barycentric, ...} = epv00TdbPair (tdb1, tdb2)
                                in
                                  shiftOrigin (fctx, uIcrs, dIcrs, AstroConst.vecScale (~1.0, #pos barycentric))
                                end
                        in
                          vecToCoord (targetFrame, AstroConst.mat3Apply (trueEclMat (#nutation ctx, #timeCtx ctx, ep), uGeo), dGeo)
                        end
                    | FK5 ep =>
                        let
                          val uFk5J2000 = AstroConst.mat3Apply (fk5HipMat, uIcrs)
                          val pMat = fk5PrecMat (#timeCtx ctx, ep)
                        in
                          vecToCoord (targetFrame, AstroConst.mat3Apply (pMat, uFk5J2000), dIcrs)
                        end
                    | FK4 ep =>
                        let
                          val uFk5J2000 = AstroConst.mat3Apply (fk5HipMat, uIcrs)
                          val uNoE = AstroConst.mat3Apply (fk5ToFk4Mat, uFk5J2000)
                          val uB1950 = addFk4Eterms uNoE
                          val pMat = fk4PrecMat (#timeCtx ctx, ep)
                        in
                          vecToCoord (targetFrame, AstroConst.mat3Apply (pMat, uB1950), dIcrs)
                        end
                    | _ =>
                        let
                          val ap = astromParams ctx
                          val (uGeo, dGeo) = shiftOrigin (fctx, uIcrs, dIcrs, AstroConst.vecScale (~1.0, #pb ap))
                          val uNat = ldSun (uGeo, #eh ap, #em ap)
                          val uGcrs = ab (uNat, #v ap, #em ap, #bm1 ap)
                        in
                          gcrsToCioBranch (uGcrs, dGeo, targetFrame)
                        end
                in
                  fromIcrsVec ()
                end
            end
    end

  fun icrsDeg (raDeg, decDeg) =
    let
      val ctx = "AstroFrame.icrsDeg"
      val _ = ensureFinite (ctx, "raDeg", raDeg)
      val _ = ensureFinite (ctx, "decDeg", decDeg)
      val _ =
        if decDeg < ~90.0 orelse decDeg > 90.0 then
          invalidArg (ctx, "decDeg must be in [-90, 90]")
        else ()
    in
      {
        frame = ICRS,
        lon = AstroConst.wrap2Pi (AstroConst.deg raDeg),
        lat = AstroConst.deg decDeg,
        distancePc = NONE
      }
    end

  (* ---- Vincenty Spherical Geometry ---- *)

  fun separation (a : sky_coord, b : sky_coord) : AstroConst.angle =
    let
      val ctx = "AstroFrame.separation"
      val _ =
        if sameFrame (#frame a, #frame b) then ()
        else invalidArg (ctx, "coordinates must have matching frames")
      val lon1 = AstroConst.toRad (#lon a)
      val lat1 = AstroConst.toRad (#lat a)
      val lon2 = AstroConst.toRad (#lon b)
      val lat2 = AstroConst.toRad (#lat b)
      val dlon = lon2 - lon1
      val sl1 = Math.sin lat1
      val cl1 = Math.cos lat1
      val sl2 = Math.sin lat2
      val cl2 = Math.cos lat2
      val sdl = Math.sin dlon
      val cdl = Math.cos dlon
      val y = hypot2 (cl2 * sdl, cl1 * sl2 - sl1 * cl2 * cdl)
      val x = sl1 * sl2 + cl1 * cl2 * cdl
    in
      AstroConst.rad (Math.atan2 (y, x))
    end

  fun positionAngle (fromCoord : sky_coord, toCoord : sky_coord) : AstroConst.angle =
    let
      val ctx = "AstroFrame.positionAngle"
      val _ =
        if sameFrame (#frame fromCoord, #frame toCoord) then ()
        else invalidArg (ctx, "coordinates must have matching frames")
      val lon1 = AstroConst.toRad (#lon fromCoord)
      val lat1 = AstroConst.toRad (#lat fromCoord)
      val lon2 = AstroConst.toRad (#lon toCoord)
      val lat2 = AstroConst.toRad (#lat toCoord)
      val dlon = lon2 - lon1
      val y = Math.cos lat2 * Math.sin dlon
      val x = Math.cos lat1 * Math.sin lat2 - Math.sin lat1 * Math.cos lat2 * Math.cos dlon
    in
      if Real.== (x, 0.0) andalso Real.== (y, 0.0) then AstroConst.rad 0.0
      else AstroConst.wrap2Pi (AstroConst.rad (Math.atan2 (y, x)))
    end

  fun offsetBy {origin : sky_coord, posAngle : AstroConst.angle, separation : AstroConst.angle} : sky_coord =
    let
      val lon1 = AstroConst.toRad (#lon origin)
      val lat1 = AstroConst.toRad (#lat origin)
      val pa = AstroConst.toRad posAngle
      val sep = AstroConst.toRad separation
      val sLat1 = Math.sin lat1
      val cLat1 = Math.cos lat1
      val sSep = Math.sin sep
      val cSep = Math.cos sep
      val sPa = Math.sin pa
      val cPa = Math.cos pa
      val sLat2 = sLat1 * cSep + cLat1 * sSep * cPa
      val x = cLat1 * cSep - sLat1 * sSep * cPa
      val y = sSep * sPa
      val lon2 = AstroConst.wrap2Pi (AstroConst.rad (lon1 + Math.atan2 (y, x)))
      val lat2 = AstroConst.rad (Math.atan2 (sLat2, hypot2 (x, y)))
    in
      {
        frame = #frame origin,
        lon = lon2,
        lat = lat2,
        distancePc = #distancePc origin
      }
    end
end
