# signature CHAR_TABLE

[Representation Theory](../README.md) &rsaquo; Mathematics &rsaquo; **CHAR_TABLE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 73 of 73 entries documented |
| Tests | not listed |
| Source | [lib/math/rep/char\_table\_sig.sml](../../../../../lib/math/rep/char_table_sig.sml) |

## Synopsis

```sml
signature CHAR_TABLE
structure CharTable :> CHAR_TABLE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CharTable`](../str/CharTable.md) |  | [lib/math/rep/char\_table.sml](../../../../../lib/math/rep/char_table.sml) |

Ordinary and Brauer character tables of finite groups (`H100`): Dixon-
Schneider ordinary characters over exact cyclotomic values, character ring
operations, Brauer character tables, decomposition and Cartan matrices,
`p`\-blocks, Schur indices, and rational character tables.

Represents character values canonically in cyclotomic fields `Q(zeta_m)`
with zero `lib/math/nf` dependency and direct conversion into
[`AlgClosure.elt`](../../algebra/sig/ALG_CLOSURE.md#type-elt).

**Equivalents** Magma V2.30 `H100` (`Characters of Finite Groups`),
`CharacterTable`, `InnerProduct`, `IsIrreducible`, `Decomposition`,
`Symmetrization`, `Indicator`, `Induction`, `Restriction`,
`PermutationCharacter`, `Kernel`, `Centre`, `Determinant`,
`GaloisConjugate`, `BrauerCharacterTable`, `DecompositionMatrix`,
`CartanMatrix`, `Blocks`, `SchurIndex`, `RationalCharacterTable`; GAP
4\.12.1 `CharacterTable`, `BrauerTable`.

## Contents

[Types](#types) &middot;
[Exact cyclotomic arithmetic](#exact-cyclotomic-arithmetic) &middot;
[Dixon-Schneider ordinary character table construction](#dixon-schneider-ordinary-character-table-construction) &middot;
[Character ring operations](#character-ring-operations) &middot;
[Brauer characters, decomposition/Cartan matrices, p-blocks, Schur indices, and rational table](#brauer-characters-decompositioncartan-matrices-p-blocks-schur-indices-and-rational-table)

## Interface

<pre>
signature CHAR_TABLE =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxalgdim">maxAlgDim</a> : int,
    <a href="#fld-budget.maxgbdegree">maxGbDegree</a> : int,
    <a href="#fld-budget.maxgbpolys">maxGbPolys</a> : int,
    <a href="#fld-budget.maxgboverlaps">maxGbOverlaps</a> : int,
    <a href="#fld-budget.maxresolutiondeg">maxResolutionDeg</a> : int,
    <a href="#fld-budget.maxclifforddim">maxCliffordDim</a> : int,
    <a href="#fld-budget.maxgrouporder">maxGroupOrder</a> : int
  }
  type <a href="#type-cyc_val">cyc_val</a> = {
    <a href="#fld-cyc_val.conductor">conductor</a> : int,
    <a href="#fld-cyc_val.coeffs">coeffs</a> : Rational.t vector
  }
  type 'g <a href="#type-class_info">class_info</a> = {
    <a href="#fld-class_info.index">index</a> : int,
    <a href="#fld-class_info.rep">rep</a> : 'g,
    <a href="#fld-class_info.elemorder">elemOrder</a> : IntInf.int,
    <a href="#fld-class_info.classsize">classSize</a> : IntInf.int,
    <a href="#fld-class_info.centralizerorder">centralizerOrder</a> : IntInf.int,
    <a href="#fld-class_info.powermap">powerMap</a> : (int * int) list
  }
  type 'g <a href="#type-t">t</a>
  type <a href="#type-char_elt">char_elt</a>
  type <a href="#type-p_block">p_block</a> = {
    <a href="#fld-p_block.blockid">blockId</a> : int,
    <a href="#fld-p_block.defect">defect</a> : int,
    <a href="#fld-p_block.ordinaryindices">ordinaryIndices</a> : int list,
    <a href="#fld-p_block.brauerindices">brauerIndices</a> : int list
  }
  type 'g <a href="#type-brauer_table">brauer_table</a> = {
    <a href="#fld-brauer_table.prime">prime</a> : IntInf.int,
    <a href="#fld-brauer_table.pregularclasses">pRegularClasses</a> : int vector,
    <a href="#fld-brauer_table.irreducibles">irreducibles</a> : char_elt vector,
    <a href="#fld-brauer_table.decompositionmatrix">decompositionMatrix</a> : IntMat.t,
    <a href="#fld-brauer_table.cartanmatrix">cartanMatrix</a> : IntMat.t,
    <a href="#fld-brauer_table.blocks">blocks</a> : p_block list
  }
  type <a href="#type-schur_info">schur_info</a> = {
    <a href="#fld-schur_info.index">index</a> : int,
    <a href="#fld-schur_info.localindices">localIndices</a> : (IntInf.int * int) list,
    <a href="#fld-schur_info.realindex">realIndex</a> : int
  }
  type <a href="#type-rational_char_table">rational_char_table</a> = {
    <a href="#fld-rational_char_table.irreducibles">irreducibles</a> : IntInf.int vector vector,
    <a href="#fld-rational_char_table.schurindices">schurIndices</a> : int vector,
    <a href="#fld-rational_char_table.galoisorbitsizes">galoisOrbitSizes</a> : int vector
  }
  val <a href="#val-cyczero">cycZero</a> : cyc_val
  val <a href="#val-cycone">cycOne</a> : cyc_val
  val <a href="#val-cycfromrat">cycFromRat</a> : Rational.t -&gt; cyc_val
  val <a href="#val-cycrootofunity">cycRootOfUnity</a> : int * int -&gt; cyc_val
  val <a href="#val-cycadd">cycAdd</a> : cyc_val * cyc_val -&gt; cyc_val
  val <a href="#val-cycsub">cycSub</a> : cyc_val * cyc_val -&gt; cyc_val
  val <a href="#val-cycneg">cycNeg</a> : cyc_val -&gt; cyc_val
  val <a href="#val-cycmul">cycMul</a> : cyc_val * cyc_val -&gt; cyc_val
  val <a href="#val-cycscale">cycScale</a> : Rational.t * cyc_val -&gt; cyc_val
  val <a href="#val-cycconj">cycConj</a> : cyc_val -&gt; cyc_val
  val <a href="#val-cycgalois">cycGalois</a> : cyc_val * int -&gt; cyc_val
  val <a href="#val-cycequal">cycEqual</a> : cyc_val * cyc_val -&gt; bool
  val <a href="#val-cyctoratopt">cycToRatOpt</a> : cyc_val -&gt; Rational.t option
  val <a href="#val-cyctoalgclosure">cycToAlgClosure</a> : Rational.t AlgClosure.closure * cyc_val -&gt; Rational.t AlgClosure.closure * Rational.t AlgClosure.elt
  val <a href="#val-cyctostring">cycToString</a> : cyc_val -&gt; string
  val <a href="#val-dixonschneider">dixonSchneider</a> : budget -&gt; 'g RingCtx.group_ctx * 'g list -&gt; 'g t
  val <a href="#val-frompermgroupgens">fromPermGroupGens</a> : budget -&gt; Perm.t list -&gt; Perm.t t
  val <a href="#val-fromclasses">fromClasses</a> : budget -&gt; 'g RingCtx.group_ctx * 'g class_info vector * IntInf.int MatCtx.mat vector -&gt; 'g t
  val <a href="#val-grouporder">groupOrder</a> : 'g t -&gt; IntInf.int
  val <a href="#val-exponent">exponent</a> : 'g t -&gt; IntInf.int
  val <a href="#val-numclasses">numClasses</a> : 'g t -&gt; int
  val <a href="#val-classes">classes</a> : 'g t -&gt; 'g class_info vector
  val <a href="#val-irreducibles">irreducibles</a> : 'g t -&gt; char_elt vector
  val <a href="#val-degrees">degrees</a> : 'g t -&gt; (int * int) list
  val <a href="#val-classof">classOf</a> : 'g t * 'g -&gt; int
  val <a href="#val-verifyorthogonality">verifyOrthogonality</a> : 'g t -&gt; bool
  val <a href="#val-trivialchar">trivialChar</a> : 'g t -&gt; char_elt
  val <a href="#val-regularchar">regularChar</a> : 'g t -&gt; char_elt
  val <a href="#val-fromvalues">fromValues</a> : 'g t * cyc_val vector -&gt; char_elt
  val <a href="#val-values">values</a> : char_elt -&gt; cyc_val vector
  val <a href="#val-valueatclass">valueAtClass</a> : char_elt * int -&gt; cyc_val
  val <a href="#val-valueatelt">valueAtElt</a> : 'g t * char_elt * 'g -&gt; cyc_val
  val <a href="#val-degree">degree</a> : char_elt -&gt; Rational.t
  val <a href="#val-charadd">charAdd</a> : char_elt * char_elt -&gt; char_elt
  val <a href="#val-charsub">charSub</a> : char_elt * char_elt -&gt; char_elt
  val <a href="#val-charneg">charNeg</a> : char_elt -&gt; char_elt
  val <a href="#val-charscale">charScale</a> : Rational.t * char_elt -&gt; char_elt
  val <a href="#val-charconj">charConj</a> : char_elt -&gt; char_elt
  val <a href="#val-charequal">charEqual</a> : char_elt * char_elt -&gt; bool
  val <a href="#val-innerproduct">innerProduct</a> : 'g t * char_elt * char_elt -&gt; cyc_val
  val <a href="#val-norm">norm</a> : 'g t * char_elt -&gt; Rational.t
  val <a href="#val-isvirtualcharacter">isVirtualCharacter</a> : 'g t * char_elt -&gt; bool
  val <a href="#val-ischaracter">isCharacter</a> : 'g t * char_elt -&gt; bool
  val <a href="#val-isirreducible">isIrreducible</a> : 'g t * char_elt -&gt; bool
  val <a href="#val-islinear">isLinear</a> : 'g t * char_elt -&gt; bool
  val <a href="#val-decompose">decompose</a> : 'g t * char_elt -&gt; (int * IntInf.int) list
  val <a href="#val-tensorproduct">tensorProduct</a> : char_elt * char_elt -&gt; char_elt
  val <a href="#val-symmetrization">symmetrization</a> : 'g t * char_elt * int list -&gt; char_elt
  val <a href="#val-symmetricsquare">symmetricSquare</a> : 'g t * char_elt -&gt; char_elt
  val <a href="#val-alternatingsquare">alternatingSquare</a> : 'g t * char_elt -&gt; char_elt
  val <a href="#val-frobeniusschurindicator">frobeniusSchurIndicator</a> : 'g t * char_elt -&gt; int
  val <a href="#val-kernel">kernel</a> : 'g t * char_elt -&gt; int list
  val <a href="#val-center">center</a> : 'g t * char_elt -&gt; int list
  val <a href="#val-determinant">determinant</a> : 'g t * char_elt -&gt; char_elt
  val <a href="#val-galoisconjugate">galoisConjugate</a> : 'g t * char_elt * int -&gt; char_elt
  val <a href="#val-galoisconjugates">galoisConjugates</a> : 'g t * char_elt -&gt; char_elt list
  val <a href="#val-permcharacter">permCharacter</a> : 'g t * ('g -&gt; int) -&gt; char_elt
  val <a href="#val-induction">induction</a> : 'h t * 'g t * ('h -&gt; 'g) * char_elt -&gt; char_elt
  val <a href="#val-restriction">restriction</a> : 'g t * 'h t * ('h -&gt; 'g) * char_elt -&gt; char_elt
  val <a href="#val-inflation">inflation</a> : 'q t * 'g t * ('g -&gt; 'q) * char_elt -&gt; char_elt
  val <a href="#val-tabletostring">tableToString</a> : 'g t -&gt; string
  val <a href="#val-brauercharactertable">brauerCharacterTable</a> : budget -&gt; 'g t * IntInf.int * Random.gen -&gt; 'g brauer_table * Random.gen
  val <a href="#val-schurindex">schurIndex</a> : budget -&gt; 'g t * int -&gt; schur_info
  val <a href="#val-rationalcharactertable">rationalCharacterTable</a> : budget -&gt; 'g t -&gt; rational_char_table
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxAlgDim : int,
  maxGbDegree : int,
  maxGbPolys : int,
  maxGbOverlaps : int,
  maxResolutionDeg : int,
  maxCliffordDim : int,
  maxGroupOrder : int
}
```

Explicit algebra and representation budget matching [`NCALG_BUDGET.t`](../../ncalg/sig/NCALG_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxalgdim"></a>`maxAlgDim` | `int` |  |
| <a name="fld-budget.maxgbdegree"></a>`maxGbDegree` | `int` |  |
| <a name="fld-budget.maxgbpolys"></a>`maxGbPolys` | `int` |  |
| <a name="fld-budget.maxgboverlaps"></a>`maxGbOverlaps` | `int` |  |
| <a name="fld-budget.maxresolutiondeg"></a>`maxResolutionDeg` | `int` |  |
| <a name="fld-budget.maxclifforddim"></a>`maxCliffordDim` | `int` |  |
| <a name="fld-budget.maxgrouporder"></a>`maxGroupOrder` | `int` |  |

### <a name="type-cyc_val"></a>`cyc_val`

```sml
type cyc_val = {
  conductor : int,
  coeffs : Rational.t vector
}
```

Exact cyclotomic number in `Q(zeta_conductor)` reduced modulo the `conductor`\-th cyclotomic polynomial `Phi_conductor(x)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cyc_val.conductor"></a>`conductor` | `int` |  |
| <a name="fld-cyc_val.coeffs"></a>`coeffs` | `Rational.t vector` |  |

### <a name="type-class_info"></a>`class_info`

```sml
type 'g class_info = {
  index : int,
  rep : 'g,
  elemOrder : IntInf.int,
  classSize : IntInf.int,
  centralizerOrder : IntInf.int,
  powerMap : (int * int) list
}
```

Conjugacy class metadata carrying power maps for symmetrization and Frobenius-Schur indicators.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-class_info.index"></a>`index` | `int` |  |
| <a name="fld-class_info.rep"></a>`rep` | `'g` |  |
| <a name="fld-class_info.elemorder"></a>`elemOrder` | `IntInf.int` |  |
| <a name="fld-class_info.classsize"></a>`classSize` | `IntInf.int` |  |
| <a name="fld-class_info.centralizerorder"></a>`centralizerOrder` | `IntInf.int` |  |
| <a name="fld-class_info.powermap"></a>`powerMap` | `(int * int) list` |  |

### <a name="type-t"></a>`t`

```sml
type 'g t
```

Complete ordinary character table of a finite group `G`.

### <a name="type-char_elt"></a>`char_elt`

```sml
type char_elt
```

Class function (ordinary or virtual character) on `'g t` with exact [`cyc_val`](#type-cyc_val) class values.

### <a name="type-p_block"></a>`p_block`

```sml
type p_block = {
  blockId : int,
  defect : int,
  ordinaryIndices : int list,
  brauerIndices : int list
}
```

Modular `p`\-block partitioning ordinary and Brauer irreducibles.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-p_block.blockid"></a>`blockId` | `int` |  |
| <a name="fld-p_block.defect"></a>`defect` | `int` |  |
| <a name="fld-p_block.ordinaryindices"></a>`ordinaryIndices` | `int list` |  |
| <a name="fld-p_block.brauerindices"></a>`brauerIndices` | `int list` |  |

### <a name="type-brauer_table"></a>`brauer_table`

```sml
type 'g brauer_table = {
  prime : IntInf.int,
  pRegularClasses : int vector,
  irreducibles : char_elt vector,
  decompositionMatrix : IntMat.t,
  cartanMatrix : IntMat.t,
  blocks : p_block list
}
```

Complete `p`\-modular Brauer character table, decomposition matrix, Cartan matrix, and `p`\-blocks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-brauer_table.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-brauer_table.pregularclasses"></a>`pRegularClasses` | `int vector` |  |
| <a name="fld-brauer_table.irreducibles"></a>`irreducibles` | `char_elt vector` |  |
| <a name="fld-brauer_table.decompositionmatrix"></a>`decompositionMatrix` | `IntMat.t` |  |
| <a name="fld-brauer_table.cartanmatrix"></a>`cartanMatrix` | `IntMat.t` |  |
| <a name="fld-brauer_table.blocks"></a>`blocks` | `p_block list` |  |

### <a name="type-schur_info"></a>`schur_info`

```sml
type schur_info = {
  index : int,
  localIndices : (IntInf.int * int) list,
  realIndex : int
}
```

Rational Schur index `m_Q(chi)` together with local Hasse indices `m_p(chi)` and real index `m_R(chi)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-schur_info.index"></a>`index` | `int` |  |
| <a name="fld-schur_info.localindices"></a>`localIndices` | `(IntInf.int * int) list` |  |
| <a name="fld-schur_info.realindex"></a>`realIndex` | `int` |  |

### <a name="type-rational_char_table"></a>`rational_char_table`

```sml
type rational_char_table = {
  irreducibles : IntInf.int vector vector,
  schurIndices : int vector,
  galoisOrbitSizes : int vector
}
```

Rational character table formed by summing Galois orbits of ordinary irreducibles weighted by Schur indices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rational_char_table.irreducibles"></a>`irreducibles` | `IntInf.int vector vector` |  |
| <a name="fld-rational_char_table.schurindices"></a>`schurIndices` | `int vector` |  |
| <a name="fld-rational_char_table.galoisorbitsizes"></a>`galoisOrbitSizes` | `int vector` |  |

## Exact cyclotomic arithmetic

### <a name="val-cyczero"></a>`cycZero`

```sml
val cycZero : cyc_val
```

[`cycZero`](#val-cyczero) is the zero cyclotomic value `0`.

### <a name="val-cycone"></a>`cycOne`

```sml
val cycOne : cyc_val
```

[`cycOne`](#val-cycone) is the unit cyclotomic value `1`.

### <a name="val-cycfromrat"></a>`cycFromRat`

```sml
val cycFromRat : Rational.t -> cyc_val
```

`cycFromRat r` embeds exact rational `r` into `Q(zeta_1)`.

### <a name="val-cycrootofunity"></a>`cycRootOfUnity`

```sml
val cycRootOfUnity : int * int -> cyc_val
```

`cycRootOfUnity (m, k)` constructs the canonical `m`\-th root of unity `zeta_m^k` (`m >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m < 1`.

### <a name="val-cycadd"></a>`cycAdd`

```sml
val cycAdd : cyc_val * cyc_val -> cyc_val
```

`cycAdd (a, b)` computes `a + b` in a common minimal cyclotomic conductor.

### <a name="val-cycsub"></a>`cycSub`

```sml
val cycSub : cyc_val * cyc_val -> cyc_val
```

`cycSub (a, b)` computes `a - b`.

### <a name="val-cycneg"></a>`cycNeg`

```sml
val cycNeg : cyc_val -> cyc_val
```

`cycNeg a` computes `-a`.

### <a name="val-cycmul"></a>`cycMul`

```sml
val cycMul : cyc_val * cyc_val -> cyc_val
```

`cycMul (a, b)` computes `a * b`.

### <a name="val-cycscale"></a>`cycScale`

```sml
val cycScale : Rational.t * cyc_val -> cyc_val
```

`cycScale (r, a)` multiplies `a` by rational scalar `r`.

### <a name="val-cycconj"></a>`cycConj`

```sml
val cycConj : cyc_val -> cyc_val
```

`cycConj a` computes complex conjugation `zeta_m |-> zeta_m^-1`.

### <a name="val-cycgalois"></a>`cycGalois`

```sml
val cycGalois : cyc_val * int -> cyc_val
```

`cycGalois (a, k)` applies Galois automorphism `zeta_m |-> zeta_m^k` for `gcd(k, conductor a) = 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `gcd(k, conductor a) <> 1`.

### <a name="val-cycequal"></a>`cycEqual`

```sml
val cycEqual : cyc_val * cyc_val -> bool
```

`cycEqual (a, b)` tests exact equality `a = b` across possibly different conductors.

### <a name="val-cyctoratopt"></a>`cycToRatOpt`

```sml
val cycToRatOpt : cyc_val -> Rational.t option
```

`cycToRatOpt a` returns `SOME r` if `a` lies in `Q`, else `NONE`.

### <a name="val-cyctoalgclosure"></a>`cycToAlgClosure`

```sml
val cycToAlgClosure : Rational.t AlgClosure.closure * cyc_val -> Rational.t AlgClosure.closure * Rational.t AlgClosure.elt
```

`cycToAlgClosure (ac, a)` embeds `a` into rational algebraic closure `ac` over `Q`.

### <a name="val-cyctostring"></a>`cycToString`

```sml
val cycToString : cyc_val -> string
```

`cycToString a` formats `a` in canonical ASCII cyclotomic notation.

## Dixon-Schneider ordinary character table construction

### <a name="val-dixonschneider"></a>`dixonSchneider`

```sml
val dixonSchneider : budget -> 'g RingCtx.group_ctx * 'g list -> 'g t
```

`dixonSchneider bdg (gCtx, gens)` computes the ordinary character table of finite `<gens>` via Dixon-Schneider.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if group order exceeds `#maxGroupOrder bdg`.

**Equivalents** Magma V2.30 `CharacterTable`; GAP 4.12.1 `CharacterTable`.

### <a name="val-frompermgroupgens"></a>`fromPermGroupGens`

```sml
val fromPermGroupGens : budget -> Perm.t list -> Perm.t t
```

`fromPermGroupGens bdg gens` computes the ordinary character table of finite permutation group `<gens>`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

### <a name="val-fromclasses"></a>`fromClasses`

```sml
val fromClasses : budget -> 'g RingCtx.group_ctx * 'g class_info vector * IntInf.int MatCtx.mat vector -> 'g t
```

`fromClasses bdg (gCtx, classes, classMulMats)` runs Dixon-Schneider directly from precomputed classes and structure matrices.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-grouporder"></a>`groupOrder`

```sml
val groupOrder : 'g t -> IntInf.int
```

`groupOrder tbl` returns `|G|`.

### <a name="val-exponent"></a>`exponent`

```sml
val exponent : 'g t -> IntInf.int
```

`exponent tbl` returns the group exponent `exp(G)`.

### <a name="val-numclasses"></a>`numClasses`

```sml
val numClasses : 'g t -> int
```

`numClasses tbl` returns the number of conjugacy classes `k(G)`.

### <a name="val-classes"></a>`classes`

```sml
val classes : 'g t -> 'g class_info vector
```

`classes tbl` returns the conjugacy class metadata vector of `tbl`.

### <a name="val-irreducibles"></a>`irreducibles`

```sml
val irreducibles : 'g t -> char_elt vector
```

`irreducibles tbl` returns all irreducible ordinary characters `chi_0, ..., chi_{r-1}` sorted by degree.

### <a name="val-degrees"></a>`degrees`

```sml
val degrees : 'g t -> (int * int) list
```

`degrees tbl` returns the list of irreducible degrees with multiplicities `(deg, count)`.

**Equivalents** Magma V2.30 `CharacterDegrees`.

### <a name="val-classof"></a>`classOf`

```sml
val classOf : 'g t * 'g -> int
```

`classOf (tbl, g)` returns the 0-based conjugacy class index of group element `g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` does not belong to `tbl`.

### <a name="val-verifyorthogonality"></a>`verifyOrthogonality`

```sml
val verifyOrthogonality : 'g t -> bool
```

`verifyOrthogonality tbl` verifies row orthogonality, column orthogonality, and `sum chi_i(1)^2 = |G|`.

## Character ring operations

### <a name="val-trivialchar"></a>`trivialChar`

```sml
val trivialChar : 'g t -> char_elt
```

`trivialChar tbl` returns the principal trivial character `1_G`.

### <a name="val-regularchar"></a>`regularChar`

```sml
val regularChar : 'g t -> char_elt
```

`regularChar tbl` returns the regular character `rho_G` (`|G|` on class `0`, `0` elsewhere).

### <a name="val-fromvalues"></a>`fromValues`

```sml
val fromValues : 'g t * cyc_val vector -> char_elt
```

`fromValues (tbl, vals)` constructs a class function from [`cyc_val`](#type-cyc_val) values aligned with `classes tbl`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length vals <> numClasses tbl`.

### <a name="val-values"></a>`values`

```sml
val values : char_elt -> cyc_val vector
```

`values chi` returns the [`cyc_val`](#type-cyc_val) vector of class values of `chi`.

### <a name="val-valueatclass"></a>`valueAtClass`

```sml
val valueAtClass : char_elt * int -> cyc_val
```

`valueAtClass (chi, classIdx)` returns `chi(g_{classIdx})`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `classIdx` is out of range.

### <a name="val-valueatelt"></a>`valueAtElt`

```sml
val valueAtElt : 'g t * char_elt * 'g -> cyc_val
```

`valueAtElt (tbl, chi, g)` evaluates `chi(g)` in `tbl`.

### <a name="val-degree"></a>`degree`

```sml
val degree : char_elt -> Rational.t
```

`degree chi` returns the character degree `chi(1)` as a rational (integer for virtual characters).

### <a name="val-charadd"></a>`charAdd`

```sml
val charAdd : char_elt * char_elt -> char_elt
```

`charAdd (a, b)` computes pointwise sum `a + b`.

### <a name="val-charsub"></a>`charSub`

```sml
val charSub : char_elt * char_elt -> char_elt
```

`charSub (a, b)` computes pointwise difference `a - b`.

### <a name="val-charneg"></a>`charNeg`

```sml
val charNeg : char_elt -> char_elt
```

`charNeg a` computes `-a`.

### <a name="val-charscale"></a>`charScale`

```sml
val charScale : Rational.t * char_elt -> char_elt
```

`charScale (r, a)` scales `a` by rational scalar `r`.

### <a name="val-charconj"></a>`charConj`

```sml
val charConj : char_elt -> char_elt
```

`charConj a` returns the complex conjugate character `bar(a)`.

### <a name="val-charequal"></a>`charEqual`

```sml
val charEqual : char_elt * char_elt -> bool
```

`charEqual (a, b)` tests exact equality of class functions `a` and `b`.

### <a name="val-innerproduct"></a>`innerProduct`

```sml
val innerProduct : 'g t * char_elt * char_elt -> cyc_val
```

`innerProduct (tbl, a, b)` computes the exact Hermitian inner product `<a, b>_G`.

**Equivalents** Magma V2.30 `InnerProduct`.

### <a name="val-norm"></a>`norm`

```sml
val norm : 'g t * char_elt -> Rational.t
```

`norm (tbl, a)` computes `<a, a>_G` as a non-negative rational.

**Equivalents** Magma V2.30 `Norm`.

### <a name="val-isvirtualcharacter"></a>`isVirtualCharacter`

```sml
val isVirtualCharacter : 'g t * char_elt -> bool
```

`isVirtualCharacter (tbl, a)` returns `true` iff every irreducible inner product `<a, chi_i>` is an integer.

### <a name="val-ischaracter"></a>`isCharacter`

```sml
val isCharacter : 'g t * char_elt -> bool
```

`isCharacter (tbl, a)` returns `true` iff every `<a, chi_i>` is a non-negative integer and `a <> 0`.

**Equivalents** Magma V2.30 `IsCharacter`.

### <a name="val-isirreducible"></a>`isIrreducible`

```sml
val isIrreducible : 'g t * char_elt -> bool
```

`isIrreducible (tbl, a)` returns `true` iff `isCharacter (tbl, a)` and `norm (tbl, a) = 1`.

**Equivalents** Magma V2.30 `IsIrreducible`.

### <a name="val-islinear"></a>`isLinear`

```sml
val isLinear : 'g t * char_elt -> bool
```

`isLinear (tbl, a)` returns `true` iff `isIrreducible (tbl, a)` and `degree a = 1`.

**Equivalents** Magma V2.30 `IsLinear`.

### <a name="val-decompose"></a>`decompose`

```sml
val decompose : 'g t * char_elt -> (int * IntInf.int) list
```

`decompose (tbl, a)` returns exact `(irredIdx, multiplicity)` pairs for virtual character `a`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `a` is not a virtual character.

**Equivalents** Magma V2.30 `Decomposition`.

### <a name="val-tensorproduct"></a>`tensorProduct`

```sml
val tensorProduct : char_elt * char_elt -> char_elt
```

`tensorProduct (a, b)` returns the pointwise product `a * b`.

### <a name="val-symmetrization"></a>`symmetrization`

```sml
val symmetrization : 'g t * char_elt * int list -> char_elt
```

`symmetrization (tbl, a, partition)` computes the Schur-functor symmetrization of `a` by `partition`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `partition` is not a valid weakly decreasing positive partition.

**Equivalents** Magma V2.30 `Symmetrization`.

### <a name="val-symmetricsquare"></a>`symmetricSquare`

```sml
val symmetricSquare : 'g t * char_elt -> char_elt
```

`symmetricSquare (tbl, a)` returns `Sym^2(a)` (`(a(g)^2 + a(g^2)) / 2`).

### <a name="val-alternatingsquare"></a>`alternatingSquare`

```sml
val alternatingSquare : 'g t * char_elt -> char_elt
```

`alternatingSquare (tbl, a)` returns `Lambda^2(a)` (`(a(g)^2 - a(g^2)) / 2`).

### <a name="val-frobeniusschurindicator"></a>`frobeniusSchurIndicator`

```sml
val frobeniusSchurIndicator : 'g t * char_elt -> int
```

`frobeniusSchurIndicator (tbl, a)` returns `nu_2(a) = (1/|G|) * sum a(g^2)` in `{~1, 0, 1}` for irreducible `a`.

**Equivalents** Magma V2.30 `Indicator`.

### <a name="val-kernel"></a>`kernel`

```sml
val kernel : 'g t * char_elt -> int list
```

`kernel (tbl, a)` returns the sorted class indices where `a(g) = a(1)`.

**Equivalents** Magma V2.30 `Kernel`.

### <a name="val-center"></a>`center`

```sml
val center : 'g t * char_elt -> int list
```

`center (tbl, a)` returns the sorted class indices where `|a(g)| = a(1)` (scalar action).

**Equivalents** Magma V2.30 `Centre`.

### <a name="val-determinant"></a>`determinant`

```sml
val determinant : 'g t * char_elt -> char_elt
```

`determinant (tbl, a)` returns the linear determinant character `det(a)` of character `a`.

**Equivalents** Magma V2.30 `Determinant`.

### <a name="val-galoisconjugate"></a>`galoisConjugate`

```sml
val galoisConjugate : 'g t * char_elt * int -> char_elt
```

`galoisConjugate (tbl, a, k)` applies Galois automorphism `zeta_m |-> zeta_m^k` to all values of `a`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k` is not coprime to `exponent tbl`.

**Equivalents** Magma V2.30 `GaloisConjugate`.

### <a name="val-galoisconjugates"></a>`galoisConjugates`

```sml
val galoisConjugates : 'g t * char_elt -> char_elt list
```

`galoisConjugates (tbl, a)` returns all distinct Galois conjugates of `a` over `Q`.

### <a name="val-permcharacter"></a>`permCharacter`

```sml
val permCharacter : 'g t * ('g -> int) -> char_elt
```

`permCharacter (tbl, fixedCount)` forms the permutation character `g |-> fixedCount g`.

**Equivalents** Magma V2.30 `PermutationCharacter`.

### <a name="val-induction"></a>`induction`

```sml
val induction : 'h t * 'g t * ('h -> 'g) * char_elt -> char_elt
```

`induction (subTbl, grpTbl, embed, chi)` computes `Ind_H^G(chi)` along subgroup inclusion `embed : H -> G`.

**Equivalents** Magma V2.30 `Induction`.

### <a name="val-restriction"></a>`restriction`

```sml
val restriction : 'g t * 'h t * ('h -> 'g) * char_elt -> char_elt
```

`restriction (grpTbl, subTbl, embed, chi)` computes `Res_H^G(chi)` along subgroup inclusion `embed : H -> G`.

**Equivalents** Magma V2.30 `Restriction`.

### <a name="val-inflation"></a>`inflation`

```sml
val inflation : 'q t * 'g t * ('g -> 'q) * char_elt -> char_elt
```

`inflation (quotTbl, grpTbl, proj, chi)` pulls back `chi` on `G/N` along quotient homomorphism `proj : G -> G/N`.

**Equivalents** Magma V2.30 `LiftCharacter`.

### <a name="val-tabletostring"></a>`tableToString`

```sml
val tableToString : 'g t -> string
```

`tableToString tbl` renders `tbl` as a formatted ASCII table.

## Brauer characters, decomposition/Cartan matrices, p-blocks, Schur indices, and rational table

### <a name="val-brauercharactertable"></a>`brauerCharacterTable`

```sml
val brauerCharacterTable : budget -> 'g t * IntInf.int * Random.gen -> 'g brauer_table * Random.gen
```

`brauerCharacterTable bdg (tbl, p, rng)` computes the `p`\-modular Brauer table, decomposition matrix, Cartan matrix, and `p`\-blocks.

Uses MeatAxe over `F_{p^e}` on `p`\-regular classes and Conway-compatible Brauer eigenvalue lifts.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime or `Budget` if oversized.

**Equivalents** Magma V2.30 `BrauerCharacterTable`, `DecompositionMatrix`, `CartanMatrix`, `Blocks`.

### <a name="val-schurindex"></a>`schurIndex`

```sml
val schurIndex : budget -> 'g t * int -> schur_info
```

`schurIndex bdg (tbl, irredIdx)` computes the rational Schur index `m_Q(chi)` and local Hasse indices via Brauer-Witt reduction.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `irredIdx` is out of range.

**Equivalents** Magma V2.30 `SchurIndex`, `SchurIndices`.

### <a name="val-rationalcharactertable"></a>`rationalCharacterTable`

```sml
val rationalCharacterTable : budget -> 'g t -> rational_char_table
```

`rationalCharacterTable bdg tbl` computes the irreducible rational character table of `tbl`.

**Equivalents** Magma V2.30 `RationalCharacterTable`.

---

<sub>Generated by runedoc from lib/math/rep/char\_table\_sig.sml; do not edit.</sub>
