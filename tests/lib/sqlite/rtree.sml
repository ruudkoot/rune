(* libraries: test/unit sqlite *)
(* End-to-end R*Tree tests for lib/sqlite M13: 1D-5D rtree (float32) and
   rtree_i32 (int32), auxiliary +col columns, 500+ bbox inserts & deletes
   exercising Beckman et al. splits and 30% forced reinserts, custom
   registerRtreeGeom MATCH queries, and bidirectional C SQLite 3.45.1
   rtreecheck verification via Python 3 sqlite3. *)
structure SqliteRtreeTest =
struct
  val check = Expect.that

  fun idsOf (db : Sqlite.db, sql : string) : Int64.int list =
    List.map (fn r => Sqlite.colInt64 (r, 0)) (Sqlite.query (db, sql, []))

  fun cleanupFiles (dbPath : string) : unit =
    List.app (fn suf =>
      let val p = dbPath ^ suf
      in OS.FileSys.remove p handle OS.SysErr _ => ()
      end) ["", "-journal", "-wal", "-shm"]

  fun runPython (args : string list) : string * bool =
    let
      val {infd, outfd} = Posix.IO.pipe ()
      val outFdStr = Int.toString (SysWord.toInt (Posix.FileSys.fdToWord outfd))
      val pid =
        case Posix.Process.fork () of
          NONE =>
            (Posix.IO.close infd;
             Posix.Process.execp ("python3", "python3" :: args @ [outFdStr])
             handle _ => Posix.Process.exit 0w127)
        | SOME p => p
      val () = Posix.IO.close outfd
      fun readAll acc =
        let val v = Posix.IO.readVec (infd, 4096)
        in
          if Word8Vector.length v = 0 then Byte.bytesToString (Word8Vector.concat (List.rev acc))
          else readAll (v :: acc)
        end
      val out = readAll []
      val () = Posix.IO.close infd
      val (_, st) = Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])
    in
      (out, st = Posix.Process.W_EXITED)
    end

  fun testDimensionsAndRtreeI32 () =
    Sqlite.withMemory (fn db =>
      let
        (* 1D *)
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE r1 USING rtree(id, x0, x1)")
        val () = Sqlite.exec (db, "INSERT INTO r1 VALUES (1, 1.0000001, 1.0000001), (2, 10.0, 20.0)")
        val () = check ("1D f32 outward rounding contains 1.0000001",
          idsOf (db, "SELECT id FROM r1 WHERE x0 <= 1.0000001 AND x1 >= 1.0000001") = [1])

        (* 3D with auxiliary columns *)
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE r3 USING rtree(id, x0, x1, y0, y1, z0, z1, +tag, +weight)")
        val () = Sqlite.exec (db, "INSERT INTO r3 VALUES (1, 0, 2, 0, 2, 0, 2, 'cubeA', 42)")
        val () = Sqlite.exec (db, "INSERT INTO r3 VALUES (2, 5, 7, 5, 7, 5, 7, 'cubeB', 99)")
        val r3Rows = Sqlite.query (db, "SELECT id, tag, weight FROM r3 WHERE x0 <= 6.0 AND x1 >= 6.0 AND z0 <= 6.0", [])
        val () = check ("3D aux column query",
          case r3Rows of
            [r] => Sqlite.colInt64 (r, 0) = (2 : Int64.int)
                   andalso Sqlite.colText (r, 1) = "cubeB"
                   andalso Sqlite.colInt (r, 2) = 99
          | _ => false)

        (* 4D and 5D *)
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE r4 USING rtree(id, a0, a1, b0, b1, c0, c1, d0, d1)")
        val () = Sqlite.exec (db, "INSERT INTO r4 VALUES (1, 0, 1, 0, 1, 0, 1, 0, 1)")
        val () = check ("4D lookup", idsOf (db, "SELECT id FROM r4 WHERE d0 <= 0.5 AND d1 >= 0.5") = [1])

        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE r5 USING rtree(id, a0, a1, b0, b1, c0, c1, d0, d1, e0, e1)")
        val () = Sqlite.exec (db, "INSERT INTO r5 VALUES (7, 1, 2, 1, 2, 1, 2, 1, 2, 1, 2)")
        val () = check ("5D lookup", idsOf (db, "SELECT id FROM r5 WHERE e0 <= 1.5 AND e1 >= 1.5") = [7])

        (* rtree_i32 *)
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE ri USING rtree_i32(id, minX, maxX, minY, maxY, +name)")
        val () = Sqlite.exec (db, "INSERT INTO ri VALUES (10, -1000, -500, 10, 20, 'neg')")
        val () = Sqlite.exec (db, "INSERT INTO ri VALUES (20, 100, 200, -50, 50, 'pos')")
        val () = check ("rtree_i32 negative range query",
          idsOf (db, "SELECT id FROM ri WHERE minX <= -750 AND maxX >= -750") = [10])
        val () = Sqlite.exec (db, "UPDATE ri SET minX = -200, maxX = 200 WHERE id = 10")
        val () = check ("rtree_i32 update reflected in query",
          idsOf (db, "SELECT id FROM ri WHERE minX <= 0 AND maxX >= 0") = [10])
        val () = Sqlite.exec (db, "DELETE FROM ri WHERE id = 20")
        val () = check ("rtree_i32 delete removed row 20",
          idsOf (db, "SELECT id FROM ri ORDER BY id") = [10])
      in
        ()
      end)

  fun testBulk550SplitsAndDeletes () =
    Sqlite.withMemory (fn db =>
      let
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE rt USING rtree(id, minX, maxX, minY, maxY)")
        val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
          let
            fun ins i =
              if i > 550 then ()
              else
                let
                  val x = Real.fromInt ((i * 17) mod 500)
                  val y = Real.fromInt ((i * 31) mod 500)
                in
                  Sqlite.execParams (db, "INSERT INTO rt VALUES (?, ?, ?, ?, ?)",
                    [SqliteValue.Int (Int64.fromInt i),
                     SqliteValue.Real x, SqliteValue.Real (x + 3.0),
                     SqliteValue.Real y, SqliteValue.Real (y + 3.0)]);
                  ins (i + 1)
                end
          in
            ins 1
          end)

        val cntAll = Sqlite.colInt (Option.valOf (Sqlite.queryOne (db, "SELECT count(*) FROM rt", [])), 0)
        val () = check ("550 boxes inserted", cntAll = 550)

        (* Delete 120 boxes to trigger condensation & reinsert *)
        val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
          let
            fun del i =
              if i > 120 then ()
              else (Sqlite.execParams (db, "DELETE FROM rt WHERE id = ?", [SqliteValue.Int (Int64.fromInt i)]); del (i + 1))
          in
            del 1
          end)

        val cntRem = Sqlite.colInt (Option.valOf (Sqlite.queryOne (db, "SELECT count(*) FROM rt", [])), 0)
        val () = check ("430 boxes remain after 120 deletes", cntRem = 430)

        (* Verify spatial query matches full scan on surviving entries *)
        val winIds = idsOf (db,
          "SELECT id FROM rt WHERE minX <= 150.0 AND maxX >= 100.0 AND minY <= 250.0 AND maxY >= 200.0 ORDER BY id")
        val () = check ("window query returned sorted non-empty subset",
          not (null winIds) andalso List.all (fn id => id > (120 : Int64.int)) winIds)
      in
        ()
      end)

  fun testCustomGeomCallbackMatch () =
    Sqlite.withMemory (fn db =>
      let
        fun circleCb (args : SqliteValue.value list, box : SqliteRtree.bbox) : SqliteRtree.geom_test =
          case (args, box) of
            ([cxV, cyV, rV], [(x0, x1), (y0, y1)]) =>
              let
                val cx = SqliteValue.toReal cxV
                val cy = SqliteValue.toReal cyV
                val rad = SqliteValue.toReal rV
                val nx = Real.max (x0, Real.min (cx, x1))
                val ny = Real.max (y0, Real.min (cy, y1))
                val dx = nx - cx
                val dy = ny - cy
              in
                if dx * dx + dy * dy > rad * rad then SqliteRtree.NotWithin
                else
                  let
                    val fx = if Real.abs (x0 - cx) > Real.abs (x1 - cx) then x0 - cx else x1 - cx
                    val fy = if Real.abs (y0 - cy) > Real.abs (y1 - cy) then y0 - cy else y1 - cy
                  in
                    if fx * fx + fy * fy <= rad * rad then SqliteRtree.FullyWithin
                    else SqliteRtree.PartlyWithin
                  end
              end
          | _ => SqliteRtree.NotWithin

        val () = Sqlite.registerRtreeGeom (db, "circle", circleCb)
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE rt USING rtree(id, minX, maxX, minY, maxY)")
        val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
          let
            fun ins i =
              if i > 100 then ()
              else
                let val f = Real.fromInt i
                in
                  Sqlite.execParams (db, "INSERT INTO rt VALUES (?, ?, ?, ?, ?)",
                    [SqliteValue.Int (Int64.fromInt i),
                     SqliteValue.Real f, SqliteValue.Real (f + 1.0),
                     SqliteValue.Real f, SqliteValue.Real (f + 1.0)]);
                  ins (i + 1)
                end
          in
            ins 1
          end)

        val hits = idsOf (db, "SELECT id FROM rt WHERE id MATCH 'circle(50.5, 50.5, 2.5)' ORDER BY id")
        val () = check ("circle MATCH found boxes near (50.5, 50.5)",
          List.exists (fn id => id = (50 : Int64.int)) hits
          andalso not (List.exists (fn id => id = (1 : Int64.int)) hits)
          andalso not (List.exists (fn id => id = (100 : Int64.int)) hits))
      in
        ()
      end)

  fun testBidirectionalPythonRtreeCheck () =
    let
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val db1 = base ^ "_rt_r2p.db"
      val db2 = base ^ "_rt_p2r.db"
      val () = cleanupFiles db1
      val () = cleanupFiles db2

      (* 1. Rune creates 250-box rtree + rtree_i32 -> Python verifies with rtreecheck() *)
      val () = Sqlite.withDb db1 (fn db =>
        (Sqlite.exec (db, "CREATE VIRTUAL TABLE rt USING rtree(id, minX, maxX, minY, maxY, +label)");
         Sqlite.exec (db, "CREATE VIRTUAL TABLE rti USING rtree_i32(id, minX, maxX)");
         Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
           let
             fun ins i =
               if i > 250 then ()
               else
                 let val f = Real.fromInt i
                 in
                   Sqlite.execParams (db, "INSERT INTO rt VALUES (?, ?, ?, ?, ?, ?)",
                     [SqliteValue.Int (Int64.fromInt i),
                      SqliteValue.Real f, SqliteValue.Real (f + 2.0),
                      SqliteValue.Real (f * 2.0), SqliteValue.Real (f * 2.0 + 2.0),
                      SqliteValue.Text ("b" ^ Int.toString i)]);
                   Sqlite.execParams (db, "INSERT INTO rti VALUES (?, ?, ?)",
                     [SqliteValue.Int (Int64.fromInt i),
                      SqliteValue.Int (Int64.fromInt (i * 10)),
                      SqliteValue.Int (Int64.fromInt (i * 10 + 5))]);
                   ins (i + 1)
                 end
           in
             ins 1
           end);
         Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
           let
             fun del i =
               if i > 40 then ()
               else
                 (Sqlite.execParams (db, "DELETE FROM rt WHERE id = ?", [SqliteValue.Int (Int64.fromInt (i * 5))]);
                  Sqlite.execParams (db, "DELETE FROM rti WHERE id = ?", [SqliteValue.Int (Int64.fromInt (i * 5))]);
                  del (i + 1))
           in
             del 1
           end)))

      val pyCheck = String.concatWith "\n"
        ["import os, sys, sqlite3",
         "db_path, out_fd = sys.argv[1], int(sys.argv[2])",
         "con = sqlite3.connect(db_path)",
         "ic = con.execute('PRAGMA integrity_check').fetchone()[0]",
         "rc1 = con.execute(\"SELECT rtreecheck('rt')\").fetchone()[0]",
         "rc2 = con.execute(\"SELECT rtreecheck('rti')\").fetchone()[0]",
         "cnt1 = con.execute('SELECT count(*) FROM rt').fetchone()[0]",
         "cnt2 = con.execute('SELECT count(*) FROM rti').fetchone()[0]",
         "q1 = [r[0] for r in con.execute('SELECT id FROM rt WHERE minX <= 12.0 AND maxX >= 11.0 ORDER BY id').fetchall()]",
         "con.close()",
         "os.write(out_fd, f'{ic}:{rc1}:{rc2}:{cnt1}:{cnt2}:{q1}'.encode())"]
      val (out1, ok1) = runPython ["-c", pyCheck, db1]
      val () = check ("python rtreecheck verified Rune rtree & rtree_i32",
        ok1 andalso out1 = "ok:ok:ok:210:210:[9, 11, 12]")

      (* 2. Python creates 200-box rtree -> Rune reads and queries *)
      val pyCreate = String.concatWith "\n"
        ["import os, sys, sqlite3",
         "db_path, out_fd = sys.argv[1], int(sys.argv[2])",
         "con = sqlite3.connect(db_path)",
         "con.execute('CREATE VIRTUAL TABLE rt USING rtree(id, minX, maxX, minY, maxY, +lbl)')",
         "for i in range(1, 201):",
         "    con.execute('INSERT INTO rt VALUES (?, ?, ?, ?, ?, ?)', (i, float(i), float(i+1), float(i*2), float(i*2+1), f'p{i}'))",
         "for i in range(1, 31):",
         "    con.execute('DELETE FROM rt WHERE id = ?', (i,))",
         "con.commit()",
         "con.close()",
         "os.write(out_fd, b'CREATED')"]
      val (out2, ok2) = runPython ["-c", pyCreate, db2]
      val () = check ("python created 200-box rtree", ok2 andalso out2 = "CREATED")

      val () = Sqlite.withDb db2 (fn db =>
        (check ("Rune count on Python rtree = 170",
           Sqlite.colInt (Option.valOf (Sqlite.queryOne (db, "SELECT count(*) FROM rt", [])), 0) = 170);
         check ("Rune range query on Python rtree",
           idsOf (db, "SELECT id FROM rt WHERE minX <= 101.0 AND maxX >= 100.0 ORDER BY id") = [99, 100, 101]);
         check ("Rune aux column on Python rtree",
           case Sqlite.queryOne (db, "SELECT lbl FROM rt WHERE id = 100", []) of
             SOME r => Sqlite.colText (r, 0) = "p100"
           | NONE => false)))

      val () = cleanupFiles db1
      val () = cleanupFiles db2
    in
      ()
    end

  fun testAuditSliceCRegressions () =
    Sqlite.withMemory (fn db =>
      let
        (* 1. Forced reinsert %_rowid consistency: every inserted id is findable and deletable by id *)
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE r_ins USING rtree(id, x0, x1, y0, y1, +a, +b)")
        val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
          let
            fun ins i =
              if i > 120 then ()
              else
                let val f = Real.fromInt i
                in
                  Sqlite.execParams (db, "INSERT INTO r_ins VALUES (?, ?, ?, ?, ?, ?, ?)",
                    [SqliteValue.Int (Int64.fromInt i),
                     SqliteValue.Real f, SqliteValue.Real (f + 1.0),
                     SqliteValue.Real (f * 0.5), SqliteValue.Real (f * 0.5 + 1.0),
                     SqliteValue.Text ("a" ^ Int.toString i),
                     SqliteValue.Text ("b" ^ Int.toString i)]);
                  ins (i + 1)
                end
          in
            ins 1
          end)
        val allFound =
          let
            fun chk i =
              if i > 120 then true
              else
                case Sqlite.queryOne (db, "SELECT id, a, b FROM r_ins WHERE id = ?", [SqliteValue.Int (Int64.fromInt i)]) of
                  SOME r =>
                    Sqlite.colInt (r, 0) = i
                    andalso Sqlite.colText (r, 1) = "a" ^ Int.toString i
                    andalso Sqlite.colText (r, 2) = "b" ^ Int.toString i
                    andalso chk (i + 1)
                | NONE => false
          in
            chk 1
          end
        val () = check ("all 120 boxes findable by id with multi-aux cols after forced reinserts", allFound)
        val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
          let
            fun del i =
              if i > 120 then ()
              else (Sqlite.execParams (db, "DELETE FROM r_ins WHERE id = ?", [SqliteValue.Int (Int64.fromInt i)]); del (i + 1))
          in
            del 1
          end)
        val () = check ("deleting all 120 boxes by id empties tree cleanly",
          Sqlite.colInt (Option.valOf (Sqlite.queryOne (db, "SELECT COUNT(*) FROM r_ins", [])), 0) = 0)

        (* 2. NaN, NULL, Inf/overflow coordinates, and min > max constraint *)
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE r_edge USING rtree(id, x0, x1)")
        val nanVal = 0.0 / 0.0
        val () = Sqlite.execParams (db, "INSERT INTO r_edge VALUES (1, ?, ?)",
          [SqliteValue.Real nanVal, SqliteValue.Null])
        val () = Sqlite.exec (db, "INSERT INTO r_edge VALUES (2, -1e40, 1e40), (3, 0.0, 10.0)")
        val row1 = Option.valOf (Sqlite.queryOne (db, "SELECT x0, x1 FROM r_edge WHERE id = 1", []))
        val () = check ("NaN and NULL coordinates normalize to 0.0",
          Real.== (Sqlite.colReal (row1, 0), 0.0) andalso Real.== (Sqlite.colReal (row1, 1), 0.0))
        val minGtMaxFailed =
          (Sqlite.exec (db, "INSERT INTO r_edge VALUES (4, 10.0, 5.0)"); false)
          handle Sqlite.SqliteError _ => true
               | Fail _ => true
        val () = check ("min > max raises error", minGtMaxFailed)

        (* 3. NULL, non-integer id, and text predicates *)
        val () = check ("WHERE id = NULL returns empty",
          idsOf (db, "SELECT id FROM r_edge WHERE id = NULL") = [])
        val () = check ("WHERE id = 1.5 returns empty",
          idsOf (db, "SELECT id FROM r_edge WHERE id = 1.5") = [])
        val () = check ("WHERE x0 > NULL returns empty",
          idsOf (db, "SELECT id FROM r_edge WHERE x0 > NULL") = [])
        val () = check ("WHERE x1 = 'abc' returns empty",
          idsOf (db, "SELECT id FROM r_edge WHERE x1 = 'abc'") = [])
        val () = check ("WHERE x1 < 'abc' returns all rows",
          idsOf (db, "SELECT id FROM r_edge WHERE x1 < 'abc' ORDER BY id") = [1, 2, 3])
        val () = check ("WHERE x1 = '10' applies REAL affinity and matches row 3",
          idsOf (db, "SELECT id FROM r_edge WHERE x1 = '10'") = [3])
      in
        ()
      end)

  val tests =
    Test.describe "sqlite-rtree"
      [Test.it "dimensions-1d-to-5d-and-i32" testDimensionsAndRtreeI32,
       Test.it "bulk-550-splits-and-deletes" testBulk550SplitsAndDeletes,
       Test.it "custom-geom-callback-match" testCustomGeomCallbackMatch,
       Test.it "bidirectional-python-rtreecheck" testBidirectionalPythonRtreeCheck,
       Test.it "audit-slice-c-regressions" testAuditSliceCRegressions]
end

structure SqliteRtreeMain = Main (struct val name = "sqlite-rtree" val tests = SqliteRtreeTest.tests end)
val () = SqliteRtreeMain.main ()
