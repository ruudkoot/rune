(* Two-body Keplerian/equinoctial orbital mechanics, universal-variable
   propagation, Gooding/Izzo Lambert solver, Minor Planet Center (MPC) orbit
   parsers, NORAD TLE / CCSDS OMM codecs, and Vallado SGP4/SDP4 Earth satellite
   propagation.

   Implements: ASTRO_ORBIT *)
structure AstroOrbit :> ASTRO_ORBIT =
struct
  (* ---- Types ---- *)

  type kepler_elements = {
    muKm3S2 : real,
    epoch : AstroTime.t,
    periapsisKm : real,
    eccentricity : real,
    inclination : AstroConst.angle,
    raan : AstroConst.angle,
    argPeriapsis : AstroConst.angle,
    trueAnomaly : AstroConst.angle
  }

  type equinoctial_elements = {
    muKm3S2 : real,
    epoch : AstroTime.t,
    semiLatusKm : real,
    f : real,
    g : real,
    h : real,
    k : real,
    trueLongitude : AstroConst.angle
  }

  type state = {
    posKm : AstroConst.vec3,
    velKmS : AstroConst.vec3
  }

  type mpc_orbit = {
    designation : string,
    elements : kepler_elements,
    absMagH : real option,
    slopeG : real option
  }

  datatype sgp4_gravity = Sgp4Wgs72 | Sgp4Wgs84

  type gp_elements = {
    objectName : string option,
    noradId : int,
    classification : char,
    intlDesignator : string,
    epoch : AstroTime.t,
    meanMotionDot : real,
    meanMotionDdot : real,
    bstar : real,
    ephemerisType : int,
    elementSetNo : int,
    inclinationDeg : real,
    raanDeg : real,
    eccentricity : real,
    argPeriapsisDeg : real,
    meanAnomalyDeg : real,
    meanMotionRevDay : real,
    revAtEpoch : int
  }

  type sgp4_sat = {
    grav : sgp4_gravity,
    mu : real,
    radiusearthkm : real,
    xke : real,
    tumin : real,
    j2 : real,
    j3 : real,
    j4 : real,
    j3oj2 : real,
    epoch : AstroTime.t,
    jdsatepoch1 : real,
    jdsatepoch2 : real,
    method : char,
    isimp : int,
    noUnkozai : real,
    ecco : real,
    inclo : real,
    nodeo : real,
    argpo : real,
    mo : real,
    bstar : real,
    ndot : real,
    nddot : real,
    aycof : real,
    con41 : real,
    cc1 : real,
    cc4 : real,
    cc5 : real,
    d2 : real,
    d3 : real,
    d4 : real,
    delmo : real,
    eta : real,
    argpdot : real,
    omgcof : real,
    sinmao : real,
    t2cof : real,
    t3cof : real,
    t4cof : real,
    t5cof : real,
    x1mth2 : real,
    x7thm1 : real,
    mdot : real,
    nodedot : real,
    xlcof : real,
    xmcof : real,
    nodecf : real,
    gsto : real,
    (* Deep-space SDP4 fields *)
    irez : int,
    d2201 : real, d2211 : real, d3210 : real, d3222 : real,
    d4410 : real, d4422 : real, d5220 : real, d5232 : real,
    d5421 : real, d5433 : real,
    dedt : real, didt : real, dmdt : real,
    dnodt : real, domdt : real,
    del1 : real, del2 : real, del3 : real,
    e3 : real, ee2 : real,
    peo : real, pgho : real, pho : real, pinco : real, plo : real,
    se2 : real, se3 : real,
    sgh2 : real, sgh3 : real, sgh4 : real,
    sh2 : real, sh3 : real,
    si2 : real, si3 : real,
    sl2 : real, sl3 : real, sl4 : real,
    xfact : real,
    xgh2 : real, xgh3 : real, xgh4 : real,
    xh2 : real, xh3 : real,
    xi2 : real, xi3 : real,
    xl2 : real, xl3 : real, xl4 : real,
    xlamo : real, xli : real, xni : real,
    zmol : real, zmos : real
  }

  type sat_pass = {
    aosTime : AstroTime.t,
    tcaTime : AstroTime.t,
    losTime : AstroTime.t,
    maxElevation : AstroConst.angle,
    aosAzimuth : AstroConst.angle,
    losAzimuth : AstroConst.angle
  }

  (* ---- Constants & Error Helpers ---- *)

  val pi = AstroConst.pi
  val halfPi = 0.5 * pi
  val twoPi = AstroConst.twoPi
  val degToRad = AstroConst.degToRad
  val radToDeg = AstroConst.radToDeg
  val auKm = AstroConst.auMeters / 1000.0
  val muSunKm3S2 = AstroConst.gmSun * 1.0e~9

  fun fail (code, ctx, msg) =
    raise AstroError.AstroError {code = code, context = ctx, message = msg}

  fun invalidArg (ctx, msg) = fail (AstroError.InvalidArgument, ctx, msg)
  fun outOfRange (ctx, msg) = fail (AstroError.OutOfRange, ctx, msg)
  fun singularErr (ctx, msg) = fail (AstroError.SingularTransform, ctx, msg)
  fun convErr (ctx, msg) = fail (AstroError.ConvergenceFailure, ctx, msg)
  fun formatErr (ctx, msg) = fail (AstroError.FormatError, ctx, msg)
  fun checksumErr (ctx, msg) = fail (AstroError.ChecksumMismatch, ctx, msg)
  fun missingErr (ctx, msg) = fail (AstroError.MissingData, ctx, msg)

  fun ensureFinite (ctx, name, r) =
    if Real.isFinite r then r
    else invalidArg (ctx, name ^ " must be finite")

  fun ensurePositive (ctx, name, r) =
    let
      val _ = ensureFinite (ctx, name, r)
    in
      if r > 0.0 then r
      else invalidArg (ctx, name ^ " must be positive")
    end

  fun ensureNonNeg (ctx, name, r) =
    let
      val _ = ensureFinite (ctx, name, r)
    in
      if r >= 0.0 then r
      else invalidArg (ctx, name ^ " must be non-negative")
    end

  fun ensureVecFinite (ctx, name, v : AstroConst.vec3) =
    (ignore (ensureFinite (ctx, name ^ ".x", #x v));
     ignore (ensureFinite (ctx, name ^ ".y", #y v));
     ignore (ensureFinite (ctx, name ^ ".z", #z v));
     v)

  fun clamp (lo : real, hi : real, x : real) : real =
    if x < lo then lo else if x > hi then hi else x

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

  fun wrapTrueAnomalyRad r =
    let
      val w = Real.rem (r, twoPi)
      val w1 = if w <= ~pi then w + twoPi else if w > pi then w - twoPi else w
    in
      if w1 <= ~pi then w1 + twoPi else if w1 > pi then w1 - twoPi else w1
    end

  fun wrap0To2Pi r =
    let
      val w = Real.rem (r, twoPi)
      val w1 = if w < 0.0 then w + twoPi else w
    in
      if w1 >= twoPi orelse Real.== (w1, 0.0) then 0.0 else w1
    end

  fun asinh x =
    let
      val ax = Real.abs x
    in
      if ax < 1.0e~4 then
        let val x2 = x * x
        in x * (1.0 - x2 / 6.0 + 3.0 * x2 * x2 / 40.0) end
      else
        let
          val r = if ax > 1.0e150 then Math.ln (2.0 * ax) else Math.ln (ax + hypot2 (ax, 1.0))
        in
          if x < 0.0 then ~r else r
        end
    end

  fun acosh x =
    if x < 1.0 then 0.0
    else if x < 1.0 + 1.0e~6 then
      let val d = x - 1.0
      in Math.sqrt (2.0 * d) * (1.0 - d / 12.0 + 3.0 * d * d / 160.0) end
    else if x > 1.0e150 then Math.ln (2.0 * x)
    else Math.ln (x + Math.sqrt ((x - 1.0) * (x + 1.0)))

  (* ---- Kepler Solvers ---- *)

  fun solveKeplerElliptic (meanAnomalyRad, ecc) =
    let
      val ctx = "AstroOrbit.solveKeplerElliptic"
      val m = ensureFinite (ctx, "meanAnomalyRad", meanAnomalyRad)
      val e = ensureNonNeg (ctx, "ecc", ecc)
      val _ = if e >= 1.0 then invalidArg (ctx, "ecc must be < 1.0 for elliptic orbit") else ()
    in
      if Real.== (e, 0.0) then m
      else
        let
          (* Reduce M to [-pi, pi] while tracking 2*pi*k offset *)
          val k = Real.realRound (m / twoPi)
          val mRed = m - k * twoPi
          val mRed' =
            if mRed > pi then mRed - twoPi
            else if mRed < ~pi then mRed + twoPi
            else mRed
          val kShift = m - mRed'
          (* Bracket [lo, hi] in [-pi, pi]: f(E) = E - e*sin(E) - mRed' is strictly increasing *)
          val lo0 = Real.max (~pi, mRed' - e - 1.0e~12)
          val hi0 = Real.min (pi, mRed' + e + 1.0e~12)
          (* Initial guess: good starter for all 0 <= e < 1 *)
          val eInit0 =
            if e < 0.8 then
              mRed' + e * Math.sin mRed' + 0.5 * e * e * Math.sin (2.0 * mRed')
            else if Real.abs mRed' < 0.25 then
              (* Near-parabolic cubic starter *)
              let
                val s = 6.0 * mRed'
                val u = Math.pow (0.5 * (Real.abs s + Math.sqrt (s * s + 8.0 * (1.0 - e) * (1.0 - e) * (1.0 - e))), 1.0 / 3.0)
              in
                if mRed' >= 0.0 then clamp (lo0, hi0, u) else clamp (lo0, hi0, ~u)
              end
            else
              mRed' + (if mRed' >= 0.0 then 0.85 * e else ~0.85 * e)
          val eInit = clamp (lo0, hi0, eInit0)
          fun iter (n, lo, hi, x) =
            if n <= 0 then
              if Real.abs (hi - lo) <= 1.0e~12 then 0.5 * (lo + hi)
              else convErr (ctx, "elliptic Kepler iteration failed to converge")
            else
              let
                val sx = Math.sin x
                val cx = Math.cos x
                val f = (x - e * sx) - mRed'
                val fp = 1.0 - e * cx
                val fpp = e * sx
              in
                if Real.abs f <= 1.0e~15 andalso Real.abs (f / fp) <= 1.0e~14 then x
                else
                  let
                    val (lo', hi') = if f < 0.0 then (x, hi) else (lo, x)
                    (* Laguerre-Conway step (n = 5) with Halley/Newton fallback *)
                    val disc = 16.0 * fp * fp - 20.0 * f * fpp
                    val dx =
                      if disc >= 0.0 then
                        let
                          val sgn = if fp >= 0.0 then 1.0 else ~1.0
                          val den = fp + sgn * Math.sqrt disc
                        in
                          if Real.abs den > 1.0e~18 then ~5.0 * f / den
                          else ~f / fp
                        end
                      else ~f / fp
                    val xCand = x + dx
                    val xNext =
                      if xCand > lo' andalso xCand < hi' then xCand
                      else 0.5 * (lo' + hi')
                  in
                    if Real.abs (xNext - x) <= 1.0e~15 * (1.0 + Real.abs x) then xNext
                    else iter (n - 1, lo', hi', xNext)
                  end
              end
          val eRed = iter (64, lo0, hi0, eInit)
        in
          eRed + kShift
        end
    end

  fun solveKeplerHyperbolic (meanAnomalyRad, ecc) =
    let
      val ctx = "AstroOrbit.solveKeplerHyperbolic"
      val m = ensureFinite (ctx, "meanAnomalyRad", meanAnomalyRad)
      val e = ensureFinite (ctx, "ecc", ecc)
      val _ = if e <= 1.0 then invalidArg (ctx, "ecc must be > 1.0 for hyperbolic orbit") else ()
    in
      if Real.== (m, 0.0) then 0.0
      else
        let
          val absM = Real.abs m
          val sgnM = if m < 0.0 then ~1.0 else 1.0
          (* Evaluate f(H) = e*sinh(H) - H - absM accurately even for small H and e -> 1+ *)
          fun evalF h =
            let
              val sh = Math.sinh h
              val ch = Math.cosh h
              val f =
                if Real.abs h < 1.0e~3 then
                  let
                    val h2 = h * h
                    val shMinusH = h * h2 * (1.0 / 6.0 + h2 * (1.0 / 120.0 + h2 / 5040.0))
                  in
                    (e - 1.0) * h + e * shMinusH - absM
                  end
                else
                  e * sh - h - absM
              val fp = e * ch - 1.0
              val fpp = e * sh
            in
              (f, fp, fpp)
            end
          val hGuess0 =
            if absM < 1.0e~6 andalso e - 1.0 > 1.0e~6 then
              absM / (e - 1.0)
            else if e < 1.6 then
              if absM < 0.5 then Math.pow (6.0 * absM / e, 1.0 / 3.0)
              else asinh (absM / e)
            else
              asinh (absM / e)
          fun expandHi (hi, k) =
            if k <= 0 then convErr (ctx, "failed to bracket hyperbolic anomaly")
            else
              let val (f, _, _) = evalF hi in
                if f >= 0.0 then hi
                else expandHi (Real.max (hi * 2.0, hi + 1.0), k - 1)
              end
          val hi0 = expandHi (Real.max (1.0, hGuess0 + 0.5), 40)
          val lo0 = 0.0
          val hInit = clamp (lo0, hi0, hGuess0)
          fun iter (n, lo, hi, x) =
            if n <= 0 then
              if Real.abs (hi - lo) <= 1.0e~12 * (1.0 + Real.abs x) then 0.5 * (lo + hi)
              else convErr (ctx, "hyperbolic Kepler iteration failed to converge")
            else
              let
                val (f, fp, fpp) = evalF x
              in
                if Real.abs f <= 1.0e~15 * (1.0 + absM) andalso Real.abs (f / fp) <= 1.0e~14 * (1.0 + Real.abs x) then x
                else
                  let
                    val (lo', hi') = if f < 0.0 then (x, hi) else (lo, x)
                    val disc = 16.0 * fp * fp - 20.0 * f * fpp
                    val dx =
                      if disc >= 0.0 then
                        let
                          val sgn = if fp >= 0.0 then 1.0 else ~1.0
                          val den = fp + sgn * Math.sqrt disc
                        in
                          if Real.abs den > 1.0e~18 then ~5.0 * f / den
                          else ~f / fp
                        end
                      else ~f / fp
                    val xCand = x + dx
                    val xNext =
                      if xCand > lo' andalso xCand < hi' then xCand
                      else 0.5 * (lo' + hi')
                  in
                    if Real.abs (xNext - x) <= 1.0e~15 * (1.0 + Real.abs x) then xNext
                    else iter (n - 1, lo', hi', xNext)
                  end
              end
          val hPos = iter (80, lo0, hi0, hInit)
        in
          sgnM * hPos
        end
    end

  (* ---- Classical <-> Cartesian <-> Equinoctial ---- *)

  fun keplerToState (el : kepler_elements) : state =
    let
      val ctx = "AstroOrbit.keplerToState"
      val mu = ensurePositive (ctx, "muKm3S2", #muKm3S2 el)
      val q = ensurePositive (ctx, "periapsisKm", #periapsisKm el)
      val e = ensureNonNeg (ctx, "eccentricity", #eccentricity el)
      val inc = AstroConst.toRad (#inclination el)
      val raan = AstroConst.toRad (#raan el)
      val argp = AstroConst.toRad (#argPeriapsis el)
      val nu = AstroConst.toRad (#trueAnomaly el)
      val p = q * (1.0 + e)
      val cosNu = Math.cos nu
      val sinNu = Math.sin nu
      val denom = 1.0 + e * cosNu
      val _ =
        if denom <= 1.0e~14 then
          outOfRange (ctx, "true anomaly is at or beyond hyperbolic asymptote")
        else ()
      val r = p / denom
      val rxPqw = r * cosNu
      val ryPqw = r * sinNu
      val fac = Math.sqrt (mu / p)
      val vxPqw = ~fac * sinNu
      val vyPqw = fac * (e + cosNu)

      val cOm = Math.cos raan
      val sOm = Math.sin raan
      val cw = Math.cos argp
      val sw = Math.sin argp
      val ci = Math.cos inc
      val si = Math.sin inc

      val px = cOm * cw - sOm * sw * ci
      val py = sOm * cw + cOm * sw * ci
      val pz = sw * si

      val qx = ~cOm * sw - sOm * cw * ci
      val qy = ~sOm * sw + cOm * cw * ci
      val qz = cw * si
    in
      {
        posKm = AstroConst.vec3 (rxPqw * px + ryPqw * qx, rxPqw * py + ryPqw * qy, rxPqw * pz + ryPqw * qz),
        velKmS = AstroConst.vec3 (vxPqw * px + vyPqw * qx, vxPqw * py + vyPqw * qy, vxPqw * pz + vyPqw * qz)
      }
    end

  fun stateToKepler {muKm3S2, epoch, state = st} : kepler_elements =
    let
      val ctx = "AstroOrbit.stateToKepler"
      val mu = ensurePositive (ctx, "muKm3S2", muKm3S2)
      val rVec = ensureVecFinite (ctx, "posKm", #posKm st)
      val vVec = ensureVecFinite (ctx, "velKmS", #velKmS st)
      val rMag = AstroConst.vecNorm rVec
      val _ = if rMag <= 0.0 then singularErr (ctx, "zero position vector") else ()
      val hVec = AstroConst.vecCross (rVec, vVec)
      val hMag = AstroConst.vecNorm hVec
      val vSq = AstroConst.vecDot (vVec, vVec)
      val _ =
        if hMag <= 1.0e~12 * rMag * Math.sqrt (mu / rMag + vSq) then
          singularErr (ctx, "degenerate rectilinear orbit (zero angular momentum)")
        else ()
      val rDotV = AstroConst.vecDot (rVec, vVec)
      val eVec = AstroConst.vecScale (1.0 / mu,
        AstroConst.vecSub (
          AstroConst.vecScale (vSq - mu / rMag, rVec),
          AstroConst.vecScale (rDotV, vVec)))
      val e = AstroConst.vecNorm eVec
      val p = (hMag * hMag) / mu
      val q = p / (1.0 + e)

      val nMag = hypot2 (#x hVec, #y hVec)
      val incRad = Math.atan2 (nMag, #z hVec)
      val hUnit = AstroConst.vecScale (1.0 / hMag, hVec)

      val isEquatorial = nMag <= 1.0e~12 * hMag
      val isCircular = e <= 1.0e~12

      val raanRad =
        if isEquatorial then 0.0
        else wrap0To2Pi (Math.atan2 (#x hVec, ~(#y hVec)))

      val argpRad =
        if isCircular then 0.0
        else if isEquatorial then
          if #z hVec >= 0.0 then wrap0To2Pi (Math.atan2 (#y eVec, #x eVec))
          else wrap0To2Pi (Math.atan2 (~(#y eVec), #x eVec))
        else
          let
            val nUnit = AstroConst.vec3 (~(#y hVec) / nMag, #x hVec / nMag, 0.0)
            val mUnit = AstroConst.vecCross (hUnit, nUnit)
          in
            wrap0To2Pi (Math.atan2 (AstroConst.vecDot (eVec, mUnit), AstroConst.vecDot (eVec, nUnit)))
          end

      val nuRad =
        if isCircular then
          if isEquatorial then
            if #z hVec >= 0.0 then wrapTrueAnomalyRad (Math.atan2 (#y rVec, #x rVec))
            else wrapTrueAnomalyRad (Math.atan2 (~(#y rVec), #x rVec))
          else
            let
              val nUnit = AstroConst.vec3 (~(#y hVec) / nMag, #x hVec / nMag, 0.0)
              val mUnit = AstroConst.vecCross (hUnit, nUnit)
            in
              wrapTrueAnomalyRad (Math.atan2 (AstroConst.vecDot (rVec, mUnit), AstroConst.vecDot (rVec, nUnit)))
            end
        else
          let
            val sinTerm = AstroConst.vecDot (hUnit, AstroConst.vecCross (eVec, rVec))
            val cosTerm = AstroConst.vecDot (eVec, rVec)
          in
            wrapTrueAnomalyRad (Math.atan2 (sinTerm, cosTerm))
          end
    in
      {
        muKm3S2 = mu,
        epoch = epoch,
        periapsisKm = q,
        eccentricity = e,
        inclination = AstroConst.rad incRad,
        raan = AstroConst.rad raanRad,
        argPeriapsis = AstroConst.rad argpRad,
        trueAnomaly = AstroConst.rad nuRad
      }
    end

  fun keplerToEquinoctial (el : kepler_elements) : equinoctial_elements =
    let
      val ctx = "AstroOrbit.keplerToEquinoctial"
      val mu = ensurePositive (ctx, "muKm3S2", #muKm3S2 el)
      val q = ensurePositive (ctx, "periapsisKm", #periapsisKm el)
      val e = ensureNonNeg (ctx, "eccentricity", #eccentricity el)
      val inc = AstroConst.toRad (#inclination el)
      val _ =
        if inc < ~1.0e~12 orelse inc > pi + 1.0e~12 then
          invalidArg (ctx, "inclination must be in [0, pi]")
        else ()
      val cosHalf = Math.cos (0.5 * clamp (0.0, pi, inc))
      val _ =
        if Real.abs cosHalf < 1.0e~12 then
          singularErr (ctx, "equinoctial elements are singular at inclination = pi")
        else ()
      val tanHalf = Math.sin (0.5 * clamp (0.0, pi, inc)) / cosHalf
      val raan = AstroConst.toRad (#raan el)
      val argp = AstroConst.toRad (#argPeriapsis el)
      val nu = AstroConst.toRad (#trueAnomaly el)
      val p = q * (1.0 + e)
      val pom = raan + argp
    in
      {
        muKm3S2 = mu,
        epoch = #epoch el,
        semiLatusKm = p,
        f = e * Math.cos pom,
        g = e * Math.sin pom,
        h = tanHalf * Math.cos raan,
        k = tanHalf * Math.sin raan,
        trueLongitude = AstroConst.rad (wrap0To2Pi (pom + nu))
      }
    end

  fun equinoctialToKepler (eq : equinoctial_elements) : kepler_elements =
    let
      val ctx = "AstroOrbit.equinoctialToKepler"
      val mu = ensurePositive (ctx, "muKm3S2", #muKm3S2 eq)
      val p = ensurePositive (ctx, "semiLatusKm", #semiLatusKm eq)
      val f = ensureFinite (ctx, "f", #f eq)
      val g = ensureFinite (ctx, "g", #g eq)
      val h = ensureFinite (ctx, "h", #h eq)
      val k = ensureFinite (ctx, "k", #k eq)
      val e = hypot2 (f, g)
      val q = p / (1.0 + e)
      val hk = hypot2 (h, k)
      val inc = 2.0 * Math.atan hk
      val raan =
        if hk <= 1.0e~14 then 0.0
        else wrap0To2Pi (Math.atan2 (k, h))
      val argp =
        if e <= 1.0e~14 then 0.0
        else wrap0To2Pi (Math.atan2 (g, f) - raan)
      val l = AstroConst.toRad (#trueLongitude eq)
      val nu = wrapTrueAnomalyRad (l - raan - argp)
    in
      {
        muKm3S2 = mu,
        epoch = #epoch eq,
        periapsisKm = q,
        eccentricity = e,
        inclination = AstroConst.rad inc,
        raan = AstroConst.rad raan,
        argPeriapsis = AstroConst.rad argp,
        trueAnomaly = AstroConst.rad nu
      }
    end

  (* ---- Stumpff Functions & Universal-Variable Kepler Propagation ---- *)

  fun stumpffC2C3 psi =
    if psi > 1.0e~6 then
      let
        val s = Math.sqrt psi
      in
        ((1.0 - Math.cos s) / psi, (s - Math.sin s) / (psi * s))
      end
    else if psi < ~1.0e~6 then
      let
        val s = Math.sqrt (~psi)
      in
        ((Math.cosh s - 1.0) / (~psi), (Math.sinh s - s) / (~psi * s))
      end
    else
      let
        val p2 = psi * psi
        val p3 = p2 * psi
        val p4 = p2 * p2
        val c2 = 0.5 - psi / 24.0 + p2 / 720.0 - p3 / 40320.0 + p4 / 3628800.0
        val c3 = 1.0 / 6.0 - psi / 120.0 + p2 / 5040.0 - p3 / 362880.0 + p4 / 39916800.0
      in
        (c2, c3)
      end

  fun propagateKepler {muKm3S2, state = st, dtSec} : state =
    let
      val ctx = "AstroOrbit.propagateKepler"
      val mu = ensurePositive (ctx, "muKm3S2", muKm3S2)
      val r0Vec = ensureVecFinite (ctx, "posKm", #posKm st)
      val v0Vec = ensureVecFinite (ctx, "velKmS", #velKmS st)
      val dt = ensureFinite (ctx, "dtSec", dtSec)
      val r0 = AstroConst.vecNorm r0Vec
      val _ = if r0 <= 0.0 then singularErr (ctx, "zero position vector") else ()
    in
      if Real.== (dt, 0.0) then st
      else
        let
          val v0Sq = AstroConst.vecDot (v0Vec, v0Vec)
          val rDotV0 = AstroConst.vecDot (r0Vec, v0Vec)
          val sqrtMu = Math.sqrt mu
          val vr0OverSqrtMu = rDotV0 / sqrtMu
          val alpha = 2.0 / r0 - v0Sq / mu
          val target = sqrtMu * dt

          fun evalChi chi =
            let
              val chi2 = chi * chi
              val psi = alpha * chi2
              val (c2, c3) = stumpffC2C3 psi
              val f = vr0OverSqrtMu * chi2 * c2 + (1.0 - alpha * r0) * chi2 * chi * c3 + r0 * chi - target
              val r = chi2 * c2 + vr0OverSqrtMu * chi * (1.0 - psi * c3) + r0 * (1.0 - psi * c2)
              val fp = r
              val fpp = (1.0 - alpha * r0) * chi * (1.0 - psi * c2) + vr0OverSqrtMu * (1.0 - psi * c2 - psi * c3 + psi * (1.0 - psi * c3))
              (* Exact dr/dchi = (1 - alpha*r0)*chi*c2_something? Better: r' = vr0OverSqrtMu*(1 - psi*c2) + (1 - alpha*r0)*chi*(1 - psi*c3)... *)
              val _ = fpp
            in
              (f, fp, c2, c3, psi, r)
            end

          (* Note exact dr/dchi = vr0OverSqrtMu*(1 - psi*c2) + (1 - alpha*r0)*chi*(1 - psi*c3)? Wait:
             From f'(chi) = r(chi) and f''(chi) = dr/dchi:
             Using d/dchi(chi^2 c2) = chi (1 - psi c3), d/dchi(chi^3 c3) = chi^2 c2,
             d/dchi(r0 (1 - psi c2) + vr0*chi*(1 - psi c3) + chi^2 c2)
             Wait: 1 - psi c2 = c0, 1 - psi c3 = c1!
             dc0/dchi = -alpha * chi * c1, dc1/dchi = -alpha * chi * c2!
             Actually dc1/dchi = c0? No: chi * c1 = chi - alpha*chi^3*c3 => d/dchi(chi*c1) = 1 - alpha*chi^2*c2 = c0!
             And d/dchi(chi^2*c2) = chi*c1!
             And d/dchi(c0) = -alpha*chi*c1!
             Therefore dr/dchi = vr0OverSqrtMu * c0 + (1 - alpha * r0) * chi * c1!
             Let's double check:
             r(chi) = r0*c0 + vr0OverSqrtMu*(chi*c1) + (chi^2*c2).
             dr/dchi = r0*(-alpha*chi*c1) + vr0OverSqrtMu*c0 + chi*c1 = vr0OverSqrtMu*c0 + (1 - alpha*r0)*chi*c1! *)
          fun evalAll chi =
            let
              val chi2 = chi * chi
              val psi = alpha * chi2
              val (c2, c3) = stumpffC2C3 psi
              val c0 = 1.0 - psi * c2
              val c1 = 1.0 - psi * c3
              val f = vr0OverSqrtMu * chi2 * c2 + (1.0 - alpha * r0) * chi2 * chi * c3 + r0 * chi - target
              val fp = r0 * c0 + vr0OverSqrtMu * chi * c1 + chi2 * c2
              val fpp = vr0OverSqrtMu * c0 + (1.0 - alpha * r0) * chi * c1
            in
              (f, fp, fpp, c2, c3, psi, fp)
            end

          val chiInit =
            if alpha > 1.0e~6 then
              target * alpha
            else if alpha < ~1.0e~6 then
              let
                val sgn = if dt >= 0.0 then 1.0 else ~1.0
                val aNeg = 1.0 / alpha
                val denom = rDotV0 + sgn * Math.sqrt (~mu * aNeg) * (1.0 - r0 * alpha)
                val arg = (~2.0 * mu * alpha * dt) / denom
              in
                if arg > 1.0 then sgn * Math.sqrt (~aNeg) * Math.ln arg
                else sgn * Math.sqrt (~aNeg) * asinh (Real.abs target * Math.sqrt (~alpha) / r0)
              end
            else
              (* Near-parabolic Barker approximation *)
              let
                val sgn = if dt >= 0.0 then 1.0 else ~1.0
              in
                sgn * Math.pow (6.0 * Real.abs target, 1.0 / 3.0)
              end

          (* Bracket root safely so cosh never overflows *)
          val maxPsiAbs = 500.0
          val chiCap =
            if alpha < ~1.0e~12 then Math.sqrt (maxPsiAbs / (~alpha))
            else 1.0e12

          fun findBracket (x0) =
            let
              val xc = clamp (~chiCap, chiCap, x0)
              val (f0, _, _, _, _, _, _) = evalAll xc
              fun stepUp (x, d, k) =
                if k <= 0 then convErr (ctx, "failed to bracket universal anomaly")
                else
                  let
                    val xNext = Real.min (chiCap, x + d)
                    val (fnxt, _, _, _, _, _, _) = evalAll xNext
                  in
                    if fnxt >= 0.0 then (x, xNext)
                    else if xNext >= chiCap then convErr (ctx, "hyperbolic universal anomaly exceeded cap")
                    else stepUp (xNext, d * 2.0, k - 1)
                  end
              fun stepDown (x, d, k) =
                if k <= 0 then convErr (ctx, "failed to bracket universal anomaly")
                else
                  let
                    val xNext = Real.max (~chiCap, x - d)
                    val (fnxt, _, _, _, _, _, _) = evalAll xNext
                  in
                    if fnxt <= 0.0 then (xNext, x)
                    else if xNext <= ~chiCap then convErr (ctx, "hyperbolic universal anomaly exceeded cap")
                    else stepDown (xNext, d * 2.0, k - 1)
                  end
              val d0 = Real.max (1.0, 0.1 * Real.abs xc)
            in
              if f0 < 0.0 then stepUp (xc, d0, 80)
              else if f0 > 0.0 then stepDown (xc, d0, 80)
              else (xc, xc)
            end

          val (lo0, hi0) = findBracket chiInit
          val x0 = clamp (lo0, hi0, chiInit)

          fun solveClean (n, lo, hi, x) =
            if n <= 0 then
              let
                val xm = 0.5 * (lo + hi)
                val (_, _, _, c2, c3, psi, r) = evalAll xm
              in
                if Real.abs (hi - lo) <= 1.0e~11 * (1.0 + Real.abs xm) then (xm, c2, c3, psi, r)
                else convErr (ctx, "universal Kepler failed to converge")
              end
            else
              let
                val (f, fp, fpp, c2, c3, psi, r) = evalAll x
                val tolF = 1.0e~14 * (r0 + Real.abs target)
              in
                if Real.abs f <= tolF andalso fp > 0.0 andalso Real.abs (f / fp) <= 1.0e~13 * (1.0 + Real.abs x) then
                  (x, c2, c3, psi, r)
                else
                  let
                    val (lo', hi') = if f < 0.0 then (x, hi) else (lo, x)
                    val dx =
                      if fp > 1.0e~18 then
                        let
                          val disc = 16.0 * fp * fp - 20.0 * f * fpp
                        in
                          if disc >= 0.0 then
                            let val den = fp + Math.sqrt disc in
                              if Real.abs den > 1.0e~18 then ~5.0 * f / den else ~f / fp
                            end
                          else ~f / fp
                        end
                      else 0.0
                    val xCand = x + dx
                    val xNext =
                      if fp > 1.0e~18 andalso xCand > lo' andalso xCand < hi' then xCand
                      else 0.5 * (lo' + hi')
                  in
                    if Real.abs (xNext - x) <= 1.0e~14 * (1.0 + Real.abs x) then
                      let val (_, _, _, c2', c3', psi', r') = evalAll xNext
                      in (xNext, c2', c3', psi', r') end
                    else solveClean (n - 1, lo', hi', xNext)
                  end
              end

          val (chi, c2, c3, psi, _) =
            if Real.== (lo0, hi0) then
              let val (_, _, _, c2, c3, psi, r) = evalAll lo0
              in (lo0, c2, c3, psi, r) end
            else solveClean (80, lo0, hi0, x0)

          val chi2 = chi * chi
          val fLag = 1.0 - (chi2 / r0) * c2
          val gLag = dt - (chi2 * chi / sqrtMu) * c3
          val rVec = AstroConst.vecAdd (AstroConst.vecScale (fLag, r0Vec), AstroConst.vecScale (gLag, v0Vec))
          val rMag = AstroConst.vecNorm rVec
          val _ = if rMag <= 0.0 then singularErr (ctx, "impact / zero radius after propagation") else ()
          val fDot = (sqrtMu / (rMag * r0)) * chi * (psi * c3 - 1.0)
          val gDot = 1.0 - (chi2 / rMag) * c2
          val vVec = AstroConst.vecAdd (AstroConst.vecScale (fDot, r0Vec), AstroConst.vecScale (gDot, v0Vec))
        in
          {posKm = rVec, velKmS = vVec}
        end
    end

  (* ---- Izzo (2015) Multi-Revolution Universal-Variable Lambert Solver ---- *)

  fun solveLambert {muKm3S2, r1Km, r2Km, dtSec, prograde, maxRevs} =
    let
      val ctx = "AstroOrbit.solveLambert"
      val mu = ensurePositive (ctx, "muKm3S2", muKm3S2)
      val r1 = ensureVecFinite (ctx, "r1Km", r1Km)
      val r2 = ensureVecFinite (ctx, "r2Km", r2Km)
      val dt = ensurePositive (ctx, "dtSec", dtSec)
      val _ = if maxRevs < 0 then invalidArg (ctx, "maxRevs must be non-negative") else ()

      val r1Mag = AstroConst.vecNorm r1
      val r2Mag = AstroConst.vecNorm r2
      val _ = if r1Mag <= 0.0 orelse r2Mag <= 0.0 then singularErr (ctx, "zero radius in Lambert") else ()

      val cVec = AstroConst.vecSub (r2, r1)
      val c = AstroConst.vecNorm cVec
      val s = 0.5 * (r1Mag + r2Mag + c)
      val ir1 = AstroConst.vecScale (1.0 / r1Mag, r1)
      val ir2 = AstroConst.vecScale (1.0 / r2Mag, r2)
      val ihRaw = AstroConst.vecCross (ir1, ir2)
      val ihNorm = AstroConst.vecNorm ihRaw
      val _ =
        if ihNorm <= 1.0e~12 then
          singularErr (ctx, "collinear position vectors (0 or 180 deg transfer plane indeterminate)")
        else ()

      val lam2 = clamp (0.0, 1.0, 1.0 - c / s)
      val lamAbs = Math.sqrt lam2

      val useShort =
        if prograde then #z ihRaw >= 0.0
        else #z ihRaw < 0.0

      val (ih, lam) =
        if useShort then (AstroConst.vecScale (1.0 / ihNorm, ihRaw), lamAbs)
        else (AstroConst.vecScale (~1.0 / ihNorm, ihRaw), ~lamAbs)

      val it1 = AstroConst.vecCross (ih, ir1)
      val it2 = AstroConst.vecCross (ih, ir2)
      val lam3 = lam * lam2
      val lam5 = lam3 * lam2
      val tTarget = Math.sqrt (2.0 * mu / (s * s * s)) * dt

      (* Hypergeometric 2F1(3, 1; 5/2; z) for near-parabolic Lancaster-Blanchard/Izzo evaluation *)
      fun hypergeom2F1 z =
        let
          fun loop (j, term, sum) =
            if j > 200 orelse Real.abs term <= 1.0e~16 * Real.abs sum then sum
            else
              let
                val jr = Real.fromInt j
                val nextTerm = term * z * (jr + 3.0) / (jr + 2.5)
              in
                loop (j + 1, nextTerm, sum + nextTerm)
              end
        in
          loop (0, 1.0, 1.0)
        end

      fun x2tof (x, nRev) =
        let
          val battin = 0.01
          val lagrange = 0.2
          val dist = Real.abs (x - 1.0)
        in
          if dist < lagrange andalso dist > battin then
            (* Lagrange formulation *)
            let
              val a = 1.0 / (1.0 - x * x)
            in
              if a > 0.0 then
                let
                  val alpha = 2.0 * Math.acos (clamp (~1.0, 1.0, x))
                  val beta = 2.0 * Math.asin (clamp (~1.0, 1.0, lam * Math.sqrt (Real.max (0.0, 1.0 - x * x))))
                  val beta' = if lam < 0.0 then ~ (Real.abs beta) else beta
                  val nr = Real.fromInt nRev
                in
                  0.5 * a * Math.sqrt a * ((alpha - Math.sin alpha) - (beta' - Math.sin beta') + twoPi * nr)
                end
              else
                let
                  val aNeg = ~a
                  val alpha = 2.0 * acosh x
                  val beta = 2.0 * asinh (lam * Math.sqrt (Real.max (0.0, x * x - 1.0)))
                  val beta' = if lam < 0.0 then ~ (Real.abs beta) else beta
                in
                  0.5 * aNeg * Math.sqrt aNeg * ((Math.sinh alpha - alpha) - (Math.sinh beta' - beta'))
                end
            end
          else
            let
              val k = x * x
              val e = k - 1.0
              val rho = Real.abs e
              val z = Math.sqrt (Real.max (0.0, 1.0 + lam2 * e))
            in
              if dist < battin then
                let
                  val eta = z - lam * x
                  val s1 = 0.5 * (1.0 - lam - x * eta)
                  val q = (4.0 / 3.0) * hypergeom2F1 s1
                  val tof0 = 0.5 * (eta * eta * eta * q + 4.0 * lam * eta)
                in
                  if nRev > 0 then
                    let
                      val nr = Real.fromInt nRev
                    in
                      tof0 + nr * pi / Math.pow (rho, 1.5)
                    end
                  else tof0
                end
              else
                let
                  val y = Math.sqrt rho
                  val g = x * z - lam * e
                  val d =
                    if e < 0.0 then
                      let val l = Math.acos (clamp (~1.0, 1.0, g))
                      in Real.fromInt nRev * pi + l end
                    else
                      let
                        val f = y * (z - lam * x)
                      in
                        Math.ln (Real.max (1.0e~300, f + g))
                      end
                in
                  (x - lam * z - d / y) / e
                end
            end
        end

      fun dTdx (x, t) =
        let
          val um = 1.0 - x * x
          val y = Math.sqrt (Real.max (1.0e~30, 1.0 - lam2 * um))
          val dt1 = (3.0 * t * x - 2.0 + 2.0 * lam3 * x / y) / um
          val dt2 = (3.0 * t + 5.0 * x * dt1 + 2.0 * (1.0 - lam2) * lam3 / (y * y * y)) / um
          val dt3 = (7.0 * x * dt2 + 8.0 * dt1 - 6.0 * (1.0 - lam2) * lam5 * x / (y * y * y * y * y)) / um
        in
          (dt1, dt2, dt3)
        end

      (* Householder / Halley / bisection safeguarded solver for T(x, nRev) = tTarget on [lo, hi] *)
      fun solveMonotone (nRev, lo0, hi0, x0, increasing) =
        let
          val tolT = 1.0e~13 * Real.max (1.0, tTarget)
          fun iter (k, lo, hi, x) =
            if k <= 0 then
              if Real.abs (hi - lo) <= 1.0e~12 * (1.0 + Real.abs x) then 0.5 * (lo + hi)
              else convErr (ctx, "Lambert solver failed to converge")
            else
              let
                val t = x2tof (x, nRev)
                val f = t - tTarget
              in
                if Real.abs f <= tolT then x
                else
                  let
                    val (lo', hi') =
                      if increasing then (if f < 0.0 then (x, hi) else (lo, x))
                      else (if f > 0.0 then (x, hi) else (lo, x))
                    val xNext =
                      if Real.abs (1.0 - x * x) > 1.0e~5 then
                        let
                          val (dt1, dt2, dt3) = dTdx (x, t)
                          val num = f * (dt1 * dt1 - 0.5 * f * dt2)
                          val den = dt1 * (dt1 * dt1 - f * dt2) + f * f * dt3 / 6.0
                          val xH =
                            if Real.abs den > 1.0e~20 then x - num / den
                            else if Real.abs dt1 > 1.0e~20 then x - f / dt1
                            else 0.5 * (lo' + hi')
                        in
                          if xH > lo' andalso xH < hi' then xH
                          else 0.5 * (lo' + hi')
                        end
                      else 0.5 * (lo' + hi')
                  in
                    if Real.abs (xNext - x) <= 1.0e~14 * (1.0 + Real.abs x) then xNext
                    else iter (k - 1, lo', hi', xNext)
                  end
              end
        in
          iter (80, lo0, hi0, clamp (lo0, hi0, x0))
        end

      (* Zero-rev solution *)
      val t00 = Math.acos (clamp (~1.0, 1.0, lam)) + lam * Math.sqrt (Real.max (0.0, 1.0 - lam2))
      val t1 = (2.0 / 3.0) * (1.0 - lam3)
      val x0Rev =
        if tTarget >= t00 then
          let
            val lo = ~1.0 + 1.0e~14
            fun expandLo (x, k) =
              if x2tof (x, 0) >= tTarget orelse k <= 0 then x
              else expandLo (~1.0 + 0.1 * (x + 1.0), k - 1)
            val loBound = expandLo (~0.99, 60)
            val guess = ~(tTarget - t00) / (tTarget - t00 + 4.0)
          in
            solveMonotone (0, Real.max (lo, loBound), 0.0, guess, false)
          end
        else if tTarget <= t1 then
          let
            fun expandHi (x, k) =
              if x2tof (x, 0) <= tTarget orelse k <= 0 then x
              else expandHi (1.0 + 2.0 * (x - 1.0), k - 1)
            val hiBound = expandHi (2.0, 80)
            val guess =
              if tTarget > 0.0 then 1.0 + 0.5 * (t1 / tTarget - 1.0)
              else 2.0
          in
            solveMonotone (0, 1.0, hiBound, Real.min (hiBound, guess), false)
          end
        else
          let
            val guess =
              if t00 > t1 then
                Math.pow (tTarget / t00, Math.ln (t1 / t00) / Math.ln 2.0) - 1.0
              else 0.5
          in
            solveMonotone (0, 0.0, 1.0, clamp (1.0e~12, 1.0 - 1.0e~12, guess), false)
          end

      (* Multi-rev solutions for M = 1 .. Mmax *)
      val nMaxByTime = Real.floor (tTarget / pi)
      val mMax = Int.min (maxRevs, nMaxByTime)

      fun findTMin nRev =
        (* Find x in (-1, 1) where dT/dx = 0 using bracketed Halley + bisection *)
        let
          fun iter (k, lo, hi, x) =
            if k <= 0 then 0.5 * (lo + hi)
            else
              let
                val t = x2tof (x, nRev)
                val (dt1, dt2, dt3) = dTdx (x, t)
              in
                if Real.abs dt1 <= 1.0e~13 * Real.max (1.0, t) then x
                else
                  let
                    val (lo', hi') = if dt1 < 0.0 then (x, hi) else (lo, x)
                    val den = 2.0 * dt2 * dt2 - dt1 * dt3
                    val xH =
                      if Real.abs den > 1.0e~20 then x - 2.0 * dt1 * dt2 / den
                      else if Real.abs dt2 > 1.0e~20 then x - dt1 / dt2
                      else 0.5 * (lo' + hi')
                    val xNext =
                      if xH > lo' andalso xH < hi' then xH
                      else 0.5 * (lo' + hi')
                  in
                    if Real.abs (xNext - x) <= 1.0e~14 * (1.0 + Real.abs x) then xNext
                    else iter (k - 1, lo', hi', xNext)
                  end
              end
          val xMin = iter (64, ~0.9999999999, 0.9999999999, 0.0)
        in
          (xMin, x2tof (xMin, nRev))
        end

      fun collectMulti (m, acc) =
        if m > mMax then List.rev acc
        else
          let
            val (xMin, tMin) = findTMin m
            val tol = 1.0e~11 * Real.max (1.0, tMin)
          in
            if tTarget < tMin - tol then List.rev acc
            else if Real.abs (tTarget - tMin) <= tol then
              collectMulti (m + 1, xMin :: acc)
            else
              let
                fun expandLeft (x, k) =
                  if x2tof (x, m) >= tTarget orelse k <= 0 then x
                  else expandLeft (~1.0 + 0.1 * (x + 1.0), k - 1)
                fun expandRight (x, k) =
                  if x2tof (x, m) >= tTarget orelse k <= 0 then x
                  else expandRight (1.0 - 0.1 * (1.0 - x), k - 1)
                val xLBound = expandLeft (~0.99, 60)
                val xRBound = expandRight (0.99, 60)
                val xLeft = solveMonotone (m, xLBound, xMin, 0.5 * (xLBound + xMin), false)
                val xRight = solveMonotone (m, xMin, xRBound, 0.5 * (xMin + xRBound), true)
              in
                collectMulti (m + 1, xRight :: xLeft :: acc)
              end
          end

      val xs = x0Rev :: collectMulti (1, [])

      val gamma = Math.sqrt (0.5 * mu * s)
      val rho = (r1Mag - r2Mag) / c
      val sigma = Math.sqrt (Real.max (0.0, 1.0 - rho * rho))

      fun reconstruct x =
        let
          val y = Math.sqrt (Real.max (0.0, 1.0 - lam2 * (1.0 - x * x)))
          val vr1 = gamma * ((lam * y - x) - rho * (lam * y + x)) / r1Mag
          val vr2 = ~gamma * ((lam * y - x) + rho * (lam * y + x)) / r2Mag
          val vt = gamma * sigma * (y + lam * x)
          val vt1 = vt / r1Mag
          val vt2 = vt / r2Mag
          val v1 = AstroConst.vecAdd (AstroConst.vecScale (vr1, ir1), AstroConst.vecScale (vt1, it1))
          val v2 = AstroConst.vecAdd (AstroConst.vecScale (vr2, ir2), AstroConst.vecScale (vt2, it2))
        in
          {v1KmS = v1, v2KmS = v2}
        end
    in
      List.map reconstruct xs
    end

  (* ---- String / Fixed-Width Parsing Helpers ---- *)

  fun trimStr s =
    let
      fun isSpace c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
    in
      Substring.string (Substring.dropr isSpace (Substring.dropl isSpace (Substring.full s)))
    end

  fun sliceField (line, start0, len) =
    let
      val n = size line
    in
      if start0 >= n then ""
      else
        let
          val avail = Int.min (len, n - start0)
        in
          trimStr (String.substring (line, start0, avail))
        end
    end

  fun parseRealStrict (ctx, fieldName, text) =
    let
      val s = trimStr text
    in
      if s = "" then formatErr (ctx, "missing numeric field " ^ fieldName)
      else
        case Real.fromString s of
          SOME r =>
            if Real.isFinite r then r
            else formatErr (ctx, "non-finite field " ^ fieldName)
        | NONE => formatErr (ctx, "invalid float in field " ^ fieldName ^ ": " ^ s)
    end

  fun parseRealOpt (ctx, fieldName, text) =
    let
      val s = trimStr text
    in
      if s = "" then NONE
      else
        case Real.fromString s of
          SOME r =>
            if Real.isFinite r then SOME r
            else formatErr (ctx, "non-finite field " ^ fieldName)
        | NONE => formatErr (ctx, "invalid float in field " ^ fieldName ^ ": " ^ s)
    end

  fun parseIntStrict (ctx, fieldName, text) =
    let
      val s = trimStr text
    in
      if s = "" then formatErr (ctx, "missing integer field " ^ fieldName)
      else
        case Int.fromString s of
          SOME i => i
        | NONE => formatErr (ctx, "invalid integer in field " ^ fieldName ^ ": " ^ s)
    end

  (* ---- Minor Planet Center (MPC) Parsers ---- *)

  fun decodeMpcBase36Char (ctx, ch) =
    if ch >= #"1" andalso ch <= #"9" then Char.ord ch - Char.ord #"0"
    else if ch >= #"A" andalso ch <= #"Z" then 10 + (Char.ord ch - Char.ord #"A")
    else formatErr (ctx, "invalid MPC packed epoch character: " ^ String.str ch)

  fun parseMpcPackedEpoch (ctx, packed) =
    let
      val _ = if size packed <> 5 then formatErr (ctx, "expected 5-char MPC packed epoch, got: " ^ packed) else ()
      val cCent = String.sub (packed, 0)
      val cent =
        if cCent >= #"I" andalso cCent <= #"Z" then
          1800 + (Char.ord cCent - Char.ord #"I") * 100
        else formatErr (ctx, "invalid MPC century code: " ^ String.str cCent)
      val yy = parseIntStrict (ctx, "epoch year", String.substring (packed, 1, 2))
      val year = cent + yy
      val month = decodeMpcBase36Char (ctx, String.sub (packed, 3))
      val day = decodeMpcBase36Char (ctx, String.sub (packed, 4))
    in
      AstroTime.fromYmdHms (AstroTime.TT, {
        year = year, month = month, day = day,
        hour = 0, minute = 0, second = 0.0
      })
      handle AstroError.AstroError {message, ...} => formatErr (ctx, "invalid MPC epoch: " ^ message)
    end

  fun meanToTrueAnomaly (meanAnomRad, ecc) =
    if ecc < 1.0 then
      let
        val eccAnom = solveKeplerElliptic (meanAnomRad, ecc)
        val s = Math.sqrt (1.0 + ecc) * Math.sin (0.5 * eccAnom)
        val c = Math.sqrt (1.0 - ecc) * Math.cos (0.5 * eccAnom)
      in
        wrapTrueAnomalyRad (2.0 * Math.atan2 (s, c))
      end
    else if ecc > 1.0 then
      let
        val hypAnom = solveKeplerHyperbolic (meanAnomRad, ecc)
        val s = Math.sqrt (ecc + 1.0) * Math.sinh (0.5 * hypAnom)
        val c = Math.sqrt (ecc - 1.0) * Math.cosh (0.5 * hypAnom)
      in
        wrapTrueAnomalyRad (2.0 * Math.atan2 (s, c))
      end
    else 0.0

  fun parseMpcAsteroidLine line : mpc_orbit =
    let
      val ctx = "AstroOrbit.parseMpcAsteroidLine"
      val _ = if size line < 103 then formatErr (ctx, "MPCORB line shorter than 103 characters") else ()
      val packedDesig = sliceField (line, 0, 7)
      val readableDesig = if size line > 166 then sliceField (line, 166, 28) else ""
      val desig = if readableDesig <> "" then readableDesig else packedDesig
      val _ = if desig = "" then formatErr (ctx, "missing MPC asteroid designation") else ()
      val absMagH = parseRealOpt (ctx, "H", sliceField (line, 8, 5))
      val slopeG = parseRealOpt (ctx, "G", sliceField (line, 14, 5))
      val epoch = parseMpcPackedEpoch (ctx, sliceField (line, 20, 5))
      val meanAnomDeg = parseRealStrict (ctx, "meanAnomaly", sliceField (line, 26, 9))
      val argpDeg = parseRealStrict (ctx, "argPeriapsis", sliceField (line, 37, 9))
      val raanDeg = parseRealStrict (ctx, "raan", sliceField (line, 48, 9))
      val incDeg = parseRealStrict (ctx, "inclination", sliceField (line, 59, 9))
      val ecc = parseRealStrict (ctx, "eccentricity", sliceField (line, 70, 9))
      val aAu = parseRealStrict (ctx, "semiMajorAxis", sliceField (line, 92, 11))
      val _ =
        if ecc < 0.0 orelse ecc >= 1.0 then
          formatErr (ctx, "MPCORB asteroid eccentricity must be in [0, 1)")
        else if aAu <= 0.0 then
          formatErr (ctx, "MPCORB semi-major axis must be positive")
        else if incDeg < 0.0 orelse incDeg > 180.0 then
          formatErr (ctx, "MPCORB inclination must be in [0, 180]")
        else ()
      val qKm = aAu * (1.0 - ecc) * auKm
      val nuRad = meanToTrueAnomaly (meanAnomDeg * degToRad, ecc)
    in
      {
        designation = desig,
        elements = {
          muKm3S2 = muSunKm3S2,
          epoch = epoch,
          periapsisKm = qKm,
          eccentricity = ecc,
          inclination = AstroConst.deg incDeg,
          raan = AstroConst.wrap2Pi (AstroConst.deg raanDeg),
          argPeriapsis = AstroConst.wrap2Pi (AstroConst.deg argpDeg),
          trueAnomaly = AstroConst.rad nuRad
        },
        absMagH = absMagH,
        slopeG = slopeG
      }
    end

  fun parseMpcCometLine line : mpc_orbit =
    let
      val ctx = "AstroOrbit.parseMpcCometLine"
      val _ = if size line < 79 then formatErr (ctx, "MPC comet line shorter than 79 characters") else ()
      val packedDesig = sliceField (line, 0, 12)
      val readableDesig = if size line > 102 then sliceField (line, 102, 56) else ""
      val desig = if readableDesig <> "" then readableDesig else packedDesig
      val _ = if desig = "" then formatErr (ctx, "missing MPC comet designation") else ()
      val year = parseIntStrict (ctx, "perihelionYear", sliceField (line, 14, 4))
      val month = parseIntStrict (ctx, "perihelionMonth", sliceField (line, 19, 2))
      val dayReal = parseRealStrict (ctx, "perihelionDay", sliceField (line, 22, 7))
      val dayInt = Real.floor dayReal
      val fracDay = dayReal - Real.fromInt dayInt
      val _ =
        if dayInt < 1 orelse dayInt > 31 orelse fracDay < 0.0 then
          formatErr (ctx, "invalid MPC comet perihelion day")
        else ()
      val epoch0 =
        AstroTime.fromYmdHms (AstroTime.TT, {
          year = year, month = month, day = dayInt,
          hour = 0, minute = 0, second = 0.0
        })
        handle AstroError.AstroError {message, ...} => formatErr (ctx, "invalid comet date: " ^ message)
      val epoch = AstroTime.addDays (epoch0, fracDay)
      val qAu = parseRealStrict (ctx, "perihelionAu", sliceField (line, 30, 9))
      val ecc = parseRealStrict (ctx, "eccentricity", sliceField (line, 41, 8))
      val argpDeg = parseRealStrict (ctx, "argPeriapsis", sliceField (line, 51, 8))
      val raanDeg = parseRealStrict (ctx, "raan", sliceField (line, 61, 8))
      val incDeg = parseRealStrict (ctx, "inclination", sliceField (line, 71, 8))
      val _ =
        if qAu <= 0.0 then formatErr (ctx, "MPC comet perihelion distance must be positive")
        else if ecc < 0.0 then formatErr (ctx, "MPC comet eccentricity must be non-negative")
        else if incDeg < 0.0 orelse incDeg > 180.0 then formatErr (ctx, "MPC comet inclination out of [0, 180]")
        else ()
      val absMagH = if size line >= 95 then parseRealOpt (ctx, "H", sliceField (line, 91, 4)) else NONE
      val slopeG = if size line >= 100 then parseRealOpt (ctx, "G", sliceField (line, 96, 4)) else NONE
    in
      {
        designation = desig,
        elements = {
          muKm3S2 = muSunKm3S2,
          epoch = epoch,
          periapsisKm = qAu * auKm,
          eccentricity = ecc,
          inclination = AstroConst.deg incDeg,
          raan = AstroConst.wrap2Pi (AstroConst.deg raanDeg),
          argPeriapsis = AstroConst.wrap2Pi (AstroConst.deg argpDeg),
          trueAnomaly = AstroConst.rad 0.0
        },
        absMagH = absMagH,
        slopeG = slopeG
      }
    end

  (* ---- NORAD TLE & CCSDS OMM Codecs ---- *)

  fun stripLineEnd s =
    let
      fun isEol c = c = #"\r" orelse c = #"\n"
    in
      Substring.string (Substring.dropr isEol (Substring.full s))
    end

  fun tleChecksum line =
    let
      fun loop (i, acc) =
        if i >= 68 then acc mod 10
        else
          let
            val c = String.sub (line, i)
            val d =
              if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
              else if c = #"-" then 1
              else 0
          in
            loop (i + 1, acc + d)
          end
    in
      loop (0, 0)
    end

  fun verifyTleLine (ctx, expectedLineNo, rawLine) =
    let
      val line = stripLineEnd rawLine
      val _ =
        if size line <> 69 then
          formatErr (ctx, "TLE line " ^ Int.toString expectedLineNo ^ " must be 69 characters, got " ^ Int.toString (size line))
        else ()
      val _ =
        if String.sub (line, 0) <> Char.chr (Char.ord #"0" + expectedLineNo) then
          formatErr (ctx, "TLE line does not start with '" ^ Int.toString expectedLineNo ^ "'")
        else ()
      val csChar = String.sub (line, 68)
      val _ =
        if csChar < #"0" orelse csChar > #"9" then
          checksumErr (ctx, "TLE line " ^ Int.toString expectedLineNo ^ " has non-digit checksum")
        else ()
      val expectedCs = Char.ord csChar - Char.ord #"0"
      val actualCs = tleChecksum line
      val _ =
        if actualCs <> expectedCs then
          checksumErr (ctx, "TLE line " ^ Int.toString expectedLineNo ^ " checksum mismatch: expected " ^
            Int.toString actualCs ^ ", got " ^ Int.toString expectedCs)
        else ()
    in
      line
    end

  fun parseNoradId (ctx, s) =
    let
      val t = trimStr s
      val _ = if t = "" then formatErr (ctx, "missing NORAD catalog ID") else ()
      val c0 = String.sub (t, 0)
    in
      if c0 >= #"0" andalso c0 <= #"9" then
        parseIntStrict (ctx, "noradId", t)
      else if size t = 5 then
        let
          val prefix =
            if c0 >= #"A" andalso c0 <= #"H" then 10 + (Char.ord c0 - Char.ord #"A")
            else if c0 >= #"J" andalso c0 <= #"N" then 18 + (Char.ord c0 - Char.ord #"J")
            else if c0 >= #"P" andalso c0 <= #"Z" then 23 + (Char.ord c0 - Char.ord #"P")
            else formatErr (ctx, "invalid Alpha-5 NORAD ID prefix: " ^ t)
          val rest = parseIntStrict (ctx, "noradId suffix", String.substring (t, 1, 4))
        in
          prefix * 10000 + rest
        end
      else formatErr (ctx, "invalid NORAD catalog ID: " ^ t)
    end

  fun formatNoradId (ctx, id) =
    if id < 0 orelse id > 339999 then
      outOfRange (ctx, "NORAD ID out of TLE range [0, 339999]: " ^ Int.toString id)
    else if id <= 99999 then
      let val s = Int.toString id
      in CharVector.tabulate (5 - size s, fn _ => #"0") ^ s end
    else
      let
        val prefixVal = id div 10000
        val suffixVal = id mod 10000
        val c0 =
          if prefixVal <= 17 then Char.chr (Char.ord #"A" + prefixVal - 10)
          else if prefixVal <= 22 then Char.chr (Char.ord #"J" + prefixVal - 18)
          else Char.chr (Char.ord #"P" + prefixVal - 23)
        val s = Int.toString suffixVal
      in
        String.str c0 ^ CharVector.tabulate (4 - size s, fn _ => #"0") ^ s
      end

  fun parseTleSci (ctx, fieldName, raw) =
    let
      val s = trimStr raw
      val n = size s
    in
      if n = 0 then formatErr (ctx, "empty TLE scientific field " ^ fieldName)
      else
        let
          val (sgn, idx0) =
            case String.sub (s, 0) of
              #"-" => (~1.0, 1)
            | #"+" => (1.0, 1)
            | _ => (1.0, 0)
          fun scanDigits i =
            if i < n andalso String.sub (s, i) >= #"0" andalso String.sub (s, i) <= #"9"
            then scanDigits (i + 1) else i
          val idx1 = scanDigits idx0
          val _ = if idx1 = idx0 then formatErr (ctx, "missing mantissa in " ^ fieldName ^ ": " ^ raw) else ()
          val mantStr = String.substring (s, idx0, idx1 - idx0)
          val mant = Real.fromInt (parseIntStrict (ctx, fieldName ^ " mantissa", mantStr))
            * Math.pow (10.0, Real.fromInt (~(size mantStr)))
        in
          if idx1 = n then sgn * mant
          else
            let
              val eChar = String.sub (s, idx1)
              val expSgn =
                if eChar = #"+" then 1
                else if eChar = #"-" then ~1
                else formatErr (ctx, "invalid exponent sign in " ^ fieldName ^ ": " ^ raw)
              val expStr = String.substring (s, idx1 + 1, n - idx1 - 1)
              val expVal = parseIntStrict (ctx, fieldName ^ " exponent", expStr)
            in
              sgn * mant * Math.pow (10.0, Real.fromInt (expSgn * expVal))
            end
        end
    end

  fun parseTle {line0, line1, line2} : gp_elements =
    let
      val ctx = "AstroOrbit.parseTle"
      val l1 = verifyTleLine (ctx, 1, line1)
      val l2 = verifyTleLine (ctx, 2, line2)
      val objName =
        case line0 of
          NONE => NONE
        | SOME s =>
            let val t = trimStr s in
              if t = "" then NONE else SOME t
            end
      val norad1 = parseNoradId (ctx, String.substring (l1, 2, 5))
      val norad2 = parseNoradId (ctx, String.substring (l2, 2, 5))
      val _ =
        if norad1 <> norad2 then
          formatErr (ctx, "NORAD ID mismatch between TLE line 1 and line 2")
        else ()
      val clsChar = String.sub (l1, 7)
      val intl = trimStr (String.substring (l1, 9, 8))
      val yy = parseIntStrict (ctx, "epochYear", String.substring (l1, 18, 2))
      val fullYear = if yy >= 57 then 1900 + yy else 2000 + yy
      val doy = parseRealStrict (ctx, "epochDayOfYear", String.substring (l1, 20, 12))
      val _ =
        if doy < 1.0 orelse doy >= 367.0 then
          formatErr (ctx, "TLE epoch day-of-year out of range [1, 367)")
        else ()
      val jan1 = AstroTime.fromYmdHms (AstroTime.UTC, {
        year = fullYear, month = 1, day = 1,
        hour = 0, minute = 0, second = 0.0
      })
      val epoch = AstroTime.addDays (jan1, doy - 1.0)
      val ndot = parseRealStrict (ctx, "meanMotionDot", String.substring (l1, 33, 10))
      val nddot = parseTleSci (ctx, "meanMotionDdot", String.substring (l1, 44, 8))
      val bstar = parseTleSci (ctx, "bstar", String.substring (l1, 53, 8))
      val ephemType =
        let val s = trimStr (String.substring (l1, 62, 1)) in
          if s = "" then 0 else parseIntStrict (ctx, "ephemerisType", s)
        end
      val elsetNo = parseIntStrict (ctx, "elementSetNo", String.substring (l1, 64, 4))

      val incDeg = parseRealStrict (ctx, "inclinationDeg", String.substring (l2, 8, 8))
      val raanDeg = parseRealStrict (ctx, "raanDeg", String.substring (l2, 17, 8))
      val eccStr = trimStr (String.substring (l2, 26, 7))
      val _ =
        if size eccStr <> 7 orelse not (CharVector.all (fn c => c >= #"0" andalso c <= #"9") eccStr) then
          formatErr (ctx, "TLE eccentricity must be 7 digits: " ^ String.substring (l2, 26, 7))
        else ()
      val ecc = parseRealStrict (ctx, "eccentricity", "0." ^ eccStr)
      val argpDeg = parseRealStrict (ctx, "argPeriapsisDeg", String.substring (l2, 34, 8))
      val maDeg = parseRealStrict (ctx, "meanAnomalyDeg", String.substring (l2, 43, 8))
      val mmRevDay = parseRealStrict (ctx, "meanMotionRevDay", String.substring (l2, 52, 11))
      val revAtEpoch =
        let val s = trimStr (String.substring (l2, 63, 5)) in
          if s = "" then 0 else parseIntStrict (ctx, "revAtEpoch", s)
        end
    in
      {
        objectName = objName,
        noradId = norad1,
        classification = clsChar,
        intlDesignator = intl,
        epoch = epoch,
        meanMotionDot = ndot,
        meanMotionDdot = nddot,
        bstar = bstar,
        ephemerisType = ephemType,
        elementSetNo = elsetNo,
        inclinationDeg = incDeg,
        raanDeg = raanDeg,
        eccentricity = ecc,
        argPeriapsisDeg = argpDeg,
        meanAnomalyDeg = maDeg,
        meanMotionRevDay = mmRevDay,
        revAtEpoch = revAtEpoch
      }
    end

  fun padLeft (width, ch, s) =
    let val n = size s in
      if n >= width then s
      else CharVector.tabulate (width - n, fn _ => ch) ^ s
    end

  fun padRight (width, ch, s) =
    let val n = size s in
      if n >= width then String.substring (s, 0, width)
      else s ^ CharVector.tabulate (width - n, fn _ => ch)
    end

  fun formatFixedWidth (ctx, width, decimals, v) =
    let
      val _ = ensureFinite (ctx, "tleField", v)
      val s = Real.fmt (StringCvt.FIX (SOME decimals)) v
      (* Real.fmt uses ~ for negative! Replace ~ with - *)
      val s1 = String.map (fn c => if c = #"~" then #"-" else c) s
    in
      if size s1 > width then outOfRange (ctx, "TLE field overflow: " ^ s1)
      else padLeft (width, #" ", s1)
    end

  fun formatTleSci (ctx, fieldName, v) =
    let
      val _ = ensureFinite (ctx, fieldName, v)
    in
      if Real.== (v, 0.0) then " 00000-0"
      else
        let
          val signChar = if v < 0.0 then #"-" else #" "
          val av = Real.abs v
          (* Represent av as 0.mmmmm * 10^exp where 0.1 <= 0.mmmmm < 1.0 *)
          val log10v = Math.ln av / Math.ln 10.0
          val e0 = Real.floor log10v + 1
          val scaled0 = av / Math.pow (10.0, Real.fromInt e0)
          val m0 = Real.round (scaled0 * 100000.0)
          val (m, e) =
            if m0 >= 100000 then (m0 div 10, e0 + 1)
            else if m0 < 10000 andalso m0 > 0 then (m0 * 10, e0 - 1)
            else (m0, e0)
        in
          if m = 0 then " 00000-0"
          else if e < ~9 orelse e > 9 then
            if e < ~9 then " 00000-0"
            else outOfRange (ctx, fieldName ^ " exponent out of TLE range [-9, 9]")
          else
            let
              val mStr = padLeft (5, #"0", Int.toString m)
              val eSgn = if e < 0 then #"-" else #"+"
              val eDig = Int.toString (Int.abs e)
            in
              String.str signChar ^ mStr ^ String.str eSgn ^ eDig
            end
        end
    end

  fun formatNdot v =
    let
      val _ = ensureFinite ("AstroOrbit.formatTle", "meanMotionDot", v)
      val neg = v < 0.0
      val ticks = Real.round (Real.abs v * 1.0e8)
    in
      if ticks = 0 then " .00000000"
      else if ticks >= 100000000 then
        outOfRange ("AstroOrbit.formatTle", "meanMotionDot magnitude >= 1.0")
      else
        (if neg then "-" else " ") ^ "." ^ padLeft (8, #"0", Int.toString ticks)
    end

  fun intlToTleDesignator s =
    let
      val t = trimStr s
    in
      (* Convert CCSDS OBJECT_ID "YYYY-NNNP" to TLE "YYNNNP" if applicable *)
      if size t >= 8 andalso String.sub (t, 4) = #"-" then
        let
          val yy = String.substring (t, 2, 2)
          val rest = String.substring (t, 5, size t - 5)
        in
          padRight (8, #" ", yy ^ rest)
        end
      else padRight (8, #" ", t)
    end

  fun formatTle (gp : gp_elements) =
    let
      val ctx = "AstroOrbit.formatTle"
      val idStr = formatNoradId (ctx, #noradId gp)
      val utcEpoch = AstroTime.convert AstroTime.defaultContext AstroTime.UTC (#epoch gp)
      val (m1, m2) = AstroTime.toMjd2 utcEpoch
      val (mjdDay0, fd0) =
        if m2 < 0.0 then (Real.round m1 - 1, 1.0 + m2)
        else (Real.round m1, m2)
      val (mjdDay, fd) =
        if fd0 >= 1.0 then (mjdDay0 + 1, fd0 - 1.0)
        else if fd0 < 0.0 then (mjdDay0 - 1, fd0 + 1.0)
        else (mjdDay0, fd0)
      val baseDate = CivilDate.fromMjd mjdDay
      val fracTicks0 = Real.round (fd * 1.0e8)
      val (dateFinal, fracTicks) =
        if fracTicks0 >= 100000000 then
          (CivilDate.addDays (baseDate, 1), fracTicks0 - 100000000)
        else if fracTicks0 < 0 then
          (baseDate, 0)
        else
          (baseDate, fracTicks0)
      val {year = year0, dayOfYear = wholeDoy} = CivilDate.toOrdinal dateFinal
      val doyStr =
        padLeft (3, #"0", Int.toString wholeDoy) ^ "." ^ padLeft (8, #"0", Int.toString fracTicks)
      val _ =
        if year0 < 1957 orelse year0 > 2056 then
          outOfRange (ctx, "TLE epoch year out of [1957, 2056]: " ^ Int.toString year0)
        else ()
      val yyStr = padLeft (2, #"0", Int.toString (year0 mod 100))
      val intlStr = intlToTleDesignator (#intlDesignator gp)
      val ndotStr = formatNdot (#meanMotionDot gp)
      val nddotStr = formatTleSci (ctx, "meanMotionDdot", #meanMotionDdot gp)
      val bstarStr = formatTleSci (ctx, "bstar", #bstar gp)
      val ephemStr = Int.toString (#ephemerisType gp mod 10)
      val elsetStr = padLeft (4, #" ", Int.toString (#elementSetNo gp mod 10000))

      val l1Body =
        "1 " ^ idStr ^ String.str (#classification gp) ^ " " ^ intlStr ^ " " ^
        yyStr ^ doyStr ^ " " ^ ndotStr ^ " " ^ nddotStr ^ " " ^ bstarStr ^ " " ^
        ephemStr ^ " " ^ elsetStr
      val _ = if size l1Body <> 68 then outOfRange (ctx, "internal TLE line 1 length error") else ()
      val l1 = l1Body ^ Int.toString (tleChecksum l1Body)

      val incStr = formatFixedWidth (ctx, 8, 4, #inclinationDeg gp)
      val raanStr = formatFixedWidth (ctx, 8, 4, #raanDeg gp)
      val eccTicks = Real.round (#eccentricity gp * 1.0e7)
      val _ =
        if eccTicks < 0 orelse eccTicks >= 10000000 then
          outOfRange (ctx, "TLE eccentricity out of [0, 1)")
        else ()
      val eccStr = padLeft (7, #"0", Int.toString eccTicks)
      val argpStr = formatFixedWidth (ctx, 8, 4, #argPeriapsisDeg gp)
      val maStr = formatFixedWidth (ctx, 8, 4, #meanAnomalyDeg gp)
      val mmStr = formatFixedWidth (ctx, 11, 8, #meanMotionRevDay gp)
      val revStr = padLeft (5, #" ", Int.toString (#revAtEpoch gp mod 100000))

      val l2Body =
        "2 " ^ idStr ^ " " ^ incStr ^ " " ^ raanStr ^ " " ^ eccStr ^ " " ^
        argpStr ^ " " ^ maStr ^ " " ^ mmStr ^ revStr
      val _ = if size l2Body <> 68 then outOfRange (ctx, "internal TLE line 2 length error") else ()
      val l2 = l2Body ^ Int.toString (tleChecksum l2Body)
    in
      (l1, l2)
    end

  (* ---- CCSDS OMM XML & JSON Parsers ---- *)

  fun xmlLocalEq (elem : Xml.element, target : string) : bool =
    String.map Char.toUpper (#localName (#name elem)) = target

  fun xmlFindChildLocal (elem : Xml.element, localUpper : string) : Xml.element option =
    let
      fun search [] = NONE
        | search (c :: cs) =
            if xmlLocalEq (c, localUpper) then SOME c else search cs
    in
      search (Xml.childElements elem)
    end

  fun xmlFindDescendant (elem : Xml.element, localUpper : string) : Xml.element option =
    case xmlFindChildLocal (elem, localUpper) of
      SOME c => SOME c
    | NONE =>
        let
          fun search [] = NONE
            | search (c :: cs) =
                case xmlFindDescendant (c, localUpper) of
                  SOME found => SOME found
                | NONE => search cs
        in
          search (Xml.childElements elem)
        end

  fun xmlFieldOpt (elem : Xml.element, name : string) : string option =
    case xmlFindDescendant (elem, name) of
      SOME c =>
        let val s = trimStr (Xml.textContent c) in
          if s = "" then NONE else SOME s
        end
    | NONE => NONE

  fun xmlFieldReq (ctx : string, elem : Xml.element, name : string) : string =
    case xmlFieldOpt (elem, name) of
      SOME s => s
    | NONE => missingErr (ctx, "missing OMM XML element <" ^ name ^ ">")

  fun parseSingleOmmXml (ctx, ommElem : Xml.element) : gp_elements =
    let
      val objName = xmlFieldOpt (ommElem, "OBJECT_NAME")
      val intl = case xmlFieldOpt (ommElem, "OBJECT_ID") of SOME s => s | NONE => ""
      val epochStr = xmlFieldReq (ctx, ommElem, "EPOCH")
      val epoch = AstroTime.fromIsoUtc epochStr
        handle AstroError.AstroError {message, ...} => formatErr (ctx, "invalid OMM EPOCH: " ^ message)
      val mm = parseRealStrict (ctx, "MEAN_MOTION", xmlFieldReq (ctx, ommElem, "MEAN_MOTION"))
      val ecc = parseRealStrict (ctx, "ECCENTRICITY", xmlFieldReq (ctx, ommElem, "ECCENTRICITY"))
      val inc = parseRealStrict (ctx, "INCLINATION", xmlFieldReq (ctx, ommElem, "INCLINATION"))
      val raan = parseRealStrict (ctx, "RA_OF_ASC_NODE", xmlFieldReq (ctx, ommElem, "RA_OF_ASC_NODE"))
      val argp = parseRealStrict (ctx, "ARG_OF_PERICENTER", xmlFieldReq (ctx, ommElem, "ARG_OF_PERICENTER"))
      val ma = parseRealStrict (ctx, "MEAN_ANOMALY", xmlFieldReq (ctx, ommElem, "MEAN_ANOMALY"))

      val ephemType = case xmlFieldOpt (ommElem, "EPHEMERIS_TYPE") of
        SOME s => parseIntStrict (ctx, "EPHEMERIS_TYPE", s)
      | NONE => 0
      val clsChar = case xmlFieldOpt (ommElem, "CLASSIFICATION_TYPE") of
        SOME s => if size s >= 1 then String.sub (s, 0) else #"U"
      | NONE => #"U"
      val noradId = case xmlFieldOpt (ommElem, "NORAD_CAT_ID") of
        SOME s => parseIntStrict (ctx, "NORAD_CAT_ID", s)
      | NONE => 0
      val elsetNo = case xmlFieldOpt (ommElem, "ELEMENT_SET_NO") of
        SOME s => parseIntStrict (ctx, "ELEMENT_SET_NO", s)
      | NONE => 999
      val revAtEpoch = case xmlFieldOpt (ommElem, "REV_AT_EPOCH") of
        SOME s => parseIntStrict (ctx, "REV_AT_EPOCH", s)
      | NONE => 0
      val bstar = case xmlFieldOpt (ommElem, "BSTAR") of
        SOME s => parseRealStrict (ctx, "BSTAR", s)
      | NONE => 0.0
      val ndot = case xmlFieldOpt (ommElem, "MEAN_MOTION_DOT") of
        SOME s => parseRealStrict (ctx, "MEAN_MOTION_DOT", s)
      | NONE => 0.0
      val nddot = case xmlFieldOpt (ommElem, "MEAN_MOTION_DDOT") of
        SOME s => parseRealStrict (ctx, "MEAN_MOTION_DDOT", s)
      | NONE => 0.0
    in
      {
        objectName = objName,
        noradId = noradId,
        classification = clsChar,
        intlDesignator = intl,
        epoch = epoch,
        meanMotionDot = ndot,
        meanMotionDdot = nddot,
        bstar = bstar,
        ephemerisType = ephemType,
        elementSetNo = elsetNo,
        inclinationDeg = inc,
        raanDeg = raan,
        eccentricity = ecc,
        argPeriapsisDeg = argp,
        meanAnomalyDeg = ma,
        meanMotionRevDay = mm,
        revAtEpoch = revAtEpoch
      }
    end

  fun parseOmmXml (doc : Xml.document) : gp_elements list =
    let
      val ctx = "AstroOrbit.parseOmmXml"
      val root = #root doc
      fun collectOmm (elem, acc) =
        if xmlLocalEq (elem, "OMM") then elem :: acc
        else List.foldl collectOmm acc (Xml.childElements elem)
      val ommElems = List.rev (collectOmm (root, []))
    in
      case ommElems of
        [] => formatErr (ctx, "no <omm> elements found in XML document")
      | _ => List.map (fn e => parseSingleOmmXml (ctx, e)) ommElems
    end

  fun jsonRealOpt (ctx, field, obj, key) =
    case Json.getField (key, obj) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME (Json.Number s) => SOME (parseRealStrict (ctx, field, s))
    | SOME (Json.String s) => SOME (parseRealStrict (ctx, field, s))
    | SOME _ => formatErr (ctx, "expected numeric JSON field " ^ key)

  fun jsonRealReq (ctx, obj, key) =
    case jsonRealOpt (ctx, key, obj, key) of
      SOME r => r
    | NONE => missingErr (ctx, "missing OMM JSON field " ^ key)

  fun jsonIntOpt (ctx, obj, key) =
    case Json.getField (key, obj) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME (v as Json.Number s) =>
        (case Json.toInt v of
          SOME i => SOME i
        | NONE => SOME (Real.round (parseRealStrict (ctx, key, s))))
    | SOME (Json.String s) => SOME (parseIntStrict (ctx, key, s))
    | SOME _ => formatErr (ctx, "expected integer JSON field " ^ key)

  fun jsonStrOpt (ctx, obj, key) =
    case Json.getField (key, obj) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME (Json.String s) =>
        let val t = trimStr s in if t = "" then NONE else SOME t end
    | SOME _ => formatErr (ctx, "expected string JSON field " ^ key)

  fun parseSingleOmmJson (ctx, obj : Json.value) : gp_elements =
    let
      val _ =
        case obj of
          Json.Object _ => ()
        | _ => formatErr (ctx, "OMM JSON entry must be an object")
      val objName = jsonStrOpt (ctx, obj, "OBJECT_NAME")
      val intl = case jsonStrOpt (ctx, obj, "OBJECT_ID") of SOME s => s | NONE => ""
      val epochStr = case jsonStrOpt (ctx, obj, "EPOCH") of
        SOME s => s
      | NONE => missingErr (ctx, "missing OMM JSON field EPOCH")
      val epoch = AstroTime.fromIsoUtc epochStr
        handle AstroError.AstroError {message, ...} => formatErr (ctx, "invalid OMM EPOCH: " ^ message)
      val mm = jsonRealReq (ctx, obj, "MEAN_MOTION")
      val ecc = jsonRealReq (ctx, obj, "ECCENTRICITY")
      val inc = jsonRealReq (ctx, obj, "INCLINATION")
      val raan = jsonRealReq (ctx, obj, "RA_OF_ASC_NODE")
      val argp = jsonRealReq (ctx, obj, "ARG_OF_PERICENTER")
      val ma = jsonRealReq (ctx, obj, "MEAN_ANOMALY")
      val ephemType = Option.getOpt (jsonIntOpt (ctx, obj, "EPHEMERIS_TYPE"), 0)
      val clsChar = case jsonStrOpt (ctx, obj, "CLASSIFICATION_TYPE") of
        SOME s => String.sub (s, 0)
      | NONE => #"U"
      val noradId = Option.getOpt (jsonIntOpt (ctx, obj, "NORAD_CAT_ID"), 0)
      val elsetNo = Option.getOpt (jsonIntOpt (ctx, obj, "ELEMENT_SET_NO"), 999)
      val revAtEpoch = Option.getOpt (jsonIntOpt (ctx, obj, "REV_AT_EPOCH"), 0)
      val bstar = Option.getOpt (jsonRealOpt (ctx, "BSTAR", obj, "BSTAR"), 0.0)
      val ndot = Option.getOpt (jsonRealOpt (ctx, "MEAN_MOTION_DOT", obj, "MEAN_MOTION_DOT"), 0.0)
      val nddot = Option.getOpt (jsonRealOpt (ctx, "MEAN_MOTION_DDOT", obj, "MEAN_MOTION_DDOT"), 0.0)
    in
      {
        objectName = objName,
        noradId = noradId,
        classification = clsChar,
        intlDesignator = intl,
        epoch = epoch,
        meanMotionDot = ndot,
        meanMotionDdot = nddot,
        bstar = bstar,
        ephemerisType = ephemType,
        elementSetNo = elsetNo,
        inclinationDeg = inc,
        raanDeg = raan,
        eccentricity = ecc,
        argPeriapsisDeg = argp,
        meanAnomalyDeg = ma,
        meanMotionRevDay = mm,
        revAtEpoch = revAtEpoch
      }
    end

  fun parseOmmJson (v : Json.value) : gp_elements list =
    let
      val ctx = "AstroOrbit.parseOmmJson"
    in
      case v of
        Json.Object _ => [parseSingleOmmJson (ctx, v)]
      | Json.Array xs => List.map (fn item => parseSingleOmmJson (ctx, item)) xs
      | _ => formatErr (ctx, "expected JSON object or array for OMM")
    end

  (* ---- Vallado (2006) AIAA-2006-6753 SGP4 / SDP4 ---- *)

  fun gravConsts grav =
    case grav of
      Sgp4Wgs72 =>
        let
          val mu = 398600.8
          val rEarth = 6378.135
          val xke = 60.0 / Math.sqrt (rEarth * rEarth * rEarth / mu)
          val j2 = 0.001082616
          val j3 = ~0.00000253881
          val j4 = ~0.00000165597
        in
          {
            mu = mu,
            radiusearthkm = rEarth,
            xke = xke,
            tumin = 1.0 / xke,
            j2 = j2,
            j3 = j3,
            j4 = j4,
            j3oj2 = j3 / j2
          }
        end
    | Sgp4Wgs84 =>
        let
          val mu = 398600.5
          val rEarth = 6378.137
          val xke = 60.0 / Math.sqrt (rEarth * rEarth * rEarth / mu)
          val j2 = 0.00108262998905
          val j3 = ~0.00000253215306
          val j4 = ~0.00000161098761
        in
          {
            mu = mu,
            radiusearthkm = rEarth,
            xke = xke,
            tumin = 1.0 / xke,
            j2 = j2,
            j3 = j3,
            j4 = j4,
            j3oj2 = j3 / j2
          }
        end

  (* Vallado IAU-82 GMST (matching SGP4.cpp gstime) *)
  fun gstime82 (jd1, jd2) =
    let
      val tut1 = ((jd1 - 2451545.0) + jd2) / 36525.0
      val temp =
        ~6.2e~6 * tut1 * tut1 * tut1 +
        0.093104 * tut1 * tut1 +
        (876600.0 * 3600.0 + 8640184.812866) * tut1 +
        67310.54841
    in
      wrap0To2Pi (temp * degToRad / 240.0)
    end

  fun dpper (sat : sgp4_sat, t, inclp0, ep0, nodep0, argpp0, mp0) =
    let
      val zns = 1.19459e~5
      val zes = 0.01675
      val znl = 1.5835218e~4
      val zel = 0.05490

      val zm1 = #zmos sat + zns * t
      val zf1 = zm1 + 2.0 * zes * Math.sin zm1
      val sinzf1 = Math.sin zf1
      val f2s = 0.5 * sinzf1 * sinzf1 - 0.25
      val f3s = ~0.5 * sinzf1 * Math.cos zf1
      val ses = #se2 sat * f2s + #se3 sat * f3s
      val sis = #si2 sat * f2s + #si3 sat * f3s
      val sls = #sl2 sat * f2s + #sl3 sat * f3s + #sl4 sat * sinzf1
      val sghs = #sgh2 sat * f2s + #sgh3 sat * f3s + #sgh4 sat * sinzf1
      val shs = #sh2 sat * f2s + #sh3 sat * f3s

      val zm2 = #zmol sat + znl * t
      val zf2 = zm2 + 2.0 * zel * Math.sin zm2
      val sinzf2 = Math.sin zf2
      val f2l = 0.5 * sinzf2 * sinzf2 - 0.25
      val f3l = ~0.5 * sinzf2 * Math.cos zf2
      val sel = #ee2 sat * f2l + #e3 sat * f3l
      val sil = #xi2 sat * f2l + #xi3 sat * f3l
      val sll = #xl2 sat * f2l + #xl3 sat * f3l + #xl4 sat * sinzf2
      val sghl = #xgh2 sat * f2l + #xgh3 sat * f3l + #xgh4 sat * sinzf2
      val shl = #xh2 sat * f2l + #xh3 sat * f3l

      val pe = ses + sel - #peo sat
      val pinc = sis + sil - #pinco sat
      val pl = sls + sll - #plo sat
      val pgh = sghs + sghl - #pgho sat
      val ph = shs + shl - #pho sat

      val inclp = inclp0 + pinc
      val ep = ep0 + pe
      val sinip = Math.sin inclp
      val cosip = Math.cos inclp
    in
      if inclp >= 0.2 then
        let
          val ph' = ph / sinip
          val pgh' = pgh - cosip * ph'
        in
          (inclp, ep, nodep0 + ph', argpp0 + pgh', mp0 + pl)
        end
      else
        let
          val sinop = Math.sin nodep0
          val cosop = Math.cos nodep0
          val alfdp0 = sinip * sinop
          val betdp0 = sinip * cosop
          val dalf = ph * cosop + pinc * cosip * sinop
          val dbet = ~ph * sinop + pinc * cosip * cosop
          val alfdp = alfdp0 + dalf
          val betdp = betdp0 + dbet
          val nodep1 = wrap0To2Pi nodep0
          val xls0 = mp0 + argpp0 + cosip * nodep1
          val dls = pl + pgh - pinc * nodep1 * sinip
          val xls = xls0 + dls
          val xnoh = nodep1
          val nodep2 = wrap0To2Pi (Math.atan2 (alfdp, betdp))
          val nodep =
            if Real.abs (xnoh - nodep2) > pi then
              if nodep2 < xnoh then nodep2 + twoPi else nodep2 - twoPi
            else nodep2
          val mp = mp0 + pl
          val argpp = xls - mp - cosip * nodep
        in
          (inclp, ep, nodep, argpp, mp)
        end
    end

  fun dscom (epochDay, ep, argpp, tc, inclp, nodep, np) =
    let
      val zes = 0.01675
      val zel = 0.05490
      val c1ss = 2.9864797e~6
      val c1l = 4.7968065e~7
      val zsinis = 0.39785416
      val zcosis = 0.91744867
      val zcosgs = 0.1945905
      val zsings = ~0.98088458

      val nm = np
      val em = ep
      val snodm = Math.sin nodep
      val cnodm = Math.cos nodep
      val sinomm = Math.sin argpp
      val cosomm = Math.cos argpp
      val sinim = Math.sin inclp
      val cosim = Math.cos inclp
      val emsq = em * em
      val betasq = 1.0 - emsq
      val rtemsq = Math.sqrt betasq

      val day = epochDay + 18261.5 * tc
      val xnodce = wrap0To2Pi (4.5236020 - 9.2422029e~4 * day)
      val stem = Math.sin xnodce
      val ctem = Math.cos xnodce
      val zcosil = 0.91375164 - 0.03568096 * ctem
      val zsinil = Math.sqrt (1.0 - zcosil * zcosil)
      val zsinhl = 0.089683511 * stem / zsinil
      val zcoshl = Math.sqrt (1.0 - zsinhl * zsinhl)
      val gam = 5.8351514 + 0.0019443680 * day
      val zx0 = 0.39785416 * stem / zsinil
      val zy = zcoshl * ctem + 0.91744867 * zsinhl * stem
      val zx = gam + Math.atan2 (zx0, zy) - xnodce
      val zcosgl = Math.cos zx
      val zsingl = Math.sin zx

      fun calcPass (zcosg, zsing, zcosi, zsini, zcosh, zsinh, cc, xnoi) =
        let
          val a1 = zcosg * zcosh + zsing * zcosi * zsinh
          val a3 = ~zsing * zcosh + zcosg * zcosi * zsinh
          val a7 = ~zcosg * zsinh + zsing * zcosi * zcosh
          val a8 = zsing * zsini
          val a9 = zsing * zsinh + zcosg * zcosi * zcosh
          val a10 = zcosg * zsini
          val a2 = cosim * a7 + sinim * a8
          val a4 = cosim * a9 + sinim * a10
          val a5 = ~sinim * a7 + cosim * a8
          val a6 = ~sinim * a9 + cosim * a10

          val x1 = a1 * cosomm + a2 * sinomm
          val x2 = a3 * cosomm + a4 * sinomm
          val x3 = ~a1 * sinomm + a2 * cosomm
          val x4 = ~a3 * sinomm + a4 * cosomm
          val x5 = a5 * sinomm
          val x6 = a6 * sinomm
          val x7 = a5 * cosomm
          val x8 = a6 * cosomm

          val z31 = 12.0 * x1 * x1 - 3.0 * x3 * x3
          val z32 = 24.0 * x1 * x2 - 6.0 * x3 * x4
          val z33 = 12.0 * x2 * x2 - 3.0 * x4 * x4
          val z1 = 3.0 * (a1 * a1 + a2 * a2) + z31 * emsq
          val z2 = 6.0 * (a1 * a3 + a2 * a4) + z32 * emsq
          val z3 = 3.0 * (a3 * a3 + a4 * a4) + z33 * emsq
          val z11 = ~6.0 * a1 * a5 + emsq * (~24.0 * x1 * x7 - 6.0 * x3 * x5)
          val z12 = ~6.0 * (a1 * a6 + a3 * a5) + emsq * (~24.0 * (x2 * x7 + x1 * x8) - 6.0 * (x3 * x6 + x4 * x5))
          val z13 = ~6.0 * a3 * a6 + emsq * (~24.0 * x2 * x8 - 6.0 * x4 * x6)
          val z21 = 6.0 * a2 * a5 + emsq * (24.0 * x1 * x5 - 6.0 * x3 * x7)
          val z22 = 6.0 * (a4 * a5 + a2 * a6) + emsq * (24.0 * (x2 * x5 + x1 * x6) - 6.0 * (x4 * x7 + x3 * x8))
          val z23 = 6.0 * a4 * a6 + emsq * (24.0 * x2 * x6 - 6.0 * x4 * x8)
          val z1' = z1 + z1 + betasq * z31
          val z2' = z2 + z2 + betasq * z32
          val z3' = z3 + z3 + betasq * z33
          val s3 = cc * xnoi
          val s2 = ~0.5 * s3 / rtemsq
          val s4 = s3 * rtemsq
          val s1 = ~15.0 * em * s4
          val s5 = x1 * x3 + x2 * x4
          val s6 = x2 * x3 + x1 * x4
          val s7 = x2 * x4 - x1 * x3
        in
          {
            s1 = s1, s2 = s2, s3 = s3, s4 = s4, s5 = s5, s6 = s6, s7 = s7,
            z1 = z1', z2 = z2', z3 = z3',
            z11 = z11, z12 = z12, z13 = z13,
            z21 = z21, z22 = z22, z23 = z23,
            z31 = z31, z32 = z32, z33 = z33
          }
        end

      val xnoi = 1.0 / nm
      val sol = calcPass (zcosgs, zsings, zcosis, zsinis, cnodm, snodm, c1ss, xnoi)
      val zcoshl' = zcoshl * cnodm + zsinhl * snodm
      val zsinhl' = snodm * zcoshl - cnodm * zsinhl
      val lun = calcPass (zcosgl, zsingl, zcosil, zsinil, zcoshl', zsinhl', c1l, xnoi)

      val zmol = wrap0To2Pi (4.7199672 + 0.22997150 * day - gam)
      val zmos = wrap0To2Pi (6.2565837 + 0.017201977 * day)

      (* Solar terms *)
      val se2 = 2.0 * #s1 sol * #s6 sol
      val se3 = 2.0 * #s1 sol * #s7 sol
      val si2 = 2.0 * #s2 sol * #z12 sol
      val si3 = 2.0 * #s2 sol * (#z13 sol - #z11 sol)
      val sl2 = ~2.0 * #s3 sol * #z2 sol
      val sl3 = ~2.0 * #s3 sol * (#z3 sol - #z1 sol)
      val sl4 = ~2.0 * #s3 sol * (~21.0 - 9.0 * emsq) * zes
      val sgh2 = 2.0 * #s4 sol * #z32 sol
      val sgh3 = 2.0 * #s4 sol * (#z33 sol - #z31 sol)
      val sgh4 = ~18.0 * #s4 sol * zes
      val sh2 = ~2.0 * #s2 sol * #z22 sol
      val sh3 = ~2.0 * #s2 sol * (#z23 sol - #z21 sol)

      (* Lunar terms *)
      val ee2 = 2.0 * #s1 lun * #s6 lun
      val e3 = 2.0 * #s1 lun * #s7 lun
      val xi2 = 2.0 * #s2 lun * #z12 lun
      val xi3 = 2.0 * #s2 lun * (#z13 lun - #z11 lun)
      val xl2 = ~2.0 * #s3 lun * #z2 lun
      val xl3 = ~2.0 * #s3 lun * (#z3 lun - #z1 lun)
      val xl4 = ~2.0 * #s3 lun * (~21.0 - 9.0 * emsq) * zel
      val xgh2 = 2.0 * #s4 lun * #z32 lun
      val xgh3 = 2.0 * #s4 lun * (#z33 lun - #z31 lun)
      val xgh4 = ~18.0 * #s4 lun * zel
      val xh2 = ~2.0 * #s2 lun * #z22 lun
      val xh3 = ~2.0 * #s2 lun * (#z23 lun - #z21 lun)

      (* Initial epoch lunar-solar values peo..pho at t = 0 (dpper init = 'y') *)
      val zf1 = zmos + 2.0 * zes * Math.sin zmos
      val sinzf1 = Math.sin zf1
      val f2s = 0.5 * sinzf1 * sinzf1 - 0.25
      val f3s = ~0.5 * sinzf1 * Math.cos zf1
      val zf2 = zmol + 2.0 * zel * Math.sin zmol
      val sinzf2 = Math.sin zf2
      val f2l = 0.5 * sinzf2 * sinzf2 - 0.25
      val f3l = ~0.5 * sinzf2 * Math.cos zf2

      val peo = (se2 * f2s + se3 * f3s) + (ee2 * f2l + e3 * f3l)
      val pinco = (si2 * f2s + si3 * f3s) + (xi2 * f2l + xi3 * f3l)
      val plo = (sl2 * f2s + sl3 * f3s + sl4 * sinzf1) + (xl2 * f2l + xl3 * f3l + xl4 * sinzf2)
      val pgho = (sgh2 * f2s + sgh3 * f3s + sgh4 * sinzf1) + (xgh2 * f2l + xgh3 * f3l + xgh4 * sinzf2)
      val pho = (sh2 * f2s + sh3 * f3s) + (xh2 * f2l + xh3 * f3l)
    in
      {
        snodm = snodm, cnodm = cnodm, sinim = sinim, cosim = cosim,
        sinomm = sinomm, cosomm = cosomm, day = day, em = em, emsq = emsq,
        gam = gam, rtemsq = rtemsq, nm = nm,
        peo = peo, pinco = pinco, plo = plo, pgho = pgho, pho = pho,
        sol = sol, lun = lun,
        zmol = zmol, zmos = zmos,
        se2 = se2, se3 = se3, si2 = si2, si3 = si3,
        sl2 = sl2, sl3 = sl3, sl4 = sl4,
        sgh2 = sgh2, sgh3 = sgh3, sgh4 = sgh4,
        sh2 = sh2, sh3 = sh3,
        ee2 = ee2, e3 = e3, xi2 = xi2, xi3 = xi3,
        xl2 = xl2, xl3 = xl3, xl4 = xl4,
        xgh2 = xgh2, xgh3 = xgh3, xgh4 = xgh4,
        xh2 = xh2, xh3 = xh3
      }
    end

  fun dsinit (xke, cosim, emsq, argpo, s1, s2, s3, s4, s5, sinim, ss1, ss2, ss3, ss4, ss5,
              sz1, sz3, sz11, sz13, sz21, sz23, sz31, sz33, t, tc, gsto, mo, mdot, no,
              nodeo, nodedot, xpidot, z1, z3, z11, z13, z21, z23, z31, z33, ecco, eccsq) =
    let
      val q22 = 1.7891679e~6
      val q31 = 2.1460748e~6
      val q33 = 2.2123015e~7
      val root22 = 1.7891679e~6
      val root44 = 7.3636953e~9
      val root54 = 2.1765803e~9
      val rptim = 4.37526908801129966e~3
      val root32 = 3.7393792e~7
      val root52 = 1.1428639e~7
      val x2o3 = 2.0 / 3.0
      val znl = 1.5835218e~4
      val zns = 1.19459e~5

      val ses = ss1 * zns * ss5
      val sis = ss2 * zns * (sz11 + sz13)
      val sls = ~zns * ss3 * (sz1 + sz3 - 14.0 - 6.0 * emsq)
      val sghs = ss4 * zns * (sz31 + sz33 - 6.0)
      val shs0 = ~zns * ss2 * (sz21 + sz23)
      val sh0 = ~znl * s2 * (z21 + z23)
      val inclm = Math.atan2 (sinim, cosim)
      val (shs1, sh1) =
        if inclm < 5.2359877e~2 orelse inclm > pi - 5.2359877e~2 then (0.0, 0.0)
        else (shs0, sh0)
      val shsDiv = if not (Real.== (sinim, 0.0)) then shs1 / sinim else shs1
      val sgs = sghs - cosim * shsDiv
      val dedt = ses + s1 * znl * s5
      val didt = sis + s2 * znl * (z11 + z13)
      val dmdt = sls - znl * s3 * (z1 + z3 - 14.0 - 6.0 * emsq)
      val sghl = s4 * znl * (z31 + z33 - 6.0)
      val domdt' =
        if not (Real.== (sinim, 0.0)) then sgs + sghl - (cosim / sinim) * sh1
        else sgs + sghl
      val dnodt' =
        if not (Real.== (sinim, 0.0)) then shsDiv + sh1 / sinim
        else 0.0
      val theta = wrap0To2Pi (gsto + tc * rptim)
      val em = ecco + dedt * t
      val emsq' = em * em
      val inclm' = inclm + didt * t
      val xm = mo + mdot * t
      val omgasm = argpo + domdt' * t
      val xnodes = nodeo + dnodt' * t

      (* Initialize resonance *)
      val irez =
        if no < 0.0052359877 andalso no > 0.0034906585 then 1
        else if no >= 8.26e~3 andalso no <= 9.24e~3 andalso em >= 0.5 then 2
        else 0

      val aonv = Math.pow (no / xke, x2o3)
    in
      if irez = 0 then
        {
          irez = 0, d2201 = 0.0, d2211 = 0.0, d3210 = 0.0, d3222 = 0.0,
          d4410 = 0.0, d4422 = 0.0, d5220 = 0.0, d5232 = 0.0,
          d5421 = 0.0, d5433 = 0.0,
          dedt = dedt, didt = didt, dmdt = dmdt, dnodt = dnodt', domdt = domdt',
          del1 = 0.0, del2 = 0.0, del3 = 0.0,
          xfact = 0.0, xlamo = 0.0, xli = 0.0, xni = 0.0
        }
      else if irez = 2 then
        let
          val cosisq = cosim * cosim
          val emo = em
          val em = ecco
          val emsqo = emsq'
          val emsq2 = eccsq
          val eoc = em * emsq2
          val g201 = ~0.306 - (em - 0.64) * 0.440
          val (g211, g310, g322, g410, g422, g520) =
            if em <= 0.65 then
              (3.616 - 13.247 * em + 16.290 * emsq2,
               ~19.302 + 117.390 * em - 228.419 * emsq2 + 156.591 * eoc,
               ~18.9068 + 109.7927 * em - 214.6334 * emsq2 + 146.5816 * eoc,
               ~41.122 + 242.694 * em - 471.094 * emsq2 + 313.953 * eoc,
               ~146.407 + 841.880 * em - 1629.014 * emsq2 + 1083.435 * eoc,
               ~532.114 + 3017.977 * em - 5740.032 * emsq2 + 3708.276 * eoc)
            else
              (~72.099 + 331.819 * em - 508.738 * emsq2 + 266.724 * eoc,
               ~346.844 + 1582.851 * em - 2415.925 * emsq2 + 1246.113 * eoc,
               ~342.585 + 1554.908 * em - 2366.899 * emsq2 + 1215.972 * eoc,
               ~1052.797 + 4758.686 * em - 7193.992 * emsq2 + 3651.957 * eoc,
               ~3581.690 + 16178.110 * em - 24462.770 * emsq2 + 12422.520 * eoc,
               if em < 0.715 then 1464.74 - 4664.75 * em + 3763.64 * emsq2
               else ~5149.66 + 29936.92 * em - 54087.36 * emsq2 + 31324.56 * eoc)
          val (g533, g521, g532) =
            if em < 0.7 then
              (~919.22770 + 4988.6100 * em - 9064.7700 * emsq2 + 5542.21 * eoc,
               ~822.71072 + 4568.6173 * em - 8491.4146 * emsq2 + 5337.524 * eoc,
               ~853.66600 + 4690.2500 * em - 8624.7700 * emsq2 + 5341.4 * eoc)
            else
              (~37995.780 + 161616.52 * em - 229838.20 * emsq2 + 109377.94 * eoc,
               ~51752.104 + 218913.95 * em - 309468.16 * emsq2 + 146349.42 * eoc,
               ~40023.880 + 170470.89 * em - 242699.48 * emsq2 + 115605.82 * eoc)
          val sini2 = sinim * sinim
          val f220 = 0.75 * (1.0 + 2.0 * cosim + cosisq)
          val f221 = 1.5 * sini2
          val f321 = 1.875 * sinim * (1.0 - 2.0 * cosim - 3.0 * cosisq)
          val f322 = ~1.875 * sinim * (1.0 + 2.0 * cosim - 3.0 * cosisq)
          val f441 = 35.0 * sini2 * f220
          val f442 = 39.3750 * sini2 * sini2
          val f522 = 9.84375 * sinim * (sini2 * (1.0 - 2.0 * cosim - 5.0 * cosisq) + 0.33333333 * (~2.0 + 4.0 * cosim + 6.0 * cosisq))
          val f523 = sinim * (4.92187512 * sini2 * (~2.0 - 4.0 * cosim + 10.0 * cosisq) + 6.56250012 * (1.0 + 2.0 * cosim - 3.0 * cosisq))
          val f542 = 29.53125 * sinim * (2.0 - 8.0 * cosim + cosisq * (~12.0 + 8.0 * cosim + 10.0 * cosisq))
          val f543 = 29.53125 * sinim * (~2.0 - 8.0 * cosim + cosisq * (12.0 + 8.0 * cosim - 10.0 * cosisq))
          val xno2 = no * no
          val ainv2 = aonv * aonv
          val temp1 = 3.0 * xno2 * ainv2
          val temp = temp1 * root22
          val d2201 = temp * f220 * g201
          val d2211 = temp * f221 * g211
          val temp1' = temp1 * aonv
          val temp' = temp1' * root32
          val d3210 = temp' * f321 * g310
          val d3222 = temp' * f322 * g322
          val temp1'' = temp1' * aonv
          val temp'' = 2.0 * temp1'' * root44
          val d4410 = temp'' * f441 * g410
          val d4422 = temp'' * f442 * g422
          val temp1''' = temp1'' * aonv
          val temp''' = temp1''' * root52
          val d5220 = temp''' * f522 * g520
          val d5232 = temp''' * f523 * g532
          val temp'''' = 2.0 * temp1''' * root54
          val d5421 = temp'''' * f542 * g521
          val d5433 = temp'''' * f543 * g533
          val xlamo = wrap0To2Pi (mo + nodeo + nodeo - theta - theta)
          val xfact = mdot + dmdt + 2.0 * (nodedot + dnodt' - rptim) - no
          val _ = (emo, emsqo, inclm', xm, omgasm, xnodes)
        in
          {
            irez = 2,
            d2201 = d2201, d2211 = d2211, d3210 = d3210, d3222 = d3222,
            d4410 = d4410, d4422 = d4422, d5220 = d5220, d5232 = d5232,
            d5421 = d5421, d5433 = d5433,
            dedt = dedt, didt = didt, dmdt = dmdt, dnodt = dnodt', domdt = domdt',
            del1 = 0.0, del2 = 0.0, del3 = 0.0,
            xfact = xfact, xlamo = xlamo, xli = xlamo, xni = no
          }
        end
      else
        let
          (* Synchronous resonance irez = 1 *)
          val xlamo = wrap0To2Pi (mo + nodeo + argpo - theta)
          val bfact = mdot + xpidot - rptim + dmdt + domdt' + dnodt' - no
          val g200 = 1.0 + emsq' * (~2.5 + 0.8125 * emsq')
          val g310 = 1.0 + 2.0 * emsq'
          val g300 = 1.0 + emsq' * (~6.0 + 6.60937 * emsq')
          val f220 = 0.75 * (1.0 + cosim) * (1.0 + cosim)
          val f311 = 0.9375 * sinim * sinim * (1.0 + 3.0 * cosim) - 0.75 * (1.0 + cosim)
          val f330 = 1.0 + cosim
          val f330' = 1.875 * f330 * f330 * f330
          val del1s = 3.0 * no * no * aonv * aonv
          val del2s = 2.0 * del1s * f220 * g200 * q22
          val del3s = 3.0 * del1s * f330' * g300 * q33 * aonv
          val del1f = del1s * f311 * g310 * q31 * aonv
        in
          {
            irez = 1,
            d2201 = 0.0, d2211 = 0.0, d3210 = 0.0, d3222 = 0.0,
            d4410 = 0.0, d4422 = 0.0, d5220 = 0.0, d5232 = 0.0,
            d5421 = 0.0, d5433 = 0.0,
            dedt = dedt, didt = didt, dmdt = dmdt, dnodt = dnodt', domdt = domdt',
            del1 = del1f, del2 = del2s, del3 = del3s,
            xfact = bfact, xlamo = xlamo, xli = xlamo, xni = no
          }
        end
    end

  fun dspace (sat : sgp4_sat, tc, em0, argpm0, inclm0, mm0, xnode0, no) =
    let
      val fasx2 = 0.13130908
      val fasx4 = 2.8843198
      val fasx6 = 0.37448087
      val g22 = 5.7686396
      val g32 = 0.95240898
      val g44 = 1.8014998
      val g52 = 1.0508330
      val g54 = 4.4108898
      val rptim = 4.37526908801129966e~3
      val stepp = 720.0
      val stepn = ~720.0
      val step2 = 259200.0

      val em = em0 + #dedt sat * tc
      val inclm = inclm0 + #didt sat * tc
      val argpm = argpm0 + #domdt sat * tc
      val xnode = xnode0 + #dnodt sat * tc
      val mm = mm0 + #dmdt sat * tc
      val irez = #irez sat
    in
      if irez = 0 then
        (em, inclm, argpm, xnode, mm, no, 0.0)
      else
        let
          val delt = if tc >= 0.0 then stepp else stepn

          fun evalDeriv (xli, xni, atime) =
            if irez = 1 then
              let
                val xndot1 =
                  #del1 sat * Math.sin (xli - fasx2) +
                  #del2 sat * Math.sin (2.0 * (xli - fasx4)) +
                  #del3 sat * Math.sin (3.0 * (xli - fasx6))
                val xldot1 = xni + #xfact sat
                val xnddt1 =
                  #del1 sat * Math.cos (xli - fasx2) +
                  2.0 * #del2 sat * Math.cos (2.0 * (xli - fasx4)) +
                  3.0 * #del3 sat * Math.cos (3.0 * (xli - fasx6))
              in
                (xndot1, xldot1, xnddt1 * xldot1)
              end
            else
              let
                val xomi = #argpo sat + #argpdot sat * atime
                val x2omi = xomi + xomi
                val x2li = xli + xli
                val xndot2 =
                  #d2201 sat * Math.sin (x2omi + xli - g22) +
                  #d2211 sat * Math.sin (xli - g22) +
                  #d3210 sat * Math.sin (xomi + xli - g32) +
                  #d3222 sat * Math.sin (~xomi + xli - g32) +
                  #d4410 sat * Math.sin (x2omi + x2li - g44) +
                  #d4422 sat * Math.sin (x2li - g44) +
                  #d5220 sat * Math.sin (xomi + xli - g52) +
                  #d5232 sat * Math.sin (~xomi + xli - g52) +
                  #d5421 sat * Math.sin (xomi + x2li - g54) +
                  #d5433 sat * Math.sin (~xomi + x2li - g54)
                val xldot2 = xni + #xfact sat
                val xnddt2 =
                  #d2201 sat * Math.cos (x2omi + xli - g22) +
                  #d2211 sat * Math.cos (xli - g22) +
                  #d3210 sat * Math.cos (xomi + xli - g32) +
                  #d3222 sat * Math.cos (~xomi + xli - g32) +
                  #d5220 sat * Math.cos (xomi + xli - g52) +
                  #d5232 sat * Math.cos (~xomi + xli - g52) +
                  2.0 * (
                    #d4410 sat * Math.cos (x2omi + x2li - g44) +
                    #d4422 sat * Math.cos (x2li - g44) +
                    #d5421 sat * Math.cos (xomi + x2li - g54) +
                    #d5433 sat * Math.cos (~xomi + x2li - g54))
              in
                (xndot2, xldot2, xnddt2 * xldot2)
              end

          fun integrate (atime, xli, xni) =
            let
              val (xndot, xldot, xnddt) = evalDeriv (xli, xni, atime)
              val iretn =
                if Real.abs (tc - atime) >= stepp then true
                else false
            in
              if iretn then
                let
                  val xli' = xli + xldot * delt + xndot * step2
                  val xni' = xni + xndot * delt + xnddt * step2
                in
                  integrate (atime + delt, xli', xni')
                end
              else
                let
                  val ft = tc - atime
                  val xl = xli + xldot * ft + xndot * ft * ft * 0.5
                  val nm = xni + xndot * ft + xnddt * ft * ft * 0.5
                  val theta = wrap0To2Pi (#gsto sat + tc * rptim)
                  val mm' =
                    if irez = 1 then xl - xnode - argpm + theta
                    else xl - 2.0 * xnode + 2.0 * theta
                  val dndt = nm - no
                  val nm' = no + dndt
                in
                  (em, inclm, argpm, xnode, mm', nm', dndt)
                end
            end
        in
          integrate (0.0, #xli sat, #xni sat)
        end
    end

  fun initSgp4 (grav, gp : gp_elements) : sgp4_sat =
    let
      val ctx = "AstroOrbit.initSgp4"
      val gc = gravConsts grav
      val mu = #mu gc
      val radiusearthkm = #radiusearthkm gc
      val xke = #xke gc
      val tumin = #tumin gc
      val j2 = #j2 gc
      val j3 = #j3 gc
      val j4 = #j4 gc
      val j3oj2 = #j3oj2 gc

      val xpdotp = 1440.0 / twoPi
      val ecco = ensureNonNeg (ctx, "eccentricity", #eccentricity gp)
      val _ = if ecco >= 1.0 then invalidArg (ctx, "SGP4 eccentricity must be < 1.0") else ()
      val mmRevDay = ensurePositive (ctx, "meanMotionRevDay", #meanMotionRevDay gp)
      val incDeg = ensureFinite (ctx, "inclinationDeg", #inclinationDeg gp)
      val _ = if incDeg < 0.0 orelse incDeg > 180.0 then invalidArg (ctx, "inclinationDeg must be in [0, 180]") else ()
      val raanDeg = ensureFinite (ctx, "raanDeg", #raanDeg gp)
      val argpDeg = ensureFinite (ctx, "argPeriapsisDeg", #argPeriapsisDeg gp)
      val maDeg = ensureFinite (ctx, "meanAnomalyDeg", #meanAnomalyDeg gp)
      val bstar = ensureFinite (ctx, "bstar", #bstar gp)
      val mdotIn = ensureFinite (ctx, "meanMotionDot", #meanMotionDot gp)
      val mddotIn = ensureFinite (ctx, "meanMotionDdot", #meanMotionDdot gp)

      val noKozai = mmRevDay / xpdotp
      val inclo = incDeg * degToRad
      val nodeo = raanDeg * degToRad
      val argpo = argpDeg * degToRad
      val mo = maDeg * degToRad
      val ndot = mdotIn / (xpdotp * 1440.0)
      val nddot = mddotIn / (xpdotp * 1440.0 * 1440.0)

      val utcEpoch = AstroTime.convert AstroTime.defaultContext AstroTime.UTC (#epoch gp)
      val (jd1, jd2) = AstroTime.toJd2 utcEpoch
      val gsto = gstime82 (jd1, jd2)

      (* initl *)
      val x2o3 = 2.0 / 3.0
      val eccsq = ecco * ecco
      val omeosq = 1.0 - eccsq
      val rteosq = Math.sqrt omeosq
      val cosio = Math.cos inclo
      val cosio2 = cosio * cosio
      val ak = Math.pow (xke / noKozai, x2o3)
      val d1 = 0.75 * j2 * (3.0 * cosio2 - 1.0) / (rteosq * omeosq)
      val del0 = d1 / (ak * ak)
      val adel = ak * (1.0 - del0 * del0 - del0 * (1.0 / 3.0 + 134.0 * del0 * del0 / 81.0))
      val del1 = d1 / (adel * adel)
      val noUnkozai = noKozai / (1.0 + del1)
      val ao = Math.pow (xke / noUnkozai, x2o3)
      val sinio = Math.sin inclo
      val po = ao * omeosq
      val con42 = 1.0 - 5.0 * cosio2
      val con41 = ~con42 - cosio2 - cosio2
      val ainv = 1.0 / ao
      val posq = po * po
      val rp = ao * (1.0 - ecco)
      val _ = ainv
      val _ =
        if rp < 1.0 then
          outOfRange (ctx, "satellite perigee radius < 1.0 Earth radii")
        else ()

      val ss = 78.0 / radiusearthkm + 1.0
      val qzms2ttemp = (120.0 - 78.0) / radiusearthkm
      val qzms2t = qzms2ttemp * qzms2ttemp * qzms2ttemp * qzms2ttemp
      val perige = (rp - 1.0) * radiusearthkm
      val (sfour, qzms24) =
        if perige < 156.0 then
          let
            val s4 = if perige < 98.0 then 20.0 else perige - 78.0
            val qt = (120.0 - s4) / radiusearthkm
          in
            (s4 / radiusearthkm + 1.0, qt * qt * qt * qt)
          end
        else (ss, qzms2t)

      val pinvsq = 1.0 / posq
      val tsi = 1.0 / (ao - sfour)
      val eta = ao * ecco * tsi
      val etasq = eta * eta
      val eeta = ecco * eta
      val psisq = Real.abs (1.0 - etasq)
      val coef = qzms24 * (tsi * tsi * tsi * tsi)
      val coef1 = coef / Math.pow (psisq, 3.5)
      val cc2 = coef1 * noUnkozai * (ao * (1.0 + 1.5 * etasq + eeta * (4.0 + etasq)) +
        0.375 * j2 * tsi / psisq * con41 * (8.0 + 3.0 * etasq * (8.0 + etasq)))
      val cc1 = bstar * cc2
      val cc3 =
        if ecco > 1.0e~4 then ~2.0 * coef * tsi * j3oj2 * noUnkozai * sinio / ecco
        else 0.0
      val x1mth2 = 1.0 - cosio2
      val cc4 = 2.0 * noUnkozai * coef1 * ao * omeosq *
        (eta * (2.0 + 0.5 * etasq) + ecco * (0.5 + 2.0 * etasq) -
         j2 * tsi / (ao * psisq) * (~3.0 * con41 * (1.0 - 2.0 * eeta + etasq * (1.5 - 0.5 * eeta)) +
         0.75 * x1mth2 * (2.0 * etasq - eeta * (1.0 + etasq)) * Math.cos (2.0 * argpo)))
      val cc5 = 2.0 * coef1 * ao * omeosq * (1.0 + 2.75 * (etasq + eeta) + eeta * etasq)
      val cosio4 = cosio2 * cosio2
      val temp1 = 1.5 * j2 * pinvsq * noUnkozai
      val temp2 = 0.5 * temp1 * j2 * pinvsq
      val temp3 = ~0.46875 * j4 * pinvsq * pinvsq * noUnkozai
      val mdot = noUnkozai + 0.5 * temp1 * rteosq * con41 +
        0.0625 * temp2 * rteosq * (13.0 - 78.0 * cosio2 + 137.0 * cosio4)
      val argpdot = ~0.5 * temp1 * con42 +
        0.0625 * temp2 * (7.0 - 114.0 * cosio2 + 395.0 * cosio4) +
        temp3 * (3.0 - 36.0 * cosio2 + 49.0 * cosio4)
      val xhdot1 = ~temp1 * cosio
      val nodedot = xhdot1 + (0.5 * temp2 * (4.0 - 19.0 * cosio2) +
        2.0 * temp3 * (3.0 - 7.0 * cosio2)) * cosio
      val xpidot = argpdot + nodedot
      val omgcof = bstar * cc3 * Math.cos argpo
      val xmcof =
        if ecco > 1.0e~4 then ~x2o3 * coef * bstar / eeta
        else 0.0
      val nodecf = 3.5 * omeosq * xhdot1 * cc1
      val t2cof = 1.5 * cc1
      val xlcof =
        if Real.abs (cosio + 1.0) > 1.5e~12 then
          ~0.25 * j3oj2 * sinio * (3.0 + 5.0 * cosio) / (1.0 + cosio)
        else
          ~0.25 * j3oj2 * sinio * (3.0 + 5.0 * cosio) / 1.5e~12
      val aycof = ~0.5 * j3oj2 * sinio
      val delmotemp = 1.0 + eta * Math.cos mo
      val delmo = delmotemp * delmotemp * delmotemp
      val sinmao = Math.sin mo
      val x7thm1 = 7.0 * cosio2 - 1.0

      val isDeep = (twoPi / noUnkozai) >= 225.0
    in
      if isDeep then
        let
          val epochDay = (jd1 - 2433281.5) + jd2
          val ds = dscom (epochDay, ecco, argpo, 0.0, inclo, nodeo, noUnkozai)
          val sol = #sol ds
          val lun = #lun ds
          val di = dsinit (
            xke, #cosim ds, #emsq ds, argpo,
            #s1 lun, #s2 lun, #s3 lun, #s4 lun, #s5 lun, #sinim ds,
            #s1 sol, #s2 sol, #s3 sol, #s4 sol, #s5 sol,
            #z1 sol, #z3 sol, #z11 sol, #z13 sol, #z21 sol, #z23 sol, #z31 sol, #z33 sol,
            0.0, 0.0, gsto, mo, mdot, noUnkozai,
            nodeo, nodedot, xpidot,
            #z1 lun, #z3 lun, #z11 lun, #z13 lun, #z21 lun, #z23 lun, #z31 lun, #z33 lun,
            ecco, eccsq)
        in
          {
            grav = grav,
            mu = mu, radiusearthkm = radiusearthkm, xke = xke, tumin = tumin,
            j2 = j2, j3 = j3, j4 = j4, j3oj2 = j3oj2,
            epoch = #epoch gp, jdsatepoch1 = jd1, jdsatepoch2 = jd2,
            method = #"d", isimp = 1,
            noUnkozai = noUnkozai, ecco = ecco, inclo = inclo, nodeo = nodeo,
            argpo = argpo, mo = mo, bstar = bstar, ndot = ndot, nddot = nddot,
            aycof = aycof, con41 = con41, cc1 = cc1, cc4 = cc4, cc5 = cc5,
            d2 = 0.0, d3 = 0.0, d4 = 0.0, delmo = delmo, eta = eta,
            argpdot = argpdot, omgcof = omgcof, sinmao = sinmao,
            t2cof = t2cof, t3cof = 0.0, t4cof = 0.0, t5cof = 0.0,
            x1mth2 = x1mth2, x7thm1 = x7thm1, mdot = mdot, nodedot = nodedot,
            xlcof = xlcof, xmcof = xmcof, nodecf = nodecf, gsto = gsto,
            irez = #irez di,
            d2201 = #d2201 di, d2211 = #d2211 di, d3210 = #d3210 di, d3222 = #d3222 di,
            d4410 = #d4410 di, d4422 = #d4422 di, d5220 = #d5220 di, d5232 = #d5232 di,
            d5421 = #d5421 di, d5433 = #d5433 di,
            dedt = #dedt di, didt = #didt di, dmdt = #dmdt di,
            dnodt = #dnodt di, domdt = #domdt di,
            del1 = #del1 di, del2 = #del2 di, del3 = #del3 di,
            e3 = #e3 ds, ee2 = #ee2 ds,
            peo = #peo ds, pgho = #pgho ds, pho = #pho ds, pinco = #pinco ds, plo = #plo ds,
            se2 = #se2 ds, se3 = #se3 ds,
            sgh2 = #sgh2 ds, sgh3 = #sgh3 ds, sgh4 = #sgh4 ds,
            sh2 = #sh2 ds, sh3 = #sh3 ds,
            si2 = #si2 ds, si3 = #si3 ds,
            sl2 = #sl2 ds, sl3 = #sl3 ds, sl4 = #sl4 ds,
            xfact = #xfact di,
            xgh2 = #xgh2 ds, xgh3 = #xgh3 ds, xgh4 = #xgh4 ds,
            xh2 = #xh2 ds, xh3 = #xh3 ds,
            xi2 = #xi2 ds, xi3 = #xi3 ds,
            xl2 = #xl2 ds, xl3 = #xl3 ds, xl4 = #xl4 ds,
            xlamo = #xlamo di, xli = #xli di, xni = #xni di,
            zmol = #zmol ds, zmos = #zmos ds
          }
        end
      else
        let
          val isimp = if rp < (220.0 / radiusearthkm + 1.0) then 1 else 0
          val (d2, d3, d4, t3cof, t4cof, t5cof) =
            if isimp <> 1 then
              let
                val cc1sq = cc1 * cc1
                val d2v = 4.0 * ao * tsi * cc1sq
                val temp = d2v * tsi * cc1 / 3.0
                val d3v = (17.0 * ao + sfour) * temp
                val d4v = 0.5 * temp * ao * tsi * (221.0 * ao + 31.0 * sfour) * cc1
                val t3v = d2v + 2.0 * cc1sq
                val t4v = 0.25 * (3.0 * d3v + cc1 * (12.0 * d2v + 10.0 * cc1sq))
                val t5v = 0.2 * (3.0 * d4v + 12.0 * cc1 * d3v + 6.0 * d2v * d2v + 15.0 * cc1sq * (2.0 * d2v + cc1sq))
              in
                (d2v, d3v, d4v, t3v, t4v, t5v)
              end
            else (0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
        in
          {
            grav = grav,
            mu = mu, radiusearthkm = radiusearthkm, xke = xke, tumin = tumin,
            j2 = j2, j3 = j3, j4 = j4, j3oj2 = j3oj2,
            epoch = #epoch gp, jdsatepoch1 = jd1, jdsatepoch2 = jd2,
            method = #"n", isimp = isimp,
            noUnkozai = noUnkozai, ecco = ecco, inclo = inclo, nodeo = nodeo,
            argpo = argpo, mo = mo, bstar = bstar, ndot = ndot, nddot = nddot,
            aycof = aycof, con41 = con41, cc1 = cc1, cc4 = cc4, cc5 = cc5,
            d2 = d2, d3 = d3, d4 = d4, delmo = delmo, eta = eta,
            argpdot = argpdot, omgcof = omgcof, sinmao = sinmao,
            t2cof = t2cof, t3cof = t3cof, t4cof = t4cof, t5cof = t5cof,
            x1mth2 = x1mth2, x7thm1 = x7thm1, mdot = mdot, nodedot = nodedot,
            xlcof = xlcof, xmcof = xmcof, nodecf = nodecf, gsto = gsto,
            irez = 0,
            d2201 = 0.0, d2211 = 0.0, d3210 = 0.0, d3222 = 0.0,
            d4410 = 0.0, d4422 = 0.0, d5220 = 0.0, d5232 = 0.0,
            d5421 = 0.0, d5433 = 0.0,
            dedt = 0.0, didt = 0.0, dmdt = 0.0, dnodt = 0.0, domdt = 0.0,
            del1 = 0.0, del2 = 0.0, del3 = 0.0,
            e3 = 0.0, ee2 = 0.0,
            peo = 0.0, pgho = 0.0, pho = 0.0, pinco = 0.0, plo = 0.0,
            se2 = 0.0, se3 = 0.0, sgh2 = 0.0, sgh3 = 0.0, sgh4 = 0.0,
            sh2 = 0.0, sh3 = 0.0, si2 = 0.0, si3 = 0.0,
            sl2 = 0.0, sl3 = 0.0, sl4 = 0.0, xfact = 0.0,
            xgh2 = 0.0, xgh3 = 0.0, xgh4 = 0.0, xh2 = 0.0, xh3 = 0.0,
            xi2 = 0.0, xi3 = 0.0, xl2 = 0.0, xl3 = 0.0, xl4 = 0.0,
            xlamo = 0.0, xli = 0.0, xni = 0.0, zmol = 0.0, zmos = 0.0
          }
        end
    end

  fun isDeepSpace (sat : sgp4_sat) = #method sat = #"d"

  fun propagateSgp4Minutes (sat : sgp4_sat, tsinceMin : real) : state =
    let
      val ctx = "AstroOrbit.propagateSgp4Minutes"
      val t = ensureFinite (ctx, "tsinceMin", tsinceMin)
      val x2o3 = 2.0 / 3.0
      val vkmpersec = #radiusearthkm sat * #xke sat / 60.0
      val temp4 = 1.5e~12

      val xmdf = #mo sat + #mdot sat * t
      val argpdf = #argpo sat + #argpdot sat * t
      val nodedf = #nodeo sat + #nodedot sat * t
      val argpm0 = argpdf
      val mm0 = xmdf
      val t2 = t * t
      val nodem0 = nodedf + #nodecf sat * t2
      val tempa0 = 1.0 - #cc1 sat * t
      val tempe0 = #bstar sat * #cc4 sat * t
      val templ0 = #t2cof sat * t2

      val (argpm1, mm1, tempa, tempe, templ) =
        if #isimp sat <> 1 then
          let
            val delomg = #omgcof sat * t
            val delmtemp = 1.0 + #eta sat * Math.cos xmdf
            val delm = #xmcof sat * (delmtemp * delmtemp * delmtemp - #delmo sat)
            val temp = delomg + delm
            val mm' = xmdf + temp
            val argpm' = argpdf - temp
            val t3 = t2 * t
            val t4 = t3 * t
            val tempa' = tempa0 - #d2 sat * t2 - #d3 sat * t3 - #d4 sat * t4
            val tempe' = tempe0 + #bstar sat * #cc5 sat * (Math.sin mm' - #sinmao sat)
            val templ' = templ0 + #t3cof sat * t3 + t4 * (#t4cof sat + t * #t5cof sat)
          in
            (argpm', mm', tempa', tempe', templ')
          end
        else
          (argpm0, mm0, tempa0, tempe0, templ0)

      val (em1, xinc1, argpm2, nodem1, mm2, nm1, dndt) =
        if #method sat = #"d" then
          dspace (sat, t, #ecco sat, argpm1, #inclo sat, mm1, nodem0, #noUnkozai sat)
        else
          (#ecco sat, #inclo sat, argpm1, nodem0, mm1, #noUnkozai sat, 0.0)
      val _ = dndt

      val _ =
        if nm1 <= 0.0 orelse tempa <= 0.0 then
          outOfRange (ctx, "satellite decayed (mean motion or tempa <= 0)")
        else ()

      val am = Math.pow (#xke sat / nm1, x2o3) * tempa * tempa
      val _ =
        if am < 0.95 then
          outOfRange (ctx, "satellite semi-major axis < 0.95 Earth radii (decayed)")
        else ()
      val nm2 = #xke sat / Math.pow (am, 1.5)
      val em2 = em1 - tempe
      val _ =
        if em2 >= 1.0 orelse em2 < ~0.001 then
          outOfRange (ctx, "satellite eccentricity out of range (" ^ Real.toString em2 ^ ")")
        else ()
      val em3 = if em2 < 1.0e~6 then 1.0e~6 else em2
      val mm3 = mm2 + #noUnkozai sat * templ
      val xlm = mm3 + argpm2 + nodem1
      val nodem2 = wrap0To2Pi nodem1
      val argpm3 = wrap0To2Pi argpm2
      val mm4 = wrap0To2Pi (xlm - argpm3 - nodem2)

      (* Deep-space long-period periodics *)
      val (xinc, ep, nodem, argpm, mm) =
        if #method sat = #"d" then
          let
            val (xinc', ep', nodem', argpm', mm') =
              dpper (sat, t, xinc1, em3, nodem2, argpm3, mm4)
          in
            if xinc' < 0.0 then
              (~xinc', ep', nodem' + pi, argpm' - pi, mm' + pi)
            else
              (xinc', ep', nodem', argpm', mm')
          end
        else
          (xinc1, em3, nodem2, argpm3, mm4)

      val _ =
        if ep < 0.0 orelse ep >= 1.0 then
          outOfRange (ctx, "satellite perturbed eccentricity out of range")
        else ()

      val sinip = Math.sin xinc
      val cosip = Math.cos xinc
      val aycof = ~0.5 * #j3oj2 sat * sinip
      val xlcof =
        if Real.abs (cosip + 1.0) > temp4 then
          ~0.25 * #j3oj2 sat * sinip * (3.0 + 5.0 * cosip) / (1.0 + cosip)
        else
          ~0.25 * #j3oj2 sat * sinip * (3.0 + 5.0 * cosip) / temp4

      val axnl = ep * Math.cos argpm
      val temp = 1.0 / (am * (1.0 - ep * ep))
      val aynl = ep * Math.sin argpm + temp * aycof
      val xl = mm + argpm + nodem + temp * xlcof * axnl

      (* Solve Kepler's equation u = xl - nodem = E + aynl*cos(E) - axnl*sin(E) *)
      val u = wrap0To2Pi (xl - nodem)
      fun keplerLoop (k, eo1, sineo1, coseo1) =
        let
          val s = Math.sin eo1
          val c = Math.cos eo1
          val tem5 = 1.0 - c * axnl - s * aynl
          val tem5' = (u - aynl * c + axnl * s - eo1) / tem5
          val step = if Real.abs tem5' >= 0.95 then (if tem5' > 0.0 then 0.95 else ~0.95) else tem5'
          val eoNext = eo1 + step
        in
          if Real.abs step < 1.0e~12 orelse k <= 1 then (eoNext, Math.sin eoNext, Math.cos eoNext)
          else keplerLoop (k - 1, eoNext, s, c)
        end
      val (eo1, sineo1, coseo1) = keplerLoop (10, u, Math.sin u, Math.cos u)
      val _ = eo1

      (* Short-period preliminary quantities *)
      val ecose = axnl * coseo1 + aynl * sineo1
      val esine = axnl * sineo1 - aynl * coseo1
      val el2 = axnl * axnl + aynl * aynl
      val pl = am * (1.0 - el2)
      val _ =
        if pl < 0.0 then
          outOfRange (ctx, "satellite semi-latus rectum < 0 (decayed)")
        else ()

      val rl = am * (1.0 - ecose)
      val rdotl = Math.sqrt am * esine / rl
      val rvdotl = Math.sqrt pl / rl
      val betal = Math.sqrt (1.0 - el2)
      val temp2 = esine / (1.0 + betal)
      val sinu = am / rl * (sineo1 - aynl - axnl * temp2)
      val cosu = am / rl * (coseo1 - axnl + aynl * temp2)
      val su = Math.atan2 (sinu, cosu)
      val sin2u = (cosu + cosu) * sinu
      val cos2u = 1.0 - 2.0 * sinu * sinu
      val temp3 = 1.0 / pl
      val temp1 = 0.5 * #j2 sat * temp3
      val temp2' = temp1 * temp3

      (* Update for short period periodics *)
      val (mrt, su', xnode, mvt, mv, xinc') =
        if #method sat = #"d" then
          let
            val cosisq = cosip * cosip
            val x3thm1 = 3.0 * cosisq - 1.0
            val x1mth2 = 1.0 - cosisq
            val x7thm1 = 7.0 * cosisq - 1.0
            val rk = rl * (1.0 - 1.5 * temp2' * betal * x3thm1) + 0.5 * temp1 * x1mth2 * cos2u
            val uk = su - 0.25 * temp2' * x7thm1 * sin2u
            val xnodek = nodem + 1.5 * temp2' * cosip * sin2u
            val xinck = xinc + 1.5 * temp2' * cosip * sinip * cos2u
            val rdotk = rdotl - nm2 * temp1 * x1mth2 * sin2u / #xke sat
            val rfdotk = rvdotl + nm2 * temp1 * (x1mth2 * cos2u + 1.5 * x3thm1) / #xke sat
          in
            (rk, uk, xnodek, rdotk, rfdotk, xinck)
          end
        else
          let
            val cosisq = cosip * cosip
            val con41 = 3.0 * cosisq - 1.0
            val x1mth2 = 1.0 - cosisq
            val x7thm1 = 7.0 * cosisq - 1.0
            val rk = rl * (1.0 - 1.5 * temp2' * betal * con41) + 0.5 * temp1 * x1mth2 * cos2u
            val uk = su - 0.25 * temp2' * x7thm1 * sin2u
            val xnodek = nodem + 1.5 * temp2' * cosip * sin2u
            val xinck = xinc + 1.5 * temp2' * cosip * sinip * cos2u
            val rdotk = rdotl - nm2 * temp1 * x1mth2 * sin2u / #xke sat
            val rfdotk = rvdotl + nm2 * temp1 * (x1mth2 * cos2u + 1.5 * con41) / #xke sat
          in
            (rk, uk, xnodek, rdotk, rfdotk, xinck)
          end

      val _ =
        if mrt < 1.0 then
          outOfRange (ctx, "satellite decayed (r < 1.0 Earth radii)")
        else ()

      val sinsu = Math.sin su'
      val cossu = Math.cos su'
      val snod = Math.sin xnode
      val cnod = Math.cos xnode
      val sini = Math.sin xinc'
      val cosi = Math.cos xinc'
      val xmx = ~snod * cosi
      val xmy = cnod * cosi
      val ux = xmx * sinsu + cnod * cossu
      val uy = xmy * sinsu + snod * cossu
      val uz = sini * sinsu
      val vx = xmx * cossu - cnod * sinsu
      val vy = xmy * cossu - snod * sinsu
      val vz = sini * cossu

      val rKm = AstroConst.vecScale (mrt * #radiusearthkm sat, AstroConst.vec3 (ux, uy, uz))
      val vKmS = AstroConst.vec3 (
        (mvt * ux + mv * vx) * vkmpersec,
        (mvt * uy + mv * vy) * vkmpersec,
        (mvt * uz + mv * vz) * vkmpersec)
    in
      {posKm = rKm, velKmS = vKmS}
    end

  (* ---- TEME -> ITRS & Topocentric Pass Prediction ---- *)

  fun temeToItrsKm (ctx : AstroTime.context, tm : AstroTime.t, rTemeKm : AstroConst.vec3) =
    let
      val ut1 = AstroTime.convert ctx AstroTime.UT1 tm
      val (u1, u2) = AstroTime.toJd2 ut1
      val gmst = gstime82 (u1, u2)
      val rPef = AstroConst.mat3Apply (AstroConst.mat3RotZ (AstroConst.rad gmst), rTemeKm)
      val eop = AstroTime.eopAt ctx tm
      val xp = #xpArcsec eop * AstroConst.arcsecToRad
      val yp = #ypArcsec eop * AstroConst.arcsecToRad
      val w = AstroConst.mat3Mul (AstroConst.mat3RotX (AstroConst.rad (~yp)), AstroConst.mat3RotY (AstroConst.rad (~xp)))
    in
      AstroConst.mat3Apply (w, rPef)
    end

  fun propagateSgp4Time ctx (sat : sgp4_sat, tm : AstroTime.t) =
    let
      val tsinceMin = AstroTime.diffSeconds ctx (tm, #epoch sat) / 60.0
      val teme = propagateSgp4Minutes (sat, tsinceMin)
      val itrsKm = temeToItrsKm (ctx, tm, #posKm teme)
      val subSat = AstroFrame.itrsToGeodetic (AstroFrame.Wgs84, AstroConst.vecScale (1000.0, itrsKm))
    in
      {teme = teme, itrsKm = itrsKm, subSat = subSat}
    end

  fun predictPasses (obsCtx : AstroFrame.obs_context) {sat, start, stop, minElevation, stepSec} =
    let
      val ctx = "AstroOrbit.predictPasses"
      val loc =
        case #location obsCtx of
          SOME l => l
        | NONE => missingErr (ctx, "observer earth_location is required for predictPasses")
      val _ = ensurePositive (ctx, "stepSec", stepSec)
      val minElevRad = AstroConst.toRad minElevation
      val _ =
        if minElevRad < ~halfPi - 1.0e~12 orelse minElevRad > halfPi + 1.0e~12 then
          invalidArg (ctx, "minElevation must be in [-pi/2, pi/2]")
        else ()
      val timeCtx = #timeCtx obsCtx
      val totalSec = AstroTime.diffSeconds timeCtx (stop, start)
      val _ =
        if totalSec < 0.0 then invalidArg (ctx, "stop must be >= start")
        else ()

      val obsItrsKm = AstroConst.vecScale (0.001, AstroFrame.geodeticToItrs loc)
      val lon = AstroConst.toRad (#lon loc)
      val lat = AstroConst.toRad (#lat loc)
      val sp = Math.sin lat
      val cp = Math.cos lat
      val sl = Math.sin lon
      val cl = Math.cos lon

      fun evalAt offsetSec =
        let
          val tm = AstroTime.addSeconds (start, offsetSec)
          val tsinceMin = AstroTime.diffSeconds timeCtx (tm, #epoch sat) / 60.0
          val teme = propagateSgp4Minutes (sat, tsinceMin)
          val satItrsKm = temeToItrsKm (timeCtx, tm, #posKm teme)
          val dr = AstroConst.vecSub (satItrsKm, obsItrsKm)
          val dx = #x dr
          val dy = #y dr
          val dz = #z dr
          val south = sp * cl * dx + sp * sl * dy - cp * dz
          val east = ~sl * dx + cl * dy
          val zenith = cp * cl * dx + cp * sl * dy + sp * dz
          val rHoriz = hypot2 (south, east)
          val elev = Math.atan2 (zenith, rHoriz)
          val az = if Real.== (rHoriz, 0.0) then 0.0 else wrap0To2Pi (Math.atan2 (east, ~south))
        in
          (elev, az)
        end

      (* Brent root-finder for elev(t) - minElevRad = 0 on bracket [a, b] *)
      fun brentRoot (a0, b0, fa0, fb0) =
        let
          val tol = 1.0e~4
          fun f x = #1 (evalAt x) - minElevRad
          fun loop (k, a, b, c, fa, fb, fc, d, e) =
            if k <= 0 orelse Real.abs (b - a) <= tol orelse Real.== (fb, 0.0) then b
            else
              let
                val (a', b', c', fa', fb', fc', d', e') =
                  if (fb > 0.0 andalso fc > 0.0) orelse (fb < 0.0 andalso fc < 0.0) then
                    (a, b, a, fa, fb, fa, b - a, b - a)
                  else (a, b, c, fa, fb, fc, d, e)
                val (a'', b'', c'', fa'', fb'', fc'') =
                  if Real.abs fc' < Real.abs fb' then
                    (b', c', b', fb', fc', fb')
                  else (a', b', c', fa', fb', fc')
                val m = 0.5 * (c'' - b'')
              in
                if Real.abs m <= tol orelse Real.== (fb'', 0.0) then b''
                else
                  let
                    val (d'', e'') =
                      if Real.abs e' >= tol andalso Real.abs fa'' > Real.abs fb'' then
                        let
                          val s = fb'' / fa''
                          val (p, q) =
                            if Real.== (a'', c'') then
                              (2.0 * m * s, 1.0 - s)
                            else
                              let
                                val q0 = fa'' / fc''
                                val r0 = fb'' / fc''
                              in
                                (s * (2.0 * m * q0 * (q0 - r0) - (b'' - a'') * (r0 - 1.0)),
                                 (q0 - 1.0) * (r0 - 1.0) * (s - 1.0))
                              end
                          val (p', q') = if p > 0.0 then (p, ~q) else (~p, q)
                          val p'' = p'
                        in
                          if 2.0 * p'' < Real.min (3.0 * m * q' - Real.abs (tol * q'), Real.abs (e' * q')) then
                            (p'' / q', d')
                          else (m, m)
                        end
                      else (m, m)
                    val aNew = b''
                    val faNew = fb''
                    val bNew =
                      if Real.abs d'' > tol then b'' + d''
                      else if m > 0.0 then b'' + tol
                      else b'' - tol
                    val fbNew = f bNew
                  in
                    loop (k - 1, aNew, bNew, c'', faNew, fbNew, fc'', d'', e'')
                  end
              end
        in
          loop (60, a0, b0, a0, fa0, fb0, fa0, b0 - a0, b0 - a0)
        end

      (* Golden-section maximization of elev(t) on [tLo, tHi] *)
      fun goldenMax (tLo, tHi) =
        let
          val invPhi = 0.5 * (Math.sqrt 5.0 - 1.0)
          val tol = 1.0e~4
          fun loop (k, a, b, c, d, fc, fd) =
            if k <= 0 orelse Real.abs (b - a) <= tol then
              let
                val tm = 0.5 * (a + b)
                val (em, _) = evalAt tm
              in
                (tm, em)
              end
            else if fc > fd then
              let
                val b' = d
                val d' = c
                val fd' = fc
                val c' = b' - invPhi * (b' - a)
                val (fc', _) = evalAt c'
              in
                loop (k - 1, a, b', c', d', fc', fd')
              end
            else
              let
                val a' = c
                val c' = d
                val fc' = fd
                val d' = a' + invPhi * (b - a')
                val (fd', _) = evalAt d'
              in
                loop (k - 1, a', b, c', d', fc', fd')
              end
          val c0 = tHi - invPhi * (tHi - tLo)
          val d0 = tLo + invPhi * (tHi - tLo)
          val (fc0, _) = evalAt c0
          val (fd0, _) = evalAt d0
        in
          loop (80, tLo, tHi, c0, d0, fc0, fd0)
        end

      fun makePass (tAos, tLos) =
        let
          val (_, azAos) = evalAt tAos
          val (_, azLos) = evalAt tLos
          val (tTca, maxEl) = goldenMax (tAos, tLos)
        in
          {
            aosTime = AstroTime.addSeconds (start, tAos),
            tcaTime = AstroTime.addSeconds (start, tTca),
            losTime = AstroTime.addSeconds (start, tLos),
            maxElevation = AstroConst.rad maxEl,
            aosAzimuth = AstroConst.rad azAos,
            losAzimuth = AstroConst.rad azLos
          }
        end

      fun scan (tCur, prevT, prevEl, activeAosOpt, acc) =
        let
          val tNext = Real.min (totalSec, tCur + stepSec)
          val (elNext, _) = evalAt tNext
          val (active1, acc1) =
            case activeAosOpt of
              NONE =>
                if prevEl < minElevRad andalso elNext >= minElevRad then
                  let val tAos = brentRoot (prevT, tNext, prevEl - minElevRad, elNext - minElevRad)
                  in (SOME tAos, acc) end
                else (NONE, acc)
            | SOME tAos =>
                if elNext < minElevRad then
                  let
                    val tLos = brentRoot (prevT, tNext, prevEl - minElevRad, elNext - minElevRad)
                    val p = makePass (tAos, tLos)
                  in
                    (NONE, p :: acc)
                  end
                else (SOME tAos, acc)
        in
          if tNext >= totalSec then
            let
              val accFinal =
                case active1 of
                  SOME tAos => makePass (tAos, totalSec) :: acc1
                | NONE => acc1
            in
              List.rev accFinal
            end
          else scan (tNext, tNext, elNext, active1, acc1)
        end
    in
      if Real.== (totalSec, 0.0) then
        let val (el0, _) = evalAt 0.0 in
          if el0 >= minElevRad then [makePass (0.0, 0.0)] else []
        end
      else
        let
          val (el0, _) = evalAt 0.0
          val initAos = if el0 >= minElevRad then SOME 0.0 else NONE
        in
          scan (0.0, 0.0, el0, initAos, [])
        end
    end
end
