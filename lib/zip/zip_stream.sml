(* Constant-memory sequential ZIP streaming writer and pull-based reader.

   Implements: ZIP_STREAM *)
structure ZipStream :> ZIP_STREAM =
struct
  val sigLfh : Word32.word = 0wx04034B50
  val sigCd : Word32.word = 0wx02014B50
  val sigEocd : Word32.word = 0wx06054B50
  val sigZ64Eocd : Word32.word = 0wx06064B50
  val sigZ64Loc : Word32.word = 0wx07064B50
  val sigDataDesc : Word32.word = 0wx08074B50
  val sentinel32 : Word32.word = 0wxFFFFFFFF
  val sentinel32Inf : IntInf.int = Word32.toLargeInt sentinel32

  fun fail (kind, entry, offset, msg) =
    raise Zip.ZipError {kind = kind, entry = entry, offset = offset, message = msg}

  fun isPureAscii (s : string) : bool =
    let
      val n = String.size s
      fun go i =
        if i >= n then true
        else if Char.ord (String.sub (s, i)) >= 128 then false
        else go (i + 1)
    in go 0 end

  fun findCustomCodec (codecs : (int * Zip.codec) list, code : int) : Zip.codec option =
    Option.map #2 (List.find (fn (c, _) => c = code) codecs)

  fun versionNeededFor (method : ZipFormat.method, enc : ZipFormat.encryption, isZ64 : bool) : int =
    if isZ64 then 45
    else
      case enc of
        ZipFormat.WinZipAe1 _ => 51
      | ZipFormat.WinZipAe2 _ => 51
      | _ =>
          case method of
            ZipFormat.Store => 20
          | ZipFormat.Deflate => 20
          | ZipFormat.Bzip2 => 46
          | ZipFormat.Lzma => 63
          | ZipFormat.Zstd => 63
          | _ => 20

  fun makeEncoderFor (opts : Zip.write_options, method : ZipFormat.method, lvl : Deflate.level,
                      entryName : string) : Zip.stream_encoder * bool =
    let val code = ZipFormat.methodToCode method
    in
      case findCustomCodec (#codecs opts, code) of
        SOME {newEncoder = SOME mk, ...} => (mk lvl, false)
      | SOME {newEncoder = NONE, ...} =>
          fail (Zip.UnsupportedMethod code, SOME entryName, NONE, "custom codec is decode-only")
      | NONE =>
          case method of
            ZipFormat.Store =>
              ({feed = fn sl => Word8VectorSlice.vector sl,
                finish = fn () => Word8Vector.fromList []}, false)
          | ZipFormat.Deflate =>
              let val def = DeflateStream.newDeflater lvl
              in
                ({feed = fn sl => DeflateStream.deflateChunk (def, sl),
                  finish = fn () => DeflateStream.finishDeflate def}, false)
              end
          | ZipFormat.Bzip2 =>
              let val def = Bzip2.newDeflater (#bzip2BlockSize opts)
              in
                ({feed = fn sl => Bzip2.deflateChunk (def, sl),
                  finish = fn () => Bzip2.finishDeflate def}, false)
              end
          | ZipFormat.Lzma =>
              let
                val lzOpts : Lzma.encode_options = {
                  props = #lzmaProps opts, level = lvl, writeEndMarker = true
                }
                val def = Lzma.newZipDeflater lzOpts
              in
                ({feed = fn sl => Lzma.deflateChunk (def, sl),
                  finish = fn () => Lzma.finishDeflate def}, true)
              end
          | ZipFormat.Zstd =>
              let
                val zOpts : Zstd.encode_options = {
                  level = lvl,
                  checksum = #checksum (#zstdOptions opts),
                  windowLog = #windowLog (#zstdOptions opts)
                }
                val def = Zstd.newDeflater zOpts
              in
                ({feed = fn sl => Zstd.deflateChunk (def, sl),
                  finish = fn () => Zstd.finishDeflate def}, false)
              end
          | _ =>
              fail (Zip.UnsupportedMethod code, SOME entryName, NONE,
                    "compression method cannot be encoded: " ^ ZipFormat.methodName method)
    end

  (* ---- Streaming Writer ---- *)

  type writer = {
    opts : Zip.write_options,
    sink : ByteSink.sink,
    baseOff : IntInf.int,
    rng : Random.gen option ref,
    cdBuf : ByteBuf.t,
    entryCount : int ref,
    needZ64Archive : bool ref,
    activeEntry : bool ref,
    finished : bool ref
  }

  type entry_writer = {
    w : writer,
    name : string,
    nameBytes : Word8Vector.vector,
    commentBytes : Word8Vector.vector,
    wireMethod : ZipFormat.method,
    verMadeBy : int,
    verNeeded : int,
    flagsInt : int,
    dosTime : int,
    dosDate : int,
    extAttrs : Word32.word,
    baseExtras : ZipFormat.extra_field list,
    relOffset : IntInf.int,
    lfhPos : IntInf.int,
    useDd : bool,
    useZ64Lfh : bool,
    aeMode : int,
    cipherOpt : ZipCrypto.cipher option,
    encoder : Zip.stream_encoder,
    crc : Word32.word ref,
    uncompSize : IntInf.int ref,
    compSize : IntInf.int ref,
    closed : bool ref
  }

  fun newWriter (opts : Zip.write_options) (sink : ByteSink.sink) : writer =
    let
      val () =
        if Word8Vector.length (#prefix opts) > 0 then
          ByteSink.writeBytes (sink, #prefix opts)
        else ()
      val baseOff = ByteSink.position sink
    in
      {opts = opts,
       sink = sink,
       baseOff = baseOff,
       rng = ref (Option.map Random.fromSeed (#rngSeed opts)),
       cdBuf = ByteBuf.new 1024,
       entryCount = ref 0,
       needZ64Archive = ref (#forceZip64 opts),
       activeEntry = ref false,
       finished = ref false}
    end

  fun writeToFile opts path =
    newWriter opts (ByteSink.toFile path
      handle ex => fail (Zip.IoError, NONE, NONE, exnMessage ex))

  fun writeToOutstream opts out =
    newWriter opts (ByteSink.toOutstream out)

  fun writeToBytes opts =
    let val (sink, done) = ByteSink.toBytes ()
    in (newWriter opts sink, done) end

  fun appendCdRecord (w : writer, {verMadeBy, verNeeded, flagsInt, wireMethod, dosTime, dosDate,
                                   wireCrc, compSize, uncompSize, relOffset,
                                   nameBytes, commentBytes, extAttrs, cdExtras}) =
    let
      val force64 = #forceZip64 (#opts w)
      val needZ64 =
        force64 orelse
        IntInf.>= (uncompSize, sentinel32Inf) orelse
        IntInf.>= (compSize, sentinel32Inf) orelse
        IntInf.>= (relOffset, sentinel32Inf)
      val () = if needZ64 then #needZ64Archive w := true else ()
      val filteredExtras =
        if needZ64 then
          List.filter (fn ZipFormat.ExtraZip64 _ => false | _ => true) cdExtras
        else cdExtras
      val fullExtras =
        (if needZ64 then
           [ZipFormat.ExtraZip64 {
              uncompressedSize = if force64 orelse IntInf.>= (uncompSize, sentinel32Inf) then SOME uncompSize else NONE,
              compressedSize = if force64 orelse IntInf.>= (compSize, sentinel32Inf) then SOME compSize else NONE,
              localHeaderOffset = if force64 orelse IntInf.>= (relOffset, sentinel32Inf) then SOME relOffset else NONE,
              diskStart = NONE
            }]
         else []) @ filteredExtras
      val cdExtraBytes =
        ZipFormat.encodeExtraFields {isCentral = true, fields = fullExtras}
        handle Size => fail (Zip.CorruptExtraField, NONE, NONE, "central extra field exceeds 65535 bytes")
      val () =
        if Word8Vector.length nameBytes > 65535 then
          fail (Zip.CorruptHeader, NONE, NONE, "ZIP entry name exceeds 65535 bytes")
        else if Word8Vector.length cdExtraBytes > 65535 then
          fail (Zip.CorruptExtraField, NONE, NONE, "central extra field exceeds 65535 bytes")
        else if Word8Vector.length commentBytes > 65535 then
          fail (Zip.CorruptHeader, NONE, NONE, "ZIP entry comment exceeds 65535 bytes")
        else ()
      val cdVerNeeded = if needZ64 then Int.max (verNeeded, 45) else verNeeded
      val cdComp32 = if force64 orelse IntInf.>= (compSize, sentinel32Inf) then sentinel32 else Word32.fromLargeInt compSize
      val cdUncomp32 = if force64 orelse IntInf.>= (uncompSize, sentinel32Inf) then sentinel32 else Word32.fromLargeInt uncompSize
      val cdOff32 = if force64 orelse IntInf.>= (relOffset, sentinel32Inf) then sentinel32 else Word32.fromLargeInt relOffset
      val cd = #cdBuf w
    in
      ByteBuf.pushU32LE (cd, sigCd);
      ByteBuf.pushU16LE (cd, verMadeBy);
      ByteBuf.pushU16LE (cd, cdVerNeeded);
      ByteBuf.pushU16LE (cd, flagsInt);
      ByteBuf.pushU16LE (cd, ZipFormat.methodToCode wireMethod);
      ByteBuf.pushU16LE (cd, dosTime);
      ByteBuf.pushU16LE (cd, dosDate);
      ByteBuf.pushU32LE (cd, wireCrc);
      ByteBuf.pushU32LE (cd, cdComp32);
      ByteBuf.pushU32LE (cd, cdUncomp32);
      ByteBuf.pushU16LE (cd, Word8Vector.length nameBytes);
      ByteBuf.pushU16LE (cd, Word8Vector.length cdExtraBytes);
      ByteBuf.pushU16LE (cd, Word8Vector.length commentBytes);
      ByteBuf.pushU16LE (cd, 0);
      ByteBuf.pushU16LE (cd, 0);
      ByteBuf.pushU32LE (cd, extAttrs);
      ByteBuf.pushU32LE (cd, cdOff32);
      ByteBuf.pushBytes (cd, nameBytes);
      ByteBuf.pushBytes (cd, cdExtraBytes);
      ByteBuf.pushBytes (cd, commentBytes);
      #entryCount w := !(#entryCount w) + 1
    end

  fun addStoredRaw (w : writer) {name : string, data : Word8Vector.vector, dosTime : DateTime.plain option} : unit =
    let
      val () =
        if !(#finished w) then fail (Zip.IoError, SOME name, NONE, "writer already finished")
        else if !(#activeEntry w) then fail (Zip.IoError, SOME name, NONE, "previous entry not ended")
        else ()
      val relOffset = IntInf.- (ByteSink.position (#sink w), #baseOff w)
      val nameBytes = Byte.stringToBytes name
      val sz = Word8Vector.length data
      val szInf = IntInf.fromInt sz
      val () =
        if Word8Vector.length nameBytes > 65535 then
          fail (Zip.CorruptHeader, SOME name, NONE, "ZIP entry name exceeds 65535 bytes")
        else if IntInf.>= (szInf, sentinel32Inf) then
          fail (Zip.SizeMismatch, SOME name, NONE, "addStoredRaw entry exceeds 32-bit size limit")
        else ()
      val isAscii = CharVector.all (fn c => Char.ord c < 128) name
      val flagsInt = if isAscii then 0 else 0x0800
      val dosPlain = Option.getOpt (dosTime, ArchiveTime.dosEpoch)
      val {dosTime = dt16, dosDate = dd16} = ArchiveTime.encodeDosDateTime dosPlain
      val crc = Crc32.compute data
      val sz32 = Word32.fromLargeInt szInf
      val lfh = ByteBuf.new (30 + Word8Vector.length nameBytes)
      val () = (
        ByteBuf.pushU32LE (lfh, 0wx04034B50);
        ByteBuf.pushU16LE (lfh, 20);
        ByteBuf.pushU16LE (lfh, flagsInt);
        ByteBuf.pushU16LE (lfh, 0); (* Store *)
        ByteBuf.pushU16LE (lfh, dt16);
        ByteBuf.pushU16LE (lfh, dd16);
        ByteBuf.pushU32LE (lfh, crc);
        ByteBuf.pushU32LE (lfh, sz32);
        ByteBuf.pushU32LE (lfh, sz32);
        ByteBuf.pushU16LE (lfh, Word8Vector.length nameBytes);
        ByteBuf.pushU16LE (lfh, 0); (* zero extra fields! *)
        ByteBuf.pushBytes (lfh, nameBytes)
      )
      val () = ByteSink.writeBytes (#sink w, ByteBuf.toVector lfh)
      val () = if sz > 0 then ByteSink.writeBytes (#sink w, data) else ()
    in
      appendCdRecord (w, {
        verMadeBy = 20,
        verNeeded = 20,
        flagsInt = flagsInt,
        wireMethod = ZipFormat.Store,
        dosTime = dt16,
        dosDate = dd16,
        wireCrc = crc,
        compSize = szInf,
        uncompSize = szInf,
        relOffset = relOffset,
        nameBytes = nameBytes,
        commentBytes = Word8Vector.fromList [],
        extAttrs = 0w0,
        cdExtras = []
      })
    end

  fun beginEntry (w : writer) (hdr : Zip.entry_header) : entry_writer =
    let
      val () =
        if !(#finished w) then fail (Zip.IoError, SOME (#name hdr), NONE, "writer already finished")
        else if !(#activeEntry w) then fail (Zip.IoError, SOME (#name hdr), NONE, "previous entry not ended")
        else ()
      val opts = #opts w
      val name = #name hdr
      val method = Option.getOpt (#method hdr, #defaultMethod opts)
      val lvl = Option.getOpt (#deflateLevel hdr, #deflateLevel opts)
      val enc =
        case #encryption hdr of
          NONE => ZipFormat.NoEncryption
        | SOME (e, _) => e

      val (dosPlain, mtimeInstOpt) =
        if #reproducible opts then
          let val inst = Option.getOpt (#fixedTime opts, DateTime.instantFromUtcPlain ArchiveTime.dosEpoch)
          in (DateTime.instantToUtcPlain inst, NONE) end
        else
          case (#mtime hdr, #dosTime hdr, #fixedTime opts) of
            (SOME inst, _, _) => (DateTime.instantToUtcPlain inst, SOME inst)
          | (NONE, SOME p, _) => (p, NONE)
          | (NONE, NONE, SOME inst) => (DateTime.instantToUtcPlain inst, SOME inst)
          | (NONE, NONE, NONE) => (ArchiveTime.dosEpoch, NONE)

      val {dosDate, dosTime} = ArchiveTime.encodeDosDateTime dosPlain
      val (encoder, lzmaEos) = makeEncoderFor (opts, method, lvl, name)

      val sink = #sink w
      val lfhPos = ByteSink.position sink
      val relOffset = IntInf.- (lfhPos, #baseOff w)
      val useDd = #useDataDescriptor opts orelse not (ByteSink.isSeekable sink) orelse
                  (enc = ZipFormat.TraditionalZipCrypto)
      val useZ64Lfh = #forceZip64 opts orelse IntInf.>= (relOffset, sentinel32Inf)

      val (wireMethod, cipherOpt, encPrefix, aesExtraOpt, aeMode) =
        case #encryption hdr of
          NONE => (method, NONE, Word8Vector.fromList [], NONE, 0)
        | SOME (ZipFormat.NoEncryption, _) => (method, NONE, Word8Vector.fromList [], NONE, 0)
        | SOME (ZipFormat.TraditionalZipCrypto, pw) =>
            let
              (* Under Data Descriptor bit 3, ZipCrypto checkByte is (dosTime >> 8) & 0xFF! *)
              val checkByte = Word8.fromInt ((dosTime div 256) mod 256)
              val {cipher, header12, rng} =
                ZipCrypto.newTraditionalEncryptorWith {password = pw, checkByte = checkByte, rng = !(#rng w)}
              val () = #rng w := rng
            in
              (method, SOME cipher, header12, NONE, 0)
            end
        | SOME (ZipFormat.WinZipAe1 strength, pw) =>
            let
              val {cipher, salt, pwdVerify, rng} =
                ZipCrypto.newAesEncryptorWith {password = pw, strength = strength, rng = !(#rng w)}
              val () = #rng w := rng
            in
              (ZipFormat.WinZipAes, SOME cipher, Word8Vector.concat [salt, pwdVerify],
               SOME (ZipFormat.ExtraWinZipAes {aeVersion = 1, strength = strength, actualMethod = method}), 1)
            end
        | SOME (ZipFormat.WinZipAe2 strength, pw) =>
            let
              val {cipher, salt, pwdVerify, rng} =
                ZipCrypto.newAesEncryptorWith {password = pw, strength = strength, rng = !(#rng w)}
              val () = #rng w := rng
            in
              (ZipFormat.WinZipAes, SOME cipher, Word8Vector.concat [salt, pwdVerify],
               SOME (ZipFormat.ExtraWinZipAes {aeVersion = 2, strength = strength, actualMethod = method}), 2)
            end
        | SOME _ => fail (Zip.UnsupportedEncryption, SOME name, NONE, "unsupported encryption for streaming writer")

      val utf8Needed = not (isPureAscii name) orelse not (isPureAscii (#comment hdr))
      val flagsInt =
        (if enc <> ZipFormat.NoEncryption then 1 else 0) +
        (if lzmaEos then 2 else 0) +
        (if useDd then 8 else 0) +
        (if utf8Needed then 2048 else 0)
      val verNeeded = versionNeededFor (method, enc, useZ64Lfh)
      val verMadeBy = 3 * 256 + Int.max (verNeeded, 30)

      val perms =
        case #unixMode hdr of
          SOME m => m
        | NONE =>
            (case #kind hdr of
               ZipFormat.Directory => 0wx01ED
             | ZipFormat.Symlink => 0wx01FF
             | _ => 0wx01A4)
      val extAttrs =
        case #externalAttrs hdr of
          SOME ea => ea
        | NONE => ZipFormat.encodeUnixExternalAttrs {kind = #kind hdr, perms = perms}

      val userExtras =
        if useZ64Lfh then
          List.filter (fn ZipFormat.ExtraZip64 _ => false | _ => true) (#extra hdr)
        else #extra hdr

      val baseExtras =
        (case aesExtraOpt of SOME a => [a] | NONE => []) @
        (if #emitExtendedTimestamp opts andalso not (#reproducible opts) then
           case mtimeInstOpt of
             SOME t => [ZipFormat.ExtraExtendedTimestamp {mtime = SOME t, atime = NONE, ctime = NONE}]
           | NONE => []
         else []) @
        userExtras

      val lfhExtras =
        (if useZ64Lfh then
           [ZipFormat.ExtraZip64 {uncompressedSize = SOME 0, compressedSize = SOME 0,
                                  localHeaderOffset = NONE, diskStart = NONE}]
         else []) @ baseExtras

      val lfhExtraBytes =
        ZipFormat.encodeExtraFields {isCentral = false, fields = lfhExtras}
        handle Size => fail (Zip.CorruptExtraField, SOME name, NONE, "local extra field exceeds 65535 bytes")
      val nameBytes = Byte.stringToBytes name
      val commentBytes = Byte.stringToBytes (#comment hdr)
      val () =
        if Word8Vector.length nameBytes > 65535 then
          fail (Zip.CorruptHeader, SOME name, NONE, "ZIP entry name exceeds 65535 bytes")
        else if Word8Vector.length lfhExtraBytes > 65535 then
          fail (Zip.CorruptExtraField, SOME name, NONE, "local extra field exceeds 65535 bytes")
        else if Word8Vector.length commentBytes > 65535 then
          fail (Zip.CorruptHeader, SOME name, NONE, "ZIP entry comment exceeds 65535 bytes")
        else ()

      val lfh = ByteBuf.new (30 + Word8Vector.length nameBytes + Word8Vector.length lfhExtraBytes)
      val () = (
        ByteBuf.pushU32LE (lfh, sigLfh);
        ByteBuf.pushU16LE (lfh, verNeeded);
        ByteBuf.pushU16LE (lfh, flagsInt);
        ByteBuf.pushU16LE (lfh, ZipFormat.methodToCode wireMethod);
        ByteBuf.pushU16LE (lfh, dosTime);
        ByteBuf.pushU16LE (lfh, dosDate);
        ByteBuf.pushU32LE (lfh, 0w0);
        ByteBuf.pushU32LE (lfh, if useZ64Lfh then sentinel32 else 0w0);
        ByteBuf.pushU32LE (lfh, if useZ64Lfh then sentinel32 else 0w0);
        ByteBuf.pushU16LE (lfh, Word8Vector.length nameBytes);
        ByteBuf.pushU16LE (lfh, Word8Vector.length lfhExtraBytes);
        ByteBuf.pushBytes (lfh, nameBytes);
        ByteBuf.pushBytes (lfh, lfhExtraBytes)
      )
      val () = ByteSink.writeBytes (sink, ByteBuf.toVector lfh)
      val () =
        if Word8Vector.length encPrefix > 0 then
          ByteSink.writeBytes (sink, encPrefix)
        else ()
      val () = #activeEntry w := true
    in
      {w = w,
       name = name,
       nameBytes = nameBytes,
       commentBytes = commentBytes,
       wireMethod = wireMethod,
       verMadeBy = verMadeBy,
       verNeeded = verNeeded,
       flagsInt = flagsInt,
       dosTime = dosTime,
       dosDate = dosDate,
       extAttrs = extAttrs,
       baseExtras = baseExtras,
       relOffset = relOffset,
       lfhPos = lfhPos,
       useDd = useDd,
       useZ64Lfh = useZ64Lfh,
       aeMode = aeMode,
       cipherOpt = cipherOpt,
       encoder = encoder,
       crc = ref Crc32.init,
       uncompSize = ref 0,
       compSize = ref (IntInf.fromInt (Word8Vector.length encPrefix)),
       closed = ref false}
    end

  fun emitEncodedChunk (ew : entry_writer, comp : Word8Vector.vector) : unit =
    if Word8Vector.length comp = 0 then ()
    else
      let
        val wire =
          case #cipherOpt ew of
            NONE => comp
          | SOME c => ZipCrypto.processChunk (c, Word8VectorSlice.full comp)
      in
        ByteSink.writeBytes (#sink (#w ew), wire);
        #compSize ew := IntInf.+ (!(#compSize ew), IntInf.fromInt (Word8Vector.length wire))
      end

  fun writeChunk (ew : entry_writer, sl : Word8VectorSlice.slice) : unit =
    if !(#closed ew) then fail (Zip.IoError, SOME (#name ew), NONE, "entry writer already closed")
    else
      let
        val n = Word8VectorSlice.length sl
      in
        if n = 0 then ()
        else
          (#crc ew := Crc32.updateSlice (!(#crc ew), sl);
           #uncompSize ew := IntInf.+ (!(#uncompSize ew), IntInf.fromInt n);
           emitEncodedChunk (ew, #feed (#encoder ew) sl))
      end

  fun endEntry (ew : entry_writer) : unit =
    if !(#closed ew) then fail (Zip.IoError, SOME (#name ew), NONE, "entry writer already closed")
    else
      let
        val () = emitEncodedChunk (ew, #finish (#encoder ew) ())
        val () =
          case #cipherOpt ew of
            SOME c =>
              let val tag = ZipCrypto.finishAuthTag c
              in
                if Word8Vector.length tag > 0 then
                  (ByteSink.writeBytes (#sink (#w ew), tag);
                   #compSize ew := IntInf.+ (!(#compSize ew), IntInf.fromInt (Word8Vector.length tag)))
                else ()
              end
          | NONE => ()
        val rawCrc = Crc32.finish (!(#crc ew))
        val uncompSize = !(#uncompSize ew)
        val compSize = !(#compSize ew)
        val wireCrc =
          if #aeMode ew = 2 then 0w0
          else if #aeMode ew = 1 andalso IntInf.< (uncompSize, 20) then 0w0
          else rawCrc
        val sink = #sink (#w ew)
        val overflow32 = IntInf.>= (uncompSize, sentinel32Inf) orelse IntInf.>= (compSize, sentinel32Inf)

        val () =
          if #useDd ew then
            let val dd = ByteBuf.new 24
            in
              ByteBuf.pushU32LE (dd, sigDataDesc);
              ByteBuf.pushU32LE (dd, wireCrc);
              if #useZ64Lfh ew orelse overflow32 then
                (ByteBuf.pushU64LE (dd, compSize);
                 ByteBuf.pushU64LE (dd, uncompSize))
              else
                (ByteBuf.pushU32LE (dd, Word32.fromLargeInt compSize);
                 ByteBuf.pushU32LE (dd, Word32.fromLargeInt uncompSize));
              ByteSink.writeBytes (sink, ByteBuf.toVector dd)
            end
          else if #useZ64Lfh ew then
            let
              val patch12 = ByteBuf.new 12
              val () = (ByteBuf.pushU32LE (patch12, wireCrc);
                        ByteBuf.pushU32LE (patch12, sentinel32);
                        ByteBuf.pushU32LE (patch12, sentinel32))
              val () = ByteSink.patchAt (sink, IntInf.+ (#lfhPos ew, 14), Word8VectorSlice.full (ByteBuf.toVector patch12))
              val z64Patch = ByteBuf.new 16
              val () = (ByteBuf.pushU64LE (z64Patch, uncompSize);
                        ByteBuf.pushU64LE (z64Patch, compSize))
              val z64Off = IntInf.+ (#lfhPos ew, IntInf.fromInt (30 + Word8Vector.length (#nameBytes ew) + 4))
            in
              ByteSink.patchAt (sink, z64Off, Word8VectorSlice.full (ByteBuf.toVector z64Patch))
            end
          else if overflow32 then
            fail (Zip.SizeMismatch, SOME (#name ew), SOME (#lfhPos ew),
                  "streamed entry exceeded 4 GiB without forceZip64 or useDataDescriptor")
          else
            let
              val patch12 = ByteBuf.new 12
              val () = (ByteBuf.pushU32LE (patch12, wireCrc);
                        ByteBuf.pushU32LE (patch12, Word32.fromLargeInt compSize);
                        ByteBuf.pushU32LE (patch12, Word32.fromLargeInt uncompSize))
            in
              ByteSink.patchAt (sink, IntInf.+ (#lfhPos ew, 14), Word8VectorSlice.full (ByteBuf.toVector patch12))
            end

        val () = appendCdRecord (#w ew, {
          verMadeBy = #verMadeBy ew,
          verNeeded = #verNeeded ew,
          flagsInt = #flagsInt ew,
          wireMethod = #wireMethod ew,
          dosTime = #dosTime ew,
          dosDate = #dosDate ew,
          wireCrc = wireCrc,
          compSize = compSize,
          uncompSize = uncompSize,
          relOffset = #relOffset ew,
          nameBytes = #nameBytes ew,
          commentBytes = #commentBytes ew,
          extAttrs = #extAttrs ew,
          cdExtras = #baseExtras ew
        })
      in
        #closed ew := true;
        #activeEntry (#w ew) := false
      end

  fun addEntry (w : writer) (hdr : Zip.entry_header, data : Word8Vector.vector) : unit =
    let
      val ew = beginEntry w hdr
      val () = writeChunk (ew, Word8VectorSlice.full data)
    in
      endEntry ew
    end

  fun addDirectory (w : writer) (name : string) : unit =
    let
      val dirName = if String.isSuffix "/" name then name else name ^ "/"
      val h0 = Zip.makeEntryHeader dirName
      val h : Zip.entry_header = {
        name = dirName,
        kind = ZipFormat.Directory,
        method = SOME ZipFormat.Store,
        deflateLevel = NONE,
        mtime = #mtime h0,
        dosTime = #dosTime h0,
        unixMode = SOME 0wx01ED,
        externalAttrs = NONE,
        comment = "",
        extra = [],
        encryption = NONE
      }
    in
      addEntry w (h, Word8Vector.fromList [])
    end

  fun addSymlink (w : writer) {name, target, mtime} : unit =
    let
      val h : Zip.entry_header = {
        name = name,
        kind = ZipFormat.Symlink,
        method = SOME ZipFormat.Store,
        deflateLevel = NONE,
        mtime = mtime,
        dosTime = NONE,
        unixMode = SOME 0wx01FF,
        externalAttrs = NONE,
        comment = "",
        extra = [],
        encryption = NONE
      }
    in
      addEntry w (h, Byte.stringToBytes target)
    end

  fun copyRawEntryWith (w : writer) (arch : Zip.archive, e : Zip.entry,
                                     override : {
                                       name : string option,
                                       comment : string option,
                                       mtime : DateTime.instant option,
                                       unixMode : Word32.word option,
                                       extra : ZipFormat.extra_field list option
                                     }) : unit =
    let
      val () =
        if !(#finished w) then fail (Zip.IoError, SOME (#name e), NONE, "writer already finished")
        else if !(#activeEntry w) then fail (Zip.IoError, SOME (#name e), NONE, "previous entry not ended")
        else ()
      val sink = #sink w
      val lfhPos = ByteSink.position sink
      val relOffset = IntInf.- (lfhPos, #baseOff w)

      val (nameBytes0, nameChanged) =
        case #name override of
          SOME newName => (Byte.stringToBytes newName, true)
        | NONE => (#rawName e, false)
      val (commentBytes0, commentChanged) =
        case #comment override of
          SOME newComm => (Byte.stringToBytes newComm, true)
        | NONE => (#rawComment e, false)

      val {dosDate = oldDosDate, dosTime = oldDosTime} = ArchiveTime.encodeDosDateTime (#dosTime e)
      val {dosDate, dosTime} =
        case #mtime override of
          SOME inst => ArchiveTime.encodeDosDateTime (DateTime.instantToUtcPlain inst)
        | NONE => {dosDate = oldDosDate, dosTime = oldDosTime}
      val () =
        if #encryption e = ZipFormat.TraditionalZipCrypto
           andalso #dataDescriptor (#flags e)
           andalso ((dosTime div 256) mod 256) <> ((oldDosTime div 256) mod 256) then
          fail (Zip.UnsupportedEncryption, SOME (#name e), NONE,
                "cannot change dosTime check byte on bit-3 Traditional ZipCrypto entry without re-encrypting")
        else ()

      val extAttrs =
        case #unixMode override of
          SOME m => ZipFormat.encodeUnixExternalAttrs {kind = #kind e, perms = m}
        | NONE => #externalAttrs e

      (* Strip stale ZIP64 extra fields (rebuilt fresh for new offset) and stale
         0x7075 / 0x6375 / 0x5455 if overridden *)
      val keptExtras =
        let
          val srcFields = Option.getOpt (#extra override, #extra e)
          fun keep f =
            case f of
              ZipFormat.ExtraZip64 _ => false
            | ZipFormat.ExtraUnicodePath _ => not nameChanged
            | ZipFormat.ExtraUnicodeComment _ => not commentChanged
            | ZipFormat.ExtraExtendedTimestamp _ => not (Option.isSome (#mtime override))
            | ZipFormat.ExtraNtfs _ => not (Option.isSome (#mtime override))
            | _ => true
          val filtered = List.filter keep srcFields
        in
          case #mtime override of
            SOME t =>
              ZipFormat.ExtraExtendedTimestamp {mtime = SOME t, atime = NONE, ctime = NONE} :: filtered
          | NONE => filtered
        end

      val uncompSize = #uncompressedSize e
      val compSize = #compressedSize e
      val force64 = #forceZip64 (#opts w)
      val needZ64Lfh = force64 orelse IntInf.>= (uncompSize, sentinel32Inf) orelse IntInf.>= (compSize, sentinel32Inf)

      val wireMethod =
        case #encryption e of
          ZipFormat.WinZipAe1 _ => ZipFormat.WinZipAes
        | ZipFormat.WinZipAe2 _ => ZipFormat.WinZipAes
        | _ => #method e

      (* Clear Data Descriptor bit 3 since sizes/CRC are known and written cleanly into LFH!
         (Except Traditional ZipCrypto where checkByte depends on bit 3!) *)
      val clearDdBit =
        #encryption e <> ZipFormat.TraditionalZipCrypto
      val baseFlagsW =
        if clearDdBit then Word32.andb (#raw (#flags e), Word32.notb 0wx0008)
        else #raw (#flags e)
      val needUtf8Bit =
        (nameChanged andalso not (isPureAscii (Option.valOf (#name override)))) orelse
        (commentChanged andalso not (isPureAscii (Option.valOf (#comment override))))
      val utf8FlippedOn = needUtf8Bit andalso not (#utf8 (#flags e))
      val flagsW =
        if needUtf8Bit then Word32.orb (baseFlagsW, 0wx0800)
        else baseFlagsW
      val flagsInt = Word32.toInt flagsW
      val keepDd = Word32.andb (flagsW, 0wx0008) <> 0w0
      val nameBytes =
        if utf8FlippedOn andalso not nameChanged then Byte.stringToBytes (#name e)
        else nameBytes0
      val commentBytes =
        if utf8FlippedOn andalso not commentChanged then Byte.stringToBytes (#comment e)
        else commentBytes0

      val lfhExtras =
        (if needZ64Lfh then
           [ZipFormat.ExtraZip64 {
              uncompressedSize = SOME (if keepDd then IntInf.fromInt 0 else uncompSize),
              compressedSize = SOME (if keepDd then IntInf.fromInt 0 else compSize),
              localHeaderOffset = NONE, diskStart = NONE
            }]
         else []) @ keptExtras
      val lfhExtraBytes =
        ZipFormat.encodeExtraFields {isCentral = false, fields = lfhExtras}
        handle Size => fail (Zip.CorruptExtraField, SOME (#name e), NONE, "local extra field exceeds 65535 bytes")
      val () =
        if Word8Vector.length nameBytes > 65535 then
          fail (Zip.CorruptHeader, SOME (#name e), NONE, "ZIP entry name exceeds 65535 bytes")
        else if Word8Vector.length lfhExtraBytes > 65535 then
          fail (Zip.CorruptExtraField, SOME (#name e), NONE, "local extra field exceeds 65535 bytes")
        else if Word8Vector.length commentBytes > 65535 then
          fail (Zip.CorruptHeader, SOME (#name e), NONE, "ZIP entry comment exceeds 65535 bytes")
        else ()
      val lfhVerNeeded = if needZ64Lfh then Int.max (#versionNeeded e, 45) else #versionNeeded e

      val lfh = ByteBuf.new (30 + Word8Vector.length nameBytes + Word8Vector.length lfhExtraBytes)
      val () = (
        ByteBuf.pushU32LE (lfh, sigLfh);
        ByteBuf.pushU16LE (lfh, lfhVerNeeded);
        ByteBuf.pushU16LE (lfh, flagsInt);
        ByteBuf.pushU16LE (lfh, ZipFormat.methodToCode wireMethod);
        ByteBuf.pushU16LE (lfh, dosTime);
        ByteBuf.pushU16LE (lfh, dosDate);
        ByteBuf.pushU32LE (lfh, if keepDd then 0w0 else #crc32 e);
        ByteBuf.pushU32LE (lfh, if needZ64Lfh then sentinel32 else if keepDd then 0w0 else Word32.fromLargeInt compSize);
        ByteBuf.pushU32LE (lfh, if needZ64Lfh then sentinel32 else if keepDd then 0w0 else Word32.fromLargeInt uncompSize);
        ByteBuf.pushU16LE (lfh, Word8Vector.length nameBytes);
        ByteBuf.pushU16LE (lfh, Word8Vector.length lfhExtraBytes);
        ByteBuf.pushBytes (lfh, nameBytes);
        ByteBuf.pushBytes (lfh, lfhExtraBytes)
      )
      val () = ByteSink.writeBytes (sink, ByteBuf.toVector lfh)
      (* Zero-recompression raw payload streaming copy! *)
      val () = Zip.streamRawCompressed (arch, e, fn sl => ByteSink.writeSlice (sink, sl))

      val () =
        if keepDd then
          let val dd = ByteBuf.new 24
          in
            ByteBuf.pushU32LE (dd, sigDataDesc);
            ByteBuf.pushU32LE (dd, #crc32 e);
            if needZ64Lfh then (ByteBuf.pushU64LE (dd, compSize); ByteBuf.pushU64LE (dd, uncompSize))
            else (ByteBuf.pushU32LE (dd, Word32.fromLargeInt compSize); ByteBuf.pushU32LE (dd, Word32.fromLargeInt uncompSize));
            ByteSink.writeBytes (sink, ByteBuf.toVector dd)
          end
        else ()
    in
      appendCdRecord (w, {
        verMadeBy = #versionMadeBy e,
        verNeeded = #versionNeeded e,
        flagsInt = flagsInt,
        wireMethod = wireMethod,
        dosTime = dosTime,
        dosDate = dosDate,
        wireCrc = #crc32 e,
        compSize = compSize,
        uncompSize = uncompSize,
        relOffset = relOffset,
        nameBytes = nameBytes,
        commentBytes = commentBytes,
        extAttrs = extAttrs,
        cdExtras = keptExtras
      })
    end

  fun copyRawEntry (w : writer) (arch : Zip.archive, e : Zip.entry) : unit =
    copyRawEntryWith w (arch, e, {name = NONE, comment = NONE, mtime = NONE, unixMode = NONE, extra = NONE})

  fun finishWriter (w : writer) : unit =
    if !(#finished w) then fail (Zip.IoError, NONE, NONE, "writer already finished")
    else if !(#activeEntry w) then fail (Zip.IoError, NONE, NONE, "cannot finish writer while entry is open")
    else
      let
        val sink = #sink w
        val opts = #opts w
        val cdStartRel = IntInf.- (ByteSink.position sink, #baseOff w)
        val cdBytes = ByteBuf.toVector (#cdBuf w)
        val cdSize = IntInf.fromInt (Word8Vector.length cdBytes)
        val () = ByteSink.writeBytes (sink, cdBytes)

        val nEnt = !(#entryCount w)
        val useZ64 =
          !(#needZ64Archive w) orelse nEnt >= 65535 orelse
          IntInf.>= (cdStartRel, sentinel32Inf) orelse IntInf.>= (cdSize, sentinel32Inf)

        val () =
          if useZ64 then
            let
              val z64OffRel = IntInf.- (ByteSink.position sink, #baseOff w)
              val z64 = ByteBuf.new 76
            in
              ByteBuf.pushU32LE (z64, sigZ64Eocd);
              ByteBuf.pushU64LE (z64, IntInf.fromInt 44);
              ByteBuf.pushU16LE (z64, 3 * 256 + 45);
              ByteBuf.pushU16LE (z64, 45);
              ByteBuf.pushU32LE (z64, 0w0);
              ByteBuf.pushU32LE (z64, 0w0);
              ByteBuf.pushU64LE (z64, IntInf.fromInt nEnt);
              ByteBuf.pushU64LE (z64, IntInf.fromInt nEnt);
              ByteBuf.pushU64LE (z64, cdSize);
              ByteBuf.pushU64LE (z64, cdStartRel);
              ByteBuf.pushU32LE (z64, sigZ64Loc);
              ByteBuf.pushU32LE (z64, 0w0);
              ByteBuf.pushU64LE (z64, z64OffRel);
              ByteBuf.pushU32LE (z64, 0w1);
              ByteSink.writeBytes (sink, ByteBuf.toVector z64)
            end
          else ()

        val commBytes = Byte.stringToBytes (#comment opts)
        val () =
          if Word8Vector.length commBytes > 65535 then
            fail (Zip.CorruptHeader, NONE, NONE, "ZIP archive comment exceeds 65535 bytes")
          else ()
        val eocd = ByteBuf.new (22 + Word8Vector.length commBytes)
        val eocdEntries = if nEnt >= 65535 orelse #forceZip64 opts then 65535 else nEnt
        val eocdCdSize = if IntInf.>= (cdSize, sentinel32Inf) orelse #forceZip64 opts then sentinel32 else Word32.fromLargeInt cdSize
        val eocdCdOff = if IntInf.>= (cdStartRel, sentinel32Inf) orelse #forceZip64 opts then sentinel32 else Word32.fromLargeInt cdStartRel
        val () = (
          ByteBuf.pushU32LE (eocd, sigEocd);
          ByteBuf.pushU16LE (eocd, 0);
          ByteBuf.pushU16LE (eocd, 0);
          ByteBuf.pushU16LE (eocd, eocdEntries);
          ByteBuf.pushU16LE (eocd, eocdEntries);
          ByteBuf.pushU32LE (eocd, eocdCdSize);
          ByteBuf.pushU32LE (eocd, eocdCdOff);
          ByteBuf.pushU16LE (eocd, Word8Vector.length commBytes);
          ByteBuf.pushBytes (eocd, commBytes);
          ByteSink.writeBytes (sink, ByteBuf.toVector eocd)
        )
        val () = #finished w := true
      in
        ByteSink.close sink
      end

  (* ---- Pull-Based Sequential Streaming Reader ---- *)

  type local_entry_info = {
    name : string,
    rawName : Word8Vector.vector,
    method : ZipFormat.method,
    encryption : ZipFormat.encryption,
    flags : ZipFormat.flags,
    crc32 : Word32.word,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    dosTime : DateTime.plain,
    utcTime : DateTime.instant option,
    extra : ZipFormat.extra_field list,
    hasDataDescriptor : bool
  }

  type stream_summary = {
    entriesRead : int,
    comment : string,
    centralDirectoryVerified : bool
  }

  type seen_entry = {
    rawName : Word8Vector.vector,
    name : string,
    crc32 : Word32.word,
    compSize : IntInf.int,
    uncompSize : IntInf.int
  }

  type reader = {
    opts : Zip.read_options,
    pb : PullBuf.t,
    entriesSeen : seen_entry list ref,
    seenNames : StringSet.set ref,
    entryCount : int ref,
    totalUncompRead : IntInf.int ref,
    atCd : bool ref,
    active : bool ref
  }

  type stream_entry = {
    r : reader,
    info : local_entry_info,
    isZ64 : bool,
    password : string option ref,
    initialized : bool ref,
    cipherOpt : ZipCrypto.cipher option ref,
    decoderOpt : Zip.stream_decoder option ref,
    compRead : IntInf.int ref,
    uncompRead : IntInf.int ref,
    crc : Word32.word ref,
    pendingOut : Word8Vector.vector ref,
    pendingPos : int ref,
    doneEntry : bool ref
  }

  fun newReader (opts : Zip.read_options) (pull : unit -> Word8Vector.vector) : reader =
    {opts = opts,
     pb = PullBuf.fromChunks {
       maxBytes = NONE,
       nextChunk = fn () =>
         let val v = pull ()
         in if Word8Vector.length v = 0 then NONE else SOME (Word8VectorSlice.full v) end
     },
     entriesSeen = ref [],
     seenNames = ref StringSet.empty,
     entryCount = ref 0,
     totalUncompRead = ref (IntInf.fromInt 0),
     atCd = ref false,
     active = ref false}

  fun readFromInstream opts ins =
    {opts = opts,
     pb = PullBuf.fromInstream {instream = ins, chunkSize = 16384, maxBytes = NONE},
     entriesSeen = ref [],
     seenNames = ref StringSet.empty,
     entryCount = ref 0,
     totalUncompRead = ref (IntInf.fromInt 0),
     atCd = ref false,
     active = ref false}

  fun readFromBytes opts data =
    {opts = opts,
     pb = PullBuf.fromBytes data,
     entriesSeen = ref [],
     seenNames = ref StringSet.empty,
     entryCount = ref 0,
     totalUncompRead = ref (IntInf.fromInt 0),
     atCd = ref false,
     active = ref false}

  fun ensureAvail (r : reader, need : int) : bool =
    PullBuf.ensure (#pb r, need) >= need

  fun takeExact (r : reader, n : int, whereMsg : string) : Word8Vector.vector =
    if n = 0 then Word8Vector.fromList []
    else
      PullBuf.takeExact (#pb r, n)
      handle PullBuf.UnexpectedEof _ =>
        fail (Zip.Truncated, NONE, SOME (PullBuf.totalRead (#pb r)), "truncated " ^ whereMsg)

  fun peekBytes (r : reader, n : int) : Word8Vector.vector option =
    if not (ensureAvail (r, n)) then NONE
    else SOME (Word8Vector.tabulate (n, fn i => Option.valOf (PullBuf.peekByte (#pb r, i))))

  fun peekU32 (r : reader) : Word32.word option =
    case peekBytes (r, 4) of
      NONE => NONE
    | SOME v => SOME (Binary.getU32LE (v, 0))

  fun decodeLocalExtra (rawExtra : Word8Vector.vector, need64 : bool) =
    let
      val fields = ZipFormat.parseExtraFields {
        raw = rawExtra, isCentral = false,
        needUncomp64 = need64, needComp64 = need64,
        needOffset64 = false, needDisk64 = false
      }
      val z64 = ref NONE
      val ntfs = ref NONE
      val extT = ref NONE
      val up = ref NONE
      val aes = ref NONE
      val () = List.app (fn f =>
        case f of
          ZipFormat.ExtraZip64 x => z64 := SOME x
        | ZipFormat.ExtraNtfs x => ntfs := SOME x
        | ZipFormat.ExtraExtendedTimestamp x => extT := SOME x
        | ZipFormat.ExtraUnicodePath {nameCrc32, unicodeName} => up := SOME (nameCrc32, unicodeName)
        | ZipFormat.ExtraWinZipAes x => aes := SOME x
        | _ => ()) fields
    in
      (fields, !z64, !ntfs, !extT, !up, !aes)
    end

  fun nextEntry (r : reader) : stream_entry option =
    if !(#atCd r) then NONE
    else if !(#active r) then
      fail (Zip.IoError, NONE, SOME (PullBuf.totalRead (#pb r)), "previous stream_entry must be drained or skipped first")
    else
      case peekU32 r of
        NONE => fail (Zip.Truncated, NONE, SOME (PullBuf.totalRead (#pb r)), "unexpected EOF before Central Directory")
      | SOME s =>
          if s = sigCd orelse s = sigEocd orelse s = sigZ64Eocd then
            (#atCd r := true; NONE)
          else if s <> sigLfh then
            fail (Zip.CorruptHeader, NONE, SOME (PullBuf.totalRead (#pb r)), "expected Local File Header signature in stream")
          else
            let
              val lfh = takeExact (r, 30, "Local File Header")
              val flagsRaw = Binary.getU16LE (lfh, 6)
              val methRaw = Binary.getU16LE (lfh, 8)
              val dosTimeRaw = Binary.getU16LE (lfh, 10)
              val dosDateRaw = Binary.getU16LE (lfh, 12)
              val crc32 = Binary.getU32LE (lfh, 14)
              val comp32 = Binary.getU32LE (lfh, 18)
              val uncomp32 = Binary.getU32LE (lfh, 22)
              val nameLen = Binary.getU16LE (lfh, 26)
              val extraLen = Binary.getU16LE (lfh, 28)
              val lims = #limits (#opts r)
              val () =
                if extraLen > #maxExtraBytes lims then
                  fail (Zip.CorruptExtraField, NONE, SOME (PullBuf.totalRead (#pb r)), "local extra field exceeds maxExtraBytes")
                else ()
              val rawName = takeExact (r, nameLen, "Local File Header name")
              val rawExtra = takeExact (r, extraLen, "Local File Header extra")
              val need64 = (comp32 = sentinel32 orelse uncomp32 = sentinel32)
              val (fields, z64Opt, ntfsOpt, extTOpt, upOpt, aesOpt) = decodeLocalExtra (rawExtra, need64)
              val flags = ZipFormat.parseFlags flagsRaw
              val name =
                if #utf8 flags then
                  (Encoding.decodeBytesWith (Encoding.Utf8, #utf8Mode (#opts r), rawName)
                   handle Encoding.EncodingError {message, ...} =>
                     fail (Zip.CorruptHeader, NONE, SOME (PullBuf.totalRead (#pb r)),
                           "invalid UTF-8 in Local File Header name: " ^ message))
                else
                  case upOpt of
                    SOME (crcExp, uName) =>
                      if Crc32.compute rawName = crcExp andalso Utf8.isValid uName then uName
                      else Encoding.decodeBytesWith (#legacyEncoding (#opts r), Encoding.Replace, rawName)
                  | NONE => Encoding.decodeBytesWith (#legacyEncoding (#opts r), Encoding.Replace, rawName)

              val uncompSize =
                case z64Opt of
                  SOME {uncompressedSize = SOME x, ...} => x
                | _ =>
                    if uncomp32 = sentinel32 then
                      fail (Zip.CorruptExtraField, SOME name, SOME (PullBuf.totalRead (#pb r)),
                            "missing or truncated local ZIP64 uncompressed size extra field")
                    else Word32.toLargeInt uncomp32
              val compSize =
                case z64Opt of
                  SOME {compressedSize = SOME x, ...} => x
                | _ =>
                    if comp32 = sentinel32 then
                      fail (Zip.CorruptExtraField, SOME name, SOME (PullBuf.totalRead (#pb r)),
                            "missing or truncated local ZIP64 compressed size extra field")
                    else Word32.toLargeInt comp32
              val dosTime = ArchiveTime.decodeDosDateTime {dosDate = dosDateRaw, dosTime = dosTimeRaw}
              val utcTime =
                case ntfsOpt of
                  SOME {mtime, ...} => SOME mtime
                | NONE => (case extTOpt of SOME {mtime = SOME t, ...} => SOME t | _ => NONE)

              val (method, enc) =
                case (aesOpt, methRaw) of
                  (SOME {aeVersion, strength, actualMethod}, 99) =>
                    (actualMethod,
                     if aeVersion = 1 then ZipFormat.WinZipAe1 strength else ZipFormat.WinZipAe2 strength)
                | (NONE, 99) =>
                    fail (Zip.CorruptExtraField, SOME name, SOME (PullBuf.totalRead (#pb r)),
                          "WinZip AES method 99 missing 0x9901 extra field")
                | _ =>
                    (ZipFormat.methodFromCode methRaw,
                     if #strongEncryption flags then ZipFormat.StrongEncryption
                     else if #encrypted flags then ZipFormat.TraditionalZipCrypto
                     else ZipFormat.NoEncryption)

              (* Enforce Zip.limits on streamed entries *)
              val nextCount = !(#entryCount r) + 1
              val () =
                case #maxEntries lims of
                  SOME m =>
                    if nextCount > m then
                      fail (Zip.EntryLimitExceeded, SOME name, SOME (PullBuf.totalRead (#pb r)),
                            "streamed entry count exceeds maxEntries limit")
                    else ()
                | NONE => ()
              val () = #entryCount r := nextCount
              val () =
                if not (#allowDuplicateNames lims) then
                  if StringSet.member (!(#seenNames r), name) then
                    fail (Zip.DuplicateEntry, SOME name, SOME (PullBuf.totalRead (#pb r)),
                          "duplicate entry name in stream: " ^ name)
                  else #seenNames r := StringSet.add (!(#seenNames r), name)
                else ()
              val () =
                if #iso21320Only lims then
                  (if enc <> ZipFormat.NoEncryption then
                     fail (Zip.Iso21320Violation, SOME name, SOME (PullBuf.totalRead (#pb r)),
                           "ISO/IEC 21320-1 forbids encryption")
                   else ();
                   case method of
                     ZipFormat.Store => ()
                   | ZipFormat.Deflate => ()
                   | _ => fail (Zip.Iso21320Violation, SOME name, SOME (PullBuf.totalRead (#pb r)),
                                "ISO/IEC 21320-1 permits only Store and Deflate"))
                else ()
              val () =
                if not (#dataDescriptor flags) then
                  (case #maxEntryUncompressed lims of
                     SOME m =>
                       if IntInf.> (uncompSize, m) then
                         fail (Zip.OutputLimitExceeded, SOME name, SOME (PullBuf.totalRead (#pb r)),
                               "streamed entry size exceeds maxEntryUncompressed limit")
                       else ()
                   | NONE => ();
                   case #maxTotalUncompressed lims of
                     SOME m =>
                       if IntInf.> (IntInf.+ (!(#totalUncompRead r), uncompSize), m) then
                         fail (Zip.OutputLimitExceeded, SOME name, SOME (PullBuf.totalRead (#pb r)),
                               "streamed total uncompressed size exceeds maxTotalUncompressed limit")
                       else ()
                   | NONE => ();
                   ArchiveLimits.checkCompressionRatio {
                     maxRatio = #maxCompressionRatio lims,
                     ratioMinBytes = #ratioMinBytes lims,
                     compressed = compSize,
                     uncompressed = uncompSize,
                     onExceeded = fn msg => fail (Zip.RatioLimitExceeded, SOME name, NONE, msg)
                   })
                else ()

              val info : local_entry_info = {
                name = name,
                rawName = rawName,
                method = method,
                encryption = enc,
                flags = flags,
                crc32 = crc32,
                compressedSize = compSize,
                uncompressedSize = uncompSize,
                dosTime = dosTime,
                utcTime = utcTime,
                extra = fields,
                hasDataDescriptor = #dataDescriptor flags
              }
              val () = #active r := true
            in
              SOME {
                r = r,
                info = info,
                isZ64 = Option.isSome z64Opt,
                password = ref NONE,
                initialized = ref false,
                cipherOpt = ref NONE,
                decoderOpt = ref NONE,
                compRead = ref 0,
                uncompRead = ref 0,
                crc = ref Crc32.init,
                pendingOut = ref (Word8Vector.fromList []),
                pendingPos = ref 0,
                doneEntry = ref false
              }
            end

  fun entryInfo (se : stream_entry) = #info se
  fun setPassword (se : stream_entry, pw : string) = #password se := SOME pw

  fun mapStreamErr (nm, Deflate.CompressError {code, message, ...}) =
    let
      val kind =
        if code = "OUTPUT-LIMIT" then Zip.OutputLimitExceeded
        else if code = "LZMA-DICT-LIMIT" orelse code = "ZSTD-WINDOW-LIMIT" then Zip.CodecLimitExceeded
        else if code = "TRUNCATED" then Zip.Truncated
        else Zip.CorruptHeader
    in fail (kind, SOME nm, NONE, code ^ ": " ^ message) end
    | mapStreamErr (_, ex) = raise ex

  fun initStreamEntry (se : stream_entry) : unit =
    if !(#initialized se) then ()
    else
      let
        val r = #r se
        val info = #info se
        val opts = #opts r
        val lims = #limits opts
        val maxOut = #maxEntryUncompressed lims
        val nm = #name info

        val () =
          case #encryption info of
            ZipFormat.NoEncryption => ()
          | ZipFormat.StrongEncryption =>
              fail (Zip.UnsupportedEncryption, SOME nm, NONE, "PKWARE Strong Encryption is unsupported")
          | ZipFormat.TraditionalZipCrypto =>
              (case !(#password se) of
                 NONE => fail (Zip.PasswordRequired, SOME nm, NONE, "password required")
               | SOME pw =>
                   let
                     val () =
                       if not (#hasDataDescriptor info) andalso IntInf.< (#compressedSize info, 12) then
                         fail (Zip.Truncated, SOME nm, NONE, "truncated Traditional ZipCrypto entry")
                       else ()
                     val hdr12 = takeExact (r, 12, "ZipCrypto header")
                     val checkByte =
                       if #hasDataDescriptor info then
                         let val {dosTime, ...} = ArchiveTime.encodeDosDateTime (#dosTime info)
                         in Word8.fromInt ((dosTime div 256) mod 256) end
                       else Word8.fromInt (Word32.toInt (Word32.>> (#crc32 info, 0w24)))
                     val c = ZipCrypto.newTraditionalDecryptor {password = pw, header12 = hdr12, checkByte = checkByte}
                       handle ZipCrypto.CryptoError {message, ...} => fail (Zip.WrongPassword, SOME nm, NONE, message)
                   in
                     #cipherOpt se := SOME c;
                     #compRead se := IntInf.+ (!(#compRead se), 12)
                   end)
          | ZipFormat.WinZipAe1 strength =>
              (case !(#password se) of
                 NONE => fail (Zip.PasswordRequired, SOME nm, NONE, "password required")
               | SOME pw =>
                   let
                     val sLen = ZipCrypto.saltLength strength
                     val () =
                       if not (#hasDataDescriptor info) andalso IntInf.< (#compressedSize info, IntInf.fromInt (sLen + 12)) then
                         fail (Zip.Truncated, SOME nm, NONE, "truncated WinZip AES entry")
                       else ()
                     val salt = takeExact (r, sLen, "WinZip AES salt")
                     val pv = takeExact (r, 2, "WinZip AES pwdVerify")
                     val c = ZipCrypto.newAesDecryptor {password = pw, strength = strength, salt = salt, pwdVerify = pv}
                       handle ZipCrypto.CryptoError {message, ...} => fail (Zip.WrongPassword, SOME nm, NONE, message)
                   in
                     #cipherOpt se := SOME c;
                     #compRead se := IntInf.+ (!(#compRead se), IntInf.fromInt (sLen + 2))
                   end)
          | ZipFormat.WinZipAe2 strength =>
              (case !(#password se) of
                 NONE => fail (Zip.PasswordRequired, SOME nm, NONE, "password required")
               | SOME pw =>
                   let
                     val sLen = ZipCrypto.saltLength strength
                     val () =
                       if not (#hasDataDescriptor info) andalso IntInf.< (#compressedSize info, IntInf.fromInt (sLen + 12)) then
                         fail (Zip.Truncated, SOME nm, NONE, "truncated WinZip AES entry")
                       else ()
                     val salt = takeExact (r, sLen, "WinZip AES salt")
                     val pv = takeExact (r, 2, "WinZip AES pwdVerify")
                     val c = ZipCrypto.newAesDecryptor {password = pw, strength = strength, salt = salt, pwdVerify = pv}
                       handle ZipCrypto.CryptoError {message, ...} => fail (Zip.WrongPassword, SOME nm, NONE, message)
                   in
                     #cipherOpt se := SOME c;
                     #compRead se := IntInf.+ (!(#compRead se), IntInf.fromInt (sLen + 2))
                   end)

        val code = ZipFormat.methodToCode (#method info)
        fun wrap d : Zip.stream_decoder =
          {feed = fn sl => #feed d sl handle ex => mapStreamErr (nm, ex),
           finish = fn () => #finish d () handle ex => mapStreamErr (nm, ex)}

        val dec =
          case findCustomCodec (#codecs opts, code) of
            SOME c => wrap (#newDecoder c maxOut)
          | NONE =>
              case #method info of
                ZipFormat.Store =>
                  let val outCnt = ref (0 : IntInf.int)
                  in
                    {feed = fn sl =>
                       let
                         val n = Word8VectorSlice.length sl
                         val next = IntInf.+ (!outCnt, IntInf.fromInt n)
                         val () =
                           case maxOut of
                             SOME m => if IntInf.> (next, m) then fail (Zip.OutputLimitExceeded, SOME nm, NONE, "stored entry exceeds maxEntryUncompressed") else ()
                           | NONE => ()
                         val () = outCnt := next
                       in {out = Word8VectorSlice.vector sl, consumed = n, finished = false} end,
                     finish = fn () => ()}
                  end
              | ZipFormat.Deflate =>
                  let val inf = DeflateStream.newInflater {maxOutput = maxOut, deflate64 = false}
                  in wrap {feed = fn sl => DeflateStream.inflateChunk (inf, sl), finish = fn () => DeflateStream.finishInflate inf} end
              | ZipFormat.Deflate64 =>
                  let val inf = DeflateStream.newInflater {maxOutput = maxOut, deflate64 = true}
                  in wrap {feed = fn sl => DeflateStream.inflateChunk (inf, sl), finish = fn () => DeflateStream.finishInflate inf} end
              | ZipFormat.Bzip2 =>
                  let val inf = Bzip2.newInflater {maxOutput = maxOut, multiStream = false}
                  in wrap {feed = fn sl => Bzip2.inflateChunk (inf, sl), finish = fn () => Bzip2.finishInflate inf} end
              | ZipFormat.Lzma =>
                  let
                    val lzOpts : Lzma.decode_options = {
                      maxOutput = maxOut,
                      maxDictSize = #maxLzmaDictBytes lims,
                      uncompressedSize = if #hasDataDescriptor info orelse #lzmaEosMarker (#flags info) then NONE else SOME (#uncompressedSize info)
                    }
                    val inf = Lzma.newZipInflater lzOpts
                  in wrap {feed = fn sl => Lzma.inflateChunk (inf, sl), finish = fn () => Lzma.finishInflate inf} end
              | ZipFormat.Zstd =>
                  let
                    val zOpts : Zstd.decode_options = {
                      maxOutput = maxOut,
                      maxWindowBytes = #maxZstdWindowBytes lims,
                      multiFrame = false
                    }
                    val inf = Zstd.newInflater zOpts
                  in wrap {feed = fn sl => Zstd.inflateChunk (inf, sl), finish = fn () => Zstd.finishInflate inf} end
              | _ =>
                  fail (Zip.UnsupportedMethod code, SOME nm, NONE,
                        "unsupported ZIP compression method " ^ Int.toString code)
      in
        #decoderOpt se := SOME dec;
        #initialized se := true
      end

  fun finalizeStreamEntry (se : stream_entry) : unit =
    let
      val r = #r se
      val info = #info se
      val nm = #name info
      val () =
        case !(#decoderOpt se) of
          SOME dec => #finish dec ()
        | NONE => ()

      (* If WinZip AES, read and verify trailing 10-byte HMAC-SHA1-80 *)
      val isAes =
        case #encryption info of
          ZipFormat.WinZipAe1 _ => true
        | ZipFormat.WinZipAe2 _ => true
        | _ => false
      val () =
        if isAes then
          let
            val tag10 = takeExact (r, 10, "WinZip AES auth tag")
            val () = #compRead se := IntInf.+ (!(#compRead se), 10)
          in
            case !(#cipherOpt se) of
              SOME c =>
                (ZipCrypto.verifyAuthTag (c, tag10)
                 handle ZipCrypto.CryptoError {message, ...} =>
                   fail (Zip.AuthenticationFailed, SOME nm, NONE, message))
            | NONE => ()
          end
        else ()

      val actualComp = !(#compRead se)
      val actualUncomp = !(#uncompRead se)
      val actualCrc = Crc32.finish (!(#crc se))

      val (expCrc, expComp, expUncomp) =
        if #hasDataDescriptor info then
          let
            fun isNextSig w =
              w = sigLfh orelse w = sigCd orelse w = sigEocd orelse w = sigZ64Eocd
            val w0 =
              case peekU32 r of
                SOME w => w
              | NONE => fail (Zip.Truncated, SOME nm, NONE, "truncated Data Descriptor")
            val force64 =
              #isZ64 se orelse IntInf.>= (actualComp, sentinel32Inf) orelse IntInf.>= (actualUncomp, sentinel32Inf)
            (* Disambiguate signatured vs signatureless DD (including the 1-in-2^32 case where
               actualCrc = 0x08074B50) and 32-bit vs 64-bit DD by peeking ahead! *)
            fun matchesAt (v : Word8Vector.vector, off : int, is64 : bool) : bool =
              let
                val ddLen = if is64 then 20 else 12
              in
                Word8Vector.length v >= off + ddLen + 4 andalso
                let
                  val c = if is64 then Binary.getU64LE (v, off + 4) else Word32.toLargeInt (Binary.getU32LE (v, off + 4))
                  val u = if is64 then Binary.getU64LE (v, off + 12) else Word32.toLargeInt (Binary.getU32LE (v, off + 8))
                  val nxt = Binary.getU32LE (v, off + ddLen)
                in
                  c = actualComp andalso u = actualUncomp andalso isNextSig nxt
                end
              end
            val peeked =
              let val avail = Int.min (28, PullBuf.ensure (#pb r, 28))
              in Word8Vector.tabulate (avail, fn i => Option.valOf (PullBuf.peekByte (#pb r, i))) end
            val (hasSig, use64) =
              if w0 = sigDataDesc then
                if force64 then
                  if matchesAt (peeked, 4, true) then (true, true)
                  else if w0 = actualCrc andalso matchesAt (peeked, 0, true) then (false, true)
                  else (true, true)
                else if matchesAt (peeked, 4, false) then (true, false)
                else if matchesAt (peeked, 4, true) then (true, true)
                else if w0 = actualCrc andalso matchesAt (peeked, 0, false) then (false, false)
                else if w0 = actualCrc andalso matchesAt (peeked, 0, true) then (false, true)
                else (true, false)
              else if force64 then (false, true)
              else if matchesAt (peeked, 0, false) then (false, false)
              else if matchesAt (peeked, 0, true) then (false, true)
              else (false, false)
            val _ = if hasSig then ignore (takeExact (r, 4, "Data Descriptor signature")) else ()
          in
            if use64 then
              let
                val dd = takeExact (r, 20, "ZIP64 Data Descriptor")
              in
                (Binary.getU32LE (dd, 0), Binary.getU64LE (dd, 4), Binary.getU64LE (dd, 12))
              end
            else
              let
                val dd = takeExact (r, 12, "Data Descriptor")
              in
                (Binary.getU32LE (dd, 0),
                 Word32.toLargeInt (Binary.getU32LE (dd, 4)),
                 Word32.toLargeInt (Binary.getU32LE (dd, 8)))
              end
          end
        else
          (#crc32 info, #compressedSize info, #uncompressedSize info)

      val skipCrc =
        case #encryption info of
          ZipFormat.WinZipAe2 _ => true
        | ZipFormat.WinZipAe1 _ => IntInf.< (expUncomp, 20) andalso expCrc = 0w0
        | _ => false

      val () =
        if actualUncomp <> expUncomp then
          fail (Zip.SizeMismatch, SOME nm, NONE, "streamed uncompressed size mismatch")
        else if actualComp <> expComp then
          fail (Zip.SizeMismatch, SOME nm, NONE, "streamed compressed size mismatch")
        else if not skipCrc andalso actualCrc <> expCrc then
          fail (Zip.ChecksumMismatch, SOME nm, NONE, "streamed CRC-32 checksum mismatch")
        else ()

      val () =
        #entriesSeen r := {
          rawName = #rawName info, name = nm,
          crc32 = expCrc, compSize = expComp, uncompSize = expUncomp
        } :: !(#entriesSeen r)
      val () = #doneEntry se := true
      val () = #active r := false
    in () end

  fun readChunk (se : stream_entry, maxBytes : int) : Word8Vector.vector =
    if maxBytes <= 0 orelse !(#doneEntry se) then Word8Vector.fromList []
    else
      let
        val () = initStreamEntry se
        fun servePending () =
          let
            val pend = !(#pendingOut se)
            val pp = !(#pendingPos se)
            val avail = Word8Vector.length pend - pp
          in
            if avail <= 0 then NONE
            else
              let
                val take = Int.min (maxBytes, avail)
                val v = Word8VectorSlice.vector (Word8VectorSlice.slice (pend, pp, SOME take))
              in
                if pp + take >= Word8Vector.length pend then
                  (#pendingOut se := Word8Vector.fromList []; #pendingPos se := 0)
                else
                  #pendingPos se := pp + take;
                SOME v
              end
          end
      in
        case servePending () of
          SOME v => v
        | NONE =>
            let
              val r = #r se
              val info = #info se
              val lims = #limits (#opts r)
              val nm = #name info
              val dec = Option.valOf (!(#decoderOpt se))
              val isAes =
                case #encryption info of
                  ZipFormat.WinZipAe1 _ => true
                | ZipFormat.WinZipAe2 _ => true
                | _ => false
              val aesTagReserve = if isAes then 10 else 0

              fun accountOutput (out : Word8Vector.vector) : int =
                let val outLen = Word8Vector.length out
                in
                  if outLen > 0 then
                    let
                      val nextEntryOut = IntInf.+ (!(#uncompRead se), IntInf.fromInt outLen)
                      val nextTotalOut = IntInf.+ (!(#totalUncompRead r), IntInf.fromInt outLen)
                      val () = #uncompRead se := nextEntryOut
                      val () = #totalUncompRead r := nextTotalOut
                      val () =
                        case #maxEntryUncompressed lims of
                          SOME m =>
                            if IntInf.> (nextEntryOut, m) then
                              fail (Zip.OutputLimitExceeded, SOME nm, NONE,
                                    "streamed entry exceeds maxEntryUncompressed limit")
                            else ()
                        | NONE => ()
                      val () =
                        case #maxTotalUncompressed lims of
                          SOME m =>
                            if IntInf.> (nextTotalOut, m) then
                              fail (Zip.OutputLimitExceeded, SOME nm, NONE,
                                    "streamed total size exceeds maxTotalUncompressed limit")
                            else ()
                        | NONE => ()
                      val () =
                        ArchiveLimits.checkCompressionRatio {
                          maxRatio = #maxCompressionRatio lims,
                          ratioMinBytes = #ratioMinBytes lims,
                          compressed = !(#compRead se),
                          uncompressed = nextEntryOut,
                          onExceeded = fn msg => fail (Zip.RatioLimitExceeded, SOME nm, NONE, msg)
                        }
                      val () =
                        if not (#hasDataDescriptor info) andalso IntInf.> (nextEntryOut, #uncompressedSize info) then
                          fail (Zip.SizeMismatch, SOME nm, NONE,
                                "streamed decompressed size exceeds Local File Header uncompressed size")
                        else ()
                      val () = #crc se := Crc32.update (!(#crc se), out)
                      val () = #pendingOut se := out
                      val () = #pendingPos se := 0
                    in
                      outLen
                    end
                  else 0
                end

              fun pumpUntilOut (minNeed : int) =
                if #hasDataDescriptor info then
                  (* Self-terminating stream: feed available bytes and rewind unconsumed *)
                  if #method info = ZipFormat.Store then
                    fail (Zip.CorruptHeader, SOME nm, NONE,
                          "streaming Store entry with Data Descriptor and unknown length is ambiguous")
                  else if not (ensureAvail (r, minNeed)) then
                    fail (Zip.Truncated, SOME nm, NONE, "unexpected EOF in streamed entry")
                  else
                    let
                      val avail = Int.min (16384, PullBuf.available (#pb r))
                      val (feedVec, isCipher) =
                        case !(#cipherOpt se) of
                          NONE =>
                            (Word8Vector.tabulate (avail, fn i => Option.valOf (PullBuf.peekByte (#pb r, i))), false)
                        | SOME _ =>
                            (* Under streaming cipher + Data Descriptor, feed 1 byte at a time
                               so decrypting beyond stream end does not advance cipher state! *)
                            (Word8Vector.fromList [Option.valOf (PullBuf.peekByte (#pb r, 0))], true)
                      val feedSl = Word8VectorSlice.full feedVec
                      val compSl =
                        case !(#cipherOpt se) of
                          NONE => feedSl
                        | SOME c => Word8VectorSlice.full (ZipCrypto.processChunk (c, feedSl))
                      val {out, consumed, finished} = #feed dec compSl
                      val advance = if isCipher then 1 else consumed
                      val _ = PullBuf.drop (#pb r, IntInf.fromInt advance)
                      val () = #compRead se := IntInf.+ (!(#compRead se), IntInf.fromInt advance)
                      val outLen = accountOutput out
                    in
                      if finished then
                        (finalizeStreamEntry se;
                         case servePending () of SOME v => v | NONE => Word8Vector.fromList [])
                      else if outLen > 0 then
                        Option.valOf (servePending ())
                      else if advance = 0 then
                        (* Avoid infinite loop when decoder needs more buffered bytes or input is truncated *)
                        if avail >= 16384 then
                          fail (Zip.CorruptHeader, SOME nm, NONE, "stream decoder stalled without consuming input")
                        else pumpUntilOut (avail + 1)
                      else pumpUntilOut 1
                    end
                else
                  (* Known compressed size from Local File Header *)
                  let
                    val payloadTarget = IntInf.- (#compressedSize info, IntInf.fromInt aesTagReserve)
                    val rem = IntInf.- (payloadTarget, !(#compRead se))
                  in
                    if IntInf.<= (rem, 0) then
                      (finalizeStreamEntry se;
                       case servePending () of SOME v => v | NONE => Word8Vector.fromList [])
                    else
                      let
                        val take = if IntInf.< (rem, IntInf.fromInt 16384) then IntInf.toInt rem else 16384
                        val rawChunk = takeExact (r, take, "entry payload")
                        val () = #compRead se := IntInf.+ (!(#compRead se), IntInf.fromInt take)
                        val compChunk =
                          case !(#cipherOpt se) of
                            NONE => rawChunk
                          | SOME c => ZipCrypto.processChunk (c, Word8VectorSlice.full rawChunk)
                        val {out, ...} = #feed dec (Word8VectorSlice.full compChunk)
                        val outLen = accountOutput out
                      in
                        if outLen > 0 then Option.valOf (servePending ())
                        else pumpUntilOut 1
                      end
                  end
            in
              pumpUntilOut 1
            end
      end

  fun readAll (se : stream_entry) : Word8Vector.vector =
    let
      fun loop acc =
        let val c = readChunk (se, 65536)
        in
          if Word8Vector.length c = 0 then
            (case acc of
               [] => Word8Vector.fromList []
             | [only] => only
             | xs => Word8Vector.concat (List.rev xs))
          else loop (c :: acc)
        end
    in
      loop []
    end

  fun skipEntry (se : stream_entry) : unit =
    if !(#doneEntry se) then ()
    else
      let
        fun drain () =
          if Word8Vector.length (readChunk (se, 65536)) = 0 then ()
          else drain ()
      in
        drain ()
      end

  fun finishReader (r : reader) : stream_summary =
    let
      val () =
        if !(#active r) then
          fail (Zip.IoError, NONE, SOME (PullBuf.totalRead (#pb r)), "cannot finishReader while an entry is still active")
        else ()
      val seen = List.rev (!(#entriesSeen r))
      val expectedCount = List.length seen

      val lims = #limits (#opts r)

      fun auditCd (remSeen : seen_entry list) : bool =
        case peekU32 r of
          NONE => fail (Zip.Truncated, NONE, SOME (PullBuf.totalRead (#pb r)), "unexpected EOF in Central Directory")
        | SOME s =>
            if s = sigCd then
              let
                val hdr = takeExact (r, 46, "Central Directory header")
                val crc32 = Binary.getU32LE (hdr, 16)
                val comp32 = Binary.getU32LE (hdr, 20)
                val uncomp32 = Binary.getU32LE (hdr, 24)
                val nameLen = Binary.getU16LE (hdr, 28)
                val extraLen = Binary.getU16LE (hdr, 30)
                val commLen = Binary.getU16LE (hdr, 32)
                val () =
                  if extraLen > #maxExtraBytes lims then
                    fail (Zip.CorruptExtraField, NONE, SOME (PullBuf.totalRead (#pb r)),
                          "CD extra field exceeds maxExtraBytes limit")
                  else if commLen > #maxCommentBytes lims then
                    fail (Zip.CorruptCentralDirectory, NONE, SOME (PullBuf.totalRead (#pb r)),
                          "CD entry comment exceeds maxCommentBytes limit")
                  else ()
                val rawName = takeExact (r, nameLen, "CD name")
                val rawExtra = takeExact (r, extraLen, "CD extra")
                val _ = takeExact (r, commLen, "CD comment")
                val needU64 = (uncomp32 = sentinel32)
                val needC64 = (comp32 = sentinel32)
                val fields = ZipFormat.parseExtraFields {
                  raw = rawExtra, isCentral = true,
                  needUncomp64 = needU64,
                  needComp64 = needC64,
                  needOffset64 = (Binary.getU32LE (hdr, 42) = sentinel32),
                  needDisk64 = (Binary.getU16LE (hdr, 34) = 0xFFFF)
                }
                val z64Opt = List.foldl (fn (ZipFormat.ExtraZip64 z, _) => SOME z | (_, a) => a) NONE fields
                val uncomp =
                  case z64Opt of
                    SOME {uncompressedSize = SOME x, ...} => x
                  | _ =>
                      if needU64 then
                        fail (Zip.CorruptExtraField, NONE, SOME (PullBuf.totalRead (#pb r)),
                              "CD entry missing ZIP64 uncompressed size extra field")
                      else Word32.toLargeInt uncomp32
                val comp =
                  case z64Opt of
                    SOME {compressedSize = SOME x, ...} => x
                  | _ =>
                      if needC64 then
                        fail (Zip.CorruptExtraField, NONE, SOME (PullBuf.totalRead (#pb r)),
                              "CD entry missing ZIP64 compressed size extra field")
                      else Word32.toLargeInt comp32
              in
                case remSeen of
                  [] => fail (Zip.LocalCentralMismatch, NONE, SOME (PullBuf.totalRead (#pb r)),
                              "Central Directory has more entries than Local File Headers")
                | exp :: rest =>
                    if #checkLocalCentralConsistency lims andalso
                       (rawName <> #rawName exp orelse crc32 <> #crc32 exp orelse
                        comp <> #compSize exp orelse uncomp <> #uncompSize exp) then
                      fail (Zip.LocalCentralMismatch, SOME (#name exp), SOME (PullBuf.totalRead (#pb r)),
                            "Central Directory entry disagrees with streamed Local File Header")
                    else auditCd rest
              end
            else
              (if not (null remSeen) andalso #checkLocalCentralConsistency lims then
                 fail (Zip.LocalCentralMismatch, NONE, SOME (PullBuf.totalRead (#pb r)),
                       "Central Directory has fewer entries than streamed Local File Headers")
               else ();
               true)

      val cdOk = auditCd seen

      (* Consume optional ZIP64 EOCD + ZIP64 Locator safely without IntInf.toInt overflow or OOM *)
      val () =
        case peekU32 r of
          SOME s =>
            if s = sigZ64Eocd then
              let
                val h12 = takeExact (r, 12, "ZIP64 EOCD")
                val recSize = Binary.getU64LE (h12, 4)
                val maxRec = IntInf.fromInt (44 + #maxExtraBytes lims)
                val () =
                  if IntInf.< (recSize, 44) then
                    fail (Zip.CorruptCentralDirectory, NONE, SOME (PullBuf.totalRead (#pb r)),
                          "ZIP64 EOCD record size smaller than 44 bytes")
                  else if IntInf.> (recSize, maxRec) then
                    fail (Zip.CorruptCentralDirectory, NONE, SOME (PullBuf.totalRead (#pb r)),
                          "ZIP64 EOCD record size exceeds limit")
                  else ()
                val dropped = PullBuf.drop (#pb r, recSize)
                val () =
                  if dropped <> recSize then
                    fail (Zip.Truncated, NONE, SOME (PullBuf.totalRead (#pb r)), "truncated ZIP64 EOCD body")
                  else ()
                val _ =
                  case peekU32 r of
                    SOME s2 => if s2 = sigZ64Loc then ignore (takeExact (r, 20, "ZIP64 Locator")) else ()
                  | NONE => ()
              in () end
            else ()
        | NONE => ()

      val commentStr =
        case peekU32 r of
          SOME s =>
            if s = sigEocd then
              let
                val eocd = takeExact (r, 22, "EOCD")
                val commLen = Binary.getU16LE (eocd, 20)
                val () =
                  if commLen > #maxCommentBytes lims then
                    fail (Zip.CorruptCentralDirectory, NONE, SOME (PullBuf.totalRead (#pb r)),
                          "archive comment exceeds maxCommentBytes limit")
                  else ()
                val rawComm = takeExact (r, commLen, "archive comment")
                val () =
                  if not (#allowTrailingBytes lims) andalso PullBuf.ensure (#pb r, 1) > 0 then
                    fail (Zip.CorruptCentralDirectory, NONE, SOME (PullBuf.totalRead (#pb r)),
                          "unexpected trailing bytes after ZIP EOCD")
                  else ()
              in
                if Utf8.isValid (Byte.bytesToString rawComm) then Byte.bytesToString rawComm
                else Encoding.decodeBytesWith (#legacyEncoding (#opts r), Encoding.Replace, rawComm)
              end
            else fail (Zip.CorruptCentralDirectory, NONE, SOME (PullBuf.totalRead (#pb r)),
                       "expected ZIP End of Central Directory signature")
        | NONE => fail (Zip.Truncated, NONE, SOME (PullBuf.totalRead (#pb r)),
                        "missing ZIP End of Central Directory record")
    in
      {entriesRead = expectedCount, comment = commentStr, centralDirectoryVerified = cdOk}
    end
end
