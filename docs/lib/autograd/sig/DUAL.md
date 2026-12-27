# signature DUAL

[Automatic Differentiation](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **DUAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 76 of 76 entries documented |
| Tests | not listed |
| Source | [lib/autograd/dual\_sig.sml](../../../../lib/autograd/dual_sig.sml) |

## Synopsis

```sml
signature DUAL
structure Dual :> DUAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Dual`](../str/Dual.md) | First-order dual numbers ([`t`](#type-t)) and second-order hyper-dual numbers ([`hyper`](#type-hyper)) for exact forward-mode scalar differentiation. | [lib/autograd/dual.sml](../../../../lib/autograd/dual.sml) |

First-order dual numbers ([`t`](#type-t)) and second-order hyper-dual numbers ([`hyper`](#type-hyper))
for exact forward-mode scalar differentiation.

**Equivalents** JAX `jax.jvp` scalar duals, Julia `ForwardDiff.Dual`,
Fike &amp; Alonso (2011) hyper-dual numbers.

## Contents

[First-Order Constructors &amp; Accessors](#first-order-constructors--accessors) &middot;
[Second-Order Hyper-Dual Constructors &amp; Accessors](#second-order-hyper-dual-constructors--accessors) &middot;
[First-Order Arithmetic &amp; Elementary Functions](#first-order-arithmetic--elementary-functions) &middot;
[Second-Order Hyper-Dual Operations](#second-order-hyper-dual-operations) &middot;
[Scalar Differentiation Drivers](#scalar-differentiation-drivers)

## Interface

<pre>
signature DUAL =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-hyper">hyper</a>
  val <a href="#val-const">const</a> : real -&gt; t
  val <a href="#val-var">var</a> : real -&gt; t
  val <a href="#val-make">make</a> : real * real -&gt; t
  val <a href="#val-primal">primal</a> : t -&gt; real
  val <a href="#val-tangent">tangent</a> : t -&gt; real
  val <a href="#val-hyperconst">hyperConst</a> : real -&gt; hyper
  val <a href="#val-hypermake">hyperMake</a> : {<a href="#fld-hypermake.primal">primal</a> : real, <a href="#fld-hypermake.d1">d1</a> : real, <a href="#fld-hypermake.d2">d2</a> : real, <a href="#fld-hypermake.d12">d12</a> : real} -&gt; hyper
  val <a href="#val-hyperprimal">hyperPrimal</a> : hyper -&gt; real
  val <a href="#val-hyperd1">hyperD1</a> : hyper -&gt; real
  val <a href="#val-hyperd2">hyperD2</a> : hyper -&gt; real
  val <a href="#val-hyperd12">hyperD12</a> : hyper -&gt; real
  val <a href="#val-add">add</a> : t * t -&gt; t
  val <a href="#val-sub">sub</a> : t * t -&gt; t
  val <a href="#val-mul">mul</a> : t * t -&gt; t
  val <a href="#val-divop">divOp</a> : t * t -&gt; t
  val <a href="#val-neg">neg</a> : t -&gt; t
  val <a href="#val-abs">abs</a> : t -&gt; t
  val <a href="#val-scale">scale</a> : real * t -&gt; t
  val <a href="#val-pow">pow</a> : t * t -&gt; t
  val <a href="#val-powreal">powReal</a> : t * real -&gt; t
  val <a href="#val-exp">exp</a> : t -&gt; t
  val <a href="#val-expm1">expm1</a> : t -&gt; t
  val <a href="#val-ln">ln</a> : t -&gt; t
  val <a href="#val-log1p">log1p</a> : t -&gt; t
  val <a href="#val-sqrt">sqrt</a> : t -&gt; t
  val <a href="#val-sin">sin</a> : t -&gt; t
  val <a href="#val-cos">cos</a> : t -&gt; t
  val <a href="#val-tan">tan</a> : t -&gt; t
  val <a href="#val-asin">asin</a> : t -&gt; t
  val <a href="#val-acos">acos</a> : t -&gt; t
  val <a href="#val-atan">atan</a> : t -&gt; t
  val <a href="#val-atan2">atan2</a> : t * t -&gt; t
  val <a href="#val-sinh">sinh</a> : t -&gt; t
  val <a href="#val-cosh">cosh</a> : t -&gt; t
  val <a href="#val-tanh">tanh</a> : t -&gt; t
  val <a href="#val-erf">erf</a> : t -&gt; t
  val <a href="#val-lgamma">lgamma</a> : t -&gt; t
  val <a href="#val-sigmoid">sigmoid</a> : t -&gt; t
  val <a href="#val-softplus">softplus</a> : t -&gt; t
  val <a href="#val-gelu">gelu</a> : t -&gt; t
  val <a href="#val-hyperadd">hyperAdd</a> : hyper * hyper -&gt; hyper
  val <a href="#val-hypersub">hyperSub</a> : hyper * hyper -&gt; hyper
  val <a href="#val-hypermul">hyperMul</a> : hyper * hyper -&gt; hyper
  val <a href="#val-hyperdiv">hyperDiv</a> : hyper * hyper -&gt; hyper
  val <a href="#val-hyperneg">hyperNeg</a> : hyper -&gt; hyper
  val <a href="#val-hyperabs">hyperAbs</a> : hyper -&gt; hyper
  val <a href="#val-hyperscale">hyperScale</a> : real * hyper -&gt; hyper
  val <a href="#val-hyperpow">hyperPow</a> : hyper * hyper -&gt; hyper
  val <a href="#val-hyperpowreal">hyperPowReal</a> : hyper * real -&gt; hyper
  val <a href="#val-hyperexp">hyperExp</a> : hyper -&gt; hyper
  val <a href="#val-hyperexpm1">hyperExpm1</a> : hyper -&gt; hyper
  val <a href="#val-hyperln">hyperLn</a> : hyper -&gt; hyper
  val <a href="#val-hyperlog1p">hyperLog1p</a> : hyper -&gt; hyper
  val <a href="#val-hypersqrt">hyperSqrt</a> : hyper -&gt; hyper
  val <a href="#val-hypersin">hyperSin</a> : hyper -&gt; hyper
  val <a href="#val-hypercos">hyperCos</a> : hyper -&gt; hyper
  val <a href="#val-hypertan">hyperTan</a> : hyper -&gt; hyper
  val <a href="#val-hyperasin">hyperAsin</a> : hyper -&gt; hyper
  val <a href="#val-hyperacos">hyperAcos</a> : hyper -&gt; hyper
  val <a href="#val-hyperatan">hyperAtan</a> : hyper -&gt; hyper
  val <a href="#val-hyperatan2">hyperAtan2</a> : hyper * hyper -&gt; hyper
  val <a href="#val-hypersinh">hyperSinh</a> : hyper -&gt; hyper
  val <a href="#val-hypercosh">hyperCosh</a> : hyper -&gt; hyper
  val <a href="#val-hypertanh">hyperTanh</a> : hyper -&gt; hyper
  val <a href="#val-hypererf">hyperErf</a> : hyper -&gt; hyper
  val <a href="#val-hyperlgamma">hyperLgamma</a> : hyper -&gt; hyper
  val <a href="#val-hypersigmoid">hyperSigmoid</a> : hyper -&gt; hyper
  val <a href="#val-hypersoftplus">hyperSoftplus</a> : hyper -&gt; hyper
  val <a href="#val-hypergelu">hyperGelu</a> : hyper -&gt; hyper
  val <a href="#val-deriv">deriv</a> : (t -&gt; t) -&gt; real -&gt; real
  val <a href="#val-valueandderiv">valueAndDeriv</a> : (t -&gt; t) -&gt; real -&gt; real * real
  val <a href="#val-deriv2">deriv2</a> : (hyper -&gt; hyper) -&gt; real -&gt; real * real * real
  val <a href="#val-mixedpartial">mixedPartial</a> : (hyper * hyper -&gt; hyper) -&gt; real * real -&gt; real * real * real * real
  val <a href="#val-gradscalar">gradScalar</a> : (t list -&gt; t) -&gt; real list -&gt; real list
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

First-order scalar dual number `(primal, tangent)`.

### <a name="type-hyper"></a>`hyper`

```sml
type hyper
```

Second-order hyper-dual scalar `(primal, d1, d2, d12)` for exact second derivatives.

## First-Order Constructors &amp; Accessors

### <a name="val-const"></a>`const`

```sml
val const : real -> t
```

`const x` constructs a constant dual number with zero tangent.

### <a name="val-var"></a>`var`

```sml
val var : real -> t
```

`var x` constructs an independent variable dual number with unit tangent `1.0`.

### <a name="val-make"></a>`make`

```sml
val make : real * real -> t
```

`make (x, dx)` constructs a dual number with primal `x` and tangent `dx`.

### <a name="val-primal"></a>`primal`

```sml
val primal : t -> real
```

`primal d` returns the primal real value of `d`.

### <a name="val-tangent"></a>`tangent`

```sml
val tangent : t -> real
```

`tangent d` returns the first-order tangent derivative of `d`.

## Second-Order Hyper-Dual Constructors &amp; Accessors

### <a name="val-hyperconst"></a>`hyperConst`

```sml
val hyperConst : real -> hyper
```

`hyperConst x` constructs a constant hyper-dual number with zero derivatives.

### <a name="val-hypermake"></a>`hyperMake`

```sml
val hyperMake : {primal : real, d1 : real, d2 : real, d12 : real} -> hyper
```

`hyperMake {primal, d1, d2, d12}` constructs a hyper-dual number from components.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hypermake.primal"></a>`primal` | `real` |  |
| <a name="fld-hypermake.d1"></a>`d1` | `real` |  |
| <a name="fld-hypermake.d2"></a>`d2` | `real` |  |
| <a name="fld-hypermake.d12"></a>`d12` | `real` |  |

### <a name="val-hyperprimal"></a>`hyperPrimal`

```sml
val hyperPrimal : hyper -> real
```

`hyperPrimal h` returns the primal real value of `h`.

### <a name="val-hyperd1"></a>`hyperD1`

```sml
val hyperD1 : hyper -> real
```

`hyperD1 h` returns the first partial component along `eps1` of `h`.

### <a name="val-hyperd2"></a>`hyperD2`

```sml
val hyperD2 : hyper -> real
```

`hyperD2 h` returns the first partial component along `eps2` of `h`.

### <a name="val-hyperd12"></a>`hyperD12`

```sml
val hyperD12 : hyper -> real
```

`hyperD12 h` returns the second-order mixed derivative component of `h`.

## First-Order Arithmetic &amp; Elementary Functions

### <a name="val-add"></a>`add`

```sml
val add : t * t -> t
```

`add (a, b)` adds dual numbers `a` and `b`.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * t -> t
```

`sub (a, b)` subtracts dual number `b` from `a`.

### <a name="val-mul"></a>`mul`

```sml
val mul : t * t -> t
```

`mul (a, b)` multiplies dual numbers `a` and `b`.

### <a name="val-divop"></a>`divOp`

```sml
val divOp : t * t -> t
```

`divOp (a, b)` divides dual number `a` by `b`.

### <a name="val-neg"></a>`neg`

```sml
val neg : t -> t
```

`neg a` negates dual number `a`.

### <a name="val-abs"></a>`abs`

```sml
val abs : t -> t
```

`abs a` returns the absolute value of dual number `a`.

### <a name="val-scale"></a>`scale`

```sml
val scale : real * t -> t
```

`scale (c, a)` multiplies dual number `a` by constant `c`.

### <a name="val-pow"></a>`pow`

```sml
val pow : t * t -> t
```

`pow (a, b)` raises dual number `a` to dual exponent `b`.

### <a name="val-powreal"></a>`powReal`

```sml
val powReal : t * real -> t
```

`powReal (a, p)` raises dual number `a` to constant real power `p`.

### <a name="val-exp"></a>`exp`

```sml
val exp : t -> t
```

`exp a` evaluates `exp(a)`.

### <a name="val-expm1"></a>`expm1`

```sml
val expm1 : t -> t
```

`expm1 a` evaluates `exp(a) - 1` accurately near zero.

### <a name="val-ln"></a>`ln`

```sml
val ln : t -> t
```

`ln a` evaluates the natural logarithm `ln(a)`.

### <a name="val-log1p"></a>`log1p`

```sml
val log1p : t -> t
```

`log1p a` evaluates `ln(1 + a)` accurately near zero.

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : t -> t
```

`sqrt a` evaluates the principal square root of `a`.

### <a name="val-sin"></a>`sin`

```sml
val sin : t -> t
```

`sin a` evaluates sine of `a`.

### <a name="val-cos"></a>`cos`

```sml
val cos : t -> t
```

`cos a` evaluates cosine of `a`.

### <a name="val-tan"></a>`tan`

```sml
val tan : t -> t
```

`tan a` evaluates tangent of `a`.

### <a name="val-asin"></a>`asin`

```sml
val asin : t -> t
```

`asin a` evaluates arc sine of `a`.

### <a name="val-acos"></a>`acos`

```sml
val acos : t -> t
```

`acos a` evaluates arc cosine of `a`.

### <a name="val-atan"></a>`atan`

```sml
val atan : t -> t
```

`atan a` evaluates arc tangent of `a`.

### <a name="val-atan2"></a>`atan2`

```sml
val atan2 : t * t -> t
```

`atan2 (y, x)` evaluates the four-quadrant arc tangent of `(y, x)`.

### <a name="val-sinh"></a>`sinh`

```sml
val sinh : t -> t
```

`sinh a` evaluates hyperbolic sine of `a`.

### <a name="val-cosh"></a>`cosh`

```sml
val cosh : t -> t
```

`cosh a` evaluates hyperbolic cosine of `a`.

### <a name="val-tanh"></a>`tanh`

```sml
val tanh : t -> t
```

`tanh a` evaluates hyperbolic tangent of `a`.

### <a name="val-erf"></a>`erf`

```sml
val erf : t -> t
```

`erf a` evaluates the Gauss error function of `a`.

### <a name="val-lgamma"></a>`lgamma`

```sml
val lgamma : t -> t
```

`lgamma a` evaluates `ln |Gamma(a)|` using [`Special.digamma`](../../math/float/sig/SPECIAL.md#val-digamma) for the derivative.

### <a name="val-sigmoid"></a>`sigmoid`

```sml
val sigmoid : t -> t
```

`sigmoid a` evaluates the logistic sigmoid `1 / (1 + exp(-a))`.

### <a name="val-softplus"></a>`softplus`

```sml
val softplus : t -> t
```

`softplus a` evaluates `ln(1 + exp(a))` without overflow or cancellation.

### <a name="val-gelu"></a>`gelu`

```sml
val gelu : t -> t
```

`gelu a` evaluates the exact Gaussian Error Linear Unit `a * Phi(a)`.

## Second-Order Hyper-Dual Operations

### <a name="val-hyperadd"></a>`hyperAdd`

```sml
val hyperAdd : hyper * hyper -> hyper
```

`hyperAdd (a, b)` adds hyper-dual numbers `a` and `b`.

### <a name="val-hypersub"></a>`hyperSub`

```sml
val hyperSub : hyper * hyper -> hyper
```

`hyperSub (a, b)` subtracts hyper-dual number `b` from `a`.

### <a name="val-hypermul"></a>`hyperMul`

```sml
val hyperMul : hyper * hyper -> hyper
```

`hyperMul (a, b)` multiplies hyper-dual numbers `a` and `b`.

### <a name="val-hyperdiv"></a>`hyperDiv`

```sml
val hyperDiv : hyper * hyper -> hyper
```

`hyperDiv (a, b)` divides hyper-dual number `a` by `b`.

### <a name="val-hyperneg"></a>`hyperNeg`

```sml
val hyperNeg : hyper -> hyper
```

`hyperNeg a` negates hyper-dual number `a`.

### <a name="val-hyperabs"></a>`hyperAbs`

```sml
val hyperAbs : hyper -> hyper
```

`hyperAbs a` returns the absolute value of hyper-dual number `a`.

### <a name="val-hyperscale"></a>`hyperScale`

```sml
val hyperScale : real * hyper -> hyper
```

`hyperScale (c, a)` multiplies hyper-dual number `a` by constant `c`.

### <a name="val-hyperpow"></a>`hyperPow`

```sml
val hyperPow : hyper * hyper -> hyper
```

`hyperPow (a, b)` raises hyper-dual `a` to hyper-dual exponent `b`.

### <a name="val-hyperpowreal"></a>`hyperPowReal`

```sml
val hyperPowReal : hyper * real -> hyper
```

`hyperPowReal (a, p)` raises hyper-dual `a` to constant real power `p`.

### <a name="val-hyperexp"></a>`hyperExp`

```sml
val hyperExp : hyper -> hyper
```

`hyperExp a` evaluates `exp(a)` on hyper-dual `a`.

### <a name="val-hyperexpm1"></a>`hyperExpm1`

```sml
val hyperExpm1 : hyper -> hyper
```

`hyperExpm1 a` evaluates `exp(a) - 1` on hyper-dual `a`.

### <a name="val-hyperln"></a>`hyperLn`

```sml
val hyperLn : hyper -> hyper
```

`hyperLn a` evaluates `ln(a)` on hyper-dual `a`.

### <a name="val-hyperlog1p"></a>`hyperLog1p`

```sml
val hyperLog1p : hyper -> hyper
```

`hyperLog1p a` evaluates `ln(1 + a)` on hyper-dual `a`.

### <a name="val-hypersqrt"></a>`hyperSqrt`

```sml
val hyperSqrt : hyper -> hyper
```

`hyperSqrt a` evaluates `sqrt(a)` on hyper-dual `a`.

### <a name="val-hypersin"></a>`hyperSin`

```sml
val hyperSin : hyper -> hyper
```

`hyperSin a` evaluates `sin(a)` on hyper-dual `a`.

### <a name="val-hypercos"></a>`hyperCos`

```sml
val hyperCos : hyper -> hyper
```

`hyperCos a` evaluates `cos(a)` on hyper-dual `a`.

### <a name="val-hypertan"></a>`hyperTan`

```sml
val hyperTan : hyper -> hyper
```

`hyperTan a` evaluates `tan(a)` on hyper-dual `a`.

### <a name="val-hyperasin"></a>`hyperAsin`

```sml
val hyperAsin : hyper -> hyper
```

`hyperAsin a` evaluates `asin(a)` on hyper-dual `a`.

### <a name="val-hyperacos"></a>`hyperAcos`

```sml
val hyperAcos : hyper -> hyper
```

`hyperAcos a` evaluates `acos(a)` on hyper-dual `a`.

### <a name="val-hyperatan"></a>`hyperAtan`

```sml
val hyperAtan : hyper -> hyper
```

`hyperAtan a` evaluates `atan(a)` on hyper-dual `a`.

### <a name="val-hyperatan2"></a>`hyperAtan2`

```sml
val hyperAtan2 : hyper * hyper -> hyper
```

`hyperAtan2 (y, x)` evaluates `atan2(y, x)` on hyper-duals `y` and `x`.

### <a name="val-hypersinh"></a>`hyperSinh`

```sml
val hyperSinh : hyper -> hyper
```

`hyperSinh a` evaluates `sinh(a)` on hyper-dual `a`.

### <a name="val-hypercosh"></a>`hyperCosh`

```sml
val hyperCosh : hyper -> hyper
```

`hyperCosh a` evaluates `cosh(a)` on hyper-dual `a`.

### <a name="val-hypertanh"></a>`hyperTanh`

```sml
val hyperTanh : hyper -> hyper
```

`hyperTanh a` evaluates `tanh(a)` on hyper-dual `a`.

### <a name="val-hypererf"></a>`hyperErf`

```sml
val hyperErf : hyper -> hyper
```

`hyperErf a` evaluates `erf(a)` on hyper-dual `a`.

### <a name="val-hyperlgamma"></a>`hyperLgamma`

```sml
val hyperLgamma : hyper -> hyper
```

`hyperLgamma a` evaluates `ln |Gamma(a)|` on hyper-dual `a`.

### <a name="val-hypersigmoid"></a>`hyperSigmoid`

```sml
val hyperSigmoid : hyper -> hyper
```

`hyperSigmoid a` evaluates `sigmoid(a)` on hyper-dual `a`.

### <a name="val-hypersoftplus"></a>`hyperSoftplus`

```sml
val hyperSoftplus : hyper -> hyper
```

`hyperSoftplus a` evaluates `softplus(a)` on hyper-dual `a`.

### <a name="val-hypergelu"></a>`hyperGelu`

```sml
val hyperGelu : hyper -> hyper
```

`hyperGelu a` evaluates exact `gelu(a)` on hyper-dual `a`.

## Scalar Differentiation Drivers

### <a name="val-deriv"></a>`deriv`

```sml
val deriv : (t -> t) -> real -> real
```

`deriv f x` returns `f'(x)` for scalar function `f`.

### <a name="val-valueandderiv"></a>`valueAndDeriv`

```sml
val valueAndDeriv : (t -> t) -> real -> real * real
```

`valueAndDeriv f x` returns `(f(x), f'(x))` in a single forward pass.

### <a name="val-deriv2"></a>`deriv2`

```sml
val deriv2 : (hyper -> hyper) -> real -> real * real * real
```

`deriv2 f x` returns `(f(x), f'(x), f''(x))` using hyper-dual numbers.

### <a name="val-mixedpartial"></a>`mixedPartial`

```sml
val mixedPartial : (hyper * hyper -> hyper) -> real * real -> real * real * real * real
```

`mixedPartial f (x, y)` returns `(f, df/dx, df/dy, d2f/dxdy)` at `(x, y)`.

### <a name="val-gradscalar"></a>`gradScalar`

```sml
val gradScalar : (t list -> t) -> real list -> real list
```

`gradScalar f xs` computes the gradient `[df/dx_0, ...]` of `f` at `xs`.

---

<sub>Generated by runedoc from lib/autograd/dual\_sig.sml; do not edit.</sub>
