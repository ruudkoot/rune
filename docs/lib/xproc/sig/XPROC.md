# signature XPROC

[XProc](../README.md) &rsaquo; XML and Web &rsaquo; **XPROC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/xproc/xproc\_sig.sml](../../../../lib/xproc/xproc_sig.sml) |

## Synopsis

```sml
signature XPROC
structure XProc :> XPROC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XProc`](../str/XProc.md) |  | [lib/xproc/xproc.sml](../../../../lib/xproc/xproc.sml) |

XProc 3.0 XML Pipeline Language compiler, multi-content-type port scheduler,
compound steps, and Standard Step Library.

Compiles `<p:declare-step>` and `<p:library>` pipelines with implicit
primary port wiring, static dependency sorting with `err:XS0001` cycle
rejection, compound steps (`p:for-each`, `p:viewport`, `p:choose`, `p:if`,
`p:group`, `p:try`/`p:catch`/`p:finally`), multi-content-type ports
(XML, JSON, text, binary), cross-library steps (`p:xinclude`, `p:xslt`,
`p:xquery`, `p:validate-with-xml-schema`, `p:validate-with-dtd`,
`p:validate-with-relax-ng`),
default-deny sandboxed I/O, and a pluggable `p:xsl-formatter` hook.

## Contents

[Configuration](#configuration) &middot;
[Port document constructors](#port-document-constructors) &middot;
[Compilation and execution](#compilation-and-execution)

## Interface

<pre>
signature XPROC =
sig
  datatype <a href="#type-payload">payload</a> =
      <a href="#con-xmlpayload">XmlPayload</a> of Xdm.node
    | <a href="#con-jsonpayload">JsonPayload</a> of Xdm.item
    | <a href="#con-textpayload">TextPayload</a> of string
    | <a href="#con-binarypayload">BinaryPayload</a> of Word8Vector.vector
  type <a href="#type-port_doc">port_doc</a> = {
    <a href="#fld-port_doc.contenttype">contentType</a> : string,
    <a href="#fld-port_doc.properties">properties</a> : Xdm.xdm_map,
    <a href="#fld-port_doc.payload">payload</a> : payload
  }
  type <a href="#type-step_handler">step_handler</a> = {
    <a href="#fld-step_handler.inputs">inputs</a> : (string * port_doc list) list,
    <a href="#fld-step_handler.options">options</a> : (XmlName.qname * Xdm.seq) list
  } -&gt; (string * port_doc list) list
  type <a href="#type-config">config</a>
  type <a href="#type-compiled_pipeline">compiled_pipeline</a>
  exception <a href="#exn-xprocerror">XProcError</a> of {
    <a href="#fld-xprocerror.code">code</a> : XmlName.qname,
    <a href="#fld-xprocerror.message">message</a> : string,
    <a href="#fld-xprocerror.span">span</a> : XmlPos.span option
  }
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  val <a href="#val-withresolver">withResolver</a> : XPath.resource_resolver -&gt; config -&gt; config
  val <a href="#val-withimportresolver">withImportResolver</a> : (Uri.t -&gt; Xml.document option) -&gt; config -&gt; config
  val <a href="#val-withoutputsink">withOutputSink</a> : (Uri.t * port_doc -&gt; unit) -&gt; config -&gt; config
  val <a href="#val-withcustomstep">withCustomStep</a> : XmlName.qname * step_handler -&gt; config -&gt; config
  val <a href="#val-withxslformatter">withXslFormatter</a> : (port_doc * (XmlName.qname * Xdm.seq) list -&gt; port_doc) -&gt; config -&gt; config
  val <a href="#val-xmldoc">xmlDoc</a> : Xdm.node -&gt; port_doc
  val <a href="#val-jsondoc">jsonDoc</a> : Xdm.item -&gt; port_doc
  val <a href="#val-textdoc">textDoc</a> : string -&gt; port_doc
  val <a href="#val-binarydoc">binaryDoc</a> : Word8Vector.vector -&gt; port_doc
  val <a href="#val-compile">compile</a> : config -&gt; Xml.document -&gt; compiled_pipeline
  val <a href="#val-run">run</a> : compiled_pipeline -&gt; {
    <a href="#fld-run.inputs">inputs</a> : (string * port_doc list) list,
    <a href="#fld-run.options">options</a> : (XmlName.qname * Xdm.seq) list
  } -&gt; (string * port_doc list) list
end
</pre>

### <a name="type-payload"></a>`payload`

```sml
datatype payload =
    XmlPayload of Xdm.node
  | JsonPayload of Xdm.item
  | TextPayload of string
  | BinaryPayload of Word8Vector.vector
```

Typed document content flowing across XProc 3.0 ports.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-xmlpayload"></a>`XmlPayload` | `Xdm.node` |  |
| <a name="con-jsonpayload"></a>`JsonPayload` | `Xdm.item` |  |
| <a name="con-textpayload"></a>`TextPayload` | `string` |  |
| <a name="con-binarypayload"></a>`BinaryPayload` | `Word8Vector.vector` |  |

### <a name="type-port_doc"></a>`port_doc`

```sml
type port_doc = {
  contentType : string,
  properties : Xdm.xdm_map,
  payload : payload
}
```

A document traveling through a pipeline port with its MIME media type,
document properties map, and typed payload.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-port_doc.contenttype"></a>`contentType` | `string` |  |
| <a name="fld-port_doc.properties"></a>`properties` | `Xdm.xdm_map` |  |
| <a name="fld-port_doc.payload"></a>`payload` | `payload` |  |

### <a name="type-step_handler"></a>`step_handler`

```sml
type step_handler = {
  inputs : (string * port_doc list) list,
  options : (XmlName.qname * Xdm.seq) list
} -> (string * port_doc list) list
```

Handler function implementing a custom atomic step registered via
[`withCustomStep`](#val-withcustomstep).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-step_handler.inputs"></a>`inputs` | `(string * port_doc list) list` |  |
| <a name="fld-step_handler.options"></a>`options` | `(XmlName.qname * Xdm.seq) list` |  |

### <a name="type-config"></a>`config`

```sml
type config
```

Immutable XProc 3.0 compiler and runtime configuration.

### <a name="type-compiled_pipeline"></a>`compiled_pipeline`

```sml
type compiled_pipeline
```

A compiled, statically validated, topologically sorted XProc 3.0 pipeline.

### <a name="exn-xprocerror"></a>`XProcError`

```sml
exception XProcError of {
  code : XmlName.qname,
  message : string,
  span : XmlPos.span option
}
```

Raised on static (`err:XS*`), dynamic (`err:XD*`), and step (`err:XC*`)
pipeline errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xprocerror.code"></a>`code` | `XmlName.qname` |  |
| <a name="fld-xprocerror.message"></a>`message` | `string` |  |
| <a name="fld-xprocerror.span"></a>`span` | `XmlPos.span option` |  |

## Configuration

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default offline-safe configuration denying external `p:load`, `p:store`,
`p:http-request`, and `p:os-exec` steps.

**Example** `let val p = compile defaultConfig (Xml.parse "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'><p:input port='source'/><p:output port='result'/><p:add-attribute match='/*' attribute-name='ok' attribute-value='1'/></p:declare-step>") val out = run p {inputs = [("source", [xmlDoc (Xdm.fromDocument (Xml.parse "<a/>"))])], options = []} in case out of [("result", [{payload = XmlPayload n, ...}])] => XdmSerialize.serializeString (XdmSerialize.withOmitXmlDecl true XdmSerialize.default) (Xdm.singleton (Xdm.Node n)) = "<a ok=\"1\"/>" | _ => false end`

### <a name="val-withresolver"></a>`withResolver`

```sml
val withResolver : XPath.resource_resolver -> config -> config
```

`withResolver r cfg` installs external document and text resource resolver
`r` on `cfg` for `p:load`, `<p:document>`, `p:xinclude`, and XPath.

### <a name="val-withimportresolver"></a>`withImportResolver`

```sml
val withImportResolver : (Uri.t -> Xml.document option) -> config -> config
```

`withImportResolver r cfg` installs `<p:import>` pipeline and library
loader `r` on `cfg`.

### <a name="val-withoutputsink"></a>`withOutputSink`

```sml
val withOutputSink : (Uri.t * port_doc -> unit) -> config -> config
```

`withOutputSink s cfg` installs output sink callback `s` on `cfg` for
`p:store`.

### <a name="val-withcustomstep"></a>`withCustomStep`

```sml
val withCustomStep : XmlName.qname * step_handler -> config -> config
```

`withCustomStep (name, h) cfg` registers step handler `h` for step QName
`name` on `cfg`, overriding any built-in step with the same name.

### <a name="val-withxslformatter"></a>`withXslFormatter`

```sml
val withXslFormatter : (port_doc * (XmlName.qname * Xdm.seq) list -> port_doc) -> config -> config
```

`withXslFormatter f cfg` installs callback `f` for `p:xsl-formatter` on
`cfg`.

**Example** `let val cfg = withXslFormatter (fn (d, _) => textDoc ("PDF:" ^ (case #payload d of XmlPayload n => Xdm.stringValue n | _ => ""))) defaultConfig val p = compile cfg (Xml.parse "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'><p:input port='source'/><p:output port='result'/><p:xsl-formatter/></p:declare-step>") val out = run p {inputs = [("source", [xmlDoc (Xdm.fromDocument (Xml.parse "<fo>hi</fo>"))])], options = []} in case out of [("result", [{payload = TextPayload s, ...}])] => s = "PDF:hi" | _ => false end`

## Port document constructors

### <a name="val-xmldoc"></a>`xmlDoc`

```sml
val xmlDoc : Xdm.node -> port_doc
```

`xmlDoc n` wraps XDM node `n` as an `application/xml` port document.

### <a name="val-jsondoc"></a>`jsonDoc`

```sml
val jsonDoc : Xdm.item -> port_doc
```

`jsonDoc it` wraps XDM item `it` as an `application/json` port document.

### <a name="val-textdoc"></a>`textDoc`

```sml
val textDoc : string -> port_doc
```

`textDoc s` wraps UTF-8 string `s` as a `text/plain` port document.

### <a name="val-binarydoc"></a>`binaryDoc`

```sml
val binaryDoc : Word8Vector.vector -> port_doc
```

`binaryDoc bv` wraps bytes `bv` as an `application/octet-stream` port
document.

## Compilation and execution

### <a name="val-compile"></a>`compile`

```sml
val compile : config -> Xml.document -> compiled_pipeline
```

`compile cfg doc` parses, resolves ports, checks cycles, and compiles
XProc 3.0 XML document `doc` under `cfg`.

**Raises** [`XProcError`](#exn-xprocerror) (`XS0001` on cyclic dependencies, `XS0022` on invalid
pipes, `XS0032` on unbound primary inputs, `XS0044` on unknown steps).

### <a name="val-run"></a>`run`

```sml
val run : compiled_pipeline -> {
  inputs : (string * port_doc list) list,
  options : (XmlName.qname * Xdm.seq) list
} -> (string * port_doc list) list
```

`run pipe req` executes compiled pipeline `pipe` with input ports and
options from `req`, returning all output port sequences.

**Raises** [`XProcError`](#exn-xprocerror) on dynamic (`XD*`) or step (`XC*`) execution errors.

**Example** `let val p = compile defaultConfig (Xml.parse "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'><p:input port='source' sequence='true'/><p:output port='result'/><p:count/></p:declare-step>") val out = run p {inputs = [("source", [textDoc "a", textDoc "b", textDoc "c"])], options = []} in case out of [("result", [{payload = XmlPayload n, ...}])] => Xdm.stringValue n = "3" | _ => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-run.inputs"></a>`inputs` | `(string * port_doc list) list` |  |
| <a name="fld-run.options"></a>`options` | `(XmlName.qname * Xdm.seq) list` |  |

---

<sub>Generated by runedoc from lib/xproc/xproc\_sig.sml; do not edit.</sub>
