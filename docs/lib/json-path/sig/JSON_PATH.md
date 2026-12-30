# signature JSON_PATH

[JSONPath](../README.md) &rsaquo; Data formats &rsaquo; **JSON_PATH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/json/path/json\_path\_sig.sml](../../../../lib/json/path/json_path_sig.sml) |

## Synopsis

```sml
signature JSON_PATH
structure JsonPath :> JSON_PATH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`JsonPath`](../str/JsonPath.md) |  | [lib/json/path/json\_path.sml](../../../../lib/json/path/json_path.sml) |

RFC 9535 JSONPath query compiler and evaluator over `lib/json`.

Supports child, index, slice, wildcard, union, and recursive-descent
selectors, typed filter expressions, RFC 9485 I-Regexp `match`/`search` via
`lib/regex`, built-in functions ([`length`](../../basis/sig/LIST.md#val-length), `count`, `value`), RFC 9535
section 2.7 normalized paths, and bounded parser and evaluation limits.

## Interface

<pre>
signature JSON_PATH =
sig
  type <a href="#type-query">query</a>
  type <a href="#type-node">node</a> = {<a href="#fld-node.normalizedpath">normalizedPath</a> : string, <a href="#fld-node.value">value</a> : Json.value}
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxdepth">maxDepth</a> : int,
    <a href="#fld-limits.maxevalnodes">maxEvalNodes</a> : int
  }
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-parsewith">parseWith</a> : limits -&gt; string -&gt; query
  val <a href="#val-parse">parse</a> : string -&gt; query
  val <a href="#val-tostring">toString</a> : query -&gt; string
  val <a href="#val-querywith">queryWith</a> : limits -&gt; query * Json.value -&gt; Json.value list
  val <a href="#val-querynodeswith">queryNodesWith</a> : limits -&gt; query * Json.value -&gt; node list
  val <a href="#val-query">query</a> : query * Json.value -&gt; Json.value list
  val <a href="#val-querynodes">queryNodes</a> : query * Json.value -&gt; node list
  val <a href="#val-queryfirst">queryFirst</a> : query * Json.value -&gt; Json.value option
  val <a href="#val-exists">exists</a> : query * Json.value -&gt; bool
end
</pre>

### <a name="type-query"></a>`query`

```sml
type query
```

A compiled RFC 9535 JSONPath query.

### <a name="type-node"></a>`node`

```sml
type node = {normalizedPath : string, value : Json.value}
```

A matched node paired with its RFC 9535 section 2.7 normalized path.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-node.normalizedpath"></a>`normalizedPath` | `string` |  |
| <a name="fld-node.value"></a>`value` | `Json.value` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxDepth : int,
  maxEvalNodes : int
}
```

Parser nesting and evaluation work limits for untrusted queries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxdepth"></a>`maxDepth` | `int` | Maximum filter, parenthesis, and function nesting depth. |
| <a name="fld-limits.maxevalnodes"></a>`maxEvalNodes` | `int` | Maximum nodes visited or emitted per evaluation. |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default resource bounds (`maxDepth = 256`, `maxEvalNodes = 100000`).

**Example** `#maxDepth JsonPath.defaultLimits = 256 andalso #maxEvalNodes JsonPath.defaultLimits = 100000`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : limits -> string -> query
```

`parseWith lim s` compiles an RFC 9535 JSONPath query string under `lim`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) when `maxDepth` or `maxEvalNodes` in `lim` is not positive.

**Raises** [`JsonPos.JsonError`](../../json/sig/JSON_POS.md#exn-jsonerror) (`Path` or `Limit`) on syntax, type, or depth errors.

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> query
```

`parse s` compiles an RFC 9535 JSONPath query string (must begin with `$`).

**Raises** [`JsonPos.JsonError`](../../json/sig/JSON_POS.md#exn-jsonerror) (`Path` or `Limit`) on syntax, type, or depth errors.

**Example** `JsonPath.query (JsonPath.parse "$.a[1]", Json.Object [("a", Json.Array [Json.int 10, Json.int 20])]) = [Json.int 20]`

### <a name="val-tostring"></a>`toString`

```sml
val toString : query -> string
```

`toString q` returns the canonical source form of `q`.

### <a name="val-querywith"></a>`queryWith`

```sml
val queryWith : limits -> query * Json.value -> Json.value list
```

`queryWith lim (q, doc)` evaluates `q` against `doc` under `lim` and returns matched values.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) when `maxDepth` or `maxEvalNodes` in `lim` is not positive.

**Raises** [`JsonPos.JsonError`](../../json/sig/JSON_POS.md#exn-jsonerror) (`Limit`) when evaluation exceeds `maxEvalNodes`.

### <a name="val-querynodeswith"></a>`queryNodesWith`

```sml
val queryNodesWith : limits -> query * Json.value -> node list
```

`queryNodesWith lim (q, doc)` evaluates `q` against `doc` under `lim` and returns matched nodes.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) when `maxDepth` or `maxEvalNodes` in `lim` is not positive.

**Raises** [`JsonPos.JsonError`](../../json/sig/JSON_POS.md#exn-jsonerror) (`Limit`) when evaluation exceeds `maxEvalNodes`.

### <a name="val-query"></a>`query`

```sml
val query : query * Json.value -> Json.value list
```

`query (q, doc)` evaluates `q` against `doc` and returns matched values.

**Raises** [`JsonPos.JsonError`](../../json/sig/JSON_POS.md#exn-jsonerror) (`Limit`) when evaluation exceeds [`defaultLimits`](#val-defaultlimits).

### <a name="val-querynodes"></a>`queryNodes`

```sml
val queryNodes : query * Json.value -> node list
```

`queryNodes (q, doc)` evaluates `q` against `doc` and returns matched nodes.

Each matched node carries its RFC 9535 normalized path (`$['a'][1]`).

**Raises** [`JsonPos.JsonError`](../../json/sig/JSON_POS.md#exn-jsonerror) (`Limit`) when evaluation exceeds [`defaultLimits`](#val-defaultlimits).

### <a name="val-queryfirst"></a>`queryFirst`

```sml
val queryFirst : query * Json.value -> Json.value option
```

`queryFirst (q, doc)` returns the first matched value, or `NONE`.

**Raises** [`JsonPos.JsonError`](../../json/sig/JSON_POS.md#exn-jsonerror) (`Limit`) when evaluation exceeds [`defaultLimits`](#val-defaultlimits).

### <a name="val-exists"></a>`exists`

```sml
val exists : query * Json.value -> bool
```

`exists (q, doc)` is `true` iff `q` matches at least one node in `doc`.

**Raises** [`JsonPos.JsonError`](../../json/sig/JSON_POS.md#exn-jsonerror) (`Limit`) when evaluation exceeds [`defaultLimits`](#val-defaultlimits).

---

<sub>Generated by runedoc from lib/json/path/json\_path\_sig.sml; do not edit.</sub>
