(* Explicit resource budgets preventing DoS allocation across polynomial,
   matrix, factoring, number-field, modular-form, and data-loading algorithms.

   Area: Mathematics

   Equivalents: PARI/GP `parisizemax`, `factorlimit`, `primelimit`. *)
signature MATH_BUDGET =
sig
  (* ---- Budget record ---- *)

  (* Explicit ceilings enforced before large allocations or exponential searches. *)
  type t = {
    maxBits : int,          (* Maximum integer or working precision bit length. *)
    maxDegree : int,        (* Maximum polynomial or field extension degree. *)
    maxMatrixDim : int,     (* Maximum dense matrix dimension (`rows` or `cols`). *)
    maxSeriesTerms : int,   (* Maximum power-series or q-expansion truncation order. *)
    maxIters : int,         (* Maximum solver, lattice, or sieve iterations. *)
    maxFactorWork : int,    (* Maximum ECM/MPQS curve or relation budget. *)
    maxDataBytes : int      (* Maximum external PARI data file size read into memory. *)
  }

  (* Default workstation budget balanced for interactive and library use. *)
  val default : t

  (* Tight budget proven safe inside a 16 MiB fixed-heap VM (`math/@bomb-bound`). *)
  val strict16MiB : t

  (* ---- Guards ---- *)

  (* `checkBits (b, oper, bits)` raises `MathError.Error` with `Budget` if `bits <= 0` or `bits > #maxBits b`.

     Raises: `MathError.Error` when `bits` exceeds `#maxBits b` or is non-positive. *)
  val checkBits : t * string * int -> unit

  (* `checkDegree (b, oper, deg)` raises `MathError.Error` with `Budget` if `deg < 0` or `deg > #maxDegree b`.

     Raises: `MathError.Error` when `deg` is negative or exceeds `#maxDegree b`. *)
  val checkDegree : t * string * int -> unit

  (* `checkMatrixDim (b, oper, r, c)` raises `MathError.Error` if `r` or `c` is negative or exceeds `#maxMatrixDim b`.

     Raises: `MathError.Error` on negative or oversized dimensions. *)
  val checkMatrixDim : t * string * int * int -> unit

  (* `checkSeriesTerms (b, oper, n)` raises `MathError.Error` if `n < 0` or `n > #maxSeriesTerms b`.

     Raises: `MathError.Error` on negative or oversized series order. *)
  val checkSeriesTerms : t * string * int -> unit

  (* `checkDataBytes (b, oper, n)` raises `MathError.Error` with `Budget` if `n < 0` or `n > #maxDataBytes b`.

     Raises: `MathError.Error` when a data size is negative or exceeds `#maxDataBytes b`. *)
  val checkDataBytes : t * string * int -> unit
end
