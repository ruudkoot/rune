(* Lattices with group action (`H33`, Plesken-Souvignier algorithms):
   immutable `G`-lattices `Z^n` with finite integral matrix group action
   `G <= GL_n(Z)`, exact invariant bilinear/symmetric/skew forms, positive-
   definite invariant Gram matrices, `Hom_{Z[G]}` and `End_{Z[G]}` bases,
   `G`-lattice isomorphism and crystallographic `Z`-class equivalence,
   mod-`p` MeatAxe maximal sublattices and dual minimal superlattices,
   Plesken-Souvignier centering trees, and Bravais groups.

   Follows Rune's global Magma/GAP right row-vector convention: generators
   `g in GL_n(Z)` act on row vectors on the right (`v |-> v * g`), so an
   invariant bilinear form `F` satisfies `g * F * g^T = F`, contragredient
   duals act via `g |-> (g^-1)^T`, and homomorphisms `X in Hom_{Z[G]}(L1, L2)`
   satisfy `g_i^{(1)} * X = X * g_i^{(2)}`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H33` (`Lattices with Group Action`), `GModule`,
   `InvariantForms`, `SymmetricForms`, `AntisymmetricForms`,
   `PositiveDefiniteForm`, `Hom`, `EndomorphismRing`, `IsIsomorphic`,
   `MaximalSublattices`, `MinimalSuperlattices`, `Sublattices`,
   `SublatticeClasses`, `ZClasses`, `BravaisGroup`, `BravaisDual`,
   `IsBravaisGroup`; GAP 4.12.1 `BravaisGroup`, `IsBravaisGroup`,
   `ZClassReps`. *)
signature G_LATTICE =
sig
  (* ---- Types ---- *)

  (* Immutable `G`-lattice of rank `n >= 1`: `Z^n` with right row-action
     generators in `GL_n(Z)` and optional validated positive-definite
     invariant Gram matrix. *)
  type t

  (* ---- Constructors and functorial operations ---- *)

  (* `fromGenerators gens` constructs a `G`-lattice from non-empty square unimodular integer matrices `gens` (`|det(g)| = 1`).

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `gens` is empty, has zero dimension, mismatched sizes, or `|det(g)| <> 1`.

     Equivalents: Magma V2.30 `GModule`, `LatticeWithAction`. *)
  val fromGenerators : IntMat.t list -> t

  (* `fromGeneratorsWithForm (gens, gram)` constructs a `G`-lattice with validated symmetric positive-definite invariant Gram matrix `gram` (`g * gram * g^T = gram`).

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `gram` is empty or not symmetric positive definite, sizes mismatch, any `g` is not unimodular, or `g * gram * g^T <> gram`.

     Equivalents: Magma V2.30 `LatticeWithGram` (with group action). *)
  val fromGeneratorsWithForm : IntMat.t list * IntMat.t -> t

  (* `fromPermGroup grp` builds the natural permutation `G`-lattice `Z[Omega]` of rank `PermGroup.degree grp` with right row action `e_i * pi = e_{i^pi}` and Gram `I_n`.

     Raises: `MathError.Error` with `Domain` if `PermGroup.degree grp < 1`.

     Equivalents: Magma V2.30 `PermutationModule` (over `Z`). *)
  val fromPermGroup : PermGroup.t -> t

  (* `fromLattice lat` constructs the `G`-lattice `(L, Aut(L))` from positive-definite lattice `lat` via `Lattice.qfAuto`.

     Raises: `MathError.Error` with `Domain` if `LatticeExt.rank lat < 1`.

     Equivalents: Magma V2.30 `AutomorphismGroup`, `GModule` of a lattice. *)
  val fromLattice : LatticeExt.t -> t

  (* `fromGram gram` constructs the `G`-lattice `(Z^n, Aut(Z^n, gram))` from symmetric positive-definite integer Gram matrix `gram` via `Lattice.qfAuto`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `gram` is empty or not symmetric positive definite. *)
  val fromGram : IntMat.t -> t

  (* `natural grp` builds the natural `G`-lattice `Z^n` for integral matrix group `grp <= GL_n(Z)`.

     Raises: `MathError.Error` with `Domain` if `MatGroupQZ.degreeInt grp < 1`.

     Equivalents: Magma V2.30 `NaturalGModule`, `GLattice`. *)
  val natural : MatGroupQZ.int_mat_group -> t

  (* `trivial n` builds the rank-`n` `G`-lattice with trivial group action and standard Euclidean Gram `I_n`.

     Raises: `MathError.Error` with `Domain` if `n < 1`. *)
  val trivial : int -> t

  (* `dual lat` constructs the contragredient dual `G`-lattice with generators `g |-> (g^-1)^T`.

     Equivalents: Magma V2.30 `Dual`. *)
  val dual : t -> t

  (* `directSum (l1, l2)` forms the external direct sum `l1 (+) l2` with block-diagonal generators.

     Raises: `MathError.Error` with `Domain` if `l1` and `l2` have different generator counts.

     Equivalents: Magma V2.30 `DirectSum`. *)
  val directSum : t * t -> t

  (* `tensorProduct (l1, l2)` forms the Kronecker tensor product `l1 (x) l2` (`g_i (x) h_i`).

     Raises: `MathError.Error` with `Domain` if `l1` and `l2` have different generator counts.

     Equivalents: Magma V2.30 `TensorProduct`. *)
  val tensorProduct : t * t -> t

  (* `symmetricSquare lat` constructs the symmetric square `Sym^2(lat)` of rank `n * (n + 1) / 2`.

     Equivalents: Magma V2.30 `SymmetricSquare`. *)
  val symmetricSquare : t -> t

  (* `exteriorSquare lat` constructs the exterior square `Lambda^2(lat)` of rank `n * (n - 1) / 2`.

     Raises: `MathError.Error` with `Domain` if `dimension lat < 2`.

     Equivalents: Magma V2.30 `ExteriorSquare`. *)
  val exteriorSquare : t -> t

  (* ---- Basic accessors and group enumeration ---- *)

  (* `dimension lat` returns the `Z`-rank `n >= 1` of `lat`.

     Equivalents: Magma V2.30 `Dimension`, `Rank`. *)
  val dimension : t -> int

  (* `generators lat` returns the defining unimodular right-action generators `g_i in GL_n(Z)` of `lat`.

     Equivalents: Magma V2.30 `ActionGenerators`. *)
  val generators : t -> IntMat.t list

  (* `gramMatrix lat` returns `SOME F` if a validated positive-definite invariant Gram matrix is stored on `lat`, else `NONE`. *)
  val gramMatrix : t -> IntMat.t option

  (* `toMatGroup lat` exposes the underlying integral matrix group `G <= GL_n(Z)` as a `MatGroupQZ.int_mat_group`. *)
  val toMatGroup : t -> MatGroupQZ.int_mat_group

  (* `groupOrder bdg lat` computes the exact finite group order `|G|` within `bdg`, returning `MathError.Undetermined` on budget.

     Raises: `MathError.Error` with `Domain` if `G` is proved infinite.

     Equivalents: Magma V2.30 `Order`. *)
  val groupOrder : GroupBudget.t -> t -> (IntInf.int, unit) MathError.decision

  (* `groupElements bdg lat` enumerates all elements of `G` within `bdg`, returning `MathError.Undetermined` with partial elements on budget.

     Raises: `MathError.Error` with `Domain` if `G` is proved infinite. *)
  val groupElements : GroupBudget.t -> t -> (IntMat.t list, IntMat.t list) MathError.decision

  (* ---- Invariant bilinear forms ---- *)

  (* `invariantForms lat` computes a primitive `Z`-basis of all invariant bilinear forms `{F in Z^{n x n} : g * F * g^T = F}`.

     Equivalents: Magma V2.30 `InvariantForms`. *)
  val invariantForms : t -> IntMat.t list

  (* `symInvariantForms lat` computes a primitive `Z`-basis of symmetric invariant forms `{F = F^T : g * F * g^T = F}`.

     Equivalents: Magma V2.30 `SymmetricForms`. *)
  val symInvariantForms : t -> IntMat.t list

  (* `skewInvariantForms lat` computes a primitive `Z`-basis of skew-symmetric invariant forms `{F = -F^T : g * F * g^T = F}`.

     Equivalents: Magma V2.30 `AntisymmetricForms`. *)
  val skewInvariantForms : t -> IntMat.t list

  (* `positiveDefiniteForm bdg lat` finds a positive-definite integral symmetric invariant form `F` (`g * F * g^T = F`).

     Raises: `MathError.Error` with `Domain` if `G` is proved infinite.

     Equivalents: Magma V2.30 `PositiveDefiniteForm`. *)
  val positiveDefiniteForm : GroupBudget.t -> t -> (IntMat.t, unit) MathError.decision

  (* ---- Homomorphisms, endomorphisms, and isomorphism ---- *)

  (* `homSpace (l1, l2)` computes a primitive `Z`-basis of `Hom_{Z[G]}(l1, l2) = {X in Z^{m x n} : g_i^{(1)} * X = X * g_i^{(2)}}`.

     Raises: `MathError.Error` with `Domain` if `l1` and `l2` have different generator counts.

     Equivalents: Magma V2.30 `Hom`, `GHom`. *)
  val homSpace : t * t -> IntMat.t list

  (* `endomorphismRing lat` computes a primitive `Z`-basis of `End_{Z[G]}(lat)`.

     Equivalents: Magma V2.30 `EndomorphismRing`. *)
  val endomorphismRing : t -> IntMat.t list

  (* `isGIsomorphic bdg (l1, l2)` finds unimodular `T in GL_n(Z)` with `T * g_i^{(2)} * T^-1 = g_i^{(1)}` for all `i`, or `NONE` if non-isomorphic.

     Raises: `MathError.Error` with `Domain` if generator counts differ or either group is proved infinite.

     Equivalents: Magma V2.30 `IsIsomorphic` (on `G`-lattices). *)
  val isGIsomorphic : GroupBudget.t -> t * t -> (IntMat.t option, unit) MathError.decision

  (* `isZClassEquivalent bdg (l1, l2)` finds unimodular `U in GL_n(Z)` with `U * G_2 * U^-1 = G_1` as subgroups of `GL_n(Z)`, or `NONE`.

     Raises: `MathError.Error` with `Domain` if either group is proved infinite.

     Equivalents: Magma V2.30 `IsGLZConjugate`; GAP 4.12.1 `IsZClassEquivalent`. *)
  val isZClassEquivalent : GroupBudget.t -> t * t -> (IntMat.t option, unit) MathError.decision

  (* ---- Plesken-Souvignier sublattice and centering algorithms ---- *)

  (* `sublatticeFromBasis (lat, basis)` constructs the `G`-invariant sublattice with full-rank integral row basis `basis`, validating `basis * g * basis^-1 in GL_n(Z)`.

     Raises: `MathError.Error` with `DimensionMismatch`, `Singular`, or `Domain` if `basis` has wrong shape, is singular, or is not `G`-invariant.

     Equivalents: Magma V2.30 `sub` (on `G`-lattices). *)
  val sublatticeFromBasis : t * IntMat.t -> t

  (* `maximalSublattices p lat` returns all maximal `G`-invariant `p`-sublattices `(B, M)` with `p * Z^n <= M < Z^n`.

     Reduces `lat` modulo prime `p` via `ModAlg` and `MeatAxe`, lifting each maximal `F_p[G]`-submodule to its canonical row-HNF basis `B`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: Magma V2.30 `MaximalSublattices`. *)
  val maximalSublattices : IntInf.int -> t -> (IntMat.t * t) list

  (* `minimalSuperlattices p lat` returns all minimal `G`-invariant `p`-superlattices `(H, M)` via duality on `dual lat`.

     Each `H` is the canonical row-HNF basis of `p * M <= L` for minimal superlattice `L < M <= (1/p) * L`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: Magma V2.30 `MinimalSuperlattices`. *)
  val minimalSuperlattices : IntInf.int -> t -> (IntMat.t * t) list

  (* `centeredSublattices bdg primes lat` enumerates primitive `G`-invariant sublattices over `primes` modulo homothety `Z_{>0}`.

     Runs the Plesken-Souvignier centering tree and returns `MathError.Undetermined` with partial results if `#maxSubgroups bdg` is exceeded.

     Raises: `MathError.Error` with `NotPrime` if any entry of `primes` is not prime.

     Equivalents: Magma V2.30 `Sublattices`, `SublatticeClasses`. *)
  val centeredSublattices :
      GroupBudget.t -> IntInf.int list -> t
      -> ((IntMat.t * t) list, (IntMat.t * t) list) MathError.decision

  (* `zClassRepresentatives bdg primes lat` returns one representative per crystallographic `Z`-class from `centeredSublattices`.

     Deduplicates centered sublattices modulo `GL_n(Z)`-conjugacy (`isZClassEquivalent`).

     Raises: `MathError.Error` with `NotPrime` if any entry of `primes` is not prime, or `Domain` if `G` is proved infinite.

     Equivalents: Magma V2.30 `ZClasses`, `SublatticeClasses`; GAP 4.12.1 `ZClassReps`. *)
  val zClassRepresentatives :
      GroupBudget.t -> IntInf.int list -> t
      -> ((IntMat.t * t) list, (IntMat.t * t) list) MathError.decision

  (* `gIsomRepresentatives bdg primes lat` deduplicates `centeredSublattices bdg primes lat` modulo strict `G`-lattice isomorphism (`isGIsomorphic`).

     Raises: `MathError.Error` with `NotPrime` if any entry of `primes` is not prime, or `Domain` if `G` is proved infinite. *)
  val gIsomRepresentatives :
      GroupBudget.t -> IntInf.int list -> t
      -> ((IntMat.t * t) list, (IntMat.t * t) list) MathError.decision

  (* ---- Bravais groups ---- *)

  (* `bravaisGroup bdg lat` computes the Bravais group `B(G) = cap_{F in F_sym(G)} Aut(Z^n, F)` via `Lattice.qfAuto`.

     Raises: `MathError.Error` with `Domain` if `G` is proved infinite.

     Equivalents: Magma V2.30 `BravaisGroup`; GAP 4.12.1 `BravaisGroup`. *)
  val bravaisGroup : GroupBudget.t -> t -> (t, unit) MathError.decision

  (* `bravaisDual bdg lat` computes the dual Bravais group `B(dual(G)) = dual(B(G))`.

     Raises: `MathError.Error` with `Domain` if `G` is proved infinite.

     Equivalents: Magma V2.30 `BravaisDual`. *)
  val bravaisDual : GroupBudget.t -> t -> (t, unit) MathError.decision

  (* `isBravaisGroup bdg lat` tests whether `G = B(G)`.

     Raises: `MathError.Error` with `Domain` if `G` is proved infinite.

     Equivalents: Magma V2.30 `IsBravaisGroup`; GAP 4.12.1 `IsBravaisGroup`. *)
  val isBravaisGroup : GroupBudget.t -> t -> (bool, unit) MathError.decision
end
