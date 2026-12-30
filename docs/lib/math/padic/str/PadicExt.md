# structure PadicExt

[p-adic Numbers and Local Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **PadicExt**

|  |  |
| --- | --- |
| Signature | [`PADIC_EXT`](../sig/PADIC_EXT.md) |
| Status | required |
| Members | 70 |
| Tests | not listed |
| Source | [lib/math/padic/padic\_ext.sml](../../../../../lib/math/padic/padic_ext.sml) |

## Synopsis

```sml
structure PadicExt :> PADIC_EXT
```

## Members

What each means is on [`PADIC_EXT`](../sig/PADIC_EXT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`artin_symbol`](../sig/PADIC_EXT.md#type-artin_symbol) | `{applyOpt : (elt -> elt) option, frobExp : int, isTrivial : bool, rootOfUnity : elt}` |
| type | [`elt`](../sig/PADIC_EXT.md#type-elt) | *a type of its own* |
| type | [`ext`](../sig/PADIC_EXT.md#type-ext) | *a type of its own* |
| datatype | [`prec_mode`](../sig/PADIC_EXT.md#type-prec_mode) | `FixedPrec` &#124; `FreePrec` |
| val | [`absPrec`](../sig/PADIC_EXT.md#val-absprec) | `elt -> int` |
| val | [`add`](../sig/PADIC_EXT.md#val-add) | `ext * elt * elt -> elt` |
| val | [`baseField`](../sig/PADIC_EXT.md#val-basefield) | `IntInf.int * prec_mode -> ext` |
| val | [`changePrec`](../sig/PADIC_EXT.md#val-changeprec) | `ext * elt * int -> elt` |
| val | [`charPoly`](../sig/PADIC_EXT.md#val-charpoly) | `ext * elt -> Padic.t vector` |
| val | [`defaultPrec`](../sig/PADIC_EXT.md#val-defaultprec) | `ext -> int` |
| val | [`degree`](../sig/PADIC_EXT.md#val-degree) | `ext -> int` |
| val | [`differentVal`](../sig/PADIC_EXT.md#val-differentval) | `ext -> int` |
| val | [`discVal`](../sig/PADIC_EXT.md#val-discval) | `ext -> int` |
| val | [`divF`](../sig/PADIC_EXT.md#val-divf) | `ext * elt * elt -> elt` |
| val | [`eisensteinPoly`](../sig/PADIC_EXT.md#val-eisensteinpoly) | `ext -> elt vector` |
| val | [`embedFromUnram`](../sig/PADIC_EXT.md#val-embedfromunram) | `ext * elt -> elt` |
| val | [`equalToPrec`](../sig/PADIC_EXT.md#val-equaltoprec) | `ext * elt * elt * int -> bool` |
| val | [`evalPoly`](../sig/PADIC_EXT.md#val-evalpoly) | `ext * elt vector * elt -> elt` |
| val | [`factor`](../sig/PADIC_EXT.md#val-factor) | `ext * elt vector -> elt * (elt vector * int) list` |
| val | [`fieldCtx`](../sig/PADIC_EXT.md#val-fieldctx) | `ext -> {divF : elt * elt -> elt, fromRational : Rational.t -> elt, inv : elt -> elt, ring : {add : elt * elt -> elt, characteristic : IntInf.int, compare : elt * elt -> order, equal : elt * elt -> bool, fromInt : IntInf.int -> elt, invOpt : elt -> elt option, isCommutative : bool, isZero : elt -> bool, mul : elt * elt -> elt, name : string, neg : elt -> elt, one : elt, sub : elt * elt -> elt, toString : elt -> string, zero : elt}}` |
| val | [`frobenius`](../sig/PADIC_EXT.md#val-frobenius) | `ext * elt * int -> elt` |
| val | [`fromInt`](../sig/PADIC_EXT.md#val-fromint) | `ext * IntInf.int -> elt` |
| val | [`fromIntPrec`](../sig/PADIC_EXT.md#val-fromintprec) | `ext * IntInf.int * int -> elt` |
| val | [`fromPadic`](../sig/PADIC_EXT.md#val-frompadic) | `ext * Padic.t -> elt` |
| val | [`fromRat`](../sig/PADIC_EXT.md#val-fromrat) | `ext * Rational.t -> elt` |
| val | [`fromRatPrec`](../sig/PADIC_EXT.md#val-fromratprec) | `ext * Rational.t * int -> elt` |
| val | [`fromTowerCoeffs`](../sig/PADIC_EXT.md#val-fromtowercoeffs) | `ext * IntInf.int vector vector * int -> elt` |
| val | [`hilbertSymbol`](../sig/PADIC_EXT.md#val-hilbertsymbol) | `ext * elt * elt -> int` |
| val | [`inertiaDeg`](../sig/PADIC_EXT.md#val-inertiadeg) | `ext -> int` |
| val | [`inv`](../sig/PADIC_EXT.md#val-inv) | `ext * elt -> elt` |
| val | [`isLocalNorm`](../sig/PADIC_EXT.md#val-islocalnorm) | `ext * Padic.t -> bool` |
| val | [`isZero`](../sig/PADIC_EXT.md#val-iszero) | `elt -> bool` |
| val | [`liftFromResidue`](../sig/PADIC_EXT.md#val-liftfromresidue) | `ext * FiniteField.elt -> elt` |
| val | [`localArtinSymbol`](../sig/PADIC_EXT.md#val-localartinsymbol) | `ext * Padic.t -> artin_symbol` |
| val | [`localConductor`](../sig/PADIC_EXT.md#val-localconductor) | `ext -> int` |
| val | [`minPoly`](../sig/PADIC_EXT.md#val-minpoly) | `ext * elt -> Padic.t vector` |
| val | [`mul`](../sig/PADIC_EXT.md#val-mul) | `ext * elt * elt -> elt` |
| val | [`neg`](../sig/PADIC_EXT.md#val-neg) | `ext * elt -> elt` |
| val | [`norm`](../sig/PADIC_EXT.md#val-norm) | `ext * elt -> Padic.t` |
| val | [`normGroupIndex`](../sig/PADIC_EXT.md#val-normgroupindex) | `ext -> int` |
| val | [`one`](../sig/PADIC_EXT.md#val-one) | `ext -> elt` |
| val | [`pow`](../sig/PADIC_EXT.md#val-pow) | `ext * elt * IntInf.int -> elt` |
| val | [`precMode`](../sig/PADIC_EXT.md#val-precmode) | `ext -> prec_mode` |
| val | [`prime`](../sig/PADIC_EXT.md#val-prime) | `ext -> IntInf.int` |
| val | [`ramIndex`](../sig/PADIC_EXT.md#val-ramindex) | `ext -> int` |
| val | [`ratValuation`](../sig/PADIC_EXT.md#val-ratvaluation) | `ext * elt -> Rational.t` |
| val | [`reduceToResidue`](../sig/PADIC_EXT.md#val-reducetoresidue) | `ext * elt -> FiniteField.elt` |
| val | [`relPrec`](../sig/PADIC_EXT.md#val-relprec) | `elt -> int` |
| val | [`residueField`](../sig/PADIC_EXT.md#val-residuefield) | `ext -> FiniteField.field` |
| val | [`roots`](../sig/PADIC_EXT.md#val-roots) | `ext * elt vector -> (elt * int) list` |
| val | [`sqrtOpt`](../sig/PADIC_EXT.md#val-sqrtopt) | `ext * elt -> elt option` |
| val | [`sub`](../sig/PADIC_EXT.md#val-sub) | `ext * elt * elt -> elt` |
| val | [`tameHilbertSymbol`](../sig/PADIC_EXT.md#val-tamehilbertsymbol) | `ext * elt * elt * int -> elt` |
| val | [`teichmuller`](../sig/PADIC_EXT.md#val-teichmuller) | `ext * elt -> elt` |
| val | [`toString`](../sig/PADIC_EXT.md#val-tostring) | `ext * elt -> string` |
| val | [`toUnitCoeffs`](../sig/PADIC_EXT.md#val-tounitcoeffs) | `ext * elt -> IntInf.int vector vector` |
| val | [`totallyRamified`](../sig/PADIC_EXT.md#val-totallyramified) | `ext * IntPoly.t -> ext` |
| val | [`totallyRamifiedOver`](../sig/PADIC_EXT.md#val-totallyramifiedover) | `ext * elt vector -> ext` |
| val | [`trace`](../sig/PADIC_EXT.md#val-trace) | `ext * elt -> Padic.t` |
| val | [`uniformizer`](../sig/PADIC_EXT.md#val-uniformizer) | `ext -> elt` |
| val | [`unramGen`](../sig/PADIC_EXT.md#val-unramgen) | `ext -> elt` |
| val | [`unramPoly`](../sig/PADIC_EXT.md#val-unrampoly) | `ext -> IntPoly.t` |
| val | [`unramSubfield`](../sig/PADIC_EXT.md#val-unramsubfield) | `ext -> ext` |
| val | [`unramified`](../sig/PADIC_EXT.md#val-unramified) | `IntInf.int * int * prec_mode -> ext` |
| val | [`unramifiedFromPoly`](../sig/PADIC_EXT.md#val-unramifiedfrompoly) | `IntInf.int * IntPoly.t * prec_mode -> ext` |
| val | [`valRingDivRem`](../sig/PADIC_EXT.md#val-valringdivrem) | `ext * elt * elt -> elt * elt` |
| val | [`valRingEuclideanCtx`](../sig/PADIC_EXT.md#val-valringeuclideanctx) | `ext -> {divRem : elt * elt -> elt * elt, exactDiv : elt * elt -> elt option, gcd : elt * elt -> elt, gcdExt : elt * elt -> {g : elt, u : elt, v : elt}, ring : {add : elt * elt -> elt, characteristic : IntInf.int, compare : elt * elt -> order, equal : elt * elt -> bool, fromInt : IntInf.int -> elt, invOpt : elt -> elt option, isCommutative : bool, isZero : elt -> bool, mul : elt * elt -> elt, name : string, neg : elt -> elt, one : elt, sub : elt * elt -> elt, toString : elt -> string, zero : elt}, unitNormal : elt -> {canonical : elt, unitPart : elt}}` |
| val | [`valuation`](../sig/PADIC_EXT.md#val-valuation) | `elt -> int` |
| val | [`valuedFieldCtx`](../sig/PADIC_EXT.md#val-valuedfieldctx) | `ext -> {field : {divF : elt * elt -> elt, fromRational : Rational.t -> elt, inv : elt -> elt, ring : {add : elt * elt -> elt, characteristic : IntInf.int, compare : elt * elt -> order, equal : elt * elt -> bool, fromInt : IntInf.int -> elt, invOpt : elt -> elt option, isCommutative : bool, isZero : elt -> bool, mul : elt * elt -> elt, name : string, neg : elt -> elt, one : elt, sub : elt * elt -> elt, toString : elt -> string, zero : elt}}, precision : elt -> int option, valuation : elt -> int option}` |
| val | [`zero`](../sig/PADIC_EXT.md#val-zero) | `ext * int -> elt` |

---

<sub>Generated by runedoc from lib/math/padic/padic\_ext.sml; do not edit.</sub>
