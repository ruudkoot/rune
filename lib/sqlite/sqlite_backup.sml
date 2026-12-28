(* file: lib/sqlite/sqlite_backup.sml *)
(* Stepped online SQLite 3 database backup API (`sqlite3_backup_*` equivalent),
   copying pages atomically while tolerating concurrent writes to the source.

   Implements: SQLITE_BACKUP *)
structure SqliteBackup :> SQLITE_BACKUP =
struct
  datatype step_status =
      More of {remaining : int, pageCount : int}
    | Done of {pageCount : int}

  type backup =
    {src : SqlitePager.pager,
     dest : SqlitePager.pager,
     totalPages : int ref,
     nextPage : int ref,
     lastChangeCounter : Word32.word option ref,
     lastFileVers : Word8Vector.vector option ref,
     done : bool ref,
     finished : bool ref,
     startedDestWrite : bool ref,
     destSavepoint : int option ref}

  fun lockBytePage (pageSize : int) : int =
    (1073741824 div pageSize) + 1

  fun hasHeaderMagic (bytes : Word8Vector.vector) : bool =
    if Word8Vector.length bytes < 16 then false
    else
      let
        fun loop i =
          if i >= 16 then true
          else if Word8.toInt (Word8Vector.sub (bytes, i)) =
                  Char.ord (String.sub (SqliteFormat.headerMagic, i))
          then loop (i + 1)
          else false
      in
        loop 0
      end

  fun sliceFileVers (pg1 : Word8Vector.vector) : Word8Vector.vector =
    Word8VectorSlice.vector (Word8VectorSlice.slice (pg1, 24, SOME 16))

  fun patchPage1JournalBytes (dest : SqlitePager.pager, pg1 : Word8Vector.vector) : Word8Vector.vector =
    if not (hasHeaderMagic pg1) orelse Word8Vector.length pg1 < 100 then pg1
    else
      let
        val wantVer : Word8.word =
          case SqlitePager.journalMode dest of
            SqlitePager.JournalWal => 0w2
          | _ => 0w1
        val curW = Word8Vector.sub (pg1, 18)
        val curR = Word8Vector.sub (pg1, 19)
      in
        if curW = wantVer andalso curR = wantVer then pg1
        else
          let
            val arr = Word8Array.array (Word8Vector.length pg1, 0w0)
          in
            Word8Array.copyVec {src = pg1, dst = arr, di = 0};
            Word8Array.update (arr, 18, wantVer);
            Word8Array.update (arr, 19, wantVer);
            Word8Array.vector arr
          end
      end

  fun withSrcRead (src : SqlitePager.pager, f : unit -> 'a) : 'a =
    let
      val weBegan = not (SqlitePagerInternal.inRead src orelse SqlitePagerInternal.inWrite src)
      val () = if weBegan then SqlitePager.beginRead src else ()
    in
      let
        val res = f ()
        val () = if weBegan then SqlitePager.endRead src else ()
      in
        res
      end
      handle ex =>
        (if weBegan then (SqlitePager.endRead src handle SqlitePager.PagerError _ => ()) else ();
         raise ex)
    end

  fun readSrcMeta (src : SqlitePager.pager)
      : int * Word32.word option * Word8Vector.vector option * Word8Vector.vector option =
    let
      val pc = Word32.toInt (SqlitePager.pageCount src)
    in
      if pc <= 0 then (0, NONE, NONE, NONE)
      else
        let
          val pg1 = SqlitePager.getPage (src, 0w1)
        in
          if hasHeaderMagic pg1 andalso Word8Vector.length pg1 >= 100 then
            (pc, SOME (Binary.getU32BE (pg1, 24)), SOME (sliceFileVers pg1), SOME pg1)
          else
            (pc, NONE, NONE, SOME pg1)
        end
    end

  fun init {dest : SqlitePager.pager, src : SqlitePager.pager} : backup =
    let
      val () =
        if SqlitePagerInternal.samePager (dest, src) then
          raise SqlitePager.PagerError (SqliteVfs.IoOther "backup", "source and destination pagers must be distinct")
        else if SqlitePagerInternal.isReadOnly dest then
          raise SqlitePager.PagerError (SqliteVfs.IoAcces, "destination database is read-only")
        else ()
      val _ = SqlitePager.pageSize src
      val _ = SqlitePager.pageSize dest
      val (startedWrite, spOpt) =
        if SqlitePagerInternal.inWrite dest then
          (false, SOME (SqlitePager.savepoint dest))
        else
          (SqlitePager.beginWrite dest; (true, NONE))
      val (pc, ccOpt, versOpt, _) =
        withSrcRead (src, fn () => readSrcMeta src)
        handle ex =>
          (if startedWrite then (SqlitePager.rollback dest handle SqlitePager.PagerError _ => ())
           else
             case spOpt of
               SOME sp =>
                 (SqlitePager.rollbackToSavepoint (dest, sp) handle SqlitePager.PagerError _ => ();
                  SqlitePager.releaseSavepoint (dest, sp) handle SqlitePager.PagerError _ => ())
             | NONE => ();
           raise ex)
    in
      {src = src,
       dest = dest,
       totalPages = ref pc,
       nextPage = ref 1,
       lastChangeCounter = ref ccOpt,
       lastFileVers = ref versOpt,
       done = ref false,
       finished = ref false,
       startedDestWrite = ref startedWrite,
       destSavepoint = ref spOpt}
    end

  fun remaining (b : backup) : int =
    if !(#done b) then 0
    else Int.max (0, !(#totalPages b) - !(#nextPage b) + 1)

  fun pageCount (b : backup) : int = !(#totalPages b)

  fun step (b : backup, nPages : int) : step_status =
    let
      val () =
        if !(#finished b) then
          raise SqlitePager.PagerError (SqliteVfs.IoOther "backup", "backup already finished")
        else ()
    in
      if !(#done b) then
        Done {pageCount = !(#totalPages b)}
      else
        let
          val src = #src b
          val dest = #dest b
          val () =
            withSrcRead (src, fn () =>
              let
                val (curPc, curCc, curVers, pg1Opt) = readSrcMeta src
                val srcChanged =
                  !(#nextPage b) > 1 andalso
                  (curPc <> !(#totalPages b) orelse
                   curCc <> !(#lastChangeCounter b) orelse
                   curVers <> !(#lastFileVers b))
                val () =
                  if srcChanged then
                    #nextPage b := 1
                  else ()
                val () = #totalPages b := curPc
                val () = #lastChangeCounter b := curCc
                val () = #lastFileVers b := curVers
              in
                if curPc = 0 then
                  (if Word32.> (SqlitePager.pageCount dest, 0w0) then
                     SqlitePager.truncatePages (dest, 0w0)
                   else ();
                   #done b := true)
                else
                  let
                    val srcPs = SqlitePager.pageSize src
                    val lockPg = lockBytePage srcPs
                    val startPg = !(#nextPage b)
                    val endPg =
                      if nPages < 0 then curPc
                      else if nPages = 0 then startPg - 1
                      else if nPages > curPc - startPg + 1 then curPc
                      else startPg + nPages - 1
                    fun copyPage (pg : int) : unit =
                      if pg = lockPg then ()
                      else if pg = 1 then
                        let
                          val rawPg1 =
                            case pg1Opt of
                              SOME v => v
                            | NONE => SqlitePager.getPage (src, 0w1)
                          val () =
                            if SqlitePager.pageCount dest = 0w0 andalso SqlitePager.pageSize dest <> srcPs then
                              if hasHeaderMagic rawPg1 andalso Word8Vector.length rawPg1 >= 100 then
                                let
                                  val hdr =
                                    SqliteFormat.decodeDbHeader rawPg1
                                    handle SqliteFormat.FormatError m =>
                                      raise SqlitePager.PagerError (SqliteVfs.IoCorrupt, m)
                                in
                                  SqlitePager.setDbHeader (dest, hdr)
                                end
                              else ()
                            else if SqlitePager.pageSize dest <> srcPs then
                              raise SqlitePager.PagerError
                                (SqliteVfs.IoOther "backup", "destination page size mismatch")
                            else ()
                          val patched = patchPage1JournalBytes (dest, rawPg1)
                        in
                          SqlitePager.writePage (dest, 0w1, patched)
                        end
                      else
                        let
                          val bytes = SqlitePager.getPage (src, Word32.fromInt pg)
                        in
                          SqlitePager.writePage (dest, Word32.fromInt pg, bytes)
                        end
                    fun loop pg =
                      if pg > endPg then ()
                      else (copyPage pg; loop (pg + 1))
                  in
                    loop startPg;
                    #nextPage b := endPg + 1;
                    if !(#nextPage b) > curPc then
                      (if Word32.> (SqlitePager.pageCount dest, Word32.fromInt curPc) then
                         SqlitePager.truncatePages (dest, Word32.fromInt curPc)
                       else ();
                       #done b := true)
                    else ()
                  end
              end)
        in
          if !(#done b) then
            Done {pageCount = !(#totalPages b)}
          else
            More {remaining = remaining b, pageCount = !(#totalPages b)}
        end
    end

  fun finish (b : backup) : unit =
    if !(#finished b) then ()
    else
      let
        val () = #finished b := true
        val dest = #dest b
      in
        if !(#done b) then
          if !(#startedDestWrite b) then
            (SqlitePager.commit dest
             handle ex =>
               (SqlitePager.rollback dest handle SqlitePager.PagerError _ => ();
                raise ex))
          else
            (case !(#destSavepoint b) of
               SOME sp => SqlitePager.releaseSavepoint (dest, sp)
             | NONE => ())
        else
          if !(#startedDestWrite b) then
            SqlitePager.rollback dest handle SqlitePager.PagerError _ => ()
          else
            (case !(#destSavepoint b) of
               SOME sp =>
                 (SqlitePager.rollbackToSavepoint (dest, sp) handle SqlitePager.PagerError _ => ();
                  SqlitePager.releaseSavepoint (dest, sp) handle SqlitePager.PagerError _ => ())
             | NONE => ())
      end
end
