# structure NagD01

[NAG Compatibility: Special Functions, Roots, Series, Differentiation &amp; Quadrature](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagD01**

|  |  |
| --- | --- |
| Signature | [`NAG_D01`](../sig/NAG_D01.md) |
| Status | required |
| Members | 60 |
| Tests | not listed |
| Source | [lib/compat/nag/core/nag\_d01.sml](../../../../../lib/compat/nag/core/nag_d01.sml) |

## Synopsis

```sml
structure NagD01 :> NAG_D01
```

NAG Mark 31.1 Chapter D01 1D and multidimensional quadrature facade.

## Members

What each means is on [`NAG_D01`](../sig/NAG_D01.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bound`](../sig/NAG_D01.md#type-bound) | `Integrate.bound` |
| type | [`cubature_opts`](../sig/NAG_D01.md#type-cubature_opts) | `{absTol : real, maxEval : int, relTol : real}` |
| datatype | [`d01ra_input`](../sig/NAG_D01.md#type-d01ra_input) | `D01raStart` &#124; `D01raEval` |
| type | [`d01ra_state`](../sig/NAG_D01.md#type-d01ra_state) | *a type of its own* |
| datatype | [`d01ra_step`](../sig/NAG_D01.md#type-d01ra_step) | `D01raNeedEval` &#124; `D01raDone` |
| datatype | [`d01rk_input`](../sig/NAG_D01.md#type-d01rk_input) | `D01rkStart` &#124; `D01rkEval` |
| type | [`d01rk_state`](../sig/NAG_D01.md#type-d01rk_state) | *a type of its own* |
| datatype | [`d01rk_step`](../sig/NAG_D01.md#type-d01rk_step) | `D01rkNeedEval` &#124; `D01rkDone` |
| datatype | [`gauss_rule`](../sig/NAG_D01.md#type-gauss_rule) | `GaussLegendre` &#124; `GaussHermite` &#124; `GaussLaguerre` &#124; `GaussJacobi` &#124; `GaussChebyshev1` &#124; `GaussChebyshev2` &#124; `GaussLobatto` &#124; `GaussRadau` &#124; `ClenshawCurtis` |
| type | [`mc_result`](../sig/NAG_D01.md#type-mc_result) | `{absError : real, evaluations : int, rng : Random.gen, value : real}` |
| type | [`osc_weight`](../sig/NAG_D01.md#type-osc_weight) | `Integrate.osc_weight` |
| type | [`qmc_sequence`](../sig/NAG_D01.md#type-qmc_sequence) | `Qmc.sequence` |
| type | [`quad_opts`](../sig/NAG_D01.md#type-quad_opts) | `{absTol : real, maxSubdivisions : int, relTol : real}` |
| type | [`quad_result`](../sig/NAG_D01.md#type-quad_result) | `{absError : real, converged : bool, evaluations : int, value : real}` |
| type | [`sparse_rule`](../sig/NAG_D01.md#type-sparse_rule) | `Integrate.sparse_rule` |
| val | [`d01aj`](../sig/NAG_D01.md#val-d01aj) | `quad_opts -> (real -> real) * real * real -> quad_result` |
| val | [`d01ak`](../sig/NAG_D01.md#val-d01ak) | `quad_opts -> (real -> real) * real * real -> quad_result` |
| val | [`d01al`](../sig/NAG_D01.md#val-d01al) | `quad_opts -> (real -> real) * real * real * RealVector.vector -> quad_result` |
| val | [`d01am`](../sig/NAG_D01.md#val-d01am) | `quad_opts -> (real -> real) * Integrate.bound * Integrate.bound -> quad_result` |
| val | [`d01an`](../sig/NAG_D01.md#val-d01an) | `quad_opts -> {a : real, b : real, f : real -> real, omega : real, weight : Integrate.osc_weight} -> quad_result` |
| val | [`d01ap`](../sig/NAG_D01.md#val-d01ap) | `quad_opts -> {a : real, alpha : real, b : real, beta : real, f : real -> real, mu : int, nu : int} -> quad_result` |
| val | [`d01aq`](../sig/NAG_D01.md#val-d01aq) | `quad_opts -> {a : real, b : real, c : real, f : real -> real} -> quad_result` |
| val | [`d01da`](../sig/NAG_D01.md#val-d01da) | `quad_opts -> {f : real * real -> real, xMax : real, xMin : real, yMax : real -> real, yMin : real -> real} -> quad_result` |
| val | [`d01es`](../sig/NAG_D01.md#val-d01es) | `{f : RealVector.vector -> real, level : int, lower : RealVector.vector, maxEval : int, rule : Integrate.sparse_rule, upper : RealVector.vector} -> quad_result` |
| val | [`d01fc`](../sig/NAG_D01.md#val-d01fc) | `cubature_opts -> {f : RealVector.vector -> real, lower : RealVector.vector, upper : RealVector.vector} -> quad_result` |
| val | [`d01ga`](../sig/NAG_D01.md#val-d01ga) | `RealVector.vector * RealVector.vector -> {absError : real, value : real}` |
| val | [`d01gb`](../sig/NAG_D01.md#val-d01gb) | `{antithetic : bool, f : RealVector.vector -> real, lower : RealVector.vector, rng : Random.gen, samples : int, upper : RealVector.vector} -> mc_result` |
| val | [`d01ra`](../sig/NAG_D01.md#val-d01ra) | `d01ra_input -> d01ra_step` |
| val | [`d01raInit`](../sig/NAG_D01.md#val-d01rainit) | `quad_opts -> Integrate.bound * Integrate.bound -> d01ra_step` |
| val | [`d01raStep`](../sig/NAG_D01.md#val-d01rastep) | `d01ra_state * RealVector.vector -> d01ra_step` |
| val | [`d01rj`](../sig/NAG_D01.md#val-d01rj) | `quad_opts -> (real -> real) * Integrate.bound * Integrate.bound -> quad_result` |
| val | [`d01rk`](../sig/NAG_D01.md#val-d01rk) | `d01rk_input -> d01rk_step` |
| val | [`d01rkInit`](../sig/NAG_D01.md#val-d01rkinit) | `quad_opts -> Integrate.bound * Integrate.bound -> d01rk_step` |
| val | [`d01rkStep`](../sig/NAG_D01.md#val-d01rkstep) | `d01rk_state * real -> d01rk_step` |
| val | [`d01tb`](../sig/NAG_D01.md#val-d01tb) | `gauss_rule * int -> {nodes : RealVector.vector, weights : RealVector.vector}` |
| val | [`d01xb`](../sig/NAG_D01.md#val-d01xb) | `{f : RealVector.vector -> real, lower : RealVector.vector, rng : Random.gen, samples : int, sequence : Qmc.sequence, shifts : int, upper : RealVector.vector} -> mc_result` |
| val | [`defaultCubatureOpts`](../sig/NAG_D01.md#val-defaultcubatureopts) | `cubature_opts` |
| val | [`defaultQuadOpts`](../sig/NAG_D01.md#val-defaultquadopts) | `quad_opts` |
| val | [`nag_quad_1d_data`](../sig/NAG_D01.md#val-nag_quad_1d_data) | `RealVector.vector * RealVector.vector -> {absError : real, value : real}` |
| val | [`nag_quad_1d_fin_breakpts`](../sig/NAG_D01.md#val-nag_quad_1d_fin_breakpts) | `quad_opts -> (real -> real) * real * real * RealVector.vector -> quad_result` |
| val | [`nag_quad_1d_fin_gen`](../sig/NAG_D01.md#val-nag_quad_1d_fin_gen) | `quad_opts -> (real -> real) * real * real -> quad_result` |
| val | [`nag_quad_1d_fin_wt_alglog`](../sig/NAG_D01.md#val-nag_quad_1d_fin_wt_alglog) | `quad_opts -> {a : real, alpha : real, b : real, beta : real, f : real -> real, mu : int, nu : int} -> quad_result` |
| val | [`nag_quad_1d_fin_wt_cauchy`](../sig/NAG_D01.md#val-nag_quad_1d_fin_wt_cauchy) | `quad_opts -> {a : real, b : real, c : real, f : real -> real} -> quad_result` |
| val | [`nag_quad_1d_fin_wt_trig`](../sig/NAG_D01.md#val-nag_quad_1d_fin_wt_trig) | `quad_opts -> {a : real, b : real, f : real -> real, omega : real, weight : Integrate.osc_weight} -> quad_result` |
| val | [`nag_quad_1d_gen`](../sig/NAG_D01.md#val-nag_quad_1d_gen) | `quad_opts -> (real -> real) * Integrate.bound * Integrate.bound -> quad_result` |
| val | [`nag_quad_1d_gen_rcomm`](../sig/NAG_D01.md#val-nag_quad_1d_gen_rcomm) | `d01rk_input -> d01rk_step` |
| val | [`nag_quad_1d_gen_vec_multi_rcomm`](../sig/NAG_D01.md#val-nag_quad_1d_gen_vec_multi_rcomm) | `d01ra_input -> d01ra_step` |
| val | [`nag_quad_1d_inf`](../sig/NAG_D01.md#val-nag_quad_1d_inf) | `quad_opts -> (real -> real) * Integrate.bound * Integrate.bound -> quad_result` |
| val | [`nag_quad_1d_inf_wt_trig`](../sig/NAG_D01.md#val-nag_quad_1d_inf_wt_trig) | `quad_opts -> {a : real, f : real -> real, omega : real, weight : Integrate.osc_weight} -> quad_result` |
| val | [`nag_quad_1d_osc_gen`](../sig/NAG_D01.md#val-nag_quad_1d_osc_gen) | `quad_opts -> (real -> real) * real * real -> quad_result` |
| val | [`nag_quad_1d_simpson`](../sig/NAG_D01.md#val-nag_quad_1d_simpson) | `RealVector.vector * RealVector.vector -> real` |
| val | [`nag_quad_1d_tanh_sinh`](../sig/NAG_D01.md#val-nag_quad_1d_tanh_sinh) | `quad_opts -> (real -> real) * real * real -> quad_result` |
| val | [`nag_quad_1d_trapz`](../sig/NAG_D01.md#val-nag_quad_1d_trapz) | `RealVector.vector * RealVector.vector -> real` |
| val | [`nag_quad_2d_fin`](../sig/NAG_D01.md#val-nag_quad_2d_fin) | `quad_opts -> {f : real * real -> real, xMax : real, xMin : real, yMax : real -> real, yMin : real -> real} -> quad_result` |
| val | [`nag_quad_3d_fin`](../sig/NAG_D01.md#val-nag_quad_3d_fin) | `quad_opts -> {f : real * real * real -> real, xMax : real, xMin : real, yMax : real -> real, yMin : real -> real, zMax : real * real -> real, zMin : real * real -> real} -> quad_result` |
| val | [`nag_quad_gauss_weights`](../sig/NAG_D01.md#val-nag_quad_gauss_weights) | `gauss_rule * int -> {nodes : RealVector.vector, weights : RealVector.vector}` |
| val | [`nag_quad_md_adapt`](../sig/NAG_D01.md#val-nag_quad_md_adapt) | `cubature_opts -> {f : RealVector.vector -> real, lower : RealVector.vector, upper : RealVector.vector} -> quad_result` |
| val | [`nag_quad_md_mc`](../sig/NAG_D01.md#val-nag_quad_md_mc) | `{antithetic : bool, f : RealVector.vector -> real, lower : RealVector.vector, rng : Random.gen, samples : int, upper : RealVector.vector} -> mc_result` |
| val | [`nag_quad_md_qmc`](../sig/NAG_D01.md#val-nag_quad_md_qmc) | `{f : RealVector.vector -> real, lower : RealVector.vector, rng : Random.gen, samples : int, sequence : Qmc.sequence, shifts : int, upper : RealVector.vector} -> mc_result` |
| val | [`nag_quad_md_sgq_multi_vec`](../sig/NAG_D01.md#val-nag_quad_md_sgq_multi_vec) | `{f : RealVector.vector -> real, level : int, lower : RealVector.vector, maxEval : int, rule : Integrate.sparse_rule, upper : RealVector.vector} -> quad_result` |

---

<sub>Generated by runedoc from lib/compat/nag/core/nag\_d01.sml; do not edit.</sub>
