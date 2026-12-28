(* XSLT 3.0 Stylesheet & Package Compiler: <xsl:stylesheet>, <xsl:transform>,
   simplified stylesheets, <xsl:package>, <xsl:use-package>, <xsl:accept>,
   <xsl:override>, <xsl:include>, <xsl:import>, static variables/params,
   use-when, and compile-time shadow attributes
   (docs/plans/lib/xml-part2.md, M10). *)

structure XsltCompile =
struct
  open XsltAst

  (* ---- Namespace & Attribute Helpers ---- *)

  fun isXslElem (el : Xml.element, locNm : string) : bool =
    #uri (#name el) = SOME xslNs andalso #localName (#name el) = locNm

  fun isAnyXslElem (el : Xml.element) : bool =
    #uri (#name el) = SOME xslNs

  fun getAttr (attrs : Xml.attribute list, name : string) : string option =
    case List.find (fn a => #uri (#name a) = NONE andalso #localName (#name a) = name) attrs of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun getNsAttr (attrs : Xml.attribute list, ns : string, name : string) : string option =
    case List.find (fn a => #uri (#name a) = SOME ns andalso #localName (#name a) = name) attrs of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun putNs (prefix : string, uri : string, nsMap : (string * string) list) : (string * string) list =
    (prefix, uri) :: List.filter (fn (p, _) => p <> prefix) nsMap

  fun updateNamespaces (decls : XmlStream.ns_decl list,
                        nsMap : (string * string) list,
                        defNs : string option) : (string * string) list * string option =
    List.foldl (fn ({prefix, uri}, (m, d)) =>
      case prefix of
        NONE => (m, if uri = "" then NONE else SOME uri)
      | SOME p =>
          if uri = "" then (List.filter (fn (k, _) => k <> p) m, d)
          else (putNs (p, uri, m), d)
    ) (nsMap, defNs) decls

  fun resolvePrefix (nsMap : (string * string) list, p : string) : string option =
    case List.find (fn (k, _) => k = p) nsMap of
      SOME (_, u) => SOME u
    | NONE =>
        if p = "xml" then SOME xmlNs
        else NONE

  (* Resolve EQName or lexical QName string.
     When useDefaultElemNs is true, unprefixed names get defaultElemNs;
     when false (variables, templates, keys, modes, attrs), unprefixed names get NONE. *)
  fun resolveQName (nsMap : (string * string) list,
                    defaultElemNs : string option,
                    useDefaultElemNs : bool,
                    raw : string,
                    spanOpt : XmlPos.span option) : XmlName.qname =
    let
      val s = trim raw
      val n = size s
    in
      if n = 0 then fail ("XTSE0020", "Empty QName", spanOpt)
      else if n >= 3 andalso String.sub (s, 0) = #"Q" andalso String.sub (s, 1) = #"{" then
        let
          fun findClose i =
            if i >= n then fail ("XTSE0020", "Unterminated EQName '" ^ s ^ "'", spanOpt)
            else if String.sub (s, i) = #"}" then i
            else findClose (i + 1)
          val cIdx = findClose 2
          val uri = trim (String.substring (s, 2, cIdx - 2))
          val loc = String.extract (s, cIdx + 1, NONE)
        in
          if not (XmlName.isNCName loc) then
            fail ("XTSE0020", "Invalid local name '" ^ loc ^ "' in EQName", spanOpt)
          else
            {uri = if uri = "" then NONE else SOME uri, localName = loc, prefix = NONE}
        end
      else
        case XmlName.splitQName s of
          NONE => fail ("XTSE0020", "Invalid QName '" ^ s ^ "'", spanOpt)
        | SOME (NONE, loc) =>
            {uri = if useDefaultElemNs then defaultElemNs else NONE, localName = loc, prefix = NONE}
        | SOME (SOME p, loc) =>
            (case resolvePrefix (nsMap, p) of
               SOME u => {uri = SOME u, localName = loc, prefix = SOME p}
             | NONE => fail ("XTSE0020", "Undeclared namespace prefix '" ^ p ^ "' in QName '" ^ s ^ "'", spanOpt))
    end

  fun parseNameTest (nsMap : (string * string) list,
                     defaultElemNs : string option,
                     useDefault : bool,
                     raw : string,
                     spanOpt : XmlPos.span option) : name_test =
    let val s = trim raw
    in
      if s = "*" then NtWild
      else if size s > 2 andalso String.substring (s, 0, 2) = "*:" then
        NtLocalWild (String.extract (s, 2, NONE))
      else if size s > 2 andalso String.substring (s, size s - 2, 2) = ":*" then
        let val p = String.substring (s, 0, size s - 2)
        in
          case resolvePrefix (nsMap, p) of
            SOME u => NtPrefixWild u
          | NONE => fail ("XTSE0020", "Undeclared prefix '" ^ p ^ "' in NameTest '" ^ s ^ "'", spanOpt)
        end
      else if size s > 3 andalso String.substring (s, 0, 2) = "Q{" andalso String.sub (s, size s - 1) = #"*" then
        let
          val inner = String.substring (s, 2, size s - 3)
          val u = if size inner > 0 andalso String.sub (inner, size inner - 1) = #"}"
                  then trim (String.substring (inner, 0, size inner - 1))
                  else fail ("XTSE0020", "Invalid EQName wildcard '" ^ s ^ "'", spanOpt)
        in NtPrefixWild u end
      else
        NtQName (resolveQName (nsMap, defaultElemNs, useDefault, s, spanOpt))
    end

  fun buildStaticContext (nsMap : (string * string) list,
                          xpathDefaultNs : string option,
                          defaultCollation : string,
                          baseUri : Uri.t option) : XPath.static_context =
    let
      val sc0 = XPath.defaultStatic
      val sc1 = List.foldl (fn ((p, u), sc) => XPath.withNamespace (p, u) sc) sc0 nsMap
      val sc2 = XPath.withDefaultElementNs xpathDefaultNs sc1
      val sc3 = XPath.withDefaultCollation defaultCollation sc2
      val sc4 =
        case baseUri of
          SOME u => XPath.withBaseUri u sc3
        | NONE => sc3
    in
      sc4
    end

  fun parseSeqType (nsMap : (string * string) list, raw : string, spanOpt : XmlPos.span option) : XPathEval.sequence_type =
    let
      fun resP p =
        case resolvePrefix (nsMap, p) of
          SOME u => SOME u
        | NONE =>
            if p = "xs" then SOME xsNs
            else if p = "fn" then SOME fnNs
            else if p = "map" then SOME mapNs
            else if p = "array" then SOME arrayNs
            else if p = "xsl" then SOME xslNs
            else NONE
    in
      XPathEval.parseSequenceType (resP, trim raw)
        handle XPath.XPathError {code, message, span} =>
          failQ (code, "Invalid sequence type '" ^ raw ^ "': " ^ message, case span of SOME s => SOME s | NONE => spanOpt)
    end

  fun compileXPath (sc : XPath.static_context, src : string, spanOpt : XmlPos.span option) : xp_expr =
    let
      val tr = trim src
      val compiled = XPath.compile sc tr
        handle XPath.XPathError {code, message, span} =>
          failQ (code, message, case span of SOME s => SOME s | NONE => spanOpt)
    in
      {src = tr, expr = compiled}
    end

  fun parseValSpec (nsMap : (string * string) list, attrs : Xml.attribute list, isLre : bool) : val_spec =
    let
      val vStr = if isLre then getNsAttr (attrs, xslNs, "validation") else getAttr (attrs, "validation")
      val tStr = if isLre then getNsAttr (attrs, xslNs, "type") else getAttr (attrs, "type")
      val () =
        case (vStr, tStr) of
          (SOME _, SOME _) => fail ("XTSE1505", "Cannot specify both 'validation' and 'type' on the same element", NONE)
        | _ => ()
      val vOpt = Option.map (fn s => parseValidationAttr (s, NONE)) vStr
      val tOpt = Option.map (fn s => resolveQName (nsMap, NONE, false, s, NONE)) tStr
    in
      {validation = vOpt, typeName = tOpt}
    end

  fun parseVisibility (raw : string, allowHidden : bool, spanOpt : XmlPos.span option) : visibility =
    case trim raw of
      "public" => VisPublic
    | "private" => VisPrivate
    | "final" => VisFinal
    | "abstract" => VisAbstract
    | "hidden" =>
        if allowHidden then VisHidden
        else fail ("XTSE0020", "visibility='hidden' is only allowed on xsl:accept", spanOpt)
    | other => fail ("XTSE0020", "Invalid visibility='" ^ other ^ "'", spanOpt)

  fun parseOnNoMatch (raw : string, spanOpt : XmlPos.span option) : on_no_match =
    case trim raw of
      "text-only-copy" => TextOnlyCopy
    | "shallow-copy" => ShallowCopy
    | "deep-copy" => DeepCopy
    | "shallow-skip" => ShallowSkip
    | "deep-skip" => DeepSkip
    | "fail" => FailOnNoMatch
    | other => fail ("XTSE0020", "Invalid on-no-match='" ^ other ^ "'", spanOpt)

  fun parseOnMultipleMatch (raw : string, spanOpt : XmlPos.span option) : on_multiple_match =
    case trim raw of
      "use-last" => UseLast
    | "fail" => FailOnMultipleMatch
    | other => fail ("XTSE0020", "Invalid on-multiple-match='" ^ other ^ "'", spanOpt)

  fun resolveModeName (nsMap : (string * string) list,
                       defaultMode : XmlName.qname,
                       raw : string,
                       spanOpt : XmlPos.span option) : XmlName.qname =
    let val s = trim raw
    in
      if s = "#unnamed" then modeUnnamed
      else if s = "#all" then modeAll
      else if s = "#default" then defaultMode
      else if s = "#current" then modeCurrent
      else resolveQName (nsMap, NONE, false, s, spanOpt)
    end

  (* ---- Compile-Time Environment & Static Evaluator ---- *)

  type compile_env = {
    nsMap : (string * string) list,
    defaultNs : string option,
    xpathDefaultNs : string option,
    expandText : bool,
    defaultMode : XmlName.qname,
    defaultCollation : string,
    excludeUris : string list,
    excludeAll : bool,
    nsAliases : (string option * (string option * string option)) list,
    preserveSpace : bool,
    baseUri : Uri.t option,
    staticVars : (XmlName.qname * Xdm.seq) list,
    inPackage : bool,
    pkgId : string,
    importPrec : int,
    allowEvaluate : bool
  }

  fun mkStringAtomic (s : string) : Xdm.seq =
    Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.String, XdmAtomic.AString s)))

  fun mkBoolAtomic (b : bool) : Xdm.seq =
    Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Boolean, XdmAtomic.ABool b)))

  val knownXslInstructions : string list = [
    "analyze-string", "apply-imports", "apply-templates", "assert", "attribute",
    "break", "call-template", "choose", "comment", "copy", "copy-of", "document",
    "element", "evaluate", "fallback", "for-each", "for-each-group", "fork", "if",
    "iterate", "map", "map-entry", "merge", "message", "namespace", "next-iteration",
    "next-match", "number", "on-completion", "on-empty", "on-non-empty",
    "perform-sort", "processing-instruction", "result-document", "sequence",
    "source-document", "stream", "text", "try", "value-of", "variable", "where-populated"
  ]

  fun evalSystemProperty (allowEval : bool, nsMap : (string * string) list, qStr : string) : string =
    let
      val q = resolveQName (nsMap, NONE, false, qStr, NONE)
        handle XsltError _ => {uri = NONE, localName = qStr, prefix = NONE}
    in
      if #uri q = SOME xslNs then
        case #localName q of
          "version" => "3.0"
        | "vendor" => "Rune"
        | "vendor-url" => "https://rune-lang.org"
        | "product-name" => "Rune XSLT"
        | "product-version" => "3.0"
        | "is-schema-aware" => "yes"
        | "supports-serialization" => "yes"
        | "supports-backwards-compatibility" => "no"
        | "supports-namespace-axis" => "yes"
        | "supports-streaming" => "yes"
        | "supports-dynamic-evaluation" => if allowEval then "yes" else "no"
        | "supports-higher-order-functions" => "yes"
        | "xpath-version" => "3.1"
        | "xsd-version" => "1.1"
        | _ => ""
      else ""
    end

  fun buildStaticDynamicCtx (env : compile_env) : XPath.dynamic_context =
    let
      val dc0 = XPath.defaultDynamic
      val dc1 =
        List.foldl (fn ((q, v), d) => XPath.withVariable (q, v) d) dc0 (#staticVars env)
      val dc2 =
        case #baseUri env of
          SOME u => XPath.withStaticBaseUri u dc1
        | NONE => dc1
      fun sysPropFn (_, [arg]) =
            let val s = XsltAvt.seqToSimpleString arg
            in mkStringAtomic (evalSystemProperty (#allowEvaluate env, #nsMap env, s)) end
        | sysPropFn _ = XsltAst.fail ("XPST0017", "system-property expects 1 argument", NONE)
      fun elemAvailFn (_, [arg]) =
            let
              val s = XsltAvt.seqToSimpleString arg
              val q = resolveQName (#nsMap env, NONE, false, s, NONE)
                handle XsltError _ => {uri = NONE, localName = "", prefix = NONE}
              val ok = #uri q = SOME xslNs andalso List.exists (fn nm => nm = #localName q) knownXslInstructions
            in mkBoolAtomic ok end
        | elemAvailFn _ = XsltAst.fail ("XPST0017", "element-available expects 1 argument", NONE)
      fun fnAvailFn1 (_, [arg]) =
            let
              val s = XsltAvt.seqToSimpleString arg
              val q = resolveQName (#nsMap env, SOME fnNs, true, s, NONE)
                handle XsltError _ => {uri = NONE, localName = "", prefix = NONE}
              val found =
                List.exists (fn ar => Option.isSome (XPathEval.lookupBuiltin (q, ar))) [0, 1, 2, 3, 4, 5]
            in mkBoolAtomic found end
        | fnAvailFn1 _ = mkBoolAtomic false
      fun fnAvailFn2 (_, [arg, arArg]) =
            let
              val s = XsltAvt.seqToSimpleString arg
              val ar =
                case XPathEval.atomize arArg of
                  [a] =>
                    (case #value a of
                       XdmAtomic.AInteger iv =>
                         if IntInf.< (iv, IntInf.fromInt 0) orelse IntInf.> (iv, IntInf.fromInt 1000000) then ~1
                         else IntInf.toInt iv
                     | _ => ~1)
                | _ => ~1
              val q = resolveQName (#nsMap env, SOME fnNs, true, s, NONE)
                handle XsltError _ => {uri = NONE, localName = "", prefix = NONE}
              val found = ar >= 0 andalso Option.isSome (XPathEval.lookupBuiltin (q, ar))
            in mkBoolAtomic found end
        | fnAvailFn2 _ = mkBoolAtomic false
      fun typeAvailFn (_, [arg]) =
            let
              val s = XsltAvt.seqToSimpleString arg
              val q = resolveQName (#nsMap env, NONE, false, s, NONE)
                handle XsltError _ => {uri = NONE, localName = "", prefix = NONE}
              val ok = #uri q = SOME xsNs andalso Option.isSome (XdmAtomic.builtinFromName (#localName q))
            in mkBoolAtomic ok end
        | typeAvailFn _ = mkBoolAtomic false
      val qSys = {uri = SOME fnNs, localName = "system-property", prefix = SOME "fn"}
      val qElem = {uri = SOME fnNs, localName = "element-available", prefix = SOME "fn"}
      val qFn = {uri = SOME fnNs, localName = "function-available", prefix = SOME "fn"}
      val qTy = {uri = SOME fnNs, localName = "type-available", prefix = SOME "fn"}
    in
      XPath.withCustomFunction (qTy, 1, typeAvailFn)
        (XPath.withCustomFunction (qFn, 2, fnAvailFn2)
          (XPath.withCustomFunction (qFn, 1, fnAvailFn1)
            (XPath.withCustomFunction (qElem, 1, elemAvailFn)
              (XPath.withCustomFunction (qSys, 1, sysPropFn) dc2))))
    end

  fun resolveUriRelative (baseOpt : Uri.t option, href : string, spanOpt : XmlPos.span option) : Uri.t =
    let
      val refUri = Uri.parse (Uri.Rfc3987, trim href)
        handle Uri.InvalidUri (_, m) => fail ("XTSE0165", "Invalid URI '" ^ href ^ "': " ^ m, spanOpt)
    in
      if Uri.hasScheme refUri then refUri
      else
        case baseOpt of
          SOME b =>
            if Uri.hasScheme b then
              Uri.resolve {base = b, reference = refUri}
                handle Uri.InvalidUri (_, m) => fail ("XTSE0165", "Cannot resolve URI '" ^ href ^ "': " ^ m, spanOpt)
            else refUri
        | NONE => refUri
    end

  (* Preprocess an element's standard attributes, `use-when` conditional
     inclusion, and XSLT 3.0 compile-time shadow attributes `_attr="{...}"`.
     Returns `NONE` when `use-when` evaluates to `false`. *)
  fun preprocessElement (env : compile_env, el : Xml.element) : (compile_env * Xml.attribute list) option =
    let
      val isXsl = isAnyXslElem el
      val (nsMap1, defNs1) = updateNamespaces (#namespaces el, #nsMap env, #defaultNs env)
      val rawAttrs = #attributes el

      val baseUri1 =
        case getNsAttr (rawAttrs, xmlNs, "base") of
          SOME b => SOME (resolveUriRelative (#baseUri env, b, NONE))
        | NONE => #baseUri env

      (* Pre-update xpath-default-namespace so use-when sees it *)
      val xdn0 =
        if isXsl then
          case getAttr (rawAttrs, "xpath-default-namespace") of
            SOME "" => NONE
          | SOME u => SOME u
          | NONE => #xpathDefaultNs env
        else
          case getNsAttr (rawAttrs, xslNs, "xpath-default-namespace") of
            SOME "" => NONE
          | SOME u => SOME u
          | NONE => #xpathDefaultNs env

      val env0 : compile_env = {
        nsMap = nsMap1,
        defaultNs = defNs1,
        xpathDefaultNs = xdn0,
        expandText = #expandText env,
        defaultMode = #defaultMode env,
        defaultCollation = #defaultCollation env,
        excludeUris = #excludeUris env,
        excludeAll = #excludeAll env,
        nsAliases = #nsAliases env,
        preserveSpace = #preserveSpace env,
        baseUri = baseUri1,
        staticVars = #staticVars env,
        inPackage = #inPackage env,
        pkgId = #pkgId env,
        importPrec = #importPrec env,
        allowEvaluate = #allowEvaluate env
      }

      val statSc = buildStaticContext (nsMap1, xdn0, #defaultCollation env, baseUri1)
      val statDc = buildStaticDynamicCtx env0

      fun evalShadowAvt (src : string) : string =
        let val avt = XsltAvt.compile (statSc, src, NONE)
        in
          XsltAvt.evalAvt (statDc, avt)
            handle XPath.XPathError {code, message, span} => failQ (code, message, span)
        end

      (* 1. Check _use-when / use-when *)
      val useWhenOpt =
        if isXsl then
          case getAttr (rawAttrs, "_use-when") of
            SOME s => SOME (evalShadowAvt s)
          | NONE => getAttr (rawAttrs, "use-when")
        else
          case getNsAttr (rawAttrs, xslNs, "_use-when") of
            SOME s => SOME (evalShadowAvt s)
          | NONE => getNsAttr (rawAttrs, xslNs, "use-when")

      val keep =
        case useWhenOpt of
          NONE => true
        | SOME uwSrc =>
            let
              val expr = compileXPath (statSc, uwSrc, NONE)
              val res = XPath.evaluate statDc (#expr expr)
                handle XPath.XPathError {code, message, span} => failQ (code, message, span)
            in
              XPathEval.ebv res
                handle XPath.XPathError {code, message, span} => failQ (code, message, span)
            end
    in
      if not keep then NONE
      else
        let
          (* 2. Resolve shadow attributes _attr (on XSLT elems) and xsl:_attr (on LREs) *)
          fun isShadowAttr (a : Xml.attribute) : string option =
            let val loc = #localName (#name a)
            in
              if size loc > 1 andalso String.sub (loc, 0) = #"_" then
                if isXsl andalso #uri (#name a) = NONE then
                  SOME (String.extract (loc, 1, NONE))
                else if (not isXsl) andalso #uri (#name a) = SOME xslNs then
                  SOME (String.extract (loc, 1, NONE))
                else NONE
              else NONE
            end

          val shadows : (XmlName.qname * string) list =
            List.mapPartial (fn a =>
              case isShadowAttr a of
                SOME targetLoc =>
                  if targetLoc = "use-when" then NONE
                  else
                    let
                      val targetQ : XmlName.qname = {
                        uri = #uri (#name a),
                        localName = targetLoc,
                        prefix = #prefix (#name a)
                      }
                    in
                      SOME (targetQ, evalShadowAvt (#value a))
                    end
              | NONE => NONE
            ) rawAttrs

          (* Strip shadow attributes and any overridden plain attributes, then append resolved shadows *)
          val baseAttrs =
            List.filter (fn a =>
              not (Option.isSome (isShadowAttr a)) andalso
              not (List.exists (fn (sq, _) => XmlName.equalExpanded (sq, #name a)) shadows)
            ) rawAttrs

          val shadowAsAttrs : Xml.attribute list =
            List.map (fn (q, v) => {
              name = q,
              value = v,
              attrType = XmlDtd.CData,
              specified = true
            }) shadows

          val effAttrs = baseAttrs @ shadowAsAttrs

          (* 3. Update inherited standard attributes from effAttrs *)
          fun stdAttr name =
            if isXsl then getAttr (effAttrs, name) else getNsAttr (effAttrs, xslNs, name)

          val xdn1 =
            case stdAttr "xpath-default-namespace" of
              SOME "" => NONE
            | SOME u => SOME u
            | NONE => xdn0

          val expandText1 =
            case stdAttr "expand-text" of
              SOME s => parseBoolAttr ("expand-text", s, NONE)
            | NONE => #expandText env

          val defaultMode1 =
            case stdAttr "default-mode" of
              SOME s => resolveModeName (nsMap1, #defaultMode env, s, NONE)
            | NONE => #defaultMode env

          val defaultCollation1 =
            case stdAttr "default-collation" of
              SOME s =>
                (case splitWs s of
                   [] => #defaultCollation env
                 | u :: _ => u)
            | NONE => #defaultCollation env

          val (exclUris1, exclAll1) =
            case stdAttr "exclude-result-prefixes" of
              NONE => (#excludeUris env, #excludeAll env)
            | SOME s =>
                List.foldl (fn (tok, (us, allFlag)) =>
                  if tok = "#all" then (us, true)
                  else if tok = "#default" then
                    (case defNs1 of SOME u => (u :: us, allFlag) | NONE => (us, allFlag))
                  else
                    case resolvePrefix (nsMap1, tok) of
                      SOME u => (u :: us, allFlag)
                    | NONE => fail ("XTSE0808", "Undeclared prefix '" ^ tok ^ "' in exclude-result-prefixes", NONE)
                ) (#excludeUris env, #excludeAll env) (splitWs s)

          val preserveSpace1 =
            case getNsAttr (effAttrs, xmlNs, "space") of
              SOME "preserve" => true
            | SOME "default" => false
            | _ => #preserveSpace env

          val env1 : compile_env = {
            nsMap = nsMap1,
            defaultNs = defNs1,
            xpathDefaultNs = xdn1,
            expandText = expandText1,
            defaultMode = defaultMode1,
            defaultCollation = defaultCollation1,
            excludeUris = exclUris1,
            excludeAll = exclAll1,
            nsAliases = #nsAliases env,
            preserveSpace = preserveSpace1,
            baseUri = baseUri1,
            staticVars = #staticVars env,
            inPackage = #inPackage env,
            pkgId = #pkgId env,
            importPrec = #importPrec env,
            allowEvaluate = #allowEvaluate env
          }
        in
          SOME (env1, effAttrs)
        end
    end

  fun isAllXmlWs (s : string) : bool =
    List.all (fn c => c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n") (String.explode s)

  fun envSc (env : compile_env) : XPath.static_context =
    buildStaticContext (#nsMap env, #xpathDefaultNs env, #defaultCollation env, #baseUri env)

  fun compileAvt (env : compile_env, src : string) : avt =
    XsltAvt.compile (envSc env, src, NONE)

  fun compileOptAvt (env : compile_env, opt : string option) : avt option =
    Option.map (fn s => compileAvt (env, s)) opt

  fun compilePattern (env : compile_env, src : string) : pattern =
    XsltPattern.compile (envSc env, #nsMap env, #xpathDefaultNs env, src, NONE)

  (* ---- Sequence Constructor & Instruction Compiler ---- *)

  fun compileSeqCtor (env : compile_env, nodes : Xml.node list) : instr list =
    let
      fun compileNode (Xml.Comment _) = []
        | compileNode (Xml.PI _) = []
        | compileNode (Xml.UnexpandedEntity _) = []
        | compileNode (Xml.Text s) =
            if (not (#preserveSpace env)) andalso isAllXmlWs s then []
            else if #expandText env then [ITvt (compileAvt (env, s))]
            else [IText {text = s, disableOutputEscaping = false}]
        | compileNode (Xml.Element el) =
            case preprocessElement (env, el) of
              NONE => []
            | SOME (env1, attrs) =>
                if isAnyXslElem el then
                  compileXslInstr (env1, #localName (#name el), attrs, #children el)
                else
                  [compileLiteralElem (env1, el, attrs)]
    in
      List.concat (List.map compileNode nodes)
    end

  and compileLiteralElem (env : compile_env, el : Xml.element, attrs : Xml.attribute list) : instr =
    let
      val sc = envSc env
      val useAttrSets =
        case getNsAttr (attrs, xslNs, "use-attribute-sets") of
          NONE => []
        | SOME s => List.map (fn tok => resolveQName (#nsMap env, NONE, false, tok, NONE)) (splitWs s)

      fun applyNsAlias (q : XmlName.qname) : XmlName.qname =
        case List.find (fn (srcU, _) => srcU = #uri q) (#nsAliases env) of
          SOME (_, (resPrefix, resUri)) =>
            {uri = resUri, localName = #localName q, prefix = resPrefix}
        | NONE => q

      val elemName = applyNsAlias (#name el)

      (* Filter out xsl:* standard attributes on literal result elements *)
      val lreAttrs =
        List.mapPartial (fn a =>
          if #uri (#name a) = SOME xslNs then NONE
          else SOME (applyNsAlias (#name a), XsltAvt.compile (sc, #value a, NONE))
        ) attrs

      (* Compute in-scope namespaces for the LRE, filtering out XSLT namespace
         and exclude-result-prefixes (unless used by element or attribute name). *)
      val usedUris : string list =
        (case #uri elemName of SOME u => [u] | NONE => []) @
        List.mapPartial (fn (q, _) => #uri q) lreAttrs

      fun isExcluded (u : string) : bool =
        if u = xmlNs then false
        else if List.exists (fn uu => uu = u) usedUris then false
        else if u = xslNs then true
        else if #excludeAll env then true
        else List.exists (fn eu => eu = u) (#excludeUris env)

      val keptNs : (string option * string) list =
        let
          val fromMap =
            List.mapPartial (fn (p, u) =>
              if isExcluded u then NONE else SOME (SOME p, u)
            ) (#nsMap env)
          val fromDef =
            case #defaultNs env of
              NONE => []
            | SOME u => if isExcluded u then [] else [(NONE, u)]
        in
          fromDef @ fromMap
        end
    in
      ILiteralElem {
        name = elemName,
        namespaces = keptNs,
        attrs = lreAttrs,
        useAttrSets = useAttrSets,
        valSpec = parseValSpec (#nsMap env, attrs, true),
        body = compileSeqCtor (env, #children el)
      }
    end

  and compileSort (env : compile_env, attrs : Xml.attribute list, children : Xml.node list) : sort_key =
    let
      val sc = envSc env
    in
      {
        select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
        body = compileSeqCtor (env, children),
        order = compileOptAvt (env, getAttr (attrs, "order")),
        dataType = compileOptAvt (env, getAttr (attrs, "data-type")),
        caseOrder = compileOptAvt (env, getAttr (attrs, "case-order")),
        collation = compileOptAvt (env, getAttr (attrs, "collation")),
        lang = compileOptAvt (env, getAttr (attrs, "lang")),
        stable = compileOptAvt (env, getAttr (attrs, "stable"))
      }
    end

  and compileWithParam (env : compile_env, attrs : Xml.attribute list, children : Xml.node list) : with_param =
    let
      val sc = envSc env
      val nameStr =
        case getAttr (attrs, "name") of
          SOME s => s
        | NONE => fail ("XTSE0010", "xsl:with-param requires 'name' attribute", NONE)
      val name = resolveQName (#nsMap env, NONE, false, nameStr, NONE)
      val sel = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select"))
      val asTy = Option.map (fn s => parseSeqType (#nsMap env, s, NONE)) (getAttr (attrs, "as"))
      val tunnel =
        case getAttr (attrs, "tunnel") of
          SOME s => parseBoolAttr ("tunnel", s, NONE)
        | NONE => false
    in
      {
        name = name,
        select = sel,
        body = compileSeqCtor (env, children),
        asType = asTy,
        tunnel = tunnel
      }
    end

  and compileParamDecl (env : compile_env, attrs : Xml.attribute list, children : Xml.node list) : param_decl =
    let
      val sc = envSc env
      val nameStr =
        case getAttr (attrs, "name") of
          SOME s => s
        | NONE => fail ("XTSE0010", "xsl:param requires 'name' attribute", NONE)
      val name = resolveQName (#nsMap env, NONE, false, nameStr, NONE)
      val sel = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select"))
      val asTy = Option.map (fn s => parseSeqType (#nsMap env, s, NONE)) (getAttr (attrs, "as"))
      val req =
        case getAttr (attrs, "required") of
          SOME s => parseBoolAttr ("required", s, NONE)
        | NONE => false
      val tunnel =
        case getAttr (attrs, "tunnel") of
          SOME s => parseBoolAttr ("tunnel", s, NONE)
        | NONE => false
      val staticFlag =
        case getAttr (attrs, "static") of
          SOME s => parseBoolAttr ("static", s, NONE)
        | NONE => false
      val vis =
        case getAttr (attrs, "visibility") of
          SOME s => parseVisibility (s, false, NONE)
        | NONE => VisPublic
    in
      {
        name = name,
        select = sel,
        body = compileSeqCtor (env, children),
        asType = asTy,
        required = req,
        tunnel = tunnel,
        static = staticFlag,
        visibility = vis
      }
    end

  and extractLeadingSorts (env : compile_env, nodes : Xml.node list) : sort_key list * Xml.node list =
    let
      fun loop ([], acc) = (List.rev acc, [])
        | loop (n :: ns, acc) =
            case n of
              Xml.Text s =>
                if isAllXmlWs s then loop (ns, acc)
                else (List.rev acc, n :: ns)
            | Xml.Comment _ => loop (ns, acc)
            | Xml.PI _ => loop (ns, acc)
            | Xml.Element el =>
                if isXslElem (el, "sort") then
                  case preprocessElement (env, el) of
                    NONE => loop (ns, acc)
                  | SOME (env1, attrs) =>
                      loop (ns, compileSort (env1, attrs, #children el) :: acc)
                else (List.rev acc, n :: ns)
            | _ => (List.rev acc, n :: ns)
    in
      loop (nodes, [])
    end

  and extractLeadingParams (env : compile_env, nodes : Xml.node list) : param_decl list * Xml.node list =
    let
      fun loop ([], acc) = (List.rev acc, [])
        | loop (n :: ns, acc) =
            case n of
              Xml.Text s =>
                if isAllXmlWs s then loop (ns, acc)
                else (List.rev acc, n :: ns)
            | Xml.Comment _ => loop (ns, acc)
            | Xml.PI _ => loop (ns, acc)
            | Xml.Element el =>
                if isXslElem (el, "param") then
                  case preprocessElement (env, el) of
                    NONE => loop (ns, acc)
                  | SOME (env1, attrs) =>
                      let
                        val pd = compileParamDecl (env1, attrs, #children el)
                        val () =
                          if List.exists (fn prev => XmlName.equalExpanded (#name prev, #name pd)) acc then
                            fail ("XTSE0580", "Duplicate parameter '$" ^ XmlName.qualifiedName (#name pd) ^ "'", NONE)
                          else ()
                      in
                        loop (ns, pd :: acc)
                      end
                else (List.rev acc, n :: ns)
            | _ => (List.rev acc, n :: ns)
    in
      loop (nodes, [])
    end

  and compileWithParamsAndSorts (env : compile_env, nodes : Xml.node list) : sort_key list * with_param list =
    let
      fun step (Xml.Element el, (sorts, wps)) =
            (case preprocessElement (env, el) of
               NONE => (sorts, wps)
             | SOME (env1, attrs) =>
                 if isXslElem (el, "sort") then
                   (compileSort (env1, attrs, #children el) :: sorts, wps)
                 else if isXslElem (el, "with-param") then
                   let
                     val wp = compileWithParam (env1, attrs, #children el)
                     val () =
                       if List.exists (fn prev => XmlName.equalExpanded (#name prev, #name wp)) wps then
                         fail ("XTSE0670", "Duplicate xsl:with-param '$" ^ XmlName.qualifiedName (#name wp) ^ "'", NONE)
                       else ()
                   in
                     (sorts, wp :: wps)
                   end
                 else (sorts, wps))
        | step (_, acc) = acc
      val (rs, rwp) = List.foldl step ([], []) nodes
    in
      (List.rev rs, List.rev rwp)
    end

  and compileXslInstr (env : compile_env, locNm : string, attrs : Xml.attribute list, children : Xml.node list) : instr list =
    let
      val sc = envSc env
      fun reqAttr nm =
        case getAttr (attrs, nm) of
          SOME v => v
        | NONE => fail ("XTSE0010", "xsl:" ^ locNm ^ " requires '" ^ nm ^ "' attribute", NONE)
    in
      case locNm of
        "text" =>
          let
            val doe =
              case getAttr (attrs, "disable-output-escaping") of
                SOME s => parseBoolAttr ("disable-output-escaping", s, NONE)
              | NONE => false
            val rawTxt =
              String.concat (List.map (fn Xml.Text s => s
                                        | Xml.Comment _ => ""
                                        | Xml.PI _ => ""
                                        | _ => fail ("XTSE0010", "xsl:text cannot contain child elements", NONE)) children)
          in
            if #expandText env then [ITvt (compileAvt (env, rawTxt))]
            else [IText {text = rawTxt, disableOutputEscaping = doe}]
          end

      | "value-of" =>
          let
            val doe =
              case getAttr (attrs, "disable-output-escaping") of
                SOME s => parseBoolAttr ("disable-output-escaping", s, NONE)
              | NONE => false
          in
            [IValueOf {
              select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
              body = compileSeqCtor (env, children),
              separator = compileOptAvt (env, getAttr (attrs, "separator")),
              disableOutputEscaping = doe
            }]
          end

      | "sequence" =>
          [ISequence {
            select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
            body = compileSeqCtor (env, children)
          }]

      | "apply-templates" =>
          let
            val (sorts, wps) = compileWithParamsAndSorts (env, children)
            val modeOpt =
              case getAttr (attrs, "mode") of
                NONE => SOME (#defaultMode env)
              | SOME s => SOME (resolveModeName (#nsMap env, #defaultMode env, s, NONE))
          in
            [IApplyTemplates {
              select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
              mode = modeOpt,
              sorts = sorts,
              params = wps
            }]
          end

      | "call-template" =>
          let
            val (_, wps) = compileWithParamsAndSorts (env, children)
            val name = resolveQName (#nsMap env, NONE, false, reqAttr "name", NONE)
          in
            [ICallTemplate {name = name, params = wps}]
          end

      | "next-match" =>
          let val (_, wps) = compileWithParamsAndSorts (env, children)
          in [INextMatch {params = wps}] end

      | "apply-imports" =>
          let val (_, wps) = compileWithParamsAndSorts (env, children)
          in [IApplyImports {params = wps}] end

      | "for-each" =>
          let
            val sel = compileXPath (sc, reqAttr "select", NONE)
            val (sorts, rest) = extractLeadingSorts (env, children)
          in
            [IForEach {
              select = sel,
              sorts = sorts,
              body = compileSeqCtor (env, rest)
            }]
          end

      | "for-each-group" =>
          let
            val sel = compileXPath (sc, reqAttr "select", NONE)
            val composite =
              case getAttr (attrs, "composite") of
                SOME s => parseBoolAttr ("composite", s, NONE)
              | NONE => false
            val coll = compileOptAvt (env, getAttr (attrs, "collation"))
            val kind =
              case (getAttr (attrs, "group-by"),
                    getAttr (attrs, "group-adjacent"),
                    getAttr (attrs, "group-starting-with"),
                    getAttr (attrs, "group-ending-with")) of
                (SOME e, NONE, NONE, NONE) =>
                  GroupBy {expr = compileXPath (sc, e, NONE), composite = composite, collation = coll}
              | (NONE, SOME e, NONE, NONE) =>
                  GroupAdjacent {expr = compileXPath (sc, e, NONE), composite = composite, collation = coll}
              | (NONE, NONE, SOME p, NONE) =>
                  GroupStartingWith (compilePattern (env, p))
              | (NONE, NONE, NONE, SOME p) =>
                  GroupEndingWith (compilePattern (env, p))
              | _ =>
                  fail ("XTSE1080", "xsl:for-each-group must specify exactly one grouping attribute", NONE)
            val (sorts, rest) = extractLeadingSorts (env, children)
          in
            [IForEachGroup {
              select = sel,
              kind = kind,
              sorts = sorts,
              body = compileSeqCtor (env, rest)
            }]
          end

      | "iterate" =>
          let
            val sel = compileXPath (sc, reqAttr "select", NONE)
            val (params, rest1) = extractLeadingParams (env, children)
            fun splitOnComp ([], ocOpt, bodyAcc) = (ocOpt, List.rev bodyAcc)
              | splitOnComp (n :: ns, ocOpt, bodyAcc) =
                  case n of
                    Xml.Element el =>
                      if isXslElem (el, "on-completion") then
                        case preprocessElement (env, el) of
                          NONE => splitOnComp (ns, ocOpt, bodyAcc)
                        | SOME (env1, ocAttrs) =>
                            let
                              val ocSel = Option.map (fn s => compileXPath (envSc env1, s, NONE)) (getAttr (ocAttrs, "select"))
                              val ocBody = compileSeqCtor (env1, #children el)
                            in
                              splitOnComp (ns, SOME (ocSel, ocBody), bodyAcc)
                            end
                      else splitOnComp (ns, ocOpt, n :: bodyAcc)
                  | _ => splitOnComp (ns, ocOpt, n :: bodyAcc)
            val (onComp, bodyNodes) = splitOnComp (rest1, NONE, [])
          in
            [IIterate {
              select = sel,
              params = params,
              body = compileSeqCtor (env, bodyNodes),
              onCompletion = onComp
            }]
          end

      | "next-iteration" =>
          let val (_, wps) = compileWithParamsAndSorts (env, children)
          in [INextIteration {params = wps}] end

      | "break" =>
          [IBreak {
            select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
            body = compileSeqCtor (env, children)
          }]

      | "merge" =>
          let
            fun compileMergeKey (envK, kAttrs, _) =
              let val scK = envSc envK
              in
                MergeKey {
                  select = compileXPath (scK,
                    case getAttr (kAttrs, "select") of
                      SOME s => s
                    | NONE => fail ("XTSE0010", "xsl:merge-key requires 'select'", NONE), NONE),
                  order = compileOptAvt (envK, getAttr (kAttrs, "order")),
                  dataType = compileOptAvt (envK, getAttr (kAttrs, "data-type")),
                  collation = compileOptAvt (envK, getAttr (kAttrs, "collation")),
                  lang = compileOptAvt (envK, getAttr (kAttrs, "lang"))
                }
              end
            fun compileMergeSource (envS, sAttrs, sChildren) =
              let
                val scS = envSc envS
                val keys =
                  List.mapPartial (fn Xml.Element kel =>
                    if isXslElem (kel, "merge-key") then
                      case preprocessElement (envS, kel) of
                        NONE => NONE
                      | SOME (envK, kAttrs) => SOME (compileMergeKey (envK, kAttrs, #children kel))
                    else NONE
                  | _ => NONE) sChildren
                val () = if null keys then fail ("XTSE0010", "xsl:merge-source requires at least one xsl:merge-key", NONE) else ()
              in
                MergeSource {
                  name = getAttr (sAttrs, "name"),
                  forEachItem = Option.map (fn s => compileXPath (scS, s, NONE)) (getAttr (sAttrs, "for-each-item")),
                  forEachSource = Option.map (fn s => compileXPath (scS, s, NONE)) (getAttr (sAttrs, "for-each-source")),
                  select = compileXPath (scS,
                    case getAttr (sAttrs, "select") of
                      SOME s => s
                    | NONE => fail ("XTSE0010", "xsl:merge-source requires 'select'", NONE), NONE),
                  sortBeforeMerge =
                    case getAttr (sAttrs, "sort-before-merge") of
                      SOME s => parseBoolAttr ("sort-before-merge", s, NONE)
                    | NONE => false,
                  streamable =
                    case getAttr (sAttrs, "streamable") of
                      SOME s => parseBoolAttr ("streamable", s, NONE)
                    | NONE => false,
                  keys = keys
                }
              end
            val (sources, actionOpt) =
              List.foldl (fn (node, (srcs, actOpt)) =>
                case node of
                  Xml.Element el =>
                    (case preprocessElement (env, el) of
                       NONE => (srcs, actOpt)
                     | SOME (env1, cAttrs) =>
                         if isXslElem (el, "merge-source") then
                           (compileMergeSource (env1, cAttrs, #children el) :: srcs, actOpt)
                         else if isXslElem (el, "merge-action") then
                           (srcs, SOME (compileSeqCtor (env1, #children el)))
                         else (srcs, actOpt))
                | _ => (srcs, actOpt)
              ) ([], NONE) children
            val action =
              case actionOpt of
                SOME a => a
              | NONE => fail ("XTSE0010", "xsl:merge requires xsl:merge-action", NONE)
          in
            [IMerge {sources = List.rev sources, action = action}]
          end

      | "if" =>
          [IIf {
            test = compileXPath (sc, reqAttr "test", NONE),
            body = compileSeqCtor (env, children)
          }]

      | "choose" =>
          let
            fun step (Xml.Element el, (whens, othOpt)) =
                  (case preprocessElement (env, el) of
                     NONE => (whens, othOpt)
                   | SOME (env1, cAttrs) =>
                       if isXslElem (el, "when") then
                         let val t =
                           case getAttr (cAttrs, "test") of
                             SOME s => compileXPath (envSc env1, s, NONE)
                           | NONE => fail ("XTSE0010", "xsl:when requires 'test'", NONE)
                         in ((t, compileSeqCtor (env1, #children el)) :: whens, othOpt) end
                       else if isXslElem (el, "otherwise") then
                         (whens, SOME (compileSeqCtor (env1, #children el)))
                       else fail ("XTSE0010", "Unexpected child inside xsl:choose", NONE))
              | step (_, acc) = acc
            val (rWhens, othOpt) = List.foldl step ([], NONE) children
          in
            [IChoose {whens = List.rev rWhens, otherwise = othOpt}]
          end

      | "where-populated" =>
          [IWherePopulated (compileSeqCtor (env, children))]

      | "on-empty" =>
          [IOnEmpty {
            select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
            body = compileSeqCtor (env, children)
          }]

      | "on-non-empty" =>
          [IOnNonEmpty {
            select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
            body = compileSeqCtor (env, children)
          }]

      | "try" =>
          let
            val rollback =
              case getAttr (attrs, "rollback-output") of
                SOME s => parseBoolAttr ("rollback-output", s, NONE)
              | NONE => true
            val sel = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select"))
            fun splitTry ([], bodyNodes, catches) = (List.rev bodyNodes, List.rev catches)
              | splitTry (n :: ns, bodyNodes, catches) =
                  case n of
                    Xml.Element el =>
                      if isXslElem (el, "catch") then
                        case preprocessElement (env, el) of
                          NONE => splitTry (ns, bodyNodes, catches)
                        | SOME (env1, cAttrs) =>
                            let
                              val errTests =
                                case getAttr (cAttrs, "errors") of
                                  NONE => [NtWild]
                                | SOME s =>
                                    List.map (fn tok => parseNameTest (#nsMap env1, SOME errNs, true, tok, NONE)) (splitWs s)
                              val cSel = Option.map (fn s => compileXPath (envSc env1, s, NONE)) (getAttr (cAttrs, "select"))
                              val clause : catch_clause = {
                                errors = errTests,
                                select = cSel,
                                body = compileSeqCtor (env1, #children el)
                              }
                            in
                              splitTry (ns, bodyNodes, clause :: catches)
                            end
                      else splitTry (ns, n :: bodyNodes, catches)
                  | _ => splitTry (ns, n :: bodyNodes, catches)
            val (bodyNodes, catches) = splitTry (children, [], [])
          in
            [ITry {
              select = sel,
              body = compileSeqCtor (env, bodyNodes),
              catches = catches,
              rollbackOutput = rollback
            }]
          end

      | "variable" =>
          let
            val name = resolveQName (#nsMap env, NONE, false, reqAttr "name", NONE)
            val sel = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select"))
            val asTy = Option.map (fn s => parseSeqType (#nsMap env, s, NONE)) (getAttr (attrs, "as"))
          in
            [IVar {
              name = name,
              select = sel,
              body = compileSeqCtor (env, children),
              asType = asTy,
              valSpec = parseValSpec (#nsMap env, attrs, false)
            }]
          end

      | "element" =>
          let
            val nameAvt = compileAvt (env, reqAttr "name")
            val nsAvt = compileOptAvt (env, getAttr (attrs, "namespace"))
            val useSets =
              case getAttr (attrs, "use-attribute-sets") of
                NONE => []
              | SOME s => List.map (fn tok => resolveQName (#nsMap env, NONE, false, tok, NONE)) (splitWs s)
          in
            [IElement {
              name = nameAvt,
              namespace = nsAvt,
              useAttrSets = useSets,
              valSpec = parseValSpec (#nsMap env, attrs, false),
              body = compileSeqCtor (env, children),
              nsContext = #nsMap env,
              defaultNs = #defaultNs env
            }]
          end

      | "attribute" =>
          [IAttribute {
            name = compileAvt (env, reqAttr "name"),
            namespace = compileOptAvt (env, getAttr (attrs, "namespace")),
            select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
            body = compileSeqCtor (env, children),
            separator = compileOptAvt (env, getAttr (attrs, "separator")),
            valSpec = parseValSpec (#nsMap env, attrs, false),
            nsContext = #nsMap env
          }]

      | "namespace" =>
          [INamespace {
            name = compileAvt (env, reqAttr "name"),
            select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
            body = compileSeqCtor (env, children)
          }]

      | "comment" =>
          [IComment {
            select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
            body = compileSeqCtor (env, children)
          }]

      | "processing-instruction" =>
          [IPI {
            name = compileAvt (env, reqAttr "name"),
            select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
            body = compileSeqCtor (env, children)
          }]

      | "document" =>
          [IDocument {
            valSpec = parseValSpec (#nsMap env, attrs, false),
            body = compileSeqCtor (env, children)
          }]

      | "copy" =>
          let
            val copyNs =
              case getAttr (attrs, "copy-namespaces") of
                SOME s => parseBoolAttr ("copy-namespaces", s, NONE)
              | NONE => true
            val useSets =
              case getAttr (attrs, "use-attribute-sets") of
                NONE => []
              | SOME s => List.map (fn tok => resolveQName (#nsMap env, NONE, false, tok, NONE)) (splitWs s)
          in
            [ICopy {
              select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
              copyNamespaces = copyNs,
              useAttrSets = useSets,
              valSpec = parseValSpec (#nsMap env, attrs, false),
              body = compileSeqCtor (env, children)
            }]
          end

      | "copy-of" =>
          let
            val copyNs =
              case getAttr (attrs, "copy-namespaces") of
                SOME s => parseBoolAttr ("copy-namespaces", s, NONE)
              | NONE => true
          in
            [ICopyOf {
              select = compileXPath (sc, reqAttr "select", NONE),
              copyNamespaces = copyNs,
              valSpec = parseValSpec (#nsMap env, attrs, false)
            }]
          end

      | "map" =>
          [IMap (compileSeqCtor (env, children))]

      | "map-entry" =>
          [IMapEntry {
            key = compileXPath (sc, reqAttr "key", NONE),
            select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
            body = compileSeqCtor (env, children)
          }]

      | "number" =>
          [INumber {
            value = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "value")),
            select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
            level = Option.getOpt (Option.map trim (getAttr (attrs, "level")), "single"),
            count = Option.map (fn s => compilePattern (env, s)) (getAttr (attrs, "count")),
            from = Option.map (fn s => compilePattern (env, s)) (getAttr (attrs, "from")),
            format = compileOptAvt (env, getAttr (attrs, "format")),
            lang = compileOptAvt (env, getAttr (attrs, "lang")),
            letterValue = compileOptAvt (env, getAttr (attrs, "letter-value")),
            ordinal = compileOptAvt (env, getAttr (attrs, "ordinal")),
            groupingSep = compileOptAvt (env, getAttr (attrs, "grouping-separator")),
            groupingSize = compileOptAvt (env, getAttr (attrs, "grouping-size"))
          }]

      | "analyze-string" =>
          let
            val sel = compileXPath (sc, reqAttr "select", NONE)
            val re = compileAvt (env, reqAttr "regex")
            val fl = compileOptAvt (env, getAttr (attrs, "flags"))
            val (mOpt, nmOpt) =
              List.foldl (fn (node, (m, nm)) =>
                case node of
                  Xml.Element el =>
                    (case preprocessElement (env, el) of
                       NONE => (m, nm)
                     | SOME (env1, _) =>
                         if isXslElem (el, "matching-substring") then
                           (SOME (compileSeqCtor (env1, #children el)), nm)
                         else if isXslElem (el, "non-matching-substring") then
                           (m, SOME (compileSeqCtor (env1, #children el)))
                         else (m, nm))
                | _ => (m, nm)
              ) (NONE, NONE) children
          in
            [IAnalyzeString {
              select = sel,
              regex = re,
              flags = fl,
              matching = mOpt,
              nonMatching = nmOpt
            }]
          end

      | "evaluate" =>
          let
            val (_, wps) = compileWithParamsAndSorts (env, children)
          in
            [IEvaluate {
              xpath = compileXPath (sc, reqAttr "xpath", NONE),
              contextItem = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "context-item")),
              baseUri = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "base-uri")),
              namespaceContext = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "namespace-context")),
              withParams = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "with-params")),
              params = wps,
              asType = Option.map (fn s => parseSeqType (#nsMap env, s, NONE)) (getAttr (attrs, "as")),
              fallbackNs = #nsMap env,
              defaultElemNs = #xpathDefaultNs env
            }]
          end

      | "result-document" =>
          let
            val outAttrs =
              List.mapPartial (fn a =>
                if #uri (#name a) = NONE then
                  let val loc = #localName (#name a)
                  in
                    if loc = "href" orelse loc = "format" orelse loc = "validation" orelse loc = "type" then NONE
                    else SOME (loc, compileAvt (env, #value a))
                  end
                else NONE
              ) attrs
          in
            [IResultDocument {
              href = compileOptAvt (env, getAttr (attrs, "href")),
              format = compileOptAvt (env, getAttr (attrs, "format")),
              outputAttrs = outAttrs,
              valSpec = parseValSpec (#nsMap env, attrs, false),
              body = compileSeqCtor (env, children),
              nsContext = #nsMap env
            }]
          end

      | "message" =>
          [IMessage {
            select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
            body = compileSeqCtor (env, children),
            terminate = compileOptAvt (env, getAttr (attrs, "terminate")),
            errorCode = compileOptAvt (env, getAttr (attrs, "error-code"))
          }]

      | "perform-sort" =>
          let
            val (sorts, rest) = extractLeadingSorts (env, children)
          in
            [IPerformSort {
              select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
              sorts = sorts,
              body = compileSeqCtor (env, rest)
            }]
          end

      | "assert" =>
          [IAssert {
            test = compileXPath (sc, reqAttr "test", NONE),
            select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
            body = compileSeqCtor (env, children),
            errorCode = compileOptAvt (env, getAttr (attrs, "error-code"))
          }]

      | "fork" =>
          let
            val branches =
              List.mapPartial (fn Xml.Element el =>
                if isXslElem (el, "sequence") then
                  case preprocessElement (env, el) of
                    NONE => NONE
                  | SOME (env1, _) => SOME (compileSeqCtor (env1, #children el))
                else NONE
              | _ => NONE) children
          in
            [IFork branches]
          end

      | "source-document" =>
          let
            val streamable =
              case getAttr (attrs, "streamable") of
                SOME s => parseBoolAttr ("streamable", s, NONE)
              | NONE => false
          in
            [ISourceDocument {
              href = compileAvt (env, reqAttr "href"),
              streamable = streamable,
              useAccumulators = getAttr (attrs, "use-accumulators"),
              valSpec = parseValSpec (#nsMap env, attrs, false),
              body = compileSeqCtor (env, children)
            }]
          end

      | "stream" =>
          [ISourceDocument {
            href = compileAvt (env, reqAttr "href"),
            streamable = true,
            useAccumulators = getAttr (attrs, "use-accumulators"),
            valSpec = parseValSpec (#nsMap env, attrs, false),
            body = compileSeqCtor (env, children)
          }]

      | "fallback" => []

      | other =>
          fail ("XTSE0010", "Unknown or misplaced XSLT instruction 'xsl:" ^ other ^ "'", NONE)
    end

  (* ---- Top-Level Declaration Accumulator ---- *)

  type decl_bag = {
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
    attrSets : attr_set_decl list
  }

  val emptyBag : decl_bag = {
    templates = [],
    namedTemplates = [],
    functions = [],
    globals = [],
    modes = [],
    keys = [],
    accumulators = [],
    outputs = [],
    charMaps = [],
    stripRules = [],
    attrSets = []
  }

  fun mergeBags (a : decl_bag, b : decl_bag) : decl_bag = {
    templates = #templates b @ #templates a,
    namedTemplates = #namedTemplates b @ #namedTemplates a,
    functions = #functions b @ #functions a,
    globals = #globals b @ #globals a,
    modes = #modes b @ #modes a,
    keys = #keys b @ #keys a,
    accumulators = #accumulators b @ #accumulators a,
    outputs = #outputs b @ #outputs a,
    charMaps = #charMaps b @ #charMaps a,
    stripRules = #stripRules b @ #stripRules a,
    attrSets = #attrSets b @ #attrSets a
  }

  fun revBag (b : decl_bag) : decl_bag = {
    templates = List.rev (#templates b),
    namedTemplates = List.rev (#namedTemplates b),
    functions = List.rev (#functions b),
    globals = List.rev (#globals b),
    modes = List.rev (#modes b),
    keys = List.rev (#keys b),
    accumulators = List.rev (#accumulators b),
    outputs = List.rev (#outputs b),
    charMaps = List.rev (#charMaps b),
    stripRules = List.rev (#stripRules b),
    attrSets = List.rev (#attrSets b)
  }

  (* ---- Package Version Matching ---- *)

  fun versionMatches (req : string, actual : string) : bool =
    let val r = trim req
    in
      if r = "" orelse r = "*" then true
      else if r = actual then true
      else if size r > 1 andalso String.sub (r, size r - 1) = #"+" then
        let val minV = String.substring (r, 0, size r - 1)
        in actual >= minV end
      else if size r > 2 andalso String.substring (r, size r - 2, 2) = ".*" then
        let val pref = String.substring (r, 0, size r - 1)
        in String.isPrefix pref actual end
      else false
    end

  (* ---- Package Linking: <xsl:use-package>, <xsl:accept>, <xsl:override> ---- *)

  fun isExposedVis (v : visibility) : bool =
    case v of
      VisPublic => true
    | VisFinal => true
    | VisAbstract => true
    | VisPrivate => false
    | VisHidden => false

  fun checkAcceptTransition (orig : visibility, target : visibility, compLabel : string) : visibility =
    case (orig, target) of
      (VisPrivate, _) => fail ("XTSE3030", "Cannot accept private component " ^ compLabel, NONE)
    | (VisHidden, _) => fail ("XTSE3030", "Cannot accept hidden component " ^ compLabel, NONE)
    | (VisFinal, VisPublic) => fail ("XTSE3040", "Cannot accept final component " ^ compLabel ^ " as public", NONE)
    | (VisFinal, VisAbstract) => fail ("XTSE3040", "Cannot accept final component " ^ compLabel ^ " as abstract", NONE)
    | (VisFinal, t) => t
    | (VisPublic, VisAbstract) => fail ("XTSE3040", "Cannot accept public component " ^ compLabel ^ " as abstract", NONE)
    | (VisPublic, t) => t
    | (VisAbstract, VisAbstract) => VisAbstract
    | (VisAbstract, VisHidden) => VisHidden
    | (VisAbstract, _) => fail ("XTSE3040", "Cannot accept abstract component " ^ compLabel ^ " with non-abstract/non-hidden visibility", NONE)

  fun nameTestIsExplicit (NtQName _) = true
    | nameTestIsExplicit _ = false

  fun parseFuncAcceptToken (nsMap : (string * string) list, tok : string) : name_test * int option =
    let
      val parts = String.fields (fn c => c = #"#") tok
    in
      case parts of
        [nm] => (parseNameTest (nsMap, NONE, false, nm, NONE), NONE)
      | [nm, arStr] =>
          (case Int.fromString arStr of
             SOME ar => (parseNameTest (nsMap, NONE, false, nm, NONE), SOME ar)
           | NONE => fail ("XTSE0020", "Invalid function arity in xsl:accept: '" ^ tok ^ "'", NONE))
      | _ => fail ("XTSE0020", "Invalid function token in xsl:accept: '" ^ tok ^ "'", NONE)
    end

  (* ---- Compile One Module Tree (with includes, imports, packages) ---- *)

  fun compileModuleCore (cfg : compile_config,
                         doc : Xml.document,
                         isTopStylesheet : bool) : compiled_package =
    let
      val declCounter = ref 0
      fun nextOrder () = let val n = !declCounter in declCounter := n + 1; n end

      val precCounter = ref 0
      fun nextPrec () = let val n = !precCounter in precCounter := n + 1; n end

      val schemaDocsRef = ref ([] : Xml.document list)
      val usedSchemasRef = ref ([] : Xsd.schema list)
      val defaultValRef = ref ValStrip

      fun evalStaticVal (env : compile_env,
                         attrs : Xml.attribute list,
                         children : Xml.node list,
                         name : XmlName.qname,
                         isParam : bool) : Xdm.seq =
        let
          val supplied =
            if isParam then
              case List.find (fn (q, _) => XmlName.equalExpanded (q, name)) (#staticParams cfg) of
                SOME (_, v) => SOME v
              | NONE => NONE
            else NONE
          val asTy = Option.map (fn s => parseSeqType (#nsMap env, s, NONE)) (getAttr (attrs, "as"))
          val req =
            case getAttr (attrs, "required") of
              SOME s => parseBoolAttr ("required", s, NONE)
            | NONE => false
          val rawVal =
            case supplied of
              SOME v => v
            | NONE =>
                (case getAttr (attrs, "select") of
                   SOME selStr =>
                     let
                       val expr = compileXPath (envSc env, selStr, NONE)
                       val dc = buildStaticDynamicCtx env
                     in
                       XPath.evaluate dc (#expr expr)
                         handle XPath.XPathError {code, message, span} => failQ (code, message, span)
                     end
                 | NONE =>
                     if req then
                       fail ("XTDE0050", "Missing required static parameter $" ^ XmlName.qualifiedName name, NONE)
                     else if null children then
                       mkStringAtomic ""
                     else
                       let
                         (* Simple static text body *)
                         val txt =
                           String.concat (List.mapPartial (fn Xml.Text s => SOME s | _ => NONE) children)
                       in
                         mkStringAtomic txt
                       end)
        in
          case asTy of
            NONE => rawVal
          | SOME st =>
              XPathEval.coerceSequenceType (st, rawVal)
                handle XPath.XPathError {code, message, span} => failQ (code, message, span)
        end

      fun compileSingleDecl (env : compile_env,
                             el : Xml.element,
                             attrs : Xml.attribute list,
                             prec : int,
                             bag : decl_bag) : compile_env * decl_bag =
        let
          val locNm = #localName (#name el)
          val children = #children el
          val sc = envSc env
          val defaultVis = if #inPackage env then VisPrivate else VisPublic

          fun declVis isParam =
            case getAttr (attrs, "visibility") of
              SOME s => parseVisibility (s, false, NONE)
            | NONE => if isParam then VisPublic else defaultVis
        in
          case locNm of
            "template" =>
              let
                val matchOpt = getAttr (attrs, "match")
                val nameOpt = Option.map (fn s => resolveQName (#nsMap env, NONE, false, s, NONE)) (getAttr (attrs, "name"))
                val () =
                  if not (Option.isSome matchOpt) andalso not (Option.isSome nameOpt) then
                    fail ("XTSE0500", "xsl:template must have a 'match' or 'name' attribute", NONE)
                  else ()
                val expPrioOpt =
                  case getAttr (attrs, "priority") of
                    NONE => NONE
                  | SOME s =>
                      (case XdmDecimal.fromString (trim s) of
                         SOME d =>
                           let val r = XdmDecimal.toReal d
                           in
                             if Real.isFinite r then SOME r
                             else fail ("XTSE0530", "Invalid priority='" ^ s ^ "'", NONE)
                           end
                       | NONE => fail ("XTSE0530", "Invalid priority='" ^ s ^ "'", NONE))
                val modes =
                  case getAttr (attrs, "mode") of
                    NONE => [#defaultMode env]
                  | SOME s => List.map (fn tok => resolveModeName (#nsMap env, #defaultMode env, tok, NONE)) (splitWs s)
                val asTy = Option.map (fn s => parseSeqType (#nsMap env, s, NONE)) (getAttr (attrs, "as"))
                val vis = declVis false
                val (params, bodyNodes) = extractLeadingParams (env, children)
                val body = compileSeqCtor (env, bodyNodes)
                val ord = nextOrder ()

                val matchDecls =
                  case matchOpt of
                    NONE => []
                  | SOME mStr =>
                      let
                        val fullPat = compilePattern (env, mStr)
                        val branches = XsltPattern.splitUnion fullPat
                      in
                        List.map (fn bPat =>
                          TemplateDecl {
                            name = nameOpt,
                            matchPat = SOME bPat,
                            priority = Option.getOpt (expPrioOpt, XsltPattern.defaultPriority bPat),
                            modes = modes,
                            params = params,
                            asType = asTy,
                            body = body,
                            visibility = vis,
                            importPrec = prec,
                            declOrder = ord,
                            ownerPkg = #pkgId env,
                            original = NONE
                          }
                        ) branches
                      end

                val namedDecls =
                  case nameOpt of
                    NONE => []
                  | SOME _ =>
                      [TemplateDecl {
                        name = nameOpt,
                        matchPat = NONE,
                        priority = 0.0,
                        modes = [],
                        params = params,
                        asType = asTy,
                        body = body,
                        visibility = vis,
                        importPrec = prec,
                        declOrder = ord,
                        ownerPkg = #pkgId env,
                        original = NONE
                      }]
              in
                (env, {
                  templates = List.revAppend (matchDecls, #templates bag),
                  namedTemplates = List.revAppend (namedDecls, #namedTemplates bag),
                  functions = #functions bag,
                  globals = #globals bag,
                  modes = #modes bag,
                  keys = #keys bag,
                  accumulators = #accumulators bag,
                  outputs = #outputs bag,
                  charMaps = #charMaps bag,
                  stripRules = #stripRules bag,
                  attrSets = #attrSets bag
                })
              end

          | "function" =>
              let
                val nameStr =
                  case getAttr (attrs, "name") of
                    SOME s => s
                  | NONE => fail ("XTSE0010", "xsl:function requires 'name'", NONE)
                val name = resolveQName (#nsMap env, NONE, false, nameStr, NONE)
                val () =
                  case #uri name of
                    NONE => fail ("XTSE0740", "xsl:function name must be in a non-null namespace", NONE)
                  | SOME _ => ()
                val (params, bodyNodes) = extractLeadingParams (env, children)
                val asTy = Option.map (fn s => parseSeqType (#nsMap env, s, NONE)) (getAttr (attrs, "as"))
                val vis = declVis false
                val cache =
                  case getAttr (attrs, "cache") of
                    SOME s => parseBoolAttr ("cache", s, NONE)
                  | NONE => false
                val fnDecl = FunctionDecl {
                  name = name,
                  arity = List.length params,
                  params = params,
                  asType = asTy,
                  body = compileSeqCtor (env, bodyNodes),
                  visibility = vis,
                  cache = cache,
                  importPrec = prec,
                  declOrder = nextOrder (),
                  ownerPkg = #pkgId env,
                  original = NONE
                }
              in
                (env, {
                  templates = #templates bag,
                  namedTemplates = #namedTemplates bag,
                  functions = fnDecl :: #functions bag,
                  globals = #globals bag,
                  modes = #modes bag,
                  keys = #keys bag,
                  accumulators = #accumulators bag,
                  outputs = #outputs bag,
                  charMaps = #charMaps bag,
                  stripRules = #stripRules bag,
                  attrSets = #attrSets bag
                })
              end

          | "param" =>
              let
                val nameStr =
                  case getAttr (attrs, "name") of
                    SOME s => s
                  | NONE => fail ("XTSE0010", "xsl:param requires 'name'", NONE)
                val name = resolveQName (#nsMap env, NONE, false, nameStr, NONE)
                val staticFlag =
                  case getAttr (attrs, "static") of
                    SOME s => parseBoolAttr ("static", s, NONE)
                  | NONE => false
                val req =
                  case getAttr (attrs, "required") of
                    SOME s => parseBoolAttr ("required", s, NONE)
                  | NONE => false
                val asTy = Option.map (fn s => parseSeqType (#nsMap env, s, NONE)) (getAttr (attrs, "as"))
                val vis = declVis true
                val (staticValOpt, env') =
                  if staticFlag then
                    let
                      val v = evalStaticVal (env, attrs, children, name, true)
                      val svs = (name, v) :: List.filter (fn (q, _) => not (XmlName.equalExpanded (q, name))) (#staticVars env)
                      val e' : compile_env = {
                        nsMap = #nsMap env, defaultNs = #defaultNs env, xpathDefaultNs = #xpathDefaultNs env,
                        expandText = #expandText env, defaultMode = #defaultMode env, defaultCollation = #defaultCollation env,
                        excludeUris = #excludeUris env, excludeAll = #excludeAll env, nsAliases = #nsAliases env,
                        preserveSpace = #preserveSpace env, baseUri = #baseUri env, staticVars = svs,
                        inPackage = #inPackage env, pkgId = #pkgId env, importPrec = #importPrec env, allowEvaluate = #allowEvaluate env
                      }
                    in (SOME v, e') end
                  else (NONE, env)
                val decl = GlobalVarDecl {
                  name = name,
                  select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
                  body = compileSeqCtor (env', children),
                  asType = asTy,
                  valSpec = parseValSpec (#nsMap env, attrs, false),
                  isParam = true,
                  required = req,
                  static = staticFlag,
                  staticValue = staticValOpt,
                  visibility = vis,
                  importPrec = prec,
                  declOrder = nextOrder (),
                  ownerPkg = #pkgId env,
                  original = NONE
                }
              in
                (env', {
                  templates = #templates bag,
                  namedTemplates = #namedTemplates bag,
                  functions = #functions bag,
                  globals = decl :: #globals bag,
                  modes = #modes bag,
                  keys = #keys bag,
                  accumulators = #accumulators bag,
                  outputs = #outputs bag,
                  charMaps = #charMaps bag,
                  stripRules = #stripRules bag,
                  attrSets = #attrSets bag
                })
              end

          | "variable" =>
              let
                val nameStr =
                  case getAttr (attrs, "name") of
                    SOME s => s
                  | NONE => fail ("XTSE0010", "xsl:variable requires 'name'", NONE)
                val name = resolveQName (#nsMap env, NONE, false, nameStr, NONE)
                val staticFlag =
                  case getAttr (attrs, "static") of
                    SOME s => parseBoolAttr ("static", s, NONE)
                  | NONE => false
                val asTy = Option.map (fn s => parseSeqType (#nsMap env, s, NONE)) (getAttr (attrs, "as"))
                val vis = declVis false
                val (staticValOpt, env') =
                  if staticFlag then
                    let
                      val v = evalStaticVal (env, attrs, children, name, false)
                      val svs = (name, v) :: List.filter (fn (q, _) => not (XmlName.equalExpanded (q, name))) (#staticVars env)
                      val e' : compile_env = {
                        nsMap = #nsMap env, defaultNs = #defaultNs env, xpathDefaultNs = #xpathDefaultNs env,
                        expandText = #expandText env, defaultMode = #defaultMode env, defaultCollation = #defaultCollation env,
                        excludeUris = #excludeUris env, excludeAll = #excludeAll env, nsAliases = #nsAliases env,
                        preserveSpace = #preserveSpace env, baseUri = #baseUri env, staticVars = svs,
                        inPackage = #inPackage env, pkgId = #pkgId env, importPrec = #importPrec env, allowEvaluate = #allowEvaluate env
                      }
                    in (SOME v, e') end
                  else (NONE, env)
                val decl = GlobalVarDecl {
                  name = name,
                  select = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "select")),
                  body = compileSeqCtor (env', children),
                  asType = asTy,
                  valSpec = parseValSpec (#nsMap env, attrs, false),
                  isParam = false,
                  required = false,
                  static = staticFlag,
                  staticValue = staticValOpt,
                  visibility = vis,
                  importPrec = prec,
                  declOrder = nextOrder (),
                  ownerPkg = #pkgId env,
                  original = NONE
                }
              in
                (env', {
                  templates = #templates bag,
                  namedTemplates = #namedTemplates bag,
                  functions = #functions bag,
                  globals = decl :: #globals bag,
                  modes = #modes bag,
                  keys = #keys bag,
                  accumulators = #accumulators bag,
                  outputs = #outputs bag,
                  charMaps = #charMaps bag,
                  stripRules = #stripRules bag,
                  attrSets = #attrSets bag
                })
              end

          | "mode" =>
              let
                val name =
                  case getAttr (attrs, "name") of
                    NONE => modeUnnamed
                  | SOME s => resolveModeName (#nsMap env, #defaultMode env, s, NONE)
                val onNoMatch =
                  case getAttr (attrs, "on-no-match") of
                    SOME s => parseOnNoMatch (s, NONE)
                  | NONE => TextOnlyCopy
                val onMult =
                  case getAttr (attrs, "on-multiple-match") of
                    SOME s => parseOnMultipleMatch (s, NONE)
                  | NONE => UseLast
                val warnNoMatch =
                  case getAttr (attrs, "warning-on-no-match") of
                    SOME s => parseBoolAttr ("warning-on-no-match", s, NONE)
                  | NONE => false
                val streamable =
                  case getAttr (attrs, "streamable") of
                    SOME s => parseBoolAttr ("streamable", s, NONE)
                  | NONE => false
                val vis = declVis false
                val md : mode_decl = {
                  name = name,
                  onNoMatch = onNoMatch,
                  onMultipleMatch = onMult,
                  warningOnNoMatch = warnNoMatch,
                  streamable = streamable,
                  visibility = vis,
                  importPrec = prec,
                  ownerPkg = #pkgId env
                }
              in
                (env, {
                  templates = #templates bag,
                  namedTemplates = #namedTemplates bag,
                  functions = #functions bag,
                  globals = #globals bag,
                  modes = md :: #modes bag,
                  keys = #keys bag,
                  accumulators = #accumulators bag,
                  outputs = #outputs bag,
                  charMaps = #charMaps bag,
                  stripRules = #stripRules bag,
                  attrSets = #attrSets bag
                })
              end

          | "key" =>
              let
                val name = resolveQName (#nsMap env, NONE, false,
                  case getAttr (attrs, "name") of SOME s => s | NONE => fail ("XTSE0010", "xsl:key requires 'name'", NONE), NONE)
                val pat = compilePattern (env,
                  case getAttr (attrs, "match") of SOME s => s | NONE => fail ("XTSE0010", "xsl:key requires 'match'", NONE))
                val useE = Option.map (fn s => compileXPath (sc, s, NONE)) (getAttr (attrs, "use"))
                val composite =
                  case getAttr (attrs, "composite") of
                    SOME s => parseBoolAttr ("composite", s, NONE)
                  | NONE => false
                val coll = getAttr (attrs, "collation")
                val kd : key_decl = {
                  name = name,
                  matchPat = pat,
                  useExpr = useE,
                  body = compileSeqCtor (env, children),
                  composite = composite,
                  collation = coll,
                  importPrec = prec,
                  ownerPkg = #pkgId env
                }
              in
                (env, {
                  templates = #templates bag,
                  namedTemplates = #namedTemplates bag,
                  functions = #functions bag,
                  globals = #globals bag,
                  modes = #modes bag,
                  keys = kd :: #keys bag,
                  accumulators = #accumulators bag,
                  outputs = #outputs bag,
                  charMaps = #charMaps bag,
                  stripRules = #stripRules bag,
                  attrSets = #attrSets bag
                })
              end

          | "accumulator" =>
              let
                val name = resolveQName (#nsMap env, NONE, false,
                  case getAttr (attrs, "name") of SOME s => s | NONE => fail ("XTSE0010", "xsl:accumulator requires 'name'", NONE), NONE)
                val initE = compileXPath (sc,
                  case getAttr (attrs, "initial-value") of SOME s => s | NONE => fail ("XTSE0010", "xsl:accumulator requires 'initial-value'", NONE), NONE)
                val asTy = Option.map (fn s => parseSeqType (#nsMap env, s, NONE)) (getAttr (attrs, "as"))
                val streamable =
                  case getAttr (attrs, "streamable") of
                    SOME s => parseBoolAttr ("streamable", s, NONE)
                  | NONE => false
                val vis = declVis false
                val rules =
                  List.mapPartial (fn Xml.Element rel =>
                    if isXslElem (rel, "accumulator-rule") then
                      case preprocessElement (env, rel) of
                        NONE => NONE
                      | SOME (envR, rAttrs) =>
                          let
                            val rPat = compilePattern (envR,
                              case getAttr (rAttrs, "match") of SOME s => s | NONE => fail ("XTSE0010", "xsl:accumulator-rule requires 'match'", NONE))
                            val phase =
                              case getAttr (rAttrs, "phase") of
                                NONE => PhaseStart
                              | SOME s =>
                                  (case trim s of
                                     "start" => PhaseStart
                                   | "end" => PhaseEnd
                                   | other => fail ("XTSE0020", "Invalid accumulator-rule phase='" ^ other ^ "'", NONE))
                            val selOpt = Option.map (fn s => compileXPath (envSc envR, s, NONE)) (getAttr (rAttrs, "select"))
                          in
                            SOME {
                              matchPat = rPat,
                              phase = phase,
                              select = selOpt,
                              body = compileSeqCtor (envR, #children rel),
                              declOrder = nextOrder ()
                            }
                          end
                    else NONE
                  | _ => NONE) children
                val ad : accumulator_decl = {
                  name = name,
                  initialValue = initE,
                  asType = asTy,
                  streamable = streamable,
                  rules = rules,
                  visibility = vis,
                  importPrec = prec,
                  ownerPkg = #pkgId env
                }
              in
                (env, {
                  templates = #templates bag,
                  namedTemplates = #namedTemplates bag,
                  functions = #functions bag,
                  globals = #globals bag,
                  modes = #modes bag,
                  keys = #keys bag,
                  accumulators = ad :: #accumulators bag,
                  outputs = #outputs bag,
                  charMaps = #charMaps bag,
                  stripRules = #stripRules bag,
                  attrSets = #attrSets bag
                })
              end

          | "output" =>
              let
                val nameOpt = Option.map (fn s => resolveQName (#nsMap env, NONE, false, s, NONE)) (getAttr (attrs, "name"))
                val kv =
                  List.mapPartial (fn a =>
                    if #uri (#name a) = NONE andalso #localName (#name a) <> "name" then
                      SOME (#localName (#name a), #value a)
                    else NONE
                  ) attrs
                val od : output_decl = {
                  name = nameOpt,
                  attrs = kv,
                  nsContext = #nsMap env,
                  importPrec = prec,
                  declOrder = nextOrder ()
                }
              in
                (env, {
                  templates = #templates bag,
                  namedTemplates = #namedTemplates bag,
                  functions = #functions bag,
                  globals = #globals bag,
                  modes = #modes bag,
                  keys = #keys bag,
                  accumulators = #accumulators bag,
                  outputs = od :: #outputs bag,
                  charMaps = #charMaps bag,
                  stripRules = #stripRules bag,
                  attrSets = #attrSets bag
                })
              end

          | "character-map" =>
              let
                val name = resolveQName (#nsMap env, NONE, false,
                  case getAttr (attrs, "name") of SOME s => s | NONE => fail ("XTSE0010", "xsl:character-map requires 'name'", NONE), NONE)
                val useMaps =
                  case getAttr (attrs, "use-character-maps") of
                    NONE => []
                  | SOME s => List.map (fn tok => resolveQName (#nsMap env, NONE, false, tok, NONE)) (splitWs s)
                val entries =
                  List.mapPartial (fn Xml.Element cel =>
                    if isXslElem (cel, "output-character") then
                      case preprocessElement (env, cel) of
                        NONE => NONE
                      | SOME (_, cAttrs) =>
                          let
                            val chStr = case getAttr (cAttrs, "character") of SOME s => s | NONE => fail ("XTSE0010", "xsl:output-character requires 'character'", NONE)
                            val repStr = case getAttr (cAttrs, "string") of SOME s => s | NONE => fail ("XTSE0010", "xsl:output-character requires 'string'", NONE)
                          in
                            case Utf8.decode (chStr, 0) of
                              SOME (cp, len) =>
                                if len = size chStr then SOME (cp, repStr)
                                else fail ("XTSE0020", "xsl:output-character 'character' must be a single character", NONE)
                            | NONE => fail ("XTSE0020", "Invalid character in xsl:output-character", NONE)
                          end
                    else NONE
                  | _ => NONE) children
                val cmd : char_map_decl = {
                  name = name,
                  useMaps = useMaps,
                  entries = entries,
                  importPrec = prec,
                  declOrder = nextOrder ()
                }
              in
                (env, {
                  templates = #templates bag,
                  namedTemplates = #namedTemplates bag,
                  functions = #functions bag,
                  globals = #globals bag,
                  modes = #modes bag,
                  keys = #keys bag,
                  accumulators = #accumulators bag,
                  outputs = #outputs bag,
                  charMaps = cmd :: #charMaps bag,
                  stripRules = #stripRules bag,
                  attrSets = #attrSets bag
                })
              end

          | "strip-space" =>
              let
                val toks = splitWs (case getAttr (attrs, "elements") of SOME s => s | NONE => fail ("XTSE0010", "xsl:strip-space requires 'elements'", NONE))
                val rules = List.map (fn tok =>
                  let
                    val nt = parseNameTest (#nsMap env, #xpathDefaultNs env, true, tok, NONE)
                    val pr = case nt of NtWild => ~0.5 | NtPrefixWild _ => ~0.25 | NtLocalWild _ => ~0.25 | NtQName _ => 0.0
                  in
                    {isStrip = true, test = nt, priority = pr, importPrec = prec, declOrder = nextOrder ()}
                  end) toks
              in
                (env, {
                  templates = #templates bag,
                  namedTemplates = #namedTemplates bag,
                  functions = #functions bag,
                  globals = #globals bag,
                  modes = #modes bag,
                  keys = #keys bag,
                  accumulators = #accumulators bag,
                  outputs = #outputs bag,
                  charMaps = #charMaps bag,
                  stripRules = List.revAppend (rules, #stripRules bag),
                  attrSets = #attrSets bag
                })
              end

          | "preserve-space" =>
              let
                val toks = splitWs (case getAttr (attrs, "elements") of SOME s => s | NONE => fail ("XTSE0010", "xsl:preserve-space requires 'elements'", NONE))
                val rules = List.map (fn tok =>
                  let
                    val nt = parseNameTest (#nsMap env, #xpathDefaultNs env, true, tok, NONE)
                    val pr = case nt of NtWild => ~0.5 | NtPrefixWild _ => ~0.25 | NtLocalWild _ => ~0.25 | NtQName _ => 0.0
                  in
                    {isStrip = false, test = nt, priority = pr, importPrec = prec, declOrder = nextOrder ()}
                  end) toks
              in
                (env, {
                  templates = #templates bag,
                  namedTemplates = #namedTemplates bag,
                  functions = #functions bag,
                  globals = #globals bag,
                  modes = #modes bag,
                  keys = #keys bag,
                  accumulators = #accumulators bag,
                  outputs = #outputs bag,
                  charMaps = #charMaps bag,
                  stripRules = List.revAppend (rules, #stripRules bag),
                  attrSets = #attrSets bag
                })
              end

          | "attribute-set" =>
              let
                val name = resolveQName (#nsMap env, NONE, false,
                  case getAttr (attrs, "name") of SOME s => s | NONE => fail ("XTSE0010", "xsl:attribute-set requires 'name'", NONE), NONE)
                val useSets =
                  case getAttr (attrs, "use-attribute-sets") of
                    NONE => []
                  | SOME s => List.map (fn tok => resolveQName (#nsMap env, NONE, false, tok, NONE)) (splitWs s)
                val vis = declVis false
                val asd = AttrSetDecl {
                  name = name,
                  useSets = useSets,
                  body = compileSeqCtor (env, children),
                  visibility = vis,
                  importPrec = prec,
                  declOrder = nextOrder (),
                  ownerPkg = #pkgId env,
                  original = NONE
                }
              in
                (env, {
                  templates = #templates bag,
                  namedTemplates = #namedTemplates bag,
                  functions = #functions bag,
                  globals = #globals bag,
                  modes = #modes bag,
                  keys = #keys bag,
                  accumulators = #accumulators bag,
                  outputs = #outputs bag,
                  charMaps = #charMaps bag,
                  stripRules = #stripRules bag,
                  attrSets = asd :: #attrSets bag
                })
              end

          | "namespace-alias" =>
              let
                fun resolveAliasPref p =
                  if p = "#default" then (NONE, #defaultNs env)
                  else (SOME p, resolvePrefix (#nsMap env, p))
                val sp = case getAttr (attrs, "stylesheet-prefix") of SOME s => trim s | NONE => fail ("XTSE0010", "xsl:namespace-alias requires stylesheet-prefix", NONE)
                val rp = case getAttr (attrs, "result-prefix") of SOME s => trim s | NONE => fail ("XTSE0010", "xsl:namespace-alias requires result-prefix", NONE)
                val (_, srcUri) = resolveAliasPref sp
                val (resPref, resUri) = resolveAliasPref rp
                val env' : compile_env = {
                  nsMap = #nsMap env, defaultNs = #defaultNs env, xpathDefaultNs = #xpathDefaultNs env,
                  expandText = #expandText env, defaultMode = #defaultMode env, defaultCollation = #defaultCollation env,
                  excludeUris = #excludeUris env, excludeAll = #excludeAll env,
                  nsAliases = (srcUri, (resPref, resUri)) :: #nsAliases env,
                  preserveSpace = #preserveSpace env, baseUri = #baseUri env, staticVars = #staticVars env,
                  inPackage = #inPackage env, pkgId = #pkgId env, importPrec = #importPrec env, allowEvaluate = #allowEvaluate env
                }
              in
                (env', bag)
              end

          | "decimal-format" => (env, bag)
          | "global-context-item" => (env, bag)
          | "expose" => (env, bag)
          | "import-schema" =>
              let
                val inlineOpt =
                  List.find (fn Xml.Element cel =>
                    #uri (#name cel) = SOME xsNs andalso #localName (#name cel) = "schema"
                  | _ => false) children
                val locOpt = getAttr (attrs, "schema-location")
                val () =
                  case (inlineOpt, locOpt) of
                    (SOME (Xml.Element sel), _) =>
                      let
                        (* Propagate in-scope namespace declarations onto inline xs:schema *)
                        val inheritedNs =
                          List.mapPartial (fn (p, u) =>
                            if List.exists (fn {prefix = SOME p', ...} => p' = p | _ => false) (#namespaces sel) then NONE
                            else SOME {prefix = SOME p, uri = u}
                          ) (#nsMap env)
                        val patchedRoot : Xml.element = {
                          name = #name sel,
                          namespaces = inheritedNs @ #namespaces sel,
                          attributes = #attributes sel,
                          children = #children sel
                        }
                        val sdoc : Xml.document = {
                          version = XmlName.V1_0,
                          encoding = NONE,
                          standalone = NONE,
                          baseUri = Option.map Uri.toString (#baseUri env),
                          prolog = [],
                          doctype = NONE,
                          root = patchedRoot,
                          epilog = []
                        }
                      in
                        schemaDocsRef := sdoc :: !schemaDocsRef
                      end
                  | (NONE, SOME loc) =>
                      let
                        val u = resolveUriRelative (#baseUri env, loc, NONE)
                      in
                        case #importResolver cfg of
                          NONE => fail ("XTSE0165", "Cannot resolve xsl:import-schema schema-location='" ^ loc ^ "' (no import resolver)", NONE)
                        | SOME r =>
                            (case r u of
                               SOME sdoc => schemaDocsRef := sdoc :: !schemaDocsRef
                             | NONE => fail ("XTSE0165", "Schema resolver did not find '" ^ Uri.toString u ^ "'", NONE))
                      end
                  | _ => ()
              in
                (env, bag)
              end

          | other =>
              fail ("XTSE0010", "Unknown top-level XSLT declaration 'xsl:" ^ other ^ "'", NONE)
        end

      (* ---- Compile <xsl:use-package> ---- *)
      and compileUsePackage (env : compile_env, attrs : Xml.attribute list, children : Xml.node list, prec : int) : decl_bag =
        let
          val pkgName =
            case getAttr (attrs, "name") of
              SOME s => trim s
            | NONE => fail ("XTSE0010", "xsl:use-package requires 'name' attribute", NONE)
          val pkgVer = Option.getOpt (getAttr (attrs, "package-version"), "*")
          val usedPkg =
            case List.find (fn p => #name p = pkgName andalso versionMatches (pkgVer, #packageVersion p)) (#packages cfg) of
              SOME p => p
            | NONE => fail ("XTSE3000", "Used package '" ^ pkgName ^ "' (version " ^ pkgVer ^ ") not found", NONE)
          val () = usedSchemasRef := !usedSchemasRef @ #schemas usedPkg

          (* Collect <xsl:accept> rules and <xsl:override> declarations *)
          val accepts : (string * string list * visibility * (string * string) list) list ref = ref []
          val overrideElems : (compile_env * Xml.element * Xml.attribute list) list ref = ref []

          val () =
            List.app (fn node =>
              case node of
                Xml.Element el =>
                  (case preprocessElement (env, el) of
                     NONE => ()
                   | SOME (env1, cAttrs) =>
                       if isXslElem (el, "accept") then
                         let
                           val comp = trim (case getAttr (cAttrs, "component") of SOME s => s | NONE => fail ("XTSE0010", "xsl:accept requires 'component'", NONE))
                           val names = splitWs (case getAttr (cAttrs, "names") of SOME s => s | NONE => fail ("XTSE0010", "xsl:accept requires 'names'", NONE))
                           val vis = parseVisibility (case getAttr (cAttrs, "visibility") of SOME s => s | NONE => fail ("XTSE0010", "xsl:accept requires 'visibility'", NONE), true, NONE)
                         in
                           accepts := (comp, names, vis, #nsMap env1) :: !accepts
                         end
                       else if isXslElem (el, "override") then
                         List.app (fn oNode =>
                           case oNode of
                             Xml.Element oEl =>
                               (case preprocessElement (env1, oEl) of
                                  NONE => ()
                                | SOME (envO, oAttrs) =>
                                    overrideElems := (envO, oEl, oAttrs) :: !overrideElems)
                           | _ => ()
                         ) (#children el)
                       else
                         fail ("XTSE0010", "Unexpected element inside xsl:use-package", NONE))
              | _ => ()
            ) children

          val acceptRules = List.rev (!accepts)

          (* Helper: compute effective visibility for a component from usedPkg under accept rules *)
          fun computeAcceptedVis (compKind : string, q : XmlName.qname, arityOpt : int option, origVis : visibility, label : string) : visibility =
            if not (isExposedVis origVis) then origVis
            else
              let
                fun applyRules ([], curVis) = curVis
                  | applyRules ((rk, rNames, rVis, rNs) :: rest, curVis) =
                      if rk <> "*" andalso rk <> compKind then applyRules (rest, curVis)
                      else
                        let
                          val matched =
                            List.exists (fn tok =>
                              if compKind = "function" then
                                let val (nt, arOpt) = parseFuncAcceptToken (rNs, tok)
                                in
                                  matchNameTest (nt, q) andalso
                                  (case (arOpt, arityOpt) of
                                     (NONE, _) => true
                                   | (SOME a1, SOME a2) => a1 = a2
                                   | _ => false)
                                end
                              else
                                matchNameTest (parseNameTest (rNs, NONE, false, tok, NONE), q)
                            ) rNames
                        in
                          if matched then
                            applyRules (rest, checkAcceptTransition (origVis, rVis, label))
                          else
                            applyRules (rest, curVis)
                        end
              in
                applyRules (acceptRules, origVis)
              end

          (* Validate explicit <xsl:accept> names don't target private/non-existent components *)
          val () =
            List.app (fn (rk, rNames, rVis, rNs) =>
              List.app (fn tok =>
                let
                  val (nt, arOpt) =
                    if rk = "function" then parseFuncAcceptToken (rNs, tok)
                    else (parseNameTest (rNs, NONE, false, tok, NONE), NONE)
                in
                  if nameTestIsExplicit nt then
                    case nt of
                      NtQName targetQ =>
                        let
                          fun checkPrivateOrMissing () =
                            case rk of
                              "template" =>
                                (case List.find (fn TemplateDecl t => (case #name t of SOME q => XmlName.equalExpanded (q, targetQ) | NONE => false)) (#namedTemplates usedPkg) of
                                   NONE => fail ("XTSE3030", "xsl:accept names unknown template '" ^ tok ^ "'", NONE)
                                 | SOME (TemplateDecl t) =>
                                     ignore (checkAcceptTransition (#visibility t, rVis, "template " ^ tok)))
                            | "function" =>
                                (case List.find (fn FunctionDecl f => XmlName.equalExpanded (#name f, targetQ) andalso (case arOpt of NONE => true | SOME a => a = #arity f)) (#functions usedPkg) of
                                   NONE => fail ("XTSE3030", "xsl:accept names unknown function '" ^ tok ^ "'", NONE)
                                 | SOME (FunctionDecl f) =>
                                     ignore (checkAcceptTransition (#visibility f, rVis, "function " ^ tok)))
                            | "variable" =>
                                (case List.find (fn GlobalVarDecl g => XmlName.equalExpanded (#name g, targetQ)) (#globals usedPkg) of
                                   NONE => fail ("XTSE3030", "xsl:accept names unknown variable '" ^ tok ^ "'", NONE)
                                 | SOME (GlobalVarDecl g) =>
                                     ignore (checkAcceptTransition (#visibility g, rVis, "variable " ^ tok)))
                            | "attribute-set" =>
                                (case List.find (fn AttrSetDecl a => XmlName.equalExpanded (#name a, targetQ)) (#attrSets usedPkg) of
                                   NONE => fail ("XTSE3030", "xsl:accept names unknown attribute-set '" ^ tok ^ "'", NONE)
                                 | SOME (AttrSetDecl a) =>
                                     ignore (checkAcceptTransition (#visibility a, rVis, "attribute-set " ^ tok)))
                            | "mode" =>
                                (case List.find (fn m => XmlName.equalExpanded (#name m, targetQ)) (#modes usedPkg) of
                                   NONE => fail ("XTSE3030", "xsl:accept names unknown mode '" ^ tok ^ "'", NONE)
                                 | SOME m =>
                                     ignore (checkAcceptTransition (#visibility m, rVis, "mode " ^ tok)))
                            | _ => ()
                        in
                          checkPrivateOrMissing ()
                        end
                    | _ => ()
                  else ()
                end
              ) rNames
            ) acceptRules

          (* Apply accept visibilities to usedPkg components *)
          val accNamedTpls =
            List.map (fn TemplateDecl t =>
              let val v' =
                case #name t of
                  SOME q => computeAcceptedVis ("template", q, NONE, #visibility t, "template " ^ XmlName.qualifiedName q)
                | NONE => #visibility t
              in
                TemplateDecl {
                  name = #name t, matchPat = #matchPat t, priority = #priority t, modes = #modes t,
                  params = #params t, asType = #asType t, body = #body t, visibility = v',
                  importPrec = #importPrec t, declOrder = #declOrder t, ownerPkg = #ownerPkg t, original = #original t
                }
              end) (#namedTemplates usedPkg)

          val accFuncs =
            List.map (fn FunctionDecl f =>
              let val v' = computeAcceptedVis ("function", #name f, SOME (#arity f), #visibility f,
                             "function " ^ XmlName.qualifiedName (#name f) ^ "#" ^ Int.toString (#arity f))
              in
                FunctionDecl {
                  name = #name f, arity = #arity f, params = #params f, asType = #asType f,
                  body = #body f, visibility = v', cache = #cache f,
                  importPrec = #importPrec f, declOrder = #declOrder f, ownerPkg = #ownerPkg f, original = #original f
                }
              end) (#functions usedPkg)

          val accGlobals =
            List.map (fn GlobalVarDecl g =>
              let val v' = computeAcceptedVis ("variable", #name g, NONE, #visibility g,
                             "variable " ^ XmlName.qualifiedName (#name g))
              in
                GlobalVarDecl {
                  name = #name g, select = #select g, body = #body g, asType = #asType g,
                  valSpec = #valSpec g,
                  isParam = #isParam g, required = #required g, static = #static g, staticValue = #staticValue g,
                  visibility = v', importPrec = #importPrec g, declOrder = #declOrder g,
                  ownerPkg = #ownerPkg g, original = #original g
                }
              end) (#globals usedPkg)

          val accAttrSets =
            List.map (fn AttrSetDecl a =>
              let val v' = computeAcceptedVis ("attribute-set", #name a, NONE, #visibility a,
                             "attribute-set " ^ XmlName.qualifiedName (#name a))
              in
                AttrSetDecl {
                  name = #name a, useSets = #useSets a, body = #body a, visibility = v',
                  importPrec = #importPrec a, declOrder = #declOrder a, ownerPkg = #ownerPkg a, original = #original a
                }
              end) (#attrSets usedPkg)

          val accModes =
            List.map (fn m =>
              let val v' = computeAcceptedVis ("mode", #name m, NONE, #visibility m,
                             "mode " ^ XmlName.qualifiedName (#name m))
              in
                {name = #name m, onNoMatch = #onNoMatch m, onMultipleMatch = #onMultipleMatch m,
                 warningOnNoMatch = #warningOnNoMatch m, streamable = #streamable m,
                 visibility = v', importPrec = #importPrec m, ownerPkg = #ownerPkg m}
              end) (#modes usedPkg)

          (* Compile overrides with default visibility public (unless explicitly specified) *)
          val (_, ovBagRaw) =
            List.foldl (fn ((envO, oEl, oAttrs), (e, b)) =>
              let
                val envOv : compile_env = {
                  nsMap = #nsMap envO, defaultNs = #defaultNs envO, xpathDefaultNs = #xpathDefaultNs envO,
                  expandText = #expandText envO, defaultMode = #defaultMode envO, defaultCollation = #defaultCollation envO,
                  excludeUris = #excludeUris envO, excludeAll = #excludeAll envO, nsAliases = #nsAliases envO,
                  preserveSpace = #preserveSpace envO, baseUri = #baseUri envO, staticVars = #staticVars envO,
                  inPackage = false, pkgId = #pkgId envO, importPrec = #importPrec envO, allowEvaluate = #allowEvaluate envO
                }
              in
                compileSingleDecl (envOv, oEl, oAttrs, prec, b)
              end
            ) (env, emptyBag) (List.rev (!overrideElems))
          val ovBag = revBag ovBagRaw

          fun applyTemplateOverrides (baseList, ovList) =
            let
              fun findOrig q =
                List.find (fn TemplateDecl t =>
                  case #name t of SOME q' => XmlName.equalExpanded (q', q) | NONE => false) baseList
              val linkedOvs =
                List.map (fn TemplateDecl ov =>
                  let
                    val q = case #name ov of SOME q => q | NONE => fail ("XTSE3058", "xsl:override template must have a 'name'", NONE)
                  in
                    case findOrig q of
                      NONE => fail ("XTSE3058", "Cannot override non-existent template '" ^ XmlName.qualifiedName q ^ "'", NONE)
                    | SOME (orig as TemplateDecl origRec) =>
                        (case #visibility origRec of
                           VisFinal => fail ("XTSE3060", "Cannot override final template '" ^ XmlName.qualifiedName q ^ "'", NONE)
                         | VisPrivate => fail ("XTSE3058", "Cannot override private template '" ^ XmlName.qualifiedName q ^ "'", NONE)
                         | VisHidden => fail ("XTSE3058", "Cannot override hidden template '" ^ XmlName.qualifiedName q ^ "'", NONE)
                         | _ =>
                             TemplateDecl {
                               name = #name ov, matchPat = #matchPat ov, priority = #priority ov, modes = #modes ov,
                               params = #params ov, asType = #asType ov, body = #body ov, visibility = #visibility ov,
                               importPrec = prec, declOrder = #declOrder ov, ownerPkg = #pkgId env,
                               original = SOME orig
                             })
                  end) ovList
              val remainingBase =
                List.filter (fn TemplateDecl t =>
                  case #name t of
                    NONE => true
                  | SOME q =>
                      not (List.exists (fn TemplateDecl ov =>
                        case #name ov of SOME q' => XmlName.equalExpanded (q', q) | NONE => false) linkedOvs)
                ) baseList
            in
              remainingBase @ linkedOvs
            end

          fun applyFuncOverrides (baseList, ovList) =
            let
              fun findOrig (q, ar) =
                List.find (fn FunctionDecl f => #arity f = ar andalso XmlName.equalExpanded (#name f, q)) baseList
              val linkedOvs =
                List.map (fn FunctionDecl ov =>
                  case findOrig (#name ov, #arity ov) of
                    NONE => fail ("XTSE3058", "Cannot override non-existent function '" ^ XmlName.qualifiedName (#name ov) ^ "#" ^ Int.toString (#arity ov) ^ "'", NONE)
                  | SOME (orig as FunctionDecl origRec) =>
                      (case #visibility origRec of
                         VisFinal => fail ("XTSE3060", "Cannot override final function '" ^ XmlName.qualifiedName (#name ov) ^ "'", NONE)
                       | VisPrivate => fail ("XTSE3058", "Cannot override private function '" ^ XmlName.qualifiedName (#name ov) ^ "'", NONE)
                       | VisHidden => fail ("XTSE3058", "Cannot override hidden function '" ^ XmlName.qualifiedName (#name ov) ^ "'", NONE)
                       | _ =>
                           FunctionDecl {
                             name = #name ov, arity = #arity ov, params = #params ov, asType = #asType ov,
                             body = #body ov, visibility = #visibility ov, cache = #cache ov,
                             importPrec = prec, declOrder = #declOrder ov, ownerPkg = #pkgId env,
                             original = SOME orig
                           })
                ) ovList
              val remainingBase =
                List.filter (fn FunctionDecl f =>
                  not (List.exists (fn FunctionDecl ov => #arity ov = #arity f andalso XmlName.equalExpanded (#name ov, #name f)) linkedOvs)
                ) baseList
            in
              remainingBase @ linkedOvs
            end

          fun applyGlobalOverrides (baseList, ovList) =
            let
              fun findOrig q =
                List.find (fn GlobalVarDecl g => XmlName.equalExpanded (#name g, q)) baseList
              val linkedOvs =
                List.map (fn GlobalVarDecl ov =>
                  case findOrig (#name ov) of
                    NONE => fail ("XTSE3058", "Cannot override non-existent variable '" ^ XmlName.qualifiedName (#name ov) ^ "'", NONE)
                  | SOME (orig as GlobalVarDecl origRec) =>
                      (case #visibility origRec of
                         VisFinal => fail ("XTSE3060", "Cannot override final variable '" ^ XmlName.qualifiedName (#name ov) ^ "'", NONE)
                       | VisPrivate => fail ("XTSE3058", "Cannot override private variable '" ^ XmlName.qualifiedName (#name ov) ^ "'", NONE)
                       | VisHidden => fail ("XTSE3058", "Cannot override hidden variable '" ^ XmlName.qualifiedName (#name ov) ^ "'", NONE)
                       | _ =>
                           GlobalVarDecl {
                             name = #name ov, select = #select ov, body = #body ov, asType = #asType ov,
                             valSpec = #valSpec ov,
                             isParam = #isParam ov, required = #required ov, static = #static ov,
                             staticValue = #staticValue ov, visibility = #visibility ov,
                             importPrec = prec, declOrder = #declOrder ov, ownerPkg = #pkgId env,
                             original = SOME orig
                           })
                ) ovList
              val remainingBase =
                List.filter (fn GlobalVarDecl g =>
                  not (List.exists (fn GlobalVarDecl ov => XmlName.equalExpanded (#name ov, #name g)) linkedOvs)
                ) baseList
            in
              remainingBase @ linkedOvs
            end

          fun applyAttrSetOverrides (baseList, ovList) =
            let
              fun findOrig q =
                List.find (fn AttrSetDecl a => XmlName.equalExpanded (#name a, q)) baseList
              val linkedOvs =
                List.map (fn AttrSetDecl ov =>
                  case findOrig (#name ov) of
                    NONE => fail ("XTSE3058", "Cannot override non-existent attribute-set '" ^ XmlName.qualifiedName (#name ov) ^ "'", NONE)
                  | SOME (orig as AttrSetDecl origRec) =>
                      (case #visibility origRec of
                         VisFinal => fail ("XTSE3060", "Cannot override final attribute-set '" ^ XmlName.qualifiedName (#name ov) ^ "'", NONE)
                       | VisPrivate => fail ("XTSE3058", "Cannot override private attribute-set '" ^ XmlName.qualifiedName (#name ov) ^ "'", NONE)
                       | VisHidden => fail ("XTSE3058", "Cannot override hidden attribute-set '" ^ XmlName.qualifiedName (#name ov) ^ "'", NONE)
                       | _ =>
                           AttrSetDecl {
                             name = #name ov, useSets = #useSets ov, body = #body ov, visibility = #visibility ov,
                             importPrec = prec, declOrder = #declOrder ov, ownerPkg = #pkgId env,
                             original = SOME orig
                           })
                ) ovList
              val remainingBase =
                List.filter (fn AttrSetDecl a =>
                  not (List.exists (fn AttrSetDecl ov => XmlName.equalExpanded (#name ov, #name a)) linkedOvs)
                ) baseList
            in
              remainingBase @ linkedOvs
            end
        in
          revBag {
            templates = #templates usedPkg @ #templates ovBag,
            namedTemplates = applyTemplateOverrides (accNamedTpls, #namedTemplates ovBag),
            functions = applyFuncOverrides (accFuncs, #functions ovBag),
            globals = applyGlobalOverrides (accGlobals, #globals ovBag),
            modes = accModes @ #modes ovBag,
            keys = #keys usedPkg @ #keys ovBag,
            accumulators = #accumulators usedPkg @ #accumulators ovBag,
            outputs = #outputs usedPkg,
            charMaps = #charMaps usedPkg,
            stripRules = #stripRules usedPkg,
            attrSets = applyAttrSetOverrides (accAttrSets, #attrSets ovBag)
          }
        end

      and compileModuleDoc (modDoc : Xml.document,
                            parentEnvOpt : compile_env option,
                            fixedPrecOpt : int option,
                            importStack : string list,
                            includeStack : string list) : compile_env * decl_bag * string * string =
        let
          val root = #root modDoc
          val modBaseUri =
            case #baseUri modDoc of
              SOME s => (SOME (Uri.parse (Uri.Rfc3987, s)) handle Uri.InvalidUri _ => NONE)
            | NONE => (case parentEnvOpt of SOME e => #baseUri e | NONE => NONE)

          val baseEnv : compile_env =
            case parentEnvOpt of
              SOME pe => {
                nsMap = [],
                defaultNs = NONE,
                xpathDefaultNs = NONE,
                expandText = false,
                defaultMode = modeUnnamed,
                defaultCollation = "http://www.w3.org/2005/xpath-functions/collation/codepoint",
                excludeUris = [],
                excludeAll = false,
                nsAliases = [],
                preserveSpace = false,
                baseUri = modBaseUri,
                staticVars = #staticVars pe,
                inPackage = #inPackage pe,
                pkgId = #pkgId pe,
                importPrec = #importPrec pe,
                allowEvaluate = #allowEvaluate pe
              }
            | NONE => {
                nsMap = [],
                defaultNs = NONE,
                xpathDefaultNs = NONE,
                expandText = false,
                defaultMode = modeUnnamed,
                defaultCollation = "http://www.w3.org/2005/xpath-functions/collation/codepoint",
                excludeUris = [],
                excludeAll = false,
                nsAliases = [],
                preserveSpace = false,
                baseUri = modBaseUri,
                staticVars = [],
                inPackage = false,
                pkgId = "#top",
                importPrec = 0,
                allowEvaluate = #allowEvaluate cfg
              }
        in
          (* Check for simplified literal result element stylesheet *)
          if not (isAnyXslElem root) then
            (case getNsAttr (#attributes root, xslNs, "version") of
               NONE => fail ("XTSE0150", "Document element is neither xsl:stylesheet/transform/package nor a simplified stylesheet with xsl:version", NONE)
             | SOME _ =>
                 let
                   val prec = Option.getOpt (fixedPrecOpt, nextPrec ())
                   val body = compileSeqCtor (baseEnv, [Xml.Element root])
                   val tpl = TemplateDecl {
                     name = NONE,
                     matchPat = SOME (PatPath {root = PatRootDoc, steps = []}),
                     priority = ~0.5,
                     modes = [modeUnnamed],
                     params = [],
                     asType = NONE,
                     body = body,
                     visibility = VisPublic,
                     importPrec = prec,
                     declOrder = nextOrder (),
                     ownerPkg = #pkgId baseEnv,
                     original = NONE
                   }
                 in
                   (baseEnv, {
                     templates = [tpl], namedTemplates = [], functions = [], globals = [],
                     modes = [], keys = [], accumulators = [], outputs = [], charMaps = [],
                     stripRules = [], attrSets = []
                   }, "", "1")
                 end)
          else
            let
              val rootLocal = #localName (#name root)
              val isPkgRoot = rootLocal = "package"
              val () =
                if rootLocal <> "stylesheet" andalso rootLocal <> "transform" andalso rootLocal <> "package" then
                  fail ("XTSE0150", "Invalid root XSLT element 'xsl:" ^ rootLocal ^ "'", NONE)
                else ()
              val (envPre, rootAttrs) =
                case preprocessElement (baseEnv, root) of
                  NONE => fail ("XTSE0150", "Root stylesheet element excluded by use-when", NONE)
                | SOME p => p

              val pkgName = Option.getOpt (Option.map trim (getAttr (rootAttrs, "name")), "")
              val pkgVer = Option.getOpt (Option.map trim (getAttr (rootAttrs, "package-version")), "1")
              val () =
                case getAttr (rootAttrs, "default-validation") of
                  SOME s => defaultValRef := parseValidationAttr (s, NONE)
                | NONE => ()
              val pkgId =
                if isPkgRoot then
                  (if pkgName = "" then "#pkg@" ^ pkgVer else pkgName ^ "@" ^ pkgVer)
                else #pkgId envPre

              val env0 : compile_env = {
                nsMap = #nsMap envPre,
                defaultNs = #defaultNs envPre,
                xpathDefaultNs = #xpathDefaultNs envPre,
                expandText = #expandText envPre,
                defaultMode = #defaultMode envPre,
                defaultCollation = #defaultCollation envPre,
                excludeUris = #excludeUris envPre,
                excludeAll = #excludeAll envPre,
                nsAliases = #nsAliases envPre,
                preserveSpace = #preserveSpace envPre,
                baseUri = #baseUri envPre,
                staticVars = #staticVars envPre,
                inPackage = isPkgRoot orelse #inPackage envPre,
                pkgId = pkgId,
                importPrec = #importPrec envPre,
                allowEvaluate = #allowEvaluate envPre
              }

              (* Partition children: preprocess sequentially to collect static vars, imports, includes, use-packages, and declarations *)
              fun resolveDoc (curEnv : compile_env, href : string, isImport : bool) : Xml.document * string =
                let
                  val u = resolveUriRelative (#baseUri curEnv, href, NONE)
                  val uStr = Uri.toString u
                  val inStack =
                    List.exists (fn s => s = uStr) importStack orelse
                    List.exists (fn s => s = uStr) includeStack
                  val () =
                    if inStack then
                      if isImport then fail ("XTSE0210", "Circular xsl:import of '" ^ uStr ^ "'", NONE)
                      else fail ("XTSE0180", "Circular xsl:include of '" ^ uStr ^ "'", NONE)
                    else if List.length importStack + List.length includeStack >= 64 then
                      fail ("XTSE0165", "Maximum xsl:import/xsl:include nesting depth (64) exceeded", NONE)
                    else ()
                in
                  case #importResolver cfg of
                    NONE => fail ("XTSE0165", "Cannot resolve " ^ (if isImport then "xsl:import" else "xsl:include") ^ " href='" ^ href ^ "' (no import resolver)", NONE)
                  | SOME resolver =>
                      (case resolver u of
                         SOME d => (d, uStr)
                       | NONE => fail ("XTSE0165", "Import resolver did not find '" ^ uStr ^ "'", NONE))
                end

              (* Pass 1: handle imports first (lowest precedence, post-order), while gathering non-import children *)
              fun collectImports ([], curEnv, impBag, restChildren) = (curEnv, impBag, List.rev restChildren)
                | collectImports (node :: ns, curEnv, impBag, restChildren) =
                    case node of
                      Xml.Element el =>
                        if isXslElem (el, "import") then
                          (case preprocessElement (curEnv, el) of
                             NONE => collectImports (ns, curEnv, impBag, restChildren)
                           | SOME (envI, iAttrs) =>
                               let
                                 val href = case getAttr (iAttrs, "href") of SOME s => s | NONE => fail ("XTSE0010", "xsl:import requires 'href'", NONE)
                                 val (impDoc, uStr) = resolveDoc (envI, href, true)
                                 val (envAfter, subBag, _, _) =
                                   compileModuleDoc (impDoc, SOME envI, NONE, uStr :: importStack, includeStack)
                                 val curEnv' : compile_env = {
                                   nsMap = #nsMap curEnv, defaultNs = #defaultNs curEnv, xpathDefaultNs = #xpathDefaultNs curEnv,
                                   expandText = #expandText curEnv, defaultMode = #defaultMode curEnv, defaultCollation = #defaultCollation curEnv,
                                   excludeUris = #excludeUris curEnv, excludeAll = #excludeAll curEnv, nsAliases = #nsAliases curEnv,
                                   preserveSpace = #preserveSpace curEnv, baseUri = #baseUri curEnv, staticVars = #staticVars envAfter,
                                   inPackage = #inPackage curEnv, pkgId = #pkgId curEnv, importPrec = #importPrec curEnv, allowEvaluate = #allowEvaluate curEnv
                                 }
                               in
                                 collectImports (ns, curEnv', mergeBags (impBag, subBag), restChildren)
                               end)
                        else if isXslElem (el, "param") orelse isXslElem (el, "variable") then
                          (* Static params/vars before imports can feed _href on xsl:import *)
                          (case preprocessElement (curEnv, el) of
                             NONE => collectImports (ns, curEnv, impBag, restChildren)
                           | SOME (envV, vAttrs) =>
                               let
                                 val isStatic =
                                   case getAttr (vAttrs, "static") of
                                     SOME s => parseBoolAttr ("static", s, NONE)
                                   | NONE => false
                               in
                                 if isStatic then
                                   let
                                     val isP = isXslElem (el, "param")
                                     val nm = resolveQName (#nsMap envV, NONE, false,
                                                case getAttr (vAttrs, "name") of SOME s => s | NONE => fail ("XTSE0010", "Missing name", NONE), NONE)
                                     val v = evalStaticVal (envV, vAttrs, #children el, nm, isP)
                                     val svs = (nm, v) :: List.filter (fn (q, _) => not (XmlName.equalExpanded (q, nm))) (#staticVars curEnv)
                                     val curEnv' : compile_env = {
                                       nsMap = #nsMap curEnv, defaultNs = #defaultNs curEnv, xpathDefaultNs = #xpathDefaultNs curEnv,
                                       expandText = #expandText curEnv, defaultMode = #defaultMode curEnv, defaultCollation = #defaultCollation curEnv,
                                       excludeUris = #excludeUris curEnv, excludeAll = #excludeAll curEnv, nsAliases = #nsAliases curEnv,
                                       preserveSpace = #preserveSpace curEnv, baseUri = #baseUri curEnv, staticVars = svs,
                                       inPackage = #inPackage curEnv, pkgId = #pkgId curEnv, importPrec = #importPrec curEnv, allowEvaluate = #allowEvaluate curEnv
                                     }
                                   in
                                     collectImports (ns, curEnv', impBag, node :: restChildren)
                                   end
                                 else
                                   collectImports (ns, curEnv, impBag, node :: restChildren)
                               end)
                        else
                          collectImports (ns, curEnv, impBag, node :: restChildren)
                    | _ => collectImports (ns, curEnv, impBag, restChildren)

              val (env1, importedBag, remainingChildren) = collectImports (#children root, env0, emptyBag, [])

              (* Current module's import precedence (strictly higher than all its imports!) *)
              val myPrec = Option.getOpt (fixedPrecOpt, nextPrec ())

              (* Pass 2: compile includes, use-package, and local declarations at myPrec *)
              fun processChildren ([], curEnv, pkgBag, localBag) = (curEnv, pkgBag, localBag)
                | processChildren (node :: ns, curEnv, pkgBag, localBag) =
                    case node of
                      Xml.Element el =>
                        if not (isAnyXslElem el) then
                          (* Non-XSLT top-level data elements in non-null namespace are ignored per spec *)
                          (case #uri (#name el) of
                             NONE => fail ("XTSE0130", "Top-level element '" ^ #localName (#name el) ^ "' must be in a namespace", NONE)
                           | SOME _ => processChildren (ns, curEnv, pkgBag, localBag))
                        else
                          (case preprocessElement (curEnv, el) of
                             NONE => processChildren (ns, curEnv, pkgBag, localBag)
                           | SOME (envC, cAttrs) =>
                               if isXslElem (el, "include") then
                                 let
                                   val href = case getAttr (cAttrs, "href") of SOME s => s | NONE => fail ("XTSE0010", "xsl:include requires 'href'", NONE)
                                   val (incDoc, uStr) = resolveDoc (envC, href, false)
                                   val (envAfter, incBag, _, _) =
                                     compileModuleDoc (incDoc, SOME envC, SOME myPrec, importStack, uStr :: includeStack)
                                   val curEnv' : compile_env = {
                                     nsMap = #nsMap curEnv, defaultNs = #defaultNs curEnv, xpathDefaultNs = #xpathDefaultNs curEnv,
                                     expandText = #expandText curEnv, defaultMode = #defaultMode curEnv, defaultCollation = #defaultCollation curEnv,
                                     excludeUris = #excludeUris curEnv, excludeAll = #excludeAll curEnv, nsAliases = #nsAliases curEnv,
                                     preserveSpace = #preserveSpace curEnv, baseUri = #baseUri curEnv, staticVars = #staticVars envAfter,
                                     inPackage = #inPackage curEnv, pkgId = #pkgId curEnv, importPrec = #importPrec curEnv, allowEvaluate = #allowEvaluate curEnv
                                   }
                                 in
                                   processChildren (ns, curEnv', pkgBag, mergeBags (localBag, incBag))
                                 end
                               else if isXslElem (el, "use-package") then
                                 let val uBag = compileUsePackage (envC, cAttrs, #children el, myPrec)
                                 in
                                   (* Check cross-package name conflicts on non-hidden exposed components *)
                                   let
                                     fun checkDup (label, existsDup) =
                                       if existsDup then fail ("XTSE3050", "Conflicting " ^ label ^ " from multiple xsl:use-package declarations", NONE)
                                       else ()
                                     val () =
                                       List.app (fn TemplateDecl t =>
                                         if isExposedVis (#visibility t) then
                                           case #name t of
                                             SOME q =>
                                               checkDup ("template " ^ XmlName.qualifiedName q,
                                                 List.exists (fn TemplateDecl t2 =>
                                                   isExposedVis (#visibility t2) andalso
                                                   (case #name t2 of SOME q2 => XmlName.equalExpanded (q2, q) | NONE => false))
                                                   (#namedTemplates pkgBag))
                                           | NONE => ()
                                         else ()
                                       ) (#namedTemplates uBag)
                                     val () =
                                       List.app (fn FunctionDecl f =>
                                         if isExposedVis (#visibility f) then
                                           checkDup ("function " ^ XmlName.qualifiedName (#name f) ^ "#" ^ Int.toString (#arity f),
                                             List.exists (fn FunctionDecl f2 =>
                                               isExposedVis (#visibility f2) andalso
                                               #arity f2 = #arity f andalso XmlName.equalExpanded (#name f2, #name f))
                                               (#functions pkgBag))
                                         else ()
                                       ) (#functions uBag)
                                   in
                                     processChildren (ns, curEnv, mergeBags (pkgBag, uBag), localBag)
                                   end
                                 end
                               else
                                 let
                                   val (envAfter, localBag') = compileSingleDecl (envC, el, cAttrs, myPrec, localBag)
                                   val curEnv' : compile_env = {
                                     nsMap = #nsMap curEnv, defaultNs = #defaultNs curEnv, xpathDefaultNs = #xpathDefaultNs curEnv,
                                     expandText = #expandText curEnv, defaultMode = #defaultMode curEnv, defaultCollation = #defaultCollation curEnv,
                                     excludeUris = #excludeUris curEnv, excludeAll = #excludeAll curEnv, nsAliases = #nsAliases envAfter,
                                     preserveSpace = #preserveSpace curEnv, baseUri = #baseUri curEnv, staticVars = #staticVars envAfter,
                                     inPackage = #inPackage curEnv, pkgId = #pkgId curEnv, importPrec = #importPrec curEnv, allowEvaluate = #allowEvaluate curEnv
                                   }
                                 in
                                   processChildren (ns, curEnv', pkgBag, localBag')
                                 end)
                    | _ => processChildren (ns, curEnv, pkgBag, localBag)

              val (finalEnv, usedPkgBag, localBag) = processChildren (remainingChildren, env1, emptyBag, emptyBag)

              (* Check conflicts between local declarations and exposed components from used packages *)
              val () =
                List.app (fn TemplateDecl lt =>
                  case #name lt of
                    SOME q =>
                      if List.exists (fn TemplateDecl pt =>
                           isExposedVis (#visibility pt) andalso
                           #ownerPkg pt <> #pkgId finalEnv andalso
                           (case #name pt of SOME pq => XmlName.equalExpanded (pq, q) | NONE => false))
                           (#namedTemplates usedPkgBag)
                      then fail ("XTSE3050", "Local template '" ^ XmlName.qualifiedName q ^ "' conflicts with component from xsl:use-package (use xsl:override or xsl:accept visibility='hidden')", NONE)
                      else ()
                  | NONE => ()
                ) (#namedTemplates localBag)

              val () =
                List.app (fn FunctionDecl lf =>
                  if List.exists (fn FunctionDecl pf =>
                       isExposedVis (#visibility pf) andalso
                       #ownerPkg pf <> #pkgId finalEnv andalso
                       #arity pf = #arity lf andalso XmlName.equalExpanded (#name pf, #name lf))
                       (#functions usedPkgBag)
                  then fail ("XTSE3050", "Local function '" ^ XmlName.qualifiedName (#name lf) ^ "#" ^ Int.toString (#arity lf) ^ "' conflicts with component from xsl:use-package (use xsl:override)", NONE)
                  else ()
                ) (#functions localBag)

              val fullBag = mergeBags (importedBag, mergeBags (usedPkgBag, localBag))
            in
              (finalEnv, fullBag, pkgName, pkgVer)
            end
        end

      val rootInitStack =
        case #baseUri doc of
          SOME s => [Uri.toString (Uri.parse (Uri.Rfc3987, s)) handle Uri.InvalidUri _ => s]
        | NONE => []
      val (finalEnv, rawBag, pkgName, pkgVer) = compileModuleDoc (doc, NONE, NONE, rootInitStack, [])
      val bag = revBag rawBag

      (* Compile-time cycle detection for xsl:attribute-set (XTSE0720) and xsl:character-map (XTSE1600) *)
      val () =
        let
          fun isOriginalQ (q : XmlName.qname) = #uri q = SOME xslNs andalso #localName q = "original"
          val attrSets = #attrSets bag
          fun sameKey ((p1 : string, q1 : XmlName.qname), (p2 : string, q2 : XmlName.qname)) =
            p1 = p2 andalso XmlName.equalExpanded (q1, q2)
          fun visibleTargets (pkg : string, refQ : XmlName.qname) : (string * XmlName.qname) list =
            if isOriginalQ refQ then []
            else
              List.mapPartial (fn AttrSetDecl b =>
                if XmlName.equalExpanded (#name b, refQ) andalso
                   (#ownerPkg b = pkg orelse (#visibility b <> VisPrivate andalso #visibility b <> VisHidden)) then
                  SOME (#ownerPkg b, #name b)
                else NONE) attrSets
          fun depsOf (pkg, q) =
            List.concat (List.mapPartial (fn AttrSetDecl a =>
              if #ownerPkg a = pkg andalso XmlName.equalExpanded (#name a, q) then
                SOME (List.concat (List.map (fn rq => visibleTargets (pkg, rq)) (#useSets a)))
              else NONE) attrSets)
          val doneRef = ref ([] : (string * XmlName.qname) list)
          fun dfsAttr (stack, node as (_, q)) =
            if List.exists (fn x => sameKey (x, node)) stack then
              fail ("XTSE0720", "Circular reference in xsl:attribute-set '" ^ XmlName.qualifiedName q ^ "'", NONE)
            else if List.exists (fn x => sameKey (x, node)) (!doneRef) then ()
            else
              (List.app (fn nxt => dfsAttr (node :: stack, nxt)) (depsOf node);
               doneRef := node :: !doneRef)
        in
          List.app (fn AttrSetDecl a => dfsAttr ([], (#ownerPkg a, #name a))) attrSets
        end

      val () =
        let
          val charMaps = #charMaps bag
          fun depsOf (q : XmlName.qname) : XmlName.qname list =
            List.concat (List.mapPartial (fn cm =>
              if XmlName.equalExpanded (#name cm, q) then SOME (#useMaps cm) else NONE) charMaps)
          val doneRef = ref ([] : XmlName.qname list)
          fun dfsCm (stack, q) =
            if List.exists (fn x => XmlName.equalExpanded (x, q)) stack then
              fail ("XTSE1600", "Circular reference in xsl:character-map '" ^ XmlName.qualifiedName q ^ "'", NONE)
            else if List.exists (fn x => XmlName.equalExpanded (x, q)) (!doneRef) then ()
            else
              (List.app (fn nxt => dfsCm (q :: stack, nxt)) (depsOf q);
               doneRef := q :: !doneRef)
        in
          List.app (fn cm => dfsCm ([], #name cm)) charMaps
        end

      (* If compiling a runnable top-level stylesheet, ensure no visible abstract components remain un-overridden *)
      val () =
        if isTopStylesheet then
          let
            val () =
              List.app (fn TemplateDecl t =>
                if #visibility t = VisAbstract then
                  fail ("XTSE3080", "Unimplemented abstract template '" ^
                    (case #name t of SOME q => XmlName.qualifiedName q | NONE => "") ^ "'", NONE)
                else ()
              ) (#namedTemplates bag)
            val () =
              List.app (fn FunctionDecl f =>
                if #visibility f = VisAbstract then
                  fail ("XTSE3080", "Unimplemented abstract function '" ^
                    XmlName.qualifiedName (#name f) ^ "#" ^ Int.toString (#arity f) ^ "'", NONE)
                else ()
              ) (#functions bag)
            val () =
              List.app (fn GlobalVarDecl g =>
                if #visibility g = VisAbstract then
                  fail ("XTSE3080", "Unimplemented abstract variable '$" ^
                    XmlName.qualifiedName (#name g) ^ "'", NONE)
                else ()
              ) (#globals bag)
          in () end
        else ()
      val compiledImportSchemas =
        if null (!schemaDocsRef) then []
        else
          let
            val xsdCfg =
              case #importResolver cfg of
                SOME r => Xsd.withSchemaResolver r Xsd.defaultConfig
              | NONE => Xsd.defaultConfig
            val s = Xsd.compileDocuments xsdCfg (List.rev (!schemaDocsRef))
              handle Xsd.SchemaError {code, message, span} =>
                fail ("XTSE0220", "Invalid imported schema [" ^ code ^ "]: " ^ message, span)
          in
            [s]
          end

      val allSchemas = compiledImportSchemas @ #schemas cfg @ !usedSchemasRef

      val compiledPkg : compiled_package = {
        pkgId = #pkgId finalEnv,
        name = pkgName,
        packageVersion = pkgVer,
        defaultMode = #defaultMode finalEnv,
        defaultValidation = !defaultValRef,
        schemas = allSchemas,
        nsMap = #nsMap finalEnv,
        templates = #templates bag,
        namedTemplates = #namedTemplates bag,
        functions = #functions bag,
        globals = #globals bag,
        modes = #modes bag,
        keys = #keys bag,
        accumulators = #accumulators bag,
        outputs = #outputs bag,
        charMaps = #charMaps bag,
        stripRules = #stripRules bag,
        attrSets = #attrSets bag,
        allowEvaluate = #allowEvaluate cfg,
        baseUri = #baseUri finalEnv
      }

      (* Section 19 static posture/sweep streamability verification (XTSE3430) *)
      val () = XsltStreamability.checkStylesheet compiledPkg
    in
      compiledPkg
    end

  fun compilePackage (cfg : compile_config, doc : Xml.document) : compiled_package =
    compileModuleCore (cfg, doc, false)

  fun compileStylesheet (cfg : compile_config, doc : Xml.document) : compiled_stylesheet =
    compileModuleCore (cfg, doc, true)
end
