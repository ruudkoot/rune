(* Truncated formal Puiseux series `sum c_k x^{(v+k)/e} + O(x^{(v+n)/e})` with
   normalized fractional exponents over any `RingCtx` or `FieldCtx`, supporting
   exact rational valuation, arithmetic, inversion, `n`-th roots, rational
   powers, formal calculus, composition, reversion, and Newton-Puiseux root
   extraction and factorization over `AlgClosure`.

   Area: Mathematics

   Equivalents: Magma `PuiseuxSeriesRing`, `Valuation`, `ExponentDenominator`,
   `Reversion`, `Roots`, `Factorization`; SageMath `PuiseuxSeriesRing`. *)
signature PUISEUX_SERIES_CTX =
sig
  (* Normalized truncated Puiseux series `sum c_k x^{(v+k)/e} + O(x^{(v+n)/e})`. *)
  type 'a pser

  (* ---- Construction and inspection ---- *)

  (* `zero prec` returns the zero Puiseux series `O(x^prec)` with exact rational precision `prec`. *)
  val zero : Rational.t -> 'a pser

  (* `const ctx (c, prec)` returns constant `c + O(x^prec)` (requiring `prec >= 0` when `c <> 0`). *)
  val const : 'a RingCtx.ring_ctx -> 'a * Rational.t -> 'a pser

  (* `fromPowerSeries ctx s` embeds a Laurent/power series `s in K((x))` with ramification `1`. *)
  val fromPowerSeries : 'a RingCtx.ring_ctx -> 'a PowerSeries.ser -> 'a pser

  (* `toPowerSeriesOpt ctx s` converts `s` back to `PowerSeries.ser` if `ramification s = 1`, else `NONE`. *)
  val toPowerSeriesOpt : 'a RingCtx.ring_ctx -> 'a pser -> 'a PowerSeries.ser option

  (* `fromPoly ctx (p, prec)` converts polynomial `p` to a Puiseux series truncated to `prec` significant integer-exponent terms.

     Raises: `MathError.Error` with `Domain` if `prec < 0`. *)
  val fromPoly : 'a RingCtx.ring_ctx -> 'a PolyCtx.poly * int -> 'a pser

  (* `fromTerms ctx {terms, prec}` constructs a normalized Puiseux series from `(coeff, exponent)` pairs truncated at `O(x^prec)`. *)
  val fromTerms : 'a RingCtx.ring_ctx -> {terms : ('a * Rational.t) list, prec : Rational.t} -> 'a pser

  (* `ramification s` returns the normalized positive exponent denominator `e >= 1`.

     Equivalents: Magma `ExponentDenominator`. *)
  val ramification : 'a pser -> int

  (* `valuation s` returns the exact rational valuation `v / e` of `s`.

     Equivalents: Magma `Valuation`. *)
  val valuation : 'a pser -> Rational.t

  (* `absPrec s` returns the exact rational truncation precision `(v + n) / e` of `s`. *)
  val absPrec : 'a pser -> Rational.t

  (* `relPrec s` returns the exact rational relative precision `n / e` of `s`. *)
  val relPrec : 'a pser -> Rational.t

  (* `isZero s` returns `true` iff `s` has no nonzero terms below `absPrec s`. *)
  val isZero : 'a pser -> bool

  (* `coeff ctx (s, exp)` returns the coefficient of `x^exp` (`#zero ctx` if `exp < valuation s`).

     Raises: `MathError.Error` with `Precision` if `exp >= absPrec s`. *)
  val coeff : 'a RingCtx.ring_ctx -> 'a pser * Rational.t -> 'a

  (* `toTerms ctx s` returns all nonzero `(coeff, exponent)` pairs of `s` in ascending exponent order. *)
  val toTerms : 'a RingCtx.ring_ctx -> 'a pser -> ('a * Rational.t) list

  (* `changePrec ctx (s, newPrec)` truncates `s` to `O(x^newPrec)` (requiring `newPrec <= absPrec s`).

     Raises: `MathError.Error` with `Precision` if `newPrec > absPrec s`. *)
  val changePrec : 'a RingCtx.ring_ctx -> 'a pser * Rational.t -> 'a pser

  (* `equal ctx (a, b)` tests equality of `a` and `b` up to `min (absPrec a, absPrec b)`. *)
  val equal : 'a RingCtx.ring_ctx -> 'a pser * 'a pser -> bool

  (* `toString ctx (varName, s)` formats `s` in canonical ASCII Puiseux notation. *)
  val toString : 'a RingCtx.ring_ctx -> string * 'a pser -> string

  (* ---- Arithmetic, calculus, roots, composition, and reversion ---- *)

  (* `add ctx (a, b)` returns `a + b`. *)
  val add : 'a RingCtx.ring_ctx -> 'a pser * 'a pser -> 'a pser

  (* `sub ctx (a, b)` returns `a - b`. *)
  val sub : 'a RingCtx.ring_ctx -> 'a pser * 'a pser -> 'a pser

  (* `neg ctx a` returns `-a`. *)
  val neg : 'a RingCtx.ring_ctx -> 'a pser -> 'a pser

  (* `scale ctx (c, a)` returns `c * a`. *)
  val scale : 'a RingCtx.ring_ctx -> 'a * 'a pser -> 'a pser

  (* `mul ctx (a, b)` returns `a * b`. *)
  val mul : 'a RingCtx.ring_ctx -> 'a pser * 'a pser -> 'a pser

  (* `inv ctx a` returns `1 / a` in `K{{x}}`.

     Raises: `MathError.Error` with `DivByZero` if `isZero a`. *)
  val inv : 'a RingCtx.field_ctx -> 'a pser -> 'a pser

  (* `divF ctx (a, b)` returns `a / b` in `K{{x}}`.

     Raises: `MathError.Error` with `DivByZero` if `isZero b`. *)
  val divF : 'a RingCtx.field_ctx -> 'a pser * 'a pser -> 'a pser

  (* `powInt ctx (a, k)` computes integer power `a^k` in `K{{x}}`.

     Raises: `MathError.Error` with `DivByZero` if `k < 0` and `isZero a`. *)
  val powInt : 'a RingCtx.field_ctx -> 'a pser * int -> 'a pser

  (* `nthRoot ctx rootFn (a, n)` computes `a^(1/n)` using `rootFn (lc, n)` for the leading coefficient root.

     Raises: `MathError.Error` with `Domain` or `DivByZero` if `n < 1`, `isZero a`, char divides `n`, or `rootFn` returns `NONE`. *)
  val nthRoot : 'a RingCtx.field_ctx -> ('a * int -> 'a option) -> 'a pser * int -> 'a pser

  (* `powRat ctx rootFn (a, q)` computes exact rational power `a^q` using `rootFn` for denominator roots.

     Raises: `MathError.Error` with `Domain` or `DivByZero` on invalid root or zero base with negative exponent. *)
  val powRat : 'a RingCtx.field_ctx -> ('a * int -> 'a option) -> 'a pser * Rational.t -> 'a pser

  (* `deriv ctx s` computes the formal derivative `ds/dx` in `K{{x}}`. *)
  val deriv : 'a RingCtx.field_ctx -> 'a pser -> 'a pser

  (* `intFormal ctx s` computes the formal antiderivative (requiring no `x^(-1)` term).

     Raises: `MathError.Error` with `Domain` or `DivByZero` if `s` has an `x^(-1)` term or characteristic divides an exponent. *)
  val intFormal : 'a RingCtx.field_ctx -> 'a pser -> 'a pser

  (* `compose ctx (f, g)` computes `f(g(x))` for `valuation g > 0` when `ramification f = 1` or leading coefficient of `g` is `1`.

     Raises: `MathError.Error` with `Domain` if `valuation g <= 0` or fractional root of leading coefficient is needed. *)
  val compose : 'a RingCtx.field_ctx -> 'a pser * 'a pser -> 'a pser

  (* `composeWithRoot ctx rootFn (f, g)` computes `f(g(x))` for any `valuation g > 0` using `rootFn` for fractional leading-coefficient roots.

     Raises: `MathError.Error` with `Domain` if `valuation g <= 0` or root extraction fails. *)
  val composeWithRoot : 'a RingCtx.field_ctx -> ('a * int -> 'a option) -> 'a pser * 'a pser -> 'a pser

  (* `reversion ctx rootFn s` computes the compositional inverse `s^(-1)(x)` for `valuation s > 0`.

     Raises: `MathError.Error` with `Domain` or `Precision` if `valuation s <= 0`, `isZero s`, or leading root fails.

     Equivalents: Magma `Reversion`. *)
  val reversion : 'a RingCtx.field_ctx -> ('a * int -> 'a option) -> 'a pser -> 'a pser

  (* ---- Newton-Puiseux root extraction and factorization over `AlgClosure` ---- *)

  (* `puiseuxRoots (ac, poly, precTerms)` extracts all Puiseux series roots of `poly(y)` over `AlgClosure` up to `precTerms` significant terms.

     Raises: `MathError.Error` with `Domain` or `Unsupported` if `poly` is zero, `precTerms < 1`, or wild positive-characteristic ramification occurs.

     Equivalents: Magma `Roots` over `RngSerPuis`. *)
  val puiseuxRoots :
      'k AlgClosure.closure * 'k AlgClosure.elt pser PolyCtx.poly * int
      -> 'k AlgClosure.closure * ('k AlgClosure.elt pser * int) list

  (* `factor (ac, poly, precTerms)` factors `poly(y)` over `AlgClosure` Puiseux series into `(ac', (leadCoeff, [(y - r_i, mult)]))`.

     Raises: `MathError.Error` with `Domain` or `Unsupported` on invalid inputs.

     Equivalents: Magma `Factorization` over `RngSerPuis`. *)
  val factor :
      'k AlgClosure.closure * 'k AlgClosure.elt pser PolyCtx.poly * int
      -> 'k AlgClosure.closure * ('k AlgClosure.elt pser * ('k AlgClosure.elt pser PolyCtx.poly * int) list)

  (* `fieldCtx ctx` exposes `K{{x}}` as a first-class `RingCtx.field_ctx`. *)
  val fieldCtx : 'a RingCtx.field_ctx -> 'a pser RingCtx.field_ctx
end
