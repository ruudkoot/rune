(* Dembele-Donnelly-Voight Hilbert modular forms over totally real number fields
   via definite quaternion Eichler orders: left ideal classes, Eichler mass,
   parallel and higher even-weight spaces, Hecke operators `T_p`, Atkin-Lehner
   involutions `W_p`, cuspidal subspaces, and Hecke newform decomposition.

   Area: Mathematics

   Equivalents: Magma V2.30 H149 `HilbertCuspForms`, `QuaternionAlgebra`,
   `Dimension`, `HeckeOperator`, `AtkinLehnerOperator`, `NewformDecomposition`,
   `HeckeEigenvalue`, `Mass`. *)
signature HILBERT_MF =
sig
  (* ---- Types ---- *)

  (* Space of Hilbert modular forms `M_k(level)` over a totally real number field via a definite quaternion algebra. *)
  type t

  (* Hecke-irreducible cuspidal newform eigenspace with exact eigenvalues and minimal polynomials. *)
  type newform = {
    dimension : int,                              (* Dimension `[Q(f) : Q]` of the Galois-conjugate newform orbit. *)
    basis : RatMat.t,                             (* Row-basis matrix spanning the eigenspace in ambient coordinates. *)
    eigenvalue : Ideal.t -> Rational.t option,    (* Returns `SOME a_p` when rational (`dimension = 1` or scalar), else `NONE`. *)
    minPoly : Ideal.t -> RatPoly.t                (* Exact monic minimal polynomial of `T_p` over `Q` on the eigenspace. *)
  }

  (* ---- Construction ---- *)

  (* `hilbertSpace {field, level, weight, budget}` constructs `M_weight(level)` over totally real `field`.

     Selects a totally definite quaternion algebra over `field` (unramified at all finite primes when `[field : Q]` is even,
     or ramified at a finite prime dividing `level` when `[field : Q]` is odd), builds the Eichler order, and enumerates
     all left ideal classes certified by the Eichler mass formula.

     Requires `field` totally real, `level` nonzero integral, and `weight` of length `[field : Q]` with even entries `>= 2`.

     Raises: `MathError.Error` with `Domain`, `Budget`, or `Unsupported` on invalid inputs or resource ceilings.

     Equivalents: Magma V2.30 H149 `HilbertCuspForms`. *)
  val hilbertSpace : {
    field : Nf.t,
    level : Ideal.t,
    weight : int list,
    budget : MathBudget.t
  } -> t

  (* ---- Invariants and underlying quaternion data ---- *)

  (* `field sp` returns the totally real base number field `F` of `sp`. *)
  val field : t -> Nf.t

  (* `level sp` returns the level ideal `N` of `sp`. *)
  val level : t -> Ideal.t

  (* `weight sp` returns the weight vector `[k_1, ..., k_d]` of `sp`. *)
  val weight : t -> int list

  (* `dimension sp` returns the total `Q`-dimension of the quaternionic modular form space `sp`.

     Equivalents: Magma V2.30 H149 `Dimension`. *)
  val dimension : t -> int

  (* `cuspidalDimension sp` returns the `Q`-dimension of the cuspidal subspace `S_k(N)` of `sp`.

     Equivalents: Magma V2.30 H149 `Dimension`. *)
  val cuspidalDimension : t -> int

  (* `quaternionAlgebra sp` returns the totally definite quaternion algebra `B / F` backing `sp`.

     Equivalents: Magma V2.30 H149 `QuaternionAlgebra`. *)
  val quaternionAlgebra : t -> QuatAlg.quat_nf

  (* `order sp` returns the definite Eichler `O_F`-order inside `quaternionAlgebra sp`. *)
  val order : t -> QuatAlg.order_nf

  (* `leftIdealClassCount sp` returns the exact number `h(O)` of left `O`-ideal classes. *)
  val leftIdealClassCount : t -> int

  (* `unitIndices sp` returns `[w_1, ..., w_h]` where `w_i = [O_R(I_i)^* : O_F^*]`. *)
  val unitIndices : t -> int vector

  (* `mass sp` returns the certified Eichler mass `sum_i 1 / w_i = 2^(1-d) * |zeta_F(-1)| * h_F * Phi(D) * Psi(N')`.

     Equivalents: Magma V2.30 H149 `Mass`. *)
  val mass : t -> Rational.t

  (* ---- Operators, subspaces, and newform decomposition ---- *)

  (* `heckeOperator (sp, primeIdeal)` computes the exact Hecke matrix `T_p` on `sp` for prime `primeIdeal` coprime to `level`.

     Uses column-action convention `v |-> T_p * v` satisfying `W * T_p = T_p^T * W` under unit-weighted inner product `W = diag(1 / w_i)`
     in parallel weight `[2, ..., 2]` (up to central character when `h_F > 1`).

     Raises: `MathError.Error` with `NotPrime` if `primeIdeal` is not prime, or `Domain` if it divides `level`.

     Equivalents: Magma V2.30 H149 `HeckeOperator`. *)
  val heckeOperator : t * Ideal.t -> RatMat.t

  (* `atkinLehner (sp, primeIdeal)` computes the exact Atkin-Lehner involution `W_p` on `sp` for prime `primeIdeal | level`.

     Raises: `MathError.Error` with `NotPrime` if `primeIdeal` is not prime, or `Domain` if it does not divide `level`.

     Equivalents: Magma V2.30 H149 `AtkinLehnerOperator`. *)
  val atkinLehner : t * Ideal.t -> RatMat.t

  (* `eisensteinSubspace sp` returns a row-basis matrix spanning the Eisenstein subspace of `sp`. *)
  val eisensteinSubspace : t -> RatMat.t

  (* `cuspidalSubspace sp` returns a row-basis matrix spanning the cuspidal subspace orthogonal to Eisenstein forms. *)
  val cuspidalSubspace : t -> RatMat.t

  (* `restrictOperator (sp, basisMat, opMat)` restricts column-acting operator `opMat` to the invariant subspace spanned by rows of `basisMat`.

     Solves `opMat * basisMat^T = basisMat^T * res` so `res` acts on subspace coordinates in column-action convention.

     Raises: `MathError.Error` with `DimensionMismatch` if dimensions disagree or the subspace is not invariant. *)
  val restrictOperator : t * RatMat.t * RatMat.t -> RatMat.t

  (* `newformDecomposition (sp, primes)` splits `cuspidalSubspace sp` into Hecke-irreducible newform eigenspaces using `primes`.

     Raises: `MathError.Error` with `NotPrime` or `Domain` if any ideal in `primes` is not a good prime ideal.

     Equivalents: Magma V2.30 H149 `NewformDecomposition`. *)
  val newformDecomposition : t * Ideal.t list -> newform list
end
