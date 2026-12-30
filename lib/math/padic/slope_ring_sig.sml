(* Caruso-Roe-Vaccon `p`-adic slope rings `S^nu` of power series over `Q_p`
   converging on the closed disc `v_p(x) >= nu`, with Gauss valuation `v_nu`,
   slope-`nu` Newton polygons, Weierstrass preparation (`f = u * P`),
   Weierstrass division (`g = q * f + r`), Hensel factorization, and `RingCtx`
   adapters.

   Area: Mathematics

   Equivalents: Magma V2.30 H57 `SlopeRing`, `Valuation`, `NewtonPolygon`,
   `WeierstrassPreparation`, `WeierstrassDivision`, `Factorization`, `Roots`. *)
signature SLOPE_RING =
sig
  (* ---- Types ---- *)

  (* Handle for the `p`-adic slope ring `S^nu` at prime `p` and rational slope `nu`. *)
  type ring

  (* Truncated series in `S^nu` known modulo `{g : v_nu(g) >= absPrec}`. *)
  eqtype elt

  (* Result of Weierstrass preparation `f = unit * distPoly` in `S^nu`. *)
  type weierstrass_prep = {
    unit : elt,                         (* Invertible unit series `u in (S^nu)^*` (Weierstrass degree `0`). *)
    distPoly : Padic.t PolyCtx.poly,    (* Monic distinguished polynomial `P in Q_p[x]` of degree `degree`. *)
    degree : int                        (* Weierstrass degree `d = max {n : v_p(a_n) + n*nu = v_nu(f)}`. *)
  }

  (* Result of Weierstrass division `g = quot * f + rem` with `deg rem < weierstrassDegree f`. *)
  type weierstrass_div = {
    quot : elt,                         (* Quotient series `q in S^nu`. *)
    rem : Padic.t PolyCtx.poly          (* Remainder polynomial `r in Q_p[x]` with `deg r < weierstrassDegree f`. *)
  }

  (* Result of Hensel factorization `f = unit * prod P_i^{e_i}` in `S^nu`. *)
  type slope_factor = {
    unit : elt,                                 (* Unit series `u in (S^nu)^*`. *)
    factors : (Padic.t PolyCtx.poly * int) list (* Monic irreducible distinguished factors `(P_i, mult)` with all roots in `v_p(x) >= nu`. *)
  }

  (* ---- Ring construction and inspection ---- *)

  (* `make (p, slope, defaultPrec)` constructs the slope ring `S^slope` over `Q_p` with default `v_slope`-precision `defaultPrec >= 1`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Precision` if `defaultPrec < 1`.

     Equivalents: Magma V2.30 H57 `SlopeRing`. *)
  val make : IntInf.int * Rational.t * int -> ring

  (* `prime r` returns the prime `p` of `r`. *)
  val prime : ring -> IntInf.int

  (* `baseField r` returns the underlying `Padic.field` `Q_p` of `r`. *)
  val baseField : ring -> Padic.field

  (* `slope r` returns the rational disc slope `nu` of `r`. *)
  val slope : ring -> Rational.t

  (* `defaultPrec r` returns the default `v_nu`-precision of `r`. *)
  val defaultPrec : ring -> int

  (* ---- Element construction and inspection ---- *)

  (* `zero (r, absPrec)` constructs the zero series `O(I_{absPrec})` in `r`. *)
  val zero : ring * Rational.t -> elt

  (* `one r` returns the multiplicative identity `1` at `defaultPrec r`. *)
  val one : ring -> elt

  (* `var r` returns the indeterminate `x` at `defaultPrec r`. *)
  val var : ring -> elt

  (* `const (r, c)` constructs constant series `c` in `r`. *)
  val const : ring * Padic.t -> elt

  (* `fromPadicPoly (r, poly, absPrec)` embeds polynomial `poly in Q_p[x]` into `S^nu` modulo `v_nu >= absPrec`. *)
  val fromPadicPoly : ring * Padic.t PolyCtx.poly * Rational.t -> elt

  (* `fromRatPoly (r, poly, relPrec)` embeds exact rational polynomial `poly in Q[x]` into `S^nu` with relative `v_nu`-precision `relPrec >= 1`.

     Raises: `MathError.Error` with `Precision` if `relPrec < 1`. *)
  val fromRatPoly : ring * RatPoly.t * int -> elt

  (* `fromIntPoly (r, poly, relPrec)` embeds exact integer polynomial `poly in Z[x]` into `S^nu` with relative `v_nu`-precision `relPrec >= 1`.

     Raises: `MathError.Error` with `Precision` if `relPrec < 1`. *)
  val fromIntPoly : ring * IntPoly.t * int -> elt

  (* `fromCoeffs (r, coeffs, absPrec)` constructs a canonical element of `S^nu` from ascending `Q_p` coefficients modulo `v_nu >= absPrec`. *)
  val fromCoeffs : ring * Padic.t vector * Rational.t -> elt

  (* `toCoeffs f` returns the truncated ascending `Q_p` coefficient vector of `f`. *)
  val toCoeffs : elt -> Padic.t vector

  (* `coeff (r, f, n)` returns the `n`-th coefficient `a_n` of `f` (`n >= 0`).

     Raises: `MathError.Error` with `Domain` if `n < 0`. *)
  val coeff : ring * elt * int -> Padic.t

  (* `absPrec f` returns the absolute Gauss-valuation precision cutoff `N` of `f`. *)
  val absPrec : elt -> Rational.t

  (* `isZero f` returns `true` iff all terms of `f` vanish modulo `absPrec f`. *)
  val isZero : elt -> bool

  (* `gaussVal (r, f)` returns `SOME (v_nu(f))` for nonzero `f`, or `NONE` if `isZero f`.

     Equivalents: Magma V2.30 H57 `Valuation`. *)
  val gaussVal : ring * elt -> Rational.t option

  (* `weierstrassDegree (r, f)` returns `max {n : v_p(a_n) + n*nu = v_nu(f)}` (`~1` for zero).

     Equivalents: Magma V2.30 H57 `WeierstrassDegree`. *)
  val weierstrassDegree : ring * elt -> int

  (* `isUnit (r, f)` returns `true` iff `f` is invertible in `S^nu` (`weierstrassDegree (r, f) = 0`). *)
  val isUnit : ring * elt -> bool

  (* `changePrec (r, f, newAbsPrec)` truncates or zero-extends `f` to absolute Gauss precision `newAbsPrec`. *)
  val changePrec : ring * elt * Rational.t -> elt

  (* `equalToPrec (r, a, b, targetAbs)` returns `true` iff `v_nu(a - b) >= targetAbs` (or `isZero (a - b)`). *)
  val equalToPrec : ring * elt * elt * Rational.t -> bool

  (* ---- Arithmetic and evaluation ---- *)

  (* `add (r, a, b)` computes `a + b` in `S^nu`. *)
  val add : ring * elt * elt -> elt

  (* `sub (r, a, b)` computes `a - b` in `S^nu`. *)
  val sub : ring * elt * elt -> elt

  (* `neg (r, a)` computes `-a` in `S^nu`. *)
  val neg : ring * elt -> elt

  (* `scale (r, c, a)` computes `c * a` for scalar `c in Q_p`. *)
  val scale : ring * Padic.t * elt -> elt

  (* `mul (r, a, b)` computes `a * b` in `S^nu`. *)
  val mul : ring * elt * elt -> elt

  (* `pow (r, a, n)` computes `a^n` in `S^nu` (`n < 0` requires `isUnit (r, a)`).

     Raises: `MathError.Error` with `DivByZero` if `n < 0` and `a` is not a unit. *)
  val pow : ring * elt * int -> elt

  (* `inv (r, a)` computes `a^-1` in `S^nu` for a unit `a`.

     Raises: `MathError.Error` with `DivByZero` if `a` is not a unit in `S^nu`. *)
  val inv : ring * elt -> elt

  (* `deriv (r, a)` computes the formal derivative `da/dx` in `S^nu`. *)
  val deriv : ring * elt -> elt

  (* `eval (r, f, x)` evaluates `f(x)` at `x in Q_p` inside the closed convergence disc `v_p(x) >= slope r`.

     Raises: `MathError.Error` with `Domain` if `x` lies outside `v_p(x) >= slope r`. *)
  val eval : ring * elt * Padic.t -> Padic.t

  (* ---- Newton polygons, Weierstrass theorems, roots, and Hensel factorization ---- *)

  (* `newtonPolygon (r, f)` returns the `p`-adic `NewtonPoly.polygon` plotting `(n, v_p(a_n))` of `f`.

     Equivalents: Magma V2.30 H57 `NewtonPolygon`. *)
  val newtonPolygon : ring * elt -> NewtonPoly.polygon

  (* `slopesInDisc (r, f)` returns all Newton-polygon `(slope, multiplicity)` pairs with `slope <= ~nu` (corresponding to roots in `v_p(x) >= nu`). *)
  val slopesInDisc : ring * elt -> (Rational.t * int) list

  (* `weierstrassDiv (r, g, f)` computes unique `{quot, rem}` with `g = quot * f + rem` and `deg rem < weierstrassDegree (r, f)`.

     Raises: `MathError.Error` with `DivByZero` if `isZero f`.

     Equivalents: Magma V2.30 H57 `WeierstrassDivision`. *)
  val weierstrassDiv : ring * elt * elt -> weierstrass_div

  (* `weierstrassPrep (r, f)` factors nonzero `f = unit * distPoly` where `unit` is invertible in `S^nu` and `distPoly` is monic of degree `weierstrassDegree (r, f)`.

     Raises: `MathError.Error` with `DivByZero` if `isZero f`.

     Equivalents: Magma V2.30 H57 `WeierstrassPreparation`. *)
  val weierstrassPrep : ring * elt -> weierstrass_prep

  (* `factor (r, f)` computes the complete Hensel factorization `f = unit * prod P_i^{e_i}` in `S^nu`.

     Raises: `MathError.Error` with `DivByZero` if `isZero f`.

     Equivalents: Magma V2.30 H57 `Factorization`. *)
  val factor : ring * elt -> slope_factor

  (* `roots (r, f)` computes all roots of `f` in `Q_p` lying in the closed convergence disc `v_p(x) >= slope r`.

     Raises: `MathError.Error` with `DivByZero` if `isZero f`.

     Equivalents: Magma V2.30 H57 `Roots`. *)
  val roots : ring * elt -> Padic.t list

  (* ---- Formatting and RingCtx adapter ---- *)

  (* `toString (r, f)` formats `f` in ASCII power-series notation. *)
  val toString : ring * elt -> string

  (* `ringCtx r` exposes `S^nu` as a first-class commutative `RingCtx.ring_ctx`. *)
  val ringCtx : ring -> elt RingCtx.ring_ctx
end
