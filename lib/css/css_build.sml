(* Implements: CSS_BUILD *)
structure CssBuild :> CSS_BUILD =
struct
  fun trimCvs cvs =
    let
      fun isWs (CssSyntax.Token CssSyntax.Whitespace) = true
        | isWs _ = false
      fun dropL [] = []
        | dropL (x :: xs) = if isWs x then dropL xs else x :: xs
    in
      List.rev (dropL (List.rev (dropL cvs)))
    end

  fun sel s =
    (CssSelect.parse s)
    handle CssSelect.SelectorError msg =>
      raise CssPos.CssError {
        category = CssPos.Selector,
        code = "E_SELECTOR",
        message = msg,
        span = CssPos.emptySpan,
        context = NONE
      }

  fun decl (name, value) : CssSyntax.declaration = {
    name = name,
    value = trimCvs (CssSyntax.parseComponentValues value),
    important = false
  }

  fun importantDecl (name, value) : CssSyntax.declaration = {
    name = name,
    value = trimCvs (CssSyntax.parseComponentValues value),
    important = true
  }

  fun customProp (name, value) : CssSyntax.declaration =
    let
      val key = if String.isPrefix "--" name then name else "--" ^ name
    in
      decl (key, value)
    end

  fun decls pairs = List.map decl pairs

  fun rule (s, ds) = CssSheet.StyleRule {selectors = sel s, declarations = ds}

  fun ruleWith (sels, ds) = CssSheet.StyleRule {selectors = sels, declarations = ds}

  fun rules entries =
    List.map (fn (s, ds) => rule (s, decls ds)) entries

  fun media (q, items) =
    CssSheet.MediaRule {query = CssMedia.parseString q, items = items}

  fun supports (cond, items) =
    CssSheet.SupportsRule {
      condition = trimCvs (CssSyntax.parseComponentValues cond),
      items = items
    }

  fun namespace (pfx, uri) = CssSheet.NamespaceRule {prefix = pfx, uri = uri}

  fun importRule (uri, mediaOpt) =
    CssSheet.ImportRule {
      uri = uri,
      query = Option.map CssMedia.parseString mediaOpt
    }

  fun splitTopCommas (cvs : CssSyntax.component_value list) : CssSyntax.component_value list list =
    let
      fun loop ([], curRev, accRev) = List.rev (List.rev curRev :: accRev)
        | loop (CssSyntax.Token CssSyntax.Comma :: rest, curRev, accRev) =
            loop (rest, [], List.rev curRev :: accRev)
        | loop (cv :: rest, curRev, accRev) = loop (rest, cv :: curRev, accRev)
    in
      loop (cvs, [], [])
    end

  fun findLastDesc (target : string, ds : CssSyntax.declaration list) : CssSyntax.component_value list option =
    let
      val t = Ascii.toLower target
      fun loop ([], acc) = acc
        | loop ((d : CssSyntax.declaration) :: rest, acc) =
            if Ascii.toLower (#name d) = t then loop (rest, SOME (#value d))
            else loop (rest, acc)
    in
      loop (ds, NONE)
    end

  fun fontFace ds =
    let
      fun extractFamily cvs =
        case trimCvs cvs of
            [CssSyntax.Token (CssSyntax.String s)] => s
          | other => CssSyntax.formatValues other
      fun extractSrc cvs =
        List.mapPartial (fn seg =>
          let val t = trimCvs seg
          in if List.null t then NONE else SOME (CssSyntax.formatValues t) end)
          (splitTopCommas cvs)
    in
      CssSheet.FontFaceRule {
        family = Option.map extractFamily (findLastDesc ("font-family", ds)),
        src = case findLastDesc ("src", ds) of NONE => [] | SOME v => extractSrc v,
        weight = Option.map (CssSyntax.formatValues o trimCvs) (findLastDesc ("font-weight", ds)),
        style = Option.map (CssSyntax.formatValues o trimCvs) (findLastDesc ("font-style", ds)),
        unicodeRange = Option.map (CssSyntax.formatValues o trimCvs) (findLastDesc ("unicode-range", ds)),
        declarations = ds
      }
    end

  fun keyframes (name, blocks) =
    CssSheet.KeyframesRule {
      name = name,
      blocks = List.map (fn (stops, ds) => {stops = stops, declarations = ds}) blocks
    }

  fun sheet items = items
end
