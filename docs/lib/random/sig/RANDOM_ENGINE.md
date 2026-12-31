# signature RANDOM_ENGINE

[Random numbers](../README.md) &rsaquo; Mathematics &rsaquo; **RANDOM_ENGINE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/random/random\_engine\_sig.sml](../../../../lib/random/random_engine_sig.sml) |

## Synopsis

```sml
signature RANDOM_ENGINE
structure RandomEngine :> RANDOM_ENGINE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RandomEngine`](../str/RandomEngine.md) |  | [lib/random/random\_engine.sml](../../../../lib/random/random_engine.sml) |

Pure immutable multi-engine pseudo-random number generators with skip-ahead
and leapfrog independent substream support.

Extends `lib/random` beyond SplitMix64 to cover all NAG `G05` base
generators plus modern high-quality statistical engines (`PCG64`,
`Xoshiro256++`) with strictly zero global mutable state.

**Equivalents** NAG Mark 31.1 `G05` (`g05kf`, `g05kg`, `g05kh`, `g05kj`,
`g05sa`, `g05sb`); NumPy `numpy.random.BitGenerator` (`PCG64`, `MT19937`,
`Philox`); L'Ecuyer `RngStreams` (`MRG32k3a`).

## Contents

[Generator families and immutable state](#generator-families-and-immutable-state) &middot;
[Initialization and substream partitioning](#initialization-and-substream-partitioning) &middot;
[Uniform scalar and vector draws](#uniform-scalar-and-vector-draws) &middot;
[Serialization and \`Random.gen\` bridge](#serialization-and-randomgen-bridge)

## Interface

<pre>
signature RANDOM_ENGINE =
sig
  datatype <a href="#type-engine">engine</a> =
      <a href="#con-splitmix64">SplitMix64</a>
    | <a href="#con-mt19937_64">Mt19937_64</a>
    | <a href="#con-mrg32k3a">Mrg32k3a</a>
    | <a href="#con-wichmannhill">WichmannHill</a> of int
    | <a href="#con-nagbasic">NagBasic</a>
    | <a href="#con-pcg64">Pcg64</a>
    | <a href="#con-xoshiro256pp">Xoshiro256pp</a>
  type <a href="#type-state">state</a>
  val <a href="#val-init">init</a> : engine * Word64.word -&gt; state
  val <a href="#val-initarray">initArray</a> : engine * Word64.word vector -&gt; state
  val <a href="#val-engineof">engineOf</a> : state -&gt; engine
  val <a href="#val-skipahead">skipAhead</a> : IntInf.int * state -&gt; state
  val <a href="#val-leapfrog">leapfrog</a> : {<a href="#fld-leapfrog.streams">streams</a> : int, <a href="#fld-leapfrog.index">index</a> : int} -&gt; state -&gt; state
  val <a href="#val-split">split</a> : state -&gt; state * state
  val <a href="#val-word64">word64</a> : state -&gt; Word64.word * state
  val <a href="#val-real">real</a> : state -&gt; real * state
  val <a href="#val-realopen">realOpen</a> : state -&gt; real * state
  val <a href="#val-int">int</a> : int * int -&gt; state -&gt; int * state
  val <a href="#val-fillreal">fillReal</a> : int * state -&gt; RealVector.vector * state
  val <a href="#val-fillrealopen">fillRealOpen</a> : int * state -&gt; RealVector.vector * state
  val <a href="#val-tostring">toString</a> : state -&gt; string
  val <a href="#val-fromstring">fromString</a> : string -&gt; state option
  val <a href="#val-torandomgen">toRandomGen</a> : state -&gt; Random.gen * state
end
</pre>

## Generator families and immutable state

### <a name="type-engine"></a>`engine`

```sml
datatype engine =
    SplitMix64
  | Mt19937_64
  | Mrg32k3a
  | WichmannHill of int
  | NagBasic
  | Pcg64
  | Xoshiro256pp
```

Supported deterministic base pseudo-random number generator families.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-splitmix64"></a>`SplitMix64` |  | Vigna SplitMix64 splittable 64-bit generator ([`Random.gen`](../sig/RANDOM.md#type-gen)). |
| <a name="con-mt19937_64"></a>`Mt19937_64` |  | Matsumoto-Nishimura 64-bit Mersenne Twister (`2^19937 - 1`). |
| <a name="con-mrg32k3a"></a>`Mrg32k3a` |  | L'Ecuyer combined multiple recursive generator (`2^191`, NAG `G05` ID 3). |
| <a name="con-wichmannhill"></a>`WichmannHill` | `int` | Wichmann-Hill II independent generator family (sub-ID `1..273`, NAG `G05` ID 2). |
| <a name="con-nagbasic"></a>`NagBasic` |  | Classical NAG 59-bit multiplicative congruential generator (`G05` ID 1). |
| <a name="con-pcg64"></a>`Pcg64` |  | O'Neill PCG64-DXSM 128-bit state generator (NumPy default). |
| <a name="con-xoshiro256pp"></a>`Xoshiro256pp` |  | Blackman-Vigna `xoshiro256++` 256-bit state generator. |

### <a name="type-state"></a>`state`

```sml
type state
```

Immutable generator state value; every draw returns the updated state.

## Initialization and substream partitioning

### <a name="val-init"></a>`init`

```sml
val init : engine * Word64.word -> state
```

`init (eng, seed)` initializes engine `eng` from 64-bit integer `seed`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `eng` is `WichmannHill k` with `k < 1` or `k > 273`.

**Equivalents** NAG `g05kf` (`nag_rand_init_repeat`).

### <a name="val-initarray"></a>`initArray`

```sml
val initArray : engine * Word64.word vector -> state
```

`initArray (eng, seeds)` initializes engine `eng` from an arbitrary non-empty seed array.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `seeds` is empty or `eng` has an out-of-range sub-ID.

### <a name="val-engineof"></a>`engineOf`

```sml
val engineOf : state -> engine
```

`engineOf s` returns the generator family of `s`.

### <a name="val-skipahead"></a>`skipAhead`

```sml
val skipAhead : IntInf.int * state -> state
```

`skipAhead (steps, s)` advances `s` deterministically by `steps >= 0` raw draws in O(log steps) or polynomial matrix time.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `steps < 0`.

**Equivalents** NAG `g05kj` (`nag_rand_skip_ahead`).

### <a name="val-leapfrog"></a>`leapfrog`

```sml
val leapfrog : {streams : int, index : int} -> state -> state
```

`leapfrog {streams, index} s` configures `s` to take every `streams`\-th output starting at `0 <= index < streams`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `streams <= 0`, `index < 0`, or `index >= streams`.

**Equivalents** NAG `g05kh` (`nag_rand_leap_frog`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-leapfrog.streams"></a>`streams` | `int` |  |
| <a name="fld-leapfrog.index"></a>`index` | `int` |  |

### <a name="val-split"></a>`split`

```sml
val split : state -> state * state
```

`split s` derives two independent generator states from `s`.

## Uniform scalar and vector draws

### <a name="val-word64"></a>`word64`

```sml
val word64 : state -> Word64.word * state
```

`word64 s` draws a uniform 64-bit unsigned word and returns `(w, s')`.

### <a name="val-real"></a>`real`

```sml
val real : state -> real * state
```

`real s` draws a uniform double in `[0, 1)` (53-bit dyadic) and returns `(x, s')`.

**Equivalents** NAG `g05sa` (`nag_rand_basic`).

### <a name="val-realopen"></a>`realOpen`

```sml
val realOpen : state -> real * state
```

`realOpen s` draws a uniform double strictly inside `(0, 1)` (safe for [`Math.ln`](../../basis/sig/MATH.md#val-ln) and inverse CDFs).

### <a name="val-int"></a>`int`

```sml
val int : int * int -> state -> int * state
```

`int (lo, hi) s` draws a uniform integer in `[lo, hi]` via Lemire rejection.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `hi < lo`.

### <a name="val-fillreal"></a>`fillReal`

```sml
val fillReal : int * state -> RealVector.vector * state
```

`fillReal (n, s)` draws `n` uniform `[0, 1)` doubles into an unboxed [`RealVector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector).

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-fillrealopen"></a>`fillRealOpen`

```sml
val fillRealOpen : int * state -> RealVector.vector * state
```

`fillRealOpen (n, s)` draws `n` uniform `(0, 1)` doubles into an unboxed [`RealVector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector).

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

## Serialization and \`Random.gen\` bridge

### <a name="val-tostring"></a>`toString`

```sml
val toString : state -> string
```

`toString s` encodes the full generator family and internal state as a portable ASCII token.

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : string -> state option
```

`fromString tok` restores a generator state from [`toString`](#val-tostring) output, or returns `NONE` if malformed.

### <a name="val-torandomgen"></a>`toRandomGen`

```sml
val toRandomGen : state -> Random.gen * state
```

`toRandomGen s` derives a [`Random.gen`](../sig/RANDOM.md#type-gen) seeded from `s` alongside the advanced state `s'`.

---

<sub>Generated by runedoc from lib/random/random\_engine\_sig.sml; do not edit.</sub>
