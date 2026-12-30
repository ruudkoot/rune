(* Generic univariate polynomials over any static `RING`/`FIELD` (functor
   signature `POLY`) or runtime `RingCtx`/`FieldCtx` (`POLY_CTX`), including
   modular and finite-field factorization (`factormod`, `factorff`, `polrootsmod`,
   `polrootsff`).

   Area: Mathematics

   Equivalents: PARI/GP `factormod`, `factormodSQF`, `factormodDDF`,
   `factorcantor`, `factorff`, `factormodcyclo`, `polrootsmod`, `polrootsff`,
   `polisirreducible`; FLINT `fmpz_mod_poly_factor.h`,
   `fq_poly_factor.h`; SageMath `PolynomialRing`. *)

(* Static functor signature for univariate polynomials over a compile-time `RING`.

   Area: Mathematics *)
signature POLY =
sig
  (* Coefficient type. *)
  type coeff

  (* Univariate polynomial `sum c_k x^k`. *)
  type t

  (* Zero polynomial. *)
  val zero : t

  (* Constant polynomial `1`. *)
  val one : t

  (* Indeterminate `x`. *)
  val x : t

  (* `const c` constructs constant polynomial `c`. *)
  val const : coeff -> t

  (* `fromCoeffs cs` constructs a canonical polynomial from ascending coefficients. *)
  val fromCoeffs : coeff vector -> t

  (* `toCoeffs p` returns ascending coefficients. *)
  val toCoeffs : t -> coeff vector

  (* `degree p` returns `deg p` (`~1` for `zero`). *)
  val degree : t -> int

  (* `lead p` returns leading coefficient (`zero` coeff for `zero`). *)
  val lead : t -> coeff

  (* `coeff (p, k)` returns the `k`-th coefficient. *)
  val coeff : t * int -> coeff

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `sub (a, b)` returns `a - b`. *)
  val sub : t * t -> t

  (* `neg a` returns `-a`. *)
  val neg : t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `pow (a, n)` returns `a^n`. *)
  val pow : t * int -> t

  (* `deriv p` returns formal derivative `p'`. *)
  val deriv : t -> t

  (* `eval (p, v)` evaluates `p(v)`. *)
  val eval : t * coeff -> coeff

  (* `subst (p, q)` computes `p(q(x))`. *)
  val subst : t * t -> t
end

(* Runtime-context univariate polynomials over any `RingCtx` / `FieldCtx` /
   `FiniteFieldCtx`, plus finite-field factorization.

   Area: Mathematics *)
signature POLY_CTX =
sig
  (* Ascending dense polynomial over coefficient type `'a` (no trailing zeros). *)
  type 'a poly = 'a vector

  (* ---- Core arithmetic over any ring/field context ---- *)

  (* `normalize ctx cs` strips trailing zeros using `#isZero ctx`. *)
  val normalize : 'a RingCtx.ring_ctx -> 'a vector -> 'a poly

  (* `degree p` returns `Vector.length p - 1` (`~1` for zero). *)
  val degree : 'a poly -> int

  (* `add ctx (a, b)` returns `a + b` in `R[x]`. *)
  val add : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> 'a poly

  (* `sub ctx (a, b)` returns `a - b` in `R[x]`. *)
  val sub : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> 'a poly

  (* `neg ctx a` returns `-a` in `R[x]`. *)
  val neg : 'a RingCtx.ring_ctx -> 'a poly -> 'a poly

  (* `mul ctx (a, b)` returns `a * b` in `R[x]`. *)
  val mul : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> 'a poly

  (* `divRem ctx (a, b)` returns `(q, r)` in `K[x]` over field `ctx`.

     Raises: `MathError.Error` with `DivByZero` if `b` is zero. *)
  val divRem : 'a RingCtx.field_ctx -> 'a poly * 'a poly -> 'a poly * 'a poly

  (* `makeMonic ctx p` scales nonzero `p` to be monic over field `ctx`. *)
  val makeMonic : 'a RingCtx.field_ctx -> 'a poly -> 'a poly

  (* `exactDiv ctx (a, b)` returns `SOME q` with `a = q * b` in `K[x]`, or `NONE`. *)
  val exactDiv : 'a RingCtx.field_ctx -> 'a poly * 'a poly -> 'a poly option

  (* `gcd ctx (a, b)` computes the monic GCD in `K[x]`. *)
  val gcd : 'a RingCtx.field_ctx -> 'a poly * 'a poly -> 'a poly

  (* `lcm ctx (a, b)` computes the monic LCM in `K[x]`. *)
  val lcm : 'a RingCtx.field_ctx -> 'a poly * 'a poly -> 'a poly

  (* `gcdExt ctx (a, b)` returns `{g, u, v}` with `u * a + v * b = g` in `K[x]`. *)
  val gcdExt : 'a RingCtx.field_ctx -> 'a poly * 'a poly -> {g : 'a poly, u : 'a poly, v : 'a poly}

  (* `powMod ctx (a, e, modulus)` computes `a^e mod modulus` in `K[x]`. *)
  val powMod : 'a RingCtx.field_ctx -> 'a poly * IntInf.int * 'a poly -> 'a poly

  (* `resultant ctx (a, b)` computes `Res(a, b)` in `K`. *)
  val resultant : 'a RingCtx.field_ctx -> 'a poly * 'a poly -> 'a

  (* `disc ctx p` computes `Disc(p)` in `K`. *)
  val disc : 'a RingCtx.field_ctx -> 'a poly -> 'a

  (* `deriv ctx p` computes `p'` in `R[x]`. *)
  val deriv : 'a RingCtx.ring_ctx -> 'a poly -> 'a poly

  (* `eval ctx (p, v)` evaluates `p(v)` in `R`. *)
  val eval : 'a RingCtx.ring_ctx -> 'a poly * 'a -> 'a

  (* `compose ctx (p, q)` computes polynomial composition `p(q(x))` in `R[x]`. *)
  val compose : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> 'a poly

  (* `interpolate ctx (xs, ys)` computes Lagrange interpolation over field `ctx`. *)
  val interpolate : 'a RingCtx.field_ctx -> 'a vector * 'a vector -> 'a poly

  (* `fromRoots ctx rs` returns `prod (x - r_i)` in `R[x]`. *)
  val fromRoots : 'a RingCtx.ring_ctx -> 'a list -> 'a poly

  (* `factorSqfField ctx p` computes monic square-free decomposition `[(g_i, e_i)]` in `K[x]` over exact field `ctx`.

     Raises: `MathError.Error` with `Domain` if `p` is zero. *)
  val factorSqfField : 'a RingCtx.field_ctx -> 'a poly -> ('a poly * int) list

  (* `polyRingCtx ctx` lifts `R` to a `RingCtx.ring_ctx` for `R[x]`. *)
  val polyRingCtx : 'a RingCtx.ring_ctx -> 'a poly RingCtx.ring_ctx

  (* `polyEuclideanCtx ctx` lifts field `K` to a `RingCtx.euclidean_ctx` for `K[x]`. *)
  val polyEuclideanCtx : 'a RingCtx.field_ctx -> 'a poly RingCtx.euclidean_ctx

  (* `algExtFieldCtx ctx (modulus, varName)` constructs the algebraic extension field `K[t]/(modulus)` as a `RingCtx.field_ctx`.

     Raises: `MathError.Error` with `Domain` if `degree modulus < 1`. *)
  val algExtFieldCtx : 'a RingCtx.field_ctx -> 'a poly * string -> 'a poly RingCtx.field_ctx

  (* ---- Factorization and roots over finite fields `F_p` and `F_{p^n}` ---- *)

  (* `factorSqf ctx p` computes Yun/Musser square-free decomposition `[(g_i, e_i)]` over finite field `ctx`.

     Equivalents: PARI/GP `factormodSQF`. *)
  val factorSqf : 'a RingCtx.finite_field_ctx -> 'a poly -> ('a poly * int) list

  (* `factorDdf ctx p` computes distinct-degree factorization `[(h_d, d)]` of square-free monic `p` over `ctx`.

     Equivalents: PARI/GP `factormodDDF`. *)
  val factorDdf : 'a RingCtx.finite_field_ctx -> 'a poly -> ('a poly * int) list

  (* `factorCantor ctx (p, d)` splits a product `p` of distinct irreducible degree-`d` factors over `ctx` via Cantor-Zassenhaus.

     Equivalents: PARI/GP `factorcantor`. *)
  val factorCantor : 'a RingCtx.finite_field_ctx -> 'a poly * int -> 'a poly list

  (* `factorFiniteField ctx p` completely factors `p` over finite field `ctx` into `(leadCoeff, [(irredMonic, mult)])`.

     Equivalents: PARI/GP `factormod`, `factorff`; FLINT `fq_poly_factor`. *)
  val factorFiniteField : 'a RingCtx.finite_field_ctx -> 'a poly -> 'a * ('a poly * int) list

  (* `isIrreducibleFiniteField ctx p` tests irreducibility of `p` over `ctx` via Rabin's test.

     Equivalents: PARI/GP `polisirreducible`. *)
  val isIrreducibleFiniteField : 'a RingCtx.finite_field_ctx -> 'a poly -> bool

  (* `rootsFiniteField ctx p` returns all distinct roots of `p` in `ctx` with multiplicities.

     Equivalents: PARI/GP `polrootsmod`, `polrootsff`. *)
  val rootsFiniteField : 'a RingCtx.finite_field_ctx -> 'a poly -> ('a * int) list

  (* `factorModPrime (p, poly)` factors an integer polynomial `poly` modulo prime `p`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: PARI/GP `factormod(T, p)`. *)
  val factorModPrime : IntInf.int * IntPoly.t -> IntInf.int * (IntPoly.t * int) list

  (* `factorModCyclo (n, p)` factors the `n`-th cyclotomic polynomial `Phi_n(x)` modulo prime `p`.

     Equivalents: PARI/GP `factormodcyclo`. *)
  val factorModCyclo : int * IntInf.int -> IntPoly.t list

  (* `rootsModPrime (p, poly)` returns all distinct roots of `poly` in `F_p` as canonical residues in `[0, p)`.

     Equivalents: PARI/GP `polrootsmod(T, p)`. *)
  val rootsModPrime : IntInf.int * IntPoly.t -> IntInf.int list
end
