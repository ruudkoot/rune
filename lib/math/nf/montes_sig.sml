(* Guardia-Montes-Nart OM / Montes algorithm for prime ideal decomposition and
   `p`-maximal orders of number fields `K = Q[x]/(f)` at arbitrary primes, plus
   general non-maximal orders `O <= O_K`, conductors, colon ideals,
   multiplicator rings, invertibility, and non-maximal Picard groups.

   Constructs complete higher-order Okutsu-Montes types `(phi_k; lambda_k, psi_k)`,
   lifts local `p`-adic factors via Montes refinement and Hensel iteration,
   assembles Okutsu local integral bases into certified global maximal orders
   satisfying `disc(O_K) * [O_K : Z[alpha]]^2 = disc(f)`, and computes
   `Pic(O)` via the exact conductor sequence
   `1 -> O_K^*/O^* -> (O_K/f)^*/(O/f)^* -> Pic(O) -> Cl(O_K) -> 1`.

   Area: Mathematics

   Equivalents: Magma V2.30 H39 `MaximalOrder`, `pMaximalOrder`,
   `Decomposition`, `Order`, `Conductor`, `ColonIdeal`, `MultiplicatorRing`,
   `IsInvertible`, `PicardGroup`, `RingClassGroup`. *)
signature MONTES =
sig
  (* ---- Types ---- *)

  (* Single level `(phi_k, slope = h_k/e_k, psi_k)` of a Guardia-Montes-Nart OM type. *)
  type om_level = {
    orderLevel : int,                     (* Level index `k >= 1`. *)
    phi : IntPoly.t,                      (* Monic key polynomial `phi_k in Z[x]`. *)
    slopeNum : int,                       (* Positive numerator `h_k` of negative slope `-h_k / e_k`. *)
    slopeDen : int,                       (* Positive denominator `e_k` (`gcd (h_k, e_k) = 1`). *)
    inertiaStep : int,                    (* Degree `f_k = deg psi_k` of the residual factor. *)
    residualField : FiniteField.field,    (* Residue field `F_k` at level `k`. *)
    residualPoly : FiniteField.elt vector (* Monic irreducible residual factor `psi_k in F_k[y]`. *)
  }

  (* Complete OM representation of a single prime ideal `P | p * O_K`. *)
  type om_type = {
    prime : IntInf.int,                   (* Rational prime `p`. *)
    omOrder : int,                        (* Depth `r >= 1` of the OM tree branch. *)
    ramIndex : int,                       (* Total ramification index `e(P | p)`. *)
    inertiaDeg : int,                     (* Total inertia degree `f(P | p)`. *)
    localDeg : int,                       (* Local factor degree `e * f`. *)
    levels : om_level list,               (* Ordered OM levels `1, ..., r`. *)
    localFactorApprox : IntPoly.t,        (* Monic `p`-adic factor lift `F_P mod p^nu`. *)
    liftPrec : int,                       (* Precision exponent `nu` of `localFactorApprox`. *)
    okutsuBasis : RatPoly.t vector        (* Local Okutsu integral basis of `O_{K_P}` over `Z_p`. *)
  }

  (* Prime ideal factor produced by Montes prime decomposition over `K = Q[x]/(f)`. *)
  type prime_dec_entry = {
    omType : om_type,                     (* Complete OM type of the prime ideal. *)
    ramIndex : int,                       (* Ramification index `e(P | p)`. *)
    inertiaDeg : int,                     (* Inertia degree `f(P | p)`. *)
    norm : IntInf.int,                    (* Prime ideal norm `p^f`. *)
    twoEltGen : RatPoly.t,                (* Second generator `alpha in O_K` with `P = p*O_K + alpha*O_K`. *)
    ideal : Ideal.t option,               (* Exact `Ideal.t` when decomposed over an initialized `Nf.t`. *)
    primeIdeal : Nf.prime_ideal option    (* Matching `Nf.prime_ideal` when decomposed over an `Nf.t`. *)
  }

  (* Result of `pMaximalOrder` or global `maximalOrder` in row-basis convention. *)
  type max_order_result = {
    poly : IntPoly.t,                     (* Monic irreducible defining polynomial `f in Z[x]`. *)
    basis : RatPoly.t vector,             (* Integral `Z`-basis `[w_0, ..., w_{n-1}]` in `Q[x]`. *)
    basisMat : IntMat.t,                  (* Canonical row-HNF numerator matrix `H` in power basis (`basis = (1/den)*H`). *)
    basisDen : IntInf.int,                (* Positive common denominator `den` of `basis`. *)
    index : IntInf.int,                   (* Exact index `[O : Z[alpha]]`. *)
    disc : IntInf.int,                    (* Exact order discriminant `disc(O)`. *)
    polyDisc : IntInf.int,                (* Defining polynomial discriminant `disc(f)`. *)
    certified : bool                      (* `true` iff `disc * index^2 = polyDisc` and all prime factors verified. *)
  }

  (* General (possibly non-maximal) order `O <= O_K` in row-basis convention over `O_K`. *)
  type order

  (* Full-rank fractional `O`-ideal `(1/den) * rowHnf` in `O_K`-basis coordinates. *)
  eqtype ord_ideal

  (* Picard group `Pic(O)` of an order `O <= O_K` with exact generators and principality test. *)
  type picard_data = {
    order : order,                                          (* Target order `O`. *)
    group : AbelianGroup.t,                                 (* Finite abelian group `Pic(O)` in ascending invariants. *)
    gens : ord_ideal list,                                  (* Invertible integral `O`-ideal generators aligned with `group`. *)
    classMap : ord_ideal -> AbelianGroup.elt,               (* Maps any invertible fractional `O`-ideal to its class in `Pic(O)`. *)
    isPrincipal : ord_ideal -> Nf.elt option                (* Returns `SOME alpha` with `I = alpha * O` if principal, else `NONE`. *)
  }

  (* ---- Montes OM types, prime decomposition, and maximal orders ---- *)

  (* `omTypes (poly, p)` runs the Guardia-Montes-Nart OM algorithm on monic irreducible `poly` at prime `p`.

     Raises: `MathError.Error` with `NotPrime`, `NotIrreducible`, or `Domain` on invalid inputs.

     Equivalents: Magma V2.30 H39 `Decomposition` (Montes OM types). *)
  val omTypes : IntPoly.t * IntInf.int -> om_type list

  (* `primeDecomposition (poly, p)` computes all prime ideals above `p` in `Q[x]/(poly)` via Montes.

     Raises: `MathError.Error` with `NotPrime`, `NotIrreducible`, or `Domain` on invalid inputs.

     Equivalents: Magma V2.30 H39 `Decomposition`. *)
  val primeDecomposition : IntPoly.t * IntInf.int -> prime_dec_entry list

  (* `primeDecompositionNf (k, p)` computes Montes prime decomposition directly with `Ideal.t` and `Nf.prime_ideal` values in `k`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: Magma V2.30 H39 `Decomposition`. *)
  val primeDecompositionNf : Nf.t * IntInf.int -> prime_dec_entry list

  (* `pMaximalOrder (poly, p)` computes the exact `p`-maximal overorder of `Z[x]/(poly)` at prime `p` via Montes.

     Raises: `MathError.Error` with `NotPrime`, `NotIrreducible`, or `Domain` on invalid inputs.

     Equivalents: Magma V2.30 H39 `pMaximalOrder`. *)
  val pMaximalOrder : IntPoly.t * IntInf.int -> max_order_result

  (* `maximalOrder poly` computes the certified global maximal order `O_K` of `Q[x]/(poly)` via Montes across all primes dividing `disc(poly)`.

     Raises: `MathError.Error` with `NotIrreducible` or `Domain` on invalid `poly`.

     Equivalents: Magma V2.30 H39 `MaximalOrder`. *)
  val maximalOrder : IntPoly.t -> max_order_result

  (* ---- Non-maximal orders `O <= O_K` ---- *)

  (* `maximalOrderOfNf k` wraps the maximal order `O_K` of `k` as a `Montes.order`. *)
  val maximalOrderOfNf : Nf.t -> order

  (* `equationOrder k` returns the equation order `Z[theta] <= O_K` of `k`.

     Equivalents: Magma V2.30 H39 `EquationOrder`. *)
  val equationOrder : Nf.t -> order

  (* `suborder (k, gens)` constructs the smallest order `Z[gens] <= O_K` generated by `1` and integral `gens`.

     Raises: `MathError.Error` with `Domain` if any element is non-integral or the subring has rank `< [K : Q]`.

     Equivalents: Magma V2.30 H39 `Order`. *)
  val suborder : Nf.t * Nf.elt list -> order

  (* `orderFromBasis (k, basisMat)` constructs an order from an `n`-by-`n` integer row matrix in `O_K`-basis coordinates.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `basisMat` does not define a unital full-rank subring. *)
  val orderFromBasis : Nf.t * IntMat.t -> order

  (* `orderFromConductor (k, c)` constructs the order `Z + c * O_K` for integer `c >= 1`.

     Raises: `MathError.Error` with `Domain` if `c < 1`. *)
  val orderFromConductor : Nf.t * IntInf.int -> order

  (* `orderNf ord` returns the ambient number field `K`. *)
  val orderNf : order -> Nf.t

  (* `orderBasisMat ord` returns the canonical `n`-by-`n` row-HNF matrix of `ord` in `O_K`-basis coordinates. *)
  val orderBasisMat : order -> IntMat.t

  (* `orderBasis ord` returns the `Z`-basis elements of `ord` in `K`. *)
  val orderBasis : order -> Nf.elt vector

  (* `orderIndex ord` returns the finite index `[O_K : ord]`.

     Equivalents: Magma V2.30 H39 `Index`. *)
  val orderIndex : order -> IntInf.int

  (* `orderDisc ord` returns `disc(ord) = [O_K : ord]^2 * disc(O_K)`.

     Equivalents: Magma V2.30 H39 `Discriminant`. *)
  val orderDisc : order -> IntInf.int

  (* `orderEqual (o1, o2)` tests exact equality of two orders in the same number field. *)
  val orderEqual : order * order -> bool

  (* `orderContains (ord, x)` returns `true` iff `x` belongs to `ord`. *)
  val orderContains : order * Nf.elt -> bool

  (* `isMaximalOrder ord` returns `true` iff `orderIndex ord = 1`. *)
  val isMaximalOrder : order -> bool

  (* `conductor ord` computes the conductor ideal `f = (O : O_K)` as both an `ord_ideal` and an `Ideal.t` of `O_K`.

     Equivalents: Magma V2.30 H39 `Conductor`. *)
  val conductor : order -> {ordIdeal : ord_ideal, maxIdeal : Ideal.t}

  (* ---- Fractional ideals of non-maximal orders, colon ideals, and Picard groups ---- *)

  (* `orderAsIdeal ord` views `ord` itself as the unit fractional `ord`-ideal. *)
  val orderAsIdeal : order -> ord_ideal

  (* `ordIdealFromGens (ord, gens)` constructs the fractional `ord`-ideal generated by `gens`.

     Raises: `MathError.Error` with `Domain` if `gens` do not span a full-rank `ord`-ideal. *)
  val ordIdealFromGens : order * Nf.elt list -> ord_ideal

  (* `ordIdealFromMax (ord, idl)` contracts or views an `O_K`-ideal as an `ord`-ideal (`idl` itself as a `Z`-lattice). *)
  val ordIdealFromMax : order * Ideal.t -> ord_ideal

  (* `ordIdealToMatrix idl` returns `(rowHnf, den)` representing `(1/den) * rowHnf` in `O_K`-basis coordinates. *)
  val ordIdealToMatrix : ord_ideal -> IntMat.t * IntInf.int

  (* `ordIdealEqual (i1, i2)` tests exact equality of two fractional order ideals. *)
  val ordIdealEqual : ord_ideal * ord_ideal -> bool

  (* `ordIdealContains (idl, x)` tests whether `x in idl`. *)
  val ordIdealContains : ord_ideal * Nf.elt -> bool

  (* `ordIdealAdd (ord, i1, i2)` computes `i1 + i2`. *)
  val ordIdealAdd : order * ord_ideal * ord_ideal -> ord_ideal

  (* `ordIdealMul (ord, i1, i2)` computes `i1 * i2`. *)
  val ordIdealMul : order * ord_ideal * ord_ideal -> ord_ideal

  (* `ordIdealIntersect (ord, i1, i2)` computes `i1 cap i2`. *)
  val ordIdealIntersect : order * ord_ideal * ord_ideal -> ord_ideal

  (* `ordIdealNorm (ord, idl)` returns the rational generalized index `[ord : idl]`. *)
  val ordIdealNorm : order * ord_ideal -> Rational.t

  (* `colonIdeal (ord, i1, i2)` computes the exact colon ideal `(i1 : i2) = {x in K : x * i2 <= i1}`.

     Equivalents: Magma V2.30 H39 `ColonIdeal`. *)
  val colonIdeal : order * ord_ideal * ord_ideal -> ord_ideal

  (* `multiplicatorRing (ord, idl)` computes the multiplicator ring `(idl : idl) = {x in K : x * idl <= idl}` as an overorder of `ord`.

     Equivalents: Magma V2.30 H39 `MultiplicatorRing`. *)
  val multiplicatorRing : order * ord_ideal -> order

  (* `isInvertibleIdeal (ord, idl)` returns `true` iff `idl * (ord : idl) = ord`.

     Equivalents: Magma V2.30 H39 `IsInvertible`. *)
  val isInvertibleIdeal : order * ord_ideal -> bool

  (* `picardGroup (bnf, ord)` computes the Picard group `Pic(ord)` via the conductor exact sequence using `bnf`.

     Raises: `MathError.Error` with `RingMismatch` if `ord` does not belong to `Bnf.nf bnf`.

     Equivalents: Magma V2.30 H39 `PicardGroup`, `RingClassGroup`. *)
  val picardGroup : Bnf.t * order -> picard_data
end
