(* Pure Standard ML LZ4 Frame Format v1.6.4 and raw block encoder and bounded
   streaming decoder over `Xxh32` (`lib/checksum`).

   Implements: LZ4 *)
structure Lz4 :> LZ4 =
struct
  datatype block_max_size =
      Block64K
    | Block256K
    | Block1M
    | Block4M

  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  type encode_options = {
    blockMaxSize : block_max_size,
    blockIndependent : bool,
    blockChecksum : bool,
    contentChecksum : bool
  }

  val defaultEncodeOptions : encode_options = {
    blockMaxSize = Block4M,
    blockIndependent = true,
    blockChecksum = false,
    contentChecksum = true
  }

  type decode_options = {
    maxOutput : IntInf.int option,
    maxBlockSize : int option,
    verifyChecksums : bool
  }

  val defaultDecodeOptions : decode_options = {
    maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput),
    maxBlockSize = SOME 4194304,
    verifyChecksums = true
  }

  fun fail (code : string, msg : string, off : int) =
    raise Deflate.CompressError {code = code, message = msg, byteOffset = off}

  fun blockSizeBytes Block64K = 65536
    | blockSizeBytes Block256K = 262144
    | blockSizeBytes Block1M = 1048576
    | blockSizeBytes Block4M = 4194304

  fun blockSizeId Block64K = 4
    | blockSizeId Block256K = 5
    | blockSizeId Block1M = 6
    | blockSizeId Block4M = 7

  fun blockSizeFromId (id : int, off : int) : int =
    case id of
      4 => 65536
    | 5 => 262144
    | 6 => 1048576
    | 7 => 4194304
    | _ => fail ("LZ4-HEADER", "invalid LZ4 block max size ID", off)

  fun isLz4 (v : Word8Vector.vector) : bool =
    if Word8Vector.length v < 4 then false
    else
      let val m = Binary.getU32LE (v, 0)
      in
        m = 0wx184D2204 orelse (m >= 0wx184D2A50 andalso m <= 0wx184D2A5F)
      end

  val readU32LEArr = Binary.getU32LEArr
  val readU64LEInfArr = Binary.getU64LEArr

  (* ---- Raw LZ4 Block Codec (with optional 64 KiB prefix history) ---- *)

  fun pushLenBytes (out : ByteBuf.t, rem : int) : unit =
    if rem >= 255 then (ByteBuf.pushByte (out, 0wxFF); pushLenBytes (out, rem - 255))
    else ByteBuf.pushByte (out, Word8.fromInt rem)

  fun pushLiterals (out : ByteBuf.t, src : Word8Vector.vector, anchor : int, litLen : int) : unit =
    let
      val tokLit = if litLen >= 15 then 15 else litLen
      val () = ByteBuf.pushByte (out, Word8.fromInt (tokLit * 16))
      val () = if litLen >= 15 then pushLenBytes (out, litLen - 15) else ()
    in
      if litLen > 0 then
        ByteBuf.pushSlice (out, Word8VectorSlice.slice (src, anchor, SOME litLen))
      else ()
    end

  fun compressBlockWithPrefix (prefix : Word8Vector.vector, data : Word8Vector.vector) : Word8Vector.vector =
    let
      val prefLen = Word8Vector.length prefix
      val n = Word8Vector.length data
      val out = ByteBuf.new (Int.max (16, n + n div 255 + 16))
    in
      if n = 0 then Word8Vector.fromList []
      else if n < 13 then
        (pushLiterals (out, data, 0, n); ByteBuf.toVector out)
      else
        let
          (* Combined virtual index: 0..prefLen-1 is prefix, prefLen..prefLen+n-1 is data. *)
          val total = prefLen + n
          val mfLimit = total - 12
          val matchLimit = total - 5

          fun byteAt idx =
            if idx < prefLen then Word8Vector.sub (prefix, idx)
            else Word8Vector.sub (data, idx - prefLen)

          fun hash4 idx =
            let
              val u =
                if idx >= prefLen then
                  Binary.getU32LE (data, idx - prefLen)
                else if idx + 4 <= prefLen then
                  Binary.getU32LE (prefix, idx)
                else
                  let
                    fun b k = Word32.fromInt (Word8.toInt (byteAt (idx + k)))
                  in
                    Word32.orb (b 0,
                    Word32.orb (Word32.<< (b 1, 0w8),
                    Word32.orb (Word32.<< (b 2, 0w16),
                                Word32.<< (b 3, 0w24))))
                  end
            in
              Word32.toInt (Word32.>> (Word32.* (u, 0wx9E3779B1), 0w20))
            end

          val ht = Array.array (4096, ~1)

          (* Seed hash table with prefix positions if linked block has prefix history. *)
          fun seedPrefix p =
            if p + 4 > prefLen then ()
            else
              (Array.update (ht, hash4 p, p);
               seedPrefix (p + 2))
          val () = if prefLen >= 4 then seedPrefix (Int.max (0, prefLen - 65535)) else ()

          fun matchEq4 (a, b) =
            byteAt a = byteAt b andalso
            byteAt (a + 1) = byteAt (b + 1) andalso
            byteAt (a + 2) = byteAt (b + 2) andalso
            byteAt (a + 3) = byteAt (b + 3)

          fun extendMatch (a, b) =
            if b < matchLimit andalso byteAt a = byteAt b then extendMatch (a + 1, b + 1)
            else b

          fun loop (ip, anchor) =
            if ip > mfLimit then
              pushLiterals (out, data, anchor - prefLen, total - anchor)
            else
              let
                val h = hash4 ip
                val cand = Array.sub (ht, h)
                val () = Array.update (ht, h, ip)
              in
                if cand >= 0 andalso ip - cand <= 65535 andalso ip > cand andalso matchEq4 (cand, ip) then
                  let
                    val mEnd = extendMatch (cand + 4, ip + 4)
                    val matchLen = mEnd - ip
                    val litLen = ip - anchor
                    val offset = ip - cand
                    val tokLit = if litLen >= 15 then 15 else litLen
                    val tokMat = if matchLen - 4 >= 15 then 15 else matchLen - 4
                    val () = ByteBuf.pushByte (out, Word8.fromInt (tokLit * 16 + tokMat))
                    val () = if litLen >= 15 then pushLenBytes (out, litLen - 15) else ()
                    val () =
                      if litLen > 0 then
                        ByteBuf.pushSlice (out, Word8VectorSlice.slice (data, anchor - prefLen, SOME litLen))
                      else ()
                    val () = ByteBuf.pushU16LE (out, offset)
                    val () = if matchLen - 4 >= 15 then pushLenBytes (out, matchLen - 4 - 15) else ()
                  in
                    if mEnd - 2 <= mfLimit then Array.update (ht, hash4 (mEnd - 2), mEnd - 2) else ();
                    loop (mEnd, mEnd)
                  end
                else
                  loop (ip + 1, anchor)
              end
        in
          loop (prefLen, prefLen);
          ByteBuf.toVector out
        end
    end

  fun compressBlock (data : Word8Vector.vector) : Word8Vector.vector =
    compressBlockWithPrefix (Word8Vector.fromList [], data)

  fun decompressBlockWithPrefix {
        prefix : Word8Vector.vector,
        data : Word8Vector.vector,
        maxOutput : int option,
        baseOff : int
      } : Word8Vector.vector =
    let
      val () =
        case maxOutput of
          SOME m => if m < 0 then fail ("INVALID-LIMIT", "negative maxOutput limit", baseOff) else ()
        | NONE => ()
      val prefLen = Word8Vector.length prefix
      val inLen = Word8Vector.length data
      val initCap =
        let val g = Int.max (16, Int.min (65536, inLen * 3))
        in case maxOutput of SOME m => Int.min (g, m) | NONE => g end
      val out =
        case maxOutput of
          SOME m => ByteBuf.newBounded {initial = initCap, maxBytes = m}
        | NONE => ByteBuf.new initCap

      val maxSafeLen = 1073741823

      fun readExtra (pos, acc, capOpt, capCode, capMsg) =
        if pos >= inLen then fail ("TRUNCATED", "truncated LZ4 block length extension", baseOff + pos)
        else
          let
            val b = Word8.toInt (Word8Vector.sub (data, pos))
          in
            if acc > maxSafeLen - b then
              fail (capCode, capMsg, baseOff + pos)
            else
              let
                val acc' = acc + b
                val () =
                  case capOpt of
                    SOME cap =>
                      if acc' > cap then fail (capCode, capMsg, baseOff + pos)
                      else ()
                  | NONE => ()
              in
                if b = 255 then readExtra (pos + 1, acc', capOpt, capCode, capMsg)
                else (acc', pos + 1)
              end
          end

      fun checkOut (need, pos) =
        case maxOutput of
          SOME m =>
            if ByteBuf.length out + need > m then
              fail ("OUTPUT-LIMIT", "LZ4 block output exceeds maxOutput limit", baseOff + pos)
            else ()
        | NONE => ()

      fun loop pos =
        if pos >= inLen then ()
        else
          let
            val tok = Word8.toInt (Word8Vector.sub (data, pos))
            val litBase = tok div 16
            val matBase = tok mod 16
            val (litLen, pos1) =
              if litBase = 15 then
                readExtra (pos + 1, 15, SOME (inLen - pos), "TRUNCATED", "truncated LZ4 block literals")
              else (litBase, pos + 1)
            val () =
              if pos1 + litLen > inLen then
                fail ("TRUNCATED", "truncated LZ4 block literals", baseOff + pos1)
              else ()
            val () = checkOut (litLen, pos1)
            val () =
              if litLen > 0 then
                ByteBuf.pushSlice (out, Word8VectorSlice.slice (data, pos1, SOME litLen))
                handle ByteBuf.CapacityExceeded =>
                  fail ("OUTPUT-LIMIT", "LZ4 block output exceeds maxOutput limit", baseOff + pos1)
              else ()
            val pos2 = pos1 + litLen
          in
            if pos2 >= inLen then ()
            else
              let
                val () =
                  if pos2 + 2 > inLen then
                    fail ("TRUNCATED", "truncated LZ4 block match offset", baseOff + pos2)
                  else ()
                val offset = Binary.getU16LE (data, pos2)
                val () =
                  if offset = 0 then fail ("LZ4-CORRUPT", "zero LZ4 match offset", baseOff + pos2)
                  else ()
                val curOutLen = ByteBuf.length out
                val matCapOpt =
                  case maxOutput of
                    SOME m => SOME (m - curOutLen)
                  | NONE => NONE
                val (matLen, pos3) =
                  if matBase = 15 then
                    readExtra (pos2 + 2, 19, matCapOpt, "OUTPUT-LIMIT", "LZ4 block output exceeds maxOutput limit")
                  else (matBase + 4, pos2 + 2)
                val () =
                  if offset > prefLen + curOutLen then
                    fail ("LZ4-CORRUPT", "LZ4 match offset exceeds available history", baseOff + pos2)
                  else ()
                val () = checkOut (matLen, pos3)
                val dstStart = curOutLen
                val () =
                  ByteBuf.pushZeros (out, matLen)
                  handle ByteBuf.CapacityExceeded =>
                    fail ("OUTPUT-LIMIT", "LZ4 block output exceeds maxOutput limit", baseOff + pos3)
                fun copyMatch k =
                  if k >= matLen then ()
                  else
                    let
                      val srcVirtual = prefLen + dstStart + k - offset
                      val b =
                        if srcVirtual < prefLen then Word8Vector.sub (prefix, srcVirtual)
                        else ByteBuf.sub (out, srcVirtual - prefLen)
                    in
                      ByteBuf.update (out, dstStart + k, b);
                      copyMatch (k + 1)
                    end
                val () = copyMatch 0
              in
                loop pos3
              end
          end

      val () = loop 0
    in
      ByteBuf.toVector out
    end

  fun decompressBlock {data, maxOutput} =
    decompressBlockWithPrefix {
      prefix = Word8Vector.fromList [],
      data = data,
      maxOutput = maxOutput,
      baseOff = 0
    }

  (* ---- Rolling 64 KiB History Helper for Linked Blocks ---- *)

  fun updateHistory (prev : Word8Vector.vector, added : Word8Vector.vector) : Word8Vector.vector =
    let
      val an = Word8Vector.length added
    in
      if an >= 65536 then
        Word8VectorSlice.vector (Word8VectorSlice.slice (added, an - 65536, SOME 65536))
      else
        let
          val pn = Word8Vector.length prev
          val keep = Int.min (pn, 65536 - an)
        in
          if keep = 0 then added
          else
            Word8Vector.concat [
              Word8VectorSlice.vector (Word8VectorSlice.slice (prev, pn - keep, SOME keep)),
              added
            ]
        end
    end

  (* ---- Streaming LZ4 Frame v1.6.4 Decoder ---- *)

  type active_frame = {
    blockIndep : bool,
    blockChecksum : bool,
    contentChecksum : bool,
    expectedContentSize : IntInf.int option,
    blockMaxSize : int,
    contentHash : Xxh32.state ref,
    frameOutBytes : IntInf.int ref,
    history : Word8Vector.vector ref
  }

  datatype inf_phase =
      BetweenFrames of {frameCount : int}
    | Magic
    | SkipLen
    | SkipBody of {rem : IntInf.int}
    | FrameDesc of {flg : int, bd : int, needExtra : int}
    | BlockSize of active_frame
    | BlockPayload of {
        frame : active_frame,
        uncompressed : bool,
        dataLen : int,
        buf : ByteBuf.t
      }
    | BlockCrc of {frame : active_frame, blockVec : Word8Vector.vector, uncompressed : bool}
    | ContentCrc of active_frame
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
    let
      val () =
        case #maxOutput opts of
          SOME m => if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative maxOutput limit", 0) else ()
        | NONE => ()
      val () =
        case #maxBlockSize opts of
          SOME m => if m < 0 then fail ("INVALID-LIMIT", "negative maxBlockSize limit", 0) else ()
        | NONE => ()
    in
      {opts = opts,
       totalIn = ref (IntInf.fromInt 0),
       totalOut = ref (IntInf.fromInt 0),
       phase = ref (BetweenFrames {frameCount = 0}),
       smallBuf = Word8Array.array (16, 0w0),
       smallLen = ref 0}
    end

  fun infOffset (inf : inflater) : int =
    let val t = !(#totalIn inf)
    in
      if IntInf.< (t, 0) then 0
      else
        case Int.maxInt of
          SOME m => if IntInf.> (t, IntInf.fromInt m) then m else IntInf.toInt t
        | NONE => IntInf.toInt t
    end

  fun inflateInto (inf : inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit)
      : {consumed : int, finished : bool} =
    let
      val (vec, start, len) = Word8VectorSlice.base sl
      val stop = start + len

      fun failInf (code, msg, off) =
        (#phase inf := Failed {code = code, message = msg, byteOffset = off};
         fail (code, msg, off))

      fun processBlock (fr : active_frame, blockVec : Word8Vector.vector, uncompressed : bool) : unit =
        let
          val (remCap, cappedByOutLimit) =
            case #maxOutput (#opts inf) of
              NONE => (SOME (#blockMaxSize fr), false)
            | SOME m =>
                let val rem = IntInf.- (m, !(#totalOut inf))
                in
                  if IntInf.< (rem, IntInf.fromInt (#blockMaxSize fr)) then
                    (SOME (IntInf.toInt rem), true)
                  else
                    (SOME (#blockMaxSize fr), false)
                end
          val decoded =
            if uncompressed then
              let
                val bl = Word8Vector.length blockVec
                val () =
                  case #maxOutput (#opts inf) of
                    SOME m =>
                      if IntInf.> (IntInf.+ (!(#totalOut inf), IntInf.fromInt bl), m) then
                        failInf ("OUTPUT-LIMIT", "LZ4 output exceeds maxOutput limit", infOffset inf)
                      else ()
                  | NONE => ()
              in
                blockVec
              end
            else
              (decompressBlockWithPrefix {
                 prefix = if #blockIndep fr then Word8Vector.fromList [] else !(#history fr),
                 data = blockVec,
                 maxOutput = remCap,
                 baseOff = infOffset inf
               }
               handle Deflate.CompressError {code, message, byteOffset} =>
                 if code = "OUTPUT-LIMIT" andalso not cappedByOutLimit then
                   failInf ("LZ4-BLOCK", "LZ4 decoded block exceeds BlockMaxSize", byteOffset)
                 else
                   failInf (code, message, byteOffset))
          val dn = Word8Vector.length decoded
          val () =
            if dn > #blockMaxSize fr then
              failInf ("LZ4-BLOCK", "LZ4 decoded block exceeds BlockMaxSize", infOffset inf)
            else ()
          val nextFrameOut = IntInf.+ (!(#frameOutBytes fr), IntInf.fromInt dn)
          val () =
            case #expectedContentSize fr of
              SOME exp =>
                if IntInf.> (nextFrameOut, exp) then
                  failInf ("LZ4-SIZE", "LZ4 decoded output exceeds declared content size", infOffset inf)
                else ()
            | NONE => ()
          val () = #totalOut inf := IntInf.+ (!(#totalOut inf), IntInf.fromInt dn)
          val () = #frameOutBytes fr := nextFrameOut
          val () =
            if #contentChecksum fr then #contentHash fr := Xxh32.updateSlice (!(#contentHash fr), Word8VectorSlice.full decoded)
            else ()
          val () =
            if not (#blockIndep fr) andalso dn > 0 then
              #history fr := updateHistory (!(#history fr), decoded)
            else ()
        in
          if dn > 0 then emit (Word8VectorSlice.full decoded) else ()
        end

      fun finishFrame (fr : active_frame) : unit =
        let
          val () =
            case #expectedContentSize fr of
              NONE => ()
            | SOME exp =>
                if !(#frameOutBytes fr) <> exp then
                  failInf ("LZ4-SIZE", "LZ4 decoded content size mismatch", infOffset inf)
                else ()
        in
          #phase inf := BetweenFrames {frameCount = 1}
        end

      fun step i =
        case !(#phase inf) of
          Failed {code, message, byteOffset} => fail (code, message, byteOffset)
        | _ =>
          if i >= stop then i
          else
            case !(#phase inf) of
              Failed {code, message, byteOffset} => fail (code, message, byteOffset)
            | BetweenFrames _ =>
                (#smallLen inf := 0;
                 #phase inf := Magic;
                 step i)
            | Magic =>
                let
                  val b = Word8Vector.sub (vec, i)
                  val bl = !(#smallLen inf)
                  val () = Word8Array.update (#smallBuf inf, bl, b)
                  val () = #smallLen inf := bl + 1
                  val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
                in
                  if bl + 1 = 4 then
                    let val m = readU32LEArr (#smallBuf inf, 0)
                    in
                      if m = 0wx184D2204 then
                        (#smallLen inf := 0;
                         #phase inf := FrameDesc {flg = ~1, bd = ~1, needExtra = 0};
                         step (i + 1))
                      else if m >= 0wx184D2A50 andalso m <= 0wx184D2A5F then
                        (#smallLen inf := 0;
                         #phase inf := SkipLen;
                         step (i + 1))
                      else
                        failInf ("LZ4-MAGIC", "invalid LZ4 frame magic", Int.max (0, infOffset inf - 4))
                    end
                  else step (i + 1)
                end
            | SkipLen =>
                let
                  val b = Word8Vector.sub (vec, i)
                  val bl = !(#smallLen inf)
                  val () = Word8Array.update (#smallBuf inf, bl, b)
                  val () = #smallLen inf := bl + 1
                  val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
                in
                  if bl + 1 = 4 then
                    let val slen = Word32.toLargeInt (readU32LEArr (#smallBuf inf, 0))
                    in
                      if slen = IntInf.fromInt 0 then
                        #phase inf := BetweenFrames {frameCount = 1}
                      else
                        #phase inf := SkipBody {rem = slen};
                      step (i + 1)
                    end
                  else step (i + 1)
                end
            | SkipBody {rem} =>
                let
                  val avail = IntInf.fromInt (stop - i)
                  val take = if IntInf.< (rem, avail) then IntInf.toInt rem else stop - i
                  val rem' = IntInf.- (rem, IntInf.fromInt take)
                in
                  #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt take);
                  if rem' = IntInf.fromInt 0 then
                    #phase inf := BetweenFrames {frameCount = 1}
                  else
                    #phase inf := SkipBody {rem = rem'};
                  step (i + take)
                end
            | FrameDesc {flg, bd, needExtra} =>
                let
                  val b = Word8Vector.sub (vec, i)
                  val bl = !(#smallLen inf)
                  val () = Word8Array.update (#smallBuf inf, bl, b)
                  val () = #smallLen inf := bl + 1
                  val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
                in
                  if bl = 0 then
                    let
                      val f = Word8.toInt b
                      val () =
                        if f div 64 <> 1 then failInf ("LZ4-HEADER", "unsupported LZ4 frame version", Int.max (0, infOffset inf - 1))
                        else if (f div 2) mod 2 <> 0 then failInf ("LZ4-HEADER", "reserved LZ4 FLG bit set", Int.max (0, infOffset inf - 1))
                        else if f mod 2 <> 0 then failInf ("LZ4-UNSUPPORTED", "LZ4 preset dictionary ID unsupported", Int.max (0, infOffset inf - 1))
                        else ()
                      val hasCSize = ((f div 8) mod 2) = 1
                      val extra = if hasCSize then 8 else 0
                    in
                      #phase inf := FrameDesc {flg = f, bd = ~1, needExtra = extra};
                      step (i + 1)
                    end
                  else if bl = 1 then
                    let
                      val d = Word8.toInt b
                      val () =
                        if d mod 16 <> 0 orelse d >= 128 then
                          failInf ("LZ4-HEADER", "reserved LZ4 BD bits set", Int.max (0, infOffset inf - 1))
                        else ()
                      val _ =
                        blockSizeFromId ((d div 16) mod 8, Int.max (0, infOffset inf - 1))
                        handle Deflate.CompressError {code, message, byteOffset} => failInf (code, message, byteOffset)
                    in
                      #phase inf := FrameDesc {flg = flg, bd = d, needExtra = needExtra};
                      step (i + 1)
                    end
                  else if bl + 1 = 2 + needExtra + 1 then
                    let
                      val descLen = 2 + needExtra
                      val descVec = Word8Vector.tabulate (descLen, fn k => Word8Array.sub (#smallBuf inf, k))
                      val storedHc = Word8.toInt b
                      val calcHc = Word32.toInt (Word32.andb (Word32.>> (Xxh32.hash (0w0, descVec), 0w8), 0wxFF))
                      val () =
                        if #verifyChecksums (#opts inf) andalso calcHc <> storedHc then
                          failInf ("LZ4-HEADER", "LZ4 header XXH32 checksum mismatch", Int.max (0, infOffset inf - 1))
                        else ()
                      val bMax =
                        blockSizeFromId ((bd div 16) mod 8, Int.max (0, infOffset inf - 1))
                        handle Deflate.CompressError {code, message, byteOffset} => failInf (code, message, byteOffset)
                      val () =
                        case #maxBlockSize (#opts inf) of
                          SOME lim =>
                            if bMax > lim then
                              failInf ("LZ4-BLOCK-LIMIT", "LZ4 frame block size exceeds maxBlockSize", infOffset inf)
                            else ()
                        | NONE => ()
                      val hasCSize = ((flg div 8) mod 2) = 1
                      val cSizeOpt = if hasCSize then SOME (readU64LEInfArr (#smallBuf inf, 2)) else NONE
                      val () =
                        case (cSizeOpt, #maxOutput (#opts inf)) of
                          (SOME cs, SOME m) =>
                            if IntInf.> (IntInf.+ (!(#totalOut inf), cs), m) then
                              failInf ("OUTPUT-LIMIT", "LZ4 declared content size exceeds maxOutput", infOffset inf)
                            else ()
                        | _ => ()
                      val fr : active_frame = {
                        blockIndep = ((flg div 32) mod 2) = 1,
                        blockChecksum = ((flg div 16) mod 2) = 1,
                        contentChecksum = ((flg div 4) mod 2) = 1,
                        expectedContentSize = cSizeOpt,
                        blockMaxSize = bMax,
                        contentHash = ref (Xxh32.init 0w0),
                        frameOutBytes = ref (IntInf.fromInt 0),
                        history = ref (Word8Vector.fromList [])
                      }
                    in
                      #smallLen inf := 0;
                      #phase inf := BlockSize fr;
                      step (i + 1)
                    end
                  else step (i + 1)
                end
            | BlockSize fr =>
                let
                  val b = Word8Vector.sub (vec, i)
                  val bl = !(#smallLen inf)
                  val () = Word8Array.update (#smallBuf inf, bl, b)
                  val () = #smallLen inf := bl + 1
                  val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
                in
                  if bl + 1 = 4 then
                    let
                      val w = readU32LEArr (#smallBuf inf, 0)
                    in
                      if w = 0w0 then
                        (if #contentChecksum fr then
                           (#smallLen inf := 0; #phase inf := ContentCrc fr)
                         else finishFrame fr;
                         step (i + 1))
                      else
                        let
                          val uncomp = Word32.andb (w, 0wx80000000) <> 0w0
                          val wLen = Word32.andb (w, 0wx7FFFFFFF)
                          val dLen =
                            if Word32.> (wLen, Word32.fromInt (#blockMaxSize fr)) then
                              failInf ("LZ4-BLOCK", "LZ4 block data size exceeds BlockMaxSize", Int.max (0, infOffset inf - 4))
                            else
                              Word32.toInt wLen
                          val () =
                            if uncomp then
                              (case #maxOutput (#opts inf) of
                                 SOME m =>
                                   if IntInf.> (IntInf.+ (!(#totalOut inf), IntInf.fromInt dLen), m) then
                                     failInf ("OUTPUT-LIMIT", "LZ4 uncompressed block exceeds maxOutput limit", Int.max (0, infOffset inf - 4))
                                   else ()
                               | NONE => ();
                               case #expectedContentSize fr of
                                 SOME exp =>
                                   if IntInf.> (IntInf.+ (!(#frameOutBytes fr), IntInf.fromInt dLen), exp) then
                                     failInf ("LZ4-SIZE", "LZ4 uncompressed block exceeds declared content size", Int.max (0, infOffset inf - 4))
                                   else ()
                               | NONE => ())
                            else ()
                        in
                          if dLen = 0 then
                            (if #blockChecksum fr then
                               (#smallLen inf := 0;
                                #phase inf := BlockCrc {frame = fr, blockVec = Word8Vector.fromList [], uncompressed = uncomp})
                             else
                               (processBlock (fr, Word8Vector.fromList [], uncomp);
                                #smallLen inf := 0;
                                #phase inf := BlockSize fr);
                             step (i + 1))
                          else
                            let
                              val initCap = Int.min (dLen, Int.max (64, stop - i - 1))
                            in
                              #phase inf := BlockPayload {
                                frame = fr,
                                uncompressed = uncomp,
                                dataLen = dLen,
                                buf = ByteBuf.new initCap
                              };
                              step (i + 1)
                            end
                        end
                    end
                  else step (i + 1)
                end
            | BlockPayload {frame, uncompressed, dataLen, buf} =>
                let
                  val cur = ByteBuf.length buf
                  val take = Int.min (dataLen - cur, stop - i)
                  val () = ByteBuf.pushSlice (buf, Word8VectorSlice.slice (vec, i, SOME take))
                  val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt take)
                in
                  if cur + take = dataLen then
                    let val blockVec = ByteBuf.toVector buf
                    in
                      if #blockChecksum frame then
                        (#smallLen inf := 0;
                         #phase inf := BlockCrc {frame = frame, blockVec = blockVec, uncompressed = uncompressed})
                      else
                        (processBlock (frame, blockVec, uncompressed);
                         #smallLen inf := 0;
                         #phase inf := BlockSize frame);
                      step (i + take)
                    end
                  else step (i + take)
                end
            | BlockCrc {frame, blockVec, uncompressed} =>
                let
                  val b = Word8Vector.sub (vec, i)
                  val bl = !(#smallLen inf)
                  val () = Word8Array.update (#smallBuf inf, bl, b)
                  val () = #smallLen inf := bl + 1
                  val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
                in
                  if bl + 1 = 4 then
                    let
                      val stored = readU32LEArr (#smallBuf inf, 0)
                      val actual = Xxh32.hash (0w0, blockVec)
                      val () =
                        if #verifyChecksums (#opts inf) andalso stored <> actual then
                          failInf ("LZ4-CHECKSUM", "LZ4 block XXH32 checksum mismatch", Int.max (0, infOffset inf - 4))
                        else ()
                    in
                      processBlock (frame, blockVec, uncompressed);
                      #smallLen inf := 0;
                      #phase inf := BlockSize frame;
                      step (i + 1)
                    end
                  else step (i + 1)
                end
            | ContentCrc fr =>
                let
                  val b = Word8Vector.sub (vec, i)
                  val bl = !(#smallLen inf)
                  val () = Word8Array.update (#smallBuf inf, bl, b)
                  val () = #smallLen inf := bl + 1
                  val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
                in
                  if bl + 1 = 4 then
                    let
                      val stored = readU32LEArr (#smallBuf inf, 0)
                      val actual = Xxh32.finish (!(#contentHash fr))
                      val () =
                        if #verifyChecksums (#opts inf) andalso stored <> actual then
                          failInf ("LZ4-CHECKSUM", "LZ4 content XXH32 checksum mismatch", Int.max (0, infOffset inf - 4))
                        else ()
                    in
                      finishFrame fr;
                      step (i + 1)
                    end
                  else step (i + 1)
                end

      val endPos = step start
      val done =
        case !(#phase inf) of
          BetweenFrames {frameCount} => frameCount > 0
        | _ => false
    in
      {consumed = endPos - start, finished = done}
    end

  fun inflateChunk (inf : inflater, sl : Word8VectorSlice.slice)
      : {out : Word8Vector.vector, consumed : int, finished : bool} =
    let
      val acc = ref ([] : Word8Vector.vector list)
      fun emit s =
        if Word8VectorSlice.length s > 0 then acc := Word8VectorSlice.vector s :: !acc else ()
      val {consumed, finished} = inflateInto (inf, sl, emit)
      val out =
        case !acc of
          [] => Word8Vector.fromList []
        | [only] => only
        | xs => Word8Vector.concat (List.rev xs)
    in
      {out = out, consumed = consumed, finished = finished}
    end

  fun finishInflate (inf : inflater) : unit =
    case !(#phase inf) of
      BetweenFrames {frameCount} =>
        if frameCount > 0 then ()
        else fail ("TRUNCATED", "empty LZ4 stream", 0)
    | Failed {code, message, byteOffset} => fail (code, message, byteOffset)
    | _ => fail ("TRUNCATED", "truncated LZ4 stream", infOffset inf)

  fun inflaterStats (inf : inflater) : stats =
    {totalIn = !(#totalIn inf),
     totalOut = !(#totalOut inf),
     finished =
       case !(#phase inf) of
         BetweenFrames {frameCount} => frameCount > 0
       | _ => false}

  (* ---- Streaming LZ4 Frame v1.6.4 Encoder ---- *)

  type deflater = {
    opts : encode_options,
    bMax : int,
    headerPending : bool ref,
    pendingBuf : Word8Array.array,
    pendingLen : int ref,
    history : Word8Vector.vector ref,
    contentHash : Xxh32.state ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  fun newDeflater (opts : encode_options) : deflater =
    let
      val bMax = blockSizeBytes (#blockMaxSize opts)
    in
      {opts = opts,
       bMax = bMax,
       headerPending = ref true,
       pendingBuf = Word8Array.array (bMax, 0w0),
       pendingLen = ref 0,
       history = ref (Word8Vector.fromList []),
       contentHash = ref (Xxh32.init 0w0),
       totalIn = ref (IntInf.fromInt 0),
       totalOut = ref (IntInf.fromInt 0),
       finished = ref false}
    end

  fun pushFrameHeader (d : deflater, out : ByteBuf.t) : unit =
    if !(#headerPending d) then
      let
        val () = #headerPending d := false
        val opts = #opts d
        val flg =
          64 +
          (if #blockIndependent opts then 32 else 0) +
          (if #blockChecksum opts then 16 else 0) +
          (if #contentChecksum opts then 4 else 0)
        val bd = blockSizeId (#blockMaxSize opts) * 16
        val desc = Word8Vector.fromList [Word8.fromInt flg, Word8.fromInt bd]
        val hc = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (Xxh32.hash (0w0, desc), 0w8), 0wxFF)))
      in
        ByteBuf.pushU32LE (out, 0wx184D2204);
        ByteBuf.pushBytes (out, desc);
        ByteBuf.pushByte (out, hc)
      end
    else ()

  fun flushBlock (d : deflater, out : ByteBuf.t) : unit =
    let
      val plen = !(#pendingLen d)
    in
      if plen = 0 then ()
      else
        let
          val raw = Word8ArraySlice.vector (Word8ArraySlice.slice (#pendingBuf d, 0, SOME plen))
          val () = #pendingLen d := 0
          val pref = if #blockIndependent (#opts d) then Word8Vector.fromList [] else !(#history d)
          val comp = compressBlockWithPrefix (pref, raw)
          val () =
            if not (#blockIndependent (#opts d)) then
              #history d := updateHistory (!(#history d), raw)
            else ()
          val (payload, sizeWord) =
            if Word8Vector.length comp < plen then
              (comp, Word32.fromInt (Word8Vector.length comp))
            else
              (raw, Word32.orb (0wx80000000, Word32.fromInt plen))
        in
          ByteBuf.pushU32LE (out, sizeWord);
          ByteBuf.pushBytes (out, payload);
          if #blockChecksum (#opts d) then
            ByteBuf.pushU32LE (out, Xxh32.hash (0w0, payload))
          else ()
        end
    end

  fun deflateChunk (d : deflater, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    if !(#finished d) then
      fail ("DEFLATE-FINISHED", "LZ4 deflater already finished", 0)
    else
      let
        val (vec, start, len) = Word8VectorSlice.base sl
        val stop = start + len
        val out = ByteBuf.new 64
        val () = pushFrameHeader (d, out)
        val () =
          if len > 0 then
            (#totalIn d := IntInf.+ (!(#totalIn d), IntInf.fromInt len);
             if #contentChecksum (#opts d) then #contentHash d := Xxh32.updateSlice (!(#contentHash d), sl) else ())
          else ()

        fun feed pos =
          if pos >= stop then ()
          else
            let
              val cur = !(#pendingLen d)
              val room = #bMax d - cur
              val take = Int.min (room, stop - pos)
              val () =
                Word8ArraySlice.copyVec {
                  src = Word8VectorSlice.slice (vec, pos, SOME take),
                  dst = #pendingBuf d,
                  di = cur
                }
              val () = #pendingLen d := cur + take
              val () = if cur + take = #bMax d then flushBlock (d, out) else ()
            in
              feed (pos + take)
            end

        val () = feed start
        val outVec = ByteBuf.toVector out
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length outVec))
      in
        outVec
      end

  fun finishDeflate (d : deflater) : Word8Vector.vector =
    if !(#finished d) then
      fail ("DEFLATE-FINISHED", "LZ4 deflater already finished", 0)
    else
      let
        val () = #finished d := true
        val out = ByteBuf.new 64
        val () = pushFrameHeader (d, out)
        val () = flushBlock (d, out)
        val () = ByteBuf.pushU32LE (out, 0w0) (* EndMark *)
        val () =
          if #contentChecksum (#opts d) then
            ByteBuf.pushU32LE (out, Xxh32.finish (!(#contentHash d)))
          else ()
        val outVec = ByteBuf.toVector out
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length outVec))
      in
        outVec
      end

  fun deflaterStats (d : deflater) : stats =
    {totalIn = !(#totalIn d),
     totalOut = !(#totalOut d),
     finished = !(#finished d)}

  (* ---- One-Shot Convenience ---- *)

  fun compress (opts : encode_options) (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val d = newDeflater opts
      val a = deflateChunk (d, Word8VectorSlice.full data)
      val b = finishDeflate d
    in
      if Word8Vector.length a = 0 then b
      else Word8Vector.concat [a, b]
    end

  fun decompressWith (opts : decode_options) (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val inf = newInflater opts
      val out = ByteBuf.new (Int.min (65536, Int.max (64, Word8Vector.length data * 2)))
      val _ = inflateInto (inf, Word8VectorSlice.full data, fn sl => ByteBuf.pushSlice (out, sl))
      val () = finishInflate inf
    in
      ByteBuf.toVector out
    end

  fun decompress (data : Word8Vector.vector) : Word8Vector.vector =
    decompressWith defaultDecodeOptions data
end
