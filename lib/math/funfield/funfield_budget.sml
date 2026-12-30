(* Explicit resource budgets for function field algorithms.

   Implements: FUNFIELD_BUDGET *)

structure FunFieldBudget :> FUNFIELD_BUDGET =
struct
  type t = {
    math : MathBudget.t,
    maxExtensionDegree : int,
    maxPolyDegree : int,
    maxOrderIters : int,
    maxPlaces : int,
    maxSeriesPrec : int,
    maxRiemannRochDim : int,
    maxClassGroupIters : int,
    maxWittLength : int
  }

  val default : t = {
    math = MathBudget.default,
    maxExtensionDegree = 64,
    maxPolyDegree = 4096,
    maxOrderIters = 256,
    maxPlaces = 8192,
    maxSeriesPrec = 512,
    maxRiemannRochDim = 256,
    maxClassGroupIters = 50000,
    maxWittLength = 32
  }

  val strict16MiB : t = {
    math = MathBudget.strict16MiB,
    maxExtensionDegree = 16,
    maxPolyDegree = 256,
    maxOrderIters = 64,
    maxPlaces = 1024,
    maxSeriesPrec = 128,
    maxRiemannRochDim = 64,
    maxClassGroupIters = 5000,
    maxWittLength = 8
  }

  fun fromMathBudget (mb : MathBudget.t) : t = {
    math = mb,
    maxExtensionDegree = Int.min (64, Int.max (1, #maxDegree mb)),
    maxPolyDegree = Int.max (1, #maxDegree mb),
    maxOrderIters = Int.min (256, Int.max (1, #maxIters mb)),
    maxPlaces = Int.min (8192, Int.max (1, #maxIters mb)),
    maxSeriesPrec = Int.min (512, Int.max (1, #maxSeriesTerms mb)),
    maxRiemannRochDim = Int.min (256, Int.max (1, #maxMatrixDim mb)),
    maxClassGroupIters = Int.min (50000, Int.max (1, #maxIters mb)),
    maxWittLength = Int.min (32, Int.max (1, #maxDegree mb))
  }

  fun checkExtensionDegree (b : t, oper : string, deg : int) : unit =
    if deg < 1 orelse deg > #maxExtensionDegree b then
      MathError.raiseError
        (MathError.Budget, oper,
         "extension degree " ^ Int.toString deg
         ^ " exceeds budget (1.." ^ Int.toString (#maxExtensionDegree b) ^ ")")
    else ()

  fun checkPolyDegree (b : t, oper : string, deg : int) : unit =
    if deg < 0 orelse deg > #maxPolyDegree b then
      MathError.raiseError
        (MathError.Budget, oper,
         "polynomial degree " ^ Int.toString deg
         ^ " exceeds budget (0.." ^ Int.toString (#maxPolyDegree b) ^ ")")
    else ()

  fun checkOrderIters (b : t, oper : string, iters : int) : unit =
    if iters < 0 orelse iters > #maxOrderIters b then
      MathError.raiseError
        (MathError.Budget, oper,
         "order enlargement iterations " ^ Int.toString iters
         ^ " exceed budget (0.." ^ Int.toString (#maxOrderIters b) ^ ")")
    else ()

  fun checkPlaces (b : t, oper : string, count : int) : unit =
    if count < 0 orelse count > #maxPlaces b then
      MathError.raiseError
        (MathError.Budget, oper,
         "place count " ^ Int.toString count
         ^ " exceeds budget (0.." ^ Int.toString (#maxPlaces b) ^ ")")
    else ()

  fun checkSeriesPrec (b : t, oper : string, prec : int) : unit =
    if prec < 0 orelse prec > #maxSeriesPrec b then
      MathError.raiseError
        (MathError.Budget, oper,
         "local series precision " ^ Int.toString prec
         ^ " exceeds budget (0.." ^ Int.toString (#maxSeriesPrec b) ^ ")")
    else ()

  fun checkWittLength (b : t, oper : string, len : int) : unit =
    if len < 1 orelse len > #maxWittLength b then
      MathError.raiseError
        (MathError.Budget, oper,
         "Witt vector length " ^ Int.toString len
         ^ " exceeds budget (1.." ^ Int.toString (#maxWittLength b) ^ ")")
    else ()
end
