(* Pure Standard ML XZ File Format v1.1.0 encoder and bounded streaming
   decoder composing `Lzma2`, `Bcj`, `Crc32`, `Crc64`, and `Sha256`.

   Implements: XZ *)
structure Xz :> XZ =
struct
  datatype check =
      CheckNone
    | CheckCrc32
    | CheckCrc64
    | CheckSha256

  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  type encode_options = {
    lzma2 : Lzma2.encode_options,
    filters : Bcj.filter list,
    check : check,
    blockSize : int option
  }

  val defaultEncodeOptions : encode_options = {
    lzma2 = Lzma2.defaultEncodeOptions,
    filters = [],
    check = CheckCrc64,
    blockSize = NONE
  }

  type decode_options = {
    maxOutput : IntInf.int option,
    maxDictSize : int option,
    verifyCheck : bool,
    concatenated : bool
  }

  val defaultDecodeOptions : decode_options = {
    maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput),
    maxDictSize = SOME Lzma.defaultMaxDictSize,
    verifyCheck = true,
    concatenated = true
  }

  fun fail (code : string, msg : string, off : int) =
    raise Deflate.CompressError {code = code, message = msg, byteOffset = off}

  fun checkId CheckNone = 0w0 : Word8.word
    | checkId CheckCrc32 = 0w1
    | checkId CheckCrc64 = 0w4
    | checkId CheckSha256 = 0wx0A

  fun checkSize CheckNone = 0
    | checkSize CheckCrc32 = 4
    | checkSize CheckCrc64 = 8
    | checkSize CheckSha256 = 32

  fun checkFromByte (b : Word8.word, off : int) : check =
    case b of
      0w0 => CheckNone
    | 0w1 => CheckCrc32
    | 0w4 => CheckCrc64
    | 0wx0A => CheckSha256
    | _ => fail ("XZ-UNSUPPORTED", "unsupported XZ check type", off)

  fun isXz (v : Word8Vector.vector) : bool =
    Word8Vector.length v >= 6 andalso
    Word8Vector.sub (v, 0) = 0wxFD andalso
    Word8Vector.sub (v, 1) = 0wx37 andalso
    Word8Vector.sub (v, 2) = 0wx7A andalso
    Word8Vector.sub (v, 3) = 0wx58 andalso
    Word8Vector.sub (v, 4) = 0wx5A andalso
    Word8Vector.sub (v, 5) = 0wx00

  (* ---- VLI (Multibyte Integer) Codec ---- *)

  val maxVli : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w63), IntInf.fromInt 1)

  fun pushVli (buf : ByteBuf.t, n : IntInf.int) : unit =
    let
      val () =
        if IntInf.< (n, 0) orelse IntInf.> (n, maxVli) then
          fail ("XZ-PARAM", "VLI value out of range", 0)
        else ()
      fun go v =
        if IntInf.< (v, IntInf.fromInt 128) then
          ByteBuf.pushByte (buf, Word8.fromInt (IntInf.toInt v))
        else
          let
            val lo = IntInf.toInt (IntInf.andb (v, IntInf.fromInt 127))
          in
            ByteBuf.pushByte (buf, Word8.fromInt (lo + 128));
            go (IntInf.~>> (v, 0w7))
          end
    in
      go n
    end

  fun readVliSlice (v : Word8Vector.vector, start : int, stop : int, baseOff : int) : IntInf.int * int =
    let
      fun go (i, shift, acc) =
        if i >= stop then fail ("TRUNCATED", "truncated XZ VLI integer", baseOff + i)
        else if shift > 56 then fail ("XZ-HEADER", "XZ VLI integer exceeds 9 bytes", baseOff + i)
        else
          let
            val b = Word8.toInt (Word8Vector.sub (v, i))
            val lo = b mod 128
            val cont = b >= 128
          in
            if shift = 56 andalso cont then
              fail ("XZ-HEADER", "XZ VLI integer overflows 63 bits", baseOff + i)
            else
              let
                val acc' = IntInf.orb (acc, IntInf.<< (IntInf.fromInt lo, Word.fromInt shift))
              in
                if cont then go (i + 1, shift + 7, acc')
                else (acc', i + 1)
              end
          end
    in
      go (start, 0, IntInf.fromInt 0)
    end

  val readU32LEArr = Binary.getU32LEArr
  val readU64LEArr = Binary.getU64LEWArr
  val pushU64LE = ByteBuf.pushU64LEW

  (* ---- Running Integrity Check State ---- *)

  datatype check_state =
      CsNone
    | CsCrc32 of Word32.word ref
    | CsCrc64 of Word64.word ref
    | CsSha256 of Sha256.context ref

  fun newCheckState CheckNone = CsNone
    | newCheckState CheckCrc32 = CsCrc32 (ref Crc32.init)
    | newCheckState CheckCrc64 = CsCrc64 (ref Crc64Xz.init)
    | newCheckState CheckSha256 = CsSha256 (ref Sha256.empty)

  fun updateCheckState (cs : check_state, sl : Word8VectorSlice.slice) : unit =
    case cs of
      CsNone => ()
    | CsCrc32 r => r := Crc32.updateSlice (!r, sl)
    | CsCrc64 r => r := Crc64Xz.updateSlice (!r, sl)
    | CsSha256 r => r := Sha256.updateSlice (!r, sl)

  fun finalizeCheckBytes (cs : check_state) : Word8Vector.vector =
    case cs of
      CsNone => Word8Vector.fromList []
    | CsCrc32 r =>
        let val b = ByteBuf.new 4 in ByteBuf.pushU32LE (b, Crc32.finish (!r)); ByteBuf.toVector b end
    | CsCrc64 r =>
        let val b = ByteBuf.new 8 in pushU64LE (b, Crc64Xz.finish (!r)); ByteBuf.toVector b end
    | CsSha256 r => Sha256.finish (!r)

  (* ---- XZ Filter Metadata ---- *)

  fun filterSpecForEncode (f : Bcj.filter) : IntInf.int * Word8Vector.vector =
    case f of
      Bcj.Delta d =>
        if d < 1 orelse d > 256 then
          fail ("XZ-PARAM", "XZ Delta filter distance must be 1..256", 0)
        else (IntInf.fromInt 3, Word8Vector.fromList [Word8.fromInt (d - 1)])
    | Bcj.X86 => (IntInf.fromInt 4, Word8Vector.fromList [])
    | Bcj.PowerPc => (IntInf.fromInt 5, Word8Vector.fromList [])
    | Bcj.Ia64 => (IntInf.fromInt 6, Word8Vector.fromList [])
    | Bcj.Arm => (IntInf.fromInt 7, Word8Vector.fromList [])
    | Bcj.ArmThumb => (IntInf.fromInt 8, Word8Vector.fromList [])
    | Bcj.Sparc => (IntInf.fromInt 9, Word8Vector.fromList [])
    | Bcj.Arm64 => (IntInf.fromInt 10, Word8Vector.fromList [])
    | Bcj.RiscV => (IntInf.fromInt 11, Word8Vector.fromList [])
    | Bcj.Swap2 => fail ("XZ-PARAM", "Swap2 is not a valid XZ filter", 0)
    | Bcj.Swap4 => fail ("XZ-PARAM", "Swap4 is not a valid XZ filter", 0)

  fun bcjAlignment (f : Bcj.filter) : Word32.word =
    case f of
      Bcj.X86 => 0w1
    | Bcj.ArmThumb => 0w2
    | Bcj.RiscV => 0w2
    | Bcj.Arm => 0w4
    | Bcj.PowerPc => 0w4
    | Bcj.Sparc => 0w4
    | Bcj.Arm64 => 0w4
    | Bcj.Ia64 => 0w16
    | _ => 0w1

  fun parsePreFilter (fid : IntInf.int, props : Word8Vector.vector, off : int) : Bcj.filter * Word32.word =
    let
      val plen = Word8Vector.length props
      fun parseBcj (f : Bcj.filter) =
        if plen = 0 then (f, 0w0)
        else if plen = 4 then
          let
            val so = Binary.getU32LE (props, 0)
            val align = bcjAlignment f
          in
            if Word32.mod (so, align) <> 0w0 then
              fail ("XZ-HEADER", "unaligned XZ BCJ filter startOffset", off)
            else (f, so)
          end
        else fail ("XZ-HEADER", "invalid XZ BCJ filter properties length", off)
    in
      case IntInf.toInt fid handle Overflow => ~1 of
        3 =>
          if plen <> 1 then fail ("XZ-HEADER", "invalid XZ Delta properties length", off)
          else (Bcj.Delta (Word8.toInt (Word8Vector.sub (props, 0)) + 1), 0w0)
      | 4 => parseBcj Bcj.X86
      | 5 => parseBcj Bcj.PowerPc
      | 6 => parseBcj Bcj.Ia64
      | 7 => parseBcj Bcj.Arm
      | 8 => parseBcj Bcj.ArmThumb
      | 9 => parseBcj Bcj.Sparc
      | 10 => parseBcj Bcj.Arm64
      | 11 => parseBcj Bcj.RiscV
      | _ => fail ("XZ-UNSUPPORTED", "unsupported XZ filter ID", off)
    end

  (* ---- Streaming XZ Decoder ---- *)

  type block_record = {
    unpaddedSize : IntInf.int,
    uncompressedSize : IntInf.int
  }

  type active_block = {
    headerSize : int,
    expectedCompSize : IntInf.int option,
    expectedUncompSize : IntInf.int option,
    lzma2 : Lzma2.inflater,
    decFilters : Bcj.state list,
    checkState : check_state,
    compBytes : IntInf.int ref,
    uncompBytes : IntInf.int ref
  }

  datatype idx_step =
      IdxNumRecords
    | IdxRecUnpadded of int
    | IdxRecUncomp of int * IntInf.int
    | IdxPad of int
    | IdxCrc

  datatype inf_phase =
      BetweenStreams of {streamCount : int, padBytes : int}
    | StreamHdr
    | NextBlockOrIndex
    | BlockHdr of {totalLen : int}
    | BlockData of active_block
    | BlockPad of {rem : int, unpaddedSize : IntInf.int, uncompSize : IntInf.int, checkState : check_state}
    | BlockCheck of {rem : int, expected : Word8Vector.vector, unpaddedSize : IntInf.int, uncompSize : IntInf.int}
    | IndexState of {
        step : idx_step,
        crc : Word32.word ref,
        idxBytes : int ref,
        vliShift : int ref,
        vliAcc : IntInf.int ref,
        blocks : block_record vector,
        numBlocks : int
      }
    | StreamFooter of {expectedIndexBytes : int}
    | Done

  type inflater = {
    opts : decode_options,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    phase : inf_phase ref,
    streamFlags1 : Word8.word ref,
    streamCheck : check ref,
    streamBlocks : block_record list ref,
    buf : Word8Array.array,
    bufLen : int ref
  }

  fun newInflater (opts : decode_options) : inflater =
    let
      val () =
        case #maxOutput opts of
          SOME m =>
            if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative maxOutput limit", 0) else ()
        | NONE => ()
      val () =
        case #maxDictSize opts of
          SOME m =>
            if m < 0 then fail ("INVALID-LIMIT", "negative maxDictSize limit", 0) else ()
        | NONE => ()
    in
      {opts = opts,
       totalIn = ref (IntInf.fromInt 0),
       totalOut = ref (IntInf.fromInt 0),
       phase = ref StreamHdr,
       streamFlags1 = ref 0w0,
       streamCheck = ref CheckNone,
       streamBlocks = ref [],
       buf = Word8Array.array (1024, 0w0),
       bufLen = ref 0}
    end

  fun infOffset (inf : inflater) : int =
    IntInf.toInt (!(#totalIn inf)) handle Overflow => 0

  fun parseBlockHeader (inf : inflater, hdrVec : Word8Vector.vector) : active_block =
    let
      val hLen = Word8Vector.length hdrVec
      val off = infOffset inf - hLen
      val storedCrc = Binary.getU32LE (hdrVec, hLen - 4)
      val actualCrc = Crc32.computeSlice (Word8VectorSlice.slice (hdrVec, 0, SOME (hLen - 4)))
      val () =
        if actualCrc <> storedCrc then
          fail ("XZ-HEADER", "XZ Block Header CRC-32 mismatch", off)
        else ()
      val flags = Word8.toInt (Word8Vector.sub (hdrVec, 1))
      val () =
        if (flags div 4) mod 16 <> 0 then
          fail ("XZ-HEADER", "reserved XZ Block Header flags set", off + 1)
        else ()
      val numFilters = (flags mod 4) + 1
      val hasComp = ((flags div 64) mod 2) = 1
      val hasUncomp = (flags div 128) = 1
      val bodyEnd = hLen - 4
      val (expComp, pos1) =
        if hasComp then
          let
            val (v, p) = readVliSlice (hdrVec, 2, bodyEnd, off)
            val cSz = checkSize (!(#streamCheck inf))
            val pad4 = IntInf.mod (IntInf.- (IntInf.fromInt 4, IntInf.mod (v, IntInf.fromInt 4)), IntInf.fromInt 4)
            val blockTotal = IntInf.+ (IntInf.+ (IntInf.+ (IntInf.fromInt hLen, v), pad4), IntInf.fromInt cSz)
          in
            if IntInf.<= (v, IntInf.fromInt 0) orelse IntInf.> (blockTotal, maxVli) then
              fail ("XZ-HEADER", "invalid compressed size in XZ Block Header", off + 2)
            else (SOME v, p)
          end
        else (NONE, 2)
      val (expUncomp, pos2) =
        if hasUncomp then
          let val (v, p) = readVliSlice (hdrVec, pos1, bodyEnd, off)
          in (SOME v, p) end
        else (NONE, pos1)

      fun readFilters (k, p, acc) =
        if k >= numFilters then (List.rev acc, p)
        else
          let
            val (fid, p1) = readVliSlice (hdrVec, p, bodyEnd, off)
            val (psizeInf, p2) = readVliSlice (hdrVec, p1, bodyEnd, off)
            val () =
              if IntInf.> (psizeInf, IntInf.fromInt (bodyEnd - p2)) then
                fail ("XZ-HEADER", "XZ filter properties exceed Block Header", off + p2)
              else ()
            val psize = IntInf.toInt psizeInf
            val pvec = Word8VectorSlice.vector (Word8VectorSlice.slice (hdrVec, p2, SOME psize))
          in
            readFilters (k + 1, p2 + psize, (fid, pvec) :: acc)
          end

      val (filters, pos3) = readFilters (0, pos2, [])

      fun checkZeroPad i =
        if i >= bodyEnd then ()
        else if Word8Vector.sub (hdrVec, i) <> 0w0 then
          fail ("XZ-HEADER", "non-zero padding in XZ Block Header", off + i)
        else checkZeroPad (i + 1)
      val () = checkZeroPad pos3

      (* Final filter MUST be LZMA2 (ID 0x21, 1-byte dictProp); all earlier filters are pre-filters. *)
      fun splitLast [] = fail ("XZ-HEADER", "empty XZ filter list", off)
        | splitLast [x] = ([], x)
        | splitLast (x :: xs) =
            let val (init, last) = splitLast xs in (x :: init, last) end
      val (preRaw, (lastId, lastProps)) = splitLast filters
      val () =
        if lastId <> IntInf.fromInt 33 orelse Word8Vector.length lastProps <> 1 then
          fail ("XZ-UNSUPPORTED", "last XZ block filter must be LZMA2 (0x21)", off)
        else ()
      val dictProp = Word8Vector.sub (lastProps, 0)
      val preFilters =
        List.map (fn (fid, pv) => parsePreFilter (fid, pv, off)) preRaw
      (* Decode applies filters in reverse order (innermost to outermost). *)
      val decFilters =
        List.map Bcj.newDecoder (List.rev preFilters)

      val remLimit =
        case #maxOutput (#opts inf) of
          NONE => NONE
        | SOME m => SOME (IntInf.- (m, !(#totalOut inf)))
      val () =
        case (expUncomp, remLimit) of
          (SOME u, SOME rem) =>
            if IntInf.> (u, rem) then
              fail ("OUTPUT-LIMIT", "XZ Block declared uncompressed size exceeds maxOutput limit", off)
            else ()
        | _ => ()
      val lzma2Inf =
        Lzma2.newInflater {
          dictProp = dictProp,
          maxOutput = remLimit,
          maxDictSize = #maxDictSize (#opts inf)
        }
    in
      {headerSize = hLen,
       expectedCompSize = expComp,
       expectedUncompSize = expUncomp,
       lzma2 = lzma2Inf,
       decFilters = decFilters,
       checkState = newCheckState (!(#streamCheck inf)),
       compBytes = ref (IntInf.fromInt 0),
       uncompBytes = ref (IntInf.fromInt 0)}
    end

  fun applyFilterChain (filters : Bcj.state list, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    case filters of
      [] => Word8VectorSlice.vector sl
    | f :: rest =>
        let
          fun go ([], cur) = cur
            | go (st :: more, cur) =
                if Word8Vector.length cur = 0 then cur
                else go (more, Bcj.processChunk (st, Word8VectorSlice.full cur))
        in
          go (rest, Bcj.processChunk (f, sl))
        end

  fun finishFilterChain (filters : Bcj.state list) : Word8Vector.vector =
    case filters of
      [] => Word8Vector.fromList []
    | _ =>
        let
          (* Flush each filter and push its tail through all subsequent filters. *)
          fun pushThrough ([], v) = v
            | pushThrough (st :: more, v) =
                if Word8Vector.length v = 0 then v
                else pushThrough (more, Bcj.processChunk (st, Word8VectorSlice.full v))
          fun flushAll ([], acc) = Word8Vector.concat (List.rev acc)
            | flushAll (st :: more, acc) =
                let
                  val tail = Bcj.finish st
                  val pushed = pushThrough (more, tail)
                  val acc' = if Word8Vector.length pushed > 0 then pushed :: acc else acc
                in
                  flushAll (more, acc')
                end
        in
          flushAll (filters, [])
        end

  fun inflateInto (inf : inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit)
      : {consumed : int, finished : bool} =
    let
      val (vec, start, len) = Word8VectorSlice.base sl
      val stop = start + len

      fun emitDecoded (blk : active_block, outSl : Word8VectorSlice.slice) : unit =
        let
          val n = Word8VectorSlice.length outSl
        in
          if n > 0 then
            let
              val nextOut = IntInf.+ (!(#totalOut inf), IntInf.fromInt n)
              val () =
                case #maxOutput (#opts inf) of
                  SOME m =>
                    if IntInf.> (nextOut, m) then
                      fail ("OUTPUT-LIMIT", "XZ output exceeds maxOutput limit", infOffset inf)
                    else ()
                | NONE => ()
              val nextBlkOut = IntInf.+ (!(#uncompBytes blk), IntInf.fromInt n)
              val () =
                case #expectedUncompSize blk of
                  SOME exp =>
                    if IntInf.> (nextBlkOut, exp) then
                      fail ("XZ-BLOCK", "XZ Block output exceeds declared uncompressed size", infOffset inf)
                    else ()
                | NONE => ()
            in
              #totalOut inf := nextOut;
              #uncompBytes blk := nextBlkOut;
              updateCheckState (#checkState blk, outSl);
              emit outSl
            end
          else ()
        end

      fun startIndex () =
        let
          val blks = Vector.fromList (List.rev (!(#streamBlocks inf)))
        in
          #phase inf := IndexState {
            step = IdxNumRecords,
            crc = ref (Crc32.updateByte (Crc32.init, 0w0)),
            idxBytes = ref 1,
            vliShift = ref 0,
            vliAcc = ref (IntInf.fromInt 0),
            blocks = blks,
            numBlocks = Vector.length blks
          }
        end

      fun finishBlockCheck (unpaddedSize, uncompSize) =
        (#streamBlocks inf := {unpaddedSize = unpaddedSize, uncompressedSize = uncompSize} :: !(#streamBlocks inf);
         #phase inf := NextBlockOrIndex)

      fun enterCheckOrNext (unpaddedSize, uncompSize, cs) =
        let
          val cSz = checkSize (!(#streamCheck inf))
        in
          if cSz = 0 then finishBlockCheck (unpaddedSize, uncompSize)
          else
            (#bufLen inf := 0;
             #phase inf := BlockCheck {
               rem = cSz,
               expected = finalizeCheckBytes cs,
               unpaddedSize = unpaddedSize,
               uncompSize = uncompSize
             })
        end

      fun step i =
        if i >= stop then i
        else
          case !(#phase inf) of
            Done => i
          | BetweenStreams {streamCount, padBytes} =>
              let val b = Word8Vector.sub (vec, i)
              in
                if b = 0w0 then
                  (#totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1);
                   #phase inf := BetweenStreams {streamCount = streamCount, padBytes = (padBytes + 1) mod 4};
                   step (i + 1))
                else if padBytes <> 0 then
                  fail ("XZ-HEADER", "XZ stream padding is not a multiple of 4 bytes", infOffset inf)
                else
                  (#bufLen inf := 0;
                   #streamBlocks inf := [];
                   #phase inf := StreamHdr;
                   step i)
              end
          | StreamHdr =>
              let
                val b = Word8Vector.sub (vec, i)
                val bl = !(#bufLen inf)
                val () = Word8Array.update (#buf inf, bl, b)
                val () = #bufLen inf := bl + 1
                val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
              in
                if bl + 1 = 12 then
                  let
                    val buf = #buf inf
                    val off = infOffset inf - 12
                    val okMagic =
                      Word8Array.sub (buf, 0) = 0wxFD andalso
                      Word8Array.sub (buf, 1) = 0wx37 andalso
                      Word8Array.sub (buf, 2) = 0wx7A andalso
                      Word8Array.sub (buf, 3) = 0wx58 andalso
                      Word8Array.sub (buf, 4) = 0wx5A andalso
                      Word8Array.sub (buf, 5) = 0wx00
                    val () = if okMagic then () else fail ("XZ-MAGIC", "invalid XZ stream magic", off)
                    val f0 = Word8Array.sub (buf, 6)
                    val f1 = Word8Array.sub (buf, 7)
                    val () =
                      if f0 <> 0w0 orelse Word8.toInt f1 >= 16 then
                        fail ("XZ-HEADER", "invalid XZ stream flags", off + 6)
                      else ()
                    val flagsVec = Word8Vector.fromList [f0, f1]
                    val storedCrc = readU32LEArr (buf, 8)
                    val actualCrc = Crc32.compute flagsVec
                    val () =
                      if actualCrc <> storedCrc then
                        fail ("XZ-HEADER", "XZ stream header CRC-32 mismatch", off + 8)
                      else ()
                    val chk = checkFromByte (f1, off + 7)
                  in
                    #streamFlags1 inf := f1;
                    #streamCheck inf := chk;
                    #streamBlocks inf := [];
                    #phase inf := NextBlockOrIndex;
                    step (i + 1)
                  end
                else step (i + 1)
              end
          | NextBlockOrIndex =>
              let
                val b0 = Word8Vector.sub (vec, i)
                val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
              in
                if b0 = 0w0 then
                  (startIndex (); step (i + 1))
                else
                  let
                    val totalLen = (Word8.toInt b0 + 1) * 4
                  in
                    Word8Array.update (#buf inf, 0, b0);
                    #bufLen inf := 1;
                    #phase inf := BlockHdr {totalLen = totalLen};
                    step (i + 1)
                  end
              end
          | BlockHdr {totalLen} =>
              let
                val b = Word8Vector.sub (vec, i)
                val bl = !(#bufLen inf)
                val () = Word8Array.update (#buf inf, bl, b)
                val () = #bufLen inf := bl + 1
                val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
              in
                if bl + 1 = totalLen then
                  let
                    val hdrVec = Word8Vector.tabulate (totalLen, fn k => Word8Array.sub (#buf inf, k))
                    val blk = parseBlockHeader (inf, hdrVec)
                  in
                    #phase inf := BlockData blk;
                    step (i + 1)
                  end
                else step (i + 1)
              end
          | BlockData blk =>
              let
                val feedLen =
                  case #expectedCompSize blk of
                    NONE => stop - i
                  | SOME exp =>
                      let val remC = IntInf.- (exp, !(#compBytes blk))
                      in
                        if IntInf.< (remC, 0) then 0
                        else IntInf.toInt (IntInf.min (IntInf.fromInt (stop - i), IntInf.+ (remC, IntInf.fromInt 1)))
                      end
                val remSl = Word8VectorSlice.slice (vec, i, SOME feedLen)
                val {consumed, finished} =
                  Lzma2.inflateInto (#lzma2 blk, remSl, fn rawSl =>
                    if null (#decFilters blk) then
                      emitDecoded (blk, rawSl)
                    else
                      let val filtered = applyFilterChain (#decFilters blk, rawSl)
                      in
                        if Word8Vector.length filtered > 0 then
                          emitDecoded (blk, Word8VectorSlice.full filtered)
                        else ()
                      end)
                val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt consumed)
                val () = #compBytes blk := IntInf.+ (!(#compBytes blk), IntInf.fromInt consumed)
                val () =
                  case #expectedCompSize blk of
                    SOME exp =>
                      if IntInf.> (!(#compBytes blk), exp) then
                        fail ("XZ-BLOCK", "XZ Block compressed size exceeded", infOffset inf)
                      else ()
                  | NONE => ()
              in
                if finished then
                  let
                    val () = Lzma2.finishInflate (#lzma2 blk)
                    val tail = finishFilterChain (#decFilters blk)
                    val () =
                      if Word8Vector.length tail > 0 then
                        emitDecoded (blk, Word8VectorSlice.full tail)
                      else ()
                    val cBytes = !(#compBytes blk)
                    val uBytes = !(#uncompBytes blk)
                    val () =
                      case #expectedCompSize blk of
                        NONE => ()
                      | SOME exp =>
                          if cBytes <> exp then
                            fail ("XZ-BLOCK", "XZ Block compressed size mismatch", infOffset inf)
                          else ()
                    val () =
                      case #expectedUncompSize blk of
                        NONE => ()
                      | SOME exp =>
                          if uBytes <> exp then
                            fail ("XZ-BLOCK", "XZ Block uncompressed size mismatch", infOffset inf)
                          else ()
                    val padRem = IntInf.toInt (IntInf.mod (IntInf.- (IntInf.fromInt 4, IntInf.mod (cBytes, IntInf.fromInt 4)), IntInf.fromInt 4))
                    val cSz = checkSize (!(#streamCheck inf))
                    val unpaddedSize =
                      IntInf.+ (IntInf.+ (IntInf.fromInt (#headerSize blk), cBytes), IntInf.fromInt cSz)
                  in
                    if padRem > 0 then
                      #phase inf := BlockPad {
                        rem = padRem,
                        unpaddedSize = unpaddedSize,
                        uncompSize = uBytes,
                        checkState = #checkState blk
                      }
                    else
                      enterCheckOrNext (unpaddedSize, uBytes, #checkState blk);
                    step (i + consumed)
                  end
                else if consumed = 0 then i
                else step (i + consumed)
              end
          | BlockPad {rem, unpaddedSize, uncompSize, checkState} =>
              let
                val b = Word8Vector.sub (vec, i)
                val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
                val () =
                  if b <> 0w0 then fail ("XZ-BLOCK", "non-zero XZ Block Padding byte", infOffset inf - 1)
                  else ()
              in
                if rem = 1 then
                  (enterCheckOrNext (unpaddedSize, uncompSize, checkState); step (i + 1))
                else
                  (#phase inf := BlockPad {
                     rem = rem - 1,
                     unpaddedSize = unpaddedSize,
                     uncompSize = uncompSize,
                     checkState = checkState
                   };
                   step (i + 1))
              end
          | BlockCheck {rem, expected, unpaddedSize, uncompSize} =>
              let
                val b = Word8Vector.sub (vec, i)
                val bl = !(#bufLen inf)
                val () = Word8Array.update (#buf inf, bl, b)
                val () = #bufLen inf := bl + 1
                val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
              in
                if bl + 1 = rem then
                  let
                    val () =
                      if #verifyCheck (#opts inf) then
                        let
                          val got = Word8Vector.tabulate (rem, fn k => Word8Array.sub (#buf inf, k))
                        in
                          if got <> expected then
                            fail ("XZ-CHECK", "XZ Block integrity check mismatch", infOffset inf - rem)
                          else ()
                        end
                      else ()
                  in
                    finishBlockCheck (unpaddedSize, uncompSize);
                    step (i + 1)
                  end
                else step (i + 1)
              end
          | IndexState st =>
              let
                val b = Word8Vector.sub (vec, i)
                val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
                fun feedVli () =
                  let
                    val sh = !(#vliShift st)
                    val bi = Word8.toInt b
                    val lo = bi mod 128
                    val cont = bi >= 128
                    val () = #crc st := Crc32.updateByte (!(#crc st), b)
                    val () = #idxBytes st := !(#idxBytes st) + 1
                    val () =
                      if sh > 56 orelse (sh = 56 andalso cont) then
                        fail ("XZ-INDEX", "XZ Index VLI overflow", infOffset inf - 1)
                      else ()
                    val acc' = IntInf.orb (!(#vliAcc st), IntInf.<< (IntInf.fromInt lo, Word.fromInt sh))
                  in
                    if cont then
                      (#vliShift st := sh + 7; #vliAcc st := acc'; NONE)
                    else
                      (#vliShift st := 0; #vliAcc st := IntInf.fromInt 0; SOME acc')
                  end
                fun enterPadOrCrc () =
                  let
                    val pad = (4 - (!(#idxBytes st) mod 4)) mod 4
                  in
                    if pad > 0 then
                      #phase inf := IndexState {
                        step = IdxPad pad, crc = #crc st, idxBytes = #idxBytes st,
                        vliShift = #vliShift st, vliAcc = #vliAcc st,
                        blocks = #blocks st, numBlocks = #numBlocks st
                      }
                    else
                      (#bufLen inf := 0;
                       #phase inf := IndexState {
                         step = IdxCrc, crc = #crc st, idxBytes = #idxBytes st,
                         vliShift = #vliShift st, vliAcc = #vliAcc st,
                         blocks = #blocks st, numBlocks = #numBlocks st
                       })
                  end
              in
                case #step st of
                  IdxNumRecords =>
                    (case feedVli () of
                       NONE => step (i + 1)
                     | SOME nRec =>
                         if nRec <> IntInf.fromInt (#numBlocks st) then
                           fail ("XZ-INDEX", "XZ Index record count does not match decoded blocks", infOffset inf - 1)
                         else if #numBlocks st = 0 then
                           (enterPadOrCrc (); step (i + 1))
                         else
                           (#phase inf := IndexState {
                              step = IdxRecUnpadded 0, crc = #crc st, idxBytes = #idxBytes st,
                              vliShift = #vliShift st, vliAcc = #vliAcc st,
                              blocks = #blocks st, numBlocks = #numBlocks st
                            };
                            step (i + 1)))
                | IdxRecUnpadded idx =>
                    (case feedVli () of
                       NONE => step (i + 1)
                     | SOME unpad =>
                         (#phase inf := IndexState {
                            step = IdxRecUncomp (idx, unpad), crc = #crc st, idxBytes = #idxBytes st,
                            vliShift = #vliShift st, vliAcc = #vliAcc st,
                            blocks = #blocks st, numBlocks = #numBlocks st
                          };
                          step (i + 1)))
                | IdxRecUncomp (idx, unpad) =>
                    (case feedVli () of
                       NONE => step (i + 1)
                     | SOME uncomp =>
                         let
                           val recd = Vector.sub (#blocks st, idx)
                           val () =
                             if unpad <> #unpaddedSize recd orelse uncomp <> #uncompressedSize recd then
                               fail ("XZ-INDEX", "XZ Index block sizes do not match decoded block", infOffset inf - 1)
                             else ()
                         in
                           if idx + 1 < #numBlocks st then
                             (#phase inf := IndexState {
                                step = IdxRecUnpadded (idx + 1), crc = #crc st, idxBytes = #idxBytes st,
                                vliShift = #vliShift st, vliAcc = #vliAcc st,
                                blocks = #blocks st, numBlocks = #numBlocks st
                              };
                              step (i + 1))
                           else
                             (enterPadOrCrc (); step (i + 1))
                         end)
                | IdxPad rem =>
                    let
                      val () =
                        if b <> 0w0 then fail ("XZ-INDEX", "non-zero XZ Index padding byte", infOffset inf - 1)
                        else ()
                      val () = #crc st := Crc32.updateByte (!(#crc st), b)
                      val () = #idxBytes st := !(#idxBytes st) + 1
                    in
                      if rem = 1 then
                        (#bufLen inf := 0;
                         #phase inf := IndexState {
                           step = IdxCrc, crc = #crc st, idxBytes = #idxBytes st,
                           vliShift = #vliShift st, vliAcc = #vliAcc st,
                           blocks = #blocks st, numBlocks = #numBlocks st
                         };
                         step (i + 1))
                      else
                        (#phase inf := IndexState {
                           step = IdxPad (rem - 1), crc = #crc st, idxBytes = #idxBytes st,
                           vliShift = #vliShift st, vliAcc = #vliAcc st,
                           blocks = #blocks st, numBlocks = #numBlocks st
                         };
                         step (i + 1))
                    end
                | IdxCrc =>
                    let
                      val bl = !(#bufLen inf)
                      val () = Word8Array.update (#buf inf, bl, b)
                      val () = #bufLen inf := bl + 1
                      val () = #idxBytes st := !(#idxBytes st) + 1
                    in
                      if bl + 1 = 4 then
                        let
                          val storedCrc = readU32LEArr (#buf inf, 0)
                          val actualCrc = Crc32.finish (!(#crc st))
                          val () =
                            if actualCrc <> storedCrc then
                              fail ("XZ-INDEX", "XZ Index CRC-32 mismatch", infOffset inf - 4)
                            else ()
                        in
                          #bufLen inf := 0;
                          #phase inf := StreamFooter {expectedIndexBytes = !(#idxBytes st)};
                          step (i + 1)
                        end
                      else step (i + 1)
                    end
              end
          | StreamFooter {expectedIndexBytes} =>
              let
                val b = Word8Vector.sub (vec, i)
                val bl = !(#bufLen inf)
                val () = Word8Array.update (#buf inf, bl, b)
                val () = #bufLen inf := bl + 1
                val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
              in
                if bl + 1 = 12 then
                  let
                    val buf = #buf inf
                    val off = infOffset inf - 12
                    val storedCrc = readU32LEArr (buf, 0)
                    val checkedSlice = Word8ArraySlice.slice (buf, 4, SOME 6)
                    val actualCrc = Crc32.finish (Crc32.updateArraySlice (Crc32.init, checkedSlice))
                    val () =
                      if actualCrc <> storedCrc then
                        fail ("XZ-FOOTER", "XZ Stream Footer CRC-32 mismatch", off)
                      else ()
                    val bwd = readU32LEArr (buf, 4)
                    val realIdxSize = IntInf.* (IntInf.+ (Word32.toLargeInt bwd, IntInf.fromInt 1), IntInf.fromInt 4)
                    val () =
                      if realIdxSize <> IntInf.fromInt expectedIndexBytes then
                        fail ("XZ-FOOTER", "XZ Stream Footer BackwardSize mismatch", off + 4)
                      else ()
                    val f0 = Word8Array.sub (buf, 8)
                    val f1 = Word8Array.sub (buf, 9)
                    val () =
                      if f0 <> 0w0 orelse f1 <> !(#streamFlags1 inf) then
                        fail ("XZ-FOOTER", "XZ Stream Footer flags mismatch", off + 8)
                      else ()
                    val m0 = Word8Array.sub (buf, 10)
                    val m1 = Word8Array.sub (buf, 11)
                    val () =
                      if m0 <> 0wx59 orelse m1 <> 0wx5A then
                        fail ("XZ-FOOTER", "invalid XZ Stream Footer magic", off + 10)
                      else ()
                  in
                    if #concatenated (#opts inf) then
                      (#phase inf := BetweenStreams {streamCount = 1, padBytes = 0};
                       step (i + 1))
                    else
                      (#phase inf := Done; i + 1)
                  end
                else step (i + 1)
              end

      val endPos = step start
      val done =
        case !(#phase inf) of
          Done => true
        | BetweenStreams {padBytes = 0, ...} => true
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
      Done => ()
    | BetweenStreams {padBytes = 0, ...} => ()
    | BetweenStreams _ => fail ("XZ-HEADER", "XZ stream padding is not a multiple of 4 bytes", infOffset inf)
    | _ => fail ("TRUNCATED", "truncated XZ stream", infOffset inf)

  fun inflaterStats (inf : inflater) : stats =
    {totalIn = !(#totalIn inf),
     totalOut = !(#totalOut inf),
     finished =
       case !(#phase inf) of
         Done => true
       | BetweenStreams {padBytes = 0, ...} => true
       | _ => false}

  (* ---- Streaming XZ Encoder ---- *)

  type enc_block = {
    headerSize : int,
    encFilters : Bcj.state list,
    lzma2 : Lzma2.deflater,
    checkState : check_state,
    compBytes : IntInf.int ref,
    uncompBytes : IntInf.int ref
  }

  type deflater = {
    opts : encode_options,
    streamHeaderPending : bool ref,
    activeBlock : enc_block option ref,
    completedBlocks : block_record list ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  fun validateEncodeOptions (opts : encode_options) : unit =
    let
      val nf = List.length (#filters opts)
      val () =
        if nf > 3 then fail ("XZ-PARAM", "XZ supports at most 3 pre-filters before LZMA2", 0)
        else ()
      val () = List.app (ignore o filterSpecForEncode) (#filters opts)
      val () =
        case #blockSize opts of
          NONE => ()
        | SOME bs => if bs <= 0 then fail ("XZ-PARAM", "XZ blockSize must be positive", 0) else ()
      val p = #props (#lzma2 opts)
      val _ = LzmaCore.validateEncodeProps p
      val () =
        if #lc p + #lp p > 4 then
          fail ("LZMA-PARAM", "XZ LZMA2 filter requires lc + lp <= 4", 0)
        else ()
    in
      ()
    end

  fun makeStreamHeader (chk : check) : Word8Vector.vector =
    let
      val flags = Word8Vector.fromList [0w0, checkId chk]
      val crc = Crc32.compute flags
      val buf = ByteBuf.new 12
    in
      ByteBuf.pushByte (buf, 0wxFD);
      ByteBuf.pushByte (buf, 0wx37);
      ByteBuf.pushByte (buf, 0wx7A);
      ByteBuf.pushByte (buf, 0wx58);
      ByteBuf.pushByte (buf, 0wx5A);
      ByteBuf.pushByte (buf, 0wx00);
      ByteBuf.pushBytes (buf, flags);
      ByteBuf.pushU32LE (buf, crc);
      ByteBuf.toVector buf
    end

  fun makeBlockHeader (filters : Bcj.filter list, dictProp : Word8.word) : Word8Vector.vector =
    let
      val body = ByteBuf.new 64
      val numFilters = List.length filters + 1
      val () = ByteBuf.pushByte (body, 0w0) (* placeholder for encoded header size *)
      val () = ByteBuf.pushByte (body, Word8.fromInt (numFilters - 1))
      val () =
        List.app (fn f =>
          let val (fid, pvec) = filterSpecForEncode f
          in
            pushVli (body, fid);
            pushVli (body, IntInf.fromInt (Word8Vector.length pvec));
            ByteBuf.pushBytes (body, pvec)
          end) filters
      val () = pushVli (body, IntInf.fromInt 33) (* LZMA2 = 0x21 *)
      val () = pushVli (body, IntInf.fromInt 1)
      val () = ByteBuf.pushByte (body, dictProp)
      val rawLen = ByteBuf.length body
      val totalLen = ((rawLen + 4 + 3) div 4) * 4
      val padLen = totalLen - 4 - rawLen
      val () = ByteBuf.pushZeros (body, padLen)
      val () = ByteBuf.update (body, 0, Word8.fromInt ((totalLen div 4) - 1))
      val prefixVec = ByteBuf.toVector body
      val crc = Crc32.compute prefixVec
      val full = ByteBuf.new totalLen
    in
      ByteBuf.pushBytes (full, prefixVec);
      ByteBuf.pushU32LE (full, crc);
      ByteBuf.toVector full
    end

  fun newDeflater (opts : encode_options) : deflater =
    (validateEncodeOptions opts;
     {opts = opts,
      streamHeaderPending = ref true,
      activeBlock = ref NONE,
      completedBlocks = ref [],
      totalIn = ref (IntInf.fromInt 0),
      totalOut = ref (IntInf.fromInt 0),
      finished = ref false})

  fun openBlock (d : deflater, out : ByteBuf.t) : enc_block =
    let
      val (lzDef, dictProp) = Lzma2.newDeflater (#lzma2 (#opts d))
      val hdrVec = makeBlockHeader (#filters (#opts d), dictProp)
      val () = ByteBuf.pushBytes (out, hdrVec)
      val encFilters = List.map (fn f => Bcj.newEncoder (f, 0w0)) (#filters (#opts d))
      val blk : enc_block = {
        headerSize = Word8Vector.length hdrVec,
        encFilters = encFilters,
        lzma2 = lzDef,
        checkState = newCheckState (#check (#opts d)),
        compBytes = ref (IntInf.fromInt 0),
        uncompBytes = ref (IntInf.fromInt 0)
      }
    in
      #activeBlock d := SOME blk;
      blk
    end

  fun closeActiveBlock (d : deflater, out : ByteBuf.t) : unit =
    case !(#activeBlock d) of
      NONE => ()
    | SOME blk =>
        let
          val () = #activeBlock d := NONE
          val tailRaw = finishFilterChain (#encFilters blk)
          val c1 =
            if Word8Vector.length tailRaw > 0 then
              Lzma2.deflateChunk (#lzma2 blk, Word8VectorSlice.full tailRaw)
            else Word8Vector.fromList []
          val c2 = Lzma2.finishDeflate (#lzma2 blk)
          val () =
            if Word8Vector.length c1 > 0 then
              (ByteBuf.pushBytes (out, c1);
               #compBytes blk := IntInf.+ (!(#compBytes blk), IntInf.fromInt (Word8Vector.length c1)))
            else ()
          val () =
            if Word8Vector.length c2 > 0 then
              (ByteBuf.pushBytes (out, c2);
               #compBytes blk := IntInf.+ (!(#compBytes blk), IntInf.fromInt (Word8Vector.length c2)))
            else ()
          val cBytes = !(#compBytes blk)
          val padLen = IntInf.toInt (IntInf.mod (IntInf.- (IntInf.fromInt 4, IntInf.mod (cBytes, IntInf.fromInt 4)), IntInf.fromInt 4))
          val () = ByteBuf.pushZeros (out, padLen)
          val chkBytes = finalizeCheckBytes (#checkState blk)
          val () = ByteBuf.pushBytes (out, chkBytes)
          val unpaddedSize =
            IntInf.+ (IntInf.+ (IntInf.fromInt (#headerSize blk), cBytes),
                      IntInf.fromInt (Word8Vector.length chkBytes))
        in
          #completedBlocks d :=
            {unpaddedSize = unpaddedSize, uncompressedSize = !(#uncompBytes blk)} :: !(#completedBlocks d)
        end

  fun ensureStreamHeader (d : deflater, out : ByteBuf.t) : unit =
    if !(#streamHeaderPending d) then
      (#streamHeaderPending d := false;
       ByteBuf.pushBytes (out, makeStreamHeader (#check (#opts d))))
    else ()

  fun deflateChunk (d : deflater, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    if !(#finished d) then
      fail ("DEFLATE-FINISHED", "XZ deflater already finished", 0)
    else
      let
        val (vec, start, len) = Word8VectorSlice.base sl
        val stop = start + len
        val out = ByteBuf.new 64
        val () = ensureStreamHeader (d, out)

        fun feed pos =
          if pos >= stop then ()
          else
            let
              val blk =
                case !(#activeBlock d) of
                  SOME b => b
                | NONE => openBlock (d, out)
              val maxTake =
                case #blockSize (#opts d) of
                  NONE => stop - pos
                | SOME bs =>
                    let val remInBlk = bs - IntInf.toInt (!(#uncompBytes blk))
                    in if remInBlk <= 0 then 0 else Int.min (stop - pos, remInBlk) end
            in
              if maxTake = 0 then
                (closeActiveBlock (d, out); feed pos)
              else
                let
                  val chunkSl = Word8VectorSlice.slice (vec, pos, SOME maxTake)
                  val () = updateCheckState (#checkState blk, chunkSl)
                  val () = #uncompBytes blk := IntInf.+ (!(#uncompBytes blk), IntInf.fromInt maxTake)
                  val () = #totalIn d := IntInf.+ (!(#totalIn d), IntInf.fromInt maxTake)
                  val filteredSl =
                    if null (#encFilters blk) then chunkSl
                    else Word8VectorSlice.full (applyFilterChain (#encFilters blk, chunkSl))
                  val comp =
                    if Word8VectorSlice.length filteredSl > 0 then
                      Lzma2.deflateChunk (#lzma2 blk, filteredSl)
                    else Word8Vector.fromList []
                  val () =
                    if Word8Vector.length comp > 0 then
                      (ByteBuf.pushBytes (out, comp);
                       #compBytes blk := IntInf.+ (!(#compBytes blk), IntInf.fromInt (Word8Vector.length comp)))
                    else ()
                in
                  case #blockSize (#opts d) of
                    SOME bs =>
                      if IntInf.>= (!(#uncompBytes blk), IntInf.fromInt bs) then
                        closeActiveBlock (d, out)
                      else ()
                  | NONE => ();
                  feed (pos + maxTake)
                end
            end

        val () = feed start
        val outVec = ByteBuf.toVector out
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length outVec))
      in
        outVec
      end

  fun finishDeflate (d : deflater) : Word8Vector.vector =
    if !(#finished d) then
      fail ("DEFLATE-FINISHED", "XZ deflater already finished", 0)
    else
      let
        val () = #finished d := true
        val out = ByteBuf.new 128
        val () = ensureStreamHeader (d, out)
        val () = closeActiveBlock (d, out)

        (* Index *)
        val blks = List.rev (!(#completedBlocks d))
        val idxBody = ByteBuf.new 64
        val () = ByteBuf.pushByte (idxBody, 0w0)
        val () = pushVli (idxBody, IntInf.fromInt (List.length blks))
        val () =
          List.app (fn {unpaddedSize, uncompressedSize} =>
            (pushVli (idxBody, unpaddedSize);
             pushVli (idxBody, uncompressedSize))) blks
        val padLen = (4 - (ByteBuf.length idxBody mod 4)) mod 4
        val () = ByteBuf.pushZeros (idxBody, padLen)
        val idxPrefix = ByteBuf.toVector idxBody
        val idxCrc = Crc32.compute idxPrefix
        val idxTotalBytes = Word8Vector.length idxPrefix + 4
        val () = ByteBuf.pushBytes (out, idxPrefix)
        val () = ByteBuf.pushU32LE (out, idxCrc)

        (* Stream Footer *)
        val ftrInner = ByteBuf.new 6
        val bwdSize = Word32.fromInt ((idxTotalBytes div 4) - 1)
        val () = ByteBuf.pushU32LE (ftrInner, bwdSize)
        val () = ByteBuf.pushByte (ftrInner, 0w0)
        val () = ByteBuf.pushByte (ftrInner, checkId (#check (#opts d)))
        val ftrInnerVec = ByteBuf.toVector ftrInner
        val ftrCrc = Crc32.compute ftrInnerVec
        val () = ByteBuf.pushU32LE (out, ftrCrc)
        val () = ByteBuf.pushBytes (out, ftrInnerVec)
        val () = ByteBuf.pushByte (out, 0wx59) (* 'Y' *)
        val () = ByteBuf.pushByte (out, 0wx5A) (* 'Z' *)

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
      val {consumed, ...} = inflateInto (inf, Word8VectorSlice.full data, fn sl => ByteBuf.pushSlice (out, sl))
      val () = finishInflate inf
      val () =
        if #concatenated opts andalso consumed <> Word8Vector.length data then
          fail ("XZ-HEADER", "unexpected trailing bytes after XZ stream", consumed)
        else ()
    in
      ByteBuf.toVector out
    end

  fun decompress (data : Word8Vector.vector) : Word8Vector.vector =
    decompressWith defaultDecodeOptions data
end
