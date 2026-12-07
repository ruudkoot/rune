(* XQuery 3.1 evaluator, library module loader, serialization parameter
   extractor, Update 3.0 runtime, and Full Text 3.0 runtime
   (docs/plans/lib/xml-part2.md, M8-M9). *)

structure XQueryEval =
struct
  open XQueryAst

  type config = {
    enableUpdate : bool,
    enableFullText : bool,
    linguistic : XQueryFullText.ft_linguistic,
    schema : Xsd.schema option,
    moduleResolver : (string * Uri.t list -> string option) option,
    extraNamespaces : (string * string) list,
    baseUri : Uri.t option,
    defaultCollation : string option
  }

  val defaultConfig : config = {
    enableUpdate = false,
    enableFullText = false,
    linguistic = XQueryFullText.defaultLinguistic,
    schema = NONE,
    moduleResolver = NONE,
    extraNamespaces = [],
    baseUri = NONE,
    defaultCollation = NONE
  }

  type prolog_settings = {
    defaultElemNs : string option,
    defaultFuncNs : string,
    namespaces : (string * string) list,
    boundarySpace : boundary_space,
    defaultCollation : string,
    baseUri : Uri.t option,
    construction : construction_mode,
    ordering : ordering_mode,
    emptyOrder : empty_order,
    copyNs : copy_ns_mode
  }

  type compiled_query = {
    module : query_module,
    config : config,
    importedModules : (string * query_module) list,
    serialization : XdmSerialize.params,
    settings : prolog_settings,
    isUpdatingQuery : bool
  }

  type eval_result = {
    value : Xdm.seq,
    updates : XQueryUpdate.pul option
  }

  (* ---- Helpers ---- *)

  fun mkInt iv = XdmAtomic.mkAtomic (XdmAtomic.Integer, XdmAtomic.AInteger iv)
  fun mkIntFromInt n = mkInt (IntInf.fromInt n)
  fun mkDec d = XdmAtomic.mkAtomic (XdmAtomic.Decimal, XdmAtomic.ADecimal d)
  fun mkFlt f = XdmAtomic.mkAtomic (XdmAtomic.Float, XdmAtomic.AFloat f)
  fun mkDbl r = XdmAtomic.mkAtomic (XdmAtomic.Double, XdmAtomic.ADouble r)
  fun mkBool b = XdmAtomic.mkAtomic (XdmAtomic.Boolean, XdmAtomic.ABool b)
  fun mkStr s = XdmAtomic.mkAtomic (XdmAtomic.String, XdmAtomic.AString s)
  fun mkQName q = XdmAtomic.mkAtomic (XdmAtomic.QName, XdmAtomic.AQName q)

  fun seqAtomic a = Xdm.singleton (Xdm.Atomic a)
  fun seqInt iv = seqAtomic (mkInt iv)
  fun seqBool b = seqAtomic (mkBool b)
  fun seqStr s = seqAtomic (mkStr s)
  fun seqDbl r = seqAtomic (mkDbl r)

  fun isNumericAtomic (a : XdmAtomic.atomic) : bool =
    case #value a of
      XdmAtomic.AInteger _ => true
    | XdmAtomic.ADecimal _ => true
    | XdmAtomic.AFloat _ => true
    | XdmAtomic.ADouble _ => true
    | _ => false

  fun isNaNAtomic (a : XdmAtomic.atomic) : bool =
    case #value a of
      XdmAtomic.ADouble r => Real.isNan r
    | XdmAtomic.AFloat f => Real32.isNan f
    | _ => false

  fun parseBoolOpt (s : string) : bool =
    case String.map Char.toLower s of
      "yes" => true | "true" => true | "1" => true
    | "no" => false | "false" => false | "0" => false
    | _ => fail ("SEPM0016", "Invalid boolean serialization option '" ^ s ^ "'", NONE)

  fun parseMethodOpt (s : string) : XdmSerialize.method =
    case String.map Char.toLower s of
      "xml" => XdmSerialize.Xml
    | "xhtml" => XdmSerialize.Xhtml
    | "html" => XdmSerialize.Html
    | "text" => XdmSerialize.Text
    | "json" => XdmSerialize.Json
    | "adaptive" => XdmSerialize.Adaptive
    | _ => fail ("SEPM0016", "Unknown serialization method '" ^ s ^ "'", NONE)

  fun extractSerializationParams (prolog : prolog_decl list) : XdmSerialize.params =
    let
      val pubRef = ref (NONE : string option)
      val sysRef = ref (NONE : string option)
      fun applyOpt (DeclOption {name, value}, p) =
            if #uri name <> SOME outputNs then p
            else
              (case #localName name of
                 "method" => XdmSerialize.withMethod (parseMethodOpt value) p
               | "version" => XdmSerialize.withVersion value p
               | "html-version" => XdmSerialize.withHtmlVersion value p
               | "encoding" =>
                   (case Encoding.fromName value of
                      SOME enc => XdmSerialize.withEncoding enc p
                    | NONE => fail ("SESU0007", "Unsupported serialization encoding '" ^ value ^ "'", NONE))
               | "indent" => XdmSerialize.withIndent (parseBoolOpt value) p
               | "omit-xml-declaration" => XdmSerialize.withOmitXmlDecl (parseBoolOpt value) p
               | "standalone" =>
                   (case String.map Char.toLower value of
                      "omit" => XdmSerialize.withStandalone NONE p
                    | _ => XdmSerialize.withStandalone (SOME (parseBoolOpt value)) p)
               | "doctype-public" => (pubRef := SOME value; p)
               | "doctype-system" => (sysRef := SOME value; p)
               | "item-separator" => XdmSerialize.withItemSeparator (SOME value) p
               | "allow-duplicate-names" => XdmSerialize.withAllowDuplicateNames (parseBoolOpt value) p
               | "normalization-form" => XdmSerialize.withNormalizationForm (SOME value) p
               | "byte-order-mark" => XdmSerialize.withByteOrderMark (parseBoolOpt value) p
               | "undeclare-prefixes" => XdmSerialize.withUndeclarePrefixes (parseBoolOpt value) p
               | "include-content-type" => XdmSerialize.withIncludeContentType (parseBoolOpt value) p
               | "json-node-output-method" => XdmSerialize.withJsonNodeOutputMethod (parseMethodOpt value) p
               | _ => p)
        | applyOpt (_, p) = p
      val p1 = List.foldl applyOpt XdmSerialize.default prolog
    in
      case (!pubRef, !sysRef) of
        (NONE, NONE) => p1
      | (pu, sy) => XdmSerialize.withDoctype (SOME {publicId = pu, systemId = sy}) p1
    end

  fun extractSettings (cfg : config, prolog : prolog_decl list, modNsOpt : (string * string) option) : prolog_settings =
    let
      val defElem = ref (NONE : string option)
      val defFunc = ref fnNs
      val nsBindings = ref ((#extraNamespaces cfg) @ XQueryParser.baseNsBindings)
      val bSpace = ref BoundaryStrip
      val defCol = ref (Option.getOpt (#defaultCollation cfg, collationCodepoint))
      val baseU = ref (#baseUri cfg)
      val constr = ref ConstPreserve
      val ordMode = ref ModeOrdered
      val empOrd = ref EmptyLeast
      val copyNs = ref {preserve = true, inherit = true}

      val () =
        case modNsOpt of
          SOME (p, u) => nsBindings := (p, u) :: !nsBindings
        | NONE => ()

      val () =
        List.app (fn d =>
          case d of
            DeclDefaultElementNs u => defElem := (if u = "" then NONE else SOME u)
          | DeclDefaultFunctionNs u => defFunc := u
          | DeclNamespace (p, u) => nsBindings := (p, u) :: !nsBindings
          | DeclBoundarySpace b => bSpace := b
          | DeclDefaultCollation u => defCol := u
          | DeclBaseUri u =>
              (baseU := SOME (Uri.parse (Uri.Rfc3987, u))
               handle Uri.InvalidUri _ => fail ("XQST0046", "Invalid base-uri '" ^ u ^ "'", NONE))
          | DeclConstruction c => constr := c
          | DeclOrdering o1 => ordMode := o1
          | DeclEmptyOrder e => empOrd := e
          | DeclCopyNamespaces cn => copyNs := cn
          | DeclImportModule {prefix = SOME p, targetNs, ...} => nsBindings := (p, targetNs) :: !nsBindings
          | DeclImportSchema {prefix = SOME p, targetNs, ...} => nsBindings := (p, targetNs) :: !nsBindings
          | DeclImportSchema {prefix = NONE, defaultElem = true, targetNs, ...} =>
              defElem := (if targetNs = "" then NONE else SOME targetNs)
          | _ => ()) prolog
    in
      {defaultElemNs = !defElem,
       defaultFuncNs = !defFunc,
       namespaces = !nsBindings,
       boundarySpace = !bSpace,
       defaultCollation = !defCol,
       baseUri = !baseU,
       construction = !constr,
       ordering = !ordMode,
       emptyOrder = !empOrd,
       copyNs = !copyNs}
    end

  fun prologOf (m : query_module) : prolog_decl list =
    case #kind m of
      MainModule {prolog, ...} => prolog
    | LibraryModule {prolog, ...} => prolog

  fun checkPrologDuplicates (prolog : prolog_decl list, libTargetNs : string option) : unit =
    let
      val seenVars = ref ([] : XmlName.qname list)
      val seenFuncs = ref ([] : (XmlName.qname * int) list)
      val seenNsPrefs = ref ([] : string list)
    in
      List.app (fn d =>
        case d of
          DeclNamespace (p, _) =>
            if List.exists (fn q => q = p) (!seenNsPrefs) then
              fail ("XQST0033", "Duplicate namespace prefix declaration '" ^ p ^ "'", NONE)
            else seenNsPrefs := p :: !seenNsPrefs
        | DeclVar {name, ...} =>
            (if List.exists (fn v => XmlName.equalExpanded (v, name)) (!seenVars) then
               fail ("XQST0049", "Duplicate variable declaration '$" ^ XmlName.qualifiedName name ^ "'", NONE)
             else seenVars := name :: !seenVars;
             case libTargetNs of
               SOME tns =>
                 if #uri name <> SOME tns then
                   fail ("XQST0048", "Library module variable '$" ^ XmlName.qualifiedName name ^ "' must be in target namespace", NONE)
                 else ()
             | NONE => ())
        | DeclFunc {name, params, ...} =>
            let val ar = List.length params
            in
              if List.exists (fn (f, a) => a = ar andalso XmlName.equalExpanded (f, name)) (!seenFuncs) then
                fail ("XQST0034", "Duplicate function declaration '" ^ XmlName.qualifiedName name ^ "#" ^ Int.toString ar ^ "'", NONE)
              else seenFuncs := (name, ar) :: !seenFuncs;
              case libTargetNs of
                SOME tns =>
                  if #uri name <> SOME tns then
                    fail ("XQST0048", "Library module function '" ^ XmlName.qualifiedName name ^ "' must be in target namespace", NONE)
                  else ()
              | NONE => ()
            end
        | _ => ()) prolog
    end

  fun loadImports (cfg : config, prolog : prolog_decl list, baseUri : Uri.t option, visited : string list) : (string * query_module) list =
    let
      val loaded = ref ([] : (string * query_module) list)
      val seen = ref visited

      fun parseUriHint (s : string) : Uri.t =
        let val u = Uri.parse (Uri.Rfc3987, s)
        in
          case baseUri of
            SOME b => if Uri.hasScheme u then u else (Uri.resolve {base = b, reference = u} handle _ => u)
          | NONE => u
        end
        handle Uri.InvalidUri _ => Uri.parse (Uri.Rfc3986, "urn:xquery:invalid")

      fun loadOne (targetNs : string, locations : string list) : unit =
        if List.exists (fn x => x = targetNs) (!seen) then ()
        else
          (seen := targetNs :: !seen;
           case #moduleResolver cfg of
             NONE =>
               fail ("XQST0059", "Cannot import module '" ^ targetNs ^ "': no module resolver configured", NONE)
           | SOME resolveFn =>
               let
                 val hints = List.map parseUriHint locations
               in
                 case resolveFn (targetNs, hints) of
                   NONE =>
                     fail ("XQST0059", "Module resolver could not locate module '" ^ targetNs ^ "'", NONE)
                 | SOME modSrc =>
                     let
                       val parseOpts : XQueryParser.parse_options = {
                         enableUpdate = #enableUpdate cfg,
                         enableFullText = #enableFullText cfg,
                         extraNamespaces = #extraNamespaces cfg,
                         defaultElementNs = NONE,
                         defaultFunctionNs = NONE
                       }
                       val libMod = XQueryParser.parse (parseOpts, modSrc)
                     in
                       case #kind libMod of
                         LibraryModule {targetNs = actualNs, prolog = libProlog, ...} =>
                           if actualNs <> targetNs then
                             fail ("XQST0059", "Imported module target namespace '" ^ actualNs ^ "' does not match '" ^ targetNs ^ "'", NONE)
                           else
                             let
                               val () = checkPrologDuplicates (libProlog, SOME actualNs)
                               val subImports = loadImports (cfg, libProlog, baseUri, !seen)
                               val () = loaded := (targetNs, libMod) :: (subImports @ !loaded)
                             in () end
                       | MainModule _ =>
                           fail ("XQST0059", "Imported resource for '" ^ targetNs ^ "' is not a library module", NONE)
                     end
               end)

      val () =
        List.app (fn d =>
          case d of
            DeclImportModule {targetNs, locations, ...} => loadOne (targetNs, locations)
          | _ => ()) prolog
    in
      List.rev (!loaded)
    end

  fun finalizeModule (cfg : config, m : query_module) : compiled_query =
    let
      val (prolog, bodyOpt, modNsOpt, libTns) =
        case #kind m of
          MainModule {prolog, body} => (prolog, SOME body, NONE, NONE)
        | LibraryModule {prefix, targetNs, prolog} => (prolog, NONE, SOME (prefix, targetNs), SOME targetNs)
      val () = checkPrologDuplicates (prolog, libTns)
      val settings = extractSettings (cfg, prolog, modNsOpt)
      val ser = extractSerializationParams prolog
      val imports = loadImports (cfg, prolog, #baseUri settings, case libTns of SOME t => [t] | NONE => [])

      (* Collect all updating function signatures across local + imported modules *)
      val updatingFns : (XmlName.qname * int) list =
        let
          fun collectFns (isImported, p) =
            List.mapPartial (fn d =>
              case d of
                DeclFunc {annotations, name, params, ...} =>
                  if hasUpdatingAnn annotations andalso (not isImported orelse not (hasPrivateAnn annotations)) then
                    SOME (name, List.length params)
                  else NONE
              | _ => NONE) p
        in
          collectFns (false, prolog) @
          List.concat (List.map (fn (_, im) => collectFns (true, prologOf im)) imports)
        end

      fun isUpdatingFn (q, ar) =
        List.exists (fn (fq, fa) => fa = ar andalso XmlName.equalExpanded (fq, q)) updatingFns

      val () =
        if #enableUpdate cfg then ()
        else
          (* Verify no update expressions snuck in via XQueryX when update is disabled *)
          let
            fun hasUpd (e : expr) : bool =
              case stripSpan e of
                EUpdate _ => true
              | ESeq es => List.exists hasUpd es
              | EFlwor {clauses, ret} => hasUpd ret orelse List.exists (fn ForClause bs => List.exists (fn b => hasUpd (#expr b)) bs | LetClause bs => List.exists (fn b => hasUpd (#expr b)) bs | WhereClause w => hasUpd w | _ => false) clauses
              | EIf {cond, thenE, elseE} => hasUpd cond orelse hasUpd thenE orelse hasUpd elseE
              | EBinOp (_, a, b) => hasUpd a orelse hasUpd b
              | _ => false
          in
            case bodyOpt of
              SOME b =>
                if hasUpd b then fail ("XPST0003", "XQuery Update expressions require withUpdate true", NONE)
                else ()
            | NONE => ()
          end

      val isUpd =
        if #enableUpdate cfg then
          (List.app (fn (_, im) => ignore (XQueryUpdate.checkPrologAndBody (isUpdatingFn, prologOf im, NONE))) imports;
           case XQueryUpdate.checkPrologAndBody (isUpdatingFn, prolog, bodyOpt) of
             XQueryUpdate.CatUpdating => true
           | _ => false)
        else false
    in
      {module = m,
       config = cfg,
       importedModules = imports,
       serialization = ser,
       settings = settings,
       isUpdatingQuery = isUpd}
    end

  fun compile (cfg : config, src : string) : compiled_query =
    let
      val parseOpts : XQueryParser.parse_options = {
        enableUpdate = #enableUpdate cfg,
        enableFullText = #enableFullText cfg,
        extraNamespaces = #extraNamespaces cfg,
        defaultElementNs = NONE,
        defaultFunctionNs = NONE
      }
      val m = XQueryParser.parse (parseOpts, src)
    in
      finalizeModule (cfg, m)
    end

  fun compileXQueryX (cfg : config, doc : Xml.document) : compiled_query =
    let
      val m = XQueryX.fromXQueryX (#extraNamespaces cfg, doc)
    in
      finalizeModule (cfg, m)
    end

  (* ---- Arithmetic & Casting (XPath/XQuery 3.1 exact promotion rules) ---- *)

  fun promoteNumericPair (a : XdmAtomic.atomic, b : XdmAtomic.atomic) : XdmAtomic.atomic * XdmAtomic.atomic =
    let
      fun normUntyped x =
        case #value x of
          XdmAtomic.AUntyped _ => XdmAtomic.castBuiltin (x, XdmAtomic.Double)
        | _ => x
      val x = normUntyped a
      val y = normUntyped b
      fun rank v =
        case #value v of
          XdmAtomic.AInteger _ => 0
        | XdmAtomic.ADecimal _ => 1
        | XdmAtomic.AFloat _ => 2
        | XdmAtomic.ADouble _ => 3
        | _ => ~1
      val rx = rank x
      val ry = rank y
      fun toRank (v, r) =
        case r of
          0 => v
        | 1 => XdmAtomic.castBuiltin (v, XdmAtomic.Decimal)
        | 2 => XdmAtomic.castBuiltin (v, XdmAtomic.Float)
        | _ => XdmAtomic.castBuiltin (v, XdmAtomic.Double)
    in
      if rx < 0 orelse ry < 0 then (x, y)
      else
        let val target = Int.max (rx, ry)
        in (toRank (x, target), toRank (y, target)) end
    end

  fun evalArith (oper : bin_op, s1 : Xdm.seq, s2 : Xdm.seq) : Xdm.seq =
    let
      val a1 = XPathEval.atomize s1
      val a2 = XPathEval.atomize s2
    in
      case (a1, a2) of
        ([], _) => Xdm.empty
      | (_, []) => Xdm.empty
      | ([x0], [y0]) =>
          let val (x, y) = promoteNumericPair (x0, y0)
          in
            case (#value x, #value y) of
              (XdmAtomic.AInteger i1, XdmAtomic.AInteger i2) =>
                (case oper of
                   OpAdd => seqInt (IntInf.+ (i1, i2))
                 | OpSub => seqInt (IntInf.- (i1, i2))
                 | OpMul => seqInt (IntInf.* (i1, i2))
                 | OpDiv =>
                     if i2 = IntInf.fromInt 0 then fail ("FOAR0001", "Integer division by zero", NONE)
                     else seqAtomic (mkDec (XdmDecimal.divWithPrecision 18 (XdmDecimal.fromIntInf i1, XdmDecimal.fromIntInf i2)))
                 | OpIDiv =>
                     if i2 = IntInf.fromInt 0 then fail ("FOAR0001", "Integer idiv by zero", NONE)
                     else seqInt (IntInf.quot (i1, i2))
                 | OpMod =>
                     if i2 = IntInf.fromInt 0 then fail ("FOAR0001", "Integer mod by zero", NONE)
                     else seqInt (IntInf.rem (i1, i2))
                 | _ => fail ("XPTY0004", "Unsupported integer operator", NONE))
            | (XdmAtomic.ADecimal d1, XdmAtomic.ADecimal d2) =>
                (case oper of
                   OpAdd => seqAtomic (mkDec (XdmDecimal.add (d1, d2)))
                 | OpSub => seqAtomic (mkDec (XdmDecimal.sub (d1, d2)))
                 | OpMul => seqAtomic (mkDec (XdmDecimal.mul (d1, d2)))
                 | OpDiv =>
                     (seqAtomic (mkDec (XdmDecimal.divWithPrecision 18 (d1, d2)))
                      handle XdmDecimal.DivideByZero => fail ("FOAR0001", "Decimal division by zero", NONE))
                 | OpIDiv =>
                     (seqInt (XdmDecimal.idiv (d1, d2))
                      handle XdmDecimal.DivideByZero => fail ("FOAR0001", "Decimal idiv by zero", NONE))
                 | OpMod =>
                     (seqAtomic (mkDec (XdmDecimal.rem (d1, d2)))
                      handle XdmDecimal.DivideByZero => fail ("FOAR0001", "Decimal mod by zero", NONE))
                 | _ => fail ("XPTY0004", "Unsupported decimal operator", NONE))
            | (XdmAtomic.AFloat f1, XdmAtomic.AFloat f2) =>
                (case oper of
                   OpAdd => seqAtomic (mkFlt (Real32.+ (f1, f2)))
                 | OpSub => seqAtomic (mkFlt (Real32.- (f1, f2)))
                 | OpMul => seqAtomic (mkFlt (Real32.* (f1, f2)))
                 | OpDiv => seqAtomic (mkFlt (Real32./ (f1, f2)))
                 | OpIDiv =>
                     let val q = Real32./ (f1, f2)
                     in
                       if Real32.== (f2, Real32.fromInt 0) then fail ("FOAR0001", "Float idiv by zero", NONE)
                       else if Real32.isNan q orelse not (Real32.isFinite q) then fail ("FOAR0002", "Invalid float idiv result", NONE)
                       else seqInt (Real.toLargeInt IEEEReal.TO_ZERO (Real32.toLarge q))
                     end
                 | OpMod =>
                     let val q = Real32./ (f1, f2)
                         val t = Real32.fromLarge IEEEReal.TO_NEAREST (Real.realTrunc (Real32.toLarge q))
                     in seqAtomic (mkFlt (Real32.- (f1, Real32.* (f2, t)))) end
                 | _ => fail ("XPTY0004", "Unsupported float operator", NONE))
            | (XdmAtomic.ADouble r1, XdmAtomic.ADouble r2) =>
                (case oper of
                   OpAdd => seqDbl (r1 + r2)
                 | OpSub => seqDbl (r1 - r2)
                 | OpMul => seqDbl (r1 * r2)
                 | OpDiv => seqDbl (r1 / r2)
                 | OpIDiv =>
                     let val q = r1 / r2
                     in
                       if Real.== (r2, 0.0) then fail ("FOAR0001", "Double idiv by zero", NONE)
                       else if Real.isNan q orelse not (Real.isFinite q) then fail ("FOAR0002", "Invalid double idiv result", NONE)
                       else seqInt (Real.toLargeInt IEEEReal.TO_ZERO q)
                     end
                 | OpMod =>
                     let val t = Real.realTrunc (r1 / r2)
                     in seqDbl (r1 - r2 * t) end
                 | _ => fail ("XPTY0004", "Unsupported double operator", NONE))
            | (XdmAtomic.ADate dt, XdmAtomic.ADuration dur) =>
                (case oper of
                   OpAdd => seqAtomic (XdmAtomic.mkAtomic (XdmAtomic.Date, XdmAtomic.ADate (XdmAtomic.addDurationToDateTime (dt, dur))))
                 | OpSub => seqAtomic (XdmAtomic.mkAtomic (XdmAtomic.Date, XdmAtomic.ADate (XdmAtomic.addDurationToDateTime (dt, XdmAtomic.negDuration dur))))
                 | _ => fail ("XPTY0004", "Unsupported date/duration arithmetic", NONE))
            | (XdmAtomic.ADateTime dt, XdmAtomic.ADuration dur) =>
                (case oper of
                   OpAdd => seqAtomic (XdmAtomic.mkAtomic (XdmAtomic.DateTime, XdmAtomic.ADateTime (XdmAtomic.addDurationToDateTime (dt, dur))))
                 | OpSub => seqAtomic (XdmAtomic.mkAtomic (XdmAtomic.DateTime, XdmAtomic.ADateTime (XdmAtomic.addDurationToDateTime (dt, XdmAtomic.negDuration dur))))
                 | _ => fail ("XPTY0004", "Unsupported dateTime/duration arithmetic", NONE))
            | (XdmAtomic.ATime dt, XdmAtomic.ADuration dur) =>
                (case oper of
                   OpAdd => seqAtomic (XdmAtomic.mkAtomic (XdmAtomic.Time, XdmAtomic.ATime (XdmAtomic.addDurationToDateTime (dt, dur))))
                 | OpSub => seqAtomic (XdmAtomic.mkAtomic (XdmAtomic.Time, XdmAtomic.ATime (XdmAtomic.addDurationToDateTime (dt, XdmAtomic.negDuration dur))))
                 | _ => fail ("XPTY0004", "Unsupported time/duration arithmetic", NONE))
            | (XdmAtomic.ADate d1, XdmAtomic.ADate d2) =>
                if oper = OpSub then
                  seqAtomic (XdmAtomic.mkAtomic (XdmAtomic.DayTimeDuration, XdmAtomic.ADuration (XdmAtomic.subDateTimes (d1, d2, SOME 0))))
                else fail ("XPTY0004", "Only subtraction is valid on xs:date", NONE)
            | (XdmAtomic.ADateTime d1, XdmAtomic.ADateTime d2) =>
                if oper = OpSub then
                  seqAtomic (XdmAtomic.mkAtomic (XdmAtomic.DayTimeDuration, XdmAtomic.ADuration (XdmAtomic.subDateTimes (d1, d2, SOME 0))))
                else fail ("XPTY0004", "Only subtraction is valid on xs:dateTime", NONE)
            | (XdmAtomic.ADuration du1, XdmAtomic.ADuration du2) =>
                (case oper of
                   OpAdd => seqAtomic (XdmAtomic.mkAtomic (#builtin x0, XdmAtomic.ADuration (XdmAtomic.addDurations (du1, du2))))
                 | OpSub => seqAtomic (XdmAtomic.mkAtomic (#builtin x0, XdmAtomic.ADuration (XdmAtomic.subDurations (du1, du2))))
                 | _ => fail ("XPTY0004", "Unsupported duration arithmetic", NONE))
            | (XdmAtomic.ADuration dur, _) =>
                if isNumericAtomic y0 then
                  let val d = case #value (XdmAtomic.castBuiltin (y0, XdmAtomic.Double)) of XdmAtomic.ADouble r => r | _ => 1.0
                  in
                    case oper of
                      OpMul => seqAtomic (XdmAtomic.mkAtomic (#builtin x0, XdmAtomic.ADuration (XdmAtomic.mulDuration (dur, d))))
                    | OpDiv => seqAtomic (XdmAtomic.mkAtomic (#builtin x0, XdmAtomic.ADuration (XdmAtomic.divDuration (dur, d))))
                    | _ => fail ("XPTY0004", "Unsupported duration/number arithmetic", NONE)
                  end
                else fail ("XPTY0004", "Incompatible arithmetic operands", NONE)
            | _ => fail ("XPTY0004", "Incompatible types for arithmetic operator", NONE)
          end
      | _ => fail ("XPTY0004", "Arithmetic operands must be singletons", NONE)
    end

  fun evalUnary (oper : unary_op, s : Xdm.seq) : Xdm.seq =
    case XPathEval.atomize s of
      [] => Xdm.empty
    | [a0] =>
        let
          val a =
            case #value a0 of
              XdmAtomic.AUntyped _ => XdmAtomic.castBuiltin (a0, XdmAtomic.Double)
            | _ => a0
        in
          case (oper, #value a) of
            (UPlus, XdmAtomic.AInteger i) => seqInt i
          | (UPlus, XdmAtomic.ADecimal d) => seqAtomic (mkDec d)
          | (UPlus, XdmAtomic.AFloat f) => seqAtomic (mkFlt f)
          | (UPlus, XdmAtomic.ADouble r) => seqDbl r
          | (UMinus, XdmAtomic.AInteger i) => seqInt (IntInf.~ i)
          | (UMinus, XdmAtomic.ADecimal d) => seqAtomic (mkDec (XdmDecimal.neg d))
          | (UMinus, XdmAtomic.AFloat f) => seqAtomic (mkFlt (Real32.~ f))
          | (UMinus, XdmAtomic.ADouble r) => seqDbl (~ r)
          | _ => fail ("XPTY0004", "Unary +/- requires a numeric operand", NONE)
        end
    | _ => fail ("XPTY0004", "Unary +/- operand must be singleton", NONE)

  fun castAtomicToType (schemaOpt : Xsd.schema option, targetName : XmlName.qname, a : XdmAtomic.atomic) : XdmAtomic.atomic =
    if #uri targetName = SOME xsNs then
      case XdmAtomic.builtinFromName (#localName targetName) of
        SOME bt => XdmAtomic.castBuiltin (a, bt)
      | NONE => fail ("XPST0051", "Unknown built-in type xs:" ^ #localName targetName, NONE)
    else
      case schemaOpt of
        SOME schema =>
          (case Xsd.validateSimpleType (schema, targetName, XdmAtomic.canonicalString a) of
             Xsd.Ok [typed] => typed
           | Xsd.Ok _ => fail ("FORG0001", "Simple type cast did not yield a single atomic value", NONE)
           | Xsd.Err errs =>
               let val msg = case errs of [] => "Invalid lexical value" | e :: _ => #message e
               in fail ("FORG0001", msg, NONE) end)
      | NONE => fail ("XPST0051", "Unknown atomic type '" ^ XmlName.qualifiedName targetName ^ "'", NONE)

  (* ---- Node Test Matching ---- *)

  fun matchesNameTest (nt : name_test, q : XmlName.qname) : bool =
    case nt of
      WildAny => true
    | WildLocal loc => #localName q = loc
    | WildUri uriOpt => #uri q = uriOpt
    | ExactQName target => XmlName.equalExpanded (target, q)

  fun matchesNodeTest (ax : axis, nt : node_test, n : Xdm.node) : bool =
    case nt of
      KindTest kt => XPathEval.matchItemType (XPathEval.ItemKind kt, Xdm.Node n)
    | NameTest nameT =>
        let
          val kindOk =
            case ax of
              AxisAttribute => Xdm.nodeKind n = Xdm.AttributeNode
            | AxisNamespace => Xdm.nodeKind n = Xdm.NamespaceNode
            | _ => Xdm.nodeKind n = Xdm.ElementNode
        in
          if not kindOk then false
          else
            case Xdm.nodeName n of
              SOME q => matchesNameTest (nameT, q)
            | NONE => false
        end

  (* ---- Copy-Namespaces Node Copying ---- *)

  fun copyNodeWithNs (copyNs : copy_ns_mode, parentNs : (string option * string) list, n : Xdm.node) : Xdm.node =
    let
      fun mergeNs (childNs, inhNs) =
        let
          val base =
            if #preserve copyNs then childNs
            else List.filter (fn (SOME "xml", _) => true | _ => false) childNs
          fun addIfMissing ((pOpt, u), acc) =
            if List.exists (fn (p, _) => p = pOpt) acc then acc
            else (pOpt, u) :: acc
        in
          if #inherit copyNs then List.foldl addIfMissing base inhNs
          else base
        end

      fun rebuild (cur : Xdm.node, inhNs : (string option * string) list) : Xdm.node =
        case Xdm.nodeKind cur of
          Xdm.ElementNode =>
            let
              val nm = Option.valOf (Xdm.nodeName cur)
              val ns0 = mergeNs (Xdm.namespaces cur, inhNs)
              val ns1 =
                case (#prefix nm, #uri nm) of
                  (SOME p, SOME u) =>
                    if List.exists (fn (SOME p2, _) => p2 = p | _ => false) ns0 then ns0
                    else (SOME p, u) :: ns0
                | (NONE, SOME u) =>
                    if List.exists (fn (NONE, _) => true | _ => false) ns0 then ns0
                    else (NONE, u) :: ns0
                | _ => ns0
              val attrs = List.map Xdm.copySubtree (Xdm.attributes cur)
              val kids = List.map (fn ch => rebuild (ch, ns1)) (Xdm.children cur)
            in
              Xdm.makeElement {
                name = nm,
                attributes = attrs,
                namespaces = ns1,
                children = kids,
                baseUri = Xdm.baseUri cur
              }
            end
        | _ => Xdm.copySubtree cur
    in
      if #preserve copyNs andalso not (#inherit copyNs) andalso null parentNs then
        Xdm.copySubtree n
      else
        rebuild (n, parentNs)
    end

  fun buildNoInheritElement (name : XmlName.qname, attrs : Xdm.node list, elemNs : (string option * string) list, kids : Xdm.node list, baseUri : Uri.t option) : Xdm.node =
    let
      fun toXmlAttr a : Xml.attribute = {
        name = Option.valOf (Xdm.nodeName a),
        value = Xdm.stringValue a,
        attrType = XmlDtd.CData,
        specified = true
      }
      fun computeDecls (parentScope : (string option * string) list, targetScope : (string option * string) list) : XmlStream.ns_decl list =
        let
          val targetNoXml = List.filter (fn (SOME "xml", _) => false | _ => true) targetScope
          val parentNoXml = List.filter (fn (SOME "xml", _) => false | _ => true) parentScope
          val adds =
            List.mapPartial (fn (p, u) =>
              case List.find (fn (pp, _) => pp = p) parentNoXml of
                SOME (_, pu) => if pu = u then NONE else SOME {prefix = p, uri = u}
              | NONE => SOME {prefix = p, uri = u}) targetNoXml
          val removes =
            List.mapPartial (fn (p, _) =>
              if List.exists (fn (tp, _) => tp = p) targetNoXml then NONE
              else SOME {prefix = p, uri = ""}) parentNoXml
        in adds @ removes end
      fun toXmlNode (parScope : (string option * string) list, n : Xdm.node) : Xml.node =
        case Xdm.nodeKind n of
          Xdm.ElementNode =>
            let
              val curScope = Xdm.namespaces n
              val decls = computeDecls (parScope, curScope)
            in
              Xml.Element {
                name = Option.valOf (Xdm.nodeName n),
                namespaces = decls,
                attributes = List.map toXmlAttr (Xdm.attributes n),
                children = List.map (fn c => toXmlNode (curScope, c)) (Xdm.children n)
              }
            end
        | Xdm.TextNode => Xml.Text (Xdm.stringValue n)
        | Xdm.CommentNode => Xml.Comment (Xdm.stringValue n)
        | Xdm.PINode => Xml.PI {target = Option.getOpt (Xdm.piTarget n, ""), data = Xdm.stringValue n}
        | _ => Xml.Text ""
      val rootDecls =
        List.mapPartial (fn (SOME "xml", _) => NONE | (p, u) => SOME {prefix = p, uri = u}) elemNs
      val rootEl : Xml.element = {
        name = name,
        namespaces = rootDecls,
        attributes = List.map toXmlAttr attrs,
        children = List.map (fn c => toXmlNode (elemNs, c)) kids
      }
      val doc : Xml.document = {
        version = XmlName.V1_1,
        encoding = SOME "UTF-8",
        standalone = NONE,
        baseUri = Option.map Uri.toString baseUri,
        prolog = [],
        doctype = NONE,
        root = rootEl,
        epilog = []
      }
      val docNode = Xdm.fromDocument doc
    in
      case Xdm.children docNode of
        el :: _ => el
      | [] => Xdm.makeElement {name = name, attributes = attrs, namespaces = elemNs, children = kids, baseUri = baseUri}
    end

  (* ---- Main Evaluator ---- *)

  datatype var_slot =
      VarReady of Xdm.seq
    | VarThunk of {
        expr : expr,
        varType : XPathEval.sequence_type option,
        state : int ref, (* 0 = uninit, 1 = evaluating, 2 = done *)
        cached : Xdm.seq ref
      }

  type user_func = {
    name : XmlName.qname,
    arity : int,
    params : (XmlName.qname * XPathEval.sequence_type option) list,
    retType : XPathEval.sequence_type option,
    body : expr,
    updating : bool,
    ownerNs : string option,
    isPrivate : bool
  }

  fun evaluate (dc0 : XPath.dynamic_context) (cq : compiled_query) : eval_result =
    let
      val cfg = #config cq
      val settings = #settings cq
      val defaultCmp =
        XPathEval.compareWithCollation (#defaultCollation settings)
        handle ex => raise fromXPathError ex

      val dc1 =
        case #baseUri settings of
          SOME bu => XPath.withStaticBaseUri bu dc0
        | NONE => dc0

      val dc2 =
        case #schema cfg of
          SOME sch =>
            XPath.withTypeCheckHook (fn (tn, a) =>
              case Xsd.validateSimpleType (sch, tn, XdmAtomic.canonicalString a) of
                Xsd.Ok _ => true
              | Xsd.Err _ => false) dc1
        | NONE => dc1

      val (mainProlog, mainBody) =
        case #kind (#module cq) of
          MainModule {prolog, body} => (prolog, body)
        | LibraryModule _ => fail ("XPST0003", "Cannot evaluate a library module directly", NONE)

      (* Build user function table from main module + all imported modules (enforcing %private by ownerNs) *)
      val allUserFuncs : user_func list =
        let
          fun extract (ownerOpt : string option, prolog) =
            List.mapPartial (fn d =>
              case d of
                DeclFunc {annotations, name, params, retType, body = SOME b, ...} =>
                  SOME {
                    name = name,
                    arity = List.length params,
                    params = params,
                    retType = retType,
                    body = b,
                    updating = hasUpdatingAnn annotations,
                    ownerNs = ownerOpt,
                    isPrivate = hasPrivateAnn annotations
                  }
              | _ => NONE) prolog
        in
          extract (NONE, mainProlog) @
          List.concat (List.map (fn (tns, im) => extract (SOME tns, prologOf im)) (#importedModules cq))
        end

      (* Global variable slots (memoized lazy with XQDY0054 cycle detection & %private scope) *)
      val globalVarTable : {name : XmlName.qname, ownerNs : string option, isPrivate : bool, slot : var_slot} list ref = ref []

      val curModNsRef : string option ref = ref NONE
      val topPulRef : XQueryUpdate.pul ref = ref XQueryUpdate.emptyPul
      val lastFtScoreRef : real ref = ref 0.0

      (* Forward-declared recursive evaluator state *)
      val dcWithFuncsRef : XPath.dynamic_context ref = ref dc2

      fun lookupUserFunc (q : XmlName.qname, arity : int) : user_func option =
        List.find (fn f =>
          #arity f = arity andalso XmlName.equalExpanded (#name f, q) andalso
          (not (#isPrivate f) orelse #ownerNs f = !curModNsRef)) allUserFuncs

      fun resolveDynamicQName (defaultUri : string option, a : XdmAtomic.atomic, nsList : (string * string) list) : XmlName.qname =
        case #value a of
          XdmAtomic.AQName q => q
        | XdmAtomic.AString s => parseDynQName (defaultUri, s, nsList)
        | XdmAtomic.AUntyped s => parseDynQName (defaultUri, s, nsList)
        | _ => fail ("XPTY0004", "Computed constructor name must be xs:QName, xs:string, or xs:untypedAtomic", NONE)

      and parseDynQName (defaultUri : string option, s0 : string, nsList : (string * string) list) : XmlName.qname =
        let
          val n = size s0
          fun lo i = if i < n andalso Char.isSpace (String.sub (s0, i)) then lo (i + 1) else i
          fun hi i = if i > 0 andalso Char.isSpace (String.sub (s0, i - 1)) then hi (i - 1) else i
          val a = lo 0
          val b = hi n
          val s = if a >= b then "" else String.substring (s0, a, b - a)
        in
          if String.isPrefix "Q{" s then
            let
              fun findClose i =
                if i >= size s then NONE
                else if String.sub (s, i) = #"}" then SOME i
                else findClose (i + 1)
            in
              case findClose 2 of
                NONE => fail ("XQDY0074", "Invalid EQName '" ^ s ^ "'", NONE)
              | SOME ci =>
                  let
                    val u = String.substring (s, 2, ci - 2)
                    val loc = String.extract (s, ci + 1, NONE)
                  in
                    if XmlName.isNCName loc then
                      {uri = if u = "" then NONE else SOME u, localName = loc, prefix = NONE}
                    else fail ("XQDY0074", "Invalid NCName '" ^ loc ^ "' in EQName", NONE)
                  end
            end
          else
            case XmlName.splitQName s of
              NONE => fail ("XQDY0074", "Invalid QName '" ^ s ^ "'", NONE)
            | SOME (NONE, loc) => {uri = defaultUri, localName = loc, prefix = NONE}
            | SOME (SOME p, loc) =>
                (case List.find (fn (pr, _) => pr = p) nsList of
                   SOME (_, u) => {uri = if u = "" then NONE else SOME u, localName = loc, prefix = SOME p}
                 | NONE => fail ("XQDY0074", "Unbound prefix '" ^ p ^ "' in dynamic QName '" ^ s ^ "'", NONE))
        end

      fun evalNodeContentItems (copyNs : copy_ns_mode, inScopeNs : (string option * string) list, items : Xdm.item list) : Xdm.node list * (string option * string) list * Xdm.node list =
        (* Returns (attributes, extraNamespaces, children), enforcing XQTY0024 and XQDY0025 *)
        let
          val seenContent = ref false
          val attrsRev = ref ([] : Xdm.node list)
          val nsRev = ref ([] : (string option * string) list)
          val kidsRev = ref ([] : Xdm.node list)
          val pendingAtomicsRev = ref ([] : string list)

          fun flushAtomics () =
            case List.rev (!pendingAtomicsRev) of
              [] => ()
            | ss =>
                (pendingAtomicsRev := [];
                 let val txt = String.concatWith " " ss
                 in if txt <> "" then kidsRev := Xdm.makeText txt :: !kidsRev else () end)

          fun addAttr (a : Xdm.node) =
            if !seenContent then
              fail ("XQTY0024", "Attribute node cannot follow element content in constructor", NONE)
            else
              let
                val q1 = Option.valOf (Xdm.nodeName a)
                val dup = List.exists (fn b =>
                  case Xdm.nodeName b of SOME q2 => XmlName.equalExpanded (q1, q2) | NONE => false) (!attrsRev)
              in
                if dup then fail ("XQDY0025", "Duplicate attribute '" ^ XmlName.qualifiedName q1 ^ "'", NONE)
                else attrsRev := Xdm.copySubtree a :: !attrsRev
              end

          fun addNs (n : Xdm.node) =
            if !seenContent then
              fail ("XQTY0024", "Namespace node cannot follow element content in constructor", NONE)
            else
              let
                val pOpt = Xdm.nsPrefix n
                val uri = Option.getOpt (Xdm.nsUri n, "")
              in
                nsRev := (pOpt, uri) :: !nsRev
              end

          fun processItem it =
            case it of
              Xdm.Node n =>
                (case Xdm.nodeKind n of
                   Xdm.AttributeNode => addAttr n
                 | Xdm.NamespaceNode => addNs n
                 | Xdm.DocumentNode =>
                     (flushAtomics (); seenContent := true;
                      List.app (fn ch => kidsRev := copyNodeWithNs (copyNs, inScopeNs, ch) :: !kidsRev) (Xdm.children n))
                 | _ =>
                     (flushAtomics (); seenContent := true;
                      kidsRev := copyNodeWithNs (copyNs, inScopeNs, n) :: !kidsRev))
            | Xdm.Atomic a =>
                (seenContent := true;
                 pendingAtomicsRev := XdmAtomic.canonicalString a :: !pendingAtomicsRev)
            | Xdm.Array arr =>
                List.app (fn mSeq => List.app processItem (Xdm.toList mSeq)) (Xdm.arrayToList arr)
            | Xdm.Map _ => fail ("XQTY0105", "Cannot place a map directly inside element content", NONE)
            | Xdm.Func _ => fail ("XQTY0105", "Cannot place a function item directly inside element content", NONE)

          val () = List.app processItem items
          val () = flushAtomics ()
        in
          (List.rev (!attrsRev), List.rev (!nsRev), List.rev (!kidsRev))
        end

      fun evalVar (dc : XPath.dynamic_context, localVars : (XmlName.qname * Xdm.seq) list, q : XmlName.qname, pulRef : XQueryUpdate.pul ref) : Xdm.seq =
        case List.find (fn (k, _) => XmlName.equalExpanded (k, q)) localVars of
          SOME (_, v) => v
        | NONE =>
            (case List.find (fn e =>
               XmlName.equalExpanded (#name e, q) andalso
               (not (#isPrivate e) orelse #ownerNs e = !curModNsRef)) (!globalVarTable) of
               SOME {slot = VarReady v, ...} => v
             | SOME {ownerNs, slot = VarThunk {expr, varType, state, cached}, ...} =>
                 if !state = 2 then !cached
                 else if !state = 1 then
                   fail ("XQDY0054", "Circular variable dependency involving '$" ^ XmlName.qualifiedName q ^ "'", NONE)
                 else
                   let
                     val () = state := 1
                     val prevMod = !curModNsRef
                     val () = curModNsRef := ownerNs
                     val raw =
                       evalExpr (dc, [], #namespaces settings, [], pulRef, expr)
                       handle ex => (curModNsRef := prevMod; state := 0; raise ex)
                     val () = curModNsRef := prevMod
                     val checked =
                       case varType of
                         NONE => raw
                       | SOME st => (XPathEval.coerceSequenceType (st, raw) handle ex => raise fromXPathError ex)
                   in
                     cached := checked;
                     state := 2;
                     checked
                   end
             | NONE =>
                 (case XPath.variableOf (dc, q) of
                    SOME v => v
                  | NONE => fail ("XPST0008", "Unbound variable '$" ^ XmlName.qualifiedName q ^ "'", NONE)))

      and callUserFunc (dc : XPath.dynamic_context, uf : user_func, argSeqs : Xdm.seq list, pulRef : XQueryUpdate.pul ref) : Xdm.seq =
        let
          val coercedArgs =
            ListPair.map (fn ((pName, pTypeOpt), argSeq) =>
              let
                val v =
                  case pTypeOpt of
                    NONE => argSeq
                  | SOME st => (XPathEval.coerceSequenceType (st, argSeq) handle ex => raise fromXPathError ex)
              in (pName, v) end) (#params uf, argSeqs)
          val prevMod = !curModNsRef
          val () = curModNsRef := #ownerNs uf
          val res =
            evalExpr (dc, coercedArgs, #namespaces settings, [], pulRef, #body uf)
            handle ex => (curModNsRef := prevMod; raise ex)
          val () = curModNsRef := prevMod
        in
          case #retType uf of
            NONE => res
          | SOME rt => (XPathEval.coerceSequenceType (rt, res) handle ex => raise fromXPathError ex)
        end

      and invokeCallableItem (dc : XPath.dynamic_context, item : Xdm.item, argSeqs : Xdm.seq list) : Xdm.seq =
        case item of
          Xdm.Func f =>
            (if List.length argSeqs <> Xdm.funcArity f then
               fail ("XPTY0004", "Function item arity mismatch", NONE)
             else Xdm.callFunc (f, argSeqs) handle ex => raise fromXPathError ex)
        | Xdm.Map m =>
            (case argSeqs of
               [kSeq] =>
                 (case XPathEval.atomize kSeq of
                    [k] => Option.getOpt (Xdm.mapGet (m, k), Xdm.empty)
                  | _ => fail ("XPTY0004", "Map lookup key must be a single atomic value", NONE))
             | _ => fail ("XPTY0004", "Map invocation expects 1 argument", NONE))
        | Xdm.Array arr =>
            (case argSeqs of
               [iSeq] =>
                 (case XPathEval.atomize iSeq of
                    [a] =>
                      (case #value (XdmAtomic.castBuiltin (a, XdmAtomic.Integer)) of
                         XdmAtomic.AInteger iv =>
                           let val i = IntInf.toInt iv handle Overflow => ~1
                           in
                             if i < 1 orelse i > Xdm.arraySize arr then
                               fail ("FOAY0001", "Array index " ^ IntInf.toString iv ^ " out of bounds", NONE)
                             else Xdm.arrayGet (arr, i)
                           end
                       | _ => fail ("XPTY0004", "Array index must be xs:integer", NONE))
                  | _ => fail ("XPTY0004", "Array lookup expects a single integer", NONE))
             | _ => fail ("XPTY0004", "Array invocation expects 1 argument", NONE))
        | _ => fail ("XPTY0004", "Target of dynamic call is not a function, map, or array", NONE)

      and evalCallArgsWithPlaceholders (dc, vars, ns, elemNs, pulRef, args : call_arg list) : Xdm.seq option list * int =
        let
          fun step (ArgPlaceholder, (acc, ph)) = (NONE :: acc, ph + 1)
            | step (ArgExpr e, (acc, ph)) = (SOME (evalExpr (dc, vars, ns, elemNs, pulRef, e)) :: acc, ph)
          val (revSlots, phCount) = List.foldl step ([], 0) args
        in (List.rev revSlots, phCount) end

      and fillPlaceholders (slots : Xdm.seq option list, supplied : Xdm.seq list) : Xdm.seq list =
        let
          fun go ([], [], acc) = List.rev acc
            | go (SOME v :: ss, sup, acc) = go (ss, sup, v :: acc)
            | go (NONE :: ss, a :: sup, acc) = go (ss, sup, a :: acc)
            | go _ = fail ("XPTY0004", "Partial function application arity mismatch", NONE)
        in go (slots, supplied, []) end

      and resolveNamedFunc (dc : XPath.dynamic_context, q : XmlName.qname, arity : int, pulRef : XQueryUpdate.pul ref) : Xdm.seq list -> Xdm.seq =
        case lookupUserFunc (q, arity) of
          SOME uf => (fn argSeqs => callUserFunc (dc, uf, argSeqs, pulRef))
        | NONE =>
            (case XPathEval.lookupBuiltin (q, arity) of
               SOME bf => (fn argSeqs => bf (dc, argSeqs) handle ex => raise fromXPathError ex)
             | NONE =>
                 (* Check user-defined schema simple type constructor *)
                 if arity = 1 then
                   (case #schema cfg of
                      SOME sch =>
                        if Xsd.hasType (sch, q) then
                          (fn [argSeq] =>
                            (case XPathEval.atomize argSeq of
                               [] => Xdm.empty
                             | [a] => seqAtomic (castAtomicToType (SOME sch, q, a))
                             | _ => fail ("XPTY0004", "Type constructor expects at most 1 atomic value", NONE))
                            | _ => fail ("XPTY0004", "Type constructor expects 1 argument", NONE))
                        else fail ("XPST0017", "Unknown function " ^ XmlName.qualifiedName q ^ "#" ^ Int.toString arity, NONE)
                    | NONE => fail ("XPST0017", "Unknown function " ^ XmlName.qualifiedName q ^ "#" ^ Int.toString arity, NONE))
                 else fail ("XPST0017", "Unknown function " ^ XmlName.qualifiedName q ^ "#" ^ Int.toString arity, NONE))

      and evalLookupKey (dc, vars, ns, elemNs, pulRef, keySpec : lookup_key, item : Xdm.item) : Xdm.seq =
        case item of
          Xdm.Map m =>
            (case keySpec of
               LKNCName k => Option.getOpt (Xdm.mapGet (m, mkStr k), Xdm.empty)
             | LKInt iv => Option.getOpt (Xdm.mapGet (m, mkInt iv), Xdm.empty)
             | LKWild => List.foldr (fn ((_, v), acc) => Xdm.append (v, acc)) Xdm.empty (Xdm.mapEntries m)
             | LKExpr ke =>
                 let val keys = XPathEval.atomize (evalExpr (dc, vars, ns, elemNs, pulRef, ke))
                 in List.foldr (fn (k, acc) => Xdm.append (Option.getOpt (Xdm.mapGet (m, k), Xdm.empty), acc)) Xdm.empty keys end)
        | Xdm.Array arr =>
            let
              fun lookupIdx iv =
                let val idx = IntInf.toInt iv handle Overflow => ~1
                in
                  if idx < 1 orelse idx > Xdm.arraySize arr then
                    fail ("FOAY0001", "Array lookup index " ^ IntInf.toString iv ^ " out of bounds", NONE)
                  else Xdm.arrayGet (arr, idx)
                end
            in
              case keySpec of
                LKInt iv => lookupIdx iv
              | LKWild => List.foldr Xdm.append Xdm.empty (Xdm.arrayToList arr)
              | LKNCName k => fail ("XPTY0004", "Cannot look up NCName '" ^ k ^ "' on array", NONE)
              | LKExpr ke =>
                  let val keys = XPathEval.atomize (evalExpr (dc, vars, ns, elemNs, pulRef, ke))
                      fun oneKey a =
                        case #value (XdmAtomic.castBuiltin (a, XdmAtomic.Integer)) of
                          XdmAtomic.AInteger iv => lookupIdx iv
                        | _ => fail ("XPTY0004", "Array lookup key must be xs:integer", NONE)
                  in List.foldr (fn (a, acc) => Xdm.append (oneKey a, acc)) Xdm.empty keys end
            end
        | _ => fail ("XPTY0004", "Lookup '?' requires a map or array", NONE)

      and applyPredicate (dc, vars, ns, elemNs, pulRef, pred : expr, items : Xdm.item list) : Xdm.item list =
        let
          val sz = List.length items
          fun keep ([], _, acc) = List.rev acc
            | keep (it :: rest, pos, acc) =
                let
                  val pDc = XPath.withContextPosition (pos, sz) (XPath.withContextItem it dc)
                  val pVal = evalExpr (pDc, vars, ns, elemNs, pulRef, pred)
                  val matched =
                    case Xdm.toList pVal of
                      [Xdm.Atomic a] =>
                        if isNumericAtomic a then
                          XdmAtomic.compareNumericExact (mkIntFromInt pos, a) = SOME EQUAL
                        else (XPathEval.ebv pVal handle ex => raise fromXPathError ex)
                    | _ => (XPathEval.ebv pVal handle ex => raise fromXPathError ex)
                in
                  keep (rest, pos + 1, if matched then it :: acc else acc)
                end
        in
          keep (items, 1, [])
        end

      (* ---- Generalized XQuery 3.1 FLWOR Evaluation ---- *)

      and evalFlwor (dc, outerVars, ns, elemNs, pulRef, clauses : flwor_clause list, ret : expr) : Xdm.seq =
        let
          (* Each tuple holds only FLWOR-bound variables in newest-first order *)
          fun envFor (tup : (XmlName.qname * Xdm.seq) list) = tup @ outerVars

          fun bindVar (q : XmlName.qname, v : Xdm.seq, tup : (XmlName.qname * Xdm.seq) list) =
            (q, v) :: List.filter (fn (k, _) => not (XmlName.equalExpanded (k, q))) tup

          fun checkVarType (vtOpt : XPathEval.sequence_type option, v : Xdm.seq) : Xdm.seq =
            case vtOpt of
              NONE => v
            | SOME st =>
                if XPathEval.matchSequenceType (st, v) then v
                else fail ("XPTY0004", "FLWOR variable binding does not match declared SequenceType", NONE)

          (* Detect corpus-level FT filter for 'for $x score $s in base[... contains text ...]' *)
          fun tryEvalScoredFor (tup, e : expr) : (Xdm.item * real) list option =
            let
              fun splitFilter ex =
                case stripSpan ex of
                  EPostfix (base, [PPred pred]) => SOME (base, pred)
                | EPath steps =>
                    (case List.rev (List.map stripSpan steps) of
                       EStep {axis, test, preds = [pred]} :: revInit =>
                         let val baseStep = EStep {axis = axis, test = test, preds = []}
                             val basePath = case List.rev (baseStep :: revInit) of [s] => s | ss => EPath ss
                         in SOME (basePath, pred) end
                     | _ => NONE)
                | EStep {axis, test, preds = [pred]} =>
                    SOME (EStep {axis = axis, test = test, preds = []}, pred)
                | _ => NONE
            in
              case splitFilter e of
                SOME (baseE, pred) =>
                  (case stripSpan pred of
                     EFTContains {source, selection, ignore} =>
                       let
                         val vars = envFor tup
                         val candidates = Xdm.toList (evalExpr (dc, vars, ns, elemNs, pulRef, baseE))
                         val sz = List.length candidates
                         fun evalCand (it, pos) =
                           let
                             val cDc = XPath.withContextPosition (pos, sz) (XPath.withContextItem it dc)
                             val srcItems = Xdm.toList (evalExpr (cDc, vars, ns, elemNs, pulRef, source))
                             val ignNodes =
                               case ignore of
                                 NONE => []
                               | SOME igE =>
                                   List.mapPartial (fn Xdm.Node nd => SOME nd | _ => NONE)
                                     (Xdm.toList (evalExpr (cDc, vars, ns, elemNs, pulRef, igE)))
                             val evalSub = fn subE => evalExpr (cDc, vars, ns, elemNs, pulRef, subE)
                             val evaluated =
                               List.map (fn si =>
                                 XQueryFullText.evalContainsItem (#linguistic cfg, evalSub, ignNodes, si, selection)) srcItems
                             val ok = List.exists (fn (b, _, _) => b) evaluated
                             val tf = List.foldl (fn ((b, t, _), acc) => if b then acc + t else acc) 0.0 evaluated
                             val dl = List.foldl (fn ((_, _, l), acc) => acc + l) 0 evaluated
                           in (it, ok, tf, dl) end
                         val results =
                           let
                             fun go ([], _, acc) = List.rev acc
                               | go (c :: cs, p, acc) = go (cs, p + 1, evalCand (c, p) :: acc)
                           in go (candidates, 1, []) end
                         val n = List.length results
                         val df = List.length (List.filter (fn (_, ok, _, _) => ok) results)
                         val totalLen = List.foldl (fn ((_, _, _, dl), acc) => acc + dl) 0 results
                         val avgdl = Real.fromInt totalLen / Real.fromInt (Int.max (1, n))
                       in
                         SOME (List.mapPartial (fn (it, ok, tf, dl) =>
                           if ok then SOME (it, XQueryFullText.bm25Normalize (tf, dl, avgdl, df, n))
                           else NONE) results)
                       end
                   | _ => NONE)
              | NONE => NONE
            end

          fun stepClause (cl : flwor_clause, tuples : (XmlName.qname * Xdm.seq) list list) =
            case cl of
              ForClause bs =>
                List.foldl (fn ({var, varType, allowingEmpty, posVar, scoreVar, expr}, curTups) =>
                  List.concat (List.map (fn tup =>
                    case scoreVar of
                      SOME sv =>
                        (case tryEvalScoredFor (tup, expr) of
                           SOME scoredItems =>
                             if null scoredItems then
                               if allowingEmpty then
                                 let
                                   val t1 = bindVar (var, checkVarType (varType, Xdm.empty), tup)
                                   val t2 = case posVar of SOME pv => bindVar (pv, seqInt (IntInf.fromInt 0), t1) | NONE => t1
                                   val t3 = bindVar (sv, seqDbl 0.0, t2)
                                 in [t3] end
                               else []
                             else
                               let
                                 fun go ([], _, acc) = List.rev acc
                                   | go ((it, sc) :: rest, p, acc) =
                                       let
                                         val t1 = bindVar (var, checkVarType (varType, Xdm.singleton it), tup)
                                         val t2 = case posVar of SOME pv => bindVar (pv, seqInt (IntInf.fromInt p), t1) | NONE => t1
                                         val t3 = bindVar (sv, seqDbl sc, t2)
                                       in go (rest, p + 1, t3 :: acc) end
                               in go (scoredItems, 1, []) end
                         | NONE =>
                             let
                               val () = lastFtScoreRef := 0.0
                               val items = Xdm.toList (evalExpr (dc, envFor tup, ns, elemNs, pulRef, expr))
                               val sc = !lastFtScoreRef
                             in
                               if null items then
                                 if allowingEmpty then
                                   let
                                     val t1 = bindVar (var, checkVarType (varType, Xdm.empty), tup)
                                     val t2 = case posVar of SOME pv => bindVar (pv, seqInt (IntInf.fromInt 0), t1) | NONE => t1
                                     val t3 = bindVar (sv, seqDbl 0.0, t2)
                                   in [t3] end
                                 else []
                               else
                                 let
                                   fun go ([], _, acc) = List.rev acc
                                     | go (it :: rest, p, acc) =
                                         let
                                           val t1 = bindVar (var, checkVarType (varType, Xdm.singleton it), tup)
                                           val t2 = case posVar of SOME pv => bindVar (pv, seqInt (IntInf.fromInt p), t1) | NONE => t1
                                           val t3 = bindVar (sv, seqDbl sc, t2)
                                         in go (rest, p + 1, t3 :: acc) end
                                 in go (items, 1, []) end
                             end)
                    | NONE =>
                        let
                          val items = Xdm.toList (evalExpr (dc, envFor tup, ns, elemNs, pulRef, expr))
                        in
                          if null items then
                            if allowingEmpty then
                              let
                                val t1 = bindVar (var, checkVarType (varType, Xdm.empty), tup)
                                val t2 = case posVar of SOME pv => bindVar (pv, seqInt (IntInf.fromInt 0), t1) | NONE => t1
                              in [t2] end
                            else []
                          else
                            let
                              fun go ([], _, acc) = List.rev acc
                                | go (it :: rest, p, acc) =
                                    let
                                      val t1 = bindVar (var, checkVarType (varType, Xdm.singleton it), tup)
                                      val t2 = case posVar of SOME pv => bindVar (pv, seqInt (IntInf.fromInt p), t1) | NONE => t1
                                    in go (rest, p + 1, t2 :: acc) end
                            in go (items, 1, []) end
                        end) curTups)) tuples bs

            | LetClause bs =>
                List.foldl (fn ({var, varType, scoreVar, expr}, curTups) =>
                  List.map (fn tup =>
                    let
                      val () = lastFtScoreRef := 0.0
                      val v = evalExpr (dc, envFor tup, ns, elemNs, pulRef, expr)
                      val sc = !lastFtScoreRef
                      val t1 =
                        case var of
                          SOME vn => bindVar (vn, checkVarType (varType, v), tup)
                        | NONE => tup
                      val t2 =
                        case scoreVar of
                          SOME sv => bindVar (sv, seqDbl sc, t1)
                        | NONE => t1
                    in t2 end) curTups) tuples bs

            | WindowClause {tumbling, var, varType, expr, startCond, endCond} =>
                List.concat (List.map (fn tup =>
                  let
                    val vec = Vector.fromList (Xdm.toList (evalExpr (dc, envFor tup, ns, elemNs, pulRef, expr)))
                    val n = Vector.length vec
                    fun itemAt idx =
                      if idx >= 1 andalso idx <= n then Xdm.singleton (Vector.sub (vec, idx - 1))
                      else Xdm.empty
                    fun bindWinVars (baseTup, {curItem, posVar, prevItem, nextItem}, idx) =
                      let
                        val t1 = case curItem of SOME q => bindVar (q, itemAt idx, baseTup) | NONE => baseTup
                        val t2 = case posVar of SOME q => bindVar (q, seqInt (IntInf.fromInt idx), t1) | NONE => t1
                        val t3 = case prevItem of SOME q => bindVar (q, itemAt (idx - 1), t2) | NONE => t2
                        val t4 = case nextItem of SOME q => bindVar (q, itemAt (idx + 1), t3) | NONE => t3
                      in t4 end
                    fun sliceSeq (s, e) =
                      let
                        fun loop k acc = if k > e then List.rev acc else loop (k + 1) (Vector.sub (vec, k - 1) :: acc)
                      in Xdm.fromList (loop s []) end
                    fun startMatches idx =
                      let
                        val sTup = bindWinVars (tup, {curItem = #curItem startCond, posVar = #posVar startCond,
                                                      prevItem = #prevItem startCond, nextItem = #nextItem startCond}, idx)
                        val ok = XPathEval.ebv (evalExpr (dc, envFor sTup, ns, elemNs, pulRef, #whenExpr startCond))
                      in (ok, sTup) end

                    fun findEnd (sTup, ec, j) =
                      if j > n then NONE
                      else
                        let
                          val eTup = bindWinVars (sTup, {curItem = #curItem ec, posVar = #posVar ec,
                                                         prevItem = #prevItem ec, nextItem = #nextItem ec}, j)
                          val ok = XPathEval.ebv (evalExpr (dc, envFor eTup, ns, elemNs, pulRef, #whenExpr ec))
                        in
                          if ok then SOME (j, eTup)
                          else findEnd (sTup, ec, j + 1)
                        end

                    fun scan i acc =
                      if i > n then List.rev acc
                      else
                        let val (sOk, sTup) = startMatches i
                        in
                          if not sOk then scan (i + 1) acc
                          else
                            case endCond of
                              NONE =>
                                (* Tumbling window with no end clause: runs up to next start - 1 or n *)
                                let
                                  fun nextStart k =
                                    if k > n then n + 1
                                    else if #1 (startMatches k) then k
                                    else nextStart (k + 1)
                                  val nxt = nextStart (i + 1)
                                  val winSeq = checkVarType (varType, sliceSeq (i, nxt - 1))
                                  val outTup = bindVar (var, winSeq, sTup)
                                in
                                  scan nxt (outTup :: acc)
                                end
                            | SOME ec =>
                                (case findEnd (sTup, ec, i) of
                                   SOME (j, eTup) =>
                                     let
                                       val winSeq = checkVarType (varType, sliceSeq (i, j))
                                       val outTup = bindVar (var, winSeq, eTup)
                                       val nextI = if tumbling then j + 1 else i + 1
                                     in scan nextI (outTup :: acc) end
                                 | NONE =>
                                     if #only ec then
                                       if tumbling then List.rev acc else scan (i + 1) acc
                                     else
                                       let
                                         val eTup = bindWinVars (sTup, {curItem = #curItem ec, posVar = #posVar ec,
                                                                        prevItem = #prevItem ec, nextItem = #nextItem ec}, n)
                                         val winSeq = checkVarType (varType, sliceSeq (i, n))
                                         val outTup = bindVar (var, winSeq, eTup)
                                       in
                                         if tumbling then List.rev (outTup :: acc)
                                         else scan (i + 1) (outTup :: acc)
                                       end)
                        end
                  in
                    scan 1 []
                  end) tuples)

            | WhereClause wExpr =>
                List.filter (fn tup =>
                  XPathEval.ebv (evalExpr (dc, envFor tup, ns, elemNs, pulRef, wExpr))
                  handle ex => raise fromXPathError ex) tuples

            | GroupByClause specs =>
                let
                  (* Step 1: evaluate optional := initExpr on every tuple *)
                  val prepped =
                    List.map (fn tup =>
                      List.foldl (fn ({var, varType, initExpr, ...}, cur) =>
                        case initExpr of
                          NONE => cur
                        | SOME ie =>
                            let val v = checkVarType (varType, evalExpr (dc, envFor cur, ns, elemNs, pulRef, ie))
                            in bindVar (var, v, cur) end) tup specs) tuples

                  fun getCollation cmpOpt =
                    case cmpOpt of
                      NONE => defaultCmp
                    | SOME uri => (XPathEval.compareWithCollation uri handle ex => raise fromXPathError ex)

                  fun atomKey (tup, {var, collation, ...}) =
                    let
                      val v = evalVar (dc, envFor tup, var, pulRef)
                      val atoms = XPathEval.atomize v
                    in
                      case atoms of
                        [] => (NONE, getCollation collation)
                      | [a] => (SOME a, getCollation collation)
                      | _ => fail ("XPTY0004", "Grouping variable '$" ^ XmlName.qualifiedName var ^ "' must evaluate to at most one atomic value", NONE)
                    end

                  fun sameGroupKey ([], []) = true
                    | sameGroupKey ((NONE, _) :: xs, (NONE, _) :: ys) = sameGroupKey (xs, ys)
                    | sameGroupKey ((SOME a, cmp) :: xs, (SOME b, _) :: ys) =
                        ((isNaNAtomic a andalso isNaNAtomic b) orelse
                         (XPathEval.valueCompare cmp ("eq", a, b) handle _ => false))
                        andalso sameGroupKey (xs, ys)
                    | sameGroupKey _ = false

                  (* Insert each tuple into matching group, preserving first-seen group order *)
                  val groupsRev = ref ([] : ((XdmAtomic.atomic option * (string * string -> order)) list * (XmlName.qname * Xdm.seq) list list ref) list)
                  val () =
                    List.app (fn tup =>
                      let val key = List.map (fn sp => atomKey (tup, sp)) specs
                      in
                        case List.find (fn (gk, _) => sameGroupKey (gk, key)) (!groupsRev) of
                          SOME (_, bucket) => bucket := tup :: !bucket
                        | NONE => groupsRev := (key, ref [tup]) :: !groupsRev
                      end) prepped

                  val gVarNames = List.map #var specs
                  fun isGVar q = List.exists (fn g => XmlName.equalExpanded (g, q)) gVarNames

                  fun buildGroupTuple (key, bucket) =
                    let
                      val members = List.rev (!bucket)
                      (* Collect all non-grouping variable names across tuple stream *)
                      val nonGNames =
                        case members of
                          [] => []
                        | first :: _ =>
                            List.mapPartial (fn (k, _) => if isGVar k then NONE else SOME k) first
                      val gBindings =
                        ListPair.map (fn (sp, (aOpt, _)) =>
                          (#var sp, case aOpt of NONE => Xdm.empty | SOME a => seqAtomic a)) (specs, key)
                      val ngBindings =
                        List.map (fn k =>
                          let
                            val seqs = List.map (fn m =>
                              case List.find (fn (mk, _) => XmlName.equalExpanded (mk, k)) m of
                                SOME (_, v) => v
                              | NONE => Xdm.empty) members
                          in (k, List.foldr Xdm.append Xdm.empty seqs) end) nonGNames
                    in
                      gBindings @ ngBindings
                    end
                in
                  List.map buildGroupTuple (List.rev (!groupsRev))
                end

            | OrderByClause {specs, ...} =>
                let
                  val keyed =
                    List.map (fn tup =>
                      let
                        val keys =
                          List.map (fn {expr, ascending, emptyOrder, collation} =>
                            let
                              val atoms = XPathEval.atomize (evalExpr (dc, envFor tup, ns, elemNs, pulRef, expr))
                              val aOpt =
                                case atoms of
                                  [] => NONE
                                | [a] => if isNaNAtomic a then NONE else SOME a
                                | _ => fail ("XPTY0004", "Order-by key must evaluate to at most one atomic value", NONE)
                              val cmp =
                                case collation of
                                  NONE => defaultCmp
                                | SOME uri => (XPathEval.compareWithCollation uri handle ex => raise fromXPathError ex)
                              val effEmp = Option.getOpt (emptyOrder, #emptyOrder settings)
                            in (aOpt, ascending, effEmp, cmp) end) specs
                      in (tup, keys) end) tuples

                  fun cmpKeys ([], []) = EQUAL
                    | cmpKeys ((aOpt, asc, emp, cmp) :: xs, (bOpt, _, _, _) :: ys) =
                        let
                          val ord =
                            case (aOpt, bOpt) of
                              (NONE, NONE) => EQUAL
                            | (NONE, SOME _) =>
                                (case (emp, asc) of
                                   (EmptyLeast, true) => LESS
                                 | (EmptyLeast, false) => GREATER
                                 | (EmptyGreatest, true) => GREATER
                                 | (EmptyGreatest, false) => LESS)
                            | (SOME _, NONE) =>
                                (case (emp, asc) of
                                   (EmptyLeast, true) => GREATER
                                 | (EmptyLeast, false) => LESS
                                 | (EmptyGreatest, true) => LESS
                                 | (EmptyGreatest, false) => GREATER)
                            | (SOME a, SOME b) =>
                                let
                                  val raw =
                                    if XPathEval.valueCompare cmp ("eq", a, b) then EQUAL
                                    else if XPathEval.valueCompare cmp ("lt", a, b) then LESS
                                    else GREATER
                                in
                                  if asc then raw
                                  else (case raw of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL)
                                end
                        in
                          case ord of
                            EQUAL => cmpKeys (xs, ys)
                          | other => other
                        end
                    | cmpKeys _ = EQUAL

                  (* Stable merge sort *)
                  fun merge ([], ys) = ys
                    | merge (xs, []) = xs
                    | merge (x :: xs, y :: ys) =
                        if cmpKeys (#2 x, #2 y) <> GREATER then x :: merge (xs, y :: ys)
                        else y :: merge (x :: xs, ys)
                  fun msort [] = []
                    | msort [x] = [x]
                    | msort xs =
                        let
                          val h = List.length xs div 2
                        in merge (msort (List.take (xs, h)), msort (List.drop (xs, h))) end
                in
                  List.map #1 (msort keyed)
                end

            | CountClause v =>
                let
                  fun go ([], _, acc) = List.rev acc
                    | go (tup :: rest, idx, acc) =
                        go (rest, idx + 1, bindVar (v, seqInt (IntInf.fromInt idx), tup) :: acc)
                in go (tuples, 1, []) end

          val finalTuples = List.foldl stepClause [[]] clauses
          val pieces = List.map (fn tup => evalExpr (dc, envFor tup, ns, elemNs, pulRef, ret)) finalTuples
        in
          List.foldr Xdm.append Xdm.empty pieces
        end

      (* ---- Direct Element Evaluation ---- *)

      and evalDirElem (dc, vars, outerNs, outerElemNs, pulRef, {name, nsDecls, attrs, content} : dir_elem) : Xdm.node =
        let
          val localNsStrings : (string * string) list =
            List.mapPartial (fn (SOME p, u) => SOME (p, u) | (NONE, _) => NONE) nsDecls @ outerNs
          val inScopeElemNs : (string option * string) list =
            let
              fun addOuter ((p, u), acc) =
                if List.exists (fn (p2, _) => p2 = p) acc then acc else (p, u) :: acc
            in
              List.foldl addOuter nsDecls outerElemNs
            end
          val directAttrs =
            List.map (fn {name = an, parts} =>
              let
                val pieceStrs =
                  List.map (fn DirAttrText s => s
                             | DirAttrExpr e =>
                                 String.concatWith " "
                                   (List.map XdmAtomic.canonicalString
                                     (XPathEval.atomize (evalExpr (dc, vars, localNsStrings, inScopeElemNs, pulRef, e))))) parts
              in
                Xdm.makeAttribute {name = an, value = String.concat pieceStrs}
              end) attrs

          val dynItemsRev = ref ([] : Xdm.item list)
          val () =
            List.app (fn c =>
              case c of
                DirText s => if s <> "" then dynItemsRev := Xdm.Node (Xdm.makeText s) :: !dynItemsRev else ()
              | DirCData s => if s <> "" then dynItemsRev := Xdm.Node (Xdm.makeText s) :: !dynItemsRev else ()
              | DirElem ch => dynItemsRev := Xdm.Node (evalDirElem (dc, vars, localNsStrings, inScopeElemNs, pulRef, ch)) :: !dynItemsRev
              | DirComment s => dynItemsRev := Xdm.Node (Xdm.makeComment s) :: !dynItemsRev
              | DirPI {target, data} => dynItemsRev := Xdm.Node (Xdm.makePI {target = target, data = data}) :: !dynItemsRev
              | DirEnclosed e =>
                  let val vs = Xdm.toList (evalExpr (dc, vars, localNsStrings, inScopeElemNs, pulRef, e))
                  in dynItemsRev := List.revAppend (vs, !dynItemsRev) end) content

          val (encAttrs, encNs, kids) =
            evalNodeContentItems (#copyNs settings, inScopeElemNs, List.rev (!dynItemsRev))
          val allAttrs = directAttrs @ encAttrs
          val () =
            let
              fun chk [] = ()
                | chk (a :: rest) =
                    let val q1 = Option.valOf (Xdm.nodeName a)
                    in
                      if List.exists (fn b => XmlName.equalExpanded (q1, Option.valOf (Xdm.nodeName b))) rest then
                        fail ("XQDY0025", "Duplicate attribute '" ^ XmlName.qualifiedName q1 ^ "'", NONE)
                      else chk rest
                    end
            in chk allAttrs end
          val elemNs =
            let
              val rawNs = inScopeElemNs @ encNs
              val withSelf =
                case (#prefix name, #uri name) of
                  (SOME p, SOME u) =>
                    if List.exists (fn (SOME p2, _) => p2 = p | _ => false) rawNs then rawNs
                    else (SOME p, u) :: rawNs
                | (NONE, SOME u) =>
                    if List.exists (fn (NONE, _) => true | _ => false) rawNs then rawNs
                    else (NONE, u) :: rawNs
                | _ => rawNs
            in
              List.foldl (fn (a, acc) =>
                case Xdm.nodeName a of
                  SOME q =>
                    (case (#prefix q, #uri q) of
                       (SOME "xml", _) => acc
                     | (SOME p, SOME u) =>
                         if List.exists (fn (SOME p2, _) => p2 = p | _ => false) acc then acc
                         else (SOME p, u) :: acc
                     | _ => acc)
                | NONE => acc) withSelf allAttrs
            end
        in
          if not (#inherit (#copyNs settings)) andalso not (null elemNs) andalso not (null kids) then
            buildNoInheritElement (name, allAttrs, elemNs, kids, #baseUri settings)
          else
            Xdm.makeElement {
              name = name,
              attributes = allAttrs,
              namespaces = elemNs,
              children = kids,
              baseUri = #baseUri settings
            }
        end

      (* ---- Computed Constructor Evaluation ---- *)

      and evalCompCtor (dc, vars, ns, elemNs, pulRef, cc : comp_ctor) : Xdm.seq =
        let
          fun resolveName (defaultUri, cn) =
            case cn of
              CompNameStatic q => q
            | CompNameExpr e =>
                (case XPathEval.atomize (evalExpr (dc, vars, ns, elemNs, pulRef, e)) of
                   [a] => resolveDynamicQName (defaultUri, a, ns)
                 | _ => fail ("XPTY0004", "Computed constructor name expression must yield a single atomic value", NONE))
          fun atomString e =
            String.concatWith " " (List.map XdmAtomic.canonicalString (XPathEval.atomize (evalExpr (dc, vars, ns, elemNs, pulRef, e))))
        in
          case cc of
            CompDoc e =>
              let
                val items = Xdm.toList (evalExpr (dc, vars, ns, elemNs, pulRef, e))
                val (attrs, nsNodes, kids) = evalNodeContentItems (#copyNs settings, [], items)
              in
                if not (null attrs) orelse not (null nsNodes) then
                  fail ("XPTY0004", "Document constructor cannot contain attribute or namespace nodes", NONE)
                else
                  Xdm.singleton (Xdm.Node (Xdm.makeDocument {baseUri = #baseUri settings, children = kids}))
              end
          | CompElem {name, content} =>
              let
                val q = resolveName (#defaultElemNs settings, name)
                val items = case content of NONE => [] | SOME e => Xdm.toList (evalExpr (dc, vars, ns, elemNs, pulRef, e))
                val (attrs, encNs, kids) = evalNodeContentItems (#copyNs settings, [], items)
                val baseNs =
                  case (#prefix q, #uri q) of
                    (SOME p, SOME u) => (SOME p, u) :: encNs
                  | (NONE, SOME u) => (NONE, u) :: encNs
                  | _ => encNs
                val outNs =
                  List.foldl (fn (a, acc) =>
                    case Xdm.nodeName a of
                      SOME aq =>
                        (case (#prefix aq, #uri aq) of
                           (SOME "xml", _) => acc
                         | (SOME p, SOME u) =>
                             if List.exists (fn (SOME p2, _) => p2 = p | _ => false) acc then acc
                             else (SOME p, u) :: acc
                         | _ => acc)
                    | NONE => acc) baseNs attrs
              in
                Xdm.singleton (Xdm.Node (Xdm.makeElement {
                  name = q, attributes = attrs, namespaces = outNs,
                  children = kids, baseUri = #baseUri settings
                }))
              end
          | CompAttr {name, content} =>
              let
                val q = resolveName (NONE, name)
                val () =
                  if (#prefix q = NONE andalso #localName q = "xmlns") orelse #prefix q = SOME "xmlns" then
                    fail ("XQDY0044", "Attribute name cannot be 'xmlns' or use prefix 'xmlns'", NONE)
                  else ()
                val v = case content of NONE => "" | SOME e => atomString e
              in
                Xdm.singleton (Xdm.Node (Xdm.makeAttribute {name = q, value = v}))
              end
          | CompNs {prefix, uri} =>
              let
                val pStr =
                  case prefix of
                    CompNameStatic q => #localName q
                  | CompNameExpr e => atomString e
                val uStr = atomString uri
                val () =
                  if pStr = "xmlns" orelse (pStr = "xml" andalso uStr <> xmlNs) orelse (pStr <> "xml" andalso uStr = xmlNs) then
                    fail ("XQDY0101", "Invalid namespace constructor binding '" ^ pStr ^ "' = '" ^ uStr ^ "'", NONE)
                  else if pStr <> "" andalso not (XmlName.isNCName pStr) then
                    fail ("XQDY0074", "Invalid namespace prefix '" ^ pStr ^ "'", NONE)
                  else if pStr <> "" andalso uStr = "" then
                    fail ("XQDY0101", "Cannot bind non-empty prefix '" ^ pStr ^ "' to empty URI", NONE)
                  else ()
              in
                Xdm.singleton (Xdm.Node (Xdm.makeNamespace {
                  prefix = if pStr = "" then NONE else SOME pStr,
                  uri = uStr
                }))
              end
          | CompText e =>
              let val atoms = XPathEval.atomize (evalExpr (dc, vars, ns, elemNs, pulRef, e))
              in
                if null atoms then Xdm.empty
                else Xdm.singleton (Xdm.Node (Xdm.makeText (String.concatWith " " (List.map XdmAtomic.canonicalString atoms))))
              end
          | CompComment e =>
              let
                val s = atomString e
                val () =
                  if String.isSubstring "--" s orelse (size s > 0 andalso String.sub (s, size s - 1) = #"-") then
                    fail ("XQDY0072", "Comment content cannot contain '--' or end with '-'", NONE)
                  else ()
              in
                Xdm.singleton (Xdm.Node (Xdm.makeComment s))
              end
          | CompPI {target, content} =>
              let
                val tStr =
                  case target of
                    CompNameStatic q => #localName q
                  | CompNameExpr e => atomString e
                val () =
                  if not (XmlName.isNCName tStr) orelse String.map Char.toLower tStr = "xml" then
                    fail ("XQDY0064", "Invalid processing instruction target '" ^ tStr ^ "'", NONE)
                  else ()
                val raw = case content of NONE => "" | SOME e => atomString e
                val () =
                  if String.isSubstring "?>" raw then
                    fail ("XQDY0026", "Processing instruction content cannot contain '?>'", NONE)
                  else ()
                (* Strip leading whitespace per XQuery 3.1 section 3.9.3.5 *)
                val n = size raw
                fun skipLead i = if i < n andalso Char.isSpace (String.sub (raw, i)) then skipLead (i + 1) else i
                val data = String.extract (raw, skipLead 0, NONE)
              in
                Xdm.singleton (Xdm.Node (Xdm.makePI {target = tStr, data = data}))
              end
        end

      (* ---- Update 3.0 Runtime Evaluation ---- *)

      and evalUpdate (dc, vars, ns, elemNs, pulRef, upd : update_expr) : Xdm.seq =
        let
          fun addPrim pr = pulRef := XQueryUpdate.mergePul (!pulRef, [pr])
          fun evU e = evalExpr (dc, vars, ns, elemNs, pulRef, e)
          fun singleNode (s : Xdm.seq, emptyCode : string, typeCode : string, msg : string) : Xdm.node =
            case Xdm.toList s of
              [] => fail (emptyCode, msg, NONE)
            | [Xdm.Node n] => n
            | _ => fail (typeCode, msg, NONE)

          fun splitInsertSource (items : Xdm.item list) : Xdm.node list * Xdm.node list =
            let
              val (attrs, _, kids) = evalNodeContentItems (#copyNs settings, [], items)
            in (attrs, kids) end
        in
          case upd of
            UpdInsert {source, pos, target} =>
              let
                val srcItems = Xdm.toList (evU source)
                val (attrs, kids) = splitInsertSource srcItems
                val tgtSeq = evU target
              in
                case pos of
                  InsertInto =>
                    let val t = singleNode (tgtSeq, "XUDY0027", "XUTY0005", "Insert into requires a single element or document target")
                    in
                      case Xdm.nodeKind t of
                        Xdm.ElementNode =>
                          (if not (null attrs) then addPrim (XQueryUpdate.PInsertAttrs {target = t, attrs = attrs}) else ();
                           if not (null kids) then addPrim (XQueryUpdate.PInsertInto {target = t, content = kids}) else ();
                           Xdm.empty)
                      | Xdm.DocumentNode =>
                          if not (null attrs) then fail ("XUTY0022", "Cannot insert attribute node into document node", NONE)
                          else (if not (null kids) then addPrim (XQueryUpdate.PInsertInto {target = t, content = kids}) else (); Xdm.empty)
                      | _ => fail ("XUTY0005", "Insert into target must be an element or document node", NONE)
                    end
                | InsertFirst =>
                    let val t = singleNode (tgtSeq, "XUDY0027", "XUTY0005", "Insert as first into requires element or document target")
                    in
                      case Xdm.nodeKind t of
                        Xdm.ElementNode =>
                          (if not (null attrs) then addPrim (XQueryUpdate.PInsertAttrs {target = t, attrs = attrs}) else ();
                           if not (null kids) then addPrim (XQueryUpdate.PInsertFirst {target = t, content = kids}) else ();
                           Xdm.empty)
                      | Xdm.DocumentNode =>
                          if not (null attrs) then fail ("XUTY0022", "Cannot insert attribute node into document node", NONE)
                          else (if not (null kids) then addPrim (XQueryUpdate.PInsertFirst {target = t, content = kids}) else (); Xdm.empty)
                      | _ => fail ("XUTY0005", "Insert as first target must be element or document node", NONE)
                    end
                | InsertLast =>
                    let val t = singleNode (tgtSeq, "XUDY0027", "XUTY0005", "Insert as last into requires element or document target")
                    in
                      case Xdm.nodeKind t of
                        Xdm.ElementNode =>
                          (if not (null attrs) then addPrim (XQueryUpdate.PInsertAttrs {target = t, attrs = attrs}) else ();
                           if not (null kids) then addPrim (XQueryUpdate.PInsertLast {target = t, content = kids}) else ();
                           Xdm.empty)
                      | Xdm.DocumentNode =>
                          if not (null attrs) then fail ("XUTY0022", "Cannot insert attribute node into document node", NONE)
                          else (if not (null kids) then addPrim (XQueryUpdate.PInsertLast {target = t, content = kids}) else (); Xdm.empty)
                      | _ => fail ("XUTY0005", "Insert as last target must be element or document node", NONE)
                    end
                | InsertBefore =>
                    let val t = singleNode (tgtSeq, "XUDY0027", "XUTY0006", "Insert before requires a single child node target")
                    in
                      case Xdm.nodeKind t of
                        Xdm.DocumentNode => fail ("XUTY0006", "Cannot insert before a document node", NONE)
                      | Xdm.AttributeNode => fail ("XUTY0006", "Cannot insert before an attribute node", NONE)
                      | Xdm.NamespaceNode => fail ("XUTY0006", "Cannot insert before a namespace node", NONE)
                      | _ =>
                          (case Xdm.parent t of
                             NONE => fail ("XUDY0029", "Insert before target has no parent", NONE)
                           | SOME p =>
                               (if not (null attrs) then
                                  if Xdm.nodeKind p = Xdm.ElementNode then
                                    addPrim (XQueryUpdate.PInsertAttrs {target = p, attrs = attrs})
                                  else fail ("XUTY0022", "Cannot insert attribute into document parent", NONE)
                                else ();
                                if not (null kids) then addPrim (XQueryUpdate.PInsertBefore {target = t, content = kids}) else ();
                                Xdm.empty))
                    end
                | InsertAfter =>
                    let val t = singleNode (tgtSeq, "XUDY0027", "XUTY0006", "Insert after requires a single child node target")
                    in
                      case Xdm.nodeKind t of
                        Xdm.DocumentNode => fail ("XUTY0006", "Cannot insert after a document node", NONE)
                      | Xdm.AttributeNode => fail ("XUTY0006", "Cannot insert after an attribute node", NONE)
                      | Xdm.NamespaceNode => fail ("XUTY0006", "Cannot insert after a namespace node", NONE)
                      | _ =>
                          (case Xdm.parent t of
                             NONE => fail ("XUDY0029", "Insert after target has no parent", NONE)
                           | SOME p =>
                               (if not (null attrs) then
                                  if Xdm.nodeKind p = Xdm.ElementNode then
                                    addPrim (XQueryUpdate.PInsertAttrs {target = p, attrs = attrs})
                                  else fail ("XUTY0022", "Cannot insert attribute into document parent", NONE)
                                else ();
                                if not (null kids) then addPrim (XQueryUpdate.PInsertAfter {target = t, content = kids}) else ();
                                Xdm.empty))
                    end
              end

          | UpdDelete targetE =>
              let
                val items = Xdm.toList (evU targetE)
                val () =
                  List.app (fn it =>
                    case it of
                      Xdm.Node n =>
                        (case Xdm.parent n of
                           SOME _ => addPrim (XQueryUpdate.PDelete {target = n})
                         | NONE => ()) (* deleting parentless node is a no-op per XUF 3.0 *)
                    | _ => fail ("XUTY0007", "Delete target must be a sequence of nodes", NONE)) items
              in Xdm.empty end

          | UpdReplaceNode {target, replacement} =>
              let
                val t = singleNode (evU target, "XUDY0027", "XUTY0008", "Replace node requires a single target node")
                val () =
                  case Xdm.parent t of
                    NONE => fail ("XUDY0009", "Replace node target has no parent", NONE)
                  | SOME _ => ()
                val repItems = Xdm.toList (evU replacement)
                val (repAttrs, repKids) = splitInsertSource repItems
              in
                case Xdm.nodeKind t of
                  Xdm.AttributeNode =>
                    if not (null repKids) then
                      fail ("XUTY0011", "Attribute node can only be replaced by attribute nodes", NONE)
                    else (addPrim (XQueryUpdate.PReplaceNode {target = t, replacement = repAttrs}); Xdm.empty)
                | Xdm.ElementNode =>
                    if not (null repAttrs) then
                      fail ("XUTY0010", "Non-attribute node cannot be replaced by attribute nodes", NONE)
                    else (addPrim (XQueryUpdate.PReplaceNode {target = t, replacement = repKids}); Xdm.empty)
                | Xdm.TextNode =>
                    if not (null repAttrs) then fail ("XUTY0010", "Text node cannot be replaced by attribute nodes", NONE)
                    else (addPrim (XQueryUpdate.PReplaceNode {target = t, replacement = repKids}); Xdm.empty)
                | Xdm.CommentNode =>
                    if not (null repAttrs) then fail ("XUTY0010", "Comment node cannot be replaced by attribute nodes", NONE)
                    else (addPrim (XQueryUpdate.PReplaceNode {target = t, replacement = repKids}); Xdm.empty)
                | Xdm.PINode =>
                    if not (null repAttrs) then fail ("XUTY0010", "PI node cannot be replaced by attribute nodes", NONE)
                    else (addPrim (XQueryUpdate.PReplaceNode {target = t, replacement = repKids}); Xdm.empty)
                | _ => fail ("XUTY0008", "Cannot replace document or namespace node", NONE)
              end

          | UpdReplaceValue {target, replacement} =>
              let
                val t = singleNode (evU target, "XUDY0027", "XUTY0008", "Replace value requires a single target node")
                val repStr = String.concatWith " " (List.map XdmAtomic.canonicalString (XPathEval.atomize (evU replacement)))
              in
                case Xdm.nodeKind t of
                  Xdm.ElementNode =>
                    (addPrim (XQueryUpdate.PReplaceElemContent {target = t, textOpt = if repStr = "" then NONE else SOME repStr}); Xdm.empty)
                | Xdm.AttributeNode => (addPrim (XQueryUpdate.PReplaceValue {target = t, value = repStr}); Xdm.empty)
                | Xdm.TextNode => (addPrim (XQueryUpdate.PReplaceValue {target = t, value = repStr}); Xdm.empty)
                | Xdm.CommentNode => (addPrim (XQueryUpdate.PReplaceValue {target = t, value = repStr}); Xdm.empty)
                | Xdm.PINode => (addPrim (XQueryUpdate.PReplaceValue {target = t, value = repStr}); Xdm.empty)
                | _ => fail ("XUTY0008", "Cannot replace value of document or namespace node", NONE)
              end

          | UpdRename {target, newName} =>
              let
                val t = singleNode (evU target, "XUDY0027", "XUTY0012", "Rename requires a single element, attribute, or PI node")
                val defUri = if Xdm.nodeKind t = Xdm.ElementNode then #defaultElemNs settings else NONE
                val nm =
                  case XPathEval.atomize (evU newName) of
                    [a] => resolveDynamicQName (defUri, a, ns)
                  | _ => fail ("XPTY0004", "Rename new name must evaluate to a single atomic value", NONE)
              in
                case Xdm.nodeKind t of
                  Xdm.ElementNode => (addPrim (XQueryUpdate.PRename {target = t, newName = nm}); Xdm.empty)
                | Xdm.AttributeNode => (addPrim (XQueryUpdate.PRename {target = t, newName = nm}); Xdm.empty)
                | Xdm.PINode =>
                    if #uri nm <> NONE orelse String.map Char.toLower (#localName nm) = "xml" then
                      fail ("XQDY0064", "Invalid processing-instruction rename target", NONE)
                    else (addPrim (XQueryUpdate.PRename {target = t, newName = nm}); Xdm.empty)
                | _ => fail ("XUTY0012", "Rename target must be an element, attribute, or PI node", NONE)
              end

          | UpdTransform {copies, modify, ret} =>
              let
                (* Copy each source node into a fresh TinyTree *)
                val (copiedBindings, copiedTreeIds) =
                  List.foldr (fn ((vName, srcE), (bAcc, idAcc)) =>
                    let
                      val orig = singleNode (evU srcE, "XUTY0013", "XUTY0013", "Copy source must evaluate to a single node")
                      val cp = Xdm.copySubtree orig
                    in ((vName, cp) :: bAcc, Xdm.treeId cp :: idAcc) end) ([], []) copies
                val modVars = List.map (fn (v, n) => (v, Xdm.singleton (Xdm.Node n))) copiedBindings @ vars
                val localPul = ref XQueryUpdate.emptyPul
                val _ = evalExpr (dc, modVars, ns, elemNs, localPul, modify)
                val () = XQueryUpdate.checkCopiedTargets (copiedTreeIds, !localPul)
                val () = XQueryUpdate.validatePulConflicts (!localPul)
                val updatedVars =
                  List.map (fn (v, cp) =>
                    (v, Xdm.singleton (Xdm.Node (XQueryUpdate.applyUpdates (#schema cfg) (!localPul) cp))))
                    copiedBindings @ vars
              in
                evalExpr (dc, updatedVars, ns, elemNs, pulRef, ret)
              end

          | UpdTransformWith {source, modify} =>
              let
                val orig = singleNode (evU source, "XUTY0013", "XUTY0013", "transform with source must evaluate to a single node")
                val cp = Xdm.copySubtree orig
                val localPul = ref XQueryUpdate.emptyPul
                val modDc = XPath.withContextPosition (1, 1) (XPath.withContextItem (Xdm.Node cp) dc)
                val _ = evalExpr (modDc, vars, ns, elemNs, localPul, modify)
                val () = XQueryUpdate.checkCopiedTargets ([Xdm.treeId cp], !localPul)
                val () = XQueryUpdate.validatePulConflicts (!localPul)
                val updated = XQueryUpdate.applyUpdates (#schema cfg) (!localPul) cp
              in
                Xdm.singleton (Xdm.Node updated)
              end
        end

      (* ---- Core Expression Evaluator ---- *)

      and evalExpr (dc : XPath.dynamic_context, vars : (XmlName.qname * Xdm.seq) list, ns : (string * string) list, elemNs : (string option * string) list, pulRef : XQueryUpdate.pul ref, e : expr) : Xdm.seq =
        let
          fun ev sub = evalExpr (dc, vars, ns, elemNs, pulRef, sub)
        in
          case e of
            ESpanned (inner, sp) =>
              (ev inner
               handle XQueryError {code, message, span = NONE} =>
                        raise XQueryError {code = code, message = message, span = SOME sp}
                    | ex => raise fromXPathError ex)
          | ELit (LitInt iv) => seqInt iv
          | ELit (LitDec d) => seqAtomic (mkDec d)
          | ELit (LitDbl r) => seqDbl r
          | ELit (LitStr s) => seqStr s
          | EVar q => evalVar (dc, vars, q, pulRef)
          | EContextItem =>
              (case XPath.contextItemOf dc of
                 SOME it => Xdm.singleton it
               | NONE => fail ("XPDY0002", "Context item is absent", NONE))
          | ESeq es =>
              List.foldr (fn (sub, acc) => Xdm.append (ev sub, acc)) Xdm.empty es
          | EFlwor {clauses, ret} => evalFlwor (dc, vars, ns, elemNs, pulRef, clauses, ret)
          | EQuant {every, bindings, sat} =>
              let
                fun loop (curVars, []) = (XPathEval.ebv (evalExpr (dc, curVars, ns, elemNs, pulRef, sat)) handle ex => raise fromXPathError ex)
                  | loop (curVars, (v, vtOpt, bExpr) :: more) =
                      let val items = Xdm.toList (evalExpr (dc, curVars, ns, elemNs, pulRef, bExpr))
                          fun bindIt it =
                            let
                              val s = Xdm.singleton it
                              val checked =
                                case vtOpt of
                                  NONE => s
                                | SOME st => if XPathEval.matchSequenceType (st, s) then s else fail ("XPTY0004", "Quantified variable type mismatch", NONE)
                            in (v, checked) :: curVars end
                      in
                        if every then List.all (fn it => loop (bindIt it, more)) items
                        else List.exists (fn it => loop (bindIt it, more)) items
                      end
              in seqBool (loop (vars, bindings)) end
          | EIf {cond, thenE, elseE} =>
              if (XPathEval.ebv (ev cond) handle ex => raise fromXPathError ex) then ev thenE else ev elseE
          | ESwitch {expr, cases, default} =>
              let
                val tgtAtoms = XPathEval.atomize (ev expr)
                val tgtSeq = Xdm.fromList (List.map Xdm.Atomic tgtAtoms)
                val () = if List.length tgtAtoms > 1 then fail ("XPTY0004", "switch operand must atomize to at most one value", NONE) else ()
                fun tryCases [] = ev default
                  | tryCases ((ops, resE) :: rest) =
                      let
                        val matched =
                          List.exists (fn oE =>
                            let
                              val oAtoms = XPathEval.atomize (ev oE)
                              val () = if List.length oAtoms > 1 then fail ("XPTY0004", "switch case operand must be singleton", NONE) else ()
                            in
                              XPathEval.deepEqual defaultCmp (tgtSeq, Xdm.fromList (List.map Xdm.Atomic oAtoms))
                            end) ops
                      in
                        if matched then ev resE else tryCases rest
                      end
              in tryCases cases end
          | ETypeswitch {expr, cases, default} =>
              let
                val v = ev expr
                fun tryCases [] =
                      let val vs = case #var default of SOME q => (q, v) :: vars | NONE => vars
                      in evalExpr (dc, vs, ns, elemNs, pulRef, #body default) end
                  | tryCases ({var, types, body} :: rest) =
                      if List.exists (fn st => XPathEval.matchSequenceType (st, v)) types then
                        let val vs = case var of SOME q => (q, v) :: vars | NONE => vars
                        in evalExpr (dc, vs, ns, elemNs, pulRef, body) end
                      else tryCases rest
              in tryCases cases end
          | ETryCatch {body, catches} =>
              (ev body
               handle ex =>
                 let
                   val (errCode, errDesc, errSpan) =
                     case fromXPathError ex of
                       XQueryError {code, message, span} => (code, message, span)
                     | other => raise other
                   fun findHandler [] = raise ex
                     | findHandler ({codes, body = cb} :: rest) =
                         if List.exists (fn nt => matchesNameTest (nt, errCode)) codes then
                           let
                             val qCode = {uri = SOME errNs, localName = "code", prefix = SOME "err"}
                             val qDesc = {uri = SOME errNs, localName = "description", prefix = SOME "err"}
                             val qVal = {uri = SOME errNs, localName = "value", prefix = SOME "err"}
                             val qMod = {uri = SOME errNs, localName = "module", prefix = SOME "err"}
                             val qLine = {uri = SOME errNs, localName = "line-number", prefix = SOME "err"}
                             val qCol = {uri = SOME errNs, localName = "column-number", prefix = SOME "err"}
                             val (lnSeq, colSeq) =
                               case errSpan of
                                 SOME sp => (seqInt (IntInf.fromInt (#line (#startPos sp))), seqInt (IntInf.fromInt (#column (#startPos sp))))
                               | NONE => (Xdm.empty, Xdm.empty)
                             val cVars =
                               (qCode, seqAtomic (mkQName errCode)) ::
                               (qDesc, seqStr errDesc) ::
                               (qVal, Xdm.empty) ::
                               (qMod, seqStr "") ::
                               (qLine, lnSeq) ::
                               (qCol, colSeq) :: vars
                           in evalExpr (dc, cVars, ns, elemNs, pulRef, cb) end
                         else findHandler rest
                 in findHandler catches end)
          | EValidate {mode, expr} =>
              (case #schema cfg of
                 NONE => fail ("XQST0009", "validate expression requires a schema configured via withSchema", NONE)
               | SOME sch =>
                   let
                     val targetNode =
                       case Xdm.toList (ev expr) of
                         [Xdm.Node n] => n
                       | _ => fail ("XQTY0030", "validate operand must be a single document or element node", NONE)
                     val vRes =
                       case mode of
                         ValStrict => Xsd.validateNodeWithMode (sch, Xsd.Strict, targetNode)
                       | ValLax => Xsd.validateNodeWithMode (sch, Xsd.Lax, targetNode)
                       | ValType tn => Xsd.validateElementAsType (sch, tn, targetNode)
                   in
                     if #valid vRes then Xdm.singleton (Xdm.Node (#psvi vRes))
                     else
                       let val msg = case #errors vRes of [] => "Validation failed" | e :: _ => #code e ^ ": " ^ #message e
                       in fail ("XQDY0027", msg, NONE) end
                   end)
          | EOrdered sub => ev sub
          | EUnordered sub => ev sub
          | EBinOp (OpOr, a, b) =>
              if (XPathEval.ebv (ev a) handle ex => raise fromXPathError ex) then seqBool true
              else seqBool (XPathEval.ebv (ev b) handle ex => raise fromXPathError ex)
          | EBinOp (OpAnd, a, b) =>
              if not (XPathEval.ebv (ev a) handle ex => raise fromXPathError ex) then seqBool false
              else seqBool (XPathEval.ebv (ev b) handle ex => raise fromXPathError ex)
          | EBinOp (oper, a, b) =>
              (case oper of
                 OpValEq => evalValCmp ("eq", ev a, ev b)
               | OpValNe => evalValCmp ("ne", ev a, ev b)
               | OpValLt => evalValCmp ("lt", ev a, ev b)
               | OpValLe => evalValCmp ("le", ev a, ev b)
               | OpValGt => evalValCmp ("gt", ev a, ev b)
               | OpValGe => evalValCmp ("ge", ev a, ev b)
               | OpGenEq => seqBool (XPathEval.generalCompare defaultCmp ("=", ev a, ev b) handle ex => raise fromXPathError ex)
               | OpGenNe => seqBool (XPathEval.generalCompare defaultCmp ("!=", ev a, ev b) handle ex => raise fromXPathError ex)
               | OpGenLt => seqBool (XPathEval.generalCompare defaultCmp ("<", ev a, ev b) handle ex => raise fromXPathError ex)
               | OpGenLe => seqBool (XPathEval.generalCompare defaultCmp ("<=", ev a, ev b) handle ex => raise fromXPathError ex)
               | OpGenGt => seqBool (XPathEval.generalCompare defaultCmp (">", ev a, ev b) handle ex => raise fromXPathError ex)
               | OpGenGe => seqBool (XPathEval.generalCompare defaultCmp (">=", ev a, ev b) handle ex => raise fromXPathError ex)
               | OpNodeIs => evalNodeCmp (OpNodeIs, ev a, ev b)
               | OpNodeBefore => evalNodeCmp (OpNodeBefore, ev a, ev b)
               | OpNodeAfter => evalNodeCmp (OpNodeAfter, ev a, ev b)
               | OpConcat =>
                   let
                     fun toS s =
                       case XPathEval.atomize s of
                         [] => ""
                       | [x] => XdmAtomic.canonicalString x
                       | _ => fail ("XPTY0004", "'||' operand must be singleton", NONE)
                   in seqStr (toS (ev a) ^ toS (ev b)) end
               | OpRange =>
                   let
                     fun toOptI s =
                       case XPathEval.atomize s of
                         [] => NONE
                       | [x] =>
                           (case #value (XdmAtomic.castBuiltin (x, XdmAtomic.Integer)) of
                              XdmAtomic.AInteger iv => SOME iv
                            | _ => fail ("XPTY0004", "Range bound must be xs:integer", NONE))
                       | _ => fail ("XPTY0004", "Range bound must be singleton", NONE)
                   in
                     case (toOptI (ev a), toOptI (ev b)) of
                       (SOME lo, SOME hi) =>
                         if IntInf.> (lo, hi) then Xdm.empty
                         else
                           let
                             fun gen k acc =
                               if IntInf.< (k, lo) then Xdm.fromList acc
                               else gen (IntInf.- (k, IntInf.fromInt 1)) (Xdm.Atomic (mkInt k) :: acc)
                           in gen hi [] end
                     | _ => Xdm.empty
                   end
               | OpUnion => evalNodeSet (OpUnion, ev a, ev b)
               | OpIntersect => evalNodeSet (OpIntersect, ev a, ev b)
               | OpExcept => evalNodeSet (OpExcept, ev a, ev b)
               | _ => evalArith (oper, ev a, ev b))
          | EUnary (oper, a) => evalUnary (oper, ev a)
          | ESimpleMap (a, b) =>
              let
                val items = Xdm.toList (ev a)
                val sz = List.length items
                fun go ([], _, acc) = Xdm.fromList (List.rev acc)
                  | go (it :: rest, pos, acc) =
                      let
                        val mDc = XPath.withContextPosition (pos, sz) (XPath.withContextItem it dc)
                        val out = Xdm.toList (evalExpr (mDc, vars, ns, elemNs, pulRef, b))
                      in go (rest, pos + 1, List.revAppend (out, acc)) end
              in go (items, 1, []) end
          | ERoot =>
              (case XPath.contextItemOf dc of
                 SOME (Xdm.Node n) =>
                   let val r = Xdm.root n
                   in
                     if Xdm.nodeKind r = Xdm.DocumentNode then Xdm.singleton (Xdm.Node r)
                     else fail ("XPDY0050", "Root of context node is not a document node", NONE)
                   end
               | SOME _ => fail ("XPTY0020", "Context item for '/' must be a node", NONE)
               | NONE => fail ("XPDY0002", "Context item is absent for '/'", NONE))
          | EStep {axis, test, preds} =>
              let
                val n =
                  case XPath.contextItemOf dc of
                    SOME (Xdm.Node nd) => nd
                  | SOME _ => fail ("XPTY0020", "Context item for axis step must be a node", NONE)
                  | NONE => fail ("XPDY0002", "Context item is absent for axis step", NONE)
                val axisNodes = XPathEval.evaluateAxis (axisName axis, n)
                val tested = List.filter (fn cand => matchesNodeTest (axis, test, cand)) axisNodes
                val filteredItems =
                  List.foldl (fn (p, cur) => applyPredicate (dc, vars, ns, elemNs, pulRef, p, cur))
                    (List.map Xdm.Node tested) preds
                val filteredNodes = List.map (fn Xdm.Node nd => nd | _ => n) filteredItems
                val sorted = XPathEval.sortDocumentOrder filteredNodes
              in
                Xdm.fromList (List.map Xdm.Node sorted)
              end
          | EPath [] => Xdm.empty
          | EPath (first :: rest) =>
              let
                fun runSteps (curSeq, []) = curSeq
                  | runSteps (curSeq, step :: more) =
                      let
                        val inItems = Xdm.toList curSeq
                        val sz = List.length inItems
                        val () =
                          List.app (fn Xdm.Node _ => ()
                                     | _ => fail ("XPTY0019", "Step before '/' must evaluate to a sequence of nodes", NONE)) inItems
                        fun stepAll ([], _, acc) = List.rev acc
                          | stepAll (it :: xs, pos, acc) =
                              let
                                val sDc = XPath.withContextPosition (pos, sz) (XPath.withContextItem it dc)
                                val outItems = Xdm.toList (evalExpr (sDc, vars, ns, elemNs, pulRef, step))
                              in stepAll (xs, pos + 1, List.revAppend (outItems, acc)) end
                        val rawOut = stepAll (inItems, 1, [])
                        val hasNode = List.exists (fn Xdm.Node _ => true | _ => false) rawOut
                        val hasNonNode = List.exists (fn Xdm.Node _ => false | _ => true) rawOut
                        val nextSeq =
                          if hasNode andalso hasNonNode then
                            fail ("XPTY0018", "Last step of path contains both nodes and non-nodes", NONE)
                          else if hasNode then
                            let val nsOut = List.map (fn Xdm.Node nd => nd | _ => fail ("XPTY0018", "Mixed path result", NONE)) rawOut
                            in Xdm.fromList (List.map Xdm.Node (XPathEval.sortDocumentOrder nsOut)) end
                          else Xdm.fromList rawOut
                      in runSteps (nextSeq, more) end
              in runSteps (ev first, rest) end
          | EPostfix (base, ops) =>
              let
                fun applyOp (opk, curSeq) =
                  case opk of
                    PPred p => Xdm.fromList (applyPredicate (dc, vars, ns, elemNs, pulRef, p, Xdm.toList curSeq))
                  | PCall args =>
                      let
                        val fnItem =
                          case Xdm.toList curSeq of
                            [it] => it
                          | _ => fail ("XPTY0004", "Dynamic function call requires a single function item", NONE)
                        val (slots, phCount) = evalCallArgsWithPlaceholders (dc, vars, ns, elemNs, pulRef, args)
                      in
                        if phCount = 0 then
                          invokeCallableItem (dc, fnItem, List.map Option.valOf slots)
                        else
                          Xdm.singleton (Xdm.Func (Xdm.makeFunc {
                            name = NONE,
                            arity = phCount,
                            call = fn sup => invokeCallableItem (dc, fnItem, fillPlaceholders (slots, sup))
                          }))
                      end
                  | PLookup k =>
                      let val pieces = List.map (fn it => evalLookupKey (dc, vars, ns, elemNs, pulRef, k, it)) (Xdm.toList curSeq)
                      in List.foldr Xdm.append Xdm.empty pieces end
              in List.foldl applyOp (ev base) ops end
          | EUnaryLookup k =>
              (case XPath.contextItemOf dc of
                 SOME it => evalLookupKey (dc, vars, ns, elemNs, pulRef, k, it)
               | NONE => fail ("XPDY0002", "Context item is absent for unary lookup '?'", NONE))
          | EArrow {base, target, args} =>
              let
                val firstVal = ev base
                val (slots, phCount) = evalCallArgsWithPlaceholders (dc, vars, ns, elemNs, pulRef, args)
                val allSlots = SOME firstVal :: slots
              in
                case target of
                  ArrowQName q =>
                    let val f = resolveNamedFunc (dc, q, List.length allSlots, pulRef)
                    in
                      if phCount = 0 then f (List.map Option.valOf allSlots)
                      else
                        Xdm.singleton (Xdm.Func (Xdm.makeFunc {
                          name = NONE, arity = phCount,
                          call = fn sup => f (fillPlaceholders (allSlots, sup))
                        }))
                    end
                | ArrowVar vq =>
                    let
                      val fnItem =
                        case Xdm.toList (evalVar (dc, vars, vq, pulRef)) of
                          [it] => it
                        | _ => fail ("XPTY0004", "Arrow target variable must hold a single function item", NONE)
                    in
                      if phCount = 0 then invokeCallableItem (dc, fnItem, List.map Option.valOf allSlots)
                      else
                        Xdm.singleton (Xdm.Func (Xdm.makeFunc {
                          name = NONE, arity = phCount,
                          call = fn sup => invokeCallableItem (dc, fnItem, fillPlaceholders (allSlots, sup))
                        }))
                    end
                | ArrowExpr te =>
                    let
                      val fnItem =
                        case Xdm.toList (ev te) of
                          [it] => it
                        | _ => fail ("XPTY0004", "Arrow target expression must yield a single function item", NONE)
                    in
                      if phCount = 0 then invokeCallableItem (dc, fnItem, List.map Option.valOf allSlots)
                      else
                        Xdm.singleton (Xdm.Func (Xdm.makeFunc {
                          name = NONE, arity = phCount,
                          call = fn sup => invokeCallableItem (dc, fnItem, fillPlaceholders (allSlots, sup))
                        }))
                    end
              end
          | ECall {name, args} =>
              let
                val arity = List.length args
                val (slots, phCount) = evalCallArgsWithPlaceholders (dc, vars, ns, elemNs, pulRef, args)
                val f = resolveNamedFunc (dc, name, arity, pulRef)
              in
                if phCount = 0 then f (List.map Option.valOf slots)
                else
                  Xdm.singleton (Xdm.Func (Xdm.makeFunc {
                    name = NONE, arity = phCount,
                    call = fn sup => f (fillPlaceholders (slots, sup))
                  }))
              end
          | ENamedFuncRef {name, arity} =>
              let val f = resolveNamedFunc (dc, name, arity, pulRef)
              in
                Xdm.singleton (Xdm.Func (Xdm.makeFunc {
                  name = SOME name,
                  arity = arity,
                  call = f
                }))
              end
          | EInlineFunc {params, retType, body, ...} =>
              let
                val capturedVars = vars
                val capturedNs = ns
                val capturedElemNs = elemNs
                val capturedDc = dc
              in
                Xdm.singleton (Xdm.Func (Xdm.makeFunc {
                  name = NONE,
                  arity = List.length params,
                  call = fn argSeqs =>
                    let
                      val bound =
                        ListPair.map (fn ((pName, pTypeOpt), aSeq) =>
                          let
                            val v =
                              case pTypeOpt of
                                NONE => aSeq
                              | SOME st => (XPathEval.coerceSequenceType (st, aSeq) handle ex => raise fromXPathError ex)
                          in (pName, v) end) (params, argSeqs)
                      val res = evalExpr (capturedDc, bound @ capturedVars, capturedNs, capturedElemNs, pulRef, body)
                    in
                      case retType of
                        NONE => res
                      | SOME rt => (XPathEval.coerceSequenceType (rt, res) handle ex => raise fromXPathError ex)
                    end
                }))
              end
          | EMapCtor pairs =>
              let
                fun addPair ((kE, vE), m) =
                  let
                    val k =
                      case XPathEval.atomize (ev kE) of
                        [a] => a
                      | _ => fail ("XPTY0004", "Map constructor key must be a single atomic value", NONE)
                    val v = ev vE
                  in
                    if Xdm.mapContains (m, k) then
                      fail ("XQDY0137", "Duplicate key in map constructor", NONE)
                    else Xdm.mapPut (m, k, v)
                  end
              in Xdm.singleton (Xdm.Map (List.foldl addPair Xdm.mapEmpty pairs)) end
          | EArraySquare es =>
              Xdm.singleton (Xdm.Array (Xdm.arrayFromList (List.map ev es)))
          | EArrayCurly ex =>
              Xdm.singleton (Xdm.Array (Xdm.arrayFromList (List.map Xdm.singleton (Xdm.toList (ev ex)))))
          | EInstanceOf (ex, st) =>
              seqBool (XPathEval.matchSequenceType (st, ev ex))
          | ETreatAs (ex, st) =>
              let val v = ev ex
              in
                if XPathEval.matchSequenceType (st, v) then v
                else fail ("XPDY0050", "Expression value does not satisfy 'treat as' SequenceType", NONE)
              end
          | ECastableAs (ex, tn, allowEmpty) =>
              (case XPathEval.atomize (ev ex) of
                 [] => seqBool allowEmpty
               | [a] =>
                   ((ignore (castAtomicToType (#schema cfg, tn, a)); seqBool true)
                    handle _ => seqBool false)
               | _ => seqBool false)
          | ECastAs (ex, tn, allowEmpty) =>
              (case XPathEval.atomize (ev ex) of
                 [] =>
                   if allowEmpty then Xdm.empty
                   else fail ("XPTY0004", "Empty sequence cannot be cast to non-optional atomic type", NONE)
               | [a] => seqAtomic (castAtomicToType (#schema cfg, tn, a))
               | _ => fail ("XPTY0004", "Sequence of more than one item cannot be cast", NONE))
          | EDirElem de => Xdm.singleton (Xdm.Node (evalDirElem (dc, vars, ns, elemNs, pulRef, de)))
          | EDirComment s => Xdm.singleton (Xdm.Node (Xdm.makeComment s))
          | EDirPI {target, data} => Xdm.singleton (Xdm.Node (Xdm.makePI {target = target, data = data}))
          | ECompCtor cc => evalCompCtor (dc, vars, ns, elemNs, pulRef, cc)
          | EStringCtor parts =>
              let
                val strs =
                  List.map (fn StrCtorChars s => s
                             | StrCtorInterp NONE => ""
                             | StrCtorInterp (SOME ex) =>
                                 String.concatWith " " (List.map XdmAtomic.canonicalString (XPathEval.atomize (ev ex)))) parts
              in seqStr (String.concat strs) end
          | EUpdate upd => evalUpdate (dc, vars, ns, elemNs, pulRef, upd)
          | EFTContains {source, selection, ignore} =>
              let
                val srcItems = Xdm.toList (ev source)
                val ignNodes =
                  case ignore of
                    NONE => []
                  | SOME igE =>
                      (case XPath.contextItemOf dc of
                         SOME _ =>
                           List.mapPartial (fn Xdm.Node nd => SOME nd | _ => NONE) (Xdm.toList (ev igE))
                       | NONE =>
                           List.concat (List.map (fn si =>
                             let val iDc = XPath.withContextPosition (1, 1) (XPath.withContextItem si dc)
                             in List.mapPartial (fn Xdm.Node nd => SOME nd | _ => NONE)
                                  (Xdm.toList (evalExpr (iDc, vars, ns, elemNs, pulRef, igE))) end) srcItems))
                val (matched, sc) =
                  XQueryFullText.evalContains (#linguistic cfg, ev, srcItems, ignNodes, selection)
                val () = lastFtScoreRef := sc
              in seqBool matched end
        end

      and evalValCmp (opStr, s1, s2) =
        case (XPathEval.atomize s1, XPathEval.atomize s2) of
          ([], _) => Xdm.empty
        | (_, []) => Xdm.empty
        | ([a], [b]) => seqBool (XPathEval.valueCompare defaultCmp (opStr, a, b) handle ex => raise fromXPathError ex)
        | _ => fail ("XPTY0004", "Value comparison '" ^ opStr ^ "' operands must be singletons", NONE)

      and evalNodeCmp (oper, s1, s2) =
        case (Xdm.toList s1, Xdm.toList s2) of
          ([], _) => Xdm.empty
        | (_, []) => Xdm.empty
        | ([Xdm.Node n1], [Xdm.Node n2]) =>
            seqBool (case oper of
                       OpNodeIs => Xdm.sameNode (n1, n2)
                     | OpNodeBefore => Xdm.compareOrder (n1, n2) = LESS
                     | OpNodeAfter => Xdm.compareOrder (n1, n2) = GREATER
                     | _ => false)
        | _ => fail ("XPTY0004", "Node comparison requires singleton node operands", NONE)

      and evalNodeSet (oper, s1, s2) =
        let
          fun reqNodes s =
            List.map (fn Xdm.Node n => n
                       | _ => fail ("XPTY0004", "Set operator requires sequences of nodes", NONE)) (Xdm.toList s)
          val n1 = reqNodes s1
          val n2 = reqNodes s2
          val out =
            case oper of
              OpUnion => XPathEval.sortDocumentOrder (n1 @ n2)
            | OpIntersect =>
                XPathEval.sortDocumentOrder (List.filter (fn a => List.exists (fn b => Xdm.sameNode (a, b)) n2) n1)
            | OpExcept =>
                XPathEval.sortDocumentOrder (List.filter (fn a => not (List.exists (fn b => Xdm.sameNode (a, b)) n2)) n1)
            | _ => []
        in
          Xdm.fromList (List.map Xdm.Node out)
        end

      (* Register all publicly visible user functions on dc so F&O 3.1 HOFs can call them *)
      val dcWithFuncs =
        List.foldl (fn (uf, accDc) =>
          if #isPrivate uf andalso Option.isSome (#ownerNs uf) then accDc
          else
            XPath.withCustomFunction (#name uf, #arity uf, fn (callDc, argSeqs) =>
              callUserFunc (callDc, uf, argSeqs, topPulRef)) accDc) dc2 allUserFuncs
      val () = dcWithFuncsRef := dcWithFuncs

      (* Initialize context item declaration if present *)
      val dcFinal =
        let
          fun applyCtx (DeclContextItem {itemType, value, external}, curDc) =
                let
                  val itemOpt =
                    if external then
                      case XPath.contextItemOf curDc of
                        SOME it => SOME it
                      | NONE =>
                          (case value of
                             SOME defE =>
                               (case Xdm.toList (evalExpr (curDc, [], #namespaces settings, [], topPulRef, defE)) of
                                  [it] => SOME it
                                | _ => fail ("XPTY0004", "Context item default must be a single item", NONE))
                           | NONE => NONE)
                    else
                      (case value of
                         SOME ve =>
                           (case Xdm.toList (evalExpr (curDc, [], #namespaces settings, [], topPulRef, ve)) of
                              [it] => SOME it
                            | _ => fail ("XPTY0004", "Context item declaration must evaluate to a single item", NONE))
                       | NONE => NONE)
                in
                  case itemOpt of
                    NONE => curDc
                  | SOME it =>
                      (case itemType of
                         SOME ty =>
                           if XPathEval.matchItemType (ty, it) then ()
                           else fail ("XPTY0004", "Context item does not match declared ItemType", NONE)
                       | NONE => ();
                       XPath.withContextPosition (1, 1) (XPath.withContextItem it curDc))
                end
            | applyCtx (_, curDc) = curDc
        in
          List.foldl applyCtx dcWithFuncs mainProlog
        end

      (* Populate global variable table *)
      val () =
        let
          fun registerPrologVars (ownerOpt : string option, prolog) =
            List.app (fn d =>
              case d of
                DeclVar {annotations, name, varType, value, external} =>
                  let val priv = hasPrivateAnn annotations
                  in
                    if external then
                      (case XPath.variableOf (dcFinal, name) of
                         SOME extVal =>
                           let
                             val checked =
                               case varType of
                                 NONE => extVal
                               | SOME st => (XPathEval.coerceSequenceType (st, extVal) handle ex => raise fromXPathError ex)
                           in globalVarTable := {name = name, ownerNs = ownerOpt, isPrivate = priv, slot = VarReady checked} :: !globalVarTable end
                       | NONE =>
                           (case value of
                              SOME defE =>
                                globalVarTable := {name = name, ownerNs = ownerOpt, isPrivate = priv,
                                  slot = VarThunk {expr = defE, varType = varType, state = ref 0, cached = ref Xdm.empty}} :: !globalVarTable
                            | NONE =>
                                fail ("XPDY0002", "External variable '$" ^ XmlName.qualifiedName name ^ "' has no supplied value", NONE)))
                    else
                      (case value of
                         SOME ve =>
                           globalVarTable := {name = name, ownerNs = ownerOpt, isPrivate = priv,
                             slot = VarThunk {expr = ve, varType = varType, state = ref 0, cached = ref Xdm.empty}} :: !globalVarTable
                       | NONE => ())
                  end
              | _ => ()) prolog
        in
          List.app (fn (tns, im) => registerPrologVars (SOME tns, prologOf im)) (#importedModules cq);
          registerPrologVars (NONE, mainProlog)
        end

      val resultSeq =
        evalExpr (dcFinal, [], #namespaces settings, [], topPulRef, mainBody)
        handle ex => raise fromXPathError ex

      val updatesOpt =
        if #isUpdatingQuery cq orelse not (null (!topPulRef)) then
          (XQueryUpdate.validatePulConflicts (!topPulRef);
           SOME (!topPulRef))
        else NONE
    in
      {value = resultSeq, updates = updatesOpt}
    end
end
