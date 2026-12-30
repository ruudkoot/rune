# structure Sheaf

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Sheaf**

|  |  |
| --- | --- |
| Signature | [`SHEAF`](../sig/SHEAF.md) |
| Status | required |
| Members | 36 |
| Tests | not listed |
| Source | [lib/math/scheme/sheaf.sml](../../../../../lib/math/scheme/sheaf.sml) |

## Synopsis

```sml
structure Sheaf :> SHEAF where type 'a scheme = 'a Scheme.scheme where type 'a ideal = 'a PolyIdeal.ideal where type 'a pmodule = 'a PModule.pmodule
```

## Members

What each means is on [`SHEAF`](../sig/SHEAF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/SHEAF.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAmbientDim : int, maxBasisSize : int, maxBlowupSteps : int, maxDegree : int, maxFanCones : int, maxPoints : int, maxPrecisionBits : int, maxQuadratureNodes : int, maxTwistRange : int}` |
| type | [`cohomology_table`](../sig/SHEAF.md#type-cohomology_table) | `{entries : int vector vector, maxDegree : int, maxTwist : int, minTwist : int}` |
| type | [`ideal`](../sig/SHEAF.md#type-ideal) | `'a PolyIdeal.ideal` |
| type | [`pmodule`](../sig/SHEAF.md#type-pmodule) | `'a PModule.pmodule` |
| type | [`scheme`](../sig/SHEAF.md#type-scheme) | `'a Scheme.scheme` |
| type | [`sheaf`](../sig/SHEAF.md#type-sheaf) | *a type of its own* |
| type | [`sheaf_hom_space`](../sig/SHEAF.md#type-sheaf_hom_space) | `{basis : 'a PModule.pmodule vector, dim : int, source : 'a sheaf, target : 'a sheaf}` |
| val | [`canonicalSheaf`](../sig/SHEAF.md#val-canonicalsheaf) | `budget -> 'a Scheme.scheme -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`cohomologyDim`](../sig/SHEAF.md#val-cohomologydim) | `budget -> 'a sheaf * int * int -> (int, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`cohomologyTable`](../sig/SHEAF.md#val-cohomologytable) | `budget -> 'a sheaf * {maxTwist : int, minTwist : int} -> (cohomology_table, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`cotangentSheaf`](../sig/SHEAF.md#val-cotangentsheaf) | `budget -> 'a Scheme.scheme -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`create`](../sig/SHEAF.md#val-create) | `'a Scheme.scheme * 'a PModule.pmodule -> 'a sheaf` |
| val | [`directSum`](../sig/SHEAF.md#val-directsum) | `'a sheaf * 'a sheaf -> 'a sheaf` |
| val | [`divisorToSheaf`](../sig/SHEAF.md#val-divisortosheaf) | `budget -> 'a Scheme.scheme * ('a Scheme.scheme * int) list -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`dual`](../sig/SHEAF.md#val-dual) | `budget -> 'a sheaf -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`eulerCharacteristic`](../sig/SHEAF.md#val-eulercharacteristic) | `budget -> 'a sheaf * int -> (int, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`fullModule`](../sig/SHEAF.md#val-fullmodule) | `budget -> 'a sheaf -> ('a PModule.pmodule, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`globalHomSpace`](../sig/SHEAF.md#val-globalhomspace) | `budget -> 'a sheaf * 'a sheaf -> ('a sheaf_hom_space, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`globalSectionSubmodule`](../sig/SHEAF.md#val-globalsectionsubmodule) | `budget -> 'a sheaf -> ('a PModule.pmodule, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`globalSections`](../sig/SHEAF.md#val-globalsections) | `budget -> 'a sheaf * int -> ('a MPoly.mpoly vector list, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`hilbertPolynomial`](../sig/SHEAF.md#val-hilbertpolynomial) | `budget -> 'a sheaf -> (RatPoly.t, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`idealSheaf`](../sig/SHEAF.md#val-idealsheaf) | `'a Scheme.scheme * 'a PolyIdeal.ideal -> 'a sheaf` |
| val | [`isArithmeticallyCohenMacaulay`](../sig/SHEAF.md#val-isarithmeticallycohenmacaulay) | `budget -> 'a sheaf -> (bool, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`isIsomorphic`](../sig/SHEAF.md#val-isisomorphic) | `budget -> 'a sheaf * 'a sheaf -> (bool, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`isLocallyFree`](../sig/SHEAF.md#val-islocallyfree) | `budget -> 'a sheaf -> (bool * int option, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`isSaturated`](../sig/SHEAF.md#val-issaturated) | `'a sheaf -> bool` |
| val | [`moduleOf`](../sig/SHEAF.md#val-moduleof) | `'a sheaf -> 'a PModule.pmodule` |
| val | [`restriction`](../sig/SHEAF.md#val-restriction) | `budget -> 'a sheaf * 'a Scheme.scheme -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`saturateSheaf`](../sig/SHEAF.md#val-saturatesheaf) | `budget -> 'a sheaf -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`schemeOf`](../sig/SHEAF.md#val-schemeof) | `'a sheaf -> 'a Scheme.scheme` |
| val | [`serreTwist`](../sig/SHEAF.md#val-serretwist) | `'a sheaf * int -> 'a sheaf` |
| val | [`sheafHom`](../sig/SHEAF.md#val-sheafhom) | `budget -> 'a sheaf * 'a sheaf -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`structureSheaf`](../sig/SHEAF.md#val-structuresheaf) | `'a Scheme.scheme -> 'a sheaf` |
| val | [`tangentSheaf`](../sig/SHEAF.md#val-tangentsheaf) | `budget -> 'a Scheme.scheme -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`tensorProduct`](../sig/SHEAF.md#val-tensorproduct) | `budget -> 'a sheaf * 'a sheaf -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`twistingSheaf`](../sig/SHEAF.md#val-twistingsheaf) | `'a Scheme.scheme * int -> 'a sheaf` |

---

<sub>Generated by runedoc from lib/math/scheme/sheaf.sml; do not edit.</sub>
