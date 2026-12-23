(* Private helper implementing FITS 4.0 tile-compression codecs (`NOCOMPRESS`,
   `GZIP_1`, `GZIP_2`, `RICE_1`, `PLIO_1`, `HCOMPRESS_1`) and floating-point
   quantization with subtractive dithering (`SUBTRACTIVE_DITHER_1` / `2`).

   All tile byte buffers passed into and returned from `FitsTile` are in
   `FitsArray` native-endian (little-endian) layout unless explicitly noted. *)
structure FitsTile =
struct
  datatype compression =
      NoCompress
    | Gzip1
    | Gzip2
    | Rice1 of {blockSize : int, bytePix : int}
    | Plio1
    | Hcompress1 of {scale : real, smooth : bool}

  datatype quantize =
      QNone
    | QSubDither1 of {qLevel : real, seed : int}
    | QSubDither2 of {qLevel : real, seed : int}

  fun fail (code, ctx, msg) =
    raise AstroError.AstroError {
      code = code,
      context = ctx,
      message = msg
    }

  val nanReal : real = Real.posInf - Real.posInf

  (* Precomputed 10,000-entry Park-Miller LCG table per FITS 4.0 Section 10.4.
     seed[0] = (16807 * 1) mod 2147483647; seed[9999] = 1043618065. *)
  val ditherTable : real vector =
    let
      val n = 10000
      val a : IntInf.int = 16807
      val m : IntInf.int = 2147483647
      val mReal = 2147483647.0
      val arr = Array.array (n, 0.0)
      fun loop (i, seed : IntInf.int) =
        if i >= n then ()
        else
          let
            val next = IntInf.mod (IntInf.* (a, seed), m)
          in
            Array.update (arr, i, Real.fromLargeInt next / mReal);
            loop (i + 1, next)
          end
    in
      loop (0, 1);
      Array.vector arr
    end

  fun ditherStartIndex (seed : int, tileIndex : int) : int =
    let
      val s = if seed < 1 then 1 else seed
      val idx = (s - 1 + tileIndex) mod 10000
    in
      if idx < 0 then idx + 10000 else idx
    end

  (* ---- Endianness & Byte-Size Helpers ---- *)

  fun swap64 (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
      val arr = Word8Array.array (n, 0w0)
      fun loop i =
        if i >= n then ()
        else (
          Word8Array.update (arr, i,     Word8Vector.sub (v, i + 7));
          Word8Array.update (arr, i + 1, Word8Vector.sub (v, i + 6));
          Word8Array.update (arr, i + 2, Word8Vector.sub (v, i + 5));
          Word8Array.update (arr, i + 3, Word8Vector.sub (v, i + 4));
          Word8Array.update (arr, i + 4, Word8Vector.sub (v, i + 3));
          Word8Array.update (arr, i + 5, Word8Vector.sub (v, i + 2));
          Word8Array.update (arr, i + 6, Word8Vector.sub (v, i + 1));
          Word8Array.update (arr, i + 7, Word8Vector.sub (v, i));
          loop (i + 8)
        )
    in
      loop 0;
      Word8Array.vector arr
    end

  fun leToBe (bp : FitsArray.bitpix, v : Word8Vector.vector) : Word8Vector.vector =
    case bp of
      FitsArray.U8 => v
    | FitsArray.I16 => Binary.swap16 v
    | FitsArray.I32 => Binary.swap32 v
    | FitsArray.F32 => Binary.swap32 v
    | FitsArray.I64 => swap64 v
    | FitsArray.F64 => swap64 v

  fun beToLe (bp : FitsArray.bitpix, v : Word8Vector.vector) : Word8Vector.vector =
    leToBe (bp, v)

  fun tileElementCount (ctx : string, lim : AstroError.limits, bp : FitsArray.bitpix, dims : int list) : int * int =
    let
      fun prod ([], acc) = acc
        | prod (d :: ds, acc) =
            if d < 0 then
              fail (AstroError.FormatError, ctx, "negative tile dimension")
            else
              let
                val next = IntInf.* (acc, IntInf.fromInt d)
              in
                if next > #maxElements lim then
                  fail (AstroError.LimitExceeded, ctx, "tile element count exceeds limits.maxElements")
                else prod (ds, next)
              end
      val elemsInf =
        case dims of
          [] => IntInf.fromInt 0
        | _ => prod (dims, IntInf.fromInt 1)
      val elemBytes = FitsArray.bytesPerElement bp
      val bytesInf = IntInf.* (elemsInf, IntInf.fromInt elemBytes)
      val () =
        if bytesInf > IntInf.fromInt (#maxTileBytes lim) then
          fail (AstroError.LimitExceeded, ctx, "tile byte size exceeds limits.maxTileBytes")
        else if bytesInf > IntInf.fromInt Word8Vector.maxLen then
          fail (AstroError.LimitExceeded, ctx, "tile byte size exceeds Word8Vector.maxLen")
        else ()
    in
      (IntInf.toInt elemsInf, IntInf.toInt bytesInf)
    end

  (* ---- GZIP_1 & GZIP_2 ---- *)

  fun decompressGzipOrZlib (ctx : string, maxOut : int, data : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length data
      val limOpt = SOME (IntInf.fromInt maxOut)
    in
      if n >= 2 andalso Word8Vector.sub (data, 0) = 0wx1F andalso Word8Vector.sub (data, 1) = 0wx8B then
        (Gzip.decompressWith limOpt data
         handle Deflate.CompressError {code, message, ...} =>
           if code = "OUTPUT-LIMIT" then
             fail (AstroError.LimitExceeded, ctx, "gzip tile exceeds maxTileBytes: " ^ message)
           else
             fail (AstroError.FormatError, ctx, "corrupt gzip tile: " ^ message))
      else if n >= 2 andalso Word8Vector.sub (data, 0) = 0wx78 then
        (Zlib.decompressWith limOpt data
         handle Deflate.CompressError {code, message, ...} =>
           if code = "OUTPUT-LIMIT" then
             fail (AstroError.LimitExceeded, ctx, "zlib tile exceeds maxTileBytes: " ^ message)
           else
             fail (AstroError.FormatError, ctx, "corrupt zlib tile: " ^ message))
      else
        fail (AstroError.FormatError, ctx, "invalid GZIP tile header")
    end

  fun byteShuffle (elemBytes : int, npix : int, src : Word8Vector.vector) : Word8Vector.vector =
    if elemBytes <= 1 orelse npix = 0 then src
    else
      let
        val dst = Word8Array.array (npix * elemBytes, 0w0)
        fun loopI i =
          if i >= npix then ()
          else
            let
              val srcBase = i * elemBytes
              fun loopK k =
                if k >= elemBytes then ()
                else (
                  Word8Array.update (dst, k * npix + i, Word8Vector.sub (src, srcBase + k));
                  loopK (k + 1)
                )
            in
              loopK 0;
              loopI (i + 1)
            end
      in
        loopI 0;
        Word8Array.vector dst
      end

  fun byteUnshuffle (elemBytes : int, npix : int, src : Word8Vector.vector) : Word8Vector.vector =
    if elemBytes <= 1 orelse npix = 0 then src
    else
      let
        val dst = Word8Array.array (npix * elemBytes, 0w0)
        fun loopI i =
          if i >= npix then ()
          else
            let
              val dstBase = i * elemBytes
              fun loopK k =
                if k >= elemBytes then ()
                else (
                  Word8Array.update (dst, dstBase + k, Word8Vector.sub (src, k * npix + i));
                  loopK (k + 1)
                )
            in
              loopK 0;
              loopI (i + 1)
            end
      in
        loopI 0;
        Word8Array.vector dst
      end

  (* ---- RICE_1 Codec (CFITSIO wire format) ---- *)

  val bit31 : Word32.word = Word32.<< (0w1, 0w31)

  fun riceParams (ctx : string, errCode : AstroError.code, blockSize : int, bytePix : int) =
    let
      val () =
        if blockSize <= 0 orelse blockSize > 64 then
          fail (errCode, ctx, "RICE_1 blockSize must be in 1..64")
        else ()
      val (fsbits, fsmax) =
        case bytePix of
          1 => (3, 6)
        | 2 => (4, 14)
        | 4 => (5, 25)
        | _ => fail (errCode, ctx, "RICE_1 bytePix must be 1, 2, or 4")
    in
      (fsbits, fsmax)
    end

  fun encodeRice1 (blockSize : int, bytePix : int, bp : FitsArray.bitpix, npix : int, leBytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val ctx = "FitsTile.encodeRice1"
      val (fsbits, fsmax) = riceParams (ctx, AstroError.InvalidArgument, blockSize, bytePix)
    in
      if npix = 0 then Word8Vector.fromList []
      else
        let
          fun readSampleInt i =
            case bp of
              FitsArray.U8 => Word8.toInt (Word8Vector.sub (leBytes, i))
            | FitsArray.I16 => Binary.getI16LE (leBytes, i * 2)
            | FitsArray.I32 => Int32.toInt (Binary.getI32LE (leBytes, i * 4))
            | _ => fail (AstroError.UnsupportedFeature, ctx, "RICE_1 requires U8, I16, or I32 BITPIX")
          fun readU8 i = readSampleInt i
          fun readI16 i = readSampleInt i
          fun readI32W i =
            case bp of
              FitsArray.U8 => Word32.fromInt (Word8.toInt (Word8Vector.sub (leBytes, i)))
            | FitsArray.I16 => Word32.fromLargeInt (Int.toLarge (Binary.getI16LE (leBytes, i * 2)))
            | FitsArray.I32 => Binary.getU32LE (leBytes, i * 4)
            | _ => fail (AstroError.UnsupportedFeature, ctx, "RICE_1 requires U8, I16, or I32 BITPIX")
          val hdr = Word8Array.array (bytePix, 0w0)
          val bw = BitWriter.new (BitReader.MsbFirst, npix + 16)
          val () =
            case bytePix of
              1 =>
                let
                  val first = readU8 0
                  val () = Word8Array.update (hdr, 0, Word8.fromInt first)
                  val lastRef = ref first
                  val diffs = Array.array (blockSize, 0)
                  fun blockLoop i =
                    if i >= npix then ()
                    else
                      let
                        val tb = Int.min (blockSize, npix - i)
                        fun fill (j, sumAcc : Int64.int, maxD) =
                          if j >= tb then (sumAcc, maxD)
                          else
                            let
                              val nxt = readU8 (i + j)
                              val pd = nxt - !lastRef
                              val () = lastRef := nxt
                              val d = if pd < 0 then 2 * (~pd) - 1 else 2 * pd
                            in
                              Array.update (diffs, j, d);
                              fill (j + 1, Int64.+ (sumAcc, Int64.fromInt d), Int.max (maxD, d))
                            end
                        val (psum, maxD) = fill (0, 0, 0)
                      in
                        if psum = 0 then
                          BitWriter.writeBits (bw, fsbits, 0w0)
                        else
                          let
                            val dpsum0 = Int64.div (Int64.- (psum, Int64.fromInt (tb div 2 + 1)), Int64.fromInt tb)
                            fun findFs (v : Int64.int, fs) =
                              if v <= 0 then fs
                              else findFs (Int64.div (v, 2), fs + 1)
                            val fsRaw = findFs (if dpsum0 < 0 then 0 else dpsum0, 0)
                            val useRaw = fsRaw >= fsmax andalso maxD < 256
                          in
                            if useRaw then
                              let
                                val () = BitWriter.writeBits (bw, fsbits, Word32.fromInt (fsmax + 1))
                                fun wRaw j =
                                  if j >= tb then ()
                                  else (BitWriter.writeBits (bw, 8, Word32.fromInt (Array.sub (diffs, j))); wRaw (j + 1))
                              in
                                wRaw 0
                              end
                            else
                              let
                                val fs = Int.min (fsRaw, fsmax - 1)
                                val () = BitWriter.writeBits (bw, fsbits, Word32.fromInt (fs + 1))
                                val mask = Word32.- (Word32.<< (0w1, Word.fromInt fs), 0w1)
                                fun wOne j =
                                  if j >= tb then ()
                                  else
                                    let
                                      val d = Word32.fromInt (Array.sub (diffs, j))
                                      val q = Word32.toInt (Word32.>> (d, Word.fromInt fs))
                                      fun zeros z =
                                        if z <= 0 then ()
                                        else (BitWriter.writeBit (bw, 0); zeros (z - 1))
                                    in
                                      zeros q;
                                      BitWriter.writeBit (bw, 1);
                                      if fs > 0 then BitWriter.writeBits (bw, fs, Word32.andb (d, mask)) else ();
                                      wOne (j + 1)
                                    end
                              in
                                wOne 0
                              end
                          end;
                        blockLoop (i + tb)
                      end
                in
                  blockLoop 0
                end
            | 2 =>
                let
                  val first = readI16 0
                  val () = Binary.setI16BE (hdr, 0, first)
                  val lastRef = ref first
                  val diffs = Array.array (blockSize, 0)
                  fun blockLoop i =
                    if i >= npix then ()
                    else
                      let
                        val tb = Int.min (blockSize, npix - i)
                        fun fill (j, sumAcc : Int64.int, maxD) =
                          if j >= tb then (sumAcc, maxD)
                          else
                            let
                              val nxt = readI16 (i + j)
                              val pd = nxt - !lastRef
                              val () = lastRef := nxt
                              val d = if pd < 0 then 2 * (~pd) - 1 else 2 * pd
                            in
                              Array.update (diffs, j, d);
                              fill (j + 1, Int64.+ (sumAcc, Int64.fromInt d), Int.max (maxD, d))
                            end
                        val (psum, maxD) = fill (0, 0, 0)
                      in
                        if psum = 0 then
                          BitWriter.writeBits (bw, fsbits, 0w0)
                        else
                          let
                            val dpsum0 = Int64.div (Int64.- (psum, Int64.fromInt (tb div 2 + 1)), Int64.fromInt tb)
                            fun findFs (v : Int64.int, fs) =
                              if v <= 0 then fs
                              else findFs (Int64.div (v, 2), fs + 1)
                            val fsRaw = findFs (if dpsum0 < 0 then 0 else dpsum0, 0)
                            val useRaw = fsRaw >= fsmax andalso maxD < 65536
                          in
                            if useRaw then
                              let
                                val () = BitWriter.writeBits (bw, fsbits, Word32.fromInt (fsmax + 1))
                                fun wRaw j =
                                  if j >= tb then ()
                                  else (BitWriter.writeBits (bw, 16, Word32.fromInt (Array.sub (diffs, j))); wRaw (j + 1))
                              in
                                wRaw 0
                              end
                            else
                              let
                                val fs = Int.min (fsRaw, fsmax - 1)
                                val () = BitWriter.writeBits (bw, fsbits, Word32.fromInt (fs + 1))
                                val mask = Word32.- (Word32.<< (0w1, Word.fromInt fs), 0w1)
                                fun wOne j =
                                  if j >= tb then ()
                                  else
                                    let
                                      val d = Word32.fromInt (Array.sub (diffs, j))
                                      val q = Word32.toInt (Word32.>> (d, Word.fromInt fs))
                                      fun zeros z =
                                        if z <= 0 then ()
                                        else (BitWriter.writeBit (bw, 0); zeros (z - 1))
                                    in
                                      zeros q;
                                      BitWriter.writeBit (bw, 1);
                                      if fs > 0 then BitWriter.writeBits (bw, fs, Word32.andb (d, mask)) else ();
                                      wOne (j + 1)
                                    end
                              in
                                wOne 0
                              end
                          end;
                        blockLoop (i + tb)
                      end
                in
                  blockLoop 0
                end
            | _ => (* bytePix = 4 *)
                let
                  val first = readI32W 0
                  val () = Binary.setU32BE (hdr, 0, first)
                  val lastRef = ref first
                  val diffs = Array.array (blockSize, (0w0 : Word32.word))
                  fun blockLoop i =
                    if i >= npix then ()
                    else
                      let
                        val tb = Int.min (blockSize, npix - i)
                        fun fill (j, sumAcc : IntInf.int) =
                          if j >= tb then sumAcc
                          else
                            let
                              val nxt = readI32W (i + j)
                              val pd = Word32.- (nxt, !lastRef)
                              val () = lastRef := nxt
                              val isNeg = Word32.>= (pd, bit31)
                              val d =
                                if isNeg then Word32.notb (Word32.<< (pd, 0w1))
                                else Word32.<< (pd, 0w1)
                            in
                              Array.update (diffs, j, d);
                              fill (j + 1, IntInf.+ (sumAcc, Word32.toLargeInt d))
                            end
                        val psum = fill (0, 0)
                      in
                        if psum = 0 then
                          BitWriter.writeBits (bw, fsbits, 0w0)
                        else
                          let
                            val dpsum0 = IntInf.div (IntInf.- (psum, IntInf.fromInt (tb div 2 + 1)), IntInf.fromInt tb)
                            fun findFs (v : IntInf.int, fs) =
                              if v <= 0 then fs
                              else findFs (IntInf.div (v, 2), fs + 1)
                            val fs = findFs (if dpsum0 < 0 then 0 else dpsum0, 0)
                          in
                            if fs >= fsmax then
                              let
                                val () = BitWriter.writeBits (bw, fsbits, Word32.fromInt (fsmax + 1))
                                fun wRaw j =
                                  if j >= tb then ()
                                  else (BitWriter.writeBits (bw, 32, Array.sub (diffs, j)); wRaw (j + 1))
                              in
                                wRaw 0
                              end
                            else
                              let
                                val () = BitWriter.writeBits (bw, fsbits, Word32.fromInt (fs + 1))
                                val mask = Word32.- (Word32.<< (0w1, Word.fromInt fs), 0w1)
                                fun wOne j =
                                  if j >= tb then ()
                                  else
                                    let
                                      val d = Array.sub (diffs, j)
                                      val q = Word32.toLargeInt (Word32.>> (d, Word.fromInt fs))
                                      fun zeros (z : IntInf.int) =
                                        if z <= 0 then ()
                                        else (BitWriter.writeBit (bw, 0); zeros (IntInf.- (z, 1)))
                                    in
                                      zeros q;
                                      BitWriter.writeBit (bw, 1);
                                      if fs > 0 then BitWriter.writeBits (bw, fs, Word32.andb (d, mask)) else ();
                                      wOne (j + 1)
                                    end
                              in
                                wOne 0
                              end
                          end;
                        blockLoop (i + tb)
                      end
                in
                  blockLoop 0
                end
        in
          Word8Vector.concat [Word8Array.vector hdr, BitWriter.finish bw]
        end
    end

  fun decodeRice1 (blockSize : int, bytePix : int, bp : FitsArray.bitpix, npix : int, compressed : Word8Vector.vector) : Word8Vector.vector =
    let
      val ctx = "FitsTile.decodeRice1"
      val (fsbits, fsmax) = riceParams (ctx, AstroError.FormatError, blockSize, bytePix)
      val elemBytes = FitsArray.bytesPerElement bp
    in
      if npix = 0 then Word8Vector.fromList []
      else if Word8Vector.length compressed < bytePix then
        fail (AstroError.FormatError, ctx, "truncated RICE_1 stream header")
      else
        let
          val out = Word8Array.array (npix * elemBytes, 0w0)
          val br = BitReader.fromSlice (BitReader.MsbFirst, Word8VectorSlice.slice (compressed, bytePix, NONE))
          fun readUnary () =
            let
              fun loop acc =
                if BitReader.readBit br = 1 then acc
                else loop (acc + 1)
            in
              loop 0
            end
          fun writeSample (idx, v64 : Int64.int) =
            case bp of
              FitsArray.U8 =>
                let
                  val iv = Int64.toInt v64 handle Overflow => 0
                  val clamped = if iv < 0 then 0 else if iv > 255 then 255 else iv
                in
                  Word8Array.update (out, idx, Word8.fromInt clamped)
                end
            | FitsArray.I16 => Binary.setI16LE (out, idx * 2, Int64.toInt v64)
            | FitsArray.I32 => Binary.setI32LE (out, idx * 4, Int32.fromLarge (Int64.toLarge v64))
            | FitsArray.I64 => Binary.setI64LE (out, idx * 8, Int64.toLarge v64)
            | _ => fail (AstroError.FormatError, ctx, "invalid integer BITPIX for RICE_1")
        in
          (case bytePix of
             1 =>
               let
                 val lastRef = ref (Binary.getU8 (compressed, 0))
                 fun blockLoop i =
                   if i >= npix then ()
                   else
                     let
                       val tb = Int.min (blockSize, npix - i)
                       val fsField = Word32.toInt (BitReader.readBits (br, fsbits))
                     in
                       if fsField = 0 then
                         let
                           val v = Int64.fromInt (!lastRef)
                           fun fill j = if j >= tb then () else (writeSample (i + j, v); fill (j + 1))
                         in
                           fill 0
                         end
                       else if fsField > fsmax then
                         let
                           fun dec j =
                             if j >= tb then ()
                             else
                               let
                                 val d = Word32.toInt (BitReader.readBits (br, 8))
                                 val pd = if d mod 2 = 1 then ~(d div 2) - 1 else d div 2
                                 val cur = !lastRef + pd
                                 val () = lastRef := cur
                               in
                                 writeSample (i + j, Int64.fromInt cur);
                                 dec (j + 1)
                               end
                         in
                           dec 0
                         end
                       else
                         let
                           val k = fsField - 1
                           fun dec j =
                             if j >= tb then ()
                             else
                               let
                                 val nz = readUnary ()
                                 val lo = if k = 0 then 0 else Word32.toInt (BitReader.readBits (br, k))
                                 val d = Int.fromLarge (IntInf.+ (IntInf.<< (IntInf.fromInt nz, Word.fromInt k), IntInf.fromInt lo))
                                 val pd = if d mod 2 = 1 then ~(d div 2) - 1 else d div 2
                                 val cur = !lastRef + pd
                                 val () = lastRef := cur
                               in
                                 writeSample (i + j, Int64.fromInt cur);
                                 dec (j + 1)
                               end
                         in
                           dec 0
                         end;
                       blockLoop (i + tb)
                     end
               in
                 blockLoop 0
               end
           | 2 =>
               let
                 val lastRef = ref (Binary.getI16BE (compressed, 0))
                 fun blockLoop i =
                   if i >= npix then ()
                   else
                     let
                       val tb = Int.min (blockSize, npix - i)
                       val fsField = Word32.toInt (BitReader.readBits (br, fsbits))
                     in
                       if fsField = 0 then
                         let
                           val v = Int64.fromInt (!lastRef)
                           fun fill j = if j >= tb then () else (writeSample (i + j, v); fill (j + 1))
                         in
                           fill 0
                         end
                       else if fsField > fsmax then
                         let
                           fun dec j =
                             if j >= tb then ()
                             else
                               let
                                 val d = Word32.toInt (BitReader.readBits (br, 16))
                                 val pd = if d mod 2 = 1 then ~(d div 2) - 1 else d div 2
                                 val cur = !lastRef + pd
                                 val () = lastRef := cur
                               in
                                 writeSample (i + j, Int64.fromInt cur);
                                 dec (j + 1)
                               end
                         in
                           dec 0
                         end
                       else
                         let
                           val k = fsField - 1
                           fun dec j =
                             if j >= tb then ()
                             else
                               let
                                 val nz = readUnary ()
                                 val lo = if k = 0 then 0 else Word32.toInt (BitReader.readBits (br, k))
                                 val d = Int.fromLarge (IntInf.+ (IntInf.<< (IntInf.fromInt nz, Word.fromInt k), IntInf.fromInt lo))
                                 val pd = if d mod 2 = 1 then ~(d div 2) - 1 else d div 2
                                 val cur = !lastRef + pd
                                 val () = lastRef := cur
                               in
                                 writeSample (i + j, Int64.fromInt cur);
                                 dec (j + 1)
                               end
                         in
                           dec 0
                         end;
                       blockLoop (i + tb)
                     end
               in
                 blockLoop 0
               end
           | _ => (* bytePix = 4 *)
               let
                 val lastRef = ref (Binary.getU32BE (compressed, 0))
                 fun writeW32 (idx, w : Word32.word) =
                   let
                     val i32 = Binary.word32ToInt32 w
                   in
                     writeSample (idx, Int64.fromLarge (Int32.toLarge i32))
                   end
                 fun blockLoop i =
                   if i >= npix then ()
                   else
                     let
                       val tb = Int.min (blockSize, npix - i)
                       val fsField = Word32.toInt (BitReader.readBits (br, fsbits))
                     in
                       if fsField = 0 then
                         let
                           val w = !lastRef
                           fun fill j = if j >= tb then () else (writeW32 (i + j, w); fill (j + 1))
                         in
                           fill 0
                         end
                       else if fsField > fsmax then
                         let
                           fun dec j =
                             if j >= tb then ()
                             else
                               let
                                 val d = BitReader.readBits (br, 32)
                                 val pd =
                                   if Word32.andb (d, 0w1) = 0w0 then Word32.>> (d, 0w1)
                                   else Word32.notb (Word32.>> (d, 0w1))
                                 val cur = Word32.+ (!lastRef, pd)
                                 val () = lastRef := cur
                               in
                                 writeW32 (i + j, cur);
                                 dec (j + 1)
                               end
                         in
                           dec 0
                         end
                       else
                         let
                           val k = fsField - 1
                           fun dec j =
                             if j >= tb then ()
                             else
                               let
                                 val nz = readUnary ()
                                 val lo = if k = 0 then 0w0 else BitReader.readBits (br, k)
                                 val d = Word32.orb (Word32.<< (Word32.fromInt nz, Word.fromInt k), lo)
                                 val pd =
                                   if Word32.andb (d, 0w1) = 0w0 then Word32.>> (d, 0w1)
                                   else Word32.notb (Word32.>> (d, 0w1))
                                 val cur = Word32.+ (!lastRef, pd)
                                 val () = lastRef := cur
                               in
                                 writeW32 (i + j, cur);
                                 dec (j + 1)
                               end
                         in
                           dec 0
                         end;
                       blockLoop (i + tb)
                     end
               in
                 blockLoop 0
               end)
          handle BitReader.BitEof =>
            fail (AstroError.FormatError, ctx, "truncated RICE_1 bitstream");
          Word8Array.vector out
        end
    end

  (* ---- PLIO_1 Codec (IRAF PLIO 16-bit instruction stream) ---- *)

  val plioMaxVal = 134217727 (* 2^27 - 1 *)

  fun readIntArrayFromLe (ctx : string, bp : FitsArray.bitpix, npix : int, leBytes : Word8Vector.vector) : Int64.int array =
    let
      val arr = Array.array (npix, (0 : Int64.int))
      fun fill i =
        if i >= npix then ()
        else
          let
            val v =
              case bp of
                FitsArray.U8 => Int64.fromInt (Word8.toInt (Word8Vector.sub (leBytes, i)))
              | FitsArray.I16 => Int64.fromInt (Binary.getI16LE (leBytes, i * 2))
              | FitsArray.I32 => Int64.fromLarge (Int32.toLarge (Binary.getI32LE (leBytes, i * 4)))
              | FitsArray.I64 => Int64.fromLarge (Binary.getI64LE (leBytes, i * 8))
              | _ => fail (AstroError.InvalidArgument, ctx, "codec requires integer BITPIX")
          in
            Array.update (arr, i, v);
            fill (i + 1)
          end
    in
      fill 0;
      arr
    end

  fun writeLeFromInt64Array (ctx : string, bp : FitsArray.bitpix, arr : Int64.int array) : Word8Vector.vector =
    let
      val npix = Array.length arr
      val elemBytes = FitsArray.bytesPerElement bp
      val out = Word8Array.array (npix * elemBytes, 0w0)
      fun loop i =
        if i >= npix then ()
        else
          let
            val v = Array.sub (arr, i)
          in
            (case bp of
               FitsArray.U8 =>
                 let
                   val iv = Int64.toInt v handle Overflow => ~1
                 in
                   if iv < 0 orelse iv > 255 then
                     fail (AstroError.FormatError, ctx, "decoded sample out of U8 range")
                   else Word8Array.update (out, i, Word8.fromInt iv)
                 end
             | FitsArray.I16 =>
                 let
                   val iv = Int64.toInt v handle Overflow => 40000
                 in
                   if iv < ~32768 orelse iv > 32767 then
                     fail (AstroError.FormatError, ctx, "decoded sample out of I16 range")
                   else Binary.setI16LE (out, i * 2, iv)
                 end
             | FitsArray.I32 =>
                 let
                   val i32 = Int32.fromLarge (Int64.toLarge v)
                     handle Overflow => fail (AstroError.FormatError, ctx, "decoded sample out of I32 range")
                 in
                   Binary.setI32LE (out, i * 4, i32)
                 end
             | FitsArray.I64 => Binary.setI64LE (out, i * 8, Int64.toLarge v)
             | _ => fail (AstroError.InvalidArgument, ctx, "codec requires integer BITPIX"));
            loop (i + 1)
          end
    in
      loop 0;
      Word8Array.vector out
    end

  fun encodePlio1 (bp : FitsArray.bitpix, npix : int, leBytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val ctx = "FitsTile.encodePlio1"
      val px = readIntArrayFromLe (ctx, bp, npix, leBytes)
      val words = DynArray.new (64, 0)
      (* 7-word PLIO header; word 0 = LL_FIRST (7), word 2 = LL_LEN *)
      val () = (
        DynArray.push (words, 7);
        DynArray.push (words, 0);
        DynArray.push (words, 0);
        DynArray.push (words, 0);
        DynArray.push (words, 0);
        DynArray.push (words, 0);
        DynArray.push (words, 0)
      )
      fun emit (opCode, data) =
        if DynArray.length words >= 65535 then
          fail (AstroError.LimitExceeded, ctx, "PLIO_1 line list exceeds 65535 16-bit words")
        else
          DynArray.push (words, opCode * 4096 + data)
      fun emitZeros n =
        if n <= 0 then ()
        else
          let
            val chunk = Int.min (n, 4095)
          in
            emit (0, chunk);
            emitZeros (n - chunk)
          end
      fun emitHighRun n =
        if n <= 0 then ()
        else
          let
            val chunk = Int.min (n, 4095)
          in
            emit (4, chunk);
            emitHighRun (n - chunk)
          end
      val pvRef = ref 1
      fun scan i =
        if i >= npix then ()
        else
          let
            val v64 = Array.sub (px, i)
            val () =
              if v64 < 0 orelse v64 > Int64.fromInt plioMaxVal then
                fail (AstroError.InvalidArgument, ctx, "PLIO_1 requires non-negative integers <= 2^27 - 1")
              else ()
            val v = Int64.toInt v64
            fun runLen (j, target) =
              if j < npix andalso Array.sub (px, j) = target then runLen (j + 1, target)
              else j - i
            val len = runLen (i + 1, v64)
          in
            if v = 0 then
              (emitZeros len; scan (i + len))
            else if v = !pvRef then
              (emitHighRun len; scan (i + len))
            else
              let
                val pv = !pvRef
                val dv = v - pv
              in
                if dv > 0 andalso dv <= 4095 then
                  if len = 1 then
                    (emit (6, dv); pvRef := v; scan (i + 1))
                  else
                    (emit (2, dv); pvRef := v; emitHighRun len; scan (i + len))
                else if dv < 0 andalso (~dv) <= 4095 then
                  if len = 1 then
                    (emit (7, ~dv); pvRef := v; scan (i + 1))
                  else
                    (emit (3, ~dv); pvRef := v; emitHighRun len; scan (i + len))
                else
                  let
                    val lo = v mod 4096
                    val hi = v div 4096
                  in
                    emit (1, lo);
                    if DynArray.length words >= 65535 then
                      fail (AstroError.LimitExceeded, ctx, "PLIO_1 line list exceeds 65535 16-bit words")
                    else
                      DynArray.push (words, hi);
                    pvRef := v;
                    emitHighRun len;
                    scan (i + len)
                  end
              end
          end
      val () = scan 0
      val totalWords = DynArray.length words
      val () =
        if totalWords > 65535 then
          fail (AstroError.LimitExceeded, ctx, "PLIO_1 line list exceeds 65535 16-bit words")
        else ()
      val () = DynArray.update (words, 2, totalWords)
      val out = Word8Array.array (totalWords * 2, 0w0)
      fun pack k =
        if k >= totalWords then ()
        else (Binary.setI16BE (out, k * 2, DynArray.sub (words, k)); pack (k + 1))
    in
      pack 0;
      Word8Array.vector out
    end

  fun decodePlio1 (bp : FitsArray.bitpix, npix : int, compressed : Word8Vector.vector) : Word8Vector.vector =
    let
      val ctx = "FitsTile.decodePlio1"
      val nbytes = Word8Vector.length compressed
    in
      if npix = 0 then Word8Vector.fromList []
      else if nbytes mod 2 <> 0 orelse nbytes < 6 then
        fail (AstroError.FormatError, ctx, "malformed PLIO_1 stream length")
      else
        let
          val nwords = nbytes div 2
          fun getW idx = Binary.getU16BE (compressed, idx * 2)
          val llFirst = getW 0
          val llLen = getW 2
          val () =
            if llFirst < 3 orelse llLen > nwords orelse llFirst > llLen then
              fail (AstroError.FormatError, ctx, "invalid PLIO_1 header bounds")
            else ()
          val px = Array.array (npix, (0 : Int64.int))
          val posRef = ref 0
          val pvRef = ref 1
          fun putOne (v : int) =
            let
              val p = !posRef
            in
              if p >= npix then
                fail (AstroError.FormatError, ctx, "PLIO_1 output exceeds tile pixel count")
              else (
                Array.update (px, p, Int64.fromInt v);
                posRef := p + 1
              )
            end
          fun putMany (v : int, count : int) =
            let
              val p = !posRef
            in
              if p + count > npix then
                fail (AstroError.FormatError, ctx, "PLIO_1 run exceeds tile pixel count")
              else
                let
                  val v64 = Int64.fromInt v
                  fun fill k =
                    if k >= count then ()
                    else (Array.update (px, p + k, v64); fill (k + 1))
                in
                  fill 0;
                  posRef := p + count
                end
            end
          fun exec idx =
            if idx >= llLen then ()
            else
              let
                val w = getW idx
                val opCode = (w div 4096) mod 8
                val data = w mod 4096
              in
                case opCode of
                  0 => (putMany (0, data); exec (idx + 1))
                | 1 =>
                    if idx + 1 >= llLen then
                      fail (AstroError.FormatError, ctx, "truncated PLIO_1 I_SH instruction")
                    else
                      let
                        val hi = getW (idx + 1) mod 32768
                      in
                        pvRef := hi * 4096 + data;
                        exec (idx + 2)
                      end
                | 2 => (pvRef := !pvRef + data; exec (idx + 1))
                | 3 => (pvRef := !pvRef - data; exec (idx + 1))
                | 4 => (putMany (!pvRef, data); exec (idx + 1))
                | 5 =>
                    (if data > 0 then (putMany (0, data - 1); putOne (!pvRef)) else ();
                     exec (idx + 1))
                | 6 => (pvRef := !pvRef + data; putOne (!pvRef); exec (idx + 1))
                | _ => (pvRef := !pvRef - data; putOne (!pvRef); exec (idx + 1))
              end
          val () = exec llFirst
        in
          writeLeFromInt64Array (ctx, bp, px)
        end
    end

  (* ---- HCOMPRESS_1 Codec (2D Haar H-transform + Quadtree Bitplane Coding) ---- *)

  fun nextPow2 (n : int) : int =
    let
      fun loop p = if p >= n then p else loop (p * 2)
    in
      if n <= 1 then 1 else loop 1
    end

  fun htransForward (buf : Int64.int array, nx : int, ny : int) : unit =
    let
      val work = Array.array (nx * ny, (0 : Int64.int))
      fun sub (r, c) = Array.sub (buf, r * ny + c)
      fun pass (cx, cy) =
        if cx <= 1 andalso cy <= 1 then ()
        else
          let
            val cx2 = (cx + 1) div 2
            val cy2 = (cy + 1) div 2
            fun loopI i =
              if i >= cx2 then ()
              else
                let
                  val r0 = 2 * i
                  val r1 = r0 + 1
                  fun loopJ j =
                    if j >= cy2 then ()
                    else
                      let
                        val c0 = 2 * j
                        val c1 = c0 + 1
                      in
                        if r1 < cx andalso c1 < cy then
                          let
                            val a = sub (r0, c0)
                            val b = sub (r0, c1)
                            val c = sub (r1, c0)
                            val d = sub (r1, c1)
                            val s0 = a + b + c + d
                            val s1 = a + b - c - d
                            val s2 = a - b + c - d
                            val s3 = a - b - c + d
                          in
                            Array.update (work, i * ny + j, Int64.div (s0, 2));
                            Array.update (work, i * ny + (cy2 + j), s2);
                            Array.update (work, (cx2 + i) * ny + j, s1);
                            Array.update (work, (cx2 + i) * ny + (cy2 + j), s3)
                          end
                        else if r1 >= cx andalso c1 < cy then
                          let
                            val a = sub (r0, c0)
                            val b = sub (r0, c1)
                          in
                            Array.update (work, i * ny + j, a + b);
                            Array.update (work, i * ny + (cy2 + j), a - b)
                          end
                        else if r1 < cx andalso c1 >= cy then
                          let
                            val a = sub (r0, c0)
                            val c = sub (r1, c0)
                          in
                            Array.update (work, i * ny + j, a + c);
                            Array.update (work, (cx2 + i) * ny + j, a - c)
                          end
                        else
                          Array.update (work, i * ny + j, sub (r0, c0));
                        loopJ (j + 1)
                      end
                in
                  loopJ 0;
                  loopI (i + 1)
                end
            fun copyBack r =
              if r >= cx then ()
              else
                let
                  fun copyC c =
                    if c >= cy then ()
                    else (
                      Array.update (buf, r * ny + c, Array.sub (work, r * ny + c));
                      copyC (c + 1)
                    )
                in
                  copyC 0;
                  copyBack (r + 1)
                end
          in
            loopI 0;
            copyBack 0;
            pass (cx2, cy2)
          end
    in
      pass (nx, ny)
    end

  fun htransInverse (buf : Int64.int array, nx : int, ny : int) : unit =
    let
      val work = Array.array (nx * ny, (0 : Int64.int))
      fun sub (r, c) = Array.sub (buf, r * ny + c)
      fun collectScales (cx, cy, acc) =
        if cx <= 1 andalso cy <= 1 then acc
        else collectScales ((cx + 1) div 2, (cy + 1) div 2, (cx, cy) :: acc)
      val scales = collectScales (nx, ny, [])
      fun undoOne (cx, cy) =
        let
          val cx2 = (cx + 1) div 2
          val cy2 = (cy + 1) div 2
          fun loopI i =
            if i >= cx2 then ()
            else
              let
                val r0 = 2 * i
                val r1 = r0 + 1
                fun loopJ j =
                  if j >= cy2 then ()
                  else
                    let
                      val c0 = 2 * j
                      val c1 = c0 + 1
                    in
                      if r1 < cx andalso c1 < cy then
                        let
                          val h0 = sub (i, j)
                          val s2 = sub (i, cy2 + j)
                          val s1 = sub (cx2 + i, j)
                          val s3 = sub (cx2 + i, cy2 + j)
                          val p = Int64.mod (s1, 2)
                          val s0 = 2 * h0 + p
                          val a = Int64.div (s0 + s1 + s2 + s3, 4)
                          val b = Int64.div (s0 + s1 - s2 - s3, 4)
                          val c = Int64.div (s0 - s1 + s2 - s3, 4)
                          val d = Int64.div (s0 - s1 - s2 + s3, 4)
                        in
                          Array.update (work, r0 * ny + c0, a);
                          Array.update (work, r0 * ny + c1, b);
                          Array.update (work, r1 * ny + c0, c);
                          Array.update (work, r1 * ny + c1, d)
                        end
                      else if r1 >= cx andalso c1 < cy then
                        let
                          val s0 = sub (i, j)
                          val s2 = sub (i, cy2 + j)
                        in
                          Array.update (work, r0 * ny + c0, Int64.div (s0 + s2, 2));
                          Array.update (work, r0 * ny + c1, Int64.div (s0 - s2, 2))
                        end
                      else if r1 < cx andalso c1 >= cy then
                        let
                          val s0 = sub (i, j)
                          val s1 = sub (cx2 + i, j)
                        in
                          Array.update (work, r0 * ny + c0, Int64.div (s0 + s1, 2));
                          Array.update (work, r1 * ny + c0, Int64.div (s0 - s1, 2))
                        end
                      else
                        Array.update (work, r0 * ny + c0, sub (i, j));
                      loopJ (j + 1)
                    end
              in
                loopJ 0;
                loopI (i + 1)
              end
          fun copyBack r =
            if r >= cx then ()
            else
              let
                fun copyC c =
                  if c >= cy then ()
                  else (
                    Array.update (buf, r * ny + c, Array.sub (work, r * ny + c));
                    copyC (c + 1)
                  )
              in
                copyC 0;
                copyBack (r + 1)
              end
        in
          loopI 0;
          copyBack 0
        end
    in
      List.app undoOne scales
    end

  fun encodeHcompress1 (scale : real, smooth : bool, bp : FitsArray.bitpix, dims : int list, leBytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val ctx = "FitsTile.encodeHcompress1"
      val (ny, nx) =
        case dims of
          [w] => (w, 1)
        | w :: h :: rest =>
            if List.exists (fn d => d <> 1) rest then
              fail (AstroError.UnsupportedFeature, ctx, "HCOMPRESS_1 supports 1D/2D tiles only")
            else (w, h)
        | [] => (0, 0)
      val () =
        if not (Real.isFinite scale) orelse scale < 0.0 then
          fail (AstroError.InvalidArgument, ctx, "HCOMPRESS_1 scale must be finite and >= 0")
        else ()
      val npix = nx * ny
    in
      if npix = 0 then Word8Vector.fromList []
      else
        let
          val coeffs = readIntArrayFromLe (ctx, bp, npix, leBytes)
          val () = htransForward (coeffs, nx, ny)
          val sumall = Array.sub (coeffs, 0)
          val () = Array.update (coeffs, 0, 0)
          val scaleInt = if scale <= 0.0 then 0 else Real.round scale
          val () =
            if scaleInt > 1 then
              let
                val s64 = Int64.fromInt scaleInt
                fun quantLoop i =
                  if i >= npix then ()
                  else (
                    Array.update (coeffs, i, Int64.quot (Array.sub (coeffs, i), s64));
                    quantLoop (i + 1)
                  )
              in
                quantLoop 1
              end
            else ()
          val mag = Array.array (npix, (0 : Int64.int))
          val neg = Array.array (npix, false)
          fun splitSign (i, maxMag : Int64.int) =
            if i >= npix then maxMag
            else
              let
                val v = Array.sub (coeffs, i)
                val (m, isNeg) = if v < 0 then (~v, true) else (v, false)
              in
                Array.update (mag, i, m);
                Array.update (neg, i, isNeg);
                splitSign (i + 1, if m > maxMag then m else maxMag)
              end
          val maxMag = splitSign (0, 0)
          fun bitWidth (v : Int64.int, acc) =
            if v <= 0 then acc else bitWidth (Int64.div (v, 2), acc + 1)
          val nbitplanes = bitWidth (maxMag, 0)
          val p = nextPow2 (Int.max (nx, ny))
          val bw = BitWriter.new (BitReader.MsbFirst, Int.max (64, npix div 2))
          fun bitAt (b, r, c) =
            if r < nx andalso c < ny then
              let
                val m = Array.sub (mag, r * ny + c)
              in
                IntInf.toInt (IntInf.andb (IntInf.~>> (Int64.toLarge m, Word.fromInt b), 1))
              end
            else 0
          (* Build quadtree emptiness summary and emit bitplane b *)
          fun emitBitplane b =
            let
              (* Simple recursive check + emit on power-of-2 grid of side p *)
              fun buildGrid (s, curGrid : int array) : (int * int array) list =
                if s <= 1 then []
                else
                  let
                    val s2 = s div 2
                    val nxt = Array.array (s2 * s2, 0)
                    fun lr r =
                      if r >= s2 then ()
                      else
                        let
                          fun lc c =
                            if c >= s2 then ()
                            else
                              let
                                val b00 = Array.sub (curGrid, (2 * r) * s + (2 * c))
                                val b01 = Array.sub (curGrid, (2 * r) * s + (2 * c + 1))
                                val b10 = Array.sub (curGrid, (2 * r + 1) * s + (2 * c))
                                val b11 = Array.sub (curGrid, (2 * r + 1) * s + (2 * c + 1))
                                val m = if b00 <> 0 orelse b01 <> 0 orelse b10 <> 0 orelse b11 <> 0 then 1 else 0
                              in
                                Array.update (nxt, r * s2 + c, m);
                                lc (c + 1)
                              end
                        in
                          lc 0;
                          lr (r + 1)
                        end
                  in
                    lr 0;
                    (s2, nxt) :: buildGrid (s2, nxt)
                  end
              val baseGrid = Array.tabulate (p * p, fn idx =>
                let
                  val r = idx div p
                  val c = idx mod p
                in
                  bitAt (b, r, c)
                end)
              val levels = List.rev ((p, baseGrid) :: buildGrid (p, baseGrid))
              (* levels starts at (1, 1x1 grid) down to (p, pxp grid) *)
              val levelVec = Vector.fromList levels
              val nLevels = Vector.length levelVec
              fun isSet (lvlIdx, r, c) =
                let
                  val (side, arr) = Vector.sub (levelVec, lvlIdx)
                in
                  Array.sub (arr, r * side + c) <> 0
                end
              fun emitNode (lvlIdx, r, c) =
                if lvlIdx + 1 >= nLevels then ()
                else
                  let
                    val r2 = 2 * r
                    val c2 = 2 * c
                    val b00 = if isSet (lvlIdx + 1, r2, c2) then 1 else 0
                    val b01 = if isSet (lvlIdx + 1, r2, c2 + 1) then 1 else 0
                    val b10 = if isSet (lvlIdx + 1, r2 + 1, c2) then 1 else 0
                    val b11 = if isSet (lvlIdx + 1, r2 + 1, c2 + 1) then 1 else 0
                    val nyb = Word32.fromInt (b00 * 8 + b01 * 4 + b10 * 2 + b11)
                  in
                    BitWriter.writeBits (bw, 4, nyb);
                    if lvlIdx + 2 < nLevels then (
                      if b00 = 1 then emitNode (lvlIdx + 1, r2, c2) else ();
                      if b01 = 1 then emitNode (lvlIdx + 1, r2, c2 + 1) else ();
                      if b10 = 1 then emitNode (lvlIdx + 1, r2 + 1, c2) else ();
                      if b11 = 1 then emitNode (lvlIdx + 1, r2 + 1, c2 + 1) else ()
                    ) else ()
                  end
            in
              if p = 1 then
                BitWriter.writeBit (bw, Array.sub (baseGrid, 0))
              else if isSet (0, 0, 0) then (
                BitWriter.writeBit (bw, 1);
                emitNode (0, 0, 0)
              ) else
                BitWriter.writeBit (bw, 0)
            end
          fun bpLoop b =
            if b < 0 then ()
            else (emitBitplane b; bpLoop (b - 1))
          val () = bpLoop (nbitplanes - 1)
          fun emitSigns i =
            if i >= npix then ()
            else (
              if Array.sub (mag, i) > 0 then
                BitWriter.writeBit (bw, if Array.sub (neg, i) then 1 else 0)
              else ();
              emitSigns (i + 1)
            )
          val () = emitSigns 0
          val hdr = ByteBuf.new 28
          val () = (
            ByteBuf.pushByte (hdr, 0wxDD);
            ByteBuf.pushByte (hdr, 0wx99);
            ByteBuf.pushU32BE (hdr, Word32.fromInt nx);
            ByteBuf.pushU32BE (hdr, Word32.fromInt ny);
            ByteBuf.pushU32BE (hdr, Word32.fromInt scaleInt);
            ByteBuf.pushU64BE (hdr, Int64.toLarge sumall);
            ByteBuf.pushIntByte (hdr, nbitplanes);
            ByteBuf.pushIntByte (hdr, if smooth then 1 else 0)
          )
        in
          Word8Vector.concat [ByteBuf.toVector hdr, BitWriter.finish bw]
        end
    end

  fun decodeHcompress1 (lim : AstroError.limits, smoothOpt : bool, bp : FitsArray.bitpix, dims : int list, compressed : Word8Vector.vector) : Word8Vector.vector =
    let
      val ctx = "FitsTile.decodeHcompress1"
      val (expNy, expNx) =
        case dims of
          [w] => (w, 1)
        | w :: h :: rest =>
            if List.exists (fn d => d <> 1) rest then
              fail (AstroError.UnsupportedFeature, ctx, "HCOMPRESS_1 supports 1D/2D tiles only")
            else (w, h)
        | [] => (0, 0)
      val npix = expNx * expNy
    in
      if npix = 0 then Word8Vector.fromList []
      else if Word8Vector.length compressed < 24 then
        fail (AstroError.FormatError, ctx, "truncated HCOMPRESS_1 header")
      else if Word8Vector.sub (compressed, 0) <> 0wxDD orelse Word8Vector.sub (compressed, 1) <> 0wx99 then
        fail (AstroError.FormatError, ctx, "invalid HCOMPRESS_1 magic bytes")
      else
        let
          val nx = Int32.toInt (Binary.getI32BE (compressed, 2))
          val ny = Int32.toInt (Binary.getI32BE (compressed, 6))
          val scaleInt = Int32.toInt (Binary.getI32BE (compressed, 10))
          val sumall = Int64.fromLarge (Binary.getI64BE (compressed, 14))
          val nbitplanes = Binary.getU8 (compressed, 22)
          val hdrSmooth = Word8Vector.length compressed >= 24 andalso Binary.getU8 (compressed, 23) <> 0
          val () =
            if nx <> expNx orelse ny <> expNy then
              fail (AstroError.FormatError, ctx, "HCOMPRESS_1 tile dimensions do not match header")
            else if nbitplanes < 0 orelse nbitplanes > 63 then
              fail (AstroError.FormatError, ctx, "invalid HCOMPRESS_1 bitplane count")
            else if IntInf.fromInt (nx * ny) * 8 > IntInf.fromInt (#maxTileBytes lim) then
              fail (AstroError.LimitExceeded, ctx, "HCOMPRESS_1 workspace exceeds maxTileBytes")
            else ()
          val p = nextPow2 (Int.max (nx, ny))
          fun depth (s, d) = if s <= 1 then d else depth (s div 2, d + 1)
          val maxDepth = depth (p, 0)
          val mag = Array.array (npix, (0 : Int64.int))
          val coeffs = Array.array (npix, (0 : Int64.int))
          val br = BitReader.fromSlice (BitReader.MsbFirst, Word8VectorSlice.slice (compressed, 24, NONE))
          fun decodeBitplane b =
            let
              val bitVal = Int64.fromLarge (IntInf.<< (1, Word.fromInt b))
              fun setCell (r, c) =
                if r < nx andalso c < ny then
                  let
                    val idx = r * ny + c
                  in
                    Array.update (mag, idx, Array.sub (mag, idx) + bitVal)
                  end
                else ()
              fun decNode (d, r, c) =
                let
                  val nyb = Word32.toInt (BitReader.readBits (br, 4))
                  val b00 = (nyb div 8) mod 2
                  val b01 = (nyb div 4) mod 2
                  val b10 = (nyb div 2) mod 2
                  val b11 = nyb mod 2
                  val r2 = 2 * r
                  val c2 = 2 * c
                in
                  if d + 1 >= maxDepth then (
                    if b00 = 1 then setCell (r2, c2) else ();
                    if b01 = 1 then setCell (r2, c2 + 1) else ();
                    if b10 = 1 then setCell (r2 + 1, c2) else ();
                    if b11 = 1 then setCell (r2 + 1, c2 + 1) else ()
                  ) else (
                    if b00 = 1 then decNode (d + 1, r2, c2) else ();
                    if b01 = 1 then decNode (d + 1, r2, c2 + 1) else ();
                    if b10 = 1 then decNode (d + 1, r2 + 1, c2) else ();
                    if b11 = 1 then decNode (d + 1, r2 + 1, c2 + 1) else ()
                  )
                end
            in
              if p = 1 then
                (if BitReader.readBit br = 1 then setCell (0, 0) else ())
              else if BitReader.readBit br = 1 then
                decNode (0, 0, 0)
              else ()
            end
          fun bpLoop b =
            if b < 0 then ()
            else (decodeBitplane b; bpLoop (b - 1))
        in
          (bpLoop (nbitplanes - 1);
           let
             fun readSigns i =
               if i >= npix then ()
               else
                 let
                   val m = Array.sub (mag, i)
                 in
                   if m > 0 then
                     let
                       val s = BitReader.readBit br
                     in
                       Array.update (coeffs, i, if s = 1 then ~m else m)
                     end
                   else ();
                   readSigns (i + 1)
                 end
           in
             readSigns 0
           end)
          handle BitReader.BitEof =>
            fail (AstroError.FormatError, ctx, "truncated HCOMPRESS_1 bitstream");
          if scaleInt > 1 then
            let
              val s64 = Int64.fromInt scaleInt
              fun deqLoop i =
                if i >= npix then ()
                else (
                  Array.update (coeffs, i, Array.sub (coeffs, i) * s64);
                  deqLoop (i + 1)
                )
            in
              deqLoop 1
            end
          else ();
          Array.update (coeffs, 0, sumall);
          htransInverse (coeffs, nx, ny);
          if (smoothOpt orelse hdrSmooth) andalso scaleInt > 1 andalso nx >= 3 andalso ny >= 3 then
            let
              val smoothed = Array.tabulate (npix, fn idx => Array.sub (coeffs, idx))
              fun smR r =
                if r >= nx - 1 then ()
                else
                  let
                    fun smC c =
                      if c >= ny - 1 then ()
                      else
                        let
                          val center = Array.sub (coeffs, r * ny + c)
                          val nsum =
                            Array.sub (coeffs, (r - 1) * ny + c) +
                            Array.sub (coeffs, (r + 1) * ny + c) +
                            Array.sub (coeffs, r * ny + (c - 1)) +
                            Array.sub (coeffs, r * ny + (c + 1))
                        in
                          Array.update (smoothed, r * ny + c, Int64.div (4 * center + nsum, 8));
                          smC (c + 1)
                        end
                  in
                    smC 1;
                    smR (r + 1)
                  end
            in
              smR 1;
              writeLeFromInt64Array (ctx, bp, smoothed)
            end
          else
            writeLeFromInt64Array (ctx, bp, coeffs)
        end
    end

  (* ---- Quantization & Subtractive Dithering (FITS 4.0 Section 10.4) ---- *)

  val qNullVal : Int32.int = ~2147483647
  val qZeroVal : Int32.int = ~2147483646

  fun readFloatAt (bp : FitsArray.bitpix, bytes : Word8Vector.vector, idx : int) : real =
    case bp of
      FitsArray.F32 => BinaryFloat.getF32LE (bytes, idx * 4)
    | FitsArray.F64 => BinaryFloat.getF64LE (bytes, idx * 8)
    | _ => nanReal

  fun writeFloatAt (bp : FitsArray.bitpix, arr : Word8Array.array, idx : int, v : real) : unit =
    case bp of
      FitsArray.F32 => BinaryFloat.setF32LE (arr, idx * 4, v)
    | FitsArray.F64 => BinaryFloat.setF64LE (arr, idx * 8, v)
    | _ => ()

  fun quantizeTile {quantize : quantize, nonNegative : bool, tileIndex : int, bp : FitsArray.bitpix, npix : int, leBytes : Word8Vector.vector} =
    let
      val ctx = "FitsTile.quantizeTile"
      val qLevel =
        case quantize of
          QNone => 4.0
        | QSubDither1 {qLevel, ...} => qLevel
        | QSubDither2 {qLevel, ...} => qLevel
      val () =
        if not (Real.isFinite qLevel) orelse Real.== (qLevel, 0.0) then
          fail (AstroError.InvalidArgument, ctx, "quantization qLevel must be finite and non-zero")
        else ()
      val vals = Array.array (npix, 0.0)
      val minRef = ref Real.posInf
      val maxRef = ref Real.negInf
      val finiteRef = ref 0
      fun scan i =
        if i >= npix then ()
        else
          let
            val v = readFloatAt (bp, leBytes, i)
          in
            Array.update (vals, i, v);
            if Real.isFinite v then (
              finiteRef := !finiteRef + 1;
              if v < !minRef then minRef := v else ();
              if v > !maxRef then maxRef := v else ()
            ) else ();
            scan (i + 1)
          end
      val () = scan 0
      val (zscale, zzero) =
        if !finiteRef = 0 then (1.0, 0.0)
        else
          let
            val mn = !minRef
            val mx = !maxRef
            val span = mx - mn
            val noise =
              if npix < 3 then span
              else
                let
                  val diffs = Array.array (npix - 2, 0.0)
                  val cntRef = ref 0
                  fun dLoop i =
                    if i >= npix - 2 then ()
                    else
                      let
                        val v0 = Array.sub (vals, i)
                        val v1 = Array.sub (vals, i + 1)
                        val v2 = Array.sub (vals, i + 2)
                      in
                        if Real.isFinite v0 andalso Real.isFinite v1 andalso Real.isFinite v2 then (
                          Array.update (diffs, !cntRef, Real.abs (0.5 * (v0 + v2) - v1));
                          cntRef := !cntRef + 1
                        ) else ();
                        dLoop (i + 1)
                      end
                  val () = dLoop 0
                  val cnt = !cntRef
                in
                  if cnt = 0 then span
                  else (
                    ArraySort.sortSlice Real.compare (diffs, 0, cnt);
                    1.21 * Array.sub (diffs, cnt div 2)
                  )
                end
            val rawScale =
              if qLevel < 0.0 then ~qLevel
              else if noise > 0.0 then noise / qLevel
              else if span > 0.0 then span / 65536.0
              else 1.0
            val maxQuantRange = if nonNegative then 134217700.0 else 4.0e9
            val minSafeScale = if span > 0.0 then span / maxQuantRange else 1.0
            val zs0 = if rawScale < minSafeScale then minSafeScale else rawScale
            val zs = if zs0 <= 0.0 then 1.0 else zs0
            val zz = if nonNegative then mn - zs else 0.5 * (mn + mx)
          in
            (zs, zz)
          end
      val nullSentinel = if nonNegative then Int32.fromInt plioMaxVal else qNullVal
      val qBytes = Word8Array.array (npix * 4, 0w0)
      val seed =
        case quantize of
          QNone => 1
        | QSubDither1 {seed, ...} => seed
        | QSubDither2 {seed, ...} => seed
      val startRand = ditherStartIndex (seed, tileIndex)
      fun clampNonNeg (n : IntInf.int) : Int32.int =
        if not nonNegative then (Int32.fromLarge n handle Overflow => nullSentinel)
        else if n < 0 then 0
        else if n >= IntInf.fromInt plioMaxVal then Int32.fromInt (plioMaxVal - 1)
        else Int32.fromLarge n
      fun quantOne i =
        if i >= npix then ()
        else
          let
            val v = Array.sub (vals, i)
            val randIdx = (startRand + i) mod 10000
            val r = Vector.sub (ditherTable, randIdx)
            val q32 : Int32.int =
              if not (Real.isFinite v) then nullSentinel
              else
                case quantize of
                  QNone =>
                    clampNonNeg (Real.toLargeInt IEEEReal.TO_NEAREST ((v - zzero) / zscale))
                | QSubDither1 _ =>
                    clampNonNeg (Real.toLargeInt IEEEReal.TO_NEAREST ((v - zzero) / zscale + r - 0.5))
                | QSubDither2 _ =>
                    if (not nonNegative) andalso Real.== (v, 0.0) then qZeroVal
                    else clampNonNeg (Real.toLargeInt IEEEReal.TO_NEAREST ((v - zzero) / zscale + r - 0.5))
          in
            Binary.setI32LE (qBytes, i * 4, q32);
            quantOne (i + 1)
          end
    in
      quantOne 0;
      {
        qLeBytes = Word8Array.vector qBytes,
        zscale = zscale,
        zzero = zzero,
        zblank = nullSentinel
      }
    end

  fun unquantizeTile {quantize : quantize, tileIndex : int, targetBp : FitsArray.bitpix, npix : int, qLeBytes : Word8Vector.vector, zscale : real, zzero : real, zblank : Int32.int option} : Word8Vector.vector =
    let
      val elemBytes = FitsArray.bytesPerElement targetBp
      val out = Word8Array.array (npix * elemBytes, 0w0)
      val seed =
        case quantize of
          QNone => 1
        | QSubDither1 {seed, ...} => seed
        | QSubDither2 {seed, ...} => seed
      val startRand = ditherStartIndex (seed, tileIndex)
      fun loop i =
        if i >= npix then ()
        else
          let
            val q = Binary.getI32LE (qLeBytes, i * 4)
            val isNull =
              case zblank of
                SOME zb => q = zb
              | NONE => false
            val randIdx = (startRand + i) mod 10000
            val r = Vector.sub (ditherTable, randIdx)
            val v =
              if isNull then nanReal
              else
                case quantize of
                  QNone => zzero + zscale * Real.fromLargeInt (Int32.toLarge q)
                | QSubDither1 _ => zzero + zscale * (Real.fromLargeInt (Int32.toLarge q) - r + 0.5)
                | QSubDither2 _ =>
                    if q = qZeroVal then 0.0
                    else zzero + zscale * (Real.fromLargeInt (Int32.toLarge q) - r + 0.5)
          in
            writeFloatAt (targetBp, out, i, v);
            loop (i + 1)
          end
    in
      loop 0;
      Word8Array.vector out
    end

  (* ---- Unified Tile Encode / Decode Entry Points ---- *)

  fun effectiveRiceBytePix (bp : FitsArray.bitpix, req : int) : int =
    case bp of
      FitsArray.U8 => 1
    | FitsArray.I16 => if req = 4 then 4 else 2
    | FitsArray.I32 => 4
    | FitsArray.F32 => 4
    | FitsArray.F64 => 4
    | FitsArray.I64 => 4

  fun encodeTile {compression : compression, quantize : quantize, tileIndex : int, zbitpix : FitsArray.bitpix, tileDims : int list, leBytes : Word8Vector.vector} =
    let
      val ctx = "FitsTile.encodeTile"
      val npix = List.foldl (fn (d, acc) => d * acc) 1 tileDims
      val isFloat = zbitpix = FitsArray.F32 orelse zbitpix = FitsArray.F64
      val useQuant =
        isFloat andalso (case compression of NoCompress => false | Gzip1 => false | Gzip2 => false | _ => true)
      val nonNegQuant = case compression of Plio1 => true | _ => false
      val (workBp, workBytes, zscaleOpt, zzeroOpt, zblankOpt) =
        if useQuant then
          let
            val q = quantizeTile {
              quantize = quantize,
              nonNegative = nonNegQuant,
              tileIndex = tileIndex,
              bp = zbitpix,
              npix = npix,
              leBytes = leBytes
            }
          in
            (FitsArray.I32, #qLeBytes q, SOME (#zscale q), SOME (#zzero q), SOME (#zblank q))
          end
        else
          (zbitpix, leBytes, NONE, NONE, NONE)
      val elemBytes = FitsArray.bytesPerElement workBp
    in
      case compression of
        NoCompress =>
          {
            compressed = leToBe (workBp, workBytes),
            isUncompressed = true,
            zscale = zscaleOpt,
            zzero = zzeroOpt,
            zblank = zblankOpt
          }
      | Gzip1 =>
          let
            val be = leToBe (workBp, workBytes)
          in
            {
              compressed = Gzip.compress Deflate.Default be,
              isUncompressed = false,
              zscale = zscaleOpt,
              zzero = zzeroOpt,
              zblank = zblankOpt
            }
          end
      | Gzip2 =>
          let
            val be = leToBe (workBp, workBytes)
            val shuf = byteShuffle (elemBytes, npix, be)
          in
            {
              compressed = Gzip.compress Deflate.Default shuf,
              isUncompressed = false,
              zscale = zscaleOpt,
              zzero = zzeroOpt,
              zblank = zblankOpt
            }
          end
      | Rice1 {blockSize, bytePix} =>
          let
            val () =
              if workBp = FitsArray.I64 then
                fail (AstroError.UnsupportedFeature, ctx, "RICE_1 does not support 64-bit integer BITPIX")
              else ()
            val bpBytePix = effectiveRiceBytePix (workBp, bytePix)
          in
            {
              compressed = encodeRice1 (blockSize, bpBytePix, workBp, npix, workBytes),
              isUncompressed = false,
              zscale = zscaleOpt,
              zzero = zzeroOpt,
              zblank = zblankOpt
            }
          end
      | Plio1 =>
          ({
            compressed = encodePlio1 (workBp, npix, workBytes),
            isUncompressed = false,
            zscale = zscaleOpt,
            zzero = zzeroOpt,
            zblank = zblankOpt
          }
          handle AstroError.AstroError {code = AstroError.LimitExceeded, ...} =>
            {
              compressed = leToBe (zbitpix, leBytes),
              isUncompressed = true,
              zscale = NONE,
              zzero = NONE,
              zblank = NONE
            })
      | Hcompress1 {scale, smooth} =>
          {
            compressed = encodeHcompress1 (scale, smooth, workBp, tileDims, workBytes),
            isUncompressed = false,
            zscale = zscaleOpt,
            zzero = zzeroOpt,
            zblank = zblankOpt
          }
    end

  fun decodeTile (lim : AstroError.limits) {
    compression : compression,
    quantize : quantize,
    tileIndex : int,
    zbitpix : FitsArray.bitpix,
    tileDims : int list,
    compressed : Word8Vector.vector option,
    uncompressed : Word8Vector.vector option,
    gzipCompressed : Word8Vector.vector option,
    zscale : real option,
    zzero : real option,
    zblank : Int32.int option
  } : Word8Vector.vector =
    let
      val ctx = "FitsTile.decodeTile"
      val (npix, rawTileBytes) = tileElementCount (ctx, lim, zbitpix, tileDims)
      val isFloat = zbitpix = FitsArray.F32 orelse zbitpix = FitsArray.F64
      val isQuantized =
        isFloat andalso (isSome zscale orelse isSome zzero orelse
          (case compression of Rice1 _ => true | Plio1 => true | Hcompress1 _ => true | _ => false))
      val workBp = if isQuantized then FitsArray.I32 else zbitpix
      val (_, workTileBytes) = tileElementCount (ctx, lim, workBp, tileDims)
      val workElemBytes = FitsArray.bytesPerElement workBp
      val workLeBytes =
        case compressed of
          SOME cData =>
            if Word8Vector.length cData > 0 orelse npix = 0 then
              (case compression of
                 NoCompress =>
                   if Word8Vector.length cData <> rawTileBytes then
                     fail (AstroError.FormatError, ctx, "NOCOMPRESS tile byte length mismatch")
                   else beToLe (zbitpix, cData)
               | Gzip1 =>
                   let
                     val be = decompressGzipOrZlib (ctx, #maxTileBytes lim, cData)
                   in
                     if Word8Vector.length be <> workTileBytes then
                       fail (AstroError.FormatError, ctx, "GZIP_1 tile decoded length mismatch")
                     else beToLe (workBp, be)
                   end
               | Gzip2 =>
                   let
                     val shuf = decompressGzipOrZlib (ctx, #maxTileBytes lim, cData)
                   in
                     if Word8Vector.length shuf <> workTileBytes then
                       fail (AstroError.FormatError, ctx, "GZIP_2 tile decoded length mismatch")
                     else
                       let
                         val be = byteUnshuffle (workElemBytes, npix, shuf)
                       in
                         beToLe (workBp, be)
                       end
                   end
               | Rice1 {blockSize, bytePix} =>
                   let
                     val bpBytePix =
                       if bytePix = 1 orelse bytePix = 2 orelse bytePix = 4 then bytePix
                       else effectiveRiceBytePix (workBp, bytePix)
                   in
                     decodeRice1 (blockSize, bpBytePix, workBp, npix, cData)
                   end
               | Plio1 => decodePlio1 (workBp, npix, cData)
               | Hcompress1 {smooth, ...} => decodeHcompress1 (lim, smooth, workBp, tileDims, cData))
            else
              (case uncompressed of
                 SOME uData =>
                   if Word8Vector.length uData <> rawTileBytes then
                     fail (AstroError.FormatError, ctx, "UNCOMPRESSED_DATA tile length mismatch")
                   else beToLe (zbitpix, uData)
               | NONE =>
                   (case gzipCompressed of
                      SOME gData =>
                        let
                          val be = decompressGzipOrZlib (ctx, #maxTileBytes lim, gData)
                        in
                          if Word8Vector.length be <> rawTileBytes then
                            fail (AstroError.FormatError, ctx, "GZIP_COMPRESSED_DATA tile length mismatch")
                          else beToLe (zbitpix, be)
                        end
                    | NONE => fail (AstroError.FormatError, ctx, "empty compressed tile")))
        | NONE =>
            (case uncompressed of
               SOME uData =>
                 if Word8Vector.length uData <> rawTileBytes then
                   fail (AstroError.FormatError, ctx, "UNCOMPRESSED_DATA tile length mismatch")
                 else beToLe (zbitpix, uData)
             | NONE =>
                 (case gzipCompressed of
                    SOME gData =>
                      let
                        val be = decompressGzipOrZlib (ctx, #maxTileBytes lim, gData)
                      in
                        if Word8Vector.length be <> rawTileBytes then
                          fail (AstroError.FormatError, ctx, "GZIP_COMPRESSED_DATA tile length mismatch")
                        else beToLe (zbitpix, be)
                      end
                  | NONE => fail (AstroError.FormatError, ctx, "missing compressed and uncompressed tile data")))
    in
      if isQuantized andalso not (Option.isSome uncompressed andalso (case compressed of NONE => true | SOME v => Word8Vector.length v = 0))
         andalso not (Option.isSome gzipCompressed andalso (case compressed of NONE => true | SOME v => Word8Vector.length v = 0))
      then
        unquantizeTile {
          quantize = quantize,
          tileIndex = tileIndex,
          targetBp = zbitpix,
          npix = npix,
          qLeBytes = workLeBytes,
          zscale = getOpt (zscale, 1.0),
          zzero = getOpt (zzero, 0.0),
          zblank = zblank
        }
      else
        workLeBytes
    end
end
