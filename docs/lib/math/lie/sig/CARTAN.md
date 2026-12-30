# signature CARTAN

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; **CARTAN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 50 of 50 entries documented |
| Tests | not listed |
| Source | [lib/math/lie/cartan\_sig.sml](../../../../../lib/math/lie/cartan_sig.sml) |

## Synopsis

```sml
signature CARTAN
structure Cartan :> CARTAN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Cartan`](../str/Cartan.md) | Coxeter systems, Cartan matrices, Coxeter matrices, Coxeter graphs, and Dynkin diagrams (`H105`). | [lib/math/lie/cartan.sml](../../../../../lib/math/lie/cartan.sml) |

Coxeter systems, Cartan matrices, Coxeter matrices, Coxeter graphs, and
Dynkin diagrams (`H105`).

Parses and canonicalizes finite crystallographic (`A_n..G_2`),
non-crystallographic (`H_3`, `H_4`, `I_2(m)`), affine (`A_n~..G_2~`),
twisted, non-reduced (`BC_n`), and direct-sum Cartan names, and computes
fundamental/highest roots, Coxeter numbers, exponents, and diagram
automorphisms.

**Equivalents** Magma V2.30 `H105` (`Coxeter Systems`), `CartanName`,
`CartanMatrix`, `CoxeterMatrix`, `CoxeterGraph`, `DynkinDiagram`,
`IsCartanMatrix`, `IsCoxeterMatrix`, `IsCrystallographic`, `IsFinite`,
`IsAffine`, `IsIrreducible`, `IsSimplyLaced`, `CoxeterNumber`,
`DualCoxeterNumber`, `Exponents`, `FundamentalDegrees`, `HighestRoot`;
GAP 4.12.1 `CartanMatrix`; SymPy `CartanType`.

## Contents

[Types](#types) &middot;
[Parsing, formatting, and construction](#parsing-formatting-and-construction) &middot;
[Matrices, diagrams, and structural validation](#matrices-diagrams-and-structural-validation) &middot;
[Classification predicates and invariants](#classification-predicates-and-invariants)

## Interface

<pre>
signature CARTAN =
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
  datatype <a href="#type-family">family</a> =
      <a href="#con-a">A</a>
    | <a href="#con-b">B</a>
    | <a href="#con-c">C</a>
    | <a href="#con-d">D</a>
    | <a href="#con-e">E</a>
    | <a href="#con-f">F</a>
    | <a href="#con-g">G</a>
    | <a href="#con-h">H</a>
    | <a href="#con-i">I</a>
    | <a href="#con-bc">BC</a>
    | <a href="#con-t">T</a>
  datatype <a href="#type-kind">kind</a> =
      <a href="#con-finite">Finite</a>
    | <a href="#con-affine">Affine</a>
    | <a href="#con-indefinite">Indefinite</a>
  type <a href="#type-component">component</a> = {
    <a href="#fld-component.family">family</a> : family,
    <a href="#fld-component.rank">rank</a> : int,
    <a href="#fld-component.twist">twist</a> : int,
    <a href="#fld-component.isaffine">isAffine</a> : bool,
    <a href="#fld-component.dihedralorder">dihedralOrder</a> : int option
  }
  type <a href="#type-cartan_name">cartan_name</a> = component list
  type <a href="#type-coxeter_edge">coxeter_edge</a> = {
    <a href="#fld-coxeter_edge.src">src</a> : int,
    <a href="#fld-coxeter_edge.dst">dst</a> : int,
    <a href="#fld-coxeter_edge.weight">weight</a> : int
  }
  type <a href="#type-coxeter_graph">coxeter_graph</a> = {
    <a href="#fld-coxeter_graph.rank">rank</a> : int,
    <a href="#fld-coxeter_graph.edges">edges</a> : coxeter_edge list
  }
  type <a href="#type-dynkin_edge">dynkin_edge</a> = {
    <a href="#fld-dynkin_edge.src">src</a> : int,
    <a href="#fld-dynkin_edge.dst">dst</a> : int,
    <a href="#fld-dynkin_edge.multiplicity">multiplicity</a> : int
  }
  type <a href="#type-dynkin_diagram">dynkin_diagram</a> = {
    <a href="#fld-dynkin_diagram.rank">rank</a> : int,
    <a href="#fld-dynkin_diagram.edges">edges</a> : dynkin_edge list
  }
  type <a href="#type-t">t</a>
  val <a href="#val-parsename">parseName</a> : string -&gt; cartan_name
  val <a href="#val-formatname">formatName</a> : cartan_name -&gt; string
  val <a href="#val-canonicalizename">canonicalizeName</a> : cartan_name -&gt; cartan_name
  val <a href="#val-fromname">fromName</a> : cartan_name -&gt; t
  val <a href="#val-fromnamestring">fromNameString</a> : string -&gt; t
  val <a href="#val-fromcartanmatrix">fromCartanMatrix</a> : IntMat.t -&gt; t
  val <a href="#val-fromcoxetermatrix">fromCoxeterMatrix</a> : IntMat.t -&gt; t
  val <a href="#val-fromcoxetergraph">fromCoxeterGraph</a> : coxeter_graph -&gt; t
  val <a href="#val-fromdynkindiagram">fromDynkinDiagram</a> : dynkin_diagram -&gt; t
  val <a href="#val-directsum">directSum</a> : t * t -&gt; t
  val <a href="#val-irreduciblecomponents">irreducibleComponents</a> : t -&gt; t list
  val <a href="#val-dual">dual</a> : t -&gt; t
  val <a href="#val-rank">rank</a> : t -&gt; int
  val <a href="#val-name">name</a> : t -&gt; cartan_name
  val <a href="#val-cartanmatrixopt">cartanMatrixOpt</a> : t -&gt; IntMat.t option
  val <a href="#val-cartanmatrix">cartanMatrix</a> : t -&gt; IntMat.t
  val <a href="#val-symmetrizeropt">symmetrizerOpt</a> : t -&gt; IntInf.int vector option
  val <a href="#val-coxetermatrix">coxeterMatrix</a> : t -&gt; IntMat.t
  val <a href="#val-coxetergraph">coxeterGraph</a> : t -&gt; coxeter_graph
  val <a href="#val-dynkindiagramopt">dynkinDiagramOpt</a> : t -&gt; dynkin_diagram option
  val <a href="#val-cartantocoxetermatrix">cartanToCoxeterMatrix</a> : IntMat.t -&gt; IntMat.t
  val <a href="#val-iscartanmatrix">isCartanMatrix</a> : IntMat.t -&gt; bool
  val <a href="#val-iscoxetermatrix">isCoxeterMatrix</a> : IntMat.t -&gt; bool
  val <a href="#val-kindof">kindOf</a> : t -&gt; kind
  val <a href="#val-isfinite">isFinite</a> : t -&gt; bool
  val <a href="#val-isaffine">isAffine</a> : t -&gt; bool
  val <a href="#val-iscrystallographic">isCrystallographic</a> : t -&gt; bool
  val <a href="#val-issimplylaced">isSimplyLaced</a> : t -&gt; bool
  val <a href="#val-isirreducible">isIrreducible</a> : t -&gt; bool
  val <a href="#val-isreduced">isReduced</a> : t -&gt; bool
  val <a href="#val-coxeternumberopt">coxeterNumberOpt</a> : t -&gt; int option
  val <a href="#val-dualcoxeternumberopt">dualCoxeterNumberOpt</a> : t -&gt; int option
  val <a href="#val-exponentsopt">exponentsOpt</a> : t -&gt; int list option
  val <a href="#val-fundamentaldegrees">fundamentalDegrees</a> : t -&gt; int list
  val <a href="#val-fundamentalroots">fundamentalRoots</a> : t -&gt; IntInf.int vector vector
  val <a href="#val-highestrootopt">highestRootOpt</a> : t -&gt; IntInf.int vector option
  val <a href="#val-highestshortrootopt">highestShortRootOpt</a> : t -&gt; IntInf.int vector option
  val <a href="#val-weylorderopt">weylOrderOpt</a> : t -&gt; IntInf.int option
  val <a href="#val-numpositiverootsopt">numPositiveRootsOpt</a> : t -&gt; int option
  val <a href="#val-diagramautomorphisms">diagramAutomorphisms</a> : t -&gt; Perm.t list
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

Explicit Lie-theory resource budget matching [`LIE_BUDGET.t`](../sig/LIE_BUDGET.md#type-t).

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

### <a name="type-family"></a>`family`

```sml
datatype family =
    A
  | B
  | C
  | D
  | E
  | F
  | G
  | H
  | I
  | BC
  | T
```

Irreducible Cartan and Coxeter classification families.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-a"></a>`A` |  | Type `A_n` (`n >= 1`). |
| <a name="con-b"></a>`B` |  | Type `B_n` (`n >= 2`). |
| <a name="con-c"></a>`C` |  | Type `C_n` (`n >= 2`). |
| <a name="con-d"></a>`D` |  | Type `D_n` (`n >= 3`). |
| <a name="con-e"></a>`E` |  | Exceptional types `E_6`, `E_7`, `E_8`. |
| <a name="con-f"></a>`F` |  | Exceptional type `F_4`. |
| <a name="con-g"></a>`G` |  | Exceptional type `G_2`. |
| <a name="con-h"></a>`H` |  | Non-crystallographic types `H_3`, `H_4`. |
| <a name="con-i"></a>`I` |  | Dihedral Coxeter family `I_2(m)` (`m >= 3`). |
| <a name="con-bc"></a>`BC` |  | Non-reduced root system family `BC_n` (`n >= 1`). |
| <a name="con-t"></a>`T` |  | Toral/trivial rank-`n` component with empty root set. |

### <a name="type-kind"></a>`kind`

```sml
datatype kind =
    Finite
  | Affine
  | Indefinite
```

Finiteness and indefiniteness classification of a Coxeter/Cartan system.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-finite"></a>`Finite` |  | Positive-definite finite Coxeter or Cartan type. |
| <a name="con-affine"></a>`Affine` |  | Positive-semidefinite affine Coxeter or Kac-Moody type. |
| <a name="con-indefinite"></a>`Indefinite` |  | Hyperbolic or general indefinite Coxeter or Kac-Moody type. |

### <a name="type-component"></a>`component`

```sml
type component = {
  family : family,
  rank : int,
  twist : int,
  isAffine : bool,
  dihedralOrder : int option
}
```

Single irreducible Cartan/Coxeter component descriptor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-component.family"></a>`family` | `family` | Classification family (`A..T`). |
| <a name="fld-component.rank"></a>`rank` | `int` | Semisimple rank (excluding the affine node `0` when `isAffine = true`). |
| <a name="fld-component.twist"></a>`twist` | `int` | Diagram-automorphism twist order (`1` for untwisted, `2` or `3` for twisted). |
| <a name="fld-component.isaffine"></a>`isAffine` | `bool` | `true` for affine types `A_n~..G_2~` and twisted affines. |
| <a name="fld-component.dihedralorder"></a>`dihedralOrder` | `int option` | `SOME m` for dihedral type `I_2(m)`, otherwise `NONE`. |

### <a name="type-cartan_name"></a>`cartan_name`

```sml
type cartan_name = component list
```

Direct-sum Cartan name represented as an ordered list of irreducible components.

### <a name="type-coxeter_edge"></a>`coxeter_edge`

```sml
type coxeter_edge = {
  src : int,
  dst : int,
  weight : int
}
```

Undirected labelled edge of a Coxeter graph (`1 <= src < dst <= rank`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coxeter_edge.src"></a>`src` | `int` | 1-based source vertex index. |
| <a name="fld-coxeter_edge.dst"></a>`dst` | `int` | 1-based target vertex index. |
| <a name="fld-coxeter_edge.weight"></a>`weight` | `int` | Coxeter bond label `m_{ij} >= 3`, or `0` denoting infinity. |

### <a name="type-coxeter_graph"></a>`coxeter_graph`

```sml
type coxeter_graph = {
  rank : int,
  edges : coxeter_edge list
}
```

Undirected Coxeter graph on `1..rank`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coxeter_graph.rank"></a>`rank` | `int` |  |
| <a name="fld-coxeter_graph.edges"></a>`edges` | `coxeter_edge list` |  |

### <a name="type-dynkin_edge"></a>`dynkin_edge`

```sml
type dynkin_edge = {
  src : int,
  dst : int,
  multiplicity : int
}
```

Directed bond edge of a Dynkin diagram (`src -> dst` points toward the shorter root when `multiplicity > 1`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dynkin_edge.src"></a>`src` | `int` | 1-based source vertex index (longer root when directed). |
| <a name="fld-dynkin_edge.dst"></a>`dst` | `int` | 1-based target vertex index (shorter root when directed). |
| <a name="fld-dynkin_edge.multiplicity"></a>`multiplicity` | `int` | Bond multiplicity (`1`, `2`, `3`, or `4`). |

### <a name="type-dynkin_diagram"></a>`dynkin_diagram`

```sml
type dynkin_diagram = {
  rank : int,
  edges : dynkin_edge list
}
```

Dynkin diagram of a crystallographic Cartan system on `1..rank`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dynkin_diagram.rank"></a>`rank` | `int` |  |
| <a name="fld-dynkin_diagram.edges"></a>`edges` | `dynkin_edge list` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable validated Coxeter/Cartan system descriptor.

## Parsing, formatting, and construction

### <a name="val-parsename"></a>`parseName`

```sml
val parseName : string -> cartan_name
```

`parseName text` parses a Cartan name such as `"A3"`, `"E8"`, `"B2 C3"`, `"A2~"`, `"2A3"`, `"H4"`, `"I2(5)"`, or `"BC2"`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `text` is syntactically invalid or names an impossible rank.

**Equivalents** Magma V2.30 `CartanName`.

### <a name="val-formatname"></a>`formatName`

```sml
val formatName : cartan_name -> string
```

`formatName name` formats `name` in canonical ASCII Magma Cartan notation.

### <a name="val-canonicalizename"></a>`canonicalizeName`

```sml
val canonicalizeName : cartan_name -> cartan_name
```

`canonicalizeName name` normalizes low-rank equivalences (`B1 = A1`, `C1 = A1`, `C2 = B2`, `D3 = A3`) and orders components.

### <a name="val-fromname"></a>`fromName`

```sml
val fromName : cartan_name -> t
```

`fromName name` constructs a validated Coxeter/Cartan system from `name`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any component specification is invalid.

### <a name="val-fromnamestring"></a>`fromNameString`

```sml
val fromNameString : string -> t
```

`fromNameString text` parses `text` and builds the corresponding Coxeter/Cartan system.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `text` is not a valid Cartan name.

### <a name="val-fromcartanmatrix"></a>`fromCartanMatrix`

```sml
val fromCartanMatrix : IntMat.t -> t
```

`fromCartanMatrix mat` validates generalized Cartan matrix `mat` and constructs its system.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `mat` is not a valid Cartan matrix.

**Equivalents** Magma V2.30 `CartanMatrix`.

### <a name="val-fromcoxetermatrix"></a>`fromCoxeterMatrix`

```sml
val fromCoxeterMatrix : IntMat.t -> t
```

`fromCoxeterMatrix mat` validates symmetric Coxeter matrix `mat` (`0` encodes infinity) and constructs its system.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `mat` is not a valid Coxeter matrix.

**Equivalents** Magma V2.30 `CoxeterMatrix`.

### <a name="val-fromcoxetergraph"></a>`fromCoxeterGraph`

```sml
val fromCoxeterGraph : coxeter_graph -> t
```

`fromCoxeterGraph g` validates and constructs a Coxeter system from Coxeter graph `g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if vertex indices or edge weights are invalid.

**Equivalents** Magma V2.30 `CoxeterGraph`.

### <a name="val-fromdynkindiagram"></a>`fromDynkinDiagram`

```sml
val fromDynkinDiagram : dynkin_diagram -> t
```

`fromDynkinDiagram d` validates and constructs a crystallographic Cartan system from Dynkin diagram `d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if vertex indices or bond multiplicities are invalid.

**Equivalents** Magma V2.30 `DynkinDiagram`.

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : t * t -> t
```

`directSum (c1, c2)` forms the orthogonal direct sum of systems `c1` and `c2`.

### <a name="val-irreduciblecomponents"></a>`irreducibleComponents`

```sml
val irreducibleComponents : t -> t list
```

`irreducibleComponents c` splits `c` into its connected irreducible summands.

### <a name="val-dual"></a>`dual`

```sml
val dual : t -> t
```

`dual c` returns the dual system obtained by transposing the Cartan matrix (swapping `B_n` and `C_n`).

## Matrices, diagrams, and structural validation

### <a name="val-rank"></a>`rank`

```sml
val rank : t -> int
```

`rank c` returns the number of simple generators/nodes of `c`.

### <a name="val-name"></a>`name`

```sml
val name : t -> cartan_name
```

`name c` returns the canonical [`cartan_name`](#type-cartan_name) of `c` (empty list for unclassified indefinite matrices).

### <a name="val-cartanmatrixopt"></a>`cartanMatrixOpt`

```sml
val cartanMatrixOpt : t -> IntMat.t option
```

`cartanMatrixOpt c` returns `SOME C` if `c` is crystallographic, or `NONE` for non-crystallographic types.

### <a name="val-cartanmatrix"></a>`cartanMatrix`

```sml
val cartanMatrix : t -> IntMat.t
```

`cartanMatrix c` returns the generalized Cartan matrix [`C`](#con-c) with `C_{ij} = <alpha_i, alpha_j^v>`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is non-crystallographic.

**Equivalents** Magma V2.30 `CartanMatrix`.

### <a name="val-symmetrizeropt"></a>`symmetrizerOpt`

```sml
val symmetrizerOpt : t -> IntInf.int vector option
```

`symmetrizerOpt c` returns positive integer diagonal entries [`D`](#con-d) such that `D * C` is symmetric, if symmetrizable.

### <a name="val-coxetermatrix"></a>`coxeterMatrix`

```sml
val coxeterMatrix : t -> IntMat.t
```

`coxeterMatrix c` returns the symmetric Coxeter matrix `M` (`M_{ii} = 1`, `M_{ij} = 0` for infinity).

**Equivalents** Magma V2.30 `CoxeterMatrix`.

### <a name="val-coxetergraph"></a>`coxeterGraph`

```sml
val coxeterGraph : t -> coxeter_graph
```

`coxeterGraph c` extracts the Coxeter graph of `c`.

**Equivalents** Magma V2.30 `CoxeterGraph`.

### <a name="val-dynkindiagramopt"></a>`dynkinDiagramOpt`

```sml
val dynkinDiagramOpt : t -> dynkin_diagram option
```

`dynkinDiagramOpt c` returns `SOME d` for crystallographic `c`, or `NONE` if non-crystallographic.

**Equivalents** Magma V2.30 `DynkinDiagram`.

### <a name="val-cartantocoxetermatrix"></a>`cartanToCoxeterMatrix`

```sml
val cartanToCoxeterMatrix : IntMat.t -> IntMat.t
```

`cartanToCoxeterMatrix mat` converts generalized Cartan matrix `mat` to its Coxeter matrix.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `mat` is not a valid Cartan matrix.

### <a name="val-iscartanmatrix"></a>`isCartanMatrix`

```sml
val isCartanMatrix : IntMat.t -> bool
```

`isCartanMatrix mat` returns `true` iff `mat` is a square generalized Cartan matrix.

**Equivalents** Magma V2.30 `IsCartanMatrix`.

### <a name="val-iscoxetermatrix"></a>`isCoxeterMatrix`

```sml
val isCoxeterMatrix : IntMat.t -> bool
```

`isCoxeterMatrix mat` returns `true` iff `mat` is a valid symmetric Coxeter matrix (`0` denotes infinity).

**Equivalents** Magma V2.30 `IsCoxeterMatrix`.

## Classification predicates and invariants

### <a name="val-kindof"></a>`kindOf`

```sml
val kindOf : t -> kind
```

`kindOf c` classifies `c` as [`Finite`](#con-finite), [`Affine`](#con-affine), or [`Indefinite`](#con-indefinite).

### <a name="val-isfinite"></a>`isFinite`

```sml
val isFinite : t -> bool
```

`isFinite c` returns `true` iff every irreducible component of `c` is finite.

**Equivalents** Magma V2.30 `IsFinite`.

### <a name="val-isaffine"></a>`isAffine`

```sml
val isAffine : t -> bool
```

`isAffine c` returns `true` iff `c` is non-empty and every component is affine.

**Equivalents** Magma V2.30 `IsAffine`.

### <a name="val-iscrystallographic"></a>`isCrystallographic`

```sml
val isCrystallographic : t -> bool
```

`isCrystallographic c` returns `true` iff every off-diagonal Coxeter entry lies in `{2, 3, 4, 6, 0}`.

**Equivalents** Magma V2.30 `IsCrystallographic`.

### <a name="val-issimplylaced"></a>`isSimplyLaced`

```sml
val isSimplyLaced : t -> bool
```

`isSimplyLaced c` returns `true` iff all off-diagonal Coxeter entries lie in `{2, 3}`.

**Equivalents** Magma V2.30 `IsSimplyLaced`.

### <a name="val-isirreducible"></a>`isIrreducible`

```sml
val isIrreducible : t -> bool
```

`isIrreducible c` returns `true` iff the Coxeter graph of `c` is connected and non-empty.

**Equivalents** Magma V2.30 `IsIrreducible`.

### <a name="val-isreduced"></a>`isReduced`

```sml
val isReduced : t -> bool
```

`isReduced c` returns `true` iff `c` contains no non-reduced `BC_n` component.

### <a name="val-coxeternumberopt"></a>`coxeterNumberOpt`

```sml
val coxeterNumberOpt : t -> int option
```

`coxeterNumberOpt c` returns `SOME h` for irreducible finite `c`, or `NONE` otherwise.

**Equivalents** Magma V2.30 `CoxeterNumber`.

### <a name="val-dualcoxeternumberopt"></a>`dualCoxeterNumberOpt`

```sml
val dualCoxeterNumberOpt : t -> int option
```

`dualCoxeterNumberOpt c` returns `SOME h^v` for irreducible finite crystallographic `c`, else `NONE`.

**Equivalents** Magma V2.30 `DualCoxeterNumber`.

### <a name="val-exponentsopt"></a>`exponentsOpt`

```sml
val exponentsOpt : t -> int list option
```

`exponentsOpt c` returns sorted Coxeter exponents `[e_1, ..., e_r]` for finite `c`, else `NONE`.

**Equivalents** Magma V2.30 `Exponents`.

### <a name="val-fundamentaldegrees"></a>`fundamentalDegrees`

```sml
val fundamentalDegrees : t -> int list
```

`fundamentalDegrees c` returns fundamental invariant degrees `[e_1 + 1, ..., e_r + 1]` for finite `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is not finite.

**Equivalents** Magma V2.30 `FundamentalDegrees`.

### <a name="val-fundamentalroots"></a>`fundamentalRoots`

```sml
val fundamentalRoots : t -> IntInf.int vector vector
```

`fundamentalRoots c` returns the simple root coordinate basis vectors `[e_1, ..., e_r]` in `Z^r`.

### <a name="val-highestrootopt"></a>`highestRootOpt`

```sml
val highestRootOpt : t -> IntInf.int vector option
```

`highestRootOpt c` returns simple-root coordinates of the highest root `theta` for irreducible finite crystallographic `c`.

**Equivalents** Magma V2.30 `HighestRoot`.

### <a name="val-highestshortrootopt"></a>`highestShortRootOpt`

```sml
val highestShortRootOpt : t -> IntInf.int vector option
```

`highestShortRootOpt c` returns simple-root coordinates of the highest short root for irreducible finite crystallographic `c`.

**Equivalents** Magma V2.30 `HighestShortRoot`.

### <a name="val-weylorderopt"></a>`weylOrderOpt`

```sml
val weylOrderOpt : t -> IntInf.int option
```

`weylOrderOpt c` returns the exact finite Coxeter group order `prod (e_i + 1)` when finite, else `NONE`.

### <a name="val-numpositiverootsopt"></a>`numPositiveRootsOpt`

```sml
val numPositiveRootsOpt : t -> int option
```

`numPositiveRootsOpt c` returns the number of positive roots `sum e_i` when finite, else `NONE`.

### <a name="val-diagramautomorphisms"></a>`diagramAutomorphisms`

```sml
val diagramAutomorphisms : t -> Perm.t list
```

`diagramAutomorphisms c` returns all permutations of `{1, ..., rank c}` preserving the Cartan/Coxeter structure.

---

<sub>Generated by runedoc from lib/math/lie/cartan\_sig.sml; do not edit.</sub>
