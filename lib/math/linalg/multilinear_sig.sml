(* Brooksbank-Wilson multilinear maps and tensor spaces `V_1 x ... x V_v -> V_0`
   over arbitrary exact fields `'a RingCtx.field_ctx` (Magma V2.30 Chapter `H63`).

   Provides structure-constant tensors, evaluation, slices, systems of bilinear
   forms, contractions, per-slot radicals, nondegeneracy/alternating/symmetric
   predicates, exact linear-system operator algebras (derivations, centroid,
   left/mid/right nuclei, adjoint star-algebra), homotopism and isotopism
   verification, direct sums, and orthogonal/central decompositions via
   primitive orthogonal centroid idempotents.

   Area: Mathematics

   Equivalents: Magma V2.30 `H63` (`Tensor`, `Valence`, `Frame`,
   `SystemOfForms`, `Slice`, `Radical`, `IsNondegenerate`, `IsAlternating`,
   `IsSymmetric`, `DerivationAlgebra`, `Centroid`, `Nucleus`, `LeftNucleus`,
   `MidNucleus`, `RightNucleus`, `AdjointAlgebra`, `Homotopism`, `Isotopism`,
   `DirectSum`, `OrthogonalDecomposition`, `CentralDecomposition`). *)
signature MULTILINEAR =
sig
  (* ---- Types ---- *)

  (* Multilinear map `t : V_1 x ... x V_v -> V_0` over `'a RingCtx.field_ctx` (valence `v + 1`). *)
  type 'a tensor

  (* Basis of tuple operators `(M_0, M_1, ..., M_v)` acting on slots `0..v` (index `0` = codomain `V_0`). *)
  type 'a op_algebra = {
    dim : int,                             (* Vector-space dimension of the operator algebra. *)
    basis : 'a MatCtx.mat vector list      (* Basis tuples `#[M_0, M_1, ..., M_v]` acting on the right on each slot. *)
  }

  (* Basis of pair operators `(X, Y)` for nuclei of a valence-3 bilinear map `U x V -> W`. *)
  type 'a pair_algebra = {
    dim : int,                                       (* Vector-space dimension of the nucleus. *)
    basis : ('a MatCtx.mat * 'a MatCtx.mat) list     (* Basis pairs `(X, Y)` of endomorphisms. *)
  }

  (* Adjoint algebra `Adj(t) = {(X, Y) : t(u*X, v) = t(u, v*Y)}` of a bilinear map `U x V -> W`. *)
  type 'a adjoint_algebra = {
    dim : int,                                   (* Vector-space dimension of `Adj(t)`. *)
    basis : ('a MatCtx.mat * 'a MatCtx.mat) list, (* Basis pairs `(X, Y)` in `End(U) x End(V)^op`. *)
    mul : ('a MatCtx.mat * 'a MatCtx.mat) * ('a MatCtx.mat * 'a MatCtx.mat) -> 'a MatCtx.mat * 'a MatCtx.mat, (* Algebra product `(X, Y) * (X', Y') = (X*X', Y'*Y)`. *)
    isStarAlgebra : bool,                        (* `true` iff `t` is symmetric or alternating on `U = V`, inducing `(X, Y)* = (Y, X)`. *)
    involutionOpt : (('a MatCtx.mat * 'a MatCtx.mat) -> 'a MatCtx.mat * 'a MatCtx.mat) option (* Canonical star involution when `isStarAlgebra = true`. *)
  }

  (* Orthogonal direct-sum decomposition of a tensor via primitive orthogonal central idempotents. *)
  type 'a decomp_result = {
    summands : 'a tensor list,                   (* Indecomposable orthogonal summand tensors `t_1, ..., t_m`. *)
    idempotents : 'a MatCtx.mat vector list,     (* Primitive orthogonal central idempotents `e_1, ..., e_m` in `Z(Cent(t))`. *)
    isotopism : 'a MatCtx.mat vector             (* Block change-of-basis matrices `#[P_0, ..., P_v]` from `directSum summands` to `t`. *)
  }

  (* Orthogonal domain decomposition `V_1 = (+) U_i, V_2 = (+) W_i` with shared codomain via `Z(Adj(t))`. *)
  type 'a orth_decomp_result = {
    blocks : 'a tensor list,                     (* Restricted bilinear blocks `U_i x W_i -> V_0` with cross terms zero. *)
    subspaces : ('a VecSpace.t * 'a VecSpace.t) list, (* Orthogonal pairs `(U_i, W_i)` partitioning `V_1` and `V_2`. *)
    idempotents : ('a MatCtx.mat * 'a MatCtx.mat) list (* Primitive orthogonal idempotents in `Z(Adj(t))` (self-adjoint when reflexive). *)
  }

  (* ---- Construction and inspection ---- *)

  (* `fromStructureConstants (ctx, {domains, codomain, coeffs})` builds `V_1 x ... x V_v -> V_0` from row-major `coeffs`.

     `coeffs` has length `(prod domains) * codomain` ordered by `(i_1, ..., i_v, k)` where `k` indexes `V_0`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget` on invalid dimensions or length.

     Equivalents: Magma V2.30 `Tensor`. *)
  val fromStructureConstants :
      'a RingCtx.field_ctx * {domains : int list, codomain : int, coeffs : 'a vector} -> 'a tensor

  (* `fromTabulate (ctx, domains, codomain, f)` constructs a tensor with `t(e_{i_1}, ..., e_{i_v}) = f [i_1, ..., i_v]`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget` on invalid dimensions. *)
  val fromTabulate : 'a RingCtx.field_ctx * int list * int * (int list -> 'a vector) -> 'a tensor

  (* `fromBilinearForms (ctx, forms)` builds a valence-3 tensor `V_1 x V_2 -> K^(length forms)` with `t(u, w)_k = u * F_k * w^T`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `forms` is empty or shapes differ.

     Equivalents: Magma V2.30 `Tensor` from sequence of forms. *)
  val fromBilinearForms : 'a RingCtx.field_ctx * 'a MatCtx.mat list -> 'a tensor

  (* `fromAlgebraTable (ctx, dim, mulBasis)` builds the valence-3 multiplication tensor `A x A -> A` from basis products.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `dim < 0` or product length differs from `dim`. *)
  val fromAlgebraTable : 'a RingCtx.field_ctx * int * (int * int -> 'a vector) -> 'a tensor

  (* `field t` returns the underlying `RingCtx.field_ctx` of `t`. *)
  val field : 'a tensor -> 'a RingCtx.field_ctx

  (* `valence t` returns `1 + number of domain slots` (`3` for a bilinear map `V_1 x V_2 -> V_0`).

     Equivalents: Magma V2.30 `Valence`. *)
  val valence : 'a tensor -> int

  (* `codomainDim t` returns `dim(V_0)`. *)
  val codomainDim : 'a tensor -> int

  (* `domainDims t` returns `#[dim(V_1), ..., dim(V_v)]`. *)
  val domainDims : 'a tensor -> int vector

  (* `frame t` returns the vector spaces `#[V_0, V_1, ..., V_v]` indexed by slot (`0` = codomain, `1..v` = domains).

     Equivalents: Magma V2.30 `Frame`. *)
  val frame : 'a tensor -> 'a VecSpace.t vector

  (* `structureConstants t` returns the flat row-major structure-constant vector of `t`. *)
  val structureConstants : 'a tensor -> 'a vector

  (* `equal (s, t)` returns `true` iff `s` and `t` have the same frame and equal structure constants. *)
  val equal : 'a tensor * 'a tensor -> bool

  (* ---- Evaluation, slices, systems of forms, contractions, and direct sums ---- *)

  (* `eval (t, vecs)` evaluates `t(u_1, ..., u_v)` in `V_0` for `vecs = [u_1, ..., u_v]`.

     Raises: `MathError.Error` with `DimensionMismatch` if arity or any vector length does not match `t`. *)
  val eval : 'a tensor * 'a vector list -> 'a vector

  (* `systemOfForms t` extracts the `codomainDim t` matrices `[F_0, ..., F_{d_0 - 1}]` of a valence-3 bilinear map.

     Raises: `MathError.Error` with `Domain` if `valence t <> 3`.

     Equivalents: Magma V2.30 `SystemOfForms`. *)
  val systemOfForms : 'a tensor -> 'a MatCtx.mat list

  (* `slice (t, slot, idx)` fixes slot `slot` (`0` for codomain coordinate, `1..v` for domain basis index `idx`).

     Raises: `MathError.Error` with `Domain` if `slot` or `idx` is out of range (or if removing the sole domain slot).

     Equivalents: Magma V2.30 `Slice`. *)
  val slice : 'a tensor * int * int -> 'a tensor

  (* `contraction (t, slot, vec)` contracts domain slot `slot` (`1..v`) with `vec`, or codomain slot `0` with covector `vec`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` on invalid slot or vector length. *)
  val contraction : 'a tensor * int * 'a vector -> 'a tensor

  (* `directSum ts` builds the orthogonal direct sum `t_1 (+) ... (+) t_m` of tensors with equal valence.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `RingMismatch` if `ts` is empty or incompatible.

     Equivalents: Magma V2.30 `DirectSum`. *)
  val directSum : 'a tensor list -> 'a tensor

  (* `applyIsotopism (t, mats)` returns the transformed tensor `s(u_1, ..., u_v) = t(u_1*H_1, ..., u_v*H_v) * H_0^-1`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Singular` if `H_0` is singular or shapes fail. *)
  val applyIsotopism : 'a tensor * 'a MatCtx.mat vector -> 'a tensor

  (* ---- Radicals and symmetry predicates ---- *)

  (* `radical (t, slot)` returns the radical subspace `Rad_slot(t) <= V_slot` for domain slot `slot` (`1..v`).

     Raises: `MathError.Error` with `Domain` if `slot < 1` or `slot >= valence t`.

     Equivalents: Magma V2.30 `Radical`. *)
  val radical : 'a tensor * int -> 'a VecSpace.t

  (* `radicals t` returns `[Rad_1(t), ..., Rad_v(t)]` across all domain slots.

     Equivalents: Magma V2.30 `Radical`. *)
  val radicals : 'a tensor -> 'a VecSpace.t list

  (* `image t` returns the codomain span `im(t) <= V_0`. *)
  val image : 'a tensor -> 'a VecSpace.t

  (* `isNondegenerate t` returns `true` iff every domain slot radical `Rad_a(t)` has dimension `0`.

     Equivalents: Magma V2.30 `IsNondegenerate`. *)
  val isNondegenerate : 'a tensor -> bool

  (* `isAlternating t` returns `true` iff all domain slots have equal dimension and `t` vanishes on repeated inputs and negates on swaps.

     Equivalents: Magma V2.30 `IsAlternating`. *)
  val isAlternating : 'a tensor -> bool

  (* `isSymmetric t` returns `true` iff all domain slots have equal dimension and `t` is invariant under permuting domain inputs.

     Equivalents: Magma V2.30 `IsSymmetric`. *)
  val isSymmetric : 'a tensor -> bool

  (* ---- Brooksbank-Wilson operator algebras ---- *)

  (* `derivations t` computes a basis of tuples `#[D_0, ..., D_v]` with `sum_a t(..., u_a*D_a, ...) = t(u_1, ..., u_v)*D_0`.

     Equivalents: Magma V2.30 `DerivationAlgebra`. *)
  val derivations : 'a tensor -> 'a op_algebra

  (* `algebraDerivations t` computes classical algebra derivations `D` (`D_0 = D_1 = ... = D_v`) when all slot dimensions agree.

     Raises: `MathError.Error` with `Domain` if slot dimensions are not all equal.

     Equivalents: Magma V2.30 `DerivationAlgebra`. *)
  val algebraDerivations : 'a tensor -> 'a MatCtx.mat list

  (* `centroid t` computes a basis of tuples `#[C_0, ..., C_v]` with `t(..., u_a*C_a, ...) = t(u_1, ..., u_v)*C_0` for every slot `a`.

     Equivalents: Magma V2.30 `Centroid`. *)
  val centroid : 'a tensor -> 'a op_algebra

  (* `leftNucleus t` computes `{(X, Z) : t(u*X, v) = t(u, v)*Z}` for valence-3 bilinear map `t : U x V -> W`.

     Raises: `MathError.Error` with `Domain` if `valence t <> 3`.

     Equivalents: Magma V2.30 `LeftNucleus`, `Nucleus`. *)
  val leftNucleus : 'a tensor -> 'a pair_algebra

  (* `midNucleus t` computes `{(X, Y) : t(u*X, v) = t(u, v*Y)}` for valence-3 bilinear map `t : U x V -> W`.

     Raises: `MathError.Error` with `Domain` if `valence t <> 3`.

     Equivalents: Magma V2.30 `MidNucleus`, `Nucleus`. *)
  val midNucleus : 'a tensor -> 'a pair_algebra

  (* `rightNucleus t` computes `{(Y, Z) : t(u, v*Y) = t(u, v)*Z}` for valence-3 bilinear map `t : U x V -> W`.

     Raises: `MathError.Error` with `Domain` if `valence t <> 3`.

     Equivalents: Magma V2.30 `RightNucleus`, `Nucleus`. *)
  val rightNucleus : 'a tensor -> 'a pair_algebra

  (* `adjointAlgebra t` computes the associative adjoint algebra `Adj(t)` (with star involution if `t` is symmetric or alternating).

     Raises: `MathError.Error` with `Domain` if `valence t <> 3`.

     Equivalents: Magma V2.30 `AdjointAlgebra`. *)
  val adjointAlgebra : 'a tensor -> 'a adjoint_algebra

  (* ---- Homotopisms, isotopisms, and central/orthogonal decompositions ---- *)

  (* `homotopismCheck (s, t, hs)` verifies `t(u_1*H_1, ..., u_v*H_v) = s(u_1, ..., u_v)*H_0` for `hs = #[H_0, ..., H_v]`.

     Equivalents: Magma V2.30 `Homotopism`. *)
  val homotopismCheck : 'a tensor * 'a tensor * 'a MatCtx.mat vector -> bool

  (* `isotopismCheck (s, t, hs)` verifies that `hs` is a homotopism from `s` to `t` with every `H_a` square invertible.

     Equivalents: Magma V2.30 `Isotopism`. *)
  val isotopismCheck : 'a tensor * 'a tensor * 'a MatCtx.mat vector -> bool

  (* `centralDecomposition factorPoly t` splits `t` into direct-sum summands via primitive idempotents of `Z(Cent(t))`.

     Uses `factorPoly` to split minimal polynomials in `K[x]` into irreducible factors.

     Equivalents: Magma V2.30 `CentralDecomposition`. *)
  val centralDecomposition :
      ('a PolyCtx.poly -> ('a PolyCtx.poly * int) list) -> 'a tensor -> 'a decomp_result

  (* `centralDecompositionRat t` computes the exact central direct-sum decomposition of a rational tensor over `Q`.

     Equivalents: Magma V2.30 `CentralDecomposition`. *)
  val centralDecompositionRat : Rational.t tensor -> Rational.t decomp_result

  (* `centralDecompositionFinite ffCtx t` computes the exact central decomposition over finite field `ffCtx`.

     Uses Berlekamp Frobenius splitting `z^q - z = 0` on `Z(Cent(t))` with Hensel idempotent lifting.

     Equivalents: Magma V2.30 `CentralDecomposition`. *)
  val centralDecompositionFinite : 'a RingCtx.finite_field_ctx -> 'a tensor -> 'a decomp_result

  (* `orthogonalDecomposition factorPoly t` splits valence-3 `t` orthogonally across domains via idempotents of `Z(Adj(t))`.

     For reflexive (symmetric or alternating) `t`, splits via self-adjoint central idempotents so `U_i = W_i`.

     Raises: `MathError.Error` with `Domain` if `valence t <> 3`.

     Equivalents: Magma V2.30 `OrthogonalDecomposition`. *)
  val orthogonalDecomposition :
      ('a PolyCtx.poly -> ('a PolyCtx.poly * int) list) -> 'a tensor -> 'a orth_decomp_result

  (* `orthogonalDecompositionRat t` computes the orthogonal domain decomposition of a rational valence-3 tensor over `Q`.

     Raises: `MathError.Error` with `Domain` if `valence t <> 3`.

     Equivalents: Magma V2.30 `OrthogonalDecomposition`. *)
  val orthogonalDecompositionRat : Rational.t tensor -> Rational.t orth_decomp_result

  (* `orthogonalDecompositionFinite ffCtx t` computes the orthogonal domain decomposition of valence-3 `t` over finite field `ffCtx`.

     Raises: `MathError.Error` with `Domain` if `valence t <> 3`.

     Equivalents: Magma V2.30 `OrthogonalDecomposition`. *)
  val orthogonalDecompositionFinite : 'a RingCtx.finite_field_ctx -> 'a tensor -> 'a orth_decomp_result
end
