(* Microsoft [MS-CFB] OLE2 Compound File Binary Format (v3 & v4)
   (docs/plans/lib/ooxml.md, M3).

   Implements: OPC_CFB *)
structure OpcCfb :> OPC_CFB =
struct
  datatype version = V3 | V4
  datatype entry_kind = RootStorage | Storage | Stream
  type clsid = Word8Vector.vector

  type dir_entry = {
    path : string,
    name : string,
    kind : entry_kind,
    size : IntInf.int,
    clsid : clsid,
    stateBits : Word32.word,
    ctime : DateTime.instant option,
    mtime : DateTime.instant option
  }

  type limits = {
    maxEntries : int,
    maxStreamBytes : IntInf.int,
    maxTotalBytes : IntInf.int,
    maxFatChainSteps : int
  }

  val defaultLimits : limits = {
    maxEntries = 16384,
    maxStreamBytes = IntInf.fromInt (256 * 1024 * 1024),
    maxTotalBytes = IntInf.fromInt (512 * 1024 * 1024),
    maxFatChainSteps = 262144
  }

  datatype error_kind =
      NotACfb
    | Truncated
    | CorruptHeader
    | CorruptFat
    | CorruptDirectory
    | CycleDetected
    | LimitExceeded
    | StreamNotFound
    | IoError

  exception CfbError of {kind : error_kind, message : string}

  fun fail (k, msg) = raise CfbError {kind = k, message = msg}

  val magicBytes : Word8Vector.vector =
    Word8Vector.fromList [0wxD0, 0wxCF, 0wx11, 0wxE0, 0wxA1, 0wxB1, 0wx1A, 0wxE1]

  val zeroClsid : clsid = Word8Vector.tabulate (16, fn _ => 0w0)

  val MAXREGSECT : Word32.word = 0wxFFFFFFFA
  val DIFSECT    : Word32.word = 0wxFFFFFFFC
  val FATSECT    : Word32.word = 0wxFFFFFFFD
  val ENDOFCHAIN : Word32.word = 0wxFFFFFFFE
  val FREESECT   : Word32.word = 0wxFFFFFFFF
  val NOSTREAM   : Word32.word = 0wxFFFFFFFF

  fun isCfb (bv : Word8Vector.vector) : bool =
    Word8Vector.length bv >= 8
    andalso List.all (fn i => Word8Vector.sub (bv, i) = Word8Vector.sub (magicBytes, i)) [0, 1, 2, 3, 4, 5, 6, 7]

  fun normPath (p : string) : string =
    let
      val s = String.map (fn #"\\" => #"/" | c => c) p
      val segs = List.filter (fn seg => String.size seg > 0) (String.fields (fn c => c = #"/") s)
    in
      String.concatWith "/" segs
    end

  fun pathKey (p : string) : string = Ascii.toLower (normPath p)

  fun decodeFiletime (v : Word8Vector.vector, off : int) : DateTime.instant option =
    let val ticks = Binary.getU64LE (v, off)
    in
      if ticks = IntInf.fromInt 0 then NONE
      else SOME (ArchiveTime.ntfsTicksToInstant ticks) handle _ => NONE
    end

  fun encodeFiletime (instOpt : DateTime.instant option) : IntInf.int =
    case instOpt of
      NONE => IntInf.fromInt 0
    | SOME inst => ArchiveTime.instantToNtfsTicks inst

  type raw_dir = {
    did : int,
    name : string,
    kind : entry_kind,
    leftSid : Word32.word,
    rightSid : Word32.word,
    childSid : Word32.word,
    clsid : clsid,
    stateBits : Word32.word,
    ctime : DateTime.instant option,
    mtime : DateTime.instant option,
    startSect : Word32.word,
    size : IntInf.int
  }

  type entry_rec = {
    info : dir_entry,
    startSect : Word32.word,
    useMini : bool
  }

  type cfb = {
    src : ByteSource.source,
    closed : bool ref,
    totalRead : IntInf.int ref,
    limits : limits,
    version : version,
    sectorSize : int,
    miniSectorSize : int,
    miniCutoff : IntInf.int,
    fat : Word32.word vector,
    miniFat : Word32.word vector,
    miniStreamSectors : int vector,
    miniStreamSize : IntInf.int,
    entryList : entry_rec list,
    entryMap : entry_rec StringMap.map,
    validationNotes : string list
  }

  fun readSector (src : ByteSource.source, sectorSize : int, secIdx : int) : Word8Vector.vector =
    let
      val off = IntInf.* (IntInf.+ (IntInf.fromInt secIdx, IntInf.fromInt 1), IntInf.fromInt sectorSize)
      val fileSz = ByteSource.size src
    in
      if IntInf.< (off, IntInf.fromInt 0) orelse IntInf.>= (off, fileSz) then
        fail (Truncated, "CFB sector " ^ Int.toString secIdx ^ " lies past end of file")
      else
        let
          val avail = IntInf.min (IntInf.fromInt sectorSize, IntInf.- (fileSz, off))
          val raw = ByteSource.readExact (src, off, IntInf.toInt avail)
        in
          if Word8Vector.length raw = sectorSize then raw
          else Word8Vector.tabulate (sectorSize, fn i =>
            if i < Word8Vector.length raw then Word8Vector.sub (raw, i) else 0w0)
        end
        handle IO.Io {name, ...} => fail (IoError, "I/O error on " ^ name)
             | OS.SysErr (msg, _) => fail (IoError, msg)
    end

  fun followChain (fat : Word32.word vector, start : Word32.word, maxSteps : int) : int list =
    if start = ENDOFCHAIN orelse start = FREESECT then []
    else
      let
        val fatLen = Vector.length fat
        fun loop (cur : Word32.word, steps : int, visited : IntSet.set, acc : int list) : int list =
          if cur = ENDOFCHAIN then List.rev acc
          else if steps >= maxSteps then
            fail (LimitExceeded, "CFB FAT chain exceeded maxFatChainSteps")
          else if Word32.> (cur, MAXREGSECT) then
            fail (CorruptFat, "CFB FAT chain points to special sector 0x" ^ Word32.toString cur)
          else
            let
              val idx =
                case Binary.u32ToInt cur of
                  SOME i => i
                | NONE => fail (CorruptFat, "CFB sector index exceeds int range")
            in
              if idx < 0 orelse idx >= fatLen then
                fail (CorruptFat, "CFB sector index " ^ Int.toString idx ^ " out of FAT bounds (" ^ Int.toString fatLen ^ ")")
              else if IntSet.member (visited, idx) then
                fail (CycleDetected, "cyclic CFB FAT chain detected at sector " ^ Int.toString idx)
              else
                loop (Vector.sub (fat, idx), steps + 1, IntSet.add (visited, idx), idx :: acc)
            end
      in
        loop (start, 0, IntSet.empty, [])
      end

  fun decodeUtf16LeName (raw : Word8Vector.vector, off : int, byteLen : int) : string =
    let
      val () =
        if byteLen < 2 orelse byteLen > 64 orelse byteLen mod 2 <> 0 then
          fail (CorruptDirectory, "invalid CFB directory entry name byte length " ^ Int.toString byteLen)
        else if Word8Vector.sub (raw, off + byteLen - 2) <> 0w0
                orelse Word8Vector.sub (raw, off + byteLen - 1) <> 0w0 then
          fail (CorruptDirectory, "CFB directory entry name is not NUL-terminated")
        else ()
      val usable = byteLen - 2
      fun checkNoInnerNul i =
        if i >= usable then ()
        else if Word8Vector.sub (raw, off + i) = 0w0 andalso Word8Vector.sub (raw, off + i + 1) = 0w0 then
          fail (CorruptDirectory, "CFB directory entry name contains embedded NUL")
        else checkNoInnerNul (i + 2)
      val () = checkNoInnerNul 0
      val slice = Word8VectorSlice.slice (raw, off, SOME usable)
      val nm = Encoding.decodeBytesWith (Encoding.Utf16LE, Encoding.Replace, Word8VectorSlice.vector slice)
      val () =
        if String.size nm = 0 then
          fail (CorruptDirectory, "CFB directory entry name is empty")
        else if CharVector.exists (fn c => c = #"/" orelse c = #"\\") nm then
          fail (CorruptDirectory, "CFB directory entry name contains forbidden path separator")
        else ()
    in
      nm
    end

  datatype walk_item =
      WalkNode of string * Word32.word
    | EmitNode of string * raw_dir

  fun openSource (lim : limits) (src : ByteSource.source) : cfb =
    let
      val totalSz = ByteSource.size src
      val () =
        if IntInf.< (totalSz, IntInf.fromInt 512) then fail (Truncated, "CFB file shorter than 512-byte header")
        else ()
      val hdr =
        ByteSource.readExact (src, IntInf.fromInt 0, 512)
        handle IO.Io {name, ...} => fail (IoError, "I/O error on " ^ name)
             | OS.SysErr (msg, _) => fail (IoError, msg)
      val () = if not (isCfb hdr) then fail (NotACfb, "missing OLE2 CFB header signature") else ()
      val majorVer = Binary.getU16LE (hdr, 26)
      val byteOrder = Binary.getU16LE (hdr, 28)
      val sectorShift = Binary.getU16LE (hdr, 30)
      val miniSectorShift = Binary.getU16LE (hdr, 32)
      val () =
        if byteOrder <> 0xFFFE then fail (CorruptHeader, "invalid CFB byte-order marker")
        else if miniSectorShift <> 6 then fail (CorruptHeader, "CFB mini-sector shift must be 6")
        else ()
      val (ver, sectorSize) =
        case (majorVer, sectorShift) of
          (3, 9) => (V3, 512)
        | (4, 12) => (V4, 4096)
        | _ => fail (CorruptHeader, "unsupported CFB version/sectorShift " ^ Int.toString majorVer ^ "/" ^ Int.toString sectorShift)
      val numFatSects = Binary.getU32LE (hdr, 44)
      val () =
        if numFatSects = 0w0 then fail (CorruptHeader, "CFB header declares zero FAT sectors")
        else ()
      val firstDirSect = Binary.getU32LE (hdr, 48)
      val miniCutoffRaw = Binary.getU32LE (hdr, 56)
      val () =
        if miniCutoffRaw <> 0wx00001000 then
          fail (CorruptHeader, "CFB mini-stream cutoff must be 4096 (0x1000)")
        else ()
      val miniCutoff = IntInf.fromInt 4096
      val firstMiniFatSect = Binary.getU32LE (hdr, 60)
      val numMiniFatSects = Binary.getU32LE (hdr, 64)
      val firstDifatSect = Binary.getU32LE (hdr, 68)
      val numDifatSects = Binary.getU32LE (hdr, 72)

      val entriesPerSector = sectorSize div 4
      val maxFatEntries = #maxFatChainSteps lim
      val maxFatLimitInf = IntInf.* (IntInf.fromInt maxFatEntries, IntInf.fromInt 4)
      val () =
        if IntInf.< (maxFatLimitInf, IntInf.fromInt 0) then
          fail (LimitExceeded, "invalid negative maxFatChainSteps")
        else ()

      (* Build DIFAT list of FAT sector locations with incremental limit enforcement *)
      val fatSectsRev = ref ([] : int list)
      val fatSectCount = ref 0
      fun pushFatSect (idx : int) =
        let
          val nextCount = !fatSectCount + 1
          val nextEntriesInf = IntInf.* (IntInf.fromInt nextCount, IntInf.fromInt entriesPerSector)
        in
          if IntInf.> (nextEntriesInf, maxFatLimitInf)
             orelse IntInf.> (nextEntriesInf, IntInf.fromInt Array.maxLen) then
            fail (LimitExceeded, "CFB FAT size exceeds limit")
          else
            (fatSectCount := nextCount;
             fatSectsRev := idx :: !fatSectsRev)
        end

      fun readInlineDifat i =
        if i >= 109 then ()
        else
          let val s = Binary.getU32LE (hdr, 76 + i * 4)
          in
            if s = FREESECT orelse s = ENDOFCHAIN then readInlineDifat (i + 1)
            else if Word32.> (s, MAXREGSECT) then fail (CorruptFat, "invalid DIFAT entry")
            else
              (case Binary.u32ToInt s of
                 SOME idx => (pushFatSect idx; readInlineDifat (i + 1))
               | NONE => fail (CorruptFat, "DIFAT sector index out of range"))
          end
      val () = readInlineDifat 0

      (* Follow chained DIFAT sectors if any *)
      val difatEntriesPerSector = (sectorSize div 4) - 1
      val difatVisited = ref IntSet.empty
      fun followDifat (cur : Word32.word, rem : Word32.word, steps : int) =
        if cur = ENDOFCHAIN orelse cur = FREESECT orelse rem = 0w0 then ()
        else if steps >= #maxFatChainSteps lim then
          fail (LimitExceeded, "CFB DIFAT chain exceeded maxFatChainSteps")
        else if Word32.> (cur, MAXREGSECT) then fail (CorruptFat, "invalid DIFAT chain pointer")
        else
          let
            val idx = case Binary.u32ToInt cur of SOME i => i | NONE => fail (CorruptFat, "DIFAT sector overflow")
          in
            if IntSet.member (!difatVisited, idx) then
              fail (CycleDetected, "cyclic DIFAT sector chain at " ^ Int.toString idx)
            else
              let
                val () = difatVisited := IntSet.add (!difatVisited, idx)
                val sec = readSector (src, sectorSize, idx)
                fun scan j =
                  if j >= difatEntriesPerSector then ()
                  else
                    let val s = Binary.getU32LE (sec, j * 4)
                    in
                      if s = FREESECT orelse s = ENDOFCHAIN then scan (j + 1)
                      else if Word32.> (s, MAXREGSECT) then fail (CorruptFat, "invalid chained DIFAT entry")
                      else
                        (case Binary.u32ToInt s of
                           SOME si => (pushFatSect si; scan (j + 1))
                         | NONE => fail (CorruptFat, "chained DIFAT sector overflow"))
                    end
                val () = scan 0
                val next = Binary.getU32LE (sec, difatEntriesPerSector * 4)
              in
                followDifat (next, Word32.- (rem, 0w1), steps + 1)
              end
          end
      val () = followDifat (firstDifatSect, numDifatSects, 0)

      val fatSectList = List.rev (!fatSectsRev)
      (* Reject duplicate FAT sector pointers after limit checks *)
      val () =
        let
          fun checkUnique ([], _) = ()
            | checkUnique (s :: rest, seen) =
                if IntSet.member (seen, s) then
                  fail (CorruptFat, "duplicate FAT sector " ^ Int.toString s ^ " in DIFAT")
                else checkUnique (rest, IntSet.add (seen, s))
        in checkUnique (fatSectList, IntSet.empty) end

      val totalFatEntriesInf = IntInf.* (IntInf.fromInt (length fatSectList), IntInf.fromInt entriesPerSector)
      val () =
        if IntInf.> (totalFatEntriesInf, maxFatLimitInf)
           orelse IntInf.> (totalFatEntriesInf, IntInf.fromInt Array.maxLen) then
          fail (LimitExceeded, "CFB FAT size exceeds limit")
        else ()
      val totalFatEntries = IntInf.toInt totalFatEntriesInf
      val fatArr = Array.array (totalFatEntries, FREESECT)
      fun loadFat ([], _) = ()
        | loadFat (secIdx :: rest, k) =
            let
              val sec = readSector (src, sectorSize, secIdx)
              val base = k * entriesPerSector
              fun fill j =
                if j >= entriesPerSector then ()
                else (Array.update (fatArr, base + j, Binary.getU32LE (sec, j * 4)); fill (j + 1))
            in
              fill 0;
              loadFat (rest, k + 1)
            end
      val () = loadFat (fatSectList, 0)
      val fat = Array.vector fatArr

      (* Load MiniFAT *)
      val miniFatSects =
        if numMiniFatSects = 0w0 orelse firstMiniFatSect = ENDOFCHAIN orelse firstMiniFatSect = FREESECT then []
        else followChain (fat, firstMiniFatSect, #maxFatChainSteps lim)
      val maxFileSectorsInf = IntInf.div (totalSz, IntInf.fromInt sectorSize)
      val numMiniFatSectsFound = length miniFatSects
      val () =
        if IntInf.> (IntInf.fromInt numMiniFatSectsFound, maxFileSectorsInf) then
          fail (Truncated, "CFB MiniFAT chain exceeds file size")
        else ()
      val totalMiniFatEntriesInf = IntInf.* (IntInf.fromInt numMiniFatSectsFound, IntInf.fromInt entriesPerSector)
      val () =
        if IntInf.> (totalMiniFatEntriesInf, maxFatLimitInf)
           orelse IntInf.> (totalMiniFatEntriesInf, IntInf.fromInt Array.maxLen) then
          fail (LimitExceeded, "CFB MiniFAT size exceeds limit")
        else ()
      val miniFatArr = Array.array (IntInf.toInt totalMiniFatEntriesInf, FREESECT)
      fun loadMiniFat ([], _) = ()
        | loadMiniFat (secIdx :: rest, k) =
            let
              val sec = readSector (src, sectorSize, secIdx)
              val base = k * entriesPerSector
              fun fill j =
                if j >= entriesPerSector then ()
                else (Array.update (miniFatArr, base + j, Binary.getU32LE (sec, j * 4)); fill (j + 1))
            in
              fill 0;
              loadMiniFat (rest, k + 1)
            end
      val () = loadMiniFat (miniFatSects, 0)
      val miniFat = Array.vector miniFatArr

      (* Load Directory stream *)
      val dirSects = followChain (fat, firstDirSect, #maxFatChainSteps lim)
      val dirEntriesPerSector = sectorSize div 128
      val totalDirSlotsInf = IntInf.* (IntInf.fromInt (length dirSects), IntInf.fromInt dirEntriesPerSector)
      val maxDirSlotsInf = IntInf.max (IntInf.* (IntInf.fromInt (#maxEntries lim), IntInf.fromInt 8), IntInf.fromInt 4096)
      val () =
        if IntInf.> (totalDirSlotsInf, maxDirSlotsInf)
           orelse IntInf.> (totalDirSlotsInf, IntInf.fromInt Vector.maxLen) then
          fail (LimitExceeded, "CFB directory stream exceeds entry limit")
        else ()
      val rawDirsRev = ref ([] : raw_dir option list)
      val didCounter = ref 0
      val activeDirCount = ref 0
      fun parseDirSectors [] = ()
        | parseDirSectors (secIdx :: rest) =
            let
              val sec = readSector (src, sectorSize, secIdx)
              fun parseOne j =
                if j >= dirEntriesPerSector then ()
                else
                  let
                    val off = j * 128
                    val did = !didCounter
                    val () = didCounter := did + 1
                    val objType = Binary.getU8 (sec, off + 66)
                    val recOpt =
                      case objType of
                        0 => NONE
                      | 1 => SOME Storage
                      | 2 => SOME Stream
                      | 5 =>
                          if did = 0 then SOME RootStorage
                          else fail (CorruptDirectory, "unexpected RootStorage at non-zero DID " ^ Int.toString did)
                      | _ => fail (CorruptDirectory, "invalid CFB directory object type " ^ Int.toString objType)
                  in
                    case recOpt of
                      NONE => (rawDirsRev := NONE :: !rawDirsRev; parseOne (j + 1))
                    | SOME kind =>
                        let
                          val () =
                            if did > 0 then
                              (if !activeDirCount >= #maxEntries lim then
                                 fail (LimitExceeded, "CFB directory entry count exceeds maxEntries")
                               else activeDirCount := !activeDirCount + 1)
                            else ()
                          val nameLen = Binary.getU16LE (sec, off + 64)
                          val nm = decodeUtf16LeName (sec, off, nameLen)
                          val leftSid = Binary.getU32LE (sec, off + 68)
                          val rightSid = Binary.getU32LE (sec, off + 72)
                          val childSid = Binary.getU32LE (sec, off + 76)
                          val cl = Word8VectorSlice.vector (Word8VectorSlice.slice (sec, off + 80, SOME 16))
                          val stateBits = Binary.getU32LE (sec, off + 96)
                          val ctime = decodeFiletime (sec, off + 100)
                          val mtime = decodeFiletime (sec, off + 108)
                          val startSect = Binary.getU32LE (sec, off + 116)
                          val rawSz =
                            case ver of
                              V3 => IntInf.fromLarge (Word32.toLargeInt (Binary.getU32LE (sec, off + 120)))
                            | V4 => Binary.getU64LE (sec, off + 120)
                        in
                          rawDirsRev := SOME {
                            did = did, name = nm, kind = kind,
                            leftSid = leftSid, rightSid = rightSid, childSid = childSid,
                            clsid = cl, stateBits = stateBits, ctime = ctime, mtime = mtime,
                            startSect = startSect, size = rawSz
                          } :: !rawDirsRev;
                          parseOne (j + 1)
                        end
                  end
            in
              parseOne 0;
              parseDirSectors rest
            end
      val () = parseDirSectors dirSects
      val rawDirs = Vector.fromList (List.rev (!rawDirsRev))
      val () =
        if Vector.length rawDirs = 0 then fail (CorruptDirectory, "CFB has no directory entries")
        else ()
      val rootDir =
        case Vector.sub (rawDirs, 0) of
          SOME r => if #kind r = RootStorage then r else fail (CorruptDirectory, "DID 0 is not Root Entry")
        | NONE => fail (CorruptDirectory, "DID 0 is empty")

      (* MiniStream sectors come from Root Entry *)
      val miniStreamSects =
        if IntInf.<= (#size rootDir, IntInf.fromInt 0)
           orelse #startSect rootDir = ENDOFCHAIN
           orelse #startSect rootDir = FREESECT
        then Vector.fromList []
        else Vector.fromList (followChain (fat, #startSect rootDir, #maxFatChainSteps lim))

      (* Traverse directory tree iteratively (immune to deep-BST stack overflow) with visited set *)
      val visitedDids = ref (IntSet.singleton 0)
      val entriesRev = ref ([] : entry_rec list)
      val mapRef = ref (StringMap.empty : entry_rec StringMap.map)
      val countRef = ref 0
      val totalStreamBytesRef = ref (IntInf.fromInt 0)

      fun addEntry (parentPrefix : string, rd : raw_dir) =
        let
          val () =
            if !countRef >= #maxEntries lim then fail (LimitExceeded, "CFB directory entry count exceeds maxEntries")
            else countRef := !countRef + 1
          val () =
            if #kind rd = Stream then
              let val nextTotal = IntInf.+ (!totalStreamBytesRef, #size rd)
              in
                if IntInf.> (nextTotal, #maxTotalBytes lim) then
                  fail (LimitExceeded, "CFB cumulative declared stream bytes exceeds maxTotalBytes")
                else totalStreamBytesRef := nextTotal
              end
            else ()
          val fullPath =
            if String.size parentPrefix = 0 then #name rd
            else parentPrefix ^ "/" ^ #name rd
          val key = pathKey fullPath
          val () =
            if isSome (StringMap.find (!mapRef, key)) then
              fail (CorruptDirectory, "duplicate CFB directory path '" ^ fullPath ^ "'")
            else ()
          val useMini = #kind rd = Stream andalso IntInf.< (#size rd, miniCutoff) andalso IntInf.> (#size rd, IntInf.fromInt 0)
          val info : dir_entry = {
            path = fullPath, name = #name rd, kind = #kind rd, size = #size rd,
            clsid = #clsid rd, stateBits = #stateBits rd, ctime = #ctime rd, mtime = #mtime rd
          }
          val erec : entry_rec = {info = info, startSect = #startSect rd, useMini = useMini}
        in
          entriesRev := erec :: !entriesRev;
          mapRef := StringMap.insert (!mapRef, key, erec);
          fullPath
        end

      fun walkIter [] = ()
        | walkIter (WalkNode (parentPrefix, sid) :: rest) =
            if sid = NOSTREAM then walkIter rest
            else
              let
                val idx =
                  case Binary.u32ToInt sid of
                    SOME i => i
                  | NONE => fail (CorruptDirectory, "CFB directory sibling ID overflow")
              in
                if idx < 0 orelse idx >= Vector.length rawDirs then
                  fail (CorruptDirectory, "CFB directory ID " ^ Int.toString idx ^ " out of bounds")
                else if IntSet.member (!visitedDids, idx) then
                  fail (CycleDetected, "cyclic CFB directory tree at DID " ^ Int.toString idx)
                else
                  let
                    val () = visitedDids := IntSet.add (!visitedDids, idx)
                  in
                    case Vector.sub (rawDirs, idx) of
                      NONE => fail (CorruptDirectory, "CFB directory points to unallocated DID " ^ Int.toString idx)
                    | SOME rd =>
                        walkIter (WalkNode (parentPrefix, #leftSid rd)
                                  :: EmitNode (parentPrefix, rd)
                                  :: WalkNode (parentPrefix, #rightSid rd)
                                  :: rest)
                  end
              end
        | walkIter (EmitNode (parentPrefix, rd) :: rest) =
            let val myPath = addEntry (parentPrefix, rd)
            in
              if #kind rd = Storage then walkIter (WalkNode (myPath, #childSid rd) :: rest)
              else walkIter rest
            end

      val () = walkIter [WalkNode ("", #childSid rootDir)]
      val notes =
        if Word32.toLargeInt numFatSects <> IntInf.fromInt (length fatSectList) then
          ["header numFatSectors (" ^ Word32.toString numFatSects ^ ") differs from DIFAT count (" ^ Int.toString (length fatSectList) ^ ")"]
        else []
    in
      {
        src = src,
        closed = ref false,
        totalRead = ref (IntInf.fromInt 0),
        limits = lim,
        version = ver,
        sectorSize = sectorSize,
        miniSectorSize = 64,
        miniCutoff = miniCutoff,
        fat = fat,
        miniFat = miniFat,
        miniStreamSectors = miniStreamSects,
        miniStreamSize = #size rootDir,
        entryList = List.rev (!entriesRev),
        entryMap = !mapRef,
        validationNotes = notes
      }
    end

  fun openBytesWith lim data = openSource lim (ByteSource.fromBytes data)
  fun openBytes data = openBytesWith defaultLimits data
  fun openFileWith lim path =
    openSource lim (ByteSource.fromFile path
      handle IO.Io {name, ...} => fail (IoError, "cannot open " ^ name)
           | OS.SysErr (m, _) => fail (IoError, m))
  fun openFile path = openFileWith defaultLimits path

  fun close (c : cfb) =
    if !(#closed c) then ()
    else (#closed c := true; ByteSource.close (#src c))

  fun versionOf (c : cfb) = #version c
  fun entries (c : cfb) = List.map #info (#entryList c)
  fun find (c : cfb, path : string) = Option.map #info (StringMap.find (#entryMap c, pathKey path))

  fun streamStream (c : cfb, path : string, emit : Word8VectorSlice.slice -> unit) : unit =
    let
      val () =
        if !(#closed c) then fail (IoError, "CFB container is closed")
        else ()
    in
      case StringMap.find (#entryMap c, pathKey path) of
        NONE => fail (StreamNotFound, "CFB stream not found: '" ^ path ^ "'")
      | SOME erec =>
          let
            val () =
              if #kind (#info erec) <> Stream then
                fail (StreamNotFound, "CFB entry '" ^ path ^ "' is not a stream")
              else ()
            val sz = #size (#info erec)
            val () =
              if IntInf.> (sz, #maxStreamBytes (#limits c)) then
                fail (LimitExceeded, "CFB stream '" ^ path ^ "' exceeds maxStreamBytes")
              else if IntInf.> (IntInf.+ (!(#totalRead c), sz), #maxTotalBytes (#limits c)) then
                fail (LimitExceeded, "CFB cumulative read bytes exceeds maxTotalBytes")
              else ()
          in
            if IntInf.<= (sz, IntInf.fromInt 0) then ()
            else if #useMini erec then
              let
                val chain = followChain (#miniFat c, #startSect erec, #maxFatChainSteps (#limits c))
                val secSize = #sectorSize c
                val minisPerSec = secSize div 64
                val miniSecs = #miniStreamSectors c
                val miniSz = #miniStreamSize c
                val cachedSec = ref (NONE : (int * Word8Vector.vector) option)
                fun getContainerSec (cIdx : int) : Word8Vector.vector =
                  case !cachedSec of
                    SOME (idx, bv) => if idx = cIdx then bv else
                      let val bv' = readSector (#src c, secSize, Vector.sub (miniSecs, cIdx))
                      in cachedSec := SOME (cIdx, bv'); bv' end
                  | NONE =>
                      let val bv' = readSector (#src c, secSize, Vector.sub (miniSecs, cIdx))
                      in cachedSec := SOME (cIdx, bv'); bv' end
                fun emitMini ([], rem) =
                      if IntInf.> (rem, IntInf.fromInt 0) then fail (Truncated, "CFB mini-stream chain shorter than declared size")
                      else ()
                  | emitMini (msIdx :: rest, rem) =
                      if IntInf.<= (rem, IntInf.fromInt 0) then ()
                      else
                        let
                          val containerIdx = msIdx div minisPerSec
                          val offInSec = (msIdx mod minisPerSec) * 64
                          val take = IntInf.toInt (IntInf.min (IntInf.fromInt 64, rem))
                          val byteStart = IntInf.* (IntInf.fromInt msIdx, IntInf.fromInt 64)
                          val byteEnd = IntInf.+ (byteStart, IntInf.fromInt take)
                          val () =
                            if containerIdx < 0 orelse containerIdx >= Vector.length miniSecs then
                              fail (CorruptFat, "mini-sector " ^ Int.toString msIdx ^ " outside MiniStream")
                            else if IntInf.> (byteEnd, miniSz) then
                              fail (Truncated, "mini-sector " ^ Int.toString msIdx ^ " extends past MiniStream size")
                            else ()
                          val sec = getContainerSec containerIdx
                        in
                          #totalRead c := IntInf.+ (!(#totalRead c), IntInf.fromInt take);
                          emit (Word8VectorSlice.slice (sec, offInSec, SOME take));
                          emitMini (rest, IntInf.- (rem, IntInf.fromInt take))
                        end
              in
                emitMini (chain, sz)
              end
            else
              let
                val chain = followChain (#fat c, #startSect erec, #maxFatChainSteps (#limits c))
                val secSize = #sectorSize c
                fun emitSec ([], rem) =
                      if IntInf.> (rem, IntInf.fromInt 0) then fail (Truncated, "CFB regular stream chain shorter than declared size")
                      else ()
                  | emitSec (secIdx :: rest, rem) =
                      if IntInf.<= (rem, IntInf.fromInt 0) then ()
                      else
                        let
                          val sec = readSector (#src c, secSize, secIdx)
                          val take = IntInf.toInt (IntInf.min (IntInf.fromInt secSize, rem))
                        in
                          #totalRead c := IntInf.+ (!(#totalRead c), IntInf.fromInt take);
                          emit (Word8VectorSlice.slice (sec, 0, SOME take));
                          emitSec (rest, IntInf.- (rem, IntInf.fromInt take))
                        end
              in
                emitSec (chain, sz)
              end
          end
    end

  fun readStream (c : cfb, path : string) : Word8Vector.vector =
    let
      val chunksRev = ref ([] : Word8Vector.vector list)
      val () = streamStream (c, path, fn sl => chunksRev := Word8VectorSlice.vector sl :: !chunksRev)
    in
      Word8Vector.concat (List.rev (!chunksRev))
    end

  fun validate (c : cfb) : string list =
    let
      val errsRev = ref (List.rev (#validationNotes c))
      val secSize = #sectorSize c
      val minisPerSec = secSize div 64
      val miniSecsLen = Vector.length (#miniStreamSectors c)
      val miniSz = #miniStreamSize c
      val () =
        List.app
          (fn erec =>
            let val sz = #size (#info erec)
            in
              if #kind (#info erec) = Stream andalso IntInf.> (sz, IntInf.fromInt 0) then
                (if #useMini erec then
                   let
                     val chain = followChain (#miniFat c, #startSect erec, #maxFatChainSteps (#limits c))
                     val cap = IntInf.* (IntInf.fromInt (length chain), IntInf.fromInt 64)
                     val () =
                       if IntInf.< (cap, sz) then
                         errsRev := (#path (#info erec) ^ ": mini-stream chain shorter than declared size") :: !errsRev
                       else ()
                     val outOfBounds =
                       List.exists (fn msIdx =>
                         let val cIdx = msIdx div minisPerSec
                         in cIdx < 0 orelse cIdx >= miniSecsLen
                            orelse IntInf.>= (IntInf.* (IntInf.fromInt msIdx, IntInf.fromInt 64), miniSz)
                         end) chain
                   in
                     if outOfBounds then
                       errsRev := (#path (#info erec) ^ ": mini-sector lies outside MiniStream bounds") :: !errsRev
                     else ()
                   end
                 else
                   let
                     val chain = followChain (#fat c, #startSect erec, #maxFatChainSteps (#limits c))
                     val cap = IntInf.* (IntInf.fromInt (length chain), IntInf.fromInt secSize)
                   in
                     if IntInf.< (cap, sz) then
                       errsRev := (#path (#info erec) ^ ": regular stream chain shorter than declared size") :: !errsRev
                     else ()
                   end)
                handle CfbError {message, ...} => errsRev := (#path (#info erec) ^ ": " ^ message) :: !errsRev
              else ()
            end)
          (#entryList c)
    in
      List.rev (!errsRev)
    end

  (* ---- CFB Writer (v3 & v4 with exact [MS-CFB] section 2.6.4 directory ordering) ---- *)

  type stream_spec = {
    path : string,
    data : Word8Vector.vector,
    clsid : clsid option,
    mtime : DateTime.instant option
  }

  (* [MS-CFB] section 2.6.4: shorter UTF-16 name compares less; equal length compares
     by uppercased code unit! *)
  fun utf16Units (s : string) : int list =
    let
      val bv = Encoding.encodeString (Encoding.Utf16LE, s)
      val n = Word8Vector.length bv div 2
    in
      List.tabulate (n, fn i => Binary.getU16LE (bv, i * 2))
    end

  fun upperUnit u = if u >= 0x61 andalso u <= 0x7A then u - 0x20 else u

  fun cmpCfbName (a : string, b : string) : order =
    let
      val ua = utf16Units a
      val ub = utf16Units b
    in
      case Int.compare (length ua, length ub) of
        EQUAL =>
          let
            fun go ([], []) = EQUAL
              | go (x :: xs, y :: ys) =
                  (case Int.compare (upperUnit x, upperUnit y) of
                     EQUAL => go (xs, ys)
                   | ord => ord)
              | go ([], _ :: _) = LESS
              | go (_ :: _, []) = GREATER
          in go (ua, ub) end
      | ord => ord
    end

  datatype build_node =
      BStorage of {name : string, clsid : clsid, mtime : DateTime.instant option, children : build_node list ref}
    | BStream of {name : string, data : Word8Vector.vector, clsid : clsid, mtime : DateTime.instant option}

  fun nodeName (BStorage {name, ...}) = name
    | nodeName (BStream {name, ...}) = name

  fun insertNode (childrenRef : build_node list ref, segs : string list, spec : stream_spec) =
    case segs of
      [] => ()
    | [leaf] =>
        let
          val cl = Option.getOpt (#clsid spec, zeroClsid)
          val others = List.filter (fn n => Ascii.toLower (nodeName n) <> Ascii.toLower leaf) (!childrenRef)
        in
          childrenRef := BStream {name = leaf, data = #data spec, clsid = cl, mtime = #mtime spec} :: others
        end
    | dir :: rest =>
        (case List.find (fn BStorage {name, ...} => Ascii.toLower name = Ascii.toLower dir | _ => false) (!childrenRef) of
           SOME (BStorage {children, ...}) => insertNode (children, rest, spec)
         | _ =>
             let
               val chRef = ref ([] : build_node list)
               val node = BStorage {name = dir, clsid = zeroClsid, mtime = NONE, children = chRef}
             in
               childrenRef := node :: !childrenRef;
               insertNode (chRef, rest, spec)
             end)

  fun createBytes {version : version, rootClsid : clsid option} (specs : stream_spec list) : Word8Vector.vector =
    let
      val sectorSize = case version of V3 => 512 | V4 => 4096
      val sectorShift = case version of V3 => 9 | V4 => 12
      val majorVer = case version of V3 => 3 | V4 => 4
      val entriesPerSector = sectorSize div 4
      val dirEntriesPerSector = sectorSize div 128

      val rootChildren = ref ([] : build_node list)
      val () =
        List.app
          (fn sp =>
            let val segs = List.filter (fn s => size s > 0) (String.fields (fn c => c = #"/") (normPath (#path sp)))
            in insertNode (rootChildren, segs, sp) end)
          specs

      (* Allocate sectors sequentially: data streams -> miniStream -> miniFAT -> dir -> FAT -> DIFAT *)
      val sectorsRev = ref ([] : Word8Vector.vector list)
      val fatLinksRev = ref ([] : Word32.word list)
      val nextSec = ref 0

      fun allocSector (data : Word8Vector.vector, nextLink : Word32.word) : int =
        let
          val idx = !nextSec
          val padded =
            if Word8Vector.length data = sectorSize then data
            else Word8Vector.tabulate (sectorSize, fn i =>
              if i < Word8Vector.length data then Word8Vector.sub (data, i) else 0w0)
        in
          nextSec := idx + 1;
          sectorsRev := padded :: !sectorsRev;
          fatLinksRev := nextLink :: !fatLinksRev;
          idx
        end

      fun writeRegularData (data : Word8Vector.vector) : Word32.word =
        let
          val len = Word8Vector.length data
        in
          if len = 0 then ENDOFCHAIN
          else
            let
              val numSects = (len + sectorSize - 1) div sectorSize
              val firstIdx = !nextSec
              fun loop k =
                if k >= numSects then ()
                else
                  let
                    val off = k * sectorSize
                    val take = Int.min (sectorSize, len - off)
                    val chunk = Word8VectorSlice.vector (Word8VectorSlice.slice (data, off, SOME take))
                    val link = if k + 1 = numSects then ENDOFCHAIN else Word32.fromInt (firstIdx + k + 1)
                  in
                    ignore (allocSector (chunk, link));
                    loop (k + 1)
                  end
            in
              loop 0;
              Word32.fromInt firstIdx
            end
        end

      (* MiniStream builder for streams < 4096 bytes *)
      val miniBuf = ByteBuf.new 256
      val miniFatRev = ref ([] : Word32.word list)
      val nextMiniSec = ref 0

      fun writeMiniData (data : Word8Vector.vector) : Word32.word =
        let
          val len = Word8Vector.length data
        in
          if len = 0 then ENDOFCHAIN
          else
            let
              val numMini = (len + 63) div 64
              val firstIdx = !nextMiniSec
              fun loop k =
                if k >= numMini then ()
                else
                  let
                    val off = k * 64
                    val take = Int.min (64, len - off)
                    val () = ByteBuf.pushSlice (miniBuf, Word8VectorSlice.slice (data, off, SOME take))
                    val () = if take < 64 then ByteBuf.pushZeros (miniBuf, 64 - take) else ()
                    val link = if k + 1 = numMini then ENDOFCHAIN else Word32.fromInt (firstIdx + k + 1)
                  in
                    miniFatRev := link :: !miniFatRev;
                    nextMiniSec := !nextMiniSec + 1;
                    loop (k + 1)
                  end
            in
              loop 0;
              Word32.fromInt firstIdx
            end
        end

      (* Directory entry table with balanced red-black tree sibling links *)
      type dir_rec = {
        name : string,
        objType : int,
        color : int,        (* 1 = black, 0 = red *)
        leftSid : Word32.word ref,
        rightSid : Word32.word ref,
        childSid : Word32.word ref,
        clsid : clsid,
        mtime : DateTime.instant option,
        startSect : Word32.word ref,
        size : IntInf.int ref
      }

      val dirsRev = ref ([] : dir_rec list)
      val dirCount = ref 0
      fun allocDir (d : dir_rec) : int =
        let val id = !dirCount
        in dirCount := id + 1; dirsRev := d :: !dirsRev; id end

      val rootDirRec : dir_rec = {
        name = "Root Entry", objType = 5, color = 1,
        leftSid = ref NOSTREAM, rightSid = ref NOSTREAM, childSid = ref NOSTREAM,
        clsid = Option.getOpt (rootClsid, zeroClsid), mtime = NONE,
        startSect = ref ENDOFCHAIN, size = ref (IntInf.fromInt 0)
      }
      val _ = allocDir rootDirRec

      fun buildBst (nodes : build_node list) : Word32.word =
        let
          val sorted = Vector.fromList (ListSort.sort (fn (a, b) => cmpCfbName (nodeName a, nodeName b)) nodes)
          val n = Vector.length sorted
          fun calcMaxDepth (lo : int, hi : int, depth : int) : int =
            if lo > hi then depth - 1
            else
              let val mid = (lo + hi) div 2
              in Int.max (calcMaxDepth (lo, mid - 1, depth + 1), calcMaxDepth (mid + 1, hi, depth + 1)) end
          val maxDepth = calcMaxDepth (0, n - 1, 0)
          fun buildRange (lo : int, hi : int, depth : int) : Word32.word =
            if lo > hi then NOSTREAM
            else
              let
                val mid = (lo + hi) div 2
                val node = Vector.sub (sorted, mid)
                (* Only deepest-level leaves are red, ensuring uniform black-height *)
                val col = if depth = maxDepth andalso depth > 0 then 0 else 1
                val left = buildRange (lo, mid - 1, depth + 1)
                val right = buildRange (mid + 1, hi, depth + 1)
              in
                case node of
                  BStorage {name, clsid, mtime, children} =>
                    let
                      val childRoot = buildBst (!children)
                      val id = allocDir {
                        name = name, objType = 1, color = col,
                        leftSid = ref left, rightSid = ref right, childSid = ref childRoot,
                        clsid = clsid, mtime = mtime,
                        startSect = ref 0w0, size = ref (IntInf.fromInt 0)
                      }
                    in Word32.fromInt id end
                | BStream {name, data, clsid, mtime} =>
                    let
                      val len = Word8Vector.length data
                      val start = if len < 4096 then writeMiniData data else writeRegularData data
                      val id = allocDir {
                        name = name, objType = 2, color = col,
                        leftSid = ref left, rightSid = ref right, childSid = ref NOSTREAM,
                        clsid = clsid, mtime = mtime,
                        startSect = ref start, size = ref (IntInf.fromInt len)
                      }
                    in Word32.fromInt id end
              end
        in
          buildRange (0, n - 1, 0)
        end

      val () = #childSid rootDirRec := buildBst (!rootChildren)

      (* Write MiniStream & MiniFAT if any mini streams exist *)
      val miniStreamBytes = ByteBuf.toVector miniBuf
      val (firstMiniFatSect, numMiniFatSects) =
        if Word8Vector.length miniStreamBytes = 0 then (ENDOFCHAIN, 0)
        else
          let
            val msStart = writeRegularData miniStreamBytes
            val () = #startSect rootDirRec := msStart
            val () = #size rootDirRec := IntInf.fromInt (Word8Vector.length miniStreamBytes)
            val mfatVec = Vector.fromList (List.rev (!miniFatRev))
            val mfatEntries = Vector.length mfatVec
            val mfatSects = (mfatEntries + entriesPerSector - 1) div entriesPerSector
            val mfatStart = !nextSec
            fun emitMfat k =
              if k >= mfatSects then ()
              else
                let
                  val buf = Word8Array.array (sectorSize, 0w0)
                  val base = k * entriesPerSector
                  fun fill j =
                    if j >= entriesPerSector then ()
                    else
                      let val v = if base + j < mfatEntries then Vector.sub (mfatVec, base + j) else FREESECT
                      in Binary.setU32LE (buf, j * 4, v); fill (j + 1) end
                  val link = if k + 1 = mfatSects then ENDOFCHAIN else Word32.fromInt (mfatStart + k + 1)
                in
                  fill 0;
                  ignore (allocSector (Word8Array.vector buf, link));
                  emitMfat (k + 1)
                end
          in
            emitMfat 0;
            (Word32.fromInt mfatStart, mfatSects)
          end

      (* Serialize Directory sectors *)
      val allDirs = Vector.fromList (List.rev (!dirsRev))
      val numDirs = Vector.length allDirs
      val numDirSects = (numDirs + dirEntriesPerSector - 1) div dirEntriesPerSector
      val firstDirSect = !nextSec

      fun encodeDirEntry (buf : Word8Array.array, off : int, d : dir_rec) =
        let
          val nameUtf16 = Encoding.encodeString (Encoding.Utf16LE, #name d)
          val nBytes = Int.min (62, Word8Vector.length nameUtf16)
          fun copyName i =
            if i >= nBytes then ()
            else (Word8Array.update (buf, off + i, Word8Vector.sub (nameUtf16, i)); copyName (i + 1))
          val () = copyName 0
          val () = Binary.setU16LE (buf, off + 64, nBytes + 2)
          val () = Word8Array.update (buf, off + 66, Word8.fromInt (#objType d))
          val () = Word8Array.update (buf, off + 67, Word8.fromInt (#color d))
          val () = Binary.setU32LE (buf, off + 68, !(#leftSid d))
          val () = Binary.setU32LE (buf, off + 72, !(#rightSid d))
          val () = Binary.setU32LE (buf, off + 76, !(#childSid d))
          val cl = #clsid d
          fun copyCl i =
            if i >= 16 then ()
            else (Word8Array.update (buf, off + 80 + i, if i < Word8Vector.length cl then Word8Vector.sub (cl, i) else 0w0); copyCl (i + 1))
          val () = copyCl 0
          val () = Binary.setU64LE (buf, off + 108, encodeFiletime (#mtime d))
          val () = Binary.setU32LE (buf, off + 116, !(#startSect d))
          val () = Binary.setU64LE (buf, off + 120, !(#size d))
        in () end

      fun emitDirs k =
        if k >= numDirSects then ()
        else
          let
            val buf = Word8Array.array (sectorSize, 0w0)
            val base = k * dirEntriesPerSector
            fun fill j =
              if j >= dirEntriesPerSector then ()
              else if base + j < numDirs then
                (encodeDirEntry (buf, j * 128, Vector.sub (allDirs, base + j)); fill (j + 1))
              else
                (Binary.setU32LE (buf, j * 128 + 68, NOSTREAM);
                 Binary.setU32LE (buf, j * 128 + 72, NOSTREAM);
                 Binary.setU32LE (buf, j * 128 + 76, NOSTREAM);
                 fill (j + 1))
            val link = if k + 1 = numDirSects then ENDOFCHAIN else Word32.fromInt (firstDirSect + k + 1)
          in
            fill 0;
            ignore (allocSector (Word8Array.vector buf, link));
            emitDirs (k + 1)
          end
      val () = emitDirs 0

      (* Solve fixed point for number of FAT + DIFAT sectors *)
      val preFatCount = !nextSec
      val difatPerSec = entriesPerSector - 1
      fun solveCounts (nFat : int, nDifat : int) =
        let
          val total = preFatCount + nFat + nDifat
          val nFat' = Int.max (1, (total + entriesPerSector - 1) div entriesPerSector)
          val nDifat' = if nFat' <= 109 then 0 else ((nFat' - 109) + difatPerSec - 1) div difatPerSec
        in
          if nFat' = nFat andalso nDifat' = nDifat then (nFat, nDifat)
          else solveCounts (nFat', nDifat')
        end
      val (numFatSects, numDifatSects) = solveCounts (1, 0)
      val fatStart = preFatCount
      val difatStart = fatStart + numFatSects

      (* Append FATSECT & DIFSECT entries to FAT table *)
      val fullFatLen = numFatSects * entriesPerSector
      val fatArr = Array.array (fullFatLen, FREESECT)
      val baseLinks = Vector.fromList (List.rev (!fatLinksRev))
      fun copyBase i =
        if i >= Vector.length baseLinks then ()
        else (Array.update (fatArr, i, Vector.sub (baseLinks, i)); copyBase (i + 1))
      val () = copyBase 0
      fun markFat i =
        if i >= numFatSects then ()
        else (Array.update (fatArr, fatStart + i, FATSECT); markFat (i + 1))
      val () = markFat 0
      fun markDifat i =
        if i >= numDifatSects then ()
        else (Array.update (fatArr, difatStart + i, DIFSECT); markDifat (i + 1))
      val () = markDifat 0

      (* Emit FAT sectors *)
      fun emitFatSects k =
        if k >= numFatSects then ()
        else
          let
            val buf = Word8Array.array (sectorSize, 0w0)
            val base = k * entriesPerSector
            fun fill j =
              if j >= entriesPerSector then ()
              else (Binary.setU32LE (buf, j * 4, Array.sub (fatArr, base + j)); fill (j + 1))
          in
            fill 0;
            sectorsRev := Word8Array.vector buf :: !sectorsRev;
            emitFatSects (k + 1)
          end
      val () = emitFatSects 0

      (* Emit DIFAT sectors *)
      fun emitDifatSects k =
        if k >= numDifatSects then ()
        else
          let
            val buf = Word8Array.array (sectorSize, 0w0)
            val baseFat = 109 + k * difatPerSec
            fun fill j =
              if j >= difatPerSec then ()
              else
                let val v = if baseFat + j < numFatSects then Word32.fromInt (fatStart + baseFat + j) else FREESECT
                in Binary.setU32LE (buf, j * 4, v); fill (j + 1) end
            val nextPtr = if k + 1 = numDifatSects then ENDOFCHAIN else Word32.fromInt (difatStart + k + 1)
          in
            fill 0;
            Binary.setU32LE (buf, difatPerSec * 4, nextPtr);
            sectorsRev := Word8Array.vector buf :: !sectorsRev;
            emitDifatSects (k + 1)
          end
      val () = emitDifatSects 0

      (* Build Header sector *)
      val hdr = Word8Array.array (sectorSize, 0w0)
      val () = List.app (fn i => Word8Array.update (hdr, i, Word8Vector.sub (magicBytes, i))) [0, 1, 2, 3, 4, 5, 6, 7]
      val () = Binary.setU16LE (hdr, 24, 0x003E)
      val () = Binary.setU16LE (hdr, 26, majorVer)
      val () = Binary.setU16LE (hdr, 28, 0xFFFE)
      val () = Binary.setU16LE (hdr, 30, sectorShift)
      val () = Binary.setU16LE (hdr, 32, 6)
      val () = Binary.setU32LE (hdr, 40, case version of V3 => 0w0 | V4 => Word32.fromInt numDirSects)
      val () = Binary.setU32LE (hdr, 44, Word32.fromInt numFatSects)
      val () = Binary.setU32LE (hdr, 48, Word32.fromInt firstDirSect)
      val () = Binary.setU32LE (hdr, 56, 0wx00001000)
      val () = Binary.setU32LE (hdr, 60, firstMiniFatSect)
      val () = Binary.setU32LE (hdr, 64, Word32.fromInt numMiniFatSects)
      val () = Binary.setU32LE (hdr, 68, if numDifatSects = 0 then ENDOFCHAIN else Word32.fromInt difatStart)
      val () = Binary.setU32LE (hdr, 72, Word32.fromInt numDifatSects)
      fun fillHdrDifat i =
        if i >= 109 then ()
        else
          let val v = if i < numFatSects then Word32.fromInt (fatStart + i) else FREESECT
          in Binary.setU32LE (hdr, 76 + i * 4, v); fillHdrDifat (i + 1) end
      val () = fillHdrDifat 0
    in
      Word8Vector.concat (Word8Array.vector hdr :: List.rev (!sectorsRev))
    end

  fun createFile opts path specs =
    let val bv = createBytes opts specs
    in
      FileIo.writeBytesAtomic (path, bv)
      handle IO.Io {name, ...} => fail (IoError, "cannot write " ^ name)
           | OS.SysErr (msg, _) => fail (IoError, msg)
    end
end
