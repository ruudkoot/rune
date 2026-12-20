(* M14 capped-heap bomb-resistance proof: verifies all six lib/csv & lib/relation
   adversarial bomb classes and 100k-row RelSqlite pushdown + hybrid SQL+UDF
   pass cleanly inside a hard 16 MiB VM heap cap
   (--heap-size 16777216 --heap-limit 16777216) without OOM:
     1. csv-dos-bombs: wide header (maxFields), giant cell (maxCellBytes),
        runaway rows (maxRows), and unclosed quote bomb -> clean Csv.CsvError
     2. fdset-wide-project: FdSet.maxExactProjectAttrs = 24 bounded fallback on
        32 attributes completes instantaneously without exponential blowup
     3. cube-dim-bound: Rel.cube maxCubeDims = 12 rejects 13-dim cube cleanly
        with Rel.ExecError while 6-dim cube succeeds via Agarwal lattice rollup
     4. plan-expr-depth-bound: RelPlan maxPlanDepth = 512 / maxExprDepth = 512
        rejects 600-deep plan and 600-deep expr cleanly with Rel.ExecError
     5. datalog-max-iters: RelWcoj.evalSemiNaive & transitiveClosure stop cleanly
        at maxIters with RelWcoj.DatalogError
     6. sqlite-100k-pushdown-hybrid: 100,000-row facts + 500-row dims SQLite DB,
        uc12b_pushdown (10 / 100,000 fetched) & uc12b_hybrid (< 20,000 / 100,000
        fetched), maxLive < 5 MiB inside 16 MiB hard heap cap *)
structure RelationBombBound =
struct
  infix 1 |>
  fun x |> f = f x

  val repeatStr = BombHarness.repeatStr

  fun setCsvLimits (mr, mf, mb) (o0 : Csv.options) : Csv.options = {
    delim = #delim o0,
    quote = #quote o0,
    hasHeader = #hasHeader o0,
    trimWhitespace = #trimWhitespace o0,
    missingTokens = #missingTokens o0,
    maxRows = mr,
    maxFields = mf,
    maxCellBytes = mb
  }

  fun raisesCsvErr (f : unit -> 'a) : bool =
    BombHarness.expectReject {name = "csv-error", run = f, isExpected = fn Csv.CsvError _ => true | _ => false}

  fun raisesExecErr (f : unit -> 'a) : bool =
    BombHarness.expectReject {name = "rel-exec-error", run = f, isExpected = fn Rel.ExecError _ => true | _ => false}

  fun raisesDatalogErr (f : unit -> 'a) : bool =
    BombHarness.expectReject {name = "rel-datalog-error", run = f, isExpected = fn RelWcoj.DatalogError _ => true | _ => false}

  fun sampleLiveBytes () : int =
    (Runtime.collect (); #live (Runtime.stats ()))

  (* ---- Bomb 1: CSV DoS Bombs ---- *)

  fun testBomb1CsvDos () : bool =
    let
      (* 1a. Wide header exceeding maxFields (5,000 > default 4096, plus 100 > 32) *)
      val hdr5k = "c0" ^ repeatStr (",c", 4999) ^ "\n1" ^ repeatStr (",1", 4999) ^ "\n"
      val hdr100 = "c0" ^ repeatStr (",c", 99) ^ "\n"
      val optsSmallFields = setCsvLimits (1000, 32, 4096) Csv.defaultOptions
      val wideOk =
        raisesCsvErr (fn () => Csv.parseString Csv.defaultOptions hdr5k)
        andalso raisesCsvErr (fn () => Csv.parseString optsSmallFields hdr100)
        andalso raisesCsvErr (fn () => Csv.scanSlices optsSmallFields (fn (_, _, n) => n + 1) 0 hdr100)

      (* 1b. Giant cell exceeding maxCellBytes (both bounded 4096 and default 1 MiB) *)
      val optsSmallCell = setCsvLimits (1000, 64, 4096) Csv.defaultOptions
      val cell8k = "a,b\n1," ^ repeatStr ("X", 8192) ^ "\n"
      val cell1M1 = "a,b\n1," ^ repeatStr ("Y", 1100000) ^ "\n"
      val giantOk =
        raisesCsvErr (fn () => Csv.parseString optsSmallCell cell8k)
        andalso raisesCsvErr (fn () => Csv.foldString optsSmallCell (fn (_, _, _, a) => a + 1) 0 cell8k)
        andalso raisesCsvErr (fn () => Csv.scanSlices Csv.defaultOptions (fn (_, _, a) => a + 1) 0 cell1M1)

      (* 1c. Runaway rows exceeding maxRows *)
      val optsSmallRows = setCsvLimits (100, 64, 4096) Csv.defaultOptions
      val rows200 = "a,b\n" ^ repeatStr ("1,2\n", 200)
      val rowsOk =
        raisesCsvErr (fn () => Csv.parseString optsSmallRows rows200)
        andalso raisesCsvErr (fn () => Csv.foldString optsSmallRows (fn (_, _, _, a) => a + 1) 0 rows200)
        andalso raisesCsvErr (fn () => Csv.scanSlices optsSmallRows (fn (_, _, a) => a + 1) 0 rows200)

      (* 1d. Unclosed quote bomb *)
      val unclosed1 = "a,b\n\"unclosed,cell\n1,2\n"
      val unclosed2 = "a,b\n\"" ^ repeatStr ("Q", 8192)
      val quoteOk =
        raisesCsvErr (fn () => Csv.parseString Csv.defaultOptions unclosed1)
        andalso raisesCsvErr (fn () => Csv.parseString optsSmallCell unclosed2)
        andalso raisesCsvErr (fn () => Csv.scanSlices Csv.defaultOptions (fn (_, _, a) => a + 1) 0 unclosed1)
    in
      Runtime.collect ();
      wideOk andalso giantOk andalso rowsOk andalso quoteOk
    end

  (* ---- Bomb 2: FdSet.maxExactProjectAttrs = 24 Wide Projection ---- *)

  fun testBomb2FdSetWideProject () : bool =
    let
      val attrs32 = List.tabulate (32, fn i => "a" ^ Int.toString i)
      val u32 = FdSet.setFromList attrs32
      val keep16 = FdSet.setFromList (List.take (attrs32, 16))
      val fds32 =
        FdSet.fromList
          ({lhs = FdSet.setFromList ["a0"], rhs = FdSet.setFromList (List.tl attrs32)}
           :: List.tabulate (30, fn i =>
                {lhs = FdSet.setFromList ["a" ^ Int.toString i],
                 rhs = FdSet.setFromList ["a" ^ Int.toString (i + 1)]}))
      val proj16 = FdSet.propagateProject {universe = u32, keep = keep16, fds = fds32}

      (* Also project a 32-column Rel.t carrying FDs onto 16 columns *)
      val cols32 = List.tabulate (32, fn i => RelCol.int ("a" ^ Int.toString i))
      val r32 =
        Rel.fromColumnsRaw {
          columns = List.map (fn c => RelCol.fromList c [1, 2]) cols32,
          fds = fds32,
          rejectNaN = true
        }
      val r16 = Rel.project (List.map RelCol.any (List.take (cols32, 16))) r32
    in
      FdSet.maxExactProjectAttrs = 24
      andalso FdSet.implies (proj16, {lhs = FdSet.setFromList ["a0"], rhs = FdSet.setFromList ["a1"]})
      andalso List.all (fn {lhs, rhs} =>
        FdSet.setSubset (lhs, keep16) andalso FdSet.setSubset (rhs, keep16)) (FdSet.toList proj16)
      andalso Rel.ncols r16 = 16
      andalso Rel.nrows r16 = 2
    end

  (* ---- Bomb 3: Rel.cube maxCubeDims = 12 ---- *)

  fun testBomb3CubeDims () : bool =
    let
      val cols13 = List.tabulate (13, fn i => RelCol.int ("d" ^ Int.toString i))
      val r13 = Rel.fromColumns (List.map (fn c => RelCol.fromList c [1]) cols13)
      val cCnt = RelCol.int "cnt"
      val rej13 =
        raisesExecErr (fn () =>
          Rel.materialize (Rel.cube (List.map RelCol.any cols13) [RelExpr.Agg.count cCnt] r13))

      val cols6 = List.take (cols13, 6)
      val r6 = Rel.fromColumns (List.map (fn c => RelCol.fromList c [1]) cols6)
      val c6 = Rel.cube (List.map RelCol.any cols6) [RelExpr.Agg.count cCnt] r6
    in
      rej13 andalso Rel.nrows c6 = 64
    end

  (* ---- Bomb 4: RelPlan maxPlanDepth = 512 & maxExprDepth = 512 ---- *)

  fun testBomb4DepthBounds () : bool =
    let
      val cId = RelCol.int "id"
      val rBase = Rel.fromColumns [RelCol.fromList cId [1, 2, 3]]
      val truePred = RelExpr.gt (RelExpr.col cId, RelExpr.litInt 0)

      fun nestPlan (0, acc) = acc
        | nestPlan (k, acc) = nestPlan (k - 1, Rel.select truePred acc)
      val rDeepPlan = nestPlan (600, rBase)
      val planRej = raisesExecErr (fn () => Rel.materialize rDeepPlan)

      fun nestExpr (0, e) = e
        | nestExpr (k, e) = nestExpr (k - 1, RelExpr.addInt (e, RelExpr.litInt 1))
      val exprRej =
        raisesExecErr (fn () =>
          let
            val deepE = nestExpr (600, RelExpr.col cId)
            val pred = RelExpr.gt (deepE, RelExpr.litInt 0)
          in
            Rel.materialize (Rel.select pred rBase)
          end)
    in
      planRej andalso exprRej
    end

  (* ---- Bomb 5: RelWcoj.evalSemiNaive & transitiveClosure maxIters ---- *)

  fun testBomb5DatalogMaxIters () : bool =
    let
      val chainTuples = List.tabulate (200, fn i => Vector.fromList [i, i + 1])
      val edgeTrie = RelWcoj.fromTuples {arity = 2, ord = OrdHash.int, tuples = chainTuples}
      val rules : int RelWcoj.rule list = [
        {headPred = "reach",
         headArgs = [RelWcoj.Var "x", RelWcoj.Var "y"],
         body = [RelWcoj.Pos ("edge", [RelWcoj.Var "x", RelWcoj.Var "y"])]},
        {headPred = "reach",
         headArgs = [RelWcoj.Var "x", RelWcoj.Var "z"],
         body = [RelWcoj.Pos ("reach", [RelWcoj.Var "x", RelWcoj.Var "y"]),
                 RelWcoj.Pos ("edge", [RelWcoj.Var "y", RelWcoj.Var "z"])]}
      ]
      val semiRej =
        raisesDatalogErr (fn () =>
          RelWcoj.evalSemiNaive {
            ord = OrdHash.int,
            edb = [("edge", edgeTrie)],
            rules = rules,
            maxIters = 8
          })

      val cSrc = RelCol.int "src"
      val cDst = RelCol.int "dst"
      val edgesRel =
        Rel.fromColumns
          [RelCol.tabulate cSrc 100 (fn i => i),
           RelCol.tabulate cDst 100 (fn i => i + 1)]
      val tcRej =
        raisesDatalogErr (fn () =>
          RelWcoj.transitiveClosure {edges = edgesRel, srcCol = cSrc, dstCol = cDst, maxIters = 5})
    in
      semiRej andalso tcRej
    end

  (* ---- Bomb 6: 100k-Row RelSqlite Pushdown + Hybrid SQL+UDF (< 5 MiB Live Heap) ---- *)

  fun cleanupDbFiles (dbPath : string) : unit =
    List.app (fn suf =>
      OS.FileSys.remove (dbPath ^ suf) handle OS.SysErr _ => ())
      ["", "-journal", "-wal", "-shm", "-subjournal"]

  fun withTmpDb (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val dbPath = base ^ "_rel_bomb.db"
      val () = cleanupDbFiles dbPath
      val res = f dbPath handle ex => (cleanupDbFiles dbPath; raise ex)
      val () = cleanupDbFiles dbPath
    in
      res
    end

  fun testBomb6Sqlite100k () : bool * int =
    withTmpDb (fn dbPath =>
      let
        val opts : Sqlite.open_options = {
          vfs = NONE,
          readOnly = false,
          create = true,
          uri = false,
          cachePages = SOME 32,
          busyTimeoutMs = NONE
        }
        val db = Sqlite.openWith (dbPath, opts)
        fun run () =
          let
            val () = Sqlite.exec (db, "PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL;")
            val () = Sqlite.exec (db,
              "CREATE TABLE dims (dim_id INTEGER PRIMARY KEY, category TEXT, weight REAL);" ^
              "CREATE TABLE facts (id INTEGER PRIMARY KEY, dim_id INTEGER, tag TEXT, amount REAL);")

            val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn txDb =>
              Sqlite.withStmt (txDb, "INSERT INTO dims VALUES (?1, ?2, ?3)") (fn st =>
                let
                  fun loop d =
                    if d >= 500 then ()
                    else
                      (Sqlite.reset st;
                       Sqlite.bindInt (st, 1, d);
                       Sqlite.bindText (st, 2, "cat_" ^ Int.toString (d mod 20));
                       Sqlite.bindReal (st, 3, Real.fromInt ((d mod 10) + 1) * 0.5);
                       ignore (Sqlite.step st);
                       loop (d + 1))
                in
                  loop 0
                end))

            val totalFacts = 100000
            val batchSize = 5000
            val tags = Vector.fromList ["A", "B", "C", "D", "E"]
            val insSt = Sqlite.prepare (db, "INSERT INTO facts VALUES (?1, ?2, ?3, ?4)")
            fun seedBatches startId =
              if startId >= totalFacts then ()
              else
                let
                  val endId = Int.min (totalFacts, startId + batchSize)
                  val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
                    let
                      fun loop i =
                        if i >= endId then ()
                        else
                          let
                            val tagIdx = if (i mod 101) < 19 then 0 else ((i mod 4) + 1)
                          in
                            Sqlite.reset insSt;
                            Sqlite.bindInt (insSt, 1, i);
                            Sqlite.bindInt (insSt, 2, i mod 500);
                            Sqlite.bindText (insSt, 3, Vector.sub (tags, tagIdx));
                            Sqlite.bindReal (insSt, 4, Real.fromInt (10 + (i mod 1000)));
                            ignore (Sqlite.step insSt);
                            loop (i + 1)
                          end
                    in
                      loop startId
                    end)
                in
                  seedBatches endId
                end
            val () = seedBatches 0
            val () = Sqlite.finalize insSt

            val maxLive = ref (sampleLiveBytes ())
            fun trackLive () =
              let val l = sampleLiveBytes ()
              in if l > !maxLive then maxLive := l else () end

            val cId = RelCol.int "id"
            val cDimId = RelCol.int "dim_id"
            val cTag = RelCol.string "tag"
            val cAmt = RelCol.real "amount"
            val cCat = RelCol.string "category"
            val cWeight = RelCol.real "weight"
            val cTotal = RelCol.real "total"
            val cCnt = RelCol.int "cnt"

            val factsDb = RelSqlite.scanTable (db, "facts",
              [RelCol.any cId, RelCol.any cDimId, RelCol.any cTag, RelCol.any cAmt])
            val dimsDb = RelSqlite.scanTable (db, "dims",
              [RelCol.any cDimId, RelCol.any cCat, RelCol.any cWeight])

            (* uc12b_pushdown: JOIN + WHERE + GROUP BY + LIMIT 10 -> 10 / 100,000 fetched *)
            val pushRes =
              Rel.equijoin [RelCol.any cDimId] (factsDb, dimsDb)
              |> Rel.select (RelExpr.ge (RelExpr.col cAmt, RelExpr.litReal 100.0))
              |> Rel.groupBy [RelCol.any cCat] [RelExpr.Agg.sum (cTotal, cAmt), RelExpr.Agg.count cCnt]
              |> Rel.limit 10
              |> Rel.materialize
            val pushTel = Rel.lastTelemetry pushRes
            val () = trackLive ()

            (* uc12b_hybrid: JOIN + SQL WHERE (tag = 'A') + local UDF residual spanning facts & dims -> < 20,000 / 100,000 fetched *)
            val hybridPred =
              RelExpr.andb
                (RelExpr.eq (RelExpr.col cTag, RelExpr.litStr "A"),
                 RelExpr.map2 (fn (a, w) => Real.round (a + w) mod 3 = 0)
                   (RelExpr.col cAmt, RelExpr.col cWeight))
            val hybRes =
              Rel.equijoin [RelCol.any cDimId] (factsDb, dimsDb)
              |> Rel.select hybridPred
              |> Rel.groupBy [RelCol.any cCat] [RelExpr.Agg.sum (cTotal, cAmt), RelExpr.Agg.count cCnt]
              |> Rel.materialize
            val hybTel = Rel.lastTelemetry hybRes
            val () = trackLive ()

            val pushOk =
              #pushedJoin pushTel
              andalso #pushedFilter pushTel
              andalso #pushedGroupBy pushTel
              andalso #pushedLimit pushTel = SOME 10
              andalso #rowsFetched pushTel = 10
              andalso Rel.nrows pushRes = 10

            val hybOk =
              #pushedJoin hybTel
              andalso #pushedFilter hybTel
              andalso #rowsFetched hybTel > 0
              andalso #rowsFetched hybTel < 20000
              andalso Rel.nrows hybRes = 20

            val fiveMiB = 5 * 1024 * 1024
            val memOk = !maxLive < fiveMiB
            val ok = pushOk andalso hybOk andalso memOk
            val () =
              if ok then ()
              else
                print ("SQLITE100K_DIAG: pushOk=" ^ Bool.toString pushOk
                       ^ " (join=" ^ Bool.toString (#pushedJoin pushTel)
                       ^ ",filt=" ^ Bool.toString (#pushedFilter pushTel)
                       ^ ",grp=" ^ Bool.toString (#pushedGroupBy pushTel)
                       ^ ",lim=" ^ (case #pushedLimit pushTel of NONE => "NONE" | SOME n => Int.toString n)
                       ^ ",fetched=" ^ Int.toString (#rowsFetched pushTel)
                       ^ ",nrows=" ^ Int.toString (Rel.nrows pushRes) ^ ")"
                       ^ " hybOk=" ^ Bool.toString hybOk
                       ^ " (join=" ^ Bool.toString (#pushedJoin hybTel)
                       ^ ",filt=" ^ Bool.toString (#pushedFilter hybTel)
                       ^ ",fetched=" ^ Int.toString (#rowsFetched hybTel)
                       ^ ",nrows=" ^ Int.toString (Rel.nrows hybRes) ^ ")\n")
          in
            (ok, !maxLive)
          end
      in
        let val r = run ()
        in Sqlite.close db; r end
        handle ex => ((Sqlite.close db handle _ => ()); raise ex)
      end)

  (* ---- Bomb 7: RelIo.fromCsvFileInfer 20 MiB streaming guard (B8) ---- *)

  fun testBomb7RelIoCsvInfer () : bool =
    let
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val bigCsv = base ^ "_rel_20m.csv"
      val okCsv = base ^ "_rel_ok.csv"
      fun rmFiles () = (
        OS.FileSys.remove bigCsv handle OS.SysErr _ => ();
        OS.FileSys.remove okCsv handle OS.SysErr _ => ()
      )
      (* Write a 20 MiB CSV in bounded ~64 KiB chunks so writer stays O(1) inside 16 MiB heap *)
      val rowLine = "42,alpha,3.25\n"
      val chunkStr = repeatStr (rowLine, 4681) (* 4681 * 14 = 65534 bytes *)
      fun write20M () =
        let
          val os = TextIO.openOut bigCsv
          val () = TextIO.output (os, "id,name,score\n")
          fun lp 0 = () | lp k = (TextIO.output (os, chunkStr); lp (k - 1))
        in
          (lp 320; TextIO.closeOut os)
          handle ex => ((TextIO.closeOut os handle _ => ()); raise ex)
        end
      fun writeOk10k () =
        let
          val os = TextIO.openOut okCsv
          val () = TextIO.output (os, "id,tag\n")
          fun lp i =
            if i >= 10000 then ()
            else (TextIO.output (os, Int.toString i ^ ",row\n"); lp (i + 1))
        in
          (lp 0; TextIO.closeOut os)
          handle ex => ((TextIO.closeOut os handle _ => ()); raise ex)
        end
      val tightOpts = setCsvLimits (100, 32, 1024) Csv.defaultOptions
      val ok =
        (write20M ();
         (* Old TextIO.inputAll would OOM reading 20 MiB before checking row 1;
            streaming CsvStream infers 16 rows and rejects at row 101 cleanly. *)
         raisesCsvErr (fn () => RelIo.fromCsvFileInfer {options = tightOpts, sampleRows = 16} bigCsv)
         andalso
         (writeOk10k ();
          let val r = RelIo.fromCsvFileInfer {options = Csv.defaultOptions, sampleRows = 16} okCsv
          in Rel.nrows r = 10000 andalso Rel.ncols r = 2 end))
        handle ex => (rmFiles (); raise ex)
      val () = rmFiles ()
    in
      ok
    end

  fun fmtMiB (b : int) : string =
    Real.fmt (StringCvt.FIX (SOME 2)) (Real.fromInt b / 1048576.0)

  fun main () : unit =
    let
      val (b6, maxLive) = testBomb6Sqlite100k ()
    in
      BombHarness.runSuite {
        suite = "relation-bomb-bound",
        checks = [
          ("csv-dos", testBomb1CsvDos),
          ("fdset-wide", testBomb2FdSetWideProject),
          ("cube-dims", testBomb3CubeDims),
          ("plan-expr-depth", testBomb4DepthBounds),
          ("datalog-iters", testBomb5DatalogMaxIters),
          ("sqlite-100k", fn () => b6),
          ("relio-csv-infer", testBomb7RelIoCsvInfer)
        ]
      };
      print ("INFO relation-bomb-bound: maxLive=" ^ fmtMiB maxLive ^ " MiB\n")
    end
end

val () = RelationBombBound.main ()
