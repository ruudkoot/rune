(* Context-safe CommonMark / GFM Markdown serializer (M5).

   Escapes line-leading block triggers (#, >, -, +, *, 1., ---, fenced code),
   selects dynamic backtick counts for code spans and fenced code blocks,
   wraps URLs containing spaces or unbalanced parens in <...>, escapes pipes
   inside GFM table cells, and emits aligned tables & YAML/TOML/JSON frontmatter. *)

structure MdEmit =
struct
  fun maxRun (s : string, ch : char) : int =
    let
      val n = String.size s
      fun go (i, cur, best) =
        if i >= n then Int.max (cur, best)
        else if String.sub (s, i) = ch then go (i + 1, cur + 1, best)
        else go (i + 1, 0, Int.max (cur, best))
    in
      go (0, 0, 0)
    end

  fun escapeInlineText (inTable : bool, atLineStart : bool, s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new (n + 8)
      fun esc c = (CharBuf.pushChar (buf, #"\\"); CharBuf.pushChar (buf, c))
      fun go (i, bol) =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (s, i) in
            if c = #"\\" orelse c = #"*" orelse c = #"_" orelse c = #"`"
               orelse c = #"[" orelse c = #"]" orelse c = #"<" orelse c = #"~"
               orelse c = #"&" then
              (esc c; go (i + 1, false))
            else if c = #"|" andalso inTable then
              (esc #"|"; go (i + 1, false))
            else if bol andalso (c = #" " orelse c = #"\t") then
              (CharBuf.pushChar (buf, c); go (i + 1, true))
            else if bol andalso (c = #"#" orelse c = #">" orelse c = #"-" orelse c = #"+" orelse c = #"=") then
              (esc c; go (i + 1, false))
            else if (c = #"." orelse c = #")") andalso i > 0 andalso Char.isDigit (String.sub (s, i - 1)) then
              (esc c; go (i + 1, false))
            else if c = #"\n" then
              (CharBuf.pushChar (buf, #"\n"); go (i + 1, true))
            else
              (CharBuf.pushChar (buf, c); go (i + 1, false))
          end
    in
      go (0, atLineStart)
    end

  fun formatCodeSpan (inTable : bool, code : string) : string =
    let
      val body = if inTable then String.translate (fn #"|" => "\\|" | c => String.str c) code else code
      val maxBt = maxRun (body, #"`")
      val delim = CharVector.tabulate (maxBt + 1, fn _ => #"`")
      val m = String.size body
      val needPad =
        m > 0 andalso (String.sub (body, 0) = #"`" orelse String.sub (body, m - 1) = #"`"
                       orelse (String.sub (body, 0) = #" " andalso String.sub (body, m - 1) = #" "
                               andalso not (CharVector.all (fn c => c = #" ") body)))
    in
      if needPad then delim ^ " " ^ body ^ " " ^ delim
      else delim ^ body ^ delim
    end

  fun formatDestination (dest : string) : string =
    let
      val n = String.size dest
      val needsAngle =
        n = 0
        orelse CharVector.exists (fn c =>
          MdUnicode.isAsciiWhite c orelse Char.ord c < 32 orelse Char.ord c = 127
          orelse c = #"(" orelse c = #")" orelse c = #"<" orelse c = #">" orelse c = #"\\") dest
    in
      if needsAngle then
        "<" ^ String.translate (fn #"<" => "\\<" | #">" => "\\>" | #"\\" => "\\\\" | #"\n" => "%0A" | #"\r" => "%0D" | c => String.str c) dest ^ ">"
      else dest
    end

  fun formatTitle (t : string) : string =
    " \"" ^ String.translate (fn #"\"" => "\\\"" | #"\\" => "\\\\" | c => String.str c) t ^ "\""

  fun encodeInlines (opts : MdConfig.emit_config, inTable : bool) (xs : MdAst.inline list) : string =
    let
      val emChar = case #emphasis opts of MdConfig.EmAsterisk => "*" | MdConfig.EmUnderscore => "_"
      val strongDelim = emChar ^ emChar
      val buf = CharBuf.new 64
      fun isEmOrStrong (MdAst.Emphasis _) = true
        | isEmOrStrong (MdAst.Strong _) = true
        | isEmOrStrong _ = false
      fun isCode (MdAst.Code _) = true | isCode _ = false
      fun isStrike (MdAst.Strikethrough _) = true | isStrike _ = false

      fun go ([], _, _) = ()
        | go (inl :: rest, bol, prevOpt) =
            (case inl of
               MdAst.Text {text, ...} =>
                 CharBuf.pushString (buf, escapeInlineText (inTable, bol, text))
             | MdAst.Code {text, ...} =>
                 if (case prevOpt of SOME p => isCode p | NONE => false) then
                   CharBuf.pushString (buf, "<code>" ^ MdHtml.escapeHtml text ^ "</code>")
                 else
                   CharBuf.pushString (buf, formatCodeSpan (inTable, text))
             | MdAst.Emphasis {children, ...} =>
                 if (case prevOpt of SOME p => isEmOrStrong p | NONE => false) then
                   CharBuf.pushString (buf, "<em>" ^ encodeInlines (opts, inTable) children ^ "</em>")
                 else
                   (CharBuf.pushString (buf, emChar);
                    CharBuf.pushString (buf, encodeInlines (opts, inTable) children);
                    CharBuf.pushString (buf, emChar))
             | MdAst.Strong {children, ...} =>
                 if (case prevOpt of SOME p => isEmOrStrong p | NONE => false) then
                   CharBuf.pushString (buf, "<strong>" ^ encodeInlines (opts, inTable) children ^ "</strong>")
                 else
                   (CharBuf.pushString (buf, strongDelim);
                    CharBuf.pushString (buf, encodeInlines (opts, inTable) children);
                    CharBuf.pushString (buf, strongDelim))
             | MdAst.Strikethrough {children, ...} =>
                 if (case prevOpt of SOME p => isStrike p | NONE => false) then
                   CharBuf.pushString (buf, "<del>" ^ encodeInlines (opts, inTable) children ^ "</del>")
                 else
                   (CharBuf.pushString (buf, "~~");
                    CharBuf.pushString (buf, encodeInlines (opts, inTable) children);
                    CharBuf.pushString (buf, "~~"))
             | MdAst.Link {destination, title, autolink, children, ...} =>
                 if autolink andalso not (Option.isSome title)
                    andalso MdAst.plainText children = destination
                    andalso String.isSubstring ":" destination
                    andalso not (CharVector.exists (fn c => MdUnicode.isAsciiWhite c orelse c = #"<" orelse c = #">") destination) then
                   (CharBuf.pushChar (buf, #"<");
                    CharBuf.pushString (buf, destination);
                    CharBuf.pushChar (buf, #">"))
                 else
                   (CharBuf.pushChar (buf, #"[");
                    CharBuf.pushString (buf, encodeInlines (opts, inTable) children);
                    CharBuf.pushString (buf, "](");
                    CharBuf.pushString (buf, formatDestination destination);
                    (case title of SOME t => CharBuf.pushString (buf, formatTitle t) | NONE => ());
                    CharBuf.pushChar (buf, #")"))
             | MdAst.Image {source, title, alt, ...} =>
                 (CharBuf.pushString (buf, "![");
                  CharBuf.pushString (buf, encodeInlines (opts, inTable) alt);
                  CharBuf.pushString (buf, "](");
                  CharBuf.pushString (buf, formatDestination source);
                  (case title of SOME t => CharBuf.pushString (buf, formatTitle t) | NONE => ());
                  CharBuf.pushChar (buf, #")"))
             | MdAst.InlineHtml {html, ...} => CharBuf.pushString (buf, html)
             | MdAst.InlineMath {tex, ...} =>
                 (CharBuf.pushChar (buf, #"$"); CharBuf.pushString (buf, tex); CharBuf.pushChar (buf, #"$"))
             | MdAst.FootnoteRef {label, ...} =>
                 (CharBuf.pushString (buf, "[^"); CharBuf.pushString (buf, label); CharBuf.pushChar (buf, #"]"))
             | MdAst.SoftBreak _ =>
                 CharBuf.pushString (buf, if inTable then " " else #lineEnding opts)
             | MdAst.HardBreak _ =>
                 CharBuf.pushString (buf, if inTable then "<br />" else "\\" ^ #lineEnding opts);
             let val nextBol = case inl of MdAst.SoftBreak _ => true | MdAst.HardBreak _ => true | _ => false in
               go (rest, nextBol, SOME inl)
             end)
      val () = go (xs, true, NONE)
    in
      CharBuf.toString buf
    end

  fun prefixLines (prefix : string, nl : string, text : string) : string =
    let
      val ls = String.fields (fn c => c = #"\n") (String.translate (fn #"\r" => "" | c => String.str c) text)
      val cleanLs =
        case List.rev ls of
          "" :: revRest => List.rev revRest
        | _ => ls
    in
      String.concatWith nl (List.map (fn l => if l = "" then Ascii.trimRightWith (fn c => c = #" ") prefix else prefix ^ l) cleanLs)
    end

  fun encodeBlock (opts : MdConfig.emit_config) (b : MdAst.block) : string =
    let
      val nl = #lineEnding opts
      val bulletStr =
        case #bullet opts of
          MdConfig.Dash => "- "
        | MdConfig.Asterisk => "* "
        | MdConfig.Plus => "+ "
      val fenceCh = case #fence opts of MdConfig.Backtick => #"`" | MdConfig.Tilde => #"~"
    in
      case b of
        MdAst.Heading {level, id, style, children, ...} =>
          let
            val body = encodeInlines (opts, false) children
            val idPart = case id of SOME i => " {#" ^ i ^ "}" | NONE => ""
            val full = body ^ idPart
          in
            case (#headingStyle opts, style, level) of
              (MdConfig.Setext, _, 1) => full ^ nl ^ CharVector.tabulate (Int.max (3, DisplayWidth.columns full), fn _ => #"=")
            | (MdConfig.Setext, _, 2) => full ^ nl ^ CharVector.tabulate (Int.max (3, DisplayWidth.columns full), fn _ => #"-")
            | _ => CharVector.tabulate (level, fn _ => #"#") ^ " " ^ full
          end
      | MdAst.Paragraph {children, ...} => encodeInlines (opts, false) children
      | MdAst.CodeBlock {info, text, ...} =>
          let
            val chosenCh =
              if fenceCh = #"`" andalso CharVector.exists (fn c => c = #"`") info then #"~" else fenceCh
            val runLen = Int.max (3, maxRun (text, chosenCh) + 1)
            val fStr = CharVector.tabulate (runLen, fn _ => chosenCh)
            val body =
              if String.size text > 0 andalso String.sub (text, String.size text - 1) = #"\n" then
                String.substring (text, 0, String.size text - 1)
              else text
          in
            if text = "" then fStr ^ info ^ nl ^ fStr
            else fStr ^ info ^ nl ^ body ^ nl ^ fStr
          end
      | MdAst.MathBlock {tex, ...} => "$$" ^ nl ^ tex ^ nl ^ "$$"
      | MdAst.HtmlBlock {html, ...} => html
      | MdAst.Quote {blocks, ...} =>
          let val inner = encodeBlocks opts blocks in
            if inner = "" then ">" else prefixLines ("> ", nl, inner)
          end
      | MdAst.Alert {kind, blocks, ...} =>
          let
            val tag =
              case kind of
                MdAst.AlertNote => "[!NOTE]"
              | MdAst.AlertTip => "[!TIP]"
              | MdAst.AlertImportant => "[!IMPORTANT]"
              | MdAst.AlertWarning => "[!WARNING]"
              | MdAst.AlertCaution => "[!CAUTION]"
            val inner = encodeBlocks opts blocks
          in
            "> " ^ tag ^ (if inner = "" then "" else nl ^ prefixLines ("> ", nl, inner))
          end
      | MdAst.List {ordered, start, tight, items, ...} =>
          let
            val sep = if tight then nl else nl ^ nl
            fun renderItem (idx, {checked, blocks = bs, ...} : MdAst.list_item) =
              let
                val mk = if ordered then Int.toString (start + idx) ^ ". " else bulletStr
                val chkStr = case checked of NONE => "" | SOME true => "[x] " | SOME false => "[ ] "
                val pad = CharVector.tabulate (String.size mk, fn _ => #" ")
              in
                case bs of
                  [] => Ascii.trimRightWith (fn c => c = #" ") (mk ^ chkStr)
                | b0 :: more =>
                    let
                      val firstTxt = chkStr ^ encodeBlock opts b0
                      val firstLines = String.fields (fn c => c = #"\n") (String.translate (fn #"\r" => "" | c => String.str c) firstTxt)
                      val headStr =
                        case firstLines of
                          [] => mk
                        | h :: ts =>
                            String.concatWith nl ((mk ^ h) :: List.map (fn t => if t = "" then "" else pad ^ t) ts)
                      val tailStr =
                        if List.null more then ""
                        else
                          let val restTxt = encodeBlocks opts more in
                            (if tight then nl else nl ^ nl) ^ prefixLines (pad, nl, restTxt)
                          end
                    in
                      headStr ^ tailStr
                    end
              end
            fun mapIdx (_, []) = []
              | mapIdx (i, x :: xs) = renderItem (i, x) :: mapIdx (i + 1, xs)
          in
            String.concatWith sep (mapIdx (0, items))
          end
      | MdAst.Table {align, header, rows, ...} =>
          let
            val hdrStrs = List.map (encodeInlines (opts, true)) header
            val rowStrs = List.map (List.map (encodeInlines (opts, true))) rows
            val cols = List.length align
            val widthArr = Array.array (cols, 3)
            val () =
              if #alignTables opts then
                let
                  fun updateRow r =
                    let
                      fun go (_, []) = ()
                        | go (c, cell :: cs) =
                            if c >= cols then ()
                            else
                              let val w = DisplayWidth.columns cell in
                                if w > Array.sub (widthArr, c) then Array.update (widthArr, c, w) else ();
                                go (c + 1, cs)
                              end
                    in go (0, r) end
                in
                  updateRow hdrStrs;
                  List.app updateRow rowStrs
                end
              else ()
            val widths = List.tabulate (cols, fn c => Array.sub (widthArr, c))
            fun padCell (s, w) =
              let val dw = DisplayWidth.columns s in
                if dw < w then s ^ CharVector.tabulate (w - dw, fn _ => #" ") else s
              end
            fun fmtRow r =
              let
                fun cells (_, []) = []
                  | cells ([], ws) = List.map (fn w => padCell ("", w)) ws
                  | cells (x :: xs, w :: ws) = padCell (x, w) :: cells (xs, ws)
              in
                "| " ^ String.concatWith " | " (cells (r, widths)) ^ " |"
              end
            fun fmtDelim (a, w) =
              let val w' = Int.max (3, w) in
                case a of
                  MdAst.AlignDefault => CharVector.tabulate (w', fn _ => #"-")
                | MdAst.AlignLeft => ":" ^ CharVector.tabulate (w' - 1, fn _ => #"-")
                | MdAst.AlignRight => CharVector.tabulate (w' - 1, fn _ => #"-") ^ ":"
                | MdAst.AlignCenter => ":" ^ CharVector.tabulate (Int.max (1, w' - 2), fn _ => #"-") ^ ":"
              end
            val delimLine = "| " ^ String.concatWith " | " (ListPair.map fmtDelim (align, widths)) ^ " |"
          in
            String.concatWith nl (fmtRow hdrStrs :: delimLine :: List.map fmtRow rowStrs)
          end
      | MdAst.DefList {entries, ...} =>
          String.concatWith (nl ^ nl) (List.map (fn e =>
            encodeInlines (opts, false) (#term e) ^ nl
            ^ String.concatWith nl (List.map (fn dbs => ": " ^ encodeBlocks opts dbs) (#definitions e))) entries)
      | MdAst.Rule _ => "---"
    end

  and encodeBlocks (opts : MdConfig.emit_config) (bs : MdAst.block list) : string =
    let
      val altBullet =
        case #bullet opts of
          MdConfig.Dash => MdConfig.Asterisk
        | MdConfig.Asterisk => MdConfig.Dash
        | MdConfig.Plus => MdConfig.Dash
      fun withBullet b ({width, headingStyle, fence, emphasis, alignTables, lineEnding, ...} : MdConfig.emit_config) : MdConfig.emit_config =
        {width = width, headingStyle = headingStyle, bullet = b, fence = fence,
         emphasis = emphasis, alignTables = alignTables, lineEnding = lineEnding}
      fun go ([], _, acc) = List.rev acc
        | go (b :: rest, prevListState, acc) =
            case b of
              MdAst.List {ordered = false, ...} =>
                let
                  val useAlt = (prevListState = 1)
                  val curOpts = if useAlt then withBullet altBullet opts else opts
                  val nextState = if useAlt then 2 else 1
                in
                  go (rest, nextState, encodeBlock curOpts b :: acc)
                end
            | MdAst.List {ordered = true, ...} =>
                let
                  val txt = encodeBlock opts b
                  val sepComment = if prevListState = 3 then "<!-- -->" ^ #lineEnding opts ^ #lineEnding opts else ""
                in
                  go (rest, 3, (sepComment ^ txt) :: acc)
                end
            | _ => go (rest, 0, encodeBlock opts b :: acc)
    in
      String.concatWith (#lineEnding opts ^ #lineEnding opts) (go (bs, 0, []))
    end

  fun encodeFrontmatter (nl : string, {kind, raw, ...} : MdAst.frontmatter) : string =
    let
      val bodyNl = if String.size raw > 0 andalso String.sub (raw, String.size raw - 1) = #"\n" then raw else raw ^ nl
    in
      case kind of
        MdAst.FmYaml => "---" ^ nl ^ bodyNl ^ "---" ^ nl
      | MdAst.FmToml => "+++" ^ nl ^ bodyNl ^ "+++" ^ nl
      | MdAst.FmJson => bodyNl
    end

  fun encodeDocument (opts : MdConfig.emit_config) (doc : MdAst.document) : string =
    let
      val nl = #lineEnding opts
      val parts = ref ([] : string list)
      val () =
        case #frontmatter doc of
          SOME fm => parts := encodeFrontmatter (nl, fm) :: !parts
        | NONE => ()
      val body = encodeBlocks opts (#blocks doc)
      val () = if body <> "" then parts := (body ^ nl) :: !parts else ()
      val () =
        if not (List.null (#footnotes doc)) then
          let
            val fnStr =
              String.concatWith (nl ^ nl) (List.map (fn f =>
                "[^" ^ #label f ^ "]: " ^ encodeBlocks opts (#blocks f)) (#footnotes doc))
          in
            parts := (fnStr ^ nl) :: !parts
          end
        else ()
    in
      String.concatWith nl (List.rev (!parts))
    end
end
