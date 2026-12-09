(* Public sealed XSLT 3.0 API (docs/plans/lib/xml-part2.md, M10). *)

(* Implements: XSLT *)
structure Xslt :> XSLT =
struct
  type compile_config = XsltAst.compile_config
  type run_config = XsltAst.run_config
  type compiled_package = XsltAst.compiled_package
  type compiled_stylesheet = XsltAst.compiled_stylesheet
  type compiled_pattern = XsltAst.pattern
  type output_result = XsltAst.output_result

  exception XsltError = XsltAst.XsltError

  val defaultCompile = XsltAst.defaultCompile

  fun withPackage (pkg : compiled_package) (cfg : compile_config) : compile_config = {
    packages = pkg :: #packages cfg,
    schemas = #schemas cfg,
    importResolver = #importResolver cfg,
    allowEvaluate = #allowEvaluate cfg,
    staticParams = #staticParams cfg
  }

  fun withSchema (s : Xsd.schema) (cfg : compile_config) : compile_config = {
    packages = #packages cfg,
    schemas = s :: #schemas cfg,
    importResolver = #importResolver cfg,
    allowEvaluate = #allowEvaluate cfg,
    staticParams = #staticParams cfg
  }

  fun withImportResolver (r : Uri.t -> Xml.document option) (cfg : compile_config) : compile_config = {
    packages = #packages cfg,
    schemas = #schemas cfg,
    importResolver = SOME r,
    allowEvaluate = #allowEvaluate cfg,
    staticParams = #staticParams cfg
  }

  fun withAllowEvaluate (b : bool) (cfg : compile_config) : compile_config = {
    packages = #packages cfg,
    schemas = #schemas cfg,
    importResolver = #importResolver cfg,
    allowEvaluate = b,
    staticParams = #staticParams cfg
  }

  fun withStaticParam (kv as (q, _)) (cfg : compile_config) : compile_config = {
    packages = #packages cfg,
    schemas = #schemas cfg,
    importResolver = #importResolver cfg,
    allowEvaluate = #allowEvaluate cfg,
    staticParams = kv :: List.filter (fn (q', _) => not (XmlName.equalExpanded (q', q))) (#staticParams cfg)
  }

  fun compilePackage (cfg : compile_config) (doc : Xml.document) : compiled_package =
    XsltCompile.compilePackage (cfg, doc)

  fun compileStylesheet (cfg : compile_config) (doc : Xml.document) : compiled_stylesheet =
    XsltCompile.compileStylesheet (cfg, doc)

  val defaultRun = XsltAst.defaultRun

  fun withParam (kv as (q, _)) (cfg : run_config) : run_config = {
    params = kv :: List.filter (fn (q', _) => not (XmlName.equalExpanded (q', q))) (#params cfg),
    initialMode = #initialMode cfg,
    initialTemplate = #initialTemplate cfg,
    resolver = #resolver cfg,
    limits = #limits cfg
  }

  fun withInitialMode (m : XmlName.qname) (cfg : run_config) : run_config = {
    params = #params cfg,
    initialMode = SOME m,
    initialTemplate = #initialTemplate cfg,
    resolver = #resolver cfg,
    limits = #limits cfg
  }

  fun withInitialTemplate (t : XmlName.qname) (cfg : run_config) : run_config = {
    params = #params cfg,
    initialMode = #initialMode cfg,
    initialTemplate = SOME t,
    resolver = #resolver cfg,
    limits = #limits cfg
  }

  fun withResolver (r : XPath.resource_resolver) (cfg : run_config) : run_config = {
    params = #params cfg,
    initialMode = #initialMode cfg,
    initialTemplate = #initialTemplate cfg,
    resolver = SOME r,
    limits = #limits cfg
  }

  fun withLimits (l : XPath.limits) (cfg : run_config) : run_config = {
    params = #params cfg,
    initialMode = #initialMode cfg,
    initialTemplate = #initialTemplate cfg,
    resolver = #resolver cfg,
    limits = SOME l
  }

  fun transform (cfg : run_config) (ss : compiled_stylesheet) (docOpt : Xdm.node option) : output_result =
    XsltEval.transform (cfg, ss, docOpt)

  fun transformStream (cfg : run_config) (ss : compiled_stylesheet) (reader : XmlStream.reader, writer : XmlStream.writer) : unit =
    XsltStream.transformStream (cfg, ss, reader, writer)

  val compilePattern = XsltPattern.compileStandalone
  val matchPattern = XsltPattern.matches
  val selectMatchingNodes = XsltPattern.selectMatchingNodes
end
