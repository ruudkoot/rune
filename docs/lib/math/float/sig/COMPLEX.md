# signature COMPLEX

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **COMPLEX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/math/float/complex\_sig.sml](../../../../../lib/math/float/complex_sig.sml) |

## Synopsis

```sml
signature COMPLEX
structure Complex :> COMPLEX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Complex`](../str/Complex.md) |  | [lib/math/float/complex.sml](../../../../../lib/math/float/complex.sml) |

Overflow-safe complex arithmetic, principal elementary functions, Lanczos
complex Gamma, and Borwein complex Riemann Zeta.

## Interface

<pre>
signature COMPLEX =
sig
  type <a href="#type-t">t</a> = {<a href="#fld-t.re">re</a> : real, <a href="#fld-t.im">im</a> : real}
  val <a href="#val-zero">zero</a> : t
  val <a href="#val-one">one</a> : t
  val <a href="#val-i">i</a> : t
  val <a href="#val-rect">rect</a> : real * real -&gt; t
  val <a href="#val-polar">polar</a> : real * real -&gt; t
  val <a href="#val-fromreal">fromReal</a> : real -&gt; t
  val <a href="#val-isfinite">isFinite</a> : t -&gt; bool
  val <a href="#val-isnan">isNan</a> : t -&gt; bool
  val <a href="#val-add">add</a> : t * t -&gt; t
  val <a href="#val-sub">sub</a> : t * t -&gt; t
  val <a href="#val-mul">mul</a> : t * t -&gt; t
  val <a href="#val-divide">divide</a> : t * t -&gt; t
  val <a href="#val-neg">neg</a> : t -&gt; t
  val <a href="#val-scale">scale</a> : real * t -&gt; t
  val <a href="#val-conj">conj</a> : t -&gt; t
  val <a href="#val-abs">abs</a> : t -&gt; real
  val <a href="#val-abssq">absSq</a> : t -&gt; real
  val <a href="#val-arg">arg</a> : t -&gt; real
  val <a href="#val-exp">exp</a> : t -&gt; t
  val <a href="#val-ln">ln</a> : t -&gt; t
  val <a href="#val-sqrt">sqrt</a> : t -&gt; t
  val <a href="#val-pow">pow</a> : t * t -&gt; t
  val <a href="#val-powreal">powReal</a> : t * real -&gt; t
  val <a href="#val-sin">sin</a> : t -&gt; t
  val <a href="#val-cos">cos</a> : t -&gt; t
  val <a href="#val-tan">tan</a> : t -&gt; t
  val <a href="#val-asin">asin</a> : t -&gt; t
  val <a href="#val-acos">acos</a> : t -&gt; t
  val <a href="#val-atan">atan</a> : t -&gt; t
  val <a href="#val-sinh">sinh</a> : t -&gt; t
  val <a href="#val-cosh">cosh</a> : t -&gt; t
  val <a href="#val-tanh">tanh</a> : t -&gt; t
  val <a href="#val-asinh">asinh</a> : t -&gt; t
  val <a href="#val-acosh">acosh</a> : t -&gt; t
  val <a href="#val-atanh">atanh</a> : t -&gt; t
  val <a href="#val-gamma">gamma</a> : t -&gt; t
  val <a href="#val-zeta">zeta</a> : t -&gt; t
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t = {re : real, im : real}
```

A complex number `re + i * im` in rectangular Cartesian form.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.re"></a>`re` | `real` |  |
| <a name="fld-t.im"></a>`im` | `real` |  |

### <a name="val-zero"></a>`zero`

```sml
val zero : t
```

Additive identity `0 + 0i`.

### <a name="val-one"></a>`one`

```sml
val one : t
```

Multiplicative identity `1 + 0i`.

### <a name="val-i"></a>`i`

```sml
val i : t
```

Principal imaginary unit `0 + 1i`.

### <a name="val-rect"></a>`rect`

```sml
val rect : real * real -> t
```

`rect (re, im)` constructs the complex number `re + i * im`.

**Example** `Real.== (#re (rect (3.0, 4.0)), 3.0) andalso Real.== (#im (rect (3.0, 4.0)), 4.0)`

### <a name="val-polar"></a>`polar`

```sml
val polar : real * real -> t
```

`polar (r, theta)` constructs the complex number `r * (cos theta + i * sin theta)`.

### <a name="val-fromreal"></a>`fromReal`

```sml
val fromReal : real -> t
```

`fromReal x` embeds the real number `x` as `x + 0i`.

### <a name="val-isfinite"></a>`isFinite`

```sml
val isFinite : t -> bool
```

`isFinite z` returns `true` when both the real and imaginary parts of `z` are finite.

### <a name="val-isnan"></a>`isNan`

```sml
val isNan : t -> bool
```

`isNan z` returns `true` when either the real or imaginary part of `z` is NaN.

### <a name="val-add"></a>`add`

```sml
val add : t * t -> t
```

`add (z, w)` computes the complex sum `z + w`.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * t -> t
```

`sub (z, w)` computes the complex difference `z - w`.

### <a name="val-mul"></a>`mul`

```sml
val mul : t * t -> t
```

`mul (z, w)` computes the complex product `z * w`.

### <a name="val-divide"></a>`divide`

```sml
val divide : t * t -> t
```

`divide (z, w)` computes the complex quotient `z / w` using power-of-two scaled Smith division so operands near `1e200` do not spuriously overflow or underflow.

**Example** `Real.abs (#re (Complex.divide (rect (3.0e200, 4.0e200), rect (1.0e200, 2.0e200))) - 2.2) < 1.0e~12`

### <a name="val-neg"></a>`neg`

```sml
val neg : t -> t
```

`neg z` returns the additive inverse `-z`.

### <a name="val-scale"></a>`scale`

```sml
val scale : real * t -> t
```

`scale (s, z)` multiplies both components of `z` by the real scalar `s`.

### <a name="val-conj"></a>`conj`

```sml
val conj : t -> t
```

`conj z` returns the complex conjugate `re - i * im`.

### <a name="val-abs"></a>`abs`

```sml
val abs : t -> real
```

`abs z` computes the overflow-safe modulus `sqrt(re^2 + im^2)`.

**Example** `Real.abs (abs (rect (3.0e200, 4.0e200)) - 5.0e200) < 1.0e186`

### <a name="val-abssq"></a>`absSq`

```sml
val absSq : t -> real
```

`absSq z` computes the squared modulus `re^2 + im^2`.

### <a name="val-arg"></a>`arg`

```sml
val arg : t -> real
```

`arg z` returns the principal argument of `z` in `(-pi, pi]`.

### <a name="val-exp"></a>`exp`

```sml
val exp : t -> t
```

`exp z` computes the complex exponential `e^z`.

### <a name="val-ln"></a>`ln`

```sml
val ln : t -> t
```

`ln z` computes the principal complex natural logarithm with branch cut along `(-inf, 0)`.

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : t -> t
```

`sqrt z` computes the principal complex square root with non-negative real part and branch cut along `(-inf, 0)`.

### <a name="val-pow"></a>`pow`

```sml
val pow : t * t -> t
```

`pow (z, w)` computes the principal complex power `z^w = exp(w * ln z)`.

### <a name="val-powreal"></a>`powReal`

```sml
val powReal : t * real -> t
```

`powReal (z, p)` computes the principal real power `z^p`.

### <a name="val-sin"></a>`sin`

```sml
val sin : t -> t
```

`sin z` computes the complex sine of `z`.

### <a name="val-cos"></a>`cos`

```sml
val cos : t -> t
```

`cos z` computes the complex cosine of `z`.

### <a name="val-tan"></a>`tan`

```sml
val tan : t -> t
```

`tan z` computes the complex tangent of `z` without overflow at large imaginary parts.

### <a name="val-asin"></a>`asin`

```sml
val asin : t -> t
```

`asin z` computes the principal complex inverse sine following C99 branch cuts.

### <a name="val-acos"></a>`acos`

```sml
val acos : t -> t
```

`acos z` computes the principal complex inverse cosine following C99 branch cuts.

### <a name="val-atan"></a>`atan`

```sml
val atan : t -> t
```

`atan z` computes the principal complex inverse tangent following C99 branch cuts.

### <a name="val-sinh"></a>`sinh`

```sml
val sinh : t -> t
```

`sinh z` computes the complex hyperbolic sine of `z`.

### <a name="val-cosh"></a>`cosh`

```sml
val cosh : t -> t
```

`cosh z` computes the complex hyperbolic cosine of `z`.

### <a name="val-tanh"></a>`tanh`

```sml
val tanh : t -> t
```

`tanh z` computes the complex hyperbolic tangent of `z` without overflow at large real parts.

### <a name="val-asinh"></a>`asinh`

```sml
val asinh : t -> t
```

`asinh z` computes the principal complex inverse hyperbolic sine following C99 Annex G branch cuts.

### <a name="val-acosh"></a>`acosh`

```sml
val acosh : t -> t
```

`acosh z` computes the principal complex inverse hyperbolic cosine following C99 Annex G branch cuts.

### <a name="val-atanh"></a>`atanh`

```sml
val atanh : t -> t
```

`atanh z` computes the principal complex inverse hyperbolic tangent following C99 Annex G branch cuts.

### <a name="val-gamma"></a>`gamma`

```sml
val gamma : t -> t
```

`gamma z` evaluates the complex Gamma function via the Lanczos approximation (`g = 7`, `N = 9`) and Euler reflection.

**Example** `Real.abs (#re (gamma (fromReal 5.0)) - 24.0) < 1.0e~12`

### <a name="val-zeta"></a>`zeta`

```sml
val zeta : t -> t
```

`zeta s` evaluates the complex Riemann Zeta function via Borwein's accelerated alternating Dirichlet eta series and the functional equation.

**Example** `Real.abs (#re (zeta (fromReal 2.0)) - Math.pi * Math.pi / 6.0) < 1.0e~13`

---

<sub>Generated by runedoc from lib/math/float/complex\_sig.sml; do not edit.</sub>
