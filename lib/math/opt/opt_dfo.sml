(* Derivative-free optimization (DFO) solvers: Powell NEWUOA, Powell BOBYQA
   (`e04jd`/`e04je`), Powell COBYLA, Cartis-Fiala-Marten-Roberts DFO-LS
   (`e04ff`/`e04fg`), and Nelder-Mead (`e04cb`).

   Implements: OPT_DFO *)
structure OptDfo :> OPT_DFO =
struct
  structure E = OptError
  structure L = OptLimits
  structure C = OptCommon

  datatype status = datatype OptLp.status
  datatype sense = datatype OptLp.sense

  type options = {
    rhoBeg : real,
    rhoEnd : real,
    numInterp : int option,
    maxFuncEvals : int,
    limits : OptLimits.t
  }

  type solution = {
    status : status,
    objVal : real,
    x : RealVector.vector,
    primalRes : real,
    funcEvals : int,
    iterations : int
  }

  type ls_solution = {
    status : status,
    cost : real,
    x : RealVector.vector,
    residuals : RealVector.vector,
    primalRes : real,
    funcEvals : int,
    iterations : int
  }

  val defaultOptions : options = {
    rhoBeg = 0.5,
    rhoEnd = 1.0e~6,
    numInterp = NONE,
    maxFuncEvals = 5000,
    limits = L.default
  }

  fun validateOptions (opts : options) : unit =
    let
      val () = L.validate (#limits opts)
    in
      if not (Real.isFinite (#rhoBeg opts)) orelse #rhoBeg opts <= 0.0 then
        E.fail (E.InvalidConfig, "rhoBeg must be finite and positive")
      else if not (Real.isFinite (#rhoEnd opts)) orelse #rhoEnd opts <= 0.0 then
        E.fail (E.InvalidConfig, "rhoEnd must be finite and positive")
      else if #rhoEnd opts > #rhoBeg opts then
        E.fail (E.InvalidConfig, "rhoEnd must be <= rhoBeg")
      else if #maxFuncEvals opts <= 0 then
        E.fail (E.InvalidConfig, "maxFuncEvals must be positive")
      else ()
    end

  fun checkBoxFeasible (lo : RealVector.vector, hi : RealVector.vector) : bool =
    let
      val n = RealVector.length lo
      fun go j =
        if j >= n then true
        else if RealVector.sub (lo, j) > RealVector.sub (hi, j) + 1.0e~12 then false
        else go (j + 1)
    in go 0 end

  fun projectBox (lo : RealVector.vector, hi : RealVector.vector, x : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length x, fn j =>
      C.clamp (RealVector.sub (lo, j), RealVector.sub (hi, j), RealVector.sub (x, j)))

  fun boxViol (lo : RealVector.vector, hi : RealVector.vector, x : RealVector.vector) : real =
    let
      val n = RealVector.length x
      fun go (j, mx) =
        if j >= n then mx
        else
          let
            val xj = RealVector.sub (x, j)
            val lj = RealVector.sub (lo, j)
            val uj = RealVector.sub (hi, j)
            val v1 = if Real.isFinite lj then Real.max (0.0, lj - xj) else 0.0
            val v2 = if Real.isFinite uj then Real.max (0.0, xj - uj) else 0.0
          in go (j + 1, Real.max (mx, Real.max (v1, v2))) end
    in go (0, 0.0) end

  fun vecSub (a : RealVector.vector, b : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length a, fn i => RealVector.sub (a, i) - RealVector.sub (b, i))

  fun vecAdd (a : RealVector.vector, b : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length a, fn i => RealVector.sub (a, i) + RealVector.sub (b, i))

  fun dist2 (a : RealVector.vector, b : RealVector.vector) : real =
    C.norm2 (vecSub (a, b))

  (* ================================================================
     Shared TRSBOX: Bound-Constrained Quadratic Trust-Region Subproblem
     min_{||d||_2 <= delta, sl <= d <= su} g^T d + 0.5 d^T H d
     ================================================================ *)

  fun solveTrsBox (n : int, g : RealVector.vector, h : RealVector.vector,
                   sl : RealVector.vector, su : RealVector.vector, delta : real)
      : RealVector.vector * real =
    let
      fun qVal (d : RealVector.vector) : real =
        let val hd = C.denseMatVec (n, n, h, d)
        in C.dot (g, d) + 0.5 * C.dot (d, hd) end

      (* Projected gradient / truncated CG inside box intersect L2 ball *)
      val dArr = RealArray.array (n, 0.0)
      val gCur = C.vecToArr g
      val active = Array.array (n, false)

      fun projStep (step : RealVector.vector) : RealVector.vector =
        let
          val clamped = RealVector.tabulate (n, fn j =>
            C.clamp (RealVector.sub (sl, j), RealVector.sub (su, j), RealVector.sub (step, j)))
          val dn = C.norm2 clamped
        in
          if dn <= delta orelse dn <= 1.0e~20 then clamped
          else RealVector.map (fn v => v * (delta / dn)) clamped
        end

      (* Compute initial projected steepest descent (Cauchy) step *)
      fun cauchyStep () : RealVector.vector =
        let
          val s = RealVector.tabulate (n, fn j =>
            let
              val gj = RealVector.sub (g, j)
              val loj = RealVector.sub (sl, j)
              val hij = RealVector.sub (su, j)
            in
              if (gj > 0.0 andalso loj >= ~1.0e~15) orelse (gj < 0.0 andalso hij <= 1.0e~15) then 0.0
              else ~gj
            end)
          val sn = C.norm2 s
        in
          if sn <= 1.0e~20 then C.zerosVec n
          else
            let
              val hs = C.denseMatVec (n, n, h, s)
              val shs = C.dot (s, hs)
              val alphaMax = delta / sn
              val alphaOpt = if shs > 1.0e~18 then Real.min (alphaMax, (sn * sn) / shs) else alphaMax
              (* Check exact step to each bound and pick best along piecewise projected ray *)
              val cand1 = projStep (RealVector.map (fn v => alphaOpt * v) s)
              val cand2 = projStep (RealVector.map (fn v => alphaMax * v) s)
              val cand3 = projStep (RealVector.map (fn v => 0.5 * alphaOpt * v) s)
              val q1 = qVal cand1
              val q2 = qVal cand2
              val q3 = qVal cand3
            in
              if q2 < q1 andalso q2 <= q3 then cand2
              else if q3 < q1 then cand3
              else cand1
            end
        end

      val d0 = cauchyStep ()
      val () =
        let
          val hd0 = C.denseMatVec (n, n, h, d0)
          fun init j =
            if j >= n then ()
            else
              let
                val dj = RealVector.sub (d0, j)
                val gj = RealVector.sub (g, j) + RealVector.sub (hd0, j)
                val atL = dj <= RealVector.sub (sl, j) + 1.0e~12 andalso gj > 0.0
                val atU = dj >= RealVector.sub (su, j) - 1.0e~12 andalso gj < 0.0
              in
                RealArray.update (dArr, j, dj);
                RealArray.update (gCur, j, gj);
                Array.update (active, j, atL orelse atU);
                init (j + 1)
              end
        in init 0 end

      (* Subspace truncated CG steps on free variables *)
      val sArr = RealArray.array (n, 0.0)
      fun cgIter (it : int, prevGg : real) : unit =
        if it >= Int.max (2 * n, 12) then ()
        else
          let
            val dVec = RealArray.vector dArr
            val dNormSq = C.dot (dVec, dVec)
          in
            if dNormSq >= 0.9999 * delta * delta then ()
            else
              let
                val gg =
                  let
                    fun go (j, acc) =
                      if j >= n then acc
                      else if Array.sub (active, j) then go (j + 1, acc)
                      else let val gj = RealArray.sub (gCur, j) in go (j + 1, acc + gj * gj) end
                  in go (0, 0.0) end
              in
                if gg <= 1.0e~20 then ()
                else
                  let
                    val beta = if it = 0 orelse prevGg <= 1.0e~20 then 0.0 else gg / prevGg
                    fun updS j =
                      if j >= n then ()
                      else
                        (if Array.sub (active, j) then RealArray.update (sArr, j, 0.0)
                         else RealArray.update (sArr, j, ~(RealArray.sub (gCur, j)) + beta * RealArray.sub (sArr, j));
                         updS (j + 1))
                    val () = updS 0
                    val sVec = RealArray.vector sArr
                    val ss = C.dot (sVec, sVec)
                  in
                    if ss <= 1.0e~24 then ()
                    else
                      let
                        val hs = C.denseMatVec (n, n, h, sVec)
                        val shs = C.dot (sVec, hs)
                        val gs = C.dotArrVec (gCur, sVec)
                        (* Maximum step to L2 ball boundary *)
                        val ds = C.dot (dVec, sVec)
                        val disc = Real.max (0.0, ds * ds + ss * (delta * delta - dNormSq))
                        val alphaBall = (~ds + Math.sqrt disc) / ss
                        (* Maximum step to box bounds *)
                        fun boxLim (j, aM, hitJ) =
                          if j >= n then (aM, hitJ)
                          else if Array.sub (active, j) then boxLim (j + 1, aM, hitJ)
                          else
                            let val sj = RealVector.sub (sVec, j)
                                val dj = RealVector.sub (dVec, j)
                            in
                              if sj > 1.0e~16 then
                                let val a = Real.max (0.0, (RealVector.sub (su, j) - dj) / sj)
                                in if a < aM then boxLim (j + 1, a, j) else boxLim (j + 1, aM, hitJ) end
                              else if sj < ~1.0e~16 then
                                let val a = Real.max (0.0, (RealVector.sub (sl, j) - dj) / sj)
                                in if a < aM then boxLim (j + 1, a, j) else boxLim (j + 1, aM, hitJ) end
                              else boxLim (j + 1, aM, hitJ)
                            end
                        val (alphaBox, hitIdx) = boxLim (0, alphaBall, ~1)
                        val alphaMax = Real.min (alphaBall, alphaBox)
                        val (alpha, hitBnd) =
                          if shs <= 1.0e~18 * ss then (alphaMax, true)
                          else
                            let val aOpt = ~gs / shs
                            in
                              if aOpt <= 0.0 then (0.0, false)
                              else if aOpt >= alphaMax then (alphaMax, true)
                              else (aOpt, false)
                            end
                      in
                        if alpha <= 1.0e~16 then ()
                        else
                          let
                            fun updDG j =
                              if j >= n then ()
                              else
                                (RealArray.update (dArr, j,
                                   C.clamp (RealVector.sub (sl, j), RealVector.sub (su, j),
                                     RealArray.sub (dArr, j) + alpha * RealVector.sub (sVec, j)));
                                 RealArray.update (gCur, j,
                                   RealArray.sub (gCur, j) + alpha * RealVector.sub (hs, j));
                                 updDG (j + 1))
                            val () = updDG 0
                          in
                            if hitBnd andalso hitIdx >= 0 andalso alphaBox <= alphaBall + 1.0e~12 then
                              (Array.update (active, hitIdx, true);
                               cgIter (it + 1, 0.0))
                            else if hitBnd then ()
                            else cgIter (it + 1, gg)
                          end
                      end
                  end
              end
          end
      val () = cgIter (0, 0.0)
      val dOut = projStep (RealArray.vector dArr)
      val qOut = qVal dOut
      val q0 = qVal d0
    in
      if qOut <= q0 then (dOut, ~qOut) else (d0, ~q0)
    end

  (* ================================================================
     Shared Minimum-Frobenius-Norm Quadratic Interpolation Core
     (Powers BOTH Powell NEWUOA and Powell BOBYQA)
     ================================================================ *)

  (* Fit or minimum-Frobenius-norm update quadratic model Q(x_b + d) = c + g^T d + 0.5 d^T H d
     matching f(y_k) at all interpolation points y_0..y_{m-1} *)
  fun fitMinFrobQuad (n : int, m : int, xBase : RealVector.vector,
                      yPts : RealVector.vector array, fVals : RealArray.array,
                      cOld : real, gOld : RealVector.vector, hOld : RealVector.vector)
      : (real * RealVector.vector * RealVector.vector) option =
    let
      val dim = m + n + 1
      val kArr = RealArray.array (dim * dim, 0.0)
      val rhs = RealArray.array (dim, 0.0)
      val diffs = Vector.tabulate (m, fn k => vecSub (Array.sub (yPts, k), xBase))
      (* Fill W_{ij} = 0.5 * (d_i^T d_j)^2 and P = [1, d_i^T] *)
      fun fillI i =
        if i >= m then ()
        else
          let
            val di = Vector.sub (diffs, i)
            val hOldDi = C.denseMatVec (n, n, hOld, di)
            val qOldVal = cOld + C.dot (gOld, di) + 0.5 * C.dot (di, hOldDi)
            val () = RealArray.update (rhs, i, RealArray.sub (fVals, i) - qOldVal)
            (* P block *)
            val () = RealArray.update (kArr, i * dim + m, 1.0)
            val () = RealArray.update (kArr, m * dim + i, 1.0)
            fun fillP j =
              if j >= n then ()
              else
                let val dij = RealVector.sub (di, j)
                in
                  RealArray.update (kArr, i * dim + (m + 1 + j), dij);
                  RealArray.update (kArr, (m + 1 + j) * dim + i, dij);
                  fillP (j + 1)
                end
            val () = fillP 0
            fun fillW j =
              if j >= m then ()
              else
                let
                  val dj = Vector.sub (diffs, j)
                  val ip = C.dot (di, dj)
                  val w = 0.5 * ip * ip
                in
                  RealArray.update (kArr, i * dim + j, w);
                  if i <> j then RealArray.update (kArr, j * dim + i, w) else ();
                  fillW (j + 1)
                end
          in fillW i; fillI (i + 1) end
      val () = fillI 0

      (* Solve KKT system with tiny diagonal fallback on W block if nearly singular *)
      fun solveKkt reg =
        let
          val mat =
            if Real.== (reg, 0.0) then RealArray.vector kArr
            else
              let val cp = C.copyArr kArr
                  fun addR i = if i >= m then () else (RealArray.update (cp, i * dim + i, RealArray.sub (cp, i * dim + i) + reg); addR (i + 1))
              in addR 0; RealArray.vector cp end
        in C.denseSolve (dim, mat, RealArray.vector rhs) end

      val solOpt =
        case solveKkt 0.0 of
          SOME v => SOME v
        | NONE =>
            (case solveKkt 1.0e~12 of
               SOME v => SOME v
             | NONE => solveKkt 1.0e~8)
    in
      case solOpt of
        NONE => NONE
      | SOME sol =>
          let
            val dc = RealVector.sub (sol, m)
            val gNew = RealVector.tabulate (n, fn j => RealVector.sub (gOld, j) + RealVector.sub (sol, m + 1 + j))
            val hNewArr = C.vecToArr hOld
            fun accH k =
              if k >= m then ()
              else
                let
                  val lam = RealVector.sub (sol, k)
                  val dk = Vector.sub (diffs, k)
                in
                  if Real.abs lam > 0.0 then
                    let
                      fun loI i =
                        if i >= n then ()
                        else
                          let val ldi = lam * RealVector.sub (dk, i)
                              val base = i * n
                              fun loJ j =
                                if j >= n then ()
                                else (RealArray.update (hNewArr, base + j,
                                        RealArray.sub (hNewArr, base + j) + ldi * RealVector.sub (dk, j));
                                      loJ (j + 1))
                          in loJ 0; loI (i + 1) end
                    in loI 0 end
                  else ();
                  accH (k + 1)
                end
            val () = accH 0
          in
            SOME (cOld + dc, gNew, RealArray.vector hNewArr)
          end
    end

  (* Shift quadratic model Q(xOld + d) to new center xNew: Q(xNew + d') *)
  fun shiftQuadModel (n : int, c : real, g : RealVector.vector, h : RealVector.vector,
                      s : RealVector.vector) : real * RealVector.vector * RealVector.vector =
    let
      val hs = C.denseMatVec (n, n, h, s)
      val cNew = c + C.dot (g, s) + 0.5 * C.dot (s, hs)
      val gNew = vecAdd (g, hs)
    in (cNew, gNew, h) end

  fun runQuadInterpDfo (opts : options, sense : sense, x0 : RealVector.vector,
                        colLo : RealVector.vector, colHi : RealVector.vector,
                        evalObjRaw : RealVector.vector -> real) : solution =
    let
      val n = RealVector.length x0
      val sign = case sense of Minimize => 1.0 | Maximize => ~1.0
      val evalCount = ref 0
      val maxEvals = Int.min (#maxFuncEvals opts, #maxFuncEvals (#limits opts))
      val rhoEnd = #rhoEnd opts

      fun evalF (x : RealVector.vector) : real =
        let
          val () = evalCount := !evalCount + 1
          val v = sign * evalObjRaw x
        in
          if Real.isFinite v then v
          else E.fail (E.NonFiniteInput, "evalObj returned non-finite value")
        end

      (* Adjust rhoBeg if any box interval is narrower than 2 * rhoBeg *)
      val rhoBeg =
        let
          fun minSpan (j, r) =
            if j >= n then r
            else
              let val lo = RealVector.sub (colLo, j)
                  val hi = RealVector.sub (colHi, j)
              in
                if Real.isFinite lo andalso Real.isFinite hi andalso hi > lo then
                  minSpan (j + 1, Real.min (r, 0.5 * (hi - lo)))
                else minSpan (j + 1, r)
              end
        in Real.max (rhoEnd, minSpan (0, #rhoBeg opts)) end

      val mMin = n + 2
      val mMax = ((n + 1) * (n + 2)) div 2
      val mDefault = Int.min (mMax, 2 * n + 1)
      val m =
        case #numInterp opts of
          NONE => mDefault
        | SOME k =>
            if k < mMin orelse k > mMax then
              E.fail (E.InvalidConfig, "numInterp must lie in [n+2, (n+1)(n+2)/2]")
            else k

      (* Shift x0 safely inside [colLo, colHi] so +/- rhoBeg steps fit cleanly *)
      val xStart = RealVector.tabulate (n, fn j =>
        let
          val lj = RealVector.sub (colLo, j)
          val uj = RealVector.sub (colHi, j)
          val xj = C.clamp (lj, uj, RealVector.sub (x0, j))
        in
          if Real.isFinite lj andalso xj - lj < rhoBeg andalso xj > lj then
            if Real.isFinite uj then C.clamp (lj, uj, Real.min (lj + rhoBeg, 0.5 * (lj + uj)))
            else lj + rhoBeg
          else if Real.isFinite uj andalso uj - xj < rhoBeg andalso xj < uj then
            if Real.isFinite lj then C.clamp (lj, uj, Real.max (uj - rhoBeg, 0.5 * (lj + uj)))
            else uj - rhoBeg
          else xj
        end)

      (* Build initial m interpolation points around xStart *)
      val yPts = Array.array (m, xStart)
      val fVals = RealArray.array (m, 0.0)
      val () = RealArray.update (fVals, 0, evalF xStart)

      fun initPts k =
        if k >= m orelse !evalCount >= maxEvals then ()
        else
          let
            val pt =
              if k <= n then
                let
                  val j = k - 1
                  val xj = RealVector.sub (xStart, j)
                  val lj = RealVector.sub (colLo, j)
                  val uj = RealVector.sub (colHi, j)
                  val step =
                    if Real.isFinite uj andalso xj + rhoBeg > uj then
                      if Real.isFinite lj andalso xj - rhoBeg >= lj then ~rhoBeg
                      else uj - xj
                    else rhoBeg
                in
                  projectBox (colLo, colHi, RealVector.tabulate (n, fn i => if i = j then xj + step else RealVector.sub (xStart, i)))
                end
              else if k <= 2 * n then
                let
                  val j = k - n - 1
                  val xj = RealVector.sub (xStart, j)
                  val lj = RealVector.sub (colLo, j)
                  val uj = RealVector.sub (colHi, j)
                  val p1j = RealVector.sub (Array.sub (yPts, j + 1), j)
                  val step =
                    if p1j > xj then
                      if Real.isFinite lj andalso xj - rhoBeg < lj then
                        if Real.isFinite uj andalso xj + 2.0 * rhoBeg <= uj then 2.0 * rhoBeg
                        else 0.5 * (lj - xj)
                      else ~rhoBeg
                    else
                      if Real.isFinite uj andalso xj + rhoBeg <= uj then rhoBeg
                      else ~0.5 * rhoBeg
                in
                  projectBox (colLo, colHi, RealVector.tabulate (n, fn i => if i = j then xj + step else RealVector.sub (xStart, i)))
                end
              else
                (* Off-diagonal points for m > 2n + 1 *)
                let
                  val idx = k - 2 * n - 1
                  val i1 = idx mod n
                  val i2 = (i1 + 1 + (idx div n)) mod n
                  val p1 = Array.sub (yPts, i1 + 1)
                  val p2 = Array.sub (yPts, i2 + 1)
                in
                  projectBox (colLo, colHi, RealVector.tabulate (n, fn i =>
                    RealVector.sub (p1, i) + RealVector.sub (p2, i) - RealVector.sub (xStart, i)))
                end
          in
            Array.update (yPts, k, pt);
            RealArray.update (fVals, k, evalF pt);
            initPts (k + 1)
          end
      val () = initPts 1

      val actualM = Int.min (m, !evalCount)

      fun findBestIdx () : int =
        let
          fun go (k, bIdx, bVal) =
            if k >= actualM then bIdx
            else
              let val fk = RealArray.sub (fVals, k)
              in if fk < bVal then go (k + 1, k, fk) else go (k + 1, bIdx, bVal) end
        in go (1, 0, RealArray.sub (fVals, 0)) end

      fun findFarthestIdx (xCenter : RealVector.vector, skipIdx : int) : int * real =
        let
          fun go (k, fIdx, fDist) =
            if k >= actualM then (fIdx, fDist)
            else if k = skipIdx then go (k + 1, fIdx, fDist)
            else
              let val d = dist2 (Array.sub (yPts, k), xCenter)
              in if d > fDist then go (k + 1, k, d) else go (k + 1, fIdx, fDist) end
        in go (0, if skipIdx = 0 then 1 else 0, ~1.0) end

      val best0 = findBestIdx ()
      val x0Base = Array.sub (yPts, best0)
      val (cInit, gInit, hInit) =
        case fitMinFrobQuad (n, actualM, x0Base, yPts, fVals, 0.0, C.zerosVec n, C.zerosVec (n * n)) of
          SOME m0 => m0
        | NONE => (RealArray.sub (fVals, best0), C.zerosVec n, C.zerosVec (n * n))

      fun mainLoop (iter : int, bestIdx : int, xBase : RealVector.vector,
                    cMod : real, gMod : RealVector.vector, hMod : RealVector.vector,
                    rho : real, delta : real, noProg : int) : solution =
        let
          val xBest = Array.sub (yPts, bestIdx)
          val fBest = RealArray.sub (fVals, bestIdx)
        in
          if !evalCount >= maxEvals then
            {status = MaxEvals, objVal = sign * fBest, x = xBest,
             primalRes = boxViol (colLo, colHi, xBest), funcEvals = !evalCount, iterations = iter}
          else if rho <= rhoEnd andalso delta <= rhoEnd andalso noProg >= 2 then
            {status = Optimal, objVal = sign * fBest, x = xBest,
             primalRes = boxViol (colLo, colHi, xBest), funcEvals = !evalCount, iterations = iter}
          else
            let
              (* Shift model gradient to current xBest *)
              val sShift = vecSub (xBest, xBase)
              val (cAtBest, gAtBest, _) = shiftQuadModel (n, cMod, gMod, hMod, sShift)
              val sl = RealVector.tabulate (n, fn j => RealVector.sub (colLo, j) - RealVector.sub (xBest, j))
              val su = RealVector.tabulate (n, fn j => RealVector.sub (colHi, j) - RealVector.sub (xBest, j))
              val (dStep, predRed) = solveTrsBox (n, gAtBest, hMod, sl, su, delta)
              val dNorm = C.norm2 dStep

              fun shrinkRho () =
                if rho <= rhoEnd then
                  {status = Optimal, objVal = sign * fBest, x = xBest,
                   primalRes = boxViol (colLo, colHi, xBest), funcEvals = !evalCount, iterations = iter}
                else
                  let
                    val rhoNext =
                      if rho > 16.0 * rhoEnd then 0.1 * rho
                      else if rho > 2.0 * rhoEnd then Math.sqrt (rho * rhoEnd)
                      else rhoEnd
                    val deltaNext = Real.max (0.5 * rho, rhoNext)
                  in
                    mainLoop (iter + 1, bestIdx, xBase, cMod, gMod, hMod, rhoNext, deltaNext, 0)
                  end
            in
              if dNorm < 0.5 * rho then
                (* Check if any interpolation point is far away; if so, do geometry step, else shrink rho *)
                let val (farIdx, farDist) = findFarthestIdx (xBest, bestIdx)
                in
                  if farDist > 2.0 * Real.max (delta, rho) andalso !evalCount < maxEvals then
                    let
                      val coord = iter mod n
                      val xj = RealVector.sub (xBest, coord)
                      val lj = RealVector.sub (colLo, coord)
                      val uj = RealVector.sub (colHi, coord)
                      val dir = if (iter div n) mod 2 = 0 then rho else ~rho
                      val xjNew =
                        if Real.isFinite uj andalso xj + dir > uj then C.clamp (lj, uj, xj - rho)
                        else if Real.isFinite lj andalso xj + dir < lj then C.clamp (lj, uj, xj + rho)
                        else xj + dir
                      val xGeo = projectBox (colLo, colHi, RealVector.tabulate (n, fn i => if i = coord then xjNew else RealVector.sub (xBest, i)))
                      val fGeo = evalF xGeo
                      val () = (Array.update (yPts, farIdx, xGeo); RealArray.update (fVals, farIdx, fGeo))
                      val newBest = findBestIdx ()
                      val newXBase = Array.sub (yPts, newBest)
                      val (cShift, gShift, hShift) = shiftQuadModel (n, cMod, gMod, hMod, vecSub (newXBase, xBase))
                      val (c2, g2, h2) =
                        case fitMinFrobQuad (n, actualM, newXBase, yPts, fVals, cShift, gShift, hShift) of
                          SOME m2 => m2
                        | NONE => (cShift, gShift, hShift)
                    in
                      mainLoop (iter + 1, newBest, newXBase, c2, g2, h2, rho, Real.max (rho, 0.5 * delta), noProg + 1)
                    end
                  else shrinkRho ()
                end
              else
                let
                  val xNew = projectBox (colLo, colHi, vecAdd (xBest, dStep))
                  val fNew = evalF xNew
                  val actRed = fBest - fNew
                  val ratio =
                    if predRed > 1.0e~20 then actRed / predRed
                    else if actRed > 0.0 then 1.0
                    else ~1.0
                  val deltaNext =
                    if ratio <= 0.1 then Real.max (rho, Real.min (0.5 * delta, dNorm))
                    else if ratio <= 0.7 then Real.max (rho, Real.max (0.5 * delta, dNorm))
                    else Real.max (0.5 * delta, 2.0 * dNorm)
                  val (repIdx, _) = findFarthestIdx (if fNew < fBest then xNew else xBest, bestIdx)
                  (* Only overwrite if xNew is distinct from existing points *)
                  fun tooClose k =
                    if k >= actualM then false
                    else if k = repIdx then tooClose (k + 1)
                    else if dist2 (Array.sub (yPts, k), xNew) <= 1.0e~12 * Real.max (1.0, rho) then true
                    else tooClose (k + 1)
                  val () =
                    if not (tooClose 0) then
                      (Array.update (yPts, repIdx, xNew); RealArray.update (fVals, repIdx, fNew))
                    else if fNew < fBest then
                      (Array.update (yPts, bestIdx, xNew); RealArray.update (fVals, bestIdx, fNew))
                    else ()
                  val newBest = findBestIdx ()
                  val newXBase = Array.sub (yPts, newBest)
                  val (cShift, gShift, hShift) = shiftQuadModel (n, cMod, gMod, hMod, vecSub (newXBase, xBase))
                  val (c2, g2, h2) =
                    case fitMinFrobQuad (n, actualM, newXBase, yPts, fVals, cShift, gShift, hShift) of
                      SOME m2 => m2
                    | NONE => (cShift, gShift, hShift)
                  val noProgNext = if actRed > 1.0e~12 * Real.max (1.0, Real.abs fBest) then 0 else noProg + 1
                in
                  if noProgNext >= 2 * n + 4 andalso ratio <= 0.1 then shrinkRho ()
                  else mainLoop (iter + 1, newBest, newXBase, c2, g2, h2, rho, deltaNext, noProgNext)
                end
            end
        end
    in
      mainLoop (0, best0, x0Base, cInit, gInit, hInit, rhoBeg, rhoBeg, 0)
    end

  fun newuoa (opts : options) ({sense, x0, evalObj}) : solution =
    let
      val () = validateOptions opts
      val n = RealVector.length x0
      val () =
        if n < 0 then E.fail (E.InvalidModel, "x0 length invalid")
        else if n > #maxVars (#limits opts) then E.fail (E.LimitExceeded, "n exceeds maxVars")
        else C.checkFiniteVec ("x0", x0)
    in
      if n = 0 then
        {status = Optimal, objVal = evalObj x0, x = x0, primalRes = 0.0, funcEvals = 1, iterations = 0}
      else
        let
          val lo = RealVector.tabulate (n, fn _ => Real.negInf)
          val hi = RealVector.tabulate (n, fn _ => Real.posInf)
        in runQuadInterpDfo (opts, sense, x0, lo, hi, evalObj) end
    end

  fun bobyqa (opts : options) ({sense, x0, colLower, colUpper, evalObj}) : solution =
    let
      val () = validateOptions opts
      val n = RealVector.length x0
      val () =
        if n > #maxVars (#limits opts) then E.fail (E.LimitExceeded, "n exceeds maxVars")
        else (C.checkFiniteVec ("x0", x0);
              C.checkBoundVecs ("col", colLower, colUpper, n))
    in
      if n = 0 then
        {status = Optimal, objVal = evalObj x0, x = x0, primalRes = 0.0, funcEvals = 1, iterations = 0}
      else if not (checkBoxFeasible (colLower, colUpper)) then
        {status = Infeasible, objVal = Real.posInf, x = x0, primalRes = 1.0, funcEvals = 0, iterations = 0}
      else
        runQuadInterpDfo (opts, sense, x0, colLower, colUpper, evalObj)
    end

  (* ================================================================
     3. Powell COBYLA: Linear-Interpolation Trust Region for Constrained DFO
     ================================================================ *)

  fun cobyla (opts : options) ({sense, x0, colLower, colUpper, conLower, conUpper, evalObj, evalCon}) : solution =
    let
      val () = validateOptions opts
      val lim = #limits opts
      val n = RealVector.length x0
      val mOrig = RealVector.length conLower
      val () =
        if n > #maxVars lim then E.fail (E.LimitExceeded, "n exceeds maxVars")
        else if mOrig > #maxCons lim then E.fail (E.LimitExceeded, "m exceeds maxCons")
        else (C.checkFiniteVec ("x0", x0);
              C.checkBoundVecs ("col", colLower, colUpper, n);
              C.checkBoundVecs ("con", conLower, conUpper, mOrig))
    in
      if not (checkBoxFeasible (colLower, colUpper)) orelse not (checkBoxFeasible (conLower, conUpper)) then
        {status = Infeasible, objVal = Real.posInf, x = x0, primalRes = 1.0, funcEvals = 0, iterations = 0}
      else if n = 0 then
        let
          val f0 = evalObj x0
          val c0 = if mOrig = 0 then C.zerosVec 0 else evalCon x0
          fun viol (i, mx) =
            if i >= mOrig then mx
            else
              let val ci = RealVector.sub (c0, i)
                  val v1 = if Real.isFinite (RealVector.sub (conLower, i)) then Real.max (0.0, RealVector.sub (conLower, i) - ci) else 0.0
                  val v2 = if Real.isFinite (RealVector.sub (conUpper, i)) then Real.max (0.0, ci - RealVector.sub (conUpper, i)) else 0.0
              in viol (i + 1, Real.max (mx, Real.max (v1, v2))) end
          val v = viol (0, 0.0)
        in {status = if v <= 1.0e~6 then Optimal else Infeasible, objVal = f0, x = x0, primalRes = v, funcEvals = 1, iterations = 0} end
      else
        let
          val sign = case sense of Minimize => 1.0 | Maximize => ~1.0
          val evalCount = ref 0
          val maxEvals = Int.min (#maxFuncEvals opts, #maxFuncEvals lim)

          (* Collect all one-sided inequalities g_k(x) >= 0 from box bounds and nonlinear constraints *)
          datatype ineq_src =
              BoxLo of int * real
            | BoxHi of int * real
            | ConLo of int * real
            | ConHi of int * real

          val ineqsRev = ref ([] : ineq_src list)
          val () =
            let
              fun addBox j =
                if j >= n then ()
                else
                  (if Real.isFinite (RealVector.sub (colLower, j)) then ineqsRev := BoxLo (j, RealVector.sub (colLower, j)) :: !ineqsRev else ();
                   if Real.isFinite (RealVector.sub (colUpper, j)) then ineqsRev := BoxHi (j, RealVector.sub (colUpper, j)) :: !ineqsRev else ();
                   addBox (j + 1))
              fun addCon i =
                if i >= mOrig then ()
                else
                  (if Real.isFinite (RealVector.sub (conLower, i)) then ineqsRev := ConLo (i, RealVector.sub (conLower, i)) :: !ineqsRev else ();
                   if Real.isFinite (RealVector.sub (conUpper, i)) then ineqsRev := ConHi (i, RealVector.sub (conUpper, i)) :: !ineqsRev else ();
                   addCon (i + 1))
            in addBox 0; addCon 0 end
          val ineqs = Vector.fromList (List.rev (!ineqsRev))
          val mIneq = Vector.length ineqs

          fun evalAll (x : RealVector.vector) : real * RealVector.vector * real =
            let
              val () = evalCount := !evalCount + 1
              val f = sign * evalObj x
              val () = C.checkFinite ("evalObj", f)
              val cRaw = if mOrig = 0 then C.zerosVec 0 else evalCon x
              val () =
                if RealVector.length cRaw <> mOrig then E.fail (E.ShapeMismatch, "evalCon length mismatch")
                else C.checkFiniteVec ("evalCon", cRaw)
              val gVec = RealVector.tabulate (mIneq, fn k =>
                case Vector.sub (ineqs, k) of
                  BoxLo (j, lo) => RealVector.sub (x, j) - lo
                | BoxHi (j, hi) => hi - RealVector.sub (x, j)
                | ConLo (i, lo) => RealVector.sub (cRaw, i) - lo
                | ConHi (i, hi) => hi - RealVector.sub (cRaw, i))
              fun maxViol (k, mx) =
                if k >= mIneq then mx
                else maxViol (k + 1, Real.max (mx, Real.max (0.0, ~(RealVector.sub (gVec, k)))))
            in (f, gVec, maxViol (0, 0.0)) end

          (* Simplex of n+1 vertices: index 0 is best vertex *)
          val xInit = projectBox (colLower, colUpper, x0)
          val rhoBeg = #rhoBeg opts
          val rhoEnd = #rhoEnd opts
          val verts = Array.array (n + 1, xInit)
          val fSim = RealArray.array (n + 1, 0.0)
          val gSim = Array.array (n + 1, C.zerosVec mIneq)
          val vSim = RealArray.array (n + 1, 0.0)

          val (f0, g0, v0) = evalAll xInit
          val () = (RealArray.update (fSim, 0, f0); Array.update (gSim, 0, g0); RealArray.update (vSim, 0, v0))
          val () =
            let
              fun initV k =
                if k > n orelse !evalCount >= maxEvals then ()
                else
                  let
                    val j = k - 1
                    val xj = RealVector.sub (xInit, j)
                    val uj = RealVector.sub (colUpper, j)
                    val lj = RealVector.sub (colLower, j)
                    val step = if Real.isFinite uj andalso xj + rhoBeg > uj andalso (not (Real.isFinite lj) orelse xj - rhoBeg >= lj)
                               then ~rhoBeg else rhoBeg
                    val vk = RealVector.tabulate (n, fn i => if i = j then xj + step else RealVector.sub (xInit, i))
                    val (fk, gk, vlk) = evalAll vk
                  in
                    Array.update (verts, k, vk);
                    RealArray.update (fSim, k, fk);
                    Array.update (gSim, k, gk);
                    RealArray.update (vSim, k, vlk);
                    initV (k + 1)
                  end
            in initV 1 end

          fun swapVert (a : int, b : int) : unit =
            if a = b then ()
            else
              let
                val xa = Array.sub (verts, a)
                val fa = RealArray.sub (fSim, a)
                val ga = Array.sub (gSim, a)
                val va = RealArray.sub (vSim, a)
              in
                Array.update (verts, a, Array.sub (verts, b));
                RealArray.update (fSim, a, RealArray.sub (fSim, b));
                Array.update (gSim, a, Array.sub (gSim, b));
                RealArray.update (vSim, a, RealArray.sub (vSim, b));
                Array.update (verts, b, xa);
                RealArray.update (fSim, b, fa);
                Array.update (gSim, b, ga);
                RealArray.update (vSim, b, va)
              end

          fun promoteBest (mu : real) : unit =
            let
              fun merit k = RealArray.sub (fSim, k) + mu * RealArray.sub (vSim, k)
              fun scan (k, bIdx, bM) =
                if k > n then bIdx
                else
                  let val mk = merit k
                  in if mk < bM then scan (k + 1, k, mk) else scan (k + 1, bIdx, bM) end
              val best = scan (1, 0, merit 0)
            in swapVert (0, best) end

          (* Fit linear models for f and all mIneq constraints from simplex vertices *)
          fun fitLinearModels () : (RealVector.vector * RealVector.vector vector) option =
            let
              val v0 = Array.sub (verts, 0)
              val matArr = RealArray.array (n * n, 0.0)
              fun fillR i =
                if i >= n then ()
                else
                  let val vi = Array.sub (verts, i + 1)
                      fun fillC j =
                        if j >= n then ()
                        else (RealArray.update (matArr, i * n + j, RealVector.sub (vi, j) - RealVector.sub (v0, j)); fillC (j + 1))
                  in fillC 0; fillR (i + 1) end
              val () = fillR 0
              val mat = RealArray.vector matArr
              val df = RealVector.tabulate (n, fn i => RealArray.sub (fSim, i + 1) - RealArray.sub (fSim, 0))
            in
              case C.denseSolve (n, mat, df) of
                NONE => NONE
              | SOME gf =>
                  let
                    val g0 = Array.sub (gSim, 0)
                    val gGrads = Vector.tabulate (mIneq, fn cIdx =>
                      let
                        val dg = RealVector.tabulate (n, fn i =>
                          RealVector.sub (Array.sub (gSim, i + 1), cIdx) - RealVector.sub (g0, cIdx))
                      in
                        case C.denseSolve (n, mat, dg) of
                          SOME gc => gc
                        | NONE => C.zerosVec n
                      end)
                  in SOME (gf, gGrads) end
            end

          val socOpts : OptSocp.options = {
            tolFeas = 1.0e~7, tolGap = 1.0e~7, tolInfeas = 1.0e~7,
            maxIter = 80, limits = lim
          }

          (* Solve COBYLA exact L2 trust-region linear subproblem via OptSocp:
             min_{||d||_2 <= rho, eta >= 0} gf^T d + mu * eta
             s.t. g0_k + gc_k^T d + eta >= 0  for all k *)
          fun solveTrustSubCobyla (gf : RealVector.vector, g0 : RealVector.vector,
                                   gGrads : RealVector.vector vector, rho : real, mu : real)
              : RealVector.vector * real =
            if mIneq = 0 then
              let val gn = C.norm2 gf
              in if gn <= 1.0e~18 then (C.zerosVec n, 0.0)
                 else (RealVector.map (fn v => ~(rho / gn) * v) gf, rho * gn) end
            else
              let
                val nVar = n + 1 (* d[0..n-1], eta *)
                val cObj = RealVector.tabulate (nVar, fn j => if j < n then RealVector.sub (gf, j) else mu)
                val trips = ref ([] : (int * int * real) list)
                val hRev = ref ([] : real list)
                (* NonNeg rows: 0..mIneq-1 for -gc_k^T d - eta + s_k = g0_k, plus row mIneq for -eta + s = 0 *)
                val () =
                  let
                    fun addC k =
                      if k >= mIneq then ()
                      else
                        let val gc = Vector.sub (gGrads, k)
                            fun addJ j =
                              if j >= n then ()
                              else
                                let val v = RealVector.sub (gc, j)
                                in if Real.abs v > 0.0 then trips := (k, j, ~v) :: !trips else (); addJ (j + 1) end
                        in
                          addJ 0;
                          trips := (k, n, ~1.0) :: !trips;
                          hRev := RealVector.sub (g0, k) :: !hRev;
                          addC (k + 1)
                        end
                  in addC 0 end
                val () = (trips := (mIneq, n, ~1.0) :: !trips; hRev := 0.0 :: !hRev)
                val nnRows = mIneq + 1
                (* SOC block: (rho, d) in Q_{n+1} <=> G_soc * [d; eta] + s = [rho; 0..0], G_soc = [0; -I_n, 0] *)
                val () = hRev := rho :: !hRev
                val () =
                  let
                    fun addSoc j =
                      if j >= n then ()
                      else (trips := (nnRows + 1 + j, j, ~1.0) :: !trips;
                            hRev := 0.0 :: !hRev;
                            addSoc (j + 1))
                  in addSoc 0 end
                val gMat = SparseMat.fromTriplets TensorDtype.f64 {
                  rows = nnRows + n + 1, cols = nVar, entries = !trips
                }
                val hVec = RealVector.fromList (List.rev (!hRev))
                val sol = OptSocp.solve socOpts {
                  sense = Minimize, c = cObj, objOffset = 0.0,
                  a = NONE, b = NONE, g = gMat, h = hVec,
                  cones = [OptSocp.NonNeg nnRows, OptSocp.Soc (n + 1)]
                }
                val d = RealVector.tabulate (n, fn j => RealVector.sub (#x sol, j))
                val eta = Real.max (0.0, RealVector.sub (#x sol, n))
                val v0 =
                  let fun mx (k, a) = if k >= mIneq then a else mx (k + 1, Real.max (a, Real.max (0.0, ~(RealVector.sub (g0, k)))))
                  in mx (0, 0.0) end
                val predRed = (mu * v0) - (C.dot (gf, d) + mu * eta)
              in
                (d, predRed)
              end
              handle _ =>
                let val gn = C.norm2 gf
                in if gn <= 1.0e~18 then (C.zerosVec n, 0.0)
                   else (RealVector.map (fn v => ~(0.5 * rho / gn) * v) gf, 0.5 * rho * gn) end

          fun rebuildSimplex (rho : real) : unit =
            let
              val x0v = Array.sub (verts, 0)
              fun go k =
                if k > n orelse !evalCount >= maxEvals then ()
                else
                  let
                    val j = k - 1
                    val vk = RealVector.tabulate (n, fn i => if i = j then RealVector.sub (x0v, i) + rho else RealVector.sub (x0v, i))
                    val (fk, gk, vlk) = evalAll vk
                  in
                    Array.update (verts, k, vk);
                    RealArray.update (fSim, k, fk);
                    Array.update (gSim, k, gk);
                    RealArray.update (vSim, k, vlk);
                    go (k + 1)
                  end
            in go 1 end

          fun findFarthestVert () : int * real =
            let
              val v0 = Array.sub (verts, 0)
              fun go (k, bI, bD) =
                if k > n then (bI, bD)
                else
                  let val d = dist2 (Array.sub (verts, k), v0)
                  in if d > bD then go (k + 1, k, d) else go (k + 1, bI, bD) end
            in go (1, 1, ~1.0) end

          fun loop (iter : int, rho : real, mu : real, stall : int) : solution =
            let
              val () = promoteBest mu
              val xBest = Array.sub (verts, 0)
              val fBest = RealArray.sub (fSim, 0)
              val gBest = Array.sub (gSim, 0)
              val vBest = RealArray.sub (vSim, 0)
            in
              if !evalCount >= maxEvals then
                {status = MaxEvals, objVal = sign * fBest, x = xBest,
                 primalRes = vBest, funcEvals = !evalCount, iterations = iter}
              else if rho <= rhoEnd andalso stall >= 2 then
                {status = if vBest <= 1.0e~5 then Optimal else Infeasible,
                 objVal = sign * fBest, x = xBest, primalRes = vBest,
                 funcEvals = !evalCount, iterations = iter}
              else
                case fitLinearModels () of
                  NONE =>
                    if rho <= rhoEnd then
                      {status = if vBest <= 1.0e~5 then Optimal else Stalled,
                       objVal = sign * fBest, x = xBest, primalRes = vBest,
                       funcEvals = !evalCount, iterations = iter}
                    else (rebuildSimplex rho; loop (iter + 1, 0.5 * rho, mu, stall + 1))
                | SOME (gf, gGrads) =>
                    let
                      val muUse = Real.max (mu, 2.0 * C.norm2 gf + 10.0)
                      val (d, predRed) = solveTrustSubCobyla (gf, gBest, gGrads, rho, muUse)
                      val dNorm = C.norm2 d
                    in
                      if dNorm < 0.25 * rho orelse predRed <= 1.0e~12 * Real.max (1.0, Real.abs fBest) then
                        if rho <= rhoEnd then
                          {status = if vBest <= 1.0e~5 then Optimal else Infeasible,
                           objVal = sign * fBest, x = xBest, primalRes = vBest,
                           funcEvals = !evalCount, iterations = iter}
                        else
                          let val rhoNext = Real.max (rhoEnd, 0.5 * rho)
                          in rebuildSimplex rhoNext; loop (iter + 1, rhoNext, muUse, stall + 1) end
                      else
                        let
                          val xNew = vecAdd (xBest, d)
                          val (fNew, gNew, vNew) = evalAll xNew
                          val phiOld = fBest + muUse * vBest
                          val phiNew = fNew + muUse * vNew
                          val actRed = phiOld - phiNew
                          val ratio = if predRed > 1.0e~18 then actRed / predRed else if actRed > 0.0 then 1.0 else ~1.0
                          val (farIdx, farDist) = findFarthestVert ()
                          val () =
                            if actRed > 0.0 orelse farDist > 2.0 * rho then
                              (Array.update (verts, farIdx, xNew);
                               RealArray.update (fSim, farIdx, fNew);
                               Array.update (gSim, farIdx, gNew);
                               RealArray.update (vSim, farIdx, vNew))
                            else ()
                          val improved = actRed > 1.0e~12 * Real.max (1.0, Real.abs phiOld)
                        in
                          if improved then
                            let val rhoNext = if ratio > 0.75 andalso dNorm >= 0.9 * rho then Real.min (rhoBeg * 2.0, 1.5 * rho) else rho
                            in loop (iter + 1, rhoNext, muUse, 0) end
                          else if stall >= n + 2 then
                            if rho <= rhoEnd then
                              {status = if vBest <= 1.0e~5 then Optimal else Infeasible,
                               objVal = sign * fBest, x = xBest, primalRes = vBest,
                               funcEvals = !evalCount, iterations = iter}
                            else
                              let val rhoNext = Real.max (rhoEnd, 0.5 * rho)
                              in rebuildSimplex rhoNext; loop (iter + 1, rhoNext, muUse, 0) end
                          else
                            loop (iter + 1, rho, muUse, stall + 1)
                        end
                    end
            end
        in
          loop (0, rhoBeg, 10.0, 0)
        end
    end

  (* ================================================================
     4. DFO-LS (`e04ff`/`e04fg`): Derivative-Free Gauss-Newton Trust Region
     ================================================================ *)

  fun dfoLs (opts : options) ({x0, colLower, colUpper, m, evalRes}) : ls_solution =
    let
      val () = validateOptions opts
      val lim = #limits opts
      val n = RealVector.length x0
      val () =
        if m < 0 then E.fail (E.InvalidModel, "m must be non-negative")
        else if n > #maxVars lim then E.fail (E.LimitExceeded, "n exceeds maxVars")
        else if m > #maxCons lim then E.fail (E.LimitExceeded, "m exceeds maxCons")
        else (C.checkFiniteVec ("x0", x0);
              C.checkBoundVecs ("col", colLower, colUpper, n))
    in
      if not (checkBoxFeasible (colLower, colUpper)) then
        {status = Infeasible, cost = Real.posInf, x = x0, residuals = C.zerosVec m,
         primalRes = 1.0, funcEvals = 0, iterations = 0}
      else if n = 0 orelse m = 0 then
        let val r0 = if m = 0 then C.zerosVec 0 else evalRes x0
        in {status = Optimal, cost = 0.5 * C.dot (r0, r0), x = projectBox (colLower, colUpper, x0),
            residuals = r0, primalRes = 0.0, funcEvals = 1, iterations = 0} end
      else
        let
          val evalCount = ref 0
          val maxEvals = Int.min (#maxFuncEvals opts, #maxFuncEvals lim)
          val rhoEnd = #rhoEnd opts
          val rhoBeg =
            let
              fun minS (j, r) =
                if j >= n then r
                else
                  let val lo = RealVector.sub (colLower, j)
                      val hi = RealVector.sub (colUpper, j)
                  in if Real.isFinite lo andalso Real.isFinite hi andalso hi > lo
                     then minS (j + 1, Real.min (r, 0.5 * (hi - lo)))
                     else minS (j + 1, r) end
            in Real.max (rhoEnd, minS (0, #rhoBeg opts)) end

          fun evalR (x : RealVector.vector) : RealVector.vector * real =
            let
              val () = evalCount := !evalCount + 1
              val r = evalRes x
              val () =
                if RealVector.length r <> m then E.fail (E.ShapeMismatch, "evalRes length must equal m")
                else C.checkFiniteVec ("evalRes", r)
            in (r, 0.5 * C.dot (r, r)) end

          val xStart = projectBox (colLower, colUpper, x0)
          val yPts = Array.array (n + 1, xStart)
          val rVals = Array.array (n + 1, C.zerosVec m)
          val cVals = RealArray.array (n + 1, 0.0)

          val (r0, c0) = evalR xStart
          val () = (Array.update (rVals, 0, r0); RealArray.update (cVals, 0, c0))

          fun buildInterpSet (xCenter : RealVector.vector, rCenter : RealVector.vector, cCenter : real, step : real) : unit =
            let
              val () = (Array.update (yPts, 0, xCenter); Array.update (rVals, 0, rCenter); RealArray.update (cVals, 0, cCenter))
              fun go k =
                if k > n orelse !evalCount >= maxEvals then ()
                else
                  let
                    val j = k - 1
                    val xj = RealVector.sub (xCenter, j)
                    val lj = RealVector.sub (colLower, j)
                    val uj = RealVector.sub (colUpper, j)
                    val h =
                      if Real.isFinite uj andalso xj + step > uj then
                        if Real.isFinite lj andalso xj - step >= lj then ~step
                        else uj - xj
                      else step
                    val yk = projectBox (colLower, colUpper,
                      RealVector.tabulate (n, fn i => if i = j then xj + h else RealVector.sub (xCenter, i)))
                    val (rk, ck) = evalR yk
                  in
                    Array.update (yPts, k, yk);
                    Array.update (rVals, k, rk);
                    RealArray.update (cVals, k, ck);
                    go (k + 1)
                  end
            in go 1 end

          val () = buildInterpSet (xStart, r0, c0, rhoBeg)

          fun findBest () : int =
            let
              fun go (k, bI, bC) =
                if k > n then bI
                else let val ck = RealArray.sub (cVals, k)
                     in if ck < bC then go (k + 1, k, ck) else go (k + 1, bI, bC) end
            in go (1, 0, RealArray.sub (cVals, 0)) end

          fun findFarthest (xC : RealVector.vector, skip : int) : int * real =
            let
              fun go (k, fI, fD) =
                if k > n then (fI, fD)
                else if k = skip then go (k + 1, fI, fD)
                else
                  let val d = dist2 (Array.sub (yPts, k), xC)
                  in if d > fD then go (k + 1, k, d) else go (k + 1, fI, fD) end
            in go (0, if skip = 0 then 1 else 0, ~1.0) end

          (* Build linear Jacobian model J (m x n) from (n+1) interpolation points *)
          fun buildJacModel (bestIdx : int) : RealVector.vector option =
            let
              val xB = Array.sub (yPts, bestIdx)
              val rB = Array.sub (rVals, bestIdx)
              val dArr = RealArray.array (n * n, 0.0)
              val drArr = RealArray.array (n * m, 0.0)
              fun fill (k, row) =
                if k > n then ()
                else if k = bestIdx then fill (k + 1, row)
                else
                  let
                    val yk = Array.sub (yPts, k)
                    val rk = Array.sub (rVals, k)
                    fun fD j = if j >= n then () else (RealArray.update (dArr, row * n + j, RealVector.sub (yk, j) - RealVector.sub (xB, j)); fD (j + 1))
                    fun fR i = if i >= m then () else (RealArray.update (drArr, row * m + i, RealVector.sub (rk, i) - RealVector.sub (rB, i)); fR (i + 1))
                  in fD 0; fR 0; fill (k + 1, row + 1) end
              val () = fill (0, 0)
              val dT = Tensor.fromRealVector ([n, n], RealArray.vector dArr)
              val drT = Tensor.fromRealVector ([n, m], RealArray.vector drArr)
              (* Solve D * J^T = dR -> J^T is [n, m] *)
              val jtT = Lapack.solve (dT, drT)
              val jtV = Tensor.toRealVector jtT
              (* Transpose to [m, n] *)
              val jMat = RealVector.tabulate (m * n, fn idx =>
                let val i = idx div n
                    val j = idx mod n
                in RealVector.sub (jtV, j * m + i) end)
              fun allFin i = if i >= m * n then true else if Real.isFinite (RealVector.sub (jMat, i)) then allFin (i + 1) else false
            in
              if allFin 0 then SOME jMat else NONE
            end
            handle _ => NONE

          fun loop (iter : int, rho : real, delta : real, stall : int) : ls_solution =
            let
              val bestIdx = findBest ()
              val xBest = Array.sub (yPts, bestIdx)
              val rBest = Array.sub (rVals, bestIdx)
              val cBest = RealArray.sub (cVals, bestIdx)
            in
              if !evalCount >= maxEvals then
                {status = MaxEvals, cost = cBest, x = xBest, residuals = rBest,
                 primalRes = boxViol (colLower, colUpper, xBest), funcEvals = !evalCount, iterations = iter}
              else if (rho <= rhoEnd andalso delta <= rhoEnd andalso stall >= 2) orelse cBest <= 1.0e~26 then
                {status = Optimal, cost = cBest, x = xBest, residuals = rBest,
                 primalRes = boxViol (colLower, colUpper, xBest), funcEvals = !evalCount, iterations = iter}
              else
                case buildJacModel bestIdx of
                  NONE =>
                    if rho <= rhoEnd then
                      {status = Optimal, cost = cBest, x = xBest, residuals = rBest,
                       primalRes = boxViol (colLower, colUpper, xBest), funcEvals = !evalCount, iterations = iter}
                    else
                      let val rhoNext = Real.max (rhoEnd, 0.25 * rho)
                      in buildInterpSet (xBest, rBest, cBest, rhoNext);
                         loop (iter + 1, rhoNext, rhoNext, stall + 1) end
                | SOME jMat =>
                    let
                      val g = C.denseMatVecT (m, n, jMat, rBest)
                      (* H = J^T J *)
                      val hArr = RealArray.array (n * n, 0.0)
                      fun accH i =
                        if i >= m then ()
                        else
                          let val base = i * n
                              fun loA a =
                                if a >= n then ()
                                else
                                  let val jia = RealVector.sub (jMat, base + a)
                                      fun loB b =
                                        if b >= n then ()
                                        else
                                          let val v = jia * RealVector.sub (jMat, base + b)
                                          in
                                            RealArray.update (hArr, a * n + b, RealArray.sub (hArr, a * n + b) + v);
                                            if a <> b then RealArray.update (hArr, b * n + a, RealArray.sub (hArr, b * n + a) + v) else ();
                                            loB (b + 1)
                                          end
                                  in loB a; loA (a + 1) end
                          in loA 0; accH (i + 1) end
                      val () = accH 0
                      val sl = RealVector.tabulate (n, fn j => RealVector.sub (colLower, j) - RealVector.sub (xBest, j))
                      val su = RealVector.tabulate (n, fn j => RealVector.sub (colUpper, j) - RealVector.sub (xBest, j))
                      val (dStep, predRed) = solveTrsBox (n, g, RealArray.vector hArr, sl, su, delta)
                      val dNorm = C.norm2 dStep

                      fun shrinkAndRebuild () =
                        if rho <= rhoEnd then
                          {status = Optimal, cost = cBest, x = xBest, residuals = rBest,
                           primalRes = boxViol (colLower, colUpper, xBest), funcEvals = !evalCount, iterations = iter}
                        else
                          let val rhoNext = Real.max (rhoEnd, 0.2 * rho)
                          in buildInterpSet (xBest, rBest, cBest, rhoNext);
                             loop (iter + 1, rhoNext, Real.max (rhoNext, 0.5 * delta), 0) end
                    in
                      if dNorm < 0.25 * rho orelse predRed <= 1.0e~20 then
                        shrinkAndRebuild ()
                      else
                        let
                          val xNew = projectBox (colLower, colUpper, vecAdd (xBest, dStep))
                          val (rNew, cNew) = evalR xNew
                          val actRed = cBest - cNew
                          val ratio = if predRed > 1.0e~24 then actRed / predRed else if actRed > 0.0 then 1.0 else ~1.0
                          val deltaNext =
                            if ratio < 0.1 then Real.max (rho, 0.5 * Real.min (delta, dNorm))
                            else if ratio > 0.7 then Real.min (1.0e6, Real.max (delta, 2.0 * dNorm))
                            else Real.max (rho, delta)
                          val (farIdx, _) = findFarthest (if cNew < cBest then xNew else xBest, bestIdx)
                          val () =
                            (Array.update (yPts, farIdx, xNew);
                             Array.update (rVals, farIdx, rNew);
                             RealArray.update (cVals, farIdx, cNew))
                          val stallNext = if actRed > 1.0e~14 * Real.max (1.0, cBest) then 0 else stall + 1
                        in
                          if stallNext >= n + 3 andalso ratio < 0.1 then shrinkAndRebuild ()
                          else loop (iter + 1, rho, deltaNext, stallNext)
                        end
                    end
            end
        in
          loop (0, rhoBeg, rhoBeg, 0)
        end
    end

  (* ================================================================
     5. Nelder-Mead Simplex Wrapper (`e04cb`)
     ================================================================ *)

  fun nelderMead (opts : options) ({sense, x0, step, evalObj}) : solution =
    let
      val () = validateOptions opts
      val lim = #limits opts
      val n = RealVector.length x0
      val () =
        if n > #maxVars lim then E.fail (E.LimitExceeded, "n exceeds maxVars")
        else C.checkFiniteVec ("x0", x0)
      val stepVec =
        case step of
          NONE => RealVector.tabulate (n, fn _ => #rhoBeg opts)
        | SOME sv =>
            if RealVector.length sv <> n then E.fail (E.ShapeMismatch, "step length must equal x0 length")
            else (C.checkFiniteVec ("step", sv); sv)
    in
      if n = 0 then
        {status = Optimal, objVal = evalObj x0, x = x0, primalRes = 0.0, funcEvals = 1, iterations = 0}
      else
        let
          val sign = case sense of Minimize => 1.0 | Maximize => ~1.0
          val evalCount = ref 0
          val maxEvals = Int.min (#maxFuncEvals opts, #maxFuncEvals lim)
          fun wrappedObj x =
            let
              val () = evalCount := !evalCount + 1
              val v = sign * evalObj x
            in
              if Real.isFinite v then v
              else E.fail (E.NonFiniteInput, "evalObj returned non-finite value")
            end
          val res =
            Optimize.nelderMead {
              objective = wrappedObj,
              initial = x0,
              step = stepVec,
              tol = #rhoEnd opts,
              maxIter = Int.max (1, maxEvals div Int.max (2, n + 1))
            }
            handle MathError.Error {msg, ...} => E.fail (E.InvalidConfig, msg)
          val st = if #converged res then Optimal else MaxEvals
        in
          {status = st, objVal = sign * (#objective res), x = #params res,
           primalRes = 0.0, funcEvals = !evalCount, iterations = #iterations res}
        end
    end
end
