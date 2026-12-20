(* M13 capped-heap bomb-resistance proof: verifies all six TIFF, OpenType, and
   PDF decompression, dimension, recursion, filter-chain, and cycle bomb classes
   are rejected cleanly with structured exceptions inside a hard 16 MiB VM heap
   cap (--heap-size 16777216 --heap-limit 16777216) without OOM:
     1. TIFF 4.3-gigapixel IFD dimension bomb (65535x65535 4ch 16-bit = 34.4 GB)
     2. TIFF 64 MiB ZLIB/Deflate strip decompression bomb inside 64x64 Gray8 TIFF
     3. OpenType deep (> 32) and cyclic composite glyf recursion bomb
     4. OpenType CFF Type 2 Local Subr 0 callsubr infinite-recursion bomb (> 64)
     5. PDF 64 MiB /FlateDecode stream bomb and 12-stage /Filter chain bomb
     6. PDF circular /Pages /Kids tree bomb and circular /Prev xref bomb *)
structure PdfBombBound =
struct
  (* ---- Little-endian and big-endian binary helpers ---- *)

  fun u8 (n : int) : Word8.word =
    Word8.fromInt (Word.toInt (Word.andb (Word.fromInt n, 0wxFF)))

  fun u16le (n : int) : Word8.word list =
    [u8 n, u8 (n div 256)]

  fun u32le (n : int) : Word8.word list =
    let
      val w = Word32.fromInt n
      fun b sh = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF)))
    in
      [b 0w0, b 0w8, b 0w16, b 0w24]
    end

  fun u64le (n : int) : Word8.word list =
    u32le n @ [0w0, 0w0, 0w0, 0w0]

  fun u16be (n : int) : Word8.word list =
    let val w = Word.andb (Word.fromInt n, 0wxFFFF)
    in
      [Word8.fromInt (Word.toInt (Word.>> (w, 0w8))),
       Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF)))]
    end

  fun u32be (n : int) : Word8.word list =
    let
      val w = Word32.fromInt n
      fun b sh = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF)))
    in
      [b 0w24, b 0w16, b 0w8, b 0w0]
    end

  fun pad4 (bs : Word8.word list) : Word8.word list =
    let val r = List.length bs mod 4
    in if r = 0 then bs else bs @ List.tabulate (4 - r, fn _ => 0w0 : Word8.word) end

  (* Construct a valid RFC 1950 + RFC 1951 fixed-Huffman ZLIB stream that
     inflates to exactly `n` zero bytes (`n >= 1`) using O(n / 258 * 13 / 8)
     bytes (~413 KiB for 64 MiB of zeros) with zero intermediate list garbage.

     RFC 1951 section 3.2.6 fixed Huffman codes (packed MSB-first into the
     LSB-first bitstream):
       - block header: BFINAL=1 (1b), BTYPE=01 (2b) -> 0b011 (3 bits)
       - literal 0x00: 00110000 (8b) -> reversed 00001100 = 0x0C (8 bits)
       - length 258 (sym 285): 11000101 (8b) -> reversed 10100011 = 0xA3 (8 bits)
       - distance 1 (code 0): 00000 (5 bits)
       - EOB (sym 256): 0000000 (7 bits)
     Adler-32 of `n` zero bytes: s1 = 1, s2 = n mod 65521. *)
  fun mkZeroZlib (n : int) : Word8Vector.vector =
    let
      val copies = (n - 1) div 258
      val rem = (n - 1) mod 258
      val totalBits = 3 + 8 + copies * 13 + rem * 8 + 7
      val deflateBytes = (totalBits + 7) div 8
      val totalLen = 2 + deflateBytes + 4
      val arr = Word8Array.array (totalLen, 0w0)

      val () = Word8Array.update (arr, 0, 0wx78)
      val () = Word8Array.update (arr, 1, 0wx01)

      val outPos = ref 2
      val bitBuf = ref (0w0 : Word32.word)
      val bitCount = ref 0

      fun flushBytes () =
        if !bitCount >= 8 then (
          Word8Array.update (arr, !outPos,
            Word8.fromInt (Word32.toInt (Word32.andb (!bitBuf, 0wxFF))));
          outPos := !outPos + 1;
          bitBuf := Word32.>> (!bitBuf, 0w8);
          bitCount := !bitCount - 8;
          flushBytes ()
        ) else ()

      fun putBits (v : Word32.word, nb : int) = (
        bitBuf := Word32.orb (!bitBuf, Word32.<< (v, Word.fromInt (!bitCount)));
        bitCount := !bitCount + nb;
        flushBytes ()
      )

      fun putCopies i =
        if i >= copies then ()
        else (
          putBits (0wxA3, 13);
          putCopies (i + 1)
        )

      fun putRem i =
        if i >= rem then ()
        else (
          putBits (0wx0C, 8);
          putRem (i + 1)
        )

      val () = putBits (0w3, 3)
      val () = putBits (0wx0C, 8)
      val () = putCopies 0
      val () = putRem 0
      val () = putBits (0w0, 7)
      val () =
        if !bitCount > 0 then (
          Word8Array.update (arr, !outPos,
            Word8.fromInt (Word32.toInt (Word32.andb (!bitBuf, 0wxFF))));
          outPos := !outPos + 1
        ) else ()

      val s2 = n mod 65521
      val p = !outPos
      val () = Word8Array.update (arr, p, Word8.fromInt (s2 div 256))
      val () = Word8Array.update (arr, p + 1, Word8.fromInt (s2 mod 256))
      val () = Word8Array.update (arr, p + 2, 0w0)
      val () = Word8Array.update (arr, p + 3, 0w1)
    in
      Word8Array.vector arr
    end

  (* ---- Compact TIFF container builders ---- *)

  fun tagShort (t : int, xs : int list) : int * int * int * Word8Vector.vector =
    (t, 3, List.length xs, Word8Vector.fromList (List.concat (List.map u16le xs)))

  fun tagLong (t : int, xs : int list) : int * int * int * Word8Vector.vector =
    (t, 4, List.length xs, Word8Vector.fromList (List.concat (List.map u32le xs)))

  fun buildClassicSingleStripTiff (tags : (int * int * int * Word8Vector.vector) list,
                                   strip : Word8Vector.vector) : Word8Vector.vector =
    let
      fun insert (e as (t, _, _, _), []) = [e]
        | insert (e as (t, _, _, _), (x as (tx, _, _, _)) :: xs) =
            if t < tx then e :: x :: xs
            else if t = tx then e :: xs
            else x :: insert (e, xs)
      val sLen = Word8Vector.length strip
      val t1 = List.foldl insert [] tags
      val t2 = insert ((279, 4, 1, Word8Vector.fromList (u32le sLen)), t1)
      val t3 = insert ((273, 4, 1, Word8Vector.fromList (u32le 0)), t2)
      val nTags = List.length t3
      val oolStart = 8 + 2 + nTags * 12 + 4
      fun calc ([], cur, acc) = (cur, List.rev acc)
        | calc ((tg, ft, cnt, bv) :: rest, cur, acc) =
            let val bl = Word8Vector.length bv
            in
              if bl <= 4 then calc (rest, cur, (tg, ft, cnt, bv, NONE) :: acc)
              else calc (rest, cur + bl + (bl mod 2), (tg, ft, cnt, bv, SOME cur) :: acc)
            end
      val (stripOff, laid) = calc (t3, oolStart, [])
      val laidF = List.map (fn (tg, ft, cnt, bv, offOpt) =>
        if tg = 273 then (tg, ft, cnt, Word8Vector.fromList (u32le stripOff), NONE)
        else (tg, ft, cnt, bv, offOpt)) laid
      fun emit (tg, ft, cnt, bv, offOpt) =
        let
          val slot =
            case offOpt of
              SOME oo => Word8Vector.fromList (u32le oo)
            | NONE => Word8Vector.tabulate (4, fn k =>
                if k < Word8Vector.length bv then Word8Vector.sub (bv, k) else 0w0)
        in
          Word8Vector.concat [Word8Vector.fromList (u16le tg @ u16le ft @ u32le cnt), slot]
        end
      val ools = List.mapPartial (fn (_, _, _, bv, offOpt) =>
        case offOpt of
          NONE => NONE
        | SOME _ =>
            SOME (if Word8Vector.length bv mod 2 = 1
                  then Word8Vector.concat [bv, Word8Vector.fromList [0w0]]
                  else bv)) laidF
    in
      Word8Vector.concat (
        [Word8Vector.fromList ([0wx49, 0wx49] @ u16le 42 @ u32le 8 @ u16le nTags)]
        @ List.map emit laidF
        @ [Word8Vector.fromList (u32le 0)]
        @ ools
        @ [strip]
      )
    end

  fun buildBigTiffSingleStrip (tags : (int * int * int * Word8Vector.vector) list,
                               strip : Word8Vector.vector) : Word8Vector.vector =
    let
      fun insert (e as (t, _, _, _), []) = [e]
        | insert (e as (t, _, _, _), (x as (tx, _, _, _)) :: xs) =
            if t < tx then e :: x :: xs
            else if t = tx then e :: xs
            else x :: insert (e, xs)
      val sLen = Word8Vector.length strip
      val t1 = List.foldl insert [] tags
      val t2 = insert ((279, 16, 1, Word8Vector.fromList (u64le sLen)), t1)
      val t3 = insert ((273, 16, 1, Word8Vector.fromList (u64le 0)), t2)
      val nTags = List.length t3
      val oolStart = 16 + 8 + nTags * 20 + 8
      fun calc ([], cur, acc) = (cur, List.rev acc)
        | calc ((tg, ft, cnt, bv) :: rest, cur, acc) =
            let val bl = Word8Vector.length bv
            in
              if bl <= 8 then calc (rest, cur, (tg, ft, cnt, bv, NONE) :: acc)
              else calc (rest, cur + bl + (bl mod 2), (tg, ft, cnt, bv, SOME cur) :: acc)
            end
      val (stripOff, laid) = calc (t3, oolStart, [])
      val laidF = List.map (fn (tg, ft, cnt, bv, offOpt) =>
        if tg = 273 then (tg, ft, cnt, Word8Vector.fromList (u64le stripOff), NONE)
        else (tg, ft, cnt, bv, offOpt)) laid
      fun emit (tg, ft, cnt, bv, offOpt) =
        let
          val slot =
            case offOpt of
              SOME oo => Word8Vector.fromList (u64le oo)
            | NONE => Word8Vector.tabulate (8, fn k =>
                if k < Word8Vector.length bv then Word8Vector.sub (bv, k) else 0w0)
        in
          Word8Vector.concat [Word8Vector.fromList (u16le tg @ u16le ft @ u64le cnt), slot]
        end
      val ools = List.mapPartial (fn (_, _, _, bv, offOpt) =>
        case offOpt of
          NONE => NONE
        | SOME _ =>
            SOME (if Word8Vector.length bv mod 2 = 1
                  then Word8Vector.concat [bv, Word8Vector.fromList [0w0]]
                  else bv)) laidF
    in
      Word8Vector.concat (
        [Word8Vector.fromList (
          [0wx49, 0wx49] @ u16le 43 @ u16le 8 @ u16le 0 @ u64le 16 @ u64le nTags)]
        @ List.map emit laidF
        @ [Word8Vector.fromList (u64le 0)]
        @ ools
        @ [strip]
      )
    end

  (* ---- Bomb 1: TIFF 4.3-gigapixel IFD dimension bomb (Classic + BigTIFF) ---- *)

  fun testBomb1TiffHugeIfd () : bool =
    let
      (* 65535 x 65535 x 4 channels x 16-bit = 4.29 gigapixels = 34.4 GB uncompressed! *)
      val tags = [
        tagLong (256, [65535]),
        tagLong (257, [65535]),
        tagShort (258, [16, 16, 16, 16]),
        tagShort (259, [8]),
        tagShort (262, [2]),
        tagShort (277, [4]),
        tagLong (278, [65535]),
        tagShort (338, [2])
      ]
      val tinyZlib = mkZeroZlib 1
      val classicBomb = buildClassicSingleStripTiff (tags, tinyZlib)
      val bigBomb = buildBigTiffSingleStrip (tags, tinyZlib)

      fun checkBomb (bytes : Word8Vector.vector) : bool =
        let
          val hs = Tiff.inspectHeaders bytes
          val hdrOk =
            Vector.length hs = 1 andalso
            let val h = Vector.sub (hs, 0)
            in
              #width h = 65535 andalso #height h = 65535
              andalso #samplesPerPixel h = 4
              andalso Vector.length (#bitsPerSample h) = 4
              andalso Vector.sub (#bitsPerSample h, 0) = 16
            end
          val rejected =
            (ignore (Tiff.decode bytes); false)
            handle Tiff.TiffError {code = Tiff.LimitExceeded, ...} => true
                 | Tiff.TiffError _ => false
        in
          hdrOk andalso rejected
        end
    in
      checkBomb classicBomb andalso checkBomb bigBomb
    end

  (* ---- Bomb 2: TIFF 64 MiB ZLIB/Deflate strip decompression bomb ---- *)

  fun testBomb2Tiff64MiBZlibStrip () : bool =
    let
      val tags = [
        tagLong (256, [64]),
        tagLong (257, [64]),
        tagShort (258, [8]),
        tagShort (259, [8]),
        tagShort (262, [1]),
        tagShort (277, [1]),
        tagLong (278, [64])
      ]
      (* First prove mkZeroZlib + TIFF builder produces a genuinely valid TIFF. *)
      val validTiff = buildClassicSingleStripTiff (tags, mkZeroZlib (64 * 64))
      val validImg = Tiff.decode validTiff
      val validOk = Image.width validImg = 64 andalso Image.height validImg = 64

      (* Now attack a 64x64 Gray8 TIFF with a valid 64 MiB zero ZLIB strip! *)
      val bombStrip = mkZeroZlib (64 * 1024 * 1024)
      val bombTiff = buildClassicSingleStripTiff (tags, bombStrip)
      val rejected =
        (ignore (Tiff.decode bombTiff); false)
        handle Tiff.TiffError {code = Tiff.LimitExceeded, ...} => true
             | Tiff.TiffError {code = Tiff.DecompressionFailed, ...} => true
             | Tiff.TiffError _ => false
    in
      validOk andalso rejected
    end

  (* ---- OpenType crafting helpers ---- *)

  fun patchU16Be (v : Word8Vector.vector, off : int, n : int) : Word8Vector.vector =
    let val bs = u16be n
    in
      Word8Vector.tabulate (Word8Vector.length v, fn i =>
        if i = off then List.nth (bs, 0)
        else if i = off + 1 then List.nth (bs, 1)
        else Word8Vector.sub (v, i))
    end

  fun makeRawTT (glyphs : Word8.word list list) : OpenType.font * Word8Vector.vector =
    let
      val n = List.length glyphs
      val base = OpenTypeOutline.createTrueType {
        familyName = "BombTT", styleName = "Regular", postScriptName = "BombTT-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
        glyphs = List.tabulate (n, fn i => {
          name = if i = 0 then ".notdef" else "g" ^ Int.toString i,
          codepoints = [], advanceWidth = 500, lsb = 0, contours = []
        })
      }
      fun pack ([], cur, oa, da) =
            (List.rev (cur :: oa), Word8Vector.fromList (List.concat (List.rev da)))
        | pack (g :: r, cur, oa, da) =
            let val p = if List.null g then [] else pad4 g
            in pack (r, cur + List.length p, cur :: oa, p :: da) end
      val (offs, glyf) = pack (glyphs, 0, [], [])
      val loca = Word8Vector.fromList (List.concat (List.map (fn o' => u16be (o' div 2)) offs))
      val head = patchU16Be (Option.valOf (OpenType.rawTable (base, "head")), 50, 0)
      val rawBytes = OpenType.toBytes (
        OpenType.withRawTable (
          OpenType.withRawTable (
            OpenType.withRawTable (base, "head", head),
            "loca", loca),
          "glyf", glyf))
    in
      (OpenType.parse rawBytes, rawBytes)
    end

  (* ---- Bomb 3: OpenType deep (> 32) and cyclic composite glyf recursion ---- *)

  fun testBomb3OpenTypeGlyfRecursion () : bool =
    let
      val simpleTri = List.concat [
        u16be 1, u16be 0, u16be 0, u16be 100, u16be 100,
        u16be 2, u16be 0,
        [0w1, 0w1, 0w1],
        u16be 0, u16be 100, u16be (65536 - 50),
        u16be 0, u16be 0, u16be 100
      ]
      fun compRef (target : int) : Word8.word list = List.concat [
        u16be 65535, u16be 0, u16be 0, u16be 100, u16be 100,
        u16be 0x0003, u16be target, u16be 1, u16be 0
      ]

      (* 3a: Deep composite chain GID 1 -> GID 2 -> ... -> GID 36 -> GID 0 (depth 36 > 32) *)
      val chainGlyphs =
        simpleTri :: List.tabulate (36, fn i =>
          let val gid = i + 1
          in compRef (if gid < 36 then gid + 1 else 0) end)
      val (fChain, chainBytes) = makeRawTT chainGlyphs
      val chainHdrOk =
        OpenType.verifyChecksums chainBytes
        andalso OpenType.flavor fChain = OpenType.TrueType
        andalso List.length (#contours (OpenTypeOutline.glyphOutline (fChain, 0))) = 1
      val chainRejected =
        (ignore (OpenTypeOutline.glyphOutline (fChain, 1)); false)
        handle OpenType.OpenTypeError {code = OpenType.RecursionLimitExceeded, ...} => true
             | OpenType.OpenTypeError _ => false

      (* 3b: Mutual cycle GID 1 -> GID 2 -> GID 1 *)
      val (fCycle, cycleBytes) = makeRawTT [simpleTri, compRef 2, compRef 1]
      val cycleHdrOk = OpenType.verifyChecksums cycleBytes
      val cycleRejected =
        (ignore (OpenTypeOutline.glyphOutline (fCycle, 1)); false)
        handle OpenType.OpenTypeError {code = OpenType.RecursionLimitExceeded, ...} => true
             | OpenType.OpenTypeError _ => false
    in
      chainHdrOk andalso chainRejected andalso cycleHdrOk andalso cycleRejected
    end

  (* ---- Bomb 4: OpenType CFF Type 2 callsubr infinite-recursion bomb ---- *)

  fun mkCffIndex1 (items : Word8.word list list) : Word8.word list =
    case items of
      [] => [0w0, 0w0]
    | _ =>
        let
          fun offs ([], cur, acc) = List.rev (cur :: acc)
            | offs (it :: r, cur, acc) = offs (r, cur + List.length it, cur :: acc)
          val os = offs (items, 1, [])
        in
          List.concat ([u16be (List.length items), [0w4]] @ List.map u32be os @ items)
        end

  fun cffDictInt5 (n : int) : Word8.word list = Word8.fromInt 29 :: u32be n

  fun testBomb4OpenTypeCffLocalSubr () : bool =
    let
      (* Build a valid 'OTTO' CFF 1.0 font whose Private DICT points (op 19)
         to a 1-entry Local Subr INDEX (lBias = 107).
         Local Subr 0 pushes -107 (byte 32 -> 32 - 139 = -107; -107 + 107 = 0)
         and executes callsubr (op 10), invoking itself infinitely (> 64). *)
      val nameIdx = mkCffIndex1 [[0wx42, 0wx6F, 0wx6D, 0wx62]]
      val strIdx = mkCffIndex1 []
      val gSubrIdx = mkCffIndex1 []
      val charset = [0w0] @ u16be 34 (* GID 1 -> SID 34 ('A') *)
      val cs0 = [0w14] (* .notdef: endchar *)
      val cs1 = [0w32, 0w10, 0w14] (* push -107, callsubr 0, endchar *)
      val csIdx = mkCffIndex1 [cs0, cs1]
      val localSubr0 = [0w32, 0w10, 0w11] (* push -107, callsubr 0, return *)
      val localSubrIdx = mkCffIndex1 [localSubr0]

      (* Private DICT: defaultWidthX=0 (139, 20), nominalWidthX=0 (139, 21),
         Subrs relative offset = privSize (dictInt5 privSize, 19). Total 10 bytes. *)
      val privSize = 10
      val privBytes = List.concat [[0w139, 0w20, 0w139, 0w21], cffDictInt5 privSize, [0w19]]

      fun mkTop (chOff : int, csOff : int, prOff : int) : Word8.word list =
        List.concat [
          cffDictInt5 chOff, [0w15],
          cffDictInt5 csOff, [0w17],
          cffDictInt5 privSize, cffDictInt5 prOff, [0w18]
        ]

      val topDummy = mkCffIndex1 [mkTop (0, 0, 0)]
      val baseOff =
        4 + List.length nameIdx + List.length topDummy
        + List.length strIdx + List.length gSubrIdx
      val chOff = baseOff
      val csOff = chOff + List.length charset
      val prOff = csOff + List.length csIdx
      val topIdx = mkCffIndex1 [mkTop (chOff, csOff, prOff)]
      val cffBytes = Word8Vector.fromList (List.concat [
        [0w1, 0w0, 0w4, 0w4],
        nameIdx, topIdx, strIdx, gSubrIdx, charset, csIdx, privBytes, localSubrIdx
      ])

      val baseF = OpenTypeOutline.createCff {
        familyName = "BombCff", styleName = "Regular", postScriptName = "BombCff-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
        glyphs = [
          {name = ".notdef", codepoints = [], advanceWidth = 500, lsb = 0, contours = []},
          {name = "A", codepoints = [65], advanceWidth = 500, lsb = 0, contours = []}
        ]
      }
      val otfBytes = OpenType.toBytes (OpenType.withRawTable (baseF, "CFF ", cffBytes))
      val isOtto =
        Word8Vector.length otfBytes >= 4
        andalso Word8Vector.sub (otfBytes, 0) = 0wx4F
        andalso Word8Vector.sub (otfBytes, 1) = 0wx54
        andalso Word8Vector.sub (otfBytes, 2) = 0wx54
        andalso Word8Vector.sub (otfBytes, 3) = 0wx4F
      val f = OpenType.parse otfBytes
      val hdrOk =
        isOtto
        andalso OpenType.verifyChecksums otfBytes
        andalso OpenType.flavor f = OpenType.Cff
        andalso List.null (#contours (OpenTypeOutline.glyphOutline (f, 0)))
      val rejected =
        (ignore (OpenTypeOutline.glyphOutline (f, 1)); false)
        handle OpenType.OpenTypeError {code = OpenType.RecursionLimitExceeded, ...} => true
             | OpenType.OpenTypeError _ => false
    in
      hdrOk andalso rejected
    end

  (* ---- Compact PDF crafting helpers ---- *)

  fun pad10 (n : int) : string =
    let val s = Int.toString n
    in CharVector.tabulate (10 - String.size s, fn _ => #"0") ^ s end

  fun buildClassicPdfBin (objs : (int * Word8Vector.vector) list,
                          rootNum : int,
                          extraTrailerFn : int -> string) : Word8Vector.vector =
    let
      val hdr = Byte.stringToBytes "%PDF-1.7\n"
      fun buildBody ([], off, chunks, offs) = (off, List.rev chunks, List.rev offs)
        | buildBody ((num, body) :: rest, off, chunks, offs) =
            let
              val pre = Byte.stringToBytes (Int.toString num ^ " 0 obj\n")
              val post = Byte.stringToBytes "\nendobj\n"
              val len = Word8Vector.length pre + Word8Vector.length body + Word8Vector.length post
            in
              buildBody (rest, off + len, post :: body :: pre :: chunks, (num, off) :: offs)
            end
      val (xrefOff, bodyChunks, offs) = buildBody (objs, Word8Vector.length hdr, [], [])
      val maxNum = List.foldl (fn ((n, _), m) => Int.max (n, m)) 0 objs
      val xrefLines =
        "xref\n0 " ^ Int.toString (maxNum + 1) ^ "\n0000000000 65535 f \n"
        ^ String.concat (List.tabulate (maxNum, fn i =>
            case List.find (fn (n, _) => n = i + 1) offs of
              SOME (_, o') => pad10 o' ^ " 00000 n \n"
            | NONE => "0000000000 65535 f \n"))
      val trailer =
        "trailer\n<< /Size " ^ Int.toString (maxNum + 1)
        ^ " /Root " ^ Int.toString rootNum ^ " 0 R" ^ extraTrailerFn xrefOff ^ " >>\n"
        ^ "startxref\n" ^ Int.toString xrefOff ^ "\n%%EOF\n"
    in
      Word8Vector.concat (hdr :: bodyChunks @ [Byte.stringToBytes (xrefLines ^ trailer)])
    end

  fun mkStreamObj (dictBody : string, payload : Word8Vector.vector) : Word8Vector.vector =
    Word8Vector.concat [
      Byte.stringToBytes ("<< /Length " ^ Int.toString (Word8Vector.length payload) ^ " " ^ dictBody ^ " >>\nstream\n"),
      payload,
      Byte.stringToBytes "\nendstream"
    ]

  (* ---- Bomb 5: PDF 64 MiB /FlateDecode stream bomb & 12-stage filter chain ---- *)

  fun testBomb5PdfFlateAndFilterChain () : bool =
    let
      val bombZlib = mkZeroZlib (64 * 1024 * 1024)
      val flim : PdfFilter.limits = {maxOutputBytes = 1048576, maxChainDepth = 8}

      (* 5a-i: Direct PdfFilter.decodeStream with 1 MiB cap on 64 MiB zero-ZLIB bomb *)
      val filterBombRejected =
        (ignore (PdfFilter.decodeStream flim
           (PdfCos.emptyStore, [("Filter", PdfCos.Name "FlateDecode")], bombZlib));
         false)
        handle PdfCos.PdfError {code = PdfCos.LimitExceeded, ...} => true
             | PdfCos.PdfError _ => false

      (* 5a-ii: Full PDF parseWithLimits with 1 MiB stream cap on page /Contents 64 MiB bomb *)
      val pdfBombBytes = buildClassicPdfBin ([
        (1, Byte.stringToBytes "<< /Type /Catalog /Pages 2 0 R >>"),
        (2, Byte.stringToBytes "<< /Type /Pages /Kids [3 0 R] /Count 1 >>"),
        (3, Byte.stringToBytes "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >>"),
        (4, mkStreamObj ("/Filter /FlateDecode", bombZlib))
      ], 1, fn _ => "")
      val pdfLim : Pdf.limits = {
        maxObjects = 1000,
        maxPages = 100,
        maxStreamBytes = 1048576,
        maxFilterDepth = 8,
        maxRefDepth = 64
      }
      val parseBombRejected =
        (ignore (Pdf.parseWithLimits pdfLim pdfBombBytes); false)
        handle PdfCos.PdfError {code = PdfCos.LimitExceeded, ...} => true
             | PdfCos.PdfError _ => false

      (* 5b-i: 12-stage /Filter chain bomb via PdfFilter.decodeStream (> default maxChainDepth=8) *)
      val deepFilters = PdfCos.Array (Vector.tabulate (12, fn _ => PdfCos.Name "FlateDecode"))
      val chainDirectRejected =
        (ignore (PdfFilter.decodeStream PdfFilter.defaultLimits
           (PdfCos.emptyStore, [("Filter", deepFilters)], mkZeroZlib 16));
         false)
        handle PdfCos.PdfError {code = PdfCos.LimitExceeded, ...} => true
             | PdfCos.PdfError _ => false

      (* 5b-ii: 12-stage /Filter chain bomb inside a full PDF parsed via Pdf.parse *)
      val filterListStr =
        "[" ^ String.concat (List.tabulate (12, fn _ => " /FlateDecode")) ^ " ]"
      val chainPdfBytes = buildClassicPdfBin ([
        (1, Byte.stringToBytes "<< /Type /Catalog /Pages 2 0 R >>"),
        (2, Byte.stringToBytes "<< /Type /Pages /Kids [3 0 R] /Count 1 >>"),
        (3, Byte.stringToBytes "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >>"),
        (4, mkStreamObj ("/Filter " ^ filterListStr, mkZeroZlib 16))
      ], 1, fn _ => "")
      val chainParseRejected =
        (ignore (Pdf.parse chainPdfBytes); false)
        handle PdfCos.PdfError {code = PdfCos.LimitExceeded, ...} => true
             | PdfCos.PdfError _ => false
    in
      filterBombRejected andalso parseBombRejected
      andalso chainDirectRejected andalso chainParseRejected
    end

  (* ---- Bomb 6: PDF circular /Pages /Kids & circular /Prev xref bomb ---- *)

  fun testBomb6PdfCircularPagesAndPrev () : bool =
    let
      (* 6a: Self-referential /Pages object 2 0 R lists 2 0 R in its own /Kids *)
      val cycPagesPdf = buildClassicPdfBin ([
        (1, Byte.stringToBytes "<< /Type /Catalog /Pages 2 0 R >>"),
        (2, Byte.stringToBytes "<< /Type /Pages /Kids [2 0 R] /Count 1 >>")
      ], 1, fn _ => "")
      val cycPagesRejected =
        BombHarness.expectReject {
          name = "pdf-circular-pages",
          run = fn () => Pdf.parse cycPagesPdf,
          isExpected = fn PdfCos.PdfError {code = PdfCos.CyclicReference, ...} => true | _ => false
        }

      (* 6b: Trailer /Prev points directly back to its own startxref offset *)
      val cycPrevPdf = buildClassicPdfBin ([
        (1, Byte.stringToBytes "<< /Type /Catalog /Pages 2 0 R >>"),
        (2, Byte.stringToBytes "<< /Type /Pages /Kids [] /Count 0 >>")
      ], 1, fn xrefOff => " /Prev " ^ Int.toString xrefOff)
      val cycPrevRejected =
        BombHarness.expectReject {
          name = "pdf-circular-prev",
          run = fn () => Pdf.parse cycPrevPdf,
          isExpected = fn PdfCos.PdfError {code = PdfCos.InvalidXref, ...} => true | _ => false
        }
    in
      cycPagesRejected andalso cycPrevRejected
    end

  (* ---- Bomb 7: PDF Predictor & CCITT Columns pre-allocation bombs (B3, B4) ---- *)

  fun testBomb7PredictorAndCcitt () : bool =
    let
      val tinyFlate = mkZeroZlib 1
      val predDirectRejected =
        BombHarness.expectReject {
          name = "predictor-direct-huge-cols",
          run = fn () => Predictor.unapply
            {kind = Predictor.PngUp, columns = 1000000000, colors = 4, bitsPerComponent = 8}
            (Word8Vector.fromList [0w0]),
          isExpected = fn Deflate.CompressError _ => true | _ => false
        }
      val predParms = PdfCos.Dict [
        ("Predictor", PdfCos.Int 12),
        ("Columns", PdfCos.Int 1000000000),
        ("Colors", PdfCos.Int 4),
        ("BitsPerComponent", PdfCos.Int 8)
      ]
      val predStreamRejected =
        BombHarness.expectReject {
          name = "pdf-predictor-stream",
          run = fn () => PdfFilter.decodeStream PdfFilter.defaultLimits
            (PdfCos.emptyStore, [("Filter", PdfCos.Name "FlateDecode"), ("DecodeParms", predParms)], tinyFlate),
          isExpected = fn PdfCos.PdfError _ => true | _ => false
        }
      val predPdfBytes = buildClassicPdfBin ([
        (1, Byte.stringToBytes "<< /Type /Catalog /Pages 2 0 R >>"),
        (2, Byte.stringToBytes "<< /Type /Pages /Kids [3 0 R] /Count 1 >>"),
        (3, Byte.stringToBytes "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >>"),
        (4, mkStreamObj ("/Filter /FlateDecode /DecodeParms << /Predictor 12 /Columns 1000000000 /Colors 4 /BitsPerComponent 8 >>", tinyFlate))
      ], 1, fn _ => "")
      val predPdfRejected =
        BombHarness.expectReject {
          name = "pdf-predictor-parse",
          run = fn () => Pdf.parse predPdfBytes,
          isExpected = fn PdfCos.PdfError _ => true | _ => false
        }

      val ccittDirectRejected =
        BombHarness.expectReject {
          name = "ccitt-direct-huge-cols",
          run = fn () => Ccitt.decode
            (Ccitt.defaultGroup4 {columns = 1000000000, rows = SOME 1000000})
            (Word8Vector.fromList [0w0]),
          isExpected = fn Deflate.CompressError _ => true | _ => false
        }
      val ccittParms = PdfCos.Dict [
        ("K", PdfCos.Int ~1),
        ("Columns", PdfCos.Int 1000000000),
        ("Rows", PdfCos.Int 1000000)
      ]
      val ccittStreamRejected =
        BombHarness.expectReject {
          name = "pdf-ccitt-stream",
          run = fn () => PdfFilter.decodeStream PdfFilter.defaultLimits
            (PdfCos.emptyStore, [("Filter", PdfCos.Name "CCITTFaxDecode"), ("DecodeParms", ccittParms)], Word8Vector.fromList [0w0]),
          isExpected = fn PdfCos.PdfError {code = PdfCos.LimitExceeded, ...} => true | _ => false
        }
      val ccittPdfBytes = buildClassicPdfBin ([
        (1, Byte.stringToBytes "<< /Type /Catalog /Pages 2 0 R >>"),
        (2, Byte.stringToBytes "<< /Type /Pages /Kids [3 0 R] /Count 1 >>"),
        (3, Byte.stringToBytes "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >>"),
        (4, mkStreamObj ("/Filter /CCITTFaxDecode /DecodeParms << /K -1 /Columns 1000000000 /Rows 1000000 >>", Word8Vector.fromList [0w0]))
      ], 1, fn _ => "")
      val ccittPdfRejected =
        BombHarness.expectReject {
          name = "pdf-ccitt-parse",
          run = fn () => Pdf.parse ccittPdfBytes,
          isExpected = fn PdfCos.PdfError {code = PdfCos.LimitExceeded, ...} => true | _ => false
        }
      (* 7c: 120M columns x 1 row passes totalBytes <= maxOutput (15 MB < 256 MB / 64 MB),
         so pre-allocating refArr + curArr (30 MB) would OOM a 16 MiB heap on 1-byte input. *)
      val ccitt120MDirectRejected =
        BombHarness.expectReject {
          name = "ccitt-direct-120m-cols-1row",
          run = fn () => Ccitt.decode
            (Ccitt.defaultGroup4 {columns = 120000000, rows = SOME 1})
            (Word8Vector.fromList [0w0]),
          isExpected = fn Deflate.CompressError _ => true | _ => false
        }
      val ccitt120MParms = PdfCos.Dict [
        ("K", PdfCos.Int ~1),
        ("Columns", PdfCos.Int 120000000),
        ("Rows", PdfCos.Int 1)
      ]
      val ccitt120MStreamRejected =
        BombHarness.expectReject {
          name = "pdf-ccitt-120m-cols-1row",
          run = fn () => PdfFilter.decodeStream PdfFilter.defaultLimits
            (PdfCos.emptyStore, [("Filter", PdfCos.Name "CCITTFaxDecode"), ("DecodeParms", ccitt120MParms)], Word8Vector.fromList [0w0]),
          isExpected = fn PdfCos.PdfError _ => true | _ => false
        }
    in
      predDirectRejected andalso predStreamRejected andalso predPdfRejected
      andalso ccittDirectRejected andalso ccittStreamRejected andalso ccittPdfRejected
      andalso ccitt120MDirectRejected andalso ccitt120MStreamRejected
    end

  (* ---- Bomb 8: TIFF FileIo.readBytesBounded 20 MiB oversized file guard (B7) ---- *)

  fun testBomb8TiffBoundedFileRead () : bool =
    let
      val tmpPath = OS.FileSys.tmpName ()
      val chunk64k = Word8Vector.tabulate (65536, fn _ => 0w0)
      fun write20M () =
        let
          val os = BinIO.openOut tmpPath
          fun lp 0 = () | lp k = (BinIO.output (os, chunk64k); lp (k - 1))
        in
          (lp 320; BinIO.closeOut os)
          handle ex => ((BinIO.closeOut os handle _ => ()); raise ex)
        end
      val tinyLim : Tiff.limits = {
        maxWidth = 64, maxHeight = 64, maxPixels = 4096,
        maxPages = 1, maxMetadataBytes = 1024
      }
      val rejected =
        (write20M ();
         BombHarness.expectReject {
           name = "tiff-20mib-bounded-file",
           run = fn () => Tiff.decodeFileWithLimits tinyLim tmpPath,
           isExpected = fn Tiff.TiffError {code = Tiff.LimitExceeded, ...} => true | _ => false
         })
        handle ex => ((OS.FileSys.remove tmpPath handle _ => ()); raise ex)
      val () = OS.FileSys.remove tmpPath handle _ => ()
    in
      rejected
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "pdf-bomb-bound",
      checks = [
        ("tiff-ifd", testBomb1TiffHugeIfd),
        ("tiff-zlib", testBomb2Tiff64MiBZlibStrip),
        ("ot-glyf", testBomb3OpenTypeGlyfRecursion),
        ("ot-cff-subr", testBomb4OpenTypeCffLocalSubr),
        ("pdf-flate-chain", testBomb5PdfFlateAndFilterChain),
        ("pdf-cycles", testBomb6PdfCircularPagesAndPrev),
        ("pdf-predictor-ccitt", testBomb7PredictorAndCcitt),
        ("tiff-bounded-file-read", testBomb8TiffBoundedFileRead)
      ]
    }
end

val () = PdfBombBound.main ()
