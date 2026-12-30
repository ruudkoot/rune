(* Resource budgets for coding-theory algorithms paired with `MathBudget.t`.

   Caps enumerated codewords, Brouwer-Zimmermann minimum-weight search nodes,
   and iterative belief-propagation iterations to guarantee bounded memory
   inside a 16 MiB fixed-heap VM.

   Area: Mathematics

   Equivalents: Magma V2.30 `H165`, `H167`, `H171`, `MaximumTime`, `MaxIter`. *)
signature CODE_BUDGET =
sig
  (* ---- Budget record ---- *)

  (* Explicit ceilings enforced across linear, ring, Z_4, additive, LDPC, and quantum code algorithms. *)
  type t = {
    math : MathBudget.t,       (* Underlying arithmetic, polynomial, and dense matrix budget. *)
    maxCodewords : int,        (* Maximum codewords or syndromes enumerated in one operation. *)
    maxMinWeightNodes : int,   (* Maximum combinations visited during Brouwer-Zimmermann search. *)
    maxBpIters : int           (* Maximum belief-propagation decoding iterations. *)
  }

  (* Default workstation budget balanced for interactive and library coding theory. *)
  val default : t

  (* Tight budget proven safe inside a 16 MiB fixed-heap VM (`math/@bomb-bound`). *)
  val strict16MiB : t

  (* ---- Builders and guards ---- *)

  (* `withMath (b, m)` replaces the underlying `MathBudget.t` field of `b` with `m`. *)
  val withMath : t * MathBudget.t -> t

  (* `checkCodewords (b, oper, n)` checks `0 <= n <= #maxCodewords b`.

     Raises: `MathError.Error` with `Budget` if `n < 0` or `n > #maxCodewords b`. *)
  val checkCodewords : t * string * int -> unit

  (* `checkCodeSize (b, oper, n)` checks `0 <= n <= IntInf.fromInt (#maxCodewords b)`.

     Raises: `MathError.Error` with `Budget` if `n < 0` or `n > #maxCodewords b`. *)
  val checkCodeSize : t * string * IntInf.int -> unit

  (* `checkMinWeightNodes (b, oper, n)` checks `0 <= n <= #maxMinWeightNodes b`.

     Raises: `MathError.Error` with `Budget` if `n < 0` or `n > #maxMinWeightNodes b`. *)
  val checkMinWeightNodes : t * string * int -> unit

  (* `checkBpIters (b, oper, n)` checks `1 <= n <= #maxBpIters b`.

     Raises: `MathError.Error` with `Budget` if `n < 1` or `n > #maxBpIters b`. *)
  val checkBpIters : t * string * int -> unit
end
