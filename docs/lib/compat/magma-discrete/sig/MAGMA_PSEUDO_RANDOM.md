# signature MAGMA_PSEUDO_RANDOM

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_PSEUDO_RANDOM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_code\_lp\_sig.sml](../../../../../lib/compat/magma/discrete/magma_code_lp_sig.sml) |

## Synopsis

```sml
signature MAGMA_PSEUDO_RANDOM
structure MagmaPseudoRandom :> MAGMA_PSEUDO_RANDOM where type lfsr = Lfsr.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaPseudoRandom`](../str/MagmaPseudoRandom.md) | Magma V2.30 typed Pseudo-Random Bit Sequences compatibility facade (`H172`). | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../../lib/compat/magma/discrete/magma_code_lp.sml) |

Magma V2.30 Pseudo-Random Bit Sequences compatibility facade (`H172`).

**Equivalents** Magma V2.30 `H172` ([`LFSRStep`](#val-lfsrstep), [`LFSRSequence`](#val-lfsrsequence),
[`BerlekampMassey`](#val-berlekampmassey), [`ShrinkingGenerator`](#val-shrinkinggenerator), [`AlternatingStepGenerator`](#val-alternatingstepgenerator),
[`Decimation`](#val-decimation), [`AutoCorrelation`](#val-autocorrelation), [`CrossCorrelation`](#val-crosscorrelation), [`SHA1`](#val-sha1)).

## Interface

<pre>
signature MAGMA_PSEUDO_RANDOM =
sig
  type <a href="#type-lfsr">lfsr</a>
  type <a href="#type-bm_result">bm_result</a> = Lfsr.bm_result
  val <a href="#val-init">Init</a> : FiniteField.field * FiniteField.elt PolyCtx.poly * FiniteField.elt vector -&gt; lfsr
  val <a href="#val-initbits">InitBits</a> : bool vector * bool vector -&gt; lfsr
  val <a href="#val-basefield">BaseField</a> : lfsr -&gt; FiniteField.field
  val <a href="#val-connectionpolynomial">ConnectionPolynomial</a> : lfsr -&gt; FiniteField.elt PolyCtx.poly
  val <a href="#val-state">State</a> : lfsr -&gt; FiniteField.elt vector
  val <a href="#val-degree">Degree</a> : lfsr -&gt; int
  val <a href="#val-lfsrstep">LFSRStep</a> : lfsr -&gt; FiniteField.elt * lfsr
  val <a href="#val-lfsrstepn">LFSRStepN</a> : lfsr * int -&gt; FiniteField.elt vector * lfsr
  val <a href="#val-lfsrsequence">LFSRSequence</a> : lfsr * int -&gt; FiniteField.elt vector
  val <a href="#val-lfsrsequencebits">LFSRSequenceBits</a> : lfsr * int -&gt; bool vector
  val <a href="#val-period">Period</a> : lfsr -&gt; IntInf.int
  val <a href="#val-berlekampmassey">BerlekampMassey</a> : FiniteField.field * FiniteField.elt vector -&gt; bm_result
  val <a href="#val-berlekampmasseybits">BerlekampMasseyBits</a> : bool vector -&gt; {<a href="#fld-berlekampmasseybits.linearcomplexity">linearComplexity</a> : int, <a href="#fld-berlekampmasseybits.connectioncoeffs">connectionCoeffs</a> : bool vector}
  val <a href="#val-shrinkinggenerator">ShrinkingGenerator</a> : {<a href="#fld-shrinkinggenerator.control">control</a> : lfsr, <a href="#fld-shrinkinggenerator.data">data</a> : lfsr, <a href="#fld-shrinkinggenerator.length">length</a> : int, <a href="#fld-shrinkinggenerator.maxsteps">maxSteps</a> : int} -&gt; bool vector
  val <a href="#val-alternatingstepgenerator">AlternatingStepGenerator</a> : {<a href="#fld-alternatingstepgenerator.control">control</a> : lfsr, <a href="#fld-alternatingstepgenerator.lfsr1">lfsr1</a> : lfsr, <a href="#fld-alternatingstepgenerator.lfsr2">lfsr2</a> : lfsr, <a href="#fld-alternatingstepgenerator.length">length</a> : int} -&gt; bool vector
  val <a href="#val-decimation">Decimation</a> : 'a vector * int * int -&gt; 'a vector
  val <a href="#val-periodicdecimation">PeriodicDecimation</a> : 'a vector * int * int * int -&gt; 'a vector
  val <a href="#val-autocorrelation">AutoCorrelation</a> : bool vector * int -&gt; int
  val <a href="#val-crosscorrelation">CrossCorrelation</a> : bool vector * bool vector * int -&gt; int
  val <a href="#val-sha1">SHA1</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-sha1hex">SHA1Hex</a> : string -&gt; string
end
</pre>

### <a name="type-lfsr"></a>`lfsr`

```sml
type lfsr
```

LFSR state handle ([`Lfsr.t`](../../../math/code/sig/LFSR.md#type-t), refined via `where type`).

### <a name="type-bm_result"></a>`bm_result`

```sml
type bm_result = Lfsr.bm_result
```

Berlekamp-Massey synthesis result ([`Lfsr.bm_result`](../../../math/code/sig/LFSR.md#type-bm_result)).

### <a name="val-init"></a>`Init`

```sml
val Init : FiniteField.field * FiniteField.elt PolyCtx.poly * FiniteField.elt vector -> lfsr
```

`Init (f, connPoly, initState)` creates an LFSR over `f`.

### <a name="val-initbits"></a>`InitBits`

```sml
val InitBits : bool vector * bool vector -> lfsr
```

`InitBits (connCoeffs, initState)` creates a binary `F_2` LFSR.

### <a name="val-basefield"></a>`BaseField`

```sml
val BaseField : lfsr -> FiniteField.field
```

`BaseField r` returns the finite field of `r`.

### <a name="val-connectionpolynomial"></a>`ConnectionPolynomial`

```sml
val ConnectionPolynomial : lfsr -> FiniteField.elt PolyCtx.poly
```

`ConnectionPolynomial r` returns the normalized connection polynomial `C(x)` of `r`.

### <a name="val-state"></a>`State`

```sml
val State : lfsr -> FiniteField.elt vector
```

`State r` returns the current shift-register state vector.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : lfsr -> int
```

`Degree r` returns the register length `L`.

### <a name="val-lfsrstep"></a>`LFSRStep`

```sml
val LFSRStep : lfsr -> FiniteField.elt * lfsr
```

`LFSRStep r` advances `r` by one cycle returning `(output, nextLfsr)`.

### <a name="val-lfsrstepn"></a>`LFSRStepN`

```sml
val LFSRStepN : lfsr * int -> FiniteField.elt vector * lfsr
```

`LFSRStepN (r, k)` advances `r` by `k` cycles returning `(outputs, nextLfsr)`.

### <a name="val-lfsrsequence"></a>`LFSRSequence`

```sml
val LFSRSequence : lfsr * int -> FiniteField.elt vector
```

`LFSRSequence (r, k)` generates `k` output elements from `r`.

### <a name="val-lfsrsequencebits"></a>`LFSRSequenceBits`

```sml
val LFSRSequenceBits : lfsr * int -> bool vector
```

`LFSRSequenceBits (r, k)` generates `k` Boolean output bits from a binary LFSR.

### <a name="val-period"></a>`Period`

```sml
val Period : lfsr -> IntInf.int
```

`Period r` computes the exact eventual period of `r`.

### <a name="val-berlekampmassey"></a>`BerlekampMassey`

```sml
val BerlekampMassey : FiniteField.field * FiniteField.elt vector -> bm_result
```

`BerlekampMassey (f, seq)` computes linear complexity and minimal connection polynomial over `f`.

### <a name="val-berlekampmasseybits"></a>`BerlekampMasseyBits`

```sml
val BerlekampMasseyBits : bool vector -> {linearComplexity : int, connectionCoeffs : bool vector}
```

`BerlekampMasseyBits seq` runs Berlekamp-Massey over `F_2` on Boolean bits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-berlekampmasseybits.linearcomplexity"></a>`linearComplexity` | `int` |  |
| <a name="fld-berlekampmasseybits.connectioncoeffs"></a>`connectionCoeffs` | `bool vector` |  |

### <a name="val-shrinkinggenerator"></a>`ShrinkingGenerator`

```sml
val ShrinkingGenerator : {control : lfsr, data : lfsr, length : int, maxSteps : int} -> bool vector
```

`ShrinkingGenerator spec` generates binary bits via a shrinking generator.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shrinkinggenerator.control"></a>`control` | `lfsr` |  |
| <a name="fld-shrinkinggenerator.data"></a>`data` | `lfsr` |  |
| <a name="fld-shrinkinggenerator.length"></a>`length` | `int` |  |
| <a name="fld-shrinkinggenerator.maxsteps"></a>`maxSteps` | `int` |  |

### <a name="val-alternatingstepgenerator"></a>`AlternatingStepGenerator`

```sml
val AlternatingStepGenerator : {control : lfsr, lfsr1 : lfsr, lfsr2 : lfsr, length : int} -> bool vector
```

`AlternatingStepGenerator spec` generates binary bits via an alternating-step generator.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-alternatingstepgenerator.control"></a>`control` | `lfsr` |  |
| <a name="fld-alternatingstepgenerator.lfsr1"></a>`lfsr1` | `lfsr` |  |
| <a name="fld-alternatingstepgenerator.lfsr2"></a>`lfsr2` | `lfsr` |  |
| <a name="fld-alternatingstepgenerator.length"></a>`length` | `int` |  |

### <a name="val-decimation"></a>`Decimation`

```sml
val Decimation : 'a vector * int * int -> 'a vector
```

`Decimation (seq, start, step)` extracts `seq[start + i * step]` within bounds.

### <a name="val-periodicdecimation"></a>`PeriodicDecimation`

```sml
val PeriodicDecimation : 'a vector * int * int * int -> 'a vector
```

`PeriodicDecimation (seq, start, step, count)` extracts `count` cyclically decimated elements.

### <a name="val-autocorrelation"></a>`AutoCorrelation`

```sml
val AutoCorrelation : bool vector * int -> int
```

`AutoCorrelation (seq, shift)` computes the exact periodic binary autocorrelation.

### <a name="val-crosscorrelation"></a>`CrossCorrelation`

```sml
val CrossCorrelation : bool vector * bool vector * int -> int
```

`CrossCorrelation (a, b, shift)` computes the exact periodic binary cross-correlation.

### <a name="val-sha1"></a>`SHA1`

```sml
val SHA1 : Word8Vector.vector -> Word8Vector.vector
```

`SHA1 bytes` computes the 20-byte FIPS 180-4 SHA-1 digest.

### <a name="val-sha1hex"></a>`SHA1Hex`

```sml
val SHA1Hex : string -> string
```

`SHA1Hex text` computes the 40-character lowercase hexadecimal SHA-1 digest of `text`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_code\_lp\_sig.sml; do not edit.</sub>
