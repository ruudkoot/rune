# signature GRAD_CHECK

[Automatic Differentiation](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **GRAD_CHECK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/autograd/grad\_check\_sig.sml](../../../../lib/autograd/grad_check_sig.sml) |

## Synopsis

```sml
signature GRAD_CHECK
structure GradCheck :> GRAD_CHECK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GradCheck`](../str/GradCheck.md) | Central finite-difference gradient and Hessian verification utilities for `'a Autograd.var` functions across `F64`, `F32`, `F16`, `BF16`, `C128`, and `C64`. | [lib/autograd/grad\_check.sml](../../../../lib/autograd/grad_check.sml) |

Central finite-difference gradient and Hessian verification utilities for
`'a Autograd.var` functions across `F64`, `F32`, `F16`, `BF16`, `C128`, and `C64`.

**Equivalents** PyTorch `torch.autograd.gradcheck` / `gradgradcheck`,
JAX `jax.test_util.check_grads`.

## Interface

<pre>
signature GRAD_CHECK =
sig
  type <a href="#type-opts">opts</a> = {
    <a href="#fld-opts.eps">eps</a> : real,
    <a href="#fld-opts.rtol">rtol</a> : real,
    <a href="#fld-opts.atol">atol</a> : real,
    <a href="#fld-opts.nondettol">nondetTol</a> : real
  }
  val <a href="#val-defaultopts">defaultOpts</a> : opts
  val <a href="#val-defaultsecondorderopts">defaultSecondOrderOpts</a> : opts
  val <a href="#val-check">check</a> :
    opts -&gt; ('a Autograd.var list -&gt; 'a Autograd.var) -&gt; 'a Tensor.t list
    -&gt; {<a href="#fld-check.ok">ok</a> : bool, <a href="#fld-check.maxabserr">maxAbsErr</a> : real, <a href="#fld-check.maxrelerr">maxRelErr</a> : real,
        <a href="#fld-check.analytic">analytic</a> : 'a Tensor.t list, <a href="#fld-check.numeric">numeric</a> : 'a Tensor.t list}
  val <a href="#val-checkexn">checkExn</a> : opts -&gt; ('a Autograd.var list -&gt; 'a Autograd.var) -&gt; 'a Tensor.t list -&gt; unit
  val <a href="#val-checksecondorder">checkSecondOrder</a> :
    opts -&gt; (Autograd.f64 -&gt; Autograd.f64) -&gt; Tensor.f64
    -&gt; {<a href="#fld-checksecondorder.ok">ok</a> : bool, <a href="#fld-checksecondorder.maxabserr">maxAbsErr</a> : real, <a href="#fld-checksecondorder.maxrelerr">maxRelErr</a> : real}
  val <a href="#val-checkrealloss">checkRealLoss</a> :
    opts -&gt; ('a Autograd.var list -&gt; 'b Autograd.var) -&gt; 'a Tensor.t list
    -&gt; {<a href="#fld-checkrealloss.ok">ok</a> : bool, <a href="#fld-checkrealloss.maxabserr">maxAbsErr</a> : real, <a href="#fld-checkrealloss.maxrelerr">maxRelErr</a> : real,
        <a href="#fld-checkrealloss.analytic">analytic</a> : 'a Tensor.t list, <a href="#fld-checkrealloss.numeric">numeric</a> : 'a Tensor.t list}
  val <a href="#val-checkreallossexn">checkRealLossExn</a> : opts -&gt; ('a Autograd.var list -&gt; 'b Autograd.var) -&gt; 'a Tensor.t list -&gt; unit
  val <a href="#val-checkreallosssecondorder">checkRealLossSecondOrder</a> :
    opts -&gt; ('a Autograd.var -&gt; 'b Autograd.var) -&gt; 'a Tensor.t
    -&gt; {<a href="#fld-checkreallosssecondorder.ok">ok</a> : bool, <a href="#fld-checkreallosssecondorder.maxabserr">maxAbsErr</a> : real, <a href="#fld-checkreallosssecondorder.maxrelerr">maxRelErr</a> : real}
end
</pre>

### <a name="type-opts"></a>`opts`

```sml
type opts = {
  eps : real,
  rtol : real,
  atol : real,
  nondetTol : real
}
```

Finite-difference perturbation step and comparison tolerances.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-opts.eps"></a>`eps` | `real` | Central-difference step size `h`. |
| <a name="fld-opts.rtol"></a>`rtol` | `real` | Relative error tolerance. |
| <a name="fld-opts.atol"></a>`atol` | `real` | Absolute error tolerance. |
| <a name="fld-opts.nondettol"></a>`nondetTol` | `real` | Tolerance for checking deterministic function evaluation. |

### <a name="val-defaultopts"></a>`defaultOpts`

```sml
val defaultOpts : opts
```

Default first-order verification options (`eps = 1e-6`, `rtol = 1e-4`, `atol = 1e-5`).

### <a name="val-defaultsecondorderopts"></a>`defaultSecondOrderOpts`

```sml
val defaultSecondOrderOpts : opts
```

Default second-order verification options (`eps = 1e-4`, `rtol = 1e-3`, `atol = 1e-4`).

### <a name="val-check"></a>`check`

```sml
val check :
  opts -> ('a Autograd.var list -> 'a Autograd.var) -> 'a Tensor.t list
  -> {ok : bool, maxAbsErr : real, maxRelErr : real,
      analytic : 'a Tensor.t list, numeric : 'a Tensor.t list}
```

`check opts f xs` verifies analytic [`Autograd.valueAndGradList`](../sig/AUTOGRAD.md#val-valueandgradlist) against central finite differences.

**Raises** [`AutogradError`](../str/AutogradError.md) on unsupported dtypes, dtype mismatches, or non-scalar outputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-check.ok"></a>`ok` | `bool` |  |
| <a name="fld-check.maxabserr"></a>`maxAbsErr` | `real` |  |
| <a name="fld-check.maxrelerr"></a>`maxRelErr` | `real` |  |
| <a name="fld-check.analytic"></a>`analytic` | `'a Tensor.t list` |  |
| <a name="fld-check.numeric"></a>`numeric` | `'a Tensor.t list` |  |

### <a name="val-checkexn"></a>`checkExn`

```sml
val checkExn : opts -> ('a Autograd.var list -> 'a Autograd.var) -> 'a Tensor.t list -> unit
```

`checkExn opts f xs` runs `check opts f xs` and raises [`AutogradError`](../str/AutogradError.md) on failure.

**Raises** [`AutogradError`](../str/AutogradError.md) with `GradCheckFailed` if tolerances are exceeded.

### <a name="val-checksecondorder"></a>`checkSecondOrder`

```sml
val checkSecondOrder :
  opts -> (Autograd.f64 -> Autograd.f64) -> Tensor.f64
  -> {ok : bool, maxAbsErr : real, maxRelErr : real}
```

`checkSecondOrder opts f x` verifies [`Autograd.hessian`](../sig/AUTOGRAD.md#val-hessian) and [`Autograd.hvp`](../sig/AUTOGRAD.md#val-hvp) against 2nd-order finite differences.

**Raises** [`AutogradError`](../str/AutogradError.md) on non-scalar outputs or invalid inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checksecondorder.ok"></a>`ok` | `bool` |  |
| <a name="fld-checksecondorder.maxabserr"></a>`maxAbsErr` | `real` |  |
| <a name="fld-checksecondorder.maxrelerr"></a>`maxRelErr` | `real` |  |

### <a name="val-checkrealloss"></a>`checkRealLoss`

```sml
val checkRealLoss :
  opts -> ('a Autograd.var list -> 'b Autograd.var) -> 'a Tensor.t list
  -> {ok : bool, maxAbsErr : real, maxRelErr : real,
      analytic : 'a Tensor.t list, numeric : 'a Tensor.t list}
```

`checkRealLoss opts f xs` verifies conjugate-Wirtinger [`Autograd.valueAndGradList`](../sig/AUTOGRAD.md#val-valueandgradlist) against finite differences.

Supports real float and complex (`C128`, `C64`) inputs with real scalar loss outputs, perturbing real and imaginary parts independently.

**Raises** [`AutogradError`](../str/AutogradError.md) on unsupported dtypes, dtype mismatches, non-scalar outputs, or non-real loss dtypes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkrealloss.ok"></a>`ok` | `bool` |  |
| <a name="fld-checkrealloss.maxabserr"></a>`maxAbsErr` | `real` |  |
| <a name="fld-checkrealloss.maxrelerr"></a>`maxRelErr` | `real` |  |
| <a name="fld-checkrealloss.analytic"></a>`analytic` | `'a Tensor.t list` |  |
| <a name="fld-checkrealloss.numeric"></a>`numeric` | `'a Tensor.t list` |  |

### <a name="val-checkreallossexn"></a>`checkRealLossExn`

```sml
val checkRealLossExn : opts -> ('a Autograd.var list -> 'b Autograd.var) -> 'a Tensor.t list -> unit
```

`checkRealLossExn opts f xs` runs `checkRealLoss opts f xs` and raises [`AutogradError`](../str/AutogradError.md) on failure.

**Raises** [`AutogradError`](../str/AutogradError.md) with `GradCheckFailed` if tolerances are exceeded.

### <a name="val-checkreallosssecondorder"></a>`checkRealLossSecondOrder`

```sml
val checkRealLossSecondOrder :
  opts -> ('a Autograd.var -> 'b Autograd.var) -> 'a Tensor.t
  -> {ok : bool, maxAbsErr : real, maxRelErr : real}
```

`checkRealLossSecondOrder opts f x` verifies 2nd-order [`Autograd.hvp`](../sig/AUTOGRAD.md#val-hvp) and [`Autograd.hessian`](../sig/AUTOGRAD.md#val-hessian) against finite differences.

Supports `F64`, `C128`, and `C64` inputs with real scalar loss outputs.

**Raises** [`AutogradError`](../str/AutogradError.md) on unsupported dtypes, non-scalar outputs, or non-real loss dtypes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkreallosssecondorder.ok"></a>`ok` | `bool` |  |
| <a name="fld-checkreallosssecondorder.maxabserr"></a>`maxAbsErr` | `real` |  |
| <a name="fld-checkreallosssecondorder.maxrelerr"></a>`maxRelErr` | `real` |  |

---

<sub>Generated by runedoc from lib/autograd/grad\_check\_sig.sml; do not edit.</sub>
