(* libraries: test/unit random rational tensor sparse *)
(* Comprehensive acceptance & mathematical verification tests for Pillar 3
   `lib/sparse` extensions: Additive / Restricted Additive Schwarz (RAS),
   `SparseKrylovRev` pure step-state reverse-communication drivers, FEAST
   contour-integration eigensolvers (Gauss-Legendre, Trapezoidal, Zolotarev),
   sparse QEP/PEP, reverse-comm ARPACK Arnoldi, and 16 MiB bomb bounds. *)
structure NagSparseTests =
struct
  structure E = SparseError
  structure L = SparseLimits
  structure D = TensorDtype
  structure T = Tensor
  structure B = Blas
  structure LP = Lapack
  structure SM = SparseMat
  structure LO = LinearOp
  structure SL = SparseLu
  structure SP = SparsePrecond
  structure SK = SparseKrylov
  structure SKR = SparseKrylovRev
  structure SE = SparseEigen

  val check = Expect.that

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun expectSparseErr (label : string, expected : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn E.Error {code, ...} => code = expected | _ => false,
      f)

  fun relResidF64 (a : SM.f64, x : T.f64, b : T.f64) : real =
    let
      val r = T.sub (SM.matVec (a, x), b)
      val rN = B.nrm2 r
      val bN = B.nrm2 b
    in if Real.== (bN, 0.0) then rN else rN / bN end

  fun relResidC128 (a : SM.c128, x : T.c128, b : T.c128) : real =
    let
      val r = T.sub (SM.matVec (a, x), b)
      val rN = B.nrm2 r
      val bN = B.nrm2 b
    in if Real.== (bN, 0.0) then rN else rN / bN end

  (* 2-D 5-point Dirichlet Poisson matrix on a g x g grid (n = g * g). *)
  fun makePoisson2D (g : int) : SM.f64 =
    let
      val n = g * g
      val entries = ref ([] : (int * int * real) list)
      fun add (r, c, v) = entries := (r, c, v) :: !entries
      fun lp (iy, ix) =
        if iy >= g then ()
        else if ix >= g then lp (iy + 1, 0)
        else
          let val idx = iy * g + ix
          in
            add (idx, idx, 4.0);
            if ix > 0 then add (idx, idx - 1, ~1.0) else ();
            if ix + 1 < g then add (idx, idx + 1, ~1.0) else ();
            if iy > 0 then add (idx, idx - g, ~1.0) else ();
            if iy + 1 < g then add (idx, idx + g, ~1.0) else ();
            lp (iy, ix + 1)
          end
      val () = lp (0, 0)
    in
      SM.fromTriplets D.f64 {rows = n, cols = n, entries = !entries}
    end

  (* Non-symmetric 2-D convection-diffusion matrix on g x g grid. *)
  fun makeConvDiff2D (g : int, beta : real) : SM.f64 =
    let
      val n = g * g
      val entries = ref ([] : (int * int * real) list)
      fun add (r, c, v) = entries := (r, c, v) :: !entries
      fun lp (iy, ix) =
        if iy >= g then ()
        else if ix >= g then lp (iy + 1, 0)
        else
          let val idx = iy * g + ix
          in
            add (idx, idx, 4.0 + 2.0 * beta);
            if ix > 0 then add (idx, idx - 1, ~1.0 - beta) else ();
            if ix + 1 < g then add (idx, idx + 1, ~1.0) else ();
            if iy > 0 then add (idx, idx - g, ~1.0 - beta) else ();
            if iy + 1 < g then add (idx, idx + g, ~1.0) else ();
            lp (iy, ix + 1)
          end
      val () = lp (0, 0)
    in
      SM.fromTriplets D.f64 {rows = n, cols = n, entries = !entries}
    end

  (* Complex Hermitian positive-definite tridiagonal matrix. *)
  fun makeHpdC128 (n : int) : SM.c128 =
    let
      val entries = ref ([] : (int * int * D.complex128) list)
      fun lp i =
        if i >= n then ()
        else (
          entries := (i, i, {re = 5.0 + 0.1 * Real.fromInt i, im = 0.0}) :: !entries;
          if i + 1 < n then (
            entries := (i, i + 1, {re = ~1.0, im = 0.5}) :: !entries;
            entries := (i + 1, i, {re = ~1.0, im = ~0.5}) :: !entries
          ) else ();
          lp (i + 1)
        )
      val () = lp 0
    in
      SM.fromTriplets D.c128 {rows = n, cols = n, entries = !entries}
    end

  (* ---- 1. Additive / Restricted Additive Schwarz (RAS) Preconditioner ---- *)

  fun testAdditiveAndRestrictedSchwarz () : unit =
    let
      val aSpd = makePoisson2D 10
      val n = SM.rows aSpd
      val bVec = T.fromRealVector ([n], RealVector.tabulate (n, fn i =>
        Math.sin (Real.fromInt (i + 1) * 0.37) + 1.0))
      val opA = LO.fromSparse aSpd
      val kOpts : SK.options = {
        rtol = 1.0e~10, atol = 0.0, maxIter = 500, restart = 30,
        outerK = 3, s = 4, ell = 2, damp = 0.0, btol = 1.0e~8,
        conlim = 1.0e8, precondSide = SK.Left, callback = NONE
      }
      val cgPlain = SK.cg kOpts {a = opA, b = bVec, x0 = NONE, precond = NONE}

      (* Additive Schwarz 1-level vs 2-level coarse correction on 16 subdomains *)
      val asm1Opts : SP.schwarz_options = {
        numSubdomains = 16, overlap = 1, variant = SP.SchwarzAdditive,
        localSolver = SP.SchwarzChol, coarseCorrection = false, limits = L.default
      }
      val asm1 = SP.setupSchwarz asm1Opts aSpd
      val sizes1 = SP.schwarzSubdomainSizes asm1
      val () = check ("Schwarz creates 16 subdomains", SP.schwarzSubdomains asm1 = 16)
      val () = check ("Schwarz overlap=1 extends subdomains",
        List.all (fn {owned, extended} => extended > owned andalso owned > 0) sizes1)
      val () = check ("Schwarz owned counts partition n",
        List.foldl (fn ({owned, ...}, acc) => owned + acc) 0 sizes1 = n)

      val cgAsm1 = SK.cg kOpts {a = opA, b = bVec, x0 = NONE, precond = SOME (SP.schwarzAsLinearOp asm1)}
      val () = check ("Additive Schwarz PCG converges with <1e-9 residual",
        #converged cgAsm1 andalso relResidF64 (aSpd, #solution cgAsm1, bVec) < 1.0e~9)
      val () = check ("Additive Schwarz reduces CG iterations vs unpreconditioned",
        #iterations cgAsm1 < #iterations cgPlain)

      val asm2Opts : SP.schwarz_options = {
        numSubdomains = 16, overlap = 1, variant = SP.SchwarzAdditive,
        localSolver = SP.SchwarzLu, coarseCorrection = true, limits = L.default
      }
      val cgAsm2 = SK.cg kOpts {a = opA, b = bVec, x0 = NONE, precond = SOME (SP.build (SP.PrecondSchwarz asm2Opts) aSpd)}
      val () = check ("Two-level Additive Schwarz PCG converges accurately",
        #converged cgAsm2 andalso relResidF64 (aSpd, #solution cgAsm2, bVec) < 1.0e~9)
      val () = check ("Two-level coarse correction accelerates Additive Schwarz",
        #iterations cgAsm2 < #iterations cgAsm1)

      (* Non-symmetric Convection-Diffusion with RAS (SchwarzRestricted) + Ilu0 + Multiplicative *)
      val aNs = makeConvDiff2D (10, 0.4)
      val opNs = LO.fromSparse aNs
      val gmPlain = SK.gmres kOpts {a = opNs, b = bVec, x0 = NONE, precond = NONE}
      val rasOpts : SP.schwarz_options = {
        numSubdomains = 4, overlap = 1, variant = SP.SchwarzRestricted,
        localSolver = SP.SchwarzLu, coarseCorrection = true, limits = L.default
      }
      val gmRas = SK.gmres kOpts {a = opNs, b = bVec, x0 = NONE, precond = SOME (SP.build (SP.PrecondSchwarz rasOpts) aNs)}
      val () = check ("RAS two-level GMRES converges on convection-diffusion",
        #converged gmRas andalso relResidF64 (aNs, #solution gmRas, bVec) < 1.0e~9)
      val () = check ("RAS dramatically reduces GMRES iterations vs unpreconditioned",
        #iterations gmRas < #iterations gmPlain)

      val rasIluOpts : SP.schwarz_options = {
        numSubdomains = 4, overlap = 1, variant = SP.SchwarzRestricted,
        localSolver = SP.SchwarzIlu0, coarseCorrection = false, limits = L.default
      }
      val gmRasIlu = SK.gmres kOpts {a = opNs, b = bVec, x0 = NONE, precond = SOME (SP.build (SP.PrecondSchwarz rasIluOpts) aNs)}
      val () = check ("RAS with local ILU(0) converges on convection-diffusion",
        #converged gmRasIlu andalso relResidF64 (aNs, #solution gmRasIlu, bVec) < 1.0e~9)

      val multOpts : SP.schwarz_options = {
        numSubdomains = 4, overlap = 1, variant = SP.SchwarzMultiplicative,
        localSolver = SP.SchwarzLu, coarseCorrection = false, limits = L.default
      }
      val gmMult = SK.gmres kOpts {a = opNs, b = bVec, x0 = NONE, precond = SOME (SP.build (SP.PrecondSchwarz multOpts) aNs)}
      val () = check ("Multiplicative Schwarz GMRES converges",
        #converged gmMult andalso relResidF64 (aNs, #solution gmMult, bVec) < 1.0e~9)

      (* Complex C128 HPD with Additive Schwarz *)
      val aC = makeHpdC128 24
      val bC = T.fromVector D.c128 ([24], Vector.tabulate (24, fn i =>
        {re = Real.fromInt (i + 1) * 0.25, im = Math.cos (Real.fromInt i)}))
      val pcC = SP.build (SP.PrecondSchwarz {
        numSubdomains = 4, overlap = 1, variant = SP.SchwarzAdditive,
        localSolver = SP.SchwarzChol, coarseCorrection = true, limits = L.default
      }) aC
      val cgC = SK.cg kOpts {a = LO.fromSparse aC, b = bC, x0 = NONE, precond = SOME pcC}
      val () = check ("Complex C128 Additive Schwarz PCG converges",
        #converged cgC andalso relResidC128 (aC, #solution cgC, bC) < 1.0e~9)
    in () end

  (* ---- 2. SparseKrylovRev Pure Step-State Reverse-Communication Parity ---- *)

  fun testSparseKrylovRev () : unit =
    let
      val aSpd = makePoisson2D 5
      val n = SM.rows aSpd
      val opSpd = LO.fromSparse aSpd
      val pcSpd = SP.build SP.PrecondJacobi aSpd
      val b = T.fromRealVector ([n], RealVector.tabulate (n, fn i => Real.fromInt ((i mod 7) - 3) + 0.5))
      val x0 = T.fromRealVector ([n], RealVector.tabulate (n, fn i => 0.05 * Real.fromInt (i mod 5)))
      val skOpts : SK.options = {
        rtol = 1.0e~10, atol = 0.0, maxIter = 500, restart = 20,
        outerK = 3, s = 4, ell = 2, damp = 0.0, btol = 1.0e~8,
        conlim = 1.0e8, precondSide = SK.Left, callback = NONE
      }
      fun revOpts (m, side) : SKR.options = {
        method = m, rtol = 1.0e~10, atol = 0.0, maxIter = 500,
        restart = 20, ell = 2, usePrecond = false, precondSide = side,
        normType = SKR.NormL2, anorm = NONE, monitor = false
      }

      (* CG parity *)
      val rCgRef = SK.cg skOpts {a = opSpd, b = b, x0 = SOME x0, precond = SOME pcSpd}
      val rCgRev = SKR.run (revOpts (SKR.Cg, SK.Left)) {a = opSpd, b = b, x0 = SOME x0, precond = SOME pcSpd}
      val () = check ("SparseKrylovRev CG matches SparseKrylov.cg",
        #converged rCgRev
        andalso T.allClose {rtol = 1.0e~8, atol = 1.0e~8, equalNan = false} (#solution rCgRev, #solution rCgRef))

      (* Symmetric indefinite: shifted 2D Poisson (A - 3.5*I) *)
      val aIndef = SM.axpby {alpha = 1.0, a = aSpd, beta = ~3.5, b = SM.eye D.f64 n}
      val opIndef = LO.fromSparse aIndef
      val rMrRef = SK.minres skOpts {a = opIndef, b = b, x0 = NONE, precond = NONE}
      val rMrRev = SKR.run (revOpts (SKR.Minres, SK.Left)) {a = opIndef, b = b, x0 = NONE, precond = NONE}
      val () = check ("SparseKrylovRev MINRES matches SparseKrylov.minres on indefinite",
        #converged rMrRev andalso relResidF64 (aIndef, #solution rMrRev, b) < 1.0e~9
        andalso T.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (#solution rMrRev, #solution rMrRef))

      val rSlqRef = SK.symmlq skOpts {a = opIndef, b = b, x0 = NONE, precond = NONE}
      val rSlqRev = SKR.run (revOpts (SKR.Symmlq, SK.Left)) {a = opIndef, b = b, x0 = NONE, precond = NONE}
      val () = check ("SparseKrylovRev SYMMLQ matches SparseKrylov.symmlq on indefinite",
        #converged rSlqRev andalso relResidF64 (aIndef, #solution rSlqRev, b) < 1.0e~9
        andalso T.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (#solution rSlqRev, #solution rSlqRef))

      (* General non-symmetric: convection-diffusion *)
      val aNs = makeConvDiff2D (5, 0.35)
      val opNs = LO.fromSparse aNs
      val pcNs = SP.build SP.PrecondIlu0 aNs
      val xRefNs = SL.solve SL.defaultOptions (aNs, b)

      val rGmL = SKR.run (revOpts (SKR.Rgmres, SK.Left)) {a = opNs, b = b, x0 = NONE, precond = SOME pcNs}
      val rGmR = SKR.run (revOpts (SKR.Rgmres, SK.Right)) {a = opNs, b = b, x0 = SOME x0, precond = SOME pcNs}
      val rCgs = SKR.run (revOpts (SKR.Cgs, SK.Right)) {a = opNs, b = b, x0 = NONE, precond = SOME pcNs}
      val rBicg = SKR.run (revOpts (SKR.BiCgStabL, SK.Right)) {a = opNs, b = b, x0 = SOME x0, precond = SOME pcNs}
      val rTfq = SKR.run (revOpts (SKR.Tfqmr, SK.Right)) {a = opNs, b = b, x0 = NONE, precond = SOME pcNs}

      val () = check ("SparseKrylovRev RGMRES (Left) matches LU",
        #converged rGmL andalso relResidF64 (aNs, #solution rGmL, b) < 1.0e~9
        andalso T.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (#solution rGmL, xRefNs))
      val () = check ("SparseKrylovRev RGMRES (Right + x0) matches LU",
        #converged rGmR andalso relResidF64 (aNs, #solution rGmR, b) < 1.0e~9
        andalso T.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (#solution rGmR, xRefNs))
      val () = check ("SparseKrylovRev CGS matches LU",
        #converged rCgs andalso relResidF64 (aNs, #solution rCgs, b) < 1.0e~9
        andalso T.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (#solution rCgs, xRefNs))
      val () = check ("SparseKrylovRev BiCGSTAB(2) with precond + x0 matches LU",
        #converged rBicg andalso relResidF64 (aNs, #solution rBicg, b) < 1.0e~8
        andalso T.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (#solution rBicg, xRefNs))
      val () = check ("SparseKrylovRev TFQMR matches LU",
        #converged rTfq andalso relResidF64 (aNs, #solution rTfq, b) < 1.0e~8
        andalso T.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (#solution rTfq, xRefNs))

      (* Complex C128 reverse-comm CG, RGMRES, and BiCGSTAB(2) *)
      val aC = makeHpdC128 14
      val bC = T.fromVector D.c128 ([14], Vector.tabulate (14, fn i => {re = Real.fromInt (i + 1), im = ~0.5 * Real.fromInt i}))
      val rCgC = SKR.run (revOpts (SKR.Cg, SK.Left)) {a = LO.fromSparse aC, b = bC, x0 = NONE, precond = NONE}
      val rGmC = SKR.run (revOpts (SKR.Rgmres, SK.Left)) {a = LO.fromSparse aC, b = bC, x0 = NONE, precond = NONE}
      val rBiC = SKR.run (revOpts (SKR.BiCgStabL, SK.Right)) {a = LO.fromSparse aC, b = bC, x0 = NONE, precond = NONE}
      val () = check ("SparseKrylovRev Complex C128 CG/RGMRES/BiCGSTAB(2) converge",
        #converged rCgC andalso relResidC128 (aC, #solution rCgC, bC) < 1.0e~9
        andalso #converged rGmC andalso relResidC128 (aC, #solution rGmC, bC) < 1.0e~9
        andalso #converged rBiC andalso relResidC128 (aC, #solution rBiC, bC) < 1.0e~9)

      (* Pure immutability + NAG monitoring + NormLInf + StopNow test *)
      val monOpts : SKR.options = {
        method = SKR.Cg, rtol = 1.0e~10, atol = 0.0, maxIter = 100,
        restart = 20, ell = 2, usePrecond = false, precondSide = SK.Left,
        normType = SKR.NormLInf, anorm = SOME (SM.normInf aSpd), monitor = true
      }
      val act0 = SKR.init monOpts {b = b, x0 = NONE}
      val monCount = ref 0
      val savedState = ref (NONE : real SKR.state option)
      fun driveMon (act, stopAt) =
        case act of
          SKR.Done res => res
        | SKR.NeedMatVec {state, input} =>
            (if !monCount = 2 andalso not (Option.isSome (!savedState)) then savedState := SOME state else ();
             driveMon (SKR.step state (SKR.MatVecResult (LO.matvec (opSpd, input))), stopAt))
        | SKR.NeedPrecond {state, input} =>
            driveMon (SKR.step state (SKR.PrecondResult input), stopAt)
        | SKR.Monitor {state, iteration, ...} =>
            (monCount := !monCount + 1;
             if iteration = stopAt then driveMon (SKR.step state SKR.StopNow, stopAt)
             else driveMon (SKR.step state SKR.Continue, stopAt))
      val resFull = driveMon (act0, ~1)
      val () = check ("Monitor + NormLInf + anorm converges cleanly",
        #converged resFull andalso !monCount > 0 andalso relResidF64 (aSpd, #solution resFull, b) < 1.0e~8)
      val stFork = valOf (!savedState)
      val resFork1 = driveMon (SKR.NeedMatVec {state = stFork, input = SKR.currentSolution stFork}, ~1)
      val resFork2 = driveMon (SKR.NeedMatVec {state = stFork, input = SKR.currentSolution stFork}, ~1)
      val () = check ("Pure immutable state replay produces identical results",
        Real.== (#residualNorm resFork1, #residualNorm resFork2)
        andalso #iterations resFork1 = #iterations resFork2
        andalso T.allClose {rtol = 0.0, atol = 0.0, equalNan = false} (#solution resFork1, #solution resFork2))
      val resStopped = driveMon (act0, 2)
      val () = check ("Monitor StopNow terminates cleanly at iteration 2",
        #iterations resStopped = 2)
    in () end

  (* ---- 3. FEAST Contour-Integration Subspace Eigensolver (F12 f12j) ---- *)

  fun sortRealList (xs : real list) : real list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if x <= y then x :: y :: ys else y :: ins (x, ys)
    in List.foldl ins [] xs end

  fun testFeastEigensolver () : unit =
    let
      (* 2-D Dirichlet Poisson 5x5 (n = 25): has exact multiplicity-2 interior eigenvalues! *)
      val a2d = makePoisson2D 5
      val {values = exactAll, ...} = LP.eigh {uplo = LP.Lower} (SM.toTensor a2d)
      val exactList = T.toList exactAll
      val emin = 2.5
      val emax = 5.5
      val truthIn = sortRealList (List.filter (fn v => v >= emin andalso v <= emax) exactList)
      val truthCount = List.length truthIn

      (* Test Gauss-Legendre, Trapezoidal, and Zolotarev quadrature rules *)
      fun runQuad (name : string, q : SE.feast_quadrature, m0 : int) =
        let
          val opts : SE.feast_options = {
            m0 = m0, numNodes = 8, quadrature = q, linearSolver = SE.FeastDirectLu,
            tol = 1.0e~10, maxIter = 20, adaptive = true, seed = 0wx12345, limits = L.default
          }
          val res = SE.feastHermitian opts {a = a2d, emin = emin, emax = emax}
          val got = sortRealList (T.toList (#values res))
          val maxDiff =
            if List.length got <> truthCount then 1.0e9
            else List.foldl Real.max 0.0 (ListPair.map (fn (x, y) => Real.abs (x - y)) (got, truthIn))
          val maxRes =
            if #count res = 0 then 0.0
            else T.item (T.max {axes = NONE, keepdims = false} (#residuals res))
        in
          check ("FEAST " ^ name ^ " finds exact interior count (incl. multiplicities) & matches Lapack.eigh",
            #converged res andalso #count res = truthCount andalso maxDiff < 1.0e~9 andalso maxRes < 1.0e~9)
        end

      val () = runQuad ("GaussLegendre", SE.FeastGaussLegendre, 14)
      val () = runQuad ("Trapezoidal", SE.FeastTrapezoidal, 14)
      val () = runQuad ("Zolotarev", SE.FeastZolotarev, 14)
      (* Adaptive resizing: start with m0 = 4 when truthCount > 4! *)
      val () = check ("Poisson 5x5 truth interior count > 4", truthCount > 4)
      val () = runQuad ("AdaptiveResize(m0=4)", SE.FeastGaussLegendre, 4)

      (* Empty interval check *)
      val emptyRes = SE.feastHermitian SE.defaultFeastOptions {a = a2d, emin = 20.0, emax = 25.0}
      val () = check ("FEAST empty interval returns count=0 converged",
        #count emptyRes = 0 andalso #converged emptyRes)

      (* Complex Hermitian C128 FEAST (verifying solveH reuse) *)
      val aH = makeHpdC128 16
      val {values = exactH, ...} = LP.eigh {uplo = LP.Lower} (SM.toTensor aH)
      val truthH = sortRealList (List.filter (fn v => v >= 4.5 andalso v <= 6.5) (T.toList exactH))
      val resH = SE.feastHermitian SE.defaultFeastOptions {a = aH, emin = 4.5, emax = 6.5}
      val gotH = sortRealList (T.toList (#values resH))
      val maxDiffH =
        if List.length gotH <> List.length truthH then 1.0e9
        else List.foldl Real.max 0.0 (ListPair.map (fn (x, y) => Real.abs (x - y)) (gotH, truthH))
      val () = check ("FEAST Complex Hermitian C128 matches Lapack.eigh",
        #converged resH andalso #count resH = List.length truthH andalso maxDiffH < 1.0e~9)

      (* Generalized Hermitian FEAST (A x = lambda B x) *)
      val bSpd = SM.axpby {alpha = 0.2, a = a2d, beta = 1.0, b = SM.eye D.f64 25}
      val {values = exactGen, ...} = LP.eighGen {uplo = LP.Lower, itype = LP.AxEqLambdaBx} (SM.toTensor a2d, SM.toTensor bSpd)
      val truthGen = sortRealList (List.filter (fn v => v >= 1.5 andalso v <= 2.6) (T.toList exactGen))
      val resGen = SE.feastGenHermitian SE.defaultFeastOptions {a = a2d, b = bSpd, emin = 1.5, emax = 2.6}
      val gotGen = sortRealList (T.toList (#values resGen))
      val maxDiffGen =
        if List.length gotGen <> List.length truthGen then 1.0e9
        else List.foldl Real.max 0.0 (ListPair.map (fn (x, y) => Real.abs (x - y)) (gotGen, truthGen))
      val () = check ("FEAST Generalized Hermitian matches Lapack.eighGen",
        #converged resGen andalso #count resGen = List.length truthGen andalso maxDiffGen < 1.0e~9)

      (* General Non-Hermitian FEAST inside FeastEllipse and FeastPolygon *)
      val aNonSym = makeConvDiff2D (4, 0.5)
      val {values = exactNs, ...} = LP.eig (SM.toTensor aNonSym)
      val nsList = T.toList exactNs
      val ellContour = SE.FeastEllipse {center = {re = 4.5, im = 0.0}, rx = 1.2, ry = 1.2, angle = 0.0}
      fun inEll (z : D.complex128) =
        let val dx = (#re z - 4.5) / 1.2; val dy = #im z / 1.2
        in dx * dx + dy * dy <= 1.0 end
      val truthEll = List.filter inEll nsList
      val fOptsNs : SE.feast_options = {
        m0 = 10, numNodes = 16, quadrature = SE.FeastTrapezoidal, linearSolver = SE.FeastDirectLu,
        tol = 1.0e~9, maxIter = 20, adaptive = true, seed = 0wx7777, limits = L.default
      }
      val resNs = SE.feastGeneral fOptsNs {a = aNonSym, contour = ellContour}
      val maxResNs =
        if #count resNs = 0 then 0.0
        else T.item (T.max {axes = NONE, keepdims = false} (#residuals resNs))
      val () = check ("FEAST General Non-Hermitian (Ellipse) finds exact interior count",
        #converged resNs andalso #count resNs = List.length truthEll andalso maxResNs < 1.0e~8)

      (* Pure step-state reverse-communication FEAST (feastInit / feastStep) *)
      val revContour = SE.FeastInterval {emin = 3.0, emax = 4.5}
      val truthRev = List.filter (fn v => v >= 3.0 andalso v <= 4.5) exactList
      val a2dC = SM.cast D.c128 a2d
      val eye25C = SM.eye D.c128 25
      val facs = Array.array (16, NONE : D.complex128 SL.factor option)
      fun driveFeast act =
        case act of
          SE.FeastDone res => res
        | SE.FeastNeedFactorize {state, nodeIndex, shift} =>
            let
              val sh = SM.axpby {alpha = shift, a = eye25C, beta = {re = ~1.0, im = 0.0}, b = a2dC}
              val fac = SL.factorize (SL.analyze SL.defaultOptions sh, sh)
              val () = Array.update (facs, nodeIndex, SOME fac)
            in driveFeast (SE.feastStep state SE.FeastFactorized) end
        | SE.FeastNeedSolve {state, nodeIndex, adjoint, rhs, ...} =>
            let
              val fac = valOf (Array.sub (facs, nodeIndex))
              val sol = if adjoint then SL.solveH (fac, rhs) else SL.solveDense (fac, rhs)
            in driveFeast (SE.feastStep state (SE.FeastSolved sol)) end
        | SE.FeastNeedMatMulA {state, vectors} =>
            driveFeast (SE.feastStep state (SE.FeastMatMulResult (SM.matMulDense (a2dC, vectors))))
        | SE.FeastNeedMatMulB {state, vectors} =>
            driveFeast (SE.feastStep state (SE.FeastMatMulResult vectors))
      val resRevF = driveFeast (SE.feastInit SE.defaultFeastOptions {
        n = 25, hermitian = true, generalized = false, contour = revContour
      })
      val () = check ("Pure reverse-comm FEAST matches exact eigenvalue count & residual",
        #converged resRevF andalso #count resRevF = List.length truthRev
        andalso T.item (T.max {axes = NONE, keepdims = false} (#residuals resRevF)) < 1.0e~9)
    in () end

  (* ---- 4. Sparse QEP/PEP & Pure Reverse-Comm ARPACK ---- *)

  fun testSparseQepPepAndArnoldi () : unit =
    let
      (* Sparse damped mass-spring QEP (n = 12) *)
      val n = 12
      val mMat = SM.scale (2.0, SM.eye D.f64 n)
      val cEntries = List.tabulate (n, fn i => (i, i, 0.5 + 0.05 * Real.fromInt i))
      val cMat = SM.fromTriplets D.f64 {rows = n, cols = n, entries = cEntries}
      val kEntries = ref ([] : (int * int * real) list)
      fun buildK i =
        if i >= n then ()
        else (
          kEntries := (i, i, 3.0) :: !kEntries;
          if i + 1 < n then (
            kEntries := (i, i + 1, ~1.0) :: !kEntries;
            kEntries := (i + 1, i, ~1.0) :: !kEntries
          ) else ();
          buildK (i + 1)
        )
      val () = buildK 0
      val kMat = SM.fromTriplets D.f64 {rows = n, cols = n, entries = !kEntries}

      (* Shift-invert sparseQep *)
      val qOpts : SE.pep_options = {
        k = 4, which = SE.SM, tol = 1.0e~9, maxIter = 500, ncv = SOME 14,
        solver = SE.PepShiftInvert {re = 0.0, im = 0.0}, seed = 0wx999, limits = L.default
      }
      val qRes = SE.sparseQep qOpts {m = mMat, c = cMat, k = kMat}
      val maxBerrQ = T.item (T.max {axes = NONE, keepdims = false} (#backwardErrors qRes))
      val () = check ("sparseQep (PepShiftInvert) converges with tiny backward error",
        #converged qRes andalso T.shape (#values qRes) = [4] andalso maxBerrQ < 1.0e~10)

      (* Cross-check against dense Lapack.qep *)
      val {alpha = dAlpha, beta = dBeta, ...} = LP.qep {m = SM.toTensor mMat, c = SM.toTensor cMat, k = SM.toTensor kMat}
      val dAv = T.toVector (T.contiguous dAlpha)
      val dBv = T.toRealVector (T.contiguous dBeta)
      val denseVals = List.tabulate (2 * n, fn i =>
        let val a = Vector.sub (dAv, i); val b = RealVector.sub (dBv, i)
        in {re = #re a / b, im = #im a / b} end)
      val sparseVals = T.toList (#values qRes)
      fun distToDense (lam : D.complex128) : real =
        List.foldl (fn (d : D.complex128, best) =>
          Real.min (best, Math.sqrt ((#re lam - #re d) * (#re lam - #re d) + (#im lam - #im d) * (#im lam - #im d))))
          1.0e9 denseVals
      val () = check ("sparseQep eigenvalues match dense Lapack.qep to <1e-9",
        List.all (fn l => distToDense l < 1.0e~9) sparseVals)

      (* Sparse QEP solved via FEAST contour integration *)
      val qFeastOpts : SE.pep_options = {
        k = 4, which = SE.LM, tol = 1.0e~8, maxIter = 20, ncv = NONE,
        solver = SE.PepFeast {
          contour = SE.FeastEllipse {center = {re = ~0.2, im = 1.2}, rx = 0.6, ry = 0.6, angle = 0.0},
          feastOpts = {
            m0 = 10, numNodes = 16, quadrature = SE.FeastTrapezoidal, linearSolver = SE.FeastDirectLu,
            tol = 1.0e~9, maxIter = 20, adaptive = true, seed = 0wx888, limits = L.default
          }
        },
        seed = 0wx888, limits = L.default
      }
      val qFeast = SE.sparseQep qFeastOpts {m = mMat, c = cMat, k = kMat}
      val () = check ("sparseQep (PepFeast) finds contour eigenvalues with tiny backward error",
        #converged qFeast andalso T.size (#values qFeast) > 0
        andalso T.item (T.max {axes = NONE, keepdims = false} (#backwardErrors qFeast)) < 1.0e~9)

      (* Cubic sparse PEP (degree 3) *)
      val a3 = SM.scale (0.5, SM.eye D.f64 6)
      val a2 = SM.scale (1.5, SM.eye D.f64 6)
      val a1 = SM.fromTriplets D.f64 {rows = 6, cols = 6,
        entries = [(0,0,1.0),(1,1,1.2),(2,2,0.8),(3,3,1.5),(4,4,0.9),(5,5,1.1),(0,1,0.2),(2,3,~0.2)]}
      val a0 = SM.scale (2.0, SM.eye D.f64 6)
      val pepRes = SE.sparsePep {
        k = 4, which = SE.SM, tol = 1.0e~9, maxIter = 200, ncv = NONE,
        solver = SE.PepShiftInvert {re = 0.0, im = 0.0}, seed = 0wx555, limits = L.default
      } [a0, a1, a2, a3]
      val () = check ("sparsePep cubic (degree 3) converges with backward error <1e-10",
        #converged pepRes andalso T.size (#values pepRes) = 4
        andalso T.item (T.max {axes = NONE, keepdims = false} (#backwardErrors pepRes)) < 1.0e~10)

      (* Pure step-state reverse-comm ARPACK Arnoldi (symmetric & general) *)
      val aSym = makePoisson2D 4
      val opSym = LO.fromSparse aSym
      val arOpts : SE.arnoldi_options = {
        n = 16, k = 3, which = SE.LM, symmetric = true, generalized = false,
        tol = 1.0e~9, maxIter = 200, ncv = SOME 10, sigma = NONE,
        seed = 0wx4321, limits = L.default
      }
      fun driveAr (opM, act) =
        case act of
          SE.ArnoldiDone res => res
        | SE.ArnoldiNeedOp {state, input} =>
            driveAr (opM, SE.arnoldiStep state (SE.ArnoldiOpResult (LO.matvec (opM, input))))
        | SE.ArnoldiNeedB {state, input} =>
            driveAr (opM, SE.arnoldiStep state (SE.ArnoldiBResult input))
      val arSymRes = driveAr (opSym, SE.arnoldiInit arOpts D.f64)
      val refSym = SE.eigsh {
        k = 3, which = SE.LargestMag, tol = 1.0e~10, maxIter = 200,
        ncv = SOME 10, mode = SE.ModeRegular, seed = 0wx4321
      } {a = aSym, b = NONE}
      val arTop = sortRealList (List.map #re (T.toList (#values arSymRes)))
      val refTop = sortRealList (T.toList (#values refSym))
      val arDiff = List.foldl Real.max 0.0 (ListPair.map (fn (x, y) => Real.abs (x - y)) (arTop, refTop))
      val () = check ("Pure reverse-comm Arnoldi (symmetric) matches eigsh to <1e-8",
        #converged arSymRes andalso arDiff < 1.0e~8)

      val aGen = makeConvDiff2D (4, 0.4)
      val arGenOpts : SE.arnoldi_options = {
        n = 16, k = 3, which = SE.LR, symmetric = false, generalized = false,
        tol = 1.0e~9, maxIter = 200, ncv = SOME 10, sigma = NONE,
        seed = 0wx1234, limits = L.default
      }
      val arGenRes = driveAr (LO.fromSparse aGen, SE.arnoldiInit arGenOpts D.f64)
      val () = check ("Pure reverse-comm Arnoldi (general non-symmetric) converges",
        #converged arGenRes andalso T.size (#values arGenRes) = 3)
    in () end

  (* ---- 5. 16 MiB Fixed-Heap Bomb Guards (`SparseLimits.strict`) ---- *)

  fun testLimitBombs () : unit =
    let
      val aSmall = makePoisson2D 5
      val tightLim : L.t = {
        maxDim = 1000, maxNnz = 50, maxFactorNnz = 50,
        maxDenseBytes = IntInf.fromInt 1024, maxFormatBytes = IntInf.fromInt 1024,
        maxTensorRank = 4, maxBlockSize = 8
      }
      val () = expectSparseErr ("Schwarz overlap bomb rejected by SparseLimits", E.LimitExceeded,
        fn () => SP.setupSchwarz {
          numSubdomains = 10, overlap = 4, variant = SP.SchwarzAdditive,
          localSolver = SP.SchwarzLu, coarseCorrection = false, limits = tightLim
        } aSmall)
      val () = expectSparseErr ("FEAST oversized subspace bomb rejected by SparseLimits.strict", E.LimitExceeded,
        fn () => SE.feastInit {
          m0 = 5000, numNodes = 8, quadrature = SE.FeastGaussLegendre,
          linearSolver = SE.FeastDirectLu, tol = 1.0e~8, maxIter = 5,
          adaptive = false, seed = 0w1, limits = L.strict
        } {n = 10000, hermitian = true, generalized = false, contour = SE.FeastInterval {emin = 0.0, emax = 1.0}})
      val () = expectSparseErr ("Arnoldi oversized basis bomb rejected by SparseLimits.strict", E.LimitExceeded,
        fn () => SE.arnoldiInit {
          n = 100000, k = 100, which = SE.LM, symmetric = true, generalized = false,
          tol = 1.0e~8, maxIter = 10, ncv = SOME 200, sigma = NONE,
          seed = 0w1, limits = L.strict
        } D.f64)
      val () = expectSparseErr ("sparsePep companion dimension bomb rejected by tight limits", E.LimitExceeded,
        fn () => SE.sparsePep {
          k = 2, which = SE.LM, tol = 1.0e~8, maxIter = 10, ncv = NONE,
          solver = SE.PepShiftInvert {re = 0.0, im = 0.0}, seed = 0w1,
          limits = {maxDim = 10, maxNnz = 1000, maxFactorNnz = 1000,
                    maxDenseBytes = IntInf.fromInt 65536, maxFormatBytes = IntInf.fromInt 65536,
                    maxTensorRank = 4, maxBlockSize = 8}
        } [aSmall, aSmall, aSmall])
    in () end

  val tests =
    Test.describe "sparse/nag-pillar3"
      [Test.it "additive-and-restricted-schwarz" testAdditiveAndRestrictedSchwarz,
       Test.it "sparse-krylov-rev-parity-and-immutability" testSparseKrylovRev,
       Test.it "feast-hermitian-general-zolotarev-rev" testFeastEigensolver,
       Test.it "sparse-qep-pep-and-arnoldi-rev" testSparseQepPepAndArnoldi,
       Test.it "16mib-limit-bomb-guards" testLimitBombs]
end

structure NagSparseTestsMain =
  Main (struct val name = "sparse/nag-pillar3" val tests = NagSparseTests.tests end)
val () = NagSparseTestsMain.main ()
