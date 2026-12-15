(* Attribute Value Template (AVT) and Text Value Template (TVT) parser
   and evaluator for XSLT 3.0 (docs/plans/lib/xml-part2.md, M10/M11). *)

structure XsltAvt =
struct
  fun parseRaw (src : string, spanOpt : XmlPos.span option) : XPathEval.template_part list =
    XPathEval.parseValueTemplate src
    handle XPath.XPathError {message, ...} =>
      XsltAst.fail ("XTSE0350", message, spanOpt)

  fun compile (sc : XPath.static_context, src : string, spanOpt : XmlPos.span option) : XsltAst.avt =
    let
      val raw = parseRaw (src, spanOpt)
      fun compilePart (XPathEval.TemplateLit s) = XsltAst.AvtLit s
        | compilePart (XPathEval.TemplateExpr eSrc) =
            let
              val trimmed = Ascii.trim eSrc
            in
              if trimmed = "" then
                XsltAst.AvtLit ""
              else
                let
                  val compiled = XPath.compile sc trimmed
                    handle XPath.XPathError {code, message, span} =>
                      XsltAst.failQ (code, message, case span of SOME s => SOME s | NONE => spanOpt)
                in
                  XsltAst.AvtExpr {src = trimmed, expr = compiled}
                end
            end
    in
      List.map compilePart raw
    end

  fun hasExpr (parts : XsltAst.avt) : bool =
    List.exists (fn XsltAst.AvtExpr _ => true | XsltAst.AvtLit _ => false) parts

  fun seqToSimpleString (s : Xdm.seq) : string =
    let
      val atomics = XPathEval.atomize s
      val strs = List.map XdmAtomic.canonicalString atomics
    in
      String.concatWith " " strs
    end

  fun evalAvt (dc : XPath.dynamic_context, parts : XsltAst.avt) : string =
    let
      fun evalPart (XsltAst.AvtLit s) = s
        | evalPart (XsltAst.AvtExpr xp) =
            let val seq = XPath.evaluate dc (#expr xp)
            in seqToSimpleString seq end
    in
      String.concat (List.map evalPart parts)
    end

  fun evalTvt (dc : XPath.dynamic_context, parts : XsltAst.avt) : Xdm.seq =
    let
      fun evalPart (XsltAst.AvtLit s) =
            if s = "" then Xdm.empty else Xdm.singleton (Xdm.Node (Xdm.makeText s))
        | evalPart (XsltAst.AvtExpr xp) =
            let
              val seq = XPath.evaluate dc (#expr xp)
              val txt = seqToSimpleString seq
            in
              if txt = "" then Xdm.empty
              else Xdm.singleton (Xdm.Node (Xdm.makeText txt))
            end
    in
      List.foldr (fn (p, acc) => Xdm.append (evalPart p, acc)) Xdm.empty parts
    end
end
