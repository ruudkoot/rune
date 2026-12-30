# structure DiffEqPretty

[Differential and Integral Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **DiffEqPretty**

|  |  |
| --- | --- |
| Signature | [`DIFFEQ_PRETTY`](../sig/DIFFEQ_PRETTY.md) |
| Status | required |
| Members | 14 |
| Tests | not listed |
| Source | [lib/math/diffeq/diffeq\_pretty.sml](../../../../../lib/math/diffeq/diffeq_pretty.sml) |

## Synopsis

```sml
structure DiffEqPretty :> DIFFEQ_PRETTY
```

Pretty-printing layout documents and summaries for `lib/math/diffeq`.

## Members

What each means is on [`DIFFEQ_PRETTY`](../sig/DIFFEQ_PRETTY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`print_options`](../sig/DIFFEQ_PRETTY.md#type-print_options) | `{lineWidth : int, maxItems : int, precision : int}` |
| val | [`defaultOptions`](../sig/DIFFEQ_PRETTY.md#val-defaultoptions) | `print_options` |
| val | [`docBvp`](../sig/DIFFEQ_PRETTY.md#val-docbvp) | `print_options -> {eval : real -> RealVector.vector, evalDeriv : real -> RealVector.vector, maxResidual : real, meshIterations : int, method : string, newtonIterations : int, params : RealVector.vector, rmsResidual : real, status : Bvp.status, xs : RealVector.vector, ys : RealVector.vector vector} -> unit Pretty.doc` |
| val | [`docDae`](../sig/DIFFEQ_PRETTY.md#val-docdae) | `print_options -> {eval : real -> RealVector.vector, evalDeriv : real -> RealVector.vector, events : {index : int, name : string, t : real, y : RealVector.vector} vector, method : Dae.method, stats : {jacEvals : int, linearSolves : int, luDecomps : int, rhsEvals : int, stepsAccepted : int, stepsRejected : int}, status : Ivp.status, t0 : real, tEnd : real, ts : RealVector.vector, yps : RealVector.vector vector, ys : RealVector.vector vector} -> unit Pretty.doc` |
| val | [`docIntEq`](../sig/DIFFEQ_PRETTY.md#val-docinteq) | `print_options -> {converged : bool, eval : real -> real, maxResidual : real, method : string, nodes : int, xs : RealVector.vector, ys : RealVector.vector} -> unit Pretty.doc` |
| val | [`docIvp`](../sig/DIFFEQ_PRETTY.md#val-docivp) | `print_options -> {eval : real -> RealVector.vector, events : {index : int, name : string, t : real, y : RealVector.vector} vector, method : Ivp.method, stats : {jacEvals : int, linearSolves : int, luDecomps : int, rhsEvals : int, stepsAccepted : int, stepsRejected : int}, status : Ivp.status, t0 : real, tEnd : real, ts : RealVector.vector, ys : RealVector.vector vector} -> unit Pretty.doc` |
| val | [`docSlEigenpair`](../sig/DIFFEQ_PRETTY.md#val-docsleigenpair) | `print_options -> {converged : bool, estError : real, eval : real -> real, evalPyDeriv : real -> real, index : int, iterations : int, l2Norm : real, lambda : real, matchPoint : real, pyps : RealVector.vector, truncA : real, truncB : real, xs : RealVector.vector, ys : RealVector.vector} -> unit Pretty.doc` |
| val | [`docSlEigenvalue`](../sig/DIFFEQ_PRETTY.md#val-docsleigenvalue) | `print_options -> {converged : bool, estError : real, index : int, iterations : int, lambda : real, matchPoint : real, truncA : real, truncB : real} -> unit Pretty.doc` |
| val | [`toStringBvp`](../sig/DIFFEQ_PRETTY.md#val-tostringbvp) | `{eval : real -> RealVector.vector, evalDeriv : real -> RealVector.vector, maxResidual : real, meshIterations : int, method : string, newtonIterations : int, params : RealVector.vector, rmsResidual : real, status : Bvp.status, xs : RealVector.vector, ys : RealVector.vector vector} -> string` |
| val | [`toStringDae`](../sig/DIFFEQ_PRETTY.md#val-tostringdae) | `{eval : real -> RealVector.vector, evalDeriv : real -> RealVector.vector, events : {index : int, name : string, t : real, y : RealVector.vector} vector, method : Dae.method, stats : {jacEvals : int, linearSolves : int, luDecomps : int, rhsEvals : int, stepsAccepted : int, stepsRejected : int}, status : Ivp.status, t0 : real, tEnd : real, ts : RealVector.vector, yps : RealVector.vector vector, ys : RealVector.vector vector} -> string` |
| val | [`toStringIntEq`](../sig/DIFFEQ_PRETTY.md#val-tostringinteq) | `{converged : bool, eval : real -> real, maxResidual : real, method : string, nodes : int, xs : RealVector.vector, ys : RealVector.vector} -> string` |
| val | [`toStringIvp`](../sig/DIFFEQ_PRETTY.md#val-tostringivp) | `{eval : real -> RealVector.vector, events : {index : int, name : string, t : real, y : RealVector.vector} vector, method : Ivp.method, stats : {jacEvals : int, linearSolves : int, luDecomps : int, rhsEvals : int, stepsAccepted : int, stepsRejected : int}, status : Ivp.status, t0 : real, tEnd : real, ts : RealVector.vector, ys : RealVector.vector vector} -> string` |
| val | [`toStringSlEigenpair`](../sig/DIFFEQ_PRETTY.md#val-tostringsleigenpair) | `{converged : bool, estError : real, eval : real -> real, evalPyDeriv : real -> real, index : int, iterations : int, l2Norm : real, lambda : real, matchPoint : real, pyps : RealVector.vector, truncA : real, truncB : real, xs : RealVector.vector, ys : RealVector.vector} -> string` |
| val | [`toStringSlEigenvalue`](../sig/DIFFEQ_PRETTY.md#val-tostringsleigenvalue) | `{converged : bool, estError : real, index : int, iterations : int, lambda : real, matchPoint : real, truncA : real, truncB : real} -> string` |

---

<sub>Generated by runedoc from lib/math/diffeq/diffeq\_pretty.sml; do not edit.</sub>
