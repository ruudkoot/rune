(* Safe-by-default random-access TAR archive reader, sparse handler,
   validator, inspector, and one-shot creator.

   Implements: TAR *)
structure Tar :> TAR =
struct
  datatype error_kind =
      NotATar
    | Truncated
    | CorruptHeader
    | CorruptPax
    | CorruptSparse
    | DuplicateEntry
    | UnsafePath of ArchivePath.path_issue
    | OutputLimitExceeded
    | RatioLimitExceeded
    | EntryLimitExceeded
    | HeaderLimitExceeded
    | DictLimitExceeded
    | ChecksumMismatch
    | SizeMismatch
    | UnsupportedFeature of string
    | IoError

  exception TarError of {
    kind : error_kind,
    entry : string option,
    offset : IntInf.int option,
    message : string
  }

  fun raiseErr (kind, entry, offset, msg) =
    raise TarError {kind = kind, entry = entry, offset = offset, message = msg}

  type limits = {
    maxEntries : int option,
    maxEntryUncompressed : IntInf.int option,
    maxTotalUncompressed : IntInf.int option,
    maxStreamBytes : IntInf.int option,
    maxCompressionRatio : int option,
    ratioMinBytes : IntInf.int,
    maxMetaBytes : int,
    maxPaxRecords : int,
    maxSparseEntries : int,
    maxDictSize : int,
    maxLz4BlockSize : int,
    allowTrailingBytes : bool,
    allowDuplicateNames : bool,
    requireTwoZeroBlocks : bool
  }

  val defaultLimits : limits = {
    maxEntries = SOME 65536,
    maxEntryUncompressed = SOME ArchiveLimits.twoFiftySixMiB,
    maxTotalUncompressed = SOME ArchiveLimits.oneGiB,
    maxStreamBytes = SOME ArchiveLimits.oneGiB,
    maxCompressionRatio = SOME 1000,
    ratioMinBytes = ArchiveLimits.oneMiB,
    maxMetaBytes = 1048576,                                    (* 1 MiB *)
    maxPaxRecords = 4096,
    maxSparseEntries = 4096,
    maxDictSize = Lzma.defaultMaxDictSize,                     (* 64 MiB *)
    maxLz4BlockSize = 4194304,                                 (* 4 MiB *)
    allowTrailingBytes = true,
    allowDuplicateNames = true,
    requireTwoZeroBlocks = false
  }

  val strictLimits : limits = {
    maxEntries = SOME 65536,
    maxEntryUncompressed = SOME ArchiveLimits.twoFiftySixMiB,
    maxTotalUncompressed = SOME ArchiveLimits.oneGiB,
    maxStreamBytes = SOME ArchiveLimits.oneGiB,
    maxCompressionRatio = SOME 1000,
    ratioMinBytes = ArchiveLimits.oneMiB,
    maxMetaBytes = 1048576,
    maxPaxRecords = 4096,
    maxSparseEntries = 4096,
    maxDictSize = Lzma.defaultMaxDictSize,
    maxLz4BlockSize = 4194304,
    allowTrailingBytes = false,
    allowDuplicateNames = false,
    requireTwoZeroBlocks = true
  }

  val lenientLimits : limits = {
    maxEntries = SOME 262144,
    maxEntryUncompressed = SOME ArchiveLimits.fourGiB,
    maxTotalUncompressed = SOME (IntInf.* (IntInf.fromInt 16, ArchiveLimits.oneGiB)),
    maxStreamBytes = SOME (IntInf.* (IntInf.fromInt 16, ArchiveLimits.oneGiB)),
    maxCompressionRatio = SOME 5000,
    ratioMinBytes = IntInf.* (IntInf.fromInt 4, ArchiveLimits.oneMiB),
    maxMetaBytes = 4194304,
    maxPaxRecords = 16384,
    maxSparseEntries = 16384,
    maxDictSize = Lzma.defaultMaxDictSize,
    maxLz4BlockSize = 4194304,
    allowTrailingBytes = true,
    allowDuplicateNames = true,
    requireTwoZeroBlocks = false
  }

  type read_options = {
    limits : limits,
    compressionOverride : TarCodec.compression option
  }

  val defaultReadOptions : read_options = {
    limits = defaultLimits,
    compressionOverride = NONE
  }

  type entry = {
    index : int,
    headerOffset : IntInf.int,
    dataOffset : IntInf.int,
    header : TarFormat.header,
    name : string,
    entryType : TarFormat.entry_type,
    linkName : string,
    mode : Word32.word,
    uid : IntInf.int,
    gid : IntInf.int,
    uname : string,
    gname : string,
    size : IntInf.int,
    physicalSize : IntInf.int,
    mtime : DateTime.instant,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    devMajor : IntInf.int,
    devMinor : IntInf.int,
    sparseMap : TarFormat.sparse_entry list option,
    xattrs : (string * Word8Vector.vector) list,
    paxRecords : (string * string) list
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
    format : TarFormat.format,
    compression : TarCodec.compression,
    reproducible : bool,
    fixedTime : DateTime.instant option,
    sortEntries : bool
  }

  val defaultWriteOptions : write_options = {
    format = TarFormat.FormatPax,
    compression = TarCodec.Uncompressed,
    reproducible = false,
    fixedTime = NONE,
    sortEntries = false
  }

  val reproducibleWriteOptions : write_options = {
    format = TarFormat.FormatPax,
    compression = TarCodec.Uncompressed,
    reproducible = true,
    fixedTime = SOME DateTime.unixEpochInstant,
    sortEntries = true
  }

  type entry_header = {
    name : string,
    entryType : TarFormat.entry_type,
    linkName : string,
    mode : Word32.word option,
    uid : IntInf.int option,
    gid : IntInf.int option,
    uname : string,
    gname : string,
    mtime : DateTime.instant option,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    devMajor : IntInf.int,
    devMinor : IntInf.int,
    xattrs : (string * Word8Vector.vector) list,
    paxRecords : (string * string) list
  }

  fun makeEntryHeader (name : string) : entry_header =
    {name = name,
     entryType = TarFormat.TypeRegular,
     linkName = "",
     mode = SOME 0wx01A4, (* 0o644 *)
     uid = SOME (IntInf.fromInt 0),
     gid = SOME (IntInf.fromInt 0),
     uname = "",
     gname = "",
     mtime = SOME DateTime.unixEpochInstant,
     atime = NONE,
     ctime = NONE,
     devMajor = IntInf.fromInt 0,
     devMinor = IntInf.fromInt 0,
     xattrs = [],
     paxRecords = []}

  type entry_spec = {
    header : entry_header,
    data : Word8Vector.vector
  }

  type archive = {
    rawSrc : ByteSource.source,
    ownedOuterSrc : ByteSource.source option,
    comp : TarCodec.compression,
    limits : limits,
    entriesVec : entry vector,
    nameMap : entry list StringMap.map,
    hasGlobal : bool,
    eoaPos : IntInf.int
  }

  fun mapFormatError (offOpt : IntInf.int option, entryOpt : string option) (ex : exn) =
    case ex of
      TarFormat.FormatError {kind, message} =>
        let
          val k =
            case kind of
              "Truncated" => Truncated
            | "CorruptHeader" => CorruptHeader
            | "CorruptPax" => CorruptPax
            | "CorruptSparse" => CorruptSparse
            | "HeaderLimitExceeded" => HeaderLimitExceeded
            | "UnsupportedFeature" => UnsupportedFeature message
            | _ => CorruptHeader
        in
          raiseErr (k, entryOpt, offOpt, message)
        end
    | Deflate.CompressError {code, message, ...} =>
        let
          val k =
            if code = "OUTPUT-LIMIT" then OutputLimitExceeded
            else if code = "LZMA-DICT-LIMIT" orelse code = "ZSTD-WINDOW-LIMIT" orelse code = "LZ4-BLOCK-LIMIT" then
              DictLimitExceeded
            else if code = "TRUNCATED" then Truncated
            else if String.isSubstring "CRC" code orelse String.isSubstring "CHECK" code orelse String.isSubstring "ISIZE" code then
              ChecksumMismatch
            else CorruptHeader
        in
          raiseErr (k, entryOpt, offOpt, code ^ ": " ^ message)
        end
    | IO.Io {name, function, ...} =>
        raiseErr (IoError, entryOpt, offOpt, "I/O error in " ^ function ^ " (" ^ name ^ ")")
    | OS.SysErr (msg, _) =>
        raiseErr (IoError, entryOpt, offOpt, msg)
    | _ => raise ex

  fun checkRatio (lims : limits, compIn : IntInf.int, outBytes : IntInf.int) : unit =
    ArchiveLimits.checkCompressionRatio {
      maxRatio = #maxCompressionRatio lims,
      ratioMinBytes = #ratioMinBytes lims,
      compressed = compIn,
      uncompressed = outBytes,
      onExceeded = fn _ => raiseErr (RatioLimitExceeded, NONE, NONE, "tarball compression ratio exceeds maxCompressionRatio")
    }

  fun decodeOuterSource (comp : TarCodec.compression, lims : limits, src : ByteSource.source) : ByteSource.source =
    let
      val srcSz = ByteSource.size src
      val ratioCapOpt =
        case #maxCompressionRatio lims of
          NONE => NONE
        | SOME maxR =>
            let
              val minB = if IntInf.< (#ratioMinBytes lims, IntInf.fromInt 0) then IntInf.fromInt 0 else #ratioMinBytes lims
              val denom = if IntInf.<= (srcSz, IntInf.fromInt 0) then IntInf.fromInt 1 else srcSz
              val cap = if maxR <= 0 then minB else IntInf.max (minB, IntInf.* (IntInf.fromInt maxR, denom))
            in SOME cap end
      val (effMaxStream, ratioTighter) =
        case (#maxStreamBytes lims, ratioCapOpt) of
          (NONE, NONE) => (NONE, false)
        | (SOME m, NONE) => (SOME m, false)
        | (NONE, SOME rCap) => (SOME rCap, true)
        | (SOME m, SOME rCap) =>
            if IntInf.< (rCap, m) then (SOME rCap, true) else (SOME m, false)
      val dec = TarCodec.newDecoder {
        compression = comp,
        limits = {
          maxStreamBytes = effMaxStream,
          maxDictSize = #maxDictSize lims,
          maxLz4BlockSize = #maxLz4BlockSize lims
        }
      }
      val outBuf = ByteBuf.new 8192
      val compIn = ref (IntInf.fromInt 0)
      val outTotal = ref (IntInf.fromInt 0)
      fun loop off =
        if IntInf.>= (off, srcSz) then
          let
            val {out, ...} = TarCodec.decodeChunk (dec, Word8VectorSlice.full (Word8Vector.fromList []))
            val () =
              if Word8Vector.length out > 0 then
                (outTotal := IntInf.+ (!outTotal, IntInf.fromInt (Word8Vector.length out));
                 checkRatio (lims, !compIn, !outTotal);
                 ByteBuf.pushBytes (outBuf, out))
              else ()
            val () = TarCodec.finishDecode dec
          in
            ()
          end
        else
          let
            val rem = IntInf.- (srcSz, off)
            val take = if IntInf.< (rem, IntInf.fromInt 16384) then IntInf.toInt rem else 16384
            val chunk = ByteSource.readExact (src, off, take)
            val () = compIn := IntInf.+ (!compIn, IntInf.fromInt take)
            val {out, ...} = TarCodec.decodeChunk (dec, Word8VectorSlice.full chunk)
            val () =
              if Word8Vector.length out > 0 then
                (outTotal := IntInf.+ (!outTotal, IntInf.fromInt (Word8Vector.length out));
                 checkRatio (lims, !compIn, !outTotal);
                 ByteBuf.pushBytes (outBuf, out))
              else ()
          in
            loop (IntInf.+ (off, IntInf.fromInt take))
          end
      val () =
        loop (IntInf.fromInt 0)
        handle ex as Deflate.CompressError {code = "OUTPUT-LIMIT", ...} =>
          if ratioTighter then
            raiseErr (RatioLimitExceeded, NONE, NONE, "tarball compression ratio exceeds maxCompressionRatio")
          else mapFormatError (NONE, NONE) ex
             | ex => mapFormatError (NONE, NONE) ex
    in
      ByteSource.fromBytes (ByteBuf.toVector outBuf)
    end

  fun trimTrailingNuls (v : Word8Vector.vector) : string =
    let
      fun findEnd i =
        if i <= 0 then 0
        else if Word8Vector.sub (v, i - 1) = 0w0 then findEnd (i - 1)
        else i
      val len = findEnd (Word8Vector.length v)
    in
      Byte.unpackStringVec (Word8VectorSlice.slice (v, 0, SOME len))
    end

  fun openSource (opts : read_options) (src : ByteSource.source) : archive =
    let
      val lims = #limits opts
      val srcSz = ByteSource.size src
      val sniffLen = if IntInf.< (srcSz, IntInf.fromInt 512) then IntInf.toInt srcSz else 512
      val sniff = if sniffLen > 0 then ByteSource.readAt (src, IntInf.fromInt 0, sniffLen) else Word8Vector.fromList []
      val comp =
        case #compressionOverride opts of
          SOME c => c
        | NONE => TarCodec.detectCompression sniff

      val (rawSrc, ownedOuter) =
        case comp of
          TarCodec.Uncompressed =>
            let
              val () =
                case #maxStreamBytes lims of
                  SOME m =>
                    if IntInf.> (srcSz, m) then
                      raiseErr (OutputLimitExceeded, NONE, NONE, "uncompressed TAR exceeds maxStreamBytes")
                    else ()
                | NONE => ()
            in
              (src, NONE)
            end
        | _ => (decodeOuterSource (comp, lims, src), SOME src)

      val rawSize = ByteSource.size rawSrc
      val globalPaxMap = ref (StringMap.empty : (int * string) StringMap.map)
      val globalPaxSeq = ref 0
      val globalPaxList = ref ([] : (string * string) list)
      val globalBlockCount = ref 0
      val maxGlobalBlocks = Int.max (64, Option.getOpt (#maxEntries lims, 65536))
      val sawGlobal = ref false
      val seenNames = ref (StringSet.empty)
      val totalLogical = ref (IntInf.fromInt 0)
      val entriesAcc = ref ([] : entry list)
      val eoaPosRef = ref rawSize

      fun preservesEmptyPaxKey k =
        k = "GNU.sparse.map" orelse
        String.isPrefix "SCHILY.xattr." k orelse
        String.isPrefix "LIBARCHIVE.xattr." k

      fun mergeGlobalPax (recs : (string * string) list, off : IntInf.int) : unit =
        let
          val () = globalBlockCount := !globalBlockCount + 1
          val () =
            if !globalBlockCount > maxGlobalBlocks then
              raiseErr (HeaderLimitExceeded, NONE, SOME off, "too many PAX global header blocks")
            else ()
          fun applyOne (k, v) =
            if v = "" andalso not (preservesEmptyPaxKey k) then
              globalPaxMap := StringMap.remove (!globalPaxMap, k)
            else
              let val seq = !globalPaxSeq
              in
                globalPaxSeq := seq + 1;
                globalPaxMap := StringMap.insert (!globalPaxMap, k, (seq, v));
                if StringMap.size (!globalPaxMap) > #maxPaxRecords lims then
                  raiseErr (HeaderLimitExceeded, NONE, SOME off,
                            "cumulative PAX global records exceed maxPaxRecords")
                else ()
              end
          val () = List.app applyOne recs
          val ordered =
            List.map (fn (k, (_, v)) => (k, v))
              (ListSort.sort (fn ((_, (s1, _)), (_, (s2, _))) => Int.compare (s1, s2))
                (StringMap.toList (!globalPaxMap)))
        in
          globalPaxList := ordered
        end

      fun readMetaPayload (pos : IntInf.int, sz : IntInf.int, what : string) : Word8Vector.vector * IntInf.int =
        let
          val () =
            if IntInf.> (sz, IntInf.fromInt (#maxMetaBytes lims)) then
              raiseErr (HeaderLimitExceeded, NONE, SOME pos, what ^ " exceeds maxMetaBytes")
            else ()
          val padded = TarFormat.padToBlock sz
          val () =
            if IntInf.> (IntInf.+ (pos, padded), rawSize) then
              raiseErr (Truncated, NONE, SOME pos, "truncated " ^ what ^ " payload")
            else ()
          val v =
            if sz = IntInf.fromInt 0 then Word8Vector.fromList []
            else ByteSource.readExact (rawSrc, pos, IntInf.toInt sz)
        in
          (v, IntInf.+ (pos, padded))
        end

      fun readPaxSparse10At (pos : IntInf.int, physSize : IntInf.int, entryName : string)
          : TarFormat.sparse_entry list * int =
        let
          val maxRead =
            let
              val cap = IntInf.fromInt (#maxMetaBytes lims)
              val avail = IntInf.- (rawSize, pos)
              val bound = if IntInf.< (physSize, cap) then physSize else cap
            in
              if IntInf.< (avail, bound) then IntInf.toInt avail else IntInf.toInt bound
            end
          fun growBlocks curLen =
            let
              val chunk = ByteSource.readExact (rawSrc, pos, curLen)
            in
              TarFormat.parsePaxSparse10Prefix {data = chunk, maxEntries = #maxSparseEntries lims}
              handle ex as TarFormat.FormatError {kind, message} =>
                if kind = "CorruptSparse" andalso String.isSubstring "truncated" message andalso curLen < maxRead then
                  let
                    val nextLen = if curLen > maxRead div 2 then maxRead else curLen * 2
                  in
                    growBlocks nextLen
                  end
                else mapFormatError (SOME pos, SOME entryName) ex
            end
        in
          if maxRead < 512 then
            raiseErr (CorruptSparse, SOME entryName, SOME pos, "truncated PAX 1.0 sparse map")
          else
            growBlocks 512
        end

      fun scan (pos : IntInf.int, idx : int, localPaxRev : (string * string) list, localPaxCount : int,
                metaRun : int, longName : string option, longLink : string option, pendingStart : IntInf.int option) : unit =
        if IntInf.>= (pos, rawSize) then
          (if not (null localPaxRev) orelse Option.isSome longName orelse Option.isSome longLink then
             raiseErr (Truncated, NONE, SOME pos, "dangling TAR metadata header at EOF")
           else if #requireTwoZeroBlocks lims then
             raiseErr (Truncated, NONE, SOME pos, "TAR archive missing two zero EOA blocks")
           else eoaPosRef := pos)
        else if IntInf.> (IntInf.+ (pos, IntInf.fromInt 512), rawSize) then
          raiseErr (Truncated, NONE, SOME pos, "truncated 512-byte TAR header block")
        else
          let
            val blk = ByteSource.readExact (rawSrc, pos, 512)
            val parsed = TarFormat.parseRawBlock blk handle ex => mapFormatError (SOME pos, NONE) ex
            val nextPos = IntInf.+ (pos, IntInf.fromInt 512)
            val startOff = case pendingStart of SOME s => s | NONE => pos
          in
            case parsed of
              TarFormat.ZeroBlock =>
                let
                  val () =
                    if not (null localPaxRev) orelse Option.isSome longName orelse Option.isSome longLink then
                      raiseErr (Truncated, NONE, SOME pos, "dangling TAR metadata header before EOA")
                    else ()
                  val () = eoaPosRef := pos
                  val () =
                    if #requireTwoZeroBlocks lims then
                      if IntInf.> (IntInf.+ (nextPos, IntInf.fromInt 512), rawSize) then
                        raiseErr (Truncated, NONE, SOME nextPos, "TAR archive missing second zero EOA block")
                      else
                        let val blk2 = ByteSource.readExact (rawSrc, nextPos, 512)
                        in
                          if not (TarFormat.isZeroBlock blk2) then
                            raiseErr (CorruptHeader, NONE, SOME nextPos, "non-zero second TAR EOA block")
                          else ()
                        end
                    else ()
                  val () =
                    if not (#allowTrailingBytes lims) then
                      let
                        fun checkZeroRest p =
                          if IntInf.>= (p, rawSize) then ()
                          else
                            let
                              val rem = IntInf.- (rawSize, p)
                              val take = if IntInf.< (rem, IntInf.fromInt 65536) then IntInf.toInt rem else 65536
                              val ch = ByteSource.readExact (rawSrc, p, take)
                              fun allZ i =
                                if i >= take then true
                                else if Word8Vector.sub (ch, i) <> 0w0 then false
                                else allZ (i + 1)
                            in
                              if allZ 0 then checkZeroRest (IntInf.+ (p, IntInf.fromInt take))
                              else raiseErr (CorruptHeader, NONE, SOME p, "non-zero trailing bytes after TAR EOA")
                            end
                      in
                        checkZeroRest nextPos
                      end
                    else ()
                in
                  ()
                end
            | TarFormat.PaxGlobalBlock {size} =>
                let
                  val (payload, afterPos) = readMetaPayload (nextPos, size, "PAX global header")
                  val recs =
                    TarFormat.parsePaxRecords {data = payload, maxRecords = #maxPaxRecords lims}
                    handle ex => mapFormatError (SOME nextPos, NONE) ex
                  val () = sawGlobal := true
                  val () = mergeGlobalPax (recs, nextPos)
                in
                  scan (afterPos, idx, localPaxRev, localPaxCount, metaRun, longName, longLink, pendingStart)
                end
            | TarFormat.PaxLocalBlock {size} =>
                let
                  val () =
                    if metaRun >= 64 then
                      raiseErr (HeaderLimitExceeded, NONE, SOME pos, "too many consecutive TAR metadata blocks")
                    else ()
                  val (payload, afterPos) = readMetaPayload (nextPos, size, "PAX extended header")
                  val recs =
                    TarFormat.parsePaxRecords {data = payload, maxRecords = #maxPaxRecords lims}
                    handle ex => mapFormatError (SOME nextPos, NONE) ex
                  val newCnt = localPaxCount + List.length recs
                  val () =
                    if newCnt > #maxPaxRecords lims then
                      raiseErr (HeaderLimitExceeded, NONE, SOME nextPos,
                                "cumulative local PAX records exceed maxPaxRecords")
                    else ()
                in
                  scan (afterPos, idx, List.revAppend (recs, localPaxRev), newCnt, metaRun + 1,
                        longName, longLink, SOME startOff)
                end
            | TarFormat.GnuLongNameBlock {size} =>
                let
                  val () =
                    if metaRun >= 64 then
                      raiseErr (HeaderLimitExceeded, NONE, SOME pos, "too many consecutive TAR metadata blocks")
                    else ()
                  val (payload, afterPos) = readMetaPayload (nextPos, size, "GNU longname header")
                in
                  scan (afterPos, idx, localPaxRev, localPaxCount, metaRun + 1,
                        SOME (trimTrailingNuls payload), longLink, SOME startOff)
                end
            | TarFormat.GnuLongLinkBlock {size} =>
                let
                  val () =
                    if metaRun >= 64 then
                      raiseErr (HeaderLimitExceeded, NONE, SOME pos, "too many consecutive TAR metadata blocks")
                    else ()
                  val (payload, afterPos) = readMetaPayload (nextPos, size, "GNU longlink header")
                in
                  scan (afterPos, idx, localPaxRev, localPaxCount, metaRun + 1,
                        longName, SOME (trimTrailingNuls payload), SOME startOff)
                end
            | TarFormat.EntryBlock {header = baseHdr, oldGnuSparse, oldGnuSparseExtended, oldGnuRealSize} =>
                let
                  val () =
                    case #maxEntries lims of
                      SOME m =>
                        if idx >= m then
                          raiseErr (EntryLimitExceeded, SOME (#name baseHdr), SOME pos, "TAR entry count exceeds maxEntries")
                        else ()
                    | NONE => ()

                  (* Read chained OldGNU sparse extension blocks if isextended != 0. *)
                  fun readOldExt (p, ext, accRev) =
                    if not ext then (List.rev accRev, p)
                    else if List.length accRev > #maxSparseEntries lims then
                      raiseErr (HeaderLimitExceeded, SOME (#name baseHdr), SOME p, "OldGNU sparse entries exceed maxSparseEntries")
                    else if IntInf.> (IntInf.+ (p, IntInf.fromInt 512), rawSize) then
                      raiseErr (Truncated, SOME (#name baseHdr), SOME p, "truncated OldGNU sparse extension block")
                    else
                      let
                        val eb = ByteSource.readExact (rawSrc, p, 512)
                        val {entries = more, extended} =
                          TarFormat.parseOldGnuSparseExt eb handle ex => mapFormatError (SOME p, SOME (#name baseHdr)) ex
                      in
                        readOldExt (IntInf.+ (p, IntInf.fromInt 512), extended, List.revAppend (more, accRev))
                      end

                  val (allOldSparse, afterExtPos) = readOldExt (nextPos, oldGnuSparseExtended, List.rev oldGnuSparse)

                  val (hdr0, {isPaxSparse10}) =
                    TarFormat.applyMetadata {
                      base = baseHdr,
                      globalPax = !globalPaxList,
                      localPax = List.rev localPaxRev,
                      longName = longName,
                      longLink = longLink,
                      oldGnuSparse = allOldSparse,
                      oldGnuRealSize = oldGnuRealSize,
                      maxSparseEntries = #maxSparseEntries lims
                    } handle ex => mapFormatError (SOME pos, SOME (#name baseHdr)) ex

                  val rawPhys = #physicalSize hdr0
                  val rawDataEnd = IntInf.+ (afterExtPos, TarFormat.padToBlock rawPhys)
                  val () =
                    if IntInf.> (rawDataEnd, rawSize) then
                      raiseErr (Truncated, SOME (#name hdr0), SOME afterExtPos, "truncated TAR entry data")
                    else ()

                  val (finalHdr, finalDataOff) =
                    if isPaxSparse10 then
                      let
                        val (spEntries, mapPrefixLen) = readPaxSparse10At (afterExtPos, rawPhys, #name hdr0)
                        val dataPhys = IntInf.- (rawPhys, IntInf.fromInt mapPrefixLen)
                        val () =
                          TarFormat.validateSparseMap {
                            entries = spEntries,
                            realSize = #size hdr0,
                            physicalSize = dataPhys,
                            maxEntries = #maxSparseEntries lims
                          } handle ex => mapFormatError (SOME afterExtPos, SOME (#name hdr0)) ex
                        val hdr' : TarFormat.header = {
                          format = #format hdr0,
                          entryType = #entryType hdr0,
                          name = #name hdr0,
                          linkName = #linkName hdr0,
                          mode = #mode hdr0,
                          uid = #uid hdr0,
                          gid = #gid hdr0,
                          uname = #uname hdr0,
                          gname = #gname hdr0,
                          size = #size hdr0,
                          physicalSize = dataPhys,
                          mtime = #mtime hdr0,
                          atime = #atime hdr0,
                          ctime = #ctime hdr0,
                          devMajor = #devMajor hdr0,
                          devMinor = #devMinor hdr0,
                          sparseMap = SOME spEntries,
                          xattrs = #xattrs hdr0,
                          paxRecords = #paxRecords hdr0
                        }
                      in
                        (hdr', IntInf.+ (afterExtPos, IntInf.fromInt mapPrefixLen))
                      end
                    else (hdr0, afterExtPos)

                  val logSz = #size finalHdr
                  val () =
                    case #maxEntryUncompressed lims of
                      SOME m =>
                        if IntInf.> (logSz, m) then
                          raiseErr (OutputLimitExceeded, SOME (#name finalHdr), SOME pos,
                                    "TAR entry logical size exceeds maxEntryUncompressed")
                        else ()
                    | NONE => ()
                  val () = totalLogical := IntInf.+ (!totalLogical, logSz)
                  val () =
                    case #maxTotalUncompressed lims of
                      SOME m =>
                        if IntInf.> (!totalLogical, m) then
                          raiseErr (OutputLimitExceeded, SOME (#name finalHdr), SOME pos,
                                    "TAR total logical size exceeds maxTotalUncompressed")
                        else ()
                    | NONE => ()
                  val () =
                    if not (#allowDuplicateNames lims) then
                      if StringSet.member (!seenNames, #name finalHdr) then
                        raiseErr (DuplicateEntry, SOME (#name finalHdr), SOME pos,
                                  "duplicate TAR entry name: " ^ #name finalHdr)
                      else seenNames := StringSet.add (!seenNames, #name finalHdr)
                    else ()

                  val ent : entry = {
                    index = idx,
                    headerOffset = startOff,
                    dataOffset = finalDataOff,
                    header = finalHdr,
                    name = #name finalHdr,
                    entryType = #entryType finalHdr,
                    linkName = #linkName finalHdr,
                    mode = #mode finalHdr,
                    uid = #uid finalHdr,
                    gid = #gid finalHdr,
                    uname = #uname finalHdr,
                    gname = #gname finalHdr,
                    size = #size finalHdr,
                    physicalSize = #physicalSize finalHdr,
                    mtime = #mtime finalHdr,
                    atime = #atime finalHdr,
                    ctime = #ctime finalHdr,
                    devMajor = #devMajor finalHdr,
                    devMinor = #devMinor finalHdr,
                    sparseMap = #sparseMap finalHdr,
                    xattrs = #xattrs finalHdr,
                    paxRecords = #paxRecords finalHdr
                  }
                  val () = entriesAcc := ent :: !entriesAcc
                in
                  scan (rawDataEnd, idx + 1, [], 0, 0, NONE, NONE, NONE)
                end
          end

      val () = scan (IntInf.fromInt 0, 0, [], 0, 0, NONE, NONE, NONE)
      val entryList = List.rev (!entriesAcc)
      val nameMap =
        List.foldr (fn (e : entry, m) =>
          let val prev = case StringMap.find (m, #name e) of SOME xs => xs | NONE => []
          in StringMap.insert (m, #name e, e :: prev) end) StringMap.empty entryList
    in
      {rawSrc = rawSrc,
       ownedOuterSrc = ownedOuter,
       comp = comp,
       limits = lims,
       entriesVec = Vector.fromList entryList,
       nameMap = nameMap,
       hasGlobal = !sawGlobal,
       eoaPos = !eoaPosRef}
    end

  fun openBytesWith opts data = openSource opts (ByteSource.fromBytes data)
  fun openBytes data = openBytesWith defaultReadOptions data

  fun openFileWith opts path =
    let
      val src = ByteSource.fromFile path handle ex => mapFormatError (NONE, NONE) ex
    in
      openSource opts src
      handle ex => (ByteSource.close src handle _ => (); raise ex)
    end

  fun openFile path = openFileWith defaultReadOptions path

  fun close (a : archive) : unit =
    (ByteSource.close (#rawSrc a) handle _ => ();
     case #ownedOuterSrc a of
       SOME s => (ByteSource.close s handle _ => ())
     | NONE => ())

  fun withArchiveWith opts path f =
    let
      val a = openFileWith opts path
      val res = f a handle ex => (close a; raise ex)
    in
      close a; res
    end

  fun withArchive path f = withArchiveWith defaultReadOptions path f

  fun compression (a : archive) = #comp a
  fun hasGlobalPax (a : archive) = #hasGlobal a
  fun eoaOffset (a : archive) = #eoaPos a
  fun uncompressedSize (a : archive) = ByteSource.size (#rawSrc a)
  fun entryCount (a : archive) = Vector.length (#entriesVec a)
  fun entries (a : archive) = Vector.foldr (op ::) [] (#entriesVec a)

  fun entryAt (a : archive, i : int) : entry =
    if i < 0 orelse i >= Vector.length (#entriesVec a) then
      raiseErr (CorruptHeader, NONE, NONE, "TAR entry index out of range")
    else Vector.sub (#entriesVec a, i)

  fun findAll (a : archive, name : string) : entry list =
    case StringMap.find (#nameMap a, name) of SOME xs => xs | NONE => []

  fun find (a : archive, name : string) : entry option =
    let
      fun last [] = NONE
        | last [x] = SOME x
        | last (_ :: xs) = last xs
    in
      last (findAll (a, name))
    end

  fun validate (a : archive) : validation_report =
    let
      val issues = ref ([] : validation_issue list)
      fun addIssue (sev, k, nm, msg) =
        issues := {severity = sev, kind = k, entry = SOME nm, message = msg} :: !issues
      val seen = ref StringSet.empty
      val seenColl = ref StringSet.empty
      val () =
        Vector.app (fn e =>
          let
            val nm = #name e
            val key = ArchivePath.collisionKey nm
            val isExactDup = StringSet.member (!seen, nm)
            val () =
              if isExactDup then
                addIssue (SeverityWarning, DuplicateEntry, nm, "duplicate entry name")
              else seen := StringSet.add (!seen, nm)
            val () =
              if not isExactDup andalso key <> "" andalso StringSet.member (!seenColl, key) then
                addIssue (SeverityWarning, DuplicateEntry, nm, "case- or path-colliding entry name")
              else if key <> "" then seenColl := StringSet.add (!seenColl, key)
              else ()
            val () =
              if #entryType e = TarFormat.TypeDirectory andalso TarFormat.isRootDotPath nm then ()
              else
                case ArchivePath.validateSafePath nm of
                  ArchivePath.SafePath _ => ()
                | ArchivePath.UnsafePath iss =>
                    addIssue (SeverityError, UnsafePath iss, nm, "unsafe TAR member path")
            val () =
              case #entryType e of
                TarFormat.TypeSymlink =>
                  if ArchivePath.isSafeRelativeSymlinkTarget {entryPath = nm, linkTarget = #linkName e} then ()
                  else addIssue (SeverityWarning, UnsafePath ArchivePath.ParentTraversal, nm,
                                 "symlink target escapes archive root")
              | TarFormat.TypeHardlink =>
                  (case ArchivePath.validateSafePath (#linkName e) of
                     ArchivePath.SafePath _ => ()
                   | ArchivePath.UnsafePath iss =>
                       addIssue (SeverityError, UnsafePath iss, nm, "unsafe hardlink target path"))
              | TarFormat.TypeCharDev =>
                  addIssue (SeverityWarning, UnsupportedFeature "char-device", nm, "character device entry")
              | TarFormat.TypeBlockDev =>
                  addIssue (SeverityWarning, UnsupportedFeature "block-device", nm, "block device entry")
              | TarFormat.TypeFifo =>
                  addIssue (SeverityWarning, UnsupportedFeature "fifo", nm, "FIFO special entry")
              | _ => ()
          in () end) (#entriesVec a)
      val list = List.rev (!issues)
      val ok = not (List.exists (fn i => #severity i = SeverityError) list)
    in
      {valid = ok, issues = list}
    end

  fun modeString (et : TarFormat.entry_type, m : Word32.word) : string =
    let
      val tc =
        case et of
          TarFormat.TypeDirectory => #"d"
        | TarFormat.TypeSymlink => #"l"
        | TarFormat.TypeHardlink => #"h"
        | TarFormat.TypeCharDev => #"c"
        | TarFormat.TypeBlockDev => #"b"
        | TarFormat.TypeFifo => #"p"
        | _ => #"-"
      fun bit (mask, ch) = if Word32.andb (m, mask) <> 0w0 then ch else #"-"
    in
      String.implode [
        tc,
        bit (0wx0100, #"r"), bit (0wx0080, #"w"), bit (0wx0040, #"x"),
        bit (0wx0020, #"r"), bit (0wx0010, #"w"), bit (0wx0008, #"x"),
        bit (0wx0004, #"r"), bit (0wx0002, #"w"), bit (0wx0001, #"x")
      ]
    end

  fun toPretty (a : archive) : unit Pretty.doc =
    let
      val lines =
        List.map (fn e =>
          let
            val owner =
              (if #uname e <> "" then #uname e else ArchivePretty.fmtIntInf (#uid e)) ^ "/" ^
              (if #gname e <> "" then #gname e else ArchivePretty.fmtIntInf (#gid e))
            val suffix =
              case #entryType e of
                TarFormat.TypeSymlink => " -> " ^ #linkName e
              | TarFormat.TypeHardlink => " link to " ^ #linkName e
              | _ => ""
            val line =
              modeString (#entryType e, #mode e) ^ " " ^
              ArchivePretty.padLeft (12, owner) ^ " " ^
              ArchivePretty.padLeft (10, ArchivePretty.fmtIntInf (#size e)) ^ " " ^
              ArchivePretty.fmtInstant (#mtime e) ^ " " ^
              #name e ^ suffix
          in
            Pretty.text line
          end) (entries a)
    in
      ArchivePretty.joinLines lines
    end

  fun formatListing (a : archive) : string =
    ArchivePretty.render80 (toPretty a)

  (* ---- Reading & Streaming Entry Payloads ---- *)

  val zeroChunk64K : Word8Vector.vector = Word8Vector.tabulate (65536, fn _ => 0w0)

  fun emitZeros (count : IntInf.int, emit : Word8VectorSlice.slice -> unit) : unit =
    if IntInf.<= (count, IntInf.fromInt 0) then ()
    else
      let
        val take = if IntInf.< (count, IntInf.fromInt 65536) then IntInf.toInt count else 65536
      in
        emit (Word8VectorSlice.slice (zeroChunk64K, 0, SOME take));
        emitZeros (IntInf.- (count, IntInf.fromInt take), emit)
      end

  fun streamRange (src : ByteSource.source, off : IntInf.int, len : IntInf.int,
                   emit : Word8VectorSlice.slice -> unit) : unit =
    if IntInf.<= (len, IntInf.fromInt 0) then ()
    else
      let
        val take = if IntInf.< (len, IntInf.fromInt 65536) then IntInf.toInt len else 65536
        val v = ByteSource.readExact (src, off, take)
      in
        emit (Word8VectorSlice.full v);
        streamRange (src, IntInf.+ (off, IntInf.fromInt take), IntInf.- (len, IntInf.fromInt take), emit)
      end

  fun streamRawPayload (a : archive, e : entry, emit : Word8VectorSlice.slice -> unit) : unit =
    streamRange (#rawSrc a, #dataOffset e, #physicalSize e, emit)
    handle ex => mapFormatError (SOME (#dataOffset e), SOME (#name e)) ex

  fun streamEntry (a : archive, e : entry, emit : Word8VectorSlice.slice -> unit) : unit =
    let
      val logSz = #size e
      val () =
        case #maxEntryUncompressed (#limits a) of
          SOME m =>
            if IntInf.> (logSz, m) then
              raiseErr (OutputLimitExceeded, SOME (#name e), SOME (#dataOffset e),
                        "TAR entry exceeds maxEntryUncompressed")
            else ()
        | NONE => ()
    in
      case #sparseMap e of
        NONE => streamRawPayload (a, e, emit)
      | SOME spans =>
          let
            fun walk ([], logPos, _) =
                  emitZeros (IntInf.- (logSz, logPos), emit)
              | walk ({offset, length} :: rest, logPos, physPos) =
                  (emitZeros (IntInf.- (offset, logPos), emit);
                   streamRange (#rawSrc a, physPos, length, emit);
                   walk (rest, IntInf.+ (offset, length), IntInf.+ (physPos, length)))
          in
            walk (spans, IntInf.fromInt 0, #dataOffset e)
            handle ex => mapFormatError (SOME (#dataOffset e), SOME (#name e)) ex
          end
    end

  fun readEntry (a : archive, e : entry) : Word8Vector.vector =
    let
      val logSz = #size e
      val () =
        case #maxEntryUncompressed (#limits a) of
          SOME m =>
            if IntInf.> (logSz, m) then
              raiseErr (OutputLimitExceeded, SOME (#name e), SOME (#dataOffset e),
                        "TAR entry exceeds maxEntryUncompressed")
            else ()
        | NONE => ()
      val initCap = if IntInf.< (logSz, IntInf.fromInt 65536) then IntInf.toInt logSz else 65536
      val buf = ByteBuf.new initCap
      val () = streamEntry (a, e, fn sl => ByteBuf.pushSlice (buf, sl))
    in
      ByteBuf.toVector buf
    end

  fun readEntryText (a : archive, e : entry) : string =
    let
      val v = readEntry (a, e)
      val s = Byte.bytesToString v
    in
      if Utf8.isValid s then s
      else raiseErr (CorruptHeader, SOME (#name e), SOME (#dataOffset e), "entry payload is not valid UTF-8")
    end

  fun verifyAll (a : archive) : validation_issue list =
    let
      val issues = ref ([] : validation_issue list)
      val () =
        Vector.app (fn e =>
          (streamEntry (a, e, fn _ => ())
           handle TarError {kind, entry, message, ...} =>
             issues := {severity = SeverityError, kind = kind, entry = entry, message = message} :: !issues))
          (#entriesVec a)
    in
      List.rev (!issues)
    end

  (* ---- One-Shot Archive Creation ---- *)

  fun canonicalMode (et : TarFormat.entry_type) : Word32.word =
    case et of
      TarFormat.TypeDirectory => 0wx01ED (* 0o755 *)
    | TarFormat.TypeSymlink => 0wx01FF   (* 0o777 *)
    | _ => 0wx01A4                       (* 0o644 *)

  fun buildFormatHeader (opts : write_options, eh : entry_header, physSize : IntInf.int, logSize : IntInf.int,
                         sparse : TarFormat.sparse_entry list option) : TarFormat.header =
    let
      val repro = #reproducible opts
      val fmt = if repro then TarFormat.FormatPax else #format opts
      val mtime =
        case #fixedTime opts of
          SOME t => t
        | NONE =>
            if repro then DateTime.unixEpochInstant
            else (case #mtime eh of SOME t => t | NONE => DateTime.unixEpochInstant)
      val mode =
        if repro then canonicalMode (#entryType eh)
        else (case #mode eh of SOME m => m | NONE => canonicalMode (#entryType eh))
      val uid = if repro then IntInf.fromInt 0 else (case #uid eh of SOME u => u | NONE => IntInf.fromInt 0)
      val gid = if repro then IntInf.fromInt 0 else (case #gid eh of SOME g => g | NONE => IntInf.fromInt 0)
      val uname = if repro then "" else #uname eh
      val gname = if repro then "" else #gname eh
    in
      {format = fmt,
       entryType = #entryType eh,
       name = #name eh,
       linkName = #linkName eh,
       mode = mode,
       uid = uid,
       gid = gid,
       uname = uname,
       gname = gname,
       size = logSize,
       physicalSize = physSize,
       mtime = mtime,
       atime = if repro then NONE else #atime eh,
       ctime = if repro then NONE else #ctime eh,
       devMajor = #devMajor eh,
       devMinor = #devMinor eh,
       sparseMap = sparse,
       xattrs = #xattrs eh,
       paxRecords = #paxRecords eh}
    end

  fun createToSink (opts : write_options) (sink : ByteSink.sink) (specs : entry_spec list) : unit =
    let
      val ordered =
        if #sortEntries opts orelse #reproducible opts then
          ListSort.sort (fn (a : entry_spec, b : entry_spec) => String.compare (#name (#header a), #name (#header b))) specs
        else specs
      val fmt = if #reproducible opts then TarFormat.FormatPax else #format opts
      val enc = TarCodec.newEncoder (#compression opts)
      fun emitRaw v =
        if Word8Vector.length v = 0 then ()
        else
          let val c = TarCodec.encodeChunk (enc, Word8VectorSlice.full v)
          in if Word8Vector.length c > 0 then ByteSink.writeBytes (sink, c) else () end
      val () =
        List.app (fn {header = eh, data} =>
          let
            val hasData = TarFormat.hasPayloadData (#entryType eh)
            val sz = if hasData then IntInf.fromInt (Word8Vector.length data) else IntInf.fromInt 0
            val fh = buildFormatHeader (opts, eh, sz, sz, NONE)
            val hdrBytes =
              TarFormat.encodeHeaderBlocks {format = fmt, header = fh}
              handle ex => mapFormatError (NONE, SOME (#name eh)) ex
            val () = emitRaw hdrBytes
          in
            if hasData andalso Word8Vector.length data > 0 then
              let
                val () = emitRaw data
                val rem = Word8Vector.length data mod 512
              in
                if rem <> 0 then
                  emitRaw (Word8VectorSlice.vector (Word8VectorSlice.slice (zeroChunk64K, 0, SOME (512 - rem))))
                else ()
              end
            else ()
          end) ordered
      val () = emitRaw TarFormat.endOfArchiveBlocks
      val tail = TarCodec.finishEncode enc
      val () = if Word8Vector.length tail > 0 then ByteSink.writeBytes (sink, tail) else ()
    in
      ()
    end

  fun createBytes opts specs =
    let
      val (sink, finish) = ByteSink.toBytes ()
      val () = createToSink opts sink specs
      val () = ByteSink.close sink
    in
      finish ()
    end

  fun createFile opts path specs =
    FileIo.withAtomicFile path (fn sink => createToSink opts sink specs)
    handle ex => mapFormatError (NONE, NONE) ex
end
