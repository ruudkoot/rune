# signature XQUERY

[XQuery](../README.md) &rsaquo; XML and Web &rsaquo; **XQUERY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/xquery/xquery\_sig.sml](../../../../lib/xquery/xquery_sig.sml) |

## Synopsis

```sml
signature XQUERY
structure XQuery :> XQUERY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XQuery`](../str/XQuery.md) |  | [lib/xquery/xquery.sml](../../../../lib/xquery/xquery.sml) |

XQuery 3.1 compiler and evaluator with bidirectional XQueryX 3.1 XML AST
codec, XQuery Update Facility 3.0 functional PULs, and Full Text 3.0.

Supports XQuery 3.1 prologs and library modules, generalized FLWOR
expressions (tumbling and sliding windows, `group by`, `allowing empty`,
`count`), direct and computed XML constructors with boundary-space and
`copy-namespaces` control, `switch`, `typeswitch`, `try`/`catch`,
`validate` via [`Xsd`](../../xsd/str/Xsd.md), string constructors, direct bidirectional XQueryX 3.1
(`http://www.w3.org/2005/XQueryX`) conversion, gated XQuery Update Facility
3\.0 with immutable snapshot tree rebuilding, and gated Full Text 3.0
positional algebra with Porter2 stemming and BM25 relevance scoring.

## Interface

<pre>
signature XQUERY =
sig
  type <a href="#type-config">config</a>
  type <a href="#type-compiled_query">compiled_query</a>
  type <a href="#type-pul">pul</a>
  type <a href="#type-ft_linguistic">ft_linguistic</a> = {
    <a href="#fld-ft_linguistic.stem">stem</a> : string * string -&gt; string,
    <a href="#fld-ft_linguistic.thesaurus">thesaurus</a> : string * string -&gt; string list,
    <a href="#fld-ft_linguistic.stopwords">stopWords</a> : string -&gt; string list
  }
  type <a href="#type-eval_result">eval_result</a> = {
    <a href="#fld-eval_result.value">value</a> : Xdm.seq,
    <a href="#fld-eval_result.updates">updates</a> : pul option
  }
  exception <a href="#exn-xqueryerror">XQueryError</a> of {
    <a href="#fld-xqueryerror.code">code</a> : XmlName.qname,
    <a href="#fld-xqueryerror.message">message</a> : string,
    <a href="#fld-xqueryerror.span">span</a> : XmlPos.span option
  }
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  val <a href="#val-defaultlinguistic">defaultLinguistic</a> : ft_linguistic
  val <a href="#val-withupdate">withUpdate</a> : bool -&gt; config -&gt; config
  val <a href="#val-withfulltext">withFullText</a> : bool -&gt; config -&gt; config
  val <a href="#val-withlinguistic">withLinguistic</a> : ft_linguistic -&gt; config -&gt; config
  val <a href="#val-withschema">withSchema</a> : Xsd.schema -&gt; config -&gt; config
  val <a href="#val-withmoduleresolver">withModuleResolver</a> : (string * Uri.t list -&gt; string option) -&gt; config -&gt; config
  val <a href="#val-withnamespace">withNamespace</a> : string * string -&gt; config -&gt; config
  val <a href="#val-withbaseuri">withBaseUri</a> : Uri.t -&gt; config -&gt; config
  val <a href="#val-withdefaultcollation">withDefaultCollation</a> : string -&gt; config -&gt; config
  val <a href="#val-compile">compile</a> : config -&gt; string -&gt; compiled_query
  val <a href="#val-compilexqueryx">compileXQueryX</a> : config -&gt; Xml.document -&gt; compiled_query
  val <a href="#val-toxqueryx">toXQueryX</a> : compiled_query -&gt; Xml.document
  val <a href="#val-toxquerysurface">toXQuerySurface</a> : compiled_query -&gt; string
  val <a href="#val-serializationparams">serializationParams</a> : compiled_query -&gt; XdmSerialize.params
  val <a href="#val-evaluate">evaluate</a> : XPath.dynamic_context -&gt; compiled_query -&gt; eval_result
  val <a href="#val-applyupdates">applyUpdates</a> : Xsd.schema option -&gt; pul -&gt; Xdm.node -&gt; Xdm.node
end
</pre>

### <a name="type-config"></a>`config`

```sml
type config
```

Immutable compiler configuration controlling Update 3.0, Full Text 3.0,
linguistic callbacks, schema, module resolver and static context options.

### <a name="type-compiled_query"></a>`compiled_query`

```sml
type compiled_query
```

A compiled XQuery 3.1 module ready for evaluation or XQueryX conversion.

### <a name="type-pul"></a>`pul`

```sml
type pul
```

A validated Pending Update List produced by XQuery Update Facility 3.0.

### <a name="type-ft_linguistic"></a>`ft_linguistic`

```sml
type ft_linguistic = {
  stem : string * string -> string,
  thesaurus : string * string -> string list,
  stopWords : string -> string list
}
```

Pluggable natural-language callbacks for Full Text 3.0 stemming,
thesaurus expansion and stop-word lists.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ft_linguistic.stem"></a>`stem` | `string * string -> string` | `(lang, token) -> stem` |
| <a name="fld-ft_linguistic.thesaurus"></a>`thesaurus` | `string * string -> string list` | `(uri, phrase) -> synonyms` |
| <a name="fld-ft_linguistic.stopwords"></a>`stopWords` | `string -> string list` | `lang -> stop words` |

### <a name="type-eval_result"></a>`eval_result`

```sml
type eval_result = {
  value : Xdm.seq,
  updates : pul option
}
```

Evaluation output carrying the resulting XDM sequence and optional PUL.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eval_result.value"></a>`value` | `Xdm.seq` |  |
| <a name="fld-eval_result.updates"></a>`updates` | `pul option` |  |

### <a name="exn-xqueryerror"></a>`XQueryError`

```sml
exception XQueryError of {
  code : XmlName.qname,
  message : string,
  span : XmlPos.span option
}
```

Raised on static (`XPST*`, `XQST*`, `XUST*`), type (`XPTY*`, `XQTY*`,
`XUTY*`), dynamic (`XPDY*`, `XQDY*`, `XUDY*`), F&amp;O (`FO*`) or Full Text
(`FT*`) errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xqueryerror.code"></a>`code` | `XmlName.qname` |  |
| <a name="fld-xqueryerror.message"></a>`message` | `string` |  |
| <a name="fld-xqueryerror.span"></a>`span` | `XmlPos.span option` |  |

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default XQuery 3.1 configuration with Update 3.0 and Full Text 3.0 off.

**Example** `XdmSerialize.serializeString (XdmSerialize.withMethod XdmSerialize.Text XdmSerialize.default) (#value (evaluate XPath.defaultDynamic (compile defaultConfig "for $x in 1 to 3 return $x * $x"))) = "1 4 9"`

### <a name="val-defaultlinguistic"></a>`defaultLinguistic`

```sml
val defaultLinguistic : ft_linguistic
```

Built-in Full Text 3.0 linguistic provider with English Porter2 stemming
and standard English stop words.

**Example** `#stem defaultLinguistic ("en", "running") = "run"`

### <a name="val-withupdate"></a>`withUpdate`

```sml
val withUpdate : bool -> config -> config
```

`withUpdate b cfg` enables or disables XQuery Update Facility 3.0 on `cfg`.

**Example** `let val cfg = withUpdate true defaultConfig val q = compile cfg "<r><a/></r> transform with { insert node <b/> into . }" in XdmSerialize.serializeString (XdmSerialize.withOmitXmlDecl true XdmSerialize.default) (#value (evaluate XPath.defaultDynamic q)) = "<r><a/><b/></r>" end`

### <a name="val-withfulltext"></a>`withFullText`

```sml
val withFullText : bool -> config -> config
```

`withFullText b cfg` enables or disables XQuery Full Text 3.0 on `cfg`.

**Example** `let val cfg = withFullText true defaultConfig val q = compile cfg "'running quickly' contains text 'run' using stemming" in XPathEval.ebv (#value (evaluate XPath.defaultDynamic q)) end`

### <a name="val-withlinguistic"></a>`withLinguistic`

```sml
val withLinguistic : ft_linguistic -> config -> config
```

`withLinguistic ling cfg` installs Full Text 3.0 linguistic callbacks `ling` on `cfg`.

### <a name="val-withschema"></a>`withSchema`

```sml
val withSchema : Xsd.schema -> config -> config
```

`withSchema schema cfg` attaches XSD 1.1 `schema` for `validate` and updates.

### <a name="val-withmoduleresolver"></a>`withModuleResolver`

```sml
val withModuleResolver : (string * Uri.t list -> string option) -> config -> config
```

`withModuleResolver f cfg` installs library-module source loader `f` on `cfg`.

### <a name="val-withnamespace"></a>`withNamespace`

```sml
val withNamespace : string * string -> config -> config
```

`withNamespace (prefix, uri) cfg` pre-binds static namespace `prefix` to `uri` on `cfg`.

### <a name="val-withbaseuri"></a>`withBaseUri`

```sml
val withBaseUri : Uri.t -> config -> config
```

`withBaseUri u cfg` sets the default static base URI of `cfg` to `u`.

### <a name="val-withdefaultcollation"></a>`withDefaultCollation`

```sml
val withDefaultCollation : string -> config -> config
```

`withDefaultCollation uri cfg` sets the default collation URI of `cfg` to `uri`.

### <a name="val-compile"></a>`compile`

```sml
val compile : config -> string -> compiled_query
```

`compile cfg src` parses and compiles surface XQuery 3.1 source `src` under `cfg`.

**Raises** [`XQueryError`](#exn-xqueryerror) on syntax, namespace, module or static update errors.

### <a name="val-compilexqueryx"></a>`compileXQueryX`

```sml
val compileXQueryX : config -> Xml.document -> compiled_query
```

`compileXQueryX cfg doc` compiles XQueryX 3.1 XML document `doc` under `cfg`.

**Raises** [`XQueryError`](#exn-xqueryerror) if `doc` is not valid XQueryX 3.1 or fails static checks.

**Example** `let val q1 = compile defaultConfig "let $x := 6 return $x * 7" val q2 = compileXQueryX defaultConfig (toXQueryX q1) in XPathEval.deepEqual String.compare (#value (evaluate XPath.defaultDynamic q1), #value (evaluate XPath.defaultDynamic q2)) end`

### <a name="val-toxqueryx"></a>`toXQueryX`

```sml
val toXQueryX : compiled_query -> Xml.document
```

`toXQueryX q` converts compiled query `q` directly into W3C XQueryX 3.1 XML.

### <a name="val-toxquerysurface"></a>`toXQuerySurface`

```sml
val toXQuerySurface : compiled_query -> string
```

`toXQuerySurface q` pretty-prints compiled query `q` as XQuery 3.1 surface syntax.

**Example** `let val q1 = compile defaultConfig "1 + 2 * 3" val q2 = compile defaultConfig (toXQuerySurface q1) in XPathEval.deepEqual String.compare (#value (evaluate XPath.defaultDynamic q1), #value (evaluate XPath.defaultDynamic q2)) end`

### <a name="val-serializationparams"></a>`serializationParams`

```sml
val serializationParams : compiled_query -> XdmSerialize.params
```

`serializationParams q` returns the [`XdmSerialize.params`](../../xdm/sig/XDM_SERIALIZE.md#type-params) declared via `output:*` options in `q`.

### <a name="val-evaluate"></a>`evaluate`

```sml
val evaluate : XPath.dynamic_context -> compiled_query -> eval_result
```

`evaluate dc q` evaluates compiled query `q` under dynamic context `dc`.

**Raises** [`XQueryError`](#exn-xqueryerror) on dynamic, type, F&amp;O, update or Full Text errors.

### <a name="val-applyupdates"></a>`applyUpdates`

```sml
val applyUpdates : Xsd.schema option -> pul -> Xdm.node -> Xdm.node
```

`applyUpdates schemaOpt p root` applies PUL `p` functionally to `root`,
returning a brand-new immutable [`Xdm.node`](../../xdm/sig/XDM.md#type-node) tree without mutating `root`.

Optionally revalidates the rebuilt tree against `schemaOpt` when `SOME`.

**Raises** [`XQueryError`](#exn-xqueryerror) on PUL conflict (`XUDY0015`..`XUDY0024`) or
revalidation failure (`XQDY0027`).

---

<sub>Generated by runedoc from lib/xquery/xquery\_sig.sml; do not edit.</sub>
