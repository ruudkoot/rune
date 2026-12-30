(* ISO/IEC 19757-2 sections 4.1-4.22 normative simplification pipeline and
   sections 7.1-7.4 static restriction checks, DAG-memoized for O(N) performance
   on 18,000-line schemas such as OASIS ODF 1.3 (docs/plans/lib/relaxng.md, M3). *)
structure RngSimplify =
struct
  structure A = RngAst
  structure NC = RngNameClass
  structure DT = RngDatatype

  fun fail (code : string, msg : string, sp : XmlPos.span option) : 'a =
    raise A.SchemaError {code = code, message = msg, span = sp}

  (* ---- Section 4.22 Simple Syntax Normal Form (DAG with unique node IDs) ---- *)

  datatype simple_pat = SP of int * simple_node

  and simple_node =
      SEmpty
    | SNotAllowed
    | SText
    | SRef of int
    | SAttribute of {
        nc : NC.name_class,
        body : simple_pat,
        defaultValue : string option,
        span : XmlPos.span option
      }
    | SGroup of simple_pat * simple_pat
    | SInterleave of simple_pat * simple_pat
    | SChoice of simple_pat * simple_pat
    | SOneOrMore of simple_pat
    | SList of simple_pat
    | SData of {
        libUri : string,
        typeName : string,
        params : (string * string) list,
        except : simple_pat option,
        inScopeNs : (string option * string) list,
        span : XmlPos.span option
      }
    | SValue of {
        libUri : string,
        typeName : string,
        value : string,
        inScopeNs : (string option * string) list,
        span : XmlPos.span option
      }

  fun spId (SP (id, _)) = id
  fun spNode (SP (_, n)) = n

  type elem_def = {
    id : int,
    name : string,
    nc : NC.name_class,
    body : simple_pat,
    span : XmlPos.span option
  }

  type simple_grammar = {
    start : simple_pat,
    defs : elem_def vector
  }

  (* ---- URI & Name Helpers ---- *)

  fun validateDatatypeLibUri (u : string, sp : XmlPos.span option) : unit =
    if u = "" then ()
    else if CharVector.exists (fn c => c = #"#") u then
      fail ("RNG-SIMP-DTLIB", "datatypeLibrary URI must not contain a fragment identifier: '" ^ u ^ "'", sp)
    else
      let
        val parsed = Uri.parse (Uri.Rfc3987, u)
        val comps = Uri.components parsed
      in
        if not (Uri.hasScheme parsed) then
          fail ("RNG-SIMP-DTLIB", "datatypeLibrary URI must be absolute: '" ^ u ^ "'", sp)
        else if not (isSome (#authority comps)) andalso #path comps = "" andalso not (isSome (#query comps)) then
          fail ("RNG-SIMP-DTLIB", "datatypeLibrary URI must have non-empty scheme-specific part: '" ^ u ^ "'", sp)
        else ()
      end
      handle Uri.InvalidUri _ =>
        fail ("RNG-SIMP-DTLIB", "Invalid datatypeLibrary URI: '" ^ u ^ "'", sp)

  fun resolveHref (href : string, baseOpt : string option, sp : XmlPos.span option) : string =
    if CharVector.exists (fn c => c = #"#") href then
      fail ("RNG-SIMP-HREF", "Schema href must not contain a fragment identifier: '" ^ href ^ "'", sp)
    else
      case baseOpt of
        NONE => href
      | SOME base =>
          (Uri.toString (Uri.resolve {
             base = Uri.parse (Uri.Rfc3987, base),
             reference = Uri.parse (Uri.Rfc3987, href)
           })
           handle Uri.InvalidUri _ => href)

  (* XML 1.0 4e / ISO 19757-2 NCName check: rejects leading Unicode combining marks (Mn/Mc)
     which XML 1.0 5e widened into NameStartChar (matches Jing & spectest.xml TC#70-79). *)
  fun isRngNCName (s : string) : bool =
    if not (XmlName.isNCName s) then false
    else
      case Utf8.decode (s, 0) of
        NONE => false
      | SOME (cp, _) =>
          (case CodePoint.category cp of
             CodePoint.NonspacingMark => false
           | CodePoint.SpacingMark => false
           | CodePoint.EnclosingMark => false
           | _ => true)

  fun checkNCName (s : string, kind : string, sp : XmlPos.span option) : unit =
    if isRngNCName s then ()
    else fail ("RNG-SIMP-NAME", "Invalid NCName '" ^ s ^ "' for " ^ kind, sp)

  fun extractDefaultValue (ann : A.annotations) : string option =
    case List.find (fn a =>
           #uri (#name a) = SOME A.compatNamespace andalso #localName (#name a) = "defaultValue")
           (#attrs ann) of
      SOME a => SOME (#value a)
    | NONE => NONE

  (* ---- Resolve Name Class (Sections 4.8, 4.9, 4.10, 4.12, 7.1 nameClass) ---- *)

  val xmlnsNsNoSlash = "http://www.w3.org/2000/xmlns"

  fun isForbiddenXmlnsUri (u : string) : bool =
    u = XmlName.xmlnsNamespace orelse u = xmlnsNsNoSlash

  fun checkForbiddenAttrName (nc : NC.name_class, sp : XmlPos.span option) : unit =
    case nc of
      NC.NcName {uri = "", localName = "xmlns"} =>
        fail ("RNG-SEC4.16", "Attribute must not be named 'xmlns'", sp)
    | NC.NcName {uri, ...} =>
        if isForbiddenXmlnsUri uri then
          fail ("RNG-SEC4.16", "Attribute must not use the xmlns namespace", sp)
        else ()
    | NC.NcNsName uri =>
        if isForbiddenXmlnsUri uri then
          fail ("RNG-SEC4.16", "Attribute nsName must not use the xmlns namespace", sp)
        else ()
    | NC.NcNsNameExcept (uri, exc) =>
        if isForbiddenXmlnsUri uri then
          fail ("RNG-SEC4.16", "Attribute nsName must not use the xmlns namespace", sp)
        else checkForbiddenAttrName (exc, sp)
    | NC.NcAnyName => ()
    | NC.NcAnyNameExcept exc => checkForbiddenAttrName (exc, sp)
    | NC.NcChoice (a, b) => (checkForbiddenAttrName (a, sp); checkForbiddenAttrName (b, sp))

  fun hasAnyOrNsName (nc : NC.name_class) : bool =
    case nc of
      NC.NcAnyName => true
    | NC.NcAnyNameExcept _ => true
    | NC.NcNsName _ => true
    | NC.NcNsNameExcept _ => true
    | NC.NcName _ => false
    | NC.NcChoice (a, b) => hasAnyOrNsName a orelse hasAnyOrNsName b

  fun simplifyNameClass (curNs : string, inAnyExcept : bool, inNsExcept : bool, nc : A.name_class)
      : NC.name_class =
    case nc of
      A.NcName {qnameRaw, inScopeNs, fromAttrShorthand, meta} =>
        let
          val sp = #span meta
          val nsHere = Option.getOpt (#ns meta, curNs)
        in
          case XmlName.splitQName qnameRaw of
            NONE => fail ("RNG-SIMP-QNAME", "Invalid QName '" ^ qnameRaw ^ "' in <name>", sp)
          | SOME (NONE, loc) =>
              let
                val () = checkNCName (loc, "name", sp)
                val effNs =
                  if fromAttrShorthand andalso not (isSome (#ns meta)) then ""
                  else nsHere
              in
                NC.NcName {uri = effNs, localName = loc}
              end
          | SOME (SOME pref, loc) =>
              let
                val () = checkNCName (pref, "prefix", sp)
                val () = checkNCName (loc, "name", sp)
              in
                if pref = "xml" then NC.NcName {uri = XmlName.xmlNamespace, localName = loc}
                else
                  (case List.find (fn (SOME p, _) => p = pref | _ => false) inScopeNs of
                     SOME (_, u) => NC.NcName {uri = u, localName = loc}
                   | NONE => fail ("RNG-SIMP-QNAME", "Undeclared namespace prefix '" ^ pref ^ "' in '" ^ qnameRaw ^ "'", sp))
              end
        end
    | A.NcAnyName {except, meta} =>
        let
          val sp = #span meta
          val () =
            if inAnyExcept then
              fail ("RNG-SEC7.1", "<except> in <anyName> must not contain <anyName>", sp)
            else if inNsExcept then
              fail ("RNG-SEC7.1", "<except> in <nsName> must not contain <anyName>", sp)
            else ()
          val nsHere = Option.getOpt (#ns meta, curNs)
        in
          case except of
            NONE => NC.NcAnyName
          | SOME exc => NC.NcAnyNameExcept (simplifyNameClass (nsHere, true, inNsExcept, exc))
        end
    | A.NcNsName {except, meta} =>
        let
          val sp = #span meta
          val () =
            if inNsExcept then
              fail ("RNG-SEC7.1", "<except> in <nsName> must not contain <nsName>", sp)
            else ()
          val nsHere = Option.getOpt (#ns meta, curNs)
        in
          case except of
            NONE => NC.NcNsName nsHere
          | SOME exc => NC.NcNsNameExcept (nsHere, simplifyNameClass (nsHere, inAnyExcept, true, exc))
        end
    | A.NcChoice (ncs, meta) =>
        let
          val nsHere = Option.getOpt (#ns meta, curNs)
          val simplified = List.map (fn c => simplifyNameClass (nsHere, inAnyExcept, inNsExcept, c)) ncs
        in
          case simplified of
            [] => fail ("RNG-SIMP-NC", "Empty name class <choice>", #span meta)
          | x :: xs => List.foldl (fn (y, acc) => NC.NcChoice (acc, y)) x xs
        end

  (* ---- Intermediate Named-Grammar Form (Sections 4.1-4.18) ---- *)

  datatype mid_pat =
      MEmpty
    | MNotAllowed
    | MText
    | MRef of string * XmlPos.span option
    | MElement of {nc : NC.name_class, body : mid_pat, span : XmlPos.span option}
    | MAttribute of {nc : NC.name_class, body : mid_pat, defaultValue : string option, span : XmlPos.span option}
    | MGroup of mid_pat * mid_pat
    | MInterleave of mid_pat * mid_pat
    | MChoice of mid_pat * mid_pat
    | MOneOrMore of mid_pat
    | MList of mid_pat
    | MData of {
        libUri : string,
        typeName : string,
        params : (string * string) list,
        except : mid_pat option,
        inScopeNs : (string option * string) list,
        span : XmlPos.span option
      }
    | MValue of {
        libUri : string,
        typeName : string,
        value : string,
        inScopeNs : (string option * string) list,
        span : XmlPos.span option
      }

  fun binFold (ctor : mid_pat * mid_pat -> mid_pat, ps : mid_pat list) : mid_pat =
    case ps of
      [] => MEmpty
    | x :: xs => List.foldl (fn (y, acc) => ctor (acc, y)) x xs

  (* ---- External Schema Loading (Sections 4.5, 4.6, 4.7) ---- *)

  fun loadExternal (cfg : RngConfig.config, resolvedUri : string, sp : XmlPos.span option) : A.schema_doc =
    case RngConfig.schemaResolverOf cfg of
      NONE =>
        fail ("RNG-RESOLVE-DENY",
          "External schema resolution is disabled (cannot load '" ^ resolvedUri ^ "')", sp)
    | SOME resolver =>
        (case resolver resolvedUri of
           NONE =>
             fail ("RNG-RESOLVE-MISS",
               "Could not resolve external schema '" ^ resolvedUri ^ "'", sp)
         | SOME (RngConfig.ResolvedXml doc) =>
             let val sd = RngXml.parseDocument doc
             in {defaultNs = #defaultNs sd, namespaces = #namespaces sd, datatypes = #datatypes sd,
                 baseUri = SOME resolvedUri, pattern = #pattern sd} end
         | SOME (RngConfig.ResolvedCompact {source, baseUri}) =>
             RngCompact.parseString {baseUri = case baseUri of SOME _ => baseUri | NONE => SOME resolvedUri} source
         | SOME (RngConfig.ResolvedBytes {bytes, syntax, baseUri}) =>
             let
               val bu = case baseUri of SOME _ => baseUri | NONE => SOME resolvedUri
               val s = Byte.bytesToString bytes
               fun firstNonWs i =
                 if i >= size s then NONE
                 else
                   let val c = String.sub (s, i)
                   in if c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" then firstNonWs (i + 1)
                      else SOME c end
               val useXml =
                 case syntax of
                   RngConfig.SyntaxXml => true
                 | RngConfig.SyntaxCompact => false
                 | RngConfig.SyntaxAuto => firstNonWs 0 = SOME #"<"
             in
               if useXml then
                 let val xc = XmlConfig.withBaseUri bu (RngConfig.xmlConfigOf cfg)
                 in RngXml.parseStream {baseUri = bu} (XmlStream.fromBytes xc bytes) end
               else
                 RngCompact.parseString {baseUri = bu} s
             end)

  type scope = {
    grammarId : int,
    parentGrammarId : int option
  }

  fun scopedName (gid : int, name : string) : string =
    "g" ^ Int.toString gid ^ "#" ^ name

  fun simplify (cfg : RngConfig.config, doc : A.schema_doc) : simple_grammar =
    let
      val dtReg = RngConfig.datatypeRegistryOf cfg
      val lim = RngConfig.limitsOf cfg
      val maxDepth = #maxIncludeDepth lim
      val maxNodes = #maxPatternNodes lim
      val nextGid = ref 0
      fun freshGid () = let val g = !nextGid in nextGid := g + 1; g end

      val nextSpId = ref 0
      fun mkSp (node : simple_node) : simple_pat =
        let val id = !nextSpId in nextSpId := id + 1; SP (id, node) end

      val spEmpty = mkSp SEmpty
      val spNotAllowed = mkSp SNotAllowed
      val spText = mkSp SText

      val nodeCount = ref 0
      fun tickNode sp =
        let val n = !nodeCount + 1
        in
          if n > maxNodes then
            fail ("RNG-LIMIT-NODES", "Schema exceeds maxPatternNodes limit (" ^ Int.toString maxNodes ^ ")", sp)
          else nodeCount := n
        end

      val globalDefs = ref (StringMap.empty : mid_pat StringMap.map)

      fun checkDatatypeAndParams (libUri : string, tyName : string, params : (string * string * A.meta) list,
                                  sp : XmlPos.span option) : (string * string) list =
        let
          val () = checkNCName (tyName, "datatype", sp)
          val cleanParams =
            List.map (fn (pn, pv, pm) =>
              (checkNCName (pn, "param", #span pm); (pn, pv))) params
        in
          case DT.find (dtReg, libUri) of
            NONE =>
              fail ("RNG-SIMP-DTLIB", "Unrecognized datatype library '" ^ libUri ^ "'", sp)
          | SOME lib =>
              if not (#isKnownType lib tyName) then
                fail ("RNG-SIMP-DT", "Datatype '" ^ tyName ^ "' from library '" ^ libUri ^ "' not recognized", sp)
              else
                case #checkParams lib {typeName = tyName, params = cleanParams} of
                  Xsd.Ok () => cleanParams
                | Xsd.Err msg => fail ("RNG-SIMP-PARAM", "Invalid parameter: " ^ msg, sp)
        end

      datatype raw_comp =
          RCStart of {combine : A.combine option, body : A.pattern, ns : string, dt : string, base : string option, sp : XmlPos.span option}
        | RCDefine of {name : string, combine : A.combine option, body : A.pattern list, ns : string, dt : string, base : string option, sp : XmlPos.span option}

      fun flattenComponents (curNs : string, curDt : string, curBase : string option,
                             visited : StringSet.set, depth : int,
                             comps : A.grammar_content list) : raw_comp list =
        List.concat (List.map (fn comp =>
          case comp of
            A.GStart {combine, body, meta} =>
              let
                val ns' = Option.getOpt (#ns meta, curNs)
                val dt' = Option.getOpt (#datatypeLibrary meta, curDt)
                val () = Option.app (fn u => validateDatatypeLibUri (u, #span meta)) (#datatypeLibrary meta)
                val base' = case #baseUri meta of SOME _ => #baseUri meta | NONE => curBase
              in
                [RCStart {combine = combine, body = body, ns = ns', dt = dt', base = base', sp = #span meta}]
              end
          | A.GDefine {name, combine, body, meta} =>
              let
                val () = checkNCName (name, "define", #span meta)
                val ns' = Option.getOpt (#ns meta, curNs)
                val dt' = Option.getOpt (#datatypeLibrary meta, curDt)
                val () = Option.app (fn u => validateDatatypeLibUri (u, #span meta)) (#datatypeLibrary meta)
                val base' = case #baseUri meta of SOME _ => #baseUri meta | NONE => curBase
              in
                [RCDefine {name = name, combine = combine, body = body, ns = ns', dt = dt', base = base', sp = #span meta}]
              end
          | A.GDiv {components, meta} =>
              let
                val ns' = Option.getOpt (#ns meta, curNs)
                val dt' = Option.getOpt (#datatypeLibrary meta, curDt)
                val () = Option.app (fn u => validateDatatypeLibUri (u, #span meta)) (#datatypeLibrary meta)
                val base' = case #baseUri meta of SOME _ => #baseUri meta | NONE => curBase
              in
                flattenComponents (ns', dt', base', visited, depth, components)
              end
          | A.GInclude {href, overrides, meta} =>
              let
                val sp = #span meta
                val () =
                  if depth >= maxDepth then
                    fail ("RNG-LIMIT-INC", "Schema include depth exceeded (" ^ Int.toString maxDepth ^ ")", sp)
                  else ()
                val ns' = Option.getOpt (#ns meta, curNs)
                val dt' = Option.getOpt (#datatypeLibrary meta, curDt)
                val () = Option.app (fn u => validateDatatypeLibUri (u, sp)) (#datatypeLibrary meta)
                val base' = case #baseUri meta of SOME _ => #baseUri meta | NONE => curBase
                val targetUri = resolveHref (href, base', sp)
                val () =
                  if StringSet.member (visited, targetUri) then
                    fail ("RNG-SIMP-CYCLE", "Circular <include> reference to '" ^ targetUri ^ "'", sp)
                  else ()
                val extDoc = loadExternal (cfg, targetUri, sp)
                val extPat = #pattern extDoc
                val extBase = case #baseUri extDoc of SOME _ => #baseUri extDoc | NONE => SOME targetUri
                val (extComps, extNs, extDt) =
                  case extPat of
                    A.PGrammar {components, meta = gm} =>
                      (components,
                       Option.getOpt (#ns gm, ns'),
                       Option.getOpt (#datatypeLibrary gm, ""))
                  | _ =>
                      fail ("RNG-SIMP-INC", "Included schema '" ^ targetUri ^ "' must be a <grammar>", sp)
                val () = Option.app (fn u => validateDatatypeLibUri (u, sp)) (#datatypeLibrary (A.patternMeta extPat))
                val incFlat = flattenComponents (extNs, extDt, extBase, StringSet.add (visited, targetUri), depth + 1, extComps)
                val ovFlat = flattenComponents (ns', dt', base', visited, depth, overrides)
                val ovHasStart = List.exists (fn RCStart _ => true | _ => false) ovFlat
                val incHasStart = List.exists (fn RCStart _ => true | _ => false) incFlat
                val () =
                  if ovHasStart andalso not incHasStart then
                    fail ("RNG-SIMP-OVERRIDE", "<include> overrides <start> absent in included grammar '" ^ targetUri ^ "'", sp)
                  else ()
                val ovDefNames =
                  List.foldl (fn (RCDefine {name, ...}, s) => StringSet.add (s, name) | (_, s) => s)
                    StringSet.empty ovFlat
                val incDefNames =
                  List.foldl (fn (RCDefine {name, ...}, s) => StringSet.add (s, name) | (_, s) => s)
                    StringSet.empty incFlat
                val () =
                  StringSet.app (fn nm =>
                    if not (StringSet.member (incDefNames, nm)) then
                      fail ("RNG-SIMP-OVERRIDE", "<include> overrides <define name=\"" ^ nm ^ "\"> absent in included grammar '" ^ targetUri ^ "'", sp)
                    else ()) ovDefNames
                val filteredInc =
                  List.filter (fn RCStart _ => not ovHasStart
                                | RCDefine {name, ...} => not (StringSet.member (ovDefNames, name))) incFlat
              in
                filteredInc @ ovFlat
              end) comps)

      fun combinePats (comb : A.combine, a : mid_pat, b : mid_pat) : mid_pat =
        case comb of
          A.CombineChoice => MChoice (a, b)
        | A.CombineInterleave => MInterleave (a, b)

      fun simplifyGrammar (parentGid : int option, curNs : string, curDt : string, curBase : string option,
                           visited : StringSet.set, depth : int,
                           comps : A.grammar_content list, sp : XmlPos.span option) : mid_pat =
        let
          val gid = freshGid ()
          val sc : scope = {grammarId = gid, parentGrammarId = parentGid}
          val flat = flattenComponents (curNs, curDt, curBase, visited, depth, comps)

          val startEntries = ref ([] : (A.combine option * mid_pat * XmlPos.span option) list)
          val defMap = ref (StringMap.empty : (A.combine option * mid_pat * XmlPos.span option) list StringMap.map)

          fun processComp (RCStart {combine, body, ns, dt, base, sp = csp}) =
                let val mp = simplifyPat (SOME sc, ns, dt, base, visited, depth, body)
                in startEntries := (combine, mp, csp) :: !startEntries end
            | processComp (RCDefine {name, combine, body, ns, dt, base, sp = csp}) =
                let
                  val mps = List.map (fn p => simplifyPat (SOME sc, ns, dt, base, visited, depth, p)) body
                  val mp = binFold (MGroup, mps)
                  val prev = Option.getOpt (StringMap.find (!defMap, name), [])
                in
                  defMap := StringMap.insert (!defMap, name, (combine, mp, csp) :: prev)
                end

          val () = List.app processComp flat

          fun mergeGroup (label : string, entriesRev : (A.combine option * mid_pat * XmlPos.span option) list) : mid_pat =
            let val entries = List.rev entriesRev
            in
              case entries of
                [] => fail ("RNG-SIMP-START", "Missing " ^ label, sp)
              | [(_, mp, _)] => mp
              | _ =>
                  let
                    val noCombCount = List.length (List.filter (fn (NONE, _, _) => true | _ => false) entries)
                    val () =
                      if noCombCount > 1 then
                        fail ("RNG-SIMP-COMBINE", "Multiple definitions of " ^ label ^ " without combine attribute", sp)
                      else ()
                    val combs = List.mapPartial #1 entries
                    val comb =
                      case combs of
                        [] => fail ("RNG-SIMP-COMBINE", "Multiple definitions of " ^ label ^ " require combine attribute", sp)
                      | c0 :: rest =>
                          if List.all (fn c => c = c0) rest then c0
                          else fail ("RNG-SIMP-COMBINE", "Conflicting combine attributes on " ^ label, sp)
                  in
                    binFold (fn (a, b) => combinePats (comb, a, b), List.map #2 entries)
                  end
            end

          val () =
            if null (!startEntries) then
              fail ("RNG-SIMP-START", "<grammar> is missing a <start> element", sp)
            else ()
          val startPat = mergeGroup ("<start>", !startEntries)
          val () =
            StringMap.appi (fn (nm, ents) =>
              let
                val mp = mergeGroup ("<define name=\"" ^ nm ^ "\">", ents)
                val gname = scopedName (gid, nm)
              in
                globalDefs := StringMap.insert (!globalDefs, gname, mp)
              end) (!defMap)
        in
          startPat
        end

      and simplifyPat (scopeOpt : scope option, curNs : string, curDt : string, curBase : string option,
                       visited : StringSet.set, depth : int, pat : A.pattern) : mid_pat =
        let
          val m = A.patternMeta pat
          val sp = #span m
          val () = tickNode sp
          val () = Option.app (fn u => validateDatatypeLibUri (u, sp)) (#datatypeLibrary m)
          val ns' = Option.getOpt (#ns m, curNs)
          val dt' = Option.getOpt (#datatypeLibrary m, curDt)
          val base' = case #baseUri m of SOME _ => #baseUri m | NONE => curBase
          fun recP p = simplifyPat (scopeOpt, ns', dt', base', visited, depth, p)
          fun recGroup ps = binFold (MGroup, List.map recP ps)
        in
          case pat of
            A.PElement {nameClass, body, ...} =>
              MElement {nc = simplifyNameClass (ns', false, false, nameClass), body = recGroup body, span = sp}
          | A.PAttribute {nameClass, body, ...} =>
              let
                val nc = simplifyNameClass (ns', false, false, nameClass)
                (* Section 4.16: forbidden xmlns attribute names checked BEFORE dead-branch pruning! *)
                val () = checkForbiddenAttrName (nc, sp)
              in
                MAttribute {
                  nc = nc,
                  body = case body of NONE => MText | SOME p => recP p,
                  defaultValue = extractDefaultValue (#ann m),
                  span = sp
                }
              end
          | A.PGroup (ps, _) => recGroup ps
          | A.PInterleave (ps, _) => binFold (MInterleave, List.map recP ps)
          | A.PChoice (ps, _) => binFold (MChoice, List.map recP ps)
          | A.POptional (ps, _) => MChoice (recGroup ps, MEmpty)
          | A.PZeroOrMore (ps, _) => MChoice (MOneOrMore (recGroup ps), MEmpty)
          | A.POneOrMore (ps, _) => MOneOrMore (recGroup ps)
          | A.PList (ps, _) => MList (recGroup ps)
          | A.PMixed (ps, _) => MInterleave (recGroup ps, MText)
          | A.PRef {name, ...} =>
              let val () = checkNCName (name, "ref", sp)
              in
                case scopeOpt of
                  SOME sc => MRef (scopedName (#grammarId sc, name), sp)
                | NONE => fail ("RNG-SIMP-REF", "<ref name=\"" ^ name ^ "\"> used outside <grammar>", sp)
              end
          | A.PParentRef {name, ...} =>
              let val () = checkNCName (name, "parentRef", sp)
              in
                case scopeOpt of
                  SOME {parentGrammarId = SOME pgid, ...} => MRef (scopedName (pgid, name), sp)
                | _ => fail ("RNG-SIMP-PREF", "<parentRef name=\"" ^ name ^ "\"> used without enclosing parent <grammar>", sp)
              end
          | A.PEmpty _ => MEmpty
          | A.PText _ => MText
          | A.PNotAllowed _ => MNotAllowed
          | A.PValue {typeName, value, inScopeNs, ...} =>
              let
                val (effLib, effTy) =
                  case typeName of
                    NONE => ("", "token")
                  | SOME ty => (dt', ty)
                val _ = checkDatatypeAndParams (effLib, effTy, [], sp)
                (* Section 4.9 / 6.2.8: default namespace for <value> QNames comes from RELAX NG ns attr! *)
                val prefOnly = List.filter (fn (NONE, _) => false | (SOME _, _) => true) inScopeNs
                val effNsBindings = if ns' = "" then prefOnly else (NONE, ns') :: prefOnly
                val () =
                  if effTy = "ENTITY" orelse effTy = "ENTITIES" orelse effTy = "NOTATION" then ()
                  else
                    (case DT.find (dtReg, effLib) of
                       SOME lib =>
                         let val vctx : DT.context = {namespaces = effNsBindings, unparsedEntities = [], notations = []}
                         in
                           case #validate lib {typeName = effTy, params = [], context = vctx} value of
                             Xsd.Ok () => ()
                           | Xsd.Err msg =>
                               fail ("RNG-SIMP-VALUE", "'" ^ value ^ "' is not a valid value of datatype '" ^ effTy ^ "': " ^ msg, sp)
                         end
                     | NONE => ())
              in
                MValue {libUri = effLib, typeName = effTy, value = value, inScopeNs = effNsBindings, span = sp}
              end
          | A.PData {typeName, params, except, inScopeNs, ...} =>
              let
                val cleanParams = checkDatatypeAndParams (dt', typeName, params, sp)
                val excOpt = Option.map recP except
              in
                MData {libUri = dt', typeName = typeName, params = cleanParams,
                       except = excOpt, inScopeNs = inScopeNs, span = sp}
              end
          | A.PExternalRef {href, ...} =>
              let
                val () =
                  if depth >= maxDepth then
                    fail ("RNG-LIMIT-INC", "Schema externalRef depth exceeded (" ^ Int.toString maxDepth ^ ")", sp)
                  else ()
                val targetUri = resolveHref (href, base', sp)
                val () =
                  if StringSet.member (visited, targetUri) then
                    fail ("RNG-SIMP-CYCLE", "Circular <externalRef> to '" ^ targetUri ^ "'", sp)
                  else ()
                val extDoc = loadExternal (cfg, targetUri, sp)
                val extBase = case #baseUri extDoc of SOME _ => #baseUri extDoc | NONE => SOME targetUri
                val extPat = #pattern extDoc
                val extNs = Option.getOpt (#ns (A.patternMeta extPat), ns')
              in
                simplifyPat (NONE, extNs, "", extBase, StringSet.add (visited, targetUri), depth + 1, extPat)
              end
          | A.PGrammar {components, ...} =>
              simplifyGrammar (Option.map #grammarId scopeOpt, ns', dt', base', visited, depth, components, sp)
        end

      val initVisited =
        case #baseUri doc of
          SOME u => StringSet.singleton u
        | NONE => StringSet.empty
      val midStart = simplifyPat (NONE, "", "", #baseUri doc, initVisited, 0, #pattern doc)
      val midDefs = !globalDefs

      (* ---- Section 4.19: Ref resolution, non-element recursion ban, DAG hoisting ---- *)

      fun checkAllRefs (p : mid_pat) : unit =
        case p of
          MRef (nm, sp) =>
            (case StringMap.find (midDefs, nm) of
               SOME _ => ()
             | NONE => fail ("RNG-SIMP-REF", "Reference to undefined pattern '" ^ nm ^ "'", sp))
        | MElement {body, ...} => checkAllRefs body
        | MAttribute {body, ...} => checkAllRefs body
        | MGroup (a, b) => (checkAllRefs a; checkAllRefs b)
        | MInterleave (a, b) => (checkAllRefs a; checkAllRefs b)
        | MChoice (a, b) => (checkAllRefs a; checkAllRefs b)
        | MOneOrMore a => checkAllRefs a
        | MList a => checkAllRefs a
        | MData {except, ...} => Option.app checkAllRefs except
        | _ => ()

      val () = checkAllRefs midStart
      val () = StringMap.app checkAllRefs midDefs

      val checkedNoCycle = ref StringSet.empty
      fun checkNonElemRecursion (visiting : StringSet.set, p : mid_pat) : unit =
        case p of
          MElement _ => ()
        | MRef (nm, sp) =>
            if StringSet.member (visiting, nm) then
              fail ("RNG-SIMP-RECUR", "Illegal recursive reference not enclosed in <element>: '" ^ nm ^ "'", sp)
            else if StringSet.member (!checkedNoCycle, nm) then ()
            else
              (case StringMap.find (midDefs, nm) of
                 SOME body =>
                   (checkNonElemRecursion (StringSet.add (visiting, nm), body);
                    checkedNoCycle := StringSet.add (!checkedNoCycle, nm))
               | NONE => ())
        | MAttribute {body, ...} => checkNonElemRecursion (visiting, body)
        | MGroup (a, b) => (checkNonElemRecursion (visiting, a); checkNonElemRecursion (visiting, b))
        | MInterleave (a, b) => (checkNonElemRecursion (visiting, a); checkNonElemRecursion (visiting, b))
        | MChoice (a, b) => (checkNonElemRecursion (visiting, a); checkNonElemRecursion (visiting, b))
        | MOneOrMore a => checkNonElemRecursion (visiting, a)
        | MList a => checkNonElemRecursion (visiting, a)
        | MData {except, ...} => Option.app (fn e => checkNonElemRecursion (visiting, e)) except
        | _ => ()

      (* Section 4.19: check non-element recursion only on definitions reachable from start! *)
      val () = checkNonElemRecursion (StringSet.empty, midStart)
      val reachableMids = ref StringSet.empty
      fun markReachMid (p : mid_pat) : unit =
        case p of
          MRef (nm, _) =>
            if StringSet.member (!reachableMids, nm) then ()
            else
              (reachableMids := StringSet.add (!reachableMids, nm);
               case StringMap.find (midDefs, nm) of
                 SOME body => markReachMid body
               | NONE => ())
        | MElement {body, ...} => markReachMid body
        | MAttribute {body, ...} => markReachMid body
        | MGroup (a, b) => (markReachMid a; markReachMid b)
        | MInterleave (a, b) => (markReachMid a; markReachMid b)
        | MChoice (a, b) => (markReachMid a; markReachMid b)
        | MOneOrMore a => markReachMid a
        | MList a => markReachMid a
        | MData {except, ...} => Option.app markReachMid except
        | _ => ()
      val () = markReachMid midStart
      val () =
        StringSet.app (fn nm =>
          case StringMap.find (midDefs, nm) of
            SOME mp => checkNonElemRecursion (StringSet.singleton nm, mp)
          | NONE => ()) (!reachableMids)

      (* Pass 1 of Section 4.19: Hoist EVERY MElement anywhere in midStart / midDefs
         into a unique elem_id BEFORE inlining non-element defs. Because checkNonElemRecursion
         already proved no cycle exists without crossing an MElement, the resulting non-element
         define graph is guaranteed acyclic! *)
      val nextElemId = ref 0
      val hoistedElems = ref (IntMap.empty : (string * NC.name_class * mid_pat * XmlPos.span option) IntMap.map)

      fun hoistElemsInMid (nameHint : string option, p : mid_pat) : mid_pat =
        case p of
          MElement {nc, body, span} =>
            let
              val eid = !nextElemId
              val () = nextElemId := eid + 1
              val () = tickNode span
              val body' = hoistElemsInMid (NONE, body)
              val nm =
                case nameHint of
                  SOME s => s
                | NONE => "e" ^ Int.toString eid
              val () = hoistedElems := IntMap.insert (!hoistedElems, eid, (nm, nc, body', span))
            in
              MRef ("#elem#" ^ Int.toString eid, span)
            end
        | MAttribute {nc, body, defaultValue, span} =>
            MAttribute {nc = nc, body = hoistElemsInMid (NONE, body), defaultValue = defaultValue, span = span}
        | MGroup (a, b) => MGroup (hoistElemsInMid (NONE, a), hoistElemsInMid (NONE, b))
        | MInterleave (a, b) => MInterleave (hoistElemsInMid (NONE, a), hoistElemsInMid (NONE, b))
        | MChoice (a, b) => MChoice (hoistElemsInMid (NONE, a), hoistElemsInMid (NONE, b))
        | MOneOrMore a => MOneOrMore (hoistElemsInMid (NONE, a))
        | MList a => MList (hoistElemsInMid (NONE, a))
        | MData {libUri, typeName, params, except, inScopeNs, span} =>
            MData {libUri = libUri, typeName = typeName, params = params,
                   except = Option.map (fn e => hoistElemsInMid (NONE, e)) except,
                   inScopeNs = inScopeNs, span = span}
        | other => other

      val midStartHoisted = hoistElemsInMid (NONE, midStart)
      val midDefsHoisted =
        StringMap.mapi (fn (nm, mp) => hoistElemsInMid (SOME nm, mp)) midDefs

      (* Pass 2 of Section 4.19: Inline all non-element defines over the guaranteed-acyclic DAG. *)
      val expandedDefCache = ref (StringMap.empty : simple_pat StringMap.map)
      val processedElems = ref (IntMap.empty : elem_def IntMap.map)

      fun inlineAcyclic (p : mid_pat) : simple_pat =
        case p of
          MEmpty => spEmpty
        | MNotAllowed => spNotAllowed
        | MText => spText
        | MRef (nm, _) =>
            if String.isPrefix "#elem#" nm then
              let val eid = valOf (Int.fromString (String.extract (nm, 6, NONE)))
              in
                ensureElemInlined eid;
                mkSp (SRef eid)
              end
            else
              (case StringMap.find (!expandedDefCache, nm) of
                 SOME cached => cached
               | NONE =>
                   let
                     val body = valOf (StringMap.find (midDefsHoisted, nm))
                     val sp = inlineAcyclic body
                     val () = expandedDefCache := StringMap.insert (!expandedDefCache, nm, sp)
                   in
                     sp
                   end)
        | MElement _ => spNotAllowed (* unreachable after Pass 1 *)
        | MAttribute {nc, body, defaultValue, span} =>
            mkSp (SAttribute {nc = nc, body = inlineAcyclic body, defaultValue = defaultValue, span = span})
        | MGroup (a, b) => mkSp (SGroup (inlineAcyclic a, inlineAcyclic b))
        | MInterleave (a, b) => mkSp (SInterleave (inlineAcyclic a, inlineAcyclic b))
        | MChoice (a, b) => mkSp (SChoice (inlineAcyclic a, inlineAcyclic b))
        | MOneOrMore a => mkSp (SOneOrMore (inlineAcyclic a))
        | MList a => mkSp (SList (inlineAcyclic a))
        | MData {libUri, typeName, params, except, inScopeNs, span} =>
            mkSp (SData {libUri = libUri, typeName = typeName, params = params,
                         except = Option.map inlineAcyclic except, inScopeNs = inScopeNs, span = span})
        | MValue {libUri, typeName, value, inScopeNs, span} =>
            mkSp (SValue {libUri = libUri, typeName = typeName, value = value, inScopeNs = inScopeNs, span = span})

      and ensureElemInlined (eid : int) : unit =
        case IntMap.find (!processedElems, eid) of
          SOME _ => ()
        | NONE =>
            let
              val (nm, nc, body, span) = valOf (IntMap.find (!hoistedElems, eid))
              val placeholder : elem_def = {id = eid, name = nm, nc = nc, body = spEmpty, span = span}
              val () = processedElems := IntMap.insert (!processedElems, eid, placeholder)
              val sbody = inlineAcyclic body
              val ed : elem_def = {id = eid, name = nm, nc = nc, body = sbody, span = span}
              val () = processedElems := IntMap.insert (!processedElems, eid, ed)
            in
              ()
            end

      val rawStart = inlineAcyclic midStartHoisted

      (* ---- Sections 4.20 & 4.21: DAG-memoized <notAllowed/> and <empty/> folding ---- *)

      val foldCache = IntTable.new 256 : simple_pat IntTable.table
      fun foldPat (p as SP (id, node) : simple_pat) : simple_pat =
        case IntTable.find (foldCache, id) of
          SOME r => r
        | NONE =>
            let
              val res =
                case node of
                  SEmpty => spEmpty
                | SNotAllowed => spNotAllowed
                | SText => spText
                | SRef _ => p
                | SAttribute {nc, body, defaultValue, span} =>
                    let val b' = foldPat body
                    in
                      case spNode b' of
                        SNotAllowed => spNotAllowed
                      | _ => mkSp (SAttribute {nc = nc, body = b', defaultValue = defaultValue, span = span})
                    end
                | SGroup (a, b) =>
                    let val x = foldPat a val y = foldPat b
                    in
                      case (spNode x, spNode y) of
                        (SNotAllowed, _) => spNotAllowed
                      | (_, SNotAllowed) => spNotAllowed
                      | (SEmpty, _) => y
                      | (_, SEmpty) => x
                      | _ => mkSp (SGroup (x, y))
                    end
                | SInterleave (a, b) =>
                    let val x = foldPat a val y = foldPat b
                    in
                      case (spNode x, spNode y) of
                        (SNotAllowed, _) => spNotAllowed
                      | (_, SNotAllowed) => spNotAllowed
                      | (SEmpty, _) => y
                      | (_, SEmpty) => x
                      | _ => mkSp (SInterleave (x, y))
                    end
                | SChoice (a, b) =>
                    let val x = foldPat a val y = foldPat b
                    in
                      case (spNode x, spNode y) of
                        (SNotAllowed, _) => y
                      | (_, SNotAllowed) => x
                      | (SEmpty, SEmpty) => spEmpty
                      | (SEmpty, _) => mkSp (SChoice (y, spEmpty))
                      | _ => if spId x = spId y then x else mkSp (SChoice (x, y))
                    end
                | SOneOrMore a =>
                    let val x = foldPat a
                    in
                      case spNode x of
                        SNotAllowed => spNotAllowed
                      | SEmpty => spEmpty
                      | _ => mkSp (SOneOrMore x)
                    end
                | SList a =>
                    let val x = foldPat a
                    in
                      case spNode x of
                        SNotAllowed => spNotAllowed
                      | _ => mkSp (SList x)
                    end
                | SData {libUri, typeName, params, except, inScopeNs, span} =>
                    let
                      val exc' =
                        case Option.map foldPat except of
                          SOME (SP (_, SNotAllowed)) => NONE
                        | other => other
                    in
                      mkSp (SData {libUri = libUri, typeName = typeName, params = params,
                                   except = exc', inScopeNs = inScopeNs, span = span})
                    end
                | SValue _ => p
              val () = IntTable.insert (foldCache, id, res)
            in
              res
            end

      val foldedStart = foldPat rawStart
      val foldedElems =
        IntMap.map (fn ed =>
          {id = #id ed, name = #name ed, nc = #nc ed,
           body = foldPat (#body ed), span = #span ed}) (!processedElems)

      (* Prune unreachable element definitions using DAG-visited set *)
      val reachableElems = ref IntSet.empty
      val visitedPats = IntTable.new 256 : unit IntTable.table
      fun markReach (SP (id, node) : simple_pat) : unit =
        if isSome (IntTable.find (visitedPats, id)) then ()
        else
          (IntTable.insert (visitedPats, id, ());
           case node of
             SRef eid =>
               if IntSet.member (!reachableElems, eid) then ()
               else
                 (reachableElems := IntSet.add (!reachableElems, eid);
                  case IntMap.find (foldedElems, eid) of
                    SOME ed => markReach (#body ed)
                  | NONE => ())
           | SAttribute {body, ...} => markReach body
           | SGroup (a, b) => (markReach a; markReach b)
           | SInterleave (a, b) => (markReach a; markReach b)
           | SChoice (a, b) => (markReach a; markReach b)
           | SOneOrMore a => markReach a
           | SList a => markReach a
           | SData {except, ...} => Option.app markReach except
           | _ => ())

      val () = markReach foldedStart

      val oldToNew = IntTable.new 64 : int IntTable.table
      val orderedOld = IntSet.toList (!reachableElems)
      val () =
        let
          fun assign ([], _) = ()
            | assign (oldId :: rest, idx) =
                (IntTable.insert (oldToNew, oldId, idx); assign (rest, idx + 1))
        in
          assign (orderedOld, 0)
        end

      val remapCache = IntTable.new 256 : simple_pat IntTable.table
      fun remapPat (p as SP (id, node) : simple_pat) : simple_pat =
        case IntTable.find (remapCache, id) of
          SOME r => r
        | NONE =>
            let
              val res =
                case node of
                  SRef oldId => mkSp (SRef (valOf (IntTable.find (oldToNew, oldId))))
                | SAttribute {nc, body, defaultValue, span} =>
                    mkSp (SAttribute {nc = nc, body = remapPat body, defaultValue = defaultValue, span = span})
                | SGroup (a, b) => mkSp (SGroup (remapPat a, remapPat b))
                | SInterleave (a, b) => mkSp (SInterleave (remapPat a, remapPat b))
                | SChoice (a, b) => mkSp (SChoice (remapPat a, remapPat b))
                | SOneOrMore a => mkSp (SOneOrMore (remapPat a))
                | SList a => mkSp (SList (remapPat a))
                | SData {libUri, typeName, params, except, inScopeNs, span} =>
                    mkSp (SData {libUri = libUri, typeName = typeName, params = params,
                                 except = Option.map remapPat except, inScopeNs = inScopeNs, span = span})
                | _ => p
              val () = IntTable.insert (remapCache, id, res)
            in
              res
            end

      val finalStart = remapPat foldedStart
      val finalDefs =
        Vector.fromList (List.map (fn oldId =>
          let
            val ed = valOf (IntMap.find (foldedElems, oldId))
            val newId = valOf (IntTable.find (oldToNew, oldId))
          in
            {id = newId, name = #name ed, nc = #nc ed, body = remapPat (#body ed), span = #span ed}
          end) orderedOld)

      (* ---- Section 7.1: Prohibited paths (DAG-memoized by (patId, ctxBits)) ---- *)

      (* Pack 6 booleans into 6-bit mask:
         bit 0: inStart
         bit 1: inAttr
         bit 2: inList
         bit 3: inDataExcept
         bit 4: inOneOrMore
         bit 5: inOneOrMoreGroupOrInterleave *)
      fun hasBit (mask : int, bit : int) : bool =
        Word.andb (Word.fromInt mask, Word.<< (0w1, Word.fromInt bit)) <> 0w0
      fun setBit (mask : int, bit : int) : int =
        Word.toInt (Word.orb (Word.fromInt mask, Word.<< (0w1, Word.fromInt bit)))

      val pathSeen = IntTable.new 512 : unit IntTable.table
      fun checkPaths (mask : int, SP (id, node) : simple_pat) : unit =
        let
          val key = id * 64 + mask
        in
          if isSome (IntTable.find (pathSeen, key)) then ()
          else
            (IntTable.insert (pathSeen, key, ());
             let
               val inStart = hasBit (mask, 0)
               val inAttr = hasBit (mask, 1)
               val inList = hasBit (mask, 2)
               val inDataExcept = hasBit (mask, 3)
               val inOneOrMore = hasBit (mask, 4)
               val inOomGI = hasBit (mask, 5)
             in
               case node of
                 SEmpty =>
                   if inStart then fail ("RNG-SEC7.1", "Prohibited path start//empty", NONE)
                   else if inDataExcept then fail ("RNG-SEC7.1", "Prohibited path data/except//empty", NONE)
                   else ()
               | SNotAllowed => ()
               | SText =>
                   if inStart then fail ("RNG-SEC7.1", "Prohibited path start//text", NONE)
                   else if inList then fail ("RNG-SEC7.1", "Prohibited path list//text", NONE)
                   else if inDataExcept then fail ("RNG-SEC7.1", "Prohibited path data/except//text", NONE)
                   else ()
               | SRef _ =>
                   if inAttr then fail ("RNG-SEC7.1", "Prohibited path attribute//element", NONE)
                   else if inList then fail ("RNG-SEC7.1", "Prohibited path list//element", NONE)
                   else if inDataExcept then fail ("RNG-SEC7.1", "Prohibited path data/except//element", NONE)
                   else ()
               | SAttribute {nc, body, span, ...} =>
                   let
                     val () =
                       if inStart then fail ("RNG-SEC7.1", "Prohibited path start//attribute", span)
                       else if inAttr then fail ("RNG-SEC7.1", "Prohibited path attribute//attribute", span)
                       else if inList then fail ("RNG-SEC7.1", "Prohibited path list//attribute", span)
                       else if inDataExcept then fail ("RNG-SEC7.1", "Prohibited path data/except//attribute", span)
                       else if inOomGI then
                         fail ("RNG-SEC7.1", "Prohibited path oneOrMore//(group|interleave)//attribute", span)
                       else ()
                     val () = checkForbiddenAttrName (nc, span)
                     val () =
                       if hasAnyOrNsName nc andalso not inOneOrMore then
                         fail ("RNG-SEC7.3", "Attribute using <anyName> or <nsName> must be inside <oneOrMore>", span)
                       else ()
                   in
                     checkPaths (2, body) (* inAttr = true only *)
                   end
               | SGroup (a, b) =>
                   let
                     val () =
                       if inStart then fail ("RNG-SEC7.1", "Prohibited path start//group", NONE)
                       else if inDataExcept then fail ("RNG-SEC7.1", "Prohibited path data/except//group", NONE)
                       else ()
                     val mask' = if inOneOrMore then setBit (mask, 5) else mask
                   in
                     checkPaths (mask', a); checkPaths (mask', b)
                   end
               | SInterleave (a, b) =>
                   let
                     val () =
                       if inStart then fail ("RNG-SEC7.1", "Prohibited path start//interleave", NONE)
                       else if inList then fail ("RNG-SEC7.1", "Prohibited path list//interleave", NONE)
                       else if inDataExcept then fail ("RNG-SEC7.1", "Prohibited path data/except//interleave", NONE)
                       else ()
                     val mask' = if inOneOrMore then setBit (mask, 5) else mask
                   in
                     checkPaths (mask', a); checkPaths (mask', b)
                   end
               | SChoice (a, b) => (checkPaths (mask, a); checkPaths (mask, b))
               | SOneOrMore a =>
                   let
                     val () =
                       if inStart then fail ("RNG-SEC7.1", "Prohibited path start//oneOrMore", NONE)
                       else if inDataExcept then fail ("RNG-SEC7.1", "Prohibited path data/except//oneOrMore", NONE)
                       else ()
                     val mask' = setBit (mask, 4)
                   in
                     checkPaths (mask', a)
                   end
               | SList a =>
                   let
                     val () =
                       if inStart then fail ("RNG-SEC7.1", "Prohibited path start//list", NONE)
                       else if inList then fail ("RNG-SEC7.1", "Prohibited path list//list", NONE)
                       else if inDataExcept then fail ("RNG-SEC7.1", "Prohibited path data/except//list", NONE)
                       else ()
                     val mask' = if inAttr then 6 else 4 (* inList = true, keep inAttr *)
                   in
                     checkPaths (mask', a)
                   end
               | SData {except, span, ...} =>
                   let
                     val () =
                       if inStart then fail ("RNG-SEC7.1", "Prohibited path start//data", span)
                       else ()
                   in
                     Option.app (fn e => checkPaths (8, e)) except (* inDataExcept = true *)
                   end
               | SValue {span, ...} =>
                   if inStart then fail ("RNG-SEC7.1", "Prohibited path start//value", span)
                   else ()
             end)
        end

      val () = checkPaths (1, finalStart)
      val () = Vector.app (fn ed => checkPaths (0, #body ed)) finalDefs

      (* ---- Section 7.2: contentType (DAG-memoized) ---- *)

      datatype content_type = CtEmpty | CtComplex | CtSimple

      fun ctMax (CtSimple, _) = CtSimple
        | ctMax (_, CtSimple) = CtSimple
        | ctMax (CtComplex, _) = CtComplex
        | ctMax (_, CtComplex) = CtComplex
        | ctMax (CtEmpty, CtEmpty) = CtEmpty

      fun ctGroupable (CtEmpty, x) = SOME x
        | ctGroupable (x, CtEmpty) = SOME x
        | ctGroupable (CtComplex, CtComplex) = SOME CtComplex
        | ctGroupable _ = NONE

      val ctCache = IntTable.new 256 : content_type IntTable.table
      fun checkContentType (SP (id, node) : simple_pat) : content_type =
        case IntTable.find (ctCache, id) of
          SOME r => r
        | NONE =>
            let
              val res =
                case node of
                  SEmpty => CtEmpty
                | SNotAllowed => CtEmpty
                | SAttribute {body, ...} => (ignore (checkContentType body); CtEmpty)
                | SRef _ => CtComplex
                | SText => CtComplex
                | SData _ => CtSimple
                | SValue _ => CtSimple
                | SList _ => CtSimple
                | SChoice (a, b) => ctMax (checkContentType a, checkContentType b)
                | SGroup (a, b) =>
                    let val ca = checkContentType a val cb = checkContentType b
                    in
                      case ctGroupable (ca, cb) of
                        SOME c => c
                      | NONE => fail ("RNG-SEC7.2", "Invalid string sequence: cannot combine simple content with non-empty content in <group>", NONE)
                    end
                | SInterleave (a, b) =>
                    let val ca = checkContentType a val cb = checkContentType b
                    in
                      case ctGroupable (ca, cb) of
                        SOME c => c
                      | NONE => fail ("RNG-SEC7.2", "Invalid string sequence: cannot combine simple content with non-empty content in <interleave>", NONE)
                    end
                | SOneOrMore a =>
                    let val ca = checkContentType a
                    in
                      case ctGroupable (ca, ca) of
                        SOME c => c
                      | NONE => fail ("RNG-SEC7.2", "Invalid string sequence: <oneOrMore> cannot repeat simple content outside <list>", NONE)
                    end
              val () = IntTable.insert (ctCache, id, res)
            in
              res
            end

      val () = Vector.app (fn ed => ignore (checkContentType (#body ed))) finalDefs

      (* ---- Section 7.3 & 7.4: Fast Name-Set + Wildcard Overlap Checking (DAG-memoized) ---- *)

      (* Represent a union of name classes as a fast finite set of "uri\000local" keys
         PLUS an optional wildcard NC.name_class for any NcAnyName / NcNsName! *)
      type nc_set = {
        finite : StringSet.set,
        wild : NC.name_class option
      }

      val emptyNcSet : nc_set = {finite = StringSet.empty, wild = NONE}

      fun nameKey (u : string, l : string) : string = u ^ "\000" ^ l

      fun splitKey (k : string) : {uri : string, localName : string} =
        let
          val n = size k
          fun findNul i = if i >= n orelse String.sub (k, i) = #"\000" then i else findNul (i + 1)
          val p = findNul 0
        in
          {uri = String.substring (k, 0, p), localName = String.extract (k, p + 1, NONE)}
        end

      fun optNcUnion (NONE, y) = y
        | optNcUnion (x, NONE) = x
        | optNcUnion (SOME a, SOME b) = SOME (NC.NcChoice (a, b))

      fun ncToSet (nc : NC.name_class) : nc_set =
        case nc of
          NC.NcName {uri, localName} => {finite = StringSet.singleton (nameKey (uri, localName)), wild = NONE}
        | NC.NcChoice (a, b) =>
            let val sa = ncToSet a val sb = ncToSet b
            in {finite = StringSet.union (#finite sa, #finite sb), wild = optNcUnion (#wild sa, #wild sb)} end
        | wild => {finite = StringSet.empty, wild = SOME wild}

      fun ncSetUnion (a : nc_set, b : nc_set) : nc_set =
        {
          finite = StringSet.union (#finite a, #finite b),
          wild = optNcUnion (#wild a, #wild b)
        }

      fun finiteIntersects (a : StringSet.set, b : StringSet.set) : bool =
        not (StringSet.isEmpty a) andalso not (StringSet.isEmpty b)
        andalso not (StringSet.isEmpty (StringSet.intersection (a, b)))

      fun finiteMatchesWild (s : StringSet.set, w : NC.name_class) : bool =
        List.exists (fn k => NC.contains (w, splitKey k)) (StringSet.toList s)

      fun ncSetOverlap (a : nc_set, b : nc_set) : bool =
        finiteIntersects (#finite a, #finite b)
        orelse (case #wild b of SOME wb => finiteMatchesWild (#finite a, wb) | NONE => false)
        orelse (case #wild a of SOME wa => finiteMatchesWild (#finite b, wa) | NONE => false)
        orelse (case (#wild a, #wild b) of (SOME wa, SOME wb) => NC.overlap (wa, wb) | _ => false)

      type content_summary = {
        attrs : nc_set,
        elems : nc_set,
        hasText : bool
      }

      val emptySummary : content_summary = {attrs = emptyNcSet, elems = emptyNcSet, hasText = false}

      val elemNcSets = Vector.map (fn ed => ncToSet (#nc ed)) finalDefs
      val ovCache = IntTable.new 256 : content_summary IntTable.table

      fun checkOverlaps (SP (id, node) : simple_pat) : content_summary =
        case IntTable.find (ovCache, id) of
          SOME r => r
        | NONE =>
            let
              val res =
                case node of
                  SEmpty => emptySummary
                | SNotAllowed => emptySummary
                | SText => {attrs = emptyNcSet, elems = emptyNcSet, hasText = true}
                | SRef eid => {attrs = emptyNcSet, elems = Vector.sub (elemNcSets, eid), hasText = false}
                | SAttribute {nc, ...} => {attrs = ncToSet nc, elems = emptyNcSet, hasText = false}
                | SChoice (a, b) =>
                    let val sa = checkOverlaps a val sb = checkOverlaps b
                    in
                      {
                        attrs = ncSetUnion (#attrs sa, #attrs sb),
                        elems = ncSetUnion (#elems sa, #elems sb),
                        hasText = #hasText sa orelse #hasText sb
                      }
                    end
                | SGroup (a, b) =>
                    let
                      val sa = checkOverlaps a
                      val sb = checkOverlaps b
                      val () =
                        if ncSetOverlap (#attrs sa, #attrs sb) then
                          fail ("RNG-SEC7.3", "Duplicate or overlapping attribute name classes in <group>", NONE)
                        else ()
                    in
                      {
                        attrs = ncSetUnion (#attrs sa, #attrs sb),
                        elems = ncSetUnion (#elems sa, #elems sb),
                        hasText = #hasText sa orelse #hasText sb
                      }
                    end
                | SInterleave (a, b) =>
                    let
                      val sa = checkOverlaps a
                      val sb = checkOverlaps b
                      val () =
                        if ncSetOverlap (#attrs sa, #attrs sb) then
                          fail ("RNG-SEC7.3", "Duplicate or overlapping attribute name classes in <interleave>", NONE)
                        else if ncSetOverlap (#elems sa, #elems sb) then
                          fail ("RNG-SEC7.4", "Overlapping element name classes in <interleave>", NONE)
                        else if #hasText sa andalso #hasText sb then
                          fail ("RNG-SEC7.4", "Both branches of <interleave> contain <text/>", NONE)
                        else ()
                    in
                      {
                        attrs = ncSetUnion (#attrs sa, #attrs sb),
                        elems = ncSetUnion (#elems sa, #elems sb),
                        hasText = #hasText sa orelse #hasText sb
                      }
                    end
                | SOneOrMore a => checkOverlaps a
                | SList _ => emptySummary
                | SData _ => emptySummary
                | SValue _ => emptySummary
              val () = IntTable.insert (ovCache, id, res)
            in
              res
            end

      val () = Vector.app (fn ed => ignore (checkOverlaps (#body ed))) finalDefs
    in
      {start = finalStart, defs = finalDefs}
    end

  (* ---- Serialize section 4.22 simplified normal form to Xml.document ---- *)

  fun rngQ (loc : string) : XmlName.qname =
    {uri = SOME A.rngNamespace, localName = loc, prefix = NONE}

  fun attr (k : string, v : string) : Xml.attribute =
    {name = {uri = NONE, localName = k, prefix = NONE}, value = v, attrType = XmlDtd.CData, specified = true}

  fun mkEl (loc : string, attrs : Xml.attribute list, ch : Xml.node list) : Xml.element =
    {name = rngQ loc, namespaces = [], attributes = attrs, children = ch}

  fun ncToXml (nc : NC.name_class) : Xml.element =
    case nc of
      NC.NcAnyName => mkEl ("anyName", [], [])
    | NC.NcAnyNameExcept exc => mkEl ("anyName", [], [Xml.Element (mkEl ("except", [], [Xml.Element (ncToXml exc)]))])
    | NC.NcNsName ns => mkEl ("nsName", [attr ("ns", ns)], [])
    | NC.NcNsNameExcept (ns, exc) => mkEl ("nsName", [attr ("ns", ns)], [Xml.Element (mkEl ("except", [], [Xml.Element (ncToXml exc)]))])
    | NC.NcName {uri, localName} => mkEl ("name", [attr ("ns", uri)], [Xml.Text localName])
    | NC.NcChoice (a, b) => mkEl ("choice", [], [Xml.Element (ncToXml a), Xml.Element (ncToXml b)])

  fun simpleToXml (defs : elem_def vector) (SP (_, node) : simple_pat) : Xml.element =
    case node of
      SEmpty => mkEl ("empty", [], [])
    | SNotAllowed => mkEl ("notAllowed", [], [])
    | SText => mkEl ("text", [], [])
    | SRef eid => mkEl ("ref", [attr ("name", #name (Vector.sub (defs, eid)))], [])
    | SAttribute {nc, body, ...} =>
        mkEl ("attribute", [], [Xml.Element (ncToXml nc), Xml.Element (simpleToXml defs body)])
    | SGroup (a, b) => mkEl ("group", [], [Xml.Element (simpleToXml defs a), Xml.Element (simpleToXml defs b)])
    | SInterleave (a, b) => mkEl ("interleave", [], [Xml.Element (simpleToXml defs a), Xml.Element (simpleToXml defs b)])
    | SChoice (a, b) => mkEl ("choice", [], [Xml.Element (simpleToXml defs a), Xml.Element (simpleToXml defs b)])
    | SOneOrMore a => mkEl ("oneOrMore", [], [Xml.Element (simpleToXml defs a)])
    | SList a => mkEl ("list", [], [Xml.Element (simpleToXml defs a)])
    | SData {libUri, typeName, params, except, ...} =>
        let
          val pEls = List.map (fn (k, v) =>
            Xml.Element (mkEl ("param", [attr ("name", k)], if v = "" then [] else [Xml.Text v]))) params
          val eEls =
            case except of
              NONE => []
            | SOME e => [Xml.Element (mkEl ("except", [], [Xml.Element (simpleToXml defs e)]))]
        in
          mkEl ("data", [attr ("type", typeName), attr ("datatypeLibrary", libUri)], pEls @ eEls)
        end
    | SValue {libUri, typeName, value, ...} =>
        mkEl ("value", [attr ("type", typeName), attr ("datatypeLibrary", libUri)],
          if value = "" then [] else [Xml.Text value])

  fun toSimplifiedXml ({start, defs} : simple_grammar) : Xml.document =
    let
      val startEl = Xml.Element (mkEl ("start", [], [Xml.Element (simpleToXml defs start)]))
      val defEls =
        Vector.foldr (fn (ed, acc) =>
          let
            val elemEl = mkEl ("element", [], [Xml.Element (ncToXml (#nc ed)), Xml.Element (simpleToXml defs (#body ed))])
            val defEl = mkEl ("define", [attr ("name", #name ed)], [Xml.Element elemEl])
          in
            Xml.Element defEl :: acc
          end) [] defs
      val root : Xml.element = {
        name = rngQ "grammar",
        namespaces = [{prefix = NONE, uri = A.rngNamespace}],
        attributes = [],
        children = startEl :: defEls
      }
    in
      {
        version = XmlName.V1_0,
        encoding = SOME "UTF-8",
        standalone = NONE,
        baseUri = NONE,
        prolog = [],
        doctype = NONE,
        root = root,
        epilog = []
      }
    end
end
