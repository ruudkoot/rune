(* Internal shared engine for CSS Cascading and Inheritance Level 4
   (used by `CssCascade` and `CssCascadeFn`). *)
structure CssCascadeCore =
struct
  type property_spec = {
    name : string,
    inherited : bool,
    initial : string
  }

  type 'a smap = 'a StringMap.map
  val mapInsert = StringMap.insert
  val mapFind = StringMap.find
  val mapToList = StringMap.toList
  val mapFoldl = StringMap.foldli

  val asciiLower = Ascii.toLower

  fun isCustomProp (name : string) : bool =
    String.isPrefix "--" name

  fun isWsCv (CssSyntax.Token CssSyntax.Whitespace) = true
    | isWsCv _ = false

  fun dropWs [] = []
    | dropWs (cv :: rest) = if isWsCv cv then dropWs rest else cv :: rest

  fun trimWs cvs = List.rev (dropWs (List.rev (dropWs cvs)))

  (* ---- Property registry ---- *)

  type registry = property_spec smap

  val emptyRegistry : registry = StringMap.empty

  fun register (spec : property_spec) (reg : registry) : registry =
    let
      val key = asciiLower (#name spec)
      val normSpec = {name = key, inherited = #inherited spec, initial = #initial spec}
    in
      mapInsert (reg, key, normSpec)
    end

  fun registerAll (specs : property_spec list) (reg : registry) : registry =
    List.foldl (fn (spec, acc) => register spec acc) reg specs

  fun lookupProperty (reg : registry, name : string) : property_spec option =
    mapFind (reg, asciiLower name)

  val corePropertySpecs : property_spec list = [
    (* Inherited standard CSS properties *)
    {name = "color", inherited = true, initial = "black"},
    {name = "font-family", inherited = true, initial = "sans-serif"},
    {name = "font-size", inherited = true, initial = "medium"},
    {name = "font-weight", inherited = true, initial = "normal"},
    {name = "font-style", inherited = true, initial = "normal"},
    {name = "font-variant", inherited = true, initial = "normal"},
    {name = "font-stretch", inherited = true, initial = "normal"},
    {name = "font-size-adjust", inherited = true, initial = "none"},
    {name = "line-height", inherited = true, initial = "normal"},
    {name = "letter-spacing", inherited = true, initial = "normal"},
    {name = "word-spacing", inherited = true, initial = "normal"},
    {name = "direction", inherited = true, initial = "ltr"},
    {name = "white-space", inherited = true, initial = "normal"},
    {name = "visibility", inherited = true, initial = "visible"},
    {name = "cursor", inherited = true, initial = "auto"},
    {name = "writing-mode", inherited = true, initial = "horizontal-tb"},

    (* Non-inherited standard CSS box/visual properties *)
    {name = "opacity", inherited = false, initial = "1"},
    {name = "display", inherited = false, initial = "inline"},
    {name = "overflow", inherited = false, initial = "visible"},
    {name = "overflow-x", inherited = false, initial = "visible"},
    {name = "overflow-y", inherited = false, initial = "visible"},
    {name = "clip", inherited = false, initial = "auto"},
    {name = "filter", inherited = false, initial = "none"},
    {name = "transform", inherited = false, initial = "none"},
    {name = "transform-origin", inherited = false, initial = "0 0"},
    {name = "unicode-bidi", inherited = false, initial = "normal"},
    {name = "text-decoration", inherited = false, initial = "none"},
    {name = "mix-blend-mode", inherited = false, initial = "normal"},
    {name = "isolation", inherited = false, initial = "auto"},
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

  val coreRegistry : registry = registerAll corePropertySpecs emptyRegistry

  type config = {
    registry : registry,
    media : CssMedia.env,
    matchEnv : CssSelect.match_env,
    userAgentSheets : CssSheet.t list,
    authorSheets : CssSheet.t list,
    importResolver : (string -> string option) option,
    presAttrNames : string list -> string list
  }

  val defaultConfig : config = {
    registry = coreRegistry,
    media = CssMedia.defaultEnv,
    matchEnv = CssSelect.defaultMatchEnv,
    userAgentSheets = [],
    authorSheets = [],
    importResolver = NONE,
    presAttrNames = fn _ => []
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

  fun allCustom (st : computed_style) : (string * string) list =
    mapToList (#customs st)

  fun allProperties (st : computed_style) : (string * string) list =
    mapToList (#props st)

  fun toList (st : computed_style) : (string * string) list =
    allCustom st @ allProperties st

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
        mapFoldl (fn (k, cvs, acc) => mapInsert (acc, k, collectVarDeps (cvs, []))) StringMap.empty rawMap

      fun getDeps node =
        case mapFind (depsMap, node) of
            SOME ds => ds
          | NONE => []

      fun canReachSelf target =
        let
          val visited = ref (StringMap.empty : unit smap)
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
        StringMap.empty rawMap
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
          StringMap.empty customs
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
                 let val acc' = if opWord = "and" then acc andalso b else acc orelse b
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

  fun sortCandidatesDesc (xs : candidate list) : candidate list =
    ListSort.sort (fn (x, y) => compareCandidate (y, x)) xs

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

  fun extractPresAttrDecls (cfg : config, attrs : (string option * string * string) list)
      : CssSyntax.declaration list =
    let
      val unprefixed =
        List.filter (fn (uriOpt, _, _) => not (Option.isSome uriOpt)) attrs
      val allowedNames = #presAttrNames cfg (List.map (fn (_, lname, _) => lname) unprefixed)
      val allowedSet =
        List.foldl (fn (n, m) => mapInsert (m, asciiLower n, ())) StringMap.empty allowedNames
      fun toDecl (_, lname, value) : CssSyntax.declaration option =
        let val lo = asciiLower lname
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

  fun computeElementStyle
      (cfg : config,
       flatRules : flat_rule list,
       matchRule : CssSelect.match_env * CssSelect.selector_list -> CssSelect.specificity option,
       attrs : (string option * string * string) list,
       inlineStyleOpt : string option,
       parentOpt : computed_style option)
      : computed_style =
    let
      val reg = #registry cfg
      val declIdxRef = ref 0

      val presDecls = extractPresAttrDecls (cfg, attrs)
      val (std0, cust0) =
        addDeclCandidates (OriginPresHint, zeroSpec, 0, presDecls, declIdxRef, StringMap.empty, StringMap.empty)

      val (std1, cust1) =
        List.foldl (fn (fr : flat_rule, (sm, cm)) =>
          case matchRule (#matchEnv fr, #selectors fr) of
              NONE => (sm, cm)
            | SOME sp =>
                addDeclCandidates (#origin fr, sp, #ruleOrder fr, #declarations fr,
                                   declIdxRef, sm, cm))
          (std0, cust0) flatRules

      val (std2, cust2) =
        case inlineStyleOpt of
            NONE => (std1, cust1)
          | SOME rawStyle =>
              let val inlineDecls = CssSyntax.parseDeclarations rawStyle
              in
                addDeclCandidates (OriginAuthorInline, zeroSpec, 0, inlineDecls,
                                   declIdxRef, std1, cust1)
              end

      val parentCustoms : string smap =
        case parentOpt of
            NONE => StringMap.empty
          | SOME p => #customs p

      val parentCustomCvs : CssSyntax.component_value list smap =
        mapFoldl (fn (k, v, acc) =>
          mapInsert (acc, k, trimWs (CssSyntax.parseComponentValues v)))
          StringMap.empty parentCustoms

      fun resolveCascadedCustom (k : string, cands : candidate list, acc : CssSyntax.component_value list smap) =
        let
          val sorted = sortCandidatesDesc cands
          fun pickFrom [] = acc
            | pickFrom (c :: rest) =
                (case CssValue.parseCssWide (#value c) of
                     SOME CssValue.Initial => acc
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

      val rawCustomMap : CssSyntax.component_value list smap =
        let
          val baseWithoutOverridden =
            mapFoldl (fn (k, v, acc) =>
              if Option.isSome (mapFind (cust2, k)) then acc
              else mapInsert (acc, k, v))
              StringMap.empty parentCustomCvs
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
          StringMap.empty rawCustomMap

      val resolvedCustomCvs : CssSyntax.component_value list smap =
        mapFoldl (fn (k, s, acc) =>
          mapInsert (acc, k, trimWs (CssSyntax.parseComponentValues s)))
          StringMap.empty resolvedCustoms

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
                      (case resolveCvsWithGraph (resolvedCustomCvs, StringMap.empty, #value c) of
                           NONE => accM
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
          end) StringMap.empty sm

      val stdFinal = expandPendingShorthands std2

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
                          (case resolveCvsWithGraph (resolvedCustomCvs, StringMap.empty, #value c) of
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

      val props0 : string smap =
        mapFoldl (fn (propName, _, acc) =>
          case resolveProp (propName, mapFind (stdFinal, propName)) of
              SOME v => mapInsert (acc, propName, v)
            | NONE => acc)
          StringMap.empty reg

      val props1 : string smap =
        mapFoldl (fn (propName, cands, acc) =>
          if Option.isSome (mapFind (reg, propName)) then acc
          else
            (case resolveProp (propName, SOME cands) of
                 SOME v => mapInsert (acc, propName, v)
               | NONE => acc))
          props0 stdFinal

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
end
