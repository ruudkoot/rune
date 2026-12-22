(* Dense univariate polynomials over `Z` (`IntInf.int`) with Karatsuba/Kronecker
   multiplication, subresultant PRS, half-GCD, resultants, discriminants,
   Hensel lifting, and symbolic calculus.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `Pol`, `Polrev`, `poldegree`, `pollead`, `polcoef`,
   `content`, `deriv`, `derivn`, `intformal`, `sumformal`, `eval`, `subst`,
   `substpol`, `polresultant`, `polresultantext`, `bezoutres`, `poldisc`,
   `poldiscfactors`, `poldiscreduced`, `polsylvestermatrix`, `polsym`,
   `polrecip`, `poltomonic`, `polgraeffe`, `polhensellift`; FLINT `fmpz_poly.h`;
   SageMath `ZZ[x]`. *)
signature INT_POLY =
sig
  (* Dense univariate integer polynomial `sum_{k=0}^d c_k x^k` with nonzero leading term (zero poly has degree `~1`). *)
  eqtype t

  (* ---- Construction and inspection ---- *)

  (* Zero polynomial. *)
  val zero : t

  (* Constant polynomial `1`. *)
  val one : t

  (* Indeterminate polynomial `x`. *)
  val x : t

  (* `const c` constructs the constant polynomial `c`. *)
  val const : IntInf.int -> t

  (* `fromCoeffs cs` constructs a canonical polynomial from ascending coefficients `[c_0, c_1, ..., c_d]`.

     Equivalents: PARI/GP `Polrev`. *)
  val fromCoeffs : IntInf.int vector -> t

  (* `fromDescCoeffs cs` constructs a canonical polynomial from descending coefficients `[c_d, ..., c_0]`.

     Equivalents: PARI/GP `Pol`. *)
  val fromDescCoeffs : IntInf.int list -> t

  (* `toCoeffs p` returns the canonical ascending coefficient vector (length `0` for `zero`). *)
  val toCoeffs : t -> IntInf.int vector

  (* `isZero p` returns `true` iff `p = zero`. *)
  val isZero : t -> bool

  (* `degree p` returns the degree of `p`, or `~1` for `zero`.

     Equivalents: PARI/GP `poldegree`. *)
  val degree : t -> int

  (* `lead p` returns the leading coefficient of `p` (`0` for `zero`).

     Equivalents: PARI/GP `pollead`. *)
  val lead : t -> IntInf.int

  (* `coeff (p, k)` returns the coefficient of `x^k` (`0` if `k < 0` or `k > degree p`).

     Equivalents: PARI/GP `polcoef`, `polcoeff`. *)
  val coeff : t * int -> IntInf.int

  (* `content p` returns the non-negative GCD of all coefficients of `p`.

     Equivalents: PARI/GP `content`; FLINT `fmpz_poly_content`. *)
  val content : t -> IntInf.int

  (* `primitivePart p` returns `p / content p` normalized with positive leading coefficient.

     Equivalents: FLINT `fmpz_poly_primitive_part`. *)
  val primitivePart : t -> t

  (* ---- Arithmetic, division, GCD, resultants, and discriminants ---- *)

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `sub (a, b)` returns `a - b`. *)
  val sub : t * t -> t

  (* `neg a` returns `-a`. *)
  val neg : t -> t

  (* `scale (c, a)` returns `c * a`. *)
  val scale : IntInf.int * t -> t

  (* `mul (a, b)` returns `a * b` (Karatsuba / Kronecker substitution for large degree). *)
  val mul : t * t -> t

  (* `pow (a, n)` returns `a^n` (`n >= 0`). *)
  val pow : t * int -> t

  (* `pseudoDivRem (a, b)` returns `(q, r)` with `lead(b)^(deg a - deg b + 1) * a = q * b + r`. *)
  val pseudoDivRem : t * t -> t * t

  (* `exactDiv (a, b)` returns `SOME q` with `a = q * b` in `Z[x]`, or `NONE`. *)
  val exactDiv : t * t -> t option

  (* `gcd (a, b)` computes the canonical primitive GCD in `Z[x]` via modular / subresultant algorithm.

     Equivalents: PARI/GP `gcd`; FLINT `fmpz_poly_gcd`. *)
  val gcd : t * t -> t

  (* `resultant (a, b)` computes the exact Sylvester resultant `Res(a, b)`.

     Equivalents: PARI/GP `polresultant`; FLINT `fmpz_poly_resultant`. *)
  val resultant : t * t -> IntInf.int

  (* `resultantExt (a, b)` returns `{res, u, v}` satisfying `u * a + v * b = res = Res(a, b)`.

     Equivalents: PARI/GP `polresultantext`, `bezoutres`. *)
  val resultantExt : t * t -> {res : IntInf.int, u : t, v : t}

  (* `disc p` computes the exact polynomial discriminant `Disc(p)`.

     Equivalents: PARI/GP `poldisc`; FLINT `fmpz_poly_discriminant`. *)
  val disc : t -> IntInf.int

  (* `discFactors (p, partial)` returns `(disc p, factorization)` computed via discriminant factoring shortcuts.

     Equivalents: PARI/GP `poldiscfactors`. *)
  val discFactors : t * bool -> IntInf.int * FactorInt.factorization

  (* `discReduced p` returns the reduced discriminant (smallest positive `d` in `p * Z[x] + p' * Z[x]`).

     Equivalents: PARI/GP `poldiscreduced`. *)
  val discReduced : t -> IntInf.int

  (* `sylvesterMatrix (a, b)` returns the `(deg a + deg b)`-by-`(deg a + deg b)` Sylvester matrix rows.

     Equivalents: PARI/GP `polsylvestermatrix`. *)
  val sylvesterMatrix : t * t -> IntInf.int vector vector

  (* `newtonSym (p, k)` returns the Newton power sums `[s_0, s_1, ..., s_k]` of the roots of monic `p`.

     Equivalents: PARI/GP `polsym`. *)
  val newtonSym : t * int -> IntInf.int vector

  (* ---- Calculus, evaluation, substitution, and transforms ---- *)

  (* `deriv p` returns the formal derivative `p'`.

     Equivalents: PARI/GP `deriv`. *)
  val deriv : t -> t

  (* `derivN (p, k)` returns the `k`-th formal derivative `p^(k)` (`k >= 0`).

     Equivalents: PARI/GP `derivn`. *)
  val derivN : t * int -> t

  (* `eval (p, v)` evaluates `p(v)` at integer `v` via Horner's rule.

     Equivalents: PARI/GP `eval`. *)
  val eval : t * IntInf.int -> IntInf.int

  (* `subst (p, q)` computes the polynomial composition `p(q(x))`.

     Equivalents: PARI/GP `subst`. *)
  val subst : t * t -> t

  (* `substPol (p, oldSub, newSub)` replaces occurrences of polynomial `oldSub` in `p` by `newSub`.

     Equivalents: PARI/GP `substpol`. *)
  val substPol : t * t * t -> t

  (* `recip p` returns the reciprocal polynomial `x^(deg p) * p(1/x)`.

     Equivalents: PARI/GP `polrecip`. *)
  val recip : t -> t

  (* `toMonic p` returns monic `a^(d-1) * p(x / a)` (`a = lead p`, `d = deg p`), preserving the splitting field.

     Equivalents: PARI/GP `poltomonic`. *)
  val toMonic : t -> t

  (* `graeffe p` returns `g` such that `g(x^2) = p(x) * p(-x)` (roots squared).

     Equivalents: PARI/GP `polgraeffe`. *)
  val graeffe : t -> t

  (* `henselLift {poly, factors, prime, liftExp}` lifts a pairwise-coprime factorization modulo `prime` to `prime^liftExp`.

     Equivalents: PARI/GP `polhensellift`; FLINT `fmpz_poly_hensel_lift`. *)
  val henselLift : {poly : t, factors : t list, prime : IntInf.int, liftExp : int} -> t list

  (* `toString (varName, p)` formats `p` in canonical descending ASCII notation. *)
  val toString : string * t -> string

  (* `ringCtx` exposes `Z[x]` as a first-class `RingCtx.ring_ctx`. *)
  val ringCtx : t RingCtx.ring_ctx
end
