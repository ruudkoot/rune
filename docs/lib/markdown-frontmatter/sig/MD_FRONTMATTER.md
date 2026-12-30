# signature MD_FRONTMATTER

[Markdown Frontmatter](../README.md) &rsaquo; Text and terminals &rsaquo; **MD_FRONTMATTER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/markdown/frontmatter/md\_frontmatter\_sig.sml](../../../../lib/markdown/frontmatter/md_frontmatter_sig.sml) |

## Synopsis

```sml
signature MD_FRONTMATTER
structure MdFrontmatter :> MD_FRONTMATTER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MdFrontmatter`](../str/MdFrontmatter.md) |  | [lib/markdown/frontmatter/md\_frontmatter.sml](../../../../lib/markdown/frontmatter/md_frontmatter.sml) |

Typed YAML/TOML/JSON frontmatter bridges, lossless updaters, constructors,
and JSON AST export over `lib/markdown`.

Keeps `lib/json`, `lib/yaml`, and `lib/toml` decoupled from core
`lib/markdown` while providing typed extraction ([`yamlFrontmatter`](#val-yamlfrontmatter),
[`tomlFrontmatter`](#val-tomlfrontmatter), [`jsonFrontmatter`](#val-jsonfrontmatter)), lossless CST updates
([`updateYamlFrontmatter`](#val-updateyamlfrontmatter), [`updateTomlFrontmatter`](#val-updatetomlfrontmatter), [`updateJsonFrontmatter`](#val-updatejsonfrontmatter)),
and structured JSON AST export ([`toJson`](#val-tojson)).

## Contents

[Typed frontmatter extraction](#typed-frontmatter-extraction) &middot;
[Lossless CST frontmatter edits](#lossless-cst-frontmatter-edits) &middot;
[Frontmatter constructors &amp; JSON AST export](#frontmatter-constructors--json-ast-export)

## Interface

<pre>
signature MD_FRONTMATTER =
sig
  val <a href="#val-yamlfrontmatter">yamlFrontmatter</a> : MdDoc.doc -&gt; Yaml.value option
  val <a href="#val-tomlfrontmatter">tomlFrontmatter</a> : MdDoc.doc -&gt; Toml.value option
  val <a href="#val-jsonfrontmatter">jsonFrontmatter</a> : MdDoc.doc -&gt; Json.value option
  val <a href="#val-updateyamlfrontmatter">updateYamlFrontmatter</a> : MdDoc.doc * (YamlDoc.doc -&gt; YamlDoc.doc) -&gt; MdDoc.doc
  val <a href="#val-updatetomlfrontmatter">updateTomlFrontmatter</a> : MdDoc.doc * (TomlDoc.doc -&gt; TomlDoc.doc) -&gt; MdDoc.doc
  val <a href="#val-updatejsonfrontmatter">updateJsonFrontmatter</a> : MdDoc.doc * (JsonDoc.doc -&gt; JsonDoc.doc) -&gt; MdDoc.doc
  val <a href="#val-makeyamlfrontmatter">makeYamlFrontmatter</a> : Yaml.value -&gt; MdAst.frontmatter
  val <a href="#val-maketomlfrontmatter">makeTomlFrontmatter</a> : Toml.value -&gt; MdAst.frontmatter
  val <a href="#val-makejsonfrontmatter">makeJsonFrontmatter</a> : Json.value -&gt; MdAst.frontmatter
  val <a href="#val-tojson">toJson</a> : MdAst.document -&gt; Json.value
end
</pre>

## Typed frontmatter extraction

### <a name="val-yamlfrontmatter"></a>`yamlFrontmatter`

```sml
val yamlFrontmatter : MdDoc.doc -> Yaml.value option
```

`yamlFrontmatter d` parses `d`'s YAML frontmatter into a [`Yaml.value`](../../yaml/sig/YAML.md#type-value), or
returns `NONE` when `d` has no YAML frontmatter.

**Raises** [`MdPos.MdError`](../../markdown/sig/MD_POS.md#exn-mderror) (`Frontmatter`) if the YAML frontmatter is invalid.

**Example** `Option.isSome (MdFrontmatter.yamlFrontmatter (MdDoc.parse "---\ntitle: Hi\n---\n"))`

### <a name="val-tomlfrontmatter"></a>`tomlFrontmatter`

```sml
val tomlFrontmatter : MdDoc.doc -> Toml.value option
```

`tomlFrontmatter d` parses `d`'s TOML frontmatter into a [`Toml.value`](../../toml/sig/TOML.md#type-value), or
returns `NONE` when `d` has no TOML frontmatter.

**Raises** [`MdPos.MdError`](../../markdown/sig/MD_POS.md#exn-mderror) (`Frontmatter`) if the TOML frontmatter is invalid.

**Example** `Option.isSome (MdFrontmatter.tomlFrontmatter (MdDoc.parse "+++\ntitle = \"Hi\"\n+++\n"))`

### <a name="val-jsonfrontmatter"></a>`jsonFrontmatter`

```sml
val jsonFrontmatter : MdDoc.doc -> Json.value option
```

`jsonFrontmatter d` parses `d`'s JSON frontmatter into a [`Json.value`](../../json/sig/JSON.md#type-value), or
returns `NONE` when `d` has no JSON frontmatter.

**Raises** [`MdPos.MdError`](../../markdown/sig/MD_POS.md#exn-mderror) (`Frontmatter`) if the JSON frontmatter is invalid.

**Example** `Option.isSome (MdFrontmatter.jsonFrontmatter (MdDoc.parse "{\n  \"title\": \"Hi\"\n}\n"))`

## Lossless CST frontmatter edits

### <a name="val-updateyamlfrontmatter"></a>`updateYamlFrontmatter`

```sml
val updateYamlFrontmatter : MdDoc.doc * (YamlDoc.doc -> YamlDoc.doc) -> MdDoc.doc
```

`updateYamlFrontmatter (d, f)` applies lossless [`YamlDoc`](../../yaml/str/YamlDoc.md) edit `f` to `d`'s
`---` YAML frontmatter, preserving frontmatter comments and 100% of body bytes.

**Raises** [`MdPos.MdError`](../../markdown/sig/MD_POS.md#exn-mderror) (`Frontmatter`) if `d` lacks YAML frontmatter,
cannot be parsed as YAML, or if the result contains a `---`/`...` delimiter line.

### <a name="val-updatetomlfrontmatter"></a>`updateTomlFrontmatter`

```sml
val updateTomlFrontmatter : MdDoc.doc * (TomlDoc.doc -> TomlDoc.doc) -> MdDoc.doc
```

`updateTomlFrontmatter (d, f)` applies lossless [`TomlDoc`](../../toml/str/TomlDoc.md) edit `f` to `d`'s
`+++` TOML frontmatter, preserving frontmatter comments and 100% of body bytes.

**Raises** [`MdPos.MdError`](../../markdown/sig/MD_POS.md#exn-mderror) (`Frontmatter`) if `d` lacks TOML frontmatter,
cannot be parsed as TOML, or if the result contains a `+++` delimiter line.

### <a name="val-updatejsonfrontmatter"></a>`updateJsonFrontmatter`

```sml
val updateJsonFrontmatter : MdDoc.doc * (JsonDoc.doc -> JsonDoc.doc) -> MdDoc.doc
```

`updateJsonFrontmatter (d, f)` applies lossless [`JsonDoc`](../../json/str/JsonDoc.md) edit `f` to `d`'s
`{ ... }` JSON frontmatter, preserving formatting and 100% of body bytes.

**Raises** [`MdPos.MdError`](../../markdown/sig/MD_POS.md#exn-mderror) (`Frontmatter`) if `d` lacks JSON frontmatter,
cannot be parsed as JSON, or if the edited root is not a JSON object.

## Frontmatter constructors &amp; JSON AST export

### <a name="val-makeyamlfrontmatter"></a>`makeYamlFrontmatter`

```sml
val makeYamlFrontmatter : Yaml.value -> MdAst.frontmatter
```

`makeYamlFrontmatter v` constructs a YAML frontmatter block from [`Yaml.value`](../../yaml/sig/YAML.md#type-value).

**Raises** [`MdPos.MdError`](../../markdown/sig/MD_POS.md#exn-mderror) (`Frontmatter`) if `v` cannot be safely encoded
without an embedded `---` or `...` delimiter line.

### <a name="val-maketomlfrontmatter"></a>`makeTomlFrontmatter`

```sml
val makeTomlFrontmatter : Toml.value -> MdAst.frontmatter
```

`makeTomlFrontmatter v` constructs a TOML frontmatter block from [`Toml.value`](../../toml/sig/TOML.md#type-value).

**Raises** [`MdPos.MdError`](../../markdown/sig/MD_POS.md#exn-mderror) (`Frontmatter`) if `v` is not a [`Toml.Table`](../../toml/sig/TOML.md#con-table), fails
TOML encoding, or would emit an embedded `+++` delimiter line.

### <a name="val-makejsonfrontmatter"></a>`makeJsonFrontmatter`

```sml
val makeJsonFrontmatter : Json.value -> MdAst.frontmatter
```

`makeJsonFrontmatter v` constructs a JSON frontmatter block from [`Json.value`](../../json/sig/JSON.md#type-value).

**Raises** [`MdPos.MdError`](../../markdown/sig/MD_POS.md#exn-mderror) (`Frontmatter`) if `v` is not a [`Json.Object`](../../json/sig/JSON.md#con-object) or
fails RFC 8259 encoding.

### <a name="val-tojson"></a>`toJson`

```sml
val toJson : MdAst.document -> Json.value
```

`toJson doc` exports `doc` as a structured [`Json.value`](../../json/sig/JSON.md#type-value) AST.

**Example** `Json.member ("type", MdFrontmatter.toJson (Md.parse "# Hi\n")) = SOME (Json.String "document")`

---

<sub>Generated by runedoc from lib/markdown/frontmatter/md\_frontmatter\_sig.sml; do not edit.</sub>
