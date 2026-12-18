(* HTML input stream preprocessor: CRLF normalization to LF, U+0000 replacement,
   surrogate / non-character diagnostics, and source position tracking. *)

structure HtmlInput =
struct
  type pos = HtmlPos.pos
  type span = HtmlPos.span

  fun isAsciiWhitespace c =
    c = #"\t" orelse c = #"\n" orelse c = #"\f" orelse c = #" "

  fun isControl cp =
    (cp >= 0x0001 andalso cp <= 0x0008) orelse
    cp = 0x000B orelse
    (cp >= 0x000E andalso cp <= 0x001F) orelse
    (cp >= 0x007F andalso cp <= 0x009F)

  fun isSurrogate cp =
    cp >= 0xD800 andalso cp <= 0xDFFF

  fun isNonCharacter cp =
    (cp >= 0xFDD0 andalso cp <= 0xFDEF) orelse
    (let val rem = cp mod 0x10000 in rem = 0xFFFE orelse rem = 0xFFFF end)

  fun advancePos (p : pos, c : char) : pos =
    if c = #"\n" then
      {byteOffset = #byteOffset p + 1, bitOffset = 0, line = #line p + 1, column = 1}
    else
      {byteOffset = #byteOffset p + 1, bitOffset = 0, line = #line p, column = #column p + 1}

  fun advancePosCp (p : pos, cp : int, byteLen : int) : pos =
    if cp = 0x0A then
      {byteOffset = #byteOffset p + IntInf.fromInt byteLen, bitOffset = 0, line = #line p + 1, column = 1}
    else
      {byteOffset = #byteOffset p + IntInf.fromInt byteLen, bitOffset = 0, line = #line p, column = #column p + 1}

  (* Preprocess a raw UTF-8 string into normalized characters with positions and errors. *)
  fun preprocessString (source : string option, s : string) : (string * (pos * pos) vector * HtmlPos.error list) =
    let
      val n = size s
      val buf = CharBuf.new 64
      val posList = ref []
      val errs = ref []

      fun addErr (cat, code, msg, p) =
        errs := {category = cat, code = code, message = msg,
                 span = {source = source, startPos = p, endPos = p},
                 context = NONE} :: (!errs)

      fun loop (i, p : pos) =
        if i >= n then ()
        else
          let
            val c = String.sub (s, i)
          in
            if c = #"\r" then
              let
                val nextIsLf = (i + 1 < n andalso String.sub (s, i + 1) = #"\n")
                val skip = if nextIsLf then 2 else 1
                val pStart = p
                val pNext = {byteOffset = #byteOffset p + IntInf.fromInt skip, bitOffset = 0, line = #line p + 1, column = 1}
              in
                CharBuf.pushChar (buf, #"\n");
                posList := (pStart, pNext) :: (!posList);
                loop (i + skip, pNext)
              end
            else
              let
                val (cp, width) =
                  case Utf8.decode (s, i) of
                      SOME (cp, w) => (cp, w)
                    | NONE => (Utf8.replacement, 1)
                val pStart = p
                val pNext = advancePosCp (p, cp, width)
              in
                if cp = 0 then
                  addErr (HtmlPos.Tokenize, "unexpected-null-character", "unexpected null character", pStart)
                else if isSurrogate cp then
                  addErr (HtmlPos.Tokenize, "surrogate-in-input-stream", "surrogate character in input stream", pStart)
                else if isNonCharacter cp then
                  addErr (HtmlPos.Tokenize, "noncharacter-in-input-stream", "noncharacter in input stream", pStart)
                else if isControl cp then
                  addErr (HtmlPos.Tokenize, "control-character-in-input-stream", "control character in input stream", pStart)
                else ();

                CharBuf.pushSubstring (buf, Substring.substring (s, i, width));
                posList := (pStart, pNext) :: (!posList);
                loop (i + width, pNext)
              end
          end
    in
      loop (0, HtmlPos.start);
      (CharBuf.toString buf, Vector.fromList (List.rev (!posList)), List.rev (!errs))
    end
end
