# signature DOT_LIMITS

[DOT](../README.md) &rsaquo; Data formats &rsaquo; **DOT_LIMITS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/dot/dot\_limits\_sig.sml](../../../../lib/dot/dot_limits_sig.sml) |

## Synopsis

```sml
signature DOT_LIMITS
structure DotLimits :> DOT_LIMITS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DotLimits`](../str/DotLimits.md) | Resource caps and DoS guards for DOT lexing, parsing, HTML labels, and xdot. | [lib/dot/dot\_limits.sml](../../../../lib/dot/dot_limits.sml) |

Resource caps and DoS guards for DOT lexing, parsing, HTML labels, and xdot.

## Interface

<pre>
signature DOT_LIMITS =
sig
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxinputbytes">maxInputBytes</a> : int,
    <a href="#fld-limits.maxnodes">maxNodes</a> : int,
    <a href="#fld-limits.maxedges">maxEdges</a> : int,
    <a href="#fld-limits.maxsubgraphdepth">maxSubgraphDepth</a> : int,
    <a href="#fld-limits.maxchainlen">maxChainLen</a> : int,
    <a href="#fld-limits.maxhtmldepth">maxHtmlDepth</a> : int,
    <a href="#fld-limits.maxtablecells">maxTableCells</a> : int,
    <a href="#fld-limits.maxattrbytes">maxAttrBytes</a> : int,
    <a href="#fld-limits.maxxdotops">maxXdotOps</a> : int
  }
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-validate">validate</a> : limits -&gt; unit
  val <a href="#val-checkinputbytes">checkInputBytes</a> : limits * int -&gt; unit
  val <a href="#val-checknodes">checkNodes</a> : limits * int -&gt; unit
  val <a href="#val-checkedges">checkEdges</a> : limits * int -&gt; unit
  val <a href="#val-checksubgraphdepth">checkSubgraphDepth</a> : limits * int -&gt; unit
  val <a href="#val-checkchainlen">checkChainLen</a> : limits * int -&gt; unit
  val <a href="#val-checkhtmldepth">checkHtmlDepth</a> : limits * int -&gt; unit
  val <a href="#val-checktablecells">checkTableCells</a> : limits * int -&gt; unit
  val <a href="#val-checkattrbytes">checkAttrBytes</a> : limits * int -&gt; unit
  val <a href="#val-checkxdotops">checkXdotOps</a> : limits * int -&gt; unit
end
</pre>

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxInputBytes : int,
  maxNodes : int,
  maxEdges : int,
  maxSubgraphDepth : int,
  maxChainLen : int,
  maxHtmlDepth : int,
  maxTableCells : int,
  maxAttrBytes : int,
  maxXdotOps : int
}
```

Resource limits enforced across [`DotLex`](../str/DotLex.md), [`DotParse`](../str/DotParse.md), [`DotHtml`](../str/DotHtml.md), [`DotXdot`](../str/DotXdot.md), and [`DotGraph`](../str/DotGraph.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxinputbytes"></a>`maxInputBytes` | `int` |  |
| <a name="fld-limits.maxnodes"></a>`maxNodes` | `int` |  |
| <a name="fld-limits.maxedges"></a>`maxEdges` | `int` |  |
| <a name="fld-limits.maxsubgraphdepth"></a>`maxSubgraphDepth` | `int` |  |
| <a name="fld-limits.maxchainlen"></a>`maxChainLen` | `int` |  |
| <a name="fld-limits.maxhtmldepth"></a>`maxHtmlDepth` | `int` |  |
| <a name="fld-limits.maxtablecells"></a>`maxTableCells` | `int` |  |
| <a name="fld-limits.maxattrbytes"></a>`maxAttrBytes` | `int` |  |
| <a name="fld-limits.maxxdotops"></a>`maxXdotOps` | `int` |  |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default caps: 16 MiB input, 1M nodes, 2M edges, depth 128 subgraphs,
chain 4096, HTML depth 64, 50000 table cells, 1 MiB attrs, 1M xdot ops.

**Example** `#maxSubgraphDepth DotLimits.defaultLimits = 128 andalso #maxHtmlDepth DotLimits.defaultLimits = 64`

### <a name="val-validate"></a>`validate`

```sml
val validate : limits -> unit
```

`validate lim` checks that all fields in `lim` are non-negative.

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `InvalidArgument` if any limit is negative.

### <a name="val-checkinputbytes"></a>`checkInputBytes`

```sml
val checkInputBytes : limits * int -> unit
```

`checkInputBytes (lim, n)` verifies `0 <= n <= #maxInputBytes lim`.

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `LimitExceeded` if `n > #maxInputBytes lim`.

### <a name="val-checknodes"></a>`checkNodes`

```sml
val checkNodes : limits * int -> unit
```

`checkNodes (lim, n)` verifies `0 <= n <= #maxNodes lim`.

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `LimitExceeded` if `n > #maxNodes lim`.

### <a name="val-checkedges"></a>`checkEdges`

```sml
val checkEdges : limits * int -> unit
```

`checkEdges (lim, n)` verifies `0 <= n <= #maxEdges lim`.

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `LimitExceeded` if `n > #maxEdges lim`.

### <a name="val-checksubgraphdepth"></a>`checkSubgraphDepth`

```sml
val checkSubgraphDepth : limits * int -> unit
```

`checkSubgraphDepth (lim, d)` verifies `0 <= d <= #maxSubgraphDepth lim`.

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `LimitExceeded` if `d > #maxSubgraphDepth lim`.

### <a name="val-checkchainlen"></a>`checkChainLen`

```sml
val checkChainLen : limits * int -> unit
```

`checkChainLen (lim, n)` verifies `0 <= n <= #maxChainLen lim`.

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `LimitExceeded` if `n > #maxChainLen lim`.

### <a name="val-checkhtmldepth"></a>`checkHtmlDepth`

```sml
val checkHtmlDepth : limits * int -> unit
```

`checkHtmlDepth (lim, d)` verifies `0 <= d <= #maxHtmlDepth lim`.

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `LimitExceeded` if `d > #maxHtmlDepth lim`.

### <a name="val-checktablecells"></a>`checkTableCells`

```sml
val checkTableCells : limits * int -> unit
```

`checkTableCells (lim, n)` verifies `0 <= n <= #maxTableCells lim`.

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `LimitExceeded` if `n > #maxTableCells lim`.

### <a name="val-checkattrbytes"></a>`checkAttrBytes`

```sml
val checkAttrBytes : limits * int -> unit
```

`checkAttrBytes (lim, n)` verifies `0 <= n <= #maxAttrBytes lim`.

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `LimitExceeded` if `n > #maxAttrBytes lim`.

### <a name="val-checkxdotops"></a>`checkXdotOps`

```sml
val checkXdotOps : limits * int -> unit
```

`checkXdotOps (lim, n)` verifies `0 <= n <= #maxXdotOps lim`.

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `LimitExceeded` if `n > #maxXdotOps lim`.

---

<sub>Generated by runedoc from lib/dot/dot\_limits\_sig.sml; do not edit.</sub>
