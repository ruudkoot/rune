# signature RAT_FUN_FIELD

[Function Fields](../README.md) &rsaquo; Mathematics &rsaquo; **RAT_FUN_FIELD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 80 of 80 entries documented |
| Tests | not listed |
| Source | [lib/math/funfield/rat\_fun\_field\_sig.sml](../../../../../lib/math/funfield/rat_fun_field_sig.sml) |

## Synopsis

```sml
signature RAT_FUN_FIELD
structure RatFunField :> RAT_FUN_FIELD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RatFunField`](../str/RatFunField.md) |  | [lib/math/funfield/rat\_fun\_field.sml](../../../../../lib/math/funfield/rat_fun_field.sml) |

Univariate `K(t)` and multivariate `K(t_1, ..., t_n)` rational function
fields over any [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx), with canonical coprime normalization,
square-free and factored partial fraction decomposition, `PGL_2(K)` rational
automorphisms, and [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) adapters.

**Equivalents** Magma V2.30 H45 `FunctionField`, `RationalFunctionField`,
`Numerator`, `Denominator`, `Derivative`, `Evaluate`,
`PartialFractionDecomposition`, `AutomorphismGroup`.

## Contents

[Types](#types) &middot;
[Univariate rational function fields \`K(t)\`](#univariate-rational-function-fields-kt) &middot;
[Partial fraction decomposition](#partial-fraction-decomposition) &middot;
[Rational automorphisms \`PGL\_2(K)\`](#rational-automorphisms-pgl2k) &middot;
[Multivariate rational function fields \`K(t\_1, ..., t\_n)\`](#multivariate-rational-function-fields-kt1--tn)

## Interface

<pre>
signature RAT_FUN_FIELD =
sig
  type 'a <a href="#type-uni_field">uni_field</a>
  type 'a <a href="#type-uni_elt">uni_elt</a>
  type 'a <a href="#type-partial_fraction">partial_fraction</a> = {
    <a href="#fld-partial_fraction.polypart">polyPart</a> : 'a PolyCtx.poly,
    <a href="#fld-partial_fraction.terms">terms</a> : ('a PolyCtx.poly * int * 'a PolyCtx.poly) list
  }
  type 'a <a href="#type-pgl2_auto">pgl2_auto</a>
  type 'a <a href="#type-multi_field">multi_field</a>
  type 'a <a href="#type-multi_elt">multi_elt</a>
  val <a href="#val-createuni">createUni</a> : 'a RingCtx.field_ctx * string -&gt; 'a uni_field
  val <a href="#val-createunifinitefield">createUniFiniteField</a> : 'a RingCtx.finite_field_ctx * string -&gt; 'a uni_field
  val <a href="#val-createunirat">createUniRat</a> : string -&gt; Rational.t uni_field
  val <a href="#val-createuniwithfactor">createUniWithFactor</a> :
      'a RingCtx.field_ctx * string * ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list)
      -&gt; 'a uni_field
  val <a href="#val-unibasectx">uniBaseCtx</a> : 'a uni_field -&gt; 'a RingCtx.field_ctx
  val <a href="#val-univarname">uniVarName</a> : 'a uni_field -&gt; string
  val <a href="#val-unizero">uniZero</a> : 'a uni_field -&gt; 'a uni_elt
  val <a href="#val-unione">uniOne</a> : 'a uni_field -&gt; 'a uni_elt
  val <a href="#val-unigen">uniGen</a> : 'a uni_field -&gt; 'a uni_elt
  val <a href="#val-unifrombase">uniFromBase</a> : 'a uni_field * 'a -&gt; 'a uni_elt
  val <a href="#val-unifrompoly">uniFromPoly</a> : 'a uni_field * 'a PolyCtx.poly -&gt; 'a uni_elt
  val <a href="#val-unimake">uniMake</a> : 'a uni_field * 'a PolyCtx.poly * 'a PolyCtx.poly -&gt; 'a uni_elt
  val <a href="#val-unifromratfunc">uniFromRatFunc</a> : 'a uni_field * 'a RatFunc.rfrac -&gt; 'a uni_elt
  val <a href="#val-unitoratfunc">uniToRatFunc</a> : 'a uni_elt -&gt; 'a RatFunc.rfrac
  val <a href="#val-uninumerator">uniNumerator</a> : 'a uni_elt -&gt; 'a PolyCtx.poly
  val <a href="#val-unidenominator">uniDenominator</a> : 'a uni_elt -&gt; 'a PolyCtx.poly
  val <a href="#val-uniiszero">uniIsZero</a> : 'a uni_field * 'a uni_elt -&gt; bool
  val <a href="#val-uniequal">uniEqual</a> : 'a uni_field * 'a uni_elt * 'a uni_elt -&gt; bool
  val <a href="#val-unicompare">uniCompare</a> : 'a uni_field * 'a uni_elt * 'a uni_elt -&gt; order
  val <a href="#val-uniadd">uniAdd</a> : 'a uni_field * 'a uni_elt * 'a uni_elt -&gt; 'a uni_elt
  val <a href="#val-unisub">uniSub</a> : 'a uni_field * 'a uni_elt * 'a uni_elt -&gt; 'a uni_elt
  val <a href="#val-unineg">uniNeg</a> : 'a uni_field * 'a uni_elt -&gt; 'a uni_elt
  val <a href="#val-unimul">uniMul</a> : 'a uni_field * 'a uni_elt * 'a uni_elt -&gt; 'a uni_elt
  val <a href="#val-uniinv">uniInv</a> : 'a uni_field * 'a uni_elt -&gt; 'a uni_elt
  val <a href="#val-unidivf">uniDivF</a> : 'a uni_field * 'a uni_elt * 'a uni_elt -&gt; 'a uni_elt
  val <a href="#val-unipow">uniPow</a> : 'a uni_field * 'a uni_elt * IntInf.int -&gt; 'a uni_elt
  val <a href="#val-unideriv">uniDeriv</a> : 'a uni_field * 'a uni_elt -&gt; 'a uni_elt
  val <a href="#val-unievaluate">uniEvaluate</a> : 'a uni_field * 'a uni_elt * 'a -&gt; 'a
  val <a href="#val-unisubstitute">uniSubstitute</a> : 'a uni_field * 'a uni_elt * 'a uni_elt -&gt; 'a uni_elt
  val <a href="#val-univaluationatpoly">uniValuationAtPoly</a> : 'a uni_field * 'a uni_elt * 'a PolyCtx.poly -&gt; int
  val <a href="#val-univaluationatinf">uniValuationAtInf</a> : 'a uni_field * 'a uni_elt -&gt; int
  val <a href="#val-unitostring">uniToString</a> : 'a uni_field * 'a uni_elt -&gt; string
  val <a href="#val-unifieldctx">uniFieldCtx</a> : 'a uni_field -&gt; 'a uni_elt RingCtx.field_ctx
  val <a href="#val-partialfractions">partialFractions</a> : 'a uni_field * 'a uni_elt -&gt; 'a partial_fraction
  val <a href="#val-partialfractionssqf">partialFractionsSqf</a> : 'a uni_field * 'a uni_elt -&gt; 'a partial_fraction
  val <a href="#val-recombinepartialfractions">recombinePartialFractions</a> : 'a uni_field * 'a partial_fraction -&gt; 'a uni_elt
  val <a href="#val-makeauto">makeAuto</a> : 'a uni_field * {<a href="#fld-makeauto.a">a</a> : 'a, <a href="#fld-makeauto.b">b</a> : 'a, <a href="#fld-makeauto.c">c</a> : 'a, <a href="#fld-makeauto.d">d</a> : 'a} -&gt; 'a pgl2_auto
  val <a href="#val-identityauto">identityAuto</a> : 'a uni_field -&gt; 'a pgl2_auto
  val <a href="#val-autocoeffs">autoCoeffs</a> : 'a pgl2_auto -&gt; {<a href="#fld-autocoeffs.a">a</a> : 'a, <a href="#fld-autocoeffs.b">b</a> : 'a, <a href="#fld-autocoeffs.c">c</a> : 'a, <a href="#fld-autocoeffs.d">d</a> : 'a}
  val <a href="#val-autoequal">autoEqual</a> : 'a uni_field * 'a pgl2_auto * 'a pgl2_auto -&gt; bool
  val <a href="#val-applyauto">applyAuto</a> : 'a uni_field * 'a pgl2_auto * 'a uni_elt -&gt; 'a uni_elt
  val <a href="#val-composeauto">composeAuto</a> : 'a uni_field * 'a pgl2_auto * 'a pgl2_auto -&gt; 'a pgl2_auto
  val <a href="#val-invertauto">invertAuto</a> : 'a uni_field * 'a pgl2_auto -&gt; 'a pgl2_auto
  val <a href="#val-autotohom">autoToHom</a> : 'a uni_field * 'a pgl2_auto -&gt; ('a uni_elt, 'a uni_elt) MathMap.hom
  val <a href="#val-autotoiso">autoToIso</a> : 'a uni_field * 'a pgl2_auto -&gt; ('a uni_elt, 'a uni_elt) MathMap.iso
  val <a href="#val-createmulti">createMulti</a> : 'a RingCtx.field_ctx * string vector -&gt; 'a multi_field
  val <a href="#val-createmultifinitefield">createMultiFiniteField</a> : 'a RingCtx.finite_field_ctx * string vector -&gt; 'a multi_field
  val <a href="#val-createmultirat">createMultiRat</a> : string vector -&gt; Rational.t multi_field
  val <a href="#val-multibasectx">multiBaseCtx</a> : 'a multi_field -&gt; 'a RingCtx.field_ctx
  val <a href="#val-multispec">multiSpec</a> : 'a multi_field -&gt; MPoly.ring_spec
  val <a href="#val-multinumvars">multiNumVars</a> : 'a multi_field -&gt; int
  val <a href="#val-multizero">multiZero</a> : 'a multi_field -&gt; 'a multi_elt
  val <a href="#val-multione">multiOne</a> : 'a multi_field -&gt; 'a multi_elt
  val <a href="#val-multigen">multiGen</a> : 'a multi_field * int -&gt; 'a multi_elt
  val <a href="#val-multifrombase">multiFromBase</a> : 'a multi_field * 'a -&gt; 'a multi_elt
  val <a href="#val-multifrommpoly">multiFromMPoly</a> : 'a multi_field * 'a MPoly.mpoly -&gt; 'a multi_elt
  val <a href="#val-multimake">multiMake</a> : 'a multi_field * 'a MPoly.mpoly * 'a MPoly.mpoly -&gt; 'a multi_elt
  val <a href="#val-multinumerator">multiNumerator</a> : 'a multi_elt -&gt; 'a MPoly.mpoly
  val <a href="#val-multidenominator">multiDenominator</a> : 'a multi_elt -&gt; 'a MPoly.mpoly
  val <a href="#val-multiiszero">multiIsZero</a> : 'a multi_field * 'a multi_elt -&gt; bool
  val <a href="#val-multiequal">multiEqual</a> : 'a multi_field * 'a multi_elt * 'a multi_elt -&gt; bool
  val <a href="#val-multicompare">multiCompare</a> : 'a multi_field * 'a multi_elt * 'a multi_elt -&gt; order
  val <a href="#val-multiadd">multiAdd</a> : 'a multi_field * 'a multi_elt * 'a multi_elt -&gt; 'a multi_elt
  val <a href="#val-multisub">multiSub</a> : 'a multi_field * 'a multi_elt * 'a multi_elt -&gt; 'a multi_elt
  val <a href="#val-multineg">multiNeg</a> : 'a multi_field * 'a multi_elt -&gt; 'a multi_elt
  val <a href="#val-multimul">multiMul</a> : 'a multi_field * 'a multi_elt * 'a multi_elt -&gt; 'a multi_elt
  val <a href="#val-multiinv">multiInv</a> : 'a multi_field * 'a multi_elt -&gt; 'a multi_elt
  val <a href="#val-multidivf">multiDivF</a> : 'a multi_field * 'a multi_elt * 'a multi_elt -&gt; 'a multi_elt
  val <a href="#val-multipow">multiPow</a> : 'a multi_field * 'a multi_elt * IntInf.int -&gt; 'a multi_elt
  val <a href="#val-multideriv">multiDeriv</a> : 'a multi_field * 'a multi_elt * int -&gt; 'a multi_elt
  val <a href="#val-multievaluate">multiEvaluate</a> : 'a multi_field * 'a multi_elt * 'a vector -&gt; 'a
  val <a href="#val-multisubstitute">multiSubstitute</a> : 'a multi_field * 'a multi_elt * 'a multi_elt vector -&gt; 'a multi_elt
  val <a href="#val-multitostring">multiToString</a> : 'a multi_field * 'a multi_elt -&gt; string
  val <a href="#val-multifieldctx">multiFieldCtx</a> : 'a multi_field -&gt; 'a multi_elt RingCtx.field_ctx
end
</pre>

## Types

### <a name="type-uni_field"></a>`uni_field`

```sml
type 'a uni_field
```

Handle for a univariate rational function field `K(t)`.

### <a name="type-uni_elt"></a>`uni_elt`

```sml
type 'a uni_elt
```

Canonical reduced element `num / den` of univariate `K(t)` with monic `den` and `gcd (num, den) = 1`.

### <a name="type-partial_fraction"></a>`partial_fraction`

```sml
type 'a partial_fraction = {
  polyPart : 'a PolyCtx.poly,
  terms : ('a PolyCtx.poly * int * 'a PolyCtx.poly) list
}
```

Partial fraction decomposition `polyPart + sum (num_i / base_i^exp_i)` with monic `base_i` and `deg num_i < deg base_i`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-partial_fraction.polypart"></a>`polyPart` | `'a PolyCtx.poly` | Integral polynomial quotient part in `K[t]`. |
| <a name="fld-partial_fraction.terms"></a>`terms` | `('a PolyCtx.poly * int * 'a PolyCtx.poly) list` | `(base, exp, num)` proper fraction summands. |

### <a name="type-pgl2_auto"></a>`pgl2_auto`

```sml
type 'a pgl2_auto
```

Canonical Mobius automorphism `t |-> (a*t + b) / (c*t + d)` in `PGL_2(K)`.

### <a name="type-multi_field"></a>`multi_field`

```sml
type 'a multi_field
```

Handle for a multivariate rational function field `K(t_1, ..., t_n)`.

### <a name="type-multi_elt"></a>`multi_elt`

```sml
type 'a multi_elt
```

Canonical reduced element `num / den` of multivariate `K(t_1, ..., t_n)` with GrevLex-monic `den` and `gcd (num, den) = 1`.

## Univariate rational function fields \`K(t)\`

### <a name="val-createuni"></a>`createUni`

```sml
val createUni : 'a RingCtx.field_ctx * string -> 'a uni_field
```

`createUni (baseCtx, varName)` constructs `K(t)` over exact field `baseCtx` with indeterminate `varName`.

**Equivalents** Magma V2.30 H45 `FunctionField(K)`.

### <a name="val-createunifinitefield"></a>`createUniFiniteField`

```sml
val createUniFiniteField : 'a RingCtx.finite_field_ctx * string -> 'a uni_field
```

`createUniFiniteField (ffCtx, varName)` constructs `F_q(t)` with built-in finite-field factorization.

**Equivalents** Magma V2.30 H45 `FunctionField(GF(q))`.

### <a name="val-createunirat"></a>`createUniRat`

```sml
val createUniRat : string -> Rational.t uni_field
```

`createUniRat varName` constructs `Q(t)` with built-in rational polynomial factorization.

**Equivalents** Magma V2.30 H45 `FunctionField(Rationals())`.

### <a name="val-createuniwithfactor"></a>`createUniWithFactor`

```sml
val createUniWithFactor :
    'a RingCtx.field_ctx * string * ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
    -> 'a uni_field
```

`createUniWithFactor (baseCtx, varName, factorUni)` constructs `K(t)` equipped with univariate factorizer `factorUni`.

### <a name="val-unibasectx"></a>`uniBaseCtx`

```sml
val uniBaseCtx : 'a uni_field -> 'a RingCtx.field_ctx
```

`uniBaseCtx f` returns the underlying base [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

### <a name="val-univarname"></a>`uniVarName`

```sml
val uniVarName : 'a uni_field -> string
```

`uniVarName f` returns the name of the indeterminate of `f`.

### <a name="val-unizero"></a>`uniZero`

```sml
val uniZero : 'a uni_field -> 'a uni_elt
```

`uniZero f` returns `0` in `f`.

### <a name="val-unione"></a>`uniOne`

```sml
val uniOne : 'a uni_field -> 'a uni_elt
```

`uniOne f` returns `1` in `f`.

### <a name="val-unigen"></a>`uniGen`

```sml
val uniGen : 'a uni_field -> 'a uni_elt
```

`uniGen f` returns the generator `t` of `f`.

### <a name="val-unifrombase"></a>`uniFromBase`

```sml
val uniFromBase : 'a uni_field * 'a -> 'a uni_elt
```

`uniFromBase (f, c)` embeds base scalar `c` into `f`.

### <a name="val-unifrompoly"></a>`uniFromPoly`

```sml
val uniFromPoly : 'a uni_field * 'a PolyCtx.poly -> 'a uni_elt
```

`uniFromPoly (f, p)` embeds polynomial `p in K[t]` into `f`.

### <a name="val-unimake"></a>`uniMake`

```sml
val uniMake : 'a uni_field * 'a PolyCtx.poly * 'a PolyCtx.poly -> 'a uni_elt
```

`uniMake (f, num, den)` constructs canonical reduced `num / den` in `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `den` is zero.

### <a name="val-unifromratfunc"></a>`uniFromRatFunc`

```sml
val uniFromRatFunc : 'a uni_field * 'a RatFunc.rfrac -> 'a uni_elt
```

`uniFromRatFunc (f, r)` wraps [`RatFunc.rfrac`](../../poly/sig/RAT_FUNC_CTX.md#type-rfrac) value `r` into `f`.

### <a name="val-unitoratfunc"></a>`uniToRatFunc`

```sml
val uniToRatFunc : 'a uni_elt -> 'a RatFunc.rfrac
```

`uniToRatFunc x` extracts the underlying canonical [`RatFunc.rfrac`](../../poly/sig/RAT_FUNC_CTX.md#type-rfrac) value of `x`.

### <a name="val-uninumerator"></a>`uniNumerator`

```sml
val uniNumerator : 'a uni_elt -> 'a PolyCtx.poly
```

`uniNumerator x` returns the reduced numerator polynomial of `x`.

**Equivalents** Magma V2.30 H45 `Numerator`.

### <a name="val-unidenominator"></a>`uniDenominator`

```sml
val uniDenominator : 'a uni_elt -> 'a PolyCtx.poly
```

`uniDenominator x` returns the canonical monic denominator polynomial of `x`.

**Equivalents** Magma V2.30 H45 `Denominator`.

### <a name="val-uniiszero"></a>`uniIsZero`

```sml
val uniIsZero : 'a uni_field * 'a uni_elt -> bool
```

`uniIsZero (f, x)` returns `true` iff `x = 0` in `f`.

### <a name="val-uniequal"></a>`uniEqual`

```sml
val uniEqual : 'a uni_field * 'a uni_elt * 'a uni_elt -> bool
```

`uniEqual (f, a, b)` tests exact equality `a = b` in `f`.

### <a name="val-unicompare"></a>`uniCompare`

```sml
val uniCompare : 'a uni_field * 'a uni_elt * 'a uni_elt -> order
```

`uniCompare (f, a, b)` returns a total canonical ordering on elements of `f`.

### <a name="val-uniadd"></a>`uniAdd`

```sml
val uniAdd : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt
```

`uniAdd (f, a, b)` returns `a + b` in `f`.

### <a name="val-unisub"></a>`uniSub`

```sml
val uniSub : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt
```

`uniSub (f, a, b)` returns `a - b` in `f`.

### <a name="val-unineg"></a>`uniNeg`

```sml
val uniNeg : 'a uni_field * 'a uni_elt -> 'a uni_elt
```

`uniNeg (f, a)` returns `-a` in `f`.

### <a name="val-unimul"></a>`uniMul`

```sml
val uniMul : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt
```

`uniMul (f, a, b)` returns `a * b` in `f`.

### <a name="val-uniinv"></a>`uniInv`

```sml
val uniInv : 'a uni_field * 'a uni_elt -> 'a uni_elt
```

`uniInv (f, a)` returns `1 / a` in `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a = 0`.

### <a name="val-unidivf"></a>`uniDivF`

```sml
val uniDivF : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt
```

`uniDivF (f, a, b)` returns `a / b` in `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `b = 0`.

### <a name="val-unipow"></a>`uniPow`

```sml
val uniPow : 'a uni_field * 'a uni_elt * IntInf.int -> 'a uni_elt
```

`uniPow (f, a, e)` computes `a^e` for signed integer exponent `e`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a = 0` and `e < 0`.

### <a name="val-unideriv"></a>`uniDeriv`

```sml
val uniDeriv : 'a uni_field * 'a uni_elt -> 'a uni_elt
```

`uniDeriv (f, a)` computes the formal derivative `da/dt` in `f`.

**Equivalents** Magma V2.30 H45 `Derivative`.

### <a name="val-unievaluate"></a>`uniEvaluate`

```sml
val uniEvaluate : 'a uni_field * 'a uni_elt * 'a -> 'a
```

`uniEvaluate (f, a, pt)` evaluates `a(pt)` in the base field.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `uniDenominator a` vanishes at `pt`.

**Equivalents** Magma V2.30 H45 `Evaluate`.

### <a name="val-unisubstitute"></a>`uniSubstitute`

```sml
val uniSubstitute : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt
```

`uniSubstitute (f, a, g)` computes the rational substitution `a(g(t))` in `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `uniDenominator a` vanishes at `g`.

### <a name="val-univaluationatpoly"></a>`uniValuationAtPoly`

```sml
val uniValuationAtPoly : 'a uni_field * 'a uni_elt * 'a PolyCtx.poly -> int
```

`uniValuationAtPoly (f, a, p)` returns the exact `p`\-adic valuation `v_p(a)` at non-constant `p in K[t]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `deg p < 1` or `DivByZero` if `a = 0`.

### <a name="val-univaluationatinf"></a>`uniValuationAtInf`

```sml
val uniValuationAtInf : 'a uni_field * 'a uni_elt -> int
```

`uniValuationAtInf (f, a)` returns the infinite valuation `deg(den a) - deg(num a)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a = 0`.

### <a name="val-unitostring"></a>`uniToString`

```sml
val uniToString : 'a uni_field * 'a uni_elt -> string
```

`uniToString (f, a)` formats `a` in canonical ASCII notation using `uniVarName f`.

### <a name="val-unifieldctx"></a>`uniFieldCtx`

```sml
val uniFieldCtx : 'a uni_field -> 'a uni_elt RingCtx.field_ctx
```

`uniFieldCtx f` exposes univariate `K(t)` as a first-class [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

## Partial fraction decomposition

### <a name="val-partialfractions"></a>`partialFractions`

```sml
val partialFractions : 'a uni_field * 'a uni_elt -> 'a partial_fraction
```

`partialFractions (f, a)` computes the partial fraction decomposition of `a` over irreducible factors (or square-free factors when no factorizer is attached).

**Equivalents** Magma V2.30 H45 `PartialFractionDecomposition`.

### <a name="val-partialfractionssqf"></a>`partialFractionsSqf`

```sml
val partialFractionsSqf : 'a uni_field * 'a uni_elt -> 'a partial_fraction
```

`partialFractionsSqf (f, a)` computes the exact square-free partial fraction decomposition of `a` over any base field without polynomial factoring.

**Equivalents** Magma V2.30 H45 `PartialFractionDecomposition`.

### <a name="val-recombinepartialfractions"></a>`recombinePartialFractions`

```sml
val recombinePartialFractions : 'a uni_field * 'a partial_fraction -> 'a uni_elt
```

`recombinePartialFractions (f, pf)` sums `pf` back into a canonical element of `f`.

## Rational automorphisms \`PGL\_2(K)\`

### <a name="val-makeauto"></a>`makeAuto`

```sml
val makeAuto : 'a uni_field * {a : 'a, b : 'a, c : 'a, d : 'a} -> 'a pgl2_auto
```

`makeAuto (f, {a, b, c, d})` constructs canonical Mobius automorphism `t |-> (a*t + b)/(c*t + d)` in `PGL_2(K)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `a*d - b*c = 0`.

**Equivalents** Magma V2.30 H45 `AutomorphismGroup`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeauto.a"></a>`a` | `'a` |  |
| <a name="fld-makeauto.b"></a>`b` | `'a` |  |
| <a name="fld-makeauto.c"></a>`c` | `'a` |  |
| <a name="fld-makeauto.d"></a>`d` | `'a` |  |

### <a name="val-identityauto"></a>`identityAuto`

```sml
val identityAuto : 'a uni_field -> 'a pgl2_auto
```

`identityAuto f` returns the identity automorphism `t |-> t`.

### <a name="val-autocoeffs"></a>`autoCoeffs`

```sml
val autoCoeffs : 'a pgl2_auto -> {a : 'a, b : 'a, c : 'a, d : 'a}
```

`autoCoeffs s` returns the normalized matrix entries `{a, b, c, d}` of `s`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-autocoeffs.a"></a>`a` | `'a` |  |
| <a name="fld-autocoeffs.b"></a>`b` | `'a` |  |
| <a name="fld-autocoeffs.c"></a>`c` | `'a` |  |
| <a name="fld-autocoeffs.d"></a>`d` | `'a` |  |

### <a name="val-autoequal"></a>`autoEqual`

```sml
val autoEqual : 'a uni_field * 'a pgl2_auto * 'a pgl2_auto -> bool
```

`autoEqual (f, s1, s2)` tests exact equality of `s1` and `s2` in `PGL_2(K)`.

### <a name="val-applyauto"></a>`applyAuto`

```sml
val applyAuto : 'a uni_field * 'a pgl2_auto * 'a uni_elt -> 'a uni_elt
```

`applyAuto (f, s, x)` applies automorphism `s` to `x(t)`, returning `x((a*t + b)/(c*t + d))`.

### <a name="val-composeauto"></a>`composeAuto`

```sml
val composeAuto : 'a uni_field * 'a pgl2_auto * 'a pgl2_auto -> 'a pgl2_auto
```

`composeAuto (f, s1, s2)` returns the diagrammatic composite `x |-> applyAuto (f, s2, applyAuto (f, s1, x))`.

### <a name="val-invertauto"></a>`invertAuto`

```sml
val invertAuto : 'a uni_field * 'a pgl2_auto -> 'a pgl2_auto
```

`invertAuto (f, s)` returns the inverse automorphism `s^-1` in `PGL_2(K)`.

### <a name="val-autotohom"></a>`autoToHom`

```sml
val autoToHom : 'a uni_field * 'a pgl2_auto -> ('a uni_elt, 'a uni_elt) MathMap.hom
```

`autoToHom (f, s)` lifts automorphism `s` into a first-class [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom).

### <a name="val-autotoiso"></a>`autoToIso`

```sml
val autoToIso : 'a uni_field * 'a pgl2_auto -> ('a uni_elt, 'a uni_elt) MathMap.iso
```

`autoToIso (f, s)` lifts automorphism `s` into a first-class [`MathMap.iso`](../../algebra/sig/MATH_MAP.md#type-iso).

## Multivariate rational function fields \`K(t\_1, ..., t\_n)\`

### <a name="val-createmulti"></a>`createMulti`

```sml
val createMulti : 'a RingCtx.field_ctx * string vector -> 'a multi_field
```

`createMulti (baseCtx, vars)` constructs `K(t_1, ..., t_n)` over exact field `baseCtx` using [`MPoly.gcdField`](../../poly/sig/MPOLY_CTX.md#val-gcdfield).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `vars` is empty.

**Equivalents** Magma V2.30 H45 `FunctionField(K, n)`.

### <a name="val-createmultifinitefield"></a>`createMultiFiniteField`

```sml
val createMultiFiniteField : 'a RingCtx.finite_field_ctx * string vector -> 'a multi_field
```

`createMultiFiniteField (ffCtx, vars)` constructs `F_q(t_1, ..., t_n)` using [`MPoly.gcdFiniteField`](../../poly/sig/MPOLY_CTX.md#val-gcdfinitefield).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `vars` is empty.

### <a name="val-createmultirat"></a>`createMultiRat`

```sml
val createMultiRat : string vector -> Rational.t multi_field
```

`createMultiRat vars` constructs `Q(t_1, ..., t_n)` using [`MPoly.gcdRat`](../../poly/sig/MPOLY_CTX.md#val-gcdrat).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `vars` is empty.

### <a name="val-multibasectx"></a>`multiBaseCtx`

```sml
val multiBaseCtx : 'a multi_field -> 'a RingCtx.field_ctx
```

`multiBaseCtx f` returns the underlying base [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

### <a name="val-multispec"></a>`multiSpec`

```sml
val multiSpec : 'a multi_field -> MPoly.ring_spec
```

`multiSpec f` returns the multivariate variable specification of `f`.

### <a name="val-multinumvars"></a>`multiNumVars`

```sml
val multiNumVars : 'a multi_field -> int
```

`multiNumVars f` returns the transcendence degree (number of indeterminates) of `f`.

### <a name="val-multizero"></a>`multiZero`

```sml
val multiZero : 'a multi_field -> 'a multi_elt
```

`multiZero f` returns `0` in `f`.

### <a name="val-multione"></a>`multiOne`

```sml
val multiOne : 'a multi_field -> 'a multi_elt
```

`multiOne f` returns `1` in `f`.

### <a name="val-multigen"></a>`multiGen`

```sml
val multiGen : 'a multi_field * int -> 'a multi_elt
```

`multiGen (f, idx)` returns the `idx`\-th indeterminate `t_idx` in `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `idx` is out of bounds.

### <a name="val-multifrombase"></a>`multiFromBase`

```sml
val multiFromBase : 'a multi_field * 'a -> 'a multi_elt
```

`multiFromBase (f, c)` embeds base scalar `c` into `f`.

### <a name="val-multifrommpoly"></a>`multiFromMPoly`

```sml
val multiFromMPoly : 'a multi_field * 'a MPoly.mpoly -> 'a multi_elt
```

`multiFromMPoly (f, p)` embeds multivariate polynomial `p` into `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs differ.

### <a name="val-multimake"></a>`multiMake`

```sml
val multiMake : 'a multi_field * 'a MPoly.mpoly * 'a MPoly.mpoly -> 'a multi_elt
```

`multiMake (f, num, den)` builds canonical coprime `num / den` in `f` with GrevLex-monic `den`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` or `RingMismatch` on zero denominator or mismatched specs.

### <a name="val-multinumerator"></a>`multiNumerator`

```sml
val multiNumerator : 'a multi_elt -> 'a MPoly.mpoly
```

`multiNumerator x` returns the reduced numerator polynomial of `x`.

### <a name="val-multidenominator"></a>`multiDenominator`

```sml
val multiDenominator : 'a multi_elt -> 'a MPoly.mpoly
```

`multiDenominator x` returns the canonical GrevLex-monic denominator polynomial of `x`.

### <a name="val-multiiszero"></a>`multiIsZero`

```sml
val multiIsZero : 'a multi_field * 'a multi_elt -> bool
```

`multiIsZero (f, x)` returns `true` iff `x = 0` in `f`.

### <a name="val-multiequal"></a>`multiEqual`

```sml
val multiEqual : 'a multi_field * 'a multi_elt * 'a multi_elt -> bool
```

`multiEqual (f, a, b)` tests exact equality `a = b` in `f`.

### <a name="val-multicompare"></a>`multiCompare`

```sml
val multiCompare : 'a multi_field * 'a multi_elt * 'a multi_elt -> order
```

`multiCompare (f, a, b)` returns a canonical total ordering on elements of `f`.

### <a name="val-multiadd"></a>`multiAdd`

```sml
val multiAdd : 'a multi_field * 'a multi_elt * 'a multi_elt -> 'a multi_elt
```

`multiAdd (f, a, b)` returns `a + b` in `f`.

### <a name="val-multisub"></a>`multiSub`

```sml
val multiSub : 'a multi_field * 'a multi_elt * 'a multi_elt -> 'a multi_elt
```

`multiSub (f, a, b)` returns `a - b` in `f`.

### <a name="val-multineg"></a>`multiNeg`

```sml
val multiNeg : 'a multi_field * 'a multi_elt -> 'a multi_elt
```

`multiNeg (f, a)` returns `-a` in `f`.

### <a name="val-multimul"></a>`multiMul`

```sml
val multiMul : 'a multi_field * 'a multi_elt * 'a multi_elt -> 'a multi_elt
```

`multiMul (f, a, b)` returns `a * b` in `f`.

### <a name="val-multiinv"></a>`multiInv`

```sml
val multiInv : 'a multi_field * 'a multi_elt -> 'a multi_elt
```

`multiInv (f, a)` returns `1 / a` in `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a = 0`.

### <a name="val-multidivf"></a>`multiDivF`

```sml
val multiDivF : 'a multi_field * 'a multi_elt * 'a multi_elt -> 'a multi_elt
```

`multiDivF (f, a, b)` returns `a / b` in `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `b = 0`.

### <a name="val-multipow"></a>`multiPow`

```sml
val multiPow : 'a multi_field * 'a multi_elt * IntInf.int -> 'a multi_elt
```

`multiPow (f, a, e)` computes `a^e` for signed integer exponent `e`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a = 0` and `e < 0`.

### <a name="val-multideriv"></a>`multiDeriv`

```sml
val multiDeriv : 'a multi_field * 'a multi_elt * int -> 'a multi_elt
```

`multiDeriv (f, a, varIdx)` computes the partial derivative `da / dt_{varIdx}` in `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `varIdx` is out of bounds.

### <a name="val-multievaluate"></a>`multiEvaluate`

```sml
val multiEvaluate : 'a multi_field * 'a multi_elt * 'a vector -> 'a
```

`multiEvaluate (f, a, pt)` evaluates `a(pt)` in the base field.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or `DivByZero` on wrong point length or vanishing denominator.

### <a name="val-multisubstitute"></a>`multiSubstitute`

```sml
val multiSubstitute : 'a multi_field * 'a multi_elt * 'a multi_elt vector -> 'a multi_elt
```

`multiSubstitute (f, a, imgs)` substitutes `t_i |-> imgs[i]` simultaneously into `a`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or `DivByZero` on wrong vector length or vanishing denominator.

### <a name="val-multitostring"></a>`multiToString`

```sml
val multiToString : 'a multi_field * 'a multi_elt -> string
```

`multiToString (f, a)` formats `a` in canonical ASCII notation.

### <a name="val-multifieldctx"></a>`multiFieldCtx`

```sml
val multiFieldCtx : 'a multi_field -> 'a multi_elt RingCtx.field_ctx
```

`multiFieldCtx f` exposes multivariate `K(t_1, ..., t_n)` as a first-class [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

---

<sub>Generated by runedoc from lib/math/funfield/rat\_fun\_field\_sig.sml; do not edit.</sub>
