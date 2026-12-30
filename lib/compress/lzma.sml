(* LZMA1 compression and bounded decompression for raw streams, standalone
   `.lzma` (`LZMA_Alone`), 7z Method `03 01 01`, and PKWARE APPNOTE section 5.8
   ZIP Method 14, built over internal `LzmaCore` (docs/plans/lib/7zip.md, M2).

   Implements: LZMA *)
structure Lzma :> LZMA =
struct
  type props = LzmaCore.props

  val defaultProps : props = {
    lc = 3,
    lp = 0,
    pb = 2,
    dictSize = 1048576
  }

  val defaultMaxDictSize = 67108864

  type encode_options = {
    props : props,
    level : Deflate.level,
    writeEndMarker : bool
  }

  val defaultEncodeOptions : encode_options = {
    props = defaultProps,
    level = Deflate.Default,
    writeEndMarker = true
  }

  type decode_options = {
    maxOutput : IntInf.int option,
    maxDictSize : int option,
    uncompressedSize : IntInf.int option
  }

  val defaultDecodeOptions : decode_options = {
    maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput),
    maxDictSize = SOME defaultMaxDictSize,
    uncompressedSize = NONE
  }

  fun fail (code, message, byteOffset) =
    raise Deflate.CompressError {code = code, message = message, byteOffset = byteOffset}

  val encodePropsByte = LzmaCore.encodePropsByte
  val decodePropsByte = LzmaCore.decodePropsByte

  fun encodeProps5 ({lc, lp, pb, dictSize} : props) : Word8Vector.vector =
    let
      val d = LzmaCore.validateEncodeProps {lc = lc, lp = lp, pb = pb, dictSize = dictSize}
      val b = ByteBuf.new 5
    in
      ByteBuf.pushByte (b, encodePropsByte {lc = lc, lp = lp, pb = pb});
      ByteBuf.pushU32LE (b, Word32.fromInt d);
      ByteBuf.toVector b
    end

  fun decodeProps5 (v : Word8Vector.vector) : props =
    if Word8Vector.length v <> 5 then
      fail ("LZMA-HEADER", "LZMA 5-byte property header must be exactly 5 bytes", 0)
    else
      let
        val {lc, lp, pb} = decodePropsByte (Word8Vector.sub (v, 0))
        val rawW = Binary.getU32LE (v, 1)
        val rawInf = Word32.toLargeInt rawW
        val d =
          case Int.maxInt of
            SOME m =>
              if IntInf.> (rawInf, IntInf.fromInt m) then m
              else IntInf.toInt rawInf
          | NONE => IntInf.toInt rawInf
      in {lc = lc, lp = lp, pb = pb, dictSize = d} end

  fun validateDecodeOpts ({maxOutput, maxDictSize, uncompressedSize} : decode_options) =
    (case maxOutput of
       SOME m => if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative maxOutput limit", 0) else ()
     | NONE => ();
     case maxDictSize of
       SOME m => if m < 0 then fail ("INVALID-LIMIT", "negative maxDictSize limit", 0) else ()
     | NONE => ();
     case uncompressedSize of
       SOME u => if IntInf.< (u, 0) then fail ("INVALID-LIMIT", "negative uncompressedSize", 0) else ()
     | NONE => ())

  fun checkDeclaredUncomp (uncompOpt : IntInf.int option, maxOutOpt : IntInf.int option, errOff : int) =
    case (uncompOpt, maxOutOpt) of
      (SOME u, SOME m) =>
        if IntInf.> (u, m) then
          fail ("OUTPUT-LIMIT", "LZMA declared uncompressed size exceeds maxOutput limit", errOff)
        else ()
    | _ => ()

  fun decodeRawCore (lc, lp, pb, dictSize, opts : decode_options, srcVec, baseOff, len) =
    let
      val () = validateDecodeOpts opts
      val () = checkDeclaredUncomp (#uncompressedSize opts, #maxOutput opts, baseOff)
      val ds = LzmaCore.newDecState dictSize
      val () = LzmaCore.setProps (ds, {lc = lc, lp = lp, pb = pb})
      val () = LzmaCore.resetState ds
    in
      LzmaCore.decodeChunkInto (ds, srcVec, baseOff, len, #uncompressedSize opts, #maxOutput opts, IntInf.fromInt 0, false)
    end

  fun compressRaw (opts : encode_options) (data : Word8Vector.vector) : Word8Vector.vector =
    LzmaCore.encodeSpan {
      props = #props opts,
      level = #level opts,
      writeEndMarker = #writeEndMarker opts,
      input = data,
      startPos = 0,
      posBias = IntInf.fromInt 0
    }

  fun decompressRawSlice (p : props, opts : decode_options) (sl : Word8VectorSlice.slice) =
    let
      val () = validateDecodeOpts opts
      val dictSize = LzmaCore.checkDictCapInf (IntInf.fromInt (#dictSize p), #maxDictSize opts, 0)
      val (srcVec, baseOff, len) = Word8VectorSlice.base sl
    in
      decodeRawCore (#lc p, #lp p, #pb p, dictSize, opts, srcVec, baseOff, len)
    end

  fun compressAlone (opts : encode_options) (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val {lc, lp, pb, dictSize} = #props opts
      val dictSize = LzmaCore.validateEncodeProps (#props opts)
      val propByte = encodePropsByte {lc = lc, lp = lp, pb = pb}
      val body = compressRaw opts data
      val out = ByteBuf.new (13 + Word8Vector.length body)
    in
      ByteBuf.pushByte (out, propByte);
      ByteBuf.pushU32LE (out, Word32.fromInt dictSize);
      ByteBuf.pushU64LE (out, IntInf.fromInt (Word8Vector.length data));
      ByteBuf.pushBytes (out, body);
      ByteBuf.toVector out
    end

  val unknownSize64 : IntInf.int =
    IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w64), IntInf.fromInt 1)

  fun decompressAloneSlice (opts : decode_options) (sl : Word8VectorSlice.slice) =
    let
      val () = validateDecodeOpts opts
      val (srcVec, baseOff, len) = Word8VectorSlice.base sl
      val () = if len < 13 then fail ("TRUNCATED", "truncated .lzma header", baseOff) else ()
      val {lc, lp, pb} = decodePropsByte (Word8Vector.sub (srcVec, baseOff))
      val rawDictW = Binary.getU32LE (srcVec, baseOff + 1)
      val dictSize = LzmaCore.checkDictCap (rawDictW, #maxDictSize opts, baseOff + 1)
      val hdrSize = Binary.getU64LE (srcVec, baseOff + 5)
      val uncompOpt = if hdrSize = unknownSize64 then #uncompressedSize opts else SOME hdrSize
      val () = checkDeclaredUncomp (uncompOpt, #maxOutput opts, baseOff + 5)
      val effOpts : decode_options = {maxOutput = #maxOutput opts, maxDictSize = #maxDictSize opts, uncompressedSize = uncompOpt}
      val {data, consumed} = decodeRawCore (lc, lp, pb, dictSize, effOpts, srcVec, baseOff + 13, len - 13)
    in {data = data, consumed = 13 + consumed} end

  fun decompressAloneWith (opts : decode_options) (data : Word8Vector.vector) : Word8Vector.vector =
    #data (decompressAloneSlice opts (Word8VectorSlice.full data))

  fun decompressAlone (data : Word8Vector.vector) : Word8Vector.vector =
    decompressAloneWith defaultDecodeOptions data

  fun compressZip (opts : encode_options) (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val {lc, lp, pb, dictSize} = #props opts
      val dictSize = LzmaCore.validateEncodeProps (#props opts)
      val propByte = encodePropsByte {lc = lc, lp = lp, pb = pb}
      val body = compressRaw opts data
      val out = ByteBuf.new (9 + Word8Vector.length body)
    in
      ByteBuf.pushByte (out, 0w19);
      ByteBuf.pushByte (out, 0w0);
      ByteBuf.pushU16LE (out, 5);
      ByteBuf.pushByte (out, propByte);
      ByteBuf.pushU32LE (out, Word32.fromInt dictSize);
      ByteBuf.pushBytes (out, body);
      ByteBuf.toVector out
    end

  fun decompressZipSlice (opts : decode_options) (sl : Word8VectorSlice.slice) =
    let
      val () = validateDecodeOpts opts
      val (srcVec, baseOff, len) = Word8VectorSlice.base sl
      val () = if len < 9 then fail ("TRUNCATED", "truncated ZIP LZMA header", baseOff) else ()
      val propSize = Binary.getU16LE (srcVec, baseOff + 2)
      val () = if propSize <> 5 then fail ("LZMA-HEADER", "unsupported ZIP LZMA properties size (expected 5)", baseOff + 2) else ()
      val {lc, lp, pb} = decodePropsByte (Word8Vector.sub (srcVec, baseOff + 4))
      val rawDictW = Binary.getU32LE (srcVec, baseOff + 5)
      val dictSize = LzmaCore.checkDictCap (rawDictW, #maxDictSize opts, baseOff + 5)
      val () = checkDeclaredUncomp (#uncompressedSize opts, #maxOutput opts, baseOff)
      val {data, consumed} = decodeRawCore (lc, lp, pb, dictSize, opts, srcVec, baseOff + 9, len - 9)
    in {data = data, consumed = 9 + consumed} end

  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  datatype inf_stage =
      StZipHdr of Word8Array.array * int ref
    | StAloneHdr of Word8Array.array * int ref
    | StStream of LzmaCore.stream_dec
    | StDone

  type inflater = {
    opts : decode_options,
    stage : inf_stage ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  val decompressWith = decompressAloneWith

  fun newZipInflater opts : inflater =
    (validateDecodeOpts opts;
     {opts = opts,
      stage = ref (StZipHdr (Word8Array.array (9, 0w0), ref 0)),
      totalIn = ref (IntInf.fromInt 0),
      totalOut = ref (IntInf.fromInt 0),
      finished = ref false})

  fun newAloneInflater opts : inflater =
    (validateDecodeOpts opts;
     {opts = opts,
      stage = ref (StAloneHdr (Word8Array.array (13, 0w0), ref 0)),
      totalIn = ref (IntInf.fromInt 0),
      totalOut = ref (IntInf.fromInt 0),
      finished = ref false})

  fun newRawInflater (p : props, opts : decode_options) : inflater =
    let
      val () = validateDecodeOpts opts
      val dictSize = LzmaCore.checkDictCapInf (IntInf.fromInt (#dictSize p), #maxDictSize opts, 0)
      val () = checkDeclaredUncomp (#uncompressedSize opts, #maxOutput opts, 0)
      val ds = LzmaCore.newDecState dictSize
      val () = LzmaCore.setProps (ds, {lc = #lc p, lp = #lp p, pb = #pb p})
      val () = LzmaCore.resetState ds
      val sd = LzmaCore.newStreamDec (ds, #uncompressedSize opts, #maxOutput opts)
    in
      {opts = opts,
       stage = ref (StStream sd),
       totalIn = ref (IntInf.fromInt 0),
       totalOut = ref (IntInf.fromInt 0),
       finished = ref false}
    end

  fun inflaterStats (inf : inflater) : stats =
    {totalIn = !(#totalIn inf), totalOut = !(#totalOut inf), finished = !(#finished inf)}

  fun inflateInto (inf : inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit) =
    if !(#finished inf) then {consumed = 0, finished = true}
    else
      let
        val (srcVec, baseOff, sliceLen) = Word8VectorSlice.base sl
        val stopOff = baseOff + sliceLen
        val pos = ref baseOff
        val opts = #opts inf

        fun run () =
          case !(#stage inf) of
            StDone => ()
          | StZipHdr (hdr, hLenR) =>
              let
                val cur = !hLenR
                val take = Int.min (9 - cur, stopOff - !pos)
                val () =
                  if take > 0 then
                    (Word8ArraySlice.copyVec {
                       src = Word8VectorSlice.slice (srcVec, !pos, SOME take),
                       dst = hdr,
                       di = cur
                     };
                     pos := !pos + take;
                     hLenR := cur + take)
                  else ()
              in
                if !hLenR = 9 then
                  let
                    val propSize = Binary.getU16LEArr (hdr, 2)
                    val () =
                      if propSize <> 5 then
                        fail ("LZMA-HEADER", "unsupported ZIP LZMA properties size (expected 5)", 2)
                      else ()
                    val {lc, lp, pb} = decodePropsByte (Word8Array.sub (hdr, 4))
                    val rawDictW = Binary.getU32LEArr (hdr, 5)
                    val dictSize = LzmaCore.checkDictCap (rawDictW, #maxDictSize opts, 5)
                    val () = checkDeclaredUncomp (#uncompressedSize opts, #maxOutput opts, 0)
                    val ds = LzmaCore.newDecState dictSize
                    val () = LzmaCore.setProps (ds, {lc = lc, lp = lp, pb = pb})
                    val () = LzmaCore.resetState ds
                    val sd = LzmaCore.newStreamDec (ds, #uncompressedSize opts, #maxOutput opts)
                  in
                    #stage inf := StStream sd;
                    run ()
                  end
                else ()
              end
          | StAloneHdr (hdr, hLenR) =>
              let
                val cur = !hLenR
                val take = Int.min (13 - cur, stopOff - !pos)
                val () =
                  if take > 0 then
                    (Word8ArraySlice.copyVec {
                       src = Word8VectorSlice.slice (srcVec, !pos, SOME take),
                       dst = hdr,
                       di = cur
                     };
                     pos := !pos + take;
                     hLenR := cur + take)
                  else ()
              in
                if !hLenR = 13 then
                  let
                    val {lc, lp, pb} = decodePropsByte (Word8Array.sub (hdr, 0))
                    val rawDictW = Binary.getU32LEArr (hdr, 1)
                    val dictSize = LzmaCore.checkDictCap (rawDictW, #maxDictSize opts, 1)
                    val hdrSize = Binary.getU64LEArr (hdr, 5)
                    val uncompOpt = if hdrSize = unknownSize64 then #uncompressedSize opts else SOME hdrSize
                    val () = checkDeclaredUncomp (uncompOpt, #maxOutput opts, 5)
                    val ds = LzmaCore.newDecState dictSize
                    val () = LzmaCore.setProps (ds, {lc = lc, lp = lp, pb = pb})
                    val () = LzmaCore.resetState ds
                    val sd = LzmaCore.newStreamDec (ds, uncompOpt, #maxOutput opts)
                  in
                    #stage inf := StStream sd;
                    run ()
                  end
                else ()
              end
          | StStream sd =>
              let
                val {consumed, emitted, finished} =
                  LzmaCore.feedStreamDec (sd, srcVec, !pos, stopOff - !pos, emit)
              in
                pos := !pos + consumed;
                #totalOut inf := IntInf.+ (!(#totalOut inf), emitted);
                if finished then (#stage inf := StDone; #finished inf := true) else ()
              end

        val () = run ()
        val consumedHere = !pos - baseOff
        val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt consumedHere)
      in
        {consumed = consumedHere, finished = !(#finished inf)}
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

  fun finishInflate (inf : inflater) =
    if !(#finished inf) then ()
    else fail ("TRUNCATED", "incomplete LZMA stream at EOF", IntInf.toInt (!(#totalIn inf)) handle Overflow => 0)

  datatype def_kind = DefZip | DefAlone | DefRaw

  type deflater = {
    kind : def_kind,
    opts : encode_options,
    inBuf : ByteBuf.t,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  fun newDef (k, opts : encode_options) : deflater =
    (ignore (LzmaCore.validateEncodeProps (#props opts));
     {kind = k, opts = opts, inBuf = ByteBuf.new 4096, totalIn = ref (IntInf.fromInt 0), totalOut = ref (IntInf.fromInt 0), finished = ref false})

  fun newZipDeflater opts = newDef (DefZip, opts)
  fun newAloneDeflater opts = newDef (DefAlone, opts)
  fun newRawDeflater opts = newDef (DefRaw, opts)

  fun deflaterStats (def : deflater) : stats =
    {totalIn = !(#totalIn def), totalOut = !(#totalOut def), finished = !(#finished def)}

  fun deflateChunk (def : deflater, sl : Word8VectorSlice.slice) =
    if !(#finished def) then fail ("LZMA-FINISHED", "deflateChunk called after finishDeflate", 0)
    else
      (#totalIn def := IntInf.+ (!(#totalIn def), IntInf.fromInt (Word8VectorSlice.length sl));
       ByteBuf.pushSlice (#inBuf def, sl);
       Word8Vector.fromList [])

  fun finishDeflate (def : deflater) =
    if !(#finished def) then fail ("LZMA-FINISHED", "finishDeflate called twice", 0)
    else
      let
        val data = ByteBuf.toVector (#inBuf def)
        val () = ByteBuf.clear (#inBuf def)
        val () = #finished def := true
        val out =
          case #kind def of
            DefZip => compressZip (#opts def) data
          | DefAlone => compressAlone (#opts def) data
          | DefRaw => compressRaw (#opts def) data
        val () = #totalOut def := IntInf.+ (!(#totalOut def), IntInf.fromInt (Word8Vector.length out))
      in
        out
      end
end
