# signature ROUTING_IO

[Vehicle Routing File I/O and Protobuf Codecs](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ROUTING_IO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/math/routing/io/routing\_io\_sig.sml](../../../../../lib/math/routing/io/routing_io_sig.sml) |

## Synopsis

```sml
signature ROUTING_IO
structure RoutingIo :> ROUTING_IO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RoutingIo`](../str/RoutingIo.md) | Bounded plain and Gzip-compressed file readers and atomic writers for routing benchmarks, solutions, and Protobuf search parameters. | [lib/math/routing/io/routing\_io.sml](../../../../../lib/math/routing/io/routing_io.sml) |

Bounded plain and Gzip-compressed file readers and atomic writers for
routing benchmarks, canonical solutions, and Protobuf search parameters.

Delegates all benchmark parsing to [`RoutingCodec`](../../routing/str/RoutingCodec.md) and wire encoding/decoding
to [`RoutingProto`](../str/RoutingProto.md), strictly enforcing `#maxBytes` on both compressed and
decompressed streams.

**Equivalents** `OptIo`; Google OR-Tools `ortools/routing/parsers/*` file loaders.

## Interface

<pre>
signature ROUTING_IO =
sig
  val <a href="#val-readtsplib">readTsplib</a> : RoutingLimits.t -&gt; string -&gt; RoutingModel.t
  val <a href="#val-readcvrplib">readCvrplib</a> : RoutingLimits.t -&gt; int option -&gt; string -&gt; RoutingModel.t
  val <a href="#val-readsolomon">readSolomon</a> : RoutingLimits.t -&gt; string -&gt; RoutingModel.t
  val <a href="#val-readlilim">readLiLim</a> : RoutingLimits.t -&gt; string -&gt; RoutingModel.t
  val <a href="#val-readtsptw">readTsptw</a> : RoutingLimits.t -&gt; string -&gt; RoutingModel.t
  val <a href="#val-readpdtsp">readPdtsp</a> : RoutingLimits.t -&gt; string -&gt; RoutingModel.t
  val <a href="#val-readcarp">readCarp</a> : RoutingLimits.t -&gt; string -&gt; RoutingModel.t
  val <a href="#val-readsolution">readSolution</a> : RoutingLimits.t -&gt; RoutingIndex.t -&gt; string -&gt; RoutingCodec.parsed_solution
  val <a href="#val-writesolution">writeSolution</a> : {<a href="#fld-writesolution.compress">compress</a> : bool} -&gt; string * RoutingModel.t * RoutingSolver.solution -&gt; unit
  val <a href="#val-readsearchparameters">readSearchParameters</a> : RoutingLimits.t -&gt; string -&gt; RoutingSolver.search_parameters
  val <a href="#val-writesearchparameters">writeSearchParameters</a> : {<a href="#fld-writesearchparameters.compress">compress</a> : bool} -&gt; string * RoutingSolver.search_parameters -&gt; unit
end
</pre>

### <a name="val-readtsplib"></a>`readTsplib`

```sml
val readTsplib : RoutingLimits.t -> string -> RoutingModel.t
```

`readTsplib lim path` reads a plain or `.gz`\-compressed TSPLIB file capped by `#maxBytes lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors (also raises RoutingError.Error on limit or codec failures).

### <a name="val-readcvrplib"></a>`readCvrplib`

```sml
val readCvrplib : RoutingLimits.t -> int option -> string -> RoutingModel.t
```

`readCvrplib lim vehiclesOpt path` reads a plain or `.gz`\-compressed CVRPLIB file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors (also raises RoutingError.Error on limit or codec failures).

### <a name="val-readsolomon"></a>`readSolomon`

```sml
val readSolomon : RoutingLimits.t -> string -> RoutingModel.t
```

`readSolomon lim path` reads a plain or `.gz`\-compressed Solomon VRPTW file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors (also raises RoutingError.Error on limit or codec failures).

### <a name="val-readlilim"></a>`readLiLim`

```sml
val readLiLim : RoutingLimits.t -> string -> RoutingModel.t
```

`readLiLim lim path` reads a plain or `.gz`\-compressed Li-Lim PDPTW file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors (also raises RoutingError.Error on limit or codec failures).

### <a name="val-readtsptw"></a>`readTsptw`

```sml
val readTsptw : RoutingLimits.t -> string -> RoutingModel.t
```

`readTsptw lim path` reads a plain or `.gz`\-compressed TSPTW file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors (also raises RoutingError.Error on limit or codec failures).

### <a name="val-readpdtsp"></a>`readPdtsp`

```sml
val readPdtsp : RoutingLimits.t -> string -> RoutingModel.t
```

`readPdtsp lim path` reads a plain or `.gz`\-compressed PDTSP file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors (also raises RoutingError.Error on limit or codec failures).

### <a name="val-readcarp"></a>`readCarp`

```sml
val readCarp : RoutingLimits.t -> string -> RoutingModel.t
```

`readCarp lim path` reads a plain or `.gz`\-compressed CARP file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors (also raises RoutingError.Error on limit or codec failures).

### <a name="val-readsolution"></a>`readSolution`

```sml
val readSolution : RoutingLimits.t -> RoutingIndex.t -> string -> RoutingCodec.parsed_solution
```

`readSolution lim idx path` reads a plain or `.gz` canonical route solution file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors (also raises RoutingError.Error on limit or codec failures).

### <a name="val-writesolution"></a>`writeSolution`

```sml
val writeSolution : {compress : bool} -> string * RoutingModel.t * RoutingSolver.solution -> unit
```

`writeSolution {compress} (path, model, sol)` atomically writes a plain or `.gz` canonical solution.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writesolution.compress"></a>`compress` | `bool` |  |

### <a name="val-readsearchparameters"></a>`readSearchParameters`

```sml
val readSearchParameters : RoutingLimits.t -> string -> RoutingSolver.search_parameters
```

`readSearchParameters lim path` reads a plain or `.gz` Protobuf `RoutingSearchParameters` file.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors (also raises RoutingError.Error on limit or codec failures).

### <a name="val-writesearchparameters"></a>`writeSearchParameters`

```sml
val writeSearchParameters : {compress : bool} -> string * RoutingSolver.search_parameters -> unit
```

`writeSearchParameters {compress} (path, params)` atomically writes Protobuf `RoutingSearchParameters`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors (also raises RoutingError.Error on limit or codec failures).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writesearchparameters.compress"></a>`compress` | `bool` |  |

## See also

`ROUTING_CODEC`, [`ROUTING_PROTO`](../sig/ROUTING_PROTO.md), `ROUTING_LIMITS`, `ROUTING_ERROR`

---

<sub>Generated by runedoc from lib/math/routing/io/routing\_io\_sig.sml; do not edit.</sub>
