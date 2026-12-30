# structure LinCode

[Coding Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **LinCode**

|  |  |
| --- | --- |
| Signature | [`LIN_CODE`](../sig/LIN_CODE.md) |
| Status | required |
| Members | 78 |
| Tests | not listed |
| Source | [lib/math/code/lin\_code.sml](../../../../../lib/math/code/lin_code.sml) |

## Synopsis

```sml
structure LinCode :> LIN_CODE
```

Linear `[n, k]` error-correcting codes over arbitrary finite fields
[`FiniteField.field`](../../algebra/sig/FINITE_FIELD_MOD.md#type-field) following Magma V2.30 Chapter `H165`.

## Members

What each means is on [`LIN_CODE`](../sig/LIN_CODE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`aut_group`](../sig/LIN_CODE.md#type-aut_group) | `{generators : Perm.t list, orbits : int list list, order : IntInf.int}` |
| type | [`bklc_entry`](../sig/LIN_CODE.md#type-bklc_entry) | `{dMax : int, dMin : int, k : int, n : int, q : IntInf.int}` |
| type | [`bklc_hook`](../sig/LIN_CODE.md#type-bklc_hook) | `IntInf.int * int * int -> bklc_entry option` |
| type | [`codeword`](../sig/LIN_CODE.md#type-codeword) | `FiniteField.elt vector` |
| type | [`min_weight_partial`](../sig/LIN_CODE.md#type-min_weight_partial) | `{bestWitness : poly option, lowerBound : int, nodesVisited : int, upperBound : int}` |
| type | [`min_weight_result`](../sig/LIN_CODE.md#type-min_weight_result) | `{distance : int, witness : poly option}` |
| type | [`poly`](../sig/LIN_CODE.md#type-poly) | `FiniteField.elt vector` |
| type | [`standard_form`](../sig/LIN_CODE.md#type-standard_form) | `{code : t, generator : poly vector, parityCheck : poly vector, perm : Perm.t}` |
| type | [`t`](../sig/LIN_CODE.md#type-t) | *a type of its own* |
| type | [`weight_dist`](../sig/LIN_CODE.md#type-weight_dist) | `(int * IntInf.int) list` |
| val | [`applyPerm`](../sig/LIN_CODE.md#val-applyperm) | `Perm.t * poly -> poly` |
| val | [`automorphismGroup`](../sig/LIN_CODE.md#val-automorphismgroup) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> aut_group` |
| val | [`bchCode`](../sig/LIN_CODE.md#val-bchcode) | `{b : int, delta : int, field : FiniteField.field, length : int} -> t` |
| val | [`binaryGolay23`](../sig/LIN_CODE.md#val-binarygolay23) | `unit -> t` |
| val | [`binaryGolay24`](../sig/LIN_CODE.md#val-binarygolay24) | `unit -> t` |
| val | [`bklcBounds`](../sig/LIN_CODE.md#val-bklcbounds) | `bklc_hook option -> IntInf.int * int * int -> bklc_entry` |
| val | [`cardinality`](../sig/LIN_CODE.md#val-cardinality) | `t -> IntInf.int` |
| val | [`classicalGoppaCode`](../sig/LIN_CODE.md#val-classicalgoppacode) | `{baseField : FiniteField.field, extField : FiniteField.field, goppaPoly : poly, support : poly} -> t` |
| val | [`constacyclicCode`](../sig/LIN_CODE.md#val-constacycliccode) | `FiniteField.field * int * FiniteField.elt * poly -> t` |
| val | [`cosetLeaders`](../sig/LIN_CODE.md#val-cosetleaders) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> (poly * poly) list` |
| val | [`coveringRadius`](../sig/LIN_CODE.md#val-coveringradius) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> int` |
| val | [`cyclicCode`](../sig/LIN_CODE.md#val-cycliccode) | `FiniteField.field * int * poly -> t` |
| val | [`decodeBchRs`](../sig/LIN_CODE.md#val-decodebchrs) | `{alpha : FiniteField.elt, b : int, code : t, extField : FiniteField.field, t : int} -> poly -> poly option` |
| val | [`dimension`](../sig/LIN_CODE.md#val-dimension) | `t -> int` |
| val | [`directSum`](../sig/LIN_CODE.md#val-directsum) | `t * t -> t` |
| val | [`dual`](../sig/LIN_CODE.md#val-dual) | `t -> t` |
| val | [`encode`](../sig/LIN_CODE.md#val-encode) | `t * poly -> poly` |
| val | [`equal`](../sig/LIN_CODE.md#val-equal) | `t * t -> bool` |
| val | [`evenWeightCode`](../sig/LIN_CODE.md#val-evenweightcode) | `FiniteField.field * int -> t` |
| val | [`extend`](../sig/LIN_CODE.md#val-extend) | `t -> t` |
| val | [`field`](../sig/LIN_CODE.md#val-field) | `t -> FiniteField.field` |
| val | [`fromGeneratorMatrix`](../sig/LIN_CODE.md#val-fromgeneratormatrix) | `FiniteField.field * poly vector -> t` |
| val | [`fromParityCheckMatrix`](../sig/LIN_CODE.md#val-fromparitycheckmatrix) | `FiniteField.field * poly vector -> t` |
| val | [`generalizedReedSolomon`](../sig/LIN_CODE.md#val-generalizedreedsolomon) | `FiniteField.field * {dimension : int, evalPoints : poly, multipliers : poly} -> t` |
| val | [`generatorMatrix`](../sig/LIN_CODE.md#val-generatormatrix) | `t -> poly vector` |
| val | [`gilbertVarshamovBound`](../sig/LIN_CODE.md#val-gilbertvarshamovbound) | `IntInf.int * int * int -> int` |
| val | [`griesmerBound`](../sig/LIN_CODE.md#val-griesmerbound) | `IntInf.int * int * int -> int` |
| val | [`hammingBound`](../sig/LIN_CODE.md#val-hammingbound) | `IntInf.int * int * int -> int` |
| val | [`hammingCode`](../sig/LIN_CODE.md#val-hammingcode) | `FiniteField.field * int -> t` |
| val | [`hammingDistance`](../sig/LIN_CODE.md#val-hammingdistance) | `poly * poly -> int` |
| val | [`hammingWeight`](../sig/LIN_CODE.md#val-hammingweight) | `poly -> int` |
| val | [`hull`](../sig/LIN_CODE.md#val-hull) | `t -> t` |
| val | [`intersect`](../sig/LIN_CODE.md#val-intersect) | `t * t -> t` |
| val | [`isMonomiallyEquivalent`](../sig/LIN_CODE.md#val-ismonomiallyequivalent) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t * t -> bool` |
| val | [`isSelfDual`](../sig/LIN_CODE.md#val-isselfdual) | `t -> bool` |
| val | [`isSelfOrthogonal`](../sig/LIN_CODE.md#val-isselforthogonal) | `t -> bool` |
| val | [`isSubcode`](../sig/LIN_CODE.md#val-issubcode) | `t * t -> bool` |
| val | [`length`](../sig/LIN_CODE.md#val-length) | `t -> int` |
| val | [`macWilliams`](../sig/LIN_CODE.md#val-macwilliams) | `{card : IntInf.int, length : int, q : IntInf.int, weightDist : weight_dist} -> weight_dist` |
| val | [`member`](../sig/LIN_CODE.md#val-member) | `t * poly -> bool` |
| val | [`minimumWeight`](../sig/LIN_CODE.md#val-minimumweight) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> (min_weight_result, min_weight_partial) MathError.decision` |
| val | [`parityCheckMatrix`](../sig/LIN_CODE.md#val-paritycheckmatrix) | `t -> poly vector` |
| val | [`permutationGroup`](../sig/LIN_CODE.md#val-permutationgroup) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> aut_group` |
| val | [`permuteCode`](../sig/LIN_CODE.md#val-permutecode) | `Perm.t * t -> t` |
| val | [`pivots`](../sig/LIN_CODE.md#val-pivots) | `t -> int vector` |
| val | [`plotkin`](../sig/LIN_CODE.md#val-plotkin) | `t * t -> t` |
| val | [`plotkinBound`](../sig/LIN_CODE.md#val-plotkinbound) | `IntInf.int * int * int -> int` |
| val | [`puncture`](../sig/LIN_CODE.md#val-puncture) | `t * int list -> t` |
| val | [`quadraticResidueCode`](../sig/LIN_CODE.md#val-quadraticresiduecode) | `FiniteField.field * int -> t` |
| val | [`rate`](../sig/LIN_CODE.md#val-rate) | `t -> Rational.t` |
| val | [`redundancy`](../sig/LIN_CODE.md#val-redundancy) | `t -> int` |
| val | [`reedMullerCode`](../sig/LIN_CODE.md#val-reedmullercode) | `int * int -> t` |
| val | [`reedSolomonCode`](../sig/LIN_CODE.md#val-reedsolomoncode) | `FiniteField.field * int -> t` |
| val | [`repetitionCode`](../sig/LIN_CODE.md#val-repetitioncode) | `FiniteField.field * int -> t` |
| val | [`shorten`](../sig/LIN_CODE.md#val-shorten) | `t * int list -> t` |
| val | [`simplexCode`](../sig/LIN_CODE.md#val-simplexcode) | `FiniteField.field * int -> t` |
| val | [`singletonBound`](../sig/LIN_CODE.md#val-singletonbound) | `int * int -> int` |
| val | [`standardForm`](../sig/LIN_CODE.md#val-standardform) | `t -> standard_form` |
| val | [`subcode`](../sig/LIN_CODE.md#val-subcode) | `t * poly list -> t` |
| val | [`sum`](../sig/LIN_CODE.md#val-sum) | `t * t -> t` |
| val | [`syndrome`](../sig/LIN_CODE.md#val-syndrome) | `t * poly -> poly` |
| val | [`syndromeDecode`](../sig/LIN_CODE.md#val-syndromedecode) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t * poly -> poly option` |
| val | [`ternaryGolay11`](../sig/LIN_CODE.md#val-ternarygolay11) | `unit -> t` |
| val | [`ternaryGolay12`](../sig/LIN_CODE.md#val-ternarygolay12) | `unit -> t` |
| val | [`universeCode`](../sig/LIN_CODE.md#val-universecode) | `FiniteField.field * int -> t` |
| val | [`weightDistribution`](../sig/LIN_CODE.md#val-weightdistribution) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> weight_dist` |
| val | [`weightEnumerator`](../sig/LIN_CODE.md#val-weightenumerator) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> IntPoly.t` |
| val | [`zeroCode`](../sig/LIN_CODE.md#val-zerocode) | `FiniteField.field * int -> t` |

---

<sub>Generated by runedoc from lib/math/code/lin\_code.sml; do not edit.</sub>
