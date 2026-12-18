(* DOM-agnostic CSS Cascading and Inheritance Level 4 functor over any
   `DOM_TREE` (`lib/xml`, `lib/html`, etc.).

   Implements: CSS_CASCADE_DOM *)
functor CssCascadeFn (Dom : DOM_TREE) :>
  CSS_CASCADE_DOM where type document = Dom.document and type elem_cursor = Dom.elem_cursor =
struct
  structure Sel = CssSelectFn (Dom)
  structure C = CssCascadeCore

  type document = Dom.document
  type elem_cursor = Dom.elem_cursor

  fun bestMatchingSpec
      (env : CssSelect.match_env,
       sels : CssSelect.selector_list,
       cur : elem_cursor)
      : CssSelect.specificity option =
    let
      val specs = CssSelect.specificityOf sels
      fun loop ([], _, best) = best
        | loop (_, [], best) = best
        | loop (sel :: ss, sp :: sps, best) =
            if Sel.matches env ([sel], cur) then
              let
                val best' =
                  case best of
                      NONE => SOME sp
                    | SOME b =>
                        (case CssSelect.compareSpecificity (sp, b) of
                             GREATER => SOME sp
                           | _ => SOME b)
              in
                loop (ss, sps, best')
              end
            else loop (ss, sps, best)
    in
      loop (sels, specs, NONE)
    end

  fun flattenAll (cfg : CssCascade.config, extraAuthorSheets : CssSheet.t list) =
    let
      val orderRef = ref 1
      val uaFlat =
        List.concat (List.map (fn sh =>
          C.flattenSheet (cfg, C.OriginUA, #matchEnv cfg, [], 0, orderRef, sh))
          (#userAgentSheets cfg))
      val authorFlat =
        List.concat (List.map (fn sh =>
          C.flattenSheet (cfg, C.OriginAuthorSheet, #matchEnv cfg, [], 0, orderRef, sh))
          (#authorSheets cfg @ extraAuthorSheets))
    in
      uaFlat @ authorFlat
    end

  fun cascadeDocument (cfg : CssCascade.config) (doc : document) : CssCascade.computed_style vector =
    let
      val docSheets = List.map CssSheet.parse (Dom.embeddedStyleTexts doc)
      val allFlat = flattenAll (cfg, docSheets)

      fun walkCursor (cur : elem_cursor, parentOpt : C.computed_style option, accRev : C.computed_style list)
          : C.computed_style list =
        let
          val st =
            C.computeElementStyle
              (cfg, allFlat,
               fn (env, sels) => bestMatchingSpec (env, sels, cur),
               Dom.attributes cur,
               Dom.inlineStyle cur,
               parentOpt)
          val acc1 = st :: accRev
        in
          List.foldl (fn (childCur, a) => walkCursor (childCur, SOME st, a))
            acc1 (Dom.childElements cur)
        end
    in
      case Dom.rootElement doc of
          NONE => Vector.fromList []
        | SOME rootCur => Vector.fromList (List.rev (walkCursor (rootCur, NONE, [])))
    end

  fun ancestorsRootFirst (cur : elem_cursor) : elem_cursor list =
    let
      fun lp (c, acc) =
        case Dom.parent c of
            NONE => c :: acc
          | SOME p => lp (p, c :: acc)
    in
      lp (cur, [])
    end

  fun cascadeElement (cfg : CssCascade.config) (cur : elem_cursor) : CssCascade.computed_style =
    let
      val allFlat = flattenAll (cfg, [])
      val chain = ancestorsRootFirst cur
      fun step (c, parentOpt) =
        SOME (C.computeElementStyle
                (cfg, allFlat,
                 fn (env, sels) => bestMatchingSpec (env, sels, c),
                 Dom.attributes c,
                 Dom.inlineStyle c,
                 parentOpt))
    in
      case List.foldl step NONE chain of
          SOME st => st
        | NONE =>
            C.computeElementStyle
              (cfg, allFlat,
               fn (env, sels) => bestMatchingSpec (env, sels, cur),
               Dom.attributes cur,
               Dom.inlineStyle cur,
               NONE)
    end
end
