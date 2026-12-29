(* Outer compression auto-detection and unified streaming wrap/unwrap layer for
   `lib/tar`.

   Implements: TAR_CODEC *)
structure TarCodec :> TAR_CODEC =
struct
  datatype compression =
      Uncompressed
    | Gzip of Deflate.level
    | Bzip2 of int
    | Xz of Xz.encode_options
    | Zstd of Zstd.encode_options
    | Lz4 of Lz4.encode_options
    | Lzma of Lzma.encode_options
    | UnixCompress

  type decode_limits = {
    maxStreamBytes : IntInf.int option,
    maxDictSize : int,
    maxLz4BlockSize : int
  }

  val defaultDecodeLimits : decode_limits = {
    maxStreamBytes = SOME ArchiveLimits.oneGiB,
    maxDictSize = Lzma.defaultMaxDictSize,
    maxLz4BlockSize = 4194304
  }

  fun compressionName Uncompressed = "none"
    | compressionName (Gzip _) = "gzip"
    | compressionName (Bzip2 _) = "bzip2"
    | compressionName (Xz _) = "xz"
    | compressionName (Zstd _) = "zstd"
    | compressionName (Lz4 _) = "lz4"
    | compressionName (Lzma _) = "lzma"
    | compressionName UnixCompress = "compress"

  fun looksLikeTarHeader (v : Word8Vector.vector) : bool =
    if Word8Vector.length v < 512 then false
    else
      let
        val _ = TarFormat.parseRawBlock (Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME 512)))
      in
        true
      end
      handle TarFormat.FormatError _ => false

  fun looksLikeLzmaAlone (v : Word8Vector.vector) : bool =
    if Word8Vector.length v < 13 then false
    else if looksLikeTarHeader v then false
    else
      let
        val p0 = Word8.toInt (Word8Vector.sub (v, 0))
        val dict = Binary.getU32LE (v, 1)
        val dictInf = Word32.toLargeInt dict
        val isPow2 = dict <> 0w0 andalso Word32.andb (dict, Word32.- (dict, 0w1)) = 0w0
        val szLo = Binary.getU32LE (v, 5)
        val szHi = Binary.getU32LE (v, 9)
        val okSz =
          (szLo = 0wxFFFFFFFF andalso szHi = 0wxFFFFFFFF) orelse
          Word32.< (szHi, 0wx100) (* < 1 TiB *)
      in
        p0 = 93 (* 0x5D: default lc=3,lp=0,pb=2 *) andalso
        isPow2 andalso
        IntInf.>= (dictInf, IntInf.fromInt 4096) andalso
        IntInf.<= (dictInf, IntInf.fromInt 268435456) andalso
        okSz
      end

  fun detectCompression (v : Word8Vector.vector) : compression =
    let
      val n = Word8Vector.length v
      fun skipSkippables pos =
        if pos + 8 <= n then
          let val m = Binary.getU32LE (v, pos)
          in
            if m >= 0wx184D2A50 andalso m <= 0wx184D2A5F then
              let val slen = Word32.toLargeInt (Binary.getU32LE (v, pos + 4))
              in
                if IntInf.<= (IntInf.+ (IntInf.fromInt (pos + 8), slen), IntInf.fromInt n) then
                  skipSkippables (pos + 8 + IntInf.toInt slen)
                else pos
              end
            else pos
          end
        else pos
    in
      if Gzip.isGzip v then Gzip Deflate.Default
      else if Bzip2.isBzip2 v then Bzip2 Bzip2.defaultBlockSize
      else if Xz.isXz v then Xz Xz.defaultEncodeOptions
      else if n >= 4 andalso Binary.getU32LE (v, 0) = 0wx184D2204 then
        Lz4 Lz4.defaultEncodeOptions
      else if n >= 4 andalso Binary.getU32LE (v, 0) = 0wxFD2FB528 then
        Zstd Zstd.defaultEncodeOptions
      else if n >= 8 andalso Binary.getU32LE (v, 0) >= 0wx184D2A50 andalso Binary.getU32LE (v, 0) <= 0wx184D2A5F then
        let val p = skipSkippables 0
        in
          if p + 4 <= n andalso Binary.getU32LE (v, p) = 0wx184D2204 then
            Lz4 Lz4.defaultEncodeOptions
          else Zstd Zstd.defaultEncodeOptions
        end
      else if Lzw.isUnixCompress v then UnixCompress
      else if looksLikeLzmaAlone v then Lzma Lzma.defaultEncodeOptions
      else Uncompressed
    end

  fun toLowerAscii (s : string) : string =
    String.map Char.toLower s

  fun compressionFromPath (path : string) : compression =
    let
      val lo = toLowerAscii path
    in
      if String.isSuffix ".tar.gz" lo orelse String.isSuffix ".tgz" lo orelse String.isSuffix ".taz" lo then
        if String.isSuffix ".taz" lo then UnixCompress else Gzip Deflate.Default
      else if String.isSuffix ".tar.bz2" lo orelse String.isSuffix ".tbz2" lo orelse String.isSuffix ".tbz" lo then
        Bzip2 Bzip2.defaultBlockSize
      else if String.isSuffix ".tar.xz" lo orelse String.isSuffix ".txz" lo then
        Xz Xz.defaultEncodeOptions
      else if String.isSuffix ".tar.zst" lo orelse String.isSuffix ".tzst" lo then
        Zstd Zstd.defaultEncodeOptions
      else if String.isSuffix ".tar.lz4" lo orelse String.isSuffix ".tlz4" lo then
        Lz4 Lz4.defaultEncodeOptions
      else if String.isSuffix ".tar.lzma" lo orelse String.isSuffix ".tlz" lo then
        Lzma Lzma.defaultEncodeOptions
      else if String.isSuffix ".tar.Z" path orelse String.isSuffix ".Z" path then
        UnixCompress
      else
        Uncompressed
    end

  (* ---- Streaming Decoder ---- *)

  datatype decoder =
      DecNone of {maxOut : IntInf.int option, totalOut : IntInf.int ref}
    | DecGzip of Gzip.inflater
    | DecBzip2 of Bzip2.inflater
    | DecXz of Xz.inflater
    | DecZstd of Zstd.inflater
    | DecLz4 of Lz4.inflater
    | DecLzma of Lzma.inflater
    | DecUnixZ of {maxOut : IntInf.int option, buf : ByteBuf.t, decoded : bool ref}

  fun newDecoder {compression : compression, limits : decode_limits} : decoder =
    case compression of
      Uncompressed => DecNone {maxOut = #maxStreamBytes limits, totalOut = ref (IntInf.fromInt 0)}
    | Gzip _ => DecGzip (Gzip.newInflater {maxOutput = #maxStreamBytes limits})
    | Bzip2 _ => DecBzip2 (Bzip2.newInflater {maxOutput = #maxStreamBytes limits, multiStream = true})
    | Xz _ =>
        DecXz (Xz.newInflater {
          maxOutput = #maxStreamBytes limits,
          maxDictSize = SOME (#maxDictSize limits),
          verifyCheck = true,
          concatenated = true
        })
    | Zstd _ =>
        DecZstd (Zstd.newInflater {
          maxOutput = #maxStreamBytes limits,
          maxWindowBytes = SOME (IntInf.fromInt (Int.max (0, #maxDictSize limits))),
          multiFrame = true
        })
    | Lz4 _ =>
        DecLz4 (Lz4.newInflater {
          maxOutput = #maxStreamBytes limits,
          maxBlockSize = SOME (#maxLz4BlockSize limits),
          verifyChecksums = true
        })
    | Lzma _ =>
        DecLzma (Lzma.newAloneInflater {
          maxOutput = #maxStreamBytes limits,
          maxDictSize = SOME (#maxDictSize limits),
          uncompressedSize = NONE
        })
    | UnixCompress =>
        DecUnixZ {
          maxOut = #maxStreamBytes limits,
          buf = ByteBuf.new 4096,
          decoded = ref false
        }

  fun decodeChunk (dec : decoder, sl : Word8VectorSlice.slice)
      : {out : Word8Vector.vector, consumed : int, finished : bool} =
    case dec of
      DecNone {maxOut, totalOut} =>
        let
          val n = Word8VectorSlice.length sl
          val nextOut = IntInf.+ (!totalOut, IntInf.fromInt n)
          val () =
            case maxOut of
              SOME m =>
                if IntInf.> (nextOut, m) then
                  raise Deflate.CompressError {
                    code = "OUTPUT-LIMIT",
                    message = "TAR stream exceeds maxStreamBytes",
                    byteOffset = 0
                  }
                else ()
            | NONE => ()
          val () = totalOut := nextOut
        in
          {out = Word8VectorSlice.vector sl, consumed = n, finished = false}
        end
    | DecGzip inf => Gzip.inflateChunk (inf, sl)
    | DecBzip2 inf => Bzip2.inflateChunk (inf, sl)
    | DecXz inf => Xz.inflateChunk (inf, sl)
    | DecZstd inf => Zstd.inflateChunk (inf, sl)
    | DecLz4 inf => Lz4.inflateChunk (inf, sl)
    | DecLzma inf => Lzma.inflateChunk (inf, sl)
    | DecUnixZ {maxOut, buf, decoded} =>
        let
          val n = Word8VectorSlice.length sl
        in
          if n > 0 then
            let
              val () =
                case maxOut of
                  SOME m =>
                    let
                      val maxIn = IntInf.+ (IntInf.* (IntInf.max (IntInf.fromInt 0, m), IntInf.fromInt 2),
                                            IntInf.fromInt 65536)
                      val nextIn = IntInf.+ (IntInf.fromInt (ByteBuf.length buf), IntInf.fromInt n)
                    in
                      if IntInf.> (nextIn, maxIn) then
                        raise Deflate.CompressError {
                          code = "OUTPUT-LIMIT",
                          message = "Unix .Z compressed input exceeds maxStreamBytes bound",
                          byteOffset = 0
                        }
                      else ()
                    end
                | NONE => ()
            in
              ByteBuf.pushSlice (buf, sl);
              {out = Word8Vector.fromList [], consumed = n, finished = false}
            end
          else if !decoded then
            {out = Word8Vector.fromList [], consumed = 0, finished = true}
          else
            (decoded := true;
             {out = Lzw.decompressUnix {maxOutput = maxOut} (ByteBuf.toVector buf),
              consumed = 0,
              finished = true})
        end

  fun finishDecode (dec : decoder) : unit =
    case dec of
      DecNone _ => ()
    | DecGzip inf => Gzip.finishInflate inf
    | DecBzip2 inf => Bzip2.finishInflate inf
    | DecXz inf => Xz.finishInflate inf
    | DecZstd inf => Zstd.finishInflate inf
    | DecLz4 inf => Lz4.finishInflate inf
    | DecLzma inf => Lzma.finishInflate inf
    | DecUnixZ {maxOut, buf, decoded} =>
        if !decoded then ()
        else (decoded := true; ignore (Lzw.decompressUnix {maxOutput = maxOut} (ByteBuf.toVector buf)))

  (* ---- Streaming Encoder ---- *)

  datatype encoder =
      EncNone
    | EncGzip of Gzip.deflater
    | EncBzip2 of Bzip2.deflater
    | EncXz of Xz.deflater
    | EncZstd of Zstd.deflater
    | EncLz4 of Lz4.deflater
    | EncLzma of Lzma.deflater
    | EncUnixZ of {buf : ByteBuf.t, finished : bool ref}

  fun newEncoder (c : compression) : encoder =
    case c of
      Uncompressed => EncNone
    | Gzip lvl => EncGzip (Gzip.newDeflater lvl)
    | Bzip2 bs => EncBzip2 (Bzip2.newDeflater bs)
    | Xz opts => EncXz (Xz.newDeflater opts)
    | Zstd opts => EncZstd (Zstd.newDeflater opts)
    | Lz4 opts => EncLz4 (Lz4.newDeflater opts)
    | Lzma opts => EncLzma (Lzma.newAloneDeflater opts)
    | UnixCompress => EncUnixZ {buf = ByteBuf.new 4096, finished = ref false}

  fun encodeChunk (enc : encoder, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    case enc of
      EncNone => Word8VectorSlice.vector sl
    | EncGzip d => Gzip.deflateChunk (d, sl)
    | EncBzip2 d => Bzip2.deflateChunk (d, sl)
    | EncXz d => Xz.deflateChunk (d, sl)
    | EncZstd d => Zstd.deflateChunk (d, sl)
    | EncLz4 d => Lz4.deflateChunk (d, sl)
    | EncLzma d => Lzma.deflateChunk (d, sl)
    | EncUnixZ {buf, finished} =>
        if !finished then
          raise Deflate.CompressError {code = "DEFLATE-FINISHED", message = "unix compress encoder finished", byteOffset = 0}
        else (ByteBuf.pushSlice (buf, sl); Word8Vector.fromList [])

  fun finishEncode (enc : encoder) : Word8Vector.vector =
    case enc of
      EncNone => Word8Vector.fromList []
    | EncGzip d => Gzip.finishDeflate d
    | EncBzip2 d => Bzip2.finishDeflate d
    | EncXz d => Xz.finishDeflate d
    | EncZstd d => Zstd.finishDeflate d
    | EncLz4 d => Lz4.finishDeflate d
    | EncLzma d => Lzma.finishDeflate d
    | EncUnixZ {buf, finished} =>
        if !finished then
          raise Deflate.CompressError {code = "DEFLATE-FINISHED", message = "unix compress encoder finished", byteOffset = 0}
        else
          (finished := true;
           Lzw.compressUnix {maxBits = 16} (ByteBuf.toVector buf))

  (* ---- One-Shot Convenience ---- *)

  fun compressBytes (c : compression) (data : Word8Vector.vector) : Word8Vector.vector =
    case c of
      Uncompressed => data
    | Gzip lvl => Gzip.compress lvl data
    | Bzip2 bs => Bzip2.compress bs data
    | Xz opts => Xz.compress opts data
    | Zstd opts => Zstd.compressWith opts data
    | Lz4 opts => Lz4.compress opts data
    | Lzma opts => Lzma.compressAlone opts data
    | UnixCompress => Lzw.compressUnix {maxBits = 16} data

  fun decompressBytes {compression : compression, limits : decode_limits} (data : Word8Vector.vector) : Word8Vector.vector =
    case compression of
      Uncompressed =>
        let
          val () =
            case #maxStreamBytes limits of
              SOME m =>
                if IntInf.> (IntInf.fromInt (Word8Vector.length data), m) then
                  raise Deflate.CompressError {
                    code = "OUTPUT-LIMIT",
                    message = "TAR stream exceeds maxStreamBytes",
                    byteOffset = 0
                  }
                else ()
            | NONE => ()
        in
          data
        end
    | UnixCompress => Lzw.decompressUnix {maxOutput = #maxStreamBytes limits} data
    | _ =>
        let
          val dec = newDecoder {compression = compression, limits = limits}
          val {out, ...} = decodeChunk (dec, Word8VectorSlice.full data)
          val () = finishDecode dec
        in
          out
        end
end
