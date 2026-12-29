(* Internal AST, namespaces, error helpers, configuration, and built-in
   step signature catalog for XProc 3.0 (docs/plans/lib/xml-part2.md, M12). *)

structure XProcAst =
struct
  val pNs = "http://www.w3.org/ns/xproc"
  val errNs = "http://www.w3.org/ns/xproc-error"
  val cNs = "http://www.w3.org/ns/xproc-step"
  val xvrlNs = "http://www.xproc.org/ns/xvrl"
  val xqtErrNs = "http://www.w3.org/2005/xqt-errors"
  val fnNs = "http://www.w3.org/2005/xpath-functions"
  val xqxNs = "http://www.w3.org/2005/XQueryX"

  datatype payload =
      XmlPayload of Xdm.node
    | JsonPayload of Xdm.item
    | TextPayload of string
    | BinaryPayload of Word8Vector.vector

  type port_doc = {
    contentType : string,
    properties : Xdm.xdm_map,
    payload : payload
  }

  type step_handler = {
    inputs : (string * port_doc list) list,
    options : (XmlName.qname * Xdm.seq) list
  } -> (string * port_doc list) list

  exception XProcError of {
    code : XmlName.qname,
    message : string,
    span : XmlPos.span option
  }

  fun pQName (loc : string) : XmlName.qname =
    {uri = SOME pNs, localName = loc, prefix = SOME "p"}

  fun cQName (loc : string) : XmlName.qname =
    {uri = SOME cNs, localName = loc, prefix = SOME "c"}

  fun errQName (loc : string) : XmlName.qname =
    {uri = SOME errNs, localName = loc, prefix = SOME "err"}

  fun plainQName (loc : string) : XmlName.qname =
    {uri = NONE, localName = loc, prefix = NONE}

  fun fail (code : string, message : string) : 'a =
    raise XProcError {code = errQName code, message = message, span = NONE}

  fun failQ (code : XmlName.qname, message : string) : 'a =
    raise XProcError {code = code, message = message, span = NONE}

  type config = {
    resolver : XPath.resource_resolver option,
    importResolver : (Uri.t -> Xml.document option) option,
    outputSink : (Uri.t * port_doc -> unit) option,
    customSteps : (XmlName.qname * step_handler) list,
    xslFormatter : (port_doc * (XmlName.qname * Xdm.seq) list -> port_doc) option
  }

  val defaultConfig : config = {
    resolver = NONE,
    importResolver = NONE,
    outputSink = NONE,
    customSteps = [],
    xslFormatter = NONE
  }

  datatype binding =
      PipeBinding of {step : string option, port : string option}
    | InlineBinding of {
        contentType : string option,
        expandText : bool,
        encoding : string option,
        excludeInlinePrefixes : string option,
        nodes : Xml.node list,
        nsCtx : (string * string) list,
        baseUri : string option
      }
    | DocumentBinding of {
        href : string,
        contentType : string option,
        expandText : bool,
        nsCtx : (string * string) list,
        baseUri : string option
      }
    | EmptyBinding

  type with_input = {
    port : string option,
    select : string option,
    bindings : binding list,
    nsCtx : (string * string) list,
    baseUri : string option
  }

  type with_option = {
    name : XmlName.qname,
    select : string option,
    avt : string option,
    expandText : bool,
    withInput : with_input option,
    nsCtx : (string * string) list
  }

  type input_decl = {
    port : string,
    primary : bool,
    sequence : bool,
    contentTypes : string list,
    defaultBindings : binding list,
    hasDefault : bool,
    select : string option,
    nsCtx : (string * string) list
  }

  type output_decl = {
    port : string,
    primary : bool,
    sequence : bool,
    contentTypes : string list,
    bindings : binding list,
    nsCtx : (string * string) list
  }

  type option_decl = {
    name : XmlName.qname,
    required : bool,
    select : string option,
    asType : string option,
    static : bool,
    nsCtx : (string * string) list
  }

  type var_node = {
    id : string,
    name : XmlName.qname,
    select : string,
    asType : string option,
    withInput : with_input option,
    nsCtx : (string * string) list
  }

  datatype step_kind =
      AtomicStep of {
        stepType : XmlName.qname,
        withInputs : with_input list,
        withOptions : with_option list,
        nsCtx : (string * string) list,
        baseUri : string option,
        expandText : bool
      }
    | ForEachStep of {
        withInput : with_input option,
        outputs : output_decl list,
        subpipeline : subpipeline,
        nsCtx : (string * string) list
      }
    | ViewportStep of {
        match : string,
        withInput : with_input option,
        outputs : output_decl list,
        subpipeline : subpipeline,
        nsCtx : (string * string) list
      }
    | ChooseStep of {
        withInput : with_input option,
        branches : when_branch list,
        otherwise : otherwise_branch option,
        outputs : output_decl list,
        nsCtx : (string * string) list
      }
    | IfStep of {
        test : string,
        withInput : with_input option,
        outputs : output_decl list,
        subpipeline : subpipeline,
        nsCtx : (string * string) list
      }
    | GroupStep of {
        outputs : output_decl list,
        subpipeline : subpipeline,
        nsCtx : (string * string) list
      }
    | TryStep of {
        outputs : output_decl list,
        body : subpipeline,
        catches : catch_branch list,
        finally : finally_branch option,
        nsCtx : (string * string) list
      }

  and sub_item =
      SubVar of var_node
    | SubStep of {
        name : string,
        depends : string list,
        kind : step_kind,
        primaryOutput : string option,
        outputNames : string list
      }

  withtype when_branch = {
    name : string,
    test : string,
    withInput : with_input option,
    outputs : output_decl list,
    subpipeline : {items : sub_item list, defaultOutput : (string * string) option},
    nsCtx : (string * string) list
  }

  and otherwise_branch = {
    name : string,
    outputs : output_decl list,
    subpipeline : {items : sub_item list, defaultOutput : (string * string) option},
    nsCtx : (string * string) list
  }

  and catch_branch = {
    name : string,
    codes : XmlName.qname list option,
    outputs : output_decl list,
    subpipeline : {items : sub_item list, defaultOutput : (string * string) option},
    nsCtx : (string * string) list
  }

  and finally_branch = {
    name : string,
    outputs : output_decl list,
    subpipeline : {items : sub_item list, defaultOutput : (string * string) option},
    nsCtx : (string * string) list
  }

  and subpipeline = {
    items : sub_item list,
    defaultOutput : (string * string) option
  }

  type step_decl = {
    name : string,
    stepType : XmlName.qname option,
    inputs : input_decl list,
    outputs : output_decl list,
    options : option_decl list,
    subpipeline : subpipeline option,
    nsCtx : (string * string) list,
    baseUri : string option
  }

  type compiled_pipeline = {
    config : config,
    main : step_decl,
    declaredSteps : (XmlName.qname * step_decl) list
  }

  (* ---- Built-in XProc 3.0 standard step signatures ---- *)

  type port_sig = {
    port : string,
    primary : bool,
    sequence : bool,
    defaultEmpty : bool
  }

  type step_sig = {
    stepType : XmlName.qname,
    inputs : port_sig list,
    outputs : port_sig list,
    requiredOptions : string list
  }

  fun mkIn (p, pri, seq, defE) : port_sig =
    {port = p, primary = pri, sequence = seq, defaultEmpty = defE}

  fun mkOut (p, pri, seq) : port_sig =
    {port = p, primary = pri, sequence = seq, defaultEmpty = false}

  fun mkStep (loc, ins, outs, reqs) : step_sig =
    {stepType = pQName loc, inputs = ins, outputs = outs, requiredOptions = reqs}

  val stdSrc1 = mkIn ("source", true, false, false)
  val stdSrcSeq = mkIn ("source", true, true, false)
  val stdSrcOpt = mkIn ("source", true, true, true)
  val stdRes1 = mkOut ("result", true, false)
  val stdResSeq = mkOut ("result", true, true)

  val builtinSignatures : step_sig list = [
    (* Core XML / sequence steps *)
    mkStep ("identity", [stdSrcSeq], [stdResSeq], []),
    mkStep ("sink", [stdSrcSeq], [], []),
    mkStep ("count", [stdSrcSeq], [stdRes1], []),
    mkStep ("split-sequence", [stdSrcSeq], [mkOut ("matched", true, true), mkOut ("not-matched", false, true)], ["test"]),
    mkStep ("pack", [stdSrcSeq, mkIn ("alternate", false, true, false)], [stdResSeq], ["wrapper"]),
    mkStep ("wrap", [stdSrc1], [stdRes1], ["wrapper", "match"]),
    mkStep ("wrap-sequence", [stdSrcSeq], [stdResSeq], ["wrapper"]),
    mkStep ("unwrap", [stdSrc1], [stdRes1], []),
    mkStep ("add-attribute", [stdSrc1], [stdRes1], ["attribute-name", "attribute-value"]),
    mkStep ("add-xml-base", [stdSrc1], [stdRes1], []),
    mkStep ("make-absolute-uris", [stdSrc1], [stdRes1], ["match"]),
    mkStep ("delete", [stdSrc1], [stdRes1], ["match"]),
    mkStep ("insert", [stdSrc1, mkIn ("insertion", false, true, false)], [stdRes1], []),
    mkStep ("rename", [stdSrc1], [stdRes1], ["new-name"]),
    mkStep ("replace", [stdSrc1, mkIn ("replacement", false, false, false)], [stdRes1], ["match"]),
    mkStep ("set-attributes", [stdSrc1], [stdRes1], ["attributes"]),
    mkStep ("string-replace", [stdSrc1], [stdRes1], ["match", "replace"]),
    mkStep ("filter", [stdSrc1], [stdResSeq], ["select"]),
    mkStep ("label-elements", [stdSrc1], [stdRes1], []),
    mkStep ("namespace-delete", [stdSrc1], [stdRes1], ["prefixes"]),
    mkStep ("namespace-rename", [stdSrc1], [stdRes1], []),
    mkStep ("compare", [stdSrc1, mkIn ("alternate", false, false, false)], [stdRes1], []),
    mkStep ("error", [stdSrcOpt], [stdResSeq], ["code"]),
    mkStep ("set-properties", [stdSrc1], [stdRes1], ["properties"]),

    (* Cross-library integration steps *)
    mkStep ("xinclude", [stdSrc1], [stdRes1], []),
    mkStep ("xslt", [stdSrcOpt, mkIn ("stylesheet", false, false, false)],
                    [stdResSeq, mkOut ("secondary", false, true)], []),
    mkStep ("xquery", [stdSrcOpt, mkIn ("query", false, false, false)], [stdResSeq], []),
    mkStep ("validate-with-xml-schema", [stdSrc1, mkIn ("schema", false, true, false)],
                                        [stdRes1, mkOut ("report", false, true)], []),
    mkStep ("validate-with-dtd", [stdSrc1], [stdRes1, mkOut ("report", false, true)], []),
    mkStep ("validate-with-relax-ng", [stdSrc1, mkIn ("schema", false, false, false)],
                                      [stdRes1, mkOut ("report", false, true)], []),
    mkStep ("json-join", [stdSrcSeq], [stdRes1], []),
    mkStep ("json-merge", [stdSrcSeq], [stdRes1], []),
    mkStep ("cast-content-type", [stdSrc1], [stdRes1], ["content-type"]),

    (* Text steps *)
    mkStep ("text-count", [stdSrc1], [stdRes1], []),
    mkStep ("text-head", [stdSrc1], [stdRes1], ["count"]),
    mkStep ("text-tail", [stdSrc1], [stdRes1], ["count"]),
    mkStep ("text-join", [stdSrcSeq], [stdRes1], []),
    mkStep ("text-replace", [stdSrc1], [stdRes1], ["pattern", "replacement"]),
    mkStep ("text-sort", [stdSrc1], [stdRes1], []),

    (* Crypto / encoding steps *)
    mkStep ("hash", [stdSrc1], [stdRes1], ["value", "algorithm"]),
    mkStep ("encode", [stdSrc1], [stdRes1], []),
    mkStep ("decode", [stdSrc1], [stdRes1], []),

    (* Pluggable XSL-FO hook (D7) *)
    mkStep ("xsl-formatter", [stdSrc1], [stdRes1], []),

    (* Sandboxed I/O steps (D14) *)
    mkStep ("load", [], [stdRes1], ["href"]),
    mkStep ("store", [stdSrc1], [stdRes1, mkOut ("result-uri", false, false)], ["href"]),
    mkStep ("http-request", [stdSrcOpt], [stdResSeq, mkOut ("report", false, false)], ["href"]),
    mkStep ("os-exec", [stdSrcOpt],
                       [stdResSeq, mkOut ("error", false, true), mkOut ("exit-status", false, false)], ["command"])
  ]

  fun lookupBuiltinSig (q : XmlName.qname) : step_sig option =
    List.find (fn s => XmlName.equalExpanded (#stepType s, q)) builtinSignatures

  fun primaryInputOfSig (s : step_sig) : string option =
    case List.find (fn p => #primary p) (#inputs s) of
      SOME p => SOME (#port p)
    | NONE => NONE

  fun primaryOutputOfSig (s : step_sig) : string option =
    case List.find (fn p => #primary p) (#outputs s) of
      SOME p => SOME (#port p)
    | NONE => NONE

  fun primaryInputOfDecl (d : step_decl) : string option =
    case List.find (fn p => #primary p) (#inputs d) of
      SOME p => SOME (#port p)
    | NONE => NONE

  fun primaryOutputOfDecl (d : step_decl) : string option =
    case List.find (fn p => #primary p) (#outputs d) of
      SOME p => SOME (#port p)
    | NONE => NONE

  fun stepDeclToSig (d : step_decl) : step_sig =
    {
      stepType = Option.getOpt (#stepType d, plainQName (#name d)),
      inputs = List.map (fn i =>
        {port = #port i, primary = #primary i, sequence = #sequence i,
         defaultEmpty = #hasDefault i andalso null (#defaultBindings i)}) (#inputs d),
      outputs = List.map (fn od =>
        {port = #port od, primary = #primary od, sequence = #sequence od, defaultEmpty = false}) (#outputs d),
      requiredOptions = List.mapPartial (fn opt =>
        if #required opt then SOME (#localName (#name opt)) else NONE) (#options d)
    }

  val defaultCustomSig : step_sig = {
    stepType = plainQName "custom",
    inputs = [stdSrcOpt],
    outputs = [stdResSeq],
    requiredOptions = []
  }
end
