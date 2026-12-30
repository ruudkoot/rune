(* Reflexive sesquilinear and quadratic forms (polar spaces) over arbitrary
   exact fields `'a RingCtx.field_ctx`, including full characteristic-2 support
   with quadratic forms `Q(u + v) = Q(u) + Q(v) + B(u, v)` and Arf invariants.

   Supports symplectic, unitary (Hermitian with field involution), symmetric
   orthogonal, and quadratic orthogonal forms; bilinear and singular radicals;
   Witt decomposition (radical, hyperbolic pairs, anisotropic core); Witt index;
   hyperbolic bases; maximal totally isotropic/singular subspaces; Magma
   standard-form transformation matrices (`P * M * sigma(P)^T = S`); and
   isometry verification and finite-field orthogonal form type (`Plus`, `Minus`,
   `Zero`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H30` (`SymplecticSpace`, `UnitarySpace`,
   `QuadraticSpace`, `Radical`, `IsNondegenerate`, `IsIsotropic`,
   `IsTotallyIsotropic`, `IsSingular`, `HyperbolicSplitting`, `WittIndex`,
   `TransformForm`, `IsIsometry`, `FormType`, `ArfInvariant`). *)
signature POLAR_SPACE =
sig
  (* ---- Types ---- *)

  (* Classification of reflexive sesquilinear and quadratic forms. *)
  datatype form_kind =
      Symplectic       (* Alternating bilinear form `B(u, v) = u * M * v^T`, `B(v, v) = 0`. *)
    | Unitary          (* Hermitian sesquilinear form `B(u, v) = u * M * sigma(v)^T`, `M^T = sigma(M)`. *)
    | OrthogonalSym    (* Symmetric bilinear form `B(u, v) = u * M * v^T`, `M^T = M`. *)
    | OrthogonalQuad   (* Quadratic form `Q(v) = v * A * v^T` with polar `B(u, v) = u * (A + A^T) * v^T`. *)

  (* Orthogonal form type classification over finite fields (and split/parabolic spaces). *)
  datatype orth_type =
      Plus             (* Hyperbolic even-dimensional orthogonal form (anisotropic core dim `0`). *)
    | Minus            (* Elliptic even-dimensional orthogonal form (anisotropic core dim `2`). *)
    | Zero             (* Parabolic odd-dimensional orthogonal form (anisotropic core dim `1`). *)

  (* Polar space carrying a reflexive sesquilinear or quadratic form on `K^n`. *)
  type 'a t

  (* Witt decomposition `V = radical (+) (sum_i <e_i, f_i>) (+) anisotropic` into mutually orthogonal summands. *)
  type 'a witt_decomp = {
    radical : 'a vector vector,                  (* Basis vectors of the radical `Rad(Q)` (or `Rad(B)`). *)
    hyperbolicPairs : ('a vector * 'a vector) list, (* Orthogonal hyperbolic pairs `(e_i, f_i)` with `B(e_i, f_i) = 1`. *)
    anisotropic : 'a vector vector               (* Basis vectors of the anisotropic core orthogonal to all other summands. *)
  }

  (* ---- Construction ---- *)

  (* `symplectic (ctx, mat)` constructs a symplectic space from skew-symmetric alternating matrix `mat`.

     Raises: `MathError.Error` with `Domain` if `mat` is not alternating (`M^T = -M`, zero diagonal).

     Equivalents: Magma V2.30 `SymplecticSpace`. *)
  val symplectic : 'a RingCtx.field_ctx * 'a MatCtx.mat -> 'a t

  (* `unitary (ctx, sigma, mat)` constructs a Hermitian space with field involution `sigma` and Hermitian `mat`.

     Raises: `MathError.Error` with `Domain` if `mat` fails `M^T = sigma(M)`.

     Equivalents: Magma V2.30 `UnitarySpace`. *)
  val unitary : 'a RingCtx.field_ctx * ('a -> 'a) * 'a MatCtx.mat -> 'a t

  (* `orthogonalSym (ctx, mat)` constructs a symmetric bilinear orthogonal space from symmetric `mat`.

     Raises: `MathError.Error` with `Domain` if `mat` is not symmetric.

     Equivalents: Magma V2.30 `QuadraticSpace`. *)
  val orthogonalSym : 'a RingCtx.field_ctx * 'a MatCtx.mat -> 'a t

  (* `orthogonalQuad (ctx, mat)` constructs a quadratic space `Q(v) = v * mat * v^T` (valid in all characteristics including `2`).

     The matrix `mat` is canonicalized to its equivalent upper-triangular form while preserving `Q(v)` identically.

     Raises: `MathError.Error` with `DimensionMismatch` if `mat` is non-square.

     Equivalents: Magma V2.30 `QuadraticSpace`. *)
  val orthogonalQuad : 'a RingCtx.field_ctx * 'a MatCtx.mat -> 'a t

  (* `symplecticFinite (ffCtx, mat)` constructs a symplectic space over finite field `ffCtx`. *)
  val symplecticFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a t

  (* `unitaryFinite (ffCtx, mat)` constructs a Hermitian space over `F_{q^2}` using the canonical Frobenius involution `x |-> x^q`.

     Raises: `MathError.Error` with `Domain` if `#degree ffCtx` is odd or `mat` is not Hermitian. *)
  val unitaryFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a t

  (* `orthogonalSymFinite (ffCtx, mat)` constructs a symmetric orthogonal space over finite field `ffCtx`.

     Raises: `MathError.Error` with `Domain` if `mat` is not symmetric. *)
  val orthogonalSymFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a t

  (* `orthogonalQuadFinite (ffCtx, mat)` constructs a quadratic orthogonal space over finite field `ffCtx` (including char `2`). *)
  val orthogonalQuadFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a t

  (* `orthogonalRat mat` constructs a rational orthogonal space over `Q` with full `QuadForm.solve`-backed Witt splitting.

     Raises: `MathError.Error` with `Domain` if `mat` is not symmetric. *)
  val orthogonalRat : RatMat.t -> Rational.t t

  (* ---- Inspection and form evaluation ---- *)

  (* `kind p` returns the `form_kind` of `p`. *)
  val kind : 'a t -> form_kind

  (* `field p` returns the underlying `RingCtx.field_ctx` of `p`. *)
  val field : 'a t -> 'a RingCtx.field_ctx

  (* `dimension p` returns the ambient dimension `n` of `p`. *)
  val dimension : 'a t -> int

  (* `gramMatrix p` returns the bilinear Gram matrix `B` (`A + A^T` for `OrthogonalQuad`). *)
  val gramMatrix : 'a t -> 'a MatCtx.mat

  (* `quadMatrix p` returns the canonical upper-triangular quadratic matrix `A` (for `OrthogonalQuad`) or `gramMatrix p`. *)
  val quadMatrix : 'a t -> 'a MatCtx.mat

  (* `evalBilinear (p, u, v)` evaluates the sesquilinear/bilinear form `B(u, v)`.

     Raises: `MathError.Error` with `DimensionMismatch` if `u` or `v` has wrong length. *)
  val evalBilinear : 'a t * 'a vector * 'a vector -> 'a

  (* `evalQuad (p, v)` evaluates `Q(v)` for `OrthogonalQuad`, `(1/2)*B(v, v)` for odd-char `OrthogonalSym`, or `B(v, v)`.

     Raises: `MathError.Error` with `Domain` for char-2 `OrthogonalSym` where `1/2` does not exist. *)
  val evalQuad : 'a t * 'a vector -> 'a

  (* ---- Radicals, isotropy, singularity, and orthogonality ---- *)

  (* `bilinearRadical p` returns `Rad(B) = {v : B(v, w) = 0 for all w}` as a `VecSpace.t`.

     Equivalents: Magma V2.30 `Radical`. *)
  val bilinearRadical : 'a t -> 'a VecSpace.t

  (* `radical p` returns `Rad(Q) = {v in Rad(B) : Q(v) = 0}` for `OrthogonalQuad`, or `Rad(B)` for bilinear forms.

     Equivalents: Magma V2.30 `Radical`, `SingularRadical`. *)
  val radical : 'a t -> 'a VecSpace.t

  (* `isNondegenerate p` returns `true` iff `bilinearRadical p` has dimension `0`.

     Equivalents: Magma V2.30 `IsNondegenerate`. *)
  val isNondegenerate : 'a t -> bool

  (* `isSingular p` returns `true` iff `radical p` has positive dimension (false for odd-dim char-2 nonsingular parabolic forms).

     Equivalents: Magma V2.30 `IsSingular`. *)
  val isSingular : 'a t -> bool

  (* `isIsotropicVec (p, v)` returns `true` iff `v` is nonzero and `B(v, v) = 0` (`Q(v) = 0` for `OrthogonalQuad`). *)
  val isIsotropicVec : 'a t * 'a vector -> bool

  (* `isSingularVec (p, v)` returns `true` iff `v` is nonzero and `Q(v) = 0` (`B(v, v) = 0` for non-quadratic forms). *)
  val isSingularVec : 'a t * 'a vector -> bool

  (* `isIsotropic p` returns `true` iff `p` contains a nonzero isotropic/singular vector.

     Equivalents: Magma V2.30 `IsIsotropic`. *)
  val isIsotropic : 'a t -> bool

  (* `isTotallyIsotropic (p, sub)` returns `true` iff `B(u, w) = 0` for all `u, w` in `sub`.

     Equivalents: Magma V2.30 `IsTotallyIsotropic`. *)
  val isTotallyIsotropic : 'a t * 'a VecSpace.t -> bool

  (* `isTotallySingular (p, sub)` returns `true` iff `Q` vanishes identically on `sub` (implies `isTotallyIsotropic`).

     Equivalents: Magma V2.30 `IsTotallySingular`. *)
  val isTotallySingular : 'a t * 'a VecSpace.t -> bool

  (* `orthComplement (p, sub)` computes `{x in V : B(x, u) = 0 for all u in sub}` respecting any unitary involution.

     Equivalents: Magma V2.30 `OrthogonalComplement`. *)
  val orthComplement : 'a t * 'a VecSpace.t -> 'a VecSpace.t

  (* ---- Witt decomposition, Arf invariant, standard form, and isometries ---- *)

  (* `wittDecomposition p` splits `p` into orthogonal radical, hyperbolic pairs `(e_i, f_i)`, and anisotropic core.

     Equivalents: Magma V2.30 `HyperbolicSplitting`. *)
  val wittDecomposition : 'a t -> 'a witt_decomp

  (* `wittIndex p` returns the number of orthogonal hyperbolic planes in `wittDecomposition p`.

     Equivalents: Magma V2.30 `WittIndex`. *)
  val wittIndex : 'a t -> int

  (* `hyperbolicBasis p` returns the hyperbolic pairs `[(e_1, f_1), ..., (e_m, f_m)]` of `wittDecomposition p`.

     Equivalents: Magma V2.30 `HyperbolicSplitting`. *)
  val hyperbolicBasis : 'a t -> ('a vector * 'a vector) list

  (* `maximalTotallyIsotropic p` returns a maximal totally isotropic/singular subspace of dimension `dim(radical) + wittIndex`. *)
  val maximalTotallyIsotropic : 'a t -> 'a VecSpace.t

  (* `arfInvariantOpt p` returns `SOME 0` or `SOME 1` for a nonsingular even-dim char-2 finite quadratic space, else `NONE`.

     Equivalents: Magma V2.30 `ArfInvariant`. *)
  val arfInvariantOpt : 'a t -> int option

  (* `formType p` returns `Plus`, `Minus`, or `Zero` for an orthogonal form whose anisotropic core has dimension `<= 2`.

     Raises: `MathError.Error` with `Domain` for non-orthogonal forms or anisotropic dimension `> 2`.

     Equivalents: Magma V2.30 `FormType`. *)
  val formType : 'a t -> orth_type

  (* `transformForm p` returns invertible row-basis change `transform` putting `p` into Magma anti-diagonal `standardForm`.

     Satisfies `transform * M * sigma(transform)^T = standardForm` (and quadratic congruence for `OrthogonalQuad`).

     Equivalents: Magma V2.30 `TransformForm`. *)
  val transformForm : 'a t -> {
    transform : 'a MatCtx.mat,
    standardForm : 'a MatCtx.mat,
    formTypeOpt : orth_type option
  }

  (* `isIsometry (p, mat)` returns `true` iff `mat` is invertible and preserves the form of `p` (`mat * M * sigma(mat)^T = M`).

     Equivalents: Magma V2.30 `IsIsometry`. *)
  val isIsometry : 'a t * 'a MatCtx.mat -> bool

  (* `isIsometryBetween (p1, p2, mat)` returns `true` iff `mat` is an invertible isometry from `p1` to `p2`.

     Equivalents: Magma V2.30 `IsIsometry`. *)
  val isIsometryBetween : 'a t * 'a t * 'a MatCtx.mat -> bool
end
