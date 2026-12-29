(* Safe-by-default random-access ZIP archive reader, validator, inspector,
   and one-shot creator (PKWARE APPNOTE.TXT 6.3.10, ZIP64, ISO/IEC 21320-1,
   Store / Deflate / Deflate64 / BZip2 / LZMA / Zstd).

   Implements: ZIP *)
structure Zip :> ZIP =
struct
  datatype error_kind =
      NotAZip
    | Truncated
    | CorruptHeader
    | CorruptCentralDirectory
    | CorruptExtraField
    | LocalCentralMismatch
    | OverlappingEntries
    | DuplicateEntry
    | UnsafePath of ArchivePath.path_issue
    | OutputLimitExceeded
    | RatioLimitExceeded
    | EntryLimitExceeded
    | CodecLimitExceeded
    | ChecksumMismatch
    | SizeMismatch
    | UnsupportedMethod of int
    | UnsupportedEncryption
    | MultiDiskUnsupported
    | PasswordRequired
    | WrongPassword
    | AuthenticationFailed
    | Iso21320Violation
    | IoError

  exception ZipError of {
    kind : error_kind,
    entry : string option,
    offset : IntInf.int option,
    message : string
  }

  fun fail (kind, entry, offset, msg) =
    raise ZipError {kind = kind, entry = entry, offset = offset, message = msg}

  type stream_decoder = {
    feed : Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool},
    finish : unit -> unit
  }

  type stream_encoder = {
    feed : Word8VectorSlice.slice -> Word8Vector.vector,
    finish : unit -> Word8Vector.vector
  }

  type codec = {
    name : string,
    newDecoder : IntInf.int option -> stream_decoder,
    newEncoder : (Deflate.level -> stream_encoder) option
  }

  type limits = {
    maxEntries : int option,
    maxEntryUncompressed : IntInf.int option,
    maxTotalUncompressed : IntInf.int option,
    maxCompressionRatio : int option,
    ratioMinBytes : IntInf.int,
    maxLzmaDictBytes : int option,
    maxZstdWindowBytes : IntInf.int option,
    maxExtraBytes : int,
    maxCommentBytes : int,
    allowOverlappingEntries : bool,
    allowDuplicateNames : bool,
    allowPrefixBytes : bool,
    allowTrailingBytes : bool,
    checkLocalCentralConsistency : bool,
    iso21320Only : bool
  }

  val defaultLimits : limits = {
    maxEntries = SOME 65536,
    maxEntryUncompressed = SOME ArchiveLimits.twoFiftySixMiB,
    maxTotalUncompressed = SOME ArchiveLimits.oneGiB,
    maxCompressionRatio = SOME 1000,
    ratioMinBytes = ArchiveLimits.oneMiB,
    maxLzmaDictBytes = SOME Lzma.defaultMaxDictSize,
    maxZstdWindowBytes = SOME Zstd.defaultMaxWindowBytes,
    maxExtraBytes = 65536,
    maxCommentBytes = 65535,
    allowOverlappingEntries = false,
    allowDuplicateNames = true,
    allowPrefixBytes = true,
    allowTrailingBytes = true,
    checkLocalCentralConsistency = true,
    iso21320Only = false
  }

  val strictLimits : limits = {
    maxEntries = SOME 65536,
    maxEntryUncompressed = SOME ArchiveLimits.twoFiftySixMiB,
    maxTotalUncompressed = SOME ArchiveLimits.oneGiB,
    maxCompressionRatio = SOME 1000,
    ratioMinBytes = ArchiveLimits.oneMiB,
    maxLzmaDictBytes = SOME Lzma.defaultMaxDictSize,
    maxZstdWindowBytes = SOME Zstd.defaultMaxWindowBytes,
    maxExtraBytes = 65536,
    maxCommentBytes = 65535,
    allowOverlappingEntries = false,
    allowDuplicateNames = false,
    allowPrefixBytes = false,
    allowTrailingBytes = false,
    checkLocalCentralConsistency = true,
    iso21320Only = false
  }

  val iso21320Limits : limits = {
    maxEntries = SOME 65536,
    maxEntryUncompressed = SOME ArchiveLimits.twoFiftySixMiB,
    maxTotalUncompressed = SOME ArchiveLimits.oneGiB,
    maxCompressionRatio = SOME 1000,
    ratioMinBytes = ArchiveLimits.oneMiB,
    maxLzmaDictBytes = SOME Lzma.defaultMaxDictSize,
    maxZstdWindowBytes = SOME Zstd.defaultMaxWindowBytes,
    maxExtraBytes = 65536,
    maxCommentBytes = 65535,
    allowOverlappingEntries = false,
    allowDuplicateNames = false,
    allowPrefixBytes = false,
    allowTrailingBytes = false,
    checkLocalCentralConsistency = true,
    iso21320Only = true
  }

  val lenientLimits : limits = {
    maxEntries = SOME 1048576,
    maxEntryUncompressed = SOME ArchiveLimits.twoFiftySixMiB,
    maxTotalUncompressed = SOME ArchiveLimits.oneGiB,
    maxCompressionRatio = NONE,
    ratioMinBytes = ArchiveLimits.oneMiB,
    maxLzmaDictBytes = SOME Lzma.defaultMaxDictSize,
    maxZstdWindowBytes = SOME Zstd.defaultMaxWindowBytes,
    maxExtraBytes = 65536,
    maxCommentBytes = 65535,
    allowOverlappingEntries = true,
    allowDuplicateNames = true,
    allowPrefixBytes = true,
    allowTrailingBytes = true,
    checkLocalCentralConsistency = false,
    iso21320Only = false
  }

  type read_options = {
    limits : limits,
    legacyEncoding : Encoding.scheme,
    utf8Mode : Encoding.error_mode,
    codecs : (int * codec) list
  }

  val defaultReadOptions : read_options = {
    limits = defaultLimits,
    legacyEncoding = Encoding.Cp437,
    utf8Mode = Encoding.Strict,
    codecs = []
  }

  type entry = {
    index : int,
    name : string,
    rawName : Word8Vector.vector,
    comment : string,
    rawComment : Word8Vector.vector,
    kind : ZipFormat.entry_kind,
    method : ZipFormat.method,
    encryption : ZipFormat.encryption,
    flags : ZipFormat.flags,
    versionMadeBy : int,
    versionNeeded : int,
    hostOs : ZipFormat.host_os,
    crc32 : Word32.word,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    localHeaderOffset : IntInf.int,
    dosTime : DateTime.plain,
    utcTime : DateTime.instant option,
    internalAttrs : int,
    externalAttrs : Word32.word,
    unixMode : Word32.word option,
    uid : IntInf.int option,
    gid : IntInf.int option,
    extra : ZipFormat.extra_field list,
    rawExtra : Word8Vector.vector,
    isZip64 : bool
  }

  datatype issue_severity = datatype ArchiveFs.issue_severity

  type validation_issue = {
    severity : issue_severity,
    kind : error_kind,
    entry : string option,
    message : string
  }

  type validation_report = {
    valid : bool,
    iso21320Valid : bool,
    issues : validation_issue list
  }

  type write_options = {
    defaultMethod : ZipFormat.method,
    deflateLevel : Deflate.level,
    bzip2BlockSize : int,
    lzmaProps : Lzma.props,
    zstdOptions : Zstd.encode_options,
    comment : string,
    prefix : Word8Vector.vector,
    forceZip64 : bool,
    useDataDescriptor : bool,
    emitExtendedTimestamp : bool,
    reproducible : bool,
    fixedTime : DateTime.instant option,
    sortEntries : bool,
    rngSeed : Word64.word option,
    codecs : (int * codec) list
  }

  val defaultWriteOptions : write_options = {
    defaultMethod = ZipFormat.Deflate,
    deflateLevel = Deflate.Default,
    bzip2BlockSize = Bzip2.defaultBlockSize,
    lzmaProps = Lzma.defaultProps,
    zstdOptions = Zstd.defaultEncodeOptions,
    comment = "",
    prefix = Word8Vector.fromList [],
    forceZip64 = false,
    useDataDescriptor = false,
    emitExtendedTimestamp = true,
    reproducible = false,
    fixedTime = NONE,
    sortEntries = false,
    rngSeed = NONE,
    codecs = []
  }

  val reproducibleWriteOptions : write_options = {
    defaultMethod = ZipFormat.Deflate,
    deflateLevel = Deflate.Default,
    bzip2BlockSize = Bzip2.defaultBlockSize,
    lzmaProps = Lzma.defaultProps,
    zstdOptions = Zstd.defaultEncodeOptions,
    comment = "",
    prefix = Word8Vector.fromList [],
    forceZip64 = false,
    useDataDescriptor = false,
    emitExtendedTimestamp = false,
    reproducible = true,
    fixedTime = SOME (DateTime.instantFromUtcPlain ArchiveTime.dosEpoch),
    sortEntries = true,
    rngSeed = SOME 0w1,
    codecs = []
  }

  type entry_header = {
    name : string,
    kind : ZipFormat.entry_kind,
    method : ZipFormat.method option,
    deflateLevel : Deflate.level option,
    mtime : DateTime.instant option,
    dosTime : DateTime.plain option,
    unixMode : Word32.word option,
    externalAttrs : Word32.word option,
    comment : string,
    extra : ZipFormat.extra_field list,
    encryption : (ZipFormat.encryption * string) option
  }

  fun makeEntryHeader (name : string) : entry_header =
    {name = name,
     kind = if String.isSuffix "/" name then ZipFormat.Directory else ZipFormat.File,
     method = NONE,
     deflateLevel = NONE,
     mtime = NONE,
     dosTime = NONE,
     unixMode = NONE,
     externalAttrs = NONE,
     comment = "",
     extra = [],
     encryption = NONE}

  type entry_spec = {
    header : entry_header,
    data : Word8Vector.vector
  }

  type archive = {
    source : ByteSource.source,
    opts : read_options,
    rawComment : Word8Vector.vector,
    comment : string,
    prefixLen : IntInf.int,
    cdOffset : IntInf.int,
    cdSize : IntInf.int,
    isZip64 : bool,
    entriesVec : entry vector,
    entryUpperBounds : IntInf.int vector,
    nameMap : entry list StringMap.map
  }

  (* Signatures *)
  val sigLfh : Word32.word = 0wx04034B50
  val sigCd : Word32.word = 0wx02014B50
  val sigEocd : Word32.word = 0wx06054B50
  val sigZ64Eocd : Word32.word = 0wx06064B50
  val sigZ64Loc : Word32.word = 0wx07064B50
  val sigDataDesc : Word32.word = 0wx08074B50
  val sentinel32 : Word32.word = 0wxFFFFFFFF
  val sentinel32Inf : IntInf.int = Word32.toLargeInt sentinel32

  fun decodeText (opts : read_options, hostOs : ZipFormat.host_os, isUtf8 : bool,
                  raw : Word8Vector.vector,
                  unicodeOverride : (Word32.word * string) option,
                  offOpt : IntInf.int option) : string =
    if isUtf8 then
      (Encoding.decodeBytesWith (Encoding.Utf8, #utf8Mode opts, raw)
       handle Encoding.EncodingError {message, ...} =>
         fail (CorruptHeader, NONE, offOpt, "invalid UTF-8 in ZIP entry metadata: " ^ message))
    else
      case unicodeOverride of
        SOME (expectedCrc, uniText) =>
          if Crc32.compute raw = expectedCrc andalso Utf8.isValid uniText then uniText
          else Encoding.decodeBytesWith (#legacyEncoding opts, Encoding.Replace, raw)
      | NONE =>
          if (hostOs = ZipFormat.Unix orelse hostOs = ZipFormat.MacOsX)
             andalso Utf8.isValid (Byte.bytesToString raw) then
            Byte.bytesToString raw
          else
            Encoding.decodeBytesWith (#legacyEncoding opts, Encoding.Replace, raw)

  fun findExtraExtras (fields : ZipFormat.extra_field list) =
    let
      val z64 = ref NONE
      val ntfs = ref NONE
      val extT = ref NONE
      val ux = ref NONE
      val up = ref NONE
      val uc = ref NONE
      val aes = ref NONE
      fun scan f =
        case f of
          ZipFormat.ExtraZip64 x => z64 := SOME x
        | ZipFormat.ExtraNtfs x => ntfs := SOME x
        | ZipFormat.ExtraExtendedTimestamp x => extT := SOME x
        | ZipFormat.ExtraUnixNew x => ux := SOME x
        | ZipFormat.ExtraUnicodePath {nameCrc32, unicodeName} => up := SOME (nameCrc32, unicodeName)
        | ZipFormat.ExtraUnicodeComment {commentCrc32, unicodeComment} => uc := SOME (commentCrc32, unicodeComment)
        | ZipFormat.ExtraWinZipAes x => aes := SOME x
        | _ => ()
      val () = List.app scan fields
    in
      {z64 = !z64, ntfs = !ntfs, extT = !extT, ux = !ux, up = !up, uc = !uc, aes = !aes}
    end

  fun resolveUtcTime (ntfsOpt, extTOpt) : DateTime.instant option =
    case ntfsOpt of
      SOME {mtime, ...} => SOME mtime
    | NONE =>
        (case extTOpt of
           SOME {mtime = SOME t, ...} => SOME t
         | _ => NONE)

  fun isPureAscii (s : string) : bool =
    let
      val n = String.size s
      fun go i =
        if i >= n then true
        else if Char.ord (String.sub (s, i)) >= 128 then false
        else go (i + 1)
    in go 0 end

  fun effectiveUtcTime (e : entry) : DateTime.instant =
    case #utcTime e of
      SOME t => t
    | NONE => DateTime.instantFromUtcPlain (#dosTime e)

  (* ---- EOCD & Central Directory Opening ---- *)

  fun locateEocd (src : ByteSource.source, opts : read_options) =
    let
      val fileSize = ByteSource.size src
      val lims = #limits opts
      val () =
        if IntInf.< (fileSize, 22) then
          fail (NotAZip, NONE, SOME 0, "file is smaller than 22-byte ZIP EOCD record")
        else ()
      val maxScan =
        if #allowTrailingBytes lims then
          IntInf.min (fileSize, IntInf.fromInt 1048576)
        else
          IntInf.min (fileSize, IntInf.fromInt (22 + #maxCommentBytes lims))
      val winLen = IntInf.toInt maxScan
      val winStart = IntInf.- (fileSize, maxScan)
      val tail = ByteSource.readExact (src, winStart, winLen)

      fun checkCandidate (i : int) =
        let
          val eocdOff = IntInf.+ (winStart, IntInf.fromInt i)
          val diskNum = Binary.getU16LE (tail, i + 4)
          val cdDisk = Binary.getU16LE (tail, i + 6)
          val diskEntries = Binary.getU16LE (tail, i + 8)
          val totalEntries = Binary.getU16LE (tail, i + 10)
          val cdSize32 = Binary.getU32LE (tail, i + 12)
          val cdOff32 = Binary.getU32LE (tail, i + 16)
          val commentLen = Binary.getU16LE (tail, i + 20)
          val afterEocd = IntInf.+ (eocdOff, IntInf.fromInt (22 + commentLen))
        in
          if IntInf.> (afterEocd, fileSize) then
            let
              val candCdOff = IntInf.- (eocdOff, Word32.toLargeInt cdSize32)
              val looksReal =
                diskNum = 0 andalso cdDisk = 0 andalso diskEntries = totalEntries andalso
                totalEntries > 0 andalso IntInf.>= (candCdOff, 0) andalso
                IntInf.+ (candCdOff, 4) <= eocdOff andalso
                Binary.getU32LE (ByteSource.readExact (src, candCdOff, 4), 0) = sigCd
            in
              if looksReal then
                fail (Truncated, NONE, SOME eocdOff, "truncated ZIP EOCD archive comment")
              else NONE
            end
          else if not (#allowTrailingBytes lims) andalso afterEocd <> fileSize then NONE
          else if commentLen > #maxCommentBytes lims then NONE
          else
            let
              (* Check for ZIP64 EOCD Locator immediately preceding EOCD,
                 reading directly from `tail` when in-window to avoid extra I/O on fake signatures *)
              val z64Opt =
                if IntInf.>= (eocdOff, 20) then
                  let
                    val locOff = IntInf.- (eocdOff, 20)
                    val hasLocSig =
                      if i >= 20 then Binary.getU32LE (tail, i - 20) = sigZ64Loc
                      else Binary.getU32LE (ByteSource.readExact (src, locOff, 4), 0) = sigZ64Loc
                  in
                    if hasLocSig then
                      let
                        val locBytes =
                          if i >= 20 then Word8VectorSlice.vector (Word8VectorSlice.slice (tail, i - 20, SOME 20))
                          else ByteSource.readExact (src, locOff, 20)
                        val z64Disk = Binary.getU32LE (locBytes, 4)
                        val z64OffDecl = Binary.getU64LE (locBytes, 8)
                        val z64TotDisks = Binary.getU32LE (locBytes, 16)
                        fun checkZ64At candOff =
                          if IntInf.< (candOff, 0) orelse IntInf.+ (candOff, 56) > locOff then NONE
                          else
                            let val b = ByteSource.readExact (src, candOff, 56)
                            in
                              if Binary.getU32LE (b, 0) <> sigZ64Eocd then NONE
                              else
                                let val recSz = Binary.getU64LE (b, 4)
                                in
                                  if IntInf.< (recSz, 44) orelse IntInf.> (IntInf.+ (candOff, IntInf.+ (IntInf.fromInt 12, recSz)), locOff) then
                                    fail (CorruptCentralDirectory, NONE, SOME candOff, "invalid ZIP64 EOCD record size")
                                  else SOME (candOff, b)
                                end
                            end
                      in
                        if z64Disk <> 0w0 orelse (z64TotDisks <> 0w1 andalso z64TotDisks <> 0w0) then
                          fail (MultiDiskUnsupported, NONE, SOME locOff, "multi-disk ZIP64 archive is unsupported")
                        else
                          case checkZ64At z64OffDecl of
                            SOME x => SOME x
                          | NONE => checkZ64At (IntInf.- (locOff, 56))
                      end
                    else NONE
                  end
                else NONE

              val (isZ64, nEntries, cdSize, cdOffDecl, cdEnd, multiDisk) =
                case z64Opt of
                  SOME (z64Off, z64Hdr) =>
                    let
                      val zDisk = Binary.getU32LE (z64Hdr, 16)
                      val zCdDisk = Binary.getU32LE (z64Hdr, 20)
                      val zDiskEnts = Binary.getU64LE (z64Hdr, 24)
                      val zTot = Binary.getU64LE (z64Hdr, 32)
                      val zCdSize = Binary.getU64LE (z64Hdr, 40)
                      val zCdOff = Binary.getU64LE (z64Hdr, 48)
                    in
                      (true, zTot, zCdSize, zCdOff, z64Off,
                       zDisk <> 0w0 orelse zCdDisk <> 0w0 orelse zDiskEnts <> zTot)
                    end
                | NONE =>
                    (false, IntInf.fromInt totalEntries,
                     Word32.toLargeInt cdSize32, Word32.toLargeInt cdOff32,
                     eocdOff,
                     diskNum <> 0 orelse cdDisk <> 0 orelse diskEntries <> totalEntries)
            in
              if multiDisk then
                fail (MultiDiskUnsupported, NONE, SOME eocdOff, "multi-disk ZIP archive is unsupported")
              else
                let
                  fun tryCd (candOff : IntInf.int, candSize : IntInf.int, candBase : IntInf.int) =
                    if IntInf.< (candOff, 0) orelse IntInf.< (candSize, 0) orelse IntInf.< (candBase, 0) then NONE
                    else if IntInf.+ (candOff, candSize) > cdEnd then NONE
                    else if nEntries = IntInf.fromInt 0 then SOME (candOff, candSize, candBase)
                    else if IntInf.< (candSize, 46) then NONE
                    else
                      let
                        val hdr46 = ByteSource.readExact (src, candOff, 46)
                      in
                        if Binary.getU32LE (hdr46, 0) <> sigCd then NONE
                        else
                          let
                            val lfh0 = Word32.toLargeInt (Binary.getU32LE (hdr46, 42))
                            val lfhOk =
                              if lfh0 = sentinel32Inf then true
                              else
                                let val absLfh = IntInf.+ (lfh0, candBase)
                                in
                                  IntInf.>= (absLfh, 0) andalso IntInf.+ (absLfh, 4) <= candOff andalso
                                  Binary.getU32LE (ByteSource.readExact (src, absLfh, 4), 0) = sigLfh
                                end
                          in
                            if lfhOk then SOME (candOff, candSize, candBase) else NONE
                          end
                      end

                  val primaryOff = IntInf.- (cdEnd, cdSize)
                  val primaryBase = IntInf.- (primaryOff, cdOffDecl)
                  val resolved =
                    case tryCd (primaryOff, cdSize, primaryBase) of
                      SOME x => SOME x
                    | NONE =>
                        if #allowTrailingBytes lims then
                          tryCd (cdOffDecl, IntInf.- (cdEnd, cdOffDecl), IntInf.fromInt 0)
                        else NONE
                in
                  case resolved of
                    NONE => NONE
                  | SOME (actualCdOff, actualCdSize, baseOffset) =>
                      let
                        val rawComment =
                          Word8VectorSlice.vector (Word8VectorSlice.slice (tail, i + 22, SOME commentLen))
                      in
                        SOME {
                          eocdOff = eocdOff,
                          isZip64 = isZ64,
                          totalEntries = nEntries,
                          cdOffset = actualCdOff,
                          cdSize = actualCdSize,
                          baseOffset = baseOffset,
                          rawComment = rawComment
                        }
                      end
                end
            end
        end

      fun scan i =
        if i < 0 then
          (* Distinguish truncated/badbase from non-ZIP for crisp diagnostics *)
          let
            fun hasAnyEocd j =
              if j < 0 then false
              else if Binary.getU32LE (tail, j) = sigEocd then true
              else hasAnyEocd (j - 1)
          in
            if hasAnyEocd (winLen - 22) then
              fail (CorruptCentralDirectory, NONE, NONE, "ZIP EOCD found but Central Directory bounds or signature are invalid")
            else
              fail (NotAZip, NONE, NONE, "ZIP End of Central Directory signature not found")
          end
        else if Binary.getU32LE (tail, i) = sigEocd then
          (case checkCandidate i of
             SOME found => found
           | NONE => scan (i - 1))
        else scan (i - 1)
    in
      scan (winLen - 22)
    end

  (* Computes strict non-overlapping upper bounds (next entry's LFH offset or cdOffset)
     for every entry in O(N log N) without reading Local File Headers yet; `resolvePayloadSpan`
     then enforces `actualDataEnd <= upperBound[index]` to defeat LFH extra-field overlap bombs. *)
  fun checkNoOverlaps (entries : entry list, baseOffset : IntInf.int, cdOffset : IntInf.int) : IntInf.int vector =
    let
      val n = List.length entries
      val bounds = Array.array (n, cdOffset)
      val spans =
        List.map (fn e : entry =>
          let
            val st = #localHeaderOffset e
            val () =
              if IntInf.< (st, baseOffset) orelse IntInf.< (st, 0) then
                fail (OverlappingEntries, SOME (#name e), SOME st,
                      "entry local header offset lies before archive base offset")
              else ()
            val minLen = IntInf.+ (IntInf.fromInt (30 + Word8Vector.length (#rawName e)), #compressedSize e)
            val en = IntInf.+ (st, minLen)
          in
            (st, en, #index e, #name e)
          end) entries
      val sorted =
        ListSort.sort (fn ((a1, b1, _, _), (a2, b2, _, _)) =>
          case IntInf.compare (a1, a2) of
            EQUAL => IntInf.compare (b1, b2)
          | ord => ord) spans
      fun check [] = ()
        | check [(st, en, idx, nm)] =
            if IntInf.> (en, cdOffset) then
              fail (OverlappingEntries, SOME nm, SOME st, "entry extent overlaps Central Directory")
            else Array.update (bounds, idx, cdOffset)
        | check ((st1, en1, idx1, nm1) :: (rest as ((st2, _, _, nm2) :: _))) =
            if IntInf.> (en1, st2) then
              fail (OverlappingEntries, SOME nm2, SOME st2,
                    "overlapping ZIP entry extents detected (" ^ nm1 ^ " overlaps " ^ nm2 ^ ")")
            else
              (Array.update (bounds, idx1, st2);
               check rest)
      val () = check sorted
    in
      Array.vector bounds
    end

  fun openSource (opts : read_options) (src : ByteSource.source) : archive =
    let
      val lims = #limits opts
      val {isZip64 = eocdZ64, totalEntries, cdOffset, cdSize, baseOffset, rawComment, ...} =
        locateEocd (src, opts)

      val () =
        if not (#allowPrefixBytes lims) andalso IntInf.> (baseOffset, 0) then
          fail (CorruptHeader, NONE, SOME 0, "prepended prefix bytes before ZIP archive are disallowed by limits")
        else ()

      val () =
        case #maxEntries lims of
          NONE => ()
        | SOME maxE =>
            if IntInf.> (totalEntries, IntInf.fromInt maxE) then
              fail (EntryLimitExceeded, NONE, SOME cdOffset,
                    "archive entry count exceeds maxEntries limit")
            else ()

      val () =
        if IntInf.> (cdSize, IntInf.fromInt 268435456) then
          fail (CorruptCentralDirectory, NONE, SOME cdOffset, "Central Directory exceeds 256 MiB bound")
        else ()

      val nEntries = IntInf.toInt totalEntries
      val () =
        if nEntries = 0 andalso IntInf.> (cdSize, 0) andalso not (#allowTrailingBytes lims) then
          fail (CorruptCentralDirectory, NONE, SOME cdOffset, "unexpected trailing bytes in empty Central Directory")
        else ()

      (* Bounded 64 KiB streaming window over Central Directory to avoid pre-allocating
         up to 256 MiB for crafted huge cdSize headers before validating records. *)
      val cdBufRef = ref (Word8Vector.fromList [])
      val cdBufBase = ref (IntInf.fromInt 0)
      fun readCdSlice (relPos : IntInf.int, len : int) : Word8Vector.vector * int =
        if len = 0 then (Word8Vector.fromList [], 0)
        else
          let
            val cur = !cdBufRef
            val base = !cdBufBase
            val curLen = Word8Vector.length cur
            val relEnd = IntInf.+ (relPos, IntInf.fromInt len)
          in
            if IntInf.>= (relPos, base) andalso IntInf.<= (relEnd, IntInf.+ (base, IntInf.fromInt curLen)) then
              (cur, IntInf.toInt (IntInf.- (relPos, base)))
            else
              let
                val rem = IntInf.- (cdSize, relPos)
                val want = Int.max (65536, len)
                val take = if IntInf.< (rem, IntInf.fromInt want) then IntInf.toInt rem else want
                val v = ByteSource.readExact (src, IntInf.+ (cdOffset, relPos), take)
              in
                cdBufRef := v;
                cdBufBase := relPos;
                (v, 0)
              end
          end

      val anyZ64 = ref eocdZ64
      val seenNames = ref StringSet.empty
      val totalUncompDeclared = ref (0 : IntInf.int)

      fun parseCd (idx, pos : IntInf.int, acc) =
        if idx >= nEntries then
          if pos <> cdSize andalso not (#allowTrailingBytes lims) then
            fail (CorruptCentralDirectory, NONE, SOME (IntInf.+ (cdOffset, pos)),
                  "unexpected trailing bytes in Central Directory")
          else List.rev acc
        else if IntInf.> (IntInf.+ (pos, IntInf.fromInt 46), cdSize) then
          fail (Truncated, NONE, SOME (IntInf.+ (cdOffset, pos)),
                "truncated Central Directory file header")
        else
          let
            val (hdrVec, hp) = readCdSlice (pos, 46)
            val () =
              if Binary.getU32LE (hdrVec, hp) <> sigCd then
                fail (CorruptCentralDirectory, NONE, SOME (IntInf.+ (cdOffset, pos)),
                      "invalid Central Directory file header signature")
              else ()
            val verMadeBy = Binary.getU16LE (hdrVec, hp + 4)
            val verNeeded = Binary.getU16LE (hdrVec, hp + 6)
            val flagsRaw = Binary.getU16LE (hdrVec, hp + 8)
            val methRaw = Binary.getU16LE (hdrVec, hp + 10)
            val dosTimeRaw = Binary.getU16LE (hdrVec, hp + 12)
            val dosDateRaw = Binary.getU16LE (hdrVec, hp + 14)
            val crc32 = Binary.getU32LE (hdrVec, hp + 16)
            val comp32 = Binary.getU32LE (hdrVec, hp + 20)
            val uncomp32 = Binary.getU32LE (hdrVec, hp + 24)
            val nameLen = Binary.getU16LE (hdrVec, hp + 28)
            val extraLen = Binary.getU16LE (hdrVec, hp + 30)
            val commentLen = Binary.getU16LE (hdrVec, hp + 32)
            val diskStart16 = Binary.getU16LE (hdrVec, hp + 34)
            val intAttrs = Binary.getU16LE (hdrVec, hp + 36)
            val extAttrs = Binary.getU32LE (hdrVec, hp + 38)
            val lfhOff32 = Binary.getU32LE (hdrVec, hp + 42)
            val varLen = nameLen + extraLen + commentLen
            val varEnd = IntInf.+ (pos, IntInf.fromInt (46 + varLen))
            val cdRecOff = IntInf.+ (cdOffset, pos)
            val () =
              if IntInf.> (varEnd, cdSize) then
                fail (Truncated, NONE, SOME cdRecOff,
                      "truncated Central Directory variable fields")
              else ()
            val () =
              if extraLen > #maxExtraBytes lims then
                fail (CorruptExtraField, NONE, SOME cdRecOff,
                      "extra field exceeds maxExtraBytes limit")
              else ()
            val () =
              if commentLen > #maxCommentBytes lims then
                fail (CorruptCentralDirectory, NONE, SOME cdRecOff,
                      "entry comment exceeds maxCommentBytes limit")
              else ()

            val (varVec, vp) = readCdSlice (IntInf.+ (pos, IntInf.fromInt 46), varLen)
            val rawName = Word8VectorSlice.vector (Word8VectorSlice.slice (varVec, vp, SOME nameLen))
            val rawExtra = Word8VectorSlice.vector (Word8VectorSlice.slice (varVec, vp + nameLen, SOME extraLen))
            val rawEntComment = Word8VectorSlice.vector (Word8VectorSlice.slice (varVec, vp + nameLen + extraLen, SOME commentLen))

            val needU64 = (uncomp32 = sentinel32)
            val needC64 = (comp32 = sentinel32)
            val needO64 = (lfhOff32 = sentinel32)
            val needD64 = (diskStart16 = 0xFFFF)
            val extraFields = ZipFormat.parseExtraFields {
              raw = rawExtra, isCentral = true,
              needUncomp64 = needU64, needComp64 = needC64,
              needOffset64 = needO64, needDisk64 = needD64
            }
            val ex = findExtraExtras extraFields
            val entryZ64 = Option.isSome (#z64 ex)
            val () = if entryZ64 then anyZ64 := true else ()

            val uncompSize =
              case #z64 ex of
                SOME {uncompressedSize = SOME x, ...} => x
              | _ =>
                  if needU64 then
                    fail (CorruptExtraField, NONE, SOME cdRecOff,
                          "missing or truncated ZIP64 uncompressed size extra field")
                  else Word32.toLargeInt uncomp32
            val compSize =
              case #z64 ex of
                SOME {compressedSize = SOME x, ...} => x
              | _ =>
                  if needC64 then
                    fail (CorruptExtraField, NONE, SOME cdRecOff,
                          "missing or truncated ZIP64 compressed size extra field")
                  else Word32.toLargeInt comp32
            val lfhOffDecl =
              case #z64 ex of
                SOME {localHeaderOffset = SOME x, ...} => x
              | _ =>
                  if needO64 then
                    fail (CorruptExtraField, NONE, SOME cdRecOff,
                          "missing or truncated ZIP64 local header offset extra field")
                  else Word32.toLargeInt lfhOff32
            val diskStartNonZero =
              case #z64 ex of
                SOME {diskStart = SOME d, ...} => d <> 0w0
              | _ =>
                  if needD64 then
                    fail (CorruptExtraField, NONE, SOME cdRecOff,
                          "missing or truncated ZIP64 disk start extra field")
                  else diskStart16 <> 0
            val () =
              if diskStartNonZero then
                fail (MultiDiskUnsupported, NONE, SOME cdRecOff,
                      "entry spans non-zero disk")
              else ()

            val lfhOff = IntInf.+ (lfhOffDecl, baseOffset)
            val flags = ZipFormat.parseFlags flagsRaw
            val hostOs = ZipFormat.hostOsFromCode (verMadeBy div 256)
            val name = decodeText (opts, hostOs, #utf8 flags, rawName, #up ex, SOME cdRecOff)
            val entComment = decodeText (opts, hostOs, #utf8 flags, rawEntComment, #uc ex, SOME cdRecOff)
            val kind = ZipFormat.decodeEntryKind {name = name, hostOs = hostOs, externalAttrs = extAttrs}
            val uMode = ZipFormat.unixMode {hostOs = hostOs, externalAttrs = extAttrs}
            val dosTime = ArchiveTime.decodeDosDateTime {dosDate = dosDateRaw, dosTime = dosTimeRaw}
            val utcTime = resolveUtcTime (#ntfs ex, #extT ex)

            val (method, encryption) =
              case (#aes ex, methRaw) of
                (SOME {aeVersion, strength, actualMethod}, 99) =>
                  (actualMethod,
                   if aeVersion = 1 then ZipFormat.WinZipAe1 strength
                   else ZipFormat.WinZipAe2 strength)
              | (NONE, 99) =>
                  fail (CorruptExtraField, SOME name, SOME cdRecOff,
                        "WinZip AES method 99 missing 0x9901 extra field")
              | _ =>
                  let
                    val m = ZipFormat.methodFromCode methRaw
                    val enc =
                      if #strongEncryption flags orelse #centralDirEncrypted flags then
                        ZipFormat.StrongEncryption
                      else if #encrypted flags then
                        ZipFormat.TraditionalZipCrypto
                      else ZipFormat.NoEncryption
                  in (m, enc) end

            val () =
              if not (#allowDuplicateNames lims) andalso StringSet.member (!seenNames, name) then
                fail (DuplicateEntry, SOME name, SOME lfhOff, "duplicate entry name in archive: " ^ name)
              else seenNames := StringSet.add (!seenNames, name)

            val () =
              if #iso21320Only lims then
                (if encryption <> ZipFormat.NoEncryption then
                   fail (Iso21320Violation, SOME name, SOME lfhOff, "ISO/IEC 21320-1 forbids encryption")
                 else ();
                 case method of
                   ZipFormat.Store => ()
                 | ZipFormat.Deflate => ()
                 | _ => fail (Iso21320Violation, SOME name, SOME lfhOff,
                              "ISO/IEC 21320-1 permits only Store and Deflate"))
              else ()

            val () =
              totalUncompDeclared := IntInf.+ (!totalUncompDeclared, uncompSize)
            val () =
              case #maxTotalUncompressed lims of
                SOME maxT =>
                  if IntInf.> (!totalUncompDeclared, maxT) then
                    fail (OutputLimitExceeded, SOME name, SOME lfhOff,
                          "total declared uncompressed archive size exceeds maxTotalUncompressed")
                  else ()
              | NONE => ()

            val e : entry = {
              index = idx,
              name = name,
              rawName = rawName,
              comment = entComment,
              rawComment = rawEntComment,
              kind = kind,
              method = method,
              encryption = encryption,
              flags = flags,
              versionMadeBy = verMadeBy,
              versionNeeded = verNeeded,
              hostOs = hostOs,
              crc32 = crc32,
              compressedSize = compSize,
              uncompressedSize = uncompSize,
              localHeaderOffset = lfhOff,
              dosTime = dosTime,
              utcTime = utcTime,
              internalAttrs = intAttrs,
              externalAttrs = extAttrs,
              unixMode = uMode,
              uid = Option.map #uid (#ux ex),
              gid = Option.map #gid (#ux ex),
              extra = extraFields,
              rawExtra = rawExtra,
              isZip64 = entryZ64
            }
          in
            parseCd (idx + 1, varEnd, e :: acc)
          end

      val entryList = parseCd (0, IntInf.fromInt 0, [])
      val entryUpperBounds =
        if not (#allowOverlappingEntries lims) then
          checkNoOverlaps (entryList, baseOffset, cdOffset)
        else
          Vector.tabulate (List.length entryList, fn _ => cdOffset)

      val nameMap =
        List.foldr (fn (e : entry, m) =>
          let
            val prev = case StringMap.find (m, #name e) of SOME xs => xs | NONE => []
          in
            StringMap.insert (m, #name e, e :: prev)
          end) StringMap.empty entryList

      val commentStr =
        if Utf8.isValid (Byte.bytesToString rawComment) then Byte.bytesToString rawComment
        else Encoding.decodeBytesWith (#legacyEncoding opts, Encoding.Replace, rawComment)
    in
      {source = src,
       opts = opts,
       rawComment = rawComment,
       comment = commentStr,
       prefixLen = baseOffset,
       cdOffset = cdOffset,
       cdSize = cdSize,
       isZip64 = !anyZ64,
       entriesVec = Vector.fromList entryList,
       entryUpperBounds = entryUpperBounds,
       nameMap = nameMap}
    end

  fun openBytesWith opts v = openSource opts (ByteSource.fromBytes v)
  fun openBytes v = openBytesWith defaultReadOptions v
  fun openFileWith opts path =
    let
      val src = ByteSource.fromFile path
        handle ex => fail (IoError, NONE, NONE, exnMessage ex)
    in
      openSource opts src
      handle ex => (ByteSource.close src; raise ex)
    end
  fun openFile path = openFileWith defaultReadOptions path
  fun close (a : archive) = ByteSource.close (#source a)

  fun withArchiveWith opts path f =
    let
      val a = openFileWith opts path
      val res = f a handle ex => (close a; raise ex)
    in
      close a; res
    end

  fun withArchive path f = withArchiveWith defaultReadOptions path f

  fun comment (a : archive) = #comment a
  fun rawComment (a : archive) = #rawComment a
  fun prefixLength (a : archive) = #prefixLen a
  fun prefixBytes (a : archive) =
    if #prefixLen a = IntInf.fromInt 0 then Word8Vector.fromList []
    else ByteSource.readExact (#source a, IntInf.fromInt 0, IntInf.toInt (#prefixLen a))
  fun isZip64 (a : archive) = #isZip64 a
  fun entryCount (a : archive) = Vector.length (#entriesVec a)
  fun entries (a : archive) = Vector.foldr (op ::) [] (#entriesVec a)
  fun entryAt (a : archive, i : int) = Vector.sub (#entriesVec a, i)
  fun findAll (a : archive, name : string) =
    case StringMap.find (#nameMap a, name) of SOME xs => xs | NONE => []
  fun find (a : archive, name : string) =
    let
      fun last [] = NONE
        | last [x] = SOME x
        | last (_ :: xs) = last xs
    in
      last (findAll (a, name))
    end

  (* ---- Local Header Verification & Payload Offset ---- *)

  fun resolvePayloadSpan (a : archive, e : entry) : IntInf.int * IntInf.int =
    let
      val src = #source a
      val lims = #limits (#opts a)
      val off = #localHeaderOffset e
      val fileSize = ByteSource.size src
      val () =
        if IntInf.< (off, 0) orelse IntInf.+ (off, 30) > fileSize then
          fail (Truncated, SOME (#name e), SOME off, "local file header offset out of archive bounds")
        else ()
      val lfh = ByteSource.readExact (src, off, 30)
      val () =
        if Binary.getU32LE (lfh, 0) <> sigLfh then
          fail (CorruptHeader, SOME (#name e), SOME off, "invalid local file header signature")
        else ()
      val lFlagsRaw = Binary.getU16LE (lfh, 6)
      val lFlags = ZipFormat.parseFlags lFlagsRaw
      val lMeth = Binary.getU16LE (lfh, 8)
      val lCrc = Binary.getU32LE (lfh, 14)
      val lComp32 = Binary.getU32LE (lfh, 18)
      val lUncomp32 = Binary.getU32LE (lfh, 22)
      val lNameLen = Binary.getU16LE (lfh, 26)
      val lExtraLen = Binary.getU16LE (lfh, 28)
      val () =
        if lExtraLen > #maxExtraBytes lims then
          fail (CorruptExtraField, SOME (#name e), SOME off, "local extra field exceeds maxExtraBytes")
        else ()
      val dataStart = IntInf.+ (off, IntInf.fromInt (30 + lNameLen + lExtraLen))
      val dataEnd = IntInf.+ (dataStart, #compressedSize e)
      val () =
        if IntInf.> (dataEnd, fileSize) then
          fail (Truncated, SOME (#name e), SOME dataStart, "entry compressed payload exceeds archive size")
        else ()
      val () =
        if not (#allowOverlappingEntries lims)
           andalso IntInf.> (dataEnd, Vector.sub (#entryUpperBounds a, #index e)) then
          fail (OverlappingEntries, SOME (#name e), SOME off,
                "local file header extra field or payload overlaps subsequent entry or Central Directory")
        else ()

      val () =
        if #checkLocalCentralConsistency lims then
          let
            val lRawName = ByteSource.readExact (src, IntInf.+ (off, 30), lNameLen)
            val expectedMeth =
              case #encryption e of
                ZipFormat.WinZipAe1 _ => 99
              | ZipFormat.WinZipAe2 _ => 99
              | _ => ZipFormat.methodToCode (#method e)
            val isAe2 =
              case #encryption e of
                ZipFormat.WinZipAe2 _ => true
              | _ => false
            val () =
              if lRawName <> #rawName e then
                fail (LocalCentralMismatch, SOME (#name e), SOME off,
                      "local file header filename disagrees with Central Directory")
              else ()
            val () =
              if lMeth <> expectedMeth then
                fail (LocalCentralMismatch, SOME (#name e), SOME off,
                      "local file header compression method disagrees with Central Directory")
              else ()
            val () =
              if #encrypted lFlags <> #encrypted (#flags e) then
                fail (LocalCentralMismatch, SOME (#name e), SOME off,
                      "local file header encryption flag disagrees with Central Directory")
              else ()
            val () =
              if #dataDescriptor lFlags <> #dataDescriptor (#flags e) then
                fail (LocalCentralMismatch, SOME (#name e), SOME off,
                      "local file header Data Descriptor flag disagrees with Central Directory")
              else ()
            val () =
              if #utf8 lFlags <> #utf8 (#flags e) then
                fail (LocalCentralMismatch, SOME (#name e), SOME off,
                      "local file header UTF-8 flag disagrees with Central Directory")
              else ()
            val lExtra = ByteSource.readExact (src, IntInf.+ (off, IntInf.fromInt (30 + lNameLen)), lExtraLen)
            val need64 = (lComp32 = sentinel32 orelse lUncomp32 = sentinel32)
            val lFields = ZipFormat.parseExtraFields {
              raw = lExtra, isCentral = false,
              needUncomp64 = need64, needComp64 = need64,
              needOffset64 = false, needDisk64 = false
            }
            val lEx = findExtraExtras lFields
            val () =
              case #encryption e of
                ZipFormat.WinZipAe1 str =>
                  (case #aes lEx of
                     SOME {aeVersion, strength, actualMethod} =>
                       if aeVersion <> 1 orelse strength <> str orelse actualMethod <> #method e then
                         fail (LocalCentralMismatch, SOME (#name e), SOME off,
                               "local WinZip AES extra field disagrees with Central Directory")
                       else ()
                   | NONE =>
                       fail (CorruptExtraField, SOME (#name e), SOME off,
                             "local WinZip AES entry missing 0x9901 extra field"))
              | ZipFormat.WinZipAe2 str =>
                  (case #aes lEx of
                     SOME {aeVersion, strength, actualMethod} =>
                       if aeVersion <> 2 orelse strength <> str orelse actualMethod <> #method e then
                         fail (LocalCentralMismatch, SOME (#name e), SOME off,
                               "local WinZip AES extra field disagrees with Central Directory")
                       else ()
                   | NONE =>
                       fail (CorruptExtraField, SOME (#name e), SOME off,
                             "local WinZip AES entry missing 0x9901 extra field"))
              | _ => ()
            val () =
              if not (#dataDescriptor lFlags) then
                let
                  val () =
                    if not isAe2 andalso lCrc <> #crc32 e then
                      fail (LocalCentralMismatch, SOME (#name e), SOME off,
                            "local file header CRC-32 disagrees with Central Directory")
                    else ()
                  val lComp =
                    case #z64 lEx of
                      SOME {compressedSize = SOME x, ...} => x
                    | _ =>
                        if lComp32 = sentinel32 then
                          fail (CorruptExtraField, SOME (#name e), SOME off,
                                "missing or truncated local ZIP64 compressed size extra field")
                        else Word32.toLargeInt lComp32
                  val lUncomp =
                    case #z64 lEx of
                      SOME {uncompressedSize = SOME x, ...} => x
                    | _ =>
                        if lUncomp32 = sentinel32 then
                          fail (CorruptExtraField, SOME (#name e), SOME off,
                                "missing or truncated local ZIP64 uncompressed size extra field")
                        else Word32.toLargeInt lUncomp32
                in
                  if lComp <> #compressedSize e orelse lUncomp <> #uncompressedSize e then
                    fail (LocalCentralMismatch, SOME (#name e), SOME off,
                          "local file header sizes disagree with Central Directory")
                  else ()
                end
              else
                (* Even with bit 3 set, if LFH carries non-zero/non-sentinel CRC or sizes, they must agree *)
                let
                  val () =
                    if not isAe2 andalso lCrc <> 0w0 andalso lCrc <> #crc32 e then
                      fail (LocalCentralMismatch, SOME (#name e), SOME off,
                            "local file header non-zero CRC-32 disagrees with Central Directory")
                    else ()
                  val () =
                    if lComp32 <> 0w0 andalso lComp32 <> sentinel32
                       andalso Word32.toLargeInt lComp32 <> #compressedSize e then
                      fail (LocalCentralMismatch, SOME (#name e), SOME off,
                            "local file header non-zero compressed size disagrees with Central Directory")
                    else ()
                  val () =
                    if lUncomp32 <> 0w0 andalso lUncomp32 <> sentinel32
                       andalso Word32.toLargeInt lUncomp32 <> #uncompressedSize e then
                      fail (LocalCentralMismatch, SOME (#name e), SOME off,
                            "local file header non-zero uncompressed size disagrees with Central Directory")
                    else ()
                in () end
          in () end
        else ()
    in
      (dataStart, #compressedSize e)
    end

  (* ---- Built-In & Custom Codec Resolution ---- *)

  fun findCustomCodec (codecs : (int * codec) list, code : int) : codec option =
    Option.map #2 (List.find (fn (c, _) => c = code) codecs)

  fun mapCompressErr (entryOpt, offOpt, Deflate.CompressError {code, message, ...}) =
    let
      val kind =
        if code = "OUTPUT-LIMIT" then OutputLimitExceeded
        else if code = "LZMA-DICT-LIMIT" orelse code = "ZSTD-WINDOW-LIMIT" then CodecLimitExceeded
        else if code = "TRUNCATED" then Truncated
        else CorruptHeader
    in
      fail (kind, entryOpt, offOpt, code ^ ": " ^ message)
    end
    | mapCompressErr (_, _, ex) = raise ex

  type internal_decoder = {
    feedInto : Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool},
    finish : unit -> unit
  }

  fun makeDecoderFor (opts : read_options, method : ZipFormat.method, flags : ZipFormat.flags,
                      uncompSizeOpt : IntInf.int option, maxOut : IntInf.int option,
                      entryName : string, offOpt : IntInf.int option) : internal_decoder =
    let
      val lims = #limits opts
      val code = ZipFormat.methodToCode method
      fun wrap (d : internal_decoder) : internal_decoder =
        {feedInto = fn (sl, emit) => #feedInto d (sl, emit) handle ex => mapCompressErr (SOME entryName, offOpt, ex),
         finish = fn () => #finish d () handle ex => mapCompressErr (SOME entryName, offOpt, ex)}
    in
      case findCustomCodec (#codecs opts, code) of
        SOME c =>
          let val d = #newDecoder c maxOut
          in
            wrap {
              feedInto = fn (sl, emit) =>
                let
                  val {out, consumed, finished} = #feed d sl
                  val () = if Word8Vector.length out > 0 then emit (Word8VectorSlice.full out) else ()
                in
                  {consumed = consumed, finished = finished}
                end,
              finish = #finish d
            }
          end
      | NONE =>
          case method of
            ZipFormat.Store =>
              let
                val outCnt = ref (0 : IntInf.int)
              in
                {feedInto = fn (sl, emit) =>
                   let
                     val n = Word8VectorSlice.length sl
                     val next = IntInf.+ (!outCnt, IntInf.fromInt n)
                     val () =
                       case maxOut of
                         SOME m =>
                           if IntInf.> (next, m) then
                             fail (OutputLimitExceeded, SOME entryName, offOpt, "stored entry exceeds maxEntryUncompressed")
                           else ()
                       | NONE => ()
                     val () = outCnt := next
                     val () = if n > 0 then emit sl else ()
                   in
                     {consumed = n, finished = false}
                   end,
                 finish = fn () => ()}
              end
          | ZipFormat.Deflate =>
              let val inf = DeflateStream.newInflater {maxOutput = maxOut, deflate64 = false}
              in
                wrap {
                  feedInto = fn (sl, emit) => DeflateStream.inflateInto (inf, sl, emit),
                  finish = fn () => DeflateStream.finishInflate inf
                }
              end
          | ZipFormat.Deflate64 =>
              let val inf = DeflateStream.newInflater {maxOutput = maxOut, deflate64 = true}
              in
                wrap {
                  feedInto = fn (sl, emit) => DeflateStream.inflateInto (inf, sl, emit),
                  finish = fn () => DeflateStream.finishInflate inf
                }
              end
          | ZipFormat.Bzip2 =>
              let val inf = Bzip2.newInflater {maxOutput = maxOut, multiStream = false}
              in
                wrap {
                  feedInto = fn (sl, emit) => Bzip2.inflateInto (inf, sl, emit),
                  finish = fn () => Bzip2.finishInflate inf
                }
              end
          | ZipFormat.Lzma =>
              let
                val lzOpts : Lzma.decode_options = {
                  maxOutput = maxOut,
                  maxDictSize = #maxLzmaDictBytes lims,
                  uncompressedSize = if #lzmaEosMarker flags then NONE else uncompSizeOpt
                }
                val inf = Lzma.newZipInflater lzOpts
              in
                wrap {
                  feedInto = fn (sl, emit) => Lzma.inflateInto (inf, sl, emit),
                  finish = fn () => Lzma.finishInflate inf
                }
              end
          | ZipFormat.Zstd =>
              let
                val zOpts : Zstd.decode_options = {
                  maxOutput = maxOut,
                  maxWindowBytes = #maxZstdWindowBytes lims,
                  multiFrame = false
                }
                val inf = Zstd.newInflater zOpts
              in
                wrap {
                  feedInto = fn (sl, emit) => Zstd.inflateInto (inf, sl, emit),
                  finish = fn () => Zstd.finishInflate inf
                }
              end
          | _ =>
              fail (UnsupportedMethod code, SOME entryName, offOpt,
                    "unsupported ZIP compression method " ^ Int.toString code)
    end

  fun streamRawCompressed (a : archive, e : entry, emit : Word8VectorSlice.slice -> unit) : unit =
    let
      val (dataStart, compSize) = resolvePayloadSpan (a, e)
      val src = #source a
      fun loop (off, rem) =
        if rem <= IntInf.fromInt 0 then ()
        else
          let
            val take = if IntInf.< (rem, IntInf.fromInt 65536) then IntInf.toInt rem else 65536
            val chunk = ByteSource.readExact (src, off, take)
          in
            emit (Word8VectorSlice.full chunk);
            loop (IntInf.+ (off, IntInf.fromInt take), IntInf.- (rem, IntInf.fromInt take))
          end
    in
      loop (dataStart, compSize)
    end

  fun readRawCompressed (a : archive, e : entry) : Word8Vector.vector =
    let
      val chunks = ref ([] : Word8Vector.vector list)
      val () = streamRawCompressed (a, e, fn sl => chunks := Word8VectorSlice.vector sl :: !chunks)
    in
      case !chunks of
        [] => Word8Vector.fromList []
      | [only] => only
      | xs => Word8Vector.concat (List.rev xs)
    end

  fun streamEntryCore (a : archive, e : entry, pwOpt : string option,
                       emit : Word8VectorSlice.slice -> unit) : unit =
    let
      val lims = #limits (#opts a)
      val off = #localHeaderOffset e
      val (dataStart, compSize) = resolvePayloadSpan (a, e)
      val src = #source a

      (* Enforce declared uncompressed size and ratio bounds before allocating *)
      val () =
        case #maxEntryUncompressed lims of
          SOME m =>
            if IntInf.> (#uncompressedSize e, m) then
              fail (OutputLimitExceeded, SOME (#name e), SOME off,
                    "entry uncompressed size exceeds maxEntryUncompressed limit")
            else ()
        | NONE => ()

      fun checkRatio (outSoFar : IntInf.int) =
        case #maxCompressionRatio lims of
          NONE => ()
        | SOME maxR =>
            if IntInf.> (outSoFar, #ratioMinBytes lims) then
              let
                val denom = if IntInf.<= (compSize, 0) then IntInf.fromInt 1 else compSize
              in
                if IntInf.> (outSoFar, IntInf.* (denom, IntInf.fromInt maxR)) then
                  fail (RatioLimitExceeded, SOME (#name e), SOME off,
                        "decompression ratio exceeds maxCompressionRatio limit")
                else ()
              end
            else ()
      val () = checkRatio (#uncompressedSize e)

      (* Setup optional decryptor *)
      val (payloadStart, payloadLen, cipherOpt, authTagOpt, skipCrcCheck) =
        case #encryption e of
          ZipFormat.NoEncryption => (dataStart, compSize, NONE, NONE, false)
        | ZipFormat.StrongEncryption =>
            fail (UnsupportedEncryption, SOME (#name e), SOME off,
                  "PKWARE Strong Encryption (SES) is not supported")
        | ZipFormat.TraditionalZipCrypto =>
            (case pwOpt of
               NONE => fail (PasswordRequired, SOME (#name e), SOME off, "password required for encrypted entry")
             | SOME pw =>
                 if IntInf.< (compSize, 12) then
                   fail (Truncated, SOME (#name e), SOME dataStart, "truncated Traditional ZipCrypto header")
                 else
                   let
                     val hdr12 = ByteSource.readExact (src, dataStart, 12)
                     val checkByte =
                       if #dataDescriptor (#flags e) then
                         let val {dosTime, ...} = ArchiveTime.encodeDosDateTime (#dosTime e)
                         in Word8.fromInt ((dosTime div 256) mod 256) end
                       else
                         Word8.fromInt (Word32.toInt (Word32.>> (#crc32 e, 0w24)))
                     val c = ZipCrypto.newTraditionalDecryptor {password = pw, header12 = hdr12, checkByte = checkByte}
                       handle ZipCrypto.CryptoError {message, ...} =>
                         fail (WrongPassword, SOME (#name e), SOME dataStart, message)
                   in
                     (IntInf.+ (dataStart, 12), IntInf.- (compSize, 12), SOME c, NONE, false)
                   end)
        | ZipFormat.WinZipAe1 strength =>
            (case pwOpt of
               NONE => fail (PasswordRequired, SOME (#name e), SOME off, "password required for WinZip AES entry")
             | SOME pw =>
                 let
                   val sLen = ZipCrypto.saltLength strength
                   val overhead = sLen + 2 + 10
                   val () =
                     if IntInf.< (compSize, IntInf.fromInt overhead) then
                       fail (Truncated, SOME (#name e), SOME dataStart, "truncated WinZip AES payload")
                     else ()
                   val salt = ByteSource.readExact (src, dataStart, sLen)
                   val pv = ByteSource.readExact (src, IntInf.+ (dataStart, IntInf.fromInt sLen), 2)
                   val cLen = IntInf.- (compSize, IntInf.fromInt overhead)
                   val tagOff = IntInf.+ (dataStart, IntInf.+ (IntInf.fromInt (sLen + 2), cLen))
                   val tag10 = ByteSource.readExact (src, tagOff, 10)
                   val c = ZipCrypto.newAesDecryptor {password = pw, strength = strength, salt = salt, pwdVerify = pv}
                     handle ZipCrypto.CryptoError {message, ...} =>
                       fail (WrongPassword, SOME (#name e), SOME dataStart, message)
                   val skipCrc = IntInf.< (#uncompressedSize e, 20) andalso #crc32 e = 0w0
                 in
                   (IntInf.+ (dataStart, IntInf.fromInt (sLen + 2)), cLen, SOME c, SOME tag10, skipCrc)
                 end)
        | ZipFormat.WinZipAe2 strength =>
            (case pwOpt of
               NONE => fail (PasswordRequired, SOME (#name e), SOME off, "password required for WinZip AES entry")
             | SOME pw =>
                 let
                   val sLen = ZipCrypto.saltLength strength
                   val overhead = sLen + 2 + 10
                   val () =
                     if IntInf.< (compSize, IntInf.fromInt overhead) then
                       fail (Truncated, SOME (#name e), SOME dataStart, "truncated WinZip AES payload")
                     else ()
                   val salt = ByteSource.readExact (src, dataStart, sLen)
                   val pv = ByteSource.readExact (src, IntInf.+ (dataStart, IntInf.fromInt sLen), 2)
                   val cLen = IntInf.- (compSize, IntInf.fromInt overhead)
                   val tagOff = IntInf.+ (dataStart, IntInf.+ (IntInf.fromInt (sLen + 2), cLen))
                   val tag10 = ByteSource.readExact (src, tagOff, 10)
                   val c = ZipCrypto.newAesDecryptor {password = pw, strength = strength, salt = salt, pwdVerify = pv}
                     handle ZipCrypto.CryptoError {message, ...} =>
                       fail (WrongPassword, SOME (#name e), SOME dataStart, message)
                 in
                   (IntInf.+ (dataStart, IntInf.fromInt (sLen + 2)), cLen, SOME c, SOME tag10, true)
                 end)

      (* For WinZip AES (Encrypt-then-MAC), authenticate raw ciphertext in constant time
         BEFORE decrypting or feeding a single byte to any decompressor or `emit` callback! *)
      val () =
        case (cipherOpt, authTagOpt) of
          (SOME c, SOME tag10) =>
            (ZipCrypto.preverifyAesAuthTag {
               cipher = c,
               expectedTag10 = tag10,
               feedCiphertext = fn onCt =>
                 let
                   fun scan (pOff, rem) =
                     if IntInf.<= (rem, 0) then ()
                     else
                       let
                         val take = if IntInf.< (rem, IntInf.fromInt 65536) then IntInf.toInt rem else 65536
                         val ch = ByteSource.readExact (src, pOff, take)
                       in
                         onCt (Word8VectorSlice.full ch);
                         scan (IntInf.+ (pOff, IntInf.fromInt take), IntInf.- (rem, IntInf.fromInt take))
                       end
                 in
                   scan (payloadStart, payloadLen)
                 end
             }
             handle ZipCrypto.CryptoError {message, ...} =>
               fail (AuthenticationFailed, SOME (#name e), SOME off, message))
        | _ => ()

      val dec = makeDecoderFor (#opts a, #method e, #flags e, SOME (#uncompressedSize e),
                                #maxEntryUncompressed lims, #name e, SOME off)
      val crc = ref Crc32.init
      val outBytes = ref (0 : IntInf.int)

      fun onOutSlice (sl : Word8VectorSlice.slice) =
        let val outLen = Word8VectorSlice.length sl
        in
          if outLen > 0 then
            let val nextOut = IntInf.+ (!outBytes, IntInf.fromInt outLen)
            in
              outBytes := nextOut;
              (case #maxEntryUncompressed lims of
                 SOME m =>
                   if IntInf.> (nextOut, m) then
                     fail (OutputLimitExceeded, SOME (#name e), SOME off,
                           "entry uncompressed size exceeds maxEntryUncompressed limit")
                   else ()
               | NONE => ());
              checkRatio nextOut;
              if IntInf.> (nextOut, #uncompressedSize e) then
                fail (SizeMismatch, SOME (#name e), SOME off,
                      "decompressed size exceeds Central Directory uncompressed size")
              else ();
              crc := Crc32.updateSlice (!crc, sl);
              emit sl
            end
          else ()
        end

      fun pump (pOff, rem) =
        if rem <= IntInf.fromInt 0 then ()
        else
          let
            val take = if IntInf.< (rem, IntInf.fromInt 65536) then IntInf.toInt rem else 65536
            val rawChunk = ByteSource.readExact (src, pOff, take)
            val compChunk =
              case cipherOpt of
                NONE => rawChunk
              | SOME c => ZipCrypto.processChunk (c, Word8VectorSlice.full rawChunk)
            val _ = #feedInto dec (Word8VectorSlice.full compChunk, onOutSlice)
          in
            pump (IntInf.+ (pOff, IntInf.fromInt take), IntInf.- (rem, IntInf.fromInt take))
          end

      val () = pump (payloadStart, payloadLen)
      val () = #finish dec ()

      (* Finalize WinZip AES HMAC-SHA1-80 verification *)
      val () =
        case (cipherOpt, authTagOpt) of
          (SOME c, SOME tag10) =>
            (ZipCrypto.verifyAuthTag (c, tag10)
             handle ZipCrypto.CryptoError {message, ...} =>
               fail (AuthenticationFailed, SOME (#name e), SOME off, message))
        | _ => ()

      (* Verify uncompressed size and CRC-32 *)
      val () =
        if !outBytes <> #uncompressedSize e then
          fail (SizeMismatch, SOME (#name e), SOME off,
                "decompressed size disagrees with Central Directory")
        else ()
      val () =
        if not skipCrcCheck andalso Crc32.finish (!crc) <> #crc32 e then
          fail (ChecksumMismatch, SOME (#name e), SOME off,
                "CRC-32 checksum mismatch for entry " ^ #name e)
        else ()
    in
      ()
    end

  fun streamEntry (a, e, emit) = streamEntryCore (a, e, NONE, emit)
  fun streamEntryWithPassword (a, e, pw, emit) = streamEntryCore (a, e, SOME pw, emit)

  fun readEntryWithPassword (a : archive, e : entry, pw : string) : Word8Vector.vector =
    let
      val chunks = ref ([] : Word8Vector.vector list)
      (* Buffer before returning so WinZip AES HMAC-SHA1-80 is ALWAYS verified before plaintext release *)
      val () = streamEntryCore (a, e, SOME pw, fn sl => chunks := Word8VectorSlice.vector sl :: !chunks)
    in
      case !chunks of
        [] => Word8Vector.fromList []
      | [only] => only
      | xs => Word8Vector.concat (List.rev xs)
    end

  fun readEntry (a : archive, e : entry) : Word8Vector.vector =
    let
      val chunks = ref ([] : Word8Vector.vector list)
      val () = streamEntryCore (a, e, NONE, fn sl => chunks := Word8VectorSlice.vector sl :: !chunks)
    in
      case !chunks of
        [] => Word8Vector.fromList []
      | [only] => only
      | xs => Word8Vector.concat (List.rev xs)
    end

  fun readEntryText (a : archive, e : entry) : string =
    let val v = readEntry (a, e)
    in
      Encoding.decodeBytes (Encoding.Utf8, v)
      handle Encoding.EncodingError {message, ...} =>
        fail (CorruptHeader, SOME (#name e), SOME (#localHeaderOffset e),
              "entry is not valid UTF-8 text: " ^ message)
    end

  (* ---- Validation & Pretty Inspection ---- *)

  fun validate (a : archive) : validation_report =
    let
      val issues = ref ([] : validation_issue list)
      val isoOk = ref true
      fun addErr (k, eOpt, msg) =
        (issues := {severity = SeverityError, kind = k, entry = eOpt, message = msg} :: !issues;
         isoOk := false)
      fun addWarn (k, eOpt, msg) =
        issues := {severity = SeverityWarning, kind = k, entry = eOpt, message = msg} :: !issues

      val () =
        if IntInf.> (#prefixLen a, 0) then
          (isoOk := false;
           addWarn (Iso21320Violation, NONE, "archive has prepended SFX prefix bytes"))
        else ()

      val seenExact = ref StringSet.empty
      val seenColl = ref StringSet.empty
      val es = entries a

      val boundsOpt =
        SOME (checkNoOverlaps (es, #prefixLen a, #cdOffset a))
        handle ZipError {kind, entry, message, ...} => (addErr (kind, entry, message); NONE)

      val () =
        List.app (fn e : entry =>
          let
            val nm = #name e
            val key = ArchivePath.collisionKey nm
            val isExactDup = StringSet.member (!seenExact, nm)
          in
            (case ArchivePath.validateSafePath nm of
               ArchivePath.SafePath _ => ()
             | ArchivePath.UnsafePath pIss =>
                 addWarn (UnsafePath pIss, SOME nm, "entry path is unsafe for extraction"));
            if isExactDup then
              (isoOk := false;
               addWarn (DuplicateEntry, SOME nm, "duplicate entry name: " ^ nm))
            else seenExact := StringSet.add (!seenExact, nm);
            if not isExactDup andalso StringSet.member (!seenColl, key) then
              addWarn (DuplicateEntry, SOME nm, "case- or path-colliding entry name: " ^ nm)
            else seenColl := StringSet.add (!seenColl, key);
            if #encryption e <> ZipFormat.NoEncryption then
              isoOk := false
            else ();
            (case #method e of
               ZipFormat.Store => ()
             | ZipFormat.Deflate => ()
             | _ => isoOk := false);
            (let val (dataStart, compSize) = resolvePayloadSpan (a, e)
             in
               case boundsOpt of
                 SOME bounds =>
                   if IntInf.> (IntInf.+ (dataStart, compSize), Vector.sub (bounds, #index e)) then
                     addErr (OverlappingEntries, SOME nm,
                             "local file header extra field or payload overlaps subsequent entry or Central Directory")
                   else ()
               | NONE => ()
             end
             handle ZipError {kind, entry, message, ...} => addErr (kind, entry, message))
          end) es

      val issList = List.rev (!issues)
      val hasErr = List.exists (fn i => #severity i = SeverityError) issList
    in
      {valid = not hasErr, iso21320Valid = (not hasErr) andalso !isoOk, issues = issList}
    end

  fun verifyAll (a : archive) : validation_issue list =
    let
      val issues = ref ([] : validation_issue list)
      val () =
        List.app (fn e : entry =>
          if #encryption e <> ZipFormat.NoEncryption then ()
          else
            (streamEntry (a, e, fn _ => ())
             handle ZipError {kind, entry, message, ...} =>
               issues := {severity = SeverityError, kind = kind, entry = entry, message = message} :: !issues))
          (entries a)
    in
      List.rev (!issues)
    end

  fun toPretty (a : archive) : unit Pretty.doc =
    let
      val es = entries a
      val header =
        Pretty.text ("Archive: " ^ Int.toString (List.length es) ^ " entries" ^
                     (if #isZip64 a then " [ZIP64]" else "") ^
                     (if #comment a <> "" then " (" ^ #comment a ^ ")" else ""))
      val colHdr =
        Pretty.text "  Uncomp      Comp  Method     CRC-32   Name"
      fun fmtEntry (e : entry) =
        let
          val encTag =
            case #encryption e of
              ZipFormat.NoEncryption => ""
            | _ => "*"
          val line =
            ArchivePretty.padLeft (8, ArchivePretty.fmtIntInf (#uncompressedSize e)) ^ "  " ^
            ArchivePretty.padLeft (8, ArchivePretty.fmtIntInf (#compressedSize e)) ^ "  " ^
            ArchivePretty.padRight (9, ZipFormat.methodName (#method e) ^ encTag) ^ "  " ^
            ArchivePretty.hexWord32 (#crc32 e) ^ " " ^ #name e
        in
          Pretty.text line
        end
      val rows = header :: colHdr :: List.map fmtEntry es
    in
      ArchivePretty.joinLines rows
    end

  fun formatListing (a : archive) : string =
    ArchivePretty.render80 (toPretty a)

  (* ---- One-Shot Archive Creation ---- *)

  fun makeEncoderFor (opts : write_options, method : ZipFormat.method, lvl : Deflate.level,
                      entryName : string) : stream_encoder * bool =
    let val code = ZipFormat.methodToCode method
    in
      case findCustomCodec (#codecs opts, code) of
        SOME {newEncoder = SOME mk, ...} => (mk lvl, false)
      | SOME {newEncoder = NONE, ...} =>
          fail (UnsupportedMethod code, SOME entryName, NONE, "custom codec is decode-only")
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
                  props = #lzmaProps opts,
                  level = lvl,
                  writeEndMarker = true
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
              fail (UnsupportedMethod code, SOME entryName, NONE,
                    "compression method cannot be encoded: " ^ ZipFormat.methodName method)
    end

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

  fun writeArchiveToSink (opts : write_options, sink : ByteSink.sink, specs : entry_spec list) : unit =
    let
      val orderedSpecs =
        if #sortEntries opts orelse #reproducible opts then
          ListSort.sort (fn (a : entry_spec, b : entry_spec) =>
            String.compare (#name (#header a), #name (#header b))) specs
        else specs

      val () =
        if Word8Vector.length (#prefix opts) > 0 then
          ByteSink.writeBytes (sink, #prefix opts)
        else ()
      val baseOff = ByteSink.position sink
      val rngRef = ref (Option.map Random.fromSeed (#rngSeed opts))

      val cdBuf = ByteBuf.new 1024
      val entryCount = ref 0
      val needZ64Archive = ref (#forceZip64 opts)

      fun writeOne ({header = hdr, data} : entry_spec) =
        let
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
          val uncompSize = IntInf.fromInt (Word8Vector.length data)
          val crc = Crc32.compute data

          val (encoder, lzmaEos) = makeEncoderFor (opts, method, lvl, name)
          val c1 = #feed encoder (Word8VectorSlice.full data)
          val c2 = #finish encoder ()
          val compRaw =
            if Word8Vector.length c1 = 0 then c2
            else if Word8Vector.length c2 = 0 then c1
            else Word8Vector.concat [c1, c2]

          val (wireMethod, wirePayload, wireCrc, aesExtraOpt) =
            case #encryption hdr of
              NONE => (method, compRaw, crc, NONE)
            | SOME (ZipFormat.NoEncryption, _) => (method, compRaw, crc, NONE)
            | SOME (ZipFormat.TraditionalZipCrypto, pw) =>
                let
                  val checkByte =
                    if #useDataDescriptor opts then Word8.fromInt ((dosTime div 256) mod 256)
                    else Word8.fromInt (Word32.toInt (Word32.>> (crc, 0w24)))
                  val {cipher, header12, rng} =
                    ZipCrypto.newTraditionalEncryptorWith {password = pw, checkByte = checkByte, rng = !rngRef}
                  val () = rngRef := rng
                  val ct = ZipCrypto.processChunk (cipher, Word8VectorSlice.full compRaw)
                in
                  (method, Word8Vector.concat [header12, ct], crc, NONE)
                end
            | SOME (ZipFormat.WinZipAe1 strength, pw) =>
                let
                  val {cipher, salt, pwdVerify, rng} =
                    ZipCrypto.newAesEncryptorWith {password = pw, strength = strength, rng = !rngRef}
                  val () = rngRef := rng
                  val ct = ZipCrypto.processChunk (cipher, Word8VectorSlice.full compRaw)
                  val tag10 = ZipCrypto.finishAuthTag cipher
                  val aeCrc = if IntInf.< (uncompSize, 20) then 0w0 else crc
                in
                  (ZipFormat.WinZipAes, Word8Vector.concat [salt, pwdVerify, ct, tag10], aeCrc,
                   SOME (ZipFormat.ExtraWinZipAes {aeVersion = 1, strength = strength, actualMethod = method}))
                end
            | SOME (ZipFormat.WinZipAe2 strength, pw) =>
                let
                  val {cipher, salt, pwdVerify, rng} =
                    ZipCrypto.newAesEncryptorWith {password = pw, strength = strength, rng = !rngRef}
                  val () = rngRef := rng
                  val ct = ZipCrypto.processChunk (cipher, Word8VectorSlice.full compRaw)
                  val tag10 = ZipCrypto.finishAuthTag cipher
                in
                  (ZipFormat.WinZipAes, Word8Vector.concat [salt, pwdVerify, ct, tag10], 0w0,
                   SOME (ZipFormat.ExtraWinZipAes {aeVersion = 2, strength = strength, actualMethod = method}))
                end
            | SOME _ => fail (UnsupportedEncryption, SOME name, NONE, "unsupported encryption for writing")

          val compSize = IntInf.fromInt (Word8Vector.length wirePayload)
          val relOffset = IntInf.- (ByteSink.position sink, baseOff)
          val needZ64Entry =
            #forceZip64 opts orelse
            IntInf.>= (uncompSize, sentinel32Inf) orelse
            IntInf.>= (compSize, sentinel32Inf) orelse
            IntInf.>= (relOffset, sentinel32Inf)
          val () = if needZ64Entry then needZ64Archive := true else ()

          val utf8Needed = not (isPureAscii name) orelse not (isPureAscii (#comment hdr))
          val useDd = #useDataDescriptor opts
          val flagsInt =
            (if enc <> ZipFormat.NoEncryption then 1 else 0) +
            (if lzmaEos then 2 else 0) +
            (if useDd then 8 else 0) +
            (if utf8Needed then 2048 else 0)
          val verNeeded = versionNeededFor (method, enc, needZ64Entry)
          val verMadeBy = 3 * 256 + Int.max (verNeeded, 30) (* Unix *)

          val perms =
            case #unixMode hdr of
              SOME m => m
            | NONE =>
                (case #kind hdr of
                   ZipFormat.Directory => 0wx01ED (* 0755 *)
                 | ZipFormat.Symlink => 0wx01FF   (* 0777 *)
                 | _ => 0wx01A4)                  (* 0644 *)
          val extAttrs =
            case #externalAttrs hdr of
              SOME ea => ea
            | NONE => ZipFormat.encodeUnixExternalAttrs {kind = #kind hdr, perms = perms}

          val userExtras =
            if needZ64Entry then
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
            (if needZ64Entry then
               [ZipFormat.ExtraZip64 {
                  uncompressedSize = SOME (if useDd then IntInf.fromInt 0 else uncompSize),
                  compressedSize = SOME (if useDd then IntInf.fromInt 0 else compSize),
                  localHeaderOffset = NONE, diskStart = NONE
                }]
             else []) @ baseExtras

          val cdExtras =
            (if needZ64Entry then
               [ZipFormat.ExtraZip64 {
                  uncompressedSize = if #forceZip64 opts orelse IntInf.>= (uncompSize, sentinel32Inf) then SOME uncompSize else NONE,
                  compressedSize = if #forceZip64 opts orelse IntInf.>= (compSize, sentinel32Inf) then SOME compSize else NONE,
                  localHeaderOffset = if #forceZip64 opts orelse IntInf.>= (relOffset, sentinel32Inf) then SOME relOffset else NONE,
                  diskStart = NONE
                }]
             else []) @ baseExtras

          val lfhExtraBytes =
            ZipFormat.encodeExtraFields {isCentral = false, fields = lfhExtras}
            handle Size => fail (CorruptExtraField, SOME name, NONE, "local extra field exceeds 65535 bytes")
          val cdExtraBytes =
            ZipFormat.encodeExtraFields {isCentral = true, fields = cdExtras}
            handle Size => fail (CorruptExtraField, SOME name, NONE, "central extra field exceeds 65535 bytes")
          val nameBytes = Byte.stringToBytes name
          val commentBytes = Byte.stringToBytes (#comment hdr)
          val () =
            if Word8Vector.length nameBytes > 65535 then
              fail (CorruptHeader, SOME name, NONE, "ZIP entry name exceeds 65535 bytes")
            else if Word8Vector.length lfhExtraBytes > 65535 orelse Word8Vector.length cdExtraBytes > 65535 then
              fail (CorruptExtraField, SOME name, NONE, "ZIP extra field exceeds 65535 bytes")
            else if Word8Vector.length commentBytes > 65535 then
              fail (CorruptHeader, SOME name, NONE, "ZIP entry comment exceeds 65535 bytes")
            else ()

          val lfhCrc = if useDd then 0w0 else wireCrc
          val lfhComp32 =
            if needZ64Entry then sentinel32
            else if useDd then 0w0
            else Word32.fromLargeInt compSize
          val lfhUncomp32 =
            if needZ64Entry then sentinel32
            else if useDd then 0w0
            else Word32.fromLargeInt uncompSize

          val lfh = ByteBuf.new (30 + Word8Vector.length nameBytes + Word8Vector.length lfhExtraBytes)
          val () = (
            ByteBuf.pushU32LE (lfh, sigLfh);
            ByteBuf.pushU16LE (lfh, verNeeded);
            ByteBuf.pushU16LE (lfh, flagsInt);
            ByteBuf.pushU16LE (lfh, ZipFormat.methodToCode wireMethod);
            ByteBuf.pushU16LE (lfh, dosTime);
            ByteBuf.pushU16LE (lfh, dosDate);
            ByteBuf.pushU32LE (lfh, lfhCrc);
            ByteBuf.pushU32LE (lfh, lfhComp32);
            ByteBuf.pushU32LE (lfh, lfhUncomp32);
            ByteBuf.pushU16LE (lfh, Word8Vector.length nameBytes);
            ByteBuf.pushU16LE (lfh, Word8Vector.length lfhExtraBytes);
            ByteBuf.pushBytes (lfh, nameBytes);
            ByteBuf.pushBytes (lfh, lfhExtraBytes)
          )
          val () = ByteSink.writeBytes (sink, ByteBuf.toVector lfh)
          val () = ByteSink.writeBytes (sink, wirePayload)

          val () =
            if useDd then
              let val dd = ByteBuf.new 24
              in
                ByteBuf.pushU32LE (dd, sigDataDesc);
                ByteBuf.pushU32LE (dd, wireCrc);
                if needZ64Entry then
                  (ByteBuf.pushU64LE (dd, compSize);
                   ByteBuf.pushU64LE (dd, uncompSize))
                else
                  (ByteBuf.pushU32LE (dd, Word32.fromLargeInt compSize);
                   ByteBuf.pushU32LE (dd, Word32.fromLargeInt uncompSize));
                ByteSink.writeBytes (sink, ByteBuf.toVector dd)
              end
            else ()

          val cdComp32 = if #forceZip64 opts orelse IntInf.>= (compSize, sentinel32Inf) then sentinel32 else Word32.fromLargeInt compSize
          val cdUncomp32 = if #forceZip64 opts orelse IntInf.>= (uncompSize, sentinel32Inf) then sentinel32 else Word32.fromLargeInt uncompSize
          val cdOff32 = if #forceZip64 opts orelse IntInf.>= (relOffset, sentinel32Inf) then sentinel32 else Word32.fromLargeInt relOffset

          val () = (
            ByteBuf.pushU32LE (cdBuf, sigCd);
            ByteBuf.pushU16LE (cdBuf, verMadeBy);
            ByteBuf.pushU16LE (cdBuf, verNeeded);
            ByteBuf.pushU16LE (cdBuf, flagsInt);
            ByteBuf.pushU16LE (cdBuf, ZipFormat.methodToCode wireMethod);
            ByteBuf.pushU16LE (cdBuf, dosTime);
            ByteBuf.pushU16LE (cdBuf, dosDate);
            ByteBuf.pushU32LE (cdBuf, wireCrc);
            ByteBuf.pushU32LE (cdBuf, cdComp32);
            ByteBuf.pushU32LE (cdBuf, cdUncomp32);
            ByteBuf.pushU16LE (cdBuf, Word8Vector.length nameBytes);
            ByteBuf.pushU16LE (cdBuf, Word8Vector.length cdExtraBytes);
            ByteBuf.pushU16LE (cdBuf, Word8Vector.length commentBytes);
            ByteBuf.pushU16LE (cdBuf, 0);
            ByteBuf.pushU16LE (cdBuf, 0);
            ByteBuf.pushU32LE (cdBuf, extAttrs);
            ByteBuf.pushU32LE (cdBuf, cdOff32);
            ByteBuf.pushBytes (cdBuf, nameBytes);
            ByteBuf.pushBytes (cdBuf, cdExtraBytes);
            ByteBuf.pushBytes (cdBuf, commentBytes);
            entryCount := !entryCount + 1
          )
        in () end

      val () = List.app writeOne orderedSpecs

      val cdStartRel = IntInf.- (ByteSink.position sink, baseOff)
      val cdBytes = ByteBuf.toVector cdBuf
      val cdSize = IntInf.fromInt (Word8Vector.length cdBytes)
      val () = ByteSink.writeBytes (sink, cdBytes)

      val nEnt = !entryCount
      val useZ64Eocd =
        !needZ64Archive orelse nEnt >= 65535 orelse
        IntInf.>= (cdStartRel, sentinel32Inf) orelse IntInf.>= (cdSize, sentinel32Inf)

      val () =
        if useZ64Eocd then
          let
            val z64OffRel = IntInf.- (ByteSink.position sink, baseOff)
            val z64 = ByteBuf.new 76
          in
            (* ZIP64 End of Central Directory Record (56 bytes) *)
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
            (* ZIP64 End of Central Directory Locator (20 bytes) *)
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
          fail (CorruptHeader, NONE, NONE, "ZIP archive comment exceeds 65535 bytes")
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
    in
      ByteSink.flush sink
    end

  fun createBytes (opts : write_options) (specs : entry_spec list) : Word8Vector.vector =
    let
      val (sink, finish) = ByteSink.toBytes ()
      val () = writeArchiveToSink (opts, sink, specs)
      val () = ByteSink.close sink
    in
      finish ()
    end

  fun createFile (opts : write_options) (path : string) (specs : entry_spec list) : unit =
    FileIo.withAtomicFile path (fn sink => writeArchiveToSink (opts, sink, specs))
    handle ex => fail (IoError, NONE, NONE, exnMessage ex)
end
