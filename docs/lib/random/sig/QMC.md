# signature QMC

[Random numbers](../README.md) &rsaquo; Mathematics &rsaquo; **QMC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/random/qmc\_sig.sml](../../../../lib/random/qmc_sig.sml) |

## Synopsis

```sml
signature QMC
structure Qmc :> QMC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Qmc`](../str/Qmc.md) |  | [lib/random/qmc.sml](../../../../lib/random/qmc.sml) |

Pure immutable quasi-Monte Carlo (QMC) low-discrepancy sequences and Latin
Hypercube designs.

Shared across `lib/math/float` (`Integrate` QMC quadrature), `lib/stats`
(Genz multivariate Normal/t CDF, G05 simulation), `lib/ml` (`MlHpo`),
`lib/finance` (`MonteCarlo`), and `lib/math/opt` (global optimization).

**Equivalents** NAG Mark 31.1 `G05` (`g05yl`, `g05ym`, `g05yn`, `g05yp`,
`g05yq`); SciPy `scipy.stats.qmc` ([`Sobol`](#con-sobol), [`Halton`](#con-halton), `LatinHypercube`).

## Contents

[Sequence families and scrambling](#sequence-families-and-scrambling) &middot;
[Lifecycle and point generation](#lifecycle-and-point-generation) &middot;
[Latin Hypercube Sampling](#latin-hypercube-sampling)

## Interface

<pre>
signature QMC =
sig
  datatype <a href="#type-sequence">sequence</a> =
      <a href="#con-sobol">Sobol</a>
    | <a href="#con-halton">Halton</a>
    | <a href="#con-faure">Faure</a>
    | <a href="#con-niederreiter">Niederreiter</a>
  datatype <a href="#type-scrambling">scrambling</a> =
      <a href="#con-unscrambled">Unscrambled</a>
    | <a href="#con-digitalshift">DigitalShift</a> of Random.gen
    | <a href="#con-owenscramble">OwenScramble</a> of Random.gen
  type <a href="#type-state">state</a>
  val <a href="#val-init">init</a> : {
    <a href="#fld-init.sequence">sequence</a> : sequence,
    <a href="#fld-init.dim">dim</a> : int,
    <a href="#fld-init.scrambling">scrambling</a> : scrambling,
    <a href="#fld-init.skip">skip</a> : int
  } -&gt; state
  val <a href="#val-dim">dim</a> : state -&gt; int
  val <a href="#val-index">index</a> : state -&gt; int
  val <a href="#val-fastforward">fastForward</a> : int * state -&gt; state
  val <a href="#val-next">next</a> : state -&gt; RealVector.vector * state
  val <a href="#val-take">take</a> : int * state -&gt; RealVector.vector vector * state
  val <a href="#val-latinhypercube">latinHypercube</a> : {
    <a href="#fld-latinhypercube.dim">dim</a> : int,
    <a href="#fld-latinhypercube.n">n</a> : int,
    <a href="#fld-latinhypercube.centered">centered</a> : bool,
    <a href="#fld-latinhypercube.rng">rng</a> : Random.gen
  } -&gt; RealVector.vector vector * Random.gen
end
</pre>

## Sequence families and scrambling

### <a name="type-sequence"></a>`sequence`

```sml
datatype sequence =
    Sobol
  | Halton
  | Faure
  | Niederreiter
```

Supported low-discrepancy sequence constructions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sobol"></a>`Sobol` |  | Sobol digital net using Joe-Kuo (2010) direction numbers (up to 21,201 dimensions). |
| <a name="con-halton"></a>`Halton` |  | Halton radical-inverse prime-base sequence. |
| <a name="con-faure"></a>`Faure` |  | Faure base-p digital sequence over the smallest prime `p >= dim`. |
| <a name="con-niederreiter"></a>`Niederreiter` |  | Niederreiter base-2 digital net over irreducible polynomials in `GF(2)[x]`. |

### <a name="type-scrambling"></a>`scrambling`

```sml
datatype scrambling =
    Unscrambled
  | DigitalShift of Random.gen
  | OwenScramble of Random.gen
```

Optional randomization preserving low discrepancy for unbiased variance estimation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unscrambled"></a>`Unscrambled` |  | Pure deterministic low-discrepancy point set. |
| <a name="con-digitalshift"></a>`DigitalShift` | `Random.gen` | Cranley-Patterson / XOR digital shift seeded by [`Random.gen`](../sig/RANDOM.md#type-gen). |
| <a name="con-owenscramble"></a>`OwenScramble` | `Random.gen` | Nested uniform / Matousek linear matrix scrambling (LMS + digital shift). |

### <a name="type-state"></a>`state`

```sml
type state
```

Immutable quasi-random sequence state; every draw returns the updated state.

## Lifecycle and point generation

### <a name="val-init"></a>`init`

```sml
val init : {
  sequence : sequence,
  dim : int,
  scrambling : scrambling,
  skip : int
} -> state
```

`init {sequence, dim, scrambling, skip}` creates a `dim`\-dimensional QMC generator starting at point index `skip >= 0`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `dim < 1`, `dim` exceeds the sequence's maximum dimension, or `skip < 0`.

**Equivalents** NAG `g05yl` (`nag_rand_quasi_init`), `g05yn` (`nag_rand_quasi_init_scrambled`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-init.sequence"></a>`sequence` | `sequence` |  |
| <a name="fld-init.dim"></a>`dim` | `int` |  |
| <a name="fld-init.scrambling"></a>`scrambling` | `scrambling` |  |
| <a name="fld-init.skip"></a>`skip` | `int` |  |

### <a name="val-dim"></a>`dim`

```sml
val dim : state -> int
```

`dim s` returns the dimension of points produced by `s`.

### <a name="val-index"></a>`index`

```sml
val index : state -> int
```

`index s` returns the 0-based index of the next point to be drawn from `s`.

### <a name="val-fastforward"></a>`fastForward`

```sml
val fastForward : int * state -> state
```

`fastForward (k, s)` advances `s` by `k >= 0` points in O(dim) Gray-code / radical-inverse time.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `k < 0`.

### <a name="val-next"></a>`next`

```sml
val next : state -> RealVector.vector * state
```

`next s` produces the next point in `[0, 1)^dim` as an unboxed [`RealVector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector) and returns `(pt, s')`.

### <a name="val-take"></a>`take`

```sml
val take : int * state -> RealVector.vector vector * state
```

`take (n, s)` produces `n` consecutive points in `[0, 1)^dim` and returns `(pts, s')`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** NAG `g05ym` (`nag_rand_quasi_uniform`).

## Latin Hypercube Sampling

### <a name="val-latinhypercube"></a>`latinHypercube`

```sml
val latinHypercube : {
  dim : int,
  n : int,
  centered : bool,
  rng : Random.gen
} -> RealVector.vector vector * Random.gen
```

`latinHypercube {dim, n, centered, rng}` generates an `n`\-point stratified Latin Hypercube sample in `[0, 1)^dim`.

When `centered = true`, points sit at stratum midpoints; otherwise each stratum is jittered uniformly via `rng`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `dim < 1` or `n < 1`.

**Equivalents** SciPy `scipy.stats.qmc.LatinHypercube`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-latinhypercube.dim"></a>`dim` | `int` |  |
| <a name="fld-latinhypercube.n"></a>`n` | `int` |  |
| <a name="fld-latinhypercube.centered"></a>`centered` | `bool` |  |
| <a name="fld-latinhypercube.rng"></a>`rng` | `Random.gen` |  |

---

<sub>Generated by runedoc from lib/random/qmc\_sig.sml; do not edit.</sub>
