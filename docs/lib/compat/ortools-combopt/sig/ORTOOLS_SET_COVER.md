# signature ORTOOLS_SET_COVER

[Google OR-Tools Combinatorial OR Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ORTOOLS_SET_COVER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/compat/ortools/combopt/ortools\_set\_cover\_sig.sml](../../../../../lib/compat/ortools/combopt/ortools_set_cover_sig.sml) |

## Synopsis

```sml
signature ORTOOLS_SET_COVER
structure OrToolsSetCover :> ORTOOLS_SET_COVER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrToolsSetCover`](../str/OrToolsSetCover.md) | Shallow vendor-isolated Google OR-Tools v10.0 `SetCover` facade. | [lib/compat/ortools/combopt/ortools\_set\_cover.sml](../../../../../lib/compat/ortools/combopt/ortools_set_cover.sml) |

Shallow vendor-isolated Google OR-Tools v10.0 [`SetCover`](../../../math/combopt/str/SetCover.md) facade.

Provides pure immutable adapters mirroring OR-Tools `SetCoverModel`,
`CapacityModel`, constructive/local-search heuristics, CFT, exact MIP/CP-SAT
solvers, and Protobuf serialization, delegating 100% to [`SetCover`](../../../math/combopt/str/SetCover.md) and
[`CombOptProto`](../../../math/combopt-io/str/CombOptProto.md).

**Equivalents** Google OR-Tools v10.0 `ortools/set_cover` (`SetCoverModel`,
`CapacityModel`, `SetCoverHeuristics`, `SetCoverCft`, `SetCoverMip`).

## Interface

<pre>
signature ORTOOLS_SET_COVER =
sig
  type <a href="#type-model">model</a> = SetCover.model
  type <a href="#type-capacity_constraint">capacity_constraint</a> = SetCover.capacity_constraint
  type <a href="#type-solution">solution</a> = SetCover.solution
  datatype <a href="#type-status">status</a> = datatype SetCover.status
  val <a href="#val-createmodel">createModel</a> : string -&gt; model
  val <a href="#val-addsubset">addSubset</a> : {<a href="#fld-addsubset.cost">cost</a> : real, <a href="#fld-addsubset.elements">elements</a> : int list} -&gt; model -&gt; int * model
  val <a href="#val-addcapacityconstraint">addCapacityConstraint</a> : capacity_constraint -&gt; model -&gt; model
  val <a href="#val-parseorlibscp">parseOrlibScp</a> : string -&gt; model
  val <a href="#val-parseorlibrail">parseOrlibRail</a> : string -&gt; model
  val <a href="#val-solvegreedy">solveGreedy</a> : model -&gt; solution
  val <a href="#val-solvelazyelementdegree">solveLazyElementDegree</a> : model -&gt; solution
  val <a href="#val-solveelementdegreescaledgreedy">solveElementDegreeScaledGreedy</a> : model -&gt; solution
  val <a href="#val-solvesteepestsearch">solveSteepestSearch</a> : model -&gt; solution
  val <a href="#val-solveguidedlocalsearch">solveGuidedLocalSearch</a> : int -&gt; model -&gt; solution
  val <a href="#val-solveguidedtabusearch">solveGuidedTabuSearch</a> : int -&gt; model -&gt; solution
  val <a href="#val-solvecft">solveCft</a> : model -&gt; solution
  val <a href="#val-solvemip">solveMip</a> : model -&gt; solution
  val <a href="#val-solvecpsat">solveCpSat</a> : model -&gt; solution
  val <a href="#val-encodemodelproto">encodeModelProto</a> : model -&gt; Word8Vector.vector
  val <a href="#val-decodemodelproto">decodeModelProto</a> : Word8Vector.vector -&gt; model
  val <a href="#val-encodesolutionproto">encodeSolutionProto</a> : string * solution -&gt; Word8Vector.vector
  val <a href="#val-decodesolutionproto">decodeSolutionProto</a> : Word8Vector.vector -&gt; solution
  val <a href="#val-checksolution">checkSolution</a> : model * solution -&gt; SetCover.check_report
end
</pre>

### <a name="type-model"></a>`model`

```sml
type model = SetCover.model
```

Pure immutable set cover model handle aliasing [`SetCover.model`](../../../math/combopt/sig/SET_COVER.md#type-model).

### <a name="type-capacity_constraint"></a>`capacity_constraint`

```sml
type capacity_constraint = SetCover.capacity_constraint
```

Capacity constraint aliasing [`SetCover.capacity_constraint`](../../../math/combopt/sig/SET_COVER.md#type-capacity_constraint).

### <a name="type-solution"></a>`solution`

```sml
type solution = SetCover.solution
```

Solution record aliasing [`SetCover.solution`](../../../math/combopt/sig/SET_COVER.md#type-solution).

### <a name="type-status"></a>`status`

```sml
datatype status = datatype SetCover.status
```

Termination status replicated from [`SetCover.status`](../../../math/combopt/sig/SET_COVER.md#type-status).

### <a name="val-createmodel"></a>`createModel`

```sml
val createModel : string -> model
```

`createModel name` constructs a fresh empty `SetCoverModel` named `name`.

### <a name="val-addsubset"></a>`addSubset`

```sml
val addSubset : {cost : real, elements : int list} -> model -> int * model
```

`addSubset {cost, elements} m` appends a weighted subset to `m`, returning `(subsetIdx, m')`.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on invalid cost, negative elements, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addsubset.cost"></a>`cost` | `real` |  |
| <a name="fld-addsubset.elements"></a>`elements` | `int list` |  |

### <a name="val-addcapacityconstraint"></a>`addCapacityConstraint`

```sml
val addCapacityConstraint : capacity_constraint -> model -> model
```

`addCapacityConstraint cap m` attaches capacity constraint `cap` to `m`.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on invalid bounds or out-of-range subset/element indices.

### <a name="val-parseorlibscp"></a>`parseOrlibScp`

```sml
val parseOrlibScp : string -> model
```

`parseOrlibScp text` parses Beasley OR-Library set cover text under [`CombOptLimits.default`](../../../math/combopt/sig/COMBOPT_LIMITS.md#val-default).

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on malformed input or exceeded limits.

### <a name="val-parseorlibrail"></a>`parseOrlibRail`

```sml
val parseOrlibRail : string -> model
```

`parseOrlibRail text` parses Italian Railway set cover text under [`CombOptLimits.default`](../../../math/combopt/sig/COMBOPT_LIMITS.md#val-default).

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on malformed input or exceeded limits.

### <a name="val-solvegreedy"></a>`solveGreedy`

```sml
val solveGreedy : model -> solution
```

`solveGreedy m` runs Chvatal greedy set cover with redundant-subset pruning.

### <a name="val-solvelazyelementdegree"></a>`solveLazyElementDegree`

```sml
val solveLazyElementDegree : model -> solution
```

`solveLazyElementDegree m` runs lazy priority-queue greedy set cover.

### <a name="val-solveelementdegreescaledgreedy"></a>`solveElementDegreeScaledGreedy`

```sml
val solveElementDegreeScaledGreedy : model -> solution
```

`solveElementDegreeScaledGreedy m` runs inverse-element-degree scaled greedy set cover.

### <a name="val-solvesteepestsearch"></a>`solveSteepestSearch`

```sml
val solveSteepestSearch : model -> solution
```

`solveSteepestSearch m` runs steepest-descent local search on `m`.

### <a name="val-solveguidedlocalsearch"></a>`solveGuidedLocalSearch`

```sml
val solveGuidedLocalSearch : int -> model -> solution
```

`solveGuidedLocalSearch maxIters m` runs Guided Local Search for up to `maxIters` steps.

### <a name="val-solveguidedtabusearch"></a>`solveGuidedTabuSearch`

```sml
val solveGuidedTabuSearch : int -> model -> solution
```

`solveGuidedTabuSearch maxIters m` runs Guided Tabu Search for up to `maxIters` steps.

### <a name="val-solvecft"></a>`solveCft`

```sml
val solveCft : model -> solution
```

`solveCft m` runs Caprara-Fischetti-Toth Lagrangian dual and core pricing heuristic.

### <a name="val-solvemip"></a>`solveMip`

```sml
val solveMip : model -> solution
```

`solveMip m` solves `m` to exact optimality via [`OptMilp`](../../../math/opt/str/OptMilp.md).

### <a name="val-solvecpsat"></a>`solveCpSat`

```sml
val solveCpSat : model -> solution
```

`solveCpSat m` solves `m` to exact optimality via [`CpSolver`](../../../math/cpsat/str/CpSolver.md).

### <a name="val-encodemodelproto"></a>`encodeModelProto`

```sml
val encodeModelProto : model -> Word8Vector.vector
```

`encodeModelProto m` encodes `m` as SetCoverProto binary wire bytes.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on codec or limit failures.

### <a name="val-decodemodelproto"></a>`decodeModelProto`

```sml
val decodeModelProto : Word8Vector.vector -> model
```

`decodeModelProto bytes` decodes SetCoverProto binary bytes under [`CombOptLimits.default`](../../../math/combopt/sig/COMBOPT_LIMITS.md#val-default).

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on codec or limit failures.

### <a name="val-encodesolutionproto"></a>`encodeSolutionProto`

```sml
val encodeSolutionProto : string * solution -> Word8Vector.vector
```

`encodeSolutionProto (problemName, sol)` encodes `sol` as SetCoverSolutionResponse bytes.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on codec or limit failures.

### <a name="val-decodesolutionproto"></a>`decodeSolutionProto`

```sml
val decodeSolutionProto : Word8Vector.vector -> solution
```

`decodeSolutionProto bytes` decodes SetCoverSolutionResponse bytes under [`CombOptLimits.default`](../../../math/combopt/sig/COMBOPT_LIMITS.md#val-default).

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on codec or limit failures.

### <a name="val-checksolution"></a>`checkSolution`

```sml
val checkSolution : model * solution -> SetCover.check_report
```

`checkSolution (m, sol)` independently verifies element coverage, capacities, and cost.

## See also

`SET_COVER`, `COMBOPT_CODEC`, `COMBOPT_PROTO`

---

<sub>Generated by runedoc from lib/compat/ortools/combopt/ortools\_set\_cover\_sig.sml; do not edit.</sub>
