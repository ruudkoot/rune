(* Magma V2.30 typed permutation group compatibility facade (`H65`).

   Wraps `BSGS`, `PERM_GROUP`, `PERM_BACKTRACK`, and `PERM_SUBGROUPS` with
   Magma V2.30 intrinsic names, tuple returns, and explicit option records.

   Area: Mathematics

   Equivalents: Magma V2.30 `H65` (`Permutation Groups`), `PermutationGroup`,
   `SymmetricGroup`, `AlternatingGroup`, `CyclicGroup`, `DihedralGroup`,
   `Order`, `Base`, `StrongGenerators`, `Orbit`, `Orbits`, `IsTransitive`,
   `IsPrimitive`, `MinimalPartitions`, `Stabilizer`, `Centralizer`,
   `Normalizer`, `SylowSubgroup`, `DerivedSeries`, `ConjugacyClasses`,
   `NormalSubgroups`, `MaximalSubgroups`, `Subgroups`, `SubgroupLattice`,
   `IsIsomorphic`. *)
signature MAGMA_GRP_PERM =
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
  type grp

  (* Base and strong generating set (`BSGS.t`, refined via `where type`). *)
  type bsgs

  (* Block system matching `PERM_GROUP.block_system`. *)
  type block_system = {
    blocks : int list list,
    blockOf : int vector
  }

  (* Conjugacy class entry matching `PERM_SUBGROUPS.conj_class`. *)
  type conj_class = {
    rep : Perm.t,
    order : IntInf.int,
    length : IntInf.int,
    centralizer : grp
  }

  (* Subgroup class entry matching `PERM_SUBGROUPS.subgroup_class`. *)
  type subgroup_class = {
    subgroup : grp,
    order : IntInf.int,
    length : IntInf.int
  }

  (* Subgroup lattice node matching `PERM_SUBGROUPS.lattice_node`. *)
  type lattice_node = {
    id : int,
    subgroup : grp,
    order : IntInf.int,
    classLength : IntInf.int,
    parents : int list,
    children : int list
  }

  (* ---- Constructors and BSGS ---- *)

  (* `PermutationGroup bdg (deg, gens)` constructs a verified permutation group on `{1, ..., deg}`. *)
  val PermutationGroup : budget -> int * Perm.t list -> grp

  (* `RandomSchreier bdg (deg, gens, rng)` builds an unverified `Probable` permutation group. *)
  val RandomSchreier : budget -> int * Perm.t list * Random.gen -> grp * Random.gen

  (* `Verify bdg g` upgrades `g` to `MathError.Proven` via exact Sims verification. *)
  val Verify : budget -> grp -> grp

  (* `SymmetricGroup n` constructs `S_n`. *)
  val SymmetricGroup : int -> grp

  (* `AlternatingGroup n` constructs `A_n`. *)
  val AlternatingGroup : int -> grp

  (* `CyclicGroup n` constructs `C_n`. *)
  val CyclicGroup : int -> grp

  (* `DihedralGroup n` constructs `D_n` of order `2*n`. *)
  val DihedralGroup : int -> grp

  (* `ElementaryAbelianGroup (p, k)` constructs `(C_p)^k`. *)
  val ElementaryAbelianGroup : int * int -> grp

  (* ---- Inspection, orbits, blocks, and actions ---- *)

  (* `Degree g` returns the degree `n`. *)
  val Degree : grp -> int

  (* `Order g` returns `|g|`. *)
  val Order : grp -> IntInf.int

  (* `Generators g` returns the defining generators of `g`. *)
  val Generators : grp -> Perm.t list

  (* `BSGS g` returns the underlying `bsgs` of `g`. *)
  val BSGS : grp -> bsgs

  (* `Base g` returns the base points of `g`. *)
  val Base : grp -> int list

  (* `StrongGenerators g` returns the strong generating set of `g`. *)
  val StrongGenerators : grp -> Perm.t list

  (* `IsMember (p, g)` tests `p in g`. *)
  val IsMember : Perm.t * grp -> bool

  (* `Index (g, h)` returns `[g : h]`. *)
  val Index : grp * grp -> IntInf.int

  (* `Random (g, rng)` samples a uniform random element of `g`. *)
  val Random : grp * Random.gen -> Perm.t * Random.gen

  (* `Orbit (g, pt)` returns the orbit `pt^g`. *)
  val Orbit : grp * int -> int list

  (* `Orbits g` partitions `{1, ..., n}` into orbits of `g`. *)
  val Orbits : grp -> int list list

  (* `IsTransitive g` tests transitivity of `g`. *)
  val IsTransitive : grp -> bool

  (* `Transitivity g` returns the exact transitivity degree of `g`. *)
  val Transitivity : grp -> int

  (* `IsPrimitive g` tests primitivity of `g`. *)
  val IsPrimitive : grp -> bool

  (* `MinimalPartitions g` returns minimal nontrivial block systems of transitive `g`. *)
  val MinimalPartitions : grp -> block_system list

  (* `OrbitAction bdg (g, orb)` returns `(hom, image, kernel)` for action on `orb`. *)
  val OrbitAction : budget -> grp * int list -> (Perm.t, Perm.t) MathMap.hom * grp * grp

  (* `BlocksAction bdg (g, bs)` returns `(hom, image, kernel)` for action on blocks `bs`. *)
  val BlocksAction : budget -> grp * block_system -> (Perm.t, Perm.t) MathMap.hom * grp * grp

  (* `CosetAction bdg (g, h)` returns `(hom, image, kernel)` for right coset action on `h\g`. *)
  val CosetAction : budget -> grp * grp -> (Perm.t, Perm.t) MathMap.hom * grp * grp

  (* ---- Backtrack, series, conjugacy, subgroups, and products ---- *)

  (* `StabilizerPoint bdg (g, pt)` returns the point stabilizer `g_pt`. *)
  val StabilizerPoint : budget -> grp * int -> grp

  (* `StabilizerSet bdg (g, pts)` returns the setwise stabilizer of `pts` in `g`. *)
  val StabilizerSet : budget -> grp * int list -> grp

  (* `CentralizerElt bdg (g, x)` returns `C_g(x)`. *)
  val CentralizerElt : budget -> grp * Perm.t -> grp

  (* `CentralizerSub bdg (g, h)` returns `C_g(h)`. *)
  val CentralizerSub : budget -> grp * grp -> grp

  (* `Centre bdg g` returns `Z(g)`. *)
  val Centre : budget -> grp -> grp

  (* `Normalizer bdg (g, h)` returns `N_g(h)`. *)
  val Normalizer : budget -> grp * grp -> grp

  (* `Meet bdg (g, h)` returns `g cap h`. *)
  val Meet : budget -> grp * grp -> grp

  (* `IsConjugate bdg (g, x, y)` returns `(true, SOME c)` with `c^-1 * x * c = y`, else `(false, NONE)`. *)
  val IsConjugate : budget -> grp * Perm.t * Perm.t -> bool * Perm.t option

  (* `SylowSubgroup bdg (g, p)` computes a Sylow `p`-subgroup of `g`. *)
  val SylowSubgroup : budget -> grp * IntInf.int -> grp

  (* `DerivedSubgroup bdg g` returns `[g, g]`. *)
  val DerivedSubgroup : budget -> grp -> grp

  (* `DerivedSeries bdg g` returns `[g, g', ...]`. *)
  val DerivedSeries : budget -> grp -> grp list

  (* `LowerCentralSeries bdg g` returns the lower central series of `g`. *)
  val LowerCentralSeries : budget -> grp -> grp list

  (* `UpperCentralSeries bdg g` returns the upper central series of `g`. *)
  val UpperCentralSeries : budget -> grp -> grp list

  (* `SolvableRadical bdg g` returns `O_infinity(g)`. *)
  val SolvableRadical : budget -> grp -> grp

  (* `FittingSubgroup bdg g` returns `F(g)`. *)
  val FittingSubgroup : budget -> grp -> grp

  (* `FrattiniSubgroup bdg g` returns `Phi(g)`. *)
  val FrattiniSubgroup : budget -> grp -> grp

  (* `Socle bdg g` returns `Soc(g)`. *)
  val Socle : budget -> grp -> grp

  (* `ChiefSeries bdg g` returns a chief series of `g`. *)
  val ChiefSeries : budget -> grp -> grp list

  (* `CompositionFactors bdg g` returns `(order, name, degree)` composition factor descriptors. *)
  val CompositionFactors : budget -> grp -> {order : IntInf.int, name : string, degree : int} list

  (* `ConjugacyClasses bdg g` computes all conjugacy classes of `g`. *)
  val ConjugacyClasses : budget -> grp -> conj_class list

  (* `NormalSubgroups bdg g` returns all normal subgroups of `g`. *)
  val NormalSubgroups : budget -> grp -> subgroup_class list

  (* `MaximalSubgroups bdg g` returns conjugacy classes of maximal subgroups of `g`. *)
  val MaximalSubgroups : budget -> grp -> subgroup_class list

  (* `Subgroups bdg opts g` enumerates conjugacy classes of subgroups matching `opts`. *)
  val Subgroups :
      budget -> {OrderEqual : IntInf.int option, OrderDividing : IntInf.int option, IndexLimit : IntInf.int option}
      -> grp -> subgroup_class list

  (* `SubgroupLattice bdg g` returns the subgroup lattice Hasse diagram of `g`. *)
  val SubgroupLattice : budget -> grp -> lattice_node vector

  (* `Quotient bdg (g, n)` returns `(quot, hom)` for `g / n`. *)
  val Quotient : budget -> grp * grp -> grp * (Perm.t, Perm.t) MathMap.hom

  (* `DirectProduct bdg gs` builds the direct product of `gs`. *)
  val DirectProduct : budget -> grp list -> grp

  (* `WreathProduct bdg (g, h)` builds the imprimitive wreath product `g wr h`. *)
  val WreathProduct : budget -> grp * grp -> grp

  (* `IsSoluble bdg g` tests whether `g` is soluble. *)
  val IsSoluble : budget -> grp -> bool

  (* `IsNilpotent bdg g` tests whether `g` is nilpotent. *)
  val IsNilpotent : budget -> grp -> bool

  (* `IsSimple bdg g` tests whether `g` is simple. *)
  val IsSimple : budget -> grp -> bool

  (* `IsIsomorphic bdg (g1, g2)` returns `(true, SOME iso)` iff `g1` and `g2` are isomorphic. *)
  val IsIsomorphic : budget -> grp * grp -> bool * (Perm.t, Perm.t) MathMap.iso option
end
