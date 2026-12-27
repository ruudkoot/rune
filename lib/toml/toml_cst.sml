(* Lossless dual physical/logical span-preserving CST and surgical patcher (M6 & M7). *)

structure TomlCst =
struct
  datatype table_form =
      StandardHeader
    | DottedKeys
    | InlineTable
    | MultilineInlineTable

  datatype array_layout =
      SingleLine
    | MultiLine

  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  type byte_span = int * int

  datatype cst_val =
      CleanVal of {span : byte_span, value : Toml.value}
    | DirtyScalar of {rendered : string, value : Toml.value}
    | DirtyArray of {
        layout : array_layout,
        indent : string,
        trailingComma : bool,
        items : cst_arr_item list
      }
    | DirtyInlineTable of {
        multiline : bool,
        indent : string,
        trailingComma : bool,
        entries : cst_inline_entry list
      }

  withtype cst_arr_item = {
    leadingTrivia : string,
    value : cst_val,
    inlineComment : string option
  }
  and cst_inline_entry = {
    leadingTrivia : string,
    keyParts : string list,
    keyRaw : string,
    eqRaw : string,
    value : cst_val,
    inlineComment : string option
  }

  type cst_entry = {
    cleanLineSpan : byte_span option,
    headerTrivia : string,
    indent : string,
    keyParts : string list,
    keyRaw : string,
    eqRaw : string,
    value : cst_val,
    wsBeforeComment : string,
    inlineComment : string option,
    lineEnding : string
  }

  datatype section_kind =
      RootSection
    | StandardSection of {
        cleanHeaderSpan : byte_span option,
        headerTrivia : string,
        indent : string,
        path : string list,
        headerRaw : string,
        wsBeforeComment : string,
        inlineComment : string option,
        headerLineEnding : string
      }
    | ArrayTableSection of {
        cleanHeaderSpan : byte_span option,
        headerTrivia : string,
        indent : string,
        path : string list,
        elemIndex : int,
        headerRaw : string,
        wsBeforeComment : string,
        inlineComment : string option,
        headerLineEnding : string
      }

  type cst_section = {
    id : int,
    cleanSectionSpan : byte_span option,
    kind : section_kind,
    logicalPath : TomlPath.segment list,
    entries : cst_entry list
  }

  type doc = {
    cfg : TomlConfig.config,
    source : string,
    bomBytes : string,
    defaultLineEnding : string,
    sections : cst_section list,
    footerTrivia : string,
    footerSpan : byte_span option,
    insertedCount : int,
    deletedCount : int
  }

  fun patchErr (cat, code, msg) =
    raise TomlPos.TomlError {
      category = cat,
      code = code,
      message = msg,
      span = TomlPos.emptySpan,
      context = NONE
    }

  fun slice (s : string, lo : int, hi : int) : string =
    if hi <= lo then "" else String.substring (s, lo, hi - lo)

  fun detectLineEnding (s : string) : string =
    let
      val n = String.size s
      fun loop i =
        if i >= n then "\n"
        else if String.sub (s, i) = #"\n" then
          if i > 0 andalso String.sub (s, i - 1) = #"\r" then "\r\n" else "\n"
        else loop (i + 1)
    in
      loop 0
    end

  fun isWs c = c = #" " orelse c = #"\t"

  (* ---- Low-level byte-span scanner over an already-validated TOML string ---- *)
  fun skipWsAt (s : string, i : int) : int =
    let val n = String.size s in
      if i < n andalso isWs (String.sub (s, i)) then skipWsAt (s, i + 1) else i
    end

  fun skipCommentToEol (s : string, i : int) : int =
    let val n = String.size s in
      if i >= n then n
      else
        let val c = String.sub (s, i) in
          if c = #"\n" orelse c = #"\r" then i
          else skipCommentToEol (s, i + 1)
        end
    end

  fun skipNewlineAt (s : string, i : int) : (string * int) =
    let val n = String.size s in
      if i >= n then ("", i)
      else if String.sub (s, i) = #"\r" andalso i + 1 < n andalso String.sub (s, i + 1) = #"\n" then
        ("\r\n", i + 2)
      else if String.sub (s, i) = #"\n" then
        ("\n", i + 1)
      else ("", i)
    end

  fun scanBasicStrSpan (s : string, i : int) : int =
    let
      val n = String.size s
      fun loop j =
        if j >= n then n
        else
          let val c = String.sub (s, j) in
            if c = #"\\" then loop (j + 2)
            else if c = #"\"" then j + 1
            else loop (j + 1)
          end
    in
      loop (i + 1)
    end

  fun scanLitStrSpan (s : string, i : int) : int =
    let
      val n = String.size s
      fun loop j =
        if j >= n then n
        else if String.sub (s, j) = #"'" then j + 1
        else loop (j + 1)
    in
      loop (i + 1)
    end

  fun countQAt (s : string, i : int, q : char) : int =
    let
      val n = String.size s
      fun loop k =
        if i + k < n andalso String.sub (s, i + k) = q andalso k < 6 then loop (k + 1) else k
    in
      loop 0
    end

  fun scanMlBasicSpan (s : string, i : int) : int =
    let
      val n = String.size s
      fun loop j =
        if j >= n then n
        else
          let val c = String.sub (s, j) in
            if c = #"\\" then loop (j + 2)
            else if c = #"\"" then
              let val qn = countQAt (s, j, #"\"") in
                if qn >= 3 then j + qn else loop (j + qn)
              end
            else loop (j + 1)
          end
    in
      loop (i + 3)
    end

  fun scanMlLitSpan (s : string, i : int) : int =
    let
      val n = String.size s
      fun loop j =
        if j >= n then n
        else if String.sub (s, j) = #"'" then
          let val qn = countQAt (s, j, #"'") in
            if qn >= 3 then j + qn else loop (j + qn)
          end
        else loop (j + 1)
    in
      loop (i + 3)
    end

  fun scanStringSpan (s : string, i : int) : int =
    let val n = String.size s in
      if i + 2 < n andalso String.sub (s, i) = #"\"" andalso String.sub (s, i + 1) = #"\"" andalso String.sub (s, i + 2) = #"\"" then
        scanMlBasicSpan (s, i)
      else if i + 2 < n andalso String.sub (s, i) = #"'" andalso String.sub (s, i + 1) = #"'" andalso String.sub (s, i + 2) = #"'" then
        scanMlLitSpan (s, i)
      else if String.sub (s, i) = #"\"" then
        scanBasicStrSpan (s, i)
      else
        scanLitStrSpan (s, i)
    end

  fun unlimitedCfg (cfg : TomlConfig.config) : TomlConfig.config =
    TomlConfig.withLimits TomlConfig.unlimited cfg

  fun scanKeyPartSpan (cfg : TomlConfig.config, s : string, i : int) : (string * int) =
    let
      val n = String.size s
      val c = String.sub (s, i)
    in
      if c = #"\"" orelse c = #"'" then
        let
          val j = scanStringSpan (s, i)
          val raw = slice (s, i, j)
          val inp = TomlLexer.fromString (unlimitedCfg cfg) raw
          val (decoded, _, _) = TomlLexer.scanString inp
        in
          (decoded, j)
        end
      else
        let
          fun loop j =
            if j < n andalso TomlLexer.isBareKeyChar (String.sub (s, j)) then loop (j + 1)
            else j
          val j = loop i
        in
          (slice (s, i, j), j)
        end
    end

  fun scanDottedKeySpan (cfg : TomlConfig.config, s : string, i : int) : (string list * int) =
    let
      val n = String.size s
      val (k0, j0) = scanKeyPartSpan (cfg, s, i)
      fun loop (j, acc) =
        let val j1 = skipWsAt (s, j) in
          if j1 < n andalso String.sub (s, j1) = #"." then
            let
              val j2 = skipWsAt (s, j1 + 1)
              val (k, j3) = scanKeyPartSpan (cfg, s, j2)
            in
              loop (j3, k :: acc)
            end
          else (List.rev acc, j)
        end
    in
      loop (j0, [k0])
    end

  fun scanBalancedSpan (s : string, i : int, openCh : char, closeCh : char) : int =
    let
      val n = String.size s
      fun loop (j, depth) =
        if j >= n then n
        else
          let val c = String.sub (s, j) in
            if c = #"\"" orelse c = #"'" then loop (scanStringSpan (s, j), depth)
            else if c = #"#" then loop (skipCommentToEol (s, j), depth)
            else if c = openCh then loop (j + 1, depth + 1)
            else if c = closeCh then
              if depth = 1 then j + 1 else loop (j + 1, depth - 1)
            else loop (j + 1, depth)
          end
    in
      loop (i, 0)
    end

  fun scanValueSpan (s : string, i : int) : int =
    let
      val n = String.size s
      val c = String.sub (s, i)
    in
      if c = #"\"" orelse c = #"'" then scanStringSpan (s, i)
      else if c = #"[" then scanBalancedSpan (s, i, #"[", #"]")
      else if c = #"{" then scanBalancedSpan (s, i, #"{", #"}")
      else
        let
          fun scanAtom j =
            if j >= n then n
            else if TomlLexer.isValueDelim (String.sub (s, j)) then j
            else scanAtom (j + 1)
          val j1 = scanAtom i
          val tok1 = slice (s, i, j1)
        in
          if TomlLexer.isDatePrefix tok1 andalso j1 + 1 < n
             andalso String.sub (s, j1) = #" " andalso TomlLexer.isDigit (String.sub (s, j1 + 1)) then
            scanAtom (j1 + 1)
          else j1
        end
    end

  fun parseSingleValue (cfg : TomlConfig.config, raw : string) : Toml.value =
    let
      val wrapped = "_ = " ^ raw ^ "\n"
    in
      case Toml.getField ("_", Toml.parseWith (unlimitedCfg cfg) wrapped) of
        SOME v => v
      | NONE => Toml.String ""
    end

  (* ---- Parse whole validated string into dual physical/logical CST ---- *)
  fun parseWith (cfg : TomlConfig.config) (s : string) : doc =
    let
      (* Step 1: full spec & 5-origin provenance validation! *)
      val _ = Toml.parseWith cfg s
      val n = String.size s
      val (bomBytes, startOff) =
        if TomlConfig.allowBomOf cfg andalso n >= 3
           andalso Char.ord (String.sub (s, 0)) = 0xEF
           andalso Char.ord (String.sub (s, 1)) = 0xBB
           andalso Char.ord (String.sub (s, 2)) = 0xBF then
          (slice (s, 0, 3), 3)
        else ("", 0)
      val defNl = detectLineEnding s

      (* Track active AoT counts keyed by logical path string *)
      val aotCounts : int StringMap.map ref = ref StringMap.empty
      fun segsKey segs = TomlPath.toString (TomlPath.fromSegments segs)

      fun resolveHeaderLogicalPath (isAot : bool, keys : string list) : (TomlPath.segment list * int) =
        let
          fun walkPrefix (accRev, []) = (List.rev accRev, 0)
            | walkPrefix (accRev, [last]) =
                let
                  val withLast = List.rev (TomlPath.Key last :: accRev)
                in
                  if isAot then
                    let
                      val k = segsKey withLast
                      val prev = case StringMap.find (!aotCounts, k) of SOME c => c | NONE => 0
                      val () = aotCounts := StringMap.insert (!aotCounts, k, prev + 1)
                    in
                      (withLast @ [TomlPath.Index prev], prev)
                    end
                  else
                    (withLast, 0)
                end
            | walkPrefix (accRev, seg :: rest) =
                let
                  val cur = List.rev (TomlPath.Key seg :: accRev)
                  val k = segsKey cur
                in
                  case StringMap.find (!aotCounts, k) of
                    SOME c =>
                      if c > 0 then walkPrefix (TomlPath.Index (c - 1) :: TomlPath.Key seg :: accRev, rest)
                      else walkPrefix (TomlPath.Key seg :: accRev, rest)
                  | NONE => walkPrefix (TomlPath.Key seg :: accRev, rest)
                end
        in
          walkPrefix ([], keys)
        end

      val nextSecId = ref 1
      fun freshId () = let val id = !nextSecId in nextSecId := id + 1; id end

      (* Advance over blank lines and full-line comments; return (lineStartOfNextItem, nextItemPos) *)
      fun skipTriviaLines (i : int) : (int * int) =
        let
          val wsEnd = skipWsAt (s, i)
        in
          if wsEnd >= n then (n, n)
          else
            let val c = String.sub (s, wsEnd) in
              if c = #"\n" orelse c = #"\r" then
                let val (_, afterNl) = skipNewlineAt (s, wsEnd)
                in skipTriviaLines afterNl end
              else if c = #"#" then
                let
                  val eol = skipCommentToEol (s, wsEnd)
                  val (_, afterNl) = skipNewlineAt (s, eol)
                in
                  skipTriviaLines afterNl
                end
              else
                (i, wsEnd)
            end
        end

      fun scanEolTail (i : int) : (string * string option * string * int) =
        let
          val wsEnd = skipWsAt (s, i)
          val wsStr = slice (s, i, wsEnd)
        in
          if wsEnd < n andalso String.sub (s, wsEnd) = #"#" then
            let
              val eol = skipCommentToEol (s, wsEnd)
              val cmt = slice (s, wsEnd + 1, eol)
              val (nl, afterNl) = skipNewlineAt (s, eol)
            in
              (wsStr, SOME cmt, nl, afterNl)
            end
          else
            let val (nl, afterNl) = skipNewlineAt (s, wsEnd)
            in (wsStr, NONE, nl, afterNl) end
        end

      fun scanAll (i : int, curSecId : int, curSecStart : int, curKind : section_kind, curLogPath : TomlPath.segment list, curEntriesRev : cst_entry list, secsRev : cst_section list) : (cst_section list * string * byte_span option) =
        let
          val (lineStart, itemPos) = skipTriviaLines i
        in
          if itemPos >= n then
            let
              val curSec : cst_section = {
                id = curSecId,
                cleanSectionSpan = SOME (curSecStart, i),
                kind = curKind,
                logicalPath = curLogPath,
                entries = List.rev curEntriesRev
              }
              val footer = slice (s, i, n)
            in
              (List.rev (curSec :: secsRev), footer, SOME (i, n))
            end
          else if String.sub (s, itemPos) = #"[" then
            let
              (* Finish previous section right at i (so trivia before [header] belongs to new headerTrivia!) *)
              val finishedSec : cst_section = {
                id = curSecId,
                cleanSectionSpan = SOME (curSecStart, i),
                kind = curKind,
                logicalPath = curLogPath,
                entries = List.rev curEntriesRev
              }
              val isAot = itemPos + 1 < n andalso String.sub (s, itemPos + 1) = #"["
              val hdrInnerStart = skipWsAt (s, itemPos + (if isAot then 2 else 1))
              val (hdrKeys, afterKeys) = scanDottedKeySpan (cfg, s, hdrInnerStart)
              val afterWs = skipWsAt (s, afterKeys)
              val hdrEnd = afterWs + (if isAot then 2 else 1)
              val (wsBeforeCmt, cmtOpt, nl, nextPos) = scanEolTail hdrEnd
              val (logPath, elemIdx) = resolveHeaderLogicalPath (isAot, hdrKeys)
              val newKind =
                if isAot then
                  ArrayTableSection {
                    cleanHeaderSpan = SOME (i, nextPos),
                    headerTrivia = slice (s, i, lineStart),
                    indent = slice (s, lineStart, itemPos),
                    path = hdrKeys,
                    elemIndex = elemIdx,
                    headerRaw = slice (s, itemPos, hdrEnd),
                    wsBeforeComment = wsBeforeCmt,
                    inlineComment = cmtOpt,
                    headerLineEnding = nl
                  }
                else
                  StandardSection {
                    cleanHeaderSpan = SOME (i, nextPos),
                    headerTrivia = slice (s, i, lineStart),
                    indent = slice (s, lineStart, itemPos),
                    path = hdrKeys,
                    headerRaw = slice (s, itemPos, hdrEnd),
                    wsBeforeComment = wsBeforeCmt,
                    inlineComment = cmtOpt,
                    headerLineEnding = nl
                  }
            in
              scanAll (nextPos, freshId (), i, newKind, logPath, [], finishedSec :: secsRev)
            end
          else
            let
              val (keyParts, keyEnd) = scanDottedKeySpan (cfg, s, itemPos)
              val eqPos = skipWsAt (s, keyEnd)
              val valStart = skipWsAt (s, eqPos + 1)
              val valEnd = scanValueSpan (s, valStart)
              val (wsBeforeCmt, cmtOpt, nl, nextPos) = scanEolTail valEnd
              val valRaw = slice (s, valStart, valEnd)
              val parsedVal = parseSingleValue (cfg, valRaw)
              val entry : cst_entry = {
                cleanLineSpan = SOME (i, nextPos),
                headerTrivia = slice (s, i, lineStart),
                indent = slice (s, lineStart, itemPos),
                keyParts = keyParts,
                keyRaw = slice (s, itemPos, keyEnd),
                eqRaw = slice (s, keyEnd, valStart),
                value = CleanVal {span = (valStart, valEnd), value = parsedVal},
                wsBeforeComment = wsBeforeCmt,
                inlineComment = cmtOpt,
                lineEnding = nl
              }
            in
              scanAll (nextPos, curSecId, curSecStart, curKind, curLogPath, entry :: curEntriesRev, secsRev)
            end
        end

      val (sections, footer, footerSp) =
        scanAll (startOff, 0, startOff, RootSection, [], [], [])
    in
      {
        cfg = cfg,
        source = s,
        bomBytes = bomBytes,
        defaultLineEnding = defNl,
        sections = sections,
        footerTrivia = footer,
        footerSpan = footerSp,
        insertedCount = 0,
        deletedCount = 0
      }
    end

  (* ---- Expand clean array or inline table on demand for surgical edits ---- *)
  fun expandCleanArray (cfg : TomlConfig.config, src : string, lo : int, hi : int, indent : string) : cst_val =
    let
      val inner = slice (src, lo + 1, hi - 1)
      val isMl = CharVector.exists (fn c => c = #"\n") inner
      val limit = hi - 1
      fun skipArrTrivia j =
        if j >= limit then j
        else
          let val c = String.sub (src, j) in
            if isWs c orelse c = #"\n" orelse c = #"\r" then skipArrTrivia (j + 1)
            else if c = #"#" then skipArrTrivia (skipCommentToEol (src, j))
            else j
          end
      fun loop (j, acc, sawTrailingComma) =
        let
          val itemStart = skipArrTrivia j
        in
          if itemStart >= limit then
            DirtyArray {
              layout = if isMl then MultiLine else SingleLine,
              indent = indent,
              trailingComma = sawTrailingComma,
              items = List.rev acc
            }
          else
            let
              val trivia = slice (src, j, itemStart)
              val vEnd = scanValueSpan (src, itemStart)
              val vRaw = slice (src, itemStart, vEnd)
              val pv = parseSingleValue (cfg, vRaw)
              val afterWs = skipWsAt (src, vEnd)
              val (hasComma, cmtOpt, nextJ) =
                if afterWs < limit andalso String.sub (src, afterWs) = #"," then
                  let val afterCommaWs = skipWsAt (src, afterWs + 1) in
                    if afterCommaWs < limit andalso String.sub (src, afterCommaWs) = #"#" then
                      let val eol = skipCommentToEol (src, afterCommaWs)
                      in (true, SOME (slice (src, afterCommaWs + 1, eol)), eol) end
                    else (true, NONE, afterWs + 1)
                  end
                else
                  let
                    val (cmtOpt1, afterCmt) =
                      if afterWs < limit andalso String.sub (src, afterWs) = #"#" then
                        let val eol = skipCommentToEol (src, afterWs)
                        in (SOME (slice (src, afterWs + 1, eol)), eol) end
                      else (NONE, afterWs)
                    val nextTok = skipArrTrivia afterCmt
                  in
                    if nextTok < limit andalso String.sub (src, nextTok) = #"," then
                      let val afterCommaWs = skipWsAt (src, nextTok + 1) in
                        if isSome cmtOpt1 then
                          (true, cmtOpt1, nextTok + 1)
                        else if afterCommaWs < limit andalso String.sub (src, afterCommaWs) = #"#" then
                          let val eol = skipCommentToEol (src, afterCommaWs)
                          in (true, SOME (slice (src, afterCommaWs + 1, eol)), eol) end
                        else (true, NONE, nextTok + 1)
                      end
                    else (false, cmtOpt1, afterCmt)
                  end
              val item : cst_arr_item = {
                leadingTrivia = trivia,
                value = CleanVal {span = (itemStart, vEnd), value = pv},
                inlineComment = cmtOpt
              }
            in
              loop (nextJ, item :: acc, hasComma)
            end
        end
    in
      loop (lo + 1, [], false)
    end

  fun expandCleanInlineTable (cfg : TomlConfig.config, src : string, lo : int, hi : int, indent : string) : cst_val =
    let
      val inner = slice (src, lo + 1, hi - 1)
      val isMl = CharVector.exists (fn c => c = #"\n") inner
      val limit = hi - 1
      fun skipTblTrivia j =
        if j >= limit then j
        else
          let val c = String.sub (src, j) in
            if isWs c orelse c = #"\n" orelse c = #"\r" then skipTblTrivia (j + 1)
            else if c = #"#" then skipTblTrivia (skipCommentToEol (src, j))
            else j
          end
      fun loop (j, acc, sawTrailingComma) =
        let
          val kStart = skipTblTrivia j
        in
          if kStart >= limit then
            DirtyInlineTable {
              multiline = isMl,
              indent = indent,
              trailingComma = sawTrailingComma,
              entries = List.rev acc
            }
          else
            let
              val trivia = slice (src, j, kStart)
              val (kParts, kEnd) = scanDottedKeySpan (cfg, src, kStart)
              val eqPos = skipWsAt (src, kEnd)
              val vStart = skipWsAt (src, eqPos + 1)
              val vEnd = scanValueSpan (src, vStart)
              val pv = parseSingleValue (cfg, slice (src, vStart, vEnd))
              val afterWs = skipWsAt (src, vEnd)
              val (hasComma, cmtOpt, nextJ) =
                if afterWs < limit andalso String.sub (src, afterWs) = #"," then
                  let val afterCommaWs = skipWsAt (src, afterWs + 1) in
                    if afterCommaWs < limit andalso String.sub (src, afterCommaWs) = #"#" then
                      let val eol = skipCommentToEol (src, afterCommaWs)
                      in (true, SOME (slice (src, afterCommaWs + 1, eol)), eol) end
                    else (true, NONE, afterWs + 1)
                  end
                else
                  let
                    val (cmtOpt1, afterCmt) =
                      if afterWs < limit andalso String.sub (src, afterWs) = #"#" then
                        let val eol = skipCommentToEol (src, afterWs)
                        in (SOME (slice (src, afterWs + 1, eol)), eol) end
                      else (NONE, afterWs)
                    val nextTok = skipTblTrivia afterCmt
                  in
                    if nextTok < limit andalso String.sub (src, nextTok) = #"," then
                      let val afterCommaWs = skipWsAt (src, nextTok + 1) in
                        if isSome cmtOpt1 then
                          (true, cmtOpt1, nextTok + 1)
                        else if afterCommaWs < limit andalso String.sub (src, afterCommaWs) = #"#" then
                          let val eol = skipCommentToEol (src, afterCommaWs)
                          in (true, SOME (slice (src, afterCommaWs + 1, eol)), eol) end
                        else (true, NONE, nextTok + 1)
                      end
                    else (false, cmtOpt1, afterCmt)
                  end
              val ent : cst_inline_entry = {
                leadingTrivia = trivia,
                keyParts = kParts,
                keyRaw = slice (src, kStart, kEnd),
                eqRaw = slice (src, kEnd, vStart),
                value = CleanVal {span = (vStart, vEnd), value = pv},
                inlineComment = cmtOpt
              }
            in
              loop (nextJ, ent :: acc, hasComma)
            end
        end
    in
      loop (lo + 1, [], false)
    end

  (* ---- Rendering ---- *)
  fun emitConfigForDoc (d : doc) : TomlConfig.emit_config =
    {
      version = TomlConfig.versionOf (#cfg d),
      indent = 2,
      width = 80,
      sortKeys = false,
      preferInlineTables = false,
      inlineTableMaxKeys = 4,
      multilineStrings = true,
      trailingComma = false,
      lineEnding = #defaultLineEnding d
    }

  fun checkTableKvs (kvs : Toml.table) : unit =
    let
      fun loop (_, []) = ()
        | loop (seen, (k, _) :: rest) =
            (TomlEmitter.validateUtf8 k;
             case StringMap.find (seen, k) of
               SOME () => patchErr (TomlPos.DuplicateKey, "E102", "duplicate table key: " ^ k)
             | NONE => loop (StringMap.insert (seen, k, ()), rest))
    in
      loop (StringMap.empty, kvs)
    end

  fun renderTomlValInline (opts : TomlConfig.emit_config) (v : Toml.value) : string =
    case v of
      Toml.Bool true => "true"
    | Toml.Bool false => "false"
    | Toml.Int n => TomlEmitter.formatInt n
    | Toml.Float x => TomlEmitter.formatFloat x
    | Toml.String s => TomlEmitter.formatAutoString opts s
    | Toml.OffsetDateTime dt => TomlDateTime.formatOffsetDateTime dt
    | Toml.LocalDateTime dt => TomlDateTime.formatLocalDateTime dt
    | Toml.LocalDate d => TomlDateTime.formatLocalDate d
    | Toml.LocalTime t => TomlDateTime.formatLocalTime t
    | Toml.Array xs => "[" ^ String.concatWith ", " (List.map (renderTomlValInline opts) xs) ^ "]"
    | Toml.Table kvs =>
        (checkTableKvs kvs;
         if List.null kvs then "{}"
         else "{ " ^ String.concatWith ", " (List.map (fn (k, vv) => TomlEmitter.formatKey k ^ " = " ^ renderTomlValInline opts vv) kvs) ^ " }")

  fun renderLeadingComments (buf : CharBuf.t, trivia : string, itemIndent : string, nl : string) : unit =
    if String.size trivia = 0 then ()
    else
      let
        val clean = String.translate (fn #"\r" => "" | c => String.str c) trivia
        val ls = String.fields (fn c => c = #"\n") clean
      in
        List.app (fn l =>
          let
            val trimmed = Substring.dropl (fn c => c = #" " orelse c = #"\t") (Substring.full l)
          in
            if Substring.size trimmed > 0 andalso Substring.sub (trimmed, 0) = #"#" then
              (CharBuf.pushString (buf, itemIndent);
               CharBuf.pushSubstring (buf, trimmed);
               CharBuf.pushString (buf, nl))
            else ()
          end) ls
      end

  fun renderCstVal (d : doc, buf : CharBuf.t, v : cst_val) : unit =
    let
      val src = #source d
      val nl = #defaultLineEnding d
    in
      case v of
        CleanVal {span = (lo, hi), ...} => CharBuf.pushString (buf, slice (src, lo, hi))
      | DirtyScalar {rendered, ...} => CharBuf.pushString (buf, rendered)
      | DirtyArray {layout, indent, trailingComma, items} =>
          (case layout of
             SingleLine =>
               let
                 val () = CharBuf.pushChar (buf, #"[")
                 fun loop ([], _) = ()
                   | loop (it :: rest, first) =
                       (if not first then CharBuf.pushString (buf, ", ") else ();
                        renderCstVal (d, buf, #value it);
                        loop (rest, false))
                 val () = loop (items, true)
                 val () = if trailingComma andalso not (List.null items) then CharBuf.pushChar (buf, #",") else ()
                 val () = CharBuf.pushChar (buf, #"]")
               in () end
           | MultiLine =>
               if List.null items then CharBuf.pushString (buf, "[]")
               else
                 let
                   val itemIndent = indent ^ "  "
                   val () = CharBuf.pushString (buf, "[" ^ nl)
                   fun loop [] = ()
                     | loop (it :: rest) =
                         let
                           val isLast = List.null rest
                         in
                           renderLeadingComments (buf, #leadingTrivia it, itemIndent, nl);
                           CharBuf.pushString (buf, itemIndent);
                           renderCstVal (d, buf, #value it);
                           if not isLast orelse trailingComma then CharBuf.pushChar (buf, #",") else ();
                           (case #inlineComment it of
                              SOME c => CharBuf.pushString (buf, " #" ^ c)
                            | NONE => ());
                           CharBuf.pushString (buf, nl);
                           loop rest
                         end
                   val () = loop items
                   val () = CharBuf.pushString (buf, indent ^ "]")
                 in () end)
      | DirtyInlineTable {multiline, indent, trailingComma, entries} =>
          if List.null entries then CharBuf.pushString (buf, "{}")
          else if not multiline then
            let
              val () = CharBuf.pushString (buf, "{ ")
              fun loop ([], _) = ()
                | loop (e :: rest, first) =
                    (if not first then CharBuf.pushString (buf, ", ") else ();
                     CharBuf.pushString (buf, #keyRaw e);
                     CharBuf.pushString (buf, #eqRaw e);
                     renderCstVal (d, buf, #value e);
                     loop (rest, false))
              val () = loop (entries, true)
              val () = if trailingComma then CharBuf.pushChar (buf, #",") else ()
              val () = CharBuf.pushString (buf, " }")
            in () end
          else
            let
              val itemIndent = indent ^ "  "
              val () = CharBuf.pushString (buf, "{" ^ nl)
              fun loop [] = ()
                | loop (e :: rest) =
                    let val isLast = List.null rest in
                      renderLeadingComments (buf, #leadingTrivia e, itemIndent, nl);
                      CharBuf.pushString (buf, itemIndent);
                      CharBuf.pushString (buf, #keyRaw e);
                      CharBuf.pushString (buf, #eqRaw e);
                      renderCstVal (d, buf, #value e);
                      if not isLast orelse trailingComma then CharBuf.pushChar (buf, #",") else ();
                      (case #inlineComment e of
                         SOME c => CharBuf.pushString (buf, " #" ^ c)
                       | NONE => ());
                      CharBuf.pushString (buf, nl);
                      loop rest
                    end
              val () = loop entries
              val () = CharBuf.pushString (buf, indent ^ "}")
            in () end
    end

  fun renderEntry (d : doc, buf : CharBuf.t, e : cst_entry) : unit =
    case #cleanLineSpan e of
      SOME (lo, hi) => CharBuf.pushString (buf, slice (#source d, lo, hi))
    | NONE =>
        (CharBuf.pushString (buf, #headerTrivia e);
         CharBuf.pushString (buf, #indent e);
         CharBuf.pushString (buf, #keyRaw e);
         CharBuf.pushString (buf, #eqRaw e);
         renderCstVal (d, buf, #value e);
         CharBuf.pushString (buf, #wsBeforeComment e);
         (case #inlineComment e of
            SOME c => CharBuf.pushString (buf, "#" ^ c)
          | NONE => ());
         CharBuf.pushString (buf, #lineEnding e))

  fun renderSectionHeader (d : doc, buf : CharBuf.t, kind : section_kind) : unit =
    case kind of
      RootSection => ()
    | StandardSection {cleanHeaderSpan = SOME (lo, hi), ...} =>
        CharBuf.pushString (buf, slice (#source d, lo, hi))
    | ArrayTableSection {cleanHeaderSpan = SOME (lo, hi), ...} =>
        CharBuf.pushString (buf, slice (#source d, lo, hi))
    | StandardSection {headerTrivia, indent, headerRaw, wsBeforeComment, inlineComment, headerLineEnding, ...} =>
        (CharBuf.pushString (buf, headerTrivia);
         CharBuf.pushString (buf, indent);
         CharBuf.pushString (buf, headerRaw);
         CharBuf.pushString (buf, wsBeforeComment);
         (case inlineComment of SOME c => CharBuf.pushString (buf, "#" ^ c) | NONE => ());
         CharBuf.pushString (buf, headerLineEnding))
    | ArrayTableSection {headerTrivia, indent, headerRaw, wsBeforeComment, inlineComment, headerLineEnding, ...} =>
        (CharBuf.pushString (buf, headerTrivia);
         CharBuf.pushString (buf, indent);
         CharBuf.pushString (buf, headerRaw);
         CharBuf.pushString (buf, wsBeforeComment);
         (case inlineComment of SOME c => CharBuf.pushString (buf, "#" ^ c) | NONE => ());
         CharBuf.pushString (buf, headerLineEnding))

  fun renderSection (d : doc, buf : CharBuf.t, sec : cst_section) : unit =
    case #cleanSectionSpan sec of
      SOME (lo, hi) => CharBuf.pushString (buf, slice (#source d, lo, hi))
    | NONE =>
        (renderSectionHeader (d, buf, #kind sec);
         List.app (fn e => renderEntry (d, buf, e)) (#entries sec))

  fun toString (d : doc) : string =
    let
      val buf = CharBuf.new (Int.max (64, String.size (#source d) + 64))
      val () = CharBuf.pushString (buf, #bomBytes d)
      val () = List.app (fn sec => renderSection (d, buf, sec)) (#sections d)
      val () =
        case #footerSpan d of
          SOME (lo, hi) => CharBuf.pushString (buf, slice (#source d, lo, hi))
        | NONE => CharBuf.pushString (buf, #footerTrivia d)
    in
      CharBuf.toString buf
    end

  fun toBytes (d : doc) : Word8Vector.vector =
    Byte.stringToBytes (toString d)

  fun countValStats (v : cst_val) : (int * int) =
    case v of
      CleanVal {span = (lo, hi), ...} => (hi - lo, 0)
    | DirtyScalar _ => (0, 1)
    | DirtyArray {items, ...} =>
        List.foldl (fn (it, (p, r)) =>
          let val (p1, r1) = countValStats (#value it) in (p + p1, r + r1) end)
          (0, 1) items
    | DirtyInlineTable {entries, ...} =>
        List.foldl (fn (e, (p, r)) =>
          let val (p1, r1) = countValStats (#value e) in (p + p1, r + r1) end)
          (0, 1) entries

  fun diffStats (d : doc) : diff_stats =
    let
      val total = String.size (toString d)
      val preserved = ref (String.size (#bomBytes d))
      val rewritten = ref 0
      fun countSec (sec : cst_section) =
        case #cleanSectionSpan sec of
          SOME (lo, hi) => preserved := !preserved + (hi - lo)
        | NONE =>
            ((case #kind sec of
                RootSection => ()
              | StandardSection {cleanHeaderSpan = SOME (lo, hi), ...} => preserved := !preserved + (hi - lo)
              | ArrayTableSection {cleanHeaderSpan = SOME (lo, hi), ...} => preserved := !preserved + (hi - lo)
              | _ => rewritten := !rewritten + 1);
             List.app (fn e =>
               case #cleanLineSpan e of
                 SOME (lo, hi) => preserved := !preserved + (hi - lo)
               | NONE =>
                   let val (pv, rv) = countValStats (#value e) in
                     preserved := !preserved + pv;
                     rewritten := !rewritten + Int.max (1, rv)
                   end) (#entries sec))
      val () = List.app countSec (#sections d)
      val () =
        case #footerSpan d of
          SOME (lo, hi) => preserved := !preserved + (hi - lo)
        | NONE => ()
    in
      {
        totalBytes = total,
        preservedBytes = !preserved,
        rewrittenNodes = !rewritten,
        insertedNodes = #insertedCount d,
        deletedNodes = #deletedCount d
      }
    end

  (* ---- Path helpers for CST matching ---- *)
  fun isPrefix ([], _) = true
    | isPrefix (_ :: _, []) = false
    | isPrefix (x :: xs, y :: ys) = x = y andalso isPrefix (xs, ys)

  fun dropPrefix ([], ys) = SOME ys
    | dropPrefix (_ :: _, []) = NONE
    | dropPrefix (x :: xs, y :: ys) = if x = y then dropPrefix (xs, ys) else NONE

  fun entryFullPath (sec : cst_section, e : cst_entry) : TomlPath.segment list =
    #logicalPath sec @ List.map TomlPath.Key (#keyParts e)

  fun dirtyEntry (e : cst_entry) : cst_entry =
    {
      cleanLineSpan = NONE,
      headerTrivia = #headerTrivia e,
      indent = #indent e,
      keyParts = #keyParts e,
      keyRaw = #keyRaw e,
      eqRaw = #eqRaw e,
      value = #value e,
      wsBeforeComment = #wsBeforeComment e,
      inlineComment = #inlineComment e,
      lineEnding = #lineEnding e
    }

  fun dirtySection (sec : cst_section) : cst_section =
    {
      id = #id sec,
      cleanSectionSpan = NONE,
      kind = #kind sec,
      logicalPath = #logicalPath sec,
      entries = #entries sec
    }

  fun ensureLastEntryHasNl (nl : string, entries : cst_entry list) : cst_entry list =
    case List.rev entries of
      [] => []
    | last :: restRev =>
        if String.size (#lineEnding last) > 0 then entries
        else
          let
            val fixed : cst_entry = {
              cleanLineSpan = NONE,
              headerTrivia = #headerTrivia last,
              indent = #indent last,
              keyParts = #keyParts last,
              keyRaw = #keyRaw last,
              eqRaw = #eqRaw last,
              value = #value last,
              wsBeforeComment = #wsBeforeComment last,
              inlineComment = #inlineComment last,
              lineEnding = nl
            }
          in
            List.rev (fixed :: restRev)
          end

  fun ensureSectionEndsWithNl (nl : string, sec : cst_section) : cst_section =
    case #entries sec of
      _ :: _ =>
        let
          val fixedEntries = ensureLastEntryHasNl (nl, #entries sec)
          val changed =
            case (List.rev (#entries sec), List.rev fixedEntries) of
              (a :: _, b :: _) => #lineEnding a <> #lineEnding b
            | _ => false
        in
          if changed then
            {id = #id sec, cleanSectionSpan = NONE, kind = #kind sec,
             logicalPath = #logicalPath sec, entries = fixedEntries}
          else sec
        end
    | [] =>
        (case #kind sec of
           RootSection => sec
         | StandardSection r =>
             if String.size (#headerLineEnding r) > 0 then sec
             else
               {id = #id sec, cleanSectionSpan = NONE,
                kind = StandardSection {
                  cleanHeaderSpan = NONE, headerTrivia = #headerTrivia r, indent = #indent r,
                  path = #path r, headerRaw = #headerRaw r, wsBeforeComment = #wsBeforeComment r,
                  inlineComment = #inlineComment r, headerLineEnding = nl},
                logicalPath = #logicalPath sec, entries = []}
         | ArrayTableSection r =>
             if String.size (#headerLineEnding r) > 0 then sec
             else
               {id = #id sec, cleanSectionSpan = NONE,
                kind = ArrayTableSection {
                  cleanHeaderSpan = NONE, headerTrivia = #headerTrivia r, indent = #indent r,
                  path = #path r, elemIndex = #elemIndex r, headerRaw = #headerRaw r,
                  wsBeforeComment = #wsBeforeComment r, inlineComment = #inlineComment r,
                  headerLineEnding = nl},
                logicalPath = #logicalPath sec, entries = []})

  (* ---- Recursive update inside a cst_val (for inline tables & arrays) ---- *)
  fun evalCstVal (v : cst_val) : Toml.value =
    case v of
      CleanVal {value, ...} => value
    | DirtyScalar {value, ...} => value
    | DirtyArray {items, ...} => Toml.Array (List.map (fn it => evalCstVal (#value it)) items)
    | DirtyInlineTable {entries, ...} =>
        let
          fun insDotted ([], _, kvs) = kvs
            | insDotted ([k], vv, kvs) =
                let
                  fun repl [] = [(k, vv)]
                    | repl ((k0, v0) :: rest) = if k0 = k then (k, vv) :: rest else (k0, v0) :: repl rest
                in repl kvs end
            | insDotted (k :: ks, vv, kvs) =
                let
                  fun upd [] = [(k, Toml.Table (insDotted (ks, vv, [])))]
                    | upd ((k0, Toml.Table sub) :: rest) =
                        if k0 = k then (k0, Toml.Table (insDotted (ks, vv, sub))) :: rest
                        else (k0, Toml.Table sub) :: upd rest
                    | upd (kv :: rest) = kv :: upd rest
                in upd kvs end
          val kvs = List.foldl (fn (e, acc) => insDotted (#keyParts e, evalCstVal (#value e), acc)) [] entries
        in
          Toml.Table kvs
        end

  fun keepLeadingBlanks (trivia : string, nl : string) : string =
    let
      val ls = String.fields (fn c => c = #"\n") (String.translate (fn #"\r" => "" | c => String.str c) trivia)
      fun takeBlanks [] = []
        | takeBlanks (l :: rest) =
            let val t = Substring.dropl (fn c => c = #" " orelse c = #"\t") (Substring.full l) in
              if Substring.size t = 0 then nl :: takeBlanks rest
              else []
            end
      val linesWithoutEnd =
        case List.rev ls of
          "" :: revRest => List.rev revRest
        | _ => ls
    in
      String.concat (takeBlanks linesWithoutEnd)
    end

  fun formatHeaderCommentBlock (indent : string, nl : string, cmtOpt : string option) : string =
    case cmtOpt of
      NONE => ""
    | SOME text =>
        let
          val ls = String.fields (fn c => c = #"\n") text
        in
          String.concat (List.map (fn l =>
            if String.size l = 0 then indent ^ "#" ^ nl
            else indent ^ "# " ^ l ^ nl) ls)
        end

  fun makeFreshVal (d : doc, v : Toml.value) : cst_val =
    DirtyScalar {rendered = renderTomlValInline (emitConfigForDoc d) v, value = v}

  fun normalizeIndex (i : int, len : int) : int =
    if i < 0 then len + i else i

  fun setInsideVal (d : doc, indent : string, cur : cst_val, segs : TomlPath.segment list, newVal : Toml.value) : cst_val =
    case segs of
      [] => makeFreshVal (d, newVal)
    | TomlPath.Index idx :: rest =>
        let
          val expanded =
            case cur of
              CleanVal {span = (lo, hi), value = Toml.Array _} =>
                expandCleanArray (#cfg d, #source d, lo, hi, indent)
            | DirtyArray _ => cur
            | _ => patchErr (TomlPos.Patch, "PT01", "cannot index non-array value")
        in
          case expanded of
            DirtyArray {layout, indent = ind, trailingComma, items} =>
              let
                val n = List.length items
                val pos = normalizeIndex (idx, n)
                val () =
                  if pos < 0 orelse pos >= n then
                    patchErr (TomlPos.Patch, "PT02", "array index out of bounds")
                  else ()
                fun upd (k, []) = []
                  | upd (k, it :: xs) =
                      if k = pos then
                        {leadingTrivia = #leadingTrivia it,
                         value = setInsideVal (d, ind ^ "  ", #value it, rest, newVal),
                         inlineComment = #inlineComment it} :: xs
                      else it :: upd (k + 1, xs)
              in
                DirtyArray {layout = layout, indent = ind, trailingComma = trailingComma, items = upd (0, items)}
              end
          | _ => patchErr (TomlPos.Patch, "PT01", "expected array")
        end
    | TomlPath.Append :: rest =>
        if not (List.null rest) then
          patchErr (TomlPos.Patch, "PT03", "Append segment must be final segment")
        else
          let
            val expanded =
              case cur of
                CleanVal {span = (lo, hi), value = Toml.Array _} =>
                  expandCleanArray (#cfg d, #source d, lo, hi, indent)
              | DirtyArray _ => cur
              | _ => patchErr (TomlPos.Patch, "PT01", "cannot append to non-array value")
          in
            case expanded of
              DirtyArray {layout, indent = ind, trailingComma, items} =>
                let
                  val newItem : cst_arr_item = {
                    leadingTrivia = "",
                    value = makeFreshVal (d, newVal),
                    inlineComment = NONE
                  }
                in
                  DirtyArray {layout = layout, indent = ind, trailingComma = trailingComma, items = items @ [newItem]}
                end
            | _ => patchErr (TomlPos.Patch, "PT01", "expected array")
          end
    | TomlPath.Key k :: rest =>
        let
          val expanded =
            case cur of
              CleanVal {span = (lo, hi), value = Toml.Table _} =>
                expandCleanInlineTable (#cfg d, #source d, lo, hi, indent)
            | DirtyInlineTable _ => cur
            | _ => patchErr (TomlPos.Patch, "PT04", "cannot traverse key into non-table value: " ^ k)
        in
          case expanded of
            DirtyInlineTable {multiline, indent = ind, trailingComma, entries} =>
              let
                val targetSegs = TomlPath.Key k :: rest
                fun tryUpdate [] = NONE
                  | tryUpdate (e :: es) =
                      let val eSegs = List.map TomlPath.Key (#keyParts e) in
                        case dropPrefix (eSegs, targetSegs) of
                          SOME rem =>
                            let
                              val updated : cst_inline_entry = {
                                leadingTrivia = #leadingTrivia e,
                                keyParts = #keyParts e,
                                keyRaw = #keyRaw e,
                                eqRaw = #eqRaw e,
                                value = setInsideVal (d, ind ^ "  ", #value e, rem, newVal),
                                inlineComment = #inlineComment e
                              }
                            in
                              SOME (updated :: es)
                            end
                        | NONE =>
                            Option.map (fn es' => e :: es') (tryUpdate es)
                      end
              in
                case tryUpdate entries of
                  SOME entries' =>
                    DirtyInlineTable {multiline = multiline, indent = ind, trailingComma = trailingComma, entries = entries'}
                | NONE =>
                    let
                      val keysStr =
                        List.map (fn TomlPath.Key kk => (TomlEmitter.validateUtf8 kk; kk)
                                   | _ => patchErr (TomlPos.Patch, "PT05", "cannot create non-key path inside inline table"))
                          targetSegs
                      val newEnt : cst_inline_entry = {
                        leadingTrivia = "",
                        keyParts = keysStr,
                        keyRaw = TomlEmitter.formatDottedKey keysStr,
                        eqRaw = " = ",
                        value = makeFreshVal (d, newVal),
                        inlineComment = NONE
                      }
                      (* If targetSegs replaces existing dotted entries (e.g. a.b = 1, a.c = 2 -> a = 99), strip them cleanly *)
                      fun replacePrefixed ([], replaced, acc) =
                            if replaced then List.rev acc else List.rev (newEnt :: acc)
                        | replacePrefixed (e :: es, replaced, acc) =
                            let val eSegs = List.map TomlPath.Key (#keyParts e) in
                              if isPrefix (targetSegs, eSegs) then
                                if not replaced then replacePrefixed (es, true, newEnt :: acc)
                                else replacePrefixed (es, true, acc)
                              else replacePrefixed (es, replaced, e :: acc)
                            end
                    in
                      DirtyInlineTable {multiline = multiline, indent = ind, trailingComma = trailingComma,
                                        entries = replacePrefixed (entries, false, [])}
                    end
              end
          | _ => patchErr (TomlPos.Patch, "PT04", "expected inline table")
        end
    | _ => patchErr (TomlPos.Path, "PT06", "non-concrete segment in update path")

  fun deleteInsideVal (d : doc, indent : string, cur : cst_val, segs : TomlPath.segment list) : cst_val =
    case segs of
      [] => patchErr (TomlPos.Patch, "PT07", "empty delete path inside value")
    | [TomlPath.Index idx] =>
        let
          val expanded =
            case cur of
              CleanVal {span = (lo, hi), value = Toml.Array _} =>
                expandCleanArray (#cfg d, #source d, lo, hi, indent)
            | DirtyArray _ => cur
            | _ => patchErr (TomlPos.Patch, "PT01", "cannot delete index from non-array")
        in
          case expanded of
            DirtyArray {layout, indent = ind, trailingComma, items} =>
              let
                val n = List.length items
                val pos = normalizeIndex (idx, n)
                val () = if pos < 0 orelse pos >= n then patchErr (TomlPos.Patch, "PT02", "array index out of bounds") else ()
                fun rem (_, []) = []
                  | rem (k, it :: xs) = if k = pos then xs else it :: rem (k + 1, xs)
              in
                DirtyArray {layout = layout, indent = ind, trailingComma = trailingComma, items = rem (0, items)}
              end
          | _ => patchErr (TomlPos.Patch, "PT01", "expected array")
        end
    | TomlPath.Index idx :: rest =>
        let
          val expanded =
            case cur of
              CleanVal {span = (lo, hi), value = Toml.Array _} =>
                expandCleanArray (#cfg d, #source d, lo, hi, indent)
            | DirtyArray _ => cur
            | _ => patchErr (TomlPos.Patch, "PT01", "cannot index non-array")
        in
          case expanded of
            DirtyArray {layout, indent = ind, trailingComma, items} =>
              let
                val n = List.length items
                val pos = normalizeIndex (idx, n)
                val () = if pos < 0 orelse pos >= n then patchErr (TomlPos.Patch, "PT02", "array index out of bounds") else ()
                fun upd (_, []) = []
                  | upd (k, it :: xs) =
                      if k = pos then
                        {leadingTrivia = #leadingTrivia it,
                         value = deleteInsideVal (d, ind ^ "  ", #value it, rest),
                         inlineComment = #inlineComment it} :: xs
                      else it :: upd (k + 1, xs)
              in
                DirtyArray {layout = layout, indent = ind, trailingComma = trailingComma, items = upd (0, items)}
              end
          | _ => patchErr (TomlPos.Patch, "PT01", "expected array")
        end
    | TomlPath.Key k :: rest =>
        let
          val expanded =
            case cur of
              CleanVal {span = (lo, hi), value = Toml.Table _} =>
                expandCleanInlineTable (#cfg d, #source d, lo, hi, indent)
            | DirtyInlineTable _ => cur
            | _ => patchErr (TomlPos.Patch, "PT04", "cannot delete key from non-table: " ^ k)
        in
          case expanded of
            DirtyInlineTable {multiline, indent = ind, trailingComma, entries} =>
              let
                val targetSegs = TomlPath.Key k :: rest
                val deletedAny = ref false
                fun rem [] = []
                  | rem (e :: es) =
                      let val eSegs = List.map TomlPath.Key (#keyParts e) in
                        if isPrefix (targetSegs, eSegs) then
                          (deletedAny := true; rem es)
                        else
                          case dropPrefix (eSegs, targetSegs) of
                            SOME sub =>
                              (deletedAny := true;
                               {leadingTrivia = #leadingTrivia e,
                                keyParts = #keyParts e,
                                keyRaw = #keyRaw e,
                                eqRaw = #eqRaw e,
                                value = deleteInsideVal (d, ind ^ "  ", #value e, sub),
                                inlineComment = #inlineComment e} :: es)
                          | NONE => e :: rem es
                      end
                val entries' = rem entries
              in
                if not (!deletedAny) then
                  patchErr (TomlPos.Patch, "PT08", "key not found in inline table: " ^ k)
                else
                  DirtyInlineTable {multiline = multiline, indent = ind, trailingComma = trailingComma, entries = entries'}
              end
          | _ => patchErr (TomlPos.Patch, "PT04", "expected inline table")
        end
    | _ => patchErr (TomlPos.Path, "PT06", "non-concrete segment in delete path")

  fun withDocSections (d : doc, secs : cst_section list, insDelta : int, delDelta : int) : doc =
    {
      cfg = #cfg d,
      source = #source d,
      bomBytes = #bomBytes d,
      defaultLineEnding = #defaultLineEnding d,
      sections = secs,
      footerTrivia = #footerTrivia d,
      footerSpan = #footerSpan d,
      insertedCount = #insertedCount d + insDelta,
      deletedCount = #deletedCount d + delDelta
    }

  fun maxSectionId (secs : cst_section list) : int =
    List.foldl (fn (s, m) => Int.max (#id s, m)) 0 secs

  fun detectSectionIndent (sec : cst_section) : string =
    case #entries sec of
      e :: _ => #indent e
    | [] => ""

  fun buildFreshEntry (d : doc, indent : string, keyParts : string list, v : Toml.value) : cst_entry =
    {
      cleanLineSpan = NONE,
      headerTrivia = "",
      indent = indent,
      keyParts = keyParts,
      keyRaw = TomlEmitter.formatDottedKey keyParts,
      eqRaw = " = ",
      value = makeFreshVal (d, v),
      wsBeforeComment = "",
      inlineComment = NONE,
      lineEnding = #defaultLineEnding d
    }

  fun buildFreshTableSections (d : doc, basePath : string list, kvs : Toml.table, nextId : int, needLeadingBlank : bool) : cst_section list =
    let
      val () = checkTableKvs kvs
      val nl = #defaultLineEnding d
      val opts = emitConfigForDoc d
      val hdrTrivia = if needLeadingBlank then nl else ""
      fun isDirect (_, Toml.Table _) = false
        | isDirect (_, Toml.Array (Toml.Table _ :: rest)) =
            not (List.all (fn Toml.Table _ => true | _ => false) rest)
        | isDirect _ = true
      val directs = List.filter isDirect kvs
      val nested = List.filter (not o isDirect) kvs
      val ownEntries = List.map (fn (k, vv) => buildFreshEntry (d, "", [k], vv)) directs
      val headerSec : cst_section = {
        id = nextId,
        cleanSectionSpan = NONE,
        kind = StandardSection {
          cleanHeaderSpan = NONE,
          headerTrivia = hdrTrivia,
          indent = "",
          path = basePath,
          headerRaw = "[" ^ TomlEmitter.formatDottedKey basePath ^ "]",
          wsBeforeComment = "",
          inlineComment = NONE,
          headerLineEnding = nl
        },
        logicalPath = List.map TomlPath.Key basePath,
        entries = ownEntries
      }
      val idRef = ref (nextId + 1)
      fun nextI () = let val x = !idRef in idRef := x + 1; x end
      val nestedSecs =
        List.concat (List.map (fn (k, vv) =>
          case vv of
            Toml.Table sub => buildFreshTableSections (d, basePath @ [k], sub, nextI (), true)
          | Toml.Array elems =>
              let
                fun buildAots (_, []) = []
                  | buildAots (idx, Toml.Table ekvs :: rest) =
                      let
                        val aotSec : cst_section = {
                          id = nextI (),
                          cleanSectionSpan = NONE,
                          kind = ArrayTableSection {
                            cleanHeaderSpan = NONE,
                            headerTrivia = nl,
                            indent = "",
                            path = basePath @ [k],
                            elemIndex = idx,
                            headerRaw = "[[" ^ TomlEmitter.formatDottedKey (basePath @ [k]) ^ "]]",
                            wsBeforeComment = "",
                            inlineComment = NONE,
                            headerLineEnding = nl
                          },
                          logicalPath = List.map TomlPath.Key (basePath @ [k]) @ [TomlPath.Index idx],
                          entries = List.map (fn (ek, ev) => buildFreshEntry (d, "", [ek], ev)) ekvs
                        }
                      in
                        aotSec :: buildAots (idx + 1, rest)
                      end
                  | buildAots (idx, _ :: rest) = buildAots (idx + 1, rest)
              in
                buildAots (0, elems)
              end
          | _ => []) nested)
      val _ = opts
    in
      if List.null ownEntries andalso not (List.null nestedSecs) then nestedSecs
      else headerSec :: nestedSecs
    end

  fun allKeys (segs : TomlPath.segment list) : string list option =
    let
      fun loop ([], acc) = SOME (List.rev acc)
        | loop (TomlPath.Key k :: rest, acc) = loop (rest, k :: acc)
        | loop _ = NONE
    in
      loop (segs, [])
    end

  fun splitLastSeg [] = NONE
    | splitLastSeg [x] = SOME ([], x)
    | splitLastSeg (x :: xs) =
        Option.map (fn (p, l) => (x :: p, l)) (splitLastSeg xs)

  fun isDocNonEmpty (d : doc) : bool =
    String.size (#bomBytes d) > 0
    orelse String.size (#footerTrivia d) > 0
    orelse List.exists (fn sec =>
      case #kind sec of
        RootSection => not (List.null (#entries sec))
      | _ => true) (#sections d)

  fun countAotAt (secs : cst_section list, prefixSegs : TomlPath.segment list) : int =
    List.foldl (fn (sec, maxIdx) =>
      case dropPrefix (prefixSegs, #logicalPath sec) of
        SOME (TomlPath.Index idx :: _) => Int.max (maxIdx, idx + 1)
      | _ => maxIdx) 0 secs

  fun resolveSectionNegIndices (d : doc, segs : TomlPath.segment list) : TomlPath.segment list =
    let
      fun go (prefixRev, []) = List.rev prefixRev
        | go (prefixRev, TomlPath.Index i :: rest) =
            if i < 0 then
              let
                val pref = List.rev prefixRev
                val cnt = countAotAt (#sections d, pref)
              in
                if cnt > 0 then
                  let val norm = cnt + i in
                    if norm < 0 then patchErr (TomlPos.Patch, "PT02", "array-of-tables index out of bounds")
                    else go (TomlPath.Index norm :: prefixRev, rest)
                  end
                else
                  List.revAppend (prefixRev, TomlPath.Index i :: rest)
              end
            else go (TomlPath.Index i :: prefixRev, rest)
        | go (prefixRev, s :: rest) = go (s :: prefixRev, rest)
    in
      go ([], segs)
    end

  fun deleteBySegs (d : doc, segs : TomlPath.segment list) : doc =
    let
      (* 1. Try deleting an entry or inside an entry's array/inline-table *)
      fun tryDelInSections [] = NONE
        | tryDelInSections (sec :: rest) =
            let
              fun tryDelEntries [] = NONE
                | tryDelEntries (e :: es) =
                    let val fp = entryFullPath (sec, e) in
                      if fp = segs then SOME es
                      else
                        case dropPrefix (fp, segs) of
                          SOME rem =>
                            let
                              val updatedVal = deleteInsideVal (d, #indent e, #value e, rem)
                              val updatedE : cst_entry = {
                                cleanLineSpan = NONE,
                                headerTrivia = #headerTrivia e,
                                indent = #indent e,
                                keyParts = #keyParts e,
                                keyRaw = #keyRaw e,
                                eqRaw = #eqRaw e,
                                value = updatedVal,
                                wsBeforeComment = #wsBeforeComment e,
                                inlineComment = #inlineComment e,
                                lineEnding = #lineEnding e
                              }
                            in
                              SOME (updatedE :: es)
                            end
                        | NONE => Option.map (fn es' => e :: es') (tryDelEntries es)
                    end
            in
              case tryDelEntries (#entries sec) of
                SOME entries' =>
                  SOME ({id = #id sec, cleanSectionSpan = NONE, kind = #kind sec,
                         logicalPath = #logicalPath sec, entries = entries'} :: rest)
              | NONE => Option.map (fn r => sec :: r) (tryDelInSections rest)
            end
    in
      case tryDelInSections (#sections d) of
        SOME secs' => withDocSections (d, secs', 0, 1)
      | NONE =>
          (* 2. Try deleting matching sections (table or AoT element + child subtables) and dotted entries under segs *)
          let
            val deletedAny = ref false
            fun filterSec (sec : cst_section) : cst_section option =
              if isPrefix (segs, #logicalPath sec) andalso not (List.null (#logicalPath sec)) then
                (deletedAny := true; NONE)
              else
                let
                  val origLen = List.length (#entries sec)
                  val kept = List.filter (fn e => not (isPrefix (segs, entryFullPath (sec, e)))) (#entries sec)
                in
                  if List.length kept < origLen then
                    (deletedAny := true;
                     SOME {id = #id sec, cleanSectionSpan = NONE, kind = #kind sec,
                           logicalPath = #logicalPath sec, entries = kept})
                  else SOME sec
                end
            val secs' = List.mapPartial filterSec (#sections d)
          in
            if !deletedAny then withDocSections (d, secs', 0, 1)
            else patchErr (TomlPos.Patch, "PT14", "path not found for delete: " ^ TomlPath.toString (TomlPath.fromSegments segs))
          end
    end

  fun delete (d : doc, p : TomlPath.path) : doc =
    let
      val () = if TomlPath.isConcrete p then () else patchErr (TomlPos.Path, "PT06", "delete requires a concrete path")
      val segs0 = TomlPath.segments p
      val () = if List.null segs0 then patchErr (TomlPos.Patch, "PT13", "cannot delete document root") else ()
      val segs = resolveSectionNegIndices (d, segs0)
    in
      deleteBySegs (d, segs)
    end

  fun existsAsTableOrSub (d : doc, segs : TomlPath.segment list) : bool =
    List.exists (fn sec =>
      (not (List.null (#logicalPath sec)) andalso isPrefix (segs, #logicalPath sec))
      orelse List.exists (fn e => isPrefix (segs, entryFullPath (sec, e))) (#entries sec))
      (#sections d)

  fun sharesNonEmptyKeyPrefix (ks1 : string list, ks2 : string list) : bool =
    case (ks1, ks2) of
      (a :: _, b :: _) => a = b
    | _ => false

  (* ---- Core surgical set ---- *)
  fun set (d : doc, p : TomlPath.path, newVal : Toml.value) : doc =
    let
      val () = if TomlPath.isConcrete p then () else patchErr (TomlPos.Path, "PT06", "set requires a concrete path")
      val segs0 = TomlPath.segments p
      val nl = #defaultLineEnding d
      val () =
        if List.null segs0 then patchErr (TomlPos.Patch, "PT09", "cannot replace root table directly with set; use mergeTable or fromValue")
        else ()
      val segs = resolveSectionNegIndices (d, segs0)

      (* 1. Try updating an existing entry (exact match or prefix into array/inline-table) *)
      fun tryPatchSections [] = NONE
        | tryPatchSections (sec :: rest) =
            let
              fun tryEntries [] = NONE
                | tryEntries (e :: es) =
                    let val fp = entryFullPath (sec, e) in
                      case dropPrefix (fp, segs) of
                        SOME rem =>
                          let
                            val newCstVal = setInsideVal (d, #indent e, #value e, rem, newVal)
                            val updatedE : cst_entry = {
                              cleanLineSpan = NONE,
                              headerTrivia = #headerTrivia e,
                              indent = #indent e,
                              keyParts = #keyParts e,
                              keyRaw = #keyRaw e,
                              eqRaw = #eqRaw e,
                              value = newCstVal,
                              wsBeforeComment = #wsBeforeComment e,
                              inlineComment = #inlineComment e,
                              lineEnding = #lineEnding e
                            }
                          in
                            SOME (updatedE :: es)
                          end
                      | NONE => Option.map (fn es' => e :: es') (tryEntries es)
                    end
            in
              case tryEntries (#entries sec) of
                SOME entries' =>
                  let
                    val sec' : cst_section = {
                      id = #id sec,
                      cleanSectionSpan = NONE,
                      kind = #kind sec,
                      logicalPath = #logicalPath sec,
                      entries = entries'
                    }
                  in
                    SOME (sec' :: rest)
                  end
              | NONE => Option.map (fn rest' => sec :: rest') (tryPatchSections rest)
            end
    in
      case tryPatchSections (#sections d) of
        SOME secs' => withDocSections (d, secs', 0, 0)
      | NONE =>
          let
            (* If segs already names an existing table section / dotted subtable, remove it first to avoid redefining *)
            val (dWork, isReplacement) =
              if existsAsTableOrSub (d, segs) then
                let val dDel = deleteBySegs (d, segs) in
                  ({cfg = #cfg dDel, source = #source dDel, bomBytes = #bomBytes dDel,
                    defaultLineEnding = #defaultLineEnding dDel, sections = #sections dDel,
                    footerTrivia = #footerTrivia dDel, footerSpan = #footerSpan dDel,
                    insertedCount = #insertedCount d, deletedCount = #deletedCount d}, true)
                end
              else (d, false)
            val insDelta = if isReplacement then 0 else 1
          in
            case splitLastSeg segs of
              SOME (parentSegs, TomlPath.Key newKey) =>
                let
                  val () = TomlEmitter.validateUtf8 newKey

                  fun tryInsertInSec [] = NONE
                    | tryInsertInSec (sec :: rest) =
                        if #logicalPath sec = parentSegs then
                          let
                            val ind = detectSectionIndent sec
                            val fixedSec = ensureSectionEndsWithNl (nl, sec)
                            val newEnt = buildFreshEntry (dWork, ind, [newKey], newVal)
                            val sec' : cst_section = {
                              id = #id fixedSec,
                              cleanSectionSpan = NONE,
                              kind = #kind fixedSec,
                              logicalPath = #logicalPath fixedSec,
                              entries = #entries fixedSec @ [newEnt]
                            }
                          in
                            SOME (sec' :: rest)
                          end
                        else Option.map (fn r => sec :: r) (tryInsertInSec rest)

                  (* If parent table was defined by dotted keys in an ancestor section, extend it with a dotted key there *)
                  fun tryInsertDottedInSec [] = NONE
                    | tryInsertDottedInSec (sec :: rest) =
                        (case dropPrefix (#logicalPath sec, segs) of
                           SOME relSegs =>
                             (case allKeys relSegs of
                                SOME relKeys =>
                                  if List.length relKeys >= 2
                                     andalso List.exists (fn e => sharesNonEmptyKeyPrefix (#keyParts e, relKeys)) (#entries sec) then
                                    let
                                      val ind = detectSectionIndent sec
                                      val newEnt = buildFreshEntry (dWork, ind, relKeys, newVal)
                                      fun insAfterLast ([], _) = [newEnt]
                                        | insAfterLast (es, lastIdx) =
                                            let
                                              fun go (_, []) = []
                                                | go (i, e :: tail) =
                                                    if i = lastIdx then
                                                      let
                                                        val eFixed =
                                                          if String.size (#lineEnding e) > 0 then e
                                                          else {cleanLineSpan = NONE, headerTrivia = #headerTrivia e,
                                                                indent = #indent e, keyParts = #keyParts e,
                                                                keyRaw = #keyRaw e, eqRaw = #eqRaw e,
                                                                value = #value e, wsBeforeComment = #wsBeforeComment e,
                                                                inlineComment = #inlineComment e, lineEnding = nl}
                                                      in
                                                        eFixed :: newEnt :: tail
                                                      end
                                                    else e :: go (i + 1, tail)
                                            in
                                              go (0, es)
                                            end
                                      fun findLastMatch (_, lastM, []) = lastM
                                        | findLastMatch (i, lastM, e :: tail) =
                                            if sharesNonEmptyKeyPrefix (#keyParts e, relKeys) then
                                              findLastMatch (i + 1, i, tail)
                                            else findLastMatch (i + 1, lastM, tail)
                                      val lastIdx = findLastMatch (0, ~1, #entries sec)
                                      val sec' : cst_section = {
                                        id = #id sec,
                                        cleanSectionSpan = NONE,
                                        kind = #kind sec,
                                        logicalPath = #logicalPath sec,
                                        entries = insAfterLast (#entries sec, lastIdx)
                                      }
                                    in
                                      SOME (sec' :: rest)
                                    end
                                  else Option.map (fn r => sec :: r) (tryInsertDottedInSec rest)
                              | NONE => Option.map (fn r => sec :: r) (tryInsertDottedInSec rest))
                         | NONE => Option.map (fn r => sec :: r) (tryInsertDottedInSec rest))
                in
                  case newVal of
                    Toml.Table subKvs =>
                      (case allKeys segs of
                         SOME ks =>
                           let
                             val revSecs = List.rev (#sections dWork)
                             val fixedLast =
                               case revSecs of
                                 [] => []
                               | last :: earlier => List.rev (ensureSectionEndsWithNl (nl, last) :: earlier)
                             val nonEmptyBefore = isDocNonEmpty dWork
                             val newSecs = buildFreshTableSections (dWork, ks, subKvs, maxSectionId (#sections dWork) + 1, nonEmptyBefore)
                           in
                             withDocSections (dWork, fixedLast @ newSecs, insDelta, 0)
                           end
                       | NONE =>
                           (case tryInsertInSec (#sections dWork) of
                              SOME secs' => withDocSections (dWork, secs', insDelta, 0)
                            | NONE => patchErr (TomlPos.Patch, "PT10", "cannot create section under non-key path")))
                  | _ =>
                      (case tryInsertInSec (#sections dWork) of
                         SOME secs' => withDocSections (dWork, secs', insDelta, 0)
                       | NONE =>
                           (case tryInsertDottedInSec (#sections dWork) of
                              SOME secs' => withDocSections (dWork, secs', insDelta, 0)
                            | NONE =>
                                (case allKeys parentSegs of
                                   SOME parentKeys =>
                                     let
                                       val revSecs = List.rev (#sections dWork)
                                       val fixedLast =
                                         case revSecs of
                                           [] => []
                                         | last :: earlier => List.rev (ensureSectionEndsWithNl (nl, last) :: earlier)
                                       val nonEmptyBefore = isDocNonEmpty dWork
                                       val newSecs = buildFreshTableSections (dWork, parentKeys, [(newKey, newVal)], maxSectionId (#sections dWork) + 1, nonEmptyBefore)
                                     in
                                       withDocSections (dWork, fixedLast @ newSecs, insDelta, 0)
                                     end
                                 | NONE => patchErr (TomlPos.Patch, "PT11", "parent path does not exist"))))
                end
            | _ => patchErr (TomlPos.Patch, "PT12", "cannot insert at path: " ^ TomlPath.toString p)
          end
    end
end
