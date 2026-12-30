(* Magma V2.30 H173 Linear Programming and MILP bridge wrapping Rune's
   `RationalSimplex` and `FloatSimplex` with zero solver duplication. *)

(* LpBridge: exact rational, floating-point, integer, and 0-1 LP over `lib/simplex`.

   Implements: LP_BRIDGE *)
structure LpBridge :> LP_BRIDGE =
struct
  structure P = PolytopeInternal
  structure R = Rational
  structure RS = RationalSimplex
  structure FS = FloatSimplex

  datatype rel = Le | Eq | Ge
  datatype var_kind = Continuous | Integer | Binary
  datatype sense = Maximize | Minimize
  datatype status = Optimal | Unbounded | Infeasible | Undetermined

  type constraint_row = {
    coeffs : R.t vector,
    rel : rel,
    rhs : R.t
  }

  type lp = {
    numVars : int,
    objective : R.t vector,
    objectiveConst : R.t,
    constraintsRev : constraint_row list,
    lowerBounds : R.t option vector,
    upperBounds : R.t option vector,
    varKinds : var_kind vector
  }

  type solution = {
    status : status,
    objective : R.t option,
    values : R.t vector option,
    dualPrices : R.t vector option,
    reducedCosts : R.t vector option,
    message : string
  }

  type float_solution = {
    status : status,
    objective : real option,
    values : real vector option,
    message : string
  }

  (* ---- Construction and editing ---- *)

  fun makeLp (n : int, defaultLower : R.t option, oper : string) : lp =
    if n < 0 then MathError.raiseError (MathError.Domain, oper, "variable count must be non-negative")
    else
      {
        numVars = n,
        objective = Vector.tabulate (n, fn _ => R.zero),
        objectiveConst = R.zero,
        constraintsRev = [],
        lowerBounds = Vector.tabulate (n, fn _ => defaultLower),
        upperBounds = Vector.tabulate (n, fn _ => NONE),
        varKinds = Vector.tabulate (n, fn _ => Continuous)
      }

  fun create (n : int) : lp = makeLp (n, SOME R.zero, "LpBridge.create")
  fun createUnbounded (n : int) : lp = makeLp (n, NONE, "LpBridge.createUnbounded")

  fun numVars (p : lp) : int = #numVars p
  fun numConstraints (p : lp) : int = List.length (#constraintsRev p)
  fun objective (p : lp) : R.t vector = #objective p
  fun constraints (p : lp) : constraint_row list = List.rev (#constraintsRev p)
  fun lowerBounds (p : lp) : R.t option vector = #lowerBounds p
  fun upperBounds (p : lp) : R.t option vector = #upperBounds p
  fun varKinds (p : lp) : var_kind vector = #varKinds p

  fun checkVarIdx (oper : string, p : lp, j : int) : unit =
    if j < 0 orelse j >= #numVars p then
      MathError.raiseError (MathError.Domain, oper, "variable index " ^ Int.toString j ^ " out of range")
    else ()

  fun addVariable (p : lp) : lp =
    let
      val n = #numVars p
      fun appendVec (v, x) = Vector.tabulate (n + 1, fn i => if i < n then Vector.sub (v, i) else x)
    in
      {
        numVars = n + 1,
        objective = appendVec (#objective p, R.zero),
        objectiveConst = #objectiveConst p,
        constraintsRev =
          List.map (fn {coeffs, rel, rhs} =>
            {coeffs = appendVec (coeffs, R.zero), rel = rel, rhs = rhs}) (#constraintsRev p),
        lowerBounds = appendVec (#lowerBounds p, SOME R.zero),
        upperBounds = appendVec (#upperBounds p, NONE),
        varKinds = appendVec (#varKinds p, Continuous)
      }
    end

  fun addConstraint (p : lp, coeffs : R.t vector, rel : rel, rhs : R.t) : lp =
    let
      val () = P.checkDim ("LpBridge.addConstraint", #numVars p, Vector.length coeffs)
    in
      {
        numVars = #numVars p,
        objective = #objective p,
        objectiveConst = #objectiveConst p,
        constraintsRev = {coeffs = coeffs, rel = rel, rhs = rhs} :: #constraintsRev p,
        lowerBounds = #lowerBounds p,
        upperBounds = #upperBounds p,
        varKinds = #varKinds p
      }
    end

  fun addConstraints (p : lp, rows : (R.t vector * rel * R.t) list) : lp =
    List.foldl (fn ((cs, r, b), cur) => addConstraint (cur, cs, r, b)) p rows

  fun setObjective (p : lp, c : R.t vector) : lp =
    let
      val () = P.checkDim ("LpBridge.setObjective", #numVars p, Vector.length c)
    in
      {
        numVars = #numVars p,
        objective = c,
        objectiveConst = #objectiveConst p,
        constraintsRev = #constraintsRev p,
        lowerBounds = #lowerBounds p,
        upperBounds = #upperBounds p,
        varKinds = #varKinds p
      }
    end

  fun setObjectiveConst (p : lp, c0 : R.t) : lp =
    {
      numVars = #numVars p,
      objective = #objective p,
      objectiveConst = c0,
      constraintsRev = #constraintsRev p,
      lowerBounds = #lowerBounds p,
      upperBounds = #upperBounds p,
      varKinds = #varKinds p
    }

  fun setLowerBound (p : lp, j : int, bOpt : R.t option) : lp =
    let
      val () = checkVarIdx ("LpBridge.setLowerBound", p, j)
    in
      {
        numVars = #numVars p,
        objective = #objective p,
        objectiveConst = #objectiveConst p,
        constraintsRev = #constraintsRev p,
        lowerBounds = Vector.update (#lowerBounds p, j, bOpt),
        upperBounds = #upperBounds p,
        varKinds = #varKinds p
      }
    end

  fun setUpperBound (p : lp, j : int, bOpt : R.t option) : lp =
    let
      val () = checkVarIdx ("LpBridge.setUpperBound", p, j)
    in
      {
        numVars = #numVars p,
        objective = #objective p,
        objectiveConst = #objectiveConst p,
        constraintsRev = #constraintsRev p,
        lowerBounds = #lowerBounds p,
        upperBounds = Vector.update (#upperBounds p, j, bOpt),
        varKinds = #varKinds p
      }
    end

  fun setAllUnbounded (p : lp) : lp =
    let val n = #numVars p
    in
      {
        numVars = n,
        objective = #objective p,
        objectiveConst = #objectiveConst p,
        constraintsRev = #constraintsRev p,
        lowerBounds = Vector.tabulate (n, fn _ => NONE),
        upperBounds = Vector.tabulate (n, fn _ => NONE),
        varKinds = #varKinds p
      }
    end

  fun setVarKind (p : lp, j : int, k : var_kind) : lp =
    let
      val () = checkVarIdx ("LpBridge.setVarKind", p, j)
    in
      {
        numVars = #numVars p,
        objective = #objective p,
        objectiveConst = #objectiveConst p,
        constraintsRev = #constraintsRev p,
        lowerBounds = #lowerBounds p,
        upperBounds = #upperBounds p,
        varKinds = Vector.update (#varKinds p, j, k)
      }
    end

  fun setIntegerVars (p : lp, vars : int list) : lp =
    List.foldl (fn (j, cur) => setVarKind (cur, j, Integer)) p vars

  fun setBinaryVars (p : lp, vars : int list) : lp =
    List.foldl (fn (j, cur) => setVarKind (cur, j, Binary)) p vars

  fun fromMatrix ({lhs, relations, rhs, objective = obj, nonNegative} :
                  {lhs : RatMat.t, relations : rel vector, rhs : R.t vector, objective : R.t vector, nonNegative : bool}) : lp =
    let
      val m = RatMat.rows lhs
      val n = RatMat.cols lhs
      val () =
        if Vector.length relations <> m orelse Vector.length rhs <> m then
          MathError.raiseError (MathError.DimensionMismatch, "LpBridge.fromMatrix", "row count mismatch")
        else if Vector.length obj <> n then
          MathError.raiseError (MathError.DimensionMismatch, "LpBridge.fromMatrix", "objective length mismatch")
        else ()
      val base = if nonNegative then create n else createUnbounded n
      val withObj = setObjective (base, obj)
      val matRows = RatMat.toRows lhs
      val rows =
        List.tabulate (m, fn i => (Vector.sub (matRows, i), Vector.sub (relations, i), Vector.sub (rhs, i)))
    in
      addConstraints (withObj, rows)
    end

  (* ---- Internal Simplex helpers ---- *)

  fun toRsRel Le = RS.Le
    | toRsRel Eq = RS.Eq
    | toRsRel Ge = RS.Ge

  fun toFsRel Le = FS.Le
    | toFsRel Eq = FS.Eq
    | toFsRel Ge = FS.Ge

  fun effectiveBounds (p : lp, enforceBinary : bool) : (R.t option * R.t option) vector =
    Vector.tabulate (#numVars p, fn j =>
      let
        val lo = Vector.sub (#lowerBounds p, j)
        val hi = Vector.sub (#upperBounds p, j)
        val kind = Vector.sub (#varKinds p, j)
      in
        if enforceBinary andalso kind = Binary then
          let
            val lo' = case lo of NONE => SOME R.zero | SOME v => SOME (R.max (v, R.zero))
            val hi' = case hi of NONE => SOME R.one | SOME v => SOME (R.min (v, R.one))
          in
            (lo', hi')
          end
        else (lo, hi)
      end)

  fun buildRationalState (sb : RS.budget, p : lp, bounds : (R.t option * R.t option) vector) : RS.state * bool =
    let
      val n = #numVars p
      val st = P.makeSimplexVars n
      fun addBound (j, ok) =
        if not ok orelse j = n then ok
        else
          let
            val (lo, hi) = Vector.sub (bounds, j)
            val ok1 =
              case lo of
                NONE => true
              | SOME l => RS.addConstraintWithBudget sb (st, ([(R.one, j)], R.~ l), RS.Ge)
            val ok2 =
              if not ok1 then false
              else
                case hi of
                  NONE => true
                | SOME u => RS.addConstraintWithBudget sb (st, ([(R.one, j)], R.~ u), RS.Le)
          in
            addBound (j + 1, ok2)
          end
      val okBounds = addBound (0, true)
      val okRows =
        if not okBounds then false
        else
          List.foldl
            (fn ({coeffs, rel, rhs}, ok) =>
              ok andalso RS.addConstraintWithBudget sb (st, P.vecToLin (coeffs, R.~ rhs), toRsRel rel))
            true
            (constraints p)
    in
      (st, okRows)
    end

  (* Extract an exact optimal vertex from feasible RationalSimplex state `st` on
     the optimal face by lexicographic variable fixing. *)
  fun extractRationalPoint (sb : RS.budget, st : RS.state, n : int, fixedMap : (int * R.t) list) : R.t vector =
    let
      val out = Array.array (n, R.zero)
      val isPreFixed = Array.array (n, false)
      val () =
        List.app (fn (v, c) =>
          (Array.update (out, v, c);
           Array.update (isPreFixed, v, true);
           ignore (RS.addConstraintWithBudget sb (st, ([(R.one, v)], R.~ c), RS.Eq))))
          fixedMap
      fun fixVar j =
        if j = n then ()
        else if Array.sub (isPreFixed, j) then fixVar (j + 1)
        else
          let
            val vVal =
              case RS.fixedValue (st, j) of
                SOME c => c
              | NONE =>
                  let val lin = ([(R.one, j)], R.zero)
                  in
                    case RS.infWithBudget sb (st, lin) of
                      RS.Optimal (lo, false) => lo
                    | _ =>
                        (case RS.supWithBudget sb (st, lin) of
                           RS.Optimal (hi, false) => hi
                         | _ => R.zero)
                  end
            val () = ignore (RS.addConstraintWithBudget sb (st, ([(R.one, j)], R.~ vVal), RS.Eq))
            val () = Array.update (out, j, vVal)
          in
            fixVar (j + 1)
          end
      val () = fixVar 0
    in
      Vector.tabulate (n, fn j => Array.sub (out, j))
    end

  (* Solve the exact LP dual over `RationalSimplex` to obtain exact shadow prices
     and reduced costs for a continuous LP with known finite optimum `primalLinOpt`. *)
  fun solveDualRational (sb : RS.budget, sense : sense, p : lp,
                         bounds : (R.t option * R.t option) vector,
                         primalLinOpt : R.t) : R.t vector * R.t vector =
    let
      val n = #numVars p
      val rows = constraints p
      val m = List.length rows
      (* Formulate dual of `max cEff . x` where cEff = obj (Maximize) or -obj (Minimize). *)
      val objSign = case sense of Maximize => R.one | Minimize => R.~ R.one
      val cEff = Vector.map (fn c => R.* (objSign, c)) (#objective p)
      val dSt = RS.create ()
      (* Dual vars y_0..y_{m-1} for constraints *)
      val yVars = Vector.tabulate (m, fn _ => RS.freshVar dSt)
      val rowVec = Vector.fromList rows
      val () =
        let
          fun addYBounds i =
            if i = m then ()
            else
              let
                val yv = Vector.sub (yVars, i)
                val () =
                  case #rel (Vector.sub (rowVec, i)) of
                    Le => ignore (RS.addConstraintWithBudget sb (dSt, ([(R.one, yv)], R.zero), RS.Ge))
                  | Ge => ignore (RS.addConstraintWithBudget sb (dSt, ([(R.one, yv)], R.zero), RS.Le))
                  | Eq => ()
              in
                addYBounds (i + 1)
              end
        in addYBounds 0 end

      (* Allocate alpha_j >= 0 for finite upper bounds and beta_j >= 0 for finite lower bounds *)
      val alphaVars =
        Vector.tabulate (n, fn j =>
          case #2 (Vector.sub (bounds, j)) of
            NONE => NONE
          | SOME _ =>
              let val av = RS.freshVar dSt
              in ignore (RS.addConstraintWithBudget sb (dSt, ([(R.one, av)], R.zero), RS.Ge)); SOME av end)
      val betaVars =
        Vector.tabulate (n, fn j =>
          case #1 (Vector.sub (bounds, j)) of
            NONE => NONE
          | SOME _ =>
              let val bv = RS.freshVar dSt
              in ignore (RS.addConstraintWithBudget sb (dSt, ([(R.one, bv)], R.zero), RS.Ge)); SOME bv end)

      (* Dual equalities: sum_i A_{i,j} y_i + alpha_j - beta_j = cEff_j *)
      val () =
        let
          fun addColEq j =
            if j = n then ()
            else
              let
                fun collectI (i, acc) =
                  if i < 0 then acc
                  else
                    let val aij = Vector.sub (#coeffs (Vector.sub (rowVec, i)), j)
                    in
                      if R.isZero aij then collectI (i - 1, acc)
                      else collectI (i - 1, (aij, Vector.sub (yVars, i)) :: acc)
                    end
                val t0 = collectI (m - 1, [])
                val t1 = case Vector.sub (alphaVars, j) of NONE => t0 | SOME av => (R.one, av) :: t0
                val t2 = case Vector.sub (betaVars, j) of NONE => t1 | SOME bv => (R.~ R.one, bv) :: t1
                val () = ignore (RS.addConstraintWithBudget sb (dSt, (t2, R.~ (Vector.sub (cEff, j))), RS.Eq))
              in
                addColEq (j + 1)
              end
        in addColEq 0 end

      (* Dual objective: min sum b_i y_i + sum u_j alpha_j - sum l_j beta_j = objSign * primalLinOpt *)
      val dualObjTerms =
        let
          fun addY (i, acc) =
            if i < 0 then acc
            else
              let val bi = #rhs (Vector.sub (rowVec, i))
              in if R.isZero bi then addY (i - 1, acc) else addY (i - 1, (bi, Vector.sub (yVars, i)) :: acc) end
          fun addBnds (j, acc) =
            if j < 0 then acc
            else
              let
                val (lo, hi) = Vector.sub (bounds, j)
                val acc1 =
                  case (hi, Vector.sub (alphaVars, j)) of
                    (SOME u, SOME av) => if R.isZero u then acc else (u, av) :: acc
                  | _ => acc
                val acc2 =
                  case (lo, Vector.sub (betaVars, j)) of
                    (SOME l, SOME bv) => if R.isZero l then acc1 else (R.~ l, bv) :: acc1
                  | _ => acc1
              in
                addBnds (j - 1, acc2)
              end
        in
          addBnds (n - 1, addY (m - 1, []))
        end
      val targetDualVal = R.* (objSign, primalLinOpt)
      val () = ignore (RS.addConstraintWithBudget sb (dSt, (dualObjTerms, R.~ targetDualVal), RS.Eq))
      val totalDualVars =
        m
        + Vector.foldl (fn (o1, c) => case o1 of SOME _ => c + 1 | NONE => c) 0 alphaVars
        + Vector.foldl (fn (o1, c) => case o1 of SOME _ => c + 1 | NONE => c) 0 betaVars
      val dualAssign = extractRationalPoint (sb, dSt, totalDualVars, [])
      (* Convert back from max-dual sign to requested sense sign *)
      val yMax = Vector.tabulate (m, fn i => Vector.sub (dualAssign, Vector.sub (yVars, i)))
      val shadowPrices = Vector.map (fn y => R.* (objSign, y)) yMax
      val reducedCosts =
        Vector.tabulate (n, fn j =>
          let
            fun sumI (i, acc) =
              if i = m then acc
              else
                let val aij = Vector.sub (#coeffs (Vector.sub (rowVec, i)), j)
                in sumI (i + 1, R.+ (acc, R.* (Vector.sub (shadowPrices, i), aij))) end
          in
            R.- (Vector.sub (#objective p, j), sumI (0, R.zero))
          end)
    in
      (shadowPrices, reducedCosts)
    end

  fun solveZeroVar (p : lp) : solution =
    let
      val rows = constraints p
      fun rowOk {rel, rhs, ...} =
        case rel of
          Le => R.sign rhs >= 0
        | Eq => R.isZero rhs
        | Ge => R.sign rhs <= 0
    in
      if List.all rowOk rows then
        {
          status = Optimal,
          objective = SOME (#objectiveConst p),
          values = SOME (Vector.fromList []),
          dualPrices = SOME (Vector.tabulate (List.length rows, fn _ => R.zero)),
          reducedCosts = SOME (Vector.fromList []),
          message = "optimal (0 variables)"
        }
      else
        {
          status = Infeasible,
          objective = NONE,
          values = NONE,
          dualPrices = NONE,
          reducedCosts = NONE,
          message = "infeasible (0 variables)"
        }
    end

  fun solveWithBudget (budget : PolytopeBudget.t) (sense : sense, p : lp) : solution =
    let
      val () = PolytopeBudget.validate (budget, "LpBridge.solve")
      val n = #numVars p
    in
      if n = 0 then solveZeroVar p
      else
        let
          val sb = P.simplexBudgetOf budget
          val intVars =
            let
              fun collect (j, acc) =
                if j < 0 then acc
                else
                  case Vector.sub (#varKinds p, j) of
                    Continuous => collect (j - 1, acc)
                  | Integer => collect (j - 1, j :: acc)
                  | Binary => collect (j - 1, j :: acc)
            in
              collect (n - 1, [])
            end
          val hasInts = not (List.null intVars)
          val bounds = effectiveBounds (p, hasInts)
          val objLin = P.vecToLin (#objective p, #objectiveConst p)
          val negObjLin = P.vecToLin (P.qvecNeg (#objective p), R.~ (#objectiveConst p))

          fun solveInner () : solution =
            let
              val (st, feasible) = buildRationalState (sb, p, bounds)
            in
              if not feasible then
                {status = Infeasible, objective = NONE, values = NONE,
                 dualPrices = NONE, reducedCosts = NONE, message = "infeasible"}
              else
                let
                  val relRes =
                    case sense of
                      Maximize => RS.supWithBudget sb (st, objLin)
                    | Minimize => RS.infWithBudget sb (st, objLin)
                in
                  if not hasInts then
                    case relRes of
                      RS.Infeasible =>
                        {status = Infeasible, objective = NONE, values = NONE,
                         dualPrices = NONE, reducedCosts = NONE, message = "infeasible"}
                    | RS.Unbounded =>
                        {status = Unbounded, objective = NONE, values = NONE,
                         dualPrices = NONE, reducedCosts = NONE, message = "unbounded"}
                    | RS.Optimal (optVal, _) =>
                        let
                          val () =
                            ignore (RS.addConstraintWithBudget sb
                              (st, P.vecToLin (#objective p, R.- (#objectiveConst p, optVal)), RS.Eq))
                          val xStar = extractRationalPoint (sb, st, n, [])
                          val linPart = R.- (optVal, #objectiveConst p)
                          val (duals, rcosts) = solveDualRational (sb, sense, p, bounds, linPart)
                        in
                          {
                            status = Optimal,
                            objective = SOME optVal,
                            values = SOME xStar,
                            dualPrices = SOME duals,
                            reducedCosts = SOME rcosts,
                            message = "optimal"
                          }
                        end
                  else
                    (* Mixed-integer / pure-integer branch-and-bound over RationalSimplex *)
                    case relRes of
                      RS.Infeasible =>
                        {status = Infeasible, objective = NONE, values = NONE,
                         dualPrices = NONE, reducedCosts = NONE, message = "infeasible LP relaxation"}
                    | RS.Unbounded =>
                        (* By Meyer's theorem for rational MILPs, an unbounded relaxation is
                           Unbounded iff an integer feasible point exists, else Infeasible. *)
                        (case RS.bbInfWithBudget sb (st, intVars, ([], R.zero), R.zero) of
                           NONE =>
                             {status = Infeasible, objective = NONE, values = NONE,
                              dualPrices = NONE, reducedCosts = NONE, message = "integer infeasible"}
                         | SOME _ =>
                             {status = Unbounded, objective = NONE, values = NONE,
                              dualPrices = NONE, reducedCosts = NONE, message = "unbounded integer program"})
                    | RS.Optimal _ =>
                        let
                          val bbLin = case sense of Minimize => objLin | Maximize => negObjLin
                        in
                          case RS.bbInfWithBudget sb (st, intVars, bbLin, R.zero) of
                            NONE =>
                              {status = Infeasible, objective = NONE, values = NONE,
                               dualPrices = NONE, reducedCosts = NONE, message = "integer infeasible"}
                          | SOME (rawOpt, intAssign) =>
                              let
                                val optVal = case sense of Minimize => rawOpt | Maximize => R.~ rawOpt
                                val () =
                                  ignore (RS.addConstraintWithBudget sb
                                    (st, P.vecToLin (#objective p, R.- (#objectiveConst p, optVal)), RS.Eq))
                                val xStar = extractRationalPoint (sb, st, n, intAssign)
                              in
                                {
                                  status = Optimal,
                                  objective = SOME optVal,
                                  values = SOME xStar,
                                  dualPrices = NONE,
                                  reducedCosts = NONE,
                                  message = "integer optimal"
                                }
                              end
                        end
                end
            end
        in
          solveInner ()
          handle RS.BudgetExceeded msg =>
            {status = Undetermined, objective = NONE, values = NONE,
             dualPrices = NONE, reducedCosts = NONE, message = msg}
        end
    end

  fun maximalSolutionWithBudget budget p = solveWithBudget budget (Maximize, p)
  fun maximalSolution p = maximalSolutionWithBudget PolytopeBudget.default p
  fun minimalSolutionWithBudget budget p = solveWithBudget budget (Minimize, p)
  fun minimalSolution p = minimalSolutionWithBudget PolytopeBudget.default p

  fun markAll (p : lp, k : var_kind) : lp =
    {
      numVars = #numVars p,
      objective = #objective p,
      objectiveConst = #objectiveConst p,
      constraintsRev = #constraintsRev p,
      lowerBounds = #lowerBounds p,
      upperBounds = #upperBounds p,
      varKinds = Vector.tabulate (#numVars p, fn _ => k)
    }

  fun maximalIntegerSolutionWithBudget budget p = solveWithBudget budget (Maximize, markAll (p, Integer))
  fun maximalIntegerSolution p = maximalIntegerSolutionWithBudget PolytopeBudget.default p
  fun minimalIntegerSolutionWithBudget budget p = solveWithBudget budget (Minimize, markAll (p, Integer))
  fun minimalIntegerSolution p = minimalIntegerSolutionWithBudget PolytopeBudget.default p

  fun maximalZeroOneSolutionWithBudget budget p = solveWithBudget budget (Maximize, markAll (p, Binary))
  fun maximalZeroOneSolution p = maximalZeroOneSolutionWithBudget PolytopeBudget.default p
  fun minimalZeroOneSolutionWithBudget budget p = solveWithBudget budget (Minimize, markAll (p, Binary))
  fun minimalZeroOneSolution p = minimalZeroOneSolutionWithBudget PolytopeBudget.default p

  (* ---- FloatSimplex continuous LP solver ---- *)

  fun vecToFloatLin (v : R.t vector, const : R.t) : FS.lin =
    let
      val n = Vector.length v
      fun go (i, acc) =
        if i < 0 then (acc, R.toReal const)
        else
          let val c = Vector.sub (v, i)
          in if R.isZero c then go (i - 1, acc) else go (i - 1, (R.toReal c, i) :: acc) end
    in
      go (n - 1, [])
    end

  fun solveFloatWithBudget (budget : PolytopeBudget.t) (sense : sense, p : lp) : float_solution =
    let
      val () = PolytopeBudget.validate (budget, "LpBridge.solveFloat")
      val n = #numVars p
    in
      if n = 0 then
        let
          val s = solveZeroVar p
        in
          {
            status = #status s,
            objective = Option.map R.toReal (#objective s),
            values = Option.map (fn _ => Vector.fromList []) (#values s),
            message = #message s
          }
        end
      else
        let
          val sb : FS.budget = {
            maxPivots = Int.max (1000, #maxIters (#math budget)),
            maxNodes = Int.max (100, #maxBranchNodes budget),
            maxIneqs = Int.max (1000, #maxFacets budget * 8)
          }
          fun runFloat () : float_solution =
            let
              val st = FS.create ()
              fun mk 0 = () | mk k = (ignore (FS.freshVar st); mk (k - 1))
              val () = mk n
              val bounds = effectiveBounds (p, false)
              fun addBnds (j, ok) =
                if not ok orelse j = n then ok
                else
                  let
                    val (lo, hi) = Vector.sub (bounds, j)
                    val ok1 =
                      case lo of
                        NONE => true
                      | SOME l => FS.addConstraintWithBudget sb (st, ([(1.0, j)], Real.~ (R.toReal l)), FS.Ge)
                    val ok2 =
                      if not ok1 then false
                      else
                        case hi of
                          NONE => true
                        | SOME u => FS.addConstraintWithBudget sb (st, ([(1.0, j)], Real.~ (R.toReal u)), FS.Le)
                  in
                    addBnds (j + 1, ok2)
                  end
              val okB = addBnds (0, true)
              val okR =
                if not okB then false
                else
                  List.foldl
                    (fn ({coeffs, rel, rhs}, ok) =>
                      ok andalso FS.addConstraintWithBudget sb (st, vecToFloatLin (coeffs, R.~ rhs), toFsRel rel))
                    true
                    (constraints p)
            in
              if not okR then
                {status = Infeasible, objective = NONE, values = NONE, message = "infeasible"}
              else
                let
                  val objLin = vecToFloatLin (#objective p, #objectiveConst p)
                  val res =
                    case sense of
                      Maximize => FS.supWithBudget sb (st, objLin)
                    | Minimize => FS.infWithBudget sb (st, objLin)
                in
                  case res of
                    FS.Infeasible =>
                      {status = Infeasible, objective = NONE, values = NONE, message = "infeasible"}
                  | FS.Unbounded =>
                      {status = Unbounded, objective = NONE, values = NONE, message = "unbounded"}
                  | FS.Optimal (optVal, _) =>
                      let
                        val (objTerms, objConst) = objLin
                        val () = ignore (FS.addConstraintWithBudget sb (st, (objTerms, Real.- (objConst, optVal)), FS.Eq))
                        val out = Array.array (n, 0.0)
                        fun fixVar j =
                          if j = n then ()
                          else
                            let
                              val vVal =
                                case FS.fixedValue (st, j) of
                                  SOME c => c
                                | NONE =>
                                    let val lin = ([(1.0, j)], 0.0)
                                    in
                                      case FS.infWithBudget sb (st, lin) of
                                        FS.Optimal (lo, false) => lo
                                      | _ =>
                                          (case FS.supWithBudget sb (st, lin) of
                                             FS.Optimal (hi, false) => hi
                                           | _ => 0.0)
                                    end
                              val () = ignore (FS.addConstraintWithBudget sb (st, ([(1.0, j)], Real.~ vVal), FS.Eq))
                              val () = Array.update (out, j, vVal)
                            in
                              fixVar (j + 1)
                            end
                        val () = fixVar 0
                      in
                        {
                          status = Optimal,
                          objective = SOME optVal,
                          values = SOME (Vector.tabulate (n, fn j => Array.sub (out, j))),
                          message = "optimal (float)"
                        }
                      end
                end
            end
        in
          runFloat ()
          handle FS.BudgetExceeded msg =>
            {status = Undetermined, objective = NONE, values = NONE, message = msg}
        end
    end

  fun maximalFloatSolutionWithBudget budget p = solveFloatWithBudget budget (Maximize, p)
  fun maximalFloatSolution p = maximalFloatSolutionWithBudget PolytopeBudget.default p
  fun minimalFloatSolutionWithBudget budget p = solveFloatWithBudget budget (Minimize, p)
  fun minimalFloatSolution p = minimalFloatSolutionWithBudget PolytopeBudget.default p
end
