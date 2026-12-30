# structure NagC05

[NAG Compatibility: Special Functions, Roots, Series, Differentiation &amp; Quadrature](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagC05**

|  |  |
| --- | --- |
| Signature | [`NAG_C05`](../sig/NAG_C05.md) |
| Status | required |
| Members | 36 |
| Tests | not listed |
| Source | [lib/compat/nag/core/nag\_c05.sml](../../../../../lib/compat/nag/core/nag_c05.sml) |

## Synopsis

```sml
structure NagC05 :> NAG_C05
```

NAG Mark 31.1 Chapter C05 transcendental roots and nonlinear systems facade.

## Members

What each means is on [`NAG_C05`](../sig/NAG_C05.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`anderson_kind`](../sig/NAG_C05.md#type-anderson_kind) | `RootFind.anderson_kind` |
| type | [`bracket_result`](../sig/NAG_C05.md#type-bracket_result) | `{a : real, b : real, fa : real, fb : real}` |
| type | [`broyden_kind`](../sig/NAG_C05.md#type-broyden_kind) | `RootFind.broyden_kind` |
| datatype | [`c05az_input`](../sig/NAG_C05.md#type-c05az_input) | `C05azStart` &#124; `C05azEval` |
| type | [`c05az_state`](../sig/NAG_C05.md#type-c05az_state) | *a type of its own* |
| datatype | [`c05az_step`](../sig/NAG_C05.md#type-c05az_step) | `C05azNeedEval` &#124; `C05azDone` |
| datatype | [`lambert_branch`](../sig/NAG_C05.md#type-lambert_branch) | `PrincipalBranch` &#124; `LowerBranch` |
| type | [`root_result`](../sig/NAG_C05.md#type-root_result) | `{converged : bool, iterations : int, root : real, value : real}` |
| type | [`sys_result`](../sig/NAG_C05.md#type-sys_result) | `{converged : bool, evaluations : int, iterations : int, residual : RealVector.vector, residualNorm : real, x : RealVector.vector}` |
| val | [`c05ay`](../sig/NAG_C05.md#val-c05ay) | `{a : real, b : real, f : real -> real, maxIter : int, tol : real} -> root_result` |
| val | [`c05az`](../sig/NAG_C05.md#val-c05az) | `c05az_input -> c05az_step` |
| val | [`c05azInit`](../sig/NAG_C05.md#val-c05azinit) | `{a : real, b : real, maxIter : int, tol : real} -> c05az_step` |
| val | [`c05azStep`](../sig/NAG_C05.md#val-c05azstep) | `c05az_state * real -> c05az_step` |
| val | [`c05ba`](../sig/NAG_C05.md#val-c05ba) | `lambert_branch * real -> real` |
| val | [`c05bb`](../sig/NAG_C05.md#val-c05bb) | `int * {im : real, re : real} -> {im : real, re : real}` |
| val | [`c05qb`](../sig/NAG_C05.md#val-c05qb) | `{f : RealVector.vector -> RealVector.vector, tol : real, x0 : RealVector.vector} -> sys_result` |
| val | [`c05qc`](../sig/NAG_C05.md#val-c05qc) | `{f : RealVector.vector -> RealVector.vector, maxEval : int, tol : real, x0 : RealVector.vector} -> sys_result` |
| val | [`c05rb`](../sig/NAG_C05.md#val-c05rb) | `{f : RealVector.vector -> RealVector.vector, jac : RealVector.vector -> RealVector.vector vector, tol : real, x0 : RealVector.vector} -> sys_result` |
| val | [`c05rc`](../sig/NAG_C05.md#val-c05rc) | `{f : RealVector.vector -> RealVector.vector, jac : RealVector.vector -> RealVector.vector vector, maxEval : int, tol : real, x0 : RealVector.vector} -> sys_result` |
| val | [`nag_fixed_point_anderson`](../sig/NAG_C05.md#val-nag_fixed_point_anderson) | `{beta : real, g : RealVector.vector -> RealVector.vector, kind : RootFind.anderson_kind, m : int, maxIter : int, tol : real, x0 : RealVector.vector} -> sys_result` |
| val | [`nag_lambert_w`](../sig/NAG_C05.md#val-nag_lambert_w) | `lambert_branch * real -> real` |
| val | [`nag_lambert_w0`](../sig/NAG_C05.md#val-nag_lambert_w0) | `real -> real` |
| val | [`nag_lambert_w_complex`](../sig/NAG_C05.md#val-nag_lambert_w_complex) | `int * {im : real, re : real} -> {im : real, re : real}` |
| val | [`nag_lambert_wm1`](../sig/NAG_C05.md#val-nag_lambert_wm1) | `real -> real` |
| val | [`nag_zero_bracket`](../sig/NAG_C05.md#val-nag_zero_bracket) | `{a : real, b : real, f : real -> real, factor : real, maxIter : int} -> bracket_result option` |
| val | [`nag_zero_cont_func_bd_1`](../sig/NAG_C05.md#val-nag_zero_cont_func_bd_1) | `{a : real, b : real, f : real -> real, maxIter : int, tol : real} -> root_result` |
| val | [`nag_zero_cont_func_bd_rcomm`](../sig/NAG_C05.md#val-nag_zero_cont_func_bd_rcomm) | `c05az_input -> c05az_step` |
| val | [`nag_zero_cont_func_halley`](../sig/NAG_C05.md#val-nag_zero_cont_func_halley) | `{absTol : real, bracket : (real * real) option, d2f : real -> real, df : real -> real, f : real -> real, maxIter : int, relTol : real, x0 : real} -> root_result` |
| val | [`nag_zero_cont_func_newton`](../sig/NAG_C05.md#val-nag_zero_cont_func_newton) | `{absTol : real, bracket : (real * real) option, df : real -> real, f : real -> real, maxIter : int, relTol : real, x0 : real} -> root_result` |
| val | [`nag_zero_cont_func_toms748`](../sig/NAG_C05.md#val-nag_zero_cont_func_toms748) | `{a : real, absTol : real, b : real, f : real -> real, maxIter : int, relTol : real} -> root_result` |
| val | [`nag_zero_nonlin_eqns_broyden`](../sig/NAG_C05.md#val-nag_zero_nonlin_eqns_broyden) | `{f : RealVector.vector -> RealVector.vector, kind : RootFind.broyden_kind, maxIter : int, tol : real, x0 : RealVector.vector} -> sys_result` |
| val | [`nag_zero_nonlin_eqns_hybrd`](../sig/NAG_C05.md#val-nag_zero_nonlin_eqns_hybrd) | `{f : RealVector.vector -> RealVector.vector, maxEval : int, tol : real, x0 : RealVector.vector} -> sys_result` |
| val | [`nag_zero_nonlin_eqns_hybrd_easy`](../sig/NAG_C05.md#val-nag_zero_nonlin_eqns_hybrd_easy) | `{f : RealVector.vector -> RealVector.vector, tol : real, x0 : RealVector.vector} -> sys_result` |
| val | [`nag_zero_nonlin_eqns_hybrj`](../sig/NAG_C05.md#val-nag_zero_nonlin_eqns_hybrj) | `{f : RealVector.vector -> RealVector.vector, jac : RealVector.vector -> RealVector.vector vector, maxEval : int, tol : real, x0 : RealVector.vector} -> sys_result` |
| val | [`nag_zero_nonlin_eqns_hybrj_easy`](../sig/NAG_C05.md#val-nag_zero_nonlin_eqns_hybrj_easy) | `{f : RealVector.vector -> RealVector.vector, jac : RealVector.vector -> RealVector.vector vector, tol : real, x0 : RealVector.vector} -> sys_result` |
| val | [`nag_zero_nonlin_eqns_newton`](../sig/NAG_C05.md#val-nag_zero_nonlin_eqns_newton) | `{f : RealVector.vector -> RealVector.vector, jac : (RealVector.vector -> RealVector.vector vector) option, maxIter : int, tol : real, x0 : RealVector.vector} -> sys_result` |

---

<sub>Generated by runedoc from lib/compat/nag/core/nag\_c05.sml; do not edit.</sub>
