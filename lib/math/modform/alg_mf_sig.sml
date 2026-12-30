(* Assaf-Greenberg-Hein-Voight algebraic modular forms on definite orthogonal
   and unitary groups via `LatticeExt` genus certification and Kneser
   `p`-neighbor Hecke operators `T_p` and `T_{p,k}`, Petersson inner products,
   cuspidal subspaces, and eigenform decomposition.

   Area: Mathematics

   Equivalents: Magma V2.30 H151 `OrthogonalModularForms`,
   `UnitaryModularForms`, `Dimension`, `GenusRepresentatives`, `Mass`,
   `HeckeOperator`, `CuspidalSubspace`, `Decomposition`. *)
signature ALG_MF =
sig
  (* ---- Types ---- *)

  (* Space of algebraic modular forms on a definite orthogonal or unitary lattice genus. *)
  type t

  (* Hecke-irreducible eigenform subspace with exact rational eigenvalues and minimal polynomials. *)
  type eigenform = {
    dimension : int,                              (* Dimension `[Q(f) : Q]` of the eigenform orbit. *)
    basis : RatMat.t,                             (* Row-basis matrix spanning the eigenform subspace. *)
    eigenvalue : IntInf.int -> Rational.t option, (* Returns `SOME lambda_p` when rational (`dimension = 1` or scalar), else `NONE`. *)
    minPoly : IntInf.int -> RatPoly.t             (* Exact monic minimal polynomial of `T_p` over `Q` on this subspace. *)
  }

  (* ---- Constructors ---- *)

  (* `orthogonalSpace {gram, weight, character, budget}` builds algebraic modular forms on the orthogonal genus of `gram`.

     Certifies the genus via `LatticeExt.genusRepresentatives` and Smith-Minkowski-Siegel mass. Supports trivial weight `0`
     and harmonic polynomial weights `weight > 0`, with optional group character twist `character` on lattice automorphisms.
     Returns `MathError.Decided sp` once mass-certified, or `MathError.Undetermined` with partial witness if `budget` stops first.

     Raises: `MathError.Error` with `Domain` if `gram` is not positive definite or `weight < 0`.

     Equivalents: Magma V2.30 H151 `OrthogonalModularForms`. *)
  val orthogonalSpace : {
    gram : IntMat.t,
    weight : int,
    character : (IntMat.t -> Rational.t) option,
    budget : MathBudget.t
  } -> (t, t) MathError.decision

  (* `unitarySpace {hermitianGram, disc, budget}` builds algebraic modular forms on a definite Hermitian lattice over `Q(sqrt(disc))`.

     Entries `(a, b)` of `hermitianGram` represent `a + b * w` in the canonical integral basis `O_K = Z[w]` of `QuadField.poly disc`
     (`disc < 0` fundamental). Certifies unitary genus via unitary `p`-neighbors and returns `MathError.Undetermined` if `budget` stops first.

     Raises: `MathError.Error` with `Domain` if `disc` is invalid or `hermitianGram` is not positive-definite Hermitian.

     Equivalents: Magma V2.30 H151 `UnitaryModularForms`. *)
  val unitarySpace : {
    hermitianGram : (Rational.t * Rational.t) vector vector,
    disc : IntInf.int,
    budget : MathBudget.t
  } -> (t, t) MathError.decision

  (* ---- Genus invariants and Petersson inner product ---- *)

  (* `dimension sp` returns the exact `Q`-dimension of algebraic modular form space `sp`.

     Equivalents: Magma V2.30 H151 `Dimension`. *)
  val dimension : t -> int

  (* `genusSize sp` returns the number of isometry classes in the underlying lattice genus. *)
  val genusSize : t -> int

  (* `genusRepresentatives sp` returns the reduced integer Gram matrices of all genus class representatives.

     Equivalents: Magma V2.30 H151 `GenusRepresentatives`. *)
  val genusRepresentatives : t -> IntMat.t list

  (* `automorphismOrders sp` returns `[|Aut(L_1)|, ..., |Aut(L_h)|]` across the genus representatives. *)
  val automorphismOrders : t -> IntInf.int vector

  (* `mass sp` returns the certified genus mass `sum_i 1 / |Aut(L_i)|`.

     Equivalents: Magma V2.30 H151 `Mass`. *)
  val mass : t -> Rational.t

  (* `peterssonWeights sp` returns the positive diagonal weights `W = diag(w_1, ..., w_d)` of the Petersson inner product.

     For trivial weight `0`, `w_i = 1 / |Aut(L_i)|`. *)
  val peterssonWeights : t -> Rational.t vector

  (* ---- Hecke operators, self-adjointness, subspaces, and eigenforms ---- *)

  (* `heckeOperator (sp, p)` computes the exact Kneser `p`-neighbor Hecke adjacency matrix `T_p` on `sp`.

     Uses column-action convention `v |-> T_p * v` satisfying `W * T_p = T_p^T * W` for `W = diag(peterssonWeights sp)`.

     Raises: `MathError.Error` with `NotPrime`, `Domain`, or `Budget` on invalid or bad prime `p` or oversized projective space.

     Equivalents: Magma V2.30 H151 `HeckeOperator`. *)
  val heckeOperator : t * IntInf.int -> RatMat.t

  (* `heckeOperatorK (sp, p, k)` computes the higher Kneser `p`-neighbor Hecke matrix `T_{p,k}` over `k`-dimensional isotropic subspaces.

     Supported on orthogonal spaces for `1 <= k <= rank div 2` at good primes `p`.

     Raises: `MathError.Error` with `NotPrime`, `Domain`, `Budget`, or `Unsupported` on invalid inputs.

     Equivalents: Magma V2.30 H151 `HeckeOperator`. *)
  val heckeOperatorK : t * IntInf.int * int -> RatMat.t

  (* `eisensteinSubspace sp` returns a row-basis matrix spanning the Eisenstein subspace (constant forms for trivial weight/character). *)
  val eisensteinSubspace : t -> RatMat.t

  (* `cuspidalSubspace sp` returns a row-basis matrix spanning the Petersson orthogonal complement of `eisensteinSubspace sp`.

     Equivalents: Magma V2.30 H151 `CuspidalSubspace`. *)
  val cuspidalSubspace : t -> RatMat.t

  (* `isSelfAdjoint (sp, opMat)` verifies `W * opMat = opMat^T * W` for `W = diag(peterssonWeights sp)`.

     Raises: `MathError.Error` with `DimensionMismatch` if `opMat` is not `dimension sp`-by-`dimension sp`. *)
  val isSelfAdjoint : t * RatMat.t -> bool

  (* `eigenformDecomposition (sp, primes)` decomposes `cuspidalSubspace sp` into Hecke-irreducible eigenforms using `primes`.

     Raises: `MathError.Error` with `NotPrime`, `Domain`, or `Budget` if any prime in `primes` is invalid.

     Equivalents: Magma V2.30 H151 `Decomposition`. *)
  val eigenformDecomposition : t * IntInf.int list -> eigenform list
end
