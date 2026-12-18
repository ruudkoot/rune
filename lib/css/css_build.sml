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

  fun findDesc (target : string, ds : CssSyntax.declaration list) : string option =
    let
      val t = Ascii.toLower target
    in
      case List.find (fn d => Ascii.toLower (#name d) = t) ds of
          NONE => NONE
        | SOME d => SOME (CssSyntax.formatValues (#value d))
    end

  fun fontFace ds =
    CssSheet.FontFaceRule {
      family = findDesc ("font-family", ds),
      src =
        case findDesc ("src", ds) of
            NONE => []
          | SOME s => [s],
      weight = findDesc ("font-weight", ds),
      style = findDesc ("font-style", ds),
      unicodeRange = findDesc ("unicode-range", ds),
      declarations = ds
    }

  fun keyframes (name, blocks) =
    CssSheet.KeyframesRule {
      name = name,
      blocks = List.map (fn (stops, ds) => {stops = stops, declarations = ds}) blocks
    }

  fun sheet items = items
end
