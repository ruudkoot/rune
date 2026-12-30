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

  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  fun clampOff (n : IntInf.int) : int =
    if IntInf.< (n, 0) then 0
    else
      case Int.maxInt of
        SOME m => if IntInf.> (n, IntInf.fromInt m) then m else IntInf.toInt n
      | NONE => IntInf.toInt n

  (* ---- Lazy-Allocation Ring Window (avoids 128 MiB upfront pre-allocation bombs) ---- *)

  type lazy_win = {
    maxCap : int,
    buf : Word8Array.array ref,
    pos : int ref,
    filled : int ref
  }

  fun newLazyWin (maxCap : int) : lazy_win =
    let
      val cap = Int.max (1, maxCap)
      val initCap = Int.min (cap, 4096)
    in
      {maxCap = cap,
       buf = ref (Word8Array.array (initCap, 0w0)),
       pos = ref 0,
       filled = ref 0}
    end

  fun winPushByte (w : lazy_win, b : Word8.word) : unit =
    let
      val arr0 = !(#buf w)
      val cap0 = Word8Array.length arr0
      val p = !(#pos w)
      val maxCap = #maxCap w
    in
      if p = cap0 andalso cap0 < maxCap then
        let
          val newCap =
            if cap0 > maxCap div 2 then maxCap
            else Int.min (maxCap, Int.max (cap0 * 2, 4096))
          val nextArr = Word8Array.array (newCap, 0w0)
          val () = Word8Array.copy {src = arr0, dst = nextArr, di = 0}
        in
          #buf w := nextArr;
          Word8Array.update (nextArr, p, b);
          let val p' = p + 1
          in
            #pos w := (if p' >= newCap andalso newCap = maxCap then 0 else p');
            #filled w := p'
          end
        end
      else
        (Word8Array.update (arr0, p, b);
         let val p' = p + 1
         in
           if p' >= cap0 andalso cap0 = maxCap then #pos w := 0
           else #pos w := p';
           if !(#filled w) < maxCap then #filled w := !(#filled w) + 1 else ()
         end)
    end

  fun winGetByte (w : lazy_win, dist : int) : Word8.word =
    let
      val arr = !(#buf w)
      val idx = !(#pos w) - dist
      val idx' = if idx < 0 then idx + Word8Array.length arr else idx
    in
      Word8Array.sub (arr, idx')
    end

  (* ---- Streaming Byte-Oriented Zstandard Frame & Block Decoder ---- *)

  type active_frame = {
    hdr : frame_header,
    win : lazy_win,
    maxBlockAllowed : int,
    frameOut : IntInf.int ref,
    xxh : Xxh64.state ref option,
    prevHuff : ZstdFse.huff_dtable option ref,
    prevLlTab : ZstdFse.fse_dtable option ref,
    prevOfTab : ZstdFse.fse_dtable option ref,
    prevMlTab : ZstdFse.fse_dtable option ref,
    rep1 : int ref,
    rep2 : int ref,
    rep3 : int ref
  }

  datatype inf_phase =
      BetweenFrames of {sawAnyFrame : bool}
    | Magic of {sawAnyFrame : bool}
    | SkipLen
    | SkipBody of {rem : IntInf.int}
    | FrameHdrHead
    | FrameHdrRest of {needTotal : int}
    | BlockHdr of active_frame
    | BlockRaw of {fr : active_frame, lastBlock : bool, rem : int}
    | BlockRle of {fr : active_frame, lastBlock : bool, blockSize : int}
    | BlockComp of {fr : active_frame, lastBlock : bool, dataLen : int, buf : ByteBuf.t}
    | FrameCrc of active_frame
    | Finished
    | Failed of {code : string, message : string, byteOffset : int}

  type inflater = {
    opts : decode_options,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    phase : inf_phase ref,
    smallBuf : Word8Array.array,
    smallLen : int ref
  }

  fun newInflater (opts : decode_options) : inflater =
    (validateDecodeOpts opts;
     {opts = opts,
      totalIn = ref (IntInf.fromInt 0),
      totalOut = ref (IntInf.fromInt 0),
      phase = ref (BetweenFrames {sawAnyFrame = false}),
      smallBuf = Word8Array.array (20, 0w0),
      smallLen = ref 0})

  fun inflaterStats (inf : inflater) : stats =
    {totalIn = !(#totalIn inf),
     totalOut = !(#totalOut inf),
     finished =
       case !(#phase inf) of
         Finished => true
       | BetweenFrames {sawAnyFrame} => sawAnyFrame andalso #multiFrame (#opts inf)
       | _ => false}

  fun inflateInto (inf : inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit) =
    let
      val (vec, baseOff, sliceLen) = Word8VectorSlice.base sl
      val stopOff = baseOff + sliceLen
      val opts = #opts inf
      val totalIn = #totalIn inf
      val totalOut = #totalOut inf
      val phase = #phase inf
      val smallBuf = #smallBuf inf
      val smallLen = #smallLen inf

      fun curOff () = clampOff (!totalIn)

      fun failInf (code, msg, off) =
        (phase := Failed {code = code, message = msg, byteOffset = off};
         fail (code, msg, off))

      fun checkFrameOut (fr : active_frame, addN : int, errOff : int) =
        let
          val nextTotal = IntInf.+ (!totalOut, IntInf.fromInt addN)
          val () =
            case #maxOutput opts of
              NONE => ()
            | SOME lim =>
                if IntInf.> (nextTotal, lim) then
                  failInf ("OUTPUT-LIMIT", "Zstd decompressed output exceeds maxOutput limit", errOff)
                else ()
          val () =
            case #contentSize (#hdr fr) of
              NONE => ()
            | SOME cs =>
                if IntInf.> (IntInf.+ (!(#frameOut fr), IntInf.fromInt addN), cs) then
                  failInf ("ZSTD-SIZE", "Zstd decoded bytes exceed Frame_Content_Size", errOff)
                else ()
        in
          ()
        end

      fun emitSliceBytes (fr : active_frame, outSl : Word8VectorSlice.slice, errOff : int) =
        let
          val (ov, oBase, n) = Word8VectorSlice.base outSl
          val () = checkFrameOut (fr, n, errOff)
          val () =
            case #xxh fr of
              SOME st => st := Xxh64.updateSlice (!st, outSl)
            | NONE => ()
          val win = #win fr
          fun push i =
            if i >= n then ()
            else (winPushByte (win, Word8Vector.sub (ov, oBase + i)); push (i + 1))
          val () = push 0
          val () = totalOut := IntInf.+ (!totalOut, IntInf.fromInt n)
          val () = #frameOut fr := IntInf.+ (!(#frameOut fr), IntInf.fromInt n)
        in
          if n > 0 then emit outSl else ()
        end

      fun initActiveFrame (hdr : frame_header, frameOff : int) : active_frame =
        let
          val () =
            case #dictId hdr of
              NONE => ()
            | SOME d =>
                if d <> 0w0 then failInf ("ZSTD-DICT", "Zstd external dictionary required", frameOff)
                else ()
          val () =
            case #maxWindowBytes opts of
              NONE => ()
            | SOME lim =>
                if IntInf.> (#windowSize hdr, lim) then
                  failInf ("ZSTD-WINDOW-LIMIT", "Zstd frame windowSize exceeds maxWindowBytes", frameOff)
                else ()
          val () =
            case (#contentSize hdr, #maxOutput opts) of
              (SOME cs, SOME lim) =>
                if IntInf.> (IntInf.+ (!totalOut, cs), lim) then
                  failInf ("OUTPUT-LIMIT", "Zstd Frame_Content_Size exceeds maxOutput limit", frameOff)
                else ()
            | _ => ()

          val winCap =
            let
              val eff0 = #windowSize hdr
              val eff1 =
                case #contentSize hdr of
                  SOME cs => if IntInf.< (cs, eff0) then cs else eff0
                | NONE => eff0
              val eff2 =
                case #maxOutput opts of
                  SOME lim =>
                    let val rem = IntInf.- (lim, !totalOut)
                    in if IntInf.< (rem, eff1) then IntInf.max (IntInf.fromInt 0, rem) else eff1 end
                | NONE => eff1
              val maxArrInf = IntInf.fromInt Word8Array.maxLen
              val () =
                if IntInf.> (eff2, maxArrInf) then
                  failInf ("ZSTD-WINDOW-LIMIT", "Zstd frame windowSize exceeds array limit", frameOff)
                else ()
            in
              Int.max (1, IntInf.toInt eff2)
            end

          val maxBlockAllowed =
            let val ws = #windowSize hdr
            in
              if IntInf.< (ws, IntInf.fromInt maxBlockSize) andalso not (#singleSegment hdr) then
                IntInf.toInt ws
              else maxBlockSize
            end
        in
          {hdr = hdr,
           win = newLazyWin winCap,
           maxBlockAllowed = maxBlockAllowed,
           frameOut = ref (IntInf.fromInt 0),
           xxh = if #hasChecksum hdr then SOME (ref (Xxh64.init 0w0)) else NONE,
           prevHuff = ref NONE,
           prevLlTab = ref NONE,
           prevOfTab = ref NONE,
           prevMlTab = ref NONE,
           rep1 = ref 1,
           rep2 = ref 4,
           rep3 = ref 8}
        end

      fun decodeCompressedBlock (fr : active_frame, blkVec : Word8Vector.vector, errOff : int) : unit =
        let
          val blkStop = Word8Vector.length blkVec
          val maxBlk = #maxBlockAllowed fr
          val win = #win fr

          fun decodeLiterals (blkOff : int) : Word8Array.array * int * int =
            if blkOff >= blkStop then
              failInf ("TRUNCATED", "truncated Zstd Literals_Section_Header", errOff)
            else
              let
                val b0 = Word8.toInt (Word8Vector.sub (blkVec, blkOff))
                val litType = b0 mod 4
                val sizeFmt = (b0 div 4) mod 4
              in
                if litType = 0 orelse litType = 1 then
                  let
                    val (regenSize, hdrLen) =
                      if sizeFmt = 0 orelse sizeFmt = 2 then
                        (b0 div 8, 1)
                      else if sizeFmt = 1 then
                        if blkOff + 2 > blkStop then failInf ("TRUNCATED", "truncated Zstd literals header", errOff)
                        else
                          let val b1 = Word8.toInt (Word8Vector.sub (blkVec, blkOff + 1))
                          in ((b0 div 16) + b1 * 16, 2) end
                      else
                        if blkOff + 3 > blkStop then failInf ("TRUNCATED", "truncated Zstd literals header", errOff)
                        else
                          let
                            val b1 = Word8.toInt (Word8Vector.sub (blkVec, blkOff + 1))
                            val b2 = Word8.toInt (Word8Vector.sub (blkVec, blkOff + 2))
                          in ((b0 div 16) + b1 * 16 + b2 * 4096, 3) end
                    val () =
                      if regenSize > maxBlk then
                        failInf ("ZSTD-BLOCK", "Zstd literals regenerated size exceeds block maximum", errOff)
                      else ()
                    val dataStart = blkOff + hdrLen
                  in
                    if litType = 0 then
                      if dataStart + regenSize > blkStop then
                        failInf ("TRUNCATED", "truncated Zstd Raw_Literals_Block", errOff)
                      else
                        let val arr = Word8Array.tabulate (regenSize, fn i => Word8Vector.sub (blkVec, dataStart + i))
                        in (arr, regenSize, dataStart + regenSize) end
                    else
                      if dataStart + 1 > blkStop then
                        failInf ("TRUNCATED", "truncated Zstd RLE_Literals_Block", errOff)
                      else
                        let
                          val fillByte = Word8Vector.sub (blkVec, dataStart)
                          val arr = Word8Array.array (regenSize, fillByte)
                        in (arr, regenSize, dataStart + 1) end
                  end
                else
                  let
                    val (fourStreams, regenSize, compSize, hdrLen) =
                      case sizeFmt of
                        0 =>
                          if blkOff + 3 > blkStop then failInf ("TRUNCATED", "truncated Zstd compressed literals header", errOff)
                          else
                            let
                              val v = Binary.getU24LE (blkVec, blkOff)
                              val rs = (v div 16) mod 1024
                              val cs = (v div 16384) mod 1024
                            in (false, rs, cs, 3) end
                      | 1 =>
                          if blkOff + 3 > blkStop then failInf ("TRUNCATED", "truncated Zstd compressed literals header", errOff)
                          else
                            let
                              val v = Binary.getU24LE (blkVec, blkOff)
                              val rs = (v div 16) mod 1024
                              val cs = (v div 16384) mod 1024
                            in (true, rs, cs, 3) end
                      | 2 =>
                          if blkOff + 4 > blkStop then failInf ("TRUNCATED", "truncated Zstd compressed literals header", errOff)
                          else
                            let
                              val v = Binary.getU32LE (blkVec, blkOff)
                              val rs = Word32.toInt (Word32.andb (Word32.>> (v, 0w4), 0wx3FFF))
                              val cs = Word32.toInt (Word32.andb (Word32.>> (v, 0w18), 0wx3FFF))
                            in (true, rs, cs, 4) end
                      | _ =>
                          if blkOff + 5 > blkStop then failInf ("TRUNCATED", "truncated Zstd compressed literals header", errOff)
                          else
                            let
                              val v0 = Word64.fromLarge (Word32.toLarge (Binary.getU32LE (blkVec, blkOff)))
                              val b4 = Word64.fromInt (Word8.toInt (Word8Vector.sub (blkVec, blkOff + 4)))
                              val v = Word64.orb (v0, Word64.<< (b4, 0w32))
                              val rs = Word64.toInt (Word64.andb (Word64.>> (v, 0w4), 0wx3FFFF))
                              val cs = Word64.toInt (Word64.andb (Word64.>> (v, 0w22), 0wx3FFFF))
                            in (true, rs, cs, 5) end
                    val () =
                      if regenSize > maxBlk then
                        failInf ("ZSTD-BLOCK", "Zstd compressed literals exceed block maximum", errOff)
                      else ()
                    val payloadStart = blkOff + hdrLen
                    val payloadStop = payloadStart + compSize
                    val () =
                      if payloadStop > blkStop then
                        failInf ("TRUNCATED", "truncated Zstd compressed literals payload", errOff)
                      else ()
                    val (huffTab, streamStart) =
                      if litType = 2 then
                        let val (ht, used) = ZstdFse.readHuffTable (blkVec, payloadStart, payloadStop)
                        in #prevHuff fr := SOME ht; (ht, payloadStart + used) end
                      else
                        case !(#prevHuff fr) of
                          SOME ht => (ht, payloadStart)
                        | NONE => failInf ("ZSTD-HUFFMAN", "Treeless_Literals_Block without prior Huffman table", errOff)
                    val dst = Word8Array.array (regenSize, 0w0)
                    val () =
                      if not fourStreams then
                        ZstdFse.decodeHuffStream (huffTab, blkVec, streamStart, payloadStop - streamStart, dst, 0, regenSize)
                      else
                        let
                          val () =
                            if streamStart + 6 > payloadStop then
                              failInf ("TRUNCATED", "truncated Zstd 4-stream Huffman jump table", errOff)
                            else ()
                          val c1 = Binary.getU16LE (blkVec, streamStart)
                          val c2 = Binary.getU16LE (blkVec, streamStart + 2)
                          val c3 = Binary.getU16LE (blkVec, streamStart + 4)
                          val s1Off = streamStart + 6
                          val s2Off = s1Off + c1
                          val s3Off = s2Off + c2
                          val s4Off = s3Off + c3
                          val c4 = payloadStop - s4Off
                          val () =
                            if s4Off > payloadStop orelse c4 <= 0 then
                              failInf ("ZSTD-HUFFMAN", "invalid Zstd 4-stream Huffman jump table", errOff)
                            else ()
                          val rChunk = (regenSize + 3) div 4
                          val r4 = regenSize - 3 * rChunk
                          val () =
                            if r4 < 0 then
                              failInf ("ZSTD-HUFFMAN", "invalid Zstd 4-stream regenerated size", errOff)
                            else ()
                        in
                          ZstdFse.decodeHuffStream (huffTab, blkVec, s1Off, c1, dst, 0, rChunk);
                          ZstdFse.decodeHuffStream (huffTab, blkVec, s2Off, c2, dst, rChunk, rChunk);
                          ZstdFse.decodeHuffStream (huffTab, blkVec, s3Off, c3, dst, 2 * rChunk, rChunk);
                          ZstdFse.decodeHuffStream (huffTab, blkVec, s4Off, c4, dst, 3 * rChunk, r4)
                        end
                  in
                    (dst, regenSize, payloadStop)
                  end
              end

          val (lits, litLen, seqOff) = decodeLiterals 0
          val () =
            if seqOff >= blkStop then
              failInf ("TRUNCATED", "truncated Zstd Sequences_Section_Header", errOff)
            else ()
          val b0 = Word8.toInt (Word8Vector.sub (blkVec, seqOff))
          val (numSeq, afterCnt) =
            if b0 = 0 then (0, seqOff + 1)
            else if b0 < 128 then (b0, seqOff + 1)
            else if b0 < 255 then
              if seqOff + 2 > blkStop then failInf ("TRUNCATED", "truncated Zstd sequence count", errOff)
              else ((b0 - 128) * 256 + Word8.toInt (Word8Vector.sub (blkVec, seqOff + 1)), seqOff + 2)
            else
              if seqOff + 3 > blkStop then failInf ("TRUNCATED", "truncated Zstd sequence count", errOff)
              else (Binary.getU16LE (blkVec, seqOff + 1) + 0x7F00, seqOff + 3)
        in
          if numSeq = 0 then
            if afterCnt <> blkStop then
              failInf ("ZSTD-BLOCK", "trailing bytes in zero-sequence Zstd block", errOff)
            else
              emitSliceBytes (fr, Word8VectorSlice.full (Word8Array.vector lits), errOff)
          else
            let
              val () =
                if afterCnt >= blkStop then
                  failInf ("TRUNCATED", "truncated Zstd Symbol_Compression_Modes", errOff)
                else ()
              val modes = Word8.toInt (Word8Vector.sub (blkVec, afterCnt))
              val llMode = (modes div 64) mod 4
              val ofMode = (modes div 16) mod 4
              val mlMode = (modes div 4) mod 4
              val resModes = modes mod 4
              val () =
                if resModes <> 0 then
                  failInf ("ZSTD-BLOCK", "Zstd Symbol_Compression_Modes reserved bits non-zero", errOff)
                else ()
              val cur = ref (afterCnt + 1)

              fun selectTable (mode, defaultTab, prevRef, maxSym, maxAcc) =
                case mode of
                  0 => (prevRef := SOME defaultTab; defaultTab)
                | 1 =>
                    if !cur >= blkStop then failInf ("TRUNCATED", "truncated Zstd RLE FSE symbol", errOff)
                    else
                      let
                        val s = Word8.toInt (Word8Vector.sub (blkVec, !cur))
                        val () = cur := !cur + 1
                        val () =
                          if s > maxSym then failInf ("ZSTD-FSE", "RLE FSE symbol out of range", errOff)
                          else ()
                        val t = ZstdFse.buildRleDTable s
                      in
                        prevRef := SOME t; t
                      end
                | 2 =>
                    let val (t, used) = ZstdFse.readFseTable (blkVec, !cur, blkStop, maxSym, maxAcc)
                    in cur := !cur + used; prevRef := SOME t; t end
                | _ =>
                    (case !prevRef of
                       SOME t => t
                     | NONE => failInf ("ZSTD-FSE", "Repeat_Mode FSE table without prior table", errOff))

              val llTab = selectTable (llMode, ZstdFse.defaultLlDTable, #prevLlTab fr, 35, 9)
              val ofTab = selectTable (ofMode, ZstdFse.defaultOfDTable, #prevOfTab fr, 31, 8)
              val mlTab = selectTable (mlMode, ZstdFse.defaultMlDTable, #prevMlTab fr, 52, 9)

              val rb = ZstdFse.openRevBits (blkVec, !cur, blkStop - !cur)
              val llState = ref (ZstdFse.revReadBits (rb, #accLog llTab))
              val ofState = ref (ZstdFse.revReadBits (rb, #accLog ofTab))
              val mlState = ref (ZstdFse.revReadBits (rb, #accLog mlTab))

              val blkOut = ByteBuf.new (Int.max (256, litLen * 2))
              val litPos = ref 0
              val blkWritten = ref 0
              val rep1 = #rep1 fr
              val rep2 = #rep2 fr
              val rep3 = #rep3 fr

              (* Pre-compute per-block integer caps for zero-IntInf inner sequence loop *)
              val outLimBlk =
                case #maxOutput opts of
                  NONE => maxBlk
                | SOME lim =>
                    let val rem = IntInf.- (lim, !totalOut)
                    in
                      if IntInf.<= (rem, IntInf.fromInt 0) then 0
                      else if IntInf.< (rem, IntInf.fromInt maxBlk) then IntInf.toInt rem
                      else maxBlk
                    end
              val csLimBlk =
                case #contentSize (#hdr fr) of
                  NONE => maxBlk
                | SOME cs =>
                    let val rem = IntInf.- (cs, !(#frameOut fr))
                    in
                      if IntInf.<= (rem, IntInf.fromInt 0) then 0
                      else if IntInf.< (rem, IntInf.fromInt maxBlk) then IntInf.toInt rem
                      else maxBlk
                    end

              fun checkBlkAdd (n : int) =
                let val nextBlk = !blkWritten + n
                in
                  if nextBlk > maxBlk then
                    failInf ("ZSTD-BLOCK", "Zstd block output exceeds block maximum", errOff)
                  else if nextBlk > outLimBlk then
                    failInf ("OUTPUT-LIMIT", "Zstd decompressed output exceeds maxOutput limit", errOff)
                  else if nextBlk > csLimBlk then
                    failInf ("ZSTD-SIZE", "Zstd decoded bytes exceed Frame_Content_Size", errOff)
                  else
                    blkWritten := nextBlk
                end

              fun pushOutByte (b : Word8.word) =
                (winPushByte (win, b);
                 ByteBuf.pushByte (blkOut, b))

              fun execSeq i =
                if i >= numSeq then ()
                else
                  let
                    val llSym = Vector.sub (#symbol llTab, !llState)
                    val ofSym = Vector.sub (#symbol ofTab, !ofState)
                    val mlSym = Vector.sub (#symbol mlTab, !mlState)

                    (* RFC 8878 section 3.1.1.3.2.1.2: extra bits read in order OF, ML, LL *)
                    val ofExtraW = ZstdFse.revReadBitsW64 (rb, ofSym)
                    val ofValW = Word64.+ (Word64.<< (0w1, Word.fromInt ofSym), ofExtraW)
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

                    val () =
                      if !litPos + ll > litLen then
                        failInf ("ZSTD-BLOCK", "Zstd sequence literals exceed literals buffer", errOff)
                      else ()
                    val () = checkBlkAdd ll
                    fun copyLits 0 = ()
                      | copyLits k =
                          (pushOutByte (Word8Array.sub (lits, !litPos));
                           litPos := !litPos + 1;
                           copyLits (k - 1))
                    val () = copyLits ll

                    (* Resolve repeat offsets per RFC 8878 section 3.1.1.5 using Word64 to prevent overflow *)
                    val filledNow = !(#filled win)
                    val offset =
                      if Word64.> (ofValW, 0w3) then
                        let val dW = Word64.- (ofValW, 0w3)
                        in
                          if Word64.> (dW, Word64.fromInt filledNow) then
                            failInf ("ZSTD-OFFSET", "Zstd match offset exceeds history window", errOff)
                          else
                            let val d = Word64.toInt dW
                            in rep3 := !rep2; rep2 := !rep1; rep1 := d; d end
                        end
                      else
                        let
                          val ov = Word64.toInt ofValW
                          val d =
                            if ll > 0 then
                              case ov of
                                1 => !rep1
                              | 2 => let val x = !rep2 in rep2 := !rep1; rep1 := x; x end
                              | _ => let val x = !rep3 in rep3 := !rep2; rep2 := !rep1; rep1 := x; x end
                            else
                              case ov of
                                1 => let val x = !rep2 in rep2 := !rep1; rep1 := x; x end
                              | 2 => let val x = !rep3 in rep3 := !rep2; rep2 := !rep1; rep1 := x; x end
                              | _ =>
                                  let val x = !rep1 - 1
                                  in
                                    if x <= 0 then failInf ("ZSTD-OFFSET", "Zstd repeat offset became <= 0", errOff)
                                    else (rep3 := !rep2; rep2 := !rep1; rep1 := x; x)
                                  end
                        in
                          if d <= 0 orelse d > filledNow then
                            failInf ("ZSTD-OFFSET", "Zstd match offset exceeds history window", errOff)
                          else d
                        end

                    val () = checkBlkAdd ml
                    fun copyMatch 0 = ()
                      | copyMatch k = (pushOutByte (winGetByte (win, offset)); copyMatch (k - 1))
                    val () = copyMatch ml
                  in
                    execSeq (i + 1)
                  end

              val () = execSeq 0
              val () =
                if ZstdFse.revBitsRemaining rb <> 0 then
                  failInf ("ZSTD-STREAM", "trailing unread bits in Zstd sequences stream", errOff)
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
              val outN = Word8Vector.length outVec
              val () = totalOut := IntInf.+ (!totalOut, IntInf.fromInt outN)
              val () = #frameOut fr := IntInf.+ (!(#frameOut fr), IntInf.fromInt outN)
              val () =
                case #xxh fr of
                  SOME st => st := Xxh64.updateSlice (!st, Word8VectorSlice.full outVec)
                | NONE => ()
            in
              if outN > 0 then emit (Word8VectorSlice.full outVec) else ()
            end
        end
        handle Deflate.CompressError {code, message, byteOffset} =>
          failInf (code, message, byteOffset)

      fun finishBlocks (fr : active_frame) : unit =
        let
          val () =
            case #contentSize (#hdr fr) of
              NONE => ()
            | SOME cs =>
                if !(#frameOut fr) <> cs then
                  failInf ("ZSTD-SIZE", "Zstd frame output size disagrees with Frame_Content_Size", curOff ())
                else ()
        in
          case #xxh fr of
            SOME _ => (smallLen := 0; phase := FrameCrc fr)
          | NONE =>
              if #multiFrame opts then phase := BetweenFrames {sawAnyFrame = true}
              else phase := Finished
        end

      fun step i =
        case !phase of
          Failed {code, message, byteOffset} => fail (code, message, byteOffset)
        | Finished => i
        | _ =>
          if i >= stopOff then i
          else
            case !phase of
              Failed {code, message, byteOffset} => fail (code, message, byteOffset)
            | Finished => i
            | BetweenFrames {sawAnyFrame} =>
                (smallLen := 0;
                 phase := Magic {sawAnyFrame = sawAnyFrame};
                 step i)
            | Magic {sawAnyFrame = _} =>
                let
                  val b = Word8Vector.sub (vec, i)
                  val bl = !smallLen
                  val () = Word8Array.update (smallBuf, bl, b)
                  val () = smallLen := bl + 1
                  val () = totalIn := IntInf.+ (!totalIn, IntInf.fromInt 1)
                in
                  if bl + 1 = 4 then
                    let val m = Binary.getU32LEArr (smallBuf, 0)
                    in
                      if m = zstdMagic then
                        (phase := FrameHdrHead; step (i + 1))
                      else if isSkippableMagic m then
                        (smallLen := 0; phase := SkipLen; step (i + 1))
                      else
                        failInf ("ZSTD-MAGIC", "invalid Zstd frame magic", Int.max (0, curOff () - 4))
                    end
                  else step (i + 1)
                end
            | SkipLen =>
                let
                  val b = Word8Vector.sub (vec, i)
                  val bl = !smallLen
                  val () = Word8Array.update (smallBuf, bl, b)
                  val () = smallLen := bl + 1
                  val () = totalIn := IntInf.+ (!totalIn, IntInf.fromInt 1)
                in
                  if bl + 1 = 4 then
                    let val slen = Word32.toLargeInt (Binary.getU32LEArr (smallBuf, 0))
                    in
                      if slen = IntInf.fromInt 0 then
                        phase := BetweenFrames {sawAnyFrame = true}
                      else
                        phase := SkipBody {rem = slen};
                      step (i + 1)
                    end
                  else step (i + 1)
                end
            | SkipBody {rem} =>
                let
                  val avail = IntInf.fromInt (stopOff - i)
                  val take = if IntInf.< (rem, avail) then IntInf.toInt rem else stopOff - i
                  val rem' = IntInf.- (rem, IntInf.fromInt take)
                in
                  totalIn := IntInf.+ (!totalIn, IntInf.fromInt take);
                  if rem' = IntInf.fromInt 0 then
                    phase := BetweenFrames {sawAnyFrame = true}
                  else
                    phase := SkipBody {rem = rem'};
                  step (i + take)
                end
            | FrameHdrHead =>
                let
                  val b = Word8Vector.sub (vec, i)
                  val fhd = Word8.toInt b
                  val () = Word8Array.update (smallBuf, 4, b)
                  val () = smallLen := 5
                  val () = totalIn := IntInf.+ (!totalIn, IntInf.fromInt 1)
                  val fcsFlag = fhd div 64
                  val singleSegment = ((fhd div 32) mod 2) = 1
                  val reserved = ((fhd div 8) mod 2) = 1
                  val dictIdFlag = fhd mod 4
                  val () =
                    if reserved then
                      failInf ("ZSTD-HEADER", "Zstd frame header reserved bit is set", Int.max (0, curOff () - 1))
                    else ()
                  val wdBytes = if singleSegment then 0 else 1
                  val didBytes =
                    case dictIdFlag of 0 => 0 | 1 => 1 | 2 => 2 | _ => 4
                  val fcsBytes =
                    case (fcsFlag, singleSegment) of
                      (0, false) => 0
                    | (0, true) => 1
                    | (1, _) => 2
                    | (2, _) => 4
                    | _ => 8
                  val needTotal = 5 + wdBytes + didBytes + fcsBytes
                in
                  if needTotal = 5 then
                    let
                      val hdrVec = Word8ArraySlice.vector (Word8ArraySlice.slice (smallBuf, 0, SOME 5))
                      val (hdr, _) =
                        parseFrameHeader (hdrVec, 0, 5)
                        handle Deflate.CompressError {code, message, byteOffset} =>
                          failInf (code, message, Int.max (0, curOff () - 5 + byteOffset))
                      val fr = initActiveFrame (hdr, Int.max (0, curOff () - 5))
                    in
                      smallLen := 0;
                      phase := BlockHdr fr;
                      step (i + 1)
                    end
                  else
                    (phase := FrameHdrRest {needTotal = needTotal};
                     step (i + 1))
                end
            | FrameHdrRest {needTotal} =>
                let
                  val b = Word8Vector.sub (vec, i)
                  val bl = !smallLen
                  val () = Word8Array.update (smallBuf, bl, b)
                  val () = smallLen := bl + 1
                  val () = totalIn := IntInf.+ (!totalIn, IntInf.fromInt 1)
                in
                  if bl + 1 = needTotal then
                    let
                      val hdrVec = Word8ArraySlice.vector (Word8ArraySlice.slice (smallBuf, 0, SOME needTotal))
                      val frameOff = Int.max (0, curOff () - needTotal)
                      val (hdr, _) =
                        parseFrameHeader (hdrVec, 0, needTotal)
                        handle Deflate.CompressError {code, message, byteOffset} =>
                          failInf (code, message, frameOff + byteOffset)
                      val fr = initActiveFrame (hdr, frameOff)
                    in
                      smallLen := 0;
                      phase := BlockHdr fr;
                      step (i + 1)
                    end
                  else step (i + 1)
                end
            | BlockHdr fr =>
                let
                  val b = Word8Vector.sub (vec, i)
                  val bl = !smallLen
                  val () = Word8Array.update (smallBuf, bl, b)
                  val () = smallLen := bl + 1
                  val () = totalIn := IntInf.+ (!totalIn, IntInf.fromInt 1)
                in
                  if bl + 1 = 3 then
                    let
                      val bh = Word8.toInt (Word8Array.sub (smallBuf, 0))
                               + Word8.toInt (Word8Array.sub (smallBuf, 1)) * 256
                               + Word8.toInt (Word8Array.sub (smallBuf, 2)) * 65536
                      val lastBlock = (bh mod 2) = 1
                      val blockType = (bh div 2) mod 4
                      val blockSize = bh div 8
                      val blkHdrOff = Int.max (0, curOff () - 3)
                    in
                      case blockType of
                        0 => (* Raw_Block *)
                          if blockSize > #maxBlockAllowed fr then
                            failInf ("ZSTD-BLOCK", "Zstd Raw_Block exceeds window/128 KiB limit", blkHdrOff)
                          else
                            let val () = checkFrameOut (fr, blockSize, blkHdrOff)
                            in
                              if blockSize = 0 then
                                (if lastBlock then finishBlocks fr
                                 else (smallLen := 0; phase := BlockHdr fr);
                                 step (i + 1))
                              else
                                (phase := BlockRaw {fr = fr, lastBlock = lastBlock, rem = blockSize};
                                 step (i + 1))
                            end
                      | 1 => (* RLE_Block *)
                          if blockSize > #maxBlockAllowed fr then
                            failInf ("ZSTD-BLOCK", "Zstd RLE_Block exceeds window/128 KiB limit", blkHdrOff)
                          else
                            let val () = checkFrameOut (fr, blockSize, blkHdrOff)
                            in
                              phase := BlockRle {fr = fr, lastBlock = lastBlock, blockSize = blockSize};
                              step (i + 1)
                            end
                      | 2 => (* Compressed_Block *)
                          if blockSize > #maxBlockAllowed fr then
                            failInf ("ZSTD-BLOCK", "Zstd Compressed_Block exceeds limit", blkHdrOff)
                          else if blockSize = 0 then
                            failInf ("ZSTD-BLOCK", "empty Zstd Compressed_Block", blkHdrOff)
                          else
                            let val initCap = Int.min (blockSize, Int.max (64, stopOff - i - 1))
                            in
                              phase := BlockComp {
                                fr = fr, lastBlock = lastBlock, dataLen = blockSize,
                                buf = ByteBuf.new initCap
                              };
                              step (i + 1)
                            end
                      | _ => failInf ("ZSTD-BLOCK", "reserved Zstd Block_Type 3", blkHdrOff)
                    end
                  else step (i + 1)
                end
            | BlockRaw {fr, lastBlock, rem} =>
                let
                  val take = Int.min (rem, stopOff - i)
                  val sub = Word8VectorSlice.slice (vec, i, SOME take)
                  val () = emitSliceBytes (fr, sub, curOff ())
                  val () = totalIn := IntInf.+ (!totalIn, IntInf.fromInt take)
                  val rem' = rem - take
                in
                  if rem' = 0 then
                    (if lastBlock then finishBlocks fr
                     else (smallLen := 0; phase := BlockHdr fr);
                     step (i + take))
                  else
                    (phase := BlockRaw {fr = fr, lastBlock = lastBlock, rem = rem'};
                     step (i + take))
                end
            | BlockRle {fr, lastBlock, blockSize} =>
                let
                  val b = Word8Vector.sub (vec, i)
                  val () = totalIn := IntInf.+ (!totalIn, IntInf.fromInt 1)
                  val v = Word8Vector.tabulate (blockSize, fn _ => b)
                  val () = emitSliceBytes (fr, Word8VectorSlice.full v, Int.max (0, curOff () - 1))
                in
                  if lastBlock then finishBlocks fr
                  else (smallLen := 0; phase := BlockHdr fr);
                  step (i + 1)
                end
            | BlockComp {fr, lastBlock, dataLen, buf} =>
                let
                  val cur = ByteBuf.length buf
                  val take = Int.min (dataLen - cur, stopOff - i)
                  val () = ByteBuf.pushSlice (buf, Word8VectorSlice.slice (vec, i, SOME take))
                  val () = totalIn := IntInf.+ (!totalIn, IntInf.fromInt take)
                in
                  if cur + take = dataLen then
                    let
                      val blkVec = ByteBuf.toVector buf
                      val () = decodeCompressedBlock (fr, blkVec, Int.max (0, curOff () - dataLen))
                    in
                      if lastBlock then finishBlocks fr
                      else (smallLen := 0; phase := BlockHdr fr);
                      step (i + take)
                    end
                  else step (i + take)
                end
            | FrameCrc fr =>
                let
                  val b = Word8Vector.sub (vec, i)
                  val bl = !smallLen
                  val () = Word8Array.update (smallBuf, bl, b)
                  val () = smallLen := bl + 1
                  val () = totalIn := IntInf.+ (!totalIn, IntInf.fromInt 1)
                in
                  if bl + 1 = 4 then
                    let
                      val expected = Binary.getU32LEArr (smallBuf, 0)
                      val actual =
                        case #xxh fr of
                          SOME st => Word32.fromLarge (Word64.toLarge (Word64.andb (Xxh64.finish (!st), Word64.fromLarge (Word32.toLarge 0wxFFFFFFFF))))
                        | NONE => 0w0
                    in
                      if actual <> expected then
                        failInf ("ZSTD-CHECKSUM", "Zstd XXH64 content checksum mismatch", Int.max (0, curOff () - 4))
                      else
                        (if #multiFrame opts then phase := BetweenFrames {sawAnyFrame = true}
                         else phase := Finished;
                         step (i + 1))
                    end
                  else step (i + 1)
                end

      val endPos = step baseOff
      val finished =
        case !phase of
          Finished => true
        | BetweenFrames {sawAnyFrame} => sawAnyFrame andalso #multiFrame opts
        | _ => false
    in
      {consumed = endPos - baseOff, finished = finished}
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
    case !(#phase inf) of
      Finished => ()
    | BetweenFrames {sawAnyFrame} =>
        if sawAnyFrame then #phase inf := Finished
        else fail ("TRUNCATED", "empty Zstd stream", 0)
    | Failed {code, message, byteOffset} => fail (code, message, byteOffset)
    | _ => fail ("TRUNCATED", "truncated Zstd frame", clampOff (!(#totalIn inf)))

  fun decompressSlice (opts : decode_options) (sl : Word8VectorSlice.slice) =
    let
      val singleOpts : decode_options = {
        maxOutput = #maxOutput opts,
        maxWindowBytes = #maxWindowBytes opts,
        multiFrame = false
      }
      val inf = newInflater singleOpts
      val {out, consumed, ...} = inflateChunk (inf, sl)
      val () = finishInflate inf
    in
      {data = out, consumed = consumed}
    end

  fun decompressWith (opts : decode_options) (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val inf = newInflater opts
      val {out, ...} = inflateChunk (inf, Word8VectorSlice.full data)
      val () = finishInflate inf
    in
      out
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

  (* ---- Streaming Zstandard Deflater ---- *)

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
