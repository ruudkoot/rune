# structure Nf

[Number Fields](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **Nf**

|  |  |
| --- | --- |
| Signature | [`NF`](../sig/NF.md) |
| Status | required |
| Members | 75 |
| Tests | not listed |
| Source | [lib/math/nf/nf.sml](../../../../../lib/math/nf/nf.sml) |

## Synopsis

```sml
structure Nf :> NF
```

## Members

What each means is on [`NF`](../sig/NF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`elt`](../sig/NF.md#type-elt) | *a type of its own* |
| type | [`modpr`](../sig/NF.md#type-modpr) | *a type of its own* |
| type | [`prime_ideal`](../sig/NF.md#type-prime_ideal) | `{antiUniformizer : elt, e : int, f : int, gen : elt, p : IntInf.int}` |
| type | [`t`](../sig/NF.md#type-t) | *a type of its own* |
| val | [`algToBasis`](../sig/NF.md#val-algtobasis) | `t * RatPoly.t -> elt` |
| val | [`basis`](../sig/NF.md#val-basis) | `{maxPrimeOpt : IntInf.int option, poly : IntPoly.t} -> RatPoly.t vector` |
| val | [`basisToAlg`](../sig/NF.md#val-basistoalg) | `t * elt -> RatPoly.t` |
| val | [`bestApprNf`](../sig/NF.md#val-bestapprnf) | `int -> t * ComplexBall.t * IntInf.int -> elt` |
| val | [`certify`](../sig/NF.md#val-certify) | `t -> IntInf.int list` |
| val | [`codiff`](../sig/NF.md#val-codiff) | `t -> RatMat.t` |
| val | [`compositum`](../sig/NF.md#val-compositum) | `IntPoly.t * IntPoly.t -> {emb1 : RatPoly.t, emb2 : RatPoly.t, k : int, poly : IntPoly.t} list` |
| val | [`degree`](../sig/NF.md#val-degree) | `t -> int` |
| val | [`diff`](../sig/NF.md#val-diff) | `t -> IntMat.t` |
| val | [`disc`](../sig/NF.md#val-disc) | `{maxPrimeOpt : IntInf.int option, poly : IntPoly.t} -> IntInf.int` |
| val | [`discFactors`](../sig/NF.md#val-discfactors) | `IntPoly.t -> IntInf.int * {factors : (IntInf.int * int) list, provenance : MathError.provenance, sign : int}` |
| val | [`eltAdd`](../sig/NF.md#val-eltadd) | `t * elt * elt -> elt` |
| val | [`eltDiv`](../sig/NF.md#val-eltdiv) | `t * elt * elt -> elt` |
| val | [`eltDivModPr`](../sig/NF.md#val-eltdivmodpr) | `t * elt * elt * modpr -> elt` |
| val | [`eltDivRem`](../sig/NF.md#val-eltdivrem) | `t * elt * elt -> elt * elt` |
| val | [`eltEmbed`](../sig/NF.md#val-eltembed) | `int -> t * elt -> ComplexBall.t vector` |
| val | [`eltIsPower`](../sig/NF.md#val-eltispower) | `t * elt * int -> elt option` |
| val | [`eltIsSquare`](../sig/NF.md#val-eltissquare) | `t * elt -> elt option` |
| val | [`eltMul`](../sig/NF.md#val-eltmul) | `t * elt * elt -> elt` |
| val | [`eltMulModPr`](../sig/NF.md#val-eltmulmodpr) | `t * elt * elt * modpr -> elt` |
| val | [`eltNorm`](../sig/NF.md#val-eltnorm) | `t * elt -> Rational.t` |
| val | [`eltPow`](../sig/NF.md#val-eltpow) | `t * elt * IntInf.int -> elt` |
| val | [`eltPowModPr`](../sig/NF.md#val-eltpowmodpr) | `t * elt * IntInf.int * modpr -> elt` |
| val | [`eltReduce`](../sig/NF.md#val-eltreduce) | `t * elt * IntMat.t -> elt` |
| val | [`eltSign`](../sig/NF.md#val-eltsign) | `t * elt -> int vector` |
| val | [`eltSub`](../sig/NF.md#val-eltsub) | `t * elt * elt -> elt` |
| val | [`eltTrace`](../sig/NF.md#val-elttrace) | `t * elt -> Rational.t` |
| val | [`eltVal`](../sig/NF.md#val-eltval) | `t * elt * prime_ideal -> int option` |
| val | [`factorPoly`](../sig/NF.md#val-factorpoly) | `t * elt vector -> elt * (elt vector * int) list` |
| val | [`factorPolyMod`](../sig/NF.md#val-factorpolymod) | `t * elt vector * prime_ideal -> (elt vector * int) list` |
| val | [`fieldCtx`](../sig/NF.md#val-fieldctx) | `t -> {divF : elt * elt -> elt, fromRational : Rational.t -> elt, inv : elt -> elt, ring : {add : elt * elt -> elt, characteristic : IntInf.int, compare : elt * elt -> order, equal : elt * elt -> bool, fromInt : IntInf.int -> elt, invOpt : elt -> elt option, isCommutative : bool, isZero : elt -> bool, mul : elt * elt -> elt, name : string, neg : elt -> elt, one : elt, sub : elt * elt -> elt, toString : elt -> string, zero : elt}}` |
| val | [`fieldDisc`](../sig/NF.md#val-fielddisc) | `t -> IntInf.int` |
| val | [`fromCoords`](../sig/NF.md#val-fromcoords) | `Rational.t vector -> elt` |
| val | [`galoisApply`](../sig/NF.md#val-galoisapply) | `t * RatPoly.t * elt -> elt` |
| val | [`galoisConj`](../sig/NF.md#val-galoisconj) | `t -> RatPoly.t list` |
| val | [`hilbert`](../sig/NF.md#val-hilbert) | `t * elt * elt * prime_ideal option -> int` |
| val | [`index`](../sig/NF.md#val-index) | `t -> IntInf.int` |
| val | [`init`](../sig/NF.md#val-init) | `{partialMaxOrder : bool, poly : IntPoly.t, prec : int} -> t` |
| val | [`isIncl`](../sig/NF.md#val-isincl) | `t * t -> RatPoly.t list` |
| val | [`isIsom`](../sig/NF.md#val-isisom) | `t * t -> RatPoly.t list` |
| val | [`isLocalPower`](../sig/NF.md#val-islocalpower) | `t * prime_ideal * elt * int -> bool` |
| val | [`kerModPr`](../sig/NF.md#val-kermodpr) | `t * elt vector vector * modpr -> elt vector vector` |
| val | [`matAlgToBasis`](../sig/NF.md#val-matalgtobasis) | `t * RatPoly.t vector vector -> elt vector vector` |
| val | [`matBasisToAlg`](../sig/NF.md#val-matbasistoalg) | `t * elt vector vector -> RatPoly.t vector vector` |
| val | [`modPr`](../sig/NF.md#val-modpr) | `t * elt * modpr -> FiniteField.elt` |
| val | [`modPrInit`](../sig/NF.md#val-modprinit) | `t * prime_ideal -> modpr` |
| val | [`modPrLift`](../sig/NF.md#val-modprlift) | `t * FiniteField.elt * modpr -> elt` |
| val | [`modReverse`](../sig/NF.md#val-modreverse) | `RatPoly.t * RatPoly.t -> RatPoly.t` |
| val | [`newPrec`](../sig/NF.md#val-newprec) | `t * int -> t` |
| val | [`one`](../sig/NF.md#val-one) | `t -> elt` |
| val | [`pol`](../sig/NF.md#val-pol) | `t -> IntPoly.t` |
| val | [`polRed`](../sig/NF.md#val-polred) | `IntPoly.t -> IntPoly.t list` |
| val | [`polRedAbs`](../sig/NF.md#val-polredabs) | `IntPoly.t -> IntPoly.t * RatPoly.t` |
| val | [`polRedBest`](../sig/NF.md#val-polredbest) | `IntPoly.t -> IntPoly.t * RatPoly.t` |
| val | [`polRedOrd`](../sig/NF.md#val-polredord) | `IntPoly.t -> IntPoly.t list` |
| val | [`polSturm`](../sig/NF.md#val-polsturm) | `t * elt vector * (Rational.t * Rational.t) option -> int vector` |
| val | [`polTschirnhaus`](../sig/NF.md#val-poltschirnhaus) | `Random.gen * IntPoly.t -> IntPoly.t * Random.gen` |
| val | [`roots`](../sig/NF.md#val-roots) | `t -> ComplexBall.t vector` |
| val | [`rootsOf1`](../sig/NF.md#val-rootsof1) | `t -> int * elt` |
| val | [`rootsPoly`](../sig/NF.md#val-rootspoly) | `t * elt vector -> elt list` |
| val | [`sign`](../sig/NF.md#val-sign) | `t -> int * int` |
| val | [`solveModPr`](../sig/NF.md#val-solvemodpr) | `t * elt vector vector * elt vector * modpr -> elt vector option` |
| val | [`splittingField`](../sig/NF.md#val-splittingfield) | `IntPoly.t * int option -> IntPoly.t` |
| val | [`subfields`](../sig/NF.md#val-subfields) | `t * int option -> (IntPoly.t * RatPoly.t) list` |
| val | [`subfieldsCm`](../sig/NF.md#val-subfieldscm) | `t -> (IntPoly.t * RatPoly.t) option` |
| val | [`subfieldsMax`](../sig/NF.md#val-subfieldsmax) | `t -> (IntPoly.t * RatPoly.t) list` |
| val | [`t2Matrix`](../sig/NF.md#val-t2matrix) | `t -> BallLinAlg.real_mat` |
| val | [`toCoords`](../sig/NF.md#val-tocoords) | `elt -> Rational.t vector` |
| val | [`weilHeight`](../sig/NF.md#val-weilheight) | `int -> t * elt -> RealBall.t` |
| val | [`zero`](../sig/NF.md#val-zero) | `t -> elt` |
| val | [`zk`](../sig/NF.md#val-zk) | `t -> RatPoly.t vector` |

---

<sub>Generated by runedoc from lib/math/nf/nf.sml; do not edit.</sub>
