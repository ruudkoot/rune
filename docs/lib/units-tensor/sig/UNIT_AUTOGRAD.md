# signature UNIT_AUTOGRAD

[Physical-Unit Tensors and Automatic Differentiation](../README.md) &rsaquo; Science and engineering &rsaquo; **UNIT_AUTOGRAD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 45 of 45 entries documented |
| Tests | not listed |
| Source | [lib/units/tensor/unit\_autograd\_sig.sml](../../../../lib/units/tensor/unit_autograd_sig.sml) |

## Synopsis

```sml
signature UNIT_AUTOGRAD
structure UnitAutograd :> UNIT_AUTOGRAD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`UnitAutograd`](../str/UnitAutograd.md) | Unit-aware forward-mode (`Dual`) and reverse-mode (`Autograd` tape) automatic differentiation automatically computing exact derivative units `d(y)/d(x) : unit(y) / unit(x)` and second-derivative units `d^2(y)/(d(x1) d(x2)) : unit(y) / (unit(x1) * unit(x2))`. | [lib/units/tensor/unit\_autograd.sml](../../../../lib/units/tensor/unit_autograd.sml) |

Unit-aware forward-mode ([`Dual`](../../autograd/str/Dual.md)), second-order hyper-dual ([`hyper_qty`](#type-hyper_qty)), and
reverse-mode ([`Autograd`](../../autograd/str/Autograd.md)) automatic differentiation automatically computing
exact derivative units `d(y)/d(x) : unit(y) / unit(x)` and second-derivative
units `d^2(y)/(d(x1) d(x2)) : unit(y) / (unit(x1) * unit(x2))`.

## Contents

[Forward-Mode Scalar Dual Quantities](#forward-mode-scalar-dual-quantities) &middot;
[Second-Order Hyper-Dual Quantities](#second-order-hyper-dual-quantities) &middot;
[Reverse-Mode Traced Unit Tensors](#reverse-mode-traced-unit-tensors)

## Interface

<pre>
signature UNIT_AUTOGRAD =
sig
  type <a href="#type-dual_qty">dual_qty</a>
  type <a href="#type-hyper_qty">hyper_qty</a>
  type <a href="#type-var_qty">var_qty</a>
  val <a href="#val-dualvar">dualVar</a> : Quantity.t -&gt; dual_qty
  val <a href="#val-dualconst">dualConst</a> : Quantity.t -&gt; dual_qty
  val <a href="#val-dualprimal">dualPrimal</a> : dual_qty -&gt; Quantity.t
  val <a href="#val-dualderiv">dualDeriv</a> : dual_qty -&gt; Quantity.t
  val <a href="#val-dualraw">dualRaw</a> : dual_qty -&gt; Dual.t
  val <a href="#val-dualadd">dualAdd</a> : dual_qty * dual_qty -&gt; dual_qty
  val <a href="#val-dualsub">dualSub</a> : dual_qty * dual_qty -&gt; dual_qty
  val <a href="#val-dualmul">dualMul</a> : dual_qty * dual_qty -&gt; dual_qty
  val <a href="#val-dualdiv">dualDiv</a> : dual_qty * dual_qty -&gt; dual_qty
  val <a href="#val-dualscale">dualScale</a> : real * dual_qty -&gt; dual_qty
  val <a href="#val-dualneg">dualNeg</a> : dual_qty -&gt; dual_qty
  val <a href="#val-dualpow">dualPow</a> : dual_qty * int -&gt; dual_qty
  val <a href="#val-dualsqrt">dualSqrt</a> : dual_qty -&gt; dual_qty
  val <a href="#val-dualsin">dualSin</a> : dual_qty -&gt; dual_qty
  val <a href="#val-dualcos">dualCos</a> : dual_qty -&gt; dual_qty
  val <a href="#val-dualexp">dualExp</a> : dual_qty -&gt; dual_qty
  val <a href="#val-dualln">dualLn</a> : dual_qty -&gt; dual_qty
  val <a href="#val-diffscalar">diffScalar</a> : (dual_qty -&gt; dual_qty) -&gt; Quantity.t -&gt; {<a href="#fld-diffscalar.value">value</a> : Quantity.t, <a href="#fld-diffscalar.deriv">deriv</a> : Quantity.t}
  val <a href="#val-hyperconst">hyperConst</a> : Quantity.t -&gt; hyper_qty
  val <a href="#val-hyperscale">hyperScale</a> : real * hyper_qty -&gt; hyper_qty
  val <a href="#val-hyperneg">hyperNeg</a> : hyper_qty -&gt; hyper_qty
  val <a href="#val-hyperadd">hyperAdd</a> : hyper_qty * hyper_qty -&gt; hyper_qty
  val <a href="#val-hypersub">hyperSub</a> : hyper_qty * hyper_qty -&gt; hyper_qty
  val <a href="#val-hypermul">hyperMul</a> : hyper_qty * hyper_qty -&gt; hyper_qty
  val <a href="#val-hyperdiv">hyperDiv</a> : hyper_qty * hyper_qty -&gt; hyper_qty
  val <a href="#val-hyperpow">hyperPow</a> : hyper_qty * int -&gt; hyper_qty
  val <a href="#val-hypersqrt">hyperSqrt</a> : hyper_qty -&gt; hyper_qty
  val <a href="#val-hypersin">hyperSin</a> : hyper_qty -&gt; hyper_qty
  val <a href="#val-hypercos">hyperCos</a> : hyper_qty -&gt; hyper_qty
  val <a href="#val-hyperexp">hyperExp</a> : hyper_qty -&gt; hyper_qty
  val <a href="#val-hyperln">hyperLn</a> : hyper_qty -&gt; hyper_qty
  val <a href="#val-hyperdiff2">hyperDiff2</a> : (hyper_qty * hyper_qty -&gt; hyper_qty) -&gt; Quantity.t * Quantity.t -&gt; {
    <a href="#fld-hyperdiff2.value">value</a> : Quantity.t,
    <a href="#fld-hyperdiff2.dfdx">dfDx</a> : Quantity.t,
    <a href="#fld-hyperdiff2.dfdy">dfDy</a> : Quantity.t,
    <a href="#fld-hyperdiff2.d2fdxdy">d2fDxDy</a> : Quantity.t
  }
  val <a href="#val-varconst">varConst</a> : UnitTensor.f64 -&gt; var_qty
  val <a href="#val-varprimal">varPrimal</a> : var_qty -&gt; UnitTensor.f64
  val <a href="#val-varunit">varUnit</a> : var_qty -&gt; Unit.t
  val <a href="#val-varadd">varAdd</a> : var_qty * var_qty -&gt; var_qty
  val <a href="#val-varsub">varSub</a> : var_qty * var_qty -&gt; var_qty
  val <a href="#val-varmul">varMul</a> : var_qty * var_qty -&gt; var_qty
  val <a href="#val-vardiv">varDiv</a> : var_qty * var_qty -&gt; var_qty
  val <a href="#val-varmatmul">varMatmul</a> : var_qty * var_qty -&gt; var_qty
  val <a href="#val-varsum">varSum</a> : var_qty -&gt; var_qty
  val <a href="#val-gradtensor">gradTensor</a> : (var_qty -&gt; var_qty) -&gt; UnitTensor.f64 -&gt; {
    <a href="#fld-gradtensor.loss">loss</a> : Quantity.t,
    <a href="#fld-gradtensor.grad">grad</a> : UnitTensor.f64
  }
end
</pre>

### <a name="type-dual_qty"></a>`dual_qty`

```sml
type dual_qty
```

First-order forward-mode dual physical quantity tracking primal unit and tangent unit.

### <a name="type-hyper_qty"></a>`hyper_qty`

```sml
type hyper_qty
```

Second-order hyper-dual physical quantity tracking primal, first, and mixed second derivative units.

### <a name="type-var_qty"></a>`var_qty`

```sml
type var_qty
```

Reverse-mode traced tensor variable paired with its physical [`Unit.t`](../../units/sig/UNIT.md#type-t).

## Forward-Mode Scalar Dual Quantities

### <a name="val-dualvar"></a>`dualVar`

```sml
val dualVar : Quantity.t -> dual_qty
```

`dualVar q` seeds an independent differentiable scalar `q` with primal unit `u` and derivative unit `u / u = 1`.

### <a name="val-dualconst"></a>`dualConst`

```sml
val dualConst : Quantity.t -> dual_qty
```

`dualConst q` lifts a constant quantity `q` with zero derivative.

### <a name="val-dualprimal"></a>`dualPrimal`

```sml
val dualPrimal : dual_qty -> Quantity.t
```

`dualPrimal d` extracts the primal [`Quantity.t`](../../units/sig/QUANTITY_POLY.md#type-t) of `d`.

### <a name="val-dualderiv"></a>`dualDeriv`

```sml
val dualDeriv : dual_qty -> Quantity.t
```

`dualDeriv d` extracts the first derivative [`Quantity.t`](../../units/sig/QUANTITY_POLY.md#type-t) (in `unit(primal) / seedUnit`).

### <a name="val-dualraw"></a>`dualRaw`

```sml
val dualRaw : dual_qty -> Dual.t
```

`dualRaw d` returns the underlying [`Dual.t`](../../autograd/sig/DUAL.md#type-t) in primal/tangent units.

### <a name="val-dualadd"></a>`dualAdd`

```sml
val dualAdd : dual_qty * dual_qty -> dual_qty
```

`dualAdd (a, b)` adds dual quantities `a` and `b` verifying compatible primal and seed units.

### <a name="val-dualsub"></a>`dualSub`

```sml
val dualSub : dual_qty * dual_qty -> dual_qty
```

`dualSub (a, b)` subtracts dual quantity `b` from `a`.

### <a name="val-dualmul"></a>`dualMul`

```sml
val dualMul : dual_qty * dual_qty -> dual_qty
```

`dualMul (a, b)` multiplies dual quantities via the unit-checked product rule.

### <a name="val-dualdiv"></a>`dualDiv`

```sml
val dualDiv : dual_qty * dual_qty -> dual_qty
```

`dualDiv (a, b)` divides dual quantity `a` by `b` via the unit-checked quotient rule.

### <a name="val-dualscale"></a>`dualScale`

```sml
val dualScale : real * dual_qty -> dual_qty
```

`dualScale (k, d)` scales `d` by dimensionless constant `k`.

### <a name="val-dualneg"></a>`dualNeg`

```sml
val dualNeg : dual_qty -> dual_qty
```

`dualNeg d` negates `d`.

### <a name="val-dualpow"></a>`dualPow`

```sml
val dualPow : dual_qty * int -> dual_qty
```

`dualPow (d, n)` raises `d` to integer power `n`.

### <a name="val-dualsqrt"></a>`dualSqrt`

```sml
val dualSqrt : dual_qty -> dual_qty
```

`dualSqrt d` computes `sqrt(d)` halving primal unit exponents.

### <a name="val-dualsin"></a>`dualSin`

```sml
val dualSin : dual_qty -> dual_qty
```

`dualSin d` computes `sin(d)` for an angular or plain dimensionless dual quantity.

### <a name="val-dualcos"></a>`dualCos`

```sml
val dualCos : dual_qty -> dual_qty
```

`dualCos d` computes `cos(d)` for an angular or plain dimensionless dual quantity.

### <a name="val-dualexp"></a>`dualExp`

```sml
val dualExp : dual_qty -> dual_qty
```

`dualExp d` computes `exp(d)` for a plain dimensionless dual quantity.

### <a name="val-dualln"></a>`dualLn`

```sml
val dualLn : dual_qty -> dual_qty
```

`dualLn d` computes `ln(d)` for a plain dimensionless dual quantity.

### <a name="val-diffscalar"></a>`diffScalar`

```sml
val diffScalar : (dual_qty -> dual_qty) -> Quantity.t -> {value : Quantity.t, deriv : Quantity.t}
```

`diffScalar f x` evaluates `f` at `x` returning `{value : Quantity.t, deriv : Quantity.t}` where `unit(deriv) = unit(value) / unit(x)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diffscalar.value"></a>`value` | `Quantity.t` |  |
| <a name="fld-diffscalar.deriv"></a>`deriv` | `Quantity.t` |  |

## Second-Order Hyper-Dual Quantities

### <a name="val-hyperconst"></a>`hyperConst`

```sml
val hyperConst : Quantity.t -> hyper_qty
```

`hyperConst q` lifts a constant physical quantity `q` with zero first and second derivatives.

### <a name="val-hyperscale"></a>`hyperScale`

```sml
val hyperScale : real * hyper_qty -> hyper_qty
```

`hyperScale (k, h)` scales `h` by dimensionless constant `k`.

### <a name="val-hyperneg"></a>`hyperNeg`

```sml
val hyperNeg : hyper_qty -> hyper_qty
```

`hyperNeg h` negates `h`.

### <a name="val-hyperadd"></a>`hyperAdd`

```sml
val hyperAdd : hyper_qty * hyper_qty -> hyper_qty
```

`hyperAdd (a, b)` adds two hyper-dual quantities.

### <a name="val-hypersub"></a>`hyperSub`

```sml
val hyperSub : hyper_qty * hyper_qty -> hyper_qty
```

`hyperSub (a, b)` subtracts two hyper-dual quantities.

### <a name="val-hypermul"></a>`hyperMul`

```sml
val hyperMul : hyper_qty * hyper_qty -> hyper_qty
```

`hyperMul (a, b)` multiplies two hyper-dual quantities.

### <a name="val-hyperdiv"></a>`hyperDiv`

```sml
val hyperDiv : hyper_qty * hyper_qty -> hyper_qty
```

`hyperDiv (a, b)` divides two hyper-dual quantities.

### <a name="val-hyperpow"></a>`hyperPow`

```sml
val hyperPow : hyper_qty * int -> hyper_qty
```

`hyperPow (h, n)` raises hyper-dual quantity `h` to integer power `n`.

### <a name="val-hypersqrt"></a>`hyperSqrt`

```sml
val hyperSqrt : hyper_qty -> hyper_qty
```

`hyperSqrt h` computes `sqrt(h)` halving primal unit exponents.

### <a name="val-hypersin"></a>`hyperSin`

```sml
val hyperSin : hyper_qty -> hyper_qty
```

`hyperSin h` computes `sin(h)` for an angular or dimensionless hyper-dual quantity.

### <a name="val-hypercos"></a>`hyperCos`

```sml
val hyperCos : hyper_qty -> hyper_qty
```

`hyperCos h` computes `cos(h)` for an angular or dimensionless hyper-dual quantity.

### <a name="val-hyperexp"></a>`hyperExp`

```sml
val hyperExp : hyper_qty -> hyper_qty
```

`hyperExp h` computes `exp(h)` for a plain dimensionless hyper-dual quantity.

### <a name="val-hyperln"></a>`hyperLn`

```sml
val hyperLn : hyper_qty -> hyper_qty
```

`hyperLn h` computes `ln(h)` for a plain dimensionless hyper-dual quantity.

### <a name="val-hyperdiff2"></a>`hyperDiff2`

```sml
val hyperDiff2 : (hyper_qty * hyper_qty -> hyper_qty) -> Quantity.t * Quantity.t -> {
  value : Quantity.t,
  dfDx : Quantity.t,
  dfDy : Quantity.t,
  d2fDxDy : Quantity.t
}
```

`hyperDiff2 f (x, y)` evaluates mixed second partial `d^2 f / (dx dy)` with exact unit `unit(f) / (unit(x) * unit(y))`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hyperdiff2.value"></a>`value` | `Quantity.t` |  |
| <a name="fld-hyperdiff2.dfdx"></a>`dfDx` | `Quantity.t` |  |
| <a name="fld-hyperdiff2.dfdy"></a>`dfDy` | `Quantity.t` |  |
| <a name="fld-hyperdiff2.d2fdxdy"></a>`d2fDxDy` | `Quantity.t` |  |

## Reverse-Mode Traced Unit Tensors

### <a name="val-varconst"></a>`varConst`

```sml
val varConst : UnitTensor.f64 -> var_qty
```

`varConst ut` wraps `ut` as an untracked constant variable.

### <a name="val-varprimal"></a>`varPrimal`

```sml
val varPrimal : var_qty -> UnitTensor.f64
```

`varPrimal v` extracts the primal [`UnitTensor.f64`](../sig/UNIT_TENSOR.md#type-f64) of `v`.

### <a name="val-varunit"></a>`varUnit`

```sml
val varUnit : var_qty -> Unit.t
```

`varUnit v` returns the physical [`Unit.t`](../../units/sig/UNIT.md#type-t) of `v`.

### <a name="val-varadd"></a>`varAdd`

```sml
val varAdd : var_qty * var_qty -> var_qty
```

`varAdd (a, b)` adds two traced unit tensor variables.

### <a name="val-varsub"></a>`varSub`

```sml
val varSub : var_qty * var_qty -> var_qty
```

`varSub (a, b)` subtracts two traced unit tensor variables.

### <a name="val-varmul"></a>`varMul`

```sml
val varMul : var_qty * var_qty -> var_qty
```

`varMul (a, b)` multiplies two traced unit tensor variables.

### <a name="val-vardiv"></a>`varDiv`

```sml
val varDiv : var_qty * var_qty -> var_qty
```

`varDiv (a, b)` divides two traced unit tensor variables.

### <a name="val-varmatmul"></a>`varMatmul`

```sml
val varMatmul : var_qty * var_qty -> var_qty
```

`varMatmul (a, b)` computes differentiable matrix multiplication with product units.

### <a name="val-varsum"></a>`varSum`

```sml
val varSum : var_qty -> var_qty
```

`varSum v` sums all elements of `v` into a rank-0 scalar [`var_qty`](#type-var_qty).

### <a name="val-gradtensor"></a>`gradTensor`

```sml
val gradTensor : (var_qty -> var_qty) -> UnitTensor.f64 -> {
  loss : Quantity.t,
  grad : UnitTensor.f64
}
```

`gradTensor f x` runs reverse-mode AD on scalar-valued `f` returning `{loss, grad}` with `unit(grad) = unit(loss) / unit(x)`.

Hides internal [`Autograd.tape`](../../autograd/sig/AUTOGRAD.md#type-tape) handles from user callbacks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gradtensor.loss"></a>`loss` | `Quantity.t` |  |
| <a name="fld-gradtensor.grad"></a>`grad` | `UnitTensor.f64` |  |

---

<sub>Generated by runedoc from lib/units/tensor/unit\_autograd\_sig.sml; do not edit.</sub>
