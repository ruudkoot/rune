(* Unicode 18.0.0 character classification, case folding, entity decoding, and
   CommonMark 0.31.2 flanking/normalization helpers over lib/unicode & lib/entities (M1). *)

structure MdUnicode =
struct
  fun isSpaceTab c = c = #" " orelse c = #"\t"
  fun isAsciiWhite c =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\012"

  fun isAsciiPunct c =
    let val o' = Char.ord c in
      (o' >= 33 andalso o' <= 47)
      orelse (o' >= 58 andalso o' <= 64)
      orelse (o' >= 91 andalso o' <= 96)
      orelse (o' >= 123 andalso o' <= 126)
    end

  (* CommonMark 0.31.2 section 2.1: Unicode whitespace = Zs or ASCII \t \n \f \r *)
  fun isUnicodeWhitespace (cp : int) : bool =
    cp = 0x20 orelse cp = 0x09 orelse cp = 0x0A orelse cp = 0x0C orelse cp = 0x0D
    orelse (cp >= 0x80 andalso CodePoint.category cp = CodePoint.SpaceSeparator)

  (* CommonMark 0.31.2 section 2.1: ASCII punctuation or Unicode general category P* or S* *)
  fun isUnicodePunct (cp : int) : bool =
    if cp < 128 then
      cp >= 0 andalso isAsciiPunct (Char.chr cp)
    else
      case CodePoint.category cp of
        CodePoint.ConnectorPunctuation => true
      | CodePoint.DashPunctuation => true
      | CodePoint.OpenPunctuation => true
      | CodePoint.ClosePunctuation => true
      | CodePoint.InitialPunctuation => true
      | CodePoint.FinalPunctuation => true
      | CodePoint.OtherPunctuation => true
      | CodePoint.MathSymbol => true
      | CodePoint.CurrencySymbol => true
      | CodePoint.ModifierSymbol => true
      | CodePoint.OtherSymbol => true
      | _ => false

  (* CommonMark 0.31.2 section 4.7: normalize link label via full Unicode case fold
     and collapsing internal ASCII whitespace runs to single space. *)
  fun normalizeLabel (s : string) : string =
    let
      val trimmed = Ascii.trimWith isAsciiWhite s
      val folded = CaseFold.foldString trimmed
      val n = String.size folded
      val buf = CharBuf.new n
      fun go (i, inWs) =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (folded, i) in
            if isAsciiWhite c then
              (if not inWs then CharBuf.pushChar (buf, #" ") else ();
               go (i + 1, true))
            else
              (CharBuf.pushChar (buf, c); go (i + 1, false))
          end
    in
      go (0, false)
    end

  fun utf8Scalar (cp : int) : string =
    Utf8.encode (if cp = 0 orelse not (Utf8.isScalar cp) then 0xFFFD else cp)

  (* Decode a CommonMark HTML numeric or named character reference starting at '&' (index i). *)
  fun decodeEntityAt (s : string, i : int) : (string * int) option =
    let
      val n = String.size s
    in
      if i + 2 >= n orelse String.sub (s, i) <> #"&" then NONE
      else if String.sub (s, i + 1) = #"#" then
        let
          val hex = i + 2 < n andalso (String.sub (s, i + 2) = #"x" orelse String.sub (s, i + 2) = #"X")
          val start = if hex then i + 3 else i + 2
          fun isD c = if hex then Char.isHexDigit c else Char.isDigit c
          fun scan j = if j < n andalso isD (String.sub (s, j)) then scan (j + 1) else j
          val endJ = scan start
          val len = endJ - start
          val maxLen = if hex then 6 else 7
        in
          if len >= 1 andalso len <= maxLen andalso endJ < n andalso String.sub (s, endJ) = #";" then
            let
              val radix = if hex then StringCvt.HEX else StringCvt.DEC
              val digits = String.substring (s, start, len)
            in
              case StringCvt.scanString (Int.scan radix) digits of
                SOME cp => SOME (utf8Scalar cp, endJ + 1)
              | NONE => NONE
            end
          else NONE
        end
      else
        let
          fun scan j = if j < n andalso Char.isAlphaNum (String.sub (s, j)) then scan (j + 1) else j
          val endJ = scan (i + 1)
        in
          if endJ > i + 1 andalso endJ - i - 1 <= 32 andalso endJ < n andalso String.sub (s, endJ) = #";" then
            case Entities.lookup (String.substring (s, i + 1, endJ - i - 1)) of
              SOME txt => SOME (txt, endJ + 1)
            | NONE => NONE
          else NONE
        end
    end

  (* CommonMark unescape: backslash-ASCII-punct and HTML entities. *)
  fun unescape (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n
      fun go i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (s, i) in
            if c = #"\\" andalso i + 1 < n andalso isAsciiPunct (String.sub (s, i + 1)) then
              (CharBuf.pushChar (buf, String.sub (s, i + 1)); go (i + 2))
            else if c = #"&" then
              (case decodeEntityAt (s, i) of
                 SOME (txt, nextI) => (CharBuf.pushString (buf, txt); go nextI)
               | NONE => (CharBuf.pushChar (buf, #"&"); go (i + 1)))
            else
              (CharBuf.pushChar (buf, c); go (i + 1))
          end
    in
      go 0
    end

  (* Replace NUL (U+0000) with U+FFFD per CommonMark section 2.3 security rule. *)
  fun sanitizeNul (s : string) : string =
    if CharVector.exists (fn c => c = #"\000") s then
      String.translate (fn #"\000" => "\239\191\189" | c => String.str c) s
    else s

  (* Code point immediately preceding byte offset i in UTF-8 string s. *)
  fun charBefore (s : string, i : int) : int option =
    if i <= 0 then NONE
    else
      let
        fun back (j, steps) =
          if j > 0 andalso steps < 3 then
            let val b = Char.ord (String.sub (s, j)) in
              if b >= 0x80 andalso b < 0xC0 then back (j - 1, steps + 1) else j
            end
          else j
        val j = back (i - 1, 0)
      in
        SOME (#1 (Utf8.next (s, j)))
      end

  fun charAt (s : string, i : int) : int option =
    if i >= String.size s then NONE
    else SOME (#1 (Utf8.next (s, i)))

  fun isWhiteAt NONE = true
    | isWhiteAt (SOME cp) = isUnicodeWhitespace cp

  fun isPunctAt NONE = false
    | isPunctAt (SOME cp) = isUnicodePunct cp

  (* GitHub-compatible lowercase heading anchor slug generator. *)
  fun slugify (s : string) : string =
    let
      val folded = CaseFold.foldString s
      val n = String.size folded
      val buf = CharBuf.new n
      fun go i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (folded, i) in
            if c = #" " orelse c = #"-" then
              (CharBuf.pushChar (buf, #"-"); go (i + 1))
            else if (c >= #"a" andalso c <= #"z") orelse (c >= #"0" andalso c <= #"9") orelse c = #"_" then
              (CharBuf.pushChar (buf, c); go (i + 1))
            else if Char.ord c >= 0x80 then
              let val (cp, len) = Utf8.next (folded, i) in
                if isUnicodePunct cp orelse isUnicodeWhitespace cp then
                  (if isUnicodeWhitespace cp then CharBuf.pushChar (buf, #"-") else ();
                   go (i + len))
                else
                  (CharBuf.pushSubstring (buf, Substring.substring (folded, i, len));
                   go (i + len))
              end
            else go (i + 1)
          end
    in
      go 0
    end
end
