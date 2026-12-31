(* Standalone Rune-only example: Stiff Chemical Kinetics DAE & 1D
   Advection-Diffusion-Reaction Method of Lines (NAG D02 / D03):
     - Hairer-Wanner stiff Robertson chemical kinetics system integrated four
       ways: implicit index-1 mass-conservation DAE (Dae.BdfDassl) with
       consistent IC Newton projection (Dae.solveConsistentIC), singular
       mass-matrix DAE (Dae.solveMassMatrix with Dae.RadauIIA5), and stiff
       IVP comparison (Ivp.Bdf and Ivp.RadauIIA5)
     - Finite-difference parameter sensitivity analysis (dy/dk1, dy/dk3)
       verifying exact mass-conservation sensitivity sum(dy_i/dk) = 0 and
       forward vs central finite-difference consistency
     - 1D two-species conservative advection-diffusion-reaction PDE via
       Skeel-Berzins flux-form Method of Lines (Pde1dMol.solveFd) with
       zero-flux boundaries verifying exact total mass conservation, plus a
       manufactured advection-diffusion-reaction convergence check (N=21 vs 41)
     - Optional --out DIR (or --out=DIR) writes report.md and results.json. *)
structure ChemicalDaePdeExample =
struct
  val k1Nom = 0.04
  val k2Nom = 3.0e7
  val k3Nom = 1.0e4
  val tEndRob = 1000.0
  val tSens = 40.0

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("chemical_dae_pde failed: " ^ msg)

  fun rv (xs : real list) : RealVector.vector = RealVector.fromList xs

  fun fmtReal (prec : int) (x : real) : string =
    let
      val v = if Real.abs x < 1.0e~15 then 0.0 else x
      val s = Real.fmt (StringCvt.FIX (SOME prec)) v
    in
      String.translate (fn #"~" => "-" | c => str c) s
    end

  fun fmtSci (prec : int) (x : real) : string =
    let
      val s = Real.fmt (StringCvt.SCI (SOME prec)) x
    in
      String.translate (fn #"~" => "-" | c => str c) s
    end

  fun jsonReal (x : real) : Json.value =
    let
      val v = if Real.abs x < 1.0e~300 then 0.0 else x
      val s = Real.fmt (StringCvt.GEN (SOME 12)) v
    in
      Json.Number (String.translate (fn #"~" => "-" | c => str c) s)
    end

  fun jsonRealVec (v : RealVector.vector) : Json.value =
    Json.Array (List.tabulate (RealVector.length v, fn i => jsonReal (RealVector.sub (v, i))))

  fun maxAbsDiff3 (a : RealVector.vector, b : RealVector.vector) : real =
    let
      fun go (i, acc) =
        if i >= 3 then acc
        else
          let val d = Real.abs (RealVector.sub (a, i) - RealVector.sub (b, i))
          in go (i + 1, Real.max (acc, d)) end
    in
      go (0, 0.0)
    end

  fun sum3 (v : RealVector.vector) : real =
    RealVector.sub (v, 0) + RealVector.sub (v, 1) + RealVector.sub (v, 2)

  fun min3 (v : RealVector.vector) : real =
    Real.min (RealVector.sub (v, 0), Real.min (RealVector.sub (v, 1), RealVector.sub (v, 2)))

  (* ---- Robertson chemical kinetics problem builders ---- *)

  fun robertsonOdeRhs (k1 : real, k2 : real, k3 : real) (_ : real, y : RealVector.vector) : RealVector.vector =
    let
      val y1 = RealVector.sub (y, 0)
      val y2 = RealVector.sub (y, 1)
      val y3 = RealVector.sub (y, 2)
      val r1 = k1 * y1
      val r2 = k2 * y2 * y2
      val r3 = k3 * y2 * y3
    in
      rv [~r1 + r3, r1 - r2 - r3, r2]
    end

  fun robertsonOdeJac (k1 : real, k2 : real, k3 : real) (_ : real, y : RealVector.vector) : Tensor.f64 =
    let
      val y2 = RealVector.sub (y, 1)
      val y3 = RealVector.sub (y, 2)
    in
      Tensor.fromRealVector ([3, 3], rv [
        ~k1, k3 * y3, k3 * y2,
        k1, ~2.0 * k2 * y2 - k3 * y3, ~k3 * y2,
        0.0, 2.0 * k2 * y2, 0.0
      ])
    end

  (* Index-1 implicit DAE:
       F0 = y1' - (-k1*y1 + k3*y2*y3)
       F1 = y2' - (k1*y1 - k2*y2^2 - k3*y2*y3)
       F2 = y1 + y2 + y3 - 1.0 *)
  fun robertsonDaeResidual (k1 : real, k2 : real, k3 : real)
        (_ : real, y : RealVector.vector, yp : RealVector.vector) : RealVector.vector =
    let
      val y1 = RealVector.sub (y, 0)
      val y2 = RealVector.sub (y, 1)
      val y3 = RealVector.sub (y, 2)
      val yp1 = RealVector.sub (yp, 0)
      val yp2 = RealVector.sub (yp, 1)
      val r1 = k1 * y1
      val r2 = k2 * y2 * y2
      val r3 = k3 * y2 * y3
    in
      rv [
        yp1 - (~r1 + r3),
        yp2 - (r1 - r2 - r3),
        y1 + y2 + y3 - 1.0
      ]
    end

  (* Analytic DAE pencil G = dF/dy + cj * dF/dy' *)
  fun robertsonDaePencil (k1 : real, k2 : real, k3 : real)
        (_ : real, y : RealVector.vector, _ : RealVector.vector, cj : real) : Tensor.f64 =
    let
      val y2 = RealVector.sub (y, 1)
      val y3 = RealVector.sub (y, 2)
    in
      Tensor.fromRealVector ([3, 3], rv [
        cj + k1, ~k3 * y3, ~k3 * y2,
        ~k1, cj + 2.0 * k2 * y2 + k3 * y3, k3 * y2,
        1.0, 1.0, 1.0
      ])
    end

  (* Singular mass-matrix form M y' = f(t, y) with M = diag(1, 1, 0) *)
  fun robertsonMassRhs (k1 : real, k2 : real, k3 : real) (_ : real, y : RealVector.vector) : RealVector.vector =
    let
      val y1 = RealVector.sub (y, 0)
      val y2 = RealVector.sub (y, 1)
      val y3 = RealVector.sub (y, 2)
      val r1 = k1 * y1
      val r2 = k2 * y2 * y2
      val r3 = k3 * y2 * y3
    in
      rv [~r1 + r3, r1 - r2 - r3, y1 + y2 + y3 - 1.0]
    end

  fun robertsonMassJac (k1 : real, k2 : real, k3 : real) (_ : real, y : RealVector.vector) : Tensor.f64 =
    let
      val y2 = RealVector.sub (y, 1)
      val y3 = RealVector.sub (y, 2)
    in
      Tensor.fromRealVector ([3, 3], rv [
        ~k1, k3 * y3, k3 * y2,
        k1, ~2.0 * k2 * y2 - k3 * y3, ~k3 * y2,
        1.0, 1.0, 1.0
      ])
    end

  val varKindsRob : Dae.var_kind vector =
    Vector.fromList [Dae.Differential, Dae.Differential, Dae.Algebraic]

  val atolRob : RealVector.vector = rv [1.0e~10, 1.0e~14, 1.0e~10]

  fun solveRobertsonDae (k1 : real, k2 : real, k3 : real, t1 : real) : Dae.solution =
    let
      val opts : Dae.options = {
        method = Dae.BdfDassl,
        rtol = 1.0e~8,
        atol = 1.0e~10,
        atolVec = SOME atolRob,
        initialStep = SOME 1.0e~6,
        minStep = 1.0e~14,
        maxStep = NONE,
        maxOrder = SOME 5,
        excludeAlgebraic = false,
        computeConsistentIC = true,
        limits = NONE
      }
    in
      Dae.solve opts {
        residual = robertsonDaeResidual (k1, k2, k3),
        t0 = 0.0,
        t1 = t1,
        y0 = rv [1.0, 0.0, 0.0],
        yp0 = rv [~k1, k1, 0.0],
        varKinds = SOME varKindsRob,
        jacobian = Dae.DaeAnalyticDense (robertsonDaePencil (k1, k2, k3)),
        events = []
      }
    end

  (* ---- 1D grid & quadrature helpers ---- *)

  fun linspace (a : real, b : real, n : int) : RealVector.vector =
    RealVector.tabulate (n, fn i =>
      a + (b - a) * Real.fromInt i / Real.fromInt (n - 1))

  fun trapzSpecies (xs : RealVector.vector, us : RealVector.vector vector, comp : int) : real =
    let
      val n = RealVector.length xs
      fun go (i, acc) =
        if i >= n - 1 then acc
        else
          let
            val dx = RealVector.sub (xs, i + 1) - RealVector.sub (xs, i)
            val uL = RealVector.sub (Vector.sub (us, i), comp)
            val uR = RealVector.sub (Vector.sub (us, i + 1), comp)
          in
            go (i + 1, acc + 0.5 * dx * (uL + uR))
          end
    in
      go (0, 0.0)
    end

  (* ---- I/O & CLI helpers ---- *)

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir
               andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE) in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun runExample (outOpt : string option) : unit =
    let
      (* ================================================================== *)
      (* 1. Consistent Initial Condition Projection (Dae.solveConsistentIC) *)
      (* ================================================================== *)
      val icRes = Dae.solveConsistentIC {
        residual = robertsonDaeResidual (k1Nom, k2Nom, k3Nom),
        t0 = 0.0,
        y0 = rv [1.0, 0.0, 0.25], (* Deliberately inconsistent algebraic y3 *)
        yp0 = rv [0.0, 0.0, 0.0],
        varKinds = varKindsRob,
        jacobian = Dae.DaeAnalyticDense (robertsonDaePencil (k1Nom, k2Nom, k3Nom)),
        tol = 1.0e~12,
        limits = NONE
      }
      val () = need (#converged icRes andalso #residualNorm icRes < 1.0e~11,
                     "consistent IC projection failed to converge")
      val () = need (Real.abs (RealVector.sub (#y0 icRes, 2)) < 1.0e~11
                     andalso Real.abs (RealVector.sub (#yp0 icRes, 0) + k1Nom) < 1.0e~11
                     andalso Real.abs (RealVector.sub (#yp0 icRes, 1) - k1Nom) < 1.0e~11,
                     "projected consistent IC values incorrect")

      (* ================================================================== *)
      (* 2. Robertson Index-1 DAE vs Singular Mass-Matrix vs Stiff IVP      *)
      (* ================================================================== *)
      val daeBdfSol = solveRobertsonDae (k1Nom, k2Nom, k3Nom, tEndRob)
      val () = need (#status daeBdfSol = Ivp.Completed, "DAE BdfDassl did not complete")

      val massMat = Tensor.fromRealVector ([3, 3], rv [
        1.0, 0.0, 0.0,
        0.0, 1.0, 0.0,
        0.0, 0.0, 0.0
      ])
      val daeRadauOpts : Dae.options = {
        method = Dae.RadauIIA5,
        rtol = 1.0e~8,
        atol = 1.0e~10,
        atolVec = SOME atolRob,
        initialStep = SOME 1.0e~6,
        minStep = 1.0e~14,
        maxStep = NONE,
        maxOrder = NONE,
        excludeAlgebraic = false,
        computeConsistentIC = true,
        limits = NONE
      }
      val daeRadauSol = Dae.solveMassMatrix daeRadauOpts {
        mass = massMat,
        rhs = robertsonMassRhs (k1Nom, k2Nom, k3Nom),
        t0 = 0.0,
        t1 = tEndRob,
        y0 = rv [1.0, 0.0, 0.0],
        varKinds = SOME varKindsRob,
        jacobian = Ivp.AnalyticDense (robertsonMassJac (k1Nom, k2Nom, k3Nom)),
        events = []
      }
      val () = need (#status daeRadauSol = Ivp.Completed, "DAE RadauIIA5 mass-matrix did not complete")

      fun solveIvpMethod (m : Ivp.method) : Ivp.solution =
        Ivp.solve {
          method = m,
          rtol = 1.0e~8,
          atol = 1.0e~10,
          atolVec = SOME atolRob,
          initialStep = SOME 1.0e~6,
          minStep = 1.0e~14,
          maxStep = NONE,
          maxOrder = NONE,
          stiffCheck = false,
          limits = NONE
        } {
          rhs = robertsonOdeRhs (k1Nom, k2Nom, k3Nom),
          t0 = 0.0,
          t1 = tEndRob,
          y0 = rv [1.0, 0.0, 0.0],
          jacobian = Ivp.AnalyticDense (robertsonOdeJac (k1Nom, k2Nom, k3Nom)),
          mass = Ivp.MassIdentity,
          events = []
        }

      val ivpBdfSol = solveIvpMethod Ivp.Bdf
      val ivpRadauSol = solveIvpMethod Ivp.RadauIIA5
      val () = need (#status ivpBdfSol = Ivp.Completed andalso #status ivpRadauSol = Ivp.Completed,
                     "IVP stiff solvers did not complete")

      val checkpoints = [0.4, 4.0, 40.0, 400.0, tEndRob]
      val (maxMassErr, minConc, maxDaeVsRadau, maxDaeVsIvpBdf, maxDaeVsIvpRadau) =
        List.foldl (fn (t, (mErr, mMin, dRad, dIBdf, dIRad)) =>
          let
            val yB = #eval daeBdfSol t
            val yR = #eval daeRadauSol t
            val yIB = #eval ivpBdfSol t
            val yIR = #eval ivpRadauSol t
            val eMass = Real.max (Real.abs (sum3 yB - 1.0),
                         Real.max (Real.abs (sum3 yR - 1.0),
                          Real.max (Real.abs (sum3 yIB - 1.0),
                                    Real.abs (sum3 yIR - 1.0))))
            val lo = Real.min (min3 yB, Real.min (min3 yR, Real.min (min3 yIB, min3 yIR)))
          in
            (Real.max (mErr, eMass),
             Real.min (mMin, lo),
             Real.max (dRad, maxAbsDiff3 (yB, yR)),
             Real.max (dIBdf, maxAbsDiff3 (yB, yIB)),
             Real.max (dIRad, maxAbsDiff3 (yB, yIR)))
          end) (0.0, 1.0, 0.0, 0.0, 0.0) checkpoints

      val () = need (maxMassErr < 1.0e~9,
                     "Robertson mass conservation violated: " ^ fmtSci 3 maxMassErr)
      val () = need (minConc > 0.0,
                     "Robertson concentrations not strictly positive at t > 0: " ^ fmtSci 3 minConc)
      val () = need (maxDaeVsRadau < 5.0e~5
                     andalso maxDaeVsIvpBdf < 5.0e~5
                     andalso maxDaeVsIvpRadau < 5.0e~5,
                     "Robertson cross-solver discrepancy too large")

      val yEnd = #eval daeBdfSol tEndRob

      (* ================================================================== *)
      (* 3. Finite-Difference Parameter Sensitivity Check at t = 40.0       *)
      (* ================================================================== *)
      val yNomSens = #eval daeBdfSol tSens
      val eps1 = 1.0e~4 * k1Nom
      val yK1Plus = #eval (solveRobertsonDae (k1Nom + eps1, k2Nom, k3Nom, tSens)) tSens
      val yK1Minus = #eval (solveRobertsonDae (k1Nom - eps1, k2Nom, k3Nom, tSens)) tSens
      val sensK1Cent = RealVector.tabulate (3, fn i =>
        (RealVector.sub (yK1Plus, i) - RealVector.sub (yK1Minus, i)) / (2.0 * eps1))
      val sensK1Fwd = RealVector.tabulate (3, fn i =>
        (RealVector.sub (yK1Plus, i) - RealVector.sub (yNomSens, i)) / eps1)
      val sensK1Sum = Real.abs (sum3 sensK1Cent)
      val sensK1RelDiff =
        Real.abs (RealVector.sub (sensK1Cent, 0) - RealVector.sub (sensK1Fwd, 0))
        / Real.max (1.0e~12, Real.abs (RealVector.sub (sensK1Cent, 0)))

      val eps3 = 1.0e~4 * k3Nom
      val yK3Plus = #eval (solveRobertsonDae (k1Nom, k2Nom, k3Nom + eps3, tSens)) tSens
      val yK3Minus = #eval (solveRobertsonDae (k1Nom, k2Nom, k3Nom - eps3, tSens)) tSens
      val sensK3Cent = RealVector.tabulate (3, fn i =>
        (RealVector.sub (yK3Plus, i) - RealVector.sub (yK3Minus, i)) / (2.0 * eps3))
      val sensK3Sum = Real.abs (sum3 sensK3Cent)

      val () = need (sensK1Sum < 1.0e~6 andalso sensK3Sum < 1.0e~9,
                     "mass conservation sensitivity sum(dy/dk) != 0")
      val () = need (sensK1RelDiff < 5.0e~3,
                     "forward vs central sensitivity mismatch: " ^ fmtSci 3 sensK1RelDiff)
      val () = need (RealVector.sub (sensK1Cent, 0) < 0.0
                     andalso RealVector.sub (sensK1Cent, 2) > 0.0,
                     "sensitivity signs violate kinetic monotonicity")

      (* ================================================================== *)
      (* 4. 1D Advection-Diffusion-Reaction MOL (Pde1dMol.solveFd)          *)
      (* ================================================================== *)
      (* 4a. Conservative two-species reversible reactor with zero-flux BCs:
             u0_t + v u0_x = D u0_xx - kf u0 + kb u1
             u1_t + v u1_x = D u1_xx + kf u0 - kb u1 *)
      val diffD = 0.05
      val velV = 0.20
      val kf = 2.0
      val kb = 1.0
      val xsReact = linspace (0.0, 1.0, 41)
      fun u0React (x : real) : RealVector.vector =
        let
          val d = (x - 0.35) / 0.12
          val pulse = 0.15 + 0.85 * Math.exp (~0.5 * d * d)
        in
          rv [pulse, 0.05]
        end

      val reactPde : Pde1dMol.flux_pde = {
        numPde = 2,
        geometry = Pde1dMol.Cartesian,
        pMatrix = NONE,
        flux = fn {u, ux, ...} =>
          rv [diffD * RealVector.sub (ux, 0) - velV * RealVector.sub (u, 0),
              diffD * RealVector.sub (ux, 1) - velV * RealVector.sub (u, 1)],
        source = fn {u, ...} =>
          let
            val a = RealVector.sub (u, 0)
            val b = RealVector.sub (u, 1)
            val rate = kf * a - kb * b
          in
            rv [rate, ~rate]
          end,
        leftBc = Pde1dMol.Flux (fn _ => rv [0.0, 0.0]),
        rightBc = Pde1dMol.Flux (fn _ => rv [0.0, 0.0]),
        coupledOde = NONE
      }
      val reactOpts : Pde1dMol.fd_options = {
        rtol = 1.0e~7,
        atol = 1.0e~9,
        initialStep = NONE,
        maxStep = NONE,
        limits = NONE
      }
      val reactSol = Pde1dMol.solveFd reactOpts {
        pde = reactPde,
        xs = xsReact,
        t0 = 0.0,
        t1 = 0.30,
        u0 = u0React
      }
      val u0Grid = Vector.tabulate (RealVector.length xsReact, fn i => u0React (RealVector.sub (xsReact, i)))
      val massA0 = trapzSpecies (xsReact, u0Grid, 0)
      val massB0 = trapzSpecies (xsReact, u0Grid, 1)
      val massTotal0 = massA0 + massB0
      val massA1 = trapzSpecies (#xs reactSol, #uFinal reactSol, 0)
      val massB1 = trapzSpecies (#xs reactSol, #uFinal reactSol, 1)
      val massTotal1 = massA1 + massB1
      val pdeMassErr = Real.abs (massTotal1 - massTotal0)
      val minPdeConc =
        Vector.foldl (fn (u, acc) =>
          Real.min (acc, Real.min (RealVector.sub (u, 0), RealVector.sub (u, 1))))
          1.0 (#uFinal reactSol)

      val () = need (pdeMassErr < 1.0e~5,
                     "1D MOL total mass conservation failed: " ^ fmtSci 3 pdeMassErr)
      val () = need (minPdeConc > 0.0,
                     "1D MOL species concentration became non-positive")
      val () = need (massB1 > massB0 andalso massA1 < massA0,
                     "1D MOL reversible reaction did not convert A -> B")

      (* 4b. Manufactured advection-diffusion-reaction spatial convergence check:
             Exact u(x, t) = exp(-t) * sin(pi * x) on [0, 1] x [0, 0.25]
             u_t + v u_x - D u_xx + lam u = f(x, t)
             where f = (-1 + D*pi^2 + lam) * exp(-t) * sin(pi*x)
                       + v * pi * exp(-t) * cos(pi*x) *)
      val convD = 0.08
      val convV = 0.35
      val convLam = 0.50
      val tConv = 0.25
      fun exactConv (x : real, t : real) : real =
        Math.exp (~t) * Math.sin (Math.pi * x)

      fun solveManufactured (nPts : int) : real =
        let
          val xs = linspace (0.0, 1.0, nPts)
          val pde : Pde1dMol.flux_pde = {
            numPde = 1,
            geometry = Pde1dMol.Cartesian,
            pMatrix = NONE,
            flux = fn {u, ux, ...} =>
              rv [convD * RealVector.sub (ux, 0) - convV * RealVector.sub (u, 0)],
            source = fn {x, t, u, ...} =>
              let
                val et = Math.exp (~t)
                val forcing =
                  (~1.0 + convD * Math.pi * Math.pi + convLam) * et * Math.sin (Math.pi * x)
                  + convV * Math.pi * et * Math.cos (Math.pi * x)
              in
                rv [convLam * RealVector.sub (u, 0) - forcing]
              end,
            leftBc = Pde1dMol.Dirichlet (fn _ => rv [0.0]),
            rightBc = Pde1dMol.Dirichlet (fn _ => rv [0.0]),
            coupledOde = NONE
          }
          val sol = Pde1dMol.solveFd reactOpts {
            pde = pde,
            xs = xs,
            t0 = 0.0,
            t1 = tConv,
            u0 = fn x => rv [exactConv (x, 0.0)]
          }
          fun maxErr (i, acc) =
            if i >= nPts then acc
            else
              let
                val xi = RealVector.sub (xs, i)
                val uh = RealVector.sub (Vector.sub (#uFinal sol, i), 0)
                val ue = exactConv (xi, tConv)
              in
                maxErr (i + 1, Real.max (acc, Real.abs (uh - ue)))
              end
        in
          maxErr (0, 0.0)
        end

      val errCoarse = solveManufactured 21
      val errFine = solveManufactured 41
      val convRatio = errCoarse / Real.max (1.0e~15, errFine)
      val convOrder = Math.ln convRatio / Math.ln 2.0
      val () = need (errFine < 5.0e~3 andalso convRatio > 3.5,
                     "1D MOL spatial convergence order too low: ratio=" ^ fmtReal 3 convRatio)

      (* ================================================================== *)
      (* 5. JSON & Markdown Report Export                                   *)
      (* ================================================================== *)
      val reportJson = Json.Object [
        ("example", Json.String "chemical_dae_pde"),
        ("consistentIC", Json.Object [
          ("converged", Json.Bool (#converged icRes)),
          ("iterations", Json.int (#iterations icRes)),
          ("residualNorm", jsonReal (#residualNorm icRes)),
          ("y0", jsonRealVec (#y0 icRes)),
          ("yp0", jsonRealVec (#yp0 icRes))
        ]),
        ("robertson", Json.Object [
          ("tEnd", jsonReal tEndRob),
          ("yEnd", jsonRealVec yEnd),
          ("maxMassConservationError", jsonReal maxMassErr),
          ("minConcentration", jsonReal minConc),
          ("maxDiffDaeBdfVsDaeRadau", jsonReal maxDaeVsRadau),
          ("maxDiffDaeBdfVsIvpBdf", jsonReal maxDaeVsIvpBdf),
          ("maxDiffDaeBdfVsIvpRadau", jsonReal maxDaeVsIvpRadau),
          ("steps", Json.Object [
            ("daeBdfDassl", Json.int (#stepsAccepted (#stats daeBdfSol))),
            ("daeRadauIIA5", Json.int (#stepsAccepted (#stats daeRadauSol))),
            ("ivpBdf", Json.int (#stepsAccepted (#stats ivpBdfSol))),
            ("ivpRadauIIA5", Json.int (#stepsAccepted (#stats ivpRadauSol)))
          ])
        ]),
        ("sensitivity", Json.Object [
          ("t", jsonReal tSens),
          ("dyDk1Central", jsonRealVec sensK1Cent),
          ("dyDk1Forward", jsonRealVec sensK1Fwd),
          ("dyDk1MassSumAbs", jsonReal sensK1Sum),
          ("dyDk1FwdVsCentRelDiff", jsonReal sensK1RelDiff),
          ("dyDk3Central", jsonRealVec sensK3Cent),
          ("dyDk3MassSumAbs", jsonReal sensK3Sum)
        ]),
        ("pde1dMol", Json.Object [
          ("reactorInitialMass", jsonReal massTotal0),
          ("reactorFinalMass", jsonReal massTotal1),
          ("reactorMassError", jsonReal pdeMassErr),
          ("reactorFinalMassA", jsonReal massA1),
          ("reactorFinalMassB", jsonReal massB1),
          ("reactorSteps", Json.int (#steps reactSol)),
          ("convergenceErrN21", jsonReal errCoarse),
          ("convergenceErrN41", jsonReal errFine),
          ("convergenceRatio", jsonReal convRatio),
          ("empiricalOrder", jsonReal convOrder)
        ])
      ]
      val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
      val _ = Json.decode jsonText

      val mdText = String.concat [
        "# Stiff Chemical Kinetics DAE & 1D Advection-Diffusion-Reaction MOL\n\n",
        "## 1. Consistent Initial-Condition Projection (`Dae.solveConsistentIC`)\n",
        "- Converged in ", Int.toString (#iterations icRes), " Newton iterations, residual = ",
        fmtSci 3 (#residualNorm icRes), "\n",
        "- Projected y0 = [", fmtReal 6 (RealVector.sub (#y0 icRes, 0)), ", ",
        fmtReal 6 (RealVector.sub (#y0 icRes, 1)), ", ",
        fmtReal 6 (RealVector.sub (#y0 icRes, 2)), "]\n\n",
        "## 2. Stiff Robertson DAE vs IVP Comparison (t in [0, ", fmtReal 1 tEndRob, "])\n",
        "- Final state y(1000) = [", fmtSci 6 (RealVector.sub (yEnd, 0)), ", ",
        fmtSci 6 (RealVector.sub (yEnd, 1)), ", ",
        fmtSci 6 (RealVector.sub (yEnd, 2)), "]\n",
        "- Max mass conservation error |y1+y2+y3-1| = ", fmtSci 3 maxMassErr, " (< 1e-9)\n",
        "- Min positive concentration at checkpoints = ", fmtSci 3 minConc, "\n",
        "- Max cross-solver diff: DAE-Radau=", fmtSci 3 maxDaeVsRadau,
        ", IVP-BDF=", fmtSci 3 maxDaeVsIvpBdf,
        ", IVP-Radau=", fmtSci 3 maxDaeVsIvpRadau, "\n",
        "- Accepted steps: DAE-BDF=", Int.toString (#stepsAccepted (#stats daeBdfSol)),
        ", DAE-Radau=", Int.toString (#stepsAccepted (#stats daeRadauSol)),
        ", IVP-BDF=", Int.toString (#stepsAccepted (#stats ivpBdfSol)),
        ", IVP-Radau=", Int.toString (#stepsAccepted (#stats ivpRadauSol)), "\n\n",
        "## 3. Finite-Difference Parameter Sensitivity (t = ", fmtReal 1 tSens, ")\n",
        "- dy/dk1 (central) = [", fmtSci 5 (RealVector.sub (sensK1Cent, 0)), ", ",
        fmtSci 5 (RealVector.sub (sensK1Cent, 1)), ", ",
        fmtSci 5 (RealVector.sub (sensK1Cent, 2)), "], |sum| = ", fmtSci 3 sensK1Sum, "\n",
        "- Forward vs central relative diff (dy1/dk1) = ", fmtSci 3 sensK1RelDiff, "\n",
        "- dy/dk3 (central) = [", fmtSci 5 (RealVector.sub (sensK3Cent, 0)), ", ",
        fmtSci 5 (RealVector.sub (sensK3Cent, 1)), ", ",
        fmtSci 5 (RealVector.sub (sensK3Cent, 2)), "], |sum| = ", fmtSci 3 sensK3Sum, "\n\n",
        "## 4. 1D Advection-Diffusion-Reaction MOL (`Pde1dMol.solveFd`)\n",
        "- Two-species reversible reactor (N=41, zero-flux): mass0=", fmtReal 6 massTotal0,
        ", mass1=", fmtReal 6 massTotal1, ", |dmass|=", fmtSci 3 pdeMassErr,
        " (A: ", fmtReal 4 massA0, " -> ", fmtReal 4 massA1,
        ", B: ", fmtReal 4 massB0, " -> ", fmtReal 4 massB1, ")\n",
        "- Manufactured advection-diffusion-reaction convergence: err(N=21)=",
        fmtSci 3 errCoarse, ", err(N=41)=", fmtSci 3 errFine,
        ", ratio=", fmtReal 2 convRatio, " (order=", fmtReal 2 convOrder, ")\n"
      ]

      val (jsonSz, mdSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pJson = OS.Path.concat (dir, "results.json")
            val pMd = OS.Path.concat (dir, "report.md")
            val () = writeText (pJson, jsonText)
            val () = writeText (pMd, mdText)
            val s1 = Position.toInt (OS.FileSys.fileSize pJson)
            val s2 = Position.toInt (OS.FileSys.fileSize pMd)
            val () = need (s1 = String.size jsonText andalso s2 = String.size mdText,
                           "output artifact size mismatch")
          in
            (s1, s2)
          end)
    in
      print "=== Chemical Kinetics DAE & 1D Advection-Diffusion-Reaction MOL ===\n";
      print ("  Consistent IC:  iters=" ^ Int.toString (#iterations icRes)
             ^ " resid=" ^ fmtSci 2 (#residualNorm icRes) ^ "\n");
      print ("  Robertson DAE:  y(1000)=[" ^ fmtReal 5 (RealVector.sub (yEnd, 0))
             ^ ", " ^ fmtSci 3 (RealVector.sub (yEnd, 1))
             ^ ", " ^ fmtReal 5 (RealVector.sub (yEnd, 2)) ^ "]"
             ^ " |sum-1|=" ^ fmtSci 2 maxMassErr ^ "\n");
      print ("  Cross-solver:   DAE-BDF(" ^ Int.toString (#stepsAccepted (#stats daeBdfSol))
             ^ ") vs DAE-Radau(" ^ Int.toString (#stepsAccepted (#stats daeRadauSol))
             ^ ")=" ^ fmtSci 2 maxDaeVsRadau
             ^ " IVP-BDF=" ^ fmtSci 2 maxDaeVsIvpBdf
             ^ " IVP-Radau=" ^ fmtSci 2 maxDaeVsIvpRadau ^ "\n");
      print ("  Sensitivity:    dy1/dk1=" ^ fmtReal 4 (RealVector.sub (sensK1Cent, 0))
             ^ " |sum(dy/dk1)|=" ^ fmtSci 2 sensK1Sum
             ^ " fwdVsCent=" ^ fmtSci 2 sensK1RelDiff ^ "\n");
      print ("  1D MOL Reactor: mass0=" ^ fmtReal 5 massTotal0
             ^ " mass1=" ^ fmtReal 5 massTotal1
             ^ " |dmass|=" ^ fmtSci 2 pdeMassErr
             ^ " convOrder=" ^ fmtReal 2 convOrder ^ "\n");
      print ("  Artifacts:      results.json=" ^ Int.toString jsonSz
             ^ "B report.md=" ^ Int.toString mdSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir => print ("  Saved:          " ^ dir ^ " (results.json, report.md)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: chemical_dae_pde [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = ChemicalDaePdeExample.main ()
