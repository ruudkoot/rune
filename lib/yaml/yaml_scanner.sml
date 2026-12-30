(* YAML 1.2.2 / 1.1 context-sensitive streaming token scanner
   (docs/plans/lib/yaml.md, M2/M3).

   Uses a sliding-window UTF-8 buffer with bounded simple-key lookahead
   (YAML 1.2.2 section 7.4.2, default 1024 bytes) for O(depth) memory over
   multi-gigabyte streams. Supports both direct pull refill and pure
   incremental NeedMoreInput suspension for YamlStream.push_decoder. *)
structure YamlScanner =
struct
  datatype token =
      StreamStart of Encoding.scheme
    | StreamEnd
    | VersionDirective of int * int
    | TagDirective of string * string
    | ReservedDirective of string
    | DocumentStart
    | DocumentEnd
    | BlockSequenceStart
    | BlockMappingStart
    | BlockEnd
    | FlowSequenceStart
    | FlowSequenceEnd
    | FlowMappingStart
    | FlowMappingEnd
    | BlockEntry
    | FlowEntry
    | Key
    | Value
    | Alias of string
    | Anchor of string
    | Tag of string * string
    | Scalar of {
        value : string,
        style : YamlSchema.scalar_style,
        chomp : YamlSchema.chomp,
        plainImplicit : bool,
        quotedImplicit : bool
      }
    | Comment of {text : string, inline : bool}

  type spanned_token = token * YamlPos.span

  type simple_key = {
    tokenNumber : int,
    required : bool,
    isJsonKey : bool,
    index : int,
    line : int,
    col0 : int,
    pos : YamlPos.pos,
    hasTabBefore : bool
  }

  (* Raised internally in push mode when more input bytes are needed before
     completing the next token. *)
  exception NeedMoreInput

  (* Pure immutable amortized O(1) FIFO token queue (safe for push-decoder
     NeedMoreInput state rollback) with indexed simple-key insertion. *)
  type token_queue = {
    front : spanned_token list,
    backRev : spanned_token list,
    len : int
  }

  val emptyQueue : token_queue = {front = [], backRev = [], len = 0}

  fun qIsEmpty (q : token_queue) = #len q = 0
  fun qLen (q : token_queue) = #len q

  fun qPush (q : token_queue, tok : spanned_token) : token_queue =
    {front = #front q, backRev = tok :: #backRev q, len = #len q + 1}

  fun qPeek (q : token_queue) : (spanned_token * token_queue) option =
    case #front q of
      t :: _ => SOME (t, q)
    | [] =>
        (case List.rev (#backRev q) of
           [] => NONE
         | ts as (t :: _) => SOME (t, {front = ts, backRev = [], len = #len q}))

  fun qPop (q : token_queue) : (spanned_token * token_queue) option =
    case #front q of
      t :: rest => SOME (t, {front = rest, backRev = #backRev q, len = #len q - 1})
    | [] =>
        (case List.rev (#backRev q) of
           [] => NONE
         | t :: rest => SOME (t, {front = rest, backRev = [], len = #len q - 1}))

  fun qInsertAt (q : token_queue, idxFromHead : int, tok : spanned_token) : token_queue =
    let
      val all =
        case #backRev q of
          [] => #front q
        | br => #front q @ List.rev br
      fun ins (0, xs) = tok :: xs
        | ins (k, x :: xs) = x :: ins (k - 1, xs)
        | ins (_, []) = [tok]
    in
      {front = ins (idxFromHead, all), backRev = [], len = #len q + 1}
    end

  type state = {
    source : string option,
    encoding : Encoding.scheme,
    versionMode : YamlConfig.version_mode,
    version11 : bool,
    reportComments : bool,
    maxDepth : int option,
    maxScalarBytes : int option,
    maxSimpleKeyBytes : int,
    (* Sliding UTF-8 window *)
    buf : string,
    pos : int,
    baseOffset : int,
    line : int,
    col : int,
    eof : bool,
    (* Scanner state *)
    streamStartProduced : bool,
    done : bool,
    tokens : token_queue,
    tokensTaken : int,
    indent : int,
    indents : int list * int,
    flowLevel : int,
    flowKinds : bool list, (* true = FlowSeq, false = FlowMap *)
    simpleKeys : (int * simple_key) list,
    allowSimpleKey : bool,
    adjacentValueAllowed : bool,
    lastEndedWithSpace : bool,
    lastTokenLine : int,
    hasTabOnIndent : bool
  }

  type scanner = {
    st : state ref,
    refill : (unit -> string option) option
  }

  fun curPos (s : state) : YamlPos.pos =
    {byteOffset = IntInf.fromInt (#baseOffset s + #pos s), bitOffset = 0, line = #line s, column = #col s}

  fun mkSpan (src : string option, p1 : YamlPos.pos, p2 : YamlPos.pos) : YamlPos.span =
    {source = src, startPos = p1, endPos = p2}

  fun scanError (s : state, cat : YamlPos.error_category, code : string, msg : string) =
    let val p = curPos s in
      raise YamlPos.YamlError {
        category = cat,
        code = code,
        message = msg,
        span = mkSpan (#source s, p, p),
        context = NONE
      }
    end

  fun scanErrorAt (s : state, p : YamlPos.pos, cat : YamlPos.error_category, code : string, msg : string) =
    raise YamlPos.YamlError {
      category = cat,
      code = code,
      message = msg,
      span = mkSpan (#source s, p, p),
      context = NONE
    }

  fun initState (cfg : YamlConfig.config, enc : Encoding.scheme, initialText : string, isEof : bool) : state =
    let
      val lim = YamlConfig.limitsOf cfg
      val vm = YamlConfig.versionModeOf cfg
      val v11 = (vm = YamlConfig.Force1_1)
      val maxSk = case #maxSimpleKeyBytes lim of SOME n => n | NONE => 1024
    in
      {
        source = YamlConfig.sourceNameOf cfg,
        encoding = enc,
        versionMode = vm,
        version11 = v11,
        reportComments = YamlConfig.reportCommentsOf cfg,
        maxDepth = #maxDepth lim,
        maxScalarBytes = #maxScalarBytes lim,
        maxSimpleKeyBytes = maxSk,
        buf = initialText,
        pos = 0,
        baseOffset = 0,
        line = 1,
        col = 1,
        eof = isEof,
        streamStartProduced = false,
        done = false,
        tokens = emptyQueue,
        tokensTaken = 0,
        indent = ~1,
        indents = ([], 0),
        flowLevel = 0,
        flowKinds = [],
        simpleKeys = [],
        allowSimpleKey = true,
        adjacentValueAllowed = false,
        lastEndedWithSpace = false,
        lastTokenLine = 0,
        hasTabOnIndent = false
      }
    end

  fun newPull (cfg : YamlConfig.config, enc : Encoding.scheme, initialText : string, refillFn : unit -> string option) : scanner =
    {st = ref (initState (cfg, enc, initialText, false)), refill = SOME refillFn}

  fun newFromString (cfg : YamlConfig.config, enc : Encoding.scheme, text : string) : scanner =
    {st = ref (initState (cfg, enc, text, true)), refill = NONE}

  fun setState (sc : scanner, s : state) = #st sc := s
  fun getState (sc : scanner) = !(#st sc)

  fun appendChunk (s : state, chunk : string, isEof : bool) : state =
    let
      val p = #pos s
      val oldBuf = #buf s
      val oldLen = String.size oldBuf
      val (trimmedBuf, newPos, newBase) =
        if p >= oldLen then
          ("", 0, #baseOffset s + p)
        else if p >= 4096 orelse (p > 0 andalso p * 2 >= oldLen) then
          (String.extract (oldBuf, p, NONE), 0, #baseOffset s + p)
        else
          (oldBuf, p, #baseOffset s)
      val combined =
        if String.size chunk = 0 then trimmedBuf
        else if String.size trimmedBuf = 0 then chunk
        else trimmedBuf ^ chunk
    in
      {
        source = #source s, encoding = #encoding s, versionMode = #versionMode s,
        version11 = #version11 s, reportComments = #reportComments s,
        maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
        maxSimpleKeyBytes = #maxSimpleKeyBytes s,
        buf = combined, pos = newPos, baseOffset = newBase,
        line = #line s, col = #col s, eof = isEof orelse #eof s,
        streamStartProduced = #streamStartProduced s, done = #done s,
        tokens = #tokens s, tokensTaken = #tokensTaken s,
        indent = #indent s, indents = #indents s, flowLevel = #flowLevel s,
        flowKinds = #flowKinds s,
        simpleKeys = #simpleKeys s, allowSimpleKey = #allowSimpleKey s,
        adjacentValueAllowed = #adjacentValueAllowed s,
        lastEndedWithSpace = #lastEndedWithSpace s,
        lastTokenLine = #lastTokenLine s, hasTabOnIndent = #hasTabOnIndent s
      }
    end

  (* Ensure at least `need` bytes are available after pos, refilling or raising NeedMoreInput. *)
  fun ensure (sc : scanner, need : int) : unit =
    let
      fun loop () =
        let
          val s = !(#st sc)
          val avail = String.size (#buf s) - #pos s
        in
          if avail >= need orelse #eof s then ()
          else
            case #refill sc of
              NONE => raise NeedMoreInput
            | SOME refillFn =>
                (case refillFn () of
                   NONE => (#st sc := appendChunk (s, "", true))
                 | SOME chunk =>
                     if String.size chunk = 0 then loop ()
                     else (#st sc := appendChunk (s, chunk, false); loop ()))
        end
    in
      loop ()
    end

  fun avail (sc : scanner) : int =
    let val s = !(#st sc) in String.size (#buf s) - #pos s end

  fun peekByteAt (sc : scanner, k : int) : int =
    let
      val () = ensure (sc, k + 1)
      val s = !(#st sc)
      val idx = #pos s + k
    in
      if idx >= String.size (#buf s) then ~1
      else Char.ord (String.sub (#buf s, idx))
    end

  fun peekCharAt (sc : scanner, k : int) : char option =
    let val b = peekByteAt (sc, k) in
      if b < 0 then NONE else SOME (Char.chr b)
    end

  (* Peek full Unicode code point + byte length at offset k from current pos *)
  fun peekCpAt (sc : scanner, k : int) : (int * int) option =
    let
      val () = ensure (sc, k + 4)
      val s = !(#st sc)
      val idx = #pos s + k
      val n = String.size (#buf s)
    in
      if idx >= n then NONE
      else
        let val b = Char.ord (String.sub (#buf s, idx)) in
          if b < 0x80 then SOME (b, 1)
          else
            case Utf8.decode (#buf s, idx) of
              SOME (cp, len) => SOME (cp, len)
            | NONE => scanError (s, YamlPos.Encoding, "E003", "ill-formed UTF-8 byte sequence")
        end
    end

  fun isBreakAt (sc : scanner, k : int) : bool =
    case peekCpAt (sc, k) of
      NONE => false
    | SOME (cp, _) =>
        cp = 0x0A orelse cp = 0x0D
        orelse (#version11 (!(#st sc)) andalso (cp = 0x85 orelse cp = 0x2028 orelse cp = 0x2029))

  fun isBreakOrEofAt (sc : scanner, k : int) : bool =
    case peekCpAt (sc, k) of
      NONE => true
    | SOME (cp, _) =>
        cp = 0x0A orelse cp = 0x0D
        orelse (#version11 (!(#st sc)) andalso (cp = 0x85 orelse cp = 0x2028 orelse cp = 0x2029))

  fun isBlankAt (sc : scanner, k : int) : bool =
    let val b = peekByteAt (sc, k) in b = 0x20 orelse b = 0x09 end

  fun isBlankOrBreakOrEofAt (sc : scanner, k : int) : bool =
    let val b = peekByteAt (sc, k) in
      b < 0 orelse b = 0x20 orelse b = 0x09 orelse isBreakAt (sc, k)
    end

  fun isFlowIndicatorByte b =
    b = Char.ord #"," orelse b = Char.ord #"[" orelse b = Char.ord #"]"
    orelse b = Char.ord #"{" orelse b = Char.ord #"}"

  (* Advance by 1 non-break code point; in double-quoted JSON-compatible mode,
     allow YAML 1.2.2 section 5.1 [2] nb-json (#x9 | [#x20-#x10FFFF]). *)
  fun forwardCpJson (sc : scanner, allowNbJson : bool) : int * string =
    case peekCpAt (sc, 0) of
      NONE => scanError (!(#st sc), YamlPos.Lexical, "L002", "unexpected end of input")
    | SOME (cp, len) =>
        let
          val s = !(#st sc)
          val ok =
            if allowNbJson then
              cp = 0x09 orelse (cp >= 0x20 andalso cp <= 0x10FFFF andalso Utf8.isScalar cp)
            else
              YamlInput.isPrintable cp
          val () =
            if not ok then
              scanError (s, YamlPos.Lexical, "L003",
                         "non-printable character U+" ^ Int.fmt StringCvt.HEX cp)
            else ()
          val bytes = String.substring (#buf s, #pos s, len)
          val () = #st sc := {
            source = #source s, encoding = #encoding s, versionMode = #versionMode s,
            version11 = #version11 s, reportComments = #reportComments s,
            maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
            maxSimpleKeyBytes = #maxSimpleKeyBytes s,
            buf = #buf s, pos = #pos s + len, baseOffset = #baseOffset s,
            line = #line s, col = #col s + 1, eof = #eof s,
            streamStartProduced = #streamStartProduced s, done = #done s,
            tokens = #tokens s, tokensTaken = #tokensTaken s,
            indent = #indent s, indents = #indents s, flowLevel = #flowLevel s,
            flowKinds = #flowKinds s,
            simpleKeys = #simpleKeys s, allowSimpleKey = #allowSimpleKey s,
            adjacentValueAllowed = #adjacentValueAllowed s,
            lastEndedWithSpace = #lastEndedWithSpace s,
            lastTokenLine = #lastTokenLine s, hasTabOnIndent = #hasTabOnIndent s
          }
        in
          (cp, bytes)
        end

  fun forwardCp (sc : scanner) : int * string = forwardCpJson (sc, false)

  (* Advance by a known ASCII byte count `k` containing no line breaks. *)
  fun forwardAscii (sc : scanner, k : int) : unit =
    let val s = !(#st sc) in
      #st sc := {
        source = #source s, encoding = #encoding s, versionMode = #versionMode s,
        version11 = #version11 s, reportComments = #reportComments s,
        maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
        maxSimpleKeyBytes = #maxSimpleKeyBytes s,
        buf = #buf s, pos = #pos s + k, baseOffset = #baseOffset s,
        line = #line s, col = #col s + k, eof = #eof s,
        streamStartProduced = #streamStartProduced s, done = #done s,
        tokens = #tokens s, tokensTaken = #tokensTaken s,
        indent = #indent s, indents = #indents s, flowLevel = #flowLevel s,
        flowKinds = #flowKinds s,
        simpleKeys = #simpleKeys s, allowSimpleKey = #allowSimpleKey s,
        adjacentValueAllowed = #adjacentValueAllowed s,
        lastEndedWithSpace = #lastEndedWithSpace s,
        lastTokenLine = #lastTokenLine s, hasTabOnIndent = #hasTabOnIndent s
      }
    end

  (* Consume one line break (CRLF, LF, CR, or YAML 1.1 NEL/LS/PS), returning normalized "\n"
     (or empty string if not at a line break). *)
  fun consumeLineBreak (sc : scanner) : string =
    case peekCpAt (sc, 0) of
      NONE => ""
    | SOME (cp, len) =>
        let
          val s = !(#st sc)
          fun advanceLine bytes =
            #st sc := {
              source = #source s, encoding = #encoding s, versionMode = #versionMode s,
              version11 = #version11 s, reportComments = #reportComments s,
              maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
              maxSimpleKeyBytes = #maxSimpleKeyBytes s,
              buf = #buf s, pos = #pos s + bytes, baseOffset = #baseOffset s,
              line = #line s + 1, col = 1, eof = #eof s,
              streamStartProduced = #streamStartProduced s, done = #done s,
              tokens = #tokens s, tokensTaken = #tokensTaken s,
              indent = #indent s, indents = #indents s, flowLevel = #flowLevel s,
              flowKinds = #flowKinds s,
              simpleKeys = #simpleKeys s, allowSimpleKey = #allowSimpleKey s,
              adjacentValueAllowed = #adjacentValueAllowed s,
              lastEndedWithSpace = #lastEndedWithSpace s,
              lastTokenLine = #lastTokenLine s, hasTabOnIndent = false
            }
        in
          if cp = 0x0D then
            let val b1 = peekByteAt (sc, 1) in
              if b1 = 0x0A then (advanceLine 2; "\n")
              else (advanceLine 1; "\n")
            end
          else if cp = 0x0A then (advanceLine 1; "\n")
          else if #version11 s andalso cp = 0x85 then (advanceLine len; "\n")
          else if #version11 s andalso (cp = 0x2028 orelse cp = 0x2029) then
            let val raw = String.substring (#buf s, #pos s, len) in
              advanceLine len; raw
            end
          else ""
        end

  (* ---- Token queue & scanner state mutators ---- *)

  fun pushToken (sc : scanner, tok : spanned_token) : unit =
    let
      val s = !(#st sc)
      val endLine = #line (#endPos (#2 tok))
    in
      #st sc := {
        source = #source s, encoding = #encoding s, versionMode = #versionMode s,
        version11 = #version11 s, reportComments = #reportComments s,
        maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
        maxSimpleKeyBytes = #maxSimpleKeyBytes s,
        buf = #buf s, pos = #pos s, baseOffset = #baseOffset s,
        line = #line s, col = #col s, eof = #eof s,
        streamStartProduced = #streamStartProduced s, done = #done s,
        tokens = qPush (#tokens s, tok), tokensTaken = #tokensTaken s,
        indent = #indent s, indents = #indents s, flowLevel = #flowLevel s,
        flowKinds = #flowKinds s,
        simpleKeys = #simpleKeys s, allowSimpleKey = #allowSimpleKey s,
        adjacentValueAllowed = #adjacentValueAllowed s,
        lastEndedWithSpace = #lastEndedWithSpace s,
        lastTokenLine = endLine, hasTabOnIndent = #hasTabOnIndent s
      }
    end

  fun insertTokenAt (sc : scanner, idxFromHead : int, tok : spanned_token) : unit =
    let
      val s = !(#st sc)
    in
      #st sc := {
        source = #source s, encoding = #encoding s, versionMode = #versionMode s,
        version11 = #version11 s, reportComments = #reportComments s,
        maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
        maxSimpleKeyBytes = #maxSimpleKeyBytes s,
        buf = #buf s, pos = #pos s, baseOffset = #baseOffset s,
        line = #line s, col = #col s, eof = #eof s,
        streamStartProduced = #streamStartProduced s, done = #done s,
        tokens = qInsertAt (#tokens s, idxFromHead, tok), tokensTaken = #tokensTaken s,
        indent = #indent s, indents = #indents s, flowLevel = #flowLevel s,
        flowKinds = #flowKinds s,
        simpleKeys = #simpleKeys s, allowSimpleKey = #allowSimpleKey s,
        adjacentValueAllowed = #adjacentValueAllowed s,
        lastEndedWithSpace = #lastEndedWithSpace s,
        lastTokenLine = #lastTokenLine s, hasTabOnIndent = #hasTabOnIndent s
      }
    end

  fun setAllowSimpleKey (sc : scanner, b : bool) : unit =
    let val s = !(#st sc) in
      #st sc := {
        source = #source s, encoding = #encoding s, versionMode = #versionMode s,
        version11 = #version11 s, reportComments = #reportComments s,
        maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
        maxSimpleKeyBytes = #maxSimpleKeyBytes s,
        buf = #buf s, pos = #pos s, baseOffset = #baseOffset s,
        line = #line s, col = #col s, eof = #eof s,
        streamStartProduced = #streamStartProduced s, done = #done s,
        tokens = #tokens s, tokensTaken = #tokensTaken s,
        indent = #indent s, indents = #indents s, flowLevel = #flowLevel s,
        flowKinds = #flowKinds s,
        simpleKeys = #simpleKeys s, allowSimpleKey = b,
        adjacentValueAllowed = #adjacentValueAllowed s,
        lastEndedWithSpace = #lastEndedWithSpace s,
        lastTokenLine = #lastTokenLine s, hasTabOnIndent = #hasTabOnIndent s
      }
    end

  fun setAdjacentAllowed (sc : scanner, b : bool) : unit =
    let val s = !(#st sc) in
      #st sc := {
        source = #source s, encoding = #encoding s, versionMode = #versionMode s,
        version11 = #version11 s, reportComments = #reportComments s,
        maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
        maxSimpleKeyBytes = #maxSimpleKeyBytes s,
        buf = #buf s, pos = #pos s, baseOffset = #baseOffset s,
        line = #line s, col = #col s, eof = #eof s,
        streamStartProduced = #streamStartProduced s, done = #done s,
        tokens = #tokens s, tokensTaken = #tokensTaken s,
        indent = #indent s, indents = #indents s, flowLevel = #flowLevel s,
        flowKinds = #flowKinds s,
        simpleKeys = #simpleKeys s, allowSimpleKey = #allowSimpleKey s,
        adjacentValueAllowed = b,
        lastEndedWithSpace = #lastEndedWithSpace s,
        lastTokenLine = #lastTokenLine s, hasTabOnIndent = #hasTabOnIndent s
      }
    end

  fun setLastEndedWithSpace (sc : scanner, b : bool) : unit =
    let val s = !(#st sc) in
      #st sc := {
        source = #source s, encoding = #encoding s, versionMode = #versionMode s,
        version11 = #version11 s, reportComments = #reportComments s,
        maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
        maxSimpleKeyBytes = #maxSimpleKeyBytes s,
        buf = #buf s, pos = #pos s, baseOffset = #baseOffset s,
        line = #line s, col = #col s, eof = #eof s,
        streamStartProduced = #streamStartProduced s, done = #done s,
        tokens = #tokens s, tokensTaken = #tokensTaken s,
        indent = #indent s, indents = #indents s, flowLevel = #flowLevel s,
        flowKinds = #flowKinds s,
        simpleKeys = #simpleKeys s, allowSimpleKey = #allowSimpleKey s,
        adjacentValueAllowed = #adjacentValueAllowed s,
        lastEndedWithSpace = b,
        lastTokenLine = #lastTokenLine s, hasTabOnIndent = #hasTabOnIndent s
      }
    end

  fun setVersion11 (sc : scanner, v11 : bool) : unit =
    let val s = !(#st sc) in
      #st sc := {
        source = #source s, encoding = #encoding s, versionMode = #versionMode s,
        version11 = v11, reportComments = #reportComments s,
        maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
        maxSimpleKeyBytes = #maxSimpleKeyBytes s,
        buf = #buf s, pos = #pos s, baseOffset = #baseOffset s,
        line = #line s, col = #col s, eof = #eof s,
        streamStartProduced = #streamStartProduced s, done = #done s,
        tokens = #tokens s, tokensTaken = #tokensTaken s,
        indent = #indent s, indents = #indents s, flowLevel = #flowLevel s,
        flowKinds = #flowKinds s,
        simpleKeys = #simpleKeys s, allowSimpleKey = #allowSimpleKey s,
        adjacentValueAllowed = #adjacentValueAllowed s,
        lastEndedWithSpace = #lastEndedWithSpace s,
        lastTokenLine = #lastTokenLine s, hasTabOnIndent = #hasTabOnIndent s
      }
    end

  fun setHasTabOnIndent (sc : scanner, b : bool) : unit =
    let val s = !(#st sc) in
      #st sc := {
        source = #source s, encoding = #encoding s, versionMode = #versionMode s,
        version11 = #version11 s, reportComments = #reportComments s,
        maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
        maxSimpleKeyBytes = #maxSimpleKeyBytes s,
        buf = #buf s, pos = #pos s, baseOffset = #baseOffset s,
        line = #line s, col = #col s, eof = #eof s,
        streamStartProduced = #streamStartProduced s, done = #done s,
        tokens = #tokens s, tokensTaken = #tokensTaken s,
        indent = #indent s, indents = #indents s, flowLevel = #flowLevel s,
        flowKinds = #flowKinds s,
        simpleKeys = #simpleKeys s, allowSimpleKey = #allowSimpleKey s,
        adjacentValueAllowed = #adjacentValueAllowed s,
        lastEndedWithSpace = #lastEndedWithSpace s,
        lastTokenLine = #lastTokenLine s, hasTabOnIndent = b
      }
    end

  fun checkDepth (sc : scanner, extra : int) : unit =
    let
      val s = !(#st sc)
      val cur = #flowLevel s + #2 (#indents s) + extra
    in
      case #maxDepth s of
        SOME lim =>
          if cur > lim then
            scanError (s, YamlPos.Limit, "L004",
                       "nesting depth exceeds maxDepth limit (" ^ Int.toString lim ^ ")")
          else ()
      | NONE => ()
    end

  (* ---- Simple key management ---- *)

  fun isFlowSeqAt (flowKinds : bool list, flowLevel : int, lvl : int) : bool =
    let
      val idx = flowLevel - lvl
      fun nth (0, x :: _) = x
        | nth (k, _ :: xs) = nth (k - 1, xs)
        | nth (_, []) = false
    in
      idx >= 0 andalso nth (idx, flowKinds)
    end

  fun staleSimpleKeys (sc : scanner) : unit =
    let
      val s = !(#st sc)
      val curLine = #line s
      val curIdx = #baseOffset s + #pos s
      val maxSk = #maxSimpleKeyBytes s
      val fl = #flowLevel s
      val fks = #flowKinds s
      fun keep [] = []
        | keep ((lvl, sk : simple_key) :: rest) =
            let
              val isStale =
                (#line sk < curLine andalso (lvl = 0 orelse isFlowSeqAt (fks, fl, lvl)))
                orelse (curIdx - #index sk > maxSk)
            in
              if isStale then
                if #required sk then
                  scanErrorAt (s, #pos sk, YamlPos.Syntax, "Y001",
                               "could not find expected ':' for simple key")
                else keep rest
              else (lvl, sk) :: keep rest
            end
      val nextKeys = keep (#simpleKeys s)
    in
      #st sc := {
        source = #source s, encoding = #encoding s, versionMode = #versionMode s,
        version11 = #version11 s, reportComments = #reportComments s,
        maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
        maxSimpleKeyBytes = #maxSimpleKeyBytes s,
        buf = #buf s, pos = #pos s, baseOffset = #baseOffset s,
        line = #line s, col = #col s, eof = #eof s,
        streamStartProduced = #streamStartProduced s, done = #done s,
        tokens = #tokens s, tokensTaken = #tokensTaken s,
        indent = #indent s, indents = #indents s, flowLevel = #flowLevel s,
        flowKinds = #flowKinds s,
        simpleKeys = nextKeys, allowSimpleKey = #allowSimpleKey s,
        adjacentValueAllowed = #adjacentValueAllowed s,
        lastEndedWithSpace = #lastEndedWithSpace s,
        lastTokenLine = #lastTokenLine s, hasTabOnIndent = #hasTabOnIndent s
      }
    end

  fun removePossibleSimpleKey (sc : scanner) : unit =
    let
      val s = !(#st sc)
      val fl = #flowLevel s
      fun drop [] = []
        | drop ((lvl, sk : simple_key) :: rest) =
            if lvl = fl then
              if #required sk then
                scanErrorAt (s, #pos sk, YamlPos.Syntax, "Y001",
                             "could not find expected ':' for simple key")
              else drop rest
            else (lvl, sk) :: drop rest
      val nextKeys = drop (#simpleKeys s)
    in
      #st sc := {
        source = #source s, encoding = #encoding s, versionMode = #versionMode s,
        version11 = #version11 s, reportComments = #reportComments s,
        maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
        maxSimpleKeyBytes = #maxSimpleKeyBytes s,
        buf = #buf s, pos = #pos s, baseOffset = #baseOffset s,
        line = #line s, col = #col s, eof = #eof s,
        streamStartProduced = #streamStartProduced s, done = #done s,
        tokens = #tokens s, tokensTaken = #tokensTaken s,
        indent = #indent s, indents = #indents s, flowLevel = #flowLevel s,
        flowKinds = #flowKinds s,
        simpleKeys = nextKeys, allowSimpleKey = #allowSimpleKey s,
        adjacentValueAllowed = #adjacentValueAllowed s,
        lastEndedWithSpace = #lastEndedWithSpace s,
        lastTokenLine = #lastTokenLine s, hasTabOnIndent = #hasTabOnIndent s
      }
    end

  fun savePossibleSimpleKeyWith (sc : scanner, isJsonKey : bool) : unit =
    let
      val s = !(#st sc)
      val fl = #flowLevel s
      val col0 = #col s - 1
      val required = (fl = 0 andalso #indent s = col0)
    in
      if #allowSimpleKey s then
        let
          val () = removePossibleSimpleKey sc
          val s2 = !(#st sc)
          val tokNum = #tokensTaken s2 + qLen (#tokens s2)
          val sk : simple_key = {
            tokenNumber = tokNum,
            required = required,
            isJsonKey = isJsonKey,
            index = #baseOffset s2 + #pos s2,
            line = #line s2,
            col0 = col0,
            pos = curPos s2,
            hasTabBefore = #hasTabOnIndent s2
          }
        in
          #st sc := {
            source = #source s2, encoding = #encoding s2, versionMode = #versionMode s2,
            version11 = #version11 s2, reportComments = #reportComments s2,
            maxDepth = #maxDepth s2, maxScalarBytes = #maxScalarBytes s2,
            maxSimpleKeyBytes = #maxSimpleKeyBytes s2,
            buf = #buf s2, pos = #pos s2, baseOffset = #baseOffset s2,
            line = #line s2, col = #col s2, eof = #eof s2,
            streamStartProduced = #streamStartProduced s2, done = #done s2,
            tokens = #tokens s2, tokensTaken = #tokensTaken s2,
            indent = #indent s2, indents = #indents s2, flowLevel = #flowLevel s2,
            flowKinds = #flowKinds s2,
            simpleKeys = (fl, sk) :: #simpleKeys s2, allowSimpleKey = #allowSimpleKey s2,
            adjacentValueAllowed = #adjacentValueAllowed s2,
            lastEndedWithSpace = #lastEndedWithSpace s2,
            lastTokenLine = #lastTokenLine s2, hasTabOnIndent = #hasTabOnIndent s2
          }
        end
      else ()
    end

  fun savePossibleSimpleKey (sc : scanner) : unit = savePossibleSimpleKeyWith (sc, false)

  fun popSimpleKey (sc : scanner) : simple_key option =
    let
      val s = !(#st sc)
      val fl = #flowLevel s
      fun take [] = (NONE, [])
        | take ((lvl, sk) :: rest) =
            if lvl = fl then (SOME sk, rest)
            else
              let val (found, rest') = take rest in (found, (lvl, sk) :: rest') end
      val (found, nextKeys) = take (#simpleKeys s)
    in
      case found of
        NONE => NONE
      | SOME sk =>
          (#st sc := {
             source = #source s, encoding = #encoding s, versionMode = #versionMode s,
             version11 = #version11 s, reportComments = #reportComments s,
             maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
             maxSimpleKeyBytes = #maxSimpleKeyBytes s,
             buf = #buf s, pos = #pos s, baseOffset = #baseOffset s,
             line = #line s, col = #col s, eof = #eof s,
             streamStartProduced = #streamStartProduced s, done = #done s,
             tokens = #tokens s, tokensTaken = #tokensTaken s,
             indent = #indent s, indents = #indents s, flowLevel = #flowLevel s,
             flowKinds = #flowKinds s,
             simpleKeys = nextKeys, allowSimpleKey = #allowSimpleKey s,
             adjacentValueAllowed = #adjacentValueAllowed s,
             lastEndedWithSpace = #lastEndedWithSpace s,
             lastTokenLine = #lastTokenLine s, hasTabOnIndent = #hasTabOnIndent s
           };
           SOME sk)
    end

  fun needMoreTokens (sc : scanner) : bool =
    let
      val s = !(#st sc)
    in
      if #done s then false
      else if qIsEmpty (#tokens s) then true
      else
        let
          val () = staleSimpleKeys sc
          val s2 = !(#st sc)
          val taken = #tokensTaken s2
        in
          List.exists (fn (_, sk : simple_key) => #tokenNumber sk = taken) (#simpleKeys s2)
        end
    end

  (* ---- Indentation stack helpers ---- *)

  fun unwindIndent (sc : scanner, col0 : int) : unit =
    let
      fun loop () =
        let val s = !(#st sc) in
          if #flowLevel s > 0 then ()
          else if #indent s > col0 then
            let
              val p = curPos s
              val (prevIndent, restIndents) =
                case #indents s of
                  (x :: xs, d) => (x, (xs, d - 1))
                | ([], _) => (~1, ([], 0))
              val () = #st sc := {
                source = #source s, encoding = #encoding s, versionMode = #versionMode s,
                version11 = #version11 s, reportComments = #reportComments s,
                maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
                maxSimpleKeyBytes = #maxSimpleKeyBytes s,
                buf = #buf s, pos = #pos s, baseOffset = #baseOffset s,
                line = #line s, col = #col s, eof = #eof s,
                streamStartProduced = #streamStartProduced s, done = #done s,
                tokens = qPush (#tokens s, (BlockEnd, mkSpan (#source s, p, p))),
                tokensTaken = #tokensTaken s,
                indent = prevIndent, indents = restIndents, flowLevel = #flowLevel s,
                flowKinds = #flowKinds s,
                simpleKeys = #simpleKeys s, allowSimpleKey = #allowSimpleKey s,
                adjacentValueAllowed = #adjacentValueAllowed s,
                lastEndedWithSpace = #lastEndedWithSpace s,
                lastTokenLine = #lastTokenLine s, hasTabOnIndent = #hasTabOnIndent s
              }
            in
              loop ()
            end
          else ()
        end
    in
      loop ()
    end

  fun addIndent (sc : scanner, col0 : int) : bool =
    let val s = !(#st sc) in
      if #flowLevel s = 0 andalso #indent s < col0 then
        let
          val () = checkDepth (sc, 1)
          val s2 = !(#st sc)
          val (indList, indD) = #indents s2
        in
          #st sc := {
            source = #source s2, encoding = #encoding s2, versionMode = #versionMode s2,
            version11 = #version11 s2, reportComments = #reportComments s2,
            maxDepth = #maxDepth s2, maxScalarBytes = #maxScalarBytes s2,
            maxSimpleKeyBytes = #maxSimpleKeyBytes s2,
            buf = #buf s2, pos = #pos s2, baseOffset = #baseOffset s2,
            line = #line s2, col = #col s2, eof = #eof s2,
            streamStartProduced = #streamStartProduced s2, done = #done s2,
            tokens = #tokens s2, tokensTaken = #tokensTaken s2,
            indent = col0, indents = (#indent s2 :: indList, indD + 1), flowLevel = #flowLevel s2,
            flowKinds = #flowKinds s2,
            simpleKeys = #simpleKeys s2, allowSimpleKey = #allowSimpleKey s2,
            adjacentValueAllowed = #adjacentValueAllowed s2,
            lastEndedWithSpace = #lastEndedWithSpace s2,
            lastTokenLine = #lastTokenLine s2, hasTabOnIndent = #hasTabOnIndent s2
          };
          true
        end
      else false
    end

  fun incFlowLevel (sc : scanner, isSeq : bool) : unit =
    let
      val () = checkDepth (sc, 1)
      val s = !(#st sc)
    in
      #st sc := {
        source = #source s, encoding = #encoding s, versionMode = #versionMode s,
        version11 = #version11 s, reportComments = #reportComments s,
        maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
        maxSimpleKeyBytes = #maxSimpleKeyBytes s,
        buf = #buf s, pos = #pos s, baseOffset = #baseOffset s,
        line = #line s, col = #col s, eof = #eof s,
        streamStartProduced = #streamStartProduced s, done = #done s,
        tokens = #tokens s, tokensTaken = #tokensTaken s,
        indent = #indent s, indents = #indents s, flowLevel = #flowLevel s + 1,
        flowKinds = isSeq :: #flowKinds s,
        simpleKeys = #simpleKeys s, allowSimpleKey = #allowSimpleKey s,
        adjacentValueAllowed = #adjacentValueAllowed s,
        lastEndedWithSpace = #lastEndedWithSpace s,
        lastTokenLine = #lastTokenLine s, hasTabOnIndent = #hasTabOnIndent s
      }
    end

  fun decFlowLevel (sc : scanner) : unit =
    let val s = !(#st sc) in
      if #flowLevel s > 0 then
        let
          val fl = #flowLevel s
          val nextKeys = List.filter (fn (lvl, _) => lvl < fl) (#simpleKeys s)
          val nextKinds = case #flowKinds s of _ :: ks => ks | [] => []
        in
          #st sc := {
            source = #source s, encoding = #encoding s, versionMode = #versionMode s,
            version11 = #version11 s, reportComments = #reportComments s,
            maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
            maxSimpleKeyBytes = #maxSimpleKeyBytes s,
            buf = #buf s, pos = #pos s, baseOffset = #baseOffset s,
            line = #line s, col = #col s, eof = #eof s,
            streamStartProduced = #streamStartProduced s, done = #done s,
            tokens = #tokens s, tokensTaken = #tokensTaken s,
            indent = #indent s, indents = #indents s, flowLevel = fl - 1,
            flowKinds = nextKinds,
            simpleKeys = nextKeys, allowSimpleKey = #allowSimpleKey s,
            adjacentValueAllowed = #adjacentValueAllowed s,
            lastEndedWithSpace = #lastEndedWithSpace s,
            lastTokenLine = #lastTokenLine s, hasTabOnIndent = #hasTabOnIndent s
          }
        end
      else ()
    end

  (* ---- Helper checks ---- *)

  fun checkDocBoundary (sc : scanner, ch : int) : bool =
    #col (!(#st sc)) = 1
    andalso peekByteAt (sc, 0) = ch
    andalso peekByteAt (sc, 1) = ch
    andalso peekByteAt (sc, 2) = ch
    andalso isBlankOrBreakOrEofAt (sc, 3)

  fun checkDocStart sc = checkDocBoundary (sc, Char.ord #"-")
  fun checkDocEnd sc = checkDocBoundary (sc, Char.ord #".")

  fun checkScalarLimit (sc : scanner, cb : CharBuf.t, extra : int) : unit =
    case #maxScalarBytes (!(#st sc)) of
      SOME lim =>
        if CharBuf.length cb + extra > lim then
          scanError (!(#st sc), YamlPos.Limit, "L005",
                     "scalar exceeds maxScalarBytes limit (" ^ Int.toString lim ^ ")")
        else ()
    | NONE => ()

  fun pushScalarStr (sc : scanner, cb : CharBuf.t, str : string) : unit =
    (checkScalarLimit (sc, cb, String.size str); CharBuf.pushString (cb, str))

  fun pushScalarChar (sc : scanner, cb : CharBuf.t, c : char) : unit =
    (checkScalarLimit (sc, cb, 1); CharBuf.pushChar (cb, c))

  (* ---- Whitespace & comment skipping ---- *)

  fun scanToNextToken (sc : scanner) : unit =
    let
      val s0 = !(#st sc)
      val sawSep = ref (#col s0 = 1 orelse #lastEndedWithSpace s0)
      val () = if #lastEndedWithSpace s0 then setLastEndedWithSpace (sc, false) else ()
      fun checkFlowLineIndent () =
        let
          val s = !(#st sc)
        in
          if #flowLevel s > 0 andalso #indent s >= 0 then
            let
              val spCount = ref 0
              fun countSp () =
                if peekByteAt (sc, 0) = 0x20 then
                  (spCount := !spCount + 1; sawSep := true; forwardAscii (sc, 1); countSp ())
                else ()
              val () = countSp ()
              fun skipTabs () =
                if peekByteAt (sc, 0) = 0x09 then
                  (sawSep := true; forwardAscii (sc, 1); skipTabs ())
                else ()
              val () = skipTabs ()
              val nextB = peekByteAt (sc, 0)
            in
              if nextB < 0 orelse isBreakAt (sc, 0) orelse nextB = Char.ord #"#" then ()
              else if !spCount <= #indent s then
                scanError (!(#st sc), YamlPos.Syntax, "F001",
                           "insufficient space indentation inside multiline flow collection")
              else ()
            end
          else ()
        end

      fun loop () =
        let
          val s = !(#st sc)
          val cpOpt = peekCpAt (sc, 0)
        in
          case cpOpt of
            NONE => ()
          | SOME (0xFEFF, len) =>
              (* BOM allowed at start of stream / line boundary outside scalars *)
              if #col s = 1 andalso #flowLevel s = 0 then
                (sawSep := true; forwardAscii (sc, len); loop ())
              else ()
          | SOME (0x20, _) =>
              let
                val b = #buf s
                val n = String.size b
                val p0 = #pos s
                fun skipSp i = if i < n andalso Char.ord (String.sub (b, i)) = 0x20 then skipSp (i + 1) else i
                val p1 = skipSp (p0 + 1)
              in
                sawSep := true; forwardAscii (sc, p1 - p0); loop ()
              end
          | SOME (0x09, _) =>
              let
                val fl = #flowLevel s
                val col0 = #col s - 1
                val () = sawSep := true
              in
                if fl > 0 orelse not (#allowSimpleKey s) then
                  (forwardAscii (sc, 1); loop ())
                else
                  (* Record tab seen in block line prefix; validate once next token is known *)
                  let
                    val () = if col0 <= #indent s orelse #col s = 1 orelse #hasTabOnIndent s then
                               setHasTabOnIndent (sc, true)
                             else setHasTabOnIndent (sc, true)
                  in
                    forwardAscii (sc, 1); loop ()
                  end
              end
          | SOME (0x23, _) =>
              if not (!sawSep) then
                scanError (s, YamlPos.Syntax, "C001", "expected whitespace before '#' comment")
              else
                (* Comment: runs to end of line *)
                let
                  val startP = curPos s
                  val isInline = (#col s > 1) andalso (#lastTokenLine s = #line s) andalso (#line s > 0)
                  val () = forwardAscii (sc, 1)
                  val cb = CharBuf.new 32
                  fun scanComment () =
                    if isBreakOrEofAt (sc, 0) then ()
                    else
                      let val (_, bytes) = forwardCp sc in
                        CharBuf.pushString (cb, bytes);
                        scanComment ()
                      end
                  val () = scanComment ()
                  val endP = curPos (!(#st sc))
                  val () =
                    if #reportComments (!(#st sc)) then
                      pushToken (sc, (Comment {text = CharBuf.toString cb, inline = isInline},
                                      mkSpan (#source s, startP, endP)))
                    else ()
                in
                  loop ()
                end
          | SOME _ =>
              if isBreakAt (sc, 0) then
                let
                  val _ = consumeLineBreak sc
                  val () = sawSep := true
                  val () =
                    if #flowLevel (!(#st sc)) = 0 then
                      setAllowSimpleKey (sc, true)
                    else
                      let val sCur = !(#st sc) in
                        if isFlowSeqAt (#flowKinds sCur, #flowLevel sCur, #flowLevel sCur) then
                          setAdjacentAllowed (sc, false)
                        else ();
                        checkFlowLineIndent ()
                      end
                in
                  loop ()
                end
              else ()
        end
    in
      loop ()
    end

  fun isUriChar (c : char) : bool =
    Ascii.isAlphaNum c
    orelse c = #"-" orelse c = #"#" orelse c = #";" orelse c = #"/"
    orelse c = #"?" orelse c = #":" orelse c = #"@" orelse c = #"&"
    orelse c = #"=" orelse c = #"+" orelse c = #"$" orelse c = #","
    orelse c = #"_" orelse c = #"." orelse c = #"!" orelse c = #"~"
    orelse c = #"*" orelse c = #"'" orelse c = #"(" orelse c = #")"
    orelse c = #"[" orelse c = #"]" orelse c = #"%"

  fun isTagChar (c : char) : bool =
    isUriChar c andalso c <> #"!" andalso c <> #"," andalso c <> #"["
    andalso c <> #"]" andalso c <> #"{" andalso c <> #"}"

  fun validateUriEscapes (sc : scanner, cat : YamlPos.error_category, code : string, s : string) : unit =
    let
      val n = String.size s
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i) in
            if not (isUriChar c) then
              scanError (!(#st sc), cat, code, "invalid URI character in tag")
            else if c = #"%" then
              if i + 2 >= n then
                scanError (!(#st sc), cat, code, "incomplete percent-escape in tag URI")
              else
                case (Ascii.hexVal (String.sub (s, i + 1)), Ascii.hexVal (String.sub (s, i + 2))) of
                  (SOME _, SOME _) => loop (i + 3)
                | _ => scanError (!(#st sc), cat, code, "invalid hex digits in tag URI percent-escape")
            else loop (i + 1)
          end
    in
      loop 0
    end

  (* ---- Directive scanning (%YAML, %TAG, reserved) ---- *)

  fun scanDirective (sc : scanner) : unit =
    let
      val startP = curPos (!(#st sc))
      val () = unwindIndent (sc, ~1)
      val () = removePossibleSimpleKey sc
      val () = setAllowSimpleKey (sc, false)
      val () = forwardAscii (sc, 1) (* consume '%' *)
      val nameCb = CharBuf.new 16
      fun scanName () =
        if isBlankOrBreakOrEofAt (sc, 0) then ()
        else
          let val (_, bytes) = forwardCp sc in
            CharBuf.pushString (nameCb, bytes);
            scanName ()
          end
      val () = scanName ()
      val dirName = CharBuf.toString nameCb
      val () =
        if String.size dirName = 0 then
          scanError (!(#st sc), YamlPos.Directive, "D001", "empty directive name after '%'")
        else ()
      fun skipInlineSpaces () =
        if isBlankAt (sc, 0) then (forwardAscii (sc, 1); skipInlineSpaces ()) else ()
      fun finishDirectiveLine () =
        let
          val () = skipInlineSpaces ()
          val b = peekByteAt (sc, 0)
        in
          if b = Char.ord #"#" then
            let
              fun skipToEol () =
                if isBreakOrEofAt (sc, 0) then ()
                else (ignore (forwardCp sc); skipToEol ())
            in
              skipToEol ();
              ignore (consumeLineBreak sc)
            end
          else if isBreakOrEofAt (sc, 0) then
            ignore (consumeLineBreak sc)
          else
            scanError (!(#st sc), YamlPos.Directive, "D002", "unexpected trailing content after directive")
        end
      fun parseDecimalDigits () =
        let
          val cb = CharBuf.new 8
          fun loop () =
            case peekCharAt (sc, 0) of
              SOME c => if Ascii.isDigit c then (forwardAscii (sc, 1); CharBuf.pushChar (cb, c); loop ()) else ()
            | NONE => ()
          val () = loop ()
          val s = CharBuf.toString cb
        in
          if String.size s = 0 then
            scanError (!(#st sc), YamlPos.Directive, "D003", "expected decimal digits in %YAML directive")
          else
            (case (Int.fromString s handle Overflow => NONE) of
               SOME n => n
             | NONE => scanError (!(#st sc), YamlPos.Directive, "D003", "invalid version number in %YAML directive"))
        end
    in
      if dirName = "YAML" then
        let
          val () =
            if not (isBlankAt (sc, 0)) then
              scanError (!(#st sc), YamlPos.Directive, "D004", "expected whitespace after %YAML")
            else ()
          val () = skipInlineSpaces ()
          val major = parseDecimalDigits ()
          val () =
            if peekByteAt (sc, 0) <> Char.ord #"." then
              scanError (!(#st sc), YamlPos.Directive, "D005", "expected '.' in %YAML version")
            else forwardAscii (sc, 1)
          val minor = parseDecimalDigits ()
          val () =
            if not (isBlankOrBreakOrEofAt (sc, 0)) then
              scanError (!(#st sc), YamlPos.Directive, "D006", "expected whitespace after %YAML version")
            else ()
          val () =
            if major <> 1 then
              scanError (!(#st sc), YamlPos.Directive, "D007",
                         "unsupported YAML major version " ^ Int.toString major)
            else ()
          val () =
            case #versionMode (!(#st sc)) of
              YamlConfig.Auto1_1 => setVersion11 (sc, minor = 1)
            | _ => ()
          val endP = curPos (!(#st sc))
          val () = finishDirectiveLine ()
        in
          pushToken (sc, (VersionDirective (major, minor), mkSpan (#source (!(#st sc)), startP, endP)))
        end
      else if dirName = "TAG" then
        let
          val () =
            if not (isBlankAt (sc, 0)) then
              scanError (!(#st sc), YamlPos.Directive, "D008", "expected whitespace after %TAG")
            else ()
          val () = skipInlineSpaces ()
          (* Scan tag handle: '!' | '!!' | '!' word-char+ '!' *)
          val () =
            if peekByteAt (sc, 0) <> Char.ord #"!" then
              scanError (!(#st sc), YamlPos.Directive, "D009", "expected '!' starting tag handle in %TAG")
            else ()
          val hCb = CharBuf.new 16
          val () = (forwardAscii (sc, 1); CharBuf.pushChar (hCb, #"!"))
          val () =
            if isBlankAt (sc, 0) then ()
            else
              let
                fun scanHandle () =
                  case peekCharAt (sc, 0) of
                    SOME #"!" => (forwardAscii (sc, 1); CharBuf.pushChar (hCb, #"!"))
                  | SOME c =>
                      if Ascii.isAlphaNum c orelse c = #"-" then
                        (forwardAscii (sc, 1); CharBuf.pushChar (hCb, c); scanHandle ())
                      else
                        scanError (!(#st sc), YamlPos.Directive, "D010", "invalid character in %TAG handle")
                  | NONE => scanError (!(#st sc), YamlPos.Directive, "D010", "unterminated %TAG handle")
              in
                scanHandle ()
              end
          val handleName = CharBuf.toString hCb
          val () =
            if not (isBlankAt (sc, 0)) then
              scanError (!(#st sc), YamlPos.Directive, "D011", "expected whitespace after %TAG handle")
            else ()
          val () = skipInlineSpaces ()
          val pCb = CharBuf.new 32
          fun scanPrefix () =
            if isBlankOrBreakOrEofAt (sc, 0) then ()
            else
              let val (_, bytes) = forwardCp sc in
                CharBuf.pushString (pCb, bytes);
                scanPrefix ()
              end
          val () = scanPrefix ()
          val prefix = CharBuf.toString pCb
          val () =
            if String.size prefix = 0 then
              scanError (!(#st sc), YamlPos.Directive, "D012", "empty prefix in %TAG directive")
            else if String.sub (prefix, 0) <> #"!" andalso not (isTagChar (String.sub (prefix, 0))) then
              scanError (!(#st sc), YamlPos.Directive, "D012", "invalid leading character in %TAG prefix")
            else
              validateUriEscapes (sc, YamlPos.Directive, "D012", prefix)
          val endP = curPos (!(#st sc))
          val () = finishDirectiveLine ()
        in
          pushToken (sc, (TagDirective (handleName, prefix), mkSpan (#source (!(#st sc)), startP, endP)))
        end
      else
        (* Reserved directive: YAML 1.2.2 section 6.8 allows only before '---';
           emit token so parser rejects misplaced directives or directives without '---'. *)
        let
          fun skipLine () =
            if isBreakOrEofAt (sc, 0) then ()
            else (ignore (forwardCp sc); skipLine ())
          val () = skipLine ()
          val endP = curPos (!(#st sc))
          val _ = consumeLineBreak sc
        in
          pushToken (sc, (ReservedDirective dirName, mkSpan (#source (!(#st sc)), startP, endP)))
        end
    end

  (* ---- Anchor & Alias scanning ---- *)

  fun scanAnchorOrAlias (sc : scanner, isAnchor : bool) : unit =
    let
      val () = savePossibleSimpleKey sc
      val () = setAllowSimpleKey (sc, false)
      val startP = curPos (!(#st sc))
      val () = forwardAscii (sc, 1) (* consume '&' or '*' *)
      val cb = CharBuf.new 16
      fun loop () =
        if isBlankOrBreakOrEofAt (sc, 0) then ()
        else
          let val b = peekByteAt (sc, 0) in
            if isFlowIndicatorByte b then ()
            else
              let val (_, bytes) = forwardCp sc in
                CharBuf.pushString (cb, bytes);
                loop ()
              end
          end
      val () = loop ()
      val name = CharBuf.toString cb
      val () =
        if String.size name = 0 then
          scanError (!(#st sc), if isAnchor then YamlPos.Anchor else YamlPos.Alias, "A001",
                     if isAnchor then "empty anchor name after '&'" else "empty alias name after '*'")
        else ()
      val endP = curPos (!(#st sc))
      val tok = if isAnchor then Anchor name else Alias name
    in
      pushToken (sc, (tok, mkSpan (#source (!(#st sc)), startP, endP)))
    end

  (* ---- Tag scanning (!, !!, !local, !handle!suffix, !<verbatim>) ---- *)

  fun percentDecode (sc : scanner, s : string) : string =
    let
      val n = String.size s
      val cb = CharBuf.new n
      fun loop i =
        if i >= n then CharBuf.toString cb
        else if String.sub (s, i) = #"%" then
          if i + 2 >= n then
            scanError (!(#st sc), YamlPos.Tag, "T001", "incomplete percent-escape in tag")
          else
            case (Ascii.hexVal (String.sub (s, i + 1)), Ascii.hexVal (String.sub (s, i + 2))) of
              (SOME hi, SOME lo) =>
                (CharBuf.pushChar (cb, Char.chr (hi * 16 + lo)); loop (i + 3))
            | _ => scanError (!(#st sc), YamlPos.Tag, "T001", "invalid hex digits in tag percent-escape")
        else (CharBuf.pushChar (cb, String.sub (s, i)); loop (i + 1))
      val decoded = loop 0
      val () =
        if not (Utf8.isValid decoded) then
          scanError (!(#st sc), YamlPos.Tag, "T002", "percent-decoded tag suffix is not valid UTF-8")
        else ()
    in
      decoded
    end

  fun scanTag (sc : scanner) : unit =
    let
      val () = savePossibleSimpleKey sc
      val () = setAllowSimpleKey (sc, false)
      val startP = curPos (!(#st sc))
      val () = forwardAscii (sc, 1) (* consume '!' *)
    in
      if peekByteAt (sc, 0) = Char.ord #"<" then
        (* Verbatim tag !<uri> *)
        let
          val () = forwardAscii (sc, 1)
          val cb = CharBuf.new 32
          fun loop () =
            case peekCharAt (sc, 0) of
              SOME #">" => forwardAscii (sc, 1)
            | SOME c =>
                if isUriChar c then
                  (forwardAscii (sc, 1); CharBuf.pushChar (cb, c); loop ())
                else scanError (!(#st sc), YamlPos.Tag, "T003", "invalid character in verbatim tag")
            | NONE => scanError (!(#st sc), YamlPos.Tag, "T004", "unterminated verbatim tag")
          val () = loop ()
          val uri = CharBuf.toString cb
          val () =
            if String.size uri = 0 orelse uri = "!" then
              scanError (!(#st sc), YamlPos.Tag, "T005", "empty or invalid verbatim tag")
            else
              validateUriEscapes (sc, YamlPos.Tag, "T001", uri)
          val () =
            if not (isBlankOrBreakOrEofAt (sc, 0)) andalso
               not (#flowLevel (!(#st sc)) > 0 andalso isFlowIndicatorByte (peekByteAt (sc, 0))) then
              scanError (!(#st sc), YamlPos.Tag, "T006", "expected whitespace after verbatim tag")
            else ()
          val endP = curPos (!(#st sc))
        in
          pushToken (sc, (Tag ("", uri), mkSpan (#source (!(#st sc)), startP, endP)))
        end
      else if isBlankOrBreakOrEofAt (sc, 0) then
        (* Non-specific tag '!' *)
        let val endP = curPos (!(#st sc)) in
          pushToken (sc, (Tag ("!", ""), mkSpan (#source (!(#st sc)), startP, endP)))
        end
      else
        (* Either '!!suffix', '!handle!suffix', or '!suffix' *)
        let
          val cb = CharBuf.new 24
          val sawBang = ref false
          fun scanFirst () =
            if isBlankOrBreakOrEofAt (sc, 0) then ()
            else
              case peekCharAt (sc, 0) of
                SOME #"!" => (sawBang := true; forwardAscii (sc, 1))
              | SOME c =>
                  if isTagChar c then (forwardAscii (sc, 1); CharBuf.pushChar (cb, c); scanFirst ())
                  else if #flowLevel (!(#st sc)) > 0 andalso isFlowIndicatorByte (Char.ord c) then ()
                  else scanError (!(#st sc), YamlPos.Tag, "T007", "invalid character in tag")
              | NONE => ()
          val () = scanFirst ()
          val part1 = CharBuf.toString cb
          val (handleName, rawSuffix) =
            if !sawBang then
              let
                (* Validate handle characters (alnum or '-') *)
                val () =
                  if not (CharVector.all (fn c => Ascii.isAlphaNum c orelse c = #"-") part1) then
                    scanError (!(#st sc), YamlPos.Tag, "T008", "invalid character in named tag handle")
                  else ()
                val sCb = CharBuf.new 24
                fun scanSuf () =
                  if isBlankOrBreakOrEofAt (sc, 0) then ()
                  else
                    case peekCharAt (sc, 0) of
                      SOME c =>
                        if isTagChar c then (forwardAscii (sc, 1); CharBuf.pushChar (sCb, c); scanSuf ())
                        else if #flowLevel (!(#st sc)) > 0 andalso isFlowIndicatorByte (Char.ord c) then ()
                        else scanError (!(#st sc), YamlPos.Tag, "T007", "invalid character in tag suffix")
                    | NONE => ()
                val () = scanSuf ()
                val suf = CharBuf.toString sCb
                val () =
                  if String.size suf = 0 then
                    scanError (!(#st sc), YamlPos.Tag, "T009", "empty suffix after tag handle")
                  else ()
              in
                ("!" ^ part1 ^ "!", suf)
              end
            else
              ("!", part1)
          val suffix = percentDecode (sc, rawSuffix)
          val endP = curPos (!(#st sc))
        in
          pushToken (sc, (Tag (handleName, suffix), mkSpan (#source (!(#st sc)), startP, endP)))
        end
    end

  (* ---- Block scalar scanning ('|' literal and '>' folded) ---- *)

  fun scanBlockScalar (sc : scanner, isFolded : bool) : unit =
    let
      val () = removePossibleSimpleKey sc
      val () = setAllowSimpleKey (sc, true)
      val startP = curPos (!(#st sc))
      val () = forwardAscii (sc, 1) (* consume '|' or '>' *)

      (* Parse optional chomping indicator (- / +) and indentation digit (1..9) in either order *)
      val chomp = ref YamlSchema.Clip
      val explicitIndent = ref (NONE : int option)
      val () =
        let
          fun parseChomp () =
            case peekCharAt (sc, 0) of
              SOME #"-" => (chomp := YamlSchema.Strip; forwardAscii (sc, 1); true)
            | SOME #"+" => (chomp := YamlSchema.Keep; forwardAscii (sc, 1); true)
            | _ => false
          fun parseIndent () =
            case peekCharAt (sc, 0) of
              SOME #"0" => scanError (!(#st sc), YamlPos.Syntax, "B001", "block scalar indentation indicator cannot be 0")
            | SOME c =>
                if c >= #"1" andalso c <= #"9" then
                  (explicitIndent := SOME (Char.ord c - Char.ord #"0"); forwardAscii (sc, 1); true)
                else false
            | NONE => false
        in
          if parseChomp () then ignore (parseIndent ())
          else if parseIndent () then ignore (parseChomp ())
          else ()
        end

      val headerEndPos = curPos (!(#st sc))

      (* Require whitespace before optional comment on header line *)
      val sawSpace = ref false
      val () =
        let
          fun skipWs () =
            if isBlankAt (sc, 0) then (sawSpace := true; forwardAscii (sc, 1); skipWs ()) else ()
        in
          skipWs ();
          if peekByteAt (sc, 0) = Char.ord #"#" then
            (if not (!sawSpace) then
               scanError (!(#st sc), YamlPos.Syntax, "B002", "expected whitespace before comment on block scalar header")
             else ();
             let
               fun skipC () =
                 if isBreakOrEofAt (sc, 0) then ()
                 else (ignore (forwardCp sc); skipC ())
             in skipC () end)
          else ();
          if not (isBreakOrEofAt (sc, 0)) then
            scanError (!(#st sc), YamlPos.Syntax, "B003", "unexpected content on block scalar header line")
          else ();
          ignore (consumeLineBreak sc)
        end

      val lastContentEndPos = ref headerEndPos
      val lastBreakBeforePos = ref headerEndPos
      val parentIndent = #indent (!(#st sc))
      val minIndent = Int.max (1, parentIndent + 1)
      val contentIndent = ref 0
      val leadingBreaks = CharBuf.new 16

      (* Determine content indentation *)
      val () =
        case !explicitIndent of
          SOME m =>
            let val base = Int.max (0, parentIndent) in
              contentIndent := base + m
            end
        | NONE =>
            (* Scan empty/space-only lines to auto-detect indentation *)
            let
              val maxEmptySpaces = ref 0
              fun detect () =
                let
                  val spaces = ref 0
                  fun countSp () =
                    if peekByteAt (sc, 0) = 0x20 then
                      (spaces := !spaces + 1; forwardAscii (sc, 1); countSp ())
                    else ()
                  val () = countSp ()
                in
                  if isBreakAt (sc, 0) then
                    (if !spaces > !maxEmptySpaces then maxEmptySpaces := !spaces else ();
                     lastBreakBeforePos := curPos (!(#st sc));
                     pushScalarStr (sc, leadingBreaks, consumeLineBreak sc);
                     detect ())
                  else if peekByteAt (sc, 0) < 0 then
                    (if !spaces > !maxEmptySpaces then maxEmptySpaces := !spaces else ();
                     contentIndent := Int.max (minIndent, !maxEmptySpaces))
                  else
                    let
                      val sp = !spaces
                      val minAuto = if parentIndent < 0 then 0 else parentIndent + 1
                    in
                      if sp = 0 andalso (checkDocStart sc orelse checkDocEnd sc) then
                        contentIndent := Int.max (minIndent, !maxEmptySpaces)
                      else if sp < minAuto then
                        if peekByteAt (sc, 0) = 0x09 then
                          scanError (!(#st sc), YamlPos.Syntax, "B006",
                                     "tab character cannot be used for block scalar indentation")
                        else
                          contentIndent := Int.max (minIndent, !maxEmptySpaces)
                      else if sp < !maxEmptySpaces then
                        scanError (!(#st sc), YamlPos.Syntax, "B004",
                                   "leading empty line has more spaces than first non-empty line of block scalar")
                      else
                        contentIndent := sp
                    end
                end
            in
              detect ()
            end

      val indentN = !contentIndent
      val outCb = CharBuf.new 64
      val trailingBreaks = CharBuf.new 16
      val () = pushScalarStr (sc, trailingBreaks, CharBuf.toString leadingBreaks)
      val hadContent = ref false
      val prevMoreIndented = ref false
      val prevLineBreak = ref ""

      fun atDocMarkerAtCol0 () =
        indentN = 0 andalso (checkDocStart sc orelse checkDocEnd sc)

      fun consumeIndentSpaces () =
        let
          fun loop () =
            if #col (!(#st sc)) - 1 < indentN andalso peekByteAt (sc, 0) = 0x20 then
              (forwardAscii (sc, 1); loop ())
            else ()
        in
          loop ()
        end

      fun scanLines () =
        let
          val () = consumeIndentSpaces ()
          val curCol0 = #col (!(#st sc)) - 1
        in
          if peekByteAt (sc, 0) < 0 then ()
          else if atDocMarkerAtCol0 () then ()
          else if curCol0 < indentN then
            (* If this line is empty (only spaces < indentN before line break), it is an empty line of the scalar *)
            if isBreakAt (sc, 0) then
              (lastBreakBeforePos := curPos (!(#st sc));
               pushScalarStr (sc, trailingBreaks, consumeLineBreak sc);
               scanLines ())
            else
              (* Dedented non-empty line ends block scalar! *)
              ()
          else
            (* Line is at or past indentN *)
            if isBreakAt (sc, 0) then
              (* All-spaces empty line with >= indentN spaces: spaces past indentN are content! *)
              (lastBreakBeforePos := curPos (!(#st sc));
               pushScalarStr (sc, trailingBreaks, consumeLineBreak sc);
               scanLines ())
            else
              let
                val isMoreIndented =
                  isFolded andalso (peekByteAt (sc, 0) = 0x20 orelse peekByteAt (sc, 0) = 0x09)
                (* Flush pending breaks before this content line *)
                val tb = CharBuf.toString trailingBreaks
                val () = CharBuf.clear trailingBreaks
                val () =
                  if not (!hadContent) then
                    pushScalarStr (sc, outCb, tb)
                  else if isFolded then
                    let
                      val prevBreak = !prevLineBreak
                    in
                      if !prevMoreIndented orelse isMoreIndented then
                        (pushScalarStr (sc, outCb, prevBreak);
                         pushScalarStr (sc, outCb, tb))
                      else if String.size tb = 0 then
                        (* Single break between normal folded lines -> single space *)
                        pushScalarChar (sc, outCb, #" ")
                      else
                        (* Multiple breaks -> preserve extra breaks *)
                        pushScalarStr (sc, outCb, tb)
                    end
                  else
                    (pushScalarStr (sc, outCb, !prevLineBreak);
                     pushScalarStr (sc, outCb, tb))

                (* Read line content *)
                fun readLineContent () =
                  if isBreakOrEofAt (sc, 0) then ()
                  else
                    let val (_, bytes) = forwardCp sc in
                      pushScalarStr (sc, outCb, bytes);
                      readLineContent ()
                    end
                val () = readLineContent ()
                val posNow = curPos (!(#st sc))
                val () = lastContentEndPos := posNow
                val () = lastBreakBeforePos := posNow
                val () = hadContent := true
                val () = prevMoreIndented := isMoreIndented
                val brk = consumeLineBreak sc
                val () = prevLineBreak := brk
              in
                if String.size brk > 0 then scanLines () else ()
              end
        end

      val () = scanLines ()

      (* Apply chomping to final breaks *)
      val () =
        case !chomp of
          YamlSchema.Strip => ()
        | YamlSchema.Clip =>
            if !hadContent then
              if String.size (!prevLineBreak) > 0 then
                pushScalarStr (sc, outCb, !prevLineBreak)
              else
                pushScalarStr (sc, outCb, "\n")
            else ()
        | YamlSchema.Keep =>
            (if !hadContent then
               pushScalarStr (sc, outCb, if String.size (!prevLineBreak) > 0 then !prevLineBreak else "\n")
             else ();
             pushScalarStr (sc, outCb, CharBuf.toString trailingBreaks))

      val endP =
        case !chomp of
          YamlSchema.Keep => !lastBreakBeforePos
        | _ => !lastContentEndPos
      val () = if #col (!(#st sc)) > 1 then setLastEndedWithSpace (sc, true) else ()
      val style = if isFolded then YamlSchema.Folded else YamlSchema.Literal
    in
      pushToken (sc, (Scalar {
        value = CharBuf.toString outCb,
        style = style,
        chomp = !chomp,
        plainImplicit = false,
        quotedImplicit = true
      }, mkSpan (#source (!(#st sc)), startP, endP)))
    end

  (* ---- Flow scalar scanning (single-quoted '...' and double-quoted "...") ---- *)

  fun scanHexRaw (sc : scanner, count : int) : int =
    let
      fun loop (k, acc) =
        if k = 0 then acc
        else
          case peekCharAt (sc, 0) of
            SOME c =>
              (case Ascii.hexVal c of
                 SOME d => (forwardAscii (sc, 1); loop (k - 1, acc * 16 + d))
               | NONE => scanError (!(#st sc), YamlPos.Lexical, "L006", "invalid hex digit in escape sequence"))
          | NONE => scanError (!(#st sc), YamlPos.Lexical, "L006", "truncated hex escape sequence")
    in
      loop (count, 0)
    end

  fun scanHexEscape (sc : scanner, count : int) : int =
    let val cp = scanHexRaw (sc, count) in
      if not (Utf8.isScalar cp) then
        scanError (!(#st sc), YamlPos.Lexical, "L007", "escaped code point is not a valid Unicode scalar")
      else cp
    end

  (* Decode \uXXXX with RFC 8259 UTF-16 surrogate pair support (\uD800..\uDBFF\uDC00..\uDFFF) *)
  fun scanU4Escape (sc : scanner) : int =
    let val u1 = scanHexRaw (sc, 4) in
      if u1 >= 0xD800 andalso u1 <= 0xDBFF then
        if peekByteAt (sc, 0) = Char.ord #"\\" andalso peekByteAt (sc, 1) = Char.ord #"u" then
          let
            val () = forwardAscii (sc, 2)
            val u2 = scanHexRaw (sc, 4)
          in
            if u2 >= 0xDC00 andalso u2 <= 0xDFFF then
              0x10000 + (u1 - 0xD800) * 0x400 + (u2 - 0xDC00)
            else
              scanError (!(#st sc), YamlPos.Lexical, "L007", "high surrogate not followed by valid low surrogate")
          end
        else
          scanError (!(#st sc), YamlPos.Lexical, "L007", "lone high surrogate in \\u escape")
      else if u1 >= 0xDC00 andalso u1 <= 0xDFFF then
        scanError (!(#st sc), YamlPos.Lexical, "L007", "lone low surrogate in \\u escape")
      else u1
    end

  fun scanFlowScalar (sc : scanner, isDouble : bool) : unit =
    let
      val () = savePossibleSimpleKeyWith (sc, true)
      val () = setAllowSimpleKey (sc, false)
      val startP = curPos (!(#st sc))
      val quoteByte = if isDouble then Char.ord #"\"" else Char.ord #"'"
      val () = forwardAscii (sc, 1) (* consume opening quote *)
      val outCb = CharBuf.new 32
      val spacesCb = CharBuf.new 16
      val breaksCb = CharBuf.new 16

      fun flushSpaces () =
        if CharBuf.length spacesCb > 0 then
          (pushScalarStr (sc, outCb, CharBuf.toString spacesCb); CharBuf.clear spacesCb)
        else ()

      fun checkQuotedLineIndent () =
        let
          val s = !(#st sc)
          val spCount = ref 0
          fun countSp () =
            if peekByteAt (sc, 0) = 0x20 then
              (spCount := !spCount + 1; forwardAscii (sc, 1); countSp ())
            else ()
          val () = countSp ()
          val b = peekByteAt (sc, 0)
        in
          if b < 0 orelse isBreakAt (sc, 0) then ()
          else if #indent s >= 0 andalso !spCount <= #indent s then
            scanError (!(#st sc), YamlPos.Syntax, "Q003",
                       "insufficient space indentation inside multiline quoted scalar")
          else
            let
              fun skipMoreBlank () =
                if isBlankAt (sc, 0) then (forwardAscii (sc, 1); skipMoreBlank ()) else ()
            in
              skipMoreBlank ()
            end
        end

      fun scanMultilineBreak () =
        let
          val _ = consumeLineBreak sc
          val () = CharBuf.clear spacesCb
          val () = CharBuf.clear breaksCb
          val extraBreaks = ref 0
          fun skipFollowing () =
            let
              val () = checkQuotedLineIndent ()
              val () =
                if checkDocStart sc orelse checkDocEnd sc then
                  scanError (!(#st sc), YamlPos.Syntax, "Q001", "document marker inside quoted scalar")
                else ()
            in
              if isBreakAt (sc, 0) then
                (pushScalarStr (sc, breaksCb, consumeLineBreak sc);
                 extraBreaks := !extraBreaks + 1;
                 skipFollowing ())
              else ()
            end
          val () = skipFollowing ()
        in
          if !extraBreaks = 0 then pushScalarChar (sc, outCb, #" ")
          else pushScalarStr (sc, outCb, CharBuf.toString breaksCb)
        end

      fun loop () =
        let val b = peekByteAt (sc, 0) in
          if b < 0 then
            scanError (!(#st sc), YamlPos.Syntax, "Q002", "unterminated quoted scalar")
          else if checkDocStart sc orelse checkDocEnd sc then
            scanError (!(#st sc), YamlPos.Syntax, "Q001", "document marker inside quoted scalar")
          else if b = quoteByte then
            if (not isDouble) andalso peekByteAt (sc, 1) = quoteByte then
              (flushSpaces (); forwardAscii (sc, 2); pushScalarChar (sc, outCb, #"'"); loop ())
            else
              (flushSpaces (); forwardAscii (sc, 1))
          else if b = 0x20 orelse b = 0x09 then
            (forwardAscii (sc, 1); pushScalarChar (sc, spacesCb, Char.chr b); loop ())
          else if isBreakAt (sc, 0) then
            (scanMultilineBreak (); loop ())
          else if isDouble andalso b = Char.ord #"\\" then
            let
              val () = flushSpaces ()
              val () = forwardAscii (sc, 1)
            in
              if isBreakAt (sc, 0) then
                (* Escaped line break (YAML 1.2.2 [112] s-double-escaped): consume break
                   and convert each subsequent l-empty line directly to a line feed. *)
                let
                  val _ = consumeLineBreak sc
                  fun skipEscapedEmpty () =
                    let
                      val () = checkQuotedLineIndent ()
                      val () =
                        if checkDocStart sc orelse checkDocEnd sc then
                          scanError (!(#st sc), YamlPos.Syntax, "Q001", "document marker inside quoted scalar")
                        else ()
                    in
                      if isBreakAt (sc, 0) then
                        (pushScalarStr (sc, outCb, consumeLineBreak sc);
                         skipEscapedEmpty ())
                      else ()
                    end
                  val () = skipEscapedEmpty ()
                in
                  loop ()
                end
              else
                case peekCharAt (sc, 0) of
                  NONE => scanError (!(#st sc), YamlPos.Lexical, "L008", "unterminated escape in double-quoted scalar")
                | SOME c =>
                    let
                      val () = forwardAscii (sc, 1)
                      val () =
                        case c of
                          #"0" => pushScalarChar (sc, outCb, Char.chr 0)
                        | #"a" => pushScalarChar (sc, outCb, Char.chr 7)
                        | #"b" => pushScalarChar (sc, outCb, Char.chr 8)
                        | #"t" => pushScalarChar (sc, outCb, Char.chr 9)
                        | #"\t" => pushScalarChar (sc, outCb, Char.chr 9)
                        | #"n" => pushScalarChar (sc, outCb, Char.chr 10)
                        | #"v" => pushScalarChar (sc, outCb, Char.chr 11)
                        | #"f" => pushScalarChar (sc, outCb, Char.chr 12)
                        | #"r" => pushScalarChar (sc, outCb, Char.chr 13)
                        | #"e" => pushScalarChar (sc, outCb, Char.chr 27)
                        | #" " => pushScalarChar (sc, outCb, #" ")
                        | #"\"" => pushScalarChar (sc, outCb, #"\"")
                        | #"/" => pushScalarChar (sc, outCb, #"/")
                        | #"\\" => pushScalarChar (sc, outCb, #"\\")
                        | #"N" => pushScalarStr (sc, outCb, Utf8.encode 0x85)
                        | #"_" => pushScalarStr (sc, outCb, Utf8.encode 0xA0)
                        | #"L" => pushScalarStr (sc, outCb, Utf8.encode 0x2028)
                        | #"P" => pushScalarStr (sc, outCb, Utf8.encode 0x2029)
                        | #"x" => pushScalarStr (sc, outCb, Utf8.encode (scanHexEscape (sc, 2)))
                        | #"u" => pushScalarStr (sc, outCb, Utf8.encode (scanU4Escape sc))
                        | #"U" => pushScalarStr (sc, outCb, Utf8.encode (scanHexEscape (sc, 8)))
                        | _ => scanError (!(#st sc), YamlPos.Lexical, "L009",
                                          "unknown escape sequence '\\" ^ String.str c ^ "'")
                    in
                      loop ()
                    end
            end
          else
            let
              val () = flushSpaces ()
              val sNow = !(#st sc)
              val buf = #buf sNow
              val bufLen = String.size buf
              val p0 = #pos sNow
              fun fastQ i =
                if i >= bufLen then i
                else
                  let val c = Char.ord (String.sub (buf, i)) in
                    if c >= 0x21 andalso c <= 0x7E andalso c <> quoteByte
                       andalso (not isDouble orelse c <> Char.ord #"\\") then
                      fastQ (i + 1)
                    else i
                  end
              val p1 = fastQ p0
            in
              if p1 > p0 andalso (p1 < bufLen orelse #eof sNow) then
                (forwardAscii (sc, p1 - p0);
                 pushScalarStr (sc, outCb, String.substring (buf, p0, p1 - p0));
                 loop ())
              else
                let val (_, bytes) = forwardCpJson (sc, isDouble) in
                  pushScalarStr (sc, outCb, bytes);
                  loop ()
                end
            end
        end

      val () = loop ()
      val endP = curPos (!(#st sc))
      val () =
        if #flowLevel (!(#st sc)) > 0 then
          setAdjacentAllowed (sc, true)
        else ()
    in
      pushToken (sc, (Scalar {
        value = CharBuf.toString outCb,
        style = if isDouble then YamlSchema.DoubleQuoted else YamlSchema.SingleQuoted,
        chomp = YamlSchema.Clip,
        plainImplicit = false,
        quotedImplicit = true
      }, mkSpan (#source (!(#st sc)), startP, endP)))
    end

  (* ---- Plain scalar scanning ---- *)

  fun scanPlainScalar (sc : scanner) : unit =
    let
      val () = savePossibleSimpleKey sc
      val () = setAllowSimpleKey (sc, false)
      val startP = curPos (!(#st sc))
      val fl = #flowLevel (!(#st sc))
      val minIndent = #indent (!(#st sc)) + 1
      val outCb = CharBuf.new 32
      val spacesCb = CharBuf.new 16
      val breaksCb = CharBuf.new 16
      val breakCount = ref 0
      val firstBreakLen = ref 0
      val endPosRef = ref startP

      fun flushPendingBreaks () =
        if !breakCount > 0 orelse CharBuf.length spacesCb > 0 then
          let
            val brks = CharBuf.toString breaksCb
            val spcs = CharBuf.toString spacesCb
            val bc = !breakCount
            val fbl = !firstBreakLen
            val () = CharBuf.clear breaksCb
            val () = CharBuf.clear spacesCb
            val () = breakCount := 0
            val () = firstBreakLen := 0
          in
            if bc > 0 then
              if bc = 1 then pushScalarChar (sc, outCb, #" ")
              else pushScalarStr (sc, outCb, String.extract (brks, fbl, NONE))
            else
              pushScalarStr (sc, outCb, spcs)
          end
        else ()

      fun loop () =
        let
          val () =
            if checkDocStart sc orelse checkDocEnd sc then ()
            else
              let
                fun scanChars () =
                  let
                    val sNow = !(#st sc)
                    val buf = #buf sNow
                    val bufLen = String.size buf
                    val p0 = #pos sNow
                    (* Fast-path scan of safe ASCII plain characters in one contiguous slice *)
                    fun fastAscii i =
                      if i >= bufLen then i
                      else
                        let val b = Char.ord (String.sub (buf, i)) in
                          if b >= 0x21 andalso b <= 0x7E andalso b <> Char.ord #":"
                             andalso (fl = 0 orelse not (isFlowIndicatorByte b)) then
                            fastAscii (i + 1)
                          else i
                        end
                    val p1 = fastAscii p0
                  in
                    if p1 > p0 andalso (p1 < bufLen orelse #eof sNow) then
                      let
                        val chunk = String.substring (buf, p0, p1 - p0)
                      in
                        flushPendingBreaks ();
                        forwardAscii (sc, p1 - p0);
                        pushScalarStr (sc, outCb, chunk);
                        endPosRef := curPos (!(#st sc));
                        scanChars ()
                      end
                    else
                      let val b = peekByteAt (sc, 0) in
                        if b < 0 orelse isBreakAt (sc, 0) then ()
                        else if b = 0x20 orelse b = 0x09 then ()
                        else if b = Char.ord #":" andalso
                                (isBlankOrBreakOrEofAt (sc, 1)
                                 orelse (fl > 0 andalso isFlowIndicatorByte (peekByteAt (sc, 1)))) then ()
                        else if fl > 0 andalso isFlowIndicatorByte b then ()
                        else
                          let val (_, bytes) = forwardCp sc in
                            flushPendingBreaks ();
                            pushScalarStr (sc, outCb, bytes);
                            endPosRef := curPos (!(#st sc));
                            scanChars ()
                          end
                      end
                  end
                val () = scanChars ()

                (* Scan trailing whitespace & possible multiline continuation *)
                fun scanSpaces () =
                  let val b = peekByteAt (sc, 0) in
                    if b = 0x20 orelse b = 0x09 then
                      (forwardAscii (sc, 1); pushScalarChar (sc, spacesCb, Char.chr b); scanSpaces ())
                    else if isBreakAt (sc, 0) then
                      let
                        val brk = consumeLineBreak sc
                        val () = CharBuf.clear spacesCb
                        val () = if !breakCount = 0 then firstBreakLen := String.size brk else ()
                        val () = breakCount := !breakCount + 1
                        val () = pushScalarStr (sc, breaksCb, brk)
                      in
                        if checkDocStart sc orelse checkDocEnd sc then ()
                        else
                          let
                            val spCount = ref 0
                            fun skipSpaces () =
                              if peekByteAt (sc, 0) = 0x20 then
                                (spCount := !spCount + 1; forwardAscii (sc, 1); skipSpaces ())
                              else ()
                            val () = skipSpaces ()
                            val () =
                              if fl > 0 then
                                let
                                  fun skipTabs () =
                                    if peekByteAt (sc, 0) = 0x09 then (forwardAscii (sc, 1); skipTabs ())
                                    else ()
                                  val () = skipTabs ()
                                  val nb = peekByteAt (sc, 0)
                                  val ind = #indent (!(#st sc))
                                in
                                  if nb >= 0 andalso not (isBreakAt (sc, 0)) andalso nb <> Char.ord #"#"
                                     andalso ind >= 0 andalso !spCount <= ind then
                                    scanError (!(#st sc), YamlPos.Syntax, "F001",
                                               "insufficient space indentation inside multiline flow scalar")
                                  else ()
                                end
                              else ()
                          in
                            if isBreakAt (sc, 0) then scanSpaces ()
                            else ()
                          end
                      end
                    else ()
                  end
                val () = scanSpaces ()
              in
                (* Decide whether next line continues the plain scalar *)
                let
                  val b = peekByteAt (sc, 0)
                  val col0 = #col (!(#st sc)) - 1
                in
                  if b < 0 orelse b = Char.ord #"#" orelse checkDocStart sc orelse checkDocEnd sc then ()
                  else if fl = 0 andalso col0 < minIndent then ()
                  else if b = Char.ord #":" andalso
                          (isBlankOrBreakOrEofAt (sc, 1)
                           orelse (fl > 0 andalso isFlowIndicatorByte (peekByteAt (sc, 1)))) then ()
                  else if fl > 0 andalso isFlowIndicatorByte b then ()
                  else if CharBuf.length spacesCb = 0 andalso !breakCount = 0 then ()
                  else
                    (if !breakCount > 0 andalso fl = 0 then
                       setAllowSimpleKey (sc, false)
                     else ();
                     loop ())
                end
              end
        in
          ()
        end

      val () = loop ()
      val () =
        if CharBuf.length spacesCb > 0 orelse !breakCount > 0 then
          setLastEndedWithSpace (sc, true)
        else ()
      val () =
        if fl = 0 andalso !breakCount > 0 then
          setAllowSimpleKey (sc, true)
        else ()
    in
      pushToken (sc, (Scalar {
        value = CharBuf.toString outCb,
        style = YamlSchema.Plain,
        chomp = YamlSchema.Clip,
        plainImplicit = true,
        quotedImplicit = false
      }, mkSpan (#source (!(#st sc)), startP, !endPosRef)))
    end

  (* ---- Structural token fetchers ---- *)

  fun fetchStreamStart (sc : scanner) : unit =
    let
      val s = !(#st sc)
      val p = curPos s
      val () = #st sc := {
        source = #source s, encoding = #encoding s, versionMode = #versionMode s,
        version11 = #version11 s, reportComments = #reportComments s,
        maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
        maxSimpleKeyBytes = #maxSimpleKeyBytes s,
        buf = #buf s, pos = #pos s, baseOffset = #baseOffset s,
        line = #line s, col = #col s, eof = #eof s,
        streamStartProduced = true, done = #done s,
        tokens = #tokens s, tokensTaken = #tokensTaken s,
        indent = #indent s, indents = #indents s, flowLevel = #flowLevel s,
        flowKinds = #flowKinds s,
        simpleKeys = #simpleKeys s, allowSimpleKey = #allowSimpleKey s,
        adjacentValueAllowed = #adjacentValueAllowed s,
        lastEndedWithSpace = #lastEndedWithSpace s,
        lastTokenLine = #lastTokenLine s, hasTabOnIndent = #hasTabOnIndent s
      }
    in
      pushToken (sc, (StreamStart (#encoding s), mkSpan (#source s, p, p)))
    end

  fun fetchStreamEnd (sc : scanner) : unit =
    let
      val () = unwindIndent (sc, ~1)
      val () = removePossibleSimpleKey sc
      val () = setAllowSimpleKey (sc, false)
      val s = !(#st sc)
      val p = curPos s
      val () = #st sc := {
        source = #source s, encoding = #encoding s, versionMode = #versionMode s,
        version11 = #version11 s, reportComments = #reportComments s,
        maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
        maxSimpleKeyBytes = #maxSimpleKeyBytes s,
        buf = #buf s, pos = #pos s, baseOffset = #baseOffset s,
        line = #line s, col = #col s, eof = #eof s,
        streamStartProduced = #streamStartProduced s, done = true,
        tokens = qPush (#tokens s, (StreamEnd, mkSpan (#source s, p, p))),
        tokensTaken = #tokensTaken s,
        indent = #indent s, indents = #indents s, flowLevel = #flowLevel s,
        flowKinds = #flowKinds s,
        simpleKeys = [], allowSimpleKey = false,
        adjacentValueAllowed = false,
        lastEndedWithSpace = false,
        lastTokenLine = #lastTokenLine s, hasTabOnIndent = #hasTabOnIndent s
      }
    in
      ()
    end

  fun fetchDocIndicator (sc : scanner, isStart : bool) : unit =
    let
      val () = unwindIndent (sc, ~1)
      val () = removePossibleSimpleKey sc
      val () = setAllowSimpleKey (sc, false)
      val startP = curPos (!(#st sc))
      val () = forwardAscii (sc, 3)
      val endP = curPos (!(#st sc))
      val () =
        if not isStart then
          (* After '...', only whitespace/comment allowed on same line *)
          let
            val sawSp = ref false
            fun skipWs () = if isBlankAt (sc, 0) then (sawSp := true; forwardAscii (sc, 1); skipWs ()) else ()
            val () = skipWs ()
            val b = peekByteAt (sc, 0)
            val () = if !sawSp then setLastEndedWithSpace (sc, true) else ()
          in
            if (b = Char.ord #"#" andalso !sawSp) orelse isBreakOrEofAt (sc, 0) then ()
            else scanError (!(#st sc), YamlPos.Syntax, "D013", "unexpected content after '...' document end marker")
          end
        else ()
    in
      pushToken (sc, (if isStart then DocumentStart else DocumentEnd,
                      mkSpan (#source (!(#st sc)), startP, endP)))
    end

  fun fetchFlowCollectionStart (sc : scanner, isSeq : bool) : unit =
    let
      val () = savePossibleSimpleKeyWith (sc, true)
      val () = incFlowLevel (sc, isSeq)
      val () = setAllowSimpleKey (sc, true)
      val startP = curPos (!(#st sc))
      val () = forwardAscii (sc, 1)
      val endP = curPos (!(#st sc))
    in
      pushToken (sc, (if isSeq then FlowSequenceStart else FlowMappingStart,
                      mkSpan (#source (!(#st sc)), startP, endP)))
    end

  fun fetchFlowCollectionEnd (sc : scanner, isSeq : bool) : unit =
    let
      val () = removePossibleSimpleKey sc
      val () = decFlowLevel sc
      val () = setAllowSimpleKey (sc, false)
      val startP = curPos (!(#st sc))
      val () = forwardAscii (sc, 1)
      val endP = curPos (!(#st sc))
      val () =
        if #flowLevel (!(#st sc)) > 0 then
          setAdjacentAllowed (sc, true)
        else ()
    in
      pushToken (sc, (if isSeq then FlowSequenceEnd else FlowMappingEnd,
                      mkSpan (#source (!(#st sc)), startP, endP)))
    end

  fun fetchFlowEntry (sc : scanner) : unit =
    let
      val () = setAllowSimpleKey (sc, true)
      val () = removePossibleSimpleKey sc
      val startP = curPos (!(#st sc))
      val () = forwardAscii (sc, 1)
      val endP = curPos (!(#st sc))
    in
      pushToken (sc, (FlowEntry, mkSpan (#source (!(#st sc)), startP, endP)))
    end

  fun fetchBlockEntry (sc : scanner) : unit =
    let
      val s = !(#st sc)
      val () =
        if #flowLevel s = 0 then
          (if not (#allowSimpleKey s) then
             scanError (s, YamlPos.Syntax, "B005", "block sequence entries are not allowed in this context")
           else ();
           if #hasTabOnIndent s then
             scanError (s, YamlPos.Syntax, "B006", "tab character cannot be used for block sequence indentation")
           else ();
           let val col0 = #col s - 1 in
             if addIndent (sc, col0) then
               let val p = curPos s in
                 pushToken (sc, (BlockSequenceStart, mkSpan (#source s, p, p)))
               end
             else ()
           end)
        else ()
      val () = setAllowSimpleKey (sc, true)
      val () = removePossibleSimpleKey sc
      val startP = curPos (!(#st sc))
      val () = forwardAscii (sc, 1)
      val endP = curPos (!(#st sc))
    in
      pushToken (sc, (BlockEntry, mkSpan (#source (!(#st sc)), startP, endP)))
    end

  fun fetchKey (sc : scanner) : unit =
    let
      val s = !(#st sc)
      val () =
        if #flowLevel s = 0 then
          (if not (#allowSimpleKey s) then
             scanError (s, YamlPos.Syntax, "B007", "mapping keys are not allowed in this context")
           else ();
           if #hasTabOnIndent s then
             scanError (s, YamlPos.Syntax, "B006", "tab character cannot be used for block mapping indentation")
           else ();
           let val col0 = #col s - 1 in
             if addIndent (sc, col0) then
               let val p = curPos s in
                 pushToken (sc, (BlockMappingStart, mkSpan (#source s, p, p)))
               end
             else ()
           end)
        else ()
      val () = setAllowSimpleKey (sc, #flowLevel (!(#st sc)) = 0)
      val () = removePossibleSimpleKey sc
      val startP = curPos (!(#st sc))
      val () = forwardAscii (sc, 1)
      val endP = curPos (!(#st sc))
    in
      pushToken (sc, (Key, mkSpan (#source (!(#st sc)), startP, endP)))
    end

  fun fetchValue (sc : scanner) : unit =
    let
      val skOpt = popSimpleKey sc
      val s = !(#st sc)
    in
      case skOpt of
        SOME sk =>
          let
            val () =
              if #flowLevel s = 0 andalso #hasTabBefore sk then
                scanErrorAt (s, #pos sk, YamlPos.Syntax, "B006",
                             "tab character cannot be used for block mapping key indentation")
              else ()
            val relIdx = #tokenNumber sk - #tokensTaken s
            val skSpan = mkSpan (#source s, #pos sk, #pos sk)
            val () = insertTokenAt (sc, relIdx, (Key, skSpan))
            val () =
              if #flowLevel s = 0 andalso addIndent (sc, #col0 sk) then
                insertTokenAt (sc, relIdx, (BlockMappingStart, skSpan))
              else ()
            val () = setAllowSimpleKey (sc, false)
            val startP = curPos (!(#st sc))
            val () = forwardAscii (sc, 1)
            val endP = curPos (!(#st sc))
          in
            pushToken (sc, (Value, mkSpan (#source (!(#st sc)), startP, endP)))
          end
      | NONE =>
          let
            val () =
              if #flowLevel s = 0 then
                (if not (#allowSimpleKey s) then
                   scanError (s, YamlPos.Syntax, "B008", "mapping values are not allowed in this context")
                 else ();
                 if #hasTabOnIndent s then
                   scanError (s, YamlPos.Syntax, "B006", "tab character cannot be used for block mapping indentation")
                 else ();
                 let val col0 = #col s - 1 in
                   if addIndent (sc, col0) then
                     let val p = curPos s in
                       pushToken (sc, (BlockMappingStart, mkSpan (#source s, p, p)))
                     end
                   else ()
                 end)
              else ()
            val () = setAllowSimpleKey (sc, #flowLevel (!(#st sc)) = 0)
            val () = removePossibleSimpleKey sc
            val startP = curPos (!(#st sc))
            val () = forwardAscii (sc, 1)
            val endP = curPos (!(#st sc))
          in
            pushToken (sc, (Value, mkSpan (#source (!(#st sc)), startP, endP)))
          end
    end

  (* ---- Main single-token dispatch ---- *)

  fun fetchMoreTokens (sc : scanner) : unit =
    let
      val () = scanToNextToken sc
      val () = staleSimpleKeys sc
      val s = !(#st sc)
      val () = unwindIndent (sc, #col s - 1)
      val s2 = !(#st sc)
      val b0 = peekByteAt (sc, 0)
      val fl = #flowLevel s2
      val adjAllowed = #adjacentValueAllowed s2
      val () = if adjAllowed then setAdjacentAllowed (sc, false) else ()
    in
      if b0 < 0 then fetchStreamEnd sc
      else if b0 = Char.ord #"%" then
        if #col s2 = 1 andalso fl = 0 then scanDirective sc
        else scanError (s2, YamlPos.Syntax, "D018", "'%' directive indicator cannot start a plain scalar")
      else if checkDocStart sc then fetchDocIndicator (sc, true)
      else if checkDocEnd sc then fetchDocIndicator (sc, false)
      else if b0 = Char.ord #"[" then fetchFlowCollectionStart (sc, true)
      else if b0 = Char.ord #"{" then fetchFlowCollectionStart (sc, false)
      else if b0 = Char.ord #"]" then fetchFlowCollectionEnd (sc, true)
      else if b0 = Char.ord #"}" then fetchFlowCollectionEnd (sc, false)
      else if b0 = Char.ord #"," then fetchFlowEntry sc
      else if b0 = Char.ord #"-" andalso isBlankOrBreakOrEofAt (sc, 1) then
        if fl > 0 then
          scanError (s2, YamlPos.Syntax, "F002", "'-' block entry indicator is not allowed in flow context")
        else
          fetchBlockEntry sc
      else if b0 = Char.ord #"-" andalso fl > 0 andalso isFlowIndicatorByte (peekByteAt (sc, 1)) then
        scanError (s2, YamlPos.Syntax, "F003", "'-' cannot be followed by a flow indicator in flow context")
      else if b0 = Char.ord #"?" andalso
              (isBlankOrBreakOrEofAt (sc, 1)
               orelse (fl > 0 andalso isFlowIndicatorByte (peekByteAt (sc, 1)))) then
        fetchKey sc
      else if b0 = Char.ord #":" andalso
              (isBlankOrBreakOrEofAt (sc, 1)
               orelse (fl > 0 andalso (isFlowIndicatorByte (peekByteAt (sc, 1))
                                       orelse adjAllowed))) then
        fetchValue sc
      else if b0 = Char.ord #"*" then scanAnchorOrAlias (sc, false)
      else if b0 = Char.ord #"&" then scanAnchorOrAlias (sc, true)
      else if b0 = Char.ord #"!" then scanTag sc
      else if b0 = Char.ord #"|" then
        if fl = 0 then scanBlockScalar (sc, false)
        else scanError (s2, YamlPos.Syntax, "F004", "'|' literal block scalar indicator is not allowed in flow context")
      else if b0 = Char.ord #">" then
        if fl = 0 then scanBlockScalar (sc, true)
        else scanError (s2, YamlPos.Syntax, "F004", "'>' folded block scalar indicator is not allowed in flow context")
      else if b0 = Char.ord #"'" then scanFlowScalar (sc, false)
      else if b0 = Char.ord #"\"" then scanFlowScalar (sc, true)
      else if b0 = Char.ord #"@" orelse b0 = Char.ord #"`" then
        scanError (s2, YamlPos.Lexical, "L010",
                   "reserved indicator '" ^ String.str (Char.chr b0) ^ "' cannot start a plain scalar")
      else
        scanPlainScalar sc
    end

  fun peekToken (sc : scanner) : spanned_token =
    let
      val () =
        if not (#streamStartProduced (!(#st sc))) then fetchStreamStart sc else ()
      fun fill () =
        if needMoreTokens sc then (fetchMoreTokens sc; fill ()) else ()
      val () = fill ()
      val s = !(#st sc)
    in
      case qPeek (#tokens s) of
        SOME (t, q') =>
          (if null (#front (#tokens s)) then
             #st sc := {
               source = #source s, encoding = #encoding s, versionMode = #versionMode s,
               version11 = #version11 s, reportComments = #reportComments s,
               maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
               maxSimpleKeyBytes = #maxSimpleKeyBytes s,
               buf = #buf s, pos = #pos s, baseOffset = #baseOffset s,
               line = #line s, col = #col s, eof = #eof s,
               streamStartProduced = #streamStartProduced s, done = #done s,
               tokens = q', tokensTaken = #tokensTaken s,
               indent = #indent s, indents = #indents s, flowLevel = #flowLevel s,
               flowKinds = #flowKinds s,
               simpleKeys = #simpleKeys s, allowSimpleKey = #allowSimpleKey s,
               adjacentValueAllowed = #adjacentValueAllowed s,
               lastEndedWithSpace = #lastEndedWithSpace s,
               lastTokenLine = #lastTokenLine s, hasTabOnIndent = #hasTabOnIndent s
             }
           else ();
           t)
      | NONE => scanError (s, YamlPos.Syntax, "Y002", "unexpected empty token stream")
    end

  fun consumeToken (sc : scanner) : spanned_token =
    let
      val tok = peekToken sc
      val s = !(#st sc)
    in
      case qPop (#tokens s) of
        SOME (t, q') =>
          (#st sc := {
             source = #source s, encoding = #encoding s, versionMode = #versionMode s,
             version11 = #version11 s, reportComments = #reportComments s,
             maxDepth = #maxDepth s, maxScalarBytes = #maxScalarBytes s,
             maxSimpleKeyBytes = #maxSimpleKeyBytes s,
             buf = #buf s, pos = #pos s, baseOffset = #baseOffset s,
             line = #line s, col = #col s, eof = #eof s,
             streamStartProduced = #streamStartProduced s, done = #done s,
             tokens = q', tokensTaken = #tokensTaken s + 1,
             indent = #indent s, indents = #indents s, flowLevel = #flowLevel s,
             flowKinds = #flowKinds s,
             simpleKeys = #simpleKeys s, allowSimpleKey = #allowSimpleKey s,
             adjacentValueAllowed = #adjacentValueAllowed s,
             lastEndedWithSpace = #lastEndedWithSpace s,
             lastTokenLine = #lastTokenLine s, hasTabOnIndent = #hasTabOnIndent s
           };
           t)
      | NONE => tok
    end
end
