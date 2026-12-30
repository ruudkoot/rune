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
    colHi : RealVector.vector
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
     Main Branch-and-Cut MILP Solver
     ================================================================ *)

  fun solve (opts : options) (prob : problem) : solution =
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

      val sign = case #sense prob of Minimize => 1.0 | Maximize => ~1.0
      val cMin = if Real.== (sign, 1.0) then #c prob else RealVector.map (fn v => ~v) (#c prob)
      val offMin = sign * (#objOffset prob)
      val kinds = #varKinds prob
      val tolInt = #tolInt opts
      val tolFeas = #tolFeas opts
      val maxNodes = Int.min (#maxNodes opts, #maxBbNodes lim)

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

      fun evalOrigPrimalRes (x : RealVector.vector, cLo : RealVector.vector, cHi : RealVector.vector) : real =
        let
          val ax = C.spmvSafe (#a prob, x)
          fun vR (i, mx) =
            if i >= mOrig then mx
            else
              let val v = RealVector.sub (ax, i)
                  val lo = RealVector.sub (#rowLower prob, i)
                  val hi = RealVector.sub (#rowUpper prob, i)
                  val d1 = if Real.isFinite lo then Real.max (0.0, lo - v) else 0.0
                  val d2 = if Real.isFinite hi then Real.max (0.0, v - hi) else 0.0
              in vR (i + 1, Real.max (mx, Real.max (d1, d2))) end
          fun vC (j, mx) =
            if j >= n then mx
            else
              let val xj = RealVector.sub (x, j)
                  val lo = RealVector.sub (cLo, j)
                  val hi = RealVector.sub (cHi, j)
                  val d1 = if Real.isFinite lo then Real.max (0.0, lo - xj) else 0.0
                  val d2 = if Real.isFinite hi then Real.max (0.0, xj - hi) else 0.0
                  val di = if isDiscrete (Vector.sub (kinds, j)) then intViolation xj else 0.0
              in vC (j + 1, Real.max (mx, Real.max (di, Real.max (d1, d2)))) end
        in vC (0, vR (0, 0.0)) end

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
        {status = Optimal, bestObj = #objOffset prob, bestBound = #objOffset prob, gap = 0.0,
         x = C.zerosVec 0, primalRes = 0.0, nodesExplored = 1, cutsAdded = 0, lpIterations = 0}
      else
        case tightenBounds (n, mOrig, aOrigCsr, #rowLower prob, #rowUpper prob,
                            #colLower prob, #colUpper prob, kinds, tolFeas) of
          NONE =>
            {status = Infeasible, bestObj = sign * Real.posInf, bestBound = sign * Real.posInf,
             gap = Real.posInf, x = C.zerosVec n, primalRes = 1.0,
             nodesExplored = 1, cutsAdded = 0, lpIterations = 0}
        | SOME (rootLo, rootHi) =>
            let
              val bestIncObj = ref Real.posInf
              val bestIncX = ref (NONE : RealVector.vector option)

              fun tryRecordIncumbent (xCand : RealVector.vector) : bool =
                let
                  val xs = snapIntegers xCand
                  val viol = evalOrigPrimalRes (xs, rootLo, rootHi)
                in
                  if viol <= tolFeas * 10.0 then
                    let val obj = C.dot (cMin, xs) + offMin
                    in
                      if obj < !bestIncObj - 1.0e~10 then
                        (bestIncObj := obj; bestIncX := SOME xs; true)
                      else false
                    end
                  else false
                end

              (* Primal heuristic: rounding + fix integers and solve continuous LP *)
              fun tryRoundingHeuristic (aMat : SparseMat.f64, rLo : RealVector.vector, rHi : RealVector.vector,
                                        cLo : RealVector.vector, cHi : RealVector.vector, xLp : RealVector.vector) : unit =
                let
                  val hasCont = Vector.exists (fn k => k = Continuous) kinds
                  fun testRounded (xRound : RealVector.vector) : unit =
                    if tryRecordIncumbent xRound then ()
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
                  if nDisc = 0 orelse nDisc > 100 then ()
                  else
                    let
                      fun fpStep (it : int, xCur : RealVector.vector) : unit =
                        if it >= 6 orelse isSome (!bestIncX) then ()
                        else
                          let
                            val xTilde = RealVector.tabulate (n, fn j =>
                              if isDiscrete (Vector.sub (kinds, j)) then
                                C.clamp (RealVector.sub (cLo, j), RealVector.sub (cHi, j), nearestInt (RealVector.sub (xCur, j)))
                              else RealVector.sub (xCur, j))
                          in
                            if tryRecordIncumbent xTilde then ()
                            else
                              (* Minimize sum_{j in I, xTilde=lo} x_j - sum_{j in I, xTilde=hi} x_j *)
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

              (* Root LP + Cutting Plane Loop *)
              val origTrips = C.sparseToTriplets aOrigCsr
              val cutsAddedRef = ref 0

              fun rootCutLoop (round : int, curA : SparseMat.f64,
                               curRLo : RealVector.vector, curRHi : RealVector.vector,
                               allTrips : (int * int * real) list, curM : int)
                  : OptLp.solution * SparseMat.f64 * RealVector.vector * RealVector.vector =
                let
                  val sol = runLp (curA, curRLo, curRHi, rootLo, rootHi, cMin, NONE)
                in
                  if #status sol <> Optimal then (sol, curA, curRLo, curRHi)
                  else
                    let
                      val fracs = fractionalVars (#x sol)
                    in
                      if List.null fracs then
                        (ignore (tryRecordIncumbent (#x sol)); (sol, curA, curRLo, curRHi))
                      else if not (#enableCuts opts) orelse round >= #maxCutRounds opts orelse curM + 16 > #maxCons lim then
                        (sol, curA, curRLo, curRHi)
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
                          if nNew = 0 orelse curM + nNew > #maxCons lim then (sol, curA, curRLo, curRHi)
                          else
                            let
                              val addedTrips = ref allTrips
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
                              val aNext = SparseMat.fromTriplets TensorDtype.f64 {
                                rows = curM + nNew, cols = n, entries = !addedTrips
                              }
                              val () = cutsAddedRef := !cutsAddedRef + nNew
                            in
                              rootCutLoop (round + 1, aNext, RealArray.vector rLoNew, RealArray.vector rHiNew,
                                           !addedTrips, curM + nNew)
                            end
                        end
                    end
                end

              val (rootSol, workA, workRLo, workRHi) =
                rootCutLoop (0, aOrigCsr, #rowLower prob, #rowUpper prob, origTrips, mOrig)
              val workACsr = SparseMat.toCsr workA
              val workM = SparseMat.rows workACsr
            in
              case #status rootSol of
                Infeasible =>
                  {status = Infeasible, bestObj = sign * Real.posInf, bestBound = sign * Real.posInf,
                   gap = Real.posInf, x = C.zerosVec n, primalRes = 1.0,
                   nodesExplored = 1, cutsAdded = !cutsAddedRef, lpIterations = !lpIterTotal}
              | Unbounded =>
                  {status = Unbounded, bestObj = sign * Real.negInf, bestBound = sign * Real.negInf,
                   gap = Real.posInf, x = C.zerosVec n, primalRes = 0.0,
                   nodesExplored = 1, cutsAdded = !cutsAddedRef, lpIterations = !lpIterTotal}
              | InfeasibleOrUnbounded =>
                  {status = InfeasibleOrUnbounded, bestObj = sign * Real.posInf, bestBound = sign * Real.negInf,
                   gap = Real.posInf, x = C.zerosVec n, primalRes = 1.0,
                   nodesExplored = 1, cutsAdded = !cutsAddedRef, lpIterations = !lpIterTotal}
              | _ =>
                  let
                    val rootFracs = fractionalVars (#x rootSol)
                    val rootBound = #objVal rootSol
                  in
                    if List.null rootFracs then
                      let
                        val () = ignore (tryRecordIncumbent (#x rootSol))
                        val xOut = Option.getOpt (!bestIncX, snapIntegers (#x rootSol))
                        val objOut = sign * (C.dot (cMin, xOut) + offMin)
                      in
                        {status = Optimal, bestObj = objOut, bestBound = objOut, gap = 0.0,
                         x = xOut, primalRes = evalOrigPrimalRes (xOut, rootLo, rootHi),
                         nodesExplored = 1, cutsAdded = !cutsAddedRef, lpIterations = !lpIterTotal}
                      end
                    else
                      let
                        val () =
                          if #enableHeuristics opts then
                            (tryRoundingHeuristic (workA, workRLo, workRHi, rootLo, rootHi, #x rootSol);
                             if not (isSome (!bestIncX)) then
                               tryFeasibilityPump (workA, workRLo, workRHi, rootLo, rootHi, #x rootSol)
                             else ())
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

                        (* Choose branching variable using PseudocostStrong / StrongBranch / MostFractional *)
                        fun chooseBranchVar (nodeLo : RealVector.vector, nodeHi : RealVector.vector,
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
                                          val sDown = runLp (workA, workRLo, workRHi, nodeLo, setVecIdx (nodeHi, j, fl), cMin, SOME 60)
                                          val sUp = runLp (workA, workRLo, workRHi, setVecIdx (nodeLo, j, cl), nodeHi, cMin, SOME 60)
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

                        (* Solve a child node created by branching on j *)
                        fun evalChild (parentObj : real, depth : int, j : int, isDown : bool, frac : real,
                                       cLo0 : RealVector.vector, cHi0 : RealVector.vector)
                            : (bb_node * OptLp.solution) option =
                          case tightenBounds (n, workM, workACsr, workRLo, workRHi, cLo0, cHi0, kinds, tolFeas) of
                            NONE => NONE
                          | SOME (cLo, cHi) =>
                              let
                                val sol = runLp (workA, workRLo, workRHi, cLo, cHi, cMin, NONE)
                              in
                                case #status sol of
                                  Optimal =>
                                    let
                                      val bnd = #objVal sol
                                      val () = updatePc (j, isDown, frac, bnd - parentObj)
                                      val fracs = fractionalVars (#x sol)
                                    in
                                      if List.null fracs then
                                        (ignore (tryRecordIncumbent (#x sol)); NONE)
                                      else if bnd >= !bestIncObj - #tolAbsGap opts
                                              orelse (Real.isFinite (!bestIncObj) andalso relGap (!bestIncObj, bnd) <= #tolGap opts) then
                                        NONE
                                      else
                                        (if #enableHeuristics opts andalso depth <= 4 andalso not (isSome (!bestIncX)) then
                                           tryRoundingHeuristic (workA, workRLo, workRHi, cLo, cHi, #x sol)
                                         else ();
                                         SOME ({bound = bnd, depth = depth, colLo = cLo, colHi = cHi}, sol))
                                    end
                                | _ => NONE
                              end

                        val nodesExplored = ref 1
                        val rootNode : bb_node = {bound = rootBound, depth = 0, colLo = rootLo, colHi = rootHi}

                        (* Branch-and-bound main loop: best-bound heap + short diving *)
                        fun bbLoop (pq : heap, diveOpt : (bb_node * OptLp.solution * int) option) : status * real =
                          if gapClosed (!bestIncObj, Option.getOpt (hPeekBound pq, !bestIncObj))
                             andalso not (isSome diveOpt) then
                            (Optimal, !bestIncObj)
                          else if !nodesExplored >= maxNodes then
                            let
                              val curBnd =
                                case (hPeekBound pq, diveOpt) of
                                  (SOME b1, SOME (nd, _, _)) => Real.min (b1, #bound nd)
                                | (SOME b1, NONE) => b1
                                | (NONE, SOME (nd, _, _)) => #bound nd
                                | (NONE, NONE) => if Real.isFinite (!bestIncObj) then !bestIncObj else rootBound
                            in (MaxNodes, curBnd) end
                          else
                            let
                              (* Select next node: continue dive if under dive limit, else pop best-bound from heap *)
                              val nextStep : (bb_node * OptLp.solution * heap * int) option =
                                case diveOpt of
                                  SOME (nd, sol, dRem) =>
                                    if #bound nd >= !bestIncObj - #tolAbsGap opts then
                                      (case hPop pq of
                                         NONE => NONE
                                       | SOME (topNd, pq') =>
                                           if #bound topNd >= !bestIncObj - #tolAbsGap opts then NONE
                                           else
                                             let val s = runLp (workA, workRLo, workRHi, #colLo topNd, #colHi topNd, cMin, NONE)
                                             in if #status s = Optimal then SOME (topNd, s, pq', 4) else NONE end)
                                    else SOME (nd, sol, pq, dRem)
                                | NONE =>
                                    let
                                      fun popValid q =
                                        case hPop q of
                                          NONE => NONE
                                        | SOME (topNd, q') =>
                                            if #bound topNd >= !bestIncObj - #tolAbsGap opts
                                               orelse (Real.isFinite (!bestIncObj) andalso relGap (!bestIncObj, #bound topNd) <= #tolGap opts) then
                                              (* Since heap is min-ordered by bound, all remaining nodes are also pruned! *)
                                              NONE
                                            else
                                              let val s = runLp (workA, workRLo, workRHi, #colLo topNd, #colHi topNd, cMin, NONE)
                                              in
                                                if #status s <> Optimal then popValid q'
                                                else if List.null (fractionalVars (#x s)) then
                                                  (ignore (tryRecordIncumbent (#x s)); popValid q')
                                                else SOME (topNd, s, q', 4)
                                              end
                                    in popValid pq end
                            in
                              case nextStep of
                                NONE =>
                                  if isSome (!bestIncX) then (Optimal, !bestIncObj)
                                  else (Infeasible, Real.posInf)
                              | SOME (nd, ndSol, pqRest, diveRem) =>
                                  let
                                    val fracs = fractionalVars (#x ndSol)
                                  in
                                    if List.null fracs then
                                      (ignore (tryRecordIncumbent (#x ndSol));
                                       bbLoop (pqRest, NONE))
                                    else
                                      let
                                        val jBr = chooseBranchVar (#colLo nd, #colHi nd, #x ndSol, #objVal ndSol, fracs, #depth nd)
                                        val xj = RealVector.sub (#x ndSol, jBr)
                                        val fl = Real.realFloor xj
                                        val cl = Real.realCeil xj
                                        val () = nodesExplored := !nodesExplored + 1
                                        val childDown = evalChild (#objVal ndSol, #depth nd + 1, jBr, true, xj - fl,
                                                                   #colLo nd, setVecIdx (#colHi nd, jBr, fl))
                                        val childUp =
                                          if !nodesExplored < maxNodes then
                                            (nodesExplored := !nodesExplored + 1;
                                             evalChild (#objVal ndSol, #depth nd + 1, jBr, false, cl - xj,
                                                        setVecIdx (#colLo nd, jBr, cl), #colHi nd))
                                          else NONE
                                      in
                                        case (childDown, childUp) of
                                          (NONE, NONE) => bbLoop (pqRest, NONE)
                                        | (SOME (n1, s1), NONE) =>
                                            if diveRem > 0 then bbLoop (pqRest, SOME (n1, s1, diveRem - 1))
                                            else bbLoop (hPush (n1, pqRest), NONE)
                                        | (NONE, SOME (n2, s2)) =>
                                            if diveRem > 0 then bbLoop (pqRest, SOME (n2, s2, diveRem - 1))
                                            else bbLoop (hPush (n2, pqRest), NONE)
                                        | (SOME (n1, s1), SOME (n2, s2)) =>
                                            if diveRem > 0 then
                                              if #bound n1 <= #bound n2 then
                                                bbLoop (hPush (n2, pqRest), SOME (n1, s1, diveRem - 1))
                                              else
                                                bbLoop (hPush (n1, pqRest), SOME (n2, s2, diveRem - 1))
                                            else
                                              bbLoop (hPush (n1, hPush (n2, pqRest)), NONE)
                                      end
                                  end
                            end

                        val (st, finalBndMin) =
                          if gapClosed (!bestIncObj, rootBound) then (Optimal, !bestIncObj)
                          else bbLoop (HEmpty, SOME (rootNode, rootSol, 4))

                        val (xFinal, bestObjMin, pRes) =
                          case !bestIncX of
                            SOME x => (x, !bestIncObj, evalOrigPrimalRes (x, rootLo, rootHi))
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
end
