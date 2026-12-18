# signature XPATH

[XPath](../README.md) &rsaquo; XML and Web &rsaquo; **XPATH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/xpath/xpath\_sig.sml](../../../../lib/xpath/xpath_sig.sml) |

## Synopsis

```sml
signature XPATH
structure XPath : XPATH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XPath`](../str/XPath.md) |  | [lib/xpath/xpath.sml](../../../../lib/xpath/xpath.sml) |

XML Path Language (XPath) 3.1 compiler and typed sequence evaluator over
`lib/xdm` with Functions and Operators 3.1.

Supports the full W3C XPath 3.1 grammar with zero reserved keywords,
EQNames, nested comments, all 13 axes, higher-order functions, maps,
arrays, collations, and F&amp;O 3.1 built-ins (`fn:`, `math:`, `map:`,
`array:`, `xs:`). External resource resolution defaults to `Deny` with
configurable step, call depth and regex limits.

## Contents

[Static context](#static-context) &middot;
[Dynamic context](#dynamic-context) &middot;
[Dynamic context inspection](#dynamic-context-inspection) &middot;
[Compilation and evaluation](#compilation-and-evaluation)

## Interface

<pre>
signature XPATH =
sig
  type <a href="#type-static_context">static_context</a>
  type <a href="#type-dynamic_context">dynamic_context</a>
  type <a href="#type-compiled_expr">compiled_expr</a>
  type <a href="#type-resource_resolver">resource_resolver</a> = {
    <a href="#fld-resource_resolver.loaddoc">loadDoc</a> : Uri.t -&gt; Xdm.node option,
    <a href="#fld-resource_resolver.loadtext">loadText</a> : Uri.t * Encoding.scheme option -&gt; string option,
    <a href="#fld-resource_resolver.loadcollection">loadCollection</a> : Uri.t option -&gt; Xdm.seq option
  }
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxsteps">maxSteps</a> : int option,
    <a href="#fld-limits.maxcalldepth">maxCallDepth</a> : int option,
    <a href="#fld-limits.maxregexsteps">maxRegexSteps</a> : int option
  }
  exception <a href="#exn-xpatherror">XPathError</a> of {
    <a href="#fld-xpatherror.code">code</a> : XmlName.qname,
    <a href="#fld-xpatherror.message">message</a> : string,
    <a href="#fld-xpatherror.span">span</a> : XmlPos.span option
  }
  val <a href="#val-errorqname">errorQName</a> : string -&gt; XmlName.qname
  val <a href="#val-defaultstatic">defaultStatic</a> : static_context
  val <a href="#val-withnamespace">withNamespace</a> : string * string -&gt; static_context -&gt; static_context
  val <a href="#val-withdefaultelementns">withDefaultElementNs</a> : string option -&gt; static_context -&gt; static_context
  val <a href="#val-withdefaultfunctionns">withDefaultFunctionNs</a> : string -&gt; static_context -&gt; static_context
  val <a href="#val-withbaseuri">withBaseUri</a> : Uri.t -&gt; static_context -&gt; static_context
  val <a href="#val-withdefaultcollation">withDefaultCollation</a> : string -&gt; static_context -&gt; static_context
  val <a href="#val-withfulltext">withFullText</a> : bool -&gt; static_context -&gt; static_context
  val <a href="#val-withstaticfunction">withStaticFunction</a> : XmlName.qname * int * (dynamic_context * Xdm.seq list -&gt; Xdm.seq) -&gt; static_context -&gt; static_context
  val <a href="#val-defaultdynamic">defaultDynamic</a> : dynamic_context
  val <a href="#val-withcontextitem">withContextItem</a> : Xdm.item -&gt; dynamic_context -&gt; dynamic_context
  val <a href="#val-withcontextposition">withContextPosition</a> : int * int -&gt; dynamic_context -&gt; dynamic_context
  val <a href="#val-withcurrentitem">withCurrentItem</a> : Xdm.item -&gt; dynamic_context -&gt; dynamic_context
  val <a href="#val-withcurrentdatetime">withCurrentDateTime</a> : XdmAtomic.date_time -&gt; dynamic_context -&gt; dynamic_context
  val <a href="#val-withvariable">withVariable</a> : XmlName.qname * Xdm.seq -&gt; dynamic_context -&gt; dynamic_context
  val <a href="#val-withresolver">withResolver</a> : resource_resolver -&gt; dynamic_context -&gt; dynamic_context
  val <a href="#val-withlimits">withLimits</a> : limits -&gt; dynamic_context -&gt; dynamic_context
  val <a href="#val-withstaticbaseuri">withStaticBaseUri</a> : Uri.t -&gt; dynamic_context -&gt; dynamic_context
  val <a href="#val-withcollation">withCollation</a> : string * (string * string -&gt; order) -&gt; dynamic_context -&gt; dynamic_context
  val <a href="#val-withcustomfunction">withCustomFunction</a> : XmlName.qname * int * (dynamic_context * Xdm.seq list -&gt; Xdm.seq) -&gt; dynamic_context -&gt; dynamic_context
  val <a href="#val-withtransformhook">withTransformHook</a> : (Xdm.xdm_map -&gt; Xdm.xdm_map) -&gt; dynamic_context -&gt; dynamic_context
  val <a href="#val-withtypecheckhook">withTypeCheckHook</a> : (XmlName.qname * XdmAtomic.atomic -&gt; bool) -&gt; dynamic_context -&gt; dynamic_context
  val <a href="#val-staticbaseuriof">staticBaseUriOf</a> : dynamic_context -&gt; Uri.t option
  val <a href="#val-contextitemof">contextItemOf</a> : dynamic_context -&gt; Xdm.item option
  val <a href="#val-contextpositionof">contextPositionOf</a> : dynamic_context -&gt; int * int
  val <a href="#val-currentitemof">currentItemOf</a> : dynamic_context -&gt; Xdm.item option
  val <a href="#val-variableof">variableOf</a> : dynamic_context * XmlName.qname -&gt; Xdm.seq option
  val <a href="#val-resolverof">resolverOf</a> : dynamic_context -&gt; resource_resolver
  val <a href="#val-limitsof">limitsOf</a> : dynamic_context -&gt; limits
  val <a href="#val-compile">compile</a> : static_context -&gt; string -&gt; compiled_expr
  val <a href="#val-evaluate">evaluate</a> : dynamic_context -&gt; compiled_expr -&gt; Xdm.seq
  val <a href="#val-eval">eval</a> : Xdm.node -&gt; string -&gt; Xdm.seq
  val <a href="#val-evalbool">evalBool</a> : Xdm.node -&gt; string -&gt; bool
  val <a href="#val-evalstring">evalString</a> : Xdm.node -&gt; string -&gt; string
end
</pre>

### <a name="type-static_context"></a>`static_context`

```sml
type static_context
```

Immutable static context holding namespaces, base URI, default collation
and statically registered functions.

### <a name="type-dynamic_context"></a>`dynamic_context`

```sml
type dynamic_context
```

Immutable dynamic context holding focus, variables, resource resolver,
limits, collations and extension hooks.

### <a name="type-compiled_expr"></a>`compiled_expr`

```sml
type compiled_expr
```

A parsed and namespace-resolved XPath 3.1 expression ready for evaluation.

### <a name="type-resource_resolver"></a>`resource_resolver`

```sml
type resource_resolver = {
  loadDoc : Uri.t -> Xdm.node option,
  loadText : Uri.t * Encoding.scheme option -> string option,
  loadCollection : Uri.t option -> Xdm.seq option
}
```

Resource resolver callbacks supplying external documents, unparsed text
and collections to `fn:doc`, `fn:unparsed-text` and `fn:collection`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resource_resolver.loaddoc"></a>`loadDoc` | `Uri.t -> Xdm.node option` |  |
| <a name="fld-resource_resolver.loadtext"></a>`loadText` | `Uri.t * Encoding.scheme option -> string option` |  |
| <a name="fld-resource_resolver.loadcollection"></a>`loadCollection` | `Uri.t option -> Xdm.seq option` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxSteps : int option,
  maxCallDepth : int option,
  maxRegexSteps : int option
}
```

Configurable evaluation budgets guarding against unbounded loops, deep
recursion and regex backtracking. `NONE` disables the bound.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxsteps"></a>`maxSteps` | `int option` |  |
| <a name="fld-limits.maxcalldepth"></a>`maxCallDepth` | `int option` |  |
| <a name="fld-limits.maxregexsteps"></a>`maxRegexSteps` | `int option` |  |

### <a name="exn-xpatherror"></a>`XPathError`

```sml
exception XPathError of {
  code : XmlName.qname,
  message : string,
  span : XmlPos.span option
}
```

Raised on static syntax/binding errors (`XPST*`), type errors (`XPTY*`),
dynamic errors (`XPDY*`, `XQDY*`) and F&amp;O 3.1 errors (`FO*`, `SE*`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xpatherror.code"></a>`code` | `XmlName.qname` |  |
| <a name="fld-xpatherror.message"></a>`message` | `string` |  |
| <a name="fld-xpatherror.span"></a>`span` | `XmlPos.span option` |  |

### <a name="val-errorqname"></a>`errorQName`

```sml
val errorQName : string -> XmlName.qname
```

`errorQName localName` builds the standard `err:` error QName for
`localName` in `http://www.w3.org/2005/xqt-errors`.

**Example** `#localName (errorQName "XPST0003") = "XPST0003"`

## Static context

### <a name="val-defaultstatic"></a>`defaultStatic`

```sml
val defaultStatic : static_context
```

Default XPath 3.1 static context with standard `xml`, `xs`, `fn`, `math`,
[`map`](../../basis/sig/LIST.md#val-map), `array`, `err` and `output` prefix bindings.

**Example** `evalString (Xdm.fromDocument (Xml.parse "<a/>")) "1 + 2" = "3"`

### <a name="val-withnamespace"></a>`withNamespace`

```sml
val withNamespace : string * string -> static_context -> static_context
```

`withNamespace (prefix, uri) sc` binds namespace `prefix` to `uri` in `sc`.

### <a name="val-withdefaultelementns"></a>`withDefaultElementNs`

```sml
val withDefaultElementNs : string option -> static_context -> static_context
```

`withDefaultElementNs uriOpt sc` sets the default element/type namespace in `sc`.

### <a name="val-withdefaultfunctionns"></a>`withDefaultFunctionNs`

```sml
val withDefaultFunctionNs : string -> static_context -> static_context
```

`withDefaultFunctionNs uri sc` sets the default function namespace in `sc`.

### <a name="val-withbaseuri"></a>`withBaseUri`

```sml
val withBaseUri : Uri.t -> static_context -> static_context
```

`withBaseUri u sc` sets the static base URI of `sc` to `u`.

### <a name="val-withdefaultcollation"></a>`withDefaultCollation`

```sml
val withDefaultCollation : string -> static_context -> static_context
```

`withDefaultCollation uri sc` sets the default collation URI of `sc`.

### <a name="val-withfulltext"></a>`withFullText`

```sml
val withFullText : bool -> static_context -> static_context
```

`withFullText b sc` toggles Full Text 3.0 extension syntax in `sc`.

### <a name="val-withstaticfunction"></a>`withStaticFunction`

```sml
val withStaticFunction : XmlName.qname * int * (dynamic_context * Xdm.seq list -> Xdm.seq) -> static_context -> static_context
```

`withStaticFunction (name, arity, f) sc` registers custom function `name#arity` on `sc`.

## Dynamic context

### <a name="val-defaultdynamic"></a>`defaultDynamic`

```sml
val defaultDynamic : dynamic_context
```

Default offline-safe dynamic context with `Deny` resolver and standard limits.

**Example** `not (isSome (contextItemOf defaultDynamic))`

### <a name="val-withcontextitem"></a>`withContextItem`

```sml
val withContextItem : Xdm.item -> dynamic_context -> dynamic_context
```

`withContextItem item dc` sets the context item of `dc` to `item` with focus `(1, 1)`.

### <a name="val-withcontextposition"></a>`withContextPosition`

```sml
val withContextPosition : int * int -> dynamic_context -> dynamic_context
```

`withContextPosition (pos, size) dc` sets `fn:position()` and `fn:last()` on `dc`.

### <a name="val-withcurrentitem"></a>`withCurrentItem`

```sml
val withCurrentItem : Xdm.item -> dynamic_context -> dynamic_context
```

`withCurrentItem item dc` sets the XSLT `fn:current()` item hook on `dc`.

### <a name="val-withcurrentdatetime"></a>`withCurrentDateTime`

```sml
val withCurrentDateTime : XdmAtomic.date_time -> dynamic_context -> dynamic_context
```

`withCurrentDateTime dt dc` pins `fn:current-dateTime()` and implicit timezone on `dc`.

### <a name="val-withvariable"></a>`withVariable`

```sml
val withVariable : XmlName.qname * Xdm.seq -> dynamic_context -> dynamic_context
```

`withVariable (name, value) dc` binds external variable `$name` to `value` in `dc`.

### <a name="val-withresolver"></a>`withResolver`

```sml
val withResolver : resource_resolver -> dynamic_context -> dynamic_context
```

`withResolver r dc` installs resource resolver `r` on `dc`.

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : limits -> dynamic_context -> dynamic_context
```

`withLimits lim dc` sets step, recursion depth and regex limits `lim` on `dc`.

### <a name="val-withstaticbaseuri"></a>`withStaticBaseUri`

```sml
val withStaticBaseUri : Uri.t -> dynamic_context -> dynamic_context
```

`withStaticBaseUri u dc` overrides the static base URI exposed to `fn:static-base-uri()` on `dc`.

### <a name="val-withcollation"></a>`withCollation`

```sml
val withCollation : string * (string * string -> order) -> dynamic_context -> dynamic_context
```

`withCollation (uri, cmp) dc` registers a custom collation comparator `cmp` under `uri`.

### <a name="val-withcustomfunction"></a>`withCustomFunction`

```sml
val withCustomFunction : XmlName.qname * int * (dynamic_context * Xdm.seq list -> Xdm.seq) -> dynamic_context -> dynamic_context
```

`withCustomFunction (name, arity, f) dc` registers custom function `name#arity` on `dc`.

### <a name="val-withtransformhook"></a>`withTransformHook`

```sml
val withTransformHook : (Xdm.xdm_map -> Xdm.xdm_map) -> dynamic_context -> dynamic_context
```

`withTransformHook h dc` installs the callback `h` invoked by `fn:transform()`.

### <a name="val-withtypecheckhook"></a>`withTypeCheckHook`

```sml
val withTypeCheckHook : (XmlName.qname * XdmAtomic.atomic -> bool) -> dynamic_context -> dynamic_context
```

`withTypeCheckHook h dc` installs user-defined atomic type predicate `h` for `instance of` and `cast as`.

## Dynamic context inspection

### <a name="val-staticbaseuriof"></a>`staticBaseUriOf`

```sml
val staticBaseUriOf : dynamic_context -> Uri.t option
```

`staticBaseUriOf dc` returns the static base URI configured on `dc`, if any.

### <a name="val-contextitemof"></a>`contextItemOf`

```sml
val contextItemOf : dynamic_context -> Xdm.item option
```

`contextItemOf dc` returns the current context item of `dc`, if any.

### <a name="val-contextpositionof"></a>`contextPositionOf`

```sml
val contextPositionOf : dynamic_context -> int * int
```

`contextPositionOf dc` returns `(position, last)` of `dc`.

### <a name="val-currentitemof"></a>`currentItemOf`

```sml
val currentItemOf : dynamic_context -> Xdm.item option
```

`currentItemOf dc` returns the XSLT `current()` item configured on `dc`, if any.

### <a name="val-variableof"></a>`variableOf`

```sml
val variableOf : dynamic_context * XmlName.qname -> Xdm.seq option
```

`variableOf (dc, name)` looks up the binding of variable `$name` in `dc`.

### <a name="val-resolverof"></a>`resolverOf`

```sml
val resolverOf : dynamic_context -> resource_resolver
```

`resolverOf dc` returns the resource resolver configured on `dc`.

### <a name="val-limitsof"></a>`limitsOf`

```sml
val limitsOf : dynamic_context -> limits
```

`limitsOf dc` returns the evaluation limits configured on `dc`.

## Compilation and evaluation

### <a name="val-compile"></a>`compile`

```sml
val compile : static_context -> string -> compiled_expr
```

`compile sc expr` parses and resolves XPath 3.1 expression `expr` under `sc`.

**Raises** [`XPathError`](#exn-xpatherror) (`XPST0003`, `XPST0081`, `XQST0039`) on syntax or
static binding errors.

### <a name="val-evaluate"></a>`evaluate`

```sml
val evaluate : dynamic_context -> compiled_expr -> Xdm.seq
```

`evaluate dc expr` evaluates compiled expression `expr` under dynamic context `dc`.

**Raises** [`XPathError`](#exn-xpatherror) on dynamic, type, F&amp;O or budget-limit errors.

**Example** `Xdm.count (evaluate defaultDynamic (compile defaultStatic "1 to 5")) = 5`

### <a name="val-eval"></a>`eval`

```sml
val eval : Xdm.node -> string -> Xdm.seq
```

`eval node expr` compiles and evaluates `expr` with `node` as context item.

**Raises** [`XPathError`](#exn-xpatherror) on syntax, type or evaluation errors.

**Example** `Xdm.count (eval (Xdm.fromDocument (Xml.parse "<r><a/><a/></r>")) "//a") = 2`

### <a name="val-evalbool"></a>`evalBool`

```sml
val evalBool : Xdm.node -> string -> bool
```

`evalBool node expr` evaluates `expr` on `node` and returns its effective boolean value.

**Raises** [`XPathError`](#exn-xpatherror) on syntax, type or evaluation errors.

**Example** `evalBool (Xdm.fromDocument (Xml.parse "<r><x>10</x></r>")) "/r/x = 10"`

### <a name="val-evalstring"></a>`evalString`

```sml
val evalString : Xdm.node -> string -> string
```

`evalString node expr` evaluates `expr` on `node` and returns its `fn:string()` value.

**Raises** [`XPathError`](#exn-xpatherror) on syntax, type or evaluation errors.

**Example** `evalString (Xdm.fromDocument (Xml.parse "<r><a>hi</a><b>!</b></r>")) "string-join(//*/text(), '')" = "hi!"`

---

<sub>Generated by runedoc from lib/xpath/xpath\_sig.sml; do not edit.</sub>
