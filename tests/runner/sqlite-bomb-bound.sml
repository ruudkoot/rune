(* M15 capped-heap bomb-resistance proof: verifies all six lib/sqlite
   adversarial bomb classes are cleanly rejected or bounded inside a hard
   16 MiB VM heap cap (--heap-size 16777216 --heap-limit 16777216) without OOM:
     1. expr-depth-bombs: deeply nested SQL expressions exceeding LimitExprDepth
     2. length-amplification-bombs: billion-byte zeroblob/randomblob, replace()
        exponential amplification, and oversized bindText/bindBlob (LimitLength)
     3. runaway-query-bombs: infinite recursive CTE and Cartesian join
        aborted cleanly by LimitVdbeOp and setProgressHandler (ErrInterrupt)
     4. trigger-recursion-bombs: self-triggering AFTER INSERT recursion stopped
        by LimitTriggerDepth with clean statement-level rollback
     5. corrupt-db-bombs: cyclic overflow chains, cyclic freeblock lists,
        cyclic freelist trunks, and bad magic headers on SimVfs (ErrCorrupt /
        ErrNotADb, zero infinite loops)
     6. bounded-cache-streaming: 100,000-row streaming scan via Sqlite.fold in
        a bounded page cache (cachePages = SOME 32) in O(1) heap *)
structure SqliteBombBound =
struct
  fun raisesErrCode (want : Sqlite.error_code list, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle Sqlite.SqliteError info => List.exists (fn c => #code info = c) want

  fun repeatStr (s : string, n : int) : string =
    let
      fun loop (k, acc) =
        if k <= 0 then String.concat acc
        else loop (k - 1, s :: acc)
    in
      loop (n, [])
    end

  fun makeNestedExpr (depth : int) : string =
    repeatStr ("(", depth) ^ "1 + 1" ^ repeatStr (")", depth)

  fun makeNestedAdd (depth : int) : string =
    "1" ^ repeatStr (" + 1", depth)

  (* ---- Bomb 1: Deeply Nested SQL Expressions (LimitExprDepth) ---- *)

  fun testBomb1ExprDepth () : bool =
    Sqlite.withMemory (fn db =>
      let
        (* 1a. Lowered LimitExprDepth = 50 rejects 120-deep AST expression *)
        val prev = Sqlite.setLimit (db, Sqlite.LimitExprDepth, 50)
        val deep120 = "SELECT " ^ makeNestedAdd 120
        val lowOk =
          prev = 1000
          andalso raisesErrCode ([Sqlite.ErrError], fn () => Sqlite.query (db, deep120, []))

        (* 1b. Shallow expression still succeeds under LimitExprDepth = 50 *)
        val shallowOk =
          case Sqlite.queryOne (db, "SELECT " ^ makeNestedExpr 10, []) of
            SOME r => Sqlite.colInt (r, 0) = 2
          | NONE => false

        (* 1c. Default LimitExprDepth = 1000 rejects 1200-deep nested expression *)
        val _ = Sqlite.setLimit (db, Sqlite.LimitExprDepth, 1000)
        val deep1200 = "SELECT " ^ makeNestedExpr 1200
        val add1200 = "SELECT " ^ makeNestedAdd 1200
        val defOk =
          raisesErrCode ([Sqlite.ErrError], fn () => Sqlite.query (db, deep1200, []))
          andalso raisesErrCode ([Sqlite.ErrError], fn () => Sqlite.query (db, add1200, []))
      in
        lowOk andalso shallowOk andalso defOk
      end)

  (* ---- Bomb 2: Billion-Byte zeroblob & replace() Amplification (LimitLength) ---- *)

  fun testBomb2LengthAmplification () : bool =
    Sqlite.withMemory (fn db =>
      let
        (* 2a. Billion-plus-byte zeroblob / randomblob rejected without allocation *)
        val hugeZeroOk =
          raisesErrCode ([Sqlite.ErrTooBig], fn () =>
            Sqlite.query (db, "SELECT zeroblob(1000000001)", []))
          andalso raisesErrCode ([Sqlite.ErrTooBig], fn () =>
            Sqlite.query (db, "SELECT randomblob(2000000000)", []))

        (* 2b. Exponential replace() amplification capped cleanly at LimitLength *)
        val prevLen = Sqlite.setLimit (db, Sqlite.LimitLength, 4096)
        val seed100 = repeatStr ("a", 100)
        val expand10 = repeatStr ("b", 10)
        val sqlExpand =
          "SELECT replace(replace('" ^ seed100 ^ "', 'a', '" ^ expand10 ^ "'), 'b', '" ^ expand10 ^ "')"
        val ampOk =
          prevLen = 1000000000
          andalso raisesErrCode ([Sqlite.ErrTooBig], fn () => Sqlite.query (db, sqlExpand, []))

        (* 2c. Direct zeroblob(8192) & oversized parameter bind rejected under LimitLength = 4096 *)
        val bindOk =
          raisesErrCode ([Sqlite.ErrTooBig], fn () =>
            Sqlite.query (db, "SELECT zeroblob(8192)", []))
          andalso raisesErrCode ([Sqlite.ErrTooBig], fn () =>
            Sqlite.withStmt (db, "SELECT ?") (fn st =>
              Sqlite.bindText (st, 1, repeatStr ("x", 5000))))
          andalso raisesErrCode ([Sqlite.ErrTooBig], fn () =>
            Sqlite.withStmt (db, "SELECT ?") (fn st =>
              Sqlite.bindBlob (st, 1, Word8Vector.tabulate (5000, fn _ => 0w1))))

        (* 2d. Within LimitLength succeeds *)
        val smallOk =
          case Sqlite.queryOne (db, "SELECT length(zeroblob(1024))", []) of
            SOME r => Sqlite.colInt (r, 0) = 1024
          | NONE => false
      in
        hugeZeroOk andalso ampOk andalso bindOk andalso smallOk
      end)

  (* ---- Bomb 3: Infinite Recursive CTE & Cartesian Join (LimitVdbeOp + Progress) ---- *)

  fun testBomb3RunawayQuery () : bool =
    Sqlite.withMemory (fn db =>
      let
        (* 3a. Infinite recursive CTE stopped by LimitVdbeOp *)
        val prevOps = Sqlite.setLimit (db, Sqlite.LimitVdbeOp, 5000)
        val cteSql =
          "WITH RECURSIVE inf(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM inf) SELECT sum(n) FROM inf"
        val cteLimitOk =
          prevOps > 5000
          andalso raisesErrCode ([Sqlite.ErrInterrupt], fn () => Sqlite.query (db, cteSql, []))

        (* 3b. Restore LimitVdbeOp and abort via setProgressHandler *)
        val _ = Sqlite.setLimit (db, Sqlite.LimitVdbeOp, 250000000)
        val ticks = ref 0
        val () = Sqlite.setProgressHandler (db, 50, SOME (fn () =>
          (ticks := !ticks + 1; !ticks >= 5)))
        val cteProgOk =
          raisesErrCode ([Sqlite.ErrInterrupt], fn () => Sqlite.query (db, cteSql, []))
          andalso !ticks >= 5

        (* 3c. Large Cartesian join aborted cleanly via setProgressHandler *)
        val () = Sqlite.setProgressHandler (db, 1, NONE)
        val () = Sqlite.exec (db, "CREATE TABLE nums(x INTEGER)")
        val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
          let
            fun ins i =
              if i > 100 then ()
              else (Sqlite.execParams (db, "INSERT INTO nums VALUES (?)",
                      [SqliteValue.Int (Int64.fromInt i)]);
                    ins (i + 1))
          in
            ins 1
          end)
        val joinTicks = ref 0
        val () = Sqlite.setProgressHandler (db, 100, SOME (fn () =>
          (joinTicks := !joinTicks + 1; !joinTicks >= 10)))
        val joinOk =
          raisesErrCode ([Sqlite.ErrInterrupt], fn () =>
            Sqlite.query (db, "SELECT count(*) FROM nums a, nums b, nums c, nums d", []))
          andalso !joinTicks >= 10
        val () = Sqlite.setProgressHandler (db, 1, NONE)
      in
        cteLimitOk andalso cteProgOk andalso joinOk
      end)

  (* ---- Bomb 4: Recursive Trigger Cycle (LimitTriggerDepth) ---- *)

  fun testBomb4TriggerRecursion () : bool =
    Sqlite.withMemory (fn db =>
      let
        val () = Sqlite.exec (db, "PRAGMA recursive_triggers = ON")
        val () = Sqlite.exec (db, "CREATE TABLE rt(x INTEGER)")
        val () = Sqlite.exec (db,
          "CREATE TRIGGER rt_inf AFTER INSERT ON rt BEGIN INSERT INTO rt VALUES (NEW.x + 1); END")
        val prevTrig = Sqlite.setLimit (db, Sqlite.LimitTriggerDepth, 24)
        val hitLimit =
          raisesErrCode ([Sqlite.ErrError, Sqlite.ErrTooBig], fn () =>
            Sqlite.exec (db, "INSERT INTO rt VALUES (1)"))
        (* Clean statement rollback: table remains empty *)
        val cnt =
          case Sqlite.queryOne (db, "SELECT count(*) FROM rt", []) of
            SOME r => Sqlite.colInt (r, 0)
          | NONE => ~1
      in
        prevTrig = 1000 andalso hitLimit andalso cnt = 0
      end)

  (* ---- Bomb 5: Cyclic Overflow / Freeblock / Freelist Corrupt DBs ---- *)

  fun overwriteFileBytes (vfs : SqliteVfs.vfs, path : string, updates : (int * Word8.word) list) : unit =
    let
      val f = SqliteVfs.openFile (vfs, path, [SqliteVfs.ReadWrite, SqliteVfs.MainDb])
      val () =
        List.app (fn (off, b) =>
          SqliteVfs.writeAt (f, Position.fromInt off, Word8Vector.fromList [b])) updates
      val () = SqliteVfs.sync (f, SqliteVfs.SyncFull)
      val () = SqliteVfs.closeFile f
    in
      ()
    end

  fun setU16BEUpdates (off : int, v : int) : (int * Word8.word) list =
    [(off, Word8.fromInt ((v div 256) mod 256)),
     (off + 1, Word8.fromInt (v mod 256))]

  fun setU32BEUpdates (off : int, v : int) : (int * Word8.word) list =
    [(off, Word8.fromInt ((v div 16777216) mod 256)),
     (off + 1, Word8.fromInt ((v div 65536) mod 256)),
     (off + 2, Word8.fromInt ((v div 256) mod 256)),
     (off + 3, Word8.fromInt (v mod 256))]

  fun testBomb5CorruptDb () : bool =
    let
      (* 5a. Cyclic overflow page chain *)
      val (_, v1) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w501)
      val p1 = "/sim/corrupt_ov.db"
      val opts1 : Sqlite.open_options =
        {vfs = SOME v1, readOnly = false, create = true, uri = false,
         cachePages = SOME 16, busyTimeoutMs = NONE}
      val db1 = Sqlite.openWith (p1, opts1)
      val () = Sqlite.exec (db1, "PRAGMA page_size = 512")
      val () = Sqlite.exec (db1, "CREATE TABLE ov(id INTEGER PRIMARY KEY, body TEXT)")
      val () = Sqlite.execParams (db1, "INSERT INTO ov VALUES (1, ?)",
        [SqliteValue.Text (repeatStr ("Z", 1800))])
      val () = Sqlite.close db1
      (* Locate an overflow page (> page 2) and point its next-overflow U32BE to itself *)
      val f1 = SqliteVfs.openFile (v1, p1, [SqliteVfs.ReadOnly, SqliteVfs.MainDb])
      val sz1 = Position.toInt (SqliteVfs.fileSize f1)
      val nPages1 = sz1 div 512
      val () = SqliteVfs.closeFile f1
      val ovPageNo = 3
      val () = overwriteFileBytes (v1, p1, setU32BEUpdates ((ovPageNo - 1) * 512, ovPageNo))

      val db1r = Sqlite.openWith (p1, opts1)
      val ovSelectRejected =
        raisesErrCode ([Sqlite.ErrCorrupt], fn () =>
          Sqlite.query (db1r, "SELECT body FROM ov WHERE id = 1", []))
      val icOv =
        case Sqlite.queryOne (db1r, "PRAGMA integrity_check", []) of
          SOME r => Sqlite.colText (r, 0) <> "ok"
        | NONE => false
      val () = Sqlite.close db1r

      (* 5b. Cyclic freeblock list inside a B-tree page *)
      val (_, v2) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w502)
      val p2 = "/sim/corrupt_fb.db"
      val opts2 : Sqlite.open_options =
        {vfs = SOME v2, readOnly = false, create = true, uri = false,
         cachePages = SOME 16, busyTimeoutMs = NONE}
      val db2 = Sqlite.openWith (p2, opts2)
      val () = Sqlite.exec (db2, "PRAGMA page_size = 512")
      val () = Sqlite.exec (db2, "CREATE TABLE fb(id INTEGER PRIMARY KEY, val TEXT)")
      val () = Sqlite.exec (db2, "INSERT INTO fb VALUES (1, 'hello')")
      val () = Sqlite.close db2
      (* Corrupt Page 2 header firstFreeblock = 200 and place self-looping freeblock at 200 *)
      val pg2Off = 512
      val () = overwriteFileBytes (v2, p2,
        setU16BEUpdates (pg2Off + 1, 200)
        @ setU16BEUpdates (pg2Off + 200, 200)
        @ setU16BEUpdates (pg2Off + 202, 8))
      val db2r = Sqlite.openWith (p2, opts2)
      val fbInsertRejected =
        raisesErrCode ([Sqlite.ErrCorrupt], fn () =>
          Sqlite.exec (db2r, "INSERT INTO fb VALUES (2, 'world')"))
      val icFb =
        case Sqlite.queryOne (db2r, "PRAGMA integrity_check", []) of
          SOME r => Sqlite.colText (r, 0) <> "ok"
        | NONE => false
      val () = Sqlite.close db2r

      (* 5c. Cyclic freelist trunk *)
      val (_, v3) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w503)
      val p3 = "/sim/corrupt_fl.db"
      val opts3 : Sqlite.open_options =
        {vfs = SOME v3, readOnly = false, create = true, uri = false,
         cachePages = SOME 16, busyTimeoutMs = NONE}
      val db3 = Sqlite.openWith (p3, opts3)
      val () = Sqlite.exec (db3, "PRAGMA page_size = 512")
      val () = Sqlite.exec (db3, "CREATE TABLE fl(id INTEGER PRIMARY KEY, body TEXT)")
      val () = Sqlite.exec (db3, "INSERT INTO fl VALUES (1, '" ^ repeatStr ("A", 200) ^ "')")
      val () = Sqlite.exec (db3, "INSERT INTO fl VALUES (2, '" ^ repeatStr ("B", 200) ^ "')")
      val () = Sqlite.exec (db3, "INSERT INTO fl VALUES (3, '" ^ repeatStr ("C", 200) ^ "')")
      val () = Sqlite.close db3
      (* Point DB header firstFreelistTrunk (offset 32) = 3, totalFreelistPages (offset 36) = 1,
         and page 3 nextTrunk = 3 *)
      val () = overwriteFileBytes (v3, p3,
        setU32BEUpdates (32, 3)
        @ setU32BEUpdates (36, 1)
        @ setU32BEUpdates (2 * 512, 3)
        @ setU32BEUpdates (2 * 512 + 4, 0))
      val db3r = Sqlite.openWith (p3, opts3)
      val icFl =
        case Sqlite.queryOne (db3r, "PRAGMA integrity_check", []) of
          SOME r => Sqlite.colText (r, 0) <> "ok"
        | NONE => false
      val () = Sqlite.close db3r

      (* 5d. Bad magic header -> ErrNotADb *)
      val (_, v4) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w504)
      val p4 = "/sim/notadb.db"
      val f4 = SqliteVfs.openFile (v4, p4, [SqliteVfs.ReadWrite, SqliteVfs.Create, SqliteVfs.MainDb])
      val () = SqliteVfs.writeAt (f4, Position.fromInt 0,
        Word8Vector.tabulate (4096, fn i => Word8.fromInt ((i * 7 + 3) mod 256)))
      val () = SqliteVfs.sync (f4, SqliteVfs.SyncFull)
      val () = SqliteVfs.closeFile f4
      val notADbRejected =
        raisesErrCode ([Sqlite.ErrNotADb, Sqlite.ErrCorrupt], fn () =>
          let
            val d = Sqlite.openWith (p4,
              {vfs = SOME v4, readOnly = false, create = false, uri = false,
               cachePages = SOME 16, busyTimeoutMs = NONE})
          in
            (Sqlite.exec (d, "CREATE TABLE x(a)");
             Sqlite.close d)
            handle ex => (Sqlite.close d handle _ => (); raise ex)
          end)
    in
      nPages1 >= 3
      andalso ovSelectRejected andalso icOv
      andalso fbInsertRejected andalso icFb
      andalso icFl
      andalso notADbRejected
    end

  (* ---- Bomb 6: 100,000-Row Bounded-Cache Streaming Scan via Sqlite.fold ---- *)

  fun testBomb6BoundedCacheStreaming () : bool =
    let
      val (_, v) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w606)
      val opts : Sqlite.open_options =
        {vfs = SOME v, readOnly = false, create = true, uri = false,
         cachePages = SOME 32, busyTimeoutMs = NONE}
      val totalRows = 100000
      val batchSize = 5000
      val db = Sqlite.openWith ("/sim/stream_100k.db", opts)
      val () = Sqlite.exec (db, "PRAGMA journal_mode = WAL")
      val () = Sqlite.exec (db, "PRAGMA synchronous = NORMAL")
      val () = Sqlite.exec (db, "CREATE TABLE big(id INTEGER PRIMARY KEY, v INTEGER)")

      (* Insert 100,000 rows in bounded batches using a single prepared statement *)
      val insSt = Sqlite.prepare (db, "INSERT INTO big VALUES (?, ?)")
      fun insertBatches (startId : int) : unit =
        if startId > totalRows then ()
        else
          let
            val endId = Int.min (totalRows, startId + batchSize - 1)
            val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
              let
                fun insLoop i =
                  if i > endId then ()
                  else
                    (Sqlite.reset insSt;
                     Sqlite.bindInt (insSt, 1, i);
                     Sqlite.bindInt (insSt, 2, i * 3 + 1);
                     ignore (Sqlite.step insSt);
                     insLoop (i + 1))
              in
                insLoop startId
              end)
          in
            insertBatches (endId + 1)
          end
      val () = insertBatches 1
      val () = Sqlite.finalize insSt

      (* Stream all 100,000 rows via Sqlite.fold in O(1) heap inside 16 MiB cap *)
      val (cnt, sumVal) =
        Sqlite.withStmt (db, "SELECT v FROM big") (fn st =>
          Sqlite.fold (fn (row, (c, acc)) =>
            (c + 1, Int64.+ (acc, Sqlite.colInt64 (row, 0))))
            (0, (0 : Int64.int)) st)
      val () = Sqlite.close db

      (* Expected sum of (3*i + 1) for i = 1..100000:
         3 * (100000 * 100001 / 2) + 100000 = 15000250000 *)
      val expectedSum : Int64.int = Int64.fromLarge 15000250000
    in
      cnt = totalRows andalso sumVal = expectedSum
    end

  fun main () : unit =
    let
      val b1 = testBomb1ExprDepth ()
      val b2 = testBomb2LengthAmplification ()
      val b3 = testBomb3RunawayQuery ()
      val b4 = testBomb4TriggerRecursion ()
      val b5 = testBomb5CorruptDb ()
      val b6 = testBomb6BoundedCacheStreaming ()
      val passed =
        (if b1 then 1 else 0)
        + (if b2 then 1 else 0)
        + (if b3 then 1 else 0)
        + (if b4 then 1 else 0)
        + (if b5 then 1 else 0)
        + (if b6 then 1 else 0)
    in
      if passed = 6 then
        print "PASS sqlite-bomb-bound: 6/6 bombs rejected and 100k-row streaming bounded under 16 MiB heap limit\n"
      else (
        print ("FAIL sqlite-bomb-bound: " ^ Int.toString passed ^ "/6 passed"
               ^ " (expr-depth=" ^ Bool.toString b1
               ^ " length-amp=" ^ Bool.toString b2
               ^ " runaway-query=" ^ Bool.toString b3
               ^ " trigger-rec=" ^ Bool.toString b4
               ^ " corrupt-db=" ^ Bool.toString b5
               ^ " bounded-stream=" ^ Bool.toString b6 ^ ")\n");
        OS.Process.exit OS.Process.failure
      )
    end
end

val () = SqliteBombBound.main ()
