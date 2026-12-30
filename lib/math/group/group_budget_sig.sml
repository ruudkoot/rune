(* Resource budgets for group-theoretic algorithms paired with `MathBudget.t`.

   Caps coset tables, partition-backtrack search nodes, Knuth-Bendix rewrite
   rules, automatic-group FSA states, enumerated subgroups, and composition-tree
   depth to guarantee bounded memory inside a 16 MiB fixed-heap VM.

   Area: Mathematics

   Equivalents: Magma V2.30 `CosetLimit`, `MaxRelationLength`, `MaxStates`. *)
signature GROUP_BUDGET =
sig
  (* ---- Budget record ---- *)

  (* Explicit ceilings enforced across permutation, matrix, soluble, and FP group algorithms. *)
  type t = {
    math : MathBudget.t,       (* Underlying arithmetic, polynomial, and dense matrix budget. *)
    maxCosets : int,           (* Maximum active cosets in Todd-Coxeter and low-index enumeration. *)
    maxBacktrackNodes : int,   (* Maximum search tree nodes in Leon partition backtrack and lattice searches. *)
    maxRewriteRules : int,     (* Maximum rewrite rules retained during Knuth-Bendix completion. *)
    maxFsaStates : int,        (* Maximum finite-state automaton states in automatic-group construction. *)
    maxSubgroups : int,        (* Maximum subgroups or conjugacy classes enumerated in one query. *)
    maxCompTreeDepth : int     (* Maximum recursion depth in Aschbacher composition-tree construction. *)
  }

  (* Default workstation budget balanced for interactive and library group theory. *)
  val default : t

  (* Tight budget proven safe inside a 16 MiB fixed-heap VM (`math/@bomb-bound`). *)
  val strict16MiB : t

  (* ---- Builders and guards ---- *)

  (* `withMath (b, m)` replaces the underlying `MathBudget.t` field of `b` with `m`. *)
  val withMath : t * MathBudget.t -> t

  (* `checkCosets (b, oper, n)` checks `0 <= n <= #maxCosets b`.

     Raises: `MathError.Error` with `Budget` if `n < 0` or `n > #maxCosets b`. *)
  val checkCosets : t * string * int -> unit

  (* `checkBacktrackNodes (b, oper, n)` checks `0 <= n <= #maxBacktrackNodes b`.

     Raises: `MathError.Error` with `Budget` if `n < 0` or `n > #maxBacktrackNodes b`. *)
  val checkBacktrackNodes : t * string * int -> unit

  (* `checkRewriteRules (b, oper, n)` checks `0 <= n <= #maxRewriteRules b`.

     Raises: `MathError.Error` with `Budget` if `n < 0` or `n > #maxRewriteRules b`. *)
  val checkRewriteRules : t * string * int -> unit

  (* `checkFsaStates (b, oper, n)` checks `0 <= n <= #maxFsaStates b`.

     Raises: `MathError.Error` with `Budget` if `n < 0` or `n > #maxFsaStates b`. *)
  val checkFsaStates : t * string * int -> unit

  (* `checkSubgroups (b, oper, n)` checks `0 <= n <= #maxSubgroups b`.

     Raises: `MathError.Error` with `Budget` if `n < 0` or `n > #maxSubgroups b`. *)
  val checkSubgroups : t * string * int -> unit

  (* `checkCompTreeDepth (b, oper, d)` checks `0 <= d <= #maxCompTreeDepth b`.

     Raises: `MathError.Error` with `Budget` if `d < 0` or `d > #maxCompTreeDepth b`. *)
  val checkCompTreeDepth : t * string * int -> unit
end
