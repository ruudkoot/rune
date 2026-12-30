# structure MagmaFldNum

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaFldNum**

|  |  |
| --- | --- |
| Signature | [`MAGMA_FLD_NUM`](../sig/MAGMA_FLD_NUM.md) |
| Status | required |
| Members | 35 |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_fld\_num.sml](../../../../../lib/compat/magma/fields/magma_fld_num.sml) |

## Synopsis

```sml
structure MagmaFldNum :> MAGMA_FLD_NUM where type fld = Nf.t and type elt = Nf.elt
```

Magma V2.30 typed compatibility facades for Number Fields (`H36`),
Quadratic Fields (`H37`), and Cyclotomic Fields (`H38`).

## Members

What each means is on [`MAGMA_FLD_NUM`](../sig/MAGMA_FLD_NUM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`compositum_entry`](../sig/MAGMA_FLD_NUM.md#type-compositum_entry) | `{emb1 : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}}, emb2 : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}}, field : Nf.t, poly : IntPoly.t}` |
| type | [`elt`](../sig/MAGMA_FLD_NUM.md#type-elt) | `Nf.elt` |
| type | [`fld`](../sig/MAGMA_FLD_NUM.md#type-fld) | `Nf.t` |
| type | [`relative_tower`](../sig/MAGMA_FLD_NUM.md#type-relative_tower) | `{absDegree : int, absToRel : Nf.elt -> Rnf.rel_elt, absolute : Nf.t, base : Nf.t, baseEmbed : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}}, relDegree : int, relToAbs : Rnf.rel_elt -> Nf.elt, rnf : Rnf.t}` |
| val | [`Add`](../sig/MAGMA_FLD_NUM.md#val-add) | `Nf.t * Nf.elt * Nf.elt -> Nf.elt` |
| val | [`Automorphisms`](../sig/MAGMA_FLD_NUM.md#val-automorphisms) | `Nf.t -> {backward : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}}, forward : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}}} list` |
| val | [`Compositum`](../sig/MAGMA_FLD_NUM.md#val-compositum) | `Nf.t * Nf.t -> compositum_entry list` |
| val | [`Conjugates`](../sig/MAGMA_FLD_NUM.md#val-conjugates) | `int -> Nf.t * Nf.elt -> ComplexBall.t vector` |
| val | [`DefiningPolynomial`](../sig/MAGMA_FLD_NUM.md#val-definingpolynomial) | `Nf.t -> IntPoly.t` |
| val | [`Degree`](../sig/MAGMA_FLD_NUM.md#val-degree) | `Nf.t -> int` |
| val | [`Discriminant`](../sig/MAGMA_FLD_NUM.md#val-discriminant) | `Nf.t -> IntInf.int` |
| val | [`Embeddings`](../sig/MAGMA_FLD_NUM.md#val-embeddings) | `Nf.t * Nf.t -> {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}} list` |
| val | [`ExactQuotient`](../sig/MAGMA_FLD_NUM.md#val-exactquotient) | `Nf.t * Nf.elt * Nf.elt -> Nf.elt` |
| val | [`Factorization`](../sig/MAGMA_FLD_NUM.md#val-factorization) | `Nf.t * Nf.elt vector -> Nf.elt * (Nf.elt vector * int) list` |
| val | [`FieldContext`](../sig/MAGMA_FLD_NUM.md#val-fieldcontext) | `Nf.t -> {divF : Nf.elt * Nf.elt -> Nf.elt, fromRational : Rational.t -> Nf.elt, inv : Nf.elt -> Nf.elt, ring : {add : Nf.elt * Nf.elt -> Nf.elt, characteristic : IntInf.int, compare : Nf.elt * Nf.elt -> order, equal : Nf.elt * Nf.elt -> bool, fromInt : IntInf.int -> Nf.elt, invOpt : Nf.elt -> Nf.elt option, isCommutative : bool, isZero : Nf.elt -> bool, mul : Nf.elt * Nf.elt -> Nf.elt, name : string, neg : Nf.elt -> Nf.elt, one : Nf.elt, sub : Nf.elt * Nf.elt -> Nf.elt, toString : Nf.elt -> string, zero : Nf.elt}}` |
| val | [`FromPoly`](../sig/MAGMA_FLD_NUM.md#val-frompoly) | `Nf.t * RatPoly.t -> Nf.elt` |
| val | [`Generator`](../sig/MAGMA_FLD_NUM.md#val-generator) | `Nf.t -> Nf.elt` |
| val | [`IntegralBasis`](../sig/MAGMA_FLD_NUM.md#val-integralbasis) | `Nf.t -> RatPoly.t vector` |
| val | [`IsIsomorphic`](../sig/MAGMA_FLD_NUM.md#val-isisomorphic) | `Nf.t * Nf.t -> bool * {backward : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}}, forward : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}}} option` |
| val | [`IsSubfield`](../sig/MAGMA_FLD_NUM.md#val-issubfield) | `Nf.t * Nf.t -> bool * {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}} option` |
| val | [`Mul`](../sig/MAGMA_FLD_NUM.md#val-mul) | `Nf.t * Nf.elt * Nf.elt -> Nf.elt` |
| val | [`Norm`](../sig/MAGMA_FLD_NUM.md#val-norm) | `Nf.t * Nf.elt -> Rational.t` |
| val | [`NumberField`](../sig/MAGMA_FLD_NUM.md#val-numberfield) | `IntPoly.t -> Nf.t` |
| val | [`NumberFieldWithPrec`](../sig/MAGMA_FLD_NUM.md#val-numberfieldwithprec) | `IntPoly.t * int -> Nf.t` |
| val | [`OptimizedRepresentation`](../sig/MAGMA_FLD_NUM.md#val-optimizedrepresentation) | `IntPoly.t -> IntPoly.t * RatPoly.t` |
| val | [`Pow`](../sig/MAGMA_FLD_NUM.md#val-pow) | `Nf.t * Nf.elt * IntInf.int -> Nf.elt` |
| val | [`RelativeField`](../sig/MAGMA_FLD_NUM.md#val-relativefield) | `Nf.t * Nf.elt vector -> relative_tower` |
| val | [`Roots`](../sig/MAGMA_FLD_NUM.md#val-roots) | `Nf.t * Nf.elt vector -> Nf.elt list` |
| val | [`RootsOfUnity`](../sig/MAGMA_FLD_NUM.md#val-rootsofunity) | `Nf.t -> int * Nf.elt` |
| val | [`Signature`](../sig/MAGMA_FLD_NUM.md#val-signature) | `Nf.t -> int * int` |
| val | [`SplittingField`](../sig/MAGMA_FLD_NUM.md#val-splittingfield) | `IntPoly.t -> IntPoly.t` |
| val | [`Sub`](../sig/MAGMA_FLD_NUM.md#val-sub) | `Nf.t * Nf.elt * Nf.elt -> Nf.elt` |
| val | [`Subfields`](../sig/MAGMA_FLD_NUM.md#val-subfields) | `Nf.t -> (IntPoly.t * RatPoly.t) list` |
| val | [`ToPoly`](../sig/MAGMA_FLD_NUM.md#val-topoly) | `Nf.t * Nf.elt -> RatPoly.t` |
| val | [`Trace`](../sig/MAGMA_FLD_NUM.md#val-trace) | `Nf.t * Nf.elt -> Rational.t` |

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_fld\_num.sml; do not edit.</sub>
