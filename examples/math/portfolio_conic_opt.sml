(* Standalone Rune-only example: Nearest Correlation Matrix Projection,
   SOCP Mean-Variance Frontier, CVaR LP & MPS/SDPA Roundtrip (NAG G02 / E04):
     - Synthetic 6-asset historical return scenarios -> empirical correlation
       matrix perturbed into a non-PSD stress estimate
     - Qi-Sun semismooth Newton Nearest Correlation Matrix projection
       (StatsMultivar.nearestCorrelation) verifying unit diagonal and PSD
       eigenvalues via Lapack.eigh
     - Second-order cone programming (OptSocp.solve) tracing a monotonic
       mean-variance efficient frontier with budget, long-only, and cap bounds
     - Rockafellar-Uryasev 95%-CVaR portfolio LP built with OptModel, solved,
       exported to portfolio.mps via OptIo.writeMps, reloaded via OptIo.readMps,
       and re-verified for exact roundtrip fidelity
     - Schur-complement minimum-variance portfolio SDP (OptSdp.solve) exported
       to portfolio.dat-s via OptIo.writeSdpa, reloaded via OptIo.readSdpa, and
       cross-checked against the SOCP minimum-volatility frontier point
     - Optional --out DIR (or --out=DIR) writes report.md, results.json,
       portfolio.mps, and portfolio.dat-s. *)
structure PortfolioConicOptExample =
struct
  val nAssets = 6
  val nScenarios = 120
  val maxWeight = 0.45
  val cvarAlpha = 0.95

  val assetNames = Vector.fromList [
    "US_Equity", "Intl_Equity", "EM_Equity", "Corp_Bond", "Treasury", "Gold"
  ]

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("portfolio_conic_opt failed: " ^ msg)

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

  fun jsonRealList (xs : real list) : Json.value =
    Json.Array (List.map jsonReal xs)

  fun boxMuller (g : Random.gen) : real * Random.gen =
    let
      val (u1Raw, g1) = Random.real g
      val (u2, g2) = Random.real g1
      val u1 = Real.max (1.0e~12, u1Raw)
      val z = Math.sqrt (~2.0 * Math.ln u1) * Math.cos (2.0 * Math.pi * u2)
    in
      (z, g2)
    end

  fun drawNormals (n : int, g : Random.gen) : real list * Random.gen =
    let
      fun go (0, acc, rng) = (List.rev acc, rng)
        | go (k, acc, rng) =
            let val (z, rng') = boxMuller rng
            in go (k - 1, z :: acc, rng') end
    in
      go (n, [], g)
    end

  (* Generate deterministic factor-model monthly returns [nScenarios, nAssets] *)
  fun generateReturns () : Tensor.f64 =
    let
      val muAnn = Vector.fromList [0.095, 0.082, 0.110, 0.052, 0.036, 0.064]
      val betaEq = Vector.fromList [0.16, 0.15, 0.21, 0.04, ~0.03, 0.01]
      val betaRate = Vector.fromList [~0.02, ~0.01, ~0.03, 0.05, 0.06, 0.03]
      val idioVol = Vector.fromList [0.05, 0.06, 0.09, 0.025, 0.020, 0.11]
      val dt = 1.0 / 12.0
      val sqDt = Math.sqrt dt

      fun genScenarios (0, acc, _) = List.rev acc
        | genScenarios (k, acc, rng) =
            let
              val (fEq, rng1) = boxMuller rng
              val (fRate, rng2) = boxMuller rng1
              val (eps, rng3) = drawNormals (nAssets, rng2)
              val epsV = Vector.fromList eps
              val row = List.tabulate (nAssets, fn j =>
                Vector.sub (muAnn, j) * dt
                + (Vector.sub (betaEq, j) * fEq
                   + Vector.sub (betaRate, j) * fRate
                   + Vector.sub (idioVol, j) * Vector.sub (epsV, j)) * sqDt)
            in
              genScenarios (k - 1, row :: acc, rng3)
            end

      val rows = genScenarios (nScenarios, [], Random.fromSeed 0w20261230)
    in
      Tensor.fromRealVector ([nScenarios, nAssets], rv (List.concat rows))
    end

  fun empiricalStats (rets : Tensor.f64) : RealVector.vector * RealVector.vector * Tensor.f64 =
    let
      val nR = Real.fromInt nScenarios
      val means = RealVector.tabulate (nAssets, fn j =>
        let
          fun sumCol (s, acc) =
            if s >= nScenarios then acc / nR
            else sumCol (s + 1, acc + Tensor.get (rets, [s, j]))
        in
          sumCol (0, 0.0)
        end)
      val covData = RealArray.array (nAssets * nAssets, 0.0)
      val () =
        let
          fun lpI i =
            if i >= nAssets then ()
            else
              let
                fun lpJ j =
                  if j >= nAssets then ()
                  else
                    let
                      val mi = RealVector.sub (means, i)
                      val mj = RealVector.sub (means, j)
                      fun sumS (s, acc) =
                        if s >= nScenarios then acc / Real.fromInt (nScenarios - 1)
                        else
                          let
                            val di = Tensor.get (rets, [s, i]) - mi
                            val dj = Tensor.get (rets, [s, j]) - mj
                          in
                            sumS (s + 1, acc + di * dj)
                          end
                      val c = sumS (0, 0.0)
                    in
                      RealArray.update (covData, i * nAssets + j, c);
                      lpJ (j + 1)
                    end
              in lpJ 0; lpI (i + 1) end
        in lpI 0 end

      val vols = RealVector.tabulate (nAssets, fn j =>
        Math.sqrt (RealArray.sub (covData, j * nAssets + j)))
      val corr = Tensor.fromRealVector ([nAssets, nAssets],
        RealVector.tabulate (nAssets * nAssets, fn idx =>
          let
            val i = idx div nAssets
            val j = idx mod nAssets
          in
            if i = j then 1.0
            else RealArray.sub (covData, idx) / (RealVector.sub (vols, i) * RealVector.sub (vols, j))
          end))
      (* Annualize mean and volatility for clean portfolio reporting *)
      val muAnn = RealVector.tabulate (nAssets, fn j => 12.0 * RealVector.sub (means, j))
      val volAnn = RealVector.tabulate (nAssets, fn j => Math.sqrt 12.0 * RealVector.sub (vols, j))
    in
      (muAnn, volAnn, corr)
    end

  fun minEigenvalue (mat : Tensor.f64) : real =
    let
      val {values, ...} = Lapack.eigh {uplo = Lapack.Lower} mat
      val n =
        case Tensor.shape values of
          [k] => k
        | _ => raise Fail "expected 1D eigenvalue vector"
      fun go (i, lo) =
        if i >= n then lo
        else go (i + 1, Real.min (lo, Tensor.get (values, [i])))
    in
      go (0, 1.0e30)
    end

  fun quadForm (cov : Tensor.f64, w : RealVector.vector) : real =
    let
      fun lpI (i, acc) =
        if i >= nAssets then acc
        else
          let
            val wi = RealVector.sub (w, i)
            fun lpJ (j, a2) =
              if j >= nAssets then a2
              else lpJ (j + 1, a2 + wi * Tensor.get (cov, [i, j]) * RealVector.sub (w, j))
          in
            lpI (i + 1, lpJ (0, acc))
          end
    in
      lpI (0, 0.0)
    end

  fun dotVec (a : RealVector.vector, b : RealVector.vector) : real =
    let
      val n = RealVector.length a
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, acc + RealVector.sub (a, i) * RealVector.sub (b, i))
    in
      go (0, 0.0)
    end

  fun sumVec (v : RealVector.vector) : real =
    let
      val n = RealVector.length v
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, acc + RealVector.sub (v, i))
    in
      go (0, 0.0)
    end

  (* ---- SOCP mean-variance problem for a target expected return ---- *)
  (* Decision x = [w_0, ..., w_{n-1}, t], minimize t s.t.:
       sum_i w_i = 1
       w_i >= 0, w_i <= maxWeight
       mu^T w >= targetRet
       (t, L^T w) in Q_{n+1}  where Sigma = L L^T (lower triangular L) *)
  fun solveSocpFrontierPoint (mu : RealVector.vector,
                              cholL : Tensor.f64,
                              targetRet : real) : OptSocp.solution =
    let
      val nVars = nAssets + 1
      val tIdx = nAssets
      val cVec = RealVector.tabulate (nVars, fn i => if i = tIdx then 1.0 else 0.0)
      val eqA = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 1,
        cols = nVars,
        entries = List.tabulate (nAssets, fn j => (0, j, 1.0))
      }
      (* G x + s = h, s in NonNeg(n) x NonNeg(n) x NonNeg(1) x Soc(n+1) *)
      val mRows = 2 * nAssets + 1 + (nAssets + 1)
      val nonNegLower = List.tabulate (nAssets, fn i => (i, i, ~1.0))
      val nonNegUpper = List.tabulate (nAssets, fn i => (nAssets + i, i, 1.0))
      val retRow = 2 * nAssets
      val retEntries = List.tabulate (nAssets, fn i => (retRow, i, ~ (RealVector.sub (mu, i))))
      val socStart = retRow + 1
      val socTop = [(socStart, tIdx, ~1.0)]
      (* (L^T w)_k = sum_{i=k}^{n-1} L[i, k] * w_i; G row socStart + 1 + k has -L[i, k] *)
      val socBody =
        let
          fun lpK (k, acc) =
            if k >= nAssets then acc
            else
              let
                fun lpI (i, a2) =
                  if i >= nAssets then a2
                  else
                    let val v = Tensor.get (cholL, [i, k]) in
                      if Real.abs v > 1.0e~15 then
                        lpI (i + 1, (socStart + 1 + k, i, ~v) :: a2)
                      else lpI (i + 1, a2)
                    end
              in lpK (k + 1, lpI (k, acc)) end
        in lpK (0, []) end
      val gMat = SparseMat.fromTriplets TensorDtype.f64 {
        rows = mRows,
        cols = nVars,
        entries = nonNegLower @ nonNegUpper @ retEntries @ socTop @ socBody
      }
      val hVec = RealVector.tabulate (mRows, fn r =>
        if r < nAssets then 0.0
        else if r < 2 * nAssets then maxWeight
        else if r = retRow then ~targetRet
        else 0.0)
      val prob : OptSocp.problem = {
        sense = OptLp.Minimize,
        c = cVec,
        objOffset = 0.0,
        a = SOME eqA,
        b = SOME (rv [1.0]),
        g = gMat,
        h = hVec,
        cones = [OptSocp.NonNeg nAssets, OptSocp.NonNeg nAssets,
                 OptSocp.NonNeg 1, OptSocp.Soc (nAssets + 1)]
      }
    in
      OptSocp.solve OptSocp.defaultOptions prob
    end

  (* ---- Rockafellar-Uryasev 95%-CVaR LP via immutable OptModel ---- *)
  fun buildCvarModel (rets : Tensor.f64, mu : RealVector.vector, targetRet : real) : OptModel.t =
    let
      val wNames = List.tabulate (nAssets, fn i => "W" ^ Int.toString i)
      val uNames = List.tabulate (nScenarios, fn s => "U" ^ Int.toString s)
      val m0a = OptModel.withName ("cvar_portfolio", OptModel.empty ())
      val m0b = OptModel.setSense (OptLp.Minimize, m0a)
      val m0c = OptModel.addVars {
        count = nAssets,
        names = SOME wNames,
        lower = 0.0,
        upper = maxWeight,
        kind = OptModel.Continuous
      } m0b
      val m0d = OptModel.addVars {
        count = 1,
        names = SOME ["ALPHA"],
        lower = ~5.0,
        upper = 5.0,
        kind = OptModel.Continuous
      } m0c
      val m0 = OptModel.addVars {
        count = nScenarios,
        names = SOME uNames,
        lower = 0.0,
        upper = 10.0,
        kind = OptModel.Continuous
      } m0d
      val alphaIdx = nAssets
      val uStart = nAssets + 1
      val tailScale = 1.0 / ((1.0 - cvarAlpha) * Real.fromInt nScenarios)
      val objTerms =
        (alphaIdx, 1.0) :: List.tabulate (nScenarios, fn s => (uStart + s, tailScale))
      val m1 = OptModel.setLinObjSparse {coeffs = objTerms, offset = 0.0} m0
      val m2 = OptModel.addLinCon {
        name = "BUDGET",
        coeffs = List.tabulate (nAssets, fn i => (i, 1.0)),
        lower = 1.0,
        upper = 1.0
      } m1
      val m3 = OptModel.addLinCon {
        name = "RETMIN",
        coeffs = List.tabulate (nAssets, fn i => (i, RealVector.sub (mu, i))),
        lower = targetRet,
        upper = Real.posInf
      } m2
      fun addScenCons (s, m) =
        if s >= nScenarios then m
        else
          let
            (* u_s + alpha + (12 * r_s)^T w >= 0  (annualized loss = -12 * r_s^T w) *)
            val wTerms = List.tabulate (nAssets, fn i => (i, 12.0 * Tensor.get (rets, [s, i])))
            val m' = OptModel.addLinCon {
              name = "SCEN" ^ Int.toString s,
              coeffs = (alphaIdx, 1.0) :: (uStart + s, 1.0) :: wTerms,
              lower = 0.0,
              upper = Real.posInf
            } m
          in
            addScenCons (s + 1, m')
          end
    in
      addScenCons (0, m3)
    end

  (* ---- Schur-complement min-variance portfolio SDP in standard SDPA form ---- *)
  (* Dual variable y = (w_0, ..., w_{n-2}, gamma), w_{n-1} = 1 - sum_{i<n-1} w_i
     Maximize -gamma s.t.
       Block 0 (PsdBlock (n+1)): [[gamma, w^T L], [L^T w, I_n]] >= 0
       Block 1 (DiagBlock n):    w_i >= 0
       Block 2 (DiagBlock n):    maxWeight - w_i >= 0 *)
  fun buildMinVarSdp (cholL : Tensor.f64) : OptSdp.problem =
    let
      val nFree = nAssets - 1
      val dSchur = nAssets + 1
      val bVec = RealVector.tabulate (nAssets, fn j => if j = nFree then ~1.0 else 0.0)

      fun mkSchurC0 () : Tensor.f64 =
        let
          val arr = RealArray.array (dSchur * dSchur, 0.0)
          fun set (r, c, v) = RealArray.update (arr, r * dSchur + c, v)
          fun lpK k =
            if k >= nAssets then ()
            else
              let val lv = Tensor.get (cholL, [nFree, k]) in
                set (0, k + 1, lv);
                set (k + 1, 0, lv);
                set (k + 1, k + 1, 1.0);
                lpK (k + 1)
              end
          val () = lpK 0
        in
          Tensor.fromRealVector ([dSchur, dSchur], RealArray.vector arr)
        end

      fun mkSchurAi (i : int) : Tensor.f64 =
        let
          val arr = RealArray.array (dSchur * dSchur, 0.0)
          fun set (r, c, v) = RealArray.update (arr, r * dSchur + c, v)
          (* A_{i,0} = -F_i where F_i has (L[i, k] - L[n-1, k]) on border *)
          fun lpK k =
            if k >= nAssets then ()
            else
              let val d = ~(Tensor.get (cholL, [i, k]) - Tensor.get (cholL, [nFree, k])) in
                set (0, k + 1, d);
                set (k + 1, 0, d);
                lpK (k + 1)
              end
          val () = lpK 0
        in
          Tensor.fromRealVector ([dSchur, dSchur], RealArray.vector arr)
        end

      val aGamma0 =
        let
          val arr = RealArray.array (dSchur * dSchur, 0.0)
          val () = RealArray.update (arr, 0, ~1.0)
        in
          Tensor.fromRealVector ([dSchur, dSchur], RealArray.vector arr)
        end

      val c1 = Tensor.fromRealVector ([nAssets],
        RealVector.tabulate (nAssets, fn i => if i = nFree then 1.0 else 0.0))
      val c2 = Tensor.fromRealVector ([nAssets],
        RealVector.tabulate (nAssets, fn i =>
          if i = nFree then maxWeight - 1.0 else maxWeight))

      fun mkDiag1 (i : int) : Tensor.f64 =
        Tensor.fromRealVector ([nAssets],
          RealVector.tabulate (nAssets, fn r =>
            if r = i then ~1.0 else if r = nFree then 1.0 else 0.0))

      fun mkDiag2 (i : int) : Tensor.f64 =
        Tensor.fromRealVector ([nAssets],
          RealVector.tabulate (nAssets, fn r =>
            if r = i then 1.0 else if r = nFree then ~1.0 else 0.0))

      val aSchurList =
        (nFree, 0, aGamma0) :: List.tabulate (nFree, fn i => (i, 0, mkSchurAi i))
      val aDiag1List = List.tabulate (nFree, fn i => (i, 1, mkDiag1 i))
      val aDiag2List = List.tabulate (nFree, fn i => (i, 2, mkDiag2 i))
    in
      {
        blockStruct = [OptSdp.PsdBlock dSchur, OptSdp.DiagBlock nAssets, OptSdp.DiagBlock nAssets],
        b = bVec,
        cBlocks = [mkSchurC0 (), c1, c2],
        aBlocks = aSchurList @ aDiag1List @ aDiag2List
      }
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
      (* 1. Synthetic Returns, Non-PSD Stress Perturbation & Qi-Sun NCM     *)
      (* ================================================================== *)
      val rets = generateReturns ()
      val (muAnn, volAnn, corrEmp) = empiricalStats rets

      (* Perturb two correlation pairs inconsistently so matrix becomes non-PSD *)
      val dirtyArr = RealArray.tabulate (nAssets * nAssets, fn idx =>
        Tensor.get (corrEmp, [idx div nAssets, idx mod nAssets]))
      fun setSym (i, j, v) = (
        RealArray.update (dirtyArr, i * nAssets + j, v);
        RealArray.update (dirtyArr, j * nAssets + i, v)
      )
      val () = setSym (0, 1, 0.96)
      val () = setSym (1, 2, 0.94)
      val () = setSym (0, 2, ~0.75)
      val corrDirty = Tensor.fromRealVector ([nAssets, nAssets], RealArray.vector dirtyArr)
      val dirtyMinEig = minEigenvalue corrDirty
      val () = need (dirtyMinEig < ~0.1,
                     "perturbed correlation matrix should be strictly non-PSD")

      val ncmRes = StatsMultivar.nearestCorrelation {
        limits = StatsLimits.default,
        matrix = corrDirty,
        weights = NONE,
        minEigenvalue = 1.0e~4,
        tol = 1.0e~10,
        maxIter = 200
      }
      val corrNcm = #matrix ncmRes
      val ncmMinEig = minEigenvalue corrNcm
      val maxDiagErr =
        let
          fun go (i, acc) =
            if i >= nAssets then acc
            else go (i + 1, Real.max (acc, Real.abs (Tensor.get (corrNcm, [i, i]) - 1.0)))
        in go (0, 0.0) end
      val maxSymErr =
        let
          fun lpI (i, acc) =
            if i >= nAssets then acc
            else
              let
                fun lpJ (j, a2) =
                  if j >= nAssets then a2
                  else lpJ (j + 1, Real.max (a2,
                    Real.abs (Tensor.get (corrNcm, [i, j]) - Tensor.get (corrNcm, [j, i]))))
              in lpI (i + 1, lpJ (i + 1, acc)) end
        in lpI (0, 0.0) end

      val () = need (#converged ncmRes, "Qi-Sun NCM did not converge")
      val () = need (maxDiagErr < 1.0e~8 andalso maxSymErr < 1.0e~11,
                     "NCM unit diagonal or symmetry check failed")
      val () = need (ncmMinEig >= 9.9e~5,
                     "NCM minimum eigenvalue below floor: " ^ fmtSci 3 ncmMinEig)

      (* Build PSD annualized covariance Sigma = diag(volAnn) * corrNcm * diag(volAnn) *)
      val covMat = Tensor.fromRealVector ([nAssets, nAssets],
        RealVector.tabulate (nAssets * nAssets, fn idx =>
          let
            val i = idx div nAssets
            val j = idx mod nAssets
          in
            RealVector.sub (volAnn, i) * Tensor.get (corrNcm, [i, j]) * RealVector.sub (volAnn, j)
          end))
      val cholL = Lapack.cholesky {uplo = Lapack.Lower} covMat

      (* ================================================================== *)
      (* 2. SOCP Mean-Variance Efficient Frontier (OptSocp.solve)           *)
      (* ================================================================== *)
      val minVarSol = solveSocpFrontierPoint (muAnn, cholL, ~1.0)
      val () = need (#status minVarSol = OptLp.Optimal, "SOCP min-variance solve failed")
      val wMinVar = RealVector.tabulate (nAssets, fn i => RealVector.sub (#x minVarSol, i))
      val rMinVar = dotVec (muAnn, wMinVar)
      val volMinVar = #objVal minVarSol

      val maxAssetMu =
        let
          fun go (i, hi) =
            if i >= nAssets then hi
            else go (i + 1, Real.max (hi, RealVector.sub (muAnn, i)))
        in go (0, ~1.0e30) end
      val rMaxTarget = rMinVar + 0.65 * (maxAssetMu - rMinVar)
      val nFrontier = 6
      val targets = List.tabulate (nFrontier, fn k =>
        rMinVar + (rMaxTarget - rMinVar) * Real.fromInt k / Real.fromInt (nFrontier - 1))

      val frontierPoints = List.map (fn rTgt =>
        let
          val sol = solveSocpFrontierPoint (muAnn, cholL, rTgt)
          val () = need (#status sol = OptLp.Optimal,
                         "SOCP frontier point failed at target=" ^ fmtReal 4 rTgt)
          val w = RealVector.tabulate (nAssets, fn i => RealVector.sub (#x sol, i))
          val wSum = sumVec w
          val wMin = List.foldl Real.min 1.0 (List.tabulate (nAssets, fn i => RealVector.sub (w, i)))
          val wMax = List.foldl Real.max 0.0 (List.tabulate (nAssets, fn i => RealVector.sub (w, i)))
          val rAct = dotVec (muAnn, w)
          val volCone = #objVal sol
          val volExact = Math.sqrt (Real.max (0.0, quadForm (covMat, w)))
          val () = need (Real.abs (wSum - 1.0) < 1.0e~5
                         andalso wMin >= ~1.0e~5
                         andalso wMax <= maxWeight + 1.0e~5,
                         "SOCP portfolio weight constraints violated")
          val () = need (rAct >= rTgt - 1.0e~5,
                         "SOCP return target constraint violated")
          val () = need (Real.abs (volCone - volExact) < 1.0e~4,
                         "SOCP cone risk mismatch vs sqrt(w^T Sigma w)")
        in
          {targetRet = rTgt, achievedRet = rAct, vol = volExact, weights = w,
           iters = #iterations sol, gap = #dualityGap sol}
        end) targets

      fun isMonotoneVol [] = true
        | isMonotoneVol [_] = true
        | isMonotoneVol (a :: (rest as (b :: _))) =
            #vol a <= #vol b + 1.0e~5 andalso isMonotoneVol rest

      val () = need (isMonotoneVol frontierPoints,
                     "SOCP efficient frontier volatility is not monotonic")

      (* ================================================================== *)
      (* 3. 95%-CVaR LP via OptModel + MPS Export & Roundtrip Reload        *)
      (* ================================================================== *)
      val rCvarTarget = rMinVar + 0.35 * (rMaxTarget - rMinVar)
      val cvarModel = buildCvarModel (rets, muAnn, rCvarTarget)
      val () = need (OptModel.classify cvarModel = OptModel.ClassLp,
                     "CVaR model should classify as ClassLp")
      val cvarSol = OptModel.solve cvarModel
      val () = need (#status cvarSol = OptLp.Optimal, "CVaR LP solve failed")
      val wCvar = RealVector.tabulate (nAssets, fn i => RealVector.sub (#x cvarSol, i))
      val () = need (Real.abs (sumVec wCvar - 1.0) < 1.0e~6
                     andalso dotVec (muAnn, wCvar) >= rCvarTarget - 1.0e~6,
                     "CVaR LP constraints violated")
      val mpsText = OptCodec.formatMps cvarModel

      (* ================================================================== *)
      (* 4. Schur-Complement Min-Variance SDP + SDPA Export & Roundtrip     *)
      (* ================================================================== *)
      val sdpProb = buildMinVarSdp cholL
      val sdpSol = OptSdp.solve OptSdp.defaultOptions sdpProb
      val () = need (#status sdpSol = OptLp.Optimal, "min-variance SDP solve failed")
      val sdpVar = ~ (#dualObj sdpSol)
      val sdpVol = Math.sqrt (Real.max (0.0, sdpVar))
      val sdpVsSocpErr = Real.abs (sdpVol - volMinVar)
      val () = need (sdpVsSocpErr < 5.0e~4,
                     "SDP min-vol disagrees with SOCP min-vol: " ^ fmtSci 3 sdpVsSocpErr)
      val sdpaText = OptCodec.formatSdpa sdpProb

      (* ================================================================== *)
      (* 5. Write MPS, SDPA, JSON & Markdown + Verify Disk Roundtrips       *)
      (* ================================================================== *)
      val (mpsRoundtripErr, sdpaRoundtripErr, mpsSz, sdpaSz, jsonSz, mdSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pMps = OS.Path.concat (dir, "portfolio.mps")
            val pSdpa = OS.Path.concat (dir, "portfolio.dat-s")
            val pJson = OS.Path.concat (dir, "results.json")
            val pMd = OS.Path.concat (dir, "report.md")

            val () = OptIo.writeMps {compress = false} (pMps, cvarModel)
            val mpsReload = OptIo.readMps OptLimits.default pMps
            val mpsSol = OptModel.solve mpsReload
            val () = need (#status mpsSol = OptLp.Optimal, "MPS reloaded LP solve failed")
            val mpsErr = Real.abs (#objVal mpsSol - #objVal cvarSol)
            val () = need (mpsErr < 1.0e~6,
                           "MPS roundtrip objective mismatch: " ^ fmtSci 3 mpsErr)

            val () = OptIo.writeSdpa {compress = false} (pSdpa, sdpProb)
            val sdpaReload = OptIo.readSdpa OptLimits.default pSdpa
            val sdpaSol = OptSdp.solve OptSdp.defaultOptions sdpaReload
            val () = need (#status sdpaSol = OptLp.Optimal, "SDPA reloaded SDP solve failed")
            val sdpaErr = Real.abs (#dualObj sdpaSol - #dualObj sdpSol)
            val () = need (sdpaErr < 1.0e~6,
                           "SDPA roundtrip objective mismatch: " ^ fmtSci 3 sdpaErr)

            val frontierJson = Json.Array (List.map (fn pt =>
              Json.Object [
                ("targetReturn", jsonReal (#targetRet pt)),
                ("achievedReturn", jsonReal (#achievedRet pt)),
                ("volatility", jsonReal (#vol pt)),
                ("iterations", Json.int (#iters pt)),
                ("weights", jsonRealList (List.tabulate (nAssets, fn i => RealVector.sub (#weights pt, i))))
              ]) frontierPoints)

            val reportJson = Json.Object [
              ("example", Json.String "portfolio_conic_opt"),
              ("assets", Json.Array (List.tabulate (nAssets, fn i => Json.String (Vector.sub (assetNames, i))))),
              ("nearestCorrelation", Json.Object [
                ("dirtyMinEigenvalue", jsonReal dirtyMinEig),
                ("ncmMinEigenvalue", jsonReal ncmMinEig),
                ("frobError", jsonReal (#frobError ncmRes)),
                ("maxDiagError", jsonReal maxDiagErr),
                ("iterations", Json.int (#iterations ncmRes)),
                ("converged", Json.Bool (#converged ncmRes))
              ]),
              ("socpFrontier", frontierJson),
              ("cvarPortfolio", Json.Object [
                ("confidence", jsonReal cvarAlpha),
                ("targetReturn", jsonReal rCvarTarget),
                ("cvar95", jsonReal (#objVal cvarSol)),
                ("var95", jsonReal (RealVector.sub (#x cvarSol, nAssets))),
                ("weights", jsonRealList (List.tabulate (nAssets, fn i => RealVector.sub (wCvar, i)))),
                ("mpsRoundtripObjError", jsonReal mpsErr)
              ]),
              ("minVarSdp", Json.Object [
                ("sdpMinVol", jsonReal sdpVol),
                ("socpMinVol", jsonReal volMinVar),
                ("sdpVsSocpVolDiff", jsonReal sdpVsSocpErr),
                ("sdpaRoundtripObjError", jsonReal sdpaErr),
                ("iterations", Json.int (#iterations sdpSol))
              ])
            ]
            val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
            val _ = Json.decode jsonText

            val mdText = String.concat [
              "# Portfolio Conic Optimization: Qi-Sun NCM, SOCP Frontier, CVaR LP & SDPA\n\n",
              "## 1. Nearest Correlation Matrix Projection (`StatsMultivar.nearestCorrelation`)\n",
              "- Perturbed correlation min eigenvalue = ", fmtReal 5 dirtyMinEig, " (non-PSD)\n",
              "- Qi-Sun projected min eigenvalue = ", fmtSci 3 ncmMinEig,
              ", max |diag - 1| = ", fmtSci 2 maxDiagErr,
              ", Frobenius distance = ", fmtReal 5 (#frobError ncmRes),
              " (", Int.toString (#iterations ncmRes), " iters)\n\n",
              "## 2. SOCP Mean-Variance Efficient Frontier (`OptSocp.solve`)\n",
              String.concat (List.map (fn pt =>
                "- Target ret=" ^ fmtReal 4 (#targetRet pt)
                ^ " -> ret=" ^ fmtReal 4 (#achievedRet pt)
                ^ ", vol=" ^ fmtReal 4 (#vol pt)
                ^ " (" ^ Int.toString (#iters pt) ^ " iters)\n") frontierPoints),
              "\n## 3. Rockafellar-Uryasev 95%-CVaR LP & MPS Roundtrip (`OptModel`, `OptIo`)\n",
              "- 95%-CVaR (annualized) = ", fmtReal 5 (#objVal cvarSol),
              ", VaR = ", fmtReal 5 (RealVector.sub (#x cvarSol, nAssets)), "\n",
              "- MPS export/reload objective diff = ", fmtSci 2 mpsErr, "\n\n",
              "## 4. Schur-Complement Min-Variance SDP & SDPA Roundtrip (`OptSdp`, `OptIo`)\n",
              "- SDP min-vol = ", fmtReal 5 sdpVol, " vs SOCP min-vol = ", fmtReal 5 volMinVar,
              " (diff = ", fmtSci 2 sdpVsSocpErr, ")\n",
              "- SDPA `.dat-s` export/reload objective diff = ", fmtSci 2 sdpaErr, "\n"
            ]

            val () = writeText (pJson, jsonText)
            val () = writeText (pMd, mdText)
            val sMps = Position.toInt (OS.FileSys.fileSize pMps)
            val sSdpa = Position.toInt (OS.FileSys.fileSize pSdpa)
            val sJson = Position.toInt (OS.FileSys.fileSize pJson)
            val sMd = Position.toInt (OS.FileSys.fileSize pMd)
            val () = need (sMps = String.size mpsText
                           andalso sSdpa = String.size sdpaText
                           andalso sJson = String.size jsonText
                           andalso sMd = String.size mdText,
                           "output artifact size mismatch")
          in
            (mpsErr, sdpaErr, sMps, sSdpa, sJson, sMd)
          end)
    in
      print "=== Portfolio Conic Optimization: NCM, SOCP Frontier, CVaR & SDPA ===\n";
      print ("  Qi-Sun NCM:     minEig=" ^ fmtReal 4 dirtyMinEig ^ "->" ^ fmtSci 2 ncmMinEig
             ^ " |diag-1|=" ^ fmtSci 2 maxDiagErr
             ^ " frob=" ^ fmtReal 4 (#frobError ncmRes) ^ "\n");
      print ("  SOCP Frontier:  " ^ Int.toString nFrontier ^ " optimal pts, vol=["
             ^ fmtReal 4 (#vol (List.hd frontierPoints)) ^ " .. "
             ^ fmtReal 4 (#vol (List.last frontierPoints)) ^ "] (monotone)\n");
      print ("  95%-CVaR LP:    cvar=" ^ fmtReal 5 (#objVal cvarSol)
             ^ " mpsRoundtripErr=" ^ fmtSci 2 mpsRoundtripErr ^ "\n");
      print ("  Min-Var SDP:    sdpVol=" ^ fmtReal 5 sdpVol
             ^ " socpVol=" ^ fmtReal 5 volMinVar
             ^ " diff=" ^ fmtSci 2 sdpVsSocpErr
             ^ " sdpaRoundtripErr=" ^ fmtSci 2 sdpaRoundtripErr ^ "\n");
      print ("  Artifacts:      portfolio.mps=" ^ Int.toString mpsSz
             ^ "B portfolio.dat-s=" ^ Int.toString sdpaSz
             ^ "B results.json=" ^ Int.toString jsonSz
             ^ "B report.md=" ^ Int.toString mdSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir => print ("  Saved:          " ^ dir ^ " (portfolio.mps, portfolio.dat-s, results.json, report.md)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: portfolio_conic_opt [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = PortfolioConicOptExample.main ()
