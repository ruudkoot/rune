(* libraries: test/unit random rational tensor sparse *)
(* Black-box acceptance tests for SparsePrecond (all preconditioner specs,
   classical & smoothed-aggregation AMG, V/W/F cycles, mesh-independence on
   2D Poisson) and all 14 SparseKrylov solvers across F64, F32, C128, C64. *)
structure SparsePrecondKrylovTests =
struct
  structure E = SparseError
  structure D = TensorDtype
  structure T = Tensor
  structure B = Blas
  structure L = Lapack
  structure SM = SparseMat
  structure LO = LinearOp
  structure SP = SparsePrecond
  structure SK = SparseKrylov

  val check = Expect.that

  fun expectSparseErr (label : string, expected : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn E.Error {code, ...} => code = expected | _ => false,
      f)

  fun relResidF64 (a : SM.f64, x : T.f64, b : T.f64) : real =
    let
      val r = T.map2 D.f64 op - (SM.matVec (a, x), b)
      val rN = B.nrm2 r
      val bN = B.nrm2 b
    in
      if Real.== (bN, 0.0) then rN else rN / bN
    end

  fun relResidC128 (a : SM.c128, x : T.c128, b : T.c128) : real =
    let
      val r = T.map2 D.c128 (fn (u, v) => {re = #re u - #re v, im = #im u - #im v}) (SM.matVec (a, x), b)
      val rN = B.nrm2 r
      val bN = B.nrm2 b
    in
      if Real.== (bN, 0.0) then rN else rN / bN
    end

  (* 2D 5-point Dirichlet Poisson grid of size g x g (n = g*g) *)
  fun makePoisson2D (g : int) : SM.f64 =
    let
      val n = g * g
      fun idx (r, c) = r * g + c
      val entries = ref ([] : (int * int * real) list)
      fun add (i, j, v) = entries := (i, j, v) :: !entries
      fun lpR r =
        if r >= g then ()
        else
          let
            fun lpC c =
              if c >= g then ()
              else
                let
                  val u = idx (r, c)
                  val () = add (u, u, 4.0)
                  val () = if r + 1 < g then (add (u, idx (r + 1, c), ~1.0); add (idx (r + 1, c), u, ~1.0)) else ()
                  val () = if c + 1 < g then (add (u, idx (r, c + 1), ~1.0); add (idx (r, c + 1), u, ~1.0)) else ()
                in
                  lpC (c + 1)
                end
          in
            lpC 0; lpR (r + 1)
          end
    in
      lpR 0;
      SM.fromTriplets D.f64 {rows = n, cols = n, entries = !entries}
    end

  fun makeHpdC128 (n : int) : SM.c128 =
    let
      val entries = ref ([] : (int * int * D.complex128) list)
      fun lp i =
        if i >= n then ()
        else
          (entries := (i, i, {re = 4.5, im = 0.0}) :: !entries;
           if i + 1 < n then
             entries := (i, i + 1, {re = ~0.5, im = 0.75}) :: (i + 1, i, {re = ~0.5, im = ~0.75}) :: !entries
           else ();
           lp (i + 1))
    in
      lp 0;
      SM.fromTriplets D.c128 {rows = n, cols = n, entries = !entries}
    end

  fun makeIndefSym (n : int) : SM.f64 =
    let
      val entries = ref ([] : (int * int * real) list)
      fun lp i =
        if i >= n then ()
        else
          let
            val d = if i < n div 2 then ~3.5 else 4.0
          in
            entries := (i, i, d) :: !entries;
            if i + 1 < n then
              entries := (i, i + 1, 1.0) :: (i + 1, i, 1.0) :: !entries
            else ();
            lp (i + 1)
          end
    in
      lp 0;
      SM.fromTriplets D.f64 {rows = n, cols = n, entries = !entries}
    end

  fun makeUnsymConvDiff (n : int) : SM.f64 =
    let
      val entries = ref ([] : (int * int * real) list)
      fun lp i =
        if i >= n then ()
        else
          (entries := (i, i, 5.0) :: !entries;
           if i + 1 < n then
             entries := (i, i + 1, ~0.8) :: (i + 1, i, ~2.2) :: !entries
           else ();
           if i + 3 < n then
             entries := (i, i + 3, 0.3) :: !entries
           else ();
           lp (i + 1))
    in
      lp 0;
      SM.fromTriplets D.f64 {rows = n, cols = n, entries = !entries}
    end

  fun testAllPreconditionerSpecs () =
    let
      val aSpd = makePoisson2D 6 (* 36 x 36 *)
      val b36 = #1 (Tensor.randUniform {low = ~1.0, high = 1.0} [36] (Random.fromSeed 0w42))
      val opSpd = LO.fromSparse aSpd
      val cgOpts = {
        rtol = 1.0e~9, atol = 0.0, maxIter = 200,
        restart = 30, outerK = 3, s = 4, ell = 2,
        damp = 0.0, btol = 1.0e~8, conlim = 1.0e8,
        precondSide = SK.Left, callback = NONE
      }
      val baseRes = SK.cg cgOpts {a = opSpd, b = b36, x0 = NONE, precond = NONE}

      val symSpecs = [
        ("PrecondNone", SP.PrecondNone),
        ("PrecondJacobi", SP.PrecondJacobi),
        ("PrecondBlockJacobi(4)", SP.PrecondBlockJacobi 4),
        ("PrecondSsor(1.2)", SP.PrecondSsor 1.2),
        ("PrecondIc0", SP.PrecondIc0),
        ("PrecondMic", SP.PrecondMic {diagShift = 0.0}),
        ("PrecondIct", SP.PrecondIct {dropTol = 1.0e~3, fillFactor = 4.0, diagShift = 0.0}),
        ("PrecondChebyshev(4)", SP.PrecondChebyshev {degree = 4, eigMin = NONE, eigMax = NONE}),
        ("PrecondAmg-SA-V", SP.PrecondAmg SP.defaultAmgOptions),
        ("PrecondAmg-Classical-V", SP.PrecondAmg {
          method = SP.AmgClassical, cycle = SP.VCycle, theta = 0.25, omega = 1.0,
          smoother = SP.SmoothGaussSeidel, preSmooth = 1, postSmooth = 1,
          maxLevels = 10, coarseSize = 8
        }),
        ("PrecondAmg-SA-W-Ssor", SP.PrecondAmg {
          method = SP.AmgSmoothedAggregation, cycle = SP.WCycle, theta = 0.25, omega = 4.0 / 3.0,
          smoother = SP.SmoothSsor 1.1, preSmooth = 1, postSmooth = 1,
          maxLevels = 10, coarseSize = 8
        }),
        ("PrecondAmg-SA-F-Cheb", SP.PrecondAmg {
          method = SP.AmgSmoothedAggregation, cycle = SP.FCycle, theta = 0.25, omega = 4.0 / 3.0,
          smoother = SP.SmoothChebyshev 2, preSmooth = 1, postSmooth = 1,
          maxLevels = 10, coarseSize = 8
        })
      ]

      val aUnsym = makeUnsymConvDiff 24
      val b24 = #1 (Tensor.randUniform {low = ~1.0, high = 1.0} [24] (Random.fromSeed 0w99))
      val opUnsym = LO.fromSparse aUnsym
      val gmresOpts = {
        rtol = 1.0e~9, atol = 0.0, maxIter = 200,
        restart = 20, outerK = 3, s = 4, ell = 2,
        damp = 0.0, btol = 1.0e~8, conlim = 1.0e8,
        precondSide = SK.Left, callback = NONE
      }
      val unsymSpecs = [
        ("PrecondSor(1.1)", SP.PrecondSor 1.1),
        ("PrecondIlu0", SP.PrecondIlu0),
        ("PrecondIluk(1)", SP.PrecondIluk {level = 1}),
        ("PrecondIlut", SP.PrecondIlut {dropTol = 1.0e~3, fillFactor = 4.0}),
        ("PrecondIlutp", SP.PrecondIlutp {dropTol = 1.0e~3, fillFactor = 4.0, pivTol = 0.1}),
        ("PrecondSpai", SP.PrecondSpai {maxFill = 8, eps = 1.0e~3})
      ]

      val amgH = SP.setupAmg {
        method = SP.AmgSmoothedAggregation, cycle = SP.VCycle,
        theta = 0.25, omega = 4.0 / 3.0, smoother = SP.SmoothJacobi,
        preSmooth = 1, postSmooth = 1, maxLevels = 10, coarseSize = 8
      } aSpd
      val lvlSizes = SP.amgLevelSizes amgH
      val amgOneStep = SP.amgSolve (amgH, b36)
      val amgOpStep = LO.matvec (SP.amgAsLinearOp amgH, b36)
      val chebExplicit = SP.buildChebyshev {degree = 4, eigMin = SOME 0.1, eigMax = SOME 8.0} opSpd
      val chebRes = SK.cg cgOpts {a = opSpd, b = b36, x0 = NONE, precond = SOME chebExplicit}
    in
      check ("unpreconditioned CG baseline converges", #converged baseRes);
      List.app (fn (label, spec) =>
        Expect.check (label ^ " PCG converges", fn () =>
          let
            val pc = SP.build spec aSpd
            val res = SK.cg cgOpts {a = opSpd, b = b36, x0 = NONE, precond = SOME pc}
          in
            #converged res andalso relResidF64 (aSpd, #solution res, b36) < 1.0e~8
          end)) symSpecs;
      List.app (fn (label, spec) =>
        Expect.check (label ^ " GMRES converges", fn () =>
          let
            val pc = SP.build spec aUnsym
            val res = SK.gmres gmresOpts {a = opUnsym, b = b24, x0 = NONE, precond = SOME pc}
          in
            #converged res andalso relResidF64 (aUnsym, #solution res, b24) < 1.0e~8
          end)) unsymSpecs;
      check ("AMG hierarchy inspection & amgSolve == amgAsLinearOp",
        SP.amgLevels amgH >= 2
        andalso SP.gridComplexity amgH >= 1.0
        andalso SP.operatorComplexity amgH >= 1.0
        andalso List.length lvlSizes = SP.amgLevels amgH
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (amgOneStep, amgOpStep));
      check ("buildChebyshev explicit bounds converges",
        #converged chebRes andalso relResidF64 (aSpd, #solution chebRes, b36) < 1.0e~8)
    end

  fun testAmgMeshIndependence () =
    let
      val grids = [8, 16, 24] (* n = 64, 256, 576 *)
      val cgOpts = {
        rtol = 1.0e~8, atol = 0.0, maxIter = 50,
        restart = 30, outerK = 3, s = 4, ell = 2,
        damp = 0.0, btol = 1.0e~8, conlim = 1.0e8,
        precondSide = SK.Left, callback = NONE
      }
      val saOpts = {
        method = SP.AmgSmoothedAggregation, cycle = SP.VCycle,
        theta = 0.25, omega = 4.0 / 3.0, smoother = SP.SmoothSsor 1.0,
        preSmooth = 1, postSmooth = 1, maxLevels = 12, coarseSize = 12
      }
      val clOpts = {
        method = SP.AmgClassical, cycle = SP.VCycle,
        theta = 0.25, omega = 1.0, smoother = SP.SmoothGaussSeidel,
        preSmooth = 1, postSmooth = 1, maxLevels = 12, coarseSize = 12
      }
      fun runGrid amgOpts g =
        let
          val a = makePoisson2D g
          val n = g * g
          val b = #1 (Tensor.randUniform {low = ~1.0, high = 1.0} [n] (Random.fromSeed (Word64.fromInt g)))
          val pc = SP.build (SP.PrecondAmg amgOpts) a
          val res = SK.cg cgOpts {a = LO.fromSparse a, b = b, x0 = NONE, precond = SOME pc}
        in
          (#converged res, #iterations res, relResidF64 (a, #solution res, b))
        end
      val saResults = List.map (runGrid saOpts) grids
      val clResults = List.map (runGrid clOpts) grids
    in
      check ("Smoothed-Aggregation AMG CG mesh-independent convergence on n=64,256,576",
        List.all (fn (conv, iters, rr) => conv andalso iters <= 25 andalso rr < 1.0e~7) saResults);
      check ("Classical Ruge-Stuben AMG CG mesh-independent convergence on n=64,256,576",
        List.all (fn (conv, iters, rr) => conv andalso iters <= 25 andalso rr < 1.0e~7) clResults)
    end

  fun testAll14KrylovSolvers () =
    let
      val opts = {
        rtol = 1.0e~9, atol = 0.0, maxIter = 400,
        restart = 20, outerK = 3, s = 4, ell = 2,
        damp = 0.0, btol = 1.0e~9, conlim = 1.0e8,
        precondSide = SK.Left, callback = NONE
      }
      val optsRight = {
        rtol = 1.0e~9, atol = 0.0, maxIter = 400,
        restart = 20, outerK = 3, s = 4, ell = 2,
        damp = 0.0, btol = 1.0e~9, conlim = 1.0e8,
        precondSide = SK.Right, callback = NONE
      }

      val aSpd = makePoisson2D 5 (* 25x25 *)
      val b25 = #1 (Tensor.randUniform {low = ~1.0, high = 1.0} [25] (Random.fromSeed 0w11))
      val pcSpd = SP.build SP.PrecondIc0 aSpd

      val aIndef = makeIndefSym 20
      val b20 = #1 (Tensor.randUniform {low = ~1.0, high = 1.0} [20] (Random.fromSeed 0w22))
      val pcIndef = LO.fromDiag (T.tabulate D.f64 ([20], fn [i] =>
        if i < 10 then 1.0 / 3.5 else 1.0 / 4.0 | _ => 1.0))

      val aUnsym = makeUnsymConvDiff 24
      val b24 = #1 (Tensor.randUniform {low = ~1.0, high = 1.0} [24] (Random.fromSeed 0w33))
      val pcUnsym = SP.build SP.PrecondIlu0 aUnsym

      val cbCount = ref 0
      val optsCb = {
        rtol = 1.0e~9, atol = 0.0, maxIter = 400,
        restart = 20, outerK = 3, s = 4, ell = 2,
        damp = 0.0, btol = 1.0e~9, conlim = 1.0e8,
        precondSide = SK.Split,
        callback = SOME (fn _ => cbCount := !cbCount + 1)
      }
      val resCg = SK.cg optsCb {a = LO.fromSparse aSpd, b = b25, x0 = NONE, precond = SOME pcSpd}
      val resCgWarm = SK.cg opts {
        a = LO.fromSparse aSpd, b = b25, x0 = SOME (#solution resCg), precond = SOME pcSpd
      }
      val resMinres = SK.minres opts {a = LO.fromSparse aIndef, b = b20, x0 = NONE, precond = SOME pcIndef}
      val resMinresNoPc = SK.minres opts {a = LO.fromSparse aIndef, b = b20, x0 = NONE, precond = NONE}
      val resSymmlq = SK.symmlq opts {a = LO.fromSparse aIndef, b = b20, x0 = NONE, precond = SOME pcIndef}

      val nonsymSolvers = [
        ("gmres", SK.gmres),
        ("fgmres", SK.fgmres),
        ("lgmres", SK.lgmres),
        ("bicgstab", SK.bicgstab),
        ("bicgstabL", SK.bicgstabL),
        ("tfqmr", SK.tfqmr),
        ("qmr", SK.qmr),
        ("idrS", SK.idrS),
        ("cgs", SK.cgs)
      ]

      (* Rectangular least-squares + damped least-squares *)
      val aRect = SM.fromTriplets D.f64 {
        rows = 10, cols = 5,
        entries = [
          (0, 0, 2.0), (0, 2, 1.0),
          (1, 1, 3.0), (1, 4, ~1.0),
          (2, 0, ~1.0), (2, 2, 2.5),
          (3, 3, 4.0), (3, 1, 0.5),
          (4, 4, 3.0), (4, 0, 1.0),
          (5, 1, ~1.5), (5, 3, 2.0),
          (6, 2, 1.0), (6, 4, 1.5),
          (7, 0, 0.5), (7, 3, ~1.0),
          (8, 1, 1.0), (8, 2, ~0.5),
          (9, 3, 0.5), (9, 4, 2.0)
        ]
      }
      val bRect = T.fromList D.f64 ([10], [1.0, 2.0, ~1.0, 3.0, 0.5, ~2.0, 1.5, 0.0, 2.5, ~0.5])
      val {solution = refLstsq, ...} = L.lstsq {rcond = NONE} (SM.toTensor aRect, bRect)
      val resLsqr = SK.lsqr opts {a = LO.fromSparse aRect, b = bRect, x0 = NONE, precond = NONE}
      val resLsmr = SK.lsmr opts {a = LO.fromSparse aRect, b = bRect, x0 = NONE, precond = NONE}
      val statsLsqr = SK.lsqrWithStats opts {a = LO.fromSparse aRect, b = bRect, x0 = NONE, precond = NONE}

      (* Damped normal equations (A^T A + damp^2 I) x = A^T b *)
      val dampVal = 0.75
      val optsDamp = {
        rtol = 1.0e~10, atol = 0.0, maxIter = 400,
        restart = 20, outerK = 3, s = 4, ell = 2,
        damp = dampVal, btol = 1.0e~10, conlim = 1.0e10,
        precondSide = SK.Left, callback = NONE
      }
      val resLsqrDamp = SK.lsqr optsDamp {a = LO.fromSparse aRect, b = bRect, x0 = NONE, precond = NONE}
      val resLsmrDamp = SK.lsmr optsDamp {a = LO.fromSparse aRect, b = bRect, x0 = NONE, precond = NONE}
      val dA = SM.toTensor aRect
      val normalMat = T.map2 D.f64 op + (
        B.matmul (T.transpose dA, dA),
        T.map D.f64 (fn v => dampVal * dampVal * v) (T.identity D.f64 5))
      val normalRhs = B.gemv {trans = B.Trans, alpha = 1.0, a = dA, x = bRect, beta = 0.0, y = NONE}
      val refDamp = L.solve (normalMat, normalRhs)

      (* Complex C128 *)
      val cHpd = makeHpdC128 12
      val bc12 = T.tabulate D.c128 ([12], fn [i] =>
        {re = Real.fromInt (i + 1) * 0.25, im = Real.fromInt ((i mod 3) - 1) * 0.5} | _ => {re = 0.0, im = 0.0})
      val pcC128 = SP.build SP.PrecondJacobi cHpd
      val resC128Cg = SK.cg opts {a = LO.fromSparse cHpd, b = bc12, x0 = NONE, precond = SOME pcC128}
      val resC128Gmres = SK.gmres opts {a = LO.fromSparse cHpd, b = bc12, x0 = NONE, precond = SOME pcC128}
      val resC128Bicg = SK.bicgstab opts {a = LO.fromSparse cHpd, b = bc12, x0 = NONE, precond = SOME pcC128}

      (* F32 & C64 spot checks *)
      val optsF32 = {
        rtol = 1.0e~5, atol = 0.0, maxIter = 200,
        restart = 20, outerK = 3, s = 4, ell = 2,
        damp = 0.0, btol = 1.0e~5, conlim = 1.0e8,
        precondSide = SK.Left, callback = NONE
      }
      val aSpdF32 = SM.cast D.f32 aSpd
      val resF32 = SK.cg optsF32 {
        a = LO.fromSparse aSpdF32, b = T.cast D.f32 b25, x0 = NONE,
        precond = SOME (SP.build SP.PrecondJacobi aSpdF32)
      }
      val resC64 = SK.gmres optsF32 {
        a = LO.fromSparse (SM.cast D.c64 cHpd), b = T.cast D.c64 bc12, x0 = NONE, precond = NONE
      }

      (* MaxIterReached check *)
      val opts1 = {
        rtol = 1.0e~12, atol = 0.0, maxIter = 1,
        restart = 20, outerK = 3, s = 4, ell = 2,
        damp = 0.0, btol = 1.0e~12, conlim = 1.0e8,
        precondSide = SK.Left, callback = NONE
      }
      val resMax1 = SK.cg opts1 {a = LO.fromSparse aSpd, b = b25, x0 = NONE, precond = NONE}

      (* Gate 2 regressions:
         (a) complex non-Hermitian C128/C64 with nonzero imaginary diagonal in gmres/fgmres/lgmres
         (b) nilpotent Jordan block N_4 in gmres -> Breakdown with finite x
         (c) bicgstabL (ell = 2, 3) with exact/near-exact PrecondIlu0 on tridiagonal & C128
         (d) qmr with Left & Right non-symmetric PrecondIlu0/PrecondSsor on F64 & C128
         (e) underdetermined 2x5 lsqr/lsqrWithStats/lsmr (F64 & C128), unprecond & Left/Right precond
         (f) Chebyshev with eigMin = eigMax and degree = 4 *)
      val cNonHerm = SM.fromTriplets D.c128 {
        rows = 5, cols = 5,
        entries = List.concat (List.tabulate (5, fn i =>
          let
            val d = (i, i, {re = 4.0 + Real.fromInt i * 0.5, im = 1.5})
            val sup = if i + 1 < 5 then [(i, i + 1, {re = ~0.5, im = 0.8})] else []
            val sub = if i + 1 < 5 then [(i + 1, i, {re = 0.9, im = ~0.3})] else []
          in
            d :: (sup @ sub)
          end))
      }
      val bc5 = T.tabulate D.c128 ([5], fn [i] =>
        {re = Real.fromInt (i + 1), im = ~0.5 * Real.fromInt i} | _ => {re = 0.0, im = 0.0})
      fun runSafe (label, f) =
        Expect.check (label, fn () =>
          (f ()) handle E.Error e => Expect.fail (label ^ ": " ^ E.format e))
    in
      check ("CG callback, warm start x0 = 0 iters, history",
        #converged resCg andalso #reason resCg = SK.Converged
        andalso !cbCount > 0
        andalso Vector.length (#history resCg) >= 1
        andalso relResidF64 (aSpd, #solution resCg, b25) < 1.0e~8
        andalso #converged resCgWarm andalso #iterations resCgWarm = 0);
      check ("MINRES and SYMMLQ on symmetric indefinite",
        #converged resMinres andalso relResidF64 (aIndef, #solution resMinres, b20) < 1.0e~8
        andalso #converged resMinresNoPc andalso relResidF64 (aIndef, #solution resMinresNoPc, b20) < 1.0e~8
        andalso #converged resSymmlq andalso relResidF64 (aIndef, #solution resSymmlq, b20) < 1.0e~8);
      List.app (fn (name, solver) =>
        (Expect.check (name ^ " Left precond converges", fn () =>
           let val r = solver opts {a = LO.fromSparse aUnsym, b = b24, x0 = NONE, precond = SOME pcUnsym}
           in #converged r andalso relResidF64 (aUnsym, #solution r, b24) < 1.0e~8 end);
         Expect.check (name ^ " Right precond converges", fn () =>
           let val r = solver optsRight {a = LO.fromSparse aUnsym, b = b24, x0 = NONE, precond = SOME pcUnsym}
           in #converged r andalso relResidF64 (aUnsym, #solution r, b24) < 1.0e~8 end)))
        nonsymSolvers;
      check ("LSQR, lsqrWithStats, and LSMR vs Lapack.lstsq",
        T.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (#solution resLsqr, refLstsq)
        andalso T.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (#solution resLsmr, refLstsq)
        andalso T.shape (#stdError statsLsqr) = [5]
        andalso #anorm statsLsqr > 0.0 andalso #acond statsLsqr >= 1.0 andalso #xnorm statsLsqr > 0.0);
      check ("Damped LSQR & LSMR match (A^T A + damp^2 I)^-1 A^T b",
        T.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (#solution resLsqrDamp, refDamp)
        andalso T.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (#solution resLsmrDamp, refDamp));
      check ("C128 CG/GMRES/BiCGSTAB",
        #converged resC128Cg andalso relResidC128 (cHpd, #solution resC128Cg, bc12) < 1.0e~8
        andalso #converged resC128Gmres andalso relResidC128 (cHpd, #solution resC128Gmres, bc12) < 1.0e~8
        andalso #converged resC128Bicg andalso relResidC128 (cHpd, #solution resC128Bicg, bc12) < 1.0e~8);
      check ("F32 CG and C64 GMRES",
        #converged resF32 andalso #converged resC64);
      check ("maxIter=1 produces MaxIterReached",
        not (#converged resMax1) andalso #reason resMax1 = SK.MaxIterReached);
      runSafe ("Gate 2: complex non-Hermitian C128/C64 gmres/fgmres/lgmres", fn () =>
        let
          val pcCNH = SP.build SP.PrecondIlu0 cNonHerm
          val rGmresC = SK.gmres opts {a = LO.fromSparse cNonHerm, b = bc5, x0 = NONE, precond = SOME pcCNH}
          val rFgmresC = SK.fgmres opts {a = LO.fromSparse cNonHerm, b = bc5, x0 = NONE, precond = SOME pcCNH}
          val rLgmresC = SK.lgmres opts {a = LO.fromSparse cNonHerm, b = bc5, x0 = NONE, precond = SOME pcCNH}
          val rGmresC64 = SK.gmres optsF32 {
            a = LO.fromSparse (SM.cast D.c64 cNonHerm), b = T.cast D.c64 bc5, x0 = NONE, precond = NONE
          }
        in
          #converged rGmresC andalso relResidC128 (cNonHerm, #solution rGmresC, bc5) < 1.0e~8
          andalso #converged rFgmresC andalso relResidC128 (cNonHerm, #solution rFgmresC, bc5) < 1.0e~8
          andalso #converged rLgmresC andalso relResidC128 (cNonHerm, #solution rLgmresC, bc5) < 1.0e~8
          andalso #converged rGmresC64
        end);
      runSafe ("Gate 2: nilpotent Jordan block N_4 in gmres -> Breakdown with finite x", fn () =>
        let
          val jordan4 = SM.fromTriplets D.f64 {
            rows = 4, cols = 4,
            entries = [(0, 1, 1.0), (1, 2, 1.0), (2, 3, 1.0)]
          }
          val rJordan = SK.gmres opts {
            a = LO.fromSparse jordan4,
            b = T.fromList D.f64 ([4], [0.0, 0.0, 0.0, 1.0]),
            x0 = NONE, precond = NONE
          }
        in
          not (#converged rJordan)
          andalso (case #reason rJordan of SK.Breakdown _ => true | _ => false)
          andalso List.all Real.isFinite (T.toList (#solution rJordan))
        end);
      runSafe ("Gate 2: bicgstabL ell=2,3 with ILU0 on tridiagonal & C128", fn () =>
        let
          val triDiag = SM.fromTriplets D.f64 {
            rows = 6, cols = 6,
            entries = List.concat (List.tabulate (6, fn i =>
              let
                val d = (i, i, 3.0)
                val sup = if i + 1 < 6 then [(i, i + 1, ~0.7)] else []
                val sub = if i + 1 < 6 then [(i + 1, i, ~1.2)] else []
              in
                d :: (sup @ sub)
              end))
          }
          val b6 = T.fromList D.f64 ([6], [1.0, ~2.0, 3.0, ~1.5, 2.5, ~0.5])
          val optsEll3 = {
            rtol = 1.0e~9, atol = 0.0, maxIter = 200,
            restart = 20, outerK = 3, s = 4, ell = 3,
            damp = 0.0, btol = 1.0e~9, conlim = 1.0e8,
            precondSide = SK.Left, callback = NONE
          }
          val pcTriIlu = SP.build SP.PrecondIlu0 triDiag
          val pcCNH = SP.build SP.PrecondIlu0 cNonHerm
          val rBicgL2 = SK.bicgstabL opts {a = LO.fromSparse triDiag, b = b6, x0 = NONE, precond = SOME pcTriIlu}
          val rBicgL3 = SK.bicgstabL optsEll3 {a = LO.fromSparse triDiag, b = b6, x0 = NONE, precond = SOME pcTriIlu}
          val rBicgLC128 = SK.bicgstabL opts {a = LO.fromSparse cNonHerm, b = bc5, x0 = NONE, precond = SOME pcCNH}
        in
          #converged rBicgL2 andalso relResidF64 (triDiag, #solution rBicgL2, b6) < 1.0e~8
          andalso #converged rBicgL3 andalso relResidF64 (triDiag, #solution rBicgL3, b6) < 1.0e~8
          andalso #converged rBicgLC128 andalso relResidC128 (cNonHerm, #solution rBicgLC128, bc5) < 1.0e~8
        end);
      runSafe ("Gate 2: qmr Left/Right SOR on unsymmetric F64 & SSOR on symmetric F64/C128", fn () =>
        let
          val pcUnsymSor = SP.build (SP.PrecondSor 1.1) aUnsym
          val pcSymSsor = SP.build (SP.PrecondSsor 1.1) aSpd
          val pcCSsor = SP.build (SP.PrecondSsor 1.1) cHpd
          val rQmrSorL = SK.qmr opts {a = LO.fromSparse aUnsym, b = b24, x0 = NONE, precond = SOME pcUnsymSor}
          val rQmrSorR = SK.qmr optsRight {a = LO.fromSparse aUnsym, b = b24, x0 = NONE, precond = SOME pcUnsymSor}
          val rQmrSsorL = SK.qmr opts {a = LO.fromSparse aSpd, b = b25, x0 = NONE, precond = SOME pcSymSsor}
          val rQmrSsorR = SK.qmr optsRight {a = LO.fromSparse aSpd, b = b25, x0 = NONE, precond = SOME pcSymSsor}
          val rQmrCSsorL = SK.qmr opts {a = LO.fromSparse cHpd, b = bc12, x0 = NONE, precond = SOME pcCSsor}
          val rQmrCSsorR = SK.qmr optsRight {a = LO.fromSparse cHpd, b = bc12, x0 = NONE, precond = SOME pcCSsor}
        in
          #converged rQmrSorL andalso relResidF64 (aUnsym, #solution rQmrSorL, b24) < 1.0e~8
          andalso #converged rQmrSorR andalso relResidF64 (aUnsym, #solution rQmrSorR, b24) < 1.0e~8
          andalso #converged rQmrSsorL andalso relResidF64 (aSpd, #solution rQmrSsorL, b25) < 1.0e~8
          andalso #converged rQmrSsorR andalso relResidF64 (aSpd, #solution rQmrSsorR, b25) < 1.0e~8
          andalso #converged rQmrCSsorL andalso relResidC128 (cHpd, #solution rQmrCSsorL, bc12) < 1.0e~8
          andalso #converged rQmrCSsorR andalso relResidC128 (cHpd, #solution rQmrCSsorR, bc12) < 1.0e~8
        end);
      runSafe ("Gate 2: qmr Left ILU0 on C128", fn () =>
        let
          val pcCNH = SP.build SP.PrecondIlu0 cNonHerm
          val rQmrCLeft = SK.qmr opts {a = LO.fromSparse cNonHerm, b = bc5, x0 = NONE, precond = SOME pcCNH}
        in
          #converged rQmrCLeft andalso relResidC128 (cNonHerm, #solution rQmrCLeft, bc5) < 1.0e~8
        end);
      runSafe ("Gate 2: qmr Right ILU0 on C128", fn () =>
        let
          val pcCNH = SP.build SP.PrecondIlu0 cNonHerm
          val rQmrCRight = SK.qmr optsRight {a = LO.fromSparse cNonHerm, b = bc5, x0 = NONE, precond = SOME pcCNH}
        in
          #converged rQmrCRight andalso relResidC128 (cNonHerm, #solution rQmrCRight, bc5) < 1.0e~8
        end);
      runSafe ("Gate 2: underdetermined 2x5 lsqr/lsqrWithStats/lsmr (F64 & C128, unprecond & Left/Right)", fn () =>
        let
          val underF64 = SM.fromTriplets D.f64 {
            rows = 2, cols = 5,
            entries = [(0, 0, 1.0), (0, 2, 2.0), (0, 4, ~1.0), (1, 1, 3.0), (1, 2, ~1.0), (1, 3, 2.0)]
          }
          val bUnder2 = T.fromList D.f64 ([2], [3.0, ~2.0])
          val pcRight5 = LO.fromDiag (T.fromList D.f64 ([5], [1.0, 0.5, 1.5, 0.8, 1.2]))
          val underC128 = SM.fromTriplets D.c128 {
            rows = 2, cols = 5,
            entries = [
              (0, 0, {re = 1.0, im = 1.0}), (0, 3, {re = 2.0, im = ~1.0}),
              (1, 1, {re = ~1.0, im = 2.0}), (1, 4, {re = 1.5, im = 0.5})
            ]
          }
          val bcUnder2 = T.fromList D.c128 ([2], [{re = 1.0, im = ~1.0}, {re = 2.0, im = 1.0}])
          val rU_Lsqr = SK.lsqr SK.defaultOptions {a = LO.fromSparse underF64, b = bUnder2, x0 = NONE, precond = NONE}
          val rU_LsqrStats = SK.lsqrWithStats SK.defaultOptions {a = LO.fromSparse underF64, b = bUnder2, x0 = NONE, precond = NONE}
          val rU_Lsmr = SK.lsmr SK.defaultOptions {a = LO.fromSparse underF64, b = bUnder2, x0 = NONE, precond = NONE}
          val rU_LsqrLeft = SK.lsqr SK.defaultOptions {a = LO.fromSparse underF64, b = bUnder2, x0 = NONE, precond = SOME pcRight5}
          val rU_LsmrLeft = SK.lsmr SK.defaultOptions {a = LO.fromSparse underF64, b = bUnder2, x0 = NONE, precond = SOME pcRight5}
          val rU_LsqrRight = SK.lsqr optsRight {a = LO.fromSparse underF64, b = bUnder2, x0 = NONE, precond = SOME pcRight5}
          val rU_LsmrRight = SK.lsmr optsRight {a = LO.fromSparse underF64, b = bUnder2, x0 = NONE, precond = SOME pcRight5}
          val rUC_Lsqr = SK.lsqr SK.defaultOptions {a = LO.fromSparse underC128, b = bcUnder2, x0 = NONE, precond = NONE}
          val rUC_Lsmr = SK.lsmr SK.defaultOptions {a = LO.fromSparse underC128, b = bcUnder2, x0 = NONE, precond = NONE}
        in
          #converged rU_Lsqr andalso relResidF64 (underF64, #solution rU_Lsqr, bUnder2) < 1.0e~7
          andalso #converged (#result rU_LsqrStats)
          andalso #converged rU_Lsmr andalso relResidF64 (underF64, #solution rU_Lsmr, bUnder2) < 1.0e~7
          andalso #converged rU_LsqrLeft andalso relResidF64 (underF64, #solution rU_LsqrLeft, bUnder2) < 1.0e~7
          andalso #converged rU_LsmrLeft andalso relResidF64 (underF64, #solution rU_LsmrLeft, bUnder2) < 1.0e~7
          andalso #converged rU_LsqrRight andalso relResidF64 (underF64, #solution rU_LsqrRight, bUnder2) < 1.0e~7
          andalso #converged rU_LsmrRight andalso relResidF64 (underF64, #solution rU_LsmrRight, bUnder2) < 1.0e~7
          andalso #converged rUC_Lsqr andalso relResidC128 (underC128, #solution rUC_Lsqr, bcUnder2) < 1.0e~7
          andalso #converged rUC_Lsmr andalso relResidC128 (underC128, #solution rUC_Lsmr, bcUnder2) < 1.0e~7
        end);
      runSafe ("Gate 2: Chebyshev eigMin = eigMax degree 4", fn () =>
        let
          val diag3 = SM.scale (3.0, SM.eye D.f64 4)
          val pcChebEq = SP.build (SP.PrecondChebyshev {degree = 4, eigMin = SOME 3.0, eigMax = SOME 3.0}) diag3
          val pcChebOpEq = SP.buildChebyshev {degree = 4, eigMin = SOME 3.0, eigMax = SOME 3.0} (LO.fromSparse diag3)
          val r1 = SK.cg opts {a = LO.fromSparse diag3, b = T.ones D.f64 [4], x0 = NONE, precond = SOME pcChebEq}
          val r2 = SK.cg opts {a = LO.fromSparse diag3, b = T.ones D.f64 [4], x0 = NONE, precond = SOME pcChebOpEq}
        in
          #converged r1 andalso #converged r2
          andalso relResidF64 (diag3, #solution r1, T.ones D.f64 [4]) < 1.0e~8
          andalso relResidF64 (diag3, #solution r2, T.ones D.f64 [4]) < 1.0e~8
        end)
    end

  fun testPrecondKrylovErrorGuards () =
    let
      val nanMat = SM.fromTriplets D.f64 {rows = 2, cols = 2, entries = [(0, 0, 0.0 / 0.0), (1, 1, 1.0)]}
      val spd = makePoisson2D 2
      val nanVec = T.fromList D.f64 ([4], [1.0, 0.0 / 0.0, 0.0, 0.0])
      val rect = SM.fromTriplets D.f64 {rows = 2, cols = 3, entries = [(0, 0, 1.0)]}
      val mI64 = SM.fromTriplets D.i64 {rows = 2, cols = 2, entries = [(0, 0, Int64.fromInt 1)]}
    in
      expectSparseErr ("Precond.build rejects NaN matrix", E.NonFiniteInput,
        fn () => SP.build SP.PrecondJacobi nanMat);
      expectSparseErr ("Precond.build rejects rectangular", E.NotSquare,
        fn () => SP.build SP.PrecondJacobi rect);
      expectSparseErr ("Precond.build rejects I64 dtype", E.InvalidDtype,
        fn () => SP.build SP.PrecondJacobi mI64);
      expectSparseErr ("Krylov.cg rejects NaN b", E.NonFiniteInput,
        fn () => SK.cg SK.defaultOptions {a = LO.fromSparse spd, b = nanVec, x0 = NONE, precond = NONE});
      expectSparseErr ("Krylov.cg rejects dimension mismatch b", E.DimensionMismatch,
        fn () => SK.cg SK.defaultOptions {a = LO.fromSparse spd, b = T.ones D.f64 [3], x0 = NONE, precond = NONE});
      expectSparseErr ("Krylov.cg rejects rectangular operator", E.NotSquare,
        fn () => SK.cg SK.defaultOptions {a = LO.fromSparse rect, b = T.ones D.f64 [2], x0 = NONE, precond = NONE});
      expectSparseErr ("Krylov.gmres rejects I64 dtype", E.InvalidDtype,
        fn () => SK.gmres SK.defaultOptions {
          a = LO.fromSparse mI64, b = T.ones D.i64 [2], x0 = NONE, precond = NONE
        })
    end

  fun testAuditRegressions () =
    let
      fun approx (eps : real, a : real, b : real) : bool =
        Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps
      val optsTight : SK.options = {
        rtol = 1.0e~9, atol = 0.0, maxIter = 300,
        restart = 30, outerK = 3, s = 4, ell = 2,
        damp = 0.0, btol = 1.0e~9, conlim = 1.0e8,
        precondSide = SK.Left, callback = NONE
      }

      (* 1. LinearOp: non-finite scale/shift, eager adjoint/transpose/rmatmat guards, onenormest *)
      val id3 = LO.identity D.f64 3
      val fwdOnly = LO.fromFn D.f64 {
        shape = (3, 3),
        matvec = fn x => x,
        rmatvec = NONE,
        matmat = NONE,
        rmatmat = NONE
      }
      val posMat = SM.fromTriplets D.f64 {
        rows = 5, cols = 5,
        entries = List.concat (List.tabulate (5, fn i =>
          List.tabulate (5, fn j => (i, j, Real.fromInt ((i + 1) * (j + 2))))))
      }
      val estPos = LO.onenormest {t = 3, maxIter = 5, seed = 0w42} (LO.fromSparse posMat)
      val exactNorm1 = SM.norm1 posMat

      (* 2. SparsePrecond: non-symmetric & complex SSOR adjoint, MIC(0) row-sum preservation,
            high-degree Chebyshev stability, huge fillFactor/level guards, SPAI, SA-AMG Neumann *)
      val aUnsym = SM.fromTriplets D.f64 {
        rows = 6, cols = 6,
        entries = List.concat (List.tabulate (6, fn i =>
          let
            val d = (i, i, 5.0 + 0.3 * Real.fromInt i)
            val sup = if i + 1 < 6 then [(i, i + 1, ~1.4)] else []
            val sub = if i + 1 < 6 then [(i + 1, i, ~0.4)] else []
            val far = if i + 2 < 6 then [(i, i + 2, 0.25)] else []
          in d :: (sup @ sub @ far) end))
      }
      val pcSsorUnsym = SP.build (SP.PrecondSsor 1.15) aUnsym
      val x6 = T.fromList D.f64 ([6], [1.0, ~2.0, 0.5, 3.0, ~1.5, 2.2])
      val y6 = T.fromList D.f64 ([6], [~0.7, 1.3, 2.1, ~0.9, 1.8, ~1.1])
      val ssorAdjLhs = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (LO.matvec (pcSsorUnsym, x6), y6)))
      val ssorAdjRhs = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (x6, LO.rmatvec (pcSsorUnsym, y6))))
      val qmrSsorUnsym = SK.qmr optsTight {a = LO.fromSparse aUnsym, b = x6, x0 = NONE, precond = SOME pcSsorUnsym}

      val cNonHerm = SM.fromTriplets D.c128 {
        rows = 5, cols = 5,
        entries = List.concat (List.tabulate (5, fn i =>
          let
            val d = (i, i, {re = 4.5 + 0.4 * Real.fromInt i, im = 1.2})
            val sup = if i + 1 < 5 then [(i, i + 1, {re = ~0.6, im = 0.7})] else []
            val sub = if i + 1 < 5 then [(i + 1, i, {re = 0.8, im = ~0.2})] else []
          in d :: (sup @ sub) end))
      }
      val pcSsorC = SP.build (SP.PrecondSsor 1.1) cNonHerm
      val xc5 = T.fromList D.c128 ([5], [
        {re = 1.0, im = ~0.5}, {re = ~2.0, im = 1.0}, {re = 0.5, im = 0.25},
        {re = 1.5, im = ~1.25}, {re = ~0.75, im = 0.5}
      ])
      val yc5 = T.fromList D.c128 ([5], [
        {re = ~0.5, im = 1.5}, {re = 1.2, im = ~0.3}, {re = ~1.1, im = 0.8},
        {re = 0.4, im = 0.9}, {re = 2.0, im = ~0.6}
      ])
      val ssorCAdjLhs = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (T.conj (LO.matvec (pcSsorC, xc5)), yc5)))
      val ssorCAdjRhs = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (T.conj xc5, LO.rmatvec (pcSsorC, yc5))))

      (* MIC(0) exact Gustafsson row-sum preservation: (L L^T) 1 = A 1 => M^-1 (A 1) = 1 *)
      val pois16 = makePoisson2D 4
      val ones16 = T.ones D.f64 [16]
      val pcMic = SP.build (SP.PrecondMic {diagShift = 0.0}) pois16
      val micRowSumVec = LO.matvec (pcMic, SM.matVec (pois16, ones16))

      (* High-degree Chebyshev on narrow interval [1.0, 1.1]: must not overflow to NaN *)
      val narrowDiag = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [(0, 0, 1.0), (1, 1, 1.05), (2, 2, 1.1)]
      }
      val pcCheb250 = SP.build (SP.PrecondChebyshev {degree = 250, eigMin = SOME 1.0, eigMax = SOME 1.1}) narrowDiag
      val chebOut = LO.matvec (pcCheb250, T.ones D.f64 [3])
      val chebRef = T.fromList D.f64 ([3], [1.0, 1.0 / 1.05, 1.0 / 1.1])

      (* Huge fillFactor / level guards (no Overflow) *)
      val pcIctHuge = SP.build (SP.PrecondIct {dropTol = 1.0e~4, fillFactor = 1.0e300, diagShift = 0.0}) pois16
      val pcIlutHuge = SP.build (SP.PrecondIlut {dropTol = 1.0e~4, fillFactor = 1.0e300}) aUnsym
      val pcIlukHuge = SP.build (SP.PrecondIluk {level = 1000000}) aUnsym
      val rIctHuge = SK.cg optsTight {a = LO.fromSparse pois16, b = ones16, x0 = NONE, precond = SOME pcIctHuge}
      val rIlutHuge = SK.gmres optsTight {a = LO.fromSparse aUnsym, b = x6, x0 = NONE, precond = SOME pcIlutHuge}
      val rIlukHuge = SK.gmres optsTight {a = LO.fromSparse aUnsym, b = x6, x0 = NONE, precond = SOME pcIlukHuge}

      (* SPAI on 2D Poisson *)
      val pcSpai = SP.build (SP.PrecondSpai {maxFill = 5, eps = 0.05}) pois16
      val rSpai = SK.gmres optsTight {a = LO.fromSparse pois16, b = ones16, x0 = NONE, precond = SOME pcSpai}

      (* Smoothed Aggregation AMG on Neumann-like shifted 2D Laplacian (constant 1 near nullspace) *)
      val neumann16 =
        let
          val g = 4
          val entries = ref ([] : (int * int * real) list)
          fun lpR r =
            if r >= g then ()
            else
              let
                fun lpC c =
                  if c >= g then ()
                  else
                    let
                      val u = r * g + c
                      val deg = ref 0
                      val () =
                        if r > 0 then (deg := !deg + 1; entries := (u, (r - 1) * g + c, ~1.0) :: !entries) else ()
                      val () =
                        if r + 1 < g then (deg := !deg + 1; entries := (u, (r + 1) * g + c, ~1.0) :: !entries) else ()
                      val () =
                        if c > 0 then (deg := !deg + 1; entries := (u, r * g + (c - 1), ~1.0) :: !entries) else ()
                      val () =
                        if c + 1 < g then (deg := !deg + 1; entries := (u, r * g + (c + 1), ~1.0) :: !entries) else ()
                      val () = entries := (u, u, Real.fromInt (!deg) + 1.0e~4) :: !entries
                    in lpC (c + 1) end
              in lpC 0; lpR (r + 1) end
        in
          lpR 0;
          SM.fromTriplets D.f64 {rows = 16, cols = 16, entries = !entries}
        end
      val amgSaOpts : SP.amg_options = {
        method = SP.AmgSmoothedAggregation, cycle = SP.VCycle, theta = 0.25,
        omega = 4.0 / 3.0, smoother = SP.SmoothGaussSeidel, preSmooth = 1,
        postSmooth = 1, maxLevels = 6, coarseSize = 4
      }
      val pcAmgNeumann = SP.build (SP.PrecondAmg amgSaOpts) neumann16
      val rAmgNeumann = SK.cg optsTight {
        a = LO.fromSparse neumann16, b = ones16, x0 = NONE, precond = SOME pcAmgNeumann
      }

      (* Classical AMG on C128 HPD *)
      val hpdC16 = makeHpdC128 16
      val amgClOpts : SP.amg_options = {
        method = SP.AmgClassical, cycle = SP.VCycle, theta = 0.25,
        omega = 0.67, smoother = SP.SmoothGaussSeidel, preSmooth = 1,
        postSmooth = 1, maxLevels = 6, coarseSize = 4
      }
      val pcAmgC128 = SP.build (SP.PrecondAmg amgClOpts) hpdC16
      val bC16 = T.tabulate D.c128 ([16], fn [i] =>
        {re = Real.fromInt (i + 1) * 0.2, im = ~0.3 * Real.fromInt (i mod 3)} | _ => {re = 0.0, im = 0.0})
      val rAmgC128 = SK.cg optsTight {
        a = LO.fromSparse hpdC16, b = bC16, x0 = NONE, precond = SOME pcAmgC128
      }

      (* 3. SparseKrylov regressions *)
      val negId4 = SM.scale (~1.0, SM.eye D.f64 4)
      val rCgNeg = SK.cg optsTight {a = LO.fromSparse negId4, b = T.ones D.f64 [4], x0 = NONE, precond = NONE}
      val optsZeroIt : SK.options = {
        rtol = 1.0e~9, atol = 0.0, maxIter = 0,
        restart = 10, outerK = 3, s = 4, ell = 2,
        damp = 0.0, btol = 1.0e~9, conlim = 1.0e8,
        precondSide = SK.Left, callback = NONE
      }
      val rCgMax0 = SK.cg optsZeroIt {a = LO.fromSparse pois16, b = ones16, x0 = NONE, precond = NONE}
      val rCgZeroB = SK.cg optsZeroIt {a = LO.fromSparse pois16, b = T.zeros D.f64 [16], x0 = NONE, precond = NONE}

      (* SYMMLQ with indefinite preconditioner -> Breakdown, not NonFinite *)
      val indefPc = LO.fromDiag (T.fromList D.f64 ([4], [1.0, ~1.0, 1.0, ~1.0]))
      val rSymmlqIndefPc = SK.symmlq optsTight {
        a = LO.fromSparse (SM.eye D.f64 4), b = T.fromList D.f64 ([4], [0.0, 1.0, 0.0, 0.0]),
        x0 = NONE, precond = SOME indefPc
      }

      (* Left-preconditioned GMRES across multiple restart cycles (restart = 3) *)
      val optsRestart3 : SK.options = {
        rtol = 1.0e~9, atol = 0.0, maxIter = 200,
        restart = 3, outerK = 3, s = 4, ell = 2,
        damp = 0.0, btol = 1.0e~9, conlim = 1.0e8,
        precondSide = SK.Left, callback = NONE
      }
      val rGmresRest3 = SK.gmres optsRestart3 {
        a = LO.fromSparse pois16, b = ones16, x0 = NONE, precond = SOME (SP.build SP.PrecondJacobi pois16)
      }

      (* Pure skew-symmetric 6x6 (IDR(s) kappa=0.7 angle safeguard; BiCGSTAB clean Breakdown)
         and weakly-damped skew-symmetric 0.2*I + skew6 (BiCGSTAB, TFQMR, QMR, IDR(s)) *)
      val skew6 = SM.fromTriplets D.f64 {
        rows = 6, cols = 6,
        entries = [
          (0, 1, 1.0), (1, 0, ~1.0),
          (2, 3, 2.0), (3, 2, ~2.0),
          (4, 5, 3.0), (5, 4, ~3.0)
        ]
      }
      val skewDamp6 = SM.add (SM.scale (0.2, SM.eye D.f64 6), skew6)
      val rPureSkewIdr = SK.idrS optsTight {a = LO.fromSparse skew6, b = x6, x0 = NONE, precond = NONE}
      val rPureSkewBicg = SK.bicgstab optsTight {a = LO.fromSparse skew6, b = x6, x0 = NONE, precond = NONE}
      val rSkewBicg = SK.bicgstab optsTight {a = LO.fromSparse skewDamp6, b = x6, x0 = NONE, precond = NONE}
      val rSkewTfqmr = SK.tfqmr optsTight {a = LO.fromSparse skewDamp6, b = x6, x0 = NONE, precond = NONE}
      val rSkewQmr = SK.qmr optsTight {a = LO.fromSparse skewDamp6, b = x6, x0 = NONE, precond = NONE}
      val rSkewIdr = SK.idrS optsTight {a = LO.fromSparse skewDamp6, b = x6, x0 = NONE, precond = NONE}

      (* LSQR / LSMR: exact xnorm, zero RHS b=0, damped warm-start x0 != 0, conlim Stagnated *)
      val rectMat = SM.fromTriplets D.f64 {
        rows = 8, cols = 4,
        entries = [
          (0, 0, 2.0), (0, 1, ~0.5),
          (1, 0, 1.0), (1, 1, 3.0),
          (2, 1, ~1.0), (2, 2, 2.5),
          (3, 2, 1.5), (3, 3, ~1.0),
          (4, 0, 0.5), (4, 3, 2.0),
          (5, 1, 0.7), (5, 2, ~0.4),
          (6, 0, ~0.3), (6, 3, 1.2),
          (7, 2, 0.8), (7, 3, 0.9)
        ]
      }
      val bRect8 = T.fromList D.f64 ([8], [1.0, ~2.0, 3.0, ~1.5, 2.5, ~0.5, 1.2, ~0.8])
      val x0Warm4 = T.fromList D.f64 ([4], [1.5, ~2.0, 0.75, ~1.25])
      val dampVal = 0.6
      val optsDamp : SK.options = {
        rtol = 1.0e~10, atol = 1.0e~10, maxIter = 200,
        restart = 20, outerK = 3, s = 4, ell = 2,
        damp = dampVal, btol = 1.0e~10, conlim = 1.0e10,
        precondSide = SK.Left, callback = NONE
      }
      val dRect = SM.toTensor rectMat
      val refDamp4 = L.solve (
        T.map2 D.f64 op + (B.matmul (T.transpose dRect, dRect),
          T.map D.f64 (fn v => dampVal * dampVal * v) (T.identity D.f64 4)),
        B.gemv {trans = B.Trans, alpha = 1.0, a = dRect, x = bRect8, beta = 0.0, y = NONE})
      val statsRect = SK.lsqrWithStats optsTight {a = LO.fromSparse rectMat, b = bRect8, x0 = NONE, precond = NONE}
      val lsqrZeroB = SK.lsqr optsDamp {a = LO.fromSparse rectMat, b = T.zeros D.f64 [8], x0 = NONE, precond = NONE}
      val lsmrZeroB = SK.lsmr optsDamp {a = LO.fromSparse rectMat, b = T.zeros D.f64 [8], x0 = NONE, precond = NONE}
      val lsqrDampWarm = SK.lsqr optsDamp {a = LO.fromSparse rectMat, b = bRect8, x0 = SOME x0Warm4, precond = NONE}
      val lsmrDampWarm = SK.lsmr optsDamp {a = LO.fromSparse rectMat, b = bRect8, x0 = SOME x0Warm4, precond = NONE}

      val illDiag5 = SM.fromTriplets D.f64 {
        rows = 5, cols = 5,
        entries = [(0, 0, 1000.0), (1, 1, 100.0), (2, 2, 10.0), (3, 3, 1.0), (4, 4, 0.01)]
      }
      val optsConlim : SK.options = {
        rtol = 1.0e~14, atol = 1.0e~14, maxIter = 50,
        restart = 20, outerK = 3, s = 4, ell = 2,
        damp = 0.0, btol = 1.0e~14, conlim = 2.0,
        precondSide = SK.Left, callback = NONE
      }
      val rLsqrConlim = SK.lsqr optsConlim {a = LO.fromSparse illDiag5, b = T.ones D.f64 [5], x0 = NONE, precond = NONE}
      val rLsmrConlim = SK.lsmr optsConlim {a = LO.fromSparse illDiag5, b = T.ones D.f64 [5], x0 = NONE, precond = NONE}
    in
      expectSparseErr ("LinearOp.scale rejects NaN scalar", E.NonFiniteInput,
        fn () => LO.scale (0.0 / 0.0, id3));
      expectSparseErr ("LinearOp.shift rejects Inf scalar", E.NonFiniteInput,
        fn () => LO.shift (id3, 1.0 / 0.0));
      expectSparseErr ("LinearOp.rmatmat checks adjoint even when k=0", E.UnsupportedOperation,
        fn () => LO.rmatmat (fwdOnly, T.zeros D.f64 [3, 0]));
      expectSparseErr ("LinearOp.adjoint fails eagerly without rmatvec", E.UnsupportedOperation,
        fn () => LO.adjoint fwdOnly);
      expectSparseErr ("LinearOp.transpose fails eagerly without rmatvec", E.UnsupportedOperation,
        fn () => LO.transpose fwdOnly);
      expectSparseErr ("LinearOp.onenormest guards oversized dense block t", E.LimitExceeded,
        fn () => LO.onenormest {t = 1000, maxIter = 2, seed = 0w1} (LO.identity D.f64 100000));
      check ("LinearOp.onenormest exact on all-positive matrix",
        approx (1.0e~10 * exactNorm1, estPos, exactNorm1));
      check ("Non-symmetric F64 SSOR exact adjoint & QMR convergence",
        approx (1.0e~11, ssorAdjLhs, ssorAdjRhs)
        andalso #converged qmrSsorUnsym
        andalso relResidF64 (aUnsym, #solution qmrSsorUnsym, x6) < 1.0e~8);
      check ("Complex non-Hermitian C128 SSOR exact adjoint",
        approx (1.0e~11, #re ssorCAdjLhs, #re ssorCAdjRhs)
        andalso approx (1.0e~11, #im ssorCAdjLhs, #im ssorCAdjRhs));
      check ("MIC(0) exact Gustafsson row-sum preservation (L L^T) 1 = A 1",
        T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (micRowSumVec, ones16));
      check ("High-degree Chebyshev (degree=250 on [1.0, 1.1]) stays finite & accurate",
        T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (chebOut, chebRef));
      check ("ICT/ILUT huge fillFactor & ILU(k) huge level do not overflow",
        #converged rIctHuge andalso #converged rIlutHuge andalso #converged rIlukHuge);
      check ("SPAI preconditioner on 2D Poisson converges with GMRES",
        #converged rSpai andalso relResidF64 (pois16, #solution rSpai, ones16) < 1.0e~8);
      check ("SA-AMG on Neumann-shifted Laplacian & Classical AMG on C128 HPD",
        #converged rAmgNeumann andalso relResidF64 (neumann16, #solution rAmgNeumann, ones16) < 1.0e~7
        andalso #converged rAmgC128 andalso relResidC128 (hpdC16, #solution rAmgC128, bC16) < 1.0e~7);
      check ("CG negative-definite Breakdown, maxIter=0, and zero RHS",
        (case #reason rCgNeg of SK.Breakdown _ => true | _ => false)
        andalso List.all Real.isFinite (T.toList (#solution rCgNeg))
        andalso #reason rCgMax0 = SK.MaxIterReached andalso #iterations rCgMax0 = 0
        andalso #reason rCgZeroB = SK.Converged andalso #iterations rCgZeroB = 0
        andalso Real.== (B.nrm2 (#solution rCgZeroB), 0.0));
      check ("SYMMLQ indefinite preconditioner reports Breakdown (not NonFinite)",
        case #reason rSymmlqIndefPc of SK.Breakdown _ => true | _ => false);
      check ("GMRES left-preconditioned multi-restart (restart=3) converges",
        #converged rGmresRest3 andalso relResidF64 (pois16, #solution rGmresRest3, ones16) < 1.0e~8);
      check ("Pure skew-symmetric IDR(s) converges & BiCGSTAB breaks down cleanly; damped skew converges in all 4",
        #converged rPureSkewIdr andalso relResidF64 (skew6, #solution rPureSkewIdr, x6) < 1.0e~8
        andalso (case #reason rPureSkewBicg of SK.Breakdown _ => true | _ => false)
        andalso List.all Real.isFinite (T.toList (#solution rPureSkewBicg))
        andalso #converged rSkewBicg andalso relResidF64 (skewDamp6, #solution rSkewBicg, x6) < 1.0e~8
        andalso #converged rSkewTfqmr andalso relResidF64 (skewDamp6, #solution rSkewTfqmr, x6) < 1.0e~8
        andalso #converged rSkewQmr andalso relResidF64 (skewDamp6, #solution rSkewQmr, x6) < 1.0e~8
        andalso #converged rSkewIdr andalso relResidF64 (skewDamp6, #solution rSkewIdr, x6) < 1.0e~8);
      check ("LSQR exact xnorm, zero RHS, damped warm-start, and conlim Stagnated",
        approx (1.0e~9, #xnorm statsRect, B.nrm2 (#solution (#result statsRect)))
        andalso #converged lsqrZeroB andalso Real.== (B.nrm2 (#solution lsqrZeroB), 0.0)
        andalso #converged lsmrZeroB andalso Real.== (B.nrm2 (#solution lsmrZeroB), 0.0)
        andalso T.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (#solution lsqrDampWarm, refDamp4)
        andalso T.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (#solution lsmrDampWarm, refDamp4)
        andalso #reason rLsqrConlim = SK.Stagnated
        andalso #reason rLsmrConlim = SK.Stagnated)
    end

  val tests =
    Test.describe "sparse/precond_krylov"
      [Test.it "all-preconditioner-specs" testAllPreconditionerSpecs,
       Test.it "amg-mesh-independence" testAmgMeshIndependence,
       Test.it "all-14-krylov-solvers" testAll14KrylovSolvers,
       Test.it "precond-krylov-error-guards" testPrecondKrylovErrorGuards,
       Test.it "audit-regressions" testAuditRegressions]
end

structure SparsePrecondKrylovTestsMain =
  Main (struct val name = "sparse/precond_krylov" val tests = SparsePrecondKrylovTests.tests end)
val () = SparsePrecondKrylovTestsMain.main ()
