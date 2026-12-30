# signature MAGMA_ALG_CON

[Magma V2.30 Algebra Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ALG_CON**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/alg/magma\_alg\_con\_sig.sml](../../../../../lib/compat/magma/alg/magma_alg_con_sig.sml) |

## Synopsis

```sml
signature MAGMA_ALG_CON
structure MagmaAlgCon :> MAGMA_ALG_CON where type 'k alg = 'k StructConstAlg.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaAlgCon`](../str/MagmaAlgCon.md) | Typed Magma V2.30 structure-constant algebra compatibility facade (`H89`: `AlgCon`), dispatching directly to `StructConstAlg`. | [lib/compat/magma/alg/magma\_alg\_con.sml](../../../../../lib/compat/magma/alg/magma_alg_con.sml) |

Typed Magma V2.30 structure-constant algebra facade (`H89`: `AlgCon`),
wrapping [`STRUCT_CONST_ALG`](../../../math/ncalg/sig/STRUCT_CONST_ALG.md) over arbitrary runtime `'k RingCtx.field_ctx`.

**Equivalents** Magma V2.30 `H89` (`Structure Constant Algebras`), `Algebra`,
[`IsAssociative`](#val-isassociative), [`IsCommutative`](#val-iscommutative), [`IsLie`](#val-islie), [`IsJordan`](#val-isjordan), [`IsNilpotent`](#val-isnilpotent),
[`IsSolvable`](#val-issolvable), [`ChangeBasis`](#val-changebasis), [`PeirceDecomposition`](#val-peircedecomposition),
[`DirectSumDecomposition`](#val-directsumdecomposition), [`MinimalPolynomial`](#val-minimalpolynomial), [`CharacteristicPolynomial`](#val-characteristicpolynomial),
`hom`.

## Contents

[Types](#types) &middot;
[Construction and predicates](#construction-and-predicates) &middot;
[Arithmetic, basis change, Peirce, and homomorphisms](#arithmetic-basis-change-peirce-and-homomorphisms)

## Interface

<pre>
signature MAGMA_ALG_CON =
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
  type 'k <a href="#type-alg">alg</a>
  type 'k <a href="#type-peirce">peirce</a> = {
    <a href="#fld-peirce.idempotent">idempotent</a> : 'k vector,
    <a href="#fld-peirce.a00">a00</a> : 'k VecSpace.t,
    <a href="#fld-peirce.a01">a01</a> : 'k VecSpace.t,
    <a href="#fld-peirce.a10">a10</a> : 'k VecSpace.t,
    <a href="#fld-peirce.a11">a11</a> : 'k VecSpace.t,
    <a href="#fld-peirce.iscomplete">isComplete</a> : bool
  }
  val <a href="#val-algebradense">AlgebraDense</a> : budget -&gt; 'k RingCtx.field_ctx * 'k vector vector vector -&gt; 'k alg
  val <a href="#val-algebrasparse">AlgebraSparse</a> : budget -&gt; 'k RingCtx.field_ctx * int * (int * int * int * 'k) list -&gt; 'k alg
  val <a href="#val-dimension">Dimension</a> : 'k alg -&gt; int
  val <a href="#val-isassociative">IsAssociative</a> : 'k alg -&gt; bool
  val <a href="#val-iscommutative">IsCommutative</a> : 'k alg -&gt; bool
  val <a href="#val-islie">IsLie</a> : 'k alg -&gt; bool
  val <a href="#val-isjordan">IsJordan</a> : 'k alg -&gt; bool
  val <a href="#val-isalternative">IsAlternative</a> : 'k alg -&gt; bool
  val <a href="#val-isnilpotent">IsNilpotent</a> : 'k alg -&gt; bool
  val <a href="#val-issolvable">IsSolvable</a> : 'k alg -&gt; bool
  val <a href="#val-mul">Mul</a> : 'k alg * 'k vector * 'k vector -&gt; 'k vector
  val <a href="#val-minimalpolynomial">MinimalPolynomial</a> : 'k alg * 'k vector -&gt; 'k PolyCtx.poly
  val <a href="#val-characteristicpolynomial">CharacteristicPolynomial</a> : 'k alg * 'k vector -&gt; 'k PolyCtx.poly
  val <a href="#val-changebasis">ChangeBasis</a> : 'k alg * 'k MatCtx.mat -&gt; 'k alg
  val <a href="#val-peircedecomposition">PeirceDecomposition</a> : 'k alg * 'k vector -&gt; 'k peirce
  val <a href="#val-directsumdecomposition">DirectSumDecomposition</a> :
      ('k PolyCtx.poly -&gt; ('k PolyCtx.poly * int) list) -&gt; 'k alg -&gt; 'k alg list * 'k MatCtx.mat list
  val <a href="#val-hom">Hom</a> : 'k alg * 'k alg * 'k vector list -&gt; ('k vector, 'k vector) MathMap.hom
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

Explicit algebra resource budget matching [`NCALG_BUDGET.t`](../../../math/ncalg/sig/NCALG_BUDGET.md#type-t).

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

### <a name="type-alg"></a>`alg`

```sml
type 'k alg
```

Structure-constant algebra handle ([`STRUCT_CONST_ALG.t`](../../../math/ncalg/sig/STRUCT_CONST_ALG.md#type-t), refined via `where type`).

### <a name="type-peirce"></a>`peirce`

```sml
type 'k peirce = {
  idempotent : 'k vector,
  a00 : 'k VecSpace.t,
  a01 : 'k VecSpace.t,
  a10 : 'k VecSpace.t,
  a11 : 'k VecSpace.t,
  isComplete : bool
}
```

Peirce decomposition record matching [`STRUCT_CONST_ALG.peirce_decomp`](../../../math/ncalg/sig/STRUCT_CONST_ALG.md#type-peirce_decomp).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-peirce.idempotent"></a>`idempotent` | `'k vector` |  |
| <a name="fld-peirce.a00"></a>`a00` | `'k VecSpace.t` |  |
| <a name="fld-peirce.a01"></a>`a01` | `'k VecSpace.t` |  |
| <a name="fld-peirce.a10"></a>`a10` | `'k VecSpace.t` |  |
| <a name="fld-peirce.a11"></a>`a11` | `'k VecSpace.t` |  |
| <a name="fld-peirce.iscomplete"></a>`isComplete` | `bool` |  |

## Construction and predicates

### <a name="val-algebradense"></a>`AlgebraDense`

```sml
val AlgebraDense : budget -> 'k RingCtx.field_ctx * 'k vector vector vector -> 'k alg
```

`AlgebraDense bdg (ctx, table)` constructs a dense structure-constant algebra.

**Equivalents** Magma V2.30 `Algebra<K, n | Q>`.

### <a name="val-algebrasparse"></a>`AlgebraSparse`

```sml
val AlgebraSparse : budget -> 'k RingCtx.field_ctx * int * (int * int * int * 'k) list -> 'k alg
```

`AlgebraSparse bdg (ctx, dim, entries)` constructs a sparse structure-constant algebra from `(i, j, k, c)` entries.

**Equivalents** Magma V2.30 `Algebra<K, n | Q>` (sparse).

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : 'k alg -> int
```

`Dimension a` returns the dimension of `a`.

### <a name="val-isassociative"></a>`IsAssociative`

```sml
val IsAssociative : 'k alg -> bool
```

`IsAssociative a` tests associativity of `a`.

### <a name="val-iscommutative"></a>`IsCommutative`

```sml
val IsCommutative : 'k alg -> bool
```

`IsCommutative a` tests commutativity of `a`.

### <a name="val-islie"></a>`IsLie`

```sml
val IsLie : 'k alg -> bool
```

`IsLie a` tests Lie algebra axioms on `a`.

### <a name="val-isjordan"></a>`IsJordan`

```sml
val IsJordan : 'k alg -> bool
```

`IsJordan a` tests Jordan algebra axioms on `a`.

### <a name="val-isalternative"></a>`IsAlternative`

```sml
val IsAlternative : 'k alg -> bool
```

`IsAlternative a` tests alternative identities on `a`.

### <a name="val-isnilpotent"></a>`IsNilpotent`

```sml
val IsNilpotent : 'k alg -> bool
```

`IsNilpotent a` tests nilpotency of `a`.

### <a name="val-issolvable"></a>`IsSolvable`

```sml
val IsSolvable : 'k alg -> bool
```

`IsSolvable a` tests solvability of `a`.

## Arithmetic, basis change, Peirce, and homomorphisms

### <a name="val-mul"></a>`Mul`

```sml
val Mul : 'k alg * 'k vector * 'k vector -> 'k vector
```

`Mul (a, x, y)` multiplies coordinate vectors `x` and `y` in `a`.

### <a name="val-minimalpolynomial"></a>`MinimalPolynomial`

```sml
val MinimalPolynomial : 'k alg * 'k vector -> 'k PolyCtx.poly
```

`MinimalPolynomial (a, x)` computes the minimal polynomial of `x` in `a`.

### <a name="val-characteristicpolynomial"></a>`CharacteristicPolynomial`

```sml
val CharacteristicPolynomial : 'k alg * 'k vector -> 'k PolyCtx.poly
```

`CharacteristicPolynomial (a, x)` computes the regular characteristic polynomial of `x` in `a`.

### <a name="val-changebasis"></a>`ChangeBasis`

```sml
val ChangeBasis : 'k alg * 'k MatCtx.mat -> 'k alg
```

`ChangeBasis (a, basisMat)` rewrites `a` in the new basis given by rows of `basisMat`.

### <a name="val-peircedecomposition"></a>`PeirceDecomposition`

```sml
val PeirceDecomposition : 'k alg * 'k vector -> 'k peirce
```

`PeirceDecomposition (a, e)` computes the Peirce subspaces of `a` relative to idempotent `e`.

### <a name="val-directsumdecomposition"></a>`DirectSumDecomposition`

```sml
val DirectSumDecomposition :
    ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) -> 'k alg -> 'k alg list * 'k MatCtx.mat list
```

`DirectSumDecomposition factorPoly a` returns `(summands, basisMatrices)` decomposing `a`.

### <a name="val-hom"></a>`Hom`

```sml
val Hom : 'k alg * 'k alg * 'k vector list -> ('k vector, 'k vector) MathMap.hom
```

`Hom (src, dst, images)` validates and builds an algebra homomorphism `src -> dst`.

---

<sub>Generated by runedoc from lib/compat/magma/alg/magma\_alg\_con\_sig.sml; do not edit.</sub>
