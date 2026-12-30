(* Resource budgets for Lie theory, Coxeter systems, root data, quantum groups,
   Kac-Moody algebras, and representation algorithms paired with `MathBudget.t`.

   Implements: LIE_BUDGET *)
structure LieBudget :> LIE_BUDGET =
struct
  type t = {
    math : MathBudget.t,
    maxLieDim : int,
    maxRoots : int,
    maxWeylOrder : int,
    maxPbwDegree : int,
    maxWeightDim : int,
    maxKlLength : int,
    maxKmHeight : int
  }

  val default : t = {
    math = MathBudget.default,
    maxLieDim = 4096,
    maxRoots = 16384,
    maxWeylOrder = 200000,
    maxPbwDegree = 64,
    maxWeightDim = 100000,
    maxKlLength = 64,
    maxKmHeight = 128
  }

  val strict16MiB : t = {
    math = MathBudget.strict16MiB,
    maxLieDim = 512,
    maxRoots = 2048,
    maxWeylOrder = 4096,
    maxPbwDegree = 16,
    maxWeightDim = 4096,
    maxKlLength = 24,
    maxKmHeight = 32
  }

  fun withMath (b : t, m : MathBudget.t) : t = {
    math = m,
    maxLieDim = #maxLieDim b,
    maxRoots = #maxRoots b,
    maxWeylOrder = #maxWeylOrder b,
    maxPbwDegree = #maxPbwDegree b,
    maxWeightDim = #maxWeightDim b,
    maxKlLength = #maxKlLength b,
    maxKmHeight = #maxKmHeight b
  }

  fun checkBound (limit : int, label : string, oper : string, n : int) : unit =
    if n < 0 orelse n > limit then
      MathError.raiseError
        (MathError.Budget, oper,
         label ^ " " ^ Int.toString n ^ " exceeds budget (0.." ^ Int.toString limit ^ ")")
    else ()

  fun checkLieDim (b : t, oper : string, d : int) : unit =
    checkBound (#maxLieDim b, "Lie algebra dimension", oper, d)

  fun checkRoots (b : t, oper : string, n : int) : unit =
    checkBound (#maxRoots b, "root count", oper, n)

  fun checkWeylOrder (b : t, oper : string, n : int) : unit =
    checkBound (#maxWeylOrder b, "Weyl/Coxeter element count", oper, n)

  fun checkPbwDegree (b : t, oper : string, deg : int) : unit =
    checkBound (#maxPbwDegree b, "PBW/Hall degree", oper, deg)

  fun checkWeightDim (b : t, oper : string, n : int) : unit =
    checkBound (#maxWeightDim b, "weight/module dimension", oper, n)

  fun checkKlLength (b : t, oper : string, n : int) : unit =
    checkBound (#maxKlLength b, "Kazhdan-Lusztig length", oper, n)

  fun checkKmHeight (b : t, oper : string, h : int) : unit =
    checkBound (#maxKmHeight b, "Kac-Moody root height", oper, h)
end
