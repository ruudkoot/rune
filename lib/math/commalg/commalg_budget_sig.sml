(* Resource budgets for commutative algebra algorithms (F4, FGLM, Groebner
   walk, primary decomposition, Mora standard bases, minimal free resolutions,
   invariant theory, and differential operator factorization), pairing
   `MathBudget.t` with sparse Macaulay matrix and Groebner ceilings.

   Area: Mathematics

   Equivalents: Magma `SetVerbose`, memory limits; Singular `option(prot)`. *)
signature COMM_ALG_BUDGET =
sig
  (* Explicit resource ceilings enforced across all `lib/math/commalg` engines. *)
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

  (* Default workstation commutative algebra budget. *)
  val default : t

  (* Tight budget proven safe inside a 16 MiB fixed-heap VM (`math/@bomb-bound`). *)
  val strict16MiB : t

  (* `fromMathBudget mb` derives a commutative algebra budget bounded by `mb`. *)
  val fromMathBudget : MathBudget.t -> t

  (* `toGroebnerBudget b` projects `b` to a `GroebnerCtx.budget`. *)
  val toGroebnerBudget : t -> GroebnerCtx.budget

  (* `toSparseBudget b` projects `b` to a `SparseExactCore.budget`. *)
  val toSparseBudget : t -> SparseExactCore.budget

  (* `checkMatrixDim (b, oper, rows, cols)` raises `MathError.Error` with `Budget` if matrix dimensions exceed `b`.

     Raises: `MathError.Error` on negative or oversized dimensions. *)
  val checkMatrixDim : t * string * int * int -> unit

  (* `checkBasisSize (b, oper, sz)` raises `MathError.Error` with `Budget` if `sz` exceeds `#maxBasisSize b`.

     Raises: `MathError.Error` on oversized basis size. *)
  val checkBasisSize : t * string * int -> unit

  (* `checkDegree (b, oper, deg)` raises `MathError.Error` with `Budget` if `deg` exceeds `#maxDegree b`.

     Raises: `MathError.Error` on negative or oversized degree. *)
  val checkDegree : t * string * int -> unit
end
