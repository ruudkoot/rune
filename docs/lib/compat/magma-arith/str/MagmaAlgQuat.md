# structure MagmaAlgQuat

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaAlgQuat**

|  |  |
| --- | --- |
| Signature | [`MAGMA_ALG_QUAT`](../sig/MAGMA_ALG_QUAT.md) |
| Status | required |
| Members | 177 |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_quat\_conic.sml](../../../../../lib/compat/magma/arith/magma_quat_conic.sml) |

## Synopsis

```sml
structure MagmaAlgQuat :> MAGMA_ALG_QUAT where type quat_q = QuatAlg.quat_q and type elt_q = QuatAlg.elt_q and type order_q = QuatAlg.order_q and type ideal_q = QuatAlg.ideal_q and type quat_nf = QuatAlg.quat_nf and type elt_nf = QuatAlg.elt_nf and type order_nf = QuatAlg.order_nf and type ideal_nf = QuatAlg.ideal_nf and type 'a quat_fun = 'a QuatAlg.quat_fun and type 'a elt_fun = 'a QuatAlg.elt_fun and type 'a order_fun = 'a QuatAlg.order_fun and type 'a ideal_fun = 'a QuatAlg.ideal_fun and type csa = CsAlg.t and type csa_elt = CsAlg.elt and type csa_lat = CsAlg.lattice
```

Magma V2.30 typed compatibility facades for Quaternion Algebras (`H95`) and
Rational Curves and Conics (`H130`).

## Members

What each means is on [`MAGMA_ALG_QUAT`](../sig/MAGMA_ALG_QUAT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`csa`](../sig/MAGMA_ALG_QUAT.md#type-csa) | `CsAlg.t` |
| type | [`csa_elt`](../sig/MAGMA_ALG_QUAT.md#type-csa_elt) | `CsAlg.elt` |
| type | [`csa_lat`](../sig/MAGMA_ALG_QUAT.md#type-csa_lat) | `CsAlg.lattice` |
| type | [`csa_place`](../sig/MAGMA_ALG_QUAT.md#type-csa_place) | `CsAlg.place` |
| type | [`elt_fun`](../sig/MAGMA_ALG_QUAT.md#type-elt_fun) | `'a QuatAlg.elt_fun` |
| type | [`elt_nf`](../sig/MAGMA_ALG_QUAT.md#type-elt_nf) | `QuatAlg.elt_nf` |
| type | [`elt_q`](../sig/MAGMA_ALG_QUAT.md#type-elt_q) | `QuatAlg.elt_q` |
| type | [`fun_place`](../sig/MAGMA_ALG_QUAT.md#type-fun_place) | `'a QuatAlg.fun_place` |
| type | [`ideal_fun`](../sig/MAGMA_ALG_QUAT.md#type-ideal_fun) | `'a QuatAlg.ideal_fun` |
| type | [`ideal_nf`](../sig/MAGMA_ALG_QUAT.md#type-ideal_nf) | `QuatAlg.ideal_nf` |
| type | [`ideal_q`](../sig/MAGMA_ALG_QUAT.md#type-ideal_q) | `QuatAlg.ideal_q` |
| type | [`matrix_iso_fun`](../sig/MAGMA_ALG_QUAT.md#type-matrix_iso_fun) | `{fromMatrix : 'a RatFunField.uni_elt vector vector -> 'a QuatAlg.elt_fun, toMatrix : 'a QuatAlg.elt_fun -> 'a RatFunField.uni_elt vector vector}` |
| type | [`matrix_iso_nf`](../sig/MAGMA_ALG_QUAT.md#type-matrix_iso_nf) | `{fromMatrix : Nf.elt vector vector -> QuatAlg.elt_nf, toMatrix : QuatAlg.elt_nf -> Nf.elt vector vector}` |
| type | [`matrix_iso_q`](../sig/MAGMA_ALG_QUAT.md#type-matrix_iso_q) | `{fromMatrix : RatMat.t -> QuatAlg.elt_q, toMatrix : QuatAlg.elt_q -> RatMat.t}` |
| type | [`nf_place`](../sig/MAGMA_ALG_QUAT.md#type-nf_place) | `QuatAlg.nf_place` |
| type | [`order_fun`](../sig/MAGMA_ALG_QUAT.md#type-order_fun) | `'a QuatAlg.order_fun` |
| type | [`order_nf`](../sig/MAGMA_ALG_QUAT.md#type-order_nf) | `QuatAlg.order_nf` |
| type | [`order_q`](../sig/MAGMA_ALG_QUAT.md#type-order_q) | `QuatAlg.order_q` |
| type | [`q_place`](../sig/MAGMA_ALG_QUAT.md#type-q_place) | `QuatAlg.q_place` |
| type | [`quat_fun`](../sig/MAGMA_ALG_QUAT.md#type-quat_fun) | `'a QuatAlg.quat_fun` |
| type | [`quat_nf`](../sig/MAGMA_ALG_QUAT.md#type-quat_nf) | `QuatAlg.quat_nf` |
| type | [`quat_q`](../sig/MAGMA_ALG_QUAT.md#type-quat_q) | `QuatAlg.quat_q` |
| val | [`Add`](../sig/MAGMA_ALG_QUAT.md#val-add) | `QuatAlg.quat_q * QuatAlg.elt_q * QuatAlg.elt_q -> QuatAlg.elt_q` |
| val | [`AddFun`](../sig/MAGMA_ALG_QUAT.md#val-addfun) | `'a QuatAlg.quat_fun * 'a QuatAlg.elt_fun * 'a QuatAlg.elt_fun -> 'a QuatAlg.elt_fun` |
| val | [`AddNf`](../sig/MAGMA_ALG_QUAT.md#val-addnf) | `QuatAlg.quat_nf * QuatAlg.elt_nf * QuatAlg.elt_nf -> QuatAlg.elt_nf` |
| val | [`ArtinSchreierQuaternionFun`](../sig/MAGMA_ALG_QUAT.md#val-artinschreierquaternionfun) | `'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a QuatAlg.quat_fun` |
| val | [`ArtinSchreierQuaternionFunFF`](../sig/MAGMA_ALG_QUAT.md#val-artinschreierquaternionfunff) | `'a RatFunField.uni_field * {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a QuatAlg.quat_fun` |
| val | [`BaseFieldFun`](../sig/MAGMA_ALG_QUAT.md#val-basefieldfun) | `'a QuatAlg.quat_fun -> 'a RatFunField.uni_field` |
| val | [`Basis`](../sig/MAGMA_ALG_QUAT.md#val-basis) | `QuatAlg.order_q -> QuatAlg.elt_q vector` |
| val | [`CenterNf`](../sig/MAGMA_ALG_QUAT.md#val-centernf) | `QuatAlg.quat_nf -> Nf.t` |
| val | [`CharacteristicPolynomial`](../sig/MAGMA_ALG_QUAT.md#val-characteristicpolynomial) | `QuatAlg.quat_q * QuatAlg.elt_q -> RatPoly.t` |
| val | [`ClassNumber`](../sig/MAGMA_ALG_QUAT.md#val-classnumber) | `QuatAlg.order_q -> int` |
| val | [`ClassNumberNf`](../sig/MAGMA_ALG_QUAT.md#val-classnumbernf) | `Bnf.t * QuatAlg.order_nf -> int` |
| val | [`ColonIdealLeft`](../sig/MAGMA_ALG_QUAT.md#val-colonidealleft) | `QuatAlg.ideal_q * QuatAlg.ideal_q -> QuatAlg.ideal_q` |
| val | [`ColonIdealRight`](../sig/MAGMA_ALG_QUAT.md#val-colonidealright) | `QuatAlg.ideal_q * QuatAlg.ideal_q -> QuatAlg.ideal_q` |
| val | [`Conic`](../sig/MAGMA_ALG_QUAT.md#val-conic) | `QuatAlg.quat_q -> RatMat.t` |
| val | [`ConicFun`](../sig/MAGMA_ALG_QUAT.md#val-conicfun) | `'a QuatAlg.quat_fun -> 'a RatFunField.uni_elt vector vector` |
| val | [`ConicNf`](../sig/MAGMA_ALG_QUAT.md#val-conicnf) | `QuatAlg.quat_nf -> Nf.elt vector vector` |
| val | [`Conjugate`](../sig/MAGMA_ALG_QUAT.md#val-conjugate) | `QuatAlg.quat_q * QuatAlg.elt_q -> QuatAlg.elt_q` |
| val | [`ConjugateFun`](../sig/MAGMA_ALG_QUAT.md#val-conjugatefun) | `'a QuatAlg.quat_fun * 'a QuatAlg.elt_fun -> 'a QuatAlg.elt_fun` |
| val | [`ConjugateIdeal`](../sig/MAGMA_ALG_QUAT.md#val-conjugateideal) | `QuatAlg.ideal_q -> QuatAlg.ideal_q` |
| val | [`ConjugateNf`](../sig/MAGMA_ALG_QUAT.md#val-conjugatenf) | `QuatAlg.quat_nf * QuatAlg.elt_nf -> QuatAlg.elt_nf` |
| val | [`ConnectingIdeal`](../sig/MAGMA_ALG_QUAT.md#val-connectingideal) | `QuatAlg.order_q * QuatAlg.order_q -> QuatAlg.ideal_q` |
| val | [`ConnectingIdealNf`](../sig/MAGMA_ALG_QUAT.md#val-connectingidealnf) | `QuatAlg.order_nf * QuatAlg.order_nf -> QuatAlg.ideal_nf` |
| val | [`Coordinates`](../sig/MAGMA_ALG_QUAT.md#val-coordinates) | `QuatAlg.elt_q -> Rational.t * Rational.t * Rational.t * Rational.t` |
| val | [`CoordinatesNf`](../sig/MAGMA_ALG_QUAT.md#val-coordinatesnf) | `QuatAlg.elt_nf -> Nf.elt * Nf.elt * Nf.elt * Nf.elt` |
| val | [`CsAlgDegree`](../sig/MAGMA_ALG_QUAT.md#val-csalgdegree) | `CsAlg.t -> int` |
| val | [`CsAlgDiscriminant`](../sig/MAGMA_ALG_QUAT.md#val-csalgdiscriminant) | `CsAlg.t -> IntInf.int` |
| val | [`CsAlgEichlerBasis`](../sig/MAGMA_ALG_QUAT.md#val-csalgeichlerbasis) | `CsAlg.t * Ideal.t -> CsAlg.lattice` |
| val | [`CsAlgFromHasse`](../sig/MAGMA_ALG_QUAT.md#val-csalgfromhasse) | `{center : Nf.t, degree : int, finiteHasse : ({antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} * int) list, maxOrder : bool, realHasse : int vector} -> CsAlg.t` |
| val | [`CsAlgHasseInvariant`](../sig/MAGMA_ALG_QUAT.md#val-csalghasseinvariant) | `CsAlg.t * CsAlg.place -> Rational.t` |
| val | [`CsAlgIsSplit`](../sig/MAGMA_ALG_QUAT.md#val-csalgissplit) | `CsAlg.t -> bool` |
| val | [`CsAlgQuaternion`](../sig/MAGMA_ALG_QUAT.md#val-csalgquaternion) | `{a : Nf.elt, b : Nf.elt, center : Nf.t, maxOrder : bool} -> CsAlg.t` |
| val | [`CsAlgRamifiedPlaces`](../sig/MAGMA_ALG_QUAT.md#val-csalgramifiedplaces) | `CsAlg.t -> CsAlg.place list` |
| val | [`CsAlgSchurIndex`](../sig/MAGMA_ALG_QUAT.md#val-csalgschurindex) | `CsAlg.t * CsAlg.place option -> int` |
| val | [`Discriminant`](../sig/MAGMA_ALG_QUAT.md#val-discriminant) | `QuatAlg.quat_q -> IntInf.int` |
| val | [`DiscriminantFun`](../sig/MAGMA_ALG_QUAT.md#val-discriminantfun) | `'a QuatAlg.quat_fun -> 'a vector` |
| val | [`DiscriminantNf`](../sig/MAGMA_ALG_QUAT.md#val-discriminantnf) | `QuatAlg.quat_nf -> Ideal.t` |
| val | [`EichlerOrder`](../sig/MAGMA_ALG_QUAT.md#val-eichlerorder) | `QuatAlg.order_q * IntInf.int -> QuatAlg.order_q` |
| val | [`EichlerOrderFun`](../sig/MAGMA_ALG_QUAT.md#val-eichlerorderfun) | `'a QuatAlg.order_fun * 'a vector -> 'a QuatAlg.order_fun` |
| val | [`EichlerOrderNf`](../sig/MAGMA_ALG_QUAT.md#val-eichlerordernf) | `QuatAlg.order_nf * Ideal.t -> QuatAlg.order_nf` |
| val | [`FromBase`](../sig/MAGMA_ALG_QUAT.md#val-frombase) | `QuatAlg.quat_q * Rational.t -> QuatAlg.elt_q` |
| val | [`FromCoords`](../sig/MAGMA_ALG_QUAT.md#val-fromcoords) | `Rational.t * Rational.t * Rational.t * Rational.t -> QuatAlg.elt_q` |
| val | [`FromCoordsFun`](../sig/MAGMA_ALG_QUAT.md#val-fromcoordsfun) | `'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a QuatAlg.elt_fun` |
| val | [`FromCoordsNf`](../sig/MAGMA_ALG_QUAT.md#val-fromcoordsnf) | `Nf.elt * Nf.elt * Nf.elt * Nf.elt -> QuatAlg.elt_nf` |
| val | [`GramMatrix`](../sig/MAGMA_ALG_QUAT.md#val-grammatrix) | `QuatAlg.ideal_q -> IntMat.t` |
| val | [`HilbertSymbol`](../sig/MAGMA_ALG_QUAT.md#val-hilbertsymbol) | `Rational.t * Rational.t * QuatAlg.q_place -> int` |
| val | [`HilbertSymbolFun`](../sig/MAGMA_ALG_QUAT.md#val-hilbertsymbolfun) | `'a QuatAlg.quat_fun * 'a QuatAlg.fun_place -> int` |
| val | [`HilbertSymbolNf`](../sig/MAGMA_ALG_QUAT.md#val-hilbertsymbolnf) | `Nf.t * Nf.elt * Nf.elt * QuatAlg.nf_place -> int` |
| val | [`IGen`](../sig/MAGMA_ALG_QUAT.md#val-igen) | `QuatAlg.quat_q -> QuatAlg.elt_q` |
| val | [`IdealAdd`](../sig/MAGMA_ALG_QUAT.md#val-idealadd) | `QuatAlg.ideal_q * QuatAlg.ideal_q -> QuatAlg.ideal_q` |
| val | [`IdealAlgebra`](../sig/MAGMA_ALG_QUAT.md#val-idealalgebra) | `QuatAlg.ideal_q -> QuatAlg.quat_q` |
| val | [`IdealBasis`](../sig/MAGMA_ALG_QUAT.md#val-idealbasis) | `QuatAlg.ideal_q -> QuatAlg.elt_q vector` |
| val | [`IdealContains`](../sig/MAGMA_ALG_QUAT.md#val-idealcontains) | `QuatAlg.ideal_q * QuatAlg.elt_q -> bool` |
| val | [`IdealEqual`](../sig/MAGMA_ALG_QUAT.md#val-idealequal) | `QuatAlg.ideal_q * QuatAlg.ideal_q -> bool` |
| val | [`IdealFromBasis`](../sig/MAGMA_ALG_QUAT.md#val-idealfrombasis) | `QuatAlg.quat_q * QuatAlg.elt_q vector -> QuatAlg.ideal_q` |
| val | [`IdealFromOrder`](../sig/MAGMA_ALG_QUAT.md#val-idealfromorder) | `QuatAlg.order_q -> QuatAlg.ideal_q` |
| val | [`IdealIntersect`](../sig/MAGMA_ALG_QUAT.md#val-idealintersect) | `QuatAlg.ideal_q * QuatAlg.ideal_q -> QuatAlg.ideal_q` |
| val | [`IdealMul`](../sig/MAGMA_ALG_QUAT.md#val-idealmul) | `QuatAlg.ideal_q * QuatAlg.ideal_q -> QuatAlg.ideal_q` |
| val | [`IdealNorm`](../sig/MAGMA_ALG_QUAT.md#val-idealnorm) | `QuatAlg.ideal_q -> Rational.t` |
| val | [`IdealNormFun`](../sig/MAGMA_ALG_QUAT.md#val-idealnormfun) | `'a QuatAlg.ideal_fun -> 'a RatFunField.uni_elt` |
| val | [`IdealNormNf`](../sig/MAGMA_ALG_QUAT.md#val-idealnormnf) | `QuatAlg.ideal_nf -> Ideal.t` |
| val | [`IdealSubset`](../sig/MAGMA_ALG_QUAT.md#val-idealsubset) | `QuatAlg.ideal_q * QuatAlg.ideal_q -> bool` |
| val | [`Inverse`](../sig/MAGMA_ALG_QUAT.md#val-inverse) | `QuatAlg.quat_q * QuatAlg.elt_q -> QuatAlg.elt_q option` |
| val | [`IsArtinSchreierFun`](../sig/MAGMA_ALG_QUAT.md#val-isartinschreierfun) | `'a QuatAlg.quat_fun -> bool` |
| val | [`IsDefinite`](../sig/MAGMA_ALG_QUAT.md#val-isdefinite) | `QuatAlg.quat_q -> bool` |
| val | [`IsDefiniteNf`](../sig/MAGMA_ALG_QUAT.md#val-isdefinitenf) | `QuatAlg.quat_nf -> bool` |
| val | [`IsEichler`](../sig/MAGMA_ALG_QUAT.md#val-iseichler) | `QuatAlg.order_q -> bool` |
| val | [`IsEichlerFun`](../sig/MAGMA_ALG_QUAT.md#val-iseichlerfun) | `'a QuatAlg.order_fun -> bool` |
| val | [`IsEichlerNf`](../sig/MAGMA_ALG_QUAT.md#val-iseichlernf) | `QuatAlg.order_nf -> bool` |
| val | [`IsIsomorphic`](../sig/MAGMA_ALG_QUAT.md#val-isisomorphic) | `QuatAlg.ideal_q * QuatAlg.ideal_q -> bool * QuatAlg.elt_q option` |
| val | [`IsIsomorphicNf`](../sig/MAGMA_ALG_QUAT.md#val-isisomorphicnf) | `Bnf.t * QuatAlg.ideal_nf * QuatAlg.ideal_nf -> bool * QuatAlg.elt_nf option` |
| val | [`IsMatrixRing`](../sig/MAGMA_ALG_QUAT.md#val-ismatrixring) | `QuatAlg.quat_q -> bool * matrix_iso_q option` |
| val | [`IsMatrixRingFun`](../sig/MAGMA_ALG_QUAT.md#val-ismatrixringfun) | `'a QuatAlg.quat_fun -> bool * 'a matrix_iso_fun option` |
| val | [`IsMatrixRingNf`](../sig/MAGMA_ALG_QUAT.md#val-ismatrixringnf) | `QuatAlg.quat_nf -> bool * matrix_iso_nf option` |
| val | [`IsMaximal`](../sig/MAGMA_ALG_QUAT.md#val-ismaximal) | `QuatAlg.order_q -> bool` |
| val | [`IsMaximalFun`](../sig/MAGMA_ALG_QUAT.md#val-ismaximalfun) | `'a QuatAlg.order_fun -> bool` |
| val | [`IsMaximalNf`](../sig/MAGMA_ALG_QUAT.md#val-ismaximalnf) | `QuatAlg.order_nf -> bool` |
| val | [`IsSplit`](../sig/MAGMA_ALG_QUAT.md#val-issplit) | `QuatAlg.quat_q -> bool` |
| val | [`IsSplitFun`](../sig/MAGMA_ALG_QUAT.md#val-issplitfun) | `'a QuatAlg.quat_fun -> bool` |
| val | [`IsSplitNf`](../sig/MAGMA_ALG_QUAT.md#val-issplitnf) | `QuatAlg.quat_nf -> bool` |
| val | [`JGen`](../sig/MAGMA_ALG_QUAT.md#val-jgen) | `QuatAlg.quat_q -> QuatAlg.elt_q` |
| val | [`KGen`](../sig/MAGMA_ALG_QUAT.md#val-kgen) | `QuatAlg.quat_q -> QuatAlg.elt_q` |
| val | [`LeftIdeal`](../sig/MAGMA_ALG_QUAT.md#val-leftideal) | `QuatAlg.order_q * QuatAlg.elt_q list -> QuatAlg.ideal_q` |
| val | [`LeftIdealClasses`](../sig/MAGMA_ALG_QUAT.md#val-leftidealclasses) | `QuatAlg.order_q -> QuatAlg.ideal_q list` |
| val | [`LeftIdealClassesNf`](../sig/MAGMA_ALG_QUAT.md#val-leftidealclassesnf) | `Bnf.t * QuatAlg.order_nf -> QuatAlg.ideal_nf list` |
| val | [`LeftIdealFun`](../sig/MAGMA_ALG_QUAT.md#val-leftidealfun) | `'a QuatAlg.order_fun * 'a QuatAlg.elt_fun list -> 'a QuatAlg.ideal_fun` |
| val | [`LeftIdealNf`](../sig/MAGMA_ALG_QUAT.md#val-leftidealnf) | `QuatAlg.order_nf * QuatAlg.elt_nf list -> QuatAlg.ideal_nf` |
| val | [`LeftOrder`](../sig/MAGMA_ALG_QUAT.md#val-leftorder) | `QuatAlg.ideal_q -> QuatAlg.order_q` |
| val | [`LeftOrderFun`](../sig/MAGMA_ALG_QUAT.md#val-leftorderfun) | `'a QuatAlg.ideal_fun -> 'a QuatAlg.order_fun` |
| val | [`LeftOrderNf`](../sig/MAGMA_ALG_QUAT.md#val-leftordernf) | `QuatAlg.ideal_nf -> QuatAlg.order_nf` |
| val | [`Level`](../sig/MAGMA_ALG_QUAT.md#val-level) | `QuatAlg.order_q -> IntInf.int` |
| val | [`LevelFun`](../sig/MAGMA_ALG_QUAT.md#val-levelfun) | `'a QuatAlg.order_fun -> 'a vector` |
| val | [`LevelNf`](../sig/MAGMA_ALG_QUAT.md#val-levelnf) | `QuatAlg.order_nf -> Ideal.t` |
| val | [`Mass`](../sig/MAGMA_ALG_QUAT.md#val-mass) | `QuatAlg.order_q -> Rational.t` |
| val | [`MassNf`](../sig/MAGMA_ALG_QUAT.md#val-massnf) | `Bnf.t * QuatAlg.order_nf -> Rational.t` |
| val | [`MaximalOrder`](../sig/MAGMA_ALG_QUAT.md#val-maximalorder) | `QuatAlg.quat_q -> QuatAlg.order_q` |
| val | [`MaximalOrderFun`](../sig/MAGMA_ALG_QUAT.md#val-maximalorderfun) | `'a QuatAlg.quat_fun -> 'a QuatAlg.order_fun` |
| val | [`MaximalOrderNf`](../sig/MAGMA_ALG_QUAT.md#val-maximalordernf) | `QuatAlg.quat_nf -> QuatAlg.order_nf` |
| val | [`Mul`](../sig/MAGMA_ALG_QUAT.md#val-mul) | `QuatAlg.quat_q * QuatAlg.elt_q * QuatAlg.elt_q -> QuatAlg.elt_q` |
| val | [`MulFun`](../sig/MAGMA_ALG_QUAT.md#val-mulfun) | `'a QuatAlg.quat_fun * 'a QuatAlg.elt_fun * 'a QuatAlg.elt_fun -> 'a QuatAlg.elt_fun` |
| val | [`MulNf`](../sig/MAGMA_ALG_QUAT.md#val-mulnf) | `QuatAlg.quat_nf * QuatAlg.elt_nf * QuatAlg.elt_nf -> QuatAlg.elt_nf` |
| val | [`Neg`](../sig/MAGMA_ALG_QUAT.md#val-neg) | `QuatAlg.quat_q * QuatAlg.elt_q -> QuatAlg.elt_q` |
| val | [`Norm`](../sig/MAGMA_ALG_QUAT.md#val-norm) | `QuatAlg.quat_q * QuatAlg.elt_q -> Rational.t` |
| val | [`NormFun`](../sig/MAGMA_ALG_QUAT.md#val-normfun) | `'a QuatAlg.quat_fun * 'a QuatAlg.elt_fun -> 'a RatFunField.uni_elt` |
| val | [`NormNf`](../sig/MAGMA_ALG_QUAT.md#val-normnf) | `QuatAlg.quat_nf * QuatAlg.elt_nf -> Nf.elt` |
| val | [`NormSpace`](../sig/MAGMA_ALG_QUAT.md#val-normspace) | `QuatAlg.quat_q -> RatMat.t` |
| val | [`NormSpaceFun`](../sig/MAGMA_ALG_QUAT.md#val-normspacefun) | `'a QuatAlg.quat_fun -> 'a RatFunField.uni_elt vector vector` |
| val | [`NormSpaceNf`](../sig/MAGMA_ALG_QUAT.md#val-normspacenf) | `QuatAlg.quat_nf -> Nf.elt vector vector` |
| val | [`One`](../sig/MAGMA_ALG_QUAT.md#val-one) | `QuatAlg.quat_q -> QuatAlg.elt_q` |
| val | [`OrderAlgebra`](../sig/MAGMA_ALG_QUAT.md#val-orderalgebra) | `QuatAlg.order_q -> QuatAlg.quat_q` |
| val | [`OrderBasisFun`](../sig/MAGMA_ALG_QUAT.md#val-orderbasisfun) | `'a QuatAlg.order_fun -> 'a QuatAlg.elt_fun vector` |
| val | [`OrderContains`](../sig/MAGMA_ALG_QUAT.md#val-ordercontains) | `QuatAlg.order_q * QuatAlg.elt_q -> bool` |
| val | [`OrderDiscriminant`](../sig/MAGMA_ALG_QUAT.md#val-orderdiscriminant) | `QuatAlg.order_q -> IntInf.int` |
| val | [`OrderDiscriminantFun`](../sig/MAGMA_ALG_QUAT.md#val-orderdiscriminantfun) | `'a QuatAlg.order_fun -> 'a vector` |
| val | [`OrderDiscriminantNf`](../sig/MAGMA_ALG_QUAT.md#val-orderdiscriminantnf) | `QuatAlg.order_nf -> Ideal.t` |
| val | [`OrderEqual`](../sig/MAGMA_ALG_QUAT.md#val-orderequal) | `QuatAlg.order_q * QuatAlg.order_q -> bool` |
| val | [`OrderIntersection`](../sig/MAGMA_ALG_QUAT.md#val-orderintersection) | `QuatAlg.order_q * QuatAlg.order_q -> QuatAlg.order_q` |
| val | [`PMaximalOrder`](../sig/MAGMA_ALG_QUAT.md#val-pmaximalorder) | `QuatAlg.order_q * IntInf.int -> QuatAlg.order_q` |
| val | [`PMaximalOrderFun`](../sig/MAGMA_ALG_QUAT.md#val-pmaximalorderfun) | `'a QuatAlg.order_fun * 'a vector -> 'a QuatAlg.order_fun` |
| val | [`PMaximalOrderNf`](../sig/MAGMA_ALG_QUAT.md#val-pmaximalordernf) | `QuatAlg.order_nf * {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} -> QuatAlg.order_nf` |
| val | [`PNeighbors`](../sig/MAGMA_ALG_QUAT.md#val-pneighbors) | `QuatAlg.ideal_q * IntInf.int -> QuatAlg.ideal_q list` |
| val | [`PNeighborsNf`](../sig/MAGMA_ALG_QUAT.md#val-pneighborsnf) | `QuatAlg.ideal_nf * {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} -> QuatAlg.ideal_nf list` |
| val | [`Parameters`](../sig/MAGMA_ALG_QUAT.md#val-parameters) | `QuatAlg.quat_q -> Rational.t * Rational.t` |
| val | [`ParametersFun`](../sig/MAGMA_ALG_QUAT.md#val-parametersfun) | `'a QuatAlg.quat_fun -> 'a RatFunField.uni_elt * 'a RatFunField.uni_elt` |
| val | [`ParametersNf`](../sig/MAGMA_ALG_QUAT.md#val-parametersnf) | `QuatAlg.quat_nf -> Nf.elt * Nf.elt` |
| val | [`Pow`](../sig/MAGMA_ALG_QUAT.md#val-pow) | `QuatAlg.quat_q * QuatAlg.elt_q * IntInf.int -> QuatAlg.elt_q` |
| val | [`PseudoBasisNf`](../sig/MAGMA_ALG_QUAT.md#val-pseudobasisnf) | `QuatAlg.order_nf -> {ideals : Ideal.t vector, rows : Nf.elt vector vector}` |
| val | [`QuaternionAlgebra`](../sig/MAGMA_ALG_QUAT.md#val-quaternionalgebra) | `Rational.t * Rational.t -> QuatAlg.quat_q` |
| val | [`QuaternionAlgebraFromDisc`](../sig/MAGMA_ALG_QUAT.md#val-quaternionalgebrafromdisc) | `IntInf.int list * bool -> QuatAlg.quat_q` |
| val | [`QuaternionAlgebraFromDiscNf`](../sig/MAGMA_ALG_QUAT.md#val-quaternionalgebrafromdiscnf) | `Nf.t * {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} list * int list -> QuatAlg.quat_nf` |
| val | [`QuaternionAlgebraFun`](../sig/MAGMA_ALG_QUAT.md#val-quaternionalgebrafun) | `'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a QuatAlg.quat_fun` |
| val | [`QuaternionAlgebraFunFF`](../sig/MAGMA_ALG_QUAT.md#val-quaternionalgebrafunff) | `'a RatFunField.uni_field * {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a QuatAlg.quat_fun` |
| val | [`QuaternionAlgebraNf`](../sig/MAGMA_ALG_QUAT.md#val-quaternionalgebranf) | `Nf.t * Nf.elt * Nf.elt -> QuatAlg.quat_nf` |
| val | [`QuaternionOrder`](../sig/MAGMA_ALG_QUAT.md#val-quaternionorder) | `QuatAlg.quat_q * QuatAlg.elt_q vector -> QuatAlg.order_q` |
| val | [`QuaternionOrderNf`](../sig/MAGMA_ALG_QUAT.md#val-quaternionordernf) | `QuatAlg.quat_nf * {ideals : Ideal.t vector, rows : Nf.elt vector vector} -> QuatAlg.order_nf` |
| val | [`RamifiedPlaces`](../sig/MAGMA_ALG_QUAT.md#val-ramifiedplaces) | `QuatAlg.quat_q -> QuatAlg.q_place list` |
| val | [`RamifiedPlacesFun`](../sig/MAGMA_ALG_QUAT.md#val-ramifiedplacesfun) | `'a QuatAlg.quat_fun -> 'a QuatAlg.fun_place list` |
| val | [`RamifiedPlacesNf`](../sig/MAGMA_ALG_QUAT.md#val-ramifiedplacesnf) | `QuatAlg.quat_nf -> QuatAlg.nf_place list` |
| val | [`RepresentationNumbers`](../sig/MAGMA_ALG_QUAT.md#val-representationnumbers) | `QuatAlg.ideal_q * int -> IntInf.int vector` |
| val | [`RightOrder`](../sig/MAGMA_ALG_QUAT.md#val-rightorder) | `QuatAlg.ideal_q -> QuatAlg.order_q` |
| val | [`RightOrderFun`](../sig/MAGMA_ALG_QUAT.md#val-rightorderfun) | `'a QuatAlg.ideal_fun -> 'a QuatAlg.order_fun` |
| val | [`RightOrderNf`](../sig/MAGMA_ALG_QUAT.md#val-rightordernf) | `QuatAlg.ideal_nf -> QuatAlg.order_nf` |
| val | [`Scale`](../sig/MAGMA_ALG_QUAT.md#val-scale) | `QuatAlg.quat_q * Rational.t * QuatAlg.elt_q -> QuatAlg.elt_q` |
| val | [`Square`](../sig/MAGMA_ALG_QUAT.md#val-square) | `QuatAlg.quat_q * QuatAlg.elt_q -> QuatAlg.elt_q` |
| val | [`Sub`](../sig/MAGMA_ALG_QUAT.md#val-sub) | `QuatAlg.quat_q * QuatAlg.elt_q * QuatAlg.elt_q -> QuatAlg.elt_q` |
| val | [`ThetaSeries`](../sig/MAGMA_ALG_QUAT.md#val-thetaseries) | `QuatAlg.ideal_q * int -> IntInf.int vector` |
| val | [`ToCsAlg`](../sig/MAGMA_ALG_QUAT.md#val-tocsalg) | `QuatAlg.quat_q -> CsAlg.t` |
| val | [`ToCsAlgNf`](../sig/MAGMA_ALG_QUAT.md#val-tocsalgnf) | `QuatAlg.quat_nf -> CsAlg.t` |
| val | [`Trace`](../sig/MAGMA_ALG_QUAT.md#val-trace) | `QuatAlg.quat_q * QuatAlg.elt_q -> Rational.t` |
| val | [`TraceFun`](../sig/MAGMA_ALG_QUAT.md#val-tracefun) | `'a QuatAlg.quat_fun * 'a QuatAlg.elt_fun -> 'a RatFunField.uni_elt` |
| val | [`TraceNf`](../sig/MAGMA_ALG_QUAT.md#val-tracenf) | `QuatAlg.quat_nf * QuatAlg.elt_nf -> Nf.elt` |
| val | [`UnitGroupOrder`](../sig/MAGMA_ALG_QUAT.md#val-unitgrouporder) | `QuatAlg.order_q -> int` |
| val | [`UnitIndexNf`](../sig/MAGMA_ALG_QUAT.md#val-unitindexnf) | `Bnf.t * QuatAlg.order_nf -> int` |
| val | [`Units`](../sig/MAGMA_ALG_QUAT.md#val-units) | `QuatAlg.order_q -> QuatAlg.elt_q list` |
| val | [`UnitsNormOneNf`](../sig/MAGMA_ALG_QUAT.md#val-unitsnormonenf) | `QuatAlg.order_nf -> QuatAlg.elt_nf list` |
| val | [`Zero`](../sig/MAGMA_ALG_QUAT.md#val-zero) | `QuatAlg.quat_q -> QuatAlg.elt_q` |

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_quat\_conic.sml; do not edit.</sub>
