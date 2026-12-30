(* 1D parabolic and coupled ODE-DAE Method of Lines PDE solvers: Skeel-Berzins
   conservative finite differences, piecewise C0 Chebyshev/Gauss-Legendre
   collocation, Keller Box, and adaptive MMPDE5/MMPDE6 moving meshes.

   Implements: PDE_1D_MOL *)
structure Pde1dMol :> PDE_1D_MOL =
struct
  datatype geometry =
      Cartesian
    | Cylindrical
    | Spherical

  datatype boundary_cond =
      Dirichlet of real * RealVector.vector -> RealVector.vector
    | Flux of real * RealVector.vector * RealVector.vector -> RealVector.vector
    | GeneralBc of {
        beta : real * RealVector.vector * RealVector.vector -> RealVector.vector,
        gamma : real * RealVector.vector * RealVector.vector -> RealVector.vector
      }

  datatype mmpde_kind =
      Mmpde5
    | Mmpde6

  type coupled_ode = {
    numOde : int,
    v0 : RealVector.vector,
    vp0 : RealVector.vector option,
    varKinds : Dae.var_kind vector option,
    residual : {
      t : real,
      v : RealVector.vector,
      vp : RealVector.vector,
      uAt : int -> RealVector.vector
    } -> RealVector.vector
  }

  type flux_pde = {
    numPde : int,
    geometry : geometry,
    pMatrix : ({x : real, t : real, u : RealVector.vector, ux : RealVector.vector} -> Tensor.f64) option,
    flux : {x : real, t : real, u : RealVector.vector, ux : RealVector.vector, v : RealVector.vector} -> RealVector.vector,
    source : {x : real, t : real, u : RealVector.vector, ux : RealVector.vector, v : RealVector.vector} -> RealVector.vector,
    leftBc : boundary_cond,
    rightBc : boundary_cond,
    coupledOde : coupled_ode option
  }

  type fd_options = {
    rtol : real,
    atol : real,
    initialStep : real option,
    maxStep : real option,
    limits : PdeLimits.t option
  }

  type collocation_options = {
    polyDegree : int,
    rtol : real,
    atol : real,
    initialStep : real option,
    maxStep : real option,
    limits : PdeLimits.t option
  }

  type keller_options = {
    numSteps : int,
    newtonTol : real,
    maxNewtonIter : int,
    limits : PdeLimits.t option
  }

  type moving_mesh_options = {
    mmpde : mmpde_kind,
    tau : real,
    alpha : real,
    beta : real,
    smoothPasses : int,
    monitor : ({x : real, t : real, u : RealVector.vector, ux : RealVector.vector, uxx : RealVector.vector} -> real) option,
    rtol : real,
    atol : real,
    initialStep : real option,
    maxStep : real option,
    limits : PdeLimits.t option
  }

  type solution = {
    method : string,
    t0 : real,
    tEnd : real,
    numPde : int,
    numOde : int,
    xs : RealVector.vector,
    ts : RealVector.vector,
    uFinal : RealVector.vector vector,
    vFinal : RealVector.vector,
    xHistory : RealVector.vector vector,
    uHistory : RealVector.vector vector vector,
    evalAt : real -> RealVector.vector,
    steps : int
  }

  val defaultFdOptions : fd_options = {
    rtol = 1.0e~6,
    atol = 1.0e~9,
    initialStep = NONE,
    maxStep = NONE,
    limits = NONE
  }

  val defaultCollocationOptions : collocation_options = {
    polyDegree = 3,
    rtol = 1.0e~6,
    atol = 1.0e~9,
    initialStep = NONE,
    maxStep = NONE,
    limits = NONE
  }

  val defaultKellerOptions : keller_options = {
    numSteps = 100,
    newtonTol = 1.0e~10,
    maxNewtonIter = 20,
    limits = NONE
  }

  val defaultMovingMeshOptions : moving_mesh_options = {
    mmpde = Mmpde5,
    tau = 1.0e~3,
    alpha = 1.0,
    beta = 0.0,
    smoothPasses = 3,
    monitor = NONE,
    rtol = 1.0e~5,
    atol = 1.0e~8,
    initialStep = NONE,
    maxStep = NONE,
    limits = NONE
  }

  (* ---- Geometry and 1D finite-difference helpers ---- *)

  fun geomExp Cartesian = 0
    | geomExp Cylindrical = 1
    | geomExp Spherical = 2

  fun powInt (x : real, k : int) : real =
    case k of
      0 => 1.0
    | 1 => x
    | 2 => x * x
    | 3 => x * x * x
    | _ =>
      let
        fun lp (p, acc) = if p <= 0 then acc else lp (p - 1, acc * x)
      in lp (k, 1.0) end

  fun checkGeometry (ctx : string, g : geometry, x0 : real) : unit =
    case g of
      Cartesian => ()
    | _ =>
        if x0 < 0.0 then
          PdeError.fail (PdeError.InvalidDomain, ctx ^ ": polar coordinates require x0 >= 0.0")
        else ()

  fun checkTolerances (ctx : string, rtol : real, atol : real) : unit =
    if not (Real.isFinite rtol) orelse rtol <= 0.0 then
      PdeError.fail (PdeError.InvalidConfig, ctx ^ ": rtol must be positive and finite")
    else if not (Real.isFinite atol) orelse atol < 0.0 then
      PdeError.fail (PdeError.InvalidConfig, ctx ^ ": atol must be non-negative and finite")
    else ()

  fun applyPMat (ctx : string, pOpt, x : real, t : real, u : RealVector.vector,
                 ux : RealVector.vector, up : RealVector.vector, npde : int) : RealVector.vector =
    case pOpt of
      NONE => up
    | SOME pFn =>
        let
          val pm = pFn {x = x, t = t, u = u, ux = ux}
          val shp = Tensor.shape pm
          val () =
            if shp = [npde, npde] then ()
            else PdeError.fail (PdeError.InvalidConfig, ctx ^ ": pMatrix must have shape [numPde, numPde]")
          val pv = Tensor.toRealVector pm
          val () = PdeInternal.checkFiniteVec (ctx ^ " pMatrix", pv)
        in
          RealVector.tabulate (npde, fn i =>
            let
              fun dot (j, acc) =
                if j >= npde then acc
                else dot (j + 1, acc + RealVector.sub (pv, i * npde + j) * RealVector.sub (up, j))
            in
              dot (0, 0.0)
            end)
        end

  (* Second-order 3-point spatial derivative on arbitrary strictly increasing grid *)
  fun computeUx (xs : RealVector.vector, uNodes : RealVector.vector vector, npde : int) : RealVector.vector vector =
    let
      val nx = RealVector.length xs
    in
      Vector.tabulate (nx, fn i =>
        if i = 0 then
          let
            val h0 = RealVector.sub (xs, 1) - RealVector.sub (xs, 0)
            val h1 = RealVector.sub (xs, 2) - RealVector.sub (xs, 1)
            val hs = h0 + h1
            val c0 = ~((2.0 * h0 + h1) / (h0 * hs))
            val c1 = hs / (h0 * h1)
            val c2 = ~(h0 / (h1 * hs))
            val u0 = Vector.sub (uNodes, 0)
            val u1 = Vector.sub (uNodes, 1)
            val u2 = Vector.sub (uNodes, 2)
          in
            RealVector.tabulate (npde, fn c =>
              c0 * RealVector.sub (u0, c) + c1 * RealVector.sub (u1, c) + c2 * RealVector.sub (u2, c))
          end
        else if i = nx - 1 then
          let
            val h0 = RealVector.sub (xs, nx - 2) - RealVector.sub (xs, nx - 3)
            val h1 = RealVector.sub (xs, nx - 1) - RealVector.sub (xs, nx - 2)
            val hs = h0 + h1
            val c0 = h1 / (h0 * hs)
            val c1 = ~(hs / (h0 * h1))
            val c2 = (h0 + 2.0 * h1) / (h1 * hs)
            val u0 = Vector.sub (uNodes, nx - 3)
            val u1 = Vector.sub (uNodes, nx - 2)
            val u2 = Vector.sub (uNodes, nx - 1)
          in
            RealVector.tabulate (npde, fn c =>
              c0 * RealVector.sub (u0, c) + c1 * RealVector.sub (u1, c) + c2 * RealVector.sub (u2, c))
          end
        else
          let
            val h0 = RealVector.sub (xs, i) - RealVector.sub (xs, i - 1)
            val h1 = RealVector.sub (xs, i + 1) - RealVector.sub (xs, i)
            val hs = h0 + h1
            val c0 = ~(h1 / (h0 * hs))
            val c1 = (h1 - h0) / (h0 * h1)
            val c2 = h0 / (h1 * hs)
            val um = Vector.sub (uNodes, i - 1)
            val uc = Vector.sub (uNodes, i)
            val up = Vector.sub (uNodes, i + 1)
          in
            RealVector.tabulate (npde, fn c =>
              c0 * RealVector.sub (um, c) + c1 * RealVector.sub (uc, c) + c2 * RealVector.sub (up, c))
          end)
    end

  fun computeUxx (xs : RealVector.vector, uNodes : RealVector.vector vector, npde : int) : RealVector.vector vector =
    let
      val nx = RealVector.length xs
    in
      Vector.tabulate (nx, fn i =>
        let
          val k = if i = 0 then 1 else if i = nx - 1 then nx - 2 else i
          val h0 = RealVector.sub (xs, k) - RealVector.sub (xs, k - 1)
          val h1 = RealVector.sub (xs, k + 1) - RealVector.sub (xs, k)
          val hs = h0 + h1
          val c0 = 2.0 / (h0 * hs)
          val c1 = ~(2.0 / (h0 * h1))
          val c2 = 2.0 / (h1 * hs)
          val um = Vector.sub (uNodes, k - 1)
          val uc = Vector.sub (uNodes, k)
          val up = Vector.sub (uNodes, k + 1)
        in
          RealVector.tabulate (npde, fn c =>
            c0 * RealVector.sub (um, c) + c1 * RealVector.sub (uc, c) + c2 * RealVector.sub (up, c))
        end)
    end

  (* ---- 1. Skeel-Berzins Conservative Finite-Difference MOL (d03pc / d03ph) ---- *)

  fun solveFd (opts : fd_options) {pde : flux_pde, xs : RealVector.vector, t0 : real, t1 : real, u0} : solution =
    let
      val ctx = "Pde1dMol.solveFd"
      val lim = PdeInternal.resolveLimits (#limits opts)
      val npde = #numPde pde
      val nx = RealVector.length xs
      val () = PdeInternal.checkComponents (lim, ctx, npde)
      val () = PdeInternal.checkGridNodes (lim, ctx, nx)
      val () = PdeInternal.checkStrictGrid (ctx, xs, 3)
      val () = PdeInternal.checkFiniteReal (ctx ^ " t0", t0)
      val () = PdeInternal.checkFiniteReal (ctx ^ " t1", t1)
      val () =
        if t1 < t0 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": t1 must be >= t0")
        else ()
      val () = checkTolerances (ctx, #rtol opts, #atol opts)
      val () = checkGeometry (ctx, #geometry pde, RealVector.sub (xs, 0))
      val m = geomExp (#geometry pde)
      val numOde = case #coupledOde pde of NONE => 0 | SOME c => #numOde c
      val () =
        if numOde < 0 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": numOde must be non-negative")
        else if numOde > 0 then
          PdeInternal.checkComponents (lim, ctx ^ " coupledOde", numOde)
        else ()
      val () =
        case #coupledOde pde of
          NONE => ()
        | SOME c => PdeInternal.checkVecLen (ctx ^ " v0", numOde, #v0 c)

      val uInitNodes = Vector.tabulate (nx, fn i =>
        let
          val v = u0 (RealVector.sub (xs, i))
          val () = PdeInternal.checkVecLen (ctx ^ " u0", npde, v)
        in v end)
      val vInit = case #coupledOde pde of NONE => PdeInternal.vecZero 0 | SOME c => #v0 c
    in
      if Real.== (t1, t0) then
        {
          method = "Skeel-Berzins FD",
          t0 = t0,
          tEnd = t1,
          numPde = npde,
          numOde = numOde,
          xs = xs,
          ts = RealVector.fromList [t0],
          uFinal = uInitNodes,
          vFinal = vInit,
          xHistory = Vector.fromList [xs],
          uHistory = Vector.fromList [uInitNodes],
          evalAt = PdeInternal.interp1dVec (xs, uInitNodes),
          steps = 0
        }
      else
        let
          (* Precompute Skeel-Berzins midpoints, interface areas, and cell volumes *)
          val xm = RealVector.tabulate (nx - 1, fn i =>
            0.5 * (RealVector.sub (xs, i) + RealVector.sub (xs, i + 1)))
          val hm = RealVector.tabulate (nx - 1, fn i =>
            RealVector.sub (xs, i + 1) - RealVector.sub (xs, i))
          val area = RealVector.tabulate (nx - 1, fn i => powInt (RealVector.sub (xm, i), m))
          val areaL = powInt (RealVector.sub (xs, 0), m)
          val areaR = powInt (RealVector.sub (xs, nx - 1), m)
          val mp1 = Real.fromInt (m + 1)
          val vol = RealVector.tabulate (nx, fn i =>
            if i = 0 then
              (powInt (RealVector.sub (xm, 0), m + 1) - powInt (RealVector.sub (xs, 0), m + 1)) / mp1
            else if i = nx - 1 then
              (powInt (RealVector.sub (xs, nx - 1), m + 1) - powInt (RealVector.sub (xm, nx - 2), m + 1)) / mp1
            else
              (powInt (RealVector.sub (xm, i), m + 1) - powInt (RealVector.sub (xm, i - 1), m + 1)) / mp1)

          val canUseFastIvp =
            (not (Option.isSome (#pMatrix pde)))
            andalso (numOde = 0)
            andalso (case #leftBc pde of GeneralBc _ => false | _ => true)
            andalso (case #rightBc pde of GeneralBc _ => false | _ => true)

          val deLim = PdeInternal.toDiffEqLimits lim
        in
          if canUseFastIvp then
            let
              val leftDir = case #leftBc pde of Dirichlet _ => true | _ => false
              val rightDir = case #rightBc pde of Dirichlet _ => true | _ => false
              val iStart = if leftDir then 1 else 0
              val iEnd = if rightDir then nx - 2 else nx - 1
              val nAct = iEnd - iStart + 1
              val dim = nAct * npde
              val () = PdeInternal.checkBytes (lim, ctx, IntInf.fromInt (dim * 64))
              val emptyV = PdeInternal.vecZero 0

              fun unpackNodes (t : real, y : RealVector.vector) : RealVector.vector vector =
                Vector.tabulate (nx, fn i =>
                  if i = 0 andalso leftDir then
                    (case #leftBc pde of
                       Dirichlet gL =>
                         let val uL = gL (t, emptyV)
                             val () = PdeInternal.checkVecLen (ctx ^ " leftBc", npde, uL)
                         in uL end
                     | _ => PdeInternal.vecZero npde)
                  else if i = nx - 1 andalso rightDir then
                    (case #rightBc pde of
                       Dirichlet gR =>
                         let val uR = gR (t, emptyV)
                             val () = PdeInternal.checkVecLen (ctx ^ " rightBc", npde, uR)
                         in uR end
                     | _ => PdeInternal.vecZero npde)
                  else
                    let val base = (i - iStart) * npde
                    in RealVector.tabulate (npde, fn c => RealVector.sub (y, base + c)) end)

              fun rhs (t : real, y : RealVector.vector) : RealVector.vector =
                let
                  val uNodes = unpackNodes (t, y)
                  val uxNodes = computeUx (xs, uNodes, npde)
                  val midFlux = Vector.tabulate (nx - 1, fn i =>
                    let
                      val uL = Vector.sub (uNodes, i)
                      val uR = Vector.sub (uNodes, i + 1)
                      val h = RealVector.sub (hm, i)
                      val uM = RealVector.tabulate (npde, fn c => 0.5 * (RealVector.sub (uL, c) + RealVector.sub (uR, c)))
                      val uxM = RealVector.tabulate (npde, fn c => (RealVector.sub (uR, c) - RealVector.sub (uL, c)) / h)
                      val r = (#flux pde) {x = RealVector.sub (xm, i), t = t, u = uM, ux = uxM, v = emptyV}
                      val () = PdeInternal.checkVecLen (ctx ^ " flux", npde, r)
                    in r end)
                  val out = RealArray.array (dim, 0.0)
                  fun fillNode i =
                    if i > iEnd then ()
                    else
                      let
                        val uI = Vector.sub (uNodes, i)
                        val uxI = Vector.sub (uxNodes, i)
                        val qI = (#source pde) {x = RealVector.sub (xs, i), t = t, u = uI, ux = uxI, v = emptyV}
                        val () = PdeInternal.checkVecLen (ctx ^ " source", npde, qI)
                        val vi = RealVector.sub (vol, i)
                        val base = (i - iStart) * npde
                        val () =
                          if i = 0 then
                            let
                              val rHalf = Vector.sub (midFlux, 0)
                              val rBnd =
                                case #leftBc pde of
                                  Flux fL =>
                                    let val rv = fL (t, uI, emptyV)
                                        val () = PdeInternal.checkVecLen (ctx ^ " leftBc", npde, rv)
                                    in rv end
                                | _ => PdeInternal.vecZero npde
                              val aHalf = RealVector.sub (area, 0)
                              fun lp c =
                                if c >= npde then ()
                                else (
                                  RealArray.update (out, base + c,
                                    (aHalf * RealVector.sub (rHalf, c) - areaL * RealVector.sub (rBnd, c)) / vi
                                    - RealVector.sub (qI, c));
                                  lp (c + 1)
                                )
                            in lp 0 end
                          else if i = nx - 1 then
                            let
                              val rHalf = Vector.sub (midFlux, nx - 2)
                              val rBnd =
                                case #rightBc pde of
                                  Flux fR =>
                                    let val rv = fR (t, uI, emptyV)
                                        val () = PdeInternal.checkVecLen (ctx ^ " rightBc", npde, rv)
                                    in rv end
                                | _ => PdeInternal.vecZero npde
                              val aHalf = RealVector.sub (area, nx - 2)
                              fun lp c =
                                if c >= npde then ()
                                else (
                                  RealArray.update (out, base + c,
                                    (areaR * RealVector.sub (rBnd, c) - aHalf * RealVector.sub (rHalf, c)) / vi
                                    - RealVector.sub (qI, c));
                                  lp (c + 1)
                                )
                            in lp 0 end
                          else
                            let
                              val rR = Vector.sub (midFlux, i)
                              val rL = Vector.sub (midFlux, i - 1)
                              val aR = RealVector.sub (area, i)
                              val aL = RealVector.sub (area, i - 1)
                              fun lp c =
                                if c >= npde then ()
                                else (
                                  RealArray.update (out, base + c,
                                    (aR * RealVector.sub (rR, c) - aL * RealVector.sub (rL, c)) / vi
                                    - RealVector.sub (qI, c));
                                  lp (c + 1)
                                )
                            in lp 0 end
                      in
                        fillNode (i + 1)
                      end
                  val () = fillNode iStart
                in
                  RealArray.vector out
                end

              val y0 = RealVector.tabulate (dim, fn k =>
                let val i = iStart + (k div npde)
                    val c = k mod npde
                in RealVector.sub (Vector.sub (uInitNodes, i), c) end)

              val bw = Int.min (dim - 1, 3 * npde - 1)
              val ivpOpts : Ivp.options = {
                method = Ivp.Bdf,
                rtol = #rtol opts,
                atol = #atol opts,
                atolVec = NONE,
                initialStep = #initialStep opts,
                minStep = 1.0e~14,
                maxStep = #maxStep opts,
                maxOrder = SOME 5,
                stiffCheck = false,
                limits = SOME deLim
              }
              val sol = PdeInternal.wrapDiffEq (ctx, fn () =>
                Ivp.solve ivpOpts {
                  rhs = rhs,
                  t0 = t0,
                  t1 = t1,
                  y0 = y0,
                  jacobian = Ivp.FiniteDiffBanded {ml = bw, mu = bw},
                  mass = Ivp.MassIdentity,
                  events = []
                })
              val () =
                case #status sol of
                  Ivp.Completed => ()
                | st => PdeError.fail (PdeError.ConvergenceFailure, ctx ^ ": BDF ended with " ^ Ivp.statusName st)
              val ts = #ts sol
              val ys = #ys sol
              val nTimes = Vector.length ys
              val uHist = Vector.tabulate (nTimes, fn k =>
                unpackNodes (RealVector.sub (ts, k), Vector.sub (ys, k)))
              val uFin = Vector.sub (uHist, nTimes - 1)
            in
              {
                method = "Skeel-Berzins FD (Ivp.Bdf)",
                t0 = t0,
                tEnd = #tEnd sol,
                numPde = npde,
                numOde = 0,
                xs = xs,
                ts = ts,
                uFinal = uFin,
                vFinal = emptyV,
                xHistory = Vector.tabulate (nTimes, fn _ => xs),
                uHistory = uHist,
                evalAt = PdeInternal.interp1dVec (xs, uFin),
                steps = #stepsAccepted (#stats sol)
              }
            end
          else
            (* General DAE path: supports pMatrix, GeneralBc, and coupled ODE/DAEs *)
            let
              val pdeDim = nx * npde
              val totalDim = pdeDim + numOde
              val () = PdeInternal.checkBytes (lim, ctx, IntInf.fromInt (totalDim * 80))

              fun unpackState (y : RealVector.vector) : RealVector.vector vector * RealVector.vector =
                let
                  val uNodes = Vector.tabulate (nx, fn i =>
                    RealVector.tabulate (npde, fn c => RealVector.sub (y, i * npde + c)))
                  val vVec = RealVector.tabulate (numOde, fn k => RealVector.sub (y, pdeDim + k))
                in (uNodes, vVec) end

              val varKinds = Vector.tabulate (totalDim, fn k =>
                if k >= pdeDim then
                  (case #coupledOde pde of
                     SOME {varKinds = SOME vk, ...} => Vector.sub (vk, k - pdeDim)
                   | _ => Dae.Differential)
                else
                  let
                    val i = k div npde
                    val c = k mod npde
                  in
                    if i = 0 then
                      (case #leftBc pde of
                         Dirichlet _ => Dae.Algebraic
                       | Flux _ => Dae.Differential
                       | GeneralBc {beta, ...} =>
                           let val b = beta (t0, Vector.sub (uInitNodes, 0), vInit)
                           in if Real.abs (RealVector.sub (b, c)) < 1.0e~14 then Dae.Algebraic else Dae.Differential end)
                    else if i = nx - 1 then
                      (case #rightBc pde of
                         Dirichlet _ => Dae.Algebraic
                       | Flux _ => Dae.Differential
                       | GeneralBc {beta, ...} =>
                           let val b = beta (t0, Vector.sub (uInitNodes, nx - 1), vInit)
                           in if Real.abs (RealVector.sub (b, c)) < 1.0e~14 then Dae.Algebraic else Dae.Differential end)
                    else Dae.Differential
                  end)

              fun daeResidual (t : real, y : RealVector.vector, yp : RealVector.vector) : RealVector.vector =
                let
                  val (uNodes, vVec) = unpackState y
                  val (upNodes, vpVec) = unpackState yp
                  val uxNodes = computeUx (xs, uNodes, npde)
                  val midFlux = Vector.tabulate (nx - 1, fn i =>
                    let
                      val uL = Vector.sub (uNodes, i)
                      val uR = Vector.sub (uNodes, i + 1)
                      val h = RealVector.sub (hm, i)
                      val uM = RealVector.tabulate (npde, fn c => 0.5 * (RealVector.sub (uL, c) + RealVector.sub (uR, c)))
                      val uxM = RealVector.tabulate (npde, fn c => (RealVector.sub (uR, c) - RealVector.sub (uL, c)) / h)
                      val r = (#flux pde) {x = RealVector.sub (xm, i), t = t, u = uM, ux = uxM, v = vVec}
                      val () = PdeInternal.checkVecLen (ctx ^ " flux", npde, r)
                    in r end)
                  val out = RealArray.array (totalDim, 0.0)
                  fun fillPde i =
                    if i >= nx then ()
                    else
                      let
                        val xI = RealVector.sub (xs, i)
                        val uI = Vector.sub (uNodes, i)
                        val upI = Vector.sub (upNodes, i)
                        val uxI = Vector.sub (uxNodes, i)
                        val pupI = applyPMat (ctx, #pMatrix pde, xI, t, uI, uxI, upI, npde)
                        val qI = (#source pde) {x = xI, t = t, u = uI, ux = uxI, v = vVec}
                        val () = PdeInternal.checkVecLen (ctx ^ " source", npde, qI)
                        val vi = RealVector.sub (vol, i)
                        val base = i * npde
                        val () =
                          if i = 0 then
                            let
                              val rHalf = Vector.sub (midFlux, 0)
                              val aHalf = RealVector.sub (area, 0)
                            in
                              case #leftBc pde of
                                Dirichlet gL =>
                                  let val g = gL (t, vVec)
                                      val () = PdeInternal.checkVecLen (ctx ^ " leftBc", npde, g)
                                      fun lp c = if c >= npde then () else (
                                        RealArray.update (out, base + c, RealVector.sub (uI, c) - RealVector.sub (g, c));
                                        lp (c + 1))
                                  in lp 0 end
                              | Flux fL =>
                                  let val rv = fL (t, uI, vVec)
                                      val () = PdeInternal.checkVecLen (ctx ^ " leftBc", npde, rv)
                                      fun lp c = if c >= npde then () else (
                                        RealArray.update (out, base + c,
                                          RealVector.sub (pupI, c) + RealVector.sub (qI, c)
                                          - (aHalf * RealVector.sub (rHalf, c) - areaL * RealVector.sub (rv, c)) / vi);
                                        lp (c + 1))
                                  in lp 0 end
                              | GeneralBc {beta, gamma} =>
                                  let val bv = beta (t, uI, vVec)
                                      val gv = gamma (t, uI, vVec)
                                      val () = PdeInternal.checkVecLen (ctx ^ " leftBc beta", npde, bv)
                                      val () = PdeInternal.checkVecLen (ctx ^ " leftBc gamma", npde, gv)
                                      fun lp c = if c >= npde then () else
                                        let
                                          val bc = RealVector.sub (bv, c)
                                          val gc = RealVector.sub (gv, c)
                                          val res =
                                            if Real.abs bc < 1.0e~14 then gc
                                            else
                                              RealVector.sub (pupI, c) + RealVector.sub (qI, c)
                                              - (aHalf * RealVector.sub (rHalf, c) + areaL * (gc / bc)) / vi
                                        in
                                          RealArray.update (out, base + c, res);
                                          lp (c + 1)
                                        end
                                  in lp 0 end
                            end
                          else if i = nx - 1 then
                            let
                              val rHalf = Vector.sub (midFlux, nx - 2)
                              val aHalf = RealVector.sub (area, nx - 2)
                            in
                              case #rightBc pde of
                                Dirichlet gR =>
                                  let val g = gR (t, vVec)
                                      val () = PdeInternal.checkVecLen (ctx ^ " rightBc", npde, g)
                                      fun lp c = if c >= npde then () else (
                                        RealArray.update (out, base + c, RealVector.sub (uI, c) - RealVector.sub (g, c));
                                        lp (c + 1))
                                  in lp 0 end
                              | Flux fR =>
                                  let val rv = fR (t, uI, vVec)
                                      val () = PdeInternal.checkVecLen (ctx ^ " rightBc", npde, rv)
                                      fun lp c = if c >= npde then () else (
                                        RealArray.update (out, base + c,
                                          RealVector.sub (pupI, c) + RealVector.sub (qI, c)
                                          - (areaR * RealVector.sub (rv, c) - aHalf * RealVector.sub (rHalf, c)) / vi);
                                        lp (c + 1))
                                  in lp 0 end
                              | GeneralBc {beta, gamma} =>
                                  let val bv = beta (t, uI, vVec)
                                      val gv = gamma (t, uI, vVec)
                                      val () = PdeInternal.checkVecLen (ctx ^ " rightBc beta", npde, bv)
                                      val () = PdeInternal.checkVecLen (ctx ^ " rightBc gamma", npde, gv)
                                      fun lp c = if c >= npde then () else
                                        let
                                          val bc = RealVector.sub (bv, c)
                                          val gc = RealVector.sub (gv, c)
                                          val res =
                                            if Real.abs bc < 1.0e~14 then gc
                                            else
                                              RealVector.sub (pupI, c) + RealVector.sub (qI, c)
                                              - (~areaR * (gc / bc) - aHalf * RealVector.sub (rHalf, c)) / vi
                                        in
                                          RealArray.update (out, base + c, res);
                                          lp (c + 1)
                                        end
                                  in lp 0 end
                            end
                          else
                            let
                              val rR = Vector.sub (midFlux, i)
                              val rL = Vector.sub (midFlux, i - 1)
                              val aR = RealVector.sub (area, i)
                              val aL = RealVector.sub (area, i - 1)
                              fun lp c = if c >= npde then () else (
                                RealArray.update (out, base + c,
                                  RealVector.sub (pupI, c) + RealVector.sub (qI, c)
                                  - (aR * RealVector.sub (rR, c) - aL * RealVector.sub (rL, c)) / vi);
                                lp (c + 1))
                            in lp 0 end
                      in
                        fillPde (i + 1)
                      end
                  val () = fillPde 0
                  val () =
                    case #coupledOde pde of
                      NONE => ()
                    | SOME ode =>
                        let
                          val rOde = (#residual ode) {
                            t = t, v = vVec, vp = vpVec,
                            uAt = fn idx => Vector.sub (uNodes, idx)
                          }
                          val () = PdeInternal.checkVecLen (ctx ^ " coupledOde residual", numOde, rOde)
                          fun lp k = if k >= numOde then () else (
                            RealArray.update (out, pdeDim + k, RealVector.sub (rOde, k));
                            lp (k + 1))
                        in lp 0 end
                in
                  RealArray.vector out
                end

              val y0 = RealVector.tabulate (totalDim, fn k =>
                if k < pdeDim then RealVector.sub (Vector.sub (uInitNodes, k div npde), k mod npde)
                else RealVector.sub (vInit, k - pdeDim))
              val yp0 = RealVector.tabulate (totalDim, fn k =>
                if k < pdeDim then 0.0
                else
                  case #coupledOde pde of
                    SOME {vp0 = SOME vp, ...} => RealVector.sub (vp, k - pdeDim)
                  | _ => 0.0)

              val jac =
                if numOde = 0 then
                  let val bw = Int.min (totalDim - 1, 3 * npde - 1)
                  in Dae.DaeFiniteDiffBanded {ml = bw, mu = bw} end
                else
                  let
                    val builder = SparseBuild.CooBuilder.create TensorDtype.bool (totalDim, totalDim)
                    fun addPdeRows i =
                      if i >= nx then ()
                      else
                        let
                          val jLo = Int.max (0, i - 2)
                          val jHi = Int.min (nx - 1, i + 2)
                          fun addComp c =
                            if c >= npde then ()
                            else
                              let
                                val row = i * npde + c
                                fun addNeigh j =
                                  if j > jHi then ()
                                  else
                                    let fun addC2 c2 = if c2 >= npde then () else (
                                          SparseBuild.CooBuilder.push (builder, row, j * npde + c2, true);
                                          addC2 (c2 + 1))
                                    in addC2 0; addNeigh (j + 1) end
                                fun addOdes oIdx =
                                  if oIdx >= numOde then ()
                                  else (
                                    SparseBuild.CooBuilder.push (builder, row, pdeDim + oIdx, true);
                                    addOdes (oIdx + 1)
                                  )
                              in
                                addNeigh jLo; addOdes 0; addComp (c + 1)
                              end
                        in
                          addComp 0; addPdeRows (i + 1)
                        end
                    fun addOdeRows oIdx =
                      if oIdx >= numOde then ()
                      else
                        let
                          val row = pdeDim + oIdx
                          fun addAll c =
                            if c >= totalDim then ()
                            else (
                              SparseBuild.CooBuilder.push (builder, row, c, true);
                              addAll (c + 1)
                            )
                        in
                          addAll 0; addOdeRows (oIdx + 1)
                        end
                    val () = addPdeRows 0
                    val () = addOdeRows 0
                    val pat = SparseBuild.CooBuilder.toCsr SparseBuild.KeepLast builder
                  in
                    Dae.DaeFiniteDiffSparse pat
                  end

              val daeOpts : Dae.options = {
                method = Dae.BdfDassl,
                rtol = #rtol opts,
                atol = #atol opts,
                atolVec = NONE,
                initialStep = #initialStep opts,
                minStep = 1.0e~14,
                maxStep = #maxStep opts,
                maxOrder = SOME 5,
                excludeAlgebraic = true,
                computeConsistentIC = true,
                limits = SOME deLim
              }
              val sol = PdeInternal.wrapDiffEq (ctx, fn () =>
                Dae.solve daeOpts {
                  residual = daeResidual,
                  t0 = t0,
                  t1 = t1,
                  y0 = y0,
                  yp0 = yp0,
                  varKinds = SOME varKinds,
                  jacobian = jac,
                  events = []
                })
              val () =
                case #status sol of
                  Ivp.Completed => ()
                | st => PdeError.fail (PdeError.ConvergenceFailure, ctx ^ ": DAE BDF ended with " ^ Ivp.statusName st)
              val ts = #ts sol
              val ys = #ys sol
              val nTimes = Vector.length ys
              val unpacked = Vector.tabulate (nTimes, fn k => unpackState (Vector.sub (ys, k)))
              val uHist = Vector.map #1 unpacked
              val (uFin, vFin) = Vector.sub (unpacked, nTimes - 1)
            in
              {
                method = "Skeel-Berzins FD (Dae.BdfDassl)",
                t0 = t0,
                tEnd = #tEnd sol,
                numPde = npde,
                numOde = numOde,
                xs = xs,
                ts = ts,
                uFinal = uFin,
                vFinal = vFin,
                xHistory = Vector.tabulate (nTimes, fn _ => xs),
                uHistory = uHist,
                evalAt = PdeInternal.interp1dVec (xs, uFin),
                steps = #stepsAccepted (#stats sol)
              }
            end
        end
    end

  (* ---- 2. Piecewise C0 Chebyshev/Gauss-Legendre Collocation (d03pd) ---- *)

  fun gaussLegendreNodes (n : int) : RealVector.vector =
    case n of
      1 => RealVector.fromList [0.0]
    | 2 => RealVector.fromList [~0.57735026918962576451, 0.57735026918962576451]
    | 3 => RealVector.fromList [~0.77459666924148337704, 0.0, 0.77459666924148337704]
    | 4 => RealVector.fromList [
        ~0.86113631159405257522, ~0.33998104358485626480,
         0.33998104358485626480,  0.86113631159405257522]
    | 5 => RealVector.fromList [
        ~0.90617984593866399280, ~0.53846931010568309104, 0.0,
         0.53846931010568309104,  0.90617984593866399280]
    | 6 => RealVector.fromList [
        ~0.93246951420315202781, ~0.66120938646626451366, ~0.23861918608319690863,
         0.23861918608319690863,  0.66120938646626451366,  0.93246951420315202781]
    | 7 => RealVector.fromList [
        ~0.94910791234275852453, ~0.74153118559939443986, ~0.40584515137739716690, 0.0,
         0.40584515137739716690,  0.74153118559939443986,  0.94910791234275852453]
    | _ => PdeError.fail (PdeError.InvalidConfig, "Pde1dMol.solveCollocation: polyDegree must be in [2, 8]")

  (* Exact Lagrange basis and first derivative at x for nodes xi[0..p] *)
  fun lagrangeEvalAndDeriv (xis : RealVector.vector, x : real) : RealVector.vector * RealVector.vector =
    let
      val np = RealVector.length xis
      val lVals = RealArray.array (np, 0.0)
      val dVals = RealArray.array (np, 0.0)
      fun computeI i =
        if i >= np then ()
        else
          let
            val xi = RealVector.sub (xis, i)
            fun denom (j, acc) =
              if j >= np then acc
              else if j = i then denom (j + 1, acc)
              else denom (j + 1, acc * (xi - RealVector.sub (xis, j)))
            val di = denom (0, 1.0)
            fun numer (j, acc) =
              if j >= np then acc
              else if j = i then numer (j + 1, acc)
              else numer (j + 1, acc * (x - RealVector.sub (xis, j)))
            val li = numer (0, 1.0) / di
            fun sumTerms (k, acc) =
              if k >= np then acc
              else if k = i then sumTerms (k + 1, acc)
              else
                let
                  fun prod (j, p) =
                    if j >= np then p
                    else if j = i orelse j = k then prod (j + 1, p)
                    else prod (j + 1, p * (x - RealVector.sub (xis, j)))
                in
                  sumTerms (k + 1, acc + prod (0, 1.0))
                end
            val lpi = sumTerms (0, 0.0) / di
          in
            RealArray.update (lVals, i, li);
            RealArray.update (dVals, i, lpi);
            computeI (i + 1)
          end
      val () = computeI 0
    in
      (RealArray.vector lVals, RealArray.vector dVals)
    end

  fun solveCollocation (opts : collocation_options)
                       {pde : flux_pde, breakpoints : RealVector.vector, t0 : real, t1 : real, u0} : solution =
    let
      val ctx = "Pde1dMol.solveCollocation"
      val lim = PdeInternal.resolveLimits (#limits opts)
      val npde = #numPde pde
      val p = #polyDegree opts
      val () = PdeInternal.checkComponents (lim, ctx, npde)
      val () =
        if p < 2 orelse p > 8 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": polyDegree must be in [2, 8]")
        else ()
      val () = PdeInternal.checkStrictGrid (ctx ^ " breakpoints", breakpoints, 2)
      val nElem = RealVector.length breakpoints - 1
      val nNodes = nElem * p + 1
      val () = PdeInternal.checkGridNodes (lim, ctx, nNodes)
      val () = PdeInternal.checkElements (lim, ctx, nElem)
      val () = PdeInternal.checkFiniteReal (ctx ^ " t0", t0)
      val () = PdeInternal.checkFiniteReal (ctx ^ " t1", t1)
      val () =
        if t1 < t0 then PdeError.fail (PdeError.InvalidConfig, ctx ^ ": t1 must be >= t0") else ()
      val () = checkTolerances (ctx, #rtol opts, #atol opts)
      val () = checkGeometry (ctx, #geometry pde, RealVector.sub (breakpoints, 0))
      val m = geomExp (#geometry pde)
      val numOde = case #coupledOde pde of NONE => 0 | SOME c => #numOde c
      val () =
        case #coupledOde pde of
          NONE => ()
        | SOME c => (
            PdeInternal.checkComponents (lim, ctx ^ " coupledOde", numOde);
            PdeInternal.checkVecLen (ctx ^ " v0", numOde, #v0 c)
          )

      (* Reference Chebyshev-Gauss-Lobatto nodes on [-1, 1] and interior Gauss-Legendre points *)
      val refCgl = RealVector.tabulate (p + 1, fn r =>
        ~(Math.cos (PdeInternal.pi * Real.fromInt r / Real.fromInt p)))
      val refGl = gaussLegendreNodes (p - 1)
      val glBasis = Vector.tabulate (p - 1, fn q => lagrangeEvalAndDeriv (refCgl, RealVector.sub (refGl, q)))
      val cglDeriv = Vector.tabulate (p + 1, fn r => #2 (lagrangeEvalAndDeriv (refCgl, RealVector.sub (refCgl, r))))

      (* Global spatial grid xs of length nNodes = nElem * p + 1 *)
      val xsArr = RealArray.array (nNodes, 0.0)
      fun fillXs e =
        if e >= nElem then ()
        else
          let
            val xa = RealVector.sub (breakpoints, e)
            val xb = RealVector.sub (breakpoints, e + 1)
            val mid = 0.5 * (xa + xb)
            val half = 0.5 * (xb - xa)
            fun fillR r =
              if r > p then ()
              else (
                RealArray.update (xsArr, e * p + r, mid + half * RealVector.sub (refCgl, r));
                fillR (r + 1)
              )
          in
            fillR 0; fillXs (e + 1)
          end
      val () = fillXs 0
      val xs = RealArray.vector xsArr

      val uInitNodes = Vector.tabulate (nNodes, fn i =>
        let
          val v = u0 (RealVector.sub (xs, i))
          val () = PdeInternal.checkVecLen (ctx ^ " u0", npde, v)
        in v end)
      val vInit = case #coupledOde pde of NONE => PdeInternal.vecZero 0 | SOME c => #v0 c

      fun evalPoly (uNodes : RealVector.vector vector) (x : real) : RealVector.vector =
        let
          val () = PdeInternal.checkFiniteReal (ctx ^ " evalAt", x)
          val e = PdeInternal.findInterval (breakpoints, x)
          val xa = RealVector.sub (breakpoints, e)
          val xb = RealVector.sub (breakpoints, e + 1)
          val xi = (2.0 * x - (xa + xb)) / (xb - xa)
          val (lVals, _) = lagrangeEvalAndDeriv (refCgl, xi)
        in
          RealVector.tabulate (npde, fn c =>
            let
              fun sumR (r, acc) =
                if r > p then acc
                else sumR (r + 1, acc + RealVector.sub (lVals, r) * RealVector.sub (Vector.sub (uNodes, e * p + r), c))
            in sumR (0, 0.0) end)
        end
    in
      if Real.== (t1, t0) then
        {
          method = "Chebyshev C0 Collocation (p=" ^ Int.toString p ^ ")",
          t0 = t0,
          tEnd = t1,
          numPde = npde,
          numOde = numOde,
          xs = xs,
          ts = RealVector.fromList [t0],
          uFinal = uInitNodes,
          vFinal = vInit,
          xHistory = Vector.fromList [xs],
          uHistory = Vector.fromList [uInitNodes],
          evalAt = evalPoly uInitNodes,
          steps = 0
        }
      else
        let
          val pdeDim = nNodes * npde
          val totalDim = pdeDim + numOde
          val () = PdeInternal.checkBytes (lim, ctx, IntInf.fromInt (totalDim * 96))

          fun unpackState (y : RealVector.vector) : RealVector.vector vector * RealVector.vector =
            let
              val uNodes = Vector.tabulate (nNodes, fn i =>
                RealVector.tabulate (npde, fn c => RealVector.sub (y, i * npde + c)))
              val vVec = RealVector.tabulate (numOde, fn k => RealVector.sub (y, pdeDim + k))
            in (uNodes, vVec) end

          (* Element-wise flux at all p+1 CGL nodes *)
          fun elemCglFlux (e : int, t : real, uNodes : RealVector.vector vector, vVec : RealVector.vector)
                          : RealVector.vector vector =
            let
              val xa = RealVector.sub (breakpoints, e)
              val xb = RealVector.sub (breakpoints, e + 1)
              val invHalf = 2.0 / (xb - xa)
              val base = e * p
            in
              Vector.tabulate (p + 1, fn r =>
                let
                  val xR = RealVector.sub (xs, base + r)
                  val uR = Vector.sub (uNodes, base + r)
                  val dr = Vector.sub (cglDeriv, r)
                  val uxR = RealVector.tabulate (npde, fn c =>
                    let
                      fun sumK (k, acc) =
                        if k > p then invHalf * acc
                        else sumK (k + 1, acc + RealVector.sub (dr, k) * RealVector.sub (Vector.sub (uNodes, base + k), c))
                    in sumK (0, 0.0) end)
                  val fl = (#flux pde) {x = xR, t = t, u = uR, ux = uxR, v = vVec}
                  val () = PdeInternal.checkVecLen (ctx ^ " flux", npde, fl)
                in fl end)
            end

          fun daeResidual (t : real, y : RealVector.vector, yp : RealVector.vector) : RealVector.vector =
            let
              val (uNodes, vVec) = unpackState y
              val (upNodes, vpVec) = unpackState yp
              val allFlux = Vector.tabulate (nElem, fn e => elemCglFlux (e, t, uNodes, vVec))
              val out = RealArray.array (totalDim, 0.0)

              (* Left boundary at node 0 *)
              val () =
                let
                  val u0v = Vector.sub (uNodes, 0)
                  val r0 = Vector.sub (Vector.sub (allFlux, 0), 0)
                in
                  case #leftBc pde of
                    Dirichlet gL =>
                      let val g = gL (t, vVec)
                          val () = PdeInternal.checkVecLen (ctx ^ " leftBc", npde, g)
                          fun lp c = if c >= npde then () else (
                            RealArray.update (out, c, RealVector.sub (u0v, c) - RealVector.sub (g, c));
                            lp (c + 1))
                      in lp 0 end
                  | Flux fL =>
                      let val rv = fL (t, u0v, vVec)
                          val () = PdeInternal.checkVecLen (ctx ^ " leftBc", npde, rv)
                          fun lp c = if c >= npde then () else (
                            RealArray.update (out, c, RealVector.sub (r0, c) - RealVector.sub (rv, c));
                            lp (c + 1))
                      in lp 0 end
                  | GeneralBc {beta, gamma} =>
                      let val bv = beta (t, u0v, vVec)
                          val gv = gamma (t, u0v, vVec)
                          val () = PdeInternal.checkVecLen (ctx ^ " leftBc beta", npde, bv)
                          val () = PdeInternal.checkVecLen (ctx ^ " leftBc gamma", npde, gv)
                          fun lp c = if c >= npde then () else (
                            RealArray.update (out, c, RealVector.sub (bv, c) * RealVector.sub (r0, c) + RealVector.sub (gv, c));
                            lp (c + 1))
                      in lp 0 end
                end

              (* Right boundary at node nNodes - 1 *)
              val () =
                let
                  val uNv = Vector.sub (uNodes, nNodes - 1)
                  val rN = Vector.sub (Vector.sub (allFlux, nElem - 1), p)
                  val base = (nNodes - 1) * npde
                in
                  case #rightBc pde of
                    Dirichlet gR =>
                      let val g = gR (t, vVec)
                          val () = PdeInternal.checkVecLen (ctx ^ " rightBc", npde, g)
                          fun lp c = if c >= npde then () else (
                            RealArray.update (out, base + c, RealVector.sub (uNv, c) - RealVector.sub (g, c));
                            lp (c + 1))
                      in lp 0 end
                  | Flux fR =>
                      let val rv = fR (t, uNv, vVec)
                          val () = PdeInternal.checkVecLen (ctx ^ " rightBc", npde, rv)
                          fun lp c = if c >= npde then () else (
                            RealArray.update (out, base + c, RealVector.sub (rN, c) - RealVector.sub (rv, c));
                            lp (c + 1))
                      in lp 0 end
                  | GeneralBc {beta, gamma} =>
                      let val bv = beta (t, uNv, vVec)
                          val gv = gamma (t, uNv, vVec)
                          val () = PdeInternal.checkVecLen (ctx ^ " rightBc beta", npde, bv)
                          val () = PdeInternal.checkVecLen (ctx ^ " rightBc gamma", npde, gv)
                          fun lp c = if c >= npde then () else (
                            RealArray.update (out, base + c, RealVector.sub (bv, c) * RealVector.sub (rN, c) + RealVector.sub (gv, c));
                            lp (c + 1))
                      in lp 0 end
                end

              (* Interior collocation equations on each element e and flux continuity at breakpoints *)
              fun fillElem e =
                if e >= nElem then ()
                else
                  let
                    val xa = RealVector.sub (breakpoints, e)
                    val xb = RealVector.sub (breakpoints, e + 1)
                    val mid = 0.5 * (xa + xb)
                    val half = 0.5 * (xb - xa)
                    val invHalf = 1.0 / half
                    val baseNode = e * p
                    val eFlux = Vector.sub (allFlux, e)
                    (* Weighted flux x^m * R at each CGL node r = 0..p *)
                    val xmFlux = Vector.tabulate (p + 1, fn r =>
                      let
                        val xrm = powInt (RealVector.sub (xs, baseNode + r), m)
                        val rf = Vector.sub (eFlux, r)
                      in
                        RealVector.tabulate (npde, fn c => xrm * RealVector.sub (rf, c))
                      end)
                    fun fillGl q =
                      if q >= p - 1 then ()
                      else
                        let
                          val xQ = mid + half * RealVector.sub (refGl, q)
                          val (lQ, dQ) = Vector.sub (glBasis, q)
                          val uQ = RealVector.tabulate (npde, fn c =>
                            let fun s (r, acc) = if r > p then acc else s (r + 1, acc + RealVector.sub (lQ, r) * RealVector.sub (Vector.sub (uNodes, baseNode + r), c))
                            in s (0, 0.0) end)
                          val upQ = RealVector.tabulate (npde, fn c =>
                            let fun s (r, acc) = if r > p then acc else s (r + 1, acc + RealVector.sub (lQ, r) * RealVector.sub (Vector.sub (upNodes, baseNode + r), c))
                            in s (0, 0.0) end)
                          val uxQ = RealVector.tabulate (npde, fn c =>
                            let fun s (r, acc) = if r > p then invHalf * acc else s (r + 1, acc + RealVector.sub (dQ, r) * RealVector.sub (Vector.sub (uNodes, baseNode + r), c))
                            in s (0, 0.0) end)
                          val invXmQ = 1.0 / powInt (xQ, m)
                          val divR = RealVector.tabulate (npde, fn c =>
                            let fun s (r, acc) = if r > p then invXmQ * invHalf * acc else s (r + 1, acc + RealVector.sub (dQ, r) * RealVector.sub (Vector.sub (xmFlux, r), c))
                            in s (0, 0.0) end)
                          val pupQ = applyPMat (ctx, #pMatrix pde, xQ, t, uQ, uxQ, upQ, npde)
                          val qVal = (#source pde) {x = xQ, t = t, u = uQ, ux = uxQ, v = vVec}
                          val () = PdeInternal.checkVecLen (ctx ^ " source", npde, qVal)
                          val rowBase = (baseNode + 1 + q) * npde
                          fun lp c = if c >= npde then () else (
                            RealArray.update (out, rowBase + c,
                              RealVector.sub (pupQ, c) + RealVector.sub (qVal, c) - RealVector.sub (divR, c));
                            lp (c + 1))
                        in
                          lp 0; fillGl (q + 1)
                        end
                    val () = fillGl 0
                    (* Flux continuity across interior breakpoint e + 1 *)
                    val () =
                      if e < nElem - 1 then
                        let
                          val rLeft = Vector.sub (eFlux, p)
                          val rRight = Vector.sub (Vector.sub (allFlux, e + 1), 0)
                          val rowBase = ((e + 1) * p) * npde
                          fun lp c = if c >= npde then () else (
                            RealArray.update (out, rowBase + c, RealVector.sub (rRight, c) - RealVector.sub (rLeft, c));
                            lp (c + 1))
                        in lp 0 end
                      else ()
                  in
                    fillElem (e + 1)
                  end
              val () = fillElem 0

              val () =
                case #coupledOde pde of
                  NONE => ()
                | SOME ode =>
                    let
                      val rOde = (#residual ode) {t = t, v = vVec, vp = vpVec, uAt = fn idx => Vector.sub (uNodes, idx)}
                      val () = PdeInternal.checkVecLen (ctx ^ " coupledOde residual", numOde, rOde)
                      fun lp k = if k >= numOde then () else (
                        RealArray.update (out, pdeDim + k, RealVector.sub (rOde, k));
                        lp (k + 1))
                    in lp 0 end
            in
              RealArray.vector out
            end

          (* Breakpoints & boundaries are algebraic; interior CGL nodes are differential *)
          val varKinds = Vector.tabulate (totalDim, fn k =>
            if k >= pdeDim then
              (case #coupledOde pde of
                 SOME {varKinds = SOME vk, ...} => Vector.sub (vk, k - pdeDim)
               | _ => Dae.Differential)
            else
              let val nodeIdx = k div npde
              in if nodeIdx mod p = 0 then Dae.Algebraic else Dae.Differential end)

          val y0 = RealVector.tabulate (totalDim, fn k =>
            if k < pdeDim then RealVector.sub (Vector.sub (uInitNodes, k div npde), k mod npde)
            else RealVector.sub (vInit, k - pdeDim))
          val yp0 = RealVector.tabulate (totalDim, fn k =>
            if k < pdeDim then 0.0
            else
              case #coupledOde pde of
                SOME {vp0 = SOME vp, ...} => RealVector.sub (vp, k - pdeDim)
              | _ => 0.0)

          val jac =
            if numOde = 0 then
              let val bw = Int.min (totalDim - 1, (p + 1) * npde)
              in Dae.DaeFiniteDiffBanded {ml = bw, mu = bw} end
            else
              let
                val builder = SparseBuild.CooBuilder.create TensorDtype.bool (totalDim, totalDim)
                val bw = (p + 1) * npde
                fun addRow r =
                  if r >= totalDim then ()
                  else if r < pdeDim then
                    let
                      val cLo = Int.max (0, r - bw)
                      val cHi = Int.min (pdeDim - 1, r + bw)
                      fun lp c = if c > cHi then () else (
                        SparseBuild.CooBuilder.push (builder, r, c, true); lp (c + 1))
                      fun lpO k = if k >= numOde then () else (
                        SparseBuild.CooBuilder.push (builder, r, pdeDim + k, true); lpO (k + 1))
                    in lp cLo; lpO 0; addRow (r + 1) end
                  else
                    let fun lp c = if c >= totalDim then () else (
                          SparseBuild.CooBuilder.push (builder, r, c, true); lp (c + 1))
                    in lp 0; addRow (r + 1) end
                val () = addRow 0
              in
                Dae.DaeFiniteDiffSparse (SparseBuild.CooBuilder.toCsr SparseBuild.KeepLast builder)
              end

          val daeOpts : Dae.options = {
            method = Dae.BdfDassl,
            rtol = #rtol opts,
            atol = #atol opts,
            atolVec = NONE,
            initialStep = #initialStep opts,
            minStep = 1.0e~14,
            maxStep = #maxStep opts,
            maxOrder = SOME 5,
            excludeAlgebraic = true,
            computeConsistentIC = true,
            limits = SOME (PdeInternal.toDiffEqLimits lim)
          }
          val sol = PdeInternal.wrapDiffEq (ctx, fn () =>
            Dae.solve daeOpts {
              residual = daeResidual,
              t0 = t0,
              t1 = t1,
              y0 = y0,
              yp0 = yp0,
              varKinds = SOME varKinds,
              jacobian = jac,
              events = []
            })
          val () =
            case #status sol of
              Ivp.Completed => ()
            | st => PdeError.fail (PdeError.ConvergenceFailure, ctx ^ ": collocation DAE ended with " ^ Ivp.statusName st)
          val ts = #ts sol
          val ys = #ys sol
          val nTimes = Vector.length ys
          val unpacked = Vector.tabulate (nTimes, fn k => unpackState (Vector.sub (ys, k)))
          val uHist = Vector.map #1 unpacked
          val (uFin, vFin) = Vector.sub (unpacked, nTimes - 1)
        in
          {
            method = "Chebyshev C0 Collocation (p=" ^ Int.toString p ^ ")",
            t0 = t0,
            tEnd = #tEnd sol,
            numPde = npde,
            numOde = numOde,
            xs = xs,
            ts = ts,
            uFinal = uFin,
            vFinal = vFin,
            xHistory = Vector.tabulate (nTimes, fn _ => xs),
            uHistory = uHist,
            evalAt = evalPoly uFin,
            steps = #stepsAccepted (#stats sol)
          }
        end
    end

  (* ---- 3. Second-Order Keller Box Scheme (d03pr) ---- *)

  fun solveKellerBox (opts : keller_options)
                     {numVars : int, numLeftBc : int, residual, leftBc, rightBc,
                      xs : RealVector.vector, t0 : real, t1 : real, u0} : solution =
    let
      val ctx = "Pde1dMol.solveKellerBox"
      val lim = PdeInternal.resolveLimits (#limits opts)
      val nx = RealVector.length xs
      val () = PdeInternal.checkComponents (lim, ctx, numVars)
      val () = PdeInternal.checkGridNodes (lim, ctx, nx)
      val () = PdeInternal.checkStrictGrid (ctx, xs, 2)
      val () =
        if numLeftBc < 0 orelse numLeftBc > numVars then
          PdeError.fail (PdeError.InvalidBoundary, ctx ^ ": numLeftBc must be in [0, numVars]")
        else ()
      val numRightBc = numVars - numLeftBc
      val () = PdeInternal.checkTimeSteps (lim, ctx, #numSteps opts)
      val () = PdeInternal.checkFiniteReal (ctx ^ " t0", t0)
      val () = PdeInternal.checkFiniteReal (ctx ^ " t1", t1)
      val () =
        if t1 < t0 then PdeError.fail (PdeError.InvalidConfig, ctx ^ ": t1 must be >= t0") else ()
      val () =
        if not (Real.isFinite (#newtonTol opts)) orelse #newtonTol opts <= 0.0 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": newtonTol must be positive")
        else if #maxNewtonIter opts <= 0 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": maxNewtonIter must be positive")
        else ()

      val dim = nx * numVars
      val ml = Int.min (dim - 1, 2 * numVars - 1)
      val mu = Int.min (dim - 1, 2 * numVars - 1)
      val () = PdeInternal.checkBytes (lim, ctx, IntInf.fromInt (dim * (2 * ml + mu + 4) * 8))

      val uInitNodes = Vector.tabulate (nx, fn i =>
        let
          val v = u0 (RealVector.sub (xs, i))
          val () = PdeInternal.checkVecLen (ctx ^ " u0", numVars, v)
        in v end)

      fun packNodes (nodes : RealVector.vector vector) : RealVector.vector =
        RealVector.tabulate (dim, fn k => RealVector.sub (Vector.sub (nodes, k div numVars), k mod numVars))

      fun unpackNodes (y : RealVector.vector) : RealVector.vector vector =
        Vector.tabulate (nx, fn i =>
          RealVector.tabulate (numVars, fn c => RealVector.sub (y, i * numVars + c)))
    in
      if Real.== (t1, t0) then
        {
          method = "Keller Box",
          t0 = t0,
          tEnd = t1,
          numPde = numVars,
          numOde = 0,
          xs = xs,
          ts = RealVector.fromList [t0],
          uFinal = uInitNodes,
          vFinal = PdeInternal.vecZero 0,
          xHistory = Vector.fromList [xs],
          uHistory = Vector.fromList [uInitNodes],
          evalAt = PdeInternal.interp1dVec (xs, uInitNodes),
          steps = 0
        }
      else
        let
          val nSteps = #numSteps opts
          val dt = (t1 - t0) / Real.fromInt nSteps
          val tsArr = RealArray.array (nSteps + 1, t0)
          val uHistArr = Array.array (nSteps + 1, uInitNodes)

          fun stepLoop (step : int, yPrev : RealVector.vector) : RealVector.vector =
            if step >= nSteps then yPrev
            else
              let
                val tPrev = t0 + Real.fromInt step * dt
                val tNext = if step = nSteps - 1 then t1 else tPrev + dt
                val dtStep = tNext - tPrev
                val tMid = 0.5 * (tPrev + tNext)
                val inv2Dt = 0.5 / dtStep

                fun evalStepRes (yCur : RealVector.vector) : RealVector.vector =
                  let
                    val out = RealArray.array (dim, 0.0)
                    (* Left BC rows *)
                    val () =
                      if numLeftBc > 0 then
                        let
                          val uL = RealVector.tabulate (numVars, fn c => RealVector.sub (yCur, c))
                          val rL = leftBc (tNext, uL)
                          val () = PdeInternal.checkVecLen (ctx ^ " leftBc", numLeftBc, rL)
                          fun lp c = if c >= numLeftBc then () else (
                            RealArray.update (out, c, RealVector.sub (rL, c)); lp (c + 1))
                        in lp 0 end
                      else ()
                    (* Box interior equations *)
                    fun boxLoop j =
                      if j >= nx - 1 then ()
                      else
                        let
                          val xMid = 0.5 * (RealVector.sub (xs, j) + RealVector.sub (xs, j + 1))
                          val dx = RealVector.sub (xs, j + 1) - RealVector.sub (xs, j)
                          val inv2Dx = 0.5 / dx
                          val b0 = j * numVars
                          val b1 = (j + 1) * numVars
                          val uMid = RealVector.tabulate (numVars, fn c =>
                            0.25 * (RealVector.sub (yPrev, b0 + c) + RealVector.sub (yPrev, b1 + c)
                                  + RealVector.sub (yCur, b0 + c) + RealVector.sub (yCur, b1 + c)))
                          val uxMid = RealVector.tabulate (numVars, fn c =>
                            inv2Dx * ((RealVector.sub (yCur, b1 + c) - RealVector.sub (yCur, b0 + c))
                                    + (RealVector.sub (yPrev, b1 + c) - RealVector.sub (yPrev, b0 + c))))
                          val utMid = RealVector.tabulate (numVars, fn c =>
                            inv2Dt * ((RealVector.sub (yCur, b0 + c) + RealVector.sub (yCur, b1 + c))
                                    - (RealVector.sub (yPrev, b0 + c) + RealVector.sub (yPrev, b1 + c))))
                          val rBox = residual {x = xMid, t = tMid, u = uMid, ux = uxMid, ut = utMid}
                          val () = PdeInternal.checkVecLen (ctx ^ " residual", numVars, rBox)
                          val rowBase = numLeftBc + j * numVars
                          fun lp c = if c >= numVars then () else (
                            RealArray.update (out, rowBase + c, RealVector.sub (rBox, c)); lp (c + 1))
                        in
                          lp 0; boxLoop (j + 1)
                        end
                    val () = boxLoop 0
                    (* Right BC rows *)
                    val () =
                      if numRightBc > 0 then
                        let
                          val baseR = (nx - 1) * numVars
                          val uR = RealVector.tabulate (numVars, fn c => RealVector.sub (yCur, baseR + c))
                          val rR = rightBc (tNext, uR)
                          val () = PdeInternal.checkVecLen (ctx ^ " rightBc", numRightBc, rR)
                          val rowBase = dim - numRightBc
                          fun lp c = if c >= numRightBc then () else (
                            RealArray.update (out, rowBase + c, RealVector.sub (rR, c)); lp (c + 1))
                        in lp 0 end
                      else ()
                  in
                    RealArray.vector out
                  end

                fun newton (iter : int, yCur : RealVector.vector) : RealVector.vector =
                  let
                    val fCur = evalStepRes yCur
                    val resNorm = PdeInternal.vecNormInf fCur
                  in
                    if resNorm <= #newtonTol opts then yCur
                    else if iter >= #maxNewtonIter opts then
                      PdeError.fail (PdeError.ConvergenceFailure,
                        ctx ^ ": Newton failed to converge at step " ^ Int.toString (step + 1)
                        ^ " (residual=" ^ Real.toString resNorm ^ ")")
                    else
                      let
                        val ab = PdeInternal.buildBandedJac (dim, ml, mu, yCur, fCur, evalStepRes)
                        val negF = RealArray.tabulate (dim, fn i => ~(RealVector.sub (fCur, i)))
                        val delta = PdeInternal.solveBandedInPlace (ctx, dim, ml, mu, ab, negF)
                        (* Backtracking line search *)
                        fun lineSearch (lam : real, tries : int) : RealVector.vector =
                          let
                            val yTry = RealVector.tabulate (dim, fn i =>
                              RealVector.sub (yCur, i) + lam * RealArray.sub (delta, i))
                            val nTry = PdeInternal.vecNormInf (evalStepRes yTry)
                          in
                            if nTry < resNorm orelse tries >= 8 orelse nTry <= #newtonTol opts then yTry
                            else lineSearch (0.5 * lam, tries + 1)
                          end
                        val yNext = lineSearch (1.0, 0)
                      in
                        newton (iter + 1, yNext)
                      end
                  end

                val ySol = newton (0, yPrev)
              in
                RealArray.update (tsArr, step + 1, tNext);
                Array.update (uHistArr, step + 1, unpackNodes ySol);
                stepLoop (step + 1, ySol)
              end

          val yFinal = stepLoop (0, packNodes uInitNodes)
          val uFin = unpackNodes yFinal
          val uHist = Array.vector uHistArr
        in
          {
            method = "Keller Box",
            t0 = t0,
            tEnd = t1,
            numPde = numVars,
            numOde = 0,
            xs = xs,
            ts = RealArray.vector tsArr,
            uFinal = uFin,
            vFinal = PdeInternal.vecZero 0,
            xHistory = Vector.tabulate (nSteps + 1, fn _ => xs),
            uHistory = uHist,
            evalAt = PdeInternal.interp1dVec (xs, uFin),
            steps = nSteps
          }
        end
    end

  (* ---- 4. Adaptive Moving Mesh (MMPDE5 / MMPDE6, d03pp) ---- *)

  fun solveMovingMesh (opts : moving_mesh_options)
                      {pde : flux_pde, xs : RealVector.vector, t0 : real, t1 : real, u0} : solution =
    let
      val ctx = "Pde1dMol.solveMovingMesh"
      val lim = PdeInternal.resolveLimits (#limits opts)
      val npde = #numPde pde
      val nx = RealVector.length xs
      val () = PdeInternal.checkComponents (lim, ctx, npde)
      val () = PdeInternal.checkGridNodes (lim, ctx, nx)
      val () = PdeInternal.checkStrictGrid (ctx, xs, 4)
      val () = PdeInternal.checkFiniteReal (ctx ^ " t0", t0)
      val () = PdeInternal.checkFiniteReal (ctx ^ " t1", t1)
      val () =
        if t1 < t0 then PdeError.fail (PdeError.InvalidConfig, ctx ^ ": t1 must be >= t0") else ()
      val () = checkTolerances (ctx, #rtol opts, #atol opts)
      val () = checkGeometry (ctx, #geometry pde, RealVector.sub (xs, 0))
      val () =
        if not (Real.isFinite (#tau opts)) orelse #tau opts <= 0.0 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": tau must be positive and finite")
        else if not (Real.isFinite (#alpha opts)) orelse #alpha opts < 0.0 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": alpha must be non-negative and finite")
        else if not (Real.isFinite (#beta opts)) orelse #beta opts < 0.0 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": beta must be non-negative and finite")
        else if #smoothPasses opts < 0 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": smoothPasses must be non-negative")
        else ()
      val m = geomExp (#geometry pde)
      val numOde = case #coupledOde pde of NONE => 0 | SOME c => #numOde c
      val () =
        case #coupledOde pde of
          NONE => ()
        | SOME c => (
            PdeInternal.checkComponents (lim, ctx ^ " coupledOde", numOde);
            PdeInternal.checkVecLen (ctx ^ " v0", numOde, #v0 c)
          )

      val uInitNodes = Vector.tabulate (nx, fn i =>
        let
          val v = u0 (RealVector.sub (xs, i))
          val () = PdeInternal.checkVecLen (ctx ^ " u0", npde, v)
        in v end)
      val vInit = case #coupledOde pde of NONE => PdeInternal.vecZero 0 | SOME c => #v0 c
      val methodName = case #mmpde opts of Mmpde5 => "Moving Mesh (MMPDE5)" | Mmpde6 => "Moving Mesh (MMPDE6)"
    in
      if Real.== (t1, t0) then
        {
          method = methodName,
          t0 = t0,
          tEnd = t1,
          numPde = npde,
          numOde = numOde,
          xs = xs,
          ts = RealVector.fromList [t0],
          uFinal = uInitNodes,
          vFinal = vInit,
          xHistory = Vector.fromList [xs],
          uHistory = Vector.fromList [uInitNodes],
          evalAt = PdeInternal.interp1dVec (xs, uInitNodes),
          steps = 0
        }
      else
        let
          val block = npde + 1
          val pdeMeshDim = nx * block
          val totalDim = pdeMeshDim + numOde
          val () = PdeInternal.checkBytes (lim, ctx, IntInf.fromInt (totalDim * 96))
          val xLeftFixed = RealVector.sub (xs, 0)
          val xRightFixed = RealVector.sub (xs, nx - 1)
          val dxi = 1.0 / Real.fromInt (nx - 1)
          val invDxi2 = 1.0 / (dxi * dxi)
          val mp1 = Real.fromInt (m + 1)

          fun unpack (y : RealVector.vector) : RealVector.vector vector * RealVector.vector * RealVector.vector =
            let
              val uNodes = Vector.tabulate (nx, fn i =>
                RealVector.tabulate (npde, fn c => RealVector.sub (y, i * block + c)))
              val xVec = RealVector.tabulate (nx, fn i => RealVector.sub (y, i * block + npde))
              val vVec = RealVector.tabulate (numOde, fn k => RealVector.sub (y, pdeMeshDim + k))
            in (uNodes, xVec, vVec) end

          fun smoothMonitor (raw : RealVector.vector) : RealVector.vector =
            let
              val a = RealArray.tabulate (nx, fn i => RealVector.sub (raw, i))
              val b = RealArray.array (nx, 0.0)
              fun pass p =
                if p >= #smoothPasses opts then ()
                else
                  let
                    val () = RealArray.update (b, 0, 0.5 * (RealArray.sub (a, 0) + RealArray.sub (a, 1)))
                    val () = RealArray.update (b, nx - 1, 0.5 * (RealArray.sub (a, nx - 2) + RealArray.sub (a, nx - 1)))
                    fun lp i =
                      if i >= nx - 1 then ()
                      else (
                        RealArray.update (b, i,
                          0.25 * RealArray.sub (a, i - 1) + 0.5 * RealArray.sub (a, i) + 0.25 * RealArray.sub (a, i + 1));
                        lp (i + 1)
                      )
                    val () = lp 1
                    fun cp i = if i >= nx then () else (RealArray.update (a, i, RealArray.sub (b, i)); cp (i + 1))
                    val () = cp 0
                  in
                    pass (p + 1)
                  end
              val () = pass 0
            in
              RealArray.vector a
            end

          fun daeResidual (t : real, y : RealVector.vector, yp : RealVector.vector) : RealVector.vector =
            let
              val (uNodes, xCur, vVec) = unpack y
              val (upNodes, xpCur, vpVec) = unpack yp
              (* Enforce positive interval widths during tentative Newton probes *)
              val minSpacing = 1.0e~12 * (xRightFixed - xLeftFixed)
              fun checkOrder i =
                if i >= nx - 1 then true
                else if RealVector.sub (xCur, i + 1) - RealVector.sub (xCur, i) <= minSpacing then false
                else checkOrder (i + 1)
            in
              if not (checkOrder 0) then
                RealVector.tabulate (totalDim, fn _ => Real.posInf)
              else
                let
                  val uxNodes = computeUx (xCur, uNodes, npde)
                  val uxxNodes = computeUxx (xCur, uNodes, npde)
                  val xm = RealVector.tabulate (nx - 1, fn i =>
                    0.5 * (RealVector.sub (xCur, i) + RealVector.sub (xCur, i + 1)))
                  val hm = RealVector.tabulate (nx - 1, fn i =>
                    RealVector.sub (xCur, i + 1) - RealVector.sub (xCur, i))
                  val area = RealVector.tabulate (nx - 1, fn i => powInt (RealVector.sub (xm, i), m))
                  val areaL = powInt (RealVector.sub (xCur, 0), m)
                  val areaR = powInt (RealVector.sub (xCur, nx - 1), m)
                  val vol = RealVector.tabulate (nx, fn i =>
                    if i = 0 then (powInt (RealVector.sub (xm, 0), m + 1) - powInt (RealVector.sub (xCur, 0), m + 1)) / mp1
                    else if i = nx - 1 then (powInt (RealVector.sub (xCur, nx - 1), m + 1) - powInt (RealVector.sub (xm, nx - 2), m + 1)) / mp1
                    else (powInt (RealVector.sub (xm, i), m + 1) - powInt (RealVector.sub (xm, i - 1), m + 1)) / mp1)
                  val midFlux = Vector.tabulate (nx - 1, fn i =>
                    let
                      val uL = Vector.sub (uNodes, i)
                      val uR = Vector.sub (uNodes, i + 1)
                      val h = RealVector.sub (hm, i)
                      val uM = RealVector.tabulate (npde, fn c => 0.5 * (RealVector.sub (uL, c) + RealVector.sub (uR, c)))
                      val uxM = RealVector.tabulate (npde, fn c => (RealVector.sub (uR, c) - RealVector.sub (uL, c)) / h)
                    in (#flux pde) {x = RealVector.sub (xm, i), t = t, u = uM, ux = uxM, v = vVec} end)

                  val rawMon = RealVector.tabulate (nx, fn i =>
                    case #monitor opts of
                      SOME mf =>
                        Real.max (1.0e~6, mf {
                          x = RealVector.sub (xCur, i), t = t,
                          u = Vector.sub (uNodes, i),
                          ux = Vector.sub (uxNodes, i),
                          uxx = Vector.sub (uxxNodes, i)
                        })
                    | NONE =>
                        let
                          val uxI = Vector.sub (uxNodes, i)
                          val uxxI = Vector.sub (uxxNodes, i)
                          fun sumSq (v, c, acc) =
                            if c >= npde then acc
                            else let val z = RealVector.sub (v, c) in sumSq (v, c + 1, acc + z * z) end
                        in
                          Math.sqrt (1.0 + #alpha opts * sumSq (uxI, 0, 0.0) + #beta opts * sumSq (uxxI, 0, 0.0))
                        end)
                  val mon = smoothMonitor rawMon
                  val out = RealArray.array (totalDim, 0.0)

                  fun fillNode i =
                    if i >= nx then ()
                    else
                      let
                        val xI = RealVector.sub (xCur, i)
                        val xpI = RealVector.sub (xpCur, i)
                        val uI = Vector.sub (uNodes, i)
                        val upI = Vector.sub (upNodes, i)
                        val uxI = Vector.sub (uxNodes, i)
                        (* ALE material derivative: du/dt|_x = du/dt|_xi - x_t * u_x *)
                        val utEuler = RealVector.tabulate (npde, fn c =>
                          RealVector.sub (upI, c) - xpI * RealVector.sub (uxI, c))
                        val pupI = applyPMat (ctx, #pMatrix pde, xI, t, uI, uxI, utEuler, npde)
                        val qI = (#source pde) {x = xI, t = t, u = uI, ux = uxI, v = vVec}
                        val vi = RealVector.sub (vol, i)
                        val base = i * block

                        val () =
                          if i = 0 then
                            let
                              val rHalf = Vector.sub (midFlux, 0)
                              val aHalf = RealVector.sub (area, 0)
                            in
                              case #leftBc pde of
                                Dirichlet gL =>
                                  let val g = gL (t, vVec)
                                      fun lp c = if c >= npde then () else (
                                        RealArray.update (out, base + c, RealVector.sub (uI, c) - RealVector.sub (g, c));
                                        lp (c + 1))
                                  in lp 0 end
                              | Flux fL =>
                                  let val rv = fL (t, uI, vVec)
                                      fun lp c = if c >= npde then () else (
                                        RealArray.update (out, base + c,
                                          RealVector.sub (pupI, c) + RealVector.sub (qI, c)
                                          - (aHalf * RealVector.sub (rHalf, c) - areaL * RealVector.sub (rv, c)) / vi);
                                        lp (c + 1))
                                  in lp 0 end
                              | GeneralBc {beta, gamma} =>
                                  let val bv = beta (t, uI, vVec)
                                      val gv = gamma (t, uI, vVec)
                                      fun lp c = if c >= npde then () else
                                        let
                                          val bc = RealVector.sub (bv, c)
                                          val gc = RealVector.sub (gv, c)
                                          val res =
                                            if Real.abs bc < 1.0e~14 then gc
                                            else RealVector.sub (pupI, c) + RealVector.sub (qI, c)
                                                 - (aHalf * RealVector.sub (rHalf, c) + areaL * (gc / bc)) / vi
                                        in RealArray.update (out, base + c, res); lp (c + 1) end
                                  in lp 0 end
                            end
                          else if i = nx - 1 then
                            let
                              val rHalf = Vector.sub (midFlux, nx - 2)
                              val aHalf = RealVector.sub (area, nx - 2)
                            in
                              case #rightBc pde of
                                Dirichlet gR =>
                                  let val g = gR (t, vVec)
                                      fun lp c = if c >= npde then () else (
                                        RealArray.update (out, base + c, RealVector.sub (uI, c) - RealVector.sub (g, c));
                                        lp (c + 1))
                                  in lp 0 end
                              | Flux fR =>
                                  let val rv = fR (t, uI, vVec)
                                      fun lp c = if c >= npde then () else (
                                        RealArray.update (out, base + c,
                                          RealVector.sub (pupI, c) + RealVector.sub (qI, c)
                                          - (areaR * RealVector.sub (rv, c) - aHalf * RealVector.sub (rHalf, c)) / vi);
                                        lp (c + 1))
                                  in lp 0 end
                              | GeneralBc {beta, gamma} =>
                                  let val bv = beta (t, uI, vVec)
                                      val gv = gamma (t, uI, vVec)
                                      fun lp c = if c >= npde then () else
                                        let
                                          val bc = RealVector.sub (bv, c)
                                          val gc = RealVector.sub (gv, c)
                                          val res =
                                            if Real.abs bc < 1.0e~14 then gc
                                            else RealVector.sub (pupI, c) + RealVector.sub (qI, c)
                                                 - (~areaR * (gc / bc) - aHalf * RealVector.sub (rHalf, c)) / vi
                                        in RealArray.update (out, base + c, res); lp (c + 1) end
                                  in lp 0 end
                            end
                          else
                            let
                              val rR = Vector.sub (midFlux, i)
                              val rL = Vector.sub (midFlux, i - 1)
                              val aR = RealVector.sub (area, i)
                              val aL = RealVector.sub (area, i - 1)
                              fun lp c = if c >= npde then () else (
                                RealArray.update (out, base + c,
                                  RealVector.sub (pupI, c) + RealVector.sub (qI, c)
                                  - (aR * RealVector.sub (rR, c) - aL * RealVector.sub (rL, c)) / vi);
                                lp (c + 1))
                            in lp 0 end

                        (* Mesh equation for x_i *)
                        val meshRes =
                          if i = 0 then xI - xLeftFixed
                          else if i = nx - 1 then xI - xRightFixed
                          else
                            let
                              val mR = 0.5 * (RealVector.sub (mon, i) + RealVector.sub (mon, i + 1))
                              val mL = 0.5 * (RealVector.sub (mon, i - 1) + RealVector.sub (mon, i))
                              val equidist =
                                invDxi2 * (mR * (RealVector.sub (xCur, i + 1) - xI)
                                         - mL * (xI - RealVector.sub (xCur, i - 1)))
                            in
                              case #mmpde opts of
                                Mmpde5 => #tau opts * xpI - equidist
                              | Mmpde6 =>
                                  let
                                    val xpp = RealVector.sub (xpCur, i + 1) - 2.0 * xpI + RealVector.sub (xpCur, i - 1)
                                  in
                                    ~(#tau opts) * invDxi2 * xpp - equidist
                                  end
                            end
                        val () = RealArray.update (out, base + npde, meshRes)
                      in
                        fillNode (i + 1)
                      end
                  val () = fillNode 0

                  val () =
                    case #coupledOde pde of
                      NONE => ()
                    | SOME ode =>
                        let
                          val rOde = (#residual ode) {t = t, v = vVec, vp = vpVec, uAt = fn idx => Vector.sub (uNodes, idx)}
                          fun lp k = if k >= numOde then () else (
                            RealArray.update (out, pdeMeshDim + k, RealVector.sub (rOde, k)); lp (k + 1))
                        in lp 0 end
                in
                  RealArray.vector out
                end
            end

          val varKinds = Vector.tabulate (totalDim, fn k =>
            if k >= pdeMeshDim then
              (case #coupledOde pde of
                 SOME {varKinds = SOME vk, ...} => Vector.sub (vk, k - pdeMeshDim)
               | _ => Dae.Differential)
            else
              let
                val i = k div block
                val c = k mod block
              in
                if c = npde then
                  if i = 0 orelse i = nx - 1 then Dae.Algebraic else Dae.Differential
                else if i = 0 then
                  (case #leftBc pde of Dirichlet _ => Dae.Algebraic | _ => Dae.Differential)
                else if i = nx - 1 then
                  (case #rightBc pde of Dirichlet _ => Dae.Algebraic | _ => Dae.Differential)
                else Dae.Differential
              end)

          val y0 = RealVector.tabulate (totalDim, fn k =>
            if k < pdeMeshDim then
              let val i = k div block val c = k mod block
              in if c < npde then RealVector.sub (Vector.sub (uInitNodes, i), c)
                 else RealVector.sub (xs, i) end
            else RealVector.sub (vInit, k - pdeMeshDim))
          val yp0 = RealVector.tabulate (totalDim, fn _ => 0.0)

          val jac =
            if numOde = 0 then
              let val bw = Int.min (totalDim - 1, (3 + #smoothPasses opts) * block)
              in Dae.DaeFiniteDiffBanded {ml = bw, mu = bw} end
            else
              let
                val bw = (3 + #smoothPasses opts) * block
                val builder = SparseBuild.CooBuilder.create TensorDtype.bool (totalDim, totalDim)
                fun addRow r =
                  if r >= totalDim then ()
                  else if r < pdeMeshDim then
                    let
                      val cLo = Int.max (0, r - bw)
                      val cHi = Int.min (pdeMeshDim - 1, r + bw)
                      fun lp c = if c > cHi then () else (
                        SparseBuild.CooBuilder.push (builder, r, c, true); lp (c + 1))
                      fun lpO k = if k >= numOde then () else (
                        SparseBuild.CooBuilder.push (builder, r, pdeMeshDim + k, true); lpO (k + 1))
                    in lp cLo; lpO 0; addRow (r + 1) end
                  else
                    let fun lp c = if c >= totalDim then () else (
                          SparseBuild.CooBuilder.push (builder, r, c, true); lp (c + 1))
                    in lp 0; addRow (r + 1) end
                val () = addRow 0
              in
                Dae.DaeFiniteDiffSparse (SparseBuild.CooBuilder.toCsr SparseBuild.KeepLast builder)
              end

          val daeOpts : Dae.options = {
            method = Dae.BdfDassl,
            rtol = #rtol opts,
            atol = #atol opts,
            atolVec = NONE,
            initialStep = #initialStep opts,
            minStep = 1.0e~14,
            maxStep = #maxStep opts,
            maxOrder = SOME 5,
            excludeAlgebraic = true,
            computeConsistentIC = true,
            limits = SOME (PdeInternal.toDiffEqLimits lim)
          }
          val sol = PdeInternal.wrapDiffEq (ctx, fn () =>
            Dae.solve daeOpts {
              residual = daeResidual,
              t0 = t0,
              t1 = t1,
              y0 = y0,
              yp0 = yp0,
              varKinds = SOME varKinds,
              jacobian = jac,
              events = []
            })
          val () =
            case #status sol of
              Ivp.Completed => ()
            | st => PdeError.fail (PdeError.ConvergenceFailure, ctx ^ ": moving-mesh DAE ended with " ^ Ivp.statusName st)
          val ts = #ts sol
          val ys = #ys sol
          val nTimes = Vector.length ys
          val unpacked = Vector.tabulate (nTimes, fn k => unpack (Vector.sub (ys, k)))
          val uHist = Vector.map #1 unpacked
          val xHist = Vector.map #2 unpacked
          val (uFin, xFin, vFin) = Vector.sub (unpacked, nTimes - 1)
          val () = PdeInternal.checkStrictGrid (ctx ^ " final mesh", xFin, 4)
        in
          {
            method = methodName,
            t0 = t0,
            tEnd = #tEnd sol,
            numPde = npde,
            numOde = numOde,
            xs = xFin,
            ts = ts,
            uFinal = uFin,
            vFinal = vFin,
            xHistory = xHist,
            uHistory = uHist,
            evalAt = PdeInternal.interp1dVec (xFin, uFin),
            steps = #stepsAccepted (#stats sol)
          }
        end
    end
end
