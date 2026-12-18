(* Pure Standard ML LHA / LHarc / LArc / PMarc byte-stream compression and
   bounded decompression codecs (docs/plans/lib/lha.md, M2).

   Implements: LZH *)
structure Lzh :> LZH =
struct
  datatype method =
      Lh1
    | Lh4
    | Lh5
    | Lh6
    | Lh7
    | Lhx
    | Lk7
    | Lzs
    | Lz5
    | Pm2

  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  type decode_options = {
    method : method,
    expectedSize : IntInf.int,
    maxOutput : IntInf.int option
  }

  fun fail (code, msg) =
    raise Deflate.CompressError {byteOffset = 0, code = code, message = msg}

  fun defaultDecodeOptions (m : method, expectedSize : IntInf.int) : decode_options = {
    method = m,
    expectedSize = expectedSize,
    maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput)
  }

  fun canEncode m =
    case m of
      Pm2 => false
    | Lk7 => false
    | _ => true

  datatype inflater =
      InfHuff of LzhHuff.inflater
    | InfLh1 of LzhClassic.lh1_inflater
    | InfLzs of LzhClassic.lzs_inflater
    | InfLz5 of LzhClassic.lz5_inflater
    | InfPm2 of {
        expectedSize : IntInf.int,
        maxOutput : IntInf.int option,
        inBuf : ByteBuf.t,
        totalIn : IntInf.int ref,
        totalOut : IntInf.int ref,
        finished : bool ref
      }

  fun mkHuffInf (opts : decode_options, ringSize, maxDist, nc, pbit, np, lhark) =
    InfHuff (LzhHuff.newInflater {
      ringSize = ringSize,
      maxDist = maxDist,
      nc = nc,
      nt = 31,
      pbit = pbit,
      np = np,
      initialFill = 0wx20,
      zeroBlockIs65536 = false,
      allowIncomplete = true,
      strictDistances = false,
      lharkMode = lhark,
      expectedSize = #expectedSize opts,
      maxOutput = #maxOutput opts,
      errTableCode = "LZH-BAD-TABLE",
      errDistCode = "LZH-BAD-STREAM"
    })

  fun newInflater (opts : decode_options) : inflater =
    let
      val exp = #expectedSize opts
      val () = if IntInf.< (exp, 0) then fail ("INVALID-LIMIT", "negative LZH expectedSize") else ()
      val () =
        case #maxOutput opts of
          SOME m => if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative LZH maxOutput") else ()
        | NONE => ()
    in
      case #method opts of
        Lh4 => mkHuffInf (opts, 8192, 4096, 510, 4, 14, false)
      | Lh5 => mkHuffInf (opts, 16384, 8192, 510, 4, 14, false)
      | Lh6 => mkHuffInf (opts, 65536, 32768, 510, 5, 16, false)
      | Lh7 => mkHuffInf (opts, 131072, 65536, 510, 5, 17, false)
      | Lhx => mkHuffInf (opts, 1048576, 524288, 510, 5, 20, false)
      | Lk7 => mkHuffInf (opts, 131072, 65536, 289, 6, 63, true)
      | Lh1 => InfLh1 (LzhClassic.newLh1Inflater (exp, #maxOutput opts))
      | Lzs => InfLzs (LzhClassic.newLzsInflater (exp, #maxOutput opts))
      | Lz5 => InfLz5 (LzhClassic.newLz5Inflater (exp, #maxOutput opts))
      | Pm2 => InfPm2 {
          expectedSize = exp,
          maxOutput = #maxOutput opts,
          inBuf = ByteBuf.new 512,
          totalIn = ref (IntInf.fromInt 0),
          totalOut = ref (IntInf.fromInt 0),
          finished = ref (exp = IntInf.fromInt 0)
        }
    end

  fun inflateInto (inf : inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit) =
    case inf of
      InfHuff h => LzhHuff.inflateInto (h, sl, emit)
    | InfLh1 l => LzhClassic.inflateLh1Into (l, sl, emit)
    | InfLzs l => LzhClassic.inflateLzsInto (l, sl, emit)
    | InfLz5 l => LzhClassic.inflateLz5Into (l, sl, emit)
    | InfPm2 pm =>
        let
          val n = Word8VectorSlice.length sl
          val () = ByteBuf.pushSlice (#inBuf pm, sl)
          val () = #totalIn pm := IntInf.+ (!(#totalIn pm), IntInf.fromInt n)
        in
          if !(#finished pm) then {consumed = n, finished = true}
          else
            let
              val resOpt =
                (SOME (LzhClassic.decodePm2Buffer (#expectedSize pm, #maxOutput pm, ByteBuf.toVector (#inBuf pm))))
                handle Deflate.CompressError {code = "TRUNCATED", ...} => NONE
            in
              case resOpt of
                NONE => {consumed = n, finished = false}
              | SOME out =>
                  (#totalOut pm := IntInf.fromInt (Word8Vector.length out);
                   #finished pm := true;
                   if Word8Vector.length out > 0 then emit (Word8VectorSlice.full out) else ();
                   {consumed = n, finished = true})
            end
        end

  fun inflateChunk (inf : inflater, sl : Word8VectorSlice.slice) =
    let
      val buf = ByteBuf.new 256
      val {consumed, finished} = inflateInto (inf, sl, fn outSl => ByteBuf.pushSlice (buf, outSl))
    in {out = ByteBuf.toVector buf, consumed = consumed, finished = finished} end

  fun finishInflate inf =
    case inf of
      InfHuff h => LzhHuff.finishInflate h
    | InfLh1 l =>
        if !(#finished l) andalso !(#totalOut l) = #expectedSize l then ()
        else fail ("TRUNCATED", "truncated LZH -lh1- stream")
    | InfLzs l =>
        if !(#finished l) andalso !(#totalOut l) = #expectedSize l then ()
        else fail ("TRUNCATED", "truncated LZH -lzs- stream")
    | InfLz5 l =>
        if !(#finished l) andalso !(#totalOut l) = #expectedSize l then ()
        else fail ("TRUNCATED", "truncated LZH -lz5- stream")
    | InfPm2 pm =>
        if !(#finished pm) andalso !(#totalOut pm) = #expectedSize pm then ()
        else fail ("TRUNCATED", "truncated LZH -pm2- stream")

  fun inflaterStats inf =
    case inf of
      InfHuff h => LzhHuff.inflaterStats h
    | InfLh1 l => {totalIn = !(#totalIn l), totalOut = !(#totalOut l), finished = !(#finished l)}
    | InfLzs l => {totalIn = !(#totalIn l), totalOut = !(#totalOut l), finished = !(#finished l)}
    | InfLz5 l => {totalIn = !(#totalIn l), totalOut = !(#totalOut l), finished = !(#finished l)}
    | InfPm2 pm => {totalIn = !(#totalIn pm), totalOut = !(#totalOut pm), finished = !(#finished pm)}

  fun decompressSlice (opts : decode_options) (sl : Word8VectorSlice.slice) =
    let
      val inf = newInflater opts
      val {out, consumed, ...} = inflateChunk (inf, sl)
      val () = finishInflate inf
    in {data = out, consumed = consumed} end

  fun decompressWith (opts : decode_options) (data : Word8Vector.vector) =
    #data (decompressSlice opts (Word8VectorSlice.full data))

  fun decompress (m : method, expectedSize : IntInf.int) (data : Word8Vector.vector) =
    decompressWith (defaultDecodeOptions (m, expectedSize)) data

  datatype deflater =
      DefHuff of LzhHuff.deflater
    | DefLh1 of LzhClassic.lh1_deflater
    | DefLzs of LzhClassic.lzs_deflater
    | DefLz5 of LzhClassic.lz5_deflater

  fun newDeflater (m : method) : deflater =
    case m of
      Lh4 => DefHuff (LzhHuff.newDeflater {maxDist = 4095, maxChain = 128, lazy = true, histSize = 8192, pbit = 4, np = 14, errFinishedCode = "LZH-FINISHED"})
    | Lh5 => DefHuff (LzhHuff.newDeflater {maxDist = 8191, maxChain = 128, lazy = true, histSize = 16384, pbit = 4, np = 14, errFinishedCode = "LZH-FINISHED"})
    | Lh6 => DefHuff (LzhHuff.newDeflater {maxDist = 32767, maxChain = 200, lazy = true, histSize = 32768, pbit = 5, np = 16, errFinishedCode = "LZH-FINISHED"})
    | Lh7 => DefHuff (LzhHuff.newDeflater {maxDist = 65535, maxChain = 200, lazy = true, histSize = 65536, pbit = 5, np = 17, errFinishedCode = "LZH-FINISHED"})
    | Lhx => DefHuff (LzhHuff.newDeflater {maxDist = 524287, maxChain = 128, lazy = true, histSize = 524288, pbit = 5, np = 20, errFinishedCode = "LZH-FINISHED"})
    | Lh1 => DefLh1 (LzhClassic.newLh1Deflater ())
    | Lzs => DefLzs (LzhClassic.newLzsDeflater ())
    | Lz5 => DefLz5 (LzhClassic.newLz5Deflater ())
    | Pm2 => fail ("LZH-UNSUPPORTED", "encoding -pm2- is not supported")
    | Lk7 => fail ("LZH-UNSUPPORTED", "encoding -lk7- is not supported")

  fun deflateChunk (DefHuff d, sl) = LzhHuff.deflateChunk (d, sl)
    | deflateChunk (DefLh1 d, sl) = LzhClassic.deflateLh1Chunk (d, sl)
    | deflateChunk (DefLzs d, sl) = LzhClassic.deflateLzsChunk (d, sl)
    | deflateChunk (DefLz5 d, sl) = LzhClassic.deflateLz5Chunk (d, sl)

  fun finishDeflate (DefHuff d) = LzhHuff.finishDeflate d
    | finishDeflate (DefLh1 d) = LzhClassic.finishLh1Deflate d
    | finishDeflate (DefLzs d) = LzhClassic.finishLzsDeflate d
    | finishDeflate (DefLz5 d) = LzhClassic.finishLz5Deflate d

  fun deflaterStats (DefHuff d) = LzhHuff.deflaterStats d
    | deflaterStats (DefLh1 d) = {totalIn = !(#totalIn d), totalOut = !(#totalOut d), finished = !(#finished d)}
    | deflaterStats (DefLzs d) = {totalIn = !(#totalIn d), totalOut = !(#totalOut d), finished = !(#finished d)}
    | deflaterStats (DefLz5 d) = {totalIn = !(#totalIn d), totalOut = !(#totalOut d), finished = !(#finished d)}

  fun compress (m : method) (data : Word8Vector.vector) : Word8Vector.vector =
    if not (canEncode m) then fail ("LZH-UNSUPPORTED", "encoding unsupported for this LZH method")
    else if Word8Vector.length data = 0 then Word8Vector.fromList []
    else
      let
        val d = newDeflater m
        val a = deflateChunk (d, Word8VectorSlice.full data)
        val b = finishDeflate d
      in
        if Word8Vector.length a = 0 then b
        else if Word8Vector.length b = 0 then a
        else Word8Vector.concat [a, b]
      end
end
