(* Magma V2.30 typed compatibility facades for Lattices (`H31`), Lattices over
   Number Fields (`H32`), Lattices with Group Action (`H33`), Quadratic Forms
   (`H34`), and Binary Quadratic Forms (`H35`).

   Wraps `Lattice`, `LatticeExt`, `NfLattice`, `GLattice`, `QuadForm`,
   `QuadFormExt`, and `Qfb` with exact Magma V2.30 intrinsic names.

   Area: Mathematics

   Equivalents: Magma V2.30 `H31` (`Lattices`), `H32` (`Lattices over Number
   Fields`), `H33` (`Lattices with Group Action`), `H34` (`Quadratic Forms`),
   `H35` (`Binary Quadratic Forms`). *)

(* Magma V2.30 Lattices compatibility facade (`H31`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H31` (`StandardLattice`, `LatticeWithGram`,
   `Lattice`, `RootLattice`, `LeechLattice`, `CoxeterToddLattice`,
   `BarnesWallLattice`, `LLL`, `BKZ`, `Seysen`, `ShortestVectors`,
   `ShortVectors`, `ClosestVectors`, `ThetaSeries`, `SuccessiveMinima`, `Dual`,
   `VoronoiCell`, `Genus`, `IsSameGenus`, `Mass`, `Neighbours`,
   `GenusRepresentatives`, `AutomorphismGroup`, `IsIsometric`). *)
signature MAGMA_LAT =
sig
  (* Positive-definite rational lattice handle (`LatticeExt.t`, refined via `where type`). *)
  type lat

  (* Precomputed lattice isometry fingerprint (`Lattice.isom_data`, refined via `where type`). *)
  type isom_data

  (* Root lattice family tag (`LatticeExt.root_type`). *)
  type root_type = LatticeExt.root_type

  (* Exact Voronoi cell descriptor (`LatticeExt.voronoi_cell`). *)
  type voronoi_cell = LatticeExt.voronoi_cell

  (* Local p-adic Jordan decomposition (`LatticeExt.local_jordan`). *)
  type local_jordan = LatticeExt.local_jordan

  (* Global Conway-Sloane genus symbol (`LatticeExt.genus_symbol`). *)
  type genus_symbol = LatticeExt.genus_symbol

  (* Kneser neighbor genus-enumeration options (`LatticeExt.genus_opts`). *)
  type genus_opts = LatticeExt.genus_opts

  (* Short-vector enumeration result (`Lattice.minim_result`). *)
  type minim_result = Lattice.minim_result

  (* Closest-vector enumeration result (`Lattice.cvp_result`). *)
  type cvp_result = Lattice.cvp_result

  (* Lattice automorphism group (`Lattice.auto_group`). *)
  type auto_group = Lattice.auto_group

  (* Default Kneser genus-enumeration budget (`LatticeExt.defaultGenusOpts`). *)
  val DefaultGenusOpts : genus_opts

  (* ---- Construction and inspection ---- *)

  (* `StandardLattice n` constructs the standard Euclidean lattice `Z^n`. *)
  val StandardLattice : int -> lat

  (* `LatticeWithGram gram` constructs a lattice from positive-definite integer Gram matrix `gram`. *)
  val LatticeWithGram : IntMat.t -> lat

  (* `LatticeWithRatGram gram` constructs a lattice from positive-definite rational Gram matrix `gram`. *)
  val LatticeWithRatGram : RatMat.t -> lat

  (* `Lattice basis` constructs a Euclidean lattice from full-rank rational row basis `basis`. *)
  val Lattice : RatMat.t -> lat

  (* `LatticeWithInner (basis, inner)` constructs a lattice with row basis `basis` and inner product `inner`. *)
  val LatticeWithInner : RatMat.t * RatMat.t -> lat

  (* `RootLattice rt` constructs the irreducible root lattice `A_n`, `D_n`, `E_6`, `E_7`, or `E_8`. *)
  val RootLattice : root_type -> lat

  (* `LeechLattice ()` constructs the 24-dimensional even unimodular Leech lattice `Lambda_24`. *)
  val LeechLattice : unit -> lat

  (* `CoxeterToddLattice ()` constructs the 12-dimensional Coxeter-Todd lattice `K_12`. *)
  val CoxeterToddLattice : unit -> lat

  (* `BarnesWallLattice ()` constructs the 16-dimensional Barnes-Wall lattice `BW_16`. *)
  val BarnesWallLattice : unit -> lat

  (* `Rank l` returns the rank of `l`. *)
  val Rank : lat -> int

  (* `Degree l` returns the ambient dimension of `l`. *)
  val Degree : lat -> int

  (* `BasisMatrix l` returns the rational row-basis matrix of `l`. *)
  val BasisMatrix : lat -> RatMat.t

  (* `InnerProductMatrix l` returns the ambient inner-product matrix of `l`. *)
  val InnerProductMatrix : lat -> RatMat.t

  (* `GramMatrix l` returns the rational Gram matrix `B * M * B^T` of `l`. *)
  val GramMatrix : lat -> RatMat.t

  (* `IntGramMatrix l` returns the integer Gram matrix of integral lattice `l`. *)
  val IntGramMatrix : lat -> IntMat.t

  (* `Determinant l` returns `det(GramMatrix l)`. *)
  val Determinant : lat -> Rational.t

  (* `IsIntegral l` tests whether `l` has integral Gram matrix. *)
  val IsIntegral : lat -> bool

  (* `IsEven l` tests whether `l` is even integral. *)
  val IsEven : lat -> bool

  (* `IsUnimodular l` tests whether `l` is integral with determinant `1`. *)
  val IsUnimodular : lat -> bool

  (* `Level l` returns the exact level `N` of integral lattice `l`. *)
  val Level : lat -> IntInf.int

  (* `ScaledLattice (c, l)` rescales the Gram matrix of `l` by positive rational `c`. *)
  val ScaledLattice : Rational.t * lat -> lat

  (* ---- Reduction, vectors, theta series, and structural operations ---- *)

  (* `LLL l` returns an isometric LLL-reduced representation of lattice `l`. *)
  val LLL : lat -> lat

  (* `LLLBasis opts basis` computes unimodular LLL transformation `T` for integer row basis `basis`. *)
  val LLLBasis : {delta : Rational.t, removeDeps : bool} -> IntMat.t -> IntMat.t

  (* `LLLGram opts gram` computes unimodular LLL transformation `T` for PSD Gram matrix `gram`. *)
  val LLLGram : {delta : Rational.t} -> IntMat.t -> IntMat.t

  (* `BKZ opts basis` computes unimodular BKZ transformation `T` for integer row basis `basis`. *)
  val BKZ : {blockSize : int, delta : Rational.t} -> IntMat.t -> IntMat.t

  (* `Seysen basis` computes unimodular Seysen transformation `T` for integer row basis `basis`. *)
  val Seysen : IntMat.t -> IntMat.t

  (* `LinearRelation prec opts xs` finds a small integer relation among complex balls `xs`. *)
  val LinearRelation : int -> {bitDrop : int option} -> ComplexBall.t vector -> IntInf.int vector

  (* `ShortestVectors l` enumerates nonzero minimal-norm vectors of integral lattice `l`. *)
  val ShortestVectors : lat -> minim_result

  (* `ShortVectors (l, bound, maxVecsOpt)` enumerates nonzero vectors of norm `<= bound` in integral `l`. *)
  val ShortVectors : lat * IntInf.int * int option -> minim_result

  (* `ShortVectorsGram spec` runs Fincke-Pohst enumeration directly on an integer Gram matrix. *)
  val ShortVectorsGram : {gram : IntMat.t, boundOpt : IntInf.int option, maxVecsOpt : int option} -> minim_result

  (* `ClosestVectors prec spec` finds closest lattice vectors to `target` under integer Gram matrix `gram`. *)
  val ClosestVectors : int -> {gram : IntMat.t, target : RealBall.t vector, boundOpt : RealBall.t option, maxVecsOpt : int option} -> cvp_result

  (* `ThetaSeries (l, prec)` computes theta series coefficients `[a_0, ..., a_prec]` of integral `l`. *)
  val ThetaSeries : lat * int -> IntInf.int vector

  (* `ThetaSeriesGram spec` computes theta series coefficients directly from an integer Gram matrix. *)
  val ThetaSeriesGram : {gram : IntMat.t, prec : int} -> IntInf.int vector

  (* `SuccessiveMinima gram` computes successive minima `[lambda_1, ..., lambda_n]` with achieving vectors. *)
  val SuccessiveMinima : IntMat.t -> (IntInf.int * IntInf.int vector) list

  (* `Sublattice (l, coords)` constructs the sublattice of `l` spanned by integer row coordinates `coords`. *)
  val Sublattice : lat * IntMat.t -> lat

  (* `EvenSublattice l` returns the maximal even sublattice of integral lattice `l`. *)
  val EvenSublattice : lat -> lat

  (* `Dual l` returns the dual lattice `L^*`. *)
  val Dual : lat -> lat

  (* `DualGram gram` returns the rational inverse Gram matrix `gram^-1`. *)
  val DualGram : IntMat.t -> RatMat.t

  (* `OverlayLattice (l, glueVecs)` constructs the overlattice `L + sum Z * g_i`. *)
  val OverlayLattice : lat * Rational.t vector list -> lat

  (* `DirectSum (l1, l2)` forms the orthogonal direct sum `l1 (+) l2`. *)
  val DirectSum : lat * lat -> lat

  (* `DirectSumList ls` forms the orthogonal direct sum of lattices `ls`. *)
  val DirectSumList : lat list -> lat

  (* `TensorProduct (l1, l2)` forms the Kronecker tensor product lattice `l1 (x) l2`. *)
  val TensorProduct : lat * lat -> lat

  (* `Index (superL, subL)` returns the index `[superL : subL]`. *)
  val Index : lat * lat -> IntInf.int

  (* ---- Voronoi cell, genus, mass, Kneser neighbors, and automorphisms ---- *)

  (* `VoronoiCell l` computes relevant vectors, Voronoi vertices, and squared covering radius of `l`. *)
  val VoronoiCell : lat -> voronoi_cell

  (* `JordanDecomposition (l, p)` computes the `p`-adic Jordan decomposition of integral `l`. *)
  val JordanDecomposition : lat * IntInf.int -> local_jordan

  (* `Genus l` computes the canonical Conway-Sloane global genus symbol of integral `l`. *)
  val Genus : lat -> genus_symbol

  (* `IsSameGenus (l1, l2)` tests whether integral lattices `l1` and `l2` share a global genus. *)
  val IsSameGenus : lat * lat -> bool

  (* `Mass l` computes the exact Smith-Minkowski-Siegel mass of integral lattice `l`. *)
  val Mass : lat -> Rational.t

  (* `Neighbours (l, p)` returns non-isometric Kneser `p`-neighbors of integral lattice `l`. *)
  val Neighbours : lat * IntInf.int -> lat list

  (* `GenusRepresentatives opts l` enumerates all isometry classes in `Genus l` certified by `Mass l`. *)
  val GenusRepresentatives : genus_opts -> lat -> (lat list, lat list) MathError.decision

  (* `AutomorphismGroup l` computes the finite automorphism group `Aut(l)` of integral lattice `l`. *)
  val AutomorphismGroup : lat -> auto_group

  (* `AutomorphismGroupGram (gram, extraGrams)` computes `Aut(gram)` preserving `extraGrams`. *)
  val AutomorphismGroupGram : IntMat.t * IntMat.t list -> auto_group

  (* `IsIsometric (l1, l2)` returns `(true, SOME T)` if integral `l1` and `l2` are isometric, else `(false, NONE)`. *)
  val IsIsometric : lat * lat -> bool * IntMat.t option

  (* `IsomInit (gram, maxNormOpt)` precomputes canonical fingerprints for Gram isometry testing. *)
  val IsomInit : IntMat.t * IntInf.int option -> isom_data

  (* `IsIsometricGram (data, gram2)` tests isometry against precomputed `data`. *)
  val IsIsometricGram : isom_data * IntMat.t -> IntMat.t option

  (* `Orbits (grp, vecs)` partitions row vectors `vecs` into orbits under `grp`. *)
  val Orbits : auto_group * IntInf.int vector list -> IntInf.int vector list list

  (* `PerfectionRank gram` computes the perfection rank of positive-definite `gram`. *)
  val PerfectionRank : IntMat.t -> int
end

(* Magma V2.30 Lattices over Number Fields compatibility facade (`H32`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H32` (`NumberFieldLattice`, `QuadraticLattice`,
   `HermitianLattice`, `PseudoBasis`, `GramMatrix`, `Volume`, `Scale`, `Norm`,
   `Dual`, `IsDefinite`, `TraceLattice`, `ShortVectors`, `AutomorphismGroup`,
   `IsIsometric`, `JordanDecomposition`, `Genus`, `IsSameGenus`, `Mass`,
   `Neighbours`, `GenusRepresentatives`). *)
signature MAGMA_LAT_NF =
sig
  (* Number-field lattice handle (`NfLattice.t`, refined via `where type`). *)
  type lat

  (* Sesquilinear form kind (`NfLattice.form_kind`). *)
  type form_kind = NfLattice.form_kind

  (* Prime splitting type (`NfLattice.prime_split`). *)
  type prime_split = NfLattice.prime_split

  (* Local Jordan block (`NfLattice.local_jordan_block`). *)
  type local_jordan_block = NfLattice.local_jordan_block

  (* Local Jordan descriptor (`NfLattice.local_jordan`). *)
  type local_jordan = NfLattice.local_jordan

  (* Global genus symbol (`NfLattice.genus_symbol`). *)
  type genus_symbol = NfLattice.genus_symbol

  (* Finite `O_K`-linear automorphism group (`NfLattice.auto_group`). *)
  type auto_group = NfLattice.auto_group

  (* Kneser `pr`-neighbor enumeration budget (`NfLattice.neighbor_opts`). *)
  type neighbor_opts = NfLattice.neighbor_opts

  (* Default Kneser neighbor budget (`NfLattice.defaultNeighborOpts`). *)
  val DefaultNeighborOpts : neighbor_opts

  (* `NumberFieldLattice spec` constructs a quadratic `O_K`-lattice from `{nf, gram, pseudoBasis}`. *)
  val NumberFieldLattice : {
    nf : Nf.t,
    gram : Nf.elt vector vector,
    pseudoBasis : (Ideal.t * Nf.elt vector) list option
  } -> lat

  (* `HermitianLattice spec` constructs a Hermitian `O_K`-lattice from `{nf, involution, gram, pseudoBasis}`. *)
  val HermitianLattice : {
    nf : Nf.t,
    involution : Nf.elt -> Nf.elt,
    gram : Nf.elt vector vector,
    pseudoBasis : (Ideal.t * Nf.elt vector) list option
  } -> lat

  (* `FreeQuadraticLattice (nf, gram)` constructs the free quadratic lattice `O_K^n`. *)
  val FreeQuadraticLattice : Nf.t * Nf.elt vector vector -> lat

  (* `FreeHermitianLattice (nf, involution, gram)` constructs the free Hermitian lattice `O_K^n`. *)
  val FreeHermitianLattice : Nf.t * (Nf.elt -> Nf.elt) * Nf.elt vector vector -> lat

  (* `Rank l` returns the `O_K`-rank of `l`. *)
  val Rank : lat -> int

  (* `BaseRing l` returns the base number field `K` of `l`. *)
  val BaseRing : lat -> Nf.t

  (* `FormKind l` returns `Quadratic` or `Hermitian`. *)
  val FormKind : lat -> form_kind

  (* `GramMatrix l` returns the ambient Gram matrix of `l`. *)
  val GramMatrix : lat -> Nf.elt vector vector

  (* `PseudoBasis l` returns the Dedekind pseudobasis `[(a_i, v_i)]` of `l`. *)
  val PseudoBasis : lat -> (Ideal.t * Nf.elt vector) list

  (* `SteinitzClass l` returns a fractional ideal representing the Steinitz class of `l`. *)
  val SteinitzClass : lat -> Ideal.t

  (* `IsFree l` tests whether `l` is a free `O_K`-module. *)
  val IsFree : lat -> bool

  (* `Volume l` computes the exact volume fractional ideal of `l`. *)
  val Volume : lat -> Ideal.t

  (* `Scale l` computes the exact scale fractional ideal of `l`. *)
  val Scale : lat -> Ideal.t

  (* `Norm l` computes the exact norm fractional ideal of `l`. *)
  val Norm : lat -> Ideal.t

  (* `IsIntegral l` tests whether `Scale l` lies in `O_K`. *)
  val IsIntegral : lat -> bool

  (* `IsModular l` tests whether `l` is `Scale l`-modular. *)
  val IsModular : lat -> bool

  (* `IsUnimodular l` tests whether `l` is integral with unit volume ideal. *)
  val IsUnimodular : lat -> bool

  (* `Dual l` computes the dual lattice `l^#`. *)
  val Dual : lat -> lat

  (* `DirectSum (l1, l2)` forms the orthogonal direct sum `l1 (+) l2`. *)
  val DirectSum : lat * lat -> lat

  (* `Rescale (l, alpha)` rescales the ambient Gram matrix by `alpha`. *)
  val Rescale : lat * Nf.elt -> lat

  (* `ScaleByIdeal (l, a)` replaces `l` by `a * l`. *)
  val ScaleByIdeal : lat * Ideal.t -> lat

  (* `IsDefinite l` certifies whether `l` is totally positive definite. *)
  val IsDefinite : lat -> bool

  (* `TraceLattice l` builds the rational `Z`-trace lattice of definite `l`. *)
  val TraceLattice : lat -> LatticeExt.t

  (* `ShortVectors spec` enumerates half-space short vectors of trace norm `<= bound`. *)
  val ShortVectors : {lattice : lat, bound : Rational.t, maxVecs : int option} -> (Nf.elt vector * Rational.t) list

  (* `AutomorphismGroup l` computes the finite `O_K`-linear automorphism group of definite `l`. *)
  val AutomorphismGroup : lat -> auto_group

  (* `AutomorphismOrder l` returns `|Aut_{O_K}(l)|` for definite `l`. *)
  val AutomorphismOrder : lat -> IntInf.int

  (* `IsIsometric (l1, l2)` returns `(true, SOME U)` if definite `l1` and `l2` are `O_K`-isometric, else `(false, NONE)`. *)
  val IsIsometric : lat * lat -> bool * Nf.elt vector vector option

  (* `JordanDecomposition (l, pr)` computes the local `pr`-adic Jordan blocks of `l`. *)
  val JordanDecomposition : lat * Nf.prime_ideal -> local_jordan_block list

  (* `Genus l` computes the global genus descriptor of `l`. *)
  val Genus : lat -> genus_symbol

  (* `IsSameGenus (l1, l2)` tests whether `l1` and `l2` lie in the same global genus. *)
  val IsSameGenus : lat * lat -> bool

  (* `Mass l` computes the exact Kirschmer-Shimura-Siegel mass of definite `l`. *)
  val Mass : lat -> Rational.t

  (* `Neighbours (l, pr)` returns distinct Kneser `pr`-neighbors of `l`. *)
  val Neighbours : lat * Nf.prime_ideal -> lat list

  (* `GenusRepresentatives opts l` enumerates all isometry classes in `Genus l` certified by `Mass l`. *)
  val GenusRepresentatives : neighbor_opts -> lat -> (lat list, lat list) MathError.decision
end

(* Magma V2.30 Lattices with Group Action compatibility facade (`H33`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H33` (`GLattice`, `NaturalGModule`,
   `PermutationModule`, `InvariantForms`, `SymmetricForms`,
   `AntisymmetricForms`, `PositiveDefiniteForm`, `Hom`, `EndomorphismRing`,
   `IsIsomorphic`, `IsGLZConjugate`, `MaximalSublattices`,
   `MinimalSuperlattices`, `Sublattices`, `ZClasses`, `BravaisGroup`,
   `BravaisDual`, `IsBravaisGroup`). *)
signature MAGMA_GLAT =
sig
  (* `G`-lattice handle (`GLattice.t`, refined via `where type`). *)
  type glat

  (* `GLattice gens` constructs a `G`-lattice from unimodular integer generators `gens`. *)
  val GLattice : IntMat.t list -> glat

  (* `GLatticeWithForm (gens, gram)` constructs a `G`-lattice with invariant positive-definite `gram`. *)
  val GLatticeWithForm : IntMat.t list * IntMat.t -> glat

  (* `PermutationModuleZ grp` builds the natural permutation `G`-lattice `Z[Omega]` of `grp`. *)
  val PermutationModuleZ : PermGroup.t -> glat

  (* `FromLattice lat` constructs `(L, Aut(L))` from positive-definite lattice `lat`. *)
  val FromLattice : LatticeExt.t -> glat

  (* `FromGram gram` constructs `(Z^n, Aut(Z^n, gram))` from integer Gram matrix `gram`. *)
  val FromGram : IntMat.t -> glat

  (* `NaturalGModule grp` builds the natural `G`-lattice for integral matrix group `grp <= GL_n(Z)`. *)
  val NaturalGModule : MatGroupQZ.int_mat_group -> glat

  (* `TrivialGLattice n` builds the rank-`n` `G`-lattice with trivial action. *)
  val TrivialGLattice : int -> glat

  (* `Dual lat` constructs the contragredient dual `G`-lattice. *)
  val Dual : glat -> glat

  (* `DirectSum (l1, l2)` forms the external direct sum `l1 (+) l2`. *)
  val DirectSum : glat * glat -> glat

  (* `TensorProduct (l1, l2)` forms the Kronecker tensor product `l1 (x) l2`. *)
  val TensorProduct : glat * glat -> glat

  (* `SymmetricSquare lat` constructs `Sym^2(lat)`. *)
  val SymmetricSquare : glat -> glat

  (* `ExteriorSquare lat` constructs `Lambda^2(lat)`. *)
  val ExteriorSquare : glat -> glat

  (* `Dimension lat` returns the `Z`-rank of `lat`. *)
  val Dimension : glat -> int

  (* `ActionGenerators lat` returns the defining unimodular generators of `lat`. *)
  val ActionGenerators : glat -> IntMat.t list

  (* `GramMatrix lat` returns `SOME F` if a validated invariant Gram matrix is attached, else `NONE`. *)
  val GramMatrix : glat -> IntMat.t option

  (* `ToMatGroup lat` exposes the acting integral matrix group as a `MatGroupQZ.int_mat_group`. *)
  val ToMatGroup : glat -> MatGroupQZ.int_mat_group

  (* `Order bdg lat` computes the exact finite group order `|G|` within `bdg`. *)
  val Order : GroupBudget.t -> glat -> (IntInf.int, unit) MathError.decision

  (* `GroupElements bdg lat` enumerates elements of `G` within `bdg`. *)
  val GroupElements : GroupBudget.t -> glat -> (IntMat.t list, IntMat.t list) MathError.decision

  (* `InvariantForms lat` returns a primitive Z-basis of invariant bilinear forms of `lat`. *)
  val InvariantForms : glat -> IntMat.t list

  (* `SymmetricForms lat` returns a primitive Z-basis of symmetric invariant forms of `lat`. *)
  val SymmetricForms : glat -> IntMat.t list

  (* `AntisymmetricForms lat` returns a primitive Z-basis of skew-symmetric invariant forms of `lat`. *)
  val AntisymmetricForms : glat -> IntMat.t list

  (* `PositiveDefiniteForm bdg lat` finds a positive-definite symmetric invariant form of `lat`. *)
  val PositiveDefiniteForm : GroupBudget.t -> glat -> (IntMat.t, unit) MathError.decision

  (* `Hom (l1, l2)` returns a primitive Z-basis of `Hom_{Z[G]}(l1, l2)`. *)
  val Hom : glat * glat -> IntMat.t list

  (* `EndomorphismRing lat` returns a primitive Z-basis of `End_{Z[G]}(lat)`. *)
  val EndomorphismRing : glat -> IntMat.t list

  (* `IsIsomorphic bdg (l1, l2)` tests `G`-lattice isomorphism returning unimodular witness `T`. *)
  val IsIsomorphic : GroupBudget.t -> glat * glat -> (IntMat.t option, unit) MathError.decision

  (* `IsGLZConjugate bdg (l1, l2)` tests crystallographic `Z`-class equivalence returning witness `U`. *)
  val IsGLZConjugate : GroupBudget.t -> glat * glat -> (IntMat.t option, unit) MathError.decision

  (* `SublatticeFromBasis (lat, basis)` constructs a validated `G`-invariant sublattice from row basis `basis`. *)
  val SublatticeFromBasis : glat * IntMat.t -> glat

  (* `MaximalSublattices p lat` returns all maximal `G`-invariant `p`-sublattices `(B, M)`. *)
  val MaximalSublattices : IntInf.int -> glat -> (IntMat.t * glat) list

  (* `MinimalSuperlattices p lat` returns all minimal `G`-invariant `p`-superlattices `(H, M)`. *)
  val MinimalSuperlattices : IntInf.int -> glat -> (IntMat.t * glat) list

  (* `Sublattices bdg primes lat` enumerates centered `G`-invariant sublattices over `primes`. *)
  val Sublattices : GroupBudget.t -> IntInf.int list -> glat -> ((IntMat.t * glat) list, (IntMat.t * glat) list) MathError.decision

  (* `ZClasses bdg primes lat` returns crystallographic `Z`-class representatives over `primes`. *)
  val ZClasses : GroupBudget.t -> IntInf.int list -> glat -> ((IntMat.t * glat) list, (IntMat.t * glat) list) MathError.decision

  (* `GIsomClasses bdg primes lat` returns `G`-isomorphism representatives over `primes`. *)
  val GIsomClasses : GroupBudget.t -> IntInf.int list -> glat -> ((IntMat.t * glat) list, (IntMat.t * glat) list) MathError.decision

  (* `BravaisGroup bdg lat` computes the Bravais group `B(G)` of `lat`. *)
  val BravaisGroup : GroupBudget.t -> glat -> (glat, unit) MathError.decision

  (* `BravaisDual bdg lat` computes the dual Bravais group `B(dual(G))`. *)
  val BravaisDual : GroupBudget.t -> glat -> (glat, unit) MathError.decision

  (* `IsBravaisGroup bdg lat` tests whether `G = B(G)`. *)
  val IsBravaisGroup : GroupBudget.t -> glat -> (bool, unit) MathError.decision
end

(* Magma V2.30 Quadratic Forms compatibility facade (`H34`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H34` (`OrthogonalizeGram`, `ArfInvariant`,
   `WittIndex`, `IsotropicSubspace`, `HasseMinkowskiInvariant`,
   `WittInvariant`, `IsLocallyIsometric`, `IsIsometric`, `IsLocallyIsotropic`,
   `IsIsotropic`, `HyperbolicSplitting`). *)
signature MAGMA_QUAD_FORM =
sig
  (* Isotropic solver outcome (`QuadForm.solve_result`). *)
  type solve_result = QuadForm.solve_result

  (* Finite-field congruence diagonalization (`'a QuadFormExt.diag_result`). *)
  type 'a diag_result = 'a QuadFormExt.diag_result

  (* Characteristic-2 canonical block form (`'a QuadFormExt.char2_canonical`). *)
  type 'a char2_canonical = 'a QuadFormExt.char2_canonical

  (* Rational congruence diagonalization (`QuadFormExt.rat_diag_result`). *)
  type rat_diag_result = QuadFormExt.rat_diag_result

  (* ---- Evaluation, reduction, solving, and parametrization ---- *)

  (* `BilinearEval (g, x, y)` evaluates `x^T * g * y`. *)
  val BilinearEval : RatMat.t * Rational.t vector * Rational.t vector -> Rational.t

  (* `Eval (g, x)` evaluates the quadratic form `x^T * g * x`. *)
  val Eval : RatMat.t * Rational.t vector -> Rational.t

  (* `EvalMatrix (g, xMat)` evaluates `xMat^T * g * xMat`. *)
  val EvalMatrix : RatMat.t * RatMat.t -> RatMat.t

  (* `GaussReduction g` computes Lagrange/Gauss diagonalization of symmetric `g`. *)
  val GaussReduction : RatMat.t -> {transform : RatMat.t, diag : Rational.t vector}

  (* `Signature g` returns `(pos, neg)` Sylvester inertia of symmetric `g`. *)
  val Signature : RatMat.t -> int * int

  (* `Minimize g` minimizes the determinant of symmetric integer matrix `g`. *)
  val Minimize : IntMat.t -> {form : IntMat.t, transform : RatMat.t, scale : IntInf.int}

  (* `Solve g` finds a rational isotropic vector or certifies a local Hasse obstruction. *)
  val Solve : IntMat.t -> solve_result

  (* `Parametrize (g, sol, degFlag)` parametrizes rational points on the ternary conic `x^T * g * x = 0`. *)
  val Parametrize : IntMat.t * IntInf.int vector * bool -> IntPoly.t vector

  (* ---- Quadratic forms over finite fields `F_q` ---- *)

  (* `OrthogonalizeGramFinite (ffCtx, mat)` diagonalizes symmetric `mat` over odd-char `ffCtx`. *)
  val OrthogonalizeGramFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a diag_result

  (* `Char2CanonicalFinite (ffCtx, mat)` computes canonical hyperbolic-plus-anisotropic form in char `2`. *)
  val Char2CanonicalFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a char2_canonical

  (* `ArfInvariant (ffCtx, mat)` computes the Arf invariant (`0` or `1`) of a nonsingular char-2 quadratic form. *)
  val ArfInvariant : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> int

  (* `WittIndexFinite (ffCtx, mat)` returns the Witt index of `mat` over `ffCtx`. *)
  val WittIndexFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> int

  (* `IsotropicVectorFinite (ffCtx, mat)` finds a nonzero isotropic vector over `ffCtx`, or `NONE`. *)
  val IsotropicVectorFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a vector option

  (* `IsIsometricFinite (ffCtx, m1, m2)` tests quadratic-form isometry over `ffCtx`. *)
  val IsIsometricFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat * 'a MatCtx.mat -> bool

  (* ---- Quadratic forms over `Q_p`, `R`, and `Q` ---- *)

  (* `OrthogonalizeGram g` computes rational congruence diagonalization `{transform, diag}`. *)
  val OrthogonalizeGram : RatMat.t -> rat_diag_result

  (* `HasseMinkowskiInvariant (g, pOpt)` computes Serre's Hasse-Witt invariant at prime `p` or `oo` (`NONE`). *)
  val HasseMinkowskiInvariant : RatMat.t * IntInf.int option -> int

  (* `WittInvariant (g, pOpt)` computes the local Witt invariant in `{~1, 1}` at `pOpt`. *)
  val WittInvariant : RatMat.t * IntInf.int option -> int

  (* `RamifiedPrimes g` returns all finite primes `p` where `HasseMinkowskiInvariant (g, SOME p) = ~1`. *)
  val RamifiedPrimes : RatMat.t -> IntInf.int list

  (* `IsLocallyIsometric (g1, g2, pOpt)` tests local isometry over `Q_p` (`SOME p`) or `R` (`NONE`). *)
  val IsLocallyIsometric : RatMat.t * RatMat.t * IntInf.int option -> bool

  (* `IsIsometric (g1, g2)` tests global rational isometry via the Hasse-Minkowski theorem. *)
  val IsIsometric : RatMat.t * RatMat.t -> bool

  (* `IsLocallyIsotropic (g, pOpt)` tests local isotropy over `Q_p` or `R`. *)
  val IsLocallyIsotropic : RatMat.t * IntInf.int option -> bool

  (* `IsIsotropic g` tests whether `g` has a nonzero rational isotropic vector. *)
  val IsIsotropic : RatMat.t -> bool

  (* `WittIndex g` returns the Witt index of `g` over `Q`. *)
  val WittIndex : RatMat.t -> int

  (* `IsotropicSubspace g` computes a maximal totally isotropic subspace of `g` over `Q`. *)
  val IsotropicSubspace : RatMat.t -> Rational.t VecSpace.t

  (* `HyperbolicSplitting g` computes the orthogonal Witt decomposition of `g` over `Q`. *)
  val HyperbolicSplitting : RatMat.t -> Rational.t PolarSpace.witt_decomp
end

(* Magma V2.30 Binary Quadratic Forms compatibility facade (`H35`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H35` (`QuadraticForm`, `Discriminant`,
   `Reduction`, `Composition`, `Power`, `PrimeForm`, `ClassNumber`,
   `IsFundamentalDiscriminant`, `Conductor`, `FundamentalDiscriminant`,
   `PrincipalForm`, `IsEquivalent`, `ClassGroup`, `AmbiguousForms`,
   `GenusCharacters`, `HilbertClassPolynomial`, `WeberClassPolynomial`). *)
signature MAGMA_QUAD_BIN =
sig
  (* Binary quadratic form handle (`Qfb.t`, refined via `where type`). *)
  eqtype form

  (* Unimodular `2x2` matrix in `SL_2(Z)` (`Qfb.sl2`). *)
  type sl2 = Qfb.sl2

  (* Form class group result (`Qfb.class_group_result`). *)
  type class_group_result = Qfb.class_group_result

  (* `QuadraticForm (a, b, c)` constructs `a*x^2 + b*x*y + c*y^2`. *)
  val QuadraticForm : IntInf.int * IntInf.int * IntInf.int -> form

  (* `Coefficients q` returns `(a, b, c)`. *)
  val Coefficients : form -> IntInf.int * IntInf.int * IntInf.int

  (* `Discriminant q` returns `D = b^2 - 4*a*c`. *)
  val Discriminant : form -> IntInf.int

  (* `IsPositiveDefinite q` returns `true` iff `D < 0` and `a > 0`. *)
  val IsPositiveDefinite : form -> bool

  (* `Eval (q, x, y)` evaluates `a*x^2 + b*x*y + c*y^2`. *)
  val Eval : form * IntInf.int * IntInf.int -> IntInf.int

  (* `Reduction q` reduces `q` to canonical reduced form. *)
  val Reduction : form -> form

  (* `ReductionSL2 q` reduces `q` and returns the transforming matrix in `SL_2(Z)`. *)
  val ReductionSL2 : form -> form * sl2

  (* `Composition (q1, q2)` computes the reduced Gauss composition of `q1` and `q2`. *)
  val Composition : form * form -> form

  (* `CompositionRaw (q1, q2)` computes unreduced Gauss composition of `q1` and `q2`. *)
  val CompositionRaw : form * form -> form

  (* `Nucomp (q1, q2, l)` computes Shanks NUCOMP composition with bound `l`. *)
  val Nucomp : form * form * IntInf.int -> form

  (* `Power (q, n)` computes the reduced `n`-th power of `q` in the class group. *)
  val Power : form * IntInf.int -> form

  (* `Nupow (q, n, l)` computes the `n`-th power of `q` via NUDUPL/NUCOMP. *)
  val Nupow : form * IntInf.int * IntInf.int -> form

  (* `PrimeForm (d, p)` builds a primitive form of discriminant `d` with leading coefficient `p`, or `NONE`. *)
  val PrimeForm : IntInf.int * IntInf.int -> form option

  (* `ClassNumber d` computes the class number `h(d)`. *)
  val ClassNumber : IntInf.int -> IntInf.int

  (* `HurwitzClassNumber n` computes the exact rational Hurwitz class number `H(n)`. *)
  val HurwitzClassNumber : IntInf.int -> Rational.t

  (* `Cornacchia (d, n)` solves `x^2 + d*y^2 = n` in positive coprime integers. *)
  val Cornacchia : IntInf.int * IntInf.int -> (IntInf.int * IntInf.int) option

  (* `Cornacchia4 (d, n)` solves `x^2 + d*y^2 = 4*n` in positive coprime integers. *)
  val Cornacchia4 : IntInf.int * IntInf.int -> (IntInf.int * IntInf.int) option

  (* `Solve (q, n, allFlag)` solves `q(x, y) = n` in integers. *)
  val Solve : form * IntInf.int * bool -> (IntInf.int * IntInf.int) list

  (* `IsFundamentalDiscriminant d` tests whether `d` is a fundamental quadratic discriminant. *)
  val IsFundamentalDiscriminant : IntInf.int -> bool

  (* `Conductor d` returns the positive conductor `f` with `d = d_0 * f^2`. *)
  val Conductor : IntInf.int -> IntInf.int

  (* `FundamentalDiscriminant n` returns the fundamental discriminant of `Q(sqrt n)`. *)
  val FundamentalDiscriminant : IntInf.int -> IntInf.int

  (* `PrincipalForm d` returns the reduced principal form of discriminant `d`. *)
  val PrincipalForm : IntInf.int -> form

  (* `IsEquivalent (q1, q2)` tests proper `SL_2(Z)` equivalence of `q1` and `q2`. *)
  val IsEquivalent : form * form -> bool

  (* `EquivalentTransform (q1, q2)` returns `SOME M` in `SL_2(Z)` sending `q1` to `q2`, or `NONE`. *)
  val EquivalentTransform : form * form -> sl2 option

  (* `ClassGroup d` computes the narrow form class group `Cl^+(d)` with generator forms. *)
  val ClassGroup : IntInf.int -> class_group_result

  (* `AmbiguousForms d` returns reduced representatives of the `2`-torsion subgroup `Cl^+(d)[2]`. *)
  val AmbiguousForms : IntInf.int -> form list

  (* `GenusCharacters q` returns the assigned Kronecker genus character values of primitive `q`. *)
  val GenusCharacters : form -> int list

  (* `RepresentPrime (q, p)` solves `q(x, y) = p` for prime `p`, or returns `NONE`. *)
  val RepresentPrime : form * IntInf.int -> (IntInf.int * IntInf.int) option

  (* `HilbertClassPolynomial d` computes ascending coefficients of `H_d(x)` (`d < 0`). *)
  val HilbertClassPolynomial : IntInf.int -> IntInf.int vector

  (* `WeberClassPolynomial d` computes ascending coefficients of `W_d(x)` (`d < 0`, `d == 1 mod 8`). *)
  val WeberClassPolynomial : IntInf.int -> IntInf.int vector
end
