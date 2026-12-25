(* Univariate rational function fields `K(x)` in canonical reduced form over
   any `FieldCtx`, plus rational Pade approximation.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `t_RFRAC`, `numerator`, `denominator`, `deriv`, `eval`,
   `subst`, `bestapprPade`; FLINT `fmpz_poly_q.h`; SageMath `FractionField(K[x])`. *)
signature RAT_FUNC_CTX =
sig
  (* Reduced rational function `num / den` with monic nonzero `den` and `gcd (num, den) = 1`. *)
  type 'a rfrac

  (* `make ctx (num, den)` builds the canonical reduced fraction `num / den`.

     Raises: `MathError.Error` with `DivByZero` if `den` is zero. *)
  val make : 'a RingCtx.field_ctx -> 'a PolyCtx.poly * 'a PolyCtx.poly -> 'a rfrac

  (* `numerator f` returns the reduced numerator polynomial.

     Equivalents: PARI/GP `numerator`. *)
  val numerator : 'a rfrac -> 'a PolyCtx.poly

  (* `denominator f` returns the canonical monic denominator polynomial.

     Equivalents: PARI/GP `denominator`. *)
  val denominator : 'a rfrac -> 'a PolyCtx.poly

  (* `add ctx (a, b)` computes `a + b` in `K(x)`. *)
  val add : 'a RingCtx.field_ctx -> 'a rfrac * 'a rfrac -> 'a rfrac

  (* `sub ctx (a, b)` computes `a - b` in `K(x)`. *)
  val sub : 'a RingCtx.field_ctx -> 'a rfrac * 'a rfrac -> 'a rfrac

  (* `neg ctx a` computes `-a` in `K(x)`. *)
  val neg : 'a RingCtx.field_ctx -> 'a rfrac -> 'a rfrac

  (* `mul ctx (a, b)` computes `a * b` in `K(x)`. *)
  val mul : 'a RingCtx.field_ctx -> 'a rfrac * 'a rfrac -> 'a rfrac

  (* `inv ctx a` computes `1 / a` in `K(x)`.

     Raises: `MathError.Error` with `DivByZero` if `a` is zero. *)
  val inv : 'a RingCtx.field_ctx -> 'a rfrac -> 'a rfrac

  (* `divF ctx (a, b)` computes `a / b` in `K(x)`.

     Raises: `MathError.Error` with `DivByZero` if `b` is zero. *)
  val divF : 'a RingCtx.field_ctx -> 'a rfrac * 'a rfrac -> 'a rfrac

  (* `deriv ctx f` computes the formal derivative `f'(x)` in `K(x)`. *)
  val deriv : 'a RingCtx.field_ctx -> 'a rfrac -> 'a rfrac

  (* `eval ctx (f, v)` evaluates `f(v)` in `K`.

     Raises: `MathError.Error` with `DivByZero` if `denominator f` vanishes at `v`. *)
  val eval : 'a RingCtx.field_ctx -> 'a rfrac * 'a -> 'a

  (* `fieldCtx ctx` exposes `K(x)` as a first-class `RingCtx.field_ctx`. *)
  val fieldCtx : 'a RingCtx.field_ctx -> 'a rfrac RingCtx.field_ctx

  (* `bestApprPade {series, numDeg, denDeg}` computes the `[numDeg / denDeg]` Pade rational approximant `(P, Q)` of `series`.

     Raises: `MathError.Error` with `Domain` if degrees are negative, `Precision` if `series` is too short, or `Singular` on degenerate blocks.

     Equivalents: PARI/GP `bestapprPade`. *)
  val bestApprPade : {series : Rational.t vector, numDeg : int, denDeg : int} -> RatPoly.t * RatPoly.t
end
