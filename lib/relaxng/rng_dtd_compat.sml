(* OASIS RELAX NG DTD Compatibility 1.0 static compatibility checker and
   Infoset default-attribute augmenter (docs/plans/lib/relaxng.md, M6).

   Implements: RNG_DTD_COMPAT *)
structure RngDtdCompat :> RNG_DTD_COMPAT =
struct
  structure A = RngAst
  structure NC = RngNameClass
  structure DT = RngDatatype
  structure S = RngSimplify

  type default_attr = {
    elemUri : string,
    elemLocal : string,
    attrUri : string,
    attrLocal : string,
    value : string
  }

  type compat_info = {
    defaults : default_attr list,
    defaultsByElem : default_attr list StringMap.map,
    idKinds : DT.id_kind StringMap.map
  }

  val empty : compat_info = {
    defaults = [],
    defaultsByElem = StringMap.empty,
    idKinds = StringMap.empty
  }

  fun elemKey (u : string, l : string) : string = u ^ "\000" ^ l
  fun pairKey (eu : string, el : string, au : string, al : string) : string =
    eu ^ "\000" ^ el ^ "\001" ^ au ^ "\000" ^ al

  (* Extract finite list of explicit names from a name class, or NONE if it contains wildcards. *)
  fun finiteNames (nc : NC.name_class) : {uri : string, localName : string} list option =
    case nc of
      NC.NcName q => SOME [q]
    | NC.NcChoice (a, b) =>
        (case (finiteNames a, finiteNames b) of
           (SOME xs, SOME ys) => SOME (xs @ ys)
         | _ => NONE)
    | _ => NONE

  fun dtIdKind (reg : DT.registry, libUri : string, tyName : string) : DT.id_kind =
    case DT.find (reg, libUri) of
      SOME lib => #idKindOf lib tyName
    | NONE => DT.IdNone

  fun isXmlWs (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun isAllWs (s : string) : bool =
    let
      val n = size s
      fun loop i = i >= n orelse (isXmlWs (String.sub (s, i)) andalso loop (i + 1))
    in loop 0 end

  fun isSpNullable (p : S.simple_pat) : bool =
    let
      val memo = IntTable.new 32 : bool IntTable.table
      fun go (pat : S.simple_pat) : bool =
        let val id = S.spId pat
        in
          case IntTable.find (memo, id) of
            SOME b => b
          | NONE =>
              let
                val res =
                  case S.spNode pat of
                    S.SEmpty => true
                  | S.SText => true
                  | S.SChoice (a, b) => go a orelse go b
                  | S.SGroup (a, b) => go a andalso go b
                  | S.SInterleave (a, b) => go a andalso go b
                  | S.SOneOrMore a => go a
                  | _ => false
              in
                IntTable.insert (memo, id, res);
                res
              end
        end
    in
      go p
    end

  fun splitTokensBounded (s : string, maxToks : int) : string list option =
    let
      val n = size s
      fun loop (i, cnt, acc) =
        if i >= n then SOME (List.rev acc)
        else if isXmlWs (String.sub (s, i)) then loop (i + 1, cnt, acc)
        else if cnt >= maxToks then NONE
        else
          let
            fun toEnd j = if j < n andalso not (isXmlWs (String.sub (s, j))) then toEnd (j + 1) else j
            val j = toEnd (i + 1)
          in
            loop (j, cnt + 1, String.substring (s, i, j - i) :: acc)
          end
    in
      loop (0, 0, [])
    end

  (* Exact matcher verifying a static `a:defaultValue` string is valid against an
     attribute's body pattern, using a linear-time Thompson NFA for <list>. *)
  fun valueMatchesSimple (reg : DT.registry, p : S.simple_pat, v : string) : bool =
    let
      fun matchListNfa (inner : S.simple_pat, str : string) : bool =
        case splitTokensBounded (str, 100000) of
          NONE => false
        | SOME toks =>
            let
              val maxNfaStates = 10000
              val eps = DynArray.new (32, [] : int list)
              val trans = DynArray.new (32, [] : (S.simple_pat * int) list)
              val overflow = ref false
              fun newState () : int =
                let val id = DynArray.length eps
                in
                  if id >= maxNfaStates then (overflow := true; 0)
                  else (DynArray.push (eps, []); DynArray.push (trans, []); id)
                end
              fun addEps (u : int, w : int) =
                if !overflow then ()
                else DynArray.update (eps, u, w :: DynArray.sub (eps, u))
              fun addTrans (u : int, pat : S.simple_pat, w : int) =
                if !overflow then ()
                else DynArray.update (trans, u, (pat, w) :: DynArray.sub (trans, u))
              fun build (pat : S.simple_pat) : int * int =
                if !overflow then (0, 0)
                else
                  case S.spNode pat of
                    S.SEmpty =>
                      let val s = newState ()
                          val t = newState ()
                      in addEps (s, t); (s, t) end
                  | S.SNotAllowed =>
                      let val s = newState ()
                          val t = newState ()
                      in (s, t) end
                  | S.SData _ =>
                      let val s = newState ()
                          val t = newState ()
                      in addTrans (s, pat, t); (s, t) end
                  | S.SValue _ =>
                      let val s = newState ()
                          val t = newState ()
                      in addTrans (s, pat, t); (s, t) end
                  | S.SChoice (a, b) =>
                      let val s = newState ()
                          val t = newState ()
                          val (sa, ta) = build a
                          val (sb, tb) = build b
                      in
                        addEps (s, sa); addEps (s, sb);
                        addEps (ta, t); addEps (tb, t);
                        (s, t)
                      end
                  | S.SGroup (a, b) =>
                      let val (sa, ta) = build a
                          val (sb, tb) = build b
                      in
                        addEps (ta, sb);
                        (sa, tb)
                      end
                  | S.SOneOrMore a =>
                      let val (sa, ta) = build a
                      in
                        addEps (ta, sa);
                        (sa, ta)
                      end
                  | _ =>
                      let val s = newState ()
                          val t = newState ()
                      in (s, t) end
              val (startSt, acceptSt) = build inner
            in
              if !overflow then false
              else
                let
                  val numStates = DynArray.length eps
                  fun epsClosure (seeds : int list) : int list =
                    let
                      val vis = Array.array (numStates, false)
                      fun dfs ([], acc) = acc
                        | dfs (u :: rest, acc) =
                            if Array.sub (vis, u) then dfs (rest, acc)
                            else
                              (Array.update (vis, u, true);
                               dfs (DynArray.sub (eps, u) @ rest, u :: acc))
                    in
                      dfs (seeds, [])
                    end
                  fun stepTok (cur : int list, tok : string) : int list =
                    let
                      val nextSeeds =
                        List.foldl (fn (u, acc) =>
                          List.foldl (fn ((pat, dst), a2) =>
                            if valueMatchesSimple (reg, pat, tok) then dst :: a2 else a2)
                            acc (DynArray.sub (trans, u))) [] cur
                    in
                      if null nextSeeds then [] else epsClosure nextSeeds
                    end
                  fun run (cur : int list, []) =
                        List.exists (fn u => u = acceptSt) cur
                    | run ([], _) = false
                    | run (cur, tok :: rest) =
                        run (stepTok (cur, tok), rest)
                in
                  run (epsClosure [startSt], toks)
                end
            end
    in
      case S.spNode p of
        S.SEmpty => isAllWs v
      | S.SNotAllowed => false
      | S.SText => true
      | S.SChoice (a, b) => valueMatchesSimple (reg, a, v) orelse valueMatchesSimple (reg, b, v)
      | S.SGroup (a, b) =>
          (isSpNullable a andalso valueMatchesSimple (reg, b, v))
          orelse (isSpNullable b andalso valueMatchesSimple (reg, a, v))
      | S.SInterleave (a, b) =>
          (isSpNullable a andalso valueMatchesSimple (reg, b, v))
          orelse (isSpNullable b andalso valueMatchesSimple (reg, a, v))
      | S.SOneOrMore a => valueMatchesSimple (reg, a, v)
      | S.SData {libUri, typeName, params, except, inScopeNs, ...} =>
          (case DT.find (reg, libUri) of
             NONE => false
           | SOME lib =>
               let
                 val ctx : DT.context = {namespaces = inScopeNs, unparsedEntities = [], notations = []}
                 val ok =
                   case #validate lib {typeName = typeName, params = params, context = ctx} v of
                     Xsd.Ok () => true
                   | Xsd.Err _ => false
                 val excluded =
                   case except of
                     NONE => false
                   | SOME ep => valueMatchesSimple (reg, ep, v)
               in
                 ok andalso not excluded
               end)
      | S.SValue {libUri, typeName, value, inScopeNs, ...} =>
          (case DT.find (reg, libUri) of
             NONE => false
           | SOME lib =>
               let val ctx : DT.context = {namespaces = inScopeNs, unparsedEntities = [], notations = []}
               in #valueEqual lib {typeName = typeName, context1 = ctx, value1 = value, context2 = ctx, value2 = v} end)
      | S.SList inner => matchListNfa (inner, v)
      | _ => false
    end

  (* Inspect an attribute's body for DTD-Compatibility ID-type per section 4. *)
  fun inspectAttrIdKind (reg : DT.registry, p : S.simple_pat, errs : string list ref) : DT.id_kind =
    let
      fun findNonNull (pat : S.simple_pat, isDirectChild : bool) : DT.id_kind =
        case S.spNode pat of
          S.SData {libUri, typeName, except, ...} =>
            let
              val k = dtIdKind (reg, libUri, typeName)
              val () =
                if k <> DT.IdNone andalso not isDirectChild then
                  errs := "A <data> pattern with non-null ID-type must occur directly as the child of <attribute>" :: !errs
                else ()
              val () =
                case except of
                  SOME ep => ignore (findNonNull (ep, false))
                | NONE => ()
            in k end
        | S.SValue {libUri, typeName, ...} =>
            let
              val k = dtIdKind (reg, libUri, typeName)
              val () =
                if k <> DT.IdNone andalso not isDirectChild then
                  errs := "A <value> pattern with non-null ID-type must occur directly as the child of <attribute>" :: !errs
                else ()
            in k end
        | S.SChoice (a, b) =>
            let
              val ka = findNonNull (a, false)
              val kb = findNonNull (b, false)
            in
              if ka <> DT.IdNone orelse kb <> DT.IdNone then
                (errs := "ID-typed <data>/<value> cannot be combined inside <choice>" :: !errs; ka)
              else DT.IdNone
            end
        | S.SGroup (a, b) => (ignore (findNonNull (a, false)); ignore (findNonNull (b, false)); DT.IdNone)
        | S.SInterleave (a, b) => (ignore (findNonNull (a, false)); ignore (findNonNull (b, false)); DT.IdNone)
        | S.SOneOrMore a => (ignore (findNonNull (a, false)); DT.IdNone)
        | S.SList a => (ignore (findNonNull (a, false)); DT.IdNone)
        | _ => DT.IdNone
    in
      findNonNull (p, true)
    end

  (* Internal entry point operating directly on an already-simplified grammar (avoids double simplify!). *)
  fun checkSimplified (reg : DT.registry, {start, defs} : S.simple_grammar) : (compat_info, string list) Xsd.result =
    let
      val errs = ref ([] : string list)
      val defMap = ref (StringMap.empty : default_attr StringMap.map)
      val idMap = ref (StringMap.empty : DT.id_kind StringMap.map)
      (* Track all element definitions with their attributes (to catch competing elements
         that omit a defaulted attribute or declare conflicting defaultValue / ID-type). *)
      val allAttrDefs = ref ([] : (NC.name_class * NC.name_class * string option * DT.id_kind) list)
      val allElemDefs = ref ([] : (NC.name_class * (NC.name_class * string option * DT.id_kind) list) list)

      fun checkElemBody (elemNc : NC.name_class, body : S.simple_pat) : unit =
        let
          val seen = IntTable.new 64 : unit IntTable.table
          val elemAttrsRev = ref ([] : (NC.name_class * string option * DT.id_kind) list)
          fun walk (p : S.simple_pat) : unit =
            let val id = S.spId p
            in
              if isSome (IntTable.find (seen, id)) then ()
              else
                (IntTable.insert (seen, id, ());
                 case S.spNode p of
                   S.SData {libUri, typeName, except, ...} =>
                     let
                       val k = dtIdKind (reg, libUri, typeName)
                       val () =
                         if k <> DT.IdNone then
                           errs := "A <data> pattern with non-null ID-type must occur as the child of an <attribute> pattern" :: !errs
                         else ()
                     in Option.app walk except end
                 | S.SValue {libUri, typeName, ...} =>
                     let val k = dtIdKind (reg, libUri, typeName)
                     in
                       if k <> DT.IdNone then
                         errs := "A <value> pattern with non-null ID-type must occur as the child of an <attribute> pattern" :: !errs
                       else ()
                     end
                 | S.SAttribute {nc = attrNc, body = abody, defaultValue, ...} =>
                     let
                       val ik = inspectAttrIdKind (reg, abody, errs)
                       val () = allAttrDefs := (elemNc, attrNc, defaultValue, ik) :: !allAttrDefs
                       val () = elemAttrsRev := (attrNc, defaultValue, ik) :: !elemAttrsRev
                       (* Check a:defaultValue rules (section 3) *)
                       val () =
                         case defaultValue of
                           NONE => ()
                         | SOME dv =>
                             let
                               val () =
                                 if not (valueMatchesSimple (reg, abody, dv)) then
                                   errs := ("a:defaultValue '" ^ dv ^ "' is not valid for attribute " ^ NC.format attrNc) :: !errs
                                 else ()
                             in
                               case (finiteNames elemNc, attrNc) of
                                 (SOME eNames, NC.NcName {uri = au, localName = al}) =>
                                   List.app (fn {uri = eu, localName = el} =>
                                     let
                                       val pk = pairKey (eu, el, au, al)
                                       val entry : default_attr = {
                                         elemUri = eu, elemLocal = el,
                                         attrUri = au, attrLocal = al,
                                         value = dv
                                       }
                                     in
                                       case StringMap.find (!defMap, pk) of
                                         NONE => defMap := StringMap.insert (!defMap, pk, entry)
                                       | SOME prev =>
                                           if #value prev = dv then ()
                                           else errs := ("Conflicting a:defaultValue for @" ^ al ^ " on <" ^ el ^ ">") :: !errs
                                     end) eNames
                               | (NONE, _) =>
                                   errs := "a:defaultValue requires enclosing <element> to have a simple name class" :: !errs
                               | (_, _) =>
                                   errs := "a:defaultValue requires <attribute> to have a single <name>" :: !errs
                             end
                       (* Check ID/IDREF/IDREFS rules (section 4) *)
                       val () =
                         if ik <> DT.IdNone then
                           case (finiteNames elemNc, finiteNames attrNc) of
                             (SOME eNames, SOME aNames) =>
                               List.app (fn {uri = eu, localName = el} =>
                                 List.app (fn {uri = au, localName = al} =>
                                   let val pk = pairKey (eu, el, au, al)
                                   in
                                     case StringMap.find (!idMap, pk) of
                                       NONE => idMap := StringMap.insert (!idMap, pk, ik)
                                     | SOME prev =>
                                         if prev = ik then ()
                                         else errs := ("Conflicting ID-type for @" ^ al ^ " on <" ^ el ^ ">") :: !errs
                                   end) aNames) eNames
                           | _ =>
                               errs := "ID/IDREF/IDREFS attribute and enclosing element must have simple name classes" :: !errs
                         else ()
                     in
                       ()
                     end
                 | S.SGroup (a, b) => (walk a; walk b)
                 | S.SInterleave (a, b) => (walk a; walk b)
                 | S.SChoice (a, b) => (walk a; walk b)
                 | S.SOneOrMore a => walk a
                 | S.SList a => walk a
                 | _ => ())
            end
        in
          walk body;
          allElemDefs := (elemNc, List.rev (!elemAttrsRev)) :: !allElemDefs
        end

      val () = Vector.app (fn ed => checkElemBody (#nc ed, #body ed)) defs
      val () = ignore start

      (* Check consistency against competing element definitions for every declared defaultValue / ID-type *)
      val () =
        StringMap.appi (fn (_, da : default_attr) =>
          let
            val eq = {uri = #elemUri da, localName = #elemLocal da}
            val aq = {uri = #attrUri da, localName = #attrLocal da}
          in
            List.app (fn (enc, attrs) =>
              if NC.contains (enc, eq) then
                let
                  val matchedDefault = ref false
                in
                  List.app (fn (anc, dvOpt, _) =>
                    if NC.contains (anc, aq) then
                      case dvOpt of
                        SOME v =>
                          if v = #value da then matchedDefault := true
                          else errs := ("Competing a:defaultValue on <" ^ #elemLocal da ^ ">/@" ^ #attrLocal da) :: !errs
                      | NONE =>
                          errs := ("Competing element definition for <" ^ #elemLocal da ^ "> declares @" ^ #attrLocal da ^ " without matching a:defaultValue") :: !errs
                    else ()) attrs;
                  if not (!matchedDefault) then
                    errs := ("Competing element definition for <" ^ #elemLocal da ^ "> omits @" ^ #attrLocal da ^ " with a:defaultValue") :: !errs
                  else ()
                end
              else ()) (!allElemDefs)
          end) (!defMap)

      val () =
        StringMap.appi (fn (pk, ik) =>
          let
            (* Decode pairKey only when needed *)
            val parts = String.fields (fn c => c = #"\001") pk
          in
            case parts of
              [ek, ak] =>
                let
                  fun split0 s =
                    case String.fields (fn c => c = #"\000") s of
                      [u, l] => {uri = u, localName = l}
                    | _ => {uri = "", localName = s}
                  val eq = split0 ek
                  val aq = split0 ak
                in
                  List.app (fn (enc, anc, _, ik2) =>
                    if NC.contains (enc, eq) andalso NC.contains (anc, aq) andalso ik2 <> ik then
                      errs := ("Competing ID-type declaration on <" ^ #localName eq ^ ">/@" ^ #localName aq) :: !errs
                    else ()) (!allAttrDefs)
                end
            | _ => ()
          end) (!idMap)
    in
      if not (null (!errs)) then Xsd.Err (List.rev (!errs))
      else
        let
          val defList = StringMap.values (!defMap)
          val byElem =
            List.foldl (fn (da : default_attr, m) =>
              let
                val ek = elemKey (#elemUri da, #elemLocal da)
                val prev = Option.getOpt (StringMap.find (m, ek), [])
              in
                StringMap.insert (m, ek, da :: prev)
              end) StringMap.empty defList
        in
          Xsd.Ok {defaults = defList, defaultsByElem = byElem, idKinds = !idMap}
        end
    end

  fun checkWithConfig (cfg : RngConfig.config) (doc : A.schema_doc) : (compat_info, string list) Xsd.result =
    let
      val sg = S.simplify (cfg, doc)
    in
      checkSimplified (RngConfig.datatypeRegistryOf cfg, sg)
    end
    handle A.SchemaError {message, ...} => Xsd.Err [message]

  fun checkAndExtract (reg : DT.registry) (doc : A.schema_doc) : (compat_info, string list) Xsd.result =
    checkWithConfig (RngConfig.withDatatypeRegistry reg RngConfig.default) doc

  fun defaultAttributes (ci : compat_info) : default_attr list = #defaults ci

  fun idKindFor (ci : compat_info) {elemUri, elemLocal, attrUri, attrLocal} : DT.id_kind =
    Option.getOpt (StringMap.find (#idKinds ci, pairKey (elemUri, elemLocal, attrUri, attrLocal)), DT.IdNone)

  fun defaultsForElement (ci : compat_info) {uri, localName} : default_attr list =
    Option.getOpt (StringMap.find (#defaultsByElem ci, elemKey (uri, localName)), [])

  fun augmentDocument (ci : compat_info) (doc : Xml.document) : Xml.document =
    if null (#defaults ci) then doc
    else
      let
        fun findPrefixForUri (inScope : (string option * string) list, uri : string) : string option =
          case List.find (fn (SOME _, u) => u = uri | _ => false) inScope of
            SOME (SOME p, _) => SOME p
          | _ => NONE

        fun augElem (inScopeParent : (string option * string) list, el : Xml.element) : Xml.element =
          let
            val inScope =
              List.foldl (fn ({prefix, uri}, acc) =>
                let val f = List.filter (fn (p', _) => p' <> prefix) acc
                in if uri = "" then f else (prefix, uri) :: f end)
                inScopeParent (#namespaces el)
            val eu = Option.getOpt (#uri (#name el), "")
            val eLoc = #localName (#name el)
            val defs = defaultsForElement ci {uri = eu, localName = eLoc}
            val extraNsRev = ref ([] : XmlStream.ns_decl list)
            val addedAttrsRev = ref ([] : Xml.attribute list)
            val nsIdx = ref 1
            fun hasAttr (au : string, al : string) : bool =
              List.exists (fn a =>
                Option.getOpt (#uri (#name a), "") = au andalso #localName (#name a) = al) (#attributes el)
            fun addDef (da : default_attr) =
              if hasAttr (#attrUri da, #attrLocal da) then ()
              else if #attrUri da = "" then
                let
                  val a : Xml.attribute = {
                    name = {uri = NONE, localName = #attrLocal da, prefix = NONE},
                    value = #value da,
                    attrType = XmlDtd.CData,
                    specified = false
                  }
                in addedAttrsRev := a :: !addedAttrsRev end
              else if #attrUri da = XmlName.xmlNamespace then
                let
                  val a : Xml.attribute = {
                    name = {uri = SOME XmlName.xmlNamespace, localName = #attrLocal da, prefix = SOME "xml"},
                    value = #value da,
                    attrType = XmlDtd.CData,
                    specified = false
                  }
                in addedAttrsRev := a :: !addedAttrsRev end
              else
                let
                  fun prefixInUse (p : string) : bool =
                    List.exists (fn (SOME p', _) => p' = p | _ => false) inScope
                    orelse List.exists (fn ({prefix = SOME p', ...} : XmlStream.ns_decl) => p' = p | _ => false) (!extraNsRev)
                  fun findExtraPrefix (u : string) : string option =
                    case List.find (fn ({prefix = SOME _, uri = u'} : XmlStream.ns_decl) => u' = u | _ => false) (!extraNsRev) of
                      SOME {prefix = SOME p, ...} => SOME p
                    | _ => NONE
                  fun freshPrefix () : string =
                    let
                      val p = "rngns" ^ Int.toString (!nsIdx)
                      val () = nsIdx := !nsIdx + 1
                    in
                      if prefixInUse p then freshPrefix () else p
                    end
                  val pref =
                    case findPrefixForUri (inScope, #attrUri da) of
                      SOME p => p
                    | NONE =>
                        (case findExtraPrefix (#attrUri da) of
                           SOME p => p
                         | NONE =>
                             let
                               val p = freshPrefix ()
                               val () = extraNsRev := {prefix = SOME p, uri = #attrUri da} :: !extraNsRev
                             in p end)
                  val a : Xml.attribute = {
                    name = {uri = SOME (#attrUri da), localName = #attrLocal da, prefix = SOME pref},
                    value = #value da,
                    attrType = XmlDtd.CData,
                    specified = false
                  }
                in addedAttrsRev := a :: !addedAttrsRev end
            val () = List.app addDef defs
            val extraNs = List.rev (!extraNsRev)
            val inScopeForChildren =
              List.foldl (fn ({prefix, uri}, acc) => (prefix, uri) :: acc) inScope extraNs
            val newChildren = List.map (fn n =>
              case n of
                Xml.Element ch => Xml.Element (augElem (inScopeForChildren, ch))
              | other => other) (#children el)
          in
            {
              name = #name el,
              namespaces = #namespaces el @ extraNs,
              attributes = #attributes el @ List.rev (!addedAttrsRev),
              children = newChildren
            }
          end
        (* Reconstruct root through XmlCursor.toDocument preserving prolog/doctype/epilog *)
        val c0 = XmlCursor.fromDocument doc
        val newRoot = augElem ([(SOME "xml", XmlName.xmlNamespace)], #root doc)
        val c1 = XmlCursor.replace (Xml.Element newRoot) c0
      in
        XmlCursor.toDocument (doc, c1)
      end
end
