(* Matrix groups over finite fields (`H67`) backed by immutable Aschbacher
   Composition Trees (`COMP_TREE.node`) and `LMG*` structural algorithms.

   Provides exact order (`LMGOrder`), constructive membership (`LMGMembership`),
   Sylow subgroups (`LMGSylow`), solvable radical (`LMGRadical`), chief and
   composition factors (`LMGChiefFactors`, `LMGCompositionFactors`), radical
   quotients, and conjugacy classes with zero hidden `ref` caches.

   Area: Mathematics

   Equivalents: Magma V2.30 `H67` (`Matrix Groups over Finite Fields`),
   `LMGOrder`, `LMGMembership`, `LMGSylow`, `LMGRadical`, `LMGCentre`,
   `LMGChiefFactors`, `LMGCompositionFactors`, `LMGRadicalQuotient`,
   `IsIrreducible`, `IsAbsolutelyIrreducible`, `IsPrimitive`. *)
signature MAT_GROUP_FF =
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

  (* Composition tree node (`COMP_TREE.node`, refined via `where type`). *)
  type 'a comp_tree

  (* Straight-line program handle (`SLP_GROUP.slp`, refined via `where type`). *)
  type slp

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_group

  (* Finite soluble PC group handle (`PC_GROUP.t`, refined via `where type`). *)
  type pc_group

  (* Immutable finite-field matrix group carrying its `comp_tree`, field context, order, and provenance. *)
  type 'a t

  (* Chief factor summary for a finite-field matrix group. *)
  type chief_factor = {
    order : IntInf.int,
    name : string,
    isAbelian : bool
  }

  (* Conjugacy class summary for a finite-field matrix group. *)
  type 'a conj_class = {
    rep : 'a MatCtx.mat,
    order : IntInf.int,
    length : IntInf.int
  }

  (* ---- Construction and inspection ---- *)

  (* `fromGens bdg ctx mode (deg, gens, rng)` builds an enriched finite-field matrix group with composition tree.

     Raises: `MathError.Error` with `Domain` or `Budget` on invalid or singular generators or budget overflow. *)
  val fromGens :
      budget -> 'a RingCtx.finite_field_ctx -> MathError.rand_mode
      -> int * 'a MatCtx.mat list * Random.gen
      -> 'a t * Random.gen

  (* `fromGensDet bdg ctx (deg, gens)` builds a deterministically seeded `MathError.Proven` finite-field matrix group. *)
  val fromGensDet : budget -> 'a RingCtx.finite_field_ctx -> int * 'a MatCtx.mat list -> 'a t

  (* `fieldCtx g` returns the defining `RingCtx.finite_field_ctx`. *)
  val fieldCtx : 'a t -> 'a RingCtx.finite_field_ctx

  (* `degree g` returns the matrix degree `d`. *)
  val degree : 'a t -> int

  (* `generators g` returns the generating matrices of `g`. *)
  val generators : 'a t -> 'a MatCtx.mat list

  (* `compTree g` returns the immutable `comp_tree` backing `g`. *)
  val compTree : 'a t -> 'a comp_tree

  (* `provenance g` returns `MathError.Proven` or `MathError.Probable`. *)
  val provenance : 'a t -> MathError.provenance

  (* ---- LMG* membership, order, and structural queries ---- *)

  (* `order g` returns the exact order `|g|`.

     Equivalents: Magma V2.30 `LMGOrder`, `Order`. *)
  val order : 'a t -> IntInf.int

  (* `member (g, m)` decides whether matrix `m` belongs to `g`.

     Equivalents: Magma V2.30 `LMGMembership`, `in`. *)
  val member : 'a t * 'a MatCtx.mat -> bool

  (* `elementToSlp (g, m)` returns a constructive SLP for `m` in `generators g`, or `NONE`. *)
  val elementToSlp : 'a t * 'a MatCtx.mat -> slp option

  (* `elemOrder (g, m)` computes the exact multiplicative order of invertible `m` in `GL(d, q)`.

     Equivalents: Magma V2.30 `ProjectiveOrder`, `Order`. *)
  val elemOrder : 'a t * 'a MatCtx.mat -> IntInf.int

  (* `random (g, rng)` draws a random element of `g`. *)
  val random : 'a t * Random.gen -> 'a MatCtx.mat * Random.gen

  (* `isSubgroup (h, g)` returns `true` iff every generator of `h` belongs to `g`. *)
  val isSubgroup : 'a t * 'a t -> bool

  (* `index (g, h)` returns `[g : h]` for subgroup `h <= g`.

     Raises: `MathError.Error` with `Domain` if `h` is not a subgroup of `g`. *)
  val index : 'a t * 'a t -> IntInf.int

  (* `isNormal (n, g)` returns `true` iff `n` is a normal subgroup of `g`. *)
  val isNormal : 'a t * 'a t -> bool

  (* `isAbelian g` returns `true` iff `g` is abelian. *)
  val isAbelian : 'a t -> bool

  (* `isSoluble g` returns `true` iff `g` is soluble.

     Equivalents: Magma V2.30 `LMGIsSoluble`. *)
  val isSoluble : 'a t -> bool

  (* `isNilpotent g` returns `true` iff `g` is nilpotent.

     Equivalents: Magma V2.30 `LMGIsNilpotent`. *)
  val isNilpotent : 'a t -> bool

  (* `isIrreducible bdg (g, rng)` tests irreducibility of `g` on its natural row module via `SPIN_BASIS`.

     Equivalents: Magma V2.30 `IsIrreducible`. *)
  val isIrreducible : budget -> 'a t * Random.gen -> bool MathError.verified * Random.gen

  (* `isAbsolutelyIrreducible bdg (g, rng)` tests absolute irreducibility of `g` on its natural row module.

     Equivalents: Magma V2.30 `IsAbsolutelyIrreducible`. *)
  val isAbsolutelyIrreducible : budget -> 'a t * Random.gen -> bool * Random.gen

  (* `isPrimitive bdg (g, rng)` tests whether irreducible `g` is linear-primitive (no C2 block system).

     Equivalents: Magma V2.30 `IsPrimitive`. *)
  val isPrimitive : budget -> 'a t * Random.gen -> bool * Random.gen

  (* `sylowSubgroup bdg (g, p, rng)` computes a Sylow `p`-subgroup of `g`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: Magma V2.30 `LMGSylow`. *)
  val sylowSubgroup : budget -> 'a t * IntInf.int * Random.gen -> 'a t * Random.gen

  (* `solvableRadical bdg (g, rng)` computes the largest normal soluble subgroup `O_infinity(g)`.

     Equivalents: Magma V2.30 `LMGRadical`. *)
  val solvableRadical : budget -> 'a t * Random.gen -> 'a t * Random.gen

  (* `center bdg (g, rng)` computes the center `Z(g)`.

     Equivalents: Magma V2.30 `LMGCentre`. *)
  val center : budget -> 'a t * Random.gen -> 'a t * Random.gen

  (* `derivedSubgroup bdg (g, rng)` computes `[g, g]`.

     Equivalents: Magma V2.30 `LMGDerivedGroup`. *)
  val derivedSubgroup : budget -> 'a t * Random.gen -> 'a t * Random.gen

  (* `chiefFactors bdg g` computes the chief factors of `g`.

     Equivalents: Magma V2.30 `LMGChiefFactors`. *)
  val chiefFactors : budget -> 'a t -> chief_factor list

  (* `compositionFactors bdg g` computes the simple composition factors of `g`.

     Equivalents: Magma V2.30 `LMGCompositionFactors`. *)
  val compositionFactors : budget -> 'a t -> {order : IntInf.int, name : string} list

  (* `radicalQuotient bdg (g, rng)` computes `g / O_infinity(g)` as a permutation group with quotient map.

     Equivalents: Magma V2.30 `LMGRadicalQuotient`. *)
  val radicalQuotient : budget -> 'a t * Random.gen -> {permGroup : perm_group, hom : ('a MatCtx.mat, Perm.t) MathMap.hom} * Random.gen

  (* `conjugacyClasses bdg (g, rng)` computes conjugacy class representatives and sizes of `g`.

     Equivalents: Magma V2.30 `LMGClasses`. *)
  val conjugacyClasses : budget -> 'a t * Random.gen -> 'a conj_class list * Random.gen

  (* `toPcGroupOpt bdg g` converts soluble `g` into an isomorphic `PC_GROUP.t`, or returns `NONE` if non-soluble. *)
  val toPcGroupOpt : budget -> 'a t -> pc_group option

  (* `groupCtx g` exposes `g` as a first-class `RingCtx.group_ctx`. *)
  val groupCtx : 'a t -> 'a MatCtx.mat RingCtx.group_ctx
end
