(* Bounded-memory O(depth) CommonMark / GFM streaming reader, pure incremental
   push decoder, and symmetric streaming HTML & Markdown writers.

   Pull readers (`fromChunks`, `fromBinStream`, `fromTextStream`) and the pure
   `pushDecoder` share one incremental `stream_state` machine that isolates
   frontmatter across arbitrary chunk boundaries, flushes completed top-level
   blocks every ~16 KiB without splitting fences, math blocks, or indented
   continuations, and carries accumulated link reference definitions and
   footnote names across chunk boundaries in O(defs + depth) live memory. *)

(* Implements: MD_STREAM *)
structure MdStream :> MD_STREAM =
struct
  datatype fm_kind = datatype MdAst.fm_kind

  datatype event =
      DocumentStart
    | DocumentEnd
    | Frontmatter of {kind : fm_kind, raw : string}
    | HeadingStart of {level : int, id : string option}
    | HeadingEnd of int
    | ParagraphStart
    | ParagraphEnd
    | CodeBlock of {info : string, fenced : bool, text : string}
    | MathBlock of string
    | HtmlBlock of string
    | QuoteStart
    | QuoteEnd
    | AlertStart of MdAst.alert_kind
    | AlertEnd of MdAst.alert_kind
    | ListStart of {ordered : bool, start : int, tight : bool}
    | ListEnd
    | ListItemStart of {checked : bool option}
    | ListItemEnd
    | TableStart of MdAst.alignment list
    | TableEnd
    | TableHeadStart
    | TableHeadEnd
    | TableRowStart
    | TableRowEnd
    | TableCellStart
    | TableCellEnd
    | Rule
    | LinkDef of {label : string, destination : string, title : string option}
    | FootnoteStart of string
    | FootnoteEnd
    | Text of string
    | Code of string
    | EmphasisStart
    | EmphasisEnd
    | StrongStart
    | StrongEnd
    | StrikeStart
    | StrikeEnd
    | LinkStart of {destination : string, title : string option, label : string option}
    | LinkEnd
    | ImageStart of {source : string, title : string option, label : string option}
    | ImageEnd
    | InlineHtml of string
    | InlineMath of string
    | FootnoteRef of string
    | SoftBreak
    | HardBreak

  fun shiftPos (baseOff : IntInf.int, baseLine : int) ({byteOffset, bitOffset, line, column} : MdPos.pos) : MdPos.pos =
    {
      byteOffset = IntInf.+ (baseOff, byteOffset),
      bitOffset = bitOffset,
      line = baseLine - 1 + line,
      column = column
    }

  fun shiftSpan (baseOff : IntInf.int, baseLine : int) ({source, startPos, endPos} : MdPos.span) : MdPos.span =
    {
      source = source,
      startPos = shiftPos (baseOff, baseLine) startPos,
      endPos = shiftPos (baseOff, baseLine) endPos
    }

  (* Flatten a parsed MdAst.document (from one chunk/section) into (event * span) list *)
  fun docToEvents (baseOff : IntInf.int, baseLine : int, doc : MdAst.document) : (event * MdPos.span) list =
    let
      val acc = ref ([] : (event * MdPos.span) list)
      fun emit (ev, sp) = acc := (ev, shiftSpan (baseOff, baseLine) sp) :: !acc

      fun emitInline inl =
        case inl of
          MdAst.Text {text, span} => emit (Text text, span)
        | MdAst.Code {text, span} => emit (Code text, span)
        | MdAst.Emphasis {children, span} =>
            (emit (EmphasisStart, span); List.app emitInline children; emit (EmphasisEnd, span))
        | MdAst.Strong {children, span} =>
            (emit (StrongStart, span); List.app emitInline children; emit (StrongEnd, span))
        | MdAst.Strikethrough {children, span} =>
            (emit (StrikeStart, span); List.app emitInline children; emit (StrikeEnd, span))
        | MdAst.Link {destination, title, label, children, span, ...} =>
            (emit (LinkStart {destination = destination, title = title, label = label}, span);
             List.app emitInline children;
             emit (LinkEnd, span))
        | MdAst.Image {source, title, label, alt, span} =>
            (emit (ImageStart {source = source, title = title, label = label}, span);
             List.app emitInline alt;
             emit (ImageEnd, span))
        | MdAst.InlineHtml {html, span} => emit (InlineHtml html, span)
        | MdAst.InlineMath {tex, span} => emit (InlineMath tex, span)
        | MdAst.FootnoteRef {label, span} => emit (FootnoteRef label, span)
        | MdAst.SoftBreak span => emit (SoftBreak, span)
        | MdAst.HardBreak span => emit (HardBreak, span)

      fun emitBlock blk =
        case blk of
          MdAst.Heading {level, id, children, span, ...} =>
            (emit (HeadingStart {level = level, id = id}, span);
             List.app emitInline children;
             emit (HeadingEnd level, span))
        | MdAst.Paragraph {children, span} =>
            (emit (ParagraphStart, span); List.app emitInline children; emit (ParagraphEnd, span))
        | MdAst.CodeBlock {info, fenced, text, span} =>
            emit (CodeBlock {info = info, fenced = fenced, text = text}, span)
        | MdAst.MathBlock {tex, span} => emit (MathBlock tex, span)
        | MdAst.HtmlBlock {html, span} => emit (HtmlBlock html, span)
        | MdAst.Quote {blocks, span} =>
            (emit (QuoteStart, span); List.app emitBlock blocks; emit (QuoteEnd, span))
        | MdAst.Alert {kind, blocks, span} =>
            (emit (AlertStart kind, span); List.app emitBlock blocks; emit (AlertEnd kind, span))
        | MdAst.List {ordered, start, tight, items, span} =>
            (emit (ListStart {ordered = ordered, start = start, tight = tight}, span);
             List.app (fn it =>
               (emit (ListItemStart {checked = #checked it}, #span it);
                List.app emitBlock (#blocks it);
                emit (ListItemEnd, #span it))) items;
             emit (ListEnd, span))
        | MdAst.Table {align, header, rows, span} =>
            (emit (TableStart align, span);
             emit (TableHeadStart, span);
             List.app (fn cell => (emit (TableCellStart, span); List.app emitInline cell; emit (TableCellEnd, span))) header;
             emit (TableHeadEnd, span);
             List.app (fn row =>
               (emit (TableRowStart, span);
                List.app (fn cell => (emit (TableCellStart, span); List.app emitInline cell; emit (TableCellEnd, span))) row;
                emit (TableRowEnd, span))) rows;
             emit (TableEnd, span))
        | MdAst.DefList {entries, span} =>
            List.app (fn e =>
              (emit (ParagraphStart, span); List.app emitInline (#term e); emit (ParagraphEnd, span);
               List.app (List.app emitBlock) (#definitions e))) entries
        | MdAst.Rule span => emit (Rule, span)

      val () =
        case #frontmatter doc of
          NONE => ()
        | SOME {kind, raw, span} => emit (Frontmatter {kind = kind, raw = raw}, span)
      val () = List.app emitBlock (#blocks doc)
      val () =
        List.app (fn ld =>
          emit (LinkDef {label = #label ld, destination = #destination ld, title = #title ld}, #span ld)) (#linkDefs doc)
      val () =
        List.app (fn fnDef =>
          (emit (FootnoteStart (#label fnDef), #span fnDef);
           List.app emitBlock (#blocks fnDef);
           emit (FootnoteEnd, #span fnDef))) (#footnotes doc)
    in
      List.rev (!acc)
    end

  (* ---- Bounded-memory incremental chunk-boundary & frontmatter scanner ---- *)
  type fence_state = (char * int * string) option

  fun joinRev (xsRev : string list, totalBytes : int) : string =
    case xsRev of
      [] => ""
    | [x] => x
    | _ =>
        let
          val buf = CharBuf.new totalBytes
          val () = List.app (fn x => CharBuf.pushString (buf, x)) (List.rev xsRev)
        in
          CharBuf.toString buf
        end

  fun firstNonSpaceChar (s : string, a : int, b : int) : char option =
    let
      fun loop i =
        if i >= b then NONE
        else
          let val c = String.sub (s, i) in
            if c = #" " orelse c = #"\t" then loop (i + 1) else SOME c
          end
    in
      loop a
    end

  fun stripUtf8Bom (s : string) : string =
    let val n = String.size s in
      if n >= 3 andalso Char.ord (String.sub (s, 0)) = 0xEF
         andalso Char.ord (String.sub (s, 1)) = 0xBB
         andalso Char.ord (String.sub (s, 2)) = 0xBF
      then String.extract (s, 3, NONE)
      else s
    end

  datatype fm_scan =
      FmScanStart
    | FmScanYaml
    | FmScanToml
    | FmScanJson of int

  val maxFrontmatterWaitBytes = 1048576
  val safeFlushThreshold = 16384
  val forcedFlushThreshold = 32768
  val hardFlushThreshold = 65536
  val maxSingleLineBytes = 65536

  (* ---- Shared incremental stream_state for both pull reader & push decoder ---- *)
  type stream_state = {
    cfg : MdConfig.config,
    linesRev : string list,
    linesBytes : int,
    linesCount : int,
    tailRev : string list,
    tailBytes : int,
    pendingCr : bool,
    pastFm : bool,
    fmScan : fm_scan,
    fence : fence_state,
    contFence : fence_state,
    inMath : bool,
    contMath : bool,
    prevBlank : bool,
    baseOff : IntInf.int,
    baseLine : int,
    started : bool,
    totalBytes : IntInf.int,
    defs : MdBlocks.stream_defs,
    lastEndPos : MdPos.pos
  }

  fun initState (cfg : MdConfig.config) : stream_state =
    {
      cfg = cfg,
      linesRev = [],
      linesBytes = 0,
      linesCount = 0,
      tailRev = [],
      tailBytes = 0,
      pendingCr = false,
      pastFm = not (MdConfig.frontmatterOf cfg),
      fmScan = FmScanStart,
      fence = NONE,
      contFence = NONE,
      inMath = false,
      contMath = false,
      prevBlank = false,
      baseOff = 0,
      baseLine = 1,
      started = false,
      totalBytes = 0,
      defs = MdBlocks.emptyStreamDefs,
      lastEndPos = MdPos.start
    }

  fun limitErr () =
    raise MdPos.MdError {
      category = MdPos.Limit, code = "L001",
      message = "input exceeds maxInputBytes limit",
      span = MdPos.emptySpan, context = NONE
    }

  fun checkLimit (cfg : MdConfig.config, nt : IntInf.int) : unit =
    case #maxInputBytes (MdConfig.limitsOf cfg) of
      SOME m => if IntInf.> (nt, IntInf.fromInt m) then limitErr () else ()
    | NONE => ()

  fun makeEndPos (baseOff : IntInf.int, byteLen : int, baseLine : int, lineCount : int) : MdPos.pos =
    {
      byteOffset = IntInf.+ (baseOff, IntInf.fromInt byteLen),
      bitOffset = 0,
      line = baseLine + lineCount,
      column = 1
    }

  fun feedChunk (st : stream_state, chunk : string) : (event * MdPos.span) list * stream_state =
    let
      val chunkLen = String.size chunk
      val nt = IntInf.+ (#totalBytes st, IntInf.fromInt chunkLen)
      val () = checkLimit (#cfg st, nt)
      val cfg = #cfg st
      val srcName = MdConfig.sourceNameOf cfg
      val mathEnabled = MdConfig.mathOf cfg
      val startEv =
        if #started st then []
        else [(DocumentStart, {source = srcName, startPos = MdPos.start, endPos = MdPos.start})]
    in
      if chunkLen = 0 then
        (startEv, {
          cfg = cfg,
          linesRev = #linesRev st,
          linesBytes = #linesBytes st,
          linesCount = #linesCount st,
          tailRev = #tailRev st,
          tailBytes = #tailBytes st,
          pendingCr = #pendingCr st,
          pastFm = #pastFm st,
          fmScan = #fmScan st,
          fence = #fence st,
          contFence = #contFence st,
          inMath = #inMath st,
          contMath = #contMath st,
          prevBlank = #prevBlank st,
          baseOff = #baseOff st,
          baseLine = #baseLine st,
          started = true,
          totalBytes = nt,
          defs = #defs st,
          lastEndPos = #lastEndPos st
        })
      else
        let
          val linesRevR = ref (#linesRev st)
          val linesBytesR = ref (#linesBytes st)
          val linesCountR = ref (#linesCount st)
          val tailRevR = ref (#tailRev st)
          val tailBytesR = ref (#tailBytes st)
          val pendingCrR = ref (#pendingCr st)
          val pastFmR = ref (#pastFm st)
          val fmScanR = ref (#fmScan st)
          val fenceR = ref (#fence st)
          val contFenceR = ref (#contFence st)
          val inMathR = ref (#inMath st)
          val contMathR = ref (#contMath st)
          val prevBlankR = ref (#prevBlank st)
          val baseOffR = ref (#baseOff st)
          val baseLineR = ref (#baseLine st)
          val defsR = ref (#defs st)
          val lastEndPosR = ref (#lastEndPos st)
          val evChunksRevR = ref ([] : (event * MdPos.span) list list)

          (* Contiguous completed-line slice in `chunk` [segStart .. segEnd) not yet pushed to linesRevR *)
          val segStartR = ref 0

          fun pushCompletedChunk (s : string, bytes : int) =
            if bytes = 0 then ()
            else
              (linesRevR := s :: !linesRevR;
               linesBytesR := !linesBytesR + bytes)

          fun pushChunkSeg upTo =
            let val ss = !segStartR in
              if upTo > ss then
                let
                  val part =
                    if ss = 0 andalso upTo = chunkLen then chunk
                    else String.substring (chunk, ss, upTo - ss)
                in
                  pushCompletedChunk (part, upTo - ss);
                  segStartR := upTo
                end
              else ()
            end

          fun flushPendingLines (allowFm : bool) =
            let
              val totalLen = !linesBytesR
              val lineCnt = !linesCountR
            in
              if totalLen = 0 then ()
              else
                let
                  val s = joinRev (!linesRevR, totalLen)
                  val bOff = !baseOffR
                  val bLine = !baseLineR
                in
                  linesRevR := [];
                  linesBytesR := 0;
                  linesCountR := 0;
                  case !contFenceR of
                    SOME (_, _, info) =>
                      let
                        val spStart : MdPos.pos = {byteOffset = bOff, bitOffset = 0, line = bLine, column = 1}
                        val spEnd = makeEndPos (bOff, totalLen, bLine, lineCnt)
                        val sp : MdPos.span = {source = srcName, startPos = spStart, endPos = spEnd}
                      in
                        evChunksRevR := [(CodeBlock {info = info, fenced = true, text = s}, sp)] :: !evChunksRevR;
                        lastEndPosR := spEnd
                      end
                  | NONE =>
                      if !contMathR then
                        let
                          val spStart : MdPos.pos = {byteOffset = bOff, bitOffset = 0, line = bLine, column = 1}
                          val spEnd = makeEndPos (bOff, totalLen, bLine, lineCnt)
                          val sp : MdPos.span = {source = srcName, startPos = spStart, endPos = spEnd}
                        in
                          evChunksRevR := [(MathBlock s, sp)] :: !evChunksRevR;
                          lastEndPosR := spEnd
                        end
                      else
                        let
                          val cfgEff = if allowFm then cfg else MdConfig.withFrontmatter false cfg
                          val (doc, defs') = MdBlocks.parseDocumentWithDefs (cfgEff, !defsR) s
                          val evs = docToEvents (bOff, bLine, doc)
                          val docEndSp = shiftSpan (bOff, bLine) (#span doc)
                        in
                          defsR := defs';
                          lastEndPosR := #endPos docEndSp;
                          evChunksRevR := evs :: !evChunksRevR
                        end;
                  baseOffR := IntInf.+ (bOff, IntInf.fromInt totalLen);
                  baseLineR := bLine + lineCnt
                end
            end

          fun flushSingleLongTail () =
            let
              val totalLen = !tailBytesR
            in
              if totalLen = 0 then ()
              else
                let
                  val s = joinRev (!tailRevR, totalLen)
                  val bOff = !baseOffR
                  val bLine = !baseLineR
                  val spStart : MdPos.pos = {byteOffset = bOff, bitOffset = 0, line = bLine, column = 1}
                  val spEnd : MdPos.pos = {byteOffset = IntInf.+ (bOff, IntInf.fromInt totalLen), bitOffset = 0, line = bLine, column = totalLen + 1}
                  val sp : MdPos.span = {source = srcName, startPos = spStart, endPos = spEnd}
                  val evs =
                    case !contFenceR of
                      SOME (_, _, info) => [(CodeBlock {info = info, fenced = true, text = s}, sp)]
                    | NONE =>
                        if !contMathR then [(MathBlock s, sp)]
                        else [(ParagraphStart, sp), (Text s, sp), (ParagraphEnd, sp)]
                in
                  tailRevR := [];
                  tailBytesR := 0;
                  pendingCrR := false;
                  evChunksRevR := evs :: !evChunksRevR;
                  lastEndPosR := spEnd;
                  baseOffR := IntInf.+ (bOff, IntInf.fromInt totalLen)
                end
            end

          (* Decide whether to flush completed lines accumulated BEFORE the current line
             [lineNoEolStart..lineNoEolEnd) when `lineSlice` is appended; also returns whether
             the current line itself was consumed as a closing delimiter of an already-flushed
             continuation fence/math block. *)
          fun processNormalLine (src : string, a : int, b : int, lineWithEolOpt : string option, afterLineIdx : int) : unit =
            let
              val firstCh = firstNonSpaceChar (src, a, b)
              val blank = not (Option.isSome firstCh)
              val indented =
                if b > a then
                  let val c0 = String.sub (src, a) in c0 = #" " orelse c0 = #"\t" end
                else false

              fun getLineStr () =
                if a = 0 andalso b = String.size src then src
                else String.substring (src, a, b - a)

              val (fenceOpenOpt, toggledMath) =
                if not (Option.isSome (!fenceR) orelse !inMathR) andalso
                   not (firstCh = SOME #"`" orelse firstCh = SOME #"~" orelse (mathEnabled andalso firstCh = SOME #"$"))
                then (NONE, false)
                else
                  case !fenceR of
                    SOME (ch, cnt, _) =>
                      if firstCh = SOME ch then
                        if MdBlocks.closesFence ((ch, cnt, 0, ""), MdBlocks.expandLead (getLineStr ())) then (SOME false, false)
                        else (NONE, false)
                      else (NONE, false)
                  | NONE =>
                      if !inMathR then
                        if mathEnabled andalso firstCh = SOME #"$" andalso MdBlocks.isMathFence (MdBlocks.expandLead (getLineStr ()))
                        then (NONE, true)
                        else (NONE, false)
                      else
                        case firstCh of
                          SOME #"`" =>
                            (case MdBlocks.fence (MdBlocks.expandLead (getLineStr ())) of
                               SOME _ => (SOME true, false)
                             | NONE => (NONE, false))
                        | SOME #"~" =>
                            (case MdBlocks.fence (MdBlocks.expandLead (getLineStr ())) of
                               SOME _ => (SOME true, false)
                             | NONE => (NONE, false))
                        | SOME #"$" =>
                            if mathEnabled andalso MdBlocks.isMathFence (MdBlocks.expandLead (getLineStr ()))
                            then (NONE, true)
                            else (NONE, false)
                        | _ => (NONE, false)

              fun openFenceVal () =
                case MdBlocks.fence (MdBlocks.expandLead (getLineStr ())) of
                  SOME (ch, cnt, _, info) => SOME (ch, cnt, info)
                | NONE => NONE
            in
              (* 1. If we are closing a continuation fence or continuation math block whose opener
                    was already flushed in an earlier 64 KiB chunk: *)
              if (Option.isSome (!contFenceR) andalso fenceOpenOpt = SOME false) orelse (!contMathR andalso toggledMath) then
                let
                  val lineBytes =
                    case lineWithEolOpt of
                      SOME s => (pushChunkSeg (!segStartR); String.size s)
                    | NONE =>
                        let val prevSeg = !segStartR
                            val () = if a > prevSeg then pushChunkSeg a else ()
                            val () = segStartR := afterLineIdx
                        in afterLineIdx - a end
                in
                  flushPendingLines false;
                  fenceR := NONE;
                  contFenceR := NONE;
                  inMathR := false;
                  contMathR := false;
                  prevBlankR := false;
                  baseOffR := IntInf.+ (!baseOffR, IntInf.fromInt lineBytes);
                  baseLineR := !baseLineR + 1
                end
              else
                let
                  val curLinesBytes =
                    case lineWithEolOpt of
                      SOME _ => !linesBytesR
                    | NONE => !linesBytesR + (a - !segStartR)
                  (* Flush BEFORE appending this line if safe cut or bounded buffer limit reached *)
                  val shouldFlushBefore =
                    if Option.isSome (!fenceR) orelse !inMathR then
                      curLinesBytes >= hardFlushThreshold
                    else if !prevBlankR andalso curLinesBytes >= safeFlushThreshold andalso not indented then
                      true
                    else if curLinesBytes >= forcedFlushThreshold andalso not indented then
                      true
                    else
                      curLinesBytes >= hardFlushThreshold
                  val () =
                    if shouldFlushBefore then
                      let
                        val () =
                          case lineWithEolOpt of
                            SOME _ => ()
                          | NONE => pushChunkSeg a
                        val wasFence = !fenceR
                        val wasMath = !inMathR
                      in
                        flushPendingLines false;
                        if Option.isSome wasFence andalso not (Option.isSome (!contFenceR)) then
                          contFenceR := wasFence
                        else ();
                        if wasMath andalso not (!contMathR) then
                          contMathR := true
                        else ()
                      end
                    else ()
                in
                  (case lineWithEolOpt of
                     SOME fullLine => pushCompletedChunk (fullLine, String.size fullLine)
                   | NONE => ());
                  linesCountR := !linesCountR + 1;
                  (case fenceOpenOpt of
                     SOME true => fenceR := openFenceVal ()
                   | SOME false => fenceR := NONE
                   | NONE => ());
                  if toggledMath then inMathR := not (!inMathR) else ();
                  prevBlankR := blank
                end
            end

          fun processCompleteLine (src : string, a : int, b : int, lineWithEolOpt : string option, afterLineIdx : int) : unit =
            if !pastFmR then
              processNormalLine (src, a, b, lineWithEolOpt, afterLineIdx)
            else
              let
                val rawNoEol = if a = 0 andalso b = String.size src then src else String.substring (src, a, b - a)
                val lineWithBytes =
                  case lineWithEolOpt of
                    SOME s => String.size s
                  | NONE => afterLineIdx - a
              in
                case !fmScanR of
                  FmScanStart =>
                    let val tFirst = MdBlocks.trimRight (stripUtf8Bom rawNoEol) in
                      if tFirst = "---" then
                        (case lineWithEolOpt of SOME s => pushCompletedChunk (s, lineWithBytes) | NONE => ();
                         linesCountR := !linesCountR + 1;
                         fmScanR := FmScanYaml)
                      else if tFirst = "+++" then
                        (case lineWithEolOpt of SOME s => pushCompletedChunk (s, lineWithBytes) | NONE => ();
                         linesCountR := !linesCountR + 1;
                         fmScanR := FmScanToml)
                      else if tFirst = "{" then
                        (case lineWithEolOpt of SOME s => pushCompletedChunk (s, lineWithBytes) | NONE => ();
                         linesCountR := !linesCountR + 1;
                         fmScanR := FmScanJson 1)
                      else
                        (pastFmR := true;
                         processNormalLine (src, a, b, lineWithEolOpt, afterLineIdx))
                    end
                | FmScanYaml =>
                    let val tl = MdBlocks.trimRight rawNoEol in
                      (case lineWithEolOpt of SOME s => pushCompletedChunk (s, lineWithBytes) | NONE => pushChunkSeg afterLineIdx);
                      linesCountR := !linesCountR + 1;
                      if tl = "---" orelse tl = "..." then
                        (flushPendingLines true; pastFmR := true; fmScanR := FmScanStart; prevBlankR := false)
                      else if !linesBytesR >= maxFrontmatterWaitBytes then
                        (flushPendingLines false; pastFmR := true; fmScanR := FmScanStart)
                      else ()
                    end
                | FmScanToml =>
                    let val tl = MdBlocks.trimRight rawNoEol in
                      (case lineWithEolOpt of SOME s => pushCompletedChunk (s, lineWithBytes) | NONE => pushChunkSeg afterLineIdx);
                      linesCountR := !linesCountR + 1;
                      if tl = "+++" then
                        (flushPendingLines true; pastFmR := true; fmScanR := FmScanStart; prevBlankR := false)
                      else if !linesBytesR >= maxFrontmatterWaitBytes then
                        (flushPendingLines false; pastFmR := true; fmScanR := FmScanStart)
                      else ()
                    end
                | FmScanJson depth =>
                    let
                      val tl = MdBlocks.trim rawNoEol
                      val d' = MdBlocks.jsonBraceDelta (rawNoEol, depth)
                    in
                      (case lineWithEolOpt of SOME s => pushCompletedChunk (s, lineWithBytes) | NONE => pushChunkSeg afterLineIdx);
                      linesCountR := !linesCountR + 1;
                      if d' = 0 andalso tl = "}" then
                        (flushPendingLines true; pastFmR := true; fmScanR := FmScanStart; prevBlankR := false)
                      else if !linesBytesR >= maxFrontmatterWaitBytes then
                        (flushPendingLines false; pastFmR := true; fmScanR := FmScanStart)
                      else fmScanR := FmScanJson d'
                    end
              end

          (* Resolve any trailing bare '\r' left at the end of previous chunk's tailRev *)
          val scanStartIdx =
            if !pendingCrR then
              let
                val tailStr = joinRev (!tailRevR, !tailBytesR)
                val noCrStr =
                  if String.size tailStr > 0 andalso String.sub (tailStr, String.size tailStr - 1) = #"\r" then
                    String.substring (tailStr, 0, String.size tailStr - 1)
                  else tailStr
              in
                tailRevR := [];
                tailBytesR := 0;
                pendingCrR := false;
                if String.sub (chunk, 0) = #"\n" then
                  (processCompleteLine (noCrStr, 0, String.size noCrStr, SOME (tailStr ^ "\n"), 1);
                   segStartR := 1;
                   1)
                else
                  (processCompleteLine (noCrStr, 0, String.size noCrStr, SOME tailStr, 0);
                   segStartR := 0;
                   0)
              end
            else 0

          fun scanChunk (i : int, lineStartInChunk : int) =
            if i >= chunkLen then
              if lineStartInChunk < chunkLen then
                (* Incomplete trailing line or trailing bare '\r' at chunk end *)
                let
                  val () = pushChunkSeg lineStartInChunk
                  val rem =
                    if lineStartInChunk = 0 then chunk
                    else String.extract (chunk, lineStartInChunk, NONE)
                  val remLen = chunkLen - lineStartInChunk
                  val lastIsCr = String.sub (chunk, chunkLen - 1) = #"\r"
                in
                  segStartR := chunkLen;
                  tailRevR := rem :: !tailRevR;
                  tailBytesR := !tailBytesR + remLen;
                  pendingCrR := lastIsCr;
                  if not lastIsCr andalso !tailBytesR >= maxSingleLineBytes then
                    (flushPendingLines false;
                     if Option.isSome (!fenceR) andalso not (Option.isSome (!contFenceR)) then
                       contFenceR := !fenceR
                     else ();
                     if !inMathR andalso not (!contMathR) then
                       contMathR := true
                     else ();
                     flushSingleLongTail ())
                  else ()
                end
              else
                pushChunkSeg chunkLen
            else
              let val c = String.sub (chunk, i) in
                if c = #"\n" then
                  let val after = i + 1 in
                    if !tailBytesR > 0 then
                      let
                        val tailPrefix = joinRev (!tailRevR, !tailBytesR)
                        val chunkHead = String.substring (chunk, lineStartInChunk, i - lineStartInChunk)
                        val noEol = tailPrefix ^ chunkHead
                        val withEol = noEol ^ "\n"
                      in
                        tailRevR := [];
                        tailBytesR := 0;
                        pendingCrR := false;
                        segStartR := after;
                        processCompleteLine (noEol, 0, String.size noEol, SOME withEol, after)
                      end
                    else
                      processCompleteLine (chunk, lineStartInChunk, i, NONE, after);
                    scanChunk (after, after)
                  end
                else if c = #"\r" then
                  if i + 1 >= chunkLen then
                    (* Ends with '\r' at end of chunk: defer until next chunk or EOF *)
                    let
                      val rem =
                        if lineStartInChunk = 0 then chunk
                        else String.extract (chunk, lineStartInChunk, NONE)
                    in
                      pushChunkSeg lineStartInChunk;
                      segStartR := chunkLen;
                      tailRevR := rem :: !tailRevR;
                      tailBytesR := !tailBytesR + (chunkLen - lineStartInChunk);
                      pendingCrR := true
                    end
                  else
                    let
                      val eolLen = if String.sub (chunk, i + 1) = #"\n" then 2 else 1
                      val after = i + eolLen
                      val eolStr = if eolLen = 2 then "\r\n" else "\r"
                    in
                      if !tailBytesR > 0 then
                        let
                          val tailPrefix = joinRev (!tailRevR, !tailBytesR)
                          val chunkHead = String.substring (chunk, lineStartInChunk, i - lineStartInChunk)
                          val noEol = tailPrefix ^ chunkHead
                          val withEol = noEol ^ eolStr
                        in
                          tailRevR := [];
                          tailBytesR := 0;
                          pendingCrR := false;
                          segStartR := after;
                          processCompleteLine (noEol, 0, String.size noEol, SOME withEol, after)
                        end
                      else
                        processCompleteLine (chunk, lineStartInChunk, i, NONE, after);
                      scanChunk (after, after)
                    end
                else
                  scanChunk (i + 1, lineStartInChunk)
              end

          val () =
            if scanStartIdx < chunkLen then
              scanChunk (scanStartIdx, scanStartIdx)
            else ()

          (* Suppress unused warning on helper *)
          val _ = scanStartIdx
          val st' : stream_state = {
            cfg = cfg,
            linesRev = !linesRevR,
            linesBytes = !linesBytesR,
            linesCount = !linesCountR,
            tailRev = !tailRevR,
            tailBytes = !tailBytesR,
            pendingCr = !pendingCrR,
            pastFm = !pastFmR,
            fmScan = !fmScanR,
            fence = !fenceR,
            contFence = !contFenceR,
            inMath = !inMathR,
            contMath = !contMathR,
            prevBlank = !prevBlankR,
            baseOff = !baseOffR,
            baseLine = !baseLineR,
            started = true,
            totalBytes = nt,
            defs = !defsR,
            lastEndPos = !lastEndPosR
          }
        in
          (startEv @ List.concat (List.rev (!evChunksRevR)), st')
        end
    end

  fun finishState (st : stream_state) : (event * MdPos.span) list =
    let
      val cfg = #cfg st
      val srcName = MdConfig.sourceNameOf cfg
      val startEv =
        if #started st then []
        else [(DocumentStart, {source = srcName, startPos = MdPos.start, endPos = MdPos.start})]
      val totalRem = #linesBytes st + #tailBytes st
      val cfgEff = if #pastFm st orelse IntInf.> (#baseOff st, 0) then MdConfig.withFrontmatter false cfg else cfg
    in
      if totalRem = 0 then
        let
          val endSp = {source = srcName, startPos = #lastEndPos st, endPos = #lastEndPos st}
        in
          startEv @ [(DocumentEnd, endSp)]
        end
      else
        let
          val buf = CharBuf.new totalRem
          val () = List.app (fn x => CharBuf.pushString (buf, x)) (List.rev (#linesRev st))
          val () = List.app (fn x => CharBuf.pushString (buf, x)) (List.rev (#tailRev st))
          val rem = CharBuf.toString buf
        in
          case #contFence st of
            SOME (_, _, info) =>
              let
                val bOff = #baseOff st
                val bLine = #baseLine st
                val spStart : MdPos.pos = {byteOffset = bOff, bitOffset = 0, line = bLine, column = 1}
                val spEnd = makeEndPos (bOff, totalRem, bLine, #linesCount st)
                val sp : MdPos.span = {source = srcName, startPos = spStart, endPos = spEnd}
                val endSp = {source = srcName, startPos = spEnd, endPos = spEnd}
              in
                startEv @ [(CodeBlock {info = info, fenced = true, text = rem}, sp), (DocumentEnd, endSp)]
              end
          | NONE =>
              if #contMath st then
                let
                  val bOff = #baseOff st
                  val bLine = #baseLine st
                  val spStart : MdPos.pos = {byteOffset = bOff, bitOffset = 0, line = bLine, column = 1}
                  val spEnd = makeEndPos (bOff, totalRem, bLine, #linesCount st)
                  val sp : MdPos.span = {source = srcName, startPos = spStart, endPos = spEnd}
                  val endSp = {source = srcName, startPos = spEnd, endPos = spEnd}
                in
                  startEv @ [(MathBlock rem, sp), (DocumentEnd, endSp)]
                end
              else
                let
                  val (doc, _) = MdBlocks.parseDocumentWithDefs (cfgEff, #defs st) rem
                  val evs = docToEvents (#baseOff st, #baseLine st, doc)
                  val docEndSp = shiftSpan (#baseOff st, #baseLine st) (#span doc)
                  val endSp = {source = srcName, startPos = #endPos docEndSp, endPos = #endPos docEndSp}
                in
                  startEv @ evs @ [(DocumentEnd, endSp)]
                end
        end
    end

  (* ---- Pull reader ---- *)
  type reader = {
    refill : unit -> string option,
    state : stream_state ref,
    eof : bool ref,
    done : bool ref,
    queue : (event * MdPos.span) list ref
  }

  fun makePullReader (cfg : MdConfig.config, refill : unit -> string option, wholeOpt : string option) : reader =
    case wholeOpt of
      SOME s =>
        let
          val doc = MdBlocks.parseDocument cfg s
          val srcName = MdConfig.sourceNameOf cfg
          val startSp = {source = srcName, startPos = MdPos.start, endPos = MdPos.start}
          val endSp = {source = srcName, startPos = #endPos (#span doc), endPos = #endPos (#span doc)}
          val all = (DocumentStart, startSp) :: docToEvents (0, 1, doc) @ [(DocumentEnd, endSp)]
        in
          {
            refill = fn () => NONE,
            state = ref (initState cfg),
            eof = ref true,
            done = ref true,
            queue = ref all
          }
        end
    | NONE =>
        {
          refill = refill,
          state = ref (initState cfg),
          eof = ref false,
          done = ref false,
          queue = ref []
        }

  fun fromString cfg s = makePullReader (cfg, fn () => NONE, SOME s)
  fun fromSubstring cfg ss = fromString cfg (Substring.string ss)
  fun fromBytes cfg bytes = fromString cfg (Byte.bytesToString bytes)

  fun fromChunks cfg refill =
    makePullReader (cfg, fn () =>
      case refill () of
        NONE => NONE
      | SOME sl => SOME (Byte.unpackStringVec sl), NONE)

  fun fromBinStream cfg ins =
    let
      val lim = Option.map IntInf.fromInt (#maxInputBytes (MdConfig.limitsOf cfg))
      val pb = PullBuf.fromInstream {instream = ins, chunkSize = 16384, maxBytes = lim}
    in
      makePullReader (cfg, fn () =>
        let
          val v = PullBuf.takeUpTo (pb, 16384)
            handle PullBuf.StreamLimitExceeded _ => limitErr ()
        in
          if Word8Vector.length v = 0 then NONE else SOME (Byte.bytesToString v)
        end, NONE)
    end

  fun fromTextStream cfg ins =
    makePullReader (cfg, fn () =>
      let val s = TextIO.inputN (ins, 16384) in
        if String.size s = 0 then NONE else SOME s
      end, NONE)

  fun next (r : reader) : (event * MdPos.span) option =
    case !(#queue r) of
      ev :: rest => (#queue r := rest; SOME ev)
    | [] =>
        if !(#done r) then NONE
        else
          let
            fun pump () =
              if !(#eof r) then
                let
                  val evs = finishState (!(#state r))
                  val () = #done r := true
                in
                  #queue r := evs;
                  next r
                end
              else
                case (#refill r) () of
                  NONE => (#eof r := true; pump ())
                | SOME chunk =>
                    let val (evs, st') = feedChunk (!(#state r), chunk) in
                      #state r := st';
                      case evs of
                        [] => pump ()
                      | _ => (#queue r := evs; next r)
                    end
          in
            pump ()
          end

  fun fold f init r =
    let
      fun loop acc =
        case next r of
          NONE => acc
        | SOME (ev, sp) => loop (f (ev, sp, acc))
    in
      loop init
    end

  fun app f r =
    let
      fun loop () =
        case next r of
          NONE => ()
        | SOME pair => (f pair; loop ())
    in
      loop ()
    end

  fun toList r =
    List.rev (fold (fn (ev, sp, acc) => (ev, sp) :: acc) [] r)

  (* ---- Pure bounded-memory incremental push decoder ---- *)
  type push_decoder = stream_state

  fun pushDecoder (cfg : MdConfig.config) : push_decoder =
    initState cfg

  fun feed (dec : push_decoder, slice : Word8VectorSlice.slice) : ((event * MdPos.span) list * push_decoder) =
    feedChunk (dec, Byte.unpackStringVec slice)

  fun finishPush (dec : push_decoder) : (event * MdPos.span) list =
    finishState dec

  (* ---- Symmetric streaming HTML & Markdown writers ---- *)
  datatype writer_mode =
      HtmlMode of MdConfig.html_config
    | MdMode of MdConfig.emit_config

  type writer = {
    mode : writer_mode,
    sink : string -> unit,
    inTable : bool ref,
    inTableHead : bool ref,
    tableBodyOpen : bool ref,
    tableCol : int ref,
    tableAligns : MdAst.alignment vector ref,
    imgDepth : int ref,
    imgTitles : string option list ref,
    linkStack : (string * string option) list ref,
    listStack : (bool * int ref * bool) list ref
  }

  fun mkWriter (mode : writer_mode, sink : string -> unit) : writer =
    {
      mode = mode,
      sink = sink,
      inTable = ref false,
      inTableHead = ref false,
      tableBodyOpen = ref false,
      tableCol = ref 0,
      tableAligns = ref (Vector.fromList []),
      imgDepth = ref 0,
      imgTitles = ref [],
      linkStack = ref [],
      listStack = ref []
    }

  fun htmlWriterToSink opts sink : writer = mkWriter (HtmlMode opts, sink)

  fun htmlWriterToTextStream opts outs =
    htmlWriterToSink opts (fn s => TextIO.output (outs, s))

  fun mdWriterToSink opts sink : writer = mkWriter (MdMode opts, sink)

  fun mdWriterToTextStream opts outs =
    mdWriterToSink opts (fn s => TextIO.output (outs, s))

  fun htmlAlignAttr (aligns : MdAst.alignment vector, col : int) : string =
    if col < 0 orelse col >= Vector.length aligns then ""
    else
      case Vector.sub (aligns, col) of
        MdAst.AlignDefault => ""
      | MdAst.AlignLeft => " align=\"left\""
      | MdAst.AlignCenter => " align=\"center\""
      | MdAst.AlignRight => " align=\"right\""

  fun mdAlignSep (a : MdAst.alignment) : string =
    case a of
      MdAst.AlignDefault => "---"
    | MdAst.AlignLeft => ":---"
    | MdAst.AlignCenter => ":---:"
    | MdAst.AlignRight => "---:"

  fun writeEvent (w : writer, ev : event) : unit =
    let val out = #sink w in
      case #mode w of
        HtmlMode opts =>
          let val inImg = !(#imgDepth w) > 0 in
            case ev of
              DocumentStart => ()
            | DocumentEnd => ()
            | Frontmatter _ => ()
            | HeadingStart {level, id} =>
                let val a = case id of SOME i => " id=\"" ^ MdHtml.escapeHtml i ^ "\"" | NONE => "" in
                  out ("<h" ^ Int.toString level ^ a ^ ">")
                end
            | HeadingEnd level => out ("</h" ^ Int.toString level ^ ">\n")
            | ParagraphStart => out "<p>"
            | ParagraphEnd => out "</p>\n"
            | CodeBlock {info, text, ...} =>
                let val lang = case String.tokens MdUnicode.isAsciiWhite info of [] => "" | x :: _ => " class=\"language-" ^ MdHtml.escapeHtml x ^ "\"" in
                  out ("<pre><code" ^ lang ^ ">" ^ MdHtml.escapeHtml text ^ "</code></pre>\n")
                end
            | MathBlock tex => out ("<div class=\"math display\">" ^ MdHtml.escapeHtml tex ^ "</div>\n")
            | HtmlBlock h => out (MdHtml.renderRawHtml (opts, h) ^ "\n")
            | QuoteStart => out "<blockquote>\n"
            | QuoteEnd => out "</blockquote>\n"
            | AlertStart k =>
                let val (sl, ti) = MdHtml.alertSlug k in
                  out ("<div class=\"markdown-alert markdown-alert-" ^ sl ^ "\">\n<p class=\"markdown-alert-title\">" ^ ti ^ "</p>\n")
                end
            | AlertEnd _ => out "</div>\n"
            | ListStart {ordered, start, tight} =>
                (#listStack w := (ordered, ref start, tight) :: !(#listStack w);
                 let val tag = if ordered then "ol" else "ul"
                     val sa = if ordered andalso start <> 1 then " start=\"" ^ Int.toString start ^ "\"" else ""
                 in out ("<" ^ tag ^ sa ^ ">\n") end)
            | ListEnd =>
                (case !(#listStack w) of
                   (ordered, _, _) :: rest => (#listStack w := rest; out (if ordered then "</ol>\n" else "</ul>\n"))
                 | [] => ())
            | ListItemStart {checked} =>
                (out "<li>";
                 case checked of
                   SOME true => out "<input checked=\"\" disabled=\"\" type=\"checkbox\"> "
                 | SOME false => out "<input disabled=\"\" type=\"checkbox\"> "
                 | NONE => ())
            | ListItemEnd => out "</li>\n"
            | TableStart aligns =>
                (#tableAligns w := Vector.fromList aligns;
                 #tableBodyOpen w := false;
                 out "<table>\n")
            | TableEnd =>
                (if !(#tableBodyOpen w) then (out "</tbody>\n"; #tableBodyOpen w := false) else ();
                 out "</table>\n")
            | TableHeadStart => (#inTableHead w := true; #tableCol w := 0; out "<thead>\n<tr>\n")
            | TableHeadEnd => (#inTableHead w := false; out "</tr>\n</thead>\n")
            | TableRowStart =>
                (if not (!(#tableBodyOpen w)) then (out "<tbody>\n"; #tableBodyOpen w := true) else ();
                 #tableCol w := 0;
                 out "<tr>\n")
            | TableRowEnd => out "</tr>\n"
            | TableCellStart =>
                let
                  val tag = if !(#inTableHead w) then "th" else "td"
                  val attr = htmlAlignAttr (!(#tableAligns w), !(#tableCol w))
                in
                  out ("<" ^ tag ^ attr ^ ">")
                end
            | TableCellEnd =>
                let val tag = if !(#inTableHead w) then "th" else "td" in
                  #tableCol w := !(#tableCol w) + 1;
                  out ("</" ^ tag ^ ">\n")
                end
            | Rule => out "<hr />\n"
            | LinkDef _ => ()
            | FootnoteStart lbl => out ("<div id=\"fn-" ^ MdHtml.escapeHref lbl ^ "\">\n")
            | FootnoteEnd => out "</div>\n"
            | Text t => out (MdHtml.escapeHtml t)
            | Code c =>
                if inImg then out (MdHtml.escapeHtml c)
                else out ("<code>" ^ MdHtml.escapeHtml c ^ "</code>")
            | EmphasisStart => if inImg then () else out "<em>"
            | EmphasisEnd => if inImg then () else out "</em>"
            | StrongStart => if inImg then () else out "<strong>"
            | StrongEnd => if inImg then () else out "</strong>"
            | StrikeStart => if inImg then () else out "<del>"
            | StrikeEnd => if inImg then () else out "</del>"
            | LinkStart {destination, title, ...} =>
                if inImg then ()
                else
                  (out ("<a href=\"" ^ MdHtml.renderHref (opts, destination) ^ "\"");
                   (case title of SOME t => out (" title=\"" ^ MdHtml.escapeHtml t ^ "\"") | NONE => ());
                   out ">")
            | LinkEnd => if inImg then () else out "</a>"
            | ImageStart {source, title, ...} =>
                (if not inImg then
                   (out ("<img src=\"" ^ MdHtml.renderHref (opts, source) ^ "\" alt=\"");
                    #imgTitles w := title :: !(#imgTitles w))
                 else ();
                 #imgDepth w := !(#imgDepth w) + 1)
            | ImageEnd =>
                let val d = !(#imgDepth w) - 1 in
                  #imgDepth w := Int.max (0, d);
                  if d <= 0 then
                    (out "\"";
                     (case !(#imgTitles w) of
                        SOME t :: rest => (#imgTitles w := rest; out (" title=\"" ^ MdHtml.escapeHtml t ^ "\""))
                      | NONE :: rest => #imgTitles w := rest
                      | [] => ());
                     out " />")
                  else ()
                end
            | InlineHtml h => if inImg then () else out (MdHtml.renderRawHtml (opts, h))
            | InlineMath tex =>
                if inImg then out (MdHtml.escapeHtml tex)
                else out ("<span class=\"math inline\">" ^ MdHtml.escapeHtml tex ^ "</span>")
            | FootnoteRef lbl =>
                if inImg then out (MdHtml.escapeHtml ("[^" ^ lbl ^ "]"))
                else out ("<sup><a href=\"#fn-" ^ MdHtml.escapeHref lbl ^ "\">" ^ MdHtml.escapeHtml lbl ^ "</a></sup>")
            | SoftBreak => out (if inImg then " " else #softBreak opts)
            | HardBreak => out (if inImg then "\n" else #hardBreak opts)
          end
      | MdMode opts =>
          let val nl = #lineEnding opts in
            case ev of
              DocumentStart => ()
            | DocumentEnd => ()
            | Frontmatter {kind = MdAst.FmYaml, raw} => out ("---" ^ nl ^ raw ^ "---" ^ nl ^ nl)
            | Frontmatter {kind = MdAst.FmToml, raw} => out ("+++" ^ nl ^ raw ^ "+++" ^ nl ^ nl)
            | Frontmatter {kind = MdAst.FmJson, raw} => out (raw ^ nl ^ nl)
            | HeadingStart {level, ...} => out (CharVector.tabulate (level, fn _ => #"#") ^ " ")
            | HeadingEnd _ => out (nl ^ nl)
            | ParagraphStart => ()
            | ParagraphEnd => out (nl ^ nl)
            | CodeBlock {info, text, ...} =>
                let
                  val fenceCh =
                    if #fence opts = MdConfig.Backtick andalso CharVector.exists (fn c => c = #"`") info then #"~"
                    else if #fence opts = MdConfig.Tilde then #"~"
                    else #"`"
                  val runLen = Int.max (3, MdEmit.maxRun (text, fenceCh) + 1)
                  val fStr = CharVector.tabulate (runLen, fn _ => fenceCh)
                  val body =
                    if String.size text > 0 andalso String.sub (text, String.size text - 1) = #"\n" then
                      String.substring (text, 0, String.size text - 1)
                    else text
                in
                  if text = "" then out (fStr ^ info ^ nl ^ fStr ^ nl ^ nl)
                  else out (fStr ^ info ^ nl ^ body ^ nl ^ fStr ^ nl ^ nl)
                end
            | MathBlock tex => out ("$$" ^ nl ^ tex ^ nl ^ "$$" ^ nl ^ nl)
            | HtmlBlock h => out (h ^ nl ^ nl)
            | QuoteStart => out "> "
            | QuoteEnd => out nl
            | AlertStart k =>
                out ("> [!" ^ Ascii.toUpper (#1 (MdHtml.alertSlug k)) ^ "]" ^ nl)
            | AlertEnd _ => out nl
            | ListStart {ordered, start, tight} => #listStack w := (ordered, ref start, tight) :: !(#listStack w)
            | ListEnd => (case !(#listStack w) of _ :: rest => (#listStack w := rest; out nl) | [] => ())
            | ListItemStart {checked} =>
                let
                  val mk =
                    case !(#listStack w) of
                      (true, nRef, _) :: _ => let val k = !nRef in nRef := k + 1; Int.toString k ^ ". " end
                    | _ => "- "
                  val chk = case checked of SOME true => "[x] " | SOME false => "[ ] " | NONE => ""
                in out (mk ^ chk) end
            | ListItemEnd => out nl
            | TableStart aligns =>
                (#inTable w := true;
                 #tableAligns w := Vector.fromList aligns)
            | TableEnd => (#inTable w := false; out nl)
            | TableHeadStart => (#tableCol w := 0; out "| ")
            | TableHeadEnd =>
                let
                  val aligns = !(#tableAligns w)
                  val cols = Vector.length aligns
                  val seps =
                    if cols = 0 then ["---"]
                    else List.tabulate (cols, fn i => mdAlignSep (Vector.sub (aligns, i)))
                in
                  out (" |" ^ nl ^ "| " ^ String.concatWith " | " seps ^ " |" ^ nl)
                end
            | TableRowStart => (#tableCol w := 0; out "| ")
            | TableRowEnd => out (" |" ^ nl)
            | TableCellStart =>
                (if !(#tableCol w) > 0 then out " | " else ())
            | TableCellEnd => (#tableCol w := !(#tableCol w) + 1)
            | Rule => out ("---" ^ nl ^ nl)
            | LinkDef {label, destination, title} =>
                out ("[" ^ label ^ "]: " ^ MdEmit.formatDestination destination
                     ^ (case title of SOME t => MdEmit.formatTitle t | NONE => "") ^ nl)
            | FootnoteStart lbl => out ("[^" ^ lbl ^ "]: ")
            | FootnoteEnd => out (nl ^ nl)
            | Text t => out (MdEmit.escapeInlineText (!(#inTable w), false, t))
            | Code c => out (MdEmit.formatCodeSpan (!(#inTable w), c))
            | EmphasisStart => out "*"
            | EmphasisEnd => out "*"
            | StrongStart => out "**"
            | StrongEnd => out "**"
            | StrikeStart => out "~~"
            | StrikeEnd => out "~~"
            | LinkStart {destination, title, ...} =>
                (#linkStack w := (destination, title) :: !(#linkStack w);
                 out "[")
            | LinkEnd =>
                (case !(#linkStack w) of
                   (dest, titleOpt) :: rest =>
                     (#linkStack w := rest;
                      out ("](" ^ MdEmit.formatDestination dest
                           ^ (case titleOpt of SOME t => MdEmit.formatTitle t | NONE => "") ^ ")"))
                 | [] => out "]")
            | ImageStart {source, title, ...} =>
                (#linkStack w := (source, title) :: !(#linkStack w);
                 out "![")
            | ImageEnd =>
                (case !(#linkStack w) of
                   (src, titleOpt) :: rest =>
                     (#linkStack w := rest;
                      out ("](" ^ MdEmit.formatDestination src
                           ^ (case titleOpt of SOME t => MdEmit.formatTitle t | NONE => "") ^ ")"))
                 | [] => out "]")
            | InlineHtml h => out h
            | InlineMath tex => out ("$" ^ tex ^ "$")
            | FootnoteRef lbl => out ("[^" ^ lbl ^ "]")
            | SoftBreak => out (if !(#inTable w) then " " else nl)
            | HardBreak => out (if !(#inTable w) then "<br />" else "\\" ^ nl)
          end
    end

  fun finishWriter (_ : writer) : unit = ()
end
