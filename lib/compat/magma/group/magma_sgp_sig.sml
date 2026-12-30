(* Magma V2.30 typed compatibility facades for finitely presented semigroups
   (`H86`) and monoids given by rewrite systems (`H87`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H86` (`Finitely Presented Semigroups`),
   `H87` (`Monoids Given by Rewrite Systems`). *)

(* Magma V2.30 finitely presented semigroup and Green's relations facade (`H86`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H86` (`Finitely Presented Semigroups`),
   `ToddCoxeter`, `TransformationSemigroup`, `Idempotents`, `IsRegular`,
   `LClasses`, `RClasses`, `HClasses`, `DClasses`, `JClasses`,
   `SchutzenbergerGroup`. *)
signature MAGMA_SGP_FP =
sig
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
  type perm_grp

  (* Finitely presented semigroup/monoid handle (`FP_SEMIGROUP.t`, refined via `where type`). *)
  type sgp

  (* Finite transformation semigroup handle (`FP_SEMIGROUP.trans_semigroup`, refined via `where type`). *)
  type trans_sgp

  (* Positive generator word. *)
  type word = int vector

  (* 0-based full transformation image vector. *)
  type trans_elt = int vector

  (* Single Green equivalence class matching `FP_SEMIGROUP.green_class`. *)
  type green_class = {
    rep : trans_elt,
    elements : trans_elt list,
    isRegular : bool
  }

  (* Green `D`-class record matching `FP_SEMIGROUP.green_d_class`. *)
  type green_d_class = {
    rep : trans_elt,
    lClasses : green_class list,
    rClasses : green_class list,
    hClassSize : int,
    isRegular : bool,
    schutzenberger : perm_grp
  }

  (* `FPSemigroup (n, rels)` builds `<x_1, ..., x_n | rels>` as a semigroup. *)
  val FPSemigroup : int * (word * word) list -> sgp

  (* `FPMonoid (n, rels)` builds `<x_1, ..., x_n | rels>` as a monoid. *)
  val FPMonoid : int * (word * word) list -> sgp

  (* `ToddCoxeter bdg s` enumerates `s` into a finite transformation semigroup. *)
  val ToddCoxeter : budget -> sgp -> (trans_sgp, int) MathError.decision

  (* `TransformationSemigroup bdg (deg, gens)` closes `<gens>` on `{0, ..., deg - 1}`. *)
  val TransformationSemigroup : budget -> int * trans_elt list -> (trans_sgp, int) MathError.decision

  (* `Order s` returns `|s|`. *)
  val Order : trans_sgp -> int

  (* `Idempotents s` returns all idempotents of `s`. *)
  val Idempotents : trans_sgp -> trans_elt list

  (* `IsRegular s` tests whether `s` is a regular semigroup. *)
  val IsRegular : trans_sgp -> bool

  (* `IsInverse s` tests whether `s` is an inverse semigroup. *)
  val IsInverse : trans_sgp -> bool

  (* `LClasses bdg s` returns all Green `L`-classes of `s`. *)
  val LClasses : budget -> trans_sgp -> green_class list

  (* `RClasses bdg s` returns all Green `R`-classes of `s`. *)
  val RClasses : budget -> trans_sgp -> green_class list

  (* `HClasses bdg s` returns all Green `H`-classes of `s`. *)
  val HClasses : budget -> trans_sgp -> green_class list

  (* `DClasses bdg s` returns all Green `D`-classes with Schutzenberger groups. *)
  val DClasses : budget -> trans_sgp -> green_d_class list

  (* `JClasses bdg s` returns all Green `J`-classes of `s`. *)
  val JClasses : budget -> trans_sgp -> green_class list

  (* `SchutzenbergerGroup bdg (s, x)` returns the Schutzenberger group of `H(x)`. *)
  val SchutzenbergerGroup : budget -> trans_sgp * trans_elt -> perm_grp
end

(* Magma V2.30 monoid rewrite-system compatibility facade (`H87`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H87` (`Monoids Given by Rewrite Systems`),
   `RWSMonoid`, `IsConfluent`, `Rules`, `Reduce`, `Order`. *)
signature MAGMA_MON_RWS =
sig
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

  (* Monoid rewrite system handle (`RWS_MONOID.t`, refined via `where type`). *)
  type mon

  (* Reduction ordering tag (`RWS_MONOID.ordering`, refined via `where type`). *)
  type ordering

  (* Positive 1-based monoid word. *)
  type word = int vector

  (* Oriented monoid rewrite rule `{lhs, rhs}`. *)
  type rule = {lhs : word, rhs : word}

  (* `RWSMonoid bdg (n, ord, rels)` builds and runs bounded Knuth-Bendix completion. *)
  val RWSMonoid : budget -> int * ordering * (word * word) list -> (mon, {system : mon, processedPairs : int}) MathError.decision

  (* `IsConfluent rws` returns `true` iff `rws` is confluent. *)
  val IsConfluent : mon -> bool

  (* `Rules rws` returns the oriented rewrite rules of `rws`. *)
  val Rules : mon -> rule list

  (* `Reduce (rws, w)` computes the normal form of `w` under `rws`. *)
  val Reduce : mon * word -> word

  (* `EqualWord (rws, u, v)` compares normal forms of `u` and `v`. *)
  val EqualWord : mon * word * word -> bool

  (* `OrderOpt bdg rws` computes the exact cardinality of confluent `rws` (`SOME k` or `NONE` if infinite). *)
  val OrderOpt : budget -> mon -> (IntInf.int option, int) MathError.decision
end
