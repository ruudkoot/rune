(* Sparse and dense linear programming (LP) solver: expanded Glop-style presolve
   and exact primal/dual postsolve, Ruiz equilibration, dual and primal revised
   simplex with steepest-edge pricing, Harris two-pass bound-flipping ratio
   tests, and adaptive sparse LU eta updates over `SparseLu`, Glop working-set
   sifting, Mehrotra predictor-corrector primal-dual sparse IPM over
   `SparseLdlt` with Gondzio centrality correctors and optional crossover,
   warm-start basis reuse, bipartite LP block decomposition, and exact
   objective and RHS sensitivity ranging.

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
    | PrimalSimplex
    | Sifting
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

  type warm_basis = {
    colStatus : basis_status vector,
    rowStatus : basis_status vector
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

  (* Verify exact Farkas ray y in Minimize/any form:
     h(y) = sum_{y_i>0} y_i rL_i + sum_{y_i<0} y_i rU_i
            - sum_{(A^T y)_j>0} (A^T y)_j cU_j - sum_{(A^T y)_j<0} (A^T y)_j cL_j > 0. *)
  fun verifyFarkasRay (a : SparseMat.f64,
                       rL : RealVector.vector, rU : RealVector.vector,
                       cL : RealVector.vector, cU : RealVector.vector,
                       y : RealVector.vector) : bool =
    let
      val (m, n) = SparseMat.shape a
      val normY = C.normInf y
    in
      if RealVector.length y <> m orelse not (Real.isFinite normY) orelse normY <= 1.0e~12 then false
      else
        let
          val aty = C.spmvTSafe (a, y)
          val ok = ref true
          val h = ref 0.0
          val tol = 1.0e~7 * normY
          fun rowLoop i =
            if i >= m orelse not (!ok) then ()
            else
              let val yi = RealVector.sub (y, i)
              in
                if yi > tol then
                  let val lo = RealVector.sub (rL, i)
                  in if Real.isFinite lo then h := !h + yi * lo else ok := false end
                else if yi < ~tol then
                  let val hi = RealVector.sub (rU, i)
                  in if Real.isFinite hi then h := !h + yi * hi else ok := false end
                else ();
                rowLoop (i + 1)
              end
          fun colLoop j =
            if j >= n orelse not (!ok) then ()
            else
              let val vj = RealVector.sub (aty, j)
              in
                if vj > tol then
                  let val hi = RealVector.sub (cU, j)
                  in if Real.isFinite hi then h := !h - vj * hi else ok := false end
                else if vj < ~tol then
                  let val lo = RealVector.sub (cL, j)
                  in if Real.isFinite lo then h := !h - vj * lo else ok := false end
                else ();
                colLoop (j + 1)
              end
        in
          rowLoop 0;
          colLoop 0;
          !ok andalso !h > 1.0e~7 * normY
        end
    end

  (* Verify exact primal recession ray d in Minimize form: c^T d < 0, bounds & A d recession-feasible. *)
  fun verifyRecessionRay (c : RealVector.vector, a : SparseMat.f64,
                          rL : RealVector.vector, rU : RealVector.vector,
                          cL : RealVector.vector, cU : RealVector.vector,
                          d : RealVector.vector) : bool =
    let
      val (m, n) = SparseMat.shape a
      val normD = C.normInf d
    in
      if RealVector.length d <> n orelse not (Real.isFinite normD) orelse normD <= 1.0e~12 then false
      else
        let
          val cd = C.dot (c, d)
          val ad = C.spmvSafe (a, d)
          val tol = 1.0e~6 * normD
          fun chkC j =
            if j >= n then true
            else
              let
                val dj = RealVector.sub (d, j)
                val lo = RealVector.sub (cL, j)
                val hi = RealVector.sub (cU, j)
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
                val lo = RealVector.sub (rL, i)
                val hi = RealVector.sub (rU, i)
              in
                if adi > tol andalso Real.isFinite hi then false
                else if adi < ~tol andalso Real.isFinite lo then false
                else chkR (i + 1)
              end
        in
          cd < ~1.0e~7 * normD andalso chkC 0 andalso chkR 0
        end
    end

  (* ================================================================
     1. Expanded Glop LP Presolve & Exact Primal/Dual/Basis Postsolve
        + Ruiz Equilibration
     ================================================================ *)

  type forcing_var = {
    col : int,
    coeff : real,
    forcedVal : real,
    cVal : real,
    isAtLower : bool,
    isFixed : bool,
    otherEntries : (int * real) list
  }

  datatype undo_step =
      UndoFixCol of {col : int, value : real, cVal : real, status : basis_status,
                     colEntries : (int * real) list}
    | UndoEmptyRow of {row : int}
    | UndoRedundantRow of {row : int}
    | UndoRowSingleton of {row : int, col : int, coeff : real,
                           oldColL : real, oldColU : real,
                           newColL : real, newColU : real,
                           rEq : bool}
    | UndoForcingRow of {row : int, atUpper : bool, rEq : bool, vars : forcing_var list}
    | UndoDoubletonRow of {row : int, col1 : int, col2 : int,
                           a1 : real, a2 : real, rhs : real,
                           alpha : real, beta : real, c1 : real,
                           oldL2 : real, oldU2 : real, newL2 : real, newU2 : real,
                           col1Entries : (int * real) list}
    | UndoImpliedFreeCol of {row : int, col : int, coeff : real, rhs : real,
                             cCol : real, otherCols : (int * real) list}
    | UndoDuplicateRow of {keep : int, drop : int, scale : real,
                           oldKeepL : real, oldKeepU : real,
                           newKeepL : real, newKeepU : real,
                           dropEq : bool}
    | UndoDuplicateCol of {keep : int, drop : int, scale : real,
                           lo1 : real, hi1 : real, lo2 : real, hi2 : real}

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

  fun addBoundInf (a : real, b : real) : real =
    if Real.isFinite a andalso Real.isFinite b then a + b
    else if C.isNegInf a orelse C.isNegInf b then C.negInf
    else C.inf

  fun scaleBoundVal (v : real, s : real) : real =
    if Real.isFinite v then v * s
    else if (v > 0.0 andalso s > 0.0) orelse (v < 0.0 andalso s < 0.0) then C.inf
    else C.negInf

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

      fun updateAssoc (key : int, delta : real, xs : (int * real) list) : (int * real) list =
        let
          fun go ([], found, acc) =
                if found then List.rev acc
                else if Real.abs delta > 1.0e~15 then List.rev ((key, delta) :: acc)
                else List.rev acc
            | go ((k, v) :: rest, found, acc) =
                if k = key then
                  let val nv = v + delta
                  in
                    if Real.abs nv > 1.0e~15 then go (rest, true, (k, nv) :: acc)
                    else go (rest, true, acc)
                  end
                else go (rest, found, (k, v) :: acc)
        in
          go (xs, false, [])
        end

      fun addMatrixEntry (r : int, col : int, delta : real) : unit =
        if Real.abs delta <= 1.0e~15 then ()
        else
          (Array.update (rowAdj, r, updateAssoc (col, delta, Array.sub (rowAdj, r)));
           Array.update (colAdj, col, updateAssoc (r, delta, Array.sub (colAdj, col))))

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
        List.filter (fn (j, v) => Array.sub (activeCol, j) andalso Real.abs v > 1.0e~15)
          (Array.sub (rowAdj, r))

      fun activeColEntries j =
        List.filter (fn (i, v) => Array.sub (activeRow, i) andalso Real.abs v > 1.0e~15)
          (Array.sub (colAdj, j))

      fun computeActivityBounds (ents : (int * real) list) : real * real =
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
        in
          actLoop (ents, 0.0, 0.0)
        end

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

      (* Duplicate row merging: bucket active rows by sorted column pattern *)
      fun mergeDuplicateRows () : bool =
        let
          val changed = ref false
          val buckets = ref (IntMap.empty : (int * (int * real) list) list IntMap.map)
          fun hashPattern (ents : (int * real) list) : int =
            let
              val len = List.length ents
              fun go ([], h) = h
                | go ((cIdx, _) :: rest, h) = go (rest, (h * 131 + cIdx + 7) mod 1073741823)
            in
              go (ents, len * 997)
            end
          fun checkProportional (e1 : (int * real) list, e2 : (int * real) list) : real option =
            case (e1, e2) of
              ((c1, v1) :: r1, (c2, v2) :: r2) =>
                if c1 <> c2 orelse Real.abs v1 <= 1.0e~12 orelse Real.abs v2 <= 1.0e~12 then NONE
                else
                  let
                    val lam = v2 / v1
                    fun eqRest ([], []) = SOME lam
                      | eqRest ((k1, a1) :: t1, (k2, a2) :: t2) =
                          if k1 = k2 andalso Real.abs (a2 - lam * a1) <= 1.0e~11 * (1.0 + Real.abs (lam * a1)) then
                            eqRest (t1, t2)
                          else NONE
                      | eqRest _ = NONE
                  in
                    if Real.isFinite lam andalso Real.abs lam > 1.0e~10 andalso Real.abs lam < 1.0e10 then
                      eqRest (r1, r2)
                    else NONE
                  end
            | _ => NONE
          fun loop i =
            if i >= m orelse isSome (!statusRef) then ()
            else if not (Array.sub (activeRow, i)) then loop (i + 1)
            else
              let
                val ents = ListSort.sort (fn ((c1, _), (c2, _)) => Int.compare (c1, c2)) (activeRowEntries i)
              in
                if List.length ents < 2 then loop (i + 1)
                else
                  let
                    val h = hashPattern ents
                    val reps = case IntMap.find (!buckets, h) of SOME xs => xs | NONE => []
                    fun findMatch [] = NONE
                      | findMatch ((rKeep, eKeep) :: rest) =
                          if not (Array.sub (activeRow, rKeep)) then findMatch rest
                          else
                            case checkProportional (eKeep, ents) of
                              SOME lam => SOME (rKeep, lam)
                            | NONE => findMatch rest
                  in
                    case findMatch reps of
                      SOME (rKeep, lam) =>
                        let
                          val oldKL = RealArray.sub (rLA, rKeep)
                          val oldKU = RealArray.sub (rUA, rKeep)
                          val dL = RealArray.sub (rLA, i)
                          val dU = RealArray.sub (rUA, i)
                          val dropEq = Real.isFinite dL andalso Real.isFinite dU andalso (dU - dL) <= 1.0e~12
                          val (impL, impU) =
                            if lam > 0.0 then
                              (if Real.isFinite dL then dL / lam else C.negInf,
                               if Real.isFinite dU then dU / lam else C.inf)
                            else
                              (if Real.isFinite dU then dU / lam else C.negInf,
                               if Real.isFinite dL then dL / lam else C.inf)
                          val newKL = Real.max (oldKL, impL)
                          val newKU = Real.min (oldKU, impU)
                        in
                          if newKL > newKU + tolFeas then
                            statusRef := SOME PsInfeasible
                          else
                            (RealArray.update (rLA, rKeep, newKL);
                             RealArray.update (rUA, rKeep, newKU);
                             Array.update (activeRow, i, false);
                             undo := UndoDuplicateRow {
                               keep = rKeep, drop = i, scale = lam,
                               oldKeepL = oldKL, oldKeepU = oldKU,
                               newKeepL = newKL, newKeepU = newKU,
                               dropEq = dropEq
                             } :: !undo;
                             changed := true);
                          loop (i + 1)
                        end
                    | NONE =>
                        (if List.length reps < 8 then
                           buckets := IntMap.insert (!buckets, h, (i, ents) :: reps)
                         else ();
                         loop (i + 1))
                  end
              end
        in
          loop 0;
          !changed
        end

      (* Duplicate column merging: parallel columns with proportional objective cost *)
      fun mergeDuplicateCols () : bool =
        let
          val changed = ref false
          val buckets = ref (IntMap.empty : (int * (int * real) list) list IntMap.map)
          fun hashPattern (ents : (int * real) list) : int =
            let
              val len = List.length ents
              fun go ([], h) = h
                | go ((rIdx, _) :: rest, h) = go (rest, (h * 131 + rIdx + 11) mod 1073741823)
            in
              go (ents, len * 1009)
            end
          fun checkParallelCol (j1 : int, e1 : (int * real) list, j2 : int, e2 : (int * real) list) : real option =
            case (e1, e2) of
              ((r1, v1) :: t1, (r2, v2) :: t2) =>
                if r1 <> r2 orelse Real.abs v1 <= 1.0e~12 orelse Real.abs v2 <= 1.0e~12 then NONE
                else
                  let
                    val lam = v2 / v1
                    val c1 = RealArray.sub (cA, j1)
                    val c2 = RealArray.sub (cA, j2)
                    fun eqRest ([], []) =
                          if Real.abs (c2 - lam * c1) <= 1.0e~11 * (1.0 + Real.abs (lam * c1) + Real.abs c2) then
                            SOME lam
                          else NONE
                      | eqRest ((k1, a1) :: s1, (k2, a2) :: s2) =
                          if k1 = k2 andalso Real.abs (a2 - lam * a1) <= 1.0e~11 * (1.0 + Real.abs (lam * a1)) then
                            eqRest (s1, s2)
                          else NONE
                      | eqRest _ = NONE
                  in
                    if Real.isFinite lam andalso Real.abs lam > 1.0e~10 andalso Real.abs lam < 1.0e10 then
                      eqRest (t1, t2)
                    else NONE
                  end
            | _ => NONE
          fun loop j =
            if j >= n orelse isSome (!statusRef) then ()
            else if not (Array.sub (activeCol, j)) then loop (j + 1)
            else
              let
                val ents = ListSort.sort (fn ((r1, _), (r2, _)) => Int.compare (r1, r2)) (activeColEntries j)
              in
                if List.null ents then loop (j + 1)
                else
                  let
                    val h = hashPattern ents
                    val reps = case IntMap.find (!buckets, h) of SOME xs => xs | NONE => []
                    fun findMatch [] = NONE
                      | findMatch ((cKeep, eKeep) :: rest) =
                          if not (Array.sub (activeCol, cKeep)) then findMatch rest
                          else
                            case checkParallelCol (cKeep, eKeep, j, ents) of
                              SOME lam => SOME (cKeep, lam)
                            | NONE => findMatch rest
                  in
                    case findMatch reps of
                      SOME (cKeep, lam) =>
                        let
                          val lo1 = RealArray.sub (cLA, cKeep)
                          val hi1 = RealArray.sub (cUA, cKeep)
                          val lo2 = RealArray.sub (cLA, j)
                          val hi2 = RealArray.sub (cUA, j)
                          val (lw, uw) =
                            if lam > 0.0 then
                              (addBoundInf (lo1, scaleBoundVal (lo2, lam)),
                               addBoundInf (hi1, scaleBoundVal (hi2, lam)))
                            else
                              (addBoundInf (lo1, scaleBoundVal (hi2, lam)),
                               addBoundInf (hi1, scaleBoundVal (lo2, lam)))
                        in
                          RealArray.update (cLA, cKeep, lw);
                          RealArray.update (cUA, cKeep, uw);
                          Array.update (activeCol, j, false);
                          undo := UndoDuplicateCol {
                            keep = cKeep, drop = j, scale = lam,
                            lo1 = lo1, hi1 = hi1, lo2 = lo2, hi2 = hi2
                          } :: !undo;
                          changed := true;
                          loop (j + 1)
                        end
                    | NONE =>
                        (if List.length reps < 8 then
                           buckets := IntMap.insert (!buckets, h, (j, ents) :: reps)
                         else ();
                         loop (j + 1))
                  end
              end
        in
          loop 0;
          !changed
        end

      fun sweep (allowDup : bool) : bool =
        let
          val changed = ref false

          (* 1. Fixed columns, empty columns, and implied-free column singletons in equality rows *)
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
                    | [(i, aij)] =>
                        (* Implied-free column singleton in an equality row *)
                        let
                          val rlo = RealArray.sub (rLA, i)
                          val rhi = RealArray.sub (rUA, i)
                          val isEq = Real.isFinite rlo andalso Real.isFinite rhi andalso (rhi - rlo) <= 1.0e~12
                        in
                          if isEq andalso Real.abs aij > 1.0e~10 then
                            let
                              val rhs = 0.5 * (rlo + rhi)
                              val rEnts = activeRowEntries i
                              val others = List.filter (fn (k, _) => k <> j) rEnts
                              val isTrulyFree = not (Real.isFinite lo) andalso not (Real.isFinite hi)
                              val isImpliedFree =
                                if isTrulyFree then true
                                else if List.null others then false
                                else
                                  let
                                    val (minO, maxO) = computeActivityBounds others
                                    (* x_j = (rhs - sum_{k!=j} a_{ik} x_k) / aij *)
                                    val (impL, impU) =
                                      if aij > 0.0 then
                                        (if Real.isFinite maxO then (rhs - maxO) / aij else C.negInf,
                                         if Real.isFinite minO then (rhs - minO) / aij else C.inf)
                                      else
                                        (if Real.isFinite minO then (rhs - minO) / aij else C.negInf,
                                         if Real.isFinite maxO then (rhs - maxO) / aij else C.inf)
                                    val loOk = (not (Real.isFinite lo)) orelse
                                               (Real.isFinite impL andalso impL >= lo - 1.0e~9)
                                    val hiOk = (not (Real.isFinite hi)) orelse
                                               (Real.isFinite impU andalso impU <= hi + 1.0e~9)
                                  in
                                    loOk andalso hiOk
                                  end
                            in
                              if isImpliedFree andalso not (List.null others) then
                                let
                                  val cj = RealArray.sub (cA, j)
                                  val mult = cj / aij
                                in
                                  offsetAcc := !offsetAcc + mult * rhs;
                                  List.app (fn (k, aik) =>
                                    RealArray.update (cA, k, RealArray.sub (cA, k) - mult * aik)) others;
                                  Array.update (activeRow, i, false);
                                  Array.update (activeCol, j, false);
                                  undo := UndoImpliedFreeCol {
                                    row = i, col = j, coeff = aij, rhs = rhs,
                                    cCol = cj, otherCols = others
                                  } :: !undo;
                                  changed := true;
                                  colPass (j + 1)
                                end
                              else colPass (j + 1)
                            end
                          else colPass (j + 1)
                        end
                    | _ => colPass (j + 1)
                  end
              end

          (* 2. Empty rows, row singletons, doubleton equality substitution,
                implied activity bounds, redundant rows, and forcing rows *)
          fun rowPass i =
            if i >= m orelse isSome (!statusRef) then ()
            else if not (Array.sub (activeRow, i)) then rowPass (i + 1)
            else
              let
                val rlo = RealArray.sub (rLA, i)
                val rhi = RealArray.sub (rUA, i)
                val isEq = Real.isFinite rlo andalso Real.isFinite rhi andalso (rhi - rlo) <= 1.0e~12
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
                                 newColL = newL, newColU = newU,
                                 rEq = isEq
                               } :: !undo;
                               changed := true;
                               rowPass (i + 1))
                          end
                    | [(ja, aa), (jb, ab)] =>
                        (* Try doubleton equality substitution if equality row and numerically stable *)
                        let
                          val tryDoubleton =
                            if isEq andalso ja <> jb andalso Real.abs aa > 1.0e~10 andalso Real.abs ab > 1.0e~10 then
                              let
                                val degA = List.length (activeColEntries ja)
                                val degB = List.length (activeColEntries jb)
                                val (j1, a1, j2, a2, deg1) =
                                  if degA <= degB andalso Real.abs (ab / aa) <= 1.0e4 then (ja, aa, jb, ab, degA)
                                  else if Real.abs (aa / ab) <= 1.0e4 then (jb, ab, ja, aa, degB)
                                  else (ja, aa, jb, ab, degA)
                                val l1 = RealArray.sub (cLA, j1)
                                val u1 = RealArray.sub (cUA, j1)
                                val l2 = RealArray.sub (cLA, j2)
                                val u2 = RealArray.sub (cUA, j2)
                                val fixed1 = Real.isFinite l1 andalso Real.isFinite u1 andalso (u1 - l1) <= 1.0e~12
                                val fixed2 = Real.isFinite l2 andalso Real.isFinite u2 andalso (u2 - l2) <= 1.0e~12
                              in
                                if not fixed1 andalso not fixed2 andalso deg1 <= 10 andalso
                                   Real.abs (a2 / a1) <= 1.0e4 then
                                  let
                                    val rhs = 0.5 * (rlo + rhi)
                                    val beta = rhs / a1
                                    val alpha = ~a2 / a1
                                    val (impL2, impU2) =
                                      if alpha > 0.0 then
                                        (if Real.isFinite l1 then (l1 - beta) / alpha else C.negInf,
                                         if Real.isFinite u1 then (u1 - beta) / alpha else C.inf)
                                      else
                                        (if Real.isFinite u1 then (u1 - beta) / alpha else C.negInf,
                                         if Real.isFinite l1 then (l1 - beta) / alpha else C.inf)
                                    val newL2 = Real.max (l2, impL2)
                                    val newU2 = Real.min (u2, impU2)
                                  in
                                    if newL2 > newU2 + tolFeas then
                                      (statusRef := SOME PsInfeasible; true)
                                    else
                                      let
                                        val c1 = RealArray.sub (cA, j1)
                                        val otherRows1 = List.filter (fn (r, _) => r <> i) (activeColEntries j1)
                                      in
                                        offsetAcc := !offsetAcc + c1 * beta;
                                        RealArray.update (cA, j2, RealArray.sub (cA, j2) + c1 * alpha);
                                        RealArray.update (cLA, j2, newL2);
                                        RealArray.update (cUA, j2, newU2);
                                        List.app (fn (r, ar1) =>
                                          let
                                            val shift = ar1 * beta
                                            val rl = RealArray.sub (rLA, r)
                                            val ru = RealArray.sub (rUA, r)
                                          in
                                            if Real.isFinite rl then RealArray.update (rLA, r, rl - shift) else ();
                                            if Real.isFinite ru then RealArray.update (rUA, r, ru - shift) else ();
                                            addMatrixEntry (r, j2, ar1 * alpha)
                                          end) otherRows1;
                                        Array.update (activeRow, i, false);
                                        Array.update (activeCol, j1, false);
                                        undo := UndoDoubletonRow {
                                          row = i, col1 = j1, col2 = j2,
                                          a1 = a1, a2 = a2, rhs = rhs,
                                          alpha = alpha, beta = beta, c1 = c1,
                                          oldL2 = l2, oldU2 = u2, newL2 = newL2, newU2 = newU2,
                                          col1Entries = otherRows1
                                        } :: !undo;
                                        changed := true;
                                        true
                                      end
                                  end
                                else false
                              end
                            else false
                        in
                          if tryDoubleton then rowPass (i + 1)
                          else
                            let val (minA, maxA) = computeActivityBounds ents
                            in checkRowActivity (i, rlo, rhi, isEq, ents, minA, maxA) end
                        end
                    | _ =>
                        let val (minA, maxA) = computeActivityBounds ents
                        in checkRowActivity (i, rlo, rhi, isEq, ents, minA, maxA) end
                  end
              end

          and checkRowActivity (i, rlo, rhi, isEq, ents, minA, maxA) =
            if (Real.isFinite minA andalso Real.isFinite rhi andalso minA > rhi + tolFeas) orelse
               (Real.isFinite maxA andalso Real.isFinite rlo andalso maxA < rlo - tolFeas) then
              statusRef := SOME PsInfeasible
            else if (not (Real.isFinite rlo) orelse (Real.isFinite minA andalso minA >= rlo - tolFeas)) andalso
                    (not (Real.isFinite rhi) orelse (Real.isFinite maxA andalso maxA <= rhi + tolFeas)) then
              (Array.update (activeRow, i, false);
               undo := UndoRedundantRow {row = i} :: !undo;
               changed := true;
               rowPass (i + 1))
            else if Real.isFinite minA andalso Real.isFinite rhi andalso Real.abs (minA - rhi) <= 1.0e~10 then
              (* Forcing row at upper bound: every variable forced to bound achieving minA *)
              (Array.update (activeRow, i, false);
               let
                 val fVars = List.map (fn (j, aij) =>
                   let
                     val lo = RealArray.sub (cLA, j)
                     val hi = RealArray.sub (cUA, j)
                     val isFix = Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12
                     val isAtLo = (aij > 0.0)
                     val fVal = if isAtLo then lo else hi
                     val cj = RealArray.sub (cA, j)
                     val oEnts = activeColEntries j
                   in
                     offsetAcc := !offsetAcc + cj * fVal;
                     List.app (fn (r, arj) =>
                       let
                         val delta = arj * fVal
                         val rl = RealArray.sub (rLA, r)
                         val ru = RealArray.sub (rUA, r)
                       in
                         if Real.isFinite rl then RealArray.update (rLA, r, rl - delta) else ();
                         if Real.isFinite ru then RealArray.update (rUA, r, ru - delta) else ()
                       end) oEnts;
                     Array.update (activeCol, j, false);
                     {col = j, coeff = aij, forcedVal = fVal, cVal = cj,
                      isAtLower = isAtLo, isFixed = isFix, otherEntries = oEnts}
                   end) ents
               in
                 undo := UndoForcingRow {row = i, atUpper = true, rEq = isEq, vars = fVars} :: !undo;
                 changed := true;
                 rowPass (i + 1)
               end)
            else if Real.isFinite maxA andalso Real.isFinite rlo andalso Real.abs (maxA - rlo) <= 1.0e~10 then
              (* Forcing row at lower bound: every variable forced to bound achieving maxA *)
              (Array.update (activeRow, i, false);
               let
                 val fVars = List.map (fn (j, aij) =>
                   let
                     val lo = RealArray.sub (cLA, j)
                     val hi = RealArray.sub (cUA, j)
                     val isFix = Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12
                     val isAtLo = (aij < 0.0)
                     val fVal = if isAtLo then lo else hi
                     val cj = RealArray.sub (cA, j)
                     val oEnts = activeColEntries j
                   in
                     offsetAcc := !offsetAcc + cj * fVal;
                     List.app (fn (r, arj) =>
                       let
                         val delta = arj * fVal
                         val rl = RealArray.sub (rLA, r)
                         val ru = RealArray.sub (rUA, r)
                       in
                         if Real.isFinite rl then RealArray.update (rLA, r, rl - delta) else ();
                         if Real.isFinite ru then RealArray.update (rUA, r, ru - delta) else ()
                       end) oEnts;
                     Array.update (activeCol, j, false);
                     {col = j, coeff = aij, forcedVal = fVal, cVal = cj,
                      isAtLower = isAtLo, isFixed = isFix, otherEntries = oEnts}
                   end) ents
               in
                 undo := UndoForcingRow {row = i, atUpper = false, rEq = isEq, vars = fVars} :: !undo;
                 changed := true;
                 rowPass (i + 1)
               end)
            else
              rowPass (i + 1)
        in
          colPass 0;
          rowPass 0;
          if allowDup andalso not (!changed) andalso not (isSome (!statusRef)) then
            let
              val rDup = mergeDuplicateRows ()
              val cDup = if not (isSome (!statusRef)) then mergeDuplicateCols () else false
            in
              rDup orelse cDup
            end
          else !changed
        end

      fun runSweeps k =
        if k >= 16 orelse isSome (!statusRef) then ()
        else if sweep (k < 6) then runSweeps (k + 1) else ()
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
                        in
                          if cIdx >= 0 andalso Real.abs v > 1.0e~15 then (rIdx, cIdx, v) :: a2
                          else a2
                        end) acc ents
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
        | UndoRowSingleton {row, col, coeff, oldColL, oldColU, newColL, newColU, rEq} =>
            let
              val zj = RealArray.sub (zA, col)
              val xj = RealArray.sub (xA, col)
              val loTightened = Real.isFinite newColL andalso
                (not (Real.isFinite oldColL) orelse newColL > oldColL + 1.0e~12)
              val hiTightened = Real.isFinite newColU andalso
                (not (Real.isFinite oldColU) orelse newColU < oldColU - 1.0e~12)
              val transferLo = loTightened andalso zj > 1.0e~13 andalso Real.abs (xj - newColL) <= 1.0e~6
              val transferHi = hiTightened andalso zj < ~1.0e~13 andalso Real.abs (xj - newColU) <= 1.0e~6
              val transferEq = rEq andalso loTightened andalso hiTightened
            in
              if transferLo orelse transferHi orelse transferEq then
                let val yi = zj / coeff
                in
                  RealArray.update (yA, row, yi);
                  RealArray.update (zA, col, 0.0);
                  Array.update (cStA, col, Basic);
                  Array.update (rStA, row,
                    if rEq then Fixed else if yi >= 0.0 then AtLower else AtUpper)
                end
              else
                (RealArray.update (yA, row, 0.0);
                 Array.update (rStA, row, Basic))
            end
        | UndoForcingRow {row, atUpper, rEq, vars} =>
            let
              val zTildes = List.map (fn v =>
                let
                  val s = List.foldl (fn ((r, arj), acc) =>
                    acc + arj * RealArray.sub (yA, r)) 0.0 (#otherEntries v)
                in
                  RealArray.update (xA, #col v, #forcedVal v);
                  (v, #cVal v - s)
                end) vars
              val (yi, bestCol) =
                if atUpper then
                  List.foldl (fn ((v, zt), (curY, curC)) =>
                    let val cand = zt / #coeff v
                    in if cand < curY then (cand, #col v) else (curY, curC) end)
                    (0.0, ~1) zTildes
                else
                  List.foldl (fn ((v, zt), (curY, curC)) =>
                    let val cand = zt / #coeff v
                    in if cand > curY then (cand, #col v) else (curY, curC) end)
                    (0.0, ~1) zTildes
              val rowActive = Real.abs yi > 1.0e~13 andalso bestCol >= 0
            in
              RealArray.update (yA, row, yi);
              Array.update (rStA, row,
                if not rowActive then Basic
                else if rEq then Fixed
                else if atUpper then AtUpper
                else AtLower);
              List.app (fn (v, zt) =>
                let
                  val col = #col v
                  val zNew = zt - #coeff v * yi
                  val st =
                    if rowActive andalso col = bestCol then Basic
                    else if #isFixed v then Fixed
                    else if #isAtLower v then AtLower
                    else AtUpper
                in
                  RealArray.update (zA, col, if rowActive andalso col = bestCol then 0.0 else zNew);
                  Array.update (cStA, col, st)
                end) zTildes
            end
        | UndoDoubletonRow {row, col1, col2, a1, alpha, beta, c1,
                            oldL2, oldU2, newL2, newU2, col1Entries, ...} =>
            let
              val x2 = RealArray.sub (xA, col2)
              val x1 = beta + alpha * x2
              val () = RealArray.update (xA, col1, x1)
              val s1 = List.foldl (fn ((r, ar1), acc) =>
                acc + ar1 * RealArray.sub (yA, r)) 0.0 col1Entries
              val z2Prime = RealArray.sub (zA, col2)
              val loTight = Real.isFinite newL2 andalso
                (not (Real.isFinite oldL2) orelse newL2 > oldL2 + 1.0e~12)
              val hiTight = Real.isFinite newU2 andalso
                (not (Real.isFinite oldU2) orelse newU2 < oldU2 - 1.0e~12)
              val transLo = loTight andalso z2Prime > 1.0e~13 andalso Real.abs (x2 - newL2) <= 1.0e~6
              val transHi = hiTight andalso z2Prime < ~1.0e~13 andalso Real.abs (x2 - newU2) <= 1.0e~6
            in
              if transLo orelse transHi then
                let
                  val z1 = z2Prime / alpha
                  val yi = (c1 - s1 - z1) / a1
                in
                  RealArray.update (zA, col2, 0.0);
                  RealArray.update (zA, col1, z1);
                  RealArray.update (yA, row, yi);
                  Array.update (cStA, col2, Basic);
                  Array.update (cStA, col1, if z1 >= 0.0 then AtLower else AtUpper);
                  Array.update (rStA, row, Fixed)
                end
              else
                let
                  val yi = (c1 - s1) / a1
                  val st2Fixed = (Array.sub (cStA, col2) = Fixed)
                  val orig2Free = not (Real.isFinite oldL2) orelse not (Real.isFinite oldU2) orelse
                                  (oldU2 - oldL2) > 1.0e~12
                in
                  RealArray.update (zA, col1, 0.0);
                  RealArray.update (yA, row, yi);
                  if st2Fixed andalso orig2Free then
                    (Array.update (cStA, col2,
                       if Real.isFinite oldL2 andalso Real.abs (x2 - oldL2) <= 1.0e~7 then AtLower
                       else if Real.isFinite oldU2 andalso Real.abs (x2 - oldU2) <= 1.0e~7 then AtUpper
                       else Basic);
                     Array.update (cStA, col1,
                       if Array.sub (cStA, col2) = Basic then Fixed else Basic))
                  else
                    Array.update (cStA, col1, Basic);
                  Array.update (rStA, row, Fixed)
                end
            end
        | UndoImpliedFreeCol {row, col, coeff, rhs, cCol, otherCols} =>
            let
              val sumO = List.foldl (fn ((k, aik), acc) =>
                acc + aik * RealArray.sub (xA, k)) 0.0 otherCols
              val xj = (rhs - sumO) / coeff
              val yi = cCol / coeff
            in
              RealArray.update (xA, col, xj);
              RealArray.update (zA, col, 0.0);
              RealArray.update (yA, row, yi);
              Array.update (cStA, col, Basic);
              Array.update (rStA, row, Fixed)
            end
        | UndoDuplicateRow {keep, drop, scale, oldKeepL, oldKeepU, newKeepL, newKeepU, dropEq} =>
            let
              val yK = RealArray.sub (yA, keep)
              val loTight = Real.isFinite newKeepL andalso
                (not (Real.isFinite oldKeepL) orelse newKeepL > oldKeepL + 1.0e~12)
              val hiTight = Real.isFinite newKeepU andalso
                (not (Real.isFinite oldKeepU) orelse newKeepU < oldKeepU - 1.0e~12)
              val transfer = (loTight andalso yK > 1.0e~13) orelse (hiTight andalso yK < ~1.0e~13)
            in
              if transfer then
                let val yD = yK / scale
                in
                  RealArray.update (yA, keep, 0.0);
                  RealArray.update (yA, drop, yD);
                  Array.update (rStA, keep, Basic);
                  Array.update (rStA, drop,
                    if dropEq then Fixed else if yD >= 0.0 then AtLower else AtUpper)
                end
              else
                (RealArray.update (yA, drop, 0.0);
                 Array.update (rStA, drop, Basic))
            end
        | UndoDuplicateCol {keep, drop, scale, lo1, hi1, lo2, hi2} =>
            let
              val w = RealArray.sub (xA, keep)
              val zw = RealArray.sub (zA, keep)
              val stW = Array.sub (cStA, keep)
              val (impLo2, impHi2) =
                if scale > 0.0 then
                  (if Real.isFinite hi1 then (w - hi1) / scale else C.negInf,
                   if Real.isFinite lo1 then (w - lo1) / scale else C.inf)
                else
                  (if Real.isFinite lo1 then (w - lo1) / scale else C.negInf,
                   if Real.isFinite hi1 then (w - hi1) / scale else C.inf)
              val a2 = Real.max (lo2, impLo2)
              val b2 = Real.min (hi2, impHi2)
              val x2 =
                if Real.isFinite a2 andalso Real.isFinite b2 andalso a2 > b2 then 0.5 * (a2 + b2)
                else if zw > 1.0e~12 then
                  if scale > 0.0 then
                    (if Real.isFinite a2 then a2 else if Real.isFinite b2 then b2 else 0.0)
                  else
                    (if Real.isFinite b2 then b2 else if Real.isFinite a2 then a2 else 0.0)
                else if zw < ~1.0e~12 then
                  if scale > 0.0 then
                    (if Real.isFinite b2 then b2 else if Real.isFinite a2 then a2 else 0.0)
                  else
                    (if Real.isFinite a2 then a2 else if Real.isFinite b2 then b2 else 0.0)
                else
                  if Real.isFinite a2 then a2
                  else if Real.isFinite b2 then b2
                  else 0.0
              val x1 = w - scale * x2
              fun boundStatus (xVal, lo, hi) =
                if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then Fixed
                else if Real.isFinite lo andalso Real.abs (xVal - lo) <= 1.0e~7 then AtLower
                else if Real.isFinite hi andalso Real.abs (xVal - hi) <= 1.0e~7 then AtUpper
                else FreeSuperbasic
              val stDrop0 = boundStatus (x2, lo2, hi2)
              val stKeep0 = boundStatus (x1, lo1, hi1)
              val (stKeep, stDrop) =
                if stW = Basic then
                  if stDrop0 <> FreeSuperbasic then (Basic, stDrop0)
                  else if stKeep0 <> FreeSuperbasic then (stKeep0, Basic)
                  else (Basic, FreeSuperbasic)
                else (stKeep0, stDrop0)
            in
              RealArray.update (xA, keep, x1);
              RealArray.update (xA, drop, x2);
              RealArray.update (zA, keep, zw);
              RealArray.update (zA, drop, scale * zw);
              Array.update (cStA, keep, stKeep);
              Array.update (cStA, drop, stDrop)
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
    baseNnz : int,
    etas : eta_vec list,              (* newest first *)
    etaCount : int,
    etaNnz : int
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
    {m = m, lu = NONE, isNegI = true, baseNnz = Int.max (m, 1), etas = [], etaCount = 0, etaNnz = 0}

  fun shouldRefactor (opts : options, bf : basis_fac) : bool =
    #etaCount bf >= #refactorFreq opts orelse
    #etaNnz bf > Int.max (4 * #m bf, 2 * #baseNnz bf)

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
        val {l = lNnz, u = uNnz} = SparseLu.nnzFactor fac
      in
        SOME {m = m, lu = SOME fac, isNegI = false, baseNnz = Int.max (m, lNnz + uNnz),
              etas = [], etaCount = 0, etaNnz = 0}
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
      fun collect (i, acc, cnt) =
        if i >= m then (acc, cnt)
        else if i = pivRow then collect (i + 1, acc, cnt)
        else
          let val v = RealVector.sub (aq, i)
          in if Real.abs v > 1.0e~15 then collect (i + 1, (i, v) :: acc, cnt + 1) else collect (i + 1, acc, cnt) end
      val (off, cnt) = collect (0, [], 0)
      val eta = {pivRow = pivRow, pivVal = pivVal, offDiag = off}
    in
      {m = m, lu = #lu bf, isNegI = #isNegI bf, baseNnz = #baseNnz bf,
       etas = eta :: #etas bf, etaCount = #etaCount bf + 1, etaNnz = #etaNnz bf + cnt + 1}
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
                        val ray = RealVector.tabulate (m, fn i => ~(leaveSign * RealVector.sub (rho, i)))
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
                      if q < 0 then
                        (* All eligible boxed candidates were flipped and remDelta > tolFeas:
                           h(y) = remDelta > 0 => proven primal infeasible with exact Farkas ray! *)
                        (List.app (fn (j, _) =>
                           case Array.sub (varSt, j) of
                             AtUpper => Array.update (varSt, j, AtLower)
                           | AtLower => Array.update (varSt, j, AtUpper)
                           | _ => ()) (!flipped);
                         if #etaCount (!bfRef) > 0 then
                           if refactorNow () then loop () else DseSingular
                         else
                           let
                             val ray = RealVector.tabulate (m, fn i => ~(leaveSign * RealVector.sub (rho, i)))
                           in
                             DseDualUnbounded ray
                           end)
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

                              (* Push eta or adaptive refactorize *)
                              val () = bfRef := pushEta (!bfRef, p, aq)
                              val () = itersRef := !itersRef + 1
                              val ok =
                                if shouldRefactor (opts, !bfRef) then refactorNow ()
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

  type core_result = {
    status : status,
    x : RealVector.vector,
    y : RealVector.vector,
    z : RealVector.vector,
    colStatus : basis_status vector,
    rowStatus : basis_status vector,
    iterations : int,
    infeasibleRay : RealVector.vector option,
    unboundedRay : RealVector.vector option
  }

  fun solveTrivialLp (opts : options,
                      c : RealVector.vector,
                      m : int, n : int,
                      rL : RealVector.vector, rU : RealVector.vector,
                      cL : RealVector.vector, cU : RealVector.vector) : core_result =
    if n = 0 then
      let
        val badRow = ref ~1
        val badSign = ref 1.0
        fun chkR i =
          if i >= m then ()
          else
            let
              val lo = RealVector.sub (rL, i)
              val hi = RealVector.sub (rU, i)
            in
              if Real.isFinite lo andalso lo > #tolFeas opts then (badRow := i; badSign := 1.0)
              else if Real.isFinite hi andalso hi < ~(#tolFeas opts) then (badRow := i; badSign := ~1.0)
              else chkR (i + 1)
            end
        val () = chkR 0
      in
        if !badRow < 0 then
          {status = Optimal, x = C.zerosVec 0, y = C.zerosVec m, z = C.zerosVec 0,
           colStatus = Vector.fromList [], rowStatus = Vector.tabulate (m, fn _ => Basic),
           iterations = 0, infeasibleRay = NONE, unboundedRay = NONE}
        else
          let
            val rIdx = !badRow
            val sgn = !badSign
            val ray = RealVector.tabulate (m, fn i => if i = rIdx then sgn else 0.0)
          in
            {status = Infeasible, x = C.zerosVec 0, y = C.zerosVec m, z = C.zerosVec 0,
             colStatus = Vector.fromList [], rowStatus = Vector.tabulate (m, fn _ => Basic),
             iterations = 0, infeasibleRay = SOME ray, unboundedRay = NONE}
          end
      end
    else
      (* m = 0: box-constrained LP without rows *)
      let
        val tolOpt = #tolOpt opts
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

  fun buildSimplexData (c : RealVector.vector, a : SparseMat.f64,
                        rL : RealVector.vector, rU : RealVector.vector,
                        cL : RealVector.vector, cU : RealVector.vector) =
    let
      val (m, n) = SparseMat.shape a
      val nTot = n + m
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
    in
      {m = m, n = n, nTot = nTot, colData = colData, rowData = rowData,
       cW = cW, loW = loW, hiW = hiW}
    end

  fun sanitizeNonbasicStatus (lo : real, hi : real, st : basis_status) : basis_status =
    if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then Fixed
    else
      case st of
        AtLower =>
          if Real.isFinite lo then AtLower
          else if Real.isFinite hi then AtUpper
          else FreeSuperbasic
      | AtUpper =>
          if Real.isFinite hi then AtUpper
          else if Real.isFinite lo then AtLower
          else FreeSuperbasic
      | Fixed =>
          if Real.isFinite lo then AtLower
          else if Real.isFinite hi then AtUpper
          else FreeSuperbasic
      | FreeSuperbasic =>
          if not (Real.isFinite lo) andalso not (Real.isFinite hi) then FreeSuperbasic
          else if Real.isFinite lo then AtLower
          else AtUpper
      | Basic =>
          if Real.isFinite lo then AtLower
          else if Real.isFinite hi then AtUpper
          else FreeSuperbasic

  (* Load a warm-start basis if compatible and nonsingular; repair or crash smoothly to -I otherwise. *)
  fun initBasisFromWarm (lim : L.t, m : int, n : int,
                         colData : (int * real) list vector,
                         loW : RealVector.vector, hiW : RealVector.vector,
                         warmOpt : warm_basis option)
      : int array * basis_status array * basis_fac * bool =
    let
      val nTot = n + m
      fun makeFreshSlack () =
        let
          val basis = Array.tabulate (m, fn i => n + i)
          val varSt = Array.tabulate (nTot, fn j =>
            if j >= n then Basic
            else sanitizeNonbasicStatus (RealVector.sub (loW, j), RealVector.sub (hiW, j), AtLower))
        in
          (basis, varSt, makeNegIBasis m, false)
        end
    in
      case warmOpt of
        NONE => makeFreshSlack ()
      | SOME wb =>
          if Vector.length (#colStatus wb) <> n orelse Vector.length (#rowStatus wb) <> m then
            makeFreshSlack ()
          else
            let
              val rawSt = Array.tabulate (nTot, fn j =>
                if j < n then Vector.sub (#colStatus wb, j)
                else Vector.sub (#rowStatus wb, j - n))
              val basics = ref ([] : int list)
              fun collectB j =
                if j >= nTot then ()
                else
                  (if Array.sub (rawSt, j) = Basic then basics := j :: !basics else ();
                   collectB (j + 1))
              val () = collectB 0
              val bList0 = List.rev (!basics)
              val bCnt = List.length bList0
              (* Repair count to exactly m if slightly short or over-full *)
              val bList =
                if bCnt = m then bList0
                else if bCnt > m then
                  let
                    val kept = List.take (bList0, m)
                    val dropped = List.drop (bList0, m)
                    val () = List.app (fn j =>
                      Array.update (rawSt, j,
                        sanitizeNonbasicStatus (RealVector.sub (loW, j), RealVector.sub (hiW, j), AtLower))) dropped
                  in kept end
                else
                  (* Pad missing basis slots with nonbasic slack variables *)
                  let
                    val need = ref (m - bCnt)
                    val extra = ref ([] : int list)
                    fun addSlacks i =
                      if i >= m orelse !need <= 0 then ()
                      else
                        let val sIdx = n + i
                        in
                          if Array.sub (rawSt, sIdx) <> Basic then
                            (Array.update (rawSt, sIdx, Basic);
                             extra := sIdx :: !extra;
                             need := !need - 1)
                          else ();
                          addSlacks (i + 1)
                        end
                    val () = addSlacks 0
                  in bList0 @ List.rev (!extra) end
            in
              if List.length bList <> m then makeFreshSlack ()
              else
                let
                  val basis = Array.fromList bList
                  val varSt = Array.tabulate (nTot, fn j =>
                    if Array.sub (rawSt, j) = Basic then Basic
                    else sanitizeNonbasicStatus (RealVector.sub (loW, j), RealVector.sub (hiW, j), Array.sub (rawSt, j)))
                in
                  case factorBasis (lim, m, colData, basis) of
                    SOME bf => (basis, varSt, bf, true)
                  | NONE => makeFreshSlack ()
                end
            end
    end

  fun solveDualSimplexWarm (opts : options,
                            warmOpt : warm_basis option,
                            c : RealVector.vector, a : SparseMat.f64,
                            rL : RealVector.vector, rU : RealVector.vector,
                            cL : RealVector.vector, cU : RealVector.vector) : core_result =
    let
      val (m, n) = SparseMat.shape a
      val tolOpt = #tolOpt opts
      val maxIters = Int.min (#maxIter opts, #maxIter (#limits opts))
    in
      if n = 0 orelse m = 0 then
        solveTrivialLp (opts, c, m, n, rL, rU, cL, cU)
      else
        let
          val {nTot, colData, rowData, cW, loW, hiW, ...} =
            buildSimplexData (c, a, rL, rU, cL, cU)
          val (basis, varSt, bfInit, usedWarm) =
            initBasisFromWarm (#limits opts, m, n, colData, loW, hiW, warmOpt)
          val bfRef = ref bfInit
          val itersRef = ref 0

          (* Compute reduced costs for current basis & assign dual-feasible nonbasics where possible *)
          val dInit = RealArray.array (nTot, 0.0)
          val initDualFeas =
            let
              val cB = RealVector.tabulate (m, fn i => RealVector.sub (cW, Array.sub (basis, i)))
              val piV =
                if not usedWarm then C.zerosVec m
                else (btran (!bfRef, cB)) handle _ => C.zerosVec m
              fun loop (j, ok) =
                if j >= nTot then ok
                else
                  case Array.sub (varSt, j) of
                    Basic => (RealArray.update (dInit, j, 0.0); loop (j + 1, ok))
                  | _ =>
                      let
                        val cj = RealVector.sub (cW, j)
                        val dotM =
                          if not usedWarm then 0.0
                          else List.foldl (fn ((r, aij), acc) => acc + aij * RealVector.sub (piV, r))
                                 0.0 (Vector.sub (colData, j))
                        val dj = cj - dotM
                        val () = RealArray.update (dInit, j, dj)
                        val lo = RealVector.sub (loW, j)
                        val hi = RealVector.sub (hiW, j)
                      in
                        if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then
                          (Array.update (varSt, j, Fixed); loop (j + 1, ok))
                        else if dj > tolOpt then
                          if Real.isFinite lo then (Array.update (varSt, j, AtLower); loop (j + 1, ok))
                          else loop (j + 1, false)
                        else if dj < ~tolOpt then
                          if Real.isFinite hi then (Array.update (varSt, j, AtUpper); loop (j + 1, ok))
                          else loop (j + 1, false)
                        else
                          let
                            val cur = Array.sub (varSt, j)
                            val st =
                              case cur of
                                AtLower => if Real.isFinite lo then AtLower else if Real.isFinite hi then AtUpper else FreeSuperbasic
                              | AtUpper => if Real.isFinite hi then AtUpper else if Real.isFinite lo then AtLower else FreeSuperbasic
                              | _ => if Real.isFinite lo then AtLower else if Real.isFinite hi then AtUpper else FreeSuperbasic
                          in
                            Array.update (varSt, j, st);
                            loop (j + 1, ok)
                          end
                      end
            in
              loop (0, true)
            end

          (* Koberstein Dual Phase I if current basis is not dual feasible *)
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
                (* Assign nonbasics dual-feasibly on bounded [loP1, hiP1] using current reduced costs dInit *)
                val () =
                  let
                    fun setJ j =
                      if j >= nTot then ()
                      else
                        (case Array.sub (varSt, j) of
                           Basic => ()
                         | _ =>
                             let
                               val dj = RealArray.sub (dInit, j)
                               val l1 = RealVector.sub (loP1, j)
                               val u1 = RealVector.sub (hiP1, j)
                             in
                               if Real.abs (u1 - l1) <= 1.0e~12 then Array.update (varSt, j, Fixed)
                               else if dj >= 0.0 then Array.update (varSt, j, AtLower)
                               else Array.update (varSt, j, AtUpper)
                             end;
                         setJ (j + 1))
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
                        let
                          val ray = RealVector.tabulate (n, fn j => RealArray.sub (wP1, j))
                        in
                          SOME (DseOptimal, SOME ray)
                        end
                      else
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
                val (stFinal, infRayOpt) =
                  case fOut of
                    DseOptimal => (Unbounded, NONE)
                  | DseDualUnbounded fRay => (Infeasible, SOME fRay)
                  | _ => (InfeasibleOrUnbounded, NONE)
              in
                {status = stFinal, x = C.zerosVec n, y = C.zerosVec m, z = C.zerosVec n,
                 colStatus = Vector.tabulate (n, fn j => Array.sub (varSt, j)),
                 rowStatus = Vector.tabulate (m, fn i => Array.sub (varSt, n + i)),
                 iterations = !itersRef,
                 infeasibleRay = infRayOpt,
                 unboundedRay = if stFinal = Unbounded then SOME ray else NONE}
              end
          | SOME (DseOptimal, NONE) =>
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

  fun solveDualSimplex (opts : options,
                        c : RealVector.vector, a : SparseMat.f64,
                        rL : RealVector.vector, rU : RealVector.vector,
                        cL : RealVector.vector, cU : RealVector.vector) : core_result =
    solveDualSimplexWarm (opts, NONE, c, a, rL, rU, cL, cU)

  (* ================================================================
     2b. Glop Primal Revised Simplex Engine
         (Elastic/Composite Phase-I Bound-Violation Minimization,
          Goldfarb-Reid Steepest-Edge Pricing, Harris Two-Pass + Bound
          Flipping, Outward Bound Shifting & Bland Anti-Cycling,
          Adaptive SparseLu + Eta Updates)
     ================================================================ *)

  datatype pse_outcome =
      PseOptimal
    | PseInfeasible of RealVector.vector
    | PseUnbounded of RealVector.vector
    | PseMaxIter
    | PseSingular

  fun solvePrimalSimplexWarm (opts : options,
                              warmOpt : warm_basis option,
                              c : RealVector.vector, a : SparseMat.f64,
                              rL : RealVector.vector, rU : RealVector.vector,
                              cL : RealVector.vector, cU : RealVector.vector) : core_result =
    let
      val (m, n) = SparseMat.shape a
      val tolFeas = #tolFeas opts
      val tolOpt = #tolOpt opts
      val pivTol = 1.0e~9
      val maxIters = Int.min (#maxIter opts, #maxIter (#limits opts))
    in
      if n = 0 orelse m = 0 then
        solveTrivialLp (opts, c, m, n, rL, rU, cL, cU)
      else
        let
          val {nTot, colData, rowData, cW, loW, hiW, ...} =
            buildSimplexData (c, a, rL, rU, cL, cU)
          val (basis, varSt, bfInit, _) =
            initBasisFromWarm (#limits opts, m, n, colData, loW, hiW, warmOpt)
          val bfRef = ref bfInit
          val itersRef = ref 0

          val wVal = RealArray.array (nTot, 0.0)
          val piArr = RealArray.array (m, 0.0)
          val dArr = RealArray.array (nTot, 0.0)
          val pseGamma = RealArray.array (nTot, 1.0)
          val loEff = C.vecToArr loW
          val hiEff = C.vecToArr hiW

          fun isFixedVar (j : int) : bool =
            let
              val lo = RealVector.sub (loW, j)
              val hi = RealVector.sub (hiW, j)
            in
              Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12
            end

          fun nonbasicValEff (j : int) : real =
            case Array.sub (varSt, j) of
              AtLower => RealArray.sub (loEff, j)
            | AtUpper => RealArray.sub (hiEff, j)
            | Fixed => RealArray.sub (loEff, j)
            | FreeSuperbasic => 0.0
            | Basic => RealArray.sub (wVal, j)

          fun recomputePrimal () : bool =
            let
              val rhs = RealArray.array (m, 0.0)
              fun setNb j =
                if j >= nTot then ()
                else
                  (case Array.sub (varSt, j) of
                     Basic => ()
                   | _ =>
                       let val v = nonbasicValEff j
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
            in
              storeB 0;
              true
            end
            handle _ => false

          fun computePhase1Sum () : real =
            let
              fun go (i, acc) =
                if i >= m then acc
                else
                  let
                    val bj = Array.sub (basis, i)
                    val w = RealArray.sub (wVal, bj)
                    val lo = RealArray.sub (loEff, bj)
                    val hi = RealArray.sub (hiEff, bj)
                    val vLo = if Real.isFinite lo andalso lo - w > tolFeas then lo - w else 0.0
                    val vHi = if Real.isFinite hi andalso w - hi > tolFeas then w - hi else 0.0
                  in
                    go (i + 1, acc + vLo + vHi)
                  end
            in
              go (0, 0.0)
            end

          fun recomputePhase1Dual () : bool =
            let
              val c1B = RealVector.tabulate (m, fn i =>
                let
                  val bj = Array.sub (basis, i)
                  val w = RealArray.sub (wVal, bj)
                  val lo = RealArray.sub (loEff, bj)
                  val hi = RealArray.sub (hiEff, bj)
                in
                  if Real.isFinite lo andalso w < lo - tolFeas then ~1.0
                  else if Real.isFinite hi andalso w > hi + tolFeas then 1.0
                  else 0.0
                end)
              val piV = btran (!bfRef, c1B)
              fun storePi i =
                if i >= m then ()
                else (RealArray.update (piArr, i, RealVector.sub (piV, i)); storePi (i + 1))
              val () = storePi 0
              fun zeroD j =
                if j >= nTot then ()
                else (RealArray.update (dArr, j, 0.0); zeroD (j + 1))
              val () = zeroD 0
              fun accumRow r =
                if r >= m then ()
                else
                  let val pr = RealVector.sub (piV, r)
                  in
                    if Real.abs pr > 1.0e~15 then
                      List.app (fn (j, aij) =>
                        case Array.sub (varSt, j) of
                          Basic => ()
                        | _ => RealArray.update (dArr, j, RealArray.sub (dArr, j) - pr * aij))
                        (Vector.sub (rowData, r))
                    else ();
                    accumRow (r + 1)
                  end
            in
              accumRow 0;
              true
            end
            handle _ => false

          fun recomputePhase2Dual () : bool =
            let
              val cB = RealVector.tabulate (m, fn i => RealVector.sub (cW, Array.sub (basis, i)))
              val piV = btran (!bfRef, cB)
              fun storePi i =
                if i >= m then ()
                else (RealArray.update (piArr, i, RealVector.sub (piV, i)); storePi (i + 1))
              val () = storePi 0
              fun compD j =
                if j >= nTot then ()
                else
                  (case Array.sub (varSt, j) of
                     Basic => RealArray.update (dArr, j, 0.0)
                   | _ =>
                       let
                         val cj = RealVector.sub (cW, j)
                         val dotM = List.foldl (fn ((r, aij), acc) =>
                           acc + aij * RealArray.sub (piArr, r)) 0.0 (Vector.sub (colData, j))
                       in
                         RealArray.update (dArr, j, cj - dotM)
                       end;
                   compD (j + 1))
            in
              compD 0;
              true
            end
            handle _ => false

          fun refactorNow (isPhase1 : bool) : bool =
            case factorBasis (#limits opts, m, colData, basis) of
              NONE => false
            | SOME bf =>
                (bfRef := bf;
                 recomputePrimal () andalso
                 (if isPhase1 then recomputePhase1Dual () else recomputePhase2Dual ()))

          fun resetExactBounds () : unit =
            let
              fun loop j =
                if j >= nTot then ()
                else
                  (RealArray.update (loEff, j, RealVector.sub (loW, j));
                   RealArray.update (hiEff, j, RealVector.sub (hiW, j));
                   loop (j + 1))
            in loop 0 end

          (* Steepest-edge or Bland pricing for entering nonbasic column q *)
          fun selectEntering (useBland : bool) : int * real =
            if useBland then
              let
                fun scan j =
                  if j >= nTot then (~1, 1.0)
                  else
                    let val dj = RealArray.sub (dArr, j)
                    in
                      case Array.sub (varSt, j) of
                        AtLower => if dj < ~tolOpt then (j, 1.0) else scan (j + 1)
                      | AtUpper => if dj > tolOpt then (j, ~1.0) else scan (j + 1)
                      | FreeSuperbasic =>
                          if dj < ~tolOpt then (j, 1.0)
                          else if dj > tolOpt then (j, ~1.0)
                          else scan (j + 1)
                      | _ => scan (j + 1)
                    end
              in scan 0 end
            else
              let
                fun scan (j, bestQ, bestDir, bestScore) =
                  if j >= nTot then (bestQ, bestDir)
                  else
                    let
                      val dj = RealArray.sub (dArr, j)
                      val g = Real.max (1.0, RealArray.sub (pseGamma, j))
                    in
                      case Array.sub (varSt, j) of
                        AtLower =>
                          if dj < ~tolOpt then
                            let val sc = (dj * dj) / g
                            in
                              if sc > bestScore then scan (j + 1, j, 1.0, sc)
                              else scan (j + 1, bestQ, bestDir, bestScore)
                            end
                          else scan (j + 1, bestQ, bestDir, bestScore)
                      | AtUpper =>
                          if dj > tolOpt then
                            let val sc = (dj * dj) / g
                            in
                              if sc > bestScore then scan (j + 1, j, ~1.0, sc)
                              else scan (j + 1, bestQ, bestDir, bestScore)
                            end
                          else scan (j + 1, bestQ, bestDir, bestScore)
                      | FreeSuperbasic =>
                          if Real.abs dj > tolOpt then
                            let
                              val sc = (dj * dj) / g
                              val dir = if dj < 0.0 then 1.0 else ~1.0
                            in
                              if sc > bestScore then scan (j + 1, j, dir, sc)
                              else scan (j + 1, bestQ, bestDir, bestScore)
                            end
                          else scan (j + 1, bestQ, bestDir, bestScore)
                      | _ => scan (j + 1, bestQ, bestDir, bestScore)
                    end
              in scan (0, ~1, 1.0, ~1.0) end

          (* Shared pivot execution (BTRAN rho, sparse pivot row, Goldfarb-Reid PSE update,
             primal update, optional Phase-II dual update, basis & eta update) *)
          fun executePivot (isPhase1 : bool, q : int, dirQ : real, p : int, leaveToLower : bool,
                            theta : real, aq : RealVector.vector) : bool * bool =
            let
              val pivVal = RealVector.sub (aq, p)
              val ep = RealVector.tabulate (m, fn i => if i = p then 1.0 else 0.0)
              val rho = btran (!bfRef, ep)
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
              val alphaQ = RealArray.sub (alphaArr, q)
            in
              if Real.abs pivVal < 1.0e~11 orelse
                 (Real.abs (pivVal - alphaQ) > 1.0e~4 * (1.0 + Real.abs alphaQ) andalso #etaCount (!bfRef) > 0) then
                if #etaCount (!bfRef) > 0 then
                  (refactorNow isPhase1, true)
                else
                  (false, false)
              else
                let
                  val leaveVar = Array.sub (basis, p)
                  val leaveBound =
                    if leaveToLower then RealArray.sub (loEff, leaveVar)
                    else RealArray.sub (hiEff, leaveVar)
                  val deltaQ = dirQ * theta
                  val wQOld = nonbasicValEff q
                  fun updPrimal i =
                    if i >= m then ()
                    else if i = p then updPrimal (i + 1)
                    else
                      let val bi = Array.sub (basis, i)
                      in
                        RealArray.update (wVal, bi, RealArray.sub (wVal, bi) - RealVector.sub (aq, i) * deltaQ);
                        updPrimal (i + 1)
                      end
                  val () = updPrimal 0
                  val () = RealArray.update (wVal, leaveVar, leaveBound)
                  val () = RealArray.update (wVal, q, wQOld + deltaQ)

                  (* Exact Goldfarb-Reid Primal Steepest-Edge update before pushEta *)
                  val gammaQ = 1.0 + C.dot (aq, aq)
                  val vBtran = btran (!bfRef, aq)
                  val () = List.app (fn j =>
                    if j = q then ()
                    else
                      case Array.sub (varSt, j) of
                        Basic => ()
                      | _ =>
                          let
                            val aj = RealArray.sub (alphaArr, j)
                            val r = aj / pivVal
                            val betaJ = List.foldl (fn ((row, aij), acc) =>
                              acc + aij * RealVector.sub (vBtran, row)) 0.0 (Vector.sub (colData, j))
                            val gNew = RealArray.sub (pseGamma, j) - 2.0 * r * betaJ + r * r * gammaQ
                          in
                            RealArray.update (pseGamma, j, C.clamp (1.0, 1.0e14, gNew))
                          end) (!touched)
                  val () = RealArray.update (pseGamma, leaveVar, C.clamp (1.0, 1.0e14, gammaQ / (pivVal * pivVal)))
                  val () = RealArray.update (pseGamma, q, 1.0)

                  (* Dual update for Phase-II (Phase-I recomputes exact duals after basis update) *)
                  val () =
                    if not isPhase1 then
                      let
                        val lam = RealArray.sub (dArr, q) / pivVal
                        fun updPi i =
                          if i >= m then ()
                          else
                            (RealArray.update (piArr, i, RealArray.sub (piArr, i) + lam * RealVector.sub (rho, i));
                             updPi (i + 1))
                        val () = updPi 0
                        val () = List.app (fn j =>
                          if j = q then ()
                          else
                            case Array.sub (varSt, j) of
                              Basic => ()
                            | _ =>
                                RealArray.update (dArr, j,
                                  RealArray.sub (dArr, j) - lam * RealArray.sub (alphaArr, j))) (!touched)
                        val () = RealArray.update (dArr, leaveVar, ~lam)
                        val () = RealArray.update (dArr, q, 0.0)
                      in () end
                    else ()

                  (* Update basis and variable status *)
                  val () = Array.update (basis, p, q)
                  val () = Array.update (varSt, q, Basic)
                  val leaveSt =
                    if isFixedVar leaveVar then Fixed
                    else if leaveToLower then AtLower
                    else AtUpper
                  val () = Array.update (varSt, leaveVar, leaveSt)

                  val () = bfRef := pushEta (!bfRef, p, aq)
                  val () = itersRef := !itersRef + 1

                  val ok =
                    if shouldRefactor (opts, !bfRef) then refactorNow isPhase1
                    else if isPhase1 then recomputePhase1Dual ()
                    else true
                in
                  (ok, false)
                end
            end

          (* ---- Elastic Phase-I Loop (Sum of Bound Violations) ---- *)
          fun runPhase1 () : pse_outcome =
            let
              val degCount = ref 0
              fun loop () : pse_outcome =
                if !itersRef >= maxIters then PseMaxIter
                else
                  let
                    val phi = computePhase1Sum ()
                  in
                    if phi <= tolFeas then
                      if #etaCount (!bfRef) > 0 then
                        if refactorNow true then
                          if computePhase1Sum () <= tolFeas then PseOptimal else loop ()
                        else PseSingular
                      else PseOptimal
                    else
                      let
                        val useBland = (!degCount >= 40)
                        val (q, dirQ) = selectEntering useBland
                      in
                        if q < 0 then
                          if #etaCount (!bfRef) > 0 then
                            if refactorNow true then loop () else PseSingular
                          else if computePhase1Sum () <= tolFeas then PseOptimal
                          else PseInfeasible (RealArray.vector piArr)
                        else
                          let
                            val colQ = RealArray.array (m, 0.0)
                            val () = List.app (fn (r, v) => RealArray.update (colQ, r, v)) (Vector.sub (colData, q))
                            val aq = ftran (!bfRef, RealArray.vector colQ)
                            val wQ = nonbasicValEff q
                            val loQ = RealArray.sub (loEff, q)
                            val hiQ = RealArray.sub (hiEff, q)
                            val thetaFlip =
                              if dirQ > 0.0 then
                                if Real.isFinite hiQ then Real.max (0.0, hiQ - wQ) else C.inf
                              else
                                if Real.isFinite loQ then Real.max (0.0, wQ - loQ) else C.inf

                            (* Collect hard-blocking rows (feasible vars + far bounds of infeasible vars)
                               and soft breakpoints (infeasible vars moving toward feasibility) *)
                            val hardCands = ref ([] : (int * real * real * real * bool) list) (* (i, exactR, harrisR, aBar, toLo) *)
                            val softBreaks = ref ([] : (int * real * real * bool) list)       (* (i, thetaI, absABar, toLo) *)
                            val thetaHardHarris = ref thetaFlip
                            val thetaHardExact = ref thetaFlip
                            fun scanRow i =
                              if i >= m then ()
                              else
                                let
                                  val aBar = dirQ * RealVector.sub (aq, i)
                                  val bj = Array.sub (basis, i)
                                  val w = RealArray.sub (wVal, bj)
                                  val lo = RealArray.sub (loEff, bj)
                                  val hi = RealArray.sub (hiEff, bj)
                                  val below = Real.isFinite lo andalso w < lo - tolFeas
                                  val above = Real.isFinite hi andalso w > hi + tolFeas
                                in
                                  if Real.abs aBar <= pivTol then ()
                                  else if below then
                                    if aBar < ~pivTol then
                                      (* Moving UP toward lo, then possibly hitting hi *)
                                      let
                                        val absA = ~aBar
                                        val tLo = (lo - w) / absA
                                      in
                                        softBreaks := (i, tLo, absA, true) :: !softBreaks;
                                        if Real.isFinite hi then
                                          let
                                            val tHi = Real.max (0.0, (hi - w) / absA)
                                            val tHiH = Real.max (0.0, (hi - w + tolFeas) / absA)
                                          in
                                            if tHiH < !thetaHardHarris then thetaHardHarris := tHiH else ();
                                            if tHi < !thetaHardExact then thetaHardExact := tHi else ();
                                            hardCands := (i, tHi, tHiH, aBar, false) :: !hardCands
                                          end
                                        else ()
                                      end
                                    else ()
                                  else if above then
                                    if aBar > pivTol then
                                      (* Moving DOWN toward hi, then possibly hitting lo *)
                                      let
                                        val tHi = (w - hi) / aBar
                                      in
                                        softBreaks := (i, tHi, aBar, false) :: !softBreaks;
                                        if Real.isFinite lo then
                                          let
                                            val tLo = Real.max (0.0, (w - lo) / aBar)
                                            val tLoH = Real.max (0.0, (w - lo + tolFeas) / aBar)
                                          in
                                            if tLoH < !thetaHardHarris then thetaHardHarris := tLoH else ();
                                            if tLo < !thetaHardExact then thetaHardExact := tLo else ();
                                            hardCands := (i, tLo, tLoH, aBar, true) :: !hardCands
                                          end
                                        else ()
                                      end
                                    else ()
                                  else
                                    (* Currently feasible basic variable: hard blocking *)
                                    if aBar > pivTol andalso Real.isFinite lo then
                                      let
                                        val rEx = Real.max (0.0, (w - lo) / aBar)
                                        val rH = Real.max (0.0, (w - lo + tolFeas) / aBar)
                                      in
                                        if rH < !thetaHardHarris then thetaHardHarris := rH else ();
                                        if rEx < !thetaHardExact then thetaHardExact := rEx else ();
                                        hardCands := (i, rEx, rH, aBar, true) :: !hardCands
                                      end
                                    else if aBar < ~pivTol andalso Real.isFinite hi then
                                      let
                                        val absA = ~aBar
                                        val rEx = Real.max (0.0, (hi - w) / absA)
                                        val rH = Real.max (0.0, (hi - w + tolFeas) / absA)
                                      in
                                        if rH < !thetaHardHarris then thetaHardHarris := rH else ();
                                        if rEx < !thetaHardExact then thetaHardExact := rEx else ();
                                        hardCands := (i, rEx, rH, aBar, false) :: !hardCands
                                      end
                                    else ();
                                  scanRow (i + 1)
                                end
                            val () = scanRow 0

                            (* Walk sorted soft breakpoints up to thetaHardHarris while slope < 0 *)
                            val g0 = dirQ * RealArray.sub (dArr, q)
                            val eligSoft =
                              ListSort.sort (fn ((_, t1, _, _), (_, t2, _, _)) => Real.compare (t1, t2))
                                (List.filter (fn (_, t, _, _) => t <= !thetaHardHarris + 1.0e~12) (!softBreaks))
                            fun walkSoft ([], _) = NONE
                              | walkSoft ((i, t, jump, toLo) :: rest, g) =
                                  let val gNext = g + jump
                                  in
                                    if gNext >= ~1.0e~11 then SOME (i, t, toLo)
                                    else walkSoft (rest, gNext)
                                  end
                            val softChoice = if useBland then NONE else walkSoft (eligSoft, g0)
                          in
                            case softChoice of
                              SOME (p, theta, toLo) =>
                                let
                                  val () = if theta <= 1.0e~12 then degCount := !degCount + 1 else degCount := 0
                                  val (ok, _) = executePivot (true, q, dirQ, p, toLo, theta, aq)
                                in
                                  if ok then loop () else PseSingular
                                end
                            | NONE =>
                                if not (Real.isFinite (!thetaHardHarris)) then
                                  (* Numerical drift: refactorize if possible *)
                                  if #etaCount (!bfRef) > 0 then
                                    if refactorNow true then loop () else PseSingular
                                  else
                                    (* Fallback to last soft breakpoint if any *)
                                    (case List.rev (ListSort.sort (fn ((_, t1, _, _), (_, t2, _, _)) => Real.compare (t1, t2)) (!softBreaks)) of
                                       (p, theta, _, toLo) :: _ =>
                                         let val (ok, _) = executePivot (true, q, dirQ, p, toLo, theta, aq)
                                         in if ok then loop () else PseSingular end
                                     | [] => PseSingular)
                                else if Real.isFinite thetaFlip andalso thetaFlip <= !thetaHardHarris + 1.0e~12 andalso
                                        (not useBland orelse thetaFlip <= !thetaHardExact + 1.0e~12) then
                                  (* Bound flip q in Phase-I *)
                                  let
                                    val deltaQ = dirQ * thetaFlip
                                    fun updB i =
                                      if i >= m then ()
                                      else
                                        let val bi = Array.sub (basis, i)
                                        in
                                          RealArray.update (wVal, bi, RealArray.sub (wVal, bi) - RealVector.sub (aq, i) * deltaQ);
                                          updB (i + 1)
                                        end
                                    val () = updB 0
                                    val () =
                                      if dirQ > 0.0 then
                                        (RealArray.update (wVal, q, hiQ); Array.update (varSt, q, AtUpper))
                                      else
                                        (RealArray.update (wVal, q, loQ); Array.update (varSt, q, AtLower))
                                    val () = itersRef := !itersRef + 1
                                    val () = if thetaFlip <= 1.0e~12 then degCount := !degCount + 1 else degCount := 0
                                  in
                                    if recomputePhase1Dual () then loop () else PseSingular
                                  end
                                else
                                  (* Pick hard-blocking row via Bland or Harris Pass 2 *)
                                  let
                                    val (p, theta, toLo) =
                                      if useBland then
                                        let
                                          val minR = !thetaHardExact
                                          val chosen = List.foldl (fn ((i, rEx, _, _, tL), best) =>
                                            if rEx <= minR + 1.0e~11 then
                                              case best of
                                                NONE => SOME (i, rEx, tL)
                                              | SOME (bi, br, bt) =>
                                                  if Array.sub (basis, i) < Array.sub (basis, bi) then SOME (i, rEx, tL)
                                                  else SOME (bi, br, bt)
                                            else best) NONE (!hardCands)
                                        in
                                          case chosen of
                                            SOME res => res
                                          | NONE => (~1, 0.0, true)
                                        end
                                      else
                                        let
                                          val win = !thetaHardHarris
                                          val chosen = List.foldl (fn ((i, rEx, _, aB, tL), (bp, bt, bAbs, bLo)) =>
                                            if rEx <= win + 1.0e~12 then
                                              if Real.abs aB > bAbs then (i, rEx, Real.abs aB, tL)
                                              else (bp, bt, bAbs, bLo)
                                            else (bp, bt, bAbs, bLo)) (~1, 0.0, ~1.0, true) (!hardCands)
                                        in
                                          if #1 chosen >= 0 then (#1 chosen, #2 chosen, #4 chosen)
                                          else
                                            case !hardCands of
                                              (i0, r0, _, _, tL0) :: _ => (i0, r0, tL0)
                                            | [] => (~1, 0.0, true)
                                        end
                                  in
                                    if p < 0 then PseSingular
                                    else
                                      let
                                        val () = if theta <= 1.0e~12 then degCount := !degCount + 1 else degCount := 0
                                        val (ok, _) = executePivot (true, q, dirQ, p, toLo, theta, aq)
                                      in
                                        if ok then loop () else PseSingular
                                      end
                                  end
                          end
                      end
                  end
            in
              if recomputePhase1Dual () then loop () else PseSingular
            end

          (* ---- Phase-II Loop (Primal Feasibility Preserved, Minimize c^T w) ---- *)
          fun runPhase2 (allowShift : bool) : pse_outcome =
            let
              val degCount = ref 0
              val shifted = ref false

              fun applyBasicBoundShift () : unit =
                if !shifted then ()
                else
                  let
                    val () = shifted := true
                    fun loop i =
                      if i >= m then ()
                      else
                        let
                          val bj = Array.sub (basis, i)
                        in
                          if not (isFixedVar bj) then
                            let
                              val epsJ = 1.0e~7 * (1.0 + Real.fromInt ((bj * 41 + 17) mod 97) / 97.0)
                              val w = RealArray.sub (wVal, bj)
                              val lo = RealArray.sub (loEff, bj)
                              val hi = RealArray.sub (hiEff, bj)
                            in
                              if Real.isFinite lo andalso w - lo < 1.0e~5 then
                                RealArray.update (loEff, bj, lo - epsJ)
                              else ();
                              if Real.isFinite hi andalso hi - w < 1.0e~5 then
                                RealArray.update (hiEff, bj, hi + epsJ)
                              else ()
                            end
                          else ();
                          loop (i + 1)
                        end
                  in
                    loop 0
                  end

              fun loop () : pse_outcome =
                if !itersRef >= maxIters then PseMaxIter
                else
                  let
                    val useBland = (not allowShift) andalso (!degCount >= 35)
                    val (q, dirQ) = selectEntering useBland
                  in
                    if q < 0 then
                      if !shifted then
                        (shifted := false;
                         resetExactBounds ();
                         if refactorNow false then
                           if computePhase1Sum () > tolFeas then
                             (* Tiny unshift violation: clean up via Phase-I + exact Phase-II *)
                             (case runPhase1 () of
                                PseOptimal =>
                                  if recomputePhase2Dual () then runPhase2 false else PseSingular
                              | other => other)
                           else
                             let val (q2, _) = selectEntering false
                             in if q2 < 0 then PseOptimal else runPhase2 false end
                         else PseSingular)
                      else if #etaCount (!bfRef) > 0 then
                        if refactorNow false then
                          let val (q2, _) = selectEntering false
                          in if q2 < 0 then PseOptimal else loop () end
                        else PseSingular
                      else PseOptimal
                    else
                      let
                        val colQ = RealArray.array (m, 0.0)
                        val () = List.app (fn (r, v) => RealArray.update (colQ, r, v)) (Vector.sub (colData, q))
                        val aq = ftran (!bfRef, RealArray.vector colQ)
                        val wQ = nonbasicValEff q
                        val loQ = RealArray.sub (loEff, q)
                        val hiQ = RealArray.sub (hiEff, q)
                        val thetaFlip =
                          if dirQ > 0.0 then
                            if Real.isFinite hiQ then Real.max (0.0, hiQ - wQ) else C.inf
                          else
                            if Real.isFinite loQ then Real.max (0.0, wQ - loQ) else C.inf

                        (* Harris Pass 1 *)
                        val cands = ref ([] : (int * real * real * real * bool) list)
                        val thetaMaxH = ref thetaFlip
                        val thetaMaxEx = ref thetaFlip
                        fun scanRow i =
                          if i >= m then ()
                          else
                            let
                              val aBar = dirQ * RealVector.sub (aq, i)
                              val bj = Array.sub (basis, i)
                              val w = RealArray.sub (wVal, bj)
                              val lo = RealArray.sub (loEff, bj)
                              val hi = RealArray.sub (hiEff, bj)
                            in
                              if aBar > pivTol andalso Real.isFinite lo then
                                let
                                  val rEx = Real.max (0.0, (w - lo) / aBar)
                                  val rH = Real.max (0.0, (w - lo + tolFeas) / aBar)
                                in
                                  if rH < !thetaMaxH then thetaMaxH := rH else ();
                                  if rEx < !thetaMaxEx then thetaMaxEx := rEx else ();
                                  cands := (i, rEx, rH, aBar, true) :: !cands
                                end
                              else if aBar < ~pivTol andalso Real.isFinite hi then
                                let
                                  val absA = ~aBar
                                  val rEx = Real.max (0.0, (hi - w) / absA)
                                  val rH = Real.max (0.0, (hi - w + tolFeas) / absA)
                                in
                                  if rH < !thetaMaxH then thetaMaxH := rH else ();
                                  if rEx < !thetaMaxEx then thetaMaxEx := rEx else ();
                                  cands := (i, rEx, rH, aBar, false) :: !cands
                                end
                              else ();
                              scanRow (i + 1)
                            end
                        val () = scanRow 0
                      in
                        if not (Real.isFinite (!thetaMaxH)) then
                          if #etaCount (!bfRef) > 0 then
                            if refactorNow false then loop () else PseSingular
                          else
                            (* Proven Primal Unbounded! Construct exact recession ray d in R^n *)
                            let
                              val rayA = RealArray.array (n, 0.0)
                              val () = if q < n then RealArray.update (rayA, q, dirQ) else ()
                              fun setB i =
                                if i >= m then ()
                                else
                                  let val bj = Array.sub (basis, i)
                                  in
                                    if bj < n then RealArray.update (rayA, bj, ~(dirQ * RealVector.sub (aq, i)))
                                    else ();
                                    setB (i + 1)
                                  end
                              val () = setB 0
                            in
                              PseUnbounded (RealArray.vector rayA)
                            end
                        else if Real.isFinite thetaFlip andalso thetaFlip <= !thetaMaxH + 1.0e~12 andalso
                                (not useBland orelse thetaFlip <= !thetaMaxEx + 1.0e~12) then
                          (* Primal Bound Flip: zero basis change! *)
                          let
                            val deltaQ = dirQ * thetaFlip
                            fun updB i =
                              if i >= m then ()
                              else
                                let val bi = Array.sub (basis, i)
                                in
                                  RealArray.update (wVal, bi, RealArray.sub (wVal, bi) - RealVector.sub (aq, i) * deltaQ);
                                  updB (i + 1)
                                end
                            val () = updB 0
                            val () =
                              if dirQ > 0.0 then
                                (RealArray.update (wVal, q, hiQ); Array.update (varSt, q, AtUpper))
                              else
                                (RealArray.update (wVal, q, loQ); Array.update (varSt, q, AtLower))
                            val () = itersRef := !itersRef + 1
                            val () = if thetaFlip <= 1.0e~12 then degCount := !degCount + 1 else degCount := 0
                          in
                            loop ()
                          end
                        else
                          (* Harris Pass 2 (or Bland smallest leaving var index) *)
                          let
                            val (p, theta, toLo) =
                              if useBland then
                                let
                                  val minR = !thetaMaxEx
                                  val chosen = List.foldl (fn ((i, rEx, _, _, tL), best) =>
                                    if rEx <= minR + 1.0e~11 then
                                      case best of
                                        NONE => SOME (i, rEx, tL)
                                      | SOME (bi, br, bt) =>
                                          if Array.sub (basis, i) < Array.sub (basis, bi) then SOME (i, rEx, tL)
                                          else SOME (bi, br, bt)
                                    else best) NONE (!cands)
                                in
                                  case chosen of
                                    SOME res => res
                                  | NONE => (~1, 0.0, true)
                                end
                              else
                                let
                                  val win = !thetaMaxH
                                  val chosen = List.foldl (fn ((i, rEx, _, aB, tL), (bp, bt, bAbs, bLo)) =>
                                    if rEx <= win + 1.0e~12 then
                                      if Real.abs aB > bAbs then (i, rEx, Real.abs aB, tL)
                                      else (bp, bt, bAbs, bLo)
                                    else (bp, bt, bAbs, bLo)) (~1, 0.0, ~1.0, true) (!cands)
                                in
                                  if #1 chosen >= 0 then (#1 chosen, #2 chosen, #4 chosen)
                                  else
                                    case !cands of
                                      (i0, r0, _, _, tL0) :: _ => (i0, r0, tL0)
                                    | [] => (~1, 0.0, true)
                                end
                          in
                            if p < 0 then PseSingular
                            else
                              let
                                val () =
                                  if theta <= 1.0e~12 then
                                    (degCount := !degCount + 1;
                                     if allowShift andalso !degCount >= 30 andalso not (!shifted) then
                                       applyBasicBoundShift ()
                                     else ())
                                  else degCount := 0
                                val (ok, _) = executePivot (false, q, dirQ, p, toLo, theta, aq)
                              in
                                if ok then loop () else PseSingular
                              end
                          end
                      end
                  end
            in
              if recomputePhase2Dual () then loop () else PseSingular
            end

          val initOk = recomputePrimal ()
          val outcome =
            if not initOk then PseSingular
            else
              let
                val p1Out =
                  if computePhase1Sum () <= tolFeas then PseOptimal
                  else runPhase1 ()
              in
                case p1Out of
                  PseOptimal => runPhase2 true
                | other => other
              end

          val xOut = RealVector.tabulate (n, fn j => RealArray.sub (wVal, j))
          val yOut = RealArray.vector piArr
          val zOut = RealVector.tabulate (n, fn j => RealArray.sub (dArr, j))
          val cSt = Vector.tabulate (n, fn j => Array.sub (varSt, j))
          val rSt = Vector.tabulate (m, fn i => Array.sub (varSt, n + i))
        in
          case outcome of
            PseOptimal =>
              {status = Optimal, x = xOut, y = yOut, z = zOut,
               colStatus = cSt, rowStatus = rSt, iterations = !itersRef,
               infeasibleRay = NONE, unboundedRay = NONE}
          | PseInfeasible ray =>
              {status = Infeasible, x = C.zerosVec n, y = C.zerosVec m, z = C.zerosVec n,
               colStatus = cSt, rowStatus = rSt, iterations = !itersRef,
               infeasibleRay = SOME ray, unboundedRay = NONE}
          | PseUnbounded ray =>
              {status = Unbounded, x = xOut, y = yOut, z = zOut,
               colStatus = cSt, rowStatus = rSt, iterations = !itersRef,
               infeasibleRay = NONE, unboundedRay = SOME ray}
          | PseMaxIter =>
              {status = MaxIter, x = xOut, y = yOut, z = zOut,
               colStatus = cSt, rowStatus = rSt, iterations = !itersRef,
               infeasibleRay = NONE, unboundedRay = NONE}
          | PseSingular =>
              {status = Stalled, x = xOut, y = yOut, z = zOut,
               colStatus = cSt, rowStatus = rSt, iterations = !itersRef,
               infeasibleRay = NONE, unboundedRay = NONE}
        end
    end

  fun solvePrimalSimplex (opts : options,
                          c : RealVector.vector, a : SparseMat.f64,
                          rL : RealVector.vector, rU : RealVector.vector,
                          cL : RealVector.vector, cU : RealVector.vector) : core_result =
    solvePrimalSimplexWarm (opts, NONE, c, a, rL, rU, cL, cU)

  (* ================================================================
     2c. Glop Column-Generation Working-Set Sifting (`n >> m`)
     ================================================================ *)

  fun solveSifting (opts : options,
                    c : RealVector.vector, a : SparseMat.f64,
                    rL : RealVector.vector, rU : RealVector.vector,
                    cL : RealVector.vector, cU : RealVector.vector) : core_result =
    let
      val (m, n) = SparseMat.shape a
      val tolOpt = #tolOpt opts
      val maxIters = Int.min (#maxIter opts, #maxIter (#limits opts))
      val initWorkSize = Int.min (n, Int.max (2 * m, 24))
    in
      if n = 0 orelse m = 0 then
        solveTrivialLp (opts, c, m, n, rL, rU, cL, cU)
      else if n <= initWorkSize then
        solveDualSimplex (opts, c, a, rL, rU, cL, cU)
      else
        let
          val csc = SparseMat.toCsc a
          val cp = SparseMat.colPtr csc
          val ri = SparseMat.rowIdx csc
          val cv = SparseMat.valuesReal csc
          val colEntries = Vector.tabulate (n, fn j =>
            let
              val s = Vector.sub (cp, j)
              val e = Vector.sub (cp, j + 1)
              fun go (p, acc) =
                if p >= e then List.rev acc
                else
                  let val v = RealVector.sub (cv, p)
                  in if Real.abs v > 0.0 then go (p + 1, (Vector.sub (ri, p), v) :: acc) else go (p + 1, acc) end
            in go (s, []) end)

          (* Reference value and nonbasic status for excluded columns (prefer finite lower bound) *)
          val refVal = RealVector.tabulate (n, fn j =>
            let
              val lo = RealVector.sub (cL, j)
              val hi = RealVector.sub (cU, j)
            in
              if Real.isFinite lo then lo
              else if Real.isFinite hi then hi
              else 0.0
            end)
          val refSt = Vector.tabulate (n, fn j =>
            let
              val lo = RealVector.sub (cL, j)
              val hi = RealVector.sub (cU, j)
              val rv = RealVector.sub (refVal, j)
            in
              if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then Fixed
              else if Real.isFinite lo andalso Real.abs (rv - lo) <= 1.0e~12 then AtLower
              else if Real.isFinite hi andalso Real.abs (rv - hi) <= 1.0e~12 then AtUpper
              else FreeSuperbasic
            end)

          val inWork = Array.array (n, false)
          val workColsRev = ref ([] : int list)
          val workCount = ref 0
          fun addColToWork j =
            if Array.sub (inWork, j) then ()
            else
              (Array.update (inWork, j, true);
               workColsRev := j :: !workColsRev;
               workCount := !workCount + 1)

          (* Seed initial working set: cover each row if possible, then lowest cost columns *)
          val rowCovered = Array.array (m, false)
          val () =
            let
              fun scan j =
                if j >= n orelse !workCount >= initWorkSize then ()
                else
                  let
                    val ents = Vector.sub (colEntries, j)
                    val coversNew = List.exists (fn (r, _) => not (Array.sub (rowCovered, r))) ents
                  in
                    if coversNew then
                      (addColToWork j;
                       List.app (fn (r, _) => Array.update (rowCovered, r, true)) ents)
                    else ();
                    scan (j + 1)
                  end
            in scan 0 end
          val () =
            let
              val ranked =
                ListSort.sort (fn ((_, s1), (_, s2)) => Real.compare (s1, s2))
                  (List.tabulate (n, fn j =>
                     let
                       val cj = RealVector.sub (c, j)
                       val norm1 = List.foldl (fn ((_, v), acc) => acc + Real.abs v) 1.0 (Vector.sub (colEntries, j))
                     in (j, cj / norm1) end))
              fun fill [] = ()
                | fill ((j, _) :: rest) =
                    if !workCount >= initWorkSize then ()
                    else (addColToWork j; fill rest)
            in fill ranked end

          val totalIters = ref 0
          val prevBasis = ref (NONE : (int vector * basis_status vector * basis_status vector) option)
          val chunkSize = Int.max (2 * m, 32)

          fun addTopCandidates (cands : (int * real) list) : int =
            let
              val sorted = ListSort.sort (fn ((_, s1), (_, s2)) => Real.compare (s2, s1)) cands
              fun take ([], k) = k
                | take ((j, _) :: rest, k) =
                    if k >= chunkSize then k
                    else (addColToWork j; take (rest, k + 1))
            in
              take (sorted, 0)
            end

          fun addAnyRemaining () : int =
            let
              fun go (j, added) =
                if j >= n orelse added >= chunkSize then added
                else if Array.sub (inWork, j) then go (j + 1, added)
                else (addColToWork j; go (j + 1, added + 1))
            in go (0, 0) end

          fun siftLoop () : core_result =
            let
              val wCols = Vector.fromList (List.rev (!workColsRev))
              val nW = Vector.length wCols
              (* Build RHS shifts from excluded columns fixed at refVal *)
              val rhsShift = RealArray.array (m, 0.0)
              val () =
                let
                  fun go j =
                    if j >= n then ()
                    else
                      (if not (Array.sub (inWork, j)) then
                         let val rv = RealVector.sub (refVal, j)
                         in
                           if Real.!= (rv, 0.0) then
                             List.app (fn (r, v) =>
                               RealArray.update (rhsShift, r, RealArray.sub (rhsShift, r) + v * rv))
                               (Vector.sub (colEntries, j))
                           else ()
                         end
                       else ();
                       go (j + 1))
                in go 0 end
              val rLSub = RealVector.tabulate (m, fn i =>
                let val lo = RealVector.sub (rL, i)
                in if Real.isFinite lo then lo - RealArray.sub (rhsShift, i) else lo end)
              val rUSub = RealVector.tabulate (m, fn i =>
                let val hi = RealVector.sub (rU, i)
                in if Real.isFinite hi then hi - RealArray.sub (rhsShift, i) else hi end)
              val cSub = RealVector.tabulate (nW, fn k => RealVector.sub (c, Vector.sub (wCols, k)))
              val cLSub = RealVector.tabulate (nW, fn k => RealVector.sub (cL, Vector.sub (wCols, k)))
              val cUSub = RealVector.tabulate (nW, fn k => RealVector.sub (cU, Vector.sub (wCols, k)))
              val subTrips =
                let
                  fun go (k, acc) =
                    if k >= nW then acc
                    else
                      let
                        val jOrig = Vector.sub (wCols, k)
                        val acc' = List.foldl (fn ((r, v), a2) => (r, k, v) :: a2) acc (Vector.sub (colEntries, jOrig))
                      in go (k + 1, acc') end
                in go (0, []) end
              val aSub = SparseMat.fromTriplets TensorDtype.f64 {rows = m, cols = nW, entries = subTrips}

              (* Map previous optimal basis onto the expanded working set *)
              val warmOpt =
                case !prevBasis of
                  NONE => NONE
                | SOME (oldCols, oldCSt, oldRSt) =>
                    let
                      val oldMap = Array.array (n, ~1)
                      val () = Vector.appi (fn (idx, jOrig) => Array.update (oldMap, jOrig, idx)) oldCols
                      val newCSt = Vector.tabulate (nW, fn k =>
                        let
                          val jOrig = Vector.sub (wCols, k)
                          val oldK = Array.sub (oldMap, jOrig)
                        in
                          if oldK >= 0 then Vector.sub (oldCSt, oldK)
                          else Vector.sub (refSt, jOrig)
                        end)
                    in
                      SOME {colStatus = newCSt, rowStatus = oldRSt}
                    end

              val remBudget = Int.max (1, maxIters - !totalIters)
              val subOpts : options = {
                method = DualSimplex, presolve = false, scale = false, crossover = false,
                tolFeas = #tolFeas opts, tolOpt = #tolOpt opts, tolGap = #tolGap opts,
                maxIter = remBudget, refactorFreq = #refactorFreq opts, limits = #limits opts
              }
              val subRes = solveDualSimplexWarm (subOpts, warmOpt, cSub, aSub, rLSub, rUSub, cLSub, cUSub)
              val () = totalIters := !totalIters + #iterations subRes
            in
              case #status subRes of
                Optimal =>
                  let
                    val () = prevBasis := SOME (wCols, #colStatus subRes, #rowStatus subRes)
                    val y = #y subRes
                    (* Full pricing pass over all excluded columns *)
                    val viols = ref ([] : (int * real) list)
                    val zFull = RealArray.array (n, 0.0)
                    val () = Vector.appi (fn (k, jOrig) =>
                      RealArray.update (zFull, jOrig, RealVector.sub (#z subRes, k))) wCols
                    fun priceLoop j =
                      if j >= n then ()
                      else
                        (if not (Array.sub (inWork, j)) then
                           let
                             val atyJ = List.foldl (fn ((r, v), acc) =>
                               acc + v * RealVector.sub (y, r)) 0.0 (Vector.sub (colEntries, j))
                             val zj = RealVector.sub (c, j) - atyJ
                             val () = RealArray.update (zFull, j, zj)
                             val lo = RealVector.sub (cL, j)
                             val hi = RealVector.sub (cU, j)
                             val rv = RealVector.sub (refVal, j)
                             val canInc = not (Real.isFinite hi) orelse hi > rv + 1.0e~12
                             val canDec = not (Real.isFinite lo) orelse lo < rv - 1.0e~12
                             val vInc = if canInc andalso zj < ~tolOpt then ~zj else 0.0
                             val vDec = if canDec andalso zj > tolOpt then zj else 0.0
                             val viol = Real.max (vInc, vDec)
                           in
                             if viol > tolOpt then viols := (j, viol) :: !viols else ()
                           end
                         else ();
                         priceLoop (j + 1))
                    val () = priceLoop 0
                  in
                    case !viols of
                      [] =>
                        (* Global optimality certified! Stitch full solution *)
                        let
                          val xFull = RealArray.tabulate (n, fn j => RealVector.sub (refVal, j))
                          val cStFull = Array.tabulate (n, fn j => Vector.sub (refSt, j))
                          val () = Vector.appi (fn (k, jOrig) =>
                            (RealArray.update (xFull, jOrig, RealVector.sub (#x subRes, k));
                             Array.update (cStFull, jOrig, Vector.sub (#colStatus subRes, k)))) wCols
                        in
                          {status = Optimal,
                           x = RealArray.vector xFull,
                           y = y,
                           z = RealArray.vector zFull,
                           colStatus = Array.vector cStFull,
                           rowStatus = #rowStatus subRes,
                           iterations = !totalIters,
                           infeasibleRay = NONE,
                           unboundedRay = NONE}
                        end
                    | vList =>
                        if !totalIters >= maxIters then
                          let
                            val xFull = RealArray.tabulate (n, fn j => RealVector.sub (refVal, j))
                            val cStFull = Array.tabulate (n, fn j => Vector.sub (refSt, j))
                            val () = Vector.appi (fn (k, jOrig) =>
                              (RealArray.update (xFull, jOrig, RealVector.sub (#x subRes, k));
                               Array.update (cStFull, jOrig, Vector.sub (#colStatus subRes, k)))) wCols
                          in
                            {status = MaxIter,
                             x = RealArray.vector xFull, y = y, z = RealArray.vector zFull,
                             colStatus = Array.vector cStFull, rowStatus = #rowStatus subRes,
                             iterations = !totalIters, infeasibleRay = NONE, unboundedRay = NONE}
                          end
                        else
                          (ignore (addTopCandidates vList);
                           siftLoop ())
                  end
              | Infeasible =>
                  if !workCount >= n then
                    {status = Infeasible, x = C.zerosVec n, y = C.zerosVec m, z = C.zerosVec n,
                     colStatus = Vector.tabulate (n, fn j => Vector.sub (refSt, j)),
                     rowStatus = #rowStatus subRes, iterations = !totalIters,
                     infeasibleRay = #infeasibleRay subRes, unboundedRay = NONE}
                  else
                    (case #infeasibleRay subRes of
                       SOME yRay =>
                         (* Farkas pricing over excluded columns *)
                         let
                           val fCands = ref ([] : (int * real) list)
                           fun fLoop j =
                             if j >= n then ()
                             else
                               (if not (Array.sub (inWork, j)) then
                                  let
                                    val aTy = List.foldl (fn ((r, v), acc) =>
                                      acc + v * RealVector.sub (yRay, r)) 0.0 (Vector.sub (colEntries, j))
                                    val lo = RealVector.sub (cL, j)
                                    val hi = RealVector.sub (cU, j)
                                    val rv = RealVector.sub (refVal, j)
                                    val canInc = not (Real.isFinite hi) orelse hi > rv + 1.0e~12
                                    val canDec = not (Real.isFinite lo) orelse lo < rv - 1.0e~12
                                  in
                                    if (aTy > tolOpt andalso canInc) orelse (aTy < ~tolOpt andalso canDec) then
                                      fCands := (j, Real.abs aTy) :: !fCands
                                    else ()
                                  end
                                else ();
                                fLoop (j + 1))
                           val () = fLoop 0
                         in
                           case !fCands of
                             [] =>
                               (* Farkas ray certifies infeasibility of the FULL LP! *)
                               {status = Infeasible, x = C.zerosVec n, y = C.zerosVec m, z = C.zerosVec n,
                                colStatus = Vector.tabulate (n, fn j => Vector.sub (refSt, j)),
                                rowStatus = #rowStatus subRes, iterations = !totalIters,
                                infeasibleRay = SOME yRay, unboundedRay = NONE}
                           | fc =>
                               if !totalIters >= maxIters then
                                 {status = MaxIter, x = C.zerosVec n, y = C.zerosVec m, z = C.zerosVec n,
                                  colStatus = Vector.tabulate (n, fn j => Vector.sub (refSt, j)),
                                  rowStatus = #rowStatus subRes, iterations = !totalIters,
                                  infeasibleRay = NONE, unboundedRay = NONE}
                               else (ignore (addTopCandidates fc); siftLoop ())
                         end
                     | NONE =>
                         if addAnyRemaining () > 0 andalso !totalIters < maxIters then siftLoop ()
                         else
                           {status = Infeasible, x = C.zerosVec n, y = C.zerosVec m, z = C.zerosVec n,
                            colStatus = Vector.tabulate (n, fn j => Vector.sub (refSt, j)),
                            rowStatus = #rowStatus subRes, iterations = !totalIters,
                            infeasibleRay = NONE, unboundedRay = NONE})
              | Unbounded =>
                  let
                    val rayOpt = Option.map (fn dSub =>
                      let
                        val full = RealArray.array (n, 0.0)
                        val () = Vector.appi (fn (k, jOrig) =>
                          RealArray.update (full, jOrig, RealVector.sub (dSub, k))) wCols
                      in RealArray.vector full end) (#unboundedRay subRes)
                  in
                    {status = Unbounded, x = C.zerosVec n, y = C.zerosVec m, z = C.zerosVec n,
                     colStatus = Vector.tabulate (n, fn j => Vector.sub (refSt, j)),
                     rowStatus = #rowStatus subRes, iterations = !totalIters,
                     infeasibleRay = NONE, unboundedRay = rayOpt}
                  end
              | InfeasibleOrUnbounded =>
                  if !workCount < n andalso addAnyRemaining () > 0 andalso !totalIters < maxIters then
                    siftLoop ()
                  else
                    {status = InfeasibleOrUnbounded, x = C.zerosVec n, y = C.zerosVec m, z = C.zerosVec n,
                     colStatus = Vector.tabulate (n, fn j => Vector.sub (refSt, j)),
                     rowStatus = #rowStatus subRes, iterations = !totalIters,
                     infeasibleRay = NONE, unboundedRay = NONE}
              | st =>
                  {status = st, x = C.zerosVec n, y = C.zerosVec m, z = C.zerosVec n,
                   colStatus = Vector.tabulate (n, fn j => Vector.sub (refSt, j)),
                   rowStatus = #rowStatus subRes, iterations = !totalIters,
                   infeasibleRay = NONE, unboundedRay = NONE}
            end
        in
          siftLoop ()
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
     3b. Automatic Dualizer Heuristic for Tall LPs (`m >> n`)
     ================================================================ *)

  fun trySolveDualized (opts : options,
                        c : RealVector.vector, a : SparseMat.f64,
                        rL : RealVector.vector, rU : RealVector.vector,
                        cL : RealVector.vector, cU : RealVector.vector) : core_result option =
    let
      val (m, n) = SparseMat.shape a
    in
      if m < 4 * n orelse m < 40 orelse n < 2 then NONE
      else
        let
          (* Build dual LP: min sum(-rL_i y+_i + rU_i y-_i) + sum(-cL_j z+_j + cU_j z-_j)
             s.t. A^T (y+ - y-) + (z+ - z-) = c, y+, y-, z+, z- >= 0 *)
          val nextD = ref 0
          val cDList = ref ([] : real list)
          val loDList = ref ([] : real list)
          val hiDList = ref ([] : real list)
          val trips = ref ([] : (int * int * real) list)

          fun allocDualVar (cost : real, lo : real, hi : real) : int =
            let val id = !nextD
            in
              nextD := id + 1;
              cDList := cost :: !cDList;
              loDList := lo :: !loDList;
              hiDList := hi :: !hiDList;
              id
            end

          val csr = SparseMat.toCsr a
          val rp = SparseMat.rowPtr csr
          val ci = SparseMat.colIdx csr
          val rv = SparseMat.valuesReal csr

          fun addRowAT (rowI : int, dCol : int, sgn : real) : unit =
            let
              val s = Vector.sub (rp, rowI)
              val e = Vector.sub (rp, rowI + 1)
              fun go p =
                if p >= e then ()
                else
                  let val v = RealVector.sub (rv, p)
                  in
                    if Real.abs v > 0.0 then
                      trips := (Vector.sub (ci, p), dCol, sgn * v) :: !trips
                    else ();
                    go (p + 1)
                  end
            in go s end

          datatype dual_row_map =
              DrFree of int
            | DrSplit of int option * int option

          val yMaps = Vector.tabulate (m, fn i =>
            let
              val lo = RealVector.sub (rL, i)
              val hi = RealVector.sub (rU, i)
            in
              if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then
                let val id = allocDualVar (~(0.5 * (lo + hi)), C.negInf, C.inf)
                in addRowAT (i, id, 1.0); DrFree id end
              else
                let
                  val pOpt =
                    if Real.isFinite lo then
                      let val id = allocDualVar (~lo, 0.0, C.inf)
                      in addRowAT (i, id, 1.0); SOME id end
                    else NONE
                  val mOpt =
                    if Real.isFinite hi then
                      let val id = allocDualVar (hi, 0.0, C.inf)
                      in addRowAT (i, id, ~1.0); SOME id end
                    else NONE
                in DrSplit (pOpt, mOpt) end
            end)

          val zMaps = Vector.tabulate (n, fn j =>
            let
              val lo = RealVector.sub (cL, j)
              val hi = RealVector.sub (cU, j)
            in
              if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then
                let val id = allocDualVar (~(0.5 * (lo + hi)), C.negInf, C.inf)
                in trips := (j, id, 1.0) :: !trips; DrFree id end
              else
                let
                  val pOpt =
                    if Real.isFinite lo then
                      let val id = allocDualVar (~lo, 0.0, C.inf)
                      in trips := (j, id, 1.0) :: !trips; SOME id end
                    else NONE
                  val mOpt =
                    if Real.isFinite hi then
                      let val id = allocDualVar (hi, 0.0, C.inf)
                      in trips := (j, id, ~1.0) :: !trips; SOME id end
                    else NONE
                in DrSplit (pOpt, mOpt) end
            end)

          val nD = !nextD
        in
          if nD = 0 orelse nD > #maxVars (#limits opts) then NONE
          else
            let
              val cD = RealVector.fromList (List.rev (!cDList))
              val loD = RealVector.fromList (List.rev (!loDList))
              val hiD = RealVector.fromList (List.rev (!hiDList))
              val aD = SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = nD, entries = !trips}
              val dualRes =
                if nD >= 4 * n andalso nD >= 120 then
                  solveSifting (opts, cD, aD, c, c, loD, hiD)
                else
                  solveDualSimplex (opts, cD, aD, c, c, loD, hiD)
            in
              if #status dualRes <> Optimal then NONE
              else
                let
                  val xDual = #x dualRes
                  val yDual = #y dualRes
                  val stDual = #colStatus dualRes
                  val xP = RealVector.tabulate (n, fn j => ~(RealVector.sub (yDual, j)))
                  val yP = RealVector.tabulate (m, fn i =>
                    case Vector.sub (yMaps, i) of
                      DrFree id => RealVector.sub (xDual, id)
                    | DrSplit (pOpt, mOpt) =>
                        (case pOpt of SOME id => RealVector.sub (xDual, id) | NONE => 0.0) -
                        (case mOpt of SOME id => RealVector.sub (xDual, id) | NONE => 0.0))
                  val zP = RealVector.tabulate (n, fn j =>
                    case Vector.sub (zMaps, j) of
                      DrFree id => RealVector.sub (xDual, id)
                    | DrSplit (pOpt, mOpt) =>
                        (case pOpt of SOME id => RealVector.sub (xDual, id) | NONE => 0.0) -
                        (case mOpt of SOME id => RealVector.sub (xDual, id) | NONE => 0.0))
                  fun mapBasis (dm : dual_row_map) : basis_status =
                    case dm of
                      DrFree id => if Vector.sub (stDual, id) = Basic then Fixed else Basic
                    | DrSplit (pOpt, mOpt) =>
                        (case pOpt of
                           SOME id =>
                             if Vector.sub (stDual, id) = Basic then AtLower
                             else (case mOpt of
                                     SOME id2 => if Vector.sub (stDual, id2) = Basic then AtUpper else Basic
                                   | NONE => Basic)
                         | NONE =>
                             (case mOpt of
                                SOME id2 => if Vector.sub (stDual, id2) = Basic then AtUpper else Basic
                              | NONE => Basic))
                  val rStP = Vector.tabulate (m, fn i => mapBasis (Vector.sub (yMaps, i)))
                  val cStP = Vector.tabulate (n, fn j => mapBasis (Vector.sub (zMaps, j)))
                  val {pRes, dRes, gap, ...} = computeResiduals (c, a, rL, rU, cL, cU, xP, yP, zP)
                in
                  if pRes <= 10.0 * #tolFeas opts andalso
                     dRes <= 10.0 * #tolOpt opts andalso
                     gap <= 10.0 * #tolGap opts then
                    SOME {
                      status = Optimal, x = xP, y = yP, z = zP,
                      colStatus = cStP, rowStatus = rStP,
                      iterations = #iterations dualRes,
                      infeasibleRay = NONE, unboundedRay = NONE
                    }
                  else NONE
                end
            end
        end
    end
    handle _ => NONE

  (* ================================================================
     4. Top-Level `solve`, `solveWarmStart`, `decompose`,
        `solveDecomposed`, `solveDense`, and `sensitivity`
     ================================================================ *)

  fun solveAutoWarm (opts : options,
                     warmOpt : warm_basis option,
                     c : RealVector.vector, a : SparseMat.f64,
                     rL : RealVector.vector, rU : RealVector.vector,
                     cL : RealVector.vector, cU : RealVector.vector) : core_result =
    let
      val (m, n) = SparseMat.shape a
    in
      if n = 0 orelse m = 0 then
        solveTrivialLp (opts, c, m, n, rL, rU, cL, cU)
      else
        case warmOpt of
          NONE =>
            if n >= 4 * m andalso n >= 120 andalso m >= 4 then
              solveSifting (opts, c, a, rL, rU, cL, cU)
            else if m + n >= 400 andalso SparseMat.nnz a >= 2000 then
              solveIpm (opts, c, a, rL, rU, cL, cU)
            else
              solveDualSimplex (opts, c, a, rL, rU, cL, cU)
        | SOME _ =>
            (* Inspect warm basis: pick Dual Phase-II if dual feasible, Primal Phase-II if primal feasible *)
            let
              val {nTot, colData, cW, loW, hiW, ...} = buildSimplexData (c, a, rL, rU, cL, cU)
              val (basis, varSt, bf, usedWarm) =
                initBasisFromWarm (#limits opts, m, n, colData, loW, hiW, warmOpt)
            in
              if not usedWarm then
                solveDualSimplex (opts, c, a, rL, rU, cL, cU)
              else
                let
                  val tolOpt = #tolOpt opts
                  val tolFeas = #tolFeas opts
                  val dualOk =
                    (let
                       val cB = RealVector.tabulate (m, fn i => RealVector.sub (cW, Array.sub (basis, i)))
                       val piV = btran (bf, cB)
                       fun chk j =
                         if j >= nTot then true
                         else
                           case Array.sub (varSt, j) of
                             Basic => chk (j + 1)
                           | Fixed => chk (j + 1)
                           | _ =>
                               let
                                 val dotM = List.foldl (fn ((r, v), acc) => acc + v * RealVector.sub (piV, r))
                                              0.0 (Vector.sub (colData, j))
                                 val dj = RealVector.sub (cW, j) - dotM
                                 val lo = RealVector.sub (loW, j)
                                 val hi = RealVector.sub (hiW, j)
                               in
                                 if dj > tolOpt andalso not (Real.isFinite lo) then false
                                 else if dj < ~tolOpt andalso not (Real.isFinite hi) then false
                                 else chk (j + 1)
                               end
                     in chk 0 end)
                    handle _ => false
                in
                  if dualOk then
                    solveDualSimplexWarm (opts, warmOpt, c, a, rL, rU, cL, cU)
                  else
                    let
                      val primalOk =
                        (let
                           val rhs = RealArray.array (m, 0.0)
                           fun setNb j =
                             if j >= nTot then ()
                             else
                               (case Array.sub (varSt, j) of
                                  Basic => ()
                                | st =>
                                    let
                                      val v =
                                        case st of
                                          AtLower => RealVector.sub (loW, j)
                                        | AtUpper => RealVector.sub (hiW, j)
                                        | Fixed => RealVector.sub (loW, j)
                                        | _ => 0.0
                                    in
                                      if Real.!= (v, 0.0) then
                                        List.app (fn (r, aij) =>
                                          RealArray.update (rhs, r, RealArray.sub (rhs, r) - aij * v))
                                          (Vector.sub (colData, j))
                                      else ()
                                    end;
                                setNb (j + 1))
                           val () = setNb 0
                           val wB = ftran (bf, RealArray.vector rhs)
                           fun chkB i =
                             if i >= m then true
                             else
                               let
                                 val bj = Array.sub (basis, i)
                                 val w = RealVector.sub (wB, i)
                                 val lo = RealVector.sub (loW, bj)
                                 val hi = RealVector.sub (hiW, bj)
                               in
                                 if Real.isFinite lo andalso w < lo - tolFeas then false
                                 else if Real.isFinite hi andalso w > hi + tolFeas then false
                                 else chkB (i + 1)
                               end
                         in chkB 0 end)
                        handle _ => false
                    in
                      if primalOk then
                        solvePrimalSimplexWarm (opts, warmOpt, c, a, rL, rU, cL, cU)
                      else
                        solveDualSimplexWarm (opts, warmOpt, c, a, rL, rU, cL, cU)
                    end
                end
            end
    end

  fun solveInternal (opts : options, warmOpt : warm_basis option, prob : problem) : solution =
    let
      val () = validateOptions opts
      val (m, n) = validateProblem (#limits opts, prob)
      val isMax = (#sense prob = Maximize)
      val sign = if isMax then ~1.0 else 1.0
      val cMin = if isMax then RealVector.map (fn v => ~v) (#c prob) else #c prob
      val offsetMin = sign * (#objOffset prob)

      val compatWarm =
        case warmOpt of
          SOME wb =>
            if Vector.length (#colStatus wb) = n andalso Vector.length (#rowStatus wb) = m andalso
               #method opts <> Ipm then
              SOME wb
            else NONE
        | NONE => NONE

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

      fun runCore (wOpt : warm_basis option, cIn, aIn, rLIn, rUIn, cLIn, cUIn) : core_result =
        let
          val (mIn, nIn) = SparseMat.shape aIn
          fun dispatch (cW, aW, rLW, rUW, cLW, cUW) =
            case #method opts of
              DualSimplex => solveDualSimplexWarm (opts, wOpt, cW, aW, rLW, rUW, cLW, cUW)
            | PrimalSimplex => solvePrimalSimplexWarm (opts, wOpt, cW, aW, rLW, rUW, cLW, cUW)
            | Sifting => solveSifting (opts, cW, aW, rLW, rUW, cLW, cUW)
            | Ipm => solveIpm (opts, cW, aW, rLW, rUW, cLW, cUW)
            | Auto =>
                if not (isSome wOpt) andalso #presolve opts andalso mIn >= 4 * nIn andalso mIn >= 40 andalso nIn >= 2 then
                  (case trySolveDualized (opts, cW, aW, rLW, rUW, cLW, cUW) of
                     SOME r => r
                   | NONE => solveAutoWarm (opts, wOpt, cW, aW, rLW, rUW, cLW, cUW))
                else
                  solveAutoWarm (opts, wOpt, cW, aW, rLW, rUW, cLW, cUW)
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

      fun hasConsistentInitBounds () : bool =
        let
          fun chkR i =
            if i >= m then true
            else if RealVector.sub (#rowLower prob, i) > RealVector.sub (#rowUpper prob, i) + #tolFeas opts then false
            else chkR (i + 1)
          fun chkC j =
            if j >= n then true
            else if RealVector.sub (#colLower prob, j) > RealVector.sub (#colUpper prob, j) + #tolFeas opts then false
            else chkC (j + 1)
        in chkR 0 andalso chkC 0 end

      (* Certify exact original-space Farkas/recession ray when presolve transforms rows/cols *)
      fun runRawSimplex () : core_result =
        let
          val rawOpts : options = {
            method = case #method opts of PrimalSimplex => PrimalSimplex | _ => DualSimplex,
            presolve = false, scale = false, crossover = false,
            tolFeas = #tolFeas opts, tolOpt = #tolOpt opts, tolGap = #tolGap opts,
            maxIter = #maxIter opts, refactorFreq = #refactorFreq opts, limits = #limits opts
          }
        in
          case #method rawOpts of
            PrimalSimplex =>
              solvePrimalSimplex (rawOpts, cMin, #a prob, #rowLower prob, #rowUpper prob,
                                  #colLower prob, #colUpper prob)
          | _ =>
              solveDualSimplex (rawOpts, cMin, #a prob, #rowLower prob, #rowUpper prob,
                                #colLower prob, #colUpper prob)
        end

      fun certifyInfeasibleRay (candOpt : RealVector.vector option) : RealVector.vector option =
        let
          val validCand =
            case candOpt of
              SOME r => if verifyFarkasRay (#a prob, #rowLower prob, #rowUpper prob,
                                             #colLower prob, #colUpper prob, r) then SOME r else NONE
            | NONE => NONE
        in
          case validCand of
            SOME _ => validCand
          | NONE =>
              if hasConsistentInitBounds () andalso m > 0 andalso m + n <= 500 andalso
                 SparseMat.nnz (#a prob) <= 5000 then
                let
                  val raw = runRawSimplex ()
                in
                  case #infeasibleRay raw of
                    SOME r =>
                      if verifyFarkasRay (#a prob, #rowLower prob, #rowUpper prob,
                                          #colLower prob, #colUpper prob, r) then SOME r
                      else NONE
                  | NONE => NONE
                end
              else NONE
        end

      fun certifyUnboundedRay (candOpt : RealVector.vector option) : RealVector.vector option =
        let
          val validCand =
            case candOpt of
              SOME d => if verifyRecessionRay (cMin, #a prob, #rowLower prob, #rowUpper prob,
                                               #colLower prob, #colUpper prob, d) then SOME d else NONE
            | NONE => NONE
        in
          case validCand of
            SOME _ => validCand
          | NONE =>
              if n > 0 andalso m + n <= 500 andalso SparseMat.nnz (#a prob) <= 5000 then
                let
                  val raw = runRawSimplex ()
                in
                  case #unboundedRay raw of
                    SOME d =>
                      if verifyRecessionRay (cMin, #a prob, #rowLower prob, #rowUpper prob,
                                             #colLower prob, #colUpper prob, d) then SOME d
                      else NONE
                  | NONE => NONE
                end
              else NONE
        end
    in
      if isSome compatWarm orelse not (#presolve opts) then
        let
          val core = runCore (compatWarm, cMin, #a prob, #rowLower prob, #rowUpper prob,
                              #colLower prob, #colUpper prob)
        in
          finalize (#status core, #x core, #y core, #z core, #colStatus core, #rowStatus core,
                    #iterations core, 0, 0, #infeasibleRay core, #unboundedRay core)
        end
      else
        case presolveLp (#tolFeas opts, #tolOpt opts, cMin, #a prob,
                         #rowLower prob, #rowUpper prob, #colLower prob, #colUpper prob) of
          PsInfeasible =>
            emptySolution (m, n, Infeasible, 0, 0, 0, certifyInfeasibleRay NONE, NONE)
        | PsUnbounded ray =>
            emptySolution (m, n, Unbounded, 0, 0, 0, NONE, certifyUnboundedRay (SOME ray))
        | PsReduced ps =>
            let
              val core = runCore (NONE, #cRed ps, #aRed ps, #rLRed ps, #rURed ps, #cLRed ps, #cURed ps)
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
                    emptySolution (m, n, Infeasible, #iterations core, #elimRows ps, #elimCols ps,
                                   certifyInfeasibleRay rayOpt, NONE)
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
                    emptySolution (m, n, Unbounded, #iterations core, #elimRows ps, #elimCols ps,
                                   NONE, certifyUnboundedRay rayOpt)
                  end
              | st =>
                  let
                    val post = postsolveLp (ps, #x core, #y core, #z core, #colStatus core, #rowStatus core)
                  in
                    finalize (st, #x post, #y post, #z post, #colStatus post, #rowStatus post,
                              #iterations core, #elimRows ps, #elimCols ps, NONE, NONE)
                  end
            end
    end

  fun solve (opts : options) (prob : problem) : solution =
    solveInternal (opts, NONE, prob)

  fun solveWarmStart (opts : options) (basisOpt : warm_basis option) (prob : problem) : solution =
    solveInternal (opts, basisOpt, prob)

  (* Bipartite connected-component LP block decomposer (OR-Tools LPDecomposer) *)
  fun decomposeWithLimits (lim : L.t, prob : problem) : {blocks : (int vector * int vector * problem) list} =
    let
      val (m, n) = validateProblem (lim, prob)
      val nNodes = n + m
    in
      if nNodes = 0 then {blocks = []}
      else
        let
          val parent = Array.tabulate (nNodes, fn i => i)
          val rank = Array.array (nNodes, 0)
          fun find x =
            let val p = Array.sub (parent, x)
            in
              if p = x then x
              else
                let val r = find p
                in Array.update (parent, x, r); r end
            end
          fun union (a, b) =
            let
              val ra = find a
              val rb = find b
            in
              if ra = rb then ()
              else
                let
                  val rka = Array.sub (rank, ra)
                  val rkb = Array.sub (rank, rb)
                in
                  if rka < rkb then Array.update (parent, ra, rb)
                  else if rka > rkb then Array.update (parent, rb, ra)
                  else (Array.update (parent, rb, ra); Array.update (rank, ra, rka + 1))
                end
            end

          val csr = SparseMat.toCsr (#a prob)
          val rp = SparseMat.rowPtr csr
          val ci = SparseMat.colIdx csr
          val rv = SparseMat.valuesReal csr
          val () =
            let
              fun rowLoop i =
                if i >= m then ()
                else
                  let
                    val s = Vector.sub (rp, i)
                    val e = Vector.sub (rp, i + 1)
                    fun colLoop p =
                      if p >= e then ()
                      else
                        (if Real.abs (RealVector.sub (rv, p)) > 0.0 then
                           union (Vector.sub (ci, p), n + i)
                         else ();
                         colLoop (p + 1))
                  in colLoop s; rowLoop (i + 1) end
            in rowLoop 0 end

          (* Assign deterministic component IDs in order of first node appearance *)
          val rootToComp = Array.array (nNodes, ~1)
          val numComps = ref 0
          fun assignNode idx =
            let val r = find idx
            in
              if Array.sub (rootToComp, r) < 0 then
                let val cid = !numComps
                in Array.update (rootToComp, r, cid); numComps := cid + 1; cid end
              else Array.sub (rootToComp, r)
            end
          val () =
            let
              fun loop idx =
                if idx >= nNodes then ()
                else (ignore (assignNode idx); loop (idx + 1))
            in loop 0 end
          val k = !numComps

          val compColsRev = Array.array (k, [] : int list)
          val compRowsRev = Array.array (k, [] : int list)
          val colLocal = Array.array (n, ~1)
          val rowLocal = Array.array (m, ~1)
          val compColCnt = Array.array (k, 0)
          val compRowCnt = Array.array (k, 0)
          val () =
            let
              fun loopC j =
                if j >= n then ()
                else
                  let
                    val cid = Array.sub (rootToComp, find j)
                    val loc = Array.sub (compColCnt, cid)
                  in
                    Array.update (colLocal, j, loc);
                    Array.update (compColCnt, cid, loc + 1);
                    Array.update (compColsRev, cid, j :: Array.sub (compColsRev, cid));
                    loopC (j + 1)
                  end
              fun loopR i =
                if i >= m then ()
                else
                  let
                    val cid = Array.sub (rootToComp, find (n + i))
                    val loc = Array.sub (compRowCnt, cid)
                  in
                    Array.update (rowLocal, i, loc);
                    Array.update (compRowCnt, cid, loc + 1);
                    Array.update (compRowsRev, cid, i :: Array.sub (compRowsRev, cid));
                    loopR (i + 1)
                  end
            in loopC 0; loopR 0 end

          val compTrips = Array.array (k, [] : (int * int * real) list)
          val () =
            let
              fun rowLoop i =
                if i >= m then ()
                else
                  let
                    val cid = Array.sub (rootToComp, find (n + i))
                    val lr = Array.sub (rowLocal, i)
                    val s = Vector.sub (rp, i)
                    val e = Vector.sub (rp, i + 1)
                    fun colLoop p =
                      if p >= e then ()
                      else
                        let val v = RealVector.sub (rv, p)
                        in
                          if Real.abs v > 0.0 then
                            let val lc = Array.sub (colLocal, Vector.sub (ci, p))
                            in Array.update (compTrips, cid, (lr, lc, v) :: Array.sub (compTrips, cid)) end
                          else ();
                          colLoop (p + 1)
                        end
                  in colLoop s; rowLoop (i + 1) end
            in rowLoop 0 end

          val blocks = List.tabulate (k, fn cid =>
            let
              val colsV = Vector.fromList (List.rev (Array.sub (compColsRev, cid)))
              val rowsV = Vector.fromList (List.rev (Array.sub (compRowsRev, cid)))
              val nB = Vector.length colsV
              val mB = Vector.length rowsV
              val aB = SparseMat.fromTriplets TensorDtype.f64
                {rows = mB, cols = nB, entries = Array.sub (compTrips, cid)}
              val subProb : problem = {
                sense = #sense prob,
                c = RealVector.tabulate (nB, fn j => RealVector.sub (#c prob, Vector.sub (colsV, j))),
                objOffset = if cid = 0 then #objOffset prob else 0.0,
                a = aB,
                rowLower = RealVector.tabulate (mB, fn i => RealVector.sub (#rowLower prob, Vector.sub (rowsV, i))),
                rowUpper = RealVector.tabulate (mB, fn i => RealVector.sub (#rowUpper prob, Vector.sub (rowsV, i))),
                colLower = RealVector.tabulate (nB, fn j => RealVector.sub (#colLower prob, Vector.sub (colsV, j))),
                colUpper = RealVector.tabulate (nB, fn j => RealVector.sub (#colUpper prob, Vector.sub (colsV, j)))
              }
            in
              (colsV, rowsV, subProb)
            end)
        in
          {blocks = blocks}
        end
    end

  fun decompose (prob : problem) : {blocks : (int vector * int vector * problem) list} =
    decomposeWithLimits (L.default, prob)

  fun solveDecomposed (opts : options) (prob : problem) : solution =
    let
      val () = validateOptions opts
      val (m, n) = validateProblem (#limits opts, prob)
      val {blocks} = decomposeWithLimits (#limits opts, prob)
    in
      case blocks of
        [] =>
          {status = Optimal, objVal = #objOffset prob,
           x = C.zerosVec 0, y = C.zerosVec 0, z = C.zerosVec 0,
           rowActivity = C.zerosVec 0,
           colStatus = Vector.fromList [], rowStatus = Vector.fromList [],
           primalRes = 0.0, dualRes = 0.0, dualityGap = 0.0,
           iterations = 0, presolveElimRows = 0, presolveElimCols = 0,
           infeasibleRay = NONE, unboundedRay = NONE}
      | [_] => solve opts prob
      | blks =>
          let
            val xA = RealArray.array (n, 0.0)
            val yA = RealArray.array (m, 0.0)
            val zA = RealArray.array (n, 0.0)
            val cStA = Array.array (n, AtLower)
            val rStA = Array.array (m, Basic)
            val totalIters = ref 0
            val totalElimR = ref 0
            val totalElimC = ref 0
            val infBlock = ref (NONE : (int vector * RealVector.vector option) option)
            val infOrUnbFound = ref false
            val unbBlock = ref (NONE : (int vector * RealVector.vector option) option)
            val otherNonOpt = ref (NONE : status option)

            fun runBlocks [] = ()
              | runBlocks ((colsV, rowsV, subProb) :: rest) =
                  let
                    val sol = solve opts subProb
                  in
                    totalIters := !totalIters + #iterations sol;
                    totalElimR := !totalElimR + #presolveElimRows sol;
                    totalElimC := !totalElimC + #presolveElimCols sol;
                    case #status sol of
                      Infeasible =>
                        (* Infeasible dominates every other block status *)
                        infBlock := SOME (rowsV, #infeasibleRay sol)
                    | InfeasibleOrUnbounded =>
                        (infOrUnbFound := true; runBlocks rest)
                    | Unbounded =>
                        (if not (isSome (!unbBlock)) then
                           unbBlock := SOME (colsV, #unboundedRay sol)
                         else ();
                         runBlocks rest)
                    | Optimal =>
                        (Vector.appi (fn (lj, gj) =>
                           (RealArray.update (xA, gj, RealVector.sub (#x sol, lj));
                            RealArray.update (zA, gj, RealVector.sub (#z sol, lj));
                            Array.update (cStA, gj, Vector.sub (#colStatus sol, lj)))) colsV;
                         Vector.appi (fn (li, gi) =>
                           (RealArray.update (yA, gi, RealVector.sub (#y sol, li));
                            Array.update (rStA, gi, Vector.sub (#rowStatus sol, li)))) rowsV;
                         runBlocks rest)
                    | st =>
                        (Vector.appi (fn (lj, gj) =>
                           (RealArray.update (xA, gj, RealVector.sub (#x sol, lj));
                            RealArray.update (zA, gj, RealVector.sub (#z sol, lj));
                            Array.update (cStA, gj, Vector.sub (#colStatus sol, lj)))) colsV;
                         Vector.appi (fn (li, gi) =>
                           (RealArray.update (yA, gi, RealVector.sub (#y sol, li));
                            Array.update (rStA, gi, Vector.sub (#rowStatus sol, li)))) rowsV;
                         if not (isSome (!otherNonOpt)) then otherNonOpt := SOME st else ();
                         runBlocks rest)
                  end
            val () = runBlocks blks
          in
            case !infBlock of
              SOME (rowsV, rayOpt) =>
                let
                  val fullRay = Option.map (fn rB =>
                    let
                      val full = RealArray.array (m, 0.0)
                      val () = Vector.appi (fn (li, gi) =>
                        RealArray.update (full, gi, RealVector.sub (rB, li))) rowsV
                    in RealArray.vector full end) rayOpt
                in
                  emptySolution (m, n, Infeasible, !totalIters, !totalElimR, !totalElimC, fullRay, NONE)
                end
            | NONE =>
                if !infOrUnbFound then
                  emptySolution (m, n, InfeasibleOrUnbounded, !totalIters, !totalElimR, !totalElimC, NONE, NONE)
                else
                  case !unbBlock of
                    SOME (colsV, rayOpt) =>
                      let
                        val fullRay = Option.map (fn dB =>
                          let
                            val full = RealArray.array (n, 0.0)
                            val () = Vector.appi (fn (lj, gj) =>
                              RealArray.update (full, gj, RealVector.sub (dB, lj))) colsV
                          in RealArray.vector full end) rayOpt
                      in
                        emptySolution (m, n, Unbounded, !totalIters, !totalElimR, !totalElimC, NONE, fullRay)
                      end
                  | NONE =>
                      let
                        val isMax = (#sense prob = Maximize)
                        val cMin = if isMax then RealVector.map (fn v => ~v) (#c prob) else #c prob
                        val xV = RealArray.vector xA
                        val yV = RealArray.vector yA
                        val zV = RealArray.vector zA
                        val yMin = if isMax then RealVector.map (fn v => ~v) yV else yV
                        val zMin = if isMax then RealVector.map (fn v => ~v) zV else zV
                        val {ax, pRes, dRes, gap} =
                          computeResiduals (cMin, #a prob, #rowLower prob, #rowUpper prob,
                                            #colLower prob, #colUpper prob, xV, yMin, zMin)
                        val objVal = C.dot (#c prob, xV) + #objOffset prob
                        val finalSt = case !otherNonOpt of SOME st => st | NONE => Optimal
                      in
                        {status = finalSt, objVal = objVal, x = xV, y = yV, z = zV,
                         rowActivity = ax, colStatus = Array.vector cStA, rowStatus = Array.vector rStA,
                         primalRes = pRes, dualRes = dRes, dualityGap = gap,
                         iterations = !totalIters,
                         presolveElimRows = !totalElimR,
                         presolveElimCols = !totalElimC,
                         infeasibleRay = NONE, unboundedRay = NONE}
                      end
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
