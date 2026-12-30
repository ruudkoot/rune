(* HTML character encoding sniffing (section 13.2.3.2): BOM sniffing, 1024-byte <meta>
   prescan, and fallback handling. *)

structure HtmlEncoding =
struct
  datatype confidence = Certain | Tentative

  type sniff_result = {
    encoding : Encoding.scheme,
    confidence : confidence,
    skipBytes : int
  }

  fun isSpace c =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\f"

  val toLowerChar = Ascii.toLowerChar
  val toLowerStr = Ascii.toLower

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

  (* The algorithm for extracting a character encoding from a meta element
     (WHATWG HTML 2.5.3): the label of the encoding `charset=` in `content`
     names, if it names a known encoding. *)
  fun extractCharsetFromContent (content : string) : string option =
    let
      val n = size content
      val lower = toLowerStr content
      fun skipWs i = if i < n andalso isSpace (String.sub (content, i)) then skipWs (i + 1) else i
      fun labelOf s = case Encoding.fromWhatwgLabel s of SOME _ => SOME s | NONE => NONE
      (* index of a later occurrence of `q` at or after `i` *)
      fun findChar (q, i) =
        if i >= n then NONE
        else if String.sub (content, i) = q then SOME i
        else findChar (q, i + 1)
      fun isCharsetAt i =
        String.sub (lower, i) = #"c" andalso
        String.sub (lower, i + 1) = #"h" andalso
        String.sub (lower, i + 2) = #"a" andalso
        String.sub (lower, i + 3) = #"r" andalso
        String.sub (lower, i + 4) = #"s" andalso
        String.sub (lower, i + 5) = #"e" andalso
        String.sub (lower, i + 6) = #"t"
      fun loop pos =
        let
          fun find i =
            if i + 7 > n then NONE
            else if isCharsetAt i then SOME i
            else find (i + 1)
        in
          case find pos of
              NONE => NONE
            | SOME i =>
                let
                  val j = skipWs (i + 7)
                in
                  if j >= n orelse String.sub (content, j) <> #"=" then
                    (* position moves to just before that next character *)
                    loop j
                  else
                    let
                      val k = skipWs (j + 1)
                    in
                      if k >= n then NONE
                      else
                        let val c = String.sub (content, k) in
                          if c = #"\"" orelse c = #"'" then
                            (case findChar (c, k + 1) of
                                 SOME e => labelOf (String.substring (content, k + 1, e - k - 1))
                               | NONE => NONE)
                          else
                            let
                              fun stop e =
                                if e >= n then e
                                else
                                  let val d = String.sub (content, e) in
                                    if isSpace d orelse d = #";" then e else stop (e + 1)
                                  end
                              val e = stop k
                            in
                              labelOf (String.substring (content, k, e - k))
                            end
                        end
                    end
                end
        end
    in
      loop 0
    end

  exception OutOfBytes

  (* "Get an XML encoding" (13.2.3.2): the `encoding` of a leading `<?xml`
     declaration, used when the prescan found no <meta>. *)
  fun getXmlEncoding (raw : string) : Encoding.scheme option =
    let
      val n = size raw
      fun at i = if i < n then SOME (String.sub (raw, i)) else NONE
      fun findFrom (needle, i, limit) =
        let val m = size needle in
          if i + m > limit then NONE
          else if String.substring (raw, i, m) = needle then SOME i
          else findFrom (needle, i + 1, limit)
        end
      fun skipLow i = if i < n andalso Char.ord (String.sub (raw, i)) <= 0x20 then skipLow (i + 1) else i
    in
      if n < 5 orelse String.substring (raw, 0, 5) <> "<?xml" then NONE
      else
        case findFrom (">", 0, n) of
            NONE => NONE
          | SOME declEnd =>
              case findFrom ("encoding", 0, declEnd) of
                  NONE => NONE
                | SOME e =>
                    let val p = skipLow (e + 8) in
                      if at p <> SOME #"=" then NONE
                      else
                        let
                          val q = skipLow (p + 1)
                        in
                          case at q of
                              SOME m =>
                                if m <> #"\"" andalso m <> #"'" then NONE
                                else
                                  (case findFrom (str m, q + 1, declEnd) of
                                       NONE => NONE
                                     | SOME endQ =>
                                         let val pot = String.substring (raw, q + 1, endQ - q - 1) in
                                           if CharVector.exists (fn c => Char.ord c <= 0x20) pot then NONE
                                           else
                                             (case Encoding.fromWhatwgLabel pot of
                                                  SOME Encoding.Utf16BE => SOME Encoding.Utf8
                                                | SOME Encoding.Utf16LE => SOME Encoding.Utf8
                                                | other => other)
                                         end)
                            | NONE => NONE
                        end
                    end
    end

  (* "Prescan a byte stream to determine its encoding" (13.2.3.2) over the
     first 1,024 bytes; running out of bytes aborts it, and the result is then
     the XML declaration's encoding, if any. *)
  fun prescanBytes (bytes : Word8Vector.vector) : Encoding.scheme option =
    let
      val totalLen = Word8Vector.length bytes
      val scanLimit = if totalLen < 1024 then totalLen else 1024
      val raw = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 0, SOME scanLimit)))
      val n = size raw
      fun byteAt i = if i < n then Char.ord (String.sub (raw, i)) else raise OutOfBytes
      fun charAt i = if i < n then String.sub (raw, i) else raise OutOfBytes
      val lowerAscii = Ascii.toLowerChar
      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\f"
      val isAlphaC = Ascii.isAlpha

      (* the first '>' at or after `i` *)
      fun gtFrom i = if charAt i = #">" then i else gtFrom (i + 1)

      (* "Get an attribute": the attribute (name, value), or NONE, and the
         position after it *)
      fun getAttribute (i0 : int) : (string * string) option * int =
        let
          fun skip i = let val c = charAt i in if isWs c orelse c = #"/" then skip (i + 1) else i end
          val i = skip i0
        in
          if charAt i = #">" then (NONE, i)
          else
            let
              fun finish s = String.implode (List.rev s)
              fun name (i, accRev) =
                let val c = charAt i in
                  if c = #"=" andalso not (List.null accRev) then value (i + 1, finish accRev)
                  else if isWs c then spaces (i, finish accRev)
                  else if c = #"/" orelse c = #">" then (SOME (finish accRev, ""), i)
                  else name (i + 1, lowerAscii c :: accRev)
                end
              and spaces (i, acc) =
                let val c = charAt i in
                  if isWs c then spaces (i + 1, acc)
                  else if c <> #"=" then (SOME (acc, ""), i)
                  else value (i + 1, acc)
                end
              and value (i, acc) =
                let val c = charAt i in
                  if isWs c then value (i + 1, acc)
                  else if c = #"\"" orelse c = #"'" then quoted (c, i + 1, acc, [])
                  else if c = #">" then (SOME (acc, ""), i)
                  else unquoted (i, acc, [])
                end
              and quoted (q, i, acc, vRev) =
                let val c = charAt i in
                  if c = q then (SOME (acc, finish vRev), i + 1)
                  else quoted (q, i + 1, acc, lowerAscii c :: vRev)
                end
              and unquoted (i, acc, vRev) =
                let val c = charAt i in
                  if isWs c orelse c = #">" then (SOME (acc, finish vRev), i)
                  else unquoted (i + 1, acc, lowerAscii c :: vRev)
                end
            in
              name (i, [])
            end
        end

      (* the attributes of a meta tag from `i`: the encoding it declares, and
         the position after its attributes *)
      fun metaAttributes (i0 : int) : Encoding.scheme option * int =
        let
          fun go (i, seen, gotPragma, needPragma, charset : Encoding.scheme option) =
            case getAttribute i of
                (NONE, i') => (i', gotPragma, needPragma, charset)
              | (SOME (name, v), i') =>
                  if List.exists (fn x => x = name) seen then go (i', seen, gotPragma, needPragma, charset)
                  else
                    let val seen' = name :: seen in
                      if name = "http-equiv" then
                        go (i', seen', gotPragma orelse v = "content-type", needPragma, charset)
                      else if name = "content" then
                        (case charset of
                             NONE =>
                               (case extractCharsetFromContent v of
                                    SOME lbl =>
                                      (case Encoding.fromWhatwgLabel lbl of
                                           SOME enc => go (i', seen', gotPragma, SOME true, SOME enc)
                                         | NONE => go (i', seen', gotPragma, needPragma, charset))
                                  | NONE => go (i', seen', gotPragma, needPragma, charset))
                           | SOME _ => go (i', seen', gotPragma, needPragma, charset))
                      else if name = "charset" then
                        (case Encoding.fromWhatwgLabel v of
                             SOME enc => go (i', seen', gotPragma, SOME false, SOME enc)
                           | NONE => go (i', seen', gotPragma, needPragma, charset))
                      else go (i', seen', gotPragma, needPragma, charset)
                    end
          val (pos, gotPragma, needPragma, charset) = go (i0, [], false, NONE, NONE)
          val result =
            case needPragma of
                NONE => NONE
              | SOME true => if gotPragma then charset else NONE
              | SOME false => charset
          val mapped =
            case result of
                SOME Encoding.Utf16BE => SOME Encoding.Utf8
              | SOME Encoding.Utf16LE => SOME Encoding.Utf8
              | SOME Encoding.XUserDefined => SOME Encoding.Windows1252
              | other => other
        in
          (mapped, pos)
        end

      fun lowerSub (i, len) =
        if i + len <= n then String.map lowerAscii (String.substring (raw, i, len)) else ""

      fun loop (i : int) : Encoding.scheme option =
        if i >= n then raise OutOfBytes
        else if charAt i <> #"<" then loop (i + 1)
        else if lowerSub (i, 4) = "<!--" then
          (* the first '>' preceded by two '-', after the '<'; the dashes may
             be those of the opening *)
          let
            fun findEnd j =
              if charAt j = #">" andalso j - 2 >= i + 2 andalso charAt (j - 1) = #"-" andalso charAt (j - 2) = #"-"
              then j else findEnd (j + 1)
          in
            loop (findEnd (i + 4) + 1)
          end
        else if lowerSub (i, 5) = "<meta" andalso i + 5 < n
                andalso (let val c = String.sub (raw, i + 5) in isWs c orelse c = #"/" end) then
          (case metaAttributes (i + 5) of
               (SOME e, _) => SOME e
             | (NONE, j) => loop (j + 1))
        else if i + 1 < n andalso (isAlphaC (String.sub (raw, i + 1))
                orelse (String.sub (raw, i + 1) = #"/" andalso i + 2 < n andalso isAlphaC (String.sub (raw, i + 2)))) then
          let
            fun toDelim j =
              let val c = charAt j in if isWs c orelse c = #">" then j else toDelim (j + 1) end
            fun attrs j = case getAttribute j of (NONE, j') => j' | (SOME _, j') => attrs j'
          in
            loop (attrs (toDelim (i + 1)) + 1)
          end
        else if i + 1 < n andalso (let val c = String.sub (raw, i + 1) in c = #"!" orelse c = #"/" orelse c = #"?" end) then
          loop (gtFrom (i + 1) + 1)
        else loop (i + 1)

      fun utf16Xml () =
        if n >= 6 andalso String.substring (raw, 0, 6) = "<\000?\000x\000" then SOME Encoding.Utf16LE
        else if n >= 6 andalso String.substring (raw, 0, 6) = "\000<\000?\000x" then SOME Encoding.Utf16BE
        else NONE
    in
      case utf16Xml () of
          SOME e => SOME e
        | NONE =>
            (loop 0 handle OutOfBytes => getXmlEncoding raw)
    end

  fun sniffWhatwgBom (sl : Word8VectorSlice.slice) : (Encoding.scheme * int) option =
    let
      val n = Word8VectorSlice.length sl
      fun at i = Word8.toInt (Word8VectorSlice.sub (sl, i))
    in
      if n >= 3 andalso at 0 = 0xEF andalso at 1 = 0xBB andalso at 2 = 0xBF then
        SOME (Encoding.Utf8, 3)
      else if n >= 2 andalso at 0 = 0xFE andalso at 1 = 0xFF then
        SOME (Encoding.Utf16BE, 2)
      else if n >= 2 andalso at 0 = 0xFF andalso at 1 = 0xFE then
        SOME (Encoding.Utf16LE, 2)
      else
        NONE
    end

  fun sniff (cfg : HtmlConfig.config, initialBytes : Word8Vector.vector) : sniff_result =
    let
      val slice = Word8VectorSlice.full initialBytes
    in
      (* WHATWG 13.2.3.2: a BOM first, then the transport encoding, then the
         prescan, then the fallback *)
      case sniffWhatwgBom slice of
          SOME (bomEnc, skip) =>
            {encoding = bomEnc, confidence = Certain, skipBytes = skip}
        | NONE =>
            case HtmlConfig.encodingOf cfg of
                SOME explicitEnc =>
                  {encoding = explicitEnc, confidence = Certain, skipBytes = 0}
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
