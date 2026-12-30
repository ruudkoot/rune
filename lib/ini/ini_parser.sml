(* Streaming 1-byte-chunk-invariant INI line framer and dialect-aware event
   parser backing IniStream (docs/plans/lib/ini.md, M3). *)
structure IniParser =
struct
  datatype event =
      StartDocument of {encoding : Encoding.scheme, hasBom : bool}
    | SectionHeader of {
        name : string,
        subsection : string option,
        rawHeader : string
      }
    | Entry of {
        key : string,
        arrayKey : IniLexer.array_key option,
        delimiter : char option,
        value : string option,
        rawValue : string option
      }
    | Comment of {prefix : char, text : string, inline : bool}
    | BlankLine
    | EndDocument

  type pending_indent = {
    key : string,
    keyIndent : int,
    arrayKey : IniLexer.array_key option,
    delimiter : char option,
    firstVal : string option,
    contLinesRev : string list,
    pendingBlanksCount : int,
    pendingBlanksRev : IniPos.span list,
    inlineComment : (IniLexer.inline_comment * IniPos.span) option,
    contCommentsRev : (IniLexer.inline_comment * IniPos.span) list,
    contCount : int,
    valBytes : int,
    startPos : IniPos.pos,
    endPos : IniPos.pos
  }

  type pending_bs = {
    key : string,
    arrayKey : IniLexer.array_key option,
    delimiter : char option,
    partsRev : string list,
    joinWith : string,
    skipComments : bool,
    inQuote : bool,
    contCount : int,
    valBytes : int,
    startPos : IniPos.pos,
    endPos : IniPos.pos,
    firstLine : int,
    firstByteBase : int,
    firstValCol : int
  }

  type pending_quoted = {
    key : string,
    arrayKey : IniLexer.array_key option,
    delimiter : char option,
    linesRev : string list,
    rawLen : int,
    quoteChar : char,
    hasEscapes : bool,
    contCount : int,
    startPos : IniPos.pos,
    endPos : IniPos.pos,
    firstLine : int,
    firstByteBase : int,
    firstValCol : int
  }

  datatype pending =
      NoPending
    | PendingIndent of pending_indent
    | PendingBackslash of pending_bs
    | PendingQuoted of pending_quoted

  type state = {
    cfg : IniConfig.config,
    byteDec : IniInput.byte_decoder,
    started : bool,
    finished : bool,
    inSection : bool,
    sectionCount : int,
    entryCount : int,
    (* Current physical line buffer (O(L) chunk accumulator) *)
    lineChunksRev : string list,
    lineBufLen : int,
    lineStartByte : int,
    curByte : int,
    curLine : int,
    pendingCr : bool,
    pending : pending
  }

  fun init (cfg : IniConfig.config) : state = {
    cfg = cfg,
    byteDec = IniInput.newByteDecoder cfg,
    started = false,
    finished = false,
    inSection = false,
    sectionCount = 0,
    entryCount = 0,
    lineChunksRev = [],
    lineBufLen = 0,
    lineStartByte = 0,
    curByte = 0,
    curLine = 1,
    pendingCr = false,
    pending = NoPending
  }

  fun mkSpan (cfg, startPos, endPos) : IniPos.span = {
    source = IniConfig.sourceNameOf cfg,
    startPos = startPos,
    endPos = endPos
  }

  fun failSpan (cfg, sp, cat, code, msg) =
    raise IniPos.IniError {
      category = cat,
      code = code,
      message = msg,
      span = sp,
      context = NONE
    }

  fun checkLineLimit (cfg, byteOff, line, len) =
    case #maxLineBytes (IniConfig.limitsOf cfg) of
      SOME lim =>
        if len > lim then
          let val p : IniPos.pos = {byteOffset = IntInf.fromInt byteOff, bitOffset = 0, line = line, column = 1}
          in failSpan (cfg, mkSpan (cfg, p, p), IniPos.Limit, "L002",
                       "line length exceeds maxLineBytes (" ^ Int.toString lim ^ ")")
          end
        else ()
    | NONE => ()

  fun checkValueLimit (cfg, sp, len) =
    case #maxValueBytes (IniConfig.limitsOf cfg) of
      SOME lim =>
        if len > lim then
          failSpan (cfg, sp, IniPos.Limit, "L003",
                    "value length exceeds maxValueBytes (" ^ Int.toString lim ^ ")")
        else ()
    | NONE => ()

  fun checkContLimit (cfg, sp, count) =
    case #maxContinuationLines (IniConfig.limitsOf cfg) of
      SOME lim =>
        if count > lim then
          failSpan (cfg, sp, IniPos.Limit, "L004",
                    "continuation line count exceeds maxContinuationLines (" ^ Int.toString lim ^ ")")
        else ()
    | NONE => ()

  fun checkSectionLimit (cfg, sp, count) =
    case #maxSections (IniConfig.limitsOf cfg) of
      SOME lim =>
        if count > lim then
          failSpan (cfg, sp, IniPos.Limit, "L005",
                    "section count exceeds maxSections (" ^ Int.toString lim ^ ")")
        else ()
    | NONE => ()

  fun checkEntryLimit (cfg, sp, count) =
    case #maxEntries (IniConfig.limitsOf cfg) of
      SOME lim =>
        if count > lim then
          failSpan (cfg, sp, IniPos.Limit, "L006",
                    "entry count exceeds maxEntries (" ^ Int.toString lim ^ ")")
        else ()
    | NONE => ()

  fun flushPendingIndent (cfg, p : pending_indent, outRev : (event * IniPos.span) list)
      : (event * IniPos.span) list =
    let
      val sp = mkSpan (cfg, #startPos p, #endPos p)
      val valOpt =
        case (#firstVal p, List.rev (#contLinesRev p)) of
          (NONE, []) => NONE
        | (NONE, xs) => SOME (String.concatWith "\n" xs)
        | (SOME v, []) => SOME v
        | (SOME "", xs) => SOME (String.concatWith "\n" ("" :: xs))
        | (SOME v, xs) => SOME (String.concatWith "\n" (v :: xs))
      val () = case valOpt of SOME v => checkValueLimit (cfg, sp, String.size v) | NONE => ()
      val ev = Entry {
        key = #key p,
        arrayKey = #arrayKey p,
        delimiter = #delimiter p,
        value = valOpt,
        rawValue = valOpt
      }
      val out1 = (ev, sp) :: outRev
      val out2 =
        if IniConfig.reportCommentsOf cfg then
          let
            val o1 =
              case #inlineComment p of
                SOME (ic, icSp) => (Comment {prefix = #prefix ic, text = #text ic, inline = true}, icSp) :: out1
              | NONE => out1
          in
            List.foldl (fn ((ic, icSp), acc) =>
              (Comment {prefix = #prefix ic, text = #text ic, inline = true}, icSp) :: acc)
              o1 (List.rev (#contCommentsRev p))
          end
        else out1
      val out3 =
        if IniConfig.reportCommentsOf cfg then
          List.foldl (fn (bsp, acc) => (BlankLine, bsp) :: acc) out2 (List.rev (#pendingBlanksRev p))
        else out2
    in
      out3
    end

  fun flushPendingBackslash (cfg, p : pending_bs, outRev : (event * IniPos.span) list)
      : (event * IniPos.span) list =
    let
      val sp = mkSpan (cfg, #startPos p, #endPos p)
      val joined = String.concatWith (#joinWith p) (List.rev (#partsRev p))
      val () = checkValueLimit (cfg, sp, String.size joined)
      val (decoded, icOpt, unclosedQ) =
        IniLexer.decodeValue (cfg, IniConfig.sourceNameOf cfg, #firstByteBase p, #firstLine p, #firstValCol p, joined)
      val () =
        if unclosedQ then
          failSpan (cfg, sp, IniPos.Syntax, "Q001", "unterminated quoted string")
        else ()
      val ev = Entry {
        key = #key p,
        arrayKey = #arrayKey p,
        delimiter = #delimiter p,
        value = SOME decoded,
        rawValue = SOME (IniLexer.trimHspace joined)
      }
      val out1 = (ev, sp) :: outRev
      val out2 =
        if IniConfig.reportCommentsOf cfg then
          case icOpt of
            SOME ic => (Comment {prefix = #prefix ic, text = #text ic, inline = true}, sp) :: out1
          | NONE => out1
        else out1
    in
      out2
    end

  fun processNormalLine (cfg, inSec, secCnt, entCnt, lineText : string, lineStartByte : int, lineNo : int,
                         outRev : (event * IniPos.span) list)
      : bool * int * int * pending * (event * IniPos.span) list =
    let
      val len = String.size lineText
      val sPos : IniPos.pos = {byteOffset = IntInf.fromInt lineStartByte, bitOffset = 0, line = lineNo, column = 1}
      val ePos : IniPos.pos = {byteOffset = IntInf.fromInt (lineStartByte + len), bitOffset = 0, line = lineNo, column = len + 1}
      val sp = mkSpan (cfg, sPos, ePos)
      val lk = IniLexer.lexLine (cfg, IniConfig.sourceNameOf cfg, lineStartByte, lineNo, lineText)
    in
      case lk of
        IniLexer.LineBlank =>
          let val out1 = if IniConfig.reportCommentsOf cfg then (BlankLine, sp) :: outRev else outRev
          in (inSec, secCnt, entCnt, NoPending, out1) end
      | IniLexer.LineComment {prefix, text, ...} =>
          let
            val out1 =
              if IniConfig.reportCommentsOf cfg then
                (Comment {prefix = prefix, text = text, inline = false}, sp) :: outRev
              else outRev
          in
            (inSec, secCnt, entCnt, NoPending, out1)
          end
      | IniLexer.LineSection {name, subsection, rawHeader, inlineComment} =>
          let
            val secCnt1 = secCnt + 1
            val () = checkSectionLimit (cfg, sp, secCnt1)
            val out1 = (SectionHeader {name = name, subsection = subsection, rawHeader = rawHeader}, sp) :: outRev
            val out2 =
              if IniConfig.reportCommentsOf cfg then
                case inlineComment of
                  SOME ic => (Comment {prefix = #prefix ic, text = #text ic, inline = true}, sp) :: out1
                | NONE => out1
              else out1
          in
            (true, secCnt1, entCnt, NoPending, out2)
          end
      | IniLexer.LineEntry e =>
          let
            val () =
              if not inSec andalso not (IniConfig.allowRootKeysOf cfg) then
                failSpan (cfg, sp, IniPos.MissingSectionHeader, "S012",
                          "entry found before first section header")
              else ()
            val entCnt1 = entCnt + 1
            val () = checkEntryLimit (cfg, sp, entCnt1)
          in
            if #needsBackslashCont e then
              case IniConfig.multilineModeOf cfg of
                IniConfig.BackslashContinuation {joinWith, skipComments} =>
                  let
                    val rawAfter = Option.getOpt (#rawAfterDelim e, "")
                    val stripped = IniLexer.stripTrailingBackslash rawAfter
                    val part =
                      if skipComments then IniLexer.trimHspace stripped
                      else stripped
                    val pb : pending_bs = {
                      key = #key e,
                      arrayKey = #arrayKey e,
                      delimiter = #delimiter e,
                      partsRev = [part],
                      joinWith = joinWith,
                      skipComments = skipComments,
                      inQuote = #backslashContInQuote e,
                      contCount = 1,
                      valBytes = String.size part,
                      startPos = sPos,
                      endPos = ePos,
                      firstLine = lineNo,
                      firstByteBase = lineStartByte,
                      firstValCol = Option.getOpt (#valStart e, 0) + 1
                    }
                  in
                    (inSec, secCnt, entCnt1, PendingBackslash pb, outRev)
                  end
              | _ =>
                  failSpan (cfg, sp, IniPos.Syntax, "E006", "unexpected continuation state")
            else if #unclosedQuote e then
              case IniConfig.multilineModeOf cfg of
                IniConfig.QuotedMultiline =>
                  let
                    val rawAfter = Option.getOpt (#rawAfterDelim e, "")
                    val () = checkValueLimit (cfg, sp, String.size rawAfter)
                    val qChar = Option.getOpt (IniLexer.openingQuoteChar rawAfter, #"\"")
                    val hasEsc = (IniConfig.quoteModeOf cfg = IniConfig.StandardQuoted andalso qChar = #"\"")
                    val pq : pending_quoted = {
                      key = #key e,
                      arrayKey = #arrayKey e,
                      delimiter = #delimiter e,
                      linesRev = [rawAfter],
                      rawLen = String.size rawAfter,
                      quoteChar = qChar,
                      hasEscapes = hasEsc,
                      contCount = 0,
                      startPos = sPos,
                      endPos = ePos,
                      firstLine = lineNo,
                      firstByteBase = lineStartByte,
                      firstValCol = Option.getOpt (#valStart e, 0) + 1
                    }
                  in
                    (inSec, secCnt, entCnt1, PendingQuoted pq, outRev)
                  end
              | _ =>
                  failSpan (cfg, sp, IniPos.Syntax, "Q001", "unterminated quoted string")
            else
              case IniConfig.multilineModeOf cfg of
                IniConfig.IndentContinuation _ =>
                  let
                    val vLen = case #value e of SOME v => String.size v | NONE => 0
                    val () = checkValueLimit (cfg, sp, vLen)
                    val pi : pending_indent = {
                      key = #key e,
                      keyIndent = #keyStart e,
                      arrayKey = #arrayKey e,
                      delimiter = #delimiter e,
                      firstVal = #value e,
                      contLinesRev = [],
                      pendingBlanksCount = 0,
                      pendingBlanksRev = [],
                      inlineComment = Option.map (fn ic => (ic, sp)) (#inlineComment e),
                      contCommentsRev = [],
                      contCount = 0,
                      valBytes = vLen,
                      startPos = sPos,
                      endPos = ePos
                    }
                  in
                    (inSec, secCnt, entCnt1, PendingIndent pi, outRev)
                  end
              | _ =>
                  let
                    val () = case #value e of SOME v => checkValueLimit (cfg, sp, String.size v) | NONE => ()
                    val ev = Entry {
                      key = #key e,
                      arrayKey = #arrayKey e,
                      delimiter = #delimiter e,
                      value = #value e,
                      rawValue = #rawValue e
                    }
                    val out1 = (ev, sp) :: outRev
                    val out2 =
                      if IniConfig.reportCommentsOf cfg then
                        case #inlineComment e of
                          SOME ic => (Comment {prefix = #prefix ic, text = #text ic, inline = true}, sp) :: out1
                        | NONE => out1
                      else out1
                  in
                    (inSec, secCnt, entCnt1, NoPending, out2)
                  end
          end
    end

  fun processLine (st : state, lineText : string, lineStartByte : int, lineNo : int,
                   outRev : (event * IniPos.span) list)
      : bool * int * int * pending * (event * IniPos.span) list =
    let
      val cfg = #cfg st
      val len = String.size lineText
      val sPos : IniPos.pos = {byteOffset = IntInf.fromInt lineStartByte, bitOffset = 0, line = lineNo, column = 1}
      val ePos : IniPos.pos = {byteOffset = IntInf.fromInt (lineStartByte + len), bitOffset = 0, line = lineNo, column = len + 1}
      val sp = mkSpan (cfg, sPos, ePos)
    in
      case #pending st of
        NoPending =>
          processNormalLine (cfg, #inSection st, #sectionCount st, #entryCount st,
                             lineText, lineStartByte, lineNo, outRev)
      | PendingIndent pi =>
          let
            val allowEmpty =
              case IniConfig.multilineModeOf cfg of
                IniConfig.IndentContinuation {allowEmptyLines} => allowEmptyLines
              | _ => false
            val first = IniLexer.skipHspace (lineText, 0)
          in
            if first >= len then
              if allowEmpty then
                let
                  val blanksRev1 =
                    if IniConfig.reportCommentsOf cfg then sp :: #pendingBlanksRev pi
                    else #pendingBlanksRev pi
                  val pi1 : pending_indent = {
                    key = #key pi, keyIndent = #keyIndent pi,
                    arrayKey = #arrayKey pi, delimiter = #delimiter pi,
                    firstVal = #firstVal pi, contLinesRev = #contLinesRev pi,
                    pendingBlanksCount = #pendingBlanksCount pi + 1,
                    pendingBlanksRev = blanksRev1,
                    inlineComment = #inlineComment pi,
                    contCommentsRev = #contCommentsRev pi,
                    contCount = #contCount pi, valBytes = #valBytes pi,
                    startPos = #startPos pi, endPos = #endPos pi
                  }
                in
                  (#inSection st, #sectionCount st, #entryCount st, PendingIndent pi1, outRev)
                end
              else
                let
                  val out1 = flushPendingIndent (cfg, pi, outRev)
                  val out2 = if IniConfig.reportCommentsOf cfg then (BlankLine, sp) :: out1 else out1
                in
                  (#inSection st, #sectionCount st, #entryCount st, NoPending, out2)
                end
            else
              let
                val c0 = String.sub (lineText, first)
              in
                if IniLexer.charIn (c0, IniConfig.commentPrefixesOf cfg) then
                  (* Comment line (even indented in Python) is skipped without terminating entry *)
                  let
                    val out1 =
                      if IniConfig.reportCommentsOf cfg then
                        (Comment {prefix = c0, text = String.substring (lineText, first + 1, len - first - 1), inline = false}, sp) :: outRev
                      else outRev
                  in
                    (#inSection st, #sectionCount st, #entryCount st, PendingIndent pi, out1)
                  end
                else if first > #keyIndent pi andalso #firstVal pi <> NONE then
                  (* Strictly more indented continuation line (matches CPython configparser) *)
                  let
                    val (vPartFull, icOpt) = IniLexer.splitInlineComment (cfg, lineText, 1)
                    val trimmed = IniLexer.trimHspace (String.substring (vPartFull, first, String.size vPartFull - first))
                    val nBlanks = #pendingBlanksCount pi
                    val nextCont = #contCount pi + nBlanks + 1
                    val nextBytes = #valBytes pi + nBlanks + 1 + String.size trimmed
                    val () = checkContLimit (cfg, sp, nextCont)
                    val () = checkValueLimit (cfg, sp, nextBytes)
                    fun prependBlanks (0, acc) = acc
                      | prependBlanks (k, acc) = prependBlanks (k - 1, "" :: acc)
                    val contLinesRev1 = trimmed :: prependBlanks (nBlanks, #contLinesRev pi)
                    val contComments1 =
                      case icOpt of
                        SOME ic =>
                          if IniConfig.reportCommentsOf cfg then (ic, sp) :: #contCommentsRev pi
                          else #contCommentsRev pi
                      | NONE => #contCommentsRev pi
                    val pi1 : pending_indent = {
                      key = #key pi, keyIndent = #keyIndent pi,
                      arrayKey = #arrayKey pi, delimiter = #delimiter pi,
                      firstVal = #firstVal pi, contLinesRev = contLinesRev1,
                      pendingBlanksCount = 0,
                      pendingBlanksRev = [],
                      inlineComment = #inlineComment pi,
                      contCommentsRev = contComments1,
                      contCount = nextCont, valBytes = nextBytes,
                      startPos = #startPos pi, endPos = ePos
                    }
                  in
                    (#inSection st, #sectionCount st, #entryCount st, PendingIndent pi1, outRev)
                  end
                else
                  let
                    val out1 = flushPendingIndent (cfg, pi, outRev)
                  in
                    processNormalLine (cfg, #inSection st, #sectionCount st, #entryCount st,
                                       lineText, lineStartByte, lineNo, out1)
                  end
              end
          end
      | PendingBackslash pb =>
          let
            val first = IniLexer.skipHspace (lineText, 0)
            val isComment =
              #skipComments pb andalso first < len
              andalso IniLexer.charIn (String.sub (lineText, first), IniConfig.commentPrefixesOf cfg)
          in
            if isComment then
              let
                val c0 = String.sub (lineText, first)
                val out1 =
                  if IniConfig.reportCommentsOf cfg then
                    (Comment {prefix = c0, text = String.substring (lineText, first + 1, len - first - 1), inline = false}, sp) :: outRev
                  else outRev
              in
                (#inSection st, #sectionCount st, #entryCount st, PendingBackslash pb, out1)
              end
            else
              let
                val (cont, nextInQ) = IniLexer.scanBackslashCont (cfg, lineText, #inQuote pb)
                val rawPart = if cont then IniLexer.stripTrailingBackslash lineText else lineText
                val part = if #skipComments pb then IniLexer.trimHspace rawPart else rawPart
                val nextCont = #contCount pb + 1
                val nextBytes = #valBytes pb + String.size (#joinWith pb) + String.size part
                val () = checkContLimit (cfg, sp, nextCont)
                val () = checkValueLimit (cfg, sp, nextBytes)
                val pb1 : pending_bs = {
                  key = #key pb, arrayKey = #arrayKey pb, delimiter = #delimiter pb,
                  partsRev = part :: #partsRev pb,
                  joinWith = #joinWith pb, skipComments = #skipComments pb,
                  inQuote = nextInQ,
                  contCount = nextCont, valBytes = nextBytes,
                  startPos = #startPos pb, endPos = ePos,
                  firstLine = #firstLine pb, firstByteBase = #firstByteBase pb,
                  firstValCol = #firstValCol pb
                }
              in
                if cont then
                  (#inSection st, #sectionCount st, #entryCount st, PendingBackslash pb1, outRev)
                else
                  let val out1 = flushPendingBackslash (cfg, pb1, outRev)
                  in (#inSection st, #sectionCount st, #entryCount st, NoPending, out1) end
              end
          end
      | PendingQuoted pq =>
          let
            val nextCont = #contCount pq + 1
            val nextLen = #rawLen pq + 1 + len
            val () = checkContLimit (cfg, sp, nextCont)
            val () = checkValueLimit (cfg, sp, nextLen)
            val linesRev1 = lineText :: #linesRev pq
            fun stayOpen () =
              let
                val pq1 : pending_quoted = {
                  key = #key pq, arrayKey = #arrayKey pq, delimiter = #delimiter pq,
                  linesRev = linesRev1, rawLen = nextLen,
                  quoteChar = #quoteChar pq, hasEscapes = #hasEscapes pq,
                  contCount = nextCont,
                  startPos = #startPos pq, endPos = ePos,
                  firstLine = #firstLine pq, firstByteBase = #firstByteBase pq,
                  firstValCol = #firstValCol pq
                }
              in
                (#inSection st, #sectionCount st, #entryCount st, PendingQuoted pq1, outRev)
              end
          in
            if not (IniLexer.closesQuotedLine (#quoteChar pq, #hasEscapes pq, lineText)) then
              stayOpen ()
            else
              let
                val combined = String.concatWith "\n" (List.rev linesRev1)
                val (decoded, icOpt, unclosedQ) =
                  IniLexer.decodeValue (cfg, IniConfig.sourceNameOf cfg, #firstByteBase pq, #firstLine pq, #firstValCol pq, combined)
              in
                if unclosedQ then stayOpen ()
                else
                  let
                    val fullSp = mkSpan (cfg, #startPos pq, ePos)
                    val ev = Entry {
                      key = #key pq, arrayKey = #arrayKey pq, delimiter = #delimiter pq,
                      value = SOME decoded, rawValue = SOME (IniLexer.trimHspace combined)
                    }
                    val out1 = (ev, fullSp) :: outRev
                    val out2 =
                      if IniConfig.reportCommentsOf cfg then
                        case icOpt of
                          SOME ic => (Comment {prefix = #prefix ic, text = #text ic, inline = true}, fullSp) :: out1
                        | NONE => out1
                      else out1
                  in
                    (#inSection st, #sectionCount st, #entryCount st, NoPending, out2)
                  end
              end
          end
    end

  (* Feed decoded UTF-8 text chunk into physical line framer. *)
  fun feedText (st0 : state, text : string, outRev0 : (event * IniPos.span) list)
      : (event * IniPos.span) list * state =
    let
      val n = String.size text
      val cfg = #cfg st0
      fun loop (i, st : state, segStart : int, outRev : (event * IniPos.span) list) =
        if i >= n then
          let
            val tailLen = n - segStart
            val (nextChunks, nextBufLen) =
              if tailLen = 0 then (#lineChunksRev st, #lineBufLen st)
              else
                let val tail = String.substring (text, segStart, tailLen)
                in (tail :: #lineChunksRev st, #lineBufLen st + tailLen) end
            val () = checkLineLimit (cfg, #curByte st, #curLine st, nextBufLen)
            val st1 : state = {
              cfg = cfg, byteDec = #byteDec st, started = #started st, finished = #finished st,
              inSection = #inSection st, sectionCount = #sectionCount st, entryCount = #entryCount st,
              lineChunksRev = nextChunks, lineBufLen = nextBufLen, lineStartByte = #lineStartByte st,
              curByte = #curByte st + tailLen, curLine = #curLine st,
              pendingCr = #pendingCr st, pending = #pending st
            }
          in
            (outRev, st1)
          end
        else
          let
            val c = String.sub (text, i)
          in
            if #pendingCr st then
              if c = #"\n" then
                (* Completed CRLF *)
                let
                  val st1 : state = {
                    cfg = cfg, byteDec = #byteDec st, started = #started st, finished = #finished st,
                    inSection = #inSection st, sectionCount = #sectionCount st, entryCount = #entryCount st,
                    lineChunksRev = [], lineBufLen = 0, lineStartByte = #curByte st + 1,
                    curByte = #curByte st + 1, curLine = #curLine st,
                    pendingCr = false, pending = #pending st
                  }
                in
                  loop (i + 1, st1, i + 1, outRev)
                end
              else
                (* Bare CR ended previous line already; now process c at i *)
                let
                  val st1 : state = {
                    cfg = cfg, byteDec = #byteDec st, started = #started st, finished = #finished st,
                    inSection = #inSection st, sectionCount = #sectionCount st, entryCount = #entryCount st,
                    lineChunksRev = [], lineBufLen = 0, lineStartByte = #curByte st,
                    curByte = #curByte st, curLine = #curLine st,
                    pendingCr = false, pending = #pending st
                  }
                in
                  loop (i, st1, i, outRev)
                end
            else if c = #"\n" orelse c = #"\r" then
              let
                val piece = if i > segStart then String.substring (text, segStart, i - segStart) else ""
                val fullLine =
                  if #lineBufLen st = 0 then piece
                  else if String.size piece = 0 then String.concat (List.rev (#lineChunksRev st))
                  else String.concat (List.rev (piece :: #lineChunksRev st))
                val () = checkLineLimit (cfg, #lineStartByte st, #curLine st, String.size fullLine)
                val (inSec1, secCnt1, entCnt1, pend1, out1) =
                  processLine (st, fullLine, #lineStartByte st, #curLine st, outRev)
                val nextByte = #curByte st + (i - segStart) + 1
                val st1 : state = {
                  cfg = cfg, byteDec = #byteDec st, started = #started st, finished = #finished st,
                  inSection = inSec1, sectionCount = secCnt1, entryCount = entCnt1,
                  lineChunksRev = [], lineBufLen = 0, lineStartByte = nextByte,
                  curByte = nextByte, curLine = #curLine st + 1,
                  pendingCr = (c = #"\r"), pending = pend1
                }
              in
                loop (i + 1, st1, i + 1, out1)
              end
            else
              let
                val curLen = #lineBufLen st + (i - segStart + 1)
                val () = checkLineLimit (cfg, #lineStartByte st, #curLine st, curLen)
              in
                loop (i + 1, st, segStart, outRev)
              end
          end
    in
      loop (0, st0, 0, outRev0)
    end

  fun feed (st0 : state, slice : Word8VectorSlice.slice) : (event * IniPos.span) list * state =
    if #finished st0 then ([], st0)
    else
      let
        val (text, startedOpt, dec1) = IniInput.feedBytes (#byteDec st0, slice)
        val cfg = #cfg st0
        val (started1, outRev0) =
          case (startedOpt, #started st0) of
            (SOME info, false) =>
              let val sp0 = mkSpan (cfg, IniPos.start, IniPos.start)
              in (true, [(StartDocument info, sp0)]) end
          | _ => (#started st0, [])
        val st1 : state = {
          cfg = cfg, byteDec = dec1, started = started1, finished = false,
          inSection = #inSection st0, sectionCount = #sectionCount st0, entryCount = #entryCount st0,
          lineChunksRev = #lineChunksRev st0, lineBufLen = #lineBufLen st0, lineStartByte = #lineStartByte st0,
          curByte = #curByte st0, curLine = #curLine st0,
          pendingCr = #pendingCr st0, pending = #pending st0
        }
        val (outRev1, st2) = feedText (st1, text, outRev0)
      in
        (List.rev outRev1, st2)
      end

  fun finish (st0 : state) : (event * IniPos.span) list =
    if #finished st0 then []
    else
      let
        val cfg = #cfg st0
        val (tailText, startedOpt) = IniInput.finishBytes (#byteDec st0)
        val (started1, outRev0) =
          case (startedOpt, #started st0) of
            (SOME info, false) =>
              let val sp0 = mkSpan (cfg, IniPos.start, IniPos.start)
              in (true, [(StartDocument info, sp0)]) end
          | (NONE, false) =>
              let val sp0 = mkSpan (cfg, IniPos.start, IniPos.start)
              in (true, [(StartDocument {encoding = Encoding.Utf8, hasBom = false}, sp0)]) end
          | _ => (#started st0, [])
        val st1 : state = {
          cfg = cfg, byteDec = #byteDec st0, started = started1, finished = false,
          inSection = #inSection st0, sectionCount = #sectionCount st0, entryCount = #entryCount st0,
          lineChunksRev = #lineChunksRev st0, lineBufLen = #lineBufLen st0, lineStartByte = #lineStartByte st0,
          curByte = #curByte st0, curLine = #curLine st0,
          pendingCr = #pendingCr st0, pending = #pending st0
        }
        val (outRev1, st2) = feedText (st1, tailText, outRev0)
        (* Process final non-empty unterminated line *)
        val (pendFinal, outRev2) =
          if #lineBufLen st2 > 0 then
            let
              val finalLine = String.concat (List.rev (#lineChunksRev st2))
              val (_, _, _, pend1, outA) =
                processLine (st2, finalLine, #lineStartByte st2, #curLine st2, outRev1)
            in
              (pend1, outA)
            end
          else (#pending st2, outRev1)
        val outRev3 =
          case pendFinal of
            NoPending => outRev2
          | PendingIndent pi => flushPendingIndent (cfg, pi, outRev2)
          | PendingBackslash pb => flushPendingBackslash (cfg, pb, outRev2)
          | PendingQuoted pq =>
              let val sp = mkSpan (cfg, #startPos pq, #endPos pq)
              in failSpan (cfg, sp, IniPos.Syntax, "Q001", "unterminated multi-line quoted string at EOF") end
        val endPos : IniPos.pos = {byteOffset = IntInf.fromInt (#curByte st2), bitOffset = 0, line = #curLine st2, column = 1}
        val endSp = mkSpan (cfg, endPos, endPos)
      in
        List.rev ((EndDocument, endSp) :: outRev3)
      end
end
