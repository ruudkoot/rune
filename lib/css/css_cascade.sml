(* CSS Cascading and Inheritance Level 4 engine with built-in SVG 1.1/2
   property registry and cycle-checked --*/var(...) substitution
   (docs/plans/lib/svg.md, M5). *)

(* Implements: CSS_CASCADE *)
structure CssCascade :> CSS_CASCADE =
struct
  type property_spec = {
    name : string,
    inherited : bool,
    initial : string
  }

  (* ---- Small deterministic immutable AVL map keyed by string ---- *)

  datatype 'a smap =
      Empty
    | Node of int * string * 'a * 'a smap * 'a smap

  fun height Empty = 0
    | height (Node (h, _, _, _, _)) = h

  fun mkNode (k, v, l, r) =
    let
      val hl = height l
      val hr = height r
    in
      Node ((if hl > hr then hl else hr) + 1, k, v, l, r)
    end

  fun balance (k, v, l, r) =
    let
      val hl = height l
      val hr = height r
    in
      if hl > hr + 1 then
        (case l of
           Node (_, lk, lv, ll, lr) =>
             if height ll >= height lr then
               mkNode (lk, lv, ll, mkNode (k, v, lr, r))
             else
               (case lr of
                  Node (_, lrk, lrv, lrl, lrr) =>
                    mkNode (lrk, lrv, mkNode (lk, lv, ll, lrl), mkNode (k, v, lrr, r))
                | Empty => mkNode (k, v, l, r))
         | Empty => mkNode (k, v, l, r))
      else if hr > hl + 1 then
        (case r of
           Node (_, rk, rv, rl, rr) =>
             if height rr >= height rl then
               mkNode (rk, rv, mkNode (k, v, l, rl), rr)
             else
               (case rl of
                  Node (_, rlk, rlv, rll, rlr) =>
                    mkNode (rlk, rlv, mkNode (k, v, l, rll), mkNode (rk, rv, rlr, rr))
                | Empty => mkNode (k, v, l, r))
         | Empty => mkNode (k, v, l, r))
      else mkNode (k, v, l, r)
    end

  fun mapInsert (m : 'a smap, k : string, v : 'a) : 'a smap =
    case m of
      Empty => Node (1, k, v, Empty, Empty)
    | Node (_, nk, nv, l, r) =>
        (case String.compare (k, nk) of
           LESS => balance (nk, nv, mapInsert (l, k, v), r)
         | GREATER => balance (nk, nv, l, mapInsert (r, k, v))
         | EQUAL => mkNode (k, v, l, r))

  fun mapFind (m : 'a smap, k : string) : 'a option =
    case m of
      Empty => NONE
    | Node (_, nk, nv, l, r) =>
        (case String.compare (k, nk) of
           LESS => mapFind (l, k)
         | GREATER => mapFind (r, k)
         | EQUAL => SOME nv)

  fun mapToList (m : 'a smap) : (string * 'a) list =
    let
      fun go (Empty, acc) = acc
        | go (Node (_, k, v, l, r), acc) = go (l, (k, v) :: go (r, acc))
    in
      go (m, [])
    end

  fun mapFoldl (f : string * 'a * 'b -> 'b) (init : 'b) (m : 'a smap) : 'b =
    case m of
      Empty => init
    | Node (_, k, v, l, r) =>
        let
          val a1 = mapFoldl f init l
          val a2 = f (k, v, a1)
        in
          mapFoldl f a2 r
        end

  (* ---- Small helpers ---- *)

  fun asciiLowerChar c =
    if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c

  fun asciiLower s =
    CharVector.tabulate (String.size s, fn i => asciiLowerChar (String.sub (s, i)))

  fun isCustomProp (name : string) : bool =
    String.isPrefix "--" name

  fun isWsCv (CssSyntax.Token CssSyntax.Whitespace) = true
    | isWsCv _ = false

  fun dropWs [] = []
    | dropWs (cv :: rest) = if isWsCv cv then dropWs rest else cv :: rest

  fun trimWs cvs = List.rev (dropWs (List.rev (dropWs cvs)))

  (* ---- Property registry ---- *)

  type registry = property_spec smap

  val emptyRegistry : registry = Empty

  fun register (spec : property_spec) (reg : registry) : registry =
    let
      val key = asciiLower (#name spec)
      val normSpec = {name = key, inherited = #inherited spec, initial = #initial spec}
    in
      mapInsert (reg, key, normSpec)
    end

  fun lookupProperty (reg : registry, name : string) : property_spec option =
    mapFind (reg, asciiLower name)

  val svgPropertySpecs : property_spec list = [
    (* Inherited SVG 1.1 + SVG 2 + core CSS properties *)
    {name = "fill", inherited = true, initial = "black"},
    {name = "fill-rule", inherited = true, initial = "nonzero"},
    {name = "fill-opacity", inherited = true, initial = "1"},
    {name = "stroke", inherited = true, initial = "none"},
    {name = "stroke-width", inherited = true, initial = "1"},
    {name = "stroke-opacity", inherited = true, initial = "1"},
    {name = "stroke-linecap", inherited = true, initial = "butt"},
    {name = "stroke-linejoin", inherited = true, initial = "miter"},
    {name = "stroke-miterlimit", inherited = true, initial = "4"},
    {name = "stroke-dasharray", inherited = true, initial = "none"},
    {name = "stroke-dashoffset", inherited = true, initial = "0"},
    {name = "paint-order", inherited = true, initial = "normal"},
    {name = "marker", inherited = true, initial = "none"},
    {name = "marker-start", inherited = true, initial = "none"},
    {name = "marker-mid", inherited = true, initial = "none"},
    {name = "marker-end", inherited = true, initial = "none"},
    {name = "color", inherited = true, initial = "black"},
    {name = "color-interpolation", inherited = true, initial = "sRGB"},
    {name = "color-interpolation-filters", inherited = true, initial = "linearRGB"},
    {name = "color-rendering", inherited = true, initial = "auto"},
    {name = "shape-rendering", inherited = true, initial = "auto"},
    {name = "text-rendering", inherited = true, initial = "auto"},
    {name = "image-rendering", inherited = true, initial = "auto"},
    {name = "font-family", inherited = true, initial = "sans-serif"},
    {name = "font-size", inherited = true, initial = "medium"},
    {name = "font-weight", inherited = true, initial = "normal"},
    {name = "font-style", inherited = true, initial = "normal"},
    {name = "font-variant", inherited = true, initial = "normal"},
    {name = "font-stretch", inherited = true, initial = "normal"},
    {name = "font-size-adjust", inherited = true, initial = "none"},
    {name = "line-height", inherited = true, initial = "normal"},
    {name = "text-anchor", inherited = true, initial = "start"},
    {name = "letter-spacing", inherited = true, initial = "normal"},
    {name = "word-spacing", inherited = true, initial = "normal"},
    {name = "writing-mode", inherited = true, initial = "horizontal-tb"},
    {name = "direction", inherited = true, initial = "ltr"},
    {name = "white-space", inherited = true, initial = "normal"},
    {name = "visibility", inherited = true, initial = "visible"},
    {name = "clip-rule", inherited = true, initial = "nonzero"},
    {name = "cursor", inherited = true, initial = "auto"},
    {name = "pointer-events", inherited = true, initial = "visiblePainted"},
    {name = "glyph-orientation-horizontal", inherited = true, initial = "0deg"},
    {name = "glyph-orientation-vertical", inherited = true, initial = "auto"},
    {name = "kerning", inherited = true, initial = "auto"},

    (* Non-inherited SVG 1.1 + SVG 2 + core CSS properties *)
    {name = "opacity", inherited = false, initial = "1"},
    {name = "display", inherited = false, initial = "inline"},
    {name = "overflow", inherited = false, initial = "visible"},
    {name = "overflow-x", inherited = false, initial = "visible"},
    {name = "overflow-y", inherited = false, initial = "visible"},
    {name = "clip-path", inherited = false, initial = "none"},
    {name = "clip", inherited = false, initial = "auto"},
    {name = "mask", inherited = false, initial = "none"},
    {name = "mask-type", inherited = false, initial = "luminance"},
    {name = "filter", inherited = false, initial = "none"},
    {name = "transform", inherited = false, initial = "none"},
    {name = "transform-origin", inherited = false, initial = "0 0"},
    {name = "transform-box", inherited = false, initial = "view-box"},
    {name = "vector-effect", inherited = false, initial = "none"},
    {name = "dominant-baseline", inherited = false, initial = "auto"},
    {name = "alignment-baseline", inherited = false, initial = "auto"},
    {name = "baseline-shift", inherited = false, initial = "0"},
    {name = "unicode-bidi", inherited = false, initial = "normal"},
    {name = "text-decoration", inherited = false, initial = "none"},
    {name = "mix-blend-mode", inherited = false, initial = "normal"},
    {name = "isolation", inherited = false, initial = "auto"},
    {name = "stop-color", inherited = false, initial = "black"},
    {name = "stop-opacity", inherited = false, initial = "1"},
    {name = "flood-color", inherited = false, initial = "black"},
    {name = "flood-opacity", inherited = false, initial = "1"},
    {name = "lighting-color", inherited = false, initial = "white"},
    {name = "enable-background", inherited = false, initial = "accumulate"},
    {name = "background-color", inherited = false, initial = "transparent"},
    {name = "width", inherited = false, initial = "auto"},
    {name = "height", inherited = false, initial = "auto"},
    {name = "margin-top", inherited = false, initial = "0"},
    {name = "margin-right", inherited = false, initial = "0"},
    {name = "margin-bottom", inherited = false, initial = "0"},
    {name = "margin-left", inherited = false, initial = "0"},
    {name = "padding-top", inherited = false, initial = "0"},
    {name = "padding-right", inherited = false, initial = "0"},
    {name = "padding-bottom", inherited = false, initial = "0"},
    {name = "padding-left", inherited = false, initial = "0"},
    {name = "border-top-width", inherited = false, initial = "medium"},
    {name = "border-right-width", inherited = false, initial = "medium"},
    {name = "border-bottom-width", inherited = false, initial = "medium"},
    {name = "border-left-width", inherited = false, initial = "medium"},
    {name = "border-top-style", inherited = false, initial = "none"},
    {name = "border-right-style", inherited = false, initial = "none"},
    {name = "border-bottom-style", inherited = false, initial = "none"},
    {name = "border-left-style", inherited = false, initial = "none"},
    {name = "border-top-color", inherited = false, initial = "currentcolor"},
    {name = "border-right-color", inherited = false, initial = "currentcolor"},
    {name = "border-bottom-color", inherited = false, initial = "currentcolor"},
    {name = "border-left-color", inherited = false, initial = "currentcolor"}
  ]

  val svgRegistry : registry =
    List.foldl (fn (spec, acc) => register spec acc) emptyRegistry svgPropertySpecs

  val svgPresAttrSet : unit smap =
    let
      val names = [
        "fill", "fill-rule", "fill-opacity",
        "stroke", "stroke-width", "stroke-opacity",
        "stroke-linecap", "stroke-linejoin", "stroke-miterlimit",
        "stroke-dasharray", "stroke-dashoffset", "paint-order",
        "marker", "marker-start", "marker-mid", "marker-end",
        "color", "color-interpolation", "color-interpolation-filters",
        "color-rendering", "shape-rendering", "text-rendering", "image-rendering",
        "font", "font-family", "font-size", "font-weight", "font-style",
        "font-variant", "font-stretch", "font-size-adjust",
        "text-anchor", "letter-spacing", "word-spacing",
        "writing-mode", "direction", "unicode-bidi", "white-space",
        "visibility", "display", "opacity", "overflow", "clip", "clip-path", "clip-rule",
        "mask", "mask-type", "filter", "transform", "transform-origin", "transform-box",
        "vector-effect", "dominant-baseline", "alignment-baseline", "baseline-shift",
        "text-decoration", "mix-blend-mode", "isolation",
        "stop-color", "stop-opacity", "flood-color", "flood-opacity", "lighting-color",
        "enable-background", "cursor", "pointer-events",
        "glyph-orientation-horizontal", "glyph-orientation-vertical", "kerning"
      ]
    in
      List.foldl (fn (n, m) => mapInsert (m, n, ())) Empty names
    end

  fun defaultPresAttrNames (names : string list) : string list =
    List.filter (fn n => Option.isSome (mapFind (svgPresAttrSet, asciiLower n))) names

  type config = {
    registry : registry,
    media : CssMedia.env,
    matchEnv : CssSelect.match_env,
    userAgentSheets : CssSheet.t list,
    authorSheets : CssSheet.t list,
    importResolver : (string -> string option) option,
    presAttrNames : string list -> string list
  }

  val defaultSvgConfig : config = {
    registry = svgRegistry,
    media = CssMedia.defaultEnv,
    matchEnv = CssSelect.defaultMatchEnv,
    userAgentSheets = [],
    authorSheets = [],
    importResolver = NONE,
    presAttrNames = defaultPresAttrNames
  }

  type computed_style = {
    props : string smap,
    customs : string smap
  }

  fun get (st : computed_style, name : string) : string option =
    if isCustomProp name then mapFind (#customs st, name)
    else mapFind (#props st, asciiLower name)

  fun getCustom (st : computed_style, name : string) : string option =
    mapFind (#customs st, name)

  fun toList (st : computed_style) : (string * string) list =
    mapToList (#customs st) @ mapToList (#props st)

  (* ---- Custom property var(...) parser and cycle-checked resolution ---- *)

  fun parseVarArgs (args : CssSyntax.component_value list)
      : (string * CssSyntax.component_value list option) option =
    case dropWs args of
      CssSyntax.Token (CssSyntax.Ident propName) :: rest =>
        if not (isCustomProp propName) then NONE
        else
          (case dropWs rest of
             [] => SOME (propName, NONE)
           | CssSyntax.Token CssSyntax.Comma :: fbCvs => SOME (propName, SOME (trimWs fbCvs))
           | _ => NONE)
    | _ => NONE

  fun collectVarDeps (cvs : CssSyntax.component_value list, accRev : string list) : string list =
    List.foldl (fn (cv, acc) =>
      case cv of
        CssSyntax.FunctionBlock {name, args} =>
          if asciiLower name = "var" then
            (case parseVarArgs args of
               SOME (propName, NONE) => propName :: acc
             | SOME (propName, SOME fb) => collectVarDeps (fb, propName :: acc)
             | NONE => collectVarDeps (args, acc))
          else collectVarDeps (args, acc)
      | CssSyntax.ParenBlock inner => collectVarDeps (inner, acc)
      | CssSyntax.BracketBlock inner => collectVarDeps (inner, acc)
      | CssSyntax.CurlyBlock inner => collectVarDeps (inner, acc)
      | CssSyntax.Token _ => acc)
      accRev cvs

  fun containsVarCall (cvs : CssSyntax.component_value list) : bool =
    List.exists (fn cv =>
      case cv of
        CssSyntax.FunctionBlock {name, args} =>
          asciiLower name = "var" orelse containsVarCall args
      | CssSyntax.ParenBlock inner => containsVarCall inner
      | CssSyntax.BracketBlock inner => containsVarCall inner
      | CssSyntax.CurlyBlock inner => containsVarCall inner
      | CssSyntax.Token _ => false) cvs

  fun findCyclicVars (rawMap : CssSyntax.component_value list smap) : unit smap =
    let
      val depsMap : string list smap =
        mapFoldl (fn (k, cvs, acc) => mapInsert (acc, k, collectVarDeps (cvs, []))) Empty rawMap

      fun getDeps node =
        case mapFind (depsMap, node) of
          SOME ds => ds
        | NONE => []

      fun canReachSelf target =
        let
          val visited = ref (Empty : unit smap)
          fun dfs node =
            List.exists (fn nxt =>
              if nxt = target then true
              else if Option.isSome (mapFind (!visited, nxt)) then false
              else (visited := mapInsert (!visited, nxt, ()); dfs nxt))
              (getDeps node)
        in
          dfs target
        end
    in
      mapFoldl (fn (k, _, acc) =>
        if canReachSelf k then mapInsert (acc, k, ()) else acc)
        Empty rawMap
    end

  val maxVarDepth = 64
  val maxVarTokens = 4096

  fun resolveCvsWithGraph
      (rawMap : CssSyntax.component_value list smap,
       cyclicSet : unit smap,
       cvs : CssSyntax.component_value list)
      : CssSyntax.component_value list option =
    let
      val budget = ref maxVarTokens

      fun spend n =
        if !budget < n then false
        else (budget := !budget - n; true)

      fun substList (depth : int, xs : CssSyntax.component_value list)
          : CssSyntax.component_value list option =
        if depth > maxVarDepth then NONE
        else
          let
            fun loop ([], accRev) = SOME (List.rev accRev)
              | loop (cv :: rest, accRev) =
                  (case cv of
                     CssSyntax.FunctionBlock {name, args} =>
                       if asciiLower name = "var" then
                         (case parseVarArgs args of
                            NONE => NONE
                          | SOME (propName, fbOpt) =>
                              let
                                fun tryFallback () =
                                  case fbOpt of
                                    NONE => NONE
                                  | SOME fb => substList (depth + 1, fb)
                                val replacedOpt =
                                  if Option.isSome (mapFind (cyclicSet, propName)) then
                                    tryFallback ()
                                  else
                                    (case mapFind (rawMap, propName) of
                                       NONE => tryFallback ()
                                     | SOME targetCvs =>
                                         (case substList (depth + 1, targetCvs) of
                                            SOME r => SOME r
                                          | NONE => tryFallback ()))
                              in
                                case replacedOpt of
                                  NONE => NONE
                                | SOME r =>
                                    if spend (List.length r + 1) then
                                      loop (rest, List.revAppend (r, accRev))
                                    else NONE
                              end)
                       else
                         (case substList (depth + 1, args) of
                            NONE => NONE
                          | SOME args' =>
                              if spend 1 then
                                loop (rest, CssSyntax.FunctionBlock {name = name, args = args'} :: accRev)
                              else NONE)
                   | CssSyntax.ParenBlock inner =>
                       (case substList (depth + 1, inner) of
                          NONE => NONE
                        | SOME inner' =>
                            if spend 1 then loop (rest, CssSyntax.ParenBlock inner' :: accRev)
                            else NONE)
                   | CssSyntax.BracketBlock inner =>
                       (case substList (depth + 1, inner) of
                          NONE => NONE
                        | SOME inner' =>
                            if spend 1 then loop (rest, CssSyntax.BracketBlock inner' :: accRev)
                            else NONE)
                   | CssSyntax.CurlyBlock inner =>
                       (case substList (depth + 1, inner) of
                          NONE => NONE
                        | SOME inner' =>
                            if spend 1 then loop (rest, CssSyntax.CurlyBlock inner' :: accRev)
                            else NONE)
                   | CssSyntax.Token _ =>
                       if spend 1 then loop (rest, cv :: accRev) else NONE)
          in
            loop (xs, [])
          end
    in
      Option.map trimWs (substList (0, cvs))
    end

  fun resolveVars (customs : (string * string) list, vals : CssSyntax.component_value list)
      : CssSyntax.component_value list option =
    let
      val rawMap =
        List.foldl (fn ((k, rawStr), acc) =>
          if isCustomProp k then
            mapInsert (acc, k, trimWs (CssSyntax.parseComponentValues rawStr))
          else acc)
          Empty customs
      val cyclicSet = findCyclicVars rawMap
    in
      resolveCvsWithGraph (rawMap, cyclicSet, vals)
    end

  (* ---- @supports condition evaluation ---- *)

  fun isKnownShorthand (lo : string) : bool =
    lo = "marker" orelse lo = "overflow" orelse lo = "margin" orelse lo = "padding"
    orelse lo = "border" orelse lo = "border-width" orelse lo = "border-style"
    orelse lo = "border-color" orelse lo = "font"

  fun evalSupportsDecl (reg : registry, cvs : CssSyntax.component_value list) : bool =
    case dropWs cvs of
      CssSyntax.Token (CssSyntax.Ident prop) :: rest =>
        (case dropWs rest of
           CssSyntax.Token CssSyntax.Colon :: valCvs =>
             let
               val v = trimWs valCvs
               val known =
                 isCustomProp prop
                 orelse Option.isSome (lookupProperty (reg, prop))
                 orelse isKnownShorthand (asciiLower prop)
             in
               known andalso not (List.null v)
             end
         | _ => false)
    | _ => false

  fun evalSupportsInParens (reg : registry) (cv : CssSyntax.component_value) : bool option =
    case cv of
      CssSyntax.ParenBlock inner =>
        let val trimmed = trimWs inner
        in
          case evalSupportsCond reg trimmed of
            SOME b => SOME b
          | NONE => SOME (evalSupportsDecl (reg, trimmed))
        end
    | CssSyntax.FunctionBlock {name, args} =>
        if asciiLower name = "selector" then
          SOME ((ignore (CssSelect.parseFromValues args); true)
                handle CssSelect.SelectorError _ => false)
        else SOME false
    | _ => NONE

  and evalSupportsCond (reg : registry) (cvs : CssSyntax.component_value list) : bool option =
    case dropWs cvs of
      [] => NONE
    | CssSyntax.Token (CssSyntax.Ident kw) :: rest =>
        if asciiLower kw = "not" then
          (case dropWs rest of
             [p] => Option.map Bool.not (evalSupportsInParens reg p)
           | _ => NONE)
        else NONE
    | first :: rest =>
        (case evalSupportsInParens reg first of
           NONE => NONE
         | SOME b0 =>
             (case dropWs rest of
                [] => SOME b0
              | CssSyntax.Token (CssSyntax.Ident kw) :: afterKw =>
                  let val lo = asciiLower kw
                  in
                    if lo = "and" then evalSupportsChain (reg, "and", afterKw, b0)
                    else if lo = "or" then evalSupportsChain (reg, "or", afterKw, b0)
                    else NONE
                  end
              | _ => NONE))

  and evalSupportsChain (reg : registry, opWord : string, cvs : CssSyntax.component_value list, acc : bool)
      : bool option =
    case dropWs cvs of
      [] => NONE
    | item :: rest =>
        (case evalSupportsInParens reg item of
           NONE => NONE
         | SOME b =>
             let
               val acc' = if opWord = "and" then acc andalso b else acc orelse b
             in
               case dropWs rest of
                 [] => SOME acc'
               | CssSyntax.Token (CssSyntax.Ident kw) :: afterKw =>
                   if asciiLower kw = opWord then evalSupportsChain (reg, opWord, afterKw, acc')
                   else NONE
               | _ => NONE
             end)

  fun evalSupports (reg : registry, condition : CssSyntax.component_value list) : bool =
    case evalSupportsCond reg (trimWs condition) of
      SOME b => b
    | NONE => false

  (* ---- Stylesheet flattening: @media, @supports, @namespace, @import ---- *)

  datatype origin =
      OriginUA
    | OriginUser
    | OriginPresHint
    | OriginAuthorSheet
    | OriginAuthorInline

  type flat_rule = {
    origin : origin,
    matchEnv : CssSelect.match_env,
    selectors : CssSelect.selector_list,
    declarations : CssSyntax.declaration list,
    ruleOrder : int
  }

  val maxImportDepth = 16

  fun updateNsList (nsList : (string option * string) list, pfx : string option, uri : string)
      : (string option * string) list =
    (pfx, uri) :: List.filter (fn (k, _) => k <> pfx) nsList

  fun flattenSheet
      (cfg : config,
       orig : origin,
       baseMatchEnv : CssSelect.match_env,
       visitedImports : string list,
       depth : int,
       orderRef : int ref,
       sheet : CssSheet.t)
      : flat_rule list =
    let
      fun nextOrder () =
        let val n = !orderRef
        in orderRef := n + 1; n end

      fun walk (env : CssSelect.match_env, items : CssSheet.sheet_item list, accRev : flat_rule list)
          : flat_rule list =
        case items of
          [] => accRev
        | CssSheet.NamespaceRule {prefix, uri} :: rest =>
            let
              val env' : CssSelect.match_env = {
                namespaces = updateNsList (#namespaces env, prefix, uri),
                targetId = #targetId env,
                activeStates = #activeStates env
              }
            in
              walk (env', rest, accRev)
            end
        | CssSheet.ImportRule {uri, query} :: rest =>
            let
              val mediaOk =
                case query of
                  NONE => true
                | SOME q => CssMedia.eval (#media cfg) q
              val acc1 =
                if not mediaOk orelse depth >= maxImportDepth
                   orelse List.exists (fn u => u = uri) visitedImports
                then accRev
                else
                  (case #importResolver cfg of
                     NONE => accRev
                   | SOME resolver =>
                       (case resolver uri of
                          NONE => accRev
                        | SOME cssText =>
                            let
                              val imported = CssSheet.parse cssText
                              val flatImp =
                                flattenSheet (cfg, orig, baseMatchEnv, uri :: visitedImports,
                                              depth + 1, orderRef, imported)
                            in
                              List.revAppend (flatImp, accRev)
                            end))
            in
              walk (env, rest, acc1)
            end
        | CssSheet.MediaRule {query, items = sub} :: rest =>
            let
              val acc1 =
                if CssMedia.eval (#media cfg) query then walk (env, sub, accRev)
                else accRev
            in
              walk (env, rest, acc1)
            end
        | CssSheet.SupportsRule {condition, items = sub} :: rest =>
            let
              val acc1 =
                if evalSupports (#registry cfg, condition) then walk (env, sub, accRev)
                else accRev
            in
              walk (env, rest, acc1)
            end
        | CssSheet.StyleRule {selectors, declarations} :: rest =>
            let
              val fr : flat_rule = {
                origin = orig,
                matchEnv = env,
                selectors = selectors,
                declarations = declarations,
                ruleOrder = nextOrder ()
              }
            in
              walk (env, rest, fr :: accRev)
            end
        | _ :: rest => walk (env, rest, accRev)
    in
      List.rev (walk (baseMatchEnv, sheet, []))
    end

  (* Extract embedded <style> stylesheets from an Xml.document in preorder. *)
  fun extractDocumentStyles (doc : Xml.document) : CssSheet.t list =
    let
      fun textOfElement (elem : Xml.element) : string =
        String.concat (List.mapPartial (fn n =>
          case n of
            Xml.Text s => SOME s
          | _ => NONE) (#children elem))

      fun isCssStyleElement (elem : Xml.element) : bool =
        asciiLower (#localName (#name elem)) = "style"
        andalso
        (case List.find (fn {name, ...} =>
                not (Option.isSome (#uri name)) andalso asciiLower (#localName name) = "type")
                (#attributes elem) of
           NONE => true
         | SOME {value, ...} =>
             let val t = asciiLower (String.concat (String.tokens Char.isSpace value))
             in t = "" orelse t = "text/css" end)

      fun walk (elem : Xml.element, accRev : CssSheet.t list) : CssSheet.t list =
        let
          val acc1 =
            if isCssStyleElement elem then
              CssSheet.parse (textOfElement elem) :: accRev
            else accRev
        in
          List.foldl (fn (child, a) =>
            case child of
              Xml.Element e => walk (e, a)
            | _ => a) acc1 (#children elem)
        end
    in
      List.rev (walk (#root doc, []))
    end

  (* ---- Cascade sorting (CSS Cascading and Inheritance Level 4 section 6.1) ---- *)

  type candidate = {
    origin : origin,
    important : bool,
    specificity : CssSelect.specificity,
    order : int,
    declOrder : int,
    value : CssSyntax.component_value list,
    fromShorthand : string option
  }

  (* Higher rank wins. *)
  fun originImportanceRank (orig : origin, important : bool) : int =
    if not important then
      case orig of
        OriginUA => 1
      | OriginUser => 2
      | OriginPresHint => 3
      | OriginAuthorSheet => 4
      | OriginAuthorInline => 5
    else
      case orig of
        OriginPresHint => 6
      | OriginAuthorSheet => 6
      | OriginAuthorInline => 7
      | OriginUser => 8
      | OriginUA => 9

  fun compareCandidate (c1 : candidate, c2 : candidate) : order =
    case Int.compare (originImportanceRank (#origin c1, #important c1),
                      originImportanceRank (#origin c2, #important c2)) of
      EQUAL =>
        (case CssSelect.compareSpecificity (#specificity c1, #specificity c2) of
           EQUAL =>
             (case Int.compare (#order c1, #order c2) of
                EQUAL => Int.compare (#declOrder c1, #declOrder c2)
              | ord => ord)
         | ord => ord)
    | ord => ord

  (* Merge sort ascending; highest precedence is at head of descending list. *)
  fun sortCandidatesDesc (xs : candidate list) : candidate list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            (case compareCandidate (x, y) of
               LESS => y :: merge (x :: xs, ys)
             | _ => x :: merge (xs, y :: ys))
      fun split [] = ([], [])
        | split [x] = ([x], [])
        | split (x :: y :: rest) =
            let val (a, b) = split rest
            in (x :: a, y :: b) end
      fun msort [] = []
        | msort [x] = [x]
        | msort lst =
            let val (a, b) = split lst
            in merge (msort a, msort b) end
    in
      msort xs
    end

  fun bestMatchingSpec (env : CssSelect.match_env, sels : CssSelect.selector_list, cur : XmlCursor.cursor)
      : CssSelect.specificity option =
    let
      val specs = CssSelect.specificityOf sels
      fun loop ([], _, best) = best
        | loop (_, [], best) = best
        | loop (sel :: ss, sp :: sps, best) =
            if CssSelect.matches env ([sel], cur) then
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

  val zeroSpec : CssSelect.specificity = {a = 0, b = 0, c = 0}

  fun addDeclCandidates
      (orig : origin,
       spec : CssSelect.specificity,
       ruleOrder : int,
       decls : CssSyntax.declaration list,
       declIdxRef : int ref,
       stdMap : candidate list smap,
       custMap : candidate list smap)
      : candidate list smap * candidate list smap =
    let
      fun nextDeclOrder () =
        let val n = !declIdxRef
        in declIdxRef := n + 1; n end

      fun pushCand (m, key, c) =
        let val prev = case mapFind (m, key) of SOME ls => ls | NONE => []
        in mapInsert (m, key, c :: prev) end

      fun addOne (decl : CssSyntax.declaration, (sm, cm)) =
        if isCustomProp (#name decl) then
          let
            val c : candidate = {
              origin = orig,
              important = #important decl,
              specificity = spec,
              order = ruleOrder,
              declOrder = nextDeclOrder (),
              value = #value decl,
              fromShorthand = NONE
            }
          in
            (sm, pushCand (cm, #name decl, c))
          end
        else
          let
            val expanded = CssValue.expandShorthand decl
            val isPendingShorthand =
              List.length expanded = 1
              andalso isKnownShorthand (asciiLower (#name decl))
              andalso containsVarCall (#value decl)
          in
            List.foldl (fn (d : CssSyntax.declaration, (smAcc, cmAcc)) =>
              let
                val key = asciiLower (#name d)
                val c : candidate = {
                  origin = orig,
                  important = #important d,
                  specificity = spec,
                  order = ruleOrder,
                  declOrder = nextDeclOrder (),
                  value = #value d,
                  fromShorthand = if isPendingShorthand then SOME key else NONE
                }
              in
                (pushCand (smAcc, key, c), cmAcc)
              end)
              (sm, cm) expanded
          end
    in
      List.foldl addOne (stdMap, custMap) decls
    end

  fun getInlineStyle (elem : Xml.element) : string option =
    case List.find (fn {name, ...} =>
            not (Option.isSome (#uri name)) andalso #localName name = "style")
            (#attributes elem) of
      SOME {value, ...} => SOME value
    | NONE => NONE

  fun extractPresAttrDecls (cfg : config, elem : Xml.element) : CssSyntax.declaration list =
    let
      val unprefixed =
        List.filter (fn {name, ...} => not (Option.isSome (#uri name))) (#attributes elem)
      val allowedNames = #presAttrNames cfg (List.map (fn {name, ...} => #localName name) unprefixed)
      val allowedSet =
        List.foldl (fn (n, m) => mapInsert (m, asciiLower n, ())) Empty allowedNames
      fun toDecl ({name, value, ...} : Xml.attribute) : CssSyntax.declaration option =
        let val lo = asciiLower (#localName name)
        in
          if Option.isSome (mapFind (allowedSet, lo)) then
            SOME {
              name = lo,
              value = trimWs (CssSyntax.parseComponentValues value),
              important = false
            }
          else NONE
        end
    in
      List.mapPartial toDecl unprefixed
    end

  fun isAuthorOrigin orig =
    case orig of
      OriginPresHint => true
    | OriginAuthorSheet => true
    | OriginAuthorInline => true
    | _ => false

  fun pickRevertFallback (winOrig : origin, restCands : candidate list) : candidate option =
    let
      fun lowerOrigin orig =
        if isAuthorOrigin winOrig then orig = OriginUser orelse orig = OriginUA
        else if winOrig = OriginUser then orig = OriginUA
        else false
    in
      List.find (fn c => lowerOrigin (#origin c)) restCands
    end

  (* Compute final style for one element given its parent's computed style. *)
  fun computeElementStyle
      (cfg : config,
       flatRules : flat_rule list,
       cur : XmlCursor.cursor,
       elem : Xml.element,
       parentOpt : computed_style option)
      : computed_style =
    let
      val reg = #registry cfg
      val declIdxRef = ref 0

      (* 1. Presentation attributes (AuthorPresHint, specificity 0,0,0) *)
      val presDecls = extractPresAttrDecls (cfg, elem)
      val (std0, cust0) =
        addDeclCandidates (OriginPresHint, zeroSpec, 0, presDecls, declIdxRef, Empty, Empty)

      (* 2. Matching UA and Author stylesheet rules *)
      val (std1, cust1) =
        List.foldl (fn (fr : flat_rule, (sm, cm)) =>
          case bestMatchingSpec (#matchEnv fr, #selectors fr, cur) of
            NONE => (sm, cm)
          | SOME sp =>
              addDeclCandidates (#origin fr, sp, #ruleOrder fr, #declarations fr,
                                 declIdxRef, sm, cm))
          (std0, cust0) flatRules

      (* 3. Inline style="..." attribute (AuthorInline) *)
      val (std2, cust2) =
        case getInlineStyle elem of
          NONE => (std1, cust1)
        | SOME rawStyle =>
            let val inlineDecls = CssSyntax.parseDeclarations rawStyle
            in
              addDeclCandidates (OriginAuthorInline, zeroSpec, 0, inlineDecls,
                                 declIdxRef, std1, cust1)
            end

      (* 4. Resolve custom properties (`--*`) with inheritance and cycle detection *)
      val parentCustoms : string smap =
        case parentOpt of
          NONE => Empty
        | SOME p => #customs p

      val parentCustomCvs : CssSyntax.component_value list smap =
        mapFoldl (fn (k, v, acc) =>
          mapInsert (acc, k, trimWs (CssSyntax.parseComponentValues v)))
          Empty parentCustoms

      (* Merge cascaded custom properties on top of inherited parent customs. *)
      fun resolveCascadedCustom (k : string, cands : candidate list, acc : CssSyntax.component_value list smap) =
        let
          val sorted = sortCandidatesDesc cands
          fun pickFrom [] = acc
            | pickFrom (c :: rest) =
                (case CssValue.parseCssWide (#value c) of
                   SOME CssValue.Initial => acc (* unset / guaranteed-invalid *)
                 | SOME CssValue.Inherit =>
                     (case mapFind (parentCustomCvs, k) of
                        SOME pv => mapInsert (acc, k, pv)
                      | NONE => acc)
                 | SOME CssValue.Unset =>
                     (case mapFind (parentCustomCvs, k) of
                        SOME pv => mapInsert (acc, k, pv)
                      | NONE => acc)
                 | SOME CssValue.Revert =>
                     (case pickRevertFallback (#origin c, rest) of
                        SOME fb => pickFrom [fb]
                      | NONE =>
                          (case mapFind (parentCustomCvs, k) of
                             SOME pv => mapInsert (acc, k, pv)
                           | NONE => acc))
                 | NONE => mapInsert (acc, k, #value c))
        in
          pickFrom sorted
        end

      (* Start with inherited parent custom properties, then override any declared on this element. *)
      val rawCustomMap : CssSyntax.component_value list smap =
        let
          (* Remove keys that were explicitly set to initial/unset without parent value *)
          val baseWithoutOverridden =
            mapFoldl (fn (k, v, acc) =>
              if Option.isSome (mapFind (cust2, k)) then acc
              else mapInsert (acc, k, v))
              Empty parentCustomCvs
        in
          mapFoldl resolveCascadedCustom baseWithoutOverridden cust2
        end

      val cyclicVars = findCyclicVars rawCustomMap

      val resolvedCustoms : string smap =
        mapFoldl (fn (k, cvs, acc) =>
          if Option.isSome (mapFind (cyclicVars, k)) then acc
          else
            (case resolveCvsWithGraph (rawCustomMap, cyclicVars, cvs) of
               SOME r => mapInsert (acc, k, CssSyntax.formatValues r)
             | NONE => acc))
          Empty rawCustomMap

      (* Build resolved custom map as CVs for substituting into standard properties. *)
      val resolvedCustomCvs : CssSyntax.component_value list smap =
        mapFoldl (fn (k, s, acc) =>
          mapInsert (acc, k, trimWs (CssSyntax.parseComponentValues s)))
          Empty resolvedCustoms

      (* 5. Expand any pending var()-bearing shorthands after var() substitution *)
      fun expandPendingShorthands (sm : candidate list smap) : candidate list smap =
        mapFoldl (fn (k, cands, acc) =>
          let
            val hasPending = List.exists (fn c => Option.isSome (#fromShorthand c)) cands
          in
            if not hasPending then
              let val prev = case mapFind (acc, k) of SOME ls => ls | NONE => []
              in mapInsert (acc, k, cands @ prev) end
            else
              List.foldl (fn (c : candidate, accM) =>
                case #fromShorthand c of
                  NONE =>
                    let val prev = case mapFind (accM, k) of SOME ls => ls | NONE => []
                    in mapInsert (accM, k, c :: prev) end
                | SOME shName =>
                    (case resolveCvsWithGraph (resolvedCustomCvs, Empty, #value c) of
                       NONE => accM (* invalid at computed-value time *)
                     | SOME resolvedVals =>
                         let
                           val synthDecl : CssSyntax.declaration = {
                             name = shName,
                             value = resolvedVals,
                             important = #important c
                           }
                           val expanded = CssValue.expandShorthand synthDecl
                         in
                           List.foldl (fn (d : CssSyntax.declaration, m) =>
                             let
                               val dk = asciiLower (#name d)
                               val nc : candidate = {
                                 origin = #origin c,
                                 important = #important d,
                                 specificity = #specificity c,
                                 order = #order c,
                                 declOrder = #declOrder c,
                                 value = #value d,
                                 fromShorthand = NONE
                               }
                               val prev = case mapFind (m, dk) of SOME ls => ls | NONE => []
                             in
                               mapInsert (m, dk, nc :: prev)
                             end) accM expanded
                         end))
                acc cands
          end) Empty sm

      val stdFinal = expandPendingShorthands std2

      (* 6. Compute final value for every registered and cascaded standard property *)
      fun fallbackValue (propName : string, forceInherit : bool, forceInitial : bool) : string option =
        let
          val specOpt = lookupProperty (reg, propName)
          val parentVal =
            case parentOpt of
              NONE => NONE
            | SOME p => mapFind (#props p, propName)
        in
          if forceInitial then Option.map #initial specOpt
          else if forceInherit then
            (case parentVal of
               SOME pv => SOME pv
             | NONE => Option.map #initial specOpt)
          else
            case specOpt of
              SOME spec =>
                if #inherited spec then
                  (case parentVal of
                     SOME pv => SOME pv
                   | NONE => SOME (#initial spec))
                else SOME (#initial spec)
            | NONE => NONE
        end

      fun resolveProp (propName : string, candsOpt : candidate list option) : string option =
        case candsOpt of
          NONE => fallbackValue (propName, false, false)
        | SOME cands =>
            let
              val sorted = sortCandidatesDesc cands
              fun applyCandidate (c : candidate, rest : candidate list) : string option =
                case CssValue.parseCssWide (#value c) of
                  SOME CssValue.Initial => fallbackValue (propName, false, true)
                | SOME CssValue.Inherit => fallbackValue (propName, true, false)
                | SOME CssValue.Unset => fallbackValue (propName, false, false)
                | SOME CssValue.Revert =>
                    (case pickRevertFallback (#origin c, rest) of
                       SOME fb => applyCandidate (fb, [])
                     | NONE => fallbackValue (propName, false, false))
                | NONE =>
                    if containsVarCall (#value c) then
                      (case resolveCvsWithGraph (resolvedCustomCvs, Empty, #value c) of
                         NONE => fallbackValue (propName, false, false)
                       | SOME substVals =>
                           (case CssValue.parseCssWide substVals of
                              SOME CssValue.Initial => fallbackValue (propName, false, true)
                            | SOME CssValue.Inherit => fallbackValue (propName, true, false)
                            | SOME CssValue.Unset => fallbackValue (propName, false, false)
                            | SOME CssValue.Revert => fallbackValue (propName, false, false)
                            | NONE => SOME (CssSyntax.formatValues substVals)))
                    else
                      SOME (CssSyntax.formatValues (trimWs (#value c)))
            in
              case sorted of
                [] => fallbackValue (propName, false, false)
              | c :: rest => applyCandidate (c, rest)
            end

      (* Populate all registered properties first. *)
      val props0 : string smap =
        mapFoldl (fn (propName, _, acc) =>
          case resolveProp (propName, mapFind (stdFinal, propName)) of
            SOME v => mapInsert (acc, propName, v)
          | NONE => acc)
          Empty reg

      (* Also keep any non-registered cascaded properties. *)
      val props1 : string smap =
        mapFoldl (fn (propName, cands, acc) =>
          if Option.isSome (mapFind (reg, propName)) then acc
          else
            (case resolveProp (propName, SOME cands) of
               SOME v => mapInsert (acc, propName, v)
             | NONE => acc))
          props0 stdFinal

      (* Keep shorthand summary properties (overflow, marker) synchronized with
         their expanded longhands when present in the registry. *)
      val props2 : string smap =
        let
          val m1 =
            case (mapFind (props1, "overflow-x"), mapFind (props1, "overflow-y")) of
              (SOME ox, SOME oy) =>
                if Option.isSome (mapFind (reg, "overflow")) then
                  mapInsert (props1, "overflow", if ox = oy then ox else ox ^ " " ^ oy)
                else props1
            | _ => props1
          val m2 =
            case (mapFind (m1, "marker-start"), mapFind (m1, "marker-mid"), mapFind (m1, "marker-end")) of
              (SOME ms, SOME mm, SOME me) =>
                if Option.isSome (mapFind (reg, "marker")) andalso ms = mm andalso mm = me then
                  mapInsert (m1, "marker", ms)
                else m1
            | _ => m1
        in
          m2
        end
    in
      {props = props2, customs = resolvedCustoms}
    end

  fun cascadeDocument (cfg : config) (doc : Xml.document) : computed_style vector =
    let
      val orderRef = ref 1
      val uaFlat =
        List.concat (List.map (fn sh =>
          flattenSheet (cfg, OriginUA, #matchEnv cfg, [], 0, orderRef, sh))
          (#userAgentSheets cfg))
      val docSheets = extractDocumentStyles doc
      val authorFlat =
        List.concat (List.map (fn sh =>
          flattenSheet (cfg, OriginAuthorSheet, #matchEnv cfg, [], 0, orderRef, sh))
          (#authorSheets cfg @ docSheets))
      val allFlat = uaFlat @ authorFlat

      fun walkCursor (cur : XmlCursor.cursor, parentOpt : computed_style option, accRev : computed_style list)
          : computed_style list =
        case XmlCursor.currentElement cur of
          NONE => accRev
        | SOME elem =>
            let
              val st = computeElementStyle (cfg, allFlat, cur, elem, parentOpt)
              val acc1 = st :: accRev
            in
              List.foldl (fn (childCur, a) => walkCursor (childCur, SOME st, a))
                acc1 (XmlCursor.childElements cur)
            end

      val styles = List.rev (walkCursor (XmlCursor.fromDocument doc, NONE, []))
    in
      Vector.fromList styles
    end
end
