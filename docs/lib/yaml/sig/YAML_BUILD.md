# signature YAML_BUILD

[YAML](../README.md) &rsaquo; Data formats &rsaquo; **YAML_BUILD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/yaml/yaml\_build\_sig.sml](../../../../lib/yaml/yaml_build_sig.sml) |

## Synopsis

```sml
signature YAML_BUILD
structure YamlBuild :> YAML_BUILD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`YamlBuild`](../str/YamlBuild.md) |  | [lib/yaml/yaml\_build.sml](../../../../lib/yaml/yaml_build.sml) |

Validating SML '97 combinators for constructing YAML values, styled nodes,
anchored graphs, and multi-document streams.

Every combinator validates UTF-8 scalar text, anchor names, and tag syntax
so emitted YAML is guaranteed well-formed.

## Contents

[Yaml.value combinators](#yamlvalue-combinators) &middot;
[Styled YamlNode combinators (styles, tags, anchors, aliases)](#styled-yamlnode-combinators-styles-tags-anchors-aliases)

## Interface

<pre>
signature YAML_BUILD =
sig
  val <a href="#val-null">null</a> : Yaml.value
  val <a href="#val-bool">bool</a> : bool -&gt; Yaml.value
  val <a href="#val-int">int</a> : int -&gt; Yaml.value
  val <a href="#val-intinf">intInf</a> : IntInf.int -&gt; Yaml.value
  val <a href="#val-real">real</a> : real -&gt; Yaml.value
  val <a href="#val-str">str</a> : string -&gt; Yaml.value
  val <a href="#val-bytes">bytes</a> : Word8Vector.vector -&gt; Yaml.value
  val <a href="#val-date">date</a> : CivilDate.t -&gt; Yaml.value
  val <a href="#val-plaindatetime">plainDateTime</a> : DateTime.plain -&gt; Yaml.value
  val <a href="#val-zoneddatetime">zonedDateTime</a> : {<a href="#fld-zoneddatetime.instant">instant</a> : DateTime.instant, <a href="#fld-zoneddatetime.offsetsec">offsetSec</a> : int} -&gt; Yaml.value
  val <a href="#val-seq">seq</a> : Yaml.value list -&gt; Yaml.value
  val <a href="#val-field">field</a> : string * Yaml.value -&gt; (Yaml.value * Yaml.value) list
  val <a href="#val-optfield">optField</a> : string * Yaml.value option -&gt; (Yaml.value * Yaml.value) list
  val <a href="#val-map">map</a> : (Yaml.value * Yaml.value) list list -&gt; Yaml.value
  val <a href="#val-mapraw">mapRaw</a> : (Yaml.value * Yaml.value) list -&gt; Yaml.value
  val <a href="#val-nplain">nPlain</a> : string -&gt; YamlNode.node
  val <a href="#val-nsingle">nSingle</a> : string -&gt; YamlNode.node
  val <a href="#val-ndouble">nDouble</a> : string -&gt; YamlNode.node
  val <a href="#val-nliteral">nLiteral</a> : YamlSchema.chomp -&gt; string -&gt; YamlNode.node
  val <a href="#val-nfolded">nFolded</a> : YamlSchema.chomp -&gt; string -&gt; YamlNode.node
  val <a href="#val-nseq">nSeq</a> : YamlNode.node list -&gt; YamlNode.node
  val <a href="#val-nflowseq">nFlowSeq</a> : YamlNode.node list -&gt; YamlNode.node
  val <a href="#val-nmap">nMap</a> : (YamlNode.node * YamlNode.node) list -&gt; YamlNode.node
  val <a href="#val-nflowmap">nFlowMap</a> : (YamlNode.node * YamlNode.node) list -&gt; YamlNode.node
  val <a href="#val-ntagged">nTagged</a> : string * YamlNode.node -&gt; YamlNode.node
  val <a href="#val-nanchored">nAnchored</a> : string * YamlNode.node -&gt; YamlNode.node
  val <a href="#val-nalias">nAlias</a> : string -&gt; YamlNode.node
  val <a href="#val-ndoc">nDoc</a> : YamlNode.node -&gt; YamlNode.document
  val <a href="#val-nstream">nStream</a> : YamlNode.document list -&gt; YamlNode.stream
end
</pre>

## Yaml.value combinators

### <a name="val-null"></a>`null`

```sml
val null : Yaml.value
```

The YAML null value.

### <a name="val-bool"></a>`bool`

```sml
val bool : bool -> Yaml.value
```

`bool b` constructs `Yaml.Bool b`.

### <a name="val-int"></a>`int`

```sml
val int : int -> Yaml.value
```

`int n` constructs `Yaml.Int (IntInf.fromInt n)`.

### <a name="val-intinf"></a>`intInf`

```sml
val intInf : IntInf.int -> Yaml.value
```

`intInf n` constructs `Yaml.Int n`.

### <a name="val-real"></a>`real`

```sml
val real : real -> Yaml.value
```

`real x` constructs `Yaml.Float x`.

### <a name="val-str"></a>`str`

```sml
val str : string -> Yaml.value
```

`str s` constructs a validated UTF-8 `Yaml.String s`.

**Raises** [`YamlPos.YamlError`](../sig/YAML_POS.md#exn-yamlerror) (`Serialization`) if `s` is ill-formed UTF-8.

### <a name="val-bytes"></a>`bytes`

```sml
val bytes : Word8Vector.vector -> Yaml.value
```

`bytes b` constructs `Yaml.Bytes b`.

### <a name="val-date"></a>`date`

```sml
val date : CivilDate.t -> Yaml.value
```

`date d` constructs `Yaml.Timestamp (Yaml.Date d)`.

### <a name="val-plaindatetime"></a>`plainDateTime`

```sml
val plainDateTime : DateTime.plain -> Yaml.value
```

`plainDateTime p` constructs `Yaml.Timestamp (Yaml.PlainDateTime p)`.

### <a name="val-zoneddatetime"></a>`zonedDateTime`

```sml
val zonedDateTime : {instant : DateTime.instant, offsetSec : int} -> Yaml.value
```

`zonedDateTime z` constructs `Yaml.Timestamp (Yaml.ZonedDateTime z)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-zoneddatetime.instant"></a>`instant` | `DateTime.instant` |  |
| <a name="fld-zoneddatetime.offsetsec"></a>`offsetSec` | `int` |  |

### <a name="val-seq"></a>`seq`

```sml
val seq : Yaml.value list -> Yaml.value
```

`seq vs` constructs `Yaml.Seq vs`.

### <a name="val-field"></a>`field`

```sml
val field : string * Yaml.value -> (Yaml.value * Yaml.value) list
```

`field (k, v)` creates a `(Yaml.String k, v)` mapping entry.

### <a name="val-optfield"></a>`optField`

```sml
val optField : string * Yaml.value option -> (Yaml.value * Yaml.value) list
```

`optField (k, vo)` creates a single mapping entry when `vo = SOME v`, or `[]`.

### <a name="val-map"></a>`map`

```sml
val map : (Yaml.value * Yaml.value) list list -> Yaml.value
```

`map entries` builds a [`Yaml.Map`](../sig/YAML.md#con-map) by concatenating field lists.

**Example** `case Yaml.getField ("port", YamlBuild.map [YamlBuild.field ("port", YamlBuild.int 8080)]) of SOME v => Yaml.equal (v, Yaml.Int (IntInf.fromInt 8080)) | NONE => false`

### <a name="val-mapraw"></a>`mapRaw`

```sml
val mapRaw : (Yaml.value * Yaml.value) list -> Yaml.value
```

`mapRaw entries` builds a [`Yaml.Map`](../sig/YAML.md#con-map) with arbitrary YAML key values.

## Styled YamlNode combinators (styles, tags, anchors, aliases)

### <a name="val-nplain"></a>`nPlain`

```sml
val nPlain : string -> YamlNode.node
```

`nPlain s` constructs a plain-style [`YamlNode.Scalar`](../sig/YAML_NODE.md#con-scalar).

### <a name="val-nsingle"></a>`nSingle`

```sml
val nSingle : string -> YamlNode.node
```

`nSingle s` constructs a single-quoted [`YamlNode.Scalar`](../sig/YAML_NODE.md#con-scalar).

### <a name="val-ndouble"></a>`nDouble`

```sml
val nDouble : string -> YamlNode.node
```

`nDouble s` constructs a double-quoted [`YamlNode.Scalar`](../sig/YAML_NODE.md#con-scalar).

### <a name="val-nliteral"></a>`nLiteral`

```sml
val nLiteral : YamlSchema.chomp -> string -> YamlNode.node
```

`nLiteral chomp s` constructs a literal block (`|`) scalar with chomping `chomp`.

### <a name="val-nfolded"></a>`nFolded`

```sml
val nFolded : YamlSchema.chomp -> string -> YamlNode.node
```

`nFolded chomp s` constructs a folded block (`>`) scalar with chomping `chomp`.

### <a name="val-nseq"></a>`nSeq`

```sml
val nSeq : YamlNode.node list -> YamlNode.node
```

`nSeq items` constructs a block-style [`YamlNode.Seq`](../sig/YAML_NODE.md#con-seq).

### <a name="val-nflowseq"></a>`nFlowSeq`

```sml
val nFlowSeq : YamlNode.node list -> YamlNode.node
```

`nFlowSeq items` constructs a flow-style (`[...]`) [`YamlNode.Seq`](../sig/YAML_NODE.md#con-seq).

### <a name="val-nmap"></a>`nMap`

```sml
val nMap : (YamlNode.node * YamlNode.node) list -> YamlNode.node
```

`nMap entries` constructs a block-style [`YamlNode.Map`](../sig/YAML_NODE.md#con-map).

### <a name="val-nflowmap"></a>`nFlowMap`

```sml
val nFlowMap : (YamlNode.node * YamlNode.node) list -> YamlNode.node
```

`nFlowMap entries` constructs a flow-style (`{...}`) [`YamlNode.Map`](../sig/YAML_NODE.md#con-map).

### <a name="val-ntagged"></a>`nTagged`

```sml
val nTagged : string * YamlNode.node -> YamlNode.node
```

`nTagged (tag, n)` attaches validated tag URI `tag` to node `n`.

### <a name="val-nanchored"></a>`nAnchored`

```sml
val nAnchored : string * YamlNode.node -> YamlNode.node
```

`nAnchored (name, n)` attaches validated anchor `&name` to node `n`.

### <a name="val-nalias"></a>`nAlias`

```sml
val nAlias : string -> YamlNode.node
```

`nAlias name` constructs a validated `*name` alias node.

### <a name="val-ndoc"></a>`nDoc`

```sml
val nDoc : YamlNode.node -> YamlNode.document
```

`nDoc root` wraps `root` in a [`YamlNode.document`](../sig/YAML_NODE.md#type-document).

### <a name="val-nstream"></a>`nStream`

```sml
val nStream : YamlNode.document list -> YamlNode.stream
```

`nStream docs` wraps `docs` in a UTF-8 [`YamlNode.stream`](../sig/YAML_NODE.md#type-stream).

---

<sub>Generated by runedoc from lib/yaml/yaml\_build\_sig.sml; do not edit.</sub>
