(* Implements: PL_LEXER *)
structure PlLexer :> PL_LEXER =
struct
  structure S = PlSource
  structure T = PlToken

  datatype double_quotes = DQCodes | DQChars | DQAtom | DQSwiString
  datatype back_quotes = BQCodes | BQChars | BQAtom | BQString

  (* Immutable AVL map from int -> int for char_conversion/2. *)
  datatype cc_tree =
      CCLeaf
    | CCNode of int * int * int * cc_tree * cc_tree

  type char_conv = cc_tree

  val emptyCharConv : char_conv = CCLeaf

  fun ccHeight CCLeaf = 0
    | ccHeight (CCNode (h, _, _, _, _)) = h

  fun ccNode (k, v, l, r) =
    CCNode (1 + Int.max (ccHeight l, ccHeight r), k, v, l, r)

  fun ccBf CCLeaf = 0
    | ccBf (CCNode (_, _, _, l, r)) = ccHeight l - ccHeight r

  fun ccRotRight (CCNode (_, k, v, CCNode (_, lk, lv, ll, lr), r)) =
        ccNode (lk, lv, ll, ccNode (k, v, lr, r))
    | ccRotRight t = t

  fun ccRotLeft (CCNode (_, k, v, l, CCNode (_, rk, rv, rl, rr))) =
        ccNode (rk, rv, ccNode (k, v, l, rl), rr)
    | ccRotLeft t = t

  fun ccRebalance (k, v, l, r) =
    let
      val t = ccNode (k, v, l, r)
      val bf = ccBf t
    in
      if bf > 1 then
        if ccBf l < 0 then ccRotRight (ccNode (k, v, ccRotLeft l, r))
        else ccRotRight t
      else if bf < ~1 then
        if ccBf r > 0 then ccRotLeft (ccNode (k, v, l, ccRotRight r))
        else ccRotLeft t
      else t
    end

  fun ccInsert (CCLeaf, key, v) = CCNode (1, key, v, CCLeaf, CCLeaf)
    | ccInsert (CCNode (_, k, old, l, r), key, v) =
        if key < k then ccRebalance (k, old, ccInsert (l, key, v), r)
        else if key > k then ccRebalance (k, old, l, ccInsert (r, key, v))
        else ccNode (k, v, l, r)

  fun ccRemoveMin (CCNode (_, k, v, CCLeaf, r)) = (k, v, r)
    | ccRemoveMin (CCNode (_, k, v, l, r)) =
        let val (mk, mv, l') = ccRemoveMin l
        in (mk, mv, ccRebalance (k, v, l', r)) end
    | ccRemoveMin CCLeaf = raise Fail "PlLexer.ccRemoveMin: impossible"

  fun ccDelete (CCLeaf, _) = CCLeaf
    | ccDelete (CCNode (_, k, v, l, r), key) =
        if key < k then ccRebalance (k, v, ccDelete (l, key), r)
        else if key > k then ccRebalance (k, v, l, ccDelete (r, key))
        else
          case (l, r) of
            (CCLeaf, _) => r
          | (_, CCLeaf) => l
          | _ =>
              let val (mk, mv, r') = ccRemoveMin r
              in ccRebalance (mk, mv, l, r') end

  fun setCharConv (tbl, fromCp, toCp) =
    if fromCp = toCp then ccDelete (tbl, fromCp)
    else ccInsert (tbl, fromCp, toCp)

  fun lookupCharConv (CCLeaf, cp) = cp
    | lookupCharConv (CCNode (_, k, v, l, r), cp) =
        if cp < k then lookupCharConv (l, cp)
        else if cp > k then lookupCharConv (r, cp)
        else v

  fun allCharConv tbl =
    let
      fun go (CCLeaf, acc) = acc
        | go (CCNode (_, k, v, l, r), acc) = go (l, (k, v) :: go (r, acc))
    in
      go (tbl, [])
    end

  type config = {
    doubleQuotes : double_quotes,
    backQuotes : back_quotes,
    characterEscapes : bool,
    charConversion : bool,
    charConvTable : char_conv,
    rationals : bool,
    swiStrings : bool,
    swiDicts : bool,
    unicodeIdentifiers : bool
  }

  val strictIsoConfig : config = {
    doubleQuotes = DQCodes,
    backQuotes = BQCodes,
    characterEscapes = true,
    charConversion = false,
    charConvTable = emptyCharConv,
    rationals = false,
    swiStrings = false,
    swiDicts = false,
    unicodeIdentifiers = false
  }

  val swiConfig : config = {
    doubleQuotes = DQSwiString,
    backQuotes = BQCodes,
    characterEscapes = true,
    charConversion = false,
    charConvTable = emptyCharConv,
    rationals = true,
    swiStrings = true,
    swiDicts = true,
    unicodeIdentifiers = true
  }

  type state = {text : S.text, offset : int, line : int, column : int, atStart : bool}

  fun init (t : S.text) : state =
    let
      val bytes = S.bytes t
      val n = String.size bytes
      val startOff =
        if n >= 3
           andalso Char.ord (String.sub (bytes, 0)) = 0xEF
           andalso Char.ord (String.sub (bytes, 1)) = 0xBB
           andalso Char.ord (String.sub (bytes, 2)) = 0xBF
        then 3
        else 0
    in
      {text = t, offset = startOff, line = 1, column = 1, atStart = true}
    end

  fun isEof ({text, offset, ...} : state) =
    offset >= String.size (S.bytes text)

  fun syntaxErr (file, startOff, stopOff, line, col, kind, msg) =
    raise S.SyntaxError {
      span = {file = file, start = startOff, stop = stopOff, line = line, column = col},
      kind = kind,
      message = msg
    }

  (* Character classification helpers (ISO 13211-1 Clause 6.5). *)
  fun isLayoutChar cp =
    cp = 32 orelse cp = 9 orelse cp = 10 orelse cp = 13 orelse cp = 12 orelse cp = 11

  fun isDigit cp = cp >= 48 andalso cp <= 57
  fun isBinDigit cp = cp = 48 orelse cp = 49
  fun isOctDigit cp = cp >= 48 andalso cp <= 55

  fun hexVal cp =
    if cp >= 48 andalso cp <= 57 then SOME (cp - 48)
    else if cp >= 65 andalso cp <= 70 then SOME (cp - 55)
    else if cp >= 97 andalso cp <= 102 then SOME (cp - 87)
    else NONE

  fun isHexDigit cp = Option.isSome (hexVal cp)

  fun isAsciiLower cp = cp >= 97 andalso cp <= 122
  fun isAsciiUpper cp = cp >= 65 andalso cp <= 90

  fun isAsciiAlnum cp =
    isAsciiLower cp orelse isAsciiUpper cp orelse isDigit cp orelse cp = 95

  fun isAtomStart (unicodeIds, cp) =
    if cp < 128 then isAsciiLower cp
    else if not unicodeIds then false
    else
      case CodePoint.category cp of
        CodePoint.LowercaseLetter => true
      | CodePoint.OtherLetter => true
      | CodePoint.ModifierLetter => true
      | _ => false

  fun isVarStart (unicodeIds, cp) =
    if cp < 128 then isAsciiUpper cp orelse cp = 95
    else if not unicodeIds then false
    else
      case CodePoint.category cp of
        CodePoint.UppercaseLetter => true
      | CodePoint.TitlecaseLetter => true
      | _ => false

  fun isIdentCont (unicodeIds, cp) =
    if cp < 128 then isAsciiAlnum cp
    else if not unicodeIds then false
    else
      case CodePoint.category cp of
        CodePoint.UppercaseLetter => true
      | CodePoint.LowercaseLetter => true
      | CodePoint.TitlecaseLetter => true
      | CodePoint.ModifierLetter => true
      | CodePoint.OtherLetter => true
      | CodePoint.DecimalNumber => true
      | CodePoint.ConnectorPunctuation => true
      | CodePoint.NonspacingMark => true
      | CodePoint.SpacingMark => true
      | _ => false

  (* ISO 13211-1 Clause 6.5.1: 16 graphic chars + backslash. *)
  fun isGraphicChar cp =
    cp = 35  (* # *)
    orelse cp = 36  (* $ *)
    orelse cp = 38  (* & *)
    orelse cp = 42  (* * *)
    orelse cp = 43  (* + *)
    orelse cp = 45  (* - *)
    orelse cp = 46  (* . *)
    orelse cp = 47  (* / *)
    orelse cp = 58  (* : *)
    orelse cp = 60  (* < *)
    orelse cp = 61  (* = *)
    orelse cp = 62  (* > *)
    orelse cp = 63  (* ? *)
    orelse cp = 64  (* @ *)
    orelse cp = 92  (* \ *)
    orelse cp = 94  (* ^ *)
    orelse cp = 126 (* ~ *)

  fun isDisallowedRawQuoted cp =
    cp < 32 orelse cp = 127 orelse (cp >= 0x80 andalso cp <= 0x9F)

  fun gcdIntInf (a, b) =
    if b = IntInf.fromInt 0 then a
    else gcdIntInf (b, IntInf.rem (a, b))

  fun nextToken (cfg : config, st : state) : T.located * state =
    let
      val text = #text st
      val file = S.file text
      val bytes = S.bytes text
      val n = String.size bytes

      fun decodeRaw (off, line, col) =
        if off >= n then NONE
        else
          let val b = Char.ord (String.sub (bytes, off)) in
            if b < 128 then SOME (b, 1)
            else
              case Utf8.decode (bytes, off) of
                SOME (cp, w) => SOME (cp, w)
              | NONE =>
                  syntaxErr (file, off, Int.min (n, off + 1), line, col,
                             "invalid_utf8", "invalid UTF-8 byte sequence")
          end

      fun conv cp =
        if #charConversion cfg then lookupCharConv (#charConvTable cfg, cp)
        else cp

      fun peekConv (off, line, col) =
        case decodeRaw (off, line, col) of
          NONE => NONE
        | SOME (rawCp, w) => SOME (conv rawCp, rawCp, w)

      fun advanceRaw (off, line, col, rawCp, w) =
        if rawCp = 10 then (off + w, line + 1, 1)
        else if rawCp = 13 then
          if off + 1 < n andalso String.sub (bytes, off + 1) = #"\n" then
            (off + 2, line + 1, 1)
          else
            (off + 1, line + 1, 1)
        else (off + w, line, col + 1)

      (* Skip layout characters, % line comments, and /* ... */ block comments. *)
      fun skipLayout (off, line, col, hadLayout) =
        case peekConv (off, line, col) of
          NONE => (off, line, col, hadLayout)
        | SOME (cp, rawCp, w) =>
            if isLayoutChar cp then
              let val (off', line', col') = advanceRaw (off, line, col, rawCp, w) in
                skipLayout (off', line', col', true)
              end
            else if cp = 37 then (* % line comment *)
              let
                val (off1, line1, col1) = advanceRaw (off, line, col, rawCp, w)
                fun eatLine (o0, l0, c0) =
                  case decodeRaw (o0, l0, c0) of
                    NONE => (o0, l0, c0)
                  | SOME (rc, rw) =>
                      if rc = 10 orelse rc = 13 then (o0, l0, c0)
                      else eatLine (advanceRaw (o0, l0, c0, rc, rw))
                val (off2, line2, col2) = eatLine (off1, line1, col1)
              in
                skipLayout (off2, line2, col2, true)
              end
            else if cp = 47 then (* / -> check for /* block comment *)
              let val (off1, line1, col1) = advanceRaw (off, line, col, rawCp, w) in
                case peekConv (off1, line1, col1) of
                  SOME (42, rawCp2, w2) =>
                    let
                      val (off2, line2, col2) = advanceRaw (off1, line1, col1, rawCp2, w2)
                      fun eatBlock (o0, l0, c0) =
                        case decodeRaw (o0, l0, c0) of
                          NONE =>
                            syntaxErr (file, off, o0, line, col,
                                       "unterminated_comment", "unterminated /* ... */ block comment")
                        | SOME (42, rw) =>
                            let val (o1, l1, c1) = advanceRaw (o0, l0, c0, 42, rw) in
                              case decodeRaw (o1, l1, c1) of
                                SOME (47, rw2) => advanceRaw (o1, l1, c1, 47, rw2)
                              | _ => eatBlock (o1, l1, c1)
                            end
                        | SOME (rc, rw) => eatBlock (advanceRaw (o0, l0, c0, rc, rw))
                      val (off3, line3, col3) = eatBlock (off2, line2, col2)
                    in
                      skipLayout (off3, line3, col3, true)
                    end
                | _ => (off, line, col, hadLayout)
              end
            else (off, line, col, hadLayout)

      (* Parse an escape sequence after consuming '\'. Returns (cp option, off, line, col). *)
      fun readEscape (escStart, escLine, escCol, off, line, col, allowCont) =
        case decodeRaw (off, line, col) of
          NONE =>
            syntaxErr (file, escStart, off, escLine, escCol,
                       "invalid_escape", "unterminated escape sequence at end of input")
        | SOME (rc, rw) =>
            if rc = 10 orelse rc = 13 then
              if allowCont then
                let val (o1, l1, c1) = advanceRaw (off, line, col, rc, rw) in
                  (NONE, o1, l1, c1)
                end
              else
                syntaxErr (file, escStart, off + rw, escLine, escCol,
                           "invalid_escape", "line continuation escape not allowed in 0'c literal")
            else
              let val (o1, l1, c1) = advanceRaw (off, line, col, rc, rw) in
                case rc of
                  97  => (SOME 7,  o1, l1, c1) (* \a *)
                | 98  => (SOME 8,  o1, l1, c1) (* \b *)
                | 102 => (SOME 12, o1, l1, c1) (* \f *)
                | 110 => (SOME 10, o1, l1, c1) (* \n *)
                | 114 => (SOME 13, o1, l1, c1) (* \r *)
                | 116 => (SOME 9,  o1, l1, c1) (* \t *)
                | 118 => (SOME 11, o1, l1, c1) (* \v *)
                | 92  => (SOME 92, o1, l1, c1) (* \\ *)
                | 39  => (SOME 39, o1, l1, c1) (* \' *)
                | 34  => (SOME 34, o1, l1, c1) (* \" *)
                | 96  => (SOME 96, o1, l1, c1) (* backquote escape *)
                | 120 => (* \xHEX\ *)
                    let
                      val zero = IntInf.fromInt 0
                      val sixteen = IntInf.fromInt 16
                      fun loop (oo, ll, cc, acc, count) =
                        case decodeRaw (oo, ll, cc) of
                          NONE =>
                            syntaxErr (file, escStart, oo, escLine, escCol,
                                       "invalid_escape", "unterminated \\x...\\ hexadecimal escape")
                        | SOME (92, wEnd) =>
                            if count = 0 then
                              syntaxErr (file, escStart, oo + wEnd, escLine, escCol,
                                         "invalid_escape", "empty \\x\\ hexadecimal escape")
                            else if IntInf.> (acc, IntInf.fromInt 0x10FFFF) then
                              syntaxErr (file, escStart, oo + wEnd, escLine, escCol,
                                         "invalid_unicode_escape", "hexadecimal escape exceeds U+10FFFF")
                            else
                              let val v = IntInf.toInt acc in
                                if not (Utf8.isScalar v) then
                                  syntaxErr (file, escStart, oo + wEnd, escLine, escCol,
                                             "invalid_unicode_escape",
                                             "UTF-16 surrogate code point not allowed in escape")
                                else
                                  let val (o2, l2, c2) = advanceRaw (oo, ll, cc, 92, wEnd) in
                                    (SOME v, o2, l2, c2)
                                  end
                              end
                        | SOME (d, dw) =>
                            (case hexVal d of
                               SOME hv =>
                                 let
                                   val (o2, l2, c2) = advanceRaw (oo, ll, cc, d, dw)
                                   val acc' = IntInf.+ (IntInf.* (acc, sixteen), IntInf.fromInt hv)
                                 in
                                   loop (o2, l2, c2, acc', count + 1)
                                 end
                             | NONE =>
                                 syntaxErr (file, escStart, oo + dw, escLine, escCol,
                                            "invalid_escape", "invalid character in \\x...\\ hexadecimal escape"))
                    in
                      loop (o1, l1, c1, zero, 0)
                    end
                | 117 => (* \uXXXX (WD TS 13211-4) *)
                    let
                      fun loop (oo, ll, cc, acc, rem) =
                        if rem = 0 then
                          if not (Utf8.isScalar acc) then
                            syntaxErr (file, escStart, oo, escLine, escCol,
                                       "invalid_unicode_escape",
                                       "UTF-16 surrogate code point not allowed in \\uXXXX escape")
                          else (SOME acc, oo, ll, cc)
                        else
                          case decodeRaw (oo, ll, cc) of
                            NONE =>
                              syntaxErr (file, escStart, oo, escLine, escCol,
                                         "invalid_unicode_escape", "truncated \\uXXXX Unicode escape")
                          | SOME (d, dw) =>
                              (case hexVal d of
                                 SOME hv =>
                                   let val (o2, l2, c2) = advanceRaw (oo, ll, cc, d, dw) in
                                     loop (o2, l2, c2, acc * 16 + hv, rem - 1)
                                   end
                               | NONE =>
                                   syntaxErr (file, escStart, oo + dw, escLine, escCol,
                                              "invalid_unicode_escape", "expected 4 hex digits after \\u"))
                    in
                      loop (o1, l1, c1, 0, 4)
                    end
                | 85 => (* \UXXXXXXXX (WD TS 13211-4) *)
                    let
                      val sixteen = IntInf.fromInt 16
                      fun loop (oo, ll, cc, acc, rem) =
                        if rem = 0 then
                          if IntInf.> (acc, IntInf.fromInt 0x10FFFF) then
                            syntaxErr (file, escStart, oo, escLine, escCol,
                                       "invalid_unicode_escape", "\\UXXXXXXXX escape exceeds U+10FFFF")
                          else
                            let val v = IntInf.toInt acc in
                              if not (Utf8.isScalar v) then
                                syntaxErr (file, escStart, oo, escLine, escCol,
                                           "invalid_unicode_escape",
                                           "UTF-16 surrogate code point not allowed in \\UXXXXXXXX escape")
                              else (SOME v, oo, ll, cc)
                            end
                        else
                          case decodeRaw (oo, ll, cc) of
                            NONE =>
                              syntaxErr (file, escStart, oo, escLine, escCol,
                                         "invalid_unicode_escape", "truncated \\UXXXXXXXX Unicode escape")
                          | SOME (d, dw) =>
                              (case hexVal d of
                                 SOME hv =>
                                   let
                                     val (o2, l2, c2) = advanceRaw (oo, ll, cc, d, dw)
                                     val acc' = IntInf.+ (IntInf.* (acc, sixteen), IntInf.fromInt hv)
                                   in
                                     loop (o2, l2, c2, acc', rem - 1)
                                   end
                               | NONE =>
                                   syntaxErr (file, escStart, oo + dw, escLine, escCol,
                                              "invalid_unicode_escape", "expected 8 hex digits after \\U"))
                    in
                      loop (o1, l1, c1, IntInf.fromInt 0, 8)
                    end
                | _ =>
                    if isOctDigit rc then
                      let
                        val eight = IntInf.fromInt 8
                        fun loop (oo, ll, cc, acc) =
                          case decodeRaw (oo, ll, cc) of
                            NONE =>
                              syntaxErr (file, escStart, oo, escLine, escCol,
                                         "invalid_escape", "unterminated octal escape sequence")
                          | SOME (92, wEnd) =>
                              if IntInf.> (acc, IntInf.fromInt 0x10FFFF) then
                                syntaxErr (file, escStart, oo + wEnd, escLine, escCol,
                                           "invalid_unicode_escape", "octal escape exceeds U+10FFFF")
                              else
                                let val v = IntInf.toInt acc in
                                  if not (Utf8.isScalar v) then
                                    syntaxErr (file, escStart, oo + wEnd, escLine, escCol,
                                               "invalid_unicode_escape",
                                               "UTF-16 surrogate code point not allowed in octal escape")
                                  else
                                    let val (o2, l2, c2) = advanceRaw (oo, ll, cc, 92, wEnd) in
                                      (SOME v, o2, l2, c2)
                                    end
                                end
                          | SOME (d, dw) =>
                              if isOctDigit d then
                                let
                                  val (o2, l2, c2) = advanceRaw (oo, ll, cc, d, dw)
                                  val acc' = IntInf.+ (IntInf.* (acc, eight), IntInf.fromInt (d - 48))
                                in
                                  loop (o2, l2, c2, acc')
                                end
                              else
                                syntaxErr (file, escStart, oo + dw, escLine, escCol,
                                           "invalid_escape", "octal escape sequence must terminate with '\\'")
                      in
                        loop (o1, l1, c1, IntInf.fromInt (rc - 48))
                      end
                    else
                      syntaxErr (file, escStart, o1, escLine, escCol,
                                 "invalid_escape", "unknown escape sequence")
              end

      (* Scan a quoted literal delimited by quoteCp (single, double, or back quote). *)
      fun readQuoted (quoteCp, kindName, startOff, startLine, startCol, off0, line0, col0) =
        let
          fun loop (oo, ll, cc, chunks) =
            case decodeRaw (oo, ll, cc) of
              NONE =>
                syntaxErr (file, startOff, oo, startLine, startCol,
                           "unterminated_" ^ kindName, "unterminated " ^ kindName)
            | SOME (rc, rw) =>
                if rc = quoteCp then
                  let val (o1, l1, c1) = advanceRaw (oo, ll, cc, rc, rw) in
                    case decodeRaw (o1, l1, c1) of
                      SOME (rc2, rw2) =>
                        if rc2 = quoteCp then
                          let val (o2, l2, c2) = advanceRaw (o1, l1, c1, rc2, rw2) in
                            loop (o2, l2, c2, Utf8.encode quoteCp :: chunks)
                          end
                        else (String.concat (List.rev chunks), o1, l1, c1)
                    | NONE => (String.concat (List.rev chunks), o1, l1, c1)
                  end
                else if rc = 10 orelse rc = 13 then
                  syntaxErr (file, oo, oo + rw, ll, cc,
                             "unescaped_newline", "unescaped newline in " ^ kindName)
                else if isDisallowedRawQuoted rc then
                  syntaxErr (file, oo, oo + rw, ll, cc,
                             "invalid_character", "unescaped control character in " ^ kindName)
                else if rc = 92 andalso #characterEscapes cfg then
                  let
                    val (o1, l1, c1) = advanceRaw (oo, ll, cc, rc, rw)
                    val (cpOpt, o2, l2, c2) = readEscape (oo, ll, cc, o1, l1, c1, true)
                  in
                    case cpOpt of
                      NONE => loop (o2, l2, c2, chunks)
                    | SOME cpVal => loop (o2, l2, c2, Utf8.encode cpVal :: chunks)
                  end
                else
                  let val (o1, l1, c1) = advanceRaw (oo, ll, cc, rc, rw) in
                    loop (o1, l1, c1, Utf8.encode rc :: chunks)
                  end
        in
          loop (off0, line0, col0, [])
        end

      (* Scan digits in given base into IntInf.int. *)
      fun scanDigits (base, digitPred, digitOf, off0, line0, col0, acc0) =
        let
          val baseInf = IntInf.fromInt base
          fun loop (oo, ll, cc, acc, chars) =
            case peekConv (oo, ll, cc) of
              SOME (cp, rawCp, w) =>
                if digitPred cp then
                  let
                    val (o1, l1, c1) = advanceRaw (oo, ll, cc, rawCp, w)
                    val acc' = IntInf.+ (IntInf.* (acc, baseInf), IntInf.fromInt (digitOf cp))
                  in
                    loop (o1, l1, c1, acc', Char.chr cp :: chars)
                  end
                else (acc, String.implode (List.rev chars), oo, ll, cc)
            | NONE => (acc, String.implode (List.rev chars), oo, ll, cc)
        in
          loop (off0, line0, col0, acc0, [])
        end

      fun scanNumber (startOff, startLine, startCol, firstCp, firstRaw, firstW) =
        let
          val (off1, line1, col1) = advanceRaw (startOff, startLine, startCol, firstRaw, firstW)
          fun parseDecimal () =
            let
              val (intVal, restDigits, offD, lineD, colD) =
                scanDigits (10, isDigit, fn c => c - 48, off1, line1, col1, IntInf.fromInt (firstCp - 48))
              val intStr = String.str (Char.chr firstCp) ^ restDigits
            in
              (* Check for float: . followed by digit *)
              case peekConv (offD, lineD, colD) of
                SOME (46, rawDot, wDot) =>
                  let val (offAfterDot, lineAfterDot, colAfterDot) =
                        advanceRaw (offD, lineD, colD, rawDot, wDot)
                  in
                    case peekConv (offAfterDot, lineAfterDot, colAfterDot) of
                      SOME (d1, rawD1, wD1) =>
                        if isDigit d1 then
                          let
                            val (offF1, lineF1, colF1) =
                              advanceRaw (offAfterDot, lineAfterDot, colAfterDot, rawD1, wD1)
                            val (_, fracRest, offF, lineF, colF) =
                              scanDigits (10, isDigit, fn c => c - 48, offF1, lineF1, colF1, IntInf.fromInt 0)
                            val fracStr = String.str (Char.chr d1) ^ fracRest
                            (* Optional exponent [eE][+-]?d+ *)
                            val (expStr, offE, lineE, colE) =
                              case peekConv (offF, lineF, colF) of
                                SOME (ec, rawE, wE) =>
                                  if ec = 101 orelse ec = 69 then
                                    let
                                      val (oE1, lE1, cE1) = advanceRaw (offF, lineF, colF, rawE, wE)
                                      val (signStr, oE2, lE2, cE2) =
                                        case peekConv (oE1, lE1, cE1) of
                                          SOME (43, rs, ws) =>
                                            let val (oa, la, ca) = advanceRaw (oE1, lE1, cE1, rs, ws)
                                            in ("+", oa, la, ca) end
                                        | SOME (45, rs, ws) =>
                                            let val (oa, la, ca) = advanceRaw (oE1, lE1, cE1, rs, ws)
                                            in ("-", oa, la, ca) end
                                        | _ => ("", oE1, lE1, cE1)
                                    in
                                      case peekConv (oE2, lE2, cE2) of
                                        SOME (ed, rawEd, wEd) =>
                                          if isDigit ed then
                                            let
                                              val (oE3, lE3, cE3) = advanceRaw (oE2, lE2, cE2, rawEd, wEd)
                                              val (_, expRest, oE4, lE4, cE4) =
                                                scanDigits (10, isDigit, fn c => c - 48, oE3, lE3, cE3, IntInf.fromInt 0)
                                            in
                                              ("e" ^ signStr ^ String.str (Char.chr ed) ^ expRest, oE4, lE4, cE4)
                                            end
                                          else ("", offF, lineF, colF)
                                      | NONE => ("", offF, lineF, colF)
                                    end
                                  else ("", offF, lineF, colF)
                              | NONE => ("", offF, lineF, colF)
                            val fullFloatStr = intStr ^ "." ^ fracStr ^ expStr
                          in
                            case Real.fromString fullFloatStr of
                              SOME r =>
                                if Real.isFinite r then (T.TokFloat r, offE, lineE, colE)
                                else
                                  syntaxErr (file, startOff, offE, startLine, startCol,
                                             "float_overflow", "floating-point literal overflow")
                            | NONE =>
                                syntaxErr (file, startOff, offE, startLine, startCol,
                                           "invalid_number", "invalid floating-point literal")
                          end
                        else (T.TokInt intVal, offD, lineD, colD)
                    | NONE => (T.TokInt intVal, offD, lineD, colD)
                  end
              | SOME (114, rawR, wR) =>
                  if #rationals cfg then
                    let val (offAfterR, lineAfterR, colAfterR) =
                          advanceRaw (offD, lineD, colD, rawR, wR)
                    in
                      case peekConv (offAfterR, lineAfterR, colAfterR) of
                        SOME (d1, rawD1, wD1) =>
                          if isDigit d1 then
                            let
                              val (offR1, lineR1, colR1) =
                                advanceRaw (offAfterR, lineAfterR, colAfterR, rawD1, wD1)
                              val (denVal, _, offR2, lineR2, colR2) =
                                scanDigits (10, isDigit, fn c => c - 48, offR1, lineR1, colR1, IntInf.fromInt (d1 - 48))
                            in
                              if denVal = IntInf.fromInt 0 then
                                syntaxErr (file, startOff, offR2, startLine, startCol,
                                           "invalid_number", "rational literal with zero denominator")
                              else
                                let
                                  val g = gcdIntInf (intVal, denVal)
                                  val p = IntInf.div (intVal, g)
                                  val q = IntInf.div (denVal, g)
                                in
                                  if q = IntInf.fromInt 1 then
                                    (T.TokInt p, offR2, lineR2, colR2)
                                  else
                                    (T.TokRat (p, q), offR2, lineR2, colR2)
                                end
                            end
                          else (T.TokInt intVal, offD, lineD, colD)
                      | NONE => (T.TokInt intVal, offD, lineD, colD)
                    end
                  else (T.TokInt intVal, offD, lineD, colD)
              | _ => (T.TokInt intVal, offD, lineD, colD)
            end
        in
          if firstCp = 48 then
            case peekConv (off1, line1, col1) of
              SOME (39, rawSq, wSq) => (* 0'c *)
                let
                  val (off2, line2, col2) = advanceRaw (off1, line1, col1, rawSq, wSq)
                in
                  case peekConv (off2, line2, col2) of
                    NONE =>
                      syntaxErr (file, startOff, off2, startLine, startCol,
                                 "invalid_character_code", "unexpected end of input after 0'")
                  | SOME (cp1, raw1, w1) =>
                      if cp1 = 10 orelse cp1 = 13 orelse isDisallowedRawQuoted cp1 then
                        syntaxErr (file, off2, off2 + w1, line2, col2,
                                   "invalid_character_code", "invalid unescaped character in 0'c literal")
                      else if cp1 = 39 then
                        let val (off3, line3, col3) = advanceRaw (off2, line2, col2, raw1, w1) in
                          case peekConv (off3, line3, col3) of
                            SOME (39, raw2, w2) =>
                              let val (off4, line4, col4) = advanceRaw (off3, line3, col3, raw2, w2) in
                                (T.TokInt (IntInf.fromInt 39), off4, line4, col4)
                              end
                          | _ =>
                              (* ISO/IEC 13211-1 TC2 §6.4.4 permits unescaped `0''` alongside `0'''` and `0'\'`. *)
                              (T.TokInt (IntInf.fromInt 39), off3, line3, col3)
                        end
                      else if cp1 = 92 andalso #characterEscapes cfg then
                        let
                          val (off3, line3, col3) = advanceRaw (off2, line2, col2, raw1, w1)
                          val (cpOpt, off4, line4, col4) =
                            readEscape (off2, line2, col2, off3, line3, col3, false)
                        in
                          case cpOpt of
                            SOME v => (T.TokInt (IntInf.fromInt v), off4, line4, col4)
                          | NONE =>
                              syntaxErr (file, startOff, off4, startLine, startCol,
                                         "invalid_character_code", "empty escape in 0'c literal")
                        end
                      else
                        let val (off3, line3, col3) = advanceRaw (off2, line2, col2, raw1, w1) in
                          (T.TokInt (IntInf.fromInt cp1), off3, line3, col3)
                        end
                end
            | SOME (98, rawB, wB) => (* 0b... *)
                let val (off2, line2, col2) = advanceRaw (off1, line1, col1, rawB, wB) in
                  case peekConv (off2, line2, col2) of
                    SOME (d, rawD, wD) =>
                      if isBinDigit d then
                        let
                          val (off3, line3, col3) = advanceRaw (off2, line2, col2, rawD, wD)
                          val (v, _, off4, line4, col4) =
                            scanDigits (2, isBinDigit, fn c => c - 48, off3, line3, col3, IntInf.fromInt (d - 48))
                        in
                          (T.TokInt v, off4, line4, col4)
                        end
                      else parseDecimal ()
                  | NONE => parseDecimal ()
                end
            | SOME (111, rawO, wO) => (* 0o... *)
                let val (off2, line2, col2) = advanceRaw (off1, line1, col1, rawO, wO) in
                  case peekConv (off2, line2, col2) of
                    SOME (d, rawD, wD) =>
                      if isOctDigit d then
                        let
                          val (off3, line3, col3) = advanceRaw (off2, line2, col2, rawD, wD)
                          val (v, _, off4, line4, col4) =
                            scanDigits (8, isOctDigit, fn c => c - 48, off3, line3, col3, IntInf.fromInt (d - 48))
                        in
                          (T.TokInt v, off4, line4, col4)
                        end
                      else parseDecimal ()
                  | NONE => parseDecimal ()
                end
            | SOME (120, rawX, wX) => (* 0x... *)
                let val (off2, line2, col2) = advanceRaw (off1, line1, col1, rawX, wX) in
                  case peekConv (off2, line2, col2) of
                    SOME (d, rawD, wD) =>
                      (case hexVal d of
                         SOME hv =>
                           let
                             val (off3, line3, col3) = advanceRaw (off2, line2, col2, rawD, wD)
                             val (v, _, off4, line4, col4) =
                               scanDigits (16, isHexDigit, fn c => Option.valOf (hexVal c),
                                           off3, line3, col3, IntInf.fromInt hv)
                           in
                             (T.TokInt v, off4, line4, col4)
                           end
                       | NONE => parseDecimal ())
                  | NONE => parseDecimal ()
                end
            | _ => parseDecimal ()
          else
            parseDecimal ()
        end

      val (off0, line0, col0, hadLayout) =
        skipLayout (#offset st, #line st, #column st, false)
      val ctAllowed = not hadLayout andalso not (#atStart st)
    in
      case peekConv (off0, line0, col0) of
        NONE =>
          ({token = T.TokEof,
            span = {file = file, start = off0, stop = off0, line = line0, column = col0}},
           {text = text, offset = off0, line = line0, column = col0, atStart = false})
      | SOME (cp, rawCp, w) =>
          let
            fun finish (tok, offEnd, lineEnd, colEnd) =
              ({token = tok,
                span = {file = file, start = off0, stop = offEnd, line = line0, column = col0}},
               {text = text, offset = offEnd, line = lineEnd, column = colEnd, atStart = false})
          in
            if cp = 40 then (* ( *)
              let val (o1, l1, c1) = advanceRaw (off0, line0, col0, rawCp, w) in
                finish (if ctAllowed then T.TokOpenCT else T.TokOpen, o1, l1, c1)
              end
            else if cp = 41 then (* ) *)
              let val (o1, l1, c1) = advanceRaw (off0, line0, col0, rawCp, w) in
                finish (T.TokClose, o1, l1, c1)
              end
            else if cp = 91 then (* [ *)
              let val (o1, l1, c1) = advanceRaw (off0, line0, col0, rawCp, w) in
                finish (T.TokOpenList, o1, l1, c1)
              end
            else if cp = 93 then (* ] *)
              let val (o1, l1, c1) = advanceRaw (off0, line0, col0, rawCp, w) in
                finish (T.TokCloseList, o1, l1, c1)
              end
            else if cp = 123 then (* { *)
              let val (o1, l1, c1) = advanceRaw (off0, line0, col0, rawCp, w) in
                finish (if ctAllowed then T.TokOpenCurlyCT else T.TokOpenCurly, o1, l1, c1)
              end
            else if cp = 125 then (* } *)
              let val (o1, l1, c1) = advanceRaw (off0, line0, col0, rawCp, w) in
                finish (T.TokCloseCurly, o1, l1, c1)
              end
            else if cp = 44 then (* , *)
              let val (o1, l1, c1) = advanceRaw (off0, line0, col0, rawCp, w) in
                finish (T.TokComma, o1, l1, c1)
              end
            else if cp = 124 then (* | *)
              let val (o1, l1, c1) = advanceRaw (off0, line0, col0, rawCp, w) in
                finish (T.TokBar, o1, l1, c1)
              end
            else if cp = 33 then (* ! *)
              let val (o1, l1, c1) = advanceRaw (off0, line0, col0, rawCp, w) in
                finish (T.TokAtom ("!", false), o1, l1, c1)
              end
            else if cp = 59 then (* ; *)
              let val (o1, l1, c1) = advanceRaw (off0, line0, col0, rawCp, w) in
                finish (T.TokAtom (";", false), o1, l1, c1)
              end
            else if cp = 39 then (* 'quoted atom' *)
              let
                val (o1, l1, c1) = advanceRaw (off0, line0, col0, rawCp, w)
                val (s, o2, l2, c2) = readQuoted (39, "quoted_atom", off0, line0, col0, o1, l1, c1)
              in
                finish (T.TokAtom (s, true), o2, l2, c2)
              end
            else if cp = 34 then (* "double quoted" *)
              let
                val (o1, l1, c1) = advanceRaw (off0, line0, col0, rawCp, w)
                val (s, o2, l2, c2) = readQuoted (34, "double_quoted", off0, line0, col0, o1, l1, c1)
                val tok =
                  if #swiStrings cfg andalso #doubleQuotes cfg = DQSwiString then
                    T.TokString s
                  else
                    T.TokDoubleQuoted s
              in
                finish (tok, o2, l2, c2)
              end
            else if cp = 96 then (* `back quoted` *)
              let
                val (o1, l1, c1) = advanceRaw (off0, line0, col0, rawCp, w)
                val (s, o2, l2, c2) = readQuoted (96, "back_quoted", off0, line0, col0, o1, l1, c1)
              in
                finish (T.TokBackQuoted s, o2, l2, c2)
              end
            else if isDigit cp then
              finish (scanNumber (off0, line0, col0, cp, rawCp, w))
            else if isAtomStart (#unicodeIdentifiers cfg, cp) then
              let
                val (o1, l1, c1) = advanceRaw (off0, line0, col0, rawCp, w)
                fun loop (oo, ll, cc, chunks) =
                  case peekConv (oo, ll, cc) of
                    SOME (cp2, raw2, w2) =>
                      if isIdentCont (#unicodeIdentifiers cfg, cp2) then
                        let val (oa, la, ca) = advanceRaw (oo, ll, cc, raw2, w2) in
                          loop (oa, la, ca, Utf8.encode cp2 :: chunks)
                        end
                      else (String.concat (List.rev chunks), oo, ll, cc)
                  | NONE => (String.concat (List.rev chunks), oo, ll, cc)
                val (name, o2, l2, c2) = loop (o1, l1, c1, [Utf8.encode cp])
              in
                finish (T.TokAtom (name, false), o2, l2, c2)
              end
            else if isVarStart (#unicodeIdentifiers cfg, cp) then
              let
                val (o1, l1, c1) = advanceRaw (off0, line0, col0, rawCp, w)
                fun loop (oo, ll, cc, chunks) =
                  case peekConv (oo, ll, cc) of
                    SOME (cp2, raw2, w2) =>
                      if isIdentCont (#unicodeIdentifiers cfg, cp2) then
                        let val (oa, la, ca) = advanceRaw (oo, ll, cc, raw2, w2) in
                          loop (oa, la, ca, Utf8.encode cp2 :: chunks)
                        end
                      else (String.concat (List.rev chunks), oo, ll, cc)
                  | NONE => (String.concat (List.rev chunks), oo, ll, cc)
                val (name, o2, l2, c2) = loop (o1, l1, c1, [Utf8.encode cp])
              in
                finish (T.TokVar name, o2, l2, c2)
              end
            else if isGraphicChar cp then
              let
                val (o1, l1, c1) = advanceRaw (off0, line0, col0, rawCp, w)
                fun loop (oo, ll, cc, chunks) =
                  case peekConv (oo, ll, cc) of
                    SOME (cp2, raw2, w2) =>
                      if isGraphicChar cp2 then
                        let val (oa, la, ca) = advanceRaw (oo, ll, cc, raw2, w2) in
                          loop (oa, la, ca, Utf8.encode cp2 :: chunks)
                        end
                      else (String.concat (List.rev chunks), oo, ll, cc)
                  | NONE => (String.concat (List.rev chunks), oo, ll, cc)
                val (g, o2, l2, c2) = loop (o1, l1, c1, [Utf8.encode cp])
              in
                if g = "." then
                  case peekConv (o2, l2, c2) of
                    NONE => finish (T.TokEnd, o2, l2, c2)
                  | SOME (nextCp, _, _) =>
                      if isLayoutChar nextCp orelse nextCp = 37 then
                        finish (T.TokEnd, o2, l2, c2)
                      else
                        finish (T.TokAtom (".", false), o2, l2, c2)
                else
                  finish (T.TokAtom (g, false), o2, l2, c2)
              end
            else
              syntaxErr (file, off0, off0 + w, line0, col0,
                         "invalid_character",
                         "unexpected character U+" ^ StringCvt.padLeft #"0" 4 (Int.fmt StringCvt.HEX cp))
          end
    end

  fun tokenize (cfg, text) =
    let
      fun loop (st, acc) =
        let val (tok, st') = nextToken (cfg, st) in
          case #token tok of
            T.TokEof => List.rev (tok :: acc)
          | _ => loop (st', tok :: acc)
        end
    in
      loop (init text, [])
    end

  fun tokenizeString (cfg, file, src) =
    tokenize (cfg, S.text {file = file, bytes = src})
end
