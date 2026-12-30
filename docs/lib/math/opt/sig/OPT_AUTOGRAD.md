# signature OPT_AUTOGRAD

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_AUTOGRAD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/opt\_autograd\_sig.sml](../../../../../lib/math/opt/opt_autograd_sig.sml) |

## Synopsis

```sml
signature OPT_AUTOGRAD
structure OptAutograd :> OPT_AUTOGRAD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptAutograd`](../str/OptAutograd.md) | Automatic differentiation hooks bridging `Autograd` and `Dual` to optimization models, Curtis-Powell-Reid graph-colored sparse Jacobians and Hessians, and NAG `e04ya` derivative checking. | [lib/math/opt/opt\_autograd.sml](../../../../../lib/math/opt/opt_autograd.sml) |

Automatic differentiation hooks bridging [`Autograd`](../../../autograd/str/Autograd.md) and [`Dual`](../../../autograd/str/Dual.md) to
optimization models, Curtis-Powell-Reid graph-colored sparse Jacobians and
Hessians, and NAG `e04ya` derivative checking via central finite differences
and complex-step differentiation.

**Equivalents** NAG Mark 31.1 `E04` (`e04ya` derivative checker);
SciPy `scipy.optimize.check_grad`; Curtis-Powell-Reid (1974) sparse
Jacobian coloring; [`Autograd`](../../../autograd/str/Autograd.md) / [`Dual`](../../../autograd/str/Dual.md).

## Contents

[Reverse-Mode &amp; Forward-Mode Differentiation](#reverse-mode--forward-mode-differentiation) &middot;
[Curtis-Powell-Reid Graph Coloring &amp; Sparse Derivatives](#curtis-powell-reid-graph-coloring--sparse-derivatives) &middot;
[NAG \`e04ya\` Derivative Checkers](#nag-e04ya-derivative-checkers)

## Interface

<pre>
signature OPT_AUTOGRAD =
sig
  datatype <a href="#type-diff_method">diff_method</a> =
      <a href="#con-centralfd">CentralFd</a>
    | <a href="#con-complexstep">ComplexStep</a>
  type <a href="#type-check_options">check_options</a> = {
    <a href="#fld-check_options.step">step</a> : real option,
    <a href="#fld-check_options.rtol">rtol</a> : real,
    <a href="#fld-check_options.atol">atol</a> : real,
    <a href="#fld-check_options.method">method</a> : diff_method
  }
  type <a href="#type-entry_diag">entry_diag</a> = {
    <a href="#fld-entry_diag.row">row</a> : int,
    <a href="#fld-entry_diag.col">col</a> : int,
    <a href="#fld-entry_diag.analytic">analytic</a> : real,
    <a href="#fld-entry_diag.numeric">numeric</a> : real,
    <a href="#fld-entry_diag.abserr">absErr</a> : real,
    <a href="#fld-entry_diag.relerr">relErr</a> : real,
    <a href="#fld-entry_diag.ok">ok</a> : bool
  }
  type <a href="#type-check_report">check_report</a> = {
    <a href="#fld-check_report.ok">ok</a> : bool,
    <a href="#fld-check_report.maxabserr">maxAbsErr</a> : real,
    <a href="#fld-check_report.maxrelerr">maxRelErr</a> : real,
    <a href="#fld-check_report.worstentry">worstEntry</a> : entry_diag option,
    <a href="#fld-check_report.entries">entries</a> : entry_diag list
  }
  val <a href="#val-defaultcheckoptions">defaultCheckOptions</a> : check_options
  val <a href="#val-valueandgrad">valueAndGrad</a> : (Autograd.f64 -&gt; Autograd.f64) -&gt; RealVector.vector -&gt; real * RealVector.vector
  val <a href="#val-grad">grad</a> : (Autograd.f64 -&gt; Autograd.f64) -&gt; RealVector.vector -&gt; RealVector.vector
  val <a href="#val-valueandgraddual">valueAndGradDual</a> : (Dual.t vector -&gt; Dual.t) -&gt; RealVector.vector -&gt; real * RealVector.vector
  val <a href="#val-jacobiandense">jacobianDense</a> : (Autograd.f64 -&gt; Autograd.f64) -&gt; RealVector.vector -&gt; Tensor.f64
  val <a href="#val-hvp">hvp</a> : (Autograd.f64 -&gt; Autograd.f64) -&gt; RealVector.vector * RealVector.vector -&gt; RealVector.vector
  val <a href="#val-hessian">hessian</a> : (Autograd.f64 -&gt; Autograd.f64) -&gt; RealVector.vector -&gt; Tensor.f64
  val <a href="#val-colorcolumns">colorColumns</a> : {
    <a href="#fld-colorcolumns.rows">rows</a> : int,
    <a href="#fld-colorcolumns.cols">cols</a> : int,
    <a href="#fld-colorcolumns.pattern">pattern</a> : (int * int) list
  } -&gt; {numColors : int, colors : int vector}
  val <a href="#val-sparsejacobian">sparseJacobian</a> : {
    <a href="#fld-sparsejacobian.f">f</a> : Dual.t vector -&gt; Dual.t vector,
    <a href="#fld-sparsejacobian.rows">rows</a> : int,
    <a href="#fld-sparsejacobian.pattern">pattern</a> : (int * int) list
  } -&gt; RealVector.vector -&gt; SparseMat.f64
  val <a href="#val-sparsejacobianfd">sparseJacobianFd</a> : {
    <a href="#fld-sparsejacobianfd.f">f</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-sparsejacobianfd.rows">rows</a> : int,
    <a href="#fld-sparsejacobianfd.pattern">pattern</a> : (int * int) list,
    <a href="#fld-sparsejacobianfd.step">step</a> : real option
  } -&gt; RealVector.vector -&gt; SparseMat.f64
  val <a href="#val-sparsehessian">sparseHessian</a> : {
    <a href="#fld-sparsehessian.f">f</a> : Autograd.f64 -&gt; Autograd.f64,
    <a href="#fld-sparsehessian.pattern">pattern</a> : (int * int) list
  } -&gt; RealVector.vector -&gt; SparseMat.f64
  val <a href="#val-checkgrad">checkGrad</a> : check_options -&gt; {
    <a href="#fld-checkgrad.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-checkgrad.grad">grad</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-checkgrad.fcomplex">fComplex</a> : (Complex.t vector -&gt; Complex.t) option
  } -&gt; RealVector.vector -&gt; check_report
  val <a href="#val-checkjacobian">checkJacobian</a> : check_options -&gt; {
    <a href="#fld-checkjacobian.f">f</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-checkjacobian.jac">jac</a> : RealVector.vector -&gt; Tensor.f64,
    <a href="#fld-checkjacobian.fcomplex">fComplex</a> : (Complex.t vector -&gt; Complex.t vector) option
  } -&gt; RealVector.vector -&gt; check_report
  val <a href="#val-checkhessian">checkHessian</a> : check_options -&gt; {
    <a href="#fld-checkhessian.grad">grad</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-checkhessian.hess">hess</a> : RealVector.vector -&gt; Tensor.f64,
    <a href="#fld-checkhessian.gradcomplex">gradComplex</a> : (Complex.t vector -&gt; Complex.t vector) option
  } -&gt; RealVector.vector -&gt; check_report
end
</pre>

### <a name="type-diff_method"></a>`diff_method`

```sml
datatype diff_method =
    CentralFd
  | ComplexStep
```

Numerical differentiation scheme used by the derivative checker.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-centralfd"></a>`CentralFd` |  | Second-order central finite differences `(f(x+h) - f(x-h)) / (2h)`. |
| <a name="con-complexstep"></a>`ComplexStep` |  | Cancellation-free complex-step `Im(f(x + i*h)) / h` when complex callback is provided. |

### <a name="type-check_options"></a>`check_options`

```sml
type check_options = {
  step : real option,
  rtol : real,
  atol : real,
  method : diff_method
}
```

Configuration options for [`checkGrad`](#val-checkgrad), [`checkJacobian`](#val-checkjacobian), and [`checkHessian`](#val-checkhessian).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-check_options.step"></a>`step` | `real option` | Perturbation step size (`NONE` chooses automatic optimal scaling). |
| <a name="fld-check_options.rtol"></a>`rtol` | `real` | Relative error tolerance (`>= 0.0`). |
| <a name="fld-check_options.atol"></a>`atol` | `real` | Absolute error tolerance (`>= 0.0`). |
| <a name="fld-check_options.method"></a>`method` | `diff_method` | Numerical reference scheme ([`CentralFd`](#con-centralfd) or [`ComplexStep`](#con-complexstep)). |

### <a name="type-entry_diag"></a>`entry_diag`

```sml
type entry_diag = {
  row : int,
  col : int,
  analytic : real,
  numeric : real,
  absErr : real,
  relErr : real,
  ok : bool
}
```

Per-entry diagnostic record comparing an analytic derivative to its numerical reference.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry_diag.row"></a>`row` | `int` | Row index (`0` for gradient entries). |
| <a name="fld-entry_diag.col"></a>`col` | `int` | Column / variable index. |
| <a name="fld-entry_diag.analytic"></a>`analytic` | `real` | User-supplied or AD analytic derivative entry. |
| <a name="fld-entry_diag.numeric"></a>`numeric` | `real` | Numerical reference derivative entry. |
| <a name="fld-entry_diag.abserr"></a>`absErr` | `real` | Absolute discrepancy `\|analytic - numeric\|`. |
| <a name="fld-entry_diag.relerr"></a>`relErr` | `real` | Relative discrepancy `\|analytic - numeric\| / max(1.0, \|analytic\|, \|numeric\|)`. |
| <a name="fld-entry_diag.ok"></a>`ok` | `bool` | `true` iff `absErr <= atol + rtol * max(\|analytic\|, \|numeric\|)`. |

### <a name="type-check_report"></a>`check_report`

```sml
type check_report = {
  ok : bool,
  maxAbsErr : real,
  maxRelErr : real,
  worstEntry : entry_diag option,
  entries : entry_diag list
}
```

Aggregate derivative verification report produced by the `e04ya` checker.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-check_report.ok"></a>`ok` | `bool` | `true` iff every checked derivative entry passed tolerance. |
| <a name="fld-check_report.maxabserr"></a>`maxAbsErr` | `real` | Maximum absolute error across all checked entries. |
| <a name="fld-check_report.maxrelerr"></a>`maxRelErr` | `real` | Maximum relative error across all checked entries. |
| <a name="fld-check_report.worstentry"></a>`worstEntry` | `entry_diag option` | Entry attaining the largest relative-weighted error. |
| <a name="fld-check_report.entries"></a>`entries` | `entry_diag list` | Complete per-entry verification table. |

### <a name="val-defaultcheckoptions"></a>`defaultCheckOptions`

```sml
val defaultCheckOptions : check_options
```

Default derivative checker options (`step = NONE`, `rtol = 1e~4`, `atol = 1e~5`, `method = CentralFd`).

## Reverse-Mode &amp; Forward-Mode Differentiation

### <a name="val-valueandgrad"></a>`valueAndGrad`

```sml
val valueAndGrad : (Autograd.f64 -> Autograd.f64) -> RealVector.vector -> real * RealVector.vector
```

`valueAndGrad f x` computes `(f(x), grad f(x))` via reverse-mode [`Autograd`](../../../autograd/str/Autograd.md) on `x`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`NonFiniteInput` or `ShapeMismatch`) on invalid inputs or outputs.

### <a name="val-grad"></a>`grad`

```sml
val grad : (Autograd.f64 -> Autograd.f64) -> RealVector.vector -> RealVector.vector
```

`grad f x` computes the exact reverse-mode gradient `grad f(x)` via [`Autograd`](../../../autograd/str/Autograd.md).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`NonFiniteInput` or `ShapeMismatch`) on invalid inputs or outputs.

### <a name="val-valueandgraddual"></a>`valueAndGradDual`

```sml
val valueAndGradDual : (Dual.t vector -> Dual.t) -> RealVector.vector -> real * RealVector.vector
```

`valueAndGradDual f x` computes `(f(x), grad f(x))` via forward-mode dual numbers.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`NonFiniteInput`) if `x`, `f(x)`, or any partial derivative is non-finite.

### <a name="val-jacobiandense"></a>`jacobianDense`

```sml
val jacobianDense : (Autograd.f64 -> Autograd.f64) -> RealVector.vector -> Tensor.f64
```

`jacobianDense f x` computes the dense `[m, n]` Jacobian of vector-valued `f` at `x` via reverse-mode AD.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`NonFiniteInput` or `ShapeMismatch`) on invalid inputs or non-1D outputs.

### <a name="val-hvp"></a>`hvp`

```sml
val hvp : (Autograd.f64 -> Autograd.f64) -> RealVector.vector * RealVector.vector -> RealVector.vector
```

`hvp f (x, v)` computes the exact Hessian-vector product `H_f(x) v` via reverse-over-reverse AD.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`NonFiniteInput` or `ShapeMismatch`) if `x` and `v` differ in length or are non-finite.

### <a name="val-hessian"></a>`hessian`

```sml
val hessian : (Autograd.f64 -> Autograd.f64) -> RealVector.vector -> Tensor.f64
```

`hessian f x` computes the exact symmetric `[n, n]` Hessian `H_f(x)` via [`Autograd`](../../../autograd/str/Autograd.md).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`NonFiniteInput` or `ShapeMismatch`) on invalid inputs or outputs.

## Curtis-Powell-Reid Graph Coloring &amp; Sparse Derivatives

### <a name="val-colorcolumns"></a>`colorColumns`

```sml
val colorColumns : {
  rows : int,
  cols : int,
  pattern : (int * int) list
} -> {numColors : int, colors : int vector}
```

`colorColumns spec` computes a greedy Welsh-Powell column coloring for sparsity `pattern`.

Two columns share a conflict edge iff they both appear in the same row of `pattern`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`) if `rows < 0`, `cols < 0`, or any pattern coordinate is out of bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-colorcolumns.rows"></a>`rows` | `int` |  |
| <a name="fld-colorcolumns.cols"></a>`cols` | `int` |  |
| <a name="fld-colorcolumns.pattern"></a>`pattern` | `(int * int) list` |  |

### <a name="val-sparsejacobian"></a>`sparseJacobian`

```sml
val sparseJacobian : {
  f : Dual.t vector -> Dual.t vector,
  rows : int,
  pattern : (int * int) list
} -> RealVector.vector -> SparseMat.f64
```

`sparseJacobian spec x` evaluates the exact sparse Jacobian of `f` at `x` using CPR coloring over [`Dual`](../../../autograd/str/Dual.md).

Requires only `numColors` forward passes of `f` instead of `n` passes.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`NonFiniteInput` or `ShapeMismatch`) on invalid inputs, pattern, or output dimensions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sparsejacobian.f"></a>`f` | `Dual.t vector -> Dual.t vector` |  |
| <a name="fld-sparsejacobian.rows"></a>`rows` | `int` |  |
| <a name="fld-sparsejacobian.pattern"></a>`pattern` | `(int * int) list` |  |

### <a name="val-sparsejacobianfd"></a>`sparseJacobianFd`

```sml
val sparseJacobianFd : {
  f : RealVector.vector -> RealVector.vector,
  rows : int,
  pattern : (int * int) list,
  step : real option
} -> RealVector.vector -> SparseMat.f64
```

`sparseJacobianFd spec x` evaluates a sparse Jacobian using CPR column coloring and central finite differences.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `NonFiniteInput`, or `ShapeMismatch`) on invalid inputs or pattern.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sparsejacobianfd.f"></a>`f` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-sparsejacobianfd.rows"></a>`rows` | `int` |  |
| <a name="fld-sparsejacobianfd.pattern"></a>`pattern` | `(int * int) list` |  |
| <a name="fld-sparsejacobianfd.step"></a>`step` | `real option` |  |

### <a name="val-sparsehessian"></a>`sparseHessian`

```sml
val sparseHessian : {
  f : Autograd.f64 -> Autograd.f64,
  pattern : (int * int) list
} -> RealVector.vector -> SparseMat.f64
```

`sparseHessian spec x` computes the exact sparse symmetric Hessian using column coloring and [`hvp`](#val-hvp).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`NonFiniteInput` or `ShapeMismatch`) on invalid inputs or pattern.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sparsehessian.f"></a>`f` | `Autograd.f64 -> Autograd.f64` |  |
| <a name="fld-sparsehessian.pattern"></a>`pattern` | `(int * int) list` |  |

## NAG \`e04ya\` Derivative Checkers

### <a name="val-checkgrad"></a>`checkGrad`

```sml
val checkGrad : check_options -> {
  f : RealVector.vector -> real,
  grad : RealVector.vector -> RealVector.vector,
  fComplex : (Complex.t vector -> Complex.t) option
} -> RealVector.vector -> check_report
```

`checkGrad opts spec x` verifies analytic gradient [`grad`](#val-grad) against central-FD or complex-step derivatives.

**Equivalents** NAG `e04ya` (`nag_opt_check_deriv`); SciPy `scipy.optimize.check_grad`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `NonFiniteInput`, or `ShapeMismatch`) on invalid options or callbacks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkgrad.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-checkgrad.grad"></a>`grad` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-checkgrad.fcomplex"></a>`fComplex` | `(Complex.t vector -> Complex.t) option` |  |

### <a name="val-checkjacobian"></a>`checkJacobian`

```sml
val checkJacobian : check_options -> {
  f : RealVector.vector -> RealVector.vector,
  jac : RealVector.vector -> Tensor.f64,
  fComplex : (Complex.t vector -> Complex.t vector) option
} -> RealVector.vector -> check_report
```

`checkJacobian opts spec x` verifies analytic dense `[m, n]` Jacobian `jac` against numerical derivatives.

**Equivalents** NAG `e04ya` (`nag_opt_check_deriv`).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `NonFiniteInput`, or `ShapeMismatch`) on invalid options or callbacks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkjacobian.f"></a>`f` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-checkjacobian.jac"></a>`jac` | `RealVector.vector -> Tensor.f64` |  |
| <a name="fld-checkjacobian.fcomplex"></a>`fComplex` | `(Complex.t vector -> Complex.t vector) option` |  |

### <a name="val-checkhessian"></a>`checkHessian`

```sml
val checkHessian : check_options -> {
  grad : RealVector.vector -> RealVector.vector,
  hess : RealVector.vector -> Tensor.f64,
  gradComplex : (Complex.t vector -> Complex.t vector) option
} -> RealVector.vector -> check_report
```

`checkHessian opts spec x` verifies analytic dense `[n, n]` Hessian `hess` against derivatives of [`grad`](#val-grad).

**Equivalents** NAG `e04ya` / `e04yb` second-derivative verification.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `NonFiniteInput`, or `ShapeMismatch`) on invalid options or callbacks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkhessian.grad"></a>`grad` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-checkhessian.hess"></a>`hess` | `RealVector.vector -> Tensor.f64` |  |
| <a name="fld-checkhessian.gradcomplex"></a>`gradComplex` | `(Complex.t vector -> Complex.t vector) option` |  |

## See also

[`OPT_ERROR`](../sig/OPT_ERROR.md), [`OPT_LIMITS`](../sig/OPT_LIMITS.md), `AUTOGRAD`, `DUAL`

---

<sub>Generated by runedoc from lib/math/opt/opt\_autograd\_sig.sml; do not edit.</sub>
