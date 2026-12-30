# structure QuatAlg

[Central Simple Algebras](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **QuatAlg**

|  |  |
| --- | --- |
| Signature | [`QUAT_ALG`](../sig/QUAT_ALG.md) |
| Status | required |
| Members | 222 |
| Tests | not listed |
| Source | [lib/math/csa/quat\_alg.sml](../../../../../lib/math/csa/quat_alg.sml) |

## Synopsis

```sml
structure QuatAlg :> QUAT_ALG
```

## Members

What each means is on [`QUAT_ALG`](../sig/QUAT_ALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`elt_fun`](../sig/QUAT_ALG.md#type-elt_fun) | *a type of its own* |
| type | [`elt_nf`](../sig/QUAT_ALG.md#type-elt_nf) | *a type of its own* |
| type | [`elt_q`](../sig/QUAT_ALG.md#type-elt_q) | *a type of its own* |
| datatype | [`fun_place`](../sig/QUAT_ALG.md#type-fun_place) | `FiniteFunPlace` &#124; `InfFunPlace` |
| type | [`ideal_fun`](../sig/QUAT_ALG.md#type-ideal_fun) | *a type of its own* |
| type | [`ideal_nf`](../sig/QUAT_ALG.md#type-ideal_nf) | *a type of its own* |
| type | [`ideal_q`](../sig/QUAT_ALG.md#type-ideal_q) | *a type of its own* |
| type | [`matrix_iso_fun`](../sig/QUAT_ALG.md#type-matrix_iso_fun) | `{fromMatrix : 'a RatFunField.uni_elt vector vector -> 'a elt_fun, toMatrix : 'a elt_fun -> 'a RatFunField.uni_elt vector vector}` |
| type | [`matrix_iso_nf`](../sig/QUAT_ALG.md#type-matrix_iso_nf) | `{fromMatrix : Nf.elt vector vector -> elt_nf, toMatrix : elt_nf -> Nf.elt vector vector}` |
| type | [`matrix_iso_q`](../sig/QUAT_ALG.md#type-matrix_iso_q) | `{fromMatrix : RatMat.t -> elt_q, toMatrix : elt_q -> RatMat.t}` |
| datatype | [`nf_place`](../sig/QUAT_ALG.md#type-nf_place) | `FiniteNf` &#124; `RealNf` |
| type | [`order_fun`](../sig/QUAT_ALG.md#type-order_fun) | *a type of its own* |
| type | [`order_nf`](../sig/QUAT_ALG.md#type-order_nf) | *a type of its own* |
| type | [`order_q`](../sig/QUAT_ALG.md#type-order_q) | *a type of its own* |
| datatype | [`q_place`](../sig/QUAT_ALG.md#type-q_place) | `FiniteQ` &#124; `InfQ` |
| type | [`quat_fun`](../sig/QUAT_ALG.md#type-quat_fun) | *a type of its own* |
| type | [`quat_nf`](../sig/QUAT_ALG.md#type-quat_nf) | *a type of its own* |
| type | [`quat_q`](../sig/QUAT_ALG.md#type-quat_q) | *a type of its own* |
| val | [`addFun`](../sig/QUAT_ALG.md#val-addfun) | `'a quat_fun * 'a elt_fun * 'a elt_fun -> 'a elt_fun` |
| val | [`addNf`](../sig/QUAT_ALG.md#val-addnf) | `quat_nf * elt_nf * elt_nf -> elt_nf` |
| val | [`addQ`](../sig/QUAT_ALG.md#val-addq) | `quat_q * elt_q * elt_q -> elt_q` |
| val | [`baseFieldFun`](../sig/QUAT_ALG.md#val-basefieldfun) | `'a quat_fun -> 'a RatFunField.uni_field` |
| val | [`centerNf`](../sig/QUAT_ALG.md#val-centernf) | `quat_nf -> Nf.t` |
| val | [`charPolyFun`](../sig/QUAT_ALG.md#val-charpolyfun) | `'a quat_fun * 'a elt_fun -> 'a RatFunField.uni_elt vector` |
| val | [`charPolyNf`](../sig/QUAT_ALG.md#val-charpolynf) | `quat_nf * elt_nf -> Nf.elt vector` |
| val | [`charPolyQ`](../sig/QUAT_ALG.md#val-charpolyq) | `quat_q * elt_q -> RatPoly.t` |
| val | [`classNumberNf`](../sig/QUAT_ALG.md#val-classnumbernf) | `Bnf.t * order_nf -> int` |
| val | [`classNumberQ`](../sig/QUAT_ALG.md#val-classnumberq) | `order_q -> int` |
| val | [`conjugateFun`](../sig/QUAT_ALG.md#val-conjugatefun) | `'a quat_fun * 'a elt_fun -> 'a elt_fun` |
| val | [`conjugateIdealFun`](../sig/QUAT_ALG.md#val-conjugateidealfun) | `'a ideal_fun -> 'a ideal_fun` |
| val | [`conjugateIdealNf`](../sig/QUAT_ALG.md#val-conjugateidealnf) | `ideal_nf -> ideal_nf` |
| val | [`conjugateIdealQ`](../sig/QUAT_ALG.md#val-conjugateidealq) | `ideal_q -> ideal_q` |
| val | [`conjugateNf`](../sig/QUAT_ALG.md#val-conjugatenf) | `quat_nf * elt_nf -> elt_nf` |
| val | [`conjugateQ`](../sig/QUAT_ALG.md#val-conjugateq) | `quat_q * elt_q -> elt_q` |
| val | [`connectingIdealNf`](../sig/QUAT_ALG.md#val-connectingidealnf) | `order_nf * order_nf -> ideal_nf` |
| val | [`connectingIdealQ`](../sig/QUAT_ALG.md#val-connectingidealq) | `order_q * order_q -> ideal_q` |
| val | [`discriminantFun`](../sig/QUAT_ALG.md#val-discriminantfun) | `'a quat_fun -> 'a vector` |
| val | [`discriminantNf`](../sig/QUAT_ALG.md#val-discriminantnf) | `quat_nf -> Ideal.t` |
| val | [`discriminantQ`](../sig/QUAT_ALG.md#val-discriminantq) | `quat_q -> IntInf.int` |
| val | [`eichlerMassNf`](../sig/QUAT_ALG.md#val-eichlermassnf) | `Bnf.t * order_nf -> Rational.t` |
| val | [`eichlerMassQ`](../sig/QUAT_ALG.md#val-eichlermassq) | `order_q -> Rational.t` |
| val | [`eichlerOrderFun`](../sig/QUAT_ALG.md#val-eichlerorderfun) | `'a order_fun * 'a vector -> 'a order_fun` |
| val | [`eichlerOrderNf`](../sig/QUAT_ALG.md#val-eichlerordernf) | `order_nf * Ideal.t -> order_nf` |
| val | [`eichlerOrderQ`](../sig/QUAT_ALG.md#val-eichlerorderq) | `order_q * IntInf.int -> order_q` |
| val | [`equalEltFun`](../sig/QUAT_ALG.md#val-equaleltfun) | `'a quat_fun * 'a elt_fun * 'a elt_fun -> bool` |
| val | [`fromArtinSchreierFun`](../sig/QUAT_ALG.md#val-fromartinschreierfun) | `'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a quat_fun` |
| val | [`fromArtinSchreierFunFF`](../sig/QUAT_ALG.md#val-fromartinschreierfunff) | `'a RatFunField.uni_field * {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a quat_fun` |
| val | [`fromBaseFun`](../sig/QUAT_ALG.md#val-frombasefun) | `'a quat_fun * 'a RatFunField.uni_elt -> 'a elt_fun` |
| val | [`fromBaseNf`](../sig/QUAT_ALG.md#val-frombasenf) | `quat_nf * Nf.elt -> elt_nf` |
| val | [`fromBaseQ`](../sig/QUAT_ALG.md#val-frombaseq) | `quat_q * Rational.t -> elt_q` |
| val | [`fromCoordsFun`](../sig/QUAT_ALG.md#val-fromcoordsfun) | `'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a elt_fun` |
| val | [`fromCoordsNf`](../sig/QUAT_ALG.md#val-fromcoordsnf) | `Nf.elt * Nf.elt * Nf.elt * Nf.elt -> elt_nf` |
| val | [`fromCoordsQ`](../sig/QUAT_ALG.md#val-fromcoordsq) | `Rational.t * Rational.t * Rational.t * Rational.t -> elt_q` |
| val | [`fromDiscNf`](../sig/QUAT_ALG.md#val-fromdiscnf) | `Nf.t * {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} list * int list -> quat_nf` |
| val | [`fromDiscQ`](../sig/QUAT_ALG.md#val-fromdiscq) | `IntInf.int list * bool -> quat_q` |
| val | [`fromHilbertFun`](../sig/QUAT_ALG.md#val-fromhilbertfun) | `'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a quat_fun` |
| val | [`fromHilbertFunFF`](../sig/QUAT_ALG.md#val-fromhilbertfunff) | `'a RatFunField.uni_field * {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a quat_fun` |
| val | [`fromHilbertNf`](../sig/QUAT_ALG.md#val-fromhilbertnf) | `Nf.t * Nf.elt * Nf.elt -> quat_nf` |
| val | [`fromHilbertQ`](../sig/QUAT_ALG.md#val-fromhilbertq) | `Rational.t * Rational.t -> quat_q` |
| val | [`gramMatrixQ`](../sig/QUAT_ALG.md#val-grammatrixq) | `ideal_q -> IntMat.t` |
| val | [`hilbertSymbolFun`](../sig/QUAT_ALG.md#val-hilbertsymbolfun) | `'a quat_fun * 'a fun_place -> int` |
| val | [`hilbertSymbolNf`](../sig/QUAT_ALG.md#val-hilbertsymbolnf) | `Nf.t * Nf.elt * Nf.elt * nf_place -> int` |
| val | [`hilbertSymbolQ`](../sig/QUAT_ALG.md#val-hilbertsymbolq) | `Rational.t * Rational.t * q_place -> int` |
| val | [`iGenFun`](../sig/QUAT_ALG.md#val-igenfun) | `'a quat_fun -> 'a elt_fun` |
| val | [`iGenNf`](../sig/QUAT_ALG.md#val-igennf) | `quat_nf -> elt_nf` |
| val | [`iGenQ`](../sig/QUAT_ALG.md#val-igenq) | `quat_q -> elt_q` |
| val | [`idealAddNf`](../sig/QUAT_ALG.md#val-idealaddnf) | `ideal_nf * ideal_nf -> ideal_nf` |
| val | [`idealAddQ`](../sig/QUAT_ALG.md#val-idealaddq) | `ideal_q * ideal_q -> ideal_q` |
| val | [`idealAlgFun`](../sig/QUAT_ALG.md#val-idealalgfun) | `'a ideal_fun -> 'a quat_fun` |
| val | [`idealAlgNf`](../sig/QUAT_ALG.md#val-idealalgnf) | `ideal_nf -> quat_nf` |
| val | [`idealAlgQ`](../sig/QUAT_ALG.md#val-idealalgq) | `ideal_q -> quat_q` |
| val | [`idealBasisFun`](../sig/QUAT_ALG.md#val-idealbasisfun) | `'a ideal_fun -> 'a elt_fun vector` |
| val | [`idealBasisQ`](../sig/QUAT_ALG.md#val-idealbasisq) | `ideal_q -> elt_q vector` |
| val | [`idealColonLeftFun`](../sig/QUAT_ALG.md#val-idealcolonleftfun) | `'a ideal_fun * 'a ideal_fun -> 'a ideal_fun` |
| val | [`idealColonLeftNf`](../sig/QUAT_ALG.md#val-idealcolonleftnf) | `ideal_nf * ideal_nf -> ideal_nf` |
| val | [`idealColonLeftQ`](../sig/QUAT_ALG.md#val-idealcolonleftq) | `ideal_q * ideal_q -> ideal_q` |
| val | [`idealColonRightFun`](../sig/QUAT_ALG.md#val-idealcolonrightfun) | `'a ideal_fun * 'a ideal_fun -> 'a ideal_fun` |
| val | [`idealColonRightNf`](../sig/QUAT_ALG.md#val-idealcolonrightnf) | `ideal_nf * ideal_nf -> ideal_nf` |
| val | [`idealColonRightQ`](../sig/QUAT_ALG.md#val-idealcolonrightq) | `ideal_q * ideal_q -> ideal_q` |
| val | [`idealContainsFun`](../sig/QUAT_ALG.md#val-idealcontainsfun) | `'a ideal_fun * 'a elt_fun -> bool` |
| val | [`idealContainsNf`](../sig/QUAT_ALG.md#val-idealcontainsnf) | `ideal_nf * elt_nf -> bool` |
| val | [`idealContainsQ`](../sig/QUAT_ALG.md#val-idealcontainsq) | `ideal_q * elt_q -> bool` |
| val | [`idealEqualFun`](../sig/QUAT_ALG.md#val-idealequalfun) | `'a ideal_fun * 'a ideal_fun -> bool` |
| val | [`idealEqualNf`](../sig/QUAT_ALG.md#val-idealequalnf) | `ideal_nf * ideal_nf -> bool` |
| val | [`idealEqualQ`](../sig/QUAT_ALG.md#val-idealequalq) | `ideal_q * ideal_q -> bool` |
| val | [`idealFromBasisQ`](../sig/QUAT_ALG.md#val-idealfrombasisq) | `quat_q * elt_q vector -> ideal_q` |
| val | [`idealFromGensFun`](../sig/QUAT_ALG.md#val-idealfromgensfun) | `'a order_fun * 'a elt_fun list -> 'a ideal_fun` |
| val | [`idealFromGensNf`](../sig/QUAT_ALG.md#val-idealfromgensnf) | `order_nf * elt_nf list -> ideal_nf` |
| val | [`idealFromGensQ`](../sig/QUAT_ALG.md#val-idealfromgensq) | `order_q * elt_q list -> ideal_q` |
| val | [`idealFromOrderFun`](../sig/QUAT_ALG.md#val-idealfromorderfun) | `'a order_fun -> 'a ideal_fun` |
| val | [`idealFromOrderNf`](../sig/QUAT_ALG.md#val-idealfromordernf) | `order_nf -> ideal_nf` |
| val | [`idealFromOrderQ`](../sig/QUAT_ALG.md#val-idealfromorderq) | `order_q -> ideal_q` |
| val | [`idealFromPseudoMatNf`](../sig/QUAT_ALG.md#val-idealfrompseudomatnf) | `quat_nf * {ideals : Ideal.t vector, rows : Nf.elt vector vector} -> ideal_nf` |
| val | [`idealIntersectNf`](../sig/QUAT_ALG.md#val-idealintersectnf) | `ideal_nf * ideal_nf -> ideal_nf` |
| val | [`idealIntersectQ`](../sig/QUAT_ALG.md#val-idealintersectq) | `ideal_q * ideal_q -> ideal_q` |
| val | [`idealMulFun`](../sig/QUAT_ALG.md#val-idealmulfun) | `'a ideal_fun * 'a ideal_fun -> 'a ideal_fun` |
| val | [`idealMulNf`](../sig/QUAT_ALG.md#val-idealmulnf) | `ideal_nf * ideal_nf -> ideal_nf` |
| val | [`idealMulQ`](../sig/QUAT_ALG.md#val-idealmulq) | `ideal_q * ideal_q -> ideal_q` |
| val | [`idealNormFun`](../sig/QUAT_ALG.md#val-idealnormfun) | `'a ideal_fun -> 'a RatFunField.uni_elt` |
| val | [`idealNormNf`](../sig/QUAT_ALG.md#val-idealnormnf) | `ideal_nf -> Ideal.t` |
| val | [`idealNormQ`](../sig/QUAT_ALG.md#val-idealnormq) | `ideal_q -> Rational.t` |
| val | [`idealPseudoMatNf`](../sig/QUAT_ALG.md#val-idealpseudomatnf) | `ideal_nf -> {ideals : Ideal.t vector, rows : Nf.elt vector vector}` |
| val | [`idealSubsetNf`](../sig/QUAT_ALG.md#val-idealsubsetnf) | `ideal_nf * ideal_nf -> bool` |
| val | [`idealSubsetQ`](../sig/QUAT_ALG.md#val-idealsubsetq) | `ideal_q * ideal_q -> bool` |
| val | [`invOptFun`](../sig/QUAT_ALG.md#val-invoptfun) | `'a quat_fun * 'a elt_fun -> 'a elt_fun option` |
| val | [`invOptNf`](../sig/QUAT_ALG.md#val-invoptnf) | `quat_nf * elt_nf -> elt_nf option` |
| val | [`invOptQ`](../sig/QUAT_ALG.md#val-invoptq) | `quat_q * elt_q -> elt_q option` |
| val | [`isArtinSchreierFun`](../sig/QUAT_ALG.md#val-isartinschreierfun) | `'a quat_fun -> bool` |
| val | [`isDefiniteNf`](../sig/QUAT_ALG.md#val-isdefinitenf) | `quat_nf -> bool` |
| val | [`isDefiniteQ`](../sig/QUAT_ALG.md#val-isdefiniteq) | `quat_q -> bool` |
| val | [`isEichlerOrderFun`](../sig/QUAT_ALG.md#val-iseichlerorderfun) | `'a order_fun -> bool` |
| val | [`isEichlerOrderNf`](../sig/QUAT_ALG.md#val-iseichlerordernf) | `order_nf -> bool` |
| val | [`isEichlerOrderQ`](../sig/QUAT_ALG.md#val-iseichlerorderq) | `order_q -> bool` |
| val | [`isIsomorphicIdealNf`](../sig/QUAT_ALG.md#val-isisomorphicidealnf) | `Bnf.t * ideal_nf * ideal_nf -> elt_nf option` |
| val | [`isIsomorphicIdealQ`](../sig/QUAT_ALG.md#val-isisomorphicidealq) | `ideal_q * ideal_q -> elt_q option` |
| val | [`isMatrixRingFun`](../sig/QUAT_ALG.md#val-ismatrixringfun) | `'a quat_fun -> 'a matrix_iso_fun option` |
| val | [`isMatrixRingNf`](../sig/QUAT_ALG.md#val-ismatrixringnf) | `quat_nf -> matrix_iso_nf option` |
| val | [`isMatrixRingQ`](../sig/QUAT_ALG.md#val-ismatrixringq) | `quat_q -> matrix_iso_q option` |
| val | [`isMaximalOrderFun`](../sig/QUAT_ALG.md#val-ismaximalorderfun) | `'a order_fun -> bool` |
| val | [`isMaximalOrderNf`](../sig/QUAT_ALG.md#val-ismaximalordernf) | `order_nf -> bool` |
| val | [`isMaximalOrderQ`](../sig/QUAT_ALG.md#val-ismaximalorderq) | `order_q -> bool` |
| val | [`isSplitFun`](../sig/QUAT_ALG.md#val-issplitfun) | `'a quat_fun -> bool` |
| val | [`isSplitNf`](../sig/QUAT_ALG.md#val-issplitnf) | `quat_nf -> bool` |
| val | [`isSplitQ`](../sig/QUAT_ALG.md#val-issplitq) | `quat_q -> bool` |
| val | [`jGenFun`](../sig/QUAT_ALG.md#val-jgenfun) | `'a quat_fun -> 'a elt_fun` |
| val | [`jGenNf`](../sig/QUAT_ALG.md#val-jgennf) | `quat_nf -> elt_nf` |
| val | [`jGenQ`](../sig/QUAT_ALG.md#val-jgenq) | `quat_q -> elt_q` |
| val | [`kGenFun`](../sig/QUAT_ALG.md#val-kgenfun) | `'a quat_fun -> 'a elt_fun` |
| val | [`kGenNf`](../sig/QUAT_ALG.md#val-kgennf) | `quat_nf -> elt_nf` |
| val | [`kGenQ`](../sig/QUAT_ALG.md#val-kgenq) | `quat_q -> elt_q` |
| val | [`leftIdealClassesNf`](../sig/QUAT_ALG.md#val-leftidealclassesnf) | `Bnf.t * order_nf -> ideal_nf list` |
| val | [`leftIdealClassesQ`](../sig/QUAT_ALG.md#val-leftidealclassesq) | `order_q -> ideal_q list` |
| val | [`leftOrderFun`](../sig/QUAT_ALG.md#val-leftorderfun) | `'a ideal_fun -> 'a order_fun` |
| val | [`leftOrderNf`](../sig/QUAT_ALG.md#val-leftordernf) | `ideal_nf -> order_nf` |
| val | [`leftOrderQ`](../sig/QUAT_ALG.md#val-leftorderq) | `ideal_q -> order_q` |
| val | [`maximalOrderFun`](../sig/QUAT_ALG.md#val-maximalorderfun) | `'a quat_fun -> 'a order_fun` |
| val | [`maximalOrderNf`](../sig/QUAT_ALG.md#val-maximalordernf) | `quat_nf -> order_nf` |
| val | [`maximalOrderQ`](../sig/QUAT_ALG.md#val-maximalorderq) | `quat_q -> order_q` |
| val | [`mulFun`](../sig/QUAT_ALG.md#val-mulfun) | `'a quat_fun * 'a elt_fun * 'a elt_fun -> 'a elt_fun` |
| val | [`mulNf`](../sig/QUAT_ALG.md#val-mulnf) | `quat_nf * elt_nf * elt_nf -> elt_nf` |
| val | [`mulQ`](../sig/QUAT_ALG.md#val-mulq) | `quat_q * elt_q * elt_q -> elt_q` |
| val | [`negFun`](../sig/QUAT_ALG.md#val-negfun) | `'a quat_fun * 'a elt_fun -> 'a elt_fun` |
| val | [`negNf`](../sig/QUAT_ALG.md#val-negnf) | `quat_nf * elt_nf -> elt_nf` |
| val | [`negQ`](../sig/QUAT_ALG.md#val-negq) | `quat_q * elt_q -> elt_q` |
| val | [`normConicFun`](../sig/QUAT_ALG.md#val-normconicfun) | `'a quat_fun -> 'a RatFunField.uni_elt vector vector` |
| val | [`normConicNf`](../sig/QUAT_ALG.md#val-normconicnf) | `quat_nf -> Nf.elt vector vector` |
| val | [`normConicQ`](../sig/QUAT_ALG.md#val-normconicq) | `quat_q -> RatMat.t` |
| val | [`normFun`](../sig/QUAT_ALG.md#val-normfun) | `'a quat_fun * 'a elt_fun -> 'a RatFunField.uni_elt` |
| val | [`normNf`](../sig/QUAT_ALG.md#val-normnf) | `quat_nf * elt_nf -> Nf.elt` |
| val | [`normQ`](../sig/QUAT_ALG.md#val-normq) | `quat_q * elt_q -> Rational.t` |
| val | [`normSpaceFun`](../sig/QUAT_ALG.md#val-normspacefun) | `'a quat_fun -> 'a RatFunField.uni_elt vector vector` |
| val | [`normSpaceNf`](../sig/QUAT_ALG.md#val-normspacenf) | `quat_nf -> Nf.elt vector vector` |
| val | [`normSpaceQ`](../sig/QUAT_ALG.md#val-normspaceq) | `quat_q -> RatMat.t` |
| val | [`oneFun`](../sig/QUAT_ALG.md#val-onefun) | `'a quat_fun -> 'a elt_fun` |
| val | [`oneNf`](../sig/QUAT_ALG.md#val-onenf) | `quat_nf -> elt_nf` |
| val | [`oneQ`](../sig/QUAT_ALG.md#val-oneq) | `quat_q -> elt_q` |
| val | [`orderAlgFun`](../sig/QUAT_ALG.md#val-orderalgfun) | `'a order_fun -> 'a quat_fun` |
| val | [`orderAlgNf`](../sig/QUAT_ALG.md#val-orderalgnf) | `order_nf -> quat_nf` |
| val | [`orderAlgQ`](../sig/QUAT_ALG.md#val-orderalgq) | `order_q -> quat_q` |
| val | [`orderBasisFun`](../sig/QUAT_ALG.md#val-orderbasisfun) | `'a order_fun -> 'a elt_fun vector` |
| val | [`orderBasisQ`](../sig/QUAT_ALG.md#val-orderbasisq) | `order_q -> elt_q vector` |
| val | [`orderContainsFun`](../sig/QUAT_ALG.md#val-ordercontainsfun) | `'a order_fun * 'a elt_fun -> bool` |
| val | [`orderContainsNf`](../sig/QUAT_ALG.md#val-ordercontainsnf) | `order_nf * elt_nf -> bool` |
| val | [`orderContainsQ`](../sig/QUAT_ALG.md#val-ordercontainsq) | `order_q * elt_q -> bool` |
| val | [`orderDiscriminantFun`](../sig/QUAT_ALG.md#val-orderdiscriminantfun) | `'a order_fun -> 'a vector` |
| val | [`orderDiscriminantNf`](../sig/QUAT_ALG.md#val-orderdiscriminantnf) | `order_nf -> Ideal.t` |
| val | [`orderDiscriminantQ`](../sig/QUAT_ALG.md#val-orderdiscriminantq) | `order_q -> IntInf.int` |
| val | [`orderEqualFun`](../sig/QUAT_ALG.md#val-orderequalfun) | `'a order_fun * 'a order_fun -> bool` |
| val | [`orderEqualNf`](../sig/QUAT_ALG.md#val-orderequalnf) | `order_nf * order_nf -> bool` |
| val | [`orderEqualQ`](../sig/QUAT_ALG.md#val-orderequalq) | `order_q * order_q -> bool` |
| val | [`orderFromBasisQ`](../sig/QUAT_ALG.md#val-orderfrombasisq) | `quat_q * elt_q vector -> order_q` |
| val | [`orderFromPseudoMatNf`](../sig/QUAT_ALG.md#val-orderfrompseudomatnf) | `quat_nf * {ideals : Ideal.t vector, rows : Nf.elt vector vector} -> order_nf` |
| val | [`orderIntersectionFun`](../sig/QUAT_ALG.md#val-orderintersectionfun) | `'a order_fun * 'a order_fun -> 'a order_fun` |
| val | [`orderIntersectionNf`](../sig/QUAT_ALG.md#val-orderintersectionnf) | `order_nf * order_nf -> order_nf` |
| val | [`orderIntersectionQ`](../sig/QUAT_ALG.md#val-orderintersectionq) | `order_q * order_q -> order_q` |
| val | [`orderLevelFun`](../sig/QUAT_ALG.md#val-orderlevelfun) | `'a order_fun -> 'a vector` |
| val | [`orderLevelNf`](../sig/QUAT_ALG.md#val-orderlevelnf) | `order_nf -> Ideal.t` |
| val | [`orderLevelQ`](../sig/QUAT_ALG.md#val-orderlevelq) | `order_q -> IntInf.int` |
| val | [`orderPseudoMatNf`](../sig/QUAT_ALG.md#val-orderpseudomatnf) | `order_nf -> {ideals : Ideal.t vector, rows : Nf.elt vector vector}` |
| val | [`pMaximalOrderFun`](../sig/QUAT_ALG.md#val-pmaximalorderfun) | `'a order_fun * 'a vector -> 'a order_fun` |
| val | [`pMaximalOrderNf`](../sig/QUAT_ALG.md#val-pmaximalordernf) | `order_nf * {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} -> order_nf` |
| val | [`pMaximalOrderQ`](../sig/QUAT_ALG.md#val-pmaximalorderq) | `order_q * IntInf.int -> order_q` |
| val | [`pNeighborsNf`](../sig/QUAT_ALG.md#val-pneighborsnf) | `ideal_nf * {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} -> ideal_nf list` |
| val | [`pNeighborsQ`](../sig/QUAT_ALG.md#val-pneighborsq) | `ideal_q * IntInf.int -> ideal_q list` |
| val | [`paramsFun`](../sig/QUAT_ALG.md#val-paramsfun) | `'a quat_fun -> 'a RatFunField.uni_elt * 'a RatFunField.uni_elt` |
| val | [`paramsNf`](../sig/QUAT_ALG.md#val-paramsnf) | `quat_nf -> Nf.elt * Nf.elt` |
| val | [`paramsQ`](../sig/QUAT_ALG.md#val-paramsq) | `quat_q -> Rational.t * Rational.t` |
| val | [`powFun`](../sig/QUAT_ALG.md#val-powfun) | `'a quat_fun * 'a elt_fun * IntInf.int -> 'a elt_fun` |
| val | [`powNf`](../sig/QUAT_ALG.md#val-pownf) | `quat_nf * elt_nf * IntInf.int -> elt_nf` |
| val | [`powQ`](../sig/QUAT_ALG.md#val-powq) | `quat_q * elt_q * IntInf.int -> elt_q` |
| val | [`ramifiedPlacesFun`](../sig/QUAT_ALG.md#val-ramifiedplacesfun) | `'a quat_fun -> 'a fun_place list` |
| val | [`ramifiedPlacesNf`](../sig/QUAT_ALG.md#val-ramifiedplacesnf) | `quat_nf -> nf_place list` |
| val | [`ramifiedPlacesQ`](../sig/QUAT_ALG.md#val-ramifiedplacesq) | `quat_q -> q_place list` |
| val | [`representationNumbersQ`](../sig/QUAT_ALG.md#val-representationnumbersq) | `ideal_q * int -> IntInf.int vector` |
| val | [`rightOrderFun`](../sig/QUAT_ALG.md#val-rightorderfun) | `'a ideal_fun -> 'a order_fun` |
| val | [`rightOrderNf`](../sig/QUAT_ALG.md#val-rightordernf) | `ideal_nf -> order_nf` |
| val | [`rightOrderQ`](../sig/QUAT_ALG.md#val-rightorderq) | `ideal_q -> order_q` |
| val | [`scaleFun`](../sig/QUAT_ALG.md#val-scalefun) | `'a quat_fun * 'a RatFunField.uni_elt * 'a elt_fun -> 'a elt_fun` |
| val | [`scaleNf`](../sig/QUAT_ALG.md#val-scalenf) | `quat_nf * Nf.elt * elt_nf -> elt_nf` |
| val | [`scaleQ`](../sig/QUAT_ALG.md#val-scaleq) | `quat_q * Rational.t * elt_q -> elt_q` |
| val | [`sqrFun`](../sig/QUAT_ALG.md#val-sqrfun) | `'a quat_fun * 'a elt_fun -> 'a elt_fun` |
| val | [`sqrNf`](../sig/QUAT_ALG.md#val-sqrnf) | `quat_nf * elt_nf -> elt_nf` |
| val | [`sqrQ`](../sig/QUAT_ALG.md#val-sqrq) | `quat_q * elt_q -> elt_q` |
| val | [`subFun`](../sig/QUAT_ALG.md#val-subfun) | `'a quat_fun * 'a elt_fun * 'a elt_fun -> 'a elt_fun` |
| val | [`subNf`](../sig/QUAT_ALG.md#val-subnf) | `quat_nf * elt_nf * elt_nf -> elt_nf` |
| val | [`subQ`](../sig/QUAT_ALG.md#val-subq) | `quat_q * elt_q * elt_q -> elt_q` |
| val | [`thetaSeriesQ`](../sig/QUAT_ALG.md#val-thetaseriesq) | `ideal_q * int -> IntInf.int vector` |
| val | [`toCoordsFun`](../sig/QUAT_ALG.md#val-tocoordsfun) | `'a elt_fun -> 'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt` |
| val | [`toCoordsNf`](../sig/QUAT_ALG.md#val-tocoordsnf) | `elt_nf -> Nf.elt * Nf.elt * Nf.elt * Nf.elt` |
| val | [`toCoordsQ`](../sig/QUAT_ALG.md#val-tocoordsq) | `elt_q -> Rational.t * Rational.t * Rational.t * Rational.t` |
| val | [`toCsAlgNf`](../sig/QUAT_ALG.md#val-tocsalgnf) | `quat_nf -> CsAlg.t` |
| val | [`toCsAlgQ`](../sig/QUAT_ALG.md#val-tocsalgq) | `quat_q -> CsAlg.t` |
| val | [`traceFun`](../sig/QUAT_ALG.md#val-tracefun) | `'a quat_fun * 'a elt_fun -> 'a RatFunField.uni_elt` |
| val | [`traceNf`](../sig/QUAT_ALG.md#val-tracenf) | `quat_nf * elt_nf -> Nf.elt` |
| val | [`traceQ`](../sig/QUAT_ALG.md#val-traceq) | `quat_q * elt_q -> Rational.t` |
| val | [`unitGroupNormOneNf`](../sig/QUAT_ALG.md#val-unitgroupnormonenf) | `order_nf -> elt_nf list` |
| val | [`unitGroupOrderQ`](../sig/QUAT_ALG.md#val-unitgrouporderq) | `order_q -> int` |
| val | [`unitGroupQ`](../sig/QUAT_ALG.md#val-unitgroupq) | `order_q -> elt_q list` |
| val | [`unitIndexNf`](../sig/QUAT_ALG.md#val-unitindexnf) | `Bnf.t * order_nf -> int` |
| val | [`zeroFun`](../sig/QUAT_ALG.md#val-zerofun) | `'a quat_fun -> 'a elt_fun` |
| val | [`zeroNf`](../sig/QUAT_ALG.md#val-zeronf) | `quat_nf -> elt_nf` |
| val | [`zeroQ`](../sig/QUAT_ALG.md#val-zeroq) | `quat_q -> elt_q` |

---

<sub>Generated by runedoc from lib/math/csa/quat\_alg.sml; do not edit.</sub>
