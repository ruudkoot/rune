# signature XSLT

[XSLT](../README.md) &rsaquo; XML and Web &rsaquo; **XSLT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/xslt/xslt\_sig.sml](../../../../lib/xslt/xslt_sig.sml) |

## Synopsis

```sml
signature XSLT
structure Xslt :> XSLT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Xslt`](../str/Xslt.md) |  | [lib/xslt/xslt.sml](../../../../lib/xslt/xslt.sml) |

XSL Transformations (XSLT) 3.0 compiler, package linker, and transformation
engine over `lib/xml`, `lib/xdm`, and `lib/xpath`.

Supports `<xsl:stylesheet>`, `<xsl:transform>`, simplified literal-result
stylesheets, `<xsl:package>` with visibility and `<xsl:accept>` /
`<xsl:override>`, `<xsl:include>` / `<xsl:import>`, static parameters,
`use-when`, shadow attributes, section 6.4 pattern priorities including JSON
predicate patterns, modes, grouping, iteration, merging, accumulators,
try/catch, keys, numbering, regex analysis, serialization maps, and
sandbox-gated `<xsl:evaluate>`.

## Contents

[Compilation configuration](#compilation-configuration) &middot;
[Compilation](#compilation) &middot;
[Runtime configuration](#runtime-configuration) &middot;
[Transformation](#transformation) &middot;
[Standalone XSLT 3.0 pattern matching](#standalone-xslt-30-pattern-matching)

## Interface

<pre>
signature XSLT =
sig
  type <a href="#type-compile_config">compile_config</a>
  type <a href="#type-run_config">run_config</a>
  type <a href="#type-compiled_package">compiled_package</a>
  type <a href="#type-compiled_stylesheet">compiled_stylesheet</a>
  type <a href="#type-compiled_pattern">compiled_pattern</a>
  type <a href="#type-output_result">output_result</a> = {
    <a href="#fld-output_result.principal">principal</a> : Xdm.seq,
    <a href="#fld-output_result.principalformat">principalFormat</a> : XdmSerialize.params,
    <a href="#fld-output_result.secondary">secondary</a> : (Uri.t * Xdm.seq * XdmSerialize.params) list
  }
  exception <a href="#exn-xslterror">XsltError</a> of {
    <a href="#fld-xslterror.code">code</a> : XmlName.qname,
    <a href="#fld-xslterror.message">message</a> : string,
    <a href="#fld-xslterror.span">span</a> : XmlPos.span option
  }
  val <a href="#val-defaultcompile">defaultCompile</a> : compile_config
  val <a href="#val-withpackage">withPackage</a> : compiled_package -&gt; compile_config -&gt; compile_config
  val <a href="#val-withschema">withSchema</a> : Xsd.schema -&gt; compile_config -&gt; compile_config
  val <a href="#val-withimportresolver">withImportResolver</a> : (Uri.t -&gt; Xml.document option) -&gt; compile_config -&gt; compile_config
  val <a href="#val-withallowevaluate">withAllowEvaluate</a> : bool -&gt; compile_config -&gt; compile_config
  val <a href="#val-withstaticparam">withStaticParam</a> : XmlName.qname * Xdm.seq -&gt; compile_config -&gt; compile_config
  val <a href="#val-compilepackage">compilePackage</a> : compile_config -&gt; Xml.document -&gt; compiled_package
  val <a href="#val-compilestylesheet">compileStylesheet</a> : compile_config -&gt; Xml.document -&gt; compiled_stylesheet
  val <a href="#val-defaultrun">defaultRun</a> : run_config
  val <a href="#val-withparam">withParam</a> : XmlName.qname * Xdm.seq -&gt; run_config -&gt; run_config
  val <a href="#val-withinitialmode">withInitialMode</a> : XmlName.qname -&gt; run_config -&gt; run_config
  val <a href="#val-withinitialtemplate">withInitialTemplate</a> : XmlName.qname -&gt; run_config -&gt; run_config
  val <a href="#val-withresolver">withResolver</a> : XPath.resource_resolver -&gt; run_config -&gt; run_config
  val <a href="#val-withlimits">withLimits</a> : XPath.limits -&gt; run_config -&gt; run_config
  val <a href="#val-transform">transform</a> : run_config -&gt; compiled_stylesheet -&gt; Xdm.node option -&gt; output_result
  val <a href="#val-transformstream">transformStream</a> : run_config -&gt; compiled_stylesheet -&gt; XmlStream.reader * XmlStream.writer -&gt; unit
  val <a href="#val-compilepattern">compilePattern</a> : (string -&gt; string option) * string -&gt; compiled_pattern
  val <a href="#val-matchpattern">matchPattern</a> : XPath.dynamic_context * compiled_pattern * Xdm.item -&gt; bool
  val <a href="#val-selectmatchingnodes">selectMatchingNodes</a> : XPath.dynamic_context * compiled_pattern * Xdm.node -&gt; Xdm.node list
end
</pre>

### <a name="type-compile_config"></a>`compile_config`

```sml
type compile_config
```

Immutable stylesheet and package compilation configuration.

### <a name="type-run_config"></a>`run_config`

```sml
type run_config
```

Immutable transformation runtime configuration.

### <a name="type-compiled_package"></a>`compiled_package`

```sml
type compiled_package
```

A compiled, self-contained XSLT 3.0 package ready for `<xsl:use-package>`.

### <a name="type-compiled_stylesheet"></a>`compiled_stylesheet`

```sml
type compiled_stylesheet
```

A compiled, linked XSLT 3.0 stylesheet ready for transformation.

### <a name="type-compiled_pattern"></a>`compiled_pattern`

```sml
type compiled_pattern
```

A compiled standalone XSLT 3.0 match pattern (section 5.5).

### <a name="type-output_result"></a>`output_result`

```sml
type output_result = {
  principal : Xdm.seq,
  principalFormat : XdmSerialize.params,
  secondary : (Uri.t * Xdm.seq * XdmSerialize.params) list
}
```

Transformation result carrying the principal output sequence, its
serialization parameters, and any `<xsl:result-document>` secondary outputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-output_result.principal"></a>`principal` | `Xdm.seq` |  |
| <a name="fld-output_result.principalformat"></a>`principalFormat` | `XdmSerialize.params` |  |
| <a name="fld-output_result.secondary"></a>`secondary` | `(Uri.t * Xdm.seq * XdmSerialize.params) list` |  |

### <a name="exn-xslterror"></a>`XsltError`

```sml
exception XsltError of {
  code : XmlName.qname,
  message : string,
  span : XmlPos.span option
}
```

Raised on XSLT 3.0 static (`XTSE*`), dynamic (`XTDE*`), type (`XTTE*`)
and termination (`XTMM*`) errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xslterror.code"></a>`code` | `XmlName.qname` |  |
| <a name="fld-xslterror.message"></a>`message` | `string` |  |
| <a name="fld-xslterror.span"></a>`span` | `XmlPos.span option` |  |

## Compilation configuration

### <a name="val-defaultcompile"></a>`defaultCompile`

```sml
val defaultCompile : compile_config
```

Default offline-safe compilation configuration with `<xsl:evaluate>` disabled.

**Example** `let val ss = compileStylesheet defaultCompile (Xml.parse "<out xsl:version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:value-of select='1 + 2'/></out>") in XdmSerialize.serializeString (XdmSerialize.withOmitXmlDecl true (#principalFormat (transform defaultRun ss (SOME (Xdm.fromDocument (Xml.parse "<r/>")))))) (#principal (transform defaultRun ss (SOME (Xdm.fromDocument (Xml.parse "<r/>"))))) = "<out>3</out>" end`

### <a name="val-withpackage"></a>`withPackage`

```sml
val withPackage : compiled_package -> compile_config -> compile_config
```

`withPackage pkg cfg` registers compiled package `pkg` for `<xsl:use-package>` lookup in `cfg`.

### <a name="val-withschema"></a>`withSchema`

```sml
val withSchema : Xsd.schema -> compile_config -> compile_config
```

`withSchema schema cfg` attaches compiled XSD 1.1 `schema` for schema-aware compilation and validation in `cfg`.

### <a name="val-withimportresolver"></a>`withImportResolver`

```sml
val withImportResolver : (Uri.t -> Xml.document option) -> compile_config -> compile_config
```

`withImportResolver r cfg` installs resolver `r` for `<xsl:import>` and `<xsl:include>` in `cfg`.

### <a name="val-withallowevaluate"></a>`withAllowEvaluate`

```sml
val withAllowEvaluate : bool -> compile_config -> compile_config
```

`withAllowEvaluate b cfg` enables or disables dynamic `<xsl:evaluate>` execution in `cfg` (default `false`).

### <a name="val-withstaticparam"></a>`withStaticParam`

```sml
val withStaticParam : XmlName.qname * Xdm.seq -> compile_config -> compile_config
```

`withStaticParam (name, value) cfg` supplies compile-time static parameter `name` with `value` in `cfg`.

## Compilation

### <a name="val-compilepackage"></a>`compilePackage`

```sml
val compilePackage : compile_config -> Xml.document -> compiled_package
```

`compilePackage cfg doc` compiles XML document `doc` into a reusable XSLT 3.0 package under `cfg`.

**Raises** [`XsltError`](#exn-xslterror) (`XTSE*`) on syntax, visibility or package linking errors.

### <a name="val-compilestylesheet"></a>`compileStylesheet`

```sml
val compileStylesheet : compile_config -> Xml.document -> compiled_stylesheet
```

`compileStylesheet cfg doc` compiles and links XML document `doc` into an executable stylesheet under `cfg`.

**Raises** [`XsltError`](#exn-xslterror) (`XTSE*`) on static, pattern, or unimplemented abstract component errors.

**Example** `let val xsl = Xml.parse "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' expand-text='yes'><xsl:output method='text'/><xsl:template match='/'>Hello {/a}!</xsl:template></xsl:stylesheet>" val ss = compileStylesheet defaultCompile xsl val r = transform defaultRun ss (SOME (Xdm.fromDocument (Xml.parse "<a>XSLT3</a>"))) in XdmSerialize.serializeString (#principalFormat r) (#principal r) = "Hello XSLT3!" end`

## Runtime configuration

### <a name="val-defaultrun"></a>`defaultRun`

```sml
val defaultRun : run_config
```

Default offline-safe runtime configuration with no parameters and default mode.

### <a name="val-withparam"></a>`withParam`

```sml
val withParam : XmlName.qname * Xdm.seq -> run_config -> run_config
```

`withParam (name, value) cfg` binds stylesheet `<xsl:param>` `name` to `value` in `cfg`.

**Example** `let val xsl = Xml.parse "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:param name='k' select='0'/><xsl:output method='text'/><xsl:template name='xsl:initial-template'><xsl:value-of select='$k * 2'/></xsl:template></xsl:stylesheet>" val ss = compileStylesheet defaultCompile xsl val q = {uri = NONE, localName = "k", prefix = NONE} val rc = withParam (q, Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, "21")))) defaultRun val r = transform rc ss NONE in XdmSerialize.serializeString (#principalFormat r) (#principal r) = "42" end`

### <a name="val-withinitialmode"></a>`withInitialMode`

```sml
val withInitialMode : XmlName.qname -> run_config -> run_config
```

`withInitialMode mode cfg` selects `mode` as the initial template matching mode in `cfg`.

### <a name="val-withinitialtemplate"></a>`withInitialTemplate`

```sml
val withInitialTemplate : XmlName.qname -> run_config -> run_config
```

`withInitialTemplate name cfg` selects named template `name` as the transformation entry point in `cfg`.

### <a name="val-withresolver"></a>`withResolver`

```sml
val withResolver : XPath.resource_resolver -> run_config -> run_config
```

`withResolver r cfg` installs external document and text resolver `r` in `cfg`.

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : XPath.limits -> run_config -> run_config
```

`withLimits lim cfg` sets XPath step, recursion depth and regex budgets `lim` in `cfg`.

## Transformation

### <a name="val-transform"></a>`transform`

```sml
val transform : run_config -> compiled_stylesheet -> Xdm.node option -> output_result
```

`transform cfg ss docOpt` transforms optional source tree `docOpt` using stylesheet `ss` under `cfg`.

**Raises** [`XsltError`](#exn-xslterror) (`XTDE*`, `XTTE*`, `XTMM*`) on dynamic, type or evaluation errors.

### <a name="val-transformstream"></a>`transformStream`

```sml
val transformStream : run_config -> compiled_stylesheet -> XmlStream.reader * XmlStream.writer -> unit
```

`transformStream cfg ss (reader, writer)` transforms XML events from `reader` into `writer` using `ss` under `cfg`.

**Raises** [`XsltError`](#exn-xslterror) on transformation errors (XML well-formedness errors propagate from the underlying stream).

## Standalone XSLT 3.0 pattern matching

### <a name="val-compilepattern"></a>`compilePattern`

```sml
val compilePattern : (string -> string option) * string -> compiled_pattern
```

`compilePattern (resolveNs, src)` parses and compiles an XSLT 3.0 match pattern `src`.

Supports unions, `intersect`/`except`, predicates, parenthesized groups,
root patterns, and `id()`/`key()`, resolving prefixes via `resolveNs`.

**Raises** [`XsltError`](#exn-xslterror) (`XTSE0340`) on invalid pattern syntax or undeclared namespace prefixes.

**Example** `let val p = compilePattern (fn _ => NONE, "item[@ok='1']") val doc = Xdm.fromDocument (Xml.parse "<r><item ok='1'/><item ok='0'/></r>") in length (selectMatchingNodes (XPath.defaultDynamic, p, doc)) = 1 end`

### <a name="val-matchpattern"></a>`matchPattern`

```sml
val matchPattern : XPath.dynamic_context * compiled_pattern * Xdm.item -> bool
```

`matchPattern (dc, pat, item)` reports whether XDM `item` matches compiled
pattern `pat` under dynamic context `dc`.

**Raises** [`XsltError`](#exn-xslterror) or [`XPath.XPathError`](../../xpath/sig/XPATH.md#exn-xpatherror) if evaluating a pattern predicate fails.

**Example** `let val p = compilePattern (fn _ => NONE, "/") val doc = Xdm.fromDocument (Xml.parse "<a/>") in matchPattern (XPath.defaultDynamic, p, Xdm.Node doc) end`

### <a name="val-selectmatchingnodes"></a>`selectMatchingNodes`

```sml
val selectMatchingNodes : XPath.dynamic_context * compiled_pattern * Xdm.node -> Xdm.node list
```

`selectMatchingNodes (dc, pat, root)` returns every node matching `pat` in `root`'s subtree.

Includes attributes and returns matches in forward document order without
duplicates.

**Raises** [`XsltError`](#exn-xslterror) or [`XPath.XPathError`](../../xpath/sig/XPATH.md#exn-xpatherror) if evaluating a pattern predicate fails.

---

<sub>Generated by runedoc from lib/xslt/xslt\_sig.sml; do not edit.</sub>
