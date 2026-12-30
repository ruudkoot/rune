(* Finite right-action permutation groups (`H65`) with immutable BSGS handles,
   orbits, Atkinson block systems, actions, and constructors.

   Zero hidden `ref` caches: every `t` carries its validated `BSGS.t`, exact
   order, and `MathError.provenance`. Supports orbits, blocks, primitivity,
   coset/G-set actions, and direct, wreath, subdirect, and semidirect products.

   Area: Mathematics

   Equivalents: Magma V2.30 `H65` (`Permutation Groups`), `PermutationGroup`,
   `SymmetricGroup`, `AlternatingGroup`, `CyclicGroup`, `DihedralGroup`,
   `Orbit`, `Orbits`, `MinimalPartitions`, `IsTransitive`, `IsPrimitive`,
   `OrbitAction`, `BlocksAction`, `CosetAction`, `DirectProduct`,
   `WreathProduct`. *)
signature PERM_GROUP =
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

  (* Base and strong generating set (`BSGS.t`, refined via `where type`). *)
  type bsgs

  (* Immutable permutation group handle carrying degree, generators, BSGS, order, and provenance. *)
  type t

  (* Block system partitioning `{1, ..., n}` into blocks of equal size. *)
  type block_system = {
    blocks : int list list,  (* Sorted list of disjoint blocks covering `{1, ..., n}`. *)
    blockOf : int vector     (* 0-based map sending point `i - 1` to its 0-based block index. *)
  }

  (* Right G-set action of a permutation group on an arbitrary ordered point type `'pt`. *)
  type 'pt gset = {
    points : 'pt vector,
    action : 'pt * Perm.t -> 'pt,
    compare : 'pt * 'pt -> order
  }

  (* Result of a transitive or block/coset/G-set action homomorphism. *)
  type action_result = {
    image : t,
    hom : (Perm.t, Perm.t) MathMap.hom,
    kernel : t
  }

  (* ---- Construction and verification ---- *)

  (* `fromGens bdg (n, gens)` builds an unconditionally verified (`Proven`) permutation group on `{1, ..., n}`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` on invalid degree or generators.

     Equivalents: Magma V2.30 `PermutationGroup`. *)
  val fromGens : budget -> int * Perm.t list -> t

  (* `fromGensMode bdg mode (n, gens, rng)` builds a permutation group using `mode` (`LasVegas` or `MonteCarlo`). *)
  val fromGensMode : budget -> MathError.rand_mode -> int * Perm.t list * Random.gen -> t * Random.gen

  (* `fromGensUnverified bdg (n, gens, rng)` builds a fast `Probable` handle via randomized Schreier-Sims.

     Equivalents: Magma V2.30 `RandomSchreier`. *)
  val fromGensUnverified : budget -> int * Perm.t list * Random.gen -> t * Random.gen

  (* `verifyBsgs bdg g` upgrades a `Probable` handle to `Proven` via exact Sims verification.

     Equivalents: Magma V2.30 `Verify`. *)
  val verifyBsgs : budget -> t -> t

  (* `fromBsgs (gens, chain, prov)` constructs an immutable handle from a precomputed `bsgs`. *)
  val fromBsgs : Perm.t list * bsgs * MathError.provenance -> t

  (* ---- Standard permutation group constructors ---- *)

  (* `trivial n` returns the trivial permutation group on `{1, ..., n}`. *)
  val trivial : int -> t

  (* `sym n` constructs the symmetric group `S_n` (`n >= 1`).

     Raises: `MathError.Error` with `Domain` if `n < 1`.

     Equivalents: Magma V2.30 `SymmetricGroup`, `Sym`. *)
  val sym : int -> t

  (* `alt n` constructs the alternating group `A_n` (`n >= 1`).

     Raises: `MathError.Error` with `Domain` if `n < 1`.

     Equivalents: Magma V2.30 `AlternatingGroup`, `Alt`. *)
  val alt : int -> t

  (* `cyclic n` constructs the regular cyclic group `C_n` of degree `n >= 1`.

     Raises: `MathError.Error` with `Domain` if `n < 1`.

     Equivalents: Magma V2.30 `CyclicGroup`. *)
  val cyclic : int -> t

  (* `dihedral n` constructs the dihedral group `D_n` of order `2*n` on `n` points (`n >= 3`).

     Raises: `MathError.Error` with `Domain` if `n < 3`.

     Equivalents: Magma V2.30 `DihedralGroup`. *)
  val dihedral : int -> t

  (* `elementaryAbelian (p, k)` constructs the regular permutation rep of `(C_p)^k`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Domain` if `k < 0`.

     Equivalents: Magma V2.30 `ElementaryAbelianGroup`. *)
  val elementaryAbelian : int * int -> t

  (* `klein4 ()` constructs the Klein four-group `V_4` of degree `4`. *)
  val klein4 : unit -> t

  (* ---- Inspection and predicates ---- *)

  (* `degree g` returns the degree `n` of `g`. *)
  val degree : t -> int

  (* `generators g` returns the defining generating set of `g`. *)
  val generators : t -> Perm.t list

  (* `bsgs g` returns the underlying immutable `bsgs` of `g`. *)
  val bsgs : t -> bsgs

  (* `provenance g` returns `MathError.Proven` or `MathError.Probable`. *)
  val provenance : t -> MathError.provenance

  (* `order g` returns the exact order `|g|`. *)
  val order : t -> IntInf.int

  (* `base g` returns the base points of `g`. *)
  val base : t -> int list

  (* `strongGens g` returns the strong generators of `g`. *)
  val strongGens : t -> Perm.t list

  (* `isTrivial g` returns `true` iff `order g = 1`. *)
  val isTrivial : t -> bool

  (* `isAbelian g` returns `true` iff `g` is commutative. *)
  val isAbelian : t -> bool

  (* `isCyclic g` returns `true` iff `g` is cyclic. *)
  val isCyclic : t -> bool

  (* `isSymmetric g` returns `true` iff `g` is the full symmetric group on its support. *)
  val isSymmetric : t -> bool

  (* `isAlternating g` returns `true` iff `g` is the alternating group on its support. *)
  val isAlternating : t -> bool

  (* `member (g, p)` returns `true` iff `p` belongs to `g`. *)
  val member : t * Perm.t -> bool

  (* `equal (g, h)` returns `true` iff `g` and `h` contain the same permutations. *)
  val equal : t * t -> bool

  (* `isSubgroup (h, g)` returns `true` iff `h <= g`. *)
  val isSubgroup : t * t -> bool

  (* `isNormal (n, g)` returns `true` iff `n` is a normal subgroup of `g`. *)
  val isNormal : t * t -> bool

  (* `index (g, h)` returns `[g : h]` for subgroup `h <= g`.

     Raises: `MathError.Error` with `Domain` if `h` is not a subgroup of `g`. *)
  val index : t * t -> IntInf.int

  (* `random (g, rng)` samples a uniformly random permutation from `g`. *)
  val random : t * Random.gen -> Perm.t * Random.gen

  (* `elements bdg g` enumerates all elements of `g` within `bdg`.

     Raises: `MathError.Error` with `Budget` if `order g` exceeds `#maxCosets bdg`. *)
  val elements : budget -> t -> Perm.t list

  (* `groupCtx g` exposes `g` as a first-class `RingCtx.group_ctx`. *)
  val groupCtx : t -> Perm.t RingCtx.group_ctx

  (* ---- Orbits, stabilizers, blocks, primitivity, and actions ---- *)

  (* `orbit (g, pt)` returns the sorted orbit `pt^g` in `{1, ..., degree g}`.

     Raises: `MathError.Error` with `Domain` if `pt` is out of range. *)
  val orbit : t * int -> int list

  (* `orbits g` partitions `{1, ..., degree g}` into disjoint orbits of `g`. *)
  val orbits : t -> int list list

  (* `isTransitive g` returns `true` iff `g` has a single orbit on `{1, ..., degree g}`. *)
  val isTransitive : t -> bool

  (* `transitivity g` returns the exact transitivity degree `k >= 0` of `g`.

     Equivalents: Magma V2.30 `Transitivity`. *)
  val transitivity : t -> int

  (* `isRegular g` returns `true` iff `g` is transitive and `order g = degree g`. *)
  val isRegular : t -> bool

  (* `isSemiregular g` returns `true` iff every non-identity element fixes no point. *)
  val isSemiregular : t -> bool

  (* `isFrobenius g` returns `true` iff `g` is a transitive Frobenius permutation group. *)
  val isFrobenius : t -> bool

  (* `stabilizer bdg (g, pt)` returns the point stabilizer `g_pt`.

     Raises: `MathError.Error` with `Domain` if `pt` is out of range. *)
  val stabilizer : budget -> t * int -> t

  (* `pointwiseStabilizer bdg (g, pts)` returns the pointwise stabilizer fixing every point in `pts`.

     Raises: `MathError.Error` with `Domain` if any point in `pts` is out of range. *)
  val pointwiseStabilizer : budget -> t * int list -> t

  (* `minimalBlocks g` finds all minimal nontrivial block systems of transitive `g` via Atkinson's algorithm.

     Raises: `MathError.Error` with `Domain` if `g` is not transitive.

     Equivalents: Magma V2.30 `MinimalPartitions`. *)
  val minimalBlocks : t -> block_system list

  (* `allBlocks bdg g` enumerates all nontrivial block systems of transitive `g`.

     Raises: `MathError.Error` with `Domain` if `g` is not transitive.

     Equivalents: Magma V2.30 `AllPartitions`. *)
  val allBlocks : budget -> t -> block_system list

  (* `isPrimitive g` returns `true` iff `g` is transitive and admits no nontrivial block system.

     Equivalents: Magma V2.30 `IsPrimitive`. *)
  val isPrimitive : t -> bool

  (* `actionOnOrbit bdg (g, orb)` returns the induced action of `g` on `g`-invariant set `orb`.

     Raises: `MathError.Error` with `Domain` if `orb` is empty or not `g`-invariant.

     Equivalents: Magma V2.30 `OrbitAction`. *)
  val actionOnOrbit : budget -> t * int list -> action_result

  (* `actionOnBlocks bdg (g, bs)` returns the induced action of `g` on the blocks of `bs`.

     Equivalents: Magma V2.30 `BlocksAction`. *)
  val actionOnBlocks : budget -> t * block_system -> action_result

  (* `actionOnCosets bdg (g, h)` computes the right coset action of `g` on `h\g` with transversals.

     Raises: `MathError.Error` with `Domain` if `h` is not a subgroup of `g`, or `Budget` if `[g:h]` exceeds `bdg`.

     Equivalents: Magma V2.30 `CosetAction`, `Transversal`. *)
  val actionOnCosets : budget -> t * t -> {
    image : t,
    hom : (Perm.t, Perm.t) MathMap.hom,
    kernel : t,
    transversals : Perm.t vector
  }

  (* `actionOnGSet bdg (g, gs)` returns the induced permutation action of `g` on right G-set `gs`.

     Equivalents: Magma V2.30 `Action`. *)
  val actionOnGSet : budget -> t * 'pt gset -> action_result

  (* `regularAction bdg g` computes the faithful regular representation of `g` on `|g|` points.

     Raises: `MathError.Error` with `Budget` if `order g` exceeds `#maxCosets bdg`. *)
  val regularAction : budget -> t -> {image : t, iso : (Perm.t, Perm.t) MathMap.iso}

  (* `reduceDegree bdg g` searches for a smaller-degree faithful permutation representation of `g`.

     Equivalents: Magma V2.30 `DegreeReduction`. *)
  val reduceDegree : budget -> t -> {image : t, iso : (Perm.t, Perm.t) MathMap.iso}

  (* ---- Subgroups, quotients, products, and homomorphisms ---- *)

  (* `subgroup bdg (g, gens)` builds the subgroup `<gens> <= g`.

     Raises: `MathError.Error` with `Domain` if any generator is not in `g`. *)
  val subgroup : budget -> t * Perm.t list -> t

  (* `conjugateSubgroup bdg (h, x)` returns `x^-1 * h * x`.

     Raises: `MathError.Error` with `DimensionMismatch` if degrees differ. *)
  val conjugateSubgroup : budget -> t * Perm.t -> t

  (* `normalClosure bdg (g, h)` computes the smallest normal subgroup of `g` containing `h`.

     Equivalents: Magma V2.30 `NormalClosure`. *)
  val normalClosure : budget -> t * t -> t

  (* `commutatorSubgroup bdg (h, k)` computes `[h, k] = <[x, y] : x in h, y in k>`.

     Equivalents: Magma V2.30 `CommutatorSubgroup`. *)
  val commutatorSubgroup : budget -> t * t -> t

  (* `quotient bdg (g, n)` constructs a faithful permutation representation of `g / n`.

     Raises: `MathError.Error` with `Domain` if `n` is not normal in `g`.

     Equivalents: Magma V2.30 `quo`. *)
  val quotient : budget -> t * t -> {quot : t, hom : (Perm.t, Perm.t) MathMap.hom}

  (* `directProduct bdg gs` builds the intransitive direct product of `gs` with embeddings and projections.

     Equivalents: Magma V2.30 `DirectProduct`. *)
  val directProduct : budget -> t list -> {
    group : t,
    embeddings : (Perm.t, Perm.t) MathMap.hom list,
    projections : (Perm.t, Perm.t) MathMap.hom list
  }

  (* `wreathProduct bdg (g, h)` builds the imprimitive wreath product `g wr h` of degree `deg(g) * deg(h)`.

     Equivalents: Magma V2.30 `WreathProduct`. *)
  val wreathProduct : budget -> t * t -> t

  (* `wreathProductProductAction bdg (g, h)` builds the primitive product-action wreath product of degree `deg(g)^deg(h)`.

     Raises: `MathError.Error` with `Budget` if `deg(g)^deg(h)` exceeds `bdg`.

     Equivalents: Magma V2.30 `WreathProduct` (product action). *)
  val wreathProductProductAction : budget -> t * t -> t

  (* `subdirectProduct bdg (g1, g2, h1, h2)` builds the pullback `{(x, y) in g1 x g2 : h1 x = h2 y}`.

     Equivalents: Magma V2.30 `SubdirectProduct`. *)
  val subdirectProduct : budget -> t * t * (Perm.t, Perm.t) MathMap.hom * (Perm.t, Perm.t) MathMap.hom -> t

  (* `semidirectProduct bdg (n, h, act)` builds a permutation rep of `n :| h` for automorphism action `act`.

     Equivalents: Magma V2.30 `SemidirectProduct`. *)
  val semidirectProduct : budget -> t * t * (Perm.t * Perm.t -> Perm.t) -> t

  (* `homFromImages bdg (g, dst, images)` validates and builds a homomorphism on generators of `g`.

     Raises: `MathError.Error` with `Domain` if generator images do not extend to a homomorphism. *)
  val homFromImages : budget -> t * 'g RingCtx.group_ctx * 'g list -> (Perm.t, 'g) MathMap.hom

  (* `homKernel bdg (g, hom, eqDst)` computes the exact kernel of homomorphism `hom` on `g`. *)
  val homKernel : budget -> t * (Perm.t, 'g) MathMap.hom * ('g * 'g -> bool) -> t
end
