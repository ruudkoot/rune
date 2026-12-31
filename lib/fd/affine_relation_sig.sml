(* Immutable weighted union-find for exact `IntInf.int` affine equivalences.

   Maintains cycle-free canonical variable relations `x = coeff * y + offset`
   for CP and CP-SAT presolve substitution.

   Area: Logic and solvers

   Equivalents: Google OR-Tools v10.0 `ortools/util/affine_relation.h`
   (`AffineRelation`).

   See also: `FD_DOMAIN`, `FD_SOLVER` *)
signature AFFINE_RELATION =
sig
  (* Immutable set of exact affine equivalences over 0-based variable indices. *)
  type t

  (* Canonical representation of `x = coeff * representative + offset` (`coeff <> 0`). *)
  type relation = {
    representative : int, (* Canonical root variable index (`>= 0`). *)
    coeff : IntInf.int,   (* Exact non-zero multiplicative scale factor. *)
    offset : IntInf.int   (* Exact additive offset. *)
  }

  (* Outcome of attempting to assert `x = coeff * y + offset`. *)
  datatype try_result =
      Added of t        (* New equivalence recorded consistently. *)
    | AlreadyImplied    (* Equivalence was already implied by existing relations. *)
    | Conflicting       (* Equivalence contradicts or cannot merge with existing relations. *)

  (* Empty affine relation store with zero equivalences. *)
  val empty : t

  (* `numRelations rel` returns the number of non-trivial variable equivalences stored in `rel`. *)
  val numRelations : t -> int

  (* `tryAdd (x, y, coeff, offset) rel` asserts `x = coeff * y + offset` (`coeff <> 0`).

     Prefers keeping smaller or designated canonical representatives and rejects
     non-divisible fractional merges cleanly without mutating `rel`.

     Raises: `Domain` if `x < 0`, `y < 0`, or `coeff = 0`. *)
  val tryAdd : int * int * IntInf.int * IntInf.int -> t -> try_result

  (* `get (x, rel)` returns the canonical `relation` expressing `x` in terms of its root representative.

     Variables never added map to `{representative = x, coeff = 1, offset = 0}`.

     Raises: `Domain` if `x < 0`. *)
  val get : int * t -> relation

  (* `classSize (x, rel)` returns the number of variables sharing `x`'s equivalence class.

     Raises: `Domain` if `x < 0`. *)
  val classSize : int * t -> int

  (* `ignoreFromClassSize (x, rel)` excludes variable `x` from representative selection heuristics.

     Raises: `Domain` if `x < 0`. *)
  val ignoreFromClassSize : int * t -> t

  (* `allRelations rel` lists every non-root `(var, relation)` mapping in ascending `var` order. *)
  val allRelations : t -> (int * relation) list
end
