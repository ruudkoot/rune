# signature MAGMA_FLD_FUN_RAT

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_FLD_FUN_RAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 37 of 37 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_fld\_fun\_sig.sml](../../../../../lib/compat/magma/fields/magma_fld_fun_sig.sml) |

## Synopsis

```sml
signature MAGMA_FLD_FUN_RAT
structure MagmaFldFunRat :> MAGMA_FLD_FUN_RAT where type 'a uni_field = 'a RatFunField.uni_field and type 'a uni_elt = 'a RatFunField.uni_elt and type 'a pgl2_auto = 'a RatFunField.pgl2_auto and type 'a multi_field = 'a RatFunField.multi_field and type 'a multi_elt = 'a RatFunField.multi_elt
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaFldFunRat`](../str/MagmaFldFunRat.md) | Magma V2.30 typed compatibility facades for Rational Function Fields (`H45`), Algebraic Function Fields (`H46`), and Global Function Field CFT, Witt Vectors, and Drinfeld Modules (`H47`). | [lib/compat/magma/fields/magma\_fld\_fun.sml](../../../../../lib/compat/magma/fields/magma_fld_fun.sml) |

Magma V2.30 Rational Function Fields compatibility facade (`H45`).

**Equivalents** Magma V2.30 H45 [`FunctionField`](#val-functionfield), `RationalFunctionField`,
[`Numerator`](#val-numerator), [`Denominator`](#val-denominator), [`Derivative`](#val-derivative), [`Evaluate`](#val-evaluate),
[`PartialFractionDecomposition`](#val-partialfractiondecomposition), `AutomorphismGroup`.

## Interface

<pre>
signature MAGMA_FLD_FUN_RAT =
sig
  type 'a <a href="#type-uni_field">uni_field</a>
  type 'a <a href="#type-uni_elt">uni_elt</a>
  type 'a <a href="#type-partial_fraction">partial_fraction</a> = 'a RatFunField.partial_fraction
  type 'a <a href="#type-pgl2_auto">pgl2_auto</a>
  type 'a <a href="#type-multi_field">multi_field</a>
  type 'a <a href="#type-multi_elt">multi_elt</a>
  val <a href="#val-functionfield">FunctionField</a> : 'a RingCtx.field_ctx * string -&gt; 'a uni_field
  val <a href="#val-functionfieldfinitefield">FunctionFieldFiniteField</a> : 'a RingCtx.finite_field_ctx * string -&gt; 'a uni_field
  val <a href="#val-functionfieldrat">FunctionFieldRat</a> : string -&gt; Rational.t uni_field
  val <a href="#val-multivariatefunctionfield">MultivariateFunctionField</a> : 'a RingCtx.field_ctx * string vector -&gt; 'a multi_field
  val <a href="#val-multivariatefunctionfieldfinitefield">MultivariateFunctionFieldFiniteField</a> : 'a RingCtx.finite_field_ctx * string vector -&gt; 'a multi_field
  val <a href="#val-multivariatefunctionfieldrat">MultivariateFunctionFieldRat</a> : string vector -&gt; Rational.t multi_field
  val <a href="#val-generator">Generator</a> : 'a uni_field -&gt; 'a uni_elt
  val <a href="#val-frompoly">FromPoly</a> : 'a uni_field * 'a PolyCtx.poly -&gt; 'a uni_elt
  val <a href="#val-make">Make</a> : 'a uni_field * 'a PolyCtx.poly * 'a PolyCtx.poly -&gt; 'a uni_elt
  val <a href="#val-numerator">Numerator</a> : 'a uni_elt -&gt; 'a PolyCtx.poly
  val <a href="#val-denominator">Denominator</a> : 'a uni_elt -&gt; 'a PolyCtx.poly
  val <a href="#val-add">Add</a> : 'a uni_field * 'a uni_elt * 'a uni_elt -&gt; 'a uni_elt
  val <a href="#val-sub">Sub</a> : 'a uni_field * 'a uni_elt * 'a uni_elt -&gt; 'a uni_elt
  val <a href="#val-mul">Mul</a> : 'a uni_field * 'a uni_elt * 'a uni_elt -&gt; 'a uni_elt
  val <a href="#val-exactquotient">ExactQuotient</a> : 'a uni_field * 'a uni_elt * 'a uni_elt -&gt; 'a uni_elt
  val <a href="#val-derivative">Derivative</a> : 'a uni_field * 'a uni_elt -&gt; 'a uni_elt
  val <a href="#val-evaluate">Evaluate</a> : 'a uni_field * 'a uni_elt * 'a -&gt; 'a
  val <a href="#val-substitute">Substitute</a> : 'a uni_field * 'a uni_elt * 'a uni_elt -&gt; 'a uni_elt
  val <a href="#val-valuationatpoly">ValuationAtPoly</a> : 'a uni_field * 'a uni_elt * 'a PolyCtx.poly -&gt; int
  val <a href="#val-valuationatinfinity">ValuationAtInfinity</a> : 'a uni_field * 'a uni_elt -&gt; int
  val <a href="#val-partialfractiondecomposition">PartialFractionDecomposition</a> : 'a uni_field * 'a uni_elt -&gt; 'a partial_fraction
  val <a href="#val-partialfractiondecompositionsqf">PartialFractionDecompositionSqf</a> : 'a uni_field * 'a uni_elt -&gt; 'a partial_fraction
  val <a href="#val-automorphism">Automorphism</a> : 'a uni_field * {<a href="#fld-automorphism.a">a</a> : 'a, <a href="#fld-automorphism.b">b</a> : 'a, <a href="#fld-automorphism.c">c</a> : 'a, <a href="#fld-automorphism.d">d</a> : 'a} -&gt; 'a pgl2_auto
  val <a href="#val-applyautomorphism">ApplyAutomorphism</a> : 'a uni_field * 'a pgl2_auto * 'a uni_elt -&gt; 'a uni_elt
  val <a href="#val-composeautomorphism">ComposeAutomorphism</a> : 'a uni_field * 'a pgl2_auto * 'a pgl2_auto -&gt; 'a pgl2_auto
  val <a href="#val-invertautomorphism">InvertAutomorphism</a> : 'a uni_field * 'a pgl2_auto -&gt; 'a pgl2_auto
  val <a href="#val-multigenerator">MultiGenerator</a> : 'a multi_field * int -&gt; 'a multi_elt
  val <a href="#val-multiadd">MultiAdd</a> : 'a multi_field * 'a multi_elt * 'a multi_elt -&gt; 'a multi_elt
  val <a href="#val-multimul">MultiMul</a> : 'a multi_field * 'a multi_elt * 'a multi_elt -&gt; 'a multi_elt
  val <a href="#val-multidiv">MultiDiv</a> : 'a multi_field * 'a multi_elt * 'a multi_elt -&gt; 'a multi_elt
  val <a href="#val-fieldcontext">FieldContext</a> : 'a uni_field -&gt; 'a uni_elt RingCtx.field_ctx
end
</pre>

### <a name="type-uni_field"></a>`uni_field`

```sml
type 'a uni_field
```

Univariate rational function field `K(t)` ([`RatFunField.uni_field`](../../../math/funfield/sig/RAT_FUN_FIELD.md#type-uni_field)).

### <a name="type-uni_elt"></a>`uni_elt`

```sml
type 'a uni_elt
```

Univariate rational function ([`RatFunField.uni_elt`](../../../math/funfield/sig/RAT_FUN_FIELD.md#type-uni_elt)).

### <a name="type-partial_fraction"></a>`partial_fraction`

```sml
type 'a partial_fraction = 'a RatFunField.partial_fraction
```

Partial fraction decomposition ([`RatFunField.partial_fraction`](../../../math/funfield/sig/RAT_FUN_FIELD.md#type-partial_fraction)).

### <a name="type-pgl2_auto"></a>`pgl2_auto`

```sml
type 'a pgl2_auto
```

`PGL_2(K)` Mobius automorphism ([`RatFunField.pgl2_auto`](../../../math/funfield/sig/RAT_FUN_FIELD.md#type-pgl2_auto)).

### <a name="type-multi_field"></a>`multi_field`

```sml
type 'a multi_field
```

Multivariate rational function field `K(t_1, ..., t_n)` ([`RatFunField.multi_field`](../../../math/funfield/sig/RAT_FUN_FIELD.md#type-multi_field)).

### <a name="type-multi_elt"></a>`multi_elt`

```sml
type 'a multi_elt
```

Multivariate rational function ([`RatFunField.multi_elt`](../../../math/funfield/sig/RAT_FUN_FIELD.md#type-multi_elt)).

### <a name="val-functionfield"></a>`FunctionField`

```sml
val FunctionField : 'a RingCtx.field_ctx * string -> 'a uni_field
```

`FunctionField (baseCtx, varName)` constructs univariate `K(t)`.

### <a name="val-functionfieldfinitefield"></a>`FunctionFieldFiniteField`

```sml
val FunctionFieldFiniteField : 'a RingCtx.finite_field_ctx * string -> 'a uni_field
```

`FunctionFieldFiniteField (ffCtx, varName)` constructs `F_q(t)`.

### <a name="val-functionfieldrat"></a>`FunctionFieldRat`

```sml
val FunctionFieldRat : string -> Rational.t uni_field
```

`FunctionFieldRat varName` constructs `Q(t)`.

### <a name="val-multivariatefunctionfield"></a>`MultivariateFunctionField`

```sml
val MultivariateFunctionField : 'a RingCtx.field_ctx * string vector -> 'a multi_field
```

`MultivariateFunctionField (baseCtx, vars)` constructs `K(t_1, ..., t_n)`.

### <a name="val-multivariatefunctionfieldfinitefield"></a>`MultivariateFunctionFieldFiniteField`

```sml
val MultivariateFunctionFieldFiniteField : 'a RingCtx.finite_field_ctx * string vector -> 'a multi_field
```

`MultivariateFunctionFieldFiniteField (ffCtx, vars)` constructs `F_q(t_1, ..., t_n)`.

### <a name="val-multivariatefunctionfieldrat"></a>`MultivariateFunctionFieldRat`

```sml
val MultivariateFunctionFieldRat : string vector -> Rational.t multi_field
```

`MultivariateFunctionFieldRat vars` constructs `Q(t_1, ..., t_n)`.

### <a name="val-generator"></a>`Generator`

```sml
val Generator : 'a uni_field -> 'a uni_elt
```

`Generator f` returns `t` in univariate `f`.

### <a name="val-frompoly"></a>`FromPoly`

```sml
val FromPoly : 'a uni_field * 'a PolyCtx.poly -> 'a uni_elt
```

`FromPoly (f, p)` embeds `p(t) in K[t]` into `f`.

### <a name="val-make"></a>`Make`

```sml
val Make : 'a uni_field * 'a PolyCtx.poly * 'a PolyCtx.poly -> 'a uni_elt
```

`Make (f, num, den)` constructs canonical coprime `num / den` in `f`.

### <a name="val-numerator"></a>`Numerator`

```sml
val Numerator : 'a uni_elt -> 'a PolyCtx.poly
```

`Numerator x` returns the reduced numerator polynomial of `x`.

### <a name="val-denominator"></a>`Denominator`

```sml
val Denominator : 'a uni_elt -> 'a PolyCtx.poly
```

`Denominator x` returns the canonical monic denominator polynomial of `x`.

### <a name="val-add"></a>`Add`

```sml
val Add : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt
```

`Add (f, a, b)` returns `a + b` in `f`.

### <a name="val-sub"></a>`Sub`

```sml
val Sub : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt
```

`Sub (f, a, b)` returns `a - b` in `f`.

### <a name="val-mul"></a>`Mul`

```sml
val Mul : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt
```

`Mul (f, a, b)` returns `a * b` in `f`.

### <a name="val-exactquotient"></a>`ExactQuotient`

```sml
val ExactQuotient : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt
```

`ExactQuotient (f, a, b)` returns `a / b` in `f`.

**Equivalents** Magma V2.30 [`ExactQuotient`](#val-exactquotient), `/` (`FldFunRat`).

### <a name="val-derivative"></a>`Derivative`

```sml
val Derivative : 'a uni_field * 'a uni_elt -> 'a uni_elt
```

`Derivative (f, a)` computes `da / dt` in `f`.

### <a name="val-evaluate"></a>`Evaluate`

```sml
val Evaluate : 'a uni_field * 'a uni_elt * 'a -> 'a
```

`Evaluate (f, a, pt)` evaluates `a(pt)` in the base field.

### <a name="val-substitute"></a>`Substitute`

```sml
val Substitute : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt
```

`Substitute (f, a, g)` evaluates `a(g(t))` in `f`.

### <a name="val-valuationatpoly"></a>`ValuationAtPoly`

```sml
val ValuationAtPoly : 'a uni_field * 'a uni_elt * 'a PolyCtx.poly -> int
```

`ValuationAtPoly (f, a, p)` computes `v_p(a)`.

### <a name="val-valuationatinfinity"></a>`ValuationAtInfinity`

```sml
val ValuationAtInfinity : 'a uni_field * 'a uni_elt -> int
```

`ValuationAtInfinity (f, a)` computes `deg(den a) - deg(num a)`.

### <a name="val-partialfractiondecomposition"></a>`PartialFractionDecomposition`

```sml
val PartialFractionDecomposition : 'a uni_field * 'a uni_elt -> 'a partial_fraction
```

`PartialFractionDecomposition (f, a)` decomposes `a` into irreducible partial fractions.

### <a name="val-partialfractiondecompositionsqf"></a>`PartialFractionDecompositionSqf`

```sml
val PartialFractionDecompositionSqf : 'a uni_field * 'a uni_elt -> 'a partial_fraction
```

`PartialFractionDecompositionSqf (f, a)` decomposes `a` into square-free partial fractions.

### <a name="val-automorphism"></a>`Automorphism`

```sml
val Automorphism : 'a uni_field * {a : 'a, b : 'a, c : 'a, d : 'a} -> 'a pgl2_auto
```

`Automorphism (f, coeffs)` constructs a Mobius automorphism `t |-> (a*t + b)/(c*t + d)` in `PGL_2(K)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-automorphism.a"></a>`a` | `'a` |  |
| <a name="fld-automorphism.b"></a>`b` | `'a` |  |
| <a name="fld-automorphism.c"></a>`c` | `'a` |  |
| <a name="fld-automorphism.d"></a>`d` | `'a` |  |

### <a name="val-applyautomorphism"></a>`ApplyAutomorphism`

```sml
val ApplyAutomorphism : 'a uni_field * 'a pgl2_auto * 'a uni_elt -> 'a uni_elt
```

`ApplyAutomorphism (f, s, x)` applies Mobius automorphism `s` to `x`.

### <a name="val-composeautomorphism"></a>`ComposeAutomorphism`

```sml
val ComposeAutomorphism : 'a uni_field * 'a pgl2_auto * 'a pgl2_auto -> 'a pgl2_auto
```

`ComposeAutomorphism (f, s1, s2)` composes `s1` and `s2` in `PGL_2(K)`.

### <a name="val-invertautomorphism"></a>`InvertAutomorphism`

```sml
val InvertAutomorphism : 'a uni_field * 'a pgl2_auto -> 'a pgl2_auto
```

`InvertAutomorphism (f, s)` returns `s^-1` in `PGL_2(K)`.

### <a name="val-multigenerator"></a>`MultiGenerator`

```sml
val MultiGenerator : 'a multi_field * int -> 'a multi_elt
```

`MultiGenerator (f, idx)` returns the `idx`\-th indeterminate of multivariate `f`.

### <a name="val-multiadd"></a>`MultiAdd`

```sml
val MultiAdd : 'a multi_field * 'a multi_elt * 'a multi_elt -> 'a multi_elt
```

`MultiAdd (f, a, b)` returns `a + b` in multivariate `f`.

### <a name="val-multimul"></a>`MultiMul`

```sml
val MultiMul : 'a multi_field * 'a multi_elt * 'a multi_elt -> 'a multi_elt
```

`MultiMul (f, a, b)` returns `a * b` in multivariate `f`.

### <a name="val-multidiv"></a>`MultiDiv`

```sml
val MultiDiv : 'a multi_field * 'a multi_elt * 'a multi_elt -> 'a multi_elt
```

`MultiDiv (f, a, b)` returns `a / b` in multivariate `f`.

### <a name="val-fieldcontext"></a>`FieldContext`

```sml
val FieldContext : 'a uni_field -> 'a uni_elt RingCtx.field_ctx
```

`FieldContext f` exposes univariate `f` as a [`RingCtx.field_ctx`](../../../math/algebra/sig/RING_CTX.md#type-field_ctx).

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_fld\_fun\_sig.sml; do not edit.</sub>
