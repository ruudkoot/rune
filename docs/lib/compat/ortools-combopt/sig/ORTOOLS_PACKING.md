# signature ORTOOLS_PACKING

[Google OR-Tools Combinatorial OR Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ORTOOLS_PACKING**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/compat/ortools/combopt/ortools\_packing\_sig.sml](../../../../../lib/compat/ortools/combopt/ortools_packing_sig.sml) |

## Synopsis

```sml
signature ORTOOLS_PACKING
structure OrToolsPacking :> ORTOOLS_PACKING
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrToolsPacking`](../str/OrToolsPacking.md) | Shallow vendor-isolated Google OR-Tools v10.0 `packing` facade. | [lib/compat/ortools/combopt/ortools\_packing.sml](../../../../../lib/compat/ortools/combopt/ortools_packing.sml) |

Shallow vendor-isolated Google OR-Tools v10.0 `packing` facade.

Provides pure immutable handle-passing adapters mirroring OR-Tools
`BuildArcFlowGraph`, `SolveVectorBinPackingWithArcFlow`,
`MultipleDimensionsBinPackingProblem`, and their Protobuf codecs,
delegating 100% to [`BinPack`](../../../math/combopt/str/BinPack.md), [`CombOptCodec`](../../../math/combopt/str/CombOptCodec.md), and [`CombOptProto`](../../../math/combopt-io/str/CombOptProto.md).

**Equivalents** Google OR-Tools v10.0 `ortools/packing` (`ArcFlowBuilder`,
`SolveVectorBinPackingWithArcFlow`, `BinPacking2dParser`).

## Interface

<pre>
signature ORTOOLS_PACKING =
sig
  datatype <a href="#type-status">status</a> = datatype BinPack.status
  type <a href="#type-vbp_problem">vbp_problem</a> = BinPack.vbp_problem
  type <a href="#type-vbp_item">vbp_item</a> = BinPack.vbp_item
  type <a href="#type-arc_flow_graph">arc_flow_graph</a> = BinPack.arc_flow_graph
  type <a href="#type-vbp_solution">vbp_solution</a> = BinPack.vbp_solution
  type <a href="#type-pack2d_problem">pack2d_problem</a> = BinPack.pack2d_problem
  type <a href="#type-pack2d_solution">pack2d_solution</a> = BinPack.pack2d_solution
  val <a href="#val-createvbpproblem">createVbpProblem</a> : {
    <a href="#fld-createvbpproblem.name">name</a> : string,
    <a href="#fld-createvbpproblem.resourcecapacity">resourceCapacity</a> : IntInf.int vector,
    <a href="#fld-createvbpproblem.maxbins">maxBins</a> : int,
    <a href="#fld-createvbpproblem.costperbin">costPerBin</a> : real option
  } -&gt; vbp_problem
  val <a href="#val-addvbpitem">addVbpItem</a> : vbp_item -&gt; vbp_problem -&gt; vbp_problem
  val <a href="#val-buildarcflowgraph">buildArcFlowGraph</a> : vbp_problem -&gt; arc_flow_graph
  val <a href="#val-solvevectorbinpackingwitharcflow">solveVectorBinPackingWithArcFlow</a> : vbp_problem -&gt; vbp_solution
  val <a href="#val-solvevectorbinpackingwithbackend">solveVectorBinPackingWithBackend</a> : BinPack.vbp_backend -&gt; vbp_problem -&gt; vbp_solution
  val <a href="#val-checkvbpsolution">checkVbpSolution</a> : vbp_problem * vbp_solution -&gt; BinPack.vbp_check_report
  val <a href="#val-parsevbp">parseVbp</a> : string -&gt; vbp_problem
  val <a href="#val-encodevbpproblemproto">encodeVbpProblemProto</a> : vbp_problem -&gt; Word8Vector.vector
  val <a href="#val-decodevbpproblemproto">decodeVbpProblemProto</a> : Word8Vector.vector -&gt; vbp_problem
  val <a href="#val-encodevbpsolutionproto">encodeVbpSolutionProto</a> : vbp_solution -&gt; Word8Vector.vector
  val <a href="#val-decodevbpsolutionproto">decodeVbpSolutionProto</a> : Word8Vector.vector -&gt; vbp_solution
  val <a href="#val-solvepack2d">solvePack2d</a> : pack2d_problem -&gt; pack2d_solution
  val <a href="#val-checkpack2dsolution">checkPack2dSolution</a> : pack2d_problem * pack2d_solution -&gt; BinPack.pack2d_check_report
  val <a href="#val-parsepack2d">parsePack2d</a> : int * string -&gt; pack2d_problem
  val <a href="#val-encodepack2dproblemproto">encodePack2dProblemProto</a> : pack2d_problem -&gt; Word8Vector.vector
  val <a href="#val-decodepack2dproblemproto">decodePack2dProblemProto</a> : Word8Vector.vector -&gt; pack2d_problem
end
</pre>

### <a name="type-status"></a>`status`

```sml
datatype status = datatype BinPack.status
```

Termination status replicated from [`BinPack.status`](../../../math/combopt/sig/BIN_PACK.md#type-status).

### <a name="type-vbp_problem"></a>`vbp_problem`

```sml
type vbp_problem = BinPack.vbp_problem
```

Vector bin packing problem aliasing [`BinPack.vbp_problem`](../../../math/combopt/sig/BIN_PACK.md#type-vbp_problem).

### <a name="type-vbp_item"></a>`vbp_item`

```sml
type vbp_item = BinPack.vbp_item
```

Vector bin packing item aliasing [`BinPack.vbp_item`](../../../math/combopt/sig/BIN_PACK.md#type-vbp_item).

### <a name="type-arc_flow_graph"></a>`arc_flow_graph`

```sml
type arc_flow_graph = BinPack.arc_flow_graph
```

Compressed Brandao-Pedroso Arc-Flow DAG aliasing [`BinPack.arc_flow_graph`](../../../math/combopt/sig/BIN_PACK.md#type-arc_flow_graph).

### <a name="type-vbp_solution"></a>`vbp_solution`

```sml
type vbp_solution = BinPack.vbp_solution
```

Vector bin packing solution aliasing [`BinPack.vbp_solution`](../../../math/combopt/sig/BIN_PACK.md#type-vbp_solution).

### <a name="type-pack2d_problem"></a>`pack2d_problem`

```sml
type pack2d_problem = BinPack.pack2d_problem
```

2D orthogonal bin packing problem aliasing [`BinPack.pack2d_problem`](../../../math/combopt/sig/BIN_PACK.md#type-pack2d_problem).

### <a name="type-pack2d_solution"></a>`pack2d_solution`

```sml
type pack2d_solution = BinPack.pack2d_solution
```

2D orthogonal bin packing solution aliasing [`BinPack.pack2d_solution`](../../../math/combopt/sig/BIN_PACK.md#type-pack2d_solution).

### <a name="val-createvbpproblem"></a>`createVbpProblem`

```sml
val createVbpProblem : {
  name : string,
  resourceCapacity : IntInf.int vector,
  maxBins : int,
  costPerBin : real option
} -> vbp_problem
```

`createVbpProblem {name, resourceCapacity, maxBins, costPerBin}` creates an empty VBP problem.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on non-positive capacities or negative limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createvbpproblem.name"></a>`name` | `string` |  |
| <a name="fld-createvbpproblem.resourcecapacity"></a>`resourceCapacity` | `IntInf.int vector` |  |
| <a name="fld-createvbpproblem.maxbins"></a>`maxBins` | `int` |  |
| <a name="fld-createvbpproblem.costperbin"></a>`costPerBin` | `real option` |  |

### <a name="val-addvbpitem"></a>`addVbpItem`

```sml
val addVbpItem : vbp_item -> vbp_problem -> vbp_problem
```

`addVbpItem item prob` returns a copy of `prob` with `item` appended.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on invalid item dimensions or negative counts.

### <a name="val-buildarcflowgraph"></a>`buildArcFlowGraph`

```sml
val buildArcFlowGraph : vbp_problem -> arc_flow_graph
```

`buildArcFlowGraph prob` constructs the compressed Arc-Flow DAG under [`CombOptLimits.default`](../../../math/combopt/sig/COMBOPT_LIMITS.md#val-default).

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on invalid models or exceeded `maxArcFlowStates`.

### <a name="val-solvevectorbinpackingwitharcflow"></a>`solveVectorBinPackingWithArcFlow`

```sml
val solveVectorBinPackingWithArcFlow : vbp_problem -> vbp_solution
```

`solveVectorBinPackingWithArcFlow prob` solves VBP `prob` via Brandao-Pedroso Arc-Flow.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on invalid models or exceeded resource limits.

### <a name="val-solvevectorbinpackingwithbackend"></a>`solveVectorBinPackingWithBackend`

```sml
val solveVectorBinPackingWithBackend : BinPack.vbp_backend -> vbp_problem -> vbp_solution
```

`solveVectorBinPackingWithBackend backend prob` solves VBP `prob` using explicit `backend`.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on invalid models or exceeded resource limits.

### <a name="val-checkvbpsolution"></a>`checkVbpSolution`

```sml
val checkVbpSolution : vbp_problem * vbp_solution -> BinPack.vbp_check_report
```

`checkVbpSolution (prob, sol)` independently verifies VBP capacities, copies, and objective.

### <a name="val-parsevbp"></a>`parseVbp`

```sml
val parseVbp : string -> vbp_problem
```

`parseVbp text` parses a VBP text benchmark under [`CombOptLimits.default`](../../../math/combopt/sig/COMBOPT_LIMITS.md#val-default).

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on malformed input or exceeded limits.

### <a name="val-encodevbpproblemproto"></a>`encodeVbpProblemProto`

```sml
val encodeVbpProblemProto : vbp_problem -> Word8Vector.vector
```

`encodeVbpProblemProto prob` encodes `prob` as VectorBinPackingProblem wire bytes.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on codec or limit failures.

### <a name="val-decodevbpproblemproto"></a>`decodeVbpProblemProto`

```sml
val decodeVbpProblemProto : Word8Vector.vector -> vbp_problem
```

`decodeVbpProblemProto bytes` decodes VectorBinPackingProblem wire bytes.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on codec or limit failures.

### <a name="val-encodevbpsolutionproto"></a>`encodeVbpSolutionProto`

```sml
val encodeVbpSolutionProto : vbp_solution -> Word8Vector.vector
```

`encodeVbpSolutionProto sol` encodes `sol` as VectorBinPackingSolution wire bytes.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on codec or limit failures.

### <a name="val-decodevbpsolutionproto"></a>`decodeVbpSolutionProto`

```sml
val decodeVbpSolutionProto : Word8Vector.vector -> vbp_solution
```

`decodeVbpSolutionProto bytes` decodes VectorBinPackingSolution wire bytes.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on codec or limit failures.

### <a name="val-solvepack2d"></a>`solvePack2d`

```sml
val solvePack2d : pack2d_problem -> pack2d_solution
```

`solvePack2d prob` solves 2D orthogonal bin packing `prob` over CP-SAT `NoOverlap2D`.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on invalid models or exceeded limits.

### <a name="val-checkpack2dsolution"></a>`checkPack2dSolution`

```sml
val checkPack2dSolution : pack2d_problem * pack2d_solution -> BinPack.pack2d_check_report
```

`checkPack2dSolution (prob, sol)` independently verifies 2D bounds, shapes, demands, and non-overlap.

### <a name="val-parsepack2d"></a>`parsePack2d`

```sml
val parsePack2d : int * string -> pack2d_problem
```

`parsePack2d (instance, text)` parses 1-based UNIBO 2D-BP instance `instance` from `text`.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on malformed input or exceeded limits.

### <a name="val-encodepack2dproblemproto"></a>`encodePack2dProblemProto`

```sml
val encodePack2dProblemProto : pack2d_problem -> Word8Vector.vector
```

`encodePack2dProblemProto prob` encodes `prob` as MultipleDimensionsBinPackingProblem wire bytes.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on codec or limit failures.

### <a name="val-decodepack2dproblemproto"></a>`decodePack2dProblemProto`

```sml
val decodePack2dProblemProto : Word8Vector.vector -> pack2d_problem
```

`decodePack2dProblemProto bytes` decodes MultipleDimensionsBinPackingProblem wire bytes.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on codec or limit failures.

## See also

`BIN_PACK`, `COMBOPT_CODEC`, `COMBOPT_PROTO`

---

<sub>Generated by runedoc from lib/compat/ortools/combopt/ortools\_packing\_sig.sml; do not edit.</sub>
