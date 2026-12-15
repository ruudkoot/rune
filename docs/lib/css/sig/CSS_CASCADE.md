# signature CSS_CASCADE

[CSS](../README.md) &rsaquo; Text and terminals &rsaquo; **CSS_CASCADE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/css/css\_cascade\_sig.sml](../../../../lib/css/css_cascade_sig.sml) |

## Synopsis

```sml
signature CSS_CASCADE
structure CssCascade :> CSS_CASCADE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CssCascade`](../str/CssCascade.md) |  | [lib/css/css\_cascade.sml](../../../../lib/css/css_cascade.sml) |

CSS Cascading and Inheritance Level 4 engine with SVG 1.1/2 property
registry and cycle-checked `--*`/`var(...)` custom property resolution over
[`Xml.document`](../../xml/sig/XML.md#type-document).

Implements Level 4 origin, importance, specificity, and source-order sorting
(including SVG presentation attributes below author stylesheets), `@media`,
`@supports`, `@namespace`, opt-in `@import` (`NONE` denies external imports
by default), shorthand expansion, inheritance, CSS-wide keywords, and
dependency-graph cycle detection for CSS custom properties.

## Contents

[Property registry](#property-registry) &middot;
[Cascade configuration](#cascade-configuration) &middot;
[Computed styles and variable substitution](#computed-styles-and-variable-substitution)

## Interface

<pre>
signature CSS_CASCADE =
sig
  type <a href="#type-property_spec">property_spec</a> = {
    <a href="#fld-property_spec.name">name</a> : string,
    <a href="#fld-property_spec.inherited">inherited</a> : bool,
    <a href="#fld-property_spec.initial">initial</a> : string
  }
  type <a href="#type-registry">registry</a>
  val <a href="#val-emptyregistry">emptyRegistry</a> : registry
  val <a href="#val-svgregistry">svgRegistry</a> : registry
  val <a href="#val-mathmlregistry">mathmlRegistry</a> : registry
  val <a href="#val-register">register</a> : property_spec -&gt; registry -&gt; registry
  val <a href="#val-lookupproperty">lookupProperty</a> : registry * string -&gt; property_spec option
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.registry">registry</a> : registry,
    <a href="#fld-config.media">media</a> : CssMedia.env,
    <a href="#fld-config.matchenv">matchEnv</a> : CssSelect.match_env,
    <a href="#fld-config.useragentsheets">userAgentSheets</a> : CssSheet.t list,
    <a href="#fld-config.authorsheets">authorSheets</a> : CssSheet.t list,
    <a href="#fld-config.importresolver">importResolver</a> : (string -&gt; string option) option,
    <a href="#fld-config.presattrnames">presAttrNames</a> : string list -&gt; string list
  }
  val <a href="#val-defaultsvgconfig">defaultSvgConfig</a> : config
  val <a href="#val-defaultmathmlconfig">defaultMathmlConfig</a> : config
  type <a href="#type-computed_style">computed_style</a>
  val <a href="#val-get">get</a> : computed_style * string -&gt; string option
  val <a href="#val-getcustom">getCustom</a> : computed_style * string -&gt; string option
  val <a href="#val-tolist">toList</a> : computed_style -&gt; (string * string) list
  val <a href="#val-resolvevars">resolveVars</a> :
    (string * string) list * CssSyntax.component_value list -&gt;
    CssSyntax.component_value list option
  val <a href="#val-cascadedocument">cascadeDocument</a> : config -&gt; Xml.document -&gt; computed_style vector
end
</pre>

## Property registry

### <a name="type-property_spec"></a>`property_spec`

```sml
type property_spec = {
  name : string,
  inherited : bool,
  initial : string
}
```

Metadata for a single CSS property: canonical lowercase name, whether it
inherits by default, and its initial value text.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-property_spec.name"></a>`name` | `string` |  |
| <a name="fld-property_spec.inherited"></a>`inherited` | `bool` |  |
| <a name="fld-property_spec.initial"></a>`initial` | `string` |  |

### <a name="type-registry"></a>`registry`

```sml
type registry
```

An immutable registry mapping lowercase CSS property names to their
[`property_spec`](#type-property_spec) metadata.

### <a name="val-emptyregistry"></a>`emptyRegistry`

```sml
val emptyRegistry : registry
```

An empty property registry containing no properties.

**Example** `not (Option.isSome (lookupProperty (emptyRegistry, "fill")))`

### <a name="val-svgregistry"></a>`svgRegistry`

```sml
val svgRegistry : registry
```

Built-in property registry covering SVG 1.1, SVG 2, and core CSS
presentation properties with standard inheritance flags and initial values.

**Example** `case lookupProperty (svgRegistry, "fill") of SOME s => #inherited s andalso #initial s = "black" | NONE => false`

### <a name="val-mathmlregistry"></a>`mathmlRegistry`

```sml
val mathmlRegistry : registry
```

Built-in property registry covering W3C MathML Core and core CSS
presentation properties.

Covers `math-style`, `math-depth`, `math-shift`, `direction`, `color`,
`background-color`, `font-*`, `display`, and related presentation hints.

**Example** `case lookupProperty (mathmlRegistry, "math-style") of SOME s => #inherited s andalso #initial s = "compact" | NONE => false`

### <a name="val-register"></a>`register`

```sml
val register : property_spec -> registry -> registry
```

`register spec reg` returns `reg` updated with `spec` (keyed by lowercase
`#name spec`).

**Example** `Option.isSome (lookupProperty (register {name = "x-custom", inherited = false, initial = "0"} emptyRegistry, "X-Custom"))`

### <a name="val-lookupproperty"></a>`lookupProperty`

```sml
val lookupProperty : registry * string -> property_spec option
```

`lookupProperty (reg, name)` looks up `name` (ASCII case-insensitively) in
`reg`.

**Example** `case lookupProperty (svgRegistry, "OPACITY") of SOME s => not (#inherited s) andalso #initial s = "1" | NONE => false`

## Cascade configuration

### <a name="type-config"></a>`config`

```sml
type config = {
  registry : registry,
  media : CssMedia.env,
  matchEnv : CssSelect.match_env,
  userAgentSheets : CssSheet.t list,
  authorSheets : CssSheet.t list,
  importResolver : (string -> string option) option,
  presAttrNames : string list -> string list
}
```

Configuration controlling cascading over an [`Xml.document`](../../xml/sig/XML.md#type-document).

`authorSheets` are applied in order before embedded document `<style>`
elements. `importResolver = NONE` denies all `@import` rules.
`presAttrNames` filters an element's attribute local names to those
treated as low-priority presentation hints.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.registry"></a>`registry` | `registry` |  |
| <a name="fld-config.media"></a>`media` | `CssMedia.env` |  |
| <a name="fld-config.matchenv"></a>`matchEnv` | `CssSelect.match_env` |  |
| <a name="fld-config.useragentsheets"></a>`userAgentSheets` | `CssSheet.t list` |  |
| <a name="fld-config.authorsheets"></a>`authorSheets` | `CssSheet.t list` |  |
| <a name="fld-config.importresolver"></a>`importResolver` | `(string -> string option) option` |  |
| <a name="fld-config.presattrnames"></a>`presAttrNames` | `string list -> string list` |  |

### <a name="val-defaultsvgconfig"></a>`defaultSvgConfig`

```sml
val defaultSvgConfig : config
```

Default SVG cascade configuration with [`svgRegistry`](#val-svgregistry) and `Deny` imports.

Uses [`CssMedia.defaultEnv`](../sig/CSS_MEDIA.md#val-defaultenv), [`CssSelect.defaultMatchEnv`](../sig/CSS_SELECT.md#val-defaultmatchenv), no external
sheets, `importResolver = NONE`, and SVG presentation attribute filtering.

**Example** `not (Option.isSome (#importResolver defaultSvgConfig))`

### <a name="val-defaultmathmlconfig"></a>`defaultMathmlConfig`

```sml
val defaultMathmlConfig : config
```

Default MathML Core cascade configuration with [`mathmlRegistry`](#val-mathmlregistry) and `Deny` imports.

Uses [`CssMedia.defaultEnv`](../sig/CSS_MEDIA.md#val-defaultenv), [`CssSelect.defaultMatchEnv`](../sig/CSS_SELECT.md#val-defaultmatchenv), no external
sheets, `importResolver = NONE`, and MathML Core presentation attribute filtering.

**Example** `not (Option.isSome (#importResolver defaultMathmlConfig))`

## Computed styles and variable substitution

### <a name="type-computed_style"></a>`computed_style`

```sml
type computed_style
```

Resolved property table for a single element after cascading, inheritance,
and `var(...)` substitution.

### <a name="val-get"></a>`get`

```sml
val get : computed_style * string -> string option
```

`get (style, name)` returns the resolved value of standard CSS property
`name` (ASCII case-insensitively), or custom property when `name` begins
with `"--"`.

**Example** `get (Vector.sub (cascadeDocument defaultSvgConfig (Xml.parse "<svg><rect fill=\"red\"/></svg>"), 1), "fill") = SOME "red"`

### <a name="val-getcustom"></a>`getCustom`

```sml
val getCustom : computed_style * string -> string option
```

`getCustom (style, name)` returns the resolved value of custom property
`name` (case-sensitively), or `NONE` if unset or invalidated by a cycle.

**Example** `getCustom (Vector.sub (cascadeDocument defaultSvgConfig (Xml.parse "<svg style=\"--k: 4px\"/>"), 0), "--k") = SOME "4px"`

### <a name="val-tolist"></a>`toList`

```sml
val toList : computed_style -> (string * string) list
```

`toList style` returns all resolved `(name, value)` pairs in `style` in
deterministic sorted order.

**Example** `not (List.null (toList (Vector.sub (cascadeDocument defaultSvgConfig (Xml.parse "<svg/>"), 0))))`

### <a name="val-resolvevars"></a>`resolveVars`

```sml
val resolveVars :
  (string * string) list * CssSyntax.component_value list ->
  CssSyntax.component_value list option
```

`resolveVars (customs, vals)` substitutes all `var(--name, fallback)`
calls in `vals` using `customs` with dependency-graph cycle detection.

Returns `NONE` when a referenced variable is undefined without a fallback,
participates in a dependency cycle without an outer fallback, or exceeds
substitution safety limits.

**Example** `Option.map CssSyntax.formatValues (resolveVars ([("--c", "red")], CssSyntax.parseComponentValues "var(--c)")) = SOME "red"`

### <a name="val-cascadedocument"></a>`cascadeDocument`

```sml
val cascadeDocument : config -> Xml.document -> computed_style vector
```

`cascadeDocument cfg doc` computes the cascaded and inherited style for
every element in `doc`.

Result indices match preorder element order in [`XmlCursor`](../../xml/str/XmlCursor.md) traversal.

**Example** `Vector.length (cascadeDocument defaultSvgConfig (Xml.parse "<svg><g><rect/></g></svg>")) = 3`

---

<sub>Generated by runedoc from lib/css/css\_cascade\_sig.sml; do not edit.</sub>
