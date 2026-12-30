(* Finite and infinite orders of algebraic function fields `F = K(x)[y]/(f)`:
   equation orders `K[x][y_int]` and `K[1/x][y_oo]`, maximal orders via Round-2
   and Montes enlargement over `K[x]` and `K[1/x]`, integral bases,
   discriminants, indices, fractional ideals in canonical `K[t]` row-HNF,
   prime ideal decomposition, differents, and `RingCtx.dedekind_ctx` adapters.

   Area: Mathematics

   Equivalents: Magma V2.30 H46 `EquationOrderFinite`,
   `EquationOrderInfinite`, `MaximalOrderFinite`, `MaximalOrderInfinite`,
   `Basis`, `Discriminant`, `Index`, `Different`, `Ideal`, `Factorization`,
   `Decomposition`, `Valuation`, `Norm`. *)
signature FUN_ORDER =
sig
  (* ---- Types ---- *)

  (* Handle for a finite (`K[x]`) or infinite (`K[1/x]`) order of `F`. *)
  type 'a order

  (* Nonzero fractional ideal of an order stored in canonical `K[t]` row-HNF. *)
  type 'a ideal

  (* Prime ideal factor of `p(t) * O` in a maximal order `O`. *)
  type 'a prime_factor = {
    ideal : 'a ideal,                     (* Prime ideal `P` of `O`. *)
    basePoly : 'a PolyCtx.poly,           (* Monic irreducible `p(t)` below `P` (`u` for infinite). *)
    ramIndex : int,                       (* Ramification index `e(P | p)`. *)
    inertiaDeg : int,                     (* Inertia degree `f(P | p) = [O/P : K[t]/(p)]`. *)
    uniformizer : 'a AlgFunField.elt,     (* Local uniformizer `pi in P \ P^2`. *)
    antiUniformizer : 'a AlgFunField.elt  (* Element `tau in P^-1 \ O` with `v_P(tau) = -1`. *)
  }

  (* ---- Order construction ---- *)

  (* `equationOrderFinite f` returns the finite equation order `K[x][y_int]` of `f`.

     Equivalents: Magma V2.30 H46 `EquationOrderFinite`. *)
  val equationOrderFinite : 'a AlgFunField.field -> 'a order

  (* `equationOrderInfinite f` returns the infinite equation order `K[1/x][y_oo]` of `f`.

     Equivalents: Magma V2.30 H46 `EquationOrderInfinite`. *)
  val equationOrderInfinite : 'a AlgFunField.field -> 'a order

  (* `maximalOrderFinite f` computes the finite maximal order `O_{F,fin}` over `K[x]` via Round-2.

     Raises: `MathError.Error` with `Unsupported` or `Budget` if `f` is inseparable, lacks a required factorizer, or exceeds iteration budget.

     Equivalents: Magma V2.30 H46 `MaximalOrderFinite`. *)
  val maximalOrderFinite : 'a AlgFunField.field -> 'a order

  (* `maximalOrderInfinite f` computes the infinite maximal order `O_{F,oo}` over `K[1/x]` localized at `1/x = 0` via Round-2.

     Raises: `MathError.Error` with `Unsupported` or `Budget` if `f` is inseparable or exceeds iteration budget.

     Equivalents: Magma V2.30 H46 `MaximalOrderInfinite`. *)
  val maximalOrderInfinite : 'a AlgFunField.field -> 'a order

  (* `pMaximalOrder (ord, p)` enlarges `ord` to a `p`-maximal order at monic irreducible `p(t)` via Round-2.

     Raises: `MathError.Error` with `Domain`, `Unsupported`, or `Budget` on invalid `p` or budget exhaustion. *)
  val pMaximalOrder : 'a order * 'a PolyCtx.poly -> 'a order

  (* ---- Order inspection and coordinates ---- *)

  (* `field ord` returns the parent algebraic function field of `ord`. *)
  val field : 'a order -> 'a AlgFunField.field

  (* `isInfinite ord` returns `true` iff `ord` is an infinite order over `K[1/x]`. *)
  val isInfinite : 'a order -> bool

  (* `isMaximal ord` returns `true` iff `ord` is certified maximal (locally at `1/x = 0` for infinite orders). *)
  val isMaximal : 'a order -> bool

  (* `degree ord` returns the `K[t]`-rank `[F : K(x)]` of `ord`. *)
  val degree : 'a order -> int

  (* `basis ord` returns the `K[t]`-basis elements `w_0, ..., w_{n-1}` of `ord` in `F`.

     Equivalents: Magma V2.30 H46 `Basis`. *)
  val basis : 'a order -> 'a AlgFunField.elt vector

  (* `basisMatrix ord` returns the `n`-by-`n` matrix over `K(t)` expressing `basis ord` in the equation-order power basis.

     Equivalents: Magma V2.30 H46 `BasisMatrix`. *)
  val basisMatrix : 'a order -> 'a RatFunc.rfrac MatCtx.mat

  (* `basisMatrixInv ord` returns the inverse of `basisMatrix ord` over `K(t)`. *)
  val basisMatrixInv : 'a order -> 'a RatFunc.rfrac MatCtx.mat

  (* `discriminant ord` returns the discriminant polynomial `Disc(ord / K[t])` in `K[t]`.

     Equivalents: Magma V2.30 H46 `Discriminant`. *)
  val discriminant : 'a order -> 'a PolyCtx.poly

  (* `index ord` returns the monic index polynomial `[ord : ord_eq]` in `K[t]`.

     Equivalents: Magma V2.30 H46 `Index`. *)
  val index : 'a order -> 'a PolyCtx.poly

  (* `toOrderCoords (ord, a)` expresses `a in F` as coordinates in `basis ord` over `K(t)` (`t = x` or `t = 1/x`). *)
  val toOrderCoords : 'a order * 'a AlgFunField.elt -> 'a RatFunc.rfrac vector

  (* `fromOrderCoords (ord, cs)` reconstructs `sum cs[i] * w_i` in `F` from `K(t)`-coordinates `cs`.

     Raises: `MathError.Error` with `DimensionMismatch` if length of `cs` differs from `degree ord`. *)
  val fromOrderCoords : 'a order * 'a RatFunc.rfrac vector -> 'a AlgFunField.elt

  (* `isIntegral (ord, a)` tests whether `a` belongs to `ord` (locally at `1/x = 0` for infinite orders). *)
  val isIntegral : 'a order * 'a AlgFunField.elt -> bool

  (* `codifferent ord` returns the dual fractional ideal `O^vee = {a in F : Tr(a * O) <= K[t]}`.

     Equivalents: Magma V2.30 H46 `Codifferent`. *)
  val codifferent : 'a order -> 'a ideal

  (* `different ord` returns the different ideal `D(O / K[t]) = (O^vee)^-1` of maximal `ord`.

     Equivalents: Magma V2.30 H46 `Different`. *)
  val different : 'a order -> 'a ideal

  (* ---- Fractional ideals and prime decomposition ---- *)

  (* `idealOrder idl` returns the parent order of `idl`. *)
  val idealOrder : 'a ideal -> 'a order

  (* `oneIdeal ord` returns the unit ideal `1 * ord`. *)
  val oneIdeal : 'a order -> 'a ideal

  (* `principalIdeal (ord, a)` constructs the principal fractional ideal `a * ord`.

     Raises: `MathError.Error` with `Domain` if `a = 0`. *)
  val principalIdeal : 'a order * 'a AlgFunField.elt -> 'a ideal

  (* `idealFromGens (ord, gens)` constructs the fractional ideal `sum g_i * ord` generated by `gens`.

     Raises: `MathError.Error` with `Domain` if all generators are zero.

     Equivalents: Magma V2.30 H46 `Ideal`. *)
  val idealFromGens : 'a order * 'a AlgFunField.elt list -> 'a ideal

  (* `idealFromHnf (ord, h, den)` builds the fractional ideal whose `K[t]`-basis is `(1 / den) * h` in `basis ord`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Singular` on invalid matrix or denominator. *)
  val idealFromHnf : 'a order * 'a PolyCtx.poly MatCtx.mat * 'a PolyCtx.poly -> 'a ideal

  (* `idealHnf idl` returns the canonical `n`-by-`n` numerator row-HNF matrix over `K[t]` of `idl`. *)
  val idealHnf : 'a ideal -> 'a PolyCtx.poly MatCtx.mat

  (* `idealDenom idl` returns the canonical monic denominator polynomial `d(t)` of `idl`. *)
  val idealDenom : 'a ideal -> 'a PolyCtx.poly

  (* `idealBasis idl` returns the `K[t]`-basis elements of `idl` in `F`. *)
  val idealBasis : 'a ideal -> 'a AlgFunField.elt vector

  (* `idealEqual (i1, i2)` tests exact equality of fractional ideals `i1` and `i2`. *)
  val idealEqual : 'a ideal * 'a ideal -> bool

  (* `idealCompare (i1, i2)` returns a canonical total ordering on fractional ideals of the same order. *)
  val idealCompare : 'a ideal * 'a ideal -> General.order

  (* `idealIsIntegral idl` tests whether `idl <= idealOrder idl`. *)
  val idealIsIntegral : 'a ideal -> bool

  (* `idealContains (idl, a)` tests whether `a in idl`. *)
  val idealContains : 'a ideal * 'a AlgFunField.elt -> bool

  (* `idealSubset (i1, i2)` tests whether `i1 <= i2`. *)
  val idealSubset : 'a ideal * 'a ideal -> bool

  (* `idealAdd (i1, i2)` computes the ideal sum `i1 + i2`. *)
  val idealAdd : 'a ideal * 'a ideal -> 'a ideal

  (* `idealIntersect (i1, i2)` computes the ideal intersection `i1 cap i2`. *)
  val idealIntersect : 'a ideal * 'a ideal -> 'a ideal

  (* `idealMul (i1, i2)` computes the ideal product `i1 * i2`. *)
  val idealMul : 'a ideal * 'a ideal -> 'a ideal

  (* `idealPow (idl, e)` computes `idl^e` for signed integer exponent `e`. *)
  val idealPow : 'a ideal * int -> 'a ideal

  (* `idealInv idl` computes the inverse fractional ideal `idl^-1 = (O : idl)` of `idl`. *)
  val idealInv : 'a ideal -> 'a ideal

  (* `idealDiv (i1, i2)` computes the ideal quotient `i1 * i2^-1`. *)
  val idealDiv : 'a ideal * 'a ideal -> 'a ideal

  (* `idealColon (i1, i2)` computes the colon ideal `(i1 : i2) = {a in F : a * i2 <= i1}`. *)
  val idealColon : 'a ideal * 'a ideal -> 'a ideal

  (* `idealNorm idl` returns the canonical norm `N(idl)` in `K(t)`.

     Equivalents: Magma V2.30 H46 `Norm`. *)
  val idealNorm : 'a ideal -> 'a RatFunc.rfrac

  (* `decomposePrime (ord, p)` decomposes `p(t) * ord` into prime ideal factors of maximal `ord`.

     Raises: `MathError.Error` with `Domain`, `NotIrreducible`, or `Unsupported` on invalid `p` or non-maximal `ord`.

     Equivalents: Magma V2.30 H46 `Decomposition`. *)
  val decomposePrime : 'a order * 'a PolyCtx.poly -> 'a prime_factor list

  (* `idealFactor idl` completely factors nonzero fractional ideal `idl` of a maximal order into prime powers.

     Equivalents: Magma V2.30 H46 `Factorization`. *)
  val idealFactor : 'a ideal -> ('a prime_factor * int) list

  (* `valuationAtPrime (pf, a)` computes the exact discrete valuation `v_P(a)` of nonzero `a in F`.

     Raises: `MathError.Error` with `DivByZero` if `a = 0`.

     Equivalents: Magma V2.30 H46 `Valuation`. *)
  val valuationAtPrime : 'a prime_factor * 'a AlgFunField.elt -> int

  (* `idealValuationAtPrime (pf, idl)` computes the exact valuation `v_P(idl)`. *)
  val idealValuationAtPrime : 'a prime_factor * 'a ideal -> int

  (* `dedekindCtx ord` exposes maximal order `ord` as a first-class `RingCtx.dedekind_ctx`. *)
  val dedekindCtx : 'a order -> ('a AlgFunField.elt, 'a ideal) RingCtx.dedekind_ctx
end
