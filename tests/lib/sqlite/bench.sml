(* libraries: test/unit sqlite *)
(* Deterministic -O2 benchmark suite and fast test-lib smoke check for lib/sqlite
   (docs/plans/lib/sqlite.md, M18).
   Default (no --bench): runs a fast (<2s) smoke test of all 8 kernels under Test/Main.
   With --bench: runs all 8 full-scale workloads and reports ms and ops/s. *)
structure SqliteBench =
struct
  val check = Expect.that

  fun cleanupFiles (dbPath : string) : unit =
    List.app (fn suf =>
      let val p = dbPath ^ suf
      in OS.FileSys.remove p handle OS.SysErr _ => ()
      end) ["", "-journal", "-wal", "-shm", "-subjournal"]

  fun withTmpDb (tag : string) (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val dbPath = base ^ "_bench_" ^ tag ^ ".db"
      val () = cleanupFiles dbPath
      val res = f dbPath handle ex => (cleanupFiles dbPath; raise ex)
      val () = cleanupFiles dbPath
    in
      res
    end

  fun elapsedMs (t0 : Time.time, t1 : Time.time) : real =
    Real.fromLargeInt (Time.toMilliseconds (Time.- (t1, t0)))

  fun elapsedMicros (t0 : Time.time, t1 : Time.time) : real =
    Real.fromLargeInt (Time.toMicroseconds (Time.- (t1, t0)))

  fun fmtReal (dec : int, x : real) : string =
    if not (Real.isFinite x) then "0.0"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME dec)) (~x)
    else Real.fmt (StringCvt.FIX (SOME dec)) x

  fun padRight (w : int, s : string) : string =
    let val n = String.size s
    in if n >= w then s else s ^ CharVector.tabulate (w - n, fn _ => #" ") end

  fun padLeft (w : int, s : string) : string =
    let val n = String.size s
    in if n >= w then s else CharVector.tabulate (w - n, fn _ => #" ") ^ s end

  fun measure (f : unit -> 'a) : 'a * real =
    let
      val t0 = Time.now ()
      val r = f ()
      val t1 = Time.now ()
      val ms = elapsedMicros (t0, t1) / 1000.0
    in
      (r, if ms < 0.001 then 0.001 else ms)
    end

  fun reportLine (name : string, ops : int, unitLabel : string, ms : real) : unit =
    let
      val rate = (Real.fromInt ops * 1000.0) / ms
    in
      print ("  " ^ padRight (44, name) ^
             padLeft (9, fmtReal (2, ms)) ^ " ms  " ^
             padLeft (12, fmtReal (0, rate)) ^ " " ^ unitLabel ^ "/s\n")
    end

  (* Workload 1: Bulk transactional INSERT (Rollback Journal & WAL) *)
  fun benchBulkInsert (nRows : int, syncMode : string, verbose : bool) : unit =
    let
      fun runMode (mode : string) : real =
        withTmpDb ("ins_" ^ mode) (fn dbPath =>
          Sqlite.withDb dbPath (fn db =>
            let
              val () = Sqlite.exec (db, "PRAGMA journal_mode = " ^ mode ^ "; PRAGMA synchronous = " ^ syncMode ^ ";")
              val () = Sqlite.exec (db, "CREATE TABLE items(id INTEGER PRIMARY KEY, k INT, val INT, tag TEXT)")
              val (_, ms) = measure (fn () =>
                Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
                  Sqlite.withStmt (db, "INSERT INTO items(id, k, val, tag) VALUES (?, ?, ?, ?)") (fn st =>
                    let
                      fun loop i =
                        if i > nRows then ()
                        else
                          (Sqlite.bindInt (st, 1, i);
                           Sqlite.bindInt (st, 2, (i * 73) mod nRows);
                           Sqlite.bindInt (st, 3, i * 3);
                           Sqlite.bindText (st, 4, "row");
                           ignore (Sqlite.step st);
                           Sqlite.reset st;
                           loop (i + 1))
                    in
                      loop 1
                    end)))
              val cnt = Sqlite.colInt (Option.valOf (Sqlite.queryOne (db, "SELECT count(*) FROM items", [])), 0)
              val () = if cnt = nRows then () else raise Fail ("bulkInsert count mismatch: " ^ mode)
            in
              ms
            end))
      val msDel = runMode "DELETE"
      val msWal = runMode "WAL"
    in
      if verbose then
        (reportLine ("1a. Bulk INSERT (Rollback DELETE, " ^ Int.toString nRows ^ ")", nRows, "rows", msDel);
         reportLine ("1b. Bulk INSERT (WAL, " ^ Int.toString nRows ^ ")", nRows, "rows", msWal))
      else ()
    end

  (* Workload 2 & 3: Point rowid SELECT + Secondary B-tree index covering range scan *)
  fun benchPointAndRange (nRows : int, nLookups : int, nRanges : int, rangeWidth : int, syncMode : string, verbose : bool) : unit =
    withTmpDb "select_range" (fn dbPath =>
      Sqlite.withDb dbPath (fn db =>
        let
          val () = Sqlite.exec (db, "PRAGMA journal_mode = WAL; PRAGMA synchronous = " ^ syncMode ^ ";")
          val () = Sqlite.exec (db, "CREATE TABLE items(id INTEGER PRIMARY KEY, k INT, val INT, tag TEXT)")
          val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
            Sqlite.withStmt (db, "INSERT INTO items(id, k, val, tag) VALUES (?, ?, ?, ?)") (fn st =>
              let
                fun loop i =
                  if i > nRows then ()
                  else
                    (Sqlite.bindInt (st, 1, i);
                     Sqlite.bindInt (st, 2, i);
                     Sqlite.bindInt (st, 3, i * 7);
                     Sqlite.bindText (st, 4, "item");
                     ignore (Sqlite.step st);
                     Sqlite.reset st;
                     loop (i + 1))
              in
                loop 1
              end))
          val () = Sqlite.exec (db, "CREATE INDEX idx_items_k_val ON items(k, val)")
          val () = Sqlite.exec (db, "ANALYZE")

          (* Workload 2: Point rowid SELECT (warm cache, inside read transaction) *)
          val (sumPoint, msPoint) = measure (fn () =>
            Sqlite.withTransaction db SqliteSql.TxDeferred (fn _ =>
              Sqlite.withStmt (db, "SELECT val FROM items WHERE id = ?") (fn st =>
                let
                  fun loop (i, acc : Int64.int) =
                    if i >= nLookups then acc
                    else
                      let
                        val key = ((i * 1009) mod nRows) + 1
                        val () = Sqlite.bindInt (st, 1, key)
                        val v =
                          case Sqlite.step st of
                            SOME r => Sqlite.colInt64 (r, 0)
                          | NONE => raise Fail "missing rowid in point select"
                        val () = Sqlite.reset st
                      in
                        loop (i + 1, Int64.+ (acc, v))
                      end
                in
                  loop (0, 0)
                end)))
          val () = if sumPoint > 0 then () else raise Fail "point select sum <= 0"

          (* Workload 3: Secondary B-tree covering index range scan (inside read transaction) *)
          val maxStart = Int.max (1, nRows - rangeWidth)
          val (totalScanned, msRange) = measure (fn () =>
            Sqlite.withTransaction db SqliteSql.TxDeferred (fn _ =>
              Sqlite.withStmt (db, "SELECT k, val FROM items WHERE k >= ? AND k < ?") (fn st =>
                let
                  fun pull (cnt : int) =
                    case Sqlite.step st of
                      SOME _ => pull (cnt + 1)
                    | NONE => cnt
                  fun loop (i, acc) =
                    if i >= nRanges then acc
                    else
                      let
                        val lo = ((i * 37) mod maxStart) + 1
                        val hi = lo + rangeWidth
                        val () = Sqlite.bindInt (st, 1, lo)
                        val () = Sqlite.bindInt (st, 2, hi)
                        val c = pull 0
                        val () = Sqlite.reset st
                      in
                        loop (i + 1, acc + c)
                      end
                in
                  loop (0, 0)
                end)))
          val () =
            if totalScanned = nRanges * rangeWidth then ()
            else raise Fail ("range scan expected " ^ Int.toString (nRanges * rangeWidth) ^
                             ", got " ^ Int.toString totalScanned)
        in
          if verbose then
            (reportLine ("2. Point rowid SELECT (" ^ Int.toString nLookups ^ ")", nLookups, "ops", msPoint);
             reportLine ("3. Covering index range scan (" ^ Int.toString nRanges ^ "x" ^
                         Int.toString rangeWidth ^ ")", nRanges, "ranges", msRange))
          else ()
        end))

  (* Workload 4: Multi-table join + GROUP BY + WINDOW ranking *)
  fun benchJoinGroupWindow (nCustomers : int, nOrders : int, verbose : bool) : unit =
    withTmpDb "join_win" (fn dbPath =>
      Sqlite.withDb dbPath (fn db =>
        let
          val () = Sqlite.exec (db,
            "CREATE TABLE customers(id INTEGER PRIMARY KEY, region TEXT, tier INT);" ^
            "CREATE TABLE orders(id INTEGER PRIMARY KEY, cid INT, amount INT);" ^
            "CREATE INDEX idx_orders_cid ON orders(cid);")
          val regions = Vector.fromList ["EMEA", "AMER", "APAC", "LATAM"]
          val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
            (Sqlite.withStmt (db, "INSERT INTO customers(id, region, tier) VALUES (?, ?, ?)") (fn st =>
               let
                 fun loop c =
                   if c > nCustomers then ()
                   else
                     (Sqlite.bindInt (st, 1, c);
                      Sqlite.bindText (st, 2, Vector.sub (regions, c mod 4));
                      Sqlite.bindInt (st, 3, (c mod 3) + 1);
                      ignore (Sqlite.step st);
                      Sqlite.reset st;
                      loop (c + 1))
               in
                 loop 1
               end);
             Sqlite.withStmt (db, "INSERT INTO orders(id, cid, amount) VALUES (?, ?, ?)") (fn st =>
               let
                 fun loop oId =
                   if oId > nOrders then ()
                   else
                     (Sqlite.bindInt (st, 1, oId);
                      Sqlite.bindInt (st, 2, ((oId * 17) mod nCustomers) + 1);
                      Sqlite.bindInt (st, 3, 10 + ((oId * 31) mod 500));
                      ignore (Sqlite.step st);
                      Sqlite.reset st;
                      loop (oId + 1))
               in
                 loop 1
               end)))
          val () = Sqlite.exec (db, "ANALYZE")

          val sql =
            "WITH cust_totals AS (" ^
            "  SELECT c.id AS cid, c.region AS region, sum(o.amount) AS total_amt " ^
            "  FROM orders o JOIN customers c ON o.cid = c.id " ^
            "  GROUP BY c.id, c.region" ^
            ") " ^
            "SELECT cid, region, total_amt, " ^
            "  row_number() OVER (PARTITION BY region ORDER BY total_amt DESC, cid ASC) AS rk " ^
            "FROM cust_totals ORDER BY region, rk LIMIT 20"

          val (rows, ms) = measure (fn () => Sqlite.query (db, sql, []))
          val wantRows = Int.min (20, nCustomers)
          val () = if List.length rows = wantRows then () else raise Fail "join+group+window row count mismatch"
        in
          if verbose then
            reportLine ("4. Join + GROUP BY + WINDOW (" ^ Int.toString nOrders ^ "x" ^
                        Int.toString nCustomers ^ ")", nOrders, "rows", ms)
          else ()
        end))

  (* Workload 5: WAL write bursts + PRAGMA wal_checkpoint(TRUNCATE) *)
  fun benchWalBursts (nCommits : int, rowsPerCommit : int, syncMode : string, verbose : bool) : unit =
    withTmpDb "wal_burst" (fn dbPath =>
      Sqlite.withDb dbPath (fn db =>
        let
          val () = Sqlite.exec (db, "PRAGMA journal_mode = WAL; PRAGMA synchronous = " ^ syncMode ^ "; PRAGMA wal_autocheckpoint = 0;")
          val () = Sqlite.exec (db, "CREATE TABLE log(id INTEGER PRIMARY KEY, seq INT, msg TEXT)")
          val ((), ms) = measure (fn () =>
            Sqlite.withStmt (db, "INSERT INTO log(seq, msg) VALUES (?, ?)") (fn st =>
              let
                fun burst c =
                  if c >= nCommits then ()
                  else
                    (Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
                       let
                         fun ins j =
                           if j >= rowsPerCommit then ()
                           else
                             (Sqlite.bindInt (st, 1, c * rowsPerCommit + j);
                              Sqlite.bindText (st, 2, "wal_event_payload");
                              ignore (Sqlite.step st);
                              Sqlite.reset st;
                              ins (j + 1))
                       in
                         ins 0
                       end);
                     burst (c + 1))
              in
                burst 0
              end))
          val (ckptRows, msCkpt) = measure (fn () =>
            Sqlite.query (db, "PRAGMA wal_checkpoint(TRUNCATE)", []))
          val () =
            case ckptRows of
              [r] => if Sqlite.colInt (r, 0) = 0 then () else raise Fail "wal_checkpoint busy"
            | _ => raise Fail "unexpected wal_checkpoint result"
          val cnt = Sqlite.colInt (Option.valOf (Sqlite.queryOne (db, "SELECT count(*) FROM log", [])), 0)
          val () = if cnt = nCommits * rowsPerCommit then () else raise Fail "wal burst count mismatch"
        in
          if verbose then
            reportLine ("5. WAL bursts (" ^ Int.toString nCommits ^ "x" ^
                        Int.toString rowsPerCommit ^ ") + TRUNCATE", nCommits, "commits", ms + msCkpt)
          else ()
        end))

  (* Workload 6: FTS5 indexing + BM25 phrase/prefix search *)
  fun benchFts5 (nDocs : int, nQueries : int, verbose : bool) : unit =
    withTmpDb "fts5" (fn dbPath =>
      Sqlite.withDb dbPath (fn db =>
        let
          val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE docs USING fts5(title, body)")
          val topics = Vector.fromList
            ["database", "storage", "btree", "journal", "checkpoint",
             "planner", "index", "vacuum", "snapshot", "query",
             "wal", "pager", "cache", "schema", "trigger",
             "cursor", "overflow", "freelist", "varint", "record",
             "window", "ranking", "prefix", "spatial", "rtree"]
          val adjs = Vector.fromList
            ["fast", "atomic", "durable", "concurrent", "compact",
             "indexed", "resumable", "ordered", "verified", "strict",
             "bounded", "hashed", "sorted", "local", "global",
             "clean", "warm", "dense", "sparse", "stable"]
          val (_, msIndex) = measure (fn () =>
            Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
              Sqlite.withStmt (db, "INSERT INTO docs(rowid, title, body) VALUES (?, ?, ?)") (fn st =>
                let
                  fun loop i =
                    if i > nDocs then ()
                    else
                      let
                        val t1 = Vector.sub (topics, i mod 25)
                        val t2 = Vector.sub (topics, (i * 3 + 1) mod 25)
                        val a1 = Vector.sub (adjs, (i * 7) mod 20)
                        val bucket = Int.toString (i mod 50)
                        val title = a1 ^ " " ^ t1 ^ " engine b" ^ bucket
                        val body = "SQLite " ^ t1 ^ " and " ^ t2 ^ " subsystem tag_" ^ bucket ^
                                   " with " ^ a1 ^ " plan and kw_" ^ bucket ^ "_x"
                      in
                        Sqlite.bindInt (st, 1, i);
                        Sqlite.bindText (st, 2, title);
                        Sqlite.bindText (st, 3, body);
                        ignore (Sqlite.step st);
                        Sqlite.reset st;
                        loop (i + 1)
                      end
                in
                  loop 1
                end)))

          val qVec = Vector.fromList
            ["\"atomic database\" AND tag_5", "\"durable storage\" AND tag_10",
             "kw_12* AND plan", "kw_25* AND subsystem",
             "\"strict query\" AND b0", "tag_3* AND engine",
             "\"fast btree\" AND b7", "kw_40*"]
          val (hitsTotal, msQuery) = measure (fn () =>
            Sqlite.withStmt (db, "SELECT rowid FROM docs WHERE docs MATCH ? ORDER BY rank LIMIT 10") (fn st =>
              let
                fun pull n = case Sqlite.step st of SOME _ => pull (n + 1) | NONE => n
                fun loop (i, acc) =
                  if i >= nQueries then acc
                  else
                    let
                      val q = Vector.sub (qVec, i mod Vector.length qVec)
                      val () = Sqlite.bindText (st, 1, q)
                      val h = pull 0
                      val () = Sqlite.reset st
                    in
                      loop (i + 1, acc + h)
                    end
              in
                loop (0, 0)
              end))
          val () = if hitsTotal > 0 then () else raise Fail "fts5 queries returned 0 hits"
        in
          if verbose then
            (reportLine ("6a. FTS5 indexing (" ^ Int.toString nDocs ^ " docs)", nDocs, "docs", msIndex);
             reportLine ("6b. FTS5 BM25 phrase/prefix (" ^ Int.toString nQueries ^ " queries)", nQueries, "queries", msQuery))
          else ()
        end))

  (* Workload 7: R*Tree 2D bounding-box insert + spatial window query *)
  fun benchRtree (nBoxes : int, nQueries : int, verbose : bool) : unit =
    withTmpDb "rtree" (fn dbPath =>
      Sqlite.withDb dbPath (fn db =>
        let
          val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE boxes USING rtree(id, minX, maxX, minY, maxY)")
          val (_, msInsert) = measure (fn () =>
            Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
              Sqlite.withStmt (db, "INSERT INTO boxes(id, minX, maxX, minY, maxY) VALUES (?, ?, ?, ?, ?)") (fn st =>
                let
                  fun loop i =
                    if i > nBoxes then ()
                    else
                      let
                        val x = Real.fromInt ((i * 29) mod 1000)
                        val y = Real.fromInt ((i * 53) mod 1000)
                      in
                        Sqlite.bindInt (st, 1, i);
                        Sqlite.bindReal (st, 2, x);
                        Sqlite.bindReal (st, 3, x + 4.0);
                        Sqlite.bindReal (st, 4, y);
                        Sqlite.bindReal (st, 5, y + 4.0);
                        ignore (Sqlite.step st);
                        Sqlite.reset st;
                        loop (i + 1)
                      end
                in
                  loop 1
                end)))

          val (hitsTotal, msQuery) = measure (fn () =>
            Sqlite.withStmt (db,
              "SELECT id FROM boxes WHERE minX <= ? AND maxX >= ? AND minY <= ? AND maxY >= ?") (fn st =>
              let
                fun pull n = case Sqlite.step st of SOME _ => pull (n + 1) | NONE => n
                fun loop (i, acc) =
                  if i >= nQueries then acc
                  else
                    let
                      val qx = Real.fromInt ((i * 41) mod 950)
                      val qy = Real.fromInt ((i * 67) mod 950)
                      val () = Sqlite.bindReal (st, 1, qx + 25.0)
                      val () = Sqlite.bindReal (st, 2, qx)
                      val () = Sqlite.bindReal (st, 3, qy + 25.0)
                      val () = Sqlite.bindReal (st, 4, qy)
                      val h = pull 0
                      val () = Sqlite.reset st
                    in
                      loop (i + 1, acc + h)
                    end
              in
                loop (0, 0)
              end))
          val () = if hitsTotal > 0 then () else raise Fail "rtree queries returned 0 hits"
        in
          if verbose then
            (reportLine ("7a. R*Tree 2D insert (" ^ Int.toString nBoxes ^ " boxes)", nBoxes, "boxes", msInsert);
             reportLine ("7b. R*Tree spatial window (" ^ Int.toString nQueries ^ " queries)", nQueries, "queries", msQuery))
          else ()
        end))

  (* Workload 8: VACUUM + PRAGMA integrity_check on fragmented DB *)
  fun benchVacuumAndCheck (nRows : int, syncMode : string, verbose : bool) : unit =
    withTmpDb "vacuum" (fn dbPath =>
      Sqlite.withDb dbPath (fn db =>
        let
          val () = Sqlite.exec (db, "PRAGMA journal_mode = DELETE; PRAGMA synchronous = " ^ syncMode ^ ";")
          val () = Sqlite.exec (db, "CREATE TABLE frag(id INTEGER PRIMARY KEY, k INT, payload TEXT)")
          val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
            Sqlite.withStmt (db, "INSERT INTO frag(id, k, payload) VALUES (?, ?, ?)") (fn st =>
              let
                fun loop i =
                  if i > nRows then ()
                  else
                    (Sqlite.bindInt (st, 1, i);
                     Sqlite.bindInt (st, 2, i mod 97);
                     Sqlite.bindText (st, 3, "payload_fragmentation_record_0123456789");
                     ignore (Sqlite.step st);
                     Sqlite.reset st;
                     loop (i + 1))
              in
                loop 1
              end))
          val () = Sqlite.exec (db, "CREATE INDEX idx_frag_k ON frag(k)")
          val () = Sqlite.exec (db, "DELETE FROM frag WHERE (id % 2) = 0")

          val ((), msVac) = measure (fn () => Sqlite.exec (db, "VACUUM"))
          val (ic, msIc) = measure (fn () =>
            Sqlite.colText (Option.valOf (Sqlite.queryOne (db, "PRAGMA integrity_check", [])), 0))
          val () = if ic = "ok" then () else raise Fail ("integrity_check failed: " ^ ic)
          val rem = Sqlite.colInt (Option.valOf (Sqlite.queryOne (db, "SELECT count(*) FROM frag", [])), 0)
          val () = if rem = (nRows + 1) div 2 then () else raise Fail "vacuum row count mismatch"
        in
          if verbose then
            (reportLine ("8a. VACUUM (fragmented " ^ Int.toString nRows ^ "-row DB)", 1, "vacuum", msVac);
             reportLine ("8b. PRAGMA integrity_check", 1, "check", msIc))
          else ()
        end))

  fun runBench () : unit =
    (print "lib/sqlite deterministic -O2 benchmarks:\n";
     benchBulkInsert (25000, "NORMAL", true);
     benchPointAndRange (25000, 50000, 2000, 50, "NORMAL", true);
     benchJoinGroupWindow (1000, 10000, true);
     benchWalBursts (500, 20, "NORMAL", true);
     benchFts5 (2000, 500, true);
     benchRtree (5000, 1000, true);
     benchVacuumAndCheck (25000, "NORMAL", true))

  val smokeTests =
    Test.describe "sqlite-bench-smoke"
      [Test.it "bulk-insert-smoke" (fn () => (benchBulkInsert (40, "OFF", false); check ("ok", true))),
       Test.it "point-and-range-smoke" (fn () => (benchPointAndRange (80, 60, 10, 4, "OFF", false); check ("ok", true))),
       Test.it "join-group-window-smoke" (fn () => (benchJoinGroupWindow (15, 80, false); check ("ok", true))),
       Test.it "wal-bursts-smoke" (fn () => (benchWalBursts (5, 10, "OFF", false); check ("ok", true))),
       Test.it "fts5-smoke" (fn () => (benchFts5 (60, 10, false); check ("ok", true))),
       Test.it "rtree-smoke" (fn () => (benchRtree (50, 10, false); check ("ok", true))),
       Test.it "vacuum-and-check-smoke" (fn () => (benchVacuumAndCheck (60, "OFF", false); check ("ok", true)))]

  fun runSmoke () : unit = ()
end

structure SqliteBenchMain = Main (struct val name = "sqlite-bench" val tests = SqliteBench.smokeTests end)

val () =
  if List.exists (fn a => a = "--bench") (CommandLine.arguments ()) then
    SqliteBench.runBench ()
  else
    SqliteBenchMain.main ()
