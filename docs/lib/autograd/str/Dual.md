# structure Dual

[Automatic Differentiation](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **Dual**

|  |  |
| --- | --- |
| Signature | [`DUAL`](../sig/DUAL.md) |
| Status | required |
| Members | 76 |
| Tests | not listed |
| Source | [lib/autograd/dual.sml](../../../../lib/autograd/dual.sml) |

## Synopsis

```sml
structure Dual :> DUAL
```

First-order dual numbers ([`t`](../sig/DUAL.md#type-t)) and second-order hyper-dual numbers ([`hyper`](../sig/DUAL.md#type-hyper))
for exact forward-mode scalar differentiation.

## Members

What each means is on [`DUAL`](../sig/DUAL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`hyper`](../sig/DUAL.md#type-hyper) | *a type of its own* |
| type | [`t`](../sig/DUAL.md#type-t) | *a type of its own* |
| val | [`abs`](../sig/DUAL.md#val-abs) | `t -> t` |
| val | [`acos`](../sig/DUAL.md#val-acos) | `t -> t` |
| val | [`add`](../sig/DUAL.md#val-add) | `t * t -> t` |
| val | [`asin`](../sig/DUAL.md#val-asin) | `t -> t` |
| val | [`atan`](../sig/DUAL.md#val-atan) | `t -> t` |
| val | [`atan2`](../sig/DUAL.md#val-atan2) | `t * t -> t` |
| val | [`const`](../sig/DUAL.md#val-const) | `real -> t` |
| val | [`cos`](../sig/DUAL.md#val-cos) | `t -> t` |
| val | [`cosh`](../sig/DUAL.md#val-cosh) | `t -> t` |
| val | [`deriv`](../sig/DUAL.md#val-deriv) | `(t -> t) -> real -> real` |
| val | [`deriv2`](../sig/DUAL.md#val-deriv2) | `(hyper -> hyper) -> real -> real * real * real` |
| val | [`divOp`](../sig/DUAL.md#val-divop) | `t * t -> t` |
| val | [`erf`](../sig/DUAL.md#val-erf) | `t -> t` |
| val | [`exp`](../sig/DUAL.md#val-exp) | `t -> t` |
| val | [`expm1`](../sig/DUAL.md#val-expm1) | `t -> t` |
| val | [`gelu`](../sig/DUAL.md#val-gelu) | `t -> t` |
| val | [`gradScalar`](../sig/DUAL.md#val-gradscalar) | `(t list -> t) -> real list -> real list` |
| val | [`hyperAbs`](../sig/DUAL.md#val-hyperabs) | `hyper -> hyper` |
| val | [`hyperAcos`](../sig/DUAL.md#val-hyperacos) | `hyper -> hyper` |
| val | [`hyperAdd`](../sig/DUAL.md#val-hyperadd) | `hyper * hyper -> hyper` |
| val | [`hyperAsin`](../sig/DUAL.md#val-hyperasin) | `hyper -> hyper` |
| val | [`hyperAtan`](../sig/DUAL.md#val-hyperatan) | `hyper -> hyper` |
| val | [`hyperAtan2`](../sig/DUAL.md#val-hyperatan2) | `hyper * hyper -> hyper` |
| val | [`hyperConst`](../sig/DUAL.md#val-hyperconst) | `real -> hyper` |
| val | [`hyperCos`](../sig/DUAL.md#val-hypercos) | `hyper -> hyper` |
| val | [`hyperCosh`](../sig/DUAL.md#val-hypercosh) | `hyper -> hyper` |
| val | [`hyperD1`](../sig/DUAL.md#val-hyperd1) | `hyper -> real` |
| val | [`hyperD12`](../sig/DUAL.md#val-hyperd12) | `hyper -> real` |
| val | [`hyperD2`](../sig/DUAL.md#val-hyperd2) | `hyper -> real` |
| val | [`hyperDiv`](../sig/DUAL.md#val-hyperdiv) | `hyper * hyper -> hyper` |
| val | [`hyperErf`](../sig/DUAL.md#val-hypererf) | `hyper -> hyper` |
| val | [`hyperExp`](../sig/DUAL.md#val-hyperexp) | `hyper -> hyper` |
| val | [`hyperExpm1`](../sig/DUAL.md#val-hyperexpm1) | `hyper -> hyper` |
| val | [`hyperGelu`](../sig/DUAL.md#val-hypergelu) | `hyper -> hyper` |
| val | [`hyperLgamma`](../sig/DUAL.md#val-hyperlgamma) | `hyper -> hyper` |
| val | [`hyperLn`](../sig/DUAL.md#val-hyperln) | `hyper -> hyper` |
| val | [`hyperLog1p`](../sig/DUAL.md#val-hyperlog1p) | `hyper -> hyper` |
| val | [`hyperMake`](../sig/DUAL.md#val-hypermake) | `{d1 : real, d12 : real, d2 : real, primal : real} -> hyper` |
| val | [`hyperMul`](../sig/DUAL.md#val-hypermul) | `hyper * hyper -> hyper` |
| val | [`hyperNeg`](../sig/DUAL.md#val-hyperneg) | `hyper -> hyper` |
| val | [`hyperPow`](../sig/DUAL.md#val-hyperpow) | `hyper * hyper -> hyper` |
| val | [`hyperPowReal`](../sig/DUAL.md#val-hyperpowreal) | `hyper * real -> hyper` |
| val | [`hyperPrimal`](../sig/DUAL.md#val-hyperprimal) | `hyper -> real` |
| val | [`hyperScale`](../sig/DUAL.md#val-hyperscale) | `real * hyper -> hyper` |
| val | [`hyperSigmoid`](../sig/DUAL.md#val-hypersigmoid) | `hyper -> hyper` |
| val | [`hyperSin`](../sig/DUAL.md#val-hypersin) | `hyper -> hyper` |
| val | [`hyperSinh`](../sig/DUAL.md#val-hypersinh) | `hyper -> hyper` |
| val | [`hyperSoftplus`](../sig/DUAL.md#val-hypersoftplus) | `hyper -> hyper` |
| val | [`hyperSqrt`](../sig/DUAL.md#val-hypersqrt) | `hyper -> hyper` |
| val | [`hyperSub`](../sig/DUAL.md#val-hypersub) | `hyper * hyper -> hyper` |
| val | [`hyperTan`](../sig/DUAL.md#val-hypertan) | `hyper -> hyper` |
| val | [`hyperTanh`](../sig/DUAL.md#val-hypertanh) | `hyper -> hyper` |
| val | [`lgamma`](../sig/DUAL.md#val-lgamma) | `t -> t` |
| val | [`ln`](../sig/DUAL.md#val-ln) | `t -> t` |
| val | [`log1p`](../sig/DUAL.md#val-log1p) | `t -> t` |
| val | [`make`](../sig/DUAL.md#val-make) | `real * real -> t` |
| val | [`mixedPartial`](../sig/DUAL.md#val-mixedpartial) | `(hyper * hyper -> hyper) -> real * real -> real * real * real * real` |
| val | [`mul`](../sig/DUAL.md#val-mul) | `t * t -> t` |
| val | [`neg`](../sig/DUAL.md#val-neg) | `t -> t` |
| val | [`pow`](../sig/DUAL.md#val-pow) | `t * t -> t` |
| val | [`powReal`](../sig/DUAL.md#val-powreal) | `t * real -> t` |
| val | [`primal`](../sig/DUAL.md#val-primal) | `t -> real` |
| val | [`scale`](../sig/DUAL.md#val-scale) | `real * t -> t` |
| val | [`sigmoid`](../sig/DUAL.md#val-sigmoid) | `t -> t` |
| val | [`sin`](../sig/DUAL.md#val-sin) | `t -> t` |
| val | [`sinh`](../sig/DUAL.md#val-sinh) | `t -> t` |
| val | [`softplus`](../sig/DUAL.md#val-softplus) | `t -> t` |
| val | [`sqrt`](../sig/DUAL.md#val-sqrt) | `t -> t` |
| val | [`sub`](../sig/DUAL.md#val-sub) | `t * t -> t` |
| val | [`tan`](../sig/DUAL.md#val-tan) | `t -> t` |
| val | [`tangent`](../sig/DUAL.md#val-tangent) | `t -> real` |
| val | [`tanh`](../sig/DUAL.md#val-tanh) | `t -> t` |
| val | [`valueAndDeriv`](../sig/DUAL.md#val-valueandderiv) | `(t -> t) -> real -> real * real` |
| val | [`var`](../sig/DUAL.md#val-var) | `real -> t` |

---

<sub>Generated by runedoc from lib/autograd/dual.sml; do not edit.</sub>
