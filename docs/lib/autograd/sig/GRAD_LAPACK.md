# signature GRAD_LAPACK

[Automatic Differentiation](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **GRAD_LAPACK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/autograd/grad\_lapack\_sig.sml](../../../../lib/autograd/grad_lapack_sig.sml) |

## Synopsis

```sml
signature GRAD_LAPACK
structure GradLapack :> GRAD_LAPACK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GradLapack`](../str/GradLapack.md) | Differentiable dense linear algebra primitives over `Lapack` with exact first- and higher-order reverse-mode adjoints and degeneracy broadening. | [lib/autograd/grad\_lapack.sml](../../../../lib/autograd/grad_lapack.sml) |

Differentiable dense linear algebra primitives over [`Lapack`](../../tensor/str/Lapack.md) with exact
first- and higher-order reverse-mode adjoints and degeneracy broadening.

**Equivalents** PyTorch `torch.linalg`, JAX `jax.numpy.linalg`,
Giles (2008), Murray (2016), Townsend (2016).

## Interface

<pre>
signature GRAD_LAPACK =
sig
  val <a href="#val-solve">solve</a> : 'a Autograd.var * 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-inv">inv</a> : 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-slogdet">slogdet</a> : 'a Autograd.var -&gt; {<a href="#fld-slogdet.sign">sign</a> : 'a Tensor.t, <a href="#fld-slogdet.logabsdet">logabsdet</a> : 'a Autograd.var}
  val <a href="#val-det">det</a> : 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-cholesky">cholesky</a> : {<a href="#fld-cholesky.uplo">uplo</a> : Lapack.uplo} -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-solvetriangular">solveTriangular</a> :
    {<a href="#fld-solvetriangular.uplo">uplo</a> : Lapack.uplo, <a href="#fld-solvetriangular.trans">trans</a> : Blas.trans, <a href="#fld-solvetriangular.unitdiag">unitDiag</a> : bool}
    -&gt; 'a Autograd.var * 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-eigh">eigh</a> : {<a href="#fld-eigh.broadening">broadening</a> : real option} -&gt; 'a Autograd.var -&gt; 'a Autograd.var * 'a Autograd.var
  val <a href="#val-svd">svd</a> :
    {<a href="#fld-svd.mode">mode</a> : Lapack.svd_mode, <a href="#fld-svd.broadening">broadening</a> : real option}
    -&gt; 'a Autograd.var -&gt; 'a Autograd.var * 'a Autograd.var * 'a Autograd.var
end
</pre>

### <a name="val-solve"></a>`solve`

```sml
val solve : 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var
```

`solve (a, b)` solves linear system `A @ X = B` with exact LU adjoints.

**Raises** [`AutogradError`](../str/AutogradError.md) on unsupported dtypes, incompatible shapes, or singular matrices.

### <a name="val-inv"></a>`inv`

```sml
val inv : 'a Autograd.var -> 'a Autograd.var
```

`inv a` computes the matrix inverse `A^-1` with exact adjoint `-Y^T dY Y^T`.

**Raises** [`AutogradError`](../str/AutogradError.md) on unsupported dtypes, non-square shapes, or singular matrices.

### <a name="val-slogdet"></a>`slogdet`

```sml
val slogdet : 'a Autograd.var -> {sign : 'a Tensor.t, logabsdet : 'a Autograd.var}
```

`slogdet a` returns `{sign, logabsdet}` of `det A` with differentiable `logabsdet`.

**Raises** [`AutogradError`](../str/AutogradError.md) on unsupported dtypes or non-square matrices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slogdet.sign"></a>`sign` | `'a Tensor.t` |  |
| <a name="fld-slogdet.logabsdet"></a>`logabsdet` | `'a Autograd.var` |  |

### <a name="val-det"></a>`det`

```sml
val det : 'a Autograd.var -> 'a Autograd.var
```

`det a` computes the determinant of square or batched matrices `a`, including singular cofactors.

**Raises** [`AutogradError`](../str/AutogradError.md) on unsupported dtypes or non-square matrices.

### <a name="val-cholesky"></a>`cholesky`

```sml
val cholesky : {uplo : Lapack.uplo} -> 'a Autograd.var -> 'a Autograd.var
```

`cholesky {uplo} a` computes the Cholesky factor (`L` with `A = L @ L^T` for [`Lapack.Lower`](../../tensor/sig/LAPACK.md#con-lower), or `U` with `A = U^T @ U` for [`Lapack.Upper`](../../tensor/sig/LAPACK.md#con-upper)) with Murray's adjoint.

**Raises** [`AutogradError`](../str/AutogradError.md) on unsupported dtypes, non-square shapes, or non-SPD matrices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cholesky.uplo"></a>`uplo` | `Lapack.uplo` |  |

### <a name="val-solvetriangular"></a>`solveTriangular`

```sml
val solveTriangular :
  {uplo : Lapack.uplo, trans : Blas.trans, unitDiag : bool}
  -> 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var
```

`solveTriangular opts (a, b)` solves `op(A) @ X = B` with triangular gradient masking.

**Raises** [`AutogradError`](../str/AutogradError.md) on unsupported dtypes, shape mismatches, or zero diagonals.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvetriangular.uplo"></a>`uplo` | `Lapack.uplo` |  |
| <a name="fld-solvetriangular.trans"></a>`trans` | `Blas.trans` |  |
| <a name="fld-solvetriangular.unitdiag"></a>`unitDiag` | `bool` |  |

### <a name="val-eigh"></a>`eigh`

```sml
val eigh : {broadening : real option} -> 'a Autograd.var -> 'a Autograd.var * 'a Autograd.var
```

`eigh {broadening} a` returns `(values, vectors)` of symmetric `a` with optional Lorentzian guard.

**Raises** [`AutogradError`](../str/AutogradError.md) on unsupported dtypes or non-square matrices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigh.broadening"></a>`broadening` | `real option` |  |

### <a name="val-svd"></a>`svd`

```sml
val svd :
  {mode : Lapack.svd_mode, broadening : real option}
  -> 'a Autograd.var -> 'a Autograd.var * 'a Autograd.var * 'a Autograd.var
```

`svd {mode, broadening} a` returns `(u, s, vh)` with rectangular and degeneracy terms.

**Raises** [`AutogradError`](../str/AutogradError.md) on unsupported dtypes or rank below 2.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svd.mode"></a>`mode` | `Lapack.svd_mode` |  |
| <a name="fld-svd.broadening"></a>`broadening` | `real option` |  |

---

<sub>Generated by runedoc from lib/autograd/grad\_lapack\_sig.sml; do not edit.</sub>
