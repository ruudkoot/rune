(* Internal ITU-T X.680-X.683 lexer with exact byte/line/col spans for both
   Asn1Schema and lossless Asn1SchemaDoc CST construction. *)
structure Asn1SchemaLex =
struct
  datatype tok_kind =
      KIdent of string       (* starts with lowercase or uppercase *)
    | KClassField of string  (* &id, &Type *)
    | KInt of IntInf.int
    | KReal of string
    | KString of string
    | KBitStr of Asn1.bit_string
    | KHexStr of Word8Vector.vector
    | KAssign                (* ::= *)
    | KEllipsis              (* ... *)
    | KRange                 (* .. *)
    | KExtOpen               (* [[ *)
    | KExtClose              (* ]] *)
    | KLBrace | KRBrace
    | KLParen | KRParen
    | KLBrack | KRBrack
    | KComma | KSemi | KColon | KDot | KBar | KCaret | KBang | KAt | KLt | KGt
    | KEof

  type token = {
    kind : tok_kind,
    startOff : int,
    endOff : int,
    line : int,
    col : int
  }

  fun lexFail (srcName, msg, off, ln, col) =
    let val p : Asn1Pos.pos = {byteOffset = IntInf.fromInt off, bitOffset = 0, line = ln, column = col}
    in
      raise Asn1Pos.Asn1Error {
        category = Asn1Pos.Lexical, code = "E_SCHEMA_LEX", message = msg,
        span = {source = srcName, startPos = p, endPos = p}, context = NONE
      }
    end

  fun parseBits (srcName, inner, off, ln, col) =
    let
      val cleaned = CharBuf.new (size inner)
      val n = size inner
      fun filt i =
        if i >= n then ()
        else
          let val c = String.sub (inner, i)
          in
            if c = #"0" orelse c = #"1" then (CharBuf.pushChar (cleaned, c); filt (i + 1))
            else if Ascii.isSpace c then filt (i + 1)
            else lexFail (srcName, "illegal char in ASN.1 bit string literal", off, ln, col)
          end
      val () = filt 0
      val s = CharBuf.toString cleaned
      val nb = size s
      val nBytes = (nb + 7) div 8
      val unused = if nb = 0 then 0 else nBytes * 8 - nb
      val arr = Word8Array.array (nBytes, 0wx00)
      fun fill i =
        if i >= nb then ()
        else
          (if String.sub (s, i) = #"1" then
             let
               val bi = i div 8
               val mask = Word8.<< (0wx01, Word.fromInt (7 - (i mod 8)))
             in Word8Array.update (arr, bi, Word8.orb (Word8Array.sub (arr, bi), mask)) end
           else ();
           fill (i + 1))
      val () = fill 0
    in
      {bytes = Word8Array.vector arr, unusedBits = unused}
    end

  fun parseHex (srcName, inner, off, ln, col) =
    let
      val cleaned = CharBuf.new (size inner)
      val n = size inner
      fun filt i =
        if i >= n then ()
        else
          let val c = String.sub (inner, i)
          in
            if Hex.isDigit c then (CharBuf.pushChar (cleaned, c); filt (i + 1))
            else if Ascii.isSpace c then filt (i + 1)
            else lexFail (srcName, "illegal char in ASN.1 hex string literal", off, ln, col)
          end
      val () = filt 0
      val s = CharBuf.toString cleaned
      val padded = if size s mod 2 = 1 then s ^ "0" else s
    in
      case Hex.decode padded of
          SOME bv => bv
        | NONE => lexFail (srcName, "malformed ASN.1 hex string literal", off, ln, col)
    end

  fun isIdentCont (src, i, n) =
    if i >= n then false
    else
      let val c = String.sub (src, i)
      in
        if Ascii.isAlphaNum c orelse c = #"_" then true
        else if c = #"-" then
          (* Stop before `--` comment! Also ASN.1 forbids trailing hyphen before space/punct. *)
          i + 1 < n andalso String.sub (src, i + 1) <> #"-"
          andalso (Ascii.isAlphaNum (String.sub (src, i + 1)) orelse String.sub (src, i + 1) = #"_")
        else false
      end

  fun lex (cfg, src) : token list =
    let
      val srcName = Asn1Config.sourceNameOf cfg
      val n = size src
      val () =
        case #maxInputBytes (Asn1Config.limitsOf cfg) of
            SOME lim =>
              if n > lim then
                raise Asn1Pos.Asn1Error {
                  category = Asn1Pos.Limit, code = "E_MAX_INPUT",
                  message = "schema input exceeds maxInputBytes",
                  span = Asn1Pos.emptySpan, context = NONE
                }
              else ()
          | NONE => ()
      val () =
        if not (Utf8.isValid src) then
          lexFail (srcName, "invalid UTF-8 in ASN.1 schema source", 0, 1, 1)
        else ()

      val startIdx =
        if n >= 3 andalso String.sub (src, 0) = #"\239"
           andalso String.sub (src, 1) = #"\187" andalso String.sub (src, 2) = #"\191"
        then 3 else 0

      fun skipTrivia (i, ln, col) =
        if i >= n then (i, ln, col)
        else
          let val c = String.sub (src, i)
          in
            if c = #"\n" then skipTrivia (i + 1, ln + 1, 1)
            else if Ascii.isSpace c then skipTrivia (i + 1, ln, col + 1)
            else if c = #"-" andalso i + 1 < n andalso String.sub (src, i + 1) = #"-" then
              (* ITU-T X.680 section 12.6: `--` ends at newline OR `--` on same line;
                 handles `--- comment ---`, `----comment----`, and `-----` cleanly. *)
              let
                fun eatOpenDashes j c2 =
                  if j < n andalso String.sub (src, j) = #"-" then eatOpenDashes (j + 1) (c2 + 1)
                  else (j, c2)
                val (bodyStart, colAfterOpen) = eatOpenDashes (i + 2) (col + 2)
                val openRun = bodyStart - i
                fun skipDash j c2 =
                  if j >= n then (j, ln, c2)
                  else if String.sub (src, j) = #"\n" then (j + 1, ln + 1, 1)
                  else if String.sub (src, j) = #"-" andalso j + 1 < n andalso String.sub (src, j + 1) = #"-" then
                    let
                      fun countD k = if k < n andalso String.sub (src, k) = #"-" then countD (k + 1) else k
                      val endD = countD j
                      val run = endD - j
                    in
                      if openRun = 2 andalso run = 4 andalso endD < n
                         andalso String.sub (src, endD) <> #"\n" andalso String.sub (src, endD) <> #"\r"
                      then
                        (j + 2, ln, c2 + 2)
                      else (endD, ln, c2 + run)
                    end
                  else skipDash (j + 1) (c2 + 1)
                fun hasFourDashBeforeEol j =
                  if j >= n orelse String.sub (src, j) = #"\n" orelse String.sub (src, j) = #"\r" then false
                  else if j + 3 < n andalso String.sub (src, j) = #"-" andalso String.sub (src, j + 1) = #"-"
                          andalso String.sub (src, j + 2) = #"-" andalso String.sub (src, j + 3) = #"-"
                  then true
                  else hasFourDashBeforeEol (j + 1)
                val (j', l', c') =
                  if bodyStart < n andalso String.sub (src, bodyStart) = #"\n" then (bodyStart + 1, ln + 1, 1)
                  else if bodyStart < n andalso String.sub (src, bodyStart) = #"\r" then (bodyStart + 1, ln, colAfterOpen + 1)
                  else if openRun = 4 andalso bodyStart < n andalso not (hasFourDashBeforeEol bodyStart) then
                    (* ITU-T X.680 s12.6: `----` is an empty comment (`--` + `--`). *)
                    (bodyStart, ln, colAfterOpen)
                  else skipDash bodyStart colAfterOpen
              in skipTrivia (j', l', c') end
            else if c = #"/" andalso i + 1 < n andalso String.sub (src, i + 1) = #"*" then
              (* Nested block comment `/* ... */` (X.680:2002+) *)
              let
                fun skipBlk j l2 c2 depth =
                  if j >= n then lexFail (srcName, "unterminated /* block comment", i, ln, col)
                  else if String.sub (src, j) = #"\n" then skipBlk (j + 1) (l2 + 1) 1 depth
                  else if String.sub (src, j) = #"/" andalso j + 1 < n andalso String.sub (src, j + 1) = #"*"
                  then skipBlk (j + 2) l2 (c2 + 2) (depth + 1)
                  else if String.sub (src, j) = #"*" andalso j + 1 < n andalso String.sub (src, j + 1) = #"/"
                  then if depth = 1 then (j + 2, l2, c2 + 2) else skipBlk (j + 2) l2 (c2 + 2) (depth - 1)
                  else skipBlk (j + 1) l2 (c2 + 1) depth
                val (j', l', c') = skipBlk (i + 2) ln (col + 2) 1
              in skipTrivia (j', l', c') end
            else (i, ln, col)
          end

      fun mk (k, s, e, ln, col) : token = {kind = k, startOff = s, endOff = e, line = ln, col = col}

      fun loop (i0, ln0, col0, acc) =
        let val (i, ln, col) = skipTrivia (i0, ln0, col0)
        in
          if i >= n then List.rev (mk (KEof, n, n, ln, col) :: acc)
          else
            let val c = String.sub (src, i)
            in
              if c = #":" andalso i + 2 < n andalso String.sub (src, i + 1) = #":" andalso String.sub (src, i + 2) = #"=" then
                loop (i + 3, ln, col + 3, mk (KAssign, i, i + 3, ln, col) :: acc)
              else if c = #"." andalso i + 2 < n andalso String.sub (src, i + 1) = #"." andalso String.sub (src, i + 2) = #"." then
                loop (i + 3, ln, col + 3, mk (KEllipsis, i, i + 3, ln, col) :: acc)
              else if c = #"." andalso i + 1 < n andalso String.sub (src, i + 1) = #"." then
                loop (i + 2, ln, col + 2, mk (KRange, i, i + 2, ln, col) :: acc)
              else if c = #"[" andalso i + 1 < n andalso String.sub (src, i + 1) = #"[" then
                loop (i + 2, ln, col + 2, mk (KExtOpen, i, i + 2, ln, col) :: acc)
              else if c = #"]" andalso i + 1 < n andalso String.sub (src, i + 1) = #"]" then
                loop (i + 2, ln, col + 2, mk (KExtClose, i, i + 2, ln, col) :: acc)
              else if c = #"{" then loop (i + 1, ln, col + 1, mk (KLBrace, i, i + 1, ln, col) :: acc)
              else if c = #"}" then loop (i + 1, ln, col + 1, mk (KRBrace, i, i + 1, ln, col) :: acc)
              else if c = #"(" then loop (i + 1, ln, col + 1, mk (KLParen, i, i + 1, ln, col) :: acc)
              else if c = #")" then loop (i + 1, ln, col + 1, mk (KRParen, i, i + 1, ln, col) :: acc)
              else if c = #"[" then loop (i + 1, ln, col + 1, mk (KLBrack, i, i + 1, ln, col) :: acc)
              else if c = #"]" then loop (i + 1, ln, col + 1, mk (KRBrack, i, i + 1, ln, col) :: acc)
              else if c = #"," then loop (i + 1, ln, col + 1, mk (KComma, i, i + 1, ln, col) :: acc)
              else if c = #";" then loop (i + 1, ln, col + 1, mk (KSemi, i, i + 1, ln, col) :: acc)
              else if c = #":" then loop (i + 1, ln, col + 1, mk (KColon, i, i + 1, ln, col) :: acc)
              else if c = #"." then loop (i + 1, ln, col + 1, mk (KDot, i, i + 1, ln, col) :: acc)
              else if c = #"|" then loop (i + 1, ln, col + 1, mk (KBar, i, i + 1, ln, col) :: acc)
              else if c = #"^" then loop (i + 1, ln, col + 1, mk (KCaret, i, i + 1, ln, col) :: acc)
              else if c = #"!" then loop (i + 1, ln, col + 1, mk (KBang, i, i + 1, ln, col) :: acc)
              else if c = #"@" then loop (i + 1, ln, col + 1, mk (KAt, i, i + 1, ln, col) :: acc)
              else if c = #"<" then loop (i + 1, ln, col + 1, mk (KLt, i, i + 1, ln, col) :: acc)
              else if c = #">" then loop (i + 1, ln, col + 1, mk (KGt, i, i + 1, ln, col) :: acc)
              else if c = #"&" then
                let
                  fun scanF j = if isIdentCont (src, j, n) then scanF (j + 1) else j
                  val j' = if i + 1 < n andalso Ascii.isAlpha (String.sub (src, i + 1)) then scanF (i + 2) else i + 1
                  val nm = String.substring (src, i, j' - i)
                in
                  if size nm < 2 then lexFail (srcName, "expected field name after '&'", i, ln, col)
                  else loop (j', ln, col + (j' - i), mk (KClassField nm, i, j', ln, col) :: acc)
                end
              else if c = #"\"" then
                let
                  val buf = CharBuf.new 32
                  fun scanS j l2 c2 =
                    if j >= n then lexFail (srcName, "unterminated string literal", i, ln, col)
                    else
                      let val ch = String.sub (src, j)
                      in
                        if ch = #"\"" then
                          if j + 1 < n andalso String.sub (src, j + 1) = #"\"" then
                            (CharBuf.pushChar (buf, #"\""); scanS (j + 2) l2 (c2 + 2))
                          else (j + 1, l2, c2 + 1)
                        else if ch = #"\n" then (CharBuf.pushChar (buf, ch); scanS (j + 1) (l2 + 1) 1)
                        else (CharBuf.pushChar (buf, ch); scanS (j + 1) l2 (c2 + 1))
                      end
                  val (j', l', c') = scanS (i + 1) ln (col + 1)
                in
                  loop (j', l', c', mk (KString (CharBuf.toString buf), i, j', ln, col) :: acc)
                end
              else if c = #"'" then
                let
                  fun scanQ j l2 c2 =
                    if j >= n then lexFail (srcName, "unterminated bit/hex literal", i, ln, col)
                    else if String.sub (src, j) = #"'" then (j, l2, c2)
                    else if String.sub (src, j) = #"\n" then scanQ (j + 1) (l2 + 1) 1
                    else scanQ (j + 1) l2 (c2 + 1)
                  val (qEnd, l', c') = scanQ (i + 1) ln (col + 1)
                  val inner = String.substring (src, i + 1, qEnd - (i + 1))
                in
                  if qEnd + 1 >= n then lexFail (srcName, "missing 'B' or 'H' after quote", i, ln, col)
                  else
                    let val suf = String.sub (src, qEnd + 1)
                    in
                      if suf = #"B" then
                        loop (qEnd + 2, l', c' + 2, mk (KBitStr (parseBits (srcName, inner, i, ln, col)), i, qEnd + 2, ln, col) :: acc)
                      else if suf = #"H" then
                        loop (qEnd + 2, l', c' + 2, mk (KHexStr (parseHex (srcName, inner, i, ln, col)), i, qEnd + 2, ln, col) :: acc)
                      else lexFail (srcName, "expected 'B' or 'H' suffix", qEnd + 1, l', c' + 1)
                    end
                end
              else if Ascii.isDigit c orelse (c = #"-" andalso i + 1 < n andalso Ascii.isDigit (String.sub (src, i + 1))) then
                let
                  val neg = c = #"-"
                  val s0 = if neg then i + 1 else i
                  fun scanDig j accN =
                    if j < n andalso Ascii.isDigit (String.sub (src, j)) then
                      scanDig (j + 1) (IntInf.+ (IntInf.* (accN, IntInf.fromInt 10),
                                                 IntInf.fromInt (ord (String.sub (src, j)) - ord #"0")))
                    else (j, accN)
                  val (j1, mag) = scanDig s0 (IntInf.fromInt 0)
                  val isFrac = j1 + 1 < n andalso String.sub (src, j1) = #"."
                               andalso Ascii.isDigit (String.sub (src, j1 + 1))
                  val isExp = j1 < n andalso (String.sub (src, j1) = #"e" orelse String.sub (src, j1) = #"E")
                in
                  if isFrac orelse isExp then
                    let
                      val j2 = if isFrac then #1 (scanDig (j1 + 1) (IntInf.fromInt 0)) else j1
                      val j3 =
                        if j2 < n andalso (String.sub (src, j2) = #"e" orelse String.sub (src, j2) = #"E") then
                          let
                            val k0 = j2 + 1
                            val k1 = if k0 < n andalso (String.sub (src, k0) = #"+" orelse String.sub (src, k0) = #"-")
                                     then k0 + 1 else k0
                          in #1 (scanDig k1 (IntInf.fromInt 0)) end
                        else j2
                      val rText = String.substring (src, i, j3 - i)
                    in
                      loop (j3, ln, col + (j3 - i), mk (KReal rText, i, j3, ln, col) :: acc)
                    end
                  else
                    let val v = if neg then IntInf.~ mag else mag
                    in loop (j1, ln, col + (j1 - i), mk (KInt v, i, j1, ln, col) :: acc) end
                end
              else if Ascii.isAlpha c then
                let
                  fun scanId j = if isIdentCont (src, j, n) then scanId (j + 1) else j
                  val j' = scanId (i + 1)
                  val nm = String.substring (src, i, j' - i)
                in
                  loop (j', ln, col + (j' - i), mk (KIdent nm, i, j', ln, col) :: acc)
                end
              else
                lexFail (srcName, "unexpected character '" ^ str c ^ "' in ASN.1 schema", i, ln, col)
            end
        end
    in
      loop (startIdx, 1, 1, [])
    end
end
