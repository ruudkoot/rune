(* Dense univariate polynomials over `Q` (`Rational.t`) forming a Euclidean
   domain with Lagrange interpolation, formal integration/summation, half-GCD,
   and exact `Z[x]` primitive-part conversions.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `Pol`, `divrem`, `gcd`, `gcdext`, `halfgcd`,
   `intformal`, `sumformal`, `polinterpolate`, `polfromroots`, `numerator`,
   `denominator`; FLINT `fmpq_poly.h`; SageMath `QQ[x]`. *)
signature RAT_POLY =
sig
  (* Dense univariate rational polynomial `sum_{k=0}^d c_k x^k`. *)
  eqtype t

  (* ---- Construction and inspection ---- *)

  (* Zero polynomial. *)
  val zero : t

  (* Constant polynomial `1`. *)
  val one : t

  (* Indeterminate polynomial `x`. *)
  val x : t

  (* `const c` constructs the constant rational polynomial `c`. *)
  val const : Rational.t -> t

  (* `fromCoeffs cs` constructs a canonical polynomial from ascending rational coefficients. *)
  val fromCoeffs : Rational.t vector -> t

  (* `fromIntPoly p` embeds `IntPoly.t` into `Q[x]`. *)
  val fromIntPoly : IntPoly.t -> t

  (* `toCoeffs p` returns ascending coefficients (empty for `zero`). *)
  val toCoeffs : t -> Rational.t vector

  (* `clearDenom p` returns `(prim, denom)` with `p = (1/denom) * prim`, `denom > 0`, `prim in Z[x]`.

     Equivalents: PARI/GP `numerator`, `denominator`, `content`. *)
  val clearDenom : t -> IntPoly.t * IntInf.int

  (* `isZero p` tests `p = zero`. *)
  val isZero : t -> bool

  (* `degree p` returns `deg p` (`~1` for `zero`). *)
  val degree : t -> int

  (* `lead p` returns the leading coefficient (`Rational.zero` for `zero`). *)
  val lead : t -> Rational.t

  (* `coeff (p, k)` returns coefficient `c_k`. *)
  val coeff : t * int -> Rational.t

  (* `makeMonic p` divides nonzero `p` by `lead p`. *)
  val makeMonic : t -> t

  (* ---- Euclidean arithmetic ---- *)

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `sub (a, b)` returns `a - b`. *)
  val sub : t * t -> t

  (* `neg a` returns `-a`. *)
  val neg : t -> t

  (* `scale (c, a)` returns `c * a`. *)
  val scale : Rational.t * t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `pow (a, n)` returns `a^n` (`n >= 0`). *)
  val pow : t * int -> t

  (* `divRem (a, b)` returns `(q, r)` with `a = q * b + r`, `deg r < deg b`.

     Raises: `MathError.Error` with `DivByZero` if `isZero b`. *)
  val divRem : t * t -> t * t

  (* `gcd (a, b)` returns the canonical monic GCD of `a` and `b`. *)
  val gcd : t * t -> t

  (* `gcdExt (a, b)` returns `{g, u, v}` with `u * a + v * b = g = gcd (a, b)`. *)
  val gcdExt : t * t -> {g : t, u : t, v : t}

  (* `halfGcd (a, b)` performs one half-GCD step on `(a, b)` in `Q[x]`.

     Equivalents: PARI/GP `halfgcd`. *)
  val halfGcd : t * t -> {m00 : t, m01 : t, m10 : t, m11 : t, a : t, b : t}

  (* `lcm (a, b)` returns the monic LCM of `a` and `b`. *)
  val lcm : t * t -> t

  (* `resultant (a, b)` computes `Res(a, b)` in `Q`. *)
  val resultant : t * t -> Rational.t

  (* `disc p` computes `Disc(p)` in `Q`. *)
  val disc : t -> Rational.t

  (* ---- Calculus, interpolation, and evaluation ---- *)

  (* `deriv p` computes `p'`. *)
  val deriv : t -> t

  (* `derivN (p, k)` computes `p^(k)`. *)
  val derivN : t * int -> t

  (* `intFormal p` computes the formal antiderivative `integral_0^x p(t) dt`.

     Equivalents: PARI/GP `intformal`; FLINT `fmpq_poly_integral`. *)
  val intFormal : t -> t

  (* `sumFormal p` computes the polynomial `S(x)` satisfying `S(n) - S(n - 1) = p(n)` with `S(0) = 0`.

     Equivalents: PARI/GP `sumformal`. *)
  val sumFormal : t -> t

  (* `eval (p, v)` evaluates `p(v)` at rational `v`. *)
  val eval : t * Rational.t -> Rational.t

  (* `subst (p, q)` computes `p(q(x))`. *)
  val subst : t * t -> t

  (* `interpolate (xs, ys)` computes the unique Lagrange interpolating polynomial of degree `< n` through `(xs_i, ys_i)`.

     Raises: `MathError.Error` with `Domain` if lengths differ or `xs` has duplicates.

     Equivalents: PARI/GP `polinterpolate`. *)
  val interpolate : Rational.t vector * Rational.t vector -> t

  (* `fromRoots rs` returns `prod (x - r_i)`.

     Equivalents: PARI/GP `polfromroots`. *)
  val fromRoots : Rational.t list -> t

  (* `toString (varName, p)` formats `p` in canonical ASCII notation. *)
  val toString : string * t -> string

  (* `euclideanCtx` exposes `Q[x]` as a first-class `RingCtx.euclidean_ctx`. *)
  val euclideanCtx : t RingCtx.euclidean_ctx
end
