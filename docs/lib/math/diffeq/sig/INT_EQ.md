# signature INT_EQ

[Differential and Integral Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **INT_EQ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/math/diffeq/int\_eq\_sig.sml](../../../../../lib/math/diffeq/int_eq_sig.sml) |

## Synopsis

```sml
signature INT_EQ
structure IntEq :> INT_EQ
```

| Implementation |  | Source |
| --- | --- | --- |
| [`IntEq`](../str/IntEq.md) | Integral equation solvers: linear nonsingular Fredholm 2nd-kind (smooth and split kernels via El-Gendi Chebyshev and Nystrom Gauss-Legendre with Atkinson refinement), linear and nonlinear Volterra 1st- and 2nd-kind (Gregory and Brunner collocation), and weakly-singular Abel 1st- and 2nd-kind via Lubich fractional linear multistep BDF convolution quadrature (orders 2-6). | [lib/math/diffeq/int\_eq.sml](../../../../../lib/math/diffeq/int_eq.sml) |

Integral equation solvers: linear nonsingular Fredholm 2nd-kind (smooth and
split kernels), linear and nonlinear Volterra 1st- and 2nd-kind, and
weakly-singular Abel 1st- and 2nd-kind via Lubich fractional BDF.

**Equivalents** NAG Mark 31.1 `D05` (`d05aa`, `d05ab`, `d05ba`, `d05bd`,
`d05be`); El-Gendi (1969); Brunner (2004); Lubich (1985, 1986, 1987).

## Contents

[Method selectors and result types](#method-selectors-and-result-types)

## Interface

<pre>
signature INT_EQ =
sig
  datatype <a href="#type-fredholm_method">fredholm_method</a> =
      <a href="#con-elgendichebyshev">ElGendiChebyshev</a>
    | <a href="#con-nystromgausslegendre">NystromGaussLegendre</a>
  datatype <a href="#type-volterra_method">volterra_method</a> =
      <a href="#con-volterragregory">VolterraGregory</a> of int
    | <a href="#con-volterracollocation">VolterraCollocation</a> of int
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.method">method</a> : string,
    <a href="#fld-solution.xs">xs</a> : RealVector.vector,
    <a href="#fld-solution.ys">ys</a> : RealVector.vector,
    <a href="#fld-solution.eval">eval</a> : real -&gt; real,
    <a href="#fld-solution.maxresidual">maxResidual</a> : real,
    <a href="#fld-solution.nodes">nodes</a> : int,
    <a href="#fld-solution.converged">converged</a> : bool
  }
  type <a href="#type-fredholm_options">fredholm_options</a> = {
    <a href="#fld-fredholm_options.method">method</a> : fredholm_method,
    <a href="#fld-fredholm_options.nodes">nodes</a> : int,
    <a href="#fld-fredholm_options.tol">tol</a> : real,
    <a href="#fld-fredholm_options.refine">refine</a> : bool,
    <a href="#fld-fredholm_options.limits">limits</a> : DiffEqLimits.t option
  }
  type <a href="#type-volterra_options">volterra_options</a> = {
    <a href="#fld-volterra_options.method">method</a> : volterra_method,
    <a href="#fld-volterra_options.steps">steps</a> : int,
    <a href="#fld-volterra_options.newtontol">newtonTol</a> : real,
    <a href="#fld-volterra_options.limits">limits</a> : DiffEqLimits.t option
  }
  type <a href="#type-abel_options">abel_options</a> = {
    <a href="#fld-abel_options.order">order</a> : int,
    <a href="#fld-abel_options.steps">steps</a> : int,
    <a href="#fld-abel_options.newtontol">newtonTol</a> : real,
    <a href="#fld-abel_options.limits">limits</a> : DiffEqLimits.t option
  }
  val <a href="#val-defaultfredholmoptions">defaultFredholmOptions</a> : fredholm_options
  val <a href="#val-defaultvolterraoptions">defaultVolterraOptions</a> : volterra_options
  val <a href="#val-defaultabeloptions">defaultAbelOptions</a> : abel_options
  val <a href="#val-fredholm2">fredholm2</a> : fredholm_options -&gt; {
    <a href="#fld-fredholm2.kernel">kernel</a> : real * real -&gt; real,
    <a href="#fld-fredholm2.g">g</a> : real -&gt; real,
    <a href="#fld-fredholm2.lambda">lambda</a> : real,
    <a href="#fld-fredholm2.a">a</a> : real,
    <a href="#fld-fredholm2.b">b</a> : real
  } -&gt; solution
  val <a href="#val-fredholm2split">fredholm2Split</a> : fredholm_options -&gt; {
    <a href="#fld-fredholm2split.klower">kLower</a> : real * real -&gt; real,
    <a href="#fld-fredholm2split.kupper">kUpper</a> : real * real -&gt; real,
    <a href="#fld-fredholm2split.g">g</a> : real -&gt; real,
    <a href="#fld-fredholm2split.lambda">lambda</a> : real,
    <a href="#fld-fredholm2split.a">a</a> : real,
    <a href="#fld-fredholm2split.b">b</a> : real
  } -&gt; solution
  val <a href="#val-volterra2">volterra2</a> : volterra_options -&gt; {
    <a href="#fld-volterra2.kernel">kernel</a> : real * real * real -&gt; real,
    <a href="#fld-volterra2.g">g</a> : real -&gt; real,
    <a href="#fld-volterra2.a">a</a> : real,
    <a href="#fld-volterra2.b">b</a> : real
  } -&gt; solution
  val <a href="#val-volterra1">volterra1</a> : volterra_options -&gt; {
    <a href="#fld-volterra1.kernel">kernel</a> : real * real -&gt; real,
    <a href="#fld-volterra1.g">g</a> : real -&gt; real,
    <a href="#fld-volterra1.a">a</a> : real,
    <a href="#fld-volterra1.b">b</a> : real
  } -&gt; solution
  val <a href="#val-abel2">abel2</a> : abel_options -&gt; {
    <a href="#fld-abel2.alpha">alpha</a> : real,
    <a href="#fld-abel2.kernel">kernel</a> : real * real * real -&gt; real,
    <a href="#fld-abel2.g">g</a> : real -&gt; real,
    <a href="#fld-abel2.a">a</a> : real,
    <a href="#fld-abel2.b">b</a> : real
  } -&gt; solution
  val <a href="#val-abel1">abel1</a> : abel_options -&gt; {
    <a href="#fld-abel1.alpha">alpha</a> : real,
    <a href="#fld-abel1.kernel">kernel</a> : real * real -&gt; real,
    <a href="#fld-abel1.g">g</a> : real -&gt; real,
    <a href="#fld-abel1.a">a</a> : real,
    <a href="#fld-abel1.b">b</a> : real
  } -&gt; solution
end
</pre>

## Method selectors and result types

### <a name="type-fredholm_method"></a>`fredholm_method`

```sml
datatype fredholm_method =
    ElGendiChebyshev
  | NystromGaussLegendre
```

Quadrature discretization method for linear Fredholm 2nd-kind equations.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-elgendichebyshev"></a>`ElGendiChebyshev` |  | Clenshaw-Curtis / Chebyshev expansion discretization with Clenshaw evaluation. |
| <a name="con-nystromgausslegendre"></a>`NystromGaussLegendre` |  | Gauss-Legendre Nystrom discretization with natural kernel interpolation. |

### <a name="type-volterra_method"></a>`volterra_method`

```sml
datatype volterra_method =
    VolterraGregory of int
  | VolterraCollocation of int
```

Discretization method for Volterra 2nd-kind integral equations.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-volterragregory"></a>`VolterraGregory` | `int` | Order-p (`2 <= p <= 5`) Gregory endpoint-corrected block quadrature. |
| <a name="con-volterracollocation"></a>`VolterraCollocation` | `int` | m-stage (`1 <= m <= 5`) Brunner Gauss/Radau piecewise collocation. |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  method : string,
  xs : RealVector.vector,
  ys : RealVector.vector,
  eval : real -> real,
  maxResidual : real,
  nodes : int,
  converged : bool
}
```

Immutable solution record returned by all 1D integral equation solvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.method"></a>`method` | `string` |  |
| <a name="fld-solution.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-solution.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-solution.eval"></a>`eval` | `real -> real` |  |
| <a name="fld-solution.maxresidual"></a>`maxResidual` | `real` |  |
| <a name="fld-solution.nodes"></a>`nodes` | `int` |  |
| <a name="fld-solution.converged"></a>`converged` | `bool` |  |

### <a name="type-fredholm_options"></a>`fredholm_options`

```sml
type fredholm_options = {
  method : fredholm_method,
  nodes : int,
  tol : real,
  refine : bool,
  limits : DiffEqLimits.t option
}
```

Configuration options for Fredholm 2nd-kind solvers ([`fredholm2`](#val-fredholm2), [`fredholm2Split`](#val-fredholm2split)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fredholm_options.method"></a>`method` | `fredholm_method` |  |
| <a name="fld-fredholm_options.nodes"></a>`nodes` | `int` |  |
| <a name="fld-fredholm_options.tol"></a>`tol` | `real` |  |
| <a name="fld-fredholm_options.refine"></a>`refine` | `bool` |  |
| <a name="fld-fredholm_options.limits"></a>`limits` | `DiffEqLimits.t option` |  |

### <a name="type-volterra_options"></a>`volterra_options`

```sml
type volterra_options = {
  method : volterra_method,
  steps : int,
  newtonTol : real,
  limits : DiffEqLimits.t option
}
```

Configuration options for Volterra 1st- and 2nd-kind solvers ([`volterra1`](#val-volterra1), [`volterra2`](#val-volterra2)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-volterra_options.method"></a>`method` | `volterra_method` |  |
| <a name="fld-volterra_options.steps"></a>`steps` | `int` |  |
| <a name="fld-volterra_options.newtontol"></a>`newtonTol` | `real` |  |
| <a name="fld-volterra_options.limits"></a>`limits` | `DiffEqLimits.t option` |  |

### <a name="type-abel_options"></a>`abel_options`

```sml
type abel_options = {
  order : int,
  steps : int,
  newtonTol : real,
  limits : DiffEqLimits.t option
}
```

Configuration options for weakly-singular Abel solvers ([`abel1`](#val-abel1), [`abel2`](#val-abel2)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-abel_options.order"></a>`order` | `int` |  |
| <a name="fld-abel_options.steps"></a>`steps` | `int` |  |
| <a name="fld-abel_options.newtontol"></a>`newtonTol` | `real` |  |
| <a name="fld-abel_options.limits"></a>`limits` | `DiffEqLimits.t option` |  |

### <a name="val-defaultfredholmoptions"></a>`defaultFredholmOptions`

```sml
val defaultFredholmOptions : fredholm_options
```

Default Fredholm options ([`ElGendiChebyshev`](#con-elgendichebyshev), `nodes = 33`, `tol = 1e-10`, `refine = true`).

### <a name="val-defaultvolterraoptions"></a>`defaultVolterraOptions`

```sml
val defaultVolterraOptions : volterra_options
```

Default Volterra options (`VolterraCollocation 2`, `steps = 64`, `newtonTol = 1e-12`).

### <a name="val-defaultabeloptions"></a>`defaultAbelOptions`

```sml
val defaultAbelOptions : abel_options
```

Default Abel options (`order = 4`, `steps = 64`, `newtonTol = 1e-12`).

### <a name="val-fredholm2"></a>`fredholm2`

```sml
val fredholm2 : fredholm_options -> {
  kernel : real * real -> real,
  g : real -> real,
  lambda : real,
  a : real,
  b : real
} -> solution
```

`fredholm2 opts prob` solves `y(x) - lambda * integral_a^b k(x, t) y(t) dt = g(x)` on `[a, b]`.

Uses El-Gendi Chebyshev or Nystrom Gauss-Legendre with optional Atkinson
iterative refinement and residual verification.

**Raises** [`DiffEqError.Error`](../sig/DIFFEQ_ERROR.md#exn-error) on invalid interval, singular Fredholm
operator, non-finite inputs, or exceeded [`DiffEqLimits.t`](../sig/DIFFEQ_LIMITS.md#type-t) bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fredholm2.kernel"></a>`kernel` | `real * real -> real` |  |
| <a name="fld-fredholm2.g"></a>`g` | `real -> real` |  |
| <a name="fld-fredholm2.lambda"></a>`lambda` | `real` |  |
| <a name="fld-fredholm2.a"></a>`a` | `real` |  |
| <a name="fld-fredholm2.b"></a>`b` | `real` |  |

### <a name="val-fredholm2split"></a>`fredholm2Split`

```sml
val fredholm2Split : fredholm_options -> {
  kLower : real * real -> real,
  kUpper : real * real -> real,
  g : real -> real,
  lambda : real,
  a : real,
  b : real
} -> solution
```

`fredholm2Split opts prob` solves Fredholm 2nd-kind with split kernel `kLower` (`t <= x`) and `kUpper` (`t > x`).

Uses El-Gendi forward and backward Chebyshev integration matrices to
preserve spectral accuracy across Green-function derivative jumps along
the diagonal `t = x`.

**Raises** [`DiffEqError.Error`](../sig/DIFFEQ_ERROR.md#exn-error) on invalid interval, singular operator,
non-finite inputs, or exceeded resource limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fredholm2split.klower"></a>`kLower` | `real * real -> real` |  |
| <a name="fld-fredholm2split.kupper"></a>`kUpper` | `real * real -> real` |  |
| <a name="fld-fredholm2split.g"></a>`g` | `real -> real` |  |
| <a name="fld-fredholm2split.lambda"></a>`lambda` | `real` |  |
| <a name="fld-fredholm2split.a"></a>`a` | `real` |  |
| <a name="fld-fredholm2split.b"></a>`b` | `real` |  |

### <a name="val-volterra2"></a>`volterra2`

```sml
val volterra2 : volterra_options -> {
  kernel : real * real * real -> real,
  g : real -> real,
  a : real,
  b : real
} -> solution
```

`volterra2 opts prob` solves nonlinear Volterra 2nd-kind `y(x) = g(x) + integral_a^x k(x, t, y(t)) dt` on `[a, b]`.

Supports Gregory endpoint-corrected quadrature and Brunner collocation
with Newton iteration for nonlinear kernels.

**Raises** [`DiffEqError.Error`](../sig/DIFFEQ_ERROR.md#exn-error) on invalid interval, invalid order/stages,
Newton failure, non-finite values, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-volterra2.kernel"></a>`kernel` | `real * real * real -> real` |  |
| <a name="fld-volterra2.g"></a>`g` | `real -> real` |  |
| <a name="fld-volterra2.a"></a>`a` | `real` |  |
| <a name="fld-volterra2.b"></a>`b` | `real` |  |

### <a name="val-volterra1"></a>`volterra1`

```sml
val volterra1 : volterra_options -> {
  kernel : real * real -> real,
  g : real -> real,
  a : real,
  b : real
} -> solution
```

`volterra1 opts prob` solves linear Volterra 1st-kind `integral_a^x k(x, t) y(t) dt = g(x)` on `[a, b]`.

Uses A-stable Brunner Radau collocation requiring `k(x, x) <> 0` and
`g(a) = 0`.

**Raises** [`DiffEqError.Error`](../sig/DIFFEQ_ERROR.md#exn-error) if `k(x, x) = 0`, `|g(a)|` is inconsistent,
or options/limits are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-volterra1.kernel"></a>`kernel` | `real * real -> real` |  |
| <a name="fld-volterra1.g"></a>`g` | `real -> real` |  |
| <a name="fld-volterra1.a"></a>`a` | `real` |  |
| <a name="fld-volterra1.b"></a>`b` | `real` |  |

### <a name="val-abel2"></a>`abel2`

```sml
val abel2 : abel_options -> {
  alpha : real,
  kernel : real * real * real -> real,
  g : real -> real,
  a : real,
  b : real
} -> solution
```

`abel2 opts prob` solves weakly-singular Abel 2nd-kind `y(x) = g(x) + integral_a^x (x - t)^(-alpha) k(x, t, y(t)) dt`.

Uses Lubich fractional linear multistep BDF convolution quadrature of
order `2 <= order <= 6` with exact starting weights and Newton solves for
nonlinear kernels (`0 < alpha < 1`).

**Raises** [`DiffEqError.Error`](../sig/DIFFEQ_ERROR.md#exn-error) if `alpha` is outside `(0, 1)`, [`order`](../../../basis/sig/GENERAL.md#type-order) is
outside `[2, 6]`, Newton fails, or limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-abel2.alpha"></a>`alpha` | `real` |  |
| <a name="fld-abel2.kernel"></a>`kernel` | `real * real * real -> real` |  |
| <a name="fld-abel2.g"></a>`g` | `real -> real` |  |
| <a name="fld-abel2.a"></a>`a` | `real` |  |
| <a name="fld-abel2.b"></a>`b` | `real` |  |

### <a name="val-abel1"></a>`abel1`

```sml
val abel1 : abel_options -> {
  alpha : real,
  kernel : real * real -> real,
  g : real -> real,
  a : real,
  b : real
} -> solution
```

`abel1 opts prob` solves weakly-singular Abel 1st-kind `integral_a^x (x - t)^(-alpha) k(x, t) y(t) dt = g(x)`.

Uses zero-stable Lubich fractional BDF convolution quadrature (`2 <= order <= 6`) with open-at-origin starting weights (`0 < alpha < 1`, `k(x, x) <> 0`).

**Raises** [`DiffEqError.Error`](../sig/DIFFEQ_ERROR.md#exn-error) if `alpha` is outside `(0, 1)`, `k(x, x) = 0`,
[`order`](../../../basis/sig/GENERAL.md#type-order) is outside `[2, 6]`, or limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-abel1.alpha"></a>`alpha` | `real` |  |
| <a name="fld-abel1.kernel"></a>`kernel` | `real * real -> real` |  |
| <a name="fld-abel1.g"></a>`g` | `real -> real` |  |
| <a name="fld-abel1.a"></a>`a` | `real` |  |
| <a name="fld-abel1.b"></a>`b` | `real` |  |

---

<sub>Generated by runedoc from lib/math/diffeq/int\_eq\_sig.sml; do not edit.</sub>
