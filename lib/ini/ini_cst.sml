(* Lossless dual physical/logical byte-span-preserving Concrete Syntax Tree
   (CST) engine for lib/ini (docs/plans/lib/ini.md, M6/M7).

   Every physical block, section header, entry (including multi-line
   continuations), comment (including disabled `# key = val` / `; key = val`
   entries), and blank line holds an exact Clean byte slice into `source`,
   turning Dirty only when edited. Zero-edit round-trips satisfy:
     toString (parseWith cfg s) = s
     toBytes (parseBytes cfg b) = b *)
structure IniCst =
struct
  type raw_slice = {lo : int, hi : int}

  datatype span_text =
      Clean of raw_slice
    | Dirty of string

  type header_node = {
    raw : span_text,
    indent : string,
    header : Ini.section_key,
    beforeCommentWs : string,
    inlineComment : (char * string) option,
    eol : string
  }

  type entry_node = {
    raw : span_text,
    indent : string,
    key : string,
    arrayKey : IniStream.array_key option,
    afterKeyWs : string,
    delimiter : char option,
    afterDelimWs : string,
    value : string option,
    rawValue : string option,
    quoteChar : char option,
    beforeCommentWs : string,
    inlineComment : (char * string) option,
    eol : string
  }

  type comment_node = {
    raw : span_text,
    indent : string,
    prefix : char,
    text : string,
    (* Recognized disabled entry `# key = val` / `; key = val` *)
    disabledEntry : {
      afterPrefixWs : string,
      key : string,
      afterKeyWs : string,
      delimiter : char,
      afterDelimWs : string,
      rawRest : string
    } option,
    eol : string
  }

  datatype item =
      ItemEntry of entry_node
    | ItemComment of comment_node
    | ItemBlank of {raw : span_text}

  type block = {
    header : Ini.section_key,
    headerNode : header_node option,
    items : item list
  }

  type doc = {
    source : string,
    cfg : IniConfig.config,
    encoding : Encoding.scheme,
    hasBom : bool,
    lineEnding : string,
    blocks : block list,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  fun spanLen (source : string, st : span_text) : int =
    case st of
      Clean {lo, hi} => hi - lo
    | Dirty s => String.size s

  fun renderSpan (source : string, st : span_text) : string =
    case st of
      Clean {lo, hi} => String.substring (source, lo, hi - lo)
    | Dirty s => s

  fun preservedOfSpan (st : span_text) : int =
    case st of
      Clean {lo, hi} => hi - lo
    | Dirty _ => 0

  (* Split `source` into exact physical lines with exact [lo, hi) and eol spans. *)
  type phys_line = {
    text : string,
    eol : string,
    lo : int,
    hi : int, (* includes eol *)
    lineNo : int
  }

  fun splitPhysLines (source : string) : phys_line list * string =
    let
      val n = String.size source
      fun scan (i, lineNo, crlfCount, lfCount, acc) =
        if i >= n then
          let
            val domEol = if crlfCount > lfCount then "\r\n" else "\n"
          in
            (List.rev acc, domEol)
          end
        else
          let
            fun findEol j =
              if j >= n then (n, "")
              else
                let val c = String.sub (source, j)
                in
                  if c = #"\r" then
                    if j + 1 < n andalso String.sub (source, j + 1) = #"\n" then (j, "\r\n")
                    else (j, "\r")
                  else if c = #"\n" then (j, "\n")
                  else findEol (j + 1)
                end
            val (eolStart, eol) = findEol i
            val eolLen = String.size eol
            val hi = eolStart + eolLen
            val pl : phys_line = {
              text = String.substring (source, i, eolStart - i),
              eol = eol,
              lo = i,
              hi = hi,
              lineNo = lineNo
            }
            val (c1, l1) =
              if eol = "\r\n" then (crlfCount + 1, lfCount)
              else if eol = "\n" then (crlfCount, lfCount + 1)
              else (crlfCount, lfCount)
          in
            scan (hi, lineNo + 1, c1, l1, pl :: acc)
          end
    in
      scan (0, 1, 0, 0, [])
    end

  (* Detect if a comment line looks like a commented-out `key = val` / `key : val`. *)
  fun detectDisabledEntry (cfg : IniConfig.config, commentBody : string) =
    let
      val n = String.size commentBody
      val kLo = IniLexer.skipHspace (commentBody, 0)
      val afterPrefixWs = String.substring (commentBody, 0, kLo)
      val delims = IniConfig.delimitersOf cfg
      fun findDelim i =
        if i >= n then NONE
        else
          let val c = String.sub (commentBody, i)
          in
            if IniLexer.charIn (c, delims) then SOME (i, c)
            else if c = #"[" orelse c = #"]" then NONE
            else findDelim (i + 1)
          end
    in
      if kLo >= n then NONE
      else
        case findDelim kLo of
          NONE => NONE
        | SOME (dIdx, dChar) =>
            let
              val kHi = IniLexer.trimRightHspaceIdx (commentBody, kLo, dIdx)
              val kStr = String.substring (commentBody, kLo, kHi - kLo)
              val afterKeyWs = String.substring (commentBody, kHi, dIdx - kHi)
              val vLo = IniLexer.skipHspace (commentBody, dIdx + 1)
              val afterDelimWs = String.substring (commentBody, dIdx + 1, vLo - dIdx - 1)
              val rawRest = String.substring (commentBody, vLo, n - vLo)
              (* Reject prose sentences like `# Note: foo = bar` where key has spaces *)
              val validKey =
                String.size kStr > 0
                andalso not (CharVector.exists (fn c => IniLexer.isHspace c orelse c = #"#" orelse c = #";") kStr)
            in
              if validKey then
                SOME {
                  afterPrefixWs = afterPrefixWs,
                  key = kStr,
                  afterKeyWs = afterKeyWs,
                  delimiter = dChar,
                  afterDelimWs = afterDelimWs,
                  rawRest = rawRest
                }
              else NONE
            end
    end

  fun detectQuoteChar (cfg : IniConfig.config, rawValOpt : string option) : char option =
    case IniConfig.quoteModeOf cfg of
      IniConfig.RawValue => NONE
    | IniConfig.FreedesktopEscape => NONE
    | _ =>
        (case rawValOpt of
           NONE => NONE
         | SOME rv =>
             let val m = String.size rv
             in
               if m >= 2 andalso String.sub (rv, 0) = #"\"" andalso String.sub (rv, m - 1) = #"\"" then SOME #"\""
               else if m >= 2 andalso String.sub (rv, 0) = #"'" andalso String.sub (rv, m - 1) = #"'" then SOME #"'"
               else NONE
             end)

  fun fromLexArrayKey (ak : IniLexer.array_key option) : IniStream.array_key option =
    case ak of
      NONE => NONE
    | SOME IniLexer.ArrayPush => SOME IniStream.ArrayPush
    | SOME (IniLexer.ArrayAssoc s) => SOME (IniStream.ArrayAssoc s)

  fun toLexArrayKey (ak : IniStream.array_key option) : IniLexer.array_key option =
    case ak of
      NONE => NONE
    | SOME IniStream.ArrayPush => SOME IniLexer.ArrayPush
    | SOME (IniStream.ArrayAssoc s) => SOME (IniLexer.ArrayAssoc s)

  (* Parse a lossless CST from decoded UTF-8 `source` plus encoding/BOM metadata.
     Also validates against `Ini.parseWith cfg` so all dialect policies & limits apply identically. *)
  fun parseFromText (cfg : IniConfig.config, source : string, encoding : Encoding.scheme, hasBom : bool) : doc =
    let
      (* Full semantic & limit validation first via Ini.parseWith *)
      val _ = Ini.parseWith cfg source
      val (physLines, detectedEol) = splitPhysLines source
      val domEol =
        if List.null physLines then
          if IniConfig.dialectOf cfg = IniConfig.Windows then "\r\n" else "\n"
        else detectedEol
      val srcName = IniConfig.sourceNameOf cfg
      val mlMode = IniConfig.multilineModeOf cfg

      (* Extract exact raw value text and beforeCommentWs for a multi-line entry slice. *)
      fun extractMultiRaw (pl : phys_line, vStart : int, endHi : int, endEol : string,
                           icOpt : IniLexer.inline_comment option, icOnLastLine : bool) : string * string =
        let
          val absStart = #lo pl + vStart
          val absEnd0 = Int.max (absStart, endHi - String.size endEol)
        in
          case (icOpt, icOnLastLine) of
            (SOME ic, true) =>
              let
                val icLen = 1 + String.size (#text ic)
                val cStart = Int.max (absStart, absEnd0 - icLen)
                val vEnd = IniLexer.trimRightHspaceIdx (source, absStart, cStart)
              in
                (String.substring (source, absStart, vEnd - absStart),
                 String.substring (source, vEnd, cStart - vEnd))
              end
          | _ =>
              (String.substring (source, absStart, absEnd0 - absStart), "")
        end

      (* Helper to build a single-line or multi-line entry_node from physical line(s) *)
      fun makeEntryNode (pl : phys_line, e, endHi : int, finalEol : string,
                         fullValue : string option, fullRawVal : string option,
                         icOpt : IniLexer.inline_comment option, bcOverride : string option) : entry_node =
        let
          val txt = #text pl
          val indent = String.substring (txt, 0, #keyStart e)
          val (afterKeyWs, afterDelimWs, beforeCommentWs) =
            case #delimOffset e of
              NONE =>
                let
                  val bc =
                    case bcOverride of
                      SOME s => s
                    | NONE =>
                        (case icOpt of
                           SOME ic =>
                             let val cIdx = #startCol ic - 1
                             in if cIdx >= #keyEnd e then String.substring (txt, #keyEnd e, cIdx - #keyEnd e) else " " end
                         | NONE => "")
                in
                  ("", "", bc)
                end
            | SOME dIdx =>
                let
                  val ak = String.substring (txt, #keyEnd e, dIdx - #keyEnd e)
                  val vStart = Option.getOpt (#valStart e, dIdx + 1)
                  val vEnd = Option.getOpt (#valEnd e, vStart)
                  val ad = String.substring (txt, dIdx + 1, vStart - dIdx - 1)
                  val bc =
                    case bcOverride of
                      SOME s => s
                    | NONE =>
                        (case icOpt of
                           SOME ic =>
                             let val cIdx = #startCol ic - 1
                             in
                               if endHi = #hi pl andalso cIdx >= vEnd then
                                 String.substring (txt, vEnd, cIdx - vEnd)
                               else " "
                             end
                         | NONE => "")
                in
                  (ak, ad, bc)
                end
          val icPair = Option.map (fn ic => (#prefix ic, #text ic)) icOpt
        in
          {
            raw = Clean {lo = #lo pl, hi = endHi},
            indent = indent,
            key = #key e,
            arrayKey = fromLexArrayKey (#arrayKey e),
            afterKeyWs = afterKeyWs,
            delimiter = #delimiter e,
            afterDelimWs = afterDelimWs,
            value = fullValue,
            rawValue = fullRawVal,
            quoteChar = detectQuoteChar (cfg, fullRawVal),
            beforeCommentWs = beforeCommentWs,
            inlineComment = icPair,
            eol = finalEol
          }
        end

      (* Consume physical lines into physical blocks while preserving exact spans *)
      fun consume (lines : phys_line list, curBlock : block, blocksRev : block list) : block list =
        case lines of
          [] =>
            let
              val finalBlocks =
                if #header curBlock = Ini.Root andalso List.null (#items curBlock) andalso not (List.null blocksRev) then
                  blocksRev
                else curBlock :: blocksRev
            in
              List.rev (List.map (fn b => {header = #header b, headerNode = #headerNode b, items = List.rev (#items b)}) finalBlocks)
            end
        | pl :: rest =>
            let
              val lk = IniLexer.lexLine (cfg, srcName, #lo pl, #lineNo pl, #text pl)
              fun pushItem it =
                {header = #header curBlock, headerNode = #headerNode curBlock, items = it :: #items curBlock}
            in
              case lk of
                IniLexer.LineBlank =>
                  consume (rest, pushItem (ItemBlank {raw = Clean {lo = #lo pl, hi = #hi pl}}), blocksRev)
              | IniLexer.LineComment {prefix, text, col} =>
                  let
                    val indent = String.substring (#text pl, 0, col - 1)
                    val cn : comment_node = {
                      raw = Clean {lo = #lo pl, hi = #hi pl},
                      indent = indent,
                      prefix = prefix,
                      text = text,
                      disabledEntry = detectDisabledEntry (cfg, text),
                      eol = #eol pl
                    }
                  in
                    consume (rest, pushItem (ItemComment cn), blocksRev)
                  end
              | IniLexer.LineSection {name, subsection, rawHeader, inlineComment} =>
                  let
                    val first = IniLexer.skipHspace (#text pl, 0)
                    val indent = String.substring (#text pl, 0, first)
                    val hdrEnd = first + String.size rawHeader
                    val bc =
                      case inlineComment of
                        SOME ic =>
                          let val cIdx = #startCol ic - 1
                          in if cIdx >= hdrEnd then String.substring (#text pl, hdrEnd, cIdx - hdrEnd) else " " end
                      | NONE => ""
                    val sk = Ini.Section {name = name, subsection = subsection}
                    val hn : header_node = {
                      raw = Clean {lo = #lo pl, hi = #hi pl},
                      indent = indent,
                      header = sk,
                      beforeCommentWs = bc,
                      inlineComment = Option.map (fn ic => (#prefix ic, #text ic)) inlineComment,
                      eol = #eol pl
                    }
                    val nextBlocksRev =
                      if #header curBlock = Ini.Root andalso List.null (#items curBlock) then blocksRev
                      else curBlock :: blocksRev
                    val newBlock : block = {header = sk, headerNode = SOME hn, items = []}
                  in
                    consume (rest, newBlock, nextBlocksRev)
                  end
              | IniLexer.LineEntry e =>
                  (* Handle multi-line continuations so the whole logical entry is one ItemEntry *)
                  if #needsBackslashCont e then
                    case mlMode of
                      IniConfig.BackslashContinuation {joinWith, skipComments} =>
                        let
                          val rawAfter = Option.getOpt (#rawAfterDelim e, "")
                          val stripped0 = IniLexer.stripTrailingBackslash rawAfter
                          val part0 = if skipComments then IniLexer.trimHspace stripped0 else stripped0
                          fun gather (rem, partsRev, inQ, lastHi, lastEol) =
                            case rem of
                              [] => (rem, partsRev, lastHi, lastEol)
                            | nx :: rem2 =>
                                let
                                  val f = IniLexer.skipHspace (#text nx, 0)
                                  val isCom =
                                    skipComments andalso f < String.size (#text nx)
                                    andalso IniLexer.charIn (String.sub (#text nx, f), IniConfig.commentPrefixesOf cfg)
                                in
                                  if isCom then
                                    gather (rem2, partsRev, inQ, #hi nx, #eol nx)
                                  else
                                    let
                                      val (cont, nextInQ) = IniLexer.scanBackslashCont (cfg, #text nx, inQ)
                                      val rawP = if cont then IniLexer.stripTrailingBackslash (#text nx) else #text nx
                                      val part = if skipComments then IniLexer.trimHspace rawP else rawP
                                    in
                                      if cont then gather (rem2, part :: partsRev, nextInQ, #hi nx, #eol nx)
                                      else (rem2, part :: partsRev, #hi nx, #eol nx)
                                    end
                                end
                          val (remAfter, partsRev, endHi, endEol) =
                            gather (rest, [part0], #backslashContInQuote e, #hi pl, #eol pl)
                          val joined = String.concatWith joinWith (List.rev partsRev)
                          val (decVal, icOpt, _) =
                            IniLexer.decodeValue (cfg, srcName, #lo pl, #lineNo pl, Option.getOpt (#valStart e, 0) + 1, joined)
                          val vStart = Option.getOpt (#valStart e, 0)
                          val (rawMulti, bcMulti) = extractMultiRaw (pl, vStart, endHi, endEol, icOpt, true)
                          val en = makeEntryNode (pl, e, endHi, endEol, SOME decVal, SOME rawMulti, icOpt, SOME bcMulti)
                        in
                          consume (remAfter, pushItem (ItemEntry en), blocksRev)
                        end
                    | _ =>
                        let val en = makeEntryNode (pl, e, #hi pl, #eol pl, #value e, #rawValue e, #inlineComment e, NONE)
                        in consume (rest, pushItem (ItemEntry en), blocksRev) end
                  else if #unclosedQuote e then
                    let
                      val raw0 = Option.getOpt (#rawAfterDelim e, "")
                      val qChar = Option.getOpt (IniLexer.openingQuoteChar raw0, #"\"")
                      val hasEsc = (IniConfig.quoteModeOf cfg = IniConfig.StandardQuoted andalso qChar = #"\"")
                      fun gatherQ (rem, linesRev, lastHi, lastEol) =
                        case rem of
                          [] => (rem, linesRev, lastHi, lastEol)
                        | nx :: rem2 =>
                            let val linesRev1 = #text nx :: linesRev
                            in
                              if not (IniLexer.closesQuotedLine (qChar, hasEsc, #text nx)) then
                                gatherQ (rem2, linesRev1, #hi nx, #eol nx)
                              else
                                let
                                  val combined = String.concatWith "\n" (List.rev linesRev1)
                                  val (_, _, stillOpen) =
                                    IniLexer.decodeValue (cfg, srcName, #lo pl, #lineNo pl, Option.getOpt (#valStart e, 0) + 1, combined)
                                in
                                  if stillOpen then gatherQ (rem2, linesRev1, #hi nx, #eol nx)
                                  else (rem2, linesRev1, #hi nx, #eol nx)
                                end
                            end
                      val (remAfter, linesRev, endHi, endEol) = gatherQ (rest, [raw0], #hi pl, #eol pl)
                      val fullRaw = String.concatWith "\n" (List.rev linesRev)
                      val (decVal, icOpt, _) =
                        IniLexer.decodeValue (cfg, srcName, #lo pl, #lineNo pl, Option.getOpt (#valStart e, 0) + 1, fullRaw)
                      val vStart = Option.getOpt (#valStart e, 0)
                      val (rawMulti, bcMulti) = extractMultiRaw (pl, vStart, endHi, endEol, icOpt, true)
                      val en = makeEntryNode (pl, e, endHi, endEol, SOME decVal, SOME rawMulti, icOpt, SOME bcMulti)
                    in
                      consume (remAfter, pushItem (ItemEntry en), blocksRev)
                    end
                  else
                    case mlMode of
                      IniConfig.IndentContinuation {allowEmptyLines} =>
                        let
                          val keyIndent = #keyStart e
                          fun gatherInd (rem, contRev, pendBlanksRev, lastHi, lastEol) =
                            case rem of
                              [] => (List.revAppend (pendBlanksRev, rem), contRev, lastHi, lastEol)
                            | nx :: rem2 =>
                                let
                                  val txt = #text nx
                                  val len = String.size txt
                                  val f = IniLexer.skipHspace (txt, 0)
                                in
                                  if f >= len then
                                    if allowEmptyLines then
                                      gatherInd (rem2, contRev, nx :: pendBlanksRev, lastHi, lastEol)
                                    else
                                      (rem, contRev, lastHi, lastEol)
                                  else
                                    let val c0 = String.sub (txt, f)
                                    in
                                      if IniLexer.charIn (c0, IniConfig.commentPrefixesOf cfg) then
                                        (* Keep comments inside indented continuation span only if followed by another indented line *)
                                        gatherInd (rem2, contRev, nx :: pendBlanksRev, lastHi, lastEol)
                                      else if f > keyIndent andalso #value e <> NONE then
                                        let
                                          val (vPartFull, _) = IniLexer.splitInlineComment (cfg, txt, 1)
                                          val trimmed = IniLexer.trimHspace (String.substring (vPartFull, f, String.size vPartFull - f))
                                          val blankStrs =
                                            List.mapPartial (fn bpl =>
                                              let val bf = IniLexer.skipHspace (#text bpl, 0)
                                              in if bf >= String.size (#text bpl) then SOME "" else NONE end) (List.rev pendBlanksRev)
                                        in
                                          gatherInd (rem2, trimmed :: List.revAppend (blankStrs, contRev), [], #hi nx, #eol nx)
                                        end
                                      else
                                        (List.revAppend (pendBlanksRev, rem), contRev, lastHi, lastEol)
                                    end
                                end
                          val (remAfter, contRev, endHi, endEol) = gatherInd (rest, [], [], #hi pl, #eol pl)
                          val fullVal =
                            case (#value e, List.rev contRev) of
                              (NONE, []) => NONE
                            | (NONE, xs) => SOME (String.concatWith "\n" xs)
                            | (SOME v, []) => SOME v
                            | (SOME v, xs) => SOME (String.concatWith "\n" (v :: xs))
                          val (rawValFinal, icFinal, bcOv) =
                            if endHi > #hi pl then
                              let
                                val vStart = Option.getOpt (#valStart e, 0)
                                val (rawMulti, _) = extractMultiRaw (pl, vStart, endHi, endEol, NONE, false)
                              in
                                (SOME rawMulti, NONE, SOME "")
                              end
                            else (#rawValue e, #inlineComment e, NONE)
                          val en = makeEntryNode (pl, e, endHi, endEol, fullVal, rawValFinal, icFinal, bcOv)
                        in
                          consume (remAfter, pushItem (ItemEntry en), blocksRev)
                        end
                    | _ =>
                        let val en = makeEntryNode (pl, e, #hi pl, #eol pl, #value e, #rawValue e, #inlineComment e, NONE)
                        in consume (rest, pushItem (ItemEntry en), blocksRev) end
            end

      val rootInit : block = {header = Ini.Root, headerNode = NONE, items = []}
      val blocks = consume (physLines, rootInit, [])
    in
      {
        source = source,
        cfg = cfg,
        encoding = encoding,
        hasBom = hasBom,
        lineEnding = domEol,
        blocks = blocks,
        rewrittenNodes = 0,
        insertedNodes = 0,
        deletedNodes = 0
      }
    end

  fun renderDoc (d : doc) : string =
    let
      val src = #source d
      val buf = CharBuf.new 64
      fun emitBlock (b : block) =
        let
          val () =
            case #headerNode b of
              NONE => ()
            | SOME hn => CharBuf.pushString (buf, renderSpan (src, #raw hn))
          fun emitItem it =
            case it of
              ItemEntry en => CharBuf.pushString (buf, renderSpan (src, #raw en))
            | ItemComment cn => CharBuf.pushString (buf, renderSpan (src, #raw cn))
            | ItemBlank {raw} => CharBuf.pushString (buf, renderSpan (src, raw))
        in
          List.app emitItem (#items b)
        end
      val () = List.app emitBlock (#blocks d)
    in
      CharBuf.toString buf
    end

  fun computeDiffStats (d : doc) =
    let
      val src = #source d
      val total = ref 0
      val preserved = ref 0
      fun addSt st =
        (total := !total + spanLen (src, st);
         preserved := !preserved + preservedOfSpan st)
      fun scanBlock (b : block) =
        let
          val () = case #headerNode b of NONE => () | SOME hn => addSt (#raw hn)
          fun scanItem it =
            case it of
              ItemEntry en => addSt (#raw en)
            | ItemComment cn => addSt (#raw cn)
            | ItemBlank {raw} => addSt raw
        in
          List.app scanItem (#items b)
        end
      val () = List.app scanBlock (#blocks d)
    in
      {
        totalBytes = !total,
        preservedBytes = !preserved,
        rewrittenNodes = #rewrittenNodes d,
        insertedNodes = #insertedNodes d,
        deletedNodes = #deletedNodes d
      }
    end

  (* Format an entry_node back into Dirty text preserving indent, key, alignment,
     delimiter, quote style, inline comment, and eol. *)
  fun formatEntryValue (cfg : IniConfig.config, entryIndent : string, quoteChar : char option, eol : string, v : string) : string =
    let
      val opts = IniConfig.emitFor (IniConfig.dialectOf cfg)
      val effEol = if String.size eol > 0 then eol else #lineEnding opts
      val qm = IniConfig.quoteModeOf cfg
      val preserveQuote =
        Option.isSome quoteChar
        andalso qm <> IniConfig.RawValue
        andalso qm <> IniConfig.FreedesktopEscape
      val opts1 = {
        dialect = #dialect opts, delimiter = #delimiter opts,
        spaceAroundDelimiter = #spaceAroundDelimiter opts, indent = entryIndent,
        commentPrefix = #commentPrefix opts, blankLineBetweenSections = #blankLineBetweenSections opts,
        sortSections = false, sortKeys = false, quoteValues = preserveQuote,
        lineEnding = effEol, encoding = #encoding opts, emitBom = false
      }
    in
      case quoteChar of
        SOME #"'" =>
          if qm = IniConfig.StripOuterQuotes orelse qm = IniConfig.StandardQuoted then
            if CharVector.exists (fn c => c = #"'" orelse c = #"\n" orelse c = #"\r" orelse c = #"\000") v then
              IniEmitter.formatValue (opts1, v)
            else "'" ^ v ^ "'"
          else IniEmitter.formatValue (opts1, v)
      | _ =>
          if #dialect opts = IniConfig.Standard andalso qm = IniConfig.StandardQuoted then
            if preserveQuote orelse IniEmitter.needsStandardQuote v then
              (IniInput.validateUtf8 (NONE, v); IniEmitter.escapeDoubleQuoted (v, false))
            else IniEmitter.formatValue (opts1, v)
          else IniEmitter.formatValue (opts1, v)
    end

  fun validateInlineCommentText (txt : string) : unit =
    (IniInput.validateUtf8 (NONE, txt);
     if IniEmitter.hasControlBreak txt then
       IniEmitter.serErr ("SE12", "inline comment cannot contain newline or NUL")
     else ())

  fun renderEntryDirty (cfg : IniConfig.config, en : entry_node, rawOverride : string option) : string =
    let
      val () = IniEmitter.validateKeyForConfig (cfg, #key en, toLexArrayKey (#arrayKey en))
      val emit = IniConfig.emitFor (IniConfig.dialectOf cfg)
      val defDelim = case IniConfig.delimitersOf cfg of d :: _ => d | [] => #delimiter emit
      val defSep = if #spaceAroundDelimiter emit then " " ^ String.str defDelim ^ " " else String.str defDelim
      val kStr = IniEmitter.formatKeyWithArray (#key en, toLexArrayKey (#arrayKey en))
      val valPart =
        case (#delimiter en, rawOverride, #value en) of
          (NONE, NONE, NONE) => ""
        | (NONE, SOME rv, _) => defSep ^ rv
        | (NONE, NONE, SOME v) =>
            if IniConfig.valuelessPolicyOf cfg = IniConfig.ValuelessAsTrue andalso v = "true" andalso #rawValue en = NONE then ""
            else defSep ^ formatEntryValue (cfg, #indent en, #quoteChar en, #eol en, v)
        | (SOME dCh, SOME rv, _) =>
            #afterKeyWs en ^ String.str dCh ^ #afterDelimWs en ^ rv
        | (SOME dCh, NONE, SOME v) =>
            let
              val fv = formatEntryValue (cfg, #indent en, #quoteChar en, #eol en, v)
              val ad = if String.size fv = 0 andalso #afterDelimWs en = " " then "" else #afterDelimWs en
            in
              #afterKeyWs en ^ String.str dCh ^ ad ^ fv
            end
        | (SOME dCh, NONE, NONE) =>
            #afterKeyWs en ^ String.str dCh
      val icPart =
        case #inlineComment en of
          NONE => ""
        | SOME (p, txt) =>
            let
              val () = validateInlineCommentText txt
              val ws = if String.size (#beforeCommentWs en) > 0 then #beforeCommentWs en else " "
            in ws ^ String.str p ^ txt end
    in
      #indent en ^ kStr ^ valPart ^ icPart ^ #eol en
    end

  fun renderHeaderDirty (cfg : IniConfig.config, hn : header_node) : string =
    let
      val opts = IniConfig.emitFor (IniConfig.dialectOf cfg)
      val hdrStr =
        case #header hn of
          Ini.Root => ""
        | Ini.Section {name, subsection} => IniEmitter.formatSectionHeader (opts, name, subsection)
      val icPart =
        case #inlineComment hn of
          NONE => ""
        | SOME (p, txt) =>
            let
              val () = validateInlineCommentText txt
              val ws = if String.size (#beforeCommentWs hn) > 0 then #beforeCommentWs hn else " "
            in ws ^ String.str p ^ txt end
    in
      #indent hn ^ hdrStr ^ icPart ^ #eol hn
    end

  fun makeFreshEntry (cfg : IniConfig.config, style : {indent : string, afterKeyWs : string, delimiter : char, afterDelimWs : string},
                      eol : string, k : string, v : string, rawOv : string option) : entry_node =
    let
      val en0 : entry_node = {
        raw = Dirty "",
        indent = #indent style,
        key = k,
        arrayKey = NONE,
        afterKeyWs = #afterKeyWs style,
        delimiter = SOME (#delimiter style),
        afterDelimWs = #afterDelimWs style,
        value = SOME v,
        rawValue = SOME (Option.getOpt (rawOv, v)),
        quoteChar = NONE,
        beforeCommentWs = "",
        inlineComment = NONE,
        eol = eol
      }
      val txt = renderEntryDirty (cfg, en0, rawOv)
    in
      {
        raw = Dirty txt,
        indent = #indent en0, key = #key en0, arrayKey = #arrayKey en0,
        afterKeyWs = #afterKeyWs en0, delimiter = #delimiter en0, afterDelimWs = #afterDelimWs en0,
        value = #value en0, rawValue = #rawValue en0, quoteChar = #quoteChar en0,
        beforeCommentWs = "", inlineComment = NONE, eol = eol
      }
    end

  fun ensureTrailingEolOnItem (src : string, eol : string, it : item) : item =
    let
      fun addEolIfMissing st =
        let val s = renderSpan (src, st)
        in
          if String.size s = 0 orelse String.isSuffix "\n" s orelse String.isSuffix "\r" s then st
          else Dirty (s ^ eol)
        end
    in
      case it of
        ItemEntry en =>
          if #eol en <> "" then it
          else
            ItemEntry {
              raw = addEolIfMissing (#raw en),
              indent = #indent en, key = #key en, arrayKey = #arrayKey en,
              afterKeyWs = #afterKeyWs en, delimiter = #delimiter en, afterDelimWs = #afterDelimWs en,
              value = #value en, rawValue = #rawValue en, quoteChar = #quoteChar en,
              beforeCommentWs = #beforeCommentWs en, inlineComment = #inlineComment en, eol = eol
            }
      | ItemComment cn =>
          if #eol cn <> "" then it
          else
            ItemComment {
              raw = addEolIfMissing (#raw cn),
              indent = #indent cn, prefix = #prefix cn, text = #text cn,
              disabledEntry = #disabledEntry cn, eol = eol
            }
      | ItemBlank {raw} =>
          ItemBlank {raw = addEolIfMissing raw}
    end

  fun dropTrailingComments (itemsRev : item list) : item list * int =
    let
      fun loop (ItemComment _ :: rest, n) = loop (rest, n + 1)
        | loop (rem, n) = (rem, n)
    in
      loop (itemsRev, 0)
    end

  fun makeCommentItems (cfg : IniConfig.config, indent : string, eol : string, text : string) : item list =
    let
      val () = IniInput.validateUtf8 (NONE, text)
      val () =
        if CharVector.exists (fn c => c = #"\000") text then
          IniEmitter.serErr ("SE12", "comment cannot contain NUL")
        else ()
      val emit = IniConfig.emitFor (IniConfig.dialectOf cfg)
      val pfx =
        case IniConfig.commentPrefixesOf cfg of
          p :: _ => p
        | [] => #commentPrefix emit
      val ls = IniEmitter.splitLines text
    in
      List.map (fn ln =>
        let
          val body = if String.size ln = 0 then "" else " " ^ ln
          val full = indent ^ String.str pfx ^ body ^ eol
          val cn : comment_node = {
            raw = Dirty full,
            indent = indent,
            prefix = pfx,
            text = body,
            disabledEntry = detectDisabledEntry (cfg, body),
            eol = eol
          }
        in
          ItemComment cn
        end) ls
    end

  fun commentOutEntry (cfg : IniConfig.config, src : string, en : entry_node) : comment_node =
    let
      val emit = IniConfig.emitFor (IniConfig.dialectOf cfg)
      val pfx =
        case IniConfig.commentPrefixesOf cfg of
          p :: _ => p
        | [] => #commentPrefix emit
      val pfxStr = String.str pfx
      val curStr = renderSpan (src, #raw en)
      val indLen = String.size (#indent en)
      val eolLen = String.size (#eol en)
      val body = String.substring (curStr, indLen, Int.max (0, String.size curStr - indLen - eolLen))
      val isMulti = CharVector.exists (fn c => c = #"\n" orelse c = #"\r") body
      val (commented, textBody, disOpt) =
        if not isMulti then
          (#indent en ^ pfxStr ^ " " ^ body ^ #eol en,
           " " ^ body,
           detectDisabledEntry (cfg, " " ^ body))
        else
          let
            (* Comment out every physical line of a multi-line entry so no dangling
               continuation lines remain active. *)
            val (pls, _) = splitPhysLines curStr
            val buf = CharBuf.new (String.size curStr + 16)
            fun emitPhys (idx, pl : phys_line) =
              if idx = 0 then
                let
                  val t = #text pl
                  val rest = if String.size t >= indLen then String.substring (t, indLen, String.size t - indLen) else t
                in
                  CharBuf.pushString (buf, #indent en ^ pfxStr ^ " " ^ rest ^ #eol pl)
                end
              else
                let
                  val t = #text pl
                  val f = IniLexer.skipHspace (t, 0)
                  val lnInd = String.substring (t, 0, f)
                  val rest = String.substring (t, f, String.size t - f)
                in
                  if String.size rest = 0 then
                    CharBuf.pushString (buf, lnInd ^ pfxStr ^ #eol pl)
                  else
                    CharBuf.pushString (buf, lnInd ^ pfxStr ^ " " ^ rest ^ #eol pl)
                end
            fun appi (_, []) = ()
              | appi (i, x :: xs) = (emitPhys (i, x); appi (i + 1, xs))
            val () = appi (0, pls)
            val fullText = CharBuf.toString buf
            val firstLine = case pls of p0 :: _ => #text p0 | [] => ""
            val firstRest = if String.size firstLine >= indLen then String.substring (firstLine, indLen, String.size firstLine - indLen) else firstLine
          in
            (fullText, " " ^ firstRest, NONE)
          end
    in
      {
        raw = Dirty commented,
        indent = #indent en,
        prefix = pfx,
        text = textBody,
        disabledEntry = disOpt,
        eol = #eol en
      }
    end
end
