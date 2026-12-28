(* Flat, open, and closed FLRW cosmological models (`FlatLambdaCDM`, `LambdaCDM`,
   `FlatwCDM`, `wCDM`, `Flatw0waCDM`, `w0waCDM`), relativistic radiation and
   neutrinos, standard Planck/WMAP presets, comoving/luminosity/angular-diameter
   distances, lookback time, age, volume elements, and inverse `zAtValue`.

   Implements: ASTRO_COSMO *)
structure AstroCosmo :> ASTRO_COSMO =
struct
  datatype dark_energy =
      Lambda
    | ConstantW of real
    | ChevallierPolarskiLinder of {w0 : real, wa : real}

  type params = {
    name : string,
    h0 : real,
    omegaM0 : real,
    omegaDe0 : real,
    omegaB0 : real option,
    tCmb0K : real,
    nEff : real,
    mNuEv : real list,
    darkEnergy : dark_energy
  }

  type t = {
    params : params,
    omegaK0 : real,
    omegaGamma0 : real,
    omegaNu0 : real,
    hubbleDistMpc : real,
    hubbleTimeGyr : real,
    nuFactorMassless : real,
    nuPrefMassive : real,
    nuY0 : real list
  }

  (* Exact SI 2019 elementary charge in Coulombs for k_B in eV/K (via CODATA 2022 PhysConst). *)
  val elementaryCharge = UncertainQuantity.value PhysConst.eCharge
  val kBoltzmannEvPerK = AstroConst.kBoltzmann / elementaryCharge

  (* Neutrino temperature ratio (4/11)^(1/3) and Fermi-Dirac prefactor (7/8)*(4/11)^(4/3). *)
  val tNu0Ratio = 0.7137658555036082
  val nuPrefactor = 0.22710731766023898

  (* Komatsu et al. (2011) ApJS 192, 18 eq. 26 massive neutrino fitting constants. *)
  val komatsuK = 0.3173
  val komatsuP = 1.83
  val komatsuInvP = 1.0 / 1.83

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

  fun convergenceFailure (ctx, msg) =
    raise AstroError.Error {
      code = AstroError.ConvergenceFailure,
      context = ctx,
      message = msg
    }

  fun checkFinite (ctx, name, x) =
    if Real.isFinite x then ()
    else invalidArg (ctx, name ^ " must be finite")

  (* ---- Adaptive Gauss-Kronrod Quadrature via Integrate.quad ---- *)

  fun adaptiveQuad (ctx, f : real -> real, a : real, b : real) : real =
    if Real.== (a, b) then 0.0
    else
      let
        val res =
          Integrate.quad {absTol = 1.0e~15, relTol = 1.0e~13, maxSubdivisions = 128}
            (f, Integrate.Finite a, Integrate.Finite b)
          handle MathError.Error {msg, ...} => convergenceFailure (ctx, msg)
        val total = #value res
        val totalErr = #absError res
      in
        if #converged res orelse totalErr <= 1.0e~8 * Real.max (1.0, Real.abs total) then
          total
        else
          convergenceFailure (ctx, "adaptive Gauss-Kronrod quadrature did not converge")
      end

  (* ---- Core Physics Helpers ---- *)

  fun nuRelativeDensityAtScaleFactor (nuFactorMassless, nuPrefMassive, nuY0) a =
    if List.null nuY0 then nuFactorMassless
    else
      let
        fun sumMassive ([], acc) = acc
          | sumMassive (y0 :: rest, acc) =
              let
                val arg = komatsuK * y0 * a
                val term =
                  if arg <= 0.0 then 1.0
                  else if arg > 1.0e15 then arg
                  else Math.pow (1.0 + Math.pow (arg, komatsuP), komatsuInvP)
              in
                sumMassive (rest, acc + term)
              end
      in
        nuFactorMassless + nuPrefMassive * sumMassive (nuY0, 0.0)
      end

  fun nuRelativeDensityFrom (nuFactorMassless, nuPrefMassive, nuY0) zp1 =
    nuRelativeDensityAtScaleFactor (nuFactorMassless, nuPrefMassive, nuY0) (1.0 / zp1)

  fun deDensityScale (darkEnergy : dark_energy) z =
    case darkEnergy of
      Lambda => 1.0
    | ConstantW w0 =>
        Math.exp (3.0 * (1.0 + w0) * Special.log1p z)
    | ChevallierPolarskiLinder {w0, wa} =>
        let
          val zp1 = 1.0 + z
        in
          Math.exp (3.0 * (1.0 + w0 + wa) * Special.log1p z - 3.0 * wa * z / zp1)
        end

  (* Evaluate a^k * f_de(a) directly in scale-factor space a = 1/(1+z) >= 0,
     avoiding 0 * (+inf) and (+inf)/(+inf) NaN as a -> 0. *)
  fun deScalePowA (darkEnergy : dark_energy, k : real, a : real) : real =
    case darkEnergy of
      Lambda =>
        if a <= 0.0 then 0.0
        else if Real.== (k, 4.0) then let val a2 = a * a in a2 * a2 end
        else if Real.== (k, 3.0) then a * a * a
        else if Real.== (k, 2.0) then a * a
        else Math.pow (a, k)
    | ConstantW w0 =>
        let
          val p = k - 3.0 * (1.0 + w0)
        in
          if a <= 0.0 then
            if p > 0.0 then 0.0
            else if Real.== (p, 0.0) then 1.0
            else Real.posInf
          else
            let
              val expo = p * Math.ln a
            in
              if expo < ~745.0 then 0.0
              else if expo > 709.0 then Real.posInf
              else Math.exp expo
            end
        end
    | ChevallierPolarskiLinder {w0, wa} =>
        let
          val p = k - 3.0 * (1.0 + w0 + wa)
        in
          if a <= 0.0 then
            if p > 0.0 then 0.0
            else if Real.== (p, 0.0) then Math.exp (~3.0 * wa)
            else Real.posInf
          else
            let
              val expo = p * Math.ln a - 3.0 * wa * (1.0 - a)
            in
              if expo < ~745.0 then 0.0
              else if expo > 709.0 then Real.posInf
              else Math.exp expo
            end
        end

  fun buildCosmo (ctx, p : params, flatOverride : bool) : t =
    let
      val _ = checkFinite (ctx, "h0", #h0 p)
      val _ = if #h0 p <= 0.0 then invalidArg (ctx, "h0 must be > 0") else ()
      val _ = checkFinite (ctx, "omegaM0", #omegaM0 p)
      val _ = if #omegaM0 p < 0.0 then invalidArg (ctx, "omegaM0 must be >= 0") else ()
      val _ = checkFinite (ctx, "omegaDe0", #omegaDe0 p)
      val _ =
        case #omegaB0 p of
          NONE => ()
        | SOME ob0 =>
            (checkFinite (ctx, "omegaB0", ob0);
             if ob0 < 0.0 then invalidArg (ctx, "omegaB0 must be >= 0")
             else if ob0 > #omegaM0 p then invalidArg (ctx, "omegaB0 cannot exceed omegaM0")
             else ())
      val _ = checkFinite (ctx, "tCmb0K", #tCmb0K p)
      val _ = if #tCmb0K p < 0.0 then invalidArg (ctx, "tCmb0K must be >= 0") else ()
      val _ = checkFinite (ctx, "nEff", #nEff p)
      val _ = if #nEff p < 0.0 then invalidArg (ctx, "nEff must be >= 0") else ()
      val _ =
        List.app (fn m =>
          (checkFinite (ctx, "mNuEv", m);
           if m < 0.0 then invalidArg (ctx, "mNuEv entries must be >= 0") else ()))
          (#mNuEv p)
      val _ =
        case #darkEnergy p of
          Lambda => ()
        | ConstantW w0 => checkFinite (ctx, "w0", w0)
        | ChevallierPolarskiLinder {w0, wa} =>
            (checkFinite (ctx, "w0", w0);
             checkFinite (ctx, "wa", wa))

      val _ =
        if not (List.null (#mNuEv p)) then
          let
            val nFloor =
              if #nEff p > 1.0e6 then invalidArg (ctx, "nEff is too large for massive neutrino list")
              else Real.floor (#nEff p)
          in
            if List.length (#mNuEv p) <> nFloor then
              invalidArg (ctx, "length of mNuEv must equal floor(nEff) when non-empty")
            else ()
          end
        else ()

      val h0Si = #h0 p / (1000.0 * AstroConst.pcMeters)
      val rhoCrit0 = 3.0 * h0Si * h0Si / (8.0 * AstroConst.pi * AstroConst.gravConst)
      val hubbleDistMpc = (AstroConst.c / 1000.0) / #h0 p
      val hubbleTimeGyr =
        (1000.0 * AstroConst.pcMeters) /
        (#h0 p * 1.0e9 * AstroConst.julianYearDays * AstroConst.secondsPerDay)

      val omegaGamma0 =
        if Real.== (#tCmb0K p, 0.0) then 0.0
        else
          let
            val t = #tCmb0K p
            val t4 = t * t * t * t
            val c3 = AstroConst.c * AstroConst.c * AstroConst.c
          in
            (4.0 * AstroConst.sigmaStefan / c3) * t4 / rhoCrit0
          end

      val (nuFactorMassless, nuPrefMassive, nuY0) =
        if Real.== (#tCmb0K p, 0.0) orelse Real.== (#nEff p, 0.0) then
          (0.0, 0.0, [])
        else if List.null (#mNuEv p) then
          (nuPrefactor * #nEff p, 0.0, [])
        else
          let
            val nNeutrinos = Real.floor (#nEff p)
            val neffPerNu = #nEff p / Real.fromInt nNeutrinos
            val tNu0 = tNu0Ratio * #tCmb0K p
            val kBTnu0 = kBoltzmannEvPerK * tNu0
            val (zeros, positives) = List.partition (fn m => Real.== (m, 0.0)) (#mNuEv p)
            val pref = nuPrefactor * neffPerNu
            val ml = pref * Real.fromInt (List.length zeros)
            val y0s = List.map (fn m => m / kBTnu0) positives
          in
            (ml, pref, y0s)
          end

      val omegaNu0 = omegaGamma0 * nuRelativeDensityFrom (nuFactorMassless, nuPrefMassive, nuY0) 1.0
      val (resolvedParams, omegaK0) =
        if flatOverride then
          let
            val ode0 = 1.0 - #omegaM0 p - omegaGamma0 - omegaNu0
            val p' = {
              name = #name p,
              h0 = #h0 p,
              omegaM0 = #omegaM0 p,
              omegaDe0 = ode0,
              omegaB0 = #omegaB0 p,
              tCmb0K = #tCmb0K p,
              nEff = #nEff p,
              mNuEv = #mNuEv p,
              darkEnergy = #darkEnergy p
            }
          in
            (p', 0.0)
          end
        else
          (p, 1.0 - #omegaM0 p - #omegaDe0 p - omegaGamma0 - omegaNu0)
    in
      {
        params = resolvedParams,
        omegaK0 = omegaK0,
        omegaGamma0 = omegaGamma0,
        omegaNu0 = omegaNu0,
        hubbleDistMpc = hubbleDistMpc,
        hubbleTimeGyr = hubbleTimeGyr,
        nuFactorMassless = nuFactorMassless,
        nuPrefMassive = nuPrefMassive,
        nuY0 = nuY0
      }
    end

  fun make p = buildCosmo ("AstroCosmo.make", p, false)

  fun flatLambdaCdm {h0, omegaM0, tCmb0K} =
    buildCosmo ("AstroCosmo.flatLambdaCdm", {
      name = "FlatLambdaCDM",
      h0 = h0,
      omegaM0 = omegaM0,
      omegaDe0 = 0.0,
      omegaB0 = NONE,
      tCmb0K = tCmb0K,
      nEff = 3.046,
      mNuEv = [],
      darkEnergy = Lambda
    }, true)

  val planck18 =
    buildCosmo ("AstroCosmo.planck18", {
      name = "Planck18",
      h0 = 67.66,
      omegaM0 = 0.30966,
      omegaDe0 = 0.0,
      omegaB0 = SOME 0.04897,
      tCmb0K = 2.7255,
      nEff = 3.046,
      mNuEv = [0.0, 0.0, 0.06],
      darkEnergy = Lambda
    }, true)

  val planck15 =
    buildCosmo ("AstroCosmo.planck15", {
      name = "Planck15",
      h0 = 67.74,
      omegaM0 = 0.3075,
      omegaDe0 = 0.0,
      omegaB0 = SOME 0.0486,
      tCmb0K = 2.7255,
      nEff = 3.046,
      mNuEv = [0.0, 0.0, 0.06],
      darkEnergy = Lambda
    }, true)

  val wmap9 =
    buildCosmo ("AstroCosmo.wmap9", {
      name = "WMAP9",
      h0 = 69.32,
      omegaM0 = 0.2865,
      omegaDe0 = 0.0,
      omegaB0 = SOME 0.04628,
      tCmb0K = 2.7255,
      nEff = 3.046,
      mNuEv = [],
      darkEnergy = Lambda
    }, true)

  val wmap7 =
    buildCosmo ("AstroCosmo.wmap7", {
      name = "WMAP7",
      h0 = 70.4,
      omegaM0 = 0.272,
      omegaDe0 = 0.0,
      omegaB0 = SOME 0.0455,
      tCmb0K = 2.7255,
      nEff = 3.046,
      mNuEv = [],
      darkEnergy = Lambda
    }, true)

  fun paramsOf (c : t) = #params c
  fun omegaK0 (c : t) = #omegaK0 c
  fun hubbleDistanceMpc (c : t) = #hubbleDistMpc c
  fun hubbleTimeGyr (c : t) = #hubbleTimeGyr c

  fun checkRedshift (ctx, z) =
    if Real.isFinite z andalso z > ~1.0 then ()
    else invalidArg (ctx, "redshift z must be finite and > -1")

  fun efuncSq (ctx, c : t, z : real) : real =
    let
      val p = #params c
      val zp1 = 1.0 + z
      val zp1_2 = zp1 * zp1
      val zp1_3 = zp1_2 * zp1
      val zp1_4 = zp1_2 * zp1_2
      val nuRel = nuRelativeDensityFrom (#nuFactorMassless c, #nuPrefMassive c, #nuY0 c) zp1
      val radTerm = #omegaGamma0 c * zp1_4 * (1.0 + nuRel)
      val matTerm = #omegaM0 p * zp1_3
      val curvTerm = #omegaK0 c * zp1_2
      val deTerm = #omegaDe0 p * deDensityScale (#darkEnergy p) z
      val e2 = matTerm + curvTerm + deTerm + radTerm
    in
      if Real.isFinite e2 andalso e2 > 0.0 then e2
      else outOfRange (ctx, "E(z)^2 is non-positive or non-finite")
    end

  fun efunc c z =
    let
      val _ = checkRedshift ("AstroCosmo.efunc", z)
    in
      Math.sqrt (efuncSq ("AstroCosmo.efunc", c, z))
    end

  fun invEfunc c z =
    let
      val _ = checkRedshift ("AstroCosmo.invEfunc", z)
    in
      1.0 / Math.sqrt (efuncSq ("AstroCosmo.invEfunc", c, z))
    end

  fun hubbleZ c z =
    let
      val _ = checkRedshift ("AstroCosmo.hubbleZ", z)
    in
      #h0 (#params c) * Math.sqrt (efuncSq ("AstroCosmo.hubbleZ", c, z))
    end

  fun omegaM c z =
    let
      val _ = checkRedshift ("AstroCosmo.omegaM", z)
      val zp1 = 1.0 + z
      val e2 = efuncSq ("AstroCosmo.omegaM", c, z)
    in
      #omegaM0 (#params c) * zp1 * zp1 * zp1 / e2
    end

  fun omegaDe c z =
    let
      val _ = checkRedshift ("AstroCosmo.omegaDe", z)
      val e2 = efuncSq ("AstroCosmo.omegaDe", c, z)
      val p = #params c
    in
      #omegaDe0 p * deDensityScale (#darkEnergy p) z / e2
    end

  fun criticalDensityKgM3 c z =
    let
      val _ = checkRedshift ("AstroCosmo.criticalDensityKgM3", z)
      val hz = #h0 (#params c) * Math.sqrt (efuncSq ("AstroCosmo.criticalDensityKgM3", c, z))
      val hzSi = hz / (1000.0 * AstroConst.pcMeters)
    in
      3.0 * hzSi * hzSi / (8.0 * AstroConst.pi * AstroConst.gravConst)
    end

  (* Integrand factor sqrt(Omega_gamma0*(1+nu) + Omega_m0*s^2 + Omega_k0*s^4 + Omega_de0*s^8*f_de(s^2))
     where s = 1 / sqrt(1 + z') and a = s^2. Returns +inf if stiff positive DE diverges as s -> 0. *)
  fun scaledSqrtS (ctx, c : t, s : real) : real =
    let
      val p = #params c
      val s2 = s * s
      val s4 = s2 * s2
      val nuRel = nuRelativeDensityAtScaleFactor (#nuFactorMassless c, #nuPrefMassive c, #nuY0 c) s2
      val radTerm = #omegaGamma0 c * (1.0 + nuRel)
      val matTerm = #omegaM0 p * s2
      val curvTerm = #omegaK0 c * s4
      val deTerm =
        if Real.== (#omegaDe0 p, 0.0) then 0.0
        else #omegaDe0 p * deScalePowA (#darkEnergy p, 4.0, s2)
      val rad = radTerm + matTerm + curvTerm + deTerm
    in
      if Real.isNan rad orelse rad <= 0.0 then
        outOfRange (ctx, "E(z)^2 is non-positive or non-finite")
      else if not (Real.isFinite rad) then
        Real.posInf
      else
        Math.sqrt rad
    end

  fun comovingDistanceIntegral (ctx, c : t, z1 : real, z2 : real) : real =
    if Real.== (z1, z2) then 0.0
    else if z1 >= ~0.5 andalso z2 >= ~0.5 andalso z1 <= 10.0 andalso z2 <= 10.0 then
      adaptiveQuad (ctx, fn z => 1.0 / Math.sqrt (efuncSq (ctx, c, z)), z1, z2)
    else
      let
        val s1 = 1.0 / Math.sqrt (1.0 + z1)
        val s2 = 1.0 / Math.sqrt (1.0 + z2)
      in
        adaptiveQuad (ctx, fn s =>
          if s <= 0.0 then 0.0
          else
            let val sq = scaledSqrtS (ctx, c, s) in
              if Real.isFinite sq then 2.0 * s / sq else 0.0
            end, s2, s1)
      end

  fun comovingDistanceMpc c z =
    let
      val _ = checkRedshift ("AstroCosmo.comovingDistanceMpc", z)
    in
      #hubbleDistMpc c * comovingDistanceIntegral ("AstroCosmo.comovingDistanceMpc", c, 0.0, z)
    end

  fun transverseFromComoving (c : t, dc : real) : real =
    let
      val dh = #hubbleDistMpc c
      val ok0 = #omegaK0 c
      val chi = dc / dh
      val x = ok0 * chi * chi
    in
      if Real.abs x < 1.0e~4 then
        dc * (1.0 + x * (1.0 / 6.0 + x * (1.0 / 120.0 + x / 5040.0)))
      else if ok0 > 0.0 then
        let
          val sq = Math.sqrt ok0
        in
          (dh / sq) * Math.sinh (sq * chi)
        end
      else
        let
          val sq = Math.sqrt (~ok0)
        in
          (dh / sq) * Math.sin (sq * chi)
        end
    end

  fun comovingTransverseDistanceMpc c z =
    let
      val _ = checkRedshift ("AstroCosmo.comovingTransverseDistanceMpc", z)
      val dc = #hubbleDistMpc c * comovingDistanceIntegral ("AstroCosmo.comovingTransverseDistanceMpc", c, 0.0, z)
    in
      transverseFromComoving (c, dc)
    end

  fun angularDiameterDistanceMpc c z =
    let
      val _ = checkRedshift ("AstroCosmo.angularDiameterDistanceMpc", z)
      val dc = #hubbleDistMpc c * comovingDistanceIntegral ("AstroCosmo.angularDiameterDistanceMpc", c, 0.0, z)
    in
      transverseFromComoving (c, dc) / (1.0 + z)
    end

  fun angularDiameterDistanceZ1Z2Mpc c (z1, z2) =
    let
      val _ = checkRedshift ("AstroCosmo.angularDiameterDistanceZ1Z2Mpc", z1)
      val _ = checkRedshift ("AstroCosmo.angularDiameterDistanceZ1Z2Mpc", z2)
      val _ =
        if z2 < z1 then
          invalidArg ("AstroCosmo.angularDiameterDistanceZ1Z2Mpc", "z2 must be >= z1")
        else ()
    in
      if Real.== (z1, z2) then 0.0
      else
        let
          val dc12 =
            #hubbleDistMpc c *
            comovingDistanceIntegral ("AstroCosmo.angularDiameterDistanceZ1Z2Mpc", c, z1, z2)
        in
          transverseFromComoving (c, dc12) / (1.0 + z2)
        end
    end

  fun luminosityDistanceMpc c z =
    let
      val _ = checkRedshift ("AstroCosmo.luminosityDistanceMpc", z)
      val dc = #hubbleDistMpc c * comovingDistanceIntegral ("AstroCosmo.luminosityDistanceMpc", c, 0.0, z)
    in
      (1.0 + z) * transverseFromComoving (c, dc)
    end

  fun distanceModulus c z =
    let
      val _ = checkRedshift ("AstroCosmo.distanceModulus", z)
      val _ =
        if z <= 0.0 then
          outOfRange ("AstroCosmo.distanceModulus", "redshift z must be > 0 for distanceModulus")
        else ()
      val dc = #hubbleDistMpc c * comovingDistanceIntegral ("AstroCosmo.distanceModulus", c, 0.0, z)
      val dl = (1.0 + z) * transverseFromComoving (c, dc)
    in
      if dl <= 0.0 then
        outOfRange ("AstroCosmo.distanceModulus", "luminosity distance must be > 0")
      else
        5.0 * Math.log10 dl + 25.0
    end

  fun comovingVolumeMpc3 c z =
    let
      val _ = checkRedshift ("AstroCosmo.comovingVolumeMpc3", z)
      val dc = #hubbleDistMpc c * comovingDistanceIntegral ("AstroCosmo.comovingVolumeMpc3", c, 0.0, z)
      val dh = #hubbleDistMpc c
      val ok0 = #omegaK0 c
      val chi = dc / dh
      val x = ok0 * chi * chi
    in
      if Real.abs x < 1.0e~4 then
        ((4.0 * AstroConst.pi) / 3.0) * dc * dc * dc *
        (1.0 + x * (0.2 + x * (2.0 / 105.0 + x / 945.0)))
      else if ok0 > 0.0 then
        let
          val sq = Math.sqrt ok0
          val u = sq * chi
          val dh3 = dh * dh * dh
        in
          (AstroConst.pi * dh3 / (ok0 * sq)) * (Math.sinh (2.0 * u) - 2.0 * u)
        end
      else
        let
          val aok0 = ~ok0
          val sq = Math.sqrt aok0
          val u = sq * chi
          val dh3 = dh * dh * dh
        in
          (AstroConst.pi * dh3 / (aok0 * sq)) * (2.0 * u - Math.sin (2.0 * u))
        end
    end

  fun differentialComovingVolumeMpc3Sr c z =
    let
      val _ = checkRedshift ("AstroCosmo.differentialComovingVolumeMpc3Sr", z)
      val dc = #hubbleDistMpc c * comovingDistanceIntegral ("AstroCosmo.differentialComovingVolumeMpc3Sr", c, 0.0, z)
      val dm = transverseFromComoving (c, dc)
      val ez = Math.sqrt (efuncSq ("AstroCosmo.differentialComovingVolumeMpc3Sr", c, z))
    in
      #hubbleDistMpc c * dm * dm / ez
    end

  fun lookbackTimeGyr c z =
    let
      val _ = checkRedshift ("AstroCosmo.lookbackTimeGyr", z)
      val integral =
        if Real.== (z, 0.0) then 0.0
        else if z >= ~0.5 andalso z <= 10.0 then
          adaptiveQuad ("AstroCosmo.lookbackTimeGyr", fn z' =>
            1.0 / ((1.0 + z') * Math.sqrt (efuncSq ("AstroCosmo.lookbackTimeGyr", c, z'))),
            0.0, z)
        else
          let
            val sMin = 1.0 / Math.sqrt (1.0 + z)
          in
            adaptiveQuad ("AstroCosmo.lookbackTimeGyr", fn s =>
              if s <= 0.0 then 0.0
              else
                let val sq = scaledSqrtS ("AstroCosmo.lookbackTimeGyr", c, s) in
                  if Real.isFinite sq then 2.0 * s * s * s / sq else 0.0
                end,
              sMin, 1.0)
          end
    in
      #hubbleTimeGyr c * integral
    end

  fun ageGyr c z =
    let
      val _ = checkRedshift ("AstroCosmo.ageGyr", z)
      val p = #params c
      val sMax = 1.0 / Math.sqrt (1.0 + z)
      val integral =
        if #omegaGamma0 c > 0.0 then
          adaptiveQuad ("AstroCosmo.ageGyr", fn s =>
            if s <= 0.0 then 0.0
            else
              let val sq = scaledSqrtS ("AstroCosmo.ageGyr", c, s) in
                if Real.isFinite sq then 2.0 * s * s * s / sq else 0.0
              end,
            0.0, sMax)
        else if #omegaM0 p > 0.0 then
          adaptiveQuad ("AstroCosmo.ageGyr", fn s =>
            if s <= 0.0 then 0.0
            else
              let
                val s2 = s * s
                val deTerm =
                  if Real.== (#omegaDe0 p, 0.0) then 0.0
                  else #omegaDe0 p * deScalePowA (#darkEnergy p, 3.0, s2)
                val rad = #omegaM0 p + #omegaK0 c * s2 + deTerm
              in
                if Real.isNan rad orelse rad <= 0.0 then
                  outOfRange ("AstroCosmo.ageGyr", "E(z)^2 is non-positive or non-finite")
                else if not (Real.isFinite rad) then 0.0
                else 2.0 * s2 / Math.sqrt rad
              end,
            0.0, sMax)
        else if #omegaK0 c > 0.0 then
          let
            val uMax = 1.0 / (1.0 + z)
          in
            adaptiveQuad ("AstroCosmo.ageGyr", fn u =>
              if u <= 0.0 then
                let
                  val deTerm =
                    if Real.== (#omegaDe0 p, 0.0) then 0.0
                    else #omegaDe0 p * deScalePowA (#darkEnergy p, 2.0, 0.0)
                  val rad = #omegaK0 c + deTerm
                in
                  if Real.isNan rad orelse rad <= 0.0 then
                    outOfRange ("AstroCosmo.ageGyr", "E(z)^2 is non-positive or non-finite")
                  else if not (Real.isFinite rad) then 0.0
                  else 1.0 / Math.sqrt rad
                end
              else
                let
                  val deTerm =
                    if Real.== (#omegaDe0 p, 0.0) then 0.0
                    else #omegaDe0 p * deScalePowA (#darkEnergy p, 2.0, u)
                  val rad = #omegaK0 c + deTerm
                in
                  if Real.isNan rad orelse rad <= 0.0 then
                    outOfRange ("AstroCosmo.ageGyr", "E(z)^2 is non-positive or non-finite")
                  else if not (Real.isFinite rad) then 0.0
                  else 1.0 / Math.sqrt rad
                end,
              0.0, uMax)
          end
        else
          outOfRange ("AstroCosmo.ageGyr", "age integral diverges for matter/radiation-free flat/closed model")
    in
      #hubbleTimeGyr c * integral
    end

  fun kpcProperPerArcmin c z =
    let
      val _ = checkRedshift ("AstroCosmo.kpcProperPerArcmin", z)
      val da = angularDiameterDistanceMpc c z
    in
      da * 1000.0 * (60.0 * AstroConst.arcsecToRad)
    end

  fun arcsecPerKpcProper c z =
    let
      val _ = checkRedshift ("AstroCosmo.arcsecPerKpcProper", z)
      val _ =
        if z <= 0.0 then
          outOfRange ("AstroCosmo.arcsecPerKpcProper", "redshift z must be > 0")
        else ()
      val da = angularDiameterDistanceMpc c z
    in
      if da <= 0.0 then
        outOfRange ("AstroCosmo.arcsecPerKpcProper", "angular diameter distance must be > 0")
      else
        (0.001 / da) * AstroConst.radToArcsec
    end

  fun zAtValue {func, target, zMin, zMax, tol} =
    let
      val _ = checkFinite ("AstroCosmo.zAtValue", "target", target)
      val _ = checkFinite ("AstroCosmo.zAtValue", "zMin", zMin)
      val _ = checkFinite ("AstroCosmo.zAtValue", "zMax", zMax)
      val _ = checkFinite ("AstroCosmo.zAtValue", "tol", tol)
      val _ =
        if tol < 0.0 then invalidArg ("AstroCosmo.zAtValue", "tol must be >= 0")
        else if zMin > zMax then invalidArg ("AstroCosmo.zAtValue", "zMin must be <= zMax")
        else ()

      fun eval z =
        let
          val y = func z - target
        in
          if Real.isFinite y then y
          else convergenceFailure ("AstroCosmo.zAtValue", "func returned non-finite value")
        end

      val fMin = eval zMin
      val fMax = eval zMax
    in
      if Real.== (fMin, 0.0) then zMin
      else if Real.== (fMax, 0.0) then zMax
      else if Real.== (zMin, zMax) then
        outOfRange ("AstroCosmo.zAtValue", "target value not achieved at zMin = zMax")
      else
        let
          fun findBracket () =
            if (fMin < 0.0 andalso fMax > 0.0) orelse (fMin > 0.0 andalso fMax < 0.0) then
              SOME (zMin, zMax)
            else
              let
                (* Scan linear and log-spaced grid points to bracket non-monotonic or steep functions. *)
                val nLin = 64
                fun scanLin (i, prevZ, prevF) =
                  if i > nLin then NONE
                  else
                    let
                      val frac = Real.fromInt i / Real.fromInt nLin
                      val zi = if i = nLin then zMax else zMin + frac * (zMax - zMin)
                      val fi = if i = nLin then fMax else eval zi
                    in
                      if Real.== (fi, 0.0) then SOME (zi, zi)
                      else if (prevF < 0.0 andalso fi > 0.0) orelse (prevF > 0.0 andalso fi < 0.0) then
                        SOME (prevZ, zi)
                      else
                        scanLin (i + 1, zi, fi)
                    end
              in
                case scanLin (1, zMin, fMin) of
                  SOME b => SOME b
                | NONE =>
                    if zMin >= 0.0 andalso zMax > 1.0e~6 then
                      let
                        val zLo = Real.max (zMin, 1.0e~8)
                        val logLo = Math.ln zLo
                        val logHi = Math.ln zMax
                        val nLog = 64
                        fun scanLog (i, prevZ, prevF) =
                          if i > nLog then NONE
                          else
                            let
                              val frac = Real.fromInt i / Real.fromInt nLog
                              val zi = if i = nLog then zMax else Math.exp (logLo + frac * (logHi - logLo))
                              val fi = if i = nLog then fMax else eval zi
                            in
                              if Real.== (fi, 0.0) then SOME (zi, zi)
                              else if (prevF < 0.0 andalso fi > 0.0) orelse (prevF > 0.0 andalso fi < 0.0) then
                                SOME (prevZ, zi)
                              else
                                scanLog (i + 1, zi, fi)
                            end
                      in
                        scanLog (1, zMin, fMin)
                      end
                    else NONE
              end
        in
          case findBracket () of
            NONE =>
              outOfRange ("AstroCosmo.zAtValue", "target value is not bracketed in [zMin, zMax]")
          | SOME (a, b) =>
              if Real.== (a, b) then a
              else
                let
                  val res =
                    Optimize.brent {
                      f = eval,
                      a = a,
                      b = b,
                      tol = tol,
                      maxIter = 200
                    }
                    handle MathError.Error {msg, ...} =>
                      convergenceFailure ("AstroCosmo.zAtValue", msg)
                in
                  if #converged res then #root res
                  else convergenceFailure ("AstroCosmo.zAtValue", "Brent root finder did not converge")
                end
        end
    end
end
