(* XProc 3.0 XML Pipeline Language compiler, multi-content-type port scheduler,
   compound steps, and Standard Step Library.

   Compiles `<p:declare-step>` and `<p:library>` pipelines with implicit
   primary port wiring, static dependency sorting with `err:XS0001` cycle
   rejection, compound steps (`p:for-each`, `p:viewport`, `p:choose`, `p:if`,
   `p:group`, `p:try`/`p:catch`/`p:finally`), multi-content-type ports
   (XML, JSON, text, binary), cross-library steps (`p:xinclude`, `p:xslt`,
   `p:xquery`, `p:validate-with-xml-schema`, `p:validate-with-dtd`,
   `p:validate-with-relax-ng`),
   default-deny sandboxed I/O, and a pluggable `p:xsl-formatter` hook.

   Area: XML and Web *)
signature XPROC =
sig
  (* Typed document content flowing across XProc 3.0 ports. *)
  datatype payload =
      XmlPayload of Xdm.node
    | JsonPayload of Xdm.item
    | TextPayload of string
    | BinaryPayload of Word8Vector.vector

  (* A document traveling through a pipeline port with its MIME media type,
     document properties map, and typed payload. *)
  type port_doc = {
    contentType : string,
    properties : Xdm.xdm_map,
    payload : payload
  }

  (* Handler function implementing a custom atomic step registered via
     `withCustomStep`. *)
  type step_handler = {
    inputs : (string * port_doc list) list,
    options : (XmlName.qname * Xdm.seq) list
  } -> (string * port_doc list) list

  (* Immutable XProc 3.0 compiler and runtime configuration. *)
  type config

  (* A compiled, statically validated, topologically sorted XProc 3.0 pipeline. *)
  type compiled_pipeline

  (* Raised on static (`err:XS*`), dynamic (`err:XD*`), and step (`err:XC*`)
     pipeline errors. *)
  exception XProcError of {
    code : XmlName.qname,
    message : string,
    span : XmlPos.span option
  }

  (* ---- Configuration ---- *)

  (* Default offline-safe configuration denying external `p:load`, `p:store`,
     `p:http-request`, and `p:os-exec` steps.

     Example: `let val p = compile defaultConfig (Xml.parse "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'><p:input port='source'/><p:output port='result'/><p:add-attribute match='/*' attribute-name='ok' attribute-value='1'/></p:declare-step>") val out = run p {inputs = [("source", [xmlDoc (Xdm.fromDocument (Xml.parse "<a/>"))])], options = []} in case out of [("result", [{payload = XmlPayload n, ...}])] => XdmSerialize.serializeString (XdmSerialize.withOmitXmlDecl true XdmSerialize.default) (Xdm.singleton (Xdm.Node n)) = "<a ok=\"1\"/>" | _ => false end` *)
  val defaultConfig : config

  (* `withResolver r cfg` installs external document and text resource resolver
     `r` on `cfg` for `p:load`, `<p:document>`, `p:xinclude`, and XPath. *)
  val withResolver : XPath.resource_resolver -> config -> config

  (* `withImportResolver r cfg` installs `<p:import>` pipeline and library
     loader `r` on `cfg`. *)
  val withImportResolver : (Uri.t -> Xml.document option) -> config -> config

  (* `withOutputSink s cfg` installs output sink callback `s` on `cfg` for
     `p:store`. *)
  val withOutputSink : (Uri.t * port_doc -> unit) -> config -> config

  (* `withCustomStep (name, h) cfg` registers step handler `h` for step QName
     `name` on `cfg`, overriding any built-in step with the same name. *)
  val withCustomStep : XmlName.qname * step_handler -> config -> config

  (* `withXslFormatter f cfg` installs callback `f` for `p:xsl-formatter` on
     `cfg`.

     Example: `let val cfg = withXslFormatter (fn (d, _) => textDoc ("PDF:" ^ (case #payload d of XmlPayload n => Xdm.stringValue n | _ => ""))) defaultConfig val p = compile cfg (Xml.parse "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'><p:input port='source'/><p:output port='result'/><p:xsl-formatter/></p:declare-step>") val out = run p {inputs = [("source", [xmlDoc (Xdm.fromDocument (Xml.parse "<fo>hi</fo>"))])], options = []} in case out of [("result", [{payload = TextPayload s, ...}])] => s = "PDF:hi" | _ => false end` *)
  val withXslFormatter : (port_doc * (XmlName.qname * Xdm.seq) list -> port_doc) -> config -> config

  (* ---- Port document constructors ---- *)

  (* `xmlDoc n` wraps XDM node `n` as an `application/xml` port document. *)
  val xmlDoc : Xdm.node -> port_doc

  (* `jsonDoc it` wraps XDM item `it` as an `application/json` port document. *)
  val jsonDoc : Xdm.item -> port_doc

  (* `textDoc s` wraps UTF-8 string `s` as a `text/plain` port document. *)
  val textDoc : string -> port_doc

  (* `binaryDoc bv` wraps bytes `bv` as an `application/octet-stream` port
     document. *)
  val binaryDoc : Word8Vector.vector -> port_doc

  (* ---- Compilation and execution ---- *)

  (* `compile cfg doc` parses, resolves ports, checks cycles, and compiles
     XProc 3.0 XML document `doc` under `cfg`.

     Raises: `XProcError` (`XS0001` on cyclic dependencies, `XS0022` on invalid
     pipes, `XS0032` on unbound primary inputs, `XS0044` on unknown steps). *)
  val compile : config -> Xml.document -> compiled_pipeline

  (* `run pipe req` executes compiled pipeline `pipe` with input ports and
     options from `req`, returning all output port sequences.

     Raises: `XProcError` on dynamic (`XD*`) or step (`XC*`) execution errors.

     Example: `let val p = compile defaultConfig (Xml.parse "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'><p:input port='source' sequence='true'/><p:output port='result'/><p:count/></p:declare-step>") val out = run p {inputs = [("source", [textDoc "a", textDoc "b", textDoc "c"])], options = []} in case out of [("result", [{payload = XmlPayload n, ...}])] => Xdm.stringValue n = "3" | _ => false end` *)
  val run : compiled_pipeline -> {
    inputs : (string * port_doc list) list,
    options : (XmlName.qname * Xdm.seq) list
  } -> (string * port_doc list) list
end
