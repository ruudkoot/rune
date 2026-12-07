(* Structured CSS stylesheet AST, lifting from CssSyntax, and Pretty/string
   formatters (docs/plans/lib/svg.md, M5). *)

(* Implements: CSS_SHEET *)
structure CssSheet : CSS_SHEET =
struct
  type style_rule = {
    selectors : CssSelect.selector_list,
    declarations : CssSyntax.declaration list
  }

  type font_face = {
    family : string option,
    src : string list,
    weight : string option,
    style : string option,
    unicodeRange : string option,
    declarations : CssSyntax.declaration list
  }

  type keyframe_block = {
    stops : string list,
    declarations : CssSyntax.declaration list
  }

  datatype sheet_item =
      StyleRule of style_rule
    | MediaRule of {query : CssMedia.query_list, items : sheet_item list}
    | SupportsRule of {condition : CssSyntax.component_value list, items : sheet_item list}
    | NamespaceRule of {prefix : string option, uri : string}
    | ImportRule of {uri : string, query : CssMedia.query_list option}
    | FontFaceRule of font_face
    | KeyframesRule of {name : string, blocks : keyframe_block list}
    | OtherAtRule of {
        name : string,
        prelude : CssSyntax.component_value list,
        block : CssSyntax.component_value list option
      }

  type t = sheet_item list

  (* ---- Helpers over component values ---- *)

  fun asciiLowerChar c =
    if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c

  fun asciiLower s =
    CharVector.tabulate (String.size s, fn i => asciiLowerChar (String.sub (s, i)))

  fun isWsCv (CssSyntax.Token CssSyntax.Whitespace) = true
    | isWsCv _ = false

  fun dropWs [] = []
    | dropWs (cv :: rest) = if isWsCv cv then dropWs rest else cv :: rest

  fun trimWs cvs = List.rev (dropWs (List.rev (dropWs cvs)))

  fun splitTopCommas (cvs : CssSyntax.component_value list) : CssSyntax.component_value list list =
    let
      fun loop ([], curRev, accRev) = List.rev (List.rev curRev :: accRev)
        | loop (CssSyntax.Token CssSyntax.Comma :: rest, curRev, accRev) =
            loop (rest, [], List.rev curRev :: accRev)
        | loop (cv :: rest, curRev, accRev) = loop (rest, cv :: curRev, accRev)
    in
      loop (cvs, [], [])
    end

  fun splitImportant (cvs : CssSyntax.component_value list) : CssSyntax.component_value list * bool =
    let val revTrim = dropWs (List.rev cvs)
    in
      case revTrim of
        CssSyntax.Token (CssSyntax.Ident kw) :: afterKw =>
          if asciiLower kw = "important" then
            (case dropWs afterKw of
               CssSyntax.Token (CssSyntax.Delim #"!") :: afterBang =>
                 (List.rev (dropWs afterBang), true)
             | _ => (List.rev revTrim, false))
          else (List.rev revTrim, false)
      | _ => (List.rev revTrim, false)
    end

  fun skipToSemi [] = []
    | skipToSemi (CssSyntax.Token CssSyntax.Semicolon :: rest) = rest
    | skipToSemi (_ :: rest) = skipToSemi rest

  fun takeToSemi ([], accRev) = (List.rev accRev, [])
    | takeToSemi (CssSyntax.Token CssSyntax.Semicolon :: rest, accRev) = (List.rev accRev, rest)
    | takeToSemi (cv :: rest, accRev) = takeToSemi (rest, cv :: accRev)

  fun skipAtRule [] = []
    | skipAtRule (CssSyntax.Token CssSyntax.Semicolon :: rest) = rest
    | skipAtRule (CssSyntax.CurlyBlock _ :: rest) = rest
    | skipAtRule (_ :: rest) = skipAtRule rest

  fun declsFromValues (cvs : CssSyntax.component_value list) : CssSyntax.declaration list =
    let
      fun loop ([], accRev) = List.rev accRev
        | loop (CssSyntax.Token CssSyntax.Whitespace :: rest, accRev) = loop (rest, accRev)
        | loop (CssSyntax.Token CssSyntax.Semicolon :: rest, accRev) = loop (rest, accRev)
        | loop (CssSyntax.Token (CssSyntax.AtKeyword _) :: rest, accRev) =
            loop (skipAtRule rest, accRev)
        | loop (CssSyntax.Token (CssSyntax.Ident name) :: rest, accRev) =
            (case dropWs rest of
               CssSyntax.Token CssSyntax.Colon :: afterColon =>
                 let
                   val (rawVal, rest') = takeToSemi (afterColon, [])
                   val (vals, imp) = splitImportant (dropWs rawVal)
                   val d : CssSyntax.declaration = {
                     name = name,
                     value = vals,
                     important = imp
                   }
                 in
                   loop (rest', d :: accRev)
                 end
             | other => loop (skipToSemi other, accRev))
        | loop (_ :: rest, accRev) = loop (skipToSemi rest, accRev)
    in
      loop (cvs, [])
    end

  fun rulesFromValues (cvs : CssSyntax.component_value list) : CssSyntax.stylesheet =
    let
      fun consumeAt (name, rest) =
        let
          fun scan ([], preRev) =
                (CssSyntax.AtRule {name = name, prelude = trimWs (List.rev preRev), block = NONE}, [])
            | scan (CssSyntax.Token CssSyntax.Semicolon :: xs, preRev) =
                (CssSyntax.AtRule {name = name, prelude = trimWs (List.rev preRev), block = NONE}, xs)
            | scan (CssSyntax.CurlyBlock blk :: xs, preRev) =
                (CssSyntax.AtRule {name = name, prelude = trimWs (List.rev preRev), block = SOME blk}, xs)
            | scan (cv :: xs, preRev) = scan (xs, cv :: preRev)
        in
          scan (rest, [])
        end

      fun consumeQual (first, rest) =
        let
          fun scan ([], _) = (NONE, [])
            | scan (CssSyntax.CurlyBlock blk :: xs, preRev) =
                (SOME (CssSyntax.QualifiedRule {prelude = trimWs (List.rev preRev), block = blk}), xs)
            | scan (cv :: xs, preRev) = scan (xs, cv :: preRev)
        in
          case first of
            CssSyntax.CurlyBlock blk =>
              (SOME (CssSyntax.QualifiedRule {prelude = [], block = blk}), rest)
          | _ => scan (rest, [first])
        end

      fun loop ([], accRev) = List.rev accRev
        | loop (CssSyntax.Token CssSyntax.Whitespace :: rest, accRev) = loop (rest, accRev)
        | loop (CssSyntax.Token (CssSyntax.AtKeyword name) :: rest, accRev) =
            let val (r, rest') = consumeAt (name, rest)
            in loop (rest', r :: accRev) end
        | loop (cv :: rest, accRev) =
            (case consumeQual (cv, rest) of
               (SOME r, rest') => loop (rest', r :: accRev)
             | (NONE, rest') => loop (rest', accRev))
    in
      loop (cvs, [])
    end

  fun extractUriFromCv (cv : CssSyntax.component_value) : string option =
    case cv of
      CssSyntax.Token (CssSyntax.String u) => SOME u
    | CssSyntax.Token (CssSyntax.Url u) => SOME u
    | CssSyntax.FunctionBlock _ => CssValue.parseUrl [cv]
    | _ => NONE

  fun parseNamespacePrelude (prelude : CssSyntax.component_value list)
      : (string option * string) option =
    case trimWs prelude of
      [cv] => Option.map (fn u => (NONE, u)) (extractUriFromCv cv)
    | CssSyntax.Token (CssSyntax.Ident p) :: rest =>
        (case trimWs rest of
           [cv] => Option.map (fn u => (SOME p, u)) (extractUriFromCv cv)
         | _ => NONE)
    | _ => NONE

  fun parseImportPrelude (prelude : CssSyntax.component_value list)
      : (string * CssMedia.query_list option) option =
    case trimWs prelude of
      cv :: rest =>
        (case extractUriFromCv cv of
           NONE => NONE
         | SOME u =>
             let val rem = trimWs rest
             in
               if List.null rem then SOME (u, NONE)
               else SOME (u, SOME (CssMedia.parse rem))
             end)
    | [] => NONE

  fun buildFontFace (decls : CssSyntax.declaration list) : font_face =
    let
      fun findLast prop =
        let
          fun loop ([], acc) = acc
            | loop ((d : CssSyntax.declaration) :: rest, acc) =
                if asciiLower (#name d) = prop then loop (rest, SOME (#value d))
                else loop (rest, acc)
        in
          loop (decls, NONE)
        end

      fun extractFamily cvs =
        case trimWs cvs of
          [CssSyntax.Token (CssSyntax.String s)] => s
        | other => CssSyntax.formatValues other

      fun extractSrc cvs =
        let
          val parts = splitTopCommas cvs
          fun fmtPart seg =
            let val t = trimWs seg
            in
              if List.null t then NONE
              else SOME (CssSyntax.formatValues t)
            end
        in
          List.mapPartial fmtPart parts
        end
    in
      {
        family = Option.map extractFamily (findLast "font-family"),
        src = case findLast "src" of SOME v => extractSrc v | NONE => [],
        weight = Option.map (fn v => CssSyntax.formatValues (trimWs v)) (findLast "font-weight"),
        style = Option.map (fn v => CssSyntax.formatValues (trimWs v)) (findLast "font-style"),
        unicodeRange =
          Option.map (fn v => CssSyntax.formatValues (trimWs v)) (findLast "unicode-range"),
        declarations = decls
      }
    end

  fun parseKeyframeBlocks (blk : CssSyntax.component_value list) : keyframe_block list =
    let
      val rawRules = rulesFromValues blk
      fun conv (CssSyntax.QualifiedRule {prelude, block}) =
            let
              val stops =
                List.mapPartial (fn seg =>
                  let val t = trimWs seg
                  in if List.null t then NONE else SOME (CssSyntax.formatValues t) end)
                  (splitTopCommas prelude)
            in
              if List.null stops then NONE
              else SOME {stops = stops, declarations = declsFromValues block}
            end
        | conv (CssSyntax.AtRule _) = NONE
    in
      List.mapPartial conv rawRules
    end

  fun parseKeyframesName (prelude : CssSyntax.component_value list) : string option =
    case trimWs prelude of
      [CssSyntax.Token (CssSyntax.Ident s)] => SOME s
    | [CssSyntax.Token (CssSyntax.String s)] => SOME s
    | _ => NONE

  fun fromSyntaxRule (r : CssSyntax.rule) : sheet_item option =
    case r of
      CssSyntax.QualifiedRule {prelude, block} =>
        (let
           val sels = CssSelect.parseFromValues prelude
           val decls = declsFromValues block
         in
           SOME (StyleRule {selectors = sels, declarations = decls})
         end
         handle CssSelect.SelectorError _ => NONE)
    | CssSyntax.AtRule {name, prelude, block} =>
        let
          val lo = asciiLower name
          fun other () = SOME (OtherAtRule {name = name, prelude = prelude, block = block})
        in
          case (lo, block) of
            ("media", SOME blk) =>
              SOME (MediaRule {
                query = CssMedia.parse prelude,
                items = fromSyntax (rulesFromValues blk)
              })
          | ("supports", SOME blk) =>
              SOME (SupportsRule {
                condition = trimWs prelude,
                items = fromSyntax (rulesFromValues blk)
              })
          | ("namespace", NONE) =>
              (case parseNamespacePrelude prelude of
                 SOME (pfx, uri) => SOME (NamespaceRule {prefix = pfx, uri = uri})
               | NONE => other ())
          | ("import", NONE) =>
              (case parseImportPrelude prelude of
                 SOME (uri, qOpt) => SOME (ImportRule {uri = uri, query = qOpt})
               | NONE => other ())
          | ("font-face", SOME blk) =>
              SOME (FontFaceRule (buildFontFace (declsFromValues blk)))
          | ("keyframes", SOME blk) =>
              (case parseKeyframesName prelude of
                 SOME kname =>
                   SOME (KeyframesRule {name = kname, blocks = parseKeyframeBlocks blk})
               | NONE => other ())
          | _ => other ()
        end

  and fromSyntax (sheet : CssSyntax.stylesheet) : t =
    List.mapPartial fromSyntaxRule sheet

  fun parse (src : string) : t =
    fromSyntax (CssSyntax.parseStylesheet src)

  (* ---- Serialization and pretty printing ---- *)

  fun fmtString (s : string) : string =
    CssSyntax.formatValues [CssSyntax.Token (CssSyntax.String s)]

  fun fmtIdent (s : string) : string =
    CssSyntax.formatValues [CssSyntax.Token (CssSyntax.Ident s)]

  fun fmtDecl (d : CssSyntax.declaration) : string =
    CssSyntax.formatDeclarations [d] ^ ";"

  fun fmtItem (item : sheet_item) : string =
    case item of
      StyleRule {selectors, declarations} =>
        let
          val selStr = CssSelect.toString selectors
          val body = String.concatWith " " (List.map fmtDecl declarations)
        in
          if body = "" then selStr ^ " {}"
          else selStr ^ " { " ^ body ^ " }"
        end
    | MediaRule {query, items} =>
        let
          val qStr = CssMedia.toString query
          val head = if qStr = "" then "@media" else "@media " ^ qStr
          val body = String.concatWith "\n" (List.map fmtItem items)
        in
          if body = "" then head ^ " {}"
          else head ^ " {\n" ^ body ^ "\n}"
        end
    | SupportsRule {condition, items} =>
        let
          val cStr = CssSyntax.formatValues condition
          val head = if cStr = "" then "@supports" else "@supports " ^ cStr
          val body = String.concatWith "\n" (List.map fmtItem items)
        in
          if body = "" then head ^ " {}"
          else head ^ " {\n" ^ body ^ "\n}"
        end
    | NamespaceRule {prefix = NONE, uri} =>
        "@namespace " ^ fmtString uri ^ ";"
    | NamespaceRule {prefix = SOME p, uri} =>
        "@namespace " ^ fmtIdent p ^ " " ^ fmtString uri ^ ";"
    | ImportRule {uri, query = NONE} =>
        "@import " ^ fmtString uri ^ ";"
    | ImportRule {uri, query = SOME q} =>
        let val qStr = CssMedia.toString q
        in
          "@import " ^ fmtString uri
          ^ (if qStr = "" then "" else " " ^ qStr) ^ ";"
        end
    | FontFaceRule {declarations, ...} =>
        let val body = String.concatWith " " (List.map fmtDecl declarations)
        in
          if body = "" then "@font-face {}"
          else "@font-face { " ^ body ^ " }"
        end
    | KeyframesRule {name, blocks} =>
        let
          fun fmtKf {stops, declarations} =
            let
              val head = String.concatWith ", " stops
              val body = String.concatWith " " (List.map fmtDecl declarations)
            in
              if body = "" then head ^ " {}" else head ^ " { " ^ body ^ " }"
            end
          val body = String.concatWith "\n" (List.map fmtKf blocks)
        in
          if body = "" then "@keyframes " ^ fmtIdent name ^ " {}"
          else "@keyframes " ^ fmtIdent name ^ " {\n" ^ body ^ "\n}"
        end
    | OtherAtRule {name, prelude, block = NONE} =>
        "@" ^ fmtIdent name
        ^ (if List.null prelude then "" else " " ^ CssSyntax.formatValues prelude) ^ ";"
    | OtherAtRule {name, prelude, block = SOME blk} =>
        let
          val head =
            "@" ^ fmtIdent name
            ^ (if List.null prelude then "" else " " ^ CssSyntax.formatValues prelude)
          val inner = CssSyntax.formatValues (trimWs blk)
        in
          if inner = "" then head ^ " {}" else head ^ " { " ^ inner ^ " }"
        end

  fun toString (sheet : t) : string =
    String.concatWith "\n" (List.map fmtItem sheet)

  fun sepBy (sep : 'a Pretty.doc) (ds : 'a Pretty.doc list) : 'a Pretty.doc =
    case ds of
      [] => Pretty.empty
    | [d] => d
    | d :: rest => Pretty.concat [d, sep, sepBy sep rest]

  fun prettyDeclsBlock (head : string, decls : CssSyntax.declaration list) : unit Pretty.doc =
    if List.null decls then Pretty.text (head ^ " {}")
    else
      Pretty.concat [
        Pretty.text (head ^ " {"),
        Pretty.nest 2 (Pretty.concat [
          Pretty.hardline,
          sepBy Pretty.hardline (List.map (fn d => Pretty.text (fmtDecl d)) decls)
        ]),
        Pretty.hardline,
        Pretty.text "}"
      ]

  fun prettyItem (item : sheet_item) : unit Pretty.doc =
    case item of
      StyleRule {selectors, declarations} =>
        prettyDeclsBlock (CssSelect.toString selectors, declarations)
    | MediaRule {query, items} =>
        let
          val qStr = CssMedia.toString query
          val head = if qStr = "" then "@media" else "@media " ^ qStr
        in
          if List.null items then Pretty.text (head ^ " {}")
          else
            Pretty.concat [
              Pretty.text (head ^ " {"),
              Pretty.nest 2 (Pretty.concat [
                Pretty.hardline,
                sepBy Pretty.hardline (List.map prettyItem items)
              ]),
              Pretty.hardline,
              Pretty.text "}"
            ]
        end
    | SupportsRule {condition, items} =>
        let
          val cStr = CssSyntax.formatValues condition
          val head = if cStr = "" then "@supports" else "@supports " ^ cStr
        in
          if List.null items then Pretty.text (head ^ " {}")
          else
            Pretty.concat [
              Pretty.text (head ^ " {"),
              Pretty.nest 2 (Pretty.concat [
                Pretty.hardline,
                sepBy Pretty.hardline (List.map prettyItem items)
              ]),
              Pretty.hardline,
              Pretty.text "}"
            ]
        end
    | NamespaceRule _ => Pretty.text (fmtItem item)
    | ImportRule _ => Pretty.text (fmtItem item)
    | FontFaceRule {declarations, ...} => prettyDeclsBlock ("@font-face", declarations)
    | KeyframesRule {name, blocks} =>
        let
          val head = "@keyframes " ^ fmtIdent name
          fun prettyKf {stops, declarations} =
            prettyDeclsBlock (String.concatWith ", " stops, declarations)
        in
          if List.null blocks then Pretty.text (head ^ " {}")
          else
            Pretty.concat [
              Pretty.text (head ^ " {"),
              Pretty.nest 2 (Pretty.concat [
                Pretty.hardline,
                sepBy Pretty.hardline (List.map prettyKf blocks)
              ]),
              Pretty.hardline,
              Pretty.text "}"
            ]
        end
    | OtherAtRule _ => Pretty.text (fmtItem item)

  fun pretty (width : int) (sheet : t) : string =
    Pretty.render width (sepBy Pretty.hardline (List.map prettyItem sheet))
end
