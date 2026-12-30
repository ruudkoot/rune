(* Smooth projective plane conics `a*X^2 + b*Y^2 + c*Z^2 + d*X*Y + e*X*Z + f*Y*Z = 0`
   over `Q`, finite fields `F_q` (including char `2`), number fields `K`, and
   rational function fields `K(t)`.

   Provides exact discriminants, Legendre diagonalization, Hasse-Minkowski
   local-global solubility, rational points, stereographic parametrizations
   `P^1 -> C` with verified inverses, and quaternion algebra correspondence.

   Area: Mathematics

   Equivalents: Magma V2.30 H130 `Conic`, `LegendrePolynomial`, `Discriminant`,
   `IsNonsingular`, `HasRationalPoint`, `RationalPoint`, `Parametrization`,
   `BadPrimes`, `QuaternionAlgebra`. *)
signature CONIC =
sig
  (* ---- Types ---- *)

  (* Homogeneous plane conic `a*X^2 + b*Y^2 + c*Z^2 + d*X*Y + e*X*Z + f*Y*Z = 0`. *)
  type 'a conic = {
    a : 'a,  (* Coefficient of `X^2`. *)
    b : 'a,  (* Coefficient of `Y^2`. *)
    c : 'a,  (* Coefficient of `Z^2`. *)
    d : 'a,  (* Coefficient of `X*Y`. *)
    e : 'a,  (* Coefficient of `X*Z`. *)
    f : 'a   (* Coefficient of `Y*Z`. *)
  }

  (* Projective point `(X : Y : Z)` in `P^2` with at least one nonzero coordinate. *)
  type 'a point = 'a * 'a * 'a

  (* Diagonal Legendre model `a*u^2 + b*v^2 + c*w^2 = 0` with coordinate matrices. *)
  type 'a legendre_model = {
    a : 'a,                (* Diagonal coefficient of `u^2`. *)
    b : 'a,                (* Diagonal coefficient of `v^2`. *)
    c : 'a,                (* Diagonal coefficient of `w^2`. *)
    toConic : 'a MatCtx.mat,   (* `3x3` matrix mapping Legendre `(u, v, w)` to conic `(X, Y, Z)`. *)
    fromConic : 'a MatCtx.mat  (* Inverse `3x3` matrix mapping conic `(X, Y, Z)` to `(u, v, w)`. *)
  }

  (* Stereographic isomorphism `P^1 -> C` given by binary quadratic forms `(X, Y, Z)` in `(s, t)`. *)
  type 'a parametrization = {
    basePoint : 'a point,       (* Base point `P_0` on `C` used for projection. *)
    xPoly : 'a * 'a * 'a,       (* Quadratic `(c2, c1, c0)` for `X(s, t) = c2*s^2 + c1*s*t + c0*t^2`. *)
    yPoly : 'a * 'a * 'a,       (* Quadratic `(c2, c1, c0)` for `Y(s, t) = c2*s^2 + c1*s*t + c0*t^2`. *)
    zPoly : 'a * 'a * 'a,       (* Quadratic `(c2, c1, c0)` for `Z(s, t) = c2*s^2 + c1*s*t + c0*t^2`. *)
    invS : 'a * 'a * 'a,        (* Linear form `(l0, l1, l2)` giving `s` for points distinct from `P_0`. *)
    invT : 'a * 'a * 'a,        (* Linear form `(m0, m1, m2)` giving `t` for points distinct from `P_0`. *)
    baseParam : 'a * 'a         (* Parameter `(s_0, t_0)` in `P^1` mapping to `P_0`. *)
  }

  (* Quaternion algebra `(a, b)_K` corresponding to a smooth conic in characteristic not `2`. *)
  type 'a quat_algebra = {
    a : 'a,  (* First Hilbert symbol parameter `a` with `i^2 = a`. *)
    b : 'a   (* Second Hilbert symbol parameter `b` with `j^2 = b`. *)
  }

  (* Ramified places of a conic over `Q`: finite primes and infinite real place flag. *)
  type bad_primes_q = {
    finitePrimes : IntInf.int list,  (* Ascending primes `p` where the conic is locally anisotropic. *)
    atInfinity : bool                (* True iff the conic has no real points over `R`. *)
  }

  (* Ramified places of a conic over a number field `K`: finite prime ideals and real place indices. *)
  type bad_primes_nf = {
    finitePrimes : Nf.prime_ideal list,  (* Prime ideals `pr` where the conic is locally anisotropic. *)
    realPlaces : int list                (* 0-based real embedding indices where the conic is anisotropic. *)
  }

  (* ---- Construction, evaluation, and universal invariants ---- *)

  (* `make (a, b, c, d, e, f)` builds the conic `a*X^2 + b*Y^2 + c*Z^2 + d*X*Y + e*X*Z + f*Y*Z = 0`.

     Equivalents: Magma V2.30 H130 `Conic`. *)
  val make : 'a * 'a * 'a * 'a * 'a * 'a -> 'a conic

  (* `fromDiagonal (zero, a, b, c)` builds the diagonal conic `a*X^2 + b*Y^2 + c*Z^2 = 0`. *)
  val fromDiagonal : 'a * 'a * 'a * 'a -> 'a conic

  (* `eval ctx (c, pt)` evaluates the quadratic form of `c` at projective coordinates `pt`. *)
  val eval : 'a RingCtx.field_ctx -> 'a conic * 'a point -> 'a

  (* `isOnConic ctx (c, pt)` returns `true` iff `pt` is nonzero and satisfies `c`. *)
  val isOnConic : 'a RingCtx.field_ctx -> 'a conic * 'a point -> bool

  (* `pointsEqual ctx (p, q)` tests projective equality of points `p` and `q` in `P^2`. *)
  val pointsEqual : 'a RingCtx.field_ctx -> 'a point * 'a point -> bool

  (* `discriminant ctx c` computes `4*a*b*c + d*e*f - a*f^2 - b*e^2 - c*d^2`, valid in every characteristic including `2`.

     Equivalents: Magma V2.30 H130 `Discriminant`. *)
  val discriminant : 'a RingCtx.field_ctx -> 'a conic -> 'a

  (* `isNonsingular ctx c` returns `true` iff `c` is smooth (`discriminant ctx c <> 0`).

     Equivalents: Magma V2.30 H130 `IsNonsingular`. *)
  val isNonsingular : 'a RingCtx.field_ctx -> 'a conic -> bool

  (* `transform ctx (c, m)` returns the pullback conic `Q'(u) = Q(m * u)` for `3x3` matrix `m`.

     Raises: `MathError.Error` with `DimensionMismatch` if `m` is not `3x3`. *)
  val transform : 'a RingCtx.field_ctx -> 'a conic * 'a MatCtx.mat -> 'a conic

  (* `legendreModel ctx c` diagonalizes smooth conic `c` into `a*u^2 + b*v^2 + c*w^2 = 0` in characteristic not `2`.

     Raises: `MathError.Error` with `Unsupported` in char `2`, or `Singular` if `c` is singular.

     Equivalents: Magma V2.30 H130 `LegendrePolynomial`. *)
  val legendreModel : 'a RingCtx.field_ctx -> 'a conic -> 'a legendre_model

  (* `quaternionAlgebra ctx c` returns the Hilbert quaternion algebra `(a, b)_K` split iff `c` has a `K`-point.

     Raises: `MathError.Error` with `Unsupported` in char `2`, or `Singular` if `c` is singular.

     Equivalents: Magma V2.30 H130 `QuaternionAlgebra`. *)
  val quaternionAlgebra : 'a RingCtx.field_ctx -> 'a conic -> 'a quat_algebra

  (* ---- Stereographic parametrization `P^1 -> C` ---- *)

  (* `parametrization ctx (c, pt)` constructs a birational isomorphism `P^1 -> C` from base point `pt` in any characteristic.

     Raises: `MathError.Error` with `Singular` if `c` is singular or `Domain` if `pt` does not lie on `c`.

     Equivalents: Magma V2.30 H130 `Parametrization`. *)
  val parametrization : 'a RingCtx.field_ctx -> 'a conic * 'a point -> 'a parametrization

  (* `applyParam ctx (par, (s, t))` evaluates parametrization `par` at `(s : t)` in `P^1`. *)
  val applyParam : 'a RingCtx.field_ctx -> 'a parametrization * ('a * 'a) -> 'a point

  (* `invertParam ctx (par, pt)` computes the exact preimage `(s : t)` in `P^1` of point `pt` on `C`. *)
  val invertParam : 'a RingCtx.field_ctx -> 'a parametrization * 'a point -> 'a * 'a

  (* ---- Conics over `Q` ---- *)

  (* `badPrimesQ c` returns all finite primes and real place where smooth conic `c / Q` is locally anisotropic.

     Raises: `MathError.Error` with `Singular` if `c` is singular.

     Equivalents: Magma V2.30 H130 `BadPrimes`. *)
  val badPrimesQ : Rational.t conic -> bad_primes_q

  (* `hasRationalPointQ c` decides whether smooth conic `c / Q` has a rational point via exact Hasse-Minkowski.

     Raises: `MathError.Error` with `Singular` if `c` is singular.

     Equivalents: Magma V2.30 H130 `HasRationalPoint`. *)
  val hasRationalPointQ : Rational.t conic -> bool

  (* `rationalPointQ c` finds a rational point on `c / Q` via Simon's solver, or `NONE` if locally obstructed.

     Raises: `MathError.Error` with `Singular` if `c` is singular.

     Equivalents: Magma V2.30 H130 `RationalPoint`. *)
  val rationalPointQ : Rational.t conic -> Rational.t point option

  (* ---- Conics over finite fields `F_q` (all characteristics including `2`) ---- *)

  (* `hasRationalPointFf (ff, c)` tests whether smooth conic `c / F_q` has a rational point (always `true` by Chevalley-Warning).

     Raises: `MathError.Error` with `Singular` if `c` is singular.

     Equivalents: Magma V2.30 H130 `HasRationalPoint`. *)
  val hasRationalPointFf : FiniteField.field * FiniteField.elt conic -> bool

  (* `rationalPointFf (ff, c)` finds an `F_q`-rational point on smooth conic `c` in any characteristic including `2`.

     Raises: `MathError.Error` with `Singular` if `c` is singular.

     Equivalents: Magma V2.30 H130 `RationalPoint`. *)
  val rationalPointFf : FiniteField.field * FiniteField.elt conic -> FiniteField.elt point

  (* ---- Conics over number fields `K` ---- *)

  (* `badPrimesNf (k, c)` returns all finite prime ideals and real places where smooth conic `c / K` is locally anisotropic.

     Raises: `MathError.Error` with `Singular` if `c` is singular.

     Equivalents: Magma V2.30 H130 `BadPrimes`. *)
  val badPrimesNf : Nf.t * Nf.elt conic -> bad_primes_nf

  (* `hasRationalPointNf (k, c)` decides whether smooth conic `c / K` has a `K`-point via Hasse-Minkowski local Hilbert symbols.

     Raises: `MathError.Error` with `Singular` if `c` is singular.

     Equivalents: Magma V2.30 H130 `HasRationalPoint`. *)
  val hasRationalPointNf : Nf.t * Nf.elt conic -> bool

  (* `rationalPointNf (k, c)` finds a `K`-rational point on smooth conic `c / K` via Cremona-Rusin lattice descent, or `NONE`.

     Raises: `MathError.Error` with `Singular` if `c` is singular.

     Equivalents: Magma V2.30 H130 `RationalPoint`. *)
  val rationalPointNf : Nf.t * Nf.elt conic -> Nf.elt point option

  (* ---- Conics over rational function fields `K(t)` ---- *)

  (* `hasRationalPointFunFf (ff, kt, c)` decides solubility of smooth conic `c` over `F_q(t)` via exact local Hilbert symbols.

     Raises: `MathError.Error` with `Singular` if `c` is singular.

     Equivalents: Magma V2.30 H130 `HasRationalPoint`. *)
  val hasRationalPointFunFf :
      FiniteField.field * FiniteField.elt RatFunField.uni_field * FiniteField.elt RatFunField.uni_elt conic -> bool

  (* `rationalPointFunFf (ff, kt, c)` finds a rational point on smooth conic `c` over `F_q(t)` via Cremona-van Hoeij `F_q[t]` lattice reduction.

     Raises: `MathError.Error` with `Singular` if `c` is singular.

     Equivalents: Magma V2.30 H130 `RationalPoint`. *)
  val rationalPointFunFf :
      FiniteField.field * FiniteField.elt RatFunField.uni_field * FiniteField.elt RatFunField.uni_elt conic
      -> FiniteField.elt RatFunField.uni_elt point option

  (* `rationalPointFunQ (qt, c)` finds a rational point on smooth conic `c` over `Q(t)` via Cremona-van Hoeij `Q[t]` lattice reduction, or `NONE`.

     Raises: `MathError.Error` with `Singular` if `c` is singular.

     Equivalents: Magma V2.30 H130 `RationalPoint`. *)
  val rationalPointFunQ :
      Rational.t RatFunField.uni_field * Rational.t RatFunField.uni_elt conic
      -> Rational.t RatFunField.uni_elt point option
end
