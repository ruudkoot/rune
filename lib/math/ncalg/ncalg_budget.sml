(* Resource budgets for non-commutative algebra and representation algorithms
   paired with `MathBudget.t`.

   Implements: NCALG_BUDGET *)

structure NcalgBudget :> NCALG_BUDGET =
struct
  type t = {
    math : MathBudget.t,
    maxAlgDim : int,
    maxGbDegree : int,
    maxGbPolys : int,
    maxGbOverlaps : int,
    maxResolutionDeg : int,
    maxCliffordDim : int,
    maxGroupOrder : int
  }

  val default : t = {
    math = MathBudget.default,
    maxAlgDim = 256,
    maxGbDegree = 12,
    maxGbPolys = 256,
    maxGbOverlaps = 4096,
    maxResolutionDeg = 16,
    maxCliffordDim = 10,
    maxGroupOrder = 512
  }

  val strict16MiB : t = {
    math = MathBudget.strict16MiB,
    maxAlgDim = 64,
    maxGbDegree = 6,
    maxGbPolys = 64,
    maxGbOverlaps = 512,
    maxResolutionDeg = 8,
    maxCliffordDim = 8,
    maxGroupOrder = 128
  }

  fun withMath (b : t, m : MathBudget.t) : t = {
    math = m,
    maxAlgDim = #maxAlgDim b,
    maxGbDegree = #maxGbDegree b,
    maxGbPolys = #maxGbPolys b,
    maxGbOverlaps = #maxGbOverlaps b,
    maxResolutionDeg = #maxResolutionDeg b,
    maxCliffordDim = #maxCliffordDim b,
    maxGroupOrder = #maxGroupOrder b
  }

  fun checkRange (limit : int, label : string, oper : string, value : int) : unit =
    if value < 0 orelse value > limit then
      MathError.raiseError
        (MathError.Budget, oper,
         label ^ " " ^ Int.toString value ^ " exceeds budget (0.." ^ Int.toString limit ^ ")")
    else ()

  fun checkAlgDim (b : t, oper : string, d : int) : unit =
    checkRange (#maxAlgDim b, "algebra dimension", oper, d)

  fun checkGbDegree (b : t, oper : string, deg : int) : unit =
    checkRange (#maxGbDegree b, "Groebner basis degree", oper, deg)

  fun checkGbPolys (b : t, oper : string, n : int) : unit =
    checkRange (#maxGbPolys b, "Groebner basis polynomial count", oper, n)

  fun checkGbOverlaps (b : t, oper : string, n : int) : unit =
    checkRange (#maxGbOverlaps b, "Groebner basis overlap count", oper, n)

  fun checkResolutionDeg (b : t, oper : string, deg : int) : unit =
    checkRange (#maxResolutionDeg b, "projective resolution degree", oper, deg)

  fun checkCliffordDim (b : t, oper : string, n : int) : unit =
    checkRange (#maxCliffordDim b, "Clifford space dimension", oper, n)

  fun checkGroupOrder (b : t, oper : string, n : int) : unit =
    checkRange (#maxGroupOrder b, "group order", oper, n)
end
