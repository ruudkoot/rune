(* Standalone Rune-only example: Coupled spring-mass stiffness system solved
   via UnitTensor.solve & UnitTensor.symEigen (natural frequencies in Hz),
   and differentiable potential energy gradients F = -dU/dx (in N) and
   Hessian stiffnesses (in N/m) computed via UnitAutograd.gradTensor,
   hyperDiff2, and diffScalar.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure DifferentiablePhysicsTensorAdExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("differentiable_physics_tensor_ad failed: " ^ msg)

  fun approxRel (relTol : real, absTol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, relTol * Real.max (Real.abs a, Real.abs b))

  fun fmtFix (n : int, x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME n)) (~x)
    else Real.fmt (StringCvt.FIX (SOME n)) x

  fun fmtList (n : int, xs : real list) : string =
    "[" ^ String.concatWith ", " (List.map (fn x => fmtFix (n, x)) xs) ^ "]"

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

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
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun runExample (outOpt : string option) : unit =
    let
      val nPerM = Unit.divOp (SiUnits.newton, SiUnits.meter)

      (* 1. Coupled 3-mass / 4-spring system:
         k_wall1 = 200 N/m, k_12 = 150 N/m, k_23 = 150 N/m, k_wall2 = 200 N/m
         K = [[350, -150, 0], [-150, 300, -150], [0, -150, 350]] N/m *)
      val kUT = UnitTensor.make (
        Tensor.fromList TensorDtype.f64 ([3, 3], [
          350.0, ~150.0,   0.0,
         ~150.0,  300.0, ~150.0,
            0.0, ~150.0,  350.0
        ]),
        nPerM)
      val fUT = UnitTensor.make (
        Tensor.fromList TensorDtype.f64 ([3, 1], [15.0, ~5.0, 10.0]),
        SiUnits.newton)

      (* Equilibrium displacement x_eq = K^-1 F (in m, converted to mm) *)
      val xEqM = UnitTensor.solve (kUT, fUT)
      val xEqMm = UnitTensor.convert (xEqM, SiUnits.millimeter)
      val resid = UnitTensor.sub (UnitTensor.matmul (kUT, xEqM), fUT)
      val residNorm = UnitTensor.norm (Tensor.NormL2, resid)
      val () = need (Dimension.equal (UnitTensor.dimension xEqM, Dimension.length),
                     "solve displacement dimension != length")
      val () = need (Quantity.value residNorm < 1.0e~12,
                     "linear solve residual too large")

      (* Natural frequencies via symEigen on dynamical matrix D = K / m (m = 2 kg) *)
      val massScalar = UnitTensor.fromScalar (Quantity.make (2.0, SiUnits.kilogram))
      val dynMat = UnitTensor.divOp (kUT, massScalar)
      val {values = omegaSq, vectors = modeShapes} = UnitTensor.symEigen dynMat
      val omega = UnitTensor.sqrt omegaSq
      val freqInvS = UnitTensor.scale (1.0 / (2.0 * Math.pi), omega)
      val freqHz = UnitTensor.convertWith UnitConvert.ignoreKindsPolicy (freqInvS, SiUnits.hertz)
      val freqList = Tensor.toList (UnitTensor.values freqHz)
      val () = need (List.length freqList = 3 andalso List.all (fn f => f > 1.0 andalso f < 10.0) freqList,
                     "natural frequencies out of expected Hz range")
      val _ = modeShapes

      (* 2. Reverse-mode AD via UnitAutograd.gradTensor:
         U(x) = 0.5 * x^T K x - F^T x (in N*m, converted to J),
         grad U(x) = K x - F (in J/m = N), so F_restoring = -grad U(x) *)
      val halfUT = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([1, 1], [0.5]), Unit.dimensionless)
      fun potentialEnergy _ xVar =
        let
          val kVar = UnitAutograd.varConst kUT
          val fVar = UnitAutograd.varConst fUT
          val halfVar = UnitAutograd.varConst halfUT
          val kx = UnitAutograd.varMatmul (kVar, xVar)
          val quad = UnitAutograd.varMul (halfVar, UnitAutograd.varSum (UnitAutograd.varMul (xVar, kx)))
          val lin = UnitAutograd.varSum (UnitAutograd.varMul (fVar, xVar))
        in
          UnitAutograd.varSub (quad, lin)
        end

      val xProbe = UnitTensor.make (
        Tensor.fromList TensorDtype.f64 ([3, 1], [0.05, 0.02, ~0.01]),
        SiUnits.meter)
      val {loss = uProbe, grad = gradProbe} = UnitAutograd.gradTensor potentialEnergy xProbe
      val uProbeJ = Quantity.toWith UnitConvert.ignoreKindsPolicy (uProbe, SiUnits.joule)
      val forceRestoring = UnitTensor.neg gradProbe
      val forceExpected = UnitTensor.sub (fUT, UnitTensor.matmul (kUT, xProbe))
      val forceErr = UnitTensor.norm (Tensor.NormL2, UnitTensor.sub (forceRestoring, forceExpected))
      val () = need (Dimension.equal (UnitTensor.dimension gradProbe, Dimension.force),
                     "gradTensor force gradient dimension != force")
      val () = need (Quantity.value forceErr < 1.0e~12,
                     "AD restoring force != F - K*x")

      (* Verify stationarity grad U(x_eq) = 0 N *)
      val {loss = uEq, grad = gradEq} = UnitAutograd.gradTensor potentialEnergy xEqM
      val uEqJ = Quantity.toWith UnitConvert.ignoreKindsPolicy (uEq, SiUnits.joule)
      val gradEqNorm = UnitTensor.norm (Tensor.NormL2, gradEq)
      val () = need (Quantity.value gradEqNorm < 1.0e~11,
                     "equilibrium gradient non-zero")

      (* 3. Second-order hyper-dual derivatives via UnitAutograd.hyperDiff2 *)
      (* (a) Spring energy U(k, x) = 0.5 * k * x^2: dU/dx = k*x (N), d2U/(dk dx) = x (m) *)
      fun springEnergy (kH, xH) =
        let
          val one = UnitAutograd.hyperPow (kH, 0)
          val two = UnitAutograd.hyperAdd (one, one)
        in
          UnitAutograd.hyperDiv (UnitAutograd.hyperMul (kH, UnitAutograd.hyperPow (xH, 2)), two)
        end
      val hyperRes = UnitAutograd.hyperDiff2 springEnergy
        (Quantity.make (200.0, nPerM), Quantity.make (0.15, SiUnits.meter))
      val () = need (approxRel (1.0e~12, 0.0, Quantity.value (#value hyperRes), 2.25),
                     "hyperDiff2 spring energy mismatch")
      val () = need (approxRel (1.0e~12, 0.0, Quantity.value (#dfDy hyperRes), 30.0)
                     andalso Dimension.equal (Quantity.dimension (#dfDy hyperRes), Dimension.force),
                     "hyperDiff2 dU/dx mismatch")
      val () = need (approxRel (1.0e~12, 0.0, Quantity.value (#d2fDxDy hyperRes), 0.15)
                     andalso Dimension.equal (Quantity.dimension (#d2fDxDy hyperRes), Dimension.length),
                     "hyperDiff2 d2U/(dk dx) mismatch")

      (* (b) Hessian stiffness matrix entry K_12 = k_12 * d^2/dx1dx2 [(x1 - x2)^2 / 2] in N/m *)
      fun coupledShape (x1, x2) =
        let
          val one = UnitAutograd.hyperPow (x1, 0)
          val two = UnitAutograd.hyperAdd (one, one)
          val diff = UnitAutograd.hyperSub (x1, x2)
          val x1Sq = UnitAutograd.hyperPow (x1, 2)
          val x2Sq = UnitAutograd.hyperPow (x2, 2)
          val num = UnitAutograd.hyperAdd (UnitAutograd.hyperAdd (x1Sq, x2Sq),
            UnitAutograd.hyperPow (diff, 2))
        in
          UnitAutograd.hyperDiv (num, two)
        end
      val hess12Raw = #d2fDxDy (UnitAutograd.hyperDiff2 coupledShape
        (Quantity.make (0.05, SiUnits.meter), Quantity.make (0.02, SiUnits.meter)))
      val kBase = Quantity.make (150.0, nPerM)
      val k12Hess = Quantity.mul (kBase, hess12Raw)
      val () = need (approxRel (1.0e~12, 0.0, Quantity.value k12Hess, ~150.0)
                     andalso Dimension.sameExponents (Quantity.dimension k12Hess, Unit.dimension nPerM),
                     "Hessian K_12 stiffness != -150 N/m")

      (* Diagonal stiffness K_11 via diagonal hyperDiff2 on (x1, x1') -> 2 * kBase = 300 N/m *)
      fun diagShape (x1a, x1b) =
        let
          val prod = UnitAutograd.hyperMul (x1a, x1b)
        in
          prod
        end
      val diagRaw = #d2fDxDy (UnitAutograd.hyperDiff2 diagShape
        (Quantity.make (0.05, SiUnits.meter), Quantity.make (0.05, SiUnits.meter)))
      val k11Hess = Quantity.mul (Quantity.make (350.0, nPerM), diagRaw)
      val () = need (approxRel (1.0e~12, 0.0, Quantity.value k11Hess, 350.0),
                     "Hessian K_11 stiffness != 350 N/m")

      (* 4. Forward-mode AD diffScalar: modal oscillation x(t) = A * sin(omega_0 * t) *)
      val omega0 = Quantity.make (2.0 * Math.pi * List.nth (freqList, 0), Unit.inv SiUnits.second)
      val amp = Quantity.make (0.02, SiUnits.meter)
      fun modalTraj t =
        UnitAutograd.dualMul (UnitAutograd.dualConst amp,
          UnitAutograd.dualSin (UnitAutograd.dualMul (UnitAutograd.dualConst omega0, t)))
      val {value = xT, deriv = vT} = UnitAutograd.diffScalar modalTraj (Quantity.make (0.04, SiUnits.second))
      val () = need (Dimension.equal (Quantity.dimension vT, Dimension.velocity),
                     "diffScalar velocity dimension != L/T")

      val report = String.concat [
        "=== Differentiable Physics (UnitTensor + UnitAutograd) Report ===\n\n",
        "1. Coupled 3-DOF Spring-Mass Equilibrium (UnitTensor.solve):\n",
        "   x_eq (m):          ", fmtList (6, Tensor.toList (UnitTensor.values xEqM)), "\n",
        "   x_eq (mm):         ", fmtList (3, Tensor.toList (UnitTensor.values xEqMm)), "\n",
        "   ||K x_eq - F||:    ", Real.fmt (StringCvt.SCI (SOME 3)) (Quantity.value residNorm), " N\n\n",
        "2. Modal Eigenanalysis (UnitTensor.symEigen, m = 2.0 kg):\n",
        "   Natural freqs (Hz):", fmtList (4, freqList), "\n\n",
        "3. Reverse-Mode AD Force Gradient (UnitAutograd.gradTensor):\n",
        "   U(x_probe):        ", fmtFix (6, Quantity.value uProbeJ), " J\n",
        "   F = -dU/dx (N):    ", fmtList (4, Tensor.toList (UnitTensor.values forceRestoring)), "\n",
        "   U(x_eq) (min):     ", fmtFix (6, Quantity.value uEqJ), " J\n",
        "   ||dU/dx(x_eq)||:   ", Real.fmt (StringCvt.SCI (SOME 3)) (Quantity.value gradEqNorm), " N\n\n",
        "4. Second-Order Hyper-Dual Stiffness (UnitAutograd.hyperDiff2):\n",
        "   U(200 N/m, 0.15 m):", fmtFix (4, Quantity.value (#value hyperRes)), " N*m, dU/dx = ",
                               fmtFix (2, Quantity.value (#dfDy hyperRes)), " N\n",
        "   Hessian K_11:      ", fmtFix (2, Quantity.value k11Hess), " ", Unit.symbol (Quantity.unit k11Hess), "\n",
        "   Hessian K_12:      ", fmtFix (2, Quantity.value k12Hess), " ", Unit.symbol (Quantity.unit k12Hess), "\n\n",
        "5. Forward-Mode Mode-1 Trajectory (UnitAutograd.diffScalar at t=0.04 s):\n",
        "   x(0.04 s) = ", fmtFix (5, Quantity.value xT), " m, dx/dt = ",
                        fmtFix (5, Quantity.value vT), " m/s\n"
      ]

      val outBytes =
        withOutputDir (outOpt, fn dir =>
          let
            val p = OS.Path.concat (dir, "differentiable_physics_report.txt")
            val () = writeText (p, report)
            val sz = Position.toInt (OS.FileSys.fileSize p)
            val () = need (sz > 0, "empty differentiable physics report")
          in sz end)
    in
      print "Differentiable Physics (UnitTensor + UnitAutograd) Example\n";
      print ("  x_eq_mm=" ^ fmtList (2, Tensor.toList (UnitTensor.values xEqMm)) ^
             " freqs_Hz=" ^ fmtList (3, freqList) ^ "\n");
      print ("  K_12_hess=" ^ fmtFix (1, Quantity.value k12Hess) ^
             " N/m report=" ^ Int.toString outBytes ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir => print ("  saved: " ^ dir ^ " (differentiable_physics_report.txt)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: differentiable_physics_tensor_ad [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = DifferentiablePhysicsTensorAdExample.main ()
