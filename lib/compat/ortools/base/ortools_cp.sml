(* Shallow vendor-isolated Google OR-Tools v10.0 classical CP facade
   building an immutable specification and delegating 100% to `FdSolver`
   inside pure `solve` calls.

   Implements: ORTOOLS_CP *)
structure OrToolsCp :> ORTOOLS_CP =
struct
  type int_var = int

  datatype rel = datatype FdSolver.rel
  datatype var_sel = datatype FdSolver.var_sel
  datatype val_ord = datatype FdSolver.val_ord

  datatype status =
      Optimal
    | Feasible
    | Infeasible
    | ModelInvalid
    | Unknown

  type options = {
    varSel : var_sel,
    valOrd : val_ord,
    budget : FdSolver.budget,
    maxSolutions : int option
  }

  type solution = IntInf.int vector

  type solve_result = {
    status : status,
    solution : solution option,
    objectiveValue : IntInf.int option
  }

  type solve_all_result = {
    status : status,
    solutions : solution list
  }

  local
    datatype constraint_spec =
        CLinear of (IntInf.int * int_var) list * rel * IntInf.int
      | CAllDifferent of int_var list
      | CAllDifferentExcept0 of int_var list
      | CElement of int_var * int_var vector * int_var
      | CAllowedAssignments of int_var list * IntInf.int list list
      | CForbiddenAssignments of int_var list * IntInf.int list list
      | CInverse of int_var vector * int_var vector
      | CCumulative of {start : int_var, dur : int_var, end_ : int_var, height : int_var} list * int_var
      | CDiffn of {x : int_var, dx : int_var, y : int_var, dy : int_var} list
      | CPack of {bins : int_var vector, weights : IntInf.int vector, loads : int_var vector}
      | CReservoir of {minLevel : IntInf.int, maxLevel : IntInf.int,
                       events : {time : int_var, change : IntInf.int, active : int_var option} list}
      | CCount of int_var list * IntInf.int * int_var
      | CDeviation of int_var list * int_var * int_var
      | CCircuit of int_var vector
      | CAutomaton of int_var list * int * int list * (int * IntInf.int * int) list

    type model_rep = {
      numVars : int,
      domainsRev : FdDomain.t list,
      constraintsRev : constraint_spec list,
      obj : FdSolver.obj
    }

    val z0 : IntInf.int = IntInf.fromInt 0
    val z1 : IntInf.int = IntInf.fromInt 1
    val zm1 : IntInf.int = IntInf.fromInt ~1

    fun addConstraint (c : constraint_spec) (m : model_rep) : model_rep =
      {numVars = #numVars m,
       domainsRev = #domainsRev m,
       constraintsRev = c :: #constraintsRev m,
       obj = #obj m}

    fun setObj (obj : FdSolver.obj) (m : model_rep) : model_rep =
      {numVars = #numVars m,
       domainsRev = #domainsRev m,
       constraintsRev = #constraintsRev m,
       obj = obj}

    fun validVar (n : int) (v : int_var) : bool =
      v >= 0 andalso v < n

    fun validConstraint (n : int) (c : constraint_spec) : bool =
      let
        val okV = validVar n
        val okList = List.all okV
        val okVec = Vector.all okV
      in
        case c of
          CLinear (terms, _, _) => List.all (fn (_, v) => okV v) terms
        | CAllDifferent vars => okList vars
        | CAllDifferentExcept0 vars => okList vars
        | CElement (idx, arr, valVar) => okV idx andalso okVec arr andalso okV valVar
        | CAllowedAssignments (vars, _) => okList vars
        | CForbiddenAssignments (vars, _) => okList vars
        | CInverse (f, inv) =>
            Vector.length f = Vector.length inv andalso okVec f andalso okVec inv
        | CCumulative (tasks, limit) =>
            okV limit andalso
            List.all (fn {start, dur, end_, height} =>
              okV start andalso okV dur andalso okV end_ andalso okV height) tasks
        | CDiffn rects =>
            List.all (fn {x, dx, y, dy} =>
              okV x andalso okV dx andalso okV y andalso okV dy) rects
        | CPack {bins, weights, loads} =>
            Vector.length weights = Vector.length bins
            andalso okVec bins andalso okVec loads
        | CReservoir {events, ...} =>
            List.all (fn {time, active, ...} =>
              okV time andalso (case active of NONE => true | SOME a => okV a)) events
        | CCount (vars, _, cnt) => okList vars andalso okV cnt
        | CDeviation (vars, sumV, devV) => okList vars andalso okV sumV andalso okV devV
        | CCircuit succs => okVec succs
        | CAutomaton (vars, _, _, _) => okList vars
      end

    fun validModelAndOptions (opts : options, m : model_rep) : bool =
      let
        val n = #numVars m
        val b = #budget opts
        val okBudget = #maxPropSteps b >= 0 andalso #maxSearchNodes b >= 0
        val okMaxSol =
          case #maxSolutions opts of
            NONE => true
          | SOME k => k >= 0
        val okObj =
          case #obj m of
            FdSolver.NoObj => true
          | FdSolver.Minimize v => validVar n v
          | FdSolver.Maximize v => validVar n v
      in
        okBudget andalso okMaxSol andalso okObj
        andalso List.all (validConstraint n) (#constraintsRev m)
      end

    fun postConstraint (st : FdSolver.store) (c : constraint_spec) : bool =
      case c of
        CLinear (terms, r, rhs) => FdSolver.linear (st, terms, r, rhs)
      | CAllDifferent vars => FdSolver.allDistinct (st, vars)
      | CAllDifferentExcept0 vars => FdSolver.allDifferentExcept0 (st, vars)
      | CElement (idx, arr, valVar) =>
          let
            val len = Vector.length arr
          in
            if len = 0 then false
            else
              let
                val idx1 =
                  FdSolver.freshVar (st,
                    FdDomain.interval (FdDomain.Finite z1, FdDomain.Finite (IntInf.fromInt len)))
              in
                FdSolver.linear (st, [(z1, idx1), (zm1, idx)], FdSolver.Eq, z1)
                andalso FdSolver.element (st, idx1, arr, valVar)
              end
          end
      | CAllowedAssignments (vars, tuples) => FdSolver.tuplesIn (st, [vars], tuples)
      | CForbiddenAssignments (vars, forbidden) => FdSolver.tableNegated (st, vars, forbidden)
      | CInverse (f, inv) => FdSolver.inverse (st, f, inv)
      | CCumulative (tasks, limit) => FdSolver.cumulative (st, tasks, limit)
      | CDiffn rects => FdSolver.diffn (st, rects)
      | CPack spec => FdSolver.pack (st, spec)
      | CReservoir spec => FdSolver.reservoir (st, spec)
      | CCount (vars, target, cnt) => FdSolver.count (st, vars, target, cnt)
      | CDeviation (vars, sumV, devV) => FdSolver.deviation (st, vars, sumV, devV)
      | CCircuit succs =>
          let
            val len = Vector.length succs
          in
            if len = 0 then true
            else if len = 1 then
              FdSolver.constrainDomain (st, Vector.sub (succs, 0), FdDomain.singleton z0)
            else
              let
                val dom1 = FdDomain.interval (FdDomain.Finite z1, FdDomain.Finite (IntInf.fromInt len))
                val succs1 = Vector.tabulate (len, fn _ => FdSolver.freshVar (st, dom1))
                fun link i =
                  if i >= len then true
                  else
                    FdSolver.linear (st,
                      [(z1, Vector.sub (succs1, i)), (zm1, Vector.sub (succs, i))],
                      FdSolver.Eq, z1)
                    andalso link (i + 1)
              in
                link 0 andalso FdSolver.circuit (st, succs1)
              end
          end
      | CAutomaton (vars, start, accept, transitions) =>
          FdSolver.automaton (st, vars, start, accept, transitions)

    fun buildStore (opts : options, m : model_rep) : FdSolver.store * bool =
      let
        val st = FdSolver.create ()
        val () = List.app (fn dom => ignore (FdSolver.freshVar (st, dom)))
                          (List.rev (#domainsRev m))
        fun postAll [] = true
          | postAll (c :: cs) = postConstraint st c andalso postAll cs
        val ok =
          FdSolver.propagateWithBudget (#budget opts) st
          andalso postAll (List.rev (#constraintsRev m))
          andalso FdSolver.propagateWithBudget (#budget opts) st
      in
        (st, ok)
      end

    fun bindingToVector (n : int, binding : (FdSolver.var * IntInf.int) list) : solution =
      let
        val arr = Array.array (n, z0)
        val () = List.app (fn (v, x) => Array.update (arr, v, x)) binding
      in
        Array.vector arr
      end

    fun objValOf (obj : FdSolver.obj, sol : solution) : IntInf.int option =
      case obj of
        FdSolver.NoObj => NONE
      | FdSolver.Minimize v => SOME (Vector.sub (sol, v))
      | FdSolver.Maximize v => SOME (Vector.sub (sol, v))
  in
    type model = model_rep

    val defaultOptions : options = {
      varSel = FdSolver.FirstFailConstrained,
      valOrd = FdSolver.Up,
      budget = FdSolver.defaultBudget,
      maxSolutions = NONE
    }

    fun empty () : model =
      {numVars = 0, domainsRev = [], constraintsRev = [], obj = FdSolver.NoObj}

    fun numVars (m : model) : int = #numVars m
    fun varIndex (v : int_var) : int = v

    fun intVarFromDomain (dom : FdDomain.t) (m : model) : int_var * model =
      let
        val v = #numVars m
      in
        (v,
         {numVars = v + 1,
          domainsRev = dom :: #domainsRev m,
          constraintsRev = #constraintsRev m,
          obj = #obj m})
      end

    fun intVar (lo : IntInf.int, hi : IntInf.int) (m : model) : int_var * model =
      intVarFromDomain (FdDomain.interval (FdDomain.Finite lo, FdDomain.Finite hi)) m

    fun boolVar (m : model) : int_var * model =
      intVar (z0, z1) m

    fun intConst (c : IntInf.int) (m : model) : int_var * model =
      intVarFromDomain (FdDomain.singleton c) m

    fun addLinear spec m = addConstraint (CLinear spec) m
    fun addAllDifferent vars m = addConstraint (CAllDifferent vars) m
    fun addAllDifferentExcept0 vars m = addConstraint (CAllDifferentExcept0 vars) m
    fun addElement spec m = addConstraint (CElement spec) m
    fun addAllowedAssignments spec m = addConstraint (CAllowedAssignments spec) m
    fun addForbiddenAssignments spec m = addConstraint (CForbiddenAssignments spec) m
    fun addInverse spec m = addConstraint (CInverse spec) m
    fun addCumulative spec m = addConstraint (CCumulative spec) m
    fun addDiffn rects m = addConstraint (CDiffn rects) m
    fun addPack spec m = addConstraint (CPack spec) m
    fun addReservoir spec m = addConstraint (CReservoir spec) m
    fun addCount spec m = addConstraint (CCount spec) m
    fun addDeviation spec m = addConstraint (CDeviation spec) m
    fun addCircuit succs m = addConstraint (CCircuit succs) m
    fun addAutomaton spec m = addConstraint (CAutomaton spec) m

    fun minimize v m = setObj (FdSolver.Minimize v) m
    fun maximize v m = setObj (FdSolver.Maximize v) m
    fun clearObjective m = setObj FdSolver.NoObj m

    fun solveWithOptions (opts : options) (m : model) : solve_result =
      if not (validModelAndOptions (opts, m)) then
        {status = ModelInvalid, solution = NONE, objectiveValue = NONE}
      else
        let
          val n = #numVars m
          val vars = List.tabulate (n, fn i => i)
          val best : solution option ref = ref NONE
          val hasObj =
            case #obj m of
              FdSolver.NoObj => false
            | _ => true
        in
          let
            val (st, ok) = buildStore (opts, m)
          in
            if not ok then
              {status = Infeasible, solution = NONE, objectiveValue = NONE}
            else
              let
                val () =
                  FdSolver.labelWithBudget (#budget opts)
                    (st, {vars = vars, sel = #varSel opts, ord = #valOrd opts, obj = #obj m})
                    (fn binding =>
                       (best := SOME (bindingToVector (n, binding));
                        hasObj))
              in
                case !best of
                  NONE => {status = Infeasible, solution = NONE, objectiveValue = NONE}
                | SOME sol =>
                    {status = Optimal,
                     solution = SOME sol,
                     objectiveValue = objValOf (#obj m, sol)}
              end
          end
          handle FdSolver.BudgetExceeded _ =>
            (case !best of
               NONE => {status = Unknown, solution = NONE, objectiveValue = NONE}
             | SOME sol =>
                 {status = Feasible,
                  solution = SOME sol,
                  objectiveValue = objValOf (#obj m, sol)})
               | Domain =>
            (case !best of
               NONE => {status = Unknown, solution = NONE, objectiveValue = NONE}
             | SOME sol =>
                 {status = Feasible,
                  solution = SOME sol,
                  objectiveValue = objValOf (#obj m, sol)})
        end

    val solve = solveWithOptions defaultOptions

    fun solveAllWithOptions (opts : options) (m : model) : solve_all_result =
      if not (validModelAndOptions (opts, m)) then
        {status = ModelInvalid, solutions = []}
      else
        let
          val n = #numVars m
          val vars = List.tabulate (n, fn i => i)
          val solsRev : solution list ref = ref []
          val count = ref 0
          val capped = ref false
        in
          let
            val (st, ok) = buildStore (opts, m)
          in
            if not ok then
              {status = Infeasible, solutions = []}
            else
              case #maxSolutions opts of
                SOME 0 => {status = Unknown, solutions = []}
              | capOpt =>
                  let
                    val () =
                      FdSolver.labelWithBudget (#budget opts)
                        (st, {vars = vars, sel = #varSel opts, ord = #valOrd opts, obj = FdSolver.NoObj})
                        (fn binding =>
                           let
                             val sol = bindingToVector (n, binding)
                             val c = !count + 1
                           in
                             solsRev := sol :: !solsRev;
                             count := c;
                             case capOpt of
                               NONE => true
                             | SOME k =>
                                 if c >= k then (capped := true; false) else true
                           end)
                    val sols = List.rev (!solsRev)
                  in
                    if !capped then
                      {status = Feasible, solutions = sols}
                    else if !count > 0 then
                      {status = Optimal, solutions = sols}
                    else
                      {status = Infeasible, solutions = []}
                  end
          end
          handle FdSolver.BudgetExceeded _ =>
            let val sols = List.rev (!solsRev)
            in
              {status = if !count > 0 then Feasible else Unknown, solutions = sols}
            end
               | Domain =>
            let val sols = List.rev (!solsRev)
            in
              {status = if !count > 0 then Feasible else Unknown, solutions = sols}
            end
        end

    val solveAll = solveAllWithOptions defaultOptions

    fun value (sol : solution, v : int_var) : IntInf.int =
      Vector.sub (sol, v)
  end
end
