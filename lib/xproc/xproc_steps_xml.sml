(* XProc 3.0 Standard Step Library: core XML manipulation and sequence steps
   (docs/plans/lib/xml-part2.md, M12). *)

structure XProcStepsXml =
struct
  open XProcAst
  open XProcUtil

  type step_ctx = {
    config : config,
    inputs : (string * port_doc list) list,
    options : (XmlName.qname * Xdm.seq) list,
    nsCtx : (string * string) list,
    baseUri : string option,
    vars : (XmlName.qname * Xdm.seq) list,
    isStepAvailable : XmlName.qname -> bool
  }

  fun mkContexts (ctx : step_ctx, docOpt : port_doc option, pos : int, sz : int) : XPath.static_context * XPath.dynamic_context =
    let
      val sc = buildStaticContext (#nsCtx ctx, #baseUri ctx)
      val dc = buildXProcDynamicContext {
        baseCtx = XPath.defaultDynamic,
        vars = #vars ctx,
        contextDoc = docOpt,
        iterPos = pos,
        iterSize = sz,
        resolver = #resolver (#config ctx),
        isStepAvailable = #isStepAvailable ctx,
        nsCtx = #nsCtx ctx
      }
    in
      (sc, dc)
    end

  fun mapEntriesToAttrs (nsCtx : (string * string) list, m : Xdm.xdm_map) : Xdm.node list =
    List.map (fn (kA, vSeq) =>
      let
        val qn =
          case #value kA of
            XdmAtomic.AQName q => q
          | _ => parseQNameNoDefault (nsCtx, XdmAtomic.canonicalString kA)
        val vStr = seqToSimpleString vSeq
      in
        Xdm.makeAttribute {name = qn, value = vStr}
      end
    ) (Xdm.mapEntries m)

  fun mergeAttrLists (existing : Xdm.node list, additions : Xdm.node list) : Xdm.node list =
    let
      fun addOne (newA, acc) =
        let
          val newName = valOf (Xdm.nodeName newA)
          val filtered =
            List.filter (fn a =>
              case Xdm.nodeName a of
                SOME q => not (XmlName.equalExpanded (q, newName))
              | NONE => true
            ) acc
        in
          filtered @ [newA]
        end
    in
      List.foldl addOne existing additions
    end

  fun docChildrenOf (d : port_doc) : Xdm.node list =
    case #payload d of
      XmlPayload n =>
        let val dn = ensureDocNode n
        in Xdm.children dn end
    | TextPayload s => if s = "" then [] else [Xdm.makeText s]
    | _ =>
        let val s = seqToSimpleString (docToXdmSeq d)
        in if s = "" then [] else [Xdm.makeText s] end

  fun addNsForQName (qn : XmlName.qname, nsList : (string option * string) list) : (string option * string) list =
    case #uri qn of
      NONE => nsList
    | SOME u =>
        if u = XmlName.xmlNamespace then nsList
        else
          let
            val pOpt = #prefix qn
            val already = List.exists (fn (p, u') => p = pOpt andalso u' = u) nsList
          in
            if already then nsList
            else (pOpt, u) :: List.filter (fn (p, _) => p <> pOpt) nsList
          end

  (* ---- p:identity ---- *)
  fun stepIdentity (ctx : step_ctx) =
    [("result", getPortDocs (#inputs ctx, "source"))]

  (* ---- p:sink ---- *)
  fun stepSink (_ : step_ctx) = []

  (* ---- p:count ---- *)
  fun stepCount (ctx : step_ctx) =
    let
      val docs = getPortDocs (#inputs ctx, "source")
      val lim = optInt (#options ctx, "limit", 0)
      val n = List.length docs
      val c = if lim > 0 andalso n > lim then lim else n
    in
      [("result", [cResultDoc (Int.toString c)])]
    end

  (* ---- p:split-sequence ---- *)
  fun stepSplitSequence (ctx : step_ctx) =
    let
      val docs = getPortDocs (#inputs ctx, "source")
      val testExpr = reqOptString ("p:split-sequence", #options ctx, "test")
      val initialOnly = optBool (#options ctx, "initial-only", false)
      val sz = List.length docs
      fun loop ([], _, _, mAcc, nmAcc) = (List.rev mAcc, List.rev nmAcc)
        | loop (d :: ds, pos, stopped, mAcc, nmAcc) =
            if stopped then
              loop (ds, pos + 1, true, mAcc, d :: nmAcc)
            else
              let
                val (sc, dc) = mkContexts (ctx, SOME d, pos, sz)
                val ok = evalXPathBool (sc, dc, testExpr)
              in
                if ok then loop (ds, pos + 1, false, d :: mAcc, nmAcc)
                else loop (ds, pos + 1, initialOnly, mAcc, d :: nmAcc)
              end
      val (matched, notMatched) = loop (docs, 1, false, [], [])
    in
      [("matched", matched), ("not-matched", notMatched)]
    end

  (* ---- p:pack ---- *)
  fun stepPack (ctx : step_ctx) =
    let
      val srcs = getPortDocs (#inputs ctx, "source")
      val alts = getPortDocs (#inputs ctx, "alternate")
      val wrapQ =
        case optQName (#nsCtx ctx, #options ctx, "wrapper") of
          SOME q => q
        | NONE => fail ("XS0018", "p:pack requires option 'wrapper'")
      val extraAttrs =
        case optMap (#options ctx, "attributes") of
          SOME m => mapEntriesToAttrs (#nsCtx ctx, m)
        | NONE => []
      val wrapNs = addNsForQName (wrapQ, [])
      fun mkWrap chs =
        let
          val el = Xdm.makeElement {
            name = wrapQ,
            attributes = extraAttrs,
            namespaces = wrapNs,
            children = chs,
            baseUri = NONE
          }
        in
          xmlDoc (Xdm.makeDocument {baseUri = NONE, children = [el]})
        end
      fun pair ([], [], acc) = List.rev acc
        | pair (s :: ss, a :: aa, acc) = pair (ss, aa, mkWrap (docChildrenOf s @ docChildrenOf a) :: acc)
        | pair (s :: ss, [], acc) = pair (ss, [], mkWrap (docChildrenOf s) :: acc)
        | pair ([], a :: aa, acc) = pair ([], aa, mkWrap (docChildrenOf a) :: acc)
    in
      [("result", pair (srcs, alts, []))]
    end

  (* ---- p:wrap ---- *)
  fun stepWrap (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:wrap", #inputs ctx, "source")
      val rootN = requireXmlNode ("p:wrap", doc)
      val wrapQ =
        case optQName (#nsCtx ctx, #options ctx, "wrapper") of
          SOME q => q
        | NONE => fail ("XS0018", "p:wrap requires option 'wrapper'")
      val matchPat = reqOptString ("p:wrap", #options ctx, "match")
      val groupAdjOpt = optString (#options ctx, "group-adjacent")
      val extraAttrs =
        case optMap (#options ctx, "attributes") of
          SOME m => mapEntriesToAttrs (#nsCtx ctx, m)
        | NONE => []
      val (sc, dc) = mkContexts (ctx, SOME doc, 1, 1)
      val matched = matchNodes (#nsCtx ctx, dc, rootN, matchPat)
      val () =
        List.app (fn n =>
          if Xdm.nodeKind n = Xdm.AttributeNode orelse Xdm.nodeKind n = Xdm.NamespaceNode then
            fail ("XC0023", "p:wrap match pattern cannot match attribute or namespace nodes")
          else ()
        ) matched
      val matchedSet = makeNodeSet matched
      val wrapNs = addNsForQName (wrapQ, [])

      fun mkWrapper (chs : Xdm.node list) : Xdm.node =
        Xdm.makeElement {
          name = wrapQ,
          attributes = extraAttrs,
          namespaces = wrapNs,
          children = chs,
          baseUri = NONE
        }

      fun groupKey (n : Xdm.node) : Xdm.seq option =
        case groupAdjOpt of
          NONE => NONE
        | SOME expr =>
            SOME (evalXPath (sc, XPath.withContextItem (Xdm.Node n) dc, expr))

      fun transformChildren (chs : Xdm.node list) : Xdm.node list =
        let
          fun walk ([], curGroup : (Xdm.seq option * Xdm.node list) option, acc : Xdm.node list) : Xdm.node list =
                (case curGroup of
                   NONE => List.rev acc
                 | SOME (_, grpRev) => List.rev (mkWrapper (List.rev grpRev) :: acc))
            | walk (c :: cs, curGroup, acc) =
                let val c' = transformNode c
                in
                  if inNodeSet (c, matchedSet) then
                    case (groupAdjOpt, curGroup) of
                      (NONE, NONE) => walk (cs, NONE, mkWrapper [c'] :: acc)
                    | (NONE, SOME (_, grpRev)) => walk (cs, NONE, mkWrapper [c'] :: mkWrapper (List.rev grpRev) :: acc)
                    | (SOME _, NONE) => walk (cs, SOME (groupKey c, [c']), acc)
                    | (SOME _, SOME (prevKeyOpt, grpRev)) =>
                        let val curKeyOpt = groupKey c
                        in
                          case (prevKeyOpt, curKeyOpt) of
                            (SOME pk, SOME ck) =>
                              if XPathEval.deepEqual String.compare (pk, ck) then
                                walk (cs, SOME (prevKeyOpt, c' :: grpRev), acc)
                              else
                                walk (cs, SOME (curKeyOpt, [c']), mkWrapper (List.rev grpRev) :: acc)
                          | _ => walk (cs, SOME (curKeyOpt, [c']), mkWrapper (List.rev grpRev) :: acc)
                        end
                  else
                    case curGroup of
                      NONE => walk (cs, NONE, c' :: acc)
                    | SOME (_, grpRev) => walk (cs, NONE, c' :: mkWrapper (List.rev grpRev) :: acc)
                end
        in
          walk (chs, NONE, [])
        end

      and transformNode (n : Xdm.node) : Xdm.node =
        case Xdm.nodeKind n of
          Xdm.DocumentNode =>
            let val chs' = transformChildren (Xdm.children n)
            in
              if inNodeSet (n, matchedSet) then
                Xdm.makeDocument {baseUri = Xdm.baseUri n, children = [mkWrapper chs']}
              else
                Xdm.makeDocument {baseUri = Xdm.baseUri n, children = chs'}
            end
        | Xdm.ElementNode =>
            rebuildElement (n, valOf (Xdm.nodeName n), Xdm.attributes n, elemNamespacesNoXml n,
                            transformChildren (Xdm.children n))
        | _ => n
    in
      [("result", [xmlDocWith (#contentType doc, #properties doc, transformNode rootN)])]
    end

  (* ---- p:wrap-sequence ---- *)
  fun stepWrapSequence (ctx : step_ctx) =
    let
      val docs = getPortDocs (#inputs ctx, "source")
      val wrapQ =
        case optQName (#nsCtx ctx, #options ctx, "wrapper") of
          SOME q => q
        | NONE => fail ("XS0018", "p:wrap-sequence requires option 'wrapper'")
      val groupAdjOpt = optString (#options ctx, "group-adjacent")
      val extraAttrs =
        case optMap (#options ctx, "attributes") of
          SOME m => mapEntriesToAttrs (#nsCtx ctx, m)
        | NONE => []
      val wrapNs = addNsForQName (wrapQ, [])
      fun mkWrapDoc (ds : port_doc list) : port_doc =
        let
          val chs = List.concat (List.map docChildrenOf ds)
          val el = Xdm.makeElement {
            name = wrapQ,
            attributes = extraAttrs,
            namespaces = wrapNs,
            children = chs,
            baseUri = NONE
          }
        in
          xmlDoc (Xdm.makeDocument {baseUri = NONE, children = [el]})
        end
    in
      case (docs, groupAdjOpt) of
        ([], _) => [("result", [mkWrapDoc []])]
      | (_, NONE) => [("result", [mkWrapDoc docs])]
      | (_, SOME expr) =>
          let
            val sz = List.length docs
            fun keyOf (d, pos) =
              let val (sc, dc) = mkContexts (ctx, SOME d, pos, sz)
              in evalXPath (sc, dc, expr) end
            fun group ([], _, NONE, acc) = List.rev acc
              | group ([], _, SOME (_, grpRev), acc) = List.rev (mkWrapDoc (List.rev grpRev) :: acc)
              | group (d :: ds, pos, NONE, acc) = group (ds, pos + 1, SOME (keyOf (d, pos), [d]), acc)
              | group (d :: ds, pos, SOME (pk, grpRev), acc) =
                  let val ck = keyOf (d, pos)
                  in
                    if XPathEval.deepEqual String.compare (pk, ck) then
                      group (ds, pos + 1, SOME (pk, d :: grpRev), acc)
                    else
                      group (ds, pos + 1, SOME (ck, [d]), mkWrapDoc (List.rev grpRev) :: acc)
                  end
          in
            [("result", group (docs, 1, NONE, []))]
          end
    end

  (* ---- p:unwrap ---- *)
  fun stepUnwrap (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:unwrap", #inputs ctx, "source")
      val rootN = requireXmlNode ("p:unwrap", doc)
      val matchPat = Option.getOpt (optString (#options ctx, "match"), "/*")
      val (_, dc) = mkContexts (ctx, SOME doc, 1, 1)
      val matched = matchNodes (#nsCtx ctx, dc, rootN, matchPat)
      val () =
        List.app (fn n =>
          if Xdm.nodeKind n <> Xdm.ElementNode andalso Xdm.nodeKind n <> Xdm.DocumentNode then
            fail ("XC0023", "p:unwrap match pattern must match element nodes")
          else ()
        ) matched
      val matchedSet = makeNodeSet matched
      fun xform (n : Xdm.node) : Xdm.node list =
        case Xdm.nodeKind n of
          Xdm.DocumentNode =>
            [Xdm.makeDocument {
               baseUri = Xdm.baseUri n,
               children = List.concat (List.map xform (Xdm.children n))
             }]
        | Xdm.ElementNode =>
            let val chs' = List.concat (List.map xform (Xdm.children n))
            in
              if inNodeSet (n, matchedSet) then chs'
              else [rebuildElement (n, valOf (Xdm.nodeName n), Xdm.attributes n, elemNamespacesNoXml n, chs')]
            end
        | _ => [n]
      val resNode =
        case xform rootN of
          [r] => r
        | rs => Xdm.makeDocument {baseUri = Xdm.baseUri rootN, children = rs}
    in
      [("result", [xmlDocWith (#contentType doc, #properties doc, resNode)])]
    end

  (* ---- p:add-attribute ---- *)
  fun stepAddAttribute (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:add-attribute", #inputs ctx, "source")
      val rootN = requireXmlNode ("p:add-attribute", doc)
      val matchPat = Option.getOpt (optString (#options ctx, "match"), "/*")
      val attrQ =
        case optQNameNoDefault (#nsCtx ctx, #options ctx, "attribute-name") of
          SOME q => q
        | NONE => fail ("XS0018", "p:add-attribute requires option 'attribute-name'")
      val attrVal = reqOptString ("p:add-attribute", #options ctx, "attribute-value")
      val (_, dc) = mkContexts (ctx, SOME doc, 1, 1)
      val matched = matchNodes (#nsCtx ctx, dc, rootN, matchPat)
      val () =
        List.app (fn n =>
          if Xdm.nodeKind n <> Xdm.ElementNode then
            fail ("XC0023", "p:add-attribute match pattern matched a non-element node")
          else ()
        ) matched
      val matchedSet = makeNodeSet matched
      val newAttr = Xdm.makeAttribute {name = attrQ, value = attrVal}
      fun xform (n : Xdm.node) : Xdm.node =
        case Xdm.nodeKind n of
          Xdm.DocumentNode =>
            Xdm.makeDocument {baseUri = Xdm.baseUri n, children = List.map xform (Xdm.children n)}
        | Xdm.ElementNode =>
            let
              val isM = inNodeSet (n, matchedSet)
              val attrs = if isM then mergeAttrLists (Xdm.attributes n, [newAttr]) else Xdm.attributes n
              val ns0 = elemNamespacesNoXml n
              val ns = if isM then addNsForQName (attrQ, ns0) else ns0
            in
              rebuildElement (n, valOf (Xdm.nodeName n), attrs, ns, List.map xform (Xdm.children n))
            end
        | _ => n
    in
      [("result", [xmlDocWith (#contentType doc, #properties doc, xform rootN)])]
    end

  (* ---- p:set-attributes ---- *)
  fun stepSetAttributes (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:set-attributes", #inputs ctx, "source")
      val rootN = requireXmlNode ("p:set-attributes", doc)
      val matchPat = Option.getOpt (optString (#options ctx, "match"), "/*")
      val attrMap =
        case optMap (#options ctx, "attributes") of
          SOME m => m
        | NONE => fail ("XS0018", "p:set-attributes requires map option 'attributes'")
      val addAttrs = mapEntriesToAttrs (#nsCtx ctx, attrMap)
      val (_, dc) = mkContexts (ctx, SOME doc, 1, 1)
      val matched = matchNodes (#nsCtx ctx, dc, rootN, matchPat)
      val () =
        List.app (fn n =>
          if Xdm.nodeKind n <> Xdm.ElementNode then
            fail ("XC0023", "p:set-attributes match pattern matched a non-element node")
          else ()
        ) matched
      val matchedSet = makeNodeSet matched
      fun xform (n : Xdm.node) : Xdm.node =
        case Xdm.nodeKind n of
          Xdm.DocumentNode =>
            Xdm.makeDocument {baseUri = Xdm.baseUri n, children = List.map xform (Xdm.children n)}
        | Xdm.ElementNode =>
            let
              val isM = inNodeSet (n, matchedSet)
              val attrs = if isM then mergeAttrLists (Xdm.attributes n, addAttrs) else Xdm.attributes n
              val ns =
                if isM then
                  List.foldl (fn (a, acc) => addNsForQName (valOf (Xdm.nodeName a), acc)) (elemNamespacesNoXml n) addAttrs
                else elemNamespacesNoXml n
            in
              rebuildElement (n, valOf (Xdm.nodeName n), attrs, ns, List.map xform (Xdm.children n))
            end
        | _ => n
    in
      [("result", [xmlDocWith (#contentType doc, #properties doc, xform rootN)])]
    end

  (* ---- p:add-xml-base ---- *)
  fun stepAddXmlBase (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:add-xml-base", #inputs ctx, "source")
      val rootN = requireXmlNode ("p:add-xml-base", doc)
      val allFlag = optBool (#options ctx, "all", false)
      val docBaseOpt =
        case getPropString (#properties doc, "base-uri") of
          SOME u => SOME u
        | NONE => Option.map Uri.toString (Xdm.baseUri rootN)
      val xmlBaseQ : XmlName.qname =
        {uri = SOME XmlName.xmlNamespace, localName = "base", prefix = SOME "xml"}
      fun xform (parentBase : string option, isTopElem : bool, n : Xdm.node) : Xdm.node =
        case Xdm.nodeKind n of
          Xdm.DocumentNode =>
            Xdm.makeDocument {
              baseUri = Xdm.baseUri n,
              children = List.map (fn ch => xform (docBaseOpt, true, ch)) (Xdm.children n)
            }
        | Xdm.ElementNode =>
            let
              val effBase =
                case Option.map Uri.toString (Xdm.baseUri n) of
                  SOME b => SOME b
                | NONE => parentBase
              val needBase =
                case effBase of
                  NONE => false
                | SOME b => allFlag orelse isTopElem orelse (parentBase <> SOME b)
              val attrs =
                case (needBase, effBase) of
                  (true, SOME b) =>
                    mergeAttrLists (Xdm.attributes n, [Xdm.makeAttribute {name = xmlBaseQ, value = b}])
                | _ => Xdm.attributes n
            in
              rebuildElement (n, valOf (Xdm.nodeName n), attrs, elemNamespacesNoXml n,
                              List.map (fn ch => xform (effBase, false, ch)) (Xdm.children n))
            end
        | _ => n
    in
      [("result", [xmlDocWith (#contentType doc, #properties doc, xform (docBaseOpt, false, rootN))])]
    end

  (* ---- p:make-absolute-uris ---- *)
  fun stepMakeAbsoluteUris (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:make-absolute-uris", #inputs ctx, "source")
      val rootN = requireXmlNode ("p:make-absolute-uris", doc)
      val matchPat = reqOptString ("p:make-absolute-uris", #options ctx, "match")
      val baseOverrideOpt = optString (#options ctx, "base-uri")
      val docBaseOpt =
        case baseOverrideOpt of
          SOME b => SOME b
        | NONE =>
            (case getPropString (#properties doc, "base-uri") of
               SOME b => SOME b
             | NONE => Option.map Uri.toString (Xdm.baseUri rootN))
      val (_, dc) = mkContexts (ctx, SOME doc, 1, 1)
      val matched = matchNodes (#nsCtx ctx, dc, rootN, matchPat)
      val () =
        List.app (fn n =>
          if Xdm.nodeKind n <> Xdm.ElementNode andalso Xdm.nodeKind n <> Xdm.AttributeNode then
            fail ("XC0023", "p:make-absolute-uris match pattern must match element or attribute nodes")
          else ()
        ) matched
      val matchedSet = makeNodeSet matched
      fun resolveVal (nodeBase : string option, raw : string) : string =
        let
          val bOpt = case baseOverrideOpt of SOME _ => baseOverrideOpt | NONE =>
            (case nodeBase of SOME _ => nodeBase | NONE => docBaseOpt)
        in
          Uri.toString (resolveUriStr (bOpt, trim raw))
        end
      fun xform (curBase : string option, n : Xdm.node) : Xdm.node =
        case Xdm.nodeKind n of
          Xdm.DocumentNode =>
            Xdm.makeDocument {
              baseUri = Xdm.baseUri n,
              children = List.map (fn ch => xform (curBase, ch)) (Xdm.children n)
            }
        | Xdm.ElementNode =>
            let
              val effBase =
                case Option.map Uri.toString (Xdm.baseUri n) of
                  SOME b => SOME b
                | NONE => curBase
              val attrs' =
                List.map (fn a =>
                  if inNodeSet (a, matchedSet) then
                    Xdm.makeAttribute {name = valOf (Xdm.nodeName a), value = resolveVal (effBase, Xdm.stringValue a)}
                  else a
                ) (Xdm.attributes n)
              val chs' =
                if inNodeSet (n, matchedSet) then
                  [Xdm.makeText (resolveVal (effBase, Xdm.stringValue n))]
                else
                  List.map (fn ch => xform (effBase, ch)) (Xdm.children n)
            in
              rebuildElement (n, valOf (Xdm.nodeName n), attrs', elemNamespacesNoXml n, chs')
            end
        | _ => n
    in
      [("result", [xmlDocWith (#contentType doc, #properties doc, xform (docBaseOpt, rootN))])]
    end

  (* ---- p:delete ---- *)
  fun stepDelete (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:delete", #inputs ctx, "source")
      val rootN = requireXmlNode ("p:delete", doc)
      val matchPat = reqOptString ("p:delete", #options ctx, "match")
      val (_, dc) = mkContexts (ctx, SOME doc, 1, 1)
      val matched = matchNodes (#nsCtx ctx, dc, rootN, matchPat)
      val matchedSet = makeNodeSet matched
      fun xform (n : Xdm.node) : Xdm.node list =
        if inNodeSet (n, matchedSet) andalso Xdm.nodeKind n <> Xdm.DocumentNode then []
        else
          case Xdm.nodeKind n of
            Xdm.DocumentNode =>
              [Xdm.makeDocument {
                 baseUri = Xdm.baseUri n,
                 children = List.concat (List.map xform (Xdm.children n))
               }]
          | Xdm.ElementNode =>
              let
                val attrs' = List.filter (fn a => not (inNodeSet (a, matchedSet))) (Xdm.attributes n)
                val chs' = List.concat (List.map xform (Xdm.children n))
              in
                [rebuildElement (n, valOf (Xdm.nodeName n), attrs', elemNamespacesNoXml n, chs')]
              end
          | _ => [n]
      val resNode =
        case xform rootN of
          [r] => r
        | rs => Xdm.makeDocument {baseUri = Xdm.baseUri rootN, children = rs}
    in
      [("result", [xmlDocWith (#contentType doc, #properties doc, resNode)])]
    end

  (* ---- p:insert ---- *)
  fun stepInsert (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:insert", #inputs ctx, "source")
      val rootN = requireXmlNode ("p:insert", doc)
      val insDocs = getPortDocs (#inputs ctx, "insertion")
      val insNodes = List.concat (List.map docChildrenOf insDocs)
      val matchPat = Option.getOpt (optString (#options ctx, "match"), "/*")
      val posRaw = Option.getOpt (optString (#options ctx, "position"), "as-first-child")
      val pos =
        case posRaw of
          "first-child" => "first-child"
        | "as-first-child" => "first-child"
        | "last-child" => "last-child"
        | "as-last-child" => "last-child"
        | "before" => "before"
        | "after" => "after"
        | other => fail ("XD0028", "Invalid p:insert position: " ^ other)
      val (_, dc) = mkContexts (ctx, SOME doc, 1, 1)
      val matched = matchNodes (#nsCtx ctx, dc, rootN, matchPat)
      val () =
        List.app (fn n =>
          case Xdm.nodeKind n of
            Xdm.AttributeNode => fail ("XC0023", "p:insert cannot match attribute nodes")
          | Xdm.NamespaceNode => fail ("XC0023", "p:insert cannot match namespace nodes")
          | Xdm.DocumentNode =>
              if pos = "before" orelse pos = "after" then
                fail ("XC0025", "p:insert position='" ^ pos ^ "' is invalid on document node")
              else ()
          | Xdm.ElementNode => ()
          | _ =>
              if pos = "first-child" orelse pos = "last-child" then
                fail ("XC0025", "p:insert position='" ^ pos ^ "' requires element or document node")
              else ()
        ) matched
      val matchedSet = makeNodeSet matched
      fun freshIns () = List.map Xdm.copySubtree insNodes

      fun xform (n : Xdm.node) : Xdm.node list =
        let
          val isM = inNodeSet (n, matchedSet)
          val selfNode =
            case Xdm.nodeKind n of
              Xdm.DocumentNode =>
                let
                  val ch0 = List.concat (List.map xform (Xdm.children n))
                  val ch1 =
                    if isM andalso pos = "first-child" then freshIns () @ ch0
                    else if isM andalso pos = "last-child" then ch0 @ freshIns ()
                    else ch0
                in
                  Xdm.makeDocument {baseUri = Xdm.baseUri n, children = ch1}
                end
            | Xdm.ElementNode =>
                let
                  val ch0 = List.concat (List.map xform (Xdm.children n))
                  val ch1 =
                    if isM andalso pos = "first-child" then freshIns () @ ch0
                    else if isM andalso pos = "last-child" then ch0 @ freshIns ()
                    else ch0
                in
                  rebuildElement (n, valOf (Xdm.nodeName n), Xdm.attributes n, elemNamespacesNoXml n, ch1)
                end
            | _ => n
        in
          if isM andalso pos = "before" then freshIns () @ [selfNode]
          else if isM andalso pos = "after" then [selfNode] @ freshIns ()
          else [selfNode]
        end
      val resNode =
        case xform rootN of
          [r] => r
        | rs => Xdm.makeDocument {baseUri = Xdm.baseUri rootN, children = rs}
    in
      [("result", [xmlDocWith (#contentType doc, #properties doc, resNode)])]
    end

  (* ---- p:rename ---- *)
  fun stepRename (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:rename", #inputs ctx, "source")
      val rootN = requireXmlNode ("p:rename", doc)
      val matchPat = Option.getOpt (optString (#options ctx, "match"), "/*")
      val newQ =
        case optQName (#nsCtx ctx, #options ctx, "new-name") of
          SOME q => q
        | NONE => fail ("XS0018", "p:rename requires option 'new-name'")
      val newAttrQ =
        case optQNameNoDefault (#nsCtx ctx, #options ctx, "new-name") of
          SOME q =>
            (case (#uri q, #prefix q) of
               (SOME _, NONE) => {uri = #uri q, localName = #localName q, prefix = SOME "ns"}
             | _ => q)
        | NONE => newQ
      val (_, dc) = mkContexts (ctx, SOME doc, 1, 1)
      val matched = matchNodes (#nsCtx ctx, dc, rootN, matchPat)
      val () =
        List.app (fn n =>
          case Xdm.nodeKind n of
            Xdm.ElementNode => ()
          | Xdm.AttributeNode => ()
          | Xdm.PINode => ()
          | _ => fail ("XC0023", "p:rename can only rename element, attribute, or processing-instruction nodes")
        ) matched
      val matchedSet = makeNodeSet matched
      fun xform (n : Xdm.node) : Xdm.node =
        case Xdm.nodeKind n of
          Xdm.DocumentNode =>
            Xdm.makeDocument {baseUri = Xdm.baseUri n, children = List.map xform (Xdm.children n)}
        | Xdm.ElementNode =>
            let
              val elemM = inNodeSet (n, matchedSet)
              val nm = if elemM then newQ else valOf (Xdm.nodeName n)
              val origAttrs = Xdm.attributes n
              val anyAttrM = List.exists (fn a => inNodeSet (a, matchedSet)) origAttrs
              val attrs' =
                if not anyAttrM then origAttrs
                else
                  let
                    val (kept, renamed) =
                      List.foldl (fn (a, (kAcc, rAcc)) =>
                        if inNodeSet (a, matchedSet) then
                          (kAcc, Xdm.makeAttribute {name = newAttrQ, value = Xdm.stringValue a} :: rAcc)
                        else (a :: kAcc, rAcc)
                      ) ([], []) origAttrs
                  in mergeAttrLists (List.rev kept, List.rev renamed) end
              val ns0 = elemNamespacesNoXml n
              val ns1 = if elemM then addNsForQName (newQ, ns0) else ns0
              val ns2 = if anyAttrM then addNsForQName (newAttrQ, ns1) else ns1
            in
              rebuildElement (n, nm, attrs', ns2, List.map xform (Xdm.children n))
            end
        | Xdm.PINode =>
            if inNodeSet (n, matchedSet) then
              Xdm.makePI {target = #localName newQ, data = Xdm.stringValue n}
            else n
        | _ => n
    in
      [("result", [xmlDocWith (#contentType doc, #properties doc, xform rootN)])]
    end

  (* ---- p:replace ---- *)
  fun stepReplace (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:replace", #inputs ctx, "source")
      val rootN = requireXmlNode ("p:replace", doc)
      val repDoc = reqSingleDoc ("p:replace", #inputs ctx, "replacement")
      val repNodes = docChildrenOf repDoc
      val matchPat = reqOptString ("p:replace", #options ctx, "match")
      val (_, dc) = mkContexts (ctx, SOME doc, 1, 1)
      val matched = matchNodes (#nsCtx ctx, dc, rootN, matchPat)
      val () =
        List.app (fn n =>
          if Xdm.nodeKind n = Xdm.AttributeNode orelse Xdm.nodeKind n = Xdm.NamespaceNode then
            fail ("XC0023", "p:replace cannot match attribute or namespace nodes")
          else ()
        ) matched
      val matchedSet = makeNodeSet matched
      fun freshRep () = List.map Xdm.copySubtree repNodes
      fun xform (n : Xdm.node) : Xdm.node list =
        if inNodeSet (n, matchedSet) then
          if Xdm.nodeKind n = Xdm.DocumentNode then
            [Xdm.makeDocument {baseUri = Xdm.baseUri n, children = freshRep ()}]
          else freshRep ()
        else
          case Xdm.nodeKind n of
            Xdm.DocumentNode =>
              [Xdm.makeDocument {
                 baseUri = Xdm.baseUri n,
                 children = List.concat (List.map xform (Xdm.children n))
               }]
          | Xdm.ElementNode =>
              [rebuildElement (n, valOf (Xdm.nodeName n), Xdm.attributes n, elemNamespacesNoXml n,
                               List.concat (List.map xform (Xdm.children n)))]
          | _ => [n]
      val resNode =
        case xform rootN of
          [r] => r
        | rs => Xdm.makeDocument {baseUri = Xdm.baseUri rootN, children = rs}
    in
      [("result", [xmlDocWith (#contentType doc, #properties doc, resNode)])]
    end

  (* ---- p:string-replace ---- *)
  fun stepStringReplace (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:string-replace", #inputs ctx, "source")
      val rootN = requireXmlNode ("p:string-replace", doc)
      val matchPat = reqOptString ("p:string-replace", #options ctx, "match")
      val repExpr = reqOptString ("p:string-replace", #options ctx, "replace")
      val (sc, dc) = mkContexts (ctx, SOME doc, 1, 1)
      val matched = matchNodes (#nsCtx ctx, dc, rootN, matchPat)
      val matchedSet = makeNodeSet matched
      fun evalRep (n : Xdm.node) : string =
        seqToSimpleString (evalXPath (sc, XPath.withContextItem (Xdm.Node n) dc, repExpr))
      fun xform (n : Xdm.node) : Xdm.node list =
        if inNodeSet (n, matchedSet) andalso Xdm.nodeKind n <> Xdm.DocumentNode then
          let val s = evalRep n
          in if s = "" then [] else [Xdm.makeText s] end
        else
          case Xdm.nodeKind n of
            Xdm.DocumentNode =>
              [Xdm.makeDocument {
                 baseUri = Xdm.baseUri n,
                 children = List.concat (List.map xform (Xdm.children n))
               }]
          | Xdm.ElementNode =>
              let
                val attrs' =
                  List.map (fn a =>
                    if inNodeSet (a, matchedSet) then
                      Xdm.makeAttribute {name = valOf (Xdm.nodeName a), value = evalRep a}
                    else a
                  ) (Xdm.attributes n)
              in
                [rebuildElement (n, valOf (Xdm.nodeName n), attrs', elemNamespacesNoXml n,
                                 List.concat (List.map xform (Xdm.children n)))]
              end
          | _ => [n]
      val resNode =
        case xform rootN of
          [r] => r
        | rs => Xdm.makeDocument {baseUri = Xdm.baseUri rootN, children = rs}
    in
      [("result", [xmlDocWith (#contentType doc, #properties doc, resNode)])]
    end

  (* ---- p:filter ---- *)
  fun stepFilter (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:filter", #inputs ctx, "source")
      val selectExpr = reqOptString ("p:filter", #options ctx, "select")
      val (sc, dc) = mkContexts (ctx, SOME doc, 1, 1)
      val seq = evalXPath (sc, dc, selectExpr)
      val outDocs =
        List.map (fn it =>
          case it of
            Xdm.Node n => xmlDoc (ensureDocNode (Xdm.copySubtree n))
          | Xdm.Map _ => jsonDoc it
          | Xdm.Array _ => jsonDoc it
          | Xdm.Atomic a => textDoc (XdmAtomic.canonicalString a)
          | Xdm.Func _ => fail ("XD0016", "p:filter cannot emit function item as document")
        ) (Xdm.toList seq)
    in
      [("result", outDocs)]
    end

  (* ---- p:label-elements ---- *)
  fun stepLabelElements (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:label-elements", #inputs ctx, "source")
      val rootN = requireXmlNode ("p:label-elements", doc)
      val matchPat = Option.getOpt (optString (#options ctx, "match"), "*")
      val attrQ =
        case optQNameNoDefault (#nsCtx ctx, #options ctx, "attribute") of
          SOME q => q
        | NONE => {uri = SOME XmlName.xmlNamespace, localName = "id", prefix = SOME "xml"}
      val labelExpr = Option.getOpt (optString (#options ctx, "label"), "concat('_', $p:index)")
      val replaceFlag = optBool (#options ctx, "replace", true)
      val (sc, dc0) = mkContexts (ctx, SOME doc, 1, 1)
      val matched = matchNodes (#nsCtx ctx, dc0, rootN, matchPat)
      val matchedSet = makeNodeSet matched
      val counter = ref 0
      fun hasAttr (n : Xdm.node, q : XmlName.qname) : bool =
        List.exists (fn a => case Xdm.nodeName a of SOME qa => XmlName.equalExpanded (qa, q) | NONE => false) (Xdm.attributes n)
      fun xform (n : Xdm.node) : Xdm.node =
        case Xdm.nodeKind n of
          Xdm.DocumentNode =>
            Xdm.makeDocument {baseUri = Xdm.baseUri n, children = List.map xform (Xdm.children n)}
        | Xdm.ElementNode =>
            let
              val (attrs', ns') =
                if inNodeSet (n, matchedSet) then
                  let
                    val idx = !counter + 1
                    val () = counter := idx
                  in
                    if (not replaceFlag) andalso hasAttr (n, attrQ) then
                      (Xdm.attributes n, elemNamespacesNoXml n)
                    else
                      let
                        val dc =
                          XPath.withVariable (pQName "index", seqInt idx)
                            (XPath.withContextItem (Xdm.Node n) dc0)
                        val lbl = seqToSimpleString (evalXPath (sc, dc, labelExpr))
                        val newA = Xdm.makeAttribute {name = attrQ, value = lbl}
                      in
                        (mergeAttrLists (Xdm.attributes n, [newA]), addNsForQName (attrQ, elemNamespacesNoXml n))
                      end
                  end
                else (Xdm.attributes n, elemNamespacesNoXml n)
            in
              rebuildElement (n, valOf (Xdm.nodeName n), attrs', ns', List.map xform (Xdm.children n))
            end
        | _ => n
    in
      [("result", [xmlDocWith (#contentType doc, #properties doc, xform rootN)])]
    end

  (* ---- p:namespace-delete ---- *)
  fun stepNamespaceDelete (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:namespace-delete", #inputs ctx, "source")
      val rootN = requireXmlNode ("p:namespace-delete", doc)
      val prefStr = reqOptString ("p:namespace-delete", #options ctx, "prefixes")
      val prefs = splitTokens prefStr
      val dropUris =
        List.mapPartial (fn p =>
          if p = "#default" then resolveNsPrefix (#nsCtx ctx, "")
          else resolveNsPrefix (#nsCtx ctx, p)
        ) prefs
      val () =
        List.app (fn u =>
          if u = XmlName.xmlNamespace orelse u = XmlName.xmlnsNamespace then
            fail ("XC0014", "p:namespace-delete cannot delete the xml or xmlns namespace")
          else ()
        ) dropUris
      fun isDroppedUri uOpt =
        case uOpt of
          NONE => false
        | SOME u => List.exists (fn d => d = u) dropUris
      fun stripQName (q : XmlName.qname) : XmlName.qname =
        if isDroppedUri (#uri q) then {uri = NONE, localName = #localName q, prefix = NONE}
        else q
      fun xform (n : Xdm.node) : Xdm.node =
        case Xdm.nodeKind n of
          Xdm.DocumentNode =>
            Xdm.makeDocument {baseUri = Xdm.baseUri n, children = List.map xform (Xdm.children n)}
        | Xdm.ElementNode =>
            let
              val nm' = stripQName (valOf (Xdm.nodeName n))
              val attrs' =
                List.map (fn a =>
                  Xdm.makeAttribute {name = stripQName (valOf (Xdm.nodeName a)), value = Xdm.stringValue a}
                ) (Xdm.attributes n)
              val ns' =
                List.filter (fn (_, u) => not (List.exists (fn d => d = u) dropUris)) (elemNamespacesNoXml n)
            in
              rebuildElement (n, nm', attrs', ns', List.map xform (Xdm.children n))
            end
        | _ => n
    in
      [("result", [xmlDocWith (#contentType doc, #properties doc, xform rootN)])]
    end

  (* ---- p:namespace-rename ---- *)
  fun stepNamespaceRename (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:namespace-rename", #inputs ctx, "source")
      val rootN = requireXmlNode ("p:namespace-rename", doc)
      val fromStr = Option.getOpt (optString (#options ctx, "from"), "")
      val toStr = Option.getOpt (optString (#options ctx, "to"), "")
      val applyTo = Option.getOpt (optString (#options ctx, "apply-to"), "all")
      val () =
        if applyTo = "all" orelse applyTo = "elements" orelse applyTo = "attributes" then ()
        else fail ("XD0036", "p:namespace-rename invalid apply-to value '" ^ applyTo ^ "'")
      val () =
        if fromStr = XmlName.xmlNamespace orelse fromStr = XmlName.xmlnsNamespace orelse
           toStr = XmlName.xmlNamespace orelse toStr = XmlName.xmlnsNamespace then
          fail ("XC0014", "p:namespace-rename cannot rename from or to the xml or xmlns namespace")
        else ()
      val doElems = applyTo = "all" orelse applyTo = "elements"
      val doAttrs = applyTo = "all" orelse applyTo = "attributes"
      val fromOpt = if fromStr = "" then NONE else SOME fromStr
      val toOpt = if toStr = "" then NONE else SOME toStr

      fun renameQ (isAttr : bool, q : XmlName.qname) : XmlName.qname =
        if #uri q = fromOpt then
          let
            val pref' =
              case toOpt of
                NONE => NONE
              | SOME _ =>
                  case #prefix q of
                    SOME p => SOME p
                  | NONE => if isAttr then SOME "ns" else NONE
          in
            {uri = toOpt, localName = #localName q, prefix = pref'}
          end
        else q

      fun xform (n : Xdm.node) : Xdm.node =
        case Xdm.nodeKind n of
          Xdm.DocumentNode =>
            Xdm.makeDocument {baseUri = Xdm.baseUri n, children = List.map xform (Xdm.children n)}
        | Xdm.ElementNode =>
            let
              val nm0 = valOf (Xdm.nodeName n)
              val nm' = if doElems then renameQ (false, nm0) else nm0
              val attrs' =
                List.map (fn a =>
                  let
                    val aq0 = valOf (Xdm.nodeName a)
                    val aq' = if doAttrs then renameQ (true, aq0) else aq0
                  in
                    Xdm.makeAttribute {name = aq', value = Xdm.stringValue a}
                  end
                ) (Xdm.attributes n)
              val ns0 = elemNamespacesNoXml n
              val ns1 =
                List.mapPartial (fn (pOpt, u) =>
                  if SOME u = fromOpt andalso ((doElems andalso doAttrs) orelse (doElems andalso not (Option.isSome pOpt))) then
                    Option.map (fn tu => (pOpt, tu)) toOpt
                  else SOME (pOpt, u)
                ) ns0
              val ns2 = addNsForQName (nm', ns1)
              val ns3 = List.foldl (fn (a, acc) => addNsForQName (valOf (Xdm.nodeName a), acc)) ns2 attrs'
            in
              rebuildElement (n, nm', attrs', ns3, List.map xform (Xdm.children n))
            end
        | _ => n
    in
      [("result", [xmlDocWith (#contentType doc, #properties doc, xform rootN)])]
    end

  (* ---- p:compare ---- *)
  fun stepCompare (ctx : step_ctx) =
    let
      val d1 = reqSingleDoc ("p:compare", #inputs ctx, "source")
      val d2 = reqSingleDoc ("p:compare", #inputs ctx, "alternate")
      val failNotEq = optBool (#options ctx, "fail-if-not-equal", false)
      val eq =
        case (#payload d1, #payload d2) of
          (XmlPayload n1, XmlPayload n2) =>
            XPathEval.deepEqual String.compare (Xdm.singleton (Xdm.Node n1), Xdm.singleton (Xdm.Node n2))
        | (JsonPayload _, JsonPayload _) =>
            XPathEval.deepEqual String.compare (docToXdmSeq d1, docToXdmSeq d2)
        | (TextPayload s1, TextPayload s2) => s1 = s2
        | (BinaryPayload b1, BinaryPayload b2) => b1 = b2
        | _ => false
      val () =
        if (not eq) andalso failNotEq then
          fail ("XC0019", "p:compare: documents are not equal")
        else ()
    in
      [("result", [cResultDoc (if eq then "true" else "false")])]
    end

  (* ---- p:error ---- *)
  fun stepError (ctx : step_ctx) =
    let
      val codeQ =
        case optQNameNoDefault (#nsCtx ctx, #options ctx, "code") of
          SOME q => q
        | NONE => fail ("XS0018", "p:error requires option 'code'")
      val msg =
        case getPortDocs (#inputs ctx, "source") of
          [] => "Error raised by p:error (" ^ XmlName.qualifiedName codeQ ^ ")"
        | d :: _ =>
            (case #payload d of
               XmlPayload n => Xdm.stringValue n
             | TextPayload s => s
             | JsonPayload _ => xdmJsonToString d
             | BinaryPayload _ => "binary error payload")
    in
      failQ (codeQ, msg)
    end

  (* ---- p:set-properties ---- *)
  fun stepSetProperties (ctx : step_ctx) =
    let
      val doc = reqSingleDoc ("p:set-properties", #inputs ctx, "source")
      val propsMap =
        case optMap (#options ctx, "properties") of
          SOME m => m
        | NONE => fail ("XS0018", "p:set-properties requires map option 'properties'")
      val mergeFlag = optBool (#options ctx, "merge", true)
      val baseMap = if mergeFlag then #properties doc else Xdm.mapEmpty
      val updatedMap =
        List.foldl (fn ((k, v), acc) => Xdm.mapPut (acc, k, v)) baseMap (Xdm.mapEntries propsMap)
      val newCt = Option.getOpt (getPropString (updatedMap, "content-type"), #contentType doc)
      val finalMap = putStringProp (updatedMap, "content-type", newCt)
    in
      [("result", [{contentType = newCt, properties = finalMap, payload = #payload doc}])]
    end

  fun dispatch (stepLocal : string, ctx : step_ctx) : (string * port_doc list) list option =
    case stepLocal of
      "identity" => SOME (stepIdentity ctx)
    | "sink" => SOME (stepSink ctx)
    | "count" => SOME (stepCount ctx)
    | "split-sequence" => SOME (stepSplitSequence ctx)
    | "pack" => SOME (stepPack ctx)
    | "wrap" => SOME (stepWrap ctx)
    | "wrap-sequence" => SOME (stepWrapSequence ctx)
    | "unwrap" => SOME (stepUnwrap ctx)
    | "add-attribute" => SOME (stepAddAttribute ctx)
    | "add-xml-base" => SOME (stepAddXmlBase ctx)
    | "make-absolute-uris" => SOME (stepMakeAbsoluteUris ctx)
    | "delete" => SOME (stepDelete ctx)
    | "insert" => SOME (stepInsert ctx)
    | "rename" => SOME (stepRename ctx)
    | "replace" => SOME (stepReplace ctx)
    | "set-attributes" => SOME (stepSetAttributes ctx)
    | "string-replace" => SOME (stepStringReplace ctx)
    | "filter" => SOME (stepFilter ctx)
    | "label-elements" => SOME (stepLabelElements ctx)
    | "namespace-delete" => SOME (stepNamespaceDelete ctx)
    | "namespace-rename" => SOME (stepNamespaceRename ctx)
    | "compare" => SOME (stepCompare ctx)
    | "error" => SOME (stepError ctx)
    | "set-properties" => SOME (stepSetProperties ctx)
    | _ => NONE
end
