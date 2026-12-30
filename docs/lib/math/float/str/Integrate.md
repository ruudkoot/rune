# structure Integrate

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Integrate**

|  |  |
| --- | --- |
| Signature | [`INTEGRATE`](../sig/INTEGRATE.md) |
| Status | required |
| Members | 34 |
| Tests | not listed |
| Source | [lib/math/float/integrate.sml](../../../../../lib/math/float/integrate.sml) |

## Synopsis

```sml
structure Integrate :> INTEGRATE
```

1D QUADPACK adaptive quadrature (QAGS, QAGI, QAGP, QAWO, QAWF, QAWC, QAWS),
Golub-Welsch Gaussian/Clenshaw-Curtis/tanh-sinh and tabular rules (trapz,
simpson, Gill-Miller d01ga), iterated 2D/3D quadrature, Genz-Malik degree-7
adaptive cubature (d01fc), Smolyak sparse grids (d01es), and explicit-RNG
Monte Carlo / QMC integration (d01gb, d01xb).

## Members

What each means is on [`INTEGRATE`](../sig/INTEGRATE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`bound`](../sig/INTEGRATE.md#type-bound) | `Finite` &#124; `NegInf` &#124; `PosInf` |
| type | [`cubature_opts`](../sig/INTEGRATE.md#type-cubature_opts) | `{absTol : real, maxEval : int, relTol : real}` |
| type | [`mc_result`](../sig/INTEGRATE.md#type-mc_result) | `{absError : real, evaluations : int, rng : Random.gen, value : real}` |
| datatype | [`osc_weight`](../sig/INTEGRATE.md#type-osc_weight) | `CosWeight` &#124; `SinWeight` |
| type | [`quad_opts`](../sig/INTEGRATE.md#type-quad_opts) | `{absTol : real, maxSubdivisions : int, relTol : real}` |
| type | [`quad_result`](../sig/INTEGRATE.md#type-quad_result) | `{absError : real, converged : bool, evaluations : int, value : real}` |
| datatype | [`sparse_rule`](../sig/INTEGRATE.md#type-sparse_rule) | `NestedClenshawCurtis` &#124; `KronrodPatterson` |
| val | [`clenshawCurtis`](../sig/INTEGRATE.md#val-clenshawcurtis) | `int -> {nodes : RealVector.vector, weights : RealVector.vector}` |
| val | [`cubature`](../sig/INTEGRATE.md#val-cubature) | `cubature_opts -> {f : RealVector.vector -> real, lower : RealVector.vector, upper : RealVector.vector} -> quad_result` |
| val | [`dblQuad`](../sig/INTEGRATE.md#val-dblquad) | `quad_opts -> {f : real * real -> real, xMax : real, xMin : real, yMax : real -> real, yMin : real -> real} -> quad_result` |
| val | [`defaultCubatureOpts`](../sig/INTEGRATE.md#val-defaultcubatureopts) | `cubature_opts` |
| val | [`defaultQuadOpts`](../sig/INTEGRATE.md#val-defaultquadopts) | `quad_opts` |
| val | [`gaussChebyshev1`](../sig/INTEGRATE.md#val-gausschebyshev1) | `int -> {nodes : RealVector.vector, weights : RealVector.vector}` |
| val | [`gaussChebyshev2`](../sig/INTEGRATE.md#val-gausschebyshev2) | `int -> {nodes : RealVector.vector, weights : RealVector.vector}` |
| val | [`gaussHermite`](../sig/INTEGRATE.md#val-gausshermite) | `int -> {nodes : RealVector.vector, weights : RealVector.vector}` |
| val | [`gaussJacobi`](../sig/INTEGRATE.md#val-gaussjacobi) | `int * real * real -> {nodes : RealVector.vector, weights : RealVector.vector}` |
| val | [`gaussLaguerre`](../sig/INTEGRATE.md#val-gausslaguerre) | `int * real -> {nodes : RealVector.vector, weights : RealVector.vector}` |
| val | [`gaussLegendre`](../sig/INTEGRATE.md#val-gausslegendre) | `int -> {nodes : RealVector.vector, weights : RealVector.vector}` |
| val | [`gaussLobatto`](../sig/INTEGRATE.md#val-gausslobatto) | `int -> {nodes : RealVector.vector, weights : RealVector.vector}` |
| val | [`gaussRadau`](../sig/INTEGRATE.md#val-gaussradau) | `int -> {nodes : RealVector.vector, weights : RealVector.vector}` |
| val | [`gillMiller`](../sig/INTEGRATE.md#val-gillmiller) | `RealVector.vector * RealVector.vector -> {absError : real, value : real}` |
| val | [`quad`](../sig/INTEGRATE.md#val-quad) | `quad_opts -> (real -> real) * bound * bound -> quad_result` |
| val | [`quadAlgLog`](../sig/INTEGRATE.md#val-quadalglog) | `quad_opts -> {a : real, alpha : real, b : real, beta : real, f : real -> real, mu : int, nu : int} -> quad_result` |
| val | [`quadCauchy`](../sig/INTEGRATE.md#val-quadcauchy) | `quad_opts -> {a : real, b : real, c : real, f : real -> real} -> quad_result` |
| val | [`quadFourier`](../sig/INTEGRATE.md#val-quadfourier) | `quad_opts -> {a : real, f : real -> real, omega : real, weight : osc_weight} -> quad_result` |
| val | [`quadMc`](../sig/INTEGRATE.md#val-quadmc) | `{antithetic : bool, f : RealVector.vector -> real, lower : RealVector.vector, rng : Random.gen, samples : int, upper : RealVector.vector} -> mc_result` |
| val | [`quadOsc`](../sig/INTEGRATE.md#val-quadosc) | `quad_opts -> {a : real, b : real, f : real -> real, omega : real, weight : osc_weight} -> quad_result` |
| val | [`quadPoints`](../sig/INTEGRATE.md#val-quadpoints) | `quad_opts -> (real -> real) * real * real * RealVector.vector -> quad_result` |
| val | [`quadQmc`](../sig/INTEGRATE.md#val-quadqmc) | `{f : RealVector.vector -> real, lower : RealVector.vector, rng : Random.gen, samples : int, sequence : Qmc.sequence, shifts : int, upper : RealVector.vector} -> mc_result` |
| val | [`simpson`](../sig/INTEGRATE.md#val-simpson) | `RealVector.vector * RealVector.vector -> real` |
| val | [`sparseGrid`](../sig/INTEGRATE.md#val-sparsegrid) | `{f : RealVector.vector -> real, level : int, lower : RealVector.vector, maxEval : int, rule : sparse_rule, upper : RealVector.vector} -> quad_result` |
| val | [`tanhSinh`](../sig/INTEGRATE.md#val-tanhsinh) | `quad_opts -> (real -> real) * real * real -> quad_result` |
| val | [`tplQuad`](../sig/INTEGRATE.md#val-tplquad) | `quad_opts -> {f : real * real * real -> real, xMax : real, xMin : real, yMax : real -> real, yMin : real -> real, zMax : real * real -> real, zMin : real * real -> real} -> quad_result` |
| val | [`trapz`](../sig/INTEGRATE.md#val-trapz) | `RealVector.vector * RealVector.vector -> real` |

---

<sub>Generated by runedoc from lib/math/float/integrate.sml; do not edit.</sub>
