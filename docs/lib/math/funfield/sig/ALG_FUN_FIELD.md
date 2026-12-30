# signature ALG_FUN_FIELD

[Function Fields](../README.md) &rsaquo; Mathematics &rsaquo; **ALG_FUN_FIELD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 62 of 62 entries documented |
| Tests | not listed |
| Source | [lib/math/funfield/alg\_fun\_field\_sig.sml](../../../../../lib/math/funfield/alg_fun_field_sig.sml) |

## Synopsis

```sml
signature ALG_FUN_FIELD
structure AlgFunField :> ALG_FUN_FIELD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AlgFunField`](../str/AlgFunField.md) |  | [lib/math/funfield/alg\_fun\_field.sml](../../../../../lib/math/funfield/alg_fun_field.sml) |

Algebraic function fields `F = K(x)[y]/(f(x, y))` and relative towers
`F / E / K(x)` over finite fields, rationals, and general exact fields,
supporting exact element arithmetic, norm, trace, minimal polynomials,
representation matrices, discriminants, separability, exact constant fields,
genus, and [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) adapters.

**Equivalents** Magma V2.30 H46 `FunctionField`, `ext`, `Degree`, `Genus`,
`ExactConstantField`, `Discriminant`, `IsSeparable`, `Norm`, `Trace`,
`MinimalPolynomial`, `RepresentationMatrix`, `Differentiation`.

## Contents

[Types](#types) &middot;
[Field construction](#field-construction) &middot;
[Field inspection and structural invariants](#field-inspection-and-structural-invariants) &middot;
[Element construction and exact arithmetic](#element-construction-and-exact-arithmetic) &middot;
[Representation matrices, norm, trace, minimal polynomials, and derivation](#representation-matrices-norm-trace-minimal-polynomials-and-derivation)

## Interface

<pre>
signature ALG_FUN_FIELD =
sig
  type 'a <a href="#type-field">field</a>
  type 'a <a href="#type-elt">elt</a>
  type 'a <a href="#type-constant_field_info">constant_field_info</a> = {
    <a href="#fld-constant_field_info.degree">degree</a> : int,
    <a href="#fld-constant_field_info.basis">basis</a> : 'a elt vector,
    <a href="#fld-constant_field_info.generator">generator</a> : 'a elt,
    <a href="#fld-constant_field_info.minpoly">minPoly</a> : 'a PolyCtx.poly
  }
  type 'a <a href="#type-tower_ext">tower_ext</a> = {
    <a href="#fld-tower_ext.basefield">baseField</a> : 'a field,
    <a href="#fld-tower_ext.extfield">extField</a> : 'a field,
    <a href="#fld-tower_ext.embed">embed</a> : ('a elt, 'a elt) MathMap.hom,
    <a href="#fld-tower_ext.relgen">relGen</a> : 'a elt,
    <a href="#fld-tower_ext.reldegree">relDegree</a> : int
  }
  val <a href="#val-createfinitefield">createFiniteField</a> :
      FunFieldBudget.t
      * 'a RingCtx.finite_field_ctx
      * 'a RatFunc.rfrac PolyCtx.poly
      * {<a href="#fld-createfinitefield.xname">xName</a> : string, <a href="#fld-createfinitefield.yname">yName</a> : string}
      -&gt; 'a field
  val <a href="#val-createfinitefieldpoly">createFiniteFieldPoly</a> :
      FunFieldBudget.t
      * 'a RingCtx.finite_field_ctx
      * 'a PolyCtx.poly PolyCtx.poly
      * {<a href="#fld-createfinitefieldpoly.xname">xName</a> : string, <a href="#fld-createfinitefieldpoly.yname">yName</a> : string}
      -&gt; 'a field
  val <a href="#val-createrat">createRat</a> :
      FunFieldBudget.t
      * Rational.t RatFunc.rfrac PolyCtx.poly
      * {<a href="#fld-createrat.xname">xName</a> : string, <a href="#fld-createrat.yname">yName</a> : string}
      -&gt; Rational.t field
  val <a href="#val-createratpoly">createRatPoly</a> :
      FunFieldBudget.t
      * Rational.t PolyCtx.poly PolyCtx.poly
      * {<a href="#fld-createratpoly.xname">xName</a> : string, <a href="#fld-createratpoly.yname">yName</a> : string}
      -&gt; Rational.t field
  val <a href="#val-create">create</a> :
      FunFieldBudget.t
      * 'a RingCtx.field_ctx
      * 'a RatFunc.rfrac PolyCtx.poly
      * {<a href="#fld-create.xname">xName</a> : string, <a href="#fld-create.yname">yName</a> : string}
      -&gt; 'a field
  val <a href="#val-createwithfactor">createWithFactor</a> :
      FunFieldBudget.t
      * 'a RingCtx.field_ctx
      * ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list)
      * 'a RatFunc.rfrac PolyCtx.poly
      * {<a href="#fld-createwithfactor.xname">xName</a> : string, <a href="#fld-createwithfactor.yname">yName</a> : string}
      -&gt; 'a field
  val <a href="#val-frombivariatefinitefield">fromBivariateFiniteField</a> :
      FunFieldBudget.t
      * 'a RingCtx.finite_field_ctx
      * 'a MPoly.mpoly
      * {<a href="#fld-frombivariatefinitefield.xvar">xVar</a> : int, <a href="#fld-frombivariatefinitefield.yvar">yVar</a> : int}
      -&gt; 'a field
  val <a href="#val-frombivariaterat">fromBivariateRat</a> :
      FunFieldBudget.t
      * Rational.t MPoly.mpoly
      * {<a href="#fld-frombivariaterat.xvar">xVar</a> : int, <a href="#fld-frombivariaterat.yvar">yVar</a> : int}
      -&gt; Rational.t field
  val <a href="#val-extend">extend</a> : 'a field * 'a elt PolyCtx.poly * string -&gt; 'a tower_ext
  val <a href="#val-budget">budget</a> : 'a field -&gt; FunFieldBudget.t
  val <a href="#val-basectx">baseCtx</a> : 'a field -&gt; 'a RingCtx.field_ctx
  val <a href="#val-baseratfuncctx">baseRatFuncCtx</a> : 'a field -&gt; 'a RatFunc.rfrac RingCtx.field_ctx
  val <a href="#val-finitefieldopt">finiteFieldOpt</a> : 'a field -&gt; 'a RingCtx.finite_field_ctx option
  val <a href="#val-varnames">varNames</a> : 'a field -&gt; {<a href="#fld-varnames.xname">xName</a> : string, <a href="#fld-varnames.yname">yName</a> : string}
  val <a href="#val-degree">degree</a> : 'a field -&gt; int
  val <a href="#val-definingpoly">definingPoly</a> : 'a field -&gt; 'a RatFunc.rfrac PolyCtx.poly
  val <a href="#val-integraldefiningpoly">integralDefiningPoly</a> : 'a field -&gt; 'a PolyCtx.poly PolyCtx.poly
  val <a href="#val-integralscale">integralScale</a> : 'a field -&gt; 'a PolyCtx.poly
  val <a href="#val-infinitedefiningpoly">infiniteDefiningPoly</a> : 'a field -&gt; 'a PolyCtx.poly PolyCtx.poly
  val <a href="#val-infinitescaleexp">infiniteScaleExp</a> : 'a field -&gt; int
  val <a href="#val-discriminant">discriminant</a> : 'a field -&gt; 'a RatFunc.rfrac
  val <a href="#val-isseparable">isSeparable</a> : 'a field -&gt; bool
  val <a href="#val-isglobal">isGlobal</a> : 'a field -&gt; bool
  val <a href="#val-exactconstantfield">exactConstantField</a> : 'a field -&gt; 'a constant_field_info
  val <a href="#val-exactconstantdegree">exactConstantDegree</a> : 'a field -&gt; int
  val <a href="#val-genus">genus</a> : 'a field -&gt; int
  val <a href="#val-factorbasepoly">factorBasePoly</a> : 'a field * 'a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list
  val <a href="#val-factorextpoly">factorExtPoly</a> :
      'a field * 'a PolyCtx.poly * 'a PolyCtx.poly PolyCtx.poly
      -&gt; 'a PolyCtx.poly * ('a PolyCtx.poly PolyCtx.poly * int) list
  val <a href="#val-zero">zero</a> : 'a field -&gt; 'a elt
  val <a href="#val-one">one</a> : 'a field -&gt; 'a elt
  val <a href="#val-basegen">baseGen</a> : 'a field -&gt; 'a elt
  val <a href="#val-gen">gen</a> : 'a field -&gt; 'a elt
  val <a href="#val-frombase">fromBase</a> : 'a field * 'a -&gt; 'a elt
  val <a href="#val-frombasepoly">fromBasePoly</a> : 'a field * 'a PolyCtx.poly -&gt; 'a elt
  val <a href="#val-fromratfunc">fromRatFunc</a> : 'a field * 'a RatFunc.rfrac -&gt; 'a elt
  val <a href="#val-fromcoeffs">fromCoeffs</a> : 'a field * 'a RatFunc.rfrac vector -&gt; 'a elt
  val <a href="#val-tocoeffs">toCoeffs</a> : 'a field * 'a elt -&gt; 'a RatFunc.rfrac vector
  val <a href="#val-iszero">isZero</a> : 'a field * 'a elt -&gt; bool
  val <a href="#val-equal">equal</a> : 'a field * 'a elt * 'a elt -&gt; bool
  val <a href="#val-compare">compare</a> : 'a field * 'a elt * 'a elt -&gt; order
  val <a href="#val-add">add</a> : 'a field * 'a elt * 'a elt -&gt; 'a elt
  val <a href="#val-sub">sub</a> : 'a field * 'a elt * 'a elt -&gt; 'a elt
  val <a href="#val-neg">neg</a> : 'a field * 'a elt -&gt; 'a elt
  val <a href="#val-mul">mul</a> : 'a field * 'a elt * 'a elt -&gt; 'a elt
  val <a href="#val-inv">inv</a> : 'a field * 'a elt -&gt; 'a elt
  val <a href="#val-divf">divF</a> : 'a field * 'a elt * 'a elt -&gt; 'a elt
  val <a href="#val-pow">pow</a> : 'a field * 'a elt * IntInf.int -&gt; 'a elt
  val <a href="#val-tostring">toString</a> : 'a field * 'a elt -&gt; string
  val <a href="#val-representationmatrix">representationMatrix</a> : 'a field * 'a elt -&gt; 'a RatFunc.rfrac MatCtx.mat
  val <a href="#val-trace">trace</a> : 'a field * 'a elt -&gt; 'a RatFunc.rfrac
  val <a href="#val-norm">norm</a> : 'a field * 'a elt -&gt; 'a RatFunc.rfrac
  val <a href="#val-charpoly">charPoly</a> : 'a field * 'a elt -&gt; 'a RatFunc.rfrac PolyCtx.poly
  val <a href="#val-minpoly">minPoly</a> : 'a field * 'a elt -&gt; 'a RatFunc.rfrac PolyCtx.poly
  val <a href="#val-derivbase">derivBase</a> : 'a field * 'a elt -&gt; 'a elt
  val <a href="#val-reltrace">relTrace</a> : 'a tower_ext * 'a elt -&gt; 'a elt
  val <a href="#val-relnorm">relNorm</a> : 'a tower_ext * 'a elt -&gt; 'a elt
  val <a href="#val-relminpoly">relMinPoly</a> : 'a tower_ext * 'a elt -&gt; 'a elt PolyCtx.poly
  val <a href="#val-fieldctx">fieldCtx</a> : 'a field -&gt; 'a elt RingCtx.field_ctx
end
</pre>

## Types

### <a name="type-field"></a>`field`

```sml
type 'a field
```

Handle for an algebraic function field `F = K(x)[y]/(f(x, y))`.

### <a name="type-elt"></a>`elt`

```sml
type 'a elt
```

Element of an algebraic function field represented in the power basis `1, y, ..., y^(n-1)` over `K(x)`.

### <a name="type-constant_field_info"></a>`constant_field_info`

```sml
type 'a constant_field_info = {
  degree : int,
  basis : 'a elt vector,
  generator : 'a elt,
  minPoly : 'a PolyCtx.poly
}
```

Exact constant field `K_tilde = O_{F,fin} cap O_{F,oo}` inside `F`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-constant_field_info.degree"></a>`degree` | `int` | Constant field extension degree `[K_tilde : K]`. |
| <a name="fld-constant_field_info.basis"></a>`basis` | `'a elt vector` | `K`\-basis of `K_tilde` inside `F`. |
| <a name="fld-constant_field_info.generator"></a>`generator` | `'a elt` | Primitive generator of `K_tilde` over `K`. |
| <a name="fld-constant_field_info.minpoly"></a>`minPoly` | `'a PolyCtx.poly` | Monic irreducible minimal polynomial of `generator` over `K`. |

### <a name="type-tower_ext"></a>`tower_ext`

```sml
type 'a tower_ext = {
  baseField : 'a field,
  extField : 'a field,
  embed : ('a elt, 'a elt) MathMap.hom,
  relGen : 'a elt,
  relDegree : int
}
```

Relative extension tower `F / E / K(x)` presented over a primitive absolute generator together with the embedding `E -> F`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tower_ext.basefield"></a>`baseField` | `'a field` | Intermediate algebraic function field `E`. |
| <a name="fld-tower_ext.extfield"></a>`extField` | `'a field` | Absolute representation of the top function field `F`. |
| <a name="fld-tower_ext.embed"></a>`embed` | `('a elt, 'a elt) MathMap.hom` | Field embedding `E -> F`. |
| <a name="fld-tower_ext.relgen"></a>`relGen` | `'a elt` | Image of the relative generator `z` in `F`. |
| <a name="fld-tower_ext.reldegree"></a>`relDegree` | `int` | Relative degree `[F : E]`. |

## Field construction

### <a name="val-createfinitefield"></a>`createFiniteField`

```sml
val createFiniteField :
    FunFieldBudget.t
    * 'a RingCtx.finite_field_ctx
    * 'a RatFunc.rfrac PolyCtx.poly
    * {xName : string, yName : string}
    -> 'a field
```

`createFiniteField (bdg, ffCtx, defPoly, names)` builds `F = F_q(x)[y]/(defPoly)` over finite field `ffCtx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotIrreducible`, or `Budget` on invalid defining polynomial.

**Equivalents** Magma V2.30 H46 `FunctionField(f)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createfinitefield.xname"></a>`xName` | `string` |  |
| <a name="fld-createfinitefield.yname"></a>`yName` | `string` |  |

### <a name="val-createfinitefieldpoly"></a>`createFiniteFieldPoly`

```sml
val createFiniteFieldPoly :
    FunFieldBudget.t
    * 'a RingCtx.finite_field_ctx
    * 'a PolyCtx.poly PolyCtx.poly
    * {xName : string, yName : string}
    -> 'a field
```

`createFiniteFieldPoly (bdg, ffCtx, defPoly, names)` builds `F_q(x)[y]/(defPoly)` from a polynomial in `F_q[x][y]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotIrreducible`, or `Budget` on invalid defining polynomial.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createfinitefieldpoly.xname"></a>`xName` | `string` |  |
| <a name="fld-createfinitefieldpoly.yname"></a>`yName` | `string` |  |

### <a name="val-createrat"></a>`createRat`

```sml
val createRat :
    FunFieldBudget.t
    * Rational.t RatFunc.rfrac PolyCtx.poly
    * {xName : string, yName : string}
    -> Rational.t field
```

`createRat (bdg, defPoly, names)` builds `F = Q(x)[y]/(defPoly)` over the rational numbers.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotIrreducible`, or `Budget` on invalid defining polynomial.

**Equivalents** Magma V2.30 H46 `FunctionField(f)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createrat.xname"></a>`xName` | `string` |  |
| <a name="fld-createrat.yname"></a>`yName` | `string` |  |

### <a name="val-createratpoly"></a>`createRatPoly`

```sml
val createRatPoly :
    FunFieldBudget.t
    * Rational.t PolyCtx.poly PolyCtx.poly
    * {xName : string, yName : string}
    -> Rational.t field
```

`createRatPoly (bdg, defPoly, names)` builds `Q(x)[y]/(defPoly)` from a polynomial in `Q[x][y]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotIrreducible`, or `Budget` on invalid defining polynomial.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createratpoly.xname"></a>`xName` | `string` |  |
| <a name="fld-createratpoly.yname"></a>`yName` | `string` |  |

### <a name="val-create"></a>`create`

```sml
val create :
    FunFieldBudget.t
    * 'a RingCtx.field_ctx
    * 'a RatFunc.rfrac PolyCtx.poly
    * {xName : string, yName : string}
    -> 'a field
```

`create (bdg, baseCtx, defPoly, names)` builds `F = K(x)[y]/(defPoly)` over an arbitrary exact field `baseCtx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `defPoly` has degree `< 1` or exceeds `bdg`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-create.xname"></a>`xName` | `string` |  |
| <a name="fld-create.yname"></a>`yName` | `string` |  |

### <a name="val-createwithfactor"></a>`createWithFactor`

```sml
val createWithFactor :
    FunFieldBudget.t
    * 'a RingCtx.field_ctx
    * ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
    * 'a RatFunc.rfrac PolyCtx.poly
    * {xName : string, yName : string}
    -> 'a field
```

`createWithFactor (bdg, baseCtx, factorUni, defPoly, names)` builds `K(x)[y]/(defPoly)` with univariate base factorizer `factorUni`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` on invalid inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createwithfactor.xname"></a>`xName` | `string` |  |
| <a name="fld-createwithfactor.yname"></a>`yName` | `string` |  |

### <a name="val-frombivariatefinitefield"></a>`fromBivariateFiniteField`

```sml
val fromBivariateFiniteField :
    FunFieldBudget.t
    * 'a RingCtx.finite_field_ctx
    * 'a MPoly.mpoly
    * {xVar : int, yVar : int}
    -> 'a field
```

`fromBivariateFiniteField (bdg, ffCtx, poly, vars)` builds `F_q(x)[y]/(poly(x, y))` from bivariate polynomial `poly`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotIrreducible`, or `Budget` on invalid bivariate polynomial.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frombivariatefinitefield.xvar"></a>`xVar` | `int` |  |
| <a name="fld-frombivariatefinitefield.yvar"></a>`yVar` | `int` |  |

### <a name="val-frombivariaterat"></a>`fromBivariateRat`

```sml
val fromBivariateRat :
    FunFieldBudget.t
    * Rational.t MPoly.mpoly
    * {xVar : int, yVar : int}
    -> Rational.t field
```

`fromBivariateRat (bdg, poly, vars)` builds `Q(x)[y]/(poly(x, y))` from bivariate rational polynomial `poly`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotIrreducible`, or `Budget` on invalid bivariate polynomial.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frombivariaterat.xvar"></a>`xVar` | `int` |  |
| <a name="fld-frombivariaterat.yvar"></a>`yVar` | `int` |  |

### <a name="val-extend"></a>`extend`

```sml
val extend : 'a field * 'a elt PolyCtx.poly * string -> 'a tower_ext
```

`extend (base, relPoly, genName)` constructs tower `F = base[z]/(relPoly(z))` and returns its primitive absolute model and embedding.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotIrreducible`, or `Budget` on invalid relative polynomial.

**Equivalents** Magma V2.30 H46 `ext<E | relPoly>`.

## Field inspection and structural invariants

### <a name="val-budget"></a>`budget`

```sml
val budget : 'a field -> FunFieldBudget.t
```

`budget f` returns the resource budget attached to `f`.

### <a name="val-basectx"></a>`baseCtx`

```sml
val baseCtx : 'a field -> 'a RingCtx.field_ctx
```

`baseCtx f` returns the base constant field [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) of `f`.

### <a name="val-baseratfuncctx"></a>`baseRatFuncCtx`

```sml
val baseRatFuncCtx : 'a field -> 'a RatFunc.rfrac RingCtx.field_ctx
```

`baseRatFuncCtx f` returns the [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) of the underlying rational function field `K(x)`.

### <a name="val-finitefieldopt"></a>`finiteFieldOpt`

```sml
val finiteFieldOpt : 'a field -> 'a RingCtx.finite_field_ctx option
```

`finiteFieldOpt f` returns `SOME ffCtx` when `f` is a global function field over `F_q`, else `NONE`.

### <a name="val-varnames"></a>`varNames`

```sml
val varNames : 'a field -> {xName : string, yName : string}
```

`varNames f` returns the base and algebraic generator names `{xName, yName}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-varnames.xname"></a>`xName` | `string` |  |
| <a name="fld-varnames.yname"></a>`yName` | `string` |  |

### <a name="val-degree"></a>`degree`

```sml
val degree : 'a field -> int
```

`degree f` returns the extension degree `[F : K(x)]`.

**Equivalents** Magma V2.30 H46 `Degree`.

### <a name="val-definingpoly"></a>`definingPoly`

```sml
val definingPoly : 'a field -> 'a RatFunc.rfrac PolyCtx.poly
```

`definingPoly f` returns the monic defining polynomial `f(y) in K(x)[y]`.

**Equivalents** Magma V2.30 H46 `DefiningPolynomial`.

### <a name="val-integraldefiningpoly"></a>`integralDefiningPoly`

```sml
val integralDefiningPoly : 'a field -> 'a PolyCtx.poly PolyCtx.poly
```

`integralDefiningPoly f` returns the monic integral defining polynomial `f_int(x, y_int) in K[x][y]`.

### <a name="val-integralscale"></a>`integralScale`

```sml
val integralScale : 'a field -> 'a PolyCtx.poly
```

`integralScale f` returns the monic polynomial `D(x) in K[x]` such that `y_int = D(x) * y`.

### <a name="val-infinitedefiningpoly"></a>`infiniteDefiningPoly`

```sml
val infiniteDefiningPoly : 'a field -> 'a PolyCtx.poly PolyCtx.poly
```

`infiniteDefiningPoly f` returns the monic infinite defining polynomial `f_oo(u, y_oo) in K[u][y]` with `u = 1/x`.

### <a name="val-infinitescaleexp"></a>`infiniteScaleExp`

```sml
val infiniteScaleExp : 'a field -> int
```

`infiniteScaleExp f` returns `k >= 0` such that `y_oo = x^(-k) * y_int`.

### <a name="val-discriminant"></a>`discriminant`

```sml
val discriminant : 'a field -> 'a RatFunc.rfrac
```

`discriminant f` returns the polynomial discriminant `Disc_y(definingPoly f)` in `K(x)`.

**Equivalents** Magma V2.30 H46 `Discriminant`.

### <a name="val-isseparable"></a>`isSeparable`

```sml
val isSeparable : 'a field -> bool
```

`isSeparable f` returns `true` iff `f / K(x)` is a separable extension (`df/dy <> 0`).

**Equivalents** Magma V2.30 H46 `IsSeparable`.

### <a name="val-isglobal"></a>`isGlobal`

```sml
val isGlobal : 'a field -> bool
```

`isGlobal f` returns `true` iff the base constant field is a finite field `F_q`.

**Equivalents** Magma V2.30 H46 `IsGlobal`.

### <a name="val-exactconstantfield"></a>`exactConstantField`

```sml
val exactConstantField : 'a field -> 'a constant_field_info
```

`exactConstantField f` computes the exact constant field `K_tilde = O_{F,fin} cap O_{F,oo}` inside `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `f` is inseparable or lacks a required base factorizer.

**Equivalents** Magma V2.30 H46 `ExactConstantField`.

### <a name="val-exactconstantdegree"></a>`exactConstantDegree`

```sml
val exactConstantDegree : 'a field -> int
```

`exactConstantDegree f` returns the degree `[K_tilde : K]` of the exact constant field of `f`.

**Equivalents** Magma V2.30 H46 `DegreeOfExactConstantField`.

### <a name="val-genus"></a>`genus`

```sml
val genus : 'a field -> int
```

`genus f` computes the exact geometric genus `g(F)` via Hurwitz's formula over finite and infinite maximal orders.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `f` is inseparable or lacks a required base factorizer.

**Equivalents** Magma V2.30 H46 `Genus`.

### <a name="val-factorbasepoly"></a>`factorBasePoly`

```sml
val factorBasePoly : 'a field * 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list
```

`factorBasePoly (f, p)` factors univariate polynomial `p in K[t]` into `(leadCoeff, [(irredMonic, mult)])`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero or `Unsupported` if no factorizer is attached.

### <a name="val-factorextpoly"></a>`factorExtPoly`

```sml
val factorExtPoly :
    'a field * 'a PolyCtx.poly * 'a PolyCtx.poly PolyCtx.poly
    -> 'a PolyCtx.poly * ('a PolyCtx.poly PolyCtx.poly * int) list
```

`factorExtPoly (f, modPoly, p)` factors `p` over the finite residue extension `K[t]/(modPoly)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotIrreducible`, or `Unsupported` on invalid inputs or missing factorizer.

## Element construction and exact arithmetic

### <a name="val-zero"></a>`zero`

```sml
val zero : 'a field -> 'a elt
```

`zero f` returns `0` in `f`.

### <a name="val-one"></a>`one`

```sml
val one : 'a field -> 'a elt
```

`one f` returns `1` in `f`.

### <a name="val-basegen"></a>`baseGen`

```sml
val baseGen : 'a field -> 'a elt
```

`baseGen f` returns the separating base element `x` in `f`.

### <a name="val-gen"></a>`gen`

```sml
val gen : 'a field -> 'a elt
```

`gen f` returns the algebraic generator `y` of `f`.

### <a name="val-frombase"></a>`fromBase`

```sml
val fromBase : 'a field * 'a -> 'a elt
```

`fromBase (f, c)` embeds base field scalar `c in K` into `f`.

### <a name="val-frombasepoly"></a>`fromBasePoly`

```sml
val fromBasePoly : 'a field * 'a PolyCtx.poly -> 'a elt
```

`fromBasePoly (f, p)` embeds polynomial `p(x) in K[x]` into `f`.

### <a name="val-fromratfunc"></a>`fromRatFunc`

```sml
val fromRatFunc : 'a field * 'a RatFunc.rfrac -> 'a elt
```

`fromRatFunc (f, r)` embeds rational function `r(x) in K(x)` into `f`.

### <a name="val-fromcoeffs"></a>`fromCoeffs`

```sml
val fromCoeffs : 'a field * 'a RatFunc.rfrac vector -> 'a elt
```

`fromCoeffs (f, cs)` constructs `sum cs[i] * y^i` from coefficients in `K(x)` (reducing modulo `definingPoly f`).

### <a name="val-tocoeffs"></a>`toCoeffs`

```sml
val toCoeffs : 'a field * 'a elt -> 'a RatFunc.rfrac vector
```

`toCoeffs (f, a)` returns the length-`degree f` coefficient vector of `a` in `1, y, ..., y^(n-1)` over `K(x)`.

**Equivalents** Magma V2.30 H46 `Eltseq`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : 'a field * 'a elt -> bool
```

`isZero (f, a)` returns `true` iff `a = 0` in `f`.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'a field * 'a elt * 'a elt -> bool
```

`equal (f, a, b)` tests exact equality `a = b` in `f`.

### <a name="val-compare"></a>`compare`

```sml
val compare : 'a field * 'a elt * 'a elt -> order
```

`compare (f, a, b)` returns a canonical total order on elements of `f`.

### <a name="val-add"></a>`add`

```sml
val add : 'a field * 'a elt * 'a elt -> 'a elt
```

`add (f, a, b)` returns `a + b` in `f`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a field * 'a elt * 'a elt -> 'a elt
```

`sub (f, a, b)` returns `a - b` in `f`.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a field * 'a elt -> 'a elt
```

`neg (f, a)` returns `-a` in `f`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a field * 'a elt * 'a elt -> 'a elt
```

`mul (f, a, b)` returns `a * b` in `f`.

### <a name="val-inv"></a>`inv`

```sml
val inv : 'a field * 'a elt -> 'a elt
```

`inv (f, a)` returns `a^-1` in `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a = 0` or `NotIrreducible` if `definingPoly f` is reducible.

### <a name="val-divf"></a>`divF`

```sml
val divF : 'a field * 'a elt * 'a elt -> 'a elt
```

`divF (f, a, b)` returns `a / b` in `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `b = 0`.

### <a name="val-pow"></a>`pow`

```sml
val pow : 'a field * 'a elt * IntInf.int -> 'a elt
```

`pow (f, a, e)` computes `a^e` for signed integer exponent `e`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a = 0` and `e < 0`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : 'a field * 'a elt -> string
```

`toString (f, a)` formats `a` in canonical ASCII notation.

## Representation matrices, norm, trace, minimal polynomials, and derivation

### <a name="val-representationmatrix"></a>`representationMatrix`

```sml
val representationMatrix : 'a field * 'a elt -> 'a RatFunc.rfrac MatCtx.mat
```

`representationMatrix (f, a)` returns the `n`\-by-`n` matrix over `K(x)` whose `i`\-th row represents `y^i * a` (Magma row-vector convention).

**Equivalents** Magma V2.30 H46 `RepresentationMatrix`.

### <a name="val-trace"></a>`trace`

```sml
val trace : 'a field * 'a elt -> 'a RatFunc.rfrac
```

`trace (f, a)` computes the field trace `Tr_{F/K(x)}(a)` in `K(x)`.

**Equivalents** Magma V2.30 H46 `Trace`.

### <a name="val-norm"></a>`norm`

```sml
val norm : 'a field * 'a elt -> 'a RatFunc.rfrac
```

`norm (f, a)` computes the field norm `N_{F/K(x)}(a)` in `K(x)`.

**Equivalents** Magma V2.30 H46 `Norm`.

### <a name="val-charpoly"></a>`charPoly`

```sml
val charPoly : 'a field * 'a elt -> 'a RatFunc.rfrac PolyCtx.poly
```

`charPoly (f, a)` computes the monic characteristic polynomial of `a` over `K(x)`.

**Equivalents** Magma V2.30 H46 `CharacteristicPolynomial`.

### <a name="val-minpoly"></a>`minPoly`

```sml
val minPoly : 'a field * 'a elt -> 'a RatFunc.rfrac PolyCtx.poly
```

`minPoly (f, a)` computes the monic minimal polynomial of `a` over `K(x)`.

**Equivalents** Magma V2.30 H46 `MinimalPolynomial`.

### <a name="val-derivbase"></a>`derivBase`

```sml
val derivBase : 'a field * 'a elt -> 'a elt
```

`derivBase (f, a)` computes the exact derivation `da / dx` in separable `f / K(x)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `f` is inseparable over `K(x)`.

**Equivalents** Magma V2.30 H46 `Differentiation`.

### <a name="val-reltrace"></a>`relTrace`

```sml
val relTrace : 'a tower_ext * 'a elt -> 'a elt
```

`relTrace (tower, a)` computes the relative trace `Tr_{F/E}(a)` in `E`.

### <a name="val-relnorm"></a>`relNorm`

```sml
val relNorm : 'a tower_ext * 'a elt -> 'a elt
```

`relNorm (tower, a)` computes the relative norm `N_{F/E}(a)` in `E`.

### <a name="val-relminpoly"></a>`relMinPoly`

```sml
val relMinPoly : 'a tower_ext * 'a elt -> 'a elt PolyCtx.poly
```

`relMinPoly (tower, a)` computes the monic relative minimal polynomial of `a` over `E`.

### <a name="val-fieldctx"></a>`fieldCtx`

```sml
val fieldCtx : 'a field -> 'a elt RingCtx.field_ctx
```

`fieldCtx f` exposes `f` as a first-class [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

---

<sub>Generated by runedoc from lib/math/funfield/alg\_fun\_field\_sig.sml; do not edit.</sub>
