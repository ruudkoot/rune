# signature QUAT_ALG

[Central Simple Algebras](../README.md) &rsaquo; Mathematics &rsaquo; **QUAT_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 222 of 222 entries documented |
| Tests | not listed |
| Source | [lib/math/csa/quat\_alg\_sig.sml](../../../../../lib/math/csa/quat_alg_sig.sml) |

## Synopsis

```sml
signature QUAT_ALG
structure QuatAlg :> QUAT_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`QuatAlg`](../str/QuatAlg.md) |  | [lib/math/csa/quat\_alg.sml](../../../../../lib/math/csa/quat_alg.sml) |

Quaternion algebras `(a, b)_K` (char \<\> 2) and Artin-Schreier `[a, b)_K`
(char = 2) over `Q`, number fields `K`, and rational function fields `K(t)`:
Hilbert symbols, ramified places, explicit matrix-ring splitting, maximal
and Eichler orders ([`ModDed`](../../nf/str/ModDed.md) pseudomatrices over `O_K` and `K[t]` HNF),
Kirschmer-Voight `p`\-neighbor left ideal classes, Eichler mass formula,
definite unit groups, theta series, and norm conics (Magma V2.30 H95).

**Equivalents** Magma V2.30 H95 `QuaternionAlgebra`, `QuaternionOrder`,
`MaximalOrder`, `Order`, `Discriminant`, `Level`, `RamifiedPlaces`,
`HilbertSymbol`, `IsMatrixRing`, `IsDefinite`, `IsMaximal`, `IsEichler`,
`pMaximalOrder`, `LeftIdealClasses`, `ClassNumber`, `Mass`, `Units`,
`LeftOrder`, `RightOrder`, `Norm`, `Conjugate`, `ConnectingIdeal`,
`IsIsomorphic`, `NormSpace`, `Conic`, `ThetaSeries`.

## Contents

[Types](#types) &middot;
[Quaternion algebras over \`Q\`](#quaternion-algebras-over-q) &middot;
[Maximal and Eichler orders, ideals, classes, units, and theta series over \`Q\`](#maximal-and-eichler-orders-ideals-classes-units-and-theta-series-over-q) &middot;
[Quaternion algebras and orders over number fields \`K\`](#quaternion-algebras-and-orders-over-number-fields-k) &middot;
[Quaternion algebras and orders over rational function fields \`K(t)\`](#quaternion-algebras-and-orders-over-rational-function-fields-kt)

## Interface

<pre>
signature QUAT_ALG =
sig
  type <a href="#type-quat_q">quat_q</a>
  eqtype <a href="#type-elt_q">elt_q</a>
  type <a href="#type-order_q">order_q</a>
  type <a href="#type-ideal_q">ideal_q</a>
  datatype <a href="#type-q_place">q_place</a> =
      <a href="#con-finiteq">FiniteQ</a> of IntInf.int
    | <a href="#con-infq">InfQ</a>
  type <a href="#type-matrix_iso_q">matrix_iso_q</a> = {
    <a href="#fld-matrix_iso_q.tomatrix">toMatrix</a> : elt_q -&gt; RatMat.t,
    <a href="#fld-matrix_iso_q.frommatrix">fromMatrix</a> : RatMat.t -&gt; elt_q
  }
  type <a href="#type-quat_nf">quat_nf</a>
  eqtype <a href="#type-elt_nf">elt_nf</a>
  type <a href="#type-order_nf">order_nf</a>
  type <a href="#type-ideal_nf">ideal_nf</a>
  datatype <a href="#type-nf_place">nf_place</a> =
      <a href="#con-finitenf">FiniteNf</a> of Nf.prime_ideal
    | <a href="#con-realnf">RealNf</a> of int
  type <a href="#type-matrix_iso_nf">matrix_iso_nf</a> = {
    <a href="#fld-matrix_iso_nf.tomatrix">toMatrix</a> : elt_nf -&gt; Nf.elt MatCtx.mat,
    <a href="#fld-matrix_iso_nf.frommatrix">fromMatrix</a> : Nf.elt MatCtx.mat -&gt; elt_nf
  }
  type 'a <a href="#type-quat_fun">quat_fun</a>
  type 'a <a href="#type-elt_fun">elt_fun</a>
  type 'a <a href="#type-order_fun">order_fun</a>
  type 'a <a href="#type-ideal_fun">ideal_fun</a>
  datatype 'a <a href="#type-fun_place">fun_place</a> =
      <a href="#con-finitefunplace">FiniteFunPlace</a> of 'a PolyCtx.poly
    | <a href="#con-inffunplace">InfFunPlace</a>
  type 'a <a href="#type-matrix_iso_fun">matrix_iso_fun</a> = {
    <a href="#fld-matrix_iso_fun.tomatrix">toMatrix</a> : 'a elt_fun -&gt; 'a RatFunField.uni_elt MatCtx.mat,
    <a href="#fld-matrix_iso_fun.frommatrix">fromMatrix</a> : 'a RatFunField.uni_elt MatCtx.mat -&gt; 'a elt_fun
  }
  val <a href="#val-fromhilbertq">fromHilbertQ</a> : Rational.t * Rational.t -&gt; quat_q
  val <a href="#val-fromdiscq">fromDiscQ</a> : IntInf.int list * bool -&gt; quat_q
  val <a href="#val-paramsq">paramsQ</a> : quat_q -&gt; Rational.t * Rational.t
  val <a href="#val-zeroq">zeroQ</a> : quat_q -&gt; elt_q
  val <a href="#val-oneq">oneQ</a> : quat_q -&gt; elt_q
  val <a href="#val-igenq">iGenQ</a> : quat_q -&gt; elt_q
  val <a href="#val-jgenq">jGenQ</a> : quat_q -&gt; elt_q
  val <a href="#val-kgenq">kGenQ</a> : quat_q -&gt; elt_q
  val <a href="#val-frombaseq">fromBaseQ</a> : quat_q * Rational.t -&gt; elt_q
  val <a href="#val-fromcoordsq">fromCoordsQ</a> : Rational.t * Rational.t * Rational.t * Rational.t -&gt; elt_q
  val <a href="#val-tocoordsq">toCoordsQ</a> : elt_q -&gt; Rational.t * Rational.t * Rational.t * Rational.t
  val <a href="#val-addq">addQ</a> : quat_q * elt_q * elt_q -&gt; elt_q
  val <a href="#val-subq">subQ</a> : quat_q * elt_q * elt_q -&gt; elt_q
  val <a href="#val-negq">negQ</a> : quat_q * elt_q -&gt; elt_q
  val <a href="#val-scaleq">scaleQ</a> : quat_q * Rational.t * elt_q -&gt; elt_q
  val <a href="#val-mulq">mulQ</a> : quat_q * elt_q * elt_q -&gt; elt_q
  val <a href="#val-sqrq">sqrQ</a> : quat_q * elt_q -&gt; elt_q
  val <a href="#val-powq">powQ</a> : quat_q * elt_q * IntInf.int -&gt; elt_q
  val <a href="#val-invoptq">invOptQ</a> : quat_q * elt_q -&gt; elt_q option
  val <a href="#val-traceq">traceQ</a> : quat_q * elt_q -&gt; Rational.t
  val <a href="#val-normq">normQ</a> : quat_q * elt_q -&gt; Rational.t
  val <a href="#val-conjugateq">conjugateQ</a> : quat_q * elt_q -&gt; elt_q
  val <a href="#val-charpolyq">charPolyQ</a> : quat_q * elt_q -&gt; RatPoly.t
  val <a href="#val-hilbertsymbolq">hilbertSymbolQ</a> : Rational.t * Rational.t * q_place -&gt; int
  val <a href="#val-ramifiedplacesq">ramifiedPlacesQ</a> : quat_q -&gt; q_place list
  val <a href="#val-discriminantq">discriminantQ</a> : quat_q -&gt; IntInf.int
  val <a href="#val-isdefiniteq">isDefiniteQ</a> : quat_q -&gt; bool
  val <a href="#val-issplitq">isSplitQ</a> : quat_q -&gt; bool
  val <a href="#val-ismatrixringq">isMatrixRingQ</a> : quat_q -&gt; matrix_iso_q option
  val <a href="#val-normspaceq">normSpaceQ</a> : quat_q -&gt; RatMat.t
  val <a href="#val-normconicq">normConicQ</a> : quat_q -&gt; RatMat.t
  val <a href="#val-tocsalgq">toCsAlgQ</a> : quat_q -&gt; CsAlg.t
  val <a href="#val-orderfrombasisq">orderFromBasisQ</a> : quat_q * elt_q vector -&gt; order_q
  val <a href="#val-maximalorderq">maximalOrderQ</a> : quat_q -&gt; order_q
  val <a href="#val-eichlerorderq">eichlerOrderQ</a> : order_q * IntInf.int -&gt; order_q
  val <a href="#val-pmaximalorderq">pMaximalOrderQ</a> : order_q * IntInf.int -&gt; order_q
  val <a href="#val-orderintersectionq">orderIntersectionQ</a> : order_q * order_q -&gt; order_q
  val <a href="#val-orderequalq">orderEqualQ</a> : order_q * order_q -&gt; bool
  val <a href="#val-orderalgq">orderAlgQ</a> : order_q -&gt; quat_q
  val <a href="#val-orderbasisq">orderBasisQ</a> : order_q -&gt; elt_q vector
  val <a href="#val-ordercontainsq">orderContainsQ</a> : order_q * elt_q -&gt; bool
  val <a href="#val-orderdiscriminantq">orderDiscriminantQ</a> : order_q -&gt; IntInf.int
  val <a href="#val-orderlevelq">orderLevelQ</a> : order_q -&gt; IntInf.int
  val <a href="#val-ismaximalorderq">isMaximalOrderQ</a> : order_q -&gt; bool
  val <a href="#val-iseichlerorderq">isEichlerOrderQ</a> : order_q -&gt; bool
  val <a href="#val-idealfromorderq">idealFromOrderQ</a> : order_q -&gt; ideal_q
  val <a href="#val-idealfrombasisq">idealFromBasisQ</a> : quat_q * elt_q vector -&gt; ideal_q
  val <a href="#val-idealfromgensq">idealFromGensQ</a> : order_q * elt_q list -&gt; ideal_q
  val <a href="#val-idealequalq">idealEqualQ</a> : ideal_q * ideal_q -&gt; bool
  val <a href="#val-idealalgq">idealAlgQ</a> : ideal_q -&gt; quat_q
  val <a href="#val-idealbasisq">idealBasisQ</a> : ideal_q -&gt; elt_q vector
  val <a href="#val-idealcontainsq">idealContainsQ</a> : ideal_q * elt_q -&gt; bool
  val <a href="#val-idealsubsetq">idealSubsetQ</a> : ideal_q * ideal_q -&gt; bool
  val <a href="#val-idealnormq">idealNormQ</a> : ideal_q -&gt; Rational.t
  val <a href="#val-leftorderq">leftOrderQ</a> : ideal_q -&gt; order_q
  val <a href="#val-rightorderq">rightOrderQ</a> : ideal_q -&gt; order_q
  val <a href="#val-conjugateidealq">conjugateIdealQ</a> : ideal_q -&gt; ideal_q
  val <a href="#val-idealaddq">idealAddQ</a> : ideal_q * ideal_q -&gt; ideal_q
  val <a href="#val-idealintersectq">idealIntersectQ</a> : ideal_q * ideal_q -&gt; ideal_q
  val <a href="#val-idealmulq">idealMulQ</a> : ideal_q * ideal_q -&gt; ideal_q
  val <a href="#val-idealcolonleftq">idealColonLeftQ</a> : ideal_q * ideal_q -&gt; ideal_q
  val <a href="#val-idealcolonrightq">idealColonRightQ</a> : ideal_q * ideal_q -&gt; ideal_q
  val <a href="#val-connectingidealq">connectingIdealQ</a> : order_q * order_q -&gt; ideal_q
  val <a href="#val-unitgroupq">unitGroupQ</a> : order_q -&gt; elt_q list
  val <a href="#val-unitgrouporderq">unitGroupOrderQ</a> : order_q -&gt; int
  val <a href="#val-eichlermassq">eichlerMassQ</a> : order_q -&gt; Rational.t
  val <a href="#val-pneighborsq">pNeighborsQ</a> : ideal_q * IntInf.int -&gt; ideal_q list
  val <a href="#val-leftidealclassesq">leftIdealClassesQ</a> : order_q -&gt; ideal_q list
  val <a href="#val-classnumberq">classNumberQ</a> : order_q -&gt; int
  val <a href="#val-isisomorphicidealq">isIsomorphicIdealQ</a> : ideal_q * ideal_q -&gt; elt_q option
  val <a href="#val-grammatrixq">gramMatrixQ</a> : ideal_q -&gt; IntMat.t
  val <a href="#val-representationnumbersq">representationNumbersQ</a> : ideal_q * int -&gt; IntInf.int vector
  val <a href="#val-thetaseriesq">thetaSeriesQ</a> : ideal_q * int -&gt; IntInf.int vector
  val <a href="#val-fromhilbertnf">fromHilbertNf</a> : Nf.t * Nf.elt * Nf.elt -&gt; quat_nf
  val <a href="#val-fromdiscnf">fromDiscNf</a> : Nf.t * Nf.prime_ideal list * int list -&gt; quat_nf
  val <a href="#val-centernf">centerNf</a> : quat_nf -&gt; Nf.t
  val <a href="#val-paramsnf">paramsNf</a> : quat_nf -&gt; Nf.elt * Nf.elt
  val <a href="#val-zeronf">zeroNf</a> : quat_nf -&gt; elt_nf
  val <a href="#val-onenf">oneNf</a> : quat_nf -&gt; elt_nf
  val <a href="#val-igennf">iGenNf</a> : quat_nf -&gt; elt_nf
  val <a href="#val-jgennf">jGenNf</a> : quat_nf -&gt; elt_nf
  val <a href="#val-kgennf">kGenNf</a> : quat_nf -&gt; elt_nf
  val <a href="#val-frombasenf">fromBaseNf</a> : quat_nf * Nf.elt -&gt; elt_nf
  val <a href="#val-fromcoordsnf">fromCoordsNf</a> : Nf.elt * Nf.elt * Nf.elt * Nf.elt -&gt; elt_nf
  val <a href="#val-tocoordsnf">toCoordsNf</a> : elt_nf -&gt; Nf.elt * Nf.elt * Nf.elt * Nf.elt
  val <a href="#val-addnf">addNf</a> : quat_nf * elt_nf * elt_nf -&gt; elt_nf
  val <a href="#val-subnf">subNf</a> : quat_nf * elt_nf * elt_nf -&gt; elt_nf
  val <a href="#val-negnf">negNf</a> : quat_nf * elt_nf -&gt; elt_nf
  val <a href="#val-scalenf">scaleNf</a> : quat_nf * Nf.elt * elt_nf -&gt; elt_nf
  val <a href="#val-mulnf">mulNf</a> : quat_nf * elt_nf * elt_nf -&gt; elt_nf
  val <a href="#val-sqrnf">sqrNf</a> : quat_nf * elt_nf -&gt; elt_nf
  val <a href="#val-pownf">powNf</a> : quat_nf * elt_nf * IntInf.int -&gt; elt_nf
  val <a href="#val-invoptnf">invOptNf</a> : quat_nf * elt_nf -&gt; elt_nf option
  val <a href="#val-tracenf">traceNf</a> : quat_nf * elt_nf -&gt; Nf.elt
  val <a href="#val-normnf">normNf</a> : quat_nf * elt_nf -&gt; Nf.elt
  val <a href="#val-conjugatenf">conjugateNf</a> : quat_nf * elt_nf -&gt; elt_nf
  val <a href="#val-charpolynf">charPolyNf</a> : quat_nf * elt_nf -&gt; Nf.elt PolyCtx.poly
  val <a href="#val-hilbertsymbolnf">hilbertSymbolNf</a> : Nf.t * Nf.elt * Nf.elt * nf_place -&gt; int
  val <a href="#val-ramifiedplacesnf">ramifiedPlacesNf</a> : quat_nf -&gt; nf_place list
  val <a href="#val-discriminantnf">discriminantNf</a> : quat_nf -&gt; Ideal.t
  val <a href="#val-isdefinitenf">isDefiniteNf</a> : quat_nf -&gt; bool
  val <a href="#val-issplitnf">isSplitNf</a> : quat_nf -&gt; bool
  val <a href="#val-ismatrixringnf">isMatrixRingNf</a> : quat_nf -&gt; matrix_iso_nf option
  val <a href="#val-normspacenf">normSpaceNf</a> : quat_nf -&gt; Nf.elt MatCtx.mat
  val <a href="#val-normconicnf">normConicNf</a> : quat_nf -&gt; Nf.elt MatCtx.mat
  val <a href="#val-tocsalgnf">toCsAlgNf</a> : quat_nf -&gt; CsAlg.t
  val <a href="#val-orderfrompseudomatnf">orderFromPseudoMatNf</a> : quat_nf * (Nf.elt, Ideal.t) ModDed.pseudo_mat -&gt; order_nf
  val <a href="#val-orderpseudomatnf">orderPseudoMatNf</a> : order_nf -&gt; (Nf.elt, Ideal.t) ModDed.pseudo_mat
  val <a href="#val-maximalordernf">maximalOrderNf</a> : quat_nf -&gt; order_nf
  val <a href="#val-eichlerordernf">eichlerOrderNf</a> : order_nf * Ideal.t -&gt; order_nf
  val <a href="#val-pmaximalordernf">pMaximalOrderNf</a> : order_nf * Nf.prime_ideal -&gt; order_nf
  val <a href="#val-orderintersectionnf">orderIntersectionNf</a> : order_nf * order_nf -&gt; order_nf
  val <a href="#val-orderequalnf">orderEqualNf</a> : order_nf * order_nf -&gt; bool
  val <a href="#val-orderalgnf">orderAlgNf</a> : order_nf -&gt; quat_nf
  val <a href="#val-ordercontainsnf">orderContainsNf</a> : order_nf * elt_nf -&gt; bool
  val <a href="#val-orderdiscriminantnf">orderDiscriminantNf</a> : order_nf -&gt; Ideal.t
  val <a href="#val-orderlevelnf">orderLevelNf</a> : order_nf -&gt; Ideal.t
  val <a href="#val-ismaximalordernf">isMaximalOrderNf</a> : order_nf -&gt; bool
  val <a href="#val-iseichlerordernf">isEichlerOrderNf</a> : order_nf -&gt; bool
  val <a href="#val-idealfromordernf">idealFromOrderNf</a> : order_nf -&gt; ideal_nf
  val <a href="#val-idealfrompseudomatnf">idealFromPseudoMatNf</a> : quat_nf * (Nf.elt, Ideal.t) ModDed.pseudo_mat -&gt; ideal_nf
  val <a href="#val-idealpseudomatnf">idealPseudoMatNf</a> : ideal_nf -&gt; (Nf.elt, Ideal.t) ModDed.pseudo_mat
  val <a href="#val-idealfromgensnf">idealFromGensNf</a> : order_nf * elt_nf list -&gt; ideal_nf
  val <a href="#val-idealequalnf">idealEqualNf</a> : ideal_nf * ideal_nf -&gt; bool
  val <a href="#val-idealalgnf">idealAlgNf</a> : ideal_nf -&gt; quat_nf
  val <a href="#val-idealcontainsnf">idealContainsNf</a> : ideal_nf * elt_nf -&gt; bool
  val <a href="#val-idealsubsetnf">idealSubsetNf</a> : ideal_nf * ideal_nf -&gt; bool
  val <a href="#val-idealnormnf">idealNormNf</a> : ideal_nf -&gt; Ideal.t
  val <a href="#val-leftordernf">leftOrderNf</a> : ideal_nf -&gt; order_nf
  val <a href="#val-rightordernf">rightOrderNf</a> : ideal_nf -&gt; order_nf
  val <a href="#val-conjugateidealnf">conjugateIdealNf</a> : ideal_nf -&gt; ideal_nf
  val <a href="#val-idealaddnf">idealAddNf</a> : ideal_nf * ideal_nf -&gt; ideal_nf
  val <a href="#val-idealintersectnf">idealIntersectNf</a> : ideal_nf * ideal_nf -&gt; ideal_nf
  val <a href="#val-idealmulnf">idealMulNf</a> : ideal_nf * ideal_nf -&gt; ideal_nf
  val <a href="#val-idealcolonleftnf">idealColonLeftNf</a> : ideal_nf * ideal_nf -&gt; ideal_nf
  val <a href="#val-idealcolonrightnf">idealColonRightNf</a> : ideal_nf * ideal_nf -&gt; ideal_nf
  val <a href="#val-connectingidealnf">connectingIdealNf</a> : order_nf * order_nf -&gt; ideal_nf
  val <a href="#val-unitgroupnormonenf">unitGroupNormOneNf</a> : order_nf -&gt; elt_nf list
  val <a href="#val-unitindexnf">unitIndexNf</a> : Bnf.t * order_nf -&gt; int
  val <a href="#val-eichlermassnf">eichlerMassNf</a> : Bnf.t * order_nf -&gt; Rational.t
  val <a href="#val-pneighborsnf">pNeighborsNf</a> : ideal_nf * Nf.prime_ideal -&gt; ideal_nf list
  val <a href="#val-leftidealclassesnf">leftIdealClassesNf</a> : Bnf.t * order_nf -&gt; ideal_nf list
  val <a href="#val-classnumbernf">classNumberNf</a> : Bnf.t * order_nf -&gt; int
  val <a href="#val-isisomorphicidealnf">isIsomorphicIdealNf</a> : Bnf.t * ideal_nf * ideal_nf -&gt; elt_nf option
  val <a href="#val-fromhilbertfun">fromHilbertFun</a> : 'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -&gt; 'a quat_fun
  val <a href="#val-fromhilbertfunff">fromHilbertFunFF</a> :
      'a RatFunField.uni_field * 'a RingCtx.finite_field_ctx * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
      -&gt; 'a quat_fun
  val <a href="#val-fromartinschreierfun">fromArtinSchreierFun</a> : 'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -&gt; 'a quat_fun
  val <a href="#val-fromartinschreierfunff">fromArtinSchreierFunFF</a> :
      'a RatFunField.uni_field * 'a RingCtx.finite_field_ctx * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
      -&gt; 'a quat_fun
  val <a href="#val-basefieldfun">baseFieldFun</a> : 'a quat_fun -&gt; 'a RatFunField.uni_field
  val <a href="#val-paramsfun">paramsFun</a> : 'a quat_fun -&gt; 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
  val <a href="#val-isartinschreierfun">isArtinSchreierFun</a> : 'a quat_fun -&gt; bool
  val <a href="#val-zerofun">zeroFun</a> : 'a quat_fun -&gt; 'a elt_fun
  val <a href="#val-onefun">oneFun</a> : 'a quat_fun -&gt; 'a elt_fun
  val <a href="#val-igenfun">iGenFun</a> : 'a quat_fun -&gt; 'a elt_fun
  val <a href="#val-jgenfun">jGenFun</a> : 'a quat_fun -&gt; 'a elt_fun
  val <a href="#val-kgenfun">kGenFun</a> : 'a quat_fun -&gt; 'a elt_fun
  val <a href="#val-frombasefun">fromBaseFun</a> : 'a quat_fun * 'a RatFunField.uni_elt -&gt; 'a elt_fun
  val <a href="#val-fromcoordsfun">fromCoordsFun</a> :
      'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
      -&gt; 'a elt_fun
  val <a href="#val-tocoordsfun">toCoordsFun</a> :
      'a elt_fun -&gt; 'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
  val <a href="#val-equaleltfun">equalEltFun</a> : 'a quat_fun * 'a elt_fun * 'a elt_fun -&gt; bool
  val <a href="#val-addfun">addFun</a> : 'a quat_fun * 'a elt_fun * 'a elt_fun -&gt; 'a elt_fun
  val <a href="#val-subfun">subFun</a> : 'a quat_fun * 'a elt_fun * 'a elt_fun -&gt; 'a elt_fun
  val <a href="#val-negfun">negFun</a> : 'a quat_fun * 'a elt_fun -&gt; 'a elt_fun
  val <a href="#val-scalefun">scaleFun</a> : 'a quat_fun * 'a RatFunField.uni_elt * 'a elt_fun -&gt; 'a elt_fun
  val <a href="#val-mulfun">mulFun</a> : 'a quat_fun * 'a elt_fun * 'a elt_fun -&gt; 'a elt_fun
  val <a href="#val-sqrfun">sqrFun</a> : 'a quat_fun * 'a elt_fun -&gt; 'a elt_fun
  val <a href="#val-powfun">powFun</a> : 'a quat_fun * 'a elt_fun * IntInf.int -&gt; 'a elt_fun
  val <a href="#val-invoptfun">invOptFun</a> : 'a quat_fun * 'a elt_fun -&gt; 'a elt_fun option
  val <a href="#val-tracefun">traceFun</a> : 'a quat_fun * 'a elt_fun -&gt; 'a RatFunField.uni_elt
  val <a href="#val-normfun">normFun</a> : 'a quat_fun * 'a elt_fun -&gt; 'a RatFunField.uni_elt
  val <a href="#val-conjugatefun">conjugateFun</a> : 'a quat_fun * 'a elt_fun -&gt; 'a elt_fun
  val <a href="#val-charpolyfun">charPolyFun</a> : 'a quat_fun * 'a elt_fun -&gt; 'a RatFunField.uni_elt PolyCtx.poly
  val <a href="#val-hilbertsymbolfun">hilbertSymbolFun</a> : 'a quat_fun * 'a fun_place -&gt; int
  val <a href="#val-ramifiedplacesfun">ramifiedPlacesFun</a> : 'a quat_fun -&gt; 'a fun_place list
  val <a href="#val-discriminantfun">discriminantFun</a> : 'a quat_fun -&gt; 'a PolyCtx.poly
  val <a href="#val-issplitfun">isSplitFun</a> : 'a quat_fun -&gt; bool
  val <a href="#val-ismatrixringfun">isMatrixRingFun</a> : 'a quat_fun -&gt; 'a matrix_iso_fun option
  val <a href="#val-normspacefun">normSpaceFun</a> : 'a quat_fun -&gt; 'a RatFunField.uni_elt MatCtx.mat
  val <a href="#val-normconicfun">normConicFun</a> : 'a quat_fun -&gt; 'a RatFunField.uni_elt MatCtx.mat
  val <a href="#val-maximalorderfun">maximalOrderFun</a> : 'a quat_fun -&gt; 'a order_fun
  val <a href="#val-eichlerorderfun">eichlerOrderFun</a> : 'a order_fun * 'a PolyCtx.poly -&gt; 'a order_fun
  val <a href="#val-pmaximalorderfun">pMaximalOrderFun</a> : 'a order_fun * 'a PolyCtx.poly -&gt; 'a order_fun
  val <a href="#val-orderintersectionfun">orderIntersectionFun</a> : 'a order_fun * 'a order_fun -&gt; 'a order_fun
  val <a href="#val-orderequalfun">orderEqualFun</a> : 'a order_fun * 'a order_fun -&gt; bool
  val <a href="#val-orderalgfun">orderAlgFun</a> : 'a order_fun -&gt; 'a quat_fun
  val <a href="#val-orderbasisfun">orderBasisFun</a> : 'a order_fun -&gt; 'a elt_fun vector
  val <a href="#val-ordercontainsfun">orderContainsFun</a> : 'a order_fun * 'a elt_fun -&gt; bool
  val <a href="#val-orderdiscriminantfun">orderDiscriminantFun</a> : 'a order_fun -&gt; 'a PolyCtx.poly
  val <a href="#val-orderlevelfun">orderLevelFun</a> : 'a order_fun -&gt; 'a PolyCtx.poly
  val <a href="#val-ismaximalorderfun">isMaximalOrderFun</a> : 'a order_fun -&gt; bool
  val <a href="#val-iseichlerorderfun">isEichlerOrderFun</a> : 'a order_fun -&gt; bool
  val <a href="#val-idealfromorderfun">idealFromOrderFun</a> : 'a order_fun -&gt; 'a ideal_fun
  val <a href="#val-idealfromgensfun">idealFromGensFun</a> : 'a order_fun * 'a elt_fun list -&gt; 'a ideal_fun
  val <a href="#val-idealequalfun">idealEqualFun</a> : 'a ideal_fun * 'a ideal_fun -&gt; bool
  val <a href="#val-idealalgfun">idealAlgFun</a> : 'a ideal_fun -&gt; 'a quat_fun
  val <a href="#val-idealbasisfun">idealBasisFun</a> : 'a ideal_fun -&gt; 'a elt_fun vector
  val <a href="#val-idealcontainsfun">idealContainsFun</a> : 'a ideal_fun * 'a elt_fun -&gt; bool
  val <a href="#val-idealnormfun">idealNormFun</a> : 'a ideal_fun -&gt; 'a RatFunField.uni_elt
  val <a href="#val-leftorderfun">leftOrderFun</a> : 'a ideal_fun -&gt; 'a order_fun
  val <a href="#val-rightorderfun">rightOrderFun</a> : 'a ideal_fun -&gt; 'a order_fun
  val <a href="#val-conjugateidealfun">conjugateIdealFun</a> : 'a ideal_fun -&gt; 'a ideal_fun
  val <a href="#val-idealmulfun">idealMulFun</a> : 'a ideal_fun * 'a ideal_fun -&gt; 'a ideal_fun
  val <a href="#val-idealcolonleftfun">idealColonLeftFun</a> : 'a ideal_fun * 'a ideal_fun -&gt; 'a ideal_fun
  val <a href="#val-idealcolonrightfun">idealColonRightFun</a> : 'a ideal_fun * 'a ideal_fun -&gt; 'a ideal_fun
end
</pre>

## Types

### <a name="type-quat_q"></a>`quat_q`

```sml
type quat_q
```

Quaternion algebra `(a, b)_Q` over `Q` with `i^2 = a`, `j^2 = b`, `ij = -ji = k`.

### <a name="type-elt_q"></a>`elt_q`

```sml
eqtype elt_q
```

Element `x0 + x1*i + x2*j + x3*k` of a quaternion algebra over `Q`.

### <a name="type-order_q"></a>`order_q`

```sml
type order_q
```

Full `Z`\-order inside a quaternion algebra over `Q`.

### <a name="type-ideal_q"></a>`ideal_q`

```sml
type ideal_q
```

Full fractional `Z`\-lattice or ideal inside a quaternion algebra over `Q`.

### <a name="type-q_place"></a>`q_place`

```sml
datatype q_place =
    FiniteQ of IntInf.int
  | InfQ
```

Place of `Q`: finite rational prime `p` or the real archimedean place `oo`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-finiteq"></a>`FiniteQ` | `IntInf.int` | Finite rational prime `p`. |
| <a name="con-infq"></a>`InfQ` |  | Real archimedean place `oo` of `Q`. |

### <a name="type-matrix_iso_q"></a>`matrix_iso_q`

```sml
type matrix_iso_q = {
  toMatrix : elt_q -> RatMat.t,
  fromMatrix : RatMat.t -> elt_q
}
```

Explicit isomorphism between a split quaternion algebra over `Q` and `M_2(Q)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-matrix_iso_q.tomatrix"></a>`toMatrix` | `elt_q -> RatMat.t` | Maps quaternion element to `2`\-by-`2` matrix in `M_2(Q)`. |
| <a name="fld-matrix_iso_q.frommatrix"></a>`fromMatrix` | `RatMat.t -> elt_q` | Maps `2`\-by-`2` matrix in `M_2(Q)` back to quaternion element. |

### <a name="type-quat_nf"></a>`quat_nf`

```sml
type quat_nf
```

Quaternion algebra `(a, b)_K` over a number field `K`.

### <a name="type-elt_nf"></a>`elt_nf`

```sml
eqtype elt_nf
```

Element `x0 + x1*i + x2*j + x3*k` of a quaternion algebra over `K`.

### <a name="type-order_nf"></a>`order_nf`

```sml
type order_nf
```

Full `O_K`\-order inside a quaternion algebra over `K`, backed by [`ModDed.pseudo_mat`](../../nf/sig/MOD_DED.md#type-pseudo_mat).

### <a name="type-ideal_nf"></a>`ideal_nf`

```sml
type ideal_nf
```

Full fractional `O_K`\-ideal inside a quaternion algebra over `K`, backed by [`ModDed.pseudo_mat`](../../nf/sig/MOD_DED.md#type-pseudo_mat).

### <a name="type-nf_place"></a>`nf_place`

```sml
datatype nf_place =
    FiniteNf of Nf.prime_ideal
  | RealNf of int
```

Place of a number field `K`: finite prime ideal or 0-based real embedding index.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-finitenf"></a>`FiniteNf` | `Nf.prime_ideal` | Finite prime ideal `pr` of `O_K`. |
| <a name="con-realnf"></a>`RealNf` | `int` | 0-based real embedding index in `[0, r1)`. |

### <a name="type-matrix_iso_nf"></a>`matrix_iso_nf`

```sml
type matrix_iso_nf = {
  toMatrix : elt_nf -> Nf.elt MatCtx.mat,
  fromMatrix : Nf.elt MatCtx.mat -> elt_nf
}
```

Explicit isomorphism between a split quaternion algebra over `K` and `M_2(K)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-matrix_iso_nf.tomatrix"></a>`toMatrix` | `elt_nf -> Nf.elt MatCtx.mat` | Maps quaternion element to `2`\-by-`2` matrix in `M_2(K)`. |
| <a name="fld-matrix_iso_nf.frommatrix"></a>`fromMatrix` | `Nf.elt MatCtx.mat -> elt_nf` | Maps `2`\-by-`2` matrix in `M_2(K)` back to quaternion element. |

### <a name="type-quat_fun"></a>`quat_fun`

```sml
type 'a quat_fun
```

Quaternion algebra `(a, b)_F` (char \<\> 2) or `[a, b)_F` (char = 2) over `F = K(t)`.

### <a name="type-elt_fun"></a>`elt_fun`

```sml
type 'a elt_fun
```

Element `x0 + x1*i + x2*j + x3*k` of a quaternion algebra over `K(t)`.

### <a name="type-order_fun"></a>`order_fun`

```sml
type 'a order_fun
```

Full `K[t]`\-order inside a quaternion algebra over `K(t)`.

### <a name="type-ideal_fun"></a>`ideal_fun`

```sml
type 'a ideal_fun
```

Full fractional `K[t]`\-ideal inside a quaternion algebra over `K(t)`.

### <a name="type-fun_place"></a>`fun_place`

```sml
datatype 'a fun_place =
    FiniteFunPlace of 'a PolyCtx.poly
  | InfFunPlace
```

Place of `K(t)`: finite monic irreducible polynomial `p(t)` or the infinite place `oo`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-finitefunplace"></a>`FiniteFunPlace` | `'a PolyCtx.poly` | Finite place defined by monic irreducible `p(t) in K[t]`. |
| <a name="con-inffunplace"></a>`InfFunPlace` |  | Infinite place `oo` with uniformizer `1/t`. |

### <a name="type-matrix_iso_fun"></a>`matrix_iso_fun`

```sml
type 'a matrix_iso_fun = {
  toMatrix : 'a elt_fun -> 'a RatFunField.uni_elt MatCtx.mat,
  fromMatrix : 'a RatFunField.uni_elt MatCtx.mat -> 'a elt_fun
}
```

Explicit isomorphism between a split quaternion algebra over `K(t)` and `M_2(K(t))`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-matrix_iso_fun.tomatrix"></a>`toMatrix` | `'a elt_fun -> 'a RatFunField.uni_elt MatCtx.mat` | Maps quaternion element to `2`\-by-`2` matrix over `K(t)`. |
| <a name="fld-matrix_iso_fun.frommatrix"></a>`fromMatrix` | `'a RatFunField.uni_elt MatCtx.mat -> 'a elt_fun` | Maps `2`\-by-`2` matrix over `K(t)` back to quaternion element. |

## Quaternion algebras over \`Q\`

### <a name="val-fromhilbertq"></a>`fromHilbertQ`

```sml
val fromHilbertQ : Rational.t * Rational.t -> quat_q
```

`fromHilbertQ (a, b)` constructs the quaternion algebra `(a, b)_Q` over `Q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `a = 0` or `b = 0`.

**Equivalents** Magma V2.30 H95 `QuaternionAlgebra<Rationals() | a, b>`.

### <a name="val-fromdiscq"></a>`fromDiscQ`

```sml
val fromDiscQ : IntInf.int list * bool -> quat_q
```

`fromDiscQ (ramPrimes, ramInf)` constructs a quaternion algebra over `Q` ramified at `ramPrimes` and `oo` (iff `ramInf`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `NotPrime` if total ramified count is odd or any entry is not a distinct prime.

**Equivalents** Magma V2.30 H95 `QuaternionAlgebra(D)`.

### <a name="val-paramsq"></a>`paramsQ`

```sml
val paramsQ : quat_q -> Rational.t * Rational.t
```

`paramsQ alg` returns the Hilbert symbol parameters `(a, b)` of `alg`.

### <a name="val-zeroq"></a>`zeroQ`

```sml
val zeroQ : quat_q -> elt_q
```

`zeroQ alg` returns `0` in `alg`.

### <a name="val-oneq"></a>`oneQ`

```sml
val oneQ : quat_q -> elt_q
```

`oneQ alg` returns `1` in `alg`.

### <a name="val-igenq"></a>`iGenQ`

```sml
val iGenQ : quat_q -> elt_q
```

`iGenQ alg` returns the standard generator `i` of `alg`.

### <a name="val-jgenq"></a>`jGenQ`

```sml
val jGenQ : quat_q -> elt_q
```

`jGenQ alg` returns the standard generator `j` of `alg`.

### <a name="val-kgenq"></a>`kGenQ`

```sml
val kGenQ : quat_q -> elt_q
```

`kGenQ alg` returns the standard generator `k = i*j` of `alg`.

### <a name="val-frombaseq"></a>`fromBaseQ`

```sml
val fromBaseQ : quat_q * Rational.t -> elt_q
```

`fromBaseQ (alg, c)` embeds scalar `c in Q` into `alg`.

### <a name="val-fromcoordsq"></a>`fromCoordsQ`

```sml
val fromCoordsQ : Rational.t * Rational.t * Rational.t * Rational.t -> elt_q
```

`fromCoordsQ (x0, x1, x2, x3)` builds `x0 + x1*i + x2*j + x3*k`.

### <a name="val-tocoordsq"></a>`toCoordsQ`

```sml
val toCoordsQ : elt_q -> Rational.t * Rational.t * Rational.t * Rational.t
```

`toCoordsQ x` returns `(x0, x1, x2, x3)` for `x = x0 + x1*i + x2*j + x3*k`.

### <a name="val-addq"></a>`addQ`

```sml
val addQ : quat_q * elt_q * elt_q -> elt_q
```

`addQ (alg, x, y)` computes `x + y` in `alg`.

### <a name="val-subq"></a>`subQ`

```sml
val subQ : quat_q * elt_q * elt_q -> elt_q
```

`subQ (alg, x, y)` computes `x - y` in `alg`.

### <a name="val-negq"></a>`negQ`

```sml
val negQ : quat_q * elt_q -> elt_q
```

`negQ (alg, x)` computes `-x` in `alg`.

### <a name="val-scaleq"></a>`scaleQ`

```sml
val scaleQ : quat_q * Rational.t * elt_q -> elt_q
```

`scaleQ (alg, c, x)` computes `c * x` for `c in Q`.

### <a name="val-mulq"></a>`mulQ`

```sml
val mulQ : quat_q * elt_q * elt_q -> elt_q
```

`mulQ (alg, x, y)` computes `x * y` in `alg`.

### <a name="val-sqrq"></a>`sqrQ`

```sml
val sqrQ : quat_q * elt_q -> elt_q
```

`sqrQ (alg, x)` computes `x^2` in `alg`.

### <a name="val-powq"></a>`powQ`

```sml
val powQ : quat_q * elt_q * IntInf.int -> elt_q
```

`powQ (alg, x, n)` computes `x^n` for signed integer `n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `n < 0` and `x` is not invertible.

### <a name="val-invoptq"></a>`invOptQ`

```sml
val invOptQ : quat_q * elt_q -> elt_q option
```

`invOptQ (alg, x)` returns `SOME (x^-1)` if `normQ (alg, x) <> 0`, else `NONE`.

### <a name="val-traceq"></a>`traceQ`

```sml
val traceQ : quat_q * elt_q -> Rational.t
```

`traceQ (alg, x)` returns the reduced trace `trd(x) = 2*x0` in `Q`.

**Equivalents** Magma V2.30 H95 `Trace`.

### <a name="val-normq"></a>`normQ`

```sml
val normQ : quat_q * elt_q -> Rational.t
```

`normQ (alg, x)` returns the reduced norm `nrd(x) = x0^2 - a*x1^2 - b*x2^2 + a*b*x3^2` in `Q`.

**Equivalents** Magma V2.30 H95 `Norm`.

### <a name="val-conjugateq"></a>`conjugateQ`

```sml
val conjugateQ : quat_q * elt_q -> elt_q
```

`conjugateQ (alg, x)` applies the main involution `x |-> trd(x) - x`.

**Equivalents** Magma V2.30 H95 `Conjugate`.

### <a name="val-charpolyq"></a>`charPolyQ`

```sml
val charPolyQ : quat_q * elt_q -> RatPoly.t
```

`charPolyQ (alg, x)` returns the reduced characteristic polynomial `T^2 - trd(x)*T + nrd(x)` in `Q[T]`.

### <a name="val-hilbertsymbolq"></a>`hilbertSymbolQ`

```sml
val hilbertSymbolQ : Rational.t * Rational.t * q_place -> int
```

`hilbertSymbolQ (a, b, pl)` computes the local Hilbert norm residue symbol `(a, b)_pl` in `{~1, 1}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `a = 0`, `b = 0`, or `pl` is not a prime.

**Equivalents** Magma V2.30 H95 `HilbertSymbol`.

### <a name="val-ramifiedplacesq"></a>`ramifiedPlacesQ`

```sml
val ramifiedPlacesQ : quat_q -> q_place list
```

`ramifiedPlacesQ alg` returns all finite primes and [`InfQ`](#con-infq) where `alg` ramifies (even total count).

**Equivalents** Magma V2.30 H95 `RamifiedPlaces`.

### <a name="val-discriminantq"></a>`discriminantQ`

```sml
val discriminantQ : quat_q -> IntInf.int
```

`discriminantQ alg` returns the reduced discriminant `D = prod_{p ramified} p >= 1`.

**Equivalents** Magma V2.30 H95 `Discriminant`.

### <a name="val-isdefiniteq"></a>`isDefiniteQ`

```sml
val isDefiniteQ : quat_q -> bool
```

`isDefiniteQ alg` returns `true` iff `alg` is ramified at `oo` (`a < 0` and `b < 0`).

**Equivalents** Magma V2.30 H95 `IsDefinite`.

### <a name="val-issplitq"></a>`isSplitQ`

```sml
val isSplitQ : quat_q -> bool
```

`isSplitQ alg` returns `true` iff `alg ~= M_2(Q)` (`ramifiedPlacesQ alg = []`).

**Equivalents** Magma V2.30 H95 `IsMatrixRing`.

### <a name="val-ismatrixringq"></a>`isMatrixRingQ`

```sml
val isMatrixRingQ : quat_q -> matrix_iso_q option
```

`isMatrixRingQ alg` returns an explicit isomorphism `alg -> M_2(Q)` and its inverse when `alg` splits, else `NONE`.

**Equivalents** Magma V2.30 H95 `IsMatrixRing`.

### <a name="val-normspaceq"></a>`normSpaceQ`

```sml
val normSpaceQ : quat_q -> RatMat.t
```

`normSpaceQ alg` returns the `4`\-by-`4` reduced-norm quadratic space matrix `diag(1, -a, -b, a*b)`.

**Equivalents** Magma V2.30 H95 `NormSpace`.

### <a name="val-normconicq"></a>`normConicQ`

```sml
val normConicQ : quat_q -> RatMat.t
```

`normConicQ alg` returns the `3`\-by-`3` pure-quaternion conic matrix `diag(a, b, -a*b)`.

**Equivalents** Magma V2.30 H95 `Conic`.

### <a name="val-tocsalgq"></a>`toCsAlgQ`

```sml
val toCsAlgQ : quat_q -> CsAlg.t
```

`toCsAlgQ alg` converts `alg` into a [`CsAlg.t`](../sig/CS_ALG.md#type-t) quaternion algebra over `Q`.

## Maximal and Eichler orders, ideals, classes, units, and theta series over \`Q\`

### <a name="val-orderfrombasisq"></a>`orderFromBasisQ`

```sml
val orderFromBasisQ : quat_q * elt_q vector -> order_q
```

`orderFromBasisQ (alg, basis)` validates and constructs a `Z`\-order in `alg` from four `Z`\-basis elements.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `basis` is not a full-rank unital subring.

**Equivalents** Magma V2.30 H95 `Order`.

### <a name="val-maximalorderq"></a>`maximalOrderQ`

```sml
val maximalOrderQ : quat_q -> order_q
```

`maximalOrderQ alg` computes a maximal `Z`\-order in `alg` of reduced discriminant `discriminantQ alg`.

**Equivalents** Magma V2.30 H95 `MaximalOrder`.

### <a name="val-eichlerorderq"></a>`eichlerOrderQ`

```sml
val eichlerOrderQ : order_q * IntInf.int -> order_q
```

`eichlerOrderQ (omax, level)` computes an Eichler suborder of `omax` of level `level >= 1` coprime to `D`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `omax` is not maximal, `level < 1`, or `gcd (level, D) <> 1`.

**Equivalents** Magma V2.30 H95 `Order(O, N)`.

### <a name="val-pmaximalorderq"></a>`pMaximalOrderQ`

```sml
val pMaximalOrderQ : order_q * IntInf.int -> order_q
```

`pMaximalOrderQ (ord, p)` enlarges `ord` to a `p`\-maximal order at rational prime `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

**Equivalents** Magma V2.30 H95 `pMaximalOrder`.

### <a name="val-orderintersectionq"></a>`orderIntersectionQ`

```sml
val orderIntersectionQ : order_q * order_q -> order_q
```

`orderIntersectionQ (o1, o2)` returns the exact intersection order `o1 cap o2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if `o1` and `o2` belong to different algebras.

### <a name="val-orderequalq"></a>`orderEqualQ`

```sml
val orderEqualQ : order_q * order_q -> bool
```

`orderEqualQ (o1, o2)` tests exact equality of two orders in the same algebra over `Q`.

### <a name="val-orderalgq"></a>`orderAlgQ`

```sml
val orderAlgQ : order_q -> quat_q
```

`orderAlgQ ord` returns the ambient quaternion algebra of `ord`.

### <a name="val-orderbasisq"></a>`orderBasisQ`

```sml
val orderBasisQ : order_q -> elt_q vector
```

`orderBasisQ ord` returns the canonical `Z`\-basis `[e0, e1, e2, e3]` of `ord`.

**Equivalents** Magma V2.30 H95 `Basis`.

### <a name="val-ordercontainsq"></a>`orderContainsQ`

```sml
val orderContainsQ : order_q * elt_q -> bool
```

`orderContainsQ (ord, x)` tests whether `x` belongs to `ord`.

### <a name="val-orderdiscriminantq"></a>`orderDiscriminantQ`

```sml
val orderDiscriminantQ : order_q -> IntInf.int
```

`orderDiscriminantQ ord` returns the reduced discriminant `discrd(ord) = D * N` of `ord`.

**Equivalents** Magma V2.30 H95 `Discriminant`.

### <a name="val-orderlevelq"></a>`orderLevelQ`

```sml
val orderLevelQ : order_q -> IntInf.int
```

`orderLevelQ ord` returns the Eichler level `discrd(ord) / D` of `ord`.

**Equivalents** Magma V2.30 H95 `Level`.

### <a name="val-ismaximalorderq"></a>`isMaximalOrderQ`

```sml
val isMaximalOrderQ : order_q -> bool
```

`isMaximalOrderQ ord` returns `true` iff `orderDiscriminantQ ord = discriminantQ (orderAlgQ ord)`.

**Equivalents** Magma V2.30 H95 `IsMaximal`.

### <a name="val-iseichlerorderq"></a>`isEichlerOrderQ`

```sml
val isEichlerOrderQ : order_q -> bool
```

`isEichlerOrderQ ord` tests whether `ord` is locally an intersection of two maximal orders at every prime.

**Equivalents** Magma V2.30 H95 `IsEichler`.

### <a name="val-idealfromorderq"></a>`idealFromOrderQ`

```sml
val idealFromOrderQ : order_q -> ideal_q
```

`idealFromOrderQ ord` views `ord` as the principal unit ideal `1 * ord`.

### <a name="val-idealfrombasisq"></a>`idealFromBasisQ`

```sml
val idealFromBasisQ : quat_q * elt_q vector -> ideal_q
```

`idealFromBasisQ (alg, basis)` builds a full-rank fractional `Z`\-lattice in `alg` from four basis elements.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `basis` does not have rank 4.

### <a name="val-idealfromgensq"></a>`idealFromGensQ`

```sml
val idealFromGensQ : order_q * elt_q list -> ideal_q
```

`idealFromGensQ (ord, gens)` constructs the left `ord`\-ideal `sum ord * g_i` generated by `gens`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `gens` spans less than rank 4.

### <a name="val-idealequalq"></a>`idealEqualQ`

```sml
val idealEqualQ : ideal_q * ideal_q -> bool
```

`idealEqualQ (i1, i2)` tests exact equality of two ideals in the same algebra over `Q`.

### <a name="val-idealalgq"></a>`idealAlgQ`

```sml
val idealAlgQ : ideal_q -> quat_q
```

`idealAlgQ idl` returns the ambient quaternion algebra of `idl`.

### <a name="val-idealbasisq"></a>`idealBasisQ`

```sml
val idealBasisQ : ideal_q -> elt_q vector
```

`idealBasisQ idl` returns the canonical `Z`\-basis of `idl`.

### <a name="val-idealcontainsq"></a>`idealContainsQ`

```sml
val idealContainsQ : ideal_q * elt_q -> bool
```

`idealContainsQ (idl, x)` tests whether `x` belongs to `idl`.

### <a name="val-idealsubsetq"></a>`idealSubsetQ`

```sml
val idealSubsetQ : ideal_q * ideal_q -> bool
```

`idealSubsetQ (i1, i2)` tests whether `i1 <= i2`.

### <a name="val-idealnormq"></a>`idealNormQ`

```sml
val idealNormQ : ideal_q -> Rational.t
```

`idealNormQ idl` returns the exact reduced norm `nrd(idl) in Q_{>0}`.

**Equivalents** Magma V2.30 H95 `Norm`.

### <a name="val-leftorderq"></a>`leftOrderQ`

```sml
val leftOrderQ : ideal_q -> order_q
```

`leftOrderQ idl` returns the left order `O_L(idl) = {x : x * idl <= idl}`.

**Equivalents** Magma V2.30 H95 `LeftOrder`.

### <a name="val-rightorderq"></a>`rightOrderQ`

```sml
val rightOrderQ : ideal_q -> order_q
```

`rightOrderQ idl` returns the right order `O_R(idl) = {x : idl * x <= idl}`.

**Equivalents** Magma V2.30 H95 `RightOrder`.

### <a name="val-conjugateidealq"></a>`conjugateIdealQ`

```sml
val conjugateIdealQ : ideal_q -> ideal_q
```

`conjugateIdealQ idl` returns the conjugate ideal `{bar(x) : x in idl}`.

**Equivalents** Magma V2.30 H95 `Conjugate`.

### <a name="val-idealaddq"></a>`idealAddQ`

```sml
val idealAddQ : ideal_q * ideal_q -> ideal_q
```

`idealAddQ (i1, i2)` returns the sum lattice `i1 + i2`.

### <a name="val-idealintersectq"></a>`idealIntersectQ`

```sml
val idealIntersectQ : ideal_q * ideal_q -> ideal_q
```

`idealIntersectQ (i1, i2)` returns the intersection lattice `i1 cap i2`.

### <a name="val-idealmulq"></a>`idealMulQ`

```sml
val idealMulQ : ideal_q * ideal_q -> ideal_q
```

`idealMulQ (i1, i2)` returns the product ideal `i1 * i2`.

### <a name="val-idealcolonleftq"></a>`idealColonLeftQ`

```sml
val idealColonLeftQ : ideal_q * ideal_q -> ideal_q
```

`idealColonLeftQ (i1, i2)` returns the left colon `{x : x * i2 <= i1}`.

**Equivalents** Magma V2.30 H95 `ColonIdeal`.

### <a name="val-idealcolonrightq"></a>`idealColonRightQ`

```sml
val idealColonRightQ : ideal_q * ideal_q -> ideal_q
```

`idealColonRightQ (i1, i2)` returns the right colon `{x : i2 * x <= i1}`.

**Equivalents** Magma V2.30 H95 `ColonIdeal`.

### <a name="val-connectingidealq"></a>`connectingIdealQ`

```sml
val connectingIdealQ : order_q * order_q -> ideal_q
```

`connectingIdealQ (o1, o2)` returns an integral ideal `I` with `leftOrderQ I = o1` and `rightOrderQ I = o2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `RingMismatch` if orders do not lie in the same Eichler genus.

**Equivalents** Magma V2.30 H95 `ConnectingIdeal`.

### <a name="val-unitgroupq"></a>`unitGroupQ`

```sml
val unitGroupQ : order_q -> elt_q list
```

`unitGroupQ ord` returns all finite units `ord^*` of a definite order `ord`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ord` is not in a definite algebra.

**Equivalents** Magma V2.30 H95 `Units`.

### <a name="val-unitgrouporderq"></a>`unitGroupOrderQ`

```sml
val unitGroupOrderQ : order_q -> int
```

`unitGroupOrderQ ord` returns the exact cardinality `|ord^*|` of a definite order `ord`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ord` is not in a definite algebra.

### <a name="val-eichlermassq"></a>`eichlerMassQ`

```sml
val eichlerMassQ : order_q -> Rational.t
```

`eichlerMassQ ord` returns the Eichler mass `sum_{[I]} 2 / |O_R(I)^*| = (1/12) * Phi(D) * Psi(N)` for Eichler `ord`.

Note that dividing by `2` yields `sum_{[I]} 1 / |O_R(I)^*| = (1/24) * Phi(D) * Psi(N)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ord` is not a definite Eichler order.

**Equivalents** Magma V2.30 H95 `Mass`.

### <a name="val-pneighborsq"></a>`pNeighborsQ`

```sml
val pNeighborsQ : ideal_q * IntInf.int -> ideal_q list
```

`pNeighborsQ (idl, p)` computes all `p + 1` left `p`\-neighbor ideals of `idl` at prime `p` coprime to `discrd`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not prime or divides `discrd(rightOrderQ idl)`.

### <a name="val-leftidealclassesq"></a>`leftIdealClassesQ`

```sml
val leftIdealClassesQ : order_q -> ideal_q list
```

`leftIdealClassesQ ord` enumerates complete left `ord`\-ideal class representatives via `p`\-neighbors and Eichler mass.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ord` is not a definite Eichler order.

**Equivalents** Magma V2.30 H95 `LeftIdealClasses`.

### <a name="val-classnumberq"></a>`classNumberQ`

```sml
val classNumberQ : order_q -> int
```

`classNumberQ ord` returns the exact left ideal class number `h(ord)` of definite Eichler order `ord`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ord` is not a definite Eichler order.

**Equivalents** Magma V2.30 H95 `ClassNumber`.

### <a name="val-isisomorphicidealq"></a>`isIsomorphicIdealQ`

```sml
val isIsomorphicIdealQ : ideal_q * ideal_q -> elt_q option
```

`isIsomorphicIdealQ (i1, i2)` returns `SOME alpha` with `i1 * alpha = i2` for definite left ideals, else `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `RingMismatch` if ideals are not in the same definite algebra.

**Equivalents** Magma V2.30 H95 `IsIsomorphic`.

### <a name="val-grammatrixq"></a>`gramMatrixQ`

```sml
val gramMatrixQ : ideal_q -> IntMat.t
```

`gramMatrixQ idl` returns the rescaled even integer Gram matrix `G_{r,s} = trd(e_r * bar(e_s)) / nrd(idl)`.

Satisfies `v * G * v^T = 2 * nrd(x) / nrd(idl)` for basis coordinates `v`.

### <a name="val-representationnumbersq"></a>`representationNumbersQ`

```sml
val representationNumbersQ : ideal_q * int -> IntInf.int vector
```

`representationNumbersQ (idl, bound)` returns `[r_0, ..., r_bound]` counting `x in idl` with `nrd(x) / nrd(idl) = k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `idl` is not definite or `bound < 0`.

### <a name="val-thetaseriesq"></a>`thetaSeriesQ`

```sml
val thetaSeriesQ : ideal_q * int -> IntInf.int vector
```

`thetaSeriesQ (idl, prec)` returns the reduced-norm theta series coefficients `[a_0, ..., a_prec]` of definite `idl`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `idl` is not definite or `prec < 0`.

**Equivalents** Magma V2.30 H95 `ThetaSeries`.

## Quaternion algebras and orders over number fields \`K\`

### <a name="val-fromhilbertnf"></a>`fromHilbertNf`

```sml
val fromHilbertNf : Nf.t * Nf.elt * Nf.elt -> quat_nf
```

`fromHilbertNf (k, a, b)` constructs the quaternion algebra `(a, b)_K` over number field `k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `a = 0`, `b = 0`, or degrees mismatch.

**Equivalents** Magma V2.30 H95 `QuaternionAlgebra<K | a, b>`.

### <a name="val-fromdiscnf"></a>`fromDiscNf`

```sml
val fromDiscNf : Nf.t * Nf.prime_ideal list * int list -> quat_nf
```

`fromDiscNf (k, ramPrimes, ramReals)` builds a quaternion algebra over `k` ramified at `ramPrimes` and `ramReals`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if total ramified count is odd or places are invalid.

**Equivalents** Magma V2.30 H95 `QuaternionAlgebra(I, S)`.

### <a name="val-centernf"></a>`centerNf`

```sml
val centerNf : quat_nf -> Nf.t
```

`centerNf alg` returns the center number field `K` of `alg`.

### <a name="val-paramsnf"></a>`paramsNf`

```sml
val paramsNf : quat_nf -> Nf.elt * Nf.elt
```

`paramsNf alg` returns the Hilbert symbol parameters `(a, b)` of `alg`.

### <a name="val-zeronf"></a>`zeroNf`

```sml
val zeroNf : quat_nf -> elt_nf
```

`zeroNf alg` returns `0` in `alg`.

### <a name="val-onenf"></a>`oneNf`

```sml
val oneNf : quat_nf -> elt_nf
```

`oneNf alg` returns `1` in `alg`.

### <a name="val-igennf"></a>`iGenNf`

```sml
val iGenNf : quat_nf -> elt_nf
```

`iGenNf alg` returns the generator `i` of `alg`.

### <a name="val-jgennf"></a>`jGenNf`

```sml
val jGenNf : quat_nf -> elt_nf
```

`jGenNf alg` returns the generator `j` of `alg`.

### <a name="val-kgennf"></a>`kGenNf`

```sml
val kGenNf : quat_nf -> elt_nf
```

`kGenNf alg` returns the generator `k = i*j` of `alg`.

### <a name="val-frombasenf"></a>`fromBaseNf`

```sml
val fromBaseNf : quat_nf * Nf.elt -> elt_nf
```

`fromBaseNf (alg, c)` embeds scalar `c in K` into `alg`.

### <a name="val-fromcoordsnf"></a>`fromCoordsNf`

```sml
val fromCoordsNf : Nf.elt * Nf.elt * Nf.elt * Nf.elt -> elt_nf
```

`fromCoordsNf (x0, x1, x2, x3)` builds `x0 + x1*i + x2*j + x3*k`.

### <a name="val-tocoordsnf"></a>`toCoordsNf`

```sml
val toCoordsNf : elt_nf -> Nf.elt * Nf.elt * Nf.elt * Nf.elt
```

`toCoordsNf x` returns `(x0, x1, x2, x3)` for `x = x0 + x1*i + x2*j + x3*k`.

### <a name="val-addnf"></a>`addNf`

```sml
val addNf : quat_nf * elt_nf * elt_nf -> elt_nf
```

`addNf (alg, x, y)` computes `x + y` in `alg`.

### <a name="val-subnf"></a>`subNf`

```sml
val subNf : quat_nf * elt_nf * elt_nf -> elt_nf
```

`subNf (alg, x, y)` computes `x - y` in `alg`.

### <a name="val-negnf"></a>`negNf`

```sml
val negNf : quat_nf * elt_nf -> elt_nf
```

`negNf (alg, x)` computes `-x` in `alg`.

### <a name="val-scalenf"></a>`scaleNf`

```sml
val scaleNf : quat_nf * Nf.elt * elt_nf -> elt_nf
```

`scaleNf (alg, c, x)` computes `c * x` for `c in K`.

### <a name="val-mulnf"></a>`mulNf`

```sml
val mulNf : quat_nf * elt_nf * elt_nf -> elt_nf
```

`mulNf (alg, x, y)` computes `x * y` in `alg`.

### <a name="val-sqrnf"></a>`sqrNf`

```sml
val sqrNf : quat_nf * elt_nf -> elt_nf
```

`sqrNf (alg, x)` computes `x^2` in `alg`.

### <a name="val-pownf"></a>`powNf`

```sml
val powNf : quat_nf * elt_nf * IntInf.int -> elt_nf
```

`powNf (alg, x, n)` computes `x^n` for signed integer `n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `n < 0` and `x` is not invertible.

### <a name="val-invoptnf"></a>`invOptNf`

```sml
val invOptNf : quat_nf * elt_nf -> elt_nf option
```

`invOptNf (alg, x)` returns `SOME (x^-1)` if `normNf (alg, x) <> 0`, else `NONE`.

### <a name="val-tracenf"></a>`traceNf`

```sml
val traceNf : quat_nf * elt_nf -> Nf.elt
```

`traceNf (alg, x)` returns the reduced trace `trd(x) = 2*x0` in `K`.

**Equivalents** Magma V2.30 H95 `Trace`.

### <a name="val-normnf"></a>`normNf`

```sml
val normNf : quat_nf * elt_nf -> Nf.elt
```

`normNf (alg, x)` returns the reduced norm `nrd(x)` in `K`.

**Equivalents** Magma V2.30 H95 `Norm`.

### <a name="val-conjugatenf"></a>`conjugateNf`

```sml
val conjugateNf : quat_nf * elt_nf -> elt_nf
```

`conjugateNf (alg, x)` applies the main involution `x |-> trd(x) - x`.

**Equivalents** Magma V2.30 H95 `Conjugate`.

### <a name="val-charpolynf"></a>`charPolyNf`

```sml
val charPolyNf : quat_nf * elt_nf -> Nf.elt PolyCtx.poly
```

`charPolyNf (alg, x)` returns the reduced characteristic polynomial `T^2 - trd(x)*T + nrd(x)` in `K[T]`.

### <a name="val-hilbertsymbolnf"></a>`hilbertSymbolNf`

```sml
val hilbertSymbolNf : Nf.t * Nf.elt * Nf.elt * nf_place -> int
```

`hilbertSymbolNf (k, a, b, pl)` computes the local Hilbert symbol `(a, b)_pl` in `{~1, 1}` over `k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `a = 0`, `b = 0`, or real place index is out of range.

**Equivalents** Magma V2.30 H95 `HilbertSymbol`.

### <a name="val-ramifiedplacesnf"></a>`ramifiedPlacesNf`

```sml
val ramifiedPlacesNf : quat_nf -> nf_place list
```

`ramifiedPlacesNf alg` returns all finite prime ideals and real places where `alg` ramifies (even total count).

**Equivalents** Magma V2.30 H95 `RamifiedPlaces`.

### <a name="val-discriminantnf"></a>`discriminantNf`

```sml
val discriminantNf : quat_nf -> Ideal.t
```

`discriminantNf alg` returns the finite discriminant ideal `D = prod_{pr ramified} pr` of `alg`.

**Equivalents** Magma V2.30 H95 `Discriminant`.

### <a name="val-isdefinitenf"></a>`isDefiniteNf`

```sml
val isDefiniteNf : quat_nf -> bool
```

`isDefiniteNf alg` returns `true` iff `centerNf alg` is totally real and `alg` ramifies at all real places.

**Equivalents** Magma V2.30 H95 `IsDefinite`.

### <a name="val-issplitnf"></a>`isSplitNf`

```sml
val isSplitNf : quat_nf -> bool
```

`isSplitNf alg` returns `true` iff `alg ~= M_2(K)` (`ramifiedPlacesNf alg = []`).

**Equivalents** Magma V2.30 H95 `IsMatrixRing`.

### <a name="val-ismatrixringnf"></a>`isMatrixRingNf`

```sml
val isMatrixRingNf : quat_nf -> matrix_iso_nf option
```

`isMatrixRingNf alg` returns an explicit isomorphism `alg -> M_2(K)` and its inverse when `alg` splits, else `NONE`.

**Equivalents** Magma V2.30 H95 `IsMatrixRing`.

### <a name="val-normspacenf"></a>`normSpaceNf`

```sml
val normSpaceNf : quat_nf -> Nf.elt MatCtx.mat
```

`normSpaceNf alg` returns the `4`\-by-`4` reduced-norm quadratic space matrix `diag(1, -a, -b, a*b)` over `K`.

**Equivalents** Magma V2.30 H95 `NormSpace`.

### <a name="val-normconicnf"></a>`normConicNf`

```sml
val normConicNf : quat_nf -> Nf.elt MatCtx.mat
```

`normConicNf alg` returns the `3`\-by-`3` pure-quaternion conic matrix `diag(a, b, -a*b)` over `K`.

**Equivalents** Magma V2.30 H95 `Conic`.

### <a name="val-tocsalgnf"></a>`toCsAlgNf`

```sml
val toCsAlgNf : quat_nf -> CsAlg.t
```

`toCsAlgNf alg` converts `alg` into a [`CsAlg.t`](../sig/CS_ALG.md#type-t) quaternion algebra over `centerNf alg`.

### <a name="val-orderfrompseudomatnf"></a>`orderFromPseudoMatNf`

```sml
val orderFromPseudoMatNf : quat_nf * (Nf.elt, Ideal.t) ModDed.pseudo_mat -> order_nf
```

`orderFromPseudoMatNf (alg, pm)` validates and constructs an `O_K`\-order from a rank-4 [`ModDed.pseudo_mat`](../../nf/sig/MOD_DED.md#type-pseudo_mat).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `pm` is not a full-rank unital subring.

**Equivalents** Magma V2.30 H95 `Order`.

### <a name="val-orderpseudomatnf"></a>`orderPseudoMatNf`

```sml
val orderPseudoMatNf : order_nf -> (Nf.elt, Ideal.t) ModDed.pseudo_mat
```

`orderPseudoMatNf ord` returns the canonical row-HNF [`ModDed.pseudo_mat`](../../nf/sig/MOD_DED.md#type-pseudo_mat) of `ord`.

**Equivalents** Magma V2.30 H95 `PseudoBasis`.

### <a name="val-maximalordernf"></a>`maximalOrderNf`

```sml
val maximalOrderNf : quat_nf -> order_nf
```

`maximalOrderNf alg` computes a maximal `O_K`\-order in `alg` of reduced discriminant `discriminantNf alg`.

**Equivalents** Magma V2.30 H95 `MaximalOrder`.

### <a name="val-eichlerordernf"></a>`eichlerOrderNf`

```sml
val eichlerOrderNf : order_nf * Ideal.t -> order_nf
```

`eichlerOrderNf (omax, levelIdeal)` computes an Eichler suborder of `omax` of integral level `levelIdeal`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `omax` is not maximal or `levelIdeal` is not integral and coprime to `D`.

**Equivalents** Magma V2.30 H95 `Order(O, N)`.

### <a name="val-pmaximalordernf"></a>`pMaximalOrderNf`

```sml
val pMaximalOrderNf : order_nf * Nf.prime_ideal -> order_nf
```

`pMaximalOrderNf (ord, pr)` enlarges `ord` to a `pr`\-maximal `O_K`\-order at prime ideal `pr`.

**Equivalents** Magma V2.30 H95 `pMaximalOrder`.

### <a name="val-orderintersectionnf"></a>`orderIntersectionNf`

```sml
val orderIntersectionNf : order_nf * order_nf -> order_nf
```

`orderIntersectionNf (o1, o2)` returns the exact intersection order `o1 cap o2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if `o1` and `o2` belong to different algebras.

### <a name="val-orderequalnf"></a>`orderEqualNf`

```sml
val orderEqualNf : order_nf * order_nf -> bool
```

`orderEqualNf (o1, o2)` tests exact equality of two `O_K`\-orders in the same algebra.

### <a name="val-orderalgnf"></a>`orderAlgNf`

```sml
val orderAlgNf : order_nf -> quat_nf
```

`orderAlgNf ord` returns the ambient quaternion algebra of `ord`.

### <a name="val-ordercontainsnf"></a>`orderContainsNf`

```sml
val orderContainsNf : order_nf * elt_nf -> bool
```

`orderContainsNf (ord, x)` tests whether `x` belongs to `ord`.

### <a name="val-orderdiscriminantnf"></a>`orderDiscriminantNf`

```sml
val orderDiscriminantNf : order_nf -> Ideal.t
```

`orderDiscriminantNf ord` returns the reduced discriminant ideal `discrd(ord)` of `ord`.

**Equivalents** Magma V2.30 H95 `Discriminant`.

### <a name="val-orderlevelnf"></a>`orderLevelNf`

```sml
val orderLevelNf : order_nf -> Ideal.t
```

`orderLevelNf ord` returns the Eichler level ideal `discrd(ord) * D^-1` of `ord`.

**Equivalents** Magma V2.30 H95 `Level`.

### <a name="val-ismaximalordernf"></a>`isMaximalOrderNf`

```sml
val isMaximalOrderNf : order_nf -> bool
```

`isMaximalOrderNf ord` returns `true` iff `orderDiscriminantNf ord = discriminantNf (orderAlgNf ord)`.

**Equivalents** Magma V2.30 H95 `IsMaximal`.

### <a name="val-iseichlerordernf"></a>`isEichlerOrderNf`

```sml
val isEichlerOrderNf : order_nf -> bool
```

`isEichlerOrderNf ord` tests whether `ord` is locally an intersection of two maximal orders at every prime ideal.

**Equivalents** Magma V2.30 H95 `IsEichler`.

### <a name="val-idealfromordernf"></a>`idealFromOrderNf`

```sml
val idealFromOrderNf : order_nf -> ideal_nf
```

`idealFromOrderNf ord` views `ord` as the principal unit ideal `1 * ord`.

### <a name="val-idealfrompseudomatnf"></a>`idealFromPseudoMatNf`

```sml
val idealFromPseudoMatNf : quat_nf * (Nf.elt, Ideal.t) ModDed.pseudo_mat -> ideal_nf
```

`idealFromPseudoMatNf (alg, pm)` builds a full-rank fractional `O_K`\-ideal from [`ModDed.pseudo_mat`](../../nf/sig/MOD_DED.md#type-pseudo_mat).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `pm` does not have rank 4.

### <a name="val-idealpseudomatnf"></a>`idealPseudoMatNf`

```sml
val idealPseudoMatNf : ideal_nf -> (Nf.elt, Ideal.t) ModDed.pseudo_mat
```

`idealPseudoMatNf idl` returns the canonical row-HNF [`ModDed.pseudo_mat`](../../nf/sig/MOD_DED.md#type-pseudo_mat) of `idl`.

### <a name="val-idealfromgensnf"></a>`idealFromGensNf`

```sml
val idealFromGensNf : order_nf * elt_nf list -> ideal_nf
```

`idealFromGensNf (ord, gens)` builds the left `ord`\-ideal `sum ord * g_i` generated by `gens`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `gens` spans less than rank 4.

### <a name="val-idealequalnf"></a>`idealEqualNf`

```sml
val idealEqualNf : ideal_nf * ideal_nf -> bool
```

`idealEqualNf (i1, i2)` tests exact equality of two `O_K`\-ideals in the same algebra.

### <a name="val-idealalgnf"></a>`idealAlgNf`

```sml
val idealAlgNf : ideal_nf -> quat_nf
```

`idealAlgNf idl` returns the ambient quaternion algebra of `idl`.

### <a name="val-idealcontainsnf"></a>`idealContainsNf`

```sml
val idealContainsNf : ideal_nf * elt_nf -> bool
```

`idealContainsNf (idl, x)` tests whether `x` belongs to `idl`.

### <a name="val-idealsubsetnf"></a>`idealSubsetNf`

```sml
val idealSubsetNf : ideal_nf * ideal_nf -> bool
```

`idealSubsetNf (i1, i2)` tests whether `i1 <= i2`.

### <a name="val-idealnormnf"></a>`idealNormNf`

```sml
val idealNormNf : ideal_nf -> Ideal.t
```

`idealNormNf idl` returns the reduced norm fractional ideal `nrd(idl)` of `O_K`.

**Equivalents** Magma V2.30 H95 `Norm`.

### <a name="val-leftordernf"></a>`leftOrderNf`

```sml
val leftOrderNf : ideal_nf -> order_nf
```

`leftOrderNf idl` returns the left order `O_L(idl) = {x : x * idl <= idl}`.

**Equivalents** Magma V2.30 H95 `LeftOrder`.

### <a name="val-rightordernf"></a>`rightOrderNf`

```sml
val rightOrderNf : ideal_nf -> order_nf
```

`rightOrderNf idl` returns the right order `O_R(idl) = {x : idl * x <= idl}`.

**Equivalents** Magma V2.30 H95 `RightOrder`.

### <a name="val-conjugateidealnf"></a>`conjugateIdealNf`

```sml
val conjugateIdealNf : ideal_nf -> ideal_nf
```

`conjugateIdealNf idl` returns the conjugate ideal `{bar(x) : x in idl}`.

**Equivalents** Magma V2.30 H95 `Conjugate`.

### <a name="val-idealaddnf"></a>`idealAddNf`

```sml
val idealAddNf : ideal_nf * ideal_nf -> ideal_nf
```

`idealAddNf (i1, i2)` returns the sum lattice `i1 + i2`.

### <a name="val-idealintersectnf"></a>`idealIntersectNf`

```sml
val idealIntersectNf : ideal_nf * ideal_nf -> ideal_nf
```

`idealIntersectNf (i1, i2)` returns the intersection lattice `i1 cap i2`.

### <a name="val-idealmulnf"></a>`idealMulNf`

```sml
val idealMulNf : ideal_nf * ideal_nf -> ideal_nf
```

`idealMulNf (i1, i2)` returns the product ideal `i1 * i2`.

### <a name="val-idealcolonleftnf"></a>`idealColonLeftNf`

```sml
val idealColonLeftNf : ideal_nf * ideal_nf -> ideal_nf
```

`idealColonLeftNf (i1, i2)` returns the left colon `{x : x * i2 <= i1}`.

**Equivalents** Magma V2.30 H95 `ColonIdeal`.

### <a name="val-idealcolonrightnf"></a>`idealColonRightNf`

```sml
val idealColonRightNf : ideal_nf * ideal_nf -> ideal_nf
```

`idealColonRightNf (i1, i2)` returns the right colon `{x : i2 * x <= i1}`.

**Equivalents** Magma V2.30 H95 `ColonIdeal`.

### <a name="val-connectingidealnf"></a>`connectingIdealNf`

```sml
val connectingIdealNf : order_nf * order_nf -> ideal_nf
```

`connectingIdealNf (o1, o2)` returns an integral ideal `I` with `leftOrderNf I = o1` and `rightOrderNf I = o2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `RingMismatch` if orders do not lie in the same Eichler genus.

**Equivalents** Magma V2.30 H95 `ConnectingIdeal`.

### <a name="val-unitgroupnormonenf"></a>`unitGroupNormOneNf`

```sml
val unitGroupNormOneNf : order_nf -> elt_nf list
```

`unitGroupNormOneNf ord` returns all norm-1 units `ord^1 = {u in ord : nrd(u) = 1}` of definite `ord`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ord` is not in a totally definite algebra.

**Equivalents** Magma V2.30 H95 `Units`.

### <a name="val-unitindexnf"></a>`unitIndexNf`

```sml
val unitIndexNf : Bnf.t * order_nf -> int
```

`unitIndexNf (bnf, ord)` returns the exact finite unit index `[ord^* : O_K^*]` of definite `ord`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ord` is not in a totally definite algebra.

### <a name="val-eichlermassnf"></a>`eichlerMassNf`

```sml
val eichlerMassNf : Bnf.t * order_nf -> Rational.t
```

`eichlerMassNf (bnf, ord)` returns the exact Eichler mass `sum_{[I]} 1 / [O_R(I)^* : O_K^*]` for definite `ord`.

Computes `2^(1-n) * |zeta_K(-1)| * h_K * Phi(D) * Psi(N)` over totally real `K`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Unsupported` if `ord` is not definite Eichler or `zeta_K(-1)` is unsupported.

**Equivalents** Magma V2.30 H95 `Mass`.

### <a name="val-pneighborsnf"></a>`pNeighborsNf`

```sml
val pNeighborsNf : ideal_nf * Nf.prime_ideal -> ideal_nf list
```

`pNeighborsNf (idl, pr)` computes all `N(pr) + 1` left `pr`\-neighbor ideals of `idl` at unramified `pr`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `pr` divides `discrd(rightOrderNf idl)`.

### <a name="val-leftidealclassesnf"></a>`leftIdealClassesNf`

```sml
val leftIdealClassesNf : Bnf.t * order_nf -> ideal_nf list
```

`leftIdealClassesNf (bnf, ord)` enumerates complete left `ord`\-ideal classes certified by the Eichler mass formula.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ord` is not a definite Eichler order.

**Equivalents** Magma V2.30 H95 `LeftIdealClasses`.

### <a name="val-classnumbernf"></a>`classNumberNf`

```sml
val classNumberNf : Bnf.t * order_nf -> int
```

`classNumberNf (bnf, ord)` returns the exact left ideal class number `h(ord)` of definite Eichler `ord`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ord` is not a definite Eichler order.

**Equivalents** Magma V2.30 H95 `ClassNumber`.

### <a name="val-isisomorphicidealnf"></a>`isIsomorphicIdealNf`

```sml
val isIsomorphicIdealNf : Bnf.t * ideal_nf * ideal_nf -> elt_nf option
```

`isIsomorphicIdealNf (bnf, i1, i2)` returns `SOME alpha` with `i1 * alpha = i2` for definite left ideals, else `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `RingMismatch` if ideals are not in the same definite algebra.

**Equivalents** Magma V2.30 H95 `IsIsomorphic`.

## Quaternion algebras and orders over rational function fields \`K(t)\`

### <a name="val-fromhilbertfun"></a>`fromHilbertFun`

```sml
val fromHilbertFun : 'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a quat_fun
```

`fromHilbertFun (f, a, b)` builds `(a, b)_F` over `F = K(t)` when `char K <> 2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `char K = 2`, `a = 0`, or `b = 0`.

**Equivalents** Magma V2.30 H95 `QuaternionAlgebra<F | a, b>`.

### <a name="val-fromhilbertfunff"></a>`fromHilbertFunFF`

```sml
val fromHilbertFunFF :
    'a RatFunField.uni_field * 'a RingCtx.finite_field_ctx * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
    -> 'a quat_fun
```

`fromHilbertFunFF (f, ffCtx, a, b)` builds `(a, b)_F` over global `F = F_q(t)` (`q` odd) with local arithmetic.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `char F_q = 2`, `a = 0`, or `b = 0`.

**Equivalents** Magma V2.30 H95 `QuaternionAlgebra<FunctionField(GF(q)) | a, b>`.

### <a name="val-fromartinschreierfun"></a>`fromArtinSchreierFun`

```sml
val fromArtinSchreierFun : 'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a quat_fun
```

`fromArtinSchreierFun (f, a, b)` builds char-2 quaternion algebra `[a, b)_F` (`i^2 + i = a`, `j^2 = b`, `ji = (i+1)j`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `char K <> 2` or `b = 0`.

**Equivalents** Magma V2.30 H95 `QuaternionAlgebra<F | a, b>` (char 2).

### <a name="val-fromartinschreierfunff"></a>`fromArtinSchreierFunFF`

```sml
val fromArtinSchreierFunFF :
    'a RatFunField.uni_field * 'a RingCtx.finite_field_ctx * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
    -> 'a quat_fun
```

`fromArtinSchreierFunFF (f, ffCtx, a, b)` builds char-2 `[a, b)_F` over global `F_{2^r}(t)` with local arithmetic.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `char F_q <> 2` or `b = 0`.

**Equivalents** Magma V2.30 H95 `QuaternionAlgebra<FunctionField(GF(2^r)) | a, b>`.

### <a name="val-basefieldfun"></a>`baseFieldFun`

```sml
val baseFieldFun : 'a quat_fun -> 'a RatFunField.uni_field
```

`baseFieldFun alg` returns the underlying rational function field `K(t)` of `alg`.

### <a name="val-paramsfun"></a>`paramsFun`

```sml
val paramsFun : 'a quat_fun -> 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
```

`paramsFun alg` returns the defining parameters `(a, b)` of `alg`.

### <a name="val-isartinschreierfun"></a>`isArtinSchreierFun`

```sml
val isArtinSchreierFun : 'a quat_fun -> bool
```

`isArtinSchreierFun alg` returns `true` iff `alg` is a characteristic-2 Artin-Schreier algebra `[a, b)_F`.

### <a name="val-zerofun"></a>`zeroFun`

```sml
val zeroFun : 'a quat_fun -> 'a elt_fun
```

`zeroFun alg` returns `0` in `alg`.

### <a name="val-onefun"></a>`oneFun`

```sml
val oneFun : 'a quat_fun -> 'a elt_fun
```

`oneFun alg` returns `1` in `alg`.

### <a name="val-igenfun"></a>`iGenFun`

```sml
val iGenFun : 'a quat_fun -> 'a elt_fun
```

`iGenFun alg` returns the generator `i` of `alg`.

### <a name="val-jgenfun"></a>`jGenFun`

```sml
val jGenFun : 'a quat_fun -> 'a elt_fun
```

`jGenFun alg` returns the generator `j` of `alg`.

### <a name="val-kgenfun"></a>`kGenFun`

```sml
val kGenFun : 'a quat_fun -> 'a elt_fun
```

`kGenFun alg` returns the generator `k = i*j` of `alg`.

### <a name="val-frombasefun"></a>`fromBaseFun`

```sml
val fromBaseFun : 'a quat_fun * 'a RatFunField.uni_elt -> 'a elt_fun
```

`fromBaseFun (alg, c)` embeds scalar `c in K(t)` into `alg`.

### <a name="val-fromcoordsfun"></a>`fromCoordsFun`

```sml
val fromCoordsFun :
    'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
    -> 'a elt_fun
```

`fromCoordsFun (x0, x1, x2, x3)` builds `x0 + x1*i + x2*j + x3*k`.

### <a name="val-tocoordsfun"></a>`toCoordsFun`

```sml
val toCoordsFun :
    'a elt_fun -> 'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
```

`toCoordsFun x` returns `(x0, x1, x2, x3)` for `x = x0 + x1*i + x2*j + x3*k`.

### <a name="val-equaleltfun"></a>`equalEltFun`

```sml
val equalEltFun : 'a quat_fun * 'a elt_fun * 'a elt_fun -> bool
```

`equalEltFun (alg, x, y)` tests exact equality `x = y` in `alg`.

### <a name="val-addfun"></a>`addFun`

```sml
val addFun : 'a quat_fun * 'a elt_fun * 'a elt_fun -> 'a elt_fun
```

`addFun (alg, x, y)` computes `x + y` in `alg`.

### <a name="val-subfun"></a>`subFun`

```sml
val subFun : 'a quat_fun * 'a elt_fun * 'a elt_fun -> 'a elt_fun
```

`subFun (alg, x, y)` computes `x - y` in `alg`.

### <a name="val-negfun"></a>`negFun`

```sml
val negFun : 'a quat_fun * 'a elt_fun -> 'a elt_fun
```

`negFun (alg, x)` computes `-x` in `alg`.

### <a name="val-scalefun"></a>`scaleFun`

```sml
val scaleFun : 'a quat_fun * 'a RatFunField.uni_elt * 'a elt_fun -> 'a elt_fun
```

`scaleFun (alg, c, x)` computes `c * x` for `c in K(t)`.

### <a name="val-mulfun"></a>`mulFun`

```sml
val mulFun : 'a quat_fun * 'a elt_fun * 'a elt_fun -> 'a elt_fun
```

`mulFun (alg, x, y)` computes `x * y` in `alg`.

### <a name="val-sqrfun"></a>`sqrFun`

```sml
val sqrFun : 'a quat_fun * 'a elt_fun -> 'a elt_fun
```

`sqrFun (alg, x)` computes `x^2` in `alg`.

### <a name="val-powfun"></a>`powFun`

```sml
val powFun : 'a quat_fun * 'a elt_fun * IntInf.int -> 'a elt_fun
```

`powFun (alg, x, n)` computes `x^n` for signed integer `n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `n < 0` and `x` is not invertible.

### <a name="val-invoptfun"></a>`invOptFun`

```sml
val invOptFun : 'a quat_fun * 'a elt_fun -> 'a elt_fun option
```

`invOptFun (alg, x)` returns `SOME (x^-1)` if `normFun (alg, x) <> 0`, else `NONE`.

### <a name="val-tracefun"></a>`traceFun`

```sml
val traceFun : 'a quat_fun * 'a elt_fun -> 'a RatFunField.uni_elt
```

`traceFun (alg, x)` returns the reduced trace `trd(x)` in `K(t)` (`2*x0` in char \<\> 2, `x1` in char 2).

**Equivalents** Magma V2.30 H95 `Trace`.

### <a name="val-normfun"></a>`normFun`

```sml
val normFun : 'a quat_fun * 'a elt_fun -> 'a RatFunField.uni_elt
```

`normFun (alg, x)` returns the reduced norm `nrd(x)` in `K(t)`.

**Equivalents** Magma V2.30 H95 `Norm`.

### <a name="val-conjugatefun"></a>`conjugateFun`

```sml
val conjugateFun : 'a quat_fun * 'a elt_fun -> 'a elt_fun
```

`conjugateFun (alg, x)` applies the main involution `x |-> trd(x) - x`.

**Equivalents** Magma V2.30 H95 `Conjugate`.

### <a name="val-charpolyfun"></a>`charPolyFun`

```sml
val charPolyFun : 'a quat_fun * 'a elt_fun -> 'a RatFunField.uni_elt PolyCtx.poly
```

`charPolyFun (alg, x)` returns the reduced characteristic polynomial `T^2 - trd(x)*T + nrd(x)` over `K(t)`.

### <a name="val-hilbertsymbolfun"></a>`hilbertSymbolFun`

```sml
val hilbertSymbolFun : 'a quat_fun * 'a fun_place -> int
```

`hilbertSymbolFun (alg, pl)` computes the local norm residue symbol in `{~1, 1}` over `F_q(t)` (odd or char 2).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `alg` is not over a finite field, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid `pl`.

**Equivalents** Magma V2.30 H95 `HilbertSymbol`.

### <a name="val-ramifiedplacesfun"></a>`ramifiedPlacesFun`

```sml
val ramifiedPlacesFun : 'a quat_fun -> 'a fun_place list
```

`ramifiedPlacesFun alg` returns all finite and infinite places of `F_q(t)` where `alg` ramifies (even count).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `alg` is not over a finite field.

**Equivalents** Magma V2.30 H95 `RamifiedPlaces`.

### <a name="val-discriminantfun"></a>`discriminantFun`

```sml
val discriminantFun : 'a quat_fun -> 'a PolyCtx.poly
```

`discriminantFun alg` returns the monic finite discriminant polynomial `prod_{p finite ramified} p(t)` in `F_q[t]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `alg` is not over a finite field.

**Equivalents** Magma V2.30 H95 `Discriminant`.

### <a name="val-issplitfun"></a>`isSplitFun`

```sml
val isSplitFun : 'a quat_fun -> bool
```

`isSplitFun alg` returns `true` iff `alg ~= M_2(F_q(t))` (`ramifiedPlacesFun alg = []`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `alg` is not over a finite field.

**Equivalents** Magma V2.30 H95 `IsMatrixRing`.

### <a name="val-ismatrixringfun"></a>`isMatrixRingFun`

```sml
val isMatrixRingFun : 'a quat_fun -> 'a matrix_iso_fun option
```

`isMatrixRingFun alg` returns an explicit isomorphism `alg -> M_2(F_q(t))` and inverse when split, else `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `alg` is not over a finite field and parameters are not squares.

**Equivalents** Magma V2.30 H95 `IsMatrixRing`.

### <a name="val-normspacefun"></a>`normSpaceFun`

```sml
val normSpaceFun : 'a quat_fun -> 'a RatFunField.uni_elt MatCtx.mat
```

`normSpaceFun alg` returns the `4`\-by-`4` upper-triangular reduced-norm matrix `Q` (`x^T * Q * x = nrd(x)`).

**Equivalents** Magma V2.30 H95 `NormSpace`.

### <a name="val-normconicfun"></a>`normConicFun`

```sml
val normConicFun : 'a quat_fun -> 'a RatFunField.uni_elt MatCtx.mat
```

`normConicFun alg` returns the `3`\-by-`3` trace-zero reduced-norm conic matrix over `K(t)`.

**Equivalents** Magma V2.30 H95 `Conic`.

### <a name="val-maximalorderfun"></a>`maximalOrderFun`

```sml
val maximalOrderFun : 'a quat_fun -> 'a order_fun
```

`maximalOrderFun alg` computes a maximal `F_q[t]`\-order in `alg` (odd char or char 2).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `alg` is not over a finite field.

**Equivalents** Magma V2.30 H95 `MaximalOrder`.

### <a name="val-eichlerorderfun"></a>`eichlerOrderFun`

```sml
val eichlerOrderFun : 'a order_fun * 'a PolyCtx.poly -> 'a order_fun
```

`eichlerOrderFun (omax, levelPoly)` computes an Eichler suborder of `omax` of monic level `levelPoly` coprime to `D`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Unsupported` on non-maximal `omax` or invalid `levelPoly`.

**Equivalents** Magma V2.30 H95 `Order(O, N)`.

### <a name="val-pmaximalorderfun"></a>`pMaximalOrderFun`

```sml
val pMaximalOrderFun : 'a order_fun * 'a PolyCtx.poly -> 'a order_fun
```

`pMaximalOrderFun (ord, p)` enlarges `ord` to a `p`\-maximal `F_q[t]`\-order at monic irreducible `p(t)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `NotIrreducible` if `p` is constant or reducible.

**Equivalents** Magma V2.30 H95 `pMaximalOrder`.

### <a name="val-orderintersectionfun"></a>`orderIntersectionFun`

```sml
val orderIntersectionFun : 'a order_fun * 'a order_fun -> 'a order_fun
```

`orderIntersectionFun (o1, o2)` returns the intersection order `o1 cap o2` over `K[t]`.

### <a name="val-orderequalfun"></a>`orderEqualFun`

```sml
val orderEqualFun : 'a order_fun * 'a order_fun -> bool
```

`orderEqualFun (o1, o2)` tests exact equality of two `K[t]`\-orders in the same algebra.

### <a name="val-orderalgfun"></a>`orderAlgFun`

```sml
val orderAlgFun : 'a order_fun -> 'a quat_fun
```

`orderAlgFun ord` returns the ambient function-field quaternion algebra of `ord`.

### <a name="val-orderbasisfun"></a>`orderBasisFun`

```sml
val orderBasisFun : 'a order_fun -> 'a elt_fun vector
```

`orderBasisFun ord` returns the canonical `K[t]`\-basis of `ord`.

**Equivalents** Magma V2.30 H95 `Basis`.

### <a name="val-ordercontainsfun"></a>`orderContainsFun`

```sml
val orderContainsFun : 'a order_fun * 'a elt_fun -> bool
```

`orderContainsFun (ord, x)` tests whether `x` belongs to `ord`.

### <a name="val-orderdiscriminantfun"></a>`orderDiscriminantFun`

```sml
val orderDiscriminantFun : 'a order_fun -> 'a PolyCtx.poly
```

`orderDiscriminantFun ord` returns the monic reduced discriminant polynomial `discrd(ord)` in `K[t]`.

**Equivalents** Magma V2.30 H95 `Discriminant`.

### <a name="val-orderlevelfun"></a>`orderLevelFun`

```sml
val orderLevelFun : 'a order_fun -> 'a PolyCtx.poly
```

`orderLevelFun ord` returns the Eichler level polynomial `discrd(ord) / D` in `F_q[t]`.

**Equivalents** Magma V2.30 H95 `Level`.

### <a name="val-ismaximalorderfun"></a>`isMaximalOrderFun`

```sml
val isMaximalOrderFun : 'a order_fun -> bool
```

`isMaximalOrderFun ord` returns `true` iff `orderDiscriminantFun ord` equals `discriminantFun (orderAlgFun ord)`.

**Equivalents** Magma V2.30 H95 `IsMaximal`.

### <a name="val-iseichlerorderfun"></a>`isEichlerOrderFun`

```sml
val isEichlerOrderFun : 'a order_fun -> bool
```

`isEichlerOrderFun ord` tests whether `ord` is locally Eichler at every finite prime dividing `discrd(ord)`.

**Equivalents** Magma V2.30 H95 `IsEichler`.

### <a name="val-idealfromorderfun"></a>`idealFromOrderFun`

```sml
val idealFromOrderFun : 'a order_fun -> 'a ideal_fun
```

`idealFromOrderFun ord` views `ord` as the principal unit ideal `1 * ord`.

### <a name="val-idealfromgensfun"></a>`idealFromGensFun`

```sml
val idealFromGensFun : 'a order_fun * 'a elt_fun list -> 'a ideal_fun
```

`idealFromGensFun (ord, gens)` builds the left `ord`\-ideal `sum ord * g_i` generated by `gens`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `gens` spans less than rank 4.

### <a name="val-idealequalfun"></a>`idealEqualFun`

```sml
val idealEqualFun : 'a ideal_fun * 'a ideal_fun -> bool
```

`idealEqualFun (i1, i2)` tests exact equality of two `K[t]`\-ideals in the same algebra.

### <a name="val-idealalgfun"></a>`idealAlgFun`

```sml
val idealAlgFun : 'a ideal_fun -> 'a quat_fun
```

`idealAlgFun idl` returns the ambient function-field quaternion algebra of `idl`.

### <a name="val-idealbasisfun"></a>`idealBasisFun`

```sml
val idealBasisFun : 'a ideal_fun -> 'a elt_fun vector
```

`idealBasisFun idl` returns the canonical `K[t]`\-basis of `idl`.

### <a name="val-idealcontainsfun"></a>`idealContainsFun`

```sml
val idealContainsFun : 'a ideal_fun * 'a elt_fun -> bool
```

`idealContainsFun (idl, x)` tests whether `x` belongs to `idl`.

### <a name="val-idealnormfun"></a>`idealNormFun`

```sml
val idealNormFun : 'a ideal_fun -> 'a RatFunField.uni_elt
```

`idealNormFun idl` returns the canonical monic reduced norm `nrd(idl)` in `K(t)`.

**Equivalents** Magma V2.30 H95 `Norm`.

### <a name="val-leftorderfun"></a>`leftOrderFun`

```sml
val leftOrderFun : 'a ideal_fun -> 'a order_fun
```

`leftOrderFun idl` returns the left order `O_L(idl) = {x : x * idl <= idl}`.

**Equivalents** Magma V2.30 H95 `LeftOrder`.

### <a name="val-rightorderfun"></a>`rightOrderFun`

```sml
val rightOrderFun : 'a ideal_fun -> 'a order_fun
```

`rightOrderFun idl` returns the right order `O_R(idl) = {x : idl * x <= idl}`.

**Equivalents** Magma V2.30 H95 `RightOrder`.

### <a name="val-conjugateidealfun"></a>`conjugateIdealFun`

```sml
val conjugateIdealFun : 'a ideal_fun -> 'a ideal_fun
```

`conjugateIdealFun idl` returns the conjugate ideal `{bar(x) : x in idl}`.

**Equivalents** Magma V2.30 H95 `Conjugate`.

### <a name="val-idealmulfun"></a>`idealMulFun`

```sml
val idealMulFun : 'a ideal_fun * 'a ideal_fun -> 'a ideal_fun
```

`idealMulFun (i1, i2)` returns the product ideal `i1 * i2`.

### <a name="val-idealcolonleftfun"></a>`idealColonLeftFun`

```sml
val idealColonLeftFun : 'a ideal_fun * 'a ideal_fun -> 'a ideal_fun
```

`idealColonLeftFun (i1, i2)` returns the left colon `{x : x * i2 <= i1}`.

**Equivalents** Magma V2.30 H95 `ColonIdeal`.

### <a name="val-idealcolonrightfun"></a>`idealColonRightFun`

```sml
val idealColonRightFun : 'a ideal_fun * 'a ideal_fun -> 'a ideal_fun
```

`idealColonRightFun (i1, i2)` returns the right colon `{x : i2 * x <= i1}`.

**Equivalents** Magma V2.30 H95 `ColonIdeal`.

---

<sub>Generated by runedoc from lib/math/csa/quat\_alg\_sig.sml; do not edit.</sub>
