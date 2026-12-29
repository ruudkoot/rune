(* ITU-T T.81 MSB-first canonical Huffman decoder (9-bit fast lookup table +
   10..16-bit fallback), Fig. F.12 EXTEND, standard Annex K.3 tables, and
   2-pass Annex K.2 16-bit length-limited optimal Huffman table builder. *)
structure JpegHuff =
struct
  type dec_table = {
    fastSym : int vector,
    fastLen : int vector,
    minCode : int vector,
    maxCode : int vector,
    valPtr : int vector,
    huffval : int vector
  }

  type enc_table = {
    bits : int vector,
    huffval : int vector,
    codes : int vector,
    sizes : int vector
  }

  (* ---- ITU-T T.81 Fig. F.12 signed magnitude coding ---- *)

  fun extend (v : int, t : int) : int =
    if t <= 0 then 0
    else
      let val vt = JpegBits.pow2 (t - 1)
      in if v < vt then v - (vt * 2 - 1) else v end

  fun category (v : int) : int =
    if v = 0 then 0
    else
      let
        val a = if v < 0 then ~v else v
        fun loop (x, n) = if x = 0 then n else loop (x div 2, n + 1)
      in
        loop (a, 0)
      end

  fun encodeCategory (v : int) : int * int =
    if v = 0 then (0, 0)
    else
      let val t = category v
      in
        if v > 0 then (t, v)
        else (t, v + JpegBits.pow2 t - 1)
      end

  (* ---- Decoder table construction & decoding ---- *)

  fun buildDec (bits : int vector, huffval : int vector, offOpt : int option) : dec_table =
    let
      val () =
        if Vector.length bits <> 16 then
          JpegBits.fail (JpegBits.EInvalidHuffmanTable, offOpt,
                         "Huffman BITS table must have 16 entries")
        else ()
      val total = Vector.foldl (fn (c, acc) => acc + c) 0 bits
      val () =
        if total > 256 orelse total <> Vector.length huffval then
          JpegBits.fail (JpegBits.EInvalidHuffmanTable, offOpt,
                         "Huffman symbol count exceeds 256 or mismatches HUFFVAL")
        else ()
      val fastSymA = Array.array (512, 0)
      val fastLenA = Array.array (512, 0)
      val minCodeA = Array.array (17, 0)
      val maxCodeA = Array.array (17, ~1)
      val valPtrA = Array.array (17, 0)

      fun fillFast (code : int, len : int, sym : int) : unit =
        let
          val shift = 9 - len
          val base = code * JpegBits.pow2 shift
          val count = JpegBits.pow2 shift
          fun go i =
            if i >= count then ()
            else (
              Array.update (fastSymA, base + i, sym);
              Array.update (fastLenA, base + i, len);
              go (i + 1)
            )
        in
          go 0
        end

      fun buildLen (len : int, code : int, idx : int) : unit =
        if len > 16 then ()
        else
          let
            val count = Vector.sub (bits, len - 1)
            val limit = JpegBits.pow2 len
          in
            if count < 0 then
              JpegBits.fail (JpegBits.EInvalidHuffmanTable, offOpt,
                             "negative Huffman code count")
            else if count = 0 then (
              Array.update (maxCodeA, len, ~1);
              buildLen (len + 1, code * 2, idx)
            ) else (
              Array.update (valPtrA, len, idx);
              Array.update (minCodeA, len, code);
              let
                fun assign (j, c, k) =
                  if j >= count then (c, k)
                  else if c >= limit then
                    JpegBits.fail (JpegBits.EInvalidHuffmanTable, offOpt,
                                   "oversubscribed Huffman code table at length " ^ Int.toString len)
                  else
                    let val sym = Vector.sub (huffval, k)
                    in
                      if len <= 9 then fillFast (c, len, sym) else ();
                      assign (j + 1, c + 1, k + 1)
                    end
                val (nextCode, nextIdx) = assign (0, code, idx)
              in
                Array.update (maxCodeA, len, nextCode - 1);
                buildLen (len + 1, nextCode * 2, nextIdx)
              end
            )
          end

      val () = buildLen (1, 0, 0)
    in
      {
        fastSym = Array.vector fastSymA,
        fastLen = Array.vector fastLenA,
        minCode = Array.vector minCodeA,
        maxCode = Array.vector maxCodeA,
        valPtr = Array.vector valPtrA,
        huffval = huffval
      }
    end

  fun decode (tbl : dec_table, br : JpegBits.bit_reader) : int =
    let
      val (peek, avail) = JpegBits.peek9 br
      val clen = Vector.sub (#fastLen tbl, peek)
    in
      if clen > 0 then
        if clen <= avail then (
          JpegBits.dropBits (br, clen);
          Vector.sub (#fastSym tbl, peek)
        ) else if JpegBits.brEof br then
          JpegBits.fail (JpegBits.ETruncatedData, SOME (JpegBits.brPos br),
                         "truncated Huffman code at end of stream")
        else
          JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brMarkerPos br),
                         "Huffman code interrupted by marker")
      else if avail < 9 then
        if JpegBits.brEof br then
          JpegBits.fail (JpegBits.ETruncatedData, SOME (JpegBits.brPos br),
                         "truncated Huffman code at end of stream")
        else
          JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brMarkerPos br),
                         "invalid or truncated Huffman code before marker")
      else
        let
          val () = JpegBits.dropBits (br, 9)
          val maxCode = #maxCode tbl
          val minCode = #minCode tbl
          val valPtr = #valPtr tbl
          val huffval = #huffval tbl
          fun slow (len : int, code : int) : int =
            if len > 16 then
              JpegBits.fail (JpegBits.EInvalidScan, SOME (JpegBits.brPos br),
                             "invalid 16-bit Huffman codeword in entropy stream")
            else
              let
                val b = JpegBits.readBit br
                val c = code * 2 + b
                val mc = Vector.sub (maxCode, len)
              in
                if mc >= 0 andalso c <= mc then
                  let val idx = Vector.sub (valPtr, len) + (c - Vector.sub (minCode, len))
                  in Vector.sub (huffval, idx) end
                else
                  slow (len + 1, c)
              end
        in
          slow (10, peek)
        end
    end

  (* ---- Encoder table construction & encoding ---- *)

  fun buildEnc (bits : int vector, huffval : int vector) : enc_table =
    let
      val codesA = Array.array (256, 0)
      val sizesA = Array.array (256, 0)
      fun assignLen (len : int, code : int, idx : int) : unit =
        if len > 16 then ()
        else
          let
            val count = Vector.sub (bits, len - 1)
            fun go (j, c, k) =
              if j >= count then (c, k)
              else
                let val sym = Vector.sub (huffval, k)
                in
                  Array.update (codesA, sym, c);
                  Array.update (sizesA, sym, len);
                  go (j + 1, c + 1, k + 1)
                end
            val (nextCode, nextIdx) = go (0, code, idx)
          in
            assignLen (len + 1, nextCode * 2, nextIdx)
          end
      val () = assignLen (1, 0, 0)
    in
      {
        bits = bits,
        huffval = huffval,
        codes = Array.vector codesA,
        sizes = Array.vector sizesA
      }
    end

  fun encodeSym (tbl : enc_table, bw : JpegBits.bit_writer, sym : int) : unit =
    let
      val sz = Vector.sub (#sizes tbl, sym)
      val cd = Vector.sub (#codes tbl, sym)
    in
      if sz <= 0 then
        JpegBits.fail (JpegBits.EInvalidHuffmanTable, NONE,
                       "symbol " ^ Int.toString sym ^ " missing from encoder Huffman table")
      else
        JpegBits.bwWriteBits (bw, cd, sz)
    end

  (* ---- Standard ITU-T T.81 Annex K.3 Huffman tables ---- *)

  val stdDcLumaBits : int vector =
    Vector.fromList [0, 1, 5, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0]

  val stdDcLumaVals : int vector =
    Vector.fromList [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]

  val stdDcChromaBits : int vector =
    Vector.fromList [0, 3, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0]

  val stdDcChromaVals : int vector =
    Vector.fromList [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]

  val stdAcLumaBits : int vector =
    Vector.fromList [0, 2, 1, 3, 3, 2, 4, 3, 5, 5, 4, 4, 0, 0, 1, 125]

  val stdAcLumaVals : int vector = Vector.fromList [
    0x01, 0x02, 0x03, 0x00, 0x04, 0x11, 0x05, 0x12,
    0x21, 0x31, 0x41, 0x06, 0x13, 0x51, 0x61, 0x07,
    0x22, 0x71, 0x14, 0x32, 0x81, 0x91, 0xa1, 0x08,
    0x23, 0x42, 0xb1, 0xc1, 0x15, 0x52, 0xd1, 0xf0,
    0x24, 0x33, 0x62, 0x72, 0x82, 0x09, 0x0a, 0x16,
    0x17, 0x18, 0x19, 0x1a, 0x25, 0x26, 0x27, 0x28,
    0x29, 0x2a, 0x34, 0x35, 0x36, 0x37, 0x38, 0x39,
    0x3a, 0x43, 0x44, 0x45, 0x46, 0x47, 0x48, 0x49,
    0x4a, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x59,
    0x5a, 0x63, 0x64, 0x65, 0x66, 0x67, 0x68, 0x69,
    0x6a, 0x73, 0x74, 0x75, 0x76, 0x77, 0x78, 0x79,
    0x7a, 0x83, 0x84, 0x85, 0x86, 0x87, 0x88, 0x89,
    0x8a, 0x92, 0x93, 0x94, 0x95, 0x96, 0x97, 0x98,
    0x99, 0x9a, 0xa2, 0xa3, 0xa4, 0xa5, 0xa6, 0xa7,
    0xa8, 0xa9, 0xaa, 0xb2, 0xb3, 0xb4, 0xb5, 0xb6,
    0xb7, 0xb8, 0xb9, 0xba, 0xc2, 0xc3, 0xc4, 0xc5,
    0xc6, 0xc7, 0xc8, 0xc9, 0xca, 0xd2, 0xd3, 0xd4,
    0xd5, 0xd6, 0xd7, 0xd8, 0xd9, 0xda, 0xe1, 0xe2,
    0xe3, 0xe4, 0xe5, 0xe6, 0xe7, 0xe8, 0xe9, 0xea,
    0xf1, 0xf2, 0xf3, 0xf4, 0xf5, 0xf6, 0xf7, 0xf8,
    0xf9, 0xfa
  ]

  val stdAcChromaBits : int vector =
    Vector.fromList [0, 2, 1, 2, 4, 4, 3, 4, 7, 5, 4, 4, 0, 1, 2, 119]

  val stdAcChromaVals : int vector = Vector.fromList [
    0x00, 0x01, 0x02, 0x03, 0x11, 0x04, 0x05, 0x21,
    0x31, 0x06, 0x12, 0x41, 0x51, 0x07, 0x61, 0x71,
    0x13, 0x22, 0x32, 0x81, 0x08, 0x14, 0x42, 0x91,
    0xa1, 0xb1, 0xc1, 0x09, 0x23, 0x33, 0x52, 0xf0,
    0x15, 0x62, 0x72, 0xd1, 0x0a, 0x16, 0x24, 0x34,
    0xe1, 0x25, 0xf1, 0x17, 0x18, 0x19, 0x1a, 0x26,
    0x27, 0x28, 0x29, 0x2a, 0x35, 0x36, 0x37, 0x38,
    0x39, 0x3a, 0x43, 0x44, 0x45, 0x46, 0x47, 0x48,
    0x49, 0x4a, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58,
    0x59, 0x5a, 0x63, 0x64, 0x65, 0x66, 0x67, 0x68,
    0x69, 0x6a, 0x73, 0x74, 0x75, 0x76, 0x77, 0x78,
    0x79, 0x7a, 0x82, 0x83, 0x84, 0x85, 0x86, 0x87,
    0x88, 0x89, 0x8a, 0x92, 0x93, 0x94, 0x95, 0x96,
    0x97, 0x98, 0x99, 0x9a, 0xa2, 0xa3, 0xa4, 0xa5,
    0xa6, 0xa7, 0xa8, 0xa9, 0xaa, 0xb2, 0xb3, 0xb4,
    0xb5, 0xb6, 0xb7, 0xb8, 0xb9, 0xba, 0xc2, 0xc3,
    0xc4, 0xc5, 0xc6, 0xc7, 0xc8, 0xc9, 0xca, 0xd2,
    0xd3, 0xd4, 0xd5, 0xd6, 0xd7, 0xd8, 0xd9, 0xda,
    0xe2, 0xe3, 0xe4, 0xe5, 0xe6, 0xe7, 0xe8, 0xe9,
    0xea, 0xf2, 0xf3, 0xf4, 0xf5, 0xf6, 0xf7, 0xf8,
    0xf9, 0xfa
  ]

  val stdDcLumaEnc : enc_table = buildEnc (stdDcLumaBits, stdDcLumaVals)
  val stdDcChromaEnc : enc_table = buildEnc (stdDcChromaBits, stdDcChromaVals)
  val stdAcLumaEnc : enc_table = buildEnc (stdAcLumaBits, stdAcLumaVals)
  val stdAcChromaEnc : enc_table = buildEnc (stdAcChromaBits, stdAcChromaVals)

  (* ---- ITU-T T.81 Annex K.2 16-bit length-limited optimal Huffman builder ---- *)

  fun buildOptimal (freq : int array) : enc_table =
    let
      (* Check if any real symbol has positive frequency *)
      fun countNonZero (i, n) =
        if i >= 256 then n
        else countNonZero (i + 1, if Array.sub (freq, i) > 0 then n + 1 else n)
      val nz = countNonZero (0, 0)
    in
      if nz = 0 then
        buildEnc (Vector.fromList [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
                  Vector.fromList [0])
      else
        let
          (* Symbol 256 is the dummy symbol reserving the all-1s codeword *)
          val f = Array.tabulate (257, fn i => if i < 256 then Array.sub (freq, i) else 1)
          val codesize = Array.array (257, 0)
          val others = Array.array (257, ~1)

          fun findTwoLeast () : int * int =
            let
              fun findFirst (i, bestIdx, bestVal) =
                if i >= 257 then bestIdx
                else
                  let val v = Array.sub (f, i)
                  in
                    if v > 0 andalso (bestIdx < 0 orelse v <= bestVal) then
                      findFirst (i + 1, i, v)
                    else
                      findFirst (i + 1, bestIdx, bestVal)
                  end
              val v1 = findFirst (0, ~1, 0)
              fun findSecond (i, bestIdx, bestVal) =
                if i >= 257 then bestIdx
                else if i = v1 then findSecond (i + 1, bestIdx, bestVal)
                else
                  let val v = Array.sub (f, i)
                  in
                    if v > 0 andalso (bestIdx < 0 orelse v <= bestVal) then
                      findSecond (i + 1, i, v)
                    else
                      findSecond (i + 1, bestIdx, bestVal)
                  end
              val v2 = if v1 < 0 then ~1 else findSecond (0, ~1, 0)
            in
              (v1, v2)
            end

          fun incChain (node : int) : int =
            let
              val () = Array.update (codesize, node, Array.sub (codesize, node) + 1)
              val nxt = Array.sub (others, node)
            in
              if nxt = ~1 then node else incChain nxt
            end

          fun mergeLoop () : unit =
            let val (v1, v2) = findTwoLeast ()
            in
              if v2 < 0 then ()
              else (
                Array.update (f, v1, Array.sub (f, v1) + Array.sub (f, v2));
                Array.update (f, v2, 0);
                let val tail1 = incChain v1
                in
                  Array.update (others, tail1, v2);
                  ignore (incChain v2)
                end;
                mergeLoop ()
              )
            end

          val () = mergeLoop ()

          (* Fig. K.2: Count_BITS (257 symbols -> tree depth <= 256) *)
          val maxLenCap = 256
          val bitsA = Array.array (maxLenCap + 1, 0)
          fun countLoop i =
            if i >= 257 then ()
            else
              let val sz = Array.sub (codesize, i)
              in
                if sz > 0 then
                  let val cs = if sz > maxLenCap then maxLenCap else sz
                  in Array.update (bitsA, cs, Array.sub (bitsA, cs) + 1) end
                else ();
                countLoop (i + 1)
              end
          val () = countLoop 0

          (* Fig. K.3: Adjust_BITS to cap all lengths at <= 16 *)
          fun adjustDown (i : int) : unit =
            if i <= 16 then ()
            else if Array.sub (bitsA, i) > 0 then
              let
                fun findJ j =
                  if j < 1 then
                    JpegBits.fail (JpegBits.EInvalidHuffmanTable, NONE,
                                   "Annex K.2 Adjust_BITS failed")
                  else if Array.sub (bitsA, j) > 0 then j
                  else findJ (j - 1)
                val j = findJ (i - 2)
              in
                Array.update (bitsA, i, Array.sub (bitsA, i) - 2);
                Array.update (bitsA, i - 1, Array.sub (bitsA, i - 1) + 1);
                Array.update (bitsA, j + 1, Array.sub (bitsA, j + 1) + 2);
                Array.update (bitsA, j, Array.sub (bitsA, j) - 1);
                adjustDown i
              end
            else
              adjustDown (i - 1)

          val () = adjustDown maxLenCap

          (* Remove the dummy symbol 256 from the longest non-empty length *)
          fun dropDummy i =
            if i < 1 then ()
            else if Array.sub (bitsA, i) > 0 then
              Array.update (bitsA, i, Array.sub (bitsA, i) - 1)
            else
              dropDummy (i - 1)
          val () = dropDummy 16

          (* Fig. K.4: Sort_input *)
          fun collectVals (len : int, acc : int list) : int list =
            if len > maxLenCap then List.rev acc
            else
              let
                fun scanSym (sym : int, a : int list) : int list =
                  if sym >= 256 then a
                  else if Array.sub (codesize, sym) = len then
                    scanSym (sym + 1, sym :: a)
                  else
                    scanSym (sym + 1, a)
              in
                collectVals (len + 1, scanSym (0, acc))
              end

          val bitsVec = Vector.tabulate (16, fn i => Array.sub (bitsA, i + 1))
          val huffvalVec = Vector.fromList (collectVals (1, []))
        in
          buildEnc (bitsVec, huffvalVec)
        end
    end

  (* Emit a DHT payload for a list of (tc, th, enc_table) entries *)
  fun encodeDhtPayload (entries : (int * int * enc_table) list) : Word8Vector.vector =
    let
      val b = JpegBits.bufNew 256
      fun emitOne (tc, th, tbl : enc_table) = (
        JpegBits.bufPush8 (b, tc * 16 + th);
        Vector.app (fn c => JpegBits.bufPush8 (b, c)) (#bits tbl);
        Vector.app (fn s => JpegBits.bufPush8 (b, s)) (#huffval tbl)
      )
      val () = List.app emitOne entries
    in
      JpegBits.bufToVector b
    end
end
