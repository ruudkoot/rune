# signature ROUTING_CODEC

[Vehicle Routing and Local Search](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ROUTING_CODEC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/math/routing/routing\_codec\_sig.sml](../../../../../lib/math/routing/routing_codec_sig.sml) |

## Synopsis

```sml
signature ROUTING_CODEC
structure RoutingCodec :> ROUTING_CODEC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RoutingCodec`](../str/RoutingCodec.md) | Pure zero-I/O string parsers and formatters for TSPLIB, CVRPLIB, Solomon, Li-Lim, TSPTW, PDTSP, CARP, and canonical routing solutions. | [lib/math/routing/routing\_codec.sml](../../../../../lib/math/routing/routing_codec.sml) |

Pure zero-I/O string parsers and formatters for standard vehicle routing
benchmark formats and canonical route solutions.

Supports TSPLIB (`EUC_2D`, `CEIL_2D`, `GEO`, `ATT`, `EXPLICIT`), CVRPLIB,
Solomon VRPTW, Li-Lim PDPTW, TSPTW, PDTSP, and CARP, enforcing [`RoutingLimits`](../str/RoutingLimits.md)
before allocating matrices or index managers.

**Equivalents** Google OR-Tools v10.0 `ortools/routing/parsers/*` (`tsplib`,
`cvrptw_lib`, `solomon`, `lilim`, `tsptw`, `pdtsp`, `carp`,
`solution_serializer`).

## Interface

<pre>
signature ROUTING_CODEC =
sig
  type <a href="#type-parsed_solution">parsed_solution</a> = {
    <a href="#fld-parsed_solution.routes">routes</a> : int list vector,
    <a href="#fld-parsed_solution.reportedcost">reportedCost</a> : IntInf.int option
  }
  val <a href="#val-parsetsplib">parseTsplib</a> : RoutingLimits.t -&gt; string -&gt; RoutingModel.t
  val <a href="#val-parsecvrplib">parseCvrplib</a> : RoutingLimits.t -&gt; int option -&gt; string -&gt; RoutingModel.t
  val <a href="#val-parsesolomon">parseSolomon</a> : RoutingLimits.t -&gt; string -&gt; RoutingModel.t
  val <a href="#val-parselilim">parseLiLim</a> : RoutingLimits.t -&gt; string -&gt; RoutingModel.t
  val <a href="#val-parsetsptw">parseTsptw</a> : RoutingLimits.t -&gt; string -&gt; RoutingModel.t
  val <a href="#val-parsepdtsp">parsePdtsp</a> : RoutingLimits.t -&gt; string -&gt; RoutingModel.t
  val <a href="#val-parsecarp">parseCarp</a> : RoutingLimits.t -&gt; string -&gt; RoutingModel.t
  val <a href="#val-formatsolution">formatSolution</a> : RoutingModel.t * RoutingSolver.solution -&gt; string
  val <a href="#val-parsesolution">parseSolution</a> : RoutingLimits.t -&gt; RoutingIndex.t -&gt; string -&gt; parsed_solution
end
</pre>

### <a name="type-parsed_solution"></a>`parsed_solution`

```sml
type parsed_solution = {
  routes : int list vector,
  reportedCost : IntInf.int option
}
```

Parsed route assignment and optional reported objective from [`parseSolution`](#val-parsesolution).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsed_solution.routes"></a>`routes` | `int list vector` | Per-vehicle ordered internal visit index lists. |
| <a name="fld-parsed_solution.reportedcost"></a>`reportedCost` | `IntInf.int option` | Reported `Cost <n>` header value when present. |

### <a name="val-parsetsplib"></a>`parseTsplib`

```sml
val parseTsplib : RoutingLimits.t -> string -> RoutingModel.t
```

`parseTsplib lim text` parses a TSPLIB TSP instance (`EUC_2D`, `CEIL_2D`, `GEO`, `ATT`, `EXPLICIT`).

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `CodecError` or `LimitExceeded`.

### <a name="val-parsecvrplib"></a>`parseCvrplib`

```sml
val parseCvrplib : RoutingLimits.t -> int option -> string -> RoutingModel.t
```

`parseCvrplib lim vehiclesOpt text` parses a CVRPLIB capacitated VRP instance into a [`RoutingModel.t`](../sig/ROUTING_MODEL.md#type-t).

When `vehiclesOpt` is `NONE`, extracts vehicle count from `-k<V>` in `NAME` or total demand/capacity.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `CodecError` or `LimitExceeded`.

### <a name="val-parsesolomon"></a>`parseSolomon`

```sml
val parseSolomon : RoutingLimits.t -> string -> RoutingModel.t
```

`parseSolomon lim text` parses a Solomon VRPTW benchmark instance into a [`RoutingModel.t`](../sig/ROUTING_MODEL.md#type-t).

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `CodecError` or `LimitExceeded`.

### <a name="val-parselilim"></a>`parseLiLim`

```sml
val parseLiLim : RoutingLimits.t -> string -> RoutingModel.t
```

`parseLiLim lim text` parses a Li-Lim PDPTW benchmark instance into a [`RoutingModel.t`](../sig/ROUTING_MODEL.md#type-t).

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `CodecError` or `LimitExceeded`.

### <a name="val-parsetsptw"></a>`parseTsptw`

```sml
val parseTsptw : RoutingLimits.t -> string -> RoutingModel.t
```

`parseTsptw lim text` parses a TSPTW instance (explicit distance matrix or coordinates with time windows).

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `CodecError` or `LimitExceeded`.

### <a name="val-parsepdtsp"></a>`parsePdtsp`

```sml
val parsePdtsp : RoutingLimits.t -> string -> RoutingModel.t
```

`parsePdtsp lim text` parses a single-vehicle PDTSP pickup-and-delivery instance.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `CodecError` or `LimitExceeded`.

### <a name="val-parsecarp"></a>`parseCarp`

```sml
val parseCarp : RoutingLimits.t -> string -> RoutingModel.t
```

`parseCarp lim text` parses a Capacitated Arc Routing Problem (CARP) instance.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `CodecError` or `LimitExceeded`.

### <a name="val-formatsolution"></a>`formatSolution`

```sml
val formatSolution : RoutingModel.t * RoutingSolver.solution -> string
```

`formatSolution (model, sol)` formats `sol` in canonical `Route #k: ... / Cost ...` text format.

### <a name="val-parsesolution"></a>`parseSolution`

```sml
val parseSolution : RoutingLimits.t -> RoutingIndex.t -> string -> parsed_solution
```

`parseSolution lim idx text` parses a canonical `Route #k: ... / Cost ...` string into visit index routes.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `CodecError`, `InvalidNode`, or `LimitExceeded`.

## See also

[`ROUTING_MODEL`](../sig/ROUTING_MODEL.md), [`ROUTING_SOLVER`](../sig/ROUTING_SOLVER.md), [`ROUTING_LIMITS`](../sig/ROUTING_LIMITS.md)

---

<sub>Generated by runedoc from lib/math/routing/routing\_codec\_sig.sml; do not edit.</sub>
