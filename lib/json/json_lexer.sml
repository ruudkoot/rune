(* Rolling-window strict RFC 8259 + opt-in JSONC / JSON5 streaming lexer.

   Supports incremental chunk feeding (`NeedMore` checkpointing with exact
   1-byte chunk invariance), rolling prefix compaction for O(1) memory on
   multi-hundred-megabyte streams, exact 0-based byte offsets and 1-based
   line/column tracking, strict UTF-8 & surrogate-pair validation, and
   configurable DoS limits. *)
structure JsonLexer =
struct
  datatype comment_kind = LineComment | BlockComment

  datatype token =
      TLBrace
    | TRBrace
    | TLBracket
    | TRBracket
    | TColon
    | TComma
    | TNull
    | TBool of bool
    | TNumber of string
    | TString of string
    | TIdent of string       (* JSON5 unquoted identifier key *)
    | TComment of comment_kind * string
    | TRs                    (* RFC 7464 0x1E record separator *)
    | TEof

  datatype step_result =
      Tok of token * JsonPos.span * state
    | NeedMore of state

  and state = LState of {
    cfg : JsonConfig.config,
    buf : string,
    pos : int,             (* index into buf *)
    baseOff : IntInf.int,  (* absolute byte offset of buf[0] *)
    line : int,
    col : int,
    eof : bool,
    seenStart : bool,      (* BOM check done *)
    totalBytes : IntInf.int,
    rsAware : bool         (* emit TRs on 0x1E for RFC 7464 *)
  }

  val zeroInf : IntInf.int = IntInf.fromInt 0

  fun init (cfg : JsonConfig.config, rsAware : bool) : state =
    LState {
      cfg = cfg,
      buf = "",
      pos = 0,
      baseOff = zeroInf,
      line = 1,
      col = 1,
      eof = false,
      seenStart = false,
      totalBytes = zeroInf,
      rsAware = rsAware
    }

  fun curPos (LState s) : JsonPos.pos =
    {byteOffset = IntInf.+ (#baseOff s, IntInf.fromInt (#pos s)), bitOffset = 0, line = #line s, column = #col s}

  fun mkSpan (cfg : JsonConfig.config, p1 : JsonPos.pos, p2 : JsonPos.pos) : JsonPos.span =
    {source = JsonConfig.sourceNameOf cfg, startPos = p1, endPos = p2}

  fun failAt (cfg, cat, code, msg, p1, p2) =
    raise JsonPos.JsonError {
      category = cat,
      code = code,
      message = msg,
      span = mkSpan (cfg, p1, p2),
      context = NONE
    }

  fun checkInputLimit (cfg, totalBytes : IntInf.int, p) =
    case #maxInputBytes (JsonConfig.limitsOf cfg) of
      SOME lim =>
        if IntInf.> (totalBytes, IntInf.fromInt lim) then
          failAt (cfg, JsonPos.Limit, "E_MAX_INPUT_BYTES",
                  "input exceeds maxInputBytes limit (" ^ Int.toString lim ^ ")", p, p)
        else ()
    | NONE => ()

  (* Compact consumed prefix when appending new chunk or when prefix > 64 KiB *)
  fun feedBytes (LState s, chunk : string) : state =
    let
      val addLen = size chunk
      val newTotal = IntInf.+ (#totalBytes s, IntInf.fromInt addLen)
      val curP : JsonPos.pos = {byteOffset = IntInf.+ (#baseOff s, IntInf.fromInt (#pos s)), bitOffset = 0, line = #line s, column = #col s}
      val () = checkInputLimit (#cfg s, newTotal, curP)
    in
      if addLen = 0 then LState s
      else
        let
          val rem =
            if #pos s = 0 then #buf s
            else if #pos s >= size (#buf s) then ""
            else String.extract (#buf s, #pos s, NONE)
          val newBuf = if size rem = 0 then chunk else rem ^ chunk
        in
          LState {
            cfg = #cfg s,
            buf = newBuf,
            pos = 0,
            baseOff = IntInf.+ (#baseOff s, IntInf.fromInt (#pos s)),
            line = #line s,
            col = #col s,
            eof = #eof s,
            seenStart = #seenStart s,
            totalBytes = newTotal,
            rsAware = #rsAware s
          }
        end
    end

  fun markEof (LState s) : state =
    LState {
      cfg = #cfg s,
      buf = #buf s,
      pos = #pos s,
      baseOff = #baseOff s,
      line = #line s,
      col = #col s,
      eof = true,
      seenStart = #seenStart s,
      totalBytes = #totalBytes s,
      rsAware = #rsAware s
    }

  fun compactIfLarge (LState s) : state =
    if #pos s >= 65536 then
      let
        val rem =
          if #pos s >= size (#buf s) then ""
          else String.extract (#buf s, #pos s, NONE)
      in
        LState {
          cfg = #cfg s,
          buf = rem,
          pos = 0,
          baseOff = IntInf.+ (#baseOff s, IntInf.fromInt (#pos s)),
          line = #line s,
          col = #col s,
          eof = #eof s,
          seenStart = #seenStart s,
          totalBytes = #totalBytes s,
          rsAware = #rsAware s
        }
      end
    else LState s

  fun withPos (LState s, pos', line', col', seenStart') : state =
    compactIfLarge (LState {
      cfg = #cfg s,
      buf = #buf s,
      pos = pos',
      baseOff = #baseOff s,
      line = line',
      col = col',
      eof = #eof s,
      seenStart = seenStart',
      totalBytes = #totalBytes s,
      rsAware = #rsAware s
    })

  fun isJson5SpaceCp cp =
    cp = 0x09 orelse cp = 0x0A orelse cp = 0x0B orelse cp = 0x0C
    orelse cp = 0x0D orelse cp = 0x20 orelse cp = 0xA0 orelse cp = 0xFEFF
    orelse cp = 0x2028 orelse cp = 0x2029
    orelse cp = 0x1680 orelse (cp >= 0x2000 andalso cp <= 0x200A)
    orelse cp = 0x202F orelse cp = 0x205F orelse cp = 0x3000

  fun isJson5LineTermCp cp =
    cp = 0x0A orelse cp = 0x0D orelse cp = 0x2028 orelse cp = 0x2029

  fun isIdentStartCp cp =
    (cp >= 0x41 andalso cp <= 0x5A)
    orelse (cp >= 0x61 andalso cp <= 0x7A)
    orelse cp = 0x24 (* $ *)
    orelse cp = 0x5F (* _ *)
    orelse (cp >= 0x80 andalso
            (case CodePoint.category cp of
               CodePoint.UppercaseLetter => true
             | CodePoint.LowercaseLetter => true
             | CodePoint.TitlecaseLetter => true
             | CodePoint.ModifierLetter => true
             | CodePoint.OtherLetter => true
             | CodePoint.LetterNumber => true
             | _ => false))

  fun isIdentPartCp cp =
    isIdentStartCp cp
    orelse (cp >= 0x30 andalso cp <= 0x39)
    orelse cp = 0x200C orelse cp = 0x200D
    orelse (cp >= 0x80 andalso
            (case CodePoint.category cp of
               CodePoint.NonspacingMark => true
             | CodePoint.SpacingMark => true
             | CodePoint.DecimalNumber => true
             | CodePoint.ConnectorPunctuation => true
             | _ => false))

  (* Expected UTF-8 sequence length from lead byte *)
  fun utf8LeadLen b =
    if b < 0x80 then 1
    else if b >= 0xC2 andalso b <= 0xDF then 2
    else if b >= 0xE0 andalso b <= 0xEF then 3
    else if b >= 0xF0 andalso b <= 0xF4 then 4
    else 0

  datatype utf8_step =
      UChar of int * int    (* code point, byte len *)
    | UNeedMore
    | UInvalid

  fun decodeAt (buf : string, i : int, n : int, eof : bool) : utf8_step =
    let
      val b = Char.ord (String.sub (buf, i))
    in
      if b < 0x80 then UChar (b, 1)
      else
        let val need = utf8LeadLen b
        in
          if need = 0 then UInvalid
          else if i + need > n then
            if eof then UInvalid else UNeedMore
          else
            case Utf8.decode (buf, i) of
              SOME (cp, k) => UChar (cp, k)
            | NONE => UInvalid
        end
    end

  fun parseHex4 (buf : string, i : int) : int option =
    case (Ascii.hexVal (String.sub (buf, i)),
          Ascii.hexVal (String.sub (buf, i + 1)),
          Ascii.hexVal (String.sub (buf, i + 2)),
          Ascii.hexVal (String.sub (buf, i + 3))) of
      (SOME a, SOME b, SOME c, SOME d) => SOME (a * 4096 + b * 256 + c * 16 + d)
    | _ => NONE

  fun parseHex2 (buf : string, i : int) : int option =
    case (Ascii.hexVal (String.sub (buf, i)),
          Ascii.hexVal (String.sub (buf, i + 1))) of
      (SOME a, SOME b) => SOME (a * 16 + b)
    | _ => NONE

  (* Scan next token (skipping whitespace; returning comments as TComment when
     comments are enabled in the dialect). *)
  fun nextToken (st as LState s) : step_result =
    let
      val cfg = #cfg s
      val dialect = JsonConfig.dialectOf cfg
      val allowComments = (dialect = JsonConfig.Jsonc orelse dialect = JsonConfig.Json5)
      val isJson5 = (dialect = JsonConfig.Json5)
      val buf = #buf s
      val n = size buf
      val eof = #eof s
      val baseOff = #baseOff s
      val limits = JsonConfig.limitsOf cfg

      fun mkP (i, ln, cl) : JsonPos.pos =
        {byteOffset = IntInf.+ (baseOff, IntInf.fromInt i), bitOffset = 0, line = ln, column = cl}

      (* Step 0: Optional UTF-8 BOM at byte 0 *)
      fun handleStart () =
        if #seenStart s then skipWs (#pos s, #line s, #col s)
        else if n - #pos s < 3 andalso not eof then
          (* Wait until we have at least 3 bytes or EOF if byte 0 could be 0xEF *)
          if #pos s < n andalso Char.ord (String.sub (buf, #pos s)) <> 0xEF then
            skipWs (#pos s, #line s, #col s)
          else NeedMore st
        else if #pos s + 3 <= n
                andalso Char.ord (String.sub (buf, #pos s)) = 0xEF
                andalso Char.ord (String.sub (buf, #pos s + 1)) = 0xBB
                andalso Char.ord (String.sub (buf, #pos s + 2)) = 0xBF then
          if JsonConfig.allowBomOf cfg then
            skipWs (#pos s + 3, #line s, #col s)
          else
            let val p0 = mkP (#pos s, #line s, #col s)
                val p1 = mkP (#pos s + 3, #line s, #col s)
            in failAt (cfg, JsonPos.Utf8, "E_BOM", "UTF-8 BOM is not allowed in strict RFC 8259 JSON", p0, p1) end
        else
          skipWs (#pos s, #line s, #col s)

      and skipWs (i, ln, cl) =
        if i >= n then
          if eof then
            let val p = mkP (i, ln, cl)
            in Tok (TEof, mkSpan (cfg, p, p), withPos (st, i, ln, cl, true)) end
          else
            NeedMore (withPos (st, i, ln, cl, true))
        else
          let val c = String.sub (buf, i)
          in
            if c = #" " orelse c = #"\t" then skipWs (i + 1, ln, cl + 1)
            else if c = #"\n" then skipWs (i + 1, ln + 1, 1)
            else if c = #"\r" then
              if i + 1 < n then
                if String.sub (buf, i + 1) = #"\n" then skipWs (i + 2, ln + 1, 1)
                else skipWs (i + 1, ln + 1, 1)
              else if eof then skipWs (i + 1, ln + 1, 1)
              else NeedMore (withPos (st, i, ln, cl, true))
            else if isJson5 andalso (c = #"\011" orelse c = #"\012") then
              skipWs (i + 1, ln, cl + 1)
            else if isJson5 andalso Char.ord c >= 0x80 then
              (case decodeAt (buf, i, n, eof) of
                 UNeedMore => NeedMore (withPos (st, i, ln, cl, true))
               | UInvalid =>
                   let val p = mkP (i, ln, cl)
                   in failAt (cfg, JsonPos.Utf8, "E_UTF8", "invalid UTF-8 byte sequence", p, p) end
               | UChar (cp, k) =>
                   if isJson5SpaceCp cp then
                     if cp = 0x2028 orelse cp = 0x2029 then skipWs (i + k, ln + 1, 1)
                     else skipWs (i + k, ln, cl + 1)
                   else
                     scanToken (i, ln, cl))
            else
              scanToken (i, ln, cl)
          end

      and scanToken (i, ln, cl) =
        let
          val saved = withPos (st, i, ln, cl, true)
          val startP = mkP (i, ln, cl)
          val c = String.sub (buf, i)
          val b = Char.ord c
          fun single tok =
            let val endP = mkP (i + 1, ln, cl + 1)
            in Tok (tok, mkSpan (cfg, startP, endP), withPos (st, i + 1, ln, cl + 1, true)) end
        in
          case c of
            #"{" => single TLBrace
          | #"}" => single TRBrace
          | #"[" => single TLBracket
          | #"]" => single TRBracket
          | #":" => single TColon
          | #"," => single TComma
          | #"\"" => scanString (saved, startP, i, ln, cl, #"\"")
          | #"'" =>
              if isJson5 then scanString (saved, startP, i, ln, cl, #"'")
              else failAt (cfg, JsonPos.DialectError, "E_SINGLE_QUOTE",
                           "single-quoted strings require JSON5 dialect", startP, mkP (i + 1, ln, cl + 1))
          | #"/" => scanComment (saved, startP, i, ln, cl)
          | #"\030" =>
              if #rsAware s then single TRs
              else failAt (cfg, JsonPos.Lexical, "E_CHAR", "unexpected byte 0x1E", startP, mkP (i + 1, ln, cl + 1))
          | _ =>
              if c = #"-" orelse Ascii.isDigit c then
                scanNumber (saved, startP, i, ln, cl)
              else if (c = #"+" orelse c = #".") then
                if isJson5 then scanNumber (saved, startP, i, ln, cl)
                else failAt (cfg, JsonPos.Lexical, "E_NUMBER",
                             "leading '" ^ String.str c ^ "' in number requires JSON5 dialect",
                             startP, mkP (i + 1, ln, cl + 1))
              else if Ascii.isAlpha c then
                scanWordOrIdent (saved, startP, i, ln, cl)
              else if isJson5 andalso (c = #"$" orelse c = #"_" orelse c = #"\\" orelse b >= 0x80) then
                scanWordOrIdent (saved, startP, i, ln, cl)
              else
                failAt (cfg, JsonPos.Lexical, "E_UNEXPECTED_CHAR",
                        "unexpected character in JSON input", startP, mkP (i + 1, ln, cl + 1))
        end

      and scanComment (saved, startP, i, ln, cl) =
        if i + 1 >= n then
          if eof then
            failAt (cfg, JsonPos.Lexical, "E_SLASH", "unexpected '/' at end of input", startP, mkP (i + 1, ln, cl + 1))
          else NeedMore saved
        else
          let val c2 = String.sub (buf, i + 1)
          in
            if c2 = #"/" then
              if not allowComments then
                failAt (cfg, JsonPos.DialectError, "E_COMMENT",
                        "comments are not allowed in strict RFC 8259 JSON (enable JsonConfig.jsonc or json5)",
                        startP, mkP (i + 2, ln, cl + 2))
              else
                let
                  fun go (j, curCl) =
                    if j >= n then
                      if eof then
                        let val text = String.substring (buf, i + 2, j - (i + 2))
                            val endP = mkP (j, ln, curCl)
                        in Tok (TComment (LineComment, text), mkSpan (cfg, startP, endP), withPos (st, j, ln, curCl, true)) end
                      else NeedMore saved
                    else
                      case decodeAt (buf, j, n, eof) of
                        UNeedMore => NeedMore saved
                      | UInvalid =>
                          failAt (cfg, JsonPos.Utf8, "E_UTF8", "invalid UTF-8 inside line comment",
                                  mkP (j, ln, curCl), mkP (j + 1, ln, curCl + 1))
                      | UChar (cp, k) =>
                          if cp = 0x0A orelse cp = 0x0D orelse (isJson5 andalso isJson5LineTermCp cp) then
                            let val text = String.substring (buf, i + 2, j - (i + 2))
                                val endP = mkP (j, ln, curCl)
                            in Tok (TComment (LineComment, text), mkSpan (cfg, startP, endP), withPos (st, j, ln, curCl, true)) end
                          else go (j + k, curCl + 1)
                in
                  go (i + 2, cl + 2)
                end
            else if c2 = #"*" then
              if not allowComments then
                failAt (cfg, JsonPos.DialectError, "E_COMMENT",
                        "block comments are not allowed in strict RFC 8259 JSON (enable JsonConfig.jsonc or json5)",
                        startP, mkP (i + 2, ln, cl + 2))
              else
                let
                  fun go (j, curLn, curCl) =
                    if j >= n then
                      if eof then
                        failAt (cfg, JsonPos.Lexical, "E_UNTERMINATED_COMMENT",
                                "unterminated '/*' block comment", startP, mkP (j, curLn, curCl))
                      else NeedMore saved
                    else if String.sub (buf, j) = #"*" then
                      if j + 1 >= n then
                        if eof then
                          failAt (cfg, JsonPos.Lexical, "E_UNTERMINATED_COMMENT",
                                  "unterminated '/*' block comment", startP, mkP (j + 1, curLn, curCl + 1))
                        else NeedMore saved
                      else if String.sub (buf, j + 1) = #"/" then
                        let val text = String.substring (buf, i + 2, j - (i + 2))
                            val endP = mkP (j + 2, curLn, curCl + 2)
                        in Tok (TComment (BlockComment, text), mkSpan (cfg, startP, endP), withPos (st, j + 2, curLn, curCl + 2, true)) end
                      else go (j + 1, curLn, curCl + 1)
                    else
                      case decodeAt (buf, j, n, eof) of
                        UNeedMore => NeedMore saved
                      | UInvalid =>
                          failAt (cfg, JsonPos.Utf8, "E_UTF8", "invalid UTF-8 inside block comment",
                                  mkP (j, curLn, curCl), mkP (j + 1, curLn, curCl + 1))
                      | UChar (cp, k) =>
                          if cp = 0x0A then go (j + 1, curLn + 1, 1)
                          else if cp = 0x0D then
                            if j + 1 < n then
                              if String.sub (buf, j + 1) = #"\n" then go (j + 2, curLn + 1, 1)
                              else go (j + 1, curLn + 1, 1)
                            else if eof then go (j + 1, curLn + 1, 1)
                            else NeedMore saved
                          else if isJson5 andalso (cp = 0x2028 orelse cp = 0x2029) then
                            go (j + k, curLn + 1, 1)
                          else go (j + k, curLn, curCl + 1)
                in
                  go (i + 2, ln, cl + 2)
                end
            else
              failAt (cfg, JsonPos.Lexical, "E_SLASH", "unexpected '/' in JSON input",
                      startP, mkP (i + 1, ln, cl + 1))
          end

      and scanString (saved, startP, i, ln, cl, quote : char) =
        let
          val maxBytes = #maxStringBytes limits
          val out = CharBuf.new 32
          fun checkLen (j, curLn, curCl) =
            case maxBytes of
              SOME lim =>
                if CharBuf.length out > lim then
                  failAt (cfg, JsonPos.Limit, "E_MAX_STRING_BYTES",
                          "string exceeds maxStringBytes limit (" ^ Int.toString lim ^ ")",
                          startP, mkP (j, curLn, curCl))
                else ()
            | NONE => ()
          fun go (j, curLn, curCl) =
            if j >= n then
              if eof then
                failAt (cfg, JsonPos.Lexical, "E_UNTERMINATED_STRING",
                        "unterminated string literal", startP, mkP (j, curLn, curCl))
              else NeedMore saved
            else
              let val c = String.sub (buf, j)
                  val b = Char.ord c
              in
                if c = quote then
                  let val endP = mkP (j + 1, curLn, curCl + 1)
                  in Tok (TString (CharBuf.toString out), mkSpan (cfg, startP, endP),
                          withPos (st, j + 1, curLn, curCl + 1, true)) end
                else if c = #"\\" then
                  if j + 1 >= n then
                    if eof then
                      failAt (cfg, JsonPos.Lexical, "E_ESCAPE", "trailing backslash in string",
                              mkP (j, curLn, curCl), mkP (j + 1, curLn, curCl + 1))
                    else NeedMore saved
                  else
                    let val e = String.sub (buf, j + 1)
                    in
                      case e of
                        #"\"" => (CharBuf.pushChar (out, #"\""); checkLen (j + 2, curLn, curCl + 2); go (j + 2, curLn, curCl + 2))
                      | #"\\" => (CharBuf.pushChar (out, #"\\"); checkLen (j + 2, curLn, curCl + 2); go (j + 2, curLn, curCl + 2))
                      | #"/"  => (CharBuf.pushChar (out, #"/");  checkLen (j + 2, curLn, curCl + 2); go (j + 2, curLn, curCl + 2))
                      | #"b"  => (CharBuf.pushChar (out, #"\b"); checkLen (j + 2, curLn, curCl + 2); go (j + 2, curLn, curCl + 2))
                      | #"f"  => (CharBuf.pushChar (out, #"\f"); checkLen (j + 2, curLn, curCl + 2); go (j + 2, curLn, curCl + 2))
                      | #"n"  => (CharBuf.pushChar (out, #"\n"); checkLen (j + 2, curLn, curCl + 2); go (j + 2, curLn, curCl + 2))
                      | #"r"  => (CharBuf.pushChar (out, #"\r"); checkLen (j + 2, curLn, curCl + 2); go (j + 2, curLn, curCl + 2))
                      | #"t"  => (CharBuf.pushChar (out, #"\t"); checkLen (j + 2, curLn, curCl + 2); go (j + 2, curLn, curCl + 2))
                      | #"u"  =>
                          if j + 6 > n then
                            if eof then
                              failAt (cfg, JsonPos.Lexical, "E_ESCAPE", "incomplete \\u escape in string",
                                      mkP (j, curLn, curCl), mkP (n, curLn, curCl + (n - j)))
                            else NeedMore saved
                          else
                            (case parseHex4 (buf, j + 2) of
                               NONE =>
                                 failAt (cfg, JsonPos.Lexical, "E_ESCAPE", "invalid hex digits in \\u escape",
                                         mkP (j, curLn, curCl), mkP (j + 6, curLn, curCl + 6))
                             | SOME u1 =>
                                 if u1 >= 0xD800 andalso u1 <= 0xDBFF then
                                   (* High surrogate: MUST be followed by \uDC00..\uDFFF *)
                                   if j + 6 < n andalso String.sub (buf, j + 6) <> #"\\" then
                                     failAt (cfg, JsonPos.Utf8, "E_SURROGATE",
                                             "lone high surrogate in string escape",
                                             mkP (j, curLn, curCl), mkP (j + 6, curLn, curCl + 6))
                                   else if j + 7 < n andalso String.sub (buf, j + 7) <> #"u" then
                                     failAt (cfg, JsonPos.Utf8, "E_SURROGATE",
                                             "lone high surrogate in string escape",
                                             mkP (j, curLn, curCl), mkP (j + 6, curLn, curCl + 6))
                                   else if j + 12 > n then
                                     if eof then
                                       failAt (cfg, JsonPos.Utf8, "E_SURROGATE",
                                               "lone high surrogate in string escape",
                                               mkP (j, curLn, curCl), mkP (j + 6, curLn, curCl + 6))
                                     else NeedMore saved
                                   else
                                     (case parseHex4 (buf, j + 8) of
                                        SOME u2 =>
                                          if u2 >= 0xDC00 andalso u2 <= 0xDFFF then
                                            let val cp = 0x10000 + (u1 - 0xD800) * 0x400 + (u2 - 0xDC00)
                                            in CharBuf.pushString (out, Utf8.encode cp);
                                               checkLen (j + 12, curLn, curCl + 12);
                                               go (j + 12, curLn, curCl + 12) end
                                          else
                                            failAt (cfg, JsonPos.Utf8, "E_SURROGATE",
                                                    "high surrogate not followed by low surrogate",
                                                    mkP (j, curLn, curCl), mkP (j + 12, curLn, curCl + 12))
                                      | NONE =>
                                          failAt (cfg, JsonPos.Lexical, "E_ESCAPE",
                                                  "invalid hex digits in trailing \\u escape",
                                                  mkP (j + 6, curLn, curCl + 6), mkP (j + 12, curLn, curCl + 12)))
                                 else if u1 >= 0xDC00 andalso u1 <= 0xDFFF then
                                   failAt (cfg, JsonPos.Utf8, "E_SURROGATE",
                                           "lone low surrogate in string escape",
                                           mkP (j, curLn, curCl), mkP (j + 6, curLn, curCl + 6))
                                 else
                                   (CharBuf.pushString (out, Utf8.encode u1);
                                    checkLen (j + 6, curLn, curCl + 6);
                                    go (j + 6, curLn, curCl + 6)))
                      | _ =>
                          if not isJson5 then
                            failAt (cfg, JsonPos.Lexical, "E_ESCAPE",
                                    "invalid escape sequence '\\" ^ String.str e ^ "'",
                                    mkP (j, curLn, curCl), mkP (j + 2, curLn, curCl + 2))
                          else if e = #"'" then
                            (CharBuf.pushChar (out, #"'"); checkLen (j + 2, curLn, curCl + 2); go (j + 2, curLn, curCl + 2))
                          else if e = #"v" then
                            (CharBuf.pushChar (out, #"\011"); checkLen (j + 2, curLn, curCl + 2); go (j + 2, curLn, curCl + 2))
                          else if e = #"0" then
                            if j + 2 >= n andalso not eof then NeedMore saved
                            else if j + 2 < n andalso Ascii.isDigit (String.sub (buf, j + 2)) then
                              failAt (cfg, JsonPos.Lexical, "E_ESCAPE",
                                      "octal escape sequence is not allowed in JSON5",
                                      mkP (j, curLn, curCl), mkP (j + 3, curLn, curCl + 3))
                            else (CharBuf.pushChar (out, #"\000"); checkLen (j + 2, curLn, curCl + 2); go (j + 2, curLn, curCl + 2))
                          else if e = #"x" then
                            if j + 4 > n then
                              if eof then
                                failAt (cfg, JsonPos.Lexical, "E_ESCAPE", "incomplete \\x escape in JSON5 string",
                                        mkP (j, curLn, curCl), mkP (n, curLn, curCl + (n - j)))
                              else NeedMore saved
                            else
                              (case parseHex2 (buf, j + 2) of
                                 SOME h => (CharBuf.pushString (out, Utf8.encode h);
                                            checkLen (j + 4, curLn, curCl + 4);
                                            go (j + 4, curLn, curCl + 4))
                               | NONE => failAt (cfg, JsonPos.Lexical, "E_ESCAPE",
                                                 "invalid hex digits in \\x escape",
                                                 mkP (j, curLn, curCl), mkP (j + 4, curLn, curCl + 4)))
                          else if e = #"\n" then
                            go (j + 2, curLn + 1, 1)
                          else if e = #"\r" then
                            if j + 2 < n then
                              if String.sub (buf, j + 2) = #"\n" then go (j + 3, curLn + 1, 1)
                              else go (j + 2, curLn + 1, 1)
                            else if eof then go (j + 2, curLn + 1, 1)
                            else NeedMore saved
                          else if Ascii.isDigit e then
                            failAt (cfg, JsonPos.Lexical, "E_ESCAPE",
                                    "numeric escape sequence is not allowed in JSON5",
                                    mkP (j, curLn, curCl), mkP (j + 2, curLn, curCl + 2))
                          else
                            (* JSON5 single escaped non-special character (including line terminators U+2028/U+2029) *)
                            (case decodeAt (buf, j + 1, n, eof) of
                               UNeedMore => NeedMore saved
                             | UInvalid =>
                                 failAt (cfg, JsonPos.Utf8, "E_UTF8", "invalid UTF-8 after backslash",
                                         mkP (j + 1, curLn, curCl + 1), mkP (j + 2, curLn, curCl + 2))
                             | UChar (cp, k) =>
                                 if cp = 0x2028 orelse cp = 0x2029 then go (j + 1 + k, curLn + 1, 1)
                                 else (CharBuf.pushSubstring (out, Substring.substring (buf, j + 1, k));
                                       checkLen (j + 1 + k, curLn, curCl + 2);
                                       go (j + 1 + k, curLn, curCl + 2)))
                    end
                else if b < 0x20 then
                  if isJson5 andalso b <> 0x0A andalso b <> 0x0D then
                    (CharBuf.pushChar (out, c); checkLen (j + 1, curLn, curCl + 1); go (j + 1, curLn, curCl + 1))
                  else
                    failAt (cfg, JsonPos.Lexical, "E_CONTROL",
                            "unescaped control character in string",
                            mkP (j, curLn, curCl), mkP (j + 1, curLn, curCl + 1))
                else if b < 0x80 then
                  (CharBuf.pushChar (out, c); checkLen (j + 1, curLn, curCl + 1); go (j + 1, curLn, curCl + 1))
                else
                  case decodeAt (buf, j, n, eof) of
                    UNeedMore => NeedMore saved
                  | UInvalid =>
                      failAt (cfg, JsonPos.Utf8, "E_UTF8", "invalid UTF-8 byte sequence in string",
                              mkP (j, curLn, curCl), mkP (j + 1, curLn, curCl + 1))
                  | UChar (_, k) =>
                      (CharBuf.pushSubstring (out, Substring.substring (buf, j, k));
                       checkLen (j + k, curLn, curCl + 1);
                       go (j + k, curLn, curCl + 1))
              end
        in
          go (i + 1, ln, cl + 1)
        end

      and checkNumLen (startP, len, j, curLn, curCl) =
        case #maxNumberBytes limits of
          SOME lim =>
            if len > lim then
              failAt (cfg, JsonPos.Limit, "E_MAX_NUMBER_BYTES",
                      "number literal exceeds maxNumberBytes limit (" ^ Int.toString lim ^ ")",
                      startP, mkP (j, curLn, curCl))
            else ()
        | NONE => ()

      and scanNumber (saved, startP, i, ln, cl) =
        let
          (* First handle JSON5 signed Infinity / NaN / hex 0x... *)
          fun finishNum j =
            let
              val len = j - i
              val () = checkNumLen (startP, len, j, ln, cl + len)
              val raw = String.substring (buf, i, len)
              val endP = mkP (j, ln, cl + len)
            in
              Tok (TNumber raw, mkSpan (cfg, startP, endP), withPos (st, j, ln, cl + len, true))
            end

          fun scanRawRun j =
            if j >= n then
              if eof then SOME j else NONE
            else
              let val c = String.sub (buf, j)
              in
                if Ascii.isAlphaNum c orelse c = #"." orelse c = #"+" orelse c = #"-" then
                  (checkNumLen (startP, j - i + 1, j + 1, ln, cl + (j - i + 1));
                   scanRawRun (j + 1))
                else SOME j
              end
        in
          case scanRawRun i of
            NONE => NeedMore saved
          | SOME j =>
              let
                val len = j - i
                val raw = String.substring (buf, i, len)
              in
                if not isJson5 then
                  if JsonUtil.isValidRfcNumber raw then finishNum j
                  else
                    failAt (cfg, JsonPos.Lexical, "E_NUMBER",
                            "malformed JSON number '" ^ raw ^ "'",
                            startP, mkP (j, ln, cl + len))
                else
                  (* Validate JSON5 number grammar *)
                  let
                    val (hasSign, k0) =
                      if len > 0 andalso (String.sub (raw, 0) = #"-" orelse String.sub (raw, 0) = #"+")
                      then (true, 1) else (false, 0)
                    val body = String.extract (raw, k0, NONE)
                    fun isHexStr s =
                      size s >= 3 andalso String.sub (s, 0) = #"0"
                      andalso (String.sub (s, 1) = #"x" orelse String.sub (s, 1) = #"X")
                      andalso CharVector.all Ascii.isHexDigit (String.extract (s, 2, NONE))
                    fun isJson5Dec s =
                      let
                        val m = size s
                        fun digits p = if p < m andalso Ascii.isDigit (String.sub (s, p)) then digits (p + 1) else p
                      in
                        if m = 0 then false
                        else
                          let
                            val (afterFrac, okMant) =
                              if String.sub (s, 0) = #"." then
                                let val f = digits 1
                                in (f, f > 1) end
                              else
                                let
                                  val iEnd =
                                    if String.sub (s, 0) = #"0" then 1
                                    else if Ascii.isDigit (String.sub (s, 0)) then digits 0
                                    else ~1
                                in
                                  if iEnd < 0 then (~1, false)
                                  else if iEnd < m andalso String.sub (s, iEnd) = #"." then
                                    (digits (iEnd + 1), true)
                                  else (iEnd, true)
                                end
                          in
                            if not okMant then false
                            else if afterFrac = m then true
                            else if String.sub (s, afterFrac) = #"e" orelse String.sub (s, afterFrac) = #"E" then
                              let
                                val e0 =
                                  if afterFrac + 1 < m andalso
                                     (String.sub (s, afterFrac + 1) = #"+" orelse String.sub (s, afterFrac + 1) = #"-")
                                  then afterFrac + 2 else afterFrac + 1
                                val e1 = digits e0
                              in e1 > e0 andalso e1 = m end
                            else false
                          end
                      end
                    val valid =
                      body = "Infinity" orelse body = "NaN" orelse isHexStr body orelse isJson5Dec body
                    val _ = hasSign
                  in
                    if valid then finishNum j
                    else
                      failAt (cfg, JsonPos.Lexical, "E_NUMBER",
                              "malformed JSON5 number '" ^ raw ^ "'",
                              startP, mkP (j, ln, cl + len))
                  end
              end
        end

      and scanWordOrIdent (saved, startP, i, ln, cl) =
        if not isJson5 then
          (* Strict RFC 8259 / JSONC: only true, false, null *)
          let
            fun scanAlphaNum j =
              if j - i >= 64 then SOME j
              else if j >= n then if eof then SOME j else NONE
              else if Ascii.isAlphaNum (String.sub (buf, j)) then scanAlphaNum (j + 1)
              else SOME j
          in
            case scanAlphaNum i of
              NONE => NeedMore saved
            | SOME j =>
                let
                  val word = String.substring (buf, i, j - i)
                  val endP = mkP (j, ln, cl + (j - i))
                  val st' = withPos (st, j, ln, cl + (j - i), true)
                in
                  case word of
                    "true" => Tok (TBool true, mkSpan (cfg, startP, endP), st')
                  | "false" => Tok (TBool false, mkSpan (cfg, startP, endP), st')
                  | "null" => Tok (TNull, mkSpan (cfg, startP, endP), st')
                  | _ => failAt (cfg, JsonPos.Lexical, "E_KEYWORD",
                                 "unexpected identifier '" ^ word ^ "'", startP, endP)
                end
          end
        else
          (* JSON5 identifier / keyword (supports \uXXXX escapes and Unicode IDs) *)
          let
            val maxBytes = #maxStringBytes limits
            val out = CharBuf.new 16
            fun checkIdentLen (j, curCl) =
              case maxBytes of
                SOME lim =>
                  if CharBuf.length out > lim then
                    failAt (cfg, JsonPos.Limit, "E_MAX_STRING_BYTES",
                            "identifier exceeds maxStringBytes limit (" ^ Int.toString lim ^ ")",
                            startP, mkP (j, ln, curCl))
                  else ()
              | NONE => ()
            fun go (j, curCl, isFirst, hadEscape) =
              if j >= n then
                if eof then
                  if isFirst then
                    failAt (cfg, JsonPos.Lexical, "E_IDENT", "unexpected character", startP, mkP (j, ln, curCl))
                  else
                    let val s = CharBuf.toString out
                        val endP = mkP (j, ln, curCl)
                        val st' = withPos (st, j, ln, curCl, true)
                    in finishJson5Word (s, hadEscape, startP, endP, st') end
                else NeedMore saved
              else if String.sub (buf, j) = #"\\" then
                if j + 6 > n then
                  if eof then
                    failAt (cfg, JsonPos.Lexical, "E_ESCAPE", "incomplete \\u escape in JSON5 identifier",
                            mkP (j, ln, curCl), mkP (n, ln, curCl + (n - j)))
                  else NeedMore saved
                else if String.sub (buf, j + 1) <> #"u" then
                  failAt (cfg, JsonPos.Lexical, "E_ESCAPE", "invalid escape in JSON5 identifier",
                          mkP (j, ln, curCl), mkP (j + 2, ln, curCl + 2))
                else
                  (case parseHex4 (buf, j + 2) of
                     NONE => failAt (cfg, JsonPos.Lexical, "E_ESCAPE", "invalid hex in identifier \\u escape",
                                     mkP (j, ln, curCl), mkP (j + 6, ln, curCl + 6))
                   | SOME cp =>
                       if (if isFirst then isIdentStartCp cp else isIdentPartCp cp) then
                         (CharBuf.pushString (out, Utf8.encode cp);
                          checkIdentLen (j + 6, curCl + 6);
                          go (j + 6, curCl + 6, false, true))
                       else
                         failAt (cfg, JsonPos.Lexical, "E_IDENT", "invalid Unicode escape in identifier",
                                 mkP (j, ln, curCl), mkP (j + 6, ln, curCl + 6)))
              else
                case decodeAt (buf, j, n, eof) of
                  UNeedMore => NeedMore saved
                | UInvalid =>
                    failAt (cfg, JsonPos.Utf8, "E_UTF8", "invalid UTF-8 in identifier",
                            mkP (j, ln, curCl), mkP (j + 1, ln, curCl + 1))
                | UChar (cp, k) =>
                    if (if isFirst then isIdentStartCp cp else isIdentPartCp cp) then
                      (CharBuf.pushSubstring (out, Substring.substring (buf, j, k));
                       checkIdentLen (j + k, curCl + 1);
                       go (j + k, curCl + 1, false, hadEscape))
                    else if isFirst then
                      failAt (cfg, JsonPos.Lexical, "E_UNEXPECTED_CHAR",
                              "unexpected character in JSON5 input", startP, mkP (j + k, ln, curCl + 1))
                    else
                      let val s = CharBuf.toString out
                          val endP = mkP (j, ln, curCl)
                          val st' = withPos (st, j, ln, curCl, true)
                      in finishJson5Word (s, hadEscape, startP, endP, st') end

            and finishJson5Word (w, hadEscape, sp1, sp2, st') =
              if hadEscape then Tok (TIdent w, mkSpan (cfg, sp1, sp2), st')
              else
                case w of
                  "true" => Tok (TBool true, mkSpan (cfg, sp1, sp2), st')
                | "false" => Tok (TBool false, mkSpan (cfg, sp1, sp2), st')
                | "null" => Tok (TNull, mkSpan (cfg, sp1, sp2), st')
                | "Infinity" => Tok (TNumber "Infinity", mkSpan (cfg, sp1, sp2), st')
                | "NaN" => Tok (TNumber "NaN", mkSpan (cfg, sp1, sp2), st')
                | _ => Tok (TIdent w, mkSpan (cfg, sp1, sp2), st')
          in
            go (i, cl, true, false)
          end
    in
      handleStart ()
    end
end
