(* Sparse and dense linear programming (LP) solver: presolve and exact
   primal/dual postsolve, Ruiz equilibration, dual revised simplex with
   steepest-edge pricing, Harris two-pass bound-flipping ratio test, and
   Forrest-Tomlin eta updates over `SparseLu`, Mehrotra predictor-corrector
   primal-dual sparse IPM over `SparseLdlt` with Gondzio centrality correctors
   and optional crossover, plus exact objective and RHS sensitivity ranging.

   Implements: OPT_LP *)
structure OptLp :> OPT_LP =
struct
  structure E = OptError
  structure L = OptLimits
  structure C = OptCommon

  datatype status =
      Optimal
    | Infeasible
    | Unbounded
    | InfeasibleOrUnbounded
    | MaxIter
    | MaxEvals
    | MaxNodes
    | Stalled
    | Suboptimal

  datatype sense =
      Minimize
    | Maximize

  datatype method =
      DualSimplex
    | Ipm
    | Auto

  datatype basis_status =
      Basic
    | AtLower
    | AtUpper
    | FreeSuperbasic
    | Fixed

  type problem = {
    sense : sense,
    c : RealVector.vector,
    objOffset : real,
    a : SparseMat.f64,
    rowLower : RealVector.vector,
    rowUpper : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector
  }

  type options = {
    method : method,
    presolve : bool,
    scale : bool,
    crossover : bool,
    tolFeas : real,
    tolOpt : real,
    tolGap : real,
    maxIter : int,
    refactorFreq : int,
    limits : OptLimits.t
  }

  type ranging = {
    objLower : RealVector.vector,
    objUpper : RealVector.vector,
    rhsLower : RealVector.vector,
    rhsUpper : RealVector.vector
  }

  type solution = {
    status : status,
    objVal : real,
    x : RealVector.vector,
    y : RealVector.vector,
    z : RealVector.vector,
    rowActivity : RealVector.vector,
    colStatus : basis_status vector,
    rowStatus : basis_status vector,
    primalRes : real,
    dualRes : real,
    dualityGap : real,
    iterations : int,
    presolveElimRows : int,
    presolveElimCols : int,
    infeasibleRay : RealVector.vector option,
    unboundedRay : RealVector.vector option
  }

  val defaultOptions : options = {
    method = Auto,
    presolve = true,
    scale = true,
    crossover = true,
    tolFeas = 1.0e~8,
    tolOpt = 1.0e~8,
    tolGap = 1.0e~8,
    maxIter = 5000,
    refactorFreq = 40,
    limits = L.default
  }

  fun statusToString st =
    case st of
      Optimal => "Optimal"
    | Infeasible => "Infeasible"
    | Unbounded => "Unbounded"
    | InfeasibleOrUnbounded => "InfeasibleOrUnbounded"
    | MaxIter => "MaxIter"
    | MaxEvals => "MaxEvals"
    | MaxNodes => "MaxNodes"
    | Stalled => "Stalled"
    | Suboptimal => "Suboptimal"

  fun validateOptions (opts : options) : unit =
    let
      val () = L.validate (#limits opts)
      val () =
        if not (Real.isFinite (#tolFeas opts)) orelse #tolFeas opts <= 0.0 then
          E.fail (E.InvalidConfig, "tolFeas must be finite and positive")
        else if not (Real.isFinite (#tolOpt opts)) orelse #tolOpt opts <= 0.0 then
          E.fail (E.InvalidConfig, "tolOpt must be finite and positive")
        else if not (Real.isFinite (#tolGap opts)) orelse #tolGap opts <= 0.0 then
          E.fail (E.InvalidConfig, "tolGap must be finite and positive")
        else if #maxIter opts <= 0 then
          E.fail (E.InvalidConfig, "maxIter must be positive")
        else if #refactorFreq opts <= 0 then
          E.fail (E.InvalidConfig, "refactorFreq must be positive")
        else ()
    in
      ()
    end

  fun validateProblem (lim : L.t, prob : problem) : int * int =
    let
      val (m, n) = SparseMat.shape (#a prob)
      val nnz = SparseMat.nnz (#a prob)
      val () =
        if n > #maxVars lim then
          E.fail (E.LimitExceeded, "number of variables " ^ Int.toString n ^ " exceeds maxVars")
        else if m > #maxCons lim then
          E.fail (E.LimitExceeded, "number of constraints " ^ Int.toString m ^ " exceeds maxCons")
        else if nnz > #maxNnz lim then
          E.fail (E.LimitExceeded, "number of nonzeros " ^ Int.toString nnz ^ " exceeds maxNnz")
        else ()
      val () =
        if RealVector.length (#c prob) <> n then
          E.fail (E.ShapeMismatch, "objective vector c length does not match cols(A)")
        else ()
      val () = C.checkFinite ("objOffset", #objOffset prob)
      val () = C.checkFiniteVec ("c", #c prob)
      val () = C.checkFiniteSparse ("A", #a prob)
      val () = C.checkBoundVecs ("row", #rowLower prob, #rowUpper prob, m)
      val () = C.checkBoundVecs ("col", #colLower prob, #colUpper prob, n)
    in
      (m, n)
    end

  fun emptySolution (m : int, n : int, st : status, iters : int, er : int, ec : int,
                     infRay : RealVector.vector option, unbRay : RealVector.vector option) : solution = {
    status = st,
    objVal = 0.0,
    x = C.zerosVec n,
    y = C.zerosVec m,
    z = C.zerosVec n,
    rowActivity = C.zerosVec m,
    colStatus = Vector.tabulate (n, fn _ => AtLower),
    rowStatus = Vector.tabulate (m, fn _ => Basic),
    primalRes = 0.0,
    dualRes = 0.0,
    dualityGap = 0.0,
    iterations = iters,
    presolveElimRows = er,
    presolveElimCols = ec,
    infeasibleRay = infRay,
    unboundedRay = unbRay
  }

  (* Compute exact primal residual, dual residual, and relative duality gap for Minimize form. *)
  fun computeResiduals (c : RealVector.vector, a : SparseMat.f64,
                        rL : RealVector.vector, rU : RealVector.vector,
                        cL : RealVector.vector, cU : RealVector.vector,
                        x : RealVector.vector, y : RealVector.vector, z : RealVector.vector)
      : {ax : RealVector.vector, pRes : real, dRes : real, gap : real} =
    let
      val (m, n) = SparseMat.shape a
      val ax = C.spmvSafe (a, x)
      val aty = C.spmvTSafe (a, y)
      fun pLoop (i, mx) =
        if i >= m then mx
        else
          let
            val v = RealVector.sub (ax, i)
            val lo = RealVector.sub (rL, i)
            val hi = RealVector.sub (rU, i)
            val violLo = if Real.isFinite lo then Real.max (0.0, lo - v) else 0.0
            val violHi = if Real.isFinite hi then Real.max (0.0, v - hi) else 0.0
          in
            pLoop (i + 1, Real.max (mx, Real.max (violLo, violHi)))
          end
      fun bLoop (j, mx) =
        if j >= n then mx
        else
          let
            val v = RealVector.sub (x, j)
            val lo = RealVector.sub (cL, j)
            val hi = RealVector.sub (cU, j)
            val violLo = if Real.isFinite lo then Real.max (0.0, lo - v) else 0.0
            val violHi = if Real.isFinite hi then Real.max (0.0, v - hi) else 0.0
          in
            bLoop (j + 1, Real.max (mx, Real.max (violLo, violHi)))
          end
      fun dLoop (j, mx) =
        if j >= n then mx
        else
          let
            val r = Real.abs (RealVector.sub (aty, j) + RealVector.sub (z, j) - RealVector.sub (c, j))
          in
            dLoop (j + 1, Real.max (mx, r))
          end
      val pRes = bLoop (0, pLoop (0, 0.0))
      val dRes = dLoop (0, 0.0)
      val pObj = C.dot (c, x)
      fun dualObjRow (i, acc) =
        if i >= m then acc
        else
          let
            val yi = RealVector.sub (y, i)
            val term =
              if yi > 0.0 then
                let val lo = RealVector.sub (rL, i)
                in if Real.isFinite lo then yi * lo else 0.0 end
              else if yi < 0.0 then
                let val hi = RealVector.sub (rU, i)
                in if Real.isFinite hi then yi * hi else 0.0 end
              else 0.0
          in
            dualObjRow (i + 1, acc + term)
          end
      fun dualObjCol (j, acc) =
        if j >= n then acc
        else
          let
            val zj = RealVector.sub (z, j)
            val term =
              if zj > 0.0 then
                let val lo = RealVector.sub (cL, j)
                in if Real.isFinite lo then zj * lo else 0.0 end
              else if zj < 0.0 then
                let val hi = RealVector.sub (cU, j)
                in if Real.isFinite hi then zj * hi else 0.0 end
              else 0.0
          in
            dualObjCol (j + 1, acc + term)
          end
      val dObj = dualObjCol (0, dualObjRow (0, 0.0))
      val gap = Real.abs (pObj - dObj) / (1.0 + Real.max (Real.abs pObj, Real.abs dObj))
    in
      {ax = ax, pRes = pRes, dRes = dRes, gap = gap}
    end

  (* ================================================================
     1. LP Presolve & Exact Primal/Dual Postsolve + Ruiz Equilibration
     ================================================================ *)

  datatype undo_step =
      UndoFixCol of {col : int, value : real, cVal : real, status : basis_status,
                     colEntries : (int * real) list}
    | UndoEmptyRow of {row : int}
    | UndoRedundantRow of {row : int}
    | UndoRowSingleton of {row : int, col : int, coeff : real,
                           oldColL : real, oldColU : real,
                           newColL : real, newColU : real}

  type presolved = {
    mOrig : int,
    nOrig : int,
    mRed : int,
    nRed : int,
    rowMap : int vector,         (* reduced row idx -> orig row idx *)
    colMap : int vector,         (* reduced col idx -> orig col idx *)
    cRed : RealVector.vector,
    offsetDelta : real,
    aRed : SparseMat.f64,
    rLRed : RealVector.vector,
    rURed : RealVector.vector,
    cLRed : RealVector.vector,
    cURed : RealVector.vector,
    elimRows : int,
    elimCols : int,
    undoStack : undo_step list
  }

  datatype presolve_outcome =
      PsReduced of presolved
    | PsInfeasible
    | PsUnbounded of RealVector.vector

  fun presolveLp (tolFeas : real, tolOpt : real,
                  c : RealVector.vector, a : SparseMat.f64,
                  rL : RealVector.vector, rU : RealVector.vector,
                  cL : RealVector.vector, cU : RealVector.vector) : presolve_outcome =
    let
      val (m, n) = SparseMat.shape a
      val activeRow = Array.array (m, true)
      val activeCol = Array.array (n, true)
      val rLA = C.vecToArr rL
      val rUA = C.vecToArr rU
      val cLA = C.vecToArr cL
      val cUA = C.vecToArr cU
      val cA = C.vecToArr c
      val offsetAcc = ref 0.0
      val undo = ref ([] : undo_step list)
      val statusRef = ref (NONE : presolve_outcome option)

      (* Build CSR and CSC adjacency lists of original A *)
      val csr = SparseMat.toCsr a
      val rp = SparseMat.rowPtr csr
      val ci = SparseMat.colIdx csr
      val rvals = SparseMat.valuesReal csr
      val rowAdj = Array.tabulate (m, fn r =>
        let
          val s = Vector.sub (rp, r)
          val e = Vector.sub (rp, r + 1)
          fun go (p, acc) =
            if p >= e then List.rev acc
            else
              let val v = RealVector.sub (rvals, p)
              in
                if Real.abs v > 0.0 then go (p + 1, (Vector.sub (ci, p), v) :: acc)
                else go (p + 1, acc)
              end
        in
          go (s, [])
        end)
      val csc = SparseMat.toCsc a
      val cp = SparseMat.colPtr csc
      val ri = SparseMat.rowIdx csc
      val cvals = SparseMat.valuesReal csc
      val colAdj = Array.tabulate (n, fn col =>
        let
          val s = Vector.sub (cp, col)
          val e = Vector.sub (cp, col + 1)
          fun go (p, acc) =
            if p >= e then List.rev acc
            else
              let val v = RealVector.sub (cvals, p)
              in
                if Real.abs v > 0.0 then go (p + 1, (Vector.sub (ri, p), v) :: acc)
                else go (p + 1, acc)
              end
        in
          go (s, [])
        end)

      (* Immediate bound feasibility check *)
      fun checkInitBounds () =
        let
          fun chkR i =
            if i >= m then true
            else if RealArray.sub (rLA, i) > RealArray.sub (rUA, i) + tolFeas then false
            else chkR (i + 1)
          fun chkC j =
            if j >= n then true
            else if RealArray.sub (cLA, j) > RealArray.sub (cUA, j) + tolFeas then false
            else chkC (j + 1)
        in
          chkR 0 andalso chkC 0
        end

      fun activeRowEntries r =
        List.filter (fn (j, _) => Array.sub (activeCol, j)) (Array.sub (rowAdj, r))

      fun activeColEntries j =
        List.filter (fn (i, _) => Array.sub (activeRow, i)) (Array.sub (colAdj, j))

      fun fixColumn (j : int, value : real, st : basis_status) : unit =
        let
          val entries = activeColEntries j
          val cj = RealArray.sub (cA, j)
        in
          offsetAcc := !offsetAcc + cj * value;
          List.app (fn (i, aij) =>
            let
              val delta = aij * value
              val lo = RealArray.sub (rLA, i)
              val hi = RealArray.sub (rUA, i)
            in
              if Real.isFinite lo then RealArray.update (rLA, i, lo - delta) else ();
              if Real.isFinite hi then RealArray.update (rUA, i, hi - delta) else ()
            end) entries;
          Array.update (activeCol, j, false);
          undo := UndoFixCol {col = j, value = value, cVal = cj, status = st, colEntries = entries} :: !undo
        end

      fun sweep () : bool =
        let
          val changed = ref false

          (* 1. Fixed columns & empty columns *)
          fun colPass j =
            if j >= n orelse isSome (!statusRef) then ()
            else if not (Array.sub (activeCol, j)) then colPass (j + 1)
            else
              let
                val lo = RealArray.sub (cLA, j)
                val hi = RealArray.sub (cUA, j)
              in
                if lo > hi + tolFeas then
                  statusRef := SOME PsInfeasible
                else if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then
                  (fixColumn (j, 0.5 * (lo + hi), Fixed);
                   changed := true;
                   colPass (j + 1))
                else
                  let
                    val ents = activeColEntries j
                  in
                    case ents of
                      [] =>
                        let val cj = RealArray.sub (cA, j)
                        in
                          if cj > tolOpt then
                            if Real.isFinite lo then
                              (fixColumn (j, lo, AtLower); changed := true; colPass (j + 1))
                            else
                              (* Only declare unbounded here if we're certain, else leave for solver *)
                              colPass (j + 1)
                          else if cj < ~tolOpt then
                            if Real.isFinite hi then
                              (fixColumn (j, hi, AtUpper); changed := true; colPass (j + 1))
                            else
                              colPass (j + 1)
                          else
                            let
                              val v =
                                if Real.isFinite lo andalso Real.isFinite hi then
                                  C.clamp (lo, hi, 0.0)
                                else if Real.isFinite lo then Real.max (lo, 0.0)
                                else if Real.isFinite hi then Real.min (hi, 0.0)
                                else 0.0
                              val st =
                                if Real.isFinite lo andalso Real.abs (v - lo) <= 1.0e~12 then AtLower
                                else if Real.isFinite hi andalso Real.abs (v - hi) <= 1.0e~12 then AtUpper
                                else FreeSuperbasic
                            in
                              fixColumn (j, v, st);
                              changed := true;
                              colPass (j + 1)
                            end
                        end
                    | _ => colPass (j + 1)
                  end
              end

          (* 2. Empty rows, row singletons, implied activity bounds & redundant rows *)
          fun rowPass i =
            if i >= m orelse isSome (!statusRef) then ()
            else if not (Array.sub (activeRow, i)) then rowPass (i + 1)
            else
              let
                val rlo = RealArray.sub (rLA, i)
                val rhi = RealArray.sub (rUA, i)
              in
                if rlo > rhi + tolFeas then
                  statusRef := SOME PsInfeasible
                else
                  let
                    val ents = activeRowEntries i
                  in
                    case ents of
                      [] =>
                        if (Real.isFinite rlo andalso rlo > tolFeas) orelse
                           (Real.isFinite rhi andalso rhi < ~tolFeas) then
                          statusRef := SOME PsInfeasible
                        else
                          (Array.update (activeRow, i, false);
                           undo := UndoEmptyRow {row = i} :: !undo;
                           changed := true;
                           rowPass (i + 1))
                    | [(j, aij)] =>
                        if Real.abs aij <= 1.0e~14 then
                          if (Real.isFinite rlo andalso rlo > tolFeas) orelse
                             (Real.isFinite rhi andalso rhi < ~tolFeas) then
                            statusRef := SOME PsInfeasible
                          else
                            (Array.update (activeRow, i, false);
                             undo := UndoEmptyRow {row = i} :: !undo;
                             changed := true;
                             rowPass (i + 1))
                        else
                          let
                            val oldL = RealArray.sub (cLA, j)
                            val oldU = RealArray.sub (cUA, j)
                            val (impL, impU) =
                              if aij > 0.0 then
                                (if Real.isFinite rlo then rlo / aij else C.negInf,
                                 if Real.isFinite rhi then rhi / aij else C.inf)
                              else
                                (if Real.isFinite rhi then rhi / aij else C.negInf,
                                 if Real.isFinite rlo then rlo / aij else C.inf)
                            val newL = Real.max (oldL, impL)
                            val newU = Real.min (oldU, impU)
                          in
                            if newL > newU + tolFeas then
                              statusRef := SOME PsInfeasible
                            else
                              (RealArray.update (cLA, j, newL);
                               RealArray.update (cUA, j, newU);
                               Array.update (activeRow, i, false);
                               undo := UndoRowSingleton {
                                 row = i, col = j, coeff = aij,
                                 oldColL = oldL, oldColU = oldU,
                                 newColL = newL, newColU = newU
                               } :: !undo;
                               changed := true;
                               rowPass (i + 1))
                          end
                    | _ =>
                        (* Compute min and max implied row activity *)
                        let
                          fun actLoop ([], minA, maxA) = (minA, maxA)
                            | actLoop ((j, aij) :: rest, minA, maxA) =
                                let
                                  val cjL = RealArray.sub (cLA, j)
                                  val cjU = RealArray.sub (cUA, j)
                                  val (loTerm, hiTerm) =
                                    if aij > 0.0 then
                                      (if Real.isFinite cjL then aij * cjL else C.negInf,
                                       if Real.isFinite cjU then aij * cjU else C.inf)
                                    else
                                      (if Real.isFinite cjU then aij * cjU else C.negInf,
                                       if Real.isFinite cjL then aij * cjL else C.inf)
                                  val minA' =
                                    if Real.isFinite minA andalso Real.isFinite loTerm then minA + loTerm
                                    else C.negInf
                                  val maxA' =
                                    if Real.isFinite maxA andalso Real.isFinite hiTerm then maxA + hiTerm
                                    else C.inf
                                in
                                  actLoop (rest, minA', maxA')
                                end
                          val (minA, maxA) = actLoop (ents, 0.0, 0.0)
                        in
                          if (Real.isFinite minA andalso Real.isFinite rhi andalso minA > rhi + tolFeas) orelse
                             (Real.isFinite maxA andalso Real.isFinite rlo andalso maxA < rlo - tolFeas) then
                            statusRef := SOME PsInfeasible
                          else if (not (Real.isFinite rlo) orelse (Real.isFinite minA andalso minA >= rlo - tolFeas)) andalso
                                  (not (Real.isFinite rhi) orelse (Real.isFinite maxA andalso maxA <= rhi + tolFeas)) then
                            (Array.update (activeRow, i, false);
                             undo := UndoRedundantRow {row = i} :: !undo;
                             changed := true;
                             rowPass (i + 1))
                          else
                            rowPass (i + 1)
                        end
                  end
              end
        in
          colPass 0;
          rowPass 0;
          !changed
        end

      fun runSweeps k =
        if k >= 12 orelse isSome (!statusRef) then ()
        else if sweep () then runSweeps (k + 1) else ()
    in
      if not (checkInitBounds ()) then PsInfeasible
      else
        let
          val () = runSweeps 0
        in
          case !statusRef of
            SOME outcome => outcome
          | NONE =>
              let
                val rowIdxList = ref ([] : int list)
                val rowNewId = Array.array (m, ~1)
                val () =
                  let
                    fun loop (i, cnt) =
                      if i >= m then ()
                      else if Array.sub (activeRow, i) then
                        (Array.update (rowNewId, i, cnt);
                         rowIdxList := i :: !rowIdxList;
                         loop (i + 1, cnt + 1))
                      else loop (i + 1, cnt)
                  in loop (0, 0) end
                val colIdxList = ref ([] : int list)
                val colNewId = Array.array (n, ~1)
                val () =
                  let
                    fun loop (j, cnt) =
                      if j >= n then ()
                      else if Array.sub (activeCol, j) then
                        (Array.update (colNewId, j, cnt);
                         colIdxList := j :: !colIdxList;
                         loop (j + 1, cnt + 1))
                      else loop (j + 1, cnt)
                  in loop (0, 0) end
                val rowMap = Vector.fromList (List.rev (!rowIdxList))
                val colMap = Vector.fromList (List.rev (!colIdxList))
                val mRed = Vector.length rowMap
                val nRed = Vector.length colMap
                fun collectTriplets (rIdx, acc) =
                  if rIdx >= mRed then acc
                  else
                    let
                      val origR = Vector.sub (rowMap, rIdx)
                      val ents = Array.sub (rowAdj, origR)
                      val acc' = List.foldl (fn ((origC, v), a2) =>
                        let val cIdx = Array.sub (colNewId, origC)
                        in if cIdx >= 0 then (rIdx, cIdx, v) :: a2 else a2 end) acc ents
                    in
                      collectTriplets (rIdx + 1, acc')
                    end
                val aRed =
                  SparseMat.fromTriplets TensorDtype.f64
                    {rows = mRed, cols = nRed, entries = collectTriplets (0, [])}
                val cRed = RealVector.tabulate (nRed, fn j => RealArray.sub (cA, Vector.sub (colMap, j)))
                val cLRed = RealVector.tabulate (nRed, fn j => RealArray.sub (cLA, Vector.sub (colMap, j)))
                val cURed = RealVector.tabulate (nRed, fn j => RealArray.sub (cUA, Vector.sub (colMap, j)))
                val rLRed = RealVector.tabulate (mRed, fn i => RealArray.sub (rLA, Vector.sub (rowMap, i)))
                val rURed = RealVector.tabulate (mRed, fn i => RealArray.sub (rUA, Vector.sub (rowMap, i)))
              in
                PsReduced {
                  mOrig = m,
                  nOrig = n,
                  mRed = mRed,
                  nRed = nRed,
                  rowMap = rowMap,
                  colMap = colMap,
                  cRed = cRed,
                  offsetDelta = !offsetAcc,
                  aRed = aRed,
                  rLRed = rLRed,
                  rURed = rURed,
                  cLRed = cLRed,
                  cURed = cURed,
                  elimRows = m - mRed,
                  elimCols = n - nRed,
                  undoStack = !undo
                }
              end
        end
    end

  fun postsolveLp (ps : presolved,
                   xRed : RealVector.vector,
                   yRed : RealVector.vector,
                   zRed : RealVector.vector,
                   colStRed : basis_status vector,
                   rowStRed : basis_status vector)
      : {x : RealVector.vector, y : RealVector.vector, z : RealVector.vector,
         colStatus : basis_status vector, rowStatus : basis_status vector} =
    let
      val xA = RealArray.array (#nOrig ps, 0.0)
      val yA = RealArray.array (#mOrig ps, 0.0)
      val zA = RealArray.array (#nOrig ps, 0.0)
      val cStA = Array.array (#nOrig ps, AtLower)
      val rStA = Array.array (#mOrig ps, Basic)
      val () = Vector.appi (fn (jRed, jOrig) =>
        (RealArray.update (xA, jOrig, RealVector.sub (xRed, jRed));
         RealArray.update (zA, jOrig, RealVector.sub (zRed, jRed));
         Array.update (cStA, jOrig, Vector.sub (colStRed, jRed)))) (#colMap ps)
      val () = Vector.appi (fn (iRed, iOrig) =>
        (RealArray.update (yA, iOrig, RealVector.sub (yRed, iRed));
         Array.update (rStA, iOrig, Vector.sub (rowStRed, iRed)))) (#rowMap ps)
      val () = List.app (fn step =>
        case step of
          UndoEmptyRow {row} =>
            (RealArray.update (yA, row, 0.0);
             Array.update (rStA, row, Basic))
        | UndoRedundantRow {row} =>
            (RealArray.update (yA, row, 0.0);
             Array.update (rStA, row, Basic))
        | UndoFixCol {col, value, cVal, status, colEntries} =>
            let
              val atyJ = List.foldl (fn ((r, aij), acc) =>
                acc + aij * RealArray.sub (yA, r)) 0.0 colEntries
            in
              RealArray.update (xA, col, value);
              RealArray.update (zA, col, cVal - atyJ);
              Array.update (cStA, col, status)
            end
        | UndoRowSingleton {row, col, coeff, oldColL, oldColU, newColL, newColU} =>
            let
              val zj = RealArray.sub (zA, col)
              val xj = RealArray.sub (xA, col)
              val loTightened = Real.isFinite newColL andalso
                (not (Real.isFinite oldColL) orelse newColL > oldColL + 1.0e~12)
              val hiTightened = Real.isFinite newColU andalso
                (not (Real.isFinite oldColU) orelse newColU < oldColU - 1.0e~12)
              val transferLo = loTightened andalso zj > 1.0e~13 andalso Real.abs (xj - newColL) <= 1.0e~6
              val transferHi = hiTightened andalso zj < ~1.0e~13 andalso Real.abs (xj - newColU) <= 1.0e~6
            in
              if transferLo orelse transferHi then
                let val yi = zj / coeff
                in
                  RealArray.update (yA, row, yi);
                  RealArray.update (zA, col, 0.0);
                  Array.update (cStA, col, Basic);
                  Array.update (rStA, row, if yi >= 0.0 then AtLower else AtUpper)
                end
              else
                (RealArray.update (yA, row, 0.0);
                 Array.update (rStA, row, Basic))
            end) (#undoStack ps)
    in
      {x = RealArray.vector xA,
       y = RealArray.vector yA,
       z = RealArray.vector zA,
       colStatus = Array.vector cStA,
       rowStatus = Array.vector rStA}
    end

  (* Ruiz scaling for LP: A' = D_r A D_c *)
  fun ruizScaleLp (a : SparseMat.f64,
                   c : RealVector.vector,
                   rL : RealVector.vector, rU : RealVector.vector,
                   cL : RealVector.vector, cU : RealVector.vector) =
    let
      val (m, n) = SparseMat.shape a
      val dr = RealArray.array (m, 1.0)
      val dc = RealArray.array (n, 1.0)
      val trips = C.sparseToTriplets a
      fun sweep k =
        if k >= 10 then ()
        else
          let
            val rMax = RealArray.array (m, 0.0)
            val cMax = RealArray.array (n, 0.0)
            val () = List.app (fn (i, j, v) =>
              let val av = Real.abs (v * RealArray.sub (dr, i) * RealArray.sub (dc, j))
              in
                if av > RealArray.sub (rMax, i) then RealArray.update (rMax, i, av) else ();
                if av > RealArray.sub (cMax, j) then RealArray.update (cMax, j, av) else ()
              end) trips
            val maxDev = ref 0.0
            fun updR i =
              if i >= m then ()
              else
                let val rm = RealArray.sub (rMax, i)
                in
                  if rm > 1.0e~12 then
                    let
                      val s = 1.0 / Math.sqrt rm
                      val nr = C.clamp (1.0e~6, 1.0e6, RealArray.sub (dr, i) * s)
                    in
                      maxDev := Real.max (!maxDev, Real.abs (1.0 - rm));
                      RealArray.update (dr, i, nr)
                    end
                  else ();
                  updR (i + 1)
                end
            fun updC j =
              if j >= n then ()
              else
                let val cm = RealArray.sub (cMax, j)
                in
                  if cm > 1.0e~12 then
                    let
                      val s = 1.0 / Math.sqrt cm
                      val nc = C.clamp (1.0e~6, 1.0e6, RealArray.sub (dc, j) * s)
                    in
                      maxDev := Real.max (!maxDev, Real.abs (1.0 - cm));
                      RealArray.update (dc, j, nc)
                    end
                  else ();
                  updC (j + 1)
                end
          in
            updR 0;
            updC 0;
            if !maxDev <= 1.0e~3 then () else sweep (k + 1)
          end
      val () = if m > 0 andalso n > 0 then sweep 0 else ()
      val drV = RealArray.vector dr
      val dcV = RealArray.vector dc
      val scaledTrips = List.map (fn (i, j, v) =>
        (i, j, v * RealVector.sub (drV, i) * RealVector.sub (dcV, j))) trips
      val aS = SparseMat.fromTriplets TensorDtype.f64 {rows = m, cols = n, entries = scaledTrips}
      val cS = RealVector.tabulate (n, fn j => RealVector.sub (c, j) * RealVector.sub (dcV, j))
      fun scaleBound (v, s) = if Real.isFinite v then v * s else v
      val rLS = RealVector.tabulate (m, fn i => scaleBound (RealVector.sub (rL, i), RealVector.sub (drV, i)))
      val rUS = RealVector.tabulate (m, fn i => scaleBound (RealVector.sub (rU, i), RealVector.sub (drV, i)))
      val cLS = RealVector.tabulate (n, fn j => scaleBound (RealVector.sub (cL, j), 1.0 / RealVector.sub (dcV, j)))
      val cUS = RealVector.tabulate (n, fn j => scaleBound (RealVector.sub (cU, j), 1.0 / RealVector.sub (dcV, j)))
    in
      {aS = aS, cS = cS, rLS = rLS, rUS = rUS, cLS = cLS, cUS = cUS, dr = drV, dc = dcV}
    end

  (* ================================================================
     2. Dual Revised Simplex Engine (Koberstein Dual Phase I + Phase II,
        Steepest-Edge Pricing, Harris Two-Pass BFRT, SparseLu + Eta Updates)
     ================================================================ *)

  type eta_vec = {pivRow : int, pivVal : real, offDiag : (int * real) list}

  type basis_fac = {
    m : int,
    lu : real SparseLu.factor option, (* NONE means initial -I basis *)
    isNegI : bool,
    etas : eta_vec list,              (* newest first *)
    etaCount : int
  }

  fun makeSparseLuOpts (lim : L.t) : SparseLu.options = {
    ordering = SparseOrder.Colamd,
    btf = true,
    equilibrate = true,
    pivTol = 0.1,
    refineSteps = 1,
    limits = C.toSparseLimits lim
  }

  fun makeNegIBasis (m : int) : basis_fac =
    {m = m, lu = NONE, isNegI = true, etas = [], etaCount = 0}

  fun factorBasis (lim : L.t, m : int, colData : (int * real) list vector, basis : int array)
      : basis_fac option =
    if m = 0 then SOME (makeNegIBasis 0)
    else
      let
        fun collect (k, acc) =
          if k >= m then acc
          else
            let
              val j = Array.sub (basis, k)
              val col = Vector.sub (colData, j)
              val acc' = List.foldl (fn ((r, v), a2) => (r, k, v) :: a2) acc col
            in
              collect (k + 1, acc')
            end
        val bMat = SparseMat.fromTriplets TensorDtype.f64
          {rows = m, cols = m, entries = collect (0, [])}
        val opts = makeSparseLuOpts lim
        val sym = SparseLu.analyze opts bMat
        val fac = SparseLu.factorize (sym, bMat)
      in
        SOME {m = m, lu = SOME fac, isNegI = false, etas = [], etaCount = 0}
      end
      handle _ => NONE

  fun ftran (bf : basis_fac, rhs : RealVector.vector) : RealVector.vector =
    let
      val m = #m bf
      val u0 =
        if #isNegI bf then
          RealArray.tabulate (m, fn i => ~(RealVector.sub (rhs, i)))
        else
          case #lu bf of
            SOME fac => C.vecToArr (Tensor.toRealVector (SparseLu.solveVec (fac, C.vecToTensor1 rhs)))
          | NONE => C.vecToArr rhs
      val etasFwd = List.rev (#etas bf)
      val () = List.app (fn {pivRow, pivVal, offDiag} =>
        let
          val up = RealArray.sub (u0, pivRow) / pivVal
        in
          RealArray.update (u0, pivRow, up);
          if Real.!= (up, 0.0) then
            List.app (fn (i, v) =>
              RealArray.update (u0, i, RealArray.sub (u0, i) - v * up)) offDiag
          else ()
        end) etasFwd
    in
      RealArray.vector u0
    end

  fun btran (bf : basis_fac, rhs : RealVector.vector) : RealVector.vector =
    let
      val m = #m bf
      val r = C.vecToArr rhs
      val () = List.app (fn {pivRow, pivVal, offDiag} =>
        let
          val s = List.foldl (fn ((i, v), acc) => acc + v * RealArray.sub (r, i)) 0.0 offDiag
        in
          RealArray.update (r, pivRow, (RealArray.sub (r, pivRow) - s) / pivVal)
        end) (#etas bf)
      val rVec = RealArray.vector r
    in
      if #isNegI bf then
        RealVector.tabulate (m, fn i => ~(RealVector.sub (rVec, i)))
      else
        case #lu bf of
          SOME fac => Tensor.toRealVector (SparseLu.solveT (fac, C.vecToTensor1 rVec))
        | NONE => rVec
    end

  fun pushEta (bf : basis_fac, pivRow : int, aq : RealVector.vector) : basis_fac =
    let
      val m = #m bf
      val pivVal = RealVector.sub (aq, pivRow)
      fun collect (i, acc) =
        if i >= m then acc
        else if i = pivRow then collect (i + 1, acc)
        else
          let val v = RealVector.sub (aq, i)
          in if Real.abs v > 1.0e~15 then collect (i + 1, (i, v) :: acc) else collect (i + 1, acc) end
      val eta = {pivRow = pivRow, pivVal = pivVal, offDiag = collect (0, [])}
    in
      {m = m, lu = #lu bf, isNegI = #isNegI bf, etas = eta :: #etas bf, etaCount = #etaCount bf + 1}
    end

  datatype dse_outcome =
      DseOptimal
    | DseDualUnbounded of RealVector.vector (* primal infeasible ray rho * leaveSign *)
    | DseMaxIter
    | DseSingular

  (* Core dual simplex loop on M w = 0, L <= w <= U, min c^T w, starting from dual-feasible basis. *)
  fun runDualSimplexPhase (opts : options,
                           m : int, nTot : int,
                           colData : (int * real) list vector,
                           rowData : (int * real) list vector,
                           cW : RealVector.vector,
                           loW : RealVector.vector,
                           hiW : RealVector.vector,
                           basis : int array,
                           varSt : basis_status array,
                           bfRef : basis_fac ref,
                           itersRef : int ref,
                           maxTotalIters : int) : dse_outcome * RealArray.array * RealArray.array * RealArray.array =
    let
      val tolFeas = #tolFeas opts
      val tolOpt = #tolOpt opts
      val pivTol = 1.0e~9
      val wVal = RealArray.array (nTot, 0.0)
      val piArr = RealArray.array (m, 0.0)
      val dArr = RealArray.array (nTot, 0.0)
      val dseBeta = RealArray.array (m, 1.0)
      val pertC = C.vecToArr cW
      val degCount = ref 0
      val perturbed = ref false

      fun nonbasicVal j =
        case Array.sub (varSt, j) of
          AtLower => RealVector.sub (loW, j)
        | AtUpper => RealVector.sub (hiW, j)
        | Fixed => RealVector.sub (loW, j)
        | FreeSuperbasic => 0.0
        | Basic => RealArray.sub (wVal, j)

      fun recomputePrimalAndDual (usePert : bool) : bool =
        let
          (* Set nonbasic wVal from bounds *)
          val rhs = RealArray.array (m, 0.0)
          fun setNb j =
            if j >= nTot then ()
            else
              (case Array.sub (varSt, j) of
                 Basic => ()
               | _ =>
                   let val v = nonbasicVal j
                   in
                     RealArray.update (wVal, j, v);
                     if Real.!= (v, 0.0) then
                       List.app (fn (r, aij) =>
                         RealArray.update (rhs, r, RealArray.sub (rhs, r) - aij * v))
                         (Vector.sub (colData, j))
                     else ()
                   end;
               setNb (j + 1))
          val () = setNb 0
          val wB = ftran (!bfRef, RealArray.vector rhs)
          fun storeB i =
            if i >= m then ()
            else (RealArray.update (wVal, Array.sub (basis, i), RealVector.sub (wB, i));
                  storeB (i + 1))
          val () = storeB 0
          (* Duals pi = B^{-T} c_B *)
          val cB = RealVector.tabulate (m, fn i =>
            let val j = Array.sub (basis, i)
            in if usePert then RealArray.sub (pertC, j) else RealVector.sub (cW, j) end)
          val piV = btran (!bfRef, cB)
          fun storePi i =
            if i >= m then ()
            else (RealArray.update (piArr, i, RealVector.sub (piV, i)); storePi (i + 1))
          val () = storePi 0
          (* Reduced costs d_j = c_j - M_{:,j}^T pi *)
          fun compD j =
            if j >= nTot then ()
            else
              (case Array.sub (varSt, j) of
                 Basic => RealArray.update (dArr, j, 0.0)
               | _ =>
                   let
                     val cj = if usePert then RealArray.sub (pertC, j) else RealVector.sub (cW, j)
                     val dotM = List.foldl (fn ((r, aij), acc) =>
                       acc + aij * RealArray.sub (piArr, r)) 0.0 (Vector.sub (colData, j))
                   in
                     RealArray.update (dArr, j, cj - dotM)
                   end;
               compD (j + 1))
          val () = compD 0
        in
          true
        end
        handle _ => false

      fun refactorNow () : bool =
        case factorBasis (#limits opts, m, colData, basis) of
          NONE => false
        | SOME bf =>
            (bfRef := bf;
             let
               fun resetBeta i =
                 if i >= m then ()
                 else (RealArray.update (dseBeta, i, 1.0); resetBeta (i + 1))
             in resetBeta 0 end;
             recomputePrimalAndDual (!perturbed))

      (* Initial primal & dual computation *)
      val initOk = recomputePrimalAndDual false

      fun applyCostPerturbation () : unit =
        if !perturbed then ()
        else
          let
            val () = perturbed := true
            (* Deterministic tiny cost shifts that preserve dual feasibility *)
            fun loop j =
              if j >= nTot then ()
              else
                let
                  val epsJ = 1.0e~7 * (1.0 + Real.fromInt ((j * 37 + 13) mod 97) / 97.0)
                  val cj = RealVector.sub (cW, j)
                in
                  case Array.sub (varSt, j) of
                    AtLower => RealArray.update (pertC, j, cj + epsJ)
                  | AtUpper => RealArray.update (pertC, j, cj - epsJ)
                  | _ => RealArray.update (pertC, j, cj);
                  loop (j + 1)
                end
          in
            loop 0;
            ignore (recomputePrimalAndDual true)
          end

      (* Main Dual Simplex Loop *)
      fun loop () : dse_outcome =
        if !itersRef >= maxTotalIters then DseMaxIter
        else
          let
            (* 1. Steepest-edge row pricing: find most primal-infeasible basic row *)
            fun findLeaving (i, bestP, bestScore, bestSign, bestDelta) =
              if i >= m then (bestP, bestSign, bestDelta)
              else
                let
                  val j = Array.sub (basis, i)
                  val w = RealArray.sub (wVal, j)
                  val lo = RealVector.sub (loW, j)
                  val hi = RealVector.sub (hiW, j)
                  val violLo = if Real.isFinite lo then lo - w else 0.0
                  val violHi = if Real.isFinite hi then w - hi else 0.0
                  val beta = Real.max (1.0e~4, RealArray.sub (dseBeta, i))
                in
                  if violLo > tolFeas andalso violLo >= violHi then
                    let val sc = (violLo * violLo) / beta
                    in
                      if sc > bestScore then findLeaving (i + 1, i, sc, 1.0, violLo)
                      else findLeaving (i + 1, bestP, bestScore, bestSign, bestDelta)
                    end
                  else if violHi > tolFeas then
                    let val sc = (violHi * violHi) / beta
                    in
                      if sc > bestScore then findLeaving (i + 1, i, sc, ~1.0, violHi)
                      else findLeaving (i + 1, bestP, bestScore, bestSign, bestDelta)
                    end
                  else
                    findLeaving (i + 1, bestP, bestScore, bestSign, bestDelta)
                end
            val (p, leaveSign, deltaP) = findLeaving (0, ~1, ~1.0, 1.0, 0.0)
          in
            if p < 0 then
              (* Primal feasible! If perturbed, unperturb and recheck *)
              if !perturbed then
                (perturbed := false;
                 if refactorNow () then DseOptimal else DseSingular)
              else if #etaCount (!bfRef) > 0 then
                (* Verify on fresh factorization before declaring optimal *)
                let
                  val ok = refactorNow ()
                in
                  if not ok then DseSingular
                  else
                    let val (p2, _, _) = findLeaving (0, ~1, ~1.0, 1.0, 0.0)
                    in if p2 < 0 then DseOptimal else loop () end
                end
              else DseOptimal
            else
              let
                (* 2. BTRAN: rho = B^{-T} e_p *)
                val ep = RealVector.tabulate (m, fn i => if i = p then 1.0 else 0.0)
                val rho = btran (!bfRef, ep)
                (* Compute pivot row alpha_j = rho^T M_{:,j} sparsely using rowData *)
                val alphaArr = RealArray.array (nTot, 0.0)
                val touched = ref ([] : int list)
                val touchedMark = Array.array (nTot, false)
                fun accumRow r =
                  if r >= m then ()
                  else
                    let val rr = RealVector.sub (rho, r)
                    in
                      if Real.abs rr > 1.0e~15 then
                        List.app (fn (j, aij) =>
                          (if not (Array.sub (touchedMark, j)) then
                             (Array.update (touchedMark, j, true);
                              touched := j :: !touched)
                           else ();
                           RealArray.update (alphaArr, j, RealArray.sub (alphaArr, j) + rr * aij)))
                          (Vector.sub (rowData, r))
                      else ();
                      accumRow (r + 1)
                    end
                val () = accumRow 0

                (* 3. Harris two-pass ratio test with Bound Flipping (BFRT) *)
                val candidates = ref ([] : (int * real * real) list) (* (j, ratio, aHat) *)
                val thetaMax = ref C.inf
                val () = List.app (fn j =>
                  case Array.sub (varSt, j) of
                    Basic => ()
                  | Fixed => ()
                  | AtLower =>
                      let val aHat = leaveSign * RealArray.sub (alphaArr, j)
                      in
                        if aHat < ~pivTol then
                          let
                            val dj = Real.max (0.0, RealArray.sub (dArr, j))
                            val hRatio = (dj + tolOpt) / (~aHat)
                            val eRatio = dj / (~aHat)
                          in
                            if hRatio < !thetaMax then thetaMax := hRatio else ();
                            candidates := (j, eRatio, aHat) :: !candidates
                          end
                        else ()
                      end
                  | AtUpper =>
                      let val aHat = leaveSign * RealArray.sub (alphaArr, j)
                      in
                        if aHat > pivTol then
                          let
                            val dj = Real.max (0.0, ~(RealArray.sub (dArr, j)))
                            val hRatio = (dj + tolOpt) / aHat
                            val eRatio = dj / aHat
                          in
                            if hRatio < !thetaMax then thetaMax := hRatio else ();
                            candidates := (j, eRatio, aHat) :: !candidates
                          end
                        else ()
                      end
                  | FreeSuperbasic =>
                      let val aHat = leaveSign * RealArray.sub (alphaArr, j)
                      in
                        if Real.abs aHat > pivTol then
                          (thetaMax := 0.0;
                           candidates := (j, 0.0, aHat) :: !candidates)
                        else ()
                      end) (!touched)
              in
                case !candidates of
                  [] =>
                    (* No eligible entering variable => Dual Unbounded / Primal Infeasible! *)
                    if #etaCount (!bfRef) > 0 then
                      if refactorNow () then loop () else DseSingular
                    else
                      let
                        val ray = RealVector.tabulate (m, fn i => leaveSign * RealVector.sub (rho, i))
                      in
                        DseDualUnbounded ray
                      end
                | candList =>
                    let
                      (* Bound-flipping pass: sort candidates by ascending ratio and flip boxed vars while deltaP remains > tolFeas *)
                      val sorted = ListSort.sort (fn ((_, r1, _), (_, r2, _)) => Real.compare (r1, r2)) candList
                      val remDelta = ref deltaP
                      val flipped = ref ([] : (int * real) list) (* (j, delta_j) *)
                      val remCands = ref ([] : (int * real * real) list)
                      val stopFlip = ref false
                      val () = List.app (fn (j, r, aHat) =>
                        if !stopFlip then remCands := (j, r, aHat) :: !remCands
                        else
                          let
                            val lo = RealVector.sub (loW, j)
                            val hi = RealVector.sub (hiW, j)
                            val canFlip =
                              Real.isFinite lo andalso Real.isFinite hi andalso
                              (hi - lo) > 1.0e~12 andalso
                              (case Array.sub (varSt, j) of
                                 AtLower => true
                               | AtUpper => true
                               | _ => false)
                            val stepAbs = Real.abs aHat * (if canFlip then (hi - lo) else C.inf)
                          in
                            if canFlip andalso !remDelta - stepAbs > tolFeas then
                              let
                                val dj =
                                  case Array.sub (varSt, j) of
                                    AtLower => (Array.update (varSt, j, AtUpper); hi - lo)
                                  | _ => (Array.update (varSt, j, AtLower); lo - hi)
                              in
                                remDelta := !remDelta - stepAbs;
                                flipped := (j, dj) :: !flipped
                              end
                            else
                              (stopFlip := true;
                               remCands := (j, r, aHat) :: !remCands)
                          end) sorted
                      (* Harris Pass 2 on remaining candidates: recompute thetaMax on remaining, choose largest |aHat| *)
                      val remList = List.rev (!remCands)
                      val theta2 = List.foldl (fn ((j, _, aHat), tm) =>
                        let
                          val dj =
                            case Array.sub (varSt, j) of
                              AtLower => Real.max (0.0, RealArray.sub (dArr, j))
                            | AtUpper => Real.max (0.0, ~(RealArray.sub (dArr, j)))
                            | _ => 0.0
                          val hr = (dj + tolOpt) / Real.abs aHat
                        in Real.min (tm, hr) end) C.inf remList
                      val (q, _, aHatQ) = List.foldl (fn ((j, r, aHat), (bq, br, ba)) =>
                        if r <= theta2 + 1.0e~12 then
                          if Real.abs aHat > Real.abs ba then (j, r, aHat) else (bq, br, ba)
                        else (bq, br, ba)) (~1, C.inf, 0.0) remList
                      val (q, aHatQ) =
                        if q >= 0 then (q, aHatQ)
                        else
                          case remList of
                            (j0, _, a0) :: _ => (j0, a0)
                          | [] => (~1, 0.0)
                    in
                      if q < 0 then DseSingular
                      else
                        let
                          (* 4. FTRAN for entering column q *)
                          val colQ = RealArray.array (m, 0.0)
                          val () = List.app (fn (r, v) => RealArray.update (colQ, r, v)) (Vector.sub (colData, q))
                          val aq = ftran (!bfRef, RealArray.vector colQ)
                          val pivVal = RealVector.sub (aq, p)
                          (* Check numerical stability of pivot *)
                          val alphaQ = RealArray.sub (alphaArr, q)
                        in
                          if Real.abs pivVal < 1.0e~11 orelse
                             (Real.abs (pivVal - alphaQ) > 1.0e~4 * (1.0 + Real.abs alphaQ) andalso #etaCount (!bfRef) > 0) then
                            (* Undo any flips and refactorize *)
                            (List.app (fn (j, _) =>
                               case Array.sub (varSt, j) of
                                 AtUpper => Array.update (varSt, j, AtLower)
                               | AtLower => Array.update (varSt, j, AtUpper)
                               | _ => ()) (!flipped);
                             if #etaCount (!bfRef) > 0 then
                               if refactorNow () then loop () else DseSingular
                             else DseSingular)
                          else
                            let
                              (* Apply bound flips to wVal and w_B *)
                              val () =
                                case !flipped of
                                  [] => ()
                                | fls =>
                                    let
                                      val flipRhs = RealArray.array (m, 0.0)
                                      val () = List.app (fn (jf, df) =>
                                        (RealArray.update (wVal, jf, RealArray.sub (wVal, jf) + df);
                                         List.app (fn (r, aij) =>
                                           RealArray.update (flipRhs, r, RealArray.sub (flipRhs, r) - aij * df))
                                           (Vector.sub (colData, jf)))) fls
                                      val dw = ftran (!bfRef, RealArray.vector flipRhs)
                                      fun updB i =
                                        if i >= m then ()
                                        else
                                          let val bi = Array.sub (basis, i)
                                          in
                                            RealArray.update (wVal, bi, RealArray.sub (wVal, bi) + RealVector.sub (dw, i));
                                            updB (i + 1)
                                          end
                                    in
                                      updB 0
                                    end
                              (* Dual step length theta *)
                              val theta =
                                case Array.sub (varSt, q) of
                                  AtLower => Real.max (0.0, RealArray.sub (dArr, q) / (~aHatQ))
                                | AtUpper => Real.max (0.0, (~(RealArray.sub (dArr, q))) / aHatQ)
                                | _ => 0.0
                              val () =
                                if theta <= 1.0e~12 then
                                  (degCount := !degCount + 1;
                                   if !degCount >= 35 andalso not (!perturbed) then applyCostPerturbation () else ())
                                else degCount := 0

                              (* Primal step *)
                              val leaveVar = Array.sub (basis, p)
                              val leaveBound =
                                if leaveSign > 0.0 then RealVector.sub (loW, leaveVar)
                                else RealVector.sub (hiW, leaveVar)
                              val wLeaveOld = RealArray.sub (wVal, leaveVar)
                              val deltaQ = (wLeaveOld - leaveBound) / pivVal
                              val wQOld = nonbasicVal q
                              fun updPrimal i =
                                if i >= m then ()
                                else if i = p then updPrimal (i + 1)
                                else
                                  let val bi = Array.sub (basis, i)
                                  in
                                    RealArray.update (wVal, bi,
                                      RealArray.sub (wVal, bi) - RealVector.sub (aq, i) * deltaQ);
                                    updPrimal (i + 1)
                                  end
                              val () = updPrimal 0
                              val () = RealArray.update (wVal, leaveVar, leaveBound)
                              val () = RealArray.update (wVal, q, wQOld + deltaQ)

                              (* Dual update: d_k += theta * aHat_k *)
                              val () = List.app (fn j =>
                                case Array.sub (varSt, j) of
                                  Basic => ()
                                | _ =>
                                    RealArray.update (dArr, j,
                                      RealArray.sub (dArr, j) + theta * leaveSign * RealArray.sub (alphaArr, j)))
                                (!touched)
                              val () = RealArray.update (dArr, leaveVar, theta * leaveSign)
                              val () = RealArray.update (dArr, q, 0.0)
                              fun updPi i =
                                if i >= m then ()
                                else
                                  (RealArray.update (piArr, i,
                                     RealArray.sub (piArr, i) - leaveSign * theta * RealVector.sub (rho, i));
                                   updPi (i + 1))
                              val () = updPi 0

                              (* Update DSE weights: tau = FTRAN(rho) *)
                              val tau = ftran (!bfRef, rho)
                              val betaP = Real.max (1.0e~4, RealArray.sub (dseBeta, p))
                              val invPiv2 = 1.0 / (pivVal * pivVal)
                              fun updDse i =
                                if i >= m then ()
                                else if i = p then
                                  (RealArray.update (dseBeta, p, Real.max (1.0e~4, betaP * invPiv2));
                                   updDse (i + 1))
                                else
                                  let
                                    val r = RealVector.sub (aq, i) / pivVal
                                    val ti = RealVector.sub (tau, i)
                                    val bi = RealArray.sub (dseBeta, i) - 2.0 * r * ti + r * r * betaP
                                  in
                                    RealArray.update (dseBeta, i, Real.max (1.0e~4, bi));
                                    updDse (i + 1)
                                  end
                              val () = updDse 0

                              (* Update basis and variable status *)
                              val () = Array.update (basis, p, q)
                              val () = Array.update (varSt, q, Basic)
                              val leaveSt =
                                if Real.isFinite (RealVector.sub (loW, leaveVar)) andalso
                                   Real.isFinite (RealVector.sub (hiW, leaveVar)) andalso
                                   Real.abs (RealVector.sub (hiW, leaveVar) - RealVector.sub (loW, leaveVar)) <= 1.0e~12 then
                                  Fixed
                                else if leaveSign > 0.0 then AtLower else AtUpper
                              val () = Array.update (varSt, leaveVar, leaveSt)

                              (* Push eta or refactorize *)
                              val () = bfRef := pushEta (!bfRef, p, aq)
                              val () = itersRef := !itersRef + 1
                              val ok =
                                if #etaCount (!bfRef) >= #refactorFreq opts then refactorNow ()
                                else true
                            in
                              if ok then loop () else DseSingular
                            end
                        end
                    end
              end
          end
    in
      if not initOk then (DseSingular, wVal, piArr, dArr)
      else (loop (), wVal, piArr, dArr)
    end

  fun solveDualSimplex (opts : options,
                        c : RealVector.vector, a : SparseMat.f64,
                        rL : RealVector.vector, rU : RealVector.vector,
                        cL : RealVector.vector, cU : RealVector.vector)
      : {status : status, x : RealVector.vector, y : RealVector.vector, z : RealVector.vector,
         colStatus : basis_status vector, rowStatus : basis_status vector,
         iterations : int, infeasibleRay : RealVector.vector option,
         unboundedRay : RealVector.vector option} =
    let
      val (m, n) = SparseMat.shape a
      val nTot = n + m
      val tolOpt = #tolOpt opts
      val maxIters = Int.min (#maxIter opts, #maxIter (#limits opts))
    in
      if n = 0 then
        (* Purely check empty rows *)
        let
          fun chkR i =
            if i >= m then true
            else
              let
                val lo = RealVector.sub (rL, i)
                val hi = RealVector.sub (rU, i)
              in
                if (Real.isFinite lo andalso lo > #tolFeas opts) orelse
                   (Real.isFinite hi andalso hi < ~(#tolFeas opts)) then false
                else chkR (i + 1)
              end
        in
          if chkR 0 then
            {status = Optimal, x = C.zerosVec 0, y = C.zerosVec m, z = C.zerosVec 0,
             colStatus = Vector.fromList [], rowStatus = Vector.tabulate (m, fn _ => Basic),
             iterations = 0, infeasibleRay = NONE, unboundedRay = NONE}
          else
            {status = Infeasible, x = C.zerosVec 0, y = C.zerosVec m, z = C.zerosVec 0,
             colStatus = Vector.fromList [], rowStatus = Vector.tabulate (m, fn _ => Basic),
             iterations = 0, infeasibleRay = NONE, unboundedRay = NONE}
        end
      else if m = 0 then
        (* Box-constrained LP without rows *)
        let
          val xA = RealArray.array (n, 0.0)
          val zA = RealArray.array (n, 0.0)
          val stA = Array.array (n, AtLower)
          val unbRay = ref (NONE : RealVector.vector option)
          val infFlag = ref false
          fun loop j =
            if j >= n then ()
            else
              let
                val cj = RealVector.sub (c, j)
                val lo = RealVector.sub (cL, j)
                val hi = RealVector.sub (cU, j)
              in
                if lo > hi + #tolFeas opts then infFlag := true
                else if cj > tolOpt then
                  if Real.isFinite lo then
                    (RealArray.update (xA, j, lo); RealArray.update (zA, j, cj);
                     Array.update (stA, j, if Real.isFinite hi andalso hi - lo <= 1.0e~12 then Fixed else AtLower))
                  else
                    unbRay := SOME (RealVector.tabulate (n, fn k => if k = j then ~1.0 else 0.0))
                else if cj < ~tolOpt then
                  if Real.isFinite hi then
                    (RealArray.update (xA, j, hi); RealArray.update (zA, j, cj);
                     Array.update (stA, j, if Real.isFinite lo andalso hi - lo <= 1.0e~12 then Fixed else AtUpper))
                  else
                    unbRay := SOME (RealVector.tabulate (n, fn k => if k = j then 1.0 else 0.0))
                else
                  let
                    val v =
                      if Real.isFinite lo andalso Real.isFinite hi then C.clamp (lo, hi, 0.0)
                      else if Real.isFinite lo then Real.max (lo, 0.0)
                      else if Real.isFinite hi then Real.min (hi, 0.0)
                      else 0.0
                  in
                    RealArray.update (xA, j, v);
                    RealArray.update (zA, j, cj);
                    Array.update (stA, j,
                      if Real.isFinite lo andalso Real.isFinite hi andalso hi - lo <= 1.0e~12 then Fixed
                      else if Real.isFinite lo andalso Real.abs (v - lo) <= 1.0e~12 then AtLower
                      else if Real.isFinite hi andalso Real.abs (v - hi) <= 1.0e~12 then AtUpper
                      else FreeSuperbasic)
                  end;
                loop (j + 1)
              end
          val () = loop 0
        in
          if !infFlag then
            {status = Infeasible, x = C.zerosVec n, y = C.zerosVec 0, z = C.zerosVec n,
             colStatus = Array.vector stA, rowStatus = Vector.fromList [],
             iterations = 0, infeasibleRay = NONE, unboundedRay = NONE}
          else
            case !unbRay of
              SOME ray =>
                {status = Unbounded, x = C.zerosVec n, y = C.zerosVec 0, z = C.zerosVec n,
                 colStatus = Array.vector stA, rowStatus = Vector.fromList [],
                 iterations = 0, infeasibleRay = NONE, unboundedRay = SOME ray}
            | NONE =>
                {status = Optimal, x = RealArray.vector xA, y = C.zerosVec 0, z = RealArray.vector zA,
                 colStatus = Array.vector stA, rowStatus = Vector.fromList [],
                 iterations = 0, infeasibleRay = NONE, unboundedRay = NONE}
        end
      else
        let
          (* Build M = [A, -I_m] column and row adjacency lists *)
          val csc = SparseMat.toCsc a
          val cp = SparseMat.colPtr csc
          val ri = SparseMat.rowIdx csc
          val cv = SparseMat.valuesReal csc
          val colData = Vector.tabulate (nTot, fn j =>
            if j < n then
              let
                val s = Vector.sub (cp, j)
                val e = Vector.sub (cp, j + 1)
                fun go (p, acc) =
                  if p >= e then List.rev acc
                  else
                    let val v = RealVector.sub (cv, p)
                    in if Real.abs v > 0.0 then go (p + 1, (Vector.sub (ri, p), v) :: acc) else go (p + 1, acc) end
              in go (s, []) end
            else [(j - n, ~1.0)])
          val csr = SparseMat.toCsr a
          val rp = SparseMat.rowPtr csr
          val ci = SparseMat.colIdx csr
          val rv = SparseMat.valuesReal csr
          val rowData = Vector.tabulate (m, fn r =>
            let
              val s = Vector.sub (rp, r)
              val e = Vector.sub (rp, r + 1)
              fun go (p, acc) =
                if p >= e then (n + r, ~1.0) :: acc
                else
                  let val v = RealVector.sub (rv, p)
                  in if Real.abs v > 0.0 then go (p + 1, (Vector.sub (ci, p), v) :: acc) else go (p + 1, acc) end
            in List.rev (go (s, [])) end)

          val cW = RealVector.tabulate (nTot, fn j => if j < n then RealVector.sub (c, j) else 0.0)
          val loW = RealVector.tabulate (nTot, fn j => if j < n then RealVector.sub (cL, j) else RealVector.sub (rL, j - n))
          val hiW = RealVector.tabulate (nTot, fn j => if j < n then RealVector.sub (cU, j) else RealVector.sub (rU, j - n))

          (* Initial slack basis B = {n, ..., n+m-1} *)
          val basis = Array.tabulate (m, fn i => n + i)
          val varSt = Array.tabulate (nTot, fn j => if j >= n then Basic else AtLower)
          val bfRef = ref (makeNegIBasis m)
          val itersRef = ref 0

          (* Check if initial slack basis is ALREADY dual feasible *)
          fun assignInitialNonbasic () : bool =
            let
              fun loop (j, ok) =
                if j >= n then ok
                else
                  let
                    val cj = RealVector.sub (c, j)
                    val lo = RealVector.sub (cL, j)
                    val hi = RealVector.sub (cU, j)
                  in
                    if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then
                      (Array.update (varSt, j, Fixed); loop (j + 1, ok))
                    else if cj > tolOpt then
                      if Real.isFinite lo then (Array.update (varSt, j, AtLower); loop (j + 1, ok))
                      else loop (j + 1, false)
                    else if cj < ~tolOpt then
                      if Real.isFinite hi then (Array.update (varSt, j, AtUpper); loop (j + 1, ok))
                      else loop (j + 1, false)
                    else
                      (Array.update (varSt, j,
                         if Real.isFinite lo then AtLower
                         else if Real.isFinite hi then AtUpper
                         else FreeSuperbasic);
                       loop (j + 1, ok))
                  end
            in
              loop (0, true)
            end

          val initDualFeas = assignInitialNonbasic ()

          (* Koberstein Dual Phase I if initial basis is not dual feasible *)
          val phase1Outcome =
            if initDualFeas then SOME (DseOptimal, NONE : RealVector.vector option)
            else
              let
                val loP1 = RealVector.tabulate (nTot, fn j =>
                  let val lo = RealVector.sub (loW, j)
                      val hi = RealVector.sub (hiW, j)
                  in
                    if not (Real.isFinite lo) andalso not (Real.isFinite hi) then ~1.0
                    else if Real.isFinite lo andalso not (Real.isFinite hi) then 0.0
                    else if not (Real.isFinite lo) andalso Real.isFinite hi then ~1.0
                    else 0.0
                  end)
                val hiP1 = RealVector.tabulate (nTot, fn j =>
                  let val lo = RealVector.sub (loW, j)
                      val hi = RealVector.sub (hiW, j)
                  in
                    if not (Real.isFinite lo) andalso not (Real.isFinite hi) then 1.0
                    else if Real.isFinite lo andalso not (Real.isFinite hi) then 1.0
                    else if not (Real.isFinite lo) andalso Real.isFinite hi then 0.0
                    else 0.0
                  end)
                (* Assign initial nonbasics dual-feasibly on bounded [loP1, hiP1] *)
                val () =
                  let
                    fun setJ j =
                      if j >= n then ()
                      else
                        let
                          val cj = RealVector.sub (c, j)
                          val l1 = RealVector.sub (loP1, j)
                          val u1 = RealVector.sub (hiP1, j)
                        in
                          if Real.abs (u1 - l1) <= 1.0e~12 then Array.update (varSt, j, Fixed)
                          else if cj >= 0.0 then Array.update (varSt, j, AtLower)
                          else Array.update (varSt, j, AtUpper);
                          setJ (j + 1)
                        end
                  in setJ 0 end
                val (p1Out, wP1, _, dP1) =
                  runDualSimplexPhase (opts, m, nTot, colData, rowData, cW, loP1, hiP1,
                                       basis, varSt, bfRef, itersRef, maxIters)
              in
                case p1Out of
                  DseOptimal =>
                    let
                      val p1Obj = C.dotArrVec (wP1, cW)
                    in
                      if p1Obj < ~1.0e~7 then
                        (* Dual is infeasible! wP1[0..n-1] is an exact recession ray with c^T d < 0 *)
                        let
                          val ray = RealVector.tabulate (n, fn j => RealArray.sub (wP1, j))
                        in
                          SOME (DseOptimal, SOME ray)
                        end
                      else
                        (* Map nonbasic statuses cleanly to original bounds [loW, hiW] *)
                        let
                          fun mapSt j =
                            if j >= nTot then ()
                            else
                              (case Array.sub (varSt, j) of
                                 Basic => ()
                               | _ =>
                                   let
                                     val lo = RealVector.sub (loW, j)
                                     val hi = RealVector.sub (hiW, j)
                                     val dj = RealArray.sub (dP1, j)
                                   in
                                     if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then
                                       Array.update (varSt, j, Fixed)
                                     else if dj > tolOpt then
                                       Array.update (varSt, j, if Real.isFinite lo then AtLower else FreeSuperbasic)
                                     else if dj < ~tolOpt then
                                       Array.update (varSt, j, if Real.isFinite hi then AtUpper else FreeSuperbasic)
                                     else
                                       Array.update (varSt, j,
                                         if Real.isFinite lo then AtLower
                                         else if Real.isFinite hi then AtUpper
                                         else FreeSuperbasic)
                                   end;
                               mapSt (j + 1))
                        in
                          mapSt 0;
                          SOME (DseOptimal, NONE)
                        end
                    end
                | other => SOME (other, NONE)
              end
        in
          case phase1Outcome of
            SOME (DseOptimal, SOME ray) =>
              (* Dual infeasible: distinguish Unbounded vs InfeasibleOrUnbounded via feasibility check (c=0) *)
              let
                val b2 = Array.tabulate (m, fn i => n + i)
                val st2 = Array.tabulate (nTot, fn j =>
                  if j >= n then Basic
                  else if Real.isFinite (RealVector.sub (loW, j)) andalso Real.isFinite (RealVector.sub (hiW, j)) andalso
                          (RealVector.sub (hiW, j) - RealVector.sub (loW, j)) <= 1.0e~12 then Fixed
                  else if Real.isFinite (RealVector.sub (loW, j)) then AtLower
                  else if Real.isFinite (RealVector.sub (hiW, j)) then AtUpper
                  else FreeSuperbasic)
                val bf2 = ref (makeNegIBasis m)
                val (fOut, _, _, _) =
                  runDualSimplexPhase (opts, m, nTot, colData, rowData, C.zerosVec nTot, loW, hiW,
                                       b2, st2, bf2, itersRef, maxIters)
                val stFinal =
                  case fOut of
                    DseOptimal => Unbounded
                  | DseDualUnbounded _ => Infeasible
                  | _ => InfeasibleOrUnbounded
              in
                {status = stFinal, x = C.zerosVec n, y = C.zerosVec m, z = C.zerosVec n,
                 colStatus = Vector.tabulate (n, fn j => Array.sub (varSt, j)),
                 rowStatus = Vector.tabulate (m, fn i => Array.sub (varSt, n + i)),
                 iterations = !itersRef,
                 infeasibleRay = NONE,
                 unboundedRay = if stFinal = Unbounded then SOME ray else NONE}
              end
          | SOME (DseOptimal, NONE) =>
              (* Phase II Dual Simplex on original bounds *)
              let
                val (p2Out, wSol, piSol, dSol) =
                  runDualSimplexPhase (opts, m, nTot, colData, rowData, cW, loW, hiW,
                                       basis, varSt, bfRef, itersRef, maxIters)
                val xOut = RealVector.tabulate (n, fn j => RealArray.sub (wSol, j))
                val yOut = RealArray.vector piSol
                val zOut = RealVector.tabulate (n, fn j => RealArray.sub (dSol, j))
                val cSt = Vector.tabulate (n, fn j => Array.sub (varSt, j))
                val rSt = Vector.tabulate (m, fn i => Array.sub (varSt, n + i))
              in
                case p2Out of
                  DseOptimal =>
                    {status = Optimal, x = xOut, y = yOut, z = zOut,
                     colStatus = cSt, rowStatus = rSt, iterations = !itersRef,
                     infeasibleRay = NONE, unboundedRay = NONE}
                | DseDualUnbounded ray =>
                    {status = Infeasible, x = xOut, y = yOut, z = zOut,
                     colStatus = cSt, rowStatus = rSt, iterations = !itersRef,
                     infeasibleRay = SOME ray, unboundedRay = NONE}
                | DseMaxIter =>
                    {status = MaxIter, x = xOut, y = yOut, z = zOut,
                     colStatus = cSt, rowStatus = rSt, iterations = !itersRef,
                     infeasibleRay = NONE, unboundedRay = NONE}
                | DseSingular =>
                    {status = Stalled, x = xOut, y = yOut, z = zOut,
                     colStatus = cSt, rowStatus = rSt, iterations = !itersRef,
                     infeasibleRay = NONE, unboundedRay = NONE}
              end
          | SOME (DseMaxIter, _) =>
              {status = MaxIter, x = C.zerosVec n, y = C.zerosVec m, z = C.zerosVec n,
               colStatus = Vector.tabulate (n, fn _ => AtLower),
               rowStatus = Vector.tabulate (m, fn _ => Basic),
               iterations = !itersRef, infeasibleRay = NONE, unboundedRay = NONE}
          | _ =>
              {status = Stalled, x = C.zerosVec n, y = C.zerosVec m, z = C.zerosVec n,
               colStatus = Vector.tabulate (n, fn _ => AtLower),
               rowStatus = Vector.tabulate (m, fn _ => Basic),
               iterations = !itersRef, infeasibleRay = NONE, unboundedRay = NONE}
        end
    end

  (* ================================================================
     3. Mehrotra Predictor-Corrector Primal-Dual Sparse IPM
        (Augmented KKT via SparseLdlt + Gondzio Multiple Centrality Correctors)
     ================================================================ *)

  (* Converts general two-sided bounded LP into standard equality form:
     min cStd^T u  s.t.  AStd u = bStd,  u >= 0
     with exact reconstruction maps for x, y, z. *)
  datatype var_map =
      VmShifted of {orig : int, lo : real, uIdx : int, upperCon : int option}
    | VmNegShifted of {orig : int, hi : real, uIdx : int}
    | VmFree of {orig : int, posIdx : int, negIdx : int}
    | VmFixed of {orig : int, valFixed : real}

  datatype row_map =
      RmEq of {orig : int, eqIdx : int}
    | RmGe of {orig : int, eqIdx : int, slackIdx : int}
    | RmLe of {orig : int, eqIdx : int, slackIdx : int}
    | RmRange of {orig : int, eqLoIdx : int, slackLo : int, eqHiIdx : int, slackHi : int}
    | RmFree of {orig : int}

  fun solveIpm (opts : options,
                c : RealVector.vector, a : SparseMat.f64,
                rL : RealVector.vector, rU : RealVector.vector,
                cL : RealVector.vector, cU : RealVector.vector)
      : {status : status, x : RealVector.vector, y : RealVector.vector, z : RealVector.vector,
         colStatus : basis_status vector, rowStatus : basis_status vector,
         iterations : int, infeasibleRay : RealVector.vector option,
         unboundedRay : RealVector.vector option} =
    let
      val (m, n) = SparseMat.shape a
      val nextU = ref 0
      val nextEq = ref 0
      val cStdList = ref ([] : real list)
      val bStdList = ref ([] : real list)
      val trips = ref ([] : (int * int * real) list)

      fun allocU (cost : real) : int =
        let val id = !nextU
        in nextU := id + 1; cStdList := cost :: !cStdList; id end

      fun allocEq (rhs : real) : int =
        let val id = !nextEq
        in nextEq := id + 1; bStdList := rhs :: !bStdList; id end

      (* Map original variables *)
      val varMaps = Vector.tabulate (n, fn j =>
        let
          val lo = RealVector.sub (cL, j)
          val hi = RealVector.sub (cU, j)
          val cj = RealVector.sub (c, j)
        in
          if Real.isFinite lo andalso Real.isFinite hi andalso Real.abs (hi - lo) <= 1.0e~12 then
            VmFixed {orig = j, valFixed = 0.5 * (lo + hi)}
          else if Real.isFinite lo then
            let
              val uIdx = allocU cj
              val upOpt =
                if Real.isFinite hi then
                  let
                    val sIdx = allocU 0.0
                    val eqId = allocEq (hi - lo)
                  in
                    trips := (eqId, uIdx, 1.0) :: (eqId, sIdx, 1.0) :: !trips;
                    SOME eqId
                  end
                else NONE
            in
              VmShifted {orig = j, lo = lo, uIdx = uIdx, upperCon = upOpt}
            end
          else if Real.isFinite hi then
            let val uIdx = allocU (~cj)
            in VmNegShifted {orig = j, hi = hi, uIdx = uIdx} end
          else
            let
              val pIdx = allocU cj
              val nIdx = allocU (~cj)
            in
              VmFree {orig = j, posIdx = pIdx, negIdx = nIdx}
            end
        end)

      (* Map original rows *)
      val csr = SparseMat.toCsr a
      val rp = SparseMat.rowPtr csr
      val ci = SparseMat.colIdx csr
      val rv = SparseMat.valuesReal csr

      fun addRowTerms (eqId : int, rowI : int, baseRhs : real) : real =
        let
          val s = Vector.sub (rp, rowI)
          val e = Vector.sub (rp, rowI + 1)
          fun loop (p, rhsAcc) =
            if p >= e then rhsAcc
            else
              let
                val j = Vector.sub (ci, p)
                val aij = RealVector.sub (rv, p)
              in
                if Real.== (aij, 0.0) then loop (p + 1, rhsAcc)
                else
                  case Vector.sub (varMaps, j) of
                    VmFixed {valFixed, ...} => loop (p + 1, rhsAcc - aij * valFixed)
                  | VmShifted {lo, uIdx, ...} =>
                      (trips := (eqId, uIdx, aij) :: !trips;
                       loop (p + 1, rhsAcc - aij * lo))
                  | VmNegShifted {hi, uIdx, ...} =>
                      (trips := (eqId, uIdx, ~aij) :: !trips;
                       loop (p + 1, rhsAcc - aij * hi))
                  | VmFree {posIdx, negIdx, ...} =>
                      (trips := (eqId, posIdx, aij) :: (eqId, negIdx, ~aij) :: !trips;
                       loop (p + 1, rhsAcc))
              end
        in
          loop (s, baseRhs)
        end

      val bPatch = ref ([] : (int * real) list)
      val rowMaps = Vector.tabulate (m, fn i =>
        let
          val lo = RealVector.sub (rL, i)
          val hi = RealVector.sub (rU, i)
        in
          if Real.isFinite lo andalso Real.isFinite hi andalso Real.abs (hi - lo) <= 1.0e~12 then
            let
              val eqId = allocEq 0.0
              val rhs = addRowTerms (eqId, i, 0.5 * (lo + hi))
            in
              bPatch := (eqId, rhs) :: !bPatch;
              RmEq {orig = i, eqIdx = eqId}
            end
          else if Real.isFinite lo andalso Real.isFinite hi then
            let
              val eqLo = allocEq 0.0
              val sLo = allocU 0.0
              val rhsLo = addRowTerms (eqLo, i, lo)
              val () = trips := (eqLo, sLo, ~1.0) :: !trips
              val eqHi = allocEq 0.0
              val sHi = allocU 0.0
              val rhsHi = addRowTerms (eqHi, i, hi)
              val () = trips := (eqHi, sHi, 1.0) :: !trips
            in
              bPatch := (eqLo, rhsLo) :: (eqHi, rhsHi) :: !bPatch;
              RmRange {orig = i, eqLoIdx = eqLo, slackLo = sLo, eqHiIdx = eqHi, slackHi = sHi}
            end
          else if Real.isFinite lo then
            let
              val eqLo = allocEq 0.0
              val sLo = allocU 0.0
              val rhsLo = addRowTerms (eqLo, i, lo)
              val () = trips := (eqLo, sLo, ~1.0) :: !trips
            in
              bPatch := (eqLo, rhsLo) :: !bPatch;
              RmGe {orig = i, eqIdx = eqLo, slackIdx = sLo}
            end
          else if Real.isFinite hi then
            let
              val eqHi = allocEq 0.0
              val sHi = allocU 0.0
              val rhsHi = addRowTerms (eqHi, i, hi)
              val () = trips := (eqHi, sHi, 1.0) :: !trips
            in
              bPatch := (eqHi, rhsHi) :: !bPatch;
              RmLe {orig = i, eqIdx = eqHi, slackIdx = sHi}
            end
          else
            RmFree {orig = i}
        end)

      val nS = !nextU
      val mS = !nextEq
    in
      if nS = 0 orelse mS = 0 then
        (* Fallback cleanly to dual simplex for trivial standard forms *)
        solveDualSimplex (opts, c, a, rL, rU, cL, cU)
      else
        let
          val cStd = RealVector.fromList (List.rev (!cStdList))
          val bArr = RealArray.fromList (List.rev (!bStdList))
          val () = List.app (fn (idx, v) => RealArray.update (bArr, idx, v)) (!bPatch)
          val bStd = RealArray.vector bArr
          val aStd = SparseMat.fromTriplets TensorDtype.f64
            {rows = mS, cols = nS, entries = !trips}

          (* Static augmented KKT pattern:
             K = [ -(D + deltaP I)   A^T ]
                 [  A                deltaD I ]
             Size N_kkt = nS + mS. Analyze ONCE with SparseLdlt! *)
          val nKkt = nS + mS
          val aTrips = C.sparseToTriplets aStd
          val ldltOpts : SparseLdlt.options = {
            mode = SparseLdlt.LdltIndefinite,
            ordering = SparseOrder.Amd,
            pivTol = 0.01,
            refineSteps = 1,
            limits = C.toSparseLimits (#limits opts)
          }

          fun buildKkt (diagNeg : RealVector.vector, deltaD : real) : SparseMat.f64 =
            let
              fun addDiagP (j, acc) =
                if j >= nS then acc
                else addDiagP (j + 1, (j, j, ~(RealVector.sub (diagNeg, j))) :: acc)
              fun addDiagD (i, acc) =
                if i >= mS then acc
                else addDiagD (i + 1, (nS + i, nS + i, deltaD) :: acc)
              val off = List.foldl (fn ((r, col, v), acc) =>
                (nS + r, col, v) :: (col, nS + r, v) :: acc) [] aTrips
              val all = addDiagD (0, addDiagP (0, off))
            in
              SparseMat.fromTriplets TensorDtype.f64 {rows = nKkt, cols = nKkt, entries = all}
            end

          val initDiag = RealVector.tabulate (nS, fn _ => 1.0)
          val kktPat = buildKkt (initDiag, 1.0e~8)
          val kktSym = SparseLdlt.analyze ldltOpts kktPat

          (* Mehrotra starting point (u > 0, y, s > 0) *)
          val scale0 = Real.max (1.0, Real.max (C.normInf cStd, C.normInf bStd))
          val uA = RealArray.array (nS, scale0)
          val sA = RealArray.array (nS, scale0)
          val yA = RealArray.array (mS, 0.0)
          (* Try least-norm initial projection for better starting point *)
          val () =
            (let
               val fac0 = SparseLdlt.factorize (kktSym, buildKkt (initDiag, 1.0e~7))
               val rhs0 = RealVector.tabulate (nKkt, fn k =>
                 if k < nS then 0.0 else RealVector.sub (bStd, k - nS))
               val sol0 = Tensor.toRealVector (SparseLdlt.solveVec (fac0, C.vecToTensor1 rhs0))
               val rhs1 = RealVector.tabulate (nKkt, fn k =>
                 if k < nS then RealVector.sub (cStd, k) else 0.0)
               val sol1 = Tensor.toRealVector (SparseLdlt.solveVec (fac0, C.vecToTensor1 rhs1))
               val minU = ref 0.0
               val minS = ref 0.0
               fun initLoop j =
                 if j >= nS then ()
                 else
                   let
                     val uj = RealVector.sub (sol0, j)
                     val sj = RealVector.sub (cStd, j) - RealVector.sub (sol1, j)
                   in
                     RealArray.update (uA, j, uj);
                     RealArray.update (sA, j, sj);
                     if uj < !minU then minU := uj else ();
                     if sj < !minS then minS := sj else ();
                     initLoop (j + 1)
                   end
               val () = initLoop 0
               fun initY i =
                 if i >= mS then ()
                 else (RealArray.update (yA, i, RealVector.sub (sol1, nS + i)); initY (i + 1))
               val () = initY 0
               val du = Real.max (0.0, ~1.5 * !minU) + 1.0
               val ds = Real.max (0.0, ~1.5 * !minS) + 1.0
               fun shift j =
                 if j >= nS then ()
                 else
                   (RealArray.update (uA, j, Real.max (1.0, RealArray.sub (uA, j) + du));
                    RealArray.update (sA, j, Real.max (1.0, RealArray.sub (sA, j) + ds));
                    shift (j + 1))
             in
               shift 0
             end)
            handle _ => ()

          val normB = 1.0 + C.norm2 bStd
          val normC = 1.0 + C.norm2 cStd
          val maxIpmIters = Int.min (Int.min (#maxIter opts, #maxIter (#limits opts)), 200)
          val tolFeas = #tolFeas opts
          val tolOpt = #tolOpt opts
          val tolGap = #tolGap opts

          fun stepToBoundary (v : RealArray.array, dv : RealVector.vector) : real =
            let
              fun loop (j, a) =
                if j >= nS then a
                else
                  let val dj = RealVector.sub (dv, j)
                  in
                    if dj < ~1.0e~20 then
                      let val ratio = ~(RealArray.sub (v, j)) / dj
                      in loop (j + 1, Real.min (a, ratio)) end
                    else loop (j + 1, a)
                  end
            in
              Real.max (0.0, loop (0, 1.0))
            end

          fun solveKktStep (fac : real SparseLdlt.factor,
                            rd : RealVector.vector,
                            rp : RealVector.vector,
                            rc : RealVector.vector) : RealVector.vector * RealVector.vector * RealVector.vector =
            let
              (* Eliminate ds = u^{-1} (rc - s du):
                 -s u^{-1} du + A^T dy = rd - u^{-1} rc
                  A du                 = rp *)
              val rhs = RealVector.tabulate (nKkt, fn k =>
                if k < nS then
                  RealVector.sub (rd, k) - RealVector.sub (rc, k) / RealArray.sub (uA, k)
                else
                  RealVector.sub (rp, k - nS))
              val sol = Tensor.toRealVector (SparseLdlt.solveVec (fac, C.vecToTensor1 rhs))
              val du = RealVector.tabulate (nS, fn j => RealVector.sub (sol, j))
              val dy = RealVector.tabulate (mS, fn i => RealVector.sub (sol, nS + i))
              val ds = RealVector.tabulate (nS, fn j =>
                (RealVector.sub (rc, j) - RealArray.sub (sA, j) * RealVector.sub (du, j)) / RealArray.sub (uA, j))
            in
              (du, dy, ds)
            end

          fun ipmLoop (iter : int, regP : real, regD : real) : status * int =
            let
              val uV = RealArray.vector uA
              val yV = RealArray.vector yA
              val sV = RealArray.vector sA
              val au = C.spmvSafe (aStd, uV)
              val aty = C.spmvTSafe (aStd, yV)
              val rp = RealVector.tabulate (mS, fn i => RealVector.sub (bStd, i) - RealVector.sub (au, i))
              val rd = RealVector.tabulate (nS, fn j =>
                RealVector.sub (cStd, j) - RealVector.sub (aty, j) - RealVector.sub (sV, j))
              val pErr = C.norm2 rp / normB
              val dErr = C.norm2 rd / normC
              val mu = C.dot (uV, sV) / Real.fromInt nS
              val pObj = C.dot (cStd, uV)
              val dObj = C.dot (bStd, yV)
              val relGap = Real.abs (pObj - dObj) / (1.0 + Real.max (Real.abs pObj, Real.abs dObj))
            in
              if pErr <= tolFeas andalso dErr <= tolOpt andalso relGap <= tolGap then
                (Optimal, iter)
              else if iter >= maxIpmIters then
                if pErr <= 100.0 * tolFeas andalso dErr <= 100.0 * tolOpt andalso relGap <= 100.0 * tolGap then
                  (Suboptimal, iter)
                else (MaxIter, iter)
              else if C.normInf uV > 1.0e14 orelse C.normInf yV > 1.0e14 then
                (InfeasibleOrUnbounded, iter)
              else
                let
                  val diag = RealVector.tabulate (nS, fn j =>
                    C.clamp (1.0e~12, 1.0e12, RealArray.sub (sA, j) / RealArray.sub (uA, j)) + regP)
                  fun tryFactor (rpCur, rdCur, tries) =
                    (SOME (SparseLdlt.factorize (kktSym, buildKkt (diag, rdCur))))
                    handle _ =>
                      if tries <= 0 then NONE
                      else tryFactor (rpCur * 100.0, rdCur * 100.0, tries - 1)
                in
                  case tryFactor (regP, regD, 4) of
                    NONE => (Stalled, iter)
                  | SOME fac =>
                      let
                        (* 1. Mehrotra Affine-Scaling Predictor *)
                        val rcAff = RealVector.tabulate (nS, fn j => ~(RealArray.sub (uA, j) * RealArray.sub (sA, j)))
                        val (duAff, dyAff, dsAff) = solveKktStep (fac, rd, rp, rcAff)
                        val aPAff = stepToBoundary (uA, duAff)
                        val aDAff = stepToBoundary (sA, dsAff)
                        val muAff =
                          let
                            fun go (j, acc) =
                              if j >= nS then acc / Real.fromInt nS
                              else
                                let
                                  val uj = RealArray.sub (uA, j) + aPAff * RealVector.sub (duAff, j)
                                  val sj = RealArray.sub (sA, j) + aDAff * RealVector.sub (dsAff, j)
                                in go (j + 1, acc + Real.max (0.0, uj * sj)) end
                          in go (0, 0.0) end
                        val sigma =
                          if mu > 0.0 then
                            let val ratio = muAff / mu
                            in C.clamp (1.0e~4, 0.8, ratio * ratio * ratio) end
                          else 0.1
                        (* 2. Mehrotra Corrector + Centering *)
                        val rcCor = RealVector.tabulate (nS, fn j =>
                          ~(RealArray.sub (uA, j) * RealArray.sub (sA, j))
                          - RealVector.sub (duAff, j) * RealVector.sub (dsAff, j)
                          + sigma * mu)
                        val (du0, dy0, ds0) = solveKktStep (fac, rd, rp, rcCor)
                        val aP0 = stepToBoundary (uA, du0)
                        val aD0 = stepToBoundary (sA, ds0)

                        (* 3. Gondzio Multiple Centrality Corrector (up to 2 cheap backsolves) *)
                        fun gondzio (duC, dyC, dsC, aPC, aDC, k) =
                          if k >= 2 orelse Real.min (aPC, aDC) >= 0.99 then (duC, dyC, dsC, aPC, aDC)
                          else
                            let
                              val aPTarg = Real.min (1.0, aPC + 0.08)
                              val aDTarg = Real.min (1.0, aDC + 0.08)
                              val betaMin = 0.1 * sigma * mu
                              val betaMax = 10.0 * sigma * mu
                              val rcG = RealVector.tabulate (nS, fn j =>
                                let
                                  val uj = RealArray.sub (uA, j) + aPTarg * RealVector.sub (duC, j)
                                  val sj = RealArray.sub (sA, j) + aDTarg * RealVector.sub (dsC, j)
                                  val vj = uj * sj
                                  val clamped = C.clamp (betaMin, betaMax, vj)
                                in
                                  C.clamp (~betaMax, betaMax, clamped - vj)
                                end)
                              val zeroRd = C.zerosVec nS
                              val zeroRp = C.zerosVec mS
                              val (duG, dyG, dsG) = solveKktStep (fac, zeroRd, zeroRp, rcG)
                              val duN = RealVector.tabulate (nS, fn j => RealVector.sub (duC, j) + RealVector.sub (duG, j))
                              val dyN = RealVector.tabulate (mS, fn i => RealVector.sub (dyC, i) + RealVector.sub (dyG, i))
                              val dsN = RealVector.tabulate (nS, fn j => RealVector.sub (dsC, j) + RealVector.sub (dsG, j))
                              val aPN = stepToBoundary (uA, duN)
                              val aDN = stepToBoundary (sA, dsN)
                            in
                              if Real.min (aPN, aDN) >= Real.min (aPC, aDC) + 0.01 then
                                gondzio (duN, dyN, dsN, aPN, aDN, k + 1)
                              else
                                (duC, dyC, dsC, aPC, aDC)
                            end
                        val (du, dy, ds, aPMax, aDMax) = gondzio (du0, dy0, ds0, aP0, aD0, 0)
                        val aP = Real.min (1.0, 0.995 * aPMax)
                        val aD = Real.min (1.0, 0.995 * aDMax)
                      in
                        if aP < 1.0e~12 andalso aD < 1.0e~12 then (Stalled, iter)
                        else
                          let
                            fun updUS j =
                              if j >= nS then ()
                              else
                                (RealArray.update (uA, j, Real.max (1.0e~15, RealArray.sub (uA, j) + aP * RealVector.sub (du, j)));
                                 RealArray.update (sA, j, Real.max (1.0e~15, RealArray.sub (sA, j) + aD * RealVector.sub (ds, j)));
                                 updUS (j + 1))
                            fun updY i =
                              if i >= mS then ()
                              else (RealArray.update (yA, i, RealArray.sub (yA, i) + aD * RealVector.sub (dy, i));
                                    updY (i + 1))
                          in
                            updUS 0;
                            updY 0;
                            ipmLoop (iter + 1, Real.max (1.0e~11, regP * 0.5), Real.max (1.0e~11, regD * 0.5))
                          end
                      end
                end
            end

          val (stIpm, ipmIters) = ipmLoop (0, 1.0e~8, 1.0e~8)

          (* Recover original x, y, z *)
          val xOut = RealVector.tabulate (n, fn j =>
            case Vector.sub (varMaps, j) of
              VmFixed {valFixed, ...} => valFixed
            | VmShifted {lo, uIdx, ...} => lo + RealArray.sub (uA, uIdx)
            | VmNegShifted {hi, uIdx, ...} => hi - RealArray.sub (uA, uIdx)
            | VmFree {posIdx, negIdx, ...} => RealArray.sub (uA, posIdx) - RealArray.sub (uA, negIdx))
          val yOut = RealVector.tabulate (m, fn i =>
            case Vector.sub (rowMaps, i) of
              RmEq {eqIdx, ...} => RealArray.sub (yA, eqIdx)
            | RmGe {eqIdx, ...} => RealArray.sub (yA, eqIdx)
            | RmLe {eqIdx, ...} => RealArray.sub (yA, eqIdx)
            | RmRange {eqLoIdx, eqHiIdx, ...} => RealArray.sub (yA, eqLoIdx) + RealArray.sub (yA, eqHiIdx)
            | RmFree _ => 0.0)
          val zOut = RealVector.tabulate (n, fn j =>
            case Vector.sub (varMaps, j) of
              VmFixed _ =>
                let val aty = C.spmvTSafe (a, yOut)
                in RealVector.sub (c, j) - RealVector.sub (aty, j) end
            | VmShifted {uIdx, upperCon, ...} =>
                let
                  val zLo = RealArray.sub (sA, uIdx)
                  val zHi = case upperCon of SOME eqId => RealArray.sub (yA, eqId) | NONE => 0.0
                in zLo + zHi end
            | VmNegShifted {uIdx, ...} => ~(RealArray.sub (sA, uIdx))
            | VmFree {posIdx, negIdx, ...} => RealArray.sub (sA, posIdx) - RealArray.sub (sA, negIdx))
          val colSt = Vector.tabulate (n, fn j =>
            let
              val xj = RealVector.sub (xOut, j)
              val lo = RealVector.sub (cL, j)
              val hi = RealVector.sub (cU, j)
            in
              if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then Fixed
              else if Real.isFinite lo andalso Real.abs (xj - lo) <= 1.0e~6 then AtLower
              else if Real.isFinite hi andalso Real.abs (xj - hi) <= 1.0e~6 then AtUpper
              else Basic
            end)
          val ax = C.spmvSafe (a, xOut)
          val rowSt = Vector.tabulate (m, fn i =>
            let
              val v = RealVector.sub (ax, i)
              val lo = RealVector.sub (rL, i)
              val hi = RealVector.sub (rU, i)
            in
              if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then Fixed
              else if Real.isFinite lo andalso Real.abs (v - lo) <= 1.0e~6 then AtLower
              else if Real.isFinite hi andalso Real.abs (v - hi) <= 1.0e~6 then AtUpper
              else Basic
            end)
        in
          (* Optional crossover or fallback on InfeasibleOrUnbounded/Stalled *)
          if (stIpm = Optimal andalso #crossover opts) orelse
             stIpm = InfeasibleOrUnbounded orelse stIpm = Stalled then
            let
              val dsRes = solveDualSimplex (opts, c, a, rL, rU, cL, cU)
            in
              if #status dsRes = Optimal orelse #status dsRes = Infeasible orelse #status dsRes = Unbounded then
                {status = #status dsRes, x = #x dsRes, y = #y dsRes, z = #z dsRes,
                 colStatus = #colStatus dsRes, rowStatus = #rowStatus dsRes,
                 iterations = ipmIters + #iterations dsRes,
                 infeasibleRay = #infeasibleRay dsRes,
                 unboundedRay = #unboundedRay dsRes}
              else
                {status = stIpm, x = xOut, y = yOut, z = zOut,
                 colStatus = colSt, rowStatus = rowSt, iterations = ipmIters,
                 infeasibleRay = NONE, unboundedRay = NONE}
            end
          else
            {status = stIpm, x = xOut, y = yOut, z = zOut,
             colStatus = colSt, rowStatus = rowSt, iterations = ipmIters,
             infeasibleRay = NONE, unboundedRay = NONE}
        end
    end

  (* ================================================================
     4. Top-Level `solve`, `solveDense`, and `sensitivity`
     ================================================================ *)

  fun solve (opts : options) (prob : problem) : solution =
    let
      val () = validateOptions opts
      val (m, n) = validateProblem (#limits opts, prob)
      val isMax = (#sense prob = Maximize)
      val sign = if isMax then ~1.0 else 1.0
      val cMin = if isMax then RealVector.map (fn v => ~v) (#c prob) else #c prob
      val offsetMin = sign * (#objOffset prob)

      fun finalize (st : status, x : RealVector.vector, yMin : RealVector.vector, zMin : RealVector.vector,
                    cSt : basis_status vector, rSt : basis_status vector, iters : int,
                    elimR : int, elimC : int,
                    infRay : RealVector.vector option, unbRay : RealVector.vector option) : solution =
        let
          val {ax, pRes, dRes, gap} =
            computeResiduals (cMin, #a prob, #rowLower prob, #rowUpper prob,
                              #colLower prob, #colUpper prob, x, yMin, zMin)
          val objMin = C.dot (cMin, x) + offsetMin
          val objVal = sign * objMin
          val yOut = if isMax then RealVector.map (fn v => ~v) yMin else yMin
          val zOut = if isMax then RealVector.map (fn v => ~v) zMin else zMin
        in
          {status = st, objVal = objVal, x = x, y = yOut, z = zOut,
           rowActivity = ax, colStatus = cSt, rowStatus = rSt,
           primalRes = pRes, dualRes = dRes, dualityGap = gap,
           iterations = iters, presolveElimRows = elimR, presolveElimCols = elimC,
           infeasibleRay = infRay, unboundedRay = unbRay}
        end

      fun runCore (cIn, aIn, rLIn, rUIn, cLIn, cUIn) =
        let
          val (mIn, nIn) = SparseMat.shape aIn
          val useMethod =
            case #method opts of
              DualSimplex => DualSimplex
            | Ipm => Ipm
            | Auto =>
                if mIn + nIn >= 400 andalso SparseMat.nnz aIn >= 2000 then Ipm
                else DualSimplex
          fun dispatch (cW, aW, rLW, rUW, cLW, cUW) =
            case useMethod of
              DualSimplex => solveDualSimplex (opts, cW, aW, rLW, rUW, cLW, cUW)
            | Ipm => solveIpm (opts, cW, aW, rLW, rUW, cLW, cUW)
            | Auto => solveDualSimplex (opts, cW, aW, rLW, rUW, cLW, cUW)
        in
          if #scale opts andalso mIn > 0 andalso nIn > 0 then
            let
              val sc = ruizScaleLp (aIn, cIn, rLIn, rUIn, cLIn, cUIn)
              val res = dispatch (#cS sc, #aS sc, #rLS sc, #rUS sc, #cLS sc, #cUS sc)
              val xU = RealVector.tabulate (nIn, fn j =>
                RealVector.sub (#x res, j) * RealVector.sub (#dc sc, j))
              val yU = RealVector.tabulate (mIn, fn i =>
                RealVector.sub (#y res, i) * RealVector.sub (#dr sc, i))
              val zU = RealVector.tabulate (nIn, fn j =>
                RealVector.sub (#z res, j) / RealVector.sub (#dc sc, j))
              val infU = Option.map (fn r =>
                RealVector.tabulate (mIn, fn i => RealVector.sub (r, i) * RealVector.sub (#dr sc, i)))
                (#infeasibleRay res)
              val unbU = Option.map (fn d =>
                RealVector.tabulate (nIn, fn j => RealVector.sub (d, j) * RealVector.sub (#dc sc, j)))
                (#unboundedRay res)
            in
              {status = #status res, x = xU, y = yU, z = zU,
               colStatus = #colStatus res, rowStatus = #rowStatus res,
               iterations = #iterations res, infeasibleRay = infU, unboundedRay = unbU}
            end
          else
            dispatch (cIn, aIn, rLIn, rUIn, cLIn, cUIn)
        end
    in
      if #presolve opts then
        case presolveLp (#tolFeas opts, #tolOpt opts, cMin, #a prob,
                         #rowLower prob, #rowUpper prob, #colLower prob, #colUpper prob) of
          PsInfeasible =>
            emptySolution (m, n, Infeasible, 0, 0, 0, NONE, NONE)
        | PsUnbounded ray =>
            emptySolution (m, n, Unbounded, 0, 0, 0, NONE, SOME ray)
        | PsReduced ps =>
            let
              val core = runCore (#cRed ps, #aRed ps, #rLRed ps, #rURed ps, #cLRed ps, #cURed ps)
            in
              case #status core of
                Optimal =>
                  let
                    val post = postsolveLp (ps, #x core, #y core, #z core, #colStatus core, #rowStatus core)
                  in
                    finalize (Optimal, #x post, #y post, #z post, #colStatus post, #rowStatus post,
                              #iterations core, #elimRows ps, #elimCols ps, NONE, NONE)
                  end
              | Infeasible =>
                  let
                    val rayOpt = Option.map (fn rRed =>
                      let
                        val full = RealArray.array (m, 0.0)
                        val () = Vector.appi (fn (iRed, iOrig) =>
                          RealArray.update (full, iOrig, RealVector.sub (rRed, iRed))) (#rowMap ps)
                      in RealArray.vector full end) (#infeasibleRay core)
                  in
                    emptySolution (m, n, Infeasible, #iterations core, #elimRows ps, #elimCols ps, rayOpt, NONE)
                  end
              | Unbounded =>
                  let
                    val rayOpt = Option.map (fn dRed =>
                      let
                        val full = RealArray.array (n, 0.0)
                        val () = Vector.appi (fn (jRed, jOrig) =>
                          RealArray.update (full, jOrig, RealVector.sub (dRed, jRed))) (#colMap ps)
                      in RealArray.vector full end) (#unboundedRay core)
                  in
                    emptySolution (m, n, Unbounded, #iterations core, #elimRows ps, #elimCols ps, NONE, rayOpt)
                  end
              | st =>
                  let
                    val post = postsolveLp (ps, #x core, #y core, #z core, #colStatus core, #rowStatus core)
                  in
                    finalize (st, #x post, #y post, #z post, #colStatus post, #rowStatus post,
                              #iterations core, #elimRows ps, #elimCols ps, NONE, NONE)
                  end
            end
      else
        let
          val core = runCore (cMin, #a prob, #rowLower prob, #rowUpper prob, #colLower prob, #colUpper prob)
        in
          finalize (#status core, #x core, #y core, #z core, #colStatus core, #rowStatus core,
                    #iterations core, 0, 0, #infeasibleRay core, #unboundedRay core)
        end
    end

  fun solveDense (opts : options) ({sense, c, a, rowLower, rowUpper, colLower, colUpper} : {
        sense : sense,
        c : RealVector.vector,
        a : Tensor.f64,
        rowLower : RealVector.vector,
        rowUpper : RealVector.vector,
        colLower : RealVector.vector,
        colUpper : RealVector.vector
      }) : solution =
    let
      val () =
        case Tensor.shape a of
          [_, _] => C.checkFiniteTensor ("A", a)
        | _ => E.fail (E.ShapeMismatch, "solveDense requires a 2-D constraint tensor A")
      val aSp = SparseMat.fromTensor {tol = 0.0} a
    in
      solve opts {
        sense = sense,
        c = c,
        objOffset = 0.0,
        a = aSp,
        rowLower = rowLower,
        rowUpper = rowUpper,
        colLower = colLower,
        colUpper = colUpper
      }
    end

  (* Exact LP Objective and RHS Sensitivity Ranging *)
  fun sensitivity (prob : problem, sol : solution) : ranging =
    let
      val () =
        if #status sol <> Optimal then
          E.fail (E.InvalidModel, "sensitivity requires an Optimal LP solution")
        else ()
      val (m, n) = validateProblem (L.default, prob)
      val () =
        if Vector.length (#colStatus sol) <> n orelse Vector.length (#rowStatus sol) <> m then
          E.fail (E.ShapeMismatch, "solution basis status vectors do not match problem dimensions")
        else ()
      val isMax = (#sense prob = Maximize)
      val sign = if isMax then ~1.0 else 1.0
      val cMin = if isMax then RealVector.map (fn v => ~v) (#c prob) else #c prob
      val yMin = if isMax then RealVector.map (fn v => ~v) (#y sol) else #y sol
      val zMin = if isMax then RealVector.map (fn v => ~v) (#z sol) else #z sol
      val nTot = n + m
      val loW = RealVector.tabulate (nTot, fn j =>
        if j < n then RealVector.sub (#colLower prob, j) else RealVector.sub (#rowLower prob, j - n))
      val hiW = RealVector.tabulate (nTot, fn j =>
        if j < n then RealVector.sub (#colUpper prob, j) else RealVector.sub (#rowUpper prob, j - n))
      val wVal = RealVector.tabulate (nTot, fn j =>
        if j < n then RealVector.sub (#x sol, j) else RealVector.sub (#rowActivity sol, j - n))
      val dW = RealVector.tabulate (nTot, fn j =>
        if j < n then RealVector.sub (zMin, j) else RealVector.sub (yMin, j - n))
      val stW = Vector.tabulate (nTot, fn j =>
        if j < n then Vector.sub (#colStatus sol, j) else Vector.sub (#rowStatus sol, j - n))

      (* Collect basis indices; must have size m *)
      val basicList = ref ([] : int list)
      val () = Vector.appi (fn (j, st) =>
        if st = Basic then basicList := j :: !basicList else ()) stW
      val basisVec = Vector.fromList (List.rev (!basicList))
    in
      if m = 0 then
        let
          val objLo = RealVector.tabulate (n, fn j =>
            let val cj = RealVector.sub (#c prob, j)
                val zj = RealVector.sub (zMin, j)
            in
              case Vector.sub (#colStatus sol, j) of
                AtLower => if isMax then C.negInf else cj - zj
              | AtUpper => if isMax then cj + zj else C.negInf
              | Fixed => C.negInf
              | _ => cj
            end)
          val objHi = RealVector.tabulate (n, fn j =>
            let val cj = RealVector.sub (#c prob, j)
                val zj = RealVector.sub (zMin, j)
            in
              case Vector.sub (#colStatus sol, j) of
                AtLower => if isMax then cj + zj else C.inf
              | AtUpper => if isMax then C.inf else cj - zj
              | Fixed => C.inf
              | _ => cj
            end)
        in
          {objLower = objLo, objUpper = objHi, rhsLower = C.zerosVec 0, rhsUpper = C.zerosVec 0}
        end
      else if Vector.length basisVec <> m then
        E.fail (E.SingularKkt, "sensitivity requires a full basic vertex solution with m basic variables")
      else
        let
          val csc = SparseMat.toCsc (#a prob)
          val cp = SparseMat.colPtr csc
          val ri = SparseMat.rowIdx csc
          val cv = SparseMat.valuesReal csc
          val colData = Vector.tabulate (nTot, fn j =>
            if j < n then
              let
                val s = Vector.sub (cp, j)
                val e = Vector.sub (cp, j + 1)
                fun go (p, acc) =
                  if p >= e then List.rev acc
                  else go (p + 1, (Vector.sub (ri, p), RealVector.sub (cv, p)) :: acc)
              in go (s, []) end
            else [(j - n, ~1.0)])
          val basisArr = Array.tabulate (m, fn i => Vector.sub (basisVec, i))
          val bf =
            case factorBasis (L.default, m, colData, basisArr) of
              SOME f => f
            | NONE => E.fail (E.SingularKkt, "optimal basis matrix is singular")

          (* Map var j -> basis position (~1 if nonbasic) *)
          val posInBasis = Array.array (nTot, ~1)
          val () = Vector.appi (fn (r, j) => Array.update (posInBasis, j, r)) basisVec

          (* Objective ranging in Minimize sense, then transform for Maximize *)
          val objLoMin = RealArray.array (n, C.negInf)
          val objHiMin = RealArray.array (n, C.inf)
          fun rangeObj j =
            if j >= n then ()
            else
              let
                val cj = RealVector.sub (cMin, j)
                val rPos = Array.sub (posInBasis, j)
              in
                if rPos < 0 then
                  let val dj = RealVector.sub (dW, j)
                  in
                    case Vector.sub (stW, j) of
                      AtLower => (RealArray.update (objLoMin, j, cj - dj); RealArray.update (objHiMin, j, C.inf))
                    | AtUpper => (RealArray.update (objLoMin, j, C.negInf); RealArray.update (objHiMin, j, cj - dj))
                    | Fixed => (RealArray.update (objLoMin, j, C.negInf); RealArray.update (objHiMin, j, C.inf))
                    | _ => (RealArray.update (objLoMin, j, cj); RealArray.update (objHiMin, j, cj))
                  end
                else
                  (* Basic variable j = B[rPos]: d_k(delta) = d_k - delta * alpha_k *)
                  let
                    val er = RealVector.tabulate (m, fn i => if i = rPos then 1.0 else 0.0)
                    val rho = btran (bf, er)
                    fun scanK (k, dMin, dMax) =
                      if k >= nTot then (dMin, dMax)
                      else
                        case Vector.sub (stW, k) of
                          Basic => scanK (k + 1, dMin, dMax)
                        | Fixed => scanK (k + 1, dMin, dMax)
                        | stK =>
                            let
                              val ak = List.foldl (fn ((r, v), acc) =>
                                acc + v * RealVector.sub (rho, r)) 0.0 (Vector.sub (colData, k))
                              val dk = RealVector.sub (dW, k)
                            in
                              if Real.abs ak <= 1.0e~12 then scanK (k + 1, dMin, dMax)
                              else
                                case stK of
                                  AtLower =>
                                    (* dk - delta * ak >= 0 *)
                                    if ak > 0.0 then scanK (k + 1, dMin, Real.min (dMax, dk / ak))
                                    else scanK (k + 1, Real.max (dMin, dk / ak), dMax)
                                | AtUpper =>
                                    (* dk - delta * ak <= 0 *)
                                    if ak > 0.0 then scanK (k + 1, Real.max (dMin, dk / ak), dMax)
                                    else scanK (k + 1, dMin, Real.min (dMax, dk / ak))
                                | FreeSuperbasic => (0.0, 0.0)
                                | _ => scanK (k + 1, dMin, dMax)
                            end
                    val (dMin, dMax) = scanK (0, C.negInf, C.inf)
                  in
                    RealArray.update (objLoMin, j, if Real.isFinite dMin then cj + dMin else C.negInf);
                    RealArray.update (objHiMin, j, if Real.isFinite dMax then cj + dMax else C.inf)
                  end;
                rangeObj (j + 1)
              end
          val () = rangeObj 0

          val objLower =
            if isMax then RealVector.tabulate (n, fn j =>
              let val hi = RealArray.sub (objHiMin, j)
              in if Real.isFinite hi then ~hi else C.negInf end)
            else RealArray.vector objLoMin
          val objUpper =
            if isMax then RealVector.tabulate (n, fn j =>
              let val lo = RealArray.sub (objLoMin, j)
              in if Real.isFinite lo then ~lo else C.inf end)
            else RealArray.vector objHiMin

          (* RHS ranging: shift row i active bound by delta -> slack s_i shifts by delta *)
          val rhsLo = RealArray.array (m, C.negInf)
          val rhsHi = RealArray.array (m, C.inf)
          fun rangeRhs i =
            if i >= m then ()
            else
              let
                val sIdx = n + i
                val rPos = Array.sub (posInBasis, sIdx)
                val siVal = RealVector.sub (wVal, sIdx)
                val rlo = RealVector.sub (#rowLower prob, i)
                val rhi = RealVector.sub (#rowUpper prob, i)
              in
                if rPos >= 0 then
                  (* Slack is basic: constraint inactive; active bound can move to current activity *)
                  (RealArray.update (rhsLo, i, if Real.isFinite rhi then siVal - rhi else C.negInf);
                   RealArray.update (rhsHi, i, if Real.isFinite rlo then siVal - rlo else C.inf))
                else
                  (* Slack is nonbasic: changing s_i by delta shifts w_B by -B^{-1} (-e_i) delta = +(B^{-1} e_i) delta *)
                  let
                    val ei = RealVector.tabulate (m, fn r => if r = i then 1.0 else 0.0)
                    val v = ftran (bf, ei)
                    fun scanB (r, dMin, dMax) =
                      if r >= m then (dMin, dMax)
                      else
                        let
                          val bVar = Vector.sub (basisVec, r)
                          val wb = RealVector.sub (wVal, bVar)
                          val lb = RealVector.sub (loW, bVar)
                          val ub = RealVector.sub (hiW, bVar)
                          val vr = RealVector.sub (v, r)
                        in
                          if Real.abs vr <= 1.0e~12 then scanB (r + 1, dMin, dMax)
                          else
                            let
                              (* lb <= wb + vr * delta <= ub *)
                              val (loD, hiD) =
                                if vr > 0.0 then
                                  (if Real.isFinite lb then (lb - wb) / vr else C.negInf,
                                   if Real.isFinite ub then (ub - wb) / vr else C.inf)
                                else
                                  (if Real.isFinite ub then (ub - wb) / vr else C.negInf,
                                   if Real.isFinite lb then (lb - wb) / vr else C.inf)
                            in
                              scanB (r + 1, Real.max (dMin, loD), Real.min (dMax, hiD))
                            end
                        end
                    val (dMin, dMax) = scanB (0, C.negInf, C.inf)
                  in
                    RealArray.update (rhsLo, i, dMin);
                    RealArray.update (rhsHi, i, dMax)
                  end;
                rangeRhs (i + 1)
              end
          val () = rangeRhs 0
        in
          {objLower = objLower, objUpper = objUpper,
           rhsLower = RealArray.vector rhsLo, rhsUpper = RealArray.vector rhsHi}
        end
    end
end
