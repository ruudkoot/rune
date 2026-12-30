(* Finitely presented semigroups and monoids (`H86`), transformation
   representations, and Green's `L`, `R`, `H`, `D`, `J` relations.

   Provides semigroup Todd-Coxeter enumeration, finite transformation
   semigroups, idempotents, regularity, eggbox matrices, and Schutzenberger
   groups using 0-based right-action transformations `(i)(a * b) = ((i)a)b`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H86` (`Finitely Presented Semigroups`),
   `FreeSemigroup`, `FreeMonoid`, `ToddCoxeter`, `TransformationSemigroup`,
   `Idempotents`, `IsRegular`, `LClasses`, `RClasses`, `HClasses`, `DClasses`,
   `JClasses`, `SchutzenbergerGroup`; GAP 4.12.1 `semigroups` (`GreensDClasses`). *)
signature FP_SEMIGROUP =
sig
  (* ---- Types ---- *)

  (* Explicit group-theory resource budget matching `GROUP_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_group

  (* Word in 1-based positive semigroup/monoid generators `1..numGens`. *)
  type word = int vector

  (* Immutable finitely presented semigroup or monoid `<X | u_i = v_i>`. *)
  type t

  (* Full transformation on `{0, ..., m - 1}` stored as its 0-based image vector. *)
  type trans_elt = int vector

  (* Enumerated finite transformation semigroup carrying degree, generators, and closed element set. *)
  type trans_semigroup

  (* Single Green equivalence class (`L`, `R`, `H`, or `J` class). *)
  type green_class = {
    rep : trans_elt,
    elements : trans_elt list,
    isRegular : bool
  }

  (* Green `D`-class eggbox decomposition paired with its Schutzenberger permutation group. *)
  type green_d_class = {
    rep : trans_elt,
    lClasses : green_class list,
    rClasses : green_class list,
    hClassSize : int,
    isRegular : bool,
    schutzenberger : perm_group
  }

  (* Complete Green relation partition of a finite transformation semigroup. *)
  type green_structure = {
    lClasses : green_class list,
    rClasses : green_class list,
    hClasses : green_class list,
    dClasses : green_d_class list,
    jClasses : green_class list
  }

  (* ---- Presentation construction and inspection ---- *)

  (* `makeSemigroup (numGens, rels)` builds a finitely presented semigroup `<x_1, ..., x_n | rels>`.

     Raises: `MathError.Error` with `Domain` if `numGens < 1`, any word is empty, or any symbol is out of range. *)
  val makeSemigroup : int * (word * word) list -> t

  (* `makeMonoid (numGens, rels)` builds a finitely presented monoid `<x_1, ..., x_n | rels>` (empty word allowed).

     Raises: `MathError.Error` with `Domain` if `numGens < 0` or any symbol is out of range. *)
  val makeMonoid : int * (word * word) list -> t

  (* `isMonoid s` returns `true` iff `s` includes an explicit empty-word identity. *)
  val isMonoid : t -> bool

  (* `numGenerators s` returns the number of generators of `s`. *)
  val numGenerators : t -> int

  (* `relations s` returns the defining `(lhs, rhs)` word pairs of `s`. *)
  val relations : t -> (word * word) list

  (* ---- Semigroup Todd-Coxeter and finite transformation semigroups ---- *)

  (* `toTransformationSemigroup bdg s` runs semigroup Todd-Coxeter to build a faithful transformation rep.

     Returns `MathError.Undetermined` cleanly if state count exceeds `#maxCosets bdg`.

     Equivalents: Magma V2.30 `ToddCoxeter` on `SgpFP`. *)
  val toTransformationSemigroup : budget -> t -> (trans_semigroup, int) MathError.decision

  (* `fromTransformations bdg (deg, gens)` computes the transformation semigroup `<gens>` on `{0, ..., deg - 1}`.

     Raises: `MathError.Error` with `Domain` if any image entry lies outside `0..deg-1`.

     Equivalents: Magma V2.30 `TransformationSemigroup`. *)
  val fromTransformations : budget -> int * trans_elt list -> (trans_semigroup, int) MathError.decision

  (* `transDegree s` returns the transformation degree `m`. *)
  val transDegree : trans_semigroup -> int

  (* `transOrder s` returns the exact number of elements `|s|`. *)
  val transOrder : trans_semigroup -> int

  (* `transElements s` returns all enumerated transformations of `s`. *)
  val transElements : trans_semigroup -> trans_elt list

  (* `transMul (a, b)` computes the right-action composite `(i)(a * b) = ((i)a)b`.

     Raises: `MathError.Error` with `DimensionMismatch` if degrees differ. *)
  val transMul : trans_elt * trans_elt -> trans_elt

  (* `transMember (s, x)` returns `true` iff `x` belongs to `s`. *)
  val transMember : trans_semigroup * trans_elt -> bool

  (* `idempotents s` returns all idempotents `e in s` satisfying `e * e = e`.

     Equivalents: Magma V2.30 `Idempotents`. *)
  val idempotents : trans_semigroup -> trans_elt list

  (* `isRegular s` returns `true` iff every element `x in s` has `y in s` with `x * y * x = x`.

     Equivalents: Magma V2.30 `IsRegular`. *)
  val isRegular : trans_semigroup -> bool

  (* `isInverse s` returns `true` iff `s` is regular and its idempotents commute pairwise. *)
  val isInverse : trans_semigroup -> bool

  (* `isGroup s` returns `true` iff `s` is a finite group (single `H`-class and regular). *)
  val isGroup : trans_semigroup -> bool

  (* ---- Green's L, R, H, D, J relations and Schutzenberger groups ---- *)

  (* `greenRelations bdg s` computes all Green classes and Schutzenberger groups of `s`.

     Equivalents: Magma V2.30 `LClasses`, `RClasses`, `HClasses`, `DClasses`, `JClasses`. *)
  val greenRelations : budget -> trans_semigroup -> green_structure

  (* `lClass (s, x)` computes the Green `L`-class of `x` in `s`. *)
  val lClass : trans_semigroup * trans_elt -> green_class

  (* `rClass (s, x)` computes the Green `R`-class of `x` in `s`. *)
  val rClass : trans_semigroup * trans_elt -> green_class

  (* `hClass (s, x)` computes the Green `H`-class `L(x) cap R(x)` of `x` in `s`. *)
  val hClass : trans_semigroup * trans_elt -> green_class

  (* `dClass bdg (s, x)` computes the Green `D`-class of `x` together with its Schutzenberger group. *)
  val dClass : budget -> trans_semigroup * trans_elt -> green_d_class

  (* `schutzenbergerGroup bdg (s, x)` computes the Schutzenberger permutation group of `H(x)`.

     Equivalents: Magma V2.30 `SchutzenbergerGroup`. *)
  val schutzenbergerGroup : budget -> trans_semigroup * trans_elt -> perm_group

  (* `eggboxMatrix d` returns the `|rClasses| x |lClasses|` boolean matrix marking regular `H`-classes containing an idempotent. *)
  val eggboxMatrix : green_d_class -> bool vector vector
end
