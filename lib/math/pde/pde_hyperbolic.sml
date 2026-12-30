(* 1D finite-volume hyperbolic conservation laws and convection-diffusion:
   Upwind, Lax-Friedrichs, Roe (with Harten entropy fix), Osher-Solomon,
   HLL, HLLC, exact 1D Euler gas-dynamics Riemann solver, TVD MUSCL slope
   limiters, 5th-order WENO5 reconstruction, and SSP-RK3 / stiff BDF integration.

   Implements: PDE_HYPERBOLIC *)
structure PdeHyperbolic :> PDE_HYPERBOLIC =
struct
  datatype flux_scheme =
      Upwind
    | LaxFriedrichs
    | Roe
    | Osher
    | Hll
    | Hllc

  datatype limiter =
      Minmod
    | VanLeer
    | Superbee
    | Mc

  datatype reconstruction =
      PieceConst
    | Muscl of limiter
    | Weno5

  datatype time_integrator =
      SspRk3
    | BdfStiff

  datatype bc_kind =
      Transmissive
    | Periodic
    | Reflective
    | FixedState of RealVector.vector
    | TimeVarying of real -> RealVector.vector

  type euler_state = {
    rho : real,
    u : real,
    p : real
  }

  type euler_riemann_solution = {
    pStar : real,
    uStar : real,
    rhoStarL : real,
    rhoStarR : real,
    leftWave : string,
    rightWave : string,
    sample : real -> euler_state
  }

  type conservation_law = {
    numVars : int,
    flux : RealVector.vector -> RealVector.vector,
    maxWaveSpeed : RealVector.vector -> real,
    roeFlux : (RealVector.vector * RealVector.vector -> RealVector.vector) option,
    osherFlux : (RealVector.vector * RealVector.vector -> RealVector.vector) option,
    hllcFlux : (RealVector.vector * RealVector.vector -> RealVector.vector) option,
    source : ({x : real, t : real, u : RealVector.vector} -> RealVector.vector) option,
    diffusion : ({x : real, t : real, u : RealVector.vector, ux : RealVector.vector} -> RealVector.vector) option
  }

  type options = {
    fluxScheme : flux_scheme,
    reconstruction : reconstruction,
    integrator : time_integrator,
    cfl : real,
    fixedDt : real option,
    entropyFix : real,
    rtol : real,
    atol : real,
    limits : PdeLimits.t option
  }

  type solution = {
    fluxScheme : flux_scheme,
    reconstruction : reconstruction,
    t0 : real,
    tEnd : real,
    numVars : int,
    nx : int,
    dx : real,
    xs : RealVector.vector,
    uFinal : RealVector.vector vector,
    initialMass : RealVector.vector,
    finalMass : RealVector.vector,
    steps : int,
    maxSpeed : real
  }

  val defaultOptions : options = {
    fluxScheme = Hll,
    reconstruction = Muscl VanLeer,
    integrator = SspRk3,
    cfl = 0.45,
    fixedDt = NONE,
    entropyFix = 1.0e~2,
    rtol = 1.0e~6,
    atol = 1.0e~9,
    limits = NONE
  }

  (* ---- 1D Ideal-Gas Euler Utilities & Exact Riemann Solver (d03px) ---- *)

  fun checkGamma (ctx : string, gamma : real) : unit =
    if not (Real.isFinite gamma) orelse gamma <= 1.0 then
      PdeError.fail (PdeError.InvalidConfig, ctx ^ ": gamma must be finite and > 1.0")
    else ()

  fun eulerPrimToCons {gamma : real} ({rho, u, p} : euler_state) : RealVector.vector =
    let
      val ctx = "PdeHyperbolic.eulerPrimToCons"
      val () = checkGamma (ctx, gamma)
      val () = PdeInternal.checkFiniteReal (ctx ^ " rho", rho)
      val () = PdeInternal.checkFiniteReal (ctx ^ " u", u)
      val () = PdeInternal.checkFiniteReal (ctx ^ " p", p)
      val () =
        if rho <= 0.0 then PdeError.fail (PdeError.InvalidDomain, ctx ^ ": density must be positive")
        else if p < 0.0 then PdeError.fail (PdeError.InvalidDomain, ctx ^ ": pressure must be non-negative")
        else ()
      val eTot = p / (gamma - 1.0) + 0.5 * rho * u * u
    in
      RealVector.fromList [rho, rho * u, eTot]
    end

  fun eulerConsToPrim {gamma : real} (uVec : RealVector.vector) : euler_state =
    let
      val ctx = "PdeHyperbolic.eulerConsToPrim"
      val () = checkGamma (ctx, gamma)
      val () = PdeInternal.checkVecLen (ctx, 3, uVec)
      val rho = RealVector.sub (uVec, 0)
      val mom = RealVector.sub (uVec, 1)
      val eTot = RealVector.sub (uVec, 2)
      val () =
        if rho <= 0.0 then
          PdeError.fail (PdeError.InvalidDomain, ctx ^ ": density must be positive")
        else ()
      val u = mom / rho
      val p = (gamma - 1.0) * (eTot - 0.5 * rho * u * u)
    in
      {rho = rho, u = u, p = Real.max (1.0e~14, p)}
    end

  fun eulerFluxVec (gamma : real) (uVec : RealVector.vector) : RealVector.vector =
    let
      val {rho, u, p} = eulerConsToPrim {gamma = gamma} uVec
      val eTot = RealVector.sub (uVec, 2)
    in
      RealVector.fromList [rho * u, rho * u * u + p, u * (eTot + p)]
    end

  fun eulerMaxSpeed (gamma : real) (uVec : RealVector.vector) : real =
    let
      val {rho, u, p} = eulerConsToPrim {gamma = gamma} uVec
      val a = Math.sqrt (gamma * p / rho)
    in
      Real.abs u + a
    end

  fun hartenAbs (lam : real, eps : real) : real =
    let val a = Real.abs lam
    in
      if a >= eps orelse eps <= 0.0 then a
      else 0.5 * (lam * lam / eps + eps)
    end

  (* Exact analytic 1D Euler Roe flux with Harten entropy fix (d03pu) *)
  fun eulerRoeFlux (gamma : real) (uL : RealVector.vector, uR : RealVector.vector) : RealVector.vector =
    let
      val sL = eulerConsToPrim {gamma = gamma} uL
      val sR = eulerConsToPrim {gamma = gamma} uR
      val eL = RealVector.sub (uL, 2)
      val eR = RealVector.sub (uR, 2)
      val hL = (eL + #p sL) / #rho sL
      val hR = (eR + #p sR) / #rho sR
      val wL = Math.sqrt (#rho sL)
      val wR = Math.sqrt (#rho sR)
      val invW = 1.0 / (wL + wR)
      val uTilde = (wL * #u sL + wR * #u sR) * invW
      val hTilde = (wL * hL + wR * hR) * invW
      val a2 = Real.max (1.0e~14, (gamma - 1.0) * (hTilde - 0.5 * uTilde * uTilde))
      val aTilde = Math.sqrt a2
      val rhoTilde = wL * wR

      val aL = Math.sqrt (gamma * #p sL / #rho sL)
      val aR = Math.sqrt (gamma * #p sR / #rho sR)
      val lam1 = uTilde - aTilde
      val lam2 = uTilde
      val lam3 = uTilde + aTilde
      val eps1 = Real.max (0.05 * aTilde, Real.max (0.0, Real.max (lam1 - (#u sL - aL), (#u sR - aR) - lam1)))
      val eps3 = Real.max (0.05 * aTilde, Real.max (0.0, Real.max (lam3 - (#u sL + aL), (#u sR + aR) - lam3)))

      val al1 = hartenAbs (lam1, eps1)
      val al2 = Real.abs lam2
      val al3 = hartenAbs (lam3, eps3)

      val dRho = #rho sR - #rho sL
      val dU = #u sR - #u sL
      val dP = #p sR - #p sL
      val alpha2 = dRho - dP / a2
      val alpha1 = (dP - rhoTilde * aTilde * dU) / (2.0 * a2)
      val alpha3 = (dP + rhoTilde * aTilde * dU) / (2.0 * a2)

      val fL = eulerFluxVec gamma uL
      val fR = eulerFluxVec gamma uR
      val d0 = al1 * alpha1 + al2 * alpha2 + al3 * alpha3
      val d1 = al1 * alpha1 * (uTilde - aTilde) + al2 * alpha2 * uTilde + al3 * alpha3 * (uTilde + aTilde)
      val d2 = al1 * alpha1 * (hTilde - uTilde * aTilde)
             + al2 * alpha2 * (0.5 * uTilde * uTilde)
             + al3 * alpha3 * (hTilde + uTilde * aTilde)
    in
      RealVector.fromList [
        0.5 * (RealVector.sub (fL, 0) + RealVector.sub (fR, 0) - d0),
        0.5 * (RealVector.sub (fL, 1) + RealVector.sub (fR, 1) - d1),
        0.5 * (RealVector.sub (fL, 2) + RealVector.sub (fR, 2) - d2)
      ]
    end

  (* Exact Dumbser-Toro 3-point Gauss-Legendre Osher-Solomon flux for 1D Euler (d03pv) *)
  fun eulerOsherFlux (gamma : real) (uL : RealVector.vector, uR : RealVector.vector) : RealVector.vector =
    let
      val sL = eulerConsToPrim {gamma = gamma} uL
      val sR = eulerConsToPrim {gamma = gamma} uR
      val fL = eulerFluxVec gamma uL
      val fR = eulerFluxVec gamma uR
      val du0 = RealVector.sub (uR, 0) - RealVector.sub (uL, 0)
      val du1 = RealVector.sub (uR, 1) - RealVector.sub (uL, 1)
      val du2 = RealVector.sub (uR, 2) - RealVector.sub (uL, 2)

      (* 3-point Gauss-Legendre on [0, 1] *)
      val sPts = [(0.5 - 0.5 * Math.sqrt 0.6, 5.0 / 18.0),
                  (0.5, 8.0 / 18.0),
                  (0.5 + 0.5 * Math.sqrt 0.6, 5.0 / 18.0)]

      fun absAMulDu (s : real) : real * real * real =
        let
          val rho = Real.max (1.0e~12, #rho sL + s * (#rho sR - #rho sL))
          val u = #u sL + s * (#u sR - #u sL)
          val p = Real.max (1.0e~12, #p sL + s * (#p sR - #p sL))
          val a2 = gamma * p / rho
          val a = Math.sqrt a2
          val h = a2 / (gamma - 1.0) + 0.5 * u * u
          val g1 = gamma - 1.0
          (* Project conservative jump dU onto left eigenvectors L * dU *)
          val dP = g1 * (du2 - u * du1 + 0.5 * u * u * du0)
          val rhoDu = du1 - u * du0
          val alpha2 = du0 - dP / a2
          val alpha1 = (dP - a * rhoDu) / (2.0 * a2)
          val alpha3 = (dP + a * rhoDu) / (2.0 * a2)
          val l1 = Real.abs (u - a)
          val l2 = Real.abs u
          val l3 = Real.abs (u + a)
        in
          (l1 * alpha1 + l2 * alpha2 + l3 * alpha3,
           l1 * alpha1 * (u - a) + l2 * alpha2 * u + l3 * alpha3 * (u + a),
           l1 * alpha1 * (h - u * a) + l2 * alpha2 * (0.5 * u * u) + l3 * alpha3 * (h + u * a))
        end

      val (i0, i1, i2) =
        List.foldl (fn ((s, w), (a0, a1, a2)) =>
          let val (v0, v1, v2) = absAMulDu s
          in (a0 + w * v0, a1 + w * v1, a2 + w * v2) end) (0.0, 0.0, 0.0) sPts
    in
      RealVector.fromList [
        0.5 * (RealVector.sub (fL, 0) + RealVector.sub (fR, 0) - i0),
        0.5 * (RealVector.sub (fL, 1) + RealVector.sub (fR, 1) - i1),
        0.5 * (RealVector.sub (fL, 2) + RealVector.sub (fR, 2) - i2)
      ]
    end

  (* Exact Toro HLLC 3-wave contact-resolving flux for 1D Euler (d03pw) *)
  fun eulerHllcFlux (gamma : real) (uL : RealVector.vector, uR : RealVector.vector) : RealVector.vector =
    let
      val sL = eulerConsToPrim {gamma = gamma} uL
      val sR = eulerConsToPrim {gamma = gamma} uR
      val eL = RealVector.sub (uL, 2)
      val eR = RealVector.sub (uR, 2)
      val aL = Math.sqrt (gamma * #p sL / #rho sL)
      val aR = Math.sqrt (gamma * #p sR / #rho sR)
      val rhoBar = 0.5 * (#rho sL + #rho sR)
      val aBar = 0.5 * (aL + aR)
      val pStar = Real.max (0.0, 0.5 * (#p sL + #p sR) - 0.5 * (#u sR - #u sL) * rhoBar * aBar)
      fun qFactor (pK : real) : real =
        if pStar <= pK then 1.0
        else Math.sqrt (1.0 + ((gamma + 1.0) / (2.0 * gamma)) * (pStar / pK - 1.0))
      val sWaveL = #u sL - aL * qFactor (#p sL)
      val sWaveR = #u sR + aR * qFactor (#p sR)
      val fL = eulerFluxVec gamma uL
      val fR = eulerFluxVec gamma uR
    in
      if 0.0 <= sWaveL then fL
      else if sWaveR <= 0.0 then fR
      else
        let
          val denom = #rho sL * (sWaveL - #u sL) - #rho sR * (sWaveR - #u sR)
          val sStar =
            if Real.abs denom <= 1.0e~15 then 0.5 * (#u sL + #u sR)
            else (#p sR - #p sL + #rho sL * #u sL * (sWaveL - #u sL) - #rho sR * #u sR * (sWaveR - #u sR)) / denom
          fun starFlux (sK, rhoK, uK, pK, eK, uVecK, fVecK) =
            let
              val factor = rhoK * (sK - uK) / (sK - sStar)
              val uStar0 = factor
              val uStar1 = factor * sStar
              val uStar2 = factor * (eK / rhoK + (sStar - uK) * (sStar + pK / (rhoK * (sK - uK))))
            in
              RealVector.fromList [
                RealVector.sub (fVecK, 0) + sK * (uStar0 - RealVector.sub (uVecK, 0)),
                RealVector.sub (fVecK, 1) + sK * (uStar1 - RealVector.sub (uVecK, 1)),
                RealVector.sub (fVecK, 2) + sK * (uStar2 - RealVector.sub (uVecK, 2))
              ]
            end
        in
          if 0.0 <= sStar then starFlux (sWaveL, #rho sL, #u sL, #p sL, eL, uL, fL)
          else starFlux (sWaveR, #rho sR, #u sR, #p sR, eR, uR, fR)
        end
    end

  fun eulerLaw {gamma : real} : conservation_law =
    let
      val () = checkGamma ("PdeHyperbolic.eulerLaw", gamma)
    in
      {
        numVars = 3,
        flux = eulerFluxVec gamma,
        maxWaveSpeed = eulerMaxSpeed gamma,
        roeFlux = SOME (eulerRoeFlux gamma),
        osherFlux = SOME (eulerOsherFlux gamma),
        hllcFlux = SOME (eulerHllcFlux gamma),
        source = NONE,
        diffusion = NONE
      }
    end

  fun solveEulerRiemann {gamma : real, left : euler_state, right : euler_state} : euler_riemann_solution =
    let
      val ctx = "PdeHyperbolic.solveEulerRiemann"
      val () = checkGamma (ctx, gamma)
      val () = (ignore (eulerPrimToCons {gamma = gamma} left); ignore (eulerPrimToCons {gamma = gamma} right))
      val rhoL = #rho left  val uL = #u left  val pL = #p left
      val rhoR = #rho right val uR = #u right val pR = #p right
      val () =
        if pL <= 0.0 orelse pR <= 0.0 then
          PdeError.fail (PdeError.InvalidDomain, ctx ^ ": left and right pressures must be strictly positive")
        else ()
      val aL = Math.sqrt (gamma * pL / rhoL)
      val aR = Math.sqrt (gamma * pR / rhoR)
      val g1 = (gamma - 1.0) / (2.0 * gamma)
      val g2 = (gamma + 1.0) / (2.0 * gamma)
      val g3 = 2.0 * gamma / (gamma - 1.0)
      val g4 = 2.0 / (gamma - 1.0)
      val g5 = 2.0 / (gamma + 1.0)
      val g6 = (gamma - 1.0) / (gamma + 1.0)
      val g7 = 0.5 * (gamma - 1.0)
      val g8 = gamma - 1.0

      val () =
        if g4 * (aL + aR) <= uR - uL then
          PdeError.fail (PdeError.InvalidDomain, ctx ^ ": initial data generates vacuum")
        else ()

      fun fAndDf (p : real, rhoK : real, pK : real, aK : real) : real * real =
        if p <= pK then
          let
            val pr = p / pK
            val f = g4 * aK * (Math.pow (pr, g1) - 1.0)
            val df = (1.0 / (rhoK * aK)) * Math.pow (pr, ~g2)
          in (f, df) end
        else
          let
            val aConst = g5 / rhoK
            val bConst = g6 * pK
            val qrt = Math.sqrt (aConst / (bConst + p))
            val f = (p - pK) * qrt
            val df = (1.0 - 0.5 * (p - pK) / (bConst + p)) * qrt
          in (f, df) end

      (* Toro hybrid initial pressure guess *)
      val pMin = Real.min (pL, pR)
      val pMax = Real.max (pL, pR)
      val pPv = Real.max (1.0e~8, 0.5 * (pL + pR) - 0.125 * (uR - uL) * (rhoL + rhoR) * (aL + aR))
      val pGuess =
        if pMax / pMin <= 2.0 andalso pMin <= pPv andalso pPv <= pMax then pPv
        else if pPv < pMin then
          let
            val pq = Math.pow (pL / pR, g1)
            val uM = (pq * uL / aL + uR / aR + g4 * (pq - 1.0)) / (pq / aL + 1.0 / aR)
            val ptL = 1.0 + g7 * (uL - uM) / aL
            val ptR = 1.0 + g7 * (uM - uR) / aR
          in Real.max (1.0e~8, 0.5 * (pL * Math.pow (ptL, g3) + pR * Math.pow (ptR, g3))) end
        else
          let
            val geL = Math.sqrt ((g5 / rhoL) / (g6 * pL + pPv))
            val geR = Math.sqrt ((g5 / rhoR) / (g6 * pR + pPv))
          in Real.max (1.0e~8, (geL * pL + geR * pR - (uR - uL)) / (geL + geR)) end

      fun solveP (iter : int, pOld : real) : real =
        if iter >= 100 then
          PdeError.fail (PdeError.ConvergenceFailure, ctx ^ ": Newton iteration did not converge")
        else
          let
            val (fL, dfL) = fAndDf (pOld, rhoL, pL, aL)
            val (fR, dfR) = fAndDf (pOld, rhoR, pR, aR)
            val pNew = pOld - (fL + fR + uR - uL) / (dfL + dfR)
            val pSafe = if pNew <= 0.0 then 1.0e~10 else pNew
            val rel = 2.0 * Real.abs (pSafe - pOld) / (pSafe + pOld)
          in
            if rel < 1.0e~12 then pSafe
            else solveP (iter + 1, pSafe)
          end

      val pStar = solveP (0, pGuess)
      val (fLStar, _) = fAndDf (pStar, rhoL, pL, aL)
      val (fRStar, _) = fAndDf (pStar, rhoR, pR, aR)
      val uStar = 0.5 * (uL + uR) + 0.5 * (fRStar - fLStar)

      val leftIsShock = pStar > pL
      val rightIsShock = pStar > pR
      val pRatioL = pStar / pL
      val pRatioR = pStar / pR

      val rhoStarL =
        if leftIsShock then rhoL * (pRatioL + g6) / (g6 * pRatioL + 1.0)
        else rhoL * Math.pow (pRatioL, 1.0 / gamma)
      val rhoStarR =
        if rightIsShock then rhoR * (pRatioR + g6) / (g6 * pRatioR + 1.0)
        else rhoR * Math.pow (pRatioR, 1.0 / gamma)

      val sShockL = uL - aL * Math.sqrt (g2 * pRatioL + g1)
      val sHeadL = uL - aL
      val sTailL = uStar - aL * Math.pow (pRatioL, g1)

      val sShockR = uR + aR * Math.sqrt (g2 * pRatioR + g1)
      val sHeadR = uR + aR
      val sTailR = uStar + aR * Math.pow (pRatioR, g1)

      fun sample (s : real) : euler_state =
        let val () = PdeInternal.checkFiniteReal (ctx ^ " sample", s)
        in
          if s <= uStar then
            if leftIsShock then
              if s <= sShockL then left else {rho = rhoStarL, u = uStar, p = pStar}
            else
              if s <= sHeadL then left
              else if s > sTailL then {rho = rhoStarL, u = uStar, p = pStar}
              else
                let
                  val c = g5 * (aL + g7 * (uL - s))
                  val rho = rhoL * Math.pow (c / aL, g4)
                  val u = g5 * (aL + g7 * uL + s)
                  val p = pL * Math.pow (c / aL, g3)
                in {rho = rho, u = u, p = p} end
          else
            if rightIsShock then
              if s >= sShockR then right else {rho = rhoStarR, u = uStar, p = pStar}
            else
              if s >= sHeadR then right
              else if s < sTailR then {rho = rhoStarR, u = uStar, p = pStar}
              else
                let
                  val c = g5 * (aR - g7 * (uR - s))
                  val rho = rhoR * Math.pow (c / aR, g4)
                  val u = g5 * (~aR + g7 * uR + s)
                  val p = pR * Math.pow (c / aR, g3)
                in {rho = rho, u = u, p = p} end
        end
      val _ = g8
    in
      {
        pStar = pStar,
        uStar = uStar,
        rhoStarL = rhoStarL,
        rhoStarR = rhoStarR,
        leftWave = if leftIsShock then "shock" else "rarefaction",
        rightWave = if rightIsShock then "shock" else "rarefaction",
        sample = sample
      }
    end

  (* ---- Generic Numerical Fluxes & Reconstructions ---- *)

  fun scalarDeriv (flux : RealVector.vector -> RealVector.vector, u : real) : real =
    let
      val h = PdeInternal.sqrtEps * Real.max (1.0, Real.abs u)
      val fp = RealVector.sub (flux (RealVector.fromList [u + h]), 0)
      val fm = RealVector.sub (flux (RealVector.fromList [u - h]), 0)
    in
      (fp - fm) / (2.0 * h)
    end

  (* Generic numerical |A(uBar)| * dU via finite-difference Jacobian + Lapack.eig *)
  fun genericAbsJacMul (flux : RealVector.vector -> RealVector.vector, numVars : int,
                        uBar : RealVector.vector, du : RealVector.vector, eps : real) : RealVector.vector =
    if numVars = 1 then
      let
        val df = scalarDeriv (flux, RealVector.sub (uBar, 0))
      in
        RealVector.fromList [hartenAbs (df, eps) * RealVector.sub (du, 0)]
      end
    else
      let
        val f0 = flux uBar
        val jacArr = RealArray.array (numVars * numVars, 0.0)
        fun colLoop j =
          if j >= numVars then ()
          else
            let
              val uj = RealVector.sub (uBar, j)
              val h = PdeInternal.sqrtEps * Real.max (1.0, Real.abs uj)
              val uPert = RealVector.tabulate (numVars, fn k =>
                if k = j then uj + h else RealVector.sub (uBar, k))
              val fp = flux uPert
              fun rowLoop i =
                if i >= numVars then ()
                else (
                  RealArray.update (jacArr, i * numVars + j,
                    (RealVector.sub (fp, i) - RealVector.sub (f0, i)) / h);
                  rowLoop (i + 1)
                )
            in
              rowLoop 0; colLoop (j + 1)
            end
        val () = colLoop 0
        val jacTen = Tensor.fromRealVector ([numVars, numVars], RealArray.vector jacArr)
        val {values, vectors} = Lapack.eig jacTen
        val eigV = Tensor.toComplex128RealVector values
        val vecV = Tensor.toComplex128RealVector vectors
        (* Extract real parts of eigenvectors R and solve R * alpha = dU *)
        val rMat = RealArray.tabulate (numVars * numVars, fn k => RealVector.sub (vecV, 2 * k))
        val rhs = RealArray.tabulate (numVars, fn i => RealVector.sub (du, i))
        val alpha =
          PdeInternal.solveDense ("genericAbsJacMul", numVars, rMat, rhs)
          handle PdeError.Error _ =>
            (* Fallback to Rusanov spectral radius if eigenvector matrix is defective *)
            let
              fun maxLam (k, m) =
                if k >= numVars then m
                else
                  let
                    val re = RealVector.sub (eigV, 2 * k)
                    val im = RealVector.sub (eigV, 2 * k + 1)
                    val mag = Math.sqrt (re * re + im * im)
                  in maxLam (k + 1, if mag > m then mag else m) end
              val rhoMax = maxLam (0, 0.0)
            in
              RealArray.tabulate (numVars, fn i => rhoMax * RealVector.sub (du, i))
            end
      in
        RealVector.tabulate (numVars, fn i =>
          let
            fun sumK (k, acc) =
              if k >= numVars then acc
              else
                let
                  val lamRe = RealVector.sub (eigV, 2 * k)
                  val lamIm = RealVector.sub (eigV, 2 * k + 1)
                  val absL =
                    if Real.abs lamIm > 1.0e~8 then Math.sqrt (lamRe * lamRe + lamIm * lamIm)
                    else hartenAbs (lamRe, eps)
                  val rik = RealVector.sub (vecV, 2 * (i * numVars + k))
                in
                  sumK (k + 1, acc + rik * absL * RealArray.sub (alpha, k))
                end
          in sumK (0, 0.0) end)
      end

  fun evalInterfaceFlux (law : conservation_law, scheme : flux_scheme, eps : real)
                        (uL : RealVector.vector, uR : RealVector.vector) : RealVector.vector =
    let
      val nv = #numVars law
      val flux = #flux law
      val maxSp = #maxWaveSpeed law
      fun rusanov () =
        let
          val fL = flux uL
          val fR = flux uR
          val a = Real.max (maxSp uL, maxSp uR)
        in
          RealVector.tabulate (nv, fn c =>
            0.5 * (RealVector.sub (fL, c) + RealVector.sub (fR, c))
            - 0.5 * a * (RealVector.sub (uR, c) - RealVector.sub (uL, c)))
        end
    in
      case scheme of
        LaxFriedrichs => rusanov ()
      | Hll =>
          if nv = 1 then
            let
              val fL = flux uL
              val fR = flux uR
              val aL = scalarDeriv (flux, RealVector.sub (uL, 0))
              val aR = scalarDeriv (flux, RealVector.sub (uR, 0))
              val sL = Real.min (aL, aR)
              val sR = Real.max (aL, aR)
            in
              if 0.0 <= sL then fL
              else if sR <= 0.0 then fR
              else
                RealVector.fromList [
                  (sR * RealVector.sub (fL, 0) - sL * RealVector.sub (fR, 0)
                   + sL * sR * (RealVector.sub (uR, 0) - RealVector.sub (uL, 0))) / (sR - sL)
                ]
            end
          else
            let
              val fL = flux uL
              val fR = flux uR
              val a = Real.max (maxSp uL, maxSp uR)
              val sL = ~a
              val sR = a
            in
              if a <= 1.0e~15 then
                RealVector.tabulate (nv, fn c => 0.5 * (RealVector.sub (fL, c) + RealVector.sub (fR, c)))
              else
                RealVector.tabulate (nv, fn c =>
                  (sR * RealVector.sub (fL, c) - sL * RealVector.sub (fR, c)
                   + sL * sR * (RealVector.sub (uR, c) - RealVector.sub (uL, c))) / (sR - sL))
            end
      | Hllc =>
          (case #hllcFlux law of
             SOME f => f (uL, uR)
           | NONE => evalInterfaceFlux (law, Hll, eps) (uL, uR))
      | Roe =>
          (case #roeFlux law of
             SOME f => f (uL, uR)
           | NONE =>
               if nv = 1 then
                 let
                   val xL = RealVector.sub (uL, 0)
                   val xR = RealVector.sub (uR, 0)
                   val fL = RealVector.sub (flux uL, 0)
                   val fR = RealVector.sub (flux uR, 0)
                   val a =
                     if Real.abs (xR - xL) > 1.0e~14 then (fR - fL) / (xR - xL)
                     else scalarDeriv (flux, 0.5 * (xL + xR))
                   val absA = hartenAbs (a, eps)
                 in
                   RealVector.fromList [0.5 * (fL + fR) - 0.5 * absA * (xR - xL)]
                 end
               else
                 let
                   val fL = flux uL
                   val fR = flux uR
                   val uBar = RealVector.tabulate (nv, fn c => 0.5 * (RealVector.sub (uL, c) + RealVector.sub (uR, c)))
                   val du = RealVector.tabulate (nv, fn c => RealVector.sub (uR, c) - RealVector.sub (uL, c))
                   val diss = genericAbsJacMul (flux, nv, uBar, du, eps)
                 in
                   RealVector.tabulate (nv, fn c =>
                     0.5 * (RealVector.sub (fL, c) + RealVector.sub (fR, c) - RealVector.sub (diss, c)))
                 end)
      | Upwind =>
          (case #roeFlux law of
             SOME f => f (uL, uR)
           | NONE => evalInterfaceFlux (law, Roe, eps) (uL, uR))
      | Osher =>
          (case #osherFlux law of
             SOME f => f (uL, uR)
           | NONE =>
               let
                 val fL = flux uL
                 val fR = flux uR
                 val du = RealVector.tabulate (nv, fn c => RealVector.sub (uR, c) - RealVector.sub (uL, c))
                 val sPts = [(0.5 - 0.5 * Math.sqrt 0.6, 5.0 / 18.0),
                             (0.5, 8.0 / 18.0),
                             (0.5 + 0.5 * Math.sqrt 0.6, 5.0 / 18.0)]
                 val acc = RealArray.array (nv, 0.0)
                 val () = List.app (fn (s, w) =>
                   let
                     val uS = RealVector.tabulate (nv, fn c =>
                       RealVector.sub (uL, c) + s * RealVector.sub (du, c))
                     val dS = genericAbsJacMul (flux, nv, uS, du, 0.0)
                     fun lp c = if c >= nv then () else (
                       RealArray.update (acc, c, RealArray.sub (acc, c) + w * RealVector.sub (dS, c));
                       lp (c + 1))
                   in lp 0 end) sPts
               in
                 RealVector.tabulate (nv, fn c =>
                   0.5 * (RealVector.sub (fL, c) + RealVector.sub (fR, c) - RealArray.sub (acc, c)))
               end)
    end

  fun evalLimiter (lim : limiter, r : real) : real =
    if not (Real.isFinite r) orelse r <= 0.0 then 0.0
    else
      case lim of
        Minmod => Real.min (1.0, r)
      | VanLeer => (r + Real.abs r) / (1.0 + Real.abs r)
      | Superbee => Real.max (Real.min (2.0 * r, 1.0), Real.min (r, 2.0))
      | Mc => Real.min (2.0 * r, Real.min (0.5 * (1.0 + r), 2.0))

  (* 5th-order Jiang-Shu / WENO-Z reconstruction from 5-point stencil (v0, v1, v2, v3, v4) *)
  fun weno5Scalar (v0 : real, v1 : real, v2 : real, v3 : real, v4 : real) : real =
    let
      val p0 = (2.0 * v0 - 7.0 * v1 + 11.0 * v2) / 6.0
      val p1 = (~v1 + 5.0 * v2 + 2.0 * v3) / 6.0
      val p2 = (2.0 * v2 + 5.0 * v3 - v4) / 6.0

      val d0a = v0 - 2.0 * v1 + v2
      val d0b = v0 - 4.0 * v1 + 3.0 * v2
      val b0 = (13.0 / 12.0) * d0a * d0a + 0.25 * d0b * d0b

      val d1a = v1 - 2.0 * v2 + v3
      val d1b = v1 - v3
      val b1 = (13.0 / 12.0) * d1a * d1a + 0.25 * d1b * d1b

      val d2a = v2 - 2.0 * v3 + v4
      val d2b = 3.0 * v2 - 4.0 * v3 + v4
      val b2 = (13.0 / 12.0) * d2a * d2a + 0.25 * d2b * d2b

      val tau5 = Real.abs (b0 - b2)
      val epsZ = 1.0e~40
      val r0 = tau5 / (b0 + epsZ)
      val r1 = tau5 / (b1 + epsZ)
      val r2 = tau5 / (b2 + epsZ)
      val a0 = 0.1 * (1.0 + r0 * r0)
      val a1 = 0.6 * (1.0 + r1 * r1)
      val a2 = 0.3 * (1.0 + r2 * r2)
      val invSum = 1.0 / (a0 + a1 + a2)
    in
      (a0 * p0 + a1 * p1 + a2 * p2) * invSum
    end

  fun reflectState (u : RealVector.vector) : RealVector.vector =
    let val nv = RealVector.length u
    in
      RealVector.tabulate (nv, fn c =>
        if c = 1 then ~(RealVector.sub (u, 1)) else RealVector.sub (u, c))
    end

  (* ---- Main Finite-Volume Conservation-Law Solver ---- *)

  fun solve (opts : options)
            {law : conservation_law, xMin : real, xMax : real, nx : int,
             t0 : real, t1 : real, u0, leftBc : bc_kind, rightBc : bc_kind} : solution =
    let
      val ctx = "PdeHyperbolic.solve"
      val lim = PdeInternal.resolveLimits (#limits opts)
      val nv = #numVars law
      val () = PdeInternal.checkComponents (lim, ctx, nv)
      val () = PdeInternal.checkGridNodes (lim, ctx, nx)
      val () = PdeInternal.checkElements (lim, ctx, nx)
      val () = PdeInternal.checkSpan (ctx, xMin, xMax)
      val () =
        if nx < 4 then PdeError.fail (PdeError.InvalidDomain, ctx ^ ": nx must be at least 4") else ()
      val () = PdeInternal.checkFiniteReal (ctx ^ " t0", t0)
      val () = PdeInternal.checkFiniteReal (ctx ^ " t1", t1)
      val () =
        if t1 < t0 then PdeError.fail (PdeError.InvalidConfig, ctx ^ ": t1 must be >= t0") else ()
      val () =
        if not (Real.isFinite (#cfl opts)) orelse #cfl opts <= 0.0 orelse #cfl opts > 1.0 then
          PdeError.fail (PdeError.CflViolation, ctx ^ ": cfl must be in (0.0, 1.0]")
        else if not (Real.isFinite (#entropyFix opts)) orelse #entropyFix opts < 0.0 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": entropyFix must be non-negative")
        else ()
      val () =
        case (leftBc, rightBc) of
          (Periodic, Periodic) => ()
        | (Periodic, _) => PdeError.fail (PdeError.InvalidBoundary, ctx ^ ": Periodic BC must be specified on both ends")
        | (_, Periodic) => PdeError.fail (PdeError.InvalidBoundary, ctx ^ ": Periodic BC must be specified on both ends")
        | _ => ()
      val () = PdeInternal.checkBytes (lim, ctx, IntInf.fromInt ((nx + 6) * nv * 64))

      val dx = (xMax - xMin) / Real.fromInt nx
      val xs = RealVector.tabulate (nx, fn i => xMin + (Real.fromInt i + 0.5) * dx)

      val uInit = Vector.tabulate (nx, fn i =>
        let
          val v = u0 (RealVector.sub (xs, i))
          val () = PdeInternal.checkVecLen (ctx ^ " u0", nv, v)
        in v end)

      fun computeMass (cells : RealVector.vector vector) : RealVector.vector =
        RealVector.tabulate (nv, fn c =>
          let
            fun sumI (i, acc) =
              if i >= nx then dx * acc
              else sumI (i + 1, acc + RealVector.sub (Vector.sub (cells, i), c))
          in sumI (0, 0.0) end)

      val initMass = computeMass uInit
      val ng = 3

      (* Fill padded array of size nx + 2 * ng with ghost cells *)
      fun buildPadded (t : real, cells : RealVector.vector vector) : RealVector.vector array =
        let
          val pad = Array.array (nx + 2 * ng, PdeInternal.vecZero nv)
          fun copyInt i =
            if i >= nx then ()
            else (Array.update (pad, ng + i, Vector.sub (cells, i)); copyInt (i + 1))
          val () = copyInt 0
          fun fillLeft g =
            if g >= ng then ()
            else
              let
                val v =
                  case leftBc of
                    Transmissive => Vector.sub (cells, 0)
                  | Periodic => Vector.sub (cells, (nx - ng + g) mod nx)
                  | Reflective => reflectState (Vector.sub (cells, ng - 1 - g))
                  | FixedState st => (PdeInternal.checkVecLen (ctx ^ " leftBc", nv, st); st)
                  | TimeVarying f => let val st = f t val () = PdeInternal.checkVecLen (ctx ^ " leftBc", nv, st) in st end
              in
                Array.update (pad, g, v); fillLeft (g + 1)
              end
          fun fillRight g =
            if g >= ng then ()
            else
              let
                val v =
                  case rightBc of
                    Transmissive => Vector.sub (cells, nx - 1)
                  | Periodic => Vector.sub (cells, g mod nx)
                  | Reflective => reflectState (Vector.sub (cells, nx - 1 - g))
                  | FixedState st => (PdeInternal.checkVecLen (ctx ^ " rightBc", nv, st); st)
                  | TimeVarying f => let val st = f t val () = PdeInternal.checkVecLen (ctx ^ " rightBc", nv, st) in st end
              in
                Array.update (pad, ng + nx + g, v); fillRight (g + 1)
              end
          val () = fillLeft 0
          val () = fillRight 0
        in
          pad
        end

      val fluxFn = evalInterfaceFlux (law, #fluxScheme opts, #entropyFix opts)

      (* Semi-discrete spatial RHS L(t, U) = -(F_{i+1/2} - F_{i-1/2})/dx + (D_{i+1/2} - D_{i-1/2})/dx + S_i *)
      fun spatialRhs (t : real, cells : RealVector.vector vector) : RealVector.vector vector =
        let
          val pad = buildPadded (t, cells)
          (* Reconstruct left/right interface states at face f = 0..nx (between cell ng+f-1 and ng+f) *)
          val faces = Vector.tabulate (nx + 1, fn f =>
            let
              val iL = ng + f - 1
              val iR = ng + f
              val (uL, uR) =
                case #reconstruction opts of
                  PieceConst => (Array.sub (pad, iL), Array.sub (pad, iR))
                | Muscl limKind =>
                    let
                      val um1 = Array.sub (pad, iL - 1)
                      val u0v = Array.sub (pad, iL)
                      val up1 = Array.sub (pad, iR)
                      val up2 = Array.sub (pad, iR + 1)
                      fun slope (a, b, c) =
                        let
                          val dL = b - a
                          val dR = c - b
                        in
                          if Real.abs dR <= 1.0e~30 then 0.0
                          else 0.5 * evalLimiter (limKind, dL / dR) * dR
                        end
                      val recL = RealVector.tabulate (nv, fn c =>
                        RealVector.sub (u0v, c) + slope (RealVector.sub (um1, c), RealVector.sub (u0v, c), RealVector.sub (up1, c)))
                      val recR = RealVector.tabulate (nv, fn c =>
                        RealVector.sub (up1, c) + slope (RealVector.sub (up2, c), RealVector.sub (up1, c), RealVector.sub (u0v, c)))
                    in (recL, recR) end
                | Weno5 =>
                    let
                      val recL = RealVector.tabulate (nv, fn c =>
                        weno5Scalar (
                          RealVector.sub (Array.sub (pad, iL - 2), c),
                          RealVector.sub (Array.sub (pad, iL - 1), c),
                          RealVector.sub (Array.sub (pad, iL), c),
                          RealVector.sub (Array.sub (pad, iL + 1), c),
                          RealVector.sub (Array.sub (pad, iL + 2), c)))
                      val recR = RealVector.tabulate (nv, fn c =>
                        weno5Scalar (
                          RealVector.sub (Array.sub (pad, iR + 2), c),
                          RealVector.sub (Array.sub (pad, iR + 1), c),
                          RealVector.sub (Array.sub (pad, iR), c),
                          RealVector.sub (Array.sub (pad, iR - 1), c),
                          RealVector.sub (Array.sub (pad, iR - 2), c)))
                    in (recL, recR) end
              val hypF = fluxFn (uL, uR)
              val netF =
                case #diffusion law of
                  NONE => hypF
                | SOME diffFn =>
                    let
                      val xFace = xMin + Real.fromInt f * dx
                      val cL = Array.sub (pad, iL)
                      val cR = Array.sub (pad, iR)
                      val uMid = RealVector.tabulate (nv, fn c => 0.5 * (RealVector.sub (cL, c) + RealVector.sub (cR, c)))
                      val uxMid = RealVector.tabulate (nv, fn c => (RealVector.sub (cR, c) - RealVector.sub (cL, c)) / dx)
                      val dF = diffFn {x = xFace, t = t, u = uMid, ux = uxMid}
                      val () = PdeInternal.checkVecLen (ctx ^ " diffusion", nv, dF)
                    in
                      RealVector.tabulate (nv, fn c => RealVector.sub (hypF, c) - RealVector.sub (dF, c))
                    end
            in netF end)
          val invDx = 1.0 / dx
        in
          Vector.tabulate (nx, fn i =>
            let
              val fL = Vector.sub (faces, i)
              val fR = Vector.sub (faces, i + 1)
              val src =
                case #source law of
                  NONE => PdeInternal.vecZero nv
                | SOME sFn =>
                    let
                      val sv = sFn {x = RealVector.sub (xs, i), t = t, u = Vector.sub (cells, i)}
                      val () = PdeInternal.checkVecLen (ctx ^ " source", nv, sv)
                    in sv end
            in
              RealVector.tabulate (nv, fn c =>
                invDx * (RealVector.sub (fL, c) - RealVector.sub (fR, c)) + RealVector.sub (src, c))
            end)
        end

      fun maxSpeedOf (cells : RealVector.vector vector) : real =
        let
          fun lp (i, m) =
            if i >= nx then m
            else
              let
                val s = (#maxWaveSpeed law) (Vector.sub (cells, i))
                val () = PdeInternal.checkFiniteReal (ctx ^ " maxWaveSpeed", s)
              in lp (i + 1, if s > m then s else m) end
        in lp (0, 0.0) end
    in
      if Real.== (t1, t0) then
        {
          fluxScheme = #fluxScheme opts,
          reconstruction = #reconstruction opts,
          t0 = t0,
          tEnd = t1,
          numVars = nv,
          nx = nx,
          dx = dx,
          xs = xs,
          uFinal = uInit,
          initialMass = initMass,
          finalMass = initMass,
          steps = 0,
          maxSpeed = maxSpeedOf uInit
        }
      else
        case #integrator opts of
          SspRk3 =>
            let
              fun stepCells (c1 : RealVector.vector vector, c2 : RealVector.vector vector,
                             r : RealVector.vector vector, a : real, b : real, dtC : real) =
                Vector.tabulate (nx, fn i =>
                  let
                    val v1 = Vector.sub (c1, i)
                    val v2 = Vector.sub (c2, i)
                    val vr = Vector.sub (r, i)
                  in
                    RealVector.tabulate (nv, fn c =>
                      a * RealVector.sub (v1, c) + b * RealVector.sub (v2, c) + dtC * RealVector.sub (vr, c))
                  end)

              fun timeLoop (t : real, step : int, uCur : RealVector.vector vector, peakSpeed : real) =
                if t >= t1 - 1.0e~14 * Real.max (1.0, Real.abs t1) then (uCur, step, peakSpeed)
                else if step >= #maxTimeSteps lim then
                  PdeError.fail (PdeError.LimitExceeded,
                    ctx ^ ": exceeded maxTimeSteps=" ^ Int.toString (#maxTimeSteps lim))
                else
                  let
                    val spd = maxSpeedOf uCur
                    val peak = if spd > peakSpeed then spd else peakSpeed
                    val dtCfl =
                      if spd > 1.0e~15 then #cfl opts * dx / spd
                      else t1 - t
                    val dtRaw =
                      case #fixedDt opts of
                        NONE => dtCfl
                      | SOME fdt =>
                          if not (Real.isFinite fdt) orelse fdt <= 0.0 then
                            PdeError.fail (PdeError.InvalidConfig, ctx ^ ": fixedDt must be positive")
                          else if spd > 1.0e~15 andalso fdt * spd / dx > #cfl opts + 1.0e~12 then
                            PdeError.fail (PdeError.CflViolation,
                              ctx ^ ": fixedDt violates CFL limit (" ^ Real.toString (fdt * spd / dx)
                              ^ " > " ^ Real.toString (#cfl opts) ^ ")")
                          else fdt
                    val dt = Real.min (dtRaw, t1 - t)
                    val l0 = spatialRhs (t, uCur)
                    val u1 = stepCells (uCur, uCur, l0, 1.0, 0.0, dt)
                    val l1 = spatialRhs (t + dt, u1)
                    val u2 = stepCells (uCur, u1, l1, 0.75, 0.25, 0.25 * dt)
                    val l2 = spatialRhs (t + 0.5 * dt, u2)
                    val uNext = stepCells (uCur, u2, l2, 1.0 / 3.0, 2.0 / 3.0, (2.0 / 3.0) * dt)
                    val () = Vector.app (fn v => PdeInternal.checkFiniteVec (ctx ^ " state", v)) uNext
                  in
                    timeLoop (t + dt, step + 1, uNext, peak)
                  end

              val (uFin, steps, peakSpd) = timeLoop (t0, 0, uInit, maxSpeedOf uInit)
            in
              {
                fluxScheme = #fluxScheme opts,
                reconstruction = #reconstruction opts,
                t0 = t0,
                tEnd = t1,
                numVars = nv,
                nx = nx,
                dx = dx,
                xs = xs,
                uFinal = uFin,
                initialMass = initMass,
                finalMass = computeMass uFin,
                steps = steps,
                maxSpeed = peakSpd
              }
            end
        | BdfStiff =>
            let
              val dim = nx * nv
              fun pack (cells : RealVector.vector vector) : RealVector.vector =
                RealVector.tabulate (dim, fn k => RealVector.sub (Vector.sub (cells, k div nv), k mod nv))
              fun unpack (y : RealVector.vector) : RealVector.vector vector =
                Vector.tabulate (nx, fn i =>
                  RealVector.tabulate (nv, fn c => RealVector.sub (y, i * nv + c)))
              val reach = case #reconstruction opts of PieceConst => 1 | Muscl _ => 2 | Weno5 => 3
              val isPer = case leftBc of Periodic => true | _ => false
              val jac =
                if not isPer then
                  let val bw = Int.min (dim - 1, (reach + 1) * nv - 1)
                  in Ivp.FiniteDiffBanded {ml = bw, mu = bw} end
                else
                  let
                    val b = SparseBuild.CooBuilder.create TensorDtype.bool (dim, dim)
                    fun addCell i =
                      if i >= nx then ()
                      else
                        let
                          fun off d =
                            if d > reach then ()
                            else
                              let val j = (i + d + nx) mod nx
                                  fun c1 a = if a >= nv then () else (
                                    let fun c2 k = if k >= nv then () else (
                                      SparseBuild.CooBuilder.push (b, i * nv + a, j * nv + k, true); c2 (k + 1))
                                    in c2 0; c1 (a + 1) end)
                              in c1 0; off (d + 1) end
                        in off (~reach); addCell (i + 1) end
                    val () = addCell 0
                  in
                    Ivp.FiniteDiffSparse (SparseBuild.CooBuilder.toCsr SparseBuild.KeepLast b)
                  end
              val ivpOpts : Ivp.options = {
                method = Ivp.Bdf,
                rtol = #rtol opts,
                atol = #atol opts,
                atolVec = NONE,
                initialStep = #fixedDt opts,
                minStep = 1.0e~14,
                maxStep = NONE,
                maxOrder = SOME 5,
                stiffCheck = false,
                limits = SOME (PdeInternal.toDiffEqLimits lim)
              }
              val sol = PdeInternal.wrapDiffEq (ctx, fn () =>
                Ivp.solve ivpOpts {
                  rhs = fn (t, y) => pack (spatialRhs (t, unpack y)),
                  t0 = t0,
                  t1 = t1,
                  y0 = pack uInit,
                  jacobian = jac,
                  mass = Ivp.MassIdentity,
                  events = []
                })
              val () =
                case #status sol of
                  Ivp.Completed => ()
                | st => PdeError.fail (PdeError.ConvergenceFailure, ctx ^ ": BDF ended with " ^ Ivp.statusName st)
              val ys = #ys sol
              val uFin = unpack (Vector.sub (ys, Vector.length ys - 1))
            in
              {
                fluxScheme = #fluxScheme opts,
                reconstruction = #reconstruction opts,
                t0 = t0,
                tEnd = #tEnd sol,
                numVars = nv,
                nx = nx,
                dx = dx,
                xs = xs,
                uFinal = uFin,
                initialMass = initMass,
                finalMass = computeMass uFin,
                steps = #stepsAccepted (#stats sol),
                maxSpeed = maxSpeedOf uFin
              }
            end
    end
end
