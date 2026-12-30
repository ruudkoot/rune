# signature LFSR

[Coding Theory](../README.md) &rsaquo; Mathematics &rsaquo; **LFSR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/math/code/lfsr\_sig.sml](../../../../../lib/math/code/lfsr_sig.sml) |

## Synopsis

```sml
signature LFSR
structure Lfsr :> LFSR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Lfsr`](../str/Lfsr.md) | Linear feedback shift registers (LFSRs), exact algebraic periods, Berlekamp-Massey linear complexity, shrinking and alternating-step generators, decimation, periodic correlations, and SHA-1 digests via `Sha1` in `lib/digest` (Magma V2.30 Chapter `H172`). | [lib/math/code/lfsr.sml](../../../../../lib/math/code/lfsr.sml) |

Linear feedback shift registers (LFSRs), exact algebraic periods,
Berlekamp-Massey linear complexity, shrinking and alternating-step
stream generators, decimation, periodic correlations, and SHA-1 digests
bridging directly to [`Sha1`](../../../digest/str/Sha1.md) in `lib/digest` (Magma V2.30 Chapter `H172`).

**Equivalents** Magma V2.30 `H172`, `LFSRStep`, `LFSRSequence`,
`BerlekampMassey`, `ShrinkingGenerator`, `AlternatingStepGenerator`,
`Decimation`, `AutoCorrelation`, `CrossCorrelation`, `SHA1`.

## Contents

[Types](#types) &middot;
[Construction and stepping](#construction-and-stepping) &middot;
[Algebraic period and Berlekamp-Massey](#algebraic-period-and-berlekamp-massey) &middot;
[Nonlinear generators, decimation, correlations, and SHA-1](#nonlinear-generators-decimation-correlations-and-sha-1)

## Interface

<pre>
signature LFSR =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-bm_result">bm_result</a> = {
    <a href="#fld-bm_result.linearcomplexity">linearComplexity</a> : int,
    <a href="#fld-bm_result.connectionpoly">connectionPoly</a> : FiniteField.elt PolyCtx.poly
  }
  val <a href="#val-init">init</a> : FiniteField.field * FiniteField.elt PolyCtx.poly * FiniteField.elt vector -&gt; t
  val <a href="#val-initbits">initBits</a> : bool vector * bool vector -&gt; t
  val <a href="#val-field">field</a> : t -&gt; FiniteField.field
  val <a href="#val-connectionpoly">connectionPoly</a> : t -&gt; FiniteField.elt PolyCtx.poly
  val <a href="#val-state">state</a> : t -&gt; FiniteField.elt vector
  val <a href="#val-degree">degree</a> : t -&gt; int
  val <a href="#val-step">step</a> : t -&gt; FiniteField.elt * t
  val <a href="#val-stepn">stepN</a> : t * int -&gt; FiniteField.elt vector * t
  val <a href="#val-sequence">sequence</a> : t * int -&gt; FiniteField.elt vector
  val <a href="#val-sequencebits">sequenceBits</a> : t * int -&gt; bool vector
  val <a href="#val-period">period</a> : t -&gt; IntInf.int
  val <a href="#val-berlekampmassey">berlekampMassey</a> : FiniteField.field * FiniteField.elt vector -&gt; bm_result
  val <a href="#val-berlekampmasseybits">berlekampMasseyBits</a> : bool vector -&gt; {<a href="#fld-berlekampmasseybits.linearcomplexity">linearComplexity</a> : int, <a href="#fld-berlekampmasseybits.connectioncoeffs">connectionCoeffs</a> : bool vector}
  val <a href="#val-shrinkinggenerator">shrinkingGenerator</a> : {<a href="#fld-shrinkinggenerator.control">control</a> : t, <a href="#fld-shrinkinggenerator.data">data</a> : t, <a href="#fld-shrinkinggenerator.length">length</a> : int, <a href="#fld-shrinkinggenerator.maxsteps">maxSteps</a> : int} -&gt; bool vector
  val <a href="#val-alternatingstepgenerator">alternatingStepGenerator</a> : {<a href="#fld-alternatingstepgenerator.control">control</a> : t, <a href="#fld-alternatingstepgenerator.lfsr1">lfsr1</a> : t, <a href="#fld-alternatingstepgenerator.lfsr2">lfsr2</a> : t, <a href="#fld-alternatingstepgenerator.length">length</a> : int} -&gt; bool vector
  val <a href="#val-decimation">decimation</a> : 'a vector * int * int -&gt; 'a vector
  val <a href="#val-periodicdecimation">periodicDecimation</a> : 'a vector * int * int * int -&gt; 'a vector
  val <a href="#val-autocorrelation">autoCorrelation</a> : bool vector * int -&gt; int
  val <a href="#val-crosscorrelation">crossCorrelation</a> : bool vector * bool vector * int -&gt; int
  val <a href="#val-sha1digest">sha1Digest</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-sha1hex">sha1Hex</a> : string -&gt; string
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable LFSR state over a [`FiniteField.field`](../../algebra/sig/FINITE_FIELD_MOD.md#type-field) with connection polynomial `C(x) = 1 + c_1 x + ... + c_L x^L`.

### <a name="type-bm_result"></a>`bm_result`

```sml
type bm_result = {
  linearComplexity : int,
  connectionPoly : FiniteField.elt PolyCtx.poly
}
```

Minimal linear-recurrence synthesis returned by [`berlekampMassey`](#val-berlekampmassey).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bm_result.linearcomplexity"></a>`linearComplexity` | `int` | Shortest LFSR length `L` generating the input sequence. |
| <a name="fld-bm_result.connectionpoly"></a>`connectionPoly` | `FiniteField.elt PolyCtx.poly` | Connection polynomial `C(x) = 1 + c_1 x + ... + c_L x^L`. |

## Construction and stepping

### <a name="val-init"></a>`init`

```sml
val init : FiniteField.field * FiniteField.elt PolyCtx.poly * FiniteField.elt vector -> t
```

`init (f, connPoly, initState)` creates an LFSR over `f` with connection polynomial `connPoly` (`c_0 <> 0`) and initial state `initState`.

Normalizes `connPoly` so `c_0 = 1`; requires `Vector.length initState = degree connPoly >= 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `connPoly` has zero constant term or degree `< 1`, or `DimensionMismatch` on state length.

**Equivalents** Magma V2.30 `LFSRSequence`, `LFSRStep`.

### <a name="val-initbits"></a>`initBits`

```sml
val initBits : bool vector * bool vector -> t
```

`initBits (connCoeffs, initState)` creates a binary `F_2` LFSR from ascending Boolean connection coefficients (`c_0 = true`) and state.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if invalid.

### <a name="val-field"></a>`field`

```sml
val field : t -> FiniteField.field
```

`field r` returns the underlying [`FiniteField.field`](../../algebra/sig/FINITE_FIELD_MOD.md#type-field) of `r`.

### <a name="val-connectionpoly"></a>`connectionPoly`

```sml
val connectionPoly : t -> FiniteField.elt PolyCtx.poly
```

`connectionPoly r` returns the normalized connection polynomial `C(x)` (`c_0 = 1`).

### <a name="val-state"></a>`state`

```sml
val state : t -> FiniteField.elt vector
```

`state r` returns the current shift-register state vector `[s_0, ..., s_{L-1}]`.

### <a name="val-degree"></a>`degree`

```sml
val degree : t -> int
```

`degree r` returns the register length `L`.

### <a name="val-step"></a>`step`

```sml
val step : t -> FiniteField.elt * t
```

`step r` advances `r` by one clock cycle, returning `(outputElem, nextLfsr)`.

**Equivalents** Magma V2.30 `LFSRStep`.

### <a name="val-stepn"></a>`stepN`

```sml
val stepN : t * int -> FiniteField.elt vector * t
```

`stepN (r, k)` advances `r` by `k >= 0` cycles, returning `(outputs, nextLfsr)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 0` or `Budget` if `k` exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

### <a name="val-sequence"></a>`sequence`

```sml
val sequence : t * int -> FiniteField.elt vector
```

`sequence (r, k)` generates the first `k >= 0` sequence elements `[s_0, ..., s_{k-1}]` from `r`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 0` or `Budget` if `k` exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `LFSRSequence`.

### <a name="val-sequencebits"></a>`sequenceBits`

```sml
val sequenceBits : t * int -> bool vector
```

`sequenceBits (r, k)` generates `k >= 0` Boolean output bits from a binary `F_2` LFSR.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r` is not over `F_2` or `k < 0`, or `Budget` if oversized.

## Algebraic period and Berlekamp-Massey

### <a name="val-period"></a>`period`

```sml
val period : t -> IntInf.int
```

`period r` computes the exact eventual period of the infinite sequence generated by `r` via connection-polynomial factorization and order.

Returns `1` for zero or eventually zero sequences.

### <a name="val-berlekampmassey"></a>`berlekampMassey`

```sml
val berlekampMassey : FiniteField.field * FiniteField.elt vector -> bm_result
```

`berlekampMassey (f, seq)` computes the exact linear complexity and minimal connection polynomial of `seq` over `f`.

**Equivalents** Magma V2.30 `BerlekampMassey`.

### <a name="val-berlekampmasseybits"></a>`berlekampMasseyBits`

```sml
val berlekampMasseyBits : bool vector -> {linearComplexity : int, connectionCoeffs : bool vector}
```

`berlekampMasseyBits seq` runs Berlekamp-Massey over `F_2` on a Boolean bit sequence.

**Equivalents** Magma V2.30 `BerlekampMassey`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-berlekampmasseybits.linearcomplexity"></a>`linearComplexity` | `int` |  |
| <a name="fld-berlekampmasseybits.connectioncoeffs"></a>`connectionCoeffs` | `bool vector` |  |

## Nonlinear generators, decimation, correlations, and SHA-1

### <a name="val-shrinkinggenerator"></a>`shrinkingGenerator`

```sml
val shrinkingGenerator : {control : t, data : t, length : int, maxSteps : int} -> bool vector
```

`shrinkingGenerator spec` generates [`length`](../../../basis/sig/LIST.md#val-length) bits from binary `control` and `data` LFSRs, emitting `data` when `control` outputs `1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if either LFSR is not binary or counts are invalid, or `Budget` if `maxSteps` is exhausted.

**Equivalents** Magma V2.30 `ShrinkingGenerator`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shrinkinggenerator.control"></a>`control` | `t` |  |
| <a name="fld-shrinkinggenerator.data"></a>`data` | `t` |  |
| <a name="fld-shrinkinggenerator.length"></a>`length` | `int` |  |
| <a name="fld-shrinkinggenerator.maxsteps"></a>`maxSteps` | `int` |  |

### <a name="val-alternatingstepgenerator"></a>`alternatingStepGenerator`

```sml
val alternatingStepGenerator : {control : t, lfsr1 : t, lfsr2 : t, length : int} -> bool vector
```

`alternatingStepGenerator spec` generates [`length`](../../../basis/sig/LIST.md#val-length) bits by stepping `lfsr1` when `control = 1` and `lfsr2` when `control = 0`, emitting their XOR.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any LFSR is not binary or `length < 0`, or `Budget` if oversized.

**Equivalents** Magma V2.30 `AlternatingStepGenerator`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-alternatingstepgenerator.control"></a>`control` | `t` |  |
| <a name="fld-alternatingstepgenerator.lfsr1"></a>`lfsr1` | `t` |  |
| <a name="fld-alternatingstepgenerator.lfsr2"></a>`lfsr2` | `t` |  |
| <a name="fld-alternatingstepgenerator.length"></a>`length` | `int` |  |

### <a name="val-decimation"></a>`decimation`

```sml
val decimation : 'a vector * int * int -> 'a vector
```

`decimation (seq, start, step)` extracts elements `seq[start + i * step]` within bounds (`start >= 0`, `step >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `start < 0` or `step < 1`.

**Equivalents** Magma V2.30 `Decimation`.

### <a name="val-periodicdecimation"></a>`periodicDecimation`

```sml
val periodicDecimation : 'a vector * int * int * int -> 'a vector
```

`periodicDecimation (seq, start, step, count)` extracts `count` elements cycling modulo `Vector.length seq`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `seq` is empty (with `count > 0`), `step < 1`, or `count < 0`.

### <a name="val-autocorrelation"></a>`autoCorrelation`

```sml
val autoCorrelation : bool vector * int -> int
```

`autoCorrelation (seq, shift)` computes the exact periodic binary autocorrelation `sum_i (-1)^(s_i xor s_{(i+shift) mod n})`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `seq` is empty.

**Equivalents** Magma V2.30 `AutoCorrelation`.

### <a name="val-crosscorrelation"></a>`crossCorrelation`

```sml
val crossCorrelation : bool vector * bool vector * int -> int
```

`crossCorrelation (a, b, shift)` computes the exact periodic binary cross-correlation of same-length sequences `a` and `b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if empty or `DimensionMismatch` if lengths differ.

**Equivalents** Magma V2.30 `CrossCorrelation`.

### <a name="val-sha1digest"></a>`sha1Digest`

```sml
val sha1Digest : Word8Vector.vector -> Word8Vector.vector
```

`sha1Digest bytes` computes the 20-byte FIPS 180-4 SHA-1 digest via [`Sha1.digest`](../../../digest/sig/DIGEST.md#val-digest).

**Equivalents** Magma V2.30 `SHA1`.

### <a name="val-sha1hex"></a>`sha1Hex`

```sml
val sha1Hex : string -> string
```

`sha1Hex text` computes the 40-character lowercase hexadecimal SHA-1 digest of ASCII/raw string `text` via [`Sha1`](../../../digest/str/Sha1.md).

**Equivalents** Magma V2.30 `SHA1`.

---

<sub>Generated by runedoc from lib/math/code/lfsr\_sig.sml; do not edit.</sub>
