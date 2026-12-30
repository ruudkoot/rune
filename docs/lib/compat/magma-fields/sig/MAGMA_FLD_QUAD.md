# signature MAGMA_FLD_QUAD

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_FLD_QUAD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_fld\_num\_sig.sml](../../../../../lib/compat/magma/fields/magma_fld_num_sig.sml) |

## Synopsis

```sml
signature MAGMA_FLD_QUAD
structure MagmaFldQuad :> MAGMA_FLD_QUAD where type quad_elt = QuadField.quad_elt
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaFldQuad`](../str/MagmaFldQuad.md) | Magma V2.30 typed Quadratic Fields compatibility facade (`H37`). | [lib/compat/magma/fields/magma\_fld\_num.sml](../../../../../lib/compat/magma/fields/magma_fld_num.sml) |

Magma V2.30 Quadratic Fields compatibility facade (`H37`).

**Equivalents** Magma V2.30 H37 [`QuadraticField`](#val-quadraticfield), [`FundamentalDiscriminant`](#val-fundamentaldiscriminant),
[`DefiningPolynomial`](#val-definingpolynomial), [`FundamentalUnit`](#val-fundamentalunit), [`UnitNorm`](#val-unitnorm), [`Regulator`](#val-regulator),
[`ClassGroup`](#val-classgroup), [`ClassNumber`](#val-classnumber), [`ContinuedFraction`](#val-continuedfraction), [`NormEquation`](#val-normequation),
[`HilbertClassField`](#val-hilbertclassfield), [`RayClassField`](#val-rayclassfield).

## Interface

<pre>
signature MAGMA_FLD_QUAD =
sig
  eqtype <a href="#type-quad_elt">quad_elt</a>
  type <a href="#type-quad_cf">quad_cf</a> = NfExt.quad_cf
  type <a href="#type-quad_fund_unit">quad_fund_unit</a> = NfExt.quad_fund_unit
  type <a href="#type-class_unit">class_unit</a> = QuadField.class_unit
  val <a href="#val-quadraticfield">QuadraticField</a> : IntInf.int -&gt; Nf.t
  val <a href="#val-fundamentaldiscriminant">FundamentalDiscriminant</a> : Rational.t -&gt; IntInf.int
  val <a href="#val-definingpolynomial">DefiningPolynomial</a> : IntInf.int -&gt; IntPoly.t
  val <a href="#val-generator">Generator</a> : IntInf.int -&gt; quad_elt
  val <a href="#val-fundamentalunit">FundamentalUnit</a> : IntInf.int -&gt; quad_fund_unit
  val <a href="#val-unitnorm">UnitNorm</a> : IntInf.int -&gt; int
  val <a href="#val-regulator">Regulator</a> : int -&gt; IntInf.int -&gt; RealBall.t
  val <a href="#val-classgroup">ClassGroup</a> : int -&gt; IntInf.int -&gt; class_unit
  val <a href="#val-classnumber">ClassNumber</a> : int -&gt; IntInf.int -&gt; IntInf.int
  val <a href="#val-continuedfraction">ContinuedFraction</a> : IntInf.int -&gt; quad_cf
  val <a href="#val-normequation">NormEquation</a> : IntInf.int * IntInf.int -&gt; {<a href="#fld-normequation.field">field</a> : Nf.t, <a href="#fld-normequation.solutions">solutions</a> : Nf.elt list}
  val <a href="#val-hilbertclassfield">HilbertClassField</a> : IntInf.int -&gt; IntPoly.t
  val <a href="#val-rayclassfield">RayClassField</a> : IntInf.int * IntInf.int -&gt; IntPoly.t
end
</pre>

### <a name="type-quad_elt"></a>`quad_elt`

```sml
eqtype quad_elt
```

Quadratic integer element ([`QuadField.quad_elt`](../../../math/nf/sig/QUAD_FIELD.md#type-quad_elt)).

### <a name="type-quad_cf"></a>`quad_cf`

```sml
type quad_cf = NfExt.quad_cf
```

Periodic continued fraction record ([`NfExt.quad_cf`](../../../math/nf/sig/NF_EXT.md#type-quad_cf)).

### <a name="type-quad_fund_unit"></a>`quad_fund_unit`

```sml
type quad_fund_unit = NfExt.quad_fund_unit
```

Fundamental unit descriptor ([`NfExt.quad_fund_unit`](../../../math/nf/sig/NF_EXT.md#type-quad_fund_unit)).

### <a name="type-class_unit"></a>`class_unit`

```sml
type class_unit = QuadField.class_unit
```

Quadratic class-unit record ([`QuadField.class_unit`](../../../math/nf/sig/QUAD_FIELD.md#type-class_unit)).

### <a name="val-quadraticfield"></a>`QuadraticField`

```sml
val QuadraticField : IntInf.int -> Nf.t
```

`QuadraticField d` initializes the quadratic number field `Q(sqrt(d))` as an [`Nf.t`](../../../math/nf/sig/NF.md#type-t).

### <a name="val-fundamentaldiscriminant"></a>`FundamentalDiscriminant`

```sml
val FundamentalDiscriminant : Rational.t -> IntInf.int
```

`FundamentalDiscriminant x` returns the fundamental discriminant of `Q(sqrt(x))`.

### <a name="val-definingpolynomial"></a>`DefiningPolynomial`

```sml
val DefiningPolynomial : IntInf.int -> IntPoly.t
```

`DefiningPolynomial d` returns the canonical quadratic polynomial of discriminant `d`.

### <a name="val-generator"></a>`Generator`

```sml
val Generator : IntInf.int -> quad_elt
```

`Generator d` returns the canonical quadratic integer generator `w_d`.

### <a name="val-fundamentalunit"></a>`FundamentalUnit`

```sml
val FundamentalUnit : IntInf.int -> quad_fund_unit
```

`FundamentalUnit d` returns the fundamental unit descriptor for real quadratic discriminant `d > 0`.

### <a name="val-unitnorm"></a>`UnitNorm`

```sml
val UnitNorm : IntInf.int -> int
```

`UnitNorm d` returns the norm `N(epsilon)` in `{~1, 1}` of the fundamental unit for `d > 0`.

### <a name="val-regulator"></a>`Regulator`

```sml
val Regulator : int -> IntInf.int -> RealBall.t
```

`Regulator prec d` computes the regulator `ln(epsilon)` at `prec` bits for `d > 0`.

### <a name="val-classgroup"></a>`ClassGroup`

```sml
val ClassGroup : int -> IntInf.int -> class_unit
```

`ClassGroup prec d` computes the class group, generators, and regulator for discriminant `d`.

### <a name="val-classnumber"></a>`ClassNumber`

```sml
val ClassNumber : int -> IntInf.int -> IntInf.int
```

`ClassNumber prec d` returns the class number `h(d)`.

### <a name="val-continuedfraction"></a>`ContinuedFraction`

```sml
val ContinuedFraction : IntInf.int -> quad_cf
```

`ContinuedFraction d` computes the exact periodic continued fraction of `w_d` for `d > 0`.

### <a name="val-normequation"></a>`NormEquation`

```sml
val NormEquation : IntInf.int * IntInf.int -> {field : Nf.t, solutions : Nf.elt list}
```

`NormEquation (d, m)` finds all integral solutions (up to units) to `N(alpha) = m` for fundamental discriminant `d`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normequation.field"></a>`field` | `Nf.t` |  |
| <a name="fld-normequation.solutions"></a>`solutions` | `Nf.elt list` |  |

### <a name="val-hilbertclassfield"></a>`HilbertClassField`

```sml
val HilbertClassField : IntInf.int -> IntPoly.t
```

`HilbertClassField d` returns a defining polynomial over `Q` of the Hilbert class field of `Q(sqrt(d))`.

### <a name="val-rayclassfield"></a>`RayClassField`

```sml
val RayClassField : IntInf.int * IntInf.int -> IntPoly.t
```

`RayClassField (d, conductor)` returns a defining polynomial of the ray class field modulo `conductor`.

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_fld\_num\_sig.sml; do not edit.</sub>
