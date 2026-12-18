# signature CSS_CASCADE

[CSS](../README.md) &rsaquo; XML and Web &rsaquo; **CSS_CASCADE**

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
structure CssCascade : CSS_CASCADE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CssCascade`](../str/CssCascade.md) |  | [lib/css/css\_cascade.sml](../../../../lib/css/css_cascade.sml) |

CSS Cascading and Inheritance Level 4 registries, configuration, computed
style lookup, and dependency-checked `--*`/`var(...)` resolution.

Instantiate [`CssCascadeFn`](../fun/CssCascadeFn.md) over a [`DOM_TREE`](../sig/DOM_TREE.md) to cascade stylesheets over
XML, HTML, SVG, or MathML documents.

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
  val <a href="#val-coreregistry">coreRegistry</a> : registry
  val <a href="#val-register">register</a> : property_spec -&gt; registry -&gt; registry
  val <a href="#val-registerall">registerAll</a> : property_spec list -&gt; registry -&gt; registry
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
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  type <a href="#type-computed_style">computed_style</a>
  val <a href="#val-get">get</a> : computed_style * string -&gt; string option
  val <a href="#val-getcustom">getCustom</a> : computed_style * string -&gt; string option
  val <a href="#val-allcustom">allCustom</a> : computed_style -&gt; (string * string) list
  val <a href="#val-allproperties">allProperties</a> : computed_style -&gt; (string * string) list
  val <a href="#val-tolist">toList</a> : computed_style -&gt; (string * string) list
  val <a href="#val-resolvevars">resolveVars</a> :
    (string * string) list * CssSyntax.component_value list -&gt;
    CssSyntax.component_value list option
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

**Example** `not (Option.isSome (CssCascade.lookupProperty (CssCascade.emptyRegistry, "color")))`

### <a name="val-coreregistry"></a>`coreRegistry`

```sml
val coreRegistry : registry
```

Core standard CSS property registry.

Covers `color`, `background-color`, `display`, `visibility`, `opacity`,
`font-*`, `margin-*`, `padding-*`, `border-*`, `width`, `height`,
`overflow*`, and `transform*`.

**Example** `case CssCascade.lookupProperty (CssCascade.coreRegistry, "color") of SOME s => #inherited s andalso #initial s = "black" | NONE => false`

### <a name="val-register"></a>`register`

```sml
val register : property_spec -> registry -> registry
```

`register spec reg` returns `reg` updated with `spec` (keyed by lowercase
`#name spec`).

**Example** `Option.isSome (CssCascade.lookupProperty (CssCascade.register {name = "x-custom", inherited = false, initial = "0"} CssCascade.emptyRegistry, "X-Custom"))`

### <a name="val-registerall"></a>`registerAll`

```sml
val registerAll : property_spec list -> registry -> registry
```

`registerAll specs reg` registers a list of [`property_spec`](#type-property_spec) records into `reg`.

### <a name="val-lookupproperty"></a>`lookupProperty`

```sml
val lookupProperty : registry * string -> property_spec option
```

`lookupProperty (reg, name)` looks up `name` (ASCII case-insensitively) in
`reg`.

**Example** `case CssCascade.lookupProperty (CssCascade.coreRegistry, "OPACITY") of SOME s => not (#inherited s) andalso #initial s = "1" | NONE => false`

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

Configuration controlling cascading over a [`DOM_TREE`](../sig/DOM_TREE.md).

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

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default CSS cascade configuration using [`coreRegistry`](#val-coreregistry) and `NONE`
import resolver.

**Example** `not (Option.isSome (#importResolver CssCascade.defaultConfig))`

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

### <a name="val-getcustom"></a>`getCustom`

```sml
val getCustom : computed_style * string -> string option
```

`getCustom (style, name)` returns the resolved value of custom property
`name` (case-sensitively), or `NONE` if unset or invalidated by a cycle.

### <a name="val-allcustom"></a>`allCustom`

```sml
val allCustom : computed_style -> (string * string) list
```

`allCustom style` returns all resolved `("--name", value)` custom
property pairs in `style` in deterministic sorted order.

### <a name="val-allproperties"></a>`allProperties`

```sml
val allProperties : computed_style -> (string * string) list
```

`allProperties style` returns all resolved `(propertyName, value)` pairs
for non-custom CSS properties in `style` in deterministic sorted order.

### <a name="val-tolist"></a>`toList`

```sml
val toList : computed_style -> (string * string) list
```

`toList style` returns all resolved `(name, value)` pairs (custom and
standard) in `style` in deterministic sorted order.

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

**Example** `Option.map CssSyntax.formatValues (CssCascade.resolveVars ([("--c", "red")], CssSyntax.parseComponentValues "var(--c)")) = SOME "red"`

---

<sub>Generated by runedoc from lib/css/css\_cascade\_sig.sml; do not edit.</sub>
