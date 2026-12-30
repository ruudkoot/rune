(* Finite soluble groups represented by consistent power-conjugate (PC)
   presentations (`H70`), IGS, special ag-systems, and p-group generation.

   Provides Hall, Sylow, Carter, Fitting, and Frattini subgroups, 1-cocycle
   complements, Mecky-Neubuser conjugacy classes, normal/maximal/all subgroups,
   Eick-Leedham-Green-O'Brien isomorphism testing, and Newman-O'Brien p-group generation.

   Area: Mathematics

   Equivalents: Magma V2.30 `H70` (`Finite Soluble Groups`), `PolycyclicGroup`,
   `PCGroup`, `SpecialPresentation`, `HallSubgroup`, `SylowBasis`,
   `CarterSubgroup`, `Complements`, `ConjugacyClasses`, `IsIsomorphic`,
   `GeneratepGroups`; GAP 4.12.1 `PcGroup`, `SpecialPcgs`, `ANUPQ`. *)
signature PC_GROUP =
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

  (* Power-conjugate presentation record matching `PC_COLLECTOR.presentation`. *)
  type presentation = {
    relOrders : int vector,
    powers : (int * int) list vector,
    conjugates : (int * int * (int * int) list) list
  }

  (* Compiled CFTL collector (`PC_COLLECTOR.t`, refined via `where type`). *)
  type collector

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_group

  (* Immutable finite soluble group carrying its consistent PC presentation and IGS. *)
  type t

  (* Canonical element of a PC group stored as its collected exponent vector. *)
  eqtype elt

  (* Canonically echelonized induced generating sequence (IGS) of a subgroup. *)
  type igs = elt list

  (* Leedham-Green special ag-system metadata (LG weights and public Sylow generating sequences). *)
  type special_ag = {
    weights : (int * int * int) vector,
    sylowGens : (IntInf.int * elt list) list
  }

  (* Conjugacy class record in a finite soluble group. *)
  type conj_class = {
    rep : elt,
    order : IntInf.int,
    length : IntInf.int,
    centralizer : t
  }

  (* Conjugacy class of subgroups in a finite soluble group. *)
  type subgroup_class = {
    subgroup : t,
    order : IntInf.int,
    length : IntInf.int
  }

  (* ---- Construction and conversions ---- *)

  (* `fromCollector col` wraps a validated consistent `collector` as a finite soluble group.

     Raises: `MathError.Error` with `Domain` if `col` is inconsistent. *)
  val fromCollector : collector -> t

  (* `fromPresentation bdg pres` validates consistency of `pres` and builds a PC group.

     Raises: `MathError.Error` with `Domain` if `pres` is inconsistent or invalid.

     Equivalents: Magma V2.30 `PolycyclicGroup`. *)
  val fromPresentation : budget -> presentation -> t

  (* `fromPermGroup bdg g` converts solvable permutation group `g` into an isomorphic PC group.

     Raises: `MathError.Error` with `Domain` if `g` is not solvable.

     Equivalents: Magma V2.30 `PCGroup`. *)
  val fromPermGroup : budget -> perm_group -> {group : t, iso : (Perm.t, elt) MathMap.iso}

  (* `toPermGroup bdg g` constructs a faithful permutation representation of PC group `g`.

     Equivalents: Magma V2.30 `PermutationGroup` from `GrpPC`. *)
  val toPermGroup : budget -> t -> {group : perm_group, iso : (elt, Perm.t) MathMap.iso}

  (* `fromAbelianGroup a` converts finite `AbelianGroup.t` into an isomorphic PC group.

     Raises: `MathError.Error` with `Domain` if `a` is infinite. *)
  val fromAbelianGroup : AbelianGroup.t -> {group : t, iso : (AbelianGroup.elt, elt) MathMap.iso}

  (* `cyclic n` builds the cyclic PC group `C_n` (`n >= 1`).

     Raises: `MathError.Error` with `Domain` if `n < 1`. *)
  val cyclic : int -> t

  (* `dihedral n` builds the dihedral PC group `D_n` of order `2*n` (`n >= 2`).

     Raises: `MathError.Error` with `Domain` if `n < 2`. *)
  val dihedral : int -> t

  (* `elementaryAbelian (p, k)` builds the elementary abelian PC group `(C_p)^k`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Domain` if `k < 0`. *)
  val elementaryAbelian : int * int -> t

  (* `extraspecial (p, n, sign)` builds the extraspecial `p`-group of order `p^(2n+1)` and type `sign in {1, ~1}`.

     Raises: `MathError.Error` with `NotPrime` or `Domain` on invalid parameters.

     Equivalents: Magma V2.30 `ExtraSpecialGroup`. *)
  val extraspecial : IntInf.int * int * int -> t

  (* `directProduct (g, h)` builds the direct product `g x h` as a PC group. *)
  val directProduct : t * t -> t

  (* `wreathProduct (g, h)` builds the wreath product `g wr h` for finite soluble groups `g` and `h`. *)
  val wreathProduct : budget -> t * t -> t

  (* ---- Inspection and element arithmetic ---- *)

  (* `collector g` extracts the underlying CFTL `collector` of `g`. *)
  val collector : t -> collector

  (* `order g` returns the exact order `|g|`. *)
  val order : t -> IntInf.int

  (* `numPcGens g` returns the number of PC generators of `g`. *)
  val numPcGens : t -> int

  (* `pcGens g` returns the PC generating sequence `[g_0, ..., g_{n-1}]` of `g`. *)
  val pcGens : t -> elt list

  (* `identity g` returns the identity element of `g`. *)
  val identity : t -> elt

  (* `mul (g, a, b)` computes `a * b` in `g`. *)
  val mul : t * elt * elt -> elt

  (* `inv (g, a)` computes `a^-1` in `g`. *)
  val inv : t * elt -> elt

  (* `pow (g, a, k)` computes `a^k` in `g`. *)
  val pow : t * elt * IntInf.int -> elt

  (* `conjugate (g, x, y)` computes `y^-1 * x * y` in `g`. *)
  val conjugate : t * elt * elt -> elt

  (* `commutator (g, x, y)` computes `[x, y] = x^-1 * y^-1 * x * y` in `g`. *)
  val commutator : t * elt * elt -> elt

  (* `elemOrder (g, x)` returns the exact multiplicative order of `x` in `g`. *)
  val elemOrder : t * elt -> IntInf.int

  (* `exponents x` returns the canonical PC exponent vector of `x`. *)
  val exponents : elt -> int vector

  (* `fromExponents (g, v)` builds the element with canonical exponent vector `v`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `v` is out of range. *)
  val fromExponents : t * int vector -> elt

  (* `random (g, rng)` draws an exact uniformly distributed element of `g`. *)
  val random : t * Random.gen -> elt * Random.gen

  (* `elements bdg g` enumerates all elements of `g` within `bdg`.

     Raises: `MathError.Error` with `Budget` if `order g` exceeds `#maxCosets bdg`. *)
  val elements : budget -> t -> elt list

  (* `groupCtx g` exposes `g` as a first-class `RingCtx.group_ctx`. *)
  val groupCtx : t -> elt RingCtx.group_ctx

  (* ---- IGS, subgroups, quotients, series, special presentation, and structure ---- *)

  (* `igs (g, gens)` computes the canonical induced generating sequence of `<gens> <= g`. *)
  val igs : t * elt list -> igs

  (* `subgroup (g, gens)` constructs the subgroup `<gens> <= g`. *)
  val subgroup : t * elt list -> t

  (* `member (g, x)` tests membership of `x` in `g` via IGS sifting. *)
  val member : t * elt -> bool

  (* `equal (g, h)` returns `true` iff `g` and `h` define the same subgroup. *)
  val equal : t * t -> bool

  (* `isSubgroup (h, g)` returns `true` iff `h <= g`. *)
  val isSubgroup : t * t -> bool

  (* `isNormal (n, g)` returns `true` iff `n` is normal in `g`. *)
  val isNormal : t * t -> bool

  (* `index (g, h)` returns `[g : h]`.

     Raises: `MathError.Error` with `Domain` if `h` is not a subgroup of `g`. *)
  val index : t * t -> IntInf.int

  (* `quotient (g, n)` builds the quotient PC group `g / n` with canonical projection homomorphism.

     Raises: `MathError.Error` with `Domain` if `n` is not normal in `g`. *)
  val quotient : t * t -> {quot : t, hom : (elt, elt) MathMap.hom}

  (* `specialPresentation bdg g` computes a Leedham-Green special ag-system presentation of `g`.

     Equivalents: Magma V2.30 `SpecialPresentation`. *)
  val specialPresentation : budget -> t -> {group : t, iso : (elt, elt) MathMap.iso, ag : special_ag}

  (* `derivedSubgroup g` computes `g' = [g, g]`. *)
  val derivedSubgroup : t -> t

  (* `derivedSeries g` returns the descending derived series `[g, g', ...]`. *)
  val derivedSeries : t -> t list

  (* `lowerCentralSeries g` returns the descending lower central series of `g`. *)
  val lowerCentralSeries : t -> t list

  (* `upperCentralSeries bdg g` returns the ascending upper central series of `g`. *)
  val upperCentralSeries : budget -> t -> t list

  (* `isAbelian g` returns `true` iff `g` is abelian. *)
  val isAbelian : t -> bool

  (* `isNilpotent g` returns `true` iff `g` is nilpotent. *)
  val isNilpotent : t -> bool

  (* `isPGroup g` returns `SOME (p, k)` iff `|g| = p^k` for prime `p`, else `NONE`. *)
  val isPGroup : t -> (IntInf.int * int) option

  (* `pCentralSeries (g, p)` returns the lower exponent-`p` central series of `g`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: Magma V2.30 `pCentralSeries`. *)
  val pCentralSeries : t * IntInf.int -> t list

  (* `abelianQuotient g` returns `g / g'` as an `AbelianGroup.t` with quotient homomorphism. *)
  val abelianQuotient : t -> {quot : AbelianGroup.t, hom : (elt, AbelianGroup.elt) MathMap.hom}

  (* `center bdg g` computes the center `Z(g)`. *)
  val center : budget -> t -> t

  (* `centralizerElem bdg (g, x)` computes `C_g(x)` via soluble elementary-abelian lifting. *)
  val centralizerElem : budget -> t * elt -> t

  (* `centralizerSubgroup bdg (g, h)` computes `C_g(h)`. *)
  val centralizerSubgroup : budget -> t * t -> t

  (* `normalizer bdg (g, h)` computes `N_g(h)`. *)
  val normalizer : budget -> t * t -> t

  (* `intersection bdg (g, h)` computes `g cap h`. *)
  val intersection : budget -> t * t -> t

  (* `normalClosure (g, h)` computes the normal closure of `h` in `g`. *)
  val normalClosure : t * t -> t

  (* `sylowSubgroup bdg (g, p)` computes a Sylow `p`-subgroup of `g`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime. *)
  val sylowSubgroup : budget -> t * IntInf.int -> t

  (* `hallSubgroup bdg (g, primes)` computes a Hall `pi`-subgroup of soluble `g` for prime set `primes`.

     Raises: `MathError.Error` with `NotPrime` if any entry in `primes` is not prime.

     Equivalents: Magma V2.30 `HallSubgroup`. *)
  val hallSubgroup : budget -> t * IntInf.int list -> t

  (* `sylowBasis bdg g` computes a pairwise-permuting Sylow basis of soluble `g`.

     Equivalents: Magma V2.30 `SylowBasis`. *)
  val sylowBasis : budget -> t -> (IntInf.int * t) list

  (* `carterSubgroup bdg g` computes a self-normalizing nilpotent Carter subgroup of `g`.

     Equivalents: Magma V2.30 `CarterSubgroup`. *)
  val carterSubgroup : budget -> t -> t

  (* `fittingSubgroup bdg g` computes the Fitting subgroup `F(g)`. *)
  val fittingSubgroup : budget -> t -> t

  (* `frattiniSubgroup bdg g` computes the Frattini subgroup `Phi(g)`. *)
  val frattiniSubgroup : budget -> t -> t

  (* `complements bdg (g, n)` computes conjugacy class reps of complements of normal `n` in `g` via `H^1`.

     Raises: `MathError.Error` with `Domain` if `n` is not normal in `g`.

     Equivalents: Magma V2.30 `Complements`. *)
  val complements : budget -> t * t -> t list

  (* `conjugacyClasses bdg g` computes all conjugacy classes of `g` via Mecky-Neubuser lifting.

     Equivalents: Magma V2.30 `ConjugacyClasses`. *)
  val conjugacyClasses : budget -> t -> conj_class list

  (* `isConjugate bdg (g, x, y)` finds `c in g` with `c^-1 * x * c = y`, or `NONE`. *)
  val isConjugate : budget -> t * elt * elt -> elt option

  (* `normalSubgroups bdg g` enumerates all normal subgroups of `g`. *)
  val normalSubgroups : budget -> t -> subgroup_class list

  (* `maximalSubgroups bdg g` enumerates conjugacy classes of maximal subgroups of `g`. *)
  val maximalSubgroups : budget -> t -> subgroup_class list

  (* `subgroups bdg opts g` enumerates conjugacy classes of subgroups of `g` matching `opts`.

     Raises: `MathError.Error` with `Budget` if count exceeds `#maxSubgroups bdg`. *)
  val subgroups : budget -> {orderEqual : IntInf.int option, orderDividing : IntInf.int option} -> t -> subgroup_class list

  (* `homFromImages (g, dst, images)` validates PC relations and constructs a homomorphism `g -> dst`.

     Raises: `MathError.Error` with `Domain` if images fail PC relations or count mismatches. *)
  val homFromImages : t * 'g RingCtx.group_ctx * 'g list -> (elt, 'g) MathMap.hom

  (* `isIsomorphic bdg (g1, g2)` tests isomorphism of finite soluble / `p`-groups (Eick-Leedham-Green-O'Brien).

     Equivalents: Magma V2.30 `IsIsomorphic` on `GrpPC`. *)
  val isIsomorphic : budget -> t * t -> (elt, elt) MathMap.iso option

  (* `pGroupDescendants bdg opts` computes immediate `p`-group descendants via Newman-O'Brien `p`-group generation.

     Raises: `MathError.Error` with `Domain` if `#group opts` is not a `p`-group.

     Equivalents: Magma V2.30 `Descendants`, `GeneratepGroups`. *)
  val pGroupDescendants : budget -> {group : t, stepSize : int option, pClass : int option} -> t list
end
