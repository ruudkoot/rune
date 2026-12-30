# structure FpAlg

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **FpAlg**

|  |  |
| --- | --- |
| Signature | [`FP_ALG`](../sig/FP_ALG.md) |
| Status | required |
| Members | 65 |
| Tests | not listed |
| Source | [lib/math/ncalg/fp\_alg.sml](../../../../../lib/math/ncalg/fp_alg.sml) |

## Synopsis

```sml
structure FpAlg :> FP_ALG
```

Finitely presented associative algebras (`H91`): free associative algebras
`K<x_0, ..., x_{n-1}>`, Bergman's non-commutative Buchberger / Groebner
basis algorithm under explicit [`budget`](../sig/FP_ALG.md#type-budget), Ufnarovskii / Aho-Corasick prefix
automaton for finiteness and exact rational Hilbert series, finite-
dimensional quotient extraction, Levandovskyy-Schoenemann PBW / G-algebras
with left Groebner bases, and exterior algebras `Lambda(V)`.

## Members

What each means is on [`FP_ALG`](../sig/FP_ALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/FP_ALG.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`exterior_alg`](../sig/FP_ALG.md#type-exterior_alg) | *a type of its own* |
| type | [`finite_quotient`](../sig/FP_ALG.md#type-finite_quotient) | `{dim : int, fromCoords : 'a vector -> 'a nc_poly, monomialBasis : word vector, mulTables : 'a vector vector vector, oneCoords : 'a vector, toCoords : 'a nc_poly -> 'a vector}` |
| type | [`fp_alg`](../sig/FP_ALG.md#type-fp_alg) | *a type of its own* |
| type | [`free_alg`](../sig/FP_ALG.md#type-free_alg) | *a type of its own* |
| type | [`gb_partial`](../sig/FP_ALG.md#type-gb_partial) | `{degreeReached : int, overlapsProcessed : int, partialBasis : 'a nc_poly list}` |
| type | [`gb_result`](../sig/FP_ALG.md#type-gb_result) | `{basis : 'a nc_poly list, isReduced : bool, maxDegreeReached : int, overlapsProcessed : int}` |
| type | [`hilbert_series`](../sig/FP_ALG.md#type-hilbert_series) | `{dims : word, isFiniteDim : bool, rationalOpt : (IntPoly.t * IntPoly.t) option}` |
| datatype | [`nc_order`](../sig/FP_ALG.md#type-nc_order) | `DegLex` &#124; `DegRevLex` &#124; `Lex` &#124; `WeightedDegLex` |
| type | [`nc_poly`](../sig/FP_ALG.md#type-nc_poly) | *a type of its own* |
| type | [`pbw_alg`](../sig/FP_ALG.md#type-pbw_alg) | *a type of its own* |
| type | [`pbw_spec`](../sig/FP_ALG.md#type-pbw_spec) | `{order : nc_order, qScalars : 'a vector vector, tails : 'a nc_poly vector vector, vars : string vector}` |
| type | [`word`](../sig/FP_ALG.md#type-word) | `int vector` |
| val | [`add`](../sig/FP_ALG.md#val-add) | `'a free_alg * 'a nc_poly * 'a nc_poly -> 'a nc_poly` |
| val | [`commutator`](../sig/FP_ALG.md#val-commutator) | `'a free_alg * 'a nc_poly * 'a nc_poly -> 'a nc_poly` |
| val | [`const`](../sig/FP_ALG.md#val-const) | `'a free_alg * 'a -> 'a nc_poly` |
| val | [`degree`](../sig/FP_ALG.md#val-degree) | `'a nc_poly -> int` |
| val | [`evalMatrix`](../sig/FP_ALG.md#val-evalmatrix) | `'a free_alg * 'a vector vector vector * 'a nc_poly -> 'a vector vector` |
| val | [`exteriorAlgebra`](../sig/FP_ALG.md#val-exterioralgebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a exterior_alg` |
| val | [`exteriorDim`](../sig/FP_ALG.md#val-exteriordim) | `'a exterior_alg -> int` |
| val | [`exteriorGradePart`](../sig/FP_ALG.md#val-exteriorgradepart) | `'a exterior_alg * 'a vector * int -> 'a vector` |
| val | [`exteriorRank`](../sig/FP_ALG.md#val-exteriorrank) | `'a exterior_alg -> int` |
| val | [`exteriorToMulTables`](../sig/FP_ALG.md#val-exteriortomultables) | `'a exterior_alg -> 'a vector vector vector` |
| val | [`exteriorWedge`](../sig/FP_ALG.md#val-exteriorwedge) | `'a exterior_alg * 'a vector * 'a vector -> 'a vector` |
| val | [`fpAlgebra`](../sig/FP_ALG.md#val-fpalgebra) | `budget -> 'a free_alg * 'a nc_poly list -> ('a fp_alg, 'a gb_partial) MathError.decision` |
| val | [`fpAlgebraFromBasis`](../sig/FP_ALG.md#val-fpalgebrafrombasis) | `'a free_alg * 'a nc_poly list -> 'a fp_alg` |
| val | [`fpBasis`](../sig/FP_ALG.md#val-fpbasis) | `'a fp_alg -> 'a nc_poly list` |
| val | [`fpEqual`](../sig/FP_ALG.md#val-fpequal) | `'a fp_alg * 'a nc_poly * 'a nc_poly -> bool` |
| val | [`fpFreeAlg`](../sig/FP_ALG.md#val-fpfreealg) | `'a fp_alg -> 'a free_alg` |
| val | [`fpMul`](../sig/FP_ALG.md#val-fpmul) | `'a fp_alg * 'a nc_poly * 'a nc_poly -> 'a nc_poly` |
| val | [`fpReduce`](../sig/FP_ALG.md#val-fpreduce) | `'a fp_alg * 'a nc_poly -> 'a nc_poly` |
| val | [`freeAlgebra`](../sig/FP_ALG.md#val-freealgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector * nc_order -> 'a free_alg` |
| val | [`freeField`](../sig/FP_ALG.md#val-freefield) | `'a free_alg -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`freeNumVars`](../sig/FP_ALG.md#val-freenumvars) | `'a free_alg -> int` |
| val | [`freeOrder`](../sig/FP_ALG.md#val-freeorder) | `'a free_alg -> nc_order` |
| val | [`freeVarNames`](../sig/FP_ALG.md#val-freevarnames) | `'a free_alg -> string vector` |
| val | [`fromTerms`](../sig/FP_ALG.md#val-fromterms) | `'a free_alg * (word * 'a) list -> 'a nc_poly` |
| val | [`groebnerBasis`](../sig/FP_ALG.md#val-groebnerbasis) | `budget -> 'a free_alg * 'a nc_poly list -> ('a gb_result, 'a gb_partial) MathError.decision` |
| val | [`groebnerBasisToDegree`](../sig/FP_ALG.md#val-groebnerbasistodegree) | `budget -> 'a free_alg * 'a nc_poly list * int -> 'a gb_result` |
| val | [`hilbertSeries`](../sig/FP_ALG.md#val-hilbertseries) | `budget -> 'a fp_alg * int -> hilbert_series` |
| val | [`interreduce`](../sig/FP_ALG.md#val-interreduce) | `'a free_alg * 'a nc_poly list -> 'a nc_poly list` |
| val | [`isFiniteDimensional`](../sig/FP_ALG.md#val-isfinitedimensional) | `'a fp_alg -> bool` |
| val | [`isGroebnerBasis`](../sig/FP_ALG.md#val-isgroebnerbasis) | `'a free_alg * 'a nc_poly list -> bool` |
| val | [`isZero`](../sig/FP_ALG.md#val-iszero) | `'a nc_poly -> bool` |
| val | [`leadingTermOpt`](../sig/FP_ALG.md#val-leadingtermopt) | `'a nc_poly -> (word * 'a) option` |
| val | [`monic`](../sig/FP_ALG.md#val-monic) | `'a free_alg * 'a nc_poly -> 'a nc_poly` |
| val | [`monomialBasis`](../sig/FP_ALG.md#val-monomialbasis) | `budget -> 'a fp_alg -> word vector option` |
| val | [`mul`](../sig/FP_ALG.md#val-mul) | `'a free_alg * 'a nc_poly * 'a nc_poly -> 'a nc_poly` |
| val | [`neg`](../sig/FP_ALG.md#val-neg) | `'a free_alg * 'a nc_poly -> 'a nc_poly` |
| val | [`normalForm`](../sig/FP_ALG.md#val-normalform) | `'a free_alg * 'a nc_poly list * 'a nc_poly -> 'a nc_poly` |
| val | [`one`](../sig/FP_ALG.md#val-one) | `'a free_alg -> 'a nc_poly` |
| val | [`pbwAlgebra`](../sig/FP_ALG.md#val-pbwalgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a pbw_spec -> 'a pbw_alg` |
| val | [`pbwFreeAlg`](../sig/FP_ALG.md#val-pbwfreealg) | `'a pbw_alg -> 'a free_alg` |
| val | [`pbwLeftGroebnerBasis`](../sig/FP_ALG.md#val-pbwleftgroebnerbasis) | `budget -> 'a pbw_alg * 'a nc_poly list -> ('a gb_result, 'a gb_partial) MathError.decision` |
| val | [`pbwMul`](../sig/FP_ALG.md#val-pbwmul) | `'a pbw_alg * 'a nc_poly * 'a nc_poly -> 'a nc_poly` |
| val | [`pbwNormalize`](../sig/FP_ALG.md#val-pbwnormalize) | `'a pbw_alg * 'a nc_poly -> 'a nc_poly` |
| val | [`pow`](../sig/FP_ALG.md#val-pow) | `'a free_alg * 'a nc_poly * int -> 'a nc_poly` |
| val | [`scale`](../sig/FP_ALG.md#val-scale) | `'a free_alg * 'a * 'a nc_poly -> 'a nc_poly` |
| val | [`sub`](../sig/FP_ALG.md#val-sub) | `'a free_alg * 'a nc_poly * 'a nc_poly -> 'a nc_poly` |
| val | [`toFiniteQuotient`](../sig/FP_ALG.md#val-tofinitequotient) | `budget -> 'a fp_alg -> 'a finite_quotient option` |
| val | [`toString`](../sig/FP_ALG.md#val-tostring) | `'a free_alg * 'a nc_poly -> string` |
| val | [`toTerms`](../sig/FP_ALG.md#val-toterms) | `'a nc_poly -> (word * 'a) list` |
| val | [`var`](../sig/FP_ALG.md#val-var) | `'a free_alg * int -> 'a nc_poly` |
| val | [`weylAlgebra`](../sig/FP_ALG.md#val-weylalgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a pbw_alg` |
| val | [`zero`](../sig/FP_ALG.md#val-zero) | `'a free_alg -> 'a nc_poly` |

---

<sub>Generated by runedoc from lib/math/ncalg/fp\_alg.sml; do not edit.</sub>
