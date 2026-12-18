# signature TOML_PATH

[TOML](../README.md) &rsaquo; Data formats &rsaquo; **TOML_PATH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/toml/toml\_path\_sig.sml](../../../../lib/toml/toml_path_sig.sml) |

## Synopsis

```sml
signature TOML_PATH
structure TomlPath :> TOML_PATH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TomlPath`](../str/TomlPath.md) |  | [lib/toml/toml\_path.sml](../../../../lib/toml/toml_path.sml) |

Typed TOML path expressions supporting native TOML dotted-key + index syntax
and RFC 6901 JSON Pointer for querying and surgically updating TOML documents.

## Interface

<pre>
signature TOML_PATH =
sig
  datatype <a href="#type-segment">segment</a> =
      <a href="#con-key">Key</a> of string
    | <a href="#con-index">Index</a> of int
    | <a href="#con-append">Append</a>
    | <a href="#con-wildcard">Wildcard</a>
    | <a href="#con-recursive">Recursive</a>
  type <a href="#type-path">path</a>
  val <a href="#val-root">root</a> : path
  val <a href="#val-fromsegments">fromSegments</a> : segment list -&gt; path
  val <a href="#val-segments">segments</a> : path -&gt; segment list
  val <a href="#val-child">child</a> : path * string -&gt; path
  val <a href="#val-index">index</a> : path * int -&gt; path
  val <a href="#val-append">append</a> : path -&gt; path
  val <a href="#val-concat">concat</a> : path * path -&gt; path
  val <a href="#val-isconcrete">isConcrete</a> : path -&gt; bool
  val <a href="#val-equal">equal</a> : path * path -&gt; bool
  val <a href="#val-parse">parse</a> : string -&gt; path
  val <a href="#val-tostring">toString</a> : path -&gt; string
  val <a href="#val-parsejsonpointer">parseJsonPointer</a> : string -&gt; path
  val <a href="#val-tojsonpointer">toJsonPointer</a> : path -&gt; string
  val <a href="#val-get">get</a> : path * Toml.value -&gt; Toml.value option
  val <a href="#val-getall">getAll</a> : path * Toml.value -&gt; Toml.value list
  val <a href="#val-exists">exists</a> : path * Toml.value -&gt; bool
end
</pre>

### <a name="type-segment"></a>`segment`

```sml
datatype segment =
    Key of string
  | Index of int
  | Append
  | Wildcard
  | Recursive
```

A single navigation step in a TOML path.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-key"></a>`Key` | `string` | Table key segment, e.g. `package` or `"serde.json"`. |
| <a name="con-index"></a>`Index` | `int` | 0-based (or negative from-end) array / array-of-tables index. |
| <a name="con-append"></a>`Append` |  | Append-to-array (`-` in RFC 6901) target. |
| <a name="con-wildcard"></a>`Wildcard` |  | `[]` or `.*`: all array elements or all table values. |
| <a name="con-recursive"></a>`Recursive` |  | `..`: recursive descent over all descendant values. |

### <a name="type-path"></a>`path`

```sml
type path
```

A compiled path sequence from document root to target node(s).

### <a name="val-root"></a>`root`

```sml
val root : path
```

The root path (zero segments, targeting the root table).

### <a name="val-fromsegments"></a>`fromSegments`

```sml
val fromSegments : segment list -> path
```

`fromSegments segs` builds a [`path`](#type-path) from explicit segments.

### <a name="val-segments"></a>`segments`

```sml
val segments : path -> segment list
```

`segments p` returns the segment list of `p`.

### <a name="val-child"></a>`child`

```sml
val child : path * string -> path
```

`child (p, k)` appends `Key k` to `p`.

### <a name="val-index"></a>`index`

```sml
val index : path * int -> path
```

`index (p, i)` appends `Index i` to `p`.

### <a name="val-append"></a>`append`

```sml
val append : path -> path
```

`append p` appends the [`Append`](#con-append) segment to `p`.

### <a name="val-concat"></a>`concat`

```sml
val concat : path * path -> path
```

`concat (p1, p2)` concatenates `p1` followed by `p2`.

### <a name="val-isconcrete"></a>`isConcrete`

```sml
val isConcrete : path -> bool
```

`isConcrete p` is `true` iff `p` contains no [`Wildcard`](#con-wildcard) or [`Recursive`](#con-recursive)
segments (valid as a single-target update path).

### <a name="val-equal"></a>`equal`

```sml
val equal : path * path -> bool
```

`equal (p1, p2)` tests structural path equality.

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> path
```

`parse s` parses a native TOML path (`""`, `"package.version"`,
`"dependencies.\"serde-json\".features[0]"`, `"bin[-1].name"`,
`"products[].price"`).

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) (`Path`) on invalid syntax.

**Example** `TomlPath.toString (TomlPath.parse "package.version") = "package.version"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : path -> string
```

`toString p` renders `p` in canonical TOML path syntax.

### <a name="val-parsejsonpointer"></a>`parseJsonPointer`

```sml
val parseJsonPointer : string -> path
```

`parseJsonPointer s` parses an RFC 6901 JSON Pointer (`""`, `"/package/name"`,
`"/bin/0/name"`, `"/a~1b/c~0d/-"`).

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) (`Path`) on missing leading `/` or bad `~` escape.

**Example** `TomlPath.toJsonPointer (TomlPath.parseJsonPointer "/package/name") = "/package/name"`

### <a name="val-tojsonpointer"></a>`toJsonPointer`

```sml
val toJsonPointer : path -> string
```

`toJsonPointer p` renders a concrete path as RFC 6901 JSON Pointer.

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) (`Path`) if `p` contains wildcards or recursion.

### <a name="val-get"></a>`get`

```sml
val get : path * Toml.value -> Toml.value option
```

`get (p, v)` evaluates concrete path `p` against `v`, returning `SOME target`
or `NONE`.

### <a name="val-getall"></a>`getAll`

```sml
val getAll : path * Toml.value -> Toml.value list
```

`getAll (p, v)` evaluates general path `p` (including wildcards and
recursive descent) against `v`, returning all matched values in document order.

### <a name="val-exists"></a>`exists`

```sml
val exists : path * Toml.value -> bool
```

`exists (p, v)` is `true` iff `p` matches at least one value in `v`.

---

<sub>Generated by runedoc from lib/toml/toml\_path\_sig.sml; do not edit.</sub>
