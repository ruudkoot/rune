(* Safe-by-default random-access ARJ archive reader, validator, inspector,
   multi-volume and chapter query engine, and one-shot creator
   (docs/plans/lib/arj.md, M7).

   Implements: ARJ *)
structure Arj :> ARJ =
struct
  datatype error_kind =
      NotAnArj
    | Truncated
    | CorruptHeader
    | CorruptExtendedHeader
    | CorruptMultiVolume
    | CorruptChapter
    | DuplicateEntry
    | UnsafePath of ArchivePath.path_issue
    | OutputLimitExceeded
    | RatioLimitExceeded
    | EntryLimitExceeded
    | HeaderLimitExceeded
    | ChecksumMismatch
    | SizeMismatch
    | UnsupportedMethod of int
    | UnsupportedEncryption of int
    | PasswordRequired
    | WrongPassword
    | SecurityEnvelopeError
    | ProtectErrorKind
    | IoError

  exception ArjError of {
    kind : error_kind,
    entry : string option,
    offset : IntInf.int option,
    message : string
  }

  fun fail (kind, entry, offset, msg) =
    raise ArjError {kind = kind, entry = entry, offset = offset, message = msg}

  type limits = {
    maxEntries : int option,
    maxEntryUncompressed : IntInf.int option,
    maxTotalUncompressed : IntInf.int option,
    maxCompressionRatio : int option,
    ratioMinBytes : IntInf.int,
    maxHeaderBytes : int,
    maxExtendedHeaders : int,
    maxExtendedHeaderBytes : int,
    maxScanBytes : IntInf.int,
    allowPrefixBytes : bool,
    allowTrailingBytes : bool,
    allowDuplicateNames : bool,
    allowEncrypted : bool,
    strictLzssDistances : bool
  }

  val defaultLimits : limits = {
    maxEntries = SOME 65536,
    maxEntryUncompressed = SOME ArchiveLimits.twoFiftySixMiB,
    maxTotalUncompressed = SOME ArchiveLimits.oneGiB,
    maxCompressionRatio = SOME 1000,
    ratioMinBytes = ArchiveLimits.oneMiB,
    maxHeaderBytes = ArjFormat.maxBasicHeaderSize,
    maxExtendedHeaders = 64,
    maxExtendedHeaderBytes = 65536,
    maxScanBytes = ArchiveLimits.oneMiB,
    allowPrefixBytes = true,
    allowTrailingBytes = true,
    allowDuplicateNames = true,
    allowEncrypted = true,
    strictLzssDistances = true
  }

  val strictLimits : limits = {
    maxEntries = SOME 65536,
    maxEntryUncompressed = SOME ArchiveLimits.twoFiftySixMiB,
    maxTotalUncompressed = SOME ArchiveLimits.oneGiB,
    maxCompressionRatio = SOME 1000,
    ratioMinBytes = ArchiveLimits.oneMiB,
    maxHeaderBytes = ArjFormat.maxBasicHeaderSize,
    maxExtendedHeaders = 64,
    maxExtendedHeaderBytes = 65536,
    maxScanBytes = IntInf.fromInt 0,
    allowPrefixBytes = false,
    allowTrailingBytes = false,
    allowDuplicateNames = false,
    allowEncrypted = true,
    strictLzssDistances = true
  }

  val lenientLimits : limits = {
    maxEntries = SOME 262144,
    maxEntryUncompressed = SOME (IntInf.* (IntInf.fromInt 512, ArchiveLimits.oneMiB)),
    maxTotalUncompressed = SOME (IntInf.* (IntInf.fromInt 2, ArchiveLimits.oneGiB)),
    maxCompressionRatio = SOME 10000,
    ratioMinBytes = ArchiveLimits.oneMiB,
    maxHeaderBytes = ArjFormat.maxBasicHeaderSize,
    maxExtendedHeaders = 128,
    maxExtendedHeaderBytes = 131072,
    maxScanBytes = ArchiveLimits.sixteenMiB,
    allowPrefixBytes = true,
    allowTrailingBytes = true,
    allowDuplicateNames = true,
    allowEncrypted = true,
    strictLzssDistances = false
  }

  type read_options = {
    limits : limits,
    encodingOverride : Encoding.scheme option,
    textErrorMode : Encoding.error_mode,
    normalizeTextMode : bool
  }

  val defaultReadOptions : read_options = {
    limits = defaultLimits,
    encodingOverride = NONE,
    textErrorMode = Encoding.Strict,
    normalizeTextMode = false
  }

  type fragment = {
    volumeIndex : int,
    headerOffset : IntInf.int,
    dataOffset : IntInf.int,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    extFilePos : IntInf.int,
    crc32 : Word32.word,
    continuedFromPrev : bool,
    continuedToNext : bool
  }

  type entry = {
    index : int,
    name : string,
    rawName : Word8Vector.vector,
    altName : string option,
    comment : string,
    rawComment : Word8Vector.vector,
    fileType : ArjFormat.file_type,
    method : ArjFormat.method,
    encryption : ArjFormat.encryption,
    flags : ArjFormat.local_flags,
    hostOs : ArjFormat.host_os,
    archiverVer : int,
    minVerToExtract : int,
    passwordModifier : Word8.word,
    rawMtime : Word32.word,
    mtimeDos : DateTime.plain option,
    mtimeUtc : DateTime.instant option,
    atimeUtc : DateTime.instant option,
    ctimeUtc : DateTime.instant option,
    crc32 : Word32.word,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    fileMode : Word32.word,
    unixMode : Word32.word option,
    firstChapter : int,
    lastChapter : int,
    extendedHeaders : ArjFormat.ext_header list,
    unixSpecial : ArjFormat.ux_special option,
    ownerName : {user : string, group : string option} option,
    ownerNumeric : {uid : Word32.word, gid : Word32.word} option,
    fragments : fragment list
  }

  type chapter_info = {
    chapter : int,
    label : string,
    timestamp : DateTime.instant option,
    entryCount : int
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
    hasProtection : bool,
    hasSecurityEnvelope : bool,
    volumeCount : int,
    chapterCount : int,
    issues : validation_issue list
  }

  type write_options = {
    archiveName : string,
    comment : string,
    defaultMethod : ArjFormat.method,
    fallbackToStore : bool,
    hostOs : ArjFormat.host_os,
    encoding : Encoding.scheme,
    ansiCodepage : bool,
    emitR9Timestamps : bool,
    prefix : Word8Vector.vector,
    reproducible : bool,
    fixedTime : DateTime.instant option,
    sortEntries : bool,
    encryption : (ArjFormat.encryption * string) option,
    passwordModifier : Word8.word option,
    protectionFactor : int option,
    maxStreamBufferBytes : int
  }

  val defaultWriteOptions : write_options = {
    archiveName = "archive.arj",
    comment = "",
    defaultMethod = ArjFormat.CompressedMost,
    fallbackToStore = true,
    hostOs = ArjFormat.Unix,
    encoding = Encoding.Cp437,
    ansiCodepage = false,
    emitR9Timestamps = true,
    prefix = Word8Vector.fromList [],
    reproducible = false,
    fixedTime = NONE,
    sortEntries = false,
    encryption = NONE,
    passwordModifier = NONE,
    protectionFactor = NONE,
    maxStreamBufferBytes = 64 * 1024 * 1024
  }

  val dosEpochInstant : DateTime.instant =
    DateTime.instantFromUtcPlain ArchiveTime.dosEpoch

  val reproducibleWriteOptions : write_options = {
    archiveName = "archive.arj",
    comment = "",
    defaultMethod = ArjFormat.CompressedMost,
    fallbackToStore = true,
    hostOs = ArjFormat.Unix,
    encoding = Encoding.Cp437,
    ansiCodepage = false,
    emitR9Timestamps = false,
    prefix = Word8Vector.fromList [],
    reproducible = true,
    fixedTime = SOME dosEpochInstant,
    sortEntries = true,
    encryption = NONE,
    passwordModifier = SOME 0w0,
    protectionFactor = NONE,
    maxStreamBufferBytes = 64 * 1024 * 1024
  }

  type entry_header = {
    name : string,
    fileType : ArjFormat.file_type,
    method : ArjFormat.method option,
    mtime : DateTime.instant option,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    dosTime : DateTime.plain option,
    fileMode : Word32.word option,
    comment : string,
    extendedHeaders : ArjFormat.ext_header list,
    firstChapter : int,
    lastChapter : int,
    encryption : (ArjFormat.encryption * string) option,
    passwordModifier : Word8.word option
  }

  fun makeEntryHeader (name : string) : entry_header = {
    name = name,
    fileType = ArjFormat.Binary,
    method = NONE,
    mtime = NONE,
    atime = NONE,
    ctime = NONE,
    dosTime = NONE,
    fileMode = NONE,
    comment = "",
    extendedHeaders = [],
    firstChapter = 0,
    lastChapter = 0,
    encryption = NONE,
    passwordModifier = NONE
  }

  type entry_spec = {
    header : entry_header,
    data : Word8Vector.vector
  }

  type frag_meta = {
    method : ArjFormat.method,
    garbled : bool,
    encryption : ArjFormat.encryption,
    passwordModifier : Word8.word,
    rawMtime : Word32.word,
    archiverVer : int
  }

  type archive = {
    sources : ByteSource.source vector,
    opts : read_options,
    mainHeaders : ArjFormat.main_header list,
    prefixLen : IntInf.int,
    eoaOffset : IntInf.int,
    trailingBytes : IntInf.int,
    entriesVec : entry vector,
    fragMetaVec : frag_meta vector vector,
    chaptersList : chapter_info list,
    protInfo : ArjProtect.info option
  }

  (* ---- Low-Level Header & Extended Header Readers ---- *)

  fun readExtHeadersFromSource (src : ByteSource.source, startOff : IntInf.int, lims : limits)
      : ArjFormat.ext_header list * IntInf.int =
    let
      val fSize = ByteSource.size src
      val maxCnt = #maxExtendedHeaders lims
      val maxBytes = IntInf.fromInt (#maxExtendedHeaderBytes lims)

      fun finishPending (pendingOpt, acc) =
        case pendingOpt of
          NONE => acc
        | SOME (pid, chunksRev) =>
            ArjFormat.decodeExtHeader (pid, Word8Vector.concat (List.rev chunksRev)) :: acc

      fun loop (off, cnt, bytesAcc, pendingOpt, acc) =
        if IntInf.+ (off, IntInf.fromInt 2) > fSize then
          fail (Truncated, NONE, SOME off, "truncated extended header length")
        else
          let
            val lenBytes = ByteSource.readExact (src, off, 2)
            val extLen = Binary.getU16LE (lenBytes, 0)
            val off2 = IntInf.+ (off, IntInf.fromInt 2)
          in
            if extLen = 0 then
              (List.rev (finishPending (pendingOpt, acc)), off2)
            else
              let
                val cnt' = cnt + 1
                val bytes' = IntInf.+ (bytesAcc, IntInf.fromInt extLen)
                val () =
                  if cnt' > maxCnt orelse IntInf.> (bytes', maxBytes) then
                    fail (HeaderLimitExceeded, NONE, SOME off, "extended header count/size exceeds limit")
                  else ()
                val () =
                  if IntInf.+ (off2, IntInf.fromInt (extLen + 4)) > fSize then
                    fail (Truncated, NONE, SOME off, "truncated extended header block")
                  else ()
                val blk = ByteSource.readExact (src, off2, extLen)
                val crcBytes = ByteSource.readExact (src, IntInf.+ (off2, IntInf.fromInt extLen), 4)
                val storedCrc = Binary.getU32LE (crcBytes, 0)
                val calcCrc = Crc32.compute blk
                val () =
                  if storedCrc <> calcCrc then
                    fail (CorruptExtendedHeader, NONE, SOME off, "extended header CRC-32 mismatch")
                  else ()
                val nextOff = IntInf.+ (off2, IntInf.fromInt (extLen + 4))
              in
                if extLen < 2 then
                  let val acc1 = finishPending (pendingOpt, acc)
                  in loop (nextOff, cnt', bytes', NONE, ArjFormat.ExtUnknown {id = 0w0, data = blk} :: acc1) end
                else
                  let
                    val id = Word8Vector.sub (blk, 0)
                    val cont = Word8Vector.sub (blk, 1) <> 0w0
                    val payload = Word8VectorSlice.vector (Word8VectorSlice.slice (blk, 2, NONE))
                    val (nextPending, nextAcc) =
                      case pendingOpt of
                        SOME (pid, chunks) =>
                          if pid = id then
                            if cont then (SOME (pid, payload :: chunks), acc)
                            else (NONE, ArjFormat.decodeExtHeader (pid, Word8Vector.concat (List.rev (payload :: chunks))) :: acc)
                          else
                            let val acc1 = finishPending (pendingOpt, acc)
                            in
                              if cont then (SOME (id, [payload]), acc1)
                              else (NONE, ArjFormat.decodeExtHeader (id, payload) :: acc1)
                            end
                      | NONE =>
                          if cont then (SOME (id, [payload]), acc)
                          else (NONE, ArjFormat.decodeExtHeader (id, payload) :: acc)
                  in
                    loop (nextOff, cnt', bytes', nextPending, nextAcc)
                  end
              end
          end
    in
      loop (startOff, 0, IntInf.fromInt 0, NONE, [])
    end

  (* Official ARJTECH.DOC 7-step Main Header scan (supports SFX stubs, skips decoy 0x60 0xEA) *)
  fun locateMainHeader (src : ByteSource.source, lims : limits)
      : IntInf.int * Word8Vector.vector * Word32.word * IntInf.int =
    let
      val fSize = ByteSource.size src
      val maxH = Int.min (#maxHeaderBytes lims, ArjFormat.maxBasicHeaderSize)
      val scanCap =
        if #allowPrefixBytes lims then IntInf.min (fSize, IntInf.+ (#maxScanBytes lims, IntInf.fromInt 4))
        else IntInf.min (fSize, IntInf.fromInt 4)
      val maxScanPos =
        if #allowPrefixBytes lims then IntInf.min (IntInf.- (fSize, IntInf.fromInt 4), #maxScanBytes lims)
        else IntInf.fromInt 0

      fun validateAt (pos : IntInf.int) : (Word8Vector.vector * Word32.word * IntInf.int) option =
        if IntInf.+ (pos, IntInf.fromInt 4) > fSize then NONE
        else
          let
            val sig4 = ByteSource.readExact (src, pos, 4)
            val id = Binary.getU16LE (sig4, 0)
            val bSz = Binary.getU16LE (sig4, 2)
          in
            if id <> ArjFormat.headerId then NONE
            else if bSz = 0 then NONE
            else if bSz < ArjFormat.minFirstHeaderSize + 2 orelse bSz > maxH then NONE
            else if IntInf.+ (pos, IntInf.fromInt (4 + bSz + 4)) > fSize then NONE
            else
              let
                val basic = ByteSource.readExact (src, IntInf.+ (pos, IntInf.fromInt 4), bSz)
                val firstSz = Word8.toInt (Word8Vector.sub (basic, 0))
                val fType = Word8.toInt (Word8Vector.sub (basic, 6))
                val crcBytes = ByteSource.readExact (src, IntInf.+ (pos, IntInf.fromInt (4 + bSz)), 4)
                val storedCrc = Binary.getU32LE (crcBytes, 0)
              in
                if firstSz < ArjFormat.minFirstHeaderSize orelse firstSz > bSz - 2 then NONE
                else if fType <> 2 then NONE
                else if Crc32.compute basic <> storedCrc then NONE
                else SOME (basic, storedCrc, IntInf.+ (pos, IntInf.fromInt (4 + bSz + 4)))
              end
          end

      (* Fast check at offset 0 first to give precise Truncated/CorruptHeader diagnostics *)
      val () =
        if IntInf.< (fSize, IntInf.fromInt 4) then
          fail (Truncated, NONE, SOME (IntInf.fromInt 0), "input shorter than 4-byte ARJ header")
        else ()
    in
      case validateAt (IntInf.fromInt 0) of
        SOME (basic, crc, afterCrc) => (IntInf.fromInt 0, basic, crc, afterCrc)
      | NONE =>
          if not (#allowPrefixBytes lims) orelse IntInf.<= (maxScanPos, IntInf.fromInt 0) then
            let
              val sig4 = ByteSource.readExact (src, IntInf.fromInt 0, 4)
              val id = Binary.getU16LE (sig4, 0)
              val bSz = Binary.getU16LE (sig4, 2)
            in
              if id <> ArjFormat.headerId then
                fail (NotAnArj, NONE, SOME (IntInf.fromInt 0), "missing ARJ header signature 0xEA60")
              else if bSz = 0 then
                fail (CorruptHeader, NONE, SOME (IntInf.fromInt 0), "missing ARJ main header (starts with EOA marker)")
              else if bSz > maxH then
                fail (CorruptHeader, NONE, SOME (IntInf.fromInt 0), "ARJ main header exceeds maxHeaderBytes")
              else if IntInf.+ (IntInf.fromInt (4 + bSz + 4), IntInf.fromInt 0) > fSize then
                fail (Truncated, NONE, SOME (IntInf.fromInt 0), "truncated ARJ main header")
              else
                fail (CorruptHeader, NONE, SOME (IntInf.fromInt 0), "invalid ARJ main header fields or CRC-32")
            end
          else
            let
              (* Chunked forward scan up to maxScanPos for SFX prefix *)
              val chunkSize = 65536
              fun scanChunk (baseOff : IntInf.int) =
                if IntInf.> (baseOff, maxScanPos) then
                  (* Distinguish truncated non-SFX file starting with 0x60 0xEA from NotAnArj *)
                  let
                    val sig4 = ByteSource.readExact (src, IntInf.fromInt 0, 4)
                    val id = Binary.getU16LE (sig4, 0)
                    val bSz = Binary.getU16LE (sig4, 2)
                  in
                    if id = ArjFormat.headerId andalso bSz > 0 andalso bSz <= maxH
                       andalso IntInf.< (fSize, IntInf.fromInt (4 + bSz + 4)) then
                      fail (Truncated, NONE, SOME (IntInf.fromInt 0), "truncated ARJ main header")
                    else
                      fail (NotAnArj, NONE, SOME (IntInf.fromInt 0), "no valid ARJ main header found within maxScanBytes")
                  end
                else
                  let
                    val rem = IntInf.+ (IntInf.- (maxScanPos, baseOff), IntInf.fromInt 2)
                    val take =
                      if IntInf.< (rem, IntInf.fromInt chunkSize) then IntInf.toInt rem else chunkSize
                    val avail = IntInf.- (fSize, baseOff)
                    val readLen =
                      if IntInf.< (avail, IntInf.fromInt take) then IntInf.toInt avail else take
                    val buf = ByteSource.readExact (src, baseOff, readLen)
                    fun search i =
                      if i + 1 >= readLen then NONE
                      else if Word8Vector.sub (buf, i) = 0wx60 andalso Word8Vector.sub (buf, i + 1) = 0wxEA then
                        let val cand = IntInf.+ (baseOff, IntInf.fromInt i)
                        in
                          if IntInf.> (cand, maxScanPos) then NONE
                          else
                            case validateAt cand of
                              SOME hit => SOME (cand, hit)
                            | NONE => search (i + 1)
                        end
                      else search (i + 1)
                  in
                    case search 0 of
                      SOME (pos, (basic, crc, afterCrc)) => (pos, basic, crc, afterCrc)
                    | NONE =>
                        let val step = Int.max (1, readLen - 1)
                        in scanChunk (IntInf.+ (baseOff, IntInf.fromInt step)) end
                  end
              val _ = scanCap
            in
              scanChunk (IntInf.fromInt 1)
            end
    end

  fun extractExtMeta (exts : ArjFormat.ext_header list) =
    let
      fun findUx [] = NONE
        | findUx (ArjFormat.ExtUnixSpecial u :: _) = SOME u
        | findUx (_ :: xs) = findUx xs
      fun findOwnName [] = NONE
        | findOwnName (ArjFormat.ExtOwnerName o' :: _) = SOME o'
        | findOwnName (_ :: xs) = findOwnName xs
      fun findOwnNum [] = NONE
        | findOwnNum (ArjFormat.ExtOwnerNumeric o' :: _) = SOME o'
        | findOwnNum (_ :: xs) = findOwnNum xs
    in
      (findUx exts, findOwnName exts, findOwnNum exts)
    end

  fun extractUnixMode (os : ArjFormat.host_os, fm : Word32.word) : Word32.word option =
    case os of
      ArjFormat.Unix => SOME fm
    | ArjFormat.NeXt => SOME fm
    | _ => NONE

  fun parseChapterLabelNum (name : string, headerChap : int) : int =
    if headerChap > 0 then headerChap
    else if String.size name = 9 andalso String.isPrefix "<<<" name andalso String.isSuffix ">>>" name then
      let
        val c0 = String.sub (name, 3)
        val c1 = String.sub (name, 4)
        val c2 = String.sub (name, 5)
      in
        if Char.isDigit c0 andalso Char.isDigit c1 andalso Char.isDigit c2 then
          (Char.ord c0 - Char.ord #"0") * 100 +
          (Char.ord c1 - Char.ord #"0") * 10 +
          (Char.ord c2 - Char.ord #"0")
        else 0
      end
    else 0

  fun openVolumes (opts : read_options) (srcs : ByteSource.source list) : archive =
    let
      val () = if null srcs then fail (NotAnArj, NONE, NONE, "no ARJ volume sources supplied") else ()
      val lims = #limits opts
      val maxH = Int.min (#maxHeaderBytes lims, ArjFormat.maxBasicHeaderSize)
      val srcVec = Vector.fromList srcs

      val mainHeadersAcc = ref ([] : ArjFormat.main_header list)
      val prefixLen0 = ref (IntInf.fromInt 0)
      val eoaOff0 = ref (IntInf.fromInt 0)
      val trailing0 = ref (IntInf.fromInt 0)
      val entriesRev = ref ([] : (entry * frag_meta list) list)
      val entryIdx = ref 0
      val seenNames = ref (StringSet.empty)
      val chaptersRev = ref ([] : (int * string * DateTime.instant option) list)
      (* Pending split entry across volumes (with per-fragment decode metadata) *)
      val pendingSplit = ref (NONE : (entry * frag_meta list) option)

      fun checkEntryCap cnt =
        case #maxEntries lims of
          SOME m => if cnt > m then fail (EntryLimitExceeded, NONE, NONE, "ARJ entry count exceeds maxEntries") else ()
        | NONE => ()

      fun processVolume (volIdx : int, src : ByteSource.source) : unit =
        let
          val fSize = ByteSource.size src
          val (mOff, mBasic, mCrc, mAfterCrc) = locateMainHeader (src, lims)
          val () = if volIdx = 0 then prefixLen0 := mOff else ()
          val (mExts, firstLocalOff) = readExtHeadersFromSource (src, mAfterCrc, lims)
          val mHdr = ArjFormat.parseMainHeaderBasic {
            basicBytes = mBasic,
            headerCrc32 = mCrc,
            extendedHeaders = mExts,
            encodingOverride = #encodingOverride opts,
            textErrorMode = #textErrorMode opts
          }
          val () = mainHeadersAcc := mHdr :: !mainHeadersAcc
          val mainAnsi = #ansiCodepage (#flags mHdr)
          val mainDual = #dualName (#flags mHdr)
          val mainEnc = #encryption mHdr
          val isChapterArchive = #lastChapter mHdr > 0

          fun scanLocals (off : IntInf.int) : IntInf.int =
            if IntInf.+ (off, IntInf.fromInt 4) > fSize then
              fail (Truncated, NONE, SOME off, "unexpected EOF while scanning ARJ local headers")
            else
              let
                val sig4 = ByteSource.readExact (src, off, 4)
                val id = Binary.getU16LE (sig4, 0)
                val bSz = Binary.getU16LE (sig4, 2)
              in
                if id <> ArjFormat.headerId then
                  fail (CorruptHeader, NONE, SOME off, "invalid ARJ local header signature")
                else if bSz = 0 then
                  IntInf.+ (off, IntInf.fromInt 4)
                else if bSz < ArjFormat.minFirstHeaderSize + 2 orelse bSz > maxH then
                  fail (CorruptHeader, NONE, SOME off, "ARJ local header basic size out of bounds")
                else if IntInf.+ (off, IntInf.fromInt (4 + bSz + 4)) > fSize then
                  fail (Truncated, NONE, SOME off, "truncated ARJ local header")
                else
                  let
                    val basic = ByteSource.readExact (src, IntInf.+ (off, IntInf.fromInt 4), bSz)
                    val firstSz = Word8.toInt (Word8Vector.sub (basic, 0))
                    val () =
                      if firstSz < ArjFormat.minFirstHeaderSize orelse firstSz > bSz - 2 then
                        fail (CorruptHeader, NONE, SOME off, "ARJ local first_hdr_size out of bounds")
                      else ()
                    val crcBytes = ByteSource.readExact (src, IntInf.+ (off, IntInf.fromInt (4 + bSz)), 4)
                    val storedCrc = Binary.getU32LE (crcBytes, 0)
                    val () =
                      if Crc32.compute basic <> storedCrc then
                        fail (CorruptHeader, NONE, SOME off, "ARJ local header CRC-32 mismatch")
                      else ()
                    val (exts, dataOff) = readExtHeadersFromSource (src, IntInf.+ (off, IntInf.fromInt (4 + bSz + 4)), lims)
                    val lh = ArjFormat.parseLocalHeaderBasic {
                      basicBytes = basic,
                      headerCrc32 = storedCrc,
                      extendedHeaders = exts,
                      mainAnsiCodepage = mainAnsi,
                      mainDualName = mainDual,
                      encodingOverride = #encodingOverride opts,
                      textErrorMode = #textErrorMode opts
                    }
                    val compSz = #compressedSize lh
                    val nextOff = IntInf.+ (dataOff, compSz)
                    val () =
                      if IntInf.> (nextOff, fSize) then
                        fail (Truncated, SOME (#name lh), SOME off, "ARJ entry compressed payload exceeds volume size")
                      else ()
                  in
                    case #fileType lh of
                      ArjFormat.ChapterLabel =>
                        let
                          val chNum = parseChapterLabelNum (#name lh, #lastChapter lh)
                          val tsOpt =
                            case #mtimeUtc lh of
                              SOME t => SOME t
                            | NONE => Option.map DateTime.instantFromUtcPlain (#mtimeDos lh)
                        in
                          chaptersRev := (chNum, #name lh, tsOpt) :: !chaptersRev;
                          scanLocals nextOff
                        end
                    | _ =>
                        let
                          val fl = #flags lh
                          val frag : fragment = {
                            volumeIndex = volIdx,
                            headerOffset = off,
                            dataOffset = dataOff,
                            compressedSize = compSz,
                            uncompressedSize = #uncompressedSize lh,
                            extFilePos = #extFilePos lh,
                            crc32 = #crc32 lh,
                            continuedFromPrev = #extFile fl,
                            continuedToNext = #volume fl
                          }
                          val fragEnc =
                            if not (#garbled fl) then ArjFormat.NoEncryption
                            else if mainEnc = ArjFormat.NoEncryption then ArjFormat.StandardGarble
                            else mainEnc
                          val fMeta : frag_meta = {
                            method = #method lh,
                            garbled = #garbled fl,
                            encryption = fragEnc,
                            passwordModifier = #passwordModifier lh,
                            rawMtime = #rawMtime lh,
                            archiverVer = #archiverVer lh
                          }
                          val () =
                            if #extFile fl then
                              case !pendingSplit of
                                NONE =>
                                  fail (CorruptMultiVolume, SOME (#name lh), SOME off,
                                        "continuation fragment without preceding split entry")
                              | SOME (prev, prevMetas) =>
                                  let
                                    val prevVol = #volumeIndex (hd (#fragments prev))
                                  in
                                    if volIdx <> prevVol + 1 then
                                      fail (CorruptMultiVolume, SOME (#name lh), SOME off,
                                            "split entry continuation volume index out of order")
                                    else if #name prev <> #name lh then
                                      fail (CorruptMultiVolume, SOME (#name lh), SOME off,
                                            "split entry filename mismatch across volumes")
                                    else if #extFilePos lh <> #uncompressedSize prev then
                                      fail (CorruptMultiVolume, SOME (#name lh), SOME off,
                                            "split entry extFilePos does not match cumulative uncompressed offset")
                                    else
                                      let
                                        val newComp = IntInf.+ (#compressedSize prev, compSz)
                                        val newOrig = IntInf.+ (#uncompressedSize prev, #uncompressedSize lh)
                                        val newCrc = Crc32.combine (#crc32 prev, #crc32 lh, #uncompressedSize lh)
                                        val newMetas =
                                          if #volume fl then fMeta :: prevMetas
                                          else List.rev (fMeta :: prevMetas)
                                        val merged : entry = {
                                          index = #index prev,
                                          name = #name prev,
                                          rawName = #rawName prev,
                                          altName = #altName prev,
                                          comment = #comment prev,
                                          rawComment = #rawComment prev,
                                          fileType = #fileType prev,
                                          method = #method prev,
                                          encryption = #encryption prev,
                                          flags = #flags prev,
                                          hostOs = #hostOs prev,
                                          archiverVer = #archiverVer prev,
                                          minVerToExtract = #minVerToExtract prev,
                                          passwordModifier = #passwordModifier prev,
                                          rawMtime = #rawMtime prev,
                                          mtimeDos = #mtimeDos prev,
                                          mtimeUtc = #mtimeUtc prev,
                                          atimeUtc = #atimeUtc prev,
                                          ctimeUtc = #ctimeUtc prev,
                                          crc32 = newCrc,
                                          compressedSize = newComp,
                                          uncompressedSize = newOrig,
                                          fileMode = #fileMode prev,
                                          unixMode = #unixMode prev,
                                          firstChapter = #firstChapter prev,
                                          lastChapter = #lastChapter prev,
                                          extendedHeaders = #extendedHeaders prev,
                                          unixSpecial = #unixSpecial prev,
                                          ownerName = #ownerName prev,
                                          ownerNumeric = #ownerNumeric prev,
                                          fragments =
                                            if #volume fl then frag :: #fragments prev
                                            else List.rev (frag :: #fragments prev)
                                        }
                                      in
                                        if #volume fl then pendingSplit := SOME (merged, newMetas)
                                        else (pendingSplit := NONE; entriesRev := (merged, newMetas) :: !entriesRev)
                                      end
                                  end
                            else
                              let
                                val () =
                                  case !pendingSplit of
                                    SOME (unfinished, _) =>
                                      fail (CorruptMultiVolume, SOME (#name unfinished), SOME off,
                                            "incomplete split entry before next archive member")
                                  | NONE => ()
                                val idx = !entryIdx
                                val () = entryIdx := idx + 1
                                val () = checkEntryCap (idx + 1)
                                val nm = #name lh
                                val () =
                                  if not (#allowDuplicateNames lims) andalso not isChapterArchive
                                     andalso StringSet.member (!seenNames, nm) then
                                    fail (DuplicateEntry, SOME nm, SOME off, "duplicate ARJ entry name: " ^ nm)
                                  else
                                    seenNames := StringSet.add (!seenNames, nm)
                                val (uxOpt, ownNmOpt, ownNumOpt) = extractExtMeta exts
                                val e : entry = {
                                  index = idx,
                                  name = nm,
                                  rawName = #rawName lh,
                                  altName = #altName lh,
                                  comment = #comment lh,
                                  rawComment = #rawComment lh,
                                  fileType = #fileType lh,
                                  method = #method lh,
                                  encryption = fragEnc,
                                  flags = fl,
                                  hostOs = #hostOs lh,
                                  archiverVer = #archiverVer lh,
                                  minVerToExtract = #minVerToExtract lh,
                                  passwordModifier = #passwordModifier lh,
                                  rawMtime = #rawMtime lh,
                                  mtimeDos = #mtimeDos lh,
                                  mtimeUtc = #mtimeUtc lh,
                                  atimeUtc = #atimeUtc lh,
                                  ctimeUtc = #ctimeUtc lh,
                                  crc32 = #crc32 lh,
                                  compressedSize = compSz,
                                  uncompressedSize = #uncompressedSize lh,
                                  fileMode = #fileMode lh,
                                  unixMode = extractUnixMode (#hostOs lh, #fileMode lh),
                                  firstChapter = #firstChapter lh,
                                  lastChapter = #lastChapter lh,
                                  extendedHeaders = exts,
                                  unixSpecial = uxOpt,
                                  ownerName = ownNmOpt,
                                  ownerNumeric = ownNumOpt,
                                  fragments = [frag]
                                }
                              in
                                if #volume fl then pendingSplit := SOME (e, [fMeta])
                                else entriesRev := (e, [fMeta]) :: !entriesRev
                              end
                        in
                          scanLocals nextOff
                        end
                  end
              end

          val afterEoa = scanLocals firstLocalOff
          val volTrail = IntInf.- (fSize, afterEoa)
          val () =
            if volIdx = 0 then
              (eoaOff0 := IntInf.- (afterEoa, IntInf.fromInt 4);
               trailing0 := volTrail)
            else if not (#allowTrailingBytes lims) andalso IntInf.> (volTrail, IntInf.fromInt 0) then
              let
                val volProt = if #arjProtect (#flags mHdr) then Option.isSome (ArjProtect.inspectSource src) else false
                val explained = volProt orelse (#secured (#flags mHdr) andalso #securityEnvelopeLen mHdr > 0)
              in
                if not explained then
                  fail (CorruptHeader, NONE, SOME (IntInf.- (afterEoa, IntInf.fromInt 4)),
                        "unexpected trailing bytes after ARJ volume end-of-archive marker")
                else ()
              end
            else ()
        in
          ()
        end

      fun runVols (i, []) = ()
        | runVols (i, s :: rest) = (processVolume (i, s); runVols (i + 1, rest))
      val () = runVols (0, srcs)

      val () =
        case !pendingSplit of
          SOME (unfinished, _) =>
            fail (CorruptMultiVolume, SOME (#name unfinished), NONE,
                  "multi-volume archive ended with incomplete split entry")
        | NONE => ()

      val mainHdrs = List.rev (!mainHeadersAcc)
      val m0 = hd mainHdrs
      val protOpt =
        if #arjProtect (#flags m0) then ArjProtect.inspectSource (Vector.sub (srcVec, 0))
        else NONE
      val () =
        if not (#allowTrailingBytes lims) andalso IntInf.> (!trailing0, IntInf.fromInt 0) then
          let
            val explained =
              Option.isSome protOpt orelse (#secured (#flags m0) andalso #securityEnvelopeLen m0 > 0)
          in
            if not explained then
              fail (CorruptHeader, NONE, SOME (!eoaOff0), "unexpected trailing bytes after ARJ end-of-archive marker")
            else ()
          end
        else ()

      val entriesWithMeta = List.rev (!entriesRev)
      val entriesList = List.map #1 entriesWithMeta
      val entriesVec = Vector.fromList entriesList
      val fragMetaVec = Vector.fromList (List.map (fn (_, ms) => Vector.fromList ms) entriesWithMeta)

      fun countInChap ch =
        List.length (List.filter (fn e : entry =>
          (#firstChapter e = 0 orelse #firstChapter e <= ch) andalso
          (#lastChapter e = 0 orelse ch <= #lastChapter e)) entriesList)

      val chaptersList =
        List.map (fn (ch, lbl, ts) => {
          chapter = ch,
          label = lbl,
          timestamp = ts,
          entryCount = countInChap ch
        }) (List.rev (!chaptersRev))
    in
      {sources = srcVec,
       opts = opts,
       mainHeaders = mainHdrs,
       prefixLen = !prefixLen0,
       eoaOffset = !eoaOff0,
       trailingBytes = !trailing0,
       entriesVec = entriesVec,
       fragMetaVec = fragMetaVec,
       chaptersList = chaptersList,
       protInfo = protOpt}
    end

  fun openSource (opts : read_options) (src : ByteSource.source) : archive =
    openVolumes opts [src]

  fun openBytesWith (opts : read_options) (v : Word8Vector.vector) : archive =
    openSource opts (ByteSource.fromBytes v)

  fun openBytes (v : Word8Vector.vector) : archive =
    openBytesWith defaultReadOptions v

  fun openFileWith (opts : read_options) (path : string) : archive =
    let
      val src = ByteSource.fromFile path
        handle ex => fail (IoError, NONE, NONE, exnMessage ex)
    in
      openSource opts src
      handle ex => (ByteSource.close src; raise ex)
    end

  fun openFile (path : string) : archive =
    openFileWith defaultReadOptions path

  fun openVolumeFiles (opts : read_options) (paths : string list) : archive =
    let
      val opened = ref ([] : ByteSource.source list)
      fun openAll [] = List.rev (!opened)
        | openAll (p :: ps) =
            let
              val s = ByteSource.fromFile p
                handle ex =>
                  (List.app ByteSource.close (!opened);
                   fail (IoError, NONE, NONE, exnMessage ex))
            in
              opened := s :: !opened;
              openAll ps
            end
      val srcs = openAll paths
    in
      openVolumes opts srcs
      handle ex => (List.app ByteSource.close srcs; raise ex)
    end

  fun pad2 (n : int) : string =
    if n < 10 then "0" ^ Int.toString n else Int.toString n

  (* ARJ volume extensions: .a01..a99, .b00..b99, .c00..c99, ... *)
  fun volumeExtFor (idx : int) : string =
    if idx <= 99 then "a" ^ pad2 idx
    else
      let
        val letterIdx = 1 + (idx - 100) div 100
        val num = (idx - 100) mod 100
        val ch = Char.chr (Char.ord #"a" + letterIdx)
      in
        String.str ch ^ pad2 num
      end

  fun discoverVolumePaths (firstPath : string) : string list =
    let
      val {base, ext} = OS.Path.splitBaseExt firstPath
      val isUpper =
        case ext of
          SOME e => String.size e > 0 andalso Char.isUpper (String.sub (e, 0))
        | NONE => false
      fun mkPath idx =
        let
          val e0 = volumeExtFor idx
          val e = if isUpper then String.map Char.toUpper e0 else e0
        in
          OS.Path.joinBaseExt {base = base, ext = SOME e}
        end
      fun loop (idx, acc) =
        if idx > 999 then List.rev acc
        else
          let val cand = mkPath idx
          in
            if OS.FileSys.access (cand, [OS.FileSys.A_READ]) then loop (idx + 1, cand :: acc)
            else List.rev acc
          end
    in
      if OS.FileSys.access (firstPath, [OS.FileSys.A_READ]) then loop (1, [firstPath])
      else [firstPath]
    end

  fun close (a : archive) : unit =
    Vector.app ByteSource.close (#sources a)

  fun withArchiveWith (opts : read_options) (path : string) (f : archive -> 'a) : 'a =
    let
      val a = openFileWith opts path
      val res = f a handle ex => (close a; raise ex)
      val () = close a
    in
      res
    end

  fun withArchive (path : string) (f : archive -> 'a) : 'a =
    withArchiveWith defaultReadOptions path f

  fun mainHeader (a : archive) : ArjFormat.main_header = hd (#mainHeaders a)
  fun volumeMainHeaders (a : archive) : ArjFormat.main_header list = #mainHeaders a
  fun archiveName (a : archive) : string = #archiveName (mainHeader a)
  fun comment (a : archive) : string = #comment (mainHeader a)
  fun prefixLength (a : archive) : IntInf.int = #prefixLen a
  fun prefixBytes (a : archive) : Word8Vector.vector =
    if IntInf.<= (#prefixLen a, IntInf.fromInt 0) then Word8Vector.fromList []
    else
      let
        val len =
          IntInf.toInt (#prefixLen a)
          handle Overflow => fail (OutputLimitExceeded, NONE, SOME (IntInf.fromInt 0), "ARJ SFX prefix exceeds host int")
      in
        ByteSource.readExact (Vector.sub (#sources a, 0), IntInf.fromInt 0, len)
      end
  fun protectionInfo (a : archive) : ArjProtect.info option = #protInfo a

  fun chapterCount (a : archive) : int =
    Int.max (#lastChapter (mainHeader a), List.length (#chaptersList a))

  fun chapters (a : archive) : chapter_info list = #chaptersList a
  fun entryCount (a : archive) : int = Vector.length (#entriesVec a)
  fun entries (a : archive) : entry list = Vector.foldr op:: [] (#entriesVec a)

  fun entriesInChapter (a : archive, chap : int) : entry list =
    List.filter (fn e : entry =>
      (#firstChapter e = 0 orelse #firstChapter e <= chap) andalso
      (#lastChapter e = 0 orelse chap <= #lastChapter e)) (entries a)

  fun entryAt (a : archive, i : int) : entry = Vector.sub (#entriesVec a, i)

  fun findAll (a : archive, name : string) : entry list =
    List.filter (fn e : entry => #name e = name) (entries a)

  fun find (a : archive, name : string) : entry option =
    case List.rev (findAll (a, name)) of
      [] => NONE
    | x :: _ => SOME x

  fun effectiveUtcTime (e : entry) : DateTime.instant =
    case #mtimeUtc e of
      SOME t => t
    | NONE =>
        (case #mtimeDos e of
           SOME p => DateTime.instantFromUtcPlain p
         | NONE => dosEpochInstant)

  (* ---- Reading & Streaming Entry Payloads ---- *)

  fun checkRatioAndSize (lims : limits, nm : string, compSz : IntInf.int, uncompSz : IntInf.int) : unit =
    let
      val () =
        case #maxEntryUncompressed lims of
          SOME m => if IntInf.> (uncompSz, m) then fail (OutputLimitExceeded, SOME nm, NONE, "ARJ entry exceeds maxEntryUncompressed") else ()
        | NONE => ()
      val () =
        case #maxCompressionRatio lims of
          SOME r =>
            if IntInf.>= (uncompSz, #ratioMinBytes lims) then
              let val denom = if IntInf.<= (compSz, IntInf.fromInt 0) then IntInf.fromInt 1 else compSz
              in
                if IntInf.> (uncompSz, IntInf.* (denom, IntInf.fromInt r)) then
                  fail (RatioLimitExceeded, SOME nm, NONE, "ARJ entry compression ratio exceeds maxCompressionRatio")
                else ()
              end
            else ()
        | NONE => ()
    in
      ()
    end

  fun stripCrBeforeLfChunk (pendingCr : bool ref, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    let
      val n = Word8VectorSlice.length sl
      val buf = ByteBuf.new (n + 1)
      fun loop i =
        if i >= n then ()
        else
          let val b = Word8VectorSlice.sub (sl, i)
          in
            if !pendingCr then
              if b = 0wx0A then
                (pendingCr := false; ByteBuf.pushByte (buf, b); loop (i + 1))
              else if b = 0wx0D then
                (ByteBuf.pushByte (buf, 0wx0D); loop (i + 1))
              else
                (pendingCr := false; ByteBuf.pushByte (buf, 0wx0D); ByteBuf.pushByte (buf, b); loop (i + 1))
            else if b = 0wx0D then
              (pendingCr := true; loop (i + 1))
            else
              (ByteBuf.pushByte (buf, b); loop (i + 1))
          end
    in
      loop 0;
      ByteBuf.toVector buf
    end

  fun streamEntryCore (a : archive, e : entry, pwOpt : string option,
                       normalizeText : bool, emit : Word8VectorSlice.slice -> unit) : unit =
    let
      val lims = #limits (#opts a)
      val nm = #name e
      val () = checkRatioAndSize (lims, nm, #compressedSize e, #uncompressedSize e)
      val fMetasOpt =
        if #index e >= 0 andalso #index e < Vector.length (#fragMetaVec a) then
          SOME (Vector.sub (#fragMetaVec a, #index e))
        else NONE
      fun metaForFrag (fi : int) : frag_meta =
        case fMetasOpt of
          SOME mv =>
            if fi >= 0 andalso fi < Vector.length mv then Vector.sub (mv, fi)
            else {method = #method e, garbled = #garbled (#flags e), encryption = #encryption e,
                  passwordModifier = #passwordModifier e, rawMtime = #rawMtime e, archiverVer = #archiverVer e}
        | NONE => {method = #method e, garbled = #garbled (#flags e), encryption = #encryption e,
                   passwordModifier = #passwordModifier e, rawMtime = #rawMtime e, archiverVer = #archiverVer e}

      val anyEnc =
        #garbled (#flags e) orelse
        (case fMetasOpt of
           SOME mv => Vector.exists (fn fm : frag_meta => #garbled fm) mv
         | NONE => false)
      val () =
        if anyEnc andalso not (#allowEncrypted lims) then
          fail (UnsupportedEncryption (ArjFormat.encryptionToCode (#encryption e)), SOME nm, NONE,
                "encrypted ARJ entries disallowed by limits")
        else ()
      val () =
        if anyEnc andalso not (Option.isSome pwOpt) then
          fail (PasswordRequired, SOME nm, NONE, "password required for encrypted ARJ entry: " ^ nm)
        else ()
      val pendingCr = ref false
      val doNorm = normalizeText andalso #fileType e = ArjFormat.Text

      val () =
        case #fileType e of
          ArjFormat.Directory => ()
        | ArjFormat.VolumeLabel => ()
        | ArjFormat.ChapterLabel => ()
        | ArjFormat.UnixSpecial => ()
        | _ =>
            let
              val entryOutTotal = ref (IntInf.fromInt 0)
              fun decodeFragment (fi : int, frag : fragment) : unit =
                let
                  val fm = metaForFrag fi
                  val fragMethod = #method fm
                  val isEnc = #garbled fm
                  val fragEnc = #encryption fm
                  val src = Vector.sub (#sources a, #volumeIndex frag)
                  val cSz = #compressedSize frag
                  val uSz = #uncompressedSize frag
                  val dOff = #dataOffset frag
                  val crcState = ref Crc32.init
                  val outCount = ref (IntInf.fromInt 0)
                  val maxEntry = #maxEntryUncompressed lims

                  fun onOutSlice sl =
                    let
                      val n = Word8VectorSlice.length sl
                      val next = IntInf.+ (!outCount, IntInf.fromInt n)
                      val nextTotal = IntInf.+ (!entryOutTotal, IntInf.fromInt n)
                      val () =
                        case maxEntry of
                          SOME m =>
                            if IntInf.> (nextTotal, m) then
                              fail (OutputLimitExceeded, SOME nm, SOME dOff, "output exceeds maxEntryUncompressed")
                            else ()
                        | NONE => ()
                      val () = outCount := next
                      val () = entryOutTotal := nextTotal
                      val () = crcState := Crc32.updateSlice (!crcState, sl)
                      val outSl =
                        if doNorm then
                          Word8VectorSlice.full (stripCrBeforeLfChunk (pendingCr, sl))
                        else sl
                    in
                      if Word8VectorSlice.length outSl > 0 then emit outSl else ()
                    end

                  val cipherOpt =
                    if not isEnc then NONE
                    else
                      SOME (ArjCrypto.initDecrypt {
                        mode = fragEnc,
                        password = Option.valOf pwOpt,
                        passwordModifier = #passwordModifier fm,
                        rawMtime = #rawMtime fm
                      } handle ArjCrypto.CryptoError {message, ...} =>
                          fail (UnsupportedEncryption (ArjFormat.encryptionToCode fragEnc), SOME nm, SOME dOff, message))

                  fun feedRawChunks (onPlain : Word8VectorSlice.slice -> unit) =
                    let
                      fun loop (off, rem) =
                        if IntInf.<= (rem, IntInf.fromInt 0) then ()
                        else
                          let
                            val take = if IntInf.< (rem, IntInf.fromInt 32768) then IntInf.toInt rem else 32768
                            val raw = ByteSource.readExact (src, off, take)
                            val plain =
                              case cipherOpt of
                                NONE => raw
                              | SOME st => ArjCrypto.transformSlice (st, Word8VectorSlice.full raw)
                          in
                            onPlain (Word8VectorSlice.full plain);
                            loop (IntInf.+ (off, IntInf.fromInt take), IntInf.- (rem, IntInf.fromInt take))
                          end
                    in
                      loop (dOff, cSz)
                    end

                  fun runArjLz (m : ArjLz.method) =
                    let
                      val winSz =
                        if #archiverVer fm = 51 then ArjLz.arjzWindowSize
                        else if #archiverVer fm >= 11 then ArjLz.extendedWindowSize
                        else ArjLz.defaultWindowSize
                      val inf = ArjLz.newInflater {
                        method = m,
                        expectedSize = uSz,
                        maxOutput = maxEntry,
                        windowSize = winSz,
                        strictDistances = #strictLzssDistances lims,
                        oldMethod4 = (#archiverVer fm = 1)
                      }
                      val () =
                        (feedRawChunks (fn sl => ignore (ArjLz.inflateInto (inf, sl, onOutSlice)));
                         ArjLz.finishInflate inf)
                        handle Deflate.CompressError {code, message, ...} =>
                          if code = "OUTPUT-LIMIT" then fail (OutputLimitExceeded, SOME nm, SOME dOff, message)
                          else if isEnc then fail (WrongPassword, SOME nm, SOME dOff, "wrong password or corrupt encrypted stream (" ^ code ^ ")")
                          else if code = "TRUNCATED" then fail (Truncated, SOME nm, SOME dOff, message)
                          else fail (CorruptHeader, SOME nm, SOME dOff, message)
                    in
                      ()
                    end

                  val () =
                    case fragMethod of
                      ArjFormat.Store =>
                        if cSz <> uSz then
                          fail (if isEnc then WrongPassword else SizeMismatch, SOME nm, SOME dOff,
                                "stored ARJ fragment compressedSize <> uncompressedSize")
                        else feedRawChunks onOutSlice
                    | ArjFormat.CompressedMost => runArjLz ArjLz.Method1
                    | ArjFormat.Compressed => runArjLz ArjLz.Method2
                    | ArjFormat.CompressedFaster => runArjLz ArjLz.Method3
                    | ArjFormat.CompressedFastest => runArjLz ArjLz.Method4
                    | ArjFormat.NoDataNoCrc => ()
                    | ArjFormat.NoData => ()
                    | ArjFormat.UnknownMethod code =>
                        fail (UnsupportedMethod code, SOME nm, SOME dOff,
                              "unsupported ARJ compression method " ^ Int.toString code)

                  val () =
                    case fragMethod of
                      ArjFormat.NoDataNoCrc => ()
                    | ArjFormat.NoData => ()
                    | _ =>
                        let
                          val gotCrc = Crc32.finish (!crcState)
                          val () =
                            if !outCount <> uSz then
                              fail (if isEnc then WrongPassword else SizeMismatch, SOME nm, SOME dOff,
                                    "decompressed size mismatch")
                            else ()
                          val () =
                            if gotCrc <> #crc32 frag then
                              fail (if isEnc then WrongPassword else ChecksumMismatch, SOME nm, SOME dOff,
                                    "CRC-32 mismatch")
                            else ()
                        in
                          ()
                        end
                in
                  ()
                end
              fun runFrags (_, []) = ()
                | runFrags (fi, f :: fs) = (decodeFragment (fi, f); runFrags (fi + 1, fs))
            in
              runFrags (0, #fragments e);
              if doNorm andalso !pendingCr then
                (pendingCr := false; emit (Word8VectorSlice.full (Word8Vector.fromList [0wx0D])))
              else ()
            end
    in
      ()
    end

  fun streamEntry (a : archive, e : entry, emit : Word8VectorSlice.slice -> unit) : unit =
    streamEntryCore (a, e, NONE, #normalizeTextMode (#opts a), emit)

  fun streamEntryWithPassword (a : archive, e : entry, pw : string, emit : Word8VectorSlice.slice -> unit) : unit =
    streamEntryCore (a, e, SOME pw, #normalizeTextMode (#opts a), emit)

  fun readEntryWithPassword (a : archive, e : entry, pw : string) : Word8Vector.vector =
    let
      val buf = ByteBuf.new (Int.min (65536, IntInf.toInt (IntInf.min (#uncompressedSize e, IntInf.fromInt 65536))))
      val () = streamEntryWithPassword (a, e, pw, fn sl => ByteBuf.pushSlice (buf, sl))
    in
      ByteBuf.toVector buf
    end

  fun readEntry (a : archive, e : entry) : Word8Vector.vector =
    let
      val buf = ByteBuf.new (Int.min (65536, IntInf.toInt (IntInf.min (#uncompressedSize e, IntInf.fromInt 65536))))
      val () = streamEntry (a, e, fn sl => ByteBuf.pushSlice (buf, sl))
    in
      ByteBuf.toVector buf
    end

  fun readEntryText (a : archive, e : entry) : string =
    let
      val buf = ByteBuf.new 256
      val () = streamEntryCore (a, e, NONE, true, fn sl => ByteBuf.pushSlice (buf, sl))
      val bytes = ByteBuf.toVector buf
    in
      Encoding.decodeBytesWith (Encoding.Utf8, #textErrorMode (#opts a), bytes)
      handle Encoding.EncodingError {message, ...} =>
        fail (CorruptHeader, SOME (#name e), NONE, "invalid UTF-8 text: " ^ message)
    end

  fun streamRawCompressed (a : archive, e : entry, emit : Word8VectorSlice.slice -> unit) : unit =
    case #fragments e of
      [frag] =>
        let
          val src = Vector.sub (#sources a, #volumeIndex frag)
          fun loop (off, rem) =
            if IntInf.<= (rem, IntInf.fromInt 0) then ()
            else
              let
                val take = if IntInf.< (rem, IntInf.fromInt 65536) then IntInf.toInt rem else 65536
                val chunk = ByteSource.readExact (src, off, take)
              in
                emit (Word8VectorSlice.full chunk);
                loop (IntInf.+ (off, IntInf.fromInt take), IntInf.- (rem, IntInf.fromInt take))
              end
        in
          loop (#dataOffset frag, #compressedSize frag)
        end
    | _ =>
        fail (CorruptMultiVolume, SOME (#name e), NONE,
              "readRawCompressed/streamRawCompressed requires a single-fragment entry")

  fun readRawCompressed (a : archive, e : entry) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 256
      val () = streamRawCompressed (a, e, fn sl => ByteBuf.pushSlice (buf, sl))
    in
      ByteBuf.toVector buf
    end

  (* ---- Validation & Pretty Listing ---- *)

  fun validate (a : archive) : validation_report =
    let
      val issues = ref ([] : validation_issue list)
      fun add (sev, kind, entryOpt, msg) =
        issues := {severity = sev, kind = kind, entry = entryOpt, message = msg} :: !issues
      val m0 = mainHeader a
      val lims = #limits (#opts a)
      val totalUncomp = ref (IntInf.fromInt 0)
      val seen = ref StringSet.empty
      val isChap = chapterCount a > 0

      val () =
        if #secured (#flags m0) then
          let
            val fSz = ByteSource.size (Vector.sub (#sources a, 0))
            val envEnd = IntInf.+ (#securityEnvelopePos m0, IntInf.fromInt (#securityEnvelopeLen m0))
          in
            if IntInf.> (envEnd, fSz) then
              add (SeverityError, SecurityEnvelopeError, NONE, "ARJ-SECURITY envelope extends past EOF")
            else ()
          end
        else ()

      val () = List.app (fn e : entry =>
        let val nm = #name e
        in
          (case ArchivePath.validateSafePath nm of
             ArchivePath.SafePath _ => ()
           | ArchivePath.UnsafePath iss =>
               add (SeverityWarning, UnsafePath iss, SOME nm, "unsafe archive member path: " ^ nm));
          (case #altName e of
             SOME alt =>
               (case ArchivePath.validateSafePath alt of
                  ArchivePath.SafePath _ => ()
                | ArchivePath.UnsafePath iss =>
                    add (SeverityWarning, UnsafePath iss, SOME alt, "unsafe dual-name alternate path: " ^ alt))
           | NONE => ());
          if not isChap andalso StringSet.member (!seen, nm) then
            add (SeverityWarning, DuplicateEntry, SOME nm, "duplicate entry name: " ^ nm)
          else seen := StringSet.add (!seen, nm);
          totalUncomp := IntInf.+ (!totalUncomp, #uncompressedSize e);
          (case #maxEntryUncompressed lims of
             SOME m => if IntInf.> (#uncompressedSize e, m) then add (SeverityError, OutputLimitExceeded, SOME nm, "entry exceeds maxEntryUncompressed") else ()
           | NONE => ());
          (case #maxCompressionRatio lims of
             SOME r =>
               if IntInf.>= (#uncompressedSize e, #ratioMinBytes lims) then
                 let val denom = if IntInf.<= (#compressedSize e, IntInf.fromInt 0) then IntInf.fromInt 1 else #compressedSize e
                 in
                   if IntInf.> (#uncompressedSize e, IntInf.* (denom, IntInf.fromInt r)) then
                     add (SeverityError, RatioLimitExceeded, SOME nm, "entry exceeds maxCompressionRatio")
                   else ()
                 end
               else ()
           | NONE => ());
          (if #garbled (#flags e) andalso not (#allowEncrypted lims) then
             add (SeverityError, UnsupportedEncryption (ArjFormat.encryptionToCode (#encryption e)), SOME nm,
                  "encrypted entry disallowed by limits")
           else ());
          (case #method e of
             ArjFormat.UnknownMethod c => add (SeverityWarning, UnsupportedMethod c, SOME nm, "unknown ARJ method " ^ Int.toString c)
           | _ => ())
        end) (entries a)

      val () =
        case #maxTotalUncompressed lims of
          SOME m => if IntInf.> (!totalUncomp, m) then add (SeverityError, OutputLimitExceeded, NONE, "total uncompressed size exceeds maxTotalUncompressed") else ()
        | NONE => ()

      val issList = List.rev (!issues)
      val ok = not (List.exists (fn i : validation_issue => #severity i = SeverityError) issList)
    in
      {valid = ok,
       hasProtection = Option.isSome (#protInfo a),
       hasSecurityEnvelope = #secured (#flags m0) orelse #oldSecured (#flags m0),
       volumeCount = Vector.length (#sources a),
       chapterCount = chapterCount a,
       issues = issList}
    end

  fun verifyAll (a : archive) : validation_issue list =
    let
      val issues = ref ([] : validation_issue list)
      fun checkOne (e : entry) =
        if #garbled (#flags e) then ()
        else
          (streamEntry (a, e, fn _ => ()))
          handle ArjError {kind, entry, message, ...} =>
            issues := {severity = SeverityError, kind = kind, entry = entry, message = message} :: !issues
    in
      List.app checkOne (entries a);
      List.rev (!issues)
    end

  fun toPretty (a : archive) : unit Pretty.doc =
    let
      val m = mainHeader a
      val hdr =
        "Archive: " ^ #archiveName m ^
        " (" ^ ArjFormat.hostOsName (#hostOs m) ^
        ", " ^ Int.toString (entryCount a) ^ " entries" ^
        (if Vector.length (#sources a) > 1 then ", " ^ Int.toString (Vector.length (#sources a)) ^ " volumes" else "") ^
        (if chapterCount a > 0 then ", " ^ Int.toString (chapterCount a) ^ " chapters" else "") ^
        (if Option.isSome (#protInfo a) then ", ARJ-PROTECT" else "") ^ ")"
      val colHdr = "  Original Compressed Method    Date/Time           Name"
      val sep = "---------- ---------- --------- ------------------- ----------------"
      fun fmtEntry (e : entry) =
        ArchivePretty.padLeft (10, ArchivePretty.fmtIntInf (#uncompressedSize e)) ^ " " ^
        ArchivePretty.padLeft (10, ArchivePretty.fmtIntInf (#compressedSize e)) ^ " " ^
        ArchivePretty.padRight (9, ArjFormat.methodName (#method e)) ^ " " ^
        ArchivePretty.fmtInstant (effectiveUtcTime e) ^ " " ^
        #name e ^
        (if #garbled (#flags e) then " [enc]" else "")
      val lines = hdr :: colHdr :: sep :: List.map fmtEntry (entries a)
    in
      ArchivePretty.renderTextLines lines
    end

  fun formatListing (a : archive) : string =
    ArchivePretty.render80 (toPretty a)

  (* ---- One-Shot Archive Creation & Multi-Volume Splitting ---- *)

  fun resolveEntryTime (opts : write_options, hdr : entry_header, isUnix : bool)
      : Word32.word * DateTime.plain option * DateTime.instant option =
    let
      val instOpt =
        if #reproducible opts then
          SOME (Option.getOpt (#fixedTime opts, dosEpochInstant))
        else
          case #mtime hdr of
            SOME t => SOME t
          | NONE =>
              (case #dosTime hdr of
                 SOME p => SOME (DateTime.instantFromUtcPlain p)
               | NONE => #fixedTime opts)
    in
      case instOpt of
        NONE =>
          if isUnix then
            (ArchiveTime.instantToUnixU32 dosEpochInstant, SOME ArchiveTime.dosEpoch, SOME dosEpochInstant)
          else
            (ArchiveTime.encodeDosPacked32 ArchiveTime.dosEpoch, SOME ArchiveTime.dosEpoch, NONE)
      | SOME inst =>
          if isUnix then
            (ArchiveTime.instantToUnixU32 inst, SOME (DateTime.instantToUtcPlain inst), SOME inst)
          else
            let val p = Option.getOpt (#dosTime hdr, DateTime.instantToUtcPlain inst)
            in (ArchiveTime.encodeDosPacked32 p, SOME p, SOME inst) end
    end

  fun compressOnePayload (m : ArjFormat.method, fallback : bool, plain : Word8Vector.vector)
      : ArjFormat.method * Word8Vector.vector =
    if Word8Vector.length plain = 0 then (ArjFormat.Store, plain)
    else
      let
        fun tryLz (lzM : ArjLz.method) =
          let val c = ArjLz.compress lzM plain
          in
            if fallback andalso Word8Vector.length c >= Word8Vector.length plain then
              (ArjFormat.Store, plain)
            else (m, c)
          end
      in
        case m of
          ArjFormat.Store => (ArjFormat.Store, plain)
        | ArjFormat.CompressedMost => tryLz ArjLz.Method1
        | ArjFormat.Compressed => tryLz ArjLz.Method2
        | ArjFormat.CompressedFaster => tryLz ArjLz.Method3
        | ArjFormat.CompressedFastest => tryLz ArjLz.Method4
        | ArjFormat.NoDataNoCrc => (ArjFormat.NoDataNoCrc, Word8Vector.fromList [])
        | ArjFormat.NoData => (ArjFormat.NoData, Word8Vector.fromList [])
        | ArjFormat.UnknownMethod code =>
            fail (UnsupportedMethod code, NONE, NONE, "cannot compress with unknown ARJ method " ^ Int.toString code)
      end

  fun buildMainHeader (opts : write_options, isVolume : bool, hasEnc : ArjFormat.encryption, lastChap : int)
      : ArjFormat.main_header =
    let
      val os = if #reproducible opts then ArjFormat.Unix else #hostOs opts
      val archVer = 11
      val isUnix = ArjFormat.usesUnixTimestamps {hostOs = os, archiverVer = archVer}
      val tInst = Option.getOpt (#fixedTime opts, dosEpochInstant)
      val rawT =
        if isUnix then ArchiveTime.instantToUnixU32 tInst
        else ArchiveTime.encodeDosPacked32 (DateTime.instantToUtcPlain tInst)
      val encScheme = if #ansiCodepage opts then Encoding.Windows1252 else #encoding opts
      val rawNm = Encoding.encodeString (encScheme, #archiveName opts) handle _ => Byte.stringToBytes (#archiveName opts)
      val rawCm = Encoding.encodeString (encScheme, #comment opts) handle _ => Byte.stringToBytes (#comment opts)
      val isGarb = hasEnc <> ArjFormat.NoEncryption
      val fl : ArjFormat.main_flags = {
        raw = 0w0,
        garbled = isGarb,
        oldSecured = false,
        ansiCodepage = #ansiCodepage opts,
        volume = isVolume,
        arjProtect = false,
        pathSym = true,
        backup = false,
        secured = false,
        dualName = false
      }
    in
      {firstHeaderSize = ArjFormat.extendedMainFirstHeaderSize,
       archiverVer = archVer,
       minVerToExtract = 1,
       hostOs = os,
       flags = fl,
       securityVer = 0,
       reserved = Option.getOpt (#passwordModifier opts, 0w0),
       rawCreatedTime = rawT,
       rawModifiedTime = rawT,
       createdDos = SOME (DateTime.instantToUtcPlain tInst),
       createdUtc = if isUnix then SOME tInst else NONE,
       modifiedDos = SOME (DateTime.instantToUtcPlain tInst),
       modifiedUtc = if isUnix then SOME tInst else NONE,
       archiveSize = IntInf.fromInt 0,
       securityEnvelopePos = IntInf.fromInt 0,
       filespecPos = ArchivePath.filespecPosition (#archiveName opts),
       securityEnvelopeLen = 0,
       encryption = hasEnc,
       lastChapter = lastChap,
       protectionFactor = 0,
       flags2 = if Word8Vector.length (#prefix opts) > 0 then 0w1 else 0w0,
       rawExtraData = Word8Vector.fromList [],
       archiveName = #archiveName opts,
       rawArchiveName = rawNm,
       comment = #comment opts,
       rawComment = rawCm,
       headerCrc32 = 0w0,
       extendedHeaders = []}
    end

  fun effectiveEncryption (opts : write_options, specs : entry_spec list) : ArjFormat.encryption =
    case #encryption opts of
      SOME (enc, _) => enc
    | NONE =>
        let
          fun findEnc [] = ArjFormat.NoEncryption
            | findEnc (sp :: rest) =
                case #encryption (#header sp) of
                  SOME (enc, _) => enc
                | NONE => findEnc rest
        in
          findEnc specs
        end

  fun buildLocalHeader (opts : write_options, hdr : entry_header, methodUsed : ArjFormat.method,
                        compSz : IntInf.int, origSz : IntInf.int, crc : Word32.word,
                        extFilePos : IntInf.int, contPrev : bool, contNext : bool,
                        isGarb : bool, pwMod : Word8.word) : ArjFormat.local_header =
    let
      val os = if #reproducible opts then ArjFormat.Unix else #hostOs opts
      val archVer = 11
      val isUnix = ArjFormat.usesUnixTimestamps {hostOs = os, archiverVer = archVer}
      val (rawMt, mDos, mUtc) = resolveEntryTime (opts, hdr, isUnix)
      val normName = ArchivePath.normalizeSeparators (#name hdr)
      val encScheme = if #ansiCodepage opts then Encoding.Windows1252 else #encoding opts
      val rawNm = Encoding.encodeString (encScheme, normName) handle _ => Byte.stringToBytes normName
      val rawCm = Encoding.encodeString (encScheme, #comment hdr) handle _ => Byte.stringToBytes (#comment hdr)
      val defaultMode : Word32.word =
        case #fileType hdr of
          ArjFormat.Directory => if isUnix then 0wx41ED else 0wx10
        | ArjFormat.UnixSpecial => 0wxA1FF
        | _ => if isUnix then 0wx81A4 else 0wx20
      val fMode =
        if #reproducible opts then defaultMode
        else Option.getOpt (#fileMode hdr, defaultMode)
      val minVer =
        case #fileType hdr of
          ArjFormat.UnixSpecial => 11
        | ArjFormat.Directory => 3
        | _ => 1
      val firstSz =
        if #emitR9Timestamps opts andalso not (#reproducible opts) then ArjFormat.r9LocalFirstHeaderSize
        else if contPrev orelse IntInf.> (extFilePos, IntInf.fromInt 0) then 34
        else ArjFormat.minFirstHeaderSize
      val fl : ArjFormat.local_flags = {
        raw = 0w0,
        garbled = isGarb,
        volume = contNext,
        extFile = contPrev,
        pathSym = true,
        backup = false,
        dualName = false
      }
    in
      {firstHeaderSize = firstSz,
       archiverVer = archVer,
       minVerToExtract = minVer,
       hostOs = os,
       flags = fl,
       method = methodUsed,
       fileType = #fileType hdr,
       passwordModifier = pwMod,
       rawMtime = rawMt,
       mtimeDos = mDos,
       mtimeUtc = mUtc,
       atimeDos = Option.map DateTime.instantToUtcPlain (#atime hdr),
       atimeUtc = #atime hdr,
       ctimeDos = Option.map DateTime.instantToUtcPlain (#ctime hdr),
       ctimeUtc = #ctime hdr,
       compressedSize = compSz,
       uncompressedSize = origSz,
       crc32 = crc,
       filespecPos = ArchivePath.filespecPosition normName,
       fileMode = fMode,
       firstChapter = #firstChapter hdr,
       lastChapter = #lastChapter hdr,
       extFilePos = extFilePos,
       origSizeFull = NONE,
       rawExtraData = Word8Vector.fromList [],
       name = normName,
       rawName = rawNm,
       altName = NONE,
       comment = #comment hdr,
       rawComment = rawCm,
       headerCrc32 = 0w0,
       extendedHeaders = #extendedHeaders hdr}
    end

  fun encodeMainChecked (hdr, enc) =
    ArjFormat.encodeMainHeader {header = hdr, encoding = enc}
    handle Fail msg => fail (HeaderLimitExceeded, NONE, NONE, msg)

  fun encodeLocalChecked (hdr, enc, nm) =
    ArjFormat.encodeLocalHeader {header = hdr, encoding = enc}
    handle Fail msg => fail (HeaderLimitExceeded, SOME nm, NONE, msg)

  fun createBytes (opts : write_options) (specs0 : entry_spec list) : Word8Vector.vector =
    let
      val specs =
        if #sortEntries opts orelse #reproducible opts then
          ListSort.sort (fn (a : entry_spec, b : entry_spec) => String.compare (#name (#header a), #name (#header b))) specs0
        else specs0
      val encScheme = if #ansiCodepage opts then Encoding.Windows1252 else #encoding opts
      val mainEnc = effectiveEncryption (opts, specs)
      val maxChap =
        List.foldl (fn (sp : entry_spec, m) => Int.max (m, #lastChapter (#header sp))) 0 specs
      val mHdr = buildMainHeader (opts, false, mainEnc, maxChap)
      val out = ByteBuf.new 1024
      val () = if Word8Vector.length (#prefix opts) > 0 then ByteBuf.pushBytes (out, #prefix opts) else ()
      val () = ByteBuf.pushBytes (out, encodeMainChecked (mHdr, encScheme))

      fun emitSpec (sp : entry_spec) =
        let
          val hdr = #header sp
          val plain = #data sp
          val reqM = Option.getOpt (#method hdr, #defaultMethod opts)
          val isSpecial =
            case #fileType hdr of
              ArjFormat.Directory => true
            | ArjFormat.VolumeLabel => true
            | ArjFormat.ChapterLabel => true
            | ArjFormat.UnixSpecial => true
            | _ => false
          val (mUsed, comp0) =
            if isSpecial then (ArjFormat.Store, Word8Vector.fromList [])
            else compressOnePayload (reqM, #fallbackToStore opts, plain)
          val origSz = if isSpecial then IntInf.fromInt 0 else IntInf.fromInt (Word8Vector.length plain)
          val crc = if isSpecial orelse mUsed = ArjFormat.NoDataNoCrc then 0w0 else Crc32.compute plain
          val encOpt =
            case #encryption hdr of
              SOME x => SOME x
            | NONE => #encryption opts
          val isUnix = ArjFormat.usesUnixTimestamps {
            hostOs = if #reproducible opts then ArjFormat.Unix else #hostOs opts,
            archiverVer = 11
          }
          val (rawMt, _, _) = resolveEntryTime (opts, hdr, isUnix)
          val pwMod =
            case #passwordModifier hdr of
              SOME b => b
            | NONE =>
                (case #passwordModifier opts of
                   SOME b => b
                 | NONE => Word8.fromInt (Word32.toInt (Word32.andb (rawMt, 0wxFF))))
          val (isGarb, wirePayload) =
            case encOpt of
              NONE => (false, comp0)
            | SOME (ArjFormat.NoEncryption, _) => (false, comp0)
            | SOME (encMode, pw) =>
                if isSpecial orelse Word8Vector.length comp0 = 0 then (false, comp0)
                else
                  let
                    val ct = ArjCrypto.encryptBytes {
                      mode = encMode,
                      password = pw,
                      passwordModifier = pwMod,
                      rawMtime = rawMt
                    } comp0
                    handle ArjCrypto.CryptoError {message, ...} =>
                      fail (UnsupportedEncryption (ArjFormat.encryptionToCode encMode), SOME (#name hdr), NONE, message)
                  in
                    (true, ct)
                  end
          val lh = buildLocalHeader (opts, hdr, mUsed, IntInf.fromInt (Word8Vector.length wirePayload),
                                     origSz, crc, IntInf.fromInt 0, false, false, isGarb, pwMod)
        in
          ByteBuf.pushBytes (out, encodeLocalChecked (lh, encScheme, #name hdr));
          ByteBuf.pushBytes (out, wirePayload)
        end

      val () = List.app emitSpec specs
      val () = ByteBuf.pushBytes (out, ArjFormat.endOfArchiveMarker)
      val rawArchive = ByteBuf.toVector out
    in
      case #protectionFactor opts of
        NONE => rawArchive
      | SOME f =>
          (ArjProtect.attachBytes {archiveBytes = rawArchive, factor = f})
          handle ArjProtect.ProtectError msg => fail (ProtectErrorKind, NONE, NONE, msg)
    end

  fun createFile (opts : write_options) (path : string) (specs : entry_spec list) : unit =
    let
      val bytes = createBytes opts specs
    in
      FileIo.writeBytesAtomic (path, bytes)
      handle ex => fail (IoError, NONE, NONE, exnMessage ex)
    end

  fun createVolumes (opts : write_options) {maxVolumeBytes : IntInf.int, specs : entry_spec list}
      : Word8Vector.vector list =
    let
      val () =
        if IntInf.< (maxVolumeBytes, IntInf.fromInt 10000) then
          fail (CorruptMultiVolume, NONE, NONE, "maxVolumeBytes must be >= 10000")
        else ()
      val cap = IntInf.toInt (IntInf.min (maxVolumeBytes, IntInf.fromInt (1024 * 1024 * 1024)))
      val ordered =
        if #sortEntries opts orelse #reproducible opts then
          ListSort.sort (fn (a : entry_spec, b : entry_spec) => String.compare (#name (#header a), #name (#header b))) specs
        else specs
      val encScheme = if #ansiCodepage opts then Encoding.Windows1252 else #encoding opts
      val mainEnc = effectiveEncryption (opts, ordered)
      val maxChap =
        List.foldl (fn (sp : entry_spec, m) => Int.max (m, #lastChapter (#header sp))) 0 ordered

      val finishedVols = ref ([] : Word8Vector.vector list)
      val curBuf = ref (ByteBuf.new (Int.min (cap, 65536)))
      val curHasEntries = ref false

      fun startNewVolume (isFirst : bool) =
        let
          val b = ByteBuf.new (Int.min (cap, 65536))
          val () = if isFirst andalso Word8Vector.length (#prefix opts) > 0 then ByteBuf.pushBytes (b, #prefix opts) else ()
          val mHdr = buildMainHeader (opts, true, mainEnc, maxChap)
          val () = ByteBuf.pushBytes (b, encodeMainChecked (mHdr, encScheme))
        in
          curBuf := b;
          curHasEntries := false
        end

      fun closeCurrentVolume (isLast : bool) =
        let
          val b = !curBuf
          val () = ByteBuf.pushBytes (b, ArjFormat.endOfArchiveMarker)
          val v0 = ByteBuf.toVector b
          val v =
            if isLast then
              (* Clear VOLUME_FLAG (0x04) on the final volume's main header and recompute header CRC *)
              let
                val pOff = if null (!finishedVols) then Word8Vector.length (#prefix opts) else 0
                val bSz = Binary.getU16LE (v0, pOff + 2)
                val arr = Word8Array.tabulate (Word8Vector.length v0, fn i => Word8Vector.sub (v0, i))
                val fl = Word8Array.sub (arr, pOff + 8)
                val () = Word8Array.update (arr, pOff + 8, Word8.andb (fl, 0wxFB))
                val crc = Crc32.finish (Crc32.updateArraySlice (Crc32.init, Word8ArraySlice.slice (arr, pOff + 4, SOME bSz)))
                val () = Word8Array.update (arr, pOff + 4 + bSz, Word8.fromInt (Word32.toInt (Word32.andb (crc, 0wxFF))))
                val () = Word8Array.update (arr, pOff + 5 + bSz, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (crc, 0w8), 0wxFF))))
                val () = Word8Array.update (arr, pOff + 6 + bSz, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (crc, 0w16), 0wxFF))))
                val () = Word8Array.update (arr, pOff + 7 + bSz, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (crc, 0w24), 0wxFF))))
              in
                Word8Array.vector arr
              end
            else v0
        in
          finishedVols := v :: !finishedVols
        end

      val () = startNewVolume true

      fun emitSpec (sp : entry_spec) =
        let
          val hdr = #header sp
          val plain = #data sp
          val totalLen = Word8Vector.length plain
          val reqM = Option.getOpt (#method hdr, #defaultMethod opts)
          val isSpecial =
            case #fileType hdr of
              ArjFormat.Directory => true
            | ArjFormat.VolumeLabel => true
            | ArjFormat.ChapterLabel => true
            | ArjFormat.UnixSpecial => true
            | _ => false
          val encOpt = case #encryption hdr of SOME x => SOME x | NONE => #encryption opts
          val isUnix = ArjFormat.usesUnixTimestamps {
            hostOs = if #reproducible opts then ArjFormat.Unix else #hostOs opts,
            archiverVer = 11
          }
          val (rawMt, _, _) = resolveEntryTime (opts, hdr, isUnix)
          val pwMod =
            case #passwordModifier hdr of
              SOME b => b
            | NONE => Option.getOpt (#passwordModifier opts, Word8.fromInt (Word32.toInt (Word32.andb (rawMt, 0wxFF))))

          fun emitPiece (off : int) =
            let
              val rem = totalLen - off
              val contPrev = off > 0
              (* Reserve header + 4-byte EOA *)
              val probeHdr = buildLocalHeader (opts, hdr, reqM, IntInf.fromInt 0, IntInf.fromInt rem,
                                               0w0, IntInf.fromInt off, contPrev, false, Option.isSome encOpt, pwMod)
              val hdrLen = Word8Vector.length (encodeLocalChecked (probeHdr, encScheme, #name hdr))
              val spaceLeft = cap - ByteBuf.length (!curBuf) - 4 - hdrLen
            in
              if spaceLeft < (if isSpecial orelse rem = 0 then 0 else 512) andalso !curHasEntries then
                (closeCurrentVolume false; startNewVolume false; emitPiece off)
              else if isSpecial orelse rem = 0 then
                let
                  val lh = buildLocalHeader (opts, hdr, ArjFormat.Store, IntInf.fromInt 0, IntInf.fromInt 0,
                                             0w0, IntInf.fromInt off, contPrev, false, false, pwMod)
                in
                  ByteBuf.pushBytes (!curBuf, encodeLocalChecked (lh, encScheme, #name hdr));
                  curHasEntries := true
                end
              else
                let
                  (* Binary/iterative slice sizing so compressed fragment fits strictly within spaceLeft;
                     encrypt only once after sizing since stream encryption is length-preserving. *)
                  val maxSpace = Int.max (512, spaceLeft)
                  fun packComp take =
                    let
                      val piece = Word8VectorSlice.vector (Word8VectorSlice.slice (plain, off, SOME take))
                      val (mU, comp0) = compressOnePayload (reqM, #fallbackToStore opts, piece)
                    in
                      (piece, mU, comp0)
                    end
                  fun fit take =
                    let val res as (_, _, comp0) = packComp take
                    in
                      if Word8Vector.length comp0 <= maxSpace orelse take <= 128 then (take, res)
                      else
                        let val nextTake = Int.max (128, (take * maxSpace) div (Word8Vector.length comp0 + 64))
                        in fit (if nextTake >= take then take div 2 else nextTake) end
                    end
                  val initialTake = Int.min (rem, Int.max (maxSpace, 1024))
                  val (taken, (piece, mU, comp0)) = fit initialTake
                  val crc = Crc32.compute piece
                  val (isG, wire) =
                    case encOpt of
                      NONE => (false, comp0)
                    | SOME (ArjFormat.NoEncryption, _) => (false, comp0)
                    | SOME (encMode, pw) =>
                        (true,
                         ArjCrypto.encryptBytes {mode = encMode, password = pw, passwordModifier = pwMod, rawMtime = rawMt} comp0
                         handle ArjCrypto.CryptoError {message, ...} =>
                           fail (UnsupportedEncryption (ArjFormat.encryptionToCode encMode), SOME (#name hdr), NONE, message))
                  val contNext = off + taken < totalLen
                  val lh = buildLocalHeader (opts, hdr, mU, IntInf.fromInt (Word8Vector.length wire),
                                             IntInf.fromInt taken, crc, IntInf.fromInt off, contPrev, contNext, isG, pwMod)
                in
                  ByteBuf.pushBytes (!curBuf, encodeLocalChecked (lh, encScheme, #name hdr));
                  ByteBuf.pushBytes (!curBuf, wire);
                  curHasEntries := true;
                  if contNext then
                    (closeCurrentVolume false; startNewVolume false; emitPiece (off + taken))
                  else ()
                end
            end
        in
          emitPiece 0
        end

      val () = List.app emitSpec ordered
      val () = closeCurrentVolume true
    in
      List.rev (!finishedVols)
    end
end
