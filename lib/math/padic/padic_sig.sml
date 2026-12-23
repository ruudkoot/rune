(* Arbitrary-precision p-adic numbers `Q_p`, Teichmuller lifts, and p-adic
   elementary and Morita Gamma functions.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `O(p^e)`, `padicprec`, `valuation`, `lift`, `liftint`,
   `teichmuller`, `exp`, `log`, `sqrt`, `sqrtn`, `gamma`, `lngamma`; FLINT
   `padic.h`; SageMath `Qp`. *)
signature PADIC =
sig
  (* ---- Types ---- *)

  (* Handle for the p-adic field `Q_p` at prime `p`. *)
  type field

  (* Truncated p-adic number `p^v * (u + O(p^e))` (`u in [1, p^e)` coprime to `p`) or zero `O(p^v)`. *)
  eqtype t

  (* ---- Field and element construction ---- *)

  (* `makeField p` constructs the p-adic field handle `Q_p` for prime `p`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime. *)
  val makeField : IntInf.int -> field

  (* `prime f` returns the prime `p` of `f`. *)
  val prime : field -> IntInf.int

  (* `zero (f, valn)` constructs p-adic zero `O(p^valn)`.

     Equivalents: PARI/GP `O(p^valn)`. *)
  val zero : field * int -> t

  (* `fromInt (f, n, relPrec)` embeds integer `n` into `Q_p` with `relPrec >= 1` significant p-adic digits.

     Raises: `MathError.Error` with `Precision` if `relPrec < 1`. *)
  val fromInt : field * IntInf.int * int -> t

  (* `fromRat (f, r, relPrec)` embeds exact rational `r` into `Q_p` with `relPrec >= 1` significant digits.

     Raises: `MathError.Error` with `Precision` if `relPrec < 1`. *)
  val fromRat : field * Rational.t * int -> t

  (* `valuation x` returns `v_p(x)` (the exponent of `O(p^v)` for zero).

     Equivalents: PARI/GP `valuation`. *)
  val valuation : t -> int

  (* `relPrec x` returns the number of significant p-adic digits (`0` for `O(p^v)`).

     Equivalents: PARI/GP `padicprec`. *)
  val relPrec : t -> int

  (* `isZero x` returns `true` iff `x` represents `O(p^v)`. *)
  val isZero : t -> bool

  (* `lift (f, x)` returns a rational approximation `r` agreeing with `x` to its precision.

     Equivalents: PARI/GP `lift`, `liftint`. *)
  val lift : field * t -> Rational.t

  (* `changePrec (f, x, newRelPrec)` truncates or extends `x` to `newRelPrec` digits.

     Raises: `MathError.Error` with `Precision` if `newRelPrec < 0`. *)
  val changePrec : field * t * int -> t

  (* ---- Arithmetic ---- *)

  (* `add (f, a, b)` computes `a + b` in `Q_p`. *)
  val add : field * t * t -> t

  (* `sub (f, a, b)` computes `a - b` in `Q_p`. *)
  val sub : field * t * t -> t

  (* `neg (f, a)` computes `-a` in `Q_p`. *)
  val neg : field * t -> t

  (* `mul (f, a, b)` computes `a * b` in `Q_p`. *)
  val mul : field * t * t -> t

  (* `inv (f, a)` computes `a^-1` in `Q_p`.

     Raises: `MathError.Error` with `DivByZero` if `isZero a`. *)
  val inv : field * t -> t

  (* `divF (f, a, b)` computes `a / b` in `Q_p`.

     Raises: `MathError.Error` with `DivByZero` if `isZero b`. *)
  val divF : field * t * t -> t

  (* `pow (f, a, n)` computes `a^n` for signed integer `n`.

     Raises: `MathError.Error` with `DivByZero` if `isZero a` and `n < 0`. *)
  val pow : field * t * IntInf.int -> t

  (* ---- p-adic roots, Teichmuller lifts, and transcendental functions ---- *)

  (* `sqrtOpt (f, a)` returns `SOME s` with `s^2 = a` in `Q_p`, or `NONE` if `a` is not a square in `Q_p`.

     Equivalents: PARI/GP `sqrt`; FLINT `padic_sqrt`. *)
  val sqrtOpt : field * t -> t option

  (* `sqrtnOpt (f, a, n)` returns `SOME r` with `r^n = a` in `Q_p`, or `NONE` if no `n`-th root exists.

     Raises: `MathError.Error` with `Domain` if `n = 0`.

     Equivalents: PARI/GP `sqrtn`. *)
  val sqrtnOpt : field * t * int -> t option

  (* `teichmuller (f, a)` computes the `(p-1)`-st root of unity in `Z_p` congruent to unit `a` mod `p` (or `+/- 1` for `p = 2`).

     Equivalents: PARI/GP `teichmuller`; FLINT `padic_teichmuller`. *)
  val teichmuller : field * t -> t

  (* `exp (f, a)` computes the p-adic exponential `exp_p(a)` on its convergence disk (`v_p(a) > 1/(p-1)`).

     Raises: `MathError.Error` with `Domain` if outside the convergence disk.

     Equivalents: PARI/GP `exp`; FLINT `padic_exp`. *)
  val exp : field * t -> t

  (* `log (f, a)` computes the Iwasawa p-adic logarithm `log_p(a)` (with `log_p(p) = 0`).

     Raises: `MathError.Error` with `Domain` if `isZero a`.

     Equivalents: PARI/GP `log`; FLINT `padic_log`. *)
  val log : field * t -> t

  (* `gamma (f, a)` computes Morita's p-adic Gamma function `Gamma_p(a)` for `a in Z_p`.

     Raises: `MathError.Error` with `Domain` if `valuation a < 0`.

     Equivalents: PARI/GP `gamma`. *)
  val gamma : field * t -> t

  (* `lnGamma (f, a)` computes `log_p(Gamma_p(a))` / Diamond's p-adic log-gamma function.

     Equivalents: PARI/GP `lngamma`. *)
  val lnGamma : field * t -> t

  (* `toString (f, x)` formats `x` as `c_0 + c_1*p + ... + O(p^N)`. *)
  val toString : field * t -> string

  (* `valuedFieldCtx (f, defaultPrec)` exposes `Q_p` as a `RingCtx.valued_field_ctx`.

     Raises: `MathError.Error` with `Precision` if `defaultPrec < 1`. *)
  val valuedFieldCtx : field * int -> t RingCtx.valued_field_ctx
end
