(* High-level CommonMark 0.31.2, GFM 0.29, and extension facade (M4 & M5). *)

(* Implements: MD *)
structure Md :> MD =
struct
  datatype role =
      Head of int
    | Mono
    | Italic
    | Bold
    | Strike
    | Anchor of string
    | Quoted
    | AlertRole of MdAst.alert_kind
    | Marker
    | TaskChecked
    | TaskUnchecked
    | Ruler
    | MathRole
    | FrontmatterRole

  fun ioErr (code, msg) =
    raise MdPos.MdError {
      category = MdPos.Io,
      code = code,
      message = msg,
      span = MdPos.emptySpan,
      context = NONE
    }

  val tmpSeq = ref 0

  fun writeAllFd (fd : Posix.IO.file_desc, bytes : Word8Vector.vector) : unit =
    let
      val len = Word8Vector.length bytes
      fun loop off =
        if off >= len then ()
        else
          let val wrote = Posix.IO.writeVec (fd, Word8VectorSlice.slice (bytes, off, NONE)) in
            if wrote <= 0 then ioErr ("IO02", "short write to file")
            else loop (off + wrote)
          end
    in
      loop 0
    end

  fun atomicWriteBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val seq = !tmpSeq
      val () = tmpSeq := seq + 1
      val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      val tmpPath = path ^ ".md.tmp." ^ Int.toString pid ^ "." ^ Int.toString seq
      val mode = Posix.FileSys.S.flags [
        Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr,
        Posix.FileSys.S.irgrp, Posix.FileSys.S.iroth
      ]
      val fd =
        Posix.FileSys.createf (
          tmpPath,
          Posix.FileSys.O_WRONLY,
          Posix.FileSys.O.flags [Posix.FileSys.O.trunc, Posix.FileSys.O.excl],
          mode
        )
        handle OS.SysErr (msg, _) => ioErr ("IO03", "cannot create temp file " ^ tmpPath ^ ": " ^ msg)
      fun cleanup () =
        (Posix.IO.close fd handle _ => ();
         OS.FileSys.remove tmpPath handle _ => ())
      val () =
        (writeAllFd (fd, bytes);
         Posix.IO.fsync fd;
         Posix.IO.close fd;
         OS.FileSys.rename {old = tmpPath, new = path})
        handle MdPos.MdError e => (cleanup (); raise MdPos.MdError e)
             | OS.SysErr (msg, _) => (cleanup (); ioErr ("IO04", "atomic write failed for " ^ path ^ ": " ^ msg))
             | ex => (cleanup (); raise ex)
    in
      ()
    end

  fun readFileBytes (path : string) : Word8Vector.vector =
    let
      val ins = BinIO.openIn path handle IO.Io {name, ...} => ioErr ("IO01", "cannot open file: " ^ name)
      val bytes = (BinIO.inputAll ins before BinIO.closeIn ins)
                  handle ex => (BinIO.closeIn ins handle _ => (); raise ex)
    in
      bytes
    end

  val parseWith = MdBlocks.parseDocument
  fun parse s = parseWith MdConfig.default s
  fun parseBytes cfg bytes = parseWith cfg (Byte.bytesToString bytes)

  fun parseFile cfg path =
    let
      val cfg' =
        case MdConfig.sourceNameOf cfg of
          SOME _ => cfg
        | NONE => MdConfig.withSourceName (SOME path) cfg
    in
      parseBytes cfg' (readFileBytes path)
    end

  val encodeWith = MdEmit.encodeDocument
  fun encode d = encodeWith MdConfig.defaultEmit d

  fun writeFile opts path d =
    atomicWriteBytes (path, Byte.stringToBytes (encodeWith opts d))

  val toHtmlWith = MdHtml.renderHtml
  val toHtmlWithMath = MdHtml.renderHtmlWithMath
  fun toHtml d = toHtmlWith MdConfig.gfmHtml d
  val toCommonMarkXml = MdHtml.toCommonMarkXml
  val toJson = MdHtml.toJson

  (* ---- lib/pretty syntax-annotated layout ---- *)
  structure P = Pretty

  fun words t = String.tokens MdUnicode.isAsciiWhite t

  fun inlineDoc (xs : MdAst.inline list) : role P.doc =
    let
      fun one inl =
        case inl of
          MdAst.Text {text, ...} =>
            let
              val leadSp = String.size text > 0 andalso MdUnicode.isAsciiWhite (String.sub (text, 0))
              val trailSp = String.size text > 0 andalso MdUnicode.isAsciiWhite (String.sub (text, String.size text - 1))
              val ws = words text
              fun sep [] = []
                | sep [w] = [P.text w]
                | sep (w :: rest) = P.text w :: P.group P.line :: sep rest
            in
              if List.null ws then (if leadSp then [P.group P.line] else [])
              else (if leadSp then [P.group P.line] else []) @ sep ws @ (if trailSp then [P.group P.line] else [])
            end
        | MdAst.Code {text, ...} => [P.annotate (Mono, P.text text)]
        | MdAst.Emphasis {children, ...} => [P.annotate (Italic, P.concat (List.concat (List.map one children)))]
        | MdAst.Strong {children, ...} => [P.annotate (Bold, P.concat (List.concat (List.map one children)))]
        | MdAst.Strikethrough {children, ...} => [P.annotate (Strike, P.concat (List.concat (List.map one children)))]
        | MdAst.Link {destination, children, ...} => [P.annotate (Anchor destination, P.concat (List.concat (List.map one children)))]
        | MdAst.Image {alt, ...} => List.concat (List.map one alt)
        | MdAst.InlineHtml _ => []
        | MdAst.InlineMath {tex, ...} => [P.annotate (MathRole, P.text ("$" ^ tex ^ "$"))]
        | MdAst.FootnoteRef {label, ...} => [P.annotate (Anchor ("#fn-" ^ label), P.text ("[" ^ label ^ "]"))]
        | MdAst.SoftBreak _ => [P.group P.line]
        | MdAst.HardBreak _ => [P.hardline]
    in
      P.concat (List.concat (List.map one xs))
    end

  fun sep _ [] = P.empty
    | sep between (d :: ds) = P.concat (d :: List.concat (List.map (fn x => between @ [x]) ds))

  fun blockDoc (b : MdAst.block) : role P.doc =
    case b of
      MdAst.Heading {level, children, ...} => P.annotate (Head level, inlineDoc children)
    | MdAst.Paragraph {children, ...} => inlineDoc children
    | MdAst.CodeBlock {text, ...} =>
        let
          val trimmed = Ascii.trimRightWith MdUnicode.isAsciiWhite text
          val ls = String.fields (fn c => c = #"\n") trimmed
        in
          P.annotate (Mono, sep [P.hardline] (List.map P.text ls))
        end
    | MdAst.MathBlock {tex, ...} =>
        let val ls = String.fields (fn c => c = #"\n") tex in
          P.annotate (MathRole, sep [P.hardline] (List.map P.text ls))
        end
    | MdAst.HtmlBlock {html, ...} =>
        (* Strip tags and unescape entities for clean terminal/REPL :doc display *)
        let
          val n = String.size html
          val buf = CharBuf.new n
          fun strip i =
            if i >= n then CharBuf.contents buf
            else if String.sub (html, i) = #"<" then
              let fun close j = if j >= n then j else if String.sub (html, j) = #">" then j + 1 else close (j + 1)
              in strip (close (i + 1)) end
            else (CharBuf.pushChar (buf, String.sub (html, i)); strip (i + 1))
          val text = MdUnicode.unescape (strip 0)
          val ls = List.filter (fn l => not (MdBlocks.isBlank l)) (String.fields (fn c => c = #"\n") text)
        in
          P.annotate (Mono, sep [P.hardline] (List.map P.text ls))
        end
    | MdAst.Quote {blocks, ...} =>
        P.annotate (Quoted, P.concat [P.text "| ", P.nest 2 (blocksDoc blocks)])
    | MdAst.Alert {kind, blocks, ...} =>
        let val (_, title) = MdHtml.alertSlug kind in
          P.annotate (AlertRole kind, P.concat [P.text ("[" ^ title ^ "] "), P.nest 2 (blocksDoc blocks)])
        end
    | MdAst.List {ordered, start, tight, items, ...} =>
        let
          fun marker i = if ordered then Int.toString (start + i) ^ ". " else "- "
          val w = List.foldl (fn (i, m) => Int.max (m, String.size (marker i))) 0 (List.tabulate (List.length items, fn i => i))
          fun renderItem (i, {checked, blocks = bs, ...} : MdAst.list_item) =
            let
              val chkDoc =
                case checked of
                  SOME true => [P.annotate (TaskChecked, P.text "[x] ")]
                | SOME false => [P.annotate (TaskUnchecked, P.text "[ ] ")]
                | NONE => []
              val extraW = if Option.isSome checked then 4 else 0
            in
              P.concat (P.annotate (Marker, P.text (StringCvt.padRight #" " w (marker i)))
                        :: chkDoc
                        @ [P.nest (w + extraW) (sep (if tight then [P.hardline] else [P.hardline, P.hardline]) (List.map blockDoc bs))])
            end
        in
          sep (if tight then [P.hardline] else [P.hardline, P.hardline])
              (List.tabulate (List.length items, fn i => renderItem (i, List.nth (items, i))))
        end
    | MdAst.Table {header, rows, ...} =>
        let
          val all = header :: rows
          val texts = List.map (List.map (fn c => Ascii.trimWith MdUnicode.isAsciiWhite (MdAst.plainText c))) all
          val cols = List.length header
          val widths =
            List.tabulate (cols, fn k =>
              List.foldl (fn (r, m) => Int.max (m, DisplayWidth.columns (List.nth (r, k)) handle Subscript => m)) 1 texts)
          fun cell (t, w) = t ^ CharVector.tabulate (Int.max (0, w - DisplayWidth.columns t), fn _ => #" ")
          fun row r = P.text (Ascii.trimRightWith MdUnicode.isAsciiWhite (String.concatWith "  " (ListPair.map cell (r, widths))))
          val rule = P.annotate (Ruler, P.text (String.concatWith "  " (List.map (fn w => CharVector.tabulate (w, fn _ => #"-")) widths)))
        in
          sep [P.hardline] (P.annotate (Bold, row (hd texts)) :: rule :: List.map row (tl texts))
        end
    | MdAst.DefList {entries, ...} =>
        sep [P.hardline, P.hardline] (List.map (fn e =>
          P.concat [P.annotate (Bold, inlineDoc (#term e)), P.hardline,
                    P.nest 2 (sep [P.hardline] (List.map blocksDoc (#definitions e)))]) entries)
    | MdAst.Rule _ => P.annotate (Ruler, P.text "----")

  and blocksDoc bs = sep [P.hardline, P.hardline] (List.map blockDoc bs)

  fun toDoc (doc : MdAst.document) : role P.doc =
    blocksDoc (#blocks doc)

  fun toText (w : int) (doc : MdAst.document) : string =
    String.concatWith "\n"
      (List.map (Ascii.trimRightWith MdUnicode.isAsciiWhite)
        (String.fields (fn c => c = #"\n") (P.render w (toDoc doc))))
end
