(* Core AST, declarations, compiled stylesheet/package representations,
   schema-validation specs, configurations and error helpers for XSLT 3.0
   (docs/plans/lib/xml-part2.md, M10/M11). *)

structure XsltAst =
struct
  val xslNs = "http://www.w3.org/1999/XSL/Transform"
  val fnNs = "http://www.w3.org/2005/xpath-functions"
  val xsNs = "http://www.w3.org/2001/XMLSchema"
  val errNs = "http://www.w3.org/2005/xqt-errors"
  val xmlNs = XmlName.xmlNamespace
  val xmlnsNs = XmlName.xmlnsNamespace
  val outputNs = "http://www.w3.org/2010/xslt-xquery-serialization"
  val mapNs = "http://www.w3.org/2005/xpath-functions/map"
  val arrayNs = "http://www.w3.org/2005/xpath-functions/array"
  val mathNs = "http://www.w3.org/2005/xpath-functions/math"

  val modeSentinelNs = "urn:rune:xslt:mode"

  val modeUnnamed : XmlName.qname =
    {uri = SOME modeSentinelNs, localName = "#unnamed", prefix = NONE}
  val modeAll : XmlName.qname =
    {uri = SOME modeSentinelNs, localName = "#all", prefix = NONE}
  val modeDefault : XmlName.qname =
    {uri = SOME modeSentinelNs, localName = "#default", prefix = NONE}
  val modeCurrent : XmlName.qname =
    {uri = SOME modeSentinelNs, localName = "#current", prefix = NONE}

  val qOriginal : XmlName.qname =
    {uri = SOME xslNs, localName = "original", prefix = SOME "xsl"}

  val qInitialTemplate : XmlName.qname =
    {uri = SOME xslNs, localName = "initial-template", prefix = SOME "xsl"}

  exception XsltError of {
    code : XmlName.qname,
    message : string,
    span : XmlPos.span option
  }

  fun fail (codeLocal : string, msg : string, spanOpt : XmlPos.span option) : 'a =
    raise XsltError {
      code = XPath.errorQName codeLocal,
      message = msg,
      span = spanOpt
    }

  fun failQ (code : XmlName.qname, msg : string, spanOpt : XmlPos.span option) : 'a =
    raise XsltError {
      code = code,
      message = msg,
      span = spanOpt
    }

  (* Compiled XPath 3.1 expression paired with its trimmed source string for
     section 19 static streamability analysis and streaming aggregates. *)
  type xp_expr = {
    src : string,
    expr : XPath.compiled_expr
  }

  datatype visibility =
      VisPublic
    | VisPrivate
    | VisFinal
    | VisAbstract
    | VisHidden

  datatype validation_mode =
      ValStrict
    | ValLax
    | ValPreserve
    | ValStrip

  type val_spec = {
    validation : validation_mode option,
    typeName : XmlName.qname option
  }

  val noValSpec : val_spec = {validation = NONE, typeName = NONE}

  datatype on_no_match =
      TextOnlyCopy
    | ShallowCopy
    | DeepCopy
    | ShallowSkip
    | DeepSkip
    | FailOnNoMatch

  datatype on_multiple_match =
      UseLast
    | FailOnMultipleMatch

  datatype avt_part =
      AvtLit of string
    | AvtExpr of xp_expr

  type avt = avt_part list

  datatype name_test =
      NtWild
    | NtPrefixWild of string
    | NtLocalWild of string
    | NtQName of XmlName.qname

  datatype pat_axis =
      PatChild
    | PatAttribute
    | PatNamespace
    | PatSelf
    | PatDescendantOrSelf

  datatype pat_node_test =
      PatNameTest of name_test
    | PatKindTest of XPathEval.kind_test

  datatype pat_step =
      PatStep of {
        axis : pat_axis,
        test : pat_node_test,
        preds : xp_expr list
      }

  datatype pat_root =
      PatRelative
    | PatRootDoc
    | PatRootDesc
    | PatFuncId of xp_expr
    | PatFuncKey of xp_expr * xp_expr
    | PatVarRoot of XmlName.qname
    | PatSubRoot of pattern

  and pattern =
      PatPath of {
        root : pat_root,
        steps : (bool * pat_step) list
      }
    | PatPredicate of {
        preds : xp_expr list
      }
    | PatGroup of {
        inner : pattern,
        preds : xp_expr list
      }
    | PatUnion of pattern list
    | PatIntersect of pattern * pattern
    | PatExcept of pattern * pattern

  datatype group_kind =
      GroupBy of {
        expr : xp_expr,
        composite : bool,
        collation : avt option
      }
    | GroupAdjacent of {
        expr : xp_expr,
        composite : bool,
        collation : avt option
      }
    | GroupStartingWith of pattern
    | GroupEndingWith of pattern

  datatype merge_key_spec = MergeKey of {
    select : xp_expr,
    order : avt option,
    dataType : avt option,
    collation : avt option,
    lang : avt option
  }

  datatype merge_source_spec = MergeSource of {
    name : string option,
    forEachItem : xp_expr option,
    forEachSource : xp_expr option,
    select : xp_expr,
    sortBeforeMerge : bool,
    streamable : bool,
    keys : merge_key_spec list
  }

  datatype instr =
      ILiteralElem of {
        name : XmlName.qname,
        namespaces : (string option * string) list,
        attrs : (XmlName.qname * avt) list,
        useAttrSets : XmlName.qname list,
        valSpec : val_spec,
        body : instr list
      }
    | IText of {
        text : string,
        disableOutputEscaping : bool
      }
    | ITvt of avt
    | IValueOf of {
        select : xp_expr option,
        body : instr list,
        separator : avt option,
        disableOutputEscaping : bool
      }
    | ISequence of {
        select : xp_expr option,
        body : instr list
      }
    | IApplyTemplates of {
        select : xp_expr option,
        mode : XmlName.qname option,
        sorts : sort_key list,
        params : with_param list
      }
    | ICallTemplate of {
        name : XmlName.qname,
        params : with_param list
      }
    | INextMatch of {
        params : with_param list
      }
    | IApplyImports of {
        params : with_param list
      }
    | IForEach of {
        select : xp_expr,
        sorts : sort_key list,
        body : instr list
      }
    | IForEachGroup of {
        select : xp_expr,
        kind : group_kind,
        sorts : sort_key list,
        body : instr list
      }
    | IIterate of {
        select : xp_expr,
        params : param_decl list,
        body : instr list,
        onCompletion : (xp_expr option * instr list) option
      }
    | INextIteration of {
        params : with_param list
      }
    | IBreak of {
        select : xp_expr option,
        body : instr list
      }
    | IMerge of {
        sources : merge_source_spec list,
        action : instr list
      }
    | IIf of {
        test : xp_expr,
        body : instr list
      }
    | IChoose of {
        whens : (xp_expr * instr list) list,
        otherwise : instr list option
      }
    | IWherePopulated of instr list
    | IOnEmpty of {
        select : xp_expr option,
        body : instr list
      }
    | IOnNonEmpty of {
        select : xp_expr option,
        body : instr list
      }
    | ITry of {
        select : xp_expr option,
        body : instr list,
        catches : catch_clause list,
        rollbackOutput : bool
      }
    | IVar of {
        name : XmlName.qname,
        select : xp_expr option,
        body : instr list,
        asType : XPathEval.sequence_type option,
        valSpec : val_spec
      }
    | IElement of {
        name : avt,
        namespace : avt option,
        useAttrSets : XmlName.qname list,
        valSpec : val_spec,
        body : instr list,
        nsContext : (string * string) list,
        defaultNs : string option
      }
    | IAttribute of {
        name : avt,
        namespace : avt option,
        select : xp_expr option,
        body : instr list,
        separator : avt option,
        valSpec : val_spec,
        nsContext : (string * string) list
      }
    | INamespace of {
        name : avt,
        select : xp_expr option,
        body : instr list
      }
    | IComment of {
        select : xp_expr option,
        body : instr list
      }
    | IPI of {
        name : avt,
        select : xp_expr option,
        body : instr list
      }
    | IDocument of {
        valSpec : val_spec,
        body : instr list
      }
    | ICopy of {
        select : xp_expr option,
        copyNamespaces : bool,
        useAttrSets : XmlName.qname list,
        valSpec : val_spec,
        body : instr list
      }
    | ICopyOf of {
        select : xp_expr,
        copyNamespaces : bool,
        valSpec : val_spec
      }
    | IMap of instr list
    | IMapEntry of {
        key : xp_expr,
        select : xp_expr option,
        body : instr list
      }
    | INumber of {
        value : xp_expr option,
        select : xp_expr option,
        level : string,
        count : pattern option,
        from : pattern option,
        format : avt option,
        lang : avt option,
        letterValue : avt option,
        ordinal : avt option,
        groupingSep : avt option,
        groupingSize : avt option
      }
    | IAnalyzeString of {
        select : xp_expr,
        regex : avt,
        flags : avt option,
        matching : instr list option,
        nonMatching : instr list option
      }
    | IEvaluate of {
        xpath : xp_expr,
        contextItem : xp_expr option,
        baseUri : xp_expr option,
        namespaceContext : xp_expr option,
        withParams : xp_expr option,
        params : with_param list,
        asType : XPathEval.sequence_type option,
        fallbackNs : (string * string) list,
        defaultElemNs : string option
      }
    | IResultDocument of {
        href : avt option,
        format : avt option,
        outputAttrs : (string * avt) list,
        valSpec : val_spec,
        body : instr list,
        nsContext : (string * string) list
      }
    | IMessage of {
        select : xp_expr option,
        body : instr list,
        terminate : avt option,
        errorCode : avt option
      }
    | IPerformSort of {
        select : xp_expr option,
        sorts : sort_key list,
        body : instr list
      }
    | IAssert of {
        test : xp_expr,
        select : xp_expr option,
        body : instr list,
        errorCode : avt option
      }
    | IFork of instr list list
    | ISourceDocument of {
        href : avt,
        streamable : bool,
        useAccumulators : string option,
        valSpec : val_spec,
        body : instr list
      }
    | ISpanned of instr * XmlPos.span option

  withtype sort_key = {
    select : xp_expr option,
    body : instr list,
    order : avt option,
    dataType : avt option,
    caseOrder : avt option,
    collation : avt option,
    lang : avt option,
    stable : avt option
  }

  and with_param = {
    name : XmlName.qname,
    select : xp_expr option,
    body : instr list,
    asType : XPathEval.sequence_type option,
    tunnel : bool
  }

  and param_decl = {
    name : XmlName.qname,
    select : xp_expr option,
    body : instr list,
    asType : XPathEval.sequence_type option,
    required : bool,
    tunnel : bool,
    static : bool,
    visibility : visibility
  }

  and catch_clause = {
    errors : name_test list,
    select : xp_expr option,
    body : instr list
  }

  (* ---- Compiled top-level declarations ---- *)

  datatype template_decl = TemplateDecl of {
    name : XmlName.qname option,
    matchPat : pattern option,
    priority : real,
    modes : XmlName.qname list,
    params : param_decl list,
    asType : XPathEval.sequence_type option,
    body : instr list,
    visibility : visibility,
    importPrec : int,
    declOrder : int,
    ownerPkg : string,
    original : template_decl option
  }

  datatype function_decl = FunctionDecl of {
    name : XmlName.qname,
    arity : int,
    params : param_decl list,
    asType : XPathEval.sequence_type option,
    body : instr list,
    visibility : visibility,
    cache : bool,
    importPrec : int,
    declOrder : int,
    ownerPkg : string,
    original : function_decl option
  }

  datatype global_var_decl = GlobalVarDecl of {
    name : XmlName.qname,
    select : xp_expr option,
    body : instr list,
    asType : XPathEval.sequence_type option,
    valSpec : val_spec,
    isParam : bool,
    required : bool,
    static : bool,
    staticValue : Xdm.seq option,
    visibility : visibility,
    importPrec : int,
    declOrder : int,
    ownerPkg : string,
    original : global_var_decl option
  }

  type mode_decl = {
    name : XmlName.qname,
    onNoMatch : on_no_match,
    onMultipleMatch : on_multiple_match,
    warningOnNoMatch : bool,
    streamable : bool,
    visibility : visibility,
    importPrec : int,
    ownerPkg : string
  }

  type key_decl = {
    name : XmlName.qname,
    matchPat : pattern,
    useExpr : xp_expr option,
    body : instr list,
    composite : bool,
    collation : string option,
    importPrec : int,
    ownerPkg : string
  }

  datatype acc_phase = PhaseStart | PhaseEnd

  type acc_rule = {
    matchPat : pattern,
    phase : acc_phase,
    select : xp_expr option,
    body : instr list,
    declOrder : int
  }

  type accumulator_decl = {
    name : XmlName.qname,
    initialValue : xp_expr,
    asType : XPathEval.sequence_type option,
    streamable : bool,
    rules : acc_rule list,
    visibility : visibility,
    importPrec : int,
    ownerPkg : string
  }

  type output_decl = {
    name : XmlName.qname option,
    attrs : (string * string) list,
    nsContext : (string * string) list,
    importPrec : int,
    declOrder : int
  }

  type char_map_decl = {
    name : XmlName.qname,
    useMaps : XmlName.qname list,
    entries : (int * string) list,
    importPrec : int,
    declOrder : int
  }

  type strip_rule = {
    isStrip : bool,
    test : name_test,
    priority : real,
    importPrec : int,
    declOrder : int
  }

  datatype attr_set_decl = AttrSetDecl of {
    name : XmlName.qname,
    useSets : XmlName.qname list,
    body : instr list,
    visibility : visibility,
    importPrec : int,
    declOrder : int,
    ownerPkg : string,
    original : attr_set_decl option
  }

  type compiled_package = {
    pkgId : string,
    name : string,
    packageVersion : string,
    defaultMode : XmlName.qname,
    defaultValidation : validation_mode,
    schemas : Xsd.schema list,
    nsMap : (string * string) list,
    templates : template_decl list,
    namedTemplates : template_decl list,
    functions : function_decl list,
    globals : global_var_decl list,
    modes : mode_decl list,
    keys : key_decl list,
    accumulators : accumulator_decl list,
    outputs : output_decl list,
    charMaps : char_map_decl list,
    stripRules : strip_rule list,
    attrSets : attr_set_decl list,
    allowEvaluate : bool,
    baseUri : Uri.t option
  }

  type compiled_stylesheet = compiled_package

  type compile_config = {
    packages : compiled_package list,
    schemas : Xsd.schema list,
    importResolver : (Uri.t -> Xml.document option) option,
    allowEvaluate : bool,
    staticParams : (XmlName.qname * Xdm.seq) list
  }

  type run_config = {
    params : (XmlName.qname * Xdm.seq) list,
    initialMode : XmlName.qname option,
    initialTemplate : XmlName.qname option,
    resolver : XPath.resource_resolver option,
    limits : XPath.limits option
  }

  type output_result = {
    principal : Xdm.seq,
    principalFormat : XdmSerialize.params,
    secondary : (Uri.t * Xdm.seq * XdmSerialize.params) list
  }

  val defaultCompile : compile_config = {
    packages = [],
    schemas = [],
    importResolver = NONE,
    allowEvaluate = false,
    staticParams = []
  }

  val defaultRun : run_config = {
    params = [],
    initialMode = NONE,
    initialTemplate = NONE,
    resolver = NONE,
    limits = NONE
  }

  fun matchNameTest (nt : name_test, q : XmlName.qname) : bool =
    case nt of
      NtWild => true
    | NtPrefixWild u => #uri q = SOME u
    | NtLocalWild loc => #localName q = loc
    | NtQName target => XmlName.equalExpanded (target, q)

  fun trim (s : string) : string =
    Substring.string
      (Substring.dropl Char.isSpace
        (Substring.dropr Char.isSpace (Substring.full s)))

  fun splitWs (s : string) : string list =
    List.filter (fn x => x <> "") (String.tokens Char.isSpace s)

  fun parseBoolAttr (attrName : string, s : string, spanOpt : XmlPos.span option) : bool =
    case trim s of
      "yes" => true
    | "true" => true
    | "1" => true
    | "no" => false
    | "false" => false
    | "0" => false
    | other => fail ("XTSE0020", "Invalid boolean attribute " ^ attrName ^ "='" ^ other ^ "'", spanOpt)

  fun parseValidationAttr (s : string, spanOpt : XmlPos.span option) : validation_mode =
    case trim s of
      "strict" => ValStrict
    | "lax" => ValLax
    | "preserve" => ValPreserve
    | "strip" => ValStrip
    | other => fail ("XTSE0020", "Invalid validation='" ^ other ^ "'", spanOpt)
end
