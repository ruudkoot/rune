(* Observational photometry and spectroscopy: AB/ST/Vega/Jansky flux and
   Pogson/Lupton magnitudes, Planck blackbody radiation, air-vacuum wavelength
   conversions, relativistic Doppler/redshift, cm/s barycentric and heliocentric
   radial velocity corrections, airmass, and Galactic dust extinction laws.

   Implements: ASTRO_SPEC *)
structure AstroSpec :> ASTRO_SPEC =
struct
  datatype air_vac_model =
      Morton2000
    | Ciddor1996

  datatype doppler_convention =
      DopplerOptical
    | DopplerRadio
    | DopplerRelativistic

  datatype airmass_model =
      PlaneParallel
    | KastenYoung1989
    | Pickering2002
    | Young1994

  datatype extinction_law =
      Ccm89 of {rv : real}
    | ODonnell94 of {rv : real}
    | Fitzpatrick99 of {rv : real}
    | Calzetti00 of {rv : real}

  val ln10 = Math.ln 10.0
  val ln2 = Math.ln 2.0
  val pogsonCoeff = 2.5 / ln10
  val cAngstromS = AstroConst.c * 1.0e10

  (* Exact Wien wavelength-peak constant root x * exp(x) / (exp(x) - 1) = 5. *)
  val wienRootLambda = 4.9651142317442763
  val wienB = (AstroConst.hPlanck * AstroConst.c) / (AstroConst.kBoltzmann * wienRootLambda)

  (* Nominal sidereal rotation rate matching SOFA/ERFA and AstroEphem (rad/s). *)
  val siderealRadS = (AstroConst.twoPi * 1.00273781191135448) / AstroConst.secondsPerDay

  (* Shapiro delay scale 2 * GM_sun / c^3 (seconds). *)
  val shapiroSunSec =
    (2.0 * AstroConst.gmSun) / (AstroConst.c * AstroConst.c * AstroConst.c)

  fun invalidArg (ctx, msg) =
    raise AstroError.Error {
      code = AstroError.InvalidArgument,
      context = ctx,
      message = msg
    }

  fun outOfRange (ctx, msg) =
    raise AstroError.Error {
      code = AstroError.OutOfRange,
      context = ctx,
      message = msg
    }

  fun convFailure (ctx, msg) =
    raise AstroError.Error {
      code = AstroError.ConvergenceFailure,
      context = ctx,
      message = msg
    }

  fun checkFinite (ctx, name, x) =
    if Real.isFinite x then ()
    else invalidArg (ctx, name ^ " must be finite")

  fun checkPos (ctx, name, x) =
    (checkFinite (ctx, name, x);
     if x <= 0.0 then invalidArg (ctx, name ^ " must be > 0") else ())

  fun checkNonNeg (ctx, name, x) =
    (checkFinite (ctx, name, x);
     if x < 0.0 then invalidArg (ctx, name ^ " must be >= 0") else ())

  fun log10 x = Math.ln x / ln10

  fun asinhSafe x =
    let
      val ax = Real.abs x
      val r =
        if ax < 1.0e~8 then
          ax - (ax * ax * ax) / 6.0
        else if ax > 1.0e150 then
          Math.ln ax + ln2
        else
          Special.log1p (ax + (ax * ax) / (1.0 + Math.sqrt (1.0 + ax * ax)))
    in
      if x < 0.0 then ~r else r
    end

  (* ---- Flux & Magnitude Systems ---- *)

  fun abMagToJy mag =
    let
      val ctx = "AstroSpec.abMagToJy"
      val _ = checkFinite (ctx, "mag", mag)
      val jy = 3631.0 * Math.pow (10.0, ~0.4 * mag)
    in
      if Real.isFinite jy then jy
      else outOfRange (ctx, "AB magnitude overflows flux density")
    end

  fun jyToAbMag jy =
    let
      val ctx = "AstroSpec.jyToAbMag"
      val _ = checkPos (ctx, "jy", jy)
      val m = ~2.5 * log10 (jy / 3631.0)
    in
      if Real.== (m, 0.0) then 0.0 else m
    end

  fun stMagToFlam mag =
    let
      val ctx = "AstroSpec.stMagToFlam"
      val _ = checkFinite (ctx, "mag", mag)
      val flam = Math.pow (10.0, ~0.4 * (mag + 21.10))
    in
      if Real.isFinite flam then flam
      else outOfRange (ctx, "ST magnitude overflows F_lambda")
    end

  fun flamToStMag flam =
    let
      val ctx = "AstroSpec.flamToStMag"
      val _ = checkPos (ctx, "flam", flam)
      val m = ~2.5 * log10 flam - 21.10
    in
      if Real.== (m, 0.0) then 0.0 else m
    end

  fun fnuToFlam {fnuCgs, wavelengthAngstrom} =
    let
      val ctx = "AstroSpec.fnuToFlam"
      val _ = checkFinite (ctx, "fnuCgs", fnuCgs)
      val _ = checkPos (ctx, "wavelengthAngstrom", wavelengthAngstrom)
      val res = fnuCgs * (cAngstromS / (wavelengthAngstrom * wavelengthAngstrom))
    in
      if Real.isFinite res then res
      else outOfRange (ctx, "F_nu conversion overflows")
    end

  fun flamToFnu {flamCgs, wavelengthAngstrom} =
    let
      val ctx = "AstroSpec.flamToFnu"
      val _ = checkFinite (ctx, "flamCgs", flamCgs)
      val _ = checkPos (ctx, "wavelengthAngstrom", wavelengthAngstrom)
      val res = flamCgs * ((wavelengthAngstrom * wavelengthAngstrom) / cAngstromS)
    in
      if Real.isFinite res then res
      else outOfRange (ctx, "F_lambda conversion overflows")
    end

  fun luptonAsinhMag {flux, f0, softeningB} =
    let
      val ctx = "AstroSpec.luptonAsinhMag"
      val _ = checkFinite (ctx, "flux", flux)
      val _ = checkPos (ctx, "f0", f0)
      val _ = checkPos (ctx, "softeningB", softeningB)
      val arg = flux / (2.0 * softeningB * f0)
      val _ = if Real.isFinite arg then () else outOfRange (ctx, "flux/(2*b*f0) overflows")
    in
      ~pogsonCoeff * (asinhSafe arg + Math.ln softeningB)
    end

  fun absoluteMag {apparentMag, distancePc} =
    let
      val ctx = "AstroSpec.absoluteMag"
      val _ = checkFinite (ctx, "apparentMag", apparentMag)
      val _ = checkPos (ctx, "distancePc", distancePc)
    in
      apparentMag - 5.0 * log10 (distancePc / 10.0)
    end

  (* ---- Blackbody Radiation ---- *)

  val hOverK = AstroConst.hPlanck / AstroConst.kBoltzmann
  val hcOverK = (AstroConst.hPlanck * AstroConst.c) / AstroConst.kBoltzmann

  fun planckBnu {tempK, freqHz} =
    let
      val ctx = "AstroSpec.planckBnu"
      val _ = checkPos (ctx, "tempK", tempK)
      val _ = checkNonNeg (ctx, "freqHz", freqHz)
    in
      if Real.== (freqHz, 0.0) then 0.0
      else
        let
          val pre = (2.0 * AstroConst.hPlanck) / (AstroConst.c * AstroConst.c)
          val lnX = Math.ln hOverK + Math.ln freqHz - Math.ln tempK
        in
          if lnX > 10.0 then
            0.0
          else if lnX > 6.55 then
            let
              val x = Math.exp lnX
              val logVal = Math.ln pre + 3.0 * Math.ln freqHz - x
            in
              if logVal < ~745.0 then 0.0 else Math.exp logVal
            end
          else if lnX < ~37.0 then
            let
              val logVal =
                Math.ln (2.0 * AstroConst.kBoltzmann) + Math.ln tempK
                + 2.0 * Math.ln freqHz - 2.0 * Math.ln AstroConst.c
            in
              if logVal < ~745.0 then 0.0 else Math.exp logVal
            end
          else
            let
              val x = Math.exp lnX
            in
              if freqHz > 1.0e90 orelse freqHz < 1.0e~90 then
                let
                  val logVal = Math.ln pre + 3.0 * Math.ln freqHz - Math.ln (Special.expm1 x)
                in
                  if logVal < ~745.0 then 0.0 else Math.exp logVal
                end
              else
                (pre * freqHz * freqHz * freqHz) / Special.expm1 x
            end
        end
    end

  fun planckBlambda {tempK, wavelengthM} =
    let
      val ctx = "AstroSpec.planckBlambda"
      val _ = checkPos (ctx, "tempK", tempK)
      val _ = checkPos (ctx, "wavelengthM", wavelengthM)
      val pre = 2.0 * AstroConst.hPlanck * AstroConst.c * AstroConst.c
      val lnX = Math.ln hcOverK - Math.ln wavelengthM - Math.ln tempK
    in
      if lnX > 10.0 then
        0.0
      else if lnX > 6.55 then
        let
          val x = Math.exp lnX
          val logVal = Math.ln pre - 5.0 * Math.ln wavelengthM - x
        in
          if logVal < ~745.0 then 0.0 else Math.exp logVal
        end
      else if lnX < ~37.0 then
        let
          val logVal =
            Math.ln (2.0 * AstroConst.c * AstroConst.kBoltzmann) + Math.ln tempK
            - 4.0 * Math.ln wavelengthM
        in
          if logVal < ~745.0 then 0.0 else Math.exp logVal
        end
      else
        let
          val x = Math.exp lnX
        in
          if wavelengthM < 1.0e~50 orelse wavelengthM > 1.0e50 then
            let
              val logVal = Math.ln pre - 5.0 * Math.ln wavelengthM - Math.ln (Special.expm1 x)
            in
              if logVal < ~745.0 then 0.0 else Math.exp logVal
            end
          else
            let
              val l2 = wavelengthM * wavelengthM
              val l5 = l2 * l2 * wavelengthM
            in
              pre / (l5 * Special.expm1 x)
            end
        end
    end

  fun wienPeakWavelengthM tempK =
    let
      val ctx = "AstroSpec.wienPeakWavelengthM"
      val _ = checkPos (ctx, "tempK", tempK)
    in
      wienB / tempK
    end

  fun stefanBoltzmannFlux tempK =
    let
      val ctx = "AstroSpec.stefanBoltzmannFlux"
      val _ = checkNonNeg (ctx, "tempK", tempK)
      val t2 = tempK * tempK
    in
      AstroConst.sigmaStefan * t2 * t2
    end

  (* ---- Wavelength, Air/Vacuum & Doppler / Radial Velocity ---- *)

  fun airRefrIndexAndDeriv (ctx, model, lamVacA) =
    let
      val s = 1.0e4 / lamVacA
      val s2 = s * s
    in
      case model of
        Morton2000 =>
          let
            val d1 = 130.0 - s2
            val d2 = 38.9 - s2
            val _ =
              if d1 <= 0.0 orelse d2 <= 0.0 then
                outOfRange (ctx, "wavelength below Morton2000 dispersion pole")
              else ()
            val n = 1.0 + 0.0000834254 + 0.02406147 / d1 + 0.00015998 / d2
            val dnDs2 = 0.02406147 / (d1 * d1) + 0.00015998 / (d2 * d2)
            val dnDlam = dnDs2 * (~2.0 * s2 / lamVacA)
          in
            (n, dnDlam)
          end
      | Ciddor1996 =>
          let
            val d1 = 238.0185 - s2
            val d2 = 57.362 - s2
            val _ =
              if d1 <= 0.0 orelse d2 <= 0.0 then
                outOfRange (ctx, "wavelength below Ciddor1996 dispersion pole")
              else ()
            val n = 1.0 + 1.0e~8 * (5792105.0 / d1 + 167917.0 / d2)
            val dnDs2 = 1.0e~8 * (5792105.0 / (d1 * d1) + 167917.0 / (d2 * d2))
            val dnDlam = dnDs2 * (~2.0 * s2 / lamVacA)
          in
            (n, dnDlam)
          end
    end

  fun vacToAir (model, lambdaVacAngstrom) =
    let
      val ctx = "AstroSpec.vacToAir"
      val _ = checkPos (ctx, "lambdaVacAngstrom", lambdaVacAngstrom)
      val (n, _) = airRefrIndexAndDeriv (ctx, model, lambdaVacAngstrom)
    in
      lambdaVacAngstrom / n
    end

  fun airToVac (model, lambdaAirAngstrom) =
    let
      val ctx = "AstroSpec.airToVac"
      val _ = checkPos (ctx, "lambdaAirAngstrom", lambdaAirAngstrom)
      val (n0, _) = airRefrIndexAndDeriv (ctx, model, lambdaAirAngstrom)
      val initGuess = lambdaAirAngstrom * n0
      fun newton (iter, lam) =
        let
          val (n, dnDlam) = airRefrIndexAndDeriv (ctx, model, lam)
          val f = lam / n - lambdaAirAngstrom
        in
          if Real.abs f <= 1.0e~15 * lambdaAirAngstrom then lam
          else if iter >= 32 then
            convFailure (ctx, "air-to-vacuum Newton iteration did not converge")
          else
            let
              val df = (n - lam * dnDlam) / (n * n)
              val _ =
                if not (Real.isFinite df) orelse Real.abs df <= 1.0e~15 then
                  convFailure (ctx, "singular derivative in air-to-vacuum inversion")
                else ()
              val step = f / df
              val nextLam = lam - step
            in
              if nextLam <= 0.0 then
                convFailure (ctx, "air-to-vacuum step became non-positive")
              else if Real.abs step <= 1.0e~15 * nextLam then
                nextLam
              else
                newton (iter + 1, nextLam)
            end
        end
    in
      newton (0, initGuess)
    end

  fun redshiftToVelocity (conv, z) =
    let
      val ctx = "AstroSpec.redshiftToVelocity"
      val _ = checkFinite (ctx, "z", z)
      val _ = if z <= ~1.0 then invalidArg (ctx, "redshift z must be > -1.0") else ()
    in
      case conv of
        DopplerOptical => AstroConst.c * z
      | DopplerRadio => AstroConst.c * (z / (1.0 + z))
      | DopplerRelativistic =>
          let
            val zp1 = 1.0 + z
            val num = z * (2.0 + z)
            val den = zp1 * zp1 + 1.0
          in
            AstroConst.c * (num / den)
          end
    end

  fun velocityToRedshift (conv, velMS) =
    let
      val ctx = "AstroSpec.velocityToRedshift"
      val _ = checkFinite (ctx, "velMS", velMS)
      val beta = velMS / AstroConst.c
    in
      case conv of
        DopplerOptical =>
          if beta <= ~1.0 then invalidArg (ctx, "optical velocity must be > -c")
          else beta
      | DopplerRadio =>
          if beta >= 1.0 then invalidArg (ctx, "radio velocity must be < c")
          else velMS / (AstroConst.c - velMS)
      | DopplerRelativistic =>
          if Real.abs beta >= 1.0 then
            invalidArg (ctx, "relativistic velocity magnitude must be < c")
          else
            let
              val ratio = (1.0 + beta) / (1.0 - beta)
              val root = Math.sqrt ratio
            in
              ((2.0 * beta) / (1.0 - beta)) / (root + 1.0)
            end
    end

  (* ---- Barycentric & Heliocentric Velocity / Light-Time Corrections ---- *)

  fun targetIcrsUnit (ctx, obsCtx : AstroFrame.obs_context, target : AstroFrame.sky_coord) =
    let
      val icrsCoord =
        case #frame target of
          AstroFrame.ICRS => target
        | _ => AstroFrame.transform obsCtx AstroFrame.ICRS target
      val _ = checkFinite (ctx, "lon", AstroConst.toRad (#lon icrsCoord))
      val _ = checkFinite (ctx, "lat", AstroConst.toRad (#lat icrsCoord))
      val unitVec = AstroConst.sphericalToUnit {lon = #lon icrsCoord, lat = #lat icrsCoord}
    in
      (unitVec, #distancePc icrsCoord)
    end

  fun checkVec3Finite (ctx, name, v : AstroConst.vec3) =
    if Real.isFinite (#x v) andalso Real.isFinite (#y v) andalso Real.isFinite (#z v) then ()
    else invalidArg (ctx, name ^ " must have finite components")

  fun observerPosVelFromEarthState (ctx, obsCtx : AstroFrame.obs_context, posKm : AstroConst.vec3, velKmS : AstroConst.vec3) =
    let
      val _ = checkVec3Finite (ctx, "posKm", posKm)
      val _ = checkVec3Finite (ctx, "velKmS", velKmS)
      val earthPosM = AstroConst.vecScale (1000.0, posKm)
      val earthVelMS = AstroConst.vecScale (1000.0, velKmS)
    in
      case #location obsCtx of
        NONE => (earthPosM, earthVelMS)
      | SOME loc =>
          let
            val rItrsM = AstroFrame.geodeticToItrs loc
            val c2tT = AstroConst.mat3Transpose (AstroFrame.c2tMatrix obsCtx)
            val c2i = AstroFrame.c2iMatrix obsCtx
            val topoPosM = AstroConst.mat3Apply (c2tT, rItrsM)
            (* Earth spin vector in GCRS is along CIP axis (row 2 of C2I = C2I^T * e_z). *)
            val cipAxis = AstroConst.vec3 (#r20 c2i, #r21 c2i, #r22 c2i)
            val omegaGcrs = AstroConst.vecScale (siderealRadS, cipAxis)
            val topoVelMS = AstroConst.vecCross (omegaGcrs, topoPosM)
          in
            (AstroConst.vecAdd (earthPosM, topoPosM),
             AstroConst.vecAdd (earthVelMS, topoVelMS))
          end
    end

  fun barycentricVelCorrFromState {earthBaryState = {posKm, velKmS}} obsCtx target =
    let
      val ctx = "AstroSpec.barycentricVelCorrFromState"
      val (nHat, _) = targetIcrsUnit (ctx, obsCtx, target)
      val (_, vObsMS) = observerPosVelFromEarthState (ctx, obsCtx, posKm, velKmS)
      val beta = AstroConst.vecScale (1.0 / AstroConst.c, vObsMS)
      val betaSq = AstroConst.vecDot (beta, beta)
      val betaProj = AstroConst.vecDot (beta, nHat)
      val oneMinusB2 = Real.max (1.0e~15, 1.0 - betaSq)
      val sqrt1mB2 = Math.sqrt oneMinusB2
      val gammaMinus1 = betaSq / (sqrt1mB2 * (1.0 + sqrt1mB2))
      val zB = gammaMinus1 + betaProj / sqrt1mB2
    in
      AstroConst.c * zB
    end

  fun heliocentricVelCorrFromState {earthHelioState = {posKm, velKmS}} obsCtx target =
    let
      val ctx = "AstroSpec.heliocentricVelCorrFromState"
      val (nHat, _) = targetIcrsUnit (ctx, obsCtx, target)
      val (_, vObsMS) = observerPosVelFromEarthState (ctx, obsCtx, posKm, velKmS)
    in
      AstroConst.vecDot (vObsMS, nHat)
    end

  fun barycentricTimeCorrFromState {earthBaryPosKm, sunBaryPosKm} obsCtx target =
    let
      val ctx = "AstroSpec.barycentricTimeCorrFromState"
      val _ = checkVec3Finite (ctx, "sunBaryPosKm", sunBaryPosKm)
      val (nHat, distOpt) = targetIcrsUnit (ctx, obsCtx, target)
      val (rObsM, _) = observerPosVelFromEarthState (ctx, obsCtx, earthBaryPosKm, AstroConst.vec3 (0.0, 0.0, 0.0))
      val rSunM = AstroConst.vecScale (1000.0, sunBaryPosKm)
      val roemerSec =
        case distOpt of
          NONE => AstroConst.vecDot (rObsM, nHat) / AstroConst.c
        | SOME dPc =>
            let
              val _ = checkPos (ctx, "distancePc", dPc)
              val dM = dPc * AstroConst.pcMeters
            in
              if dM > 1.0e24 then
                AstroConst.vecDot (rObsM, nHat) / AstroConst.c
              else
                let
                  val dVec = AstroConst.vecScale (dM, nHat)
                  val diffNorm = AstroConst.vecNorm (AstroConst.vecSub (dVec, rObsM))
                  val rDotN = AstroConst.vecDot (rObsM, nHat)
                  val rSq = AstroConst.vecDot (rObsM, rObsM)
                in
                  (2.0 * dM * rDotN - rSq) / (AstroConst.c * (dM + diffNorm))
                end
            end
      val rObsSunM = AstroConst.vecSub (rObsM, rSunM)
      val rObsSunNorm = AstroConst.vecNorm rObsSunM
      val shapiroArg =
        Real.max (1.0e~12, (AstroConst.vecDot (rObsSunM, nHat) + rObsSunNorm) / AstroConst.auMeters)
      val shapiroSec = shapiroSunSec * Math.ln shapiroArg
    in
      roemerSec + shapiroSec
    end

  (* ---- Atmospheric Airmass ---- *)

  fun airmass (model, alt) =
    let
      val ctx = "AstroSpec.airmass"
      val altRad0 = AstroConst.toRad alt
      val _ = checkFinite (ctx, "alt", altRad0)
      val altDeg0 = AstroConst.toDeg alt
      val (altDeg, altRad) =
        if altDeg0 > 90.000001 then
          outOfRange (ctx, "altitude must be <= 90 degrees")
        else if altDeg0 > 90.0 then
          (90.0, 0.5 * AstroConst.pi)
        else
          (altDeg0, altRad0)
    in
      case model of
        PlaneParallel =>
          if altRad <= 0.0 then
            outOfRange (ctx, "PlaneParallel airmass requires altitude > 0 degrees")
          else
            1.0 / Math.sin altRad
      | KastenYoung1989 =>
          if altDeg < 0.0 then
            outOfRange (ctx, "KastenYoung1989 airmass requires altitude >= 0 degrees")
          else
            1.0 / (Math.sin altRad + 0.50572 * Math.pow (6.07995 + altDeg, ~1.6364))
      | Pickering2002 =>
          if altDeg < 0.0 then
            outOfRange (ctx, "Pickering2002 airmass requires altitude >= 0 degrees")
          else
            let
              val effAltDeg = altDeg + 244.0 / (165.0 + 47.0 * Math.pow (altDeg, 1.1))
            in
              1.0 / Math.sin (effAltDeg * AstroConst.degToRad)
            end
      | Young1994 =>
          if altDeg < 0.0 then
            outOfRange (ctx, "Young1994 airmass requires altitude >= 0 degrees")
          else
            let
              val c = Math.sin altRad
              val num = (1.002432 * c + 0.148386) * c + 0.0096467
              val den = ((c + 0.149864) * c + 0.0102963) * c + 0.000303978
            in
              num / den
            end
    end

  (* ---- Galactic & Extragalactic Dust Extinction ---- *)

  fun evalPoly (coeffs : real list, x : real) : real =
    List.foldr (fn (c, acc) => c + x * acc) 0.0 coeffs

  fun ccmUvAB x =
    let
      val fa =
        if x < 5.9 then 0.0
        else
          let val d = x - 5.9
          in ~0.04473 * d * d - 0.009779 * d * d * d
          end
      val fb =
        if x < 5.9 then 0.0
        else
          let val d = x - 5.9
          in 0.2130 * d * d + 0.1207 * d * d * d
          end
      val d1 = x - 4.67
      val d2 = x - 4.62
      val a = 1.752 - 0.316 * x - 0.104 / (d1 * d1 + 0.341) + fa
      val b = ~3.090 + 1.825 * x + 1.206 / (d2 * d2 + 0.263) + fb
    in
      (a, b)
    end

  fun ccmFuvAB x =
    let
      val d = x - 8.0
      val a = evalPoly ([~1.073, ~0.628, 0.137, ~0.070], d)
      val b = evalPoly ([13.670, 4.257, ~0.420, 0.374], d)
    in
      (a, b)
    end

  fun evalCcm89 (ctx, rv, av, lamA) =
    let
      val x = 1.0e4 / lamA
      val _ =
        if x < 0.3 - 1.0e~12 orelse x > 10.0 + 1.0e~12 then
          outOfRange (ctx, "CCM89 wavelength must be in [1000.0, 33333.33] Angstrom")
        else ()
      val (a, b) =
        if x < 1.1 then
          let val xp = Math.pow (x, 1.61)
          in (0.574 * xp, ~0.527 * xp)
          end
        else if x < 3.3 then
          let
            val y = x - 1.82
            val a = evalPoly ([1.0, 0.17699, ~0.50447, ~0.02427, 0.72085, 0.01979, ~0.77530, 0.32999], y)
            val b = evalPoly ([0.0, 1.41338, 2.28305, 1.07233, ~5.38434, ~0.62251, 5.30260, ~2.09002], y)
          in
            (a, b)
          end
        else if x < 8.0 then
          ccmUvAB x
        else
          ccmFuvAB x
    in
      av * (a + b / rv)
    end

  fun evalODonnell94 (ctx, rv, av, lamA) =
    let
      val x = 1.0e4 / lamA
      val _ =
        if x < 0.3 - 1.0e~12 orelse x > 10.0 + 1.0e~12 then
          outOfRange (ctx, "ODonnell94 wavelength must be in [1000.0, 33333.33] Angstrom")
        else ()
      val (a, b) =
        if x < 1.1 then
          let val xp = Math.pow (x, 1.61)
          in (0.574 * xp, ~0.527 * xp)
          end
        else if x < 3.3 then
          let
            val y = x - 1.82
            val a = evalPoly ([1.0, 0.104, ~0.609, 0.701, 1.137, ~1.718, ~0.827, 1.647, ~0.505], y)
            val b = evalPoly ([0.0, 1.952, 2.908, ~3.989, ~7.985, 11.102, 5.491, ~10.805, 3.347], y)
          in
            (a, b)
          end
        else if x < 8.0 then
          ccmUvAB x
        else
          ccmFuvAB x
    in
      av * (a + b / rv)
    end

  val f99XKnots = RealVector.fromList [
    0.0,
    10000.0 / 26500.0,
    10000.0 / 12200.0,
    10000.0 / 6000.0,
    10000.0 / 5470.0,
    10000.0 / 4670.0,
    10000.0 / 4110.0,
    10000.0 / 2700.0,
    10000.0 / 2600.0
  ]

  val f99UvCut = 10000.0 / 2700.0

  fun f99UvK (rv, x) =
    let
      val x0 = 4.596
      val gamma = 0.99
      val c3 = 3.23
      val c4 = 0.41
      val c2 = ~0.824 + 4.717 / rv
      val c1 = 2.030 - 3.007 * c2
      val x2 = x * x
      val dx2 = x2 - x0 * x0
      val drude = x2 / (dx2 * dx2 + x2 * gamma * gamma)
      val fuv =
        if x >= 5.9 then
          let val d = x - 5.9
          in 0.5392 * d * d + 0.05644 * d * d * d
          end
        else 0.0
    in
      c1 + c2 * x + c3 * drude + c4 * fuv + rv
    end

  fun evalFitzpatrick99 (ctx, rv, av, lamA) =
    let
      val x = 1.0e4 / lamA
      val _ =
        if x < 0.3 - 1.0e~12 orelse x > 10.0 + 1.0e~12 then
          outOfRange (ctx, "Fitzpatrick99 wavelength must be in [1000.0, 33333.33] Angstrom")
        else ()
      val kVal =
        if x >= f99UvCut then
          f99UvK (rv, x)
        else
          let
            val rv2 = rv * rv
            val rv3 = rv2 * rv
            val rv4 = rv2 * rv2
            val y0 = 0.0
            val y1 = 0.26469 * (rv / 3.1)
            val y2 = 0.82925 * (rv / 3.1)
            val y3 = ~0.422809 + 1.00270 * rv + 2.13572e~4 * rv2
            val y4 = ~5.13540e~2 + 1.00216 * rv - 7.35778e~5 * rv2
            val y5 = 0.700127 + 1.00184 * rv - 3.32598e~5 * rv2
            val y6 = 1.19456 + 1.01707 * rv - 5.46959e~3 * rv2 + 7.97809e~4 * rv3 - 4.45636e~5 * rv4
            val y7 = f99UvK (rv, RealVector.sub (f99XKnots, 7))
            val y8 = f99UvK (rv, RealVector.sub (f99XKnots, 8))
            val ys = RealVector.fromList [y0, y1, y2, y3, y4, y5, y6, y7, y8]
            val sp = Spline.fit Spline.NaturalCubic (f99XKnots, ys)
          in
            Spline.eval (sp, x)
          end
    in
      av * (kVal / rv)
    end

  fun evalCalzetti00 (ctx, rv, av, lamA) =
    let
      val lamUm = lamA * 1.0e~4
      val _ =
        if lamUm < 0.12 - 1.0e~12 orelse lamUm > 2.20 + 1.0e~12 then
          outOfRange (ctx, "Calzetti00 wavelength must be in [1200.0, 22000.0] Angstrom")
        else ()
      val kPrime =
        if lamUm >= 0.63 then
          2.659 * (~1.857 + 1.040 / lamUm) + rv
        else
          let val invL = 1.0 / lamUm
          in 2.659 * evalPoly ([~2.156, 1.509, ~0.198, 0.011], invL) + rv
          end
    in
      av * (kPrime / rv)
    end

  fun extinctionLawRv (ctx, law) =
    let
      val rv =
        case law of
          Ccm89 {rv} => rv
        | ODonnell94 {rv} => rv
        | Fitzpatrick99 {rv} => rv
        | Calzetti00 {rv} => rv
      val _ = checkPos (ctx, "rv", rv)
    in
      rv
    end

  fun extinctionAv (law, av, wavelengthAngstrom) =
    let
      val ctx = "AstroSpec.extinctionAv"
      val rv = extinctionLawRv (ctx, law)
      val _ = checkFinite (ctx, "av", av)
      val _ = checkPos (ctx, "wavelengthAngstrom", wavelengthAngstrom)
    in
      case law of
        Ccm89 _ => evalCcm89 (ctx, rv, av, wavelengthAngstrom)
      | ODonnell94 _ => evalODonnell94 (ctx, rv, av, wavelengthAngstrom)
      | Fitzpatrick99 _ => evalFitzpatrick99 (ctx, rv, av, wavelengthAngstrom)
      | Calzetti00 _ => evalCalzetti00 (ctx, rv, av, wavelengthAngstrom)
    end

  fun dereddenFlux (law, ebv, wavelengthAngstrom, flux) =
    let
      val ctx = "AstroSpec.dereddenFlux"
      val rv = extinctionLawRv (ctx, law)
      val _ = checkFinite (ctx, "ebv", ebv)
      val _ = checkPos (ctx, "wavelengthAngstrom", wavelengthAngstrom)
      val _ = checkFinite (ctx, "flux", flux)
      val aLam = extinctionAv (law, rv * ebv, wavelengthAngstrom)
      val factor = Math.pow (10.0, 0.4 * aLam)
      val result = flux * factor
    in
      if Real.isFinite factor andalso Real.isFinite result then result
      else outOfRange (ctx, "dereddened flux overflows")
    end
end
