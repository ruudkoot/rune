(* Dialect-aware INI line lexer: section headers (Simple, Git subsection,
   EditorConfig glob, Freedesktop group), key/delimiter/array-key splitting,
   quote-aware inline comments, and value unescaping (docs/plans/lib/ini.md, M2). *)
structure IniLexer =
struct
  datatype array_key =
      ArrayPush
    | ArrayAssoc of string

  type inline_comment = {prefix : char, text : string, startCol : int}

  datatype line_kind =
      LineBlank
    | LineComment of {prefix : char, text : string, col : int}
    | LineSection of {
        name : string,
        subsection : string option,
        rawHeader : string,
        inlineComment : inline_comment option
      }
    | LineEntry of {
        key : string,
        arrayKey : array_key option,
        delimiter : char option,
        rawAfterDelim : string option,
        value : string option,
        rawValue : string option,
        inlineComment : inline_comment option,
        needsBackslashCont : bool,
        backslashContInQuote : bool,
        unclosedQuote : bool,
        keyStart : int,
        keyEnd : int,
        delimOffset : int option,
        valStart : int option,
        valEnd : int option
      }

  fun isHspace (c : char) : bool =
    c = #" " orelse c = #"\t"

  fun charIn (c : char, cs : char list) : bool =
    List.exists (fn x => x = c) cs

  fun skipHspace (s : string, i : int) : int =
    let
      val n = String.size s
      fun loop k = if k < n andalso isHspace (String.sub (s, k)) then loop (k + 1) else k
    in
      loop i
    end

  fun trimRightHspaceIdx (s : string, lo : int, hi : int) : int =
    let
      fun loop k = if k > lo andalso isHspace (String.sub (s, k - 1)) then loop (k - 1) else k
    in
      loop hi
    end

  fun trimHspace (s : string) : string =
    let
      val n = String.size s
      val lo = skipHspace (s, 0)
      val hi = trimRightHspaceIdx (s, lo, n)
    in
      String.substring (s, lo, hi - lo)
    end

  fun mkSpan (src : string option, byteBase : int, line : int, colStart : int, colEnd : int) : IniPos.span = {
    source = src,
    startPos = {byteOffset = IntInf.fromInt (byteBase + Int.max (0, colStart - 1)), bitOffset = 0, line = line, column = colStart},
    endPos = {byteOffset = IntInf.fromInt (byteBase + Int.max (0, colEnd - 1)), bitOffset = 0, line = line, column = colEnd}
  }

  fun fail (src, byteBase, line, col, cat, code, msg) =
    raise IniPos.IniError {
      category = cat,
      code = code,
      message = msg,
      span = mkSpan (src, byteBase, line, col, col + 1),
      context = NONE
    }

  (* Count consecutive trailing backslashes at end of string s[lo..hi). *)
  fun trailingBackslashes (s : string, lo : int, hi : int) : int =
    let
      fun loop (k, acc) =
        if k > lo andalso String.sub (s, k - 1) = #"\\" then loop (k - 1, acc + 1)
        else acc
    in
      loop (hi, 0)
    end

  fun hasTrailingContinuationBackslash (s : string) : bool =
    let
      val n = String.size s
      val count = trailingBackslashes (s, 0, n)
    in
      (count mod 2) = 1
    end

  fun stripTrailingBackslash (s : string) : string =
    let val n = String.size s
    in if n > 0 andalso String.sub (s, n - 1) = #"\\" then String.substring (s, 0, n - 1) else s end

  (* ---- Section header parsers ---- *)

  fun parseTrailingHeaderComment (cfg : IniConfig.config, src, byteBase, line, s : string, afterBracket : int)
      : inline_comment option =
    let
      val n = String.size s
      val k = skipHspace (s, afterBracket)
    in
      if k >= n then NONE
      else
        let
          val c = String.sub (s, k)
          val d = IniConfig.dialectOf cfg
          val allowComment =
            d <> IniConfig.Strict
            andalso d <> IniConfig.Freedesktop
            andalso (charIn (c, IniConfig.commentPrefixesOf cfg)
                     orelse charIn (c, IniConfig.inlineCommentPrefixesOf cfg))
        in
          if allowComment then
            SOME {prefix = c, text = String.substring (s, k + 1, n - k - 1), startCol = k + 1}
          else
            fail (src, byteBase, line, k + 1, IniPos.Syntax, "S002",
                  "unexpected trailing characters after section header ']'")
        end
    end

  fun isGitSectionChar c =
    Ascii.isAlphaNum c orelse c = #"-" orelse c = #"."

  fun isGitKeyFirstChar c = Ascii.isAlpha c
  fun isGitKeyChar c = Ascii.isAlphaNum c orelse c = #"-"

  fun isFreedesktopGroupChar c =
    let val ord = Char.ord c
    in ord >= 0x20 andalso ord <= 0x7E andalso c <> #"[" andalso c <> #"]" end

  fun validateFreedesktopKey (k : string) : bool =
    let
      val n = String.size k
      fun isBaseChar c = Ascii.isAlphaNum c orelse c = #"-"
      fun isLocaleChar c = Ascii.isAlphaNum c orelse c = #"_" orelse c = #"@" orelse c = #"." orelse c = #"-"
      fun scanBase i =
        if i >= n then i > 0
        else
          let val c = String.sub (k, i)
          in
            if isBaseChar c then scanBase (i + 1)
            else if c = #"[" andalso i > 0 then scanLocale (i + 1, 0)
            else false
          end
      and scanLocale (i, len) =
        if i >= n then false
        else
          let val c = String.sub (k, i)
          in
            if c = #"]" then len > 0 andalso i + 1 = n
            else if isLocaleChar c then scanLocale (i + 1, len + 1)
            else false
          end
    in
      scanBase 0
    end

  fun parseGitHeader (cfg, src, byteBase, line, s : string, openIdx : int) =
    let
      val n = String.size s
      fun scanSecName i =
        if i >= n then i
        else if isGitSectionChar (String.sub (s, i)) then scanSecName (i + 1)
        else i
      val secStart = openIdx + 1
      val secEnd = scanSecName secStart
      val rawSec = String.substring (s, secStart, secEnd - secStart)
      val () =
        if String.size rawSec = 0 then
          fail (src, byteBase, line, secStart + 1, IniPos.InvalidSectionName, "S003", "empty Git section name")
        else ()
    in
      if secEnd < n andalso String.sub (s, secEnd) = #"]" then
        let
          val ic = parseTrailingHeaderComment (cfg, src, byteBase, line, s, secEnd + 1)
          val rawHeader = String.substring (s, openIdx, secEnd - openIdx + 1)
          (* Legacy Git [section.subsection]: split at first '.' and lowercase both parts *)
          fun findDot i =
            if i >= String.size rawSec then NONE
            else if String.sub (rawSec, i) = #"." then SOME i
            else findDot (i + 1)
        in
          case findDot 0 of
            NONE =>
              LineSection {name = rawSec, subsection = NONE, rawHeader = rawHeader, inlineComment = ic}
          | SOME di =>
              let
                val nm = String.substring (rawSec, 0, di)
                val sub = Ascii.toLower (String.substring (rawSec, di + 1, String.size rawSec - di - 1))
              in
                if String.size nm = 0 orelse String.size sub = 0 then
                  fail (src, byteBase, line, secStart + 1, IniPos.InvalidSectionName, "S004",
                        "invalid legacy dotted Git section name")
                else
                  LineSection {name = nm, subsection = SOME sub, rawHeader = rawHeader, inlineComment = ic}
              end
        end
      else if secEnd < n andalso isHspace (String.sub (s, secEnd)) then
        let
          (* Modern Git [section "subsection"] *)
          val () =
            if CharVector.exists (fn c => c = #".") rawSec then
              fail (src, byteBase, line, secStart + 1, IniPos.InvalidSectionName, "S005",
                    "Git section name with subsection cannot contain '.'")
            else ()
          val qIdx = skipHspace (s, secEnd)
          val () =
            if qIdx >= n orelse String.sub (s, qIdx) <> #"\"" then
              fail (src, byteBase, line, qIdx + 1, IniPos.Syntax, "S006",
                    "expected quoted subsection name in Git section header")
            else ()
          val buf = CharBuf.new 64
          fun scanSub i =
            if i >= n then
              fail (src, byteBase, line, qIdx + 1, IniPos.Syntax, "S007",
                    "unterminated Git subsection quote")
            else
              let val c = String.sub (s, i)
              in
                if c = #"\"" then i + 1
                else if c = #"\\" then
                  if i + 1 >= n then
                    fail (src, byteBase, line, i + 1, IniPos.Syntax, "S008",
                          "dangling escape in Git subsection name")
                  else (CharBuf.pushChar (buf, String.sub (s, i + 1)); scanSub (i + 2))
                else (CharBuf.pushChar (buf, c); scanSub (i + 1))
              end
          val afterQuote = scanSub (qIdx + 1)
          val () =
            if afterQuote >= n orelse String.sub (s, afterQuote) <> #"]" then
              fail (src, byteBase, line, afterQuote + 1, IniPos.Syntax, "S009",
                    "expected ']' immediately after Git subsection quote")
            else ()
          val ic = parseTrailingHeaderComment (cfg, src, byteBase, line, s, afterQuote + 1)
          val rawHeader = String.substring (s, openIdx, afterQuote - openIdx + 1)
        in
          LineSection {
            name = rawSec,
            subsection = SOME (CharBuf.toString buf),
            rawHeader = rawHeader,
            inlineComment = ic
          }
        end
      else
        fail (src, byteBase, line, secEnd + 1, IniPos.Syntax, "S001", "malformed Git section header")
    end

  fun parseSectionLine (cfg : IniConfig.config, src, byteBase, line, s : string, openIdx : int) : line_kind =
    let
      val n = String.size s
    in
      case IniConfig.sectionSyntaxOf cfg of
        IniConfig.GitSubsection =>
          parseGitHeader (cfg, src, byteBase, line, s, openIdx)
      | IniConfig.EditorConfigGlob =>
          let
            val lastNonWs = trimRightHspaceIdx (s, openIdx, n)
          in
            if lastNonWs <= openIdx + 1 orelse String.sub (s, lastNonWs - 1) <> #"]" then
              fail (src, byteBase, line, openIdx + 1, IniPos.Syntax, "S001",
                    "unclosed EditorConfig section header")
            else
              let
                val name = String.substring (s, openIdx + 1, lastNonWs - openIdx - 2)
                val rawHeader = String.substring (s, openIdx, lastNonWs - openIdx)
              in
                LineSection {name = name, subsection = NONE, rawHeader = rawHeader, inlineComment = NONE}
              end
          end
      | IniConfig.FreedesktopGroup =>
          let
            val closeOpt =
              let
                fun findClose i =
                  if i >= n then NONE
                  else if String.sub (s, i) = #"]" then SOME i
                  else findClose (i + 1)
              in
                findClose (openIdx + 1)
              end
          in
            case closeOpt of
              NONE =>
                fail (src, byteBase, line, openIdx + 1, IniPos.Syntax, "S001",
                      "unclosed Freedesktop group header")
            | SOME closeIdx =>
                let
                  val name = String.substring (s, openIdx + 1, closeIdx - openIdx - 1)
                  val rest = skipHspace (s, closeIdx + 1)
                  val () =
                    if rest < n then
                      fail (src, byteBase, line, rest + 1, IniPos.Syntax, "S002",
                            "unexpected characters after Freedesktop group header")
                    else ()
                  val () =
                    if String.size name = 0 orelse not (CharVector.all isFreedesktopGroupChar name) then
                      fail (src, byteBase, line, openIdx + 2, IniPos.InvalidSectionName, "S010",
                            "invalid Freedesktop group name: " ^ name)
                    else ()
                  val rawHeader = String.substring (s, openIdx, closeIdx - openIdx + 1)
                in
                  LineSection {name = name, subsection = NONE, rawHeader = rawHeader, inlineComment = NONE}
                end
          end
      | IniConfig.SimpleSection =>
          let
            (* For Python/Standard, scan for closing ']' *)
            fun findClose i =
              if i >= n then NONE
              else if String.sub (s, i) = #"]" then SOME i
              else findClose (i + 1)
          in
            case findClose (openIdx + 1) of
              NONE =>
                fail (src, byteBase, line, openIdx + 1, IniPos.Syntax, "S001", "unclosed section header")
            | SOME closeIdx =>
                let
                  val rawName = String.substring (s, openIdx + 1, closeIdx - openIdx - 1)
                  val name =
                    if IniConfig.dialectOf cfg = IniConfig.Python then rawName
                    else trimHspace rawName
                  val () =
                    if String.size name = 0
                       andalso (IniConfig.dialectOf cfg = IniConfig.Strict
                                orelse IniConfig.dialectOf cfg = IniConfig.Python) then
                      fail (src, byteBase, line, openIdx + 2, IniPos.InvalidSectionName, "S011",
                            "empty section name")
                    else ()
                  val ic = parseTrailingHeaderComment (cfg, src, byteBase, line, s, closeIdx + 1)
                  val rawHeader = String.substring (s, openIdx, closeIdx - openIdx + 1)
                in
                  LineSection {name = name, subsection = NONE, rawHeader = rawHeader, inlineComment = ic}
                end
          end
    end

  (* ---- Value decoding & inline comment splitting ---- *)

  fun splitInlineComment (cfg : IniConfig.config, s : string, baseCol : int)
      : string * inline_comment option =
    let
      val mode = IniConfig.inlineCommentModeOf cfg
      val prefixes = IniConfig.inlineCommentPrefixesOf cfg
    in
      case mode of
        IniConfig.NoInlineComments => (s, NONE)
      | IniConfig.InlineAfterSpace =>
          let
            val n = String.size s
            val qm = IniConfig.quoteModeOf cfg
            val respectQuotes = qm <> IniConfig.RawValue andalso qm <> IniConfig.FreedesktopEscape
            fun loop (i, inD, inS) =
              if i >= n then (s, NONE)
              else
                let val c = String.sub (s, i)
                in
                  if respectQuotes andalso inD then
                    if qm <> IniConfig.StripOuterQuotes andalso c = #"\\" andalso i + 1 < n then
                      loop (i + 2, true, false)
                    else if c = #"\"" then loop (i + 1, false, false)
                    else loop (i + 1, true, false)
                  else if respectQuotes andalso inS then
                    if c = #"'" then loop (i + 1, false, false)
                    else loop (i + 1, false, true)
                  else if respectQuotes andalso c = #"\"" then
                    loop (i + 1, true, false)
                  else if respectQuotes andalso c = #"'" andalso qm <> IniConfig.GitQuoted then
                    loop (i + 1, false, true)
                  else if charIn (c, prefixes) andalso i > 0 andalso isHspace (String.sub (s, i - 1)) then
                    (String.substring (s, 0, i),
                     SOME {prefix = c, text = String.substring (s, i + 1, n - i - 1), startCol = baseCol + i})
                  else loop (i + 1, false, false)
                end
          in
            loop (0, false, false)
          end
      | IniConfig.InlineUnquoted =>
          let
            val n = String.size s
            fun loop (i, inD, inS) =
              if i >= n then (s, NONE)
              else
                let val c = String.sub (s, i)
                in
                  if inD then
                    if c = #"\\" andalso i + 1 < n then loop (i + 2, true, false)
                    else if c = #"\"" then loop (i + 1, false, false)
                    else loop (i + 1, true, false)
                  else if inS then
                    if c = #"'" then loop (i + 1, false, false)
                    else loop (i + 1, false, true)
                  else if c = #"\"" then loop (i + 1, true, false)
                  else if c = #"'" andalso IniConfig.quoteModeOf cfg <> IniConfig.GitQuoted then
                    loop (i + 1, false, true)
                  else if charIn (c, prefixes) then
                    (String.substring (s, 0, i),
                     SOME {prefix = c, text = String.substring (s, i + 1, n - i - 1), startCol = baseCol + i})
                  else loop (i + 1, false, false)
                end
          in
            loop (0, false, false)
          end
    end

  fun decodeGitValue (cfg, src, byteBase, line, baseCol, raw : string)
      : string * inline_comment option * bool =
    let
      val n = String.size raw
      val buf = CharBuf.new 64
      (* Track last index written inside quotes vs trailing unquoted spaces *)
      val trailingSpaces = CharBuf.new 64
      fun flushSpaces () =
        let val sp = CharBuf.toString trailingSpaces
        in if String.size sp > 0 then (CharBuf.pushString (buf, sp); CharBuf.clear trailingSpaces) else () end
      fun loop (i, inQ) =
        if i >= n then
          (CharBuf.toString buf, NONE, inQ)
        else
          let val c = String.sub (raw, i)
          in
            if inQ then
              if c = #"\"" then loop (i + 1, false)
              else if c = #"\\" then
                if i + 1 >= n then
                  fail (src, byteBase, line, baseCol + i, IniPos.Lexical, "X001",
                        "dangling backslash in Git value")
                else
                  let val nx = String.sub (raw, i + 1)
                  in
                    case nx of
                      #"\\" => (CharBuf.pushChar (buf, #"\\"); loop (i + 2, true))
                    | #"\"" => (CharBuf.pushChar (buf, #"\""); loop (i + 2, true))
                    | #"n" => (CharBuf.pushChar (buf, #"\n"); loop (i + 2, true))
                    | #"t" => (CharBuf.pushChar (buf, #"\t"); loop (i + 2, true))
                    | #"b" => (CharBuf.pushChar (buf, #"\008"); loop (i + 2, true))
                    | _ => fail (src, byteBase, line, baseCol + i, IniPos.Lexical, "X002",
                                 "unknown Git escape sequence: \\" ^ String.str nx)
                  end
              else (CharBuf.pushChar (buf, c); loop (i + 1, true))
            else
              if c = #"\"" then (flushSpaces (); loop (i + 1, true))
              else if charIn (c, IniConfig.inlineCommentPrefixesOf cfg)
                      andalso IniConfig.inlineCommentModeOf cfg <> IniConfig.NoInlineComments then
                (CharBuf.toString buf,
                 SOME {prefix = c, text = String.substring (raw, i + 1, n - i - 1), startCol = baseCol + i},
                 false)
              else if isHspace c then
                (CharBuf.pushChar (trailingSpaces, c); loop (i + 1, false))
              else if c = #"\\" then
                if i + 1 >= n then
                  fail (src, byteBase, line, baseCol + i, IniPos.Lexical, "X001",
                        "dangling backslash in Git value")
                else
                  let
                    val () = flushSpaces ()
                    val nx = String.sub (raw, i + 1)
                  in
                    case nx of
                      #"\\" => (CharBuf.pushChar (buf, #"\\"); loop (i + 2, false))
                    | #"\"" => (CharBuf.pushChar (buf, #"\""); loop (i + 2, false))
                    | #"n" => (CharBuf.pushChar (buf, #"\n"); loop (i + 2, false))
                    | #"t" => (CharBuf.pushChar (buf, #"\t"); loop (i + 2, false))
                    | #"b" => (CharBuf.pushChar (buf, #"\008"); loop (i + 2, false))
                    | _ => fail (src, byteBase, line, baseCol + i, IniPos.Lexical, "X002",
                                 "unknown Git escape sequence: \\" ^ String.str nx)
                  end
              else
                (flushSpaces (); CharBuf.pushChar (buf, c); loop (i + 1, false))
          end
      val startIdx = skipHspace (raw, 0)
    in
      loop (startIdx, false)
    end

  fun decodeFreedesktopValue (src, byteBase, line, baseCol, raw : string) : string =
    let
      val n = String.size raw
      val startIdx = skipHspace (raw, 0)
      val buf = CharBuf.new 64
      fun loop i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (raw, i)
          in
            if c = #"\\" then
              if i + 1 >= n then
                fail (src, byteBase, line, baseCol + i, IniPos.Lexical, "F001",
                      "dangling backslash in Freedesktop value")
              else
                let val nx = String.sub (raw, i + 1)
                in
                  case nx of
                    #"s" => (CharBuf.pushChar (buf, #" "); loop (i + 2))
                  | #"n" => (CharBuf.pushChar (buf, #"\n"); loop (i + 2))
                  | #"t" => (CharBuf.pushChar (buf, #"\t"); loop (i + 2))
                  | #"r" => (CharBuf.pushChar (buf, #"\r"); loop (i + 2))
                  | #"\\" => (CharBuf.pushChar (buf, #"\\"); loop (i + 2))
                  | #";" => (CharBuf.pushString (buf, "\\;"); loop (i + 2))
                  | _ => fail (src, byteBase, line, baseCol + i, IniPos.Lexical, "F002",
                               "invalid Freedesktop escape: \\" ^ String.str nx)
                end
            else (CharBuf.pushChar (buf, c); loop (i + 1))
          end
    in
      loop startIdx
    end

  fun decodeStandardQuotedValue (cfg, src, byteBase, line, baseCol, raw : string)
      : string * inline_comment option * bool =
    let
      val n = String.size raw
      val lo = skipHspace (raw, 0)
    in
      if lo < n andalso String.sub (raw, lo) = #"\"" then
        let
          val buf = CharBuf.new 64
          fun scan i =
            if i >= n then (CharBuf.toString buf, NONE, true)
            else
              let val c = String.sub (raw, i)
              in
                if c = #"\"" then
                  let
                    val rest = skipHspace (raw, i + 1)
                  in
                    if rest >= n then (CharBuf.toString buf, NONE, false)
                    else
                      let
                        val rc = String.sub (raw, rest)
                        val mode = IniConfig.inlineCommentModeOf cfg
                        val allowIc =
                          (mode = IniConfig.InlineUnquoted
                           orelse (mode = IniConfig.InlineAfterSpace andalso rest > i + 1))
                          andalso charIn (rc, IniConfig.inlineCommentPrefixesOf cfg)
                      in
                        if allowIc then
                          (CharBuf.toString buf,
                           SOME {prefix = rc, text = String.substring (raw, rest + 1, n - rest - 1), startCol = baseCol + rest},
                           false)
                        else
                          fail (src, byteBase, line, baseCol + rest, IniPos.Syntax, "Q002",
                                "unexpected characters after closing quote")
                      end
                  end
                else if c = #"\\" andalso i + 1 < n then
                  let val nx = String.sub (raw, i + 1)
                  in
                    case nx of
                      #"\\" => (CharBuf.pushChar (buf, #"\\"); scan (i + 2))
                    | #"\"" => (CharBuf.pushChar (buf, #"\""); scan (i + 2))
                    | #"n" => (CharBuf.pushChar (buf, #"\n"); scan (i + 2))
                    | #"r" => (CharBuf.pushChar (buf, #"\r"); scan (i + 2))
                    | #"t" => (CharBuf.pushChar (buf, #"\t"); scan (i + 2))
                    | #"0" => (CharBuf.pushChar (buf, #"\000"); scan (i + 2))
                    | _ => (CharBuf.pushChar (buf, #"\\"); CharBuf.pushChar (buf, nx); scan (i + 2))
                  end
                else (CharBuf.pushChar (buf, c); scan (i + 1))
              end
        in
          scan (lo + 1)
        end
      else if lo < n andalso String.sub (raw, lo) = #"'" then
        let
          val buf = CharBuf.new 64
          fun scan i =
            if i >= n then (CharBuf.toString buf, NONE, true)
            else
              let val c = String.sub (raw, i)
              in
                if c = #"'" then
                  let
                    val rest = skipHspace (raw, i + 1)
                  in
                    if rest >= n then (CharBuf.toString buf, NONE, false)
                    else
                      let
                        val rc = String.sub (raw, rest)
                        val mode = IniConfig.inlineCommentModeOf cfg
                        val allowIc =
                          (mode = IniConfig.InlineUnquoted
                           orelse (mode = IniConfig.InlineAfterSpace andalso rest > i + 1))
                          andalso charIn (rc, IniConfig.inlineCommentPrefixesOf cfg)
                      in
                        if allowIc then
                          (CharBuf.toString buf,
                           SOME {prefix = rc, text = String.substring (raw, rest + 1, n - rest - 1), startCol = baseCol + rest},
                           false)
                        else
                          fail (src, byteBase, line, baseCol + rest, IniPos.Syntax, "Q002",
                                "unexpected characters after closing single quote")
                      end
                  end
                else (CharBuf.pushChar (buf, c); scan (i + 1))
              end
        in
          scan (lo + 1)
        end
      else
        let
          val (vPart, ic) = splitInlineComment (cfg, raw, baseCol)
        in
          (trimHspace vPart, ic, false)
        end
    end

  fun decodeValue (cfg : IniConfig.config, src, byteBase, line, baseCol, raw : string)
      : string * inline_comment option * bool =
    case IniConfig.quoteModeOf cfg of
      IniConfig.RawValue =>
        let
          val (vPart, ic) = splitInlineComment (cfg, raw, baseCol)
        in
          (trimHspace vPart, ic, false)
        end
    | IniConfig.StripOuterQuotes =>
        let
          val (vPart, ic) = splitInlineComment (cfg, raw, baseCol)
          val t = trimHspace vPart
          val m = String.size t
          val unq =
            if m >= 2 andalso ((String.sub (t, 0) = #"\"" andalso String.sub (t, m - 1) = #"\"")
                               orelse (String.sub (t, 0) = #"'" andalso String.sub (t, m - 1) = #"'")) then
              String.substring (t, 1, m - 2)
            else t
        in
          (unq, ic, false)
        end
    | IniConfig.StandardQuoted =>
        decodeStandardQuotedValue (cfg, src, byteBase, line, baseCol, raw)
    | IniConfig.GitQuoted =>
        decodeGitValue (cfg, src, byteBase, line, baseCol, raw)
    | IniConfig.FreedesktopEscape =>
        (decodeFreedesktopValue (src, byteBase, line, baseCol, raw), NONE, false)

  (* ---- PHP array key parsing (`key[]`, `key[sub]`, `key['sub']`, `key["sub"]`) ---- *)
  fun splitPhpArrayKey (rawKey : string) : string * array_key option =
    let
      val n = String.size rawKey
    in
      if n >= 3 andalso String.sub (rawKey, n - 1) = #"]" then
        let
          fun findOpen i =
            if i < 0 then NONE
            else if String.sub (rawKey, i) = #"[" then SOME i
            else findOpen (i - 1)
        in
          case findOpen (n - 2) of
            NONE => (rawKey, NONE)
          | SOME openIdx =>
              if openIdx = 0 then (rawKey, NONE)
              else
                let
                  val base = trimHspace (String.substring (rawKey, 0, openIdx))
                  val inner = trimHspace (String.substring (rawKey, openIdx + 1, n - openIdx - 2))
                  val m = String.size inner
                in
                  if m = 0 then (base, SOME ArrayPush)
                  else
                    let
                      val sub =
                        if m >= 2 andalso ((String.sub (inner, 0) = #"\"" andalso String.sub (inner, m - 1) = #"\"")
                                           orelse (String.sub (inner, 0) = #"'" andalso String.sub (inner, m - 1) = #"'")) then
                          String.substring (inner, 1, m - 2)
                        else inner
                    in
                      (base, SOME (ArrayAssoc sub))
                    end
                end
        end
      else (rawKey, NONE)
    end

  fun validateKey (cfg : IniConfig.config, src, byteBase, line, keyCol, key : string) : unit =
    if String.size key = 0 then
      fail (src, byteBase, line, keyCol, IniPos.InvalidKeyName, "K001", "empty key name")
    else
      case IniConfig.dialectOf cfg of
        IniConfig.Freedesktop =>
          if validateFreedesktopKey key then ()
          else fail (src, byteBase, line, keyCol, IniPos.InvalidKeyName, "K002",
                     "invalid Freedesktop key name: " ^ key)
      | IniConfig.Git =>
          if isGitKeyFirstChar (String.sub (key, 0)) andalso CharVector.all isGitKeyChar key then ()
          else fail (src, byteBase, line, keyCol, IniPos.InvalidKeyName, "K003",
                     "invalid Git key name: " ^ key)
      | _ => ()

  (* Scan a physical line fragment for backslash continuation, tracking active
     quote state across lines in GitQuoted mode. Returns (needsCont, endInQ). *)
  fun scanBackslashCont (cfg : IniConfig.config, rawFrag : string, startInQ : bool) : bool * bool =
    case IniConfig.multilineModeOf cfg of
      IniConfig.BackslashContinuation _ =>
        if IniConfig.quoteModeOf cfg = IniConfig.GitQuoted then
          let
            val n = String.size rawFrag
            val icMode = IniConfig.inlineCommentModeOf cfg
            val icPfxs = IniConfig.inlineCommentPrefixesOf cfg
            fun scan (i, inQ) =
              if i >= n then (false, inQ)
              else
                let val c = String.sub (rawFrag, i)
                in
                  if c = #"\\" then
                    if i + 1 >= n then (true, inQ)
                    else scan (i + 2, inQ)
                  else if c = #"\"" then
                    scan (i + 1, not inQ)
                  else if not inQ andalso icMode <> IniConfig.NoInlineComments
                          andalso charIn (c, icPfxs)
                          andalso (icMode = IniConfig.InlineUnquoted
                                   orelse (i > 0 andalso isHspace (String.sub (rawFrag, i - 1)))) then
                    (false, false)
                  else scan (i + 1, inQ)
                end
          in
            scan (0, startInQ)
          end
        else
          (hasTrailingContinuationBackslash rawFrag, false)
    | _ => (false, false)

  fun needsCont (cfg : IniConfig.config, rawAfterDelim : string) : bool =
    #1 (scanBackslashCont (cfg, rawAfterDelim, false))

  (* Return the opening quote character of a raw value fragment, if any. *)
  fun openingQuoteChar (rawAfter : string) : char option =
    let
      val lo = skipHspace (rawAfter, 0)
    in
      if lo < String.size rawAfter then
        let val c = String.sub (rawAfter, lo)
        in if c = #"\"" orelse c = #"'" then SOME c else NONE end
      else NONE
    end

  (* O(line) check for whether a continuation line closes an open multiline quote.
     In StandardQuoted double quotes, '\' escapes the following character on this line. *)
  fun closesQuotedLine (quoteChar : char, hasEscapes : bool, line : string) : bool =
    let
      val n = String.size line
      fun scan i =
        if i >= n then false
        else
          let val c = String.sub (line, i)
          in
            if c = quoteChar then true
            else if hasEscapes andalso c = #"\\" andalso i + 1 < n then scan (i + 2)
            else scan (i + 1)
          end
    in
      scan 0
    end

  (* Parse a single physical line (without line terminator). *)
  fun lexLine (cfg : IniConfig.config, src : string option, byteBase : int, line : int, s : string) : line_kind =
    let
      val n = String.size s
      val first = skipHspace (s, 0)
    in
      if first >= n then LineBlank
      else
        let
          val c0 = String.sub (s, first)
        in
          if charIn (c0, IniConfig.commentPrefixesOf cfg) then
            LineComment {prefix = c0, text = String.substring (s, first + 1, n - first - 1), col = first + 1}
          else if c0 = #"[" then
            parseSectionLine (cfg, src, byteBase, line, s, first)
          else
            let
              val delims = IniConfig.delimitersOf cfg
              val icMode = IniConfig.inlineCommentModeOf cfg
              val icPfxs = IniConfig.inlineCommentPrefixesOf cfg
              fun findDelim i =
                if i >= n then NONE
                else
                  let val c = String.sub (s, i)
                  in
                    if charIn (c, delims) then SOME (i, c)
                    else if icMode = IniConfig.InlineUnquoted andalso charIn (c, icPfxs) then NONE
                    else if icMode = IniConfig.InlineAfterSpace andalso i > first
                            andalso isHspace (String.sub (s, i - 1)) andalso charIn (c, icPfxs) then NONE
                    else findDelim (i + 1)
                  end
            in
              case findDelim first of
                SOME (dIdx, dChar) =>
                  let
                    val keyEnd = trimRightHspaceIdx (s, first, dIdx)
                    val rawKey = String.substring (s, first, keyEnd - first)
                    val (key, arrayKey) =
                      if IniConfig.arrayKeysOf cfg then splitPhpArrayKey rawKey
                      else (rawKey, NONE)
                    val () = validateKey (cfg, src, byteBase, line, first + 1, key)
                    val afterIdx = dIdx + 1
                    val rawAfter = String.substring (s, afterIdx, n - afterIdx)
                    val (cont, contInQ) = scanBackslashCont (cfg, rawAfter, false)
                  in
                    if cont then
                      let
                        val vLo = skipHspace (s, afterIdx)
                      in
                        LineEntry {
                          key = key,
                          arrayKey = arrayKey,
                          delimiter = SOME dChar,
                          rawAfterDelim = SOME rawAfter,
                          value = NONE,
                          rawValue = SOME (String.substring (s, vLo, n - vLo)),
                          inlineComment = NONE,
                          needsBackslashCont = true,
                          backslashContInQuote = contInQ,
                          unclosedQuote = false,
                          keyStart = first,
                          keyEnd = keyEnd,
                          delimOffset = SOME dIdx,
                          valStart = SOME vLo,
                          valEnd = SOME n
                        }
                      end
                    else
                      let
                        val (decoded, icOpt, unclosedQ) =
                          decodeValue (cfg, src, byteBase, line, afterIdx + 1, rawAfter)
                        val vLo = skipHspace (s, afterIdx)
                        val vHi =
                          case icOpt of
                            SOME ic => trimRightHspaceIdx (s, vLo, #startCol ic - 1)
                          | NONE =>
                              if IniConfig.quoteModeOf cfg = IniConfig.FreedesktopEscape then n
                              else trimRightHspaceIdx (s, vLo, n)
                      in
                        LineEntry {
                          key = key,
                          arrayKey = arrayKey,
                          delimiter = SOME dChar,
                          rawAfterDelim = SOME rawAfter,
                          value = SOME decoded,
                          rawValue = SOME (String.substring (s, vLo, Int.max (0, vHi - vLo))),
                          inlineComment = icOpt,
                          needsBackslashCont = false,
                          backslashContInQuote = false,
                          unclosedQuote = unclosedQ,
                          keyStart = first,
                          keyEnd = keyEnd,
                          delimOffset = SOME dIdx,
                          valStart = SOME vLo,
                          valEnd = SOME (Int.max (vLo, vHi))
                        }
                      end
                  end
              | NONE =>
                  let
                    val (kPart, icOpt) = splitInlineComment (cfg, String.substring (s, first, n - first), first + 1)
                    val rawKey = trimHspace kPart
                    val (key, arrayKey) =
                      if IniConfig.arrayKeysOf cfg then splitPhpArrayKey rawKey
                      else (rawKey, NONE)
                    val keyEnd = first + String.size rawKey
                  in
                    case IniConfig.valuelessPolicyOf cfg of
                      IniConfig.RejectValueless =>
                        fail (src, byteBase, line, first + 1, IniPos.Syntax, "E005",
                              "expected key-value delimiter")
                    | IniConfig.ValuelessAsNone =>
                        (validateKey (cfg, src, byteBase, line, first + 1, key);
                         LineEntry {
                           key = key, arrayKey = arrayKey, delimiter = NONE,
                           rawAfterDelim = NONE, value = NONE, rawValue = NONE,
                           inlineComment = icOpt, needsBackslashCont = false, backslashContInQuote = false,
                           unclosedQuote = false,
                           keyStart = first, keyEnd = keyEnd, delimOffset = NONE,
                           valStart = NONE, valEnd = NONE
                         })
                    | IniConfig.ValuelessAsTrue =>
                        (validateKey (cfg, src, byteBase, line, first + 1, key);
                         LineEntry {
                           key = key, arrayKey = arrayKey, delimiter = NONE,
                           rawAfterDelim = NONE, value = SOME "true", rawValue = NONE,
                           inlineComment = icOpt, needsBackslashCont = false, backslashContInQuote = false,
                           unclosedQuote = false,
                           keyStart = first, keyEnd = keyEnd, delimOffset = NONE,
                           valStart = NONE, valEnd = NONE
                         })
                    | IniConfig.ValuelessAsEmpty =>
                        (validateKey (cfg, src, byteBase, line, first + 1, key);
                         LineEntry {
                           key = key, arrayKey = arrayKey, delimiter = NONE,
                           rawAfterDelim = NONE, value = SOME "", rawValue = NONE,
                           inlineComment = icOpt, needsBackslashCont = false, backslashContInQuote = false,
                           unclosedQuote = false,
                           keyStart = first, keyEnd = keyEnd, delimOffset = NONE,
                           valStart = NONE, valEnd = NONE
                         })
                  end
            end
        end
    end
end
