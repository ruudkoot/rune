# signature SGML_BUILD

[SGML](../README.md) &rsaquo; XML and Web &rsaquo; **SGML_BUILD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/sgml/sgml\_build\_sig.sml](../../../../lib/sgml/sgml_build_sig.sml) |

## Synopsis

```sml
signature SGML_BUILD
structure SgmlBuild :> SGML_BUILD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SgmlBuild`](../str/SgmlBuild.md) | Validating SML '97 combinators for authoring ISO 8879 SGML documents. | [lib/sgml/sgml\_build.sml](../../../../lib/sgml/sgml_build.sml) |

Validating SML '97 combinators for authoring ISO 8879 SGML documents,
elements, and fragments.

## Interface

<pre>
signature SGML_BUILD =
sig
  val <a href="#val-attr">attr</a> : string * string -&gt; Sgml.attribute
  val <a href="#val-tokenattr">tokenAttr</a> : string * string -&gt; Sgml.attribute
  val <a href="#val-idattr">idAttr</a> : string * string -&gt; Sgml.attribute
  val <a href="#val-boolattr">boolAttr</a> : string -&gt; Sgml.attribute
  val <a href="#val-el">el</a> : string -&gt; Sgml.attribute list -&gt; Sgml.node list -&gt; Sgml.element
  val <a href="#val-emptyel">emptyEl</a> : string -&gt; Sgml.attribute list -&gt; Sgml.element
  val <a href="#val-node">node</a> : Sgml.element -&gt; Sgml.node
  val <a href="#val-txt">txt</a> : string -&gt; Sgml.node
  val <a href="#val-sdata">sdata</a> : string * string -&gt; Sgml.node
  val <a href="#val-externaldata">externalData</a> : string -&gt; Sgml.node
  val <a href="#val-comment">comment</a> : string -&gt; Sgml.node
  val <a href="#val-pi">pi</a> : string -&gt; Sgml.node
  val <a href="#val-frag">frag</a> : Sgml.node list -&gt; Sgml.node list
  val <a href="#val-doc">doc</a> : Sgml.element -&gt; Sgml.document
  val <a href="#val-docwith">docWith</a> : {
    <a href="#fld-docwith.decl">decl</a> : SgmlDecl.decl,
    <a href="#fld-docwith.doctypename">doctypeName</a> : string option,
    <a href="#fld-docwith.publicid">publicId</a> : string option,
    <a href="#fld-docwith.systemid">systemId</a> : string option,
    <a href="#fld-docwith.dtd">dtd</a> : SgmlDtd.dtd,
    <a href="#fld-docwith.prolog">prolog</a> : Sgml.prolog_item list,
    <a href="#fld-docwith.epilog">epilog</a> : Sgml.prolog_item list
  } -&gt; Sgml.element -&gt; Sgml.document
  val <a href="#val-validate">validate</a> : Sgml.document -&gt; Sgml.document
end
</pre>

### <a name="val-attr"></a>`attr`

```sml
val attr : string * string -> Sgml.attribute
```

`attr (name, value)` builds a specified `CDATA` attribute.

**Example** `#name (SgmlBuild.attr ("id", "x1")) = "id"`

### <a name="val-tokenattr"></a>`tokenAttr`

```sml
val tokenAttr : string * string -> Sgml.attribute
```

`tokenAttr (name, value)` builds a specified `NMTOKEN` attribute.

### <a name="val-idattr"></a>`idAttr`

```sml
val idAttr : string * string -> Sgml.attribute
```

`idAttr (name, id)` builds a validated `ID` attribute.

### <a name="val-boolattr"></a>`boolAttr`

```sml
val boolAttr : string -> Sgml.attribute
```

`boolAttr token` builds a minimized name-token attribute (e.g. `NOWRAP`).

### <a name="val-el"></a>`el`

```sml
val el : string -> Sgml.attribute list -> Sgml.node list -> Sgml.element
```

`el gi attrs children` builds a validated [`Sgml.element`](../sig/SGML.md#type-element).

**Example** `#gi (SgmlBuild.el "P" [] [SgmlBuild.txt "hi"]) = "P"`

### <a name="val-emptyel"></a>`emptyEl`

```sml
val emptyEl : string -> Sgml.attribute list -> Sgml.element
```

`emptyEl gi attrs` builds an empty [`Sgml.element`](../sig/SGML.md#type-element).

### <a name="val-node"></a>`node`

```sml
val node : Sgml.element -> Sgml.node
```

`node e` wraps element `e` as `Sgml.Element e`.

### <a name="val-txt"></a>`txt`

```sml
val txt : string -> Sgml.node
```

`txt s` builds a `Sgml.Text s` node.

### <a name="val-sdata"></a>`sdata`

```sml
val sdata : string * string -> Sgml.node
```

`sdata (entityName, text)` builds a [`Sgml.Sdata`](../sig/SGML.md#con-sdata) node.

### <a name="val-externaldata"></a>`externalData`

```sml
val externalData : string -> Sgml.node
```

`externalData entityName` builds a [`Sgml.ExternalData`](../sig/SGML.md#con-externaldata) reference node.

### <a name="val-comment"></a>`comment`

```sml
val comment : string -> Sgml.node
```

`comment s` builds a validated `Sgml.Comment s` node (rejecting `"--"`).

### <a name="val-pi"></a>`pi`

```sml
val pi : string -> Sgml.node
```

`pi data` builds a validated `Sgml.PI data` node.

### <a name="val-frag"></a>`frag`

```sml
val frag : Sgml.node list -> Sgml.node list
```

`frag nodes` coalesces adjacent [`Text`](../../basis/str/Text.md) nodes and drops empty `Text ""`.

### <a name="val-doc"></a>`doc`

```sml
val doc : Sgml.element -> Sgml.document
```

`doc root` wraps `root` in a default [`Sgml.document`](../sig/SGML.md#type-document).

### <a name="val-docwith"></a>`docWith`

```sml
val docWith : {
  decl : SgmlDecl.decl,
  doctypeName : string option,
  publicId : string option,
  systemId : string option,
  dtd : SgmlDtd.dtd,
  prolog : Sgml.prolog_item list,
  epilog : Sgml.prolog_item list
} -> Sgml.element -> Sgml.document
```

`docWith opts root` wraps `root` with explicit declaration, DOCTYPE, DTD,
prolog, and epilog.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-docwith.decl"></a>`decl` | `SgmlDecl.decl` |  |
| <a name="fld-docwith.doctypename"></a>`doctypeName` | `string option` |  |
| <a name="fld-docwith.publicid"></a>`publicId` | `string option` |  |
| <a name="fld-docwith.systemid"></a>`systemId` | `string option` |  |
| <a name="fld-docwith.dtd"></a>`dtd` | `SgmlDtd.dtd` |  |
| <a name="fld-docwith.prolog"></a>`prolog` | `Sgml.prolog_item list` |  |
| <a name="fld-docwith.epilog"></a>`epilog` | `Sgml.prolog_item list` |  |

### <a name="val-validate"></a>`validate`

```sml
val validate : Sgml.document -> Sgml.document
```

`validate d` validates `d` against its attached [`SgmlDecl.decl`](../sig/SGML_DECL.md#type-decl) and
[`SgmlDtd.dtd`](../sig/SGML_DTD.md#type-dtd), returning `d` or raising [`SgmlPos.SgmlError`](../sig/SGML_POS.md#exn-sgmlerror).

---

<sub>Generated by runedoc from lib/sgml/sgml\_build\_sig.sml; do not edit.</sub>
