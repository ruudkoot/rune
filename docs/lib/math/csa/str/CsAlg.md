# structure CsAlg

[Central Simple Algebras](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **CsAlg**

|  |  |
| --- | --- |
| Signature | [`CS_ALG`](../sig/CS_ALG.md) |
| Status | required |
| Members | 62 |
| Tests | not listed |
| Source | [lib/math/csa/cs\_alg.sml](../../../../../lib/math/csa/cs_alg.sml) |

## Synopsis

```sml
structure CsAlg :> CS_ALG
```

## Members

What each means is on [`CS_ALG`](../sig/CS_ALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`elt`](../sig/CS_ALG.md#type-elt) | *a type of its own* |
| type | [`lattice`](../sig/CS_ALG.md#type-lattice) | *a type of its own* |
| type | [`modpr`](../sig/CS_ALG.md#type-modpr) | *a type of its own* |
| datatype | [`place`](../sig/CS_ALG.md#type-place) | `FinitePlace` &#124; `RealPlace` |
| type | [`t`](../sig/CS_ALG.md#type-t) | *a type of its own* |
| val | [`add`](../sig/CS_ALG.md#val-add) | `t * elt * elt -> elt` |
| val | [`algToBasis`](../sig/CS_ALG.md#val-algtobasis) | `t * elt -> Rational.t vector` |
| val | [`aut`](../sig/CS_ALG.md#val-aut) | `t -> Nf.elt vector` |
| val | [`bElem`](../sig/CS_ALG.md#val-belem) | `t -> Nf.elt` |
| val | [`basis`](../sig/CS_ALG.md#val-basis) | `t -> RatMat.t` |
| val | [`basisToAlg`](../sig/CS_ALG.md#val-basistoalg) | `t * Rational.t vector -> elt` |
| val | [`basisToQuat`](../sig/CS_ALG.md#val-basistoquat) | `t * Rational.t vector -> Nf.elt vector` |
| val | [`centerNf`](../sig/CS_ALG.md#val-centernf) | `t -> Nf.t` |
| val | [`charPoly`](../sig/CS_ALG.md#val-charpoly) | `t * elt -> Nf.elt vector` |
| val | [`degree`](../sig/CS_ALG.md#val-degree) | `t -> int` |
| val | [`disc`](../sig/CS_ALG.md#val-disc) | `t -> IntInf.int` |
| val | [`eichlerBasis`](../sig/CS_ALG.md#val-eichlerbasis) | `t * Ideal.t -> lattice` |
| val | [`eltFromNf`](../sig/CS_ALG.md#val-eltfromnf) | `t * Nf.elt -> elt` |
| val | [`hasse`](../sig/CS_ALG.md#val-hasse) | `t * place -> Rational.t` |
| val | [`hasseFinite`](../sig/CS_ALG.md#val-hassefinite) | `t -> ({antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} * Rational.t) list` |
| val | [`hasseInf`](../sig/CS_ALG.md#val-hasseinf) | `t -> Rational.t vector` |
| val | [`index`](../sig/CS_ALG.md#val-index) | `t * place option -> int` |
| val | [`initCyclic`](../sig/CS_ALG.md#val-initcyclic) | `{aut : Nf.elt vector, b : Nf.elt, center : Nf.t, maxOrder : bool, relPoly : Nf.elt vector} -> t` |
| val | [`initFromHasse`](../sig/CS_ALG.md#val-initfromhasse) | `{center : Nf.t, degree : int, finiteHasse : ({antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} * int) list, maxOrder : bool, realHasse : int vector} -> t` |
| val | [`initQuaternion`](../sig/CS_ALG.md#val-initquaternion) | `{a : Nf.elt, b : Nf.elt, center : Nf.t, maxOrder : bool} -> t` |
| val | [`invBasis`](../sig/CS_ALG.md#val-invbasis) | `t -> RatMat.t` |
| val | [`invOpt`](../sig/CS_ALG.md#val-invopt) | `t * elt -> elt option` |
| val | [`isQuatAlg`](../sig/CS_ALG.md#val-isquatalg) | `t -> (Nf.elt * Nf.elt) option` |
| val | [`isRamified`](../sig/CS_ALG.md#val-isramified) | `t * place -> bool` |
| val | [`isSplit`](../sig/CS_ALG.md#val-issplit) | `t -> bool` |
| val | [`latAdd`](../sig/CS_ALG.md#val-latadd) | `t * lattice * lattice -> lattice` |
| val | [`latContains`](../sig/CS_ALG.md#val-latcontains) | `t * lattice * elt -> IntInf.int vector option` |
| val | [`latElement`](../sig/CS_ALG.md#val-latelement) | `t * lattice * IntInf.int vector -> elt` |
| val | [`latHnf`](../sig/CS_ALG.md#val-lathnf) | `t * RatMat.t -> lattice` |
| val | [`latIndex`](../sig/CS_ALG.md#val-latindex) | `t * lattice * lattice -> Rational.t` |
| val | [`latInter`](../sig/CS_ALG.md#val-latinter) | `t * lattice * lattice -> lattice` |
| val | [`latLeftTransporter`](../sig/CS_ALG.md#val-latlefttransporter) | `t * lattice * lattice -> lattice` |
| val | [`latMul`](../sig/CS_ALG.md#val-latmul) | `t * lattice * lattice -> lattice` |
| val | [`latRightTransporter`](../sig/CS_ALG.md#val-latrighttransporter) | `t * lattice * lattice -> lattice` |
| val | [`latSubset`](../sig/CS_ALG.md#val-latsubset) | `t * lattice * lattice -> IntInf.int option` |
| val | [`makeIntegral`](../sig/CS_ALG.md#val-makeintegral) | `RatMat.t vector * bool -> IntMat.t vector * IntInf.int` |
| val | [`modPr`](../sig/CS_ALG.md#val-modpr) | `t * elt * modpr -> FiniteField.elt vector vector` |
| val | [`modPrInit`](../sig/CS_ALG.md#val-modprinit) | `t * {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} -> modpr` |
| val | [`modPrLift`](../sig/CS_ALG.md#val-modprlift) | `t * FiniteField.elt vector vector * modpr -> elt` |
| val | [`mul`](../sig/CS_ALG.md#val-mul) | `t * elt * elt -> elt` |
| val | [`neg`](../sig/CS_ALG.md#val-neg) | `t * elt -> elt` |
| val | [`newPrec`](../sig/CS_ALG.md#val-newprec) | `t * int -> t` |
| val | [`norm`](../sig/CS_ALG.md#val-norm) | `t * elt -> Nf.elt` |
| val | [`one`](../sig/CS_ALG.md#val-one) | `t -> elt` |
| val | [`pow`](../sig/CS_ALG.md#val-pow) | `t * elt * IntInf.int -> elt` |
| val | [`quatToBasis`](../sig/CS_ALG.md#val-quattobasis) | `t * Nf.elt vector -> Rational.t vector` |
| val | [`ramifiedPlaces`](../sig/CS_ALG.md#val-ramifiedplaces) | `t -> place list` |
| val | [`relMulTable`](../sig/CS_ALG.md#val-relmultable) | `t -> Nf.elt vector vector vector` |
| val | [`relQuatHook`](../sig/CS_ALG.md#val-relquathook) | `{isDivision : AssocAlg.t -> bool option, isIsom : AssocAlg.t * AssocAlg.t -> RatMat.t option}` |
| val | [`skolemNoether`](../sig/CS_ALG.md#val-skolemnoether) | `t * (elt -> elt) -> elt` |
| val | [`split`](../sig/CS_ALG.md#val-split) | `t -> (elt -> Nf.elt vector vector) option` |
| val | [`splittingData`](../sig/CS_ALG.md#val-splittingdata) | `t -> Rnf.t * Nf.elt vector * Nf.elt` |
| val | [`splittingField`](../sig/CS_ALG.md#val-splittingfield) | `t -> Rnf.t` |
| val | [`sqr`](../sig/CS_ALG.md#val-sqr) | `t * elt -> elt` |
| val | [`sub`](../sig/CS_ALG.md#val-sub) | `t * elt * elt -> elt` |
| val | [`trace`](../sig/CS_ALG.md#val-trace) | `t * elt -> Nf.elt` |
| val | [`zero`](../sig/CS_ALG.md#val-zero) | `t -> elt` |

---

<sub>Generated by runedoc from lib/math/csa/cs\_alg.sml; do not edit.</sub>
