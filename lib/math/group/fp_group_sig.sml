(* Finitely presented groups (`H79`-`H80`): presentations `<X | R>`, Tietze
   simplification, Reidemeister-Schreier rewriting, and abelianization.

   Provides abelian invariants, Tietze moves, Reidemeister-Schreier subgroup
   presentations, quotients, direct and free products, and bounded
   semi-decidable triviality and order procedures.

   Area: Mathematics

   Equivalents: Magma V2.30 `H79` (`Introduction to FP-Groups`),
   `H80` (`Finitely Presented Groups`), `quo`, `AbelianInvariants`,
   `Simplify`, `Rewrite`, `DirectProduct`, `FreeProduct`, `Order`,
   `CosetImage`; GAP 4.12.1 `FpGroup`, `SimplifiedFpGroup`,
   `PresentationSubgroupRrs`. *)
signature FP_GROUP =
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

  (* Free group handle (`FREE_GROUP.t`, refined via `where type`). *)
  type free_group

  (* Freely reduced word (`FREE_GROUP.word`, refined via `where type`). *)
  eqtype word

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_group

  (* Immutable finitely presented group `<X | R>`. *)
  type t

  (* Presentation transformed by Tietze or Reidemeister-Schreier maps with word translations. *)
  type tietze_result = {
    group : t,
    forward : word -> word,
    backward : word -> word
  }

  (* ---- Construction and inspection ---- *)

  (* `make (fg, relators)` constructs the finitely presented group `fg / <<relators>>`.

     Equivalents: Magma V2.30 `quo<F | R>`. *)
  val make : free_group * word list -> t

  (* `fromRelators (numGens, rawRelators)` builds `<x_1, ..., x_n | rawRelators>` directly from signed `int vector`s.

     Raises: `MathError.Error` with `Domain` if `numGens < 0` or any relator has invalid generator indices. *)
  val fromRelators : int * int vector list -> t

  (* `fromEquations (fg, eqns)` builds `fg / <<u * v^-1 : (u, v) in eqns>>`. *)
  val fromEquations : free_group * (word * word) list -> t

  (* `freeGroup g` returns the ambient free group `fg` of `g`. *)
  val freeGroup : t -> free_group

  (* `numGenerators g` returns the number of generators of `g`. *)
  val numGenerators : t -> int

  (* `generators g` returns the generator words of `g`. *)
  val generators : t -> word list

  (* `relators g` returns the defining relator words of `g`. *)
  val relators : t -> word list

  (* `toString g` formats `<X | R>` in readable ASCII notation. *)
  val toString : t -> string

  (* ---- Abelianization, Tietze transformations, products, and quotients ---- *)

  (* `abelianInvariants g` computes the exact abelianization `g / [g, g]` via `AbelianGroup.fromRelations`.

     Equivalents: Magma V2.30 `AbelianQuotientInvariants`. *)
  val abelianInvariants : t -> AbelianGroup.t

  (* `simplify bdg g` applies Tietze eliminations and substring replacements to shrink `g`.

     Equivalents: Magma V2.30 `Simplify`. *)
  val simplify : budget -> t -> tietze_result

  (* `addGenerator (g, name, defWord)` adds a redundant generator `name = defWord` via a Tietze move.

     Equivalents: Magma V2.30 `AddGenerator`. *)
  val addGenerator : t * string * word -> t

  (* `addRelators (g, extraRels)` appends relators `extraRels` to form a quotient presentation.

     Equivalents: Magma V2.30 `AddRelation`. *)
  val addRelators : t * word list -> t

  (* `quotient (g, rels)` returns `g / <<rels>>` together with the canonical projection on words. *)
  val quotient : t * word list -> {quot : t, hom : (word, word) MathMap.hom}

  (* `directProduct (g1, g2)` constructs a presentation of `g1 x g2` with commuting relators.

     Equivalents: Magma V2.30 `DirectProduct` on `GrpFP`. *)
  val directProduct : t * t -> t

  (* `freeProduct (g1, g2)` constructs the disjoint-generator free product `g1 * g2`.

     Equivalents: Magma V2.30 `FreeProduct`. *)
  val freeProduct : t * t -> t

  (* ---- Reidemeister-Schreier and semi-decidable decision procedures ---- *)

  (* `rewriteSubgroup bdg (g, subGens)` computes a presentation of finite-index `<subGens> <= g` via Reidemeister-Schreier.

     Returns `MathError.Undetermined` cleanly if coset enumeration exceeds `#maxCosets bdg`.

     Equivalents: Magma V2.30 `Rewrite`. *)
  val rewriteSubgroup : budget -> t * word list -> (tietze_result, int) MathError.decision

  (* `isTrivial bdg g` attempts to decide whether `g` is trivial via abelianization, Tietze, and coset enumeration.

     Returns `Decided false` when a nontrivial quotient proves non-triviality, `Decided true` when
     triviality is proved, or `Undetermined` on budget exhaustion. *)
  val isTrivial : budget -> t -> (bool, string) MathError.decision

  (* `order bdg g` attempts to compute `|g|` via bounded Todd-Coxeter coset enumeration over `{1}`.

     Equivalents: Magma V2.30 `Order` on `GrpFP`. *)
  val order : budget -> t -> (IntInf.int, int) MathError.decision

  (* `toPermGroup bdg g` computes a faithful regular permutation rep of finite `g` via Todd-Coxeter.

     Returns `MathError.Undetermined` cleanly if coset count exceeds `#maxCosets bdg`.

     Equivalents: Magma V2.30 `CosetImage`, `PermutationGroup` on `GrpFP`. *)
  val toPermGroup : budget -> t -> ({group : perm_group, hom : (word, Perm.t) MathMap.hom}, int) MathError.decision
end
