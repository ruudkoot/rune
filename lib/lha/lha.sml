(* Safe-by-default random-access LHA / LHarc / LArc / PMarc archive reader,
   validator, inspector, and one-shot creator (docs/plans/lib/lha.md, M5).

   Implements: LHA *)
structure Lha :> LHA =
struct
  datatype error_kind =
      NotAnLha
    | Truncated
    | CorruptHeader
    | CorruptExtendedHeader
    | DuplicateEntry
    | UnsafePath of ArchivePath.path_issue
    | OutputLimitExceeded
    | RatioLimitExceeded
    | EntryLimitExceeded
    | HeaderLimitExceeded
    | ChecksumMismatch
    | SizeMismatch
    | UnsupportedMethod of string
    | IoError

  exception LhaError of {
    kind : error_kind,
    entry : string option,
    offset : IntInf.int option,
    message : string
  }

  fun fail (kind, entry, offset, msg) =
    raise LhaError {kind = kind, entry = entry, offset = offset, message = msg}

  type limits = {
    maxEntries : int option,
    maxEntryUncompressed : IntInf.int option,
    maxTotalUncompressed : IntInf.int option,
    maxCompressionRatio : int option,
    ratioMinBytes : IntInf.int,
    maxHeaderBytes : int,
    maxExtendedHeaders : int,
    maxScanBytes : IntInf.int,
    allowPrefixBytes : bool,
    allowTrailingBytes : bool,
    allowDuplicateNames : bool
  }

  val defaultLimits : limits = {
    maxEntries = SOME 65536,
    maxEntryUncompressed = SOME ArchiveLimits.twoFiftySixMiB,
    maxTotalUncompressed = SOME ArchiveLimits.oneGiB,
    maxCompressionRatio = SOME 1000,
    ratioMinBytes = ArchiveLimits.oneMiB,
    maxHeaderBytes = 65536,
    maxExtendedHeaders = 64,
    maxScanBytes = ArchiveLimits.oneMiB,
    allowPrefixBytes = true,
    allowTrailingBytes = true,
    allowDuplicateNames = true
  }

  val strictLimits : limits = {
    maxEntries = SOME 65536,
    maxEntryUncompressed = SOME ArchiveLimits.twoFiftySixMiB,
    maxTotalUncompressed = SOME ArchiveLimits.oneGiB,
    maxCompressionRatio = SOME 1000,
    ratioMinBytes = ArchiveLimits.oneMiB,
    maxHeaderBytes = 65536,
    maxExtendedHeaders = 64,
    maxScanBytes = IntInf.fromInt 0,
    allowPrefixBytes = false,
    allowTrailingBytes = false,
    allowDuplicateNames = false
  }

  val lenientLimits : limits = {
    maxEntries = SOME 262144,
    maxEntryUncompressed = SOME (IntInf.* (IntInf.fromInt 512, ArchiveLimits.oneMiB)),
    maxTotalUncompressed = SOME (IntInf.* (IntInf.fromInt 2, ArchiveLimits.oneGiB)),
    maxCompressionRatio = SOME 10000,
    ratioMinBytes = ArchiveLimits.oneMiB,
    maxHeaderBytes = 1024 * 1024,
    maxExtendedHeaders = 128,
    maxScanBytes = ArchiveLimits.sixteenMiB,
    allowPrefixBytes = true,
    allowTrailingBytes = true,
    allowDuplicateNames = true
  }

  type read_options = {
    limits : limits,
    defaultEncoding : Encoding.scheme,
    encodingOverride : Encoding.scheme option,
    textErrorMode : Encoding.error_mode,
    normalizeDosCase : bool
  }

  val defaultReadOptions : read_options = {
    limits = defaultLimits,
    defaultEncoding = Encoding.ShiftJis,
    encodingOverride = NONE,
    textErrorMode = Encoding.Strict,
    normalizeDosCase = false
  }

  type entry = {
    index : int,
    headerOffset : IntInf.int,
    dataOffset : IntInf.int,
    header : LhaFormat.header,
    name : string,
    kind : LhaFormat.entry_kind,
    method : LhaFormat.method,
    level : LhaFormat.header_level,
    hostOs : LhaFormat.host_os,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    crc16 : Word32.word,
    mtimeDos : DateTime.plain option,
    mtimeUtc : DateTime.instant option,
    atimeUtc : DateTime.instant option,
    ctimeUtc : DateTime.instant option,
    unixMode : Word32.word option,
    uid : int option,
    gid : int option,
    userName : string option,
    groupName : string option,
    comment : string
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
    issues : validation_issue list
  }

  type write_options = {
    headerLevel : LhaFormat.header_level,
    defaultMethod : LhaFormat.method,
    fallbackToStore : bool,
    hostOs : LhaFormat.host_os,
    encoding : Encoding.scheme,
    emitCodepage : bool,
    emitWindowsTimestamps : bool,
    emit64BitSizes : bool,
    prefix : Word8Vector.vector,
    reproducible : bool,
    fixedTime : DateTime.instant option,
    sortEntries : bool,
    maxStreamBufferBytes : int
  }

  val dosEpochInstant : DateTime.instant =
    DateTime.instantFromUtcPlain ArchiveTime.dosEpoch

  val defaultWriteOptions : write_options = {
    headerLevel = LhaFormat.Level2,
    defaultMethod = LhaFormat.Lh5,
    fallbackToStore = true,
    hostOs = LhaFormat.Unix,
    encoding = Encoding.Utf8,
    emitCodepage = false,
    emitWindowsTimestamps = false,
    emit64BitSizes = false,
    prefix = Word8Vector.fromList [],
    reproducible = false,
    fixedTime = NONE,
    sortEntries = false,
    maxStreamBufferBytes = 64 * 1024 * 1024
  }

  val reproducibleWriteOptions : write_options = {
    headerLevel = LhaFormat.Level2,
    defaultMethod = LhaFormat.Lh5,
    fallbackToStore = true,
    hostOs = LhaFormat.Unix,
    encoding = Encoding.Utf8,
    emitCodepage = false,
    emitWindowsTimestamps = false,
    emit64BitSizes = false,
    prefix = Word8Vector.fromList [],
    reproducible = true,
    fixedTime = SOME dosEpochInstant,
    sortEntries = true,
    maxStreamBufferBytes = 64 * 1024 * 1024
  }

  type entry_header = {
    name : string,
    kind : LhaFormat.entry_kind,
    method : LhaFormat.method option,
    level : LhaFormat.header_level option,
    mtime : DateTime.instant option,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    dosTime : DateTime.plain option,
    unixMode : Word32.word option,
    dosAttrs : Word8.word option,
    uid : int option,
    gid : int option,
    userName : string option,
    groupName : string option,
    comment : string,
    extraHeaders : LhaFormat.ext_header list
  }

  fun makeEntryHeader (name : string) : entry_header = {
    name = name,
    kind = LhaFormat.File,
    method = NONE,
    level = NONE,
    mtime = NONE,
    atime = NONE,
    ctime = NONE,
    dosTime = NONE,
    unixMode = NONE,
    dosAttrs = NONE,
    uid = NONE,
    gid = NONE,
    userName = NONE,
    groupName = NONE,
    comment = "",
    extraHeaders = []
  }

  type entry_spec = {
    header : entry_header,
    data : Word8Vector.vector
  }

  type archive = {
    source : ByteSource.source,
    opts : read_options,
    prefixLen : IntInf.int,
    eoaOffset : IntInf.int,
    trailingBytes : IntInf.int,
    entriesVec : entry vector
  }

  (* ---- Reading a Single Raw LHA Header Block From ByteSource.source ---- *)

  fun readOneRawHeader (src : ByteSource.source, off : IntInf.int, lims : limits)
      : Word8Vector.vector * IntInf.int =
    let
      val fSize = ByteSource.size src
      val maxH = #maxHeaderBytes lims
      val maxExt = #maxExtendedHeaders lims
      val () =
        if IntInf.+ (off, IntInf.fromInt 22) > fSize then
          fail (Truncated, NONE, SOME off, "truncated LHA header (< 22 bytes)")
        else ()
      val lead22 = ByteSource.readExact (src, off, 22)
      val lvl = Word8.toInt (Word8Vector.sub (lead22, 20))
    in
      case lvl of
        0 =>
          let
            val hLen = Word8.toInt (Word8Vector.sub (lead22, 0))
            val totalLen = hLen + 2
            val () = if hLen < 22 then fail (CorruptHeader, NONE, SOME off, "Level 0 header_len < 22") else ()
            val () = if totalLen > maxH then fail (HeaderLimitExceeded, NONE, SOME off, "header exceeds maxHeaderBytes") else ()
            val () = if IntInf.+ (off, IntInf.fromInt totalLen) > fSize then fail (Truncated, NONE, SOME off, "truncated Level 0 header") else ()
          in
            (ByteSource.readExact (src, off, totalLen), IntInf.+ (off, IntInf.fromInt totalLen))
          end
      | 1 =>
          let
            val hLen = Word8.toInt (Word8Vector.sub (lead22, 0))
            val baseLen = hLen + 2
            val () = if hLen < 25 then fail (CorruptHeader, NONE, SOME off, "Level 1 header_len < 25") else ()
            val () = if baseLen > maxH then fail (HeaderLimitExceeded, NONE, SOME off, "header exceeds maxHeaderBytes") else ()
            val () = if IntInf.+ (off, IntInf.fromInt baseLen) > fSize then fail (Truncated, NONE, SOME off, "truncated Level 1 base header") else ()
            val base = ByteSource.readExact (src, off, baseLen)
            val acc = ByteBuf.new (baseLen + 64)
            val () = ByteBuf.pushBytes (acc, base)
            val skipLeft = ref (Word32.toLargeInt (Binary.getU32LE (base, 7)))
            fun readExts (curOff, nextLen, cnt) =
              if nextLen = 0 then (ByteBuf.toVector acc, curOff)
              else if cnt >= maxExt then
                fail (HeaderLimitExceeded, NONE, SOME curOff, "Level 1 extended header count exceeds maxExtendedHeaders")
              else if nextLen < 3 then
                fail (CorruptExtendedHeader, NONE, SOME curOff, "Level 1 extended header length < 3")
              else if IntInf.> (IntInf.fromInt nextLen, !skipLeft) then
                fail (CorruptHeader, NONE, SOME curOff, "Level 1 extended header length exceeds skip_size")
              else if ByteBuf.length acc + nextLen > maxH then
                fail (HeaderLimitExceeded, NONE, SOME curOff, "Level 1 header exceeds maxHeaderBytes")
              else if IntInf.+ (curOff, IntInf.fromInt nextLen) > fSize then
                fail (Truncated, NONE, SOME curOff, "truncated Level 1 extended header")
              else
                let
                  val chunk = ByteSource.readExact (src, curOff, nextLen)
                  val () = ByteBuf.pushBytes (acc, chunk)
                  val () = skipLeft := IntInf.- (!skipLeft, IntInf.fromInt nextLen)
                  val nxt = Binary.getU16LE (chunk, nextLen - 2)
                in
                  readExts (IntInf.+ (curOff, IntInf.fromInt nextLen), nxt, cnt + 1)
                end
            val firstExt = Binary.getU16LE (base, baseLen - 2)
          in
            readExts (IntInf.+ (off, IntInf.fromInt baseLen), firstExt, 0)
          end
      | 2 =>
          let
            val hLen0 = Binary.getU16LE (lead22, 0)
            val () = if hLen0 < 26 then fail (CorruptHeader, NONE, SOME off, "Level 2 header_len < 26") else ()
            val () = if hLen0 > maxH then fail (HeaderLimitExceeded, NONE, SOME off, "Level 2 header exceeds maxHeaderBytes") else ()
            val () = if IntInf.+ (off, IntInf.fromInt hLen0) > fSize then fail (Truncated, NONE, SOME off, "truncated Level 2 header") else ()
            val raw0 = ByteSource.readExact (src, off, hLen0)
            val isOsk = Word8Vector.sub (raw0, 23) = 0wx4B
            (* Walk extended headers; detect OS-9/68k off-by-2 only when the chain ends at hLen0 without 0x0000 *)
            fun walkExts (pos, cnt) : bool =
              if pos > hLen0 - 2 then
                fail (CorruptExtendedHeader, NONE, SOME off, "Level 2 unterminated extended header chain")
              else
                let val el = Binary.getU16LE (raw0, pos)
                in
                  if el = 0 then false
                  else if cnt >= maxExt then fail (HeaderLimitExceeded, NONE, SOME off, "Level 2 extended header count exceeds limit")
                  else if el < 3 orelse el > hLen0 - pos then
                    fail (CorruptExtendedHeader, NONE, SOME off, "Level 2 corrupt extended header")
                  else if pos + el = hLen0 andalso isOsk then true
                  else if pos + el > hLen0 - 2 then
                    fail (CorruptExtendedHeader, NONE, SOME off, "Level 2 extended header exceeds header length")
                  else walkExts (pos + el, cnt + 1)
                end
            val needsOsk2 = walkExts (24, 0)
          in
            if needsOsk2 then
              let
                val hLen = hLen0 + 2
                val () = if hLen > maxH then fail (HeaderLimitExceeded, NONE, SOME off, "Level 2 header exceeds maxHeaderBytes") else ()
                val () = if IntInf.+ (off, IntInf.fromInt hLen) > fSize then fail (Truncated, NONE, SOME off, "truncated OS-9/68k Level 2 header") else ()
                val extra2 = ByteSource.readExact (src, IntInf.+ (off, IntInf.fromInt hLen0), 2)
                val () = if Binary.getU16LE (extra2, 0) <> 0 then fail (CorruptExtendedHeader, NONE, SOME off, "OS-9/68k Level 2 missing 0x0000 terminator") else ()
              in
                (Word8Vector.concat [raw0, extra2], IntInf.+ (off, IntInf.fromInt hLen))
              end
            else (raw0, IntInf.+ (off, IntInf.fromInt hLen0))
          end
      | 3 =>
          let
            val wordSz = Binary.getU16LE (lead22, 0)
            val () = if wordSz <> 4 then fail (CorruptHeader, NONE, SOME off, "Level 3 word size <> 4") else ()
            val () = if IntInf.+ (off, IntInf.fromInt 32) > fSize then fail (Truncated, NONE, SOME off, "truncated Level 3 base header") else ()
            val base32 = ByteSource.readExact (src, off, 32)
            val hLenInf = Word32.toLargeInt (Binary.getU32LE (base32, 24))
            val () =
              if IntInf.< (hLenInf, IntInf.fromInt 32) then
                fail (CorruptHeader, NONE, SOME off, "Level 3 header_len < 32")
              else if IntInf.> (hLenInf, IntInf.fromInt maxH) then
                fail (HeaderLimitExceeded, NONE, SOME off, "Level 3 header_len exceeds maxHeaderBytes")
              else if IntInf.+ (off, hLenInf) > fSize then
                fail (Truncated, NONE, SOME off, "truncated Level 3 header")
              else ()
            val hLen = IntInf.toInt hLenInf
            val raw = ByteSource.readExact (src, off, hLen)
            fun countExts (pos, cnt) =
              if pos > hLen - 4 then
                fail (CorruptExtendedHeader, NONE, SOME off, "Level 3 unterminated extended header chain")
              else
                let val elInf = Word32.toLargeInt (Binary.getU32LE (raw, pos))
                in
                  if elInf = IntInf.fromInt 0 then ()
                  else if cnt >= maxExt then fail (HeaderLimitExceeded, NONE, SOME off, "Level 3 extended header count exceeds limit")
                  else if IntInf.< (elInf, IntInf.fromInt 5) orelse IntInf.> (elInf, IntInf.fromInt (hLen - pos - 4)) then
                    fail (CorruptExtendedHeader, NONE, SOME off, "Level 3 corrupt extended header")
                  else countExts (pos + IntInf.toInt elInf, cnt + 1)
                end
            val () = countExts (28, 0)
          in
            (raw, IntInf.+ (off, IntInf.fromInt hLen))
          end
      | _ => fail (CorruptHeader, NONE, SOME off, "unsupported LHA header level " ^ Int.toString lvl)
    end

  fun looksLikeMethodBytes (buf : Word8Vector.vector, i : int) : bool =
    Word8Vector.sub (buf, i) = 0wx2D andalso Word8Vector.sub (buf, i + 4) = 0wx2D andalso
    let val tag = Byte.unpackStringVec (Word8VectorSlice.slice (buf, i, SOME 5))
    in LhaFormat.isKnownMethodTag tag end

  fun locateFirstHeader (src : ByteSource.source, opts : read_options) : IntInf.int option =
    let
      val fSize = ByteSource.size src
      val lims = #limits opts
      fun validAt pos =
        if IntInf.+ (pos, IntInf.fromInt 22) > fSize then false
        else
          (let
             val (raw, dataOff) = readOneRawHeader (src, pos, lims)
             val hdr = LhaFormat.parseRawHeader {
               rawBytes = raw,
               defaultEncoding = #defaultEncoding opts,
               encodingOverride = #encodingOverride opts,
               textErrorMode = #textErrorMode opts,
               normalizeDosCase = #normalizeDosCase opts
             }
           in
             IntInf.<= (IntInf.+ (dataOff, #compressedSize hdr), fSize)
           end handle _ => false)
    in
      if fSize = IntInf.fromInt 0 then NONE
      else if fSize = IntInf.fromInt 1 andalso Word8Vector.sub (ByteSource.readExact (src, IntInf.fromInt 0, 1), 0) = 0w0 then
        SOME (IntInf.fromInt 0)
      else if validAt (IntInf.fromInt 0) then SOME (IntInf.fromInt 0)
      else if not (#allowPrefixBytes lims) orelse IntInf.<= (#maxScanBytes lims, IntInf.fromInt 0) then
        NONE
      else
        let
          val maxScan = IntInf.min (IntInf.- (fSize, IntInf.fromInt 22), #maxScanBytes lims)
          val chunkSz = 65536
          fun scan baseOff =
            if IntInf.> (baseOff, maxScan) then NONE
            else
              let
                val rem = IntInf.+ (IntInf.- (maxScan, baseOff), IntInf.fromInt 7)
                val avail = IntInf.- (fSize, baseOff)
                val take = IntInf.toInt (IntInf.min (IntInf.fromInt chunkSz, IntInf.min (rem, avail)))
                val buf = ByteSource.readExact (src, baseOff, take)
                fun search i =
                  if i + 6 >= take then NONE
                  else if looksLikeMethodBytes (buf, i + 2) then
                    let val cand = IntInf.+ (baseOff, IntInf.fromInt i)
                    in if IntInf.<= (cand, maxScan) andalso validAt cand then SOME cand else search (i + 1) end
                  else search (i + 1)
              in
                case search 0 of
                  SOME pos => SOME pos
                | NONE =>
                    let val step = Int.max (1, take - 6)
                    in scan (IntInf.+ (baseOff, IntInf.fromInt step)) end
              end
        in
          if IntInf.< (maxScan, IntInf.fromInt 1) then NONE else scan (IntInf.fromInt 1)
        end
    end

  fun openSource (opts : read_options) (src : ByteSource.source) : archive =
    let
      val fSize = ByteSource.size src
      val lims = #limits opts
      val () =
        if fSize = IntInf.fromInt 0 then fail (NotAnLha, NONE, SOME (IntInf.fromInt 0), "empty input is not an LHA archive")
        else ()
      val startOff =
        if Word8Vector.sub (ByteSource.readExact (src, IntInf.fromInt 0, 1), 0) = 0w0 andalso fSize = IntInf.fromInt 1 then
          IntInf.fromInt 0
        else
          case locateFirstHeader (src, opts) of
            SOME pos => pos
          | NONE =>
              (* Give precise diagnostic when byte 2..6 already had an LHA method tag at offset 0 *)
              if IntInf.>= (fSize, IntInf.fromInt 7) andalso looksLikeMethodBytes (ByteSource.readExact (src, IntInf.fromInt 0, 7), 2) then
                let
                  val (raw, dataOff) = readOneRawHeader (src, IntInf.fromInt 0, lims)
                  val hdr =
                    LhaFormat.parseRawHeader {
                      rawBytes = raw,
                      defaultEncoding = #defaultEncoding opts,
                      encodingOverride = #encodingOverride opts,
                      textErrorMode = #textErrorMode opts,
                      normalizeDosCase = #normalizeDosCase opts
                    }
                    handle Fail msg => fail (CorruptHeader, NONE, SOME (IntInf.fromInt 0), msg)
                in
                  if IntInf.> (IntInf.+ (dataOff, #compressedSize hdr), fSize) then
                    fail (Truncated, SOME (#name hdr), SOME (IntInf.fromInt 0), "LHA entry payload exceeds archive size")
                  else IntInf.fromInt 0
                end
              else
                fail (NotAnLha, NONE, SOME (IntInf.fromInt 0), "no valid LHA header found")

      val entriesRev = ref ([] : entry list)
      val seen = ref StringSet.empty
      val count = ref 0

      fun checkMaxEntries n =
        case #maxEntries lims of
          SOME m => if n > m then fail (EntryLimitExceeded, NONE, NONE, "LHA entry count exceeds maxEntries") else ()
        | NONE => ()

      fun scanEntries (off : IntInf.int) : IntInf.int * IntInf.int =
        if IntInf.>= (off, fSize) then (off, IntInf.fromInt 0)
        else
          let val b0 = Word8Vector.sub (ByteSource.readExact (src, off, 1), 0)
              val hasMethodAtOff =
                IntInf.+ (off, IntInf.fromInt 7) <= fSize andalso
                looksLikeMethodBytes (ByteSource.readExact (src, off, 7), 2)
              val isUnpaddedLvl2 =
                b0 = 0w0 andalso IntInf.+ (off, IntInf.fromInt 26) <= fSize andalso hasMethodAtOff
          in
            if b0 = 0w0 andalso not isUnpaddedLvl2 then
              (* Level-0/1/2/3 EOA terminator byte 0x00 *)
              (off, IntInf.- (fSize, IntInf.+ (off, IntInf.fromInt 1)))
            else if IntInf.+ (off, IntInf.fromInt 22) > fSize then
              if #allowTrailingBytes lims andalso !count > 0 andalso not hasMethodAtOff then (off, IntInf.- (fSize, off))
              else fail (Truncated, NONE, SOME off, "truncated LHA entry header")
            else
              let
                val nextHdrOpt =
                  (SOME (readOneRawHeader (src, off, lims)))
                  handle ex as LhaError {kind = HeaderLimitExceeded, ...} => raise ex
                       | ex as LhaError _ =>
                           if #allowTrailingBytes lims andalso !count > 0 andalso not hasMethodAtOff then NONE
                           else raise ex
              in
                case nextHdrOpt of
                  NONE => (off, IntInf.- (fSize, off))
                | SOME (raw, dataOff) =>
                    let
                      val hdr =
                        LhaFormat.parseRawHeader {
                          rawBytes = raw,
                          defaultEncoding = #defaultEncoding opts,
                          encodingOverride = #encodingOverride opts,
                          textErrorMode = #textErrorMode opts,
                          normalizeDosCase = #normalizeDosCase opts
                        }
                        handle Fail msg => fail (CorruptHeader, NONE, SOME off, msg)
                      val compSz = #compressedSize hdr
                      val nextOff = IntInf.+ (dataOff, compSz)
                      val () =
                        if IntInf.> (nextOff, fSize) then
                          fail (Truncated, SOME (#name hdr), SOME off, "LHA compressed payload exceeds archive size")
                        else ()
                      val idx = !count
                      val () = count := idx + 1
                      val () = checkMaxEntries (idx + 1)
                      val nm = #name hdr
                      val () =
                        if not (#allowDuplicateNames lims) andalso StringSet.member (!seen, nm) then
                          fail (DuplicateEntry, SOME nm, SOME off, "duplicate LHA entry name: " ^ nm)
                        else seen := StringSet.add (!seen, nm)
                      val e : entry = {
                        index = idx,
                        headerOffset = off,
                        dataOffset = dataOff,
                        header = hdr,
                        name = nm,
                        kind = #kind hdr,
                        method = #method hdr,
                        level = #level hdr,
                        hostOs = #hostOs hdr,
                        compressedSize = compSz,
                        uncompressedSize = #uncompressedSize hdr,
                        crc16 = #crc16 hdr,
                        mtimeDos = #mtimeDos hdr,
                        mtimeUtc = #mtimeUtc hdr,
                        atimeUtc = #atimeUtc hdr,
                        ctimeUtc = #ctimeUtc hdr,
                        unixMode = #unixMode hdr,
                        uid = #uid hdr,
                        gid = #gid hdr,
                        userName = #userName hdr,
                        groupName = #groupName hdr,
                        comment = #comment hdr
                      }
                    in
                      entriesRev := e :: !entriesRev;
                      scanEntries nextOff
                    end
              end
          end

      val (eoaOff, trailing) = scanEntries startOff
      val () =
        if not (#allowTrailingBytes lims) andalso IntInf.> (trailing, IntInf.fromInt 0) then
          fail (CorruptHeader, NONE, SOME eoaOff, "unexpected trailing bytes after LHA end-of-archive marker")
        else ()
    in
      {source = src,
       opts = opts,
       prefixLen = startOff,
       eoaOffset = eoaOff,
       trailingBytes = trailing,
       entriesVec = Vector.fromList (List.rev (!entriesRev))}
    end

  fun openBytesWith opts v = openSource opts (ByteSource.fromBytes v)
  fun openBytes v = openBytesWith defaultReadOptions v

  fun openFileWith opts path =
    let val src = ByteSource.fromFile path handle ex => fail (IoError, NONE, NONE, exnMessage ex)
    in openSource opts src handle ex => (ByteSource.close src; raise ex) end

  fun openFile path = openFileWith defaultReadOptions path
  fun close (a : archive) = ByteSource.close (#source a)

  fun withArchiveWith opts path f =
    let val a = openFileWith opts path
        val res = f a handle ex => (close a; raise ex)
        val () = close a
    in res end

  fun withArchive path f = withArchiveWith defaultReadOptions path f

  fun prefixLength (a : archive) = #prefixLen a
  fun prefixBytes (a : archive) =
    if IntInf.<= (#prefixLen a, IntInf.fromInt 0) then Word8Vector.fromList []
    else if IntInf.> (#prefixLen a, IntInf.fromInt Word8Vector.maxLen) then
      fail (OutputLimitExceeded, NONE, SOME (IntInf.fromInt 0), "LHA SFX prefix exceeds maximum vector length")
    else ByteSource.readExact (#source a, IntInf.fromInt 0, IntInf.toInt (#prefixLen a))

  fun entryCount (a : archive) = Vector.length (#entriesVec a)
  fun entries (a : archive) = Vector.foldr op:: [] (#entriesVec a)
  fun entryAt (a : archive, i : int) = Vector.sub (#entriesVec a, i)
  fun findAll (a : archive, name : string) = List.filter (fn e : entry => #name e = name) (entries a)
  fun find (a : archive, name : string) =
    case List.rev (findAll (a, name)) of [] => NONE | x :: _ => SOME x

  fun effectiveUtcTime (e : entry) : DateTime.instant =
    case #mtimeUtc e of
      SOME t => t
    | NONE =>
        (case #mtimeDos e of
           SOME p => DateTime.instantFromUtcPlain p
         | NONE => dosEpochInstant)

  (* ---- Reading & Streaming Payloads ---- *)

  fun checkRatioAndSize (lims : limits, nm : string, compSz : IntInf.int, uncompSz : IntInf.int) =
    (ArchiveLimits.checkEntrySize {
       maxEntryUncompressed = #maxEntryUncompressed lims,
       size = uncompSz,
       onExceeded = fn _ => fail (OutputLimitExceeded, SOME nm, NONE, "LHA entry exceeds maxEntryUncompressed")
     };
     ArchiveLimits.checkCompressionRatio {
       maxRatio = #maxCompressionRatio lims,
       ratioMinBytes = #ratioMinBytes lims,
       compressed = compSz,
       uncompressed = uncompSz,
       onExceeded = fn _ => fail (RatioLimitExceeded, SOME nm, NONE, "LHA compression ratio exceeds limit")
     })

  fun mapToLzhMethod m =
    case m of
      LhaFormat.Lh1 => SOME Lzh.Lh1
    | LhaFormat.Lh4 => SOME Lzh.Lh4
    | LhaFormat.Lh5 => SOME Lzh.Lh5
    | LhaFormat.Lh6 => SOME Lzh.Lh6
    | LhaFormat.Lh7 => SOME Lzh.Lh7
    | LhaFormat.Lhx => SOME Lzh.Lhx
    | LhaFormat.Lk7 => SOME Lzh.Lk7
    | LhaFormat.Lzs => SOME Lzh.Lzs
    | LhaFormat.Lz5 => SOME Lzh.Lz5
    | LhaFormat.Pm2 => SOME Lzh.Pm2
    | _ => NONE

  fun streamEntry (a : archive, e : entry, emit : Word8VectorSlice.slice -> unit) : unit =
    let
      val lims = #limits (#opts a)
      val nm = #name e
      val () = checkRatioAndSize (lims, nm, #compressedSize e, #uncompressedSize e)
      val src = #source a
      val dOff = #dataOffset e
      val cSz = #compressedSize e
      val uSz = #uncompressedSize e
    in
      case #kind e of
        LhaFormat.Directory => ()
      | LhaFormat.Symlink _ => ()
      | LhaFormat.File =>
          if uSz = IntInf.fromInt 0 then
            let
              val isStored =
                case #method e of
                  LhaFormat.Lh0 => true | LhaFormat.Lz4 => true | LhaFormat.Pm0 => true | _ => false
            in
              if isStored andalso cSz <> IntInf.fromInt 0 then
                fail (SizeMismatch, SOME nm, SOME dOff, "stored LHA entry compressedSize <> uncompressedSize")
              else if #crc16 e <> 0w0 then
                fail (ChecksumMismatch, SOME nm, SOME dOff, "CRC-16-IBM mismatch on empty LHA entry")
              else ()
            end
          else
            let
              val crcR = ref Crc16Ibm.init
              val outCnt = ref (IntInf.fromInt 0)
              fun onOut sl =
                let
                  val next = IntInf.+ (!outCnt, IntInf.fromInt (Word8VectorSlice.length sl))
                  val () =
                    case #maxEntryUncompressed lims of
                      SOME m => if IntInf.> (next, m) then fail (OutputLimitExceeded, SOME nm, SOME dOff, "output exceeds maxEntryUncompressed") else ()
                    | NONE => ()
                in
                  outCnt := next;
                  crcR := Crc16Ibm.updateSlice (!crcR, sl);
                  emit sl
                end
              fun feedChunks onIn =
                let
                  fun lp (off, rem) =
                    if IntInf.<= (rem, IntInf.fromInt 0) then ()
                    else
                      let
                        val take = if IntInf.< (rem, IntInf.fromInt 32768) then IntInf.toInt rem else 32768
                        val chunk = ByteSource.readExact (src, off, take)
                      in
                        onIn (Word8VectorSlice.full chunk);
                        lp (IntInf.+ (off, IntInf.fromInt take), IntInf.- (rem, IntInf.fromInt take))
                      end
                in lp (dOff, cSz) end
              fun streamStored () =
                if cSz <> uSz then
                  fail (SizeMismatch, SOME nm, SOME dOff, "stored LHA entry compressedSize <> uncompressedSize")
                else feedChunks onOut
              val () =
                case #method e of
                  LhaFormat.Lh0 => streamStored ()
                | LhaFormat.Lz4 => streamStored ()
                | LhaFormat.Pm0 => streamStored ()
                | LhaFormat.Lhd => ()
                | m =>
                    (case mapToLzhMethod m of
                       NONE => fail (UnsupportedMethod (LhaFormat.methodToTag m), SOME nm, SOME dOff,
                                     "unsupported LHA method " ^ LhaFormat.methodToTag m)
                     | SOME lzhM =>
                         let
                           val inf = Lzh.newInflater {method = lzhM, expectedSize = uSz, maxOutput = #maxEntryUncompressed lims}
                         in
                           (feedChunks (fn sl => ignore (Lzh.inflateInto (inf, sl, onOut)));
                            Lzh.finishInflate inf)
                           handle Deflate.CompressError {code, message, ...} =>
                             if code = "OUTPUT-LIMIT" then fail (OutputLimitExceeded, SOME nm, SOME dOff, message)
                             else if code = "TRUNCATED" then fail (Truncated, SOME nm, SOME dOff, message)
                             else fail (CorruptHeader, SOME nm, SOME dOff, message)
                         end)
            in
              if !outCnt <> uSz then fail (SizeMismatch, SOME nm, SOME dOff, "decompressed size mismatch")
              else if !crcR <> #crc16 e then fail (ChecksumMismatch, SOME nm, SOME dOff, "CRC-16-IBM mismatch")
              else ()
            end
    end

  fun readEntry (a : archive, e : entry) : Word8Vector.vector =
    let
      val buf = ByteBuf.new (Int.min (65536, IntInf.toInt (IntInf.min (#uncompressedSize e, IntInf.fromInt 65536))))
      val () = streamEntry (a, e, fn sl => ByteBuf.pushSlice (buf, sl))
    in ByteBuf.toVector buf end

  fun readEntryText (a : archive, e : entry) : string =
    let val bytes = readEntry (a, e)
    in
      Encoding.decodeBytesWith (Encoding.Utf8, #textErrorMode (#opts a), bytes)
      handle Encoding.EncodingError {message, ...} =>
        fail (CorruptHeader, SOME (#name e), NONE, "invalid UTF-8 text: " ^ message)
    end

  fun streamRawCompressed (a : archive, e : entry, emit : Word8VectorSlice.slice -> unit) : unit =
    let
      val src = #source a
      fun lp (off, rem) =
        if IntInf.<= (rem, IntInf.fromInt 0) then ()
        else
          let val take = if IntInf.< (rem, IntInf.fromInt 65536) then IntInf.toInt rem else 65536
              val chunk = ByteSource.readExact (src, off, take)
          in emit (Word8VectorSlice.full chunk); lp (IntInf.+ (off, IntInf.fromInt take), IntInf.- (rem, IntInf.fromInt take)) end
    in lp (#dataOffset e, #compressedSize e) end

  fun readRawCompressed (a : archive, e : entry) : Word8Vector.vector =
    let val buf = ByteBuf.new 256
        val () = streamRawCompressed (a, e, fn sl => ByteBuf.pushSlice (buf, sl))
    in ByteBuf.toVector buf end

  (* ---- Validation & Pretty Listing ---- *)

  fun validate (a : archive) : validation_report =
    let
      val issues = ref ([] : validation_issue list)
      fun add (sev, kind, eOpt, msg) = issues := {severity = sev, kind = kind, entry = eOpt, message = msg} :: !issues
      val lims = #limits (#opts a)
      val seen = ref StringSet.empty
      val totalU = ref (IntInf.fromInt 0)
      val () = List.app (fn e : entry =>
        let val nm = #name e
        in
          (case ArchivePath.validateSafePath nm of
             ArchivePath.SafePath _ => ()
           | ArchivePath.UnsafePath iss => add (SeverityWarning, UnsafePath iss, SOME nm, "unsafe path: " ^ nm));
          if StringSet.member (!seen, nm) then add (SeverityWarning, DuplicateEntry, SOME nm, "duplicate entry: " ^ nm)
          else seen := StringSet.add (!seen, nm);
          totalU := IntInf.+ (!totalU, #uncompressedSize e);
          (case #maxEntryUncompressed lims of
             SOME m => if IntInf.> (#uncompressedSize e, m) then add (SeverityError, OutputLimitExceeded, SOME nm, "entry exceeds maxEntryUncompressed") else ()
           | NONE => ());
          (case #method e of
             LhaFormat.UnknownMethod t => add (SeverityWarning, UnsupportedMethod t, SOME nm, "unknown method " ^ t)
           | LhaFormat.Lh2 => add (SeverityWarning, UnsupportedMethod "-lh2-", SOME nm, "unsupported method -lh2-")
           | LhaFormat.Lh3 => add (SeverityWarning, UnsupportedMethod "-lh3-", SOME nm, "unsupported method -lh3-")
           | _ => ())
        end) (entries a)
      val () =
        case #maxTotalUncompressed lims of
          SOME m => if IntInf.> (!totalU, m) then add (SeverityError, OutputLimitExceeded, NONE, "total uncompressed exceeds maxTotalUncompressed") else ()
        | NONE => ()
      val issList = List.rev (!issues)
    in
      {valid = not (List.exists (fn i => #severity i = SeverityError) issList), issues = issList}
    end

  fun verifyAll (a : archive) : validation_issue list =
    let
      val issues = ref ([] : validation_issue list)
      val lims = #limits (#opts a)
      val totalOut = ref (IntInf.fromInt 0)
      fun loop [] = ()
        | loop (e :: rest) =
            let
              val nextTot = IntInf.+ (!totalOut, #uncompressedSize e)
              val overTot =
                case #maxTotalUncompressed lims of
                  SOME m => IntInf.> (nextTot, m)
                | NONE => false
            in
              if overTot then
                issues := {
                  severity = SeverityError,
                  kind = OutputLimitExceeded,
                  entry = SOME (#name e),
                  message = "LHA total uncompressed size exceeds maxTotalUncompressed"
                } :: !issues
              else
                ((streamEntry (a, e, fn sl =>
                    let val n = IntInf.+ (!totalOut, IntInf.fromInt (Word8VectorSlice.length sl))
                    in
                      (case #maxTotalUncompressed lims of
                         SOME m =>
                           if IntInf.> (n, m) then
                             fail (OutputLimitExceeded, SOME (#name e), SOME (#dataOffset e),
                                   "LHA total uncompressed size exceeds maxTotalUncompressed")
                           else ()
                       | NONE => ());
                      totalOut := n
                    end))
                 handle LhaError {kind, entry, message, ...} =>
                   issues := {severity = SeverityError, kind = kind, entry = entry, message = message} :: !issues;
                 loop rest)
            end
    in
      loop (entries a);
      List.rev (!issues)
    end

  fun toPretty (a : archive) : unit Pretty.doc =
    let
      val hdr = "LHA Archive: " ^ Int.toString (entryCount a) ^ " entries" ^
                (if IntInf.> (#prefixLen a, IntInf.fromInt 0) then " (SFX prefix " ^ ArchivePretty.fmtIntInf (#prefixLen a) ^ " B)" else "")
      val col = "Method Lv   Original Compressed Date/Time           Name"
      val sep = "------ -- ---------- ---------- ------------------- ----------------"
      fun fmtE (e : entry) =
        ArchivePretty.padRight (6, LhaFormat.methodToTag (#method e)) ^ " L" ^
        Int.toString (LhaFormat.levelToInt (#level e)) ^ " " ^
        ArchivePretty.padLeft (10, ArchivePretty.fmtIntInf (#uncompressedSize e)) ^ " " ^
        ArchivePretty.padLeft (10, ArchivePretty.fmtIntInf (#compressedSize e)) ^ " " ^
        ArchivePretty.fmtInstant (effectiveUtcTime e) ^ " " ^
        #name e ^
        (case #kind e of LhaFormat.Symlink t => " -> " ^ t | _ => "")
    in
      ArchivePretty.renderTextLines (hdr :: col :: sep :: List.map fmtE (entries a))
    end

  fun formatListing a = ArchivePretty.render80 (toPretty a)

  (* ---- One-Shot Archive Creation ---- *)

  fun encodingToCodepage enc =
    case enc of
      Encoding.ShiftJis => SOME 932
    | Encoding.Utf8 => SOME 65001
    | Encoding.Cp437 => SOME 437
    | Encoding.Windows1252 => SOME 1252
    | Encoding.Iso8859_1 => SOME 28591
    | Encoding.MacRoman => SOME 10000
    | _ => NONE

  fun compressPayload (m : LhaFormat.method, fallback : bool, plain : Word8Vector.vector)
      : LhaFormat.method * Word8Vector.vector =
    if Word8Vector.length plain = 0 then (LhaFormat.Lh0, plain)
    else
      case m of
        LhaFormat.Lh0 => (LhaFormat.Lh0, plain)
      | LhaFormat.Lz4 => (LhaFormat.Lz4, plain)
      | LhaFormat.Pm0 => (LhaFormat.Pm0, plain)
      | LhaFormat.Lhd => (LhaFormat.Lhd, Word8Vector.fromList [])
      | _ =>
          (case mapToLzhMethod m of
             SOME lzhM =>
               if not (Lzh.canEncode lzhM) then
                 fail (UnsupportedMethod (LhaFormat.methodToTag m), NONE, NONE, "cannot encode " ^ LhaFormat.methodToTag m)
               else
                 let val c = Lzh.compress lzhM plain
                 in if fallback andalso Word8Vector.length c >= Word8Vector.length plain then (LhaFormat.Lh0, plain) else (m, c) end
           | NONE => fail (UnsupportedMethod (LhaFormat.methodToTag m), NONE, NONE, "unsupported LHA method " ^ LhaFormat.methodToTag m))

  fun buildWireHeader (opts : write_options, eh : entry_header, methodUsed : LhaFormat.method,
                       compSz : IntInf.int, origSz : IntInf.int, crc16 : Word32.word) : LhaFormat.header =
    let
      val lvl = if #reproducible opts then LhaFormat.Level2 else Option.getOpt (#level eh, #headerLevel opts)
      val os = if #reproducible opts then LhaFormat.Unix else #hostOs opts
      val mtimeOpt =
        if #reproducible opts then SOME (Option.getOpt (#fixedTime opts, dosEpochInstant))
        else case #mtime eh of SOME t => SOME t | NONE => #fixedTime opts
      val mtimeDos =
        case #dosTime eh of
          SOME p => SOME p
        | NONE => Option.map DateTime.instantToUtcPlain mtimeOpt
      val defaultUnixMode : Word32.word =
        case #kind eh of
          LhaFormat.Directory => 0wx41ED
        | LhaFormat.Symlink _ => 0wxA1FF
        | LhaFormat.File => 0wx81A4
      val uMode =
        if #reproducible opts then SOME defaultUnixMode
        else
          case #unixMode eh of
            SOME m =>
              (case #kind eh of
                 LhaFormat.Symlink _ => SOME (Word32.orb (0wxA000, Word32.andb (m, 0wx0FFF)))
               | LhaFormat.Directory => SOME (Word32.orb (0wx4000, Word32.andb (m, 0wx0FFF)))
               | LhaFormat.File => SOME (if Word32.andb (m, 0wxF000) = 0w0 then Word32.orb (0wx8000, m) else m))
          | NONE => if os = LhaFormat.Unix orelse (case #kind eh of LhaFormat.Symlink _ => true | _ => false) then SOME defaultUnixMode else NONE
      val dAttrs = Option.getOpt (#dosAttrs eh, case #kind eh of LhaFormat.Directory => 0wx10 | _ => 0wx20)
      val cpOpt = if #emitCodepage opts then encodingToCodepage (#encoding opts) else NONE
      val exts0 =
        if #emit64BitSizes opts andalso
           not (List.exists (fn LhaFormat.ExtFileSizes64 _ => true | _ => false) (#extraHeaders eh)) then
          LhaFormat.ExtFileSizes64 {compressedSize = compSz, uncompressedSize = origSz} :: #extraHeaders eh
        else #extraHeaders eh
    in
      {level = lvl,
       method = methodUsed,
       hostOs = os,
       kind = #kind eh,
       name = #name eh,
       rawFilename = Word8Vector.fromList [],
       rawDirectory = Word8Vector.fromList [],
       comment = #comment eh,
       compressedSize = compSz,
       uncompressedSize = origSz,
       crc16 = crc16,
       commonCrc16 = NONE,
       dosAttrs = dAttrs,
       mtimeDos = mtimeDos,
       mtimeUtc = mtimeOpt,
       atimeUtc = if #emitWindowsTimestamps opts andalso not (#reproducible opts) then
                    case #atime eh of SOME t => SOME t | NONE => mtimeOpt
                  else NONE,
       ctimeUtc = if #emitWindowsTimestamps opts andalso not (#reproducible opts) then
                    case #ctime eh of SOME t => SOME t | NONE => mtimeOpt
                  else NONE,
       unixMode = uMode,
       uid = if #reproducible opts then NONE else #uid eh,
       gid = if #reproducible opts then NONE else #gid eh,
       userName = if #reproducible opts then NONE else #userName eh,
       groupName = if #reproducible opts then NONE else #groupName eh,
       codepage = cpOpt,
       extendedHeaders = exts0}
    end

  fun createBytes (opts : write_options) (specs0 : entry_spec list) : Word8Vector.vector =
    let
      val specs =
        if #sortEntries opts orelse #reproducible opts then
          ListSort.sort (fn (a : entry_spec, b : entry_spec) => String.compare (#name (#header a), #name (#header b))) specs0
        else specs0
      val out = ByteBuf.new 1024
      val () = if Word8Vector.length (#prefix opts) > 0 then ByteBuf.pushBytes (out, #prefix opts) else ()
      fun emitOne (sp : entry_spec) =
        let
          val eh = #header sp
          val (mUsed, compBytes, origSz, crc16) =
            case #kind eh of
              LhaFormat.Directory => (LhaFormat.Lhd, Word8Vector.fromList [], IntInf.fromInt 0, 0w0)
            | LhaFormat.Symlink _ => (LhaFormat.Lhd, Word8Vector.fromList [], IntInf.fromInt 0, 0w0)
            | LhaFormat.File =>
                let
                  val reqM = Option.getOpt (#method eh, #defaultMethod opts)
                  val (mU, c) = compressPayload (reqM, #fallbackToStore opts, #data sp)
                in (mU, c, IntInf.fromInt (Word8Vector.length (#data sp)), Crc16Ibm.compute (#data sp)) end
          val hdr = buildWireHeader (opts, eh, mUsed, IntInf.fromInt (Word8Vector.length compBytes), origSz, crc16)
        in
          ByteBuf.pushBytes (out, LhaFormat.encodeHeader {header = hdr, encoding = #encoding opts});
          ByteBuf.pushBytes (out, compBytes)
        end
      val () = List.app emitOne specs
      val () = ByteBuf.pushBytes (out, LhaFormat.endOfArchiveByte)
    in
      ByteBuf.toVector out
    end

  fun createFile (opts : write_options) (path : string) (specs : entry_spec list) : unit =
    let
      val bytes = createBytes opts specs
    in
      FileIo.writeBytesAtomic (path, bytes)
      handle ex => fail (IoError, NONE, NONE, exnMessage ex)
    end
end
