# signature NAG_A02

[NAG Compatibility: Base Utilities](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_A02**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/base/nag\_a02\_sig.sml](../../../../../lib/compat/nag/base/nag_a02_sig.sml) |

## Synopsis

```sml
signature NAG_A02
structure NagA02 :> NAG_A02
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagA02`](../str/NagA02.md) | NAG Mark 31.1 Chapter A02 complex arithmetic compatibility facade. | [lib/compat/nag/base/nag\_a02.sml](../../../../../lib/compat/nag/base/nag_a02.sml) |

NAG Mark 31.1 Chapter `A02` complex arithmetic compatibility facade.

Shallow delegation over [`Complex`](../../../math/float/str/Complex.md) exposing canonical NAG `A02` short names
and descriptive long-name aliases.

**Equivalents** NAG Mark 31.1 `A02` ([`a02aa`](#val-a02aa), [`a02ab`](#val-a02ab), [`a02ac`](#val-a02ac)), `S01`
(`s01ba`, `s01ea`).

## Contents

[Canonical short names](#canonical-short-names) &middot;
[Descriptive long-name aliases](#descriptive-long-name-aliases)

## Interface

<pre>
signature NAG_A02 =
sig
  type <a href="#type-complex">complex</a> = Complex.t
  val <a href="#val-a02aa">a02aa</a> : complex -&gt; complex
  val <a href="#val-a02ab">a02ab</a> : complex -&gt; real
  val <a href="#val-a02ac">a02ac</a> : complex * complex -&gt; complex
  val <a href="#val-nag_complex_sqrt">nag_complex_sqrt</a> : complex -&gt; complex
  val <a href="#val-nag_complex_abs">nag_complex_abs</a> : complex -&gt; real
  val <a href="#val-nag_complex_divide">nag_complex_divide</a> : complex * complex -&gt; complex
  val <a href="#val-nag_complex_expm1">nag_complex_expm1</a> : complex -&gt; complex
  val <a href="#val-nag_complex_log1p">nag_complex_log1p</a> : complex -&gt; complex
  val <a href="#val-nag_complex_hypot">nag_complex_hypot</a> : complex * complex -&gt; real
end
</pre>

### <a name="type-complex"></a>`complex`

```sml
type complex = Complex.t
```

Complex number in rectangular Cartesian form ([`Complex.t`](../../../math/float/sig/COMPLEX.md#type-t)).

## Canonical short names

### <a name="val-a02aa"></a>`a02aa`

```sml
val a02aa : complex -> complex
```

`a02aa z` computes the principal complex square root of `z` with non-negative real part.

**Equivalents** NAG [`a02aa`](#val-a02aa) ([`nag_complex_sqrt`](#val-nag_complex_sqrt)); [`Complex.sqrt`](../../../math/float/sig/COMPLEX.md#val-sqrt).

### <a name="val-a02ab"></a>`a02ab`

```sml
val a02ab : complex -> real
```

`a02ab z` computes the overflow-safe complex modulus `sqrt(re^2 + im^2)`.

**Equivalents** NAG [`a02ab`](#val-a02ab) ([`nag_complex_abs`](#val-nag_complex_abs)); [`Complex.abs`](../../../math/float/sig/COMPLEX.md#val-abs).

### <a name="val-a02ac"></a>`a02ac`

```sml
val a02ac : complex * complex -> complex
```

`a02ac (z, w)` computes the overflow-safe complex quotient `z / w` via scaled Smith division.

**Equivalents** NAG [`a02ac`](#val-a02ac) ([`nag_complex_divide`](#val-nag_complex_divide)); [`Complex.divide`](../../../math/float/sig/COMPLEX.md#val-divide).

## Descriptive long-name aliases

### <a name="val-nag_complex_sqrt"></a>`nag_complex_sqrt`

```sml
val nag_complex_sqrt : complex -> complex
```

`nag_complex_sqrt z` computes the principal complex square root of `z` ([`a02aa`](#val-a02aa)).

**Equivalents** NAG [`a02aa`](#val-a02aa) ([`nag_complex_sqrt`](#val-nag_complex_sqrt)); [`Complex.sqrt`](../../../math/float/sig/COMPLEX.md#val-sqrt).

### <a name="val-nag_complex_abs"></a>`nag_complex_abs`

```sml
val nag_complex_abs : complex -> real
```

`nag_complex_abs z` computes the overflow-safe complex modulus of `z` ([`a02ab`](#val-a02ab)).

**Equivalents** NAG [`a02ab`](#val-a02ab) ([`nag_complex_abs`](#val-nag_complex_abs)); [`Complex.abs`](../../../math/float/sig/COMPLEX.md#val-abs).

### <a name="val-nag_complex_divide"></a>`nag_complex_divide`

```sml
val nag_complex_divide : complex * complex -> complex
```

`nag_complex_divide (z, w)` computes the overflow-safe complex quotient `z / w` ([`a02ac`](#val-a02ac)).

**Equivalents** NAG [`a02ac`](#val-a02ac) ([`nag_complex_divide`](#val-nag_complex_divide)); [`Complex.divide`](../../../math/float/sig/COMPLEX.md#val-divide).

### <a name="val-nag_complex_expm1"></a>`nag_complex_expm1`

```sml
val nag_complex_expm1 : complex -> complex
```

`nag_complex_expm1 z` computes `exp(z) - 1` accurately for small `|z|` without cancellation.

**Equivalents** [`Complex.expm1`](../../../math/float/sig/COMPLEX.md#val-expm1).

### <a name="val-nag_complex_log1p"></a>`nag_complex_log1p`

```sml
val nag_complex_log1p : complex -> complex
```

`nag_complex_log1p z` computes the principal branch of `ln(1 + z)` accurately for small `|z|`.

**Equivalents** NAG `s01ba` (complex extension); [`Complex.log1p`](../../../math/float/sig/COMPLEX.md#val-log1p).

### <a name="val-nag_complex_hypot"></a>`nag_complex_hypot`

```sml
val nag_complex_hypot : complex * complex -> real
```

`nag_complex_hypot (z, w)` computes the overflow-safe Euclidean norm `sqrt(|z|^2 + |w|^2)`.

**Equivalents** [`Complex.hypot`](../../../math/float/sig/COMPLEX.md#val-hypot).

---

<sub>Generated by runedoc from lib/compat/nag/base/nag\_a02\_sig.sml; do not edit.</sub>
