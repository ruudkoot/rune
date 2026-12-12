(* Safe-by-default random-access 7z archive reader, multi-volume opener,
   general Coder DAG executor, single-pass solid-block extractor, validator,
   and one-shot creator (docs/plans/lib/7zip.md, M7).

   Implements: SEVEN_ZIP *)
structure SevenZip :> SEVEN_ZIP =
struct
  datatype error_kind =
      NotA7z
    | Truncated
    | CorruptHeader
    | CorruptFolder
    | DuplicateEntry
    | UnsafePath of SevenZipFormat.path_issue
    | OutputLimitExceeded
    | RatioLimitExceeded
    | EntryLimitExceeded
    | HeaderLimitExceeded
    | DictLimitExceeded
    | KdfLimitExceeded
    | ChecksumMismatch
    | SizeMismatch
    | PasswordRequired
    | WrongPassword
    | UnsupportedMethod of string
    | IoError

  exception SevenZipError of {
    kind : error_kind,
    entry : string option,
    offset : IntInf.int option,
    message : string
  }

  fun fail (kind, entry, offset, msg) =
    raise SevenZipError {kind = kind, entry = entry, offset = offset, message = msg}

  type limits = {
    maxEntries : int option,
    maxEntryUncompressed : IntInf.int option,
    maxFolderUncompressed : IntInf.int option,
    maxTotalUncompressed : IntInf.int option,
    maxCompressionRatio : int option,
    ratioMinBytes : IntInf.int,
    maxHeaderBytes : int,
    maxHeaderChainDepth : int,
    maxCodersPerFolder : int,
    maxDictSize : int,
    maxPpmdMemBytes : int,
    maxKdfCyclesPower : int,
    maxScanBytes : IntInf.int,
    allowPrefixBytes : bool,
    allowTrailingBytes : bool,
    allowDuplicateNames : bool
  }

  val defaultLimits : limits = {
    maxEntries = SOME 65536,
    maxEntryUncompressed = SOME (IntInf.fromInt (256 * 1024 * 1024)),
    maxFolderUncompressed = SOME (IntInf.fromInt (256 * 1024 * 1024)),
    maxTotalUncompressed = SOME (IntInf.* (IntInf.fromInt 1024, IntInf.fromInt (1024 * 1024))),
    maxCompressionRatio = SOME 1000,
    ratioMinBytes = IntInf.fromInt (1024 * 1024),
    maxHeaderBytes = 16 * 1024 * 1024,
    maxHeaderChainDepth = 4,
    maxCodersPerFolder = 16,
    maxDictSize = 67108864,
    maxPpmdMemBytes = 67108864,
    maxKdfCyclesPower = SevenZipCrypto.defaultMaxCyclesPower,
    maxScanBytes = IntInf.fromInt (4 * 1024 * 1024),
    allowPrefixBytes = true,
    allowTrailingBytes = true,
    allowDuplicateNames = true
  }

  val strictLimits : limits = {
    maxEntries = SOME 65536,
    maxEntryUncompressed = SOME (IntInf.fromInt (256 * 1024 * 1024)),
    maxFolderUncompressed = SOME (IntInf.fromInt (256 * 1024 * 1024)),
    maxTotalUncompressed = SOME (IntInf.* (IntInf.fromInt 1024, IntInf.fromInt (1024 * 1024))),
    maxCompressionRatio = SOME 1000,
    ratioMinBytes = IntInf.fromInt (1024 * 1024),
    maxHeaderBytes = 16 * 1024 * 1024,
    maxHeaderChainDepth = 4,
    maxCodersPerFolder = 16,
    maxDictSize = 67108864,
    maxPpmdMemBytes = 67108864,
    maxKdfCyclesPower = SevenZipCrypto.defaultMaxCyclesPower,
    maxScanBytes = IntInf.fromInt 0,
    allowPrefixBytes = false,
    allowTrailingBytes = false,
    allowDuplicateNames = false
  }

  val lenientLimits : limits = {
    maxEntries = SOME 262144,
    maxEntryUncompressed = SOME (IntInf.fromInt (512 * 1024 * 1024)),
    maxFolderUncompressed = SOME (IntInf.fromInt (512 * 1024 * 1024)),
    maxTotalUncompressed = SOME (IntInf.* (IntInf.fromInt 2048, IntInf.fromInt (1024 * 1024))),
    maxCompressionRatio = SOME 10000,
    ratioMinBytes = IntInf.fromInt (1024 * 1024),
    maxHeaderBytes = 32 * 1024 * 1024,
    maxHeaderChainDepth = 6,
    maxCodersPerFolder = 32,
    maxDictSize = 134217728,
    maxPpmdMemBytes = 134217728,
    maxKdfCyclesPower = SevenZipCrypto.defaultMaxCyclesPower,
    maxScanBytes = IntInf.fromInt (16 * 1024 * 1024),
    allowPrefixBytes = true,
    allowTrailingBytes = true,
    allowDuplicateNames = true
  }

  type read_options = {
    limits : limits,
    password : string option
  }

  val defaultReadOptions : read_options = {
    limits = defaultLimits,
    password = NONE
  }

  type folder_info = {
    index : int,
    packOffset : IntInf.int,
    packSizes : IntInf.int list,
    totalPackSize : IntInf.int,
    unpackSize : IntInf.int,
    methods : SevenZipFormat.method_id list,
    encrypted : bool,
    numEntries : int,
    folder : SevenZipFormat.folder
  }

  type entry = {
    index : int,
    name : string,
    kind : SevenZipFormat.entry_kind,
    size : IntInf.int,
    crc32 : Word32.word option,
    folderIndex : int option,
    offsetInFolder : IntInf.int,
    methods : SevenZipFormat.method_id list,
    encrypted : bool,
    ctime : DateTime.instant option,
    atime : DateTime.instant option,
    mtime : DateTime.instant option,
    winAttrs : Word32.word option,
    posixMode : Word32.word option
  }

  datatype issue_severity = SeverityError | SeverityWarning

  type validation_issue = {
    severity : issue_severity,
    kind : error_kind,
    entry : string option,
    message : string
  }

  type validation_report = {
    valid : bool,
    issues : validation_issue list
  }

  datatype solid_mode =
      NonSolid
    | Solid
    | SolidByExtension
    | SolidLimit of {maxFiles : int, maxBytes : IntInf.int}

  datatype write_method =
      WriteCopy
    | WriteLzma2 of Lzma.props * Deflate.level
    | WriteLzma of Lzma.props * Deflate.level
    | WritePpmd of Ppmd.params
    | WriteBzip2 of int
    | WriteDeflate of Deflate.level
    | WriteZstd of Zstd.encode_options

  datatype write_filter =
      NoFilter
    | FilterSingle of Bcj.filter
    | FilterBcj2

  type write_options = {
    method : write_method,
    filter : write_filter,
    solid : solid_mode,
    compressHeaders : bool,
    password : string option,
    encryptHeaders : bool,
    kdfCyclesPower : int,
    prefix : Word8Vector.vector,
    reproducible : bool,
    fixedTime : DateTime.instant option,
    sortEntries : bool,
    deterministicCryptoSeed : Word64.word option
  }

  val dosEpochInstant : DateTime.instant =
    DateTime.instantFromUtcPlain ArchiveTime.dosEpoch

  val defaultWriteOptions : write_options = {
    method = WriteLzma2 (Lzma.defaultProps, Deflate.Default),
    filter = NoFilter,
    solid = SolidLimit {maxFiles = 256, maxBytes = IntInf.fromInt (16 * 1024 * 1024)},
    compressHeaders = true,
    password = NONE,
    encryptHeaders = false,
    kdfCyclesPower = SevenZipCrypto.defaultCyclesPower,
    prefix = Word8Vector.fromList [],
    reproducible = false,
    fixedTime = NONE,
    sortEntries = false,
    deterministicCryptoSeed = NONE
  }

  val reproducibleWriteOptions : write_options = {
    method = WriteLzma2 (Lzma.defaultProps, Deflate.Default),
    filter = NoFilter,
    solid = Solid,
    compressHeaders = true,
    password = NONE,
    encryptHeaders = false,
    kdfCyclesPower = SevenZipCrypto.defaultCyclesPower,
    prefix = Word8Vector.fromList [],
    reproducible = true,
    fixedTime = SOME dosEpochInstant,
    sortEntries = true,
    deterministicCryptoSeed = SOME (0wx72756E65377A0001 : Word64.word)
  }

  type entry_header = {
    name : string,
    kind : SevenZipFormat.entry_kind,
    ctime : DateTime.instant option,
    atime : DateTime.instant option,
    mtime : DateTime.instant option,
    winAttrs : Word32.word option,
    posixMode : Word32.word option
  }

  fun makeEntryHeader (name : string) : entry_header = {
    name = name,
    kind = SevenZipFormat.File,
    ctime = NONE,
    atime = NONE,
    mtime = NONE,
    winAttrs = NONE,
    posixMode = NONE
  }

  type entry_spec = {
    header : entry_header,
    data : Word8Vector.vector
  }

  type archive = {
    source : ArchiveIo.source,
    opts : read_options,
    prefixLen : IntInf.int,
    headerEnc : bool,
    foldersVec : folder_info vector,
    entriesVec : entry vector
  }

  (* ===================================================================== *)
  (* General Folder Coder DAG Decoder                                      *)
  (* ===================================================================== *)

  fun folderUsesAes (f : SevenZipFormat.folder) : bool =
    List.exists (fn c : SevenZipFormat.coder => #method c = SevenZipFormat.Aes256Sha256) (#coders f)

  fun mapCompressExn (entryOpt, offOpt, isEnc, Deflate.CompressError {code, message, ...}) =
    if code = "OUTPUT-LIMIT" then fail (OutputLimitExceeded, entryOpt, offOpt, message)
    else if code = "LZMA-DICT-LIMIT" orelse code = "PPMD-MEM-LIMIT" orelse code = "ZSTD-WINDOW-LIMIT" then
      fail (DictLimitExceeded, entryOpt, offOpt, message)
    else if isEnc then fail (WrongPassword, entryOpt, offOpt, "decryption failed (wrong password or corrupt ciphertext): " ^ message)
    else if code = "TRUNCATED" then fail (Truncated, entryOpt, offOpt, message)
    else fail (CorruptFolder, entryOpt, offOpt, message)
    | mapCompressExn (entryOpt, offOpt, isEnc, ex) =
        if isEnc then fail (WrongPassword, entryOpt, offOpt, exnMessage ex)
        else fail (CorruptFolder, entryOpt, offOpt, exnMessage ex)

  fun decodeFolderBytes {folder : SevenZipFormat.folder,
                         packedStreams : Word8Vector.vector list,
                         lims : limits,
                         password : string option,
                         maxOutOverride : IntInf.int option,
                         entryOpt : string option,
                         offOpt : IntInf.int option} : Word8Vector.vector =
    let
      val isEnc = folderUsesAes folder
      val {finalOutIndex, order} =
        SevenZipFormat.validateFolderDag {folder = folder, maxCoders = #maxCodersPerFolder lims}
        handle Fail msg => fail (CorruptFolder, entryOpt, offOpt, msg)
      val maxCapOpt =
        case maxOutOverride of
          SOME m => SOME m
        | NONE => #maxFolderUncompressed lims
      val totalPack = List.foldl (fn (v, a) => IntInf.+ (a, IntInf.fromInt (Word8Vector.length v))) (IntInf.fromInt 0) packedStreams
      val finalUSz = List.nth (#unpackSizes folder, finalOutIndex)
      val () =
        case maxCapOpt of
          SOME cap =>
            List.app (fn u =>
              if IntInf.> (u, cap) then fail (OutputLimitExceeded, entryOpt, offOpt, "7z folder unpackSize exceeds limit") else ())
              (#unpackSizes folder)
        | NONE => ()
      val () =
        case #maxCompressionRatio lims of
          SOME r =>
            if IntInf.>= (finalUSz, #ratioMinBytes lims) then
              let val denom = if IntInf.<= (totalPack, IntInf.fromInt 0) then IntInf.fromInt 1 else totalPack
              in if IntInf.> (finalUSz, IntInf.* (denom, IntInf.fromInt r)) then
                   fail (RatioLimitExceeded, entryOpt, offOpt, "7z folder compression ratio exceeds maxCompressionRatio")
                 else () end
            else ()
        | NONE => ()

      val codersVec = Vector.fromList (#coders folder)
      val nCoders = Vector.length codersVec
      val inStart = Array.array (nCoders, 0)
      val outStart = Array.array (nCoders, 0)
      fun calcOffs (i, ti, to) =
        if i >= nCoders then (ti, to)
        else
          let val c = Vector.sub (codersVec, i)
          in Array.update (inStart, i, ti); Array.update (outStart, i, to);
             calcOffs (i + 1, ti + #numInStreams c, to + #numOutStreams c) end
      val (totalIn, totalOut) = calcOffs (0, 0, 0)

      val inArr = Array.array (totalIn, NONE : Word8Vector.vector option)
      val outArr = Array.array (totalOut, NONE : Word8Vector.vector option)
      val () =
        ListPair.app (fn (pi, v) => Array.update (inArr, pi, SOME v)) (#packedStreamIndices folder, packedStreams)
      val outToIn = Array.array (totalOut, ~1)
      val () = List.app (fn {inIndex, outIndex} : SevenZipFormat.bind_pair => Array.update (outToIn, outIndex, inIndex)) (#bindPairs folder)
      val unpackVec = Vector.fromList (#unpackSizes folder)

      fun filterStartOff props =
        if Word8Vector.length props = 4 then Binary.getU32LE (props, 0) else 0w0

      fun runSingleCoder (c : SevenZipFormat.coder, inp : Word8Vector.vector, outSz : IntInf.int) : Word8Vector.vector =
        let val props = #properties c
        in
          case #method c of
            SevenZipFormat.Copy =>
              if IntInf.< (IntInf.fromInt (Word8Vector.length inp), outSz) then
                fail (Truncated, entryOpt, offOpt, "truncated Copy stream")
              else if IntInf.fromInt (Word8Vector.length inp) = outSz then inp
              else Word8VectorSlice.vector (Word8VectorSlice.slice (inp, 0, SOME (IntInf.toInt outSz)))
          | SevenZipFormat.Lzma2 =>
              if Word8Vector.length props <> 1 then fail (CorruptFolder, entryOpt, offOpt, "LZMA2 requires 1-byte dictProp")
              else
                (Lzma2.decompressWith {
                   dictProp = Word8Vector.sub (props, 0),
                   maxOutput = maxCapOpt,
                   maxDictSize = SOME (#maxDictSize lims)
                 } inp
                 handle ex => mapCompressExn (entryOpt, offOpt, isEnc, ex))
          | SevenZipFormat.Lzma =>
              if Word8Vector.length props <> 5 then fail (CorruptFolder, entryOpt, offOpt, "LZMA1 requires 5-byte props")
              else
                let
                  val rawDictInf = Word32.toLargeInt (Binary.getU32LE (props, 1))
                  val () =
                    if IntInf.> (rawDictInf, IntInf.fromInt (#maxDictSize lims)) then
                      fail (DictLimitExceeded, entryOpt, offOpt, "LZMA1 dictionary exceeds maxDictSize")
                    else ()
                  val p = Lzma.decodeProps5 props handle ex => mapCompressExn (entryOpt, offOpt, isEnc, ex)
                  val {data, ...} =
                    (Lzma.decompressRawSlice (p, {maxOutput = maxCapOpt, maxDictSize = SOME (#maxDictSize lims), uncompressedSize = SOME outSz})
                       (Word8VectorSlice.full inp)
                     handle ex => mapCompressExn (entryOpt, offOpt, isEnc, ex))
                in data end
          | SevenZipFormat.Ppmd =>
              if Word8Vector.length props <> 5 then fail (CorruptFolder, entryOpt, offOpt, "PPMd requires 5-byte props")
              else
                let
                  val rawMem = Word32.toLargeInt (Binary.getU32LE (props, 1))
                  val () =
                    if IntInf.> (rawMem, IntInf.fromInt (#maxPpmdMemBytes lims)) then
                      fail (DictLimitExceeded, entryOpt, offOpt, "PPMd7 memSize exceeds maxPpmdMemBytes")
                    else ()
                  val p = Ppmd.decodeProps5 props handle ex => mapCompressExn (entryOpt, offOpt, isEnc, ex)
                in
                  (Ppmd.decompress7zWith {
                     params = p, expectedSize = outSz, maxOutput = maxCapOpt,
                     maxMemBytes = SOME (#maxPpmdMemBytes lims)
                   } inp
                   handle ex => mapCompressExn (entryOpt, offOpt, isEnc, ex))
                end
          | SevenZipFormat.Bzip2 =>
              (Bzip2.decompressWithLimit maxCapOpt inp
               handle ex => mapCompressExn (entryOpt, offOpt, isEnc, ex))
          | SevenZipFormat.Deflate =>
              (let val inf = DeflateStream.newInflater {maxOutput = maxCapOpt, deflate64 = false}
                   val {out, ...} = DeflateStream.inflateChunk (inf, Word8VectorSlice.full inp)
                   val () = DeflateStream.finishInflate inf
               in out end
               handle ex => mapCompressExn (entryOpt, offOpt, isEnc, ex))
          | SevenZipFormat.Deflate64 =>
              (#data (DeflateStream.decompressDeflate64Slice maxCapOpt (Word8VectorSlice.full inp))
               handle ex => mapCompressExn (entryOpt, offOpt, isEnc, ex))
          | SevenZipFormat.Zstd =>
              (Zstd.decompressWith {maxOutput = maxCapOpt, maxWindowBytes = SOME (IntInf.fromInt (#maxDictSize lims)), multiFrame = true} inp
               handle ex => mapCompressExn (entryOpt, offOpt, isEnc, ex))
          | SevenZipFormat.Aes256Sha256 =>
              (case password of
                 NONE => fail (PasswordRequired, entryOpt, offOpt, "7z archive/folder is encrypted; password required")
               | SOME pwd =>
                   let val ap = SevenZipCrypto.decodeProps props
                                handle SevenZipCrypto.CryptoError {message, ...} => fail (CorruptFolder, entryOpt, offOpt, message)
                   in
                     SevenZipCrypto.decrypt {
                       password = pwd, props = ap, maxCyclesPower = #maxKdfCyclesPower lims,
                       unpackSize = outSz, data = inp
                     }
                     handle SevenZipCrypto.CryptoError {code = "KDF-LIMIT", message} => fail (KdfLimitExceeded, entryOpt, offOpt, message)
                          | SevenZipCrypto.CryptoError {message, ...} => fail (WrongPassword, entryOpt, offOpt, message)
                   end)
          | SevenZipFormat.Delta =>
              let val dist = if Word8Vector.length props >= 1 then Word8.toInt (Word8Vector.sub (props, 0)) + 1 else 1
              in Bcj.decode (Bcj.Delta dist, 0w0) inp end
          | SevenZipFormat.Swap2 => Bcj.decode (Bcj.Swap2, 0w0) inp
          | SevenZipFormat.Swap4 => Bcj.decode (Bcj.Swap4, 0w0) inp
          | SevenZipFormat.BcjX86 => Bcj.decode (Bcj.X86, filterStartOff props) inp
          | SevenZipFormat.BcjArm => Bcj.decode (Bcj.Arm, filterStartOff props) inp
          | SevenZipFormat.BcjArmThumb => Bcj.decode (Bcj.ArmThumb, filterStartOff props) inp
          | SevenZipFormat.BcjArm64 => Bcj.decode (Bcj.Arm64, filterStartOff props) inp
          | SevenZipFormat.BcjPpc => Bcj.decode (Bcj.PowerPc, filterStartOff props) inp
          | SevenZipFormat.BcjSparc => Bcj.decode (Bcj.Sparc, filterStartOff props) inp
          | SevenZipFormat.BcjIa64 => Bcj.decode (Bcj.Ia64, filterStartOff props) inp
          | SevenZipFormat.BcjRiscV => Bcj.decode (Bcj.RiscV, filterStartOff props) inp
          | m => fail (UnsupportedMethod (SevenZipFormat.methodName m), entryOpt, offOpt, "unsupported 7z coder " ^ SevenZipFormat.methodName m)
        end

      fun execCoder cIdx =
        let
          val c = Vector.sub (codersVec, cIdx)
          val i0 = Array.sub (inStart, cIdx)
          val o0 = Array.sub (outStart, cIdx)
          val outSz = Vector.sub (unpackVec, o0)
          val res =
            if #method c = SevenZipFormat.Bcj2 andalso #numInStreams c = 4 andalso #numOutStreams c = 1 then
              let
                fun getIn k = case Array.sub (inArr, i0 + k) of SOME v => v | NONE => fail (CorruptFolder, entryOpt, offOpt, "missing BCJ2 input stream")
              in
                (Bcj.decodeBcj2 {
                   streams = {main = getIn 0, call = getIn 1, jump = getIn 2, range = getIn 3},
                   outSize = outSz, maxOutput = maxCapOpt
                 })
                handle ex => mapCompressExn (entryOpt, offOpt, isEnc, ex)
              end
            else if #numInStreams c = 1 andalso #numOutStreams c = 1 then
              let val inp = case Array.sub (inArr, i0) of SOME v => v | NONE => fail (CorruptFolder, entryOpt, offOpt, "missing coder input stream")
              in runSingleCoder (c, inp, outSz) end
            else
              fail (UnsupportedMethod (SevenZipFormat.methodName (#method c)), entryOpt, offOpt,
                    "unsupported multi-stream 7z coder " ^ SevenZipFormat.methodName (#method c))
          val () = Array.update (outArr, o0, SOME res)
          val dstIn = Array.sub (outToIn, o0)
          val () = if dstIn >= 0 then Array.update (inArr, dstIn, SOME res) else ()
        in () end

      val () = List.app execCoder order
      val finalBytes =
        case Array.sub (outArr, finalOutIndex) of
          SOME v => v
        | NONE => fail (CorruptFolder, entryOpt, offOpt, "missing final folder output")
      val () =
        if IntInf.fromInt (Word8Vector.length finalBytes) <> finalUSz then
          if isEnc then fail (WrongPassword, entryOpt, offOpt, "decrypted folder size mismatch (wrong password?)")
          else fail (SizeMismatch, entryOpt, offOpt, "7z folder unpacked size mismatch")
        else ()
      val () =
        case #unpackCrc folder of
          SOME wantCrc =>
            if Crc32.compute finalBytes <> wantCrc then
              if isEnc then fail (WrongPassword, entryOpt, offOpt, "decrypted folder CRC-32 mismatch (wrong password?)")
              else fail (ChecksumMismatch, entryOpt, offOpt, "7z folder CRC-32 mismatch")
            else ()
        | NONE => ()
    in finalBytes end

  (* ===================================================================== *)
  (* Opening, SFX Scanning, EncodedHeader Resolution & Multi-Volume        *)
  (* ===================================================================== *)

  fun locateSignatureHeader (src : ArchiveIo.source, lims : limits) : (IntInf.int * SevenZipFormat.signature_header) option =
    let
      val fSize = ArchiveIo.size src
      fun tryAt pos =
        if IntInf.+ (pos, IntInf.fromInt 32) > fSize then NONE
        else
          (let
             val hdr32 = ArchiveIo.readExact (src, pos, 32)
             val sh = SevenZipFormat.decodeSignatureHeader hdr32
             val nhStart = IntInf.+ (IntInf.+ (pos, IntInf.fromInt 32), #nextHeaderOffset sh)
             val nhEnd = IntInf.+ (nhStart, #nextHeaderSize sh)
           in
             if IntInf.< (#nextHeaderOffset sh, 0) orelse IntInf.< (#nextHeaderSize sh, 0) orelse IntInf.> (nhEnd, fSize) then NONE
             else if #nextHeaderSize sh = IntInf.fromInt 0 then SOME (pos, sh)
             else if IntInf.> (#nextHeaderSize sh, IntInf.fromInt (#maxHeaderBytes lims)) then
               fail (HeaderLimitExceeded, NONE, SOME pos, "7z NextHeader exceeds maxHeaderBytes")
             else
               let val nhBytes = ArchiveIo.readExact (src, nhStart, IntInf.toInt (#nextHeaderSize sh))
               in if Crc32.compute nhBytes = #nextHeaderCrc sh then SOME (pos, sh) else NONE end
           end handle ex as SevenZipError {kind = HeaderLimitExceeded, ...} => raise ex
                    | _ => NONE)
    in
      if IntInf.< (fSize, IntInf.fromInt 32) then NONE
      else
        case tryAt (IntInf.fromInt 0) of
          SOME r => SOME r
        | NONE =>
            if not (#allowPrefixBytes lims) orelse IntInf.<= (#maxScanBytes lims, IntInf.fromInt 0) then NONE
            else
              let
                val maxScan = IntInf.min (IntInf.- (fSize, IntInf.fromInt 32), #maxScanBytes lims)
                val chunkSz = 65536
                fun scan baseOff =
                  if IntInf.> (baseOff, maxScan) then NONE
                  else
                    let
                      val rem = IntInf.+ (IntInf.- (maxScan, baseOff), IntInf.fromInt 6)
                      val avail = IntInf.- (fSize, baseOff)
                      val take = IntInf.toInt (IntInf.min (IntInf.fromInt chunkSz, IntInf.min (rem, avail)))
                      val buf = ArchiveIo.readExact (src, baseOff, take)
                      fun find i =
                        if i + 6 > take then NONE
                        else if Word8Vector.sub (buf, i) = 0wx37 andalso Word8Vector.sub (buf, i + 1) = 0wx7A
                                andalso Word8Vector.sub (buf, i + 2) = 0wxBC andalso Word8Vector.sub (buf, i + 3) = 0wxAF
                                andalso Word8Vector.sub (buf, i + 4) = 0wx27 andalso Word8Vector.sub (buf, i + 5) = 0wx1C then
                          let val cand = IntInf.+ (baseOff, IntInf.fromInt i)
                          in if IntInf.<= (cand, maxScan) then (case tryAt cand of SOME r => SOME r | NONE => find (i + 1)) else NONE end
                        else find (i + 1)
                    in
                      case find 0 of
                        SOME r => SOME r
                      | NONE => scan (IntInf.+ (baseOff, IntInf.fromInt (Int.max (1, take - 5))))
                    end
              in if IntInf.< (maxScan, IntInf.fromInt 1) then NONE else scan (IntInf.fromInt 1) end
    end

  fun openSource (opts : read_options) (src : ArchiveIo.source) : archive =
    let
      val fSize = ArchiveIo.size src
      val lims = #limits opts
      val (startOff, sigHdr) =
        case locateSignatureHeader (src, lims) of
          SOME r => r
        | NONE =>
            (* Provide precise diagnostics when offset 0 starts with 7z magic *)
            if IntInf.>= (fSize, IntInf.fromInt 6) andalso
               ArchiveIo.readExact (src, IntInf.fromInt 0, 6) = SevenZipFormat.signatureMagic then
              if IntInf.< (fSize, IntInf.fromInt 32) then fail (Truncated, NONE, SOME (IntInf.fromInt 0), "truncated 7z SignatureHeader")
              else
                let
                  val sh = SevenZipFormat.decodeSignatureHeader (ArchiveIo.readExact (src, IntInf.fromInt 0, 32))
                           handle Fail msg => fail (CorruptHeader, NONE, SOME (IntInf.fromInt 0), msg)
                  val nhStart = IntInf.+ (IntInf.fromInt 32, #nextHeaderOffset sh)
                  val nhEnd = IntInf.+ (nhStart, #nextHeaderSize sh)
                  val () = if IntInf.> (nhEnd, fSize) then fail (Truncated, NONE, SOME nhStart, "7z NextHeader exceeds archive size") else ()
                  val () = if IntInf.> (#nextHeaderSize sh, IntInf.fromInt (#maxHeaderBytes lims)) then
                             fail (HeaderLimitExceeded, NONE, SOME nhStart, "7z NextHeader exceeds maxHeaderBytes")
                           else ()
                  val nhBytes = ArchiveIo.readExact (src, nhStart, IntInf.toInt (#nextHeaderSize sh))
                  val () = if Crc32.compute nhBytes <> #nextHeaderCrc sh then
                             fail (ChecksumMismatch, NONE, SOME nhStart, "7z NextHeader CRC-32 mismatch")
                           else ()
                in (IntInf.fromInt 0, sh) end
            else fail (NotA7z, NONE, SOME (IntInf.fromInt 0), "no valid 7z signature header found")

      val dataBase = IntInf.+ (startOff, IntInf.fromInt 32)
      val nhStart = IntInf.+ (dataBase, #nextHeaderOffset sigHdr)
      val nhEnd = IntInf.+ (nhStart, #nextHeaderSize sigHdr)
      val () =
        if not (#allowTrailingBytes lims) andalso IntInf.< (nhEnd, fSize) then
          fail (CorruptHeader, NONE, SOME nhEnd, "unexpected trailing bytes after 7z NextHeader")
        else ()
      val () =
        if IntInf.> (#nextHeaderSize sigHdr, IntInf.fromInt (#maxHeaderBytes lims)) then
          fail (HeaderLimitExceeded, NONE, SOME nhStart, "7z NextHeader exceeds maxHeaderBytes")
        else ()

      val rawNext0 =
        if #nextHeaderSize sigHdr = IntInf.fromInt 0 then Word8Vector.fromList []
        else ArchiveIo.readExact (src, nhStart, IntInf.toInt (#nextHeaderSize sigHdr))

      val headerEncR = ref false

      fun resolveHeader (rawBytes : Word8Vector.vector, depth : int) =
        if depth > #maxHeaderChainDepth lims then
          fail (HeaderLimitExceeded, NONE, SOME nhStart, "7z EncodedHeader nesting exceeds maxHeaderChainDepth")
        else
          let
            val nh =
              SevenZipFormat.decodeNextHeader {
                rawBytes = rawBytes,
                maxEntries = #maxEntries lims,
                maxCodersPerFolder = #maxCodersPerFolder lims
              }
              handle Fail msg =>
                if String.isSubstring "numFiles exceeds" msg then fail (EntryLimitExceeded, NONE, SOME nhStart, msg)
                else if !headerEncR then fail (WrongPassword, NONE, SOME nhStart, "decrypted 7z header invalid (wrong password?): " ^ msg)
                else fail (CorruptHeader, NONE, SOME nhStart, msg)
          in
            case nh of
              SevenZipFormat.PlainHeader ph => ph
            | SevenZipFormat.EncodedHeader si =>
                (case #folders si of
                   [f] =>
                     let
                       val () = if folderUsesAes f then headerEncR := true else ()
                       val packStart = IntInf.+ (dataBase, #packPos si)
                       val (packedStreams, _) =
                         List.foldl (fn (sz, (acc, off)) =>
                           if IntInf.< (sz, 0) orelse IntInf.> (IntInf.+ (off, sz), fSize) then
                             fail (Truncated, NONE, SOME off, "7z EncodedHeader packed stream out of bounds")
                           else if IntInf.> (sz, IntInf.fromInt (#maxHeaderBytes lims)) then
                             fail (HeaderLimitExceeded, NONE, SOME off, "7z EncodedHeader packed stream exceeds maxHeaderBytes")
                           else (ArchiveIo.readExact (src, off, IntInf.toInt sz) :: acc, IntInf.+ (off, sz)))
                           ([], packStart) (#packSizes si)
                       val decoded =
                         decodeFolderBytes {
                           folder = f,
                           packedStreams = List.rev packedStreams,
                           lims = lims,
                           password = #password opts,
                           maxOutOverride = SOME (IntInf.fromInt (#maxHeaderBytes lims)),
                           entryOpt = NONE,
                           offOpt = SOME packStart
                         }
                         handle SevenZipError {kind = OutputLimitExceeded, message, ...} =>
                           fail (HeaderLimitExceeded, NONE, SOME packStart, message)
                     in resolveHeader (decoded, depth + 1) end
                 | _ => fail (CorruptHeader, NONE, SOME nhStart, "7z EncodedHeader must contain exactly 1 folder"))
          end

      val plainHdr = resolveHeader (rawNext0, 0)

      (* Build Folder metadata table *)
      val foldersVec =
        case #mainStreams plainHdr of
          NONE => Vector.fromList []
        | SOME ms =>
            let
              val packSizesArr = Vector.fromList (#packSizes ms)
              val numPackTotal = Vector.length packSizesArr
              val numSubVec = Vector.fromList (#numUnpackStreamsPerFolder ms)
              fun buildFolders ([], _, _, _, acc) = Vector.fromList (List.rev acc)
                | buildFolders (f :: fr, fIdx, packIdx, byteOff, acc) =
                    let
                      val nPacks = List.length (#packedStreamIndices f)
                      val () = if packIdx + nPacks > numPackTotal then fail (CorruptHeader, NONE, SOME byteOff, "7z PackInfo has fewer streams than folders require") else ()
                      val pSizes = List.tabulate (nPacks, fn k => Vector.sub (packSizesArr, packIdx + k))
                      val totPack = List.foldl IntInf.+ (IntInf.fromInt 0) pSizes
                      val () = if IntInf.> (IntInf.+ (byteOff, totPack), fSize) then fail (Truncated, NONE, SOME byteOff, "7z folder packed stream exceeds archive size") else ()
                      val uSz = SevenZipFormat.folderFinalUnpackSize f handle Fail msg => fail (CorruptFolder, NONE, SOME byteOff, msg)
                      val nEnt = if fIdx < Vector.length numSubVec then Vector.sub (numSubVec, fIdx) else 1
                      val fi : folder_info = {
                        index = fIdx,
                        packOffset = byteOff,
                        packSizes = pSizes,
                        totalPackSize = totPack,
                        unpackSize = uSz,
                        methods = List.map #method (#coders f),
                        encrypted = folderUsesAes f,
                        numEntries = nEnt,
                        folder = f
                      }
                    in buildFolders (fr, fIdx + 1, packIdx + nPacks, IntInf.+ (byteOff, totPack), fi :: acc) end
            in buildFolders (#folders ms, 0, 0, IntInf.+ (dataBase, #packPos ms), []) end

      (* Map non-empty files onto (folderIndex, offsetInFolder) sequentially *)
      val seenNames = ref StringSet.empty
      val curFolder = ref 0
      val curSubInFolder = ref 0
      val curOffInFolder = ref (IntInf.fromInt 0)
      val numFolders = Vector.length foldersVec

      fun advanceToNonEmptyFolder () =
        while !curFolder < numFolders andalso #numEntries (Vector.sub (foldersVec, !curFolder)) = 0 do
          (curFolder := !curFolder + 1; curSubInFolder := 0; curOffInFolder := IntInf.fromInt 0)

      fun buildEntry (idx : int, rf : SevenZipFormat.raw_file_info) : entry =
        let
          val nm = #name rf
          val () =
            if not (#allowDuplicateNames lims) andalso StringSet.member (!seenNames, nm) then
              fail (DuplicateEntry, SOME nm, NONE, "duplicate 7z entry name: " ^ nm)
            else seenNames := StringSet.add (!seenNames, nm)
        in
          if not (#hasStream rf) then
            {index = idx, name = nm, kind = #kind rf, size = IntInf.fromInt 0, crc32 = NONE,
             folderIndex = NONE, offsetInFolder = IntInf.fromInt 0, methods = [], encrypted = false,
             ctime = #ctime rf, atime = #atime rf, mtime = #mtime rf,
             winAttrs = #winAttrs rf, posixMode = #posixMode rf}
          else
            let
              val () = advanceToNonEmptyFolder ()
              val () = if !curFolder >= numFolders then fail (CorruptHeader, SOME nm, NONE, "7z file stream has no backing folder") else ()
              val fi = Vector.sub (foldersVec, !curFolder)
              val fIdx = #index fi
              val offInF = !curOffInFolder
              val sz = #size rf
              val () = curOffInFolder := IntInf.+ (offInF, sz)
              val () = curSubInFolder := !curSubInFolder + 1
              val () =
                if !curSubInFolder >= #numEntries fi then
                  (curFolder := !curFolder + 1; curSubInFolder := 0; curOffInFolder := IntInf.fromInt 0)
                else ()
            in
              {index = idx, name = nm, kind = #kind rf, size = sz, crc32 = #crc32 rf,
               folderIndex = SOME fIdx, offsetInFolder = offInF,
               methods = #methods fi, encrypted = #encrypted fi,
               ctime = #ctime rf, atime = #atime rf, mtime = #mtime rf,
               winAttrs = #winAttrs rf, posixMode = #posixMode rf}
            end
        end

      val entriesVec =
        let
          fun lp ([], _, acc) = Vector.fromList (List.rev acc)
            | lp (rf :: rfs, i, acc) = lp (rfs, i + 1, buildEntry (i, rf) :: acc)
        in lp (#files plainHdr, 0, []) end
    in
      {source = src, opts = opts, prefixLen = startOff, headerEnc = !headerEncR,
       foldersVec = foldersVec, entriesVec = entriesVec}
    end

  fun openBytesWith opts data = openSource opts (ArchiveIo.fromBytes data)
  fun openBytes data = openBytesWith defaultReadOptions data

  fun pad3 n =
    if n < 10 then "00" ^ Int.toString n
    else if n < 100 then "0" ^ Int.toString n
    else Int.toString n

  fun discoverSplitVolumes (firstPath : string) : string list =
    if String.isSuffix ".001" firstPath then
      let
        val stem = String.substring (firstPath, 0, String.size firstPath - 4)
        fun lp (k, acc) =
          let val p = stem ^ "." ^ pad3 k
          in
            if OS.FileSys.access (p, [OS.FileSys.A_READ]) then lp (k + 1, p :: acc)
            else List.rev acc
          end
      in lp (1, []) end
    else [firstPath]

  fun openVolumes (opts : read_options) (paths : string list) : archive =
    if null paths then fail (IoError, NONE, NONE, "empty 7z volume list")
    else
      let
        val srcs =
          List.map (fn p => ArchiveIo.fromFile p handle ex => fail (IoError, NONE, NONE, exnMessage ex)) paths
        val cat = ArchiveIo.concatSources srcs
      in openSource opts cat handle ex => (ArchiveIo.closeSource cat; raise ex) end

  fun openFileWith (opts : read_options) (path : string) : archive =
    let val vols = discoverSplitVolumes path
    in
      case vols of
        [only] =>
          let val src = ArchiveIo.fromFile only handle ex => fail (IoError, NONE, NONE, exnMessage ex)
          in openSource opts src handle ex => (ArchiveIo.closeSource src; raise ex) end
      | many => openVolumes opts many
    end

  fun openFile path = openFileWith defaultReadOptions path
  fun close (a : archive) = ArchiveIo.closeSource (#source a)

  fun withArchiveWith opts path f =
    let val a = openFileWith opts path
        val r = f a handle ex => (close a; raise ex)
        val () = close a
    in r end

  fun withArchive path f = withArchiveWith defaultReadOptions path f

  fun headerEncrypted (a : archive) = #headerEnc a
  fun prefixLength (a : archive) = #prefixLen a
  fun prefixBytes (a : archive) =
    if IntInf.<= (#prefixLen a, IntInf.fromInt 0) then Word8Vector.fromList []
    else ArchiveIo.readExact (#source a, IntInf.fromInt 0, IntInf.toInt (#prefixLen a))

  fun folderCount (a : archive) = Vector.length (#foldersVec a)
  fun folders (a : archive) = Vector.foldr op:: [] (#foldersVec a)
  fun entryCount (a : archive) = Vector.length (#entriesVec a)
  fun entries (a : archive) = Vector.foldr op:: [] (#entriesVec a)
  fun entryAt (a : archive, i : int) = Vector.sub (#entriesVec a, i)
  fun findAll (a : archive, name : string) = List.filter (fn e : entry => #name e = name) (entries a)
  fun find (a : archive, name : string) =
    case List.rev (findAll (a, name)) of [] => NONE | x :: _ => SOME x

  (* ===================================================================== *)
  (* Folder Reading & Single-Pass Solid Extraction                         *)
  (* ===================================================================== *)

  fun readFolderPackedStreams (a : archive, fi : folder_info) : Word8Vector.vector list =
    let
      val src = #source a
      fun lp ([], _, acc) = List.rev acc
        | lp (sz :: sr, off, acc) =
            let val v = ArchiveIo.readExact (src, off, IntInf.toInt sz)
            in lp (sr, IntInf.+ (off, sz), v :: acc) end
    in lp (#packSizes fi, #packOffset fi, []) end

  fun decodeFolder (a : archive, fIdx : int, entryOpt : string option) : Word8Vector.vector =
    let
      val fi = Vector.sub (#foldersVec a, fIdx)
      val packed = readFolderPackedStreams (a, fi)
    in
      decodeFolderBytes {
        folder = #folder fi,
        packedStreams = packed,
        lims = #limits (#opts a),
        password = #password (#opts a),
        maxOutOverride = NONE,
        entryOpt = entryOpt,
        offOpt = SOME (#packOffset fi)
      }
    end

  fun sliceAndVerifyEntry (lims : limits, e : entry, folderBytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val nm = #name e
      val sz = #size e
      val () =
        case #maxEntryUncompressed lims of
          SOME cap => if IntInf.> (sz, cap) then fail (OutputLimitExceeded, SOME nm, NONE, "7z entry exceeds maxEntryUncompressed") else ()
        | NONE => ()
      val offI = IntInf.toInt (#offsetInFolder e)
      val szI = IntInf.toInt sz
      val () =
        if offI < 0 orelse szI < 0 orelse offI + szI > Word8Vector.length folderBytes then
          fail (SizeMismatch, SOME nm, NONE, "7z entry slice exceeds decoded folder size")
        else ()
      val slice = Word8VectorSlice.vector (Word8VectorSlice.slice (folderBytes, offI, SOME szI))
      val () =
        case #crc32 e of
          SOME want =>
            if Crc32.compute slice <> want then
              if #encrypted e then fail (WrongPassword, SOME nm, NONE, "decrypted entry CRC-32 mismatch (wrong password?)")
              else fail (ChecksumMismatch, SOME nm, NONE, "7z entry CRC-32 mismatch")
            else ()
        | NONE => ()
    in slice end

  fun readEntry (a : archive, e : entry) : Word8Vector.vector =
    case #folderIndex e of
      NONE => Word8Vector.fromList []
    | SOME fIdx =>
        if #size e = IntInf.fromInt 0 then Word8Vector.fromList []
        else
          let val folderBytes = decodeFolder (a, fIdx, SOME (#name e))
          in sliceAndVerifyEntry (#limits (#opts a), e, folderBytes) end

  fun readEntryText (a : archive, e : entry) : string =
    let val v = readEntry (a, e)
    in
      Encoding.decodeBytesWith (Encoding.Utf8, Encoding.Strict, v)
      handle Encoding.EncodingError {message, ...} =>
        fail (CorruptHeader, SOME (#name e), NONE, "invalid UTF-8 text: " ^ message)
    end

  fun readSymlinkTarget (a : archive, e : entry) : string = readEntryText (a, e)

  fun streamEntry (a : archive, e : entry, emit : Word8VectorSlice.slice -> unit) : unit =
    let val data = readEntry (a, e)
        val n = Word8Vector.length data
        fun lp off =
          if off >= n then ()
          else
            let val take = Int.min (32768, n - off)
            in emit (Word8VectorSlice.slice (data, off, SOME take)); lp (off + take) end
    in lp 0 end

  (* Single-pass solid-block extraction: decodes each needed folder ONCE! *)
  fun streamAll (a : archive, pred : entry -> bool, onEntry : entry -> Word8VectorSlice.slice -> unit) : unit =
    let
      val lims = #limits (#opts a)
      val nf = folderCount a
      val byFolder = Array.array (nf, [] : entry list)
      val noFolder = ref ([] : entry list)
      val () = Vector.app (fn e : entry =>
        if pred e then
          case #folderIndex e of
            NONE => noFolder := e :: !noFolder
          | SOME fi => Array.update (byFolder, fi, e :: Array.sub (byFolder, fi))
        else ()) (#entriesVec a)
      val () = List.app (fn e => ignore (onEntry e)) (List.rev (!noFolder))
      fun doFolder fIdx =
        if fIdx >= nf then ()
        else
          (case List.rev (Array.sub (byFolder, fIdx)) of
             [] => ()
           | es =>
               let
                 val folderBytes = decodeFolder (a, fIdx, SOME (#name (hd es)))
                 val () = List.app (fn e =>
                   let
                     val data = sliceAndVerifyEntry (lims, e, folderBytes)
                     val emit = onEntry e
                     val n = Word8Vector.length data
                     fun lp off =
                       if off >= n then ()
                       else
                         let val take = Int.min (32768, n - off)
                         in emit (Word8VectorSlice.slice (data, off, SOME take)); lp (off + take) end
                   in lp 0 end) es
               in () end;
           doFolder (fIdx + 1))
    in doFolder 0 end

  fun streamRawFolder (a : archive, folderIdx : int, emit : Word8VectorSlice.slice -> unit) : unit =
    let
      val fi = Vector.sub (#foldersVec a, folderIdx)
      val src = #source a
      fun lp (off, rem) =
        if IntInf.<= (rem, IntInf.fromInt 0) then ()
        else
          let val take = if IntInf.< (rem, IntInf.fromInt 65536) then IntInf.toInt rem else 65536
              val chunk = ArchiveIo.readExact (src, off, take)
          in emit (Word8VectorSlice.full chunk); lp (IntInf.+ (off, IntInf.fromInt take), IntInf.- (rem, IntInf.fromInt take)) end
    in lp (#packOffset fi, #totalPackSize fi) end

  (* ===================================================================== *)
  (* Validation & Pretty Listing                                           *)
  (* ===================================================================== *)

  fun validate (a : archive) : validation_report =
    let
      val issues = ref ([] : validation_issue list)
      fun add (sev, kind, eOpt, msg) = issues := {severity = sev, kind = kind, entry = eOpt, message = msg} :: !issues
      val lims = #limits (#opts a)
      val seen = ref StringSet.empty
      val totU = ref (IntInf.fromInt 0)
      val () = Vector.app (fn e : entry =>
        let val nm = #name e
        in
          (case SevenZipFormat.validateSafePath nm of
             SevenZipFormat.SafePath _ => ()
           | SevenZipFormat.UnsafePath iss => add (SeverityWarning, UnsafePath iss, SOME nm, "unsafe path: " ^ nm));
          if StringSet.member (!seen, nm) then add (SeverityWarning, DuplicateEntry, SOME nm, "duplicate entry: " ^ nm)
          else seen := StringSet.add (!seen, nm);
          totU := IntInf.+ (!totU, #size e);
          (case #maxEntryUncompressed lims of
             SOME cap => if IntInf.> (#size e, cap) then add (SeverityError, OutputLimitExceeded, SOME nm, "entry exceeds maxEntryUncompressed") else ()
           | NONE => ());
          List.app (fn m =>
            case m of
              SevenZipFormat.CustomMethod _ => add (SeverityWarning, UnsupportedMethod (SevenZipFormat.methodName m), SOME nm, "custom 7z method")
            | _ => ()) (#methods e)
        end) (#entriesVec a)
      val () =
        case #maxTotalUncompressed lims of
          SOME cap => if IntInf.> (!totU, cap) then add (SeverityError, OutputLimitExceeded, NONE, "total uncompressed exceeds maxTotalUncompressed") else ()
        | NONE => ()
      val issList = List.rev (!issues)
    in {valid = not (List.exists (fn i => #severity i = SeverityError) issList), issues = issList} end

  fun verifyAll (a : archive) : validation_issue list =
    let
      val issues = ref ([] : validation_issue list)
      val nf = folderCount a
      val lims = #limits (#opts a)
      val byFolder = Array.array (nf, [] : entry list)
      val () = Vector.app (fn e : entry =>
        case #folderIndex e of
          SOME fi => Array.update (byFolder, fi, e :: Array.sub (byFolder, fi))
        | NONE => ()) (#entriesVec a)
      fun checkFolder fIdx =
        if fIdx >= nf then ()
        else
          let val es = List.rev (Array.sub (byFolder, fIdx))
          in
            ((let val folderBytes = decodeFolder (a, fIdx, case es of e :: _ => SOME (#name e) | [] => NONE)
              in List.app (fn e =>
                   (ignore (sliceAndVerifyEntry (lims, e, folderBytes)))
                   handle SevenZipError {kind, entry, message, ...} =>
                     issues := {severity = SeverityError, kind = kind, entry = entry, message = message} :: !issues) es
              end)
             handle SevenZipError {kind, entry, message, ...} =>
               issues := {severity = SeverityError, kind = kind, entry = entry, message = message} :: !issues);
            checkFolder (fIdx + 1)
          end
      val () = checkFolder 0
    in List.rev (!issues) end

  fun padL (s, w) = if String.size s >= w then s else String.implode (List.tabulate (w - String.size s, fn _ => #" ")) ^ s
  fun padR (s, w) = if String.size s >= w then s else s ^ String.implode (List.tabulate (w - String.size s, fn _ => #" "))

  fun fmtInstOpt NONE = "                   "
    | fmtInstOpt (SOME inst) =
        let
          val p = DateTime.instantToUtcPlain inst
          val {year, month, day} = CivilDate.toYmd (DateTime.plainDate p)
          val {hour, minute, second, ...} = TimeOfDay.toHmsNano (DateTime.plainTime p)
          fun d2 n = if n < 10 then "0" ^ Int.toString n else Int.toString n
        in padL (Int.toString year, 4) ^ "-" ^ d2 month ^ "-" ^ d2 day ^ " " ^ d2 hour ^ ":" ^ d2 minute ^ ":" ^ d2 second end

  fun toPretty (a : archive) : unit Pretty.doc =
    let
      val hdr = "7z Archive: " ^ Int.toString (entryCount a) ^ " entries, " ^
                Int.toString (folderCount a) ^ " folders" ^
                (if headerEncrypted a then " [Encrypted Headers]" else "") ^
                (if IntInf.> (#prefixLen a, IntInf.fromInt 0) then " (SFX prefix " ^ IntInf.toString (#prefixLen a) ^ " B)" else "")
      val col = "Date/Time           Attr          Size Method          Name"
      val sep = "------------------- ----- ------------ --------------- ----------------"
      fun fmtE (e : entry) =
        let
          val attr =
            case #kind e of
              SevenZipFormat.Directory => "D...."
            | SevenZipFormat.Symlink => "L...."
            | SevenZipFormat.AntiItem => "A...."
            | SevenZipFormat.File => if #encrypted e then "....E" else "....A"
          val meths = String.concatWith "+" (List.map SevenZipFormat.methodName (#methods e))
        in
          fmtInstOpt (#mtime e) ^ " " ^ attr ^ " " ^
          padL (IntInf.toString (#size e), 12) ^ " " ^
          padR (if meths = "" then "-" else meths, 15) ^ " " ^
          #name e
        end
      fun joinLines [] = Pretty.empty
        | joinLines [d] = d
        | joinLines (d :: ds) = Pretty.concat [d, Pretty.hardline, joinLines ds]
    in joinLines (List.map Pretty.text (hdr :: col :: sep :: List.map fmtE (entries a))) end

  fun formatListing a = Pretty.render 80 (toPretty a)

  (* ===================================================================== *)
  (* Folder Encoding & One-Shot Archive Creation                           *)
  (* ===================================================================== *)

  fun filterToMethodAndProps (f : Bcj.filter) : SevenZipFormat.method_id * Word8Vector.vector =
    case f of
      Bcj.X86 => (SevenZipFormat.BcjX86, Word8Vector.fromList [])
    | Bcj.Arm => (SevenZipFormat.BcjArm, Word8Vector.fromList [])
    | Bcj.ArmThumb => (SevenZipFormat.BcjArmThumb, Word8Vector.fromList [])
    | Bcj.Arm64 => (SevenZipFormat.BcjArm64, Word8Vector.fromList [])
    | Bcj.PowerPc => (SevenZipFormat.BcjPpc, Word8Vector.fromList [])
    | Bcj.Sparc => (SevenZipFormat.BcjSparc, Word8Vector.fromList [])
    | Bcj.Ia64 => (SevenZipFormat.BcjIa64, Word8Vector.fromList [])
    | Bcj.RiscV => (SevenZipFormat.BcjRiscV, Word8Vector.fromList [])
    | Bcj.Delta d => (SevenZipFormat.Delta, Word8Vector.fromList [Word8.fromInt (d - 1)])
    | Bcj.Swap2 => (SevenZipFormat.Swap2, Word8Vector.fromList [])
    | Bcj.Swap4 => (SevenZipFormat.Swap4, Word8Vector.fromList [])

  fun compressSingle (m : write_method, plain : Word8Vector.vector)
      : SevenZipFormat.method_id * Word8Vector.vector * Word8Vector.vector =
    case m of
      WriteCopy => (SevenZipFormat.Copy, Word8Vector.fromList [], plain)
    | WriteLzma2 (props, lvl) =>
        let val {data, dictProp} = Lzma2.compress {props = props, level = lvl} plain
        in (SevenZipFormat.Lzma2, Word8Vector.fromList [dictProp], data) end
    | WriteLzma (props, lvl) =>
        let val data = Lzma.compressRaw {props = props, level = lvl, writeEndMarker = false} plain
        in (SevenZipFormat.Lzma, Lzma.encodeProps5 props, data) end
    | WritePpmd params =>
        (SevenZipFormat.Ppmd, Ppmd.encodeProps5 params, Ppmd.compress7z params plain)
    | WriteBzip2 lvl =>
        (SevenZipFormat.Bzip2, Word8Vector.fromList [], Bzip2.compress lvl plain)
    | WriteDeflate lvl =>
        (SevenZipFormat.Deflate, Word8Vector.fromList [], Deflate.compress lvl plain)
    | WriteZstd opts =>
        (SevenZipFormat.Zstd, Word8Vector.fromList [], Zstd.compressWith opts plain)

  fun encodeOneFolder {plain : Word8Vector.vector,
                       method : write_method,
                       filter : write_filter,
                       password : string option,
                       kdfCyclesPower : int,
                       cryptoSeed : Word64.word option}
      : SevenZipFormat.folder * Word8Vector.vector list =
    let
      val plainSz = IntInf.fromInt (Word8Vector.length plain)
      fun maybeWrapAes (data : Word8Vector.vector, seedOff : Word64.word)
          : (SevenZipFormat.coder * IntInf.int * Word8Vector.vector) option =
        case password of
          NONE => NONE
        | SOME pwd =>
            let
              val sOpt = Option.map (fn s => Word64.+ (s, seedOff)) cryptoSeed
              val ap = SevenZipCrypto.makeRandomProps {cyclesPower = kdfCyclesPower, saltLen = 0, ivLen = 16, seed = sOpt}
              val ct = SevenZipCrypto.encrypt {password = pwd, props = ap, data = data}
              val coder : SevenZipFormat.coder = {
                method = SevenZipFormat.Aes256Sha256, numInStreams = 1, numOutStreams = 1,
                properties = SevenZipCrypto.encodeProps ap
              }
            in SOME (coder, IntInf.fromInt (Word8Vector.length data), ct) end
    in
      case filter of
        FilterBcj2 =>
          let
            val {main, call, jump, range} = Bcj.encodeBcj2 plain
            val (mId, mProps, mainComp) = compressSingle (method, main)
            val bcj2C : SevenZipFormat.coder = {method = SevenZipFormat.Bcj2, numInStreams = 4, numOutStreams = 1, properties = Word8Vector.fromList []}
            val mainC : SevenZipFormat.coder = {method = mId, numInStreams = 1, numOutStreams = 1, properties = mProps}
            val mainSz = IntInf.fromInt (Word8Vector.length main)
          in
            case maybeWrapAes (mainComp, 0w17) of
              NONE =>
                ({coders = [mainC, bcj2C],
                  bindPairs = [{inIndex = 1, outIndex = 0}],
                  packedStreamIndices = [0, 2, 3, 4],
                  unpackSizes = [mainSz, plainSz],
                  unpackCrc = NONE},
                 [mainComp, call, jump, range])
            | SOME (aesC, aesUSz, mainEnc) =>
                ({coders = [aesC, mainC, bcj2C],
                  bindPairs = [{inIndex = 1, outIndex = 0}, {inIndex = 2, outIndex = 1}],
                  packedStreamIndices = [0, 3, 4, 5],
                  unpackSizes = [aesUSz, mainSz, plainSz],
                  unpackCrc = NONE},
                 [mainEnc, call, jump, range])
          end
      | _ =>
          let
            val (filtered, filterCoderOpt) =
              case filter of
                NoFilter => (plain, NONE)
              | FilterSingle f =>
                  let val (fid, fprops) = filterToMethodAndProps f
                      val fc : SevenZipFormat.coder = {method = fid, numInStreams = 1, numOutStreams = 1, properties = fprops}
                  in (Bcj.encode (f, 0w0) plain, SOME fc) end
              | FilterBcj2 => (plain, NONE)
            val (mId, mProps, compBytes) = compressSingle (method, filtered)
            val compC : SevenZipFormat.coder = {method = mId, numInStreams = 1, numOutStreams = 1, properties = mProps}
            val filtSz = IntInf.fromInt (Word8Vector.length filtered)
            val aesOpt = maybeWrapAes (compBytes, 0w1)
            (* Emit coders in canonical 7-Zip decode order: [7zAES?, Compressor, Filter?]
               so libarchive/bsdtar and py7zr see input at coder 0 and final output at last coder! *)
            val (coders, unpackSizes, finalPacked) =
              case (aesOpt, filterCoderOpt) of
                (NONE, NONE) => ([compC], [plainSz], compBytes)
              | (NONE, SOME fc) => ([compC, fc], [filtSz, plainSz], compBytes)
              | (SOME (ac, aSz, ct), NONE) => ([ac, compC], [aSz, plainSz], ct)
              | (SOME (ac, aSz, ct), SOME fc) => ([ac, compC, fc], [aSz, filtSz, plainSz], ct)
            val nC = List.length coders
            val bindPairs = List.tabulate (nC - 1, fn i => {inIndex = i + 1, outIndex = i})
          in
            ({coders = coders,
              bindPairs = bindPairs,
              packedStreamIndices = [0],
              unpackSizes = unpackSizes,
              unpackCrc = NONE},
             [finalPacked])
          end
    end

  fun fileExt (name : string) : string =
    let
      val n = String.size name
      fun find i =
        if i < 0 then ""
        else
          let val c = String.sub (name, i)
          in if c = #"." then Ascii.toLower (String.substring (name, i + 1, n - i - 1))
             else if c = #"/" orelse c = #"\\" then ""
             else find (i - 1) end
    in find (n - 1) end

  fun groupIntoSolidBlocks (mode : solid_mode, items : (entry_header * Word8Vector.vector) list)
      : (entry_header * Word8Vector.vector) list list =
    if null items then []
    else
      case mode of
        NonSolid => List.map (fn x => [x]) items
      | Solid => [items]
      | SolidByExtension =>
          let
            val m = List.foldl (fn (it as (h, _), mp) =>
              let val k = fileExt (#name h)
                  val cur = Option.getOpt (StringMap.find (mp, k), [])
              in StringMap.insert (mp, k, it :: cur) end) StringMap.empty items
          in List.map List.rev (StringMap.listItems m) end
      | SolidLimit {maxFiles, maxBytes} =>
          let
            val limF = Int.max (1, maxFiles)
            val limB = if IntInf.<= (maxBytes, IntInf.fromInt 0) then IntInf.fromInt 1 else maxBytes
            fun split ([], cur, _, _, acc) =
                  List.rev (if null cur then acc else List.rev cur :: acc)
              | split ((it as (_, d)) :: rest, cur, fCnt, bCnt, acc) =
                  let val dSz = IntInf.fromInt (Word8Vector.length d)
                  in
                    if not (null cur) andalso (fCnt >= limF orelse IntInf.> (IntInf.+ (bCnt, dSz), limB)) then
                      split (rest, [it], 1, dSz, List.rev cur :: acc)
                    else
                      split (rest, it :: cur, fCnt + 1, IntInf.+ (bCnt, dSz), acc)
                  end
          in split (items, [], 0, IntInf.fromInt 0, []) end

  fun normalizeEntryHeader (opts : write_options, eh : entry_header) : entry_header =
    if #reproducible opts then
      let
        val t = SOME (Option.getOpt (#fixedTime opts, dosEpochInstant))
        val pm : Word32.word =
          case #kind eh of
            SevenZipFormat.Directory => 0wx41ED
          | SevenZipFormat.Symlink => 0wxA1FF
          | _ => 0wx81A4
        val wa : Word32.word =
          case #kind eh of
            SevenZipFormat.Directory => 0wx10
          | _ => 0wx20
      in
        {name = ArchivePath.normalizeSeparators (#name eh), kind = #kind eh,
         ctime = NONE, atime = NONE, mtime = t, winAttrs = SOME wa, posixMode = SOME pm}
      end
    else
      {name = ArchivePath.normalizeSeparators (#name eh), kind = #kind eh,
       ctime = #ctime eh, atime = #atime eh,
       mtime = case #mtime eh of SOME t => SOME t | NONE => #fixedTime opts,
       winAttrs = #winAttrs eh,
       posixMode =
         case #kind eh of
           SevenZipFormat.Symlink =>
             SOME (Word32.orb (0wxA000, Word32.andb (Option.getOpt (#posixMode eh, 0wx01FF), 0wx0FFF)))
         | _ => #posixMode eh}

  fun createBytes (opts : write_options) (specs0 : entry_spec list) : Word8Vector.vector =
    let
      val specs =
        if #sortEntries opts orelse #reproducible opts then
          ListSort.sort (fn (a : entry_spec, b : entry_spec) => String.compare (#name (#header a), #name (#header b))) specs0
        else specs0
      val prefix = #prefix opts
    in
      if null specs andalso not (#encryptHeaders opts) then
        let val sigH = SevenZipFormat.encodeSignatureHeader {nextHeaderOffset = IntInf.fromInt 0, nextHeaderSize = IntInf.fromInt 0, nextHeaderCrc = 0w0}
        in if Word8Vector.length prefix = 0 then sigH else Word8Vector.concat [prefix, sigH] end
      else
        let
          val normSpecs = List.map (fn {header, data} => (normalizeEntryHeader (opts, header), data)) specs
          val (streamItems, emptyItems) =
            List.partition (fn (h, d) =>
              (#kind h = SevenZipFormat.File orelse #kind h = SevenZipFormat.Symlink) andalso Word8Vector.length d > 0) normSpecs
          val blocks = groupIntoSolidBlocks (#solid opts, streamItems)

          val packedBuf = ByteBuf.new 1024
          val packSizesRev = ref ([] : IntInf.int list)
          val foldersRev = ref ([] : SevenZipFormat.folder list)
          val numSubRev = ref ([] : int list)
          val subSizesRev = ref ([] : IntInf.int list)
          val subCrcsRev = ref ([] : Word32.word option list)
          val filesRev = ref ([] : SevenZipFormat.raw_file_info list)
          val seedCounter = ref (0w100 : Word64.word)

          val () = List.app (fn blk =>
            let
              val combined = Word8Vector.concat (List.map #2 blk)
              val sOpt = Option.map (fn s => Word64.+ (s, !seedCounter)) (#deterministicCryptoSeed opts)
              val () = seedCounter := Word64.+ (!seedCounter, 0w7)
              val (folder, packedVecs) = encodeOneFolder {
                plain = combined,
                method = #method opts,
                filter = #filter opts,
                password = #password opts,
                kdfCyclesPower = #kdfCyclesPower opts,
                cryptoSeed = sOpt
              }
              val () = List.app (fn pv =>
                (ByteBuf.pushBytes (packedBuf, pv);
                 packSizesRev := IntInf.fromInt (Word8Vector.length pv) :: !packSizesRev)) packedVecs
              val () = foldersRev := folder :: !foldersRev
              val () = numSubRev := List.length blk :: !numSubRev
              val () = List.app (fn (h : entry_header, d) =>
                let
                  val sz = IntInf.fromInt (Word8Vector.length d)
                  val c = SOME (Crc32.compute d)
                in
                  subSizesRev := sz :: !subSizesRev;
                  subCrcsRev := c :: !subCrcsRev;
                  filesRev := {
                    name = #name h, kind = #kind h, hasStream = true, size = sz, crc32 = c,
                    ctime = #ctime h, atime = #atime h, mtime = #mtime h,
                    winAttrs = #winAttrs h, posixMode = #posixMode h, startPos = NONE
                  } :: !filesRev
                end) blk
            in () end) blocks

          val () = List.app (fn (h : entry_header, _) =>
            filesRev := {
              name = #name h, kind = #kind h, hasStream = false, size = IntInf.fromInt 0, crc32 = NONE,
              ctime = #ctime h, atime = #atime h, mtime = #mtime h,
              winAttrs = #winAttrs h, posixMode = #posixMode h, startPos = NONE
            } :: !filesRev) emptyItems

          val mainStreamsOpt =
            if null (!foldersRev) then NONE
            else SOME {
              packPos = IntInf.fromInt 0,
              packSizes = List.rev (!packSizesRev),
              packCrcs = [],
              folders = List.rev (!foldersRev),
              numUnpackStreamsPerFolder = List.rev (!numSubRev),
              subStreamSizes = List.rev (!subSizesRev),
              subStreamCrcs = List.rev (!subCrcsRev)
            }

          val plainHeaderBytes = SevenZipFormat.encodeNextHeader (SevenZipFormat.PlainHeader {
            archiveProperties = [],
            additionalStreams = NONE,
            mainStreams = mainStreamsOpt,
            files = List.rev (!filesRev),
            unknownFileProperties = []
          })

          val needEncHdr = (#encryptHeaders opts andalso Option.isSome (#password opts))
          val (nextHeaderBytes, finalPackBytes) =
            if not (#compressHeaders opts) andalso not needEncHdr then
              (plainHeaderBytes, ByteBuf.toVector packedBuf)
            else
              let
                val hdrPackPos = IntInf.fromInt (ByteBuf.length packedBuf)
                val hdrMethod =
                  if #compressHeaders opts then WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Default)
                  else WriteCopy
                val (hdrFolder0, hdrPacks) = encodeOneFolder {
                  plain = plainHeaderBytes,
                  method = hdrMethod,
                  filter = NoFilter,
                  password = if needEncHdr then #password opts else NONE,
                  kdfCyclesPower = #kdfCyclesPower opts,
                  cryptoSeed = Option.map (fn s => Word64.+ (s, 0w9999)) (#deterministicCryptoSeed opts)
                }
                val hdrCrc = SOME (Crc32.compute plainHeaderBytes)
                val hdrFolder : SevenZipFormat.folder = {
                  coders = #coders hdrFolder0, bindPairs = #bindPairs hdrFolder0,
                  packedStreamIndices = #packedStreamIndices hdrFolder0,
                  unpackSizes = #unpackSizes hdrFolder0, unpackCrc = hdrCrc
                }
                val () = List.app (fn pv => ByteBuf.pushBytes (packedBuf, pv)) hdrPacks
                val encHdrBytes = SevenZipFormat.encodeNextHeader (SevenZipFormat.EncodedHeader {
                  packPos = hdrPackPos,
                  packSizes = List.map (fn pv => IntInf.fromInt (Word8Vector.length pv)) hdrPacks,
                  packCrcs = [],
                  folders = [hdrFolder],
                  numUnpackStreamsPerFolder = [1],
                  subStreamSizes = [IntInf.fromInt (Word8Vector.length plainHeaderBytes)],
                  subStreamCrcs = [hdrCrc]
                })
              in (encHdrBytes, ByteBuf.toVector packedBuf) end

          val sigHdr = SevenZipFormat.encodeSignatureHeader {
            nextHeaderOffset = IntInf.fromInt (Word8Vector.length finalPackBytes),
            nextHeaderSize = IntInf.fromInt (Word8Vector.length nextHeaderBytes),
            nextHeaderCrc = Crc32.compute nextHeaderBytes
          }
        in
          if Word8Vector.length prefix = 0 then
            Word8Vector.concat [sigHdr, finalPackBytes, nextHeaderBytes]
          else
            Word8Vector.concat [prefix, sigHdr, finalPackBytes, nextHeaderBytes]
        end
    end

  fun createFile (opts : write_options) (path : string) (specs : entry_spec list) : unit =
    let
      val bytes = createBytes opts specs
      val sink = ArchiveIo.toFile path handle ex => fail (IoError, NONE, NONE, exnMessage ex)
    in
      (ArchiveIo.writeBytes (sink, bytes); ArchiveIo.flushSink sink; ArchiveIo.closeSink sink)
      handle ex => (ArchiveIo.closeSink sink; raise ex)
    end

  fun createVolumes (opts : write_options) {basePath : string, volumeSize : IntInf.int} (specs : entry_spec list) : string list =
    if IntInf.<= (volumeSize, IntInf.fromInt 0) then fail (IoError, NONE, NONE, "volumeSize must be positive")
    else
      let
        val full = createBytes opts specs
        val total = Word8Vector.length full
        val vSz = IntInf.toInt (IntInf.min (volumeSize, IntInf.fromInt (Int.max (1, total))))
        fun writePart (off, idx, acc) =
          if off >= total andalso idx > 1 then List.rev acc
          else
            let
              val p = basePath ^ "." ^ pad3 idx
              val take = Int.min (vSz, total - off)
              val chunk = Word8VectorSlice.vector (Word8VectorSlice.slice (full, off, SOME take))
              val sink = ArchiveIo.toFile p handle ex => fail (IoError, NONE, NONE, exnMessage ex)
              val () =
                (ArchiveIo.writeBytes (sink, chunk); ArchiveIo.flushSink sink; ArchiveIo.closeSink sink)
                handle ex => (ArchiveIo.closeSink sink; raise ex)
            in
              if off + take >= total then List.rev (p :: acc)
              else writePart (off + take, idx + 1, p :: acc)
            end
      in writePart (0, 1, []) end
end
