(* Cremona / Gunnells-Yasaki Bianchi modular forms over imaginary quadratic
   fields via hyperbolic 3-space polyhedral tessellations and M-symbols:
   cusps, relative and cuspidal homology, Euclidean continued-fraction Hecke
   operators `T_p`, Atkin-Lehner involutions `W_p`, and newform splitting.

   Area: Mathematics

   Equivalents: Magma V2.30 H150 `BianchiCuspForms`, `Dimension`, `Cusps`,
   `HeckeOperator`, `AtkinLehnerOperator`, `NewformDecomposition`. *)
signature BIANCHI_MF =
sig
  (* ---- Types ---- *)

  (* Space of weight-2 Bianchi modular symbols and cuspidal homology `S_2(Gamma_0(level))` over an imaginary quadratic field. *)
  type t

  (* Hecke-irreducible cuspidal Bianchi newform eigenspace with exact eigenvalues and minimal polynomials. *)
  type newform = {
    dimension : int,                              (* Dimension `[Q(f) : Q]` of the Galois-conjugate Bianchi eigenform orbit. *)
    basis : RatMat.t,                             (* Row-basis matrix spanning the eigenspace inside cuspidal homology. *)
    eigenvalue : Ideal.t -> Rational.t option,    (* Returns `SOME a_p` when rational (`dimension = 1` or scalar), else `NONE`. *)
    minPoly : Ideal.t -> RatPoly.t                (* Exact monic minimal polynomial of `T_p` over `Q` on the eigenspace. *)
  }

  (* ---- Construction ---- *)

  (* `bianchiSpace {disc, level, weight, budget}` constructs weight-`weight` Bianchi modular symbols over `Q(sqrt(disc))`.

     Supports all five norm-Euclidean imaginary quadratic fundamental discriminants `disc in {~3, ~4, ~7, ~8, ~11}`
     with exact hyperbolic 3-space ideal polyhedral tessellation relations (tetrahedra, octahedra, prisms, and hexagons)
     for `weight = 2`.

     Raises: `MathError.Error` with `Domain`, `Budget`, or `Unsupported` on invalid discriminant, level, weight, or budget.

     Equivalents: Magma V2.30 H150 `BianchiCuspForms`. *)
  val bianchiSpace : {
    disc : IntInf.int,
    level : Ideal.t,
    weight : int,
    budget : MathBudget.t
  } -> t

  (* `fromField {field, level, weight, budget}` constructs Bianchi modular symbols directly from an imaginary quadratic `Nf.t`.

     Raises: `MathError.Error` with `Domain`, `Budget`, or `Unsupported` if `field` is not a supported imaginary quadratic field.

     Equivalents: Magma V2.30 H150 `BianchiCuspForms`. *)
  val fromField : {
    field : Nf.t,
    level : Ideal.t,
    weight : int,
    budget : MathBudget.t
  } -> t

  (* ---- Invariants and cusps ---- *)

  (* `field sp` returns the imaginary quadratic base number field `K` of `sp`. *)
  val field : t -> Nf.t

  (* `discriminant sp` returns the negative fundamental discriminant `D < 0` of `field sp`. *)
  val discriminant : t -> IntInf.int

  (* `level sp` returns the level ideal `N` of `sp`. *)
  val level : t -> Ideal.t

  (* `weight sp` returns the modular weight (`2`) of `sp`. *)
  val weight : t -> int

  (* `cusps sp` returns inequivalent cusp representatives of `Gamma_0(N) \ P^1(K)` (`NONE` denotes `oo`).

     Equivalents: Magma V2.30 H150 `Cusps`. *)
  val cusps : t -> Nf.elt option list

  (* `cuspCount sp` returns the exact number of inequivalent cusps of `Gamma_0(N)` in `P^1(K)`. *)
  val cuspCount : t -> int

  (* `homologyDim sp` returns `dim_Q H_1(Gamma_0(N) \ H_3^*, cusps; Q)` (relative Bianchi modular symbol dimension). *)
  val homologyDim : t -> int

  (* `cuspidalDimension sp` returns `dim_Q S_2(Gamma_0(N)) = dim_Q H_1^{cusp}(Gamma_0(N) \ H_3, Q)`.

     Equivalents: Magma V2.30 H150 `Dimension`. *)
  val cuspidalDimension : t -> int

  (* ---- Hecke operators, Atkin-Lehner, and newform decomposition ---- *)

  (* `heckeOperator (sp, primeIdeal)` computes the exact Hecke operator `T_p` on cuspidal homology `S_2(Gamma_0(N))`.

     Uses exact Euclidean continued-fraction reduction of Cremona-Heilbronn coset actions in `O_K`.

     Raises: `MathError.Error` with `NotPrime` if `primeIdeal` is not prime, or `Domain` if it divides `level`.

     Equivalents: Magma V2.30 H150 `HeckeOperator`. *)
  val heckeOperator : t * Ideal.t -> RatMat.t

  (* `atkinLehner (sp, primeIdeal)` computes the exact Atkin-Lehner involution `W_{p^e}` on `S_2(Gamma_0(N))` for `p^e || level`.

     Raises: `MathError.Error` with `NotPrime` if `primeIdeal` is not prime, or `Domain` if it does not divide `level`.

     Equivalents: Magma V2.30 H150 `AtkinLehnerOperator`. *)
  val atkinLehner : t * Ideal.t -> RatMat.t

  (* `newformDecomposition (sp, primes)` decomposes `S_2(Gamma_0(N))` into Hecke-irreducible eigenspaces using `primes`.

     Raises: `MathError.Error` with `NotPrime` or `Domain` if any ideal in `primes` is not a good prime ideal.

     Equivalents: Magma V2.30 H150 `NewformDecomposition`. *)
  val newformDecomposition : t * Ideal.t list -> newform list
end
