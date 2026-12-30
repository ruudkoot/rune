(* Finite etale Q-algebras `A = prod_{i=1}^r K_i`, orders, fractional ideals,
   colon ideals, multiplicator rings, overorders, weak equivalence classes,
   Picard groups, ideal class monoids `ICM(O)`, and exact ideal isomorphism
   testing (Magma V2.29 Chapter H42, Stefano Marseglia's algorithms).

   Follows Rune's global row-vector convention: orders `O <= O_A = prod O_{K_i}`
   are stored as canonical `n`-by-`n` row-HNF integer lattices in the product
   integral basis, and fractional ideals as scaled row-HNF lattices in `Q^n`.

   Area: Mathematics

   Equivalents: Magma V2.30 H42 `EtaleAlgebra`, `Components`,
   `OrthogonalIdempotents`, `MaximalOrder`, `EquationOrder`, `Order`,
   `Conductor`, `Ideal`, `ColonIdeal`, `MultiplicatorRing`, `IsInvertible`,
   `IsGorenstein`, `IsBass`, `OverOrders`, `IsWeakEquivalent`,
   `WKICM`, `PicardGroup`, `ICM`, `IsIsomorphic`. *)
signature ETALE_ALG =
sig
  (* ---- Types ---- *)

  (* Finite etale Q-algebra `A = prod_{i=1}^r K_i` of total dimension `n = sum [K_i : Q]`. *)
  type t

  (* Element of `A = prod_{i=1}^r K_i`. *)
  eqtype elt

  (* Full-rank Z-order `O <= O_A = prod O_{K_i}` in canonical row-HNF basis. *)
  type order

  (* Full-rank fractional `O`-ideal `(1/den) * rowHnf` in `O_A`-basis coordinates. *)
  eqtype ideal

  (* Picard group `Pic(O)` of an order `O <= O_A` with invertible ideal representatives. *)
  type picard_data = {
    order : order,                             (* Target order `O`. *)
    group : AbelianGroup.t,                    (* Finite abelian group `Pic(O)` in ascending invariants. *)
    gens : ideal list,                         (* Invertible ideal generators aligned with `group`. *)
    elements : ideal list,                     (* Complete list of pairwise non-isomorphic invertible `O`-ideal representatives. *)
    isPrincipal : ideal -> elt option          (* Returns `SOME u` with `u in A^*` and `u * O = I` if principal, else `NONE`. *)
  }

  (* Entry of the ideal class monoid `ICM(O)` paired with its multiplicator ring. *)
  type icm_entry = {
    ideal : ideal,                             (* Representative fractional `O`-ideal `I`. *)
    multiplicatorRing : order,                 (* Multiplicator ring `S = (I : I)`. *)
    isInvertibleInOrder : bool                 (* `true` iff `I` is invertible over `O`. *)
  }

  (* Complete ideal class monoid `ICM(O)` decomposition. *)
  type icm_data = {
    order : order,                             (* Base order `O`. *)
    overorders : order list,                   (* All overorders `O <= S <= O_A`. *)
    weakClasses : ideal list,                  (* All pairwise non-weakly-equivalent ideal representatives `WKICM(O)`. *)
    classes : icm_entry list,                  (* All pairwise non-isomorphic fractional `O`-ideal classes `ICM(O)`. *)
    size : int                                 (* Exact cardinality `|ICM(O)|`. *)
  }

  (* ---- Algebra construction and inspection ---- *)

  (* `fromPoly (poly, prec)` constructs `A = Q[x]/(poly) = prod K_i` for squarefree `poly in Z[x]`.

     Raises: `MathError.Error` with `Domain` if `deg poly < 1` or `poly` is not squarefree.

     Equivalents: Magma V2.30 H42 `EtaleAlgebra`. *)
  val fromPoly : IntPoly.t * int -> t

  (* `fromRatPoly (poly, prec)` constructs `A = Q[x]/(poly)` for squarefree `poly in Q[x]`.

     Raises: `MathError.Error` with `Domain` if `deg poly < 1` or `poly` is not squarefree.

     Equivalents: Magma V2.30 H42 `EtaleAlgebra`. *)
  val fromRatPoly : RatPoly.t * int -> t

  (* `fromFields fields` constructs `A = prod_{i=1}^r K_i` from a non-empty list of number fields.

     Raises: `MathError.Error` with `Domain` if `fields` is empty.

     Equivalents: Magma V2.30 H42 `EtaleAlgebra`. *)
  val fromFields : Nf.t list -> t

  (* `dimension a` returns `dim_Q(A) = sum [K_i : Q]`. *)
  val dimension : t -> int

  (* `numComponents a` returns the number of component number fields `r`. *)
  val numComponents : t -> int

  (* `components a` returns the component number fields `[K_1, ..., K_r]`.

     Equivalents: Magma V2.30 H42 `Components`. *)
  val components : t -> Nf.t list

  (* `definingPolyOpt a` returns `SOME poly` when `a` was constructed from a defining polynomial, else `NONE`. *)
  val definingPolyOpt : t -> IntPoly.t option

  (* `idempotents a` returns the primitive orthogonal idempotents `[e_1, ..., e_r]` summing to `1_A`.

     Equivalents: Magma V2.30 H42 `OrthogonalIdempotents`. *)
  val idempotents : t -> elt list

  (* `discriminant a` returns the discriminant `prod disc(O_{K_i})` of the maximal order `O_A`. *)
  val discriminant : t -> IntInf.int

  (* ---- Element construction, conversions, and arithmetic ---- *)

  (* `zero a` returns `0_A`. *)
  val zero : t -> elt

  (* `one a` returns `1_A`. *)
  val one : t -> elt

  (* `fromInt (a, n)` embeds integer `n` diagonally into `A`. *)
  val fromInt : t * IntInf.int -> elt

  (* `fromRat (a, q)` embeds rational `q` diagonally into `A`. *)
  val fromRat : t * Rational.t -> elt

  (* `fromComponents (a, cs)` constructs an element from component `Nf.elt` values.

     Raises: `MathError.Error` with `DimensionMismatch` if component count or degrees do not match `a`. *)
  val fromComponents : t * Nf.elt list -> elt

  (* `toComponents x` extracts the component `Nf.elt` values of `x`. *)
  val toComponents : elt -> Nf.elt list

  (* `fromCoords (a, coords)` constructs an element from flattened `O_A`-basis rational coordinates of length `dimension a`.

     Raises: `MathError.Error` with `DimensionMismatch` if coordinate length differs from `dimension a`. *)
  val fromCoords : t * Rational.t vector -> elt

  (* `toCoords x` returns the flattened `O_A`-basis rational coordinates of `x`. *)
  val toCoords : elt -> Rational.t vector

  (* `primitiveEltOpt a` returns `SOME alpha` when `a` was built from a defining polynomial `f` (`alpha = x mod f`), else `NONE`. *)
  val primitiveEltOpt : t -> elt option

  (* `isZero x` returns `true` iff every component of `x` is zero. *)
  val isZero : elt -> bool

  (* `equal (x, y)` tests exact equality of two elements of `A`. *)
  val equal : elt * elt -> bool

  (* `add (a, x, y)` computes `x + y` componentwise in `A`. *)
  val add : t * elt * elt -> elt

  (* `sub (a, x, y)` computes `x - y` componentwise in `A`. *)
  val sub : t * elt * elt -> elt

  (* `neg (a, x)` computes `-x` componentwise in `A`. *)
  val neg : t * elt -> elt

  (* `scale (a, q, x)` computes `q * x` for rational scalar `q`. *)
  val scale : t * Rational.t * elt -> elt

  (* `mul (a, x, y)` computes `x * y` componentwise in `A`. *)
  val mul : t * elt * elt -> elt

  (* `isUnit x` returns `true` iff `x in A^*` (every component is nonzero). *)
  val isUnit : elt -> bool

  (* `invOpt (a, x)` returns `SOME (x^-1)` if `isUnit x`, else `NONE`. *)
  val invOpt : t * elt -> elt option

  (* `inv (a, x)` computes `x^-1` in `A^*`.

     Raises: `MathError.Error` with `DivByZero` if `x` is a zero-divisor. *)
  val inv : t * elt -> elt

  (* `pow (a, x, e)` computes `x^e` for signed integer `e`.

     Raises: `MathError.Error` with `DivByZero` if `e < 0` and `x` is not a unit. *)
  val pow : t * elt * IntInf.int -> elt

  (* `trace (a, x)` returns `Tr_{A/Q}(x) = sum_i Tr_{K_i/Q}(x_i)`. *)
  val trace : t * elt -> Rational.t

  (* `norm (a, x)` returns `N_{A/Q}(x) = prod_i N_{K_i/Q}(x_i)`. *)
  val norm : t * elt -> Rational.t

  (* `charPoly (a, x)` computes the characteristic polynomial of multiplication by `x` over `Q`. *)
  val charPoly : t * elt -> RatPoly.t

  (* `minPoly (a, x)` computes the monic minimal polynomial of `x` over `Q`. *)
  val minPoly : t * elt -> RatPoly.t

  (* `ringCtx a` exposes `A` as a first-class `RingCtx.ring_ctx`. *)
  val ringCtx : t -> elt RingCtx.ring_ctx

  (* ---- Orders in `A` ---- *)

  (* `maximalOrder a` returns the unique maximal order `O_A = prod O_{K_i}` of `A`.

     Equivalents: Magma V2.30 H42 `MaximalOrder`. *)
  val maximalOrder : t -> order

  (* `equationOrder a` returns the equation order `Z[x]/(f) <= O_A` for polynomial-constructed `a`.

     Raises: `MathError.Error` with `Domain` if `a` has no monic integral defining polynomial.

     Equivalents: Magma V2.30 H42 `EquationOrder`. *)
  val equationOrder : t -> order

  (* `orderFromGens (a, gens)` builds the smallest Z-order in `A` containing `1_A` and integral `gens`.

     Raises: `MathError.Error` with `Domain` if any element is non-integral or generated subring has rank `< dimension a`.

     Equivalents: Magma V2.30 H42 `Order`. *)
  val orderFromGens : t * elt list -> order

  (* `orderFromBasis (a, mat)` builds an order from an `n`-by-`n` rational row basis in `O_A`-coordinates.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `mat` is not a valid order basis. *)
  val orderFromBasis : t * RatMat.t -> order

  (* `isOrder (a, mat)` returns `true` iff the Z-row span of `mat` is a full-rank unital subring of `A`. *)
  val isOrder : t * RatMat.t -> bool

  (* `orderAlg ord` returns the ambient etale algebra `A`. *)
  val orderAlg : order -> t

  (* `orderBasisMat ord` returns the canonical `n`-by-`n` row-HNF matrix of `ord` inside `O_A = Z^n`. *)
  val orderBasisMat : order -> IntMat.t

  (* `orderBasis ord` returns the `Z`-basis elements of `ord` in `A`. *)
  val orderBasis : order -> elt vector

  (* `orderIndex ord` returns the finite index `[O_A : ord]`. *)
  val orderIndex : order -> IntInf.int

  (* `orderDisc ord` returns `disc(ord) = [O_A : ord]^2 * disc(O_A)`. *)
  val orderDisc : order -> IntInf.int

  (* `orderEqual (o1, o2)` tests exact equality of two orders in `A`. *)
  val orderEqual : order * order -> bool

  (* `orderSubset (o1, o2)` tests whether `o1 <= o2`. *)
  val orderSubset : order * order -> bool

  (* `orderContains (ord, x)` tests whether `x in ord`. *)
  val orderContains : order * elt -> bool

  (* `conductor ord` computes the conductor ideal `(ord : O_A)` as an `ideal`.

     Equivalents: Magma V2.30 H42 `Conductor`. *)
  val conductor : order -> ideal

  (* `traceDual ord` computes the trace-dual fractional ideal `ord^vee = {x in A : Tr(x * ord) <= Z}`.

     Equivalents: Magma V2.30 H42 `TraceDualIdeal`. *)
  val traceDual : order -> ideal

  (* `isGorenstein ord` returns `true` iff `ord` is a Gorenstein order (`traceDual ord` is invertible over `ord`).

     Equivalents: Magma V2.30 H42 `IsGorenstein`. *)
  val isGorenstein : order -> bool

  (* `isBass ord` returns `true` iff every overorder of `ord` is Gorenstein.

     Equivalents: Magma V2.30 H42 `IsBass`. *)
  val isBass : order -> bool

  (* `overorders ord` computes all overorders `S` satisfying `ord <= S <= O_A` via Hofmann-Sircana minimal overorders.

     Equivalents: Magma V2.30 H42 `OverOrders`. *)
  val overorders : order -> order list

  (* ---- Fractional ideals, weak equivalence, Picard group, ICM, and isomorphism ---- *)

  (* `orderAsIdeal ord` views `ord` as the unit fractional `ord`-ideal. *)
  val orderAsIdeal : order -> ideal

  (* `idealFromGens (ord, gens)` builds the fractional `ord`-ideal `sum_i gens_i * ord`.

     Raises: `MathError.Error` with `Domain` if the span has rank `< dimension a`.

     Equivalents: Magma V2.30 H42 `Ideal`. *)
  val idealFromGens : order * elt list -> ideal

  (* `idealFromBasis (ord, mat)` builds a fractional `ord`-ideal from a full-rank rational row basis closed under `ord`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if invalid. *)
  val idealFromBasis : order * RatMat.t -> ideal

  (* `idealToMatrix idl` returns `(rowHnf, den)` representing `(1/den) * rowHnf` in `O_A`-basis coordinates. *)
  val idealToMatrix : ideal -> IntMat.t * IntInf.int

  (* `idealEqual (i1, i2)` tests exact lattice equality of two fractional ideals. *)
  val idealEqual : ideal * ideal -> bool

  (* `idealSubset (i1, i2)` tests whether `i1 <= i2`. *)
  val idealSubset : ideal * ideal -> bool

  (* `idealContains (idl, x)` tests whether `x in idl`. *)
  val idealContains : ideal * elt -> bool

  (* `idealAdd (a, i1, i2)` computes `i1 + i2`. *)
  val idealAdd : t * ideal * ideal -> ideal

  (* `idealMul (a, i1, i2)` computes `i1 * i2`. *)
  val idealMul : t * ideal * ideal -> ideal

  (* `idealIntersect (a, i1, i2)` computes `i1 cap i2`. *)
  val idealIntersect : t * ideal * ideal -> ideal

  (* `idealScale (a, x, idl)` computes `x * idl` for unit `x in A^*`.

     Raises: `MathError.Error` with `DivByZero` if `x` is not a unit in `A`. *)
  val idealScale : t * elt * ideal -> ideal

  (* `idealIndex (i1, i2)` returns the generalized rational index `[i1 : i2]`. *)
  val idealIndex : ideal * ideal -> Rational.t

  (* `colonIdeal (a, i1, i2)` computes `(i1 : i2) = {x in A : x * i2 <= i1}`.

     Equivalents: Magma V2.30 H42 `ColonIdeal`. *)
  val colonIdeal : t * ideal * ideal -> ideal

  (* `multiplicatorRing (a, idl)` computes the multiplicator ring `(idl : idl)` as an `order`.

     Equivalents: Magma V2.30 H42 `MultiplicatorRing`. *)
  val multiplicatorRing : t * ideal -> order

  (* `isInvertible (ord, idl)` returns `true` iff `idl` is an invertible fractional `ord`-ideal (`idl * (ord : idl) = ord`).

     Equivalents: Magma V2.30 H42 `IsInvertible`. *)
  val isInvertible : order * ideal -> bool

  (* `isWeaklyEquivalent (a, i1, i2)` returns `true` iff `1_A in (i1 : i2) * (i2 : i1)`.

     Equivalents: Magma V2.30 H42 `IsWeakEquivalent`. *)
  val isWeaklyEquivalent : t * ideal * ideal -> bool

  (* `weakEquivalenceClasses ord` computes all pairwise non-weakly-equivalent fractional `ord`-ideal classes `WKICM(ord)`.

     Equivalents: Magma V2.30 H42 `WKICM`. *)
  val weakEquivalenceClasses : order -> ideal list

  (* `picardGroup ord` computes the Picard group `Pic(ord)` with exact invertible ideal representatives and principality test.

     Equivalents: Magma V2.30 H42 `PicardGroup`. *)
  val picardGroup : order -> picard_data

  (* `idealClassMonoid ord` computes the full ideal class monoid `ICM(ord)` via Marseglia's overorder and Picard decomposition.

     Equivalents: Magma V2.30 H42 `ICM`. *)
  val idealClassMonoid : order -> icm_data

  (* `isIsomorphicIdeal (ord, i1, i2)` returns `SOME alpha` with `alpha in A^*` and `alpha * i1 = i2`, or `NONE` if not isomorphic.

     Equivalents: Magma V2.30 H42 `IsIsomorphic`. *)
  val isIsomorphicIdeal : order * ideal * ideal -> elt option
end
