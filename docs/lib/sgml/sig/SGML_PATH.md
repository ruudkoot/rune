# signature SGML_PATH

[SGML](../README.md) &rsaquo; XML and Web &rsaquo; **SGML_PATH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/sgml/sgml\_path\_sig.sml](../../../../lib/sgml/sgml_path_sig.sml) |

## Synopsis

```sml
signature SGML_PATH
structure SgmlPath :> SGML_PATH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SgmlPath`](../str/SgmlPath.md) | Structural addressing over SGML trees: \#id, /gi\[n\]/@attr, ^(dtd)/..., and 1-based HyTime treeloc coordinates. | [lib/sgml/sgml\_path.sml](../../../../lib/sgml/sgml_path.sml) |

Structural addressing over SGML trees and lossless CST documents.

Supports `#id` (`nameloc`), `/gi[n]/@attr`, concurrent instance `^(dtd)/...`,
and 1-based integer `treeloc` coordinates for future HyTime/DSSSL alignment.

## Interface

<pre>
signature SGML_PATH =
sig
  datatype <a href="#type-step">step</a> =
      <a href="#con-byid">ById</a> of string
    | <a href="#con-childgi">ChildGi</a> of string * int option
    | <a href="#con-childindex">ChildIndex</a> of int
    | <a href="#con-attr">Attr</a> of string
    | <a href="#con-textnode">TextNode</a> of int
    | <a href="#con-commentnode">CommentNode</a> of int
    | <a href="#con-pinode">PINode</a> of int
    | <a href="#con-concur">Concur</a> of string
  type <a href="#type-path">path</a> = step list
  val <a href="#val-parse">parse</a> : string -&gt; path
  val <a href="#val-tostring">toString</a> : path -&gt; string
  val <a href="#val-treeloc">treeLoc</a> : int list -&gt; path
  val <a href="#val-get">get</a> : path * Sgml.document -&gt; Sgml.element option
  val <a href="#val-getall">getAll</a> : path * Sgml.document -&gt; Sgml.element list
  val <a href="#val-exists">exists</a> : path * Sgml.document -&gt; bool
  val <a href="#val-findelements">findElements</a> : path -&gt; Sgml.document -&gt; Sgml.element list
  val <a href="#val-findfirst">findFirst</a> : path -&gt; Sgml.document -&gt; Sgml.element option
  val <a href="#val-findattr">findAttr</a> : path -&gt; Sgml.document -&gt; string option
end
</pre>

### <a name="type-step"></a>`step`

```sml
datatype step =
    ById of string
  | ChildGi of string * int option
  | ChildIndex of int
  | Attr of string
  | TextNode of int
  | CommentNode of int
  | PINode of int
  | Concur of string
```

A single addressing step in an SGML structural path.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-byid"></a>`ById` | `string` |  |
| <a name="con-childgi"></a>`ChildGi` | `string * int option` |  |
| <a name="con-childindex"></a>`ChildIndex` | `int` |  |
| <a name="con-attr"></a>`Attr` | `string` |  |
| <a name="con-textnode"></a>`TextNode` | `int` |  |
| <a name="con-commentnode"></a>`CommentNode` | `int` |  |
| <a name="con-pinode"></a>`PINode` | `int` |  |
| <a name="con-concur"></a>`Concur` | `string` |  |

### <a name="type-path"></a>`path`

```sml
type path = step list
```

A sequence of addressing steps from document root or `#id` anchor.

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> path
```

`parse s` parses a structural path string (e.g. `"/book/chapter[2]/title"`
or `"#intro/para[1]/@id"`).

**Example** `SgmlPath.toString (SgmlPath.parse "/book/chapter[2]/title") = "/book/chapter[2]/title"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : path -> string
```

`toString p` formats `p` in canonical path syntax.

### <a name="val-treeloc"></a>`treeLoc`

```sml
val treeLoc : int list -> path
```

`treeLoc coords` builds a HyTime-compatible 1-based child-index path.

**Example** `SgmlPath.treeLoc [1, 2] = [SgmlPath.ChildIndex 1, SgmlPath.ChildIndex 2]`

### <a name="val-get"></a>`get`

```sml
val get : path * Sgml.document -> Sgml.element option
```

`get (p, doc)` returns the first element matching `p`, or `NONE`.

### <a name="val-getall"></a>`getAll`

```sml
val getAll : path * Sgml.document -> Sgml.element list
```

`getAll (p, doc)` returns all elements matching `p` in document order.

### <a name="val-exists"></a>`exists`

```sml
val exists : path * Sgml.document -> bool
```

`exists (p, doc)` is `true` iff `p` matches at least one element (or
attribute when `p` ends in `@attr`) in `doc`.

**Example** `SgmlPath.exists (SgmlPath.parse "/doc/p", Sgml.parseWith SgmlConfig.webSgml "<doc><p>hi</p></doc>")`

### <a name="val-findelements"></a>`findElements`

```sml
val findElements : path -> Sgml.document -> Sgml.element list
```

`findElements p doc` returns all elements matching `p` in document order.

### <a name="val-findfirst"></a>`findFirst`

```sml
val findFirst : path -> Sgml.document -> Sgml.element option
```

`findFirst p doc` returns the first element matching `p`, or `NONE`.

### <a name="val-findattr"></a>`findAttr`

```sml
val findAttr : path -> Sgml.document -> string option
```

`findAttr p doc` returns the attribute value selected by an `@attr` path.

---

<sub>Generated by runedoc from lib/sgml/sgml\_path\_sig.sml; do not edit.</sub>
