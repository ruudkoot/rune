# signature MAGMA_ALG_QUAT

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ALG_QUAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 177 of 177 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_quat\_conic\_sig.sml](../../../../../lib/compat/magma/arith/magma_quat_conic_sig.sml) |

## Synopsis

```sml
signature MAGMA_ALG_QUAT
structure MagmaAlgQuat :> MAGMA_ALG_QUAT where type quat_q = QuatAlg.quat_q and type elt_q = QuatAlg.elt_q and type order_q = QuatAlg.order_q and type ideal_q = QuatAlg.ideal_q and type quat_nf = QuatAlg.quat_nf and type elt_nf = QuatAlg.elt_nf and type order_nf = QuatAlg.order_nf and type ideal_nf = QuatAlg.ideal_nf and type 'a quat_fun = 'a QuatAlg.quat_fun and type 'a elt_fun = 'a QuatAlg.elt_fun and type 'a order_fun = 'a QuatAlg.order_fun and type 'a ideal_fun = 'a QuatAlg.ideal_fun and type csa = CsAlg.t and type csa_elt = CsAlg.elt and type csa_lat = CsAlg.lattice
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaAlgQuat`](../str/MagmaAlgQuat.md) | Magma V2.30 typed compatibility facades for Quaternion Algebras (`H95`) and Rational Curves and Conics (`H130`). | [lib/compat/magma/arith/magma\_quat\_conic.sml](../../../../../lib/compat/magma/arith/magma_quat_conic.sml) |

Magma V2.30 Quaternion Algebras compatibility facade (`H95`).

**Equivalents** Magma V2.30 `H95` ([`QuaternionAlgebra`](#val-quaternionalgebra), [`QuaternionOrder`](#val-quaternionorder),
[`MaximalOrder`](#val-maximalorder), [`Discriminant`](#val-discriminant), [`Level`](#val-level), [`RamifiedPlaces`](#val-ramifiedplaces), [`HilbertSymbol`](#val-hilbertsymbol),
[`IsMatrixRing`](#val-ismatrixring), [`IsDefinite`](#val-isdefinite), [`IsMaximal`](#val-ismaximal), [`IsEichler`](#val-iseichler), `pMaximalOrder`,
[`LeftIdealClasses`](#val-leftidealclasses), [`ClassNumber`](#val-classnumber), [`Mass`](#val-mass), [`Units`](#val-units), [`LeftOrder`](#val-leftorder),
[`RightOrder`](#val-rightorder), [`Norm`](#val-norm), [`Trace`](#val-trace), [`Conjugate`](#val-conjugate), [`ConnectingIdeal`](#val-connectingideal),
[`IsIsomorphic`](#val-isisomorphic), [`NormSpace`](#val-normspace), [`Conic`](#val-conic), [`ThetaSeries`](#val-thetaseries)).

## Contents

[Types](#types) &middot;
[Quaternion algebras over \`Q\`](#quaternion-algebras-over-q) &middot;
[Quaternion orders, ideals, classes, units, and theta series over \`Q\`](#quaternion-orders-ideals-classes-units-and-theta-series-over-q) &middot;
[Quaternion algebras and orders over number fields \`K\`](#quaternion-algebras-and-orders-over-number-fields-k) &middot;
[Quaternion algebras and orders over rational function fields \`K(t)\`](#quaternion-algebras-and-orders-over-rational-function-fields-kt) &middot;
[Central simple algebra bridge (\`CsAlg\`)](#central-simple-algebra-bridge-csalg)

## Interface

<pre>
signature MAGMA_ALG_QUAT =
sig
  type <a href="#type-quat_q">quat_q</a>
  eqtype <a href="#type-elt_q">elt_q</a>
  type <a href="#type-order_q">order_q</a>
  type <a href="#type-ideal_q">ideal_q</a>
  type <a href="#type-q_place">q_place</a> = QuatAlg.q_place
  type <a href="#type-matrix_iso_q">matrix_iso_q</a> = QuatAlg.matrix_iso_q
  type <a href="#type-quat_nf">quat_nf</a>
  eqtype <a href="#type-elt_nf">elt_nf</a>
  type <a href="#type-order_nf">order_nf</a>
  type <a href="#type-ideal_nf">ideal_nf</a>
  type <a href="#type-nf_place">nf_place</a> = QuatAlg.nf_place
  type <a href="#type-matrix_iso_nf">matrix_iso_nf</a> = QuatAlg.matrix_iso_nf
  type 'a <a href="#type-quat_fun">quat_fun</a>
  type 'a <a href="#type-elt_fun">elt_fun</a>
  type 'a <a href="#type-order_fun">order_fun</a>
  type 'a <a href="#type-ideal_fun">ideal_fun</a>
  type 'a <a href="#type-fun_place">fun_place</a> = 'a QuatAlg.fun_place
  type 'a <a href="#type-matrix_iso_fun">matrix_iso_fun</a> = 'a QuatAlg.matrix_iso_fun
  type <a href="#type-csa">csa</a>
  eqtype <a href="#type-csa_elt">csa_elt</a>
  eqtype <a href="#type-csa_lat">csa_lat</a>
  type <a href="#type-csa_place">csa_place</a> = CsAlg.place
  val <a href="#val-quaternionalgebra">QuaternionAlgebra</a> : Rational.t * Rational.t -&gt; quat_q
  val <a href="#val-quaternionalgebrafromdisc">QuaternionAlgebraFromDisc</a> : IntInf.int list * bool -&gt; quat_q
  val <a href="#val-parameters">Parameters</a> : quat_q -&gt; Rational.t * Rational.t
  val <a href="#val-zero">Zero</a> : quat_q -&gt; elt_q
  val <a href="#val-one">One</a> : quat_q -&gt; elt_q
  val <a href="#val-igen">IGen</a> : quat_q -&gt; elt_q
  val <a href="#val-jgen">JGen</a> : quat_q -&gt; elt_q
  val <a href="#val-kgen">KGen</a> : quat_q -&gt; elt_q
  val <a href="#val-frombase">FromBase</a> : quat_q * Rational.t -&gt; elt_q
  val <a href="#val-fromcoords">FromCoords</a> : Rational.t * Rational.t * Rational.t * Rational.t -&gt; elt_q
  val <a href="#val-coordinates">Coordinates</a> : elt_q -&gt; Rational.t * Rational.t * Rational.t * Rational.t
  val <a href="#val-add">Add</a> : quat_q * elt_q * elt_q -&gt; elt_q
  val <a href="#val-sub">Sub</a> : quat_q * elt_q * elt_q -&gt; elt_q
  val <a href="#val-neg">Neg</a> : quat_q * elt_q -&gt; elt_q
  val <a href="#val-scale">Scale</a> : quat_q * Rational.t * elt_q -&gt; elt_q
  val <a href="#val-mul">Mul</a> : quat_q * elt_q * elt_q -&gt; elt_q
  val <a href="#val-square">Square</a> : quat_q * elt_q -&gt; elt_q
  val <a href="#val-pow">Pow</a> : quat_q * elt_q * IntInf.int -&gt; elt_q
  val <a href="#val-inverse">Inverse</a> : quat_q * elt_q -&gt; elt_q option
  val <a href="#val-trace">Trace</a> : quat_q * elt_q -&gt; Rational.t
  val <a href="#val-norm">Norm</a> : quat_q * elt_q -&gt; Rational.t
  val <a href="#val-conjugate">Conjugate</a> : quat_q * elt_q -&gt; elt_q
  val <a href="#val-characteristicpolynomial">CharacteristicPolynomial</a> : quat_q * elt_q -&gt; RatPoly.t
  val <a href="#val-hilbertsymbol">HilbertSymbol</a> : Rational.t * Rational.t * q_place -&gt; int
  val <a href="#val-ramifiedplaces">RamifiedPlaces</a> : quat_q -&gt; q_place list
  val <a href="#val-discriminant">Discriminant</a> : quat_q -&gt; IntInf.int
  val <a href="#val-isdefinite">IsDefinite</a> : quat_q -&gt; bool
  val <a href="#val-issplit">IsSplit</a> : quat_q -&gt; bool
  val <a href="#val-ismatrixring">IsMatrixRing</a> : quat_q -&gt; bool * matrix_iso_q option
  val <a href="#val-normspace">NormSpace</a> : quat_q -&gt; RatMat.t
  val <a href="#val-conic">Conic</a> : quat_q -&gt; RatMat.t
  val <a href="#val-tocsalg">ToCsAlg</a> : quat_q -&gt; csa
  val <a href="#val-quaternionorder">QuaternionOrder</a> : quat_q * elt_q vector -&gt; order_q
  val <a href="#val-maximalorder">MaximalOrder</a> : quat_q -&gt; order_q
  val <a href="#val-eichlerorder">EichlerOrder</a> : order_q * IntInf.int -&gt; order_q
  val <a href="#val-pmaximalorder">PMaximalOrder</a> : order_q * IntInf.int -&gt; order_q
  val <a href="#val-orderintersection">OrderIntersection</a> : order_q * order_q -&gt; order_q
  val <a href="#val-orderequal">OrderEqual</a> : order_q * order_q -&gt; bool
  val <a href="#val-orderalgebra">OrderAlgebra</a> : order_q -&gt; quat_q
  val <a href="#val-basis">Basis</a> : order_q -&gt; elt_q vector
  val <a href="#val-ordercontains">OrderContains</a> : order_q * elt_q -&gt; bool
  val <a href="#val-orderdiscriminant">OrderDiscriminant</a> : order_q -&gt; IntInf.int
  val <a href="#val-level">Level</a> : order_q -&gt; IntInf.int
  val <a href="#val-ismaximal">IsMaximal</a> : order_q -&gt; bool
  val <a href="#val-iseichler">IsEichler</a> : order_q -&gt; bool
  val <a href="#val-idealfromorder">IdealFromOrder</a> : order_q -&gt; ideal_q
  val <a href="#val-idealfrombasis">IdealFromBasis</a> : quat_q * elt_q vector -&gt; ideal_q
  val <a href="#val-leftideal">LeftIdeal</a> : order_q * elt_q list -&gt; ideal_q
  val <a href="#val-idealequal">IdealEqual</a> : ideal_q * ideal_q -&gt; bool
  val <a href="#val-idealalgebra">IdealAlgebra</a> : ideal_q -&gt; quat_q
  val <a href="#val-idealbasis">IdealBasis</a> : ideal_q -&gt; elt_q vector
  val <a href="#val-idealcontains">IdealContains</a> : ideal_q * elt_q -&gt; bool
  val <a href="#val-idealsubset">IdealSubset</a> : ideal_q * ideal_q -&gt; bool
  val <a href="#val-idealnorm">IdealNorm</a> : ideal_q -&gt; Rational.t
  val <a href="#val-leftorder">LeftOrder</a> : ideal_q -&gt; order_q
  val <a href="#val-rightorder">RightOrder</a> : ideal_q -&gt; order_q
  val <a href="#val-conjugateideal">ConjugateIdeal</a> : ideal_q -&gt; ideal_q
  val <a href="#val-idealadd">IdealAdd</a> : ideal_q * ideal_q -&gt; ideal_q
  val <a href="#val-idealintersect">IdealIntersect</a> : ideal_q * ideal_q -&gt; ideal_q
  val <a href="#val-idealmul">IdealMul</a> : ideal_q * ideal_q -&gt; ideal_q
  val <a href="#val-colonidealleft">ColonIdealLeft</a> : ideal_q * ideal_q -&gt; ideal_q
  val <a href="#val-colonidealright">ColonIdealRight</a> : ideal_q * ideal_q -&gt; ideal_q
  val <a href="#val-connectingideal">ConnectingIdeal</a> : order_q * order_q -&gt; ideal_q
  val <a href="#val-units">Units</a> : order_q -&gt; elt_q list
  val <a href="#val-unitgrouporder">UnitGroupOrder</a> : order_q -&gt; int
  val <a href="#val-mass">Mass</a> : order_q -&gt; Rational.t
  val <a href="#val-pneighbors">PNeighbors</a> : ideal_q * IntInf.int -&gt; ideal_q list
  val <a href="#val-leftidealclasses">LeftIdealClasses</a> : order_q -&gt; ideal_q list
  val <a href="#val-classnumber">ClassNumber</a> : order_q -&gt; int
  val <a href="#val-isisomorphic">IsIsomorphic</a> : ideal_q * ideal_q -&gt; bool * elt_q option
  val <a href="#val-grammatrix">GramMatrix</a> : ideal_q -&gt; IntMat.t
  val <a href="#val-representationnumbers">RepresentationNumbers</a> : ideal_q * int -&gt; IntInf.int vector
  val <a href="#val-thetaseries">ThetaSeries</a> : ideal_q * int -&gt; IntInf.int vector
  val <a href="#val-quaternionalgebranf">QuaternionAlgebraNf</a> : Nf.t * Nf.elt * Nf.elt -&gt; quat_nf
  val <a href="#val-quaternionalgebrafromdiscnf">QuaternionAlgebraFromDiscNf</a> : Nf.t * Nf.prime_ideal list * int list -&gt; quat_nf
  val <a href="#val-centernf">CenterNf</a> : quat_nf -&gt; Nf.t
  val <a href="#val-parametersnf">ParametersNf</a> : quat_nf -&gt; Nf.elt * Nf.elt
  val <a href="#val-fromcoordsnf">FromCoordsNf</a> : Nf.elt * Nf.elt * Nf.elt * Nf.elt -&gt; elt_nf
  val <a href="#val-coordinatesnf">CoordinatesNf</a> : elt_nf -&gt; Nf.elt * Nf.elt * Nf.elt * Nf.elt
  val <a href="#val-addnf">AddNf</a> : quat_nf * elt_nf * elt_nf -&gt; elt_nf
  val <a href="#val-mulnf">MulNf</a> : quat_nf * elt_nf * elt_nf -&gt; elt_nf
  val <a href="#val-tracenf">TraceNf</a> : quat_nf * elt_nf -&gt; Nf.elt
  val <a href="#val-normnf">NormNf</a> : quat_nf * elt_nf -&gt; Nf.elt
  val <a href="#val-conjugatenf">ConjugateNf</a> : quat_nf * elt_nf -&gt; elt_nf
  val <a href="#val-hilbertsymbolnf">HilbertSymbolNf</a> : Nf.t * Nf.elt * Nf.elt * nf_place -&gt; int
  val <a href="#val-ramifiedplacesnf">RamifiedPlacesNf</a> : quat_nf -&gt; nf_place list
  val <a href="#val-discriminantnf">DiscriminantNf</a> : quat_nf -&gt; Ideal.t
  val <a href="#val-isdefinitenf">IsDefiniteNf</a> : quat_nf -&gt; bool
  val <a href="#val-issplitnf">IsSplitNf</a> : quat_nf -&gt; bool
  val <a href="#val-ismatrixringnf">IsMatrixRingNf</a> : quat_nf -&gt; bool * matrix_iso_nf option
  val <a href="#val-normspacenf">NormSpaceNf</a> : quat_nf -&gt; Nf.elt MatCtx.mat
  val <a href="#val-conicnf">ConicNf</a> : quat_nf -&gt; Nf.elt MatCtx.mat
  val <a href="#val-tocsalgnf">ToCsAlgNf</a> : quat_nf -&gt; csa
  val <a href="#val-quaternionordernf">QuaternionOrderNf</a> : quat_nf * (Nf.elt, Ideal.t) ModDed.pseudo_mat -&gt; order_nf
  val <a href="#val-pseudobasisnf">PseudoBasisNf</a> : order_nf -&gt; (Nf.elt, Ideal.t) ModDed.pseudo_mat
  val <a href="#val-maximalordernf">MaximalOrderNf</a> : quat_nf -&gt; order_nf
  val <a href="#val-eichlerordernf">EichlerOrderNf</a> : order_nf * Ideal.t -&gt; order_nf
  val <a href="#val-pmaximalordernf">PMaximalOrderNf</a> : order_nf * Nf.prime_ideal -&gt; order_nf
  val <a href="#val-orderdiscriminantnf">OrderDiscriminantNf</a> : order_nf -&gt; Ideal.t
  val <a href="#val-levelnf">LevelNf</a> : order_nf -&gt; Ideal.t
  val <a href="#val-ismaximalnf">IsMaximalNf</a> : order_nf -&gt; bool
  val <a href="#val-iseichlernf">IsEichlerNf</a> : order_nf -&gt; bool
  val <a href="#val-leftidealnf">LeftIdealNf</a> : order_nf * elt_nf list -&gt; ideal_nf
  val <a href="#val-idealnormnf">IdealNormNf</a> : ideal_nf -&gt; Ideal.t
  val <a href="#val-leftordernf">LeftOrderNf</a> : ideal_nf -&gt; order_nf
  val <a href="#val-rightordernf">RightOrderNf</a> : ideal_nf -&gt; order_nf
  val <a href="#val-connectingidealnf">ConnectingIdealNf</a> : order_nf * order_nf -&gt; ideal_nf
  val <a href="#val-unitsnormonenf">UnitsNormOneNf</a> : order_nf -&gt; elt_nf list
  val <a href="#val-unitindexnf">UnitIndexNf</a> : Bnf.t * order_nf -&gt; int
  val <a href="#val-massnf">MassNf</a> : Bnf.t * order_nf -&gt; Rational.t
  val <a href="#val-pneighborsnf">PNeighborsNf</a> : ideal_nf * Nf.prime_ideal -&gt; ideal_nf list
  val <a href="#val-leftidealclassesnf">LeftIdealClassesNf</a> : Bnf.t * order_nf -&gt; ideal_nf list
  val <a href="#val-classnumbernf">ClassNumberNf</a> : Bnf.t * order_nf -&gt; int
  val <a href="#val-isisomorphicnf">IsIsomorphicNf</a> : Bnf.t * ideal_nf * ideal_nf -&gt; bool * elt_nf option
  val <a href="#val-quaternionalgebrafun">QuaternionAlgebraFun</a> : 'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -&gt; 'a quat_fun
  val <a href="#val-quaternionalgebrafunff">QuaternionAlgebraFunFF</a> :
      'a RatFunField.uni_field * 'a RingCtx.finite_field_ctx * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
      -&gt; 'a quat_fun
  val <a href="#val-artinschreierquaternionfun">ArtinSchreierQuaternionFun</a> :
      'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -&gt; 'a quat_fun
  val <a href="#val-artinschreierquaternionfunff">ArtinSchreierQuaternionFunFF</a> :
      'a RatFunField.uni_field * 'a RingCtx.finite_field_ctx * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
      -&gt; 'a quat_fun
  val <a href="#val-basefieldfun">BaseFieldFun</a> : 'a quat_fun -&gt; 'a RatFunField.uni_field
  val <a href="#val-parametersfun">ParametersFun</a> : 'a quat_fun -&gt; 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
  val <a href="#val-isartinschreierfun">IsArtinSchreierFun</a> : 'a quat_fun -&gt; bool
  val <a href="#val-fromcoordsfun">FromCoordsFun</a> :
      'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
      -&gt; 'a elt_fun
  val <a href="#val-addfun">AddFun</a> : 'a quat_fun * 'a elt_fun * 'a elt_fun -&gt; 'a elt_fun
  val <a href="#val-mulfun">MulFun</a> : 'a quat_fun * 'a elt_fun * 'a elt_fun -&gt; 'a elt_fun
  val <a href="#val-tracefun">TraceFun</a> : 'a quat_fun * 'a elt_fun -&gt; 'a RatFunField.uni_elt
  val <a href="#val-normfun">NormFun</a> : 'a quat_fun * 'a elt_fun -&gt; 'a RatFunField.uni_elt
  val <a href="#val-conjugatefun">ConjugateFun</a> : 'a quat_fun * 'a elt_fun -&gt; 'a elt_fun
  val <a href="#val-hilbertsymbolfun">HilbertSymbolFun</a> : 'a quat_fun * 'a fun_place -&gt; int
  val <a href="#val-ramifiedplacesfun">RamifiedPlacesFun</a> : 'a quat_fun -&gt; 'a fun_place list
  val <a href="#val-discriminantfun">DiscriminantFun</a> : 'a quat_fun -&gt; 'a PolyCtx.poly
  val <a href="#val-issplitfun">IsSplitFun</a> : 'a quat_fun -&gt; bool
  val <a href="#val-ismatrixringfun">IsMatrixRingFun</a> : 'a quat_fun -&gt; bool * 'a matrix_iso_fun option
  val <a href="#val-normspacefun">NormSpaceFun</a> : 'a quat_fun -&gt; 'a RatFunField.uni_elt MatCtx.mat
  val <a href="#val-conicfun">ConicFun</a> : 'a quat_fun -&gt; 'a RatFunField.uni_elt MatCtx.mat
  val <a href="#val-maximalorderfun">MaximalOrderFun</a> : 'a quat_fun -&gt; 'a order_fun
  val <a href="#val-eichlerorderfun">EichlerOrderFun</a> : 'a order_fun * 'a PolyCtx.poly -&gt; 'a order_fun
  val <a href="#val-pmaximalorderfun">PMaximalOrderFun</a> : 'a order_fun * 'a PolyCtx.poly -&gt; 'a order_fun
  val <a href="#val-orderbasisfun">OrderBasisFun</a> : 'a order_fun -&gt; 'a elt_fun vector
  val <a href="#val-orderdiscriminantfun">OrderDiscriminantFun</a> : 'a order_fun -&gt; 'a PolyCtx.poly
  val <a href="#val-levelfun">LevelFun</a> : 'a order_fun -&gt; 'a PolyCtx.poly
  val <a href="#val-ismaximalfun">IsMaximalFun</a> : 'a order_fun -&gt; bool
  val <a href="#val-iseichlerfun">IsEichlerFun</a> : 'a order_fun -&gt; bool
  val <a href="#val-leftidealfun">LeftIdealFun</a> : 'a order_fun * 'a elt_fun list -&gt; 'a ideal_fun
  val <a href="#val-idealnormfun">IdealNormFun</a> : 'a ideal_fun -&gt; 'a RatFunField.uni_elt
  val <a href="#val-leftorderfun">LeftOrderFun</a> : 'a ideal_fun -&gt; 'a order_fun
  val <a href="#val-rightorderfun">RightOrderFun</a> : 'a ideal_fun -&gt; 'a order_fun
  val <a href="#val-csalgquaternion">CsAlgQuaternion</a> : {<a href="#fld-csalgquaternion.center">center</a> : Nf.t, <a href="#fld-csalgquaternion.a">a</a> : Nf.elt, <a href="#fld-csalgquaternion.b">b</a> : Nf.elt, <a href="#fld-csalgquaternion.maxorder">maxOrder</a> : bool} -&gt; csa
  val <a href="#val-csalgfromhasse">CsAlgFromHasse</a> : {
    <a href="#fld-csalgfromhasse.center">center</a> : Nf.t,
    <a href="#fld-csalgfromhasse.degree">degree</a> : int,
    <a href="#fld-csalgfromhasse.finitehasse">finiteHasse</a> : (Nf.prime_ideal * int) list,
    <a href="#fld-csalgfromhasse.realhasse">realHasse</a> : int vector,
    <a href="#fld-csalgfromhasse.maxorder">maxOrder</a> : bool
  } -&gt; csa
  val <a href="#val-csalgdegree">CsAlgDegree</a> : csa -&gt; int
  val <a href="#val-csalgdiscriminant">CsAlgDiscriminant</a> : csa -&gt; IntInf.int
  val <a href="#val-csalghasseinvariant">CsAlgHasseInvariant</a> : csa * csa_place -&gt; Rational.t
  val <a href="#val-csalgschurindex">CsAlgSchurIndex</a> : csa * csa_place option -&gt; int
  val <a href="#val-csalgissplit">CsAlgIsSplit</a> : csa -&gt; bool
  val <a href="#val-csalgramifiedplaces">CsAlgRamifiedPlaces</a> : csa -&gt; csa_place list
  val <a href="#val-csalgeichlerbasis">CsAlgEichlerBasis</a> : csa * Ideal.t -&gt; csa_lat
end
</pre>

## Types

### <a name="type-quat_q"></a>`quat_q`

```sml
type quat_q
```

Quaternion algebra `(a, b)_Q` over `Q` ([`QuatAlg.quat_q`](../../../math/csa/sig/QUAT_ALG.md#type-quat_q), refined via `where type`).

### <a name="type-elt_q"></a>`elt_q`

```sml
eqtype elt_q
```

Element of a quaternion algebra over `Q` ([`QuatAlg.elt_q`](../../../math/csa/sig/QUAT_ALG.md#type-elt_q), refined via `where type`).

### <a name="type-order_q"></a>`order_q`

```sml
type order_q
```

Full `Z`\-order inside a quaternion algebra over `Q` ([`QuatAlg.order_q`](../../../math/csa/sig/QUAT_ALG.md#type-order_q), refined via `where type`).

### <a name="type-ideal_q"></a>`ideal_q`

```sml
type ideal_q
```

Full fractional `Z`\-ideal inside a quaternion algebra over `Q` ([`QuatAlg.ideal_q`](../../../math/csa/sig/QUAT_ALG.md#type-ideal_q), refined via `where type`).

### <a name="type-q_place"></a>`q_place`

```sml
type q_place = QuatAlg.q_place
```

Place of `Q`: finite prime or real infinity ([`QuatAlg.q_place`](../../../math/csa/sig/QUAT_ALG.md#type-q_place)).

### <a name="type-matrix_iso_q"></a>`matrix_iso_q`

```sml
type matrix_iso_q = QuatAlg.matrix_iso_q
```

Explicit matrix-ring isomorphism over `Q` ([`QuatAlg.matrix_iso_q`](../../../math/csa/sig/QUAT_ALG.md#type-matrix_iso_q)).

### <a name="type-quat_nf"></a>`quat_nf`

```sml
type quat_nf
```

Quaternion algebra `(a, b)_K` over a number field `K` ([`QuatAlg.quat_nf`](../../../math/csa/sig/QUAT_ALG.md#type-quat_nf), refined via `where type`).

### <a name="type-elt_nf"></a>`elt_nf`

```sml
eqtype elt_nf
```

Element of a quaternion algebra over `K` ([`QuatAlg.elt_nf`](../../../math/csa/sig/QUAT_ALG.md#type-elt_nf), refined via `where type`).

### <a name="type-order_nf"></a>`order_nf`

```sml
type order_nf
```

Full `O_K`\-order inside a quaternion algebra over `K` ([`QuatAlg.order_nf`](../../../math/csa/sig/QUAT_ALG.md#type-order_nf), refined via `where type`).

### <a name="type-ideal_nf"></a>`ideal_nf`

```sml
type ideal_nf
```

Full fractional `O_K`\-ideal inside a quaternion algebra over `K` ([`QuatAlg.ideal_nf`](../../../math/csa/sig/QUAT_ALG.md#type-ideal_nf), refined via `where type`).

### <a name="type-nf_place"></a>`nf_place`

```sml
type nf_place = QuatAlg.nf_place
```

Place of number field `K` ([`QuatAlg.nf_place`](../../../math/csa/sig/QUAT_ALG.md#type-nf_place)).

### <a name="type-matrix_iso_nf"></a>`matrix_iso_nf`

```sml
type matrix_iso_nf = QuatAlg.matrix_iso_nf
```

Explicit matrix-ring isomorphism over `K` ([`QuatAlg.matrix_iso_nf`](../../../math/csa/sig/QUAT_ALG.md#type-matrix_iso_nf)).

### <a name="type-quat_fun"></a>`quat_fun`

```sml
type 'a quat_fun
```

Quaternion algebra over rational function field `K(t)` (`'a QuatAlg.quat_fun`, refined via `where type`).

### <a name="type-elt_fun"></a>`elt_fun`

```sml
type 'a elt_fun
```

Element of a quaternion algebra over `K(t)` (`'a QuatAlg.elt_fun`, refined via `where type`).

### <a name="type-order_fun"></a>`order_fun`

```sml
type 'a order_fun
```

Full `K[t]`\-order inside a quaternion algebra over `K(t)` (`'a QuatAlg.order_fun`, refined via `where type`).

### <a name="type-ideal_fun"></a>`ideal_fun`

```sml
type 'a ideal_fun
```

Full fractional `K[t]`\-ideal inside a quaternion algebra over `K(t)` (`'a QuatAlg.ideal_fun`, refined via `where type`).

### <a name="type-fun_place"></a>`fun_place`

```sml
type 'a fun_place = 'a QuatAlg.fun_place
```

Place of rational function field `K(t)` (`'a QuatAlg.fun_place`).

### <a name="type-matrix_iso_fun"></a>`matrix_iso_fun`

```sml
type 'a matrix_iso_fun = 'a QuatAlg.matrix_iso_fun
```

Explicit matrix-ring isomorphism over `K(t)` (`'a QuatAlg.matrix_iso_fun`).

### <a name="type-csa"></a>`csa`

```sml
type csa
```

Central simple algebra handle ([`CsAlg.t`](../../../math/csa/sig/CS_ALG.md#type-t), refined via `where type`).

### <a name="type-csa_elt"></a>`csa_elt`

```sml
eqtype csa_elt
```

Central simple algebra element ([`CsAlg.elt`](../../../math/csa/sig/CS_ALG.md#type-elt), refined via `where type`).

### <a name="type-csa_lat"></a>`csa_lat`

```sml
eqtype csa_lat
```

Central simple algebra full lattice ([`CsAlg.lattice`](../../../math/csa/sig/CS_ALG.md#type-lattice), refined via `where type`).

### <a name="type-csa_place"></a>`csa_place`

```sml
type csa_place = CsAlg.place
```

Central simple algebra place ([`CsAlg.place`](../../../math/csa/sig/CS_ALG.md#type-place)).

## Quaternion algebras over \`Q\`

### <a name="val-quaternionalgebra"></a>`QuaternionAlgebra`

```sml
val QuaternionAlgebra : Rational.t * Rational.t -> quat_q
```

`QuaternionAlgebra (a, b)` constructs the quaternion algebra `(a, b)_Q` over `Q`.

### <a name="val-quaternionalgebrafromdisc"></a>`QuaternionAlgebraFromDisc`

```sml
val QuaternionAlgebraFromDisc : IntInf.int list * bool -> quat_q
```

`QuaternionAlgebraFromDisc (ramPrimes, ramInf)` constructs a quaternion algebra over `Q` from its ramified places.

### <a name="val-parameters"></a>`Parameters`

```sml
val Parameters : quat_q -> Rational.t * Rational.t
```

`Parameters alg` returns the Hilbert symbol parameters `(a, b)` of `alg`.

### <a name="val-zero"></a>`Zero`

```sml
val Zero : quat_q -> elt_q
```

`Zero alg` returns `0` in `alg`.

### <a name="val-one"></a>`One`

```sml
val One : quat_q -> elt_q
```

`One alg` returns `1` in `alg`.

### <a name="val-igen"></a>`IGen`

```sml
val IGen : quat_q -> elt_q
```

`IGen alg` returns the generator `i` of `alg`.

### <a name="val-jgen"></a>`JGen`

```sml
val JGen : quat_q -> elt_q
```

`JGen alg` returns the generator `j` of `alg`.

### <a name="val-kgen"></a>`KGen`

```sml
val KGen : quat_q -> elt_q
```

`KGen alg` returns the generator `k = i*j` of `alg`.

### <a name="val-frombase"></a>`FromBase`

```sml
val FromBase : quat_q * Rational.t -> elt_q
```

`FromBase (alg, c)` embeds scalar `c in Q` into `alg`.

### <a name="val-fromcoords"></a>`FromCoords`

```sml
val FromCoords : Rational.t * Rational.t * Rational.t * Rational.t -> elt_q
```

`FromCoords (x0, x1, x2, x3)` builds `x0 + x1*i + x2*j + x3*k`.

### <a name="val-coordinates"></a>`Coordinates`

```sml
val Coordinates : elt_q -> Rational.t * Rational.t * Rational.t * Rational.t
```

`Coordinates x` returns `(x0, x1, x2, x3)` for `x`.

### <a name="val-add"></a>`Add`

```sml
val Add : quat_q * elt_q * elt_q -> elt_q
```

`Add (alg, x, y)` computes `x + y` in `alg`.

### <a name="val-sub"></a>`Sub`

```sml
val Sub : quat_q * elt_q * elt_q -> elt_q
```

`Sub (alg, x, y)` computes `x - y` in `alg`.

### <a name="val-neg"></a>`Neg`

```sml
val Neg : quat_q * elt_q -> elt_q
```

`Neg (alg, x)` computes `-x` in `alg`.

### <a name="val-scale"></a>`Scale`

```sml
val Scale : quat_q * Rational.t * elt_q -> elt_q
```

`Scale (alg, c, x)` computes `c * x` in `alg`.

### <a name="val-mul"></a>`Mul`

```sml
val Mul : quat_q * elt_q * elt_q -> elt_q
```

`Mul (alg, x, y)` computes `x * y` in `alg`.

### <a name="val-square"></a>`Square`

```sml
val Square : quat_q * elt_q -> elt_q
```

`Square (alg, x)` computes `x^2` in `alg`.

### <a name="val-pow"></a>`Pow`

```sml
val Pow : quat_q * elt_q * IntInf.int -> elt_q
```

`Pow (alg, x, n)` computes `x^n` in `alg`.

### <a name="val-inverse"></a>`Inverse`

```sml
val Inverse : quat_q * elt_q -> elt_q option
```

`Inverse (alg, x)` returns `SOME (x^-1)` if `x` is invertible in `alg`, else `NONE`.

### <a name="val-trace"></a>`Trace`

```sml
val Trace : quat_q * elt_q -> Rational.t
```

`Trace (alg, x)` returns the reduced trace `trd(x)` in `Q`.

### <a name="val-norm"></a>`Norm`

```sml
val Norm : quat_q * elt_q -> Rational.t
```

`Norm (alg, x)` returns the reduced norm `nrd(x)` in `Q`.

### <a name="val-conjugate"></a>`Conjugate`

```sml
val Conjugate : quat_q * elt_q -> elt_q
```

`Conjugate (alg, x)` returns the quaternion conjugate `trd(x) - x`.

### <a name="val-characteristicpolynomial"></a>`CharacteristicPolynomial`

```sml
val CharacteristicPolynomial : quat_q * elt_q -> RatPoly.t
```

`CharacteristicPolynomial (alg, x)` returns the reduced characteristic polynomial of `x`.

### <a name="val-hilbertsymbol"></a>`HilbertSymbol`

```sml
val HilbertSymbol : Rational.t * Rational.t * q_place -> int
```

`HilbertSymbol (a, b, pl)` computes the local Hilbert symbol `(a, b)_pl` in `{~1, 1}`.

### <a name="val-ramifiedplaces"></a>`RamifiedPlaces`

```sml
val RamifiedPlaces : quat_q -> q_place list
```

`RamifiedPlaces alg` returns all finite primes and `InfQ` where `alg` ramifies.

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : quat_q -> IntInf.int
```

`Discriminant alg` returns the reduced discriminant `D` of `alg`.

### <a name="val-isdefinite"></a>`IsDefinite`

```sml
val IsDefinite : quat_q -> bool
```

`IsDefinite alg` returns `true` iff `alg` is ramified at `oo`.

### <a name="val-issplit"></a>`IsSplit`

```sml
val IsSplit : quat_q -> bool
```

`IsSplit alg` returns `true` iff `alg` splits as `M_2(Q)`.

### <a name="val-ismatrixring"></a>`IsMatrixRing`

```sml
val IsMatrixRing : quat_q -> bool * matrix_iso_q option
```

`IsMatrixRing alg` returns `(true, SOME iso)` if `alg ~= M_2(Q)`, else `(false, NONE)`.

### <a name="val-normspace"></a>`NormSpace`

```sml
val NormSpace : quat_q -> RatMat.t
```

`NormSpace alg` returns the `4x4` reduced-norm quadratic space matrix of `alg`.

### <a name="val-conic"></a>`Conic`

```sml
val Conic : quat_q -> RatMat.t
```

`Conic alg` returns the `3x3` pure-quaternion norm conic matrix of `alg`.

### <a name="val-tocsalg"></a>`ToCsAlg`

```sml
val ToCsAlg : quat_q -> csa
```

`ToCsAlg alg` converts `alg` into a [`CsAlg.t`](../../../math/csa/sig/CS_ALG.md#type-t) over `Q`.

## Quaternion orders, ideals, classes, units, and theta series over \`Q\`

### <a name="val-quaternionorder"></a>`QuaternionOrder`

```sml
val QuaternionOrder : quat_q * elt_q vector -> order_q
```

`QuaternionOrder (alg, basis)` validates and constructs a `Z`\-order in `alg`.

### <a name="val-maximalorder"></a>`MaximalOrder`

```sml
val MaximalOrder : quat_q -> order_q
```

`MaximalOrder alg` computes a maximal `Z`\-order in `alg`.

### <a name="val-eichlerorder"></a>`EichlerOrder`

```sml
val EichlerOrder : order_q * IntInf.int -> order_q
```

`EichlerOrder (omax, level)` computes an Eichler suborder of `omax` of level `level`.

### <a name="val-pmaximalorder"></a>`PMaximalOrder`

```sml
val PMaximalOrder : order_q * IntInf.int -> order_q
```

`PMaximalOrder (ord, p)` enlarges `ord` to a `p`\-maximal order at prime `p`.

### <a name="val-orderintersection"></a>`OrderIntersection`

```sml
val OrderIntersection : order_q * order_q -> order_q
```

`OrderIntersection (o1, o2)` returns `o1 cap o2`.

### <a name="val-orderequal"></a>`OrderEqual`

```sml
val OrderEqual : order_q * order_q -> bool
```

`OrderEqual (o1, o2)` tests exact equality of two orders over `Q`.

### <a name="val-orderalgebra"></a>`OrderAlgebra`

```sml
val OrderAlgebra : order_q -> quat_q
```

`OrderAlgebra ord` returns the ambient quaternion algebra of `ord`.

### <a name="val-basis"></a>`Basis`

```sml
val Basis : order_q -> elt_q vector
```

`Basis ord` returns the canonical `Z`\-basis of `ord`.

### <a name="val-ordercontains"></a>`OrderContains`

```sml
val OrderContains : order_q * elt_q -> bool
```

`OrderContains (ord, x)` tests whether `x` belongs to `ord`.

### <a name="val-orderdiscriminant"></a>`OrderDiscriminant`

```sml
val OrderDiscriminant : order_q -> IntInf.int
```

`OrderDiscriminant ord` returns the reduced discriminant `discrd(ord)`.

### <a name="val-level"></a>`Level`

```sml
val Level : order_q -> IntInf.int
```

`Level ord` returns the Eichler level `discrd(ord) / D` of `ord`.

### <a name="val-ismaximal"></a>`IsMaximal`

```sml
val IsMaximal : order_q -> bool
```

`IsMaximal ord` tests whether `ord` is a maximal order.

### <a name="val-iseichler"></a>`IsEichler`

```sml
val IsEichler : order_q -> bool
```

`IsEichler ord` tests whether `ord` is an Eichler order.

### <a name="val-idealfromorder"></a>`IdealFromOrder`

```sml
val IdealFromOrder : order_q -> ideal_q
```

`IdealFromOrder ord` views `ord` as the principal unit ideal `1 * ord`.

### <a name="val-idealfrombasis"></a>`IdealFromBasis`

```sml
val IdealFromBasis : quat_q * elt_q vector -> ideal_q
```

`IdealFromBasis (alg, basis)` builds a full-rank fractional `Z`\-lattice in `alg`.

### <a name="val-leftideal"></a>`LeftIdeal`

```sml
val LeftIdeal : order_q * elt_q list -> ideal_q
```

`LeftIdeal (ord, gens)` constructs the left `ord`\-ideal generated by `gens`.

### <a name="val-idealequal"></a>`IdealEqual`

```sml
val IdealEqual : ideal_q * ideal_q -> bool
```

`IdealEqual (i1, i2)` tests exact equality of two ideals over `Q`.

### <a name="val-idealalgebra"></a>`IdealAlgebra`

```sml
val IdealAlgebra : ideal_q -> quat_q
```

`IdealAlgebra idl` returns the ambient quaternion algebra of `idl`.

### <a name="val-idealbasis"></a>`IdealBasis`

```sml
val IdealBasis : ideal_q -> elt_q vector
```

`IdealBasis idl` returns the canonical `Z`\-basis of `idl`.

### <a name="val-idealcontains"></a>`IdealContains`

```sml
val IdealContains : ideal_q * elt_q -> bool
```

`IdealContains (idl, x)` tests whether `x` belongs to `idl`.

### <a name="val-idealsubset"></a>`IdealSubset`

```sml
val IdealSubset : ideal_q * ideal_q -> bool
```

`IdealSubset (i1, i2)` tests whether `i1 <= i2`.

### <a name="val-idealnorm"></a>`IdealNorm`

```sml
val IdealNorm : ideal_q -> Rational.t
```

`IdealNorm idl` returns the exact reduced norm `nrd(idl)`.

### <a name="val-leftorder"></a>`LeftOrder`

```sml
val LeftOrder : ideal_q -> order_q
```

`LeftOrder idl` returns the left order `O_L(idl)`.

### <a name="val-rightorder"></a>`RightOrder`

```sml
val RightOrder : ideal_q -> order_q
```

`RightOrder idl` returns the right order `O_R(idl)`.

### <a name="val-conjugateideal"></a>`ConjugateIdeal`

```sml
val ConjugateIdeal : ideal_q -> ideal_q
```

`ConjugateIdeal idl` returns the conjugate ideal of `idl`.

### <a name="val-idealadd"></a>`IdealAdd`

```sml
val IdealAdd : ideal_q * ideal_q -> ideal_q
```

`IdealAdd (i1, i2)` returns the sum lattice `i1 + i2`.

### <a name="val-idealintersect"></a>`IdealIntersect`

```sml
val IdealIntersect : ideal_q * ideal_q -> ideal_q
```

`IdealIntersect (i1, i2)` returns `i1 cap i2`.

### <a name="val-idealmul"></a>`IdealMul`

```sml
val IdealMul : ideal_q * ideal_q -> ideal_q
```

`IdealMul (i1, i2)` returns the product ideal `i1 * i2`.

### <a name="val-colonidealleft"></a>`ColonIdealLeft`

```sml
val ColonIdealLeft : ideal_q * ideal_q -> ideal_q
```

`ColonIdealLeft (i1, i2)` returns `{x : x * i2 <= i1}`.

### <a name="val-colonidealright"></a>`ColonIdealRight`

```sml
val ColonIdealRight : ideal_q * ideal_q -> ideal_q
```

`ColonIdealRight (i1, i2)` returns `{x : i2 * x <= i1}`.

### <a name="val-connectingideal"></a>`ConnectingIdeal`

```sml
val ConnectingIdeal : order_q * order_q -> ideal_q
```

`ConnectingIdeal (o1, o2)` returns an integral connecting ideal between `o1` and `o2`.

### <a name="val-units"></a>`Units`

```sml
val Units : order_q -> elt_q list
```

`Units ord` returns all finite units of definite order `ord`.

### <a name="val-unitgrouporder"></a>`UnitGroupOrder`

```sml
val UnitGroupOrder : order_q -> int
```

`UnitGroupOrder ord` returns `|ord^*|` for definite order `ord`.

### <a name="val-mass"></a>`Mass`

```sml
val Mass : order_q -> Rational.t
```

`Mass ord` returns the Eichler mass of definite Eichler order `ord`.

### <a name="val-pneighbors"></a>`PNeighbors`

```sml
val PNeighbors : ideal_q * IntInf.int -> ideal_q list
```

`PNeighbors (idl, p)` computes all left `p`\-neighbor ideals of `idl`.

### <a name="val-leftidealclasses"></a>`LeftIdealClasses`

```sml
val LeftIdealClasses : order_q -> ideal_q list
```

`LeftIdealClasses ord` enumerates complete left `ord`\-ideal class representatives.

### <a name="val-classnumber"></a>`ClassNumber`

```sml
val ClassNumber : order_q -> int
```

`ClassNumber ord` returns the exact left ideal class number `h(ord)`.

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic : ideal_q * ideal_q -> bool * elt_q option
```

`IsIsomorphic (i1, i2)` returns `(true, SOME alpha)` if `i1 * alpha = i2`, else `(false, NONE)`.

### <a name="val-grammatrix"></a>`GramMatrix`

```sml
val GramMatrix : ideal_q -> IntMat.t
```

`GramMatrix idl` returns the rescaled even integer Gram matrix of `idl`.

### <a name="val-representationnumbers"></a>`RepresentationNumbers`

```sml
val RepresentationNumbers : ideal_q * int -> IntInf.int vector
```

`RepresentationNumbers (idl, bound)` counts norm representation numbers up to `bound`.

### <a name="val-thetaseries"></a>`ThetaSeries`

```sml
val ThetaSeries : ideal_q * int -> IntInf.int vector
```

`ThetaSeries (idl, prec)` returns reduced-norm theta series coefficients up to `prec`.

## Quaternion algebras and orders over number fields \`K\`

### <a name="val-quaternionalgebranf"></a>`QuaternionAlgebraNf`

```sml
val QuaternionAlgebraNf : Nf.t * Nf.elt * Nf.elt -> quat_nf
```

`QuaternionAlgebraNf (k, a, b)` constructs `(a, b)_K` over number field `k`.

### <a name="val-quaternionalgebrafromdiscnf"></a>`QuaternionAlgebraFromDiscNf`

```sml
val QuaternionAlgebraFromDiscNf : Nf.t * Nf.prime_ideal list * int list -> quat_nf
```

`QuaternionAlgebraFromDiscNf (k, ramPrimes, ramReals)` builds a quaternion algebra over `k` from ramified places.

### <a name="val-centernf"></a>`CenterNf`

```sml
val CenterNf : quat_nf -> Nf.t
```

`CenterNf alg` returns the center number field `K` of `alg`.

### <a name="val-parametersnf"></a>`ParametersNf`

```sml
val ParametersNf : quat_nf -> Nf.elt * Nf.elt
```

`ParametersNf alg` returns the Hilbert symbol parameters `(a, b)` of `alg`.

### <a name="val-fromcoordsnf"></a>`FromCoordsNf`

```sml
val FromCoordsNf : Nf.elt * Nf.elt * Nf.elt * Nf.elt -> elt_nf
```

`FromCoordsNf (x0, x1, x2, x3)` builds `x0 + x1*i + x2*j + x3*k` over `K`.

### <a name="val-coordinatesnf"></a>`CoordinatesNf`

```sml
val CoordinatesNf : elt_nf -> Nf.elt * Nf.elt * Nf.elt * Nf.elt
```

`CoordinatesNf x` returns `(x0, x1, x2, x3)` for `x`.

### <a name="val-addnf"></a>`AddNf`

```sml
val AddNf : quat_nf * elt_nf * elt_nf -> elt_nf
```

`AddNf (alg, x, y)` computes `x + y` in `alg`.

### <a name="val-mulnf"></a>`MulNf`

```sml
val MulNf : quat_nf * elt_nf * elt_nf -> elt_nf
```

`MulNf (alg, x, y)` computes `x * y` in `alg`.

### <a name="val-tracenf"></a>`TraceNf`

```sml
val TraceNf : quat_nf * elt_nf -> Nf.elt
```

`TraceNf (alg, x)` returns the reduced trace `trd(x)` in `K`.

### <a name="val-normnf"></a>`NormNf`

```sml
val NormNf : quat_nf * elt_nf -> Nf.elt
```

`NormNf (alg, x)` returns the reduced norm `nrd(x)` in `K`.

### <a name="val-conjugatenf"></a>`ConjugateNf`

```sml
val ConjugateNf : quat_nf * elt_nf -> elt_nf
```

`ConjugateNf (alg, x)` applies the main involution in `alg`.

### <a name="val-hilbertsymbolnf"></a>`HilbertSymbolNf`

```sml
val HilbertSymbolNf : Nf.t * Nf.elt * Nf.elt * nf_place -> int
```

`HilbertSymbolNf (k, a, b, pl)` computes the local Hilbert symbol `(a, b)_pl` over `k`.

### <a name="val-ramifiedplacesnf"></a>`RamifiedPlacesNf`

```sml
val RamifiedPlacesNf : quat_nf -> nf_place list
```

`RamifiedPlacesNf alg` returns all finite and real ramified places of `alg`.

### <a name="val-discriminantnf"></a>`DiscriminantNf`

```sml
val DiscriminantNf : quat_nf -> Ideal.t
```

`DiscriminantNf alg` returns the finite discriminant ideal of `alg`.

### <a name="val-isdefinitenf"></a>`IsDefiniteNf`

```sml
val IsDefiniteNf : quat_nf -> bool
```

`IsDefiniteNf alg` tests whether `alg` is totally definite.

### <a name="val-issplitnf"></a>`IsSplitNf`

```sml
val IsSplitNf : quat_nf -> bool
```

`IsSplitNf alg` tests whether `alg ~= M_2(K)`.

### <a name="val-ismatrixringnf"></a>`IsMatrixRingNf`

```sml
val IsMatrixRingNf : quat_nf -> bool * matrix_iso_nf option
```

`IsMatrixRingNf alg` returns `(true, SOME iso)` if `alg ~= M_2(K)`, else `(false, NONE)`.

### <a name="val-normspacenf"></a>`NormSpaceNf`

```sml
val NormSpaceNf : quat_nf -> Nf.elt MatCtx.mat
```

`NormSpaceNf alg` returns the `4x4` reduced-norm quadratic space matrix over `K`.

### <a name="val-conicnf"></a>`ConicNf`

```sml
val ConicNf : quat_nf -> Nf.elt MatCtx.mat
```

`ConicNf alg` returns the `3x3` pure-quaternion norm conic matrix over `K`.

### <a name="val-tocsalgnf"></a>`ToCsAlgNf`

```sml
val ToCsAlgNf : quat_nf -> csa
```

`ToCsAlgNf alg` converts `alg` into a [`CsAlg.t`](../../../math/csa/sig/CS_ALG.md#type-t) over `K`.

### <a name="val-quaternionordernf"></a>`QuaternionOrderNf`

```sml
val QuaternionOrderNf : quat_nf * (Nf.elt, Ideal.t) ModDed.pseudo_mat -> order_nf
```

`QuaternionOrderNf (alg, pm)` constructs an `O_K`\-order from a [`ModDed.pseudo_mat`](../../../math/nf/sig/MOD_DED.md#type-pseudo_mat).

### <a name="val-pseudobasisnf"></a>`PseudoBasisNf`

```sml
val PseudoBasisNf : order_nf -> (Nf.elt, Ideal.t) ModDed.pseudo_mat
```

`PseudoBasisNf ord` returns the canonical [`ModDed.pseudo_mat`](../../../math/nf/sig/MOD_DED.md#type-pseudo_mat) of `ord`.

### <a name="val-maximalordernf"></a>`MaximalOrderNf`

```sml
val MaximalOrderNf : quat_nf -> order_nf
```

`MaximalOrderNf alg` computes a maximal `O_K`\-order in `alg`.

### <a name="val-eichlerordernf"></a>`EichlerOrderNf`

```sml
val EichlerOrderNf : order_nf * Ideal.t -> order_nf
```

`EichlerOrderNf (omax, levelIdeal)` computes an Eichler suborder of `omax`.

### <a name="val-pmaximalordernf"></a>`PMaximalOrderNf`

```sml
val PMaximalOrderNf : order_nf * Nf.prime_ideal -> order_nf
```

`PMaximalOrderNf (ord, pr)` enlarges `ord` to a `pr`\-maximal `O_K`\-order.

### <a name="val-orderdiscriminantnf"></a>`OrderDiscriminantNf`

```sml
val OrderDiscriminantNf : order_nf -> Ideal.t
```

`OrderDiscriminantNf ord` returns the reduced discriminant ideal of `ord`.

### <a name="val-levelnf"></a>`LevelNf`

```sml
val LevelNf : order_nf -> Ideal.t
```

`LevelNf ord` returns the Eichler level ideal of `ord`.

### <a name="val-ismaximalnf"></a>`IsMaximalNf`

```sml
val IsMaximalNf : order_nf -> bool
```

`IsMaximalNf ord` tests whether `ord` is maximal over `O_K`.

### <a name="val-iseichlernf"></a>`IsEichlerNf`

```sml
val IsEichlerNf : order_nf -> bool
```

`IsEichlerNf ord` tests whether `ord` is Eichler over `O_K`.

### <a name="val-leftidealnf"></a>`LeftIdealNf`

```sml
val LeftIdealNf : order_nf * elt_nf list -> ideal_nf
```

`LeftIdealNf (ord, gens)` builds the left `ord`\-ideal generated by `gens`.

### <a name="val-idealnormnf"></a>`IdealNormNf`

```sml
val IdealNormNf : ideal_nf -> Ideal.t
```

`IdealNormNf idl` returns the reduced norm fractional ideal of `idl`.

### <a name="val-leftordernf"></a>`LeftOrderNf`

```sml
val LeftOrderNf : ideal_nf -> order_nf
```

`LeftOrderNf idl` returns the left order of `idl`.

### <a name="val-rightordernf"></a>`RightOrderNf`

```sml
val RightOrderNf : ideal_nf -> order_nf
```

`RightOrderNf idl` returns the right order of `idl`.

### <a name="val-connectingidealnf"></a>`ConnectingIdealNf`

```sml
val ConnectingIdealNf : order_nf * order_nf -> ideal_nf
```

`ConnectingIdealNf (o1, o2)` computes a connecting ideal between `o1` and `o2`.

### <a name="val-unitsnormonenf"></a>`UnitsNormOneNf`

```sml
val UnitsNormOneNf : order_nf -> elt_nf list
```

`UnitsNormOneNf ord` returns all norm-1 units of definite `ord`.

### <a name="val-unitindexnf"></a>`UnitIndexNf`

```sml
val UnitIndexNf : Bnf.t * order_nf -> int
```

`UnitIndexNf (bnf, ord)` returns `[ord^* : O_K^*]` for definite `ord`.

### <a name="val-massnf"></a>`MassNf`

```sml
val MassNf : Bnf.t * order_nf -> Rational.t
```

`MassNf (bnf, ord)` returns the Eichler mass of definite Eichler `ord`.

### <a name="val-pneighborsnf"></a>`PNeighborsNf`

```sml
val PNeighborsNf : ideal_nf * Nf.prime_ideal -> ideal_nf list
```

`PNeighborsNf (idl, pr)` computes all left `pr`\-neighbors of `idl`.

### <a name="val-leftidealclassesnf"></a>`LeftIdealClassesNf`

```sml
val LeftIdealClassesNf : Bnf.t * order_nf -> ideal_nf list
```

`LeftIdealClassesNf (bnf, ord)` enumerates left `ord`\-ideal class representatives.

### <a name="val-classnumbernf"></a>`ClassNumberNf`

```sml
val ClassNumberNf : Bnf.t * order_nf -> int
```

`ClassNumberNf (bnf, ord)` returns the exact left ideal class number of `ord`.

### <a name="val-isisomorphicnf"></a>`IsIsomorphicNf`

```sml
val IsIsomorphicNf : Bnf.t * ideal_nf * ideal_nf -> bool * elt_nf option
```

`IsIsomorphicNf (bnf, i1, i2)` returns `(true, SOME alpha)` if `i1 * alpha = i2`, else `(false, NONE)`.

## Quaternion algebras and orders over rational function fields \`K(t)\`

### <a name="val-quaternionalgebrafun"></a>`QuaternionAlgebraFun`

```sml
val QuaternionAlgebraFun : 'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a quat_fun
```

`QuaternionAlgebraFun (f, a, b)` builds `(a, b)_F` over `F = K(t)` (`char <> 2`).

### <a name="val-quaternionalgebrafunff"></a>`QuaternionAlgebraFunFF`

```sml
val QuaternionAlgebraFunFF :
    'a RatFunField.uni_field * 'a RingCtx.finite_field_ctx * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
    -> 'a quat_fun
```

`QuaternionAlgebraFunFF (f, ffCtx, a, b)` builds `(a, b)_F` over `F_q(t)` (`q` odd).

### <a name="val-artinschreierquaternionfun"></a>`ArtinSchreierQuaternionFun`

```sml
val ArtinSchreierQuaternionFun :
    'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a quat_fun
```

`ArtinSchreierQuaternionFun (f, a, b)` builds char-2 `[a, b)_F` over `K(t)`.

### <a name="val-artinschreierquaternionfunff"></a>`ArtinSchreierQuaternionFunFF`

```sml
val ArtinSchreierQuaternionFunFF :
    'a RatFunField.uni_field * 'a RingCtx.finite_field_ctx * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
    -> 'a quat_fun
```

`ArtinSchreierQuaternionFunFF (f, ffCtx, a, b)` builds char-2 `[a, b)_F` over `F_{2^r}(t)`.

### <a name="val-basefieldfun"></a>`BaseFieldFun`

```sml
val BaseFieldFun : 'a quat_fun -> 'a RatFunField.uni_field
```

`BaseFieldFun alg` returns the underlying rational function field `K(t)`.

### <a name="val-parametersfun"></a>`ParametersFun`

```sml
val ParametersFun : 'a quat_fun -> 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
```

`ParametersFun alg` returns the defining parameters `(a, b)` of `alg`.

### <a name="val-isartinschreierfun"></a>`IsArtinSchreierFun`

```sml
val IsArtinSchreierFun : 'a quat_fun -> bool
```

`IsArtinSchreierFun alg` tests whether `alg` is a char-2 Artin-Schreier algebra.

### <a name="val-fromcoordsfun"></a>`FromCoordsFun`

```sml
val FromCoordsFun :
    'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
    -> 'a elt_fun
```

`FromCoordsFun (x0, x1, x2, x3)` builds `x0 + x1*i + x2*j + x3*k` over `K(t)`.

### <a name="val-addfun"></a>`AddFun`

```sml
val AddFun : 'a quat_fun * 'a elt_fun * 'a elt_fun -> 'a elt_fun
```

`AddFun (alg, x, y)` computes `x + y` in `alg`.

### <a name="val-mulfun"></a>`MulFun`

```sml
val MulFun : 'a quat_fun * 'a elt_fun * 'a elt_fun -> 'a elt_fun
```

`MulFun (alg, x, y)` computes `x * y` in `alg`.

### <a name="val-tracefun"></a>`TraceFun`

```sml
val TraceFun : 'a quat_fun * 'a elt_fun -> 'a RatFunField.uni_elt
```

`TraceFun (alg, x)` returns the reduced trace in `K(t)`.

### <a name="val-normfun"></a>`NormFun`

```sml
val NormFun : 'a quat_fun * 'a elt_fun -> 'a RatFunField.uni_elt
```

`NormFun (alg, x)` returns the reduced norm in `K(t)`.

### <a name="val-conjugatefun"></a>`ConjugateFun`

```sml
val ConjugateFun : 'a quat_fun * 'a elt_fun -> 'a elt_fun
```

`ConjugateFun (alg, x)` applies the main involution in `alg`.

### <a name="val-hilbertsymbolfun"></a>`HilbertSymbolFun`

```sml
val HilbertSymbolFun : 'a quat_fun * 'a fun_place -> int
```

`HilbertSymbolFun (alg, pl)` computes the local norm residue symbol over `F_q(t)`.

### <a name="val-ramifiedplacesfun"></a>`RamifiedPlacesFun`

```sml
val RamifiedPlacesFun : 'a quat_fun -> 'a fun_place list
```

`RamifiedPlacesFun alg` returns all ramified places of `alg` over `F_q(t)`.

### <a name="val-discriminantfun"></a>`DiscriminantFun`

```sml
val DiscriminantFun : 'a quat_fun -> 'a PolyCtx.poly
```

`DiscriminantFun alg` returns the finite discriminant polynomial in `F_q[t]`.

### <a name="val-issplitfun"></a>`IsSplitFun`

```sml
val IsSplitFun : 'a quat_fun -> bool
```

`IsSplitFun alg` tests whether `alg ~= M_2(F_q(t))`.

### <a name="val-ismatrixringfun"></a>`IsMatrixRingFun`

```sml
val IsMatrixRingFun : 'a quat_fun -> bool * 'a matrix_iso_fun option
```

`IsMatrixRingFun alg` returns `(true, SOME iso)` if split, else `(false, NONE)`.

### <a name="val-normspacefun"></a>`NormSpaceFun`

```sml
val NormSpaceFun : 'a quat_fun -> 'a RatFunField.uni_elt MatCtx.mat
```

`NormSpaceFun alg` returns the `4x4` reduced-norm matrix over `K(t)`.

### <a name="val-conicfun"></a>`ConicFun`

```sml
val ConicFun : 'a quat_fun -> 'a RatFunField.uni_elt MatCtx.mat
```

`ConicFun alg` returns the `3x3` pure-quaternion conic matrix over `K(t)`.

### <a name="val-maximalorderfun"></a>`MaximalOrderFun`

```sml
val MaximalOrderFun : 'a quat_fun -> 'a order_fun
```

`MaximalOrderFun alg` computes a maximal `F_q[t]`\-order in `alg`.

### <a name="val-eichlerorderfun"></a>`EichlerOrderFun`

```sml
val EichlerOrderFun : 'a order_fun * 'a PolyCtx.poly -> 'a order_fun
```

`EichlerOrderFun (omax, levelPoly)` computes an Eichler suborder over `F_q[t]`.

### <a name="val-pmaximalorderfun"></a>`PMaximalOrderFun`

```sml
val PMaximalOrderFun : 'a order_fun * 'a PolyCtx.poly -> 'a order_fun
```

`PMaximalOrderFun (ord, p)` enlarges `ord` to a `p`\-maximal order over `F_q[t]`.

### <a name="val-orderbasisfun"></a>`OrderBasisFun`

```sml
val OrderBasisFun : 'a order_fun -> 'a elt_fun vector
```

`OrderBasisFun ord` returns the canonical `K[t]`\-basis of `ord`.

### <a name="val-orderdiscriminantfun"></a>`OrderDiscriminantFun`

```sml
val OrderDiscriminantFun : 'a order_fun -> 'a PolyCtx.poly
```

`OrderDiscriminantFun ord` returns the monic reduced discriminant polynomial of `ord`.

### <a name="val-levelfun"></a>`LevelFun`

```sml
val LevelFun : 'a order_fun -> 'a PolyCtx.poly
```

`LevelFun ord` returns the Eichler level polynomial of `ord`.

### <a name="val-ismaximalfun"></a>`IsMaximalFun`

```sml
val IsMaximalFun : 'a order_fun -> bool
```

`IsMaximalFun ord` tests whether `ord` is maximal over `F_q[t]`.

### <a name="val-iseichlerfun"></a>`IsEichlerFun`

```sml
val IsEichlerFun : 'a order_fun -> bool
```

`IsEichlerFun ord` tests whether `ord` is Eichler over `F_q[t]`.

### <a name="val-leftidealfun"></a>`LeftIdealFun`

```sml
val LeftIdealFun : 'a order_fun * 'a elt_fun list -> 'a ideal_fun
```

`LeftIdealFun (ord, gens)` builds the left `ord`\-ideal generated by `gens`.

### <a name="val-idealnormfun"></a>`IdealNormFun`

```sml
val IdealNormFun : 'a ideal_fun -> 'a RatFunField.uni_elt
```

`IdealNormFun idl` returns the canonical monic reduced norm of `idl`.

### <a name="val-leftorderfun"></a>`LeftOrderFun`

```sml
val LeftOrderFun : 'a ideal_fun -> 'a order_fun
```

`LeftOrderFun idl` returns the left order of `idl`.

### <a name="val-rightorderfun"></a>`RightOrderFun`

```sml
val RightOrderFun : 'a ideal_fun -> 'a order_fun
```

`RightOrderFun idl` returns the right order of `idl`.

## Central simple algebra bridge (\`CsAlg\`)

### <a name="val-csalgquaternion"></a>`CsAlgQuaternion`

```sml
val CsAlgQuaternion : {center : Nf.t, a : Nf.elt, b : Nf.elt, maxOrder : bool} -> csa
```

`CsAlgQuaternion spec` constructs a quaternion [`CsAlg.t`](../../../math/csa/sig/CS_ALG.md#type-t) from `{center, a, b, maxOrder}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-csalgquaternion.center"></a>`center` | `Nf.t` |  |
| <a name="fld-csalgquaternion.a"></a>`a` | `Nf.elt` |  |
| <a name="fld-csalgquaternion.b"></a>`b` | `Nf.elt` |  |
| <a name="fld-csalgquaternion.maxorder"></a>`maxOrder` | `bool` |  |

### <a name="val-csalgfromhasse"></a>`CsAlgFromHasse`

```sml
val CsAlgFromHasse : {
  center : Nf.t,
  degree : int,
  finiteHasse : (Nf.prime_ideal * int) list,
  realHasse : int vector,
  maxOrder : bool
} -> csa
```

`CsAlgFromHasse spec` constructs a central simple algebra from prescribed Hasse invariants.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-csalgfromhasse.center"></a>`center` | `Nf.t` |  |
| <a name="fld-csalgfromhasse.degree"></a>`degree` | `int` |  |
| <a name="fld-csalgfromhasse.finitehasse"></a>`finiteHasse` | `(Nf.prime_ideal * int) list` |  |
| <a name="fld-csalgfromhasse.realhasse"></a>`realHasse` | `int vector` |  |
| <a name="fld-csalgfromhasse.maxorder"></a>`maxOrder` | `bool` |  |

### <a name="val-csalgdegree"></a>`CsAlgDegree`

```sml
val CsAlgDegree : csa -> int
```

`CsAlgDegree a` returns the degree `d` of `a`.

### <a name="val-csalgdiscriminant"></a>`CsAlgDiscriminant`

```sml
val CsAlgDiscriminant : csa -> IntInf.int
```

`CsAlgDiscriminant a` returns the maximal-order discriminant of `a`.

### <a name="val-csalghasseinvariant"></a>`CsAlgHasseInvariant`

```sml
val CsAlgHasseInvariant : csa * csa_place -> Rational.t
```

`CsAlgHasseInvariant (a, pl)` computes the local Hasse invariant at place `pl`.

### <a name="val-csalgschurindex"></a>`CsAlgSchurIndex`

```sml
val CsAlgSchurIndex : csa * csa_place option -> int
```

`CsAlgSchurIndex (a, plOpt)` computes the global or local Schur index of `a`.

### <a name="val-csalgissplit"></a>`CsAlgIsSplit`

```sml
val CsAlgIsSplit : csa -> bool
```

`CsAlgIsSplit a` tests whether `a` is globally split.

### <a name="val-csalgramifiedplaces"></a>`CsAlgRamifiedPlaces`

```sml
val CsAlgRamifiedPlaces : csa -> csa_place list
```

`CsAlgRamifiedPlaces a` lists all places where `a` ramifies.

### <a name="val-csalgeichlerbasis"></a>`CsAlgEichlerBasis`

```sml
val CsAlgEichlerBasis : csa * Ideal.t -> csa_lat
```

`CsAlgEichlerBasis (a, levelIdeal)` computes an Eichler order lattice inside `a`.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_quat\_conic\_sig.sml; do not edit.</sub>
