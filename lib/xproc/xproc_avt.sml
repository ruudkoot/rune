(* Attribute Value Template (AVT) and Text Value Template (TVT) parser and
   evaluator for XProc 3.0 shortcut options and <p:inline> expansion
   (docs/plans/lib/xml-part2.md, M12). *)

structure XProcAvt =
struct
  open XProcAst
  open XProcUtil

  fun parseRaw (src : string) : XPathEval.template_part list =
    XPathEval.parseValueTemplate src
    handle XPath.XPathError {message, ...} =>
      fail ("XS0107", message)

  fun hasExpr (expand : bool, raw : string) : bool =
    if not expand then false
    else List.exists (fn XPathEval.TemplateExpr _ => true | XPathEval.TemplateLit _ => false) (parseRaw raw)

  fun evalString (sc : XPath.static_context, dc : XPath.dynamic_context, expand : bool, raw : string) : string =
    if not expand then raw
    else
      let
        val parts = parseRaw raw
        fun evalPart (XPathEval.TemplateLit s) = s
          | evalPart (XPathEval.TemplateExpr eSrc) =
              let val t = trim eSrc
              in
                if t = "" then ""
                else seqToSimpleString (evalXPath (sc, dc, t))
              end
      in
        String.concat (List.map evalPart parts)
      end

  (* Expand TVTs/AVTs inside an <p:inline> XML node list into XDM nodes. *)
  fun expandInlineNodes
      (sc0 : XPath.static_context,
       dc : XPath.dynamic_context,
       expand : bool,
       nsCtx0 : (string * string) list,
       baseUriOpt : Uri.t option,
       excludePrefOpt : string option,
       nodes : Xml.node list) : Xdm.node list =
    let
      fun parseExcludeSpec (nsCtx : (string * string) list, rawOpt : string option) : bool * string list =
        case rawOpt of
          NONE => (false, [])
        | SOME raw =>
            let
              val toks = splitTokens raw
              val hasAll = List.exists (fn t => t = "#all") toks
              val uris =
                List.mapPartial (fn t =>
                  if t = "#all" then NONE
                  else if t = "#default" then resolveNsPrefix (nsCtx, "")
                  else resolveNsPrefix (nsCtx, t)
                ) toks
            in (hasAll, uris) end
      val (initExclAll, initExclUris) = parseExcludeSpec (nsCtx0, excludePrefOpt)
      fun expandText (sc, exp, s) : Xdm.node list =
        if not exp then
          if s = "" then [] else [Xdm.makeText s]
        else
          let
            val parts = parseRaw s
            fun evalPart (XPathEval.TemplateLit lit) =
                  if lit = "" then [] else [Xdm.makeText lit]
              | evalPart (XPathEval.TemplateExpr eSrc) =
                  let val t = trim eSrc
                  in
                    if t = "" then []
                    else
                      let val seq = evalXPath (sc, dc, t)
                      in
                        case Xdm.toList seq of
                          [] => []
                        | items =>
                            (* If items are all nodes (and not attributes/namespaces), splice nodes directly;
                               otherwise convert sequence to text string (XProc 3.0 TVT rules). *)
                            if List.all (fn Xdm.Node n =>
                                 Xdm.nodeKind n <> Xdm.AttributeNode andalso
                                 Xdm.nodeKind n <> Xdm.NamespaceNode | _ => false) items then
                              List.concat (List.map (fn Xdm.Node n =>
                                if Xdm.nodeKind n = Xdm.DocumentNode then Xdm.children n else [n]
                              | _ => []) items)
                            else
                              let val str = seqToSimpleString seq
                              in if str = "" then [] else [Xdm.makeText str] end
                      end
                  end
          in
            List.concat (List.map evalPart parts)
          end

      fun expandNode (sc, exp, nsCtx, bu, exclAll, exclUris, nd) : Xdm.node list =
        case nd of
          Xml.Text s => expandText (sc, exp, s)
        | Xml.Comment s => [Xdm.makeComment s]
        | Xml.PI {target, data} => [Xdm.makePI {target = target, data = data}]
        | Xml.UnexpandedEntity _ => []
        | Xml.Element el =>
            let
              val nsCtx' = collectNsCtx (nsCtx, el)
              val bu' =
                case attrOfNs (el, XmlName.xmlNamespace, "base") of
                  NONE => bu
                | SOME rel =>
                    (SOME (resolveUriStr (Option.map Uri.toString bu, rel)) handle _ => bu)
              val sc' = buildStaticContext (nsCtx', Option.map Uri.toString bu')
              val exp' =
                case attrOfNs (el, pNs, "expand-text") of
                  SOME v => parseBoolAttr ("p:expand-text", v)
                | NONE => exp
              val (addAll, addUris) = parseExcludeSpec (nsCtx', attrOfNs (el, pNs, "exclude-inline-prefixes"))
              val exclAll' = exclAll orelse addAll
              val exclUris' = addUris @ exclUris
              (* Drop p:expand-text / p:inline-expand-text / p:exclude-inline-prefixes attributes from inline elements *)
              val keptAttrs =
                List.filter (fn a =>
                  not (#uri (#name a) = SOME pNs andalso
                       (#localName (#name a) = "expand-text" orelse
                        #localName (#name a) = "inline-expand-text" orelse
                        #localName (#name a) = "exclude-inline-prefixes"))
                ) (#attributes el)
              val xdmAttrs =
                List.map (fn a =>
                  Xdm.makeAttribute {
                    name = #name a,
                    value = evalString (sc', dc, exp', #value a)
                  }) keptAttrs
              fun isUsedUri u =
                (#uri (#name el) = SOME u) orelse
                List.exists (fn a => #uri (#name a) = SOME u) keptAttrs
              val xdmNs =
                List.mapPartial (fn (d : XmlStream.ns_decl) =>
                  if #uri d = pNs orelse #prefix d = SOME "xml" then NONE
                  else if (exclAll' orelse List.exists (fn u => u = #uri d) exclUris') andalso not (isUsedUri (#uri d)) then NONE
                  else SOME (#prefix d, #uri d)
                ) (#namespaces el)
              val xdmChildren =
                List.concat (List.map (fn ch => expandNode (sc', exp', nsCtx', bu', exclAll', exclUris', ch)) (#children el))
              val xdmEl = Xdm.makeElement {
                name = #name el,
                attributes = xdmAttrs,
                namespaces = xdmNs,
                children = xdmChildren,
                baseUri = bu'
              }
            in
              [xdmEl]
            end
    in
      List.concat (List.map (fn nd => expandNode (sc0, expand, nsCtx0, baseUriOpt, initExclAll, initExclUris, nd)) nodes)
    end
end
