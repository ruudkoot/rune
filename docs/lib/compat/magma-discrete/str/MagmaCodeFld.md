# structure MagmaCodeFld

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaCodeFld**

|  |  |
| --- | --- |
| Signature | [`MAGMA_CODE_FLD`](../sig/MAGMA_CODE_FLD.md) |
| Status | required |
| Members | 81 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../../lib/compat/magma/discrete/magma_code_lp.sml) |

## Synopsis

```sml
structure MagmaCodeFld :> MAGMA_CODE_FLD where type code = LinCode.t
```

Magma V2.30 typed compatibility facades for Linear Codes over Finite Fields
(`H165`), Algebraic-Geometric Codes (`H166`), LDPC Codes (`H167`), Linear
Codes over Finite Rings (`H168`), Linear Codes over `Z_4` (`H169`), Additive
Codes (`H170`), Quantum Codes (`H171`), Pseudo-Random Bit Sequences
(`H172`), and Linear Programming (`H173`).

## Members

What each means is on [`MAGMA_CODE_FLD`](../sig/MAGMA_CODE_FLD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`aut_group`](../sig/MAGMA_CODE_FLD.md#type-aut_group) | `{generators : Perm.t list, orbits : int list list, order : IntInf.int}` |
| type | [`bklc_entry`](../sig/MAGMA_CODE_FLD.md#type-bklc_entry) | `{dMax : int, dMin : int, k : int, n : int, q : IntInf.int}` |
| type | [`bklc_hook`](../sig/MAGMA_CODE_FLD.md#type-bklc_hook) | `IntInf.int * int * int -> bklc_entry option` |
| type | [`budget`](../sig/MAGMA_CODE_FLD.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int}` |
| type | [`code`](../sig/MAGMA_CODE_FLD.md#type-code) | `LinCode.t` |
| type | [`codeword`](../sig/MAGMA_CODE_FLD.md#type-codeword) | `FiniteField.elt vector` |
| type | [`min_weight_partial`](../sig/MAGMA_CODE_FLD.md#type-min_weight_partial) | `{bestWitness : poly option, lowerBound : int, nodesVisited : int, upperBound : int}` |
| type | [`min_weight_result`](../sig/MAGMA_CODE_FLD.md#type-min_weight_result) | `{distance : int, witness : poly option}` |
| type | [`poly`](../sig/MAGMA_CODE_FLD.md#type-poly) | `FiniteField.elt vector` |
| type | [`standard_form`](../sig/MAGMA_CODE_FLD.md#type-standard_form) | `{code : LinCode.t, generator : poly vector, parityCheck : poly vector, perm : Perm.t}` |
| type | [`weight_dist`](../sig/MAGMA_CODE_FLD.md#type-weight_dist) | `(int * IntInf.int) list` |
| val | [`ApplyPermutation`](../sig/MAGMA_CODE_FLD.md#val-applypermutation) | `Perm.t * poly -> poly` |
| val | [`AutomorphismGroup`](../sig/MAGMA_CODE_FLD.md#val-automorphismgroup) | `budget -> LinCode.t -> aut_group` |
| val | [`BCHCode`](../sig/MAGMA_CODE_FLD.md#val-bchcode) | `{b : int, delta : int, field : FiniteField.field, length : int} -> LinCode.t` |
| val | [`BKLC`](../sig/MAGMA_CODE_FLD.md#val-bklc) | `bklc_hook option -> IntInf.int * int * int -> bklc_entry` |
| val | [`BaseField`](../sig/MAGMA_CODE_FLD.md#val-basefield) | `LinCode.t -> FiniteField.field` |
| val | [`Cardinality`](../sig/MAGMA_CODE_FLD.md#val-cardinality) | `LinCode.t -> IntInf.int` |
| val | [`ConstaCyclicCode`](../sig/MAGMA_CODE_FLD.md#val-constacycliccode) | `FiniteField.field * int * FiniteField.elt * poly -> LinCode.t` |
| val | [`CosetLeaders`](../sig/MAGMA_CODE_FLD.md#val-cosetleaders) | `budget -> LinCode.t -> (poly * poly) list` |
| val | [`CoveringRadius`](../sig/MAGMA_CODE_FLD.md#val-coveringradius) | `budget -> LinCode.t -> int` |
| val | [`CyclicCode`](../sig/MAGMA_CODE_FLD.md#val-cycliccode) | `FiniteField.field * int * poly -> LinCode.t` |
| val | [`DecodeBchRs`](../sig/MAGMA_CODE_FLD.md#val-decodebchrs) | `{alpha : FiniteField.elt, b : int, code : LinCode.t, extField : FiniteField.field, t : int} -> poly -> poly option` |
| val | [`DefaultBudget`](../sig/MAGMA_CODE_FLD.md#val-defaultbudget) | `budget` |
| val | [`Dimension`](../sig/MAGMA_CODE_FLD.md#val-dimension) | `LinCode.t -> int` |
| val | [`DirectSum`](../sig/MAGMA_CODE_FLD.md#val-directsum) | `LinCode.t * LinCode.t -> LinCode.t` |
| val | [`Distance`](../sig/MAGMA_CODE_FLD.md#val-distance) | `poly * poly -> int` |
| val | [`Dual`](../sig/MAGMA_CODE_FLD.md#val-dual) | `LinCode.t -> LinCode.t` |
| val | [`Encode`](../sig/MAGMA_CODE_FLD.md#val-encode) | `LinCode.t * poly -> poly` |
| val | [`Equal`](../sig/MAGMA_CODE_FLD.md#val-equal) | `LinCode.t * LinCode.t -> bool` |
| val | [`ExtendCode`](../sig/MAGMA_CODE_FLD.md#val-extendcode) | `LinCode.t -> LinCode.t` |
| val | [`GRSCode`](../sig/MAGMA_CODE_FLD.md#val-grscode) | `FiniteField.field * {dimension : int, evalPoints : poly, multipliers : poly} -> LinCode.t` |
| val | [`GeneratorMatrix`](../sig/MAGMA_CODE_FLD.md#val-generatormatrix) | `LinCode.t -> poly vector` |
| val | [`GilbertVarshamovLinearBound`](../sig/MAGMA_CODE_FLD.md#val-gilbertvarshamovlinearbound) | `IntInf.int * int * int -> int` |
| val | [`GolayCodeBinary23`](../sig/MAGMA_CODE_FLD.md#val-golaycodebinary23) | `unit -> LinCode.t` |
| val | [`GolayCodeBinary24`](../sig/MAGMA_CODE_FLD.md#val-golaycodebinary24) | `unit -> LinCode.t` |
| val | [`GolayCodeTernary11`](../sig/MAGMA_CODE_FLD.md#val-golaycodeternary11) | `unit -> LinCode.t` |
| val | [`GolayCodeTernary12`](../sig/MAGMA_CODE_FLD.md#val-golaycodeternary12) | `unit -> LinCode.t` |
| val | [`GoppaCode`](../sig/MAGMA_CODE_FLD.md#val-goppacode) | `{baseField : FiniteField.field, extField : FiniteField.field, goppaPoly : poly, support : poly} -> LinCode.t` |
| val | [`GriesmerBound`](../sig/MAGMA_CODE_FLD.md#val-griesmerbound) | `IntInf.int * int * int -> int` |
| val | [`HammingBound`](../sig/MAGMA_CODE_FLD.md#val-hammingbound) | `IntInf.int * int * int -> int` |
| val | [`HammingCode`](../sig/MAGMA_CODE_FLD.md#val-hammingcode) | `FiniteField.field * int -> LinCode.t` |
| val | [`Hull`](../sig/MAGMA_CODE_FLD.md#val-hull) | `LinCode.t -> LinCode.t` |
| val | [`InformationRate`](../sig/MAGMA_CODE_FLD.md#val-informationrate) | `LinCode.t -> Rational.t` |
| val | [`IsEquivalent`](../sig/MAGMA_CODE_FLD.md#val-isequivalent) | `budget -> LinCode.t * LinCode.t -> bool` |
| val | [`IsSelfDual`](../sig/MAGMA_CODE_FLD.md#val-isselfdual) | `LinCode.t -> bool` |
| val | [`IsSelfOrthogonal`](../sig/MAGMA_CODE_FLD.md#val-isselforthogonal) | `LinCode.t -> bool` |
| val | [`IsSubcode`](../sig/MAGMA_CODE_FLD.md#val-issubcode) | `LinCode.t * LinCode.t -> bool` |
| val | [`Length`](../sig/MAGMA_CODE_FLD.md#val-length) | `LinCode.t -> int` |
| val | [`LinearCode`](../sig/MAGMA_CODE_FLD.md#val-linearcode) | `FiniteField.field * poly vector -> LinCode.t` |
| val | [`LinearCodeFromParityCheck`](../sig/MAGMA_CODE_FLD.md#val-linearcodefromparitycheck) | `FiniteField.field * poly vector -> LinCode.t` |
| val | [`MacWilliamsTransform`](../sig/MAGMA_CODE_FLD.md#val-macwilliamstransform) | `{card : IntInf.int, length : int, q : IntInf.int, weightDist : weight_dist} -> weight_dist` |
| val | [`Meet`](../sig/MAGMA_CODE_FLD.md#val-meet) | `LinCode.t * LinCode.t -> LinCode.t` |
| val | [`Member`](../sig/MAGMA_CODE_FLD.md#val-member) | `LinCode.t * poly -> bool` |
| val | [`MinimumWeight`](../sig/MAGMA_CODE_FLD.md#val-minimumweight) | `budget -> LinCode.t -> (min_weight_result, min_weight_partial) MathError.decision` |
| val | [`ParityCheckMatrix`](../sig/MAGMA_CODE_FLD.md#val-paritycheckmatrix) | `LinCode.t -> poly vector` |
| val | [`PermutationGroup`](../sig/MAGMA_CODE_FLD.md#val-permutationgroup) | `budget -> LinCode.t -> aut_group` |
| val | [`PermuteCode`](../sig/MAGMA_CODE_FLD.md#val-permutecode) | `Perm.t * LinCode.t -> LinCode.t` |
| val | [`Pivots`](../sig/MAGMA_CODE_FLD.md#val-pivots) | `LinCode.t -> int vector` |
| val | [`PlotkinBound`](../sig/MAGMA_CODE_FLD.md#val-plotkinbound) | `IntInf.int * int * int -> int` |
| val | [`PlotkinSum`](../sig/MAGMA_CODE_FLD.md#val-plotkinsum) | `LinCode.t * LinCode.t -> LinCode.t` |
| val | [`PunctureCode`](../sig/MAGMA_CODE_FLD.md#val-puncturecode) | `LinCode.t * int list -> LinCode.t` |
| val | [`QRCode`](../sig/MAGMA_CODE_FLD.md#val-qrcode) | `FiniteField.field * int -> LinCode.t` |
| val | [`Redundancy`](../sig/MAGMA_CODE_FLD.md#val-redundancy) | `LinCode.t -> int` |
| val | [`ReedMullerCode`](../sig/MAGMA_CODE_FLD.md#val-reedmullercode) | `int * int -> LinCode.t` |
| val | [`ReedSolomonCode`](../sig/MAGMA_CODE_FLD.md#val-reedsolomoncode) | `FiniteField.field * int -> LinCode.t` |
| val | [`RepetitionCode`](../sig/MAGMA_CODE_FLD.md#val-repetitioncode) | `FiniteField.field * int -> LinCode.t` |
| val | [`ShortenCode`](../sig/MAGMA_CODE_FLD.md#val-shortencode) | `LinCode.t * int list -> LinCode.t` |
| val | [`SimplexCode`](../sig/MAGMA_CODE_FLD.md#val-simplexcode) | `FiniteField.field * int -> LinCode.t` |
| val | [`SingletonBound`](../sig/MAGMA_CODE_FLD.md#val-singletonbound) | `int * int -> int` |
| val | [`StandardForm`](../sig/MAGMA_CODE_FLD.md#val-standardform) | `LinCode.t -> standard_form` |
| val | [`Strict16MiBBudget`](../sig/MAGMA_CODE_FLD.md#val-strict16mibbudget) | `budget` |
| val | [`Subcode`](../sig/MAGMA_CODE_FLD.md#val-subcode) | `LinCode.t * poly list -> LinCode.t` |
| val | [`Sum`](../sig/MAGMA_CODE_FLD.md#val-sum) | `LinCode.t * LinCode.t -> LinCode.t` |
| val | [`Syndrome`](../sig/MAGMA_CODE_FLD.md#val-syndrome) | `LinCode.t * poly -> poly` |
| val | [`SyndromeDecode`](../sig/MAGMA_CODE_FLD.md#val-syndromedecode) | `budget -> LinCode.t * poly -> poly option` |
| val | [`UniverseCode`](../sig/MAGMA_CODE_FLD.md#val-universecode) | `FiniteField.field * int -> LinCode.t` |
| val | [`Weight`](../sig/MAGMA_CODE_FLD.md#val-weight) | `poly -> int` |
| val | [`WeightDistribution`](../sig/MAGMA_CODE_FLD.md#val-weightdistribution) | `budget -> LinCode.t -> weight_dist` |
| val | [`WeightEnumerator`](../sig/MAGMA_CODE_FLD.md#val-weightenumerator) | `budget -> LinCode.t -> IntPoly.t` |
| val | [`ZeroCode`](../sig/MAGMA_CODE_FLD.md#val-zerocode) | `FiniteField.field * int -> LinCode.t` |
| val | [`ZeroSumCode`](../sig/MAGMA_CODE_FLD.md#val-zerosumcode) | `FiniteField.field * int -> LinCode.t` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_code\_lp.sml; do not edit.</sub>
