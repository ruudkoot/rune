(* Attribute Value Template (AVT) and Text Value Template (TVT) parser and
   evaluator for XProc 3.0 shortcut options and <p:inline> expansion
   (docs/plans/lib/xml-part2.md, M12). *)

structure XProcAvt =
struct
  open XProcAst
  open XProcUtil

  datatype raw_part =
      RawLit of string
    | RawExpr of string

  fun parseRaw (src : string) : raw_part list =
    let
      val n = size src

      fun scanExpr (startIdx : int) : string * int =
        let
          fun loop (i : int, braceDepth : int) =
            if i >= n then
              fail ("XS0107", "Unclosed '{' in XProc value template")
            else
              let val c = String.sub (src, i)
              in
                if c = #"'" orelse c = #"\"" then
                  let
                    val q = c
                    fun skipStr j =
                      if j >= n then
                        fail ("XS0107", "Unterminated string literal in XProc value template")
                      else if String.sub (src, j) = q then
                        if j + 1 < n andalso String.sub (src, j + 1) = q then skipStr (j + 2)
                        else j + 1
                      else skipStr (j + 1)
                  in
                    loop (skipStr (i + 1), braceDepth)
                  end
                else if c = #"(" andalso i + 1 < n andalso String.sub (src, i + 1) = #":" then
                  let
                    fun skipComment (j, depth) =
                      if j >= n then
                        fail ("XS0107", "Unterminated XPath comment in XProc value template")
                      else if String.sub (src, j) = #"(" andalso j + 1 < n andalso String.sub (src, j + 1) = #":" then
                        skipComment (j + 2, depth + 1)
                      else if String.sub (src, j) = #":" andalso j + 1 < n andalso String.sub (src, j + 1) = #")" then
                        if depth = 1 then j + 2 else skipComment (j + 2, depth - 1)
                      else skipComment (j + 1, depth)
                  in
                    loop (skipComment (i + 2, 1), braceDepth)
                  end
                else if c = #"{" then
                  loop (i + 1, braceDepth + 1)
                else if c = #"}" then
                  if braceDepth = 0 then
                    (String.substring (src, startIdx, i - startIdx), i + 1)
                  else
                    loop (i + 1, braceDepth - 1)
                else
                  loop (i + 1, braceDepth)
              end
        in
          loop (startIdx, 0)
        end

      fun flushLit (litChars : char list, acc : raw_part list) : raw_part list =
        case litChars of
          [] => acc
        | _ => RawLit (String.implode (List.rev litChars)) :: acc

      fun loop (i : int, litChars : char list, acc : raw_part list) : raw_part list =
        if i >= n then
          List.rev (flushLit (litChars, acc))
        else
          let val c = String.sub (src, i)
          in
            if c = #"{" then
              if i + 1 < n andalso String.sub (src, i + 1) = #"{" then
                loop (i + 2, #"{" :: litChars, acc)
              else
                let
                  val acc1 = flushLit (litChars, acc)
                  val (exprSrc, nextI) = scanExpr (i + 1)
                in
                  loop (nextI, [], RawExpr exprSrc :: acc1)
                end
            else if c = #"}" then
              if i + 1 < n andalso String.sub (src, i + 1) = #"}" then
                loop (i + 2, #"}" :: litChars, acc)
              else
                fail ("XS0107", "Unmatched '}' in XProc value template")
            else
              loop (i + 1, c :: litChars, acc)
          end
    in
      loop (0, [], [])
    end

  fun hasExpr (expand : bool, raw : string) : bool =
    if not expand then false
    else List.exists (fn RawExpr _ => true | RawLit _ => false) (parseRaw raw)

  fun evalString (sc : XPath.static_context, dc : XPath.dynamic_context, expand : bool, raw : string) : string =
    if not expand then raw
    else
      let
        val parts = parseRaw raw
        fun evalPart (RawLit s) = s
          | evalPart (RawExpr eSrc) =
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
       nodes : Xml.node list) : Xdm.node list =
    let
      fun expandText (sc, exp, s) : Xdm.node list =
        if not exp then
          if s = "" then [] else [Xdm.makeText s]
        else
          let
            val parts = parseRaw s
            fun evalPart (RawLit lit) =
                  if lit = "" then [] else [Xdm.makeText lit]
              | evalPart (RawExpr eSrc) =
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

      fun expandNode (sc, exp, nsCtx, bu, nd) : Xdm.node list =
        case nd of
          Xml.Text s => expandText (sc, exp, s)
        | Xml.Comment s => [Xdm.makeComment s]
        | Xml.PI {target, data} => [Xdm.makePI {target = target, data = data}]
        | Xml.UnexpandedEntity _ => []
        | Xml.Element el =>
            let
              val nsCtx' = collectNsCtx (nsCtx, el)
              val sc' = buildStaticContext (nsCtx', Option.map Uri.toString bu)
              val exp' =
                case attrOfNs (el, pNs, "expand-text") of
                  SOME v => parseBoolAttr ("p:expand-text", v)
                | NONE => exp
              (* Drop p:expand-text / p:inline-expand-text attributes from inline elements *)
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
              val xdmNs =
                List.mapPartial (fn (d : XmlStream.ns_decl) =>
                  if #uri d = pNs orelse #prefix d = SOME "xml" then NONE
                  else SOME (#prefix d, #uri d)
                ) (#namespaces el)
              val xdmChildren =
                List.concat (List.map (fn ch => expandNode (sc', exp', nsCtx', bu, ch)) (#children el))
              val xdmEl = Xdm.makeElement {
                name = #name el,
                attributes = xdmAttrs,
                namespaces = xdmNs,
                children = xdmChildren,
                baseUri = bu
              }
            in
              [xdmEl]
            end
    in
      List.concat (List.map (fn nd => expandNode (sc0, expand, nsCtx0, baseUriOpt, nd)) nodes)
    end
end
