(* Pure immutable thunk-backed univariate and multivariate lazy formal power
   series streams over any `RingCtx` or `FieldCtx` with zero hidden mutable
   caches.

   Supports on-demand exact coefficient and total-degree truncation extraction,
   ring and field arithmetic, formal differentiation and integration,
   composition, univariate and multivariate compositional reversion,
   transcendental operations (`exp`, `log`, `sqrt`), and causal recursive
   fixed-point definitions (`uFix`, `mFix`).

   Area: Mathematics

   Equivalents: Magma `LazyPowerSeriesRing`, `Evaluate`, `Coefficients`,
   `Derivative`, `Integral`, `Reversion`; SymPy formal power series. *)
signature LAZY_SERIES_CTX =
sig
  (* Pure immutable univariate lazy power series `sum_{k>=0} c_k x^k`. *)
  type 'a user

  (* Pure immutable multivariate lazy power series in `R[[x_0, ..., x_{n-1}]]`. *)
  type 'a mser

  (* ---- Univariate lazy power series ---- *)

  (* `uZero ctx` returns the zero univariate lazy series. *)
  val uZero : 'a RingCtx.ring_ctx -> 'a user

  (* `uOne ctx` returns the unit univariate lazy series `1`. *)
  val uOne : 'a RingCtx.ring_ctx -> 'a user

  (* `uConst ctx c` returns the constant lazy series `c`. *)
  val uConst : 'a RingCtx.ring_ctx -> 'a -> 'a user

  (* `uVar ctx` returns the indeterminate lazy series `x`. *)
  val uVar : 'a RingCtx.ring_ctx -> 'a user

  (* `uFromPoly ctx p` lifts polynomial `p` into a lazy series. *)
  val uFromPoly : 'a RingCtx.ring_ctx -> 'a PolyCtx.poly -> 'a user

  (* `uFromFn f` constructs a lazy series whose `k`-th coefficient is `f k` (`k >= 0`). *)
  val uFromFn : (int -> 'a) -> 'a user

  (* `uCoeff (s, k)` computes the exact coefficient of `x^k` (`k >= 0`).

     Raises: `MathError.Error` with `Domain` if `k < 0`. *)
  val uCoeff : 'a user * int -> 'a

  (* `uTruncate ctx (s, deg)` returns the exact polynomial truncation up to degree `deg` (`deg >= 0`).

     Raises: `MathError.Error` with `Domain` if `deg < 0`. *)
  val uTruncate : 'a RingCtx.ring_ctx -> 'a user * int -> 'a PolyCtx.poly

  (* `uToPowerSeries ctx (s, prec)` extracts `s + O(x^prec)` as a `PowerSeries.ser`.

     Raises: `MathError.Error` with `Domain` if `prec < 0`. *)
  val uToPowerSeries : 'a RingCtx.ring_ctx -> 'a user * int -> 'a PowerSeries.ser

  (* `uAdd ctx (a, b)` returns the lazy sum `a + b`. *)
  val uAdd : 'a RingCtx.ring_ctx -> 'a user * 'a user -> 'a user

  (* `uSub ctx (a, b)` returns the lazy difference `a - b`. *)
  val uSub : 'a RingCtx.ring_ctx -> 'a user * 'a user -> 'a user

  (* `uNeg ctx a` returns `-a`. *)
  val uNeg : 'a RingCtx.ring_ctx -> 'a user -> 'a user

  (* `uScale ctx (c, a)` returns `c * a`. *)
  val uScale : 'a RingCtx.ring_ctx -> 'a * 'a user -> 'a user

  (* `uMul ctx (a, b)` returns the lazy Cauchy product `a * b`. *)
  val uMul : 'a RingCtx.ring_ctx -> 'a user * 'a user -> 'a user

  (* `uPow ctx (a, n)` returns `a^n` for `n >= 0`.

     Raises: `MathError.Error` with `Domain` if `n < 0`. *)
  val uPow : 'a RingCtx.ring_ctx -> 'a user * int -> 'a user

  (* `uInv fctx a` returns `1 / a` (requiring nonzero constant term).

     Raises: `MathError.Error` with `DivByZero` on evaluation if constant term is zero. *)
  val uInv : 'a RingCtx.field_ctx -> 'a user -> 'a user

  (* `uDiv fctx (a, b)` returns `a / b` (requiring nonzero constant term of `b`).

     Raises: `MathError.Error` with `DivByZero` on evaluation if constant term of `b` is zero. *)
  val uDiv : 'a RingCtx.field_ctx -> 'a user * 'a user -> 'a user

  (* `uDeriv ctx a` returns the formal derivative `da/dx`. *)
  val uDeriv : 'a RingCtx.ring_ctx -> 'a user -> 'a user

  (* `uIntegral fctx a` returns the formal antiderivative `integral_0^x a(t) dt`.

     Raises: `MathError.Error` with `DivByZero` on evaluation if characteristic divides a denominator. *)
  val uIntegral : 'a RingCtx.field_ctx -> 'a user -> 'a user

  (* `uCompose fctx (f, g)` returns `f(g(x))` (requiring zero constant term of `g`).

     Raises: `MathError.Error` with `Domain` on evaluation if `g(0) <> 0`. *)
  val uCompose : 'a RingCtx.field_ctx -> 'a user * 'a user -> 'a user

  (* `uReversion fctx s` returns the compositional inverse `s^(-1)(x)` (requiring `s(0) = 0` and `s'(0) <> 0`).

     Raises: `MathError.Error` with `Domain` on evaluation if `s(0) <> 0` or `s'(0) = 0`. *)
  val uReversion : 'a RingCtx.field_ctx -> 'a user -> 'a user

  (* `uExp fctx s` returns `exp(s)` (requiring `s(0) = 0` in characteristic 0).

     Raises: `MathError.Error` with `Domain` or `DivByZero` on evaluation if invalid. *)
  val uExp : 'a RingCtx.field_ctx -> 'a user -> 'a user

  (* `uLog fctx s` returns `log(s)` (requiring `s(0) = 1` in characteristic 0).

     Raises: `MathError.Error` with `Domain` or `DivByZero` on evaluation if invalid. *)
  val uLog : 'a RingCtx.field_ctx -> 'a user -> 'a user

  (* `uSqrt fctx s` returns `sqrt(s)` (requiring `s(0) = 1` and characteristic `<> 2`).

     Raises: `MathError.Error` with `Domain` on evaluation if invalid. *)
  val uSqrt : 'a RingCtx.field_ctx -> 'a user -> 'a user

  (* `uFix ctx phi` defines the unique causal fixed-point lazy series `s = phi s` with zero mutable caches.

     Raises: `MathError.Error` with `Domain` on evaluation if `phi` is not causal. *)
  val uFix : 'a RingCtx.ring_ctx -> ('a user -> 'a user) -> 'a user

  (* ---- Multivariate lazy power series ---- *)

  (* `mZero spec` returns the zero multivariate lazy series in `spec`. *)
  val mZero : MPoly.ring_spec -> 'a mser

  (* `mOne ctx spec` returns the unit multivariate lazy series `1` in `spec`. *)
  val mOne : 'a RingCtx.ring_ctx -> MPoly.ring_spec -> 'a mser

  (* `mConst ctx (spec, c)` returns constant lazy series `c` in `spec`. *)
  val mConst : 'a RingCtx.ring_ctx -> MPoly.ring_spec * 'a -> 'a mser

  (* `mVar ctx (spec, idx)` returns the `idx`-th indeterminate lazy series `x_idx`.

     Raises: `MathError.Error` with `Domain` if `idx` is out of bounds. *)
  val mVar : 'a RingCtx.ring_ctx -> MPoly.ring_spec * int -> 'a mser

  (* `mFromMPoly ctx p` lifts multivariate polynomial `p` into a lazy series. *)
  val mFromMPoly : 'a RingCtx.ring_ctx -> 'a MPoly.mpoly -> 'a mser

  (* `mFromFn ctx (spec, f)` constructs a multivariate lazy series from monomial coefficient function `f`. *)
  val mFromFn : 'a RingCtx.ring_ctx -> MPoly.ring_spec * (MPoly.mono -> 'a) -> 'a mser

  (* `mSpec s` returns the variable descriptor of `s`. *)
  val mSpec : 'a mser -> MPoly.ring_spec

  (* `mCoeff ctx (s, m)` extracts the exact coefficient of monomial `m` in `s`.

     Raises: `MathError.Error` with `DimensionMismatch` or `Domain` if `m` is invalid. *)
  val mCoeff : 'a RingCtx.ring_ctx -> 'a mser * MPoly.mono -> 'a

  (* `mTruncate (s, totalDeg)` extracts the exact polynomial sum of all terms of total degree `<= totalDeg`.

     Raises: `MathError.Error` with `Domain` if `totalDeg < 0`. *)
  val mTruncate : 'a mser * int -> 'a MPoly.mpoly

  (* `mHomogeneousPart ctx (s, deg)` extracts the exact homogeneous component of total degree `deg`.

     Raises: `MathError.Error` with `Domain` if `deg < 0`. *)
  val mHomogeneousPart : 'a RingCtx.ring_ctx -> 'a mser * int -> 'a MPoly.mpoly

  (* `mAdd ctx (a, b)` returns `a + b`.

     Raises: `MathError.Error` with `RingMismatch` if specs differ. *)
  val mAdd : 'a RingCtx.ring_ctx -> 'a mser * 'a mser -> 'a mser

  (* `mSub ctx (a, b)` returns `a - b`.

     Raises: `MathError.Error` with `RingMismatch` if specs differ. *)
  val mSub : 'a RingCtx.ring_ctx -> 'a mser * 'a mser -> 'a mser

  (* `mNeg ctx a` returns `-a`. *)
  val mNeg : 'a RingCtx.ring_ctx -> 'a mser -> 'a mser

  (* `mScale ctx (c, a)` returns `c * a`. *)
  val mScale : 'a RingCtx.ring_ctx -> 'a * 'a mser -> 'a mser

  (* `mMul ctx (a, b)` returns the lazy multivariate product `a * b`.

     Raises: `MathError.Error` with `RingMismatch` if specs differ. *)
  val mMul : 'a RingCtx.ring_ctx -> 'a mser * 'a mser -> 'a mser

  (* `mPow ctx (a, n)` returns `a^n` for `n >= 0`.

     Raises: `MathError.Error` with `Domain` if `n < 0`. *)
  val mPow : 'a RingCtx.ring_ctx -> 'a mser * int -> 'a mser

  (* `mInv fctx a` returns `1 / a` via quadratic Newton inversion (requiring nonzero constant term).

     Raises: `MathError.Error` with `DivByZero` on evaluation if constant term is zero. *)
  val mInv : 'a RingCtx.field_ctx -> 'a mser -> 'a mser

  (* `mDiv fctx (a, b)` returns `a / b`.

     Raises: `MathError.Error` with `RingMismatch` or `DivByZero` on evaluation. *)
  val mDiv : 'a RingCtx.field_ctx -> 'a mser * 'a mser -> 'a mser

  (* `mDeriv ctx (s, varIdx)` returns the formal partial derivative `ds / dx_{varIdx}`.

     Raises: `MathError.Error` with `Domain` if `varIdx` is out of bounds. *)
  val mDeriv : 'a RingCtx.ring_ctx -> 'a mser * int -> 'a mser

  (* `mIntegral fctx (s, varIdx)` returns the formal partial integral with respect to `x_{varIdx}`.

     Raises: `MathError.Error` with `Domain` or `DivByZero` on invalid index or characteristic. *)
  val mIntegral : 'a RingCtx.field_ctx -> 'a mser * int -> 'a mser

  (* `mCompose ctx (f, gs)` substitutes multivariate series `gs` (each having zero constant term) into `f`.

     Raises: `MathError.Error` with `DimensionMismatch`, `RingMismatch`, or `Domain` on invalid inputs. *)
  val mCompose : 'a RingCtx.ring_ctx -> 'a mser * 'a mser vector -> 'a mser

  (* `mReversion fctx gs` computes the multivariate formal compositional inverse of `gs` (requiring zero constant terms and invertible Jacobian at `0`).

     Raises: `MathError.Error` with `DimensionMismatch`, `RingMismatch`, `Domain`, or `Singular` on invalid inputs. *)
  val mReversion : 'a RingCtx.field_ctx -> 'a mser vector -> 'a mser vector

  (* `mFix ctx (spec, phi)` defines the unique causal multivariate fixed-point lazy series `s = phi s` with zero mutable caches.

     Raises: `MathError.Error` with `Domain` on evaluation if `phi` is not causal. *)
  val mFix : 'a RingCtx.ring_ctx -> MPoly.ring_spec * ('a mser -> 'a mser) -> 'a mser
end
