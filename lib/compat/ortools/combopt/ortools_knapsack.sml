(* Shallow vendor-isolated Google OR-Tools v10.0 `KnapsackSolver` facade.

   Implements: ORTOOLS_KNAPSACK *)
structure OrToolsKnapsack :> ORTOOLS_KNAPSACK =
struct
  structure E = CombOptError
  structure L = CombOptLimits

  datatype solver_type =
      KNAPSACK_BRUTE_FORCE_SOLVER
    | KNAPSACK_64ITEMS_SOLVER
    | KNAPSACK_DYNAMIC_PROGRAMMING_SOLVER
    | KNAPSACK_DIVIDE_AND_CONQUER_SOLVER
    | KNAPSACK_MULTIDIMENSION_BRANCH_AND_BOUND_SOLVER
    | KNAPSACK_MULTIDIMENSION_CP_SAT_SOLVER
    | KNAPSACK_MULTIDIMENSION_MILP_SOLVER

  type solver = {
    name : string,
    solverType : solver_type,
    useReduction : bool,
    limits : L.t,
    problem : Knapsack.problem option
  }

  type result = Knapsack.solution

  fun mapAlg st =
    case st of
      KNAPSACK_BRUTE_FORCE_SOLVER => Knapsack.BruteForce
    | KNAPSACK_64ITEMS_SOLVER => Knapsack.BranchAndBound64
    | KNAPSACK_DYNAMIC_PROGRAMMING_SOLVER => Knapsack.DynamicProgramming
    | KNAPSACK_DIVIDE_AND_CONQUER_SOLVER => Knapsack.DivideAndConquer
    | KNAPSACK_MULTIDIMENSION_BRANCH_AND_BOUND_SOLVER => Knapsack.MultiDimBranchAndBound
    | KNAPSACK_MULTIDIMENSION_CP_SAT_SOLVER => Knapsack.CpSat
    | KNAPSACK_MULTIDIMENSION_MILP_SOLVER => Knapsack.Milp

  fun create (st, nm) : solver = {
    name = nm,
    solverType = st,
    useReduction = true,
    limits = L.default,
    problem = NONE
  }

  fun withLimits (lim, s : solver) : solver =
    (L.validate lim;
     {name = #name s, solverType = #solverType s, useReduction = #useReduction s,
      limits = lim, problem = #problem s})

  fun setUseReduction (b, s : solver) : solver =
    {name = #name s, solverType = #solverType s, useReduction = b,
     limits = #limits s, problem = #problem s}

  fun init (prob : Knapsack.problem) (s : solver) : solver =
    (Knapsack.validateProblem (#limits s) prob;
     {name = #name s, solverType = #solverType s, useReduction = #useReduction s,
      limits = #limits s, problem = SOME prob})

  fun getName (s : solver) = #name s

  fun solve (s : solver) : result =
    case #problem s of
      NONE => E.fail (E.InvalidModel, "OrToolsKnapsack.solve called before init")
    | SOME prob =>
        Knapsack.solve {
          algorithm = mapAlg (#solverType s),
          useReduction = #useReduction s,
          maxNodes = #maxNodes Knapsack.defaultOptions,
          limits = #limits s
        } prob

  fun objectiveValue (r : result) = #profit r

  fun bestSolutionContains (r : result, itemId : int) : bool =
    let val sel = #selected r
    in
      if itemId < 0 orelse itemId >= Vector.length sel then
        E.fail (E.InvalidIndex, "knapsack itemId " ^ Int.toString itemId ^ " out of range")
      else Vector.sub (sel, itemId)
    end

  fun isSolutionOptimal (r : result) = #status r = Knapsack.Optimal

  fun underlyingSolution (r : result) = r
end
