# signature NAG_F10

[NAG Compatibility: Dense Linear Algebra &amp; Randomized NLA](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_F10**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/linalg/nag\_f10\_sig.sml](../../../../../lib/compat/nag/linalg/nag_f10_sig.sml) |

## Synopsis

```sml
signature NAG_F10
structure NagF10 :> NAG_F10
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagF10`](../str/NagF10.md) | NAG Mark 31.1 Chapter F10 compatibility facade. | [lib/compat/nag/linalg/nag\_f10.sml](../../../../../lib/compat/nag/linalg/nag_f10.sml) |

NAG Mark 31.1 Chapter `F10` Randomized Numerical Linear Algebra facade.

**Equivalents** NAG Mark 31.1 `F10` ([`f10ca`](#val-f10ca), [`f10da`](#val-f10da)); [`RandLinAlg`](../../../tensor/str/RandLinAlg.md).

## Interface

<pre>
signature NAG_F10 =
sig
  type <a href="#type-sketch_kind">sketch_kind</a> = RandLinAlg.sketch_kind
  val <a href="#val-f10ca">f10ca</a> : {<a href="#fld-f10ca.rank">rank</a> : int, <a href="#fld-f10ca.oversample">oversample</a> : int, <a href="#fld-f10ca.poweriter">powerIter</a> : int, <a href="#fld-f10ca.sketch">sketch</a> : sketch_kind} -&gt;
              Tensor.f64 -&gt; Random.gen -&gt;
              {u : Tensor.f64, s : Tensor.f64, vt : Tensor.f64} * Random.gen
  val <a href="#val-nag_rand_svd">nag_rand_svd</a> : {<a href="#fld-nag_rand_svd.rank">rank</a> : int, <a href="#fld-nag_rand_svd.oversample">oversample</a> : int, <a href="#fld-nag_rand_svd.poweriter">powerIter</a> : int, <a href="#fld-nag_rand_svd.sketch">sketch</a> : sketch_kind} -&gt;
                     Tensor.f64 -&gt; Random.gen -&gt;
                     {u : Tensor.f64, s : Tensor.f64, vt : Tensor.f64} * Random.gen
  val <a href="#val-f10da">f10da</a> : {<a href="#fld-f10da.targetdim">targetDim</a> : int} -&gt; Tensor.f64 -&gt; Random.gen -&gt; Tensor.f64 * Random.gen
  val <a href="#val-nag_rand_dct_proj">nag_rand_dct_proj</a> : {<a href="#fld-nag_rand_dct_proj.targetdim">targetDim</a> : int} -&gt; Tensor.f64 -&gt; Random.gen -&gt; Tensor.f64 * Random.gen
  val <a href="#val-f10cb">f10cb</a> : {<a href="#fld-f10cb.tol">tol</a> : real, <a href="#fld-f10cb.maxrank">maxRank</a> : int, <a href="#fld-f10cb.blocksize">blockSize</a> : int, <a href="#fld-f10cb.poweriter">powerIter</a> : int} -&gt;
              Tensor.f64 -&gt; Random.gen -&gt;
              {q : Tensor.f64, b : Tensor.f64, rank : int, residualNorm : real} * Random.gen
  val <a href="#val-nag_rand_qb">nag_rand_qb</a> : {<a href="#fld-nag_rand_qb.tol">tol</a> : real, <a href="#fld-nag_rand_qb.maxrank">maxRank</a> : int, <a href="#fld-nag_rand_qb.blocksize">blockSize</a> : int, <a href="#fld-nag_rand_qb.poweriter">powerIter</a> : int} -&gt;
                    Tensor.f64 -&gt; Random.gen -&gt;
                    {q : Tensor.f64, b : Tensor.f64, rank : int, residualNorm : real} * Random.gen
  val <a href="#val-f10cc">f10cc</a> : {<a href="#fld-f10cc.rank">rank</a> : int, <a href="#fld-f10cc.oversample">oversample</a> : int} -&gt; Tensor.f64 -&gt; Random.gen -&gt;
              {u : Tensor.f64, values : Tensor.f64} * Random.gen
  val <a href="#val-nag_rand_nystrom">nag_rand_nystrom</a> : {<a href="#fld-nag_rand_nystrom.rank">rank</a> : int, <a href="#fld-nag_rand_nystrom.oversample">oversample</a> : int} -&gt; Tensor.f64 -&gt; Random.gen -&gt;
                         {u : Tensor.f64, values : Tensor.f64} * Random.gen
end
</pre>

### <a name="type-sketch_kind"></a>`sketch_kind`

```sml
type sketch_kind = RandLinAlg.sketch_kind
```

Sketch distribution selector ([`RandLinAlg.sketch_kind`](../../../tensor/sig/RAND_LINALG.md#type-sketch_kind)).

### <a name="val-f10ca"></a>`f10ca`

```sml
val f10ca : {rank : int, oversample : int, powerIter : int, sketch : sketch_kind} ->
            Tensor.f64 -> Random.gen ->
            {u : Tensor.f64, s : Tensor.f64, vt : Tensor.f64} * Random.gen
```

`f10ca opts a gen` computes a deterministic truncated randomized SVD of `a`.

**Equivalents** NAG [`f10ca`](#val-f10ca) ([`nag_rand_svd`](#val-nag_rand_svd)); [`RandLinAlg.rsvd`](../../../tensor/sig/RAND_LINALG.md#val-rsvd).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f10ca.rank"></a>`rank` | `int` |  |
| <a name="fld-f10ca.oversample"></a>`oversample` | `int` |  |
| <a name="fld-f10ca.poweriter"></a>`powerIter` | `int` |  |
| <a name="fld-f10ca.sketch"></a>`sketch` | `sketch_kind` |  |

### <a name="val-nag_rand_svd"></a>`nag_rand_svd`

```sml
val nag_rand_svd : {rank : int, oversample : int, powerIter : int, sketch : sketch_kind} ->
                   Tensor.f64 -> Random.gen ->
                   {u : Tensor.f64, s : Tensor.f64, vt : Tensor.f64} * Random.gen
```

`nag_rand_svd opts a gen` computes truncated randomized SVD ([`f10ca`](#val-f10ca)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_svd.rank"></a>`rank` | `int` |  |
| <a name="fld-nag_rand_svd.oversample"></a>`oversample` | `int` |  |
| <a name="fld-nag_rand_svd.poweriter"></a>`powerIter` | `int` |  |
| <a name="fld-nag_rand_svd.sketch"></a>`sketch` | `sketch_kind` |  |

### <a name="val-f10da"></a>`f10da`

```sml
val f10da : {targetDim : int} -> Tensor.f64 -> Random.gen -> Tensor.f64 * Random.gen
```

`f10da {targetDim} a gen` computes fast `O(m n log n)` SRDCT random projection of `a`.

**Equivalents** NAG [`f10da`](#val-f10da) ([`nag_rand_dct_proj`](#val-nag_rand_dct_proj)); [`RandLinAlg.dctProjection`](../../../tensor/sig/RAND_LINALG.md#val-dctprojection).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f10da.targetdim"></a>`targetDim` | `int` |  |

### <a name="val-nag_rand_dct_proj"></a>`nag_rand_dct_proj`

```sml
val nag_rand_dct_proj : {targetDim : int} -> Tensor.f64 -> Random.gen -> Tensor.f64 * Random.gen
```

`nag_rand_dct_proj {targetDim} a gen` computes SRDCT random projection ([`f10da`](#val-f10da)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_dct_proj.targetdim"></a>`targetDim` | `int` |  |

### <a name="val-f10cb"></a>`f10cb`

```sml
val f10cb : {tol : real, maxRank : int, blockSize : int, powerIter : int} ->
            Tensor.f64 -> Random.gen ->
            {q : Tensor.f64, b : Tensor.f64, rank : int, residualNorm : real} * Random.gen
```

`f10cb opts a gen` computes adaptive fixed-precision randomized QB factorization of `a`.

**Equivalents** [`RandLinAlg.randQb`](../../../tensor/sig/RAND_LINALG.md#val-randqb).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f10cb.tol"></a>`tol` | `real` |  |
| <a name="fld-f10cb.maxrank"></a>`maxRank` | `int` |  |
| <a name="fld-f10cb.blocksize"></a>`blockSize` | `int` |  |
| <a name="fld-f10cb.poweriter"></a>`powerIter` | `int` |  |

### <a name="val-nag_rand_qb"></a>`nag_rand_qb`

```sml
val nag_rand_qb : {tol : real, maxRank : int, blockSize : int, powerIter : int} ->
                  Tensor.f64 -> Random.gen ->
                  {q : Tensor.f64, b : Tensor.f64, rank : int, residualNorm : real} * Random.gen
```

`nag_rand_qb opts a gen` computes adaptive randomized QB factorization ([`f10cb`](#val-f10cb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_qb.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_rand_qb.maxrank"></a>`maxRank` | `int` |  |
| <a name="fld-nag_rand_qb.blocksize"></a>`blockSize` | `int` |  |
| <a name="fld-nag_rand_qb.poweriter"></a>`powerIter` | `int` |  |

### <a name="val-f10cc"></a>`f10cc`

```sml
val f10cc : {rank : int, oversample : int} -> Tensor.f64 -> Random.gen ->
            {u : Tensor.f64, values : Tensor.f64} * Random.gen
```

`f10cc opts a gen` computes stabilized SPSD Nystrom low-rank approximation of `a`.

**Equivalents** [`RandLinAlg.nystrom`](../../../tensor/sig/RAND_LINALG.md#val-nystrom).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f10cc.rank"></a>`rank` | `int` |  |
| <a name="fld-f10cc.oversample"></a>`oversample` | `int` |  |

### <a name="val-nag_rand_nystrom"></a>`nag_rand_nystrom`

```sml
val nag_rand_nystrom : {rank : int, oversample : int} -> Tensor.f64 -> Random.gen ->
                       {u : Tensor.f64, values : Tensor.f64} * Random.gen
```

`nag_rand_nystrom opts a gen` computes stabilized SPSD Nystrom approximation ([`f10cc`](#val-f10cc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_nystrom.rank"></a>`rank` | `int` |  |
| <a name="fld-nag_rand_nystrom.oversample"></a>`oversample` | `int` |  |

---

<sub>Generated by runedoc from lib/compat/nag/linalg/nag\_f10\_sig.sml; do not edit.</sub>
