(* Polynomial ideal theory over arbitrary `RingCtx.field_ctx` domains:
   elimination, intersection, colon/quotient, saturation, Bayer-Stillman
   Hilbert series and Hilbert polynomials, exact Krull dimension and degree,
   radical, Gianni-Trager-Zacharias (GTZ) and Shimoyama-Yokoyama (SY) primary
   decomposition, triangular decomposition, zero-dimensional varieties, and
   de Jong normalization.

   Area: Mathematics

   Equivalents: Magma `Ideal`, `EliminationIdeal`, `ColonIdeal`, `Saturation`,
   `Radical`, `PrimaryDecomposition`, `TriangularDecomposition`, `Dimension`,
   `HilbertSeries`, `HilbertPolynomial`, `Variety`, `Normalization`; Singular
   `intersect`, `quotient`, `sat`, `radical`, `primdecGTZ`, `primdecSY`,
   `dim`, `hilb`, `normal`. *)
signature POLY_IDEAL =
sig
  (* Commutative algebra resource budget matching `COMM_ALG_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxSPolys : int,
    maxMatrixRows : int,
    maxMatrixCols : int,
    maxNnz : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  (* Immutable polynomial ideal handle carrying ring, generators, and optional reduced Groebner basis witness. *)
  type 'a ideal

  (* Graded Hilbert invariants of `K[x_1, ..., x_n] / I`. *)
  type hilbert_data = {
    numerator : IntPoly.t,
    denominatorExp : int,
    hilbertPoly : RatPoly.t,
    dimension : int,
    degree : IntInf.int
  }

  (* Primary component `Q` paired with its associated prime ideal `P = sqrt(Q)`. *)
  type 'a primary_component = {
    primary : 'a ideal,
    associatedPrime : 'a ideal
  }

  (* Regular triangular set with explicit non-vanishing initials. *)
  type 'a triangular_set = {
    polys : 'a MPoly.mpoly list,
    initials : 'a MPoly.mpoly list
  }

  (* Integral closure presentation of an affine domain `K[x]/I` computed by de Jong's algorithm. *)
  type 'a normalization_result = {
    algebraSpec : MPoly.ring_spec,
    relations : 'a MPoly.mpoly list,
    embedding : 'a MPoly.mpoly vector,
    conductor : 'a ideal
  }

  (* ---- Construction and basic predicates ---- *)

  (* `fromGens fctx (r, gens)` constructs the polynomial ideal `<gens>` in `r`.

     Raises: `MathError.Error` with `RingMismatch` if generator specs disagree with `r`. *)
  val fromGens : 'a RingCtx.field_ctx -> GroebnerCtx.ring * 'a MPoly.mpoly list -> 'a ideal

  (* `fromGroebnerBasis (r, gb)` constructs an ideal certified by already-reduced Groebner basis `gb`. *)
  val fromGroebnerBasis : GroebnerCtx.ring * 'a GroebnerCtx.poly list -> 'a ideal

  (* `ringOf id` returns the underlying `GroebnerCtx.ring` of `id`. *)
  val ringOf : 'a ideal -> GroebnerCtx.ring

  (* `gens id` returns the generating polynomials of `id`. *)
  val gens : 'a ideal -> 'a MPoly.mpoly list

  (* `groebnerBasis bdg fctx id` computes and attaches the reduced Groebner basis witness of `id`.

     Equivalents: Magma `GroebnerBasis`. *)
  val groebnerBasis :
      budget -> 'a RingCtx.field_ctx -> 'a ideal
      -> ('a ideal * 'a GroebnerCtx.poly list, 'a GroebnerCtx.poly list) MathError.decision

  (* `isZero bdg fctx id` tests whether `id` is the zero ideal. *)
  val isZero : budget -> 'a RingCtx.field_ctx -> 'a ideal -> bool

  (* `isUnit bdg fctx id` tests whether `1 in id`. *)
  val isUnit : budget -> 'a RingCtx.field_ctx -> 'a ideal -> bool

  (* `isMember bdg fctx (id, f)` tests whether `f` lies in `id`. *)
  val isMember : budget -> 'a RingCtx.field_ctx -> 'a ideal * 'a MPoly.mpoly -> bool

  (* `isSubset bdg fctx (i1, i2)` tests ideal inclusion `i1 subseteq i2`. *)
  val isSubset : budget -> 'a RingCtx.field_ctx -> 'a ideal * 'a ideal -> bool

  (* `equal bdg fctx (i1, i2)` tests ideal equality `i1 = i2`. *)
  val equal : budget -> 'a RingCtx.field_ctx -> 'a ideal * 'a ideal -> bool

  (* `isHomogeneous id` tests whether all generators of `id` are homogeneous. *)
  val isHomogeneous : 'a ideal -> bool

  (* `isZeroDimensional bdg fctx id` tests whether `dim(K[x]/id) <= 0`. *)
  val isZeroDimensional : budget -> 'a RingCtx.field_ctx -> 'a ideal -> bool

  (* ---- Ideal algebra ---- *)

  (* `add fctx (i1, i2)` returns the ideal sum `i1 + i2`.

     Raises: `MathError.Error` with `RingMismatch` if rings differ. *)
  val add : 'a RingCtx.field_ctx -> 'a ideal * 'a ideal -> 'a ideal

  (* `mul fctx (i1, i2)` returns the ideal product `i1 * i2`.

     Raises: `MathError.Error` with `RingMismatch` if rings differ. *)
  val mul : 'a RingCtx.field_ctx -> 'a ideal * 'a ideal -> 'a ideal

  (* `pow fctx (id, k)` returns `id^k` for `k >= 0`.

     Raises: `MathError.Error` with `Domain` if `k < 0`. *)
  val pow : 'a RingCtx.field_ctx -> 'a ideal * int -> 'a ideal

  (* `intersect bdg fctx (i1, i2)` computes the ideal intersection `i1 cap i2` via tag-variable elimination.

     Equivalents: Magma `meet`; Singular `intersect`. *)
  val intersect :
      budget -> 'a RingCtx.field_ctx -> 'a ideal * 'a ideal
      -> ('a ideal, 'a GroebnerCtx.poly list) MathError.decision

  (* `colon bdg fctx (i1, i2)` computes the ideal quotient `(i1 : i2) = {f : f * i2 subseteq i1}`.

     Equivalents: Magma `ColonIdeal`; Singular `quotient`. *)
  val colon :
      budget -> 'a RingCtx.field_ctx -> 'a ideal * 'a ideal
      -> ('a ideal, 'a GroebnerCtx.poly list) MathError.decision

  (* `saturation bdg fctx (i1, i2)` computes `(i1 : i2^oo)` together with the minimal saturation exponent `k`.

     Equivalents: Magma `Saturation`; Singular `sat`. *)
  val saturation :
      budget -> 'a RingCtx.field_ctx -> 'a ideal * 'a ideal
      -> ('a ideal * int, 'a GroebnerCtx.poly list) MathError.decision

  (* `eliminate bdg fctx (id, elimVars)` computes the elimination ideal eliminating variable indices `elimVars`.

     Equivalents: Magma `EliminationIdeal`; Singular `eliminate`. *)
  val eliminate :
      budget -> 'a RingCtx.field_ctx -> 'a ideal * int list
      -> ('a ideal, 'a GroebnerCtx.poly list) MathError.decision

  (* `leadingIdeal bdg fctx id` computes the monomial ideal generated by leading monomials of `id`. *)
  val leadingIdeal :
      budget -> 'a RingCtx.field_ctx -> 'a ideal
      -> ('a ideal, 'a GroebnerCtx.poly list) MathError.decision

  (* ---- Dimension, Hilbert series, and degree ---- *)

  (* `hilbertData bdg fctx id` computes the Hilbert series, Hilbert polynomial, Krull dimension, and degree of `K[x]/id`.

     Equivalents: Magma `HilbertSeries`, `HilbertPolynomial`, `Dimension`, `Degree`. *)
  val hilbertData :
      budget -> 'a RingCtx.field_ctx -> 'a ideal
      -> (hilbert_data, 'a GroebnerCtx.poly list) MathError.decision

  (* `dimension bdg fctx id` computes the exact Krull dimension of `K[x]/id` (`~1` for unit ideal).

     Equivalents: Magma `Dimension`; Singular `dim`. *)
  val dimension : budget -> 'a RingCtx.field_ctx -> 'a ideal -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `independentSets bdg fctx id` returns all maximal strongly independent sets of variables modulo `id`. *)
  val independentSets :
      budget -> 'a RingCtx.field_ctx -> 'a ideal
      -> (int list list, 'a GroebnerCtx.poly list) MathError.decision

  (* ---- Radical, primary decomposition, triangular sets, variety, and normalization ---- *)

  (* `radical bdg fctx factorUni id` computes the radical ideal `sqrt(id)` (char 0 and char `p`).

     Equivalents: Magma `Radical`; Singular `radical`. *)
  val radical :
      budget -> 'a RingCtx.field_ctx
      -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
      -> 'a ideal
      -> ('a ideal, 'a GroebnerCtx.poly list) MathError.decision

  (* `primaryDecomposition bdg fctx factorUni id` computes an irredundant primary decomposition via GTZ (dim 0) and Shimoyama-Yokoyama (dim > 0).

     Equivalents: Magma `PrimaryDecomposition`; Singular `primdecGTZ`, `primdecSY`. *)
  val primaryDecomposition :
      budget -> 'a RingCtx.field_ctx
      -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
      -> 'a ideal
      -> ('a primary_component list, 'a GroebnerCtx.poly list) MathError.decision

  (* `associatedPrimes bdg fctx factorUni id` returns all associated prime ideals of `id`.

     Equivalents: Magma `AssociatedPrimes`; Singular `assPrimes`. *)
  val associatedPrimes :
      budget -> 'a RingCtx.field_ctx
      -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
      -> 'a ideal
      -> ('a ideal list, 'a GroebnerCtx.poly list) MathError.decision

  (* `isRadical bdg fctx factorUni id` tests whether `id = sqrt(id)`. *)
  val isRadical :
      budget -> 'a RingCtx.field_ctx
      -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
      -> 'a ideal -> bool

  (* `isPrime bdg fctx factorUni id` tests whether `id` is a prime ideal. *)
  val isPrime :
      budget -> 'a RingCtx.field_ctx
      -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
      -> 'a ideal -> bool

  (* `isPrimary bdg fctx factorUni id` tests whether `id` is a primary ideal. *)
  val isPrimary :
      budget -> 'a RingCtx.field_ctx
      -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
      -> 'a ideal -> bool

  (* `triangularDecomposition bdg fctx factorUni id` decomposes zero-dimensional `id` into Lazard/Kalkbrener triangular sets.

     Equivalents: Magma `TriangularDecomposition`. *)
  val triangularDecomposition :
      budget -> 'a RingCtx.field_ctx
      -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
      -> 'a ideal
      -> ('a triangular_set list, 'a GroebnerCtx.poly list) MathError.decision

  (* `variety bdg fctx factorUni id` returns all `K`-rational zeros of zero-dimensional `id`.

     Equivalents: Magma `Variety`. *)
  val variety :
      budget -> 'a RingCtx.field_ctx
      -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
      -> 'a ideal
      -> ('a vector list, 'a GroebnerCtx.poly list) MathError.decision

  (* `varietyAlgClosure bdg (ac, id)` returns all geometric zeros of zero-dimensional `id` over `AlgClosure`.

     Equivalents: Magma `Variety` over `FldAC`. *)
  val varietyAlgClosure :
      budget -> 'k AlgClosure.closure * 'k ideal
      -> ('k AlgClosure.closure * 'k AlgClosure.elt vector list, 'k GroebnerCtx.poly list) MathError.decision

  (* `normalization bdg fctx factorUni id` computes the integral closure of affine domain `K[x]/id` via de Jong's algorithm.

     Equivalents: Magma `Normalization`; Singular `normal`. *)
  val normalization :
      budget -> 'a RingCtx.field_ctx
      -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
      -> 'a ideal
      -> ('a normalization_result, 'a GroebnerCtx.poly list) MathError.decision
end
