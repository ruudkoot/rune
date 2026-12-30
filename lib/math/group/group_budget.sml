(* Resource budgets for group-theoretic algorithms paired with `MathBudget.t`.

   Implements: GROUP_BUDGET *)
structure GroupBudget :> GROUP_BUDGET =
struct
  type t = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  val default : t = {
    math = MathBudget.default,
    maxCosets = 200000,
    maxBacktrackNodes = 500000,
    maxRewriteRules = 50000,
    maxFsaStates = 50000,
    maxSubgroups = 20000,
    maxCompTreeDepth = 128
  }

  val strict16MiB : t = {
    math = MathBudget.strict16MiB,
    maxCosets = 8192,
    maxBacktrackNodes = 16384,
    maxRewriteRules = 2048,
    maxFsaStates = 2048,
    maxSubgroups = 1024,
    maxCompTreeDepth = 32
  }

  fun withMath (b : t, m : MathBudget.t) : t = {
    math = m,
    maxCosets = #maxCosets b,
    maxBacktrackNodes = #maxBacktrackNodes b,
    maxRewriteRules = #maxRewriteRules b,
    maxFsaStates = #maxFsaStates b,
    maxSubgroups = #maxSubgroups b,
    maxCompTreeDepth = #maxCompTreeDepth b
  }

  fun checkBound (limit : int, label : string, oper : string, n : int) : unit =
    if n < 0 orelse n > limit then
      MathError.raiseError
        (MathError.Budget, oper,
         label ^ " " ^ Int.toString n ^ " exceeds budget (0.." ^ Int.toString limit ^ ")")
    else ()

  fun checkCosets (b : t, oper : string, n : int) : unit =
    checkBound (#maxCosets b, "coset count", oper, n)

  fun checkBacktrackNodes (b : t, oper : string, n : int) : unit =
    checkBound (#maxBacktrackNodes b, "backtrack node count", oper, n)

  fun checkRewriteRules (b : t, oper : string, n : int) : unit =
    checkBound (#maxRewriteRules b, "rewrite rule count", oper, n)

  fun checkFsaStates (b : t, oper : string, n : int) : unit =
    checkBound (#maxFsaStates b, "FSA state count", oper, n)

  fun checkSubgroups (b : t, oper : string, n : int) : unit =
    checkBound (#maxSubgroups b, "subgroup count", oper, n)

  fun checkCompTreeDepth (b : t, oper : string, d : int) : unit =
    checkBound (#maxCompTreeDepth b, "composition-tree depth", oper, d)
end
