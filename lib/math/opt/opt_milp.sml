(* Sparse Branch-and-Cut MILP solver over `OptLp`:
   - Presolve domain propagation and integer bound tightening,
   - Root cutting planes: Gomory Mixed-Integer (GMI) cuts from exact simplex
     basis tableau, Mixed-Integer Rounding (MIR) cuts, and knapsack cover cuts,
   - Primal heuristics: guided rounding + feasibility pump,
   - Branch-and-bound with pseudocost + strong branching and best-bound + diving
     node selection, strictly capped by `maxBbNodes` in `OptLimits.t`.

   Implements: OPT_MILP *)
structure OptMilp :> OPT_MILP =
struct
  structure E = OptError
  structure L = OptLimits
  structure C = OptCommon

  datatype status = datatype OptLp.status
  datatype sense = datatype OptLp.sense

  datatype var_kind =
      Continuous
    | Integer
    | Binary

  datatype branch_rule =
      MostFractional
    | StrongBranch
    | PseudocostStrong

  type problem = {
    sense : sense,
    c : RealVector.vector,
    objOffset : real,
    a : SparseMat.f64,
    rowLower : RealVector.vector,
    rowUpper : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector,
    varKinds : var_kind vector
  }

  type options = {
    branchRule : branch_rule,
    enableCuts : bool,
    maxCutRounds : int,
    enableHeuristics : bool,
    tolInt : real,
    tolFeas : real,
    tolGap : real,
    tolAbsGap : real,
    maxNodes : int,
    limits : OptLimits.t
  }

  type solution = {
    status : status,
    bestObj : real,
    bestBound : real,
    gap : real,
    x : RealVector.vector,
    primalRes : real,
    nodesExplored : int,
    cutsAdded : int,
    lpIterations : int
  }

  type lin_con = {
    name : string,
    coeffs : (int * real) list,
    lower : real,
    upper : real
  }

  type indicator_con = {
    name : string,
    indicatorVar : int,
    activateOnZero : bool,
    coeffs : (int * real) list,
    lower : real,
    upper : real
  }

  type sos_con = {
    name : string,
    vars : int vector,
    weights : real vector
  }

  datatype callback_event =
      MipSolution of {x : RealVector.vector, objVal : real}
    | MipNode of {xRelax : RealVector.vector, bound : real, depth : int}
    | SolverMessage of string

  datatype callback_action =
      Continue
    | AddLazyConstraints of lin_con list
    | AddUserCuts of lin_con list
    | AddHint of RealVector.vector
    | Terminate

  val defaultOptions : options = {
    branchRule = PseudocostStrong,
    enableCuts = true,
    maxCutRounds = 5,
    enableHeuristics = true,
    tolInt = 1.0e~6,
    tolFeas = 1.0e~7,
    tolGap = 1.0e~6,
    tolAbsGap = 1.0e~7,
    maxNodes = 10000,
    limits = L.default
  }

  fun validateOptions (opts : options) : unit =
    let
      val () = L.validate (#limits opts)
    in
      if #maxCutRounds opts < 0 then E.fail (E.InvalidConfig, "maxCutRounds must be non-negative")
      else if not (Real.isFinite (#tolInt opts)) orelse #tolInt opts <= 0.0 then
        E.fail (E.InvalidConfig, "tolInt must be finite and positive")
      else if not (Real.isFinite (#tolFeas opts)) orelse #tolFeas opts <= 0.0 then
        E.fail (E.InvalidConfig, "tolFeas must be finite and positive")
      else if not (Real.isFinite (#tolGap opts)) orelse #tolGap opts < 0.0 then
        E.fail (E.InvalidConfig, "tolGap must be finite and non-negative")
      else if not (Real.isFinite (#tolAbsGap opts)) orelse #tolAbsGap opts < 0.0 then
        E.fail (E.InvalidConfig, "tolAbsGap must be finite and non-negative")
      else if #maxNodes opts <= 0 then
        E.fail (E.InvalidConfig, "maxNodes must be positive")
      else ()
    end

  fun isDiscrete (k : var_kind) : bool = k <> Continuous

  fun nearestInt (x : real) : real = Real.realRound x
  fun fracPart (x : real) : real = x - Real.realFloor x
  fun intViolation (x : real) : real = Real.abs (x - nearestInt x)

  (* Tighten integer/binary bounds and propagate linear row domain bounds *)
  fun tightenBounds (n : int, m : int, aCsr : SparseMat.f64,
                     rLo : RealVector.vector, rHi : RealVector.vector,
                     cLoInit : RealVector.vector, cHiInit : RealVector.vector,
                     kinds : var_kind vector, tol : real)
      : (RealVector.vector * RealVector.vector) option =
    let
      val lo = C.vecToArr cLoInit
      val hi = C.vecToArr cHiInit
      val rp = SparseMat.rowPtr aCsr
      val ci = SparseMat.colIdx aCsr
      val vv = SparseMat.valuesReal aCsr

      fun tightenDiscrete j =
        if j >= n then true
        else
          let
            val l0 = RealArray.sub (lo, j)
            val u0 = RealArray.sub (hi, j)
            val (l1, u1) =
              case Vector.sub (kinds, j) of
                Continuous => (l0, u0)
              | Binary =>
                  (if Real.isFinite l0 then Real.max (0.0, Real.realCeil (l0 - tol)) else 0.0,
                   if Real.isFinite u0 then Real.min (1.0, Real.realFloor (u0 + tol)) else 1.0)
              | Integer =>
                  (if Real.isFinite l0 then Real.realCeil (l0 - tol) else l0,
                   if Real.isFinite u0 then Real.realFloor (u0 + tol) else u0)
          in
            if l1 > u1 + tol then false
            else (RealArray.update (lo, j, l1); RealArray.update (hi, j, u1); tightenDiscrete (j + 1))
          end

      fun sweep (pass : int) : bool =
        if pass >= 4 then true
        else
          let
            val changed = ref false
            fun rowLoop r =
              if r >= m then true
              else
                let
                  val s = Vector.sub (rp, r)
                  val e = Vector.sub (rp, r + 1)
                  val rowL = RealVector.sub (rLo, r)
                  val rowU = RealVector.sub (rHi, r)
                  (* Compute minAct and maxAct counting infinite contributions *)
                  fun scanAct (p, mnA, mxA, infMn, infMx) =
                    if p >= e then (mnA, mxA, infMn, infMx)
                    else
                      let
                        val j = Vector.sub (ci, p)
                        val aij = RealVector.sub (vv, p)
                        val lj = RealArray.sub (lo, j)
                        val uj = RealArray.sub (hi, j)
                      in
                        if aij > 0.0 then
                          let
                            val (mn1, imn1) = if Real.isFinite lj then (mnA + aij * lj, infMn) else (mnA, infMn + 1)
                            val (mx1, imx1) = if Real.isFinite uj then (mxA + aij * uj, infMx) else (mxA, infMx + 1)
                          in scanAct (p + 1, mn1, mx1, imn1, imx1) end
                        else if aij < 0.0 then
                          let
                            val (mn1, imn1) = if Real.isFinite uj then (mnA + aij * uj, infMn) else (mnA, infMn + 1)
                            val (mx1, imx1) = if Real.isFinite lj then (mxA + aij * lj, infMx) else (mxA, infMx + 1)
                          in scanAct (p + 1, mn1, mx1, imn1, imx1) end
                        else scanAct (p + 1, mnA, mxA, infMn, infMx)
                      end
                  val (mnA, mxA, infMn, infMx) = scanAct (s, 0.0, 0.0, 0, 0)
                in
                  if (infMn = 0 andalso Real.isFinite rowU andalso mnA > rowU + tol * Real.max (1.0, Real.abs rowU))
                     orelse (infMx = 0 andalso Real.isFinite rowL andalso mxA < rowL - tol * Real.max (1.0, Real.abs rowL))
                  then false
                  else
                    let
                      fun propCol p =
                        if p >= e then true
                        else
                          let
                            val j = Vector.sub (ci, p)
                            val aij = RealVector.sub (vv, p)
                            val lj = RealArray.sub (lo, j)
                            val uj = RealArray.sub (hi, j)
                            val disc = isDiscrete (Vector.sub (kinds, j))
                            fun updLo cand =
                              let val c = if disc then Real.realCeil (cand - tol) else cand
                              in
                                if c > lj + 1.0e~7 then
                                  (RealArray.update (lo, j, c); changed := true)
                                else ()
                              end
                            fun updHi cand =
                              let val c = if disc then Real.realFloor (cand + tol) else cand
                              in
                                if c < uj - 1.0e~7 then
                                  (RealArray.update (hi, j, c); changed := true)
                                else ()
                              end
                          in
                            if aij > 1.0e~12 then
                              (if Real.isFinite rowU then
                                 let val restInf = infMn - (if Real.isFinite lj then 0 else 1)
                                 in if restInf = 0 then
                                      let val restMn = mnA - (if Real.isFinite lj then aij * lj else 0.0)
                                      in updHi ((rowU - restMn) / aij) end
                                    else () end
                               else ();
                               if Real.isFinite rowL then
                                 let val restInf = infMx - (if Real.isFinite uj then 0 else 1)
                                 in if restInf = 0 then
                                      let val restMx = mxA - (if Real.isFinite uj then aij * uj else 0.0)
                                      in updLo ((rowL - restMx) / aij) end
                                    else () end
                               else ())
                            else if aij < ~1.0e~12 then
                              (if Real.isFinite rowU then
                                 let val restInf = infMn - (if Real.isFinite uj then 0 else 1)
                                 in if restInf = 0 then
                                      let val restMn = mnA - (if Real.isFinite uj then aij * uj else 0.0)
                                      in updLo ((rowU - restMn) / aij) end
                                    else () end
                               else ();
                               if Real.isFinite rowL then
                                 let val restInf = infMx - (if Real.isFinite lj then 0 else 1)
                                 in if restInf = 0 then
                                      let val restMx = mxA - (if Real.isFinite lj then aij * lj else 0.0)
                                      in updHi ((rowL - restMx) / aij) end
                                    else () end
                               else ())
                            else ();
                            if RealArray.sub (lo, j) > RealArray.sub (hi, j) + tol then false
                            else propCol (p + 1)
                          end
                    in
                      if propCol s then rowLoop (r + 1) else false
                    end
                end
          in
            if not (rowLoop 0) then false
            else if !changed then sweep (pass + 1) else true
          end
    in
      if tightenDiscrete 0 andalso sweep 0 then
        SOME (RealArray.vector lo, RealArray.vector hi)
      else NONE
    end

  (* ================================================================
     Cutting Plane Generators (GMI, MIR, Knapsack Cover)
     Each cut is returned as (coeffs : (int * real) list, rhsLower : real)
     representing sum_j coeff_j * x_j >= rhsLower
     ================================================================ *)

  type cut_row = (int * real) list * real

  fun checkCutValidAndViolated (n : int, xStar : RealVector.vector,
                                coeffs : (int * real) list, rhs : real) : cut_row option =
    let
      val filtered = List.filter (fn (_, v) => Real.abs v > 1.0e~9) coeffs
    in
      if List.null filtered then NONE
      else
        let
          val maxC = List.foldl (fn ((_, v), mx) => Real.max (mx, Real.abs v)) 0.0 filtered
          val minC = List.foldl (fn ((_, v), mn) => Real.min (mn, Real.abs v)) maxC filtered
          val scale = if maxC > 0.0 then 1.0 / maxC else 1.0
          val normCoeffs = List.map (fn (j, v) => (j, v * scale)) filtered
          val normRhs = rhs * scale
          val lhs = List.foldl (fn ((j, v), acc) => acc + v * RealVector.sub (xStar, j)) 0.0 normCoeffs
          val viol = normRhs - lhs
        in
          if maxC <= 0.0 orelse maxC / Real.max (1.0e~12, minC) > 1.0e5 then NONE
          else if viol > 1.0e~4 andalso Real.isFinite normRhs andalso List.length normCoeffs <= n then
            SOME (normCoeffs, normRhs)
          else NONE
        end
    end

  (* 1. Gomory Mixed-Integer (GMI) cuts from exact LP simplex basis *)
  fun generateGmiCuts (n : int, m : int, aCsr : SparseMat.f64,
                       rLo : RealVector.vector, rHi : RealVector.vector,
                       cLo : RealVector.vector, cHi : RealVector.vector,
                       kinds : var_kind vector, lpSol : OptLp.solution,
                       tolInt : real) : cut_row list =
    if m = 0 orelse m > 200 then []
    else
      let
        val xStar = #x lpSol
        val cStat = #colStatus lpSol
        val rStat = #rowStatus lpSol
        val aDense = C.matToDenseVec (m, n, aCsr)
        (* Collect basic variables: col j in 0..n-1, or slack n+r in n..n+m-1 *)
        val basicsRev = ref ([] : int list)
        val () =
          let
            fun scC j = if j >= n then () else (if Vector.sub (cStat, j) = OptLp.Basic then basicsRev := j :: !basicsRev else (); scC (j + 1))
            fun scR r = if r >= m then () else (if Vector.sub (rStat, r) = OptLp.Basic then basicsRev := (n + r) :: !basicsRev else (); scR (r + 1))
          in scC 0; scR 0 end
        val basics = Vector.fromList (List.rev (!basicsRev))
      in
        if Vector.length basics <> m then []
        else
          let
            (* Build m x m basis matrix B^T (row k is column basics[k] of [A | -I]) so we solve B^T u = e_k *)
            val btArr = RealArray.array (m * m, 0.0)
            val () =
              let
                fun fillK k =
                  if k >= m then ()
                  else
                    let val id = Vector.sub (basics, k)
                    in
                      if id < n then
                        let fun fR r = if r >= m then () else (RealArray.update (btArr, k * m + r, RealVector.sub (aDense, r * n + id)); fR (r + 1))
                        in fR 0 end
                      else
                        RealArray.update (btArr, k * m + (id - n), ~1.0);
                      fillK (k + 1)
                    end
              in fillK 0 end
            val btVec = RealArray.vector btArr

            fun tryRow (k : int, acc : cut_row list) : cut_row list =
              if k >= m orelse List.length acc >= 8 then acc
              else
                let val id = Vector.sub (basics, k)
                in
                  if id >= n orelse not (isDiscrete (Vector.sub (kinds, id))) then tryRow (k + 1, acc)
                  else
                    let
                      val xv = RealVector.sub (xStar, id)
                      val f0 = fracPart xv
                    in
                      if f0 <= tolInt orelse f0 >= 1.0 - tolInt then tryRow (k + 1, acc)
                      else
                        let
                          val ek = RealVector.tabulate (m, fn i => if i = k then 1.0 else 0.0)
                        in
                          case C.denseSolve (m, btVec, ek) of
                            NONE => tryRow (k + 1, acc)
                          | SOME uRow =>
                              (* Row of B^{-1}: for col j, abar = uRow^T A_{:,j}; for slack r, abar = -uRow[r] *)
                              let
                                val cutX = RealArray.array (n, 0.0)
                                val rhsRef = ref 1.0
                                val okRef = ref true
                                (* Process nonbasic structural variables *)
                                fun procCol j =
                                  if j >= n then ()
                                  else
                                    case Vector.sub (cStat, j) of
                                      OptLp.Basic => procCol (j + 1)
                                    | OptLp.Fixed => procCol (j + 1)
                                    | OptLp.FreeSuperbasic =>
                                        let
                                          fun d (r, s) = if r >= m then s else d (r + 1, s + RealVector.sub (uRow, r) * RealVector.sub (aDense, r * n + j))
                                          val ab = d (0, 0.0)
                                        in if Real.abs ab > 1.0e~9 then okRef := false else (); procCol (j + 1) end
                                    | st =>
                                        let
                                          fun d (r, s) = if r >= m then s else d (r + 1, s + RealVector.sub (uRow, r) * RealVector.sub (aDense, r * n + j))
                                          val ab = d (0, 0.0)
                                          val atLo = (st = OptLp.AtLower)
                                          val bnd = if atLo then RealVector.sub (cLo, j) else RealVector.sub (cHi, j)
                                          val aTilde = if atLo then ab else ~ab
                                          val coeff =
                                            if isDiscrete (Vector.sub (kinds, j)) then
                                              let val fj = fracPart aTilde
                                              in if fj <= f0 then fj / f0 else (1.0 - fj) / (1.0 - f0) end
                                            else
                                              if aTilde >= 0.0 then aTilde / f0 else (~aTilde) / (1.0 - f0)
                                        in
                                          if not (Real.isFinite bnd) then
                                            (if Real.abs ab > 1.0e~9 then okRef := false else ())
                                          else if coeff > 1.0e~12 then
                                            if atLo then
                                              (RealArray.update (cutX, j, RealArray.sub (cutX, j) + coeff);
                                               rhsRef := !rhsRef + coeff * bnd)
                                            else
                                              (RealArray.update (cutX, j, RealArray.sub (cutX, j) - coeff);
                                               rhsRef := !rhsRef - coeff * bnd)
                                          else ();
                                          procCol (j + 1)
                                        end

                                (* Process nonbasic row slacks s_r = a_r^T x (treated as continuous: always valid!) *)
                                fun procRow r =
                                  if r >= m then ()
                                  else
                                    case Vector.sub (rStat, r) of
                                      OptLp.Basic => procRow (r + 1)
                                    | OptLp.Fixed => procRow (r + 1)
                                    | OptLp.FreeSuperbasic =>
                                        (if Real.abs (RealVector.sub (uRow, r)) > 1.0e~9 then okRef := false else ();
                                         procRow (r + 1))
                                    | st =>
                                        let
                                          val ab = ~(RealVector.sub (uRow, r))
                                          val atLo = (st = OptLp.AtLower)
                                          val bnd = if atLo then RealVector.sub (rLo, r) else RealVector.sub (rHi, r)
                                          val aTilde = if atLo then ab else ~ab
                                          val coeff = if aTilde >= 0.0 then aTilde / f0 else (~aTilde) / (1.0 - f0)
                                        in
                                          if not (Real.isFinite bnd) then
                                            (if Real.abs ab > 1.0e~9 then okRef := false else ())
                                          else if coeff > 1.0e~12 then
                                            let
                                              val sgn = if atLo then 1.0 else ~1.0
                                              fun addRow j =
                                                if j >= n then ()
                                                else (RealArray.update (cutX, j,
                                                        RealArray.sub (cutX, j) + sgn * coeff * RealVector.sub (aDense, r * n + j));
                                                      addRow (j + 1))
                                            in
                                              addRow 0;
                                              rhsRef := !rhsRef + sgn * coeff * bnd
                                            end
                                          else ();
                                          procRow (r + 1)
                                        end
                                val () = (procCol 0; procRow 0)
                              in
                                if not (!okRef) then tryRow (k + 1, acc)
                                else
                                  let
                                    val entries = List.tabulate (n, fn j => (j, RealArray.sub (cutX, j)))
                                  in
                                    case checkCutValidAndViolated (n, xStar, entries, !rhsRef) of
                                      SOME cut => tryRow (k + 1, cut :: acc)
                                    | NONE => tryRow (k + 1, acc)
                                  end
                              end
                        end
                    end
                end
          in tryRow (0, []) end
      end

  (* 2. Knapsack Cover Cuts and c-MIR Cuts from original linear rows *)
  fun generateCoverAndMirCuts (n : int, m : int, aCsr : SparseMat.f64,
                               rLo : RealVector.vector, rHi : RealVector.vector,
                               cLo : RealVector.vector, cHi : RealVector.vector,
                               kinds : var_kind vector, xStar : RealVector.vector) : cut_row list =
    let
      val rp = SparseMat.rowPtr aCsr
      val ci = SparseMat.colIdx aCsr
      val vv = SparseMat.valuesReal aCsr
      val cutsRev = ref ([] : cut_row list)

      (* Separate knapsack cover on a^T x <= b with binary variables x_j in {0, 1} *)
      fun tryCover (terms : (int * real) list, rhs : real) : unit =
        let
          (* Complement negative binary coefficients via y_j = 1 - x_j; ensure all other terms bounded *)
          val ok = ref true
          val bAdj = ref rhs
          val binItems = ref ([] : (int * real * bool * real) list) (* (j, weight > 0, complemented, xVal) *)
          val () = List.app (fn (j, aij) =>
            let val xj = RealVector.sub (xStar, j)
                val lj = RealVector.sub (cLo, j)
                val uj = RealVector.sub (cHi, j)
            in
              if Vector.sub (kinds, j) = Binary andalso Real.abs (lj - 0.0) <= 1.0e~9 andalso Real.abs (uj - 1.0) <= 1.0e~9 then
                if aij > 1.0e~9 then binItems := (j, aij, false, xj) :: !binItems
                else if aij < ~1.0e~9 then (bAdj := !bAdj - aij; binItems := (j, ~aij, true, 1.0 - xj) :: !binItems)
                else ()
              else if aij > 0.0 andalso Real.isFinite lj then bAdj := !bAdj - aij * lj
              else if aij < 0.0 andalso Real.isFinite uj then bAdj := !bAdj - aij * uj
              else ok := false
            end) terms
        in
          if not (!ok) orelse !bAdj <= 1.0e~9 orelse List.length (!binItems) < 2 then ()
          else
            let
              (* Sort binary items by (1 - x_j) / w_j ascending (most active in fractional solution first) *)
              val sorted = ListSort.sort (fn ((_, w1, _, x1), (_, w2, _, x2)) =>
                Real.compare ((1.0 - x1) / w1, (1.0 - x2) / w2)) (!binItems)
              fun buildCover ([], _, _) = NONE
                | buildCover (item :: rest, wSum, cov) =
                    let val wNew = wSum + #2 item
                        val cNew = item :: cov
                    in
                      if wNew > !bAdj + 1.0e~7 then SOME (cNew, wNew)
                      else buildCover (rest, wNew, cNew)
                    end
            in
              case buildCover (sorted, 0.0, []) of
                NONE => ()
              | SOME (rawCov, wTot) =>
                  let
                    (* Make cover minimal by removing redundant smallest-weight items *)
                    val byW = ListSort.sort (fn (a, b) => Real.compare (#2 a, #2 b)) rawCov
                    fun minimize ([], _, acc) = acc
                      | minimize (it :: rest, wCur, acc) =
                          if wCur - #2 it > !bAdj + 1.0e~7 then minimize (rest, wCur - #2 it, acc)
                          else minimize (rest, wCur, it :: acc)
                    val minCov = minimize (byW, wTot, [])
                    val kSize = List.length minCov
                    (* Convert sum_{j in C} y_j <= |C| - 1 to sum coeff * x_j >= rhs *)
                    (* sum y_j <= k-1 <=> -sum y_j >= 1 - k *)
                    val rhsCut = ref (Real.fromInt (1 - kSize))
                    val cTerms = List.map (fn (j, _, comp, _) =>
                      if comp then (rhsCut := !rhsCut + 1.0; (j, 1.0))
                      else (j, ~1.0)) minCov
                  in
                    case checkCutValidAndViolated (n, xStar, cTerms, !rhsCut) of
                      SOME cut => cutsRev := cut :: !cutsRev
                    | NONE => ()
                  end
            end
        end

      (* Pure/mixed MIR cut on a^T x <= b with shifted nonnegative variables *)
      fun tryMir (terms : (int * real) list, rhs : real) : unit =
        let
          (* Try scaling divisors delta from integer variable coefficients in row *)
          val divs = List.mapPartial (fn (j, v) =>
            if isDiscrete (Vector.sub (kinds, j)) andalso Real.abs v > 1.0e~4 andalso Real.abs v < 1.0e4
            then SOME (Real.abs v) else NONE) terms
          val uniqDivs = List.take (divs, Int.min (3, List.length divs))
          fun tryDiv delta =
            let
              (* Transform to nonnegative shifted variables: shift every variable with finite bound *)
              val ok = ref true
              val bShift = ref (rhs / delta)
              val shifted = ref ([] : (int * real * bool * bool) list) (* (j, aHat, isInt, flipped) *)
              val () = List.app (fn (j, v) =>
                let
                  val a = v / delta
                  val lj = RealVector.sub (cLo, j)
                  val uj = RealVector.sub (cHi, j)
                  val disc = isDiscrete (Vector.sub (kinds, j))
                in
                  if Real.isFinite lj then
                    (bShift := !bShift - a * lj;
                     shifted := (j, a, disc, false) :: !shifted)
                  else if Real.isFinite uj then
                    (bShift := !bShift - a * uj;
                     shifted := (j, ~a, disc, true) :: !shifted)
                  else ok := false
                end) terms
              val f = fracPart (!bShift)
            in
              if not (!ok) orelse f <= 1.0e~4 orelse f >= 1.0 - 1.0e~4 then ()
              else
                let
                  (* Standard MIR inequality on sum a_j y_j <= bShift (y_j >= 0):
                     sum_{j in I} (floor(a_j) + max(0, frac(a_j) - f) / (1 - f)) y_j
                     + sum_{j in C, a_j < 0} (a_j / (1 - f)) y_j <= floor(bShift) *)
                  val bFloor = Real.realFloor (!bShift)
                  val cutArr = RealArray.array (n, 0.0)
                  val rhsCut = ref (~bFloor)
                  val () = List.app (fn (j, a, disc, flipped) =>
                    let
                      val cMir =
                        if disc then
                          Real.realFloor a + Real.max (0.0, fracPart a - f) / (1.0 - f)
                        else
                          if a < 0.0 then a / (1.0 - f) else 0.0
                      (* Negate <= to >= : -cMir * y_j >= -bFloor *)
                      val lj = RealVector.sub (cLo, j)
                      val uj = RealVector.sub (cHi, j)
                    in
                      if Real.abs cMir > 1.0e~12 then
                        if not flipped then
                          (* y_j = x_j - lj => -cMir (x_j - lj) = -cMir x_j + cMir lj *)
                          (RealArray.update (cutArr, j, RealArray.sub (cutArr, j) - cMir);
                           rhsCut := !rhsCut - cMir * lj)
                        else
                          (* y_j = uj - x_j => -cMir (uj - x_j) = +cMir x_j - cMir uj *)
                          (RealArray.update (cutArr, j, RealArray.sub (cutArr, j) + cMir);
                           rhsCut := !rhsCut + cMir * uj)
                      else ()
                    end) (!shifted)
                  val entries = List.tabulate (n, fn j => (j, RealArray.sub (cutArr, j)))
                in
                  case checkCutValidAndViolated (n, xStar, entries, !rhsCut) of
                    SOME cut => cutsRev := cut :: !cutsRev
                  | NONE => ()
                end
            end
        in
          List.app tryDiv uniqDivs
        end

      fun rowLoop r =
        if r >= m orelse List.length (!cutsRev) >= 12 then ()
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun collect (p, acc) =
              if p >= e then acc
              else collect (p + 1, (Vector.sub (ci, p), RealVector.sub (vv, p)) :: acc)
            val terms = collect (s, [])
            val hi = RealVector.sub (rHi, r)
            val lo = RealVector.sub (rLo, r)
          in
            if Real.isFinite hi then (tryCover (terms, hi); tryMir (terms, hi)) else ();
            if Real.isFinite lo then
              let val negT = List.map (fn (j, v) => (j, ~v)) terms
              in tryCover (negT, ~lo); tryMir (negT, ~lo) end
            else ();
            rowLoop (r + 1)
          end
      val () = rowLoop 0
    in
      !cutsRev
    end

  (* ================================================================
     Min-Heap Priority Queue for Best-Bound Branch-and-Bound Nodes
     ================================================================ *)

  type bb_node = {
    bound : real,
    depth : int,
    colLo : RealVector.vector,
    colHi : RealVector.vector,
    activeInds : int list
  }

  (* Leftist min-heap ordered by #bound *)
  datatype heap =
      HEmpty
    | HNode of int * bb_node * heap * heap

  fun hRank HEmpty = 0
    | hRank (HNode (r, _, _, _)) = r

  fun hMake (x, a, b) =
    if hRank a >= hRank b then HNode (hRank b + 1, x, a, b)
    else HNode (hRank a + 1, x, b, a)

  fun hMerge (h, HEmpty) = h
    | hMerge (HEmpty, h) = h
    | hMerge (h1 as HNode (_, x, a1, b1), h2 as HNode (_, y, a2, b2)) =
        if #bound x <= #bound y then hMake (x, a1, hMerge (b1, h2))
        else hMake (y, a2, hMerge (h1, b2))

  fun hPush (x, h) = hMerge (HNode (1, x, HEmpty, HEmpty), h)

  fun hPop HEmpty = NONE
    | hPop (HNode (_, x, a, b)) = SOME (x, hMerge (a, b))

  fun hPeekBound HEmpty = NONE
    | hPeekBound (HNode (_, x, _, _)) = SOME (#bound x)

  (* ================================================================
     Extended Constraint Normalization Helpers (Indicators, SOS1/2)
     ================================================================ *)

  type norm_ind = {
    name : string,
    z : int,
    actVal : real,
    inactVal : real,
    terms : (int * real) list,
    lower : real,
    upper : real
  }

  type norm_sos = {
    name : string,
    isSos2 : bool,
    items : (int * real) vector
  }

  fun coalesceTerms (label : string, n : int, terms : (int * real) list) : (int * real) list =
    let
      val mp = List.foldl (fn ((j, v), acc) =>
        if j < 0 orelse j >= n then E.fail (E.ShapeMismatch, label ^ " variable index out of range")
        else
          (C.checkFinite (label ^ " coeff", v);
           IntMap.insertWith (op +) (acc, j, v))) IntMap.empty terms
    in
      List.filter (fn (_, v) => Real.abs v > 0.0) (IntMap.toList mp)
    end

  fun evalTerms (terms : (int * real) list, x : RealVector.vector) : real =
    List.foldl (fn ((j, v), acc) => acc + v * RealVector.sub (x, j)) 0.0 terms

  fun rangeViolation (lo : real, hi : real, v : real) : real =
    let
      val d1 = if Real.isFinite lo then Real.max (0.0, lo - v) else 0.0
      val d2 = if Real.isFinite hi then Real.max (0.0, v - hi) else 0.0
    in Real.max (d1, d2) end

  fun addTermToList (terms : (int * real) list, jAdd : int, vAdd : real) : (int * real) list =
    let
      val mp = List.foldl (fn ((j, v), acc) => IntMap.insertWith (op +) (acc, j, v)) IntMap.empty terms
      val mp2 = IntMap.insertWith (op +) (mp, jAdd, vAdd)
    in
      List.filter (fn (_, v) => Real.abs v > 0.0) (IntMap.toList mp2)
    end

  fun normalizeSos (n : int, isSos2 : bool, sc : sos_con) : norm_sos option =
    let
      val vars = #vars sc
      val wts = #weights sc
      val k = Vector.length vars
      val kw = Vector.length wts
      val () =
        if kw <> 0 andalso kw <> k then
          E.fail (E.ShapeMismatch, "SOS " ^ #name sc ^ " weights length must be 0 or match vars length")
        else ()
      val pairs = List.tabulate (k, fn i =>
        let
          val j = Vector.sub (vars, i)
          val w = if kw = 0 then Real.fromInt (i + 1) else Vector.sub (wts, i)
        in
          if j < 0 orelse j >= n then E.fail (E.ShapeMismatch, "SOS " ^ #name sc ^ " variable index out of range")
          else (C.checkFinite ("SOS " ^ #name sc ^ " weight", w); (j, w))
        end)
      val sorted = ListSort.sort (fn ((_, w1), (_, w2)) => Real.compare (w1, w2)) pairs
      fun chkDistinct [] = ()
        | chkDistinct [_] = ()
        | chkDistinct ((_, w1) :: (rest as (_, w2) :: _)) =
            if Real.<= (w2, w1) then
              E.fail (E.InvalidModel, "SOS " ^ #name sc ^ " weights must be distinct")
            else chkDistinct rest
      val () = chkDistinct sorted
      val minNeed = if isSos2 then 3 else 2
    in
      if k < minNeed then NONE
      else SOME {name = #name sc, isSos2 = isSos2, items = Vector.fromList sorted}
    end

  fun sosViolation (sc : norm_sos, x : RealVector.vector, tolSos : real) : real =
    let
      val items = #items sc
      val k = Vector.length items
      fun collect (i, acc) =
        if i >= k then List.rev acc
        else
          let val (j, _) = Vector.sub (items, i)
              val av = Real.abs (RealVector.sub (x, j))
          in if av > tolSos then collect (i + 1, (i, av) :: acc) else collect (i + 1, acc) end
      val nz = collect (0, [])
    in
      case nz of
        [] => 0.0
      | [_] => 0.0
      | _ =>
          if not (#isSos2 sc) then
            (* Second largest |x_j| among active SOS1 members *)
            let
              val sortedVals = ListSort.sort (fn ((_, a), (_, b)) => Real.compare (b, a)) nz
            in #2 (List.nth (sortedVals, 1)) end
          else
            (* Max over non-adjacent active pairs (i1, i2) with i2 >= i1 + 2 of min(|x_{i1}|, |x_{i2}|) *)
            let
              fun maxPair ([], mx) = mx
                | maxPair ((i1, v1) :: rest, mx) =
                    let
                      val mx2 = List.foldl (fn ((i2, v2), m) =>
                        if i2 >= i1 + 2 then Real.max (m, Real.min (v1, v2)) else m) mx rest
                    in maxPair (rest, mx2) end
            in maxPair (nz, 0.0) end
    end

  (* Compute weighted-average split point for a violated SOS1/SOS2 constraint.
     Returns SOME (leftFixVars, rightFixVars) where left/right children fix those variables to 0.0. *)
  fun findSosBranch (allSos : norm_sos list, x : RealVector.vector, tolSos : real)
      : (int list * int list) option =
    let
      fun findWorst ([], best) = best
        | findWorst (sc :: rest, best) =
            let val v = sosViolation (sc, x, tolSos)
            in
              if v > tolSos then
                case best of
                  NONE => findWorst (rest, SOME (sc, v))
                | SOME (_, bv) => if v > bv then findWorst (rest, SOME (sc, v)) else findWorst (rest, best)
              else findWorst (rest, best)
            end
    in
      case findWorst (allSos, NONE) of
        NONE => NONE
      | SOME (sc, _) =>
          let
            val items = #items sc
            val k = Vector.length items
            fun collect (i, acc, sumV, sumWV) =
              if i >= k then (List.rev acc, sumV, sumWV)
              else
                let val (j, w) = Vector.sub (items, i)
                    val av = Real.abs (RealVector.sub (x, j))
                in
                  if av > tolSos then collect (i + 1, i :: acc, sumV + av, sumWV + w * av)
                  else collect (i + 1, acc, sumV, sumWV)
                end
            val (nz, sumV, sumWV) = collect (0, [], 0.0, 0.0)
            val iFirst = hd nz
            val iLast = List.last nz
            val wAvg = if sumV > 0.0 then sumWV / sumV else #2 (Vector.sub (items, iFirst))
          in
            if not (#isSos2 sc) then
              let
                (* Pick split r in [iFirst, iLast - 1] with w_r <= wAvg < w_{r+1} *)
                fun findR (i, bestR) =
                  if i >= iLast then bestR
                  else if #2 (Vector.sub (items, i)) <= wAvg then findR (i + 1, i)
                  else bestR
                val r = findR (iFirst, iFirst)
                val leftFix = List.tabulate (k - 1 - r, fn t => #1 (Vector.sub (items, r + 1 + t)))
                val rightFix = List.tabulate (r + 1, fn t => #1 (Vector.sub (items, t)))
              in
                SOME (leftFix, rightFix)
              end
            else
              let
                (* SOS2 Beale-Tomlin split: pick r strictly in [iFirst + 1, iLast - 1] closest to wAvg *)
                fun findR (i, bestR, bestDist) =
                  if i >= iLast then bestR
                  else
                    let val d = Real.abs (#2 (Vector.sub (items, i)) - wAvg)
                    in if d < bestDist then findR (i + 1, i, d) else findR (i + 1, bestR, bestDist) end
                val rInit = iFirst + 1
                val dInit = Real.abs (#2 (Vector.sub (items, rInit)) - wAvg)
                val r = findR (rInit + 1, rInit, dInit)
                (* Left child allows {0..r} -> fixes {r+1..k-1} to 0;
                   Right child allows {r..k-1} -> fixes {0..r-1} to 0 *)
                val leftFix = List.tabulate (k - 1 - r, fn t => #1 (Vector.sub (items, r + 1 + t)))
                val rightFix = List.tabulate (r, fn t => #1 (Vector.sub (items, t)))
              in
                SOME (leftFix, rightFix)
              end
          end
    end

  fun listContains (xs : int list, target : int) : bool =
    List.exists (fn y => y = target) xs

  (* ================================================================
     Main Branch-and-Cut Extended MILP Solver
     ================================================================ *)

  datatype inc_result =
      IncAccepted
    | IncNoImprove
    | IncRejectedLazy

  datatype node_outcome =
      NodePruned
    | NodeUnbounded
    | NodeBranchIndicator of {
        indIdx : int,
        bound : real,
        depth : int,
        colLo : RealVector.vector,
        colHi : RealVector.vector,
        activeInds : int list,
        ver : int
      }
    | NodeBranchSos of {
        leftFix : int list,
        rightFix : int list,
        bound : real,
        depth : int,
        colLo : RealVector.vector,
        colHi : RealVector.vector,
        activeInds : int list,
        ver : int
      }
    | NodeBranchVar of {
        sol : OptLp.solution,
        bound : real,
        depth : int,
        colLo : RealVector.vector,
        colHi : RealVector.vector,
        activeInds : int list,
        ver : int
      }

  fun outcomeBound out =
    case out of
      NodeBranchIndicator r => #bound r
    | NodeBranchSos r => #bound r
    | NodeBranchVar r => #bound r
    | _ => Real.posInf

  fun outcomeVer out =
    case out of
      NodeBranchIndicator r => #ver r
    | NodeBranchSos r => #ver r
    | NodeBranchVar r => #ver r
    | _ => ~1

  fun outcomeToBbNode out : bb_node =
    case out of
      NodeBranchIndicator r =>
        {bound = #bound r, depth = #depth r, colLo = #colLo r, colHi = #colHi r, activeInds = #activeInds r}
    | NodeBranchSos r =>
        {bound = #bound r, depth = #depth r, colLo = #colLo r, colHi = #colHi r, activeInds = #activeInds r}
    | NodeBranchVar r =>
        {bound = #bound r, depth = #depth r, colLo = #colLo r, colHi = #colHi r, activeInds = #activeInds r}
    | _ =>
        {bound = Real.posInf, depth = 0, colLo = C.zerosVec 0, colHi = C.zerosVec 0, activeInds = []}

  fun solveExtended (opts : options) ({
        base = prob,
        indicators = indicatorsIn,
        sos1 = sos1In,
        sos2 = sos2In,
        hint = hintOpt,
        callback = cbOpt
      } : {
        base : problem,
        indicators : indicator_con list,
        sos1 : sos_con list,
        sos2 : sos_con list,
        hint : RealVector.vector option,
        callback : (callback_event -> callback_action) option
      }) : solution =
    let
      val () = validateOptions opts
      val lim = #limits opts
      val (mOrig, n) = SparseMat.shape (#a prob)
      val () =
        if n > #maxVars lim then E.fail (E.LimitExceeded, "MILP variables exceed maxVars")
        else if mOrig > #maxCons lim then E.fail (E.LimitExceeded, "MILP constraints exceed maxCons")
        else if SparseMat.nnz (#a prob) > #maxNnz lim then E.fail (E.LimitExceeded, "MILP nnz exceeds maxNnz")
        else if RealVector.length (#c prob) <> n then E.fail (E.ShapeMismatch, "c length must equal cols(a)")
        else if Vector.length (#varKinds prob) <> n then E.fail (E.ShapeMismatch, "varKinds length must equal cols(a)")
        else (C.checkFiniteVec ("c", #c prob);
              C.checkFinite ("objOffset", #objOffset prob);
              C.checkFiniteSparse ("a", #a prob);
              C.checkBoundVecs ("row", #rowLower prob, #rowUpper prob, mOrig);
              C.checkBoundVecs ("col", #colLower prob, #colUpper prob, n))
      val () =
        case hintOpt of
          NONE => ()
        | SOME hv =>
            if RealVector.length hv <> n then E.fail (E.ShapeMismatch, "hint length must equal numVars")
            else C.checkFiniteVec ("hint", hv)

      val sign = case #sense prob of Minimize => 1.0 | Maximize => ~1.0
      val cMin = if Real.== (sign, 1.0) then #c prob else RealVector.map (fn v => ~v) (#c prob)
      val offMin = sign * (#objOffset prob)
      val kinds = #varKinds prob
      val tolInt = #tolInt opts
      val tolFeas = #tolFeas opts
      val tolSos = Real.max (tolInt, tolFeas)
      val maxNodes = Int.min (#maxNodes opts, #maxBbNodes lim)

      (* Validate and normalize indicator constraints *)
      val allInds : norm_ind list = List.map (fn ic =>
        let
          val z = #indicatorVar ic
          val () =
            if z < 0 orelse z >= n then
              E.fail (E.ShapeMismatch, "indicator " ^ #name ic ^ " variable index out of range")
            else
              case Vector.sub (kinds, z) of
                Continuous =>
                  E.fail (E.InvalidModel, "indicator " ^ #name ic ^ " variable must be binary/integer")
              | Binary => ()
              | Integer =>
                  let val lz = RealVector.sub (#colLower prob, z)
                      val uz = RealVector.sub (#colUpper prob, z)
                  in
                    if lz < ~tolFeas orelse uz > 1.0 + tolFeas then
                      E.fail (E.InvalidModel, "indicator " ^ #name ic ^ " variable must have bounds within [0, 1]")
                    else ()
                  end
          val () = C.checkBoundPair ("indicator " ^ #name ic, #lower ic, #upper ic)
          val terms = coalesceTerms ("indicator " ^ #name ic, n, #coeffs ic)
          val actVal = if #activateOnZero ic then 0.0 else 1.0
          val inactVal = if #activateOnZero ic then 1.0 else 0.0
        in
          {name = #name ic, z = z, actVal = actVal, inactVal = inactVal,
           terms = terms, lower = #lower ic, upper = #upper ic}
        end) indicatorsIn

      (* Validate and normalize SOS1 and SOS2 constraints *)
      val allSos : norm_sos list =
        List.mapPartial (fn sc => normalizeSos (n, false, sc)) sos1In @
        List.mapPartial (fn sc => normalizeSos (n, true, sc)) sos2In

      val lpIterTotal = ref 0

      val lpOptsBase : OptLp.options = {
        method = OptLp.DualSimplex,
        presolve = false,
        scale = true,
        crossover = true,
        tolFeas = Real.min (1.0e~8, tolFeas * 0.1),
        tolOpt = Real.min (1.0e~8, tolFeas * 0.1),
        tolGap = 1.0e~9,
        maxIter = Int.min (2000, #maxIter lim),
        refactorFreq = 40,
        limits = lim
      }

      fun runLp (aMat : SparseMat.f64, rLo : RealVector.vector, rHi : RealVector.vector,
                 cLo : RealVector.vector, cHi : RealVector.vector, cObj : RealVector.vector,
                 maxItOpt : int option) : OptLp.solution =
        let
          val useOpts =
            case maxItOpt of
              NONE => lpOptsBase
            | SOME mi => {
                method = #method lpOptsBase, presolve = false, scale = true, crossover = true,
                tolFeas = #tolFeas lpOptsBase, tolOpt = #tolOpt lpOptsBase, tolGap = #tolGap lpOptsBase,
                maxIter = mi, refactorFreq = 40, limits = lim
              }
          val sol = OptLp.solve useOpts {
            sense = Minimize, c = cObj, objOffset = offMin,
            a = aMat, rowLower = rLo, rowUpper = rHi,
            colLower = cLo, colUpper = cHi
          }
          val () = lpIterTotal := !lpIterTotal + #iterations sol
        in sol end

      fun fractionalVars (x : RealVector.vector) : (int * real) list =
        let
          fun go (j, acc) =
            if j >= n then List.rev acc
            else if isDiscrete (Vector.sub (kinds, j)) then
              let val v = intViolation (RealVector.sub (x, j))
              in if v > tolInt then go (j + 1, (j, v) :: acc) else go (j + 1, acc) end
            else go (j + 1, acc)
        in go (0, []) end

      fun relGap (incMin : real, bndMin : real) : real =
        if not (Real.isFinite incMin) orelse not (Real.isFinite bndMin) then Real.posInf
        else Real.max (0.0, (incMin - bndMin) / Real.max (1.0, Real.abs incMin))

      fun gapClosed (incMin : real, bndMin : real) : bool =
        Real.isFinite incMin andalso Real.isFinite bndMin andalso
        ((incMin - bndMin) <= #tolAbsGap opts orelse relGap (incMin, bndMin) <= #tolGap opts)

      fun snapIntegers (x : RealVector.vector) : RealVector.vector =
        RealVector.tabulate (n, fn j =>
          if isDiscrete (Vector.sub (kinds, j)) then nearestInt (RealVector.sub (x, j))
          else RealVector.sub (x, j))

      val aOrigCsr = SparseMat.toCsr (#a prob)
    in
      if n = 0 then
        let
          fun rowsOk i =
            if i >= mOrig then true
            else if rangeViolation (RealVector.sub (#rowLower prob, i),
                                    RealVector.sub (#rowUpper prob, i), 0.0) > tolFeas then false
            else rowsOk (i + 1)
        in
          if rowsOk 0 then
            {status = Optimal, bestObj = #objOffset prob, bestBound = #objOffset prob, gap = 0.0,
             x = C.zerosVec 0, primalRes = 0.0, nodesExplored = 1, cutsAdded = 0, lpIterations = 0}
          else
            {status = Infeasible, bestObj = sign * Real.posInf, bestBound = sign * Real.posInf,
             gap = Real.posInf, x = C.zerosVec 0, primalRes = 1.0,
             nodesExplored = 1, cutsAdded = 0, lpIterations = 0}
        end
      else
        case tightenBounds (n, mOrig, aOrigCsr, #rowLower prob, #rowUpper prob,
                            #colLower prob, #colUpper prob, kinds, tolFeas) of
          NONE =>
            {status = Infeasible, bestObj = sign * Real.posInf, bestBound = sign * Real.posInf,
             gap = Real.posInf, x = C.zerosVec n, primalRes = 1.0,
             nodesExplored = 1, cutsAdded = 0, lpIterations = 0}
        | SOME (rootLo0, rootHi0) =>
            let
              (* Classify indicator constraints: unconditionally active, tight big-M, or direct branching *)
              val rootLoArr = C.vecToArr rootLo0
              val rootHiArr = C.vecToArr rootHi0
              val indInfeas = ref false
              val extraRowsRev = ref ([] : ((int * real) list * real * real) list)
              val branchIndsRev = ref ([] : norm_ind list)

              val bigMThreshold = 1.0e5

              fun computeActBounds (terms : (int * real) list) : real option * real option =
                let
                  fun go ([], mn, mx, okMn, okMx) =
                        (if okMn then SOME mn else NONE, if okMx then SOME mx else NONE)
                    | go ((j, aij) :: rest, mn, mx, okMn, okMx) =
                        let
                          val lj = RealArray.sub (rootLoArr, j)
                          val uj = RealArray.sub (rootHiArr, j)
                        in
                          if aij > 0.0 then
                            go (rest,
                                if okMn andalso Real.isFinite lj then mn + aij * lj else mn,
                                if okMx andalso Real.isFinite uj then mx + aij * uj else mx,
                                okMn andalso Real.isFinite lj,
                                okMx andalso Real.isFinite uj)
                          else
                            go (rest,
                                if okMn andalso Real.isFinite uj then mn + aij * uj else mn,
                                if okMx andalso Real.isFinite lj then mx + aij * lj else mx,
                                okMn andalso Real.isFinite uj,
                                okMx andalso Real.isFinite lj)
                        end
                in go (terms, 0.0, 0.0, true, true) end

              val () = List.app (fn ic =>
                if !indInfeas then ()
                else
                  let
                    val z = #z ic
                    val actVal = #actVal ic
                    val inactVal = #inactVal ic
                    val lz = RealArray.sub (rootLoArr, z)
                    val uz = RealArray.sub (rootHiArr, z)
                    val zFixedAct = Real.abs (lz - actVal) <= tolInt andalso Real.abs (uz - actVal) <= tolInt
                    val zFixedInact = Real.abs (lz - inactVal) <= tolInt andalso Real.abs (uz - inactVal) <= tolInt
                    val lo = #lower ic
                    val hi = #upper ic
                    val impossible =
                      (Real.isFinite lo andalso Real.isFinite hi andalso lo > hi + tolFeas) orelse
                      (List.null (#terms ic) andalso rangeViolation (lo, hi, 0.0) > tolFeas)
                  in
                    if zFixedInact then ()
                    else if impossible then
                      let
                        val nl = Real.max (lz, inactVal)
                        val nu = Real.min (uz, inactVal)
                      in
                        if nl > nu + tolFeas then indInfeas := true
                        else (RealArray.update (rootLoArr, z, nl); RealArray.update (rootHiArr, z, nu))
                      end
                    else if List.null (#terms ic) then ()
                    else if zFixedAct then
                      extraRowsRev := (#terms ic, lo, hi) :: !extraRowsRev
                    else
                      let
                        val (minActOpt, maxActOpt) = computeActBounds (#terms ic)
                        val actOnZero = Real.== (actVal, 0.0)
                        val needBranch = ref false
                        val () =
                          if Real.isFinite hi then
                            case maxActOpt of
                              SOME maxAct =>
                                let val mu = maxAct - hi
                                in
                                  if mu <= 0.0 then ()
                                  else if mu <= bigMThreshold then
                                    if actOnZero then
                                      extraRowsRev := (addTermToList (#terms ic, z, ~mu), Real.negInf, hi) :: !extraRowsRev
                                    else
                                      extraRowsRev := (addTermToList (#terms ic, z, mu), Real.negInf, hi + mu) :: !extraRowsRev
                                  else needBranch := true
                                end
                            | NONE => needBranch := true
                          else ()
                        val () =
                          if Real.isFinite lo then
                            case minActOpt of
                              SOME minAct =>
                                let val ml = lo - minAct
                                in
                                  if ml <= 0.0 then ()
                                  else if ml <= bigMThreshold then
                                    if actOnZero then
                                      extraRowsRev := (addTermToList (#terms ic, z, ml), lo, Real.posInf) :: !extraRowsRev
                                    else
                                      extraRowsRev := (addTermToList (#terms ic, z, ~ml), lo - ml, Real.posInf) :: !extraRowsRev
                                  else needBranch := true
                                end
                            | NONE => needBranch := true
                          else ()
                      in
                        if !needBranch then branchIndsRev := ic :: !branchIndsRev else ()
                      end
                  end) allInds

              val branchInds = Vector.fromList (List.rev (!branchIndsRev))
              val numBranchInds = Vector.length branchInds
              val extraRows = List.rev (!extraRowsRev)
              val nExtra = List.length extraRows
              val mInit = mOrig + nExtra
              val () =
                if mInit > #maxCons lim then
                  E.fail (E.LimitExceeded, "MILP constraints with indicators exceed maxCons")
                else ()

              val initTripsRef = ref (C.sparseToTriplets aOrigCsr)
              val initRLoArr = RealArray.array (mInit, Real.negInf)
              val initRHiArr = RealArray.array (mInit, Real.posInf)
              val () =
                let fun cp i = if i >= mOrig then () else
                      (RealArray.update (initRLoArr, i, RealVector.sub (#rowLower prob, i));
                       RealArray.update (initRHiArr, i, RealVector.sub (#rowUpper prob, i));
                       cp (i + 1))
                in cp 0 end
              val () = C.listAppi (fn (idx, (terms, lo, hi)) =>
                let val r = mOrig + idx
                in
                  List.app (fn (j, v) => initTripsRef := (r, j, v) :: !initTripsRef) terms;
                  RealArray.update (initRLoArr, r, lo);
                  RealArray.update (initRHiArr, r, hi)
                end) extraRows

              val initA = SparseMat.toCsr (SparseMat.fromTriplets TensorDtype.f64 {
                rows = mInit, cols = n, entries = !initTripsRef
              })
              val initRLo = RealArray.vector initRLoArr
              val initRHi = RealArray.vector initRHiArr
              val tightened2 =
                if !indInfeas then NONE
                else tightenBounds (n, mInit, initA, initRLo, initRHi,
                                    RealArray.vector rootLoArr, RealArray.vector rootHiArr, kinds, tolFeas)
            in
              case tightened2 of
                NONE =>
                  {status = Infeasible, bestObj = sign * Real.posInf, bestBound = sign * Real.posInf,
                   gap = Real.posInf, x = C.zerosVec n, primalRes = 1.0,
                   nodesExplored = 1, cutsAdded = 0, lpIterations = 0}
              | SOME (rootLo, rootHi) =>
                  let
                    val bestIncObj = ref Real.posInf
                    val bestIncX = ref (NONE : RealVector.vector option)
                    val terminatedRef = ref false
                    val cutsAddedRef = ref 0
                    val globalVer = ref 0
                    val lazyConsRevRef = ref ([] : ((int * real) list * real * real) list)

                    val workARef = ref initA
                    val workRLoRef = ref initRLo
                    val workRHiRef = ref initRHi
                    val workTripsRef = ref (!initTripsRef)
                    val workMRef = ref mInit

                    fun evalFullPrimalRes (x : RealVector.vector, cLo : RealVector.vector, cHi : RealVector.vector) : real =
                      let
                        val ax = C.spmvSafe (#a prob, x)
                        fun vR (i, mx) =
                          if i >= mOrig then mx
                          else
                            let val v = RealVector.sub (ax, i)
                                val lo = RealVector.sub (#rowLower prob, i)
                                val hi = RealVector.sub (#rowUpper prob, i)
                            in vR (i + 1, Real.max (mx, rangeViolation (lo, hi, v))) end
                        fun vC (j, mx) =
                          if j >= n then mx
                          else
                            let val xj = RealVector.sub (x, j)
                                val lo = RealVector.sub (cLo, j)
                                val hi = RealVector.sub (cHi, j)
                                val di = if isDiscrete (Vector.sub (kinds, j)) then intViolation xj else 0.0
                            in vC (j + 1, Real.max (mx, Real.max (di, rangeViolation (lo, hi, xj)))) end
                        val vLazy = List.foldl (fn ((terms, lo, hi), mx) =>
                          Real.max (mx, rangeViolation (lo, hi, evalTerms (terms, x)))) 0.0 (!lazyConsRevRef)
                        val vInd = List.foldl (fn (ic, mx) =>
                          let val xz = RealVector.sub (x, #z ic)
                          in
                            if Real.abs (xz - #actVal ic) < 0.5 then
                              Real.max (mx, rangeViolation (#lower ic, #upper ic, evalTerms (#terms ic, x)))
                            else mx
                          end) 0.0 allInds
                        val vSos = List.foldl (fn (sc, mx) =>
                          Real.max (mx, sosViolation (sc, x, tolSos))) 0.0 allSos
                      in
                        Real.max (Real.max (vC (0, vR (0, 0.0)), vLazy), Real.max (vInd, vSos))
                      end

                    fun anyLinConViolated (cons : lin_con list, x : RealVector.vector) : bool =
                      List.exists (fn con =>
                        let val terms = coalesceTerms ("callback con", n, #coeffs con)
                        in rangeViolation (#lower con, #upper con, evalTerms (terms, x)) > tolFeas end) cons

                    (* Append globally valid linear constraints (lazy or user cuts) *)
                    fun addGlobalConstraints (isLazy : bool, cons : lin_con list) : bool =
                      if List.null cons then false
                      else
                        let
                          val nAdd = List.length cons
                          val curM = !workMRef
                          val () =
                            if curM + nAdd > #maxCons lim then
                              E.fail (E.LimitExceeded, "dynamic callback constraints exceed maxCons")
                            else ()
                          val parsed = List.map (fn con =>
                            let
                              val () = C.checkBoundPair ("callback " ^ #name con, #lower con, #upper con)
                              val terms = coalesceTerms ("callback " ^ #name con, n, #coeffs con)
                            in (terms, #lower con, #upper con) end) cons
                          val newRLo = RealArray.array (curM + nAdd, Real.negInf)
                          val newRHi = RealArray.array (curM + nAdd, Real.posInf)
                          val curRLo = !workRLoRef
                          val curRHi = !workRHiRef
                          val () =
                            let fun cp i = if i >= curM then () else
                                  (RealArray.update (newRLo, i, RealVector.sub (curRLo, i));
                                   RealArray.update (newRHi, i, RealVector.sub (curRHi, i));
                                   cp (i + 1))
                            in cp 0 end
                          val trips = ref (!workTripsRef)
                          val () = C.listAppi (fn (idx, (terms, lo, hi)) =>
                            let val r = curM + idx
                            in
                              List.app (fn (j, v) => trips := (r, j, v) :: !trips) terms;
                              RealArray.update (newRLo, r, lo);
                              RealArray.update (newRHi, r, hi)
                            end) parsed
                          val newA = SparseMat.toCsr (SparseMat.fromTriplets TensorDtype.f64 {
                            rows = curM + nAdd, cols = n, entries = !trips
                          })
                          val () = (
                            workARef := newA;
                            workRLoRef := RealArray.vector newRLo;
                            workRHiRef := RealArray.vector newRHi;
                            workTripsRef := !trips;
                            workMRef := curM + nAdd;
                            cutsAddedRef := !cutsAddedRef + nAdd;
                            globalVer := !globalVer + 1
                          )
                          val () =
                            if isLazy then
                              (lazyConsRevRef := parsed @ !lazyConsRevRef;
                               case !bestIncX of
                                 NONE => ()
                               | SOME xOld =>
                                   if anyLinConViolated (cons, xOld) then
                                     (bestIncX := NONE; bestIncObj := Real.posInf)
                                   else ())
                            else ()
                        in true end

                    fun emitIncumbentMessage (objUser : real) : unit =
                      case cbOpt of
                        NONE => ()
                      | SOME cb =>
                          (case cb (SolverMessage ("incumbent " ^ Real.toString objUser)) of
                             Terminate => terminatedRef := true
                           | _ => ())

                    fun handleFeasibleCandidate (xCand : RealVector.vector, allowCallback : bool, allowHintDepth : int)
                        : inc_result =
                      let
                        val xs = snapIntegers xCand
                        val viol = evalFullPrimalRes (xs, rootLo, rootHi)
                      in
                        if viol > tolFeas * 10.0 then IncNoImprove
                        else
                          let
                            val objMin = C.dot (cMin, xs) + offMin
                            val objUser = sign * objMin
                          in
                            if objMin >= !bestIncObj - 1.0e~10 then IncNoImprove
                            else
                              case (allowCallback, cbOpt) of
                                (true, SOME cb) =>
                                  (case cb (MipSolution {x = xs, objVal = objUser}) of
                                     Continue =>
                                       (bestIncObj := objMin; bestIncX := SOME xs;
                                        emitIncumbentMessage objUser; IncAccepted)
                                   | Terminate =>
                                       (bestIncObj := objMin; bestIncX := SOME xs;
                                        terminatedRef := true; IncAccepted)
                                   | AddHint h =>
                                       (bestIncObj := objMin; bestIncX := SOME xs;
                                        emitIncumbentMessage objUser;
                                        if allowHintDepth > 0 andalso RealVector.length h = n then
                                          ignore (handleFeasibleCandidate (h, true, allowHintDepth - 1))
                                        else ();
                                        IncAccepted)
                                   | AddUserCuts cons =>
                                       let
                                         val _ = addGlobalConstraints (false, cons)
                                       in
                                         if anyLinConViolated (cons, xs) then IncRejectedLazy
                                         else (bestIncObj := objMin; bestIncX := SOME xs;
                                               emitIncumbentMessage objUser; IncAccepted)
                                       end
                                   | AddLazyConstraints cons =>
                                       let
                                         val _ = addGlobalConstraints (true, cons)
                                       in
                                         if anyLinConViolated (cons, xs) then IncRejectedLazy
                                         else (bestIncObj := objMin; bestIncX := SOME xs;
                                               emitIncumbentMessage objUser; IncAccepted)
                                       end)
                              | _ =>
                                  (bestIncObj := objMin; bestIncX := SOME xs; IncAccepted)
                          end
                      end

                    fun tryRecordIncumbent (xCand : RealVector.vector) : bool =
                      case handleFeasibleCandidate (xCand, true, 1) of
                        IncAccepted => true
                      | _ => false

                    fun tryHintWithRepair (xHint : RealVector.vector, aMat : SparseMat.f64,
                                           rLo : RealVector.vector, rHi : RealVector.vector,
                                           cLo : RealVector.vector, cHi : RealVector.vector) : unit =
                      if RealVector.length xHint <> n then ()
                      else
                        let
                          fun allFin i =
                            if i >= n then true
                            else if Real.isFinite (RealVector.sub (xHint, i)) then allFin (i + 1)
                            else false
                        in
                          if not (allFin 0) then ()
                          else if tryRecordIncumbent xHint then ()
                          else if Vector.exists (fn k => k = Continuous) kinds then
                            let
                              val fixLo = RealVector.tabulate (n, fn j =>
                                if isDiscrete (Vector.sub (kinds, j)) then
                                  C.clamp (RealVector.sub (cLo, j), RealVector.sub (cHi, j),
                                           nearestInt (RealVector.sub (xHint, j)))
                                else RealVector.sub (cLo, j))
                              val fixHi = RealVector.tabulate (n, fn j =>
                                if isDiscrete (Vector.sub (kinds, j)) then
                                  C.clamp (RealVector.sub (cLo, j), RealVector.sub (cHi, j),
                                           nearestInt (RealVector.sub (xHint, j)))
                                else RealVector.sub (cHi, j))
                              val sol = runLp (aMat, rLo, rHi, fixLo, fixHi, cMin, SOME 200)
                            in
                              if #status sol = Optimal then ignore (tryRecordIncumbent (#x sol)) else ()
                            end
                          else ()
                        end

                    (* Primal heuristic: rounding + fix integers and solve continuous LP *)
                    fun tryRoundingHeuristic (aMat : SparseMat.f64, rLo : RealVector.vector, rHi : RealVector.vector,
                                              cLo : RealVector.vector, cHi : RealVector.vector, xLp : RealVector.vector) : unit =
                      if !terminatedRef then ()
                      else
                        let
                          val hasCont = Vector.exists (fn k => k = Continuous) kinds
                          fun testRounded (xRound : RealVector.vector) : unit =
                            if !terminatedRef then ()
                            else if tryRecordIncumbent xRound then ()
                            else if hasCont then
                              let
                                val fixLo = RealVector.tabulate (n, fn j =>
                                  if isDiscrete (Vector.sub (kinds, j)) then nearestInt (RealVector.sub (xRound, j))
                                  else RealVector.sub (cLo, j))
                                val fixHi = RealVector.tabulate (n, fn j =>
                                  if isDiscrete (Vector.sub (kinds, j)) then nearestInt (RealVector.sub (xRound, j))
                                  else RealVector.sub (cHi, j))
                                val sol = runLp (aMat, rLo, rHi, fixLo, fixHi, cMin, SOME 200)
                              in
                                if #status sol = Optimal then ignore (tryRecordIncumbent (#x sol)) else ()
                              end
                            else ()
                          val xNear = RealVector.tabulate (n, fn j =>
                            if isDiscrete (Vector.sub (kinds, j)) then
                              C.clamp (RealVector.sub (cLo, j), RealVector.sub (cHi, j), nearestInt (RealVector.sub (xLp, j)))
                            else RealVector.sub (xLp, j))
                          val xFloor = RealVector.tabulate (n, fn j =>
                            if isDiscrete (Vector.sub (kinds, j)) then
                              C.clamp (RealVector.sub (cLo, j), RealVector.sub (cHi, j), Real.realFloor (RealVector.sub (xLp, j)))
                            else RealVector.sub (xLp, j))
                          val xCeil = RealVector.tabulate (n, fn j =>
                            if isDiscrete (Vector.sub (kinds, j)) then
                              C.clamp (RealVector.sub (cLo, j), RealVector.sub (cHi, j), Real.realCeil (RealVector.sub (xLp, j)))
                            else RealVector.sub (xLp, j))
                        in
                          testRounded xNear;
                          testRounded xFloor;
                          testRounded xCeil
                        end

                    (* Feasibility pump heuristic on root LP (small bounded iterations) *)
                    fun tryFeasibilityPump (aMat : SparseMat.f64, rLo : RealVector.vector, rHi : RealVector.vector,
                                            cLo : RealVector.vector, cHi : RealVector.vector, x0 : RealVector.vector) : unit =
                      let
                        val nDisc = Vector.foldl (fn (k, a) => if isDiscrete k then a + 1 else a) 0 kinds
                      in
                        if !terminatedRef orelse nDisc = 0 orelse nDisc > 100 then ()
                        else
                          let
                            fun fpStep (it : int, xCur : RealVector.vector) : unit =
                              if it >= 6 orelse isSome (!bestIncX) orelse !terminatedRef then ()
                              else
                                let
                                  val xTilde = RealVector.tabulate (n, fn j =>
                                    if isDiscrete (Vector.sub (kinds, j)) then
                                      C.clamp (RealVector.sub (cLo, j), RealVector.sub (cHi, j), nearestInt (RealVector.sub (xCur, j)))
                                    else RealVector.sub (xCur, j))
                                in
                                  if tryRecordIncumbent xTilde then ()
                                  else
                                    let
                                      val cDist = RealVector.tabulate (n, fn j =>
                                        if not (isDiscrete (Vector.sub (kinds, j))) then 0.0
                                        else
                                          let val xtj = RealVector.sub (xTilde, j)
                                              val lj = RealVector.sub (cLo, j)
                                              val uj = RealVector.sub (cHi, j)
                                          in
                                            if Real.abs (xtj - lj) <= 1.0e~6 then 1.0
                                            else if Real.abs (xtj - uj) <= 1.0e~6 then ~1.0
                                            else if RealVector.sub (xCur, j) < xtj then ~1.0 else 1.0
                                          end)
                                      val sol = runLp (aMat, rLo, rHi, cLo, cHi, cDist, SOME 200)
                                    in
                                      if #status sol = Optimal then
                                        if List.null (fractionalVars (#x sol)) then ignore (tryRecordIncumbent (#x sol))
                                        else fpStep (it + 1, #x sol)
                                      else ()
                                    end
                                end
                          in fpStep (0, x0) end
                      end

                    (* Build node LP matrix by appending active branching indicator rows to global workA *)
                    fun buildNodeLp (activeInds : int list) : SparseMat.f64 * RealVector.vector * RealVector.vector =
                      if List.null activeInds then (!workARef, !workRLoRef, !workRHiRef)
                      else
                        let
                          val baseM = !workMRef
                          val nAct = List.length activeInds
                          val rLoArr = RealArray.array (baseM + nAct, Real.negInf)
                          val rHiArr = RealArray.array (baseM + nAct, Real.posInf)
                          val curRLo = !workRLoRef
                          val curRHi = !workRHiRef
                          val () =
                            let fun cp i = if i >= baseM then () else
                                  (RealArray.update (rLoArr, i, RealVector.sub (curRLo, i));
                                   RealArray.update (rHiArr, i, RealVector.sub (curRHi, i));
                                   cp (i + 1))
                            in cp 0 end
                          val trips = ref (!workTripsRef)
                          val () = C.listAppi (fn (idx, indIdx) =>
                            let val ic = Vector.sub (branchInds, indIdx)
                                val r = baseM + idx
                            in
                              List.app (fn (j, v) => trips := (r, j, v) :: !trips) (#terms ic);
                              RealArray.update (rLoArr, r, #lower ic);
                              RealArray.update (rHiArr, r, #upper ic)
                            end) activeInds
                          val aMat = SparseMat.toCsr (SparseMat.fromTriplets TensorDtype.f64 {
                            rows = baseM + nAct, cols = n, entries = !trips
                          })
                        in
                          (aMat, RealArray.vector rLoArr, RealArray.vector rHiArr)
                        end

                    (* Auto-activate any branching indicators whose indicator variable is already fixed to actVal *)
                    fun activateFixedIndicators (cLo : RealVector.vector, cHi : RealVector.vector,
                                                 activeInds : int list) : int list * bool =
                      let
                        fun loop (k, acc, added) =
                          if k >= numBranchInds then (acc, added)
                          else if listContains (acc, k) then loop (k + 1, acc, added)
                          else
                            let
                              val ic = Vector.sub (branchInds, k)
                              val z = #z ic
                              val actVal = #actVal ic
                              val lz = RealVector.sub (cLo, z)
                              val uz = RealVector.sub (cHi, z)
                            in
                              if Real.abs (lz - actVal) <= tolInt andalso Real.abs (uz - actVal) <= tolInt then
                                loop (k + 1, k :: acc, true)
                              else loop (k + 1, acc, added)
                            end
                      in loop (0, activeInds, false) end

                    fun tightenNode (cLo0 : RealVector.vector, cHi0 : RealVector.vector,
                                     activeInds0 : int list, pass : int)
                        : (RealVector.vector * RealVector.vector * int list) option =
                      let
                        val (act1, _) = activateFixedIndicators (cLo0, cHi0, activeInds0)
                        val (nodeA, nodeRLo, nodeRHi) = buildNodeLp act1
                        val nodeM = SparseMat.rows nodeA
                      in
                        case tightenBounds (n, nodeM, nodeA, nodeRLo, nodeRHi, cLo0, cHi0, kinds, tolFeas) of
                          NONE => NONE
                        | SOME (cLo1, cHi1) =>
                            let val (act2, added) = activateFixedIndicators (cLo1, cHi1, act1)
                            in
                              if added andalso pass < 4 then tightenNode (cLo1, cHi1, act2, pass + 1)
                              else SOME (cLo1, cHi1, act2)
                            end
                      end

                    (* Find first unactivated branching indicator violated at x *)
                    fun findViolatedIndicator (x : RealVector.vector, activeInds : int list) : int option =
                      let
                        fun loop k =
                          if k >= numBranchInds then NONE
                          else if listContains (activeInds, k) then loop (k + 1)
                          else
                            let
                              val ic = Vector.sub (branchInds, k)
                              val xz = RealVector.sub (x, #z ic)
                            in
                              if Real.abs (xz - #actVal ic) <= tolInt andalso
                                 rangeViolation (#lower ic, #upper ic, evalTerms (#terms ic, x)) > tolFeas then
                                SOME k
                              else loop (k + 1)
                            end
                      in loop 0 end

                    (* Find any unfixed branching indicator (used when LP is Unbounded/InfeasibleOrUnbounded) *)
                    fun findUnfixedIndicator (cLo : RealVector.vector, cHi : RealVector.vector,
                                              activeInds : int list) : int option =
                      let
                        fun loop k =
                          if k >= numBranchInds then NONE
                          else if listContains (activeInds, k) then loop (k + 1)
                          else
                            let
                              val ic = Vector.sub (branchInds, k)
                              val z = #z ic
                              val lz = RealVector.sub (cLo, z)
                              val uz = RealVector.sub (cHi, z)
                            in
                              if uz - lz > tolInt then SOME k else loop (k + 1)
                            end
                      in loop 0 end

                    (* Root Cutting Plane Loop (GMI, MIR, Knapsack Cover) *)
                    fun rootCutLoop (round : int) : unit =
                      let
                        val curA = !workARef
                        val curRLo = !workRLoRef
                        val curRHi = !workRHiRef
                        val curM = !workMRef
                        val sol = runLp (curA, curRLo, curRHi, rootLo, rootHi, cMin, NONE)
                      in
                        if #status sol <> Optimal then ()
                        else
                          let
                            val fracs = fractionalVars (#x sol)
                          in
                            if List.null fracs orelse not (#enableCuts opts)
                               orelse round >= #maxCutRounds opts orelse curM + 16 > #maxCons lim then ()
                            else
                              let
                                val curACsr = SparseMat.toCsr curA
                                val gmiCuts = generateGmiCuts (n, curM, curACsr, curRLo, curRHi, rootLo, rootHi, kinds, sol, tolInt)
                                val covMirCuts =
                                  if round = 0 then
                                    generateCoverAndMirCuts (n, mOrig, aOrigCsr, #rowLower prob, #rowUpper prob, rootLo, rootHi, kinds, #x sol)
                                  else []
                                val newCuts = gmiCuts @ covMirCuts
                                val nNew = List.length newCuts
                              in
                                if nNew = 0 orelse curM + nNew > #maxCons lim then ()
                                else
                                  let
                                    val addedTrips = ref (!workTripsRef)
                                    val rLoNew = RealArray.array (curM + nNew, Real.negInf)
                                    val rHiNew = RealArray.array (curM + nNew, Real.posInf)
                                    val () =
                                      let fun cp i = if i >= curM then () else
                                            (RealArray.update (rLoNew, i, RealVector.sub (curRLo, i));
                                             RealArray.update (rHiNew, i, RealVector.sub (curRHi, i)); cp (i + 1))
                                      in cp 0 end
                                    val () = C.listAppi (fn (idx, (coeffs, rhs)) =>
                                      let val r = curM + idx
                                      in
                                        List.app (fn (j, v) => addedTrips := (r, j, v) :: !addedTrips) coeffs;
                                        RealArray.update (rLoNew, r, rhs);
                                        RealArray.update (rHiNew, r, Real.posInf)
                                      end) newCuts
                                    val aNext = SparseMat.toCsr (SparseMat.fromTriplets TensorDtype.f64 {
                                      rows = curM + nNew, cols = n, entries = !addedTrips
                                    })
                                    val () = (
                                      workARef := aNext;
                                      workRLoRef := RealArray.vector rLoNew;
                                      workRHiRef := RealArray.vector rHiNew;
                                      workTripsRef := !addedTrips;
                                      workMRef := curM + nNew;
                                      cutsAddedRef := !cutsAddedRef + nNew;
                                      globalVer := !globalVer + 1
                                    )
                                  in
                                    rootCutLoop (round + 1)
                                  end
                              end
                          end
                      end

                    (* Run root cutting planes if discrete vars present and cuts enabled *)
                    val () =
                      if #enableCuts opts andalso #maxCutRounds opts > 0 andalso Vector.exists isDiscrete kinds then
                        rootCutLoop 0
                      else ()

                    (* Test user primal hint at root if provided *)
                    val () =
                      case hintOpt of
                        NONE => ()
                      | SOME xh => tryHintWithRepair (xh, !workARef, !workRLoRef, !workRHiRef, rootLo, rootHi)

                    (* Unified node LP evaluation with callbacks, lazy re-solve, indicators, and SOS *)
                    fun solveNodeWithCallbacks (cLo0 : RealVector.vector, cHi0 : RealVector.vector,
                                                activeInds0 : int list, depth : int, cutRound : int)
                        : node_outcome =
                      if !terminatedRef then NodePruned
                      else
                        case tightenNode (cLo0, cHi0, activeInds0, 0) of
                          NONE => NodePruned
                        | SOME (cLo, cHi, actInds) =>
                            let
                              val (nodeA, nodeRLo, nodeRHi) = buildNodeLp actInds
                              val sol = runLp (nodeA, nodeRLo, nodeRHi, cLo, cHi, cMin, NONE)
                            in
                              case #status sol of
                                Infeasible => NodePruned
                              | Unbounded =>
                                  (case findUnfixedIndicator (cLo, cHi, actInds) of
                                     SOME k =>
                                       NodeBranchIndicator {
                                         indIdx = k, bound = Real.negInf, depth = depth,
                                         colLo = cLo, colHi = cHi, activeInds = actInds, ver = !globalVer
                                       }
                                   | NONE => NodeUnbounded)
                              | InfeasibleOrUnbounded =>
                                  (case findUnfixedIndicator (cLo, cHi, actInds) of
                                     SOME k =>
                                       NodeBranchIndicator {
                                         indIdx = k, bound = Real.negInf, depth = depth,
                                         colLo = cLo, colHi = cHi, activeInds = actInds, ver = !globalVer
                                       }
                                   | NONE =>
                                       let
                                         val fSol = runLp (nodeA, nodeRLo, nodeRHi, cLo, cHi, C.zerosVec n, NONE)
                                       in
                                         if #status fSol = Optimal then NodeUnbounded else NodePruned
                                       end)
                              | Optimal =>
                                  let
                                    val bnd = #objVal sol
                                  in
                                    if bnd >= !bestIncObj - #tolAbsGap opts
                                       orelse (Real.isFinite (!bestIncObj) andalso relGap (!bestIncObj, bnd) <= #tolGap opts) then
                                      NodePruned
                                    else
                                      let
                                        (* Invoke MipNode callback if registered *)
                                        val reSolveFromNode = ref false
                                        val () =
                                          case cbOpt of
                                            NONE => ()
                                          | SOME cb =>
                                              (case cb (MipNode {xRelax = #x sol, bound = sign * bnd, depth = depth}) of
                                                 Continue => ()
                                               | Terminate => terminatedRef := true
                                               | AddHint h =>
                                                   tryHintWithRepair (h, nodeA, nodeRLo, nodeRHi, cLo, cHi)
                                               | AddUserCuts cons =>
                                                   if addGlobalConstraints (false, cons)
                                                      andalso anyLinConViolated (cons, #x sol)
                                                      andalso cutRound < 32 then
                                                     reSolveFromNode := true
                                                   else ()
                                               | AddLazyConstraints cons =>
                                                   if addGlobalConstraints (true, cons)
                                                      andalso anyLinConViolated (cons, #x sol)
                                                      andalso cutRound < 32 then
                                                     reSolveFromNode := true
                                                   else ())
                                      in
                                        if !terminatedRef then NodePruned
                                        else if !reSolveFromNode then
                                          solveNodeWithCallbacks (cLo, cHi, actInds, depth, cutRound + 1)
                                        else if bnd >= !bestIncObj - #tolAbsGap opts
                                                orelse (Real.isFinite (!bestIncObj) andalso relGap (!bestIncObj, bnd) <= #tolGap opts) then
                                          NodePruned
                                        else
                                          case findViolatedIndicator (#x sol, actInds) of
                                            SOME k =>
                                              NodeBranchIndicator {
                                                indIdx = k, bound = bnd, depth = depth,
                                                colLo = cLo, colHi = cHi, activeInds = actInds, ver = !globalVer
                                              }
                                          | NONE =>
                                              (case findSosBranch (allSos, #x sol, tolSos) of
                                                 SOME (lFix, rFix) =>
                                                   NodeBranchSos {
                                                     leftFix = lFix, rightFix = rFix, bound = bnd, depth = depth,
                                                     colLo = cLo, colHi = cHi, activeInds = actInds, ver = !globalVer
                                                   }
                                               | NONE =>
                                                   let val fracs = fractionalVars (#x sol)
                                                   in
                                                     if List.null fracs then
                                                       (case handleFeasibleCandidate (#x sol, true, 1) of
                                                          IncRejectedLazy =>
                                                            if cutRound < 64 then
                                                              solveNodeWithCallbacks (cLo, cHi, actInds, depth, cutRound + 1)
                                                            else NodePruned
                                                        | _ => NodePruned)
                                                     else
                                                       (if #enableHeuristics opts andalso depth <= 4 andalso not (isSome (!bestIncX)) then
                                                          tryRoundingHeuristic (nodeA, nodeRLo, nodeRHi, cLo, cHi, #x sol)
                                                        else ();
                                                        if !terminatedRef
                                                           orelse bnd >= !bestIncObj - #tolAbsGap opts
                                                           orelse (Real.isFinite (!bestIncObj) andalso relGap (!bestIncObj, bnd) <= #tolGap opts) then
                                                          NodePruned
                                                        else
                                                          NodeBranchVar {
                                                            sol = sol, bound = bnd, depth = depth,
                                                            colLo = cLo, colHi = cHi, activeInds = actInds, ver = !globalVer
                                                          })
                                                   end)
                                      end
                                  end
                              | _ => NodePruned
                            end

                    val rootOutcome = solveNodeWithCallbacks (rootLo, rootHi, [], 0, 0)
                  in
                    case rootOutcome of
                      NodeUnbounded =>
                        {status = Unbounded, bestObj = sign * Real.negInf, bestBound = sign * Real.negInf,
                         gap = Real.posInf, x = C.zerosVec n, primalRes = 0.0,
                         nodesExplored = 1, cutsAdded = !cutsAddedRef, lpIterations = !lpIterTotal}
                    | NodePruned =>
                        (case !bestIncX of
                           SOME xOut =>
                             let
                               val objOut = sign * (!bestIncObj)
                               val st = if !terminatedRef then Suboptimal else Optimal
                             in
                               {status = st, bestObj = objOut, bestBound = objOut, gap = 0.0,
                                x = xOut, primalRes = evalFullPrimalRes (xOut, rootLo, rootHi),
                                nodesExplored = 1, cutsAdded = !cutsAddedRef, lpIterations = !lpIterTotal}
                             end
                         | NONE =>
                             let val st = if !terminatedRef then MaxNodes else Infeasible
                             in
                               {status = st, bestObj = sign * Real.posInf, bestBound = sign * Real.posInf,
                                gap = Real.posInf, x = C.zerosVec n, primalRes = 1.0,
                                nodesExplored = 1, cutsAdded = !cutsAddedRef, lpIterations = !lpIterTotal}
                             end)
                    | _ =>
                        let
                          val rootBound = outcomeBound rootOutcome
                          val () =
                            if #enableHeuristics opts andalso not (isSome (!bestIncX)) andalso not (!terminatedRef) then
                              (case rootOutcome of
                                 NodeBranchVar r =>
                                   let val (nA, nRL, nRH) = buildNodeLp (#activeInds r)
                                   in tryFeasibilityPump (nA, nRL, nRH, #colLo r, #colHi r, #x (#sol r)) end
                               | _ => ())
                            else ()

                          (* Pseudocost tables for down/up branching *)
                          val pcDownSum = RealArray.array (n, 0.0)
                          val pcDownCnt = Array.array (n, 0)
                          val pcUpSum = RealArray.array (n, 0.0)
                          val pcUpCnt = Array.array (n, 0)

                          fun avgPc (sumA, cntA, j) =
                            let val c = Array.sub (cntA, j)
                            in if c = 0 then 1.0 else RealArray.sub (sumA, j) / Real.fromInt c end

                          fun updatePc (j : int, isDown : bool, frac : real, deltaObj : real) : unit =
                            let val gain = Real.max (0.0, deltaObj) / Real.max (1.0e~6, frac)
                            in
                              if isDown then
                                (RealArray.update (pcDownSum, j, RealArray.sub (pcDownSum, j) + gain);
                                 Array.update (pcDownCnt, j, Array.sub (pcDownCnt, j) + 1))
                              else
                                (RealArray.update (pcUpSum, j, RealArray.sub (pcUpSum, j) + gain);
                                 Array.update (pcUpCnt, j, Array.sub (pcUpCnt, j) + 1))
                            end

                          fun setVecIdx (v : RealVector.vector, idx : int, value : real) : RealVector.vector =
                            RealVector.tabulate (RealVector.length v, fn i => if i = idx then value else RealVector.sub (v, i))

                          fun fixVarsToZero (cLo : RealVector.vector, cHi : RealVector.vector, vars : int list)
                              : RealVector.vector * RealVector.vector =
                            let
                              val loA = C.vecToArr cLo
                              val hiA = C.vecToArr cHi
                              val () = List.app (fn j =>
                                (RealArray.update (loA, j, Real.max (RealArray.sub (loA, j), 0.0));
                                 RealArray.update (hiA, j, Real.min (RealArray.sub (hiA, j), 0.0)))) vars
                            in (RealArray.vector loA, RealArray.vector hiA) end

                          (* Choose branching variable using PseudocostStrong / StrongBranch / MostFractional *)
                          fun chooseBranchVar (nodeA : SparseMat.f64, nodeRLo : RealVector.vector, nodeRHi : RealVector.vector,
                                               nodeLo : RealVector.vector, nodeHi : RealVector.vector,
                                               xLp : RealVector.vector, parentObj : real,
                                               fracs : (int * real) list, depth : int) : int =
                            let
                              val byFrac = ListSort.sort (fn ((_, f1), (_, f2)) => Real.compare (f2, f1)) fracs
                              fun prodScore (dDown, dUp) =
                                Real.max (dDown, 1.0e~6) * Real.max (dUp, 1.0e~6)
                            in
                              case #branchRule opts of
                                MostFractional => #1 (hd byFrac)
                              | rule =>
                                  let
                                    val doStrong =
                                      (rule = StrongBranch) orelse
                                      (depth <= 3 andalso List.exists (fn (j, _) => Array.sub (pcDownCnt, j) = 0 orelse Array.sub (pcUpCnt, j) = 0) byFrac)
                                  in
                                    if doStrong then
                                      let
                                        val cands = List.take (byFrac, Int.min (5, List.length byFrac))
                                        fun evalCand (j, _) =
                                          let
                                            val xj = RealVector.sub (xLp, j)
                                            val fl = Real.realFloor xj
                                            val cl = Real.realCeil xj
                                            val fDown = xj - fl
                                            val fUp = cl - xj
                                            val sDown = runLp (nodeA, nodeRLo, nodeRHi, nodeLo, setVecIdx (nodeHi, j, fl), cMin, SOME 60)
                                            val sUp = runLp (nodeA, nodeRLo, nodeRHi, setVecIdx (nodeLo, j, cl), nodeHi, cMin, SOME 60)
                                            val dDown = if #status sDown = Infeasible then 1.0e6 else Real.max (0.0, #objVal sDown - parentObj)
                                            val dUp = if #status sUp = Infeasible then 1.0e6 else Real.max (0.0, #objVal sUp - parentObj)
                                            val () =
                                              if #status sDown = Optimal then updatePc (j, true, fDown, dDown) else ()
                                            val () =
                                              if #status sUp = Optimal then updatePc (j, false, fUp, dUp) else ()
                                          in (j, prodScore (dDown, dUp)) end
                                        val scored = List.map evalCand cands
                                        val best = List.foldl (fn ((j, s), (bj, bs)) => if s > bs then (j, s) else (bj, bs)) (hd scored) (tl scored)
                                      in #1 best end
                                    else
                                      let
                                        fun scorePc (j, _) =
                                          let
                                            val xj = RealVector.sub (xLp, j)
                                            val fDown = xj - Real.realFloor xj
                                            val fUp = Real.realCeil xj - xj
                                            val estDown = fDown * avgPc (pcDownSum, pcDownCnt, j)
                                            val estUp = fUp * avgPc (pcUpSum, pcUpCnt, j)
                                          in (j, prodScore (estDown, estUp)) end
                                        val scored = List.map scorePc fracs
                                        val best = List.foldl (fn ((j, s), (bj, bs)) => if s > bs then (j, s) else (bj, bs)) (hd scored) (tl scored)
                                      in #1 best end
                                  end
                            end

                          val nodesExplored = ref 1

                          fun curTreeBound (pq : heap, diveOpt : (node_outcome * int) option) : real =
                            case (hPeekBound pq, diveOpt) of
                              (SOME b1, SOME (out, _)) => Real.min (b1, outcomeBound out)
                            | (SOME b1, NONE) => b1
                            | (NONE, SOME (out, _)) => outcomeBound out
                            | (NONE, NONE) => if Real.isFinite (!bestIncObj) then !bestIncObj else rootBound

                          (* Branch-and-bound main loop: best-bound heap + short diving *)
                          fun bbLoop (pq : heap, diveOpt : (node_outcome * int) option) : status * real =
                            if !terminatedRef then
                              let val cb = curTreeBound (pq, diveOpt)
                              in
                                if gapClosed (!bestIncObj, cb) then (Optimal, !bestIncObj)
                                else if isSome (!bestIncX) then (Suboptimal, cb)
                                else (MaxNodes, cb)
                              end
                            else if gapClosed (!bestIncObj, Option.getOpt (hPeekBound pq, !bestIncObj))
                                    andalso not (isSome diveOpt) then
                              (Optimal, !bestIncObj)
                            else if !nodesExplored >= maxNodes then
                              (MaxNodes, curTreeBound (pq, diveOpt))
                            else
                              let
                                fun popNext q =
                                  case hPop q of
                                    NONE => NONE
                                  | SOME (topNd, q') =>
                                      if #bound topNd >= !bestIncObj - #tolAbsGap opts
                                         orelse (Real.isFinite (!bestIncObj) andalso relGap (!bestIncObj, #bound topNd) <= #tolGap opts) then
                                        NONE
                                      else
                                        (case solveNodeWithCallbacks (#colLo topNd, #colHi topNd, #activeInds topNd, #depth topNd, 0) of
                                           NodePruned => if !terminatedRef then NONE else popNext q'
                                         | NodeUnbounded => SOME (NodeUnbounded, q', 0)
                                         | out => SOME (out, q', 4))

                                val nextStep : (node_outcome * heap * int) option =
                                  case diveOpt of
                                    SOME (out, dRem) =>
                                      let val bnd = outcomeBound out
                                      in
                                        if bnd >= !bestIncObj - #tolAbsGap opts
                                           orelse (Real.isFinite (!bestIncObj) andalso relGap (!bestIncObj, bnd) <= #tolGap opts) then
                                          popNext pq
                                        else if outcomeVer out <> !globalVer then
                                          let val nd = outcomeToBbNode out
                                          in
                                            case solveNodeWithCallbacks (#colLo nd, #colHi nd, #activeInds nd, #depth nd, 0) of
                                              NodePruned => if !terminatedRef then NONE else popNext pq
                                            | NodeUnbounded => SOME (NodeUnbounded, pq, 0)
                                            | out' => SOME (out', pq, dRem)
                                          end
                                        else SOME (out, pq, dRem)
                                      end
                                  | NONE => popNext pq
                              in
                                case nextStep of
                                  NONE =>
                                    if !terminatedRef then
                                      let val cb = curTreeBound (pq, NONE)
                                      in if isSome (!bestIncX) then (Suboptimal, cb) else (MaxNodes, cb) end
                                    else if isSome (!bestIncX) then (Optimal, !bestIncObj)
                                    else (Infeasible, Real.posInf)
                                | SOME (NodeUnbounded, _, _) => (Unbounded, Real.negInf)
                                | SOME (NodePruned, pqRest, _) => bbLoop (pqRest, NONE)
                                | SOME (out, pqRest, diveRem) =>
                                    let
                                      val (c1Spec, c2Spec) =
                                        case out of
                                          NodeBranchIndicator r =>
                                            let
                                              val ic = Vector.sub (branchInds, #indIdx r)
                                              val z = #z ic
                                              val act = #actVal ic
                                              val inact = #inactVal ic
                                              val d1 = #depth r + 1
                                            in
                                              ((setVecIdx (#colLo r, z, act), setVecIdx (#colHi r, z, act),
                                                #indIdx r :: #activeInds r, d1, NONE),
                                               (setVecIdx (#colLo r, z, inact), setVecIdx (#colHi r, z, inact),
                                                #activeInds r, d1, NONE))
                                            end
                                        | NodeBranchSos r =>
                                            let
                                              val (lo1, hi1) = fixVarsToZero (#colLo r, #colHi r, #leftFix r)
                                              val (lo2, hi2) = fixVarsToZero (#colLo r, #colHi r, #rightFix r)
                                              val d1 = #depth r + 1
                                            in
                                              ((lo1, hi1, #activeInds r, d1, NONE),
                                               (lo2, hi2, #activeInds r, d1, NONE))
                                            end
                                        | NodeBranchVar r =>
                                            let
                                              val (nA, nRL, nRH) = buildNodeLp (#activeInds r)
                                              val fracs = fractionalVars (#x (#sol r))
                                              val jBr = chooseBranchVar (nA, nRL, nRH, #colLo r, #colHi r,
                                                                         #x (#sol r), #bound r, fracs, #depth r)
                                              val xj = RealVector.sub (#x (#sol r), jBr)
                                              val fl = Real.realFloor xj
                                              val cl = Real.realCeil xj
                                              val d1 = #depth r + 1
                                            in
                                              ((#colLo r, setVecIdx (#colHi r, jBr, fl), #activeInds r, d1,
                                                SOME (jBr, true, xj - fl, #bound r)),
                                               (setVecIdx (#colLo r, jBr, cl), #colHi r, #activeInds r, d1,
                                                SOME (jBr, false, cl - xj, #bound r)))
                                            end
                                        | _ =>
                                            ((rootLo, rootHi, [], 1, NONE), (rootLo, rootHi, [], 1, NONE))

                                      fun evalChildSpec (cLo, cHi, actInds, dep, pcOpt) : node_outcome =
                                        let
                                          val () = nodesExplored := !nodesExplored + 1
                                          val res = solveNodeWithCallbacks (cLo, cHi, actInds, dep, 0)
                                          val () =
                                            case (pcOpt, res) of
                                              (SOME (j, isDown, frac, parentObj), NodeBranchVar r) =>
                                                updatePc (j, isDown, frac, #bound r - parentObj)
                                            | _ => ()
                                        in res end

                                      val res1 = evalChildSpec c1Spec
                                      val res2 =
                                        if !terminatedRef orelse !nodesExplored >= maxNodes then NodePruned
                                        else evalChildSpec c2Spec
                                    in
                                      case (res1, res2) of
                                        (NodeUnbounded, _) => (Unbounded, Real.negInf)
                                      | (_, NodeUnbounded) => (Unbounded, Real.negInf)
                                      | (NodePruned, NodePruned) => bbLoop (pqRest, NONE)
                                      | (o1, NodePruned) =>
                                          if diveRem > 0 then bbLoop (pqRest, SOME (o1, diveRem - 1))
                                          else bbLoop (hPush (outcomeToBbNode o1, pqRest), NONE)
                                      | (NodePruned, o2) =>
                                          if diveRem > 0 then bbLoop (pqRest, SOME (o2, diveRem - 1))
                                          else bbLoop (hPush (outcomeToBbNode o2, pqRest), NONE)
                                      | (o1, o2) =>
                                          if diveRem > 0 then
                                            if outcomeBound o1 <= outcomeBound o2 then
                                              bbLoop (hPush (outcomeToBbNode o2, pqRest), SOME (o1, diveRem - 1))
                                            else
                                              bbLoop (hPush (outcomeToBbNode o1, pqRest), SOME (o2, diveRem - 1))
                                          else
                                            bbLoop (hPush (outcomeToBbNode o1, hPush (outcomeToBbNode o2, pqRest)), NONE)
                                    end
                              end

                          val (st, finalBndMin) =
                            if !terminatedRef then
                              if gapClosed (!bestIncObj, rootBound) then (Optimal, !bestIncObj)
                              else if isSome (!bestIncX) then (Suboptimal, rootBound)
                              else (MaxNodes, rootBound)
                            else if gapClosed (!bestIncObj, rootBound) then (Optimal, !bestIncObj)
                            else bbLoop (HEmpty, SOME (rootOutcome, 4))

                          val (xFinal, bestObjMin, pRes) =
                            case !bestIncX of
                              SOME x => (x, !bestIncObj, evalFullPrimalRes (x, rootLo, rootHi))
                            | NONE => (C.zerosVec n, Real.posInf, 1.0)
                          val gOut = relGap (bestObjMin, finalBndMin)
                        in
                          {status = st,
                           bestObj = if Real.isFinite bestObjMin then sign * bestObjMin else sign * Real.posInf,
                           bestBound = if Real.isFinite finalBndMin then sign * finalBndMin else sign * Real.posInf,
                           gap = if st = Optimal then 0.0 else gOut,
                           x = xFinal,
                           primalRes = pRes,
                           nodesExplored = !nodesExplored,
                           cutsAdded = !cutsAddedRef,
                           lpIterations = !lpIterTotal}
                        end
                  end
            end
    end

  fun solve (opts : options) (prob : problem) : solution =
    solveExtended opts {
      base = prob,
      indicators = [],
      sos1 = [],
      sos2 = [],
      hint = NONE,
      callback = NONE
    }
end
