(* Implements: CSS_DOC *)
structure CssDoc : CSS_DOC =
struct
  datatype cst_node = datatype CssCst.cst_node
  type cst_decl = CssCst.cst_decl
  type cst_entry = CssCst.cst_entry
  type doc = CssCst.doc
  type diff_stats = CssCst.diff_stats
  val docFail = CssCst.docFail

  (* ---- Balanced CSS Trivia & Block Scanner ---- *)

  fun skipTrivia (s : string, n : int, i : int) : int =
    if i >= n then i
    else
      let val c = String.sub (s, i)
      in
        if Ascii.isSpace c then skipTrivia (s, n, i + 1)
        else if c = #"/" andalso i + 1 < n andalso String.sub (s, i + 1) = #"*" then
          let
            fun endCmt j =
              if j + 1 >= n then n
              else if String.sub (s, j) = #"*" andalso String.sub (s, j + 1) = #"/" then j + 2
              else endCmt (j + 1)
          in
            skipTrivia (s, n, endCmt (i + 2))
          end
        else i
      end

  fun skipQuoted (s : string, n : int, q : char, i : int) : int =
    if i >= n then n
    else
      let val c = String.sub (s, i)
      in
        if c = #"\\" andalso i + 1 < n then skipQuoted (s, n, q, i + 2)
        else if c = q then i + 1
        else if c = #"\n" orelse c = #"\r" then i
        else skipQuoted (s, n, q, i + 1)
      end

  fun skipComment (s : string, n : int, i : int) : int =
    if i + 1 >= n then n
    else if String.sub (s, i) = #"*" andalso String.sub (s, i + 1) = #"/" then i + 2
    else skipComment (s, n, i + 1)

  fun scanBalancedBlock (s : string, n : int, i : int) : int =
    (* Starting right after opening '{', returns index right after matching '}' (or n). *)
    let
      fun lp (k, depth) =
        if k >= n then n
        else
          let val c = String.sub (s, k)
          in
            if c = #"\\" andalso k + 1 < n then lp (k + 2, depth)
            else if c = #"\"" orelse c = #"'" then lp (skipQuoted (s, n, c, k + 1), depth)
            else if c = #"/" andalso k + 1 < n andalso String.sub (s, k + 1) = #"*" then
              lp (skipComment (s, n, k + 2), depth)
            else if c = #"{" then lp (k + 1, depth + 1)
            else if c = #"}" then
              if depth <= 1 then k + 1 else lp (k + 1, depth - 1)
            else lp (k + 1, depth)
          end
    in
      lp (i, 1)
    end

  (* Scan to matching unnested '{' or ';' (if stopOnSemi = true) or '}' or EOF. *)
  fun scanPrelude (s : string, n : int, i : int, stopOnSemi : bool) : int * char =
    let
      fun lp (k, parenD, brackD) =
        if k >= n then (n, #"\000")
        else
          let val c = String.sub (s, k)
          in
            if c = #"\\" andalso k + 1 < n then lp (k + 2, parenD, brackD)
            else if c = #"\"" orelse c = #"'" then lp (skipQuoted (s, n, c, k + 1), parenD, brackD)
            else if c = #"/" andalso k + 1 < n andalso String.sub (s, k + 1) = #"*" then
              lp (skipComment (s, n, k + 2), parenD, brackD)
            else if c = #"(" then lp (k + 1, parenD + 1, brackD)
            else if c = #")" then lp (k + 1, Int.max (0, parenD - 1), brackD)
            else if c = #"[" then lp (k + 1, parenD, brackD + 1)
            else if c = #"]" then lp (k + 1, parenD, Int.max (0, brackD - 1))
            else if parenD = 0 andalso brackD = 0 then
              if c = #"{" then (k, #"{")
              else if stopOnSemi andalso c = #";" then (k, #";")
              else if c = #"}" then (k, #"}")
              else lp (k + 1, parenD, brackD)
            else lp (k + 1, parenD, brackD)
          end
    in
      lp (i, 0, 0)
    end

  fun parseAtName (s : string, i : int, endPos : int) : string =
    let
      fun isNameChar c =
        Ascii.isAlphaNum c orelse c = #"-" orelse c = #"_"
      fun lp k =
        if k >= endPos then k
        else if isNameChar (String.sub (s, k)) then lp (k + 1)
        else k
      val start = if i < endPos andalso String.sub (s, i) = #"@" then i + 1 else i
      val e = lp start
    in
      Ascii.toLower (String.substring (s, start, e - start))
    end

  fun splitTrailingTrivia (s : string) : string * string =
    let
      val n = size s
      fun trimEnd k =
        if k <= 0 then 0
        else if Ascii.isSpace (String.sub (s, k - 1)) then trimEnd (k - 1)
        else k
      val e = trimEnd n
    in
      (String.substring (s, 0, e), String.substring (s, e, n - e))
    end

  fun parseDeclsBlock (s : string, startPos : int, endBracePos : int) : cst_decl list * string =
    (* startPos is right after '{', endBracePos is index of '}' (or n) *)
    let
      fun scanDeclEnd k =
        let
          fun lp (j, pd, bd, cd) =
            if j >= endBracePos then (endBracePos, #"\000")
            else
              let val c = String.sub (s, j)
              in
                if c = #"\\" andalso j + 1 < endBracePos then lp (j + 2, pd, bd, cd)
                else if c = #"\"" orelse c = #"'" then lp (skipQuoted (s, endBracePos, c, j + 1), pd, bd, cd)
                else if c = #"/" andalso j + 1 < endBracePos andalso String.sub (s, j + 1) = #"*" then
                  lp (skipComment (s, endBracePos, j + 2), pd, bd, cd)
                else if c = #"(" then lp (j + 1, pd + 1, bd, cd)
                else if c = #")" then lp (j + 1, Int.max (0, pd - 1), bd, cd)
                else if c = #"[" then lp (j + 1, pd, bd + 1, cd)
                else if c = #"]" then lp (j + 1, pd, Int.max (0, bd - 1), cd)
                else if c = #"{" then lp (j + 1, pd, bd, cd + 1)
                else if c = #"}" then
                  if pd = 0 andalso bd = 0 andalso cd = 0 then (j, #"}")
                  else lp (j + 1, pd, bd, Int.max (0, cd - 1))
                else if pd = 0 andalso bd = 0 andalso cd = 0 andalso c = #";" then (j, #";")
                else lp (j + 1, pd, bd, cd)
              end
        in
          lp (k, 0, 0, 0)
        end

      fun findColon (k, limit) =
        let
          fun lp j =
            if j >= limit then NONE
            else
              let val c = String.sub (s, j)
              in
                if c = #"\\" andalso j + 1 < limit then lp (j + 2)
                else if c = #":" then SOME j
                else if c = #"\"" orelse c = #"'" orelse c = #"(" orelse c = #"[" then NONE
                else lp (j + 1)
              end
        in
          lp k
        end

      fun loop (i, accRev) =
        let
          val contentStart = skipTrivia (s, endBracePos, i)
          val lead = String.substring (s, i, contentStart - i)
        in
          if contentStart >= endBracePos then
            (List.rev accRev, lead)
          else
            let
              val (sepPos, sepCh) = scanDeclEnd contentStart
              val nextI = if sepCh = #";" then sepPos + 1 else sepPos
              val semiStr = if sepCh = #";" then ";" else ""
              val rawFull = String.substring (s, i, nextI - i)
              val bodyStr = String.substring (s, contentStart, sepPos - contentStart)
              val declOpt =
                case findColon (contentStart, sepPos) of
                    NONE => NONE
                  | SOME cPos =>
                      let
                        val prop = Ascii.trim (String.substring (s, contentStart, cPos - contentStart))
                        val afterColon = cPos + 1
                        val afterWs = skipTrivia (s, sepPos, afterColon)
                        val colonTriv = String.substring (s, cPos, afterWs - cPos)
                        val valRaw = Ascii.trim (String.substring (s, afterWs, sepPos - afterWs))
                        val parsedList = CssSyntax.parseDeclarations bodyStr
                      in
                        case parsedList of
                            d :: _ =>
                              let
                                val valOnly = CssSyntax.formatValues (#value d)
                              in
                                SOME {
                                  raw = SOME rawFull,
                                  leadTrivia = lead,
                                  prop = prop,
                                  colonTrivia = colonTriv,
                                  valText = if #important d then valOnly else valRaw,
                                  important = #important d,
                                  semi = semiStr,
                                  parsed = d
                                }
                              end
                          | [] => NONE
                      end
            in
              case declOpt of
                  SOME cd => loop (nextI, cd :: accRev)
                | NONE =>
                    let
                      val fallbackDecl : CssSyntax.declaration = {
                        name = "",
                        value = CssSyntax.parseComponentValues bodyStr,
                        important = false
                      }
                      val cd : cst_decl = {
                        raw = SOME rawFull,
                        leadTrivia = lead,
                        prop = "",
                        colonTrivia = "",
                        valText = bodyStr,
                        important = false,
                        semi = semiStr,
                        parsed = fallbackDecl
                      }
                    in
                      loop (nextI, cd :: accRev)
                    end
            end
        end
    in
      loop (startPos, [])
    end

  fun parseEntries (cfg : CssConfig.config, s : string, n : int, startPos : int, endPos : int, depth : int, ruleCount : int ref, selCount : int ref)
      : cst_entry list * string =
    let
      val lims = CssConfig.limitsOf cfg
      val strict = CssConfig.errorRecoveryOf cfg = CssConfig.Strict
      fun checkDepth d off =
        case #maxDepth lims of
            SOME m => if d > m then docFail (cfg, CssPos.Limit, "E_MAX_DEPTH", "CSS nesting exceeds maxDepth", off) else ()
          | NONE => ()
      fun bumpRule off =
        (ruleCount := !ruleCount + 1;
         case #maxRules lims of
             SOME m => if !ruleCount > m then docFail (cfg, CssPos.Limit, "E_MAX_RULES", "CSS rules exceed maxRules", off) else ()
           | NONE => ())
      fun bumpSels cnt off =
        (selCount := !selCount + cnt;
         case #maxSelectors lims of
             SOME m => if !selCount > m then docFail (cfg, CssPos.Limit, "E_MAX_SELECTORS", "CSS selectors exceed maxSelectors", off) else ()
           | NONE => ())
      val () = checkDepth depth startPos

      fun loop (i, accRev) =
        let
          val itemStart = skipTrivia (s, endPos, i)
          val lead = String.substring (s, i, itemStart - i)
        in
          if itemStart >= endPos then
            (List.rev accRev, lead)
          else if String.sub (s, itemStart) = #"@" then
            let
              val atName = parseAtName (s, itemStart, endPos)
              val (sepPos, sepCh) = scanPrelude (s, n, itemStart, true)
            in
              if sepCh = #";" orelse sepCh = #"\000" orelse sepCh = #"}" then
                let
                  val rawEnd = if sepCh = #";" then Int.min (endPos, sepPos + 1) else Int.min (endPos, sepPos)
                  val rawText = String.substring (s, itemStart, rawEnd - itemStart)
                  val () = bumpRule itemStart
                  val kind =
                    case CssSheet.fromSyntax (CssSyntax.parseStylesheet rawText) of
                        x :: _ => x
                      | [] => CssSheet.OtherAtRule {name = atName, prelude = [], block = NONE}
                in
                  loop (rawEnd, {leadTrivia = lead, node = CstRaw {raw = SOME rawText, text = rawText, kind = kind}} :: accRev)
                end
              else
                (* '{' block *)
                let
                  val blockEnd = Int.min (endPos, scanBalancedBlock (s, n, sepPos + 1))
                  val innerEnd = if blockEnd > sepPos + 1 andalso String.sub (s, blockEnd - 1) = #"}" then blockEnd - 1 else blockEnd
                  val closeStr = if blockEnd > sepPos + 1 andalso String.sub (s, blockEnd - 1) = #"}" then "}" else ""
                  val rawFull = String.substring (s, itemStart, blockEnd - itemStart)
                  val () = bumpRule itemStart
                in
                  if atName = "media" orelse atName = "supports" then
                    let
                      val headerText = String.substring (s, itemStart, sepPos - itemStart)
                      val preludeStr =
                        let
                          val afterAt = itemStart + 1 + size atName
                        in
                          if sepPos > afterAt then String.substring (s, afterAt, sepPos - afterAt) else ""
                        end
                      val (subEntries, subTail) = parseEntries (cfg, s, n, sepPos + 1, innerEnd, depth + 1, ruleCount, selCount)
                      val subSheet =
                        List.mapPartial (fn {node, ...} =>
                          case node of
                              CstRule {parsed, ...} => SOME (CssSheet.StyleRule parsed)
                            | CstAtBlock {kind, ...} => SOME kind
                            | CstRaw {kind, ...} => SOME kind) subEntries
                      val kind =
                        if atName = "media" then
                          CssSheet.MediaRule {query = CssMedia.parseString preludeStr, items = subSheet}
                        else
                          CssSheet.SupportsRule {condition = CssSyntax.parseComponentValues preludeStr, items = subSheet}
                      val nd = CstAtBlock {
                        raw = SOME rawFull,
                        name = atName,
                        headerText = headerText,
                        openBrace = "{",
                        items = subEntries,
                        tailTrivia = subTail,
                        closeBrace = closeStr,
                        kind = kind
                      }
                    in
                      loop (blockEnd, {leadTrivia = lead, node = nd} :: accRev)
                    end
                  else
                    let
                      val kind =
                        case CssSheet.fromSyntax (CssSyntax.parseStylesheet rawFull) of
                            x :: _ => x
                          | [] => CssSheet.OtherAtRule {name = atName, prelude = [], block = NONE}
                    in
                      loop (blockEnd, {leadTrivia = lead, node = CstRaw {raw = SOME rawFull, text = rawFull, kind = kind}} :: accRev)
                    end
                end
            end
          else
            (* Qualified rule or stray token *)
            let
              val (sepPos, sepCh) = scanPrelude (s, n, itemStart, false)
            in
              if sepCh = #"{" then
                let
                  val blockEnd = Int.min (endPos, scanBalancedBlock (s, n, sepPos + 1))
                  val innerEnd = if blockEnd > sepPos + 1 andalso String.sub (s, blockEnd - 1) = #"}" then blockEnd - 1 else blockEnd
                  val closeStr = if blockEnd > sepPos + 1 andalso String.sub (s, blockEnd - 1) = #"}" then "}" else ""
                  val rawFull = String.substring (s, itemStart, blockEnd - itemStart)
                  val (selText, selPost) = splitTrailingTrivia (String.substring (s, itemStart, sepPos - itemStart))
                  val () = bumpRule itemStart
                  val (decls, tailTriv) = parseDeclsBlock (s, sepPos + 1, innerEnd)
                  val selResult =
                    (SOME (CssSelect.parse selText))
                    handle CssSelect.SelectorError msg =>
                      if strict then docFail (cfg, CssPos.Selector, "E_SELECTOR", msg, itemStart)
                      else NONE
                in
                  case selResult of
                      SOME sels =>
                        let
                          val () = bumpSels (length sels) itemStart
                          val parsedDecls = List.mapPartial (fn d => if #prop d = "" then NONE else SOME (#parsed d)) decls
                          val parsed : CssSheet.style_rule = {selectors = sels, declarations = parsedDecls}
                          val nd = CstRule {
                            raw = SOME rawFull,
                            selectorText = selText,
                            selPostTrivia = selPost,
                            openBrace = "{",
                            decls = decls,
                            tailTrivia = tailTriv,
                            closeBrace = closeStr,
                            parsed = parsed
                          }
                        in
                          loop (blockEnd, {leadTrivia = lead, node = nd} :: accRev)
                        end
                    | NONE =>
                        let
                          val kind = CssSheet.OtherAtRule {name = "", prelude = [], block = NONE}
                        in
                          loop (blockEnd, {leadTrivia = lead, node = CstRaw {raw = SOME rawFull, text = rawFull, kind = kind}} :: accRev)
                        end
                end
              else
                let
                  val rawEnd = Int.min (endPos, Int.max (itemStart + 1, sepPos))
                  val rawText = String.substring (s, itemStart, rawEnd - itemStart)
                  val () =
                    if strict then docFail (cfg, CssPos.Syntax, "E_SYNTAX", "expected '{' in qualified CSS rule", itemStart)
                    else ()
                  val kind = CssSheet.OtherAtRule {name = "", prelude = [], block = NONE}
                in
                  loop (rawEnd, {leadTrivia = lead, node = CstRaw {raw = SOME rawText, text = rawText, kind = kind}} :: accRev)
                end
            end
        end
    in
      loop (startPos, [])
    end

  fun parseWith cfg src : doc =
    let
      val n = size src
      val () =
        case #maxInputBytes (CssConfig.limitsOf cfg) of
            SOME lim =>
              if n > lim then docFail (cfg, CssPos.Limit, "E_MAX_INPUT", "CSS input exceeds maxInputBytes", 0)
              else ()
          | NONE => ()
      val () =
        case #maxTokens (CssConfig.limitsOf cfg) of
            SOME lim =>
              if length (CssSyntax.tokenize src) > lim then
                docFail (cfg, CssPos.Limit, "E_MAX_TOKENS", "CSS token count exceeds maxTokens", 0)
              else ()
          | NONE => ()
      val rc = ref 0
      val sc = ref 0
      val (entries, trailing) = parseEntries (cfg, src, n, 0, n, 0, rc, sc)
    in
      {entries = entries, trailingTrivia = trailing, inserted = 0, deleted = 0}
    end

  fun parse s = parseWith CssConfig.default s
  fun parseBytes cfg bytes = parseWith cfg (Byte.bytesToString bytes)

  fun parseFile cfg path =
    let
      val cfg' =
        case CssConfig.sourceNameOf cfg of
            SOME _ => cfg
          | NONE => CssConfig.withSourceName (SOME path) cfg
      val text =
        case #maxInputBytes (CssConfig.limitsOf cfg') of
            SOME lim =>
              ((FileIo.readTextBounded (IntInf.fromInt lim, path))
               handle FileIo.FileTooLarge _ =>
                        docFail (cfg', CssPos.Limit, "E_MAX_INPUT", "CSS file exceeds maxInputBytes", 0)
                    | IO.Io {name, ...} =>
                        docFail (cfg', CssPos.Io, "E_IO_OPEN", "cannot read CSS file: " ^ name, 0))
          | NONE =>
              ((FileIo.readText path)
               handle IO.Io {name, ...} =>
                 docFail (cfg', CssPos.Io, "E_IO_OPEN", "cannot read CSS file: " ^ name, 0))
    in
      parseWith cfg' text
    end

  fun fromSheet (emit : CssConfig.emit_config) (sh : CssSheet.t) : doc =
    let
      val txt0 =
        if #minify emit then
          CssSyntax.minifyStylesheet (CssSyntax.parseStylesheet (CssSheet.toString sh))
        else CssSheet.pretty (#width emit) sh
      val le = #lineEnding emit
      val txt =
        if le = "\n" then txt0
        else String.translate (fn #"\n" => le | c => String.str c) txt0
    in
      parse txt
    end

  (* ---- Rendering & Lossless Metrics ---- *)

  fun emitDecl (d : cst_decl) : string =
    case #raw d of
        SOME s => s
      | NONE =>
          #leadTrivia d
          ^ #prop d
          ^ #colonTrivia d
          ^ #valText d
          ^ (if #important d then " !important" else "")
          ^ #semi d

  fun emitNode (nd : cst_node) : string =
    case nd of
        CstRule {raw = SOME s, ...} => s
      | CstRule {raw = NONE, selectorText, selPostTrivia, openBrace, decls, tailTrivia, closeBrace, ...} =>
          selectorText ^ selPostTrivia ^ openBrace
          ^ String.concat (List.map emitDecl decls)
          ^ tailTrivia ^ closeBrace
      | CstAtBlock {raw = SOME s, ...} => s
      | CstAtBlock {raw = NONE, headerText, openBrace, items, tailTrivia, closeBrace, ...} =>
          headerText ^ openBrace
          ^ String.concat (List.map emitEntry items)
          ^ tailTrivia ^ closeBrace
      | CstRaw {raw = SOME s, ...} => s
      | CstRaw {raw = NONE, text, ...} => text

  and emitEntry ({leadTrivia, node} : cst_entry) : string =
    leadTrivia ^ emitNode node

  fun toString ({entries, trailingTrivia, ...} : doc) : string =
    String.concat (List.map emitEntry entries) ^ trailingTrivia

  fun toBytes d = Byte.stringToBytes (toString d)

  fun extractSheetItem (nd : cst_node) : CssSheet.sheet_item option =
    case nd of
        CstRule {decls, parsed = {selectors, ...}, ...} =>
          SOME (CssSheet.StyleRule {
            selectors = selectors,
            declarations = List.mapPartial (fn d => if #prop d = "" then NONE else SOME (#parsed d)) decls
          })
      | CstAtBlock {name, items, kind, ...} =>
          let
            val sub = List.mapPartial (fn {node, ...} => extractSheetItem node) items
          in
            case (name, kind) of
                ("media", CssSheet.MediaRule {query, ...}) =>
                  SOME (CssSheet.MediaRule {query = query, items = sub})
              | ("supports", CssSheet.SupportsRule {condition, ...}) =>
                  SOME (CssSheet.SupportsRule {condition = condition, items = sub})
              | _ => SOME kind
          end
      | CstRaw {kind = CssSheet.OtherAtRule {name = "", prelude = [], block = NONE}, ...} => NONE
      | CstRaw {kind, ...} => SOME kind

  fun toSheet ({entries, ...} : doc) : CssSheet.t =
    List.mapPartial (fn {node, ...} => extractSheetItem node) entries

  fun diffStats (d as {entries, trailingTrivia, inserted, deleted} : doc) : diff_stats =
    let
      val total = size (toString d)
      fun declStats (cd : cst_decl) =
        case #raw cd of
            SOME s => (size s, 0)
          | NONE => (0, 1)
      fun nodeStats nd =
        case nd of
            CstRule {raw = SOME s, ...} => (size s, 0)
          | CstRule {raw = NONE, selectorText, selPostTrivia, openBrace, decls, tailTrivia, closeBrace, ...} =>
              let
                val shellPres = size selectorText + size selPostTrivia + size openBrace + size tailTrivia + size closeBrace
                val (dp, dr) = List.foldl (fn (cd, (p, r)) =>
                  let val (p1, r1) = declStats cd in (p + p1, r + r1) end) (0, 0) decls
              in (shellPres + dp, dr + 1) end
          | CstAtBlock {raw = SOME s, ...} => (size s, 0)
          | CstAtBlock {raw = NONE, headerText, openBrace, items, tailTrivia, closeBrace, ...} =>
              let
                val shellPres = size headerText + size openBrace + size tailTrivia + size closeBrace
                val (ip, ir) = entriesStats items
              in (shellPres + ip, ir + 1) end
          | CstRaw {raw = SOME s, ...} => (size s, 0)
          | CstRaw {raw = NONE, ...} => (0, 1)
      and entryStats {leadTrivia, node} =
        let val (np, nr) = nodeStats node
        in (size leadTrivia + np, nr) end
      and entriesStats es =
        List.foldl (fn (e, (p, r)) =>
          let val (p1, r1) = entryStats e in (p + p1, r + r1) end) (0, 0) es
      val (ep, er) = entriesStats entries
    in
      {totalBytes = total,
       preservedBytes = ep + size trailingTrivia,
       rewrittenNodes = er,
       insertedNodes = inserted,
       deletedNodes = deleted}
    end

  fun ruleCount ({entries, ...} : doc) = length entries

  fun getRule ({entries, ...} : doc, idx) =
    if idx < 0 orelse idx >= length entries then NONE
    else extractSheetItem (#node (List.nth (entries, idx)))

  fun findRules ({entries, ...} : doc, selStr) =
    let
      val target = Ascii.trim selStr
      fun lp (_, [], acc) = List.rev acc
        | lp (i, {node = CstRule {selectorText, parsed, ...}, ...} :: rest, acc) =
            if Ascii.trim selectorText = target orelse CssSelect.toString (#selectors parsed) = target then
              lp (i + 1, rest, i :: acc)
            else lp (i + 1, rest, acc)
        | lp (i, _ :: rest, acc) = lp (i + 1, rest, acc)
    in
      lp (0, entries, [])
    end

  fun makeSyntheticDecl (lead, prop, valText, important) : cst_decl =
    let
      val parsed : CssSyntax.declaration = {
        name = prop,
        value = CssSyntax.parseComponentValues valText,
        important = important
      }
    in
      {raw = NONE, leadTrivia = lead, prop = prop, colonTrivia = ": ",
       valText = valText, important = important, semi = ";", parsed = parsed}
    end

  fun propEq (a : string, b : string) : bool =
    if String.isPrefix "--" a orelse String.isPrefix "--" b then a = b
    else Ascii.toLower a = Ascii.toLower b

  fun ensureSemi (cd : cst_decl) : cst_decl =
    if #semi cd <> "" then cd
    else
      {raw = NONE,
       leadTrivia = #leadTrivia cd,
       prop = #prop cd,
       colonTrivia = #colonTrivia cd,
       valText = #valText cd,
       important = #important cd,
       semi = ";",
       parsed = #parsed cd}

  fun setDeclaration ({entries, trailingTrivia, inserted, deleted} : doc, ruleIdx, prop, valText, important) =
    if ruleIdx < 0 orelse ruleIdx >= length entries then
      docFail (CssConfig.default, CssPos.Syntax, "E_RULE_INDEX", "rule index out of range", 0)
    else
      let
        val sawInsert = ref false
        fun editDecls [] =
              (sawInsert := true;
               [makeSyntheticDecl (" ", prop, valText, important)])
          | editDecls [cd] =
              if propEq (#prop cd, prop) then
                let
                  val parsed' : CssSyntax.declaration = {
                    name = #prop cd,
                    value = CssSyntax.parseComponentValues valText,
                    important = important
                  }
                  val cd' : cst_decl = {
                    raw = NONE,
                    leadTrivia = #leadTrivia cd,
                    prop = #prop cd,
                    colonTrivia = #colonTrivia cd,
                    valText = valText,
                    important = important,
                    semi = if #semi cd = "" then ";" else #semi cd,
                    parsed = parsed'
                  }
                in
                  [cd']
                end
              else
                (sawInsert := true;
                 [ensureSemi cd, makeSyntheticDecl (" ", prop, valText, important)])
          | editDecls (cd :: rest) =
              if propEq (#prop cd, prop) then
                let
                  val parsed' : CssSyntax.declaration = {
                    name = #prop cd,
                    value = CssSyntax.parseComponentValues valText,
                    important = important
                  }
                  val cd' : cst_decl = {
                    raw = NONE,
                    leadTrivia = #leadTrivia cd,
                    prop = #prop cd,
                    colonTrivia = #colonTrivia cd,
                    valText = valText,
                    important = important,
                    semi = if #semi cd = "" then ";" else #semi cd,
                    parsed = parsed'
                  }
                in
                  cd' :: rest
                end
              else cd :: editDecls rest
        fun mapEntry (i, e :: es) =
              if i = ruleIdx then
                (case #node e of
                     CstRule {selectorText, selPostTrivia, openBrace, decls, tailTrivia, closeBrace, parsed, ...} =>
                       let
                         val decls' = editDecls decls
                         val parsedDecls = List.mapPartial (fn cd => if #prop cd = "" then NONE else SOME (#parsed cd)) decls'
                         val nd' = CstRule {
                           raw = NONE,
                           selectorText = selectorText,
                           selPostTrivia = selPostTrivia,
                           openBrace = openBrace,
                           decls = decls',
                           tailTrivia = tailTrivia,
                           closeBrace = closeBrace,
                           parsed = {selectors = #selectors parsed, declarations = parsedDecls}
                         }
                       in
                         {leadTrivia = #leadTrivia e, node = nd'} :: es
                       end
                   | _ => docFail (CssConfig.default, CssPos.Syntax, "E_NOT_STYLE_RULE", "target rule is not a style rule", 0))
              else e :: mapEntry (i + 1, es)
          | mapEntry (_, []) = []
        val entries' = mapEntry (0, entries)
      in
        {entries = entries', trailingTrivia = trailingTrivia,
         inserted = inserted + (if !sawInsert then 1 else 0), deleted = deleted}
      end

  fun deleteDeclaration ({entries, trailingTrivia, inserted, deleted} : doc, ruleIdx, prop) =
    if ruleIdx < 0 orelse ruleIdx >= length entries then
      docFail (CssConfig.default, CssPos.Syntax, "E_RULE_INDEX", "rule index out of range", 0)
    else
      let
        val sawDel = ref 0
        fun filterDecls [] = []
          | filterDecls (cd :: rest) =
              if propEq (#prop cd, prop) then
                (sawDel := !sawDel + 1; filterDecls rest)
              else cd :: filterDecls rest
        fun mapEntry (i, e :: es) =
              if i = ruleIdx then
                (case #node e of
                     CstRule {raw, selectorText, selPostTrivia, openBrace, decls, tailTrivia, closeBrace, parsed} =>
                       let
                         val decls' = filterDecls decls
                         val parsedDecls = List.mapPartial (fn cd => if #prop cd = "" then NONE else SOME (#parsed cd)) decls'
                         val rawOpt = if !sawDel = 0 then raw else NONE
                         val nd' = CstRule {
                           raw = rawOpt,
                           selectorText = selectorText,
                           selPostTrivia = selPostTrivia,
                           openBrace = openBrace,
                           decls = decls',
                           tailTrivia = tailTrivia,
                           closeBrace = closeBrace,
                           parsed = {selectors = #selectors parsed, declarations = parsedDecls}
                         }
                       in
                         {leadTrivia = #leadTrivia e, node = nd'} :: es
                       end
                   | _ => docFail (CssConfig.default, CssPos.Syntax, "E_NOT_STYLE_RULE", "target rule is not a style rule", 0))
              else e :: mapEntry (i + 1, es)
          | mapEntry (_, []) = []
        val entries' = mapEntry (0, entries)
      in
        {entries = entries', trailingTrivia = trailingTrivia,
         inserted = inserted, deleted = deleted + !sawDel}
      end

  fun appendItem ({entries, trailingTrivia, inserted, deleted} : doc, item : CssSheet.sheet_item) =
    let
      val text = CssSheet.toString [item]
      val newDoc = parse text
      val newEntries =
        List.map (fn {leadTrivia, node} =>
          let
            val nd' =
              case node of
                  CstRule r => CstRule {raw = NONE, selectorText = #selectorText r, selPostTrivia = #selPostTrivia r,
                                        openBrace = #openBrace r, decls = #decls r, tailTrivia = #tailTrivia r,
                                        closeBrace = #closeBrace r, parsed = #parsed r}
                | CstAtBlock b => CstAtBlock {raw = NONE, name = #name b, headerText = #headerText b,
                                              openBrace = #openBrace b, items = #items b, tailTrivia = #tailTrivia b,
                                              closeBrace = #closeBrace b, kind = #kind b}
                | CstRaw r => CstRaw {raw = NONE, text = #text r, kind = #kind r}
          in
            {leadTrivia = if null entries andalso trailingTrivia = "" then leadTrivia else "\n", node = nd'}
          end) (#entries newDoc)
    in
      {entries = entries @ newEntries, trailingTrivia = trailingTrivia,
       inserted = inserted + length newEntries, deleted = deleted}
    end

  fun deleteItem ({entries, trailingTrivia, inserted, deleted} : doc, idx) =
    if idx < 0 orelse idx >= length entries then
      docFail (CssConfig.default, CssPos.Syntax, "E_RULE_INDEX", "item index out of range", 0)
    else
      let
        fun drop (i, e :: es) = if i = idx then es else e :: drop (i + 1, es)
          | drop (_, []) = []
      in
        {entries = drop (0, entries), trailingTrivia = trailingTrivia,
         inserted = inserted, deleted = deleted + 1}
      end

  fun writeFile path d =
    (FileIo.writeBytesAtomic (path, toBytes d))
    handle IO.Io {name, ...} =>
      docFail (CssConfig.default, CssPos.Io, "E_IO_WRITE", "cannot write CSS file: " ^ name, 0)

  fun updateFile cfg path f =
    let
      val d0 = parseFile cfg path
      val d1 = f d0
      val st = diffStats d1
      val () = writeFile path d1
    in
      st
    end
end
