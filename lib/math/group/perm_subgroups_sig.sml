(* Structural series, radical, socle, conjugacy classes, normal/maximal
   subgroups, and subgroup lattices for permutation groups (`H65`).

   Implements derived, central, chief, and composition series, solvable
   radical, Cannon-Holt-Slattery conjugacy classes, Cannon-Cox-Holt normal
   subgroups, O'Nan-Scott maximal subgroups, cyclic-extension lattices, and isomorphism.

   Area: Mathematics

   Equivalents: Magma V2.30 `DerivedSeries`, `LowerCentralSeries`,
   `UpperCentralSeries`, `SolvableRadical`, `FittingSubgroup`,
   `FrattiniSubgroup`, `Socle`, `ChiefSeries`, `CompositionFactors`,
   `ConjugacyClasses`, `NormalSubgroups`, `MaximalSubgroups`, `Subgroups`,
   `SubgroupLattice`, `IsIsomorphic`. *)
signature PERM_SUBGROUPS =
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

  (* Conjugacy class record with representative, element order, class size, and centralizer. *)
  type conj_class = {
    rep : Perm.t,
    order : IntInf.int,
    length : IntInf.int,
    centralizer : perm_group
  }

  (* Conjugacy class of subgroups with representative, subgroup order, and class length. *)
  type subgroup_class = {
    subgroup : perm_group,
    order : IntInf.int,
    length : IntInf.int
  }

  (* Composition or chief factor summary naming the simple isomorphism type. *)
  type comp_factor = {
    order : IntInf.int,
    name : string,
    degree : int
  }

  (* Filter criteria for bounded subgroup enumeration. *)
  type subgroup_filter = {
    orderEqual : IntInf.int option,
    orderDividing : IntInf.int option,
    orderMultipleOf : IntInf.int option,
    indexLimit : IntInf.int option
  }

  (* Node in the Hasse diagram of the subgroup lattice of `g` (up to conjugacy). *)
  type lattice_node = {
    id : int,
    subgroup : perm_group,
    order : IntInf.int,
    classLength : IntInf.int,
    parents : int list,
    children : int list
  }

  (* ---- Characteristic series, radical, socle, and structural predicates ---- *)

  (* `derivedSubgroup bdg g` computes the commutator subgroup `g' = [g, g]`.

     Equivalents: Magma V2.30 `DerivedSubgroup`. *)
  val derivedSubgroup : budget -> perm_group -> perm_group

  (* `derivedSeries bdg g` returns the descending derived series `[g, g', g'', ...]`.

     Equivalents: Magma V2.30 `DerivedSeries`. *)
  val derivedSeries : budget -> perm_group -> perm_group list

  (* `lowerCentralSeries bdg g` returns `[g, [g, g], [[g, g], g], ...]`.

     Equivalents: Magma V2.30 `LowerCentralSeries`. *)
  val lowerCentralSeries : budget -> perm_group -> perm_group list

  (* `upperCentralSeries bdg g` returns `[1, Z(g), Z_2(g), ...]`.

     Equivalents: Magma V2.30 `UpperCentralSeries`. *)
  val upperCentralSeries : budget -> perm_group -> perm_group list

  (* `isSolvable bdg g` returns `true` iff `g` is solvable.

     Equivalents: Magma V2.30 `IsSoluble`, `IsSolvable`. *)
  val isSolvable : budget -> perm_group -> bool

  (* `isNilpotent bdg g` returns `true` iff `g` is nilpotent.

     Equivalents: Magma V2.30 `IsNilpotent`. *)
  val isNilpotent : budget -> perm_group -> bool

  (* `isPerfect bdg g` returns `true` iff `g = [g, g]`.

     Equivalents: Magma V2.30 `IsPerfect`. *)
  val isPerfect : budget -> perm_group -> bool

  (* `isSimple bdg g` returns `true` iff `g` is nontrivial and has no proper nontrivial normal subgroup.

     Equivalents: Magma V2.30 `IsSimple`. *)
  val isSimple : budget -> perm_group -> bool

  (* `isAlmostSimple bdg g` returns `true` iff `Soc(g)` is non-abelian simple and `C_g(Soc(g)) = 1`.

     Equivalents: Magma V2.30 `IsAlmostSimple`. *)
  val isAlmostSimple : budget -> perm_group -> bool

  (* `isElementaryAbelian bdg g` returns `true` iff `g` is an elementary abelian `p`-group. *)
  val isElementaryAbelian : budget -> perm_group -> bool

  (* `exponent bdg g` computes the exact exponent `lcm_{x in g} order(x)`.

     Equivalents: Magma V2.30 `Exponent`. *)
  val exponent : budget -> perm_group -> IntInf.int

  (* `abelianQuotient bdg g` returns `g / g'` as an `AbelianGroup.t` with quotient homomorphism.

     Equivalents: Magma V2.30 `AbelianQuotient`. *)
  val abelianQuotient : budget -> perm_group -> {quot : AbelianGroup.t, hom : (Perm.t, AbelianGroup.elt) MathMap.hom}

  (* `solvableRadical bdg g` computes the largest normal solvable subgroup `O_infinity(g)`.

     Equivalents: Magma V2.30 `Radical`, `SolvableRadical`. *)
  val solvableRadical : budget -> perm_group -> perm_group

  (* `fittingSubgroup bdg g` computes the largest normal nilpotent subgroup `F(g)`.

     Equivalents: Magma V2.30 `FittingSubgroup`. *)
  val fittingSubgroup : budget -> perm_group -> perm_group

  (* `frattiniSubgroup bdg g` computes the intersection `Phi(g)` of all maximal subgroups of `g`.

     Equivalents: Magma V2.30 `FrattiniSubgroup`. *)
  val frattiniSubgroup : budget -> perm_group -> perm_group

  (* `socle bdg g` computes the subgroup generated by all minimal normal subgroups of `g`.

     Equivalents: Magma V2.30 `Socle`. *)
  val socle : budget -> perm_group -> perm_group

  (* `socleFactors bdg g` returns the simple direct factors of `socle bdg g`.

     Equivalents: Magma V2.30 `SocleFactors`. *)
  val socleFactors : budget -> perm_group -> perm_group list

  (* `pCore bdg (g, p)` computes the largest normal `p`-subgroup `O_p(g)`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: Magma V2.30 `pCore`. *)
  val pCore : budget -> perm_group * IntInf.int -> perm_group

  (* `core bdg (g, h)` computes the largest normal subgroup of `g` contained in `h`.

     Equivalents: Magma V2.30 `Core`. *)
  val core : budget -> perm_group * perm_group -> perm_group

  (* `chiefSeries bdg g` computes a chief series descending from `g` to `1`.

     Equivalents: Magma V2.30 `ChiefSeries`. *)
  val chiefSeries : budget -> perm_group -> perm_group list

  (* `chiefFactors bdg g` returns the isomorphism-type summaries of the chief factors of `g`.

     Equivalents: Magma V2.30 `ChiefFactors`. *)
  val chiefFactors : budget -> perm_group -> comp_factor list

  (* `compositionSeries bdg g` computes a composition series descending from `g` to `1`.

     Equivalents: Magma V2.30 `CompositionSeries`. *)
  val compositionSeries : budget -> perm_group -> perm_group list

  (* `compositionFactors bdg g` returns the simple composition factors of `g`.

     Equivalents: Magma V2.30 `CompositionFactors`. *)
  val compositionFactors : budget -> perm_group -> comp_factor list

  (* ---- Conjugacy classes, subgroups, lattice, and isomorphism ---- *)

  (* `conjugacyClasses bdg g` computes all conjugacy classes of `g` via Cannon-Holt-Slattery lifting.

     Equivalents: Magma V2.30 `ConjugacyClasses`, `Classes`. *)
  val conjugacyClasses : budget -> perm_group -> conj_class list

  (* `classMap bdg (g, classes)` returns a function mapping any `x in g` to its 0-based index in `classes`.

     Equivalents: Magma V2.30 `ClassMap`. *)
  val classMap : budget -> perm_group * conj_class list -> Perm.t -> int

  (* `normalSubgroups bdg g` computes all normal subgroups of `g` via Cannon-Cox-Holt lifting.

     Equivalents: Magma V2.30 `NormalSubgroups`. *)
  val normalSubgroups : budget -> perm_group -> subgroup_class list

  (* `minimalNormalSubgroups bdg g` returns all minimal nontrivial normal subgroups of `g`.

     Equivalents: Magma V2.30 `MinimalNormalSubgroups`. *)
  val minimalNormalSubgroups : budget -> perm_group -> perm_group list

  (* `maximalNormalSubgroups bdg g` returns all maximal proper normal subgroups of `g`.

     Equivalents: Magma V2.30 `MaximalNormalSubgroups`. *)
  val maximalNormalSubgroups : budget -> perm_group -> perm_group list

  (* `maximalSubgroups bdg g` computes conjugacy class reps of maximal subgroups via O'Nan-Scott reduction.

     Equivalents: Magma V2.30 `MaximalSubgroups`. *)
  val maximalSubgroups : budget -> perm_group -> subgroup_class list

  (* `subgroups bdg filter g` enumerates conjugacy classes of subgroups matching `filter` via cyclic extension.

     Raises: `MathError.Error` with `Budget` if the count exceeds `#maxSubgroups bdg`.

     Equivalents: Magma V2.30 `Subgroups`. *)
  val subgroups : budget -> subgroup_filter -> perm_group -> subgroup_class list

  (* `subgroupLattice bdg g` builds the full Hasse diagram of subgroup conjugacy classes of `g`.

     Raises: `MathError.Error` with `Budget` if the subgroup count exceeds `#maxSubgroups bdg`.

     Equivalents: Magma V2.30 `SubgroupLattice`. *)
  val subgroupLattice : budget -> perm_group -> lattice_node vector

  (* `isIsomorphic bdg (g1, g2)` searches for an exact isomorphism `g1 -> g2`, returning `SOME iso` or `NONE`.

     Equivalents: Magma V2.30 `IsIsomorphic`. *)
  val isIsomorphic : budget -> perm_group * perm_group -> (Perm.t, Perm.t) MathMap.iso option
end
