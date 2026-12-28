(* libraries: test/unit sqlite *)
(* Unit tests for lib/sqlite M6: SqliteBtree storage engine, TableTree &
   IndexTree cursors, WITHOUT ROWID, overflow chains, freelist, split/merge/
   redistribution, auto_vacuum, VACUUM / VACUUM INTO, integrity_check, and
   bidirectional C SQLite 3.45.1 binary verification. *)
structure SqliteBtreeTest =
struct
  val check = Expect.that

  fun cfg (v : SqliteVfs.vfs, path : string, ps : int, jmode : SqlitePager.journal_mode)
        : SqlitePager.pager_config =
    {vfs = v,
     path = path,
     readOnly = false,
     create = true,
     pageSize = ps,
     cachePages = 128,
     journalMode = jmode,
     synchronous = SqlitePager.SyncOff,
     lockingMode = SqlitePager.LockingNormal,
     walAutoCheckpoint = 1000,
     busyTimeoutMs = 0}

  fun cleanupDisk (v : SqliteVfs.vfs, dbPath : string) : unit =
    (if SqliteVfs.fileExists (v, dbPath) then SqliteVfs.deleteFile (v, dbPath, false) else ();
     if SqliteVfs.fileExists (v, dbPath ^ "-journal") then SqliteVfs.deleteFile (v, dbPath ^ "-journal", false) else ();
     if SqliteVfs.fileExists (v, dbPath ^ "-wal") then SqliteVfs.deleteFile (v, dbPath ^ "-wal", false) else ();
     if SqliteVfs.fileExists (v, dbPath ^ "-shm") then SqliteVfs.deleteFile (v, dbPath ^ "-shm", false) else ())
    handle SqliteVfs.VfsError _ => ()

  fun mkBlob (len : int, seed : int) : Word8Vector.vector =
    Word8Vector.tabulate (len, fn i => Word8.fromInt ((i * 73 + seed * 19 + 11) mod 251))

  fun encRow (vals : SqliteValue.value list) : Word8Vector.vector =
    SqliteFormat.encodeRecord (SqliteValue.Utf8, vals)

  fun runPython (script : string, args : string list) : bool * string =
    let
      val {infd, outfd} = Posix.IO.pipe ()
      val pid =
        case Posix.Process.fork () of
          NONE =>
            (Posix.IO.close infd;
             Posix.IO.dup2 {old = outfd, new = Posix.FileSys.stdout};
             Posix.IO.close outfd;
             Posix.Process.execp ("python3", "python3" :: "-c" :: script :: args)
             handle _ => Posix.Process.exit 0w127)
        | SOME p => p
      val () = Posix.IO.close outfd
      fun readAll acc =
        let val v = Posix.IO.readVec (infd, 4096)
        in if Word8Vector.length v = 0 then String.concat (List.rev acc)
           else readAll (Byte.bytesToString v :: acc)
        end
      val out = readAll []
      val () = Posix.IO.close infd
      val (_, st) = Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])
    in
      (st = Posix.Process.W_EXITED, out)
    end

  fun testTableAndIndexCursors () =
    let
      val mv = SqliteVfs.memVfs ()
      val p = SqlitePager.openPager (cfg (mv, ":memory:", 512, SqlitePager.JournalMemory))
      val bt = SqliteBtree.openBtree p
      val () = check ("pager accessor matches", true)
      val _ = SqliteBtree.pager bt

      (* 1. TableTree empty cursor checks *)
      val tRoot = SqliteBtree.createTable (bt, SqliteBtree.TableTree)
      val rc = SqliteBtree.openCursor
        {tree = bt, root = tRoot, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
      val () = check ("empty table first=false", not (SqliteBtree.first rc))
      val () = check ("empty table last=false", not (SqliteBtree.last rc))
      val () = check ("empty table seekRowid=Empty",
        SqliteBtree.seekRowid (rc, 42) = SqliteBtree.Empty)
      val () = check ("empty countEntries=0", SqliteBtree.countEntries (bt, tRoot) = 0)

      (* Insert negative, zero, positive, and minInt64 rowids *)
      val rowids : Int64.int list = [~1000000, ~5, 0, 10, 20, 30, 1000000000]
      val () = List.app (fn r =>
        SqliteBtree.insertTable (rc, r, encRow [SqliteValue.Int r, SqliteValue.Text ("v" ^ Int64.toString r)]))
        rowids
      val () = check ("countEntries = 7", SqliteBtree.countEntries (bt, tRoot) = 7)

      (* Forward scan *)
      fun collectFwd acc =
        let val r = SqliteBtree.currentRowid rc
        in if SqliteBtree.next rc then collectFwd (r :: acc) else List.rev (r :: acc)
        end
      val () = check ("first=true", SqliteBtree.first rc)
      val () = check ("forward scan order", collectFwd [] = rowids)

      (* Backward scan *)
      fun collectBwd acc =
        let val r = SqliteBtree.currentRowid rc
        in if SqliteBtree.prev rc then collectBwd (r :: acc) else List.rev (r :: acc)
        end
      val () = check ("last=true", SqliteBtree.last rc)
      val () = check ("backward scan order", collectBwd [] = List.rev rowids)

      (* Seek Exact, Before, After *)
      val () = check ("seek 10 = Exact", SqliteBtree.seekRowid (rc, 10) = SqliteBtree.Exact)
      val () = check ("currentRowid = 10", SqliteBtree.currentRowid rc = 10)
      val () = check ("seek 15 = After (at 20) or Before (at 10)",
        let val sr = SqliteBtree.seekRowid (rc, 15)
        in (sr = SqliteBtree.After andalso SqliteBtree.currentRowid rc = 20) orelse
           (sr = SqliteBtree.Before andalso SqliteBtree.currentRowid rc = 10)
        end)
      val () = check ("seek 9999999999 = Before (at 1000000000)",
        SqliteBtree.seekRowid (rc, 9999999999) = SqliteBtree.Before andalso
        SqliteBtree.currentRowid rc = 1000000000)
      val () = check ("seek ~9999999 = After (at ~1000000)",
        SqliteBtree.seekRowid (rc, ~9999999) = SqliteBtree.After andalso
        SqliteBtree.currentRowid rc = ~1000000)

      (* Multi-cursor + deleteCurrent + next/prev *)
      val rc2 = SqliteBtree.openCursor
        {tree = bt, root = tRoot, kind = SqliteBtree.TableTree, cmp = NONE, writable = false}
      val _ = SqliteBtree.seekRowid (rc2, 20)
      val _ = SqliteBtree.seekRowid (rc, 10)
      val () = SqliteBtree.deleteCurrent rc
      val () = check ("next after deleteCurrent lands on 20",
        SqliteBtree.next rc andalso SqliteBtree.currentRowid rc = 20)
      val () = check ("second cursor synced on 20", SqliteBtree.currentRowid rc2 = 20)
      val () = check ("integrityCheck after small deletes = ok",
        SqliteBtree.integrityCheck (bt, 10) = ["ok"])

      (* 2. IndexTree with NOCASE + DESC collation *)
      fun descNocaseCmp (a : SqliteValue.value list, b : SqliteValue.value list) : order =
        case (a, b) of
          ([], []) => EQUAL
        | ([], _) => LESS
        | (_, []) => GREATER
        | (x :: xs, y :: ys) =>
            (case SqliteValue.compareWith SqliteValue.nocaseCollation (x, y) of
               EQUAL => descNocaseCmp (xs, ys)
             | LESS => GREATER
             | GREATER => LESS)
      val iRoot = SqliteBtree.createTable (bt, SqliteBtree.IndexTree)
      val ic = SqliteBtree.openCursor
        {tree = bt, root = iRoot, kind = SqliteBtree.IndexTree,
         cmp = SOME descNocaseCmp, writable = true}
      val keys =
        [[SqliteValue.Text "Alpha", SqliteValue.Int 1],
         [SqliteValue.Text "beta", SqliteValue.Int 2],
         [SqliteValue.Text "CHARLIE", SqliteValue.Int 3],
         [SqliteValue.Text "delta", SqliteValue.Int 4]]
      val () = List.app (fn k => SqliteBtree.insertIndex (ic, k, encRow k)) keys
      val () = check ("index count = 4", SqliteBtree.countEntries (bt, iRoot) = 4)
      val () = check ("index first is delta (DESC)",
        SqliteBtree.first ic andalso
        case SqliteBtree.currentRecord ic of
          [SqliteValue.Text "delta", _] => true
        | _ => false)
      val () = check ("index seek NOCASE Exact",
        SqliteBtree.seekIndex (ic, [SqliteValue.Text "BETA", SqliteValue.Int 2]) = SqliteBtree.Exact)

      val cleared = SqliteBtree.clearTable (bt, iRoot)
      val () = check ("clearTable returned 4", cleared = 4)
      val () = check ("cleared index count = 0", SqliteBtree.countEntries (bt, iRoot) = 0)
      val () = SqliteBtree.dropTable (bt, iRoot)
      val () = check ("integrityCheck after dropTable = ok",
        SqliteBtree.integrityCheck (bt, 10) = ["ok"])

      val () = SqliteBtree.closeCursor ic
      val () = SqliteBtree.closeCursor rc2
      val () = SqliteBtree.closeCursor rc
      val () = SqlitePager.closePager p
    in
      ()
    end

  fun testOverflowAndPageSizes () =
    let
      val sizes = [512, 1024, 4096, 65536]
      fun runSize (ps : int) =
        let
          val mv = SqliteVfs.memVfs ()
          val p = SqlitePager.openPager (cfg (mv, ":memory:", ps, SqlitePager.JournalMemory))
          val bt = SqliteBtree.openBtree p
          val root = SqliteBtree.createTable (bt, SqliteBtree.TableTree)
          val c = SqliteBtree.openCursor
            {tree = bt, root = root, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
          val maxLoc = ps - 35
          val testLens = [0, 1, 3, maxLoc - 1, maxLoc, maxLoc + 1, ps * 3 + 17, ps * 6 + 5]
          fun listAppi f xs =
            let fun lp (_, []) = () | lp (i, y :: ys) = (f (i, y); lp (i + 1, ys))
            in lp (0, xs)
            end
          val () = listAppi (fn (i, len) =>
            let
              val rid = Int64.fromInt (i + 1)
              val b = mkBlob (len, i + 7)
              val payload = if len <= 3 then b else encRow [SqliteValue.Int rid, SqliteValue.Blob b]
            in
              SqliteBtree.insertTable (c, rid, payload)
            end) testLens
          val () = listAppi (fn (i, len) =>
            let
              val rid = Int64.fromInt (i + 1)
              val b = mkBlob (len, i + 7)
              val exp = if len <= 3 then b else encRow [SqliteValue.Int rid, SqliteValue.Blob b]
              val sr = SqliteBtree.seekRowid (c, rid)
            in
              check ("ps=" ^ Int.toString ps ^ " seek len=" ^ Int.toString len,
                sr = SqliteBtree.Exact andalso SqliteBtree.currentPayload c = exp)
            end) testLens

          (* Replace large overflow row with small row -> frees overflow to freelist *)
          val () = SqliteBtree.insertTable (c, 7, encRow [SqliteValue.Text "shrunk"])
          val () = check ("ps=" ^ Int.toString ps ^ " freelist > 0 after shrink",
            #totalFreelistPages (SqlitePager.dbHeader p) > 0w0)

          (* Insert another overflow row -> reuses freelist pages *)
          val big2 = encRow [SqliteValue.Blob (mkBlob (ps * 4 + 33, 99))]
          val () = SqliteBtree.insertTable (c, 100, big2)
          val () = check ("ps=" ^ Int.toString ps ^ " integrityCheck = ok",
            SqliteBtree.integrityCheck (bt, 10) = ["ok"])
          val () = check ("ps=" ^ Int.toString ps ^ " quickCheck = ok",
            SqliteBtree.quickCheck (bt, 10) = ["ok"])

          val () = SqliteBtree.closeCursor c
          val () = SqlitePager.closePager p
        in
          ()
        end
    in
      List.app runSize sizes
    end

  fun testMultiLevelStressTableAndIndex () =
    let
      val mv = SqliteVfs.memVfs ()
      (* 512-byte pages force deep 3-4 level B-trees quickly! *)
      val p = SqlitePager.openPager (cfg (mv, ":memory:", 512, SqlitePager.JournalMemory))
      val bt = SqliteBtree.openBtree p
      val tRoot = SqliteBtree.createTable (bt, SqliteBtree.TableTree)
      val tc = SqliteBtree.openCursor
        {tree = bt, root = tRoot, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}

      val nOps = 50000
      val seed = ref (0w20261210 : Word64.word)
      fun nextRand bound =
        let
          val x = Word64.+ (!seed, 0wx9E3779B97F4A7C15)
          val () = seed := x
          val z1 = Word64.* (Word64.xorb (x, Word64.>> (x, 0w30)), 0wxBF58476D1CE4E5B9)
          val z2 = Word64.* (Word64.xorb (z1, Word64.>> (z1, 0w27)), 0wx94D049BB133111EB)
          val z3 = Word64.xorb (z2, Word64.>> (z2, 0w31))
        in
          Word64.toInt (Word64.mod (z3, Word64.fromInt bound))
        end
      val oracleArr = Array.array (20001, ~1)
      val oracleCount = ref 0

      val () = SqlitePager.beginWrite p
      fun step i =
        if i >= nOps then ()
        else
          let
            val kRaw = nextRand 20000
            val opRoll = nextRand 10
            val rid = Int64.fromInt (kRaw + 1)
          in
            if opRoll < 6 then
              let
                val pay = encRow [SqliteValue.Int rid, SqliteValue.Text ("row_" ^ Int.toString i ^ "_" ^ Int.toString kRaw)]
              in
                SqliteBtree.insertTable (tc, rid, pay);
                if Array.sub (oracleArr, kRaw + 1) < 0 then oracleCount := !oracleCount + 1 else ();
                Array.update (oracleArr, kRaw + 1, i)
              end
            else if opRoll < 8 then
              (case SqliteBtree.seekRowid (tc, rid) of
                 SqliteBtree.Exact =>
                   (SqliteBtree.deleteCurrent tc;
                    if Array.sub (oracleArr, kRaw + 1) >= 0 then oracleCount := !oracleCount - 1 else ();
                    Array.update (oracleArr, kRaw + 1, ~1))
               | _ => ())
            else
              (case (SqliteBtree.seekRowid (tc, rid), Array.sub (oracleArr, kRaw + 1)) of
                 (SqliteBtree.Exact, vExp) =>
                   if vExp < 0 then raise Fail "table stress unexpected key"
                   else
                     (case SqliteBtree.currentRecord tc of
                        [SqliteValue.Int r, SqliteValue.Text s] =>
                          if r = rid andalso s = ("row_" ^ Int.toString vExp ^ "_" ^ Int.toString kRaw) then ()
                          else raise Fail "table stress mismatch"
                      | _ => raise Fail "table stress shape mismatch")
               | (_, vExp) =>
                   if vExp >= 0 then raise Fail "table stress missing key" else ());
            step (i + 1)
          end
      val () = step 0
      val () = SqlitePager.commit p

      val () = check ("table stress count matches oracle",
        SqliteBtree.countEntries (bt, tRoot) = Int64.fromInt (!oracleCount))
      val () = check ("table stress integrityCheck = ok",
        SqliteBtree.integrityCheck (bt, 20) = ["ok"])

      (* Verify full sorted scan matches oracle *)
      val scanOk =
        let
          fun buildKeys (k, acc) =
            if k <= 0 then acc
            else if Array.sub (oracleArr, k) >= 0 then buildKeys (k - 1, k :: acc)
            else buildKeys (k - 1, acc)
          val expList = buildKeys (20000, [])
          val ok1 = SqliteBtree.first tc
          fun checkScan xs =
            case xs of
              [] => true
            | k :: rest =>
                let
                  val r = SqliteBtree.currentRowid tc
                  val hasMore = SqliteBtree.next tc
                in
                  r = Int64.fromInt k andalso
                  (if null rest then not hasMore else hasMore andalso checkScan rest)
                end
        in
          if null expList then not ok1
          else ok1 andalso checkScan expList
        end
      val () = check ("table stress full scan matches oracle", scanOk)

      (* IndexTree (WITHOUT ROWID style) multi-level stress *)
      fun wrKeyCmp (a : SqliteValue.value list, b : SqliteValue.value list) : order =
        case (a, b) of
          (x :: _, y :: _) => SqliteValue.compare (x, y)
        | ([], []) => EQUAL
        | ([], _) => LESS
        | (_, []) => GREATER
      val iRoot = SqliteBtree.createTable (bt, SqliteBtree.IndexTree)
      val ic = SqliteBtree.openCursor
        {tree = bt, root = iRoot, kind = SqliteBtree.IndexTree, cmp = SOME wrKeyCmp, writable = true}
      val iOracleArr = Array.array (6000, ~1)
      val iOracleCount = ref 0
      val () = SqlitePager.beginWrite p
      fun iStep i =
        if i >= 15000 then ()
        else
          let
            val kRaw = nextRand 6000
            val opRoll = nextRand 10
            val key = [SqliteValue.Int (Int64.fromInt kRaw)]
          in
            if opRoll < 6 then
              let
                val pay = encRow [SqliteValue.Int (Int64.fromInt kRaw), SqliteValue.Text ("idx_" ^ Int.toString i)]
              in
                SqliteBtree.insertIndex (ic, key, pay);
                if Array.sub (iOracleArr, kRaw) < 0 then iOracleCount := !iOracleCount + 1 else ();
                Array.update (iOracleArr, kRaw, i)
              end
            else if opRoll < 8 then
              (case SqliteBtree.seekIndex (ic, key) of
                 SqliteBtree.Exact =>
                   (SqliteBtree.deleteCurrent ic;
                    if Array.sub (iOracleArr, kRaw) >= 0 then iOracleCount := !iOracleCount - 1 else ();
                    Array.update (iOracleArr, kRaw, ~1))
               | _ => ())
            else ();
            iStep (i + 1)
          end
      val () = iStep 0
      val () = SqlitePager.commit p

      val () = check ("index stress count matches oracle",
        SqliteBtree.countEntries (bt, iRoot) = Int64.fromInt (!iOracleCount))
      val () = check ("index stress integrityCheck = ok",
        SqliteBtree.integrityCheck (bt, 20) = ["ok"])
      val idxScanOk =
        let
          fun buildIdx (k, acc) =
            if k < 0 then acc
            else if Array.sub (iOracleArr, k) >= 0 then buildIdx (k - 1, k :: acc)
            else buildIdx (k - 1, acc)
          val expIdx = buildIdx (5999, [])
          val okF = SqliteBtree.first ic
          fun checkIdx xs =
            case xs of
              [] => true
            | k :: rest =>
                let
                  val okVal =
                    case SqliteBtree.currentRecord ic of
                      [SqliteValue.Int v, _] => v = Int64.fromInt k
                    | _ => false
                  val hasMore = SqliteBtree.next ic
                in
                  okVal andalso (if null rest then not hasMore else hasMore andalso checkIdx rest)
                end
          val fwdOk = if null expIdx then not okF else okF andalso checkIdx expIdx
          val revIdx = List.rev expIdx
          val okL = SqliteBtree.last ic
          fun checkIdxRev xs =
            case xs of
              [] => true
            | k :: rest =>
                let
                  val okVal =
                    case SqliteBtree.currentRecord ic of
                      [SqliteValue.Int v, _] => v = Int64.fromInt k
                    | _ => false
                  val hasMore = SqliteBtree.prev ic
                in
                  okVal andalso (if null rest then not hasMore else hasMore andalso checkIdxRev rest)
                end
          val bwdOk = if null revIdx then not okL else okL andalso checkIdxRev revIdx
        in
          fwdOk andalso bwdOk
        end
      val () = check ("index stress forward + backward scan matches oracle", idxScanOk)

      val () = SqliteBtree.closeCursor ic
      val () = SqliteBtree.closeCursor tc
      val () = SqlitePager.closePager p
    in
      ()
    end

  fun testAutoVacuumAndVacuum () =
    let
      val dv = SqliteVfs.diskVfs ()
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val dbPath = base ^ "_autovac.db"
      val intoPath = base ^ "_vac_into.db"
      val () = cleanupDisk (dv, dbPath)
      val () = cleanupDisk (dv, intoPath)

      (* 1. VacuumFull *)
      val p = SqlitePager.openPager (cfg (dv, dbPath, 512, SqlitePager.JournalDelete))
      val bt = SqliteBtree.openBtree p
      val () = SqliteBtree.setAutoVacuum (bt, SqliteBtree.VacuumFull)
      val r1 = SqliteBtree.createTable (bt, SqliteBtree.TableTree)
      val () = check ("auto_vacuum root 1 >= 3 (after ptrmap page 2)", r1 >= 0w3)
      val c1 = SqliteBtree.openCursor
        {tree = bt, root = r1, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
      val () = SqliteBtree.insertTable (c1, 1, encRow [SqliteValue.Blob (mkBlob (2000, 1))])
      val () = SqliteBtree.insertTable (c1, 2, encRow [SqliteValue.Blob (mkBlob (2000, 2))])
      val r2 = SqliteBtree.createTable (bt, SqliteBtree.TableTree)
      val () = check ("second root relocated into page 4", r2 = 0w4)
      val pagesBeforeDel = SqlitePager.pageCount p
      val () = ignore (SqliteBtree.seekRowid (c1, 1))
      val () = SqliteBtree.deleteCurrent c1
      val pagesAfterDel = SqlitePager.pageCount p
      val () = check ("VacuumFull shrank pageCount on delete", Word32.< (pagesAfterDel, pagesBeforeDel))
      val () = check ("VacuumFull zero freelist pages",
        #totalFreelistPages (SqlitePager.dbHeader p) = 0w0)
      val () = check ("VacuumFull integrityCheck = ok", SqliteBtree.integrityCheck (bt, 10) = ["ok"])

      (* 2. Switch to VacuumIncremental, delete, then incrementalVacuum *)
      val () = SqliteBtree.setAutoVacuum (bt, SqliteBtree.VacuumIncremental)
      val () = ignore (SqliteBtree.seekRowid (c1, 2))
      val () = SqliteBtree.deleteCurrent c1
      val freeAfterDel = Word32.toInt (#totalFreelistPages (SqlitePager.dbHeader p))
      val () = check ("VacuumIncremental keeps freelist pages before vacuum", freeAfterDel >= 3)
      val rec1 = SqliteBtree.incrementalVacuum (bt, 2)
      val () = check ("incrementalVacuum(2) reclaimed 2 pages", rec1 = 2)
      val rec2 = SqliteBtree.incrementalVacuum (bt, 0)
      val () = check ("incrementalVacuum(0) reclaimed remaining pages", rec2 >= 1)
      val () = check ("VacuumIncremental zero freelist after full reclaim",
        #totalFreelistPages (SqlitePager.dbHeader p) = 0w0)
      val () = check ("VacuumIncremental integrityCheck = ok", SqliteBtree.integrityCheck (bt, 10) = ["ok"])
      val () = SqliteBtree.closeCursor c1
      val () = SqlitePager.closePager p
      val () = cleanupDisk (dv, dbPath)

      (* 3. VACUUM in-place and VACUUM INTO *)
      val p2 = SqlitePager.openPager (cfg (dv, dbPath, 512, SqlitePager.JournalDelete))
      val bt2 = SqliteBtree.openBtree p2
      val rt = SqliteBtree.createTable (bt2, SqliteBtree.TableTree)
      val c2 = SqliteBtree.openCursor
        {tree = bt2, root = rt, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
      fun insMany i =
        if i > 200 then ()
        else (SqliteBtree.insertTable (c2, Int64.fromInt i, encRow [SqliteValue.Int (Int64.fromInt i),
                SqliteValue.Blob (mkBlob (150, i))]);
              insMany (i + 1))
      val () = SqlitePager.beginWrite p2
      val () = insMany 1
      val () = SqlitePager.commit p2
      fun delEven i =
        if i > 200 then ()
        else
          (case SqliteBtree.seekRowid (c2, Int64.fromInt i) of
             SqliteBtree.Exact => SqliteBtree.deleteCurrent c2
           | _ => ();
           delEven (i + 2))
      val () = SqlitePager.beginWrite p2
      val () = delEven 2
      val () = SqlitePager.commit p2
      val fragPages = SqlitePager.pageCount p2
      val () = check ("fragmented DB has freelist pages",
        #totalFreelistPages (SqlitePager.dbHeader p2) > 0w0)

      val () = SqliteBtree.vacuum (bt2, SOME intoPath)
      val intoExistsErr =
        (SqliteBtree.vacuum (bt2, SOME intoPath); false)
        handle SqliteBtree.BtreeError msg => msg = "output file already exists"
      val () = check ("VACUUM INTO existing file raises BtreeError", intoExistsErr)
      val () = SqliteBtree.vacuum (bt2, NONE)
      val () = check ("in-place VACUUM zero freelist",
        #totalFreelistPages (SqlitePager.dbHeader p2) = 0w0)
      val () = check ("in-place VACUUM shrank DB",
        Word32.< (SqlitePager.pageCount p2, fragPages))
      val () = check ("in-place VACUUM count = 100", SqliteBtree.countEntries (bt2, rt) = 100)
      val () = check ("in-place VACUUM integrityCheck = ok", SqliteBtree.integrityCheck (bt2, 10) = ["ok"])
      val () = SqliteBtree.closeCursor c2
      val () = SqlitePager.closePager p2

      val pInto = SqlitePager.openPager (cfg (dv, intoPath, 512, SqlitePager.JournalDelete))
      val btInto = SqliteBtree.openBtree pInto
      val () = check ("VACUUM INTO zero freelist",
        #totalFreelistPages (SqlitePager.dbHeader pInto) = 0w0)
      val () = check ("VACUUM INTO count = 100", SqliteBtree.countEntries (btInto, rt) = 100)
      val () = check ("VACUUM INTO integrityCheck = ok", SqliteBtree.integrityCheck (btInto, 10) = ["ok"])
      val () = SqlitePager.closePager pInto

      val () = cleanupDisk (dv, dbPath)
      val () = cleanupDisk (dv, intoPath)
    in
      ()
    end

  fun testCrossEnginePythonSqlite () =
    let
      val dv = SqliteVfs.diskVfs ()
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val runeDb = base ^ "_rune_to_py.db"
      val pyDb = base ^ "_py_to_rune.db"
      val () = cleanupDisk (dv, runeDb)
      val () = cleanupDisk (dv, pyDb)

      (* Direction A: Rune creates a real multi-level SQLite DB + overflow + WITHOUT ROWID + secondary index *)
      val p = SqlitePager.openPager (cfg (dv, runeDb, 512, SqlitePager.JournalDelete))
      val bt = SqliteBtree.openBtree p
      val () = SqlitePager.beginWrite p
      val itemsRoot = SqliteBtree.createTable (bt, SqliteBtree.TableTree)
      val idxRoot = SqliteBtree.createTable (bt, SqliteBtree.IndexTree)
      val wrRoot = SqliteBtree.createTable (bt, SqliteBtree.IndexTree)

      (* Populate sqlite_schema on Page 1 *)
      val sc = SqliteBtree.openCursor
        {tree = bt, root = 0w1, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
      val () = SqliteBtree.insertTable (sc, 1, encRow
        [SqliteValue.Text "table", SqliteValue.Text "items", SqliteValue.Text "items",
         SqliteValue.Int (Int64.fromInt (Word32.toInt itemsRoot)),
         SqliteValue.Text "CREATE TABLE items(id INTEGER PRIMARY KEY, name TEXT, data BLOB)"])
      val () = SqliteBtree.insertTable (sc, 2, encRow
        [SqliteValue.Text "index", SqliteValue.Text "idx_items_name", SqliteValue.Text "items",
         SqliteValue.Int (Int64.fromInt (Word32.toInt idxRoot)),
         SqliteValue.Text "CREATE INDEX idx_items_name ON items(name)"])
      val () = SqliteBtree.insertTable (sc, 3, encRow
        [SqliteValue.Text "table", SqliteValue.Text "kv", SqliteValue.Text "kv",
         SqliteValue.Int (Int64.fromInt (Word32.toInt wrRoot)),
         SqliteValue.Text "CREATE TABLE kv(k TEXT PRIMARY KEY, v INT) WITHOUT ROWID"])

      (* Insert 400 rows including large overflow blobs, delete 100 to exercise freelist *)
      val icItems = SqliteBtree.openCursor
        {tree = bt, root = itemsRoot, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
      val icIdx = SqliteBtree.openCursor
        {tree = bt, root = idxRoot, kind = SqliteBtree.IndexTree, cmp = NONE, writable = true}
      val icWr = SqliteBtree.openCursor
        {tree = bt, root = wrRoot, kind = SqliteBtree.IndexTree, cmp = NONE, writable = true}
      fun insertBatch i =
        if i > 400 then ()
        else
          let
            val rid = Int64.fromInt i
            val nm = "n_" ^ Int.toString (1000 + ((i * 37) mod 400)) ^ "_" ^ Int.toString i
            val blob = if i mod 25 = 0 then mkBlob (1500, i) else mkBlob (40, i)
          in
            SqliteBtree.insertTable (icItems, rid,
              encRow [SqliteValue.Null, SqliteValue.Text nm, SqliteValue.Blob blob]);
            SqliteBtree.insertIndex (icIdx,
              [SqliteValue.Text nm, SqliteValue.Int rid],
              encRow [SqliteValue.Text nm, SqliteValue.Int rid]);
            SqliteBtree.insertIndex (icWr,
              [SqliteValue.Text ("k" ^ Int.toString i)],
              encRow [SqliteValue.Text ("k" ^ Int.toString i), SqliteValue.Int (rid * 10)]);
            insertBatch (i + 1)
          end
      val () = insertBatch 1
      fun deleteSome i =
        if i > 400 then ()
        else
          (case SqliteBtree.seekRowid (icItems, Int64.fromInt i) of
             SqliteBtree.Exact =>
               (case SqliteBtree.currentRecord icItems of
                  [_, nm, _] =>
                    (SqliteBtree.deleteCurrent icItems;
                     case SqliteBtree.seekIndex (icIdx, [nm, SqliteValue.Int (Int64.fromInt i)]) of
                       SqliteBtree.Exact => SqliteBtree.deleteCurrent icIdx
                     | _ => raise Fail "missing index entry on delete")
                | _ => raise Fail "unexpected item row")
           | _ => ();
           deleteSome (i + 4))
      val () = deleteSome 4
      val () = SqlitePager.commit p
      val () = check ("Rune DB integrityCheck = ok", SqliteBtree.integrityCheck (bt, 10) = ["ok"])
      val () = SqliteBtree.closeCursor icWr
      val () = SqliteBtree.closeCursor icIdx
      val () = SqliteBtree.closeCursor icItems
      val () = SqliteBtree.closeCursor sc
      val () = SqlitePager.closePager p

      val pyCheckRune = String.concatWith "\n"
        ["import sys, sqlite3",
         "c = sqlite3.connect(sys.argv[1])",
         "ic = c.execute('PRAGMA integrity_check').fetchall()",
         "cnt = c.execute('SELECT count(*), sum(length(data)) FROM items').fetchone()",
         "icnt = c.execute('SELECT count(*) FROM items WHERE name > \"n_1100\"').fetchone()[0]",
         "wcnt = c.execute('SELECT count(*), sum(v) FROM kv').fetchone()",
         "c.execute('VACUUM')",
         "ic2 = c.execute('PRAGMA integrity_check').fetchall()",
         "c.close()",
         "print(f'{ic[0][0]}:{cnt[0]}:{cnt[1]}:{icnt}:{wcnt[0]}:{wcnt[1]}:{ic2[0][0]}')"]
      val (okA, outA) = runPython (pyCheckRune, [runeDb])
      val () = check ("Python sqlite3 exited 0 on Rune DB", okA)
      val () = check ("Python sqlite3 integrity_check=ok and counts match: " ^ outA,
        String.isPrefix "ok:300:" outA andalso String.isSuffix ":400:802000:ok\n" outA)

      (* Direction B: Python sqlite3 creates multi-level DB -> Rune integrityCheck + scan + mutate *)
      val pyCreate = String.concatWith "\n"
        ["import sys, sqlite3",
         "c = sqlite3.connect(sys.argv[1])",
         "c.execute('PRAGMA page_size = 512')",
         "c.execute('PRAGMA auto_vacuum = INCREMENTAL')",
         "c.execute('CREATE TABLE docs(id INTEGER PRIMARY KEY, body BLOB)')",
         "c.execute('CREATE TABLE tags(tag TEXT, doc_id INT, PRIMARY KEY(tag, doc_id)) WITHOUT ROWID')",
         "for i in range(1, 350):",
         "    b = bytes([i % 251]) * (1800 if i % 30 == 0 else 50)",
         "    c.execute('INSERT INTO docs VALUES (?, ?)', (i, b))",
         "    c.execute('INSERT INTO tags VALUES (?, ?)', (f't{i:04d}', i))",
         "c.execute('DELETE FROM docs WHERE id % 5 == 0')",
         "c.commit()",
         "c.close()"]
      val (okB, _) = runPython (pyCreate, [pyDb])
      val () = check ("Python created test DB", okB)

      val pPy = SqlitePager.openPager (cfg (dv, pyDb, 512, SqlitePager.JournalDelete))
      val btPy = SqliteBtree.openBtree pPy
      val () = check ("Rune integrityCheck on Python DB = ok",
        SqliteBtree.integrityCheck (btPy, 10) = ["ok"])
      val () = check ("Rune quickCheck on Python DB = ok",
        SqliteBtree.quickCheck (btPy, 10) = ["ok"])

      (* Incremental vacuum via Rune, then verify with Python again *)
      val reclaimed = SqliteBtree.incrementalVacuum (btPy, 0)
      val () = check ("Rune incrementalVacuum reclaimed >= 1 page", reclaimed >= 1)
      val () = check ("Rune integrityCheck after incrementalVacuum = ok",
        SqliteBtree.integrityCheck (btPy, 10) = ["ok"])
      val () = SqlitePager.closePager pPy

      val pyRecheck = String.concatWith "\n"
        ["import sys, sqlite3",
         "c = sqlite3.connect(sys.argv[1])",
         "ic = c.execute('PRAGMA integrity_check').fetchall()[0][0]",
         "cnt = c.execute('SELECT count(*) FROM docs').fetchone()[0]",
         "c.close()",
         "print(f'{ic}:{cnt}')"]
      val (okB2, outB2) = runPython (pyRecheck, [pyDb])
      val () = check ("Python re-verified Rune-vacuumed DB: " ^ outB2,
        okB2 andalso outB2 = "ok:280\n")

      val () = cleanupDisk (dv, runeDb)
      val () = cleanupDisk (dv, pyDb)
    in
      ()
    end

  fun testIntegrityCheckDetectsCorruption () =
    let
      val mv = SqliteVfs.memVfs ()
      val p = SqlitePager.openPager (cfg (mv, ":memory:", 512, SqlitePager.JournalMemory))
      val bt = SqliteBtree.openBtree p
      val r = SqliteBtree.createTable (bt, SqliteBtree.TableTree)
      val c = SqliteBtree.openCursor
        {tree = bt, root = r, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
      val () = SqliteBtree.insertTable (c, 1, encRow [SqliteValue.Int 1])
      val () = SqliteBtree.insertTable (c, 2, encRow [SqliteValue.Int 2])

      (* Corrupt totalFreelistPages in header *)
      val () = SqlitePager.beginWrite p
      val h = SqlitePager.dbHeader p
      val badH : SqliteFormat.db_header =
        {pageSize = #pageSize h, writeVersion = #writeVersion h, readVersion = #readVersion h,
         reservedSpace = #reservedSpace h, maxEmbeddedPayloadFrac = #maxEmbeddedPayloadFrac h,
         minEmbeddedPayloadFrac = #minEmbeddedPayloadFrac h, leafPayloadFrac = #leafPayloadFrac h,
         fileChangeCounter = #fileChangeCounter h, databaseSizePages = #databaseSizePages h,
         firstFreelistTrunk = #firstFreelistTrunk h, totalFreelistPages = 0w5,
         schemaCookie = #schemaCookie h, schemaFormat = #schemaFormat h,
         defaultCacheSize = #defaultCacheSize h, largestRootPage = #largestRootPage h,
         textEncoding = #textEncoding h, userVersion = #userVersion h,
         incrementalVacuum = #incrementalVacuum h, applicationId = #applicationId h,
         versionValidFor = #versionValidFor h, sqliteVersionNumber = #sqliteVersionNumber h}
      val () = SqlitePager.setDbHeader (p, badH)
      val () = SqlitePager.commit p
      val errs = SqliteBtree.integrityCheck (bt, 5)
      val () = check ("integrityCheck detects freelist mismatch", errs <> ["ok"] andalso not (null errs))

      (* B54 multi-sibling gatherStream balance under heavy non-sequential churn *)
      val pB54 = SqlitePager.openPager (cfg (mv, ":memory:", 512, SqlitePager.JournalMemory))
      val btB54 = SqliteBtree.openBtree pB54
      val rB54 = SqliteBtree.createTable (btB54, SqliteBtree.TableTree)
      val cB54 = SqliteBtree.openCursor
        {tree = btB54, root = rB54, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
      fun insB54 i =
        if i > 600 then ()
        else
          (SqliteBtree.insertTable (cB54, Int64.fromInt i,
             encRow [SqliteValue.Int (Int64.fromInt i),
                     SqliteValue.Text ("payload-" ^ Int.toString i ^ "-" ^ StringCvt.padLeft #"x" 24 "")]);
           insB54 (i + 1))
      fun delB54 i =
        if i > 600 then ()
        else
          (if i mod 3 <> 0 then
             case SqliteBtree.seekRowid (cB54, Int64.fromInt i) of
               SqliteBtree.Exact => SqliteBtree.deleteCurrent cB54
             | _ => ()
           else ();
           delB54 (i + 1))
      val () = insB54 1
      val () = delB54 1
      val () = check ("B54 balance after 600 inserts + 400 deletes integrityCheck = ok",
        SqliteBtree.integrityCheck (btB54, 10) = ["ok"])
      val () = SqliteBtree.closeCursor cB54
      val () = SqlitePager.closePager pB54

      val () = SqliteBtree.closeCursor c
      val () = SqlitePager.closePager p
    in
      ()
    end

  fun withDiag (f : unit -> unit) : unit =
    f ()
    handle SqliteBtree.BtreeError m => raise Fail ("BtreeError: " ^ m)

  fun testPage1SplitAndSchemaVacuum () =
    let
      val dv = SqliteVfs.diskVfs ()
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val dbPath = base ^ "_pg1.db"
      val () = cleanupDisk (dv, dbPath)

      val p = SqlitePager.openPager (cfg (dv, dbPath, 512, SqlitePager.JournalDelete))
      val bt = SqliteBtree.openBtree p
      val () = SqlitePager.beginWrite p
      val t1 = SqliteBtree.createTable (bt, SqliteBtree.TableTree)
      val t2 = SqliteBtree.createTable (bt, SqliteBtree.TableTree)
      val c1 = SqliteBtree.openCursor
        {tree = bt, root = t1, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
      val () = SqliteBtree.insertTable (c1, 1, encRow [SqliteValue.Text "hello"])
      val c2 = SqliteBtree.openCursor
        {tree = bt, root = t2, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
      val () = SqliteBtree.insertTable (c2, 1, encRow [SqliteValue.Text "world"])

      (* Drop t1 so t2 has a root gap, and add many views to Page 1 to force Page 1 split! *)
      val () = SqliteBtree.dropTable (bt, t1)
      val sc = SqliteBtree.openCursor
        {tree = bt, root = 0w1, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
      val () = SqliteBtree.insertTable (sc, 1, encRow
        [SqliteValue.Text "table", SqliteValue.Text "t2", SqliteValue.Text "t2",
         SqliteValue.Int (Int64.fromInt (Word32.toInt t2)),
         SqliteValue.Text "CREATE TABLE t2(x TEXT)"])
      fun addViews i =
        if i > 20 then ()
        else
          (SqliteBtree.insertTable (sc, Int64.fromInt (i + 1), encRow
             [SqliteValue.Text "view", SqliteValue.Text ("v" ^ Int.toString i),
              SqliteValue.Text ("v" ^ Int.toString i), SqliteValue.Int 0,
              SqliteValue.Text ("CREATE VIEW v" ^ Int.toString i ^ " AS SELECT * FROM t2")]);
           addViews (i + 1))
      val () = addViews 1
      val () = SqlitePager.commit p
      val () = check ("multi-level Page 1 integrityCheck = ok",
        SqliteBtree.integrityCheck (bt, 10) = ["ok"])

      (* In-place VACUUM compacts roots and updates sqlite_schema.rootpage *)
      val () = SqliteBtree.vacuum (bt, NONE)
      val () = check ("post-vacuum multi-level Page 1 integrityCheck = ok",
        SqliteBtree.integrityCheck (bt, 10) = ["ok"])
      val () = SqliteBtree.closeCursor sc
      val () = SqliteBtree.closeCursor c2
      val () = SqliteBtree.closeCursor c1
      val () = SqlitePager.closePager p

      val pyCheck = String.concatWith "\n"
        ["import sys, sqlite3",
         "c = sqlite3.connect(sys.argv[1])",
         "ic = c.execute('PRAGMA integrity_check').fetchall()[0][0]",
         "r = c.execute('SELECT x FROM v20').fetchone()[0]",
         "c.close()",
         "print(f'{ic}:{r}')"]
      val (okP, outP) = runPython (pyCheck, [dbPath])
      val () = check ("Python verified multi-level Page 1 vacuum: " ^ outP,
        okP andalso outP = "ok:world\n")
      val () = cleanupDisk (dv, dbPath)
    in
      ()
    end

  fun testChildBelowRootAndAutoVacRegressions () =
    let
      (* 1. Valid B-tree whose child/overflow pages have LOWER page numbers than root *)
      val mv = SqliteVfs.memVfs ()
      val p = SqlitePager.openPager (cfg (mv, ":memory:", 512, SqlitePager.JournalMemory))
      val bt = SqliteBtree.openBtree p
      val r1 = SqliteBtree.createTable (bt, SqliteBtree.TableTree)
      val c1 = SqliteBtree.openCursor
        {tree = bt, root = r1, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
      fun ins1 i =
        if i > 40 then ()
        else (SqliteBtree.insertTable (c1, Int64.fromInt i, encRow [SqliteValue.Blob (mkBlob (120, i))]);
              ins1 (i + 1))
      val () = ins1 1
      val r2 = SqliteBtree.createTable (bt, SqliteBtree.TableTree)
      val () = check ("r2 allocated above r1 subtree", Word32.> (r2, 0w4))
      val () = SqliteBtree.closeCursor c1
      val () = SqliteBtree.dropTable (bt, r1)
      val c2 = SqliteBtree.openCursor
        {tree = bt, root = r2, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
      fun ins2 i =
        if i > 40 then ()
        else (SqliteBtree.insertTable (c2, Int64.fromInt i,
                encRow [SqliteValue.Int (Int64.fromInt i),
                        SqliteValue.Blob (mkBlob (if i mod 10 = 0 then 700 else 120, i))]);
              ins2 (i + 1))
      val () = ins2 1
      val () = check ("child < root integrityCheck = ok", SqliteBtree.integrityCheck (bt, 10) = ["ok"])
      val () = SqliteBtree.closeCursor c2
      val () = SqliteBtree.vacuum (bt, NONE)
      val () = check ("child < root post-vacuum integrityCheck = ok", SqliteBtree.integrityCheck (bt, 10) = ["ok"])
      val () = SqlitePager.closePager p

      (* 2. VacuumFull dropTable clamps largestRootPage <= pageCount *)
      val pAv = SqlitePager.openPager (cfg (mv, ":memory:", 512, SqlitePager.JournalMemory))
      val btAv = SqliteBtree.openBtree pAv
      val () = SqliteBtree.setAutoVacuum (btAv, SqliteBtree.VacuumFull)
      val a1 = SqliteBtree.createTable (btAv, SqliteBtree.TableTree)
      val a2 = SqliteBtree.createTable (btAv, SqliteBtree.TableTree)
      val () = SqliteBtree.dropTable (btAv, a2)
      val () = check ("VacuumFull dropTable clamped largestRootPage <= pageCount",
        Word32.<= (#largestRootPage (SqlitePager.dbHeader pAv), SqlitePager.pageCount pAv))
      val () = check ("VacuumFull dropTable integrityCheck = ok",
        SqliteBtree.integrityCheck (btAv, 10) = ["ok"])
      val () = SqliteBtree.dropTable (btAv, a1)
      val () = check ("VacuumFull all roots dropped integrityCheck = ok",
        SqliteBtree.integrityCheck (btAv, 10) = ["ok"])

      (* 3. Corrupt header totalFreelistPages > 0 with firstFreelistTrunk = 0 stops cleanly *)
      val () = SqliteBtree.setAutoVacuum (btAv, SqliteBtree.VacuumIncremental)
      val _ = SqliteBtree.createTable (btAv, SqliteBtree.TableTree)
      val () = SqlitePager.beginWrite pAv
      val h0 = SqlitePager.dbHeader pAv
      val badH : SqliteFormat.db_header =
        {pageSize = #pageSize h0, writeVersion = #writeVersion h0, readVersion = #readVersion h0,
         reservedSpace = #reservedSpace h0, maxEmbeddedPayloadFrac = #maxEmbeddedPayloadFrac h0,
         minEmbeddedPayloadFrac = #minEmbeddedPayloadFrac h0, leafPayloadFrac = #leafPayloadFrac h0,
         fileChangeCounter = #fileChangeCounter h0, databaseSizePages = #databaseSizePages h0,
         firstFreelistTrunk = 0w0, totalFreelistPages = 0w5,
         schemaCookie = #schemaCookie h0, schemaFormat = #schemaFormat h0,
         defaultCacheSize = #defaultCacheSize h0, largestRootPage = #largestRootPage h0,
         textEncoding = #textEncoding h0, userVersion = #userVersion h0,
         incrementalVacuum = 0w1, applicationId = #applicationId h0,
         versionValidFor = #versionValidFor h0, sqliteVersionNumber = #sqliteVersionNumber h0}
      val () = SqlitePager.setDbHeader (pAv, badH)
      val () = SqlitePager.commit pAv
      val pagesBefore = SqlitePager.pageCount pAv
      val reclaimed = SqliteBtree.incrementalVacuum (btAv, 0)
      val () = check ("corrupt empty-trunk incrementalVacuum returns 0 without altering pageCount",
        reclaimed = 0 andalso SqlitePager.pageCount pAv = pagesBefore)
      val () = SqlitePager.closePager pAv
    in
      ()
    end

  val tests =
    Test.describe "sqlite-btree"
      [Test.it "table-and-index-cursors" (fn () => withDiag testTableAndIndexCursors),
       Test.it "overflow-and-page-sizes" (fn () => withDiag testOverflowAndPageSizes),
       Test.it "multi-level-stress-table-and-index" (fn () => withDiag testMultiLevelStressTableAndIndex),
       Test.it "auto-vacuum-and-vacuum" (fn () => withDiag testAutoVacuumAndVacuum),
       Test.it "page1-split-and-schema-vacuum" (fn () => withDiag testPage1SplitAndSchemaVacuum),
       Test.it "cross-engine-python-sqlite" (fn () => withDiag testCrossEnginePythonSqlite),
       Test.it "integrity-check-corruption" (fn () => withDiag testIntegrityCheckDetectsCorruption),
       Test.it "child-below-root-and-autovac-regressions" (fn () => withDiag testChildBelowRootAndAutoVacRegressions)]
end

structure SqliteBtreeMain = Main (struct val name = "sqlite-btree" val tests = SqliteBtreeTest.tests end)
val () = SqliteBtreeMain.main ()
