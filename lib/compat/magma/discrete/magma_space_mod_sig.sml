(* Magma V2.30 typed compatibility facades for Vector Spaces (`H29`), Polar
   Spaces (`H30`), Modules over Rings (`H59`-`H60`), Chain Complexes (`H62`),
   and Multilinear Tensor Spaces (`H63`).

   Wraps `VecSpace`, `PolarSpace`, `ModRng`, `ChainComplex`, and `Multilinear`
   from `lib/math/linalg` with exact Magma V2.30 intrinsic names.

   Area: Mathematics

   Equivalents: Magma V2.30 `H29` (`Vector Spaces`), `H30` (`Polar Spaces`),
   `H59`-`H60` (`Modules`), `H62` (`Chain Complexes`), `H63` (`Multilinear
   Algebra`). *)

(* Magma V2.30 Vector Spaces compatibility facade (`H29`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H29` (`VectorSpace`, `KSpace`,
   `VectorSpaceWithBasis`, `Dimension`, `Degree`, `Basis`, `BasisMatrix`,
   `Coordinates`, `sub`, `meet`, `Complement`, `quo`, `DirectSum`, `Dual`,
   `Hom`, `InnerProduct`, `GramMatrix`, `OrthogonalComplement`,
   `OrthogonalizeGram`). *)
signature MAGMA_MOD_TUP_FLD =
sig
  (* Vector space handle (`'a VecSpace.t`, refined via `where type`). *)
  type 'a space

  (* Homomorphism space descriptor (`'a VecSpace.hom_space`). *)
  type 'a hom_space = 'a VecSpace.hom_space

  (* `VectorSpace (ctx, n)` constructs the full embedded row-vector space `K^n`. *)
  val VectorSpace : 'a RingCtx.field_ctx * int -> 'a space

  (* `KSpace (ctx, n)` constructs the full embedded row-vector space `K^n` (alias for `VectorSpace`). *)
  val KSpace : 'a RingCtx.field_ctx * int -> 'a space

  (* `AbstractVectorSpace (ctx, d)` constructs an abstract `d`-dimensional vector space over `ctx`. *)
  val AbstractVectorSpace : 'a RingCtx.field_ctx * int -> 'a space

  (* `ZeroSpace (ctx, n)` constructs the zero subspace of `K^n`. *)
  val ZeroSpace : 'a RingCtx.field_ctx * int -> 'a space

  (* `SubspaceFromGenerators (ctx, n, gens)` constructs the subspace of `K^n` spanned by `gens`. *)
  val SubspaceFromGenerators : 'a RingCtx.field_ctx * int * 'a vector list -> 'a space

  (* `VectorSpaceWithBasis (ctx, n, basisRows)` constructs a space retaining user basis `basisRows`. *)
  val VectorSpaceWithBasis : 'a RingCtx.field_ctx * int * 'a vector list -> 'a space

  (* `InnerProductSpace (ctx, gram)` creates `K^n` equipped with ambient bilinear form `gram`. *)
  val InnerProductSpace : 'a RingCtx.field_ctx * 'a MatCtx.mat -> 'a space

  (* `WithInnerProduct (v, gram)` attaches ambient bilinear form `gram` to `v`. *)
  val WithInnerProduct : 'a space * 'a MatCtx.mat -> 'a space

  (* `BaseField v` returns the underlying `RingCtx.field_ctx` of `v`. *)
  val BaseField : 'a space -> 'a RingCtx.field_ctx

  (* `Dimension v` returns `dim_K(v)`. *)
  val Dimension : 'a space -> int

  (* `Degree v` returns the ambient length `n` of `v`. *)
  val Degree : 'a space -> int

  (* `Basis v` returns the active basis vectors of `v`. *)
  val Basis : 'a space -> 'a vector vector

  (* `BasisMatrix v` returns the row-basis matrix of `v`. *)
  val BasisMatrix : 'a space -> 'a MatCtx.mat

  (* `EchelonForm v` returns the canonical RREF basis vectors of `v`. *)
  val EchelonForm : 'a space -> 'a vector vector

  (* `Zero v` returns the zero vector in `v`. *)
  val Zero : 'a space -> 'a vector

  (* `Equal (u, w)` tests exact equality of subspaces `u` and `w`. *)
  val Equal : 'a space * 'a space -> bool

  (* `IsSubspace (u, v)` returns `true` iff `u` is contained in `v`. *)
  val IsSubspace : 'a space * 'a space -> bool

  (* `Member (v, x)` tests whether `x` belongs to `v`. *)
  val Member : 'a space * 'a vector -> bool

  (* `Coordinates (v, x)` returns coordinates of `x` in `Basis v`. *)
  val Coordinates : 'a space * 'a vector -> 'a vector

  (* `CoordinatesOpt (v, x)` returns `SOME c` if `x` lies in `v`, else `NONE`. *)
  val CoordinatesOpt : 'a space * 'a vector -> 'a vector option

  (* `FromCoordinates (v, c)` reconstructs `sum c_i * b_i` from coordinates `c`. *)
  val FromCoordinates : 'a space * 'a vector -> 'a vector

  (* `Subspace (v, gens)` forms the subspace of `v` spanned by `gens`. *)
  val Subspace : 'a space * 'a vector list -> 'a space

  (* `Sum (u, w)` computes the subspace sum `u + w`. *)
  val Sum : 'a space * 'a space -> 'a space

  (* `Meet (u, w)` computes the exact subspace intersection `u cap w`. *)
  val Meet : 'a space * 'a space -> 'a space

  (* `Complement (v, u)` computes a complementary subspace of `u` inside `v`. *)
  val Complement : 'a space * 'a space -> 'a space

  (* `Quotient (v, u)` returns `v / u` with canonical projection and section lift. *)
  val Quotient : 'a space * 'a space -> {
    quot : 'a space,
    projection : ('a vector, 'a vector) MathMap.hom,
    lift : 'a vector -> 'a vector
  }

  (* `DirectSum (u, w)` forms the external direct sum `u (+) w`. *)
  val DirectSum : 'a space * 'a space -> {
    space : 'a space,
    inj1 : ('a vector, 'a vector) MathMap.hom,
    inj2 : ('a vector, 'a vector) MathMap.hom,
    proj1 : ('a vector, 'a vector) MathMap.hom,
    proj2 : ('a vector, 'a vector) MathMap.hom
  }

  (* `DirectSumList ctx vs` forms the external direct sum of `vs` over `ctx`. *)
  val DirectSumList : 'a RingCtx.field_ctx -> 'a space list -> {
    space : 'a space,
    embeddings : ('a vector, 'a vector) MathMap.hom list,
    projections : ('a vector, 'a vector) MathMap.hom list
  }

  (* `Dual v` constructs the dual space `V*` with evaluation and annihilator maps. *)
  val Dual : 'a space -> {
    dual : 'a space,
    eval : 'a vector * 'a vector -> 'a,
    annihilator : 'a space -> 'a space
  }

  (* `Hom (u, w)` constructs the homomorphism space `Hom_K(u, w)`. *)
  val Hom : 'a space * 'a space -> 'a hom_space

  (* `InnerProduct (v, x, y)` evaluates the inner product of `x` and `y` in `v`. *)
  val InnerProduct : 'a space * 'a vector * 'a vector -> 'a

  (* `GramMatrix v` returns the Gram matrix of `Basis v`. *)
  val GramMatrix : 'a space -> 'a MatCtx.mat

  (* `OrthogonalComplement (v, u)` computes `{x in v : <x, u> = 0}`. *)
  val OrthogonalComplement : 'a space * 'a space -> 'a space

  (* `OrthogonalizeGram v` computes an orthogonal basis of symmetric bilinear space `v`, or `NONE`. *)
  val OrthogonalizeGram : 'a space -> 'a vector vector option
end

(* Magma V2.30 Polar Spaces compatibility facade (`H30`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H30` (`SymplecticSpace`, `UnitarySpace`,
   `QuadraticSpace`, `Radical`, `IsNondegenerate`, `IsIsotropic`,
   `IsTotallyIsotropic`, `IsSingular`, `HyperbolicSplitting`, `WittIndex`,
   `TransformForm`, `IsIsometry`, `FormType`, `ArfInvariant`). *)
signature MAGMA_FLD_FORMS =
sig
  (* Polar space handle (`'a PolarSpace.t`, refined via `where type`). *)
  type 'a space

  (* Reflexive form classification (`PolarSpace.form_kind`). *)
  type form_kind = PolarSpace.form_kind

  (* Orthogonal form type (`PolarSpace.orth_type`). *)
  type orth_type = PolarSpace.orth_type

  (* Witt decomposition record (`'a PolarSpace.witt_decomp`). *)
  type 'a witt_decomp = 'a PolarSpace.witt_decomp

  (* `SymplecticSpace (ctx, mat)` constructs a symplectic polar space from alternating `mat`. *)
  val SymplecticSpace : 'a RingCtx.field_ctx * 'a MatCtx.mat -> 'a space

  (* `UnitarySpace (ctx, sigma, mat)` constructs a Hermitian space with involution `sigma`. *)
  val UnitarySpace : 'a RingCtx.field_ctx * ('a -> 'a) * 'a MatCtx.mat -> 'a space

  (* `QuadraticSpaceSym (ctx, mat)` constructs a symmetric bilinear orthogonal space. *)
  val QuadraticSpaceSym : 'a RingCtx.field_ctx * 'a MatCtx.mat -> 'a space

  (* `QuadraticSpace (ctx, mat)` constructs a quadratic polar space `Q(v) = v * mat * v^T`. *)
  val QuadraticSpace : 'a RingCtx.field_ctx * 'a MatCtx.mat -> 'a space

  (* `SymplecticSpaceFinite (ffCtx, mat)` constructs a symplectic space over finite field `ffCtx`. *)
  val SymplecticSpaceFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a space

  (* `UnitarySpaceFinite (ffCtx, mat)` constructs a Hermitian space over `F_{q^2}`. *)
  val UnitarySpaceFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a space

  (* `QuadraticSpaceSymFinite (ffCtx, mat)` constructs a symmetric orthogonal space over `ffCtx`. *)
  val QuadraticSpaceSymFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a space

  (* `QuadraticSpaceFinite (ffCtx, mat)` constructs a quadratic space over `ffCtx` (including char `2`). *)
  val QuadraticSpaceFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a space

  (* `QuadraticSpaceRat mat` constructs a rational orthogonal space over `Q`. *)
  val QuadraticSpaceRat : RatMat.t -> Rational.t space

  (* `Kind p` returns the `form_kind` of `p`. *)
  val Kind : 'a space -> form_kind

  (* `BaseField p` returns the underlying `RingCtx.field_ctx` of `p`. *)
  val BaseField : 'a space -> 'a RingCtx.field_ctx

  (* `Dimension p` returns the ambient dimension of `p`. *)
  val Dimension : 'a space -> int

  (* `GramMatrix p` returns the bilinear Gram matrix of `p`. *)
  val GramMatrix : 'a space -> 'a MatCtx.mat

  (* `QuadraticMatrix p` returns the upper-triangular quadratic matrix of `p`. *)
  val QuadraticMatrix : 'a space -> 'a MatCtx.mat

  (* `EvalBilinear (p, u, v)` evaluates `B(u, v)` on `p`. *)
  val EvalBilinear : 'a space * 'a vector * 'a vector -> 'a

  (* `EvalQuadratic (p, v)` evaluates `Q(v)` on `p`. *)
  val EvalQuadratic : 'a space * 'a vector -> 'a

  (* `BilinearRadical p` returns `Rad(B)` as a `VecSpace.t`. *)
  val BilinearRadical : 'a space -> 'a VecSpace.t

  (* `Radical p` returns `Rad(Q)` (or `Rad(B)` for bilinear forms) as a `VecSpace.t`. *)
  val Radical : 'a space -> 'a VecSpace.t

  (* `IsNondegenerate p` returns `true` iff `BilinearRadical p` has dimension `0`. *)
  val IsNondegenerate : 'a space -> bool

  (* `IsSingular p` returns `true` iff `Radical p` has positive dimension. *)
  val IsSingular : 'a space -> bool

  (* `IsIsotropicVector (p, v)` returns `true` iff `v` is nonzero and isotropic. *)
  val IsIsotropicVector : 'a space * 'a vector -> bool

  (* `IsSingularVector (p, v)` returns `true` iff `v` is nonzero and singular. *)
  val IsSingularVector : 'a space * 'a vector -> bool

  (* `IsIsotropic p` returns `true` iff `p` contains a nonzero isotropic vector. *)
  val IsIsotropic : 'a space -> bool

  (* `IsTotallyIsotropic (p, sub)` returns `true` iff `B` vanishes identically on `sub`. *)
  val IsTotallyIsotropic : 'a space * 'a VecSpace.t -> bool

  (* `IsTotallySingular (p, sub)` returns `true` iff `Q` vanishes identically on `sub`. *)
  val IsTotallySingular : 'a space * 'a VecSpace.t -> bool

  (* `OrthogonalComplement (p, sub)` computes the orthogonal complement of `sub` in `p`. *)
  val OrthogonalComplement : 'a space * 'a VecSpace.t -> 'a VecSpace.t

  (* `HyperbolicSplitting p` returns the orthogonal Witt decomposition of `p`. *)
  val HyperbolicSplitting : 'a space -> 'a witt_decomp

  (* `WittIndex p` returns the Witt index of `p`. *)
  val WittIndex : 'a space -> int

  (* `HyperbolicBasis p` returns the list of hyperbolic pairs `(e_i, f_i)` of `p`. *)
  val HyperbolicBasis : 'a space -> ('a vector * 'a vector) list

  (* `MaximalTotallyIsotropic p` returns a maximal totally isotropic/singular subspace of `p`. *)
  val MaximalTotallyIsotropic : 'a space -> 'a VecSpace.t

  (* `ArfInvariant p` returns `SOME 0` or `SOME 1` for nonsingular even char-2 finite quadratic spaces, else `NONE`. *)
  val ArfInvariant : 'a space -> int option

  (* `FormType p` returns `Plus`, `Minus`, or `Zero` for orthogonal spaces with anisotropic core dim `<= 2`. *)
  val FormType : 'a space -> orth_type

  (* `TransformForm p` computes the change-of-basis matrix into Magma's standard anti-diagonal form. *)
  val TransformForm : 'a space -> {
    transform : 'a MatCtx.mat,
    standardForm : 'a MatCtx.mat,
    formTypeOpt : orth_type option
  }

  (* `IsIsometry (p, mat)` checks whether invertible `mat` preserves the form of `p`. *)
  val IsIsometry : 'a space * 'a MatCtx.mat -> bool

  (* `IsIsometryBetween (p1, p2, mat)` checks whether `mat` is an isometry from `p1` to `p2`. *)
  val IsIsometryBetween : 'a space * 'a space * 'a MatCtx.mat -> bool
end

(* Magma V2.30 Modules over Rings compatibility facade (`H59`-`H60`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H59`-`H60` (`RModule`, `RSpace`, `sub`, `quo`,
   `meet`, `Invariants`, `ElementaryDivisors`, `TorsionSubmodule`, `IsFree`,
   `Rank`, `Hom`, `Kernel`, `Image`, `DirectSum`). *)
signature MAGMA_MOD_RNG =
sig
  (* Finitely generated `R`-module over a Euclidean domain (`'a ModRng.t`, refined via `where type`). *)
  type 'a module

  (* Module homomorphism (`'a ModRng.mod_hom`, refined via `where type`). *)
  type 'a mod_hom

  (* Homomorphism module `Hom_R(M_1, M_2)` (`'a ModRng.hom_module`). *)
  type 'a hom_module = 'a ModRng.hom_module

  (* Free module over a general ring (`'a ModRng.ring_mod`, refined via `where type`). *)
  type 'a ring_mod

  (* `RModule (ctx, n)` constructs the free module `R^n` over Euclidean domain `ctx`. *)
  val RModule : 'a RingCtx.euclidean_ctx * int -> 'a module

  (* `RSpace (ctx, n)` constructs the free module `R^n` over Euclidean domain `ctx` (alias for `RModule`). *)
  val RSpace : 'a RingCtx.euclidean_ctx * int -> 'a module

  (* `FreeZModule n` constructs the free `Z`-module `Z^n`. *)
  val FreeZModule : int -> IntInf.int module

  (* `SubmoduleFromGenerators (ctx, n, gens)` builds the submodule of `R^n` generated by `gens`. *)
  val SubmoduleFromGenerators : 'a RingCtx.euclidean_ctx * int * 'a vector list -> 'a module

  (* `FromIntMatrix m` constructs the `Z`-submodule generated by rows of `m`. *)
  val FromIntMatrix : IntMat.t -> IntInf.int module

  (* `QuotientFromRelations (ctx, n, rels)` builds `R^n / <rels>`. *)
  val QuotientFromRelations : 'a RingCtx.euclidean_ctx * int * 'a vector list -> 'a module

  (* `FromIntRelations (n, relMat)` builds `Z^n / rowSpan(relMat)`. *)
  val FromIntRelations : int * IntMat.t -> IntInf.int module

  (* `BaseRing m` returns the underlying `RingCtx.euclidean_ctx` of `m`. *)
  val BaseRing : 'a module -> 'a RingCtx.euclidean_ctx

  (* `Degree m` returns the ambient rank `n` of `m`. *)
  val Degree : 'a module -> int

  (* `GeneratorMatrix m` returns the canonical row-HNF generator matrix of `m`. *)
  val GeneratorMatrix : 'a module -> 'a MatCtx.mat

  (* `RelationMatrix m` returns the canonical row-HNF relation matrix of `m`. *)
  val RelationMatrix : 'a module -> 'a MatCtx.mat

  (* `Invariants m` returns the ascending non-unit invariant factors of `m`. *)
  val Invariants : 'a module -> 'a list

  (* `ElementaryDivisors factorFn m` factors invariant factors into primary powers `(p, e)`. *)
  val ElementaryDivisors : ('a -> ('a * int) list) -> 'a module -> ('a * int) list

  (* `ElementaryDivisorsZ m` returns the prime-power elementary divisors of `Z`-module `m`. *)
  val ElementaryDivisorsZ : IntInf.int module -> (IntInf.int * int) list

  (* `Rank m` returns the torsion-free rank of `m`. *)
  val Rank : 'a module -> int

  (* `IsFree m` returns `true` iff `m` is torsion-free. *)
  val IsFree : 'a module -> bool

  (* `IsZero m` returns `true` iff `m` is the zero module. *)
  val IsZero : 'a module -> bool

  (* `ToAbelianGroup m` converts a `Z`-module to its canonical `AbelianGroup.t`. *)
  val ToAbelianGroup : IntInf.int module -> AbelianGroup.t

  (* `Equal (m1, m2)` tests exact equality of modules `m1` and `m2`. *)
  val Equal : 'a module * 'a module -> bool

  (* `Zero m` returns the zero element of `m`. *)
  val Zero : 'a module -> 'a vector

  (* `Reduce (m, v)` reduces `v` modulo the relation lattice of `m`. *)
  val Reduce : 'a module * 'a vector -> 'a vector

  (* `EqualElem (m, u, v)` tests coset equality in `m`. *)
  val EqualElem : 'a module * 'a vector * 'a vector -> bool

  (* `Member (m, v)` tests whether `v` lies in `m`. *)
  val Member : 'a module * 'a vector -> bool

  (* `Coordinates (m, v)` returns Smith-basis coordinates of `v` in `m`. *)
  val Coordinates : 'a module * 'a vector -> 'a vector

  (* `CoordinatesOpt (m, v)` returns `SOME c` if `v` lies in `m`, else `NONE`. *)
  val CoordinatesOpt : 'a module * 'a vector -> 'a vector option

  (* `ModuleContext m` exposes `m` as a `RingCtx.module_ctx`. *)
  val ModuleContext : 'a module -> ('a, 'a vector) RingCtx.module_ctx

  (* `Submodule (m, gens)` constructs the submodule of `m` generated by `gens`. *)
  val Submodule : 'a module * 'a vector list -> 'a module

  (* `IsSubmodule (sub, m)` returns `true` iff `sub <= m`. *)
  val IsSubmodule : 'a module * 'a module -> bool

  (* `TorsionSubmodule m` returns the torsion submodule `T(m) <= m`. *)
  val TorsionSubmodule : 'a module -> 'a module

  (* `Sum (m1, m2)` computes `m1 + m2`. *)
  val Sum : 'a module * 'a module -> 'a module

  (* `Meet (m1, m2)` computes `m1 cap m2`. *)
  val Meet : 'a module * 'a module -> 'a module

  (* `Quotient (m, sub)` constructs `m / sub` and its canonical projection. *)
  val Quotient : 'a module * 'a module -> {quot : 'a module, projection : 'a mod_hom}

  (* `DirectSum (m1, m2)` forms the external direct sum `m1 (+) m2`. *)
  val DirectSum : 'a module * 'a module -> {
    module : 'a module,
    inj1 : 'a mod_hom,
    inj2 : 'a mod_hom,
    proj1 : 'a mod_hom,
    proj2 : 'a mod_hom
  }

  (* `HomFromImages (src, dst, genImages)` builds an `R`-module homomorphism from generator images. *)
  val HomFromImages : 'a module * 'a module * 'a vector list -> 'a mod_hom

  (* `HomFromMatrix (src, dst, mat)` builds an `R`-module homomorphism acting by right multiplication. *)
  val HomFromMatrix : 'a module * 'a module * 'a MatCtx.mat -> 'a mod_hom

  (* `ApplyHom (h, v)` applies homomorphism `h` to `v`. *)
  val ApplyHom : 'a mod_hom * 'a vector -> 'a vector

  (* `ComposeHom (h1, h2)` forms the diagrammatic composite `v |-> h2 (h1 v)`. *)
  val ComposeHom : 'a mod_hom * 'a mod_hom -> 'a mod_hom

  (* `ToMathHom h` lifts `mod_hom` `h` to a `MathMap.hom`. *)
  val ToMathHom : 'a mod_hom -> ('a vector, 'a vector) MathMap.hom

  (* `Kernel h` computes `ker(h)`. *)
  val Kernel : 'a mod_hom -> 'a module

  (* `Image h` computes `im(h)`. *)
  val Image : 'a mod_hom -> 'a module

  (* `Hom (m1, m2)` computes `Hom_R(m1, m2)`. *)
  val Hom : 'a module * 'a module -> 'a hom_module

  (* `FreeRingModule (ctx, n)` constructs free module `R^n` over general ring `ctx`. *)
  val FreeRingModule : 'a RingCtx.ring_ctx * int -> 'a ring_mod

  (* `RingModuleRank m` returns the rank of free ring module `m`. *)
  val RingModuleRank : 'a ring_mod -> int

  (* `RingModuleContext m` exposes `m` as a `RingCtx.module_ctx`. *)
  val RingModuleContext : 'a ring_mod -> ('a, 'a vector) RingCtx.module_ctx

  (* `RingModuleDirectSum (m1, m2)` returns the direct sum of free ring modules `m1` and `m2`. *)
  val RingModuleDirectSum : 'a ring_mod * 'a ring_mod -> 'a ring_mod

  (* `RingModuleHom (src, dst, mat)` builds a `MathMap.hom` `v |-> v * mat` between free ring modules. *)
  val RingModuleHom : 'a ring_mod * 'a ring_mod * 'a MatCtx.mat -> ('a vector, 'a vector) MathMap.hom
end

(* Magma V2.30 Chain Complexes compatibility facade (`H62`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H62` (`Complex`, `BoundaryMap`, `Homology`,
   `BettiNumber`, `IsExact`, `ChainMap`, `InducedMapOnHomology`, `Shift`,
   `DirectSum`, `MappingCone`). *)
signature MAGMA_MOD_CPX =
sig
  (* Bounded chain complex over `Z` (`ChainComplex.z_complex`, refined via `where type`). *)
  type z_complex

  (* Bounded chain complex over a field (`'a ChainComplex.field_complex`, refined via `where type`). *)
  type 'a field_complex

  (* Chain map over `Z` (`ChainComplex.z_chain_map`, refined via `where type`). *)
  type z_chain_map

  (* Chain map over a field (`'a ChainComplex.field_chain_map`, refined via `where type`). *)
  type 'a field_chain_map

  (* ---- Complexes over `Z` ---- *)

  (* `VerifyBoundaryZ spec` checks dimensions and `d_{k+1} * d_k = 0` over `Z`. *)
  val VerifyBoundaryZ : {low : int, ranks : int list, diffs : IntMat.t list} -> bool

  (* `ComplexZ spec` builds a validated bounded chain complex over `Z`. *)
  val ComplexZ : {low : int, ranks : int list, diffs : IntMat.t list} -> z_complex

  (* `ComplexSparseZ spec` builds a validated `Z`-chain complex from sparse CSR differentials. *)
  val ComplexSparseZ : {low : int, ranks : int list, diffs : IntInf.int SparseExactCore.csr list} -> z_complex

  (* `DegreesZ c` returns `(low, high)` degree bounds of `c`. *)
  val DegreesZ : z_complex -> int * int

  (* `TermRankZ (c, k)` returns `rank(C_k)`. *)
  val TermRankZ : z_complex * int -> int

  (* `BoundaryMapZ (c, k)` returns differential `d_k : C_k -> C_{k-1}`. *)
  val BoundaryMapZ : z_complex * int -> IntMat.t

  (* `HomologyZ (c, k)` computes `H_k(c; Z)` as an `AbelianGroup.t`. *)
  val HomologyZ : z_complex * int -> AbelianGroup.t

  (* `BettiNumberZ (c, k)` returns the `k`-th Betti number of `c`. *)
  val BettiNumberZ : z_complex * int -> int

  (* `EulerCharacteristicZ c` returns `sum_k (-1)^k * rank(C_k)`. *)
  val EulerCharacteristicZ : z_complex -> int

  (* `IsExactZ c` tests whether `H_k(c; Z) = 0` in all degrees `k`. *)
  val IsExactZ : z_complex -> bool

  (* `VerifyChainMapZ (src, dst, maps)` verifies commutativity of candidate `Z`-chain map `maps`. *)
  val VerifyChainMapZ : z_complex * z_complex * (int * IntMat.t) list -> bool

  (* `ChainMapZ (src, dst, maps)` builds a validated `Z`-chain map. *)
  val ChainMapZ : z_complex * z_complex * (int * IntMat.t) list -> z_chain_map

  (* `MapAtZ (f, k)` returns the degree-`k` component of `Z`-chain map `f`. *)
  val MapAtZ : z_chain_map * int -> IntMat.t

  (* `InducedMapOnHomologyZ (f, k)` computes `H_k(f) : H_k(A; Z) -> H_k(B; Z)`. *)
  val InducedMapOnHomologyZ : z_chain_map * int -> (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom

  (* `ShiftZ (c, s)` returns the shifted `Z`-complex `c[s]`. *)
  val ShiftZ : z_complex * int -> z_complex

  (* `DirectSumZ (c1, c2)` forms the degreewise direct sum `c1 (+) c2`. *)
  val DirectSumZ : z_complex * z_complex -> z_complex

  (* `MappingConeZ f` builds the mapping cone complex `Cone(f)`. *)
  val MappingConeZ : z_chain_map -> z_complex

  (* ---- Complexes over fields ---- *)

  (* `VerifyBoundary ctx spec` checks dimensions and `d_{k+1} * d_k = 0` over field `ctx`. *)
  val VerifyBoundary : 'a RingCtx.field_ctx -> {low : int, ranks : int list, diffs : 'a MatCtx.mat list} -> bool

  (* `Complex ctx spec` builds a validated bounded chain complex over field `ctx`. *)
  val Complex : 'a RingCtx.field_ctx -> {low : int, ranks : int list, diffs : 'a MatCtx.mat list} -> 'a field_complex

  (* `BaseField c` returns the underlying `RingCtx.field_ctx` of `c`. *)
  val BaseField : 'a field_complex -> 'a RingCtx.field_ctx

  (* `Degrees c` returns `(low, high)` degree bounds of `c`. *)
  val Degrees : 'a field_complex -> int * int

  (* `TermRank (c, k)` returns `dim_K(C_k)`. *)
  val TermRank : 'a field_complex * int -> int

  (* `BoundaryMap (c, k)` returns differential `d_k : C_k -> C_{k-1}`. *)
  val BoundaryMap : 'a field_complex * int -> 'a MatCtx.mat

  (* `Homology (c, k)` computes `H_k(c; K)` with cycles, boundaries, projection, and lift. *)
  val Homology : 'a field_complex * int -> {
    homology : 'a VecSpace.t,
    cycles : 'a VecSpace.t,
    boundaries : 'a VecSpace.t,
    projection : ('a vector, 'a vector) MathMap.hom,
    lift : 'a vector -> 'a vector
  }

  (* `BettiNumber (c, k)` returns `dim_K H_k(c; K)`. *)
  val BettiNumber : 'a field_complex * int -> int

  (* `EulerCharacteristic c` returns `sum_k (-1)^k * dim_K(C_k)`. *)
  val EulerCharacteristic : 'a field_complex -> int

  (* `IsExact c` returns `true` iff `H_k(c; K) = 0` for every degree `k`. *)
  val IsExact : 'a field_complex -> bool

  (* `VerifyChainMap (src, dst, maps)` checks commutativity of candidate field chain map `maps`. *)
  val VerifyChainMap : 'a field_complex * 'a field_complex * (int * 'a MatCtx.mat) list -> bool

  (* `ChainMap (src, dst, maps)` builds a validated field chain map. *)
  val ChainMap : 'a field_complex * 'a field_complex * (int * 'a MatCtx.mat) list -> 'a field_chain_map

  (* `MapAt (f, k)` returns the degree-`k` component of chain map `f`. *)
  val MapAt : 'a field_chain_map * int -> 'a MatCtx.mat

  (* `InducedMapOnHomology (f, k)` computes `H_k(f)` as a matrix and `MathMap.hom`. *)
  val InducedMapOnHomology : 'a field_chain_map * int -> {
    matrix : 'a MatCtx.mat,
    hom : ('a vector, 'a vector) MathMap.hom
  }

  (* `Shift (c, s)` returns the shifted field complex `c[s]`. *)
  val Shift : 'a field_complex * int -> 'a field_complex

  (* `DirectSum (c1, c2)` forms the degreewise direct sum `c1 (+) c2`. *)
  val DirectSum : 'a field_complex * 'a field_complex -> 'a field_complex

  (* `MappingCone f` builds the mapping cone complex `Cone(f)`. *)
  val MappingCone : 'a field_chain_map -> 'a field_complex
end

(* Magma V2.30 Multilinear Algebra and Tensor Spaces compatibility facade (`H63`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H63` (`Tensor`, `Valence`, `Frame`,
   `SystemOfForms`, `Slice`, `Radical`, `IsNondegenerate`, `IsAlternating`,
   `IsSymmetric`, `DerivationAlgebra`, `Centroid`, `LeftNucleus`,
   `MidNucleus`, `RightNucleus`, `AdjointAlgebra`, `Homotopism`, `Isotopism`,
   `DirectSum`, `OrthogonalDecomposition`, `CentralDecomposition`). *)
signature MAGMA_TEN_SPC =
sig
  (* Multilinear tensor handle (`'a Multilinear.tensor`, refined via `where type`). *)
  type 'a tensor

  (* Operator algebra basis (`'a Multilinear.op_algebra`). *)
  type 'a op_algebra = 'a Multilinear.op_algebra

  (* Pair operator algebra for nuclei (`'a Multilinear.pair_algebra`). *)
  type 'a pair_algebra = 'a Multilinear.pair_algebra

  (* Adjoint algebra descriptor (`'a Multilinear.adjoint_algebra`). *)
  type 'a adjoint_algebra = 'a Multilinear.adjoint_algebra

  (* Central direct-sum decomposition (`'a Multilinear.decomp_result`). *)
  type 'a decomp_result = 'a Multilinear.decomp_result

  (* Orthogonal domain decomposition (`'a Multilinear.orth_decomp_result`). *)
  type 'a orth_decomp_result = 'a Multilinear.orth_decomp_result

  (* `Tensor (ctx, spec)` builds a multilinear map from structure constants `spec`. *)
  val Tensor : 'a RingCtx.field_ctx * {domains : int list, codomain : int, coeffs : 'a vector} -> 'a tensor

  (* `TensorFromTabulate (ctx, domains, codomain, f)` builds a tensor by tabulating basis products. *)
  val TensorFromTabulate : 'a RingCtx.field_ctx * int list * int * (int list -> 'a vector) -> 'a tensor

  (* `TensorFromForms (ctx, forms)` builds a valence-3 bilinear map from a system of forms. *)
  val TensorFromForms : 'a RingCtx.field_ctx * 'a MatCtx.mat list -> 'a tensor

  (* `TensorFromAlgebra (ctx, dim, mulBasis)` builds an algebra multiplication tensor `A x A -> A`. *)
  val TensorFromAlgebra : 'a RingCtx.field_ctx * int * (int * int -> 'a vector) -> 'a tensor

  (* `BaseField t` returns the underlying `RingCtx.field_ctx` of `t`. *)
  val BaseField : 'a tensor -> 'a RingCtx.field_ctx

  (* `Valence t` returns `1 + number of domain slots`. *)
  val Valence : 'a tensor -> int

  (* `CodomainDimension t` returns `dim(V_0)`. *)
  val CodomainDimension : 'a tensor -> int

  (* `DomainDimensions t` returns `#[dim(V_1), ..., dim(V_v)]`. *)
  val DomainDimensions : 'a tensor -> int vector

  (* `Frame t` returns the frame spaces `#[V_0, V_1, ..., V_v]`. *)
  val Frame : 'a tensor -> 'a VecSpace.t vector

  (* `StructureConstants t` returns the flat structure-constant vector of `t`. *)
  val StructureConstants : 'a tensor -> 'a vector

  (* `Equal (s, t)` tests exact equality of tensors `s` and `t`. *)
  val Equal : 'a tensor * 'a tensor -> bool

  (* `Eval (t, vecs)` evaluates `t(u_1, ..., u_v)` in `V_0`. *)
  val Eval : 'a tensor * 'a vector list -> 'a vector

  (* `SystemOfForms t` extracts the matrix system of a valence-3 bilinear map. *)
  val SystemOfForms : 'a tensor -> 'a MatCtx.mat list

  (* `Slice (t, slot, idx)` fixes `slot` at basis index `idx`. *)
  val Slice : 'a tensor * int * int -> 'a tensor

  (* `Contraction (t, slot, vec)` contracts `slot` with `vec`. *)
  val Contraction : 'a tensor * int * 'a vector -> 'a tensor

  (* `DirectSum ts` forms the orthogonal direct sum of tensors `ts`. *)
  val DirectSum : 'a tensor list -> 'a tensor

  (* `ApplyIsotopism (t, mats)` applies isotopism `mats` to `t`. *)
  val ApplyIsotopism : 'a tensor * 'a MatCtx.mat vector -> 'a tensor

  (* `Radical (t, slot)` returns the radical subspace `Rad_slot(t)`. *)
  val Radical : 'a tensor * int -> 'a VecSpace.t

  (* `Radicals t` returns all domain-slot radical subspaces of `t`. *)
  val Radicals : 'a tensor -> 'a VecSpace.t list

  (* `Image t` returns the codomain span `im(t) <= V_0`. *)
  val Image : 'a tensor -> 'a VecSpace.t

  (* `IsNondegenerate t` returns `true` iff every domain slot radical is trivial. *)
  val IsNondegenerate : 'a tensor -> bool

  (* `IsAlternating t` returns `true` iff `t` is alternating on equal-dimension domain slots. *)
  val IsAlternating : 'a tensor -> bool

  (* `IsSymmetric t` returns `true` iff `t` is symmetric on equal-dimension domain slots. *)
  val IsSymmetric : 'a tensor -> bool

  (* `DerivationAlgebra t` computes the tuple derivation algebra of `t`. *)
  val DerivationAlgebra : 'a tensor -> 'a op_algebra

  (* `AlgebraDerivations t` computes classical algebra derivations `D` of `t`. *)
  val AlgebraDerivations : 'a tensor -> 'a MatCtx.mat list

  (* `Centroid t` computes the centroid algebra `Cent(t)`. *)
  val Centroid : 'a tensor -> 'a op_algebra

  (* `LeftNucleus t` computes the left nucleus of valence-3 `t`. *)
  val LeftNucleus : 'a tensor -> 'a pair_algebra

  (* `MidNucleus t` computes the middle nucleus of valence-3 `t`. *)
  val MidNucleus : 'a tensor -> 'a pair_algebra

  (* `RightNucleus t` computes the right nucleus of valence-3 `t`. *)
  val RightNucleus : 'a tensor -> 'a pair_algebra

  (* `AdjointAlgebra t` computes the adjoint (star-)algebra `Adj(t)` of valence-3 `t`. *)
  val AdjointAlgebra : 'a tensor -> 'a adjoint_algebra

  (* `IsHomotopism (s, t, hs)` tests whether `hs` is a homotopism from `s` to `t`. *)
  val IsHomotopism : 'a tensor * 'a tensor * 'a MatCtx.mat vector -> bool

  (* `IsIsotopism (s, t, hs)` tests whether `hs` is an invertible isotopism from `s` to `t`. *)
  val IsIsotopism : 'a tensor * 'a tensor * 'a MatCtx.mat vector -> bool

  (* `CentralDecomposition factorPoly t` decomposes `t` via primitive central idempotents. *)
  val CentralDecomposition : ('a PolyCtx.poly -> ('a PolyCtx.poly * int) list) -> 'a tensor -> 'a decomp_result

  (* `CentralDecompositionRat t` computes the central decomposition of rational tensor `t`. *)
  val CentralDecompositionRat : Rational.t tensor -> Rational.t decomp_result

  (* `CentralDecompositionFinite ffCtx t` computes the central decomposition of `t` over `ffCtx`. *)
  val CentralDecompositionFinite : 'a RingCtx.finite_field_ctx -> 'a tensor -> 'a decomp_result

  (* `OrthogonalDecomposition factorPoly t` splits valence-3 `t` orthogonally across domains. *)
  val OrthogonalDecomposition : ('a PolyCtx.poly -> ('a PolyCtx.poly * int) list) -> 'a tensor -> 'a orth_decomp_result

  (* `OrthogonalDecompositionRat t` computes the orthogonal domain decomposition over `Q`. *)
  val OrthogonalDecompositionRat : Rational.t tensor -> Rational.t orth_decomp_result

  (* `OrthogonalDecompositionFinite ffCtx t` computes the orthogonal decomposition over `ffCtx`. *)
  val OrthogonalDecompositionFinite : 'a RingCtx.finite_field_ctx -> 'a tensor -> 'a orth_decomp_result
end
