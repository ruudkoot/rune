(* HTML character encoding sniffing (§13.2.3.2): BOM sniffing, 1024-byte <meta>
   prescan, and fallback handling. *)

structure HtmlEncoding =
struct
  datatype confidence = Certain | Tentative

  type sniff_result = {
    encoding : WhatwgEncoding.encoding,
    confidence : confidence,
    skipBytes : int
  }

  fun isSpace c =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\f"

  fun toLowerChar c =
    if c >= #"A" andalso c <= #"Z" then chr (ord c + 32) else c

  fun toLowerStr s =
    String.map toLowerChar s

  fun trimSpaces s =
    let
      val n = size s
      fun l i = if i < n andalso isSpace (String.sub (s, i)) then l (i + 1) else i
      fun r i = if i > 0 andalso isSpace (String.sub (s, i - 1)) then r (i - 1) else i
      val start = l 0
      val fin = r n
    in
      if start >= fin then ""
      else String.substring (s, start, fin - start)
    end

  fun extractCharsetFromContent content =
    let
      val s = toLowerStr content
      val n = size s
      val needle = "charset"
      val nNeedle = size needle

      fun findNeedle i =
        if i + nNeedle > n then NONE
        else if String.substring (s, i, nNeedle) = needle then SOME (i + nNeedle)
        else findNeedle (i + 1)
    in
      case findNeedle 0 of
          NONE => NONE
        | SOME afterNeedle =>
            let
              fun skipEq i =
                if i >= n then NONE
                else
                  let val c = String.sub (s, i) in
                    if isSpace c then skipEq (i + 1)
                    else if c = #"=" then SOME (i + 1)
                    else NONE
                  end
            in
              case skipEq afterNeedle of
                  NONE => NONE
                | SOME afterEq =>
                    let
                      fun skipQuote i =
                        if i >= n then (NONE, i)
                        else
                          let val c = String.sub (s, i) in
                            if isSpace c then skipQuote (i + 1)
                            else if c = #"\"" orelse c = #"'" then (SOME c, i + 1)
                            else (NONE, i)
                          end
                      val (quoteOpt, startIdx) = skipQuote afterEq

                      fun scanEnd i =
                        if i >= n then i
                        else
                          let val c = String.sub (s, i) in
                            case quoteOpt of
                                SOME q => if c = q then i else scanEnd (i + 1)
                              | NONE => if isSpace c orelse c = #";" then i else scanEnd (i + 1)
                          end
                      val endIdx = scanEnd startIdx
                    in
                      if endIdx > startIdx then
                        SOME (trimSpaces (String.substring (content, startIdx, endIdx - startIdx)))
                      else NONE
                    end
            end
    end

  (* Prescan attributes within a <meta ...> tag *)
  fun scanMetaAttributes (raw : string, start : int, limit : int) : (string * string) list =
    let
      fun isAttrChar c =
        not (isSpace c orelse c = #"/" orelse c = #">" orelse c = #"=")

      fun loop (i, attrs) =
        if i >= limit then List.rev attrs
        else
          let val c = String.sub (raw, i) in
            if isSpace c orelse c = #"/" then loop (i + 1, attrs)
            else if c = #">" then List.rev attrs
            else
              let
                fun scanName j =
                  if j >= limit then j
                  else if isAttrChar (String.sub (raw, j)) then scanName (j + 1)
                  else j
                val nameEnd = scanName i
                val attrName = toLowerStr (String.substring (raw, i, nameEnd - i))

                fun skipNameEq j =
                  if j >= limit then (false, j)
                  else
                    let val ch = String.sub (raw, j) in
                      if isSpace ch then skipNameEq (j + 1)
                      else if ch = #"=" then (true, j + 1)
                      else (false, j)
                    end
                val (hasEq, valStartCandidate) = skipNameEq nameEnd
              in
                if not hasEq then
                  loop (valStartCandidate, (attrName, "") :: attrs)
                else
                  let
                    fun skipValSpace j =
                      if j >= limit then (NONE, j)
                      else
                        let val ch = String.sub (raw, j) in
                          if isSpace ch then skipValSpace (j + 1)
                          else if ch = #"\"" orelse ch = #"'" then (SOME ch, j + 1)
                          else (NONE, j)
                        end
                    val (quoteOpt, actualValStart) = skipValSpace valStartCandidate

                    fun scanVal j =
                      if j >= limit then j
                      else
                        let val ch = String.sub (raw, j) in
                          case quoteOpt of
                              SOME q => if ch = q then j else scanVal (j + 1)
                            | NONE => if isSpace ch orelse ch = #">" then j else scanVal (j + 1)
                        end
                    val valEnd = scanVal actualValStart
                    val attrVal = String.substring (raw, actualValStart, valEnd - actualValStart)
                    val nextIdx = case quoteOpt of SOME _ => valEnd + 1 | NONE => valEnd
                  in
                    loop (nextIdx, (attrName, attrVal) :: attrs)
                  end
              end
          end
    in
      loop (start, [])
    end

  (* Prescan algorithm on the first 1024 bytes *)
  fun prescanBytes (bytes : Word8Vector.vector) : WhatwgEncoding.encoding option =
    let
      val totalLen = Word8Vector.length bytes
      val scanLimit = if totalLen < 1024 then totalLen else 1024
      val raw = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 0, SOME scanLimit)))
      val n = size raw

      fun skipComment i =
        if i + 2 < n andalso String.substring (raw, i, 3) = "-->" then i + 3
        else if i >= n then n
        else skipComment (i + 1)

      fun scan (i) : WhatwgEncoding.encoding option =
        if i >= n then NONE
        else if i + 3 < n andalso String.substring (raw, i, 4) = "<!--" then
          scan (skipComment (i + 4))
        else if i + 4 < n andalso toLowerStr (String.substring (raw, i, 5)) = "<meta" then
          let
            val afterMeta = i + 5
            val validFollow =
              if afterMeta < n then
                let val c = String.sub (raw, afterMeta) in
                  isSpace c orelse c = #"/" orelse c = #">"
                end
              else false
          in
            if validFollow then
              let
                val attrs = scanMetaAttributes (raw, afterMeta, n)
                val charsetAttr = List.find (fn (k, _) => k = "charset") attrs
                val httpEquivAttr = List.find (fn (k, _) => k = "http-equiv") attrs
                val contentAttr = List.find (fn (k, _) => k = "content") attrs

                val candidateLabel =
                  case charsetAttr of
                      SOME (_, v) => SOME v
                    | NONE =>
                        case (httpEquivAttr, contentAttr) of
                            (SOME (_, eqVal), SOME (_, cVal)) =>
                              if toLowerStr (trimSpaces eqVal) = "content-type" then
                                extractCharsetFromContent cVal
                              else NONE
                          | _ => NONE
              in
                case candidateLabel of
                    SOME lbl =>
                      (case WhatwgEncoding.fromLabel lbl of
                           SOME WhatwgEncoding.Utf16BE => SOME WhatwgEncoding.Utf8
                         | SOME WhatwgEncoding.Utf16LE => SOME WhatwgEncoding.Utf8
                         | SOME enc => SOME enc
                         | NONE => scan (afterMeta + 1))
                  | NONE => scan (afterMeta + 1)
              end
            else
              scan (i + 1)
          end
        else
          scan (i + 1)
    in
      scan 0
    end

  fun sniff (cfg : HtmlConfig.config, initialBytes : Word8Vector.vector) : sniff_result =
    case HtmlConfig.encodingOf cfg of
        SOME explicitEnc =>
          {encoding = explicitEnc, confidence = Certain, skipBytes = 0}
      | NONE =>
          let
            val slice = Word8VectorSlice.full initialBytes
          in
            case WhatwgEncoding.sniffBom slice of
                SOME (bomEnc, skip) =>
                  {encoding = bomEnc, confidence = Certain, skipBytes = skip}
              | NONE =>
                  case prescanBytes initialBytes of
                      SOME prescanEnc =>
                        {encoding = prescanEnc, confidence = Tentative, skipBytes = 0}
                    | NONE =>
                        {encoding = HtmlConfig.fallbackEncodingOf cfg,
                         confidence = Tentative,
                         skipBytes = 0}
          end
end
