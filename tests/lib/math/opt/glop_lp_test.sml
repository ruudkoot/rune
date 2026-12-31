(* libraries: test/unit math/opt tensor sparse *)
(* Comprehensive verification suite for Pillar 1 Milestone P1.M1 + OptCodec LP/SOL:
   - PrimalSimplex vs DualSimplex vs Ipm agreement, KKT residuals < 1e-8
   - Exact Farkas infeasibility rays & primal recession rays
   - Degeneracy handling & Klee-Minty deformed cube
   - Glop Sifting on wide LPs (m = 15, n = 250), plus wide infeasible/unbounded
   - Warm-start basis reuse (fewer iterations on perturbed RHS & perturbed objective)
     and graceful fallback on mismatched/rank-deficient bases
   - LP Block Decomposer (`decompose` & `solveDecomposed`) on multi-block optimal,
     infeasible, unbounded, and mixed infeasible+unbounded LPs
   - Expanded presolve/postsolve (doubleton, forcing, implied-free, duplicate rows/cols)
     and tall-LP dualizer
   - CPLEX `.lp` and `.sol` codecs (`parseLp`, `formatLp`, `parseSol`, `formatSol`),
     quadratic `[ ... ] / 2` round-trips, MILP/QP/LP round-trips, and limit bombs. *)
structure GlopLpTest =
struct
  val check = Expect.that
  val inf = Real.posInf
  val ninf = Real.negInf

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun expectsCode (label : string, expected : OptError.error_code, thunk : unit -> 'a) : unit =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle OptError.Error {code, ...} => SOME code
    in
      case got of
        SOME c => check (label ^ " (" ^ OptError.codeToString expected ^ ")", c = expected)
      | NONE => Expect.fail (label ^ ": expected OptError." ^ OptError.codeToString expected)
    end

  fun vec (xs : real list) : RealVector.vector = RealVector.fromList xs

  fun spMat (r : int, c : int, trips : (int * int * real) list) : SparseMat.f64 =
    SparseMat.fromTriplets TensorDtype.f64 {rows = r, cols = c, entries = trips}

  fun mkOpts (m : OptLp.method, pre : bool, sc : bool) : OptLp.options = {
    method = m,
    presolve = pre,
    scale = sc,
    crossover = false,
    tolFeas = 1.0e~9,
    tolOpt = 1.0e~9,
    tolGap = 1.0e~9,
    maxIter = 5000,
    refactorFreq = 40,
    limits = OptLimits.default
  }

  fun kktOk (tol : real, sol : OptLp.solution) : bool =
    #status sol = OptLp.Optimal andalso
    #primalRes sol < tol andalso
    #dualRes sol < tol andalso
    #dualityGap sol < tol

  (* Exact Farkas ray certificate verifier on original LP bounds *)
  fun checkFarkasCert (prob : OptLp.problem, rayOpt : RealVector.vector option) : bool =
    case rayOpt of
      NONE => false
    | SOME y =>
        let
          val (m, n) = SparseMat.shape (#a prob)
          fun normInfV v =
            let
              val len = RealVector.length v
              fun go (i, mx) =
                if i >= len then mx
                else go (i + 1, Real.max (mx, Real.abs (RealVector.sub (v, i))))
            in go (0, 0.0) end
          val ny = normInfV y
        in
          if RealVector.length y <> m orelse not (Real.isFinite ny) orelse ny <= 1.0e~12 then false
          else
            let
              val aty = if m = 0 orelse n = 0 then RealVector.tabulate (n, fn _ => 0.0)
                        else SparseMat.matVecTReal (#a prob, y)
              val tol = 1.0e~7 * ny
              val ok = ref true
              val h = ref 0.0
              fun rLoop i =
                if i >= m orelse not (!ok) then ()
                else
                  let val yi = RealVector.sub (y, i)
                  in
                    if yi > tol then
                      let val lo = RealVector.sub (#rowLower prob, i)
                      in if Real.isFinite lo then h := !h + yi * lo else ok := false end
                    else if yi < ~tol then
                      let val hi = RealVector.sub (#rowUpper prob, i)
                      in if Real.isFinite hi then h := !h + yi * hi else ok := false end
                    else ();
                    rLoop (i + 1)
                  end
              fun cLoop j =
                if j >= n orelse not (!ok) then ()
                else
                  let val vj = RealVector.sub (aty, j)
                  in
                    if vj > tol then
                      let val hi = RealVector.sub (#colUpper prob, j)
                      in if Real.isFinite hi then h := !h - vj * hi else ok := false end
                    else if vj < ~tol then
                      let val lo = RealVector.sub (#colLower prob, j)
                      in if Real.isFinite lo then h := !h - vj * lo else ok := false end
                    else ();
                    cLoop (j + 1)
                  end
            in
              rLoop 0;
              cLoop 0;
              !ok andalso !h > 1.0e~7 * ny
            end
        end

  (* Exact primal recession ray certificate verifier *)
  fun checkRecessionCert (prob : OptLp.problem, rayOpt : RealVector.vector option) : bool =
    case rayOpt of
      NONE => false
    | SOME d =>
        let
          val (m, n) = SparseMat.shape (#a prob)
          fun normInfV v =
            let
              val len = RealVector.length v
              fun go (i, mx) =
                if i >= len then mx
                else go (i + 1, Real.max (mx, Real.abs (RealVector.sub (v, i))))
            in go (0, 0.0) end
          val nd = normInfV d
        in
          if RealVector.length d <> n orelse not (Real.isFinite nd) orelse nd <= 1.0e~12 then false
          else
            let
              fun dotV (a, b) =
                let fun go (i, s) = if i >= n then s else go (i + 1, s + RealVector.sub (a, i) * RealVector.sub (b, i))
                in go (0, 0.0) end
              val cd = dotV (#c prob, d)
              val improving =
                case #sense prob of
                  OptLp.Minimize => cd < ~1.0e~7 * nd
                | OptLp.Maximize => cd > 1.0e~7 * nd
              val ad = if m = 0 orelse n = 0 then RealVector.tabulate (m, fn _ => 0.0)
                       else SparseMat.matVecReal (#a prob, d)
              val tol = 1.0e~6 * nd
              fun chkC j =
                if j >= n then true
                else
                  let
                    val dj = RealVector.sub (d, j)
                    val lo = RealVector.sub (#colLower prob, j)
                    val hi = RealVector.sub (#colUpper prob, j)
                  in
                    if dj > tol andalso Real.isFinite hi then false
                    else if dj < ~tol andalso Real.isFinite lo then false
                    else chkC (j + 1)
                  end
              fun chkR i =
                if i >= m then true
                else
                  let
                    val adi = RealVector.sub (ad, i)
                    val lo = RealVector.sub (#rowLower prob, i)
                    val hi = RealVector.sub (#rowUpper prob, i)
                  in
                    if adi > tol andalso Real.isFinite hi then false
                    else if adi < ~tol andalso Real.isFinite lo then false
                    else chkR (i + 1)
                  end
            in
              improving andalso chkC 0 andalso chkR 0
            end
        end

  (* ================================================================
     1. PrimalSimplex vs DualSimplex vs IPM, Rays, Degeneracy & Klee-Minty
     ================================================================ *)

  fun testPrimalVsDualVsIpm () : unit =
    let
      (* Refinery Blend LP (8 vars, 5 rows), known optimal = 2016.875 *)
      val lp1 : OptLp.problem = {
        sense = OptLp.Minimize,
        c = vec [12.0, 15.0, 10.0, 8.5, 14.0, 9.0, 11.5, 13.0],
        objOffset = 5.0,
        a = spMat (5, 8, [
          (0,0,1.0),(0,1,1.0),(0,2,1.0),(0,3,1.0),
          (1,4,1.0),(1,5,1.0),(1,6,1.0),(1,7,1.0),
          (2,0,0.04),(2,1,0.02),(2,2,0.05),(2,3,0.06),(2,4,0.03),(2,5,0.07),(2,6,0.02),(2,7,0.01),
          (3,0,0.90),(3,1,0.95),(3,2,0.85),(3,3,0.80),(3,4,0.92),(3,5,0.78),(3,6,0.94),(3,7,0.96),
          (4,0,1.0),(4,2,1.0),(4,4,1.0),(4,6,1.0)
        ]),
        rowLower = vec [100.0, 80.0, ninf, 160.0, ninf],
        rowUpper = vec [100.0, 80.0, 6.2, inf, 110.0],
        colLower = vec [5.0, 0.0, 0.0, 10.0, 0.0, 5.0, 0.0, 0.0],
        colUpper = vec [50.0, 60.0, 40.0, 50.0, 45.0, 35.0, 50.0, 40.0]
      }
      val sPr = OptLp.solve (mkOpts (OptLp.PrimalSimplex, true, true)) lp1
      val sPrNoPre = OptLp.solve (mkOpts (OptLp.PrimalSimplex, false, false)) lp1
      val sDu = OptLp.solve (mkOpts (OptLp.DualSimplex, true, true)) lp1
      val sIpm = OptLp.solve (mkOpts (OptLp.Ipm, true, true)) lp1
      val () = check ("LP1 PrimalSimplex optimal & KKT < 1e-8", kktOk (1.0e~8, sPr))
      val () = check ("LP1 PrimalSimplex (no presolve) optimal & KKT < 1e-8", kktOk (1.0e~8, sPrNoPre))
      val () = check ("LP1 Primal/Dual/IPM agree at 2021.875",
        approx (1.0e~7, #objVal sPr, 2021.875) andalso
        approx (1.0e~7, #objVal sPrNoPre, 2021.875) andalso
        approx (1.0e~7, #objVal sDu, 2021.875) andalso
        approx (1.0e~5, #objVal sIpm, 2021.875))

      (* Maximize LP with free variable, negative bounds, and ranged row *)
      val lpMax : OptLp.problem = {
        sense = OptLp.Maximize,
        c = vec [4.0, ~2.0, 3.0, 1.5],
        objOffset = ~10.0,
        a = spMat (3, 4, [
          (0,0,1.0),(0,1,1.0),(0,2,1.0),
          (1,0,2.0),(1,2,~1.0),(1,3,1.0),
          (2,1,~1.0),(2,3,2.0)
        ]),
        rowLower = vec [2.0, ~5.0, ninf],
        rowUpper = vec [10.0, 8.0, 6.0],
        colLower = vec [ninf, ~3.0, 0.0, ~2.0],
        colUpper = vec [inf, 5.0, 4.0, 5.0]
      }
      val mPr = OptLp.solve (mkOpts (OptLp.PrimalSimplex, false, true)) lpMax
      val mDu = OptLp.solve (mkOpts (OptLp.DualSimplex, false, true)) lpMax
      val mIpm = OptLp.solve (mkOpts (OptLp.Ipm, false, true)) lpMax
      val () = check ("Maximize free-var LP Primal/Dual/IPM agree",
        kktOk (1.0e~8, mPr) andalso kktOk (1.0e~8, mDu) andalso #status mIpm = OptLp.Optimal andalso
        approx (1.0e~7, #objVal mPr, #objVal mDu) andalso
        approx (1.0e~5, #objVal mPr, #objVal mIpm))

      (* Infeasible LP: verify exact Farkas ray from both PrimalSimplex and DualSimplex *)
      val lpInf : OptLp.problem = {
        sense = OptLp.Minimize,
        c = vec [2.0, 3.0, 1.0],
        objOffset = 0.0,
        a = spMat (3, 3, [
          (0,0,1.0),(0,1,1.0),(0,2,1.0),
          (1,0,2.0),(1,1,1.0),(1,2,0.5),
          (2,0,1.0),(2,1,2.0),(2,2,1.5)
        ]),
        rowLower = vec [ninf, 12.0, 10.0],
        rowUpper = vec [4.0, inf, inf],
        colLower = vec [0.0, 0.0, 0.0],
        colUpper = vec [inf, inf, inf]
      }
      val infPr = OptLp.solve (mkOpts (OptLp.PrimalSimplex, false, false)) lpInf
      val infDu = OptLp.solve (mkOpts (OptLp.DualSimplex, false, false)) lpInf
      val infPrPre = OptLp.solve (mkOpts (OptLp.PrimalSimplex, true, true)) lpInf
      val () = check ("Infeasible LP PrimalSimplex status + Farkas ray",
        #status infPr = OptLp.Infeasible andalso checkFarkasCert (lpInf, #infeasibleRay infPr))
      val () = check ("Infeasible LP DualSimplex status + Farkas ray",
        #status infDu = OptLp.Infeasible andalso checkFarkasCert (lpInf, #infeasibleRay infDu))
      val () = check ("Infeasible LP PrimalSimplex (presolve) status + Farkas ray",
        #status infPrPre = OptLp.Infeasible andalso checkFarkasCert (lpInf, #infeasibleRay infPrPre))

      (* Unbounded LP: verify exact recession ray from both PrimalSimplex and DualSimplex *)
      val lpUnb : OptLp.problem = {
        sense = OptLp.Minimize,
        c = vec [~3.0, ~1.0, 2.0],
        objOffset = 0.0,
        a = spMat (2, 3, [
          (0,0,1.0),(0,1,~2.0),(0,2,1.0),
          (1,0,~1.0),(1,1,1.0),(1,2,1.0)
        ]),
        rowLower = vec [ninf, ninf],
        rowUpper = vec [4.0, 5.0],
        colLower = vec [0.0, 0.0, 0.0],
        colUpper = vec [inf, inf, 10.0]
      }
      val unbPr = OptLp.solve (mkOpts (OptLp.PrimalSimplex, false, false)) lpUnb
      val unbDu = OptLp.solve (mkOpts (OptLp.DualSimplex, false, false)) lpUnb
      val () = check ("Unbounded LP PrimalSimplex status + recession ray",
        #status unbPr = OptLp.Unbounded andalso checkRecessionCert (lpUnb, #unboundedRay unbPr))
      val () = check ("Unbounded LP DualSimplex status + recession ray",
        #status unbDu = OptLp.Unbounded andalso checkRecessionCert (lpUnb, #unboundedRay unbDu))

      (* Classic Beale cycling degenerate LP:
         min -0.75 x0 + 20 x1 - 0.5 x2 + 6 x3
         s.t. 0.25 x0 - 8 x1 - x2 + 9 x3 <= 0
              0.5  x0 - 12 x1 - 0.5 x2 + 3 x3 <= 0
              x2 <= 1, x >= 0
         Optimal objective = -1.25 at x = [1, 0, 1, 0]. *)
      val lpBeale : OptLp.problem = {
        sense = OptLp.Minimize,
        c = vec [~0.75, 20.0, ~0.5, 6.0],
        objOffset = 0.0,
        a = spMat (3, 4, [
          (0,0,0.25),(0,1,~8.0),(0,2,~1.0),(0,3,9.0),
          (1,0,0.5),(1,1,~12.0),(1,2,~0.5),(1,3,3.0),
          (2,2,1.0)
        ]),
        rowLower = vec [ninf, ninf, ninf],
        rowUpper = vec [0.0, 0.0, 1.0],
        colLower = vec [0.0, 0.0, 0.0, 0.0],
        colUpper = vec [inf, inf, inf, inf]
      }
      val bPr = OptLp.solve (mkOpts (OptLp.PrimalSimplex, false, false)) lpBeale
      val bDu = OptLp.solve (mkOpts (OptLp.DualSimplex, false, false)) lpBeale
      val () = check ("Beale degenerate LP PrimalSimplex converges to -1.25 without cycling",
        kktOk (1.0e~8, bPr) andalso approx (1.0e~7, #objVal bPr, ~1.25))
      val () = check ("Beale degenerate LP DualSimplex agrees at -1.25",
        kktOk (1.0e~8, bDu) andalso approx (1.0e~7, #objVal bDu, ~1.25))

      (* Klee-Minty deformed cube (n = 8, eps = 0.25):
         max sum_{j=0}^{n-1} 2^{n-1-j} x_j  (or max x_{n-1})
         s.t. 0 <= x_0 <= 1, eps * x_{i-1} <= x_i <= 1 - eps * x_{i-1}  (wait: standard Klee-Minty:
              2 * sum_{j < i} 2^{i-1-j} x_j + x_i <= 5^i for i = 0..n-1, x >= 0,
              max sum_{j=0}^{n-1} 2^{n-1-j} x_j => exact opt = 5^{n-1}!) *)
      val nKm = 8
      fun powReal (b : real, k : int) : real =
        if k <= 0 then 1.0 else b * powReal (b, k - 1)
      val kmTrips =
        let
          fun rowLoop (i, acc) =
            if i >= nKm then acc
            else
              let
                fun colLoop (j, a2) =
                  if j > i then a2
                  else if j = i then colLoop (j + 1, (i, j, 1.0) :: a2)
                  else colLoop (j + 1, (i, j, 2.0 * powReal (2.0, i - 1 - j)) :: a2)
              in rowLoop (i + 1, colLoop (0, acc)) end
        in rowLoop (0, []) end
      val lpKm : OptLp.problem = {
        sense = OptLp.Maximize,
        c = RealVector.tabulate (nKm, fn j => powReal (2.0, nKm - 1 - j)),
        objOffset = 0.0,
        a = spMat (nKm, nKm, kmTrips),
        rowLower = RealVector.tabulate (nKm, fn _ => ninf),
        rowUpper = RealVector.tabulate (nKm, fn i => powReal (5.0, i)),
        colLower = RealVector.tabulate (nKm, fn _ => 0.0),
        colUpper = RealVector.tabulate (nKm, fn _ => inf)
      }
      val kmExpected = powReal (5.0, nKm - 1) (* 78125.0 *)
      val kmPr = OptLp.solve (mkOpts (OptLp.PrimalSimplex, false, true)) lpKm
      val kmDu = OptLp.solve (mkOpts (OptLp.DualSimplex, false, true)) lpKm
      val () = check ("Klee-Minty n=8 PrimalSimplex solves cleanly to 5^7 = 78125",
        kktOk (1.0e~6, kmPr) andalso approx (1.0e~5, #objVal kmPr, kmExpected) andalso #iterations kmPr < 100)
      val () = check ("Klee-Minty n=8 DualSimplex agrees at 78125",
        kktOk (1.0e~6, kmDu) andalso approx (1.0e~5, #objVal kmDu, kmExpected))
    in
      ()
    end

  (* ================================================================
     2. Glop Sifting on Wide LPs (m = 15, n = 250)
     ================================================================ *)

  fun testSifting () : unit =
    let
      val m = 15
      val n = 250
      (* Deterministic pseudo-random sparse wide LP with bounded & shifted variables *)
      val trips =
        let
          fun colLoop (j, acc) =
            if j >= n then acc
            else
              let
                val r1 = (j * 7 + 3) mod m
                val r2 = (j * 13 + 5) mod m
                val r3 = (j * 19 + 11) mod m
                val v1 = 0.5 + Real.fromInt ((j * 11 + 1) mod 9) * 0.25
                val v2 = 0.3 + Real.fromInt ((j * 17 + 2) mod 7) * 0.2
                val v3 = ~0.2 + Real.fromInt ((j * 23 + 4) mod 6) * 0.15
                val a1 = (r1, j, v1) :: acc
                val a2 = if r2 <> r1 then (r2, j, v2) :: a1 else a1
                val a3 = if r3 <> r1 andalso r3 <> r2 then (r3, j, v3) :: a2 else a2
              in colLoop (j + 1, a3) end
        in colLoop (0, []) end
      val cVec = RealVector.tabulate (n, fn j =>
        let val base = Real.fromInt (((j * 37 + 13) mod 101) - 45) * 0.35
        in base end)
      val rL = RealVector.tabulate (m, fn i => if i mod 3 = 0 then 2.0 else ninf)
      val rU = RealVector.tabulate (m, fn i => 18.0 + Real.fromInt (i * 2))
      val cL = RealVector.tabulate (n, fn j => if j mod 25 = 0 then 0.2 else 0.0)
      val cU = RealVector.tabulate (n, fn j => 3.0 + Real.fromInt (j mod 5))
      val wideLp : OptLp.problem = {
        sense = OptLp.Minimize,
        c = cVec,
        objOffset = 1.5,
        a = spMat (m, n, trips),
        rowLower = rL,
        rowUpper = rU,
        colLower = cL,
        colUpper = cU
      }
      val sSift = OptLp.solve (mkOpts (OptLp.Sifting, false, true)) wideLp
      val sDual = OptLp.solve (mkOpts (OptLp.DualSimplex, false, true)) wideLp
      val sPrimal = OptLp.solve (mkOpts (OptLp.PrimalSimplex, false, true)) wideLp
      val () = check ("Wide LP (15x250) Sifting optimal & KKT < 1e-8", kktOk (1.0e~8, sSift))
      val () = check ("Wide LP (15x250) Sifting matches DualSimplex & PrimalSimplex",
        kktOk (1.0e~8, sDual) andalso kktOk (1.0e~8, sPrimal) andalso
        approx (1.0e~7, #objVal sSift, #objVal sDual) andalso
        approx (1.0e~7, #objVal sSift, #objVal sPrimal))

      (* Wide infeasible LP: Farkas pricing in Sifting proves infeasibility *)
      val wideInf : OptLp.problem = {
        sense = OptLp.Minimize,
        c = RealVector.tabulate (80, fn j => Real.fromInt (j + 1)),
        objOffset = 0.0,
        a = spMat (4, 80,
          List.tabulate (80, fn j => (0, j, 1.0)) @
          List.tabulate (80, fn j => (1, j, 1.0)) @
          List.tabulate (80, fn j => (2, j, Real.fromInt (1 + j mod 3))) @
          List.tabulate (80, fn j => (3, j, 0.5))),
        rowLower = vec [ninf, 10.0, ninf, ninf],
        rowUpper = vec [5.0, inf, 100.0, 100.0],
        colLower = RealVector.tabulate (80, fn _ => 0.0),
        colUpper = RealVector.tabulate (80, fn _ => 10.0)
      }
      val sWideInf = OptLp.solve (mkOpts (OptLp.Sifting, false, false)) wideInf
      val () = check ("Wide infeasible LP Sifting detects Infeasible + Farkas ray",
        #status sWideInf = OptLp.Infeasible andalso checkFarkasCert (wideInf, #infeasibleRay sWideInf))

      (* Wide unbounded LP: Sifting detects Unbounded + recession ray *)
      val wideUnb : OptLp.problem = {
        sense = OptLp.Minimize,
        c = RealVector.tabulate (80, fn j => if j = 65 then ~5.0 else 1.0),
        objOffset = 0.0,
        a = spMat (4, 80,
          List.tabulate (80, fn j => (j mod 4, j, if j = 65 then ~1.0 else 1.0))),
        rowLower = vec [ninf, ninf, ninf, ninf],
        rowUpper = vec [10.0, 10.0, 10.0, 10.0],
        colLower = RealVector.tabulate (80, fn _ => 0.0),
        colUpper = RealVector.tabulate (80, fn _ => inf)
      }
      val sWideUnb = OptLp.solve (mkOpts (OptLp.Sifting, false, false)) wideUnb
      val () = check ("Wide unbounded LP Sifting detects Unbounded + recession ray",
        #status sWideUnb = OptLp.Unbounded andalso checkRecessionCert (wideUnb, #unboundedRay sWideUnb))
    in
      ()
    end

  (* ================================================================
     3. Warm-Start Basis Reuse & Graceful Crash Fallback
     ================================================================ *)

  fun testWarmStart () : unit =
    let
      val m = 12
      val n = 28
      val trips =
        let
          fun go (j, acc) =
            if j >= n then acc
            else
              let
                val r1 = j mod m
                val r2 = (j * 5 + 1) mod m
                val r3 = (j * 7 + 3) mod m
                val a1 = (r1, j, 1.0 + Real.fromInt (j mod 4) * 0.4) :: acc
                val a2 = if r2 <> r1 then (r2, j, 0.7 + Real.fromInt (j mod 3) * 0.3) :: a1 else a1
                val a3 = if r3 <> r1 andalso r3 <> r2 then (r3, j, 0.4) :: a2 else a2
              in go (j + 1, a3) end
        in go (0, []) end
      val baseProb : OptLp.problem = {
        sense = OptLp.Maximize,
        c = RealVector.tabulate (n, fn j => 3.0 + Real.fromInt ((j * 17 + 5) mod 23) * 0.5),
        objOffset = 0.0,
        a = spMat (m, n, trips),
        rowLower = RealVector.tabulate (m, fn _ => ninf),
        rowUpper = RealVector.tabulate (m, fn i => 20.0 + Real.fromInt (i * 3)),
        colLower = RealVector.tabulate (n, fn _ => 0.0),
        colUpper = RealVector.tabulate (n, fn _ => 15.0)
      }
      val baseOpts = mkOpts (OptLp.DualSimplex, false, true)
      val baseSol = OptLp.solve baseOpts baseProb
      val () = check ("WarmStart base LP optimal", kktOk (1.0e~8, baseSol))
      val wb : OptLp.warm_basis = {colStatus = #colStatus baseSol, rowStatus = #rowStatus baseSol}

      (* Perturbed RHS: warm DualSimplex & Auto take strictly fewer iterations than cold *)
      val rhsProb : OptLp.problem = {
        sense = #sense baseProb,
        c = #c baseProb,
        objOffset = 0.0,
        a = #a baseProb,
        rowLower = #rowLower baseProb,
        rowUpper = RealVector.tabulate (m, fn i =>
          RealVector.sub (#rowUpper baseProb, i) + (if i = 2 then ~1.5 else if i = 7 then 1.0 else 0.0)),
        colLower = #colLower baseProb,
        colUpper = #colUpper baseProb
      }
      val coldRhs = OptLp.solve baseOpts rhsProb
      val warmRhsDu = OptLp.solveWarmStart baseOpts (SOME wb) rhsProb
      val warmRhsAuto = OptLp.solveWarmStart (mkOpts (OptLp.Auto, true, true)) (SOME wb) rhsProb
      val () = check ("WarmStart perturbed RHS DualSimplex optimal & matches cold",
        kktOk (1.0e~8, warmRhsDu) andalso approx (1.0e~7, #objVal warmRhsDu, #objVal coldRhs))
      val () = check ("WarmStart perturbed RHS takes fewer iterations than cold",
        #iterations warmRhsDu < #iterations coldRhs)
      val () = check ("WarmStart perturbed RHS Auto matches & uses warm basis",
        kktOk (1.0e~8, warmRhsAuto) andalso approx (1.0e~7, #objVal warmRhsAuto, #objVal coldRhs) andalso
        #iterations warmRhsAuto < #iterations coldRhs)

      (* Perturbed objective: warm PrimalSimplex & Auto take strictly fewer iterations than cold *)
      val objProb : OptLp.problem = {
        sense = #sense baseProb,
        c = RealVector.tabulate (n, fn j =>
          RealVector.sub (#c baseProb, j) + (if j = 4 then 1.2 else if j = 11 then ~0.8 else 0.0)),
        objOffset = 0.0,
        a = #a baseProb,
        rowLower = #rowLower baseProb,
        rowUpper = #rowUpper baseProb,
        colLower = #colLower baseProb,
        colUpper = #colUpper baseProb
      }
      val prOpts = mkOpts (OptLp.PrimalSimplex, false, true)
      val coldObj = OptLp.solve prOpts objProb
      val warmObjPr = OptLp.solveWarmStart prOpts (SOME wb) objProb
      val warmObjAuto = OptLp.solveWarmStart (mkOpts (OptLp.Auto, true, true)) (SOME wb) objProb
      val () = check ("WarmStart perturbed objective PrimalSimplex matches cold & fewer iterations",
        kktOk (1.0e~8, warmObjPr) andalso approx (1.0e~7, #objVal warmObjPr, #objVal coldObj) andalso
        #iterations warmObjPr < #iterations coldObj)
      val () = check ("WarmStart perturbed objective Auto matches cold & fewer iterations",
        kktOk (1.0e~8, warmObjAuto) andalso approx (1.0e~7, #objVal warmObjAuto, #objVal coldObj) andalso
        #iterations warmObjAuto < #iterations coldObj)

      (* Graceful fallback on NONE, dimension mismatch, and rank-deficient warm basis *)
      val solNone = OptLp.solveWarmStart baseOpts NONE baseProb
      val badDimWb : OptLp.warm_basis = {
        colStatus = Vector.fromList [OptLp.Basic],
        rowStatus = Vector.fromList [OptLp.Basic]
      }
      val solBadDim = OptLp.solveWarmStart baseOpts (SOME badDimWb) baseProb
      val allBasicWb : OptLp.warm_basis = {
        colStatus = Vector.tabulate (n, fn _ => OptLp.Basic),
        rowStatus = Vector.tabulate (m, fn _ => OptLp.AtLower)
      }
      val solBadRank = OptLp.solveWarmStart prOpts (SOME allBasicWb) baseProb
      val () = check ("WarmStart NONE / dim-mismatch / rank-deficient fallback cleanly",
        kktOk (1.0e~8, solNone) andalso approx (1.0e~7, #objVal solNone, #objVal baseSol) andalso
        kktOk (1.0e~8, solBadDim) andalso approx (1.0e~7, #objVal solBadDim, #objVal baseSol) andalso
        kktOk (1.0e~8, solBadRank) andalso approx (1.0e~7, #objVal solBadRank, #objVal baseSol))
    in
      ()
    end

  (* ================================================================
     4. LP Block Decomposer (`decompose` & `solveDecomposed`)
     ================================================================ *)

  fun testDecomposer () : unit =
    let
      (* Interleaved 3-block LP + 1 isolated variable (col 6):
         Block A: cols {0, 3}, rows {0, 2}: max 3 x0 + 2 x3 s.t. 2 x0 + x3 <= 100, x0 + x3 <= 80 -> opt 180 (x0=20, x3=60)
         Block B: cols {1, 4}, rows {1, 3}: max 5 x1 + 4 x4 s.t. x1 + x4 <= 10, 2 x1 + x4 <= 14 -> opt 44 (x1=4, x4=6)
         Block C: cols {2, 5}, rows {4}:    max 2 x2 + 6 x5 s.t. x2 + 2 x5 <= 8, x2,x5 >= 0 -> opt 24 (x2=0, x5=4)
         Isolated col 6: max 3 x6, 0 <= x6 <= 2 -> opt 6 (x6=2)
         objOffset = 10 -> total opt = 180 + 44 + 24 + 6 + 10 = 264.0 *)
      val multiProb : OptLp.problem = {
        sense = OptLp.Maximize,
        c = vec [3.0, 5.0, 2.0, 2.0, 4.0, 6.0, 3.0],
        objOffset = 10.0,
        a = spMat (5, 7, [
          (0,0,2.0),(0,3,1.0),
          (1,1,1.0),(1,4,1.0),
          (2,0,1.0),(2,3,1.0),
          (3,1,2.0),(3,4,1.0),
          (4,2,1.0),(4,5,2.0)
        ]),
        rowLower = vec [ninf, ninf, ninf, ninf, ninf],
        rowUpper = vec [100.0, 10.0, 80.0, 14.0, 8.0],
        colLower = vec [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
        colUpper = vec [inf, inf, inf, inf, inf, inf, 2.0]
      }
      val {blocks} = OptLp.decompose multiProb
      val () = check ("decompose finds 4 independent components (3 blocks + 1 isolated col)",
        List.length blocks = 4)
      val opts = mkOpts (OptLp.PrimalSimplex, true, true)
      val sDecomp = OptLp.solveDecomposed opts multiProb
      val sMono = OptLp.solve opts multiProb
      val () = check ("solveDecomposed optimal, KKT < 1e-8, matches monolithic 264.0",
        kktOk (1.0e~8, sDecomp) andalso
        approx (1.0e~7, #objVal sDecomp, 264.0) andalso
        approx (1.0e~7, #objVal sDecomp, #objVal sMono) andalso
        approx (1.0e~7, RealVector.sub (#x sDecomp, 0), 20.0) andalso
        approx (1.0e~7, RealVector.sub (#x sDecomp, 3), 60.0) andalso
        approx (1.0e~7, RealVector.sub (#x sDecomp, 1), 4.0) andalso
        approx (1.0e~7, RealVector.sub (#x sDecomp, 4), 6.0) andalso
        approx (1.0e~7, RealVector.sub (#x sDecomp, 5), 4.0) andalso
        approx (1.0e~7, RealVector.sub (#x sDecomp, 6), 2.0))

      (* Multi-block where Block 1 is Unbounded and Block 2 is Infeasible -> MUST return Infeasible + Farkas ray *)
      val mixInfProb : OptLp.problem = {
        sense = OptLp.Minimize,
        c = vec [~1.0, ~1.0, 1.0, 1.0],
        objOffset = 0.0,
        a = spMat (3, 4, [
          (0,0,1.0),(0,1,~1.0),
          (1,2,1.0),(1,3,1.0),
          (2,2,1.0),(2,3,1.0)
        ]),
        rowLower = vec [ninf, ninf, 8.0],
        rowUpper = vec [2.0, 3.0, inf],
        colLower = vec [0.0, 0.0, 0.0, 0.0],
        colUpper = vec [inf, inf, inf, inf]
      }
      val sMixInf = OptLp.solveDecomposed (mkOpts (OptLp.DualSimplex, false, false)) mixInfProb
      val () = check ("solveDecomposed Infeasible dominates Unbounded + exact Farkas ray",
        #status sMixInf = OptLp.Infeasible andalso checkFarkasCert (mixInfProb, #infeasibleRay sMixInf))

      (* Multi-block where Block 1 is Optimal and Block 2 is Unbounded -> Unbounded + exact recession ray *)
      val mixUnbProb : OptLp.problem = {
        sense = OptLp.Minimize,
        c = vec [1.0, 2.0, ~2.0, ~1.0],
        objOffset = 0.0,
        a = spMat (2, 4, [
          (0,0,1.0),(0,1,1.0),
          (1,2,1.0),(1,3,~2.0)
        ]),
        rowLower = vec [4.0, ninf],
        rowUpper = vec [10.0, 3.0],
        colLower = vec [0.0, 0.0, 0.0, 0.0],
        colUpper = vec [5.0, 5.0, inf, inf]
      }
      val sMixUnb = OptLp.solveDecomposed (mkOpts (OptLp.PrimalSimplex, false, false)) mixUnbProb
      val () = check ("solveDecomposed propagates Unbounded + exact recession ray",
        #status sMixUnb = OptLp.Unbounded andalso checkRecessionCert (mixUnbProb, #unboundedRay sMixUnb))
    in
      ()
    end

  (* ================================================================
     5. Expanded Presolve (Doubleton, Forcing, Implied-Free, Duplicates)
        & Tall-LP Dualizer
     ================================================================ *)

  fun testExpandedPresolve () : unit =
    let
      (* Constructed LP exercising ALL presolve reductions simultaneously:
         - x0, x1 coupled by doubleton equality row 0: x0 + 2 x1 = 10  (0 <= x0 <= 12, 0 <= x1 <= 6)
         - x2, x3 forced by forcing row 1: x2 + x3 <= 0  (0 <= x2 <= 5, 0 <= x3 <= 5, c2 = -4, c3 = 2)
         - x4 implied-free column singleton in equality row 2: x4 + x1 + x5 = 20  (-inf < x4 < inf)
         - Duplicate parallel rows 3 and 4: x5 + 2 x6 <= 14  and  2 x5 + 4 x6 <= 20 (row 4 is tighter: <= 10!)
         - Duplicate parallel columns x6 and x7: identical column [0,0,0,2,4,1] scaled by 2, c7 = 2 c6!
         - Row 5 couples x0, x5, x6, x7: x0 + x5 + x6 + 2 x7 >= 8
         - Row 6 empty feasible row: 0 <= 0 <= 5
         - Row 7 singleton row: 3 x5 <= 18
         - x8 fixed variable: x8 = 3 *)
      val psProb : OptLp.problem = {
        sense = OptLp.Minimize,
        c = vec [2.0, 1.0, ~4.0, 2.0, 0.5, ~3.0, ~2.0, ~4.0, 5.0],
        objOffset = 0.0,
        a = spMat (8, 9, [
          (0,0,1.0),(0,1,2.0),
          (1,2,1.0),(1,3,1.0),
          (2,4,1.0),(2,1,1.0),(2,5,1.0),
          (3,5,1.0),(3,6,2.0),(3,7,4.0),
          (4,5,2.0),(4,6,4.0),(4,7,8.0),
          (5,0,1.0),(5,5,1.0),(5,6,1.0),(5,7,2.0),(5,8,1.0),
          (7,5,3.0)
        ]),
        rowLower = vec [10.0, ninf, 20.0, ninf, ninf, 8.0, 0.0, ninf],
        rowUpper = vec [10.0, 0.0, 20.0, 14.0, 20.0, inf, 5.0, 18.0],
        colLower = vec [0.0, 0.0, 0.0, 0.0, ninf, 0.0, 0.0, 0.0, 3.0],
        colUpper = vec [12.0, 6.0, 5.0, 5.0, inf, 10.0, 4.0, 3.0, 3.0]
      }
      val sPreDu = OptLp.solve (mkOpts (OptLp.DualSimplex, true, true)) psProb
      val sPrePr = OptLp.solve (mkOpts (OptLp.PrimalSimplex, true, true)) psProb
      val sNoPre = OptLp.solve (mkOpts (OptLp.DualSimplex, false, false)) psProb
      val () = check ("Expanded presolve eliminates >= 5 rows and >= 5 cols",
        #presolveElimRows sPreDu >= 5 andalso #presolveElimCols sPreDu >= 5)
      val () = check ("Expanded presolve DualSimplex exact postsolve KKT < 1e-8 & matches unpresolved",
        kktOk (1.0e~8, sPreDu) andalso kktOk (1.0e~8, sNoPre) andalso
        approx (1.0e~7, #objVal sPreDu, #objVal sNoPre))
      val () = check ("Expanded presolve PrimalSimplex exact postsolve KKT < 1e-8 & matches unpresolved",
        kktOk (1.0e~8, sPrePr) andalso
        approx (1.0e~7, #objVal sPrePr, #objVal sNoPre))

      (* Tall LP (m = 48, n = 5) exercising automatic dualizer under Auto + presolve *)
      val mTall = 48
      val nTall = 5
      val tallTrips =
        let
          fun rowLoop (i, acc) =
            if i >= mTall then acc
            else
              let
                fun colLoop (j, a2) =
                  if j >= nTall then a2
                  else
                    let val v = Real.fromInt (((i * 7 + j * 13 + 3) mod 11) + 1) * 0.25
                    in colLoop (j + 1, (i, j, v) :: a2) end
              in rowLoop (i + 1, colLoop (0, acc)) end
        in rowLoop (0, []) end
      val tallLp : OptLp.problem = {
        sense = OptLp.Maximize,
        c = vec [4.0, 3.0, 5.0, 2.5, 3.5],
        objOffset = 0.0,
        a = spMat (mTall, nTall, tallTrips),
        rowLower = RealVector.tabulate (mTall, fn _ => ninf),
        rowUpper = RealVector.tabulate (mTall, fn i => 10.0 + Real.fromInt (i mod 9)),
        colLower = vec [0.0, 0.0, 0.0, 0.0, 0.0],
        colUpper = vec [20.0, 20.0, 20.0, 20.0, 20.0]
      }
      val sTallAuto = OptLp.solve (mkOpts (OptLp.Auto, true, true)) tallLp
      val sTallRef = OptLp.solve (mkOpts (OptLp.DualSimplex, false, true)) tallLp
      val () = check ("Tall LP (48x5) Auto dualizer agrees with direct solve & KKT < 1e-8",
        kktOk (1.0e~8, sTallAuto) andalso kktOk (1.0e~8, sTallRef) andalso
        approx (1.0e~7, #objVal sTallAuto, #objVal sTallRef))
    in
      ()
    end

  (* ================================================================
     6. CPLEX `.lp` & `.sol` Codecs + Round-Trips + Limit Bombs
     ================================================================ *)

  fun testLpSolCodecs () : unit =
    let
      (* LP + MILP parsing with comments, s.t., unnamed & named rows, Bounds, Generals, Binaries *)
      val lpText = String.concatWith "\n" [
        "\\ Production MILP benchmark",
        "Maximize",
        "  profit: 5 x1 + 4 x2 - 1.5 x3 + 2",
        "s.t.",
        "  cap1: 2 x1 + x2 <= 20",
        "  x1 + 2 x2 - x3 <= 18",
        "  bal: x1 + x2 + x3 >= 4",
        "  fixc: x4 = 3",
        "Bounds",
        "  0 <= x1 <= 10",
        "  -inf <= x3 <= 5",
        "  x4 free",
        "Generals",
        "  x1",
        "Binaries",
        "  x2",
        "End"
      ]
      val m1 = OptCodec.parseLp OptLimits.default lpText
      val sum1 = OptModel.summary m1
      val () = check ("parseLp extracts MILP counts & sense",
        #sense sum1 = OptLp.Maximize andalso
        #numVars sum1 = 4 andalso
        #numLinCons sum1 = 4 andalso
        #numIntVars sum1 = 1 andalso
        #numBinVars sum1 = 1 andalso
        #problemClass sum1 = OptModel.ClassMilp)

      (* Round-trip formatLp -> parseLp -> solve *)
      val fmt1 = OptCodec.formatLp m1
      val m1Rt = OptCodec.parseLp OptLimits.default fmt1
      val sol1 = OptModel.solve m1
      val sol1Rt = OptModel.solve m1Rt
      val () = check ("parseLp/formatLp MILP round-trip solves identically",
        #status sol1 = OptLp.Optimal andalso #status sol1Rt = OptLp.Optimal andalso
        approx (1.0e~6, #objVal sol1, #objVal sol1Rt))

      (* Convex QP with [ ... ] / 2 quadratic objective (diagonal + off-diagonal cross term):
         min -2 x - 6 y + [ 2 x^2 - 2 x * y + 4 y^2 ] / 2
             = -2 x - 6 y + x^2 - x y + 2 y^2
         s.t. x + y <= 2, -x + 2 y <= 2, 2 x + y <= 3, x >= 0, y >= 0
         Unconstrained stationary point: 2x - y = 2, -x + 4y = 6 -> x = 2, y = 2 (infeasible).
         Active constraint x + y = 2 -> substitute y = 2 - x:
           f(x) = -2x - 6(2-x) + x^2 - x(2-x) + 2(2-x)^2 = 4x^2 - 6x - 4 -> min at x = 0.75, y = 1.25?
           Wait: check constraints at (0.75, 1.25): -0.75 + 2.5 = 1.75 <= 2, 1.5 + 1.25 = 2.75 <= 3 -> feasible!
           Check obj: -1.5 - 7.5 + 0.5625 - 0.9375 + 3.125 = -6.25! *)
      val qpLpText = String.concatWith "\n" [
        "Minimize",
        "  obj: - 2 x - 6 y + [ 2 x ^ 2 - 2 x * y + 4 y ^ 2 ] / 2",
        "Subject To",
        "  c1: x + y <= 2",
        "  c2: - x + 2 y <= 2",
        "  c3: 2 x + y <= 3",
        "End"
      ]
      val mQp = OptCodec.parseLp OptLimits.default qpLpText
      val sQp = OptModel.solve mQp
      val fmtQp = OptCodec.formatLp mQp
      val mQpRt = OptCodec.parseLp OptLimits.default fmtQp
      val sQpRt = OptModel.solve mQpRt
      val () = check ("parseLp/formatLp QP [ ... ] / 2 exact objective -6.25 & round-trip",
        OptModel.classify mQp = OptModel.ClassQp andalso
        #status sQp = OptLp.Optimal andalso #status sQpRt = OptLp.Optimal andalso
        approx (1.0e~6, #objVal sQp, ~6.25) andalso
        approx (1.0e~6, #objVal sQpRt, ~6.25))

      (* Ranged constraint & negative-bound LP round-trip *)
      val mRng =
        OptModel.addLinCon {name = "rng1", coeffs = [(0, 1.0), (1, 1.0)], lower = 2.0, upper = 5.0}
          (OptModel.setLinObj {coeffs = vec [3.0, 1.0], offset = 4.0}
            (OptModel.addVars {count = 2, names = SOME ["u", "v"], lower = ~1.0, upper = 4.0, kind = OptModel.Continuous}
              (OptModel.withName ("ranged_lp", OptModel.empty ()))))
      val sRng1 = OptModel.solve mRng
      val sRng2 = OptModel.solve (OptCodec.parseLp OptLimits.default (OptCodec.formatLp mRng))
      val () = check ("formatLp/parseLp ranged constraint round-trip agrees",
        #status sRng1 = OptLp.Optimal andalso #status sRng2 = OptLp.Optimal andalso
        approx (1.0e~7, #objVal sRng1, #objVal sRng2))

      (* formatLp rejects SOCP with UnsupportedProblemClass *)
      val socModel =
        OptModel.addSocCon {
          name = "soc0", kind = OptModel.StandardSoc,
          a = spMat (2, 2, [(0,0,1.0),(1,1,1.0)]),
          b = vec [0.0, 0.0]
        } (OptModel.addVars {count = 2, names = NONE, lower = ninf, upper = inf, kind = OptModel.Continuous}
            (OptModel.empty ()))
      val () = expectsCode ("formatLp rejects SOCP", OptError.UnsupportedProblemClass,
        fn () => OptCodec.formatLp socModel)

      (* .sol format & parse round-trip *)
      val solRec = {objVal = SOME 180.25, values = [("x0", 20.0), ("x1", 60.5), ("x2", ~3.25)]}
      val solTxt = OptCodec.formatSol solRec
      val solParsed = OptCodec.parseSol OptLimits.default solTxt
      val () = check ("formatSol/parseSol round-trip exact",
        (case #objVal solParsed of SOME v => approx (1.0e~12, v, 180.25) | NONE => false) andalso
        List.length (#values solParsed) = 3 andalso
        (case #values solParsed of
           [(n0, v0), (n1, v1), (n2, v2)] =>
             n0 = "x0" andalso approx (1.0e~12, v0, 20.0) andalso
             n1 = "x1" andalso approx (1.0e~12, v1, 60.5) andalso
             n2 = "x2" andalso approx (1.0e~12, v2, ~3.25)
         | _ => false))

      (* .sol comment objective header parsing *)
      val solCmt = "# Solution file\n# Objective value = -42.5\na 1.0\nb = 2.5\n"
      val solCmtParsed = OptCodec.parseSol OptLimits.default solCmt
      val () = check ("parseSol parses comment objective header and '=' syntax",
        (case #objVal solCmtParsed of SOME v => approx (1.0e~12, v, ~42.5) | NONE => false) andalso
        List.length (#values solCmtParsed) = 2)

      (* Limit bomb guards & malformed input errors *)
      val tinyLim : OptLimits.t = {
        maxVars = 2, maxCons = 1, maxNnz = 2, maxSdpDim = 4,
        maxIter = 10, maxFuncEvals = 10, maxBbNodes = 10,
        maxBytes = IntInf.fromInt 24
      }
      val () = expectsCode ("parseLp maxBytes bomb", OptError.LimitExceeded,
        fn () => OptCodec.parseLp tinyLim "Minimize\n x1 + x2 + x3\nSubject To\n x1 <= 1\nEnd\n")
      val () = expectsCode ("parseLp maxVars bomb", OptError.LimitExceeded,
        fn () => OptCodec.parseLp {
          maxVars = 2, maxCons = 10, maxNnz = 10, maxSdpDim = 4,
          maxIter = 10, maxFuncEvals = 10, maxBbNodes = 10, maxBytes = IntInf.fromInt 1000
        } "Minimize\n x1 + x2 + x3\nEnd\n")
      val () = expectsCode ("parseLp maxCons bomb", OptError.LimitExceeded,
        fn () => OptCodec.parseLp {
          maxVars = 10, maxCons = 1, maxNnz = 10, maxSdpDim = 4,
          maxIter = 10, maxFuncEvals = 10, maxBbNodes = 10, maxBytes = IntInf.fromInt 1000
        } "Minimize\n x1\nSubject To\n c1: x1 <= 1\n c2: x1 >= 0\nEnd\n")
      val () = expectsCode ("parseLp maxNnz bomb", OptError.LimitExceeded,
        fn () => OptCodec.parseLp {
          maxVars = 10, maxCons = 10, maxNnz = 2, maxSdpDim = 4,
          maxIter = 10, maxFuncEvals = 10, maxBbNodes = 10, maxBytes = IntInf.fromInt 1000
        } "Minimize\n x1\nSubject To\n c1: x1 + x2 + x3 <= 1\nEnd\n")
      val () = expectsCode ("parseLp rejects missing objective", OptError.CodecError,
        fn () => OptCodec.parseLp OptLimits.default "Subject To\n x1 <= 1\nEnd\n")
      val () = expectsCode ("parseSol maxBytes bomb", OptError.LimitExceeded,
        fn () => OptCodec.parseSol tinyLim "=obj= 10.0\nvar_long_name_one 1.0\nvar_long_name_two 2.0\n")
      val () = expectsCode ("parseSol maxVars bomb", OptError.LimitExceeded,
        fn () => OptCodec.parseSol {
          maxVars = 2, maxCons = 10, maxNnz = 10, maxSdpDim = 4,
          maxIter = 10, maxFuncEvals = 10, maxBbNodes = 10, maxBytes = IntInf.fromInt 1000
        } "a 1\nb 2\nc 3\n")
      val () = expectsCode ("formatSol rejects NaN", OptError.NonFiniteInput,
        fn () => OptCodec.formatSol {objVal = SOME (0.0 / 0.0), values = []})
    in
      ()
    end

  val tests =
    Test.describe "math/opt (glop lp + lp/sol codecs)"
      [Test.it "primal-dual-ipm-rays-degeneracy-kleeminty" testPrimalVsDualVsIpm,
       Test.it "sifting-wide-lps" testSifting,
       Test.it "warm-start-basis-reuse" testWarmStart,
       Test.it "lp-block-decomposer" testDecomposer,
       Test.it "expanded-presolve-and-dualizer" testExpandedPresolve,
       Test.it "cplex-lp-sol-codecs" testLpSolCodecs]
end

structure GlopLpTestMain =
  Main (struct val name = "math/opt/glop-lp" val tests = GlopLpTest.tests end)
val () = GlopLpTestMain.main ()
