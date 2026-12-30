(* Resource budgets for commutative algebra algorithms pairing `MathBudget.t`
   with sparse Macaulay matrix and Groebner ceilings.

   Implements: COMM_ALG_BUDGET *)

structure CommAlgBudget :> COMM_ALG_BUDGET =
struct
  type t = {
    math : MathBudget.t,
    maxSPolys : int,
    maxMatrixRows : int,
    maxMatrixCols : int,
    maxNnz : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  val default : t = {
    math = MathBudget.default,
    maxSPolys = 5000,
    maxMatrixRows = 4096,
    maxMatrixCols = 8192,
    maxNnz = 2000000,
    maxBasisSize = 256,
    maxDegree = 64,
    maxTerms = 20000
  }

  val strict16MiB : t = {
    math = MathBudget.strict16MiB,
    maxSPolys = 250,
    maxMatrixRows = 256,
    maxMatrixCols = 512,
    maxNnz = 65536,
    maxBasisSize = 48,
    maxDegree = 16,
    maxTerms = 2000
  }

  fun fromMathBudget (mb : MathBudget.t) : t = {
    math = mb,
    maxSPolys = Int.min (#maxIters mb, 5000),
    maxMatrixRows = Int.min (#maxMatrixDim mb * 8, 4096),
    maxMatrixCols = Int.min (#maxMatrixDim mb * 16, 8192),
    maxNnz = Int.min (#maxIters mb * 2, 2000000),
    maxBasisSize = Int.min (#maxMatrixDim mb, 256),
    maxDegree = Int.min (#maxDegree mb, 64),
    maxTerms = Int.min (#maxIters mb * 4, 20000)
  }

  fun toGroebnerBudget (b : t) : GroebnerCtx.budget = {
    math = #math b,
    maxSPolys = #maxSPolys b,
    maxBasisSize = #maxBasisSize b,
    maxDegree = #maxDegree b,
    maxTerms = #maxTerms b
  }

  fun toSparseBudget (b : t) : SparseExactCore.budget = {
    maxNnz = #maxNnz b,
    maxFillFactor = 256,
    maxIters = Int.max (1000, #maxIters (#math b))
  }

  fun checkMatrixDim (b : t, oper : string, rows : int, cols : int) : unit =
    if rows < 0 orelse cols < 0
       orelse rows > #maxMatrixRows b orelse cols > #maxMatrixCols b
    then
      MathError.raiseError
        (MathError.Budget, oper,
         "matrix dimensions " ^ Int.toString rows ^ "x" ^ Int.toString cols
         ^ " exceed budget (max " ^ Int.toString (#maxMatrixRows b)
         ^ "x" ^ Int.toString (#maxMatrixCols b) ^ ")")
    else ()

  fun checkBasisSize (b : t, oper : string, sz : int) : unit =
    if sz < 0 orelse sz > #maxBasisSize b then
      MathError.raiseError
        (MathError.Budget, oper,
         "basis size " ^ Int.toString sz
         ^ " exceeds budget (max " ^ Int.toString (#maxBasisSize b) ^ ")")
    else ()

  fun checkDegree (b : t, oper : string, deg : int) : unit =
    if deg < 0 orelse deg > #maxDegree b then
      MathError.raiseError
        (MathError.Budget, oper,
         "degree " ^ Int.toString deg
         ^ " exceeds budget (0.." ^ Int.toString (#maxDegree b) ^ ")")
    else ()
end
