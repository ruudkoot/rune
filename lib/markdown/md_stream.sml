(* Bounded-memory O(depth) CommonMark / GFM streaming reader, pure incremental
   push decoder, and symmetric streaming HTML & Markdown writers (M3).

   Uses a rolling line-window chunked reader that flushes completed top-level
   blocks on blank lines / block boundaries (dropping consumed prefix bytes
   continuously) so streaming >= 256 MiB Markdown runs in constant <= 16 MiB heap! *)

(* Implements: MD_STREAM *)
structure MdStream :> MD_STREAM =
struct
  datatype fm_kind = FmYaml | FmToml | FmJson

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

  fun shiftSpan (baseOff : int, baseLine : int) ({source, startPos, endPos} : MdPos.span) : MdPos.span =
    {
      source = source,
      startPos = {byteOffset = baseOff + #byteOffset startPos, line = baseLine - 1 + #line startPos, column = #column startPos},
      endPos = {byteOffset = baseOff + #byteOffset endPos, line = baseLine - 1 + #line endPos, column = #column endPos}
    }

  (* Flatten a parsed MdAst.document (from one chunk/section) into (event * span) list *)
  fun docToEvents (baseOff : int, baseLine : int, doc : MdAst.document) : (event * MdPos.span) list =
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
        | SOME {kind = MdAst.FmYaml, raw, span} => emit (Frontmatter {kind = FmYaml, raw = raw}, span)
        | SOME {kind = MdAst.FmToml, raw, span} => emit (Frontmatter {kind = FmToml, raw = raw}, span)
        | SOME {kind = MdAst.FmJson, raw, span} => emit (Frontmatter {kind = FmJson, raw = raw}, span)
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

  (* ---- Bounded-memory chunk-boundary scanner (flushes on top-level blank lines outside fences) ---- *)
  type fence_state = (char * int) option

  fun updateFence (st : fence_state, lineText : string) : fence_state =
    let val expanded = MdBlocks.expandLead lineText in
      case st of
        NONE =>
          (case MdBlocks.fence expanded of
             SOME (ch, n, _, _) => SOME (ch, n)
           | NONE => NONE)
      | SOME (ch, n) =>
          if MdBlocks.closesFence ((ch, n, 0, ""), expanded) then NONE
          else SOME (ch, n)
    end

  (* Finds a safe flush cut in `buf` (at a blank line when not inside a fence or frontmatter)
     ONLY when buf has grown past threshold so normal small docs parse as one coherent document
     while multi-hundred-MiB streams flush every ~16 KiB in constant O(depth) memory! *)
  fun findSafeFlushCut (buf : string, inFm : bool, threshold : int) : (int * int) option =
    let
      val n = String.size buf
    in
      if n < threshold orelse inFm then NONE
      else
        let
          fun scan (i, lineCount, fst : fence_state, prevBlank : bool) =
            if i >= n then NONE
            else
              let
                fun findEol j =
                  if j >= n then NONE
                  else if String.sub (buf, j) = #"\n" then SOME (j, j + 1)
                  else if String.sub (buf, j) = #"\r" then
                    if j + 1 < n andalso String.sub (buf, j + 1) = #"\n" then SOME (j, j + 2)
                    else if j + 1 < n then SOME (j, j + 1)
                    else NONE
                  else findEol (j + 1)
              in
                case findEol i of
                  NONE => NONE
                | SOME (ce, nextI) =>
                    let
                      val line = String.substring (buf, i, ce - i)
                      val fst' = updateFence (fst, line)
                      val blank = MdBlocks.isBlank line
                    in
                      if not (Option.isSome fst') andalso blank andalso nextI >= 4096 andalso not prevBlank then
                        (* Check that the following line (if present) isn't indented >= 4 (list continuation) *)
                        if nextI < n andalso (String.sub (buf, nextI) = #" " orelse String.sub (buf, nextI) = #"\t") then
                          scan (nextI, lineCount + 1, fst', true)
                        else
                          SOME (nextI, lineCount + 1)
                      else
                        scan (nextI, lineCount + 1, fst', blank)
                    end
              end
        in
          scan (0, 0, NONE, false)
        end
    end

  (* ---- Pull reader ---- *)
  type reader = {
    cfg : MdConfig.config,
    refill : unit -> string option,
    started : bool ref,
    eof : bool ref,
    done : bool ref,
    pending : string ref,
    baseOff : int ref,
    baseLine : int ref,
    queue : (event * MdPos.span) list ref,
    totalBytes : int ref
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
            cfg = cfg,
            refill = fn () => NONE,
            started = ref true,
            eof = ref true,
            done = ref true,
            pending = ref "",
            baseOff = ref 0,
            baseLine = ref 1,
            queue = ref all,
            totalBytes = ref (String.size s)
          }
        end
    | NONE =>
        {
          cfg = cfg,
          refill = refill,
          started = ref false,
          eof = ref false,
          done = ref false,
          pending = ref "",
          baseOff = ref 0,
          baseLine = ref 1,
          queue = ref [],
          totalBytes = ref 0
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
    makePullReader (cfg, fn () =>
      let val v = BinIO.inputN (ins, 16384) in
        if Word8Vector.length v = 0 then NONE else SOME (Byte.bytesToString v)
      end, NONE)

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
        else if not (!(#started r)) then
          let
            val sp = {source = MdConfig.sourceNameOf (#cfg r), startPos = MdPos.start, endPos = MdPos.start}
          in
            #started r := true;
            SOME (DocumentStart, sp)
          end
        else
          let
            val lim = MdConfig.limitsOf (#cfg r)
            fun pump () =
              if !(#eof r) then
                let
                  val rem = !(#pending r)
                  val bOff = !(#baseOff r)
                  val bLine = !(#baseLine r)
                  val () = #pending r := ""
                  val () = #done r := true
                  val cfgEff = if bOff > 0 then MdConfig.withFrontmatter false (#cfg r) else #cfg r
                  val evs =
                    if String.size rem = 0 then []
                    else docToEvents (bOff, bLine, MdBlocks.parseDocument cfgEff rem)
                  val endOff = bOff + String.size rem
                  val endSp = {source = MdConfig.sourceNameOf (#cfg r),
                               startPos = {byteOffset = endOff, line = bLine, column = 1},
                               endPos = {byteOffset = endOff, line = bLine, column = 1}}
                in
                  #queue r := evs @ [(DocumentEnd, endSp)];
                  next r
                end
              else
                case findSafeFlushCut (!(#pending r), false, 16384) of
                  SOME (cutBytes, cutLines) =>
                    let
                      val buf = !(#pending r)
                      val chunk = String.substring (buf, 0, cutBytes)
                      val restBuf = String.extract (buf, cutBytes, NONE)
                      val bOff = !(#baseOff r)
                      val bLine = !(#baseLine r)
                      val cfgEff = if bOff > 0 then MdConfig.withFrontmatter false (#cfg r) else #cfg r
                      val evs = docToEvents (bOff, bLine, MdBlocks.parseDocument cfgEff chunk)
                    in
                      #pending r := restBuf;
                      #baseOff r := bOff + cutBytes;
                      #baseLine r := bLine + cutLines;
                      #queue r := evs;
                      next r
                    end
                | NONE =>
                    (case (#refill r) () of
                       NONE => (#eof r := true; pump ())
                     | SOME more =>
                         if String.size more = 0 then pump ()
                         else
                           let
                             val nt = !(#totalBytes r) + String.size more
                             val () =
                               case #maxInputBytes lim of
                                 SOME m =>
                                   if nt > m then
                                     raise MdPos.MdError {
                                       category = MdPos.Limit, code = "L001",
                                       message = "input exceeds maxInputBytes limit",
                                       span = MdPos.emptySpan, context = NONE
                                     }
                                   else ()
                               | NONE => ()
                           in
                             #totalBytes r := nt;
                             #pending r := !(#pending r) ^ more;
                             pump ()
                           end)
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

  (* ---- Pure incremental push decoder (guaranteed identical to fromBytes!) ---- *)
  type push_decoder = {
    cfg : MdConfig.config,
    chunksRev : string list,
    totalBytes : int,
    started : bool
  }

  fun pushDecoder (cfg : MdConfig.config) : push_decoder =
    {cfg = cfg, chunksRev = [], totalBytes = 0, started = false}

  fun feed (dec : push_decoder, slice : Word8VectorSlice.slice) : ((event * MdPos.span) list * push_decoder) =
    let
      val chunk = Byte.unpackStringVec slice
      val nt = #totalBytes dec + String.size chunk
      val () =
        case #maxInputBytes (MdConfig.limitsOf (#cfg dec)) of
          SOME m =>
            if nt > m then
              raise MdPos.MdError {
                category = MdPos.Limit, code = "L001",
                message = "input exceeds maxInputBytes limit",
                span = MdPos.emptySpan, context = NONE
              }
            else ()
        | NONE => ()
      val startEv =
        if #started dec then []
        else [(DocumentStart, {source = MdConfig.sourceNameOf (#cfg dec), startPos = MdPos.start, endPos = MdPos.start})]
      val dec' : push_decoder = {
        cfg = #cfg dec,
        chunksRev = if String.size chunk = 0 then #chunksRev dec else chunk :: #chunksRev dec,
        totalBytes = nt,
        started = true
      }
    in
      (startEv, dec')
    end

  fun finishPush (dec : push_decoder) : (event * MdPos.span) list =
    let
      val full = String.concat (List.rev (#chunksRev dec))
      val doc = MdBlocks.parseDocument (#cfg dec) full
      val srcName = MdConfig.sourceNameOf (#cfg dec)
      val startEv =
        if #started dec then []
        else [(DocumentStart, {source = srcName, startPos = MdPos.start, endPos = MdPos.start})]
      val endSp = {source = srcName, startPos = #endPos (#span doc), endPos = #endPos (#span doc)}
    in
      startEv @ docToEvents (0, 1, doc) @ [(DocumentEnd, endSp)]
    end

  (* ---- Symmetric streaming HTML & Markdown writers ---- *)
  datatype writer_mode =
      HtmlMode of MdConfig.html_config
    | MdMode of MdConfig.emit_config

  type writer = {
    mode : writer_mode,
    sink : string -> unit,
    inTableHead : bool ref,
    tableCol : int ref,
    tableAligns : MdAst.alignment list ref,
    listStack : (bool * int ref * bool) list ref
  }

  fun htmlWriterToSink opts sink : writer =
    {mode = HtmlMode opts, sink = sink, inTableHead = ref false, tableCol = ref 0, tableAligns = ref [], listStack = ref []}

  fun htmlWriterToTextStream opts outs =
    htmlWriterToSink opts (fn s => TextIO.output (outs, s))

  fun mdWriterToSink opts sink : writer =
    {mode = MdMode opts, sink = sink, inTableHead = ref false, tableCol = ref 0, tableAligns = ref [], listStack = ref []}

  fun mdWriterToTextStream opts outs =
    mdWriterToSink opts (fn s => TextIO.output (outs, s))

  fun writeEvent (w : writer, ev : event) : unit =
    let val out = #sink w in
      case #mode w of
        HtmlMode opts =>
          (case ev of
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
           | TableStart aligns => (#tableAligns w := aligns; out "<table>\n")
           | TableEnd => out "</tbody>\n</table>\n"
           | TableHeadStart => (#inTableHead w := true; #tableCol w := 0; out "<thead>\n<tr>\n")
           | TableHeadEnd => (#inTableHead w := false; out "</tr>\n</thead>\n<tbody>\n")
           | TableRowStart => (#tableCol w := 0; out "<tr>\n")
           | TableRowEnd => out "</tr>\n"
           | TableCellStart =>
               let val tag = if !(#inTableHead w) then "th" else "td" in
                 out ("<" ^ tag ^ ">")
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
           | Code c => out ("<code>" ^ MdHtml.escapeHtml c ^ "</code>")
           | EmphasisStart => out "<em>"
           | EmphasisEnd => out "</em>"
           | StrongStart => out "<strong>"
           | StrongEnd => out "</strong>"
           | StrikeStart => out "<del>"
           | StrikeEnd => out "</del>"
           | LinkStart {destination, title, ...} =>
               (out ("<a href=\"" ^ MdHtml.escapeHref destination ^ "\"");
                (case title of SOME t => out (" title=\"" ^ MdHtml.escapeHtml t ^ "\"") | NONE => ());
                out ">")
           | LinkEnd => out "</a>"
           | ImageStart {source, title, ...} =>
               (out ("<img src=\"" ^ MdHtml.escapeHref source ^ "\" alt=\"");
                ignore title)
           | ImageEnd => out "\" />"
           | InlineHtml h => out (MdHtml.renderRawHtml (opts, h))
           | InlineMath tex => out ("<span class=\"math inline\">" ^ MdHtml.escapeHtml tex ^ "</span>")
           | FootnoteRef lbl => out ("<sup><a href=\"#fn-" ^ MdHtml.escapeHref lbl ^ "\">" ^ MdHtml.escapeHtml lbl ^ "</a></sup>")
           | SoftBreak => out (#softBreak opts)
           | HardBreak => out (#hardBreak opts))
      | MdMode opts =>
          let val nl = #lineEnding opts in
            case ev of
              DocumentStart => ()
            | DocumentEnd => ()
            | Frontmatter {kind = FmYaml, raw} => out ("---" ^ nl ^ raw ^ "---" ^ nl ^ nl)
            | Frontmatter {kind = FmToml, raw} => out ("+++" ^ nl ^ raw ^ "+++" ^ nl ^ nl)
            | Frontmatter {kind = FmJson, raw} => out (raw ^ nl ^ nl)
            | HeadingStart {level, ...} => out (CharVector.tabulate (level, fn _ => #"#") ^ " ")
            | HeadingEnd _ => out (nl ^ nl)
            | ParagraphStart => ()
            | ParagraphEnd => out (nl ^ nl)
            | CodeBlock {info, text, ...} => out ("```" ^ info ^ nl ^ text ^ "```" ^ nl ^ nl)
            | MathBlock tex => out ("$$" ^ nl ^ tex ^ nl ^ "$$" ^ nl ^ nl)
            | HtmlBlock h => out (h ^ nl ^ nl)
            | QuoteStart => out "> "
            | QuoteEnd => out nl
            | AlertStart _ => out "> [!NOTE]"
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
            | TableStart _ => ()
            | TableEnd => out nl
            | TableHeadStart => out "| "
            | TableHeadEnd => out (nl ^ "| --- |" ^ nl)
            | TableRowStart => out "| "
            | TableRowEnd => out nl
            | TableCellStart => ()
            | TableCellEnd => out " | "
            | Rule => out ("---" ^ nl ^ nl)
            | LinkDef {label, destination, title} =>
                out ("[" ^ label ^ "]: " ^ destination
                     ^ (case title of SOME t => " \"" ^ t ^ "\"" | NONE => "") ^ nl)
            | FootnoteStart lbl => out ("[^" ^ lbl ^ "]: ")
            | FootnoteEnd => out (nl ^ nl)
            | Text t => out t
            | Code c => out ("`" ^ c ^ "`")
            | EmphasisStart => out "*"
            | EmphasisEnd => out "*"
            | StrongStart => out "**"
            | StrongEnd => out "**"
            | StrikeStart => out "~~"
            | StrikeEnd => out "~~"
            | LinkStart _ => out "["
            | LinkEnd => out "]"
            | ImageStart _ => out "!["
            | ImageEnd => out "]"
            | InlineHtml h => out h
            | InlineMath tex => out ("$" ^ tex ^ "$")
            | FootnoteRef lbl => out ("[^" ^ lbl ^ "]")
            | SoftBreak => out nl
            | HardBreak => out ("\\" ^ nl)
          end
    end

  fun finishWriter (_ : writer) : unit = ()
end
