# structure Rnf

[Number Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Rnf**

|  |  |
| --- | --- |
| Signature | [`RNF`](../sig/RNF.md) |
| Status | required |
| Members | 52 |
| Tests | not listed |
| Source | [lib/math/nf/rnf.sml](../../../../../lib/math/nf/rnf.sml) |

## Synopsis

```sml
structure Rnf :> RNF
```

## Members

What each means is on [`RNF`](../sig/RNF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`norm_ctx`](../sig/RNF.md#type-norm_ctx) | *a type of its own* |
| type | [`pseudo_mat`](../sig/RNF.md#type-pseudo_mat) | `{ideals : Ideal.t vector, mat : Nf.elt vector vector}` |
| type | [`rel_elt`](../sig/RNF.md#type-rel_elt) | *a type of its own* |
| type | [`rel_ideal`](../sig/RNF.md#type-rel_ideal) | `{ideals : Ideal.t vector, mat : Nf.elt vector vector}` |
| type | [`t`](../sig/RNF.md#type-t) | *a type of its own* |
| val | [`absNf`](../sig/RNF.md#val-absnf) | `t -> Nf.t` |
| val | [`algToBasis`](../sig/RNF.md#val-algtobasis) | `t * Nf.elt vector -> rel_elt` |
| val | [`baseNf`](../sig/RNF.md#val-basenf) | `t -> Nf.t` |
| val | [`basis`](../sig/RNF.md#val-basis) | `Bnf.t * Nf.elt vector -> Nf.elt vector vector option` |
| val | [`basisToAlg`](../sig/RNF.md#val-basistoalg) | `t * rel_elt -> Nf.elt vector` |
| val | [`charPoly`](../sig/RNF.md#val-charpoly) | `Nf.t * Nf.elt vector * Nf.elt vector -> Nf.elt vector` |
| val | [`conductor`](../sig/RNF.md#val-conductor) | `Bnf.t * Nf.elt vector -> {modulus : Ideal.t * bool vector, normSubgroup : {hnfRows : IntInf.int vector vector, index : IntInf.int option}} option` |
| val | [`dedekind`](../sig/RNF.md#val-dedekind) | `Nf.t * Nf.elt vector * {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} -> {factor : Nf.elt vector, isMaximal : bool, valDisc : int}` |
| val | [`det`](../sig/RNF.md#val-det) | `Nf.t * Nf.elt vector -> Ideal.t` |
| val | [`disc`](../sig/RNF.md#val-disc) | `Nf.t * Nf.elt vector -> Ideal.t * Nf.elt` |
| val | [`eltAbsToRel`](../sig/RNF.md#val-eltabstorel) | `t * Nf.elt -> rel_elt` |
| val | [`eltDown`](../sig/RNF.md#val-eltdown) | `t * rel_elt -> Nf.elt option` |
| val | [`eltNorm`](../sig/RNF.md#val-eltnorm) | `t * rel_elt -> Nf.elt` |
| val | [`eltRelToAbs`](../sig/RNF.md#val-eltreltoabs) | `t * rel_elt -> Nf.elt` |
| val | [`eltTrace`](../sig/RNF.md#val-elttrace) | `t * rel_elt -> Nf.elt` |
| val | [`eltUp`](../sig/RNF.md#val-eltup) | `t * Nf.elt -> rel_elt` |
| val | [`equation`](../sig/RNF.md#val-equation) | `Nf.t * Nf.elt vector -> {absPoly : IntPoly.t, baseRoot : RatPoly.t, shift : int}` |
| val | [`hnfBasis`](../sig/RNF.md#val-hnfbasis) | `Bnf.t * Nf.elt vector -> Nf.elt vector vector option` |
| val | [`idealAbsToRel`](../sig/RNF.md#val-idealabstorel) | `t * Ideal.t -> rel_ideal` |
| val | [`idealDown`](../sig/RNF.md#val-idealdown) | `t * rel_ideal -> Ideal.t` |
| val | [`idealFactor`](../sig/RNF.md#val-idealfactor) | `t * rel_ideal -> ({antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} * int) list` |
| val | [`idealHnf`](../sig/RNF.md#val-idealhnf) | `t * rel_ideal -> rel_ideal` |
| val | [`idealMul`](../sig/RNF.md#val-idealmul) | `t * rel_ideal * rel_ideal -> rel_ideal` |
| val | [`idealNormAbs`](../sig/RNF.md#val-idealnormabs) | `t * rel_ideal -> Rational.t` |
| val | [`idealNormRel`](../sig/RNF.md#val-idealnormrel) | `t * rel_ideal -> Ideal.t` |
| val | [`idealPrimeDec`](../sig/RNF.md#val-idealprimedec) | `t * {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} -> ({antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} * int * int) list` |
| val | [`idealRelToAbs`](../sig/RNF.md#val-idealreltoabs) | `t * rel_ideal -> Ideal.t` |
| val | [`idealTwoElt`](../sig/RNF.md#val-idealtwoelt) | `t * rel_ideal -> rel_elt * rel_elt` |
| val | [`idealUp`](../sig/RNF.md#val-idealup) | `t * Ideal.t -> rel_ideal` |
| val | [`init`](../sig/RNF.md#val-init) | `Nf.t * Nf.elt vector -> t` |
| val | [`isAbelian`](../sig/RNF.md#val-isabelian) | `Nf.t * Nf.elt vector -> bool` |
| val | [`isFree`](../sig/RNF.md#val-isfree) | `Bnf.t * Nf.elt vector -> bool` |
| val | [`isLocalCyclo`](../sig/RNF.md#val-islocalcyclo) | `t -> bool` |
| val | [`isNorm`](../sig/RNF.md#val-isnorm) | `norm_ctx * Nf.elt -> rel_elt * Nf.elt` |
| val | [`isNormInit`](../sig/RNF.md#val-isnorminit) | `Nf.t * Nf.elt vector * bool -> norm_ctx` |
| val | [`kummer`](../sig/RNF.md#val-kummer) | `Bnf.t * (Ideal.t * bool vector) * {hnfRows : IntInf.int vector vector, index : IntInf.int option} -> Nf.elt vector` |
| val | [`lllGram`](../sig/RNF.md#val-lllgram) | `Nf.t * Nf.elt vector * BallLinAlg.real_mat -> rel_ideal` |
| val | [`nfDetInt`](../sig/RNF.md#val-nfdetint) | `Nf.t * rel_ideal -> Ideal.t` |
| val | [`nfHnf`](../sig/RNF.md#val-nfhnf) | `Nf.t * rel_ideal -> rel_ideal` |
| val | [`nfHnfMod`](../sig/RNF.md#val-nfhnfmod) | `Nf.t * rel_ideal * Ideal.t -> rel_ideal` |
| val | [`nfSnf`](../sig/RNF.md#val-nfsnf) | `Nf.t * rel_ideal -> Ideal.t list` |
| val | [`normGroup`](../sig/RNF.md#val-normgroup) | `Bnf.t * (Ideal.t * bool vector) * Nf.elt vector -> {hnfRows : IntInf.int vector vector, index : IntInf.int option}` |
| val | [`polRed`](../sig/RNF.md#val-polred) | `Nf.t * Nf.elt vector -> Nf.elt vector list` |
| val | [`polRedAbs`](../sig/RNF.md#val-polredabs) | `Nf.t * Nf.elt vector -> Nf.elt vector` |
| val | [`polRedBest`](../sig/RNF.md#val-polredbest) | `Nf.t * Nf.elt vector -> Nf.elt vector` |
| val | [`pseudoBasis`](../sig/RNF.md#val-pseudobasis) | `t -> rel_ideal` |
| val | [`steinitz`](../sig/RNF.md#val-steinitz) | `Bnf.t * Nf.elt vector -> rel_ideal * Ideal.t` |

---

<sub>Generated by runedoc from lib/math/nf/rnf.sml; do not edit.</sub>
