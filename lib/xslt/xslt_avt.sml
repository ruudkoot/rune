(* Attribute Value Template (AVT) and Text Value Template (TVT) parser
   and evaluator for XSLT 3.0 (docs/plans/lib/xml-part2.md, M10/M11). *)

structure XsltAvt =
struct
  datatype raw_part =
      RawLit of string
    | RawExpr of string

  fun parseRaw (src : string, spanOpt : XmlPos.span option) : raw_part list =
    let
      val n = size src

      fun scanExpr (startIdx : int) : string * int =
        let
          fun loop (i : int, braceDepth : int) =
            if i >= n then
              XsltAst.fail ("XTSE0350", "Unclosed '{' in value template", spanOpt)
            else
              let val c = String.sub (src, i)
              in
                if c = #"'" orelse c = #"\"" then
                  let
                    val q = c
                    fun skipStr j =
                      if j >= n then
                        XsltAst.fail ("XTSE0350", "Unterminated string literal in value template", spanOpt)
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
                        XsltAst.fail ("XTSE0350", "Unterminated XPath comment in value template", spanOpt)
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
                XsltAst.fail ("XTSE0350", "Unmatched '}' in value template", spanOpt)
            else
              loop (i + 1, c :: litChars, acc)
          end
    in
      loop (0, [], [])
    end

  fun compile (sc : XPath.static_context, src : string, spanOpt : XmlPos.span option) : XsltAst.avt =
    let
      val raw = parseRaw (src, spanOpt)
      fun compilePart (RawLit s) = XsltAst.AvtLit s
        | compilePart (RawExpr eSrc) =
            let
              val trimmed =
                Substring.string
                  (Substring.dropl Char.isSpace
                    (Substring.dropr Char.isSpace (Substring.full eSrc)))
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
