# signature GRAPH_IO_LIMITS

[Graph Formats](../README.md) &rsaquo; Data formats &rsaquo; **GRAPH_IO_LIMITS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/graphio/graphio\_limits\_sig.sml](../../../../lib/graphio/graphio_limits_sig.sml) |

## Synopsis

```sml
signature GRAPH_IO_LIMITS
structure GraphIoLimits :> GRAPH_IO_LIMITS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphIoLimits`](../str/GraphIoLimits.md) | Shared pre-allocation resource caps and parser limits for `lib/graphio`. | [lib/graphio/graphio\_limits.sml](../../../../lib/graphio/graphio_limits.sml) |

Shared pre-allocation resource caps and parser limits for `lib/graphio`.

## Interface

<pre>
signature GRAPH_IO_LIMITS =
sig
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxnodes">maxNodes</a> : int,
    <a href="#fld-limits.maxedges">maxEdges</a> : int,
    <a href="#fld-limits.maxdepth">maxDepth</a> : int,
    <a href="#fld-limits.maxxmlbytes">maxXmlBytes</a> : int,
    <a href="#fld-limits.maxattrcount">maxAttrCount</a> : int
  }
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-strictlimits">strictLimits</a> : limits
  val <a href="#val-validate">validate</a> : limits -&gt; unit
  val <a href="#val-checknodes">checkNodes</a> : limits * int -&gt; unit
  val <a href="#val-checknodesinf">checkNodesInf</a> : limits * IntInf.int -&gt; unit
  val <a href="#val-checkedges">checkEdges</a> : limits * int -&gt; unit
  val <a href="#val-checkedgesinf">checkEdgesInf</a> : limits * IntInf.int -&gt; unit
  val <a href="#val-checkdepth">checkDepth</a> : limits * int -&gt; unit
  val <a href="#val-checkbytes">checkBytes</a> : limits * int -&gt; unit
  val <a href="#val-checkattrs">checkAttrs</a> : limits * int -&gt; unit
  val <a href="#val-tographlimits">toGraphLimits</a> : limits -&gt; GraphLimits.limits
  val <a href="#val-toxmlconfig">toXmlConfig</a> : limits -&gt; XmlConfig.config
  val <a href="#val-tojsonconfig">toJsonConfig</a> : limits -&gt; JsonConfig.config
end
</pre>

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxNodes : int,
  maxEdges : int,
  maxDepth : int,
  maxXmlBytes : int,
  maxAttrCount : int
}
```

Shared pre-allocation and nesting caps enforced by all graph format decoders.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxnodes"></a>`maxNodes` | `int` |  |
| <a name="fld-limits.maxedges"></a>`maxEdges` | `int` |  |
| <a name="fld-limits.maxdepth"></a>`maxDepth` | `int` |  |
| <a name="fld-limits.maxxmlbytes"></a>`maxXmlBytes` | `int` |  |
| <a name="fld-limits.maxattrcount"></a>`maxAttrCount` | `int` |  |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default resource caps allowing large graphs while blocking resource bombs.

**Example** `#maxNodes defaultLimits > 0 andalso #maxDepth defaultLimits > 0`

### <a name="val-strictlimits"></a>`strictLimits`

```sml
val strictLimits : limits
```

Strict resource caps suitable for untrusted network or user inputs.

**Example** `#maxNodes strictLimits <= #maxNodes defaultLimits`

### <a name="val-validate"></a>`validate`

```sml
val validate : limits -> unit
```

`validate lim` verifies that every cap in `lim` is non-negative.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) with `ValidationError` if any field is negative.

### <a name="val-checknodes"></a>`checkNodes`

```sml
val checkNodes : limits * int -> unit
```

`checkNodes (lim, n)` verifies `0 <= n <= #maxNodes lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on negative or overflowing node counts.

### <a name="val-checknodesinf"></a>`checkNodesInf`

```sml
val checkNodesInf : limits * IntInf.int -> unit
```

`checkNodesInf (lim, n)` verifies `0 <= n <= #maxNodes lim` using arbitrary-precision integers.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on negative or overflowing node counts.

### <a name="val-checkedges"></a>`checkEdges`

```sml
val checkEdges : limits * int -> unit
```

`checkEdges (lim, m)` verifies `0 <= m <= #maxEdges lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on negative or overflowing edge counts.

### <a name="val-checkedgesinf"></a>`checkEdgesInf`

```sml
val checkEdgesInf : limits * IntInf.int -> unit
```

`checkEdgesInf (lim, m)` verifies `0 <= m <= #maxEdges lim` using arbitrary-precision integers.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on negative or overflowing edge counts.

### <a name="val-checkdepth"></a>`checkDepth`

```sml
val checkDepth : limits * int -> unit
```

`checkDepth (lim, d)` verifies `0 <= d <= #maxDepth lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on negative or excessive nesting depth.

### <a name="val-checkbytes"></a>`checkBytes`

```sml
val checkBytes : limits * int -> unit
```

`checkBytes (lim, n)` verifies `0 <= n <= #maxXmlBytes lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on negative or excessive byte counts.

### <a name="val-checkattrs"></a>`checkAttrs`

```sml
val checkAttrs : limits * int -> unit
```

`checkAttrs (lim, n)` verifies `0 <= n <= #maxAttrCount lim`.

**Raises** [`GraphIoError.GraphIoError`](../sig/GRAPH_IO_ERROR.md#exn-graphioerror) on negative or excessive attribute counts.

### <a name="val-tographlimits"></a>`toGraphLimits`

```sml
val toGraphLimits : limits -> GraphLimits.limits
```

`toGraphLimits lim` translates `lim` into a [`GraphLimits.limits`](../../graph/sig/GRAPH_LIMITS.md#type-limits) record.

### <a name="val-toxmlconfig"></a>`toXmlConfig`

```sml
val toXmlConfig : limits -> XmlConfig.config
```

`toXmlConfig lim` builds a strict XXE-safe [`XmlConfig.config`](../../xml/sig/XML_CONFIG.md#type-config) bounded by `lim`.

### <a name="val-tojsonconfig"></a>`toJsonConfig`

```sml
val toJsonConfig : limits -> JsonConfig.config
```

`toJsonConfig lim` builds a strict [`JsonConfig.config`](../../json/sig/JSON_CONFIG.md#type-config) bounded by `lim`.

---

<sub>Generated by runedoc from lib/graphio/graphio\_limits\_sig.sml; do not edit.</sub>
