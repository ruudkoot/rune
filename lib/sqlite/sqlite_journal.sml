(* file: lib/sqlite/sqlite_journal.sml *)
(* Internal rollback journal and hot-journal crash recovery for SqlitePager.
   Implements sector-aligned rollback journal headers, per-page checksummed
   pre-images, streaming/counted commit protocols, DELETE/TRUNCATE/PERSIST/
   MEMORY/OFF modes, and hot-journal detection and recovery. *)
structure SqliteJournal =
struct
  structure PageNoKey : ORD_KEY =
  struct
    type ord_key = Word32.word
    val compare = Word32.compare
  end

  structure PageMap = OrdMapFn (PageNoKey)
  structure PageSet = OrdSetFn (PageNoKey)

  datatype mode_kind =
      ModeDelete
    | ModeTruncate
    | ModePersist
    | ModeMemory
    | ModeOff

  datatype sync_kind =
      SyncOff
    | SyncNormal
    | SyncFull
    | SyncExtra

  val defaultSectorSize : int = 512

  fun isValidPageSize (ps : int) : bool =
    ps >= SqliteFormat.minPageSize
    andalso ps <= SqliteFormat.maxPageSize
    andalso Word.andb (Word.fromInt ps, Word.fromInt (ps - 1)) = 0w0

  fun lockBytePage (pageSize : int) : Word32.word =
    let
      val q = Position.quot (SqliteFormat.lockByteOffset, Position.fromInt pageSize)
    in
      Word32.fromLargeInt (Position.toLarge q + 1)
    end

  fun pageOffset (pgno : Word32.word, pageSize : int) : Position.int =
    let
      val idx = Word32.toLargeInt (Word32.- (pgno, 0w1))
    in
      Position.* (Position.fromLarge idx, Position.fromInt pageSize)
    end

  fun dbByteSize (pages : Word32.word, pageSize : int) : Position.int =
    Position.* (Position.fromLarge (Word32.toLargeInt pages), Position.fromInt pageSize)

  fun journalPath (dbPath : string) : string =
    dbPath ^ "-journal"

  fun isMemPath (dbPath : string) : bool =
    dbPath = "" orelse dbPath = ":memory:"

  type writer =
    {vfs : SqliteVfs.vfs,
     dbFile : SqliteVfs.file,
     dbPath : string,
     jPath : string,
     mode : mode_kind,
     pageSize : int,
     sectorSize : int,
     initialDbPages : Word32.word,
     nonce : Word32.word,
     jf : SqliteVfs.file option ref,
     headerWritten : bool ref,
     syncedOnce : bool ref,
     syncedCount : int ref,
     pageCount : int ref,
     nextOffset : Position.int ref,
     journaledSet : PageSet.set ref,
     memPreImages : Word8Vector.vector PageMap.map ref}

  fun beginWriter
        {vfs : SqliteVfs.vfs,
         dbFile : SqliteVfs.file,
         dbPath : string,
         mode : mode_kind,
         pageSize : int,
         initialDbPages : Word32.word} : writer =
    let
      val rnd = SqliteVfs.randomBytes (vfs, 4)
      val nonce = Binary.getU32BE (rnd, 0)
    in
      {vfs = vfs,
       dbFile = dbFile,
       dbPath = dbPath,
       jPath = journalPath dbPath,
       mode = mode,
       pageSize = pageSize,
       sectorSize = defaultSectorSize,
       initialDbPages = initialDbPages,
       nonce = nonce,
       jf = ref NONE,
       headerWritten = ref false,
       syncedOnce = ref false,
       syncedCount = ref 0,
       pageCount = ref 0,
       nextOffset = ref (Position.fromInt defaultSectorSize),
       journaledSet = ref PageSet.empty,
       memPreImages = ref PageMap.empty}
    end

  fun isDiskBacked (w : writer) : bool =
    not (isMemPath (#dbPath w))
    andalso (case #mode w of
               ModeDelete => true
             | ModeTruncate => true
             | ModePersist => true
             | ModeMemory => false
             | ModeOff => false)

  fun ensureStarted (w : writer) : unit =
    if not (isDiskBacked w) orelse !(#headerWritten w) then ()
    else
      let
        val jf =
          SqliteVfs.openFile
            (#vfs w, #jPath w,
             [SqliteVfs.ReadWrite, SqliteVfs.Create, SqliteVfs.MainJournal])
        val secSz = #sectorSize w
        val hdrBytes =
          SqliteFormat.encodeJournalHeader
            {pageCount = ~1,
             nonce = #nonce w,
             initialDbPages = #initialDbPages w,
             sectorSize = Word32.fromInt secSz,
             pageSize = Word32.fromInt (#pageSize w)}
        val secBuf = Word8Array.array (secSz, 0w0)
        val () = Word8Array.copyVec {src = hdrBytes, dst = secBuf, di = 0}
        val () = SqliteVfs.writeAt (jf, Position.fromInt 0, Word8Array.vector secBuf)
          handle ex => (SqliteVfs.closeFile jf handle SqliteVfs.VfsError _ => (); raise ex)
      in
        #jf w := SOME jf;
        #headerWritten w := true;
        #nextOffset w := Position.fromInt secSz
      end

  fun isJournaled (w : writer, pgno : Word32.word) : bool =
    PageSet.member (!(#journaledSet w), pgno)

  fun journalPage (w : writer, pgno : Word32.word, origBytes : Word8Vector.vector) : unit =
    if isJournaled (w, pgno) then ()
    else if Word32.> (pgno, #initialDbPages w) then ()
    else
      let
        val () = #journaledSet w := PageSet.add (!(#journaledSet w), pgno)
      in
        case #mode w of
          ModeOff => ()
        | ModeMemory =>
            #memPreImages w := PageMap.insert (!(#memPreImages w), pgno, origBytes)
        | ModeDelete =>
            (ensureStarted w;
             let
               val jf = Option.valOf (!(#jf w))
               val ps = #pageSize w
               val cksum = SqliteFormat.pageChecksum (origBytes, #nonce w)
               val arr = Word8Array.array (8 + ps, 0w0)
               val () = Binary.setU32BE (arr, 0, pgno)
               val () = Word8Array.copyVec {src = origBytes, dst = arr, di = 4}
               val () = Binary.setU32BE (arr, 4 + ps, cksum)
               val off = !(#nextOffset w)
             in
               SqliteVfs.writeAt (jf, off, Word8Array.vector arr);
               #nextOffset w := Position.+ (off, Position.fromInt (8 + ps));
               #pageCount w := !(#pageCount w) + 1
             end)
        | ModeTruncate =>
            (ensureStarted w;
             let
               val jf = Option.valOf (!(#jf w))
               val ps = #pageSize w
               val cksum = SqliteFormat.pageChecksum (origBytes, #nonce w)
               val arr = Word8Array.array (8 + ps, 0w0)
               val () = Binary.setU32BE (arr, 0, pgno)
               val () = Word8Array.copyVec {src = origBytes, dst = arr, di = 4}
               val () = Binary.setU32BE (arr, 4 + ps, cksum)
               val off = !(#nextOffset w)
             in
               SqliteVfs.writeAt (jf, off, Word8Array.vector arr);
               #nextOffset w := Position.+ (off, Position.fromInt (8 + ps));
               #pageCount w := !(#pageCount w) + 1
             end)
        | ModePersist =>
            (ensureStarted w;
             let
               val jf = Option.valOf (!(#jf w))
               val ps = #pageSize w
               val cksum = SqliteFormat.pageChecksum (origBytes, #nonce w)
               val arr = Word8Array.array (8 + ps, 0w0)
               val () = Binary.setU32BE (arr, 0, pgno)
               val () = Word8Array.copyVec {src = origBytes, dst = arr, di = 4}
               val () = Binary.setU32BE (arr, 4 + ps, cksum)
               val off = !(#nextOffset w)
             in
               SqliteVfs.writeAt (jf, off, Word8Array.vector arr);
               #nextOffset w := Position.+ (off, Position.fromInt (8 + ps));
               #pageCount w := !(#pageCount w) + 1
             end)
      end

  fun writePageCountHeader (jf : SqliteVfs.file, count : int) : unit =
    let
      val arr = Word8Array.array (4, 0w0)
      val () = Binary.setU32BE (arr, 0, Binary.int32ToWord32 (Int32.fromInt count))
    in
      SqliteVfs.writeAt (jf, Position.fromInt 8, Word8Array.vector arr)
    end

  fun syncJournal (w : writer, syncKind : sync_kind, forCommit : bool) : unit =
    if not (isDiskBacked w) orelse not (!(#headerWritten w)) then ()
    else
      let
        val jf = Option.valOf (!(#jf w))
        val () =
          if #mode w = ModePersist then
            let
              val fsz = SqliteVfs.fileSize jf
              val endOff = !(#nextOffset w)
            in
              if Position.> (fsz, endOff) then
                SqliteVfs.writeAt (jf, endOff, Word8Vector.tabulate (4, fn _ => 0w0))
              else ()
            end
          else ()
      in
        case syncKind of
          SyncOff =>
            if forCommit then writePageCountHeader (jf, !(#pageCount w)) else ()
        | _ =>
            let
              val needSync1 =
                not (!(#syncedOnce w)) orelse !(#syncedCount w) <> !(#pageCount w)
              val vfsSync =
                case syncKind of
                  SyncNormal => SqliteVfs.SyncNormal
                | _ => SqliteVfs.SyncFull
              val () =
                if needSync1 then
                  (SqliteVfs.sync (jf, vfsSync);
                   #syncedOnce w := true;
                   #syncedCount w := !(#pageCount w))
                else ()
            in
              if forCommit andalso (syncKind = SyncFull orelse syncKind = SyncExtra) then
                (writePageCountHeader (jf, !(#pageCount w));
                 SqliteVfs.sync (jf, SqliteVfs.SyncFull))
              else ()
            end
      end

  fun finishCommit (w : writer, syncKind : sync_kind) : unit =
    case #mode w of
      ModeOff => ()
    | ModeMemory =>
        #memPreImages w := PageMap.empty
    | ModeDelete =>
        (case !(#jf w) of
           NONE => ()
         | SOME jf =>
             (SqliteVfs.closeFile jf;
              #jf w := NONE;
              if !(#headerWritten w) andalso not (isMemPath (#dbPath w)) then
                let
                  val syncDir = (syncKind = SyncFull orelse syncKind = SyncExtra)
                in
                  SqliteVfs.deleteFile (#vfs w, #jPath w, syncDir)
                end
              else ()))
    | ModeTruncate =>
        (case !(#jf w) of
           NONE => ()
         | SOME jf =>
             let
               val () = SqliteVfs.truncate (jf, Position.fromInt 0)
               val () =
                 if syncKind = SyncFull orelse syncKind = SyncExtra then
                   SqliteVfs.sync (jf, SqliteVfs.SyncFull)
                 else ()
               val () = SqliteVfs.closeFile jf
             in
               #jf w := NONE
             end)
    | ModePersist =>
        (case !(#jf w) of
           NONE => ()
         | SOME jf =>
             let
               val zeros = Word8Vector.tabulate (28, fn _ => 0w0)
               val () = SqliteVfs.writeAt (jf, Position.fromInt 0, zeros)
               val () =
                 if syncKind <> SyncOff then
                   SqliteVfs.sync (jf, SqliteVfs.SyncFull)
                 else ()
               val () = SqliteVfs.closeFile jf
             in
               #jf w := NONE
             end)

  fun closeWriterAborted (w : writer) : unit =
    case !(#jf w) of
      NONE => ()
    | SOME jf =>
        (SqliteVfs.closeFile jf handle SqliteVfs.VfsError _ => ();
         #jf w := NONE)

  fun playbackWriter (w : writer, syncKind : sync_kind) : unit =
    case #mode w of
      ModeOff => ()
    | ModeMemory =>
        let
          val ps = #pageSize w
          val dbFile = #dbFile w
          val initPages = #initialDbPages w
          val lockPg = lockBytePage ps
          val hadAny = not (PageMap.isEmpty (!(#memPreImages w)))
          val () =
            PageMap.appi (fn (pgno, origBytes) =>
              if Word32.>= (pgno, 0w1)
                 andalso Word32.<= (pgno, initPages)
                 andalso pgno <> lockPg
              then
                SqliteVfs.writeAt (dbFile, pageOffset (pgno, ps), origBytes)
              else ()) (!(#memPreImages w))
          val targetSize = dbByteSize (initPages, ps)
          val curSize = SqliteVfs.fileSize dbFile
          val () =
            if curSize <> targetSize then
              SqliteVfs.truncate (dbFile, targetSize)
            else ()
          val () =
            if hadAny andalso syncKind <> SyncOff then
              SqliteVfs.sync (dbFile, SqliteVfs.SyncFull)
            else ()
        in
          #memPreImages w := PageMap.empty
        end
    | _ =>
        if not (!(#headerWritten w)) then
          closeWriterAborted w
        else
          let
            val jf = Option.valOf (!(#jf w))
            val ps = #pageSize w
            val secSz = #sectorSize w
            val recSize = 8 + ps
            val total = !(#pageCount w)
            val initPages = #initialDbPages w
            val lockPg = lockBytePage ps
            val dbFile = #dbFile w
            fun loop (i : int, off : Position.int) : unit =
              if i >= total then ()
              else
                let
                  val recBuf = SqliteVfs.readAt (jf, off, recSize)
                  val pgno = Binary.getU32BE (recBuf, 0)
                  val pageBytes = Word8VectorSlice.vector (Word8VectorSlice.slice (recBuf, 4, SOME ps))
                  val storedCk = Binary.getU32BE (recBuf, 4 + ps)
                  val expCk = SqliteFormat.pageChecksum (pageBytes, #nonce w)
                in
                  if pgno <> 0w0
                     andalso storedCk = expCk
                     andalso Word32.<= (pgno, initPages)
                     andalso pgno <> lockPg
                  then
                    SqliteVfs.writeAt (dbFile, pageOffset (pgno, ps), pageBytes)
                  else ();
                  loop (i + 1, Position.+ (off, Position.fromInt recSize))
                end
            val () = loop (0, Position.fromInt secSz)
            val targetSize = dbByteSize (initPages, ps)
            val curSize = SqliteVfs.fileSize dbFile
            val () =
              if curSize <> targetSize then
                SqliteVfs.truncate (dbFile, targetSize)
              else ()
            val () =
              if syncKind <> SyncOff then
                SqliteVfs.sync (dbFile, SqliteVfs.SyncFull)
              else ()
          in
            finishCommit (w, syncKind)
          end

  fun masterNameChecksum (nameBytes : Word8Vector.vector) : Word32.word =
    Word8Vector.foldl (fn (b, acc) => Word32.+ (acc, Word32.fromInt (Word8.toInt b))) 0w0 nameBytes

  fun writeMasterTrailer (w : writer, masterPath : string) : unit =
    if not (isDiskBacked w) orelse masterPath = "" then ()
    else
      (ensureStarted w;
       let
         val jf = Option.valOf (!(#jf w))
         val nameBytes = Byte.stringToBytes masterPath
         val nameLen = Word8Vector.length nameBytes
         val ck = masterNameChecksum nameBytes
         val off0 = !(#nextOffset w)
         val buf = Word8Array.array (4 + nameLen + 16, 0w0)
         val () = Binary.setU32BE (buf, 0, 0w0)
         val () = Word8Array.copyVec {src = nameBytes, dst = buf, di = 4}
         val () = Binary.setU32BE (buf, 4 + nameLen, Word32.fromInt nameLen)
         val () = Binary.setU32BE (buf, 8 + nameLen, ck)
         val () = Word8Array.copyVec {src = SqliteFormat.journalMagic, dst = buf, di = 12 + nameLen}
       in
         SqliteVfs.writeAt (jf, off0, Word8Array.vector buf);
         #nextOffset w := Position.+ (off0, Position.fromInt (4 + nameLen + 16))
       end)

  fun readMasterTrailer (jf : SqliteVfs.file, fsz : Position.int) : string option =
    if Position.< (fsz, Position.fromInt 16) then NONE
    else
      let
        val tail16 = SqliteVfs.readAt (jf, Position.- (fsz, Position.fromInt 16), 16)
        fun matchMagic i =
          if i >= 8 then true
          else if Word8Vector.sub (tail16, 8 + i) = Word8Vector.sub (SqliteFormat.journalMagic, i) then
            matchMagic (i + 1)
          else false
      in
        if not (matchMagic 0) then NONE
        else
          let
            val nameLenW = Binary.getU32BE (tail16, 0)
            val storedCk = Binary.getU32BE (tail16, 4)
          in
            if nameLenW = 0w0 orelse Word32.> (nameLenW, 0w65536) then NONE
            else
              let
                val nameLen = Word32.toInt nameLenW
                val needed = Position.fromInt (16 + nameLen)
              in
                if Position.< (fsz, needed) then NONE
                else
                  let
                    val nameBytes =
                      SqliteVfs.readAt (jf, Position.- (fsz, needed), nameLen)
                  in
                    if masterNameChecksum nameBytes = storedCk then
                      SOME (Byte.bytesToString nameBytes)
                    else NONE
                  end
              end
          end
      end

  fun hasHotJournal (vfs : SqliteVfs.vfs, dbFile : SqliteVfs.file, dbPath : string) : bool =
    if isMemPath dbPath then false
    else
      let
        val jPath = journalPath dbPath
      in
        if not (SqliteVfs.fileExists (vfs, jPath)) then false
        else if SqliteVfs.checkReservedLock dbFile then false
        else
          let
            val jf = SqliteVfs.openFile (vfs, jPath, [SqliteVfs.ReadOnly, SqliteVfs.MainJournal])
            val isHot =
              let
                val fsz = SqliteVfs.fileSize jf
              in
                if Position.< (fsz, Position.fromInt 28) then false
                else
                  let
                    val hdrBuf = SqliteVfs.readAt (jf, Position.fromInt 0, 28)
                  in
                    case SqliteFormat.decodeJournalHeader hdrBuf of
                      NONE => false
                    | SOME jhdr =>
                        let
                          val ps = Word32.toInt (#pageSize jhdr)
                          val secSz = Word32.toInt (#sectorSize jhdr)
                        in
                          isValidPageSize ps andalso secSz >= 28 andalso secSz <= 65536
                        end
                  end
              end
              handle ex => (SqliteVfs.closeFile jf handle SqliteVfs.VfsError _ => (); raise ex)
          in
            SqliteVfs.closeFile jf;
            isHot
          end
          handle SqliteVfs.VfsError _ => false
      end

  fun recoverHotJournal
        {vfs : SqliteVfs.vfs,
         dbFile : SqliteVfs.file,
         dbPath : string,
         syncKind : sync_kind} : int option =
    if isMemPath dbPath then NONE
    else
      let
        val jPath = journalPath dbPath
      in
        if not (SqliteVfs.fileExists (vfs, jPath)) then NONE
        else
          let
            val jf = SqliteVfs.openFile (vfs, jPath, [SqliteVfs.ReadOnly, SqliteVfs.MainJournal])
            val fsz = SqliteVfs.fileSize jf
              handle ex => (SqliteVfs.closeFile jf handle SqliteVfs.VfsError _ => (); raise ex)
            val skipByMaster =
              (case readMasterTrailer (jf, fsz) of
                 NONE => false
               | SOME mjPath => not (SqliteVfs.fileExists (vfs, mjPath)))
              handle ex => (SqliteVfs.closeFile jf handle SqliteVfs.VfsError _ => (); raise ex)
            val recoveredPs : int option ref = ref NONE
            fun playSegment (segOff : Position.int) : unit =
              if Position.> (Position.+ (segOff, Position.fromInt 28), fsz) then ()
              else
                let
                  val hdrBuf = SqliteVfs.readAt (jf, segOff, 28)
                in
                  case SqliteFormat.decodeJournalHeader hdrBuf of
                    NONE => ()
                  | SOME jhdr =>
                      let
                        val ps = Word32.toInt (#pageSize jhdr)
                        val secSz = Word32.toInt (#sectorSize jhdr)
                      in
                        if not (isValidPageSize ps) orelse secSz < 28 orelse secSz > 65536 then ()
                        else
                          let
                            val recSize = 8 + ps
                            val recSizePos = Position.fromInt recSize
                            val maxCount = #pageCount jhdr
                            val initPages = #initialDbPages jhdr
                            val nonce = #nonce jhdr
                            val lockPg = lockBytePage ps
                            fun recLoop (idx : int, off : Position.int) : Position.int =
                              if maxCount >= 0 andalso Int32.fromInt idx >= maxCount then off
                              else if Position.> (Position.+ (off, recSizePos), fsz) then off
                              else
                                let
                                  val recBuf = SqliteVfs.readAt (jf, off, recSize)
                                  val pgno = Binary.getU32BE (recBuf, 0)
                                in
                                  if pgno = 0w0 then off
                                  else
                                    let
                                      val pageBytes =
                                        Word8VectorSlice.vector (Word8VectorSlice.slice (recBuf, 4, SOME ps))
                                      val storedCk = Binary.getU32BE (recBuf, 4 + ps)
                                      val expCk = SqliteFormat.pageChecksum (pageBytes, nonce)
                                    in
                                      if storedCk <> expCk then off
                                      else
                                        (if Word32.<= (pgno, initPages) andalso pgno <> lockPg then
                                           SqliteVfs.writeAt (dbFile, pageOffset (pgno, ps), pageBytes)
                                         else ();
                                         recLoop (idx + 1, Position.+ (off, recSizePos)))
                                    end
                                end
                            val startOff = Position.+ (segOff, Position.fromInt secSz)
                            val endOff = recLoop (0, startOff)
                            val targetSize = dbByteSize (initPages, ps)
                            val curSize = SqliteVfs.fileSize dbFile
                            val () =
                              if curSize <> targetSize then
                                SqliteVfs.truncate (dbFile, targetSize)
                              else ()
                            val () = recoveredPs := SOME ps
                          in
                            if maxCount >= 0 then
                              let
                                val secSzPos = Position.fromInt secSz
                                val rem = Position.rem (endOff, secSzPos)
                                val nextSeg =
                                  if rem = Position.fromInt 0 then endOff
                                  else Position.+ (endOff, Position.- (secSzPos, rem))
                              in
                                if Position.> (nextSeg, segOff) then playSegment nextSeg else ()
                              end
                            else ()
                          end
                      end
                end
            val () =
              (if skipByMaster then () else playSegment (Position.fromInt 0))
              handle ex => (SqliteVfs.closeFile jf handle SqliteVfs.VfsError _ => (); raise ex)
            val () =
              case !recoveredPs of
                NONE => ()
              | SOME _ =>
                  if syncKind <> SyncOff then
                    SqliteVfs.sync (dbFile, SqliteVfs.SyncFull)
                  else ()
            val () = SqliteVfs.closeFile jf
            val () =
              (if SqliteVfs.fileExists (vfs, jPath) then
                 SqliteVfs.deleteFile (vfs, jPath, true)
               else ())
              handle SqliteVfs.VfsError _ => ()
          in
            !recoveredPs
          end
      end
end
