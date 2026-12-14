(* Implements: SCM_LEXER *)
structure ScmLexer :> SCM_LEXER =
struct
  structure S = ScmSource
  structure D = ScmDialect

  datatype token_kind =
      TokLParen
    | TokRParen
    | TokLBrack
    | TokRBrack
    | TokVecOpen
    | TokBytevecOpen
    | TokDot
    | TokQuote
    | TokQuasiquote
    | TokUnquote
    | TokUnquoteSplicing
    | TokSyntax
    | TokQuasisyntax
    | TokUnsyntax
    | TokUnsyntaxSplicing
    | TokDatumComment
    | TokBool of bool
    | TokChar of int
    | TokString of string
    | TokIdent of string
    | TokNumber of string
    | TokLabelDef of int
    | TokLabelRef of int
    | TokEof

  type token = {kind : token_kind, span : S.span}

  exception LexError of S.span * string

  type state = {
    cfg : D.config,
    file : string,
    src : string,
    len : int,
    offset : int,
    line : int,
    col : int,
    foldCase : bool
  }

  fun posOf (st : state) : S.pos =
    {file = #file st, line = #line st, col = #col st, offset = #offset st}

  fun spanOf (p1 : S.pos, p2 : S.pos) : S.span =
    {start = p1, stop = p2}

  fun errAt (p1 : S.pos, p2 : S.pos, msg : string) =
    raise LexError (spanOf (p1, p2), msg)

  fun atEof (st : state) : bool =
    #offset st >= #len st

  fun peek (st : state) : (int * int) option =
    let
      val off = #offset st
      val n = #len st
    in
      if off >= n then NONE
      else
        let val b = Char.ord (String.sub (#src st, off)) in
          if b < 128 then SOME (b, 1)
          else
            case Utf8.decode (#src st, off) of
              SOME res => SOME res
            | NONE =>
                let
                  val p1 = posOf st
                  val p2 = {file = #file st, line = #line st, col = #col st + 1, offset = off + 1}
                in
                  errAt (p1, p2, "invalid UTF-8 byte sequence")
                end
        end
    end

  fun isLineEndingCp (std : D.std, cp : int) : bool =
    cp = 10 orelse cp = 13 orelse
    (std = D.R6rs andalso (cp = 0x85 orelse cp = 0x2028 orelse cp = 0x2029))

  fun isIntralineWs (std : D.std, cp : int) : bool =
    if cp = 32 orelse cp = 9 then true
    else if std = D.R6rs orelse std = D.R7rsSmall then
      cp > 127 andalso CodePoint.category cp = CodePoint.SpaceSeparator
    else false

  fun isWhitespace (std : D.std, cp : int) : bool =
    if cp = 32 orelse cp = 9 orelse cp = 10 orelse cp = 11 orelse cp = 12 orelse cp = 13 then true
    else if std = D.R6rs then
      cp = 0x85 orelse
      (cp > 127 andalso CodePoint.major (CodePoint.category cp) = CodePoint.Separator)
    else if std = D.R7rsSmall then
      cp > 127 andalso CodePoint.major (CodePoint.category cp) = CodePoint.Separator
    else false

  fun isDelimiter (std : D.std, cp : int) : bool =
    isWhitespace (std, cp)
    orelse cp = 40   (* ( *)
    orelse cp = 41   (* ) *)
    orelse cp = 34   (* " *)
    orelse cp = 59   (* ; *)
    orelse (std = D.R6rs andalso (cp = 91 orelse cp = 93)) (* [ ] *)
    orelse (std = D.R7rsSmall andalso cp = 124) (* | *)

  fun advance (st : state, cp : int, w : int) : state =
    let
      val off = #offset st
      val std = #std (#cfg st)
    in
      if cp = 13 then
        let
          val nextOff =
            if off + 1 < #len st andalso Char.ord (String.sub (#src st, off + 1)) = 10 then
              off + 2
            else
              off + 1
        in
          {cfg = #cfg st, file = #file st, src = #src st, len = #len st,
           offset = nextOff, line = #line st + 1, col = 1, foldCase = #foldCase st}
        end
      else if cp = 10 orelse (std = D.R6rs andalso (cp = 0x85 orelse cp = 0x2028 orelse cp = 0x2029)) then
        {cfg = #cfg st, file = #file st, src = #src st, len = #len st,
         offset = off + w, line = #line st + 1, col = 1, foldCase = #foldCase st}
      else
        {cfg = #cfg st, file = #file st, src = #src st, len = #len st,
         offset = off + w, line = #line st, col = #col st + 1, foldCase = #foldCase st}
    end

  fun setFoldCase (st : state, fc : bool) : state =
    {cfg = #cfg st, file = #file st, src = #src st, len = #len st,
     offset = #offset st, line = #line st, col = #col st, foldCase = fc}

  fun asciiLower (cp : int) : int =
    if cp >= 65 andalso cp <= 90 then cp + 32 else cp

  fun asciiLowerStr (s : string) : string =
    String.map (fn c =>
      let val n = Char.ord c in
        if n >= 65 andalso n <= 90 then Char.chr (n + 32) else c
      end) s

  fun hexDigitVal (cp : int) : int option =
    if cp >= 48 andalso cp <= 57 then SOME (cp - 48)
    else if cp >= 65 andalso cp <= 70 then SOME (cp - 55)
    else if cp >= 97 andalso cp <= 102 then SOME (cp - 87)
    else NONE

  fun isDigit (cp : int) : bool = cp >= 48 andalso cp <= 57

  fun isDigitRadix (r : int, cp : int) : bool =
    case r of
      2 => cp = 48 orelse cp = 49
    | 8 => cp >= 48 andalso cp <= 55
    | 10 => cp >= 48 andalso cp <= 57
    | 16 => Option.isSome (hexDigitVal cp)
    | _ => false

  fun isSpecialInitial (cp : int) : bool =
    cp = 33 (* ! *) orelse cp = 36 (* $ *) orelse cp = 37 (* % *) orelse
    cp = 38 (* & *) orelse cp = 42 (* * *) orelse cp = 47 (* / *) orelse
    cp = 58 (* : *) orelse cp = 60 (* < *) orelse cp = 61 (* = *) orelse
    cp = 62 (* > *) orelse cp = 63 (* ? *) orelse cp = 94 (* ^ *) orelse
    cp = 95 (* _ *) orelse cp = 126 (* ~ *)

  fun isAsciiLetter (cp : int) : bool =
    (cp >= 65 andalso cp <= 90) orelse (cp >= 97 andalso cp <= 122)

  fun isUnicodeConstituent (cp : int) : bool =
    if cp <= 127 then isAsciiLetter cp
    else
      case CodePoint.category cp of
        CodePoint.UppercaseLetter => true
      | CodePoint.LowercaseLetter => true
      | CodePoint.TitlecaseLetter => true
      | CodePoint.ModifierLetter => true
      | CodePoint.OtherLetter => true
      | CodePoint.NonspacingMark => true
      | CodePoint.LetterNumber => true
      | CodePoint.OtherNumber => true
      | CodePoint.DashPunctuation => true
      | CodePoint.ConnectorPunctuation => true
      | CodePoint.OtherPunctuation => true
      | CodePoint.CurrencySymbol => true
      | CodePoint.MathSymbol => true
      | CodePoint.ModifierSymbol => true
      | CodePoint.OtherSymbol => true
      | CodePoint.PrivateUse => true
      | _ => false

  fun isUnicodeSubseqExtra (cp : int) : bool =
    if cp <= 127 then false
    else
      case CodePoint.category cp of
        CodePoint.DecimalNumber => true
      | CodePoint.SpacingMark => true
      | CodePoint.EnclosingMark => true
      | _ => false

  fun isIdentInitial (std : D.std, cp : int) : bool =
    case std of
      D.Ieee1178 => isAsciiLetter cp orelse isSpecialInitial cp
    | D.R4rs => isAsciiLetter cp orelse isSpecialInitial cp
    | D.R5rs => isAsciiLetter cp orelse isSpecialInitial cp
    | D.R6rs => isUnicodeConstituent cp orelse isSpecialInitial cp
    | D.R7rsSmall => isUnicodeConstituent cp orelse isSpecialInitial cp

  fun isSpecialSubseq (cp : int) : bool =
    cp = 43 (* + *) orelse cp = 45 (* - *) orelse cp = 46 (* . *) orelse cp = 64 (* @ *)

  fun isIdentSubseq (std : D.std, cp : int) : bool =
    case std of
      D.Ieee1178 => isIdentInitial (std, cp) orelse isDigit cp orelse isSpecialSubseq cp
    | D.R4rs => isIdentInitial (std, cp) orelse isDigit cp orelse isSpecialSubseq cp
    | D.R5rs => isIdentInitial (std, cp) orelse isDigit cp orelse isSpecialSubseq cp
    | D.R6rs =>
        isIdentInitial (std, cp) orelse isDigit cp orelse isSpecialSubseq cp
        orelse isUnicodeSubseqExtra cp
    | D.R7rsSmall =>
        isIdentInitial (std, cp) orelse isDigit cp orelse isSpecialSubseq cp
        orelse isUnicodeSubseqExtra cp

  fun isCharLetter (std : D.std, cp : int) : bool =
    if isAsciiLetter cp then true
    else if std = D.R6rs orelse std = D.R7rsSmall then
      cp > 127 andalso CodePoint.major (CodePoint.category cp) = CodePoint.Letter
    else false

  (* ---- Numeric lexical grammar validation ---- *)

  fun isExpMarker (c : char) : bool =
    let val n = asciiLower (Char.ord c) in
      n = 101 (* e *) orelse n = 115 (* s *) orelse n = 102 (* f *) orelse
      n = 100 (* d *) orelse n = 108 (* l *)
    end

  fun parseNumberSyntax (std : D.std, s : string) : bool =
    let
      val n = String.size s
      val allowHash = not (std = D.R6rs orelse std = D.R7rsSmall)
      val allowInfnan = D.supportsInfnan std
      val allowWidth = (std = D.R6rs)

      fun charAt i = String.sub (s, i)

      fun parsePrefix (i, radixOpt, exactOpt, count) =
        if count < 2 andalso i + 1 < n andalso charAt i = #"#" then
          let val c = asciiLower (Char.ord (charAt (i + 1))) in
            if c = 101 (* e *) orelse c = 105 (* i *) then
              case exactOpt of
                NONE => parsePrefix (i + 2, radixOpt, SOME c, count + 1)
              | SOME _ => NONE
            else if c = 98 (* b *) then
              case radixOpt of NONE => parsePrefix (i + 2, SOME 2, exactOpt, count + 1) | SOME _ => NONE
            else if c = 111 (* o *) then
              case radixOpt of NONE => parsePrefix (i + 2, SOME 8, exactOpt, count + 1) | SOME _ => NONE
            else if c = 100 (* d *) then
              case radixOpt of NONE => parsePrefix (i + 2, SOME 10, exactOpt, count + 1) | SOME _ => NONE
            else if c = 120 (* x *) then
              case radixOpt of NONE => parsePrefix (i + 2, SOME 16, exactOpt, count + 1) | SOME _ => NONE
            else NONE
          end
        else SOME (i, Option.getOpt (radixOpt, 10))

      fun scanDigits (r, i) =
        if i < n andalso isDigitRadix (r, Char.ord (charAt i)) then
          scanDigits (r, i + 1)
        else i

      fun scanHashes i =
        if allowHash andalso i < n andalso charAt i = #"#" then scanHashes (i + 1)
        else i

      fun parseWidth i =
        if allowWidth andalso i < n andalso charAt i = #"|" then
          let val j = scanDigits (10, i + 1) in
            if j > i + 1 then SOME j else NONE
          end
        else SOME i

      fun parseSuffix i =
        if i < n andalso isExpMarker (charAt i) then
          let
            val j =
              if i + 1 < n andalso (charAt (i + 1) = #"+" orelse charAt (i + 1) = #"-") then
                i + 2
              else i + 1
            val k = scanDigits (10, j)
          in
            if k > j then SOME k else NONE
          end
        else SOME i

      fun parseInfnan i =
        if not allowInfnan then NONE
        else if i + 6 <= n then
          let val sub = asciiLowerStr (String.substring (s, i, 6)) in
            if sub = "+inf.0" orelse sub = "-inf.0" orelse sub = "+nan.0" orelse sub = "-nan.0" then
              SOME (i + 6)
            else NONE
          end
        else NONE

      fun parseUReal (r, i) =
        if i >= n then NONE
        else if charAt i = #"." then
          if r <> 10 then NONE
          else
            let val j = scanDigits (10, i + 1) in
              if j = i + 1 then NONE
              else
                let val k = scanHashes j in
                  case parseSuffix k of
                    NONE => NONE
                  | SOME m => parseWidth m
                end
            end
        else
          let val j = scanDigits (r, i) in
            if j = i then NONE
            else
              let
                val k = scanHashes j
                val hadHash = k > j
              in
                if k < n andalso charAt k = #"/" then
                  let
                    val d1 = scanDigits (r, k + 1)
                  in
                    if d1 = k + 1 then NONE else SOME (scanHashes d1)
                  end
                else if k < n andalso charAt k = #"." then
                  if r <> 10 then NONE
                  else
                    let
                      val d1 = if hadHash then k + 1 else scanDigits (10, k + 1)
                      val h1 = scanHashes d1
                    in
                      case parseSuffix h1 of
                        NONE => NONE
                      | SOME m => parseWidth m
                    end
                else if k < n andalso isExpMarker (charAt k) then
                  if r <> 10 then NONE
                  else
                    (case parseSuffix k of
                       NONE => NONE
                     | SOME m => parseWidth m)
                else if allowWidth andalso k < n andalso charAt k = #"|" then
                  if r <> 10 then NONE else parseWidth k
                else SOME k
              end
          end

      (* Returns SOME (endIdx, hadSign) *)
      fun parseReal (r, i) =
        case parseInfnan i of
          SOME j => SOME (j, true)
        | NONE =>
            let
              val (hadSign, j) =
                if i < n andalso (charAt i = #"+" orelse charAt i = #"-") then (true, i + 1)
                else (false, i)
            in
              case parseUReal (r, j) of
                SOME k => SOME (k, hadSign)
              | NONE => NONE
            end
    in
      case parsePrefix (0, NONE, NONE, 0) of
        NONE => false
      | SOME (start, r) =>
          if start >= n then false
          else
            case parseReal (r, start) of
              SOME (j, hadSign) =>
                if j = n then true
                else if (charAt j = #"i" orelse charAt j = #"I") andalso j + 1 = n then
                  hadSign
                else if charAt j = #"@" then
                  (case parseReal (r, j + 1) of
                     SOME (k, _) => k = n
                   | NONE => false)
                else if (charAt j = #"+" orelse charAt j = #"-") andalso n >= 1 andalso
                        (charAt (n - 1) = #"i" orelse charAt (n - 1) = #"I") then
                  if j + 2 = n then true
                  else
                    case parseInfnan j of
                      SOME k => k = n - 1
                    | NONE =>
                        (case parseUReal (r, j + 1) of
                           SOME k => k = n - 1
                         | NONE => false)
                else false
            | NONE =>
                (* Handle +i / -i *)
                start + 2 = n
                andalso (charAt start = #"+" orelse charAt start = #"-")
                andalso (charAt (start + 1) = #"i" orelse charAt (start + 1) = #"I")
    end

  fun isValidNumber (std : D.std, s : string) : bool =
    parseNumberSyntax (std, s)

  fun isValidBareIdent (std : D.std, s : string) : bool =
    let
      val cps = Utf8.explode s
    in
      case cps of
        [] => false
      | [46] => false (* "." alone *)
      | [43] => true  (* "+" *)
      | [45] => true  (* "-" *)
      | [46, 46, 46] => true (* "..." *)
      | c0 :: rest =>
          if std = D.R6rs then
            if c0 = 45 (* - *) then
              case rest of
                62 :: tail => List.all (fn c => isIdentSubseq (std, c)) tail (* ->... *)
              | _ => false
            else
              isIdentInitial (std, c0) andalso List.all (fn c => isIdentSubseq (std, c)) rest
          else if std = D.R7rsSmall then
            let
              fun isSignSubseq c = isIdentInitial (std, c) orelse c = 43 orelse c = 45 orelse c = 64
              fun isDotSubseq c = isSignSubseq c orelse c = 46
              fun allSubseq cs = List.all (fn c => isIdentSubseq (std, c)) cs
            in
              if c0 = 43 orelse c0 = 45 then
                case rest of
                  [] => true
                | 46 :: c2 :: tail => isDotSubseq c2 andalso allSubseq tail
                | c1 :: tail => isSignSubseq c1 andalso allSubseq tail
              else if c0 = 46 then
                case rest of
                  [] => false
                | c1 :: tail => isDotSubseq c1 andalso allSubseq tail
              else
                isIdentInitial (std, c0) andalso allSubseq rest
            end
          else
            (* IEEE / R4RS / R5RS *)
            isIdentInitial (std, c0) andalso List.all (fn c => isIdentSubseq (std, c)) rest
    end

  (* ---- Lexer implementation ---- *)

  fun init (cfg : D.config, file : string, src : string) : state =
    {cfg = cfg,
     file = file,
     src = src,
     len = String.size src,
     offset = 0,
     line = 1,
     col = 1,
     foldCase = D.isCaseFoldDefault (#std cfg)}

  fun isFoldCase (st : state) : bool = #foldCase st

  fun skipLineComment (st : state) : state =
    let val std = #std (#cfg st) in
      case peek st of
        NONE => st
      | SOME (cp, w) =>
          if isLineEndingCp (std, cp) then advance (st, cp, w)
          else skipLineComment (advance (st, cp, w))
    end

  fun skipBlockComment (openPos : S.pos, st : state, depth : int) : state =
    if depth = 0 then st
    else
      case peek st of
        NONE => errAt (openPos, posOf st, "unterminated block comment #|")
      | SOME (cp, w) =>
          if cp = 35 (* # *) then
            let val st1 = advance (st, cp, w) in
              case peek st1 of
                SOME (124 (* | *), w2) => skipBlockComment (openPos, advance (st1, 124, w2), depth + 1)
              | _ => skipBlockComment (openPos, st1, depth)
            end
          else if cp = 124 (* | *) then
            let val st1 = advance (st, cp, w) in
              case peek st1 of
                SOME (35 (* # *), w2) => skipBlockComment (openPos, advance (st1, 35, w2), depth - 1)
              | _ => skipBlockComment (openPos, st1, depth)
            end
          else
            skipBlockComment (openPos, advance (st, cp, w), depth)

  fun readHexEscape (startPos : S.pos, st : state, requireSemi : bool) : int * state =
    let
      fun loop (s, acc, digits) =
        case peek s of
          NONE =>
            if requireSemi then errAt (startPos, posOf s, "unterminated hex escape \\x...")
            else if digits = 0 then errAt (startPos, posOf s, "empty hex character literal")
            else (acc, s)
        | SOME (cp, w) =>
            if requireSemi andalso cp = 59 (* ; *) then
              if digits = 0 then errAt (startPos, posOf (advance (s, cp, w)), "empty hex escape \\x;")
              else (acc, advance (s, cp, w))
            else
              case hexDigitVal cp of
                SOME d =>
                  if acc > 0x10FFFF then
                    errAt (startPos, posOf (advance (s, cp, w)), "hex escape out of Unicode scalar range")
                  else
                    loop (advance (s, cp, w), acc * 16 + d, digits + 1)
              | NONE =>
                  if requireSemi then
                    errAt (startPos, posOf (advance (s, cp, w)), "invalid character in \\x...; hex escape")
                  else if isDelimiter (#std (#cfg s), cp) then
                    if digits = 0 then errAt (startPos, posOf s, "empty hex character literal")
                    else (acc, s)
                  else
                    errAt (startPos, posOf (advance (s, cp, w)), "invalid hex digit in #\\x character literal")
      val (u, st') = loop (st, 0, 0)
    in
      if Utf8.isScalar u then (u, st')
      else errAt (startPos, posOf st', "hex escape is not a Unicode scalar value")
    end

  fun scanString (startPos : S.pos, st : state) : token * state =
    let
      val std = #std (#cfg st)
      val buf = CharBuf.new 32
      fun pushCp cp = CharBuf.pushString (buf, Utf8.encode cp)

      fun skipLineCont s =
        case peek s of
          NONE => errAt (startPos, posOf s, "unterminated string literal")
        | SOME (cp, w) =>
            if isIntralineWs (std, cp) then skipLineCont (advance (s, cp, w))
            else if isLineEndingCp (std, cp) then skipTrailingWs (advance (s, cp, w))
            else errAt (startPos, posOf (advance (s, cp, w)), "invalid string escape")
      and skipTrailingWs s =
        case peek s of
          NONE => s
        | SOME (cp, w) =>
            if isIntralineWs (std, cp) then skipTrailingWs (advance (s, cp, w))
            else s

      fun loop s =
        case peek s of
          NONE => errAt (startPos, posOf s, "unterminated string literal")
        | SOME (34 (* " *), w) =>
            let val s' = advance (s, 34, w) in
              ({kind = TokString (CharBuf.contents buf), span = spanOf (startPos, posOf s')}, s')
            end
        | SOME (92 (* \ *), w) =>
            let
              val escStart = posOf s
              val s1 = advance (s, 92, w)
            in
              case peek s1 of
                NONE => errAt (startPos, posOf s1, "unterminated string escape")
              | SOME (cp, w2) =>
                  if cp = 34 (* " *) orelse cp = 92 (* \ *) then
                    (pushCp cp; loop (advance (s1, cp, w2)))
                  else if std = D.Ieee1178 orelse std = D.R4rs orelse std = D.R5rs then
                    errAt (escStart, posOf (advance (s1, cp, w2)), "unsupported string escape in " ^ D.stdName std)
                  else if cp = 97 (* a *) then (pushCp 7; loop (advance (s1, cp, w2)))
                  else if cp = 98 (* b *) then (pushCp 8; loop (advance (s1, cp, w2)))
                  else if cp = 116 (* t *) then (pushCp 9; loop (advance (s1, cp, w2)))
                  else if cp = 110 (* n *) then (pushCp 10; loop (advance (s1, cp, w2)))
                  else if cp = 114 (* r *) then (pushCp 13; loop (advance (s1, cp, w2)))
                  else if cp = 118 (* v *) then
                    if std = D.R6rs then (pushCp 11; loop (advance (s1, cp, w2)))
                    else errAt (escStart, posOf (advance (s1, cp, w2)), "unsupported \\v escape in " ^ D.stdName std)
                  else if cp = 102 (* f *) then
                    if std = D.R6rs then (pushCp 12; loop (advance (s1, cp, w2)))
                    else errAt (escStart, posOf (advance (s1, cp, w2)), "unsupported \\f escape in " ^ D.stdName std)
                  else if cp = 124 (* | *) then
                    if std = D.R7rsSmall then (pushCp 124; loop (advance (s1, cp, w2)))
                    else errAt (escStart, posOf (advance (s1, cp, w2)), "unsupported \\| escape in " ^ D.stdName std)
                  else if cp = 120 (* x *) then
                    let val (u, s2) = readHexEscape (escStart, advance (s1, cp, w2), true) in
                      pushCp u; loop s2
                    end
                  else if isIntralineWs (std, cp) orelse isLineEndingCp (std, cp) then
                    loop (skipLineCont s1)
                  else
                    errAt (escStart, posOf (advance (s1, cp, w2)), "invalid string escape")
            end
        | SOME (cp, w) =>
            if (std = D.R6rs orelse std = D.R7rsSmall) andalso isLineEndingCp (std, cp) then
              (pushCp 10; loop (advance (s, cp, w)))
            else
              (pushCp cp; loop (advance (s, cp, w)))
    in
      loop st
    end

  fun scanPipeSymbol (startPos : S.pos, st : state) : token * state =
    let
      val buf = CharBuf.new 32
      fun pushCp cp = CharBuf.pushString (buf, Utf8.encode cp)
      fun loop s =
        case peek s of
          NONE => errAt (startPos, posOf s, "unterminated |...| symbol")
        | SOME (124 (* | *), w) =>
            let val s' = advance (s, 124, w) in
              ({kind = TokIdent (CharBuf.contents buf), span = spanOf (startPos, posOf s')}, s')
            end
        | SOME (92 (* \ *), w) =>
            let
              val escStart = posOf s
              val s1 = advance (s, 92, w)
            in
              case peek s1 of
                NONE => errAt (startPos, posOf s1, "unterminated escape in |...| symbol")
              | SOME (cp, w2) =>
                  if cp = 97 (* a *) then (pushCp 7; loop (advance (s1, cp, w2)))
                  else if cp = 98 (* b *) then (pushCp 8; loop (advance (s1, cp, w2)))
                  else if cp = 116 (* t *) then (pushCp 9; loop (advance (s1, cp, w2)))
                  else if cp = 110 (* n *) then (pushCp 10; loop (advance (s1, cp, w2)))
                  else if cp = 114 (* r *) then (pushCp 13; loop (advance (s1, cp, w2)))
                  else if cp = 124 (* | *) then (pushCp 124; loop (advance (s1, cp, w2)))
                  else if cp = 92 (* \ *) then (pushCp 92; loop (advance (s1, cp, w2)))
                  else if cp = 120 (* x *) then
                    let val (u, s2) = readHexEscape (escStart, advance (s1, cp, w2), true) in
                      pushCp u; loop s2
                    end
                  else
                    errAt (escStart, posOf (advance (s1, cp, w2)), "invalid escape in |...| symbol")
            end
        | SOME (cp, w) =>
            if isLineEndingCp (D.R7rsSmall, cp) then
              (pushCp 10; loop (advance (s, cp, w)))
            else
              (pushCp cp; loop (advance (s, cp, w)))
    in
      loop st
    end

  fun scanNonDelimWord (std : D.std, st : state) : string * state =
    let
      val buf = CharBuf.new 16
      fun loop s =
        case peek s of
          NONE => (CharBuf.contents buf, s)
        | SOME (cp, w) =>
            if isDelimiter (std, cp) then (CharBuf.contents buf, s)
            else (CharBuf.pushString (buf, Utf8.encode cp); loop (advance (s, cp, w)))
    in
      loop st
    end

  fun lookupCharName (std : D.std, foldCase : bool, word : string) : int option =
    let
      val key =
        case std of
          D.Ieee1178 => asciiLowerStr word
        | D.R4rs => asciiLowerStr word
        | D.R5rs => asciiLowerStr word
        | _ => if foldCase then CaseFold.foldString word else word
    in
      case std of
        D.Ieee1178 =>
          (case key of "space" => SOME 32 | "newline" => SOME 10 | _ => NONE)
      | D.R4rs =>
          (case key of "space" => SOME 32 | "newline" => SOME 10 | _ => NONE)
      | D.R5rs =>
          (case key of "space" => SOME 32 | "newline" => SOME 10 | _ => NONE)
      | D.R6rs =>
          (case key of
             "nul" => SOME 0
           | "alarm" => SOME 7
           | "backspace" => SOME 8
           | "tab" => SOME 9
           | "linefeed" => SOME 10
           | "newline" => SOME 10
           | "vtab" => SOME 11
           | "page" => SOME 12
           | "return" => SOME 13
           | "esc" => SOME 27
           | "space" => SOME 32
           | "delete" => SOME 127
           | _ => NONE)
      | D.R7rsSmall =>
          (case key of
             "alarm" => SOME 7
           | "backspace" => SOME 8
           | "delete" => SOME 127
           | "escape" => SOME 27
           | "newline" => SOME 10
           | "null" => SOME 0
           | "return" => SOME 13
           | "space" => SOME 32
           | "tab" => SOME 9
           | _ => NONE)
    end

  fun scanChar (startPos : S.pos, st : state) : token * state =
    let
      val std = #std (#cfg st)
    in
      case peek st of
        NONE => errAt (startPos, posOf st, "incomplete character literal #\\")
      | SOME (cp, w) =>
          let val st1 = advance (st, cp, w) in
            if isCharLetter (std, cp) then
              case peek st1 of
                NONE => ({kind = TokChar cp, span = spanOf (startPos, posOf st1)}, st1)
              | SOME (cp2, _) =>
                  if isDelimiter (std, cp2) then
                    ({kind = TokChar cp, span = spanOf (startPos, posOf st1)}, st1)
                  else
                    let
                      val (rest, st2) = scanNonDelimWord (std, st1)
                      val word = Utf8.encode cp ^ rest
                    in
                      if (std = D.R6rs orelse std = D.R7rsSmall) andalso cp = 120 (* x *) then
                        let val (u, stHex) = readHexEscape (startPos, st1, false) in
                          if #offset stHex <> #offset st2 then
                            errAt (startPos, posOf st2, "invalid #\\x character literal: #\\" ^ word)
                          else
                            ({kind = TokChar u, span = spanOf (startPos, posOf st2)}, st2)
                        end
                      else
                        case lookupCharName (std, #foldCase st, word) of
                          SOME c => ({kind = TokChar c, span = spanOf (startPos, posOf st2)}, st2)
                        | NONE => errAt (startPos, posOf st2, "unknown character name #\\" ^ word)
                    end
            else
              ({kind = TokChar cp, span = spanOf (startPos, posOf st1)}, st1)
          end
    end

  fun scanBareLexeme (startPos : S.pos, st : state) : token * state =
    let
      val std = #std (#cfg st)
      val rawBuf = CharBuf.new 16
      val decBuf = CharBuf.new 16
      (* Track each logical element in R6RS to validate \x...; as <initial>/<subsequent>. *)
      datatype elem = PlainCp of int | HexEsc of int
      val elems : elem list ref = ref []
      val sawEsc = ref false

      fun loop s =
        case peek s of
          NONE => s
        | SOME (cp, w) =>
            if isDelimiter (std, cp) then s
            else if std = D.R6rs andalso cp = 92 (* \ *) then
              let
                val escPos = posOf s
                val s1 = advance (s, 92, w)
              in
                case peek s1 of
                  SOME (120 (* x *), w2) =>
                    let
                      val (u, s2) = readHexEscape (escPos, advance (s1, 120, w2), true)
                    in
                      sawEsc := true;
                      CharBuf.pushString (decBuf, Utf8.encode u);
                      elems := HexEsc u :: !elems;
                      loop s2
                    end
                | _ => errAt (escPos, posOf s1, "invalid inline escape in identifier")
              end
            else
              let val utf = Utf8.encode cp in
                CharBuf.pushString (rawBuf, utf);
                CharBuf.pushString (decBuf, utf);
                elems := PlainCp cp :: !elems;
                loop (advance (s, cp, w))
              end

      val stEnd = loop st
      val raw = CharBuf.contents rawBuf
      val decoded = CharBuf.contents decBuf
      val sp = spanOf (startPos, posOf stEnd)

      fun validR6rsElems [] = false
        | validR6rsElems [PlainCp 43] = true
        | validR6rsElems [PlainCp 45] = true
        | validR6rsElems [PlainCp 46, PlainCp 46, PlainCp 46] = true
        | validR6rsElems (PlainCp 45 :: PlainCp 62 :: rest) =
            List.all (fn HexEsc _ => true | PlainCp c => isIdentSubseq (D.R6rs, c)) rest
        | validR6rsElems (e0 :: rest) =
            let
              val initOk = case e0 of HexEsc _ => true | PlainCp c => isIdentInitial (D.R6rs, c)
              val restOk = List.all (fn HexEsc _ => true | PlainCp c => isIdentSubseq (D.R6rs, c)) rest
            in
              initOk andalso restOk
            end

      fun foldIdent s =
        if #foldCase st then CaseFold.foldString s else s
    in
      if !sawEsc then
        if validR6rsElems (List.rev (!elems)) then
          ({kind = TokIdent (foldIdent decoded), span = sp}, stEnd)
        else
          errAt (startPos, posOf stEnd, "invalid identifier")
      else if raw = "." then
        ({kind = TokDot, span = sp}, stEnd)
      else if isValidNumber (std, raw) then
        ({kind = TokNumber raw, span = sp}, stEnd)
      else if isValidBareIdent (std, decoded) then
        ({kind = TokIdent (foldIdent decoded), span = sp}, stEnd)
      else
        errAt (startPos, posOf stEnd, "invalid lexical token: " ^ raw)
    end

  fun scanLabelOrNumber (startPos : S.pos, stHash : state, stAfterHash : state) : token * state =
    let
      val std = #std (#cfg stHash)
      val buf = CharBuf.new 16
      fun loop s =
        case peek s of
          NONE => errAt (startPos, posOf s, "invalid # datum label syntax")
        | SOME (cp, w) =>
            if isDigit cp then
              (CharBuf.pushChar (buf, Char.chr cp); loop (advance (s, cp, w)))
            else if cp = 61 (* = *) then
              if not (D.supportsDatumLabels std) then
                errAt (startPos, posOf (advance (s, cp, w)), "datum labels #n= are only supported in r7rs-small")
              else
                case Int.fromString (CharBuf.contents buf) of
                  SOME id =>
                    let val s' = advance (s, cp, w) in
                      ({kind = TokLabelDef id, span = spanOf (startPos, posOf s')}, s')
                    end
                | NONE => errAt (startPos, posOf s, "datum label index out of range")
            else if cp = 35 (* # *) then
              if not (D.supportsDatumLabels std) then
                errAt (startPos, posOf (advance (s, cp, w)), "datum labels #n# are only supported in r7rs-small")
              else
                let val s' = advance (s, cp, w) in
                  case peek s' of
                    SOME (cpNext, _) =>
                      if not (isDelimiter (std, cpNext)) then
                        errAt (startPos, posOf (advance (s', cpNext, 1)), "datum label #n# must be followed by a delimiter")
                      else
                        (case Int.fromString (CharBuf.contents buf) of
                           SOME id => ({kind = TokLabelRef id, span = spanOf (startPos, posOf s')}, s')
                         | NONE => errAt (startPos, posOf s', "datum label index out of range"))
                  | NONE =>
                      (case Int.fromString (CharBuf.contents buf) of
                         SOME id => ({kind = TokLabelRef id, span = spanOf (startPos, posOf s')}, s')
                       | NONE => errAt (startPos, posOf s', "datum label index out of range"))
                end
            else
              errAt (startPos, posOf s, "invalid # syntax")
    in
      loop stAfterHash
    end

  fun scanHash (startPos : S.pos, stHash : state) : token option * state =
    let
      val std = #std (#cfg stHash)
      val st1 = advance (stHash, 35, 1)
    in
      case peek st1 of
        NONE => errAt (startPos, posOf st1, "unexpected # at end of input")
      | SOME (cp, w) =>
          if cp = 40 (* ( *) then
            let val st2 = advance (st1, cp, w) in
              (SOME {kind = TokVecOpen, span = spanOf (startPos, posOf st2)}, st2)
            end
          else if cp = 124 (* | *) then
            if D.supportsBlockComments std then
              (NONE, skipBlockComment (startPos, advance (st1, cp, w), 1))
            else
              errAt (startPos, posOf (advance (st1, cp, w)), "block comments #|...|# are not supported in " ^ D.stdName std)
          else if cp = 59 (* ; *) then
            if D.supportsDatumComments std then
              let val st2 = advance (st1, cp, w) in
                (SOME {kind = TokDatumComment, span = spanOf (startPos, posOf st2)}, st2)
              end
            else
              errAt (startPos, posOf (advance (st1, cp, w)), "datum comments #; are not supported in " ^ D.stdName std)
          else if cp = 92 (* \ *) then
            let val (t, s) = scanChar (startPos, advance (st1, cp, w)) in
              (SOME t, s)
            end
          else if cp = 39 (* ' *) then
            if std = D.R6rs then
              let val st2 = advance (st1, cp, w) in
                (SOME {kind = TokSyntax, span = spanOf (startPos, posOf st2)}, st2)
              end
            else errAt (startPos, posOf (advance (st1, cp, w)), "#' syntax abbreviation is only supported in r6rs")
          else if cp = 96 (* backquote *) then
            if std = D.R6rs then
              let val st2 = advance (st1, cp, w) in
                (SOME {kind = TokQuasisyntax, span = spanOf (startPos, posOf st2)}, st2)
              end
            else errAt (startPos, posOf (advance (st1, cp, w)), "#` quasisyntax abbreviation is only supported in r6rs")
          else if cp = 44 (* , *) then
            if std = D.R6rs then
              let val st2 = advance (st1, cp, w) in
                case peek st2 of
                  SOME (64 (* @ *), w2) =>
                    let val st3 = advance (st2, 64, w2) in
                      (SOME {kind = TokUnsyntaxSplicing, span = spanOf (startPos, posOf st3)}, st3)
                    end
                | _ => (SOME {kind = TokUnsyntax, span = spanOf (startPos, posOf st2)}, st2)
              end
            else errAt (startPos, posOf (advance (st1, cp, w)), "#, unsyntax abbreviation is only supported in r6rs")
          else if cp = 33 (* ! *) then
            let
              val (word, st2) = scanNonDelimWord (std, advance (st1, cp, w))
            in
              if word = "fold-case" then
                if std = D.R6rs orelse std = D.R7rsSmall then
                  (NONE, setFoldCase (st2, true))
                else
                  errAt (startPos, posOf st2, "#!fold-case is not supported in " ^ D.stdName std)
              else if word = "no-fold-case" then
                if std = D.R6rs orelse std = D.R7rsSmall then
                  (NONE, setFoldCase (st2, false))
                else
                  errAt (startPos, posOf st2, "#!no-fold-case is not supported in " ^ D.stdName std)
              else if word = "r6rs" then
                if std = D.R6rs then
                  (NONE, setFoldCase (st2, false))
                else
                  errAt (startPos, posOf st2, "#!r6rs is only supported in r6rs")
              else
                errAt (startPos, posOf st2, "unknown directive #!" ^ word)
            end
          else if isDigit cp then
            let val (t, s) = scanLabelOrNumber (startPos, stHash, st1) in
              (SOME t, s)
            end
          else
            let
              val (rest, st2) = scanNonDelimWord (std, st1)
              val full = "#" ^ rest
              val low = asciiLowerStr rest
            in
              if low = "t" then
                (SOME {kind = TokBool true, span = spanOf (startPos, posOf st2)}, st2)
              else if low = "f" then
                (SOME {kind = TokBool false, span = spanOf (startPos, posOf st2)}, st2)
              else if low = "true" then
                if D.supportsLongBool std then
                  (SOME {kind = TokBool true, span = spanOf (startPos, posOf st2)}, st2)
                else
                  errAt (startPos, posOf st2, "#true is only supported in r7rs-small")
              else if low = "false" then
                if D.supportsLongBool std then
                  (SOME {kind = TokBool false, span = spanOf (startPos, posOf st2)}, st2)
                else
                  errAt (startPos, posOf st2, "#false is only supported in r7rs-small")
              else if rest = "u8" then
                (case peek st2 of
                   SOME (40 (* ( *), w2) =>
                     if std = D.R7rsSmall then
                       let val st3 = advance (st2, 40, w2) in
                         (SOME {kind = TokBytevecOpen, span = spanOf (startPos, posOf st3)}, st3)
                       end
                     else errAt (startPos, posOf (advance (st2, 40, w2)), "#u8( bytevector syntax is only supported in r7rs-small")
                 | _ => errAt (startPos, posOf st2, "invalid #u8 syntax"))
              else if rest = "vu8" then
                (case peek st2 of
                   SOME (40 (* ( *), w2) =>
                     if std = D.R6rs then
                       let val st3 = advance (st2, 40, w2) in
                         (SOME {kind = TokBytevecOpen, span = spanOf (startPos, posOf st3)}, st3)
                       end
                     else errAt (startPos, posOf (advance (st2, 40, w2)), "#vu8( bytevector syntax is only supported in r6rs")
                 | _ => errAt (startPos, posOf st2, "invalid #vu8 syntax"))
              else if isValidNumber (std, full) then
                (SOME {kind = TokNumber full, span = spanOf (startPos, posOf st2)}, st2)
              else
                errAt (startPos, posOf st2, "invalid # syntax: " ^ full)
            end
    end

  and nextToken (st : state) : token * state =
    let
      val std = #std (#cfg st)
    in
      case peek st of
        NONE =>
          let val p = posOf st in
            ({kind = TokEof, span = spanOf (p, p)}, st)
          end
      | SOME (cp, w) =>
          if isWhitespace (std, cp) then
            nextToken (advance (st, cp, w))
          else if cp = 59 (* ; *) then
            nextToken (skipLineComment (advance (st, cp, w)))
          else if cp = 35 (* # *) then
            let val p0 = posOf st in
              case scanHash (p0, st) of
                (SOME tok, st') => (tok, st')
              | (NONE, st') => nextToken st'
            end
          else
            let val p0 = posOf st in
              if cp = 40 (* ( *) then
                let val st1 = advance (st, cp, w) in
                  ({kind = TokLParen, span = spanOf (p0, posOf st1)}, st1)
                end
              else if cp = 41 (* ) *) then
                let val st1 = advance (st, cp, w) in
                  ({kind = TokRParen, span = spanOf (p0, posOf st1)}, st1)
                end
              else if cp = 91 (* [ *) then
                let val st1 = advance (st, cp, w) in
                  if D.supportsBrackets std then
                    ({kind = TokLBrack, span = spanOf (p0, posOf st1)}, st1)
                  else
                    errAt (p0, posOf st1, "square bracket [ is only supported in r6rs")
                end
              else if cp = 93 (* ] *) then
                let val st1 = advance (st, cp, w) in
                  if D.supportsBrackets std then
                    ({kind = TokRBrack, span = spanOf (p0, posOf st1)}, st1)
                  else
                    errAt (p0, posOf st1, "square bracket ] is only supported in r6rs")
                end
              else if cp = 39 (* ' *) then
                let val st1 = advance (st, cp, w) in
                  ({kind = TokQuote, span = spanOf (p0, posOf st1)}, st1)
                end
              else if cp = 96 (* backquote *) then
                let val st1 = advance (st, cp, w) in
                  ({kind = TokQuasiquote, span = spanOf (p0, posOf st1)}, st1)
                end
              else if cp = 44 (* , *) then
                let val st1 = advance (st, cp, w) in
                  case peek st1 of
                    SOME (64 (* @ *), w2) =>
                      let val st2 = advance (st1, 64, w2) in
                        ({kind = TokUnquoteSplicing, span = spanOf (p0, posOf st2)}, st2)
                      end
                  | _ => ({kind = TokUnquote, span = spanOf (p0, posOf st1)}, st1)
                end
              else if cp = 34 (* " *) then
                scanString (p0, advance (st, cp, w))
              else if cp = 124 (* | *) then
                if D.supportsPipeSymbol std then
                  scanPipeSymbol (p0, advance (st, cp, w))
                else
                  errAt (p0, posOf (advance (st, cp, w)), "vertical-bar symbol syntax |...| is only supported in r7rs-small")
              else
                scanBareLexeme (p0, st)
            end
    end

  fun tokenize (cfg : D.config, file : string, src : string) : token list =
    let
      fun loop (st, acc) =
        let val (tok, st') = nextToken st in
          case #kind tok of
            TokEof => List.rev acc
          | _ => loop (st', tok :: acc)
        end
    in
      loop (init (cfg, file, src), [])
    end

  fun tokenToString ({kind, ...} : token) : string =
    case kind of
      TokLParen => "("
    | TokRParen => ")"
    | TokLBrack => "["
    | TokRBrack => "]"
    | TokVecOpen => "#("
    | TokBytevecOpen => "#u8("
    | TokDot => "."
    | TokQuote => "'"
    | TokQuasiquote => "`"
    | TokUnquote => ","
    | TokUnquoteSplicing => ",@"
    | TokSyntax => "#'"
    | TokQuasisyntax => "#`"
    | TokUnsyntax => "#,"
    | TokUnsyntaxSplicing => "#,@"
    | TokDatumComment => "#;"
    | TokBool b => if b then "#t" else "#f"
    | TokChar c => "#\\x" ^ Int.fmt StringCvt.HEX c
    | TokString s => "\"" ^ s ^ "\""
    | TokIdent s => s
    | TokNumber s => s
    | TokLabelDef n => "#" ^ Int.toString n ^ "="
    | TokLabelRef n => "#" ^ Int.toString n ^ "#"
    | TokEof => "<eof>"
end
