(* Resource budgets for coding-theory algorithms paired with `MathBudget.t`.

   Implements: CODE_BUDGET *)
structure CodeBudget :> CODE_BUDGET =
struct
  type t = {
    math : MathBudget.t,
    maxCodewords : int,
    maxMinWeightNodes : int,
    maxBpIters : int
  }

  val default : t = {
    math = MathBudget.default,
    maxCodewords = 262144,
    maxMinWeightNodes = 500000,
    maxBpIters = 200
  }

  val strict16MiB : t = {
    math = MathBudget.strict16MiB,
    maxCodewords = 8192,
    maxMinWeightNodes = 16384,
    maxBpIters = 50
  }

  fun withMath (b : t, m : MathBudget.t) : t = {
    math = m,
    maxCodewords = #maxCodewords b,
    maxMinWeightNodes = #maxMinWeightNodes b,
    maxBpIters = #maxBpIters b
  }

  fun checkBound (lo : int, hi : int, label : string, oper : string, n : int) : unit =
    if n < lo orelse n > hi then
      MathError.raiseError
        (MathError.Budget, oper,
         label ^ " " ^ Int.toString n ^ " exceeds budget ("
         ^ Int.toString lo ^ ".." ^ Int.toString hi ^ ")")
    else ()

  fun checkCodewords (b : t, oper : string, n : int) : unit =
    checkBound (0, #maxCodewords b, "codeword count", oper, n)

  fun checkCodeSize (b : t, oper : string, n : IntInf.int) : unit =
    let
      val lim = IntInf.fromInt (#maxCodewords b)
    in
      if IntInf.< (n, IntInf.fromInt 0) orelse IntInf.> (n, lim) then
        MathError.raiseError
          (MathError.Budget, oper,
           "code size " ^ IntInf.toString n ^ " exceeds budget (max "
           ^ Int.toString (#maxCodewords b) ^ ")")
      else ()
    end

  fun checkMinWeightNodes (b : t, oper : string, n : int) : unit =
    checkBound (0, #maxMinWeightNodes b, "minimum-weight node count", oper, n)

  fun checkBpIters (b : t, oper : string, n : int) : unit =
    checkBound (1, #maxBpIters b, "BP iteration count", oper, n)
end
