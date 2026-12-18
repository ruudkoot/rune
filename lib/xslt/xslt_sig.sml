(* XSL Transformations (XSLT) 3.0 compiler, package linker, and transformation
   engine over `lib/xml`, `lib/xdm`, and `lib/xpath`.

   Supports `<xsl:stylesheet>`, `<xsl:transform>`, simplified literal-result
   stylesheets, `<xsl:package>` with visibility and `<xsl:accept>` /
   `<xsl:override>`, `<xsl:include>` / `<xsl:import>`, static parameters,
   `use-when`, shadow attributes, section 6.4 pattern priorities including JSON
   predicate patterns, modes, grouping, iteration, merging, accumulators,
   try/catch, keys, numbering, regex analysis, serialization maps, and
   sandbox-gated `<xsl:evaluate>`.

   Area: XML and Web *)
signature XSLT =
sig
  (* Immutable stylesheet and package compilation configuration. *)
  type compile_config

  (* Immutable transformation runtime configuration. *)
  type run_config

  (* A compiled, self-contained XSLT 3.0 package ready for `<xsl:use-package>`. *)
  type compiled_package

  (* A compiled, linked XSLT 3.0 stylesheet ready for transformation. *)
  type compiled_stylesheet

  (* A compiled standalone XSLT 3.0 match pattern (section 5.5). *)
  type compiled_pattern

  (* Transformation result carrying the principal output sequence, its
     serialization parameters, and any `<xsl:result-document>` secondary outputs. *)
  type output_result = {
    principal : Xdm.seq,
    principalFormat : XdmSerialize.params,
    secondary : (Uri.t * Xdm.seq * XdmSerialize.params) list
  }

  (* Raised on XSLT 3.0 static (`XTSE*`), dynamic (`XTDE*`), type (`XTTE*`)
     and termination (`XTMM*`) errors. *)
  exception XsltError of {
    code : XmlName.qname,
    message : string,
    span : XmlPos.span option
  }

  (* ---- Compilation configuration ---- *)

  (* Default offline-safe compilation configuration with `<xsl:evaluate>` disabled.

     Example: `let val ss = compileStylesheet defaultCompile (Xml.parse "<out xsl:version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:value-of select='1 + 2'/></out>") in XdmSerialize.serializeString (XdmSerialize.withOmitXmlDecl true (#principalFormat (transform defaultRun ss (SOME (Xdm.fromDocument (Xml.parse "<r/>")))))) (#principal (transform defaultRun ss (SOME (Xdm.fromDocument (Xml.parse "<r/>"))))) = "<out>3</out>" end` *)
  val defaultCompile : compile_config

  (* `withPackage pkg cfg` registers compiled package `pkg` for `<xsl:use-package>` lookup in `cfg`. *)
  val withPackage : compiled_package -> compile_config -> compile_config

  (* `withSchema schema cfg` attaches compiled XSD 1.1 `schema` for schema-aware compilation and validation in `cfg`. *)
  val withSchema : Xsd.schema -> compile_config -> compile_config

  (* `withImportResolver r cfg` installs resolver `r` for `<xsl:import>` and `<xsl:include>` in `cfg`. *)
  val withImportResolver : (Uri.t -> Xml.document option) -> compile_config -> compile_config

  (* `withAllowEvaluate b cfg` enables or disables dynamic `<xsl:evaluate>` execution in `cfg` (default `false`). *)
  val withAllowEvaluate : bool -> compile_config -> compile_config

  (* `withStaticParam (name, value) cfg` supplies compile-time static parameter `name` with `value` in `cfg`. *)
  val withStaticParam : XmlName.qname * Xdm.seq -> compile_config -> compile_config

  (* ---- Compilation ---- *)

  (* `compilePackage cfg doc` compiles XML document `doc` into a reusable XSLT 3.0 package under `cfg`.

     Raises: `XsltError` (`XTSE*`) on syntax, visibility or package linking errors. *)
  val compilePackage : compile_config -> Xml.document -> compiled_package

  (* `compileStylesheet cfg doc` compiles and links XML document `doc` into an executable stylesheet under `cfg`.

     Raises: `XsltError` (`XTSE*`) on static, pattern, or unimplemented abstract component errors.

     Example: `let val xsl = Xml.parse "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' expand-text='yes'><xsl:output method='text'/><xsl:template match='/'>Hello {/a}!</xsl:template></xsl:stylesheet>" val ss = compileStylesheet defaultCompile xsl val r = transform defaultRun ss (SOME (Xdm.fromDocument (Xml.parse "<a>XSLT3</a>"))) in XdmSerialize.serializeString (#principalFormat r) (#principal r) = "Hello XSLT3!" end` *)
  val compileStylesheet : compile_config -> Xml.document -> compiled_stylesheet

  (* ---- Runtime configuration ---- *)

  (* Default offline-safe runtime configuration with no parameters and default mode. *)
  val defaultRun : run_config

  (* `withParam (name, value) cfg` binds stylesheet `<xsl:param>` `name` to `value` in `cfg`.

     Example: `let val xsl = Xml.parse "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:param name='k' select='0'/><xsl:output method='text'/><xsl:template name='xsl:initial-template'><xsl:value-of select='$k * 2'/></xsl:template></xsl:stylesheet>" val ss = compileStylesheet defaultCompile xsl val q = {uri = NONE, localName = "k", prefix = NONE} val rc = withParam (q, Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, "21")))) defaultRun val r = transform rc ss NONE in XdmSerialize.serializeString (#principalFormat r) (#principal r) = "42" end` *)
  val withParam : XmlName.qname * Xdm.seq -> run_config -> run_config

  (* `withInitialMode mode cfg` selects `mode` as the initial template matching mode in `cfg`. *)
  val withInitialMode : XmlName.qname -> run_config -> run_config

  (* `withInitialTemplate name cfg` selects named template `name` as the transformation entry point in `cfg`. *)
  val withInitialTemplate : XmlName.qname -> run_config -> run_config

  (* `withResolver r cfg` installs external document and text resolver `r` in `cfg`. *)
  val withResolver : XPath.resource_resolver -> run_config -> run_config

  (* `withLimits lim cfg` sets XPath step, recursion depth and regex budgets `lim` in `cfg`. *)
  val withLimits : XPath.limits -> run_config -> run_config

  (* ---- Transformation ---- *)

  (* `transform cfg ss docOpt` transforms optional source tree `docOpt` using stylesheet `ss` under `cfg`.

     Raises: `XsltError` (`XTDE*`, `XTTE*`, `XTMM*`) on dynamic, type or evaluation errors. *)
  val transform : run_config -> compiled_stylesheet -> Xdm.node option -> output_result

  (* `transformStream cfg ss (reader, writer)` transforms XML events from `reader` into `writer` using `ss` under `cfg`.

     Raises: `XsltError` on transformation errors (XML well-formedness errors propagate from the underlying stream). *)
  val transformStream : run_config -> compiled_stylesheet -> XmlStream.reader * XmlStream.writer -> unit

  (* ---- Standalone XSLT 3.0 pattern matching ---- *)

  (* `compilePattern (resolveNs, src)` parses and compiles an XSLT 3.0 match pattern `src`.

     Supports unions, `intersect`/`except`, predicates, parenthesized groups,
     root patterns, and `id()`/`key()`, resolving prefixes via `resolveNs`.

     Raises: `XsltError` (`XTSE0340`) on invalid pattern syntax or undeclared namespace prefixes.

     Example: `let val p = compilePattern (fn _ => NONE, "item[@ok='1']") val doc = Xdm.fromDocument (Xml.parse "<r><item ok='1'/><item ok='0'/></r>") in length (selectMatchingNodes (XPath.defaultDynamic, p, doc)) = 1 end` *)
  val compilePattern : (string -> string option) * string -> compiled_pattern

  (* `matchPattern (dc, pat, item)` reports whether XDM `item` matches compiled
     pattern `pat` under dynamic context `dc`.

     Raises: `XsltError` or `XPath.XPathError` if evaluating a pattern predicate fails.

     Example: `let val p = compilePattern (fn _ => NONE, "/") val doc = Xdm.fromDocument (Xml.parse "<a/>") in matchPattern (XPath.defaultDynamic, p, Xdm.Node doc) end` *)
  val matchPattern : XPath.dynamic_context * compiled_pattern * Xdm.item -> bool

  (* `selectMatchingNodes (dc, pat, root)` returns every node matching `pat` in `root`'s subtree.

     Includes attributes and returns matches in forward document order without
     duplicates.

     Raises: `XsltError` or `XPath.XPathError` if evaluating a pattern predicate fails. *)
  val selectMatchingNodes : XPath.dynamic_context * compiled_pattern * Xdm.node -> Xdm.node list
end
