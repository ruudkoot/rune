# structure CharTable

[Representation Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **CharTable**

|  |  |
| --- | --- |
| Signature | [`CHAR_TABLE`](../sig/CHAR_TABLE.md) |
| Status | required |
| Members | 73 |
| Tests | not listed |
| Source | [lib/math/rep/char\_table.sml](../../../../../lib/math/rep/char_table.sml) |

## Synopsis

```sml
structure CharTable :> CHAR_TABLE
```

## Members

What each means is on [`CHAR_TABLE`](../sig/CHAR_TABLE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`brauer_table`](../sig/CHAR_TABLE.md#type-brauer_table) | `{blocks : p_block list, cartanMatrix : IntMat.t, decompositionMatrix : IntMat.t, irreducibles : char_elt vector, pRegularClasses : int vector, prime : IntInf.int}` |
| type | [`budget`](../sig/CHAR_TABLE.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`char_elt`](../sig/CHAR_TABLE.md#type-char_elt) | *a type of its own* |
| type | [`class_info`](../sig/CHAR_TABLE.md#type-class_info) | `{centralizerOrder : IntInf.int, classSize : IntInf.int, elemOrder : IntInf.int, index : int, powerMap : (int * int) list, rep : 'a}` |
| type | [`cyc_val`](../sig/CHAR_TABLE.md#type-cyc_val) | `{coeffs : Rational.t vector, conductor : int}` |
| type | [`p_block`](../sig/CHAR_TABLE.md#type-p_block) | `{blockId : int, brauerIndices : int list, defect : int, ordinaryIndices : int list}` |
| type | [`rational_char_table`](../sig/CHAR_TABLE.md#type-rational_char_table) | `{galoisOrbitSizes : int vector, irreducibles : IntInf.int vector vector, schurIndices : int vector}` |
| type | [`schur_info`](../sig/CHAR_TABLE.md#type-schur_info) | `{index : int, localIndices : (IntInf.int * int) list, realIndex : int}` |
| type | [`t`](../sig/CHAR_TABLE.md#type-t) | *a type of its own* |
| val | [`alternatingSquare`](../sig/CHAR_TABLE.md#val-alternatingsquare) | `'a t * char_elt -> char_elt` |
| val | [`brauerCharacterTable`](../sig/CHAR_TABLE.md#val-brauercharactertable) | `budget -> 'a t * IntInf.int * Random.gen -> unit brauer_table * Random.gen` |
| val | [`center`](../sig/CHAR_TABLE.md#val-center) | `'a t * char_elt -> int list` |
| val | [`charAdd`](../sig/CHAR_TABLE.md#val-charadd) | `char_elt * char_elt -> char_elt` |
| val | [`charConj`](../sig/CHAR_TABLE.md#val-charconj) | `char_elt -> char_elt` |
| val | [`charEqual`](../sig/CHAR_TABLE.md#val-charequal) | `char_elt * char_elt -> bool` |
| val | [`charNeg`](../sig/CHAR_TABLE.md#val-charneg) | `char_elt -> char_elt` |
| val | [`charScale`](../sig/CHAR_TABLE.md#val-charscale) | `Rational.t * char_elt -> char_elt` |
| val | [`charSub`](../sig/CHAR_TABLE.md#val-charsub) | `char_elt * char_elt -> char_elt` |
| val | [`classOf`](../sig/CHAR_TABLE.md#val-classof) | `'a t * 'a -> int` |
| val | [`classes`](../sig/CHAR_TABLE.md#val-classes) | `'a t -> 'a class_info vector` |
| val | [`cycAdd`](../sig/CHAR_TABLE.md#val-cycadd) | `cyc_val * cyc_val -> cyc_val` |
| val | [`cycConj`](../sig/CHAR_TABLE.md#val-cycconj) | `cyc_val -> cyc_val` |
| val | [`cycEqual`](../sig/CHAR_TABLE.md#val-cycequal) | `cyc_val * cyc_val -> bool` |
| val | [`cycFromRat`](../sig/CHAR_TABLE.md#val-cycfromrat) | `Rational.t -> cyc_val` |
| val | [`cycGalois`](../sig/CHAR_TABLE.md#val-cycgalois) | `cyc_val * int -> cyc_val` |
| val | [`cycMul`](../sig/CHAR_TABLE.md#val-cycmul) | `cyc_val * cyc_val -> cyc_val` |
| val | [`cycNeg`](../sig/CHAR_TABLE.md#val-cycneg) | `cyc_val -> cyc_val` |
| val | [`cycOne`](../sig/CHAR_TABLE.md#val-cycone) | `cyc_val` |
| val | [`cycRootOfUnity`](../sig/CHAR_TABLE.md#val-cycrootofunity) | `int * int -> cyc_val` |
| val | [`cycScale`](../sig/CHAR_TABLE.md#val-cycscale) | `Rational.t * cyc_val -> cyc_val` |
| val | [`cycSub`](../sig/CHAR_TABLE.md#val-cycsub) | `cyc_val * cyc_val -> cyc_val` |
| val | [`cycToAlgClosure`](../sig/CHAR_TABLE.md#val-cyctoalgclosure) | `Rational.t AlgClosure.closure * cyc_val -> Rational.t AlgClosure.closure * Rational.t AlgClosure.elt` |
| val | [`cycToRatOpt`](../sig/CHAR_TABLE.md#val-cyctoratopt) | `cyc_val -> Rational.t option` |
| val | [`cycToString`](../sig/CHAR_TABLE.md#val-cyctostring) | `cyc_val -> string` |
| val | [`cycZero`](../sig/CHAR_TABLE.md#val-cyczero) | `cyc_val` |
| val | [`decompose`](../sig/CHAR_TABLE.md#val-decompose) | `'a t * char_elt -> (int * IntInf.int) list` |
| val | [`degree`](../sig/CHAR_TABLE.md#val-degree) | `char_elt -> Rational.t` |
| val | [`degrees`](../sig/CHAR_TABLE.md#val-degrees) | `'a t -> (int * int) list` |
| val | [`determinant`](../sig/CHAR_TABLE.md#val-determinant) | `'a t * char_elt -> char_elt` |
| val | [`dixonSchneider`](../sig/CHAR_TABLE.md#val-dixonschneider) | `budget -> {compare : 'a * 'a -> order, equal : 'a * 'a -> bool, identity : 'a, inv : 'a -> 'a, isAbelian : bool, isIdentity : 'a -> bool, mul : 'a * 'a -> 'a, name : string, orderOpt : IntInf.int option, pow : 'a * IntInf.int -> 'a, randomOpt : (Random.gen -> 'a * Random.gen) option, toString : 'a -> string} * 'a list -> 'a t` |
| val | [`exponent`](../sig/CHAR_TABLE.md#val-exponent) | `'a t -> IntInf.int` |
| val | [`frobeniusSchurIndicator`](../sig/CHAR_TABLE.md#val-frobeniusschurindicator) | `'a t * char_elt -> int` |
| val | [`fromClasses`](../sig/CHAR_TABLE.md#val-fromclasses) | `budget -> {compare : 'a * 'a -> order, equal : 'a * 'a -> bool, identity : 'a, inv : 'a -> 'a, isAbelian : bool, isIdentity : 'a -> bool, mul : 'a * 'a -> 'a, name : string, orderOpt : IntInf.int option, pow : 'a * IntInf.int -> 'a, randomOpt : (Random.gen -> 'a * Random.gen) option, toString : 'a -> string} * 'a class_info vector * IntInf.int vector vector vector -> 'a t` |
| val | [`fromPermGroupGens`](../sig/CHAR_TABLE.md#val-frompermgroupgens) | `budget -> Perm.t list -> Perm.t t` |
| val | [`fromValues`](../sig/CHAR_TABLE.md#val-fromvalues) | `'a t * cyc_val vector -> char_elt` |
| val | [`galoisConjugate`](../sig/CHAR_TABLE.md#val-galoisconjugate) | `'a t * char_elt * int -> char_elt` |
| val | [`galoisConjugates`](../sig/CHAR_TABLE.md#val-galoisconjugates) | `'a t * char_elt -> char_elt list` |
| val | [`groupOrder`](../sig/CHAR_TABLE.md#val-grouporder) | `'a t -> IntInf.int` |
| val | [`induction`](../sig/CHAR_TABLE.md#val-induction) | `'a t * 'b t * ('a -> 'b) * char_elt -> char_elt` |
| val | [`inflation`](../sig/CHAR_TABLE.md#val-inflation) | `'a t * 'b t * ('b -> 'a) * char_elt -> char_elt` |
| val | [`innerProduct`](../sig/CHAR_TABLE.md#val-innerproduct) | `'a t * char_elt * char_elt -> cyc_val` |
| val | [`irreducibles`](../sig/CHAR_TABLE.md#val-irreducibles) | `'a t -> char_elt vector` |
| val | [`isCharacter`](../sig/CHAR_TABLE.md#val-ischaracter) | `'a t * char_elt -> bool` |
| val | [`isIrreducible`](../sig/CHAR_TABLE.md#val-isirreducible) | `'a t * char_elt -> bool` |
| val | [`isLinear`](../sig/CHAR_TABLE.md#val-islinear) | `'a t * char_elt -> bool` |
| val | [`isVirtualCharacter`](../sig/CHAR_TABLE.md#val-isvirtualcharacter) | `'a t * char_elt -> bool` |
| val | [`kernel`](../sig/CHAR_TABLE.md#val-kernel) | `'a t * char_elt -> int list` |
| val | [`norm`](../sig/CHAR_TABLE.md#val-norm) | `'a t * char_elt -> Rational.t` |
| val | [`numClasses`](../sig/CHAR_TABLE.md#val-numclasses) | `'a t -> int` |
| val | [`permCharacter`](../sig/CHAR_TABLE.md#val-permcharacter) | `'a t * ('a -> int) -> char_elt` |
| val | [`rationalCharacterTable`](../sig/CHAR_TABLE.md#val-rationalcharactertable) | `budget -> 'a t -> rational_char_table` |
| val | [`regularChar`](../sig/CHAR_TABLE.md#val-regularchar) | `'a t -> char_elt` |
| val | [`restriction`](../sig/CHAR_TABLE.md#val-restriction) | `'a t * 'b t * ('b -> 'a) * char_elt -> char_elt` |
| val | [`schurIndex`](../sig/CHAR_TABLE.md#val-schurindex) | `budget -> 'a t * int -> schur_info` |
| val | [`symmetricSquare`](../sig/CHAR_TABLE.md#val-symmetricsquare) | `'a t * char_elt -> char_elt` |
| val | [`symmetrization`](../sig/CHAR_TABLE.md#val-symmetrization) | `'a t * char_elt * int list -> char_elt` |
| val | [`tableToString`](../sig/CHAR_TABLE.md#val-tabletostring) | `'a t -> string` |
| val | [`tensorProduct`](../sig/CHAR_TABLE.md#val-tensorproduct) | `char_elt * char_elt -> char_elt` |
| val | [`trivialChar`](../sig/CHAR_TABLE.md#val-trivialchar) | `'a t -> char_elt` |
| val | [`valueAtClass`](../sig/CHAR_TABLE.md#val-valueatclass) | `char_elt * int -> cyc_val` |
| val | [`valueAtElt`](../sig/CHAR_TABLE.md#val-valueatelt) | `'a t * char_elt * 'a -> cyc_val` |
| val | [`values`](../sig/CHAR_TABLE.md#val-values) | `char_elt -> cyc_val vector` |
| val | [`verifyOrthogonality`](../sig/CHAR_TABLE.md#val-verifyorthogonality) | `'a t -> bool` |

---

<sub>Generated by runedoc from lib/math/rep/char\_table.sml; do not edit.</sub>
