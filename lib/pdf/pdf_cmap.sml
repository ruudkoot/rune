(* Internal PDF /ToUnicode CMap builder and parser (Adobe Tech Note #5411,
   ISO 32000-2 section 9.10.3), WinAnsi / MacRoman / Standard / Symbol /
   ZapfDingbats encoding tables, Adobe Glyph List lookup, and Standard 14
   AFM advance-width tables. *)
structure PdfCmap =
struct
  (* ---- Hex formatting helpers ---- *)

  fun hex4 (n : int) : string =
    let
      val v = Word.andb (Word.fromInt n, 0wxFFFF)
      fun d sh = PdfLex.hexCharUpper (Word.toInt (Word.andb (Word.>> (v, sh), 0wxF)))
    in
      CharVector.fromList [d 0w12, d 0w8, d 0w4, d 0w0]
    end

  fun encodeUnicodeHex (cp : int) : string =
    if cp <= 0xFFFF then hex4 cp
    else
      let
        val u = cp - 0x10000
        val hi = 0xD800 + (u div 1024)
        val lo = 0xDC00 + (u mod 1024)
      in
        hex4 hi ^ hex4 lo
      end

  (* ---- Adobe Tech Note #5411 /ToUnicode CMap builder ---- *)

  fun buildToUnicodeCMap (pairs : (int * int) list) : Word8Vector.vector =
    let
      (* Sort by ascending GID and deduplicate, retaining valid BMP/astral scalars *)
      val tbl =
        List.foldl (fn ((gid, cp), m) =>
          if gid >= 0 andalso gid <= 0xFFFF andalso Utf8.isScalar cp then
            IntMap.insertIfAbsent (m, gid, cp)
          else m) IntMap.empty pairs
      val sorted = IntMap.toList tbl

      fun splitChunks ([], _) = []
        | splitChunks (xs, k) =
            let
              fun takeN (0, ys, acc) = (List.rev acc, ys)
                | takeN (_, [], acc) = (List.rev acc, [])
                | takeN (m, y :: ys, acc) = takeN (m - 1, ys, y :: acc)
              val (chunk, rest) = takeN (k, xs, [])
            in
              chunk :: splitChunks (rest, k)
            end

      val b = PdfLex.mkBuf (256 + List.length sorted * 18)
      val () = (
        PdfLex.bufPushString (b, "/CIDInit /ProcSet findresource begin\n");
        PdfLex.bufPushString (b, "12 dict begin\n");
        PdfLex.bufPushString (b, "begincmap\n");
        PdfLex.bufPushString (b, "/CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def\n");
        PdfLex.bufPushString (b, "/CMapName /Adobe-Identity-UCS def\n");
        PdfLex.bufPushString (b, "/CMapType 2 def\n");
        PdfLex.bufPushString (b, "1 begincodespacerange\n");
        PdfLex.bufPushString (b, "<0000> <FFFF>\n");
        PdfLex.bufPushString (b, "endcodespacerange\n")
      )
      val () =
        List.app (fn chunk => (
          PdfLex.bufPushString (b, PdfLex.formatInt (List.length chunk) ^ " beginbfchar\n");
          List.app (fn (gid, cp) =>
            PdfLex.bufPushString (b, "<" ^ hex4 gid ^ "> <" ^ encodeUnicodeHex cp ^ ">\n")) chunk;
          PdfLex.bufPushString (b, "endbfchar\n")
        )) (splitChunks (sorted, 100))
      val () = (
        PdfLex.bufPushString (b, "endcmap\n");
        PdfLex.bufPushString (b, "CMapName currentdict /CMap defineresource pop\n");
        PdfLex.bufPushString (b, "end\n");
        PdfLex.bufPushString (b, "end\n")
      )
    in
      PdfLex.bufToVector b
    end

  (* ---- Adobe /ToUnicode CMap parser ---- *)

  datatype cmap_tok =
      CHex of Word8Vector.vector
    | CWord of string
    | CLBrack
    | CRBrack

  fun lexCMap (v : Word8Vector.vector) : cmap_tok list =
    let
      val n = Word8Vector.length v
      fun bAt i = Word8.toInt (Word8Vector.sub (v, i))

      fun parseHex (pos0 : int) : Word8Vector.vector * int =
        let
          val buf = PdfLex.mkBuf 8
          fun loop (p, pending : int option) =
            if p >= n then
              (case pending of SOME hi => PdfLex.bufPushIntByte (buf, hi * 16) | NONE => ();
               (PdfLex.bufToVector buf, p))
            else
              let val c = bAt p
              in
                if c = 0x3E (* '>' *) then
                  (case pending of SOME hi => PdfLex.bufPushIntByte (buf, hi * 16) | NONE => ();
                   (PdfLex.bufToVector buf, p + 1))
                else if PdfLex.isWhitespaceByte c then
                  loop (p + 1, pending)
                else
                  case PdfLex.hexDigitVal c of
                    SOME d =>
                      (case pending of
                         NONE => loop (p + 1, SOME d)
                       | SOME hi => (PdfLex.bufPushIntByte (buf, hi * 16 + d); loop (p + 1, NONE)))
                  | NONE => loop (p + 1, pending)
              end
        in
          loop (pos0 + 1, NONE)
        end

      fun skipLitStr (pos0 : int) : int =
        let
          fun loop (p, depth) =
            if p >= n then p
            else
              let val c = bAt p
              in
                if c = 0x5C (* '\\' *) then loop (p + 2, depth)
                else if c = 0x28 (* '(' *) then loop (p + 1, depth + 1)
                else if c = 0x29 (* ')' *) then
                  if depth <= 1 then p + 1 else loop (p + 1, depth - 1)
                else loop (p + 1, depth)
              end
        in
          loop (pos0 + 1, 1)
        end

      fun loop (pos0, acc) =
        let val p = PdfLex.skipWsAndComments (v, pos0)
        in
          if p >= n then List.rev acc
          else
            let val c = bAt p
            in
              if c = 0x3C (* '<' *) then
                if p + 1 < n andalso bAt (p + 1) = 0x3C then loop (p + 2, acc)
                else
                  let val (bs, p') = parseHex p
                  in loop (p', CHex bs :: acc) end
              else if c = 0x3E (* '>' *) then
                loop (p + 1, acc)
              else if c = 0x5B (* '[' *) then
                loop (p + 1, CLBrack :: acc)
              else if c = 0x5D (* ']' *) then
                loop (p + 1, CRBrack :: acc)
              else if c = 0x28 (* '(' *) then
                loop (skipLitStr p, acc)
              else if c = 0x2F (* '/' *) then
                let val (_, p') = PdfLex.readRegularToken (v, p + 1)
                in loop (p', acc) end
              else if PdfLex.isDelimiterByte c then
                loop (p + 1, acc)
              else
                let val (w, p') = PdfLex.readRegularToken (v, p)
                in loop (p', CWord w :: acc) end
            end
        end
    in
      loop (0, [])
    end

  val maxCmapIntDiv256 : int =
    case Int.maxInt of
      SOME m => m div 256
    | NONE => 8388607

  val maxCmapIntMod256 : int =
    case Int.maxInt of
      SOME m => m mod 256
    | NONE => 255

  fun bytesToIntOpt (bs : Word8Vector.vector) : int option =
    let
      val n = Word8Vector.length bs
      fun lp (i, acc) =
        if i >= n then SOME acc
        else
          let val b = Word8.toInt (Word8Vector.sub (bs, i))
          in
            if acc > maxCmapIntDiv256 orelse (acc = maxCmapIntDiv256 andalso b > maxCmapIntMod256) then
              NONE
            else
              lp (i + 1, acc * 256 + b)
          end
    in
      if n = 0 then NONE else lp (0, 0)
    end

  fun decodeUtf16BeCps (bs : Word8Vector.vector) : int list =
    let
      val n = Word8Vector.length bs
    in
      if n = 0 then []
      else if n mod 2 = 0 then
        Utf8.explode (Encoding.decodeBytesWith (Encoding.Utf16BE, Encoding.Replace, bs))
      else
        let
          val headCps =
            if n = 1 then []
            else
              Utf8.explode (Encoding.decodeBytesWith (
                Encoding.Utf16BE, Encoding.Replace,
                Word8VectorSlice.vector (Word8VectorSlice.slice (bs, 0, SOME (n - 1)))))
        in
          headCps @ [Word8.toInt (Word8Vector.sub (bs, n - 1))]
        end
    end

  (* Increment the final UTF-16BE scalar / code unit of `base` by `delta`,
     handling UTF-16BE surrogate pair carries across 0xDFFF -> 0xDC00 cleanly. *)
  fun incrementHexBytes (base : Word8Vector.vector, delta : int) : Word8Vector.vector =
    let
      val n = Word8Vector.length base
    in
      if n = 0 orelse delta = 0 then base
      else
        let
          val arr = Word8Array.tabulate (n, fn i => Word8Vector.sub (base, i))
          val handledSurrogate =
            if n >= 4 andalso n mod 2 = 0 then
              let
                val hi = Binary.getU16BE (base, n - 4)
                val lo = Binary.getU16BE (base, n - 2)
              in
                if hi >= 0xD800 andalso hi <= 0xDBFF
                   andalso lo >= 0xDC00 andalso lo <= 0xDFFF
                then
                  let
                    val cp = 0x10000 + (hi - 0xD800) * 1024 + (lo - 0xDC00)
                    val cp' = cp + delta
                  in
                    if cp' >= 0x10000 andalso cp' <= 0x10FFFF then
                      let
                        val u = cp' - 0x10000
                        val hi' = 0xD800 + (u div 1024)
                        val lo' = 0xDC00 + (u mod 1024)
                      in
                        Binary.setU16BE (arr, n - 4, hi');
                        Binary.setU16BE (arr, n - 2, lo');
                        true
                      end
                    else false
                  end
                else false
              end
            else false
          fun addCarry (idx, carry) =
            if idx < 0 orelse carry = 0 then ()
            else
              let val sum = Word8.toInt (Word8Array.sub (arr, idx)) + carry
              in
                Word8Array.update (arr, idx, Word8.fromInt (sum mod 256));
                addCarry (idx - 1, sum div 256)
              end
          val () = if handledSurrogate then () else addCarry (n - 1, delta)
        in
          Word8Array.vector arr
        end
    end

  type parsed_cmap = {
    codeLens : int list, (* distinct codespace byte lengths encountered, e.g. [2] or [1] *)
    entries : (int * int list) list
  }

  fun parseToUnicodeCMapFull (v : Word8Vector.vector) : parsed_cmap =
    let
      val toks = lexCMap v
      val budgetRef = ref 65536

      fun addCodeLen (len : int, lens : int list) : int list =
        if len <= 0 orelse List.exists (fn x => x = len) lens then lens
        else len :: lens

      fun parseCodespace ([], lens) = ([], lens)
        | parseCodespace (CWord "endcodespacerange" :: rest, lens) = (rest, lens)
        | parseCodespace (CHex lo :: CHex hi :: rest, lens) =
            let val l = Int.max (Word8Vector.length lo, Word8Vector.length hi)
            in parseCodespace (rest, addCodeLen (l, lens)) end
        | parseCodespace (_ :: rest, lens) = parseCodespace (rest, lens)

      fun parseBfChar ([], m) = ([], m)
        | parseBfChar (CWord "endbfchar" :: rest, m) = (rest, m)
        | parseBfChar (CHex src :: CHex dst :: rest, m) =
            if !budgetRef <= 0 then parseBfChar (rest, m)
            else
              (case bytesToIntOpt src of
                 NONE => parseBfChar (rest, m)
               | SOME code =>
                   let
                     val () = budgetRef := !budgetRef - 1
                     val cps = decodeUtf16BeCps dst
                   in
                     parseBfChar (rest, IntMap.insert (m, code, cps))
                   end)
        | parseBfChar (_ :: rest, m) = parseBfChar (rest, m)

      fun readHexArray ([], acc) = ([], List.rev acc)
        | readHexArray (CRBrack :: rest, acc) = (rest, List.rev acc)
        | readHexArray (CHex h :: rest, acc) = readHexArray (rest, h :: acc)
        | readHexArray (_ :: rest, acc) = readHexArray (rest, acc)

      fun parseBfRange ([], m) = ([], m)
        | parseBfRange (CWord "endbfrange" :: rest, m) = (rest, m)
        | parseBfRange (CHex loB :: CHex hiB :: CHex dstB :: rest, m) =
            let
              val rem = !budgetRef
            in
              if rem <= 0 then parseBfRange (rest, m)
              else
                case (bytesToIntOpt loB, bytesToIntOpt hiB) of
                  (SOME lo, SOME hi) =>
                    if hi < lo then parseBfRange (rest, m)
                    else
                      let
                        val span = Int.min (hi - lo, rem - 1)
                        val () = budgetRef := rem - (span + 1)
                        fun fill (k, acc) =
                          if k > span then acc
                          else
                            let
                              val bs = incrementHexBytes (dstB, k)
                              val cps = decodeUtf16BeCps bs
                            in
                              fill (k + 1, IntMap.insert (acc, lo + k, cps))
                            end
                      in
                        parseBfRange (rest, fill (0, m))
                      end
                | _ => parseBfRange (rest, m)
            end
        | parseBfRange (CHex loB :: CHex hiB :: CLBrack :: rest, m) =
            let
              val (afterArr, items) = readHexArray (rest, [])
            in
              if !budgetRef <= 0 then parseBfRange (afterArr, m)
              else
                case (bytesToIntOpt loB, bytesToIntOpt hiB) of
                  (SOME lo, SOME hi) =>
                    let
                      fun fill (_, [], acc) = acc
                        | fill (code, h :: hs, acc) =
                            if code > hi orelse !budgetRef <= 0 then acc
                            else
                              let
                                val () = budgetRef := !budgetRef - 1
                                val acc' = IntMap.insert (acc, code, decodeUtf16BeCps h)
                              in
                                if code = hi then acc'
                                else fill (code + 1, hs, acc')
                              end
                    in
                      parseBfRange (afterArr, fill (lo, items, m))
                    end
                | _ => parseBfRange (afterArr, m)
            end
        | parseBfRange (_ :: rest, m) = parseBfRange (rest, m)

      fun scan ([], lens, m) = (lens, m)
        | scan (CWord "begincodespacerange" :: rest, lens, m) =
            let val (rest', lens') = parseCodespace (rest, lens)
            in scan (rest', lens', m) end
        | scan (CWord "beginbfchar" :: rest, lens, m) =
            let val (rest', m') = parseBfChar (rest, m)
            in scan (rest', lens, m') end
        | scan (CWord "beginbfrange" :: rest, lens, m) =
            let val (rest', m') = parseBfRange (rest, m)
            in scan (rest', lens, m') end
        | scan (_ :: rest, lens, m) = scan (rest, lens, m)

      val (lens, tbl) = scan (toks, [], IntMap.empty)
      val entries = IntMap.toList tbl
    in
      {codeLens = List.rev lens, entries = entries}
    end

  fun parseToUnicodeCMap (v : Word8Vector.vector) : (int * int list) list =
    #entries (parseToUnicodeCMapFull v)

  (* ---- WinAnsiEncoding (ISO 32000-2 Annex D.2 / Windows-1252) ---- *)

  val winAnsiTable : int vector =
    Vector.tabulate (256, fn b =>
      if b < 0x80 then b
      else if b >= 0xA0 then b
      else
        case b of
          0x80 => 0x20AC
        | 0x82 => 0x201A
        | 0x83 => 0x0192
        | 0x84 => 0x201E
        | 0x85 => 0x2026
        | 0x86 => 0x2020
        | 0x87 => 0x2021
        | 0x88 => 0x02C6
        | 0x89 => 0x2030
        | 0x8A => 0x0160
        | 0x8B => 0x2039
        | 0x8C => 0x0152
        | 0x8E => 0x017D
        | 0x91 => 0x2018
        | 0x92 => 0x2019
        | 0x93 => 0x201C
        | 0x94 => 0x201D
        | 0x95 => 0x2022
        | 0x96 => 0x2013
        | 0x97 => 0x2014
        | 0x98 => 0x02DC
        | 0x99 => 0x2122
        | 0x9A => 0x0161
        | 0x9B => 0x203A
        | 0x9C => 0x0153
        | 0x9E => 0x017E
        | 0x9F => 0x0178
        | _ => 0x2022)

  fun winAnsiToUnicode (b : int) : int =
    if b >= 0 andalso b < 256 then Vector.sub (winAnsiTable, b) else 0xFFFD

  fun unicodeToWinAnsi (cp : int) : int option =
    if cp >= 0 andalso cp <= 0x7F then SOME cp
    else if cp >= 0xA0 andalso cp <= 0xFF then SOME cp
    else
      case cp of
        0x20AC => SOME 0x80
      | 0x201A => SOME 0x82
      | 0x0192 => SOME 0x83
      | 0x201E => SOME 0x84
      | 0x2026 => SOME 0x85
      | 0x2020 => SOME 0x86
      | 0x2021 => SOME 0x87
      | 0x02C6 => SOME 0x88
      | 0x2030 => SOME 0x89
      | 0x0160 => SOME 0x8A
      | 0x2039 => SOME 0x8B
      | 0x0152 => SOME 0x8C
      | 0x017D => SOME 0x8E
      | 0x2018 => SOME 0x91
      | 0x2019 => SOME 0x92
      | 0x201C => SOME 0x93
      | 0x201D => SOME 0x94
      | 0x2022 => SOME 0x95
      | 0x2013 => SOME 0x96
      | 0x2014 => SOME 0x97
      | 0x02DC => SOME 0x98
      | 0x2122 => SOME 0x99
      | 0x0161 => SOME 0x9A
      | 0x203A => SOME 0x9B
      | 0x0153 => SOME 0x9C
      | 0x017E => SOME 0x9E
      | 0x0178 => SOME 0x9F
      | _ => NONE

  (* ---- MacRomanEncoding (ISO 32000-2 Annex D.2) ---- *)

  val macRomanHigh128 : int vector =
    Vector.fromList (Utf8.explode (
      Encoding.decodeBytesWith (
        Encoding.MacRoman, Encoding.Replace,
        Word8Vector.tabulate (128, fn i => Word8.fromInt (0x80 + i)))))

  fun macRomanToUnicode (b : int) : int =
    if b >= 0 andalso b < 0x80 then b
    else if b >= 0x80 andalso b <= 0xFF then Vector.sub (macRomanHigh128, b - 0x80)
    else 0xFFFD

  (* ---- StandardEncoding (ISO 32000-2 Annex D.2) ---- *)

  fun standardEncToUnicode (b : int) : int =
    if b = 0x27 then 0x2019
    else if b = 0x60 then 0x2018
    else if b >= 0 andalso b < 0x80 then b
    else
      case b of
        0xA1 => 0x00A1 | 0xA2 => 0x00A2 | 0xA3 => 0x00A3 | 0xA4 => 0x2044
      | 0xA5 => 0x00A5 | 0xA6 => 0x0192 | 0xA7 => 0x00A7 | 0xA8 => 0x00A4
      | 0xA9 => 0x0027 | 0xAA => 0x201C | 0xAB => 0x00AB | 0xAC => 0x2039
      | 0xAD => 0x203A | 0xAE => 0xFB01 | 0xAF => 0xFB02 | 0xB1 => 0x2013
      | 0xB2 => 0x2020 | 0xB3 => 0x2021 | 0xB4 => 0x00B7 | 0xB6 => 0x00B6
      | 0xB7 => 0x2022 | 0xB8 => 0x201A | 0xB9 => 0x201E | 0xBA => 0x201D
      | 0xBB => 0x00BB | 0xBC => 0x2026 | 0xBD => 0x2030 | 0xBF => 0x00BF
      | 0xC1 => 0x0060 | 0xC2 => 0x00B4 | 0xC3 => 0x02C6 | 0xC4 => 0x02DC
      | 0xC5 => 0x00AF | 0xC6 => 0x02D8 | 0xC7 => 0x02D9 | 0xC8 => 0x00A8
      | 0xCA => 0x02DA | 0xCB => 0x00B8 | 0xCD => 0x02DD | 0xCE => 0x02DB
      | 0xCF => 0x02C7 | 0xD0 => 0x2014 | 0xE1 => 0x00C6 | 0xE3 => 0x00AA
      | 0xE8 => 0x0141 | 0xE9 => 0x00D8 | 0xEA => 0x0152 | 0xEB => 0x00BA
      | 0xF1 => 0x00E6 | 0xF5 => 0x0131 | 0xF8 => 0x0142 | 0xF9 => 0x00F8
      | 0xFA => 0x0153 | 0xFB => 0x00DF
      | _ => b

  (* ---- Symbol and ZapfDingbats basic mappings ---- *)

  val symbolPairs : (int * int) list = [
    (0x20, 0x0020), (0x41, 0x0391), (0x42, 0x0392), (0x43, 0x03A7),
    (0x44, 0x0394), (0x45, 0x0395), (0x46, 0x03A6), (0x47, 0x0393),
    (0x48, 0x0397), (0x49, 0x0399), (0x4B, 0x039A), (0x4C, 0x039B),
    (0x4D, 0x039C), (0x4E, 0x039D), (0x4F, 0x039F), (0x50, 0x03A0),
    (0x51, 0x0398), (0x52, 0x03A1), (0x53, 0x03A3), (0x54, 0x03A4),
    (0x55, 0x03A5), (0x57, 0x03A9), (0x58, 0x039E), (0x59, 0x03A8),
    (0x5A, 0x0396), (0x61, 0x03B1), (0x62, 0x03B2), (0x63, 0x03C7),
    (0x64, 0x03B4), (0x65, 0x03B5), (0x66, 0x03C6), (0x67, 0x03B3),
    (0x68, 0x03B7), (0x69, 0x03B9), (0x6B, 0x03BA), (0x6C, 0x03BB),
    (0x6D, 0x03BC), (0x6E, 0x03BD), (0x6F, 0x03BF), (0x70, 0x03C0),
    (0x71, 0x03B8), (0x72, 0x03C1), (0x73, 0x03C3), (0x74, 0x03C4),
    (0x75, 0x03C5), (0x77, 0x03C9), (0x78, 0x03BE), (0x79, 0x03C8),
    (0x7A, 0x03B6), (0xA3, 0x2264), (0xA5, 0x221E), (0xB1, 0x00B1),
    (0xB3, 0x2265), (0xB4, 0x00D7), (0xB8, 0x00F7), (0xB9, 0x2260),
    (0xBB, 0x2248), (0xD6, 0x221A), (0xE5, 0x2211)
  ]

  fun symbolToUnicode (b : int) : int =
    case List.find (fn (c, _) => c = b) symbolPairs of
      SOME (_, u) => u
    | NONE => if b >= 0x20 andalso b <= 0x7E then b else 0xFFFD

  fun unicodeToSymbol (cp : int) : int option =
    case List.find (fn (_, u) => u = cp) symbolPairs of
      SOME (c, _) => SOME c
    | NONE => if cp >= 0x20 andalso cp <= 0x7E then SOME cp else NONE

  fun zapfToUnicode (b : int) : int =
    if b = 0x20 then 0x0020
    else if b >= 0x21 andalso b <= 0x7E then 0x2700 + (b - 0x20)
    else 0xFFFD

  fun unicodeToZapf (cp : int) : int option =
    if cp = 0x0020 then SOME 0x20
    else if cp >= 0x2701 andalso cp <= 0x275E then SOME (0x20 + (cp - 0x2700))
    else if cp >= 0x21 andalso cp <= 0x7E then SOME cp
    else NONE

  (* ---- Adobe Glyph List (AGL) subset for /Encoding /Differences ---- *)

  fun parseHexExact (s : string, start : int, len : int) : int option =
    if start + len > String.size s then NONE
    else
      let
        fun lp (i, acc) =
          if i >= len then SOME acc
          else
            case Hex.digitVal (String.sub (s, start + i)) of
              SOME d => lp (i + 1, acc * 16 + d)
            | NONE => NONE
      in
        lp (0, 0)
      end

  val aglCommon : (string * int list) list = [
    ("space", [0x20]), ("exclam", [0x21]), ("quotedbl", [0x22]),
    ("numbersign", [0x23]), ("dollar", [0x24]), ("percent", [0x25]),
    ("ampersand", [0x26]), ("quotesingle", [0x27]), ("parenleft", [0x28]),
    ("parenright", [0x29]), ("asterisk", [0x2A]), ("plus", [0x2B]),
    ("comma", [0x2C]), ("hyphen", [0x2D]), ("minus", [0x2212]),
    ("period", [0x2E]), ("slash", [0x2F]),
    ("zero", [0x30]), ("one", [0x31]), ("two", [0x32]), ("three", [0x33]),
    ("four", [0x34]), ("five", [0x35]), ("six", [0x36]), ("seven", [0x37]),
    ("eight", [0x38]), ("nine", [0x39]),
    ("colon", [0x3A]), ("semicolon", [0x3B]), ("less", [0x3C]),
    ("equal", [0x3D]), ("greater", [0x3E]), ("question", [0x3F]),
    ("at", [0x40]), ("bracketleft", [0x5B]), ("backslash", [0x5C]),
    ("bracketright", [0x5D]), ("asciicircum", [0x5E]), ("underscore", [0x5F]),
    ("grave", [0x60]), ("braceleft", [0x7B]), ("bar", [0x7C]),
    ("braceright", [0x7D]), ("asciitilde", [0x7E]),
    ("Euro", [0x20AC]), ("endash", [0x2013]), ("emdash", [0x2014]),
    ("quoteleft", [0x2018]), ("quoteright", [0x2019]),
    ("quotedblleft", [0x201C]), ("quotedblright", [0x201D]),
    ("bullet", [0x2022]), ("ellipsis", [0x2026]), ("trademark", [0x2122]),
    ("copyright", [0x00A9]), ("registered", [0x00AE]), ("degree", [0x00B0]),
    ("plusminus", [0x00B1]), ("multiply", [0x00D7]), ("divide", [0x00F7]),
    ("fi", [0x66, 0x69]), ("fl", [0x66, 0x6C]), ("ff", [0x66, 0x66]),
    ("ffi", [0x66, 0x66, 0x69]), ("ffl", [0x66, 0x66, 0x6C]),
    ("Adieresis", [0x00C4]), ("Odieresis", [0x00D6]), ("Udieresis", [0x00DC]),
    ("adieresis", [0x00E4]), ("odieresis", [0x00F6]), ("udieresis", [0x00FC]),
    ("eacute", [0x00E9]), ("egrave", [0x00E8]), ("ecircumflex", [0x00EA]),
    ("aacute", [0x00E1]), ("agrave", [0x00E0]), ("acircumflex", [0x00E2]),
    ("ccedilla", [0x00E7]), ("ntilde", [0x00F1]), ("germandbls", [0x00DF]),
    ("Eacute", [0x00C9]), ("Aacute", [0x00C1]), ("Ccedilla", [0x00C7]),
    ("Ntilde", [0x00D1]), ("nbspace", [0x00A0]), ("nonbreakingspace", [0x00A0])
  ]

  fun glyphNameToUnicode (rawName : string) : int list option =
    let
      (* Strip any '.' suffix per AGLFN *)
      val name =
        case String.fields (fn c => c = #".") rawName of
          base :: _ => base
        | [] => rawName
      val sz = String.size name
    in
      if sz = 0 then NONE
      else if sz = 1 then
        let val c = Char.ord (String.sub (name, 0))
        in
          if (c >= 0x41 andalso c <= 0x5A) orelse (c >= 0x61 andalso c <= 0x7A) then
            SOME [c]
          else NONE
        end
      else if String.isPrefix "uni" name andalso sz >= 7 andalso (sz - 3) mod 4 = 0 then
        let
          fun lp (i, acc) =
            if i >= sz then SOME (List.rev acc)
            else
              case parseHexExact (name, i, 4) of
                SOME cp => if Utf8.isScalar cp then lp (i + 4, cp :: acc) else NONE
              | NONE => NONE
        in
          lp (3, [])
        end
      else if String.isPrefix "u" name andalso sz >= 5 andalso sz <= 7 then
        (case parseHexExact (name, 1, sz - 1) of
           SOME cp => if Utf8.isScalar cp then SOME [cp] else NONE
         | NONE => NONE)
      else
        case List.find (fn (k, _) => k = name) aglCommon of
          SOME (_, cps) => SOME cps
        | NONE => NONE
    end

  (* ---- Authentic Adobe Core 14 AFM ASCII 0x20..0x7E advance widths ---- *)

  val helvWidths : int vector = Vector.fromList [
    278, 278, 355, 556, 556, 889, 667, 191, 333, 333, 389, 584, 278, 333, 278, 278,
    556, 556, 556, 556, 556, 556, 556, 556, 556, 556, 278, 278, 584, 584, 584, 556,
    1015, 667, 667, 722, 722, 667, 611, 778, 722, 278, 500, 667, 556, 833, 722, 778,
    667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 278, 278, 278, 469, 556,
    333, 556, 556, 500, 556, 556, 278, 556, 556, 222, 222, 500, 222, 833, 556, 556,
    556, 556, 333, 500, 278, 556, 500, 722, 500, 500, 500, 334, 260, 334, 584
  ]

  val helvBoldWidths : int vector = Vector.fromList [
    278, 333, 474, 556, 556, 889, 722, 238, 333, 333, 389, 584, 278, 333, 278, 278,
    556, 556, 556, 556, 556, 556, 556, 556, 556, 556, 333, 333, 584, 584, 584, 611,
    975, 722, 722, 722, 722, 667, 611, 778, 722, 278, 556, 722, 611, 833, 722, 778,
    667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 333, 278, 333, 584, 556,
    333, 556, 611, 556, 611, 556, 333, 611, 611, 278, 278, 556, 278, 889, 611, 611,
    611, 611, 389, 556, 333, 611, 556, 778, 556, 556, 500, 389, 280, 389, 584
  ]

  val timesWidths : int vector = Vector.fromList [
    250, 333, 408, 500, 500, 833, 778, 180, 333, 333, 500, 564, 250, 333, 250, 278,
    500, 500, 500, 500, 500, 500, 500, 500, 500, 500, 278, 278, 564, 564, 564, 444,
    921, 722, 667, 667, 722, 611, 556, 722, 722, 333, 389, 722, 611, 889, 722, 722,
    556, 722, 667, 556, 611, 722, 722, 944, 722, 722, 611, 333, 278, 333, 469, 500,
    333, 444, 500, 444, 500, 444, 333, 500, 500, 278, 278, 500, 278, 778, 500, 500,
    500, 500, 333, 389, 278, 500, 500, 722, 500, 500, 444, 480, 200, 480, 541
  ]

  val timesBoldWidths : int vector = Vector.fromList [
    250, 333, 555, 500, 500, 1000, 833, 278, 333, 333, 500, 570, 250, 333, 250, 278,
    500, 500, 500, 500, 500, 500, 500, 500, 500, 500, 333, 333, 570, 570, 570, 500,
    930, 722, 667, 722, 722, 667, 611, 778, 778, 389, 500, 778, 667, 944, 722, 778,
    611, 778, 722, 556, 667, 722, 722, 1000, 722, 722, 667, 333, 278, 333, 581, 500,
    333, 500, 556, 444, 556, 444, 333, 500, 556, 278, 333, 556, 278, 833, 556, 500,
    556, 556, 444, 389, 333, 556, 500, 722, 500, 500, 444, 394, 220, 394, 520
  ]

  val timesItalicWidths : int vector = Vector.fromList [
    250, 333, 420, 500, 500, 833, 778, 214, 333, 333, 500, 675, 250, 333, 250, 278,
    500, 500, 500, 500, 500, 500, 500, 500, 500, 500, 333, 333, 675, 675, 675, 500,
    920, 611, 611, 667, 722, 611, 611, 722, 722, 333, 444, 667, 556, 833, 667, 722,
    611, 722, 611, 500, 556, 722, 611, 833, 611, 556, 556, 389, 278, 389, 422, 500,
    333, 500, 500, 444, 500, 444, 278, 500, 500, 278, 278, 444, 278, 722, 500, 500,
    500, 500, 389, 389, 278, 500, 444, 667, 444, 444, 389, 400, 275, 400, 541
  ]

  val timesBoldItalicWidths : int vector = Vector.fromList [
    250, 389, 555, 500, 500, 833, 778, 278, 333, 333, 500, 570, 250, 333, 250, 278,
    500, 500, 500, 500, 500, 500, 500, 500, 500, 500, 333, 333, 570, 570, 570, 500,
    832, 667, 667, 667, 722, 667, 667, 722, 778, 389, 500, 667, 611, 889, 722, 722,
    611, 722, 667, 556, 611, 722, 667, 889, 667, 611, 611, 333, 278, 333, 570, 500,
    333, 500, 500, 444, 500, 444, 333, 500, 556, 278, 278, 500, 278, 778, 556, 500,
    500, 500, 389, 389, 278, 556, 444, 667, 500, 444, 389, 348, 220, 348, 570
  ]

  fun asciiWidth (tbl : int vector, b : int, fallback : int) : int =
    if b >= 32 andalso b <= 126 then Vector.sub (tbl, b - 32)
    else fallback
end
