# structure UnitAutograd

[Physical-Unit Tensors and Automatic Differentiation](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **UnitAutograd**

|  |  |
| --- | --- |
| Signature | [`UNIT_AUTOGRAD`](../sig/UNIT_AUTOGRAD.md) |
| Status | required |
| Members | 45 |
| Tests | not listed |
| Source | [lib/units/tensor/unit\_autograd.sml](../../../../lib/units/tensor/unit_autograd.sml) |

## Synopsis

```sml
structure UnitAutograd :> UNIT_AUTOGRAD
```

Unit-aware forward-mode ([`Dual`](../../autograd/str/Dual.md)) and reverse-mode ([`Autograd`](../../autograd/str/Autograd.md) tape)
automatic differentiation automatically computing exact derivative units
`d(y)/d(x) : unit(y) / unit(x)` and second-derivative units
`d^2(y)/(d(x1) d(x2)) : unit(y) / (unit(x1) * unit(x2))`.

## Members

What each means is on [`UNIT_AUTOGRAD`](../sig/UNIT_AUTOGRAD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`dual_qty`](../sig/UNIT_AUTOGRAD.md#type-dual_qty) | *a type of its own* |
| type | [`hyper_qty`](../sig/UNIT_AUTOGRAD.md#type-hyper_qty) | *a type of its own* |
| type | [`var_qty`](../sig/UNIT_AUTOGRAD.md#type-var_qty) | *a type of its own* |
| val | [`diffScalar`](../sig/UNIT_AUTOGRAD.md#val-diffscalar) | `(dual_qty -> dual_qty) -> Quantity.t -> {deriv : Quantity.t, value : Quantity.t}` |
| val | [`dualAdd`](../sig/UNIT_AUTOGRAD.md#val-dualadd) | `dual_qty * dual_qty -> dual_qty` |
| val | [`dualConst`](../sig/UNIT_AUTOGRAD.md#val-dualconst) | `Quantity.t -> dual_qty` |
| val | [`dualCos`](../sig/UNIT_AUTOGRAD.md#val-dualcos) | `dual_qty -> dual_qty` |
| val | [`dualDeriv`](../sig/UNIT_AUTOGRAD.md#val-dualderiv) | `dual_qty -> Quantity.t` |
| val | [`dualDiv`](../sig/UNIT_AUTOGRAD.md#val-dualdiv) | `dual_qty * dual_qty -> dual_qty` |
| val | [`dualExp`](../sig/UNIT_AUTOGRAD.md#val-dualexp) | `dual_qty -> dual_qty` |
| val | [`dualLn`](../sig/UNIT_AUTOGRAD.md#val-dualln) | `dual_qty -> dual_qty` |
| val | [`dualMul`](../sig/UNIT_AUTOGRAD.md#val-dualmul) | `dual_qty * dual_qty -> dual_qty` |
| val | [`dualNeg`](../sig/UNIT_AUTOGRAD.md#val-dualneg) | `dual_qty -> dual_qty` |
| val | [`dualPow`](../sig/UNIT_AUTOGRAD.md#val-dualpow) | `dual_qty * int -> dual_qty` |
| val | [`dualPrimal`](../sig/UNIT_AUTOGRAD.md#val-dualprimal) | `dual_qty -> Quantity.t` |
| val | [`dualRaw`](../sig/UNIT_AUTOGRAD.md#val-dualraw) | `dual_qty -> Dual.t` |
| val | [`dualScale`](../sig/UNIT_AUTOGRAD.md#val-dualscale) | `real * dual_qty -> dual_qty` |
| val | [`dualSin`](../sig/UNIT_AUTOGRAD.md#val-dualsin) | `dual_qty -> dual_qty` |
| val | [`dualSqrt`](../sig/UNIT_AUTOGRAD.md#val-dualsqrt) | `dual_qty -> dual_qty` |
| val | [`dualSub`](../sig/UNIT_AUTOGRAD.md#val-dualsub) | `dual_qty * dual_qty -> dual_qty` |
| val | [`dualVar`](../sig/UNIT_AUTOGRAD.md#val-dualvar) | `Quantity.t -> dual_qty` |
| val | [`gradTensor`](../sig/UNIT_AUTOGRAD.md#val-gradtensor) | `(var_qty -> var_qty) -> real UnitTensor.t -> {grad : real UnitTensor.t, loss : Quantity.t}` |
| val | [`hyperAdd`](../sig/UNIT_AUTOGRAD.md#val-hyperadd) | `hyper_qty * hyper_qty -> hyper_qty` |
| val | [`hyperConst`](../sig/UNIT_AUTOGRAD.md#val-hyperconst) | `Quantity.t -> hyper_qty` |
| val | [`hyperCos`](../sig/UNIT_AUTOGRAD.md#val-hypercos) | `hyper_qty -> hyper_qty` |
| val | [`hyperDiff2`](../sig/UNIT_AUTOGRAD.md#val-hyperdiff2) | `(hyper_qty * hyper_qty -> hyper_qty) -> Quantity.t * Quantity.t -> {d2fDxDy : Quantity.t, dfDx : Quantity.t, dfDy : Quantity.t, value : Quantity.t}` |
| val | [`hyperDiv`](../sig/UNIT_AUTOGRAD.md#val-hyperdiv) | `hyper_qty * hyper_qty -> hyper_qty` |
| val | [`hyperExp`](../sig/UNIT_AUTOGRAD.md#val-hyperexp) | `hyper_qty -> hyper_qty` |
| val | [`hyperLn`](../sig/UNIT_AUTOGRAD.md#val-hyperln) | `hyper_qty -> hyper_qty` |
| val | [`hyperMul`](../sig/UNIT_AUTOGRAD.md#val-hypermul) | `hyper_qty * hyper_qty -> hyper_qty` |
| val | [`hyperNeg`](../sig/UNIT_AUTOGRAD.md#val-hyperneg) | `hyper_qty -> hyper_qty` |
| val | [`hyperPow`](../sig/UNIT_AUTOGRAD.md#val-hyperpow) | `hyper_qty * int -> hyper_qty` |
| val | [`hyperScale`](../sig/UNIT_AUTOGRAD.md#val-hyperscale) | `real * hyper_qty -> hyper_qty` |
| val | [`hyperSin`](../sig/UNIT_AUTOGRAD.md#val-hypersin) | `hyper_qty -> hyper_qty` |
| val | [`hyperSqrt`](../sig/UNIT_AUTOGRAD.md#val-hypersqrt) | `hyper_qty -> hyper_qty` |
| val | [`hyperSub`](../sig/UNIT_AUTOGRAD.md#val-hypersub) | `hyper_qty * hyper_qty -> hyper_qty` |
| val | [`varAdd`](../sig/UNIT_AUTOGRAD.md#val-varadd) | `var_qty * var_qty -> var_qty` |
| val | [`varConst`](../sig/UNIT_AUTOGRAD.md#val-varconst) | `real UnitTensor.t -> var_qty` |
| val | [`varDiv`](../sig/UNIT_AUTOGRAD.md#val-vardiv) | `var_qty * var_qty -> var_qty` |
| val | [`varMatmul`](../sig/UNIT_AUTOGRAD.md#val-varmatmul) | `var_qty * var_qty -> var_qty` |
| val | [`varMul`](../sig/UNIT_AUTOGRAD.md#val-varmul) | `var_qty * var_qty -> var_qty` |
| val | [`varPrimal`](../sig/UNIT_AUTOGRAD.md#val-varprimal) | `var_qty -> real UnitTensor.t` |
| val | [`varSub`](../sig/UNIT_AUTOGRAD.md#val-varsub) | `var_qty * var_qty -> var_qty` |
| val | [`varSum`](../sig/UNIT_AUTOGRAD.md#val-varsum) | `var_qty -> var_qty` |
| val | [`varUnit`](../sig/UNIT_AUTOGRAD.md#val-varunit) | `var_qty -> Unit.t` |

---

<sub>Generated by runedoc from lib/units/tensor/unit\_autograd.sml; do not edit.</sub>
