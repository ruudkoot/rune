# signature ROUTING_INDEX

[Vehicle Routing and Local Search](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ROUTING_INDEX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/math/routing/routing\_index\_sig.sml](../../../../../lib/math/routing/routing_index_sig.sml) |

## Synopsis

```sml
signature ROUTING_INDEX
structure RoutingIndex :> ROUTING_INDEX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RoutingIndex`](../str/RoutingIndex.md) | Multi-depot mapping between user routing nodes and internal variable indices. | [lib/math/routing/routing\_index.sml](../../../../../lib/math/routing/routing_index.sml) |

Multi-depot mapping between user routing nodes and internal variable indices.

Mirrors Google OR-Tools `RoutingIndexManager`, assigning each vehicle its own
start and end variable index while mapping every non-depot node to a unique
internal index.

**Equivalents** Google OR-Tools v10.0 `ortools/routing/index_manager.h`
(`RoutingIndexManager`).

## Interface

<pre>
signature ROUTING_INDEX =
sig
  type <a href="#type-t">t</a>
  val <a href="#val-create">create</a> : {<a href="#fld-create.numnodes">numNodes</a> : int, <a href="#fld-create.numvehicles">numVehicles</a> : int, <a href="#fld-create.depot">depot</a> : int} -&gt; t
  val <a href="#val-createwithdepots">createWithDepots</a> : {
    <a href="#fld-createwithdepots.numnodes">numNodes</a> : int,
    <a href="#fld-createwithdepots.numvehicles">numVehicles</a> : int,
    <a href="#fld-createwithdepots.starts">starts</a> : int vector,
    <a href="#fld-createwithdepots.ends">ends</a> : int vector
  } -&gt; t
  val <a href="#val-createwithlimits">createWithLimits</a> : RoutingLimits.t -&gt; {
    <a href="#fld-createwithlimits.numnodes">numNodes</a> : int,
    <a href="#fld-createwithlimits.numvehicles">numVehicles</a> : int,
    <a href="#fld-createwithlimits.starts">starts</a> : int vector,
    <a href="#fld-createwithlimits.ends">ends</a> : int vector
  } -&gt; t
  val <a href="#val-numnodes">numNodes</a> : t -&gt; int
  val <a href="#val-numvehicles">numVehicles</a> : t -&gt; int
  val <a href="#val-numindices">numIndices</a> : t -&gt; int
  val <a href="#val-nodetoindex">nodeToIndex</a> : t * int -&gt; int option
  val <a href="#val-indextonode">indexToNode</a> : t * int -&gt; int
  val <a href="#val-startofvehicle">startOfVehicle</a> : t * int -&gt; int
  val <a href="#val-endofvehicle">endOfVehicle</a> : t * int -&gt; int
  val <a href="#val-isstart">isStart</a> : t * int -&gt; bool
  val <a href="#val-isend">isEnd</a> : t * int -&gt; bool
  val <a href="#val-isvisit">isVisit</a> : t * int -&gt; bool
  val <a href="#val-visitindices">visitIndices</a> : t -&gt; int vector
  val <a href="#val-startvehicle">startVehicle</a> : t * int -&gt; int option
  val <a href="#val-endvehicle">endVehicle</a> : t * int -&gt; int option
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable node-to-index manager for a single- or multi-depot fleet.

### <a name="val-create"></a>`create`

```sml
val create : {numNodes : int, numVehicles : int, depot : int} -> t
```

`create {numNodes, numVehicles, depot}` builds a single-depot index manager.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on invalid counts, out-of-range `depot`, or exceeded default limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-create.numnodes"></a>`numNodes` | `int` |  |
| <a name="fld-create.numvehicles"></a>`numVehicles` | `int` |  |
| <a name="fld-create.depot"></a>`depot` | `int` |  |

### <a name="val-createwithdepots"></a>`createWithDepots`

```sml
val createWithDepots : {
  numNodes : int,
  numVehicles : int,
  starts : int vector,
  ends : int vector
} -> t
```

`createWithDepots {numNodes, numVehicles, starts, ends}` builds a multi-depot index manager.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on invalid counts, mismatched vector lengths, or out-of-range depots.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createwithdepots.numnodes"></a>`numNodes` | `int` |  |
| <a name="fld-createwithdepots.numvehicles"></a>`numVehicles` | `int` |  |
| <a name="fld-createwithdepots.starts"></a>`starts` | `int vector` |  |
| <a name="fld-createwithdepots.ends"></a>`ends` | `int vector` |  |

### <a name="val-createwithlimits"></a>`createWithLimits`

```sml
val createWithLimits : RoutingLimits.t -> {
  numNodes : int,
  numVehicles : int,
  starts : int vector,
  ends : int vector
} -> t
```

`createWithLimits lim spec` builds a multi-depot index manager enforcing `lim`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on invalid limits, invalid counts, or out-of-range depots.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createwithlimits.numnodes"></a>`numNodes` | `int` |  |
| <a name="fld-createwithlimits.numvehicles"></a>`numVehicles` | `int` |  |
| <a name="fld-createwithlimits.starts"></a>`starts` | `int vector` |  |
| <a name="fld-createwithlimits.ends"></a>`ends` | `int vector` |  |

### <a name="val-numnodes"></a>`numNodes`

```sml
val numNodes : t -> int
```

`numNodes mgr` returns the total number of user nodes (`0 .. numNodes mgr - 1`).

### <a name="val-numvehicles"></a>`numVehicles`

```sml
val numVehicles : t -> int
```

`numVehicles mgr` returns the number of vehicles (`0 .. numVehicles mgr - 1`).

### <a name="val-numindices"></a>`numIndices`

```sml
val numIndices : t -> int
```

`numIndices mgr` returns the total number of internal variable indices.

### <a name="val-nodetoindex"></a>`nodeToIndex`

```sml
val nodeToIndex : t * int -> int option
```

`nodeToIndex (mgr, node)` returns the internal index for `node`, or `NONE` if `node` is an end-only depot.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `InvalidNode` if `node` is out of range.

### <a name="val-indextonode"></a>`indexToNode`

```sml
val indexToNode : t * int -> int
```

`indexToNode (mgr, idx)` returns the user node identifier corresponding to internal index `idx`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `InvalidNode` if `idx` is out of range.

### <a name="val-startofvehicle"></a>`startOfVehicle`

```sml
val startOfVehicle : t * int -> int
```

`startOfVehicle (mgr, v)` returns the unique start variable index for vehicle `v`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `InvalidVehicle` if `v` is out of range.

### <a name="val-endofvehicle"></a>`endOfVehicle`

```sml
val endOfVehicle : t * int -> int
```

`endOfVehicle (mgr, v)` returns the unique end variable index for vehicle `v`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `InvalidVehicle` if `v` is out of range.

### <a name="val-isstart"></a>`isStart`

```sml
val isStart : t * int -> bool
```

`isStart (mgr, idx)` returns `true` iff `idx` is a vehicle start index.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `InvalidNode` if `idx` is out of range.

### <a name="val-isend"></a>`isEnd`

```sml
val isEnd : t * int -> bool
```

`isEnd (mgr, idx)` returns `true` iff `idx` is a vehicle end index.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `InvalidNode` if `idx` is out of range.

### <a name="val-isvisit"></a>`isVisit`

```sml
val isVisit : t * int -> bool
```

`isVisit (mgr, idx)` returns `true` iff `idx` is a regular visit index (neither start nor end).

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `InvalidNode` if `idx` is out of range.

### <a name="val-visitindices"></a>`visitIndices`

```sml
val visitIndices : t -> int vector
```

`visitIndices mgr` returns all non-start, non-end visit indices in ascending order.

### <a name="val-startvehicle"></a>`startVehicle`

```sml
val startVehicle : t * int -> int option
```

`startVehicle (mgr, idx)` returns `SOME v` if `idx` is the start index of vehicle `v`, else `NONE`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `InvalidNode` if `idx` is out of range.

### <a name="val-endvehicle"></a>`endVehicle`

```sml
val endVehicle : t * int -> int option
```

`endVehicle (mgr, idx)` returns `SOME v` if `idx` is the end index of vehicle `v`, else `NONE`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `InvalidNode` if `idx` is out of range.

## See also

[`ROUTING_ERROR`](../sig/ROUTING_ERROR.md), [`ROUTING_LIMITS`](../sig/ROUTING_LIMITS.md), [`ROUTING_MODEL`](../sig/ROUTING_MODEL.md)

---

<sub>Generated by runedoc from lib/math/routing/routing\_index\_sig.sml; do not edit.</sub>
