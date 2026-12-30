(* Unramified extensions `Q_{p^f}` (Conway lifts from `FiniteField`) and
   totally ramified Eisenstein extensions of `Q_p` / `Q_{p^f}` with exact
   fixed- and free-precision arithmetic, Teichmuller lifts, Frobenius,
   norm/trace/minPoly, Hensel roots/factorization, local CFT, and `RingCtx`
   adapters.

   Area: Mathematics

   Equivalents: Magma V2.30 H49 `pAdicField`, `UnramifiedExtension`,
   `TotallyRamifiedExtension`, `UniformizingElement`, `ResidueClassField`,
   `TeichmullerLift`, `FrobeniusImage`, `Norm`, `Trace`, `MinimalPolynomial`,
   `Roots`, `Factorization`, `HilbertSymbol`, `NormEquation`. *)
signature PADIC_EXT =
sig
  (* ---- Types ---- *)

  (* Precision tracking mode in uniformizer (`pi`) digits. *)
  datatype prec_mode =
      FixedPrec of int  (* Fixed precision cap `N >= 1` in uniformizer digits. *)
    | FreePrec of int   (* Free precision with default `N >= 1` for exact embeddings. *)

  (* Handle for a standard local field tower `Q_p <= K_ur <= L`. *)
  type ext

  (* Truncated element of a local extension `L` with exact uniformizer valuation and relative precision. *)
  eqtype elt

  (* Result of evaluating the local Artin reciprocity map `theta_L(x)` on `x in Q_p^*`. *)
  type artin_symbol = {
    isTrivial : bool,                  (* `true` iff `x` lies in `N_{L/Q_p}(L^x)`. *)
    frobExp : int,                     (* Frobenius exponent `v_p(x) mod f` on `K_ur / Q_p`. *)
    rootOfUnity : elt,                 (* Kummer root-of-unity factor on `pi` when `L` is tame Kummer, else `1`. *)
    applyOpt : (elt -> elt) option     (* Explicit automorphism action on `L` for abelian unramified, quadratic, and Kummer-tame extensions. *)
  }

  (* ---- Field construction and structure ---- *)

  (* `baseField (p, mode)` constructs the base local field `Q_p` under precision mode `mode`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Precision` if precision is `< 1`.

     Equivalents: Magma V2.30 H49 `pAdicField`. *)
  val baseField : IntInf.int * prec_mode -> ext

  (* `unramified (p, f, mode)` constructs the unramified extension `Q_{p^f}` via the lifted Conway polynomial of `FiniteField.init (p, f)`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime, `Domain` if `f < 1`, or `Precision` if precision is `< 1`.

     Equivalents: Magma V2.30 H49 `UnramifiedExtension`. *)
  val unramified : IntInf.int * int * prec_mode -> ext

  (* `unramifiedFromPoly (p, poly, mode)` constructs an unramified extension of `Q_p` from monic `poly` irreducible modulo `p`.

     Raises: `MathError.Error` with `NotPrime`, `NotIrreducible`, `Domain`, or `Precision`.

     Equivalents: Magma V2.30 H49 `UnramifiedExtension`. *)
  val unramifiedFromPoly : IntInf.int * IntPoly.t * prec_mode -> ext

  (* `totallyRamified (base, eisenPoly)` constructs a totally ramified extension `base[pi]/(eisenPoly)` from a monic Eisenstein integer polynomial.

     Raises: `MathError.Error` with `Domain` if `base` is already ramified or `eisenPoly` is not monic Eisenstein at `prime base`.

     Equivalents: Magma V2.30 H49 `TotallyRamifiedExtension`. *)
  val totallyRamified : ext * IntPoly.t -> ext

  (* `totallyRamifiedOver (base, eisenPoly)` constructs `base[pi]/(eisenPoly)` from a monic Eisenstein polynomial with coefficients in unramified `base`.

     Raises: `MathError.Error` with `Domain` if `base` is already ramified or `eisenPoly` is not monic Eisenstein.

     Equivalents: Magma V2.30 H49 `TotallyRamifiedExtension`. *)
  val totallyRamifiedOver : ext * elt PolyCtx.poly -> ext

  (* `prime k` returns the residue characteristic prime `p` of `k`. *)
  val prime : ext -> IntInf.int

  (* `ramIndex k` returns the ramification index `e = [k : K_ur]`.

     Equivalents: Magma V2.30 H49 `RamificationIndex`. *)
  val ramIndex : ext -> int

  (* `inertiaDeg k` returns the inertia degree `f = [K_ur : Q_p]`.

     Equivalents: Magma V2.30 H49 `InertiaDegree`. *)
  val inertiaDeg : ext -> int

  (* `degree k` returns the absolute degree `e * f = [k : Q_p]`.

     Equivalents: Magma V2.30 H49 `Degree`. *)
  val degree : ext -> int

  (* `precMode k` returns the precision tracking mode of `k`. *)
  val precMode : ext -> prec_mode

  (* `defaultPrec k` returns the default precision in uniformizer digits of `k`. *)
  val defaultPrec : ext -> int

  (* `unramPoly k` returns the monic integer polynomial defining the maximal unramified subfield `K_ur / Q_p`. *)
  val unramPoly : ext -> IntPoly.t

  (* `unramSubfield k` returns the handle for the maximal unramified subextension `K_ur / Q_p` of `k`. *)
  val unramSubfield : ext -> ext

  (* `eisensteinPoly k` returns the monic Eisenstein polynomial defining `k / K_ur` with coefficients in `K_ur`. *)
  val eisensteinPoly : ext -> elt PolyCtx.poly

  (* `residueField k` returns the residue finite field `O_k / (pi) = F_{p^f}`.

     Equivalents: Magma V2.30 H49 `ResidueClassField`. *)
  val residueField : ext -> FiniteField.field

  (* `uniformizer k` returns the canonical uniformizer `pi` of `k` (`p` when unramified).

     Equivalents: Magma V2.30 H49 `UniformizingElement`. *)
  val uniformizer : ext -> elt

  (* `unramGen k` returns the canonical generator `t` of the maximal unramified subextension `K_ur <= k`. *)
  val unramGen : ext -> elt

  (* `discVal k` returns the exact `p`-adic valuation `v_p(Disc(k / Q_p))` of the field discriminant. *)
  val discVal : ext -> int

  (* `differentVal k` returns the exact `pi`-adic valuation `v_k(D_{k / Q_p})` of the different ideal. *)
  val differentVal : ext -> int

  (* ---- Element construction and inspection ---- *)

  (* `zero (k, valn)` returns zero `O(pi^valn)` in `k`. *)
  val zero : ext * int -> elt

  (* `one k` returns `1` at `defaultPrec k` in `k`. *)
  val one : ext -> elt

  (* `fromInt (k, n)` embeds integer `n` into `k` at `defaultPrec k`. *)
  val fromInt : ext * IntInf.int -> elt

  (* `fromIntPrec (k, n, relPrec)` embeds integer `n` into `k` with `relPrec >= 1` uniformizer digits.

     Raises: `MathError.Error` with `Precision` if `relPrec < 1`. *)
  val fromIntPrec : ext * IntInf.int * int -> elt

  (* `fromRat (k, r)` embeds exact rational `r` into `k` at `defaultPrec k`. *)
  val fromRat : ext * Rational.t -> elt

  (* `fromRatPrec (k, r, relPrec)` embeds exact rational `r` into `k` with `relPrec >= 1` uniformizer digits.

     Raises: `MathError.Error` with `Precision` if `relPrec < 1`. *)
  val fromRatPrec : ext * Rational.t * int -> elt

  (* `fromPadic (k, x)` embeds `x in Q_p` into `k` scaling valuation and precision by `ramIndex k`. *)
  val fromPadic : ext * Padic.t -> elt

  (* `embedFromUnram (k, x)` embeds an element `x` of `unramSubfield k` into `k`.

     Raises: `MathError.Error` with `RingMismatch` if `x` has incompatible coordinates. *)
  val embedFromUnram : ext * elt -> elt

  (* `fromTowerCoeffs (k, coeffs, relPrec)` builds `sum_{i=0}^{e-1} (sum_{j=0}^{f-1} coeffs[i][j] * t^j) * pi^i` at `relPrec` uniformizer digits.

     Raises: `MathError.Error` with `DimensionMismatch` or `Precision` on invalid shape or precision. *)
  val fromTowerCoeffs : ext * IntInf.int vector vector * int -> elt

  (* `toUnitCoeffs (k, x)` returns the canonical `e`-by-`f` integer coefficient matrix of the unit part of `x` (all zeros if `isZero x`). *)
  val toUnitCoeffs : ext * elt -> IntInf.int vector vector

  (* `isZero x` returns `true` iff `x` represents `O(pi^v)`. *)
  val isZero : elt -> bool

  (* `valuation x` returns the exact uniformizer valuation `v_k(x)` (exponent `v` for `O(pi^v)`).

     Equivalents: Magma V2.30 H49 `Valuation`. *)
  val valuation : elt -> int

  (* `ratValuation (k, x)` returns the normalized `Q_p`-valuation `v_p(x) = v_k(x) / e`. *)
  val ratValuation : ext * elt -> Rational.t

  (* `relPrec x` returns the number of significant uniformizer digits (`0` for zero).

     Equivalents: Magma V2.30 H49 `RelativePrecision`. *)
  val relPrec : elt -> int

  (* `absPrec x` returns `valuation x + relPrec x`.

     Equivalents: Magma V2.30 H49 `AbsolutePrecision`. *)
  val absPrec : elt -> int

  (* `changePrec (k, x, newRelPrec)` truncates or zero-extends `x` to `newRelPrec >= 0` uniformizer digits.

     Raises: `MathError.Error` with `Precision` if `newRelPrec < 0`.

     Equivalents: Magma V2.30 H49 `ChangePrecision`. *)
  val changePrec : ext * elt * int -> elt

  (* `equalToPrec (k, a, b, targetAbs)` returns `true` iff `valuation (sub (k, a, b)) >= targetAbs`. *)
  val equalToPrec : ext * elt * elt * int -> bool

  (* ---- Field arithmetic ---- *)

  (* `add (k, a, b)` computes `a + b` in `k`. *)
  val add : ext * elt * elt -> elt

  (* `sub (k, a, b)` computes `a - b` in `k`. *)
  val sub : ext * elt * elt -> elt

  (* `neg (k, a)` computes `-a` in `k`. *)
  val neg : ext * elt -> elt

  (* `mul (k, a, b)` computes `a * b` in `k`. *)
  val mul : ext * elt * elt -> elt

  (* `inv (k, a)` computes `a^-1` in `k` via quadratic Hensel lifting.

     Raises: `MathError.Error` with `DivByZero` if `isZero a`. *)
  val inv : ext * elt -> elt

  (* `divF (k, a, b)` computes `a / b` in `k`.

     Raises: `MathError.Error` with `DivByZero` if `isZero b`. *)
  val divF : ext * elt * elt -> elt

  (* `pow (k, a, n)` computes `a^n` for signed integer `n`.

     Raises: `MathError.Error` with `DivByZero` if `isZero a` and `n < 0`. *)
  val pow : ext * elt * IntInf.int -> elt

  (* `sqrtOpt (k, a)` returns `SOME s` with `s^2 = a` in `k`, or `NONE` if `a` is not a square in `k`.

     Equivalents: Magma V2.30 H49 `SquareRoot`, `IsSquare`. *)
  val sqrtOpt : ext * elt -> elt option

  (* ---- Residue projection, Teichmuller lift, Frobenius, norm, trace, and minPoly ---- *)

  (* `reduceToResidue (k, x)` projects an integral element `x` (`valuation x >= 0`) to `residueField k`.

     Raises: `MathError.Error` with `Domain` if `valuation x < 0`.

     Equivalents: Magma V2.30 H49 `ResidueClassField`. *)
  val reduceToResidue : ext * elt -> FiniteField.elt

  (* `liftFromResidue (k, r)` lifts a residue field element `r` into `O_k` at `defaultPrec k`. *)
  val liftFromResidue : ext * FiniteField.elt -> elt

  (* `teichmuller (k, x)` computes the unique `(p^f - 1)`-st root of unity (or `0`) in `O_k` congruent to `x` modulo `pi`.

     Raises: `MathError.Error` with `Domain` if `valuation x < 0`.

     Equivalents: Magma V2.30 H49 `TeichmullerLift`. *)
  val teichmuller : ext * elt -> elt

  (* `frobenius (k, x, m)` applies the `m`-th power of the canonical Frobenius lift on unramified `k` (or ramified `k` with `Q_p`-defined Eisenstein polynomial).

     Raises: `MathError.Error` with `Domain` if `k` is ramified with a non-Frobenius-invariant Eisenstein polynomial.

     Equivalents: Magma V2.30 H49 `FrobeniusImage`. *)
  val frobenius : ext * elt * int -> elt

  (* `norm (k, x)` computes the absolute norm `N_{k / Q_p}(x)` in `Q_p`.

     Equivalents: Magma V2.30 H49 `Norm`. *)
  val norm : ext * elt -> Padic.t

  (* `trace (k, x)` computes the absolute trace `Tr_{k / Q_p}(x)` in `Q_p`.

     Equivalents: Magma V2.30 H49 `Trace`. *)
  val trace : ext * elt -> Padic.t

  (* `charPoly (k, x)` computes the monic characteristic polynomial of `x` over `Q_p`.

     Equivalents: Magma V2.30 H49 `CharacteristicPolynomial`. *)
  val charPoly : ext * elt -> Padic.t PolyCtx.poly

  (* `minPoly (k, x)` computes the monic minimal polynomial of `x` over `Q_p`.

     Equivalents: Magma V2.30 H49 `MinimalPolynomial`. *)
  val minPoly : ext * elt -> Padic.t PolyCtx.poly

  (* ---- Polynomial roots and factorization over `k[x]` ---- *)

  (* `evalPoly (k, poly, x)` evaluates `poly(x)` in `k` via Horner's rule. *)
  val evalPoly : ext * elt PolyCtx.poly * elt -> elt

  (* `roots (k, poly)` computes all roots of `poly` in `k` with multiplicities via Panayi Newton-polygon descent and Hensel lifting.

     Raises: `MathError.Error` with `Domain` if `poly` is zero.

     Equivalents: Magma V2.30 H49 `Roots`. *)
  val roots : ext * elt PolyCtx.poly -> (elt * int) list

  (* `factor (k, poly)` factors `poly` over `k[x]` into `(leadCoeff, [(monicIrred, mult)])` via Newton-polygon splitting, Hensel lifting, and Trager norm reduction.

     Raises: `MathError.Error` with `Domain` if `poly` is zero.

     Equivalents: Magma V2.30 H49 `Factorization`. *)
  val factor : ext * elt PolyCtx.poly -> elt * (elt PolyCtx.poly * int) list

  (* ---- Local Class Field Theory ---- *)

  (* `hilbertSymbol (k, a, b)` computes the exact quadratic Hilbert symbol `(a, b)_k` in `{~1, 1}` over any local field `k / Q_p` (including `p = 2`).

     Raises: `MathError.Error` with `DivByZero` if `isZero a` or `isZero b`.

     Equivalents: Magma V2.30 H49 `HilbertSymbol`. *)
  val hilbertSymbol : ext * elt * elt -> int

  (* `tameHilbertSymbol (k, a, b, m)` computes the `m`-th power tame Hilbert symbol `(a, b)_{k, m}` in `mu_m(k)` when `m | (p^f - 1)`.

     Raises: `MathError.Error` with `DivByZero` if `a` or `b` is zero, or `Domain` if `m < 1` or `m` does not divide `p^f - 1`. *)
  val tameHilbertSymbol : ext * elt * elt * int -> elt

  (* `isLocalNorm (k, x)` returns `true` iff `x in Q_p^x` lies in the norm group `N_{k / Q_p}(k^x)`.

     Raises: `MathError.Error` with `DivByZero` if `Padic.isZero x`.

     Equivalents: Magma V2.30 H49 `IsLocalNorm`, `NormEquation`. *)
  val isLocalNorm : ext * Padic.t -> bool

  (* `normGroupIndex k` returns the exact local CFT norm index `[Q_p^x : N_{k / Q_p}(k^x)] = [k^ab : Q_p]`. *)
  val normGroupIndex : ext -> int

  (* `localConductor k` returns the exact conductor exponent `c >= 0` of `k^ab / Q_p` (smallest `c` with `1 + p^c Z_p <= N_{k / Q_p}(k^x)`). *)
  val localConductor : ext -> int

  (* `localArtinSymbol (k, x)` evaluates the local Artin reciprocity symbol `theta_k(x)` for `x in Q_p^*`.

     Raises: `MathError.Error` with `DivByZero` if `Padic.isZero x`. *)
  val localArtinSymbol : ext * Padic.t -> artin_symbol

  (* ---- Formatting and RingCtx / ValRing adapters ---- *)

  (* `toString (k, x)` formats `x` in readable ASCII `pi`-adic notation. *)
  val toString : ext * elt -> string

  (* `fieldCtx k` exposes `k` as a first-class `RingCtx.field_ctx`. *)
  val fieldCtx : ext -> elt RingCtx.field_ctx

  (* `valuedFieldCtx k` exposes `k` as a first-class `RingCtx.valued_field_ctx`. *)
  val valuedFieldCtx : ext -> elt RingCtx.valued_field_ctx

  (* `valRingDivRem (k, a, b)` computes Euclidean `(q, r)` in the valuation ring `O_k` with `a = q * b + r` and `r = 0` or `v_k(r) < v_k(b)`.

     Raises: `MathError.Error` with `Domain` if `a` or `b` is not integral, or `DivByZero` if `isZero b`.

     Equivalents: Magma V2.30 H49 `ValuationRing`. *)
  val valRingDivRem : ext * elt * elt -> elt * elt

  (* `valRingEuclideanCtx k` exposes the valuation ring `O_k` as a first-class `RingCtx.euclidean_ctx`.

     Equivalents: Magma V2.30 H49 `ValuationRing`, `IntegerRing`. *)
  val valRingEuclideanCtx : ext -> elt RingCtx.euclidean_ctx
end
