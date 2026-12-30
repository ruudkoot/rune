# signature MAGMA_CARTAN

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_CARTAN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/lie/magma\_cartan\_sig.sml](../../../../../lib/compat/magma/lie/magma_cartan_sig.sml) |

## Synopsis

```sml
signature MAGMA_CARTAN
structure MagmaCartan :> MAGMA_CARTAN where type cartan = Cartan.t and type cartan_name = Cartan.cartan_name
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaCartan`](../str/MagmaCartan.md) | Typed Magma V2.30 Coxeter system compatibility facade (`H105`: [`MagmaCartan`](../str/MagmaCartan.md)), dispatching directly to `Cartan`. | [lib/compat/magma/lie/magma\_cartan.sml](../../../../../lib/compat/magma/lie/magma_cartan.sml) |

Typed Magma V2.30 Coxeter system compatibility facade (`H105`: [`MagmaCartan`](../str/MagmaCartan.md)),
wrapping [`CARTAN`](../../../math/lie/sig/CARTAN.md) for Cartan names, matrices, Coxeter graphs, Dynkin diagrams,
exponents, Coxeter numbers, and highest roots.

**Equivalents** Magma V2.30 `H105` (`Coxeter Systems`), [`CartanName`](#val-cartanname),
[`CartanMatrix`](#val-cartanmatrix), [`CoxeterMatrix`](#val-coxetermatrix), [`CoxeterGraph`](#val-coxetergraph), [`DynkinDiagram`](#val-dynkindiagram),
[`IsCartanMatrix`](#val-iscartanmatrix), [`IsCoxeterMatrix`](#val-iscoxetermatrix), [`IsCrystallographic`](#val-iscrystallographic), [`IsFinite`](#val-isfinite),
[`IsAffine`](#val-isaffine), [`IsIrreducible`](#val-isirreducible), [`IsSimplyLaced`](#val-issimplylaced), [`CoxeterNumber`](#val-coxeternumber),
[`DualCoxeterNumber`](#val-dualcoxeternumber), [`Exponents`](#val-exponents), [`FundamentalDegrees`](#val-fundamentaldegrees), [`HighestRoot`](#val-highestroot),
[`CoxeterGroupOrder`](#val-coxetergrouporder).

## Contents

[Types](#types) &middot;
[Construction, matrices, diagrams, and classification](#construction-matrices-diagrams-and-classification)

## Interface

<pre>
signature MAGMA_CARTAN =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxliedim">maxLieDim</a> : int,
    <a href="#fld-budget.maxroots">maxRoots</a> : int,
    <a href="#fld-budget.maxweylorder">maxWeylOrder</a> : int,
    <a href="#fld-budget.maxpbwdegree">maxPbwDegree</a> : int,
    <a href="#fld-budget.maxweightdim">maxWeightDim</a> : int,
    <a href="#fld-budget.maxkllength">maxKlLength</a> : int,
    <a href="#fld-budget.maxkmheight">maxKmHeight</a> : int
  }
  type <a href="#type-cartan">cartan</a>
  type <a href="#type-cartan_name">cartan_name</a>
  type <a href="#type-coxeter_graph">coxeter_graph</a> = {
    <a href="#fld-coxeter_graph.rank">rank</a> : int,
    <a href="#fld-coxeter_graph.edges">edges</a> : {src : int, dst : int, weight : int} list
  }
  type <a href="#type-dynkin_diagram">dynkin_diagram</a> = {
    <a href="#fld-dynkin_diagram.rank">rank</a> : int,
    <a href="#fld-dynkin_diagram.edges">edges</a> : {src : int, dst : int, multiplicity : int} list
  }
  val <a href="#val-defaultbudget">DefaultBudget</a> : budget
  val <a href="#val-cartansystem">CartanSystem</a> : string -&gt; cartan
  val <a href="#val-cartanname">CartanName</a> : cartan -&gt; string
  val <a href="#val-parsecartanname">ParseCartanName</a> : string -&gt; cartan_name
  val <a href="#val-cartanmatrix">CartanMatrix</a> : string -&gt; IntMat.t
  val <a href="#val-cartanmatrixof">CartanMatrixOf</a> : cartan -&gt; IntMat.t
  val <a href="#val-coxetermatrix">CoxeterMatrix</a> : string -&gt; IntMat.t
  val <a href="#val-coxetermatrixof">CoxeterMatrixOf</a> : cartan -&gt; IntMat.t
  val <a href="#val-coxetergraph">CoxeterGraph</a> : cartan -&gt; coxeter_graph
  val <a href="#val-dynkindiagram">DynkinDiagram</a> : cartan -&gt; dynkin_diagram
  val <a href="#val-fromcartanmatrix">FromCartanMatrix</a> : IntMat.t -&gt; cartan
  val <a href="#val-fromcoxetermatrix">FromCoxeterMatrix</a> : IntMat.t -&gt; cartan
  val <a href="#val-iscartanmatrix">IsCartanMatrix</a> : IntMat.t -&gt; bool
  val <a href="#val-iscoxetermatrix">IsCoxeterMatrix</a> : IntMat.t -&gt; bool
  val <a href="#val-iscrystallographic">IsCrystallographic</a> : cartan -&gt; bool
  val <a href="#val-isfinite">IsFinite</a> : cartan -&gt; bool
  val <a href="#val-isaffine">IsAffine</a> : cartan -&gt; bool
  val <a href="#val-isirreducible">IsIrreducible</a> : cartan -&gt; bool
  val <a href="#val-issimplylaced">IsSimplyLaced</a> : cartan -&gt; bool
  val <a href="#val-rank">Rank</a> : cartan -&gt; int
  val <a href="#val-coxeternumber">CoxeterNumber</a> : cartan -&gt; int
  val <a href="#val-dualcoxeternumber">DualCoxeterNumber</a> : cartan -&gt; int
  val <a href="#val-exponents">Exponents</a> : cartan -&gt; int list
  val <a href="#val-fundamentaldegrees">FundamentalDegrees</a> : cartan -&gt; int list
  val <a href="#val-highestroot">HighestRoot</a> : cartan -&gt; IntInf.int vector
  val <a href="#val-highestshortroot">HighestShortRoot</a> : cartan -&gt; IntInf.int vector
  val <a href="#val-coxetergrouporder">CoxeterGroupOrder</a> : cartan -&gt; IntInf.int
  val <a href="#val-directsum">DirectSum</a> : cartan * cartan -&gt; cartan
  val <a href="#val-dual">Dual</a> : cartan -&gt; cartan
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxLieDim : int,
  maxRoots : int,
  maxWeylOrder : int,
  maxPbwDegree : int,
  maxWeightDim : int,
  maxKlLength : int,
  maxKmHeight : int
}
```

Explicit Lie-theory resource budget matching [`LIE_BUDGET.t`](../../../math/lie/sig/LIE_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxliedim"></a>`maxLieDim` | `int` |  |
| <a name="fld-budget.maxroots"></a>`maxRoots` | `int` |  |
| <a name="fld-budget.maxweylorder"></a>`maxWeylOrder` | `int` |  |
| <a name="fld-budget.maxpbwdegree"></a>`maxPbwDegree` | `int` |  |
| <a name="fld-budget.maxweightdim"></a>`maxWeightDim` | `int` |  |
| <a name="fld-budget.maxkllength"></a>`maxKlLength` | `int` |  |
| <a name="fld-budget.maxkmheight"></a>`maxKmHeight` | `int` |  |

### <a name="type-cartan"></a>`cartan`

```sml
type cartan
```

Coxeter/Cartan system handle ([`CARTAN.t`](../../../math/lie/sig/CARTAN.md#type-t), refined via `where type`).

### <a name="type-cartan_name"></a>`cartan_name`

```sml
type cartan_name
```

Canonical Cartan name handle ([`CARTAN.cartan_name`](../../../math/lie/sig/CARTAN.md#type-cartan_name), refined via `where type`).

### <a name="type-coxeter_graph"></a>`coxeter_graph`

```sml
type coxeter_graph = {
  rank : int,
  edges : {src : int, dst : int, weight : int} list
}
```

Coxeter graph descriptor matching [`CARTAN.coxeter_graph`](../../../math/lie/sig/CARTAN.md#type-coxeter_graph).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coxeter_graph.rank"></a>`rank` | `int` |  |
| <a name="fld-coxeter_graph.edges"></a>`edges` | `{src : int, dst : int, weight : int} list` |  |

### <a name="type-dynkin_diagram"></a>`dynkin_diagram`

```sml
type dynkin_diagram = {
  rank : int,
  edges : {src : int, dst : int, multiplicity : int} list
}
```

Dynkin diagram descriptor matching [`CARTAN.dynkin_diagram`](../../../math/lie/sig/CARTAN.md#type-dynkin_diagram).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dynkin_diagram.rank"></a>`rank` | `int` |  |
| <a name="fld-dynkin_diagram.edges"></a>`edges` | `{src : int, dst : int, multiplicity : int} list` |  |

### <a name="val-defaultbudget"></a>`DefaultBudget`

```sml
val DefaultBudget : budget
```

Default Lie-theory resource budget.

## Construction, matrices, diagrams, and classification

### <a name="val-cartansystem"></a>`CartanSystem`

```sml
val CartanSystem : string -> cartan
```

`CartanSystem name` parses Cartan name `name` and builds its [`CARTAN.t`](../../../math/lie/sig/CARTAN.md#type-t) descriptor.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `name` is invalid.

### <a name="val-cartanname"></a>`CartanName`

```sml
val CartanName : cartan -> string
```

`CartanName c` formats the canonical Cartan name string of `c`.

**Equivalents** Magma V2.30 [`CartanName`](#val-cartanname).

### <a name="val-parsecartanname"></a>`ParseCartanName`

```sml
val ParseCartanName : string -> cartan_name
```

`ParseCartanName text` parses `text` into a canonical [`CARTAN.cartan_name`](../../../math/lie/sig/CARTAN.md#type-cartan_name).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on malformed names.

### <a name="val-cartanmatrix"></a>`CartanMatrix`

```sml
val CartanMatrix : string -> IntMat.t
```

`CartanMatrix name` returns the generalized Cartan matrix for Cartan name `name`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `name` is invalid or non-crystallographic.

**Equivalents** Magma V2.30 [`CartanMatrix`](#val-cartanmatrix).

### <a name="val-cartanmatrixof"></a>`CartanMatrixOf`

```sml
val CartanMatrixOf : cartan -> IntMat.t
```

`CartanMatrixOf c` returns the Cartan matrix of crystallographic `c`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is non-crystallographic.

### <a name="val-coxetermatrix"></a>`CoxeterMatrix`

```sml
val CoxeterMatrix : string -> IntMat.t
```

`CoxeterMatrix name` returns the symmetric Coxeter matrix for `name` (`0` encodes infinity).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `name` is invalid.

**Equivalents** Magma V2.30 [`CoxeterMatrix`](#val-coxetermatrix).

### <a name="val-coxetermatrixof"></a>`CoxeterMatrixOf`

```sml
val CoxeterMatrixOf : cartan -> IntMat.t
```

`CoxeterMatrixOf c` returns the symmetric Coxeter matrix of `c`.

### <a name="val-coxetergraph"></a>`CoxeterGraph`

```sml
val CoxeterGraph : cartan -> coxeter_graph
```

`CoxeterGraph c` returns the undirected Coxeter graph of `c`.

**Equivalents** Magma V2.30 [`CoxeterGraph`](#val-coxetergraph).

### <a name="val-dynkindiagram"></a>`DynkinDiagram`

```sml
val DynkinDiagram : cartan -> dynkin_diagram
```

`DynkinDiagram c` returns the directed Dynkin diagram of crystallographic `c`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is non-crystallographic.

**Equivalents** Magma V2.30 [`DynkinDiagram`](#val-dynkindiagram).

### <a name="val-fromcartanmatrix"></a>`FromCartanMatrix`

```sml
val FromCartanMatrix : IntMat.t -> cartan
```

`FromCartanMatrix mat` constructs a system from generalized Cartan matrix `mat`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `mat` is not a valid Cartan matrix.

### <a name="val-fromcoxetermatrix"></a>`FromCoxeterMatrix`

```sml
val FromCoxeterMatrix : IntMat.t -> cartan
```

`FromCoxeterMatrix mat` constructs a system from Coxeter matrix `mat`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `mat` is not a valid Coxeter matrix.

### <a name="val-iscartanmatrix"></a>`IsCartanMatrix`

```sml
val IsCartanMatrix : IntMat.t -> bool
```

`IsCartanMatrix mat` tests whether `mat` is a valid generalized Cartan matrix.

### <a name="val-iscoxetermatrix"></a>`IsCoxeterMatrix`

```sml
val IsCoxeterMatrix : IntMat.t -> bool
```

`IsCoxeterMatrix mat` tests whether `mat` is a valid symmetric Coxeter matrix.

### <a name="val-iscrystallographic"></a>`IsCrystallographic`

```sml
val IsCrystallographic : cartan -> bool
```

`IsCrystallographic c` tests whether `c` is crystallographic.

### <a name="val-isfinite"></a>`IsFinite`

```sml
val IsFinite : cartan -> bool
```

`IsFinite c` tests whether `c` is finite.

### <a name="val-isaffine"></a>`IsAffine`

```sml
val IsAffine : cartan -> bool
```

`IsAffine c` tests whether `c` is affine.

### <a name="val-isirreducible"></a>`IsIrreducible`

```sml
val IsIrreducible : cartan -> bool
```

`IsIrreducible c` tests whether `c` is irreducible.

### <a name="val-issimplylaced"></a>`IsSimplyLaced`

```sml
val IsSimplyLaced : cartan -> bool
```

`IsSimplyLaced c` tests whether `c` is simply laced.

### <a name="val-rank"></a>`Rank`

```sml
val Rank : cartan -> int
```

`Rank c` returns the rank of `c`.

### <a name="val-coxeternumber"></a>`CoxeterNumber`

```sml
val CoxeterNumber : cartan -> int
```

`CoxeterNumber c` returns the Coxeter number `h` of irreducible finite `c`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is reducible or infinite.

### <a name="val-dualcoxeternumber"></a>`DualCoxeterNumber`

```sml
val DualCoxeterNumber : cartan -> int
```

`DualCoxeterNumber c` returns the dual Coxeter number `h^v` of irreducible finite crystallographic `c`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if undefined.

### <a name="val-exponents"></a>`Exponents`

```sml
val Exponents : cartan -> int list
```

`Exponents c` returns the sorted Coxeter exponents of finite `c`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is infinite.

### <a name="val-fundamentaldegrees"></a>`FundamentalDegrees`

```sml
val FundamentalDegrees : cartan -> int list
```

`FundamentalDegrees c` returns fundamental invariant degrees `[e_1 + 1, ..., e_r + 1]` of finite `c`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is infinite.

### <a name="val-highestroot"></a>`HighestRoot`

```sml
val HighestRoot : cartan -> IntInf.int vector
```

`HighestRoot c` returns simple-root coordinates of the highest root of irreducible finite crystallographic `c`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if undefined.

### <a name="val-highestshortroot"></a>`HighestShortRoot`

```sml
val HighestShortRoot : cartan -> IntInf.int vector
```

`HighestShortRoot c` returns simple-root coordinates of the highest short root of irreducible finite crystallographic `c`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if undefined.

### <a name="val-coxetergrouporder"></a>`CoxeterGroupOrder`

```sml
val CoxeterGroupOrder : cartan -> IntInf.int
```

`CoxeterGroupOrder c` returns `|W|` for finite `c`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is infinite.

### <a name="val-directsum"></a>`DirectSum`

```sml
val DirectSum : cartan * cartan -> cartan
```

`DirectSum (c1, c2)` forms the orthogonal direct sum of `c1` and `c2`.

### <a name="val-dual"></a>`Dual`

```sml
val Dual : cartan -> cartan
```

`Dual c` returns the dual system of `c`.

---

<sub>Generated by runedoc from lib/compat/magma/lie/magma\_cartan\_sig.sml; do not edit.</sub>
