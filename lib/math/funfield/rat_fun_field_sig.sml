(* Univariate `K(t)` and multivariate `K(t_1, ..., t_n)` rational function
   fields over any `RingCtx.field_ctx`, with canonical coprime normalization,
   square-free and factored partial fraction decomposition, `PGL_2(K)` rational
   automorphisms, and `RingCtx.field_ctx` adapters.

   Area: Mathematics

   Equivalents: Magma V2.30 H45 `FunctionField`, `RationalFunctionField`,
   `Numerator`, `Denominator`, `Derivative`, `Evaluate`,
   `PartialFractionDecomposition`, `AutomorphismGroup`. *)
signature RAT_FUN_FIELD =
sig
  (* ---- Types ---- *)

  (* Handle for a univariate rational function field `K(t)`. *)
  type 'a uni_field

  (* Canonical reduced element `num / den` of univariate `K(t)` with monic `den` and `gcd (num, den) = 1`. *)
  type 'a uni_elt

  (* Partial fraction decomposition `polyPart + sum (num_i / base_i^exp_i)` with monic `base_i` and `deg num_i < deg base_i`. *)
  type 'a partial_fraction = {
    polyPart : 'a PolyCtx.poly,                        (* Integral polynomial quotient part in `K[t]`. *)
    terms : ('a PolyCtx.poly * int * 'a PolyCtx.poly) list (* `(base, exp, num)` proper fraction summands. *)
  }

  (* Canonical Mobius automorphism `t |-> (a*t + b) / (c*t + d)` in `PGL_2(K)`. *)
  type 'a pgl2_auto

  (* Handle for a multivariate rational function field `K(t_1, ..., t_n)`. *)
  type 'a multi_field

  (* Canonical reduced element `num / den` of multivariate `K(t_1, ..., t_n)` with GrevLex-monic `den` and `gcd (num, den) = 1`. *)
  type 'a multi_elt

  (* ---- Univariate rational function fields `K(t)` ---- *)

  (* `createUni (baseCtx, varName)` constructs `K(t)` over exact field `baseCtx` with indeterminate `varName`.

     Equivalents: Magma V2.30 H45 `FunctionField(K)`. *)
  val createUni : 'a RingCtx.field_ctx * string -> 'a uni_field

  (* `createUniFiniteField (ffCtx, varName)` constructs `F_q(t)` with built-in finite-field factorization.

     Equivalents: Magma V2.30 H45 `FunctionField(GF(q))`. *)
  val createUniFiniteField : 'a RingCtx.finite_field_ctx * string -> 'a uni_field

  (* `createUniRat varName` constructs `Q(t)` with built-in rational polynomial factorization.

     Equivalents: Magma V2.30 H45 `FunctionField(Rationals())`. *)
  val createUniRat : string -> Rational.t uni_field

  (* `createUniWithFactor (baseCtx, varName, factorUni)` constructs `K(t)` equipped with univariate factorizer `factorUni`. *)
  val createUniWithFactor :
      'a RingCtx.field_ctx * string * ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
      -> 'a uni_field

  (* `uniBaseCtx f` returns the underlying base `RingCtx.field_ctx`. *)
  val uniBaseCtx : 'a uni_field -> 'a RingCtx.field_ctx

  (* `uniVarName f` returns the name of the indeterminate of `f`. *)
  val uniVarName : 'a uni_field -> string

  (* `uniZero f` returns `0` in `f`. *)
  val uniZero : 'a uni_field -> 'a uni_elt

  (* `uniOne f` returns `1` in `f`. *)
  val uniOne : 'a uni_field -> 'a uni_elt

  (* `uniGen f` returns the generator `t` of `f`. *)
  val uniGen : 'a uni_field -> 'a uni_elt

  (* `uniFromBase (f, c)` embeds base scalar `c` into `f`. *)
  val uniFromBase : 'a uni_field * 'a -> 'a uni_elt

  (* `uniFromPoly (f, p)` embeds polynomial `p in K[t]` into `f`. *)
  val uniFromPoly : 'a uni_field * 'a PolyCtx.poly -> 'a uni_elt

  (* `uniMake (f, num, den)` constructs canonical reduced `num / den` in `f`.

     Raises: `MathError.Error` with `DivByZero` if `den` is zero. *)
  val uniMake : 'a uni_field * 'a PolyCtx.poly * 'a PolyCtx.poly -> 'a uni_elt

  (* `uniFromRatFunc (f, r)` wraps `RatFunc.rfrac` value `r` into `f`. *)
  val uniFromRatFunc : 'a uni_field * 'a RatFunc.rfrac -> 'a uni_elt

  (* `uniToRatFunc x` extracts the underlying canonical `RatFunc.rfrac` value of `x`. *)
  val uniToRatFunc : 'a uni_elt -> 'a RatFunc.rfrac

  (* `uniNumerator x` returns the reduced numerator polynomial of `x`.

     Equivalents: Magma V2.30 H45 `Numerator`. *)
  val uniNumerator : 'a uni_elt -> 'a PolyCtx.poly

  (* `uniDenominator x` returns the canonical monic denominator polynomial of `x`.

     Equivalents: Magma V2.30 H45 `Denominator`. *)
  val uniDenominator : 'a uni_elt -> 'a PolyCtx.poly

  (* `uniIsZero (f, x)` returns `true` iff `x = 0` in `f`. *)
  val uniIsZero : 'a uni_field * 'a uni_elt -> bool

  (* `uniEqual (f, a, b)` tests exact equality `a = b` in `f`. *)
  val uniEqual : 'a uni_field * 'a uni_elt * 'a uni_elt -> bool

  (* `uniCompare (f, a, b)` returns a total canonical ordering on elements of `f`. *)
  val uniCompare : 'a uni_field * 'a uni_elt * 'a uni_elt -> order

  (* `uniAdd (f, a, b)` returns `a + b` in `f`. *)
  val uniAdd : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt

  (* `uniSub (f, a, b)` returns `a - b` in `f`. *)
  val uniSub : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt

  (* `uniNeg (f, a)` returns `-a` in `f`. *)
  val uniNeg : 'a uni_field * 'a uni_elt -> 'a uni_elt

  (* `uniMul (f, a, b)` returns `a * b` in `f`. *)
  val uniMul : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt

  (* `uniInv (f, a)` returns `1 / a` in `f`.

     Raises: `MathError.Error` with `DivByZero` if `a = 0`. *)
  val uniInv : 'a uni_field * 'a uni_elt -> 'a uni_elt

  (* `uniDivF (f, a, b)` returns `a / b` in `f`.

     Raises: `MathError.Error` with `DivByZero` if `b = 0`. *)
  val uniDivF : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt

  (* `uniPow (f, a, e)` computes `a^e` for signed integer exponent `e`.

     Raises: `MathError.Error` with `DivByZero` if `a = 0` and `e < 0`. *)
  val uniPow : 'a uni_field * 'a uni_elt * IntInf.int -> 'a uni_elt

  (* `uniDeriv (f, a)` computes the formal derivative `da/dt` in `f`.

     Equivalents: Magma V2.30 H45 `Derivative`. *)
  val uniDeriv : 'a uni_field * 'a uni_elt -> 'a uni_elt

  (* `uniEvaluate (f, a, pt)` evaluates `a(pt)` in the base field.

     Raises: `MathError.Error` with `DivByZero` if `uniDenominator a` vanishes at `pt`.

     Equivalents: Magma V2.30 H45 `Evaluate`. *)
  val uniEvaluate : 'a uni_field * 'a uni_elt * 'a -> 'a

  (* `uniSubstitute (f, a, g)` computes the rational substitution `a(g(t))` in `f`.

     Raises: `MathError.Error` with `DivByZero` if `uniDenominator a` vanishes at `g`. *)
  val uniSubstitute : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt

  (* `uniValuationAtPoly (f, a, p)` returns the exact `p`-adic valuation `v_p(a)` at non-constant `p in K[t]`.

     Raises: `MathError.Error` with `Domain` if `deg p < 1` or `DivByZero` if `a = 0`. *)
  val uniValuationAtPoly : 'a uni_field * 'a uni_elt * 'a PolyCtx.poly -> int

  (* `uniValuationAtInf (f, a)` returns the infinite valuation `deg(den a) - deg(num a)`.

     Raises: `MathError.Error` with `DivByZero` if `a = 0`. *)
  val uniValuationAtInf : 'a uni_field * 'a uni_elt -> int

  (* `uniToString (f, a)` formats `a` in canonical ASCII notation using `uniVarName f`. *)
  val uniToString : 'a uni_field * 'a uni_elt -> string

  (* `uniFieldCtx f` exposes univariate `K(t)` as a first-class `RingCtx.field_ctx`. *)
  val uniFieldCtx : 'a uni_field -> 'a uni_elt RingCtx.field_ctx

  (* ---- Partial fraction decomposition ---- *)

  (* `partialFractions (f, a)` computes the partial fraction decomposition of `a` over irreducible factors (or square-free factors when no factorizer is attached).

     Equivalents: Magma V2.30 H45 `PartialFractionDecomposition`. *)
  val partialFractions : 'a uni_field * 'a uni_elt -> 'a partial_fraction

  (* `partialFractionsSqf (f, a)` computes the exact square-free partial fraction decomposition of `a` over any base field without polynomial factoring.

     Equivalents: Magma V2.30 H45 `PartialFractionDecomposition`. *)
  val partialFractionsSqf : 'a uni_field * 'a uni_elt -> 'a partial_fraction

  (* `recombinePartialFractions (f, pf)` sums `pf` back into a canonical element of `f`. *)
  val recombinePartialFractions : 'a uni_field * 'a partial_fraction -> 'a uni_elt

  (* ---- Rational automorphisms `PGL_2(K)` ---- *)

  (* `makeAuto (f, {a, b, c, d})` constructs canonical Mobius automorphism `t |-> (a*t + b)/(c*t + d)` in `PGL_2(K)`.

     Raises: `MathError.Error` with `Singular` if `a*d - b*c = 0`.

     Equivalents: Magma V2.30 H45 `AutomorphismGroup`. *)
  val makeAuto : 'a uni_field * {a : 'a, b : 'a, c : 'a, d : 'a} -> 'a pgl2_auto

  (* `identityAuto f` returns the identity automorphism `t |-> t`. *)
  val identityAuto : 'a uni_field -> 'a pgl2_auto

  (* `autoCoeffs s` returns the normalized matrix entries `{a, b, c, d}` of `s`. *)
  val autoCoeffs : 'a pgl2_auto -> {a : 'a, b : 'a, c : 'a, d : 'a}

  (* `autoEqual (f, s1, s2)` tests exact equality of `s1` and `s2` in `PGL_2(K)`. *)
  val autoEqual : 'a uni_field * 'a pgl2_auto * 'a pgl2_auto -> bool

  (* `applyAuto (f, s, x)` applies automorphism `s` to `x(t)`, returning `x((a*t + b)/(c*t + d))`. *)
  val applyAuto : 'a uni_field * 'a pgl2_auto * 'a uni_elt -> 'a uni_elt

  (* `composeAuto (f, s1, s2)` returns the diagrammatic composite `x |-> applyAuto (f, s2, applyAuto (f, s1, x))`. *)
  val composeAuto : 'a uni_field * 'a pgl2_auto * 'a pgl2_auto -> 'a pgl2_auto

  (* `invertAuto (f, s)` returns the inverse automorphism `s^-1` in `PGL_2(K)`. *)
  val invertAuto : 'a uni_field * 'a pgl2_auto -> 'a pgl2_auto

  (* `autoToHom (f, s)` lifts automorphism `s` into a first-class `MathMap.hom`. *)
  val autoToHom : 'a uni_field * 'a pgl2_auto -> ('a uni_elt, 'a uni_elt) MathMap.hom

  (* `autoToIso (f, s)` lifts automorphism `s` into a first-class `MathMap.iso`. *)
  val autoToIso : 'a uni_field * 'a pgl2_auto -> ('a uni_elt, 'a uni_elt) MathMap.iso

  (* ---- Multivariate rational function fields `K(t_1, ..., t_n)` ---- *)

  (* `createMulti (baseCtx, vars)` constructs `K(t_1, ..., t_n)` over exact field `baseCtx` using `MPoly.gcdField`.

     Raises: `MathError.Error` with `Domain` if `vars` is empty.

     Equivalents: Magma V2.30 H45 `FunctionField(K, n)`. *)
  val createMulti : 'a RingCtx.field_ctx * string vector -> 'a multi_field

  (* `createMultiFiniteField (ffCtx, vars)` constructs `F_q(t_1, ..., t_n)` using `MPoly.gcdFiniteField`.

     Raises: `MathError.Error` with `Domain` if `vars` is empty. *)
  val createMultiFiniteField : 'a RingCtx.finite_field_ctx * string vector -> 'a multi_field

  (* `createMultiRat vars` constructs `Q(t_1, ..., t_n)` using `MPoly.gcdRat`.

     Raises: `MathError.Error` with `Domain` if `vars` is empty. *)
  val createMultiRat : string vector -> Rational.t multi_field

  (* `multiBaseCtx f` returns the underlying base `RingCtx.field_ctx`. *)
  val multiBaseCtx : 'a multi_field -> 'a RingCtx.field_ctx

  (* `multiSpec f` returns the multivariate variable specification of `f`. *)
  val multiSpec : 'a multi_field -> MPoly.ring_spec

  (* `multiNumVars f` returns the transcendence degree (number of indeterminates) of `f`. *)
  val multiNumVars : 'a multi_field -> int

  (* `multiZero f` returns `0` in `f`. *)
  val multiZero : 'a multi_field -> 'a multi_elt

  (* `multiOne f` returns `1` in `f`. *)
  val multiOne : 'a multi_field -> 'a multi_elt

  (* `multiGen (f, idx)` returns the `idx`-th indeterminate `t_idx` in `f`.

     Raises: `MathError.Error` with `Domain` if `idx` is out of bounds. *)
  val multiGen : 'a multi_field * int -> 'a multi_elt

  (* `multiFromBase (f, c)` embeds base scalar `c` into `f`. *)
  val multiFromBase : 'a multi_field * 'a -> 'a multi_elt

  (* `multiFromMPoly (f, p)` embeds multivariate polynomial `p` into `f`.

     Raises: `MathError.Error` with `RingMismatch` if variable specs differ. *)
  val multiFromMPoly : 'a multi_field * 'a MPoly.mpoly -> 'a multi_elt

  (* `multiMake (f, num, den)` builds canonical coprime `num / den` in `f` with GrevLex-monic `den`.

     Raises: `MathError.Error` with `DivByZero` or `RingMismatch` on zero denominator or mismatched specs. *)
  val multiMake : 'a multi_field * 'a MPoly.mpoly * 'a MPoly.mpoly -> 'a multi_elt

  (* `multiNumerator x` returns the reduced numerator polynomial of `x`. *)
  val multiNumerator : 'a multi_elt -> 'a MPoly.mpoly

  (* `multiDenominator x` returns the canonical GrevLex-monic denominator polynomial of `x`. *)
  val multiDenominator : 'a multi_elt -> 'a MPoly.mpoly

  (* `multiIsZero (f, x)` returns `true` iff `x = 0` in `f`. *)
  val multiIsZero : 'a multi_field * 'a multi_elt -> bool

  (* `multiEqual (f, a, b)` tests exact equality `a = b` in `f`. *)
  val multiEqual : 'a multi_field * 'a multi_elt * 'a multi_elt -> bool

  (* `multiCompare (f, a, b)` returns a canonical total ordering on elements of `f`. *)
  val multiCompare : 'a multi_field * 'a multi_elt * 'a multi_elt -> order

  (* `multiAdd (f, a, b)` returns `a + b` in `f`. *)
  val multiAdd : 'a multi_field * 'a multi_elt * 'a multi_elt -> 'a multi_elt

  (* `multiSub (f, a, b)` returns `a - b` in `f`. *)
  val multiSub : 'a multi_field * 'a multi_elt * 'a multi_elt -> 'a multi_elt

  (* `multiNeg (f, a)` returns `-a` in `f`. *)
  val multiNeg : 'a multi_field * 'a multi_elt -> 'a multi_elt

  (* `multiMul (f, a, b)` returns `a * b` in `f`. *)
  val multiMul : 'a multi_field * 'a multi_elt * 'a multi_elt -> 'a multi_elt

  (* `multiInv (f, a)` returns `1 / a` in `f`.

     Raises: `MathError.Error` with `DivByZero` if `a = 0`. *)
  val multiInv : 'a multi_field * 'a multi_elt -> 'a multi_elt

  (* `multiDivF (f, a, b)` returns `a / b` in `f`.

     Raises: `MathError.Error` with `DivByZero` if `b = 0`. *)
  val multiDivF : 'a multi_field * 'a multi_elt * 'a multi_elt -> 'a multi_elt

  (* `multiPow (f, a, e)` computes `a^e` for signed integer exponent `e`.

     Raises: `MathError.Error` with `DivByZero` if `a = 0` and `e < 0`. *)
  val multiPow : 'a multi_field * 'a multi_elt * IntInf.int -> 'a multi_elt

  (* `multiDeriv (f, a, varIdx)` computes the partial derivative `da / dt_{varIdx}` in `f`.

     Raises: `MathError.Error` with `Domain` if `varIdx` is out of bounds. *)
  val multiDeriv : 'a multi_field * 'a multi_elt * int -> 'a multi_elt

  (* `multiEvaluate (f, a, pt)` evaluates `a(pt)` in the base field.

     Raises: `MathError.Error` with `DimensionMismatch` or `DivByZero` on wrong point length or vanishing denominator. *)
  val multiEvaluate : 'a multi_field * 'a multi_elt * 'a vector -> 'a

  (* `multiSubstitute (f, a, imgs)` substitutes `t_i |-> imgs[i]` simultaneously into `a`.

     Raises: `MathError.Error` with `DimensionMismatch` or `DivByZero` on wrong vector length or vanishing denominator. *)
  val multiSubstitute : 'a multi_field * 'a multi_elt * 'a multi_elt vector -> 'a multi_elt

  (* `multiToString (f, a)` formats `a` in canonical ASCII notation. *)
  val multiToString : 'a multi_field * 'a multi_elt -> string

  (* `multiFieldCtx f` exposes multivariate `K(t_1, ..., t_n)` as a first-class `RingCtx.field_ctx`. *)
  val multiFieldCtx : 'a multi_field -> 'a multi_elt RingCtx.field_ctx
end
