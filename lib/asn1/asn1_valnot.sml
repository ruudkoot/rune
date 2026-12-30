(* Internal shared core ASN.1 types, ITU-T X.680 Value Notation parser, and
   lib/pretty syntax-annotated layout for Asn1. *)
structure Asn1ValNot =
struct
  datatype real_val = datatype Asn1Real.real_val

  type bit_string = {
    bytes : Word8Vector.vector,
    unusedBits : int
  }

  datatype tlv =
      TlvPrimitive of {tag : Asn1Tag.tag, bytes : Word8Vector.vector}
    | TlvConstructed of {tag : Asn1Tag.tag, children : tlv list}

  datatype value =
      Bool of bool
    | Integer of IntInf.int
    | Enumerated of IntInf.int
    | BitString of bit_string
    | OctetString of Word8Vector.vector
    | Null
    | Oid of Asn1Oid.oid
    | RelOid of Asn1Oid.rel_oid
    | Real of real_val
    | Utf8String of string
    | NumericString of string
    | PrintableString of string
    | TeletexString of Word8Vector.vector
    | VideotexString of Word8Vector.vector
    | IA5String of string
    | GraphicString of Word8Vector.vector
    | VisibleString of string
    | GeneralString of Word8Vector.vector
    | UniversalString of string
    | BmpString of string
    | ObjectDescriptor of string
    | UtcTime of Asn1Time.utc_time
    | GeneralizedTime of Asn1Time.generalized_time
    | Time of string
    | Date of CivilDate.t
    | TimeOfDay of TimeOfDay.t
    | DateTime of DateTime.plain
    | Duration of DateTime.duration
    | Sequence of value list
    | Set of value list
    | Tagged of {tag : Asn1Tag.tag, explicit : bool, inner : value}
    | RawTlv of tlv

  datatype role =
      Keyword
    | TagRole
    | FieldName
    | NumberRole
    | StringRole
    | HexRole
    | OidRole
    | TimeRole
    | Punctuation
    | CommentRole

  fun kw s = Pretty.annotate (Keyword, Pretty.text s)
  fun punc s = Pretty.annotate (Punctuation, Pretty.text s)
  fun num s = Pretty.annotate (NumberRole, Pretty.text s)
  fun strDoc s = Pretty.annotate (StringRole, Pretty.text s)
  fun hexDoc s = Pretty.annotate (HexRole, Pretty.text s)
  fun tagDoc s = Pretty.annotate (TagRole, Pretty.text s)
  fun oidDoc s = Pretty.annotate (OidRole, Pretty.text s)
  fun timeDoc s = Pretty.annotate (TimeRole, Pretty.text s)

  fun quoteString s =
    let
      val buf = CharBuf.new (size s + 2)
      val () = CharBuf.pushChar (buf, #"\"")
      val n = size s
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
          in
            if c = #"\"" then CharBuf.pushString (buf, "\"\"")
            else CharBuf.pushChar (buf, c);
            loop (i + 1)
          end
      val () = loop 0
      val () = CharBuf.pushChar (buf, #"\"")
    in
      CharBuf.toString buf
    end

  fun formatHex (emit : Asn1Config.emit_config, bytes) =
    if #hexUppercase emit then Hex.encodeUpper bytes
    else Hex.encode bytes

  fun formatBits ({bytes, unusedBits} : bit_string) =
    let
      val n = Word8Vector.length bytes
      val total = n * 8 - unusedBits
      val buf = CharBuf.new (total + 3)
      val () = CharBuf.pushChar (buf, #"'")
      fun loop i =
        if i >= total then ()
        else
          let
            val b = Word8Vector.sub (bytes, i div 8)
            val shift = Word.fromInt (7 - (i mod 8))
            val bit = Word8.andb (Word8.>> (b, shift), 0wx01)
          in
            CharBuf.pushChar (buf, if bit <> 0wx00 then #"1" else #"0");
            loop (i + 1)
          end
      val () = loop 0
      val () = CharBuf.pushString (buf, "'B")
    in
      CharBuf.toString buf
    end

  fun formatIntInf n =
    if IntInf.< (n, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ n)
    else IntInf.toString n

  fun formatReal r =
    case r of
        RealZero => "0"
      | RealNegZero => "-0"
      | RealPosInf => "PLUS-INFINITY"
      | RealNegInf => "MINUS-INFINITY"
      | RealNaN => "NOT-A-NUMBER"
      | RealBinary {mantissa, base, exp} =>
          "{ mantissa " ^ formatIntInf mantissa ^
          ", base " ^ Int.toString base ^
          ", exponent " ^ formatIntInf exp ^ " }"
      | RealDecimal s => Ascii.trim s

  fun seqBlock (emit : Asn1Config.emit_config, items) =
    if null items then Pretty.concat [punc "{", punc "}"]
    else
      let
        fun sep [] = []
          | sep [d] = [d]
          | sep (d :: ds) = d :: punc "," :: Pretty.line :: sep ds
      in
        Pretty.group (Pretty.concat [
          punc "{",
          Pretty.nest (#indent emit) (Pretty.concat (Pretty.line :: sep items)),
          Pretty.line,
          punc "}"
        ])
      end

  fun toDoc (emit : Asn1Config.emit_config) v =
    case v of
        Bool true => kw "TRUE"
      | Bool false => kw "FALSE"
      | Integer n => num (formatIntInf n)
      | Enumerated n => Pretty.concat [kw "ENUMERATED", Pretty.text " ", num (formatIntInf n)]
      | BitString bs =>
          let val total = Word8Vector.length (#bytes bs) * 8 - #unusedBits bs
          in
            if total <= 64 orelse #unusedBits bs <> 0 then hexDoc (formatBits bs)
            else hexDoc ("'" ^ formatHex (emit, #bytes bs) ^ "'H")
          end
      | OctetString bv => hexDoc ("'" ^ formatHex (emit, bv) ^ "'H")
      | Null => kw "NULL"
      | Oid o' =>
          let
            val base = oidDoc (Asn1Oid.toBraceNotation o')
          in
            if #resolveOidNames emit then
              case Asn1Oid.lookupName (Asn1Oid.standardRegistry, o') of
                  SOME nm => Pretty.concat [base, Pretty.text " ",
                                            Pretty.annotate (CommentRole, Pretty.text ("-- " ^ nm ^ " --"))]
                | NONE => base
            else base
          end
      | RelOid r => oidDoc ("{ " ^ String.concatWith " " (List.map IntInf.toString (Asn1Oid.relToArcs r)) ^ " }")
      | Real r =>
          (case r of
               RealPosInf => kw "PLUS-INFINITY"
             | RealNegInf => kw "MINUS-INFINITY"
             | RealNaN => kw "NOT-A-NUMBER"
             | _ => num (formatReal r))
      | Utf8String s => strDoc (quoteString s)
      | NumericString s => strDoc (quoteString s)
      | PrintableString s => strDoc (quoteString s)
      | IA5String s => strDoc (quoteString s)
      | VisibleString s => strDoc (quoteString s)
      | UniversalString s => strDoc (quoteString s)
      | BmpString s => strDoc (quoteString s)
      | ObjectDescriptor s => strDoc (quoteString s)
      | TeletexString bv => hexDoc ("'" ^ formatHex (emit, bv) ^ "'H")
      | VideotexString bv => hexDoc ("'" ^ formatHex (emit, bv) ^ "'H")
      | GraphicString bv => hexDoc ("'" ^ formatHex (emit, bv) ^ "'H")
      | GeneralString bv => hexDoc ("'" ^ formatHex (emit, bv) ^ "'H")
      | UtcTime u => timeDoc (quoteString (Asn1Time.formatUtcTimeBer u))
      | GeneralizedTime g => timeDoc (quoteString (Asn1Time.formatGeneralizedTimeBer g))
      | Time s => timeDoc (quoteString s)
      | Date d => timeDoc (quoteString (Asn1Time.formatDate d))
      | TimeOfDay t => timeDoc (quoteString (Asn1Time.formatTimeOfDay t))
      | DateTime p => timeDoc (quoteString (Asn1Time.formatDateTime p))
      | Duration d => timeDoc (quoteString (Asn1Time.formatDuration d))
      | Sequence vs => seqBlock (emit, List.map (toDoc emit) vs)
      | Set vs => seqBlock (emit, List.map (toDoc emit) vs)
      | Tagged {tag, explicit, inner} =>
          let
            val modeStr = if explicit then " EXPLICIT " else " IMPLICIT "
          in
            Pretty.concat [tagDoc (Asn1Tag.toString tag), kw modeStr, toDoc emit inner]
          end
      | RawTlv t => tlvToDoc emit t

  and tlvToDoc (emit : Asn1Config.emit_config) t =
    case t of
        TlvPrimitive {tag, bytes} =>
          Pretty.concat [
            tagDoc (Asn1Tag.toString tag),
            Pretty.text " ",
            hexDoc ("'" ^ formatHex (emit, bytes) ^ "'H")
          ]
      | TlvConstructed {tag, children} =>
          Pretty.concat [
            tagDoc (Asn1Tag.toString tag),
            Pretty.text " ",
            seqBlock (emit, List.map (tlvToDoc emit) children)
          ]

  (* ---- ITU-T X.680 Value Notation Parser ---- *)

  datatype vn_tok =
      TokIdent of string
    | TokInt of IntInf.int
    | TokReal of string
    | TokStr of string
    | TokBStr of bit_string
    | TokHStr of Word8Vector.vector
    | TokLBrace
    | TokRBrace
    | TokComma
    | TokColon
    | TokEof

  fun vnFail (msg, line, col) =
    let val p : Asn1Pos.pos = {byteOffset = IntInf.fromInt 0, bitOffset = 0, line = line, column = col}
    in
      raise Asn1Pos.Asn1Error {
        category = Asn1Pos.Lexical, code = "E_VALNOT", message = msg,
        span = {source = NONE, startPos = p, endPos = p}, context = NONE
      }
    end

  fun parseBitLiteral (bits, line, col) =
    let
      val cleaned = CharBuf.new (size bits)
      val n = size bits
      fun filter i =
        if i >= n then ()
        else
          let val c = String.sub (bits, i)
          in
            if c = #"0" orelse c = #"1" then (CharBuf.pushChar (cleaned, c); filter (i + 1))
            else if Ascii.isSpace c then filter (i + 1)
            else vnFail ("illegal character in bit string literal", line, col)
          end
      val () = filter 0
      val s = CharBuf.toString cleaned
      val nb = size s
      val nBytes = (nb + 7) div 8
      val unused = if nb = 0 then 0 else nBytes * 8 - nb
      val arr = Word8Array.array (nBytes, 0wx00)
      fun fill i =
        if i >= nb then ()
        else
          let
            val () =
              if String.sub (s, i) = #"1" then
                let
                  val bi = i div 8
                  val bit = Word8.<< (0wx01, Word.fromInt (7 - (i mod 8)))
                in
                  Word8Array.update (arr, bi, Word8.orb (Word8Array.sub (arr, bi), bit))
                end
              else ()
          in fill (i + 1) end
      val () = fill 0
    in
      {bytes = Word8Array.vector arr, unusedBits = unused}
    end

  fun parseHexLiteral (hex, line, col) =
    let
      val cleaned = CharBuf.new (size hex)
      val n = size hex
      fun filter i =
        if i >= n then ()
        else
          let val c = String.sub (hex, i)
          in
            if Hex.isDigit c then (CharBuf.pushChar (cleaned, c); filter (i + 1))
            else if Ascii.isSpace c then filter (i + 1)
            else vnFail ("illegal character in hex string literal", line, col)
          end
      val () = filter 0
      val s = CharBuf.toString cleaned
      val padded = if size s mod 2 = 1 then s ^ "0" else s
    in
      case Hex.decode padded of
          SOME bv => bv
        | NONE => vnFail ("malformed hex string literal", line, col)
    end

  fun lexValueNotation src =
    let
      val n = size src
      fun skipComments (i, ln, col) =
        if i >= n then (i, ln, col)
        else
          let val c = String.sub (src, i)
          in
            if c = #"\n" then skipComments (i + 1, ln + 1, 1)
            else if Ascii.isSpace c then skipComments (i + 1, ln, col + 1)
            else if c = #"-" andalso i + 1 < n andalso String.sub (src, i + 1) = #"-" then
              let
                fun skipDash j c2 =
                  if j >= n then (j, ln, c2)
                  else if String.sub (src, j) = #"\n" then (j + 1, ln + 1, 1)
                  else if String.sub (src, j) = #"-" andalso j + 1 < n andalso String.sub (src, j + 1) = #"-"
                  then (j + 2, ln, c2 + 2)
                  else skipDash (j + 1) (c2 + 1)
                val (j', ln', col') = skipDash (i + 2) (col + 2)
              in skipComments (j', ln', col') end
            else if c = #"/" andalso i + 1 < n andalso String.sub (src, i + 1) = #"*" then
              let
                fun skipBlk j l2 c2 depth =
                  if j >= n then vnFail ("unterminated block comment", ln, col)
                  else if String.sub (src, j) = #"\n" then skipBlk (j + 1) (l2 + 1) 1 depth
                  else if String.sub (src, j) = #"/" andalso j + 1 < n andalso String.sub (src, j + 1) = #"*"
                  then skipBlk (j + 2) l2 (c2 + 2) (depth + 1)
                  else if String.sub (src, j) = #"*" andalso j + 1 < n andalso String.sub (src, j + 1) = #"/"
                  then if depth = 1 then (j + 2, l2, c2 + 2) else skipBlk (j + 2) l2 (c2 + 2) (depth - 1)
                  else skipBlk (j + 1) l2 (c2 + 1) depth
                val (j', ln', col') = skipBlk (i + 2) ln (col + 2) 1
              in skipComments (j', ln', col') end
            else (i, ln, col)
          end
      fun loop (i0, ln0, col0, acc) =
        let val (i, ln, col) = skipComments (i0, ln0, col0)
        in
          if i >= n then List.rev ((TokEof, ln, col) :: acc)
          else
            let val c = String.sub (src, i)
            in
              if c = #"{" then loop (i + 1, ln, col + 1, (TokLBrace, ln, col) :: acc)
              else if c = #"}" then loop (i + 1, ln, col + 1, (TokRBrace, ln, col) :: acc)
              else if c = #"," then loop (i + 1, ln, col + 1, (TokComma, ln, col) :: acc)
              else if c = #":" then loop (i + 1, ln, col + 1, (TokColon, ln, col) :: acc)
              else if c = #"\"" then
                let
                  val buf = CharBuf.new 32
                  fun scanS j l2 c2 =
                    if j >= n then vnFail ("unterminated string literal", ln, col)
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
                in loop (j', l', c', (TokStr (CharBuf.toString buf), ln, col) :: acc) end
              else if c = #"'" then
                let
                  fun scanQ j l2 c2 =
                    if j >= n then vnFail ("unterminated bit/hex literal", ln, col)
                    else if String.sub (src, j) = #"'" then (j, l2, c2)
                    else if String.sub (src, j) = #"\n" then scanQ (j + 1) (l2 + 1) 1
                    else scanQ (j + 1) l2 (c2 + 1)
                  val (qEnd, l', c') = scanQ (i + 1) ln (col + 1)
                  val inner = String.substring (src, i + 1, qEnd - (i + 1))
                in
                  if qEnd + 1 >= n then vnFail ("missing 'B' or 'H' suffix on bit/hex literal", ln, col)
                  else
                    let val suf = String.sub (src, qEnd + 1)
                    in
                      if suf = #"B" then
                        loop (qEnd + 2, l', c' + 2, (TokBStr (parseBitLiteral (inner, ln, col)), ln, col) :: acc)
                      else if suf = #"H" then
                        loop (qEnd + 2, l', c' + 2, (TokHStr (parseHexLiteral (inner, ln, col)), ln, col) :: acc)
                      else vnFail ("expected 'B' or 'H' after closing quote", l', c')
                    end
                end
              else if Ascii.isDigit c orelse (c = #"-" andalso i + 1 < n andalso Ascii.isDigit (String.sub (src, i + 1))) then
                let
                  val neg = c = #"-"
                  val startD = if neg then i + 1 else i
                  fun scanN j accN =
                    if j < n andalso Ascii.isDigit (String.sub (src, j)) then
                      scanN (j + 1) (IntInf.+ (IntInf.* (accN, IntInf.fromInt 10),
                                               IntInf.fromInt (ord (String.sub (src, j)) - ord #"0")))
                    else (j, accN)
                  val (j1, mag) = scanN startD (IntInf.fromInt 0)
                  val hasDot = j1 < n andalso String.sub (src, j1) = #"."
                  val isExp = j1 < n andalso (String.sub (src, j1) = #"e" orelse String.sub (src, j1) = #"E")
                in
                  if hasDot orelse isExp then
                    let
                      val j2 = if hasDot then #1 (scanN (j1 + 1) (IntInf.fromInt 0)) else j1
                      val j3 =
                        if j2 < n andalso (String.sub (src, j2) = #"e" orelse String.sub (src, j2) = #"E") then
                          let
                            val k0 = j2 + 1
                            val k1 = if k0 < n andalso (String.sub (src, k0) = #"+" orelse String.sub (src, k0) = #"-")
                                     then k0 + 1 else k0
                            val (k2, _) = scanN k1 (IntInf.fromInt 0)
                          in
                            if k2 = k1 then vnFail ("missing exponent digits in REAL literal", ln, col)
                            else k2
                          end
                        else j2
                      val rText = String.substring (src, i, j3 - i)
                    in loop (j3, ln, col + (j3 - i), (TokReal rText, ln, col) :: acc) end
                  else
                    let val v = if neg then IntInf.~ mag else mag
                    in loop (j1, ln, col + (j1 - i), (TokInt v, ln, col) :: acc) end
                end
              else if Ascii.isAlpha c then
                let
                  fun isIdCont j =
                    if j >= n then false
                    else
                      let val ch = String.sub (src, j)
                      in
                        if Ascii.isAlphaNum ch orelse ch = #"_" then true
                        else if ch = #"-" then
                          j + 1 < n andalso String.sub (src, j + 1) <> #"-"
                          andalso (Ascii.isAlphaNum (String.sub (src, j + 1)) orelse String.sub (src, j + 1) = #"_")
                        else false
                      end
                  fun scanId j = if isIdCont j then scanId (j + 1) else j
                  val j' = scanId (i + 1)
                in loop (j', ln, col + (j' - i), (TokIdent (String.substring (src, i, j' - i)), ln, col) :: acc) end
              else vnFail ("unexpected character '" ^ str c ^ "' in ASN.1 Value Notation", ln, col)
            end
        end
    in
      loop (0, 1, 1, [])
    end

  fun parseValueNotation src =
    let
      val toks = lexValueNotation src
      val maxDepth = 256
      fun parseVal (depth, ts) =
        if depth > maxDepth then vnFail ("ASN.1 Value Notation nesting exceeds limit", 1, 1)
        else
          case ts of
              (TokIdent "TRUE", _, _) :: rest => (Bool true, rest)
            | (TokIdent "FALSE", _, _) :: rest => (Bool false, rest)
            | (TokIdent "NULL", _, _) :: rest => (Null, rest)
            | (TokIdent "PLUS-INFINITY", _, _) :: rest => (Real RealPosInf, rest)
            | (TokIdent "MINUS-INFINITY", _, _) :: rest => (Real RealNegInf, rest)
            | (TokIdent "NOT-A-NUMBER", _, _) :: rest => (Real RealNaN, rest)
            | (TokIdent "ENUMERATED", _, _) :: (TokInt n, _, _) :: rest => (Enumerated n, rest)
            | (TokInt n, _, _) :: rest => (Integer n, rest)
            | (TokReal s, _, _) :: rest => (Real (RealDecimal s), rest)
            | (TokStr s, _, _) :: rest => (Utf8String s, rest)
            | (TokBStr bs, _, _) :: rest => (BitString bs, rest)
            | (TokHStr bv, _, _) :: rest => (OctetString bv, rest)
            | (TokLBrace, ln, col) :: rest => parseBrace (depth + 1, rest, ln, col)
            | (TokIdent nm, _, _) :: (TokColon, _, _) :: rest =>
                (* Choice value `altName : value` -> parse inner value *)
                parseVal (depth + 1, rest)
            | (_, ln, col) :: _ => vnFail ("expected ASN.1 value", ln, col)
            | [] => vnFail ("unexpected end of input", 1, 1)

      and parseBrace (depth, ts, ln, col) =
        if depth > maxDepth then vnFail ("ASN.1 Value Notation nesting exceeds limit", ln, col)
        else
          case ts of
              (TokRBrace, _, _) :: rest => (Sequence [], rest)
            | _ =>
                let
                  (* Check for REAL `{ mantissa m, base b, exponent e }` *)
                  fun tryReal () =
                    case ts of
                        (TokIdent "mantissa", _, _) :: (TokInt m, _, _) :: (TokComma, _, _) ::
                        (TokIdent "base", _, _) :: (TokInt b, bln, bcol) :: (TokComma, _, _) ::
                        (TokIdent "exponent", _, _) :: (TokInt e, _, _) :: (TokRBrace, _, _) :: rest =>
                          let
                            val bi = (IntInf.toInt b)
                                     handle Overflow => vnFail ("REAL base out of range", bln, bcol)
                          in
                            if bi = 2 orelse bi = 8 orelse bi = 16 then
                              SOME (Real (RealBinary {mantissa = m, base = bi, exp = e}), rest)
                            else if bi = 10 then
                              let
                                val mStr = formatIntInf m
                                val eStr = if e = IntInf.fromInt 0 then "+0" else formatIntInf e
                              in SOME (Real (RealDecimal (mStr ^ ".E" ^ eStr)), rest) end
                            else vnFail ("REAL base must be 2, 8, 10, or 16", bln, bcol)
                          end
                      | _ => NONE
                  (* Check for OID `{ 1 2 840 ... }` (no commas, >= 2 non-neg ints) *)
                  fun tryOid (cur, acc) =
                    case cur of
                        (TokRBrace, _, _) :: rest =>
                          if length acc >= 2 then
                            (SOME (Oid (Asn1Oid.fromIntInfs (List.rev acc)), rest))
                            handle Asn1Pos.Asn1Error _ => NONE
                          else NONE
                      | (TokInt k, _, _) :: rest => tryOid (rest, k :: acc)
                      | _ => NONE
                in
                  case tryReal () of
                      SOME res => res
                    | NONE =>
                        (case tryOid (ts, []) of
                             SOME res => res
                           | NONE =>
                               let
                                 fun parseElem cur =
                                   case cur of
                                       (TokIdent _, _, _) :: next =>
                                         (case next of
                                              (TokComma, _, _) :: _ => parseVal (depth, cur)
                                            | (TokRBrace, _, _) :: _ => parseVal (depth, cur)
                                            | (TokColon, _, _) :: _ => parseVal (depth, cur)
                                            | _ =>
                                                (* Named field `fieldName value` *)
                                                parseVal (depth, next))
                                     | _ => parseVal (depth, cur)
                                 fun loop cur acc =
                                   let val (v, rest) = parseElem cur
                                   in
                                     case rest of
                                         (TokComma, _, _) :: rest2 => loop rest2 (v :: acc)
                                       | (TokRBrace, _, _) :: rest2 => (Sequence (List.rev (v :: acc)), rest2)
                                       | (_, l2, c2) :: _ => vnFail ("expected ',' or '}' in ASN.1 brace value", l2, c2)
                                       | [] => vnFail ("unterminated '{'", ln, col)
                                   end
                               in
                                 loop ts []
                               end)
                end
      val (v, rem) = parseVal (0, toks)
    in
      case rem of
          [(TokEof, _, _)] => v
        | (_, ln, col) :: _ => vnFail ("trailing tokens in ASN.1 Value Notation", ln, col)
        | [] => v
    end
end
