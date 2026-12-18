(* XQuery 3.1 compiler and evaluator with bidirectional XQueryX 3.1 XML AST
   codec, XQuery Update Facility 3.0 functional PULs, and Full Text 3.0.

   Supports XQuery 3.1 prologs and library modules, generalized FLWOR
   expressions (tumbling and sliding windows, `group by`, `allowing empty`,
   `count`), direct and computed XML constructors with boundary-space and
   `copy-namespaces` control, `switch`, `typeswitch`, `try`/`catch`,
   `validate` via `Xsd`, string constructors, direct bidirectional XQueryX 3.1
   (`http://www.w3.org/2005/XQueryX`) conversion, gated XQuery Update Facility
   3.0 with immutable snapshot tree rebuilding, and gated Full Text 3.0
   positional algebra with Porter2 stemming and BM25 relevance scoring.

   Area: XML and Web *)
signature XQUERY =
sig
  (* Immutable compiler configuration controlling Update 3.0, Full Text 3.0,
     linguistic callbacks, schema, module resolver and static context options. *)
  type config

  (* A compiled XQuery 3.1 module ready for evaluation or XQueryX conversion. *)
  type compiled_query

  (* A validated Pending Update List produced by XQuery Update Facility 3.0. *)
  type pul

  (* Pluggable natural-language callbacks for Full Text 3.0 stemming,
     thesaurus expansion and stop-word lists. *)
  type ft_linguistic = {
    stem : string * string -> string,            (* `(lang, token) -> stem` *)
    thesaurus : string * string -> string list,  (* `(uri, phrase) -> synonyms` *)
    stopWords : string -> string list            (* `lang -> stop words` *)
  }

  (* Evaluation output carrying the resulting XDM sequence and optional PUL. *)
  type eval_result = {
    value : Xdm.seq,
    updates : pul option
  }

  (* Raised on static (`XPST*`, `XQST*`, `XUST*`), type (`XPTY*`, `XQTY*`,
     `XUTY*`), dynamic (`XPDY*`, `XQDY*`, `XUDY*`), F&O (`FO*`) or Full Text
     (`FT*`) errors. *)
  exception XQueryError of {
    code : XmlName.qname,
    message : string,
    span : XmlPos.span option
  }

  (* Default XQuery 3.1 configuration with Update 3.0 and Full Text 3.0 off.

     Example: `XdmSerialize.serializeString (XdmSerialize.withMethod XdmSerialize.Text XdmSerialize.default) (#value (evaluate XPath.defaultDynamic (compile defaultConfig "for $x in 1 to 3 return $x * $x"))) = "1 4 9"` *)
  val defaultConfig : config

  (* Built-in Full Text 3.0 linguistic provider with English Porter2 stemming
     and standard English stop words.

     Example: `#stem defaultLinguistic ("en", "running") = "run"` *)
  val defaultLinguistic : ft_linguistic

  (* `withUpdate b cfg` enables or disables XQuery Update Facility 3.0 on `cfg`.

     Example: `let val cfg = withUpdate true defaultConfig val q = compile cfg "<r><a/></r> transform with { insert node <b/> into . }" in XdmSerialize.serializeString (XdmSerialize.withOmitXmlDecl true XdmSerialize.default) (#value (evaluate XPath.defaultDynamic q)) = "<r><a/><b/></r>" end` *)
  val withUpdate : bool -> config -> config

  (* `withFullText b cfg` enables or disables XQuery Full Text 3.0 on `cfg`.

     Example: `let val cfg = withFullText true defaultConfig val q = compile cfg "'running quickly' contains text 'run' using stemming" in XPathEval.ebv (#value (evaluate XPath.defaultDynamic q)) end` *)
  val withFullText : bool -> config -> config

  (* `withLinguistic ling cfg` installs Full Text 3.0 linguistic callbacks `ling` on `cfg`. *)
  val withLinguistic : ft_linguistic -> config -> config

  (* `withSchema schema cfg` attaches XSD 1.1 `schema` for `validate` and updates. *)
  val withSchema : Xsd.schema -> config -> config

  (* `withModuleResolver f cfg` installs library-module source loader `f` on `cfg`. *)
  val withModuleResolver : (string * Uri.t list -> string option) -> config -> config

  (* `withNamespace (prefix, uri) cfg` pre-binds static namespace `prefix` to `uri` on `cfg`. *)
  val withNamespace : string * string -> config -> config

  (* `withBaseUri u cfg` sets the default static base URI of `cfg` to `u`. *)
  val withBaseUri : Uri.t -> config -> config

  (* `withDefaultCollation uri cfg` sets the default collation URI of `cfg` to `uri`. *)
  val withDefaultCollation : string -> config -> config

  (* `compile cfg src` parses and compiles surface XQuery 3.1 source `src` under `cfg`.

     Raises: `XQueryError` on syntax, namespace, module or static update errors. *)
  val compile : config -> string -> compiled_query

  (* `compileXQueryX cfg doc` compiles XQueryX 3.1 XML document `doc` under `cfg`.

     Raises: `XQueryError` if `doc` is not valid XQueryX 3.1 or fails static checks.

     Example: `let val q1 = compile defaultConfig "let $x := 6 return $x * 7" val q2 = compileXQueryX defaultConfig (toXQueryX q1) in XPathEval.deepEqual String.compare (#value (evaluate XPath.defaultDynamic q1), #value (evaluate XPath.defaultDynamic q2)) end` *)
  val compileXQueryX : config -> Xml.document -> compiled_query

  (* `toXQueryX q` converts compiled query `q` directly into W3C XQueryX 3.1 XML. *)
  val toXQueryX : compiled_query -> Xml.document

  (* `toXQuerySurface q` pretty-prints compiled query `q` as XQuery 3.1 surface syntax.

     Example: `let val q1 = compile defaultConfig "1 + 2 * 3" val q2 = compile defaultConfig (toXQuerySurface q1) in XPathEval.deepEqual String.compare (#value (evaluate XPath.defaultDynamic q1), #value (evaluate XPath.defaultDynamic q2)) end` *)
  val toXQuerySurface : compiled_query -> string

  (* `serializationParams q` returns the `XdmSerialize.params` declared via `output:*` options in `q`. *)
  val serializationParams : compiled_query -> XdmSerialize.params

  (* `evaluate dc q` evaluates compiled query `q` under dynamic context `dc`.

     Raises: `XQueryError` on dynamic, type, F&O, update or Full Text errors. *)
  val evaluate : XPath.dynamic_context -> compiled_query -> eval_result

  (* `applyUpdates schemaOpt p root` applies PUL `p` functionally to `root`,
     returning a brand-new immutable `Xdm.node` tree without mutating `root`.

     Optionally revalidates the rebuilt tree against `schemaOpt` when `SOME`.

     Raises: `XQueryError` on PUL conflict (`XUDY0015`..`XUDY0024`) or
     revalidation failure (`XQDY0027`). *)
  val applyUpdates : Xsd.schema option -> pul -> Xdm.node -> Xdm.node
end
