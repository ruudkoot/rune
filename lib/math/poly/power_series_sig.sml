(* Formal power and Laurent series `K((x))` over any `RingCtx` or `FieldCtx`.

   Supports reversion (`serreverse`), Hadamard convolution (`serconvol`),
   Borel-Laplace transform (`serlaplace`), Taylor expansion, `exp`/`log`/`sqrt`,
   and algebraic/differential dependence detection (`seralgdep`/`serdiffdep`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `Ser`, `O`, `serprec`, `serchop`, `serreverse`,
   `serconvol`, `serlaplace`, `seralgdep`, `serdiffdep`, `taylor`, `truncate`;
   SageMath `LaurentSeriesRing`. *)
signature POWER_SERIES_CTX =
sig
  (* Truncated formal Laurent series `x^valn * sum_{k=0}^{n-1} c_k x^k + O(x^{valn + n})`. *)
  type 'a ser

  (* ---- Construction and inspection ---- *)

  (* `zero valn` returns `O(x^valn)` (zero series with precision `valn`).

     Equivalents: PARI/GP `O(x^valn)`. *)
  val zero : int -> 'a ser

  (* `fromPoly ctx (p, prec)` converts polynomial `p` to a series truncated to `prec` significant terms.

     Raises: `MathError.Error` with `Domain` if `prec < 0`.

     Equivalents: PARI/GP `Ser`. *)
  val fromPoly : 'a RingCtx.ring_ctx -> 'a PolyCtx.poly * int -> 'a ser

  (* `fromCoeffs ctx {valuation, coeffs}` constructs a normalized Laurent series from explicit valuation and coefficients. *)
  val fromCoeffs : 'a RingCtx.ring_ctx -> {valuation : int, coeffs : 'a vector} -> 'a ser

  (* `valuation s` returns the valuation `v` of `s`.

     Equivalents: PARI/GP `valuation`. *)
  val valuation : 'a ser -> int

  (* `relPrec s` returns the relative precision (number of significant terms `n`).

     Equivalents: PARI/GP `serprec`. *)
  val relPrec : 'a ser -> int

  (* `coeff ctx (s, k)` returns the coefficient of `x^k` (`#zero ctx` if `k < valuation s`).

     Raises: `MathError.Error` with `Precision` if `k >= valuation s + relPrec s`. *)
  val coeff : 'a RingCtx.ring_ctx -> 'a ser * int -> 'a

  (* `truncate ctx s` drops the `O(x^N)` remainder and returns the polynomial part (requiring `valuation s >= 0`).

     Raises: `MathError.Error` with `Domain` if `valuation s < 0`.

     Equivalents: PARI/GP `truncate`. *)
  val truncate : 'a RingCtx.ring_ctx -> 'a ser -> 'a PolyCtx.poly

  (* `chop ctx (s, minDeg)` removes all terms of degree `< minDeg` from `s`.

     Equivalents: PARI/GP `serchop`. *)
  val chop : 'a RingCtx.ring_ctx -> 'a ser * int -> 'a ser

  (* ---- Arithmetic, calculus, and series transforms ---- *)

  (* `add ctx (a, b)` returns `a + b`. *)
  val add : 'a RingCtx.ring_ctx -> 'a ser * 'a ser -> 'a ser

  (* `sub ctx (a, b)` returns `a - b`. *)
  val sub : 'a RingCtx.ring_ctx -> 'a ser * 'a ser -> 'a ser

  (* `neg ctx a` returns `-a`. *)
  val neg : 'a RingCtx.ring_ctx -> 'a ser -> 'a ser

  (* `mul ctx (a, b)` returns `a * b`. *)
  val mul : 'a RingCtx.ring_ctx -> 'a ser * 'a ser -> 'a ser

  (* `inv ctx a` returns `1 / a` in `K((x))`.

     Raises: `MathError.Error` with `DivByZero` if `a` is `O(x^v)`. *)
  val inv : 'a RingCtx.field_ctx -> 'a ser -> 'a ser

  (* `divF ctx (a, b)` returns `a / b` in `K((x))`.

     Raises: `MathError.Error` with `DivByZero` if `b` is `O(x^v)`. *)
  val divF : 'a RingCtx.field_ctx -> 'a ser * 'a ser -> 'a ser

  (* `deriv ctx s` computes the formal derivative `ds/dx`.

     Equivalents: PARI/GP `deriv`. *)
  val deriv : 'a RingCtx.ring_ctx -> 'a ser -> 'a ser

  (* `intFormal ctx s` computes the formal antiderivative (requiring no `x^(-1)` term).

     Raises: `MathError.Error` with `Domain` if `s` has a nonzero `x^(-1)` term or `DivByZero` in positive characteristic.

     Equivalents: PARI/GP `intformal`. *)
  val intFormal : 'a RingCtx.field_ctx -> 'a ser -> 'a ser

  (* `compose ctx (f, g)` computes `f(g(x))` (requiring `valuation g >= 1`).

     Raises: `MathError.Error` with `Domain` if `valuation g < 1` or `DivByZero` if `valuation f < 0` and `g` is `O(x^v)`. *)
  val compose : 'a RingCtx.field_ctx -> 'a ser * 'a ser -> 'a ser

  (* `reverse ctx s` computes the compositional inverse `s^(-1)(x)` (requiring `valuation s = 1`).

     Raises: `MathError.Error` with `Domain` if `valuation s <> 1` or `Precision` if `s` is `O(x)`.

     Equivalents: PARI/GP `serreverse`. *)
  val reverse : 'a RingCtx.field_ctx -> 'a ser -> 'a ser

  (* `convol ctx (a, b)` computes the Hadamard product `sum a_k * b_k * x^k`.

     Equivalents: PARI/GP `serconvol`. *)
  val convol : 'a RingCtx.ring_ctx -> 'a ser * 'a ser -> 'a ser

  (* `laplace ctx s` computes the formal Borel-Laplace transform `sum k! * a_k * x^k` (`valuation s >= 0`).

     Raises: `MathError.Error` with `Domain` if `valuation s < 0`.

     Equivalents: PARI/GP `serlaplace`. *)
  val laplace : 'a RingCtx.ring_ctx -> 'a ser -> 'a ser

  (* `taylor ctx (rfrac, prec)` expands rational function `rfrac` as a power/Laurent series of relative precision `prec`.

     Raises: `MathError.Error` with `Domain` if `prec < 0`.

     Equivalents: PARI/GP `taylor`. *)
  val taylor : 'a RingCtx.field_ctx -> 'a RatFunc.rfrac * int -> 'a ser

  (* `exp ctx s` computes `exp(s)` in characteristic 0 (`valuation s >= 1`, or `s_0 = 0`).

     Raises: `MathError.Error` with `Domain` if `valuation s < 1`, or `DivByZero` in positive characteristic. *)
  val exp : 'a RingCtx.field_ctx -> 'a ser -> 'a ser

  (* `log ctx s` computes `log(s)` in characteristic 0 (`valuation s = 0`, constant term `1`).

     Raises: `MathError.Error` with `Domain` if `valuation s <> 0` or constant term is not `1`, or `DivByZero` in positive characteristic. *)
  val log : 'a RingCtx.field_ctx -> 'a ser -> 'a ser

  (* `sqrt ctx s` computes `sqrt(s)` in characteristic `<> 2` (even valuation).

     Raises: `MathError.Error` with `Domain` if characteristic is `2`, valuation is odd, or leading coefficient is not a square. *)
  val sqrt : 'a RingCtx.field_ctx -> 'a ser -> 'a ser

  (* ---- Algebraic and differential relations ---- *)

  (* `algDep ctx {series, polyDeg, coeffDeg}` searches for a nonzero bivariate polynomial `P(x, y)` annihilating `series(x)`.

     Requires `deg_y P <= polyDeg` and `deg_x P <= coeffDeg`.

     Raises: `MathError.Error` with `Domain` if degrees are negative or `Precision` if `series` has too few terms.

     Equivalents: PARI/GP `seralgdep`. *)
  val algDep : 'a RingCtx.field_ctx -> {series : 'a ser, polyDeg : int, coeffDeg : int} -> 'a PolyCtx.poly vector option

  (* `diffDep ctx {series, order, coeffDeg}` searches for a linear ODE `sum_{k=0}^order P_k(x) * s^(k)(x) = 0` with `deg P_k <= coeffDeg`.

     Raises: `MathError.Error` with `Domain` if `order < 0` or `coeffDeg < 0` or `Precision` if `series` has too few terms.

     Equivalents: PARI/GP `serdiffdep`. *)
  val diffDep : 'a RingCtx.field_ctx -> {series : 'a ser, order : int, coeffDeg : int} -> 'a PolyCtx.poly vector option

  (* `valuedFieldCtx ctx` exposes `K((x))` as a `RingCtx.valued_field_ctx`. *)
  val valuedFieldCtx : 'a RingCtx.field_ctx -> 'a ser RingCtx.valued_field_ctx
end
