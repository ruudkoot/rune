(* Quadratic forms over finite fields `F_q` (including characteristic 2 and Arf
   invariants), local fields `Q_p` and `R`, and the rational field `Q`
   following Magma V2.30 Chapter `H34`.

   Uses Rune's global Magma/GAP row-vector convention: congruence acts as
   `P * M * P^T`, quadratic evaluation is `Q(v) = v * A * v^T`, and local
   Hasse-Witt and Witt invariants follow Serre / Lam / Magma conventions.

   Area: Mathematics

   Equivalents: Magma V2.30 `H34` (`OrthogonalizeGram`, `ArfInvariant`,
   `WittIndex`, `IsotropicSubspace`, `HasseMinkowskiInvariant`,
   `WittInvariant`, `IsLocallyIsometric`, `IsIsometric`, `IsIsotropic`,
   `HyperbolicSplitting`); PARI/GP `qfgaussred`, `qfsolve`. *)
signature QUAD_FORM_EXT =
sig
  (* ---- Types ---- *)

  (* Congruence diagonalization `transform * M * transform^T = diag(diag)` over a finite field. *)
  type 'a diag_result = {
    transform : 'a MatCtx.mat,    (* Invertible row-basis change matrix `P`. *)
    diag : 'a vector              (* Diagonal entries `[d_0, ..., d_{n-1}]` of `P * M * P^T`. *)
  }

  (* Canonical block decomposition of a characteristic-2 quadratic form `Q(v) = v * A * v^T`. *)
  type 'a char2_canonical = {
    transform : 'a MatCtx.mat,      (* Invertible matrix `P` realizing the quadratic congruence. *)
    hyperbolicPairs : int,          (* Number of orthogonal hyperbolic planes `x*y`. *)
    anisoCore : 'a MatCtx.mat,      (* Upper-triangular anisotropic core (`0x0`, `1x1`, or `2x2`). *)
    radicalDim : int,               (* Dimension of the singular radical `Rad(Q)`. *)
    canonicalForm : 'a MatCtx.mat,  (* Canonical upper-triangular matrix congruent to `A` via `P`. *)
    arfInvariant : int option       (* `SOME 0` or `SOME 1` if nonsingular even-dimensional, else `NONE`. *)
  }

  (* Congruence diagonalization `transform * G * transform^T = diag(diag)` over `Q`. *)
  type rat_diag_result = {
    transform : RatMat.t,           (* Invertible rational row-basis change matrix `P`. *)
    diag : Rational.t vector        (* Diagonal entries `[d_0, ..., d_{n-1}]` of `P * G * P^T`. *)
  }

  (* ---- Quadratic forms over finite fields `F_q` ---- *)

  (* `diagonalizeFinite (ffCtx, mat)` diagonalizes symmetric `mat` over odd-characteristic finite field `ffCtx`.

     Returns `{transform, diag}` with invertible `transform` satisfying
     `transform * mat * transform^T = diag(diag)`.

     Raises: `MathError.Error` with `Domain` if `ffCtx` has characteristic `2` or `mat` is not symmetric, or `DimensionMismatch` if non-square.

     Equivalents: Magma V2.30 `OrthogonalizeGram`. *)
  val diagonalizeFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a diag_result

  (* `char2CanonicalFinite (ffCtx, mat)` puts a char-2 quadratic form `Q(v) = v * mat * v^T` into canonical hyperbolic-plus-anisotropic form.

     Raises: `MathError.Error` with `Domain` if `ffCtx` does not have characteristic `2`, or `DimensionMismatch` if non-square.

     Equivalents: Magma V2.30 `HyperbolicSplitting`, `ArfInvariant`. *)
  val char2CanonicalFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a char2_canonical

  (* `arfInvariantFinite (ffCtx, mat)` computes the Arf invariant (`0` or `1`) of a nonsingular even-dimensional char-2 quadratic form.

     Raises: `MathError.Error` with `Domain` if characteristic is not `2`, dimension is odd, or the form is singular, or `DimensionMismatch` if non-square.

     Equivalents: Magma V2.30 `ArfInvariant`. *)
  val arfInvariantFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> int

  (* `wittIndexFinite (ffCtx, mat)` returns the Witt index of the quadratic form `Q(v) = v * mat * v^T` over `ffCtx` (all characteristics).

     Raises: `MathError.Error` with `DimensionMismatch` if `mat` is non-square.

     Equivalents: Magma V2.30 `WittIndex`. *)
  val wittIndexFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> int

  (* `isotropicVectorFinite (ffCtx, mat)` returns a nonzero vector `v` with `v * mat * v^T = 0`, or `NONE` if anisotropic.

     Guaranteed to return `SOME v` whenever dimension `>= 3` by Chevalley-Warning (works in all characteristics including `2`).

     Raises: `MathError.Error` with `DimensionMismatch` if `mat` is non-square.

     Equivalents: Magma V2.30 `IsotropicSubspace`, `IsIsotropic`. *)
  val isotropicVectorFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a vector option

  (* `isIsometricFinite (ffCtx, m1, m2)` tests whether quadratic forms `v * m1 * v^T` and `v * m2 * v^T` are isometric over `ffCtx`.

     Handles both odd characteristic and characteristic `2`, including degenerate and singular forms.

     Raises: `MathError.Error` with `DimensionMismatch` if either matrix is non-square.

     Equivalents: Magma V2.30 `IsIsometric`. *)
  val isIsometricFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat * 'a MatCtx.mat -> bool

  (* ---- Quadratic forms over `Q_p`, `R`, and `Q` ---- *)

  (* `diagonalizeRat g` computes rational congruence diagonalization `{transform, diag}` with `transform * g * transform^T = diag(diag)`.

     Raises: `MathError.Error` with `Domain` if `g` is not symmetric, or `DimensionMismatch` if non-square.

     Equivalents: Magma V2.30 `OrthogonalizeGram`; PARI/GP `qfgaussred`. *)
  val diagonalizeRat : RatMat.t -> rat_diag_result

  (* `hasseWittInvariant (g, pOpt)` computes Serre's Hasse-Witt invariant `prod_{i<j} (a_i, a_j)_v` in `{~1, 1}` at prime `p` or `oo` (`NONE`).

     Satisfies the Hilbert product formula `prod_v hasseWittInvariant (g, v) = 1` over all places `v`.

     Raises: `MathError.Error` with `Singular` if `g` is degenerate, `Domain` if asymmetric or `p` is not prime, or `DimensionMismatch` if non-square.

     Equivalents: Magma V2.30 `HasseMinkowskiInvariant`. *)
  val hasseWittInvariant : RatMat.t * IntInf.int option -> int

  (* `wittInvariant (g, pOpt)` computes the Witt invariant in `{~1, 1}` (Clifford algebra class in `Br_2(Q_v)`, invariant under adding hyperbolic planes).

     Raises: `MathError.Error` with `Singular` if `g` is degenerate, `Domain` if asymmetric or `p` is not prime, or `DimensionMismatch` if non-square.

     Equivalents: Magma V2.30 `WittInvariant`. *)
  val wittInvariant : RatMat.t * IntInf.int option -> int

  (* `ramifiedPrimes g` returns all finite primes `p` where `hasseWittInvariant (g, SOME p) = ~1` in ascending order.

     Raises: `MathError.Error` with `Singular` if `g` is degenerate, `Domain` if asymmetric, or `DimensionMismatch` if non-square.

     Equivalents: Magma V2.30 `HasseMinkowskiInvariant`. *)
  val ramifiedPrimes : RatMat.t -> IntInf.int list

  (* `isIsometricPadic (g1, g2, pOpt)` tests whether symmetric rational forms `g1` and `g2` are isometric over `Q_p` (`SOME p`) or `R` (`NONE`).

     Handles degenerate forms by comparing ranks and testing nondegenerate quotients.

     Raises: `MathError.Error` with `Domain` if asymmetric or `p` is not prime, or `DimensionMismatch` if non-square.

     Equivalents: Magma V2.30 `IsLocallyIsometric`. *)
  val isIsometricPadic : RatMat.t * RatMat.t * IntInf.int option -> bool

  (* `isIsometricRat (g1, g2)` tests global rational isometry via the Hasse-Minkowski local-global theorem.

     Checks dimensions, ranks, Sylvester signature, rational squareclass of nondegenerate determinant, and all Hasse-Witt invariants.

     Raises: `MathError.Error` with `Domain` if either matrix is asymmetric, or `DimensionMismatch` if non-square.

     Equivalents: Magma V2.30 `IsIsometric`. *)
  val isIsometricRat : RatMat.t * RatMat.t -> bool

  (* `isIsotropicPadic (g, pOpt)` tests whether symmetric rational form `g` is isotropic over `Q_p` (`SOME p`) or `R` (`NONE`).

     Raises: `MathError.Error` with `Domain` if asymmetric or `p` is not prime, or `DimensionMismatch` if non-square.

     Equivalents: Magma V2.30 `IsLocallyIsotropic`. *)
  val isIsotropicPadic : RatMat.t * IntInf.int option -> bool

  (* `isIsotropicRat g` tests whether symmetric rational form `g` has a nonzero isotropic vector over `Q` via Hasse-Minkowski.

     Raises: `MathError.Error` with `Domain` if asymmetric, or `DimensionMismatch` if non-square.

     Equivalents: Magma V2.30 `IsIsotropic`; PARI/GP `qfsolve`. *)
  val isIsotropicRat : RatMat.t -> bool

  (* `wittIndexRat g` returns the Witt index (number of hyperbolic planes in `wittDecompositionRat g`) over `Q`.

     Raises: `MathError.Error` with `Domain` if asymmetric, or `DimensionMismatch` if non-square.

     Equivalents: Magma V2.30 `WittIndex`. *)
  val wittIndexRat : RatMat.t -> int

  (* `isotropicSubspaceRat g` computes a maximal totally isotropic subspace of `g` over `Q` using `QuadForm.solve`-backed splitting.

     Raises: `MathError.Error` with `Domain` if asymmetric, or `DimensionMismatch` if non-square.

     Equivalents: Magma V2.30 `IsotropicSubspace`. *)
  val isotropicSubspaceRat : RatMat.t -> Rational.t VecSpace.t

  (* `wittDecompositionRat g` computes the orthogonal Witt decomposition (radical, hyperbolic pairs, anisotropic core) of `g` over `Q`.

     Raises: `MathError.Error` with `Domain` if asymmetric, or `DimensionMismatch` if non-square.

     Equivalents: Magma V2.30 `HyperbolicSplitting`. *)
  val wittDecompositionRat : RatMat.t -> Rational.t PolarSpace.witt_decomp
end
