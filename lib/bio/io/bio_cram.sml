(* GA4GH CRAM v3.0 & v3.1 streaming and `.crai`-indexed reader/writer.

   Implements: BIO_CRAM *)
structure BioCram :> BIO_CRAM =
struct
  datatype version = Cram3_0 | Cram3_1

  datatype ref_source =
      NoReference
    | IndexedFasta of BioFasta.indexed
    | RefResolver of (string * string option -> BioSeq.seq option)

  datatype profile = ProfileFast | ProfileNormal | ProfileSmall

  type read_config = {
    reference : ref_source,
    verifySliceMd5 : bool,
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  type write_config = {
    version : version,
    profile : profile,
    reference : ref_source,
    embedReference : bool,
    recordsPerSlice : int,
    slicesPerContainer : int,
    buildCrai : bool
  }

  fun defaultReadConfig refSrc : read_config = {
    reference = refSrc,
    verifySliceMd5 = true,
    mode = BioError.Strict,
    limits = BioLimits.defaultLimits
  }

  fun defaultWriteConfig refSrc : write_config = {
    version = Cram3_0,
    profile = ProfileNormal,
    reference = refSrc,
    embedReference = false,
    recordsPerSlice = 10000,
    slicesPerContainer = 1,
    buildCrai = false
  }

  fun fail (kind, code, msg) =
    raise BioError.BioError {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun wrapExn f =
    f ()
    handle
        e as BioError.BioError _ => raise e
      | Deflate.CompressError {code, message, ...} => fail (BioError.Codec, code, message)
      | ByteReader.Truncated _ => fail (BioError.Format, "CRAM-TRUNCATED", "unexpected EOF in CRAM stream")
      | ByteBuf.CapacityExceeded => fail (BioError.LimitExceeded, "CRAM-CAPACITY", "buffer capacity exceeded")
      | ByteSink.CapacityExceeded => fail (BioError.LimitExceeded, "CRAM-SINK-CAPACITY", "output sink capacity exceeded")
      | BitReader.BitEof => fail (BioError.Format, "CRAM-BITEof", "unexpected EOF in CRAM bitstream")
      | IO.Io {name, ...} => fail (BioError.Io, "CRAM-IO", "I/O error on " ^ name)
      | Overflow => fail (BioError.LimitExceeded, "CRAM-OVERFLOW", "integer overflow in CRAM codec")
      | Subscript => fail (BioError.Format, "CRAM-BOUNDS", "out-of-bounds access in CRAM decoder")
      | Size => fail (BioError.LimitExceeded, "CRAM-SIZE", "allocation size limit exceeded")
      | Domain => fail (BioError.InvalidArgument, "CRAM-DOMAIN", "invalid CRAM parameter")

  (* ---- Safe conversions ---- *)

  val maxPlatformInt : int =
    case Int.maxInt of SOME m => m | NONE => 1073741823

  fun limIntOpt (opt : int option) : int =
    case opt of SOME n => n | NONE => maxPlatformInt

  fun limInfOpt (opt : IntInf.int option) : int =
    case opt of
        SOME n =>
          if n > IntInf.fromInt maxPlatformInt then maxPlatformInt
          else IntInf.toInt n
      | NONE => maxPlatformInt

  fun intInfToInt (code, x : IntInf.int) : int =
    IntInf.toInt x
    handle Overflow => fail (BioError.LimitExceeded, code, "integer exceeds platform int")

  fun int64ToInt (code, x : Int64.int) : int =
    Int64.toInt x
    handle Overflow => fail (BioError.LimitExceeded, code, "64-bit integer exceeds platform int")

  fun int32ToInt (code, x : Int32.int) : int =
    Int32.toInt x
    handle Overflow => fail (BioError.LimitExceeded, code, "32-bit integer exceeds platform int")

  (* ---- Substitution Matrix ---- *)

  (* Standard canonical CRAM substitution order: A, C, G, T, N -> 4 alt bases each. *)
  fun baseToIdx #"A" = 0
    | baseToIdx #"a" = 0
    | baseToIdx #"C" = 1
    | baseToIdx #"c" = 1
    | baseToIdx #"G" = 2
    | baseToIdx #"g" = 2
    | baseToIdx #"T" = 3
    | baseToIdx #"t" = 3
    | baseToIdx _ = 4

  fun altBasesFor 0 = (#"C", #"G", #"T", #"N")
    | altBasesFor 1 = (#"A", #"G", #"T", #"N")
    | altBasesFor 2 = (#"A", #"C", #"T", #"N")
    | altBasesFor 3 = (#"A", #"C", #"G", #"N")
    | altBasesFor _ = (#"A", #"C", #"G", #"T")

  fun decodeSm (smBytes : Word8Vector.vector) : char array array =
    let
      val () =
        if Word8Vector.length smBytes <> 5 then
          fail (BioError.Format, "CRAM-SM", "SM matrix must be 5 bytes")
        else ()
      val mat = Array.tabulate (5, fn _ => Array.array (4, #"N"))
      fun fillRef r =
        if r >= 5 then ()
        else
          let
            val b = Word8.toInt (Word8Vector.sub (smBytes, r))
            val (a0, a1, a2, a3) = altBasesFor r
            fun setSlot (code, c) = Array.update (Array.sub (mat, r), code, c)
          in
            setSlot ((b div 64) mod 4, a0);
            setSlot ((b div 16) mod 4, a1);
            setSlot ((b div 4) mod 4, a2);
            setSlot (b mod 4, a3);
            fillRef (r + 1)
          end
    in
      fillRef 0;
      mat
    end

  fun defaultSmBytes () : Word8Vector.vector =
    Word8Vector.fromList [
      Word8.fromInt 0x1b,
      Word8.fromInt 0x1b,
      Word8.fromInt 0x1b,
      Word8.fromInt 0x1b,
      Word8.fromInt 0x1b
    ]

  fun subCodeOptFor (refChar : char, readChar : char) : int option =
    let
      val rIdx = baseToIdx refChar
      val (a0, a1, a2, a3) = altBasesFor rIdx
      val rc = Char.toUpper readChar
    in
      if rc = a0 then SOME 0
      else if rc = a1 then SOME 1
      else if rc = a2 then SOME 2
      else if rc = a3 then SOME 3
      else NONE
    end

  (* ---- Low-level CRAM container / block framing ---- *)

  type raw_block = {
    method : int,
    ctype : int,
    cid : int,
    csize : int,
    usize : int,
    payload : Word8Vector.vector
  }

  type container_hdr = {
    clen : int,
    refId : int,
    alignStart : Int64.int,
    alignSpan : Int64.int,
    nRecords : int,
    recCounter : Int64.int,
    bases : Int64.int,
    nBlocks : int,
    landmarks : int vector
  }

  fun readSourceExact (src : ByteSource.source, off : IntInf.int, len : int) : Word8Vector.vector =
    wrapExn (fn () => ByteSource.readExact (src, off, len))

  fun isEofContainer (h : container_hdr) : bool =
    #clen h = 15 andalso #refId h = ~1 andalso #alignStart h = 4542278

  fun readContainerHeader (src : ByteSource.source, offRef : IntInf.int ref, limits : BioLimits.limits) : container_hdr option =
    let
      val totalSize = ByteSource.size src
      val off0 = !offRef
    in
      if off0 >= totalSize then NONE
      else if off0 + 4 > totalSize then
        fail (BioError.Format, "CRAM-TRUNCATED", "truncated CRAM container length")
      else
        let
          (* Read a bounded chunk to parse container header without loading whole file. *)
          val maxHdrChunk = IntInf.toInt (IntInf.min (IntInf.fromInt 65536, totalSize - off0))
          val buf = readSourceExact (src, off0, maxHdrChunk)
          val (clen32, p1) = CramVarint.readI32Le (buf, 0)
          val clen = int32ToInt ("CRAM-CONT-LEN", clen32)
          val () =
            if clen < 0 then
              fail (BioError.Format, "CRAM-CONT-LEN", "negative CRAM container length")
            else ()
          val (rid32, p2) = CramVarint.readItf8 (buf, p1)
          val (sp32, p3) = CramVarint.readItf8 (buf, p2)
          val (as32, p4) = CramVarint.readItf8 (buf, p3)
          val (nr32, p5) = CramVarint.readItf8 (buf, p4)
          val (rc64, p6) = CramVarint.readLtf8 (buf, p5)
          val (bs64, p7) = CramVarint.readLtf8 (buf, p6)
          val (nb32, p8) = CramVarint.readItf8 (buf, p7)
          val nBlocks = int32ToInt ("CRAM-NBLK", nb32)
          val () =
            if nBlocks < 0 then
              fail (BioError.Format, "CRAM-NBLK", "negative CRAM container block count")
            else ()
          val (nl32, p9) = CramVarint.readItf8 (buf, p8)
          val nl = int32ToInt ("CRAM-LANDMARKS", nl32)
          val maxBins = limIntOpt (#maxIndexBins limits)
          val () =
            if nl < 0 orelse nl > maxBins then
              fail (BioError.LimitExceeded, "CRAM-LANDMARKS-LIMIT", "CRAM landmark count invalid or exceeds limit")
            else ()
          fun readLands (i, p, acc) =
            if i >= nl then (Vector.fromList (List.rev acc), p)
            else
              let val (l, p') = CramVarint.readItf8Int (buf, p)
              in readLands (i + 1, p', l :: acc)
              end
          val (lands, p10) = readLands (0, p9, [])
          val (crcW, p11) = CramVarint.readU32Le (buf, p10)
          val calcCrc = CramVarint.crc32Slice (buf, 0, p10)
          val () =
            if crcW <> calcCrc then
              fail (BioError.Checksum, "CRAM-CONT-CRC", "CRAM container header CRC-32 mismatch")
            else ()
          val hdr = {
            clen = clen,
            refId = int32ToInt ("CRAM-REFID", rid32),
            alignStart = Int64.fromLarge (Int32.toLarge sp32),
            alignSpan = Int64.fromLarge (Int32.toLarge as32),
            nRecords = int32ToInt ("CRAM-NREC", nr32),
            recCounter = rc64,
            bases = bs64,
            nBlocks = nBlocks,
            landmarks = lands
          }
          val () = offRef := off0 + IntInf.fromInt p11
        in
          SOME hdr
        end
    end

  fun readBlockHeaderFromVec (v : Word8Vector.vector, pos : int, limits : BioLimits.limits) : raw_block * int =
    let
      val len = Word8Vector.length v
      val () =
        if pos + 2 > len then fail (BioError.Format, "CRAM-BLK-TRUNC", "truncated CRAM block header")
        else ()
      val meth = Word8.toInt (Word8Vector.sub (v, pos))
      val ctype = Word8.toInt (Word8Vector.sub (v, pos + 1))
      val (cid, p1) = CramVarint.readItf8Int (v, pos + 2)
      val (csize, p2) = CramVarint.readItf8Int (v, p1)
      val (usize, p3) = CramVarint.readItf8Int (v, p2)
      val maxRec = limInfOpt (#maxRecordBytes limits)
      val () =
        if csize < 0 orelse usize < 0 then
          fail (BioError.Format, "CRAM-BLK-NEG", "negative CRAM block size")
        else if usize > maxRec orelse (csize > maxRec andalso csize - 64 > maxRec) then
          fail (BioError.LimitExceeded, "CRAM-BLK-LIMIT", "CRAM block size exceeds maxRecordBytes")
        else if p3 + csize + 4 > len then
          fail (BioError.Format, "CRAM-BLK-TRUNC", "truncated CRAM block payload")
        else ()
      val payload = Word8VectorSlice.vector (Word8VectorSlice.slice (v, p3, SOME csize))
      val (crcW, p4) = CramVarint.readU32Le (v, p3 + csize)
      val calcCrc = CramVarint.crc32Slice (v, pos, (p3 + csize) - pos)
      val () =
        if crcW <> calcCrc then
          fail (BioError.Checksum, "CRAM-BLK-CRC", "CRAM block CRC-32 mismatch")
        else ()
    in
      ({
        method = meth,
        ctype = ctype,
        cid = cid,
        csize = csize,
        usize = usize,
        payload = payload
      }, p4)
    end

  fun decompressBlock (limits : BioLimits.limits) (blk : raw_block) : Word8Vector.vector =
    let
      val usize = #usize blk
      val maxRec = limInfOpt (#maxRecordBytes limits)
      val () =
        if usize < 0 orelse usize > maxRec then
          fail (BioError.LimitExceeded, "CRAM-BLK-LIMIT", "CRAM block uncompressed size exceeds maxRecordBytes")
        else ()
      val p = #payload blk
      val raw =
        case #method blk of
            0 => p
          | 1 => wrapExn (fn () => Gzip.decompressWithLimit (SOME maxRec) p)
          | 2 => wrapExn (fn () => Bzip2.decompressWithLimit (SOME (IntInf.fromInt maxRec)) p)
          | 3 =>
              wrapExn (fn () =>
                if Xz.isXz p then
                  Xz.decompressWith {
                    maxOutput = SOME (IntInf.fromInt maxRec),
                    maxDictSize = SOME (Int.min (Lzma.defaultMaxDictSize, maxRec)),
                    verifyCheck = true,
                    concatenated = true
                  } p
                else
                  Lzma.decompressAloneWith {
                    maxOutput = SOME (IntInf.fromInt maxRec),
                    maxDictSize = SOME (Int.min (Lzma.defaultMaxDictSize, maxRec)),
                    uncompressedSize = NONE
                  } p)
          | 4 => CramRans4x8.decode maxRec p
          | 5 => CramRans16.decode maxRec p
          | 6 => CramArith.decode maxRec p
          | 7 => CramFqzComp.decode maxRec p
          | 8 => CramTok3.decodeBytes maxRec p
          | m => fail (BioError.Unsupported, "CRAM-METHOD", "unsupported CRAM compression method " ^ Int.toString m)
      val () =
        if Word8Vector.length raw <> usize andalso #method blk <> 0 then
          if #method blk = 8 then ()
          else if Word8Vector.length raw > maxRec then
            fail (BioError.LimitExceeded, "CRAM-BLK-LIMIT", "decompressed CRAM block exceeds maxRecordBytes")
          else ()
        else ()
    in
      raw
    end

  (* ---- CRAM Encodings (HUFFMAN, BETA, SUBEXP, GOLOMB, GOLOMB_RICE, GAMMA, BYTE_ARRAY_LEN, BYTE_ARRAY_STOP, EXTERNAL) ---- *)

  datatype int_codec =
      ICExternal of int
    | ICBeta of int * int
    | ICHuffman of int vector * int vector * int vector * int vector * int vector * int
      (* firstCode[len], firstIdx[len], counts[len], symsSorted, singleValOpt? len=maxLen *)
    | ICGolomb of int * int
    | ICGolombRice of int * int
    | ICSubexp of int * int
    | ICGamma of int

  datatype byte_codec =
      BCExternal of int
    | BCHuffmanByte of int_codec

  datatype bytes_codec =
      BsExternal of int
    | BsByteArrayLen of int_codec * bytes_codec
    | BsByteArrayStop of Word8.word * int

  fun buildHuffman (vals : int list, lens : int list) : int_codec =
    let
      val pairs = ListPair.zip (vals, lens)
    in
      case pairs of
          [] => fail (BioError.Format, "CRAM-HUFF-EMPTY", "empty CRAM Huffman alphabet")
        | [(v0, 0)] =>
            ICHuffman (Vector.fromList [0], Vector.fromList [0], Vector.fromList [1], Vector.fromList [v0], Vector.fromList [0], 0)
        | _ =>
            let
              val () =
                List.app (fn (_, l) =>
                  if l <= 0 orelse l > 30 then
                    fail (BioError.Format, "CRAM-HUFF-LEN", "invalid CRAM Huffman code length")
                  else ()
                ) pairs
              fun cmp ((v1, l1), (v2, l2)) =
                case Int.compare (l1, l2) of
                    EQUAL => Int.compare (v1, v2)
                  | ord => ord
              val sortedVec = VectorSort.sort cmp (Vector.fromList pairs)
              val maxLen = #2 (Vector.sub (sortedVec, Vector.length sortedVec - 1))
              val counts = Array.array (maxLen + 1, 0)
              val () = Vector.app (fn (_, l) => Array.update (counts, l, Array.sub (counts, l) + 1)) sortedVec
              val firstCode = Array.array (maxLen + 1, 0)
              val firstIdx = Array.array (maxLen + 1, 0)
              fun assign (l, code : Word32.word, idx) =
                if l > maxLen then ()
                else
                  let
                    val c = Array.sub (counts, l)
                    val endCode = Word32.+ (code, Word32.fromInt c)
                    val limitCode = Word32.<< (0w1 : Word32.word, Word.fromInt l)
                  in
                    if Word32.> (endCode, limitCode) then
                      fail (BioError.Format, "CRAM-HUFF-OVER", "over-subscribed CRAM Huffman tree")
                    else
                      (Array.update (firstCode, l, Word32.toInt code);
                       Array.update (firstIdx, l, idx);
                       assign (l + 1, Word32.<< (endCode, 0w1), idx + c))
                  end
              val () = assign (1, 0w0 : Word32.word, 0)
              val symsSorted = Vector.map #1 sortedVec
              val lensSorted = Vector.map #2 sortedVec
            in
              ICHuffman (
                Array.vector firstCode,
                Array.vector firstIdx,
                Array.vector counts,
                symsSorted,
                lensSorted,
                maxLen)
            end
    end

  fun parseIntCodec (v : Word8Vector.vector, pos : int) : int_codec * int =
    let
      val (codId, p1) = CramVarint.readItf8Int (v, pos)
      val (argLen, p2) = CramVarint.readItf8Int (v, p1)
      val () =
        if argLen < 0 orelse argLen > Word8Vector.length v - p2 then
          fail (BioError.Format, "CRAM-CODEC-LEN", "invalid CRAM encoding args length")
        else ()
      val endPos = p2 + argLen
      val ic =
        case codId of
            0 => ICBeta (0, 0)
          | 1 =>
              let val (cid, _) = CramVarint.readItf8IntBounded (v, p2, endPos)
              in ICExternal cid
              end
          | 2 =>
              let
                val (off, pA) = CramVarint.readItf8IntBounded (v, p2, endPos)
                val (m, _) = CramVarint.readItf8IntBounded (v, pA, endPos)
              in
                if m <= 0 orelse m > 1073741823 then
                  fail (BioError.Format, "CRAM-GOLOMB", "invalid CRAM Golomb parameter")
                else
                  ICGolomb (off, m)
              end
          | 3 =>
              let
                val (nVals, pA) = CramVarint.readItf8IntBounded (v, p2, endPos)
                val () =
                  if nVals < 0 orelse nVals > 65536 then
                    fail (BioError.LimitExceeded, "CRAM-HUFF-N", "CRAM Huffman alphabet too large")
                  else ()
                fun readN (k, q, acc) =
                  if k >= nVals then (List.rev acc, q)
                  else
                    let val (x, q') = CramVarint.readItf8IntBounded (v, q, endPos)
                    in readN (k + 1, q', x :: acc)
                    end
                val (vals, pB) = readN (0, pA, [])
                val (nLens, pC) = CramVarint.readItf8IntBounded (v, pB, endPos)
                val () =
                  if nLens <> nVals then
                    fail (BioError.Format, "CRAM-HUFF-MISMATCH", "CRAM Huffman values/lengths count mismatch")
                  else ()
                val (lens, _) = readN (0, pC, [])
              in
                buildHuffman (vals, lens)
              end
          | 6 =>
              let
                val (off, pA) = CramVarint.readItf8IntBounded (v, p2, endPos)
                val (nb, _) = CramVarint.readItf8IntBounded (v, pA, endPos)
              in
                if nb < 0 orelse nb > 32 then
                  fail (BioError.Format, "CRAM-BETA", "invalid CRAM BETA bit width")
                else
                  ICBeta (off, nb)
              end
          | 7 =>
              let
                val (off, pA) = CramVarint.readItf8IntBounded (v, p2, endPos)
                val (k, _) = CramVarint.readItf8IntBounded (v, pA, endPos)
              in
                if k < 0 orelse k > 30 then
                  fail (BioError.Format, "CRAM-SUBEXP", "invalid CRAM SUBEXP parameter")
                else
                  ICSubexp (off, k)
              end
          | 8 =>
              let
                val (off, pA) = CramVarint.readItf8IntBounded (v, p2, endPos)
                val (lm, _) = CramVarint.readItf8IntBounded (v, pA, endPos)
              in
                if lm < 0 orelse lm > 30 then
                  fail (BioError.Format, "CRAM-GRICE", "invalid CRAM GOLOMB_RICE parameter")
                else
                  ICGolombRice (off, lm)
              end
          | 9 =>
              let val (off, _) = CramVarint.readItf8IntBounded (v, p2, endPos)
              in ICGamma off
              end
          | _ => fail (BioError.Unsupported, "CRAM-CODEC", "unsupported CRAM integer encoding " ^ Int.toString codId)
    in
      (ic, endPos)
    end

  fun parseByteCodec (v : Word8Vector.vector, pos : int) : byte_codec * int =
    let
      val (codId, p1) = CramVarint.readItf8Int (v, pos)
      val (argLen, p2) = CramVarint.readItf8Int (v, p1)
      val () =
        if argLen < 0 orelse argLen > Word8Vector.length v - p2 then
          fail (BioError.Format, "CRAM-CODEC-LEN", "invalid CRAM byte encoding args length")
        else ()
      val endPos = p2 + argLen
    in
      if codId = 1 then
        let val (cid, _) = CramVarint.readItf8IntBounded (v, p2, endPos)
        in (BCExternal cid, endPos)
        end
      else if codId = 0 orelse codId = 2 orelse codId = 3 orelse codId = 6 orelse codId = 7 orelse codId = 8 orelse codId = 9 then
        let val (ic, _) = parseIntCodec (v, pos)
        in (BCHuffmanByte ic, endPos)
        end
      else
        fail (BioError.Unsupported, "CRAM-BYTE-CODEC", "unsupported CRAM byte encoding " ^ Int.toString codId)
    end

  val maxCodecDepth : int = 8

  fun parseBytesCodecDepth (depth : int, v : Word8Vector.vector, pos : int, limit : int) : bytes_codec * int =
    let
      val () =
        if depth > maxCodecDepth then
          fail (BioError.Format, "CRAM-CODEC-DEPTH", "CRAM byte-array codec nesting too deep")
        else ()
      val (codId, p1) = CramVarint.readItf8IntBounded (v, pos, limit)
      val (argLen, p2) = CramVarint.readItf8IntBounded (v, p1, limit)
      val () =
        if argLen < 0 orelse argLen > limit - p2 then
          fail (BioError.Format, "CRAM-CODEC-LEN", "invalid CRAM byte-array encoding args length")
        else ()
      val endPos = p2 + argLen
      val bc =
        case codId of
            1 =>
              let val (cid, _) = CramVarint.readItf8IntBounded (v, p2, endPos)
              in BsExternal cid
              end
          | 4 =>
              let
                val (lenCod, pA) = parseIntCodec (v, p2)
                val () =
                  if pA > endPos then
                    fail (BioError.Format, "CRAM-CODEC-LEN", "CRAM BYTE_ARRAY_LEN inner codec exceeds args")
                  else ()
                val (valCod, _) = parseBytesCodecDepth (depth + 1, v, pA, endPos)
              in
                BsByteArrayLen (lenCod, valCod)
              end
          | 5 =>
              if argLen < 2 then
                fail (BioError.Format, "CRAM-CODEC-LEN", "truncated CRAM BYTE_ARRAY_STOP args")
              else
                let
                  val stopB = Word8Vector.sub (v, p2)
                  val (cid, _) = CramVarint.readItf8IntBounded (v, p2 + 1, endPos)
                in
                  BsByteArrayStop (stopB, cid)
                end
          | _ => fail (BioError.Unsupported, "CRAM-BYTES-CODEC", "unsupported CRAM byte-array encoding " ^ Int.toString codId)
    in
      (bc, endPos)
    end

  (* External block cursor map for a slice *)
  type ext_stream = {
    vec : Word8Vector.vector,
    pos : int ref
  }

  type codec_ctx = {
    core : BitReader.t,
    getExt : int -> ext_stream
  }

  fun readExtByte (st : ext_stream) : Word8.word =
    let val p = !(#pos st)
    in
      if p >= Word8Vector.length (#vec st) then
        fail (BioError.Format, "CRAM-EXT-TRUNC", "truncated CRAM external block (byte)")
      else
        (#pos st := p + 1;
         Word8Vector.sub (#vec st, p))
    end

  fun readExtBytes (st : ext_stream, len : int) : Word8Vector.vector =
    let val p = !(#pos st)
    in
      if len < 0 orelse p + len > Word8Vector.length (#vec st) then
        fail (BioError.Format, "CRAM-EXT-TRUNC", "truncated CRAM external block (bytes)")
      else
        (#pos st := p + len;
         Word8VectorSlice.vector (Word8VectorSlice.slice (#vec st, p, SOME len)))
    end

  fun readExtStop (st : ext_stream, stopByte : Word8.word, maxBytes : int) : Word8Vector.vector =
    let
      val p0 = !(#pos st)
      val v = #vec st
      val n = Word8Vector.length v
      fun find i =
        if i >= n then fail (BioError.Format, "CRAM-EXT-STOP", "missing CRAM stop byte in external block")
        else if i - p0 > maxBytes then
          fail (BioError.LimitExceeded, "CRAM-BYTES-LIMIT", "CRAM stop-delimited byte array exceeds limit")
        else if Word8Vector.sub (v, i) = stopByte then i
        else find (i + 1)
      val pEnd = find p0
    in
      #pos st := pEnd + 1;
      Word8VectorSlice.vector (Word8VectorSlice.slice (v, p0, SOME (pEnd - p0)))
    end

  fun readExtItf8 (st : ext_stream) : int =
    let
      val (x, p') = CramVarint.readItf8Int (#vec st, !(#pos st))
    in
      #pos st := p';
      x
    end

  fun decodeHuffman (br : BitReader.t, firstCode, firstIdx, counts, symsSorted, maxLen) : int =
    if maxLen = 0 then Vector.sub (symsSorted, 0)
    else
      let
        fun loop (len, code) =
          if len > maxLen then
            fail (BioError.Format, "CRAM-HUFF-BAD", "invalid CRAM Huffman bit sequence")
          else
            let
              val bit = BitReader.readBit br
              val c = code * 2 + bit
              val fc = Vector.sub (firstCode, len)
              val cnt = Vector.sub (counts, len)
            in
              if c >= fc andalso c - fc < cnt then
                Vector.sub (symsSorted, Vector.sub (firstIdx, len) + (c - fc))
              else
                loop (len + 1, c)
            end
      in
        loop (1, 0)
      end

  fun readUnaryOnes (br : BitReader.t, maxBits : int) : int =
    let
      fun loop n =
        if BitReader.readBit br = 0 then n
        else if n >= maxBits then
          fail (BioError.Format, "CRAM-UNARY", "CRAM unary run exceeds bit limit")
        else loop (n + 1)
    in
      loop 0
    end

  fun readUnaryZeros (br : BitReader.t, maxBits : int) : int =
    let
      fun loop n =
        if BitReader.readBit br = 1 then n
        else if n >= maxBits then
          fail (BioError.Format, "CRAM-UNARY", "CRAM unary run exceeds bit limit")
        else loop (n + 1)
    in
      loop 0
    end

  fun pow2Int64 (k : int) : Int64.int =
    Int64.fromLarge (Word64.toLargeInt (Word64.<< (0w1 : Word64.word, Word.fromInt k)))

  fun decodeInt (ctx : codec_ctx) (ic : int_codec) : int =
    case ic of
        ICExternal cid => readExtItf8 (#getExt ctx cid)
      | ICBeta (off, nb) =>
          let
            val w = BitReader.readBits (#core ctx, nb)
            val v64 = Int64.- (Int64.fromLarge (Word32.toLargeInt w), Int64.fromInt off)
          in
            int64ToInt ("CRAM-BETA", v64)
          end
      | ICHuffman (fc, fi, cnt, syms, _, maxLen) =>
          decodeHuffman (#core ctx, fc, fi, cnt, syms, maxLen)
      | ICGolomb (off, m) =>
          let
            val q = readUnaryOnes (#core ctx, 1048576)
            fun ceilLog2 (v : Int64.int, b) = if v >= Int64.fromInt m then b else ceilLog2 (v * 2, b + 1)
            val b = ceilLog2 (1, 0)
            val powB = pow2Int64 b
            val c = Int64.- (powB, Int64.fromInt m)
            val r0 =
              if b <= 1 then (0 : Int64.int)
              else Int64.fromLarge (Word32.toLargeInt (BitReader.readBits (#core ctx, b - 1)))
            val r =
              if r0 < c then r0
              else Int64.- (Int64.+ (r0 * 2, Int64.fromInt (BitReader.readBit (#core ctx))), c)
            val res = Int64.- (Int64.+ (Int64.* (Int64.fromInt q, Int64.fromInt m), r), Int64.fromInt off)
          in
            int64ToInt ("CRAM-GOLOMB", res)
          end
      | ICGolombRice (off, lm) =>
          let
            val q = readUnaryOnes (#core ctx, 1048576)
            val r =
              if lm = 0 then (0 : Int64.int)
              else Int64.fromLarge (Word32.toLargeInt (BitReader.readBits (#core ctx, lm)))
            val res = Int64.- (Int64.+ (Int64.* (Int64.fromInt q, pow2Int64 lm), r), Int64.fromInt off)
          in
            int64ToInt ("CRAM-GRICE", res)
          end
      | ICSubexp (off, k) =>
          let
            val b = readUnaryOnes (#core ctx, 31 - k)
            val n64 =
              if b = 0 then
                if k = 0 then (0 : Int64.int)
                else Int64.fromLarge (Word32.toLargeInt (BitReader.readBits (#core ctx, k)))
              else
                let
                  val m = b + k - 1
                  val r =
                    if m = 0 then (0 : Int64.int)
                    else Int64.fromLarge (Word32.toLargeInt (BitReader.readBits (#core ctx, m)))
                in
                  Int64.+ (pow2Int64 m, r)
                end
          in
            int64ToInt ("CRAM-SUBEXP", Int64.- (n64, Int64.fromInt off))
          end
      | ICGamma off =>
          let
            val n = readUnaryZeros (#core ctx, 30)
            val r =
              if n = 0 then (0 : Int64.int)
              else Int64.fromLarge (Word32.toLargeInt (BitReader.readBits (#core ctx, n)))
            val v64 = Int64.+ (pow2Int64 n, r)
          in
            int64ToInt ("CRAM-GAMMA", Int64.- (v64, Int64.fromInt off))
          end

  fun decodeByte (ctx : codec_ctx) (bc : byte_codec) : Word8.word =
    case bc of
        BCExternal cid => readExtByte (#getExt ctx cid)
      | BCHuffmanByte ic => Word8.fromInt (decodeInt ctx ic)

  fun decodeBytes (ctx : codec_ctx, maxBytes : int) (bc : bytes_codec) : Word8Vector.vector =
    case bc of
        BsExternal cid => readExtBytes (#getExt ctx cid, 1)
      | BsByteArrayLen (lenCod, valCod) =>
          let
            val n = decodeInt ctx lenCod
            val () =
              if n < 0 orelse n > maxBytes then
                fail (BioError.LimitExceeded, "CRAM-BYTES-LIMIT", "CRAM byte array length exceeds limit")
              else ()
          in
            case valCod of
                BsExternal cid => readExtBytes (#getExt ctx cid, n)
              | _ =>
                  let
                    val buf = ByteBuf.new (Int.max (16, Int.min (n, 4096)))
                    fun loop i =
                      if i >= n then ()
                      else
                        let
                          val rem = maxBytes - ByteBuf.length buf
                          val chunk = decodeBytes (ctx, rem) valCod
                        in
                          if Word8Vector.length chunk > rem then
                            fail (BioError.LimitExceeded, "CRAM-BYTES-LIMIT", "CRAM byte array length exceeds limit")
                          else
                            (ByteBuf.pushBytes (buf, chunk);
                             loop (i + 1))
                        end
                  in
                    loop 0;
                    ByteBuf.toVector buf
                  end
          end
      | BsByteArrayStop (stopB, cid) =>
          readExtStop (#getExt ctx cid, stopB, maxBytes)

  (* ---- Compression Header ---- *)

  type comp_header = {
    preserveReadNames : bool,
    apDelta : bool,
    preserveRef : bool,
    sm : char array array,
    tagDict : (string * char) list vector,
    bf : int_codec option,
    cf : int_codec option,
    ri : int_codec option,
    rl : int_codec option,
    ap : int_codec option,
    rg : int_codec option,
    rn : bytes_codec option,
    mf : int_codec option,
    ns : int_codec option,
    np : int_codec option,
    ts : int_codec option,
    nf : int_codec option,
    tl : int_codec option,
    fnCod : int_codec option,
    fc : byte_codec option,
    fp : int_codec option,
    bs : byte_codec option,
    inCod : bytes_codec option,
    sc : bytes_codec option,
    dl : int_codec option,
    ba : byte_codec option,
    bb : bytes_codec option,
    qs : byte_codec option,
    qq : byte_codec option,
    mq : int_codec option,
    rs : int_codec option,
    pd : int_codec option,
    hc : int_codec option,
    tags : (int * bytes_codec) list
  }

  fun parseTagDict (v : Word8Vector.vector, maxAux : int) : (string * char) list vector =
    let
      val n = Word8Vector.length v
      fun loop (p, acc) =
        if p >= n then Vector.fromList (List.rev acc)
        else
          let
            fun findZero q =
              if q >= n then n
              else if Word8.toInt (Word8Vector.sub (v, q)) = 0 then q
              else findZero (q + 1)
            val pEnd = findZero p
            val segLen = pEnd - p
            val () =
              if segLen mod 3 <> 0 then
                fail (BioError.Format, "CRAM-TD", "CRAM TD tag list length not a multiple of 3")
              else if segLen div 3 > maxAux then
                fail (BioError.LimitExceeded, "CRAM-AUX-LIMIT", "CRAM TD tag list exceeds maxAuxTags")
              else ()
            fun splitTags (q, tAcc) =
              if q >= pEnd then List.rev tAcc
              else
                let
                  val c0 = Char.chr (Word8.toInt (Word8Vector.sub (v, q)))
                  val c1 = Char.chr (Word8.toInt (Word8Vector.sub (v, q + 1)))
                  val tp = Char.chr (Word8.toInt (Word8Vector.sub (v, q + 2)))
                  val nm = String.implode [c0, c1]
                in
                  splitTags (q + 3, (nm, tp) :: tAcc)
                end
          in
            loop (pEnd + 1, splitTags (p, []) :: acc)
          end
    in
      loop (0, [])
    end

  fun parseCompHeader (v : Word8Vector.vector, limits : BioLimits.limits) : comp_header =
    let
      val (pmLen, p0) = CramVarint.readItf8Int (v, 0)
      val () =
        if pmLen < 0 orelse pmLen > Word8Vector.length v - p0 then
          fail (BioError.Format, "CRAM-PM-LEN", "invalid CRAM preservation map length")
        else ()
      val pmEnd = p0 + pmLen
      val (pmCount, p1) = CramVarint.readItf8IntBounded (v, p0, pmEnd)
      val () =
        if pmCount < 0 then
          fail (BioError.Format, "CRAM-PM-LEN", "negative CRAM preservation map count")
        else ()
      val rnRef = ref true
      val apRef = ref true
      val rrRef = ref true
      val smRef = ref (decodeSm (defaultSmBytes ()))
      val tdRef = ref (Vector.fromList [])
      fun readPm (i, q) =
        if i >= pmCount then ()
        else if q + 2 > pmEnd then
          fail (BioError.Format, "CRAM-PM-LEN", "truncated CRAM preservation map")
        else
          let
            val k0 = Char.chr (Word8.toInt (Word8Vector.sub (v, q)))
            val k1 = Char.chr (Word8.toInt (Word8Vector.sub (v, q + 1)))
            val key = String.implode [k0, k1]
            val q1 = q + 2
          in
            if key = "RN" then
              if q1 >= pmEnd then fail (BioError.Format, "CRAM-PM-LEN", "truncated CRAM RN key")
              else (rnRef := (Word8.toInt (Word8Vector.sub (v, q1)) <> 0); readPm (i + 1, q1 + 1))
            else if key = "AP" then
              if q1 >= pmEnd then fail (BioError.Format, "CRAM-PM-LEN", "truncated CRAM AP key")
              else (apRef := (Word8.toInt (Word8Vector.sub (v, q1)) <> 0); readPm (i + 1, q1 + 1))
            else if key = "RR" then
              if q1 >= pmEnd then fail (BioError.Format, "CRAM-PM-LEN", "truncated CRAM RR key")
              else (rrRef := (Word8.toInt (Word8Vector.sub (v, q1)) <> 0); readPm (i + 1, q1 + 1))
            else if key = "MI" orelse key = "UI" orelse key = "PI" then
              if q1 >= pmEnd then fail (BioError.Format, "CRAM-PM-LEN", "truncated CRAM preservation flag")
              else readPm (i + 1, q1 + 1)
            else if key = "SM" then
              if q1 + 5 > pmEnd then fail (BioError.Format, "CRAM-PM-LEN", "truncated CRAM SM matrix")
              else
                (smRef := decodeSm (Word8VectorSlice.vector (Word8VectorSlice.slice (v, q1, SOME 5)));
                 readPm (i + 1, q1 + 5))
            else if key = "TD" then
              let
                val (tdLen, q2) = CramVarint.readItf8IntBounded (v, q1, pmEnd)
                val () =
                  if tdLen < 0 orelse tdLen > pmEnd - q2 then
                    fail (BioError.Format, "CRAM-PM-LEN", "invalid CRAM TD length")
                  else ()
                val tdVec = Word8VectorSlice.vector (Word8VectorSlice.slice (v, q2, SOME tdLen))
              in
                tdRef := parseTagDict (tdVec, limIntOpt (#maxAuxTags limits));
                readPm (i + 1, q2 + tdLen)
              end
            else
              fail (BioError.Unsupported, "CRAM-PM-KEY", "unknown CRAM preservation map key " ^ key)
          end
      val () = readPm (0, p1)
      val (dsLen, p2) = CramVarint.readItf8Int (v, pmEnd)
      val () =
        if dsLen < 0 orelse dsLen > Word8Vector.length v - p2 then
          fail (BioError.Format, "CRAM-DS-LEN", "invalid CRAM data series map length")
        else ()
      val dsEnd = p2 + dsLen
      val (dsCount, p3) = CramVarint.readItf8IntBounded (v, p2, dsEnd)
      val () =
        if dsCount < 0 then
          fail (BioError.Format, "CRAM-DS-LEN", "negative CRAM data series count")
        else ()
      val bfRef = ref NONE
      val cfRef = ref NONE
      val riRef = ref NONE
      val rlRef = ref NONE
      val apCodRef = ref NONE
      val rgRef = ref NONE
      val rnCodRef = ref NONE
      val mfRef = ref NONE
      val nsRef = ref NONE
      val npRef = ref NONE
      val tsRef = ref NONE
      val nfRef = ref NONE
      val tlRef = ref NONE
      val fnRef = ref NONE
      val fcRef = ref NONE
      val fpRef = ref NONE
      val bsRef = ref NONE
      val inRef = ref NONE
      val scRef = ref NONE
      val dlRef = ref NONE
      val baRef = ref NONE
      val bbRef = ref NONE
      val qsRef = ref NONE
      val qqRef = ref NONE
      val mqRef = ref NONE
      val rsRef = ref NONE
      val pdRef = ref NONE
      val hcRef = ref NONE
      fun skipCodec q =
        let
          val (_, q1) = CramVarint.readItf8IntBounded (v, q, dsEnd)
          val (al, q2) = CramVarint.readItf8IntBounded (v, q1, dsEnd)
        in
          if al < 0 orelse al > dsEnd - q2 then
            fail (BioError.Format, "CRAM-DS-LEN", "truncated CRAM data series codec")
          else q2 + al
        end
      fun readDs (i, q) =
        if i >= dsCount then ()
        else if q + 2 > dsEnd then
          fail (BioError.Format, "CRAM-DS-LEN", "truncated CRAM data series map")
        else
          let
            val k0 = Char.chr (Word8.toInt (Word8Vector.sub (v, q)))
            val k1 = Char.chr (Word8.toInt (Word8Vector.sub (v, q + 1)))
            val ds = String.implode [k0, k1]
            val q1 = q + 2
            fun intC r = let val (c, q') = parseIntCodec (v, q1) in r := SOME c; q' end
            fun byteC r = let val (c, q') = parseByteCodec (v, q1) in r := SOME c; q' end
            fun bytesC r = let val (c, q') = parseBytesCodecDepth (0, v, q1, dsEnd) in r := SOME c; q' end
            val qNext =
              if ds = "BF" then intC bfRef
              else if ds = "CF" then intC cfRef
              else if ds = "RI" then intC riRef
              else if ds = "RL" then intC rlRef
              else if ds = "AP" then intC apCodRef
              else if ds = "RG" then intC rgRef
              else if ds = "RN" then bytesC rnCodRef
              else if ds = "MF" then intC mfRef
              else if ds = "NS" then intC nsRef
              else if ds = "NP" then intC npRef
              else if ds = "TS" then intC tsRef
              else if ds = "NF" then intC nfRef
              else if ds = "TL" then intC tlRef
              else if ds = "FN" then intC fnRef
              else if ds = "FC" then byteC fcRef
              else if ds = "FP" then intC fpRef
              else if ds = "BS" then byteC bsRef
              else if ds = "IN" then bytesC inRef
              else if ds = "SC" then bytesC scRef
              else if ds = "DL" then intC dlRef
              else if ds = "BA" then byteC baRef
              else if ds = "BB" then bytesC bbRef
              else if ds = "QS" then byteC qsRef
              else if ds = "QQ" then byteC qqRef
              else if ds = "MQ" then intC mqRef
              else if ds = "RS" then intC rsRef
              else if ds = "PD" then intC pdRef
              else if ds = "HC" then intC hcRef
              else skipCodec q1
          in
            if qNext > dsEnd then
              fail (BioError.Format, "CRAM-DS-LEN", "CRAM data series codec exceeds map bounds")
            else
              readDs (i + 1, qNext)
          end
      val () = readDs (0, p3)
      val (teLen, p4) = CramVarint.readItf8Int (v, dsEnd)
      val () =
        if teLen < 0 orelse teLen > Word8Vector.length v - p4 then
          fail (BioError.Format, "CRAM-TE-LEN", "invalid CRAM tag encodings map length")
        else ()
      val teEnd = p4 + teLen
      val (teCount, p5) = CramVarint.readItf8IntBounded (v, p4, teEnd)
      val maxAux = limIntOpt (#maxAuxTags limits)
      val () =
        if teCount < 0 orelse teCount div 16 > maxAux then
          fail (BioError.LimitExceeded, "CRAM-TE-LIMIT", "CRAM tag encodings count exceeds limit")
        else ()
      fun readTe (i, q, acc) =
        if i >= teCount orelse q >= teEnd then List.rev acc
        else
          let
            val (tk, q1) = CramVarint.readItf8IntBounded (v, q, teEnd)
            val (bc, q2) = parseBytesCodecDepth (0, v, q1, teEnd)
          in
            readTe (i + 1, q2, (tk, bc) :: acc)
          end
      val tagEncs = readTe (0, p5, [])
    in
      {
        preserveReadNames = !rnRef,
        apDelta = !apRef,
        preserveRef = !rrRef,
        sm = !smRef,
        tagDict = !tdRef,
        bf = !bfRef,
        cf = !cfRef,
        ri = !riRef,
        rl = !rlRef,
        ap = !apCodRef,
        rg = !rgRef,
        rn = !rnCodRef,
        mf = !mfRef,
        ns = !nsRef,
        np = !npRef,
        ts = !tsRef,
        nf = !nfRef,
        tl = !tlRef,
        fnCod = !fnRef,
        fc = !fcRef,
        fp = !fpRef,
        bs = !bsRef,
        inCod = !inRef,
        sc = !scRef,
        dl = !dlRef,
        ba = !baRef,
        bb = !bbRef,
        qs = !qsRef,
        qq = !qqRef,
        mq = !mqRef,
        rs = !rsRef,
        pd = !pdRef,
        hc = !hcRef,
        tags = tagEncs
      }
    end

  (* ---- Slice Header ---- *)

  type slice_hdr = {
    refId : int,
    alignStart : Int64.int,
    alignSpan : Int64.int,
    nRecords : int,
    recCounter : Int64.int,
    nBlocks : int,
    contentIds : int vector,
    refBaseId : int,
    md5 : Word8Vector.vector
  }

  fun parseSliceHeader (v : Word8Vector.vector, limits : BioLimits.limits) : slice_hdr =
    let
      val (rid, p1) = CramVarint.readItf8 (v, 0)
      val (sp, p2) = CramVarint.readItf8 (v, p1)
      val (aspan, p3) = CramVarint.readItf8 (v, p2)
      val (nRec, p4) = CramVarint.readItf8Int (v, p3)
      val maxRecs = limIntOpt (#maxCramSliceRecords limits)
      val () =
        if nRec < 0 orelse nRec > maxRecs then
          fail (BioError.LimitExceeded, "CRAM-SLICE-LIMIT", "CRAM slice record count exceeds maxCramSliceRecords")
        else ()
      val (rc64, p5) = CramVarint.readLtf8 (v, p4)
      val (nBlk, p6) = CramVarint.readItf8Int (v, p5)
      val () =
        if nBlk < 0 orelse nBlk > 65536 then
          fail (BioError.LimitExceeded, "CRAM-BLK-COUNT", "CRAM slice block count invalid or too large")
        else ()
      val (nCid, p7) = CramVarint.readItf8Int (v, p6)
      val () =
        if nCid < 0 orelse nCid > 65536 then
          fail (BioError.LimitExceeded, "CRAM-CID-LIMIT", "CRAM slice content ID count too large")
        else ()
      fun readCids (i, p, acc) =
        if i >= nCid then (Vector.fromList (List.rev acc), p)
        else
          let val (c, p') = CramVarint.readItf8Int (v, p)
          in readCids (i + 1, p', c :: acc)
          end
      val (cids, p8) = readCids (0, p7, [])
      val (ebid, p9) = CramVarint.readItf8Int (v, p8)
      val () =
        if p9 + 16 > Word8Vector.length v then
          fail (BioError.Format, "CRAM-SLICE-TRUNC", "truncated CRAM slice MD5")
        else ()
      val md5 = Word8VectorSlice.vector (Word8VectorSlice.slice (v, p9, SOME 16))
    in
      {
        refId = int32ToInt ("CRAM-SLICE-RID", rid),
        alignStart = Int64.fromLarge (Int32.toLarge sp),
        alignSpan = Int64.fromLarge (Int32.toLarge aspan),
        nRecords = nRec,
        recCounter = rc64,
        nBlocks = nBlk,
        contentIds = cids,
        refBaseId = ebid,
        md5 = md5
      }
    end

  (* ---- Aux Tag Decoding ---- *)

  fun hexByteVal c =
    if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
    else if c >= #"a" andalso c <= #"f" then 10 + Char.ord c - Char.ord #"a"
    else if c >= #"A" andalso c <= #"F" then 10 + Char.ord c - Char.ord #"A"
    else fail (BioError.Format, "CRAM-AUX-HEX", "invalid hex char in H tag")

  fun decodeHexString (s : string) : Word8Vector.vector =
    let
      val n = String.size s
      val () =
        if n mod 2 <> 0 then fail (BioError.Format, "CRAM-AUX-HEX", "odd length hex string in H tag")
        else ()
      val out = Word8Array.array (n div 2, Word8.fromInt 0)
      fun loop i =
        if i >= n div 2 then ()
        else
          let
            val hi = hexByteVal (String.sub (s, 2 * i))
            val lo = hexByteVal (String.sub (s, 2 * i + 1))
          in
            Word8Array.update (out, i, Word8.fromInt (hi * 16 + lo));
            loop (i + 1)
          end
    in
      loop 0;
      Word8Array.vector out
    end

  fun encodeHexString (v : Word8Vector.vector) : string =
    let
      val hex = "0123456789ABCDEF"
      val n = Word8Vector.length v
      val chars = List.tabulate (n * 2, fn i =>
        let
          val b = Word8.toInt (Word8Vector.sub (v, i div 2))
          val nib = if i mod 2 = 0 then b div 16 else b mod 16
        in
          String.sub (hex, nib)
        end)
    in
      String.implode chars
    end

  fun stripTrailingNul (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
    in
      if n > 0 andalso Word8.toInt (Word8Vector.sub (v, n - 1)) = 0 then
        Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME (n - 1)))
      else
        v
    end

  fun decodeAuxValue (tp : char, raw : Word8Vector.vector) : BioSam.aux_value =
    let
      val len = Word8Vector.length raw
      fun u8 i = Word8.toInt (Word8Vector.sub (raw, i))
      fun u16Le i = u8 i + 256 * u8 (i + 1)
      fun i16Le i =
        let val u = u16Le i
        in if u >= 32768 then u - 65536 else u
        end
      fun u32Le i = #1 (CramVarint.readU32Le (raw, i))
      fun i32Le i = #1 (CramVarint.readI32Le (raw, i))
    in
      case tp of
          #"A" =>
            if len < 1 then fail (BioError.Format, "CRAM-TAG-A", "empty A tag")
            else BioSam.AuxChar (Char.chr (u8 0))
        | #"c" =>
            if len < 1 then fail (BioError.Format, "CRAM-TAG-c", "empty c tag")
            else let val x = u8 0 in BioSam.AuxInt (Int64.fromInt (if x >= 128 then x - 256 else x)) end
        | #"C" =>
            if len < 1 then fail (BioError.Format, "CRAM-TAG-C", "empty C tag")
            else BioSam.AuxInt (Int64.fromInt (u8 0))
        | #"s" =>
            if len < 2 then fail (BioError.Format, "CRAM-TAG-s", "short s tag")
            else BioSam.AuxInt (Int64.fromInt (i16Le 0))
        | #"S" =>
            if len < 2 then fail (BioError.Format, "CRAM-TAG-S", "short S tag")
            else BioSam.AuxInt (Int64.fromInt (u16Le 0))
        | #"i" =>
            if len < 4 then fail (BioError.Format, "CRAM-TAG-i", "short i tag")
            else BioSam.AuxInt (Int64.fromLarge (Int32.toLarge (i32Le 0)))
        | #"I" =>
            if len < 4 then fail (BioError.Format, "CRAM-TAG-I", "short I tag")
            else BioSam.AuxInt (Int64.fromLarge (Word32.toLargeInt (u32Le 0)))
        | #"f" =>
            if len < 4 then fail (BioError.Format, "CRAM-TAG-f", "short f tag")
            else BioSam.AuxFloat (BinaryFloat.getF32LE (raw, 0))
        | #"Z" =>
            BioSam.AuxString (Byte.bytesToString (stripTrailingNul raw))
        | #"H" =>
            BioSam.AuxHex (decodeHexString (Byte.bytesToString (stripTrailingNul raw)))
        | #"B" =>
            if len < 5 then fail (BioError.Format, "CRAM-TAG-B", "short B array tag")
            else
              let
                val subTp = Char.chr (u8 0)
                val cnt =
                  Word32.toInt (u32Le 1)
                  handle Overflow => fail (BioError.LimitExceeded, "CRAM-TAG-B", "B array count overflow")
                val elemSize =
                  case subTp of
                      #"c" => 1 | #"C" => 1
                    | #"s" => 2 | #"S" => 2
                    | #"i" => 4 | #"I" => 4 | #"f" => 4
                    | _ => fail (BioError.Format, "CRAM-TAG-B", "invalid B array element type")
                val () =
                  if cnt < 0 orelse
                     IntInf.> (IntInf.+ (IntInf.fromInt 5, IntInf.* (IntInf.fromInt cnt, IntInf.fromInt elemSize)),
                               IntInf.fromInt len) then
                    fail (BioError.Format, "CRAM-TAG-B", "B array count exceeds payload size")
                  else ()
                val arr =
                  case subTp of
                      #"c" => BioSam.ArrI8 (Vector.tabulate (cnt, fn k => let val x = u8 (5 + k) in if x >= 128 then x - 256 else x end))
                    | #"C" => BioSam.ArrU8 (Word8Vector.tabulate (cnt, fn k => Word8Vector.sub (raw, 5 + k)))
                    | #"s" => BioSam.ArrI16 (Vector.tabulate (cnt, fn k => i16Le (5 + 2 * k)))
                    | #"S" => BioSam.ArrU16 (Vector.tabulate (cnt, fn k => u16Le (5 + 2 * k)))
                    | #"i" => BioSam.ArrI32 (Vector.tabulate (cnt, fn k => i32Le (5 + 4 * k)))
                    | #"I" => BioSam.ArrU32 (Vector.tabulate (cnt, fn k => u32Le (5 + 4 * k)))
                    | #"f" => BioSam.ArrF32 (Vector.tabulate (cnt, fn k => BinaryFloat.getF32LE (raw, 5 + 4 * k)))
                    | _ => fail (BioError.Format, "CRAM-TAG-B", "invalid B array element type")
              in
                BioSam.AuxArray arr
              end
        | _ => fail (BioError.Format, "CRAM-TAG", "unsupported CRAM aux tag type")
    end

  (* ---- Reference Resolution & MD5 ---- *)

  fun resolveRefSpan (
        refSrc : ref_source,
        refCache : (int * BioSeq.seq) option ref,
        hdr : BioSam.header,
        refId : int,
        startOneBased : Int64.int,
        spanLen : Int64.int,
        embVecOpt : Word8Vector.vector option,
        expectedMd5 : Word8Vector.vector,
        verifyMd5 : bool,
        mode : BioError.parse_mode
      ) : string option =
    let
      val isZeroMd5 =
        let
          fun checkZero i =
            if i >= 16 then true
            else if Word8.toInt (Word8Vector.sub (expectedMd5, i)) <> 0 then false
            else checkZero (i + 1)
        in
          Word8Vector.length expectedMd5 = 16 andalso checkZero 0
        end
      val needMd5 = verifyMd5 andalso not isZeroMd5 andalso refId >= 0 andalso spanLen > 0
      fun verifyBytes (rawStr : string) =
        if needMd5 then
          let
            val upperStr = String.map Char.toUpper rawStr
            val digest = Md5.digest (Byte.stringToBytes upperStr)
          in
            if digest <> expectedMd5 then
              fail (BioError.ReferenceMismatch, "CRAM-REF-MD5", "CRAM slice reference MD5 mismatch")
            else
              SOME upperStr
          end
        else
          SOME (String.map Char.toUpper rawStr)
    in
      case embVecOpt of
          SOME ev => verifyBytes (Byte.bytesToString ev)
        | NONE =>
            if refId < 0 orelse spanLen <= 0 then NONE
            else if refId >= Vector.length (#refSeqs hdr) then
              fail (BioError.Format, "CRAM-REF-ID", "slice refId out of SAM header range")
            else
              let
                val sq = Vector.sub (#refSeqs hdr, refId)
                val chrom = #name sq
                val start0 = if startOneBased < 1 then 0 else startOneBased - 1
                val stop0 = Int64.min (#length sq, start0 + spanLen)
                val span = BioCoord.fromZeroHalfOpen { start = start0, stop = stop0 }
              in
                case refSrc of
                    IndexedFasta idx =>
                      let
                        val reg = BioCoord.makeRegion { chrom = chrom, span = span, strand = BioCoord.Plus }
                        val seq = BioFasta.fetch (idx, reg)
                      in
                        verifyBytes (BioSeq.toString seq)
                      end
                  | RefResolver resolver =>
                      let
                        val fullSeq =
                          case !refCache of
                              SOME (cid, cs) => if cid = refId then cs else
                                (case resolver (chrom, #md5 sq) of
                                     SOME s => (refCache := SOME (refId, s); s)
                                   | NONE => fail (BioError.ReferenceMismatch, "CRAM-NO-REF", "RefResolver returned NONE for " ^ chrom))
                            | NONE =>
                                (case resolver (chrom, #md5 sq) of
                                     SOME s => (refCache := SOME (refId, s); s)
                                   | NONE => fail (BioError.ReferenceMismatch, "CRAM-NO-REF", "RefResolver returned NONE for " ^ chrom))
                        val s0 = int64ToInt ("CRAM-REF-OFF", start0)
                        val slen = int64ToInt ("CRAM-REF-LEN", stop0 - start0)
                        val sub =
                          if s0 + slen > BioSeq.length fullSeq then
                            fail (BioError.ReferenceMismatch, "CRAM-REF-SHORT", "resolved reference shorter than CRAM slice")
                          else
                            BioSeq.slice (fullSeq, s0, slen)
                      in
                        verifyBytes (BioSeq.toString sub)
                      end
                  | NoReference =>
                      if needMd5 then
                        fail (BioError.ReferenceMismatch, "CRAM-NO-REF", "no reference provided for CRAM slice")
                      else
                        case mode of
                            BioError.Strict => NONE
                          | BioError.Lenient => NONE
              end
    end

  (* ---- Slice Record Decoding ---- *)

  fun pushCigarRev (op1, accRev) =
    case accRev of
        [] => [op1]
      | (op2 :: tl) =>
          (case (op2, op1) of
               (BioSam.Match a, BioSam.Match b) => BioSam.Match (a + b) :: tl
             | (BioSam.Ins a, BioSam.Ins b) => BioSam.Ins (a + b) :: tl
             | (BioSam.Del a, BioSam.Del b) => BioSam.Del (a + b) :: tl
             | (BioSam.RefSkip a, BioSam.RefSkip b) => BioSam.RefSkip (a + b) :: tl
             | (BioSam.SoftClip a, BioSam.SoftClip b) => BioSam.SoftClip (a + b) :: tl
             | (BioSam.HardClip a, BioSam.HardClip b) => BioSam.HardClip (a + b) :: tl
             | (BioSam.Pad a, BioSam.Pad b) => BioSam.Pad (a + b) :: tl
             | (BioSam.SeqMatch a, BioSam.SeqMatch b) => BioSam.SeqMatch (a + b) :: tl
             | (BioSam.SeqDiff a, BioSam.SeqDiff b) => BioSam.SeqDiff (a + b) :: tl
             | _ => op1 :: accRev)

  type partial_rec = {
    qname : string,
    flag : Word16.word,
    cf : int,
    refId : int option,
    pos : BioCoord.pos option,
    mapq : int option,
    cigar : BioSam.cigar_op list,
    mateRefId : int option,
    matePos : BioCoord.pos option,
    tlen : Int64.int,
    nf : int option,
    seq : BioSeq.seq option,
    qual : BioSeq.qual option,
    aux : BioSam.aux_tag list
  }

  fun decodeSliceRecords (
        cfg : read_config,
        hdr : BioSam.header,
        ch : comp_header,
        sh : slice_hdr,
        coreBytes : Word8Vector.vector,
        extBlocks : (int * raw_block) list,
        refCache : (int * BioSeq.seq) option ref
      ) : BioSam.record vector =
    let
      val limits = #limits cfg
      val nRec = #nRecords sh
      val maxRecs = limIntOpt (#maxCramSliceRecords limits)
      val () =
        if nRec > maxRecs then
          fail (BioError.LimitExceeded, "CRAM-SLICE-LIMIT", "slice record count exceeds maxCramSliceRecords")
        else ()
    in
      if nRec = 0 then Vector.fromList []
      else
        let
          (* Decompress external blocks into O(1) small-id table + IntMap fallback. *)
          val extSmall : ext_stream option array = Array.array (64, NONE)
          val extMap =
            List.foldl (fn ((cid, blk), m) =>
              let val st : ext_stream = { vec = decompressBlock limits blk, pos = ref 0 }
              in
                if cid >= 0 andalso cid < 64 then
                  (Array.update (extSmall, cid, SOME st); m)
                else
                  IntMap.insert (m, cid, st)
              end
            ) IntMap.empty extBlocks
          fun getExt cid =
            if cid >= 0 andalso cid < 64 then
              case Array.sub (extSmall, cid) of
                  SOME st => st
                | NONE => fail (BioError.Format, "CRAM-EXT-MISS", "missing CRAM external block cid " ^ Int.toString cid)
            else
              case IntMap.find (extMap, cid) of
                  SOME st => st
                | NONE => fail (BioError.Format, "CRAM-EXT-MISS", "missing CRAM external block cid " ^ Int.toString cid)
          val embVecOpt =
            if #refBaseId sh >= 0 then
              SOME (#vec (getExt (#refBaseId sh)))
            else NONE
          val singleRefStrOpt =
            if #refId sh >= 0 then
              resolveRefSpan (
                #reference cfg, refCache, hdr, #refId sh,
                #alignStart sh, #alignSpan sh, embVecOpt,
                #md5 sh, #verifySliceMd5 cfg, #mode cfg)
            else NONE
          fun getRefBase (recRefId, refPosOneBased : Int64.int) : char =
            if #refId sh >= 0 then
              case singleRefStrOpt of
                  SOME s =>
                    let val idx = int64ToInt ("CRAM-REFOFF", refPosOneBased - #alignStart sh)
                    in
                      if idx >= 0 andalso idx < String.size s then String.sub (s, idx)
                      else #"N"
                    end
                | NONE => #"N"
            else if recRefId >= 0 andalso recRefId < Vector.length (#refSeqs hdr) then
              case resolveRefSpan (
                     #reference cfg, refCache, hdr, recRefId,
                     refPosOneBased, 1, NONE, Word8Vector.fromList [],
                     false, #mode cfg) of
                  SOME s => if String.size s > 0 then String.sub (s, 0) else #"N"
                | NONE => #"N"
            else #"N"
          val ctx : codec_ctx = {
            core = BitReader.fromVector (BitReader.MsbFirst, coreBytes),
            getExt = getExt
          }
          fun req (NONE, name) = fail (BioError.Format, "CRAM-DS-MISS", "missing CRAM data series " ^ name)
            | req (SOME c, _) = c
          val tagCodecMap =
            List.foldl (fn ((k, c), m) => IntMap.insert (m, k, c)) IntMap.empty (#tags ch)
          fun getTagCodec tk =
            case IntMap.find (tagCodecMap, tk) of
                SOME c => c
              | NONE => fail (BioError.Format, "CRAM-TE-MISS", "missing CRAM tag encoding")
          val rgVec = Vector.fromList (#readGroups hdr)
          val bfC = req (#bf ch, "BF")
          val cfC = req (#cf ch, "CF")
          val rlC = req (#rl ch, "RL")
          val apC = req (#ap ch, "AP")
          val rgC = req (#rg ch, "RG")
          val partials = Array.array (nRec, {
            qname = "*", flag = 0w0, cf = 0, refId = NONE, pos = NONE,
            mapq = NONE, cigar = [], mateRefId = NONE, matePos = NONE,
            tlen = 0, nf = NONE, seq = NONE, qual = NONE, aux = []
          })
          val prevPosRef = ref (#alignStart sh)
          val recNumRef = ref (#recCounter sh)
          val maxSeq = limInfOpt (#maxSequenceBytes limits)
          val maxRec = limInfOpt (#maxRecordBytes limits)
          val maxAux = limIntOpt (#maxAuxTags limits)
          fun decodeOne i =
            if i >= nRec then ()
            else
              let
                val bfInt = decodeInt ctx bfC
                val flag = Word16.fromInt (bfInt mod 65536)
                val cf = decodeInt ctx cfC
                val isUnmapped = Word16.andb (flag, BioSam.flagUnmapped) <> 0w0
                val recRefId =
                  if #refId sh = ~2 then decodeInt ctx (req (#ri ch, "RI"))
                  else #refId sh
                val rl = decodeInt ctx rlC
                val () =
                  if rl < 0 orelse rl > maxSeq then
                    fail (BioError.LimitExceeded, "CRAM-RL-LIMIT", "read length invalid or exceeds maxSequenceBytes")
                  else ()
                val apVal = Int64.fromInt (decodeInt ctx apC)
                val pos1 =
                  if #apDelta ch then !prevPosRef + apVal
                  else apVal
                val () = prevPosRef := pos1
                val rgId = decodeInt ctx rgC
                val qname =
                  if #preserveReadNames ch then
                    let
                      val rnBytes = decodeBytes (ctx, maxRec) (req (#rn ch, "RN"))
                    in
                      Byte.bytesToString (stripTrailingNul rnBytes)
                    end
                  else
                    let val rn = !recNumRef
                    in
                      recNumRef := rn + 1;
                      Int64.toString rn
                    end
                val hasDownstream = ((cf div 4) mod 2) = 1
                val isDetached = ((cf div 2) mod 2) = 1
                val preserveQual = (cf mod 2) = 1
                val noSeq = ((cf div 8) mod 2) = 1
                val (mfOpt, mateRefIdOpt, matePosOpt, tlenVal, nfOpt) =
                  if isDetached then
                    let
                      val mf = decodeInt ctx (req (#mf ch, "MF"))
                      val ns = decodeInt ctx (req (#ns ch, "NS"))
                      val np = decodeInt ctx (req (#np ch, "NP"))
                      val ts = decodeInt ctx (req (#ts ch, "TS"))
                      val mRef = if ns < 0 then NONE else SOME ns
                      val mPos = if np <= 0 then NONE else SOME (BioCoord.posFromOne (Int64.fromInt np))
                    in
                      (SOME mf, mRef, mPos, Int64.fromInt ts, NONE)
                    end
                  else if hasDownstream then
                    let val nf = decodeInt ctx (req (#nf ch, "NF"))
                    in (NONE, NONE, NONE, 0, SOME nf)
                    end
                  else (NONE, NONE, NONE, 0, NONE)
                val flagWithMate =
                  case mfOpt of
                      NONE => flag
                    | SOME mf =>
                        let
                          val f1 = if (mf mod 2) = 1 then Word16.orb (flag, BioSam.flagMateReverse) else flag
                          val f2 = if ((mf div 2) mod 2) = 1 then Word16.orb (f1, BioSam.flagMateUnmapped) else f1
                        in
                          f2
                        end
                (* Tags via TL *)
                val tlIdx = decodeInt ctx (req (#tl ch, "TL"))
                val tagDefs =
                  if tlIdx < 0 orelse tlIdx >= Vector.length (#tagDict ch) then []
                  else Vector.sub (#tagDict ch, tlIdx)
                val rgTag =
                  if rgId >= 0 andalso rgId < Vector.length rgVec then
                    let val rg = Vector.sub (rgVec, rgId)
                    in [("RG", BioSam.AuxString (#id rg))]
                    end
                  else []
                val decodedTags =
                  List.map (fn (nm, tp) =>
                    let
                      val tk =
                        Char.ord (String.sub (nm, 0)) * 65536 +
                        Char.ord (String.sub (nm, 1)) * 256 +
                        Char.ord tp
                      val bc = getTagCodec tk
                      val rawVal = decodeBytes (ctx, maxRec) bc
                    in
                      (nm, decodeAuxValue (tp, rawVal))
                    end
                  ) tagDefs
                val allAux = rgTag @ decodedTags
                val () =
                  if List.length allAux > maxAux then
                    fail (BioError.LimitExceeded, "CRAM-AUX-LIMIT", "aux tag count exceeds maxAuxTags")
                  else ()
                (* Sequence, CIGAR, MAPQ, Qual *)
                val (mapqOpt, cigarOps, seqOpt, qualOpt) =
                  if not isUnmapped then
                    let
                      val nFeat = decodeInt ctx (req (#fnCod ch, "FN"))
                      val () =
                        if nFeat < 0 orelse nFeat - 1024 > maxSeq then
                          fail (BioError.LimitExceeded, "CRAM-FEAT-LIMIT", "CRAM feature count exceeds limit")
                        else ()
                      val seqArr = CharArray.array (rl, #"N")
                      val qualArr = Array.array (rl, 255)
                      val cigarRev = ref []
                      val seqPosRef = ref 0 (* 0-based position in read *)
                      val refPosRef = ref pos1 (* 1-based position on reference *)
                      val prevFpRef = ref 0
                      fun copyRefRun n =
                        if n <= 0 then ()
                        else
                          let
                            val sp = !seqPosRef
                            val rp = !refPosRef
                            fun loop k =
                              if k >= n then ()
                              else
                                (if sp + k < rl then
                                   CharArray.update (seqArr, sp + k, getRefBase (recRefId, rp + Int64.fromInt k))
                                 else ();
                                 loop (k + 1))
                          in
                            loop 0;
                            seqPosRef := sp + n;
                            refPosRef := rp + Int64.fromInt n;
                            cigarRev := pushCigarRev (BioSam.Match n, !cigarRev)
                          end
                      fun featLoop k =
                        if k >= nFeat then ()
                        else
                          let
                            val fc = Char.chr (Word8.toInt (decodeByte ctx (req (#fc ch, "FC"))))
                            val fpDelta = decodeInt ctx (req (#fp ch, "FP"))
                            val () =
                              if fpDelta < 0 orelse fpDelta > rl + 1 - !prevFpRef then
                                fail (BioError.Format, "CRAM-FEAT-POS", "CRAM feature position out of read bounds")
                              else ()
                            val fPos1 = !prevFpRef + fpDelta
                            val () = prevFpRef := fPos1
                            val targetPos0 = fPos1 - 1
                            val () =
                              if targetPos0 < 0 orelse targetPos0 > rl then
                                fail (BioError.Format, "CRAM-FEAT-POS", "CRAM feature position out of read bounds")
                              else ()
                            val gap = targetPos0 - !seqPosRef
                            val () = if gap > 0 then copyRefRun gap else ()
                          in
                            case fc of
                                #"B" =>
                                  let
                                    val base = Char.chr (Word8.toInt (decodeByte ctx (req (#ba ch, "BA"))))
                                    val qv = Word8.toInt (decodeByte ctx (req (#qs ch, "QS")))
                                    val sp = !seqPosRef
                                  in
                                    if sp >= rl then
                                      fail (BioError.Format, "CRAM-FEAT-BOUNDS", "CRAM B feature extends past read length")
                                    else
                                      (CharArray.update (seqArr, sp, base);
                                       Array.update (qualArr, sp, qv);
                                       seqPosRef := sp + 1;
                                       refPosRef := !refPosRef + 1;
                                       cigarRev := pushCigarRev (BioSam.Match 1, !cigarRev))
                                  end
                              | #"X" =>
                                  let
                                    val code = Word8.toInt (decodeByte ctx (req (#bs ch, "BS")))
                                    val sp = !seqPosRef
                                    val rp = !refPosRef
                                    val rb = getRefBase (recRefId, rp)
                                    val rIdx = baseToIdx rb
                                    val base = Array.sub (Array.sub (#sm ch, rIdx), code mod 4)
                                  in
                                    if sp >= rl then
                                      fail (BioError.Format, "CRAM-FEAT-BOUNDS", "CRAM X feature extends past read length")
                                    else
                                      (CharArray.update (seqArr, sp, base);
                                       seqPosRef := sp + 1;
                                       refPosRef := rp + 1;
                                       cigarRev := pushCigarRev (BioSam.Match 1, !cigarRev))
                                  end
                              | #"I" =>
                                  let
                                    val insBytes = decodeBytes (ctx, maxSeq) (req (#inCod ch, "IN"))
                                    val ilen = Word8Vector.length insBytes
                                    val sp = !seqPosRef
                                    val () =
                                      if ilen > rl - sp then
                                        fail (BioError.Format, "CRAM-FEAT-BOUNDS", "CRAM I feature extends past read length")
                                      else ()
                                    fun copyI j =
                                      if j >= ilen then ()
                                      else
                                        (CharArray.update (seqArr, sp + j, Char.chr (Word8.toInt (Word8Vector.sub (insBytes, j))));
                                         copyI (j + 1))
                                  in
                                    copyI 0;
                                    seqPosRef := sp + ilen;
                                    if ilen > 0 then cigarRev := pushCigarRev (BioSam.Ins ilen, !cigarRev) else ()
                                  end
                              | #"i" =>
                                  let
                                    val base = Char.chr (Word8.toInt (decodeByte ctx (req (#ba ch, "BA"))))
                                    val sp = !seqPosRef
                                  in
                                    if sp >= rl then
                                      fail (BioError.Format, "CRAM-FEAT-BOUNDS", "CRAM i feature extends past read length")
                                    else
                                      (CharArray.update (seqArr, sp, base);
                                       seqPosRef := sp + 1;
                                       cigarRev := pushCigarRev (BioSam.Ins 1, !cigarRev))
                                  end
                              | #"D" =>
                                  let val dlen = decodeInt ctx (req (#dl ch, "DL"))
                                  in
                                    if dlen <= 0 then
                                      fail (BioError.Format, "CRAM-FEAT-LEN", "non-positive CRAM D feature length")
                                    else
                                      (refPosRef := !refPosRef + Int64.fromInt dlen;
                                       cigarRev := pushCigarRev (BioSam.Del dlen, !cigarRev))
                                  end
                              | #"N" =>
                                  let val nlen = decodeInt ctx (req (#rs ch, "RS"))
                                  in
                                    if nlen <= 0 then
                                      fail (BioError.Format, "CRAM-FEAT-LEN", "non-positive CRAM N feature length")
                                    else
                                      (refPosRef := !refPosRef + Int64.fromInt nlen;
                                       cigarRev := pushCigarRev (BioSam.RefSkip nlen, !cigarRev))
                                  end
                              | #"S" =>
                                  let
                                    val scBytes = decodeBytes (ctx, maxSeq) (req (#sc ch, "SC"))
                                    val slen = Word8Vector.length scBytes
                                    val sp = !seqPosRef
                                    val () =
                                      if slen > rl - sp then
                                        fail (BioError.Format, "CRAM-FEAT-BOUNDS", "CRAM S feature extends past read length")
                                      else ()
                                    fun copyS j =
                                      if j >= slen then ()
                                      else
                                        (CharArray.update (seqArr, sp + j, Char.chr (Word8.toInt (Word8Vector.sub (scBytes, j))));
                                         copyS (j + 1))
                                  in
                                    copyS 0;
                                    seqPosRef := sp + slen;
                                    if slen > 0 then cigarRev := pushCigarRev (BioSam.SoftClip slen, !cigarRev) else ()
                                  end
                              | #"H" =>
                                  let val hlen = decodeInt ctx (req (#hc ch, "HC"))
                                  in
                                    if hlen <= 0 then
                                      fail (BioError.Format, "CRAM-FEAT-LEN", "non-positive CRAM H feature length")
                                    else
                                      cigarRev := pushCigarRev (BioSam.HardClip hlen, !cigarRev)
                                  end
                              | #"P" =>
                                  let val plen = decodeInt ctx (req (#pd ch, "PD"))
                                  in
                                    if plen <= 0 then
                                      fail (BioError.Format, "CRAM-FEAT-LEN", "non-positive CRAM P feature length")
                                    else
                                      cigarRev := pushCigarRev (BioSam.Pad plen, !cigarRev)
                                  end
                              | #"b" =>
                                  let
                                    val bbBytes = decodeBytes (ctx, maxSeq) (req (#bb ch, "BB"))
                                    val blen = Word8Vector.length bbBytes
                                    val sp = !seqPosRef
                                    val () =
                                      if blen > rl - sp then
                                        fail (BioError.Format, "CRAM-FEAT-BOUNDS", "CRAM b feature extends past read length")
                                      else ()
                                    fun copyB j =
                                      if j >= blen then ()
                                      else
                                        (CharArray.update (seqArr, sp + j, Char.chr (Word8.toInt (Word8Vector.sub (bbBytes, j))));
                                         copyB (j + 1))
                                  in
                                    copyB 0;
                                    seqPosRef := sp + blen;
                                    refPosRef := !refPosRef + Int64.fromInt blen;
                                    if blen > 0 then cigarRev := pushCigarRev (BioSam.Match blen, !cigarRev) else ()
                                  end
                              | #"Q" =>
                                  let
                                    val qCod = case #qq ch of SOME c => c | NONE => req (#qs ch, "QS")
                                    val qv = Word8.toInt (decodeByte ctx qCod)
                                  in
                                    if targetPos0 >= 0 andalso targetPos0 < rl then
                                      Array.update (qualArr, targetPos0, qv)
                                    else ()
                                  end
                              | _ => fail (BioError.Unsupported, "CRAM-FEAT", "unsupported CRAM read feature " ^ String.str fc);
                            featLoop (k + 1)
                          end
                      val () = featLoop 0
                      val rem = rl - !seqPosRef
                      val () = if rem > 0 then copyRefRun rem else ()
                      val mqVal = decodeInt ctx (req (#mq ch, "MQ"))
                      val mqOpt = if mqVal = 255 orelse mqVal < 0 then NONE else SOME mqVal
                      val sqOpt =
                        if noSeq orelse rl = 0 then NONE
                        else SOME (BioSeq.fromString BioSeq.Dna (CharArray.vector seqArr))
                      val qlOpt =
                        if noSeq orelse rl = 0 then NONE
                        else if preserveQual then
                          let
                            val qsCod = req (#qs ch, "QS")
                            val all255 = ref true
                            val qv = Word8Vector.tabulate (rl, fn k =>
                              let val b = Word8.toInt (decodeByte ctx qsCod)
                              in
                                if b <> 255 then all255 := false else ();
                                Word8.fromInt (if b = 255 then 0 else Int.min (93, b))
                              end)
                          in
                            if !all255 then NONE else SOME (BioSeq.qualFromPhred qv)
                          end
                        else
                          let
                            val hasAny = ref false
                            val qv = Word8Vector.tabulate (rl, fn k =>
                              let val b = Array.sub (qualArr, k)
                              in
                                if b <> 255 then hasAny := true else ();
                                Word8.fromInt (if b = 255 then 0 else Int.min (93, b))
                              end)
                          in
                            if !hasAny then SOME (BioSeq.qualFromPhred qv) else NONE
                          end
                    in
                      (mqOpt, List.rev (!cigarRev), sqOpt, qlOpt)
                    end
                  else
                    let
                      val sqOpt =
                        if noSeq orelse rl = 0 then NONE
                        else
                          let
                            val baCod = req (#ba ch, "BA")
                            val bases = CharVector.tabulate (rl, fn _ =>
                              Char.chr (Word8.toInt (decodeByte ctx baCod)))
                          in
                            SOME (BioSeq.fromString BioSeq.Dna bases)
                          end
                      val qlOpt =
                        if noSeq orelse rl = 0 orelse not preserveQual then NONE
                        else
                          let
                            val qsCod = req (#qs ch, "QS")
                            val all255 = ref true
                            val qv = Word8Vector.tabulate (rl, fn _ =>
                              let val b = Word8.toInt (decodeByte ctx qsCod)
                              in
                                if b <> 255 then all255 := false else ();
                                Word8.fromInt (if b = 255 then 0 else Int.min (93, b))
                              end)
                          in
                            if !all255 then NONE else SOME (BioSeq.qualFromPhred qv)
                          end
                    in
                      (NONE, [], sqOpt, qlOpt)
                    end
                val refOpt = if recRefId < 0 then NONE else SOME recRefId
                val posOpt =
                  if pos1 <= 0 then NONE
                  else SOME (BioCoord.posFromOne pos1)
              in
                Array.update (partials, i, {
                  qname = qname,
                  flag = flagWithMate,
                  cf = cf,
                  refId = refOpt,
                  pos = posOpt,
                  mapq = mapqOpt,
                  cigar = cigarOps,
                  mateRefId = mateRefIdOpt,
                  matePos = matePosOpt,
                  tlen = tlenVal,
                  nf = nfOpt,
                  seq = seqOpt,
                  qual = qualOpt,
                  aux = allAux
                });
                decodeOne (i + 1)
              end
          val () = decodeOne 0
          (* Resolve downstream mate pointers (NF) within slice *)
          val recs = Array.tabulate (nRec, fn i =>
            let val pr = Array.sub (partials, i)
            in
              {
                qname = #qname pr,
                flag = #flag pr,
                refId = #refId pr,
                pos = #pos pr,
                mapq = #mapq pr,
                cigar = #cigar pr,
                mateRefId = #mateRefId pr,
                matePos = #matePos pr,
                tlen = #tlen pr,
                seq = #seq pr,
                qual = #qual pr,
                aux = #aux pr
              }
            end)
          fun resolveMates i =
            if i >= nRec then ()
            else
              let val pr = Array.sub (partials, i)
              in
                case #nf pr of
                    SOME nf =>
                      if nf >= 0 andalso nf < nRec - 1 - i then
                        let
                          val mateIdx = i + nf + 1
                          val r1 = Array.sub (recs, i)
                          val r2 = Array.sub (recs, mateIdx)
                          val f1 = #flag r1
                          val f2 = #flag r2
                          val f1' =
                            let
                              val a = if BioSam.hasFlag (f2, BioSam.flagUnmapped) then Word16.orb (f1, BioSam.flagMateUnmapped) else f1
                            in
                              if BioSam.hasFlag (f2, BioSam.flagReverse) then Word16.orb (a, BioSam.flagMateReverse) else a
                            end
                          val f2' =
                            let
                              val a = if BioSam.hasFlag (f1, BioSam.flagUnmapped) then Word16.orb (f2, BioSam.flagMateUnmapped) else f2
                            in
                              if BioSam.hasFlag (f1, BioSam.flagReverse) then Word16.orb (a, BioSam.flagMateReverse) else a
                            end
                          val tlen =
                            case (#refId r1, #pos r1, #refId r2, #pos r2) of
                                (SOME id1, SOME p1, SOME id2, SOME p2) =>
                                  if id1 = id2 then
                                    let
                                      val s1 = BioCoord.posToZero p1
                                      val e1 = s1 + BioSam.cigarRefLength (#cigar r1)
                                      val s2 = BioCoord.posToZero p2
                                      val e2 = s2 + BioSam.cigarRefLength (#cigar r2)
                                      val left = Int64.min (s1, s2)
                                      val right = Int64.max (e1, e2)
                                      val span = right - left
                                    in
                                      if s1 <= s2 then span else ~span
                                    end
                                  else 0
                              | _ => 0
                          val mateQname = if #preserveReadNames ch then #qname r2 else #qname r1
                        in
                          Array.update (recs, i, {
                            qname = #qname r1, flag = f1', refId = #refId r1, pos = #pos r1,
                            mapq = #mapq r1, cigar = #cigar r1,
                            mateRefId = #refId r2, matePos = #pos r2, tlen = tlen,
                            seq = #seq r1, qual = #qual r1, aux = #aux r1
                          });
                          Array.update (recs, mateIdx, {
                            qname = mateQname, flag = f2', refId = #refId r2, pos = #pos r2,
                            mapq = #mapq r2, cigar = #cigar r2,
                            mateRefId = #refId r1, matePos = #pos r1, tlen = ~tlen,
                            seq = #seq r2, qual = #qual r2, aux = #aux r2
                          })
                        end
                      else ()
                  | NONE => ();
                resolveMates (i + 1)
              end
          val () = resolveMates 0
        in
          Array.vector recs
        end
    end

  (* ---- Streaming Reader ---- *)

  type reader = {
    cfg : read_config,
    src : ByteSource.source,
    ver : version,
    hdr : BioSam.header,
    dataOffset : IntInf.int,
    curOffset : IntInf.int ref,
    eof : bool ref,
    closed : bool ref,
    refCache : (int * BioSeq.seq) option ref,
    sliceBuf : BioSam.record vector ref,
    sliceIdx : int ref,
    pendingSlices : slice_hdr list ref,
    curCompHdr : comp_header option ref,
    curContBytes : Word8Vector.vector ref,
    curContPos : int ref
  }

  fun readFileDef (src : ByteSource.source) : version * IntInf.int =
    let
      val magic = readSourceExact (src, 0, 26)
      val mStr = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (magic, 0, SOME 4)))
      val () =
        if mStr <> "CRAM" then
          fail (BioError.Format, "CRAM-MAGIC", "not a CRAM file")
        else ()
      val major = Word8.toInt (Word8Vector.sub (magic, 4))
      val minor = Word8.toInt (Word8Vector.sub (magic, 5))
      val ver =
        if major = 3 andalso minor = 0 then Cram3_0
        else if major = 3 andalso minor = 1 then Cram3_1
        else fail (BioError.Unsupported, "CRAM-VERSION", "unsupported CRAM version " ^ Int.toString major ^ "." ^ Int.toString minor)
    in
      (ver, 26)
    end

  fun readSamHeader (cfg : read_config, src : ByteSource.source, offRef : IntInf.int ref) : BioSam.header =
    let
      val limits = #limits cfg
      val chOpt = readContainerHeader (src, offRef, limits)
    in
      case chOpt of
          NONE => fail (BioError.Format, "CRAM-NO-HDR", "missing CRAM SAM header container")
        | SOME ch =>
            let
              val maxHdr = limInfOpt (#maxHeaderBytes limits)
              val () =
                if #clen ch > maxHdr then
                  fail (BioError.LimitExceeded, "CRAM-HDR-LIMIT", "CRAM SAM header container exceeds maxHeaderBytes")
                else ()
              val contBytes = readSourceExact (src, !offRef, #clen ch)
              val () = offRef := !offRef + IntInf.fromInt (#clen ch)
              val (blk, _) = readBlockHeaderFromVec (contBytes, 0, limits)
              val raw = decompressBlock limits blk
              val () =
                if Word8Vector.length raw < 4 then
                  fail (BioError.Format, "CRAM-HDR-TRUNC", "truncated CRAM SAM header block")
                else ()
              val (samLenW, _) = CramVarint.readU32Le (raw, 0)
              val samLen =
                Word32.toInt samLenW
                handle Overflow => fail (BioError.LimitExceeded, "CRAM-HDR-LIMIT", "SAM header length overflow")
              val () =
                if samLen < 0 orelse samLen > maxHdr orelse 4 + samLen > Word8Vector.length raw then
                  fail (BioError.LimitExceeded, "CRAM-HDR-LIMIT", "CRAM SAM header length invalid or exceeds maxHeaderBytes")
                else ()
              val samText = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (raw, 4, SOME samLen)))
            in
              BioSam.parseHeader { mode = #mode cfg, limits = limits } samText
            end
    end

  fun openReader (cfg : read_config) (src : ByteSource.source) : reader =
    wrapExn (fn () =>
      let
        val () = BioLimits.validate (#limits cfg)
        val (ver, off1) = readFileDef src
        val offRef = ref off1
        val hdr = readSamHeader (cfg, src, offRef)
      in
        {
          cfg = cfg,
          src = src,
          ver = ver,
          hdr = hdr,
          dataOffset = !offRef,
          curOffset = offRef,
          eof = ref false,
          closed = ref false,
          refCache = ref NONE,
          sliceBuf = ref (Vector.fromList []),
          sliceIdx = ref 0,
          pendingSlices = ref [],
          curCompHdr = ref NONE,
          curContBytes = ref (Word8Vector.fromList []),
          curContPos = ref 0
        }
      end)

  fun versionOf (r : reader) : version = #ver r
  fun headerOf (r : reader) : BioSam.header = #hdr r

  fun closeReader (r : reader) : unit =
    if !(#closed r) then ()
    else (#closed r := true; ByteSource.close (#src r))

  fun loadNextSlice (r : reader) : bool =
    if !(#eof r) then false
    else
      let
        val limits = #limits (#cfg r)
        val v = !(#curContBytes r)
        val p = !(#curContPos r)
      in
        if p < Word8Vector.length v then
          let
            val (hdrBlk, p1) = readBlockHeaderFromVec (v, p, limits)
          in
            if #ctype hdrBlk <> 2 then
              (#curContPos r := p1; loadNextSlice r)
            else
              let
                val shBytes = decompressBlock limits hdrBlk
                val sh = parseSliceHeader (shBytes, limits)
                val totalSub = #nBlocks sh
                fun readSliceBlks (i, q, coreOpt, extAcc) =
                  if i >= totalSub then (coreOpt, List.rev extAcc, q)
                  else
                    let
                      val (b, q') = readBlockHeaderFromVec (v, q, limits)
                    in
                      if #ctype b = 5 then
                        readSliceBlks (i + 1, q', SOME (decompressBlock limits b), extAcc)
                      else
                        readSliceBlks (i + 1, q', coreOpt, (#cid b, b) :: extAcc)
                    end
                val (coreOpt, extBlks, p2) = readSliceBlks (0, p1, NONE, [])
                val () = #curContPos r := p2
                val coreBytes =
                  case coreOpt of
                      SOME cb => cb
                    | NONE => Word8Vector.fromList []
                val ch =
                  case !(#curCompHdr r) of
                      SOME c => c
                    | NONE => fail (BioError.Format, "CRAM-NO-CH", "CRAM slice without compression header")
                val recs = decodeSliceRecords (#cfg r, #hdr r, ch, sh, coreBytes, extBlks, #refCache r)
              in
                #sliceBuf r := recs;
                #sliceIdx r := 0;
                if Vector.length recs = 0 then loadNextSlice r else true
              end
          end
        else
          case readContainerHeader (#src r, #curOffset r, limits) of
              NONE => (#eof r := true; false)
            | SOME chdr =>
                if isEofContainer chdr then
                  (#eof r := true; false)
                else if #nRecords chdr = 0 andalso #clen chdr = 0 then
                  loadNextSlice r
                else
                  let
                    val maxContInf =
                      case #maxRecordBytes limits of
                          NONE => IntInf.fromInt maxPlatformInt
                        | SOME m =>
                            let val mult = IntInf.fromInt (Int.min (32, Int.max (4, #nBlocks chdr)))
                            in m * mult + IntInf.fromInt 256
                            end
                    val () =
                      if IntInf.fromInt (#clen chdr) > maxContInf then
                        fail (BioError.LimitExceeded, "CRAM-CONT-LIMIT", "CRAM container size exceeds limits")
                      else ()
                    val cBytes = readSourceExact (#src r, !(#curOffset r), #clen chdr)
                    val () = #curOffset r := !(#curOffset r) + IntInf.fromInt (#clen chdr)
                    val (blk0, q0) = readBlockHeaderFromVec (cBytes, 0, limits)
                  in
                    if #ctype blk0 = 1 then
                      let
                        val chRaw = decompressBlock limits blk0
                        val compHdr = parseCompHeader (chRaw, limits)
                      in
                        #curCompHdr r := SOME compHdr;
                        #curContBytes r := cBytes;
                        #curContPos r := q0;
                        loadNextSlice r
                      end
                    else
                      (#curContBytes r := cBytes;
                       #curContPos r := 0;
                       loadNextSlice r)
                  end
      end

  fun nextRecord (r : reader) : BioSam.record option =
    wrapExn (fn () =>
      if !(#closed r) then
        fail (BioError.Io, "CRAM-CLOSED", "read on closed CRAM reader")
      else
        let
          val buf = !(#sliceBuf r)
          val idx = !(#sliceIdx r)
        in
          if idx < Vector.length buf then
            (#sliceIdx r := idx + 1; SOME (Vector.sub (buf, idx)))
          else if loadNextSlice r then
            nextRecord r
          else
            NONE
        end)

  fun queryRegion (r : reader, crai : BioIndex.crai, reg : BioCoord.region) : BioSam.record list =
    wrapExn (fn () =>
      let
        val () =
          if !(#closed r) then
            fail (BioError.Io, "CRAM-CLOSED", "queryRegion on closed CRAM reader")
          else ()
        val chrom = BioCoord.regionChrom reg
        val span = BioCoord.regionSpan reg
        val refId =
          case BioSam.findRefId (#hdr r, chrom) of
              SOME id => id
            | NONE => fail (BioError.Index, "CRAM-CONTIG", "unknown reference contig " ^ chrom)
        val entries = BioIndex.queryCrai (crai, refId, span)
        val limits = #limits (#cfg r)
        val qRange = BioCoord.toZeroHalfOpen span
        fun overlaps (item : BioSam.record) =
          case (#refId item, #pos item) of
              (SOME rid, SOME pos) =>
                if rid <> refId then false
                else
                  let
                    val s = BioCoord.posToZero pos
                    val rlen = BioSam.cigarRefLength (#cigar item)
                    val e = if rlen <= 0 then s + 1 else s + rlen
                  in
                    if #start qRange = #stop qRange then
                      s <= #start qRange andalso #start qRange < e
                    else
                      e > #start qRange andalso s < #stop qRange
                  end
            | _ => false
        fun scanEntries ([], acc) = List.rev acc
          | scanEntries (e :: es, acc) =
              let
                val offRef = ref (#containerOffset e)
              in
                case readContainerHeader (#src r, offRef, limits) of
                    NONE => scanEntries (es, acc)
                  | SOME chdr =>
                      if isEofContainer chdr then scanEntries (es, acc)
                      else
                        let
                          val maxContInf =
                            case #maxRecordBytes limits of
                                NONE => IntInf.fromInt maxPlatformInt
                              | SOME m =>
                                  let val mult = IntInf.fromInt (Int.min (32, Int.max (4, #nBlocks chdr)))
                                  in m * mult + IntInf.fromInt 256
                                  end
                          val () =
                            if IntInf.fromInt (#clen chdr) > maxContInf then
                              fail (BioError.LimitExceeded, "CRAM-CONT-LIMIT", "CRAM container size exceeds limits")
                            else ()
                          val cBytes = readSourceExact (#src r, !offRef, #clen chdr)
                          val (blk0, q0) = readBlockHeaderFromVec (cBytes, 0, limits)
                          val () =
                            if #ctype blk0 <> 1 then
                              fail (BioError.Format, "CRAM-IDX-CH", "expected compression header at container offset")
                            else ()
                          val compHdr = parseCompHeader (decompressBlock limits blk0, limits)
                          val slOff = intInfToInt ("CRAM-IDX-SLOFF", #sliceOffset e)
                          val pos0 = if slOff > 0 then slOff else q0
                          val () =
                            if slOff < 0 orelse pos0 >= Word8Vector.length cBytes then
                              fail (BioError.Index, "CRAM-IDX-SLOFF", "CRAI slice offset out of container bounds")
                            else ()
                          val (hdrBlk, p1) = readBlockHeaderFromVec (cBytes, pos0, limits)
                          val sh = parseSliceHeader (decompressBlock limits hdrBlk, limits)
                          val totalSub = #nBlocks sh
                          fun readBlks (i, q, coreOpt, extAcc) =
                            if i >= totalSub then (coreOpt, List.rev extAcc)
                            else
                              let val (b, q') = readBlockHeaderFromVec (cBytes, q, limits)
                              in
                                if #ctype b = 5 then
                                  readBlks (i + 1, q', SOME (decompressBlock limits b), extAcc)
                                else
                                  readBlks (i + 1, q', coreOpt, (#cid b, b) :: extAcc)
                              end
                          val (coreOpt, extBlks) = readBlks (0, p1, NONE, [])
                          val coreBytes = case coreOpt of SOME c => c | NONE => Word8Vector.fromList []
                          val recs = decodeSliceRecords (#cfg r, #hdr r, compHdr, sh, coreBytes, extBlks, #refCache r)
                          val matched =
                            Vector.foldl (fn (it, a) => if overlaps it then it :: a else a) acc recs
                        in
                          scanEntries (es, matched)
                        end
              end
      in
        scanEntries (entries, [])
      end)

  (* ---- buildCrai (O(1) memory header scan) ---- *)

  fun buildCrai (limits : BioLimits.limits) (src : ByteSource.source) : BioIndex.crai =
    wrapExn (fn () =>
      let
        val () = BioLimits.validate limits
        val totalSize = ByteSource.size src
        val maxRec = limInfOpt (#maxRecordBytes limits)
        val (_, off0) = readFileDef src
        val offRef = ref off0
        val hdrCfg : read_config = {
          reference = NoReference,
          verifySliceMd5 = false,
          mode = BioError.Strict,
          limits = limits
        }
        val _ = readSamHeader (hdrCfg, src, offRef)
        val entriesRev = ref []
        val countRef = ref 0
        fun skipBlockHeader (off : IntInf.int, contEnd : IntInf.int) : int * int * IntInf.int =
          let
            val avail = IntInf.toInt (IntInf.min (IntInf.fromInt 64, contEnd - off))
            val () =
              if avail < 2 then
                fail (BioError.Format, "CRAM-CRAI-TRUNC", "truncated CRAM block header during CRAI build")
              else ()
            val b = readSourceExact (src, off, avail)
            val ctype = Word8.toInt (Word8Vector.sub (b, 1))
            val (_, p1) = CramVarint.readItf8Int (b, 2)
            val (csize, p2) = CramVarint.readItf8Int (b, p1)
            val (usize, p3) = CramVarint.readItf8Int (b, p2)
            val () =
              if csize < 0 orelse usize < 0 then
                fail (BioError.Format, "CRAM-BLK-NEG", "negative CRAM block size")
              else ()
            val blkTotalInf = IntInf.+ (IntInf.fromInt p3, IntInf.+ (IntInf.fromInt csize, IntInf.fromInt 4))
            val nextOff = off + blkTotalInf
          in
            if nextOff > contEnd then
              fail (BioError.Format, "CRAM-CRAI-TRUNC", "CRAM block exceeds container end")
            else
              (ctype, intInfToInt ("CRAM-CRAI-BLK", blkTotalInf), nextOff)
          end
        fun scanCont () =
          let val contStart = !offRef
          in
            case readContainerHeader (src, offRef, limits) of
                NONE => ()
              | SOME chdr =>
                  if isEofContainer chdr then ()
                  else
                    let
                      val payloadStart = !offRef
                      val contEnd = payloadStart + IntInf.fromInt (#clen chdr)
                      val () =
                        if contEnd > totalSize then
                          fail (BioError.Format, "CRAM-TRUNCATED", "CRAM container extends past EOF")
                        else ()
                      fun scanAt pos =
                        if pos >= contEnd then ()
                        else
                          let
                            val probeLen = IntInf.toInt (IntInf.min (IntInf.fromInt 64, contEnd - pos))
                            val () =
                              if probeLen < 2 then
                                fail (BioError.Format, "CRAM-CRAI-TRUNC", "truncated CRAM block in container")
                              else ()
                            val hdrProbe = readSourceExact (src, pos, probeLen)
                            val meth = Word8.toInt (Word8Vector.sub (hdrProbe, 0))
                            val ctype = Word8.toInt (Word8Vector.sub (hdrProbe, 1))
                            val (_, p1) = CramVarint.readItf8Int (hdrProbe, 2)
                            val (csize, p2) = CramVarint.readItf8Int (hdrProbe, p1)
                            val (usize, p3) = CramVarint.readItf8Int (hdrProbe, p2)
                            val () =
                              if csize < 0 orelse usize < 0 then
                                fail (BioError.Format, "CRAM-BLK-NEG", "negative CRAM block size")
                              else ()
                            val blkTotalInf = IntInf.+ (IntInf.fromInt p3, IntInf.+ (IntInf.fromInt csize, IntInf.fromInt 4))
                            val blkEnd = pos + blkTotalInf
                            val () =
                              if blkEnd > contEnd then
                                fail (BioError.Format, "CRAM-CRAI-TRUNC", "CRAM block exceeds container end")
                              else ()
                          in
                            if ctype = 2 then
                              let
                                val () =
                                  if usize > maxRec orelse (csize > maxRec andalso csize - 64 > maxRec) then
                                    fail (BioError.LimitExceeded, "CRAM-BLK-LIMIT", "CRAM slice header block exceeds maxRecordBytes")
                                  else ()
                                val blkTotal = intInfToInt ("CRAM-CRAI-BLK", blkTotalInf)
                                val fullBlk = readSourceExact (src, pos, blkTotal)
                                val (crcW, _) = CramVarint.readU32Le (fullBlk, p3 + csize)
                                val calcCrc = CramVarint.crc32Slice (fullBlk, 0, p3 + csize)
                                val () =
                                  if crcW <> calcCrc then
                                    fail (BioError.Checksum, "CRAM-BLK-CRC", "CRAM slice header block CRC-32 mismatch")
                                  else ()
                                val blkPayload = Word8VectorSlice.vector (Word8VectorSlice.slice (fullBlk, p3, SOME csize))
                                val shRaw = decompressBlock limits {
                                  method = meth, ctype = ctype, cid = 0,
                                  csize = csize, usize = usize, payload = blkPayload
                                }
                                val sh = parseSliceHeader (shRaw, limits)
                                val sliceRel = pos - payloadStart
                                fun walkBlks (k, curPos) =
                                  if k >= #nBlocks sh then curPos
                                  else
                                    let val (_, _, nxt) = skipBlockHeader (curPos, contEnd)
                                    in walkBlks (k + 1, nxt)
                                    end
                                val sliceEnd = walkBlks (0, blkEnd)
                                val entry : BioIndex.crai_entry = {
                                  refId = #refId sh,
                                  alignStart = #alignStart sh,
                                  alignSpan = #alignSpan sh,
                                  containerOffset = contStart,
                                  sliceOffset = sliceRel,
                                  sliceLength = sliceEnd - pos
                                }
                              in
                                countRef := !countRef + 1;
                                if !countRef > limIntOpt (#maxIndexBins limits) then
                                  fail (BioError.LimitExceeded, "CRAM-CRAI-LIMIT", "CRAI entry count exceeds maxIndexBins")
                                else
                                  (entriesRev := entry :: !entriesRev;
                                   scanAt sliceEnd)
                              end
                            else
                              scanAt blkEnd
                          end
                    in
                      scanAt payloadStart;
                      offRef := contEnd;
                      scanCont ()
                    end
          end
      in
        scanCont ();
        { entries = Vector.fromList (List.rev (!entriesRev)) }
      end)

  (* ---- Streaming Writer ---- *)

  fun hasNulByte (s : string) : bool =
    let
      val n = String.size s
      fun loop i =
        if i >= n then false
        else if String.sub (s, i) = #"\000" then true
        else loop (i + 1)
    in
      loop 0
    end

  fun auxTagTypeAndBytes (nm : string, v : BioSam.aux_value) : char * Word8Vector.vector =
    let
      fun packU16 x =
        Word8Vector.fromList [Word8.fromInt (x mod 256), Word8.fromInt ((x div 256) mod 256)]
      fun packU32 w =
        let val b = ByteBuf.new 4
        in CramVarint.writeU32Le (b, w); ByteBuf.toVector b
        end
      fun packI32 x =
        let val b = ByteBuf.new 4
        in CramVarint.writeI32Le (b, x); ByteBuf.toVector b
        end
      val _ = nm
    in
      case v of
          BioSam.AuxChar c => (#"A", Word8Vector.fromList [Word8.fromInt (Char.ord c)])
        | BioSam.AuxInt x =>
            if x >= 0 andalso x <= 255 then
              (#"C", Word8Vector.fromList [Word8.fromInt (Int64.toInt x)])
            else if x >= ~128 andalso x <= 127 then
              (#"c", Word8Vector.fromList [Word8.fromInt (if x < 0 then 256 + Int64.toInt x else Int64.toInt x)])
            else if x >= 0 andalso x <= 65535 then
              (#"S", packU16 (Int64.toInt x))
            else if x >= ~32768 andalso x <= 32767 then
              (#"s", packU16 (let val xi = Int64.toInt x in if xi < 0 then 65536 + xi else xi end))
            else if x >= 0 andalso x <= 4294967295 then
              (#"I", packU32 (Word32.fromLargeInt (Int64.toLarge x)))
            else if x >= Int64.fromLarge (Int32.toLarge (valOf Int32.minInt)) andalso
                    x <= Int64.fromLarge (Int32.toLarge (valOf Int32.maxInt)) then
              (#"i", packI32 (Int32.fromLarge (Int64.toLarge x)))
            else
              fail (BioError.InvalidArgument, "CRAM-TAG-INT", "CRAM aux integer out of 32-bit range")
        | BioSam.AuxFloat r => (#"f", BinaryFloat.encodeF32 (Binary.LittleEndian, r))
        | BioSam.AuxString s =>
            if hasNulByte s then
              fail (BioError.InvalidArgument, "CRAM-TAG-NUL", "embedded NUL byte in CRAM Z tag")
            else
              let val b = ByteBuf.new (String.size s + 1)
              in ByteBuf.pushBytes (b, Byte.stringToBytes s); ByteBuf.pushByte (b, 0w0); (#"Z", ByteBuf.toVector b)
              end
        | BioSam.AuxHex hv =>
            let val s = encodeHexString hv
                val b = ByteBuf.new (String.size s + 1)
            in ByteBuf.pushBytes (b, Byte.stringToBytes s); ByteBuf.pushByte (b, 0w0); (#"H", ByteBuf.toVector b)
            end
        | BioSam.AuxArray arr =>
            let
              val (st, n, writeElem) =
                case arr of
                    BioSam.ArrI8 vec =>
                      (#"c", Vector.length vec, fn (b, i) =>
                        let val x = Vector.sub (vec, i)
                        in
                          if x < ~128 orelse x > 127 then
                            fail (BioError.InvalidArgument, "CRAM-TAG-B", "ArrI8 value out of range")
                          else
                            ByteBuf.pushByte (b, Word8.fromInt (if x < 0 then 256 + x else x))
                        end)
                  | BioSam.ArrU8 vec =>
                      (#"C", Word8Vector.length vec, fn (b, i) => ByteBuf.pushByte (b, Word8Vector.sub (vec, i)))
                  | BioSam.ArrI16 vec =>
                      (#"s", Vector.length vec, fn (b, i) =>
                        let val x = Vector.sub (vec, i)
                        in
                          if x < ~32768 orelse x > 32767 then
                            fail (BioError.InvalidArgument, "CRAM-TAG-B", "ArrI16 value out of range")
                          else
                            let val u = if x < 0 then 65536 + x else x
                            in ByteBuf.pushByte (b, Word8.fromInt (u mod 256));
                               ByteBuf.pushByte (b, Word8.fromInt ((u div 256) mod 256))
                            end
                        end)
                  | BioSam.ArrU16 vec =>
                      (#"S", Vector.length vec, fn (b, i) =>
                        let val u = Vector.sub (vec, i)
                        in
                          if u < 0 orelse u > 65535 then
                            fail (BioError.InvalidArgument, "CRAM-TAG-B", "ArrU16 value out of range")
                          else
                            (ByteBuf.pushByte (b, Word8.fromInt (u mod 256));
                             ByteBuf.pushByte (b, Word8.fromInt ((u div 256) mod 256)))
                        end)
                  | BioSam.ArrI32 vec =>
                      (#"i", Vector.length vec, fn (b, i) =>
                        CramVarint.writeI32Le (b, Vector.sub (vec, i)))
                  | BioSam.ArrU32 vec =>
                      (#"I", Vector.length vec, fn (b, i) =>
                        CramVarint.writeU32Le (b, Vector.sub (vec, i)))
                  | BioSam.ArrF32 vec =>
                      (#"f", Vector.length vec, fn (b, i) =>
                        ByteBuf.pushF32LE (b, Vector.sub (vec, i)))
              val b = ByteBuf.new (5 + n * 4)
              val () = ByteBuf.pushByte (b, Word8.fromInt (Char.ord st))
              val () = CramVarint.writeU32Le (b, Word32.fromInt n)
              fun loop i = if i >= n then () else (writeElem (b, i); loop (i + 1))
            in
              loop 0;
              (#"B", ByteBuf.toVector b)
            end
    end

  fun makeBlockBytes (method : int, ctype : int, cid : int, usize : int, payload : Word8Vector.vector) : Word8Vector.vector =
    let
      val b = ByteBuf.new (16 + Word8Vector.length payload)
      val () = ByteBuf.pushByte (b, Word8.fromInt method)
      val () = ByteBuf.pushByte (b, Word8.fromInt ctype)
      val () = CramVarint.writeItf8 (b, Int32.fromInt cid)
      val () = CramVarint.writeItf8 (b, Int32.fromInt (Word8Vector.length payload))
      val () = CramVarint.writeItf8 (b, Int32.fromInt usize)
      val () = ByteBuf.pushBytes (b, payload)
      val body = ByteBuf.toVector b
      val crc = CramVarint.crc32 body
    in
      CramVarint.writeU32Le (b, crc);
      ByteBuf.toVector b
    end

  fun makeContainerBytes (
        refId : int,
        alignStart : Int64.int,
        alignSpan : Int64.int,
        nRec : int,
        recCounter : Int64.int,
        bases : Int64.int,
        nBlocks : int,
        landmarks : int list,
        bodyBytes : Word8Vector.vector
      ) : Word8Vector.vector =
    let
      val hdr = ByteBuf.new 64
      val () = CramVarint.writeI32Le (hdr, Int32.fromInt (Word8Vector.length bodyBytes))
      val () = CramVarint.writeItf8 (hdr, Int32.fromInt refId)
      val () = CramVarint.writeItf8 (hdr, Int32.fromLarge (Int64.toLarge alignStart))
      val () = CramVarint.writeItf8 (hdr, Int32.fromLarge (Int64.toLarge alignSpan))
      val () = CramVarint.writeItf8 (hdr, Int32.fromInt nRec)
      val () = CramVarint.writeLtf8 (hdr, recCounter)
      val () = CramVarint.writeLtf8 (hdr, bases)
      val () = CramVarint.writeItf8 (hdr, Int32.fromInt nBlocks)
      val () = CramVarint.writeItf8 (hdr, Int32.fromInt (List.length landmarks))
      val () = List.app (fn l => CramVarint.writeItf8 (hdr, Int32.fromInt l)) landmarks
      val hdrVec = ByteBuf.toVector hdr
      val crc = CramVarint.crc32 hdrVec
    in
      CramVarint.writeU32Le (hdr, crc);
      ByteBuf.pushBytes (hdr, bodyBytes);
      ByteBuf.toVector hdr
    end

  fun compressBlockPayload (ver : version, prof : profile, cid : int, raw : Word8Vector.vector,
                            qsLensOpt : (int vector * bool vector) option,
                            rnNamesOpt : string vector option) : int * Word8Vector.vector =
    let
      val usize = Word8Vector.length raw
      fun tryBest (cands : (int * Word8Vector.vector) list) : int * Word8Vector.vector =
        List.foldl (fn ((m, v), (bm, bv)) =>
          if Word8Vector.length v < Word8Vector.length bv then (m, v) else (bm, bv)
        ) (0, raw) cands
    in
      if usize = 0 then (0, raw)
      else
        case (ver, prof) of
            (Cram3_0, ProfileFast) => (0, raw)
          | (Cram3_0, ProfileNormal) =>
              tryBest [
                (1, Gzip.compress Deflate.Default raw),
                (4, CramRans4x8.encode { order = 0 } raw)
              ]
          | (Cram3_0, ProfileSmall) =>
              tryBest [
                (1, Gzip.compress Deflate.Best raw),
                (2, Bzip2.compress 9 raw),
                (4, CramRans4x8.encode { order = 0 } raw),
                (4, CramRans4x8.encode { order = 1 } raw)
              ]
          | (Cram3_1, ProfileFast) =>
              tryBest [
                (5, CramRans16.encode { order = 0, n32 = false, rle = false, pack = true } raw)
              ]
          | (Cram3_1, ProfileNormal) =>
              let
                val c0 =
                  case (cid, rnNamesOpt) of
                      (11, SOME nms) => [(8, CramTok3.encode { useArith = false } nms)]
                    | _ => []
                val c1 = (5, CramRans16.encode { order = 0, n32 = false, rle = false, pack = true } raw)
                val c2 = (6, CramArith.encode { order = 0, rle = true, pack = true } raw)
              in
                tryBest (c0 @ [c1, c2])
              end
          | (Cram3_1, ProfileSmall) =>
              let
                val cRn =
                  case (cid, rnNamesOpt) of
                      (11, SOME nms) => [(8, CramTok3.encode { useArith = true } nms)]
                    | _ => []
                val cQs =
                  case (cid, qsLensOpt) of
                      (12, SOME (lens, revs)) =>
                        let
                          val expectedLen = Vector.foldl (op +) 0 lens
                        in
                          if Vector.length lens > 0 andalso expectedLen = usize then
                            [(7, CramFqzComp.encode { lengths = lens, revFlags = revs } raw)]
                          else []
                        end
                    | _ => []
                val cGen = [
                  (5, CramRans16.encode { order = 0, n32 = false, rle = false, pack = true } raw),
                  (6, CramArith.encode { order = 1, rle = true, pack = true } raw),
                  (3, Xz.compress Xz.defaultEncodeOptions raw)
                ]
              in
                tryBest (cRn @ cQs @ cGen)
              end
    end

  type writer = {
    cfg : write_config,
    hdr : BioSam.header,
    sink : ByteSink.sink,
    closed : bool ref,
    refCache : (int * BioSeq.seq) option ref,
    sliceBuf : BioSam.record list ref,
    sliceBufLen : int ref,
    recCounter : Int64.int ref,
    craiRev : BioIndex.crai_entry list ref
  }

  fun fetchRefString (cfg : write_config, hdr : BioSam.header, refCache : (int * BioSeq.seq) option ref,
                      refId : int, start1 : Int64.int, span : Int64.int) : string option =
    if refId < 0 orelse span <= 0 orelse refId >= Vector.length (#refSeqs hdr) then NONE
    else
      let
        val sq = Vector.sub (#refSeqs hdr, refId)
        val chrom = #name sq
        val start0 = if start1 < 1 then 0 else start1 - 1
        val stop0 = Int64.min (#length sq, start0 + span)
      in
        if stop0 <= start0 then NONE
        else
          case #reference cfg of
              NoReference => NONE
            | IndexedFasta idx =>
                let
                  val sp = BioCoord.fromZeroHalfOpen { start = start0, stop = stop0 }
                  val reg = BioCoord.makeRegion { chrom = chrom, span = sp, strand = BioCoord.Plus }
                in
                  SOME (String.map Char.toUpper (BioSeq.toString (BioFasta.fetch (idx, reg))))
                end
            | RefResolver resolver =>
                let
                  val fullSeqOpt =
                    case !refCache of
                        SOME (cid, cs) => if cid = refId then SOME cs else
                          (case resolver (chrom, #md5 sq) of
                               SOME s => (refCache := SOME (refId, s); SOME s)
                             | NONE => NONE)
                      | NONE =>
                          (case resolver (chrom, #md5 sq) of
                               SOME s => (refCache := SOME (refId, s); SOME s)
                             | NONE => NONE)
                in
                  case fullSeqOpt of
                      NONE => NONE
                    | SOME fs =>
                        let
                          val s0 = int64ToInt ("CRAM-WREF", start0)
                          val slen = int64ToInt ("CRAM-WREF", stop0 - start0)
                        in
                          if s0 + slen <= BioSeq.length fs then
                            SOME (String.map Char.toUpper (BioSeq.toString (BioSeq.slice (fs, s0, slen))))
                          else NONE
                        end
                end
      end

  fun flushSlice (w : writer) : unit =
    let
      val recs = List.rev (!(#sliceBuf w))
      val nRec = !(#sliceBufLen w)
      val () = #sliceBuf w := []
      val () = #sliceBufLen w := 0
    in
      if nRec = 0 then ()
      else
        let
          val cfg = #cfg w
          val hdr = #hdr w
          val ver = #version cfg
          val prof = #profile cfg
          (* Determine slice refId, alignStart, alignSpan *)
          val refIds = List.map #refId recs
          val firstRef = List.hd refIds
          val allSameRef = List.all (fn r => r = firstRef) refIds
          val sliceRefId =
            if not allSameRef then ~2
            else case firstRef of SOME r => r | NONE => ~1
          val (sliceStart, sliceSpan) =
            if sliceRefId < 0 then (0, 0)
            else
              let
                fun bounds ([], mnOpt, mxOpt) = (mnOpt, mxOpt)
                  | bounds ((it : BioSam.record) :: rest, mnOpt, mxOpt) =
                      case #pos it of
                          NONE => bounds (rest, mnOpt, mxOpt)
                        | SOME p =>
                            let
                              val s = BioCoord.posToOne p
                              val rlen = BioSam.cigarRefLength (#cigar it)
                              val e = s + (if rlen <= 0 then 1 else rlen) - 1
                              val mn' = case mnOpt of NONE => SOME s | SOME m => SOME (Int64.min (m, s))
                              val mx' = case mxOpt of NONE => SOME e | SOME m => SOME (Int64.max (m, e))
                            in
                              bounds (rest, mn', mx')
                            end
              in
                case bounds (recs, NONE, NONE) of
                    (SOME mn, SOME mx) => (mn, mx - mn + 1)
                  | _ => (0, 0)
              end
          val refStrOpt =
            if sliceRefId >= 0 andalso sliceSpan > 0 then
              fetchRefString (cfg, hdr, #refCache w, sliceRefId, sliceStart, sliceSpan)
            else NONE
          val sliceMd5 =
            case refStrOpt of
                SOME rs => Md5.digest (Byte.stringToBytes rs)
              | NONE => Word8Vector.tabulate (16, fn _ => 0w0)
          val ebid =
            if #embedReference cfg andalso isSome refStrOpt then 10 else ~1
          (* Build external stream buffers *)
          val bRN = ByteBuf.new 128
          val bQS = ByteBuf.new 256
          val bIN = ByteBuf.new 64
          val bSC = ByteBuf.new 64
          val bBF = ByteBuf.new 64
          val bCF = ByteBuf.new 64
          val bAP = ByteBuf.new 64
          val bRI = ByteBuf.new 64
          val bRL = ByteBuf.new 64
          val bNS = ByteBuf.new 64
          val bMF = ByteBuf.new 64
          val bTS = ByteBuf.new 64
          val bNP = ByteBuf.new 64
          val bRG = ByteBuf.new 64
          val bTL = ByteBuf.new 64
          val bFN = ByteBuf.new 64
          val bFC = ByteBuf.new 64
          val bFP = ByteBuf.new 64
          val bDL = ByteBuf.new 64
          val bMQ = ByteBuf.new 64
          val bBS = ByteBuf.new 64
          val bBA = ByteBuf.new 64
          val bBB = ByteBuf.new 64
          val bRS = ByteBuf.new 64
          val bPD = ByteBuf.new 64
          val bHC = ByteBuf.new 64
          val tagDictRev : (string * char) list list ref = ref []
          val tagDictMap : int StringMap.map ref = ref StringMap.empty
          val tagDictCount : int ref = ref 0
          val tagStreamsRev : (int * string * char * ByteBuf.t) list ref = ref []
          val tagStreamMap : ByteBuf.t IntMap.map ref = ref IntMap.empty
          fun tdKeyStr (td : (string * char) list) : string =
            String.concat (List.map (fn (nm, tp) => nm ^ String.str tp) td)
          fun findOrAddTd (td : (string * char) list) : int =
            let val key = tdKeyStr td
            in
              case StringMap.find (!tagDictMap, key) of
                  SOME idx => idx
                | NONE =>
                    let val idx = !tagDictCount
                    in
                      tagDictCount := idx + 1;
                      tagDictRev := td :: !tagDictRev;
                      tagDictMap := StringMap.insert (!tagDictMap, key, idx);
                      idx
                    end
            end
          fun getOrCreateTagBuf (tk : int, nm : string, tp : char) : ByteBuf.t =
            case IntMap.find (!tagStreamMap, tk) of
                SOME b => b
              | NONE =>
                  let val b = ByteBuf.new 64
                  in
                    tagStreamsRev := (tk, nm, tp, b) :: !tagStreamsRev;
                    tagStreamMap := IntMap.insert (!tagStreamMap, tk, b);
                    b
                  end
          val rgIdMap : int StringMap.map =
            let
              fun build (i, [], m) = m
                | build (i, (rg : BioSam.read_group) :: rgs, m) =
                    build (i + 1, rgs, StringMap.insertIfAbsent (m, #id rg, i))
            in
              build (0, #readGroups hdr, StringMap.empty)
            end
          fun findRgId (aux : BioSam.aux_tag list) : int * BioSam.aux_tag list =
            let
              fun findRg ([], acc) = (~1, List.rev acc)
                | findRg (("RG", BioSam.AuxString rgName) :: rest, acc) =
                    (case StringMap.find (rgIdMap, rgName) of
                         SOME idx => (idx, List.rev acc @ rest)
                       | NONE => (~1, List.rev acc @ (("RG", BioSam.AuxString rgName) :: rest)))
                | findRg (t :: rest, acc) = findRg (rest, t :: acc)
            in
              findRg (aux, [])
            end
          val prevApRef = ref sliceStart
          val basesCountRef = ref (0 : Int64.int)
          val rnListRev = ref []
          val qsLenListRev = ref []
          val qsRevFlagListRev = ref []
          fun encRecord (it : BioSam.record) =
            let
              val flag = #flag it
              val isUnmapped = Word16.andb (flag, BioSam.flagUnmapped) <> 0w0
              val isPaired = Word16.andb (flag, BioSam.flagPaired) <> 0w0
              val hasQual = isSome (#qual it)
              val hasSeq = isSome (#seq it)
              val seqStr = case #seq it of SOME s => BioSeq.toString s | NONE => ""
              val rl =
                if hasSeq then String.size seqStr
                else
                  let val ql = BioSam.cigarQueryLength (#cigar it)
                  in if ql > 0 then ql else 0
                  end
              val () = basesCountRef := !basesCountRef + Int64.fromInt rl
              val cf =
                1 + (* PRESERVE_QUAL *)
                (if isPaired then 2 else 0) + (* DETACHED *)
                (if not hasSeq then 8 else 0) (* NO_SEQ *)
              val () = CramVarint.writeItf8 (bBF, Int32.fromInt (Word16.toInt flag))
              val () = CramVarint.writeItf8 (bCF, Int32.fromInt cf)
              val () =
                if sliceRefId = ~2 then
                  CramVarint.writeItf8 (bRI, Int32.fromInt (case #refId it of SOME r => r | NONE => ~1))
                else ()
              val () = CramVarint.writeItf8 (bRL, Int32.fromInt rl)
              val pos1 = case #pos it of SOME p => BioCoord.posToOne p | NONE => 0
              val () =
                if sliceRefId >= 0 then
                  (CramVarint.writeItf8 (bAP, Int32.fromLarge (Int64.toLarge (pos1 - !prevApRef)));
                   prevApRef := pos1)
                else
                  CramVarint.writeItf8 (bAP, Int32.fromLarge (Int64.toLarge pos1))
              val (rgId, remAux) = findRgId (#aux it)
              val () = CramVarint.writeItf8 (bRG, Int32.fromInt rgId)
              val qname = #qname it
              val () =
                if hasNulByte qname then
                  fail (BioError.InvalidArgument, "CRAM-QNAME-NUL", "embedded NUL byte in CRAM read name")
                else ()
              val () = rnListRev := qname :: !rnListRev
              val () = ByteBuf.pushBytes (bRN, Byte.stringToBytes qname)
              val () = ByteBuf.pushByte (bRN, 0w0)
              val () =
                if isPaired then
                  let
                    val mf =
                      (if BioSam.hasFlag (flag, BioSam.flagMateReverse) then 1 else 0) +
                      (if BioSam.hasFlag (flag, BioSam.flagMateUnmapped) then 2 else 0)
                    val ns = case #mateRefId it of SOME m => m | NONE => ~1
                    val np = case #matePos it of SOME mp => int64ToInt ("CRAM-WNP", BioCoord.posToOne mp) | NONE => 0
                    val ts = int64ToInt ("CRAM-WTS", #tlen it)
                  in
                    CramVarint.writeItf8 (bMF, Int32.fromInt mf);
                    CramVarint.writeItf8 (bNS, Int32.fromInt ns);
                    CramVarint.writeItf8 (bNP, Int32.fromInt np);
                    CramVarint.writeItf8 (bTS, Int32.fromInt ts)
                  end
                else ()
              (* Encode aux tags *)
              val encodedTagPayloads =
                List.map (fn (nm, av) =>
                  let
                    val (tp, rawBytes) = auxTagTypeAndBytes (nm, av)
                    val tk =
                      Char.ord (String.sub (nm, 0)) * 65536 +
                      Char.ord (String.sub (nm, 1)) * 256 +
                      Char.ord tp
                  in
                    (tk, nm, tp, rawBytes)
                  end
                ) remAux
              val tdKey = List.map (fn (_, nm, tp, _) => (nm, tp)) encodedTagPayloads
              val tlIdx = findOrAddTd tdKey
              val () = CramVarint.writeItf8 (bTL, Int32.fromInt tlIdx)
              val () = List.app (fn (tk, nm, tp, rawBytes) =>
                let val tb = getOrCreateTagBuf (tk, nm, tp)
                in
                  if tp = #"Z" orelse tp = #"H" orelse tp = #"B" then
                    CramVarint.writeItf8 (tb, Int32.fromInt (Word8Vector.length rawBytes))
                  else ();
                  ByteBuf.pushBytes (tb, rawBytes)
                end
              ) encodedTagPayloads
              (* Encode features/bases and qualities *)
              val () =
                if not isUnmapped then
                  let
                    val featsRev = ref []
                    val seqPosRef = ref 0
                    val refPosRef = ref pos1
                    fun addFeat (fp1, fc, emitFn) = featsRev := (fp1, fc, emitFn) :: !featsRev
                    val recRefId = case #refId it of SOME r => r | NONE => ~1
                    val recRefStrOpt =
                      if recRefId = sliceRefId then refStrOpt else NONE
                    fun getRBase rp1 =
                      case recRefStrOpt of
                          SOME rs =>
                            let val idx = int64ToInt ("CRAM-WROFF", rp1 - sliceStart)
                            in
                              if idx >= 0 andalso idx < String.size rs then SOME (String.sub (rs, idx))
                              else NONE
                            end
                        | NONE => NONE
                    fun walkOp (op1 : BioSam.cigar_op) =
                      case op1 of
                          BioSam.Match n => walkAligned n
                        | BioSam.SeqMatch n => walkAligned n
                        | BioSam.SeqDiff n => walkAligned n
                        | BioSam.Ins n =>
                            let
                              val sp = !seqPosRef
                              val subStr = if hasSeq then String.substring (seqStr, sp, n) else String.implode (List.tabulate (n, fn _ => #"N"))
                            in
                              addFeat (sp + 1, #"I", fn () =>
                                (ByteBuf.pushBytes (bIN, Byte.stringToBytes subStr);
                                 ByteBuf.pushByte (bIN, 0w0)));
                              seqPosRef := sp + n
                            end
                        | BioSam.SoftClip n =>
                            let
                              val sp = !seqPosRef
                              val subStr = if hasSeq then String.substring (seqStr, sp, n) else String.implode (List.tabulate (n, fn _ => #"N"))
                            in
                              addFeat (sp + 1, #"S", fn () =>
                                (ByteBuf.pushBytes (bSC, Byte.stringToBytes subStr);
                                 ByteBuf.pushByte (bSC, 0w0)));
                              seqPosRef := sp + n
                            end
                        | BioSam.Del n =>
                            (addFeat (!seqPosRef + 1, #"D", fn () => CramVarint.writeItf8 (bDL, Int32.fromInt n));
                             refPosRef := !refPosRef + Int64.fromInt n)
                        | BioSam.RefSkip n =>
                            (addFeat (!seqPosRef + 1, #"N", fn () => CramVarint.writeItf8 (bRS, Int32.fromInt n));
                             refPosRef := !refPosRef + Int64.fromInt n)
                        | BioSam.HardClip n =>
                            addFeat (!seqPosRef + 1, #"H", fn () => CramVarint.writeItf8 (bHC, Int32.fromInt n))
                        | BioSam.Pad n =>
                            addFeat (!seqPosRef + 1, #"P", fn () => CramVarint.writeItf8 (bPD, Int32.fromInt n))
                    and walkAligned n =
                      if not hasSeq then
                        (seqPosRef := !seqPosRef + n;
                         refPosRef := !refPosRef + Int64.fromInt n)
                      else if isSome recRefStrOpt then
                        let
                          fun loop k =
                            if k >= n then ()
                            else
                              let
                                val sp = !seqPosRef
                                val rp = !refPosRef
                                val readB = Char.toUpper (String.sub (seqStr, sp))
                              in
                                case getRBase rp of
                                    SOME refB =>
                                      if readB <> refB then
                                        (case subCodeOptFor (refB, readB) of
                                             SOME code =>
                                               addFeat (sp + 1, #"X", fn () =>
                                                 ByteBuf.pushByte (bBS, Word8.fromInt code))
                                           | NONE =>
                                               let val bStr = String.str readB
                                               in
                                                 addFeat (sp + 1, #"b", fn () =>
                                                   (ByteBuf.pushBytes (bBB, Byte.stringToBytes bStr);
                                                    ByteBuf.pushByte (bBB, 0w0)))
                                               end)
                                      else ()
                                  | NONE =>
                                      let val bStr = String.str readB
                                      in
                                        addFeat (sp + 1, #"b", fn () =>
                                          (ByteBuf.pushBytes (bBB, Byte.stringToBytes bStr);
                                           ByteBuf.pushByte (bBB, 0w0)))
                                      end;
                                seqPosRef := sp + 1;
                                refPosRef := rp + 1;
                                loop (k + 1)
                              end
                        in
                          loop 0
                        end
                      else
                        let
                          val sp = !seqPosRef
                          val subStr = String.substring (seqStr, sp, n)
                        in
                          addFeat (sp + 1, #"b", fn () =>
                            (ByteBuf.pushBytes (bBB, Byte.stringToBytes subStr);
                             ByteBuf.pushByte (bBB, 0w0)));
                          seqPosRef := sp + n;
                          refPosRef := !refPosRef + Int64.fromInt n
                        end
                    val () = List.app walkOp (#cigar it)
                    val feats = List.rev (!featsRev)
                    val () = CramVarint.writeItf8 (bFN, Int32.fromInt (List.length feats))
                    val prevFp = ref 0
                    val () = List.app (fn (fp1, fc, emitFn) =>
                      (ByteBuf.pushByte (bFC, Word8.fromInt (Char.ord fc));
                       CramVarint.writeItf8 (bFP, Int32.fromInt (fp1 - !prevFp));
                       prevFp := fp1;
                       emitFn ())
                    ) feats
                    val mq = case #mapq it of SOME m => m | NONE => 255
                  in
                    CramVarint.writeItf8 (bMQ, Int32.fromInt mq)
                  end
                else
                  if hasSeq then
                    ByteBuf.pushBytes (bBA, Byte.stringToBytes seqStr)
                  else ()
              (* Quality scores *)
              val () =
                if hasSeq andalso rl > 0 then
                  (qsLenListRev := rl :: !qsLenListRev;
                   qsRevFlagListRev := BioSam.hasFlag (flag, BioSam.flagReverse) :: !qsRevFlagListRev;
                   case #qual it of
                       SOME q => ByteBuf.pushBytes (bQS, BioSeq.qualToPhred q)
                     | NONE =>
                         let fun fill i = if i >= rl then () else (ByteBuf.pushByte (bQS, 0wxff); fill (i + 1))
                         in fill 0
                         end)
                else ()
            in
              ()
            end
          val () = List.app encRecord recs
          (* Build Compression Header *)
          val chBuf = ByteBuf.new 512
          val pmBuf = ByteBuf.new 128
          val tdOut = ByteBuf.new 64
          val () = List.app (fn td =>
            (List.app (fn (nm, tp) =>
              (ByteBuf.pushByte (tdOut, Word8.fromInt (Char.ord (String.sub (nm, 0))));
               ByteBuf.pushByte (tdOut, Word8.fromInt (Char.ord (String.sub (nm, 1))));
               ByteBuf.pushByte (tdOut, Word8.fromInt (Char.ord tp)))
            ) td;
             ByteBuf.pushByte (tdOut, 0w0))
          ) (List.rev (!tagDictRev))
          val () = ByteBuf.pushByte (tdOut, 0w0)
          val tdVec = ByteBuf.toVector tdOut
          val () = CramVarint.writeItf8 (pmBuf, Int32.fromInt 5)
          val () = (ByteBuf.pushString (pmBuf, "RN"); ByteBuf.pushByte (pmBuf, 0w1))
          val () = (ByteBuf.pushString (pmBuf, "AP"); ByteBuf.pushByte (pmBuf, if sliceRefId >= 0 then 0w1 else 0w0))
          val () = (ByteBuf.pushString (pmBuf, "RR"); ByteBuf.pushByte (pmBuf, if isSome refStrOpt then 0w1 else 0w0))
          val () = (ByteBuf.pushString (pmBuf, "SM"); ByteBuf.pushBytes (pmBuf, defaultSmBytes ()))
          val () = (ByteBuf.pushString (pmBuf, "TD"); CramVarint.writeItf8 (pmBuf, Int32.fromInt (Word8Vector.length tdVec)); ByteBuf.pushBytes (pmBuf, tdVec))
          val pmVec = ByteBuf.toVector pmBuf
          val () = CramVarint.writeItf8 (chBuf, Int32.fromInt (Word8Vector.length pmVec))
          val () = ByteBuf.pushBytes (chBuf, pmVec)
          (* Data Series encodings *)
          val dsList = [
            ("BF", 1, 15), ("CF", 1, 16), ("RL", 1, 19), ("AP", 1, 17), ("RG", 1, 24),
            ("RN", 5, 11), ("MF", 1, 21), ("NS", 1, 20), ("NP", 1, 23), ("TS", 1, 22),
            ("TL", 1, 25), ("FN", 1, 26), ("FC", 1, 27), ("FP", 1, 28), ("BS", 1, 31),
            ("IN", 5, 13), ("SC", 5, 14), ("DL", 1, 29), ("BA", 1, 32), ("BB", 5, 33),
            ("QS", 1, 12), ("MQ", 1, 30), ("RI", 1, 18), ("RS", 1, 34), ("PD", 1, 35),
            ("HC", 1, 36)
          ]
          val dsBuf = ByteBuf.new 256
          val () = CramVarint.writeItf8 (dsBuf, Int32.fromInt (List.length dsList))
          val () = List.app (fn (ds, cod, cid) =>
            (ByteBuf.pushString (dsBuf, ds);
             CramVarint.writeItf8 (dsBuf, Int32.fromInt cod);
             let val args = ByteBuf.new 8
             in
               if cod = 5 then ByteBuf.pushByte (args, 0w0) else ();
               CramVarint.writeItf8 (args, Int32.fromInt cid);
               let val av = ByteBuf.toVector args
               in CramVarint.writeItf8 (dsBuf, Int32.fromInt (Word8Vector.length av));
                  ByteBuf.pushBytes (dsBuf, av)
               end
             end)
          ) dsList
          val dsVec = ByteBuf.toVector dsBuf
          val () = CramVarint.writeItf8 (chBuf, Int32.fromInt (Word8Vector.length dsVec))
          val () = ByteBuf.pushBytes (chBuf, dsVec)
          (* Tag encodings *)
          val tagsUsed = List.rev (!tagStreamsRev)
          val teBuf = ByteBuf.new 128
          val () = CramVarint.writeItf8 (teBuf, Int32.fromInt (List.length tagsUsed))
          val () = List.app (fn (tk, _, tp, _) =>
            let
              val () = CramVarint.writeItf8 (teBuf, Int32.fromInt tk)
              val () = CramVarint.writeItf8 (teBuf, Int32.fromInt 4) (* BYTE_ARRAY_LEN *)
              val args = ByteBuf.new 24
              val fixedLen =
                case tp of
                    #"A" => SOME 1 | #"c" => SOME 1 | #"C" => SOME 1
                  | #"s" => SOME 2 | #"S" => SOME 2
                  | #"i" => SOME 4 | #"I" => SOME 4 | #"f" => SOME 4
                  | _ => NONE
              val extArg = ByteBuf.new 8
              val () = CramVarint.writeItf8 (extArg, Int32.fromInt tk)
              val extArgVec = ByteBuf.toVector extArg
              val () =
                case fixedLen of
                    SOME fl =>
                      let
                        val hArg = ByteBuf.new 8
                      in
                        CramVarint.writeItf8 (hArg, Int32.fromInt 1);
                        CramVarint.writeItf8 (hArg, Int32.fromInt fl);
                        CramVarint.writeItf8 (hArg, Int32.fromInt 1);
                        CramVarint.writeItf8 (hArg, Int32.fromInt 0);
                        let val hv = ByteBuf.toVector hArg
                        in
                          CramVarint.writeItf8 (args, Int32.fromInt 3); (* HUFFMAN *)
                          CramVarint.writeItf8 (args, Int32.fromInt (Word8Vector.length hv));
                          ByteBuf.pushBytes (args, hv)
                        end
                      end
                  | NONE =>
                      (CramVarint.writeItf8 (args, Int32.fromInt 1); (* EXTERNAL *)
                       CramVarint.writeItf8 (args, Int32.fromInt (Word8Vector.length extArgVec));
                       ByteBuf.pushBytes (args, extArgVec))
              val () = CramVarint.writeItf8 (args, Int32.fromInt 1) (* val EXTERNAL *)
              val () = CramVarint.writeItf8 (args, Int32.fromInt (Word8Vector.length extArgVec))
              val () = ByteBuf.pushBytes (args, extArgVec)
              val av = ByteBuf.toVector args
            in
              CramVarint.writeItf8 (teBuf, Int32.fromInt (Word8Vector.length av));
              ByteBuf.pushBytes (teBuf, av)
            end
          ) tagsUsed
          val teVec = ByteBuf.toVector teBuf
          val () = CramVarint.writeItf8 (chBuf, Int32.fromInt (Word8Vector.length teVec))
          val () = ByteBuf.pushBytes (chBuf, teVec)
          val chRaw = ByteBuf.toVector chBuf
          val chBlk = makeBlockBytes (0, 1, 0, Word8Vector.length chRaw, chRaw)
          (* Assemble external blocks *)
          val rnVec = Vector.fromList (List.rev (!rnListRev))
          val qsLensVec = Vector.fromList (List.rev (!qsLenListRev))
          val qsRevsVec = Vector.fromList (List.rev (!qsRevFlagListRev))
          val extPairs = [
            (11, bRN), (12, bQS), (13, bIN), (14, bSC), (15, bBF),
            (16, bCF), (17, bAP), (18, bRI), (19, bRL), (20, bNS),
            (21, bMF), (22, bTS), (23, bNP), (24, bRG), (25, bTL),
            (26, bFN), (27, bFC), (28, bFP), (29, bDL), (30, bMQ),
            (31, bBS), (32, bBA), (33, bBB), (34, bRS), (35, bPD),
            (36, bHC)
          ] @ (List.map (fn (tk, _, _, b) => (tk, b)) tagsUsed)
          val nonEmptyExts = List.filter (fn (_, b) => ByteBuf.length b > 0) extPairs
          val embBlkOpt =
            if ebid >= 0 then
              case refStrOpt of
                  SOME rs =>
                    let val rv = Byte.stringToBytes rs
                        val (m, p) = compressBlockPayload (ver, prof, ebid, rv, NONE, NONE)
                    in SOME (ebid, makeBlockBytes (m, 4, ebid, Word8Vector.length rv, p))
                    end
                | NONE => NONE
            else NONE
          val extBlockBytes =
            List.map (fn (cid, b) =>
              let
                val raw = ByteBuf.toVector b
                val qsOpt = if cid = 12 then SOME (qsLensVec, qsRevsVec) else NONE
                val rnOpt = if cid = 11 then SOME rnVec else NONE
                val (m, p) = compressBlockPayload (ver, prof, cid, raw, qsOpt, rnOpt)
              in
                (cid, makeBlockBytes (m, 4, cid, Word8Vector.length raw, p))
              end
            ) nonEmptyExts
          val allExtBlocks =
            case embBlkOpt of
                SOME e => extBlockBytes @ [e]
              | NONE => extBlockBytes
          val extCids = List.map #1 allExtBlocks
          val coreBlk = makeBlockBytes (0, 5, 0, 0, Word8Vector.fromList [])
          val nSliceBlks = 1 + List.length allExtBlocks
          (* Slice Header *)
          val shBuf = ByteBuf.new 128
          val () = CramVarint.writeItf8 (shBuf, Int32.fromInt sliceRefId)
          val () = CramVarint.writeItf8 (shBuf, Int32.fromLarge (Int64.toLarge sliceStart))
          val () = CramVarint.writeItf8 (shBuf, Int32.fromLarge (Int64.toLarge sliceSpan))
          val () = CramVarint.writeItf8 (shBuf, Int32.fromInt nRec)
          val () = CramVarint.writeLtf8 (shBuf, !(#recCounter w))
          val () = CramVarint.writeItf8 (shBuf, Int32.fromInt nSliceBlks)
          val () = CramVarint.writeItf8 (shBuf, Int32.fromInt (List.length extCids))
          val () = List.app (fn c => CramVarint.writeItf8 (shBuf, Int32.fromInt c)) extCids
          val () = CramVarint.writeItf8 (shBuf, Int32.fromInt ebid)
          val () = ByteBuf.pushBytes (shBuf, sliceMd5)
          val shRaw = ByteBuf.toVector shBuf
          val shBlk = makeBlockBytes (0, 2, 0, Word8Vector.length shRaw, shRaw)
          val sliceOff = Word8Vector.length chBlk
          val sliceBuf = ByteBuf.new 512
          val () = ByteBuf.pushBytes (sliceBuf, shBlk)
          val () = ByteBuf.pushBytes (sliceBuf, coreBlk)
          val () = List.app (fn (_, bv) => ByteBuf.pushBytes (sliceBuf, bv)) allExtBlocks
          val sliceVec = ByteBuf.toVector sliceBuf
          val contBody = ByteBuf.new (sliceOff + Word8Vector.length sliceVec)
          val () = ByteBuf.pushBytes (contBody, chBlk)
          val () = ByteBuf.pushBytes (contBody, sliceVec)
          val contBodyVec = ByteBuf.toVector contBody
          val contVec = makeContainerBytes (
            sliceRefId, sliceStart, sliceSpan, nRec, !(#recCounter w), !basesCountRef,
            1 + 1 + nSliceBlks, [sliceOff], contBodyVec)
          val contStartPos = ByteSink.position (#sink w)
        in
          ByteSink.writeBytes (#sink w, contVec);
          if #buildCrai cfg then
            #craiRev w := {
              refId = sliceRefId,
              alignStart = sliceStart,
              alignSpan = sliceSpan,
              containerOffset = contStartPos,
              sliceOffset = IntInf.fromInt sliceOff,
              sliceLength = IntInf.fromInt (Word8Vector.length sliceVec)
            } :: !(#craiRev w)
          else ();
          #recCounter w := !(#recCounter w) + Int64.fromInt nRec
        end
    end

  fun openWriter (cfg : write_config) (hdr : BioSam.header, sink : ByteSink.sink) : writer =
    wrapExn (fn () =>
      let
        val () =
          if #recordsPerSlice cfg <= 0 orelse #slicesPerContainer cfg <= 0 then
            fail (BioError.InvalidArgument, "CRAM-WRITE-CFG", "recordsPerSlice and slicesPerContainer must be positive")
          else ()
        val minor = case #version cfg of Cram3_0 => 0 | Cram3_1 => 1
        val fileDef = ByteBuf.new 26
        val () = ByteBuf.pushString (fileDef, "CRAM")
        val () = ByteBuf.pushByte (fileDef, Word8.fromInt 3)
        val () = ByteBuf.pushByte (fileDef, Word8.fromInt minor)
        val () = ByteBuf.pushBytes (fileDef, Word8Vector.tabulate (20, fn _ => 0w0))
        val () = ByteSink.writeBytes (sink, ByteBuf.toVector fileDef)
        val samStr = BioSam.formatHeader hdr
        val samBytes = Byte.stringToBytes samStr
        val samLen = Word8Vector.length samBytes
        val hdrBlkRaw = ByteBuf.new (4 + samLen)
        val () = CramVarint.writeU32Le (hdrBlkRaw, Word32.fromInt samLen)
        val () = ByteBuf.pushBytes (hdrBlkRaw, samBytes)
        val hdrRawVec = ByteBuf.toVector hdrBlkRaw
        val hdrBlk = makeBlockBytes (0, 0, 0, Word8Vector.length hdrRawVec, hdrRawVec)
        val hdrCont = makeContainerBytes (0, 0, 0, 0, 0, 0, 1, [0], hdrBlk)
        val () = ByteSink.writeBytes (sink, hdrCont)
      in
        {
          cfg = cfg,
          hdr = hdr,
          sink = sink,
          closed = ref false,
          refCache = ref NONE,
          sliceBuf = ref [],
          sliceBufLen = ref 0,
          recCounter = ref 0,
          craiRev = ref []
        }
      end)

  fun writeRecord (w : writer, item : BioSam.record) : unit =
    wrapExn (fn () =>
      if !(#closed w) then
        fail (BioError.Io, "CRAM-CLOSED", "writeRecord on closed CRAM writer")
      else
        let
          val cur0 = !(#sliceBuf w)
          val () =
            case cur0 of
                prev :: _ =>
                  if (#sortOrder (#hdr w) = BioSam.SortCoordinate orelse #embedReference (#cfg w) orelse #buildCrai (#cfg w))
                     andalso #refId item <> #refId prev then
                    flushSlice w
                  else ()
              | [] => ()
          val cur = !(#sliceBuf w)
          val newLen = !(#sliceBufLen w) + 1
          val () = #sliceBuf w := item :: cur
          val () = #sliceBufLen w := newLen
        in
          if newLen >= #recordsPerSlice (#cfg w) then
            flushSlice w
          else ()
        end)

  fun finishWriter (w : writer) : BioIndex.crai option =
    wrapExn (fn () =>
      if !(#closed w) then
        fail (BioError.Io, "CRAM-CLOSED", "finishWriter on closed CRAM writer")
      else
        let
          val () = flushSlice w
          val eofBytes = Word8Vector.fromList [
            Word8.fromInt 0x0f, Word8.fromInt 0x00, Word8.fromInt 0x00, Word8.fromInt 0x00,
            Word8.fromInt 0xff, Word8.fromInt 0xff, Word8.fromInt 0xff, Word8.fromInt 0xff,
            Word8.fromInt 0x0f,
            Word8.fromInt 0xe0, Word8.fromInt 0x45, Word8.fromInt 0x4f, Word8.fromInt 0x46,
            Word8.fromInt 0x00, Word8.fromInt 0x00, Word8.fromInt 0x00, Word8.fromInt 0x00,
            Word8.fromInt 0x01, Word8.fromInt 0x00,
            Word8.fromInt 0x05, Word8.fromInt 0xbd, Word8.fromInt 0xd9, Word8.fromInt 0x4f,
            Word8.fromInt 0x00, Word8.fromInt 0x01, Word8.fromInt 0x00, Word8.fromInt 0x06,
            Word8.fromInt 0x06, Word8.fromInt 0x01, Word8.fromInt 0x00, Word8.fromInt 0x01,
            Word8.fromInt 0x00, Word8.fromInt 0x01, Word8.fromInt 0x00,
            Word8.fromInt 0xee, Word8.fromInt 0x63, Word8.fromInt 0x01, Word8.fromInt 0x4b
          ]
        in
          ByteSink.writeBytes (#sink w, eofBytes);
          ByteSink.flush (#sink w);
          ByteSink.close (#sink w);
          #closed w := true;
          if #buildCrai (#cfg w) then
            SOME { entries = Vector.fromList (List.rev (!(#craiRev w))) }
          else
            NONE
        end)
end
