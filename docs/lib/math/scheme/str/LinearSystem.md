# structure LinearSystem

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **LinearSystem**

|  |  |
| --- | --- |
| Signature | [`LINEAR_SYSTEM`](../sig/LINEAR_SYSTEM.md) |
| Status | required |
| Members | 34 |
| Tests | not listed |
| Source | [lib/math/scheme/linear\_system.sml](../../../../../lib/math/scheme/linear_system.sml) |

## Synopsis

```sml
structure LinearSystem :> LINEAR_SYSTEM where type 'a ambient = 'a Scheme.ambient where type 'a scheme = 'a Scheme.scheme where type 'a scheme_map = 'a SchemeMap.scheme_map
```

## Members

What each means is on [`LINEAR_SYSTEM`](../sig/LINEAR_SYSTEM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`ambient`](../sig/LINEAR_SYSTEM.md#type-ambient) | `'a Scheme.ambient` |
| type | [`budget`](../sig/LINEAR_SYSTEM.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAmbientDim : int, maxBasisSize : int, maxBlowupSteps : int, maxDegree : int, maxFanCones : int, maxPoints : int, maxPrecisionBits : int, maxQuadratureNodes : int, maxTwistRange : int}` |
| type | [`linear_system`](../sig/LINEAR_SYSTEM.md#type-linear_system) | *a type of its own* |
| type | [`scheme`](../sig/LINEAR_SYSTEM.md#type-scheme) | `'a Scheme.scheme` |
| type | [`scheme_map`](../sig/LINEAR_SYSTEM.md#type-scheme_map) | `'a SchemeMap.scheme_map` |
| val | [`ambientOf`](../sig/LINEAR_SYSTEM.md#val-ambientof) | `'a linear_system -> 'a Scheme.ambient` |
| val | [`baseComponents`](../sig/LINEAR_SYSTEM.md#val-basecomponents) | `budget -> ('a vector -> 'a * ('a vector * int) list) -> 'a linear_system -> ('a Scheme.scheme list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`baseLocus`](../sig/LINEAR_SYSTEM.md#val-baselocus) | `budget -> 'a linear_system -> ('a Scheme.scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`baseScheme`](../sig/LINEAR_SYSTEM.md#val-basescheme) | `'a linear_system -> 'a Scheme.scheme` |
| val | [`complement`](../sig/LINEAR_SYSTEM.md#val-complement) | `'a linear_system * 'a linear_system -> 'a linear_system` |
| val | [`complete`](../sig/LINEAR_SYSTEM.md#val-complete) | `'a Scheme.ambient * int -> 'a linear_system` |
| val | [`completeMultiDegree`](../sig/LINEAR_SYSTEM.md#val-completemultidegree) | `'a Scheme.ambient * int vector -> 'a linear_system` |
| val | [`completeWithBudget`](../sig/LINEAR_SYSTEM.md#val-completewithbudget) | `budget -> 'a Scheme.ambient * int -> 'a linear_system` |
| val | [`containingScheme`](../sig/LINEAR_SYSTEM.md#val-containingscheme) | `budget -> 'a linear_system * 'a Scheme.scheme -> ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`containsSection`](../sig/LINEAR_SYSTEM.md#val-containssection) | `'a linear_system * 'a MPoly.mpoly -> bool` |
| val | [`definingMap`](../sig/LINEAR_SYSTEM.md#val-definingmap) | `'a linear_system * 'a Scheme.scheme -> 'a SchemeMap.scheme_map` |
| val | [`degree`](../sig/LINEAR_SYSTEM.md#val-degree) | `'a linear_system -> int` |
| val | [`dimension`](../sig/LINEAR_SYSTEM.md#val-dimension) | `'a linear_system -> int` |
| val | [`equal`](../sig/LINEAR_SYSTEM.md#val-equal) | `'a linear_system * 'a linear_system -> bool` |
| val | [`fromScheme`](../sig/LINEAR_SYSTEM.md#val-fromscheme) | `budget -> 'a Scheme.ambient * int * 'a Scheme.scheme -> ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`fromSections`](../sig/LINEAR_SYSTEM.md#val-fromsections) | `'a Scheme.ambient * 'a MPoly.mpoly list -> 'a linear_system` |
| val | [`imageOfMap`](../sig/LINEAR_SYSTEM.md#val-imageofmap) | `budget -> 'a linear_system * 'a Scheme.scheme -> ('a Scheme.scheme * 'a SchemeMap.scheme_map, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`intersection`](../sig/LINEAR_SYSTEM.md#val-intersection) | `'a linear_system * 'a linear_system -> 'a linear_system` |
| val | [`isBasePointFree`](../sig/LINEAR_SYSTEM.md#val-isbasepointfree) | `budget -> 'a linear_system -> bool` |
| val | [`isEmpty`](../sig/LINEAR_SYSTEM.md#val-isempty) | `'a linear_system -> bool` |
| val | [`multiDegree`](../sig/LINEAR_SYSTEM.md#val-multidegree) | `'a linear_system -> int vector` |
| val | [`reduction`](../sig/LINEAR_SYSTEM.md#val-reduction) | `budget -> 'a linear_system * 'a Scheme.scheme -> ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`sections`](../sig/LINEAR_SYSTEM.md#val-sections) | `'a linear_system -> 'a MPoly.mpoly vector` |
| val | [`subsystem`](../sig/LINEAR_SYSTEM.md#val-subsystem) | `'a linear_system * 'a MPoly.mpoly list -> 'a linear_system` |
| val | [`sum`](../sig/LINEAR_SYSTEM.md#val-sum) | `'a linear_system * 'a linear_system -> 'a linear_system` |
| val | [`throughPoints`](../sig/LINEAR_SYSTEM.md#val-throughpoints) | `'a linear_system * 'a vector list -> 'a linear_system` |
| val | [`throughPointsWithMult`](../sig/LINEAR_SYSTEM.md#val-throughpointswithmult) | `'a linear_system * ('a vector * int) list -> 'a linear_system` |
| val | [`traceOnScheme`](../sig/LINEAR_SYSTEM.md#val-traceonscheme) | `budget -> 'a linear_system * 'a Scheme.scheme -> ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`vectorSpaceDim`](../sig/LINEAR_SYSTEM.md#val-vectorspacedim) | `'a linear_system -> int` |

---

<sub>Generated by runedoc from lib/math/scheme/linear\_system.sml; do not edit.</sub>
