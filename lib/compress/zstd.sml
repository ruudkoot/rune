(* RFC 8878 Zstandard (`.zst` and ZIP Method 93) compression and bounded
   decompression.

   Implements: ZSTD *)
structure Zstd :> ZSTD =
struct
  type frame_header = {
    windowSize : IntInf.int,
    contentSize : IntInf.int option,
    dictId : Word32.word option,
    hasChecksum : bool,
    singleSegment : bool
  }

  val defaultMaxWindowBytes : IntInf.int = IntInf.fromInt 134217728

  type encode_options = {
    level : Deflate.level,
    checksum : bool,
    windowLog : int
  }

  val defaultEncodeOptions : encode_options = {
    level = Deflate.Default,
    checksum = true,
    windowLog = 18
  }

  type decode_options = {
    maxOutput : IntInf.int option,
    maxWindowBytes : IntInf.int option,
    multiFrame : bool
  }

  val defaultDecodeOptions : decode_options = {
    maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput),
    maxWindowBytes = SOME defaultMaxWindowBytes,
    multiFrame = true
  }

  val zstdMagic : Word32.word = 0wxFD2FB528
  val skipMagicLo : Word32.word = 0wx184D2A50
  val skipMagicHi : Word32.word = 0wx184D2A5F
  val maxBlockSize = 131072

  fun fail (code, msg, off) =
    raise Deflate.CompressError {code = code, message = msg, byteOffset = off}

  fun isSkippableMagic (m : Word32.word) : bool =
    Word32.>= (m, skipMagicLo) andalso Word32.<= (m, skipMagicHi)

  fun isZstd (v : Word8Vector.vector) : bool =
    Word8Vector.length v >= 4 andalso
    let val m = Binary.getU32LE (v, 0)
    in m = zstdMagic orelse isSkippableMagic m end

  fun parseFrameHeader (vec : Word8Vector.vector, off : int, stopOff : int) : frame_header * int =
    let
      val () =
        if off + 5 > stopOff then fail ("TRUNCATED", "truncated Zstd frame header", off)
        else ()
      val magic = Binary.getU32LE (vec, off)
      val () =
        if magic <> zstdMagic then fail ("ZSTD-MAGIC", "invalid Zstd frame magic", off)
        else ()
      val fhd = Word8.toInt (Word8Vector.sub (vec, off + 4))
      val fcsFlag = fhd div 64
      val singleSegment = ((fhd div 32) mod 2) = 1
      val reserved = ((fhd div 8) mod 2) = 1
      val hasChecksum = ((fhd div 4) mod 2) = 1
      val dictIdFlag = fhd mod 4
      val () =
        if reserved then fail ("ZSTD-HEADER", "Zstd frame header reserved bit is set", off + 4)
        else ()
      val cur = ref (off + 5)

      val winDescOpt =
        if singleSegment then NONE
        else
          if !cur >= stopOff then fail ("TRUNCATED", "truncated Zstd Window_Descriptor", !cur)
          else
            let
              val wd = Word8.toInt (Word8Vector.sub (vec, !cur))
              val () = cur := !cur + 1
              val exp = wd div 8
              val mant = wd mod 8
              val wBase = IntInf.<< (IntInf.fromInt 1, Word.fromInt (10 + exp))
              val wAdd = IntInf.* (IntInf.quot (wBase, IntInf.fromInt 8), IntInf.fromInt mant)
            in
              SOME (IntInf.+ (wBase, wAdd))
            end

      val dictId =
        case dictIdFlag of
          0 => NONE
        | 1 =>
            if !cur + 1 > stopOff then fail ("TRUNCATED", "truncated Zstd Dictionary_ID", !cur)
            else
              let val d = Word32.fromInt (Word8.toInt (Word8Vector.sub (vec, !cur)))
              in cur := !cur + 1; SOME d end
        | 2 =>
            if !cur + 2 > stopOff then fail ("TRUNCATED", "truncated Zstd Dictionary_ID", !cur)
            else
              let val d = Word32.fromInt (Binary.getU16LE (vec, !cur))
              in cur := !cur + 2; SOME d end
        | _ =>
            if !cur + 4 > stopOff then fail ("TRUNCATED", "truncated Zstd Dictionary_ID", !cur)
            else
              let val d = Binary.getU32LE (vec, !cur)
              in cur := !cur + 4; SOME d end

      val contentSize =
        case (fcsFlag, singleSegment) of
          (0, false) => NONE
        | (0, true) =>
            if !cur + 1 > stopOff then fail ("TRUNCATED", "truncated Zstd Frame_Content_Size", !cur)
            else
              let val n = IntInf.fromInt (Word8.toInt (Word8Vector.sub (vec, !cur)))
              in cur := !cur + 1; SOME n end
        | (1, _) =>
            if !cur + 2 > stopOff then fail ("TRUNCATED", "truncated Zstd Frame_Content_Size", !cur)
            else
              let val n = IntInf.fromInt (Binary.getU16LE (vec, !cur) + 256)
              in cur := !cur + 2; SOME n end
        | (2, _) =>
            if !cur + 4 > stopOff then fail ("TRUNCATED", "truncated Zstd Frame_Content_Size", !cur)
            else
              let val n = Word32.toLargeInt (Binary.getU32LE (vec, !cur))
              in cur := !cur + 4; SOME n end
        | _ =>
            if !cur + 8 > stopOff then fail ("TRUNCATED", "truncated Zstd Frame_Content_Size", !cur)
            else
              let val n = Binary.getU64LE (vec, !cur)
              in cur := !cur + 8; SOME n end

      val windowSize =
        case winDescOpt of
          SOME w => w
        | NONE =>
            (case contentSize of
               SOME c => c
             | NONE => IntInf.fromInt 0)
      val hdr : frame_header = {
        windowSize = windowSize,
        contentSize = contentSize,
        dictId = dictId,
        hasChecksum = hasChecksum,
        singleSegment = singleSegment
      }
    in
      (hdr, !cur)
    end

  fun inspectHeader (v : Word8Vector.vector) : frame_header option =
    (SOME (#1 (parseFrameHeader (v, 0, Word8Vector.length v))))
    handle Deflate.CompressError _ => NONE

  fun validateDecodeOpts ({maxOutput, maxWindowBytes, ...} : decode_options) =
    (case maxOutput of
       SOME m => if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative maxOutput limit", 0) else ()
     | NONE => ();
     case maxWindowBytes of
       SOME m => if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative maxWindowBytes limit", 0) else ()
     | NONE => ())

  (* ---- Decode One Zstandard Frame ---- *)

  fun decodeOneFrame (vec : Word8Vector.vector, startOff : int, stopOff : int,
                      opts : decode_options, totalOut : IntInf.int ref,
                      emit : Word8Vector.vector -> unit) : int =
    let
      (* Skip any leading skippable frames *)
      fun skipLeading off =
        if off + 4 > stopOff then
          fail ("TRUNCATED", "truncated Zstd magic", off)
        else
          let val m = Binary.getU32LE (vec, off)
          in
            if isSkippableMagic m then
              if off + 8 > stopOff then fail ("TRUNCATED", "truncated Zstd skippable frame", off)
              else
                let
                  val skipLen = Word32.toLargeInt (Binary.getU32LE (vec, off + 4))
                  val rem = IntInf.fromInt (stopOff - (off + 8))
                in
                  if IntInf.> (skipLen, rem) then
                    fail ("TRUNCATED", "truncated Zstd skippable frame payload", off + 8)
                  else
                    let val nextOff = off + 8 + IntInf.toInt skipLen
                    in
                      if nextOff >= stopOff then nextOff
                      else skipLeading nextOff
                    end
                end
            else off
          end

      val frameOff = skipLeading startOff
    in
      if frameOff >= stopOff then frameOff
      else
        let
          val (hdr, pos0) = parseFrameHeader (vec, frameOff, stopOff)
          val () =
            case #dictId hdr of
              NONE => ()
            | SOME d =>
                if d <> 0w0 then fail ("ZSTD-DICT", "Zstd external dictionary required", frameOff)
                else ()
          val () =
            case (#maxWindowBytes opts) of
              NONE => ()
            | SOME lim =>
                if IntInf.> (#windowSize hdr, lim) then
                  fail ("ZSTD-WINDOW-LIMIT", "Zstd frame windowSize exceeds maxWindowBytes", frameOff)
                else ()
          val () =
            case (#contentSize hdr, #maxOutput opts) of
              (SOME cs, SOME lim) =>
                if IntInf.> (IntInf.+ (!totalOut, cs), lim) then
                  fail ("OUTPUT-LIMIT", "Zstd Frame_Content_Size exceeds maxOutput limit", frameOff)
                else ()
            | _ => ()

          val winCap =
            let
              val ws = #windowSize hdr
              val eff =
                case #contentSize hdr of
                  SOME cs => if IntInf.< (cs, ws) then cs else ws
                | NONE => ws
              val maxAlloc = IntInf.fromInt 134217728
              val capped = IntInf.min (eff, maxAlloc)
            in
              Int.max (1024, IntInf.toInt capped)
            end
          val win = Word8Array.array (winCap, 0w0)
          val winPos = ref 0
          val winFilled = ref 0
          val frameOut = ref (0 : IntInf.int)
          val xxh = if #hasChecksum hdr then SOME (ref (Xxh64.init 0w0)) else NONE

          (* Persistent per-frame state across compressed blocks *)
          val prevHuff : ZstdFse.huff_dtable option ref = ref NONE
          val prevLlTab : ZstdFse.fse_dtable option ref = ref NONE
          val prevOfTab : ZstdFse.fse_dtable option ref = ref NONE
          val prevMlTab : ZstdFse.fse_dtable option ref = ref NONE
          val rep1 = ref 1
          val rep2 = ref 4
          val rep3 = ref 8

          val maxBlockAllowed =
            let val ws = #windowSize hdr
            in
              if IntInf.< (ws, IntInf.fromInt maxBlockSize) andalso not (#singleSegment hdr) then
                IntInf.toInt ws
              else maxBlockSize
            end

          fun checkOut (addN : int, errOff : int) =
            let
              val nextTotal = IntInf.+ (!totalOut, IntInf.fromInt addN)
              val () =
                case #maxOutput opts of
                  NONE => ()
                | SOME lim =>
                    if IntInf.> (nextTotal, lim) then
                      fail ("OUTPUT-LIMIT", "Zstd decompressed output exceeds maxOutput limit", errOff)
                    else ()
              val () =
                case #contentSize hdr of
                  NONE => ()
                | SOME cs =>
                    if IntInf.> (IntInf.+ (!frameOut, IntInf.fromInt addN), cs) then
                      fail ("ZSTD-SIZE", "Zstd decoded bytes exceed Frame_Content_Size", errOff)
                    else ()
            in
              ()
            end

          fun emitBlockBytes (v : Word8Vector.vector, errOff : int) =
            let
              val n = Word8Vector.length v
              val () = checkOut (n, errOff)
              val () =
                case xxh of
                  SOME st => st := Xxh64.updateSlice (!st, Word8VectorSlice.full v)
                | NONE => ()
              fun pushToWin i =
                if i >= n then ()
                else
                  let val wp = !winPos
                  in
                    Word8Array.update (win, wp, Word8Vector.sub (v, i));
                    winPos := (if wp + 1 >= winCap then 0 else wp + 1);
                    if !winFilled < winCap then winFilled := !winFilled + 1 else ();
                    pushToWin (i + 1)
                  end
              val () = pushToWin 0
              val () = totalOut := IntInf.+ (!totalOut, IntInf.fromInt n)
              val () = frameOut := IntInf.+ (!frameOut, IntInf.fromInt n)
            in
              if n > 0 then emit v else ()
            end

          fun decodeLiterals (blkOff : int, blkStop : int) : Word8Array.array * int * int =
            if blkOff >= blkStop then
              fail ("TRUNCATED", "truncated Zstd Literals_Section_Header", blkOff)
            else
              let
                val b0 = Word8.toInt (Word8Vector.sub (vec, blkOff))
                val litType = b0 mod 4
                val sizeFmt = (b0 div 4) mod 4
              in
                if litType = 0 orelse litType = 1 then
                  (* Raw_Literals_Block (0) or RLE_Literals_Block (1) *)
                  let
                    val (regenSize, hdrLen) =
                      if sizeFmt = 0 orelse sizeFmt = 2 then
                        (b0 div 8, 1)
                      else if sizeFmt = 1 then
                        if blkOff + 2 > blkStop then fail ("TRUNCATED", "truncated Zstd literals header", blkOff)
                        else
                          let val b1 = Word8.toInt (Word8Vector.sub (vec, blkOff + 1))
                          in ((b0 div 16) + b1 * 16, 2) end
                      else
                        if blkOff + 3 > blkStop then fail ("TRUNCATED", "truncated Zstd literals header", blkOff)
                        else
                          let
                            val b1 = Word8.toInt (Word8Vector.sub (vec, blkOff + 1))
                            val b2 = Word8.toInt (Word8Vector.sub (vec, blkOff + 2))
                          in ((b0 div 16) + b1 * 16 + b2 * 4096, 3) end
                    val () =
                      if regenSize > maxBlockSize then
                        fail ("ZSTD-BLOCK", "Zstd literals regenerated size exceeds 128 KiB", blkOff)
                      else ()
                    val dataStart = blkOff + hdrLen
                  in
                    if litType = 0 then
                      if dataStart + regenSize > blkStop then
                        fail ("TRUNCATED", "truncated Zstd Raw_Literals_Block", dataStart)
                      else
                        let val arr = Word8Array.tabulate (regenSize, fn i => Word8Vector.sub (vec, dataStart + i))
                        in (arr, regenSize, dataStart + regenSize) end
                    else
                      if dataStart + 1 > blkStop then
                        fail ("TRUNCATED", "truncated Zstd RLE_Literals_Block", dataStart)
                      else
                        let
                          val fillByte = Word8Vector.sub (vec, dataStart)
                          val arr = Word8Array.array (regenSize, fillByte)
                        in (arr, regenSize, dataStart + 1) end
                  end
                else
                  (* Compressed_Literals_Block (2) or Treeless_Literals_Block (3) *)
                  let
                    val (fourStreams, regenSize, compSize, hdrLen) =
                      case sizeFmt of
                        0 =>
                          if blkOff + 3 > blkStop then fail ("TRUNCATED", "truncated Zstd compressed literals header", blkOff)
                          else
                            let
                              val v = Binary.getU24LE (vec, blkOff)
                              val rs = (v div 16) mod 1024
                              val cs = (v div 16384) mod 1024
                            in (false, rs, cs, 3) end
                      | 1 =>
                          if blkOff + 3 > blkStop then fail ("TRUNCATED", "truncated Zstd compressed literals header", blkOff)
                          else
                            let
                              val v = Binary.getU24LE (vec, blkOff)
                              val rs = (v div 16) mod 1024
                              val cs = (v div 16384) mod 1024
                            in (true, rs, cs, 3) end
                      | 2 =>
                          if blkOff + 4 > blkStop then fail ("TRUNCATED", "truncated Zstd compressed literals header", blkOff)
                          else
                            let
                              val v = Binary.getU32LE (vec, blkOff)
                              val rs = Word32.toInt (Word32.andb (Word32.>> (v, 0w4), 0wx3FFF))
                              val cs = Word32.toInt (Word32.andb (Word32.>> (v, 0w18), 0wx3FFF))
                            in (true, rs, cs, 4) end
                      | _ =>
                          if blkOff + 5 > blkStop then fail ("TRUNCATED", "truncated Zstd compressed literals header", blkOff)
                          else
                            let
                              val v0 = Word64.fromLarge (Word32.toLarge (Binary.getU32LE (vec, blkOff)))
                              val b4 = Word64.fromInt (Word8.toInt (Word8Vector.sub (vec, blkOff + 4)))
                              val v = Word64.orb (v0, Word64.<< (b4, 0w32))
                              val rs = Word64.toInt (Word64.andb (Word64.>> (v, 0w4), 0wx3FFFF))
                              val cs = Word64.toInt (Word64.andb (Word64.>> (v, 0w22), 0wx3FFFF))
                            in (true, rs, cs, 5) end
                    val () =
                      if regenSize > maxBlockSize then
                        fail ("ZSTD-BLOCK", "Zstd compressed literals exceed 128 KiB", blkOff)
                      else ()
                    val payloadStart = blkOff + hdrLen
                    val payloadStop = payloadStart + compSize
                    val () =
                      if payloadStop > blkStop then
                        fail ("TRUNCATED", "truncated Zstd compressed literals payload", payloadStart)
                      else ()
                    val (huffTab, streamStart) =
                      if litType = 2 then
                        let val (ht, used) = ZstdFse.readHuffTable (vec, payloadStart, payloadStop)
                        in prevHuff := SOME ht; (ht, payloadStart + used) end
                      else
                        case !prevHuff of
                          SOME ht => (ht, payloadStart)
                        | NONE => fail ("ZSTD-HUFFMAN", "Treeless_Literals_Block without prior Huffman table", blkOff)
                    val dst = Word8Array.array (regenSize, 0w0)
                    val () =
                      if not fourStreams then
                        ZstdFse.decodeHuffStream (huffTab, vec, streamStart, payloadStop - streamStart, dst, 0, regenSize)
                      else
                        let
                          val () =
                            if streamStart + 6 > payloadStop then
                              fail ("TRUNCATED", "truncated Zstd 4-stream Huffman jump table", streamStart)
                            else ()
                          val c1 = Binary.getU16LE (vec, streamStart)
                          val c2 = Binary.getU16LE (vec, streamStart + 2)
                          val c3 = Binary.getU16LE (vec, streamStart + 4)
                          val s1Off = streamStart + 6
                          val s2Off = s1Off + c1
                          val s3Off = s2Off + c2
                          val s4Off = s3Off + c3
                          val c4 = payloadStop - s4Off
                          val () =
                            if s4Off > payloadStop orelse c4 <= 0 then
                              fail ("ZSTD-HUFFMAN", "invalid Zstd 4-stream Huffman jump table", streamStart)
                            else ()
                          val rChunk = (regenSize + 3) div 4
                          val r4 = regenSize - 3 * rChunk
                          val () =
                            if r4 < 0 then
                              fail ("ZSTD-HUFFMAN", "invalid Zstd 4-stream regenerated size", blkOff)
                            else ()
                        in
                          ZstdFse.decodeHuffStream (huffTab, vec, s1Off, c1, dst, 0, rChunk);
                          ZstdFse.decodeHuffStream (huffTab, vec, s2Off, c2, dst, rChunk, rChunk);
                          ZstdFse.decodeHuffStream (huffTab, vec, s3Off, c3, dst, 2 * rChunk, rChunk);
                          ZstdFse.decodeHuffStream (huffTab, vec, s4Off, c4, dst, 3 * rChunk, r4)
                        end
                  in
                    (dst, regenSize, payloadStop)
                  end
              end

          fun decodeCompressedBlock (blkOff : int, blkStop : int) : unit =
            let
              val (lits, litLen, seqOff) = decodeLiterals (blkOff, blkStop)
              val () =
                if seqOff >= blkStop then
                  fail ("TRUNCATED", "truncated Zstd Sequences_Section_Header", seqOff)
                else ()
              val b0 = Word8.toInt (Word8Vector.sub (vec, seqOff))
              val (numSeq, afterCnt) =
                if b0 = 0 then (0, seqOff + 1)
                else if b0 < 128 then (b0, seqOff + 1)
                else if b0 < 255 then
                  if seqOff + 2 > blkStop then fail ("TRUNCATED", "truncated Zstd sequence count", seqOff)
                  else ((b0 - 128) * 256 + Word8.toInt (Word8Vector.sub (vec, seqOff + 1)), seqOff + 2)
                else
                  if seqOff + 3 > blkStop then fail ("TRUNCATED", "truncated Zstd sequence count", seqOff)
                  else (Binary.getU16LE (vec, seqOff + 1) + 0x7F00, seqOff + 3)
            in
              if numSeq = 0 then
                emitBlockBytes (Word8Array.vector lits, blkOff)
              else
                let
                  val () =
                    if afterCnt >= blkStop then
                      fail ("TRUNCATED", "truncated Zstd Symbol_Compression_Modes", afterCnt)
                    else ()
                  val modes = Word8.toInt (Word8Vector.sub (vec, afterCnt))
                  val llMode = (modes div 64) mod 4
                  val ofMode = (modes div 16) mod 4
                  val mlMode = (modes div 4) mod 4
                  val resModes = modes mod 4
                  val () =
                    if resModes <> 0 then
                      fail ("ZSTD-BLOCK", "Zstd Symbol_Compression_Modes reserved bits non-zero", afterCnt)
                    else ()
                  val cur = ref (afterCnt + 1)

                  fun selectTable (mode, defaultTab, prevRef, maxSym, maxAcc) =
                    case mode of
                      0 => (prevRef := SOME defaultTab; defaultTab)
                    | 1 =>
                        if !cur >= blkStop then fail ("TRUNCATED", "truncated Zstd RLE FSE symbol", !cur)
                        else
                          let
                            val s = Word8.toInt (Word8Vector.sub (vec, !cur))
                            val () = cur := !cur + 1
                            val () =
                              if s > maxSym then fail ("ZSTD-FSE", "RLE FSE symbol out of range", !cur)
                              else ()
                            val t = ZstdFse.buildRleDTable s
                          in
                            prevRef := SOME t; t
                          end
                    | 2 =>
                        let
                          val (t, used) = ZstdFse.readFseTable (vec, !cur, blkStop, maxSym, maxAcc)
                        in
                          cur := !cur + used;
                          prevRef := SOME t;
                          t
                        end
                    | _ =>
                        (case !prevRef of
                           SOME t => t
                         | NONE => fail ("ZSTD-FSE", "Repeat_Mode FSE table without prior table", !cur))

                  val llTab = selectTable (llMode, ZstdFse.defaultLlDTable, prevLlTab, 35, 9)
                  val ofTab = selectTable (ofMode, ZstdFse.defaultOfDTable, prevOfTab, 31, 8)
                  val mlTab = selectTable (mlMode, ZstdFse.defaultMlDTable, prevMlTab, 52, 9)

                  val rb = ZstdFse.openRevBits (vec, !cur, blkStop - !cur)
                  val llState = ref (ZstdFse.revReadBits (rb, #accLog llTab))
                  val ofState = ref (ZstdFse.revReadBits (rb, #accLog ofTab))
                  val mlState = ref (ZstdFse.revReadBits (rb, #accLog mlTab))

                  val blkOut = ByteBuf.new (Int.max (256, litLen * 2))
                  val litPos = ref 0

                  fun pushOutByte (b : Word8.word) =
                    let val wp = !winPos
                    in
                      Word8Array.update (win, wp, b);
                      winPos := (if wp + 1 >= winCap then 0 else wp + 1);
                      if !winFilled < winCap then winFilled := !winFilled + 1 else ();
                      ByteBuf.pushByte (blkOut, b)
                    end

                  fun getWinByte (dist : int) : Word8.word =
                    let
                      val idx = !winPos - dist
                      val idx' = if idx < 0 then idx + winCap else idx
                    in
                      Word8Array.sub (win, idx')
                    end

                  val blkWritten = ref 0
                  fun checkBlkAdd (n : int) =
                    let
                      val nextBlk = !blkWritten + n
                    in
                      if nextBlk > maxBlockSize then
                        fail ("ZSTD-BLOCK", "Zstd block output exceeds 128 KiB", blkOff)
                      else ();
                      checkOut (n, blkOff);
                      blkWritten := nextBlk;
                      totalOut := IntInf.+ (!totalOut, IntInf.fromInt n);
                      frameOut := IntInf.+ (!frameOut, IntInf.fromInt n)
                    end

                  fun execSeq i =
                    if i >= numSeq then ()
                    else
                      let
                        val llSym = Vector.sub (#symbol llTab, !llState)
                        val ofSym = Vector.sub (#symbol ofTab, !ofState)
                        val mlSym = Vector.sub (#symbol mlTab, !mlState)

                        (* RFC 8878 section 3.1.1.3.2.1.2: extra bits read in order OF, ML, LL *)
                        val ofExtra = ZstdFse.revReadBits (rb, ofSym)
                        val ofVal = ZstdFse.pow2 ofSym + ofExtra
                        val mlExtra = ZstdFse.revReadBits (rb, Vector.sub (ZstdFse.mlBits, mlSym))
                        val ml = Vector.sub (ZstdFse.mlBase, mlSym) + mlExtra
                        val llExtra = ZstdFse.revReadBits (rb, Vector.sub (ZstdFse.llBits, llSym))
                        val ll = Vector.sub (ZstdFse.llBase, llSym) + llExtra

                        (* Update FSE states for next sequence in order LL, ML, OF *)
                        val () =
                          if i + 1 < numSeq then
                            let
                              val nbLl = Vector.sub (#nbBits llTab, !llState)
                              val () = llState := Vector.sub (#baseline llTab, !llState) + ZstdFse.revReadBits (rb, nbLl)
                              val nbMl = Vector.sub (#nbBits mlTab, !mlState)
                              val () = mlState := Vector.sub (#baseline mlTab, !mlState) + ZstdFse.revReadBits (rb, nbMl)
                              val nbOf = Vector.sub (#nbBits ofTab, !ofState)
                              val () = ofState := Vector.sub (#baseline ofTab, !ofState) + ZstdFse.revReadBits (rb, nbOf)
                            in () end
                          else ()

                        (* Resolve repeat offsets per RFC 8878 section 3.1.1.5 *)
                        val offset =
                          if ofVal > 3 then
                            let val d = ofVal - 3
                            in rep3 := !rep2; rep2 := !rep1; rep1 := d; d end
                          else if ll > 0 then
                            case ofVal of
                              1 => !rep1
                            | 2 => let val d = !rep2 in rep2 := !rep1; rep1 := d; d end
                            | _ => let val d = !rep3 in rep3 := !rep2; rep2 := !rep1; rep1 := d; d end
                          else
                            case ofVal of
                              1 => let val d = !rep2 in rep2 := !rep1; rep1 := d; d end
                            | 2 => let val d = !rep3 in rep3 := !rep2; rep2 := !rep1; rep1 := d; d end
                            | _ =>
                                let val d = !rep1 - 1
                                in
                                  if d <= 0 then fail ("ZSTD-OFFSET", "Zstd repeat offset became <= 0", blkOff)
                                  else (rep3 := !rep2; rep2 := !rep1; rep1 := d; d)
                                end

                        val () =
                          if !litPos + ll > litLen then
                            fail ("ZSTD-BLOCK", "Zstd sequence literals exceed literals buffer", blkOff)
                          else ()
                        val () = checkBlkAdd ll
                        fun copyLits 0 = ()
                          | copyLits k =
                              (pushOutByte (Word8Array.sub (lits, !litPos));
                               litPos := !litPos + 1;
                               copyLits (k - 1))
                        val () = copyLits ll

                        val () =
                          if offset <= 0 orelse offset > !winFilled then
                            fail ("ZSTD-OFFSET", "Zstd match offset exceeds history window", blkOff)
                          else ()
                        val () = checkBlkAdd ml
                        fun copyMatch 0 = ()
                          | copyMatch k = (pushOutByte (getWinByte offset); copyMatch (k - 1))
                        val () = copyMatch ml
                      in
                        execSeq (i + 1)
                      end

                  val () = execSeq 0
                  val () =
                    if ZstdFse.revBitsRemaining rb <> 0 then
                      fail ("ZSTD-STREAM", "trailing unread bits in Zstd sequences stream", blkOff)
                    else ()
                  val remLits = litLen - !litPos
                  val () =
                    if remLits > 0 then
                      let
                        val () = checkBlkAdd remLits
                        fun copyTail 0 = ()
                          | copyTail k =
                              (pushOutByte (Word8Array.sub (lits, !litPos));
                               litPos := !litPos + 1;
                               copyTail (k - 1))
                      in copyTail remLits end
                    else ()
                  val outVec = ByteBuf.toVector blkOut
                  val () =
                    case xxh of
                      SOME st => st := Xxh64.updateSlice (!st, Word8VectorSlice.full outVec)
                    | NONE => ()
                in
                  if Word8Vector.length outVec > 0 then emit outVec else ()
                end
            end

          fun decodeBlocks pos =
            if pos + 3 > stopOff then
              fail ("TRUNCATED", "truncated Zstd block header", pos)
            else
              let
                val bh = Binary.getU24LE (vec, pos)
                val lastBlock = (bh mod 2) = 1
                val blockType = (bh div 2) mod 4
                val blockSize = bh div 8
                val dataOff = pos + 3
                val nextPos =
                  case blockType of
                    0 => (* Raw_Block *)
                      if blockSize > maxBlockAllowed then
                        fail ("ZSTD-BLOCK", "Zstd Raw_Block exceeds window/128 KiB limit", pos)
                      else if dataOff + blockSize > stopOff then
                        fail ("TRUNCATED", "truncated Zstd Raw_Block", dataOff)
                      else
                        let val v = Word8VectorSlice.vector (Word8VectorSlice.slice (vec, dataOff, SOME blockSize))
                        in emitBlockBytes (v, pos); dataOff + blockSize end
                  | 1 => (* RLE_Block *)
                      if blockSize > maxBlockAllowed then
                        fail ("ZSTD-BLOCK", "Zstd RLE_Block exceeds window/128 KiB limit", pos)
                      else if dataOff + 1 > stopOff then
                        fail ("TRUNCATED", "truncated Zstd RLE_Block", dataOff)
                      else
                        let
                          val () = checkOut (blockSize, pos)
                          val b = Word8Vector.sub (vec, dataOff)
                          val v = Word8Vector.tabulate (blockSize, fn _ => b)
                        in emitBlockBytes (v, pos); dataOff + 1 end
                  | 2 => (* Compressed_Block *)
                      if blockSize > maxBlockAllowed then
                        fail ("ZSTD-BLOCK", "Zstd Compressed_Block exceeds limit", pos)
                      else if dataOff + blockSize > stopOff then
                        fail ("TRUNCATED", "truncated Zstd Compressed_Block", dataOff)
                      else
                        (decodeCompressedBlock (dataOff, dataOff + blockSize);
                         dataOff + blockSize)
                  | _ => fail ("ZSTD-BLOCK", "reserved Zstd Block_Type 3", pos)
              in
                if lastBlock then nextPos else decodeBlocks nextPos
              end

          val afterBlocks = decodeBlocks pos0
          val () =
            case #contentSize hdr of
              NONE => ()
            | SOME cs =>
                if !frameOut <> cs then
                  fail ("ZSTD-SIZE", "Zstd frame output size disagrees with Frame_Content_Size", afterBlocks)
                else ()
          val endOff =
            case xxh of
              NONE => afterBlocks
            | SOME st =>
                if afterBlocks + 4 > stopOff then
                  fail ("TRUNCATED", "truncated Zstd XXH64 checksum trailer", afterBlocks)
                else
                  let
                    val expected = Binary.getU32LE (vec, afterBlocks)
                    val actual = Word32.fromLarge (Word64.toLarge (Word64.andb (Xxh64.finish (!st), Word64.fromLarge (Word32.toLarge 0wxFFFFFFFF))))
                  in
                    if actual <> expected then
                      fail ("ZSTD-CHECKSUM", "Zstd XXH64 content checksum mismatch", afterBlocks)
                    else afterBlocks + 4
                  end
        in
          endOff
        end
    end

  fun decompressSlice (opts : decode_options) (sl : Word8VectorSlice.slice) =
    let
      val () = validateDecodeOpts opts
      val (srcVec, baseOff, len) = Word8VectorSlice.base sl
      val totalOut = ref (0 : IntInf.int)
      val chunks = ref ([] : Word8Vector.vector list)
      val endOff =
        decodeOneFrame (srcVec, baseOff, baseOff + len, opts, totalOut,
          fn v => chunks := v :: !chunks)
      val data =
        case !chunks of
          [] => Word8Vector.fromList []
        | [only] => only
        | xs => Word8Vector.concat (List.rev xs)
    in
      {data = data, consumed = endOff - baseOff}
    end

  fun decompressWith (opts : decode_options) (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val () = validateDecodeOpts opts
      val totalLen = Word8Vector.length data
      val () =
        if totalLen < 4 then fail ("TRUNCATED", "truncated Zstd input", 0)
        else ()
      val totalOut = ref (0 : IntInf.int)
      val chunks = ref ([] : Word8Vector.vector list)
      fun emit v = chunks := v :: !chunks
      fun loop off =
        let val nextOff = decodeOneFrame (data, off, totalLen, opts, totalOut, emit)
        in
          if not (#multiFrame opts) orelse nextOff >= totalLen then ()
          else loop nextOff
        end
      val () = loop 0
    in
      case !chunks of
        [] => Word8Vector.fromList []
      | [only] => only
      | xs => Word8Vector.concat (List.rev xs)
    end

  fun decompress (data : Word8Vector.vector) : Word8Vector.vector =
    decompressWith defaultDecodeOptions data

  (* ---- RFC 8878 Zstandard Encoder ---- *)

  fun validateEncodeOpts ({windowLog, ...} : encode_options) =
    if windowLog < 10 orelse windowLog > 22 then
      fail ("ZSTD-PARAM", "Zstd windowLog must be between 10 and 22", 0)
    else ()

  fun writeFrameHeader (out : ByteBuf.t, opts : encode_options, contentSizeOpt : IntInf.int option) =
    let
      val () = ByteBuf.pushU32LE (out, zstdMagic)
      val chkBit = if #checksum opts then 4 else 0
    in
      case contentSizeOpt of
        NONE =>
          let
            val fhd = chkBit (* fcsFlag=0, singleSegment=0 *)
            val wd = (#windowLog opts - 10) * 8
          in
            ByteBuf.pushIntByte (out, fhd);
            ByteBuf.pushIntByte (out, wd)
          end
      | SOME cs =>
          if IntInf.< (cs, IntInf.fromInt 256) then
            (ByteBuf.pushIntByte (out, 32 + chkBit); (* singleSegment=1, fcsFlag=0 -> 1 byte *)
             ByteBuf.pushIntByte (out, IntInf.toInt cs))
          else if IntInf.< (cs, IntInf.fromInt 65792) then
            (ByteBuf.pushIntByte (out, 64 + 32 + chkBit); (* singleSegment=1, fcsFlag=1 -> 2 bytes *)
             ByteBuf.pushU16LE (out, IntInf.toInt cs - 256))
          else
            let
              val wd = (#windowLog opts - 10) * 8
            in
              if IntInf.< (cs, IntInf.<< (IntInf.fromInt 1, 0w32)) then
                (ByteBuf.pushIntByte (out, 128 + chkBit); (* fcsFlag=2 -> 4 bytes *)
                 ByteBuf.pushIntByte (out, wd);
                 ByteBuf.pushU32LE (out, Word32.fromLargeInt cs))
              else
                (ByteBuf.pushIntByte (out, 192 + chkBit); (* fcsFlag=3 -> 8 bytes *)
                 ByteBuf.pushIntByte (out, wd);
                 ByteBuf.pushU64LE (out, cs))
            end
    end

  fun pushBlockHdr (out : ByteBuf.t, isLast : bool, btype : int, bsize : int) =
    let
      val v = (if isLast then 1 else 0) + btype * 2 + bsize * 8
    in
      ByteBuf.pushU24LE (out, v)
    end

  fun isAllSame (vec : Word8Vector.vector, off : int, len : int) : bool =
    if len <= 1 then true
    else
      let
        val b0 = Word8Vector.sub (vec, off)
        fun go i =
          if i >= off + len then true
          else if Word8Vector.sub (vec, i) <> b0 then false
          else go (i + 1)
      in go (off + 1) end

  (* Encode a compressed block using LZ77 + repeat offsets + Huffman/Raw/RLE literals
     + Predefined FSE sequences. Returns SOME compressedPayload if strictly smaller
     than raw, else NONE. *)
  fun tryCompressBlock (level : Deflate.level, vec : Word8Vector.vector,
                        blkOff : int, blkLen : int, winSize : int,
                        rep1 : int ref, rep2 : int ref, rep3 : int ref)
      : Word8Vector.vector option =
    if level = Deflate.Store orelse blkLen < 16 then NONE
    else
      let
        val (maxChain, goodLen) =
          case level of
            Deflate.Fast => (6, 32)
          | Deflate.Default => (24, 128)
          | Deflate.Best => (96, 256)
          | Deflate.Store => (0, 0)
        val blkEnd = blkOff + blkLen
        val savedR1 = !rep1
        val savedR2 = !rep2
        val savedR3 = !rep3

        val hashSize = 32768
        val prevMask = 65536
        val head = Array.array (hashSize, ~1)
        val prev = Array.array (prevMask, ~1)

        fun hash4 p =
          let
            val w0 = Word.fromInt (Word8.toInt (Word8Vector.sub (vec, p)))
            val w1 = Word.fromInt (Word8.toInt (Word8Vector.sub (vec, p + 1)))
            val w2 = Word.fromInt (Word8.toInt (Word8Vector.sub (vec, p + 2)))
            val w3 = Word.fromInt (Word8.toInt (Word8Vector.sub (vec, p + 3)))
            val h = Word.xorb (Word.<< (w0, 0w9),
                    Word.xorb (Word.<< (w1, 0w6),
                    Word.xorb (Word.<< (w2, 0w3), w3)))
          in
            Word.toInt (Word.andb (h, 0w32767))
          end

        fun insertPos p =
          if p + 3 >= blkEnd then ()
          else
            let
              val h = hash4 p
              val slot = p mod prevMask
              val old = Array.sub (head, h)
            in
              Array.update (prev, slot, old);
              Array.update (head, h, p)
            end

        (* Seed hash table with recent history prior to blkOff (up to 32 KiB) *)
        val seedStart = Int.max (0, blkOff - Int.min (winSize, 32768))
        fun seedLoop p =
          if p >= blkOff then ()
          else (insertPos p; seedLoop (p + 1))
        val () = seedLoop seedStart

        fun measure (a, b, maxL) =
          let
            fun go k =
              if k >= maxL then maxL
              else if Word8Vector.sub (vec, a + k) = Word8Vector.sub (vec, b + k) then go (k + 1)
              else k
          in go 0 end

        fun findMatch p =
          if p + 3 >= blkEnd then (0, 0)
          else
            let
              val h = hash4 p
              val maxL = Int.min (131072, blkEnd - p)
              val b0 = Word8Vector.sub (vec, p)
              val b1 = Word8Vector.sub (vec, p + 1)
              val b2 = Word8Vector.sub (vec, p + 2)
              val b3 = Word8Vector.sub (vec, p + 3)
              fun walk (cand, steps, bl, bd) =
                if cand < 0 orelse steps >= maxChain orelse p - cand > winSize then (bl, bd)
                else
                  let
                    val nextCand = Array.sub (prev, cand mod prevMask)
                    val (bl', bd') =
                      if bl >= 4 andalso Word8Vector.sub (vec, cand + bl) <> Word8Vector.sub (vec, p + bl) then
                        (bl, bd)
                      else if Word8Vector.sub (vec, cand) = b0 andalso
                              Word8Vector.sub (vec, cand + 1) = b1 andalso
                              Word8Vector.sub (vec, cand + 2) = b2 andalso
                              Word8Vector.sub (vec, cand + 3) = b3 then
                        let val ml = 4 + measure (cand + 4, p + 4, maxL - 4)
                        in if ml > bl then (ml, p - cand) else (bl, bd) end
                      else (bl, bd)
                  in
                    if bl' >= maxL orelse bl' >= goodLen orelse nextCand >= cand then (bl', bd')
                    else walk (nextCand, steps + 1, bl', bd')
                  end
            in
              walk (Array.sub (head, h), 0, 0, 0)
            end

        val litsBuf = ByteBuf.new blkLen
        val seqs = DynArray.new (256, (0, 0, 0)) (* (ll, ofVal, ml) *)

        fun scan (p, anchor) =
          if p + 3 >= blkEnd then
            if anchor < blkEnd then
              ByteBuf.pushSlice (litsBuf, Word8VectorSlice.slice (vec, anchor, SOME (blkEnd - anchor)))
            else ()
          else
            let
              val ll = p - anchor
              val maxL = blkEnd - p
              (* Check repeat offset 1 first *)
              val repCand =
                let val r = if ll > 0 then !rep1 else !rep2
                in
                  if r > 0 andalso r <= p andalso r <= winSize then
                    let val rl = measure (p - r, p, maxL)
                    in if rl >= 4 then SOME (rl, 1) else NONE end
                  else NONE
                end
              val (ml, ofVal, actualDist) =
                case repCand of
                  SOME (rl, ov) =>
                    let
                      val d = if ll > 0 then !rep1 else !rep2
                    in (rl, ov, d) end
                | NONE =>
                    let val (m, d) = findMatch p
                    in
                      if m >= 4 then
                        if ll > 0 andalso d = !rep1 then (m, 1, d)
                        else if ll > 0 andalso d = !rep2 then (m, 2, d)
                        else if ll > 0 andalso d = !rep3 then (m, 3, d)
                        else (m, d + 3, d)
                      else (0, 0, 0)
                    end
              val () = insertPos p
            in
              if ml >= 4 then
                let
                  val () =
                    if ll > 0 then
                      ByteBuf.pushSlice (litsBuf, Word8VectorSlice.slice (vec, anchor, SOME ll))
                    else ()
                  val () = DynArray.push (seqs, (ll, ofVal, ml))
                  (* Update repeat offsets identically to RFC 8878 decoder *)
                  val () =
                    if ofVal > 3 then (rep3 := !rep2; rep2 := !rep1; rep1 := actualDist)
                    else if ll > 0 then
                      (case ofVal of
                         1 => ()
                       | 2 => let val d = !rep2 in rep2 := !rep1; rep1 := d end
                       | _ => let val d = !rep3 in rep3 := !rep2; rep2 := !rep1; rep1 := d end)
                    else
                      (case ofVal of
                         1 => let val d = !rep2 in rep2 := !rep1; rep1 := d end
                       | 2 => let val d = !rep3 in rep3 := !rep2; rep2 := !rep1; rep1 := d end
                       | _ => (rep3 := !rep2; rep2 := !rep1; rep1 := actualDist))
                  fun ins k = if k >= ml then () else (insertPos (p + k); ins (k + 1))
                  val () = ins 1
                in
                  scan (p + ml, p + ml)
                end
              else
                scan (p + 1, anchor)
            end

        val () = scan (blkOff, blkOff)
        val numSeq = DynArray.length seqs
        val litsVec = ByteBuf.toVector litsBuf
        val litLen = Word8Vector.length litsVec

        (* Check if every sequence has ofCode <= 28 (supported by predefined OF FSE table) *)
        fun allOfSupported i =
          if i >= numSeq then true
          else
            let val (_, ov, _) = DynArray.sub (seqs, i)
            in if ZstdFse.ofToCode ov <= 28 then allOfSupported (i + 1) else false end
      in
        if numSeq = 0 orelse not (allOfSupported 0) then
          (rep1 := savedR1; rep2 := savedR2; rep3 := savedR3; NONE)
        else
          let
            val out = ByteBuf.new blkLen

            (* 1. Emit Literals Section (Raw, RLE, or Huffman 1-stream if smaller) *)
            fun emitRawOrRleLits () =
              if litLen > 0 andalso isAllSame (litsVec, 0, litLen) then
                let val b0 = Word8Vector.sub (litsVec, 0)
                in
                  if litLen < 32 then
                    ByteBuf.pushIntByte (out, 1 + litLen * 8)
                  else if litLen < 4096 then
                    (ByteBuf.pushIntByte (out, 1 + 4 + (litLen mod 16) * 16);
                     ByteBuf.pushIntByte (out, litLen div 16))
                  else
                    (ByteBuf.pushIntByte (out, 1 + 12 + (litLen mod 16) * 16);
                     ByteBuf.pushIntByte (out, (litLen div 16) mod 256);
                     ByteBuf.pushIntByte (out, litLen div 4096));
                  ByteBuf.pushByte (out, b0)
                end
              else
                (if litLen < 32 then
                   ByteBuf.pushIntByte (out, litLen * 8)
                 else if litLen < 4096 then
                   (ByteBuf.pushIntByte (out, 4 + (litLen mod 16) * 16);
                    ByteBuf.pushIntByte (out, litLen div 16))
                 else
                   (ByteBuf.pushIntByte (out, 12 + (litLen mod 16) * 16);
                    ByteBuf.pushIntByte (out, (litLen div 16) mod 256);
                    ByteBuf.pushIntByte (out, litLen div 4096));
                 ByteBuf.pushBytes (out, litsVec))

            val () =
              if litLen >= 64 andalso not (isAllSame (litsVec, 0, litLen)) then
                let
                  val freqs = Array.array (256, 0)
                  fun cnt i =
                    if i >= litLen then ()
                    else
                      let val b = Word8.toInt (Word8Vector.sub (litsVec, i))
                      in Array.update (freqs, b, Array.sub (freqs, b) + 1); cnt (i + 1) end
                  val () = cnt 0
                in
                  case ZstdFse.buildHuffCTable freqs of
                    NONE => emitRawOrRleLits ()
                  | SOME hct =>
                      let
                        val numW = #numSyms hct - 1
                        val wByteLen = (numW + 1) div 2
                        val hStream = ZstdFse.encodeHuffStream (hct, litsVec, 0, litLen)
                        val totalComp = 1 + wByteLen + Word8Vector.length hStream
                      in
                        if litLen < 1024 andalso totalComp < 1024 andalso totalComp + 3 < litLen then
                          let
                            val hdr = 2 + litLen * 16 + totalComp * 16384 (* litType=2, sizeFmt=0 (1-stream) *)
                            val () = ByteBuf.pushU24LE (out, hdr)
                            val () = ByteBuf.pushIntByte (out, 127 + numW)
                            fun emitW i =
                              if i >= numW then ()
                              else
                                let
                                  val hi = Array.sub (#weights hct, i)
                                  val lo = if i + 1 < numW then Array.sub (#weights hct, i + 1) else 0
                                in
                                  ByteBuf.pushIntByte (out, hi * 16 + lo);
                                  emitW (i + 2)
                                end
                            val () = emitW 0
                          in
                            ByteBuf.pushBytes (out, hStream)
                          end
                        else emitRawOrRleLits ()
                      end
                end
              else emitRawOrRleLits ()

            (* 2. Emit Sequences Section Header *)
            val () =
              if numSeq < 128 then ByteBuf.pushIntByte (out, numSeq)
              else if numSeq < 0x7F00 then
                (ByteBuf.pushIntByte (out, 128 + (numSeq div 256));
                 ByteBuf.pushIntByte (out, numSeq mod 256))
              else
                (ByteBuf.pushIntByte (out, 255);
                 ByteBuf.pushU16LE (out, numSeq - 0x7F00))
            (* Symbol_Compression_Modes = 0 (all Predefined_Mode) *)
            val () = ByteBuf.pushIntByte (out, 0)

            (* 3. Encode Sequences Bitstream in Reverse Order *)
            val seqBits = ByteBuf.new (numSeq * 4 + 16)
            val bitBuf = ref (0w0 : Word64.word)
            val bitCount = ref 0

            fun flushBits () =
              if !bitCount >= 8 then
                (ByteBuf.pushByte (seqBits, Word8.fromInt (Word64.toInt (Word64.andb (!bitBuf, 0wxFF))));
                 bitBuf := Word64.>> (!bitBuf, 0w8);
                 bitCount := !bitCount - 8;
                 flushBits ())
              else ()

            fun putBits (v : int, n : int) =
              if n <= 0 then ()
              else
                (bitBuf := Word64.orb (!bitBuf, Word64.<< (Word64.fromInt v, Word.fromInt (!bitCount)));
                 bitCount := !bitCount + n;
                 flushBits ())

            val (lastLl, lastOv, lastMl) = DynArray.sub (seqs, numSeq - 1)
            val lastLlC = ZstdFse.llToCode lastLl
            val lastOfC = ZstdFse.ofToCode lastOv
            val lastMlC = ZstdFse.mlToCode lastMl
            val llSt = ref (ZstdFse.initCState (ZstdFse.defaultLlCTable, lastLlC))
            val ofSt = ref (ZstdFse.initCState (ZstdFse.defaultOfCTable, lastOfC))
            val mlSt = ref (ZstdFse.initCState (ZstdFse.defaultMlCTable, lastMlC))

            fun putExtra (ll, llC, ov, ofC, ml, mlC) =
              let
                val llE = ll - Vector.sub (ZstdFse.llBase, llC)
                val llNb = Vector.sub (ZstdFse.llBits, llC)
                val mlE = ml - Vector.sub (ZstdFse.mlBase, mlC)
                val mlNb = Vector.sub (ZstdFse.mlBits, mlC)
                val ofE = ov - ZstdFse.pow2 ofC
              in
                (* Reverse of decode order (OF, ML, LL) => write LL, ML, OF *)
                putBits (llE, llNb);
                putBits (mlE, mlNb);
                putBits (ofE, ofC)
              end

            val () = putExtra (lastLl, lastLlC, lastOv, lastOfC, lastMl, lastMlC)

            fun encodePrev i =
              if i < 0 then ()
              else
                let
                  val (ll, ov, ml) = DynArray.sub (seqs, i)
                  val llC = ZstdFse.llToCode ll
                  val ofC = ZstdFse.ofToCode ov
                  val mlC = ZstdFse.mlToCode ml
                  (* Reverse of decode update order (LL, ML, OF) => write OF, ML, LL *)
                  val (bOf, nOf, sOf) = ZstdFse.encodeFseSym (ZstdFse.defaultOfCTable, !ofSt, ofC)
                  val () = (ofSt := sOf; putBits (bOf, nOf))
                  val (bMl, nMl, sMl) = ZstdFse.encodeFseSym (ZstdFse.defaultMlCTable, !mlSt, mlC)
                  val () = (mlSt := sMl; putBits (bMl, nMl))
                  val (bLl, nLl, sLl) = ZstdFse.encodeFseSym (ZstdFse.defaultLlCTable, !llSt, llC)
                  val () = (llSt := sLl; putBits (bLl, nLl))
                  val () = putExtra (ll, llC, ov, ofC, ml, mlC)
                in
                  encodePrev (i - 1)
                end
            val () = encodePrev (numSeq - 2)

            (* Write initial states in reverse of decode init order (LL, OF, ML) => ML, OF, LL *)
            val () = putBits (!mlSt - ZstdFse.pow2 6, 6)
            val () = putBits (!ofSt - ZstdFse.pow2 5, 5)
            val () = putBits (!llSt - ZstdFse.pow2 6, 6)
            (* Sentinel 1-bit *)
            val () = putBits (1, 1)
            val () =
              if !bitCount > 0 then
                ByteBuf.pushByte (seqBits, Word8.fromInt (Word64.toInt (Word64.andb (!bitBuf, 0wxFF))))
              else ()

            val () = ByteBuf.pushBytes (out, ByteBuf.toVector seqBits)
            val result = ByteBuf.toVector out
          in
            if Word8Vector.length result < blkLen then SOME result
            else (rep1 := savedR1; rep2 := savedR2; rep3 := savedR3; NONE)
          end
      end

  fun compressWith (opts : encode_options) (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val () = validateEncodeOpts opts
      val total = Word8Vector.length data
      val winSize = ZstdFse.pow2 (#windowLog opts)
      val out = ByteBuf.new (Int.max (64, total div 2 + 64))
      val () = writeFrameHeader (out, opts, SOME (IntInf.fromInt total))
      val rep1 = ref 1
      val rep2 = ref 4
      val rep3 = ref 8

      fun emitBlocks off =
        if total = 0 then
          pushBlockHdr (out, true, 0, 0)
        else
          let
            val rem = total - off
            val blkLen = Int.min (maxBlockSize, rem)
            val isLast = (off + blkLen >= total)
          in
            if blkLen >= 4 andalso isAllSame (data, off, blkLen) then
              (pushBlockHdr (out, isLast, 1, blkLen);
               ByteBuf.pushByte (out, Word8Vector.sub (data, off)))
            else
              (case tryCompressBlock (#level opts, data, off, blkLen, winSize, rep1, rep2, rep3) of
                 SOME comp =>
                   (pushBlockHdr (out, isLast, 2, Word8Vector.length comp);
                    ByteBuf.pushBytes (out, comp))
               | NONE =>
                   (pushBlockHdr (out, isLast, 0, blkLen);
                    ByteBuf.pushSlice (out, Word8VectorSlice.slice (data, off, SOME blkLen))));
            if isLast then () else emitBlocks (off + blkLen)
          end

      val () = emitBlocks 0
      val () =
        if #checksum opts then
          ByteBuf.pushU32LE (out, Word32.fromLarge (Word64.toLarge (Word64.andb (Xxh64.hash (0w0, data), Word64.fromLarge (Word32.toLarge 0wxFFFFFFFF)))))
        else ()
    in
      ByteBuf.toVector out
    end

  fun compress (level : Deflate.level) (data : Word8Vector.vector) : Word8Vector.vector =
    compressWith {level = level, checksum = true, windowLog = 18} data

  (* ---- Streaming Zstandard Inflater & Deflater ---- *)

  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  type inflater = {
    opts : decode_options,
    inBuf : ByteBuf.t,
    inOff : int ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    framesDecoded : int ref,
    finished : bool ref
  }

  fun newInflater (opts : decode_options) : inflater =
    (validateDecodeOpts opts;
     {opts = opts,
      inBuf = ByteBuf.new 4096,
      inOff = ref 0,
      totalIn = ref 0,
      totalOut = ref 0,
      framesDecoded = ref 0,
      finished = ref false})

  fun inflaterStats (inf : inflater) : stats =
    {totalIn = !(#totalIn inf),
     totalOut = !(#totalOut inf),
     finished = !(#finished inf)}

  fun inflateInto (inf : inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit) =
    if !(#finished inf) then
      {consumed = 0, finished = true}
    else
      let
        val sliceLen = Word8VectorSlice.length sl
        val () = ByteBuf.pushSlice (#inBuf inf, sl)
        val full = ByteBuf.toVector (#inBuf inf)
        val total = Word8Vector.length full
        val chunks = ref ([] : Word8Vector.vector list)
        fun emitBuf v = if Word8Vector.length v > 0 then chunks := v :: !chunks else ()

        fun loop off =
          if off >= total then (off, false)
          else
            let
              val savedOut = !(#totalOut inf)
              val savedChunks = !chunks
              val res =
                (SOME (decodeOneFrame (full, off, total, #opts inf, #totalOut inf, emitBuf)))
                handle Deflate.CompressError {code = "TRUNCATED", ...} =>
                  (#totalOut inf := savedOut; chunks := savedChunks; NONE)
            in
              case res of
                NONE => (off, false)
              | SOME endOff =>
                  (#framesDecoded inf := !(#framesDecoded inf) + 1;
                   if not (#multiFrame (#opts inf)) then (endOff, true)
                   else loop endOff)
            end

        val (endOff, doneSingle) = loop (!(#inOff inf))
        val () = List.app (fn v => emit (Word8VectorSlice.full v)) (List.rev (!chunks))
      in
        if doneSingle then
          let
            val unused = total - endOff
            val consumed = Int.max (0, sliceLen - unused)
          in
            #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt consumed);
            #finished inf := true;
            {consumed = consumed, finished = true}
          end
        else
          let
            val () =
              if endOff >= total then (ByteBuf.clear (#inBuf inf); #inOff inf := 0)
              else #inOff inf := endOff
            val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt sliceLen)
          in
            {consumed = sliceLen, finished = false}
          end
      end

  fun inflateChunk (inf : inflater, sl : Word8VectorSlice.slice) =
    let
      val chunks = ref ([] : Word8Vector.vector list)
      fun emit s = if Word8VectorSlice.length s > 0 then chunks := Word8VectorSlice.vector s :: !chunks else ()
      val {consumed, finished} = inflateInto (inf, sl, emit)
      val out =
        case !chunks of
          [] => Word8Vector.fromList []
        | [only] => only
        | xs => Word8Vector.concat (List.rev xs)
    in
      {out = out, consumed = consumed, finished = finished}
    end

  fun finishInflate (inf : inflater) : unit =
    if !(#finished inf) then ()
    else if #multiFrame (#opts inf) andalso ByteBuf.length (#inBuf inf) = !(#inOff inf)
            andalso !(#framesDecoded inf) > 0 then
      #finished inf := true
    else
      fail ("TRUNCATED", "truncated Zstd frame", ByteBuf.length (#inBuf inf))

  type deflater = {
    opts : encode_options,
    headerWritten : bool ref,
    pending : ByteBuf.t,
    xxh : Xxh64.state ref option,
    rep1 : int ref,
    rep2 : int ref,
    rep3 : int ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  fun newDeflater (opts : encode_options) : deflater =
    (validateEncodeOpts opts;
     {opts = opts,
      headerWritten = ref false,
      pending = ByteBuf.new maxBlockSize,
      xxh = if #checksum opts then SOME (ref (Xxh64.init 0w0)) else NONE,
      rep1 = ref 1,
      rep2 = ref 4,
      rep3 = ref 8,
      totalIn = ref 0,
      totalOut = ref 0,
      finished = ref false})

  fun deflaterStats (d : deflater) : stats =
    {totalIn = !(#totalIn d),
     totalOut = !(#totalOut d),
     finished = !(#finished d)}

  fun emitPendingBlock (d : deflater, out : ByteBuf.t, isLast : bool) =
    let
      val () =
        if not (!(#headerWritten d)) then
          (writeFrameHeader (out, #opts d, NONE); #headerWritten d := true)
        else ()
      val blk = ByteBuf.toVector (#pending d)
      val blkLen = Word8Vector.length blk
      val () = ByteBuf.clear (#pending d)
      val winSize = ZstdFse.pow2 (#windowLog (#opts d))
    in
      if blkLen = 0 then
        pushBlockHdr (out, isLast, 0, 0)
      else if blkLen >= 4 andalso isAllSame (blk, 0, blkLen) then
        (pushBlockHdr (out, isLast, 1, blkLen);
         ByteBuf.pushByte (out, Word8Vector.sub (blk, 0)))
      else
        case tryCompressBlock (#level (#opts d), blk, 0, blkLen, winSize, #rep1 d, #rep2 d, #rep3 d) of
          SOME comp =>
            (pushBlockHdr (out, isLast, 2, Word8Vector.length comp);
             ByteBuf.pushBytes (out, comp))
        | NONE =>
            (pushBlockHdr (out, isLast, 0, blkLen);
             ByteBuf.pushBytes (out, blk))
    end

  fun deflateChunk (d : deflater, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    if !(#finished d) then
      fail ("ZSTD-FINISHED", "deflateChunk called after finishDeflate", 0)
    else
      let
        val (srcVec, baseOff, len) = Word8VectorSlice.base sl
        val () =
          if len > 0 then
            (#totalIn d := IntInf.+ (!(#totalIn d), IntInf.fromInt len);
             case #xxh d of
               SOME st => st := Xxh64.updateSlice (!st, sl)
             | NONE => ())
          else ()
        val out = ByteBuf.new (Int.max (64, len div 2 + 32))
        fun feed pos =
          if pos >= baseOff + len then ()
          else
            let
              val room = maxBlockSize - ByteBuf.length (#pending d)
              val take = Int.min (room, (baseOff + len) - pos)
              val () = ByteBuf.pushSlice (#pending d, Word8VectorSlice.slice (srcVec, pos, SOME take))
              val () =
                if ByteBuf.length (#pending d) >= maxBlockSize then
                  emitPendingBlock (d, out, false)
                else ()
            in
              feed (pos + take)
            end
        val () = feed baseOff
        val vec = ByteBuf.toVector out
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length vec))
      in
        vec
      end

  fun finishDeflate (d : deflater) : Word8Vector.vector =
    if !(#finished d) then
      fail ("ZSTD-FINISHED", "finishDeflate called twice", 0)
    else
      let
        val out = ByteBuf.new 256
        val () = emitPendingBlock (d, out, true)
        val () =
          case #xxh d of
            SOME st => ByteBuf.pushU32LE (out, Word32.fromLarge (Word64.toLarge (Word64.andb (Xxh64.finish (!st), Word64.fromLarge (Word32.toLarge 0wxFFFFFFFF)))))
          | NONE => ()
        val () = #finished d := true
        val vec = ByteBuf.toVector out
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length vec))
      in
        vec
      end
end
