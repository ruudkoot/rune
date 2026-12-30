# structure MagmaFldFunRat

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaFldFunRat**

|  |  |
| --- | --- |
| Signature | [`MAGMA_FLD_FUN_RAT`](../sig/MAGMA_FLD_FUN_RAT.md) |
| Status | required |
| Members | 37 |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_fld\_fun.sml](../../../../../lib/compat/magma/fields/magma_fld_fun.sml) |

## Synopsis

```sml
structure MagmaFldFunRat :> MAGMA_FLD_FUN_RAT where type 'a uni_field = 'a RatFunField.uni_field and type 'a uni_elt = 'a RatFunField.uni_elt and type 'a pgl2_auto = 'a RatFunField.pgl2_auto and type 'a multi_field = 'a RatFunField.multi_field and type 'a multi_elt = 'a RatFunField.multi_elt
```

Magma V2.30 typed compatibility facades for Rational Function Fields (`H45`),
Algebraic Function Fields (`H46`), and Global Function Field CFT, Witt
Vectors, and Drinfeld Modules (`H47`).

## Members

What each means is on [`MAGMA_FLD_FUN_RAT`](../sig/MAGMA_FLD_FUN_RAT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`multi_elt`](../sig/MAGMA_FLD_FUN_RAT.md#type-multi_elt) | `'a RatFunField.multi_elt` |
| type | [`multi_field`](../sig/MAGMA_FLD_FUN_RAT.md#type-multi_field) | `'a RatFunField.multi_field` |
| type | [`partial_fraction`](../sig/MAGMA_FLD_FUN_RAT.md#type-partial_fraction) | `{polyPart : 'a vector, terms : ('a vector * int * 'a vector) list}` |
| type | [`pgl2_auto`](../sig/MAGMA_FLD_FUN_RAT.md#type-pgl2_auto) | `'a RatFunField.pgl2_auto` |
| type | [`uni_elt`](../sig/MAGMA_FLD_FUN_RAT.md#type-uni_elt) | `'a RatFunField.uni_elt` |
| type | [`uni_field`](../sig/MAGMA_FLD_FUN_RAT.md#type-uni_field) | `'a RatFunField.uni_field` |
| val | [`Add`](../sig/MAGMA_FLD_FUN_RAT.md#val-add) | `'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a RatFunField.uni_elt` |
| val | [`ApplyAutomorphism`](../sig/MAGMA_FLD_FUN_RAT.md#val-applyautomorphism) | `'a RatFunField.uni_field * 'a RatFunField.pgl2_auto * 'a RatFunField.uni_elt -> 'a RatFunField.uni_elt` |
| val | [`Automorphism`](../sig/MAGMA_FLD_FUN_RAT.md#val-automorphism) | `'a RatFunField.uni_field * {a : 'a, b : 'a, c : 'a, d : 'a} -> 'a RatFunField.pgl2_auto` |
| val | [`ComposeAutomorphism`](../sig/MAGMA_FLD_FUN_RAT.md#val-composeautomorphism) | `'a RatFunField.uni_field * 'a RatFunField.pgl2_auto * 'a RatFunField.pgl2_auto -> 'a RatFunField.pgl2_auto` |
| val | [`Denominator`](../sig/MAGMA_FLD_FUN_RAT.md#val-denominator) | `'a RatFunField.uni_elt -> 'a vector` |
| val | [`Derivative`](../sig/MAGMA_FLD_FUN_RAT.md#val-derivative) | `'a RatFunField.uni_field * 'a RatFunField.uni_elt -> 'a RatFunField.uni_elt` |
| val | [`Evaluate`](../sig/MAGMA_FLD_FUN_RAT.md#val-evaluate) | `'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a -> 'a` |
| val | [`ExactQuotient`](../sig/MAGMA_FLD_FUN_RAT.md#val-exactquotient) | `'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a RatFunField.uni_elt` |
| val | [`FieldContext`](../sig/MAGMA_FLD_FUN_RAT.md#val-fieldcontext) | `'a RatFunField.uni_field -> {divF : 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a RatFunField.uni_elt, fromRational : Rational.t -> 'a RatFunField.uni_elt, inv : 'a RatFunField.uni_elt -> 'a RatFunField.uni_elt, ring : {add : 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a RatFunField.uni_elt, characteristic : IntInf.int, compare : 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> order, equal : 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> bool, fromInt : IntInf.int -> 'a RatFunField.uni_elt, invOpt : 'a RatFunField.uni_elt -> 'a RatFunField.uni_elt option, isCommutative : bool, isZero : 'a RatFunField.uni_elt -> bool, mul : 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a RatFunField.uni_elt, name : string, neg : 'a RatFunField.uni_elt -> 'a RatFunField.uni_elt, one : 'a RatFunField.uni_elt, sub : 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a RatFunField.uni_elt, toString : 'a RatFunField.uni_elt -> string, zero : 'a RatFunField.uni_elt}}` |
| val | [`FromPoly`](../sig/MAGMA_FLD_FUN_RAT.md#val-frompoly) | `'a RatFunField.uni_field * 'a vector -> 'a RatFunField.uni_elt` |
| val | [`FunctionField`](../sig/MAGMA_FLD_FUN_RAT.md#val-functionfield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string -> 'a RatFunField.uni_field` |
| val | [`FunctionFieldFiniteField`](../sig/MAGMA_FLD_FUN_RAT.md#val-functionfieldfinitefield) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * string -> 'a RatFunField.uni_field` |
| val | [`FunctionFieldRat`](../sig/MAGMA_FLD_FUN_RAT.md#val-functionfieldrat) | `string -> Rational.t RatFunField.uni_field` |
| val | [`Generator`](../sig/MAGMA_FLD_FUN_RAT.md#val-generator) | `'a RatFunField.uni_field -> 'a RatFunField.uni_elt` |
| val | [`InvertAutomorphism`](../sig/MAGMA_FLD_FUN_RAT.md#val-invertautomorphism) | `'a RatFunField.uni_field * 'a RatFunField.pgl2_auto -> 'a RatFunField.pgl2_auto` |
| val | [`Make`](../sig/MAGMA_FLD_FUN_RAT.md#val-make) | `'a RatFunField.uni_field * 'a vector * 'a vector -> 'a RatFunField.uni_elt` |
| val | [`Mul`](../sig/MAGMA_FLD_FUN_RAT.md#val-mul) | `'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a RatFunField.uni_elt` |
| val | [`MultiAdd`](../sig/MAGMA_FLD_FUN_RAT.md#val-multiadd) | `'a RatFunField.multi_field * 'a RatFunField.multi_elt * 'a RatFunField.multi_elt -> 'a RatFunField.multi_elt` |
| val | [`MultiDiv`](../sig/MAGMA_FLD_FUN_RAT.md#val-multidiv) | `'a RatFunField.multi_field * 'a RatFunField.multi_elt * 'a RatFunField.multi_elt -> 'a RatFunField.multi_elt` |
| val | [`MultiGenerator`](../sig/MAGMA_FLD_FUN_RAT.md#val-multigenerator) | `'a RatFunField.multi_field * int -> 'a RatFunField.multi_elt` |
| val | [`MultiMul`](../sig/MAGMA_FLD_FUN_RAT.md#val-multimul) | `'a RatFunField.multi_field * 'a RatFunField.multi_elt * 'a RatFunField.multi_elt -> 'a RatFunField.multi_elt` |
| val | [`MultivariateFunctionField`](../sig/MAGMA_FLD_FUN_RAT.md#val-multivariatefunctionfield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector -> 'a RatFunField.multi_field` |
| val | [`MultivariateFunctionFieldFiniteField`](../sig/MAGMA_FLD_FUN_RAT.md#val-multivariatefunctionfieldfinitefield) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * string vector -> 'a RatFunField.multi_field` |
| val | [`MultivariateFunctionFieldRat`](../sig/MAGMA_FLD_FUN_RAT.md#val-multivariatefunctionfieldrat) | `string vector -> Rational.t RatFunField.multi_field` |
| val | [`Numerator`](../sig/MAGMA_FLD_FUN_RAT.md#val-numerator) | `'a RatFunField.uni_elt -> 'a vector` |
| val | [`PartialFractionDecomposition`](../sig/MAGMA_FLD_FUN_RAT.md#val-partialfractiondecomposition) | `'a RatFunField.uni_field * 'a RatFunField.uni_elt -> 'a partial_fraction` |
| val | [`PartialFractionDecompositionSqf`](../sig/MAGMA_FLD_FUN_RAT.md#val-partialfractiondecompositionsqf) | `'a RatFunField.uni_field * 'a RatFunField.uni_elt -> 'a partial_fraction` |
| val | [`Sub`](../sig/MAGMA_FLD_FUN_RAT.md#val-sub) | `'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a RatFunField.uni_elt` |
| val | [`Substitute`](../sig/MAGMA_FLD_FUN_RAT.md#val-substitute) | `'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a RatFunField.uni_elt` |
| val | [`ValuationAtInfinity`](../sig/MAGMA_FLD_FUN_RAT.md#val-valuationatinfinity) | `'a RatFunField.uni_field * 'a RatFunField.uni_elt -> int` |
| val | [`ValuationAtPoly`](../sig/MAGMA_FLD_FUN_RAT.md#val-valuationatpoly) | `'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a vector -> int` |

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_fld\_fun.sml; do not edit.</sub>
