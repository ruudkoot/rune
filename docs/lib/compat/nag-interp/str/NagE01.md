# structure NagE01

[NAG Compatibility: Interpolation &amp; Curve/Surface Fitting (E01-E02)](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagE01**

|  |  |
| --- | --- |
| Signature | [`NAG_E01`](../sig/NAG_E01.md) |
| Status | required |
| Members | 32 |
| Tests | not listed |
| Source | [lib/compat/nag/interp/nag\_e01.sml](../../../../../lib/compat/nag/interp/nag_e01.sml) |

## Synopsis

```sml
structure NagE01 :> NAG_E01
```

NAG Mark 31.1 Chapter E01 interpolation compatibility facade.

## Members

What each means is on [`NAG_E01`](../sig/NAG_E01.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`e01ae`](../sig/NAG_E01.md#val-e01ae) | `{nodes : {derivs : RealVector.vector, x : real} vector} -> Interp1d.t` |
| val | [`e01ba`](../sig/NAG_E01.md#val-e01ba) | `RealVector.vector * RealVector.vector -> Spline.t` |
| val | [`e01be`](../sig/NAG_E01.md#val-e01be) | `RealVector.vector * RealVector.vector -> Spline.t` |
| val | [`e01bf`](../sig/NAG_E01.md#val-e01bf) | `Spline.t * RealVector.vector -> RealVector.vector` |
| val | [`e01bg`](../sig/NAG_E01.md#val-e01bg) | `Spline.t * RealVector.vector -> {derivs : RealVector.vector, values : RealVector.vector}` |
| val | [`e01bh`](../sig/NAG_E01.md#val-e01bh) | `Spline.t * real * real -> real` |
| val | [`e01da`](../sig/NAG_E01.md#val-e01da) | `{xs : RealVector.vector, ys : RealVector.vector, zs : real Tensor.t} -> InterpGrid.t` |
| val | [`e01sa`](../sig/NAG_E01.md#val-e01sa) | `{fs : RealVector.vector, xs : RealVector.vector, ys : RealVector.vector} -> InterpScattered.t` |
| val | [`e01sb`](../sig/NAG_E01.md#val-e01sb) | `InterpScattered.t * real * real -> real` |
| val | [`e01sg`](../sig/NAG_E01.md#val-e01sg) | `{fs : RealVector.vector, nq : int option, nw : int option, xs : RealVector.vector, ys : RealVector.vector} -> InterpScattered.t` |
| val | [`e01sh`](../sig/NAG_E01.md#val-e01sh) | `InterpScattered.t * real * real -> {qx : real, qy : real, value : real}` |
| val | [`e01tg`](../sig/NAG_E01.md#val-e01tg) | `{fs : RealVector.vector, nq : int option, nw : int option, xs : RealVector.vector, ys : RealVector.vector, zs : RealVector.vector} -> InterpScattered.t` |
| val | [`e01th`](../sig/NAG_E01.md#val-e01th) | `InterpScattered.t * real * real * real -> {qx : real, qy : real, qz : real, value : real}` |
| val | [`e01zg`](../sig/NAG_E01.md#val-e01zg) | `{nq : int option, nw : int option, points : real Tensor.t, values : RealVector.vector} -> InterpScattered.t` |
| val | [`e01zh`](../sig/NAG_E01.md#val-e01zh) | `InterpScattered.t * RealVector.vector -> {grad : RealVector.vector, value : real}` |
| val | [`e01zm`](../sig/NAG_E01.md#val-e01zm) | `{kernel : InterpScattered.rbf_kernel, points : real Tensor.t, polyDegree : int option, smoothing : real, values : RealVector.vector} -> InterpScattered.t` |
| val | [`nag_1d_hermite_interp`](../sig/NAG_E01.md#val-nag_1d_hermite_interp) | `{nodes : {derivs : RealVector.vector, x : real} vector} -> Interp1d.t` |
| val | [`nag_1d_monotonic_deriv`](../sig/NAG_E01.md#val-nag_1d_monotonic_deriv) | `Spline.t * RealVector.vector -> {derivs : RealVector.vector, values : RealVector.vector}` |
| val | [`nag_1d_monotonic_eval`](../sig/NAG_E01.md#val-nag_1d_monotonic_eval) | `Spline.t * RealVector.vector -> RealVector.vector` |
| val | [`nag_1d_monotonic_interpolant`](../sig/NAG_E01.md#val-nag_1d_monotonic_interpolant) | `RealVector.vector * RealVector.vector -> Spline.t` |
| val | [`nag_1d_monotonic_intg`](../sig/NAG_E01.md#val-nag_1d_monotonic_intg) | `Spline.t * real * real -> real` |
| val | [`nag_1d_spline_interpolant`](../sig/NAG_E01.md#val-nag_1d_spline_interpolant) | `RealVector.vector * RealVector.vector -> Spline.t` |
| val | [`nag_2d_scat_eval`](../sig/NAG_E01.md#val-nag_2d_scat_eval) | `InterpScattered.t * real * real -> real` |
| val | [`nag_2d_scat_interpolant`](../sig/NAG_E01.md#val-nag_2d_scat_interpolant) | `{fs : RealVector.vector, xs : RealVector.vector, ys : RealVector.vector} -> InterpScattered.t` |
| val | [`nag_2d_shep_eval`](../sig/NAG_E01.md#val-nag_2d_shep_eval) | `InterpScattered.t * real * real -> {qx : real, qy : real, value : real}` |
| val | [`nag_2d_shep_interp`](../sig/NAG_E01.md#val-nag_2d_shep_interp) | `{fs : RealVector.vector, nq : int option, nw : int option, xs : RealVector.vector, ys : RealVector.vector} -> InterpScattered.t` |
| val | [`nag_2d_spline_interpolant`](../sig/NAG_E01.md#val-nag_2d_spline_interpolant) | `{xs : RealVector.vector, ys : RealVector.vector, zs : real Tensor.t} -> InterpGrid.t` |
| val | [`nag_3d_shep_eval`](../sig/NAG_E01.md#val-nag_3d_shep_eval) | `InterpScattered.t * real * real * real -> {qx : real, qy : real, qz : real, value : real}` |
| val | [`nag_3d_shep_interp`](../sig/NAG_E01.md#val-nag_3d_shep_interp) | `{fs : RealVector.vector, nq : int option, nw : int option, xs : RealVector.vector, ys : RealVector.vector, zs : RealVector.vector} -> InterpScattered.t` |
| val | [`nag_nd_rbf_interp`](../sig/NAG_E01.md#val-nag_nd_rbf_interp) | `{kernel : InterpScattered.rbf_kernel, points : real Tensor.t, polyDegree : int option, smoothing : real, values : RealVector.vector} -> InterpScattered.t` |
| val | [`nag_nd_shep_eval`](../sig/NAG_E01.md#val-nag_nd_shep_eval) | `InterpScattered.t * RealVector.vector -> {grad : RealVector.vector, value : real}` |
| val | [`nag_nd_shep_interp`](../sig/NAG_E01.md#val-nag_nd_shep_interp) | `{nq : int option, nw : int option, points : real Tensor.t, values : RealVector.vector} -> InterpScattered.t` |

---

<sub>Generated by runedoc from lib/compat/nag/interp/nag\_e01.sml; do not edit.</sub>
