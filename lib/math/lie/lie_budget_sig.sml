(* Resource budgets for Lie theory, Coxeter systems, root data, quantum groups,
   Kac-Moody algebras, and representation algorithms paired with `MathBudget.t`.

   Caps Lie algebra dimensions, root enumerations, Weyl/Coxeter orbit sizes,
   PBW/Hall-Shirshov degrees, weight-diagram dimensions, Kazhdan-Lusztig
   recursion lengths, and Kac-Moody root heights to guarantee bounded memory
   inside a 16 MiB fixed-heap VM.

   Area: Mathematics

   Equivalents: Magma V2.30 `H104`-`H114`, `H76`. *)
signature LIE_BUDGET =
sig
  (* ---- Budget record ---- *)

  (* Explicit resource ceilings enforced across Lie-theoretic and reductive-group algorithms. *)
  type t = {
    math : MathBudget.t,       (* Underlying arithmetic, polynomial, and dense matrix budget. *)
    maxLieDim : int,           (* Maximum finite Lie algebra dimension for structure-constant and Chevalley algebras. *)
    maxRoots : int,            (* Maximum total roots generated in root systems or truncated Kac-Moody root sets. *)
    maxWeylOrder : int,        (* Maximum Coxeter, Weyl, or reflection group elements enumerated in one query. *)
    maxPbwDegree : int,        (* Maximum filtration or Hall/Shirshov degree in UEA, FP Lie, and quantum algebras. *)
    maxWeightDim : int,        (* Maximum module dimension, weight count, or crystal vertex count in one query. *)
    maxKlLength : int,         (* Maximum Coxeter length or Bruhat interval size for Kazhdan-Lusztig recursion. *)
    maxKmHeight : int          (* Maximum root height for Kac-Moody Peterson/Berman-Moody and Weyl-Kac truncation. *)
  }

  (* Default workstation budget balanced for interactive and library Lie theory. *)
  val default : t

  (* Tight budget proven safe inside a 16 MiB fixed-heap VM. *)
  val strict16MiB : t

  (* ---- Builders and guards ---- *)

  (* `withMath (b, m)` replaces the underlying `MathBudget.t` field of `b` with `m`. *)
  val withMath : t * MathBudget.t -> t

  (* `checkLieDim (b, oper, d)` checks `0 <= d <= #maxLieDim b`.

     Raises: `MathError.Error` with `Budget` if `d < 0` or `d > #maxLieDim b`. *)
  val checkLieDim : t * string * int -> unit

  (* `checkRoots (b, oper, n)` checks `0 <= n <= #maxRoots b`.

     Raises: `MathError.Error` with `Budget` if `n < 0` or `n > #maxRoots b`. *)
  val checkRoots : t * string * int -> unit

  (* `checkWeylOrder (b, oper, n)` checks `0 <= n <= #maxWeylOrder b`.

     Raises: `MathError.Error` with `Budget` if `n < 0` or `n > #maxWeylOrder b`. *)
  val checkWeylOrder : t * string * int -> unit

  (* `checkPbwDegree (b, oper, deg)` checks `0 <= deg <= #maxPbwDegree b`.

     Raises: `MathError.Error` with `Budget` if `deg < 0` or `deg > #maxPbwDegree b`. *)
  val checkPbwDegree : t * string * int -> unit

  (* `checkWeightDim (b, oper, n)` checks `0 <= n <= #maxWeightDim b`.

     Raises: `MathError.Error` with `Budget` if `n < 0` or `n > #maxWeightDim b`. *)
  val checkWeightDim : t * string * int -> unit

  (* `checkKlLength (b, oper, n)` checks `0 <= n <= #maxKlLength b`.

     Raises: `MathError.Error` with `Budget` if `n < 0` or `n > #maxKlLength b`. *)
  val checkKlLength : t * string * int -> unit

  (* `checkKmHeight (b, oper, h)` checks `0 <= h <= #maxKmHeight b`.

     Raises: `MathError.Error` with `Budget` if `h < 0` or `h > #maxKmHeight b`. *)
  val checkKmHeight : t * string * int -> unit
end
