(* Explicit resource budgets preventing DoS allocation across mathematical
   algorithms and data loaders. *)

structure MathBudget :> MATH_BUDGET =
struct
  type t = {
    maxBits : int,
    maxDegree : int,
    maxMatrixDim : int,
    maxSeriesTerms : int,
    maxIters : int,
    maxFactorWork : int,
    maxDataBytes : int
  }

  val default : t = {
    maxBits = 1048576,
    maxDegree = 4096,
    maxMatrixDim = 512,
    maxSeriesTerms = 4096,
    maxIters = 1000000,
    maxFactorWork = 500000,
    maxDataBytes = 8388608
  }

  val strict16MiB : t = {
    maxBits = 65536,
    maxDegree = 256,
    maxMatrixDim = 128,
    maxSeriesTerms = 256,
    maxIters = 100000,
    maxFactorWork = 50000,
    maxDataBytes = 524288
  }

  fun checkBits (b : t, oper : string, bits : int) : unit =
    if bits <= 0 orelse bits > #maxBits b then
      MathError.raiseError
        (MathError.Budget, oper,
         "bit precision " ^ Int.toString bits ^ " exceeds budget (1.." ^ Int.toString (#maxBits b) ^ ")")
    else ()

  fun checkDegree (b : t, oper : string, deg : int) : unit =
    if deg < 0 orelse deg > #maxDegree b then
      MathError.raiseError
        (MathError.Budget, oper,
         "degree " ^ Int.toString deg ^ " exceeds budget (0.." ^ Int.toString (#maxDegree b) ^ ")")
    else ()

  fun checkMatrixDim (b : t, oper : string, r : int, c : int) : unit =
    if r < 0 orelse c < 0 orelse r > #maxMatrixDim b orelse c > #maxMatrixDim b then
      MathError.raiseError
        (MathError.Budget, oper,
         "matrix dimensions " ^ Int.toString r ^ "x" ^ Int.toString c
         ^ " exceed budget (max " ^ Int.toString (#maxMatrixDim b) ^ ")")
    else ()

  fun checkSeriesTerms (b : t, oper : string, n : int) : unit =
    if n < 0 orelse n > #maxSeriesTerms b then
      MathError.raiseError
        (MathError.Budget, oper,
         "series order " ^ Int.toString n ^ " exceeds budget (0.." ^ Int.toString (#maxSeriesTerms b) ^ ")")
    else ()

  fun checkDataBytes (b : t, oper : string, n : int) : unit =
    if n < 0 orelse n > #maxDataBytes b then
      MathError.raiseError
        (MathError.Budget, oper,
         "data size " ^ Int.toString n ^ " bytes exceeds budget (max " ^ Int.toString (#maxDataBytes b) ^ ")")
    else ()
end
