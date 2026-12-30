(* Pizer-Kohel Brandt modules over definite quaternion Eichler orders: ideal
   classes, Brandt/Hecke matrices in weight `2` and higher even weight `k >= 4`,
   Eichler trace formula, theta series, and Hecke eigenform decomposition.

   Area: Mathematics

   Equivalents: Magma V2.30 H146 `BrandtModule`, `HeckeOperator`,
   `BrandtMatrix`, `Dimension`, `Discriminant`, `Conductor`, `Level`,
   `Weight`, `GramMatrix`, `MonodromyWeights`, `EisensteinSubspace`,
   `CuspidalSubspace`, `Decomposition`, `ThetaSeries`, `qExpansion`. *)
signature BRANDT_MOD =
sig
  (* ---- Types ---- *)

  (* Brandt module `M_k(D, N)` attached to a definite Eichler order of discriminant `D`, level `N`, and even weight `k >= 2`. *)
  type t

  (* Hecke-invariant subspace of a Brandt module represented by a row-basis matrix over `Q`. *)
  type subspace

  (* Normalized Hecke eigenform q-expansion over its eigenvalue field `Q[y]/(fieldPoly)`. *)
  type eigen_qexp = {
    fieldPoly : RatPoly.t,          (* Monic irreducible defining polynomial of the Hecke eigenvalue field. *)
    coeffs : RatPoly.t vector       (* Fourier coefficients `[a_1, ..., a_maxN]` modulo `fieldPoly`. *)
  }

  (* ---- Constructors ---- *)

  (* `init {disc, level, weight}` constructs the Brandt module `M_weight(disc, level)` over a definite Eichler order.

     Requires `disc > 1` squarefree with an odd number of prime factors, `level >= 1` coprime to `disc`, and `weight >= 2` even.

     Raises: `MathError.Error` with `Domain` on invalid parameters.

     Equivalents: Magma V2.30 H146 `BrandtModule`. *)
  val init : {disc : IntInf.int, level : IntInf.int, weight : int} -> t

  (* `fromOrder (ord, weight)` constructs the Brandt module of even weight `weight >= 2` from definite Eichler order `ord`.

     Raises: `MathError.Error` with `Domain` if `ord` is not a definite Eichler order or `weight < 2` is odd.

     Equivalents: Magma V2.30 H146 `BrandtModule`. *)
  val fromOrder : QuatAlg.order_q * int -> t

  (* ---- Structure and invariants ---- *)

  (* `discriminant bm` returns the ramified quaternion discriminant `D`.

     Equivalents: Magma V2.30 H146 `Discriminant`. *)
  val discriminant : t -> IntInf.int

  (* `level bm` returns the auxiliary Eichler level `N` coprime to `D`.

     Equivalents: Magma V2.30 H146 `Conductor`. *)
  val level : t -> IntInf.int

  (* `fullLevel bm` returns the full modular level `D * N`.

     Equivalents: Magma V2.30 H146 `Level`. *)
  val fullLevel : t -> IntInf.int

  (* `weight bm` returns the even modular weight `k >= 2`.

     Equivalents: Magma V2.30 H146 `Weight`. *)
  val weight : t -> int

  (* `dimension bm` returns the exact `Q`-dimension of the Brandt module `bm`.

     Equivalents: Magma V2.30 H146 `Dimension`. *)
  val dimension : t -> int

  (* `classNumber bm` returns the left ideal class number `h(O_{D,N})` of the underlying Eichler order. *)
  val classNumber : t -> int

  (* `order bm` returns the definite Eichler order `O_{D,N}` backing `bm`. *)
  val order : t -> QuatAlg.order_q

  (* `idealClasses bm` returns the complete list `[I_1, ..., I_h]` of left `O_{D,N}`-ideal class representatives. *)
  val idealClasses : t -> QuatAlg.ideal_q list

  (* `unitWeights bm` returns `[w_1, ..., w_h]` where `w_j = |O_R(I_j)^* / {+/- 1}|`.

     Equivalents: Magma V2.30 H146 `MonodromyWeights`. *)
  val unitWeights : t -> int vector

  (* `mass bm` returns the Eichler mass `sum_j 1 / |O_R(I_j)^*| = (1/24) * Phi(D) * Psi(N)`. *)
  val mass : t -> Rational.t

  (* `monodromyPairing bm` returns the diagonal pairing matrix `diag(w_1, ..., w_h)` for weight `2`.

     Raises: `MathError.Error` with `Domain` if `weight bm <> 2`.

     Equivalents: Magma V2.30 H146 `GramMatrix`. *)
  val monodromyPairing : t -> IntMat.t

  (* ---- Brandt matrices, Hecke operators, traces, and theta series ---- *)

  (* `brandtMatrix (bm, m)` returns the exact integer weight-2 Brandt matrix `B(m)` for `m >= 1`.

     Raises: `MathError.Error` with `Domain` if `weight bm <> 2` or `m < 1`.

     Equivalents: Magma V2.30 H146 `BrandtMatrix`. *)
  val brandtMatrix : t * int -> IntMat.t

  (* `brandtMatrix0 bm` returns the constant-term matrix `B(0)` with entries `B(0)_{i,j} = 1 / |O_R(I_j)^*|`.

     Raises: `MathError.Error` with `Domain` if `weight bm <> 2`. *)
  val brandtMatrix0 : t -> RatMat.t

  (* `heckeOperator (bm, m)` returns the exact rational Hecke/Brandt matrix `B_k(m)` for `m >= 1` and any even `k >= 2`.

     Raises: `MathError.Error` with `Domain` if `m < 1`.

     Equivalents: Magma V2.30 H146 `HeckeOperator`. *)
  val heckeOperator : t * int -> RatMat.t

  (* `eichlerTrace (bm, m)` evaluates Eichler's trace formula for `tr(B_2(m))` with squarefree `N` and `gcd(m, D*N) = 1`.

     Raises: `MathError.Error` with `Domain` if `weight bm <> 2`, `m < 1`, `N` is not squarefree, or `gcd(m, D*N) <> 1`. *)
  val eichlerTrace : t * int -> Rational.t

  (* `thetaSeries (bm, i, j, prec)` returns `[B(0)_{i,j}, B(1)_{i,j}, ..., B(prec)_{i,j}]` for weight `2`.

     Raises: `MathError.Error` with `Domain` if `weight bm <> 2`, `prec < 0`, or indices are out of range.

     Equivalents: Magma V2.30 H146 `ThetaSeries`. *)
  val thetaSeries : t * int * int * int -> Rational.t vector

  (* `thetaSeriesMatrix (bm, prec)` computes all `h`-by-`h` theta series `theta_{i,j}(q)` up to `q^prec` in weight `2`.

     Raises: `MathError.Error` with `Domain` if `weight bm <> 2` or `prec < 0`. *)
  val thetaSeriesMatrix : t * int -> Rational.t vector vector vector

  (* ---- Subspaces and Hecke eigenform decomposition ---- *)

  (* `eisensteinSubspace bm` returns the 1-dimensional Eisenstein subspace for weight `2` (or zero subspace for `k >= 4`).

     Equivalents: Magma V2.30 H146 `EisensteinSubspace`. *)
  val eisensteinSubspace : t -> subspace

  (* `cuspidalSubspace bm` returns the degree-0 cuspidal subspace for weight `2` (or the full module for `k >= 4`).

     Equivalents: Magma V2.30 H146 `CuspidalSubspace`. *)
  val cuspidalSubspace : t -> subspace

  (* `subspaceDim sub` returns the `Q`-dimension of subspace `sub`. *)
  val subspaceDim : subspace -> int

  (* `subspaceBasis sub` returns the row-basis matrix of subspace `sub` inside `bm`. *)
  val subspaceBasis : subspace -> RatMat.t

  (* `restrictHecke (bm, sub, m)` returns the matrix of `B_k(m)` restricted to Hecke-invariant subspace `sub`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `m < 1` or `sub` is not invariant. *)
  val restrictHecke : t * subspace * int -> RatMat.t

  (* `decompose (bm, subOpt)` decomposes `bm` (or `subOpt`) into Hecke-irreducible eigenspaces.

     Equivalents: Magma V2.30 H146 `Decomposition`. *)
  val decompose : t * subspace option -> subspace list

  (* `eigenformQExpansion (bm, sub, maxN)` extracts `[a_1, ..., a_maxN]` from Hecke-irreducible cuspidal subspace `sub`.

     Raises: `MathError.Error` with `Domain` if `sub` is zero, not Hecke-irreducible, or `maxN < 0`.

     Equivalents: Magma V2.30 H146 `qExpansion`. *)
  val eigenformQExpansion : t * subspace * int -> eigen_qexp
end
