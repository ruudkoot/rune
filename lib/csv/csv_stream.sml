(* Constant-memory incremental pull and push streaming interface for RFC 4180 CSV/TSV.

   Implements: CSV_STREAM *)
structure CsvStream :> CSV_STREAM =
struct
  datatype event =
      Header of string vector
    | Row of int * string vector
    | EndOfStream

  datatype stream_state =
      LineStart
    | LineStartCR
    | FieldStart
    | InUnquoted
    | UnquotedCR
    | InQuoted
    | QuoteMaybeEnd
    | AfterQuoteWS
    | AfterQuoteCR

  type reader = {
    cfg : CsvConfig.config,
    pullChunk : int * int -> string,
    buf : string ref,
    pos : int ref,
    len : int ref,
    eofReached : bool ref,
    doneStream : bool ref,
    byteOffset : IntInf.int ref,
    line : int ref,
    col : int ref,
    state : stream_state ref,
    cellBuf : CharBuf.t,
    lastNonSpaceLen : int ref,
    sawOverflowSpace : bool ref,
    rowArr : string DynArray.t,
    sawHeader : bool ref,
    rowIdx : int ref
  }

  type writer = {
    cfg : CsvConfig.config,
    sink : ByteSink.sink,
    rowBuf : CharBuf.t
  }

  val zeroInf : IntInf.int = IntInf.fromInt 0
  val oneInf : IntInf.int = IntInf.fromInt 1
  val chunkSize : int = 65536

  fun curSpan (byteOff : IntInf.int, line : int, col : int) : CsvPos.span =
    let
      val p : CsvPos.pos = {byteOffset = byteOff, bitOffset = 0, line = line, column = col}
    in
      {source = NONE, startPos = p, endPos = p}
    end

  fun raiseSyntax (r : reader, code : string, msg : string) : 'a =
    (#doneStream r := true;
     raise CsvPos.CsvError {
       kind = CsvPos.SyntaxError,
       code = code,
       message = msg,
       span = curSpan (!(#byteOffset r), !(#line r), !(#col r))
     })

  fun raiseLimit (r : reader, code : string, msg : string) : 'a =
    (#doneStream r := true;
     raise CsvPos.CsvError {
       kind = CsvPos.LimitError,
       code = code,
       message = msg,
       span = curSpan (!(#byteOffset r), !(#line r), !(#col r))
     })

  fun validateConfig (cfg : CsvConfig.config) : unit =
    let
      val delim = #delim cfg
      val quote = #quote cfg
      val lim = #limits cfg
      fun failCfg (kind, code, msg) =
        raise CsvPos.CsvError {kind = kind, code = code, message = msg, span = SourcePos.emptySpan}
    in
      if delim = quote then
        failCfg (CsvPos.SyntaxError, "CSV-CFG-DELIM", "CSV delimiter and quote character must be distinct")
      else if delim = #"\n" orelse delim = #"\r" then
        failCfg (CsvPos.SyntaxError, "CSV-CFG-DELIM", "CSV delimiter cannot be CR or LF")
      else if quote = #"\n" orelse quote = #"\r" then
        failCfg (CsvPos.SyntaxError, "CSV-CFG-QUOTE", "CSV quote character cannot be CR or LF")
      else if #maxRows lim < 0 then
        failCfg (CsvPos.LimitError, "CSV-CFG-LIMIT", "CSV maxRows must be non-negative")
      else if #maxFields lim < 1 then
        failCfg (CsvPos.LimitError, "CSV-CFG-LIMIT", "CSV maxFields must be at least 1")
      else if #maxCellBytes lim < 0 then
        failCfg (CsvPos.LimitError, "CSV-CFG-LIMIT", "CSV maxCellBytes must be non-negative")
      else if IntInf.< (#maxInputBytes lim, zeroInf) then
        failCfg (CsvPos.LimitError, "CSV-CFG-LIMIT", "CSV maxInputBytes must be non-negative")
      else
        ()
    end

  fun isTrimSpace (delim : char, quote : char, c : char) : bool =
    c <> delim andalso c <> quote andalso (c = #" " orelse c = #"\t")

  fun mkReader (cfg : CsvConfig.config, pullChunk : int * int -> string) : reader =
    let
      val () = validateConfig cfg
    in
      {
        cfg = cfg,
        pullChunk = pullChunk,
        buf = ref "",
        pos = ref 0,
        len = ref 0,
        eofReached = ref false,
        doneStream = ref false,
        byteOffset = ref zeroInf,
        line = ref 1,
        col = ref 1,
        state = ref LineStart,
        cellBuf = CharBuf.new 128,
        lastNonSpaceLen = ref 0,
        sawOverflowSpace = ref false,
        rowArr = DynArray.new (16, ""),
        sawHeader = ref (not (#hasHeader cfg)),
        rowIdx = ref 0
      }
    end

  fun fromSource (cfg : CsvConfig.config) (src : ByteSource.source) : reader =
    let
      val maxBytes = #maxInputBytes (#limits cfg)
      val chunkSizeInf = IntInf.fromInt chunkSize
      val offRef = ref zeroInf
      val checkedSizeRef = ref false
      fun pull (ln : int, cl : int) : string =
        let
          val () =
            if !checkedSizeRef then ()
            else
              (checkedSizeRef := true;
               if IntInf.> (ByteSource.size src, maxBytes) then
                 raise CsvPos.CsvError {
                   kind = CsvPos.LimitError,
                   code = "CSV-LIMIT-INPUT",
                   message = "CSV input exceeds maxInputBytes",
                   span = SourcePos.emptySpan
                 }
               else ())
          val off = !offRef
          val remaining = IntInf.- (maxBytes, off)
          val reqInf = IntInf.min (chunkSizeInf, IntInf.+ (remaining, oneInf))
          val reqLen = if IntInf.<= (reqInf, zeroInf) then 1 else IntInf.toInt reqInf
          val chunk = ByteSource.readAt (src, off, reqLen)
          val n = Word8Vector.length chunk
        in
          if n = 0 then ""
          else
            let
              val nextOff = IntInf.+ (off, IntInf.fromInt n)
            in
              if IntInf.> (nextOff, maxBytes) then
                raise CsvPos.CsvError {
                  kind = CsvPos.LimitError,
                  code = "CSV-LIMIT-INPUT",
                  message = "CSV input exceeds maxInputBytes",
                  span = curSpan (nextOff, ln, cl)
                }
              else
                (offRef := nextOff;
                 Byte.bytesToString chunk)
            end
        end
    in
      mkReader (cfg, pull)
    end

  fun fromString (cfg : CsvConfig.config) (text : string) : reader =
    let
      val maxBytes = #maxInputBytes (#limits cfg)
      val sent = ref false
      fun pull (_ : int, _ : int) : string =
        if !sent then ""
        else
          (sent := true;
           if IntInf.> (IntInf.fromInt (String.size text), maxBytes) then
             raise CsvPos.CsvError {
               kind = CsvPos.LimitError,
               code = "CSV-LIMIT-INPUT",
               message = "CSV input exceeds maxInputBytes",
               span = SourcePos.emptySpan
             }
           else text)
    in
      mkReader (cfg, pull)
    end

  fun advancePos (r : reader, c : char) : unit =
    let
      val b = Char.ord c
      val byteOffRef = #byteOffset r
      val lineRef = #line r
      val colRef = #col r
    in
      byteOffRef := IntInf.+ (!byteOffRef, oneInf);
      if c = #"\n" then
        (lineRef := !lineRef + 1;
         colRef := 1)
      else if b < 128 orelse b >= 192 then
        colRef := !colRef + 1
      else
        ()
    end

  fun next (r : reader) : event =
    if !(#doneStream r) then
      EndOfStream
    else
      let
        val cfg = #cfg r
        val delim = #delim cfg
        val quote = #quote cfg
        val trim = #trimWhitespace cfg
        val lim = #limits cfg
        val maxRows = #maxRows lim
        val maxFields = #maxFields lim
        val maxCellBytes = #maxCellBytes lim
        val cellBuf = #cellBuf r
        val lastNonSpaceLen = #lastNonSpaceLen r
        val sawOverflowSpace = #sawOverflowSpace r
        val rowArr = #rowArr r
        val sawHeader = #sawHeader r
        val rowIdx = #rowIdx r

        fun pushQuotedChar c =
          if CharBuf.length cellBuf >= maxCellBytes then
            raiseLimit (r, "CSV-LIMIT-CELL", "CSV cell exceeds maxCellBytes")
          else
            CharBuf.pushChar (cellBuf, c)

        fun pushUnquotedChar c =
          if trim andalso isTrimSpace (delim, quote, c) then
            let
              val curLen = CharBuf.length cellBuf
            in
              if curLen < maxCellBytes then
                CharBuf.pushChar (cellBuf, c)
              else
                sawOverflowSpace := true
            end
          else if !sawOverflowSpace orelse CharBuf.length cellBuf >= maxCellBytes then
            raiseLimit (r, "CSV-LIMIT-CELL", "CSV cell exceeds maxCellBytes")
          else
            let
              val curLen = CharBuf.length cellBuf
            in
              CharBuf.pushChar (cellBuf, c);
              lastNonSpaceLen := curLen + 1
            end

        fun pushCell s =
          if DynArray.length rowArr >= maxFields then
            raiseLimit (r, "CSV-LIMIT-FIELDS", "CSV row exceeds maxFields")
          else
            DynArray.push (rowArr, s)

        fun emitEmptyCell () = pushCell ""

        fun finalizeQuotedCell () =
          let
            val s = CharBuf.toString cellBuf
          in
            CharBuf.clear cellBuf;
            lastNonSpaceLen := 0;
            sawOverflowSpace := false;
            pushCell s
          end

        fun finalizeUnquotedCell () =
          let
            val rawLen = CharBuf.length cellBuf
            val keepLen = if trim then !lastNonSpaceLen else rawLen
          in
            if keepLen > maxCellBytes then
              raiseLimit (r, "CSV-LIMIT-CELL", "CSV cell exceeds maxCellBytes")
            else
              let
                val s =
                  if keepLen = 0 then ""
                  else if keepLen = rawLen then CharBuf.toString cellBuf
                  else String.substring (CharBuf.toString cellBuf, 0, keepLen)
              in
                CharBuf.clear cellBuf;
                lastNonSpaceLen := 0;
                sawOverflowSpace := false;
                pushCell s
              end
          end

        fun finishRecord () : event =
          let
            val rowVec = DynArray.toVector rowArr
          in
            DynArray.clear rowArr;
            if not (!sawHeader) then
              (sawHeader := true;
               Header rowVec)
            else
              let
                val idx = !rowIdx
              in
                if idx >= maxRows then
                  raiseLimit (r, "CSV-LIMIT-ROWS", "CSV exceeds maxRows")
                else
                  (rowIdx := idx + 1;
                   Row (idx, rowVec))
              end
          end

        fun stepNonRecord (st : stream_state, c : char) : stream_state =
          case st of
            FieldStart =>
              if trim andalso isTrimSpace (delim, quote, c) then
                FieldStart
              else if c = quote then
                InQuoted
              else if c = delim then
                (emitEmptyCell (); FieldStart)
              else if c = #"\r" then
                UnquotedCR
              else
                (pushUnquotedChar c; InUnquoted)
          | InUnquoted =>
              if c = quote then
                raiseSyntax (r, "CSV-SYNTAX-QUOTE", "unexpected quote character in unquoted field")
              else if c = delim then
                (finalizeUnquotedCell (); FieldStart)
              else if c = #"\r" then
                UnquotedCR
              else
                (pushUnquotedChar c; InUnquoted)
          | _ => st

        fun stepChar (st : stream_state, c : char) : stream_state * event option =
          case st of
            LineStart =>
              if c = #"\n" then (LineStart, NONE)
              else if c = #"\r" then (LineStartCR, NONE)
              else stepChar (FieldStart, c)
          | LineStartCR =>
              if c = #"\n" then (LineStart, NONE)
              else (pushUnquotedChar #"\r"; (stepNonRecord (InUnquoted, c), NONE))
          | FieldStart =>
              if c = #"\n" then
                (emitEmptyCell (); (LineStart, SOME (finishRecord ())))
              else
                (stepNonRecord (FieldStart, c), NONE)
          | InUnquoted =>
              if c = #"\n" then
                (finalizeUnquotedCell (); (LineStart, SOME (finishRecord ())))
              else
                (stepNonRecord (InUnquoted, c), NONE)
          | UnquotedCR =>
              if c = #"\n" then
                (finalizeUnquotedCell (); (LineStart, SOME (finishRecord ())))
              else
                (pushUnquotedChar #"\r"; (stepNonRecord (InUnquoted, c), NONE))
          | InQuoted =>
              if c = quote then (QuoteMaybeEnd, NONE)
              else (pushQuotedChar c; (InQuoted, NONE))
          | QuoteMaybeEnd =>
              if c = quote then
                (pushQuotedChar quote; (InQuoted, NONE))
              else if c = delim then
                (finalizeQuotedCell (); (FieldStart, NONE))
              else if c = #"\n" then
                (finalizeQuotedCell (); (LineStart, SOME (finishRecord ())))
              else if c = #"\r" then
                (AfterQuoteCR, NONE)
              else if trim andalso isTrimSpace (delim, quote, c) then
                (AfterQuoteWS, NONE)
              else
                raiseSyntax (r, "CSV-SYNTAX-AFTER-QUOTE", "unexpected character after closing quote")
          | AfterQuoteWS =>
              if c = delim then
                (finalizeQuotedCell (); (FieldStart, NONE))
              else if c = #"\n" then
                (finalizeQuotedCell (); (LineStart, SOME (finishRecord ())))
              else if c = #"\r" then
                (AfterQuoteCR, NONE)
              else if isTrimSpace (delim, quote, c) then
                (AfterQuoteWS, NONE)
              else
                raiseSyntax (r, "CSV-SYNTAX-AFTER-QUOTE", "unexpected character after closing quote")
          | AfterQuoteCR =>
              if c = #"\n" then
                (finalizeQuotedCell (); (LineStart, SOME (finishRecord ())))
              else
                raiseSyntax (r, "CSV-SYNTAX-AFTER-QUOTE", "unexpected character after closing quote")

        fun finishEof () : event =
          (#doneStream r := true;
           case !(#state r) of
             LineStart => EndOfStream
           | LineStartCR =>
               (pushUnquotedChar #"\r"; finalizeUnquotedCell (); finishRecord ())
           | FieldStart =>
               (emitEmptyCell (); finishRecord ())
           | InUnquoted =>
               (finalizeUnquotedCell (); finishRecord ())
           | UnquotedCR =>
               (pushUnquotedChar #"\r"; finalizeUnquotedCell (); finishRecord ())
           | InQuoted =>
               raiseSyntax (r, "CSV-SYNTAX-UNCLOSED-QUOTE", "unclosed quoted field")
           | QuoteMaybeEnd =>
               (finalizeQuotedCell (); finishRecord ())
           | AfterQuoteWS =>
               (finalizeQuotedCell (); finishRecord ())
           | AfterQuoteCR =>
               raiseSyntax (r, "CSV-SYNTAX-AFTER-QUOTE", "unexpected character after closing quote"))

        fun pump () : event =
          let
            val curBuf = !(#buf r)
            val curPos = !(#pos r)
            val curLen = !(#len r)
          in
            if curPos < curLen then
              let
                val c = String.sub (curBuf, curPos)
                val () = #pos r := curPos + 1
                val (nextState, evOpt) = stepChar (!(#state r), c)
                val () = advancePos (r, c)
                val () = #state r := nextState
              in
                case evOpt of
                  SOME ev => ev
                | NONE => pump ()
              end
            else if !(#eofReached r) then
              finishEof ()
            else
              let
                val chunk = (#pullChunk r) (!(#line r), !(#col r))
                val clen = String.size chunk
              in
                if clen = 0 then
                  (#eofReached r := true;
                   finishEof ())
                else
                  (#buf r := chunk;
                   #pos r := 0;
                   #len r := clen;
                   pump ())
              end
          end
      in
        pump ()
      end

  fun fold (f : event * 'a -> 'a) (init : 'a) (r : reader) : 'a =
    let
      fun loop acc =
        case next r of
          EndOfStream => acc
        | ev => loop (f (ev, acc))
    in
      loop init
    end

  fun toList (r : reader) : event list =
    List.rev (fold (op ::) [] r)

  fun needsQuoting (delim : char, quote : char, trim : bool, isSingleCol : bool, s : string) : bool =
    let
      val n = String.size s
    in
      if n = 0 then
        isSingleCol
      else if trim andalso (isTrimSpace (delim, quote, String.sub (s, 0))
                            orelse isTrimSpace (delim, quote, String.sub (s, n - 1))) then
        true
      else
        let
          fun scan i =
            if i >= n then false
            else
              let
                val c = String.sub (s, i)
              in
                if c = delim orelse c = quote orelse c = #"\r" orelse c = #"\n" then
                  true
                else
                  scan (i + 1)
              end
        in
          scan 0
        end
    end

  fun writeCell (buf : CharBuf.t, delim : char, quote : char, trim : bool, isSingleCol : bool, s : string) : unit =
    if needsQuoting (delim, quote, trim, isSingleCol, s) then
      let
        val n = String.size s
        fun writeBody i =
          if i >= n then ()
          else
            let
              val c = String.sub (s, i)
            in
              CharBuf.pushChar (buf, c);
              if c = quote then CharBuf.pushChar (buf, quote) else ();
              writeBody (i + 1)
            end
      in
        CharBuf.pushChar (buf, quote);
        writeBody 0;
        CharBuf.pushChar (buf, quote)
      end
    else
      CharBuf.pushString (buf, s)

  fun writerToSink (cfg : CsvConfig.config) (sink : ByteSink.sink) : writer =
    (validateConfig cfg;
     {cfg = cfg, sink = sink, rowBuf = CharBuf.new 128})

  fun writeRow ({cfg, sink, rowBuf} : writer, fields : string vector) : unit =
    let
      val delim = #delim cfg
      val quote = #quote cfg
      val trim = #trimWhitespace cfg
      val n = Vector.length fields
      val isSingleCol = n = 1
      fun go i =
        if i >= n then ()
        else
          (if i > 0 then CharBuf.pushChar (rowBuf, delim) else ();
           writeCell (rowBuf, delim, quote, trim, isSingleCol, Vector.sub (fields, i));
           go (i + 1))
    in
      CharBuf.clear rowBuf;
      go 0;
      CharBuf.pushString (rowBuf, "\r\n");
      ByteSink.writeString (sink, CharBuf.toString rowBuf);
      CharBuf.clear rowBuf
    end

  fun finishWriter ({sink, ...} : writer) : unit =
    ByteSink.flush sink
end
