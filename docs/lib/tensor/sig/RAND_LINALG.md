# signature RAND_LINALG

[N-dimensional tensors, BLAS/LAPACK, einsum, and continuous optimization](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **RAND_LINALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 5 of 5 entries documented |
| Tests | not listed |
| Source | [lib/tensor/rand\_linalg\_sig.sml](../../../../lib/tensor/rand_linalg_sig.sml) |

## Synopsis

```sml
signature RAND_LINALG
structure RandLinAlg :> RAND_LINALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RandLinAlg`](../str/RandLinAlg.md) | Pure-SML Randomized Numerical Linear Algebra (`F10`, Mark 31.1): Halko-Martinsson-Tropp [`rsvd`](#val-rsvd) with QR-reorthogonalized power iterations, internal radix-2 SRDCT [`dctProjection`](#val-dctprojection) (zero `lib/fft` dependency), adaptive fixed-precision [`randQb`](#val-randqb), and stabilized SPSD [`nystrom`](#val-nystrom). | [lib/tensor/rand\_linalg.sml](../../../../lib/tensor/rand_linalg.sml) |

Randomized Numerical Linear Algebra (`F10`, NAG Mark 31.1): randomized SVD
with subspace power iterations ([`rsvd`](#val-rsvd)), Subsampled Randomized Discrete
Cosine Transform random projections ([`dctProjection`](#val-dctprojection)), adaptive fixed-
precision randomized QB ([`randQb`](#val-randqb)), and stabilized SPSD Nystrom low-rank
approximation ([`nystrom`](#val-nystrom)).

Every randomized algorithm accepts an explicit pure [`Random.gen`](../../random/sig/RANDOM.md#type-gen) and returns
the updated generator alongside the decomposition, with zero mutable handles
and zero dependency on `lib/fft`.

**Equivalents** NAG Mark 31.1 `F10` (`f10ca`, `f10da`); Halko-Martinsson-Tropp
(2011); Martinsson-Voronin (2016); Tropp-Yurtsever-Udell-Cevher (2017);
scikit-learn `randomized_svd`.

## Interface

<pre>
signature RAND_LINALG =
sig
  datatype <a href="#type-sketch_kind">sketch_kind</a> =
      <a href="#con-sketchgaussian">SketchGaussian</a>
    | <a href="#con-sketchrademacher">SketchRademacher</a>
    | <a href="#con-sketchsrdct">SketchSrdct</a>
  val <a href="#val-rsvd">rsvd</a> : {<a href="#fld-rsvd.rank">rank</a> : int, <a href="#fld-rsvd.oversample">oversample</a> : int, <a href="#fld-rsvd.poweriter">powerIter</a> : int, <a href="#fld-rsvd.sketch">sketch</a> : sketch_kind} -&gt;
             Tensor.f64 -&gt; Random.gen -&gt;
             {u : Tensor.f64, s : Tensor.f64, vt : Tensor.f64} * Random.gen
  val <a href="#val-dctprojection">dctProjection</a> : {<a href="#fld-dctprojection.targetdim">targetDim</a> : int} -&gt; Tensor.f64 -&gt; Random.gen -&gt; Tensor.f64 * Random.gen
  val <a href="#val-randqb">randQb</a> : {<a href="#fld-randqb.tol">tol</a> : real, <a href="#fld-randqb.maxrank">maxRank</a> : int, <a href="#fld-randqb.blocksize">blockSize</a> : int, <a href="#fld-randqb.poweriter">powerIter</a> : int} -&gt;
               Tensor.f64 -&gt; Random.gen -&gt;
               {q : Tensor.f64, b : Tensor.f64, rank : int, residualNorm : real} * Random.gen
  val <a href="#val-nystrom">nystrom</a> : {<a href="#fld-nystrom.rank">rank</a> : int, <a href="#fld-nystrom.oversample">oversample</a> : int} -&gt; Tensor.f64 -&gt; Random.gen -&gt;
                {u : Tensor.f64, values : Tensor.f64} * Random.gen
end
</pre>

### <a name="type-sketch_kind"></a>`sketch_kind`

```sml
datatype sketch_kind =
    SketchGaussian
  | SketchRademacher
  | SketchSrdct
```

Sketch distribution selector for [`rsvd`](#val-rsvd).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sketchgaussian"></a>`SketchGaussian` |  | Dense i.i.d. standard normal Gaussian sketch matrix. |
| <a name="con-sketchrademacher"></a>`SketchRademacher` |  | Dense i.i.d. symmetric Rademacher (`+1` / `~1`) sketch matrix. |
| <a name="con-sketchsrdct"></a>`SketchSrdct` |  | Fast `O(m n log n)` Subsampled Randomized DCT ([`dctProjection`](#val-dctprojection)) sketch. |

### <a name="val-rsvd"></a>`rsvd`

```sml
val rsvd : {rank : int, oversample : int, powerIter : int, sketch : sketch_kind} ->
           Tensor.f64 -> Random.gen ->
           {u : Tensor.f64, s : Tensor.f64, vt : Tensor.f64} * Random.gen
```

`rsvd {rank, oversample, powerIter, sketch} a gen` computes a truncated rank-`rank` randomized SVD of `a`.

Implements Halko-Martinsson-Tropp range finding with `powerIter` QR-
reorthogonalized subspace iterations followed by exact small SVD. Returns
`({u, s, vt}, gen')` with descending singular values `s` of length
`min(rank, min(m, n))`.

**Raises** [`TensorError.Error`](../sig/TENSOR_ERROR.md#exn-error) if `a` is not 2-D, contains non-finite entries,
or `rank <= 0`, `oversample < 0`, or `powerIter < 0`.

**Equivalents** NAG `f10ca` (`nag_rand_svd`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rsvd.rank"></a>`rank` | `int` |  |
| <a name="fld-rsvd.oversample"></a>`oversample` | `int` |  |
| <a name="fld-rsvd.poweriter"></a>`powerIter` | `int` |  |
| <a name="fld-rsvd.sketch"></a>`sketch` | `sketch_kind` |  |

### <a name="val-dctprojection"></a>`dctProjection`

```sml
val dctProjection : {targetDim : int} -> Tensor.f64 -> Random.gen -> Tensor.f64 * Random.gen
```

`dctProjection {targetDim} a gen` applies a fast `O(m n log n)` SRDCT random projection to rows of `a`.

Projects `[m, n]` matrix `a` to `[m, targetDim]` via random sign flips,
an internal radix-2 orthonormal Type-II DCT (zero `lib/fft` dependency),
uniform subsampling without replacement, and Johnson-Lindenstrauss norm
rescaling.

**Raises** [`TensorError.Error`](../sig/TENSOR_ERROR.md#exn-error) if `a` is not 2-D, is non-finite, or
`targetDim <= 0` or `targetDim > n`.

**Equivalents** NAG `f10da` (`nag_rand_dct_proj`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dctprojection.targetdim"></a>`targetDim` | `int` |  |

### <a name="val-randqb"></a>`randQb`

```sml
val randQb : {tol : real, maxRank : int, blockSize : int, powerIter : int} ->
             Tensor.f64 -> Random.gen ->
             {q : Tensor.f64, b : Tensor.f64, rank : int, residualNorm : real} * Random.gen
```

`randQb {tol, maxRank, blockSize, powerIter} a gen` computes an adaptive fixed-precision QB factorization of `a`.

Builds orthonormal `Q` `[m, k]` and `B = Q^T A` `[k, n]` in blocks of
`blockSize` until `||A - Q B||_F <= tol * max(1, ||A||_F)` or
`k >= min(maxRank, min(m, n))`.

**Raises** [`TensorError.Error`](../sig/TENSOR_ERROR.md#exn-error) if `a` is not 2-D, is non-finite, or parameters
are out of range (`tol < 0`, `maxRank <= 0`, `blockSize <= 0`,
`powerIter < 0`).

**Equivalents** Martinsson-Voronin (2016) Algorithm 2 (`randQB_b`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-randqb.tol"></a>`tol` | `real` |  |
| <a name="fld-randqb.maxrank"></a>`maxRank` | `int` |  |
| <a name="fld-randqb.blocksize"></a>`blockSize` | `int` |  |
| <a name="fld-randqb.poweriter"></a>`powerIter` | `int` |  |

### <a name="val-nystrom"></a>`nystrom`

```sml
val nystrom : {rank : int, oversample : int} -> Tensor.f64 -> Random.gen ->
              {u : Tensor.f64, values : Tensor.f64} * Random.gen
```

`nystrom {rank, oversample} a gen` computes a stabilized SPSD Nystrom low-rank approximation `A ~ U diag(values) U^T`.

Returns orthonormal `u` `[n, k]` and descending non-negative eigenvalues
`values` `[k]` (`k = min(rank, n)`) using Tropp et al. (2017) diagonal
shift stabilization.

**Raises** [`TensorError.Error`](../sig/TENSOR_ERROR.md#exn-error) if `a` is not 2-D square, is non-finite, or
`rank <= 0` or `oversample < 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nystrom.rank"></a>`rank` | `int` |  |
| <a name="fld-nystrom.oversample"></a>`oversample` | `int` |  |

---

<sub>Generated by runedoc from lib/tensor/rand\_linalg\_sig.sml; do not edit.</sub>
