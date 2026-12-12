(* Public sealed XProc 3.0 API (docs/plans/lib/xml-part2.md, M12). *)

(* Implements: XPROC *)
structure XProc :> XPROC =
struct
  datatype payload = datatype XProcAst.payload
  type port_doc = XProcAst.port_doc
  type step_handler = XProcAst.step_handler
  type config = XProcAst.config
  type compiled_pipeline = XProcAst.compiled_pipeline

  exception XProcError = XProcAst.XProcError

  val defaultConfig = XProcAst.defaultConfig

  fun withResolver (r : XPath.resource_resolver) (cfg : config) : config = {
    resolver = SOME r,
    importResolver = #importResolver cfg,
    outputSink = #outputSink cfg,
    customSteps = #customSteps cfg,
    xslFormatter = #xslFormatter cfg
  }

  fun withImportResolver (r : Uri.t -> Xml.document option) (cfg : config) : config = {
    resolver = #resolver cfg,
    importResolver = SOME r,
    outputSink = #outputSink cfg,
    customSteps = #customSteps cfg,
    xslFormatter = #xslFormatter cfg
  }

  fun withOutputSink (s : Uri.t * port_doc -> unit) (cfg : config) : config = {
    resolver = #resolver cfg,
    importResolver = #importResolver cfg,
    outputSink = SOME s,
    customSteps = #customSteps cfg,
    xslFormatter = #xslFormatter cfg
  }

  fun withCustomStep (kv as (q, _)) (cfg : config) : config = {
    resolver = #resolver cfg,
    importResolver = #importResolver cfg,
    outputSink = #outputSink cfg,
    customSteps = kv :: List.filter (fn (q', _) => not (XmlName.equalExpanded (q', q))) (#customSteps cfg),
    xslFormatter = #xslFormatter cfg
  }

  fun withXslFormatter (f : port_doc * (XmlName.qname * Xdm.seq) list -> port_doc) (cfg : config) : config = {
    resolver = #resolver cfg,
    importResolver = #importResolver cfg,
    outputSink = #outputSink cfg,
    customSteps = #customSteps cfg,
    xslFormatter = SOME f
  }

  val xmlDoc = XProcUtil.xmlDoc
  val jsonDoc = XProcUtil.jsonDoc
  val textDoc = XProcUtil.textDoc
  val binaryDoc = XProcUtil.binaryDoc

  fun compile (cfg : config) (doc : Xml.document) : compiled_pipeline =
    XProcCompile.compile (cfg, doc)

  fun run (pipe : compiled_pipeline) (req : {
    inputs : (string * port_doc list) list,
    options : (XmlName.qname * Xdm.seq) list
  }) : (string * port_doc list) list =
    XProcEval.run (pipe, req)
end
