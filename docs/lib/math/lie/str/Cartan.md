# structure Cartan

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Cartan**

|  |  |
| --- | --- |
| Signature | [`CARTAN`](../sig/CARTAN.md) |
| Status | required |
| Members | 50 |
| Tests | not listed |
| Source | [lib/math/lie/cartan.sml](../../../../../lib/math/lie/cartan.sml) |

## Synopsis

```sml
structure Cartan :> CARTAN
```

Coxeter systems, Cartan matrices, Coxeter matrices, Coxeter graphs, and
Dynkin diagrams (`H105`).

Parses and canonicalizes finite crystallographic (`A_n..G_2`),
non-crystallographic (`H_3`, `H_4`, `I_2(m)`), affine (`A_n~..G_2~`),
twisted, non-reduced (`BC_n`), and direct-sum Cartan names, computes exact
Cartan/Coxeter matrices, diagrams, symmetrizers, highest roots, Coxeter
numbers, exponents, diagram automorphisms, and classifies arbitrary Cartan
or Coxeter matrices back to canonical Cartan names.

## Members

What each means is on [`CARTAN`](../sig/CARTAN.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/CARTAN.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`cartan_name`](../sig/CARTAN.md#type-cartan_name) | `component list` |
| type | [`component`](../sig/CARTAN.md#type-component) | `{dihedralOrder : int option, family : family, isAffine : bool, rank : int, twist : int}` |
| type | [`coxeter_edge`](../sig/CARTAN.md#type-coxeter_edge) | `{dst : int, src : int, weight : int}` |
| type | [`coxeter_graph`](../sig/CARTAN.md#type-coxeter_graph) | `{edges : coxeter_edge list, rank : int}` |
| type | [`dynkin_diagram`](../sig/CARTAN.md#type-dynkin_diagram) | `{edges : dynkin_edge list, rank : int}` |
| type | [`dynkin_edge`](../sig/CARTAN.md#type-dynkin_edge) | `{dst : int, multiplicity : int, src : int}` |
| datatype | [`family`](../sig/CARTAN.md#type-family) | `A` &#124; `B` &#124; `C` &#124; `D` &#124; `E` &#124; `F` &#124; `G` &#124; `H` &#124; `I` &#124; `BC` &#124; `T` |
| datatype | [`kind`](../sig/CARTAN.md#type-kind) | `Finite` &#124; `Affine` &#124; `Indefinite` |
| type | [`t`](../sig/CARTAN.md#type-t) | *a type of its own* |
| val | [`canonicalizeName`](../sig/CARTAN.md#val-canonicalizename) | `cartan_name -> cartan_name` |
| val | [`cartanMatrix`](../sig/CARTAN.md#val-cartanmatrix) | `t -> IntMat.t` |
| val | [`cartanMatrixOpt`](../sig/CARTAN.md#val-cartanmatrixopt) | `t -> IntMat.t option` |
| val | [`cartanToCoxeterMatrix`](../sig/CARTAN.md#val-cartantocoxetermatrix) | `IntMat.t -> IntMat.t` |
| val | [`coxeterGraph`](../sig/CARTAN.md#val-coxetergraph) | `t -> coxeter_graph` |
| val | [`coxeterMatrix`](../sig/CARTAN.md#val-coxetermatrix) | `t -> IntMat.t` |
| val | [`coxeterNumberOpt`](../sig/CARTAN.md#val-coxeternumberopt) | `t -> int option` |
| val | [`diagramAutomorphisms`](../sig/CARTAN.md#val-diagramautomorphisms) | `t -> Perm.t list` |
| val | [`directSum`](../sig/CARTAN.md#val-directsum) | `t * t -> t` |
| val | [`dual`](../sig/CARTAN.md#val-dual) | `t -> t` |
| val | [`dualCoxeterNumberOpt`](../sig/CARTAN.md#val-dualcoxeternumberopt) | `t -> int option` |
| val | [`dynkinDiagramOpt`](../sig/CARTAN.md#val-dynkindiagramopt) | `t -> dynkin_diagram option` |
| val | [`exponentsOpt`](../sig/CARTAN.md#val-exponentsopt) | `t -> int list option` |
| val | [`formatName`](../sig/CARTAN.md#val-formatname) | `cartan_name -> string` |
| val | [`fromCartanMatrix`](../sig/CARTAN.md#val-fromcartanmatrix) | `IntMat.t -> t` |
| val | [`fromCoxeterGraph`](../sig/CARTAN.md#val-fromcoxetergraph) | `coxeter_graph -> t` |
| val | [`fromCoxeterMatrix`](../sig/CARTAN.md#val-fromcoxetermatrix) | `IntMat.t -> t` |
| val | [`fromDynkinDiagram`](../sig/CARTAN.md#val-fromdynkindiagram) | `dynkin_diagram -> t` |
| val | [`fromName`](../sig/CARTAN.md#val-fromname) | `cartan_name -> t` |
| val | [`fromNameString`](../sig/CARTAN.md#val-fromnamestring) | `string -> t` |
| val | [`fundamentalDegrees`](../sig/CARTAN.md#val-fundamentaldegrees) | `t -> int list` |
| val | [`fundamentalRoots`](../sig/CARTAN.md#val-fundamentalroots) | `t -> IntInf.int vector vector` |
| val | [`highestRootOpt`](../sig/CARTAN.md#val-highestrootopt) | `t -> IntInf.int vector option` |
| val | [`highestShortRootOpt`](../sig/CARTAN.md#val-highestshortrootopt) | `t -> IntInf.int vector option` |
| val | [`irreducibleComponents`](../sig/CARTAN.md#val-irreduciblecomponents) | `t -> t list` |
| val | [`isAffine`](../sig/CARTAN.md#val-isaffine) | `t -> bool` |
| val | [`isCartanMatrix`](../sig/CARTAN.md#val-iscartanmatrix) | `IntMat.t -> bool` |
| val | [`isCoxeterMatrix`](../sig/CARTAN.md#val-iscoxetermatrix) | `IntMat.t -> bool` |
| val | [`isCrystallographic`](../sig/CARTAN.md#val-iscrystallographic) | `t -> bool` |
| val | [`isFinite`](../sig/CARTAN.md#val-isfinite) | `t -> bool` |
| val | [`isIrreducible`](../sig/CARTAN.md#val-isirreducible) | `t -> bool` |
| val | [`isReduced`](../sig/CARTAN.md#val-isreduced) | `t -> bool` |
| val | [`isSimplyLaced`](../sig/CARTAN.md#val-issimplylaced) | `t -> bool` |
| val | [`kindOf`](../sig/CARTAN.md#val-kindof) | `t -> kind` |
| val | [`name`](../sig/CARTAN.md#val-name) | `t -> cartan_name` |
| val | [`numPositiveRootsOpt`](../sig/CARTAN.md#val-numpositiverootsopt) | `t -> int option` |
| val | [`parseName`](../sig/CARTAN.md#val-parsename) | `string -> cartan_name` |
| val | [`rank`](../sig/CARTAN.md#val-rank) | `t -> int` |
| val | [`symmetrizerOpt`](../sig/CARTAN.md#val-symmetrizeropt) | `t -> IntInf.int vector option` |
| val | [`weylOrderOpt`](../sig/CARTAN.md#val-weylorderopt) | `t -> IntInf.int option` |

---

<sub>Generated by runedoc from lib/math/lie/cartan.sml; do not edit.</sub>
