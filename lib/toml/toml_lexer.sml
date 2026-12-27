(* Strict UTF-8 rolling-window lexical scanner for TOML 1.1.0 & 1.0.0 (M2). *)

structure TomlLexer =
struct
  datatype string_style =
      Basic
    | MultilineBasic
    | Literal
    | MultilineLiteral

  datatype int_radix =
      Decimal
    | Hex
    | Octal
    | Binary

  datatype key_style =
      BareKey
    | BasicKey
    | LiteralKey

  type key_part = {name : string, style : key_style}

  datatype event =
      DocumentStart
    | DocumentEnd
    | TableHeader of key_part list
    | ArrayTableHeader of key_part list
    | Key of key_part list
    | BoolVal of bool
    | IntVal of {value : IntInf.int, raw : string, radix : int_radix}
    | FloatVal of {raw : string}
    | StringVal of {value : string, style : string_style}
    | TemporalVal of TomlDateTime.temporal
    | ArrayStart
    | ArrayEnd
    | InlineTableStart
    | InlineTableEnd
    | Comment of {text : string, inline : bool}

  (* Internal control-flow exception raised in push mode when more bytes are needed. *)
  exception NeedMore

  type input = {
    cfg : TomlConfig.config,
    pullMode : bool,
    canCompact : bool,
    buf : string ref,
    pos : int ref,
    baseOffset : int ref,
    line : int ref,
    col : int ref,
    eof : bool ref,
    totalRead : int ref,
    bomChecked : bool ref,
    refill : unit -> string option
  }

  type checkpoint = {
    pos : int,
    line : int,
    col : int,
    bomChecked : bool
  }

  fun fromString (cfg : TomlConfig.config) (s : string) : input =
    let
      val n = String.size s
      val lim = TomlConfig.limitsOf cfg
      val () =
        case #maxInputBytes lim of
          SOME m =>
            if n > m then
              raise TomlPos.TomlError {
                category = TomlPos.Limit,
                code = "L001",
                message = "input exceeds maxInputBytes limit",
                span = {source = TomlConfig.sourceNameOf cfg, startPos = TomlPos.start, endPos = TomlPos.start},
                context = NONE
              }
            else ()
        | NONE => ()
    in
      {
        cfg = cfg,
        pullMode = true,
        canCompact = false,
        buf = ref s,
        pos = ref 0,
        baseOffset = ref 0,
        line = ref 1,
        col = ref 1,
        eof = ref true,
        totalRead = ref n,
        bomChecked = ref false,
        refill = fn () => NONE
      }
    end

  fun fromPull (cfg : TomlConfig.config) (refill : unit -> string option) : input =
    {
      cfg = cfg,
      pullMode = true,
      canCompact = true,
      buf = ref "",
      pos = ref 0,
      baseOffset = ref 0,
      line = ref 1,
      col = ref 1,
      eof = ref false,
      totalRead = ref 0,
      bomChecked = ref false,
      refill = refill
    }

  fun fromPushState (cfg : TomlConfig.config, pending : string, baseOff : int, line : int, col : int, bomChecked : bool, isEof : bool, totalRead : int) : input =
    {
      cfg = cfg,
      pullMode = false,
      canCompact = false,
      buf = ref pending,
      pos = ref 0,
      baseOffset = ref baseOff,
      line = ref line,
      col = ref col,
      eof = ref isEof,
      totalRead = ref totalRead,
      bomChecked = ref bomChecked,
      refill = fn () => NONE
    }

  fun save (inp : input) : checkpoint =
    {pos = !(#pos inp), line = !(#line inp), col = !(#col inp), bomChecked = !(#bomChecked inp)}

  fun restore (inp : input, cp : checkpoint) : unit =
    (#pos inp := #pos cp;
     #line inp := #line cp;
     #col inp := #col cp;
     #bomChecked inp := #bomChecked cp)

  fun curPos (inp : input) : TomlPos.pos =
    {byteOffset = IntInf.fromInt (!(#baseOffset inp) + !(#pos inp)), bitOffset = 0, line = !(#line inp), column = !(#col inp)}

  fun makeSpan (inp : input, startP : TomlPos.pos) : TomlPos.span =
    {source = TomlConfig.sourceNameOf (#cfg inp), startPos = startP, endPos = curPos inp}

  fun failAt (inp : input, startP : TomlPos.pos, cat : TomlPos.error_category, code : string, msg : string) =
    raise TomlPos.TomlError {
      category = cat,
      code = code,
      message = msg,
      span = makeSpan (inp, startP),
      context = NONE
    }

  fun failHere (inp : input, cat : TomlPos.error_category, code : string, msg : string) =
    failAt (inp, curPos inp, cat, code, msg)

  fun maybeCompact (inp : input) : unit =
    if #canCompact inp andalso !(#pos inp) >= 65536 then
      let
        val p = !(#pos inp)
        val b = !(#buf inp)
        val rem = String.size b - p
      in
        #buf inp := (if rem <= 0 then "" else String.substring (b, p, rem));
        #baseOffset inp := !(#baseOffset inp) + p;
        #pos inp := 0
      end
    else ()

  fun checkInputLimit (inp : input, newTotal : int) : unit =
    case #maxInputBytes (TomlConfig.limitsOf (#cfg inp)) of
      SOME m =>
        if newTotal > m then
          failHere (inp, TomlPos.Limit, "L001", "input exceeds maxInputBytes limit")
        else ()
    | NONE => ()

  (* Ensures at least k bytes are available from !pos. Returns true if available, false at EOF.
     Raises NeedMore in push mode when not at EOF and buffer runs dry. *)
  fun ensure (inp : input, k : int) : bool =
    let
      fun loop () =
        let
          val b = !(#buf inp)
          val p = !(#pos inp)
          val avail = String.size b - p
        in
          if avail >= k then true
          else if !(#eof inp) then false
          else if not (#pullMode inp) then raise NeedMore
          else
            case (#refill inp) () of
              NONE => (#eof inp := true; false)
            | SOME chunk =>
                if String.size chunk = 0 then loop ()
                else
                  let
                    val newTot = !(#totalRead inp) + String.size chunk
                    val () = checkInputLimit (inp, newTot)
                    val () = #totalRead inp := newTot
                    val kept =
                      if #canCompact inp andalso p > 0 then
                        let
                          val rem = String.size b - p
                        in
                          #baseOffset inp := !(#baseOffset inp) + p;
                          #pos inp := 0;
                          if rem <= 0 then "" else String.substring (b, p, rem)
                        end
                      else b
                  in
                    #buf inp := kept ^ chunk;
                    loop ()
                  end
        end
    in
      loop ()
    end

  fun peekAt (inp : input, offset : int) : char option =
    if ensure (inp, offset + 1) then
      SOME (String.sub (!(#buf inp), !(#pos inp) + offset))
    else NONE

  fun peek (inp : input) : char option = peekAt (inp, 0)

  fun advanceAscii (inp : input) : char =
    let
      val c = String.sub (!(#buf inp), !(#pos inp))
    in
      #pos inp := !(#pos inp) + 1;
      #col inp := !(#col inp) + 1;
      c
    end

  fun consumeNewline (inp : input) : bool =
    case peek inp of
      SOME #"\n" =>
        (#pos inp := !(#pos inp) + 1;
         #line inp := !(#line inp) + 1;
         #col inp := 1;
         maybeCompact inp;
         true)
    | SOME #"\r" =>
        (case peekAt (inp, 1) of
           SOME #"\n" =>
             (#pos inp := !(#pos inp) + 2;
              #line inp := !(#line inp) + 1;
              #col inp := 1;
              maybeCompact inp;
              true)
         | _ =>
             failHere (inp, TomlPos.ControlChar, "C001", "bare CR (U+000D) without LF is not allowed in TOML"))
    | _ => false

  fun consumeBomIfNeeded (inp : input) : unit =
    if !(#bomChecked inp) then ()
    else
      if !(#baseOffset inp) = 0 andalso !(#pos inp) = 0 then
        case peek inp of
          NONE => #bomChecked inp := true
        | SOME c =>
            if Char.ord c = 0xEF then
              if ensure (inp, 3) then
                let
                  val b = !(#buf inp)
                  val p = !(#pos inp)
                in
                  if Char.ord (String.sub (b, p + 1)) = 0xBB andalso Char.ord (String.sub (b, p + 2)) = 0xBF then
                    if TomlConfig.allowBomOf (#cfg inp) then
                      (#pos inp := p + 3; #bomChecked inp := true)
                    else
                      failHere (inp, TomlPos.Syntax, "E002", "UTF-8 BOM is not permitted when allowBom is false")
                  else
                    #bomChecked inp := true
                end
              else
                #bomChecked inp := true
            else
              #bomChecked inp := true
      else
        #bomChecked inp := true

  fun isWs c = c = #" " orelse c = #"\t"

  fun skipWs (inp : input) : unit =
    case peek inp of
      SOME c =>
        if isWs c then (ignore (advanceAscii inp); skipWs inp) else ()
    | NONE => ()

  (* Decodes one valid UTF-8 non-ASCII scalar at !pos and returns its raw UTF-8 slice. *)
  fun consumeUtf8Scalar (inp : input, startP : TomlPos.pos) : string =
    let
      val b0 = Char.ord (String.sub (!(#buf inp), !(#pos inp)))
    in
      case Utf8.leadWidth b0 of
        NONE => failAt (inp, startP, TomlPos.Utf8, "U001", "invalid UTF-8 lead byte")
      | SOME w =>
          if not (ensure (inp, w)) then
            failAt (inp, startP, TomlPos.Utf8, "U002", "truncated UTF-8 sequence at end of input")
          else
            let
              val b = !(#buf inp)
              val p = !(#pos inp)
            in
              case Utf8.decode (b, p) of
                NONE => failAt (inp, startP, TomlPos.Utf8, "U003", "ill-formed UTF-8 byte sequence")
              | SOME (_, len) =>
                  let
                    val s = String.substring (b, p, len)
                  in
                    #pos inp := p + len;
                    #col inp := !(#col inp) + 1;
                    s
                  end
            end
    end

  fun skipUtf8Scalar (inp : input, startP : TomlPos.pos) : unit =
    let
      val b0 = Char.ord (String.sub (!(#buf inp), !(#pos inp)))
    in
      case Utf8.leadWidth b0 of
        NONE => failAt (inp, startP, TomlPos.Utf8, "U001", "invalid UTF-8 lead byte")
      | SOME w =>
          if not (ensure (inp, w)) then
            failAt (inp, startP, TomlPos.Utf8, "U002", "truncated UTF-8 sequence at end of input")
          else
            let
              val b = !(#buf inp)
              val p = !(#pos inp)
            in
              case Utf8.decode (b, p) of
                NONE => failAt (inp, startP, TomlPos.Utf8, "U003", "ill-formed UTF-8 byte sequence")
              | SOME (_, len) =>
                  (#pos inp := p + len;
                   #col inp := !(#col inp) + 1)
            end
    end

  fun checkStringLimit (inp : input, startP : TomlPos.pos, len : int) : unit =
    case #maxStringBytes (TomlConfig.limitsOf (#cfg inp)) of
      SOME m =>
        if len > m then failAt (inp, startP, TomlPos.Limit, "L002", "string exceeds maxStringBytes limit")
        else ()
    | NONE => ()

  fun isDisallowedCommentCtrl (ord : int) : bool =
    (ord >= 0x00 andalso ord <= 0x08)
    orelse (ord >= 0x0B andalso ord <= 0x1F)
    orelse ord = 0x7F

  fun isDisallowedSingleCtrl (ord : int) : bool =
    (ord >= 0x00 andalso ord <= 0x08)
    orelse (ord >= 0x0A andalso ord <= 0x1F)
    orelse ord = 0x7F

  (* Assumes '#' is at !pos. Scans until LF, CRLF, or EOF (without consuming the newline). *)
  fun scanComment (inp : input, isInline : bool) : (string * TomlPos.span) =
    let
      val startP = curPos inp
      val _ = advanceAscii inp (* '#' *)
      val report = TomlConfig.reportCommentsOf (#cfg inp)
      val _ = isInline
    in
      if not report then
        let
          fun skipLoop () =
            (maybeCompact inp;
             case peek inp of
               NONE => ("", makeSpan (inp, startP))
             | SOME #"\n" => ("", makeSpan (inp, startP))
             | SOME #"\r" =>
                 (case peekAt (inp, 1) of
                    SOME #"\n" => ("", makeSpan (inp, startP))
                  | _ => failHere (inp, TomlPos.ControlChar, "C001", "bare CR in comment is not allowed"))
             | SOME c =>
                 let
                   val ord = Char.ord c
                 in
                   if ord < 0x80 then
                     if isDisallowedCommentCtrl ord then
                       failHere (inp, TomlPos.ControlChar, "C002", "control character not allowed in comment")
                     else
                       (ignore (advanceAscii inp); skipLoop ())
                   else
                     (skipUtf8Scalar (inp, curPos inp); skipLoop ())
                 end)
        in
          skipLoop ()
        end
      else
        let
          val buf = CharBuf.new 64
          fun loop () =
            (checkStringLimit (inp, startP, CharBuf.length buf);
             case peek inp of
               NONE => (CharBuf.toString buf, makeSpan (inp, startP))
             | SOME #"\n" => (CharBuf.toString buf, makeSpan (inp, startP))
             | SOME #"\r" =>
                 (case peekAt (inp, 1) of
                    SOME #"\n" => (CharBuf.toString buf, makeSpan (inp, startP))
                  | _ => failHere (inp, TomlPos.ControlChar, "C001", "bare CR in comment is not allowed"))
             | SOME c =>
                 let
                   val ord = Char.ord c
                 in
                   if ord < 0x80 then
                     if isDisallowedCommentCtrl ord then
                       failHere (inp, TomlPos.ControlChar, "C002", "control character not allowed in comment")
                     else
                       (CharBuf.pushChar (buf, advanceAscii inp); loop ())
                   else
                     let
                       val s = consumeUtf8Scalar (inp, curPos inp)
                     in
                       CharBuf.pushString (buf, s);
                       loop ()
                     end
                 end)
        in
          loop ()
        end
    end

  fun hexVal c =
    if c >= #"0" andalso c <= #"9" then SOME (Char.ord c - Char.ord #"0")
    else if c >= #"a" andalso c <= #"f" then SOME (Char.ord c - Char.ord #"a" + 10)
    else if c >= #"A" andalso c <= #"F" then SOME (Char.ord c - Char.ord #"A" + 10)
    else NONE

  fun scanHexDigits (inp : input, escStart : TomlPos.pos, count : int) : int =
    let
      fun loop (i, acc) =
        if i >= count then acc
        else
          case peek inp of
            NONE => failAt (inp, escStart, TomlPos.Lexical, "X001", "truncated unicode escape sequence")
          | SOME c =>
              (case hexVal c of
                 SOME d => (ignore (advanceAscii inp); loop (i + 1, acc * 16 + d))
               | NONE => failAt (inp, curPos inp, TomlPos.Lexical, "X002", "invalid hexadecimal digit in escape"))
    in
      loop (0, 0)
    end

  fun scanEscape (inp : input, buf : CharBuf.t, allowLineEnding : bool) : unit =
    let
      val escStart = curPos inp
      val _ = advanceAscii inp (* '\' *)
      val ver = TomlConfig.versionOf (#cfg inp)
    in
      case peek inp of
        NONE => failAt (inp, escStart, TomlPos.Lexical, "X003", "unterminated escape sequence")
      | SOME c =>
          (case c of
             #"b" => (ignore (advanceAscii inp); CharBuf.pushChar (buf, #"\008"))
           | #"t" => (ignore (advanceAscii inp); CharBuf.pushChar (buf, #"\t"))
           | #"n" => (ignore (advanceAscii inp); CharBuf.pushChar (buf, #"\n"))
           | #"f" => (ignore (advanceAscii inp); CharBuf.pushChar (buf, #"\012"))
           | #"r" => (ignore (advanceAscii inp); CharBuf.pushChar (buf, #"\r"))
           | #"\"" => (ignore (advanceAscii inp); CharBuf.pushChar (buf, #"\""))
           | #"\\" => (ignore (advanceAscii inp); CharBuf.pushChar (buf, #"\\"))
           | #"e" =>
               (case ver of
                  TomlConfig.V1_1 => (ignore (advanceAscii inp); CharBuf.pushChar (buf, #"\027"))
                | TomlConfig.V1_0 =>
                    failAt (inp, escStart, TomlPos.VersionError, "V102", "\\e escape requires TOML 1.1.0"))
           | #"x" =>
               (case ver of
                  TomlConfig.V1_1 =>
                    let
                      val _ = advanceAscii inp
                      val cp = scanHexDigits (inp, escStart, 2)
                    in
                      CharBuf.pushString (buf, Utf8.encode cp)
                    end
                | TomlConfig.V1_0 =>
                    failAt (inp, escStart, TomlPos.VersionError, "V103", "\\xHH escape requires TOML 1.1.0"))
           | #"u" =>
               let
                 val _ = advanceAscii inp
                 val cp = scanHexDigits (inp, escStart, 4)
               in
                 if Utf8.isScalar cp then CharBuf.pushString (buf, Utf8.encode cp)
                 else failAt (inp, escStart, TomlPos.Lexical, "X004", "unicode escape is not a valid scalar value")
               end
           | #"U" =>
               let
                 val _ = advanceAscii inp
                 val cp = scanHexDigits (inp, escStart, 8)
               in
                 if Utf8.isScalar cp then CharBuf.pushString (buf, Utf8.encode cp)
                 else failAt (inp, escStart, TomlPos.Lexical, "X004", "unicode escape is not a valid scalar value")
               end
           | _ =>
               if allowLineEnding andalso (c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r") then
                 let
                   val () = skipWs inp
                   val () =
                     if consumeNewline inp then ()
                     else failAt (inp, escStart, TomlPos.Lexical, "X005", "line-ending backslash must be followed by whitespace and newline")
                   fun trimFollowing () =
                     (skipWs inp;
                      if consumeNewline inp then trimFollowing () else ())
                 in
                   trimFollowing ()
                 end
               else
                 failAt (inp, escStart, TomlPos.Lexical, "X006", "invalid escape sequence"))
    end

  fun scanBasicString (inp : input) : (string * TomlPos.span) =
    let
      val startP = curPos inp
      val _ = advanceAscii inp (* '"' *)
      val buf = CharBuf.new 32
      fun loop () =
        (checkStringLimit (inp, startP, CharBuf.length buf);
         case peek inp of
           NONE => failAt (inp, startP, TomlPos.Lexical, "S001", "unterminated basic string")
         | SOME #"\"" =>
             (ignore (advanceAscii inp);
              (CharBuf.toString buf, makeSpan (inp, startP)))
         | SOME #"\\" =>
             (scanEscape (inp, buf, false); loop ())
         | SOME c =>
             let
               val ord = Char.ord c
             in
               if ord < 0x80 then
                 if isDisallowedSingleCtrl ord then
                   failHere (inp, TomlPos.ControlChar, "C003", "control character or newline not allowed in basic string")
                 else
                   (CharBuf.pushChar (buf, advanceAscii inp); loop ())
               else
                 (CharBuf.pushString (buf, consumeUtf8Scalar (inp, curPos inp)); loop ())
             end)
    in
      loop ()
    end

  fun scanLiteralString (inp : input) : (string * TomlPos.span) =
    let
      val startP = curPos inp
      val _ = advanceAscii inp (* '\'' *)
      val buf = CharBuf.new 32
      fun loop () =
        (checkStringLimit (inp, startP, CharBuf.length buf);
         case peek inp of
           NONE => failAt (inp, startP, TomlPos.Lexical, "S002", "unterminated literal string")
         | SOME #"'" =>
             (ignore (advanceAscii inp);
              (CharBuf.toString buf, makeSpan (inp, startP)))
         | SOME c =>
             let
               val ord = Char.ord c
             in
               if ord < 0x80 then
                 if isDisallowedSingleCtrl ord then
                   failHere (inp, TomlPos.ControlChar, "C004", "control character or newline not allowed in literal string")
                 else
                   (CharBuf.pushChar (buf, advanceAscii inp); loop ())
               else
                 (CharBuf.pushString (buf, consumeUtf8Scalar (inp, curPos inp)); loop ())
             end)
    in
      loop ()
    end

  (* Counts consecutive occurrences of quoteChar at !pos (up to 6). *)
  fun countQuotes (inp : input, q : char) : int =
    let
      fun loop k =
        if k >= 6 then 6
        else
          case peekAt (inp, k) of
            SOME c => if c = q then loop (k + 1) else k
          | NONE => k
    in
      loop 0
    end

  fun scanMultilineBasicString (inp : input) : (string * TomlPos.span) =
    let
      val startP = curPos inp
      val _ = advanceAscii inp
      val _ = advanceAscii inp
      val _ = advanceAscii inp
      (* Trim single immediate newline (LF or CRLF) *)
      val _ = consumeNewline inp
      val buf = CharBuf.new 64
      fun loop () =
        (checkStringLimit (inp, startP, CharBuf.length buf);
         case peek inp of
           NONE => failAt (inp, startP, TomlPos.Lexical, "S003", "unterminated multi-line basic string")
         | SOME #"\"" =>
             let
               val qn = countQuotes (inp, #"\"")
             in
               if qn = 1 then
                 (CharBuf.pushChar (buf, advanceAscii inp); loop ())
               else if qn = 2 then
                 (CharBuf.pushChar (buf, advanceAscii inp);
                  CharBuf.pushChar (buf, advanceAscii inp);
                  loop ())
               else if qn = 3 then
                 (ignore (advanceAscii inp); ignore (advanceAscii inp); ignore (advanceAscii inp);
                  (CharBuf.toString buf, makeSpan (inp, startP)))
               else if qn = 4 then
                 (CharBuf.pushChar (buf, advanceAscii inp);
                  checkStringLimit (inp, startP, CharBuf.length buf);
                  ignore (advanceAscii inp); ignore (advanceAscii inp); ignore (advanceAscii inp);
                  (CharBuf.toString buf, makeSpan (inp, startP)))
               else if qn = 5 then
                 (CharBuf.pushChar (buf, advanceAscii inp);
                  CharBuf.pushChar (buf, advanceAscii inp);
                  checkStringLimit (inp, startP, CharBuf.length buf);
                  ignore (advanceAscii inp); ignore (advanceAscii inp); ignore (advanceAscii inp);
                  (CharBuf.toString buf, makeSpan (inp, startP)))
               else
                 failHere (inp, TomlPos.Syntax, "S004", "three or more unescaped quotes in multi-line basic string")
             end
         | SOME #"\\" =>
             (scanEscape (inp, buf, true); loop ())
         | SOME #"\n" =>
             (ignore (consumeNewline inp); CharBuf.pushChar (buf, #"\n"); loop ())
         | SOME #"\r" =>
             (ignore (consumeNewline inp); CharBuf.pushChar (buf, #"\n"); loop ())
         | SOME c =>
             let
               val ord = Char.ord c
             in
               if ord < 0x80 then
                 if isDisallowedCommentCtrl ord then
                   failHere (inp, TomlPos.ControlChar, "C005", "control character not allowed in multi-line basic string")
                 else
                   (CharBuf.pushChar (buf, advanceAscii inp); loop ())
               else
                 (CharBuf.pushString (buf, consumeUtf8Scalar (inp, curPos inp)); loop ())
             end)
    in
      loop ()
    end

  fun scanMultilineLiteralString (inp : input) : (string * TomlPos.span) =
    let
      val startP = curPos inp
      val _ = advanceAscii inp
      val _ = advanceAscii inp
      val _ = advanceAscii inp
      val _ = consumeNewline inp
      val buf = CharBuf.new 64
      fun loop () =
        (checkStringLimit (inp, startP, CharBuf.length buf);
         case peek inp of
           NONE => failAt (inp, startP, TomlPos.Lexical, "S005", "unterminated multi-line literal string")
         | SOME #"'" =>
             let
               val qn = countQuotes (inp, #"'")
             in
               if qn = 1 then
                 (CharBuf.pushChar (buf, advanceAscii inp); loop ())
               else if qn = 2 then
                 (CharBuf.pushChar (buf, advanceAscii inp);
                  CharBuf.pushChar (buf, advanceAscii inp);
                  loop ())
               else if qn = 3 then
                 (ignore (advanceAscii inp); ignore (advanceAscii inp); ignore (advanceAscii inp);
                  (CharBuf.toString buf, makeSpan (inp, startP)))
               else if qn = 4 then
                 (CharBuf.pushChar (buf, advanceAscii inp);
                  checkStringLimit (inp, startP, CharBuf.length buf);
                  ignore (advanceAscii inp); ignore (advanceAscii inp); ignore (advanceAscii inp);
                  (CharBuf.toString buf, makeSpan (inp, startP)))
               else if qn = 5 then
                 (CharBuf.pushChar (buf, advanceAscii inp);
                  CharBuf.pushChar (buf, advanceAscii inp);
                  checkStringLimit (inp, startP, CharBuf.length buf);
                  ignore (advanceAscii inp); ignore (advanceAscii inp); ignore (advanceAscii inp);
                  (CharBuf.toString buf, makeSpan (inp, startP)))
               else
                 failHere (inp, TomlPos.Syntax, "S006", "three or more quotes in multi-line literal string")
             end
         | SOME #"\n" =>
             (ignore (consumeNewline inp); CharBuf.pushChar (buf, #"\n"); loop ())
         | SOME #"\r" =>
             (ignore (consumeNewline inp); CharBuf.pushChar (buf, #"\n"); loop ())
         | SOME c =>
             let
               val ord = Char.ord c
             in
               if ord < 0x80 then
                 if isDisallowedCommentCtrl ord then
                   failHere (inp, TomlPos.ControlChar, "C006", "control character not allowed in multi-line literal string")
                 else
                   (CharBuf.pushChar (buf, advanceAscii inp); loop ())
               else
                 (CharBuf.pushString (buf, consumeUtf8Scalar (inp, curPos inp)); loop ())
             end)
    in
      loop ()
    end

  fun scanString (inp : input) : (string * string_style * TomlPos.span) =
    case peek inp of
      SOME #"\"" =>
        (case (peekAt (inp, 1), peekAt (inp, 2)) of
           (SOME #"\"", SOME #"\"") =>
             let val (s, sp) = scanMultilineBasicString inp in (s, MultilineBasic, sp) end
         | _ =>
             let val (s, sp) = scanBasicString inp in (s, Basic, sp) end)
    | SOME #"'" =>
        (case (peekAt (inp, 1), peekAt (inp, 2)) of
           (SOME #"'", SOME #"'") =>
             let val (s, sp) = scanMultilineLiteralString inp in (s, MultilineLiteral, sp) end
         | _ =>
             let val (s, sp) = scanLiteralString inp in (s, Literal, sp) end)
    | _ => failHere (inp, TomlPos.Syntax, "S007", "expected string literal")

  fun isBareKeyChar c =
    (c >= #"A" andalso c <= #"Z")
    orelse (c >= #"a" andalso c <= #"z")
    orelse (c >= #"0" andalso c <= #"9")
    orelse c = #"_"
    orelse c = #"-"

  fun scanSimpleKey (inp : input) : (key_part * TomlPos.span) =
    let
      val startP = curPos inp
    in
      case peek inp of
        SOME #"\"" =>
          (case (peekAt (inp, 1), peekAt (inp, 2)) of
             (SOME #"\"", SOME #"\"") =>
               failAt (inp, startP, TomlPos.Syntax, "K001", "multi-line basic string cannot be used as a key")
           | _ =>
               let val (s, sp) = scanBasicString inp
               in ({name = s, style = BasicKey}, sp) end)
      | SOME #"'" =>
          (case (peekAt (inp, 1), peekAt (inp, 2)) of
             (SOME #"'", SOME #"'") =>
               failAt (inp, startP, TomlPos.Syntax, "K002", "multi-line literal string cannot be used as a key")
           | _ =>
               let val (s, sp) = scanLiteralString inp
               in ({name = s, style = LiteralKey}, sp) end)
      | SOME c =>
          if isBareKeyChar c then
            let
              val buf = CharBuf.new 16
              fun loop () =
                (checkStringLimit (inp, startP, CharBuf.length buf);
                 case peek inp of
                   SOME ch =>
                     if isBareKeyChar ch then (CharBuf.pushChar (buf, advanceAscii inp); loop ())
                     else ({name = CharBuf.toString buf, style = BareKey}, makeSpan (inp, startP))
                 | NONE => ({name = CharBuf.toString buf, style = BareKey}, makeSpan (inp, startP)))
            in
              loop ()
            end
          else
            failAt (inp, startP, TomlPos.Syntax, "K003", "expected bare or quoted key")
      | NONE =>
          failAt (inp, startP, TomlPos.Syntax, "K003", "expected key before end of input")
    end

  fun scanDottedKey (inp : input) : (key_part list * TomlPos.span) =
    let
      val startP = curPos inp
      val maxSegs = #maxKeySegments (TomlConfig.limitsOf (#cfg inp))
      val (firstPart, _) = scanSimpleKey inp
      fun loop (acc, count) =
        let
          val () = skipWs inp
        in
          case peek inp of
            SOME #"." =>
              let
                val _ = advanceAscii inp
                val () = skipWs inp
                val nextCount = count + 1
                val () =
                  case maxSegs of
                    SOME m =>
                      if nextCount > m then
                        failAt (inp, startP, TomlPos.Limit, "L003", "dotted key exceeds maxKeySegments limit")
                      else ()
                  | NONE => ()
                val (part, _) = scanSimpleKey inp
              in
                loop (part :: acc, nextCount)
              end
          | _ => (List.rev acc, makeSpan (inp, startP))
        end
    in
      loop ([firstPart], 1)
    end

  fun isDigit c = c >= #"0" andalso c <= #"9"
  fun isOctDigit c = c >= #"0" andalso c <= #"7"
  fun isBinDigit c = c = #"0" orelse c = #"1"

  fun isValueDelim c =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
    orelse c = #"#" orelse c = #"," orelse c = #"]" orelse c = #"}"

  fun isDatePrefix (s : string) : bool =
    String.size s = 10
    andalso isDigit (String.sub (s, 0))
    andalso isDigit (String.sub (s, 1))
    andalso isDigit (String.sub (s, 2))
    andalso isDigit (String.sub (s, 3))
    andalso String.sub (s, 4) = #"-"
    andalso isDigit (String.sub (s, 5))
    andalso isDigit (String.sub (s, 6))
    andalso String.sub (s, 7) = #"-"
    andalso isDigit (String.sub (s, 8))
    andalso isDigit (String.sub (s, 9))

  fun looksLikeDate (s : string) : bool =
    String.size s >= 10
    andalso isDigit (String.sub (s, 0))
    andalso isDigit (String.sub (s, 1))
    andalso isDigit (String.sub (s, 2))
    andalso isDigit (String.sub (s, 3))
    andalso String.sub (s, 4) = #"-"
    andalso isDigit (String.sub (s, 5))
    andalso isDigit (String.sub (s, 6))
    andalso String.sub (s, 7) = #"-"
    andalso isDigit (String.sub (s, 8))
    andalso isDigit (String.sub (s, 9))

  fun looksLikeTime (s : string) : bool =
    String.size s >= 5
    andalso isDigit (String.sub (s, 0))
    andalso isDigit (String.sub (s, 1))
    andalso String.sub (s, 2) = #":"
    andalso isDigit (String.sub (s, 3))
    andalso isDigit (String.sub (s, 4))

  val minInt64 : IntInf.int = ~(IntInf.pow (IntInf.fromInt 2, 63))
  val maxInt64 : IntInf.int = IntInf.pow (IntInf.fromInt 2, 63) - IntInf.fromInt 1

  fun checkInt64 (inp : input, startP : TomlPos.pos, v : IntInf.int) : IntInf.int =
    case TomlConfig.intRangeOf (#cfg inp) of
      TomlConfig.Arbitrary => v
    | TomlConfig.Int64 =>
        if v < minInt64 orelse v > maxInt64 then
          failAt (inp, startP, TomlPos.IntegerOverflow, "N001", "integer exceeds signed 64-bit bounds")
        else v

  fun parseRadixInt (inp : input, startP : TomlPos.pos, s : string, base : int, pred : char -> bool, radix : int_radix) : event =
    let
      val n = String.size s
      val () = if n <= 2 then failAt (inp, startP, TomlPos.Lexical, "N002", "missing digits after radix prefix") else ()
      val baseInf = IntInf.fromInt base
      fun loop (i, prevUnderscore, acc) =
        if i >= n then
          if prevUnderscore then
            failAt (inp, startP, TomlPos.Lexical, "N003", "trailing underscore in integer literal")
          else
            IntVal {value = checkInt64 (inp, startP, acc), raw = s, radix = radix}
        else
          let
            val c = String.sub (s, i)
          in
            if c = #"_" then
              if i = 2 orelse prevUnderscore then
                failAt (inp, startP, TomlPos.Lexical, "N003", "misplaced underscore in integer literal")
              else loop (i + 1, true, acc)
            else if pred c then
              let
                val d = case hexVal c of SOME v => v | NONE => 0
              in
                loop (i + 1, false, acc * baseInf + IntInf.fromInt d)
              end
            else
              failAt (inp, startP, TomlPos.Lexical, "N004", "invalid digit in radix integer literal")
          end
    in
      loop (2, false, IntInf.fromInt 0)
    end

  (* Validates strict TOML decimal integer starting at i0 (after optional sign). Returns IntInf value. *)
  fun parseDecDigits (inp : input, startP : TomlPos.pos, s : string, i0 : int, iEnd : int, allowLeadingZeros : bool) : IntInf.int =
    let
      val () = if i0 >= iEnd then failAt (inp, startP, TomlPos.Lexical, "N005", "missing digits in number") else ()
      val c0 = String.sub (s, i0)
      val () =
        if not (isDigit c0) then
          failAt (inp, startP, TomlPos.Lexical, "N005", "expected digit in number")
        else if not allowLeadingZeros andalso c0 = #"0" andalso i0 + 1 < iEnd then
          failAt (inp, startP, TomlPos.Lexical, "N006", "leading zeros are not allowed in decimal numbers")
        else ()
      val ten = IntInf.fromInt 10
      fun loop (i, prevUnder, acc) =
        if i >= iEnd then
          if prevUnder then failAt (inp, startP, TomlPos.Lexical, "N003", "trailing underscore in number")
          else acc
        else
          let
            val c = String.sub (s, i)
          in
            if c = #"_" then
              if prevUnder then failAt (inp, startP, TomlPos.Lexical, "N003", "consecutive underscores in number")
              else loop (i + 1, true, acc)
            else if isDigit c then
              loop (i + 1, false, acc * ten + IntInf.fromInt (Char.ord c - Char.ord #"0"))
            else
              failAt (inp, startP, TomlPos.Lexical, "N007", "invalid character in number")
          end
    in
      loop (i0, false, IntInf.fromInt 0)
    end

  (* Allocation-free validator for decimal digit runs with TOML underscore rules. *)
  fun validateDecDigits (inp : input, startP : TomlPos.pos, s : string, i0 : int, iEnd : int, allowLeadingZeros : bool) : unit =
    let
      val () = if i0 >= iEnd then failAt (inp, startP, TomlPos.Lexical, "N005", "missing digits in number") else ()
      val c0 = String.sub (s, i0)
      val () =
        if not (isDigit c0) then
          failAt (inp, startP, TomlPos.Lexical, "N005", "expected digit in number")
        else if not allowLeadingZeros andalso c0 = #"0" andalso i0 + 1 < iEnd then
          failAt (inp, startP, TomlPos.Lexical, "N006", "leading zeros are not allowed in decimal numbers")
        else ()
      fun loop (i, prevUnder) =
        if i >= iEnd then
          if prevUnder then failAt (inp, startP, TomlPos.Lexical, "N003", "trailing underscore in number")
          else ()
        else
          let
            val c = String.sub (s, i)
          in
            if c = #"_" then
              if prevUnder then failAt (inp, startP, TomlPos.Lexical, "N003", "consecutive underscores in number")
              else loop (i + 1, true)
            else if isDigit c then
              loop (i + 1, false)
            else
              failAt (inp, startP, TomlPos.Lexical, "N007", "invalid character in number")
          end
    in
      loop (i0 + 1, false)
    end

  fun validateFloatSyntax (inp : input, startP : TomlPos.pos, s : string) : unit =
    let
      val n = String.size s
      val i0 =
        if n > 0 andalso (String.sub (s, 0) = #"+" orelse String.sub (s, 0) = #"-") then 1 else 0
      fun findDotOrExp i =
        if i >= n then (NONE, NONE)
        else
          let
            val c = String.sub (s, i)
          in
            if c = #"." then
              let
                fun findExp j =
                  if j >= n then NONE
                  else if String.sub (s, j) = #"e" orelse String.sub (s, j) = #"E" then SOME j
                  else findExp (j + 1)
              in
                (SOME i, findExp (i + 1))
              end
            else if c = #"e" orelse c = #"E" then
              (NONE, SOME i)
            else
              findDotOrExp (i + 1)
          end
      val (dotOpt, expOpt) = findDotOrExp i0
      val intEnd =
        case (dotOpt, expOpt) of
          (SOME d, _) => d
        | (NONE, SOME e) => e
        | (NONE, NONE) => n
      val () = validateDecDigits (inp, startP, s, i0, intEnd, false)
      val () =
        case dotOpt of
          NONE => ()
        | SOME d =>
            let
              val fracEnd = case expOpt of SOME e => e | NONE => n
            in
              validateDecDigits (inp, startP, s, d + 1, fracEnd, true)
            end
      val () =
        case expOpt of
          NONE => ()
        | SOME e =>
            let
              val eStart =
                if e + 1 < n andalso (String.sub (s, e + 1) = #"+" orelse String.sub (s, e + 1) = #"-") then
                  e + 2
                else e + 1
            in
              validateDecDigits (inp, startP, s, eStart, n, true)
            end
    in
      ()
    end

  fun classifyRawValue (inp : input, startP : TomlPos.pos, s : string) : event =
    let
      val n = String.size s
    in
      if n = 0 then failAt (inp, startP, TomlPos.Syntax, "V001", "expected value")
      else if s = "true" then BoolVal true
      else if s = "false" then BoolVal false
      else if s = "inf" orelse s = "+inf" orelse s = "-inf"
              orelse s = "nan" orelse s = "+nan" orelse s = "-nan" then
        FloatVal {raw = s}
      else if looksLikeDate s orelse looksLikeTime s then
        let
          val ver = TomlConfig.versionOf (#cfg inp)
          val t =
            TomlDateTime.parseTemporal ver s
            handle TomlPos.TomlError e =>
              raise TomlPos.TomlError {
                category = #category e,
                code = #code e,
                message = #message e,
                span = makeSpan (inp, startP),
                context = #context e
              }
        in
          TemporalVal t
        end
      else
        let
          val () =
            case #maxNumberDigits (TomlConfig.limitsOf (#cfg inp)) of
              SOME m =>
                if n > m then failAt (inp, startP, TomlPos.Limit, "L004", "number literal exceeds maxNumberDigits limit")
                else ()
            | NONE => ()
          val c0 = String.sub (s, 0)
        in
          if n >= 2 andalso c0 = #"0" andalso String.sub (s, 1) = #"x" then
            parseRadixInt (inp, startP, s, 16, fn ch => Option.isSome (hexVal ch), Hex)
          else if n >= 2 andalso c0 = #"0" andalso String.sub (s, 1) = #"o" then
            parseRadixInt (inp, startP, s, 8, isOctDigit, Octal)
          else if n >= 2 andalso c0 = #"0" andalso String.sub (s, 1) = #"b" then
            parseRadixInt (inp, startP, s, 2, isBinDigit, Binary)
          else if c0 = #"+" orelse c0 = #"-" orelse isDigit c0 then
            let
              fun hasDotOrExp i =
                if i >= n then false
                else
                  let val c = String.sub (s, i)
                  in c = #"." orelse c = #"e" orelse c = #"E" orelse hasDotOrExp (i + 1) end
            in
              if hasDotOrExp 0 then
                (validateFloatSyntax (inp, startP, s); FloatVal {raw = s})
              else
                let
                  val (neg, i0) =
                    if c0 = #"-" then (true, 1)
                    else if c0 = #"+" then (false, 1)
                    else (false, 0)
                  val mag = parseDecDigits (inp, startP, s, i0, n, false)
                  val v = if neg then ~mag else mag
                in
                  IntVal {value = checkInt64 (inp, startP, v), raw = s, radix = Decimal}
                end
            end
          else
            failAt (inp, startP, TomlPos.Syntax, "V002", "unexpected token in value position: " ^ s)
        end
    end

  fun scanRawValue (inp : input) : (event * TomlPos.span) =
    let
      val startP = curPos inp
      val maxLen =
        case #maxNumberDigits (TomlConfig.limitsOf (#cfg inp)) of
          SOME m => Int.max (m, 64)
        | NONE => 1048576
      val buf = CharBuf.new 32
      fun scanChunk () =
        case peek inp of
          NONE => ()
        | SOME c =>
            if isValueDelim c then ()
            else
              let
                val ord = Char.ord c
              in
                if CharBuf.length buf > maxLen then
                  failAt (inp, startP, TomlPos.Limit, "L004", "scalar token exceeds maxNumberDigits limit")
                else if ord < 0x80 then
                  if isDisallowedSingleCtrl ord then
                    failHere (inp, TomlPos.ControlChar, "C007", "control character not allowed in value")
                  else
                    (CharBuf.pushChar (buf, advanceAscii inp); scanChunk ())
                else
                  failHere (inp, TomlPos.Syntax, "V003", "unexpected non-ASCII character in unquoted value")
              end
      val () = scanChunk ()
      val tok1 = CharBuf.toString buf
      (* Handle RFC 3339 / TOML space separator between YYYY-MM-DD and HH:MM... *)
      val () =
        if isDatePrefix tok1 then
          case peek inp of
            SOME #" " =>
              (case peekAt (inp, 1) of
                 SOME c2 =>
                   if isDigit c2 then
                     (CharBuf.pushChar (buf, advanceAscii inp); scanChunk ())
                   else ()
               | NONE => ())
          | _ => ()
        else ()
      val full = CharBuf.toString buf
      val ev = classifyRawValue (inp, startP, full)
    in
      (ev, makeSpan (inp, startP))
    end

  (* Parses a validated TOML float raw literal (with underscores or inf/nan) to IEEE-754 real. *)
  fun rawFloatToReal (s : string) : real =
    if s = "inf" orelse s = "+inf" then Real.posInf
    else if s = "-inf" then Real.negInf
    else if s = "nan" orelse s = "+nan" orelse s = "-nan" then 0.0 / 0.0
    else
      let
        val clean =
          String.translate (fn #"_" => "" | c => String.str c) s
      in
        case Real.fromString clean of
          SOME r => r
        | NONE => 0.0 / 0.0
      end

  (* Checks whether a string is a valid TOML float literal (special or finite with '.' or 'e'/'E'). *)
  fun isValidTomlFloatRaw (s : string) : bool =
    if s = "inf" orelse s = "+inf" orelse s = "-inf"
       orelse s = "nan" orelse s = "+nan" orelse s = "-nan" then
      true
    else
      let
        val n = String.size s
        fun hasDotOrExp i =
          if i >= n then false
          else
            let val c = String.sub (s, i)
            in c = #"." orelse c = #"e" orelse c = #"E" orelse hasDotOrExp (i + 1) end
      in
        if n = 0 orelse not (hasDotOrExp 0) then false
        else
          let
            val inp = fromString (TomlConfig.withLimits TomlConfig.unlimited TomlConfig.v1_1) s
          in
            (validateFloatSyntax (inp, TomlPos.start, s); true)
            handle TomlPos.TomlError _ => false
          end
      end

  (* Strictly parses a JSON / toml-test float string (no whitespace, '~', or trailing junk). *)
  fun parseStrictFloat (s : string) : real option =
    if s = "inf" orelse s = "+inf" then SOME Real.posInf
    else if s = "-inf" then SOME Real.negInf
    else if s = "nan" orelse s = "+nan" orelse s = "-nan" then SOME (0.0 / 0.0)
    else
      let
        val n = String.size s
        fun scanDigits i =
          if i < n andalso isDigit (String.sub (s, i)) then scanDigits (i + 1) else i
        val i0 =
          if n > 0 andalso (String.sub (s, 0) = #"+" orelse String.sub (s, 0) = #"-") then 1 else 0
        val i1 = scanDigits i0
      in
        if i1 = i0 then NONE
        else
          let
            val (okFrac, i2) =
              if i1 < n andalso String.sub (s, i1) = #"." then
                let val j = scanDigits (i1 + 1) in (j > i1 + 1, j) end
              else (true, i1)
          in
            if not okFrac then NONE
            else
              let
                val (okExp, i3) =
                  if i2 < n andalso (String.sub (s, i2) = #"e" orelse String.sub (s, i2) = #"E") then
                    let
                      val e0 =
                        if i2 + 1 < n andalso (String.sub (s, i2 + 1) = #"+" orelse String.sub (s, i2 + 1) = #"-") then
                          i2 + 2
                        else i2 + 1
                      val e1 = scanDigits e0
                    in
                      (e1 > e0, e1)
                    end
                  else (true, i2)
              in
                if okExp andalso i3 = n then Real.fromString s
                else NONE
              end
          end
      end
end
