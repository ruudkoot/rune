# signature NAG_D05

[NAG Compatibility: Differential &amp; Integral Equations (D02, D05)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_D05**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/diffeq/nag\_d05\_sig.sml](../../../../../lib/compat/nag/diffeq/nag_d05_sig.sml) |

## Synopsis

```sml
signature NAG_D05
structure NagD05 :> NAG_D05
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagD05`](../str/NagD05.md) | NAG Mark 31.1 Chapter D05 integral-equation compatibility facade delegating to `lib/math/diffeq/IntEq`. | [lib/compat/nag/diffeq/nag\_d05.sml](../../../../../lib/compat/nag/diffeq/nag_d05.sml) |

NAG Mark 31.1 Chapter `D05` integral-equation compatibility facade covering
smooth and split-kernel Fredholm 2nd-kind equations and weakly-singular
Abel-Volterra 1st- and 2nd-kind equations.

**Equivalents** NAG Mark 31.1 `D05` ([`d05aa`](#val-d05aa), [`d05ab`](#val-d05ab), [`d05ba`](#val-d05ba), [`d05bd`](#val-d05bd),
[`d05be`](#val-d05be)); [`IntEq`](../../../math/diffeq/str/IntEq.md).

## Contents

[Fredholm Integral Equations of the Second Kind (\`D05AA\`, \`D05AB\`)](#fredholm-integral-equations-of-the-second-kind-d05aa-d05ab) &middot;
[Weakly-Singular Abel-Volterra Equations (\`D05BA\`, \`D05BD\`, \`D05BE\`)](#weakly-singular-abel-volterra-equations-d05ba-d05bd-d05be)

## Interface

<pre>
signature NAG_D05 =
sig
  val <a href="#val-d05aa">d05aa</a> : {
    <a href="#fld-d05aa.kernel">kernel</a> : real * real -&gt; real,
    <a href="#fld-d05aa.g">g</a> : real -&gt; real,
    <a href="#fld-d05aa.lambda">lambda</a> : real,
    <a href="#fld-d05aa.a">a</a> : real,
    <a href="#fld-d05aa.b">b</a> : real,
    <a href="#fld-d05aa.nodes">nodes</a> : int,
    <a href="#fld-d05aa.tol">tol</a> : real
  } -&gt; IntEq.solution
  val <a href="#val-nag_inteq_fredholm2_smooth">nag_inteq_fredholm2_smooth</a> : {
    <a href="#fld-nag_inteq_fredholm2_smooth.kernel">kernel</a> : real * real -&gt; real,
    <a href="#fld-nag_inteq_fredholm2_smooth.g">g</a> : real -&gt; real,
    <a href="#fld-nag_inteq_fredholm2_smooth.lambda">lambda</a> : real,
    <a href="#fld-nag_inteq_fredholm2_smooth.a">a</a> : real,
    <a href="#fld-nag_inteq_fredholm2_smooth.b">b</a> : real,
    <a href="#fld-nag_inteq_fredholm2_smooth.nodes">nodes</a> : int,
    <a href="#fld-nag_inteq_fredholm2_smooth.tol">tol</a> : real
  } -&gt; IntEq.solution
  val <a href="#val-d05ab">d05ab</a> : {
    <a href="#fld-d05ab.klower">kLower</a> : real * real -&gt; real,
    <a href="#fld-d05ab.kupper">kUpper</a> : real * real -&gt; real,
    <a href="#fld-d05ab.g">g</a> : real -&gt; real,
    <a href="#fld-d05ab.lambda">lambda</a> : real,
    <a href="#fld-d05ab.a">a</a> : real,
    <a href="#fld-d05ab.b">b</a> : real,
    <a href="#fld-d05ab.nodes">nodes</a> : int,
    <a href="#fld-d05ab.tol">tol</a> : real
  } -&gt; IntEq.solution
  val <a href="#val-nag_inteq_fredholm2_split">nag_inteq_fredholm2_split</a> : {
    <a href="#fld-nag_inteq_fredholm2_split.klower">kLower</a> : real * real -&gt; real,
    <a href="#fld-nag_inteq_fredholm2_split.kupper">kUpper</a> : real * real -&gt; real,
    <a href="#fld-nag_inteq_fredholm2_split.g">g</a> : real -&gt; real,
    <a href="#fld-nag_inteq_fredholm2_split.lambda">lambda</a> : real,
    <a href="#fld-nag_inteq_fredholm2_split.a">a</a> : real,
    <a href="#fld-nag_inteq_fredholm2_split.b">b</a> : real,
    <a href="#fld-nag_inteq_fredholm2_split.nodes">nodes</a> : int,
    <a href="#fld-nag_inteq_fredholm2_split.tol">tol</a> : real
  } -&gt; IntEq.solution
  val <a href="#val-d05ba">d05ba</a> : {
    <a href="#fld-d05ba.alpha">alpha</a> : real,
    <a href="#fld-d05ba.kernel">kernel</a> : real * real -&gt; real,
    <a href="#fld-d05ba.g">g</a> : real -&gt; real,
    <a href="#fld-d05ba.a">a</a> : real,
    <a href="#fld-d05ba.b">b</a> : real,
    <a href="#fld-d05ba.order">order</a> : int,
    <a href="#fld-d05ba.steps">steps</a> : int
  } -&gt; IntEq.solution
  val <a href="#val-nag_inteq_abel_weak_lin">nag_inteq_abel_weak_lin</a> : {
    <a href="#fld-nag_inteq_abel_weak_lin.alpha">alpha</a> : real,
    <a href="#fld-nag_inteq_abel_weak_lin.kernel">kernel</a> : real * real -&gt; real,
    <a href="#fld-nag_inteq_abel_weak_lin.g">g</a> : real -&gt; real,
    <a href="#fld-nag_inteq_abel_weak_lin.a">a</a> : real,
    <a href="#fld-nag_inteq_abel_weak_lin.b">b</a> : real,
    <a href="#fld-nag_inteq_abel_weak_lin.order">order</a> : int,
    <a href="#fld-nag_inteq_abel_weak_lin.steps">steps</a> : int
  } -&gt; IntEq.solution
  val <a href="#val-d05bd">d05bd</a> : {
    <a href="#fld-d05bd.alpha">alpha</a> : real,
    <a href="#fld-d05bd.kernel">kernel</a> : real * real -&gt; real,
    <a href="#fld-d05bd.g">g</a> : real -&gt; real,
    <a href="#fld-d05bd.a">a</a> : real,
    <a href="#fld-d05bd.b">b</a> : real,
    <a href="#fld-d05bd.order">order</a> : int,
    <a href="#fld-d05bd.steps">steps</a> : int
  } -&gt; IntEq.solution
  val <a href="#val-nag_inteq_abel_weak_first">nag_inteq_abel_weak_first</a> : {
    <a href="#fld-nag_inteq_abel_weak_first.alpha">alpha</a> : real,
    <a href="#fld-nag_inteq_abel_weak_first.kernel">kernel</a> : real * real -&gt; real,
    <a href="#fld-nag_inteq_abel_weak_first.g">g</a> : real -&gt; real,
    <a href="#fld-nag_inteq_abel_weak_first.a">a</a> : real,
    <a href="#fld-nag_inteq_abel_weak_first.b">b</a> : real,
    <a href="#fld-nag_inteq_abel_weak_first.order">order</a> : int,
    <a href="#fld-nag_inteq_abel_weak_first.steps">steps</a> : int
  } -&gt; IntEq.solution
  val <a href="#val-d05be">d05be</a> : {
    <a href="#fld-d05be.alpha">alpha</a> : real,
    <a href="#fld-d05be.kernel">kernel</a> : real * real * real -&gt; real,
    <a href="#fld-d05be.g">g</a> : real -&gt; real,
    <a href="#fld-d05be.a">a</a> : real,
    <a href="#fld-d05be.b">b</a> : real,
    <a href="#fld-d05be.order">order</a> : int,
    <a href="#fld-d05be.steps">steps</a> : int
  } -&gt; IntEq.solution
  val <a href="#val-nag_inteq_abel_weak_nonlin">nag_inteq_abel_weak_nonlin</a> : {
    <a href="#fld-nag_inteq_abel_weak_nonlin.alpha">alpha</a> : real,
    <a href="#fld-nag_inteq_abel_weak_nonlin.kernel">kernel</a> : real * real * real -&gt; real,
    <a href="#fld-nag_inteq_abel_weak_nonlin.g">g</a> : real -&gt; real,
    <a href="#fld-nag_inteq_abel_weak_nonlin.a">a</a> : real,
    <a href="#fld-nag_inteq_abel_weak_nonlin.b">b</a> : real,
    <a href="#fld-nag_inteq_abel_weak_nonlin.order">order</a> : int,
    <a href="#fld-nag_inteq_abel_weak_nonlin.steps">steps</a> : int
  } -&gt; IntEq.solution
end
</pre>

## Fredholm Integral Equations of the Second Kind (\`D05AA\`, \`D05AB\`)

### <a name="val-d05aa"></a>`d05aa`

```sml
val d05aa : {
  kernel : real * real -> real,
  g : real -> real,
  lambda : real,
  a : real,
  b : real,
  nodes : int,
  tol : real
} -> IntEq.solution
```

`d05aa prob` solves smooth Fredholm 2nd-kind `y(x) - lambda * integral_a^b k(x, t) y(t) dt = g(x)`.

**Equivalents** NAG [`d05aa`](#val-d05aa) ([`nag_inteq_fredholm2_smooth`](#val-nag_inteq_fredholm2_smooth)); [`IntEq.fredholm2`](../../../math/diffeq/sig/INT_EQ.md#val-fredholm2).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d05aa.kernel"></a>`kernel` | `real * real -> real` |  |
| <a name="fld-d05aa.g"></a>`g` | `real -> real` |  |
| <a name="fld-d05aa.lambda"></a>`lambda` | `real` |  |
| <a name="fld-d05aa.a"></a>`a` | `real` |  |
| <a name="fld-d05aa.b"></a>`b` | `real` |  |
| <a name="fld-d05aa.nodes"></a>`nodes` | `int` |  |
| <a name="fld-d05aa.tol"></a>`tol` | `real` |  |

### <a name="val-nag_inteq_fredholm2_smooth"></a>`nag_inteq_fredholm2_smooth`

```sml
val nag_inteq_fredholm2_smooth : {
  kernel : real * real -> real,
  g : real -> real,
  lambda : real,
  a : real,
  b : real,
  nodes : int,
  tol : real
} -> IntEq.solution
```

`nag_inteq_fredholm2_smooth prob` solves a smooth Fredholm 2nd-kind equation ([`d05aa`](#val-d05aa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_inteq_fredholm2_smooth.kernel"></a>`kernel` | `real * real -> real` |  |
| <a name="fld-nag_inteq_fredholm2_smooth.g"></a>`g` | `real -> real` |  |
| <a name="fld-nag_inteq_fredholm2_smooth.lambda"></a>`lambda` | `real` |  |
| <a name="fld-nag_inteq_fredholm2_smooth.a"></a>`a` | `real` |  |
| <a name="fld-nag_inteq_fredholm2_smooth.b"></a>`b` | `real` |  |
| <a name="fld-nag_inteq_fredholm2_smooth.nodes"></a>`nodes` | `int` |  |
| <a name="fld-nag_inteq_fredholm2_smooth.tol"></a>`tol` | `real` |  |

### <a name="val-d05ab"></a>`d05ab`

```sml
val d05ab : {
  kLower : real * real -> real,
  kUpper : real * real -> real,
  g : real -> real,
  lambda : real,
  a : real,
  b : real,
  nodes : int,
  tol : real
} -> IntEq.solution
```

`d05ab prob` solves split-kernel Fredholm 2nd-kind with `kLower` (`t <= x`) and `kUpper` (`t > x`).

**Equivalents** NAG [`d05ab`](#val-d05ab) ([`nag_inteq_fredholm2_split`](#val-nag_inteq_fredholm2_split)); [`IntEq.fredholm2Split`](../../../math/diffeq/sig/INT_EQ.md#val-fredholm2split).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d05ab.klower"></a>`kLower` | `real * real -> real` |  |
| <a name="fld-d05ab.kupper"></a>`kUpper` | `real * real -> real` |  |
| <a name="fld-d05ab.g"></a>`g` | `real -> real` |  |
| <a name="fld-d05ab.lambda"></a>`lambda` | `real` |  |
| <a name="fld-d05ab.a"></a>`a` | `real` |  |
| <a name="fld-d05ab.b"></a>`b` | `real` |  |
| <a name="fld-d05ab.nodes"></a>`nodes` | `int` |  |
| <a name="fld-d05ab.tol"></a>`tol` | `real` |  |

### <a name="val-nag_inteq_fredholm2_split"></a>`nag_inteq_fredholm2_split`

```sml
val nag_inteq_fredholm2_split : {
  kLower : real * real -> real,
  kUpper : real * real -> real,
  g : real -> real,
  lambda : real,
  a : real,
  b : real,
  nodes : int,
  tol : real
} -> IntEq.solution
```

`nag_inteq_fredholm2_split prob` solves a split-kernel Fredholm 2nd-kind equation ([`d05ab`](#val-d05ab)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_inteq_fredholm2_split.klower"></a>`kLower` | `real * real -> real` |  |
| <a name="fld-nag_inteq_fredholm2_split.kupper"></a>`kUpper` | `real * real -> real` |  |
| <a name="fld-nag_inteq_fredholm2_split.g"></a>`g` | `real -> real` |  |
| <a name="fld-nag_inteq_fredholm2_split.lambda"></a>`lambda` | `real` |  |
| <a name="fld-nag_inteq_fredholm2_split.a"></a>`a` | `real` |  |
| <a name="fld-nag_inteq_fredholm2_split.b"></a>`b` | `real` |  |
| <a name="fld-nag_inteq_fredholm2_split.nodes"></a>`nodes` | `int` |  |
| <a name="fld-nag_inteq_fredholm2_split.tol"></a>`tol` | `real` |  |

## Weakly-Singular Abel-Volterra Equations (\`D05BA\`, \`D05BD\`, \`D05BE\`)

### <a name="val-d05ba"></a>`d05ba`

```sml
val d05ba : {
  alpha : real,
  kernel : real * real -> real,
  g : real -> real,
  a : real,
  b : real,
  order : int,
  steps : int
} -> IntEq.solution
```

`d05ba prob` solves linear weakly-singular Abel 2nd-kind `y(x) = g(x) + integral_a^x (x - t)^(-alpha) k(x, t) y(t) dt`.

**Equivalents** NAG [`d05ba`](#val-d05ba) ([`nag_inteq_abel_weak_lin`](#val-nag_inteq_abel_weak_lin)); [`IntEq.abel2`](../../../math/diffeq/sig/INT_EQ.md#val-abel2).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d05ba.alpha"></a>`alpha` | `real` |  |
| <a name="fld-d05ba.kernel"></a>`kernel` | `real * real -> real` |  |
| <a name="fld-d05ba.g"></a>`g` | `real -> real` |  |
| <a name="fld-d05ba.a"></a>`a` | `real` |  |
| <a name="fld-d05ba.b"></a>`b` | `real` |  |
| <a name="fld-d05ba.order"></a>`order` | `int` |  |
| <a name="fld-d05ba.steps"></a>`steps` | `int` |  |

### <a name="val-nag_inteq_abel_weak_lin"></a>`nag_inteq_abel_weak_lin`

```sml
val nag_inteq_abel_weak_lin : {
  alpha : real,
  kernel : real * real -> real,
  g : real -> real,
  a : real,
  b : real,
  order : int,
  steps : int
} -> IntEq.solution
```

`nag_inteq_abel_weak_lin prob` solves a linear weakly-singular Abel 2nd-kind equation ([`d05ba`](#val-d05ba)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_inteq_abel_weak_lin.alpha"></a>`alpha` | `real` |  |
| <a name="fld-nag_inteq_abel_weak_lin.kernel"></a>`kernel` | `real * real -> real` |  |
| <a name="fld-nag_inteq_abel_weak_lin.g"></a>`g` | `real -> real` |  |
| <a name="fld-nag_inteq_abel_weak_lin.a"></a>`a` | `real` |  |
| <a name="fld-nag_inteq_abel_weak_lin.b"></a>`b` | `real` |  |
| <a name="fld-nag_inteq_abel_weak_lin.order"></a>`order` | `int` |  |
| <a name="fld-nag_inteq_abel_weak_lin.steps"></a>`steps` | `int` |  |

### <a name="val-d05bd"></a>`d05bd`

```sml
val d05bd : {
  alpha : real,
  kernel : real * real -> real,
  g : real -> real,
  a : real,
  b : real,
  order : int,
  steps : int
} -> IntEq.solution
```

`d05bd prob` solves linear weakly-singular Abel 1st-kind `integral_a^x (x - t)^(-alpha) k(x, t) y(t) dt = g(x)`.

**Equivalents** NAG [`d05bd`](#val-d05bd) ([`nag_inteq_abel_weak_first`](#val-nag_inteq_abel_weak_first)); [`IntEq.abel1`](../../../math/diffeq/sig/INT_EQ.md#val-abel1).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d05bd.alpha"></a>`alpha` | `real` |  |
| <a name="fld-d05bd.kernel"></a>`kernel` | `real * real -> real` |  |
| <a name="fld-d05bd.g"></a>`g` | `real -> real` |  |
| <a name="fld-d05bd.a"></a>`a` | `real` |  |
| <a name="fld-d05bd.b"></a>`b` | `real` |  |
| <a name="fld-d05bd.order"></a>`order` | `int` |  |
| <a name="fld-d05bd.steps"></a>`steps` | `int` |  |

### <a name="val-nag_inteq_abel_weak_first"></a>`nag_inteq_abel_weak_first`

```sml
val nag_inteq_abel_weak_first : {
  alpha : real,
  kernel : real * real -> real,
  g : real -> real,
  a : real,
  b : real,
  order : int,
  steps : int
} -> IntEq.solution
```

`nag_inteq_abel_weak_first prob` solves a weakly-singular Abel 1st-kind equation ([`d05bd`](#val-d05bd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_inteq_abel_weak_first.alpha"></a>`alpha` | `real` |  |
| <a name="fld-nag_inteq_abel_weak_first.kernel"></a>`kernel` | `real * real -> real` |  |
| <a name="fld-nag_inteq_abel_weak_first.g"></a>`g` | `real -> real` |  |
| <a name="fld-nag_inteq_abel_weak_first.a"></a>`a` | `real` |  |
| <a name="fld-nag_inteq_abel_weak_first.b"></a>`b` | `real` |  |
| <a name="fld-nag_inteq_abel_weak_first.order"></a>`order` | `int` |  |
| <a name="fld-nag_inteq_abel_weak_first.steps"></a>`steps` | `int` |  |

### <a name="val-d05be"></a>`d05be`

```sml
val d05be : {
  alpha : real,
  kernel : real * real * real -> real,
  g : real -> real,
  a : real,
  b : real,
  order : int,
  steps : int
} -> IntEq.solution
```

`d05be prob` solves nonlinear weakly-singular Abel 2nd-kind `y(x) = g(x) + integral_a^x (x - t)^(-alpha) k(x, t, y(t)) dt`.

**Equivalents** NAG [`d05be`](#val-d05be) ([`nag_inteq_abel_weak_nonlin`](#val-nag_inteq_abel_weak_nonlin)); [`IntEq.abel2`](../../../math/diffeq/sig/INT_EQ.md#val-abel2).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d05be.alpha"></a>`alpha` | `real` |  |
| <a name="fld-d05be.kernel"></a>`kernel` | `real * real * real -> real` |  |
| <a name="fld-d05be.g"></a>`g` | `real -> real` |  |
| <a name="fld-d05be.a"></a>`a` | `real` |  |
| <a name="fld-d05be.b"></a>`b` | `real` |  |
| <a name="fld-d05be.order"></a>`order` | `int` |  |
| <a name="fld-d05be.steps"></a>`steps` | `int` |  |

### <a name="val-nag_inteq_abel_weak_nonlin"></a>`nag_inteq_abel_weak_nonlin`

```sml
val nag_inteq_abel_weak_nonlin : {
  alpha : real,
  kernel : real * real * real -> real,
  g : real -> real,
  a : real,
  b : real,
  order : int,
  steps : int
} -> IntEq.solution
```

`nag_inteq_abel_weak_nonlin prob` solves a nonlinear weakly-singular Abel 2nd-kind equation ([`d05be`](#val-d05be)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_inteq_abel_weak_nonlin.alpha"></a>`alpha` | `real` |  |
| <a name="fld-nag_inteq_abel_weak_nonlin.kernel"></a>`kernel` | `real * real * real -> real` |  |
| <a name="fld-nag_inteq_abel_weak_nonlin.g"></a>`g` | `real -> real` |  |
| <a name="fld-nag_inteq_abel_weak_nonlin.a"></a>`a` | `real` |  |
| <a name="fld-nag_inteq_abel_weak_nonlin.b"></a>`b` | `real` |  |
| <a name="fld-nag_inteq_abel_weak_nonlin.order"></a>`order` | `int` |  |
| <a name="fld-nag_inteq_abel_weak_nonlin.steps"></a>`steps` | `int` |  |

---

<sub>Generated by runedoc from lib/compat/nag/diffeq/nag\_d05\_sig.sml; do not edit.</sub>
