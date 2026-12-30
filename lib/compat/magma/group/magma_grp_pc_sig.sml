(* Magma V2.30 typed compatibility facades for finite soluble PC groups (`H70`)
   and infinite polycyclic groups (`H81`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H70` (`Finite Soluble Groups`), `H81` (`Polycyclic Groups`). *)

(* Magma V2.30 finite soluble PC group compatibility facade (`H70`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H70` (`Finite Soluble Groups`), `PolycyclicGroup`,
   `PCGroup`, `SpecialPresentation`, `HallSubgroup`, `SylowBasis`,
   `CarterSubgroup`, `Complements`, `ConjugacyClasses`, `IsIsomorphic`,
   `Descendants`. *)
signature MAGMA_GRP_PC =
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

  (* PC presentation matching `PC_COLLECTOR.presentation`. *)
  type presentation = {
    relOrders : int vector,
    powers : (int * int) list vector,
    conjugates : (int * int * (int * int) list) list
  }

  (* Finite soluble PC group handle (`PC_GROUP.t`, refined via `where type`). *)
  type grp

  (* Canonical PC group element (`PC_GROUP.elt`, refined via `where type`). *)
  eqtype elt

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_grp

  (* `PolycyclicGroup bdg pres` constructs a validated finite PC group from `pres`. *)
  val PolycyclicGroup : budget -> presentation -> grp

  (* `PCGroup bdg g` converts solvable permutation group `g` to `(pcGroup, iso)`. *)
  val PCGroup : budget -> perm_grp -> grp * (Perm.t, elt) MathMap.iso

  (* `Order g` returns `|g|`. *)
  val Order : grp -> IntInf.int

  (* `PCGenerators g` returns the PC generating sequence of `g`. *)
  val PCGenerators : grp -> elt list

  (* `ElementToSequence x` returns the canonical exponent vector of `x`. *)
  val ElementToSequence : elt -> int vector

  (* `SpecialPresentation bdg g` returns `(specialGrp, iso)` for Leedham-Green special ag-system. *)
  val SpecialPresentation : budget -> grp -> grp * (elt, elt) MathMap.iso

  (* `SylowSubgroup bdg (g, p)` computes a Sylow `p`-subgroup of `g`. *)
  val SylowSubgroup : budget -> grp * IntInf.int -> grp

  (* `HallSubgroup bdg (g, primes)` computes a Hall `pi`-subgroup of `g`. *)
  val HallSubgroup : budget -> grp * IntInf.int list -> grp

  (* `SylowBasis bdg g` returns a pairwise-permuting Sylow basis of `g`. *)
  val SylowBasis : budget -> grp -> (IntInf.int * grp) list

  (* `CarterSubgroup bdg g` computes a Carter subgroup of `g`. *)
  val CarterSubgroup : budget -> grp -> grp

  (* `FittingSubgroup bdg g` returns `F(g)`. *)
  val FittingSubgroup : budget -> grp -> grp

  (* `FrattiniSubgroup bdg g` returns `Phi(g)`. *)
  val FrattiniSubgroup : budget -> grp -> grp

  (* `Complements bdg (g, n)` returns conjugacy class reps of complements of `n` in `g`. *)
  val Complements : budget -> grp * grp -> grp list

  (* `ConjugacyClasses bdg g` computes conjugacy classes of `g`. *)
  val ConjugacyClasses : budget -> grp -> {rep : elt, order : IntInf.int, length : IntInf.int, centralizer : grp} list

  (* `NormalSubgroups bdg g` returns all normal subgroups of `g`. *)
  val NormalSubgroups : budget -> grp -> {subgroup : grp, order : IntInf.int, length : IntInf.int} list

  (* `MaximalSubgroups bdg g` returns maximal subgroup classes of `g`. *)
  val MaximalSubgroups : budget -> grp -> {subgroup : grp, order : IntInf.int, length : IntInf.int} list

  (* `Subgroups bdg opts g` enumerates subgroup classes of `g` matching `opts`. *)
  val Subgroups : budget -> {OrderEqual : IntInf.int option, OrderDividing : IntInf.int option} -> grp -> {subgroup : grp, order : IntInf.int, length : IntInf.int} list

  (* `IsIsomorphic bdg (g1, g2)` returns `(true, SOME iso)` iff `g1` and `g2` are isomorphic. *)
  val IsIsomorphic : budget -> grp * grp -> bool * (elt, elt) MathMap.iso option

  (* `Descendants bdg opts` generates immediate `p`-group descendants via Newman-O'Brien `p`-group generation. *)
  val Descendants : budget -> {Group : grp, StepSize : int option, Class : int option} -> grp list
end

(* Magma V2.30 infinite polycyclic group compatibility facade (`H81`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H81` (`Polycyclic Groups`), `PolycyclicGroup`,
   `HirschNumber`, `IsConsistent`, `FittingSubgroup`, `TorsionSubgroup`,
   `NilpotentQuotient`. *)
signature MAGMA_GRP_GPC =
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

  (* Polycyclic presentation matching `GPC_GROUP.presentation`. *)
  type presentation = {
    relOrders : IntInf.int option vector,
    powers : (int * (int * IntInf.int) list) list,
    conjugates : (int * int * (int * IntInf.int) list) list,
    invConjugates : (int * int * (int * IntInf.int) list) list
  }

  (* Infinite polycyclic group handle (`GPC_GROUP.t`, refined via `where type`). *)
  type grp

  (* Canonical polycyclic group element (`GPC_GROUP.elt`, refined via `where type`). *)
  eqtype elt

  (* `PolycyclicGroup bdg pres` builds a validated polycyclic group from `pres`. *)
  val PolycyclicGroup : budget -> presentation -> grp

  (* `IsConsistent bdg g` verifies polycyclic consistency of `g`. *)
  val IsConsistent : budget -> grp -> bool

  (* `HirschNumber g` returns the Hirsch length (number of infinite cyclic factors) of `g`. *)
  val HirschNumber : grp -> int

  (* `IsFinite g` tests whether `g` is finite. *)
  val IsFinite : grp -> bool

  (* `OrderOpt g` returns `SOME |g|` if finite, else `NONE`. *)
  val OrderOpt : grp -> IntInf.int option

  (* `Generators g` returns the polycyclic generators of `g`. *)
  val Generators : grp -> elt list

  (* `ElementToSequence x` returns the canonical `IntInf.int vector` exponent coordinates of `x`. *)
  val ElementToSequence : elt -> IntInf.int vector

  (* `IsMember bdg (x, g)` tests membership `x in g`. *)
  val IsMember : budget -> elt * grp -> bool

  (* `IndexOpt bdg (g, h)` returns `SOME [g : h]` if finite index, else `NONE`. *)
  val IndexOpt : budget -> grp * grp -> IntInf.int option

  (* `FittingSubgroup bdg g` computes `F(g)`. *)
  val FittingSubgroup : budget -> grp -> grp

  (* `TorsionSubgroup bdg g` returns `SOME T` when torsion elements form a finite subgroup, else `NONE`. *)
  val TorsionSubgroup : budget -> grp -> grp option

  (* `Centre bdg g` computes `Z(g)`. *)
  val Centre : budget -> grp -> grp

  (* `Normalizer bdg (g, h)` computes `N_g(h)`. *)
  val Normalizer : budget -> grp * grp -> grp

  (* `Centralizer bdg (g, x)` computes `C_g(x)`. *)
  val Centralizer : budget -> grp * elt -> grp

  (* `NilpotentQuotient bdg (g, c)` returns `(quot, hom)` for the largest class-`c` nilpotent quotient. *)
  val NilpotentQuotient : budget -> grp * int -> grp * (elt, elt) MathMap.hom
end
