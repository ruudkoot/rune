# signature YAML_PATH

[YAML](../README.md) &rsaquo; Data formats &rsaquo; **YAML_PATH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/yaml/yaml\_path\_sig.sml](../../../../lib/yaml/yaml_path_sig.sml) |

## Synopsis

```sml
signature YAML_PATH
structure YamlPath :> YAML_PATH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`YamlPath`](../str/YamlPath.md) |  | [lib/yaml/yaml\_path.sml](../../../../lib/yaml/yaml_path.sml) |

Typed YAML path expressions supporting RFC 6901 JSON Pointer and dot/yq
navigation syntax for querying and surgically updating YAML documents.

## Interface

<pre>
signature YAML_PATH =
sig
  datatype <a href="#type-segment">segment</a> =
      <a href="#con-key">Key</a> of string
    | <a href="#con-valuekey">ValueKey</a> of Yaml.value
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
  val <a href="#val-parsejsonpointer">parseJsonPointer</a> : string -&gt; path
  val <a href="#val-tojsonpointer">toJsonPointer</a> : path -&gt; string
  val <a href="#val-parsedot">parseDot</a> : string -&gt; path
  val <a href="#val-todot">toDot</a> : path -&gt; string
  val <a href="#val-get">get</a> : path * Yaml.value -&gt; Yaml.value option
  val <a href="#val-getall">getAll</a> : path * Yaml.value -&gt; Yaml.value list
  val <a href="#val-exists">exists</a> : path * Yaml.value -&gt; bool
end
</pre>

### <a name="type-segment"></a>`segment`

```sml
datatype segment =
    Key of string
  | ValueKey of Yaml.value
  | Index of int
  | Append
  | Wildcard
  | Recursive
```

A single navigation step in a YAML path.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-key"></a>`Key` | `string` | String mapping key, e.g. `.services` or `/services`. |
| <a name="con-valuekey"></a>`ValueKey` | `Yaml.value` | Arbitrary non-string YAML mapping key. |
| <a name="con-index"></a>`Index` | `int` | 0-based (or negative from-end) sequence index. |
| <a name="con-append"></a>`Append` |  | RFC 6901 `/-` append-to-sequence target. |
| <a name="con-wildcard"></a>`Wildcard` |  | `[]` or `.*`: all sequence items or mapping values. |
| <a name="con-recursive"></a>`Recursive` |  | `..`: recursive descent over all descendant nodes. |

### <a name="type-path"></a>`path`

```sml
type path
```

A compiled path sequence from document root to target node(s).

### <a name="val-root"></a>`root`

```sml
val root : path
```

The root path (zero segments).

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

`append p` appends the [`Append`](#con-append) (`-`) segment to `p`.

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

`equal (p1, p2)` tests path equality using [`Yaml.equal`](../sig/YAML.md#val-equal) on [`ValueKey`](#con-valuekey)s.

### <a name="val-parsejsonpointer"></a>`parseJsonPointer`

```sml
val parseJsonPointer : string -> path
```

`parseJsonPointer s` parses an RFC 6901 JSON Pointer (`""`, `"/a/b/0"`,
`"/a~1b/c~0d/-"`).

**Raises** [`YamlPos.YamlError`](../sig/YAML_POS.md#exn-yamlerror) (`Path`) on missing leading `/` or invalid `~` escape.

**Example** `YamlPath.toJsonPointer (YamlPath.parseJsonPointer "/a/b/0") = "/a/b/0"`

### <a name="val-tojsonpointer"></a>`toJsonPointer`

```sml
val toJsonPointer : path -> string
```

`toJsonPointer p` renders a concrete string/index/append path as RFC 6901.

**Raises** [`YamlPos.YamlError`](../sig/YAML_POS.md#exn-yamlerror) (`Path`) if `p` contains wildcards or non-string keys.

### <a name="val-parsedot"></a>`parseDot`

```sml
val parseDot : string -> path
```

`parseDot s` parses a dot/yq path expression (`"."`, `".services.web.ports[0]"`,
`".items[].name"`, `".\"a.b\"[-1]"`).

**Raises** [`YamlPos.YamlError`](../sig/YAML_POS.md#exn-yamlerror) (`Path`) on invalid syntax.

**Example** `YamlPath.toDot (YamlPath.parseDot ".services.web.ports[0]") = ".services.web.ports[0]"`

### <a name="val-todot"></a>`toDot`

```sml
val toDot : path -> string
```

`toDot p` renders `p` in canonical dot/yq syntax.

### <a name="val-get"></a>`get`

```sml
val get : path * Yaml.value -> Yaml.value option
```

`get (p, v)` evaluates concrete path `p` against `v`, returning `SOME target`
or `NONE`.

### <a name="val-getall"></a>`getAll`

```sml
val getAll : path * Yaml.value -> Yaml.value list
```

`getAll (p, v)` evaluates general path `p` (including wildcards and
recursive descent) against `v`, returning all matched values in document order.

### <a name="val-exists"></a>`exists`

```sml
val exists : path * Yaml.value -> bool
```

`exists (p, v)` is `true` iff `p` matches at least one node in `v`.

---

<sub>Generated by runedoc from lib/yaml/yaml\_path\_sig.sml; do not edit.</sub>
