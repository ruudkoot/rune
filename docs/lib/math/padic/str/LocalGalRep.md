# structure LocalGalRep

[p-adic Numbers and Local Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **LocalGalRep**

|  |  |
| --- | --- |
| Signature | [`LOCAL_GAL_REP`](../sig/LOCAL_GAL_REP.md) |
| Status | required |
| Members | 43 |
| Tests | not listed |
| Source | [lib/math/padic/local\_gal\_rep.sml](../../../../../lib/math/padic/local_gal_rep.sml) |

## Synopsis

```sml
structure LocalGalRep :> LOCAL_GAL_REP
```

## Members

What each means is on [`LOCAL_GAL_REP`](../sig/LOCAL_GAL_REP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`inertia_invariants`](../sig/LOCAL_GAL_REP.md#type-inertia_invariants) | `{frobEigenvalues : ComplexBall.t list, inertiaDim : int, monodromyKerDim : int}` |
| type | [`rep`](../sig/LOCAL_GAL_REP.md#type-rep) | *a type of its own* |
| val | [`archimedeanRootNumberSign`](../sig/LOCAL_GAL_REP.md#val-archimedeanrootnumbersign) | `bool -> ComplexBall.t` |
| val | [`artinConductor`](../sig/LOCAL_GAL_REP.md#val-artinconductor) | `rep -> int` |
| val | [`cyclotomicChar`](../sig/LOCAL_GAL_REP.md#val-cyclotomicchar) | `IntInf.int * int -> rep` |
| val | [`cyclotomicTwist`](../sig/LOCAL_GAL_REP.md#val-cyclotomictwist) | `rep * int -> rep` |
| val | [`detAtNegOne`](../sig/LOCAL_GAL_REP.md#val-detatnegone) | `int -> rep -> ComplexBall.t` |
| val | [`determinant`](../sig/LOCAL_GAL_REP.md#val-determinant) | `rep -> rep` |
| val | [`dimension`](../sig/LOCAL_GAL_REP.md#val-dimension) | `rep -> int` |
| val | [`directSum`](../sig/LOCAL_GAL_REP.md#val-directsum) | `rep * rep -> rep` |
| val | [`dual`](../sig/LOCAL_GAL_REP.md#val-dual) | `rep -> rep` |
| val | [`epsilonFactor`](../sig/LOCAL_GAL_REP.md#val-epsilonfactor) | `int -> rep -> ComplexBall.t` |
| val | [`eulerFactor`](../sig/LOCAL_GAL_REP.md#val-eulerfactor) | `int -> rep -> ComplexBall.t vector` |
| val | [`eulerFactorRatOpt`](../sig/LOCAL_GAL_REP.md#val-eulerfactorratopt) | `rep -> RatPoly.t option` |
| val | [`frobeniusSemisimplify`](../sig/LOCAL_GAL_REP.md#val-frobeniussemisimplify) | `rep -> rep` |
| val | [`fromDirichletCharAtPrime`](../sig/LOCAL_GAL_REP.md#val-fromdirichletcharatprime) | `IntInf.int * ZnStar.group * ZnStar.dchar -> rep` |
| val | [`fromLocalFieldChar`](../sig/LOCAL_GAL_REP.md#val-fromlocalfieldchar) | `{dim : int, frobValsOpt : ComplexBall.t list option, localField : LocalField.field, traceVals : Rational.t vector} -> rep` |
| val | [`fromLocalFieldRegular`](../sig/LOCAL_GAL_REP.md#val-fromlocalfieldregular) | `LocalField.field -> rep` |
| val | [`fromUnramMatrices`](../sig/LOCAL_GAL_REP.md#val-fromunrammatrices) | `IntInf.int * ComplexBall.t vector vector * ComplexBall.t vector vector -> rep` |
| val | [`inducedQuad`](../sig/LOCAL_GAL_REP.md#val-inducedquad) | `{condExp : int, frobVal : ComplexBall.t, quadField : LocalField.field, unitPhase : PadicExt.elt -> Rational.t} -> rep` |
| val | [`inducedQuadTame`](../sig/LOCAL_GAL_REP.md#val-inducedquadtame) | `{expK : int, frobVal : ComplexBall.t, orderM : int, quadField : LocalField.field} -> rep` |
| val | [`inducedQuadUnram`](../sig/LOCAL_GAL_REP.md#val-inducedquadunram) | `LocalField.field * ComplexBall.t -> rep` |
| val | [`inertiaDim`](../sig/LOCAL_GAL_REP.md#val-inertiadim) | `rep -> int` |
| val | [`inertiaInvariants`](../sig/LOCAL_GAL_REP.md#val-inertiainvariants) | `int -> rep -> inertia_invariants` |
| val | [`inertiaMonodromyDim`](../sig/LOCAL_GAL_REP.md#val-inertiamonodromydim) | `rep -> int` |
| val | [`isSemisimple`](../sig/LOCAL_GAL_REP.md#val-issemisimple) | `rep -> bool` |
| val | [`isTamelyRamified`](../sig/LOCAL_GAL_REP.md#val-istamelyramified) | `rep -> bool` |
| val | [`isUnramified`](../sig/LOCAL_GAL_REP.md#val-isunramified) | `rep -> bool` |
| val | [`localChar`](../sig/LOCAL_GAL_REP.md#val-localchar) | `IntInf.int * ComplexBall.t * ZnStar.group * ZnStar.dchar -> rep` |
| val | [`prime`](../sig/LOCAL_GAL_REP.md#val-prime) | `rep -> IntInf.int` |
| val | [`principalSeries`](../sig/LOCAL_GAL_REP.md#val-principalseries) | `rep * rep -> rep` |
| val | [`rootNumber`](../sig/LOCAL_GAL_REP.md#val-rootnumber) | `int -> rep -> ComplexBall.t` |
| val | [`special`](../sig/LOCAL_GAL_REP.md#val-special) | `int * rep -> rep` |
| val | [`steinberg`](../sig/LOCAL_GAL_REP.md#val-steinberg) | `IntInf.int * int -> rep` |
| val | [`swanConductor`](../sig/LOCAL_GAL_REP.md#val-swanconductor) | `rep -> int` |
| val | [`tameChar`](../sig/LOCAL_GAL_REP.md#val-tamechar) | `IntInf.int * ComplexBall.t * int * int -> rep` |
| val | [`tensor`](../sig/LOCAL_GAL_REP.md#val-tensor) | `rep * rep -> rep` |
| val | [`toString`](../sig/LOCAL_GAL_REP.md#val-tostring) | `rep -> string` |
| val | [`trivial`](../sig/LOCAL_GAL_REP.md#val-trivial) | `IntInf.int -> rep` |
| val | [`twist`](../sig/LOCAL_GAL_REP.md#val-twist) | `rep * rep -> rep` |
| val | [`twistUnram`](../sig/LOCAL_GAL_REP.md#val-twistunram) | `rep * ComplexBall.t -> rep` |
| val | [`unramifiedChar`](../sig/LOCAL_GAL_REP.md#val-unramifiedchar) | `IntInf.int * ComplexBall.t -> rep` |
| val | [`unramifiedCharRat`](../sig/LOCAL_GAL_REP.md#val-unramifiedcharrat) | `IntInf.int * Rational.t -> rep` |

---

<sub>Generated by runedoc from lib/math/padic/local\_gal\_rep.sml; do not edit.</sub>
