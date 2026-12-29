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

  structure QNameMap = OrdMapFn (struct
    type ord_key = XmlName.qname
    val compare = XmlName.compareExpanded
  end)

  structure FuncSigMap = OrdMapFn (struct
    type ord_key = XmlName.qname * int
    fun compare ((q1, a1), (q2, a2)) =
      case Int.compare (a1, a2) of
        EQUAL => XmlName.compareExpanded (q1, q2)
      | ord => ord
  end)

  fun compareGroupAtom (cmp : string * string -> order, a : XdmAtomic.atomic, b : XdmAtomic.atomic) : order =
    case (#value a, #value b) of
      (XdmAtomic.AUntyped s1, XdmAtomic.AUntyped s2) => cmp (s1, s2)
    | (XdmAtomic.AUntyped s1, XdmAtomic.AString s2) => cmp (s1, s2)
    | (XdmAtomic.AUntyped s1, XdmAtomic.AAnyURI s2) => cmp (s1, s2)
    | (XdmAtomic.AString s1, XdmAtomic.AUntyped s2) => cmp (s1, s2)
    | (XdmAtomic.AString s1, XdmAtomic.AString s2) => cmp (s1, s2)
    | (XdmAtomic.AString s1, XdmAtomic.AAnyURI s2) => cmp (s1, s2)
    | (XdmAtomic.AAnyURI s1, XdmAtomic.AUntyped s2) => cmp (s1, s2)
    | (XdmAtomic.AAnyURI s1, XdmAtomic.AString s2) => cmp (s1, s2)
    | (XdmAtomic.AAnyURI s1, XdmAtomic.AAnyURI s2) => cmp (s1, s2)
    | (XdmAtomic.ADateTime x, XdmAtomic.ADateTime y) => Option.getOpt (XdmAtomic.compareDates (x, y, SOME 0), EQUAL)
    | (XdmAtomic.ADate x, XdmAtomic.ADate y) => Option.getOpt (XdmAtomic.compareDates (x, y, SOME 0), EQUAL)
    | (XdmAtomic.ATime x, XdmAtomic.ATime y) => Option.getOpt (XdmAtomic.compareDates (x, y, SOME 0), EQUAL)
    | (XdmAtomic.AGYearMonth x, XdmAtomic.AGYearMonth y) => Option.getOpt (XdmAtomic.compareDates (x, y, SOME 0), EQUAL)
    | (XdmAtomic.AGYear x, XdmAtomic.AGYear y) => Option.getOpt (XdmAtomic.compareDates (x, y, SOME 0), EQUAL)
    | (XdmAtomic.AGMonthDay x, XdmAtomic.AGMonthDay y) => Option.getOpt (XdmAtomic.compareDates (x, y, SOME 0), EQUAL)
    | (XdmAtomic.AGDay x, XdmAtomic.AGDay y) => Option.getOpt (XdmAtomic.compareDates (x, y, SOME 0), EQUAL)
    | (XdmAtomic.AGMonth x, XdmAtomic.AGMonth y) => Option.getOpt (XdmAtomic.compareDates (x, y, SOME 0), EQUAL)
    | _ => XdmAtomic.compareSameKey (a, b)

  structure GroupKeyMap = OrdMapFn (struct
    type ord_key = (XdmAtomic.atomic option * (string * string -> order)) list
    fun compare (xs, ys) =
      case (xs, ys) of
        ([], []) => EQUAL
      | ([], _ :: _) => LESS
      | (_ :: _, []) => GREATER
      | ((NONE, _) :: xrest, (NONE, _) :: yrest) => compare (xrest, yrest)
      | ((NONE, _) :: _, (SOME _, _) :: _) => LESS
      | ((SOME _, _) :: _, (NONE, _) :: _) => GREATER
      | ((SOME a, cmp) :: xrest, (SOME b, _) :: yrest) =>
          (case compareGroupAtom (cmp, a, b) of
             EQUAL => compare (xrest, yrest)
           | ord => ord)
  end)

  val maxModuleImports = 128

  fun validateElemQName (q : XmlName.qname) : unit =
    if #prefix q = SOME "xmlns" orelse #uri q = SOME XmlName.xmlnsNamespace then
      fail ("XQDY0096", "Element name cannot use 'xmlns' prefix or namespace URI", NONE)
    else if (#prefix q = SOME "xml") <> (#uri q = SOME xmlNs) then
      fail ("XQDY0096", "Element name has inconsistent 'xml' prefix/namespace binding", NONE)
    else ()

  fun validateAttrQName (q : XmlName.qname) : unit =
    if (#prefix q = NONE andalso #localName q = "xmlns") orelse
       #prefix q = SOME "xmlns" orelse
       #uri q = SOME XmlName.xmlnsNamespace then
      fail ("XQDY0044", "Attribute name cannot be 'xmlns' or use the xmlns namespace", NONE)
    else if (#prefix q = SOME "xml") <> (#uri q = SOME xmlNs) then
      fail ("XQDY0044", "Attribute name has inconsistent 'xml' prefix/namespace binding", NONE)
    else ()

  fun fixupConstructedNs (elemName : XmlName.qname,
                          explicitDecls : (string option * string) list,
                          encNs : (string option * string) list,
                          outerElemNs : (string option * string) list,
                          attrs : Xdm.node list) : Xdm.node list * (string option * string) list =
    let
      (* Merge explicit namespace declarations + computed namespace nodes + elemName,
         rejecting conflicting bindings on the same element (XQDY0102). *)
      fun addExplicit ((pOpt, u), acc) =
        case List.find (fn (p, _) => p = pOpt) acc of
          SOME (_, u2) =>
            if u2 = u then acc
            else fail ("XQDY0102", "Conflicting namespace bindings on constructed element", NONE)
        | NONE => (pOpt, u) :: acc

      val exp1 = List.foldl addExplicit explicitDecls encNs
      val elemP = #prefix elemName
      val elemU = Option.getOpt (#uri elemName, "")
      val exp2 =
        case List.find (fn (p, _) => p = elemP) exp1 of
          SOME (_, u2) =>
            if u2 = elemU then exp1
            else fail ("XQDY0102", "Element name namespace conflicts with namespace binding on element", NONE)
        | NONE =>
            if elemU <> "" then (elemP, elemU) :: exp1
            else exp1

      (* Overlay explicit bindings onto outer in-scope namespaces, dropping undeclarations *)
      val mergedRaw =
        List.foldl (fn ((p, u), acc) =>
          if List.exists (fn (ep, _) => ep = p) acc then acc
          else (p, u) :: acc) exp2 outerElemNs
      val merged0 = List.filter (fn (_, u) => u <> "") mergedRaw

      fun hasPrefix (nsList, p : string) : bool =
        p = "xml" orelse List.exists (fn (SOME p2, _) => p2 = p | _ => false) nsList

      fun findPrefixForUri (nsList, u : string) : string option =
        case List.find (fn (SOME _, u2) => u2 = u | _ => false) nsList of
          SOME (SOME p, _) => SOME p
        | _ => NONE

      fun freshPrefix (nsList, idx : int) : string =
        let val cand = "ns" ^ Int.toString idx
        in if hasPrefix (nsList, cand) then freshPrefix (nsList, idx + 1) else cand end

      fun fixAttrs ([], curNs, accAttrs) = (List.rev accAttrs, curNs)
        | fixAttrs (a :: rest, curNs, accAttrs) =
            (case Xdm.nodeName a of
               NONE => fixAttrs (rest, curNs, a :: accAttrs)
             | SOME aq =>
                 (case #uri aq of
                    NONE => fixAttrs (rest, curNs, a :: accAttrs)
                  | SOME u =>
                      if #prefix aq = SOME "xml" andalso u = xmlNs then
                        fixAttrs (rest, curNs, a :: accAttrs)
                      else
                        (case #prefix aq of
                           SOME p =>
                             (case List.find (fn (SOME p2, _) => p2 = p | _ => false) curNs of
                                SOME (_, u2) =>
                                  if u2 = u then fixAttrs (rest, curNs, a :: accAttrs)
                                  else
                                    let
                                      val (fp, nextNs) =
                                        case findPrefixForUri (curNs, u) of
                                          SOME ep => (ep, curNs)
                                        | NONE =>
                                            let val np = freshPrefix (curNs, 0)
                                            in (np, (SOME np, u) :: curNs) end
                                      val renamed = Xdm.makeAttribute {
                                        name = {uri = SOME u, localName = #localName aq, prefix = SOME fp},
                                        value = Xdm.stringValue a
                                      }
                                    in fixAttrs (rest, nextNs, renamed :: accAttrs) end
                              | NONE =>
                                  fixAttrs (rest, (SOME p, u) :: curNs, a :: accAttrs))
                         | NONE =>
                             let
                               val (fp, nextNs) =
                                 case findPrefixForUri (curNs, u) of
                                   SOME ep => (ep, curNs)
                                 | NONE =>
                                     let val np = freshPrefix (curNs, 0)
                                     in (np, (SOME np, u) :: curNs) end
                               val renamed = Xdm.makeAttribute {
                                 name = {uri = SOME u, localName = #localName aq, prefix = SOME fp},
                                 value = Xdm.stringValue a
                               }
                             in fixAttrs (rest, nextNs, renamed :: accAttrs) end)))
    in
      fixAttrs (attrs, merged0, [])
    end

  fun isContextDependentBuiltin (q : XmlName.qname, arity : int) : bool =
    if #uri q <> SOME fnNs then false
    else
      case (arity, #localName q) of
        (0, "position") => true
      | (0, "last") => true
      | (0, "name") => true
      | (0, "local-name") => true
      | (0, "namespace-uri") => true
      | (0, "string") => true
      | (0, "data") => true
      | (0, "number") => true
      | (0, "root") => true
      | (0, "base-uri") => true
      | (0, "document-uri") => true
      | (0, "string-length") => true
      | (0, "normalize-space") => true
      | (0, "nilled") => true
      | (0, "generate-id") => true
      | (0, "has-children") => true
      | (0, "path") => true
      | (1, "lang") => true
      | (1, "id") => true
      | (1, "idref") => true
      | (1, "element-with-id") => true
      | _ => false

  fun mkInt iv = XdmAtomic.mkAtomic (XdmAtomic.Integer, XdmAtomic.AInteger iv)
  fun mkIntFromInt n = mkInt (IntInf.fromInt n)
  fun mkDec d = XdmAtomic.mkAtomic (XdmAtomic.Decimal, XdmAtomic.ADecimal d)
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

  fun extractSerializationParams (prolog : prolog_decl list) : XdmSerialize.params =
    let
      val pairs =
        List.mapPartial (fn DeclOption {name, value} =>
            if #uri name = SOME outputNs then SOME (#localName name, value) else NONE
          | _ => NONE) prolog
    in
      XdmSerialize.fromPairs pairs
      handle XdmSerialize.SerializationError {code, message} => fail (code, message, NONE)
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

  fun checkPrologDuplicates (prolog : prolog_decl list, modPrefixOpt : string option, libTargetNs : string option) : unit =
    let
      val seenVars = ref (QNameMap.empty : unit QNameMap.map)
      val seenFuncs = ref (FuncSigMap.empty : unit FuncSigMap.map)
      val seenNsPrefs = ref (case modPrefixOpt of SOME p => [p] | NONE => [] : string list)
      val seenImportModNs = ref ([] : string list)
      val seenDefElem = ref false
      val seenDefFunc = ref false
      val seenBoundary = ref false
      val seenConstr = ref false
      val seenOrdering = ref false
      val seenEmptyOrd = ref false
      val seenCopyNs = ref false
      val seenBaseUri = ref false
      val seenDefCol = ref false
      val seenCtxItem = ref false

      fun addNsPrefix p =
        if List.exists (fn q => q = p) (!seenNsPrefs) then
          fail ("XQST0033", "Duplicate namespace prefix declaration '" ^ p ^ "'", NONE)
        else seenNsPrefs := p :: !seenNsPrefs
    in
      List.app (fn d =>
        case d of
          DeclDefaultElementNs _ =>
            if !seenDefElem then fail ("XQST0066", "Duplicate default element namespace declaration", NONE)
            else seenDefElem := true
        | DeclDefaultFunctionNs _ =>
            if !seenDefFunc then fail ("XQST0066", "Duplicate default function namespace declaration", NONE)
            else seenDefFunc := true
        | DeclNamespace (p, _) => addNsPrefix p
        | DeclBoundarySpace _ =>
            if !seenBoundary then fail ("XQST0068", "Duplicate boundary-space declaration", NONE)
            else seenBoundary := true
        | DeclConstruction _ =>
            if !seenConstr then fail ("XQST0067", "Duplicate construction declaration", NONE)
            else seenConstr := true
        | DeclOrdering _ =>
            if !seenOrdering then fail ("XQST0065", "Duplicate ordering declaration", NONE)
            else seenOrdering := true
        | DeclEmptyOrder _ =>
            if !seenEmptyOrd then fail ("XQST0069", "Duplicate default order declaration", NONE)
            else seenEmptyOrd := true
        | DeclCopyNamespaces _ =>
            if !seenCopyNs then fail ("XQST0055", "Duplicate copy-namespaces declaration", NONE)
            else seenCopyNs := true
        | DeclBaseUri _ =>
            if !seenBaseUri then fail ("XQST0032", "Duplicate base-uri declaration", NONE)
            else seenBaseUri := true
        | DeclDefaultCollation _ =>
            if !seenDefCol then fail ("XQST0038", "Duplicate default collation declaration", NONE)
            else seenDefCol := true
        | DeclContextItem {value, ...} =>
            (if !seenCtxItem then fail ("XQST0099", "Duplicate context item declaration", NONE)
             else seenCtxItem := true;
             case (libTargetNs, value) of
               (SOME _, SOME _) =>
                 fail ("XQST0113", "Context item declaration in a library module cannot specify a value", NONE)
             | _ => ())
        | DeclImportModule {prefix, targetNs, ...} =>
            ((case prefix of SOME p => addNsPrefix p | NONE => ());
             if List.exists (fn u => u = targetNs) (!seenImportModNs) then
               fail ("XQST0047", "Duplicate module import for namespace '" ^ targetNs ^ "'", NONE)
             else seenImportModNs := targetNs :: !seenImportModNs)
        | DeclImportSchema {prefix, defaultElem, ...} =>
            ((case prefix of SOME p => addNsPrefix p | NONE => ());
             if defaultElem then
               if !seenDefElem then fail ("XQST0066", "Duplicate default element namespace declaration", NONE)
               else seenDefElem := true
             else ())
        | DeclVar {name, ...} =>
            (if QNameMap.member (!seenVars, name) then
               fail ("XQST0049", "Duplicate variable declaration '$" ^ XmlName.qualifiedName name ^ "'", NONE)
             else seenVars := QNameMap.insert (!seenVars, name, ());
             case libTargetNs of
               SOME tns =>
                 if #uri name <> SOME tns then
                   fail ("XQST0048", "Library module variable '$" ^ XmlName.qualifiedName name ^ "' must be in target namespace", NONE)
                 else ()
             | NONE => ())
        | DeclFunc {name, params, ...} =>
            let val ar = List.length params
            in
              if FuncSigMap.member (!seenFuncs, (name, ar)) then
                fail ("XQST0034", "Duplicate function declaration '" ^ XmlName.qualifiedName name ^ "#" ^ Int.toString ar ^ "'", NONE)
              else seenFuncs := FuncSigMap.insert (!seenFuncs, (name, ar), ());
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
      val loadCount = ref 0

      fun parseUriHint (bOpt : Uri.t option, s : string) : Uri.t =
        let val u = Uri.parse (Uri.Rfc3987, s)
        in
          case bOpt of
            SOME b => if Uri.hasScheme u then u else (Uri.resolve {base = b, reference = u} handle _ => u)
          | NONE => u
        end
        handle Uri.InvalidUri _ => Uri.parse (Uri.Rfc3986, "urn:xquery:invalid")

      fun loadProlog (curProlog : prolog_decl list, curBase : Uri.t option) : unit =
        let
          fun loadOne (targetNs : string, locations : string list) : unit =
            if List.exists (fn x => x = targetNs) (!seen) then ()
            else
              (if !loadCount >= maxModuleImports then
                 fail ("XQST0059", "Maximum number of imported modules (" ^ Int.toString maxModuleImports ^ ") exceeded", NONE)
               else ();
               loadCount := !loadCount + 1;
               seen := targetNs :: !seen;
               case #moduleResolver cfg of
                 NONE =>
                   fail ("XQST0059", "Cannot import module '" ^ targetNs ^ "': no module resolver configured", NONE)
               | SOME resolveFn =>
                   let
                     val hints = List.map (fn s => parseUriHint (curBase, s)) locations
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
                             LibraryModule {prefix = libPref, targetNs = actualNs, prolog = libProlog} =>
                               if actualNs <> targetNs then
                                 fail ("XQST0059", "Imported module target namespace '" ^ actualNs ^ "' does not match '" ^ targetNs ^ "'", NONE)
                               else
                                 let
                                   val () = checkPrologDuplicates (libProlog, SOME libPref, SOME actualNs)
                                   val libSettings = extractSettings (cfg, libProlog, SOME (libPref, actualNs))
                                   val () = loadProlog (libProlog, #baseUri libSettings)
                                   val () = loaded := (targetNs, libMod) :: !loaded
                                 in () end
                           | MainModule _ =>
                               fail ("XQST0059", "Imported resource for '" ^ targetNs ^ "' is not a library module", NONE)
                         end
                   end)
        in
          List.app (fn d =>
            case d of
              DeclImportModule {targetNs, locations, ...} => loadOne (targetNs, locations)
            | _ => ()) curProlog
        end

      val () = loadProlog (prolog, baseUri)
    in
      List.rev (!loaded)
    end

  fun exprHasExtension (checkUpd : bool, checkFt : bool) : expr -> bool =
    let
      fun optE NONE = false
        | optE (SOME e) = go e
      and argE ArgPlaceholder = false
        | argE (ArgExpr e) = go e
      and lkE (LKExpr e) = go e
        | lkE _ = false
      and cnE (CompNameStatic _) = false
        | cnE (CompNameExpr e) = go e
      and dirPartE (DirAttrText _) = false
        | dirPartE (DirAttrExpr e) = go e
      and dirContE (DirElem de) = dirElemE de
        | dirContE (DirEnclosed e) = go e
        | dirContE _ = false
      and dirElemE ({attrs, content, ...} : dir_elem) =
        List.exists (fn a => List.exists dirPartE (#parts a)) attrs orelse
        List.exists dirContE content
      and rangeE (FTExactly e) = go e
        | rangeE (FTAtLeast e) = go e
        | rangeE (FTAtMost e) = go e
        | rangeE (FTFromTo (a, b)) = go a orelse go b
      and filterE (FTWindow {size, ...}) = go size
        | filterE (FTDistance {range, ...}) = rangeE range
        | filterE _ = false
      and selE (FTOr ss) = List.exists selE ss
        | selE (FTAnd ss) = List.exists selE ss
        | selE (FTMildNot (a, b)) = selE a orelse selE b
        | selE (FTNot s) = selE s
        | selE (FTPrimary {body, weight, ...}) =
            optE weight orelse
            (case body of
               FTWords {expr, times, ...} => go expr orelse (case times of SOME r => rangeE r | NONE => false)
             | FTGroup s => selE s)
        | selE (FTPosFilter {inner, filters}) = selE inner orelse List.exists filterE filters
      and clauseE (ForClause bs) =
            List.exists (fn b =>
              (checkFt andalso Option.isSome (#scoreVar b)) orelse go (#expr b)) bs
        | clauseE (LetClause bs) =
            List.exists (fn b =>
              (checkFt andalso Option.isSome (#scoreVar b)) orelse go (#expr b)) bs
        | clauseE (WindowClause {expr, startCond, endCond, ...}) =
            go expr orelse go (#whenExpr startCond) orelse
            (case endCond of SOME ec => go (#whenExpr ec) | NONE => false)
        | clauseE (WhereClause w) = go w
        | clauseE (GroupByClause specs) = List.exists (fn sp => optE (#initExpr sp)) specs
        | clauseE (OrderByClause {specs, ...}) = List.exists (fn sp => go (#expr sp)) specs
        | clauseE (CountClause _) = false
      and go (e : expr) : bool =
        case e of
          ESpanned (inner, _) => go inner
        | ELit _ => false
        | EVar _ => false
        | EContextItem => false
        | ESeq es => List.exists go es
        | EFlwor {clauses, ret} => List.exists clauseE clauses orelse go ret
        | EQuant {bindings, sat, ...} => List.exists (fn (_, _, b) => go b) bindings orelse go sat
        | EIf {cond, thenE, elseE} => go cond orelse go thenE orelse go elseE
        | ESwitch {expr, cases, default} =>
            go expr orelse go default orelse
            List.exists (fn (ops, r) => List.exists go ops orelse go r) cases
        | ETypeswitch {expr, cases, default} =>
            go expr orelse go (#body default) orelse List.exists (fn c => go (#body c)) cases
        | ETryCatch {body, catches} =>
            go body orelse List.exists (fn c => go (#body c)) catches
        | EValidate {expr, ...} => go expr
        | EOrdered a => go a
        | EUnordered a => go a
        | EBinOp (_, a, b) => go a orelse go b
        | EUnary (_, a) => go a
        | ESimpleMap (a, b) => go a orelse go b
        | ERoot => false
        | EPath steps => List.exists go steps
        | EStep {preds, ...} => List.exists go preds
        | EPostfix (base, ops) =>
            go base orelse
            List.exists (fn PPred p => go p | PCall args => List.exists argE args | PLookup k => lkE k) ops
        | EUnaryLookup k => lkE k
        | EArrow {base, target, args} =>
            go base orelse List.exists argE args orelse
            (case target of ArrowExpr te => go te | _ => false)
        | ECall {args, ...} => List.exists argE args
        | ENamedFuncRef _ => false
        | EInlineFunc {annotations, body, ...} =>
            (checkUpd andalso hasUpdatingAnn annotations) orelse go body
        | EMapCtor pairs => List.exists (fn (k, v) => go k orelse go v) pairs
        | EArraySquare es => List.exists go es
        | EArrayCurly a => go a
        | EInstanceOf (a, _) => go a
        | ETreatAs (a, _) => go a
        | ECastableAs (a, _, _) => go a
        | ECastAs (a, _, _) => go a
        | EDirElem de => dirElemE de
        | EDirComment _ => false
        | EDirPI _ => false
        | ECompCtor cc =>
            (case cc of
               CompDoc a => go a
             | CompElem {name, content} => cnE name orelse optE content
             | CompAttr {name, content} => cnE name orelse optE content
             | CompNs {prefix, uri} => cnE prefix orelse go uri
             | CompText a => go a
             | CompComment a => go a
             | CompPI {target, content} => cnE target orelse optE content)
        | EStringCtor parts => List.exists (fn StrCtorInterp eo => optE eo | _ => false) parts
        | EUpdate upd =>
            if checkUpd then true
            else
              (case upd of
                 UpdInsert {source, target, ...} => go source orelse go target
               | UpdDelete a => go a
               | UpdReplaceNode {target, replacement} => go target orelse go replacement
               | UpdReplaceValue {target, replacement} => go target orelse go replacement
               | UpdRename {target, newName} => go target orelse go newName
               | UpdTransform {copies, modify, ret} =>
                   List.exists (fn (_, ce) => go ce) copies orelse go modify orelse go ret
               | UpdTransformWith {source, modify} => go source orelse go modify)
        | EFTContains {source, selection, ignore} =>
            if checkFt then true
            else go source orelse selE selection orelse optE ignore
    in
      go
    end

  fun prologHasExtension (checkUpd : bool, checkFt : bool) (prolog : prolog_decl list) : bool =
    let
      val checkE = exprHasExtension (checkUpd, checkFt)
    in
      List.exists (fn d =>
        case d of
          DeclVar {value = SOME e, ...} => checkE e
        | DeclContextItem {value = SOME e, ...} => checkE e
        | DeclFunc {annotations, body, ...} =>
            (checkUpd andalso hasUpdatingAnn annotations) orelse
            (case body of SOME b => checkE b | NONE => false)
        | _ => false) prolog
    end

  fun finalizeModule (cfg : config, m : query_module) : compiled_query =
    let
      val (prolog, bodyOpt, modNsOpt, modPrefOpt, libTns) =
        case #kind m of
          MainModule {prolog, body} => (prolog, SOME body, NONE, NONE, NONE)
        | LibraryModule {prefix, targetNs, prolog} => (prolog, NONE, SOME (prefix, targetNs), SOME prefix, SOME targetNs)
      val () = checkPrologDuplicates (prolog, modPrefOpt, libTns)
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
          (* Verify no update expressions or %updating annotations snuck in (e.g. via XQueryX) *)
          let
            val hasUpdP = prologHasExtension (true, false)
            val hasUpdE = exprHasExtension (true, false)
            val bad =
              hasUpdP prolog orelse
              (case bodyOpt of SOME b => hasUpdE b | NONE => false) orelse
              List.exists (fn (_, im) => hasUpdP (prologOf im)) imports
          in
            if bad then fail ("XPST0003", "XQuery Update expressions require withUpdate true", NONE)
            else ()
          end

      val () =
        if #enableFullText cfg then ()
        else
          (* Verify no Full Text expressions or score variables snuck in (e.g. via XQueryX) *)
          let
            val hasFtP = prologHasExtension (false, true)
            val hasFtE = exprHasExtension (false, true)
            val bad =
              hasFtP prolog orelse
              (case bodyOpt of SOME b => hasFtE b | NONE => false) orelse
              List.exists (fn (_, im) => hasFtP (prologOf im)) imports
          in
            if bad then fail ("XPST0003", "XQuery Full Text expressions require withFullText true", NONE)
            else ()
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

  (* ---- Arithmetic & Casting (delegated to shared XPathEval core) ---- *)

  fun arithOpName (oper : bin_op) : string =
    case oper of
      OpAdd => "+"
    | OpSub => "-"
    | OpMul => "*"
    | OpDiv => "div"
    | OpIDiv => "idiv"
    | OpMod => "mod"
    | _ => fail ("XPTY0004", "Unsupported binary arithmetic operator", NONE)

  fun unaryOpName (oper : unary_op) : string =
    case oper of
      UPlus => "+"
    | UMinus => "-"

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

  type mod_env = {
    settings : prolog_settings,
    defaultCmp : string * string -> order
  }

  datatype var_slot =
      VarReady of Xdm.seq
    | VarThunk of {
        expr : expr,
        varType : XPathEval.sequence_type option,
        modEnv : mod_env,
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
    isPrivate : bool,
    modEnv : mod_env
  }

  fun evaluate (dc0 : XPath.dynamic_context) (cq : compiled_query) : eval_result =
    let
      val cfg = #config cq
      val settings = #settings cq
      fun mkModEnv (st : prolog_settings) : mod_env = {
        settings = st,
        defaultCmp =
          XPathEval.compareWithCollation (#defaultCollation st)
          handle ex => raise fromXPathError ex
      }
      val mainModEnv = mkModEnv settings

      val lims = XPath.limitsOf dc0
      val maxStepsOpt = #maxSteps lims
      val maxDepthOpt = #maxCallDepth lims
      val stepCount = ref 0
      val callDepth = ref 0

      fun tickStep () : unit =
        (stepCount := !stepCount + 1;
         case maxStepsOpt of
           SOME limit =>
             if !stepCount > limit then
               fail ("FOER0000", "Evaluation step limit (" ^ Int.toString limit ^ ") exceeded", NONE)
             else ()
         | NONE => ())

      fun enterCall () : unit =
        (callDepth := !callDepth + 1;
         case maxDepthOpt of
           SOME limit =>
             if !callDepth > limit then
               (callDepth := !callDepth - 1;
                fail ("FOER0000", "Maximum recursion depth (" ^ Int.toString limit ^ ") exceeded", NONE))
             else ()
         | NONE => ())

      fun leaveCall () : unit =
        callDepth := !callDepth - 1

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

      val importedModEnvs : (string * query_module * mod_env) list =
        List.map (fn (tns, im) =>
          let
            val mNsOpt =
              case #kind im of
                LibraryModule {prefix, targetNs, ...} => SOME (prefix, targetNs)
              | MainModule _ => NONE
            val st = extractSettings (cfg, prologOf im, mNsOpt)
          in (tns, im, mkModEnv st) end) (#importedModules cq)

      (* Build user function table from main module + all imported modules (enforcing %private by ownerNs) *)
      val allUserFuncs : user_func list =
        let
          fun extract (ownerOpt : string option, mEnv : mod_env, prolog) =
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
                    isPrivate = hasPrivateAnn annotations,
                    modEnv = mEnv
                  }
              | _ => NONE) prolog
        in
          extract (NONE, mainModEnv, mainProlog) @
          List.concat (List.map (fn (tns, im, mEnv) => extract (SOME tns, mEnv, prologOf im)) importedModEnvs)
        end

      (* Global variable slots (memoized lazy with XQDY0054 cycle detection & %private scope) *)
      val globalVarTable : {name : XmlName.qname, ownerNs : string option, isPrivate : bool, slot : var_slot} list ref = ref []

      val curModNsRef : string option ref = ref NONE
      val curModEnvRef : mod_env ref = ref mainModEnv
      val topPulRef : XQueryUpdate.pul ref = ref XQueryUpdate.emptyPul
      val lastFtScoreRef : real ref = ref 0.0

      (* Initial dynamic context used for global variable thunks *)
      val dcInitRef : XPath.dynamic_context ref = ref dc2
      val initHasFocusRef : bool ref = ref (Option.isSome (XPath.contextItemOf dc2))

      fun curSettings () = #settings (!curModEnvRef)
      fun curDefaultCmp () = #defaultCmp (!curModEnvRef)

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
          val s = Ascii.trim s0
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
                   SOME (_, "") => fail ("XQDY0074", "Unbound prefix '" ^ p ^ "' in dynamic QName '" ^ s ^ "'", NONE)
                 | SOME (_, u) => {uri = SOME u, localName = loc, prefix = SOME p}
                 | NONE => fail ("XQDY0074", "Unbound prefix '" ^ p ^ "' in dynamic QName '" ^ s ^ "'", NONE))
        end

      fun evalNodeContentItems (copyNs : copy_ns_mode, inScopeNs : (string option * string) list, items : Xdm.item list) : Xdm.node list * (string option * string) list * Xdm.node list =
        (* Returns (attributes, extraNamespaces, children), enforcing XQTY0024 and XQDY0025 *)
        let
          val seenContent = ref false
          val seenAttrs = ref (QNameMap.empty : unit QNameMap.map)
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
              in
                if QNameMap.member (!seenAttrs, q1) then
                  fail ("XQDY0025", "Duplicate attribute '" ^ XmlName.qualifiedName q1 ^ "'", NONE)
                else
                  (seenAttrs := QNameMap.insert (!seenAttrs, q1, ());
                   attrsRev := Xdm.copySubtree a :: !attrsRev)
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

          fun effInScopeNs () =
            let
              val enc = List.rev (!nsRev)
            in
              if null enc then inScopeNs
              else
                List.foldl (fn ((p, u), acc) =>
                  if List.exists (fn (ep, _) => ep = p) acc then acc else (p, u) :: acc)
                  enc inScopeNs
            end

          fun processItem it =
            (tickStep ();
             case it of
               Xdm.Node n =>
                 (case Xdm.nodeKind n of
                    Xdm.AttributeNode => addAttr n
                  | Xdm.NamespaceNode => addNs n
                  | Xdm.DocumentNode =>
                      (flushAtomics (); seenContent := true;
                       let val sc = effInScopeNs ()
                       in List.app (fn ch => kidsRev := copyNodeWithNs (copyNs, sc, ch) :: !kidsRev) (Xdm.children n) end)
                  | _ =>
                      (flushAtomics (); seenContent := true;
                       let val sc = effInScopeNs ()
                       in kidsRev := copyNodeWithNs (copyNs, sc, n) :: !kidsRev end))
             | Xdm.Atomic a =>
                 (seenContent := true;
                  pendingAtomicsRev := XdmAtomic.canonicalString a :: !pendingAtomicsRev)
             | Xdm.Array arr =>
                 List.app (fn mSeq => List.app processItem (Xdm.toList mSeq)) (Xdm.arrayToList arr)
             | Xdm.Map _ => fail ("XQTY0105", "Cannot place a map directly inside element content", NONE)
             | Xdm.Func _ => fail ("XQTY0105", "Cannot place a function item directly inside element content", NONE))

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
             | SOME {ownerNs, slot = VarThunk {expr, varType, modEnv, state, cached}, ...} =>
                 if !state = 2 then !cached
                 else if !state = 1 then
                   fail ("XQDY0054", "Circular variable dependency involving '$" ^ XmlName.qualifiedName q ^ "'", NONE)
                 else
                   let
                     val () = enterCall ()
                     val () = state := 1
                     val prevMod = !curModNsRef
                     val prevEnv = !curModEnvRef
                     val () = curModNsRef := ownerNs
                     val () = curModEnvRef := modEnv
                     val varDc =
                       case #baseUri (#settings modEnv) of
                         SOME bu => XPath.withStaticBaseUri bu (!dcInitRef)
                       | NONE => !dcInitRef
                     val raw =
                       evalExpr (varDc, [], #namespaces (#settings modEnv), [], pulRef, !initHasFocusRef, expr)
                       handle ex => (curModNsRef := prevMod; curModEnvRef := prevEnv; state := 0; leaveCall (); raise ex)
                     val () = curModNsRef := prevMod
                     val () = curModEnvRef := prevEnv
                     val () = leaveCall ()
                     val checked =
                       case varType of
                         NONE => raw
                       | SOME st => (XPathEval.coerceSequenceType (st, raw) handle ex => (state := 0; raise fromXPathError ex))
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
          val () = enterCall ()
          val prevMod = !curModNsRef
          val prevEnv = !curModEnvRef
          val res =
            (let
               val coercedArgs =
                 ListPair.map (fn ((pName, pTypeOpt), argSeq) =>
                   let
                     val v =
                       case pTypeOpt of
                         NONE => argSeq
                       | SOME st => (XPathEval.coerceSequenceType (st, argSeq) handle ex => raise fromXPathError ex)
                   in (pName, v) end) (#params uf, argSeqs)
               val () = curModNsRef := #ownerNs uf
               val () = curModEnvRef := #modEnv uf
               val fnDc =
                 case #baseUri (#settings (#modEnv uf)) of
                   SOME bu => XPath.withStaticBaseUri bu dc
                 | NONE => dc
               val raw = evalExpr (fnDc, coercedArgs, #namespaces (#settings (#modEnv uf)), [], pulRef, false, #body uf)
             in
               case #retType uf of
                 NONE => raw
               | SOME rt => (XPathEval.coerceSequenceType (rt, raw) handle ex => raise fromXPathError ex)
             end)
            handle ex => (curModNsRef := prevMod; curModEnvRef := prevEnv; leaveCall (); raise ex)
          val () = curModNsRef := prevMod
          val () = curModEnvRef := prevEnv
          val () = leaveCall ()
        in
          res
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

      and evalCallArgsWithPlaceholders (dc, vars, ns, elemNs, pulRef, hasFocus, args : call_arg list) : Xdm.seq option list * int =
        let
          fun step (ArgPlaceholder, (acc, ph)) = (NONE :: acc, ph + 1)
            | step (ArgExpr e, (acc, ph)) = (SOME (evalExpr (dc, vars, ns, elemNs, pulRef, hasFocus, e)) :: acc, ph)
          val (revSlots, phCount) = List.foldl step ([], 0) args
        in (List.rev revSlots, phCount) end

      and fillPlaceholders (slots : Xdm.seq option list, supplied : Xdm.seq list) : Xdm.seq list =
        let
          fun go ([], [], acc) = List.rev acc
            | go (SOME v :: ss, sup, acc) = go (ss, sup, v :: acc)
            | go (NONE :: ss, a :: sup, acc) = go (ss, sup, a :: acc)
            | go _ = fail ("XPTY0004", "Partial function application arity mismatch", NONE)
        in go (slots, supplied, []) end

      and resolveNamedFunc (dc : XPath.dynamic_context, q : XmlName.qname, arity : int, pulRef : XQueryUpdate.pul ref, hasFocus : bool, allowUpdating : bool) : Xdm.seq list -> Xdm.seq =
        case lookupUserFunc (q, arity) of
          SOME uf =>
            if #updating uf andalso not allowUpdating then
              (fn _ => fail ("XUDY0038", "Cannot invoke %updating function '" ^ XmlName.qualifiedName q ^ "' dynamically", NONE))
            else
              (fn argSeqs => callUserFunc (dc, uf, argSeqs, pulRef))
        | NONE =>
            (case XPathEval.lookupBuiltin (q, arity) of
               SOME bf =>
                 (fn argSeqs =>
                   if not hasFocus andalso isContextDependentBuiltin (q, arity) then
                     fail ("XPDY0002", "Context item is absent for '" ^ XmlName.qualifiedName q ^ "'", NONE)
                   else
                     bf (dc, argSeqs) handle ex => raise fromXPathError ex)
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

      and evalLookupKey (dc, vars, ns, elemNs, pulRef, hasFocus, keySpec : lookup_key, item : Xdm.item) : Xdm.seq =
        case item of
          Xdm.Map m =>
            (case keySpec of
               LKNCName k => Option.getOpt (Xdm.mapGet (m, mkStr k), Xdm.empty)
             | LKInt iv => Option.getOpt (Xdm.mapGet (m, mkInt iv), Xdm.empty)
             | LKWild => List.foldr (fn ((_, v), acc) => Xdm.append (v, acc)) Xdm.empty (Xdm.mapEntries m)
             | LKExpr ke =>
                 let val keys = XPathEval.atomize (evalExpr (dc, vars, ns, elemNs, pulRef, hasFocus, ke))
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
                  let val keys = XPathEval.atomize (evalExpr (dc, vars, ns, elemNs, pulRef, hasFocus, ke))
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
                  val () = tickStep ()
                  val pDc = XPath.withContextPosition (pos, sz) (XPath.withContextItem it dc)
                  val pVal = evalExpr (pDc, vars, ns, elemNs, pulRef, true, pred)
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

      and evalFlwor (dc, outerVars, ns, elemNs, pulRef, hasFocus, clauses : flwor_clause list, ret : expr) : Xdm.seq =
        let
          val flworSettings = curSettings ()
          val flworDefaultCmp = curDefaultCmp ()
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
                         val candidates = Xdm.toList (evalExpr (dc, vars, ns, elemNs, pulRef, hasFocus, baseE))
                         val sz = List.length candidates
                         fun evalCand (it, pos) =
                           let
                             val () = tickStep ()
                             val cDc = XPath.withContextPosition (pos, sz) (XPath.withContextItem it dc)
                             val srcItems = Xdm.toList (evalExpr (cDc, vars, ns, elemNs, pulRef, true, source))
                             val ignNodes =
                               case ignore of
                                 NONE => []
                               | SOME igE =>
                                   List.mapPartial (fn Xdm.Node nd => SOME nd | _ => NONE)
                                     (Xdm.toList (evalExpr (cDc, vars, ns, elemNs, pulRef, true, igE)))
                             val evalSub = fn subE => evalExpr (cDc, vars, ns, elemNs, pulRef, true, subE)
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
                  let
                    fun expandOne (tup, outRev) =
                      (tickStep ();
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
                                    in t3 :: outRev end
                                  else outRev
                                else
                                  let
                                    fun go ([], _, acc) = acc
                                      | go ((it, sc) :: rest, p, acc) =
                                          let
                                            val () = tickStep ()
                                            val t1 = bindVar (var, checkVarType (varType, Xdm.singleton it), tup)
                                            val t2 = case posVar of SOME pv => bindVar (pv, seqInt (IntInf.fromInt p), t1) | NONE => t1
                                            val t3 = bindVar (sv, seqDbl sc, t2)
                                          in go (rest, p + 1, t3 :: acc) end
                                  in go (scoredItems, 1, outRev) end
                            | NONE =>
                                let
                                  val () = lastFtScoreRef := 0.0
                                  val items = Xdm.toList (evalExpr (dc, envFor tup, ns, elemNs, pulRef, hasFocus, expr))
                                  val sc = !lastFtScoreRef
                                in
                                  if null items then
                                    if allowingEmpty then
                                      let
                                        val t1 = bindVar (var, checkVarType (varType, Xdm.empty), tup)
                                        val t2 = case posVar of SOME pv => bindVar (pv, seqInt (IntInf.fromInt 0), t1) | NONE => t1
                                        val t3 = bindVar (sv, seqDbl 0.0, t2)
                                      in t3 :: outRev end
                                    else outRev
                                  else
                                    let
                                      fun go ([], _, acc) = acc
                                        | go (it :: rest, p, acc) =
                                            let
                                              val () = tickStep ()
                                              val t1 = bindVar (var, checkVarType (varType, Xdm.singleton it), tup)
                                              val t2 = case posVar of SOME pv => bindVar (pv, seqInt (IntInf.fromInt p), t1) | NONE => t1
                                              val t3 = bindVar (sv, seqDbl sc, t2)
                                            in go (rest, p + 1, t3 :: acc) end
                                    in go (items, 1, outRev) end
                                end)
                       | NONE =>
                           let
                             val items = Xdm.toList (evalExpr (dc, envFor tup, ns, elemNs, pulRef, hasFocus, expr))
                           in
                             if null items then
                               if allowingEmpty then
                                 let
                                   val t1 = bindVar (var, checkVarType (varType, Xdm.empty), tup)
                                   val t2 = case posVar of SOME pv => bindVar (pv, seqInt (IntInf.fromInt 0), t1) | NONE => t1
                                 in t2 :: outRev end
                               else outRev
                             else
                               let
                                 fun go ([], _, acc) = acc
                                   | go (it :: rest, p, acc) =
                                       let
                                         val () = tickStep ()
                                         val t1 = bindVar (var, checkVarType (varType, Xdm.singleton it), tup)
                                         val t2 = case posVar of SOME pv => bindVar (pv, seqInt (IntInf.fromInt p), t1) | NONE => t1
                                       in go (rest, p + 1, t2 :: acc) end
                               in go (items, 1, outRev) end
                           end)
                  in
                    List.rev (List.foldl expandOne [] curTups)
                  end) tuples bs

            | LetClause bs =>
                List.foldl (fn ({var, varType, scoreVar, expr}, curTups) =>
                  List.map (fn tup =>
                    let
                      val () = tickStep ()
                      val () = lastFtScoreRef := 0.0
                      val v = evalExpr (dc, envFor tup, ns, elemNs, pulRef, hasFocus, expr)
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
                    val vec = Vector.fromList (Xdm.toList (evalExpr (dc, envFor tup, ns, elemNs, pulRef, hasFocus, expr)))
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
                        val () = tickStep ()
                        val sTup = bindWinVars (tup, {curItem = #curItem startCond, posVar = #posVar startCond,
                                                      prevItem = #prevItem startCond, nextItem = #nextItem startCond}, idx)
                        val ok =
                          XPathEval.ebv (evalExpr (dc, envFor sTup, ns, elemNs, pulRef, hasFocus, #whenExpr startCond))
                          handle ex => raise fromXPathError ex
                      in (ok, sTup) end

                    fun findEnd (sTup, ec, j) =
                      if j > n then NONE
                      else
                        let
                          val () = tickStep ()
                          val eTup = bindWinVars (sTup, {curItem = #curItem ec, posVar = #posVar ec,
                                                         prevItem = #prevItem ec, nextItem = #nextItem ec}, j)
                          val ok =
                            XPathEval.ebv (evalExpr (dc, envFor eTup, ns, elemNs, pulRef, hasFocus, #whenExpr ec))
                            handle ex => raise fromXPathError ex
                        in
                          if ok then SOME (j, eTup)
                          else findEnd (sTup, ec, j + 1)
                        end

                    fun scanNoEnd (i, sTup, acc) =
                      let
                        fun nextStart k =
                          if k > n then NONE
                          else
                            let val (ok, nxtTup) = startMatches k
                            in if ok then SOME (k, nxtTup) else nextStart (k + 1) end
                      in
                        case nextStart (i + 1) of
                          NONE =>
                            let
                              val winSeq = checkVarType (varType, sliceSeq (i, n))
                              val outTup = bindVar (var, winSeq, sTup)
                            in List.rev (outTup :: acc) end
                        | SOME (nxt, nxtTup) =>
                            let
                              val winSeq = checkVarType (varType, sliceSeq (i, nxt - 1))
                              val outTup = bindVar (var, winSeq, sTup)
                            in scanNoEnd (nxt, nxtTup, outTup :: acc) end
                      end

                    fun scan i acc =
                      if i > n then List.rev acc
                      else
                        let val (sOk, sTup) = startMatches i
                        in
                          if not sOk then scan (i + 1) acc
                          else
                            case endCond of
                              NONE => scanNoEnd (i, sTup, acc)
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
                  (tickStep ();
                   XPathEval.ebv (evalExpr (dc, envFor tup, ns, elemNs, pulRef, hasFocus, wExpr))
                   handle ex => raise fromXPathError ex)) tuples

            | GroupByClause specs =>
                let
                  (* Step 1: evaluate optional := initExpr on every tuple *)
                  val prepped =
                    List.map (fn tup =>
                      (tickStep ();
                       List.foldl (fn ({var, varType, initExpr, ...}, cur) =>
                         case initExpr of
                           NONE => cur
                         | SOME ie =>
                             let val v = checkVarType (varType, evalExpr (dc, envFor cur, ns, elemNs, pulRef, hasFocus, ie))
                             in bindVar (var, v, cur) end) tup specs)) tuples

                  val specCmps =
                    List.map (fn sp =>
                      case #collation sp of
                        NONE => flworDefaultCmp
                      | SOME uri => (XPathEval.compareWithCollation uri handle ex => raise fromXPathError ex)) specs

                  fun atomKey (tup, sp, cmp) =
                    let
                      val v = evalVar (dc, envFor tup, #var sp, pulRef)
                      val atoms = XPathEval.atomize v
                    in
                      case atoms of
                        [] => (NONE, cmp)
                      | [a] =>
                          (* XQuery 3.1 section 3.11.6: untypedAtomic grouping keys are cast to xs:string *)
                          let val a1 = if #builtin a = XdmAtomic.UntypedAtomic then mkStr (XdmAtomic.canonicalString a) else a
                          in (SOME a1, cmp) end
                      | _ => fail ("XPTY0004", "Grouping variable '$" ^ XmlName.qualifiedName (#var sp) ^ "' must evaluate to at most one atomic value", NONE)
                    end

                  (* Insert each tuple into O(log G) balanced tree, preserving first-seen group order *)
                  val groupsRev = ref ([] : ((XdmAtomic.atomic option * (string * string -> order)) list * (XmlName.qname * Xdm.seq) list list ref) list)
                  val groupIndex = ref (GroupKeyMap.empty : (XmlName.qname * Xdm.seq) list list ref GroupKeyMap.map)
                  val () =
                    List.app (fn tup =>
                      let
                        val () = tickStep ()
                        val key = ListPair.map (fn (sp, cmp) => atomKey (tup, sp, cmp)) (specs, specCmps)
                      in
                        case GroupKeyMap.find (!groupIndex, key) of
                          SOME bucket => bucket := tup :: !bucket
                        | NONE =>
                            let val b = ref [tup]
                            in
                              groupIndex := GroupKeyMap.insert (!groupIndex, key, b);
                              groupsRev := (key, b) :: !groupsRev
                            end
                      end) prepped

                  val gVarNames = List.map #var specs
                  fun isGVar q = List.exists (fn g => XmlName.equalExpanded (g, q)) gVarNames

                  fun buildGroupTuple (key, bucket) =
                    let
                      val () = tickStep ()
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
                  val specInfo =
                    List.map (fn sp =>
                      let
                        val cmp =
                          case #collation sp of
                            NONE => flworDefaultCmp
                          | SOME uri => (XPathEval.compareWithCollation uri handle ex => raise fromXPathError ex)
                        val effEmp = Option.getOpt (#emptyOrder sp, #emptyOrder flworSettings)
                      in (#expr sp, #ascending sp, effEmp, cmp) end) specs

                  val keyed =
                    List.map (fn tup =>
                      let
                        val () = tickStep ()
                        val keys =
                          List.map (fn (ex, asc, effEmp, cmp) =>
                            let
                              val atoms = XPathEval.atomize (evalExpr (dc, envFor tup, ns, elemNs, pulRef, hasFocus, ex))
                              val aOpt =
                                case atoms of
                                  [] => NONE
                                | [a] =>
                                    if isNaNAtomic a then NONE
                                    else if #builtin a = XdmAtomic.UntypedAtomic then SOME (mkStr (XdmAtomic.canonicalString a))
                                    else SOME a
                                | _ => fail ("XPTY0004", "Order-by key must evaluate to at most one atomic value", NONE)
                            in (aOpt, asc, effEmp, cmp) end) specInfo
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
                                    (if XPathEval.valueCompare cmp ("eq", a, b) then EQUAL
                                     else if XPathEval.valueCompare cmp ("lt", a, b) then LESS
                                     else GREATER)
                                    handle ex => raise fromXPathError ex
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

                  val sorted = ListSort.sort (fn (x, y) => cmpKeys (#2 x, #2 y)) keyed
                in
                  List.map #1 sorted
                end

            | CountClause v =>
                let
                  fun go ([], _, acc) = List.rev acc
                    | go (tup :: rest, idx, acc) =
                        (tickStep ();
                         go (rest, idx + 1, bindVar (v, seqInt (IntInf.fromInt idx), tup) :: acc))
                in go (tuples, 1, []) end

          val finalTuples = List.foldl stepClause [[]] clauses
          val pieces = List.map (fn tup => evalExpr (dc, envFor tup, ns, elemNs, pulRef, hasFocus, ret)) finalTuples
        in
          List.foldr Xdm.append Xdm.empty pieces
        end

      (* ---- Direct Element Evaluation ---- *)

      and evalDirElem (dc, vars, outerNs, outerElemNs, pulRef, hasFocus, {name, nsDecls, attrs, content} : dir_elem) : Xdm.node =
        let
          val () = enterCall ()
          val res =
            (let
               val st = curSettings ()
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
                                          (XPathEval.atomize (evalExpr (dc, vars, localNsStrings, inScopeElemNs, pulRef, hasFocus, e))))) parts
                   in
                     Xdm.makeAttribute {name = an, value = String.concat pieceStrs}
                   end) attrs

               val dynItemsRev = ref ([] : Xdm.item list)
               val () =
                 List.app (fn c =>
                   case c of
                     DirText s => if s <> "" then dynItemsRev := Xdm.Node (Xdm.makeText s) :: !dynItemsRev else ()
                   | DirCData s => if s <> "" then dynItemsRev := Xdm.Node (Xdm.makeText s) :: !dynItemsRev else ()
                   | DirElem ch => dynItemsRev := Xdm.Node (evalDirElem (dc, vars, localNsStrings, inScopeElemNs, pulRef, hasFocus, ch)) :: !dynItemsRev
                   | DirComment s => dynItemsRev := Xdm.Node (Xdm.makeComment s) :: !dynItemsRev
                   | DirPI {target, data} => dynItemsRev := Xdm.Node (Xdm.makePI {target = target, data = data}) :: !dynItemsRev
                   | DirEnclosed e =>
                       let val vs = Xdm.toList (evalExpr (dc, vars, localNsStrings, inScopeElemNs, pulRef, hasFocus, e))
                       in dynItemsRev := List.revAppend (vs, !dynItemsRev) end) content

               val (encAttrs, encNs, kids) =
                 evalNodeContentItems (#copyNs st, inScopeElemNs, List.rev (!dynItemsRev))
               val allAttrsRaw = directAttrs @ encAttrs
               val () =
                 let
                   val seen = ref (QNameMap.empty : unit QNameMap.map)
                 in
                   List.app (fn a =>
                     let val q1 = Option.valOf (Xdm.nodeName a)
                     in
                       if QNameMap.member (!seen, q1) then
                         fail ("XQDY0025", "Duplicate attribute '" ^ XmlName.qualifiedName q1 ^ "'", NONE)
                       else seen := QNameMap.insert (!seen, q1, ())
                     end) allAttrsRaw
                 end
               val (allAttrs, elemNs) =
                 fixupConstructedNs (name, nsDecls, encNs, outerElemNs, allAttrsRaw)
             in
               if not (#inherit (#copyNs st)) andalso not (null elemNs) andalso not (null kids) then
                 buildNoInheritElement (name, allAttrs, elemNs, kids, #baseUri st)
               else
                 Xdm.makeElement {
                   name = name,
                   attributes = allAttrs,
                   namespaces = elemNs,
                   children = kids,
                   baseUri = #baseUri st
                 }
             end)
            handle ex => (leaveCall (); raise ex)
          val () = leaveCall ()
        in
          res
        end

      (* ---- Computed Constructor Evaluation ---- *)

      and evalCompCtor (dc, vars, ns, elemNs, pulRef, hasFocus, cc : comp_ctor) : Xdm.seq =
        let
          val st = curSettings ()
          fun resolveName (defaultUri, cn) =
            case cn of
              CompNameStatic q => q
            | CompNameExpr e =>
                (case XPathEval.atomize (evalExpr (dc, vars, ns, elemNs, pulRef, hasFocus, e)) of
                   [a] => resolveDynamicQName (defaultUri, a, ns)
                 | _ => fail ("XPTY0004", "Computed constructor name expression must yield a single atomic value", NONE))
          fun atomString e =
            String.concatWith " " (List.map XdmAtomic.canonicalString (XPathEval.atomize (evalExpr (dc, vars, ns, elemNs, pulRef, hasFocus, e))))
        in
          case cc of
            CompDoc e =>
              let
                val () = enterCall ()
                val res =
                  (let
                     val items = Xdm.toList (evalExpr (dc, vars, ns, elemNs, pulRef, hasFocus, e))
                     val (attrs, nsNodes, kids) = evalNodeContentItems (#copyNs st, [], items)
                   in
                     if not (null attrs) orelse not (null nsNodes) then
                       fail ("XPTY0004", "Document constructor cannot contain attribute or namespace nodes", NONE)
                     else
                       Xdm.singleton (Xdm.Node (Xdm.makeDocument {baseUri = #baseUri st, children = kids}))
                   end)
                  handle ex => (leaveCall (); raise ex)
                val () = leaveCall ()
              in res end
          | CompElem {name, content} =>
              let
                val () = enterCall ()
                val res =
                  (let
                     val q = resolveName (#defaultElemNs st, name)
                     val () = validateElemQName q
                     val ownNs =
                       case (#prefix q, #uri q) of
                         (SOME p, SOME u) => [(SOME p, u)]
                       | (NONE, SOME u) => [(NONE, u)]
                       | _ => []
                     val items = case content of NONE => [] | SOME e => Xdm.toList (evalExpr (dc, vars, ns, elemNs, pulRef, hasFocus, e))
                     val (rawAttrs, encNs, kids) = evalNodeContentItems (#copyNs st, ownNs, items)
                     val (fixedAttrs, outNs) = fixupConstructedNs (q, [], encNs, [], rawAttrs)
                   in
                     if not (#inherit (#copyNs st)) andalso not (null outNs) andalso not (null kids) then
                       Xdm.singleton (Xdm.Node (buildNoInheritElement (q, fixedAttrs, outNs, kids, #baseUri st)))
                     else
                       Xdm.singleton (Xdm.Node (Xdm.makeElement {
                         name = q, attributes = fixedAttrs, namespaces = outNs,
                         children = kids, baseUri = #baseUri st
                       }))
                   end)
                  handle ex => (leaveCall (); raise ex)
                val () = leaveCall ()
              in res end
          | CompAttr {name, content} =>
              let
                val q = resolveName (NONE, name)
                val () = validateAttrQName q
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
                  if pStr = "xmlns" orelse uStr = XmlName.xmlnsNamespace orelse
                     (pStr = "xml" andalso uStr <> xmlNs) orelse (pStr <> "xml" andalso uStr = xmlNs) then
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
              let val atoms = XPathEval.atomize (evalExpr (dc, vars, ns, elemNs, pulRef, hasFocus, e))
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
                  if not (XmlName.isNCName tStr) orelse Ascii.eqIgnoreCase (tStr, "xml") then
                    fail ("XQDY0064", "Invalid processing instruction target '" ^ tStr ^ "'", NONE)
                  else ()
                val raw = case content of NONE => "" | SOME e => atomString e
                val () =
                  if String.isSubstring "?>" raw then
                    fail ("XQDY0026", "Processing instruction content cannot contain '?>'", NONE)
                  else ()
                (* Strip leading whitespace per XQuery 3.1 section 3.9.3.5 *)
                val data = Ascii.trimLeft raw
              in
                Xdm.singleton (Xdm.Node (Xdm.makePI {target = tStr, data = data}))
              end
        end

      (* ---- Update 3.0 Runtime Evaluation ---- *)

      and evalUpdate (dc, vars, ns, elemNs, pulRef, hasFocus, upd : update_expr) : Xdm.seq =
        let
          val st = curSettings ()
          (* O(1) prepend; reversed once when PUL is validated/applied/returned *)
          fun addPrim pr = (tickStep (); pulRef := pr :: !pulRef)
          fun evU e = evalExpr (dc, vars, ns, elemNs, pulRef, hasFocus, e)
          fun singleNode (s : Xdm.seq, emptyCode : string, typeCode : string, msg : string) : Xdm.node =
            case Xdm.toList s of
              [] => fail (emptyCode, msg, NONE)
            | [Xdm.Node n] => n
            | _ => fail (typeCode, msg, NONE)

          fun splitInsertSource (items : Xdm.item list) : Xdm.node list * Xdm.node list =
            let
              val (attrs, _, kids) = evalNodeContentItems (#copyNs st, [], items)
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
                | Xdm.CommentNode =>
                    if String.isSubstring "--" repStr orelse (size repStr > 0 andalso String.sub (repStr, size repStr - 1) = #"-") then
                      fail ("XQDY0072", "Comment value cannot contain '--' or end with '-'", NONE)
                    else (addPrim (XQueryUpdate.PReplaceValue {target = t, value = repStr}); Xdm.empty)
                | Xdm.PINode =>
                    if String.isSubstring "?>" repStr then
                      fail ("XQDY0026", "Processing instruction value cannot contain '?>'", NONE)
                    else (addPrim (XQueryUpdate.PReplaceValue {target = t, value = repStr}); Xdm.empty)
                | _ => fail ("XUTY0008", "Cannot replace value of document or namespace node", NONE)
              end

          | UpdRename {target, newName} =>
              let
                val t = singleNode (evU target, "XUDY0027", "XUTY0012", "Rename requires a single element, attribute, or PI node")
                val defUri = if Xdm.nodeKind t = Xdm.ElementNode then #defaultElemNs st else NONE
                val nm =
                  case XPathEval.atomize (evU newName) of
                    [a] => resolveDynamicQName (defUri, a, ns)
                  | _ => fail ("XPTY0004", "Rename new name must evaluate to a single atomic value", NONE)
              in
                case Xdm.nodeKind t of
                  Xdm.ElementNode =>
                    (validateElemQName nm;
                     addPrim (XQueryUpdate.PRename {target = t, newName = nm}); Xdm.empty)
                | Xdm.AttributeNode =>
                    (validateAttrQName nm;
                     addPrim (XQueryUpdate.PRename {target = t, newName = nm}); Xdm.empty)
                | Xdm.PINode =>
                    if #uri nm <> NONE orelse Option.isSome (#prefix nm) orelse
                       not (XmlName.isNCName (#localName nm)) orelse Ascii.eqIgnoreCase (#localName nm, "xml") then
                      fail ("XQDY0064", "Invalid processing-instruction rename target", NONE)
                    else (addPrim (XQueryUpdate.PRename {target = t, newName = nm}); Xdm.empty)
                | _ => fail ("XUTY0012", "Rename target must be an element, attribute, or PI node", NONE)
              end

          | UpdTransform {copies, modify, ret} =>
              let
                (* Copy each source node left-to-right into a fresh TinyTree, extending vars *)
                val (revBindings, copiedTreeIds, modVars) =
                  List.foldl (fn ((vName, srcE), (bAcc, idAcc, curVars)) =>
                    let
                      val orig = singleNode (evalExpr (dc, curVars, ns, elemNs, pulRef, hasFocus, srcE),
                                             "XUTY0013", "XUTY0013", "Copy source must evaluate to a single node")
                      val cp = Xdm.copySubtree orig
                      val nextVars = (vName, Xdm.singleton (Xdm.Node cp)) :: curVars
                    in ((vName, cp) :: bAcc, Xdm.treeId cp :: idAcc, nextVars) end) ([], [], vars) copies
                val copiedBindings = List.rev revBindings
                val localPul = ref XQueryUpdate.emptyPul
                val _ = evalExpr (dc, modVars, ns, elemNs, localPul, hasFocus, modify)
                val pul = List.rev (!localPul)
                val () = XQueryUpdate.checkCopiedTargets (copiedTreeIds, pul)
                val () = XQueryUpdate.validatePulConflicts pul
                val updatedVars =
                  List.foldl (fn ((v, cp), curVars) =>
                    (v, Xdm.singleton (Xdm.Node (XQueryUpdate.applyUpdates (#schema cfg) pul cp))) :: curVars)
                    vars copiedBindings
              in
                evalExpr (dc, updatedVars, ns, elemNs, pulRef, hasFocus, ret)
              end

          | UpdTransformWith {source, modify} =>
              let
                val orig = singleNode (evU source, "XUTY0013", "XUTY0013", "transform with source must evaluate to a single node")
                val cp = Xdm.copySubtree orig
                val localPul = ref XQueryUpdate.emptyPul
                val modDc = XPath.withContextPosition (1, 1) (XPath.withContextItem (Xdm.Node cp) dc)
                val _ = evalExpr (modDc, vars, ns, elemNs, localPul, true, modify)
                val pul = List.rev (!localPul)
                val () = XQueryUpdate.checkCopiedTargets ([Xdm.treeId cp], pul)
                val () = XQueryUpdate.validatePulConflicts pul
                val updated = XQueryUpdate.applyUpdates (#schema cfg) pul cp
              in
                Xdm.singleton (Xdm.Node updated)
              end
        end

      (* ---- Core Expression Evaluator ---- *)

      and evalExpr (dc : XPath.dynamic_context, vars : (XmlName.qname * Xdm.seq) list, ns : (string * string) list, elemNs : (string option * string) list, pulRef : XQueryUpdate.pul ref, hasFocus : bool, e : expr) : Xdm.seq =
        let
          val () = tickStep ()
          fun ev sub = evalExpr (dc, vars, ns, elemNs, pulRef, hasFocus, sub)
          fun lazyRange (lo : IntInf.int, hi : IntInf.int) : Xdm.seq =
            if IntInf.> (lo, hi) then Xdm.empty
            else
              Xdm.fromThunk (fn () =>
                (tickStep ();
                 SOME (Xdm.Atomic (mkInt lo), lazyRange (IntInf.+ (lo, IntInf.fromInt 1), hi))))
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
              if not hasFocus then fail ("XPDY0002", "Context item is absent", NONE)
              else
                (case XPath.contextItemOf dc of
                   SOME it => Xdm.singleton it
                 | NONE => fail ("XPDY0002", "Context item is absent", NONE))
          | ESeq es =>
              List.foldr (fn (sub, acc) => Xdm.append (ev sub, acc)) Xdm.empty es
          | EFlwor {clauses, ret} => evalFlwor (dc, vars, ns, elemNs, pulRef, hasFocus, clauses, ret)
          | EQuant {every, bindings, sat} =>
              let
                fun loop (curVars, []) = (XPathEval.ebv (evalExpr (dc, curVars, ns, elemNs, pulRef, hasFocus, sat)) handle ex => raise fromXPathError ex)
                  | loop (curVars, (v, vtOpt, bExpr) :: more) =
                      let val items = Xdm.toList (evalExpr (dc, curVars, ns, elemNs, pulRef, hasFocus, bExpr))
                          fun bindIt it =
                            let
                              val () = tickStep ()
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
                val cmp = curDefaultCmp ()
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
                              XPathEval.deepEqual cmp (tgtSeq, Xdm.fromList (List.map Xdm.Atomic oAtoms))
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
                      in evalExpr (dc, vs, ns, elemNs, pulRef, hasFocus, #body default) end
                  | tryCases ({var, types, body} :: rest) =
                      if List.exists (fn st => XPathEval.matchSequenceType (st, v)) types then
                        let val vs = case var of SOME q => (q, v) :: vars | NONE => vars
                        in evalExpr (dc, vs, ns, elemNs, pulRef, hasFocus, body) end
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
                           in evalExpr (dc, cVars, ns, elemNs, pulRef, hasFocus, cb) end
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
               | OpGenEq => seqBool (XPathEval.generalCompare (curDefaultCmp ()) ("=", ev a, ev b) handle ex => raise fromXPathError ex)
               | OpGenNe => seqBool (XPathEval.generalCompare (curDefaultCmp ()) ("!=", ev a, ev b) handle ex => raise fromXPathError ex)
               | OpGenLt => seqBool (XPathEval.generalCompare (curDefaultCmp ()) ("<", ev a, ev b) handle ex => raise fromXPathError ex)
               | OpGenLe => seqBool (XPathEval.generalCompare (curDefaultCmp ()) ("<=", ev a, ev b) handle ex => raise fromXPathError ex)
               | OpGenGt => seqBool (XPathEval.generalCompare (curDefaultCmp ()) (">", ev a, ev b) handle ex => raise fromXPathError ex)
               | OpGenGe => seqBool (XPathEval.generalCompare (curDefaultCmp ()) (">=", ev a, ev b) handle ex => raise fromXPathError ex)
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
                       (SOME lo, SOME hi) => lazyRange (lo, hi)
                     | _ => Xdm.empty
                   end
               | OpUnion => (XPathEval.combineNodes ("union", ev a, ev b) handle ex => raise fromXPathError ex)
               | OpIntersect => (XPathEval.combineNodes ("intersect", ev a, ev b) handle ex => raise fromXPathError ex)
               | OpExcept => (XPathEval.combineNodes ("except", ev a, ev b) handle ex => raise fromXPathError ex)
               | _ => (XPathEval.evalArith dc (arithOpName oper, ev a, ev b) handle ex => raise fromXPathError ex))
          | EUnary (oper, a) => (XPathEval.evalUnary (unaryOpName oper, ev a) handle ex => raise fromXPathError ex)
          | ESimpleMap (a, b) =>
              let
                val items = Xdm.toList (ev a)
                val sz = List.length items
                fun go ([], _, acc) = Xdm.fromList (List.rev acc)
                  | go (it :: rest, pos, acc) =
                      let
                        val () = tickStep ()
                        val mDc = XPath.withContextPosition (pos, sz) (XPath.withContextItem it dc)
                        val out = Xdm.toList (evalExpr (mDc, vars, ns, elemNs, pulRef, true, b))
                      in go (rest, pos + 1, List.revAppend (out, acc)) end
              in go (items, 1, []) end
          | ERoot =>
              if not hasFocus then fail ("XPDY0002", "Context item is absent for '/'", NONE)
              else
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
                  if not hasFocus then fail ("XPDY0002", "Context item is absent for axis step", NONE)
                  else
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
                                val () = tickStep ()
                                val sDc = XPath.withContextPosition (pos, sz) (XPath.withContextItem it dc)
                                val outItems = Xdm.toList (evalExpr (sDc, vars, ns, elemNs, pulRef, true, step))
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
                        val (slots, phCount) = evalCallArgsWithPlaceholders (dc, vars, ns, elemNs, pulRef, hasFocus, args)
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
                      let val pieces = List.map (fn it => evalLookupKey (dc, vars, ns, elemNs, pulRef, hasFocus, k, it)) (Xdm.toList curSeq)
                      in List.foldr Xdm.append Xdm.empty pieces end
              in List.foldl applyOp (ev base) ops end
          | EUnaryLookup k =>
              if not hasFocus then fail ("XPDY0002", "Context item is absent for unary lookup '?'", NONE)
              else
                (case XPath.contextItemOf dc of
                   SOME it => evalLookupKey (dc, vars, ns, elemNs, pulRef, hasFocus, k, it)
                 | NONE => fail ("XPDY0002", "Context item is absent for unary lookup '?'", NONE))
          | EArrow {base, target, args} =>
              let
                val firstVal = ev base
                val (slots, phCount) = evalCallArgsWithPlaceholders (dc, vars, ns, elemNs, pulRef, hasFocus, args)
                val allSlots = SOME firstVal :: slots
              in
                case target of
                  ArrowQName q =>
                    let val f = resolveNamedFunc (dc, q, List.length allSlots, pulRef, hasFocus, phCount = 0)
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
                val (slots, phCount) = evalCallArgsWithPlaceholders (dc, vars, ns, elemNs, pulRef, hasFocus, args)
                val f = resolveNamedFunc (dc, name, arity, pulRef, hasFocus, phCount = 0)
              in
                if phCount = 0 then f (List.map Option.valOf slots)
                else
                  Xdm.singleton (Xdm.Func (Xdm.makeFunc {
                    name = NONE, arity = phCount,
                    call = fn sup => f (fillPlaceholders (slots, sup))
                  }))
              end
          | ENamedFuncRef {name, arity} =>
              let val f = resolveNamedFunc (dc, name, arity, pulRef, hasFocus, false)
              in
                Xdm.singleton (Xdm.Func (Xdm.makeFunc {
                  name = SOME name,
                  arity = arity,
                  call = f
                }))
              end
          | EInlineFunc {annotations, params, retType, body} =>
              if hasUpdatingAnn annotations then
                Xdm.singleton (Xdm.Func (Xdm.makeFunc {
                  name = NONE,
                  arity = List.length params,
                  call = fn _ => fail ("XUDY0038", "Cannot invoke %updating inline function dynamically", NONE)
                }))
              else
                let
                  val capturedVars = vars
                  val capturedNs = ns
                  val capturedElemNs = elemNs
                  val capturedDc = dc
                  val capturedModNs = !curModNsRef
                  val capturedModEnv = !curModEnvRef
                in
                  Xdm.singleton (Xdm.Func (Xdm.makeFunc {
                    name = NONE,
                    arity = List.length params,
                    call = fn argSeqs =>
                      let
                        val () = enterCall ()
                        val prevMod = !curModNsRef
                        val prevEnv = !curModEnvRef
                        val res =
                          (let
                             val bound =
                               ListPair.map (fn ((pName, pTypeOpt), aSeq) =>
                                 let
                                   val v =
                                     case pTypeOpt of
                                       NONE => aSeq
                                     | SOME st => (XPathEval.coerceSequenceType (st, aSeq) handle ex => raise fromXPathError ex)
                                 in (pName, v) end) (params, argSeqs)
                             val () = curModNsRef := capturedModNs
                             val () = curModEnvRef := capturedModEnv
                             val raw = evalExpr (capturedDc, bound @ capturedVars, capturedNs, capturedElemNs, pulRef, false, body)
                           in
                             case retType of
                               NONE => raw
                             | SOME rt => (XPathEval.coerceSequenceType (rt, raw) handle ex => raise fromXPathError ex)
                           end)
                          handle ex => (curModNsRef := prevMod; curModEnvRef := prevEnv; leaveCall (); raise ex)
                        val () = curModNsRef := prevMod
                        val () = curModEnvRef := prevEnv
                        val () = leaveCall ()
                      in
                        res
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
          | EDirElem de => Xdm.singleton (Xdm.Node (evalDirElem (dc, vars, ns, elemNs, pulRef, hasFocus, de)))
          | EDirComment s => Xdm.singleton (Xdm.Node (Xdm.makeComment s))
          | EDirPI {target, data} => Xdm.singleton (Xdm.Node (Xdm.makePI {target = target, data = data}))
          | ECompCtor cc => evalCompCtor (dc, vars, ns, elemNs, pulRef, hasFocus, cc)
          | EStringCtor parts =>
              let
                val strs =
                  List.map (fn StrCtorChars s => s
                             | StrCtorInterp NONE => ""
                             | StrCtorInterp (SOME ex) =>
                                 String.concatWith " " (List.map XdmAtomic.canonicalString (XPathEval.atomize (ev ex)))) parts
              in seqStr (String.concat strs) end
          | EUpdate upd => evalUpdate (dc, vars, ns, elemNs, pulRef, hasFocus, upd)
          | EFTContains {source, selection, ignore} =>
              let
                val srcItems = Xdm.toList (ev source)
                val ignNodes =
                  case ignore of
                    NONE => []
                  | SOME igE =>
                      if hasFocus then
                        List.mapPartial (fn Xdm.Node nd => SOME nd | _ => NONE) (Xdm.toList (ev igE))
                      else
                        List.concat (List.map (fn si =>
                          let val iDc = XPath.withContextPosition (1, 1) (XPath.withContextItem si dc)
                          in List.mapPartial (fn Xdm.Node nd => SOME nd | _ => NONE)
                               (Xdm.toList (evalExpr (iDc, vars, ns, elemNs, pulRef, true, igE))) end) srcItems)
                val (matched, sc) =
                  XQueryFullText.evalContains (#linguistic cfg, ev, srcItems, ignNodes, selection)
                val () = lastFtScoreRef := sc
              in seqBool matched end
        end

      and evalValCmp (opStr, s1, s2) =
        case (XPathEval.atomize s1, XPathEval.atomize s2) of
          ([], _) => Xdm.empty
        | (_, []) => Xdm.empty
        | ([a], [b]) => seqBool (XPathEval.valueCompare (curDefaultCmp ()) (opStr, a, b) handle ex => raise fromXPathError ex)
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

      (* Register all publicly visible user functions on dc so F&O 3.1 HOFs can call them *)
      val dcWithFuncs =
        List.foldl (fn (uf, accDc) =>
          if #isPrivate uf andalso Option.isSome (#ownerNs uf) then accDc
          else
            XPath.withCustomFunction (#name uf, #arity uf, fn (callDc, argSeqs) =>
              if #updating uf then
                fail ("XUDY0038", "Cannot invoke %updating function '" ^ XmlName.qualifiedName (#name uf) ^ "' dynamically", NONE)
              else
                callUserFunc (callDc, uf, argSeqs, topPulRef)) accDc) dc2 allUserFuncs
      val () = dcInitRef := dcWithFuncs
      val () = initHasFocusRef := Option.isSome (XPath.contextItemOf dcWithFuncs)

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
                               (case Xdm.toList (evalExpr (curDc, [], #namespaces settings, [], topPulRef, Option.isSome (XPath.contextItemOf curDc), defE)) of
                                  [it] => SOME it
                                | _ => fail ("XPTY0004", "Context item default must be a single item", NONE))
                           | NONE => NONE)
                    else
                      (case value of
                         SOME ve =>
                           (case Xdm.toList (evalExpr (curDc, [], #namespaces settings, [], topPulRef, Option.isSome (XPath.contextItemOf curDc), ve)) of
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
      val () = dcInitRef := dcFinal
      val () = initHasFocusRef := Option.isSome (XPath.contextItemOf dcFinal)

      (* Populate global variable table *)
      val () =
        let
          fun registerPrologVars (ownerOpt : string option, mEnv : mod_env, prolog) =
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
                                  slot = VarThunk {expr = defE, varType = varType, modEnv = mEnv, state = ref 0, cached = ref Xdm.empty}} :: !globalVarTable
                            | NONE =>
                                fail ("XPDY0002", "External variable '$" ^ XmlName.qualifiedName name ^ "' has no supplied value", NONE)))
                    else
                      (case value of
                         SOME ve =>
                           globalVarTable := {name = name, ownerNs = ownerOpt, isPrivate = priv,
                             slot = VarThunk {expr = ve, varType = varType, modEnv = mEnv, state = ref 0, cached = ref Xdm.empty}} :: !globalVarTable
                       | NONE => ())
                  end
              | _ => ()) prolog
        in
          List.app (fn (tns, im, mEnv) => registerPrologVars (SOME tns, mEnv, prologOf im)) importedModEnvs;
          registerPrologVars (NONE, mainModEnv, mainProlog)
        end

      val resultSeq =
        evalExpr (dcFinal, [], #namespaces settings, [], topPulRef, !initHasFocusRef, mainBody)
        handle ex => raise fromXPathError ex

      val finalPul = List.rev (!topPulRef)
      val updatesOpt =
        if #isUpdatingQuery cq orelse not (null finalPul) then
          (XQueryUpdate.validatePulConflicts finalPul;
           SOME finalPul)
        else NONE
    in
      {value = resultSeq, updates = updatesOpt}
    end
end
