(* Magma V2.30 compatibility facades for free and finitely presented groups
   (`H78`-`H80`).

   Covers free groups, presentations, Todd-Coxeter, Reidemeister-Schreier,
   Tietze, LowIndexSubgroups, and abelian/p/nilpotent/soluble/simple quotients.

   Area: Mathematics

   Equivalents: Magma V2.30 `H78`, `H79`, `H80`. *)

(* Magma V2.30 free group compatibility facade (`H78`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H78` (`Free Groups`), `FreeGroup`, `IsConjugate`,
   `ExponentSum`, `NielsenReduction`. *)
signature MAGMA_GRP_FREE =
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

  (* Free group handle (`FREE_GROUP.t`, refined via `where type`). *)
  type grp

  (* Freely reduced word (`FREE_GROUP.word`, refined via `where type`). *)
  eqtype word

  (* Finitely generated free subgroup (`FREE_GROUP.subgroup`, refined via `where type`). *)
  type subgrp

  (* `FreeGroup n` constructs `F_n`. *)
  val FreeGroup : int -> grp

  (* `Ngens g` returns the rank `n`. *)
  val Ngens : grp -> int

  (* `Generators g` returns `[x_1, ..., x_n]`. *)
  val Generators : grp -> word list

  (* `Word (g, letters)` validates and freely reduces signed 1-based `letters`. *)
  val Word : grp * int vector -> word

  (* `ElementToSequence w` returns the reduced signed `int vector` of `w`. *)
  val ElementToSequence : word -> int vector

  (* `ExponentSum (w, i)` returns the net exponent sum of generator `i` in `w`. *)
  val ExponentSum : word * int -> IntInf.int

  (* `IsConjugate (u, v)` returns `(true, SOME c)` with `c^-1 * u * c = v`, else `(false, NONE)`. *)
  val IsConjugate : word * word -> bool * word option

  (* `NielsenReduction bdg (g, gens)` computes a Nielsen-reduced free basis of `<gens>`. *)
  val NielsenReduction : budget -> grp * word list -> word list

  (* `Subgroup bdg (g, gens)` constructs the Stallings-folded subgroup `<gens> <= g`. *)
  val Subgroup : budget -> grp * word list -> subgrp

  (* `IsMember (w, h)` decides membership `w in h` via Stallings graph folding. *)
  val IsMember : word * subgrp -> bool

  (* `IndexOpt h` returns `SOME [F_n : h]` if finite index, else `NONE`. *)
  val IndexOpt : subgrp -> IntInf.int option

  (* `Meet bdg (h1, h2)` computes `h1 cap h2` via Stallings graph pullback. *)
  val Meet : budget -> subgrp * subgrp -> subgrp
end

(* Magma V2.30 finitely presented group compatibility facade (`H79`-`H80`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H79` (`Introduction to FP-Groups`), `H80`
   (`Finitely Presented Groups`), `quo`, `Simplify`, `Rewrite`, `ToddCoxeter`,
   `CosetTable`, `CosetAction`, `Index`, `Order`, `LowIndexSubgroups`,
   `AbelianQuotient`, `pQuotient`, `NilpotentQuotient`, `SolubleQuotient`,
   `SimpleQuotients`. *)
signature MAGMA_GRP_FP =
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

  (* Free group handle (`FREE_GROUP.t`, refined via `where type`). *)
  type free_grp

  (* Freely reduced word (`FREE_GROUP.word`, refined via `where type`). *)
  eqtype word

  (* Finitely presented group handle (`FP_GROUP.t`, refined via `where type`). *)
  type grp

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_grp

  (* Finite soluble PC group handle (`PC_GROUP.t`, refined via `where type`). *)
  type pc_grp

  (* PC group element (`PC_GROUP.elt`, refined via `where type`). *)
  eqtype pc_elt

  (* Polycyclic group handle (`GPC_GROUP.t`, refined via `where type`). *)
  type gpc_grp

  (* Polycyclic group element (`GPC_GROUP.elt`, refined via `where type`). *)
  eqtype gpc_elt

  (* Todd-Coxeter strategy tag (`TODD_COXETER.strategy`, refined via `where type`). *)
  type tc_strategy

  (* Coset table record matching `TODD_COXETER.coset_table`. *)
  type coset_table = {
    numCosets : int,
    numGens : int,
    image : int vector vector,
    invImage : int vector vector
  }

  (* Partial Todd-Coxeter progress matching `TODD_COXETER.partial_state`. *)
  type tc_partial = {
    definedCosets : int,
    activeCosets : int,
    maxCosetsReached : int
  }

  (* `FPGroup (fg, rels)` builds `fg / <<rels>>`. *)
  val FPGroup : free_grp * word list -> grp

  (* `FromRelators (n, rels)` builds `<x_1, ..., x_n | rels>`. *)
  val FromRelators : int * int vector list -> grp

  (* `Ngens g` returns the number of generators of `g`. *)
  val Ngens : grp -> int

  (* `Relations g` returns the defining relator words of `g`. *)
  val Relations : grp -> word list

  (* `AbelianQuotientInvariants g` returns `g / [g, g]` as `AbelianGroup.t`. *)
  val AbelianQuotientInvariants : grp -> AbelianGroup.t

  (* `Simplify bdg g` applies Tietze simplification returning `{group, forward, backward}`. *)
  val Simplify : budget -> grp -> {group : grp, forward : word -> word, backward : word -> word}

  (* `Rewrite bdg (g, subGens)` applies Reidemeister-Schreier rewriting for finite-index `<subGens> <= g`. *)
  val Rewrite : budget -> grp * word list -> ({group : grp, forward : word -> word, backward : word -> word}, int) MathError.decision

  (* `ToddCoxeter bdg opts (g, subGens)` enumerates cosets of `<subGens>` in `g`. *)
  val ToddCoxeter : budget -> {Strategy : tc_strategy, Standardize : bool} -> grp * word list -> (coset_table, tc_partial) MathError.decision

  (* `Index bdg (g, subGens)` computes `[g : <subGens>]` via Todd-Coxeter. *)
  val Index : budget -> grp * word list -> (int, tc_partial) MathError.decision

  (* `Order bdg g` attempts to compute `|g|` via bounded Todd-Coxeter. *)
  val Order : budget -> grp -> (IntInf.int, int) MathError.decision

  (* `CosetAction table` returns `(permGroup, genImages)` from complete `table`. *)
  val CosetAction : coset_table -> perm_grp * Perm.t vector

  (* `LowIndexSubgroups bdg opts g` enumerates conjugacy classes of subgroups with bounded index. *)
  val LowIndexSubgroups :
      budget -> {MinIndex : int, MaxIndex : int, NormalOnly : bool} -> grp
      -> ({index : int, subgroupGens : word list, cosetTable : coset_table, isNormal : bool} list, int) MathError.decision

  (* `AbelianQuotient g` returns `(abGroup, hom)` for `g / [g, g]`. *)
  val AbelianQuotient : grp -> AbelianGroup.t * (word, AbelianGroup.elt) MathMap.hom

  (* `pQuotient bdg opts g` computes the maximal `p`-quotient of bounded class. *)
  val pQuotient :
      budget -> {Prime : IntInf.int, Class : int, Exponent : IntInf.int option} -> grp
      -> pc_grp * (word, pc_elt) MathMap.hom

  (* `NilpotentQuotient bdg (g, c)` computes the largest class-`c` nilpotent quotient. *)
  val NilpotentQuotient : budget -> grp * int -> gpc_grp * (word, gpc_elt) MathMap.hom

  (* `SolubleQuotient bdg opts g` computes a bounded finite soluble quotient of `g`. *)
  val SolubleQuotient :
      budget -> {OrderBound : IntInf.int option, Primes : IntInf.int list option} -> grp
      -> (pc_grp * (word, pc_elt) MathMap.hom, string) MathError.decision

  (* `SimpleQuotients bdg (minOrd, maxOrd) g` finds epimorphisms of `g` onto simple groups in order range. *)
  val SimpleQuotients :
      budget -> IntInf.int * IntInf.int -> grp
      -> {name : string, quot : perm_grp, hom : (word, Perm.t) MathMap.hom} list

  (* `GQuotients bdg (g, target)` finds all epimorphisms `g ->> target` up to `Aut(target)`. *)
  val GQuotients : budget -> grp * perm_grp -> (word, Perm.t) MathMap.hom list
end
