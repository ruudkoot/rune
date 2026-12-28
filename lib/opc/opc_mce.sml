(* ISO/IEC 29500-3:2015 Markup Compatibility and Extensibility (MCE)
   tree and streaming preprocessor (docs/plans/lib/ooxml.md, M2).

   Implements: OPC_MCE *)
structure OpcMce :> OPC_MCE =
struct
  val mceNamespace = "http://schemas.openxmlformats.org/markup-compatibility/2006"

  datatype mce_error_kind =
      MustUnderstandUnsupported of string
    | InvalidAlternateContent
    | InvalidPrefixList of string
    | UnboundPrefix of string
    | MisplacedMceAttribute of string

  exception MceError of {
    kind : mce_error_kind,
    message : string
  }

  fun fail (kind, msg) = raise MceError {kind = kind, message = msg}

  type config = {
    understoodNamespaces : string list,
    applicationDefinedExtElements : {uri : string, localName : string} list,
    preserveIgnorableWhenMarked : bool,
    strictStructuralChecks : bool
  }

  fun defaultConfig (understood : string list) : config = {
    understoodNamespaces = understood,
    applicationDefinedExtElements = [],
    preserveIgnorableWhenMarked = false,
    strictStructuralChecks = true
  }

  type name_pattern = string * string option (* uri, SOME localName or NONE for wildcard * *)

  type scope = {
    nsMap : string StringMap.map,
    ignorable : StringSet.set,
    processContent : name_pattern list,
    preserveElems : name_pattern list,
    preserveAttrs : name_pattern list
  }

  fun isUnderstood (uSet : StringSet.set, uriOpt : string option) : bool =
    case uriOpt of
      NONE => true
    | SOME u =>
        u = XmlName.xmlNamespace orelse u = XmlName.xmlnsNamespace orelse StringSet.member (uSet, u)

  fun matchesPattern (pats : name_pattern list, uri : string, localName : string) : bool =
    List.exists (fn (u, locOpt) =>
      u = uri andalso (case locOpt of NONE => true | SOME l => l = localName)) pats

  fun isExtElem (cfg : config, uriOpt : string option, localName : string) : bool =
    case uriOpt of
      NONE => false
    | SOME u =>
        List.exists (fn {uri, localName = ln} => uri = u andalso ln = localName)
          (#applicationDefinedExtElements cfg)

  fun splitTokens (s : string) : string list =
    String.tokens (fn c => c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r") s

  fun resolvePrefix (nsMap : string StringMap.map, p : string) : string =
    if p = "xml" then XmlName.xmlNamespace
    else
      case StringMap.find (nsMap, p) of
        SOME u => u
      | NONE => fail (UnboundPrefix p, "unbound namespace prefix '" ^ p ^ "' in MCE attribute")

  fun parseNamePatterns (nsMap : string StringMap.map, raw : string) : name_pattern list =
    List.map
      (fn tok =>
        case String.fields (fn c => c = #":") tok of
          [p, "*"] => (resolvePrefix (nsMap, p), NONE)
        | [p, loc] =>
            if String.size p = 0 orelse String.size loc = 0 then
              fail (InvalidPrefixList tok, "invalid QName pattern '" ^ tok ^ "' in MCE attribute")
            else (resolvePrefix (nsMap, p), SOME loc)
        | _ => fail (InvalidPrefixList tok, "expected prefix:local or prefix:* in MCE attribute, got '" ^ tok ^ "'"))
      (splitTokens raw)

  fun pushNamespaces (nsMap : string StringMap.map, decls : XmlStream.ns_decl list) : string StringMap.map =
    List.foldl
      (fn ({prefix = NONE, ...}, m) => m
        | ({prefix = SOME p, uri}, m) =>
            if String.size uri = 0 then StringMap.remove (m, p)
            else StringMap.insert (m, p, uri))
      nsMap decls

  fun applyMceAttrs (cfg : config, uSet : StringSet.set, sc : scope,
                     decls : XmlStream.ns_decl list,
                     attrs : Xml.attribute list) : scope * Xml.attribute list =
    let
      val nsMap1 = pushNamespaces (#nsMap sc, decls)
      val ignRef = ref (#ignorable sc)
      val pcRef = ref (#processContent sc)
      val peRef = ref (#preserveElems sc)
      val paRef = ref (#preserveAttrs sc)
      val keptRev = ref ([] : Xml.attribute list)
      val () =
        List.app
          (fn a =>
            if #uri (#name a) = SOME mceNamespace then
              (case #localName (#name a) of
                 "Ignorable" =>
                   List.app
                     (fn p =>
                       let val u = resolvePrefix (nsMap1, p)
                       in ignRef := StringSet.add (!ignRef, u) end)
                     (splitTokens (#value a))
               | "ProcessContent" =>
                   pcRef := parseNamePatterns (nsMap1, #value a) @ !pcRef
               | "MustUnderstand" =>
                   List.app
                     (fn p =>
                       let val u = resolvePrefix (nsMap1, p)
                       in
                         if not (isUnderstood (uSet, SOME u)) then
                           fail (MustUnderstandUnsupported u,
                                 "mc:MustUnderstand requires unsupported namespace '" ^ u ^ "'")
                         else ()
                       end)
                     (splitTokens (#value a))
               | "PreserveElements" =>
                   peRef := parseNamePatterns (nsMap1, #value a) @ !peRef
               | "PreserveAttributes" =>
                   paRef := parseNamePatterns (nsMap1, #value a) @ !paRef
               | other =>
                   if #strictStructuralChecks cfg then
                     fail (MisplacedMceAttribute other, "unexpected MCE attribute 'mc:" ^ other ^ "'")
                   else ())
            else keptRev := a :: !keptRev)
          attrs
      val sc1 : scope = {
        nsMap = nsMap1,
        ignorable = !ignRef,
        processContent = !pcRef,
        preserveElems = !peRef,
        preserveAttrs = !paRef
      }
      (* Drop attributes in ignorable non-understood namespaces unless preserved *)
      val filteredAttrs =
        List.filter
          (fn a =>
            case #uri (#name a) of
              NONE => true
            | SOME u =>
                if isUnderstood (uSet, SOME u) then true
                else if StringSet.member (#ignorable sc1, u) then
                  #preserveIgnorableWhenMarked cfg
                  andalso matchesPattern (#preserveAttrs sc1, u, #localName (#name a))
                else true)
          (List.rev (!keptRev))
    in
      (sc1, filteredAttrs)
    end

  fun filterDecls (cfg : config, uSet : StringSet.set, sc : scope, decls : XmlStream.ns_decl list)
      : XmlStream.ns_decl list =
    let
      fun isPreservedUri u =
        #preserveIgnorableWhenMarked cfg
        andalso (List.exists (fn (pu, _) => pu = u) (#preserveElems sc)
                 orelse List.exists (fn (pu, _) => pu = u) (#preserveAttrs sc))
    in
      List.filter
        (fn {uri, ...} =>
          uri <> mceNamespace
          andalso (isUnderstood (uSet, SOME uri)
                   orelse not (StringSet.member (#ignorable sc, uri))
                   orelse isPreservedUri uri))
        decls
    end

  fun preprocessElement (cfg : config, inheritedNs : (string option * string) list)
      (rootElem : Xml.element) : Xml.node list =
    let
      val uSet = List.foldl (fn (u, s) => StringSet.add (s, u)) StringSet.empty (#understoodNamespaces cfg)
      val initNsMap =
        List.foldl
          (fn ((NONE, _), m) => m
            | ((SOME p, u), m) => if size u = 0 then m else StringMap.insert (m, p, u))
          StringMap.empty inheritedNs
      val initScope : scope = {
        nsMap = initNsMap,
        ignorable = StringSet.empty,
        processContent = [],
        preserveElems = [],
        preserveAttrs = []
      }

      fun evalAltContent (sc : scope, acElem : Xml.element) : Xml.node list =
        let
          val (sc1, _) = applyMceAttrs (cfg, uSet, sc, #namespaces acElem, #attributes acElem)
          val childEls = Xml.childElements acElem
          fun checkRequires (branchScope : scope, choiceElem : Xml.element) : bool =
            case Xml.attrVal (choiceElem, "Requires") of
              NONE =>
                if #strictStructuralChecks cfg then
                  fail (InvalidAlternateContent, "mc:Choice missing required 'Requires' attribute")
                else false
            | SOME reqStr =>
                let
                  val prefs = splitTokens reqStr
                in
                  if null prefs then
                    (if #strictStructuralChecks cfg then
                       fail (InvalidAlternateContent, "mc:Choice 'Requires' attribute is empty")
                     else false)
                  else
                    List.all (fn p =>
                      case StringMap.find (#nsMap branchScope, p) of
                        SOME u => isUnderstood (uSet, SOME u)
                      | NONE =>
                          if p = "xml" then true
                          else if #strictStructuralChecks cfg then
                            fail (UnboundPrefix p, "unbound prefix '" ^ p ^ "' in mc:Choice Requires")
                          else false) prefs
                end

          fun validateRest ([], _) = ()
            | validateRest (ch :: rest, hadFallback) =
                if #uri (#name ch) = SOME mceNamespace andalso #localName (#name ch) = "Choice" then
                  (if hadFallback andalso #strictStructuralChecks cfg then
                     fail (InvalidAlternateContent, "mc:Choice may not appear after mc:Fallback")
                   else ();
                   validateRest (rest, hadFallback))
                else if #uri (#name ch) = SOME mceNamespace andalso #localName (#name ch) = "Fallback" then
                  (if hadFallback andalso #strictStructuralChecks cfg then
                     fail (InvalidAlternateContent, "duplicate mc:Fallback in mc:AlternateContent")
                   else ();
                   validateRest (rest, true))
                else if #strictStructuralChecks cfg then
                  fail (InvalidAlternateContent,
                        "unexpected child '" ^ #localName (#name ch) ^ "' inside mc:AlternateContent")
                else validateRest (rest, hadFallback)

          fun pickBranch ([], sawChoice, sawFallback) =
                let
                  val () =
                    if not sawChoice andalso #strictStructuralChecks cfg then
                      fail (InvalidAlternateContent, "mc:AlternateContent must contain at least one mc:Choice")
                    else ()
                in
                  case sawFallback of
                    SOME (fbScope, fbElem) =>
                      List.concat (List.map (evalNode fbScope) (#children fbElem))
                  | NONE => []
                end
            | pickBranch (ch :: rest, sawChoice, sawFallback) =
                if #uri (#name ch) = SOME mceNamespace andalso #localName (#name ch) = "Choice" then
                  let
                    val () =
                      if isSome sawFallback andalso #strictStructuralChecks cfg then
                        fail (InvalidAlternateContent, "mc:Choice may not appear after mc:Fallback")
                      else ()
                    val (chScope, _) =
                      applyMceAttrs (cfg, uSet, sc1, #namespaces ch,
                        List.filter (fn a => not (#uri (#name a) = NONE andalso #localName (#name a) = "Requires"))
                          (#attributes ch))
                  in
                    if checkRequires (chScope, ch) then
                      (validateRest (rest, isSome sawFallback);
                       List.concat (List.map (evalNode chScope) (#children ch)))
                    else pickBranch (rest, true, sawFallback)
                  end
                else if #uri (#name ch) = SOME mceNamespace andalso #localName (#name ch) = "Fallback" then
                  let
                    val (fbScope, _) = applyMceAttrs (cfg, uSet, sc1, #namespaces ch, #attributes ch)
                  in
                    case sawFallback of
                      SOME _ =>
                        if #strictStructuralChecks cfg then
                          fail (InvalidAlternateContent, "duplicate mc:Fallback in mc:AlternateContent")
                        else pickBranch (rest, sawChoice, sawFallback)
                    | NONE => pickBranch (rest, sawChoice, SOME (fbScope, ch))
                  end
                else if #strictStructuralChecks cfg then
                  fail (InvalidAlternateContent,
                        "unexpected child '" ^ #localName (#name ch) ^ "' inside mc:AlternateContent")
                else pickBranch (rest, sawChoice, sawFallback)
        in
          pickBranch (childEls, false, NONE)
        end

      and evalElem (sc : scope, e : Xml.element) : Xml.node list =
        if #uri (#name e) = SOME mceNamespace andalso #localName (#name e) = "AlternateContent" then
          evalAltContent (sc, e)
        else if #uri (#name e) = SOME mceNamespace andalso #strictStructuralChecks cfg then
          fail (InvalidAlternateContent,
                "unexpected MCE element 'mc:" ^ #localName (#name e) ^ "' outside mc:AlternateContent")
        else if isExtElem (cfg, #uri (#name e), #localName (#name e)) then
          (* ISO/IEC 29500-3 section 10.1.3: suspend MCE inside application-defined extension elements *)
          [Xml.Element e]
        else
          let
            val (sc1, attrs1) = applyMceAttrs (cfg, uSet, sc, #namespaces e, #attributes e)
            val uriOpt = #uri (#name e)
            val loc = #localName (#name e)
          in
            case uriOpt of
              SOME u =>
                if not (isUnderstood (uSet, SOME u)) andalso StringSet.member (#ignorable sc1, u) then
                  if #preserveIgnorableWhenMarked cfg andalso matchesPattern (#preserveElems sc1, u, loc) then
                    let
                      val ch1 = List.concat (List.map (evalNode sc1) (#children e))
                    in
                      [Xml.Element {
                        name = #name e,
                        namespaces = #namespaces e,
                        attributes = attrs1,
                        children = ch1
                      }]
                    end
                  else if matchesPattern (#processContent sc1, u, loc) then
                    List.concat (List.map (evalNode sc1) (#children e))
                  else []
                else
                  let
                    val ch1 = List.concat (List.map (evalNode sc1) (#children e))
                    val ns1 = filterDecls (cfg, uSet, sc1, #namespaces e)
                  in
                    [Xml.Element {
                      name = #name e,
                      namespaces = ns1,
                      attributes = attrs1,
                      children = ch1
                    }]
                  end
            | NONE =>
                let
                  val ch1 = List.concat (List.map (evalNode sc1) (#children e))
                  val ns1 = filterDecls (cfg, uSet, sc1, #namespaces e)
                in
                  [Xml.Element {
                    name = #name e,
                    namespaces = ns1,
                    attributes = attrs1,
                    children = ch1
                  }]
                end
          end

      and evalNode (sc : scope) (n : Xml.node) : Xml.node list =
        case n of
          Xml.Element e => evalElem (sc, e)
        | other => [other]
    in
      evalElem (initScope, rootElem)
    end

  fun preprocessDocument (cfg : config) (doc : Xml.document) : Xml.document =
    case preprocessElement (cfg, []) (#root doc) of
      [Xml.Element newRoot] =>
        {
          version = #version doc,
          encoding = #encoding doc,
          standalone = #standalone doc,
          baseUri = #baseUri doc,
          prolog = #prolog doc,
          doctype = #doctype doc,
          root = newRoot,
          epilog = #epilog doc
        }
    | _ => fail (InvalidAlternateContent, "MCE preprocessing did not yield a single root element")

  (* ---- Bounded-memory streaming MCE filter ---- *)

  datatype frame_action =
      ActKeep of scope
    | ActUnwrap of scope
    | ActSkip of scope
    | ActExt of scope        (* inside application-defined extension element: pass verbatim *)
    | ActAltRoot of {scope : scope, matched : bool ref, sawChoice : bool ref, sawFallback : bool ref}
    | ActAltBranchKeep of scope
    | ActAltBranchSkip of scope

  type stream_reader = {
    cfg : config,
    uSet : StringSet.set,
    inner : XmlStream.reader,
    stack : frame_action list ref,
    pending : (XmlStream.event * XmlPos.span) list ref
  }

  fun topScope (st : frame_action list) : scope =
    case st of
      [] => {nsMap = StringMap.empty, ignorable = StringSet.empty,
             processContent = [], preserveElems = [], preserveAttrs = []}
    | ActKeep s :: _ => s
    | ActUnwrap s :: _ => s
    | ActSkip s :: _ => s
    | ActExt s :: _ => s
    | ActAltRoot {scope, ...} :: _ => scope
    | ActAltBranchKeep s :: _ => s
    | ActAltBranchSkip s :: _ => s

  fun isSkipping (st : frame_action list) : bool =
    case st of
      ActSkip _ :: _ => true
    | ActAltBranchSkip _ :: _ => true
    | ActAltRoot _ :: _ => true
    | _ => false

  fun isInExt (st : frame_action list) : bool =
    case st of
      ActExt _ :: _ => true
    | _ => false

  fun filterStream (cfg : config) (reader : XmlStream.reader) : stream_reader = {
    cfg = cfg,
    uSet = List.foldl (fn (u, s) => StringSet.add (s, u)) StringSet.empty (#understoodNamespaces cfg),
    inner = reader,
    stack = ref [],
    pending = ref []
  }

  fun nextEvent (sr as {cfg, uSet, inner, stack, pending} : stream_reader)
      : (XmlStream.event * XmlPos.span) option =
    case !pending of
      ev :: rest => (pending := rest; SOME ev)
    | [] =>
        (case XmlStream.next inner of
           NONE => NONE
         | SOME (ev, sp) =>
             let
               val st = !stack
             in
               case ev of
                 XmlStream.StartElement {name, namespaces, attributes, empty} =>
                   if isInExt st then
                     (stack := ActExt (topScope st) :: st;
                      SOME (ev, sp))
                   else if (case st of ActSkip _ :: _ => true | ActAltBranchSkip _ :: _ => true | _ => false) then
                     (stack := ActSkip (topScope st) :: st;
                      nextEvent sr)
                   else
                     (case st of
                        ActAltRoot {scope = acScope, matched, sawChoice, sawFallback} :: _ =>
                          if #uri name = SOME mceNamespace andalso #localName name = "Choice" then
                            let
                              val () =
                                if !sawFallback andalso #strictStructuralChecks cfg then
                                  fail (InvalidAlternateContent, "mc:Choice may not appear after mc:Fallback")
                                else ()
                              val () = sawChoice := true
                            in
                              if !matched then
                                (stack := ActAltBranchSkip acScope :: st; nextEvent sr)
                              else
                                let
                                  val reqAttr =
                                    List.find (fn a => #uri (#name a) = NONE andalso #localName (#name a) = "Requires") attributes
                                  val nonReq =
                                    List.filter (fn a => not (#uri (#name a) = NONE andalso #localName (#name a) = "Requires")) attributes
                                  val (chScope, _) = applyMceAttrs (cfg, uSet, acScope, namespaces, nonReq)
                                  val ok =
                                    case reqAttr of
                                      NONE =>
                                        if #strictStructuralChecks cfg then
                                          fail (InvalidAlternateContent, "mc:Choice missing required 'Requires' attribute")
                                        else false
                                    | SOME a =>
                                        let val prefs = splitTokens (#value a)
                                        in
                                          if null prefs then
                                            (if #strictStructuralChecks cfg then
                                               fail (InvalidAlternateContent, "mc:Choice 'Requires' is empty")
                                             else false)
                                          else
                                            List.all (fn p =>
                                              case StringMap.find (#nsMap chScope, p) of
                                                SOME u => isUnderstood (uSet, SOME u)
                                              | NONE =>
                                                  if p = "xml" then true
                                                  else if #strictStructuralChecks cfg then
                                                    fail (UnboundPrefix p, "unbound prefix '" ^ p ^ "' in mc:Choice Requires")
                                                  else false) prefs
                                        end
                                in
                                  if ok then
                                    (matched := true; stack := ActAltBranchKeep chScope :: st; nextEvent sr)
                                  else
                                    (stack := ActAltBranchSkip chScope :: st; nextEvent sr)
                                end
                            end
                          else if #uri name = SOME mceNamespace andalso #localName name = "Fallback" then
                            let
                              val () =
                                if !sawFallback andalso #strictStructuralChecks cfg then
                                  fail (InvalidAlternateContent, "duplicate mc:Fallback in mc:AlternateContent")
                                else ()
                              val () = sawFallback := true
                              val (fbScope, _) = applyMceAttrs (cfg, uSet, acScope, namespaces, attributes)
                            in
                              if !matched then
                                (stack := ActAltBranchSkip fbScope :: st; nextEvent sr)
                              else
                                (matched := true; stack := ActAltBranchKeep fbScope :: st; nextEvent sr)
                            end
                          else if #strictStructuralChecks cfg then
                            fail (InvalidAlternateContent, "unexpected child inside mc:AlternateContent")
                          else
                            (stack := ActSkip acScope :: st; nextEvent sr)
                      | _ =>
                          let
                            val sc0 = topScope st
                          in
                            if #uri name = SOME mceNamespace andalso #localName name = "AlternateContent" then
                              let val (acScope, _) = applyMceAttrs (cfg, uSet, sc0, namespaces, attributes)
                              in
                                stack := ActAltRoot {scope = acScope, matched = ref false, sawChoice = ref false, sawFallback = ref false} :: st;
                                nextEvent sr
                              end
                            else if #uri name = SOME mceNamespace andalso #strictStructuralChecks cfg then
                              fail (InvalidAlternateContent,
                                    "unexpected MCE element 'mc:" ^ #localName name ^ "' outside mc:AlternateContent")
                            else if isExtElem (cfg, #uri name, #localName name) then
                              (stack := ActExt sc0 :: st; SOME (ev, sp))
                            else
                              let
                                val (sc1, attrs1) = applyMceAttrs (cfg, uSet, sc0, namespaces, attributes)
                                val uriOpt = #uri name
                                val loc = #localName name
                              in
                                case uriOpt of
                                  SOME u =>
                                    if not (isUnderstood (uSet, SOME u)) andalso StringSet.member (#ignorable sc1, u) then
                                      if #preserveIgnorableWhenMarked cfg andalso matchesPattern (#preserveElems sc1, u, loc) then
                                        (stack := ActKeep sc1 :: st;
                                         SOME (XmlStream.StartElement {
                                           name = name, namespaces = namespaces, attributes = attrs1, empty = empty
                                         }, sp))
                                      else if matchesPattern (#processContent sc1, u, loc) then
                                        (stack := ActUnwrap sc1 :: st; nextEvent sr)
                                      else
                                        (stack := ActSkip sc1 :: st; nextEvent sr)
                                    else
                                      let val ns1 = filterDecls (cfg, uSet, sc1, namespaces)
                                      in
                                        stack := ActKeep sc1 :: st;
                                        SOME (XmlStream.StartElement {
                                          name = name, namespaces = ns1, attributes = attrs1, empty = empty
                                        }, sp)
                                      end
                                | NONE =>
                                    let val ns1 = filterDecls (cfg, uSet, sc1, namespaces)
                                    in
                                      stack := ActKeep sc1 :: st;
                                      SOME (XmlStream.StartElement {
                                        name = name, namespaces = ns1, attributes = attrs1, empty = empty
                                      }, sp)
                                    end
                              end
                          end)
               | XmlStream.EndElement _ =>
                   (case st of
                      [] => SOME (ev, sp)
                    | ActKeep _ :: rest => (stack := rest; SOME (ev, sp))
                    | ActExt _ :: rest => (stack := rest; SOME (ev, sp))
                    | ActUnwrap _ :: rest => (stack := rest; nextEvent sr)
                    | ActSkip _ :: rest => (stack := rest; nextEvent sr)
                    | ActAltRoot {sawChoice, ...} :: rest =>
                        (stack := rest;
                         if not (!sawChoice) andalso #strictStructuralChecks cfg then
                           fail (InvalidAlternateContent, "mc:AlternateContent must contain at least one mc:Choice")
                         else nextEvent sr)
                    | ActAltBranchKeep _ :: rest => (stack := rest; nextEvent sr)
                    | ActAltBranchSkip _ :: rest => (stack := rest; nextEvent sr))
               | _ =>
                   if isSkipping st then nextEvent sr
                   else SOME (ev, sp)
             end)

  fun foldStream f init sr =
    let
      fun lp acc =
        case nextEvent sr of
          NONE => acc
        | SOME (ev, sp) => lp (f (ev, sp, acc))
    in lp init end
end
