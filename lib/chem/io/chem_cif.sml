(* Unified STAR / CIF 1.1 and CIF 2.0 parser and serializer.

   Implements: CHEM_CIF *)
structure ChemCif :> CHEM_CIF =
struct
  datatype value =
      VUnknown
    | VInapplicable
    | VScalar of string
    | VList of value list
    | VTable of (string * value) list

  type loop_table = {
    tags : string list,
    rows : value list list
  }

  datatype item =
      TagItem of string * value
    | LoopItem of loop_table

  type save_frame = {
    name : string,
    items : item list
  }

  type block = {
    name : string,
    items : item list,
    saveFrames : save_frame list
  }

  type cif_doc = {
    version : string,
    blocks : block list
  }

  (* ---- Character, String, and Numeric Helpers ---- *)

  fun isWs (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\f"

  fun isV2Delim (c : char) : bool =
    c = #"[" orelse c = #"]" orelse c = #"{" orelse c = #"}"

  fun isCtrlChar (c : char) : bool =
    let
      val k = Char.ord c
    in
      (k < 32 andalso c <> #"\t" andalso c <> #"\n" andalso c <> #"\r" andalso c <> #"\f")
      orelse k = 127
    end

  fun toLowerAscii (s : string) : string =
    String.map Char.toLower s

  fun eqCaseInsensitive (a : string, b : string) : bool =
    String.size a = String.size b andalso toLowerAscii a = toLowerAscii b

  fun trimWs (s : string) : string =
    Substring.string
      (Substring.dropr isWs (Substring.dropl isWs (Substring.full s)))

  fun hasSubstring (needle : string, haystack : string) : bool =
    let
      val nl = String.size needle
      val hl = String.size haystack
      fun matchAt (i, j) =
        if j >= nl then true
        else String.sub (haystack, i + j) = String.sub (needle, j)
             andalso matchAt (i, j + 1)
      fun search i =
        if i + nl > hl then false
        else if matchAt (i, 0) then true
        else search (i + 1)
    in
      if nl = 0 then true else search 0
    end

  fun isDigit (c : char) : bool = c >= #"0" andalso c <= #"9"

  fun allDigits (s : string, lo : int, hi : int) : bool =
    if lo >= hi then false
    else
      let
        fun go i =
          if i >= hi then true
          else isDigit (String.sub (s, i)) andalso go (i + 1)
      in
        go lo
      end

  fun stripTrailingParen (s : string) : string =
    let
      val n = String.size s
    in
      if n >= 3 andalso String.sub (s, n - 1) = #")" then
        let
          fun findOpen i =
            if i <= 0 then ~1
            else if String.sub (s, i) = #"(" then i
            else if isDigit (String.sub (s, i)) then findOpen (i - 1)
            else ~1
          val openIdx = findOpen (n - 2)
        in
          if openIdx > 0 andalso openIdx < n - 2 then
            String.substring (s, 0, openIdx)
          else s
        end
      else s
    end

  fun stripInlineSuBeforeExp (s : string) : string =
    let
      val n = String.size s
      fun findExp i =
        if i >= n then ~1
        else
          let val c = String.sub (s, i)
          in if c = #"e" orelse c = #"E" then i else findExp (i + 1)
          end
      val expIdx = findExp 0
    in
      if expIdx > 0 andalso String.sub (s, expIdx - 1) = #")" then
        let
          val prefix = stripTrailingParen (String.substring (s, 0, expIdx))
          val suffix = String.extract (s, expIdx, NONE)
        in
          prefix ^ suffix
        end
      else s
    end

  fun parseStrictAsciiRealOpt (s : string) : real option =
    let
      val n = String.size s
      fun scanDigits i =
        if i < n andalso isDigit (String.sub (s, i)) then scanDigits (i + 1) else i
      val i0 =
        if n > 0 andalso (String.sub (s, 0) = #"-" orelse String.sub (s, 0) = #"+") then 1
        else 0
      val i1 = scanDigits i0
      val hasIntDigits = i1 > i0
      val (hasDot, dotPos, i2, hasFracDigits) =
        if i1 < n andalso String.sub (s, i1) = #"." then
          let val j = scanDigits (i1 + 1)
          in (true, i1, j, j > i1 + 1)
          end
        else (false, ~1, i1, false)
      val (valid, expPos) =
        if not (hasIntDigits orelse hasFracDigits) then (false, ~1)
        else if i2 = n then (true, ~1)
        else
          let val ec = String.sub (s, i2)
          in
            if ec <> #"e" andalso ec <> #"E" then (false, ~1)
            else
              let
                val e0 = i2 + 1
                val e1 =
                  if e0 < n andalso (String.sub (s, e0) = #"-" orelse String.sub (s, e0) = #"+") then
                    e0 + 1
                  else e0
                val e2 = scanDigits e1
              in
                (e2 > e1 andalso e2 = n, i2)
              end
          end
    in
      if not valid then NONE
      else
        let
          val buf = CharBuf.new (n + 2)
          fun emit i =
            if i >= n then ()
            else
              let val c = String.sub (s, i)
              in
                if i = 0 andalso c = #"+" then emit (i + 1)
                else if i = 0 andalso c = #"-" then (CharBuf.pushChar (buf, #"~"); emit (i + 1))
                else if hasDot andalso not hasFracDigits andalso i = dotPos then
                  (CharBuf.pushChar (buf, #"."); CharBuf.pushChar (buf, #"0"); emit (i + 1))
                else if i = expPos then
                  (CharBuf.pushChar (buf, #"e"); emit (i + 1))
                else if expPos >= 0 andalso i = expPos + 1 andalso c = #"+" then
                  emit (i + 1)
                else if expPos >= 0 andalso i = expPos + 1 andalso c = #"-" then
                  (CharBuf.pushChar (buf, #"~"); emit (i + 1))
                else
                  (CharBuf.pushChar (buf, c); emit (i + 1))
              end
          val () = emit 0
        in
          (case Real.fromString (CharBuf.toString buf) of
             SOME r => if Real.isFinite r then SOME r else NONE
           | NONE => NONE)
          handle Overflow => NONE
        end
    end

  fun valueToString (v : value) : string option =
    case v of
      VScalar s => SOME s
    | _ => NONE

  fun valueToReal (v : value) : real option =
    case v of
      VScalar raw =>
        let
          val t = trimWs raw
          val n = String.size t
          val noSu =
            if n >= 3 andalso String.sub (t, n - 1) = #")" then
              stripTrailingParen t
            else
              stripInlineSuBeforeExp t
        in
          parseStrictAsciiRealOpt noSu
        end
    | _ => NONE

  fun valueToInt (v : value) : int option =
    case v of
      VScalar raw =>
        let
          val t = trimWs raw
          val n = String.size t
          val i0 =
            if n > 0 andalso (String.sub (t, 0) = #"-" orelse String.sub (t, 0) = #"+") then 1
            else 0
        in
          if allDigits (t, i0, n) then
            let
              val smlStr =
                if n > 0 andalso String.sub (t, 0) = #"-" then
                  "~" ^ String.extract (t, 1, NONE)
                else if n > 0 andalso String.sub (t, 0) = #"+" then
                  String.extract (t, 1, NONE)
                else t
            in
              (Int.fromString smlStr) handle Overflow => NONE
            end
          else NONE
        end
    | _ => NONE

  (* ---- Lexer ---- *)

  datatype tok_kind =
      TokData of string
    | TokSaveOpen of string
    | TokSaveClose
    | TokLoop
    | TokGlobal
    | TokStop
    | TokTag of string
    | TokQuestion
    | TokDot
    | TokQuoted of string
    | TokUnquoted of string
    | TokLBracket
    | TokRBracket
    | TokLBrace
    | TokRBrace
    | TokColon
    | TokEof

  type tok = tok_kind * SourcePos.span

  val maxNestingDepth : int = 256

  fun parseWith (lim : ChemLimits.limits) (src : string) : cif_doc =
    let
      val () = ChemLimits.validate lim
      val n = String.size src
      val () =
        if IntInf.> (IntInf.fromInt n, #maxInputBytes lim) then
          ChemError.fail (ChemError.LimitExceeded, "CIF-INPUT-BYTES",
            "CIF input size exceeds maxInputBytes")
        else ()

      val idx = ref 0
      val line = ref 1
      val col = ref 1
      val prevWasQuoted = ref false
      val lookahead : tok option ref = ref NONE

      (* Skip optional UTF-8 BOM at byte 0 *)
      val () =
        if n >= 3
           andalso Char.ord (String.sub (src, 0)) = 239
           andalso Char.ord (String.sub (src, 1)) = 187
           andalso Char.ord (String.sub (src, 2)) = 191
        then idx := 3
        else ()

      val isV2 : bool =
        let
          val i0 = !idx
          val hdr = "#\\#CIF_2.0"
          val hl = String.size hdr
        in
          i0 + hl <= n
          andalso String.substring (src, i0, hl) = hdr
          andalso (i0 + hl = n orelse isWs (String.sub (src, i0 + hl)))
        end

      val version : string = if isV2 then "2.0" else "1.1"

      fun curPos () : SourcePos.pos =
        {
          byteOffset = IntInf.fromInt (!idx),
          bitOffset = 0,
          line = !line,
          column = !col
        }

      fun spanFrom (p0 : SourcePos.pos, p1 : SourcePos.pos) : SourcePos.span =
        {source = NONE, startPos = p0, endPos = p1}

      fun advanceChar () : unit =
        let
          val c = String.sub (src, !idx)
        in
          if c = #"\r" then
            if !idx + 1 < n andalso String.sub (src, !idx + 1) = #"\n" then
              (idx := !idx + 2; line := !line + 1; col := 1)
            else
              (idx := !idx + 1; line := !line + 1; col := 1)
          else if c = #"\n" then
            (idx := !idx + 1; line := !line + 1; col := 1)
          else
            (idx := !idx + 1; col := !col + 1)
        end

      fun skipWsAndComments () : unit =
        if !idx >= n then ()
        else
          let val c = String.sub (src, !idx)
          in
            if isWs c then
              (advanceChar (); skipWsAndComments ())
            else if c = #"#" then
              let
                fun skipLine () =
                  if !idx >= n then ()
                  else
                    let val lc = String.sub (src, !idx)
                    in
                      if lc = #"\n" orelse lc = #"\r" then advanceChar ()
                      else (advanceChar (); skipLine ())
                    end
              in
                skipLine ();
                skipWsAndComments ()
              end
            else ()
          end

      fun checkPostQuote (p0 : SourcePos.pos) : unit =
        if !idx >= n then ()
        else
          let val nc = String.sub (src, !idx)
          in
            if isWs nc then ()
            else if isV2 andalso (nc = #"]" orelse nc = #"}" orelse nc = #":") then ()
            else
              ChemError.failAt (ChemError.Format, "CIF-BAD-DELIMITER",
                spanFrom (p0, curPos ()),
                "quoted string must be followed by whitespace or delimiter")
          end

      fun scanSemicolon (p0 : SourcePos.pos) : tok =
        let
          val () = advanceChar () (* consume opening ';' *)
          val () =
            if !idx < n then
              let val c = String.sub (src, !idx)
              in
                if c = #"\n" orelse c = #"\r" then advanceChar ()
                else ()
              end
            else ()
          val buf = CharBuf.new 64
          fun loop (pendingNl : bool) : unit =
            if !idx >= n then
              ChemError.failAt (ChemError.Format, "CIF-UNTERM-TEXT",
                spanFrom (p0, curPos ()),
                "unterminated semicolon multiline text field")
            else if !col = 1 andalso String.sub (src, !idx) = #";" then
              let
                val () = advanceChar () (* consume closing ';' *)
                val () =
                  if !idx < n then
                    let val nc = String.sub (src, !idx)
                    in
                      if isWs nc orelse (isV2 andalso (nc = #"]" orelse nc = #"}")) then ()
                      else
                        ChemError.failAt (ChemError.Format, "CIF-BAD-TEXT-END",
                          spanFrom (p0, curPos ()),
                          "closing semicolon must be followed by whitespace or delimiter")
                    end
                  else ()
              in
                ()
              end
            else
              let
                val () = if pendingNl then CharBuf.pushChar (buf, #"\n") else ()
                val ch = String.sub (src, !idx)
              in
                if ch = #"\r" orelse ch = #"\n" then
                  (advanceChar (); loop true)
                else if isCtrlChar ch then
                  ChemError.failAt (ChemError.Format, "CIF-CTRL-CHAR",
                    spanFrom (p0, curPos ()),
                    "control character inside semicolon text field")
                else
                  (CharBuf.pushChar (buf, ch); advanceChar (); loop false)
              end
          val () = loop false
        in
          prevWasQuoted := false;
          (TokQuoted (CharBuf.toString buf), spanFrom (p0, curPos ()))
        end

      fun scanTripleQuoted (p0 : SourcePos.pos, q : char) : tok =
        let
          val () = (advanceChar (); advanceChar (); advanceChar ())
          val buf = CharBuf.new 64
          fun loop () : unit =
            if !idx >= n then
              ChemError.failAt (ChemError.Format, "CIF-UNTERM-TRIPLE",
                spanFrom (p0, curPos ()),
                "unterminated triple-quoted string")
            else if !idx + 2 < n
                    andalso String.sub (src, !idx) = q
                    andalso String.sub (src, !idx + 1) = q
                    andalso String.sub (src, !idx + 2) = q
            then
              (advanceChar (); advanceChar (); advanceChar ())
            else
              let val ch = String.sub (src, !idx)
              in
                if ch = #"\r" then
                  (advanceChar (); CharBuf.pushChar (buf, #"\n"); loop ())
                else if isCtrlChar ch then
                  ChemError.failAt (ChemError.Format, "CIF-CTRL-CHAR",
                    spanFrom (p0, curPos ()),
                    "control character in triple-quoted string")
                else
                  (CharBuf.pushChar (buf, ch); advanceChar (); loop ())
              end
          val () = loop ()
          val () = checkPostQuote p0
        in
          prevWasQuoted := true;
          (TokQuoted (CharBuf.toString buf), spanFrom (p0, curPos ()))
        end

      fun scanSingleLineQuoted (p0 : SourcePos.pos, q : char) : tok =
        let
          val () = advanceChar () (* consume opening quote *)
          val buf = CharBuf.new 32
          fun loop () : unit =
            if !idx >= n then
              ChemError.failAt (ChemError.Format, "CIF-UNTERM-STR",
                spanFrom (p0, curPos ()),
                "unterminated quoted string")
            else
              let val ch = String.sub (src, !idx)
              in
                if ch = #"\n" orelse ch = #"\r" then
                  ChemError.failAt (ChemError.Format, "CIF-NEWLINE-IN-STR",
                    spanFrom (p0, curPos ()),
                    "single-line quoted string cannot span lines")
                else if ch = q then
                  let
                    val nextIsClose =
                      if isV2 then true
                      else !idx + 1 >= n orelse isWs (String.sub (src, !idx + 1))
                  in
                    if nextIsClose then
                      advanceChar ()
                    else
                      (CharBuf.pushChar (buf, ch); advanceChar (); loop ())
                  end
                else if isCtrlChar ch then
                  ChemError.failAt (ChemError.Format, "CIF-CTRL-CHAR",
                    spanFrom (p0, curPos ()),
                    "control character in quoted string")
                else
                  (CharBuf.pushChar (buf, ch); advanceChar (); loop ())
              end
          val () = loop ()
          val () = if isV2 then checkPostQuote p0 else ()
        in
          prevWasQuoted := isV2;
          (TokQuoted (CharBuf.toString buf), spanFrom (p0, curPos ()))
        end

      fun scanWord () : string =
        let
          val startIdx = !idx
          fun stopChar (c : char) : bool =
            isWs c orelse (isV2 andalso isV2Delim c)
          fun loop () =
            if !idx >= n then ()
            else
              let val c = String.sub (src, !idx)
              in
                if stopChar c then ()
                else if isCtrlChar c then
                  ChemError.failAt (ChemError.Format, "CIF-CTRL-CHAR",
                    SourcePos.spanAt (NONE, curPos ()),
                    "unexpected control character in CIF token")
                else (advanceChar (); loop ())
              end
          val () = loop ()
        in
          String.substring (src, startIdx, !idx - startIdx)
        end

      fun scanNextToken () : tok =
        if isV2 andalso !prevWasQuoted andalso !idx < n andalso String.sub (src, !idx) = #":" then
          let
            val p0 = curPos ()
            val () = advanceChar ()
            val () = prevWasQuoted := false
          in
            (TokColon, spanFrom (p0, curPos ()))
          end
        else
          let
            val () = prevWasQuoted := false
            val () = skipWsAndComments ()
          in
            if !idx >= n then
              let val p = curPos ()
              in (TokEof, spanFrom (p, p))
              end
            else
              let
                val p0 = curPos ()
                val c = String.sub (src, !idx)
              in
                if c = #";" then
                  if !col = 1 then scanSemicolon p0
                  else
                    ChemError.failAt (ChemError.Format, "CIF-BAD-SEMICOLON",
                      spanFrom (p0, curPos ()),
                      "semicolon text field must start at column 1")
                else if c = #"[" then
                  if isV2 then (advanceChar (); (TokLBracket, spanFrom (p0, curPos ())))
                  else
                    ChemError.failAt (ChemError.Format, "CIF-RESERVED-BRACKET",
                      spanFrom (p0, curPos ()),
                      "'[' is reserved in CIF 1.1 (requires #\\#CIF_2.0)")
                else if c = #"]" then
                  if isV2 then (advanceChar (); (TokRBracket, spanFrom (p0, curPos ())))
                  else
                    ChemError.failAt (ChemError.Format, "CIF-RESERVED-BRACKET",
                      spanFrom (p0, curPos ()),
                      "']' is reserved in CIF 1.1 (requires #\\#CIF_2.0)")
                else if isV2 andalso c = #"{" then
                  (advanceChar (); (TokLBrace, spanFrom (p0, curPos ())))
                else if isV2 andalso c = #"}" then
                  (advanceChar (); (TokRBrace, spanFrom (p0, curPos ())))
                else if c = #"$" then
                  ChemError.failAt (ChemError.Format, "CIF-RESERVED-DOLLAR",
                    spanFrom (p0, curPos ()),
                    "'$' save-frame reference is not permitted as an unquoted CIF value")
                else if c = #"'" orelse c = #"\"" then
                  if isV2 andalso !idx + 2 < n
                     andalso String.sub (src, !idx + 1) = c
                     andalso String.sub (src, !idx + 2) = c
                  then scanTripleQuoted (p0, c)
                  else scanSingleLineQuoted (p0, c)
                else if c = #"_" then
                  let
                    val w = scanWord ()
                    val sp = spanFrom (p0, curPos ())
                  in
                    if String.size w <= 1 then
                      ChemError.failAt (ChemError.Format, "CIF-EMPTY-TAG", sp,
                        "empty CIF data name '_'")
                    else (TokTag w, sp)
                  end
                else
                  let
                    val w = scanWord ()
                    val sp = spanFrom (p0, curPos ())
                    val lo = toLowerAscii w
                    val kind =
                      if w = "?" then TokQuestion
                      else if w = "." then TokDot
                      else if lo = "loop_" then TokLoop
                      else if lo = "global_" then TokGlobal
                      else if lo = "stop_" then TokStop
                      else if lo = "save_" then TokSaveClose
                      else if String.isPrefix "data_" lo then
                        if String.size w = 5 then
                          ChemError.failAt (ChemError.Format, "CIF-EMPTY-BLOCK", sp,
                            "data_ block heading requires a non-empty name")
                        else TokData (String.extract (w, 5, NONE))
                      else if String.isPrefix "save_" lo then
                        TokSaveOpen (String.extract (w, 5, NONE))
                      else TokUnquoted w
                  in
                    (kind, sp)
                  end
              end
          end

      fun peek () : tok =
        case !lookahead of
          SOME t => t
        | NONE =>
            let val t = scanNextToken ()
            in lookahead := SOME t; t
            end

      fun consume () : tok =
        case !lookahead of
          SOME t => (lookahead := NONE; t)
        | NONE => scanNextToken ()

      fun startsValue (k : tok_kind) : bool =
        case k of
          TokQuestion => true
        | TokDot => true
        | TokQuoted _ => true
        | TokUnquoted _ => true
        | TokLBracket => isV2
        | TokLBrace => isV2
        | _ => false

      fun parseValue (depth : int) : value =
        let
          val (k, sp) = consume ()
        in
          case k of
            TokQuestion => VUnknown
          | TokDot => VInapplicable
          | TokQuoted s => VScalar s
          | TokUnquoted s => VScalar s
          | TokLBracket =>
              if depth >= maxNestingDepth then
                ChemError.failAt (ChemError.LimitExceeded, "CIF-MAX-DEPTH", sp,
                  "CIF 2.0 list nesting exceeds maximum depth")
              else
                let
                  fun loop acc =
                    let val (nk, nsp) = peek ()
                    in
                      case nk of
                        TokRBracket => (ignore (consume ()); VList (List.rev acc))
                      | TokEof =>
                          ChemError.failAt (ChemError.Format, "CIF-UNTERM-LIST", nsp,
                            "unterminated CIF 2.0 list '['")
                      | _ =>
                          if startsValue nk then
                            loop (parseValue (depth + 1) :: acc)
                          else
                            ChemError.failAt (ChemError.Format, "CIF-BAD-LIST-ELEM", nsp,
                              "unexpected token inside CIF 2.0 list")
                    end
                in
                  loop []
                end
          | TokLBrace =>
              if depth >= maxNestingDepth then
                ChemError.failAt (ChemError.LimitExceeded, "CIF-MAX-DEPTH", sp,
                  "CIF 2.0 table nesting exceeds maximum depth")
              else
                let
                  fun loop (acc, seenKeys : unit StringMap.map) =
                    let val (nk, nsp) = peek ()
                    in
                      case nk of
                        TokRBrace => (ignore (consume ()); VTable (List.rev acc))
                      | TokEof =>
                          ChemError.failAt (ChemError.Format, "CIF-UNTERM-TABLE", nsp,
                            "unterminated CIF 2.0 table '{'")
                      | TokQuoted key =>
                          let
                            val _ = consume ()
                            val (ck, csp) = consume ()
                            val () =
                              case ck of
                                TokColon => ()
                              | _ =>
                                  ChemError.failAt (ChemError.Format, "CIF-TABLE-COLON", csp,
                                    "expected ':' immediately after CIF 2.0 table key")
                            val () =
                              if StringMap.member (seenKeys, key) then
                                ChemError.failAt (ChemError.Format, "CIF-DUP-TABLE-KEY", nsp,
                                  "duplicate key '" ^ key ^ "' in CIF 2.0 table")
                              else ()
                            val (vk, vsp) = peek ()
                            val () =
                              if startsValue vk then ()
                              else
                                ChemError.failAt (ChemError.Format, "CIF-TABLE-VALUE", vsp,
                                  "expected value after ':' in CIF 2.0 table")
                            val v = parseValue (depth + 1)
                          in
                            loop ((key, v) :: acc, StringMap.insert (seenKeys, key, ()))
                          end
                      | _ =>
                          ChemError.failAt (ChemError.Format, "CIF-TABLE-KEY", nsp,
                            "CIF 2.0 table keys must be quoted strings")
                    end
                in
                  loop ([], StringMap.empty)
                end
          | _ =>
              ChemError.failAt (ChemError.Format, "CIF-EXPECTED-VALUE", sp,
                "expected CIF data value")
        end

      fun parseLoop (seenTags : unit StringMap.map) : item * unit StringMap.map =
        let
          fun readTags (colsRev, numCols, seen) =
            let val (nk, nsp) = peek ()
            in
              case nk of
                TokTag tag =>
                  let
                    val _ = consume ()
                    val () =
                      if numCols >= #maxCifColumns lim then
                        ChemError.failAt (ChemError.LimitExceeded, "CIF-MAX-COLUMNS", nsp,
                          "CIF loop_ column count exceeds maxCifColumns")
                      else ()
                    val loTag = toLowerAscii tag
                    val () =
                      if StringMap.member (seen, loTag) then
                        ChemError.failAt (ChemError.Format, "CIF-DUP-TAG", nsp,
                          "duplicate CIF tag '" ^ tag ^ "'")
                      else ()
                  in
                    readTags (tag :: colsRev, numCols + 1, StringMap.insert (seen, loTag, ()))
                  end
              | _ => (List.rev colsRev, numCols, seen)
            end

          val (_, loopSp) = peek () (* only used if 0 tags; actually loop_ already consumed *)
          val (tags, numCols, seenAfterTags) = readTags ([], 0, seenTags)
          val () =
            if numCols = 0 then
              let val (_, nsp) = peek ()
              in
                ChemError.failAt (ChemError.Format, "CIF-LOOP-NO-TAGS", nsp,
                  "loop_ must be followed by at least one data name")
              end
            else ()

          fun readRows (rowsRev, rowCount, curRowRev, curCol) =
            let val (nk, nsp) = peek ()
            in
              if startsValue nk then
                let
                  val () =
                    if curCol = 0 andalso rowCount >= #maxCifRows lim then
                      ChemError.failAt (ChemError.LimitExceeded, "CIF-MAX-ROWS", nsp,
                        "CIF loop_ row count exceeds maxCifRows")
                    else ()
                  val v = parseValue 0
                  val nextCol = curCol + 1
                in
                  if nextCol = numCols then
                    readRows (List.rev (v :: curRowRev) :: rowsRev, rowCount + 1, [], 0)
                  else
                    readRows (rowsRev, rowCount, v :: curRowRev, nextCol)
                end
              else if curCol <> 0 then
                ChemError.failAt (ChemError.Format, "CIF-LOOP-COUNT", nsp,
                  "CIF loop_ value count is not divisible by column count")
              else if rowCount = 0 then
                ChemError.failAt (ChemError.Format, "CIF-EMPTY-LOOP", nsp,
                  "CIF loop_ contains no data values")
              else
                (List.rev rowsRev, nsp)
            end

          val _ = loopSp
          val (rows, _) = readRows ([], 0, [], 0)
        in
          (LoopItem {tags = tags, rows = rows}, seenAfterTags)
        end

      fun parseTagItem (tag : string, sp : SourcePos.span, seenTags : unit StringMap.map)
        : item * unit StringMap.map =
        let
          val loTag = toLowerAscii tag
          val () =
            if StringMap.member (seenTags, loTag) then
              ChemError.failAt (ChemError.Format, "CIF-DUP-TAG", sp,
                "duplicate CIF tag '" ^ tag ^ "'")
            else ()
          val (vk, vsp) = peek ()
          val () =
            if startsValue vk then ()
            else
              ChemError.failAt (ChemError.Format, "CIF-MISSING-VALUE", vsp,
                "missing value for CIF tag '" ^ tag ^ "'")
          val v = parseValue 0
        in
          (TagItem (tag, v), StringMap.insert (seenTags, loTag, ()))
        end

      fun parseSaveFrame (frameName : string) : save_frame =
        let
          fun loop (itemsRev, seenTags) =
            let val (k, sp) = consume ()
            in
              case k of
                TokSaveClose => {name = frameName, items = List.rev itemsRev}
              | TokTag tag =>
                  let val (it, seen') = parseTagItem (tag, sp, seenTags)
                  in loop (it :: itemsRev, seen')
                  end
              | TokLoop =>
                  let val (it, seen') = parseLoop seenTags
                  in loop (it :: itemsRev, seen')
                  end
              | TokSaveOpen _ =>
                  ChemError.failAt (ChemError.Format, "CIF-NESTED-SAVE", sp,
                    "nested save_ frames are not allowed in CIF")
              | TokData _ =>
                  ChemError.failAt (ChemError.Format, "CIF-UNTERM-SAVE", sp,
                    "unterminated save_ frame before data_ block")
              | TokEof =>
                  ChemError.failAt (ChemError.Format, "CIF-UNTERM-SAVE", sp,
                    "unterminated save_ frame before end of file")
              | TokGlobal =>
                  ChemError.failAt (ChemError.Format, "CIF-GLOBAL-UNSUPPORTED", sp,
                    "STAR global_ block is not allowed in CIF")
              | TokStop =>
                  ChemError.failAt (ChemError.Format, "CIF-STOP-UNSUPPORTED", sp,
                    "STAR stop_ keyword is not allowed in CIF")
              | _ =>
                  ChemError.failAt (ChemError.Format, "CIF-UNEXPECTED-TOKEN", sp,
                    "unexpected token inside save_ frame")
            end
        in
          loop ([], StringMap.empty)
        end

      fun parseBlocks () : block list =
        let
          fun parseBlockBody (blkName : string, itemsRev, framesRev, seenTags) : block * bool =
            let val (k, sp) = peek ()
            in
              case k of
                TokEof =>
                  ({name = blkName, items = List.rev itemsRev, saveFrames = List.rev framesRev}, false)
              | TokData _ =>
                  ({name = blkName, items = List.rev itemsRev, saveFrames = List.rev framesRev}, true)
              | TokTag tag =>
                  let
                    val _ = consume ()
                    val (it, seen') = parseTagItem (tag, sp, seenTags)
                  in
                    parseBlockBody (blkName, it :: itemsRev, framesRev, seen')
                  end
              | TokLoop =>
                  let
                    val _ = consume ()
                    val (it, seen') = parseLoop seenTags
                  in
                    parseBlockBody (blkName, it :: itemsRev, framesRev, seen')
                  end
              | TokSaveOpen fname =>
                  let
                    val _ = consume ()
                    val sf = parseSaveFrame fname
                  in
                    parseBlockBody (blkName, itemsRev, sf :: framesRev, seenTags)
                  end
              | TokSaveClose =>
                  ChemError.failAt (ChemError.Format, "CIF-STRAY-SAVE", sp,
                    "unexpected 'save_' outside a save frame")
              | TokGlobal =>
                  ChemError.failAt (ChemError.Format, "CIF-GLOBAL-UNSUPPORTED", sp,
                    "STAR global_ block is not allowed in CIF")
              | TokStop =>
                  ChemError.failAt (ChemError.Format, "CIF-STOP-UNSUPPORTED", sp,
                    "STAR stop_ keyword is not allowed in CIF")
              | _ =>
                  ChemError.failAt (ChemError.Format, "CIF-UNEXPECTED-TOKEN", sp,
                    "unexpected value outside tag or loop_ in data_ block")
            end

          fun loopBlocks acc =
            let val (k, sp) = consume ()
            in
              case k of
                TokData blkName =>
                  let val (blk, more) = parseBlockBody (blkName, [], [], StringMap.empty)
                  in if more then loopBlocks (blk :: acc) else List.rev (blk :: acc)
                  end
              | TokEof =>
                  if List.null acc then
                    ChemError.failAt (ChemError.Format, "CIF-NO-DATA-BLOCK", sp,
                      "CIF document must contain at least one data_ block")
                  else List.rev acc
              | _ =>
                  ChemError.failAt (ChemError.Format, "CIF-NO-DATA-BLOCK", sp,
                    "expected data_ block heading before CIF items")
            end
        in
          loopBlocks []
        end

      val blocks = parseBlocks ()
    in
      {version = version, blocks = blocks}
    end

  fun parse (src : string) : cif_doc =
    parseWith ChemLimits.defaults src

  (* ---- Serializer ---- *)

  fun scalarNeedsV2 (s : string) : bool =
    hasSubstring ("\n;", s) orelse hasSubstring ("\r;", s)

  fun valNeedsV2 (v : value) : bool =
    case v of
      VUnknown => false
    | VInapplicable => false
    | VScalar s => scalarNeedsV2 s
    | VList _ => true
    | VTable _ => true

  fun itemNeedsV2 (it : item) : bool =
    case it of
      TagItem (_, v) => valNeedsV2 v
    | LoopItem {rows, ...} => List.exists (List.exists valNeedsV2) rows

  fun docNeedsV2 (doc : cif_doc) : bool =
    #version doc = "2.0"
    orelse List.exists (fn blk =>
      List.exists itemNeedsV2 (#items blk)
      orelse List.exists (fn sf => List.exists itemNeedsV2 (#items sf)) (#saveFrames blk)
    ) (#blocks doc)

  fun isReservedKeyword (s : string) : bool =
    let val lo = toLowerAscii s
    in
      s = "?" orelse s = "."
      orelse lo = "loop_" orelse lo = "global_" orelse lo = "stop_"
      orelse lo = "save_"
      orelse String.isPrefix "data_" lo
      orelse String.isPrefix "save_" lo
    end

  fun canBeUnquoted (isV2 : bool, s : string) : bool =
    let
      val len = String.size s
    in
      if len = 0 orelse isReservedKeyword s then false
      else
        let
          val c0 = String.sub (s, 0)
          val badLead =
            c0 = #"_" orelse c0 = #"#" orelse c0 = #"$" orelse c0 = #"'"
            orelse c0 = #"\"" orelse c0 = #"[" orelse c0 = #"]"
            orelse c0 = #";"
            orelse (isV2 andalso (c0 = #"{" orelse c0 = #"}"))
            orelse isWs c0 orelse isCtrlChar c0
          fun checkRest i =
            if i >= len then true
            else
              let val c = String.sub (s, i)
              in
                if isWs c orelse isCtrlChar c then false
                else if isV2 andalso isV2Delim c then false
                else checkRest (i + 1)
              end
        in
          not badLead andalso checkRest 1
        end
    end

  fun hasChar (c : char, s : string) : bool =
    let
      val len = String.size s
      fun go i =
        if i >= len then false
        else String.sub (s, i) = c orelse go (i + 1)
    in
      go 0
    end

  fun hasCtrlChar (s : string) : bool =
    let
      val len = String.size s
      fun go i =
        if i >= len then false
        else isCtrlChar (String.sub (s, i)) orelse go (i + 1)
    in
      go 0
    end

  fun hasLineBreakOrCtrl (s : string) : bool =
    let
      val len = String.size s
      fun go i =
        if i >= len then false
        else
          let val c = String.sub (s, i)
          in
            c = #"\n" orelse c = #"\r" orelse isCtrlChar c orelse go (i + 1)
          end
    in
      go 0
    end

  fun endsWithChar (c : char, s : string) : bool =
    let val len = String.size s
    in len > 0 andalso String.sub (s, len - 1) = c
    end

  (* Returns (formattedString, startsWithSemicolonBlock) *)
  fun formatScalar (isV2 : bool, s : string) : string * bool =
    if hasCtrlChar s then
      ChemError.fail (ChemError.Format, "CIF-UNREPRESENTABLE-STR",
        "scalar string contains invalid control characters")
    else if canBeUnquoted (isV2, s) then
      (s, false)
    else if not (hasLineBreakOrCtrl s) andalso not (hasChar (#"'", s)) then
      ("'" ^ s ^ "'", false)
    else if not (hasLineBreakOrCtrl s) andalso not (hasChar (#"\"", s)) then
      ("\"" ^ s ^ "\"", false)
    else if isV2 andalso not (hasSubstring ("'''", s)) andalso not (endsWithChar (#"'", s)) then
      ("'''" ^ s ^ "'''", false)
    else if isV2 andalso not (hasSubstring ("\"\"\"", s)) andalso not (endsWithChar (#"\"", s)) then
      ("\"\"\"" ^ s ^ "\"\"\"", false)
    else if not (hasSubstring ("\n;", s)) andalso not (hasSubstring ("\r;", s)) then
      if String.size s > 0 andalso String.sub (s, 0) = #";" then
        (";" ^ s ^ "\n;", true)
      else
        (";\n" ^ s ^ "\n;", true)
    else
      ChemError.fail (ChemError.Format, "CIF-UNREPRESENTABLE-STR",
        "scalar string cannot be represented cleanly in CIF syntax")

  fun formatQuotedKey (isV2 : bool, k : string) : string =
    if hasCtrlChar k then
      ChemError.fail (ChemError.Format, "CIF-UNREPRESENTABLE-KEY",
        "CIF 2.0 table key contains invalid control characters")
    else if not (hasLineBreakOrCtrl k) andalso not (hasChar (#"'", k)) then
      "'" ^ k ^ "'"
    else if not (hasLineBreakOrCtrl k) andalso not (hasChar (#"\"", k)) then
      "\"" ^ k ^ "\""
    else if isV2 andalso not (hasSubstring ("'''", k)) andalso not (endsWithChar (#"'", k)) then
      "'''" ^ k ^ "'''"
    else if isV2 andalso not (hasSubstring ("\"\"\"", k)) andalso not (endsWithChar (#"\"", k)) then
      "\"\"\"" ^ k ^ "\"\"\""
    else
      ChemError.fail (ChemError.Format, "CIF-UNREPRESENTABLE-KEY",
        "CIF 2.0 table key cannot be quoted")

  fun emitValue (isV2 : bool, buf : CharBuf.t, v : value, needSepBefore : bool) : bool =
    let
      fun sep () = if needSepBefore then CharBuf.pushChar (buf, #" ") else ()
    in
      case v of
        VUnknown => (sep (); CharBuf.pushChar (buf, #"?"); true)
      | VInapplicable => (sep (); CharBuf.pushChar (buf, #"."); true)
      | VScalar s =>
          let val (fs, isSemi) = formatScalar (isV2, s)
          in
            if isSemi then
              (CharBuf.pushChar (buf, #"\n");
               CharBuf.pushString (buf, fs);
               CharBuf.pushChar (buf, #"\n");
               false)
            else
              (sep (); CharBuf.pushString (buf, fs); true)
          end
      | VList vs =>
          let
            val () = sep ()
            val () = CharBuf.pushChar (buf, #"[")
            fun go ([], _) = ()
              | go (x :: xs, first) =
                  let val endedInline = emitValue (isV2, buf, x, not first)
                  in go (xs, not endedInline)
                  end
            val () = go (vs, true)
            val () = CharBuf.pushChar (buf, #"]")
          in
            true
          end
      | VTable kvs =>
          let
            val () = sep ()
            val () = CharBuf.pushChar (buf, #"{")
            fun go ([], _) = ()
              | go ((k, x) :: xs, needSpace) =
                  let
                    val () = if needSpace then CharBuf.pushChar (buf, #" ") else ()
                    val () = CharBuf.pushString (buf, formatQuotedKey (isV2, k))
                    val () = CharBuf.pushChar (buf, #":")
                    val endedInline = emitValue (isV2, buf, x, true)
                  in
                    go (xs, endedInline)
                  end
            val () = go (kvs, false)
            val () = CharBuf.pushChar (buf, #"}")
          in
            true
          end
    end

  fun emitItem (isV2 : bool, buf : CharBuf.t, it : item) : unit =
    case it of
      TagItem (tag, v) =>
        (CharBuf.pushString (buf, tag);
         if emitValue (isV2, buf, v, true) then CharBuf.pushChar (buf, #"\n")
         else ())
    | LoopItem {tags, rows} =>
        let
          val numCols = List.length tags
          val () =
            if numCols = 0 then
              ChemError.fail (ChemError.Format, "CIF-EMPTY-LOOP-TAGS",
                "cannot serialize loop_table with no tags")
            else ()
          val () =
            List.app (fn row =>
              if List.length row <> numCols then
                ChemError.fail (ChemError.Format, "CIF-LOOP-ROW-WIDTH",
                  "loop_table row width does not match tag count")
              else ()
            ) rows
        in
          if List.null rows then ()
          else
            (CharBuf.pushString (buf, "loop_\n");
             List.app (fn t =>
               (CharBuf.pushString (buf, "  ");
                CharBuf.pushString (buf, t);
                CharBuf.pushChar (buf, #"\n"))) tags;
             List.app (fn row =>
               let
                 fun emitRow ([], _) = ()
                   | emitRow (v :: vs, first) =
                       let val inline = emitValue (isV2, buf, v, not first)
                       in emitRow (vs, not inline)
                       end
               in
                 emitRow (row, true);
                 if CharBuf.length buf > 0
                    andalso CharBuf.sub (buf, CharBuf.length buf - 1) <> #"\n"
                 then CharBuf.pushChar (buf, #"\n")
                 else ()
               end) rows)
        end

  fun toString (doc : cif_doc) : string =
    let
      val isV2 = docNeedsV2 doc
      val buf = CharBuf.new 256
      val () = if isV2 then CharBuf.pushString (buf, "#\\#CIF_2.0\n") else ()
      val () =
        List.app (fn blk =>
          (CharBuf.pushString (buf, "data_");
           CharBuf.pushString (buf, #name blk);
           CharBuf.pushChar (buf, #"\n");
           List.app (fn it => emitItem (isV2, buf, it)) (#items blk);
           List.app (fn sf =>
             (CharBuf.pushString (buf, "save_");
              CharBuf.pushString (buf, #name sf);
              CharBuf.pushChar (buf, #"\n");
              List.app (fn it => emitItem (isV2, buf, it)) (#items sf);
              CharBuf.pushString (buf, "save_\n"))) (#saveFrames blk))) (#blocks doc)
    in
      CharBuf.toString buf
    end

  (* ---- Lookup Helpers ---- *)

  fun findBlock (doc : cif_doc, name : string) : block option =
    let
      val loName = toLowerAscii name
      fun go [] = NONE
        | go (b :: bs) =
            if toLowerAscii (#name b) = loName then SOME b else go bs
    in
      go (#blocks doc)
    end

  fun getTag (blk : block, tag : string) : value option =
    let
      val loTag = toLowerAscii tag
      fun go [] = NONE
        | go (TagItem (t, v) :: rest) =
            if toLowerAscii t = loTag then SOME v else go rest
        | go (_ :: rest) = go rest
    in
      go (#items blk)
    end

  fun getString (blk : block, tag : string) : string option =
    case getTag (blk, tag) of
      SOME v => valueToString v
    | NONE => NONE

  fun getReal (blk : block, tag : string) : real option =
    case getTag (blk, tag) of
      SOME v => valueToReal v
    | NONE => NONE

  fun getInt (blk : block, tag : string) : int option =
    case getTag (blk, tag) of
      SOME v => valueToInt v
    | NONE => NONE

  fun findLoop (blk : block, tagOrPrefix : string) : loop_table option =
    let
      val loTarget = toLowerAscii tagOrPrefix
      fun findExact [] = NONE
        | findExact (LoopItem tbl :: rest) =
            if List.exists (fn t => toLowerAscii t = loTarget) (#tags tbl) then SOME tbl
            else findExact rest
        | findExact (_ :: rest) = findExact rest
      fun findPrefix [] = NONE
        | findPrefix (LoopItem tbl :: rest) =
            if List.exists (fn t => String.isPrefix loTarget (toLowerAscii t)) (#tags tbl) then
              SOME tbl
            else findPrefix rest
        | findPrefix (_ :: rest) = findPrefix rest
    in
      case findExact (#items blk) of
        SOME tbl => SOME tbl
      | NONE => findPrefix (#items blk)
    end

  fun loopColumnIndex (tbl : loop_table, tag : string) : int option =
    let
      val loTag = toLowerAscii tag
      fun go (_, []) = NONE
        | go (i, t :: ts) =
            if toLowerAscii t = loTag then SOME i else go (i + 1, ts)
    in
      go (0, #tags tbl)
    end
end
