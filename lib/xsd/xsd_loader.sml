(* XML Schema 1.1 schema document loader, composer (include, chameleon, import,
   redefine, override), component resolver, facet merger, XPath precompiler,
   and Counting Automaton compiler. *)
structure XsdLoader =
struct
  structure M = XsdModel
  structure A = XdmAtomic

  (* ---- Namespace scope tracking while walking Xml.element trees ---- *)

  fun updateNsScope (scope : (string * string) list, decls : XmlStream.ns_decl list)
      : (string * string) list =
    let
      fun step ({prefix, uri}, sc) =
        let
          val key = case prefix of NONE => "" | SOME p => p
          val filtered = List.filter (fn (k, _) => k <> key) sc
        in
          if size uri = 0 then filtered
          else (key, uri) :: filtered
        end
    in
      List.foldl step scope decls
    end

  fun lookupNs (scope : (string * string) list, prefOpt : string option) : string option =
    let val key = case prefOpt of NONE => "" | SOME p => p
    in
      if key = "xml" then SOME M.xmlNs
      else
        case List.find (fn (k, _) => k = key) scope of
          SOME (_, u) => M.normUri (SOME u)
        | NONE => NONE
    end

  fun isXsElem (el : Xml.element, localName : string) : bool =
    M.normUri (#uri (#name el)) = SOME M.xsNs andalso #localName (#name el) = localName

  fun attrOpt (el : Xml.element, localName : string) : string option =
    case List.find (fn a => M.normUri (#uri (#name a)) = NONE andalso #localName (#name a) = localName)
           (#attributes el) of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun vcAttrOpt (el : Xml.element, localName : string) : string option =
    case List.find (fn a => M.normUri (#uri (#name a)) = SOME M.vcNs andalso #localName (#name a) = localName)
           (#attributes el) of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun childElems (el : Xml.element) : Xml.element list =
    List.mapPartial (fn Xml.Element ch => SOME ch | _ => NONE) (#children el)

  fun parseBoolAttr (raw : string, attrName : string) : bool =
    case M.wsCollapse raw of
      "true" => true
    | "1" => true
    | "false" => false
    | "0" => false
    | s => M.schemaFail ("s4s-att-invalid-value",
             "Invalid boolean value '" ^ s ^ "' for attribute @" ^ attrName, NONE)

  fun parseNonNegInt (raw : string, attrName : string) : int =
    let val s = M.wsCollapse raw
    in
      case Int.fromString s of
        SOME n =>
          if n >= 0 andalso CharVector.all Char.isDigit s then n
          else M.schemaFail ("s4s-att-invalid-value",
                 "Invalid nonNegativeInteger '" ^ s ^ "' for @" ^ attrName, NONE)
      | NONE => M.schemaFail ("s4s-att-invalid-value",
                  "Invalid nonNegativeInteger '" ^ s ^ "' for @" ^ attrName, NONE)
    end

  fun parsePosInt (raw : string, attrName : string) : int =
    let val n = parseNonNegInt (raw, attrName)
    in
      if n > 0 then n
      else M.schemaFail ("s4s-att-invalid-value",
             "Expected positiveInteger for @" ^ attrName ^ ", got 0", NONE)
    end

  fun parseOccurs (el : Xml.element) : M.occurs =
    let
      val mn =
        case attrOpt (el, "minOccurs") of
          NONE => 1
        | SOME s => parseNonNegInt (s, "minOccurs")
      val mx =
        case attrOpt (el, "maxOccurs") of
          NONE => M.Bounded 1
        | SOME s =>
            let val c = M.wsCollapse s
            in
              if c = "unbounded" then M.Unbounded
              else M.Bounded (parseNonNegInt (c, "maxOccurs"))
            end
      val () =
        case mx of
          M.Unbounded => ()
        | M.Bounded m =>
            if mn > m then
              M.schemaFail ("p-props-correct.2.1",
                "minOccurs (" ^ Int.toString mn ^ ") exceeds maxOccurs (" ^ Int.toString m ^ ")",
                NONE)
            else ()
    in
      {min = mn, max = mx}
    end

  fun parseDerivSet (rawOpt : string option, defaultSet : M.deriv_set, allowListUnion : bool)
      : M.deriv_set =
    case rawOpt of
      NONE => defaultSet
    | SOME raw =>
        let
          val c = M.wsCollapse raw
        in
          if size c = 0 then M.emptyDerivSet
          else if c = "#all" then M.allDerivSet
          else
            let
              val toks = M.splitTokens c
              fun addTok (t, ds : M.deriv_set) : M.deriv_set =
                case t of
                  "extension" => {extension = true, restriction = #restriction ds,
                                  substitution = #substitution ds, list = #list ds, union = #union ds}
                | "restriction" => {extension = #extension ds, restriction = true,
                                    substitution = #substitution ds, list = #list ds, union = #union ds}
                | "substitution" => {extension = #extension ds, restriction = #restriction ds,
                                     substitution = true, list = #list ds, union = #union ds}
                | "list" =>
                    if allowListUnion then
                      {extension = #extension ds, restriction = #restriction ds,
                       substitution = #substitution ds, list = true, union = #union ds}
                    else M.schemaFail ("s4s-att-invalid-value", "Invalid block token 'list'", NONE)
                | "union" =>
                    if allowListUnion then
                      {extension = #extension ds, restriction = #restriction ds,
                       substitution = #substitution ds, list = #list ds, union = true}
                    else M.schemaFail ("s4s-att-invalid-value", "Invalid block token 'union'", NONE)
                | _ => M.schemaFail ("s4s-att-invalid-value", "Unknown derivation token '" ^ t ^ "'", NONE)
            in
              List.foldl addTok M.emptyDerivSet toks
            end
        end

  fun resolveSchemaQName (scope : (string * string) list,
                          chameleonTns : string option,
                          raw : string) : XmlName.qname =
    let val c = M.wsCollapse raw
    in
      case XmlName.splitQName c of
        NONE => M.schemaFail ("s4s-att-invalid-value", "Invalid QName '" ^ raw ^ "'", NONE)
      | SOME (NONE, loc) =>
          (case lookupNs (scope, NONE) of
             SOME u => {uri = SOME u, localName = loc, prefix = NONE}
           | NONE => {uri = chameleonTns, localName = loc, prefix = NONE})
      | SOME (SOME pref, loc) =>
          (case lookupNs (scope, SOME pref) of
             SOME u => {uri = SOME u, localName = loc, prefix = SOME pref}
           | NONE => M.schemaFail ("src-resolve",
                       "Unbound namespace prefix '" ^ pref ^ "' in QName '" ^ raw ^ "'", NONE))
    end

  fun parseVersionNum (s : string) : int * int =
    let
      val c = M.wsCollapse s
      val parts = String.fields (fn ch => ch = #".") c
    in
      case parts of
        [a] => (Option.getOpt (Int.fromString a, 0), 0)
      | [a, b] => (Option.getOpt (Int.fromString a, 0), Option.getOpt (Int.fromString b, 0))
      | _ => (0, 0)
    end

  fun cmpVer ((a1, b1), (a2, b2)) =
    case Int.compare (a1, a2) of
      EQUAL => Int.compare (b1, b2)
    | ord => ord

  (* XSD 1.1 section 4.2.1 conditional inclusion via vc:* attributes. *)
  fun elementIncludedByVc (xsd1_0 : bool, el : Xml.element) : bool =
    if xsd1_0 then true
    else
      let
        val curVer = (1, 1)
        val minOk =
          case vcAttrOpt (el, "minVersion") of
            NONE => true
          | SOME s => cmpVer (curVer, parseVersionNum s) <> LESS
        val maxOk =
          case vcAttrOpt (el, "maxVersion") of
            NONE => true
          | SOME s => cmpVer (curVer, parseVersionNum s) = LESS
      in
        minOk andalso maxOk
      end

  fun filterVcElem (xsd1_0 : bool, el : Xml.element) : Xml.element =
    let
      fun filtNode (Xml.Element ch) =
            if elementIncludedByVc (xsd1_0, ch) then
              SOME (Xml.Element (filterVcElem (xsd1_0, ch)))
            else NONE
        | filtNode other = SOME other
    in
      {
        name = #name el,
        namespaces = #namespaces el,
        attributes = #attributes el,
        children = List.mapPartial filtNode (#children el)
      }
    end

  (* ---- XPath compilation for <xs:assert>, <xs:assertion>, <xs:alternative>, selector/field ---- *)

  fun resolveXpathDefNs (attrVal : string option, inherited : string option,
                         tns : string option, scope : (string * string) list) : string option =
    case attrVal of
      NONE => inherited
    | SOME raw =>
        (case M.wsCollapse raw of
           "##local" => NONE
         | "##targetNamespace" => tns
         | "##defaultNamespace" => lookupNs (scope, NONE)
         | u => M.normUri (SOME u))

  fun compileXPathSpec (exprText : string,
                        xpathDefNs : string option,
                        scope : (string * string) list,
                        baseUri : Uri.t option) : M.xpath_spec =
    let
      val sc0 = XPath.withDefaultElementNs xpathDefNs XPath.defaultStatic
      val sc1 =
        List.foldl (fn ((p, u), sc) =>
          if size p = 0 then sc else XPath.withNamespace (p, u) sc) sc0 scope
      val sc2 =
        case baseUri of
          SOME u => XPath.withBaseUri u sc1
        | NONE => sc1
      val compiled =
        XPath.compile sc2 exprText
        handle XPath.XPathError {message, ...} =>
          M.schemaFail ("c-xpath",
            "Invalid XPath expression '" ^ exprText ^ "': " ^ message, NONE)
    in
      {
        exprText = exprText,
        compiled = compiled,
        xpathDefaultNs = xpathDefNs,
        nsBindings = scope,
        baseUri = baseUri
      }
    end

  (* ---- Wildcard parsing (<xs:any> and <xs:anyAttribute>) ---- *)

  fun parseProcessContents (el : Xml.element) : M.process_contents =
    case attrOpt (el, "processContents") of
      NONE => M.PCStrict
    | SOME raw =>
        (case M.wsCollapse raw of
           "strict" => M.PCStrict
         | "lax" => M.PCLax
         | "skip" => M.PCSkip
         | s => M.schemaFail ("s4s-att-invalid-value",
                  "Invalid processContents '" ^ s ^ "'", NONE))

  fun parseWildcard (xsd1_0 : bool, el : Xml.element, tns : string option,
                     chameleonTns : string option, scope : (string * string) list,
                     isAttrWild : bool) : M.wildcard =
    let
      val nsAttr = attrOpt (el, "namespace")
      val notNsAttr = attrOpt (el, "notNamespace")
      val notQNameAttr = attrOpt (el, "notQName")
      val () =
        if xsd1_0 andalso (isSome notNsAttr orelse isSome notQNameAttr) then
          M.schemaFail ("s4s-att-not-allowed",
            "notNamespace/notQName are XSD 1.1 features not allowed in XSD 1.0 mode", NONE)
        else ()
      val () =
        if isSome nsAttr andalso isSome notNsAttr then
          M.schemaFail ("src-wildcard.1",
            "namespace and notNamespace cannot both appear on a wildcard", NONE)
        else ()
      val nsConstraint =
        case (nsAttr, notNsAttr) of
          (NONE, NONE) => M.NsAny
        | (SOME raw, NONE) =>
            let val c = M.wsCollapse raw
            in
              if c = "##any" orelse size c = 0 then M.NsAny
              else if c = "##other" then
                (case tns of
                   SOME u => M.NsNot [SOME u, NONE]
                 | NONE => M.NsNot [NONE])
              else
                let
                  val items =
                    List.map (fn tok =>
                      if tok = "##targetNamespace" then tns
                      else if tok = "##local" then NONE
                      else M.normUri (SOME tok)) (M.splitTokens c)
                in
                  M.NsEnum items
                end
            end
        | (NONE, SOME raw) =>
            let
              val items =
                List.map (fn tok =>
                  if tok = "##targetNamespace" then tns
                  else if tok = "##local" then NONE
                  else M.normUri (SOME tok)) (M.splitTokens (M.wsCollapse raw))
            in
              M.NsNot items
            end
        | (SOME _, SOME _) => M.NsAny
      val (disNames, disDef, disSib) =
        case notQNameAttr of
          NONE => ([], false, false)
        | SOME raw =>
            let
              fun step (tok, (qs, df, ds)) =
                if tok = "##defined" then (qs, true, ds)
                else if tok = "##definedSibling" then
                  if isAttrWild then
                    M.schemaFail ("s4s-att-invalid-value",
                      "##definedSibling is not allowed on <xs:anyAttribute>", NONE)
                  else (qs, df, true)
                else (resolveSchemaQName (scope, chameleonTns, tok) :: qs, df, ds)
            in
              List.foldl step ([], false, false) (M.splitTokens (M.wsCollapse raw))
            end
    in
      {
        ns = nsConstraint,
        disallowedNames = List.rev disNames,
        disallowDefined = disDef,
        disallowDefinedSibling = disSib,
        processContents = parseProcessContents el,
        definedSiblings = []
      }
    end

  (* ---- Raw AST collected during Phase 1 before cross-reference resolution ---- *)

  datatype raw_simple_body =
      RawSimpleRestrict of {base : XmlName.qname, facets : M.facet_set}
    | RawSimpleList of XmlName.qname
    | RawSimpleUnion of XmlName.qname list

  type raw_simple = {
    name : XmlName.qname,
    final : M.deriv_set,
    body : raw_simple_body
  }

  datatype raw_attr_item =
      RawAttrLocal of {
        name : XmlName.qname,
        typeName : XmlName.qname,
        use : M.attr_use_kind,
        valueConstraint : M.value_constraint,
        inheritable : bool
      }
    | RawAttrRef of {
        refQName : XmlName.qname,
        use : M.attr_use_kind,
        valueConstraint : M.value_constraint,
        inheritable : bool option
      }
    | RawAttrGroupRef of XmlName.qname

  datatype raw_ic_ref =
      RawICDef of M.identity_constraint
    | RawICRef of XmlName.qname

  datatype raw_particle_term =
      RPEmpty
    | RPElemLocal of {
        name : XmlName.qname,
        typeName : XmlName.qname option,
        valueConstraint : M.value_constraint,
        nillable : bool,
        block : M.deriv_set,
        alternatives : M.type_alternative list,
        ics : raw_ic_ref list
      }
    | RPElemRef of XmlName.qname
    | RPGroupRef of XmlName.qname
    | RPWildcard of M.wildcard
    | RPSequence of raw_particle list
    | RPChoice of raw_particle list
    | RPAll of raw_particle list

  and raw_particle = RParticle of {
    term : raw_particle_term,
    min : int,
    max : M.max_occurs
  }

  type raw_default_oc = {
    mode : M.open_content_mode,
    appliesToEmpty : bool
  }

  datatype raw_complex_body =
      RawComplexDirect of {
        mixed : bool,
        particle : raw_particle option,
        openContent : M.open_content_mode option,
        attrItems : raw_attr_item list,
        anyAttr : M.wildcard option,
        assertions : M.xpath_spec list
      }
    | RawSimpleContent of {
        base : XmlName.qname,
        method : M.deriv_method,
        facets : M.facet_set,
        inlineSimple : XmlName.qname option,
        attrItems : raw_attr_item list,
        anyAttr : M.wildcard option,
        assertions : M.xpath_spec list
      }
    | RawComplexContent of {
        base : XmlName.qname,
        method : M.deriv_method,
        mixedOpt : bool option,
        particle : raw_particle option,
        openContent : M.open_content_mode option,
        attrItems : raw_attr_item list,
        anyAttr : M.wildcard option,
        assertions : M.xpath_spec list
      }

  type raw_complex = {
    name : XmlName.qname,
    abstract : bool,
    mixed : bool,
    block : M.deriv_set,
    final : M.deriv_set,
    defaultAttrsGroup : XmlName.qname option,
    defaultOpenContent : raw_default_oc option,
    body : raw_complex_body
  }

  type raw_global_elem = {
    name : XmlName.qname,
    typeName : XmlName.qname option,
    valueConstraint : M.value_constraint,
    nillable : bool,
    abstract : bool,
    substHeads : XmlName.qname list,
    block : M.deriv_set,
    final : M.deriv_set,
    alternatives : M.type_alternative list,
    ics : raw_ic_ref list
  }

  type raw_attr_group = {
    name : XmlName.qname,
    attrItems : raw_attr_item list,
    anyAttr : M.wildcard option
  }

  type raw_group = {
    name : XmlName.qname,
    particle : raw_particle
  }

  type raw_registry = {
    nextAnon : int ref,
    simpleTypes : raw_simple M.qmap ref,
    complexTypes : raw_complex M.qmap ref,
    elements : raw_global_elem M.qmap ref,
    attributes : M.attr_decl M.qmap ref,
    groups : raw_group M.qmap ref,
    attrGroups : raw_attr_group M.qmap ref,
    notations : XmlName.qname M.qmap ref,
    ics : M.identity_constraint M.qmap ref,
    visitedUris : string list ref
  }

  fun mkRegistry () : raw_registry = {
    nextAnon = ref 1,
    simpleTypes = ref M.qEmpty,
    complexTypes = ref M.qEmpty,
    elements = ref M.qEmpty,
    attributes = ref M.qEmpty,
    groups = ref M.qEmpty,
    attrGroups = ref M.qEmpty,
    notations = ref M.qEmpty,
    ics = ref M.qEmpty,
    visitedUris = ref []
  }

  fun freshAnon (reg : raw_registry) : XmlName.qname =
    let val id = !(#nextAnon reg)
    in (#nextAnon reg) := id + 1; M.anonQName id end

  (* ---- Override and Redefine XML transformation helpers ---- *)

  datatype decl_kind =
      DKSimpleType | DKComplexType | DKElement | DKAttribute | DKGroup | DKAttrGroup | DKNotation

  fun declKindOf (el : Xml.element) : (decl_kind * string) option =
    if M.normUri (#uri (#name el)) <> SOME M.xsNs then NONE
    else
      case attrOpt (el, "name") of
        NONE => NONE
      | SOME nm =>
          let val c = M.wsCollapse nm
          in
            case #localName (#name el) of
              "simpleType" => SOME (DKSimpleType, c)
            | "complexType" => SOME (DKComplexType, c)
            | "element" => SOME (DKElement, c)
            | "attribute" => SOME (DKAttribute, c)
            | "group" => SOME (DKGroup, c)
            | "attributeGroup" => SOME (DKAttrGroup, c)
            | "notation" => SOME (DKNotation, c)
            | _ => NONE
          end

  (* Rewrite self-references to `oldName` inside a <xs:redefine> child to `shadowName`. *)
  fun rewriteRedefineRefs (el : Xml.element, scope0 : (string * string) list,
                           tns : string option, chameleonTns : string option,
                           oldName : string, shadowName : string) : Xml.element =
    let
      val scope = updateNsScope (scope0, #namespaces el)
      fun rewriteAttr (a as {name, value, attrType, specified} : Xml.attribute) : Xml.attribute =
        let val ln = #localName name
        in
          if M.normUri (#uri name) = NONE andalso (ln = "base" orelse ln = "ref") then
            let
              val q = resolveSchemaQName (scope, chameleonTns, value)
              val targetUri = case tns of SOME u => SOME u | NONE => chameleonTns
            in
              if M.normUri (#uri q) = targetUri andalso #localName q = oldName then
                let
                  val newVal =
                    case #prefix q of
                      NONE => shadowName
                    | SOME p => p ^ ":" ^ shadowName
                in
                  {name = name, value = newVal, attrType = attrType, specified = specified}
                end
              else a
            end
            handle M.SchemaError _ => a
          else a
        end
      fun rewriteChild (Xml.Element ch) =
            Xml.Element (rewriteRedefineRefs (ch, scope, tns, chameleonTns, oldName, shadowName))
        | rewriteChild other = other
    in
      {
        name = #name el,
        namespaces = #namespaces el,
        attributes = List.map rewriteAttr (#attributes el),
        children = List.map rewriteChild (#children el)
      }
    end

  fun renameDeclElem (el : Xml.element, newName : string) : Xml.element =
    {
      name = #name el,
      namespaces = #namespaces el,
      attributes =
        List.map (fn a =>
          if M.normUri (#uri (#name a)) = NONE andalso #localName (#name a) = "name" then
            {name = #name a, value = newName, attrType = #attrType a, specified = #specified a}
          else a) (#attributes el),
      children = #children el
    }

  (* ---- Schema context while walking a single <xs:schema> document ---- *)

  type doc_ctx = {
    cfg : M.config,
    reg : raw_registry,
    tns : string option,
    chameleonTns : string option,
    elemFormQualified : bool,
    attrFormQualified : bool,
    blockDefault : M.deriv_set,
    finalDefault : M.deriv_set,
    xpathDefaultNs : string option,
    defaultAttrsGroup : XmlName.qname option,
    defaultOpenContent : raw_default_oc option,
    baseUri : Uri.t option
  }

  fun localElemQName (dctx : doc_ctx, el : Xml.element, localName : string) : XmlName.qname =
    case attrOpt (el, "targetNamespace") of
      SOME explicitTns =>
        if #xsd1_0 (#cfg dctx) then
          M.schemaFail ("s4s-att-not-allowed",
            "@targetNamespace on local element is an XSD 1.1 feature", NONE)
        else {uri = M.normUri (SOME explicitTns), localName = localName, prefix = NONE}
    | NONE =>
        let
          val qualified =
            case attrOpt (el, "form") of
              SOME f =>
                (case M.wsCollapse f of
                   "qualified" => true
                 | "unqualified" => false
                 | s => M.schemaFail ("s4s-att-invalid-value", "Invalid form '" ^ s ^ "'", NONE))
            | NONE => #elemFormQualified dctx
        in
          {uri = if qualified then #tns dctx else NONE, localName = localName, prefix = NONE}
        end

  fun localAttrQName (dctx : doc_ctx, el : Xml.element, localName : string) : XmlName.qname =
    case attrOpt (el, "targetNamespace") of
      SOME explicitTns =>
        if #xsd1_0 (#cfg dctx) then
          M.schemaFail ("s4s-att-not-allowed",
            "@targetNamespace on local attribute is an XSD 1.1 feature", NONE)
        else {uri = M.normUri (SOME explicitTns), localName = localName, prefix = NONE}
    | NONE =>
        let
          val qualified =
            case attrOpt (el, "form") of
              SOME f =>
                (case M.wsCollapse f of
                   "qualified" => true
                 | "unqualified" => false
                 | s => M.schemaFail ("s4s-att-invalid-value", "Invalid form '" ^ s ^ "'", NONE))
            | NONE => #attrFormQualified dctx
        in
          {uri = if qualified then #tns dctx else NONE, localName = localName, prefix = NONE}
        end

  fun parseValueConstraint (el : Xml.element) : M.value_constraint =
    case (attrOpt (el, "default"), attrOpt (el, "fixed")) of
      (NONE, NONE) => M.VCNone
    | (SOME d, NONE) => M.VCDefault d
    | (NONE, SOME f) => M.VCFixed f
    | (SOME _, SOME _) =>
        M.schemaFail ("src-attribute.1",
          "default and fixed cannot both appear on the same declaration", NONE)

  fun parseFacets (dctx : doc_ctx, children : Xml.element list, parentScope : (string * string) list)
      : M.facet_set =
    let
      val xsd1_0 = #xsd1_0 (#cfg dctx)
      val lengthR = ref (NONE : (int * bool) option)
      val minLengthR = ref (NONE : (int * bool) option)
      val maxLengthR = ref (NONE : (int * bool) option)
      val wsR = ref (NONE : (M.ws_mode * bool) option)
      val maxIncR = ref (NONE : (string * bool) option)
      val maxExcR = ref (NONE : (string * bool) option)
      val minIncR = ref (NONE : (string * bool) option)
      val minExcR = ref (NONE : (string * bool) option)
      val totDigR = ref (NONE : (int * bool) option)
      val fracDigR = ref (NONE : (int * bool) option)
      val tzR = ref (NONE : (M.tz_mode * bool) option)
      val patsRev = ref ([] : (string * Regex.regex) list)
      val enumsRev = ref ([] : M.enum_entry list)
      val assertsRev = ref ([] : M.xpath_spec list)

      fun isFixed (el : Xml.element) : bool =
        case attrOpt (el, "fixed") of
          NONE => false
        | SOME s => parseBoolAttr (s, "fixed")

      fun reqVal (el : Xml.element, nm : string) : string =
        case attrOpt (el, "value") of
          SOME v => v
        | NONE => M.schemaFail ("s4s-att-must-appear",
                    "Facet <xs:" ^ nm ^ "> requires @value", NONE)

      fun processFacet (el : Xml.element) =
        if M.normUri (#uri (#name el)) <> SOME M.xsNs then ()
        else
          let
            val loc = #localName (#name el)
            val sc = updateNsScope (parentScope, #namespaces el)
          in
            case loc of
              "length" => lengthR := SOME (parseNonNegInt (reqVal (el, loc), "value"), isFixed el)
            | "minLength" => minLengthR := SOME (parseNonNegInt (reqVal (el, loc), "value"), isFixed el)
            | "maxLength" => maxLengthR := SOME (parseNonNegInt (reqVal (el, loc), "value"), isFixed el)
            | "whiteSpace" =>
                let
                  val mode =
                    case M.wsCollapse (reqVal (el, loc)) of
                      "preserve" => M.WsPreserve
                    | "replace" => M.WsReplace
                    | "collapse" => M.WsCollapse
                    | s => M.schemaFail ("s4s-att-invalid-value", "Invalid whiteSpace '" ^ s ^ "'", NONE)
                in
                  wsR := SOME (mode, isFixed el)
                end
            | "maxInclusive" => maxIncR := SOME (reqVal (el, loc), isFixed el)
            | "maxExclusive" => maxExcR := SOME (reqVal (el, loc), isFixed el)
            | "minInclusive" => minIncR := SOME (reqVal (el, loc), isFixed el)
            | "minExclusive" => minExcR := SOME (reqVal (el, loc), isFixed el)
            | "totalDigits" => totDigR := SOME (parsePosInt (reqVal (el, loc), "value"), isFixed el)
            | "fractionDigits" => fracDigR := SOME (parseNonNegInt (reqVal (el, loc), "value"), isFixed el)
            | "explicitTimezone" =>
                if xsd1_0 then
                  M.schemaFail ("s4s-elt-not-allowed",
                    "<xs:explicitTimezone> is an XSD 1.1 facet not allowed in XSD 1.0 mode", NONE)
                else
                  let
                    val tz =
                      case M.wsCollapse (reqVal (el, loc)) of
                        "optional" => M.TzOptional
                      | "required" => M.TzRequired
                      | "prohibited" => M.TzProhibited
                      | s => M.schemaFail ("s4s-att-invalid-value", "Invalid explicitTimezone '" ^ s ^ "'", NONE)
                  in
                    tzR := SOME (tz, isFixed el)
                  end
            | "pattern" =>
                let
                  val pStr = reqVal (el, loc)
                  val re =
                    Regex.compile {dialect = Regex.Xsd1_1, flags = Regex.defaultFlags, maxSteps = NONE} pStr
                    handle Regex.RegexError {message, ...} =>
                      M.schemaFail ("cvc-regex",
                        "Invalid XSD 1.1 pattern '" ^ pStr ^ "': " ^ message, NONE)
                in
                  patsRev := (pStr, re) :: !patsRev
                end
            | "enumeration" =>
                enumsRev := {lexical = reqVal (el, loc), nsBindings = sc} :: !enumsRev
            | "assertion" =>
                if xsd1_0 then
                  M.schemaFail ("s4s-elt-not-allowed",
                    "<xs:assertion> is an XSD 1.1 facet not allowed in XSD 1.0 mode", NONE)
                else
                  let
                    val testStr =
                      case attrOpt (el, "test") of
                        SOME t => t
                      | NONE => M.schemaFail ("s4s-att-must-appear", "<xs:assertion> requires @test", NONE)
                    val xdn = resolveXpathDefNs (attrOpt (el, "xpathDefaultNamespace"),
                                #xpathDefaultNs dctx, #tns dctx, sc)
                    val spec = compileXPathSpec (testStr, xdn, sc, #baseUri dctx)
                  in
                    assertsRev := spec :: !assertsRev
                  end
            | _ => ()
          end

      val () = List.app processFacet children
      val patGroups = case List.rev (!patsRev) of [] => [] | xs => [xs]
      val enumSteps = case List.rev (!enumsRev) of [] => [] | xs => [xs]
    in
      {
        length = !lengthR,
        minLength = !minLengthR,
        maxLength = !maxLengthR,
        whiteSpace = !wsR,
        maxInclusive = !maxIncR,
        maxExclusive = !maxExcR,
        minInclusive = !minIncR,
        minExclusive = !minExcR,
        totalDigits = !totDigR,
        fractionDigits = !fracDigR,
        explicitTimezone = !tzR,
        patternGroups = patGroups,
        enumSteps = enumSteps,
        assertions = List.rev (!assertsRev)
      }
    end

  fun parseOpenContent (dctx : doc_ctx, el : Xml.element, parentScope : (string * string) list)
      : M.open_content_mode =
    let
      val () =
        if #xsd1_0 (#cfg dctx) then
          M.schemaFail ("s4s-elt-not-allowed",
            "<xs:openContent> is an XSD 1.1 feature not allowed in XSD 1.0 mode", NONE)
        else ()
      val sc = updateNsScope (parentScope, #namespaces el)
      val modeStr = Option.getOpt (Option.map M.wsCollapse (attrOpt (el, "mode")), "interleave")
    in
      if modeStr = "none" then M.OCNone
      else
        let
          val anyEl =
            case List.find (fn ch => isXsElem (ch, "any")) (childElems el) of
              SOME a => a
            | NONE => M.schemaFail ("s4s-elt-must-match",
                        "<xs:openContent mode=\"" ^ modeStr ^ "\"> requires an <xs:any> child", NONE)
          val anySc = updateNsScope (sc, #namespaces anyEl)
          val wc = parseWildcard (#xsd1_0 (#cfg dctx), anyEl, #tns dctx, #chameleonTns dctx, anySc, false)
        in
          case modeStr of
            "interleave" => M.OCInterleave wc
          | "suffix" => M.OCSuffix wc
          | _ => M.schemaFail ("s4s-att-invalid-value", "Invalid openContent mode '" ^ modeStr ^ "'", NONE)
        end
    end

  fun parseAssertElem (dctx : doc_ctx, el : Xml.element, parentScope : (string * string) list)
      : M.xpath_spec =
    let
      val () =
        if #xsd1_0 (#cfg dctx) then
          M.schemaFail ("s4s-elt-not-allowed",
            "<xs:assert> is an XSD 1.1 feature not allowed in XSD 1.0 mode", NONE)
        else ()
      val sc = updateNsScope (parentScope, #namespaces el)
      val testStr =
        case attrOpt (el, "test") of
          SOME t => t
        | NONE => M.schemaFail ("s4s-att-must-appear", "<xs:assert> requires @test", NONE)
      val xdn = resolveXpathDefNs (attrOpt (el, "xpathDefaultNamespace"),
                  #xpathDefaultNs dctx, #tns dctx, sc)
    in
      compileXPathSpec (testStr, xdn, sc, #baseUri dctx)
    end

  fun parseSimpleType (dctx : doc_ctx, el : Xml.element, qname : XmlName.qname,
                       parentScope : (string * string) list) : raw_simple =
    let
      val sc = updateNsScope (parentScope, #namespaces el)
      val finalSet = parseDerivSet (attrOpt (el, "final"), #finalDefault dctx, true)
      val kids = List.filter (fn ch => not (isXsElem (ch, "annotation"))) (childElems el)
      val body =
        case kids of
          [ch] =>
            let val chSc = updateNsScope (sc, #namespaces ch)
            in
              if isXsElem (ch, "restriction") then
                let
                  val chKids = List.filter (fn k => not (isXsElem (k, "annotation"))) (childElems ch)
                  val baseQ =
                    case attrOpt (ch, "base") of
                      SOME b => resolveSchemaQName (chSc, #chameleonTns dctx, b)
                    | NONE =>
                        (case List.find (fn k => isXsElem (k, "simpleType")) chKids of
                           SOME inlineSt =>
                             let
                               val aq = freshAnon (#reg dctx)
                               val rst = parseSimpleType (dctx, inlineSt, aq, chSc)
                               val () = (#simpleTypes (#reg dctx)) := M.qInsert (!(#simpleTypes (#reg dctx)), aq, rst)
                             in aq end
                         | NONE =>
                             M.schemaFail ("src-restriction-base-or-simpleType",
                               "<xs:restriction> requires @base or inline <xs:simpleType>", NONE))
                  val facetEls = List.filter (fn k => not (isXsElem (k, "simpleType"))) chKids
                  val facets = parseFacets (dctx, facetEls, chSc)
                in
                  RawSimpleRestrict {base = baseQ, facets = facets}
                end
              else if isXsElem (ch, "list") then
                let
                  val chKids = List.filter (fn k => not (isXsElem (k, "annotation"))) (childElems ch)
                  val itemQ =
                    case attrOpt (ch, "itemType") of
                      SOME it => resolveSchemaQName (chSc, #chameleonTns dctx, it)
                    | NONE =>
                        (case List.find (fn k => isXsElem (k, "simpleType")) chKids of
                           SOME inlineSt =>
                             let
                               val aq = freshAnon (#reg dctx)
                               val rst = parseSimpleType (dctx, inlineSt, aq, chSc)
                               val () = (#simpleTypes (#reg dctx)) := M.qInsert (!(#simpleTypes (#reg dctx)), aq, rst)
                             in aq end
                         | NONE =>
                             M.schemaFail ("src-list-itemType-or-simpleType",
                               "<xs:list> requires @itemType or inline <xs:simpleType>", NONE))
                in
                  RawSimpleList itemQ
                end
              else if isXsElem (ch, "union") then
                let
                  val attrMembers =
                    case attrOpt (ch, "memberTypes") of
                      NONE => []
                    | SOME mt =>
                        List.map (fn tok => resolveSchemaQName (chSc, #chameleonTns dctx, tok))
                          (M.splitTokens (M.wsCollapse mt))
                  val inlineMembers =
                    List.mapPartial (fn k =>
                      if isXsElem (k, "simpleType") then
                        let
                          val aq = freshAnon (#reg dctx)
                          val rst = parseSimpleType (dctx, k, aq, chSc)
                          val () = (#simpleTypes (#reg dctx)) := M.qInsert (!(#simpleTypes (#reg dctx)), aq, rst)
                        in SOME aq end
                      else NONE) (childElems ch)
                  val allMembers = attrMembers @ inlineMembers
                  val () =
                    if null allMembers then
                      M.schemaFail ("src-union-memberTypes-or-simpleTypes",
                        "<xs:union> must specify at least one member type", NONE)
                    else ()
                in
                  RawSimpleUnion allMembers
                end
              else
                M.schemaFail ("s4s-elt-must-match",
                  "<xs:simpleType> must contain restriction, list, or union", NONE)
            end
        | _ =>
            M.schemaFail ("s4s-elt-must-match",
              "<xs:simpleType> must contain exactly one derivation element", NONE)
    in
      {name = qname, final = finalSet, body = body}
    end

  fun parseIdentityConstraint (dctx : doc_ctx, el : Xml.element, parentScope : (string * string) list)
      : raw_ic_ref =
    let
      val sc = updateNsScope (parentScope, #namespaces el)
      val loc = #localName (#name el)
    in
      case attrOpt (el, "ref") of
        SOME refRaw =>
          if #xsd1_0 (#cfg dctx) then
            M.schemaFail ("s4s-att-not-allowed",
              "@ref on identity constraint is an XSD 1.1 feature", NONE)
          else RawICRef (resolveSchemaQName (sc, #chameleonTns dctx, refRaw))
      | NONE =>
          let
            val nm =
              case attrOpt (el, "name") of
                SOME s => M.wsCollapse s
              | NONE => M.schemaFail ("s4s-att-must-appear",
                          "<xs:" ^ loc ^ "> requires @name or @ref", NONE)
            val icQName = {uri = #tns dctx, localName = nm, prefix = NONE}
            val kind =
              case loc of
                "unique" => M.ICUnique
              | "key" => M.ICKey
              | "keyref" =>
                  (case attrOpt (el, "refer") of
                     SOME r => M.ICKeyRef (resolveSchemaQName (sc, #chameleonTns dctx, r))
                   | NONE => M.schemaFail ("s4s-att-must-appear", "<xs:keyref> requires @refer", NONE))
              | _ => M.ICUnique
            val kids = childElems el
            val selEl =
              case List.find (fn k => isXsElem (k, "selector")) kids of
                SOME s => s
              | NONE => M.schemaFail ("s4s-elt-must-match",
                          "<xs:" ^ loc ^ "> requires <xs:selector>", NONE)
            val selSc = updateNsScope (sc, #namespaces selEl)
            val selXpath =
              case attrOpt (selEl, "xpath") of
                SOME x => x
              | NONE => M.schemaFail ("s4s-att-must-appear", "<xs:selector> requires @xpath", NONE)
            val selXdn = resolveXpathDefNs (attrOpt (selEl, "xpathDefaultNamespace"),
                           #xpathDefaultNs dctx, #tns dctx, selSc)
            val selSpec = compileXPathSpec (selXpath, selXdn, selSc, #baseUri dctx)
            val fieldEls = List.filter (fn k => isXsElem (k, "field")) kids
            val () =
              if null fieldEls then
                M.schemaFail ("s4s-elt-must-match",
                  "<xs:" ^ loc ^ "> requires at least one <xs:field>", NONE)
              else ()
            val fieldSpecs =
              List.map (fn fEl =>
                let
                  val fSc = updateNsScope (sc, #namespaces fEl)
                  val fXpath =
                    case attrOpt (fEl, "xpath") of
                      SOME x => x
                    | NONE => M.schemaFail ("s4s-att-must-appear", "<xs:field> requires @xpath", NONE)
                  val fXdn = resolveXpathDefNs (attrOpt (fEl, "xpathDefaultNamespace"),
                               #xpathDefaultNs dctx, #tns dctx, fSc)
                in
                  compileXPathSpec (fXpath, fXdn, fSc, #baseUri dctx)
                end) fieldEls
            val ic : M.identity_constraint = {
              name = icQName,
              kind = kind,
              selector = selSpec,
              fields = fieldSpecs
            }
            val () = (#ics (#reg dctx)) := M.qInsert (!(#ics (#reg dctx)), icQName, ic)
          in
            RawICDef ic
          end
    end

  fun parseAttrUse (dctx : doc_ctx, el : Xml.element, parentScope : (string * string) list)
      : raw_attr_item =
    let
      val sc = updateNsScope (parentScope, #namespaces el)
      val useKind =
        case attrOpt (el, "use") of
          NONE => M.UseOptional
        | SOME s =>
            (case M.wsCollapse s of
               "optional" => M.UseOptional
             | "required" => M.UseRequired
             | "prohibited" => M.UseProhibited
             | u => M.schemaFail ("s4s-att-invalid-value", "Invalid attribute @use '" ^ u ^ "'", NONE))
      val vc = parseValueConstraint el
      val () =
        case (vc, useKind) of
          (M.VCDefault _, M.UseOptional) => ()
        | (M.VCDefault _, _) =>
            M.schemaFail ("src-attribute.2",
              "Attribute with @default must have use=\"optional\"", NONE)
        | _ => ()
      val inhOpt =
        case attrOpt (el, "inheritable") of
          NONE => NONE
        | SOME s =>
            if #xsd1_0 (#cfg dctx) then
              M.schemaFail ("s4s-att-not-allowed", "@inheritable is an XSD 1.1 attribute", NONE)
            else SOME (parseBoolAttr (s, "inheritable"))
    in
      case attrOpt (el, "ref") of
        SOME refRaw =>
          RawAttrRef {
            refQName = resolveSchemaQName (sc, #chameleonTns dctx, refRaw),
            use = useKind,
            valueConstraint = vc,
            inheritable = inhOpt
          }
      | NONE =>
          let
            val nm =
              case attrOpt (el, "name") of
                SOME s => M.wsCollapse s
              | NONE => M.schemaFail ("s4s-att-must-appear", "<xs:attribute> requires @name or @ref", NONE)
            val qn = localAttrQName (dctx, el, nm)
            val typeQ =
              case attrOpt (el, "type") of
                SOME t => resolveSchemaQName (sc, #chameleonTns dctx, t)
              | NONE =>
                  (case List.find (fn k => isXsElem (k, "simpleType")) (childElems el) of
                     SOME stEl =>
                       let
                         val aq = freshAnon (#reg dctx)
                         val rst = parseSimpleType (dctx, stEl, aq, sc)
                         val () = (#simpleTypes (#reg dctx)) := M.qInsert (!(#simpleTypes (#reg dctx)), aq, rst)
                       in aq end
                   | NONE => M.anySimpleTypeQName)
          in
            RawAttrLocal {
              name = qn,
              typeName = typeQ,
              use = useKind,
              valueConstraint = vc,
              inheritable = Option.getOpt (inhOpt, false)
            }
          end
    end

  fun parseAttrDecls (dctx : doc_ctx, kids : Xml.element list, parentScope : (string * string) list)
      : raw_attr_item list * M.wildcard option =
    let
      val itemsRev = ref ([] : raw_attr_item list)
      val anyAttrRef = ref (NONE : M.wildcard option)
      fun step el =
        if isXsElem (el, "attribute") then
          itemsRev := parseAttrUse (dctx, el, parentScope) :: !itemsRev
        else if isXsElem (el, "attributeGroup") then
          let
            val sc = updateNsScope (parentScope, #namespaces el)
            val refRaw =
              case attrOpt (el, "ref") of
                SOME r => r
              | NONE => M.schemaFail ("s4s-att-must-appear", "<xs:attributeGroup> reference requires @ref", NONE)
          in
            itemsRev := RawAttrGroupRef (resolveSchemaQName (sc, #chameleonTns dctx, refRaw)) :: !itemsRev
          end
        else if isXsElem (el, "anyAttribute") then
          let
            val sc = updateNsScope (parentScope, #namespaces el)
            val wc = parseWildcard (#xsd1_0 (#cfg dctx), el, #tns dctx, #chameleonTns dctx, sc, true)
          in
            anyAttrRef :=
              (case !anyAttrRef of
                 NONE => SOME wc
               | SOME prev => SOME (M.intersectWildcards (prev, wc)))
          end
        else ()
      val () = List.app step kids
    in
      (List.rev (!itemsRev), !anyAttrRef)
    end

  fun parseAlternatives (dctx : doc_ctx, kids : Xml.element list, parentScope : (string * string) list,
                         parseComplexFn : doc_ctx * Xml.element * XmlName.qname * (string * string) list -> raw_complex)
      : M.type_alternative list =
    let
      val altEls = List.filter (fn k => isXsElem (k, "alternative")) kids
      val () =
        if #xsd1_0 (#cfg dctx) andalso not (null altEls) then
          M.schemaFail ("s4s-elt-not-allowed",
            "<xs:alternative> is an XSD 1.1 feature not allowed in XSD 1.0 mode", NONE)
        else ()
      fun parseOne (el : Xml.element) : M.type_alternative =
        let
          val sc = updateNsScope (parentScope, #namespaces el)
          val testOpt =
            case attrOpt (el, "test") of
              NONE => NONE
            | SOME t =>
                let
                  val xdn = resolveXpathDefNs (attrOpt (el, "xpathDefaultNamespace"),
                              #xpathDefaultNs dctx, #tns dctx, sc)
                in
                  SOME (compileXPathSpec (t, xdn, sc, #baseUri dctx))
                end
          val typeQ =
            case attrOpt (el, "type") of
              SOME t => resolveSchemaQName (sc, #chameleonTns dctx, t)
            | NONE =>
                (case List.find (fn k => isXsElem (k, "simpleType") orelse isXsElem (k, "complexType"))
                        (childElems el) of
                   SOME stEl =>
                     if isXsElem (stEl, "simpleType") then
                       let
                         val aq = freshAnon (#reg dctx)
                         val rst = parseSimpleType (dctx, stEl, aq, sc)
                         val () = (#simpleTypes (#reg dctx)) := M.qInsert (!(#simpleTypes (#reg dctx)), aq, rst)
                       in aq end
                     else
                       let
                         val aq = freshAnon (#reg dctx)
                         val rct = parseComplexFn (dctx, stEl, aq, sc)
                         val () = (#complexTypes (#reg dctx)) := M.qInsert (!(#complexTypes (#reg dctx)), aq, rct)
                       in aq end
                 | NONE => M.anyTypeQName)
        in
          {test = testOpt, typeName = typeQ}
        end
    in
      List.map parseOne altEls
    end

  fun parseParticle (dctx : doc_ctx, el : Xml.element, parentScope : (string * string) list)
      : raw_particle =
    let
      val sc = updateNsScope (parentScope, #namespaces el)
      val {min, max} = parseOccurs el
      val loc = #localName (#name el)
    in
      if isXsElem (el, "element") then
        (case attrOpt (el, "ref") of
           SOME r =>
             RParticle {term = RPElemRef (resolveSchemaQName (sc, #chameleonTns dctx, r)), min = min, max = max}
         | NONE =>
             let
               val nm =
                 case attrOpt (el, "name") of
                   SOME s => M.wsCollapse s
                 | NONE => M.schemaFail ("s4s-att-must-appear", "<xs:element> requires @name or @ref", NONE)
               val qn = localElemQName (dctx, el, nm)
               val kids = childElems el
               val typeOpt =
                 case attrOpt (el, "type") of
                   SOME t => SOME (resolveSchemaQName (sc, #chameleonTns dctx, t))
                 | NONE =>
                     (case List.find (fn k => isXsElem (k, "simpleType") orelse isXsElem (k, "complexType")) kids of
                        SOME tEl =>
                          if isXsElem (tEl, "simpleType") then
                            let
                              val aq = freshAnon (#reg dctx)
                              val rst = parseSimpleType (dctx, tEl, aq, sc)
                              val () = (#simpleTypes (#reg dctx)) := M.qInsert (!(#simpleTypes (#reg dctx)), aq, rst)
                            in SOME aq end
                          else
                            let
                              val aq = freshAnon (#reg dctx)
                              val rct = parseComplexType (dctx, tEl, aq, sc)
                              val () = (#complexTypes (#reg dctx)) := M.qInsert (!(#complexTypes (#reg dctx)), aq, rct)
                            in SOME aq end
                      | NONE => NONE)
               val nillable =
                 case attrOpt (el, "nillable") of
                   NONE => false
                 | SOME s => parseBoolAttr (s, "nillable")
               val block = parseDerivSet (attrOpt (el, "block"), #blockDefault dctx, false)
               val vc = parseValueConstraint el
               val alts = parseAlternatives (dctx, kids, sc, parseComplexType)
               val ics =
                 List.mapPartial (fn k =>
                   if isXsElem (k, "unique") orelse isXsElem (k, "key") orelse isXsElem (k, "keyref") then
                     SOME (parseIdentityConstraint (dctx, k, sc))
                   else NONE) kids
             in
               RParticle {
                 term = RPElemLocal {
                   name = qn,
                   typeName = typeOpt,
                   valueConstraint = vc,
                   nillable = nillable,
                   block = block,
                   alternatives = alts,
                   ics = ics
                 },
                 min = min,
                 max = max
               }
             end)
      else if isXsElem (el, "any") then
        let val wc = parseWildcard (#xsd1_0 (#cfg dctx), el, #tns dctx, #chameleonTns dctx, sc, false)
        in RParticle {term = RPWildcard wc, min = min, max = max} end
      else if isXsElem (el, "group") then
        let
          val r =
            case attrOpt (el, "ref") of
              SOME s => resolveSchemaQName (sc, #chameleonTns dctx, s)
            | NONE => M.schemaFail ("s4s-att-must-appear", "<xs:group> reference requires @ref", NONE)
        in
          RParticle {term = RPGroupRef r, min = min, max = max}
        end
      else if isXsElem (el, "sequence") orelse isXsElem (el, "choice") orelse isXsElem (el, "all") then
        let
          val subParticles =
            List.mapPartial (fn k =>
              if isXsElem (k, "annotation") then NONE
              else SOME (parseParticle (dctx, k, sc))) (childElems el)
          val term =
            if loc = "sequence" then RPSequence subParticles
            else if loc = "choice" then RPChoice subParticles
            else RPAll subParticles
        in
          RParticle {term = term, min = min, max = max}
        end
      else
        M.schemaFail ("s4s-elt-must-match",
          "Unexpected element <" ^ #localName (#name el) ^ "> inside content model", NONE)
    end

  and parseComplexType (dctx : doc_ctx, el : Xml.element, qname : XmlName.qname,
                        parentScope : (string * string) list) : raw_complex =
    let
      val sc = updateNsScope (parentScope, #namespaces el)
      val abstract =
        case attrOpt (el, "abstract") of
          NONE => false
        | SOME s => parseBoolAttr (s, "abstract")
      val mixed =
        case attrOpt (el, "mixed") of
          NONE => false
        | SOME s => parseBoolAttr (s, "mixed")
      val block = parseDerivSet (attrOpt (el, "block"), #blockDefault dctx, false)
      val final = parseDerivSet (attrOpt (el, "final"), #finalDefault dctx, false)
      val defAttrsApply =
        case attrOpt (el, "defaultAttributesApply") of
          NONE => true
        | SOME s =>
            if #xsd1_0 (#cfg dctx) then
              M.schemaFail ("s4s-att-not-allowed", "@defaultAttributesApply is an XSD 1.1 attribute", NONE)
            else parseBoolAttr (s, "defaultAttributesApply")
      val defAttrsGroup = if defAttrsApply then #defaultAttrsGroup dctx else NONE
      val kids = List.filter (fn k => not (isXsElem (k, "annotation"))) (childElems el)
      fun isModelGroup k =
        isXsElem (k, "sequence") orelse isXsElem (k, "choice") orelse
        isXsElem (k, "all") orelse isXsElem (k, "group")

      val body =
        case List.find (fn k => isXsElem (k, "simpleContent")) kids of
          SOME scEl =>
            let
              val scSc = updateNsScope (sc, #namespaces scEl)
              val scKids = List.filter (fn k => not (isXsElem (k, "annotation"))) (childElems scEl)
            in
              case scKids of
                [derEl] =>
                  let
                    val derSc = updateNsScope (scSc, #namespaces derEl)
                    val method =
                      if isXsElem (derEl, "extension") then M.DerivExtension
                      else if isXsElem (derEl, "restriction") then M.DerivRestriction
                      else M.schemaFail ("s4s-elt-must-match",
                             "<xs:simpleContent> must contain extension or restriction", NONE)
                    val baseQ =
                      case attrOpt (derEl, "base") of
                        SOME b => resolveSchemaQName (derSc, #chameleonTns dctx, b)
                      | NONE => M.schemaFail ("s4s-att-must-appear",
                                  "<xs:simpleContent> derivation requires @base", NONE)
                    val dKids = List.filter (fn k => not (isXsElem (k, "annotation"))) (childElems derEl)
                    val inlineSimpleOpt =
                      case List.find (fn k => isXsElem (k, "simpleType")) dKids of
                        SOME stEl =>
                          let
                            val aq = freshAnon (#reg dctx)
                            val rst = parseSimpleType (dctx, stEl, aq, derSc)
                            val () = (#simpleTypes (#reg dctx)) := M.qInsert (!(#simpleTypes (#reg dctx)), aq, rst)
                          in SOME aq end
                      | NONE => NONE
                    val facets =
                      if method = M.DerivRestriction then parseFacets (dctx, dKids, derSc)
                      else M.emptyFacets
                    val (attrItems, anyAttr) = parseAttrDecls (dctx, dKids, derSc)
                    val asserts =
                      List.mapPartial (fn k =>
                        if isXsElem (k, "assert") then SOME (parseAssertElem (dctx, k, derSc))
                        else NONE) dKids
                  in
                    RawSimpleContent {
                      base = baseQ,
                      method = method,
                      facets = facets,
                      inlineSimple = inlineSimpleOpt,
                      attrItems = attrItems,
                      anyAttr = anyAttr,
                      assertions = asserts
                    }
                  end
              | _ => M.schemaFail ("s4s-elt-must-match",
                       "<xs:simpleContent> requires exactly one extension or restriction", NONE)
            end
        | NONE =>
            (case List.find (fn k => isXsElem (k, "complexContent")) kids of
               SOME ccEl =>
                 let
                   val ccSc = updateNsScope (sc, #namespaces ccEl)
                   val ccMixedOpt =
                     case attrOpt (ccEl, "mixed") of
                       NONE => NONE
                     | SOME s => SOME (parseBoolAttr (s, "mixed"))
                   val ccKids = List.filter (fn k => not (isXsElem (k, "annotation"))) (childElems ccEl)
                 in
                   case ccKids of
                     [derEl] =>
                       let
                         val derSc = updateNsScope (ccSc, #namespaces derEl)
                         val method =
                           if isXsElem (derEl, "extension") then M.DerivExtension
                           else if isXsElem (derEl, "restriction") then M.DerivRestriction
                           else M.schemaFail ("s4s-elt-must-match",
                                  "<xs:complexContent> must contain extension or restriction", NONE)
                         val baseQ =
                           case attrOpt (derEl, "base") of
                             SOME b => resolveSchemaQName (derSc, #chameleonTns dctx, b)
                           | NONE => M.schemaFail ("s4s-att-must-appear",
                                       "<xs:complexContent> derivation requires @base", NONE)
                         val dKids = List.filter (fn k => not (isXsElem (k, "annotation"))) (childElems derEl)
                         val ocOpt =
                           case List.find (fn k => isXsElem (k, "openContent")) dKids of
                             SOME ocEl => SOME (parseOpenContent (dctx, ocEl, derSc))
                           | NONE => NONE
                         val partOpt =
                           case List.find isModelGroup dKids of
                             SOME mgEl => SOME (parseParticle (dctx, mgEl, derSc))
                           | NONE => NONE
                         val (attrItems, anyAttr) = parseAttrDecls (dctx, dKids, derSc)
                         val asserts =
                           List.mapPartial (fn k =>
                             if isXsElem (k, "assert") then SOME (parseAssertElem (dctx, k, derSc))
                             else NONE) dKids
                       in
                         RawComplexContent {
                           base = baseQ,
                           method = method,
                           mixedOpt = ccMixedOpt,
                           particle = partOpt,
                           openContent = ocOpt,
                           attrItems = attrItems,
                           anyAttr = anyAttr,
                           assertions = asserts
                         }
                       end
                   | _ => M.schemaFail ("s4s-elt-must-match",
                            "<xs:complexContent> requires exactly one extension or restriction", NONE)
                 end
             | NONE =>
                 let
                   val ocOpt =
                     case List.find (fn k => isXsElem (k, "openContent")) kids of
                       SOME ocEl => SOME (parseOpenContent (dctx, ocEl, sc))
                     | NONE => NONE
                   val partOpt =
                     case List.find isModelGroup kids of
                       SOME mgEl => SOME (parseParticle (dctx, mgEl, sc))
                     | NONE => NONE
                   val (attrItems, anyAttr) = parseAttrDecls (dctx, kids, sc)
                   val asserts =
                     List.mapPartial (fn k =>
                       if isXsElem (k, "assert") then SOME (parseAssertElem (dctx, k, sc))
                       else NONE) kids
                 in
                   RawComplexDirect {
                     mixed = mixed,
                     particle = partOpt,
                     openContent = ocOpt,
                     attrItems = attrItems,
                     anyAttr = anyAttr,
                     assertions = asserts
                   }
                 end)
    in
      {
        name = qname,
        abstract = abstract,
        mixed = mixed,
        block = block,
        final = final,
        defaultAttrsGroup = defAttrsGroup,
        defaultOpenContent = #defaultOpenContent dctx,
        body = body
      }
    end

  (* ---- Phase 1: Schema document loader & composer ---- *)

  fun resolveLocation (baseUri : Uri.t option, loc : string) : Uri.t option =
    (let val r = Uri.parse (Uri.Rfc3987, M.wsCollapse loc)
     in
       case baseUri of
         NONE => SOME r
       | SOME b =>
           if Uri.hasScheme b then SOME (Uri.resolve {base = b, reference = r})
           else SOME r
     end)
    handle Uri.InvalidUri _ => NONE

  fun parseDocUri (sOpt : string option) : Uri.t option =
    case sOpt of
      NONE => NONE
    | SOME s => (SOME (Uri.parse (Uri.Rfc3987, s)) handle Uri.InvalidUri _ => NONE)

  type override_entry = {
    kind : decl_kind,
    name : string,
    elem : Xml.element,
    scope : (string * string) list
  }

  fun findOverride (ovList : override_entry list, k : decl_kind, nm : string) : override_entry option =
    List.find (fn e => #kind e = k andalso #name e = nm) ovList

  fun loadSchemaDoc
      (cfg : M.config,
       reg : raw_registry,
       doc : Xml.document,
       forcedTns : string option,
       expectedImportNs : string option option,
       overrides : override_entry list,
       redefines : (decl_kind * string * string) list) : unit =
    let
      val rawRoot = #root doc
      val () =
        if not (isXsElem (rawRoot, "schema")) then
          M.schemaFail ("s4s-elt-schema-ns",
            "Root element of schema document must be xs:schema in " ^ M.xsNs, NONE)
        else ()
      val root = filterVcElem (#xsd1_0 cfg, rawRoot)
      val docBaseUri = parseDocUri (#baseUri doc)
      val rootScope = updateNsScope ([("xml", M.xmlNs)], #namespaces root)
      val ownTns =
        case attrOpt (root, "targetNamespace") of
          NONE => NONE
        | SOME s =>
            if size (M.wsCollapse s) = 0 then
              M.schemaFail ("s4s-att-invalid-value", "targetNamespace cannot be empty", NONE)
            else SOME s
      val () =
        case expectedImportNs of
          NONE => ()
        | SOME expNs =>
            if expNs <> ownTns then
              M.schemaFail ("src-import.3.1",
                "Imported schema targetNamespace does not match <xs:import @namespace>", NONE)
            else ()
      val (effTns, chameleonTns) =
        case (ownTns, forcedTns) of
          (NONE, SOME ft) => (SOME ft, SOME ft)
        | (SOME ot, SOME ft) =>
            if ot = ft then (SOME ot, NONE)
            else M.schemaFail ("src-include.2.1",
                   "Included/overridden schema targetNamespace '" ^ ot ^
                   "' does not match enclosing targetNamespace '" ^ ft ^ "'", NONE)
        | (SOME ot, NONE) => (SOME ot, NONE)
        | (NONE, NONE) => (NONE, NONE)

      val elemFormQ =
        case attrOpt (root, "elementFormDefault") of
          NONE => false
        | SOME s =>
            (case M.wsCollapse s of
               "qualified" => true
             | "unqualified" => false
             | v => M.schemaFail ("s4s-att-invalid-value", "Invalid elementFormDefault '" ^ v ^ "'", NONE))
      val attrFormQ =
        case attrOpt (root, "attributeFormDefault") of
          NONE => false
        | SOME s =>
            (case M.wsCollapse s of
               "qualified" => true
             | "unqualified" => false
             | v => M.schemaFail ("s4s-att-invalid-value", "Invalid attributeFormDefault '" ^ v ^ "'", NONE))
      val blockDef = parseDerivSet (attrOpt (root, "blockDefault"), M.emptyDerivSet, false)
      val finalDef = parseDerivSet (attrOpt (root, "finalDefault"), M.emptyDerivSet, true)
      val xpathDefNs =
        resolveXpathDefNs (attrOpt (root, "xpathDefaultNamespace"), NONE, effTns, rootScope)
      val defAttrsGroup =
        case attrOpt (root, "defaultAttributes") of
          NONE => NONE
        | SOME s =>
            if #xsd1_0 cfg then
              M.schemaFail ("s4s-att-not-allowed", "@defaultAttributes is an XSD 1.1 attribute", NONE)
            else SOME (resolveSchemaQName (rootScope, chameleonTns, s))

      val topKids = childElems root

      val dctx0 : doc_ctx = {
        cfg = cfg,
        reg = reg,
        tns = effTns,
        chameleonTns = chameleonTns,
        elemFormQualified = elemFormQ,
        attrFormQualified = attrFormQ,
        blockDefault = blockDef,
        finalDefault = finalDef,
        xpathDefaultNs = xpathDefNs,
        defaultAttrsGroup = defAttrsGroup,
        defaultOpenContent = NONE,
        baseUri = docBaseUri
      }

      val defaultOc : raw_default_oc option =
        case List.find (fn k => isXsElem (k, "defaultOpenContent")) topKids of
          NONE => NONE
        | SOME docEl =>
            let
              val () =
                if #xsd1_0 cfg then
                  M.schemaFail ("s4s-elt-not-allowed",
                    "<xs:defaultOpenContent> is an XSD 1.1 element not allowed in XSD 1.0 mode", NONE)
                else ()
              val mode = parseOpenContent (dctx0, docEl, rootScope)
              val applies =
                case attrOpt (docEl, "appliesToEmpty") of
                  NONE => false
                | SOME s => parseBoolAttr (s, "appliesToEmpty")
            in
              SOME {mode = mode, appliesToEmpty = applies}
            end

      val dctx : doc_ctx = {
        cfg = cfg,
        reg = reg,
        tns = effTns,
        chameleonTns = chameleonTns,
        elemFormQualified = elemFormQ,
        attrFormQualified = attrFormQ,
        blockDefault = blockDef,
        finalDefault = finalDef,
        xpathDefaultNs = xpathDefNs,
        defaultAttrsGroup = defAttrsGroup,
        defaultOpenContent = defaultOc,
        baseUri = docBaseUri
      }

      fun markAndCheckVisited (key : string) : bool =
        if List.exists (fn v => v = key) (!(#visitedUris reg)) then true
        else ((#visitedUris reg) := key :: !(#visitedUris reg); false)

      fun fetchExternal (loc : string) : (string * Xml.document) option =
        case (#resolver cfg, resolveLocation (docBaseUri, loc)) of
          (SOME resFn, SOME u) =>
            (case resFn u of
               SOME extDoc =>
                 let
                   val extDoc' =
                     case #baseUri extDoc of
                       SOME _ => extDoc
                     | NONE => {
                         version = #version extDoc,
                         encoding = #encoding extDoc,
                         standalone = #standalone extDoc,
                         baseUri = SOME (Uri.toString u),
                         prolog = #prolog extDoc,
                         doctype = #doctype extDoc,
                         root = #root extDoc,
                         epilog = #epilog extDoc
                       }
                 in
                   SOME (Uri.toString u, extDoc')
                 end
             | NONE => NONE)
        | _ => NONE

      fun processTopDecl (el : Xml.element, sc : (string * string) list) : unit =
        let
          (* Check override replacement first, then redefine shadowing. *)
          val (effEl, effSc) =
            case declKindOf el of
              NONE => (el, sc)
            | SOME (dk, nm) =>
                (case findOverride (overrides, dk, nm) of
                   SOME ov => (#elem ov, #scope ov)
                 | NONE =>
                     (case List.find (fn (rk, rnm, _) => rk = dk andalso rnm = nm) redefines of
                        SOME (_, _, shadowName) => (renameDeclElem (el, shadowName), sc)
                      | NONE => (el, sc)))
        in
          if isXsElem (effEl, "simpleType") then
            let
              val nm =
                case attrOpt (effEl, "name") of
                  SOME s => M.wsCollapse s
                | NONE => M.schemaFail ("s4s-att-must-appear", "Top-level <xs:simpleType> requires @name", NONE)
              val qn = {uri = effTns, localName = nm, prefix = NONE}
              val rst = parseSimpleType (dctx, effEl, qn, effSc)
            in
              (#simpleTypes reg) := M.qInsert (!(#simpleTypes reg), qn, rst)
            end
          else if isXsElem (effEl, "complexType") then
            let
              val nm =
                case attrOpt (effEl, "name") of
                  SOME s => M.wsCollapse s
                | NONE => M.schemaFail ("s4s-att-must-appear", "Top-level <xs:complexType> requires @name", NONE)
              val qn = {uri = effTns, localName = nm, prefix = NONE}
              val rct = parseComplexType (dctx, effEl, qn, effSc)
            in
              (#complexTypes reg) := M.qInsert (!(#complexTypes reg), qn, rct)
            end
          else if isXsElem (effEl, "element") then
            let
              val eSc = updateNsScope (effSc, #namespaces effEl)
              val nm =
                case attrOpt (effEl, "name") of
                  SOME s => M.wsCollapse s
                | NONE => M.schemaFail ("s4s-att-must-appear", "Top-level <xs:element> requires @name", NONE)
              val qn = {uri = effTns, localName = nm, prefix = NONE}
              val kids = childElems effEl
              val typeOpt =
                case attrOpt (effEl, "type") of
                  SOME t => SOME (resolveSchemaQName (eSc, chameleonTns, t))
                | NONE =>
                    (case List.find (fn k => isXsElem (k, "simpleType") orelse isXsElem (k, "complexType")) kids of
                       SOME tEl =>
                         if isXsElem (tEl, "simpleType") then
                           let
                             val aq = freshAnon reg
                             val rst = parseSimpleType (dctx, tEl, aq, eSc)
                             val () = (#simpleTypes reg) := M.qInsert (!(#simpleTypes reg), aq, rst)
                           in SOME aq end
                         else
                           let
                             val aq = freshAnon reg
                             val rct = parseComplexType (dctx, tEl, aq, eSc)
                             val () = (#complexTypes reg) := M.qInsert (!(#complexTypes reg), aq, rct)
                           in SOME aq end
                     | NONE => NONE)
              val substHeads =
                case attrOpt (effEl, "substitutionGroup") of
                  NONE => []
                | SOME sg =>
                    let val toks = M.splitTokens (M.wsCollapse sg)
                    in
                      if #xsd1_0 cfg andalso List.length toks > 1 then
                        M.schemaFail ("s4s-att-invalid-value",
                          "Multiple substitutionGroup heads are an XSD 1.1 feature", NONE)
                      else List.map (fn t => resolveSchemaQName (eSc, chameleonTns, t)) toks
                    end
              val nillable =
                case attrOpt (effEl, "nillable") of NONE => false | SOME s => parseBoolAttr (s, "nillable")
              val abstract =
                case attrOpt (effEl, "abstract") of NONE => false | SOME s => parseBoolAttr (s, "abstract")
              val block = parseDerivSet (attrOpt (effEl, "block"), blockDef, false)
              val final = parseDerivSet (attrOpt (effEl, "final"), finalDef, false)
              val vc = parseValueConstraint effEl
              val alts = parseAlternatives (dctx, kids, eSc, parseComplexType)
              val ics =
                List.mapPartial (fn k =>
                  if isXsElem (k, "unique") orelse isXsElem (k, "key") orelse isXsElem (k, "keyref") then
                    SOME (parseIdentityConstraint (dctx, k, eSc))
                  else NONE) kids
              val rge : raw_global_elem = {
                name = qn,
                typeName = typeOpt,
                valueConstraint = vc,
                nillable = nillable,
                abstract = abstract,
                substHeads = substHeads,
                block = block,
                final = final,
                alternatives = alts,
                ics = ics
              }
            in
              (#elements reg) := M.qInsert (!(#elements reg), qn, rge)
            end
          else if isXsElem (effEl, "attribute") then
            let
              val aSc = updateNsScope (effSc, #namespaces effEl)
              val nm =
                case attrOpt (effEl, "name") of
                  SOME s => M.wsCollapse s
                | NONE => M.schemaFail ("s4s-att-must-appear", "Top-level <xs:attribute> requires @name", NONE)
              val qn = {uri = effTns, localName = nm, prefix = NONE}
              val typeQ =
                case attrOpt (effEl, "type") of
                  SOME t => resolveSchemaQName (aSc, chameleonTns, t)
                | NONE =>
                    (case List.find (fn k => isXsElem (k, "simpleType")) (childElems effEl) of
                       SOME stEl =>
                         let
                           val aq = freshAnon reg
                           val rst = parseSimpleType (dctx, stEl, aq, aSc)
                           val () = (#simpleTypes reg) := M.qInsert (!(#simpleTypes reg), aq, rst)
                         in aq end
                     | NONE => M.anySimpleTypeQName)
              val inh =
                case attrOpt (effEl, "inheritable") of
                  NONE => false
                | SOME s =>
                    if #xsd1_0 cfg then
                      M.schemaFail ("s4s-att-not-allowed", "@inheritable is an XSD 1.1 attribute", NONE)
                    else parseBoolAttr (s, "inheritable")
              val decl : M.attr_decl = {
                name = qn,
                typeName = typeQ,
                valueConstraint = parseValueConstraint effEl,
                inheritable = inh
              }
            in
              (#attributes reg) := M.qInsert (!(#attributes reg), qn, decl)
            end
          else if isXsElem (effEl, "attributeGroup") then
            let
              val agSc = updateNsScope (effSc, #namespaces effEl)
              val nm =
                case attrOpt (effEl, "name") of
                  SOME s => M.wsCollapse s
                | NONE => M.schemaFail ("s4s-att-must-appear", "Top-level <xs:attributeGroup> requires @name", NONE)
              val qn = {uri = effTns, localName = nm, prefix = NONE}
              val (items, anyAttr) = parseAttrDecls (dctx, childElems effEl, agSc)
            in
              (#attrGroups reg) := M.qInsert (!(#attrGroups reg), qn,
                {name = qn, attrItems = items, anyAttr = anyAttr})
            end
          else if isXsElem (effEl, "group") then
            let
              val gSc = updateNsScope (effSc, #namespaces effEl)
              val nm =
                case attrOpt (effEl, "name") of
                  SOME s => M.wsCollapse s
                | NONE => M.schemaFail ("s4s-att-must-appear", "Top-level <xs:group> requires @name", NONE)
              val qn = {uri = effTns, localName = nm, prefix = NONE}
              val kids = List.filter (fn k => not (isXsElem (k, "annotation"))) (childElems effEl)
              val part =
                case kids of
                  [mgEl] => parseParticle (dctx, mgEl, gSc)
                | _ => M.schemaFail ("s4s-elt-must-match",
                         "Top-level <xs:group> requires exactly one model group child", NONE)
            in
              (#groups reg) := M.qInsert (!(#groups reg), qn, {name = qn, particle = part})
            end
          else if isXsElem (effEl, "notation") then
            let
              val nm =
                case attrOpt (effEl, "name") of
                  SOME s => M.wsCollapse s
                | NONE => M.schemaFail ("s4s-att-must-appear", "<xs:notation> requires @name", NONE)
              val qn = {uri = effTns, localName = nm, prefix = NONE}
            in
              (#notations reg) := M.qInsert (!(#notations reg), qn, qn)
            end
          else ()
        end

      fun processTopChild (el : Xml.element) : unit =
        if isXsElem (el, "annotation") orelse isXsElem (el, "defaultOpenContent") then ()
        else if isXsElem (el, "include") then
          let
            val loc =
              case attrOpt (el, "schemaLocation") of
                SOME s => s
              | NONE => M.schemaFail ("s4s-att-must-appear", "<xs:include> requires @schemaLocation", NONE)
          in
            case fetchExternal loc of
              NONE =>
                M.schemaFail ("src-include.0",
                  "Cannot resolve <xs:include schemaLocation=\"" ^ loc ^ "\">", NONE)
            | SOME (uriKey, extDoc) =>
                let
                  val ovSig = String.concatWith "," (List.map #name overrides)
                  val visitKey = "inc|" ^ uriKey ^ "|" ^ Option.getOpt (effTns, "") ^ "|" ^ ovSig
                in
                  if markAndCheckVisited visitKey then ()
                  else loadSchemaDoc (cfg, reg, extDoc, effTns, NONE, overrides, [])
                end
          end
        else if isXsElem (el, "import") then
          let
            val impNs = Option.map M.wsCollapse (attrOpt (el, "namespace"))
            val impNsNorm =
              case impNs of
                NONE => NONE
              | SOME "" => M.schemaFail ("s4s-att-invalid-value", "<xs:import @namespace> cannot be empty", NONE)
              | SOME u => SOME u
            val () =
              if impNsNorm = effTns then
                M.schemaFail ("src-import.1.1",
                  "<xs:import @namespace> must differ from importing schema's targetNamespace", NONE)
              else ()
          in
            case attrOpt (el, "schemaLocation") of
              NONE => ()
            | SOME loc =>
                (case fetchExternal loc of
                   NONE => ()
                 | SOME (uriKey, extDoc) =>
                     let val visitKey = "imp|" ^ uriKey ^ "|" ^ Option.getOpt (impNsNorm, "")
                     in
                       if markAndCheckVisited visitKey then ()
                       else loadSchemaDoc (cfg, reg, extDoc, NONE, SOME impNsNorm, [], [])
                     end)
          end
        else if isXsElem (el, "override") then
          let
            val () =
              if #xsd1_0 cfg then
                M.schemaFail ("s4s-elt-not-allowed",
                  "<xs:override> is an XSD 1.1 feature not allowed in XSD 1.0 mode", NONE)
              else ()
            val ovSc = updateNsScope (rootScope, #namespaces el)
            val loc =
              case attrOpt (el, "schemaLocation") of
                SOME s => s
              | NONE => M.schemaFail ("s4s-att-must-appear", "<xs:override> requires @schemaLocation", NONE)
            val newOverrides =
              List.mapPartial (fn ch =>
                case declKindOf ch of
                  SOME (dk, nm) => SOME {kind = dk, name = nm, elem = ch, scope = ovSc}
                | NONE => NONE) (childElems el)
            val mergedOverrides = newOverrides @ overrides
          in
            case fetchExternal loc of
              NONE =>
                M.schemaFail ("src-override",
                  "Cannot resolve <xs:override schemaLocation=\"" ^ loc ^ "\">", NONE)
            | SOME (uriKey, extDoc) =>
                let
                  val ovSig = String.concatWith "," (List.map #name mergedOverrides)
                  val visitKey = "ovr|" ^ uriKey ^ "|" ^ Option.getOpt (effTns, "") ^ "|" ^ ovSig
                in
                  if markAndCheckVisited visitKey then ()
                  else loadSchemaDoc (cfg, reg, extDoc, effTns, NONE, mergedOverrides, [])
                end
          end
        else if isXsElem (el, "redefine") then
          let
            val rdSc = updateNsScope (rootScope, #namespaces el)
            val loc =
              case attrOpt (el, "schemaLocation") of
                SOME s => s
              | NONE => M.schemaFail ("s4s-att-must-appear", "<xs:redefine> requires @schemaLocation", NONE)
            val rdChildren = List.filter (fn k => not (isXsElem (k, "annotation"))) (childElems el)
            val shadowList =
              List.mapPartial (fn ch =>
                case declKindOf ch of
                  SOME (dk, nm) =>
                    let
                      val id = !(#nextAnon reg)
                      val () = (#nextAnon reg) := id + 1
                      val shadowNm = nm ^ "__rune_redef_" ^ Int.toString id
                    in
                      SOME (dk, nm, shadowNm, ch)
                    end
                | NONE => NONE) rdChildren
            val redefMap = List.map (fn (dk, nm, sh, _) => (dk, nm, sh)) shadowList
          in
            (case fetchExternal loc of
               NONE =>
                 M.schemaFail ("src-redefine",
                   "Cannot resolve <xs:redefine schemaLocation=\"" ^ loc ^ "\">", NONE)
             | SOME (uriKey, extDoc) =>
                 let val visitKey = "red|" ^ uriKey ^ "|" ^ Option.getOpt (effTns, "")
                 in
                   if markAndCheckVisited visitKey then ()
                   else loadSchemaDoc (cfg, reg, extDoc, effTns, NONE, overrides, redefMap)
                 end);
            List.app (fn (_, nm, sh, ch) =>
              let val rewritten = rewriteRedefineRefs (ch, rdSc, effTns, chameleonTns, nm, sh)
              in processTopDecl (rewritten, rdSc) end) shadowList
          end
        else
          processTopDecl (el, rootScope)

      val () = List.app processTopChild topKids
    in
      ()
    end

  (* ---- Phase 2 & 3: Resolution, facet inheritance, derivation, and Counting Automata ---- *)

  fun wsRank (m : M.ws_mode) : int =
    case m of
      M.WsPreserve => 0
    | M.WsReplace => 1
    | M.WsCollapse => 2

  fun mergeFacetOpt (name : string, baseOpt : ('a * bool) option, subOpt : ('a * bool) option,
                     eq : 'a * 'a -> bool) : ('a * bool) option =
    case (baseOpt, subOpt) of
      (b, NONE) => b
    | (NONE, SOME (v, fx)) => SOME (v, fx)
    | (SOME (bv, true), SOME (sv, _)) =>
        if eq (bv, sv) then SOME (bv, true)
        else M.schemaFail ("cos-applicable-facets",
               "Cannot modify fixed facet '" ^ name ^ "'", NONE)
    | (SOME (_, false), SOME (sv, fx)) => SOME (sv, fx)

  fun mergeFacets (base : M.facet_set, sub : M.facet_set) : M.facet_set =
    let
      val ws =
        case (#whiteSpace base, #whiteSpace sub) of
          (b, NONE) => b
        | (NONE, s) => s
        | (SOME (bm, bfix), SOME (sm, sfix)) =>
            if wsRank sm < wsRank bm then
              M.schemaFail ("whiteSpace-valid-restriction",
                "Cannot loosen whiteSpace facet in restriction", NONE)
            else if bfix andalso bm <> sm then
              M.schemaFail ("whiteSpace-valid-restriction",
                "Cannot modify fixed whiteSpace facet", NONE)
            else SOME (sm, bfix orelse sfix)
      val len = mergeFacetOpt ("length", #length base, #length sub, op=)
      val minLen = mergeFacetOpt ("minLength", #minLength base, #minLength sub, op=)
      val maxLen = mergeFacetOpt ("maxLength", #maxLength base, #maxLength sub, op=)
      val () =
        case (minLen, maxLen) of
          (SOME (mn, _), SOME (mx, _)) =>
            if mn > mx then
              M.schemaFail ("minLength-less-than-equal-to-maxLength",
                "minLength (" ^ Int.toString mn ^ ") exceeds maxLength (" ^ Int.toString mx ^ ")", NONE)
            else ()
        | _ => ()
      val totDig = mergeFacetOpt ("totalDigits", #totalDigits base, #totalDigits sub, op=)
      val fracDig = mergeFacetOpt ("fractionDigits", #fractionDigits base, #fractionDigits sub, op=)
      val () =
        case (totDig, fracDig) of
          (SOME (t, _), SOME (f, _)) =>
            if f > t then
              M.schemaFail ("fractionDigits-totalDigits",
                "fractionDigits (" ^ Int.toString f ^ ") exceeds totalDigits (" ^ Int.toString t ^ ")", NONE)
            else ()
        | _ => ()
      val minInc = mergeFacetOpt ("minInclusive", #minInclusive base, #minInclusive sub, op=)
      val maxInc = mergeFacetOpt ("maxInclusive", #maxInclusive base, #maxInclusive sub, op=)
      val minExc = mergeFacetOpt ("minExclusive", #minExclusive base, #minExclusive sub, op=)
      val maxExc = mergeFacetOpt ("maxExclusive", #maxExclusive base, #maxExclusive sub, op=)
      val tz = mergeFacetOpt ("explicitTimezone", #explicitTimezone base, #explicitTimezone sub, op=)
    in
      {
        length = len,
        minLength = minLen,
        maxLength = maxLen,
        whiteSpace = ws,
        maxInclusive = maxInc,
        maxExclusive = maxExc,
        minInclusive = minInc,
        minExclusive = minExc,
        totalDigits = totDig,
        fractionDigits = fracDig,
        explicitTimezone = tz,
        patternGroups = #patternGroups base @ #patternGroups sub,
        enumSteps = #enumSteps base @ #enumSteps sub,
        assertions = #assertions base @ #assertions sub
      }
    end

  fun resolveAll (cfg : M.config, reg : raw_registry) : M.schema =
    let
      val xsd1_0 = #xsd1_0 cfg
      val resolvedSimple = ref (M.qEmpty : M.simple_type_def M.qmap)
      val resolvingSimple = ref ([] : XmlName.qname list)

      fun resolveSimple (q : XmlName.qname) : M.simple_type_def =
        case M.qFind (!resolvedSimple, q) of
          SOME st => st
        | NONE =>
            (case M.builtinTypeDef (xsd1_0, q) of
               SOME (M.SimpleType bst) => bst
             | SOME (M.ComplexType _) =>
                 M.schemaFail ("src-resolve", "Expected simpleType, got complexType " ^ M.formatQName q, NONE)
             | NONE =>
                 if List.exists (fn v => M.qnameEq (v, q)) (!resolvingSimple) then
                   M.schemaFail ("st-props-correct",
                     "Circular simpleType derivation involving " ^ M.formatQName q, NONE)
                 else
                   case M.qFind (!(#simpleTypes reg), q) of
                     NONE =>
                       M.schemaFail ("src-resolve",
                         "Cannot resolve simpleType " ^ M.formatQName q, NONE)
                   | SOME raw =>
                       let
                         val () = resolvingSimple := q :: !resolvingSimple
                         val res : M.simple_type_def =
                           case #body raw of
                             RawSimpleRestrict {base, facets} =>
                               let
                                 val baseSt = resolveSimple base
                                 val () =
                                   if #restriction (#final baseSt) then
                                     M.schemaFail ("cos-st-restricts.1.1",
                                       "Base simpleType " ^ M.formatQName base ^ " is final for restriction", NONE)
                                   else ()
                               in
                                 {
                                   name = #name raw,
                                   base = SOME base,
                                   variety = #variety baseSt,
                                   facets = mergeFacets (#facets baseSt, facets),
                                   final = #final raw
                                 }
                               end
                           | RawSimpleList itemQ =>
                               let
                                 val itemSt = resolveSimple itemQ
                                 val () =
                                   if #list (#final itemSt) then
                                     M.schemaFail ("cos-st-derived-ok",
                                       "Item type " ^ M.formatQName itemQ ^ " is final for list", NONE)
                                   else ()
                                 val () =
                                   case #variety itemSt of
                                     M.ListVariety _ =>
                                       M.schemaFail ("cos-list-of-atomic",
                                         "List itemType " ^ M.formatQName itemQ ^ " cannot itself be a list", NONE)
                                   | _ => ()
                               in
                                 {
                                   name = #name raw,
                                   base = SOME M.anySimpleTypeQName,
                                   variety = M.ListVariety itemQ,
                                   facets = {
                                     length = NONE, minLength = NONE, maxLength = NONE,
                                     whiteSpace = SOME (M.WsCollapse, true),
                                     maxInclusive = NONE, maxExclusive = NONE,
                                     minInclusive = NONE, minExclusive = NONE,
                                     totalDigits = NONE, fractionDigits = NONE,
                                     explicitTimezone = NONE,
                                     patternGroups = [], enumSteps = [], assertions = []
                                   },
                                   final = #final raw
                                 }
                               end
                           | RawSimpleUnion memberQs =>
                               let
                                 val () =
                                   List.app (fn mq =>
                                     let val mst = resolveSimple mq
                                     in
                                       if #union (#final mst) then
                                         M.schemaFail ("cos-st-derived-ok",
                                           "Member type " ^ M.formatQName mq ^ " is final for union", NONE)
                                       else ()
                                     end) memberQs
                               in
                                 {
                                   name = #name raw,
                                   base = SOME M.anySimpleTypeQName,
                                   variety = M.UnionVariety memberQs,
                                   facets = M.emptyFacets,
                                   final = #final raw
                                 }
                               end
                         val () = resolvingSimple := List.tl (!resolvingSimple)
                         val () = resolvedSimple := M.qInsert (!resolvedSimple, q, res)
                       in
                         res
                       end)

      (* Resolve all declared simple types. *)
      val () =
        List.app (fn (q, _) => ignore (resolveSimple q)) (M.qToList (!(#simpleTypes reg)))

      (* Resolve identity constraint references. *)
      fun resolveIC (r : raw_ic_ref) : M.identity_constraint =
        case r of
          RawICDef ic => ic
        | RawICRef q =>
            (case M.qFind (!(#ics reg), q) of
               SOME ic => ic
             | NONE => M.schemaFail ("src-resolve",
                         "Cannot resolve identity constraint ref " ^ M.formatQName q, NONE))

      (* Verify every global attribute's simple type exists. *)
      val globalAttrs = !(#attributes reg)
      val () =
        List.app (fn (_, a) => ignore (resolveSimple (#typeName a))) (M.qToList globalAttrs)

      (* Resolve attributeGroups with cycle detection. *)
      val resolvedAG = ref (M.qEmpty : (M.attr_use list * M.wildcard option) M.qmap)
      val resolvingAG = ref ([] : XmlName.qname list)

      fun dedupUsesKeepLast (usesRev : M.attr_use list) : M.attr_use list =
        let
          fun step (u : M.attr_use, (seen, acc)) =
            let val q = #name (#decl u)
            in
              case M.qFind (seen, q) of
                SOME _ => (seen, acc)
              | NONE => (M.qInsert (seen, q, ()), u :: acc)
            end
          val (_, res) = List.foldl step (M.qEmpty, []) usesRev
        in
          res
        end

      fun resolveAttrItems (items : raw_attr_item list, initWild : M.wildcard option)
          : M.attr_use list * M.wildcard option =
        let
          fun step (it, (usesRev, wcOpt)) =
            case it of
              RawAttrLocal {name, typeName, use, valueConstraint, inheritable} =>
                let
                  val _ = resolveSimple typeName
                  val decl : M.attr_decl = {
                    name = name, typeName = typeName,
                    valueConstraint = valueConstraint, inheritable = inheritable
                  }
                  val u : M.attr_use = {
                    decl = decl, use = use,
                    valueConstraint = valueConstraint, inheritable = inheritable
                  }
                in
                  (u :: usesRev, wcOpt)
                end
            | RawAttrRef {refQName, use, valueConstraint, inheritable} =>
                let
                  val gDecl =
                    case M.qFind (globalAttrs, refQName) of
                      SOME a => a
                    | NONE =>
                        (* Allow implicit xml:lang / xml:space / xml:base / xml:id if referenced *)
                        if M.normUri (#uri refQName) = SOME M.xmlNs then
                          {name = refQName, typeName = M.xsQName "string",
                           valueConstraint = M.VCNone, inheritable = false}
                        else M.schemaFail ("src-resolve",
                               "Cannot resolve global attribute ref " ^ M.formatQName refQName, NONE)
                  val effVc =
                    case valueConstraint of
                      M.VCNone => #valueConstraint gDecl
                    | vc => vc
                  val effInh = Option.getOpt (inheritable, #inheritable gDecl)
                  val u : M.attr_use = {
                    decl = gDecl, use = use,
                    valueConstraint = effVc, inheritable = effInh
                  }
                in
                  (u :: usesRev, wcOpt)
                end
            | RawAttrGroupRef agQ =>
                let
                  val (gUses, gWc) = resolveAttrGroup agQ
                  val mergedUsesRev = List.revAppend (gUses, usesRev)
                  val mergedWc =
                    case (wcOpt, gWc) of
                      (NONE, x) => x
                    | (x, NONE) => x
                    | (SOME w1, SOME w2) => SOME (M.intersectWildcards (w1, w2))
                in
                  (mergedUsesRev, mergedWc)
                end
          val (allRev, finalWc) = List.foldl step ([], initWild) items
        in
          (dedupUsesKeepLast allRev, finalWc)
        end

      and resolveAttrGroup (q : XmlName.qname) : M.attr_use list * M.wildcard option =
        case M.qFind (!resolvedAG, q) of
          SOME r => r
        | NONE =>
            if List.exists (fn v => M.qnameEq (v, q)) (!resolvingAG) then
              M.schemaFail ("ag-props-correct",
                "Circular <xs:attributeGroup> reference involving " ^ M.formatQName q, NONE)
            else
              case M.qFind (!(#attrGroups reg), q) of
                NONE => M.schemaFail ("src-resolve",
                          "Cannot resolve attributeGroup " ^ M.formatQName q, NONE)
              | SOME rag =>
                  let
                    val () = resolvingAG := q :: !resolvingAG
                    val res = resolveAttrItems (#attrItems rag, #anyAttr rag)
                    val () = resolvingAG := List.tl (!resolvingAG)
                    val () = resolvedAG := M.qInsert (!resolvedAG, q, res)
                  in
                    res
                  end

      (* Resolve global element declarations (type inheritance from substitutionGroup head). *)
      val resolvedElems = ref (M.qEmpty : M.elem_decl M.qmap)
      val resolvingElems = ref ([] : XmlName.qname list)

      fun typeExists (q : XmlName.qname) : bool =
        M.isBuiltinTypeQName (xsd1_0, q) orelse
        M.qMember (!resolvedSimple, q) orelse
        M.qMember (!(#complexTypes reg), q)

      fun resolveGlobalElem (q : XmlName.qname) : M.elem_decl =
        case M.qFind (!resolvedElems, q) of
          SOME d => d
        | NONE =>
            if List.exists (fn v => M.qnameEq (v, q)) (!resolvingElems) then
              M.schemaFail ("e-props-correct",
                "Circular substitutionGroup involving " ^ M.formatQName q, NONE)
            else
              case M.qFind (!(#elements reg), q) of
                NONE => M.schemaFail ("src-resolve",
                          "Cannot resolve global element " ^ M.formatQName q, NONE)
              | SOME rge =>
                  let
                    val () = resolvingElems := q :: !resolvingElems
                    val headDecls = List.map resolveGlobalElem (#substHeads rge)
                    val effType =
                      case #typeName rge of
                        SOME t =>
                          if typeExists t then t
                          else M.schemaFail ("src-resolve",
                                 "Cannot resolve type " ^ M.formatQName t ^
                                 " on element " ^ M.formatQName q, NONE)
                      | NONE =>
                          (case headDecls of
                             h :: _ => #typeName h
                           | [] => M.anyTypeQName)
                    val () =
                      List.app (fn a =>
                        if typeExists (#typeName a) then ()
                        else M.schemaFail ("src-resolve",
                               "Cannot resolve type " ^ M.formatQName (#typeName a) ^
                               " in <xs:alternative>", NONE)) (#alternatives rge)
                    val decl : M.elem_decl = {
                      name = #name rge,
                      typeName = effType,
                      valueConstraint = #valueConstraint rge,
                      nillable = #nillable rge,
                      abstract = #abstract rge,
                      substHeads = #substHeads rge,
                      block = #block rge,
                      final = #final rge,
                      alternatives = #alternatives rge,
                      identityConstraints = List.map resolveIC (#ics rge),
                      isGlobal = true
                    }
                    val () = resolvingElems := List.tl (!resolvingElems)
                    val () = resolvedElems := M.qInsert (!resolvedElems, q, decl)
                  in
                    decl
                  end

      val () = List.app (fn (q, _) => ignore (resolveGlobalElem q)) (M.qToList (!(#elements reg)))
      val globalElems = !resolvedElems

      (* Resolve raw particles (expanding <xs:group ref> with cycle detection). *)
      fun multMax (M.Bounded 0, _) = M.Bounded 0
        | multMax (_, M.Bounded 0) = M.Bounded 0
        | multMax (M.Unbounded, _) = M.Unbounded
        | multMax (_, M.Unbounded) = M.Unbounded
        | multMax (M.Bounded a, M.Bounded b) = M.Bounded (a * b)

      fun resolveParticle (groupStack : XmlName.qname list,
                           RParticle {term, min, max}) : M.particle =
        case term of
          RPEmpty => M.Particle {term = M.PEmpty, min = min, max = max}
        | RPWildcard w => M.Particle {term = M.PWildcard w, min = min, max = max}
        | RPElemRef rq =>
            let val d = resolveGlobalElem rq
            in M.Particle {term = M.PElement d, min = min, max = max} end
        | RPElemLocal le =>
            let
              val ty =
                case #typeName le of
                  SOME t =>
                    if typeExists t then t
                    else M.schemaFail ("src-resolve",
                           "Cannot resolve type " ^ M.formatQName t ^
                           " on local element " ^ M.formatQName (#name le), NONE)
                | NONE => M.anyTypeQName
              val () =
                List.app (fn a =>
                  if typeExists (#typeName a) then ()
                  else M.schemaFail ("src-resolve",
                         "Cannot resolve type " ^ M.formatQName (#typeName a) ^
                         " in <xs:alternative>", NONE)) (#alternatives le)
              val d : M.elem_decl = {
                name = #name le,
                typeName = ty,
                valueConstraint = #valueConstraint le,
                nillable = #nillable le,
                abstract = false,
                substHeads = [],
                block = #block le,
                final = M.emptyDerivSet,
                alternatives = #alternatives le,
                identityConstraints = List.map resolveIC (#ics le),
                isGlobal = false
              }
            in
              M.Particle {term = M.PElement d, min = min, max = max}
            end
        | RPGroupRef gq =>
            if List.exists (fn v => M.qnameEq (v, gq)) groupStack then
              M.schemaFail ("mg-props-correct.2",
                "Circular <xs:group> reference involving " ^ M.formatQName gq, NONE)
            else
              (case M.qFind (!(#groups reg), gq) of
                 NONE => M.schemaFail ("src-resolve",
                           "Cannot resolve model group " ^ M.formatQName gq, NONE)
               | SOME rg =>
                   let
                     val M.Particle {term = innerT, min = innerMin, max = innerMax} =
                       resolveParticle (gq :: groupStack, #particle rg)
                   in
                     if min = 1 andalso max = M.Bounded 1 then
                       M.Particle {term = innerT, min = innerMin, max = innerMax}
                     else if innerMin = 1 andalso innerMax = M.Bounded 1 then
                       M.Particle {term = innerT, min = min, max = max}
                     else
                       M.Particle {
                         term = M.PSequence [M.Particle {term = innerT, min = innerMin, max = innerMax}],
                         min = min,
                         max = max
                       }
                   end)
        | RPSequence ps =>
            M.Particle {
              term = M.PSequence (List.map (fn p => resolveParticle (groupStack, p)) ps),
              min = min, max = max
            }
        | RPChoice ps =>
            M.Particle {
              term = M.PChoice (List.map (fn p => resolveParticle (groupStack, p)) ps),
              min = min, max = max
            }
        | RPAll ps =>
            let
              (* Expand <xs:group> inside <xs:all> cleanly. *)
              fun expandAllChild p =
                case resolveParticle (groupStack, p) of
                  M.Particle {term = M.PAll sub, min = 1, max = M.Bounded 1} => sub
                | other => [other]
            in
              M.Particle {
                term = M.PAll (List.concat (List.map expandAllChild ps)),
                min = min, max = max
              }
            end

      (* Resolve complex types (derivation, attributes, openContent, assertions). *)
      val resolvedComplex = ref (M.qEmpty : M.complex_type_def M.qmap)
      val resolvingComplex = ref ([] : XmlName.qname list)

      fun resolveTypeDef (q : XmlName.qname) : M.type_def =
        case M.qFind (!resolvedSimple, q) of
          SOME st => M.SimpleType st
        | NONE =>
            (case M.qFind (!resolvedComplex, q) of
               SOME ct => M.ComplexType ct
             | NONE =>
                 (case M.builtinTypeDef (xsd1_0, q) of
                    SOME td => td
                  | NONE => M.ComplexType (resolveComplex q)))

      and mergeAttrsRestriction (baseUses : M.attr_use list, localUses : M.attr_use list) : M.attr_use list =
        let
          fun findLocal q = List.find (fn u => M.qnameEq (#name (#decl u), q)) localUses
          val inherited =
            List.mapPartial (fn bu =>
              case findLocal (#name (#decl bu)) of
                NONE => SOME bu
              | SOME _ => NONE) baseUses
        in
          inherited @ localUses
        end

      and mergeAttrsExtension (baseUses : M.attr_use list, localUses : M.attr_use list) : M.attr_use list =
        dedupUsesKeepLast (List.revAppend (localUses, List.rev baseUses))

      and effectiveDefaultOpenContent (explicitOc : M.open_content_mode option,
                                       docDefault : raw_default_oc option,
                                       isEmpty : bool) : M.open_content_mode =
        case explicitOc of
          SOME oc => oc
        | NONE =>
            (case docDefault of
               NONE => M.OCNone
             | SOME {mode, appliesToEmpty} =>
                 if isEmpty andalso not appliesToEmpty then M.OCNone else mode)

      and combineOpenContentExtension (baseOc : M.open_content_mode, extOc : M.open_content_mode)
          : M.open_content_mode =
        case (baseOc, extOc) of
          (M.OCNone, x) => x
        | (x, M.OCNone) => x
        | (M.OCInterleave w1, M.OCInterleave w2) => M.OCInterleave (M.unionWildcards (w1, w2))
        | (M.OCSuffix w1, M.OCSuffix w2) => M.OCSuffix (M.unionWildcards (w1, w2))
        | (M.OCInterleave w1, M.OCSuffix w2) => M.OCInterleave (M.unionWildcards (w1, w2))
        | (M.OCSuffix w1, M.OCInterleave w2) => M.OCInterleave (M.unionWildcards (w1, w2))

      and resolveComplex (q : XmlName.qname) : M.complex_type_def =
        case M.qFind (!resolvedComplex, q) of
          SOME ct => ct
        | NONE =>
            if List.exists (fn v => M.qnameEq (v, q)) (!resolvingComplex) then
              M.schemaFail ("ct-props-correct.3",
                "Circular complexType derivation involving " ^ M.formatQName q, NONE)
            else
              case M.qFind (!(#complexTypes reg), q) of
                NONE => M.schemaFail ("src-resolve",
                          "Cannot resolve complexType " ^ M.formatQName q, NONE)
              | SOME rct =>
                  let
                    val () = resolvingComplex := q :: !resolvingComplex
                    val (defAgUses, defAgWc) =
                      case #defaultAttrsGroup rct of
                        NONE => ([], NONE)
                      | SOME agQ => resolveAttrGroup agQ

                    fun addDefaultAttrs (uses, wcOpt) =
                      let
                        val mergedUses = mergeAttrsExtension (defAgUses, uses)
                        val mergedWc =
                          case (wcOpt, defAgWc) of
                            (NONE, x) => x
                          | (x, NONE) => x
                          | (SOME w1, SOME w2) => SOME (M.intersectWildcards (w1, w2))
                      in
                        (mergedUses, mergedWc)
                      end

                    val ct : M.complex_type_def =
                      case #body rct of
                        RawComplexDirect {mixed, particle, openContent, attrItems, anyAttr, assertions} =>
                          let
                            val (u0, w0) = resolveAttrItems (attrItems, anyAttr)
                            val (uses, wcOpt) = addDefaultAttrs (u0, w0)
                            val (content, effMixed) =
                              case particle of
                                NONE =>
                                  let val oc = effectiveDefaultOpenContent (openContent, #defaultOpenContent rct, true)
                                  in
                                    if oc = M.OCNone then
                                      if mixed then
                                        (M.MixedContent {
                                           particle = M.Particle {term = M.PEmpty, min = 1, max = M.Bounded 1},
                                           openContent = M.OCNone,
                                           automaton = NONE
                                         }, true)
                                      else (M.EmptyContent, false)
                                    else if mixed then
                                      (M.MixedContent {
                                         particle = M.Particle {term = M.PEmpty, min = 1, max = M.Bounded 1},
                                         openContent = oc,
                                         automaton = NONE
                                       }, true)
                                    else
                                      (M.ElementOnlyContent {
                                         particle = M.Particle {term = M.PEmpty, min = 1, max = M.Bounded 1},
                                         openContent = oc,
                                         automaton = NONE
                                       }, false)
                                  end
                              | SOME rp =>
                                  let
                                    val p = resolveParticle ([], rp)
                                    val oc = effectiveDefaultOpenContent (openContent, #defaultOpenContent rct, false)
                                  in
                                    if mixed then
                                      (M.MixedContent {particle = p, openContent = oc, automaton = NONE}, true)
                                    else
                                      (M.ElementOnlyContent {particle = p, openContent = oc, automaton = NONE}, false)
                                  end
                          in
                            {
                              name = #name rct,
                              base = SOME M.anyTypeQName,
                              derivMethod = M.DerivRestriction,
                              abstract = #abstract rct,
                              mixed = effMixed,
                              block = #block rct,
                              final = #final rct,
                              content = content,
                              attributes = uses,
                              anyAttribute = wcOpt,
                              assertions = assertions
                            }
                          end

                      | RawSimpleContent {base, method, facets, inlineSimple, attrItems, anyAttr, assertions} =>
                          let
                            val baseTd = resolveTypeDef base
                            val (baseSimpleQ, baseUses, baseWc, baseAsserts, baseFinal) =
                              case baseTd of
                                M.SimpleType bst =>
                                  (if method = M.DerivRestriction then
                                     M.schemaFail ("src-ct.2",
                                       "simpleContent restriction base must be a complexType, got " ^ M.formatQName base, NONE)
                                   else (#name bst, [], NONE, [], #final bst))
                              | M.ComplexType bct =>
                                  (case #content bct of
                                     M.SimpleContent sq =>
                                       (sq, #attributes bct, #anyAttribute bct, #assertions bct, #final bct)
                                   | M.MixedContent _ =>
                                       (case inlineSimple of
                                          SOME isq =>
                                            (isq, #attributes bct, #anyAttribute bct, #assertions bct, #final bct)
                                        | NONE =>
                                            M.schemaFail ("src-ct.2",
                                              "simpleContent restriction of mixed complexType requires inline <xs:simpleType>", NONE))
                                   | _ =>
                                       M.schemaFail ("src-ct.2",
                                         "Base type " ^ M.formatQName base ^ " does not have simple content", NONE))
                            val () =
                              case method of
                                M.DerivExtension =>
                                  if #extension baseFinal then
                                    M.schemaFail ("cos-ct-extends.1.1",
                                      "Base type " ^ M.formatQName base ^ " is final for extension", NONE)
                                  else ()
                              | M.DerivRestriction =>
                                  if #restriction baseFinal then
                                    M.schemaFail ("derivation-ok-restriction.1",
                                      "Base type " ^ M.formatQName base ^ " is final for restriction", NONE)
                                  else ()
                            val effSimpleQ =
                              case method of
                                M.DerivExtension => baseSimpleQ
                              | M.DerivRestriction =>
                                  let
                                    val srcBaseQ = Option.getOpt (inlineSimple, baseSimpleQ)
                                    val srcSt = resolveSimple srcBaseQ
                                    val synQ = freshAnon reg
                                    val synSt : M.simple_type_def = {
                                      name = synQ,
                                      base = SOME srcBaseQ,
                                      variety = #variety srcSt,
                                      facets = mergeFacets (#facets srcSt, facets),
                                      final = M.emptyDerivSet
                                    }
                                    val () = resolvedSimple := M.qInsert (!resolvedSimple, synQ, synSt)
                                  in
                                    synQ
                                  end
                            val (locUses, locWc) = resolveAttrItems (attrItems, anyAttr)
                            val (mergedUses0, mergedWc0) =
                              case method of
                                M.DerivExtension =>
                                  (mergeAttrsExtension (baseUses, locUses),
                                   case (baseWc, locWc) of
                                     (NONE, x) => x
                                   | (x, NONE) => x
                                   | (SOME w1, SOME w2) => SOME (M.unionWildcards (w1, w2)))
                              | M.DerivRestriction =>
                                  (mergeAttrsRestriction (baseUses, locUses),
                                   case (baseWc, locWc) of
                                     (_, NONE) => NONE
                                   | (NONE, x) => x
                                   | (SOME w1, SOME w2) => SOME (M.intersectWildcards (w1, w2)))
                            val (uses, wcOpt) = addDefaultAttrs (mergedUses0, mergedWc0)
                          in
                            {
                              name = #name rct,
                              base = SOME base,
                              derivMethod = method,
                              abstract = #abstract rct,
                              mixed = false,
                              block = #block rct,
                              final = #final rct,
                              content = M.SimpleContent effSimpleQ,
                              attributes = uses,
                              anyAttribute = wcOpt,
                              assertions = baseAsserts @ assertions
                            }
                          end

                      | RawComplexContent {base, method, mixedOpt, particle, openContent,
                                           attrItems, anyAttr, assertions} =>
                          let
                            val bct =
                              case resolveTypeDef base of
                                M.ComplexType c => c
                              | M.SimpleType _ =>
                                  M.schemaFail ("src-ct.1",
                                    "complexContent base " ^ M.formatQName base ^ " must be a complexType", NONE)
                            val () =
                              case method of
                                M.DerivExtension =>
                                  if #extension (#final bct) then
                                    M.schemaFail ("cos-ct-extends.1.1",
                                      "Base complexType " ^ M.formatQName base ^ " is final for extension", NONE)
                                  else ()
                              | M.DerivRestriction =>
                                  if #restriction (#final bct) then
                                    M.schemaFail ("derivation-ok-restriction.1",
                                      "Base complexType " ^ M.formatQName base ^ " is final for restriction", NONE)
                                  else ()
                            val effMixed =
                              case mixedOpt of
                                SOME m => m
                              | NONE => #mixed rct orelse (method = M.DerivExtension andalso #mixed bct)
                            val (locUses, locWc) = resolveAttrItems (attrItems, anyAttr)
                            val (mergedUses0, mergedWc0) =
                              case method of
                                M.DerivExtension =>
                                  (mergeAttrsExtension (#attributes bct, locUses),
                                   case (#anyAttribute bct, locWc) of
                                     (NONE, x) => x
                                   | (x, NONE) => x
                                   | (SOME w1, SOME w2) => SOME (M.unionWildcards (w1, w2)))
                              | M.DerivRestriction =>
                                  (mergeAttrsRestriction (#attributes bct, locUses),
                                   case (#anyAttribute bct, locWc) of
                                     (_, NONE) => NONE
                                   | (NONE, x) => x
                                   | (SOME w1, SOME w2) => SOME (M.intersectWildcards (w1, w2)))
                            val (uses, wcOpt) = addDefaultAttrs (mergedUses0, mergedWc0)
                            val (content, finalMixed) =
                              case method of
                                M.DerivRestriction =>
                                  (case particle of
                                     NONE =>
                                       let val oc = effectiveDefaultOpenContent (openContent, #defaultOpenContent rct, true)
                                       in
                                         if oc = M.OCNone then
                                           if effMixed then
                                             (M.MixedContent {
                                                particle = M.Particle {term = M.PEmpty, min = 1, max = M.Bounded 1},
                                                openContent = M.OCNone,
                                                automaton = NONE
                                              }, true)
                                           else (M.EmptyContent, false)
                                         else if effMixed then
                                           (M.MixedContent {
                                              particle = M.Particle {term = M.PEmpty, min = 1, max = M.Bounded 1},
                                              openContent = oc,
                                              automaton = NONE
                                            }, true)
                                         else
                                           (M.ElementOnlyContent {
                                              particle = M.Particle {term = M.PEmpty, min = 1, max = M.Bounded 1},
                                              openContent = oc,
                                              automaton = NONE
                                            }, false)
                                       end
                                   | SOME rp =>
                                       let
                                         val p = resolveParticle ([], rp)
                                         val oc = effectiveDefaultOpenContent (openContent, #defaultOpenContent rct, false)
                                       in
                                         if effMixed then
                                           (M.MixedContent {particle = p, openContent = oc, automaton = NONE}, true)
                                         else
                                           (M.ElementOnlyContent {particle = p, openContent = oc, automaton = NONE}, false)
                                       end)
                              | M.DerivExtension =>
                                  let
                                    val (basePartOpt, baseOc) =
                                      case #content bct of
                                        M.EmptyContent => (NONE, M.OCNone)
                                      | M.SimpleContent _ =>
                                          M.schemaFail ("cos-ct-extends.1.4",
                                            "Cannot extend simpleContent type with complexContent", NONE)
                                      | M.ElementOnlyContent {particle = bp, openContent = boc, ...} => (SOME bp, boc)
                                      | M.MixedContent {particle = bp, openContent = boc, ...} => (SOME bp, boc)
                                    val extPartOpt = Option.map (fn rp => resolveParticle ([], rp)) particle
                                    val effPartOpt =
                                      case (basePartOpt, extPartOpt) of
                                        (NONE, NONE) => NONE
                                      | (SOME bp, NONE) => SOME bp
                                      | (NONE, SOME ep) => SOME ep
                                      | (SOME bp, SOME ep) =>
                                          (case (bp, ep) of
                                             (M.Particle {term = M.PAll bItems, min = bMin, max = M.Bounded 1},
                                              M.Particle {term = M.PAll eItems, min = _, max = M.Bounded 1}) =>
                                               if xsd1_0 then
                                                 M.schemaFail ("cos-all-limited",
                                                   "XSD 1.0 forbids extending <xs:all> with <xs:all>", NONE)
                                               else
                                                 SOME (M.Particle {
                                                   term = M.PAll (bItems @ eItems),
                                                   min = bMin,
                                                   max = M.Bounded 1
                                                 })
                                           | _ =>
                                               SOME (M.Particle {
                                                 term = M.PSequence [bp, ep],
                                                 min = 1,
                                                 max = M.Bounded 1
                                               }))
                                    val extOc = effectiveDefaultOpenContent (openContent, #defaultOpenContent rct, not (isSome effPartOpt))
                                    val combinedOc = combineOpenContentExtension (baseOc, extOc)
                                  in
                                    case effPartOpt of
                                      NONE =>
                                        if combinedOc = M.OCNone then
                                          if effMixed then
                                            (M.MixedContent {
                                               particle = M.Particle {term = M.PEmpty, min = 1, max = M.Bounded 1},
                                               openContent = M.OCNone,
                                               automaton = NONE
                                             }, true)
                                          else (M.EmptyContent, false)
                                        else if effMixed then
                                          (M.MixedContent {
                                             particle = M.Particle {term = M.PEmpty, min = 1, max = M.Bounded 1},
                                             openContent = combinedOc,
                                             automaton = NONE
                                           }, true)
                                        else
                                          (M.ElementOnlyContent {
                                             particle = M.Particle {term = M.PEmpty, min = 1, max = M.Bounded 1},
                                             openContent = combinedOc,
                                             automaton = NONE
                                           }, false)
                                    | SOME p =>
                                        if effMixed then
                                          (M.MixedContent {particle = p, openContent = combinedOc, automaton = NONE}, true)
                                        else
                                          (M.ElementOnlyContent {particle = p, openContent = combinedOc, automaton = NONE}, false)
                                  end
                          in
                            {
                              name = #name rct,
                              base = SOME base,
                              derivMethod = method,
                              abstract = #abstract rct,
                              mixed = finalMixed,
                              block = #block rct,
                              final = #final rct,
                              content = content,
                              attributes = uses,
                              anyAttribute = wcOpt,
                              assertions = #assertions bct @ assertions
                            }
                          end

                    val () = resolvingComplex := List.tl (!resolvingComplex)
                    val () = resolvedComplex := M.qInsert (!resolvedComplex, q, ct)
                  in
                    ct
                  end

      (* Resolve all declared complex types. *)
      val () =
        List.app (fn (q, _) => ignore (resolveComplex q)) (M.qToList (!(#complexTypes reg)))

      (* Build intermediate schema for subtype/substitution-group computation. *)
      val typesPre : M.type_def M.qmap =
        M.qMerge (
          M.qFold (fn (k, st, acc) => M.qInsert (acc, k, M.SimpleType st)) M.qEmpty (!resolvedSimple),
          M.qFold (fn (k, ct, acc) => M.qInsert (acc, k, M.ComplexType ct)) M.qEmpty (!resolvedComplex)
        )

      val schemaPre : M.schema = {
        xsd1_0 = xsd1_0,
        maxCounterStates = #maxCounterStates cfg,
        types = typesPre,
        elements = globalElems,
        attributes = globalAttrs,
        notations = !(#notations reg),
        substMembers = M.qEmpty,
        identityConstraints = !(#ics reg)
      }

      (* Validate substitution group type derivations and compute transitive substitution groups. *)
      val directChildrenRef = ref (M.qEmpty : XmlName.qname list M.qmap)
      val () =
        List.app (fn (_, elemDecl) =>
          List.app (fn headQ =>
            let
              val headDecl = resolveGlobalElem headQ
              val () =
                if not (M.isSubtype (schemaPre, #typeName elemDecl, #typeName headDecl)) then
                  M.schemaFail ("e-props-correct.4",
                    "Element " ^ M.formatQName (#name elemDecl) ^
                    " cannot substitute for " ^ M.formatQName headQ ^
                    ": type " ^ M.formatQName (#typeName elemDecl) ^
                    " is not derived from " ^ M.formatQName (#typeName headDecl), NONE)
                else if M.isDerivationBlocked (schemaPre, #typeName elemDecl, #typeName headDecl, #final headDecl) then
                  M.schemaFail ("e-props-correct.4",
                    "Substitution group head " ^ M.formatQName headQ ^
                    " disallows derivation of " ^ M.formatQName (#name elemDecl), NONE)
                else ()
              val prev = Option.getOpt (M.qFind (!directChildrenRef, headQ), [])
            in
              directChildrenRef := M.qInsert (!directChildrenRef, headQ, #name elemDecl :: prev)
            end) (#substHeads elemDecl)) (M.qToList globalElems)

      fun computeSubstMembers (headDecl : M.elem_decl) : M.elem_decl list =
        let
          val headBlock = #block headDecl
          val accRev = ref ([] : M.elem_decl list)
          val seen = ref ([] : XmlName.qname list)
          fun visit (d : M.elem_decl, isHead : bool) =
            if List.exists (fn q => M.qnameEq (q, #name d)) (!seen) then ()
            else
              let
                val () = seen := #name d :: !seen
                val allowed =
                  isHead orelse
                  (not (#substitution headBlock) andalso
                   not (M.isDerivationBlocked (schemaPre, #typeName d, #typeName headDecl, headBlock)))
                val () =
                  if allowed andalso not (#abstract d) then
                    accRev := d :: !accRev
                  else ()
                val kids = Option.getOpt (M.qFind (!directChildrenRef, #name d), [])
              in
                if #substitution headBlock then ()
                else List.app (fn kq => visit (resolveGlobalElem kq, false)) kids
              end
          val () = visit (headDecl, true)
        in
          List.rev (!accRev)
        end

      val substMap : XmlName.qname list M.qmap =
        M.qFold (fn (q, d, acc) =>
          M.qInsert (acc, q, List.map #name (computeSubstMembers d))) M.qEmpty globalElems

      fun expandSubst (d : M.elem_decl) : M.elem_decl list =
        if #isGlobal d then computeSubstMembers d
        else [d]

      fun isGlobalDefined (q : XmlName.qname) : bool =
        M.qMember (globalElems, q)

      (* Phase 3: Compile Counting Automata and check EDC + Weakened UPA on every complex type! *)
      val compiledTypes : M.type_def M.qmap =
        M.qFold (fn (q, td, acc) =>
          case td of
            M.SimpleType _ => M.qInsert (acc, q, td)
          | M.ComplexType ct =>
              let
                val content' =
                  case #content ct of
                    M.EmptyContent => M.EmptyContent
                  | M.SimpleContent sq => M.SimpleContent sq
                  | M.ElementOnlyContent {particle, openContent, ...} =>
                      let
                        val cm = XsdAutomaton.compileContentModel {
                          xsd1_0 = xsd1_0,
                          isGlobalDefined = isGlobalDefined,
                          expandSubst = expandSubst,
                          typeName = #name ct,
                          particle = particle,
                          openContent = openContent
                        }
                      in
                        M.ElementOnlyContent {
                          particle = particle,
                          openContent = openContent,
                          automaton = SOME cm
                        }
                      end
                  | M.MixedContent {particle, openContent, ...} =>
                      let
                        val cm = XsdAutomaton.compileContentModel {
                          xsd1_0 = xsd1_0,
                          isGlobalDefined = isGlobalDefined,
                          expandSubst = expandSubst,
                          typeName = #name ct,
                          particle = particle,
                          openContent = openContent
                        }
                      in
                        M.MixedContent {
                          particle = particle,
                          openContent = openContent,
                          automaton = SOME cm
                        }
                      end
                val ct' : M.complex_type_def = {
                  name = #name ct,
                  base = #base ct,
                  derivMethod = #derivMethod ct,
                  abstract = #abstract ct,
                  mixed = #mixed ct,
                  block = #block ct,
                  final = #final ct,
                  content = content',
                  attributes = #attributes ct,
                  anyAttribute = #anyAttribute ct,
                  assertions = #assertions ct
                }
              in
                M.qInsert (acc, q, M.ComplexType ct')
              end) M.qEmpty typesPre
    in
      {
        xsd1_0 = xsd1_0,
        maxCounterStates = #maxCounterStates cfg,
        types = compiledTypes,
        elements = globalElems,
        attributes = globalAttrs,
        notations = !(#notations reg),
        substMembers = substMap,
        identityConstraints = !(#ics reg)
      }
    end

  fun compileDocuments (cfg : M.config) (docs : Xml.document list) : M.schema =
    let
      val reg = mkRegistry ()
      val () = List.app (fn doc => loadSchemaDoc (cfg, reg, doc, NONE, NONE, [], [])) docs
    in
      resolveAll (cfg, reg)
    end

  fun compileDocument (cfg : M.config) (doc : Xml.document) : M.schema =
    compileDocuments cfg [doc]
end
