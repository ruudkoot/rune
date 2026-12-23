(* libraries: test/unit collections calendar math/float math/stats rational sqlite csv relation *)
(* Deterministic -O2 benchmark suite and fast test-lib smoke check for lib/relation
   and lib/csv (docs/plans/lib/relation.md, M14).
   Default (no --bench): runs a fast (<2s) smoke check of all kernels under Test/Main.
   With --bench: runs the full-scale workloads, prints Runtime.stats () summaries,
   and asserts every production performance target. *)
structure RelationBench =
struct
  val check = Expect.that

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

  fun measureWithStats (f : unit -> 'a) : 'a * real * {instrs : int, allocMiB : real, liveMiB : real} =
    let
      val s0 = Runtime.stats ()
      val t0 = Time.now ()
      val r = f ()
      val t1 = Time.now ()
      val s1 = Runtime.stats ()
      val ms0 = elapsedMicros (t0, t1) / 1000.0
      val ms = if ms0 < 0.001 then 0.001 else ms0
      val instrs = #instructions s1 - #instructions s0
      val allocMiB = Real.fromInt (#bytes s1 - #bytes s0) / 1048576.0
      val liveMiB = Real.fromInt (#live s1) / 1048576.0
    in
      (r, ms, {instrs = instrs, allocMiB = allocMiB, liveMiB = liveMiB})
    end

  fun reportStatLine (name : string, ms : real, targetOpt : real option,
                      st : {instrs : int, allocMiB : real, liveMiB : real}) : unit =
    let
      val tgtStr =
        case targetOpt of
          NONE => "        -"
        | SOME t => "<" ^ padLeft (7, fmtReal (1, t)) ^ "ms"
    in
      print ("  " ^ padRight (40, name) ^
             padLeft (9, fmtReal (2, ms)) ^ " ms  " ^
             tgtStr ^ "  " ^
             padLeft (12, Int.toString (#instrs st)) ^ " instrs  " ^
             padLeft (7, fmtReal (2, #allocMiB st)) ^ " MiB alloc  " ^
             padLeft (6, fmtReal (2, #liveMiB st)) ^ " MiB live\n")
    end

  fun assertBelow (label : string, ms : real, limitMs : real) : unit =
    if ms < limitMs then ()
    else
      raise Fail (label ^ ": " ^ fmtReal (2, ms) ^ " ms exceeded target < " ^ fmtReal (2, limitMs) ^ " ms")

  (* ---- B1_csv: 500k x 5-col CSV ingestion ---- *)

  fun buildCsvText (nRows : int) : string =
    let
      val header = "id,grp,val,flag,tag\n"
      val chunkSize = 5000
      fun buildChunk (startIdx : int, endIdx : int) : string =
        let
          fun loop (i, acc) =
            if i < startIdx then String.concat acc
            else
              let
                val line =
                  Int.toString i ^ "," ^
                  Int.toString (i mod 50) ^ "," ^
                  Real.toString (Real.fromInt (i mod 1000) * 0.25) ^ "," ^
                  (if i mod 2 = 0 then "true" else "false") ^ ",tag_" ^
                  Int.toString (i mod 20) ^ "\n"
              in
                loop (i - 1, line :: acc)
              end
        in
          loop (endIdx - 1, [])
        end
      fun chunks (i, acc) =
        if i >= nRows then String.concat (header :: List.rev acc)
        else
          let val hi = Int.min (nRows, i + chunkSize)
          in chunks (hi, buildChunk (i, hi) :: acc) end
    in
      chunks (0, [])
    end

  fun runB1Csv (nRows : int, verbose : bool, checkTarget : bool) : unit =
    let
      val cId = RelCol.int "id"
      val cGrp = RelCol.int "grp"
      val cVal = RelCol.real "val"
      val cFlag = RelCol.bool "flag"
      val cTag = RelCol.string "tag"
      val schema = [RelCol.any cId, RelCol.any cGrp, RelCol.any cVal, RelCol.any cFlag, RelCol.any cTag]
      val csvText = buildCsvText nRows
      val fastOpts : Csv.options = {
        delim = #delim Csv.defaultOptions,
        quote = #quote Csv.defaultOptions,
        hasHeader = #hasHeader Csv.defaultOptions,
        trimWhitespace = #trimWhitespace Csv.defaultOptions,
        missingTokens = [""],
        maxRows = #maxRows Csv.defaultOptions,
        maxFields = #maxFields Csv.defaultOptions,
        maxCellBytes = #maxCellBytes Csv.defaultOptions
      }
      val () = Runtime.collect ()

      val (relFast, msIngestFast, stIngestFast) =
        measureWithStats (fn () =>
          RelIo.fromCsvString {schema = schema, options = fastOpts} csvText)
      val () =
        if Rel.nrows relFast = nRows andalso Rel.ncols relFast = 5 then ()
        else raise Fail "B1_csv: row/col count mismatch (fastOpts)"

      val (sliceRows, msScan, stScan) =
        measureWithStats (fn () =>
          Csv.scanSlices Csv.defaultOptions (fn (_, _, acc) => acc + 1) 0 csvText)
      val () =
        if sliceRows = nRows then ()
        else raise Fail "B1_csv: scanSlices row count mismatch"

      val (relDef, msIngestDef, stIngestDef) =
        if verbose then
          measureWithStats (fn () =>
            RelIo.fromCsvString {schema = schema, options = Csv.defaultOptions} csvText)
        else (relFast, 0.0, stIngestFast)
      val () =
        if Rel.nrows relDef = nRows then ()
        else raise Fail "B1_csv: row count mismatch (defaultOptions)"
    in
      if verbose then
        (reportStatLine ("B1_csv RelIo.fromCsvString (fast, " ^ Int.toString nRows ^ "x5)", msIngestFast, SOME 2850.0, stIngestFast);
         reportStatLine ("B1_csv Csv.scanSlices (" ^ Int.toString nRows ^ "x5)", msScan, SOME 2850.0, stScan);
         reportStatLine ("B1_csv RelIo.fromCsvString (def, " ^ Int.toString nRows ^ "x5)", msIngestDef, NONE, stIngestDef))
      else ();
      if checkTarget then
        (assertBelow ("B1_csv RelIo.fromCsvString", msIngestFast, 2850.0);
         assertBelow ("B1_csv Csv.scanSlices", msScan, 2850.0))
      else ()
    end

  (* ---- B3 & B4: 100k rows, 10k Rel.lookupInt probes (< 80 ms), 1k Rel.rangeInt queries (< 35 ms) ---- *)

  fun runB3AndB4 (nRows : int, nProbes : int, nRanges : int, rangeWidth : int,
                  verbose : bool, checkTarget : bool) : unit =
    let
      val cId = RelCol.int "id"
      val cGrp = RelCol.int "grp"
      val cVal = RelCol.real "val"
      val cTag = RelCol.string "tag"
      val rel =
        Rel.fromColumns
          [RelCol.tabulate cId nRows (fn i => i),
           RelCol.tabulate cGrp nRows (fn i => i mod 100),
           RelCol.tabulate cVal nRows (fn i => Real.fromInt i * 1.5),
           RelCol.tabulate cTag nRows (fn i => "t" ^ Int.toString (i mod 32))]
      val () = Runtime.collect ()

      (* B3: buildHashIndex + 10k Rel.lookupInt *)
      val (relHash, msHashBuild, stHashBuild) =
        measureWithStats (fn () => Rel.buildHashIndex [RelCol.any cId] rel)
      val (probeHits, msProbe, stProbe) =
        measureWithStats (fn () =>
          let
            fun loop (i, hits) =
              if i >= nProbes then hits
              else
                let
                  val k = (i * 97) mod nRows
                  val rs = Rel.lookupInt (cId, k) relHash
                in
                  loop (i + 1, hits + List.length rs)
                end
          in
            loop (0, 0)
          end)
      val () =
        if probeHits = nProbes then ()
        else raise Fail "B3: lookupInt hit count mismatch"
      val msHashTotal = msHashBuild + msProbe
      val stHashTotal = {
        instrs = #instrs stHashBuild + #instrs stProbe,
        allocMiB = #allocMiB stHashBuild + #allocMiB stProbe,
        liveMiB = #liveMiB stProbe
      }

      (* B4: buildOrderedIndex + 1k Rel.rangeInt *)
      val (relOrd, msOrdBuild, stOrdBuild) =
        measureWithStats (fn () => Rel.buildOrderedIndex cId rel)
      val maxLo = Int.max (1, nRows - rangeWidth)
      val (rangeHits, msRange, stRange) =
        measureWithStats (fn () =>
          let
            fun loop (i, hits) =
              if i >= nRanges then hits
              else
                let
                  val lo = (i * 53) mod maxLo
                  val hi = lo + rangeWidth
                  val rs = Rel.rangeInt (cId, SOME lo, SOME hi, {inclusiveLo = true, inclusiveHi = false}) relOrd
                in
                  loop (i + 1, hits + List.length rs)
                end
          in
            loop (0, 0)
          end)
      val () =
        if rangeHits = nRanges * rangeWidth then ()
        else raise Fail "B4: rangeInt hit count mismatch"
      val msOrdTotal = msOrdBuild + msRange
      val stOrdTotal = {
        instrs = #instrs stOrdBuild + #instrs stRange,
        allocMiB = #allocMiB stOrdBuild + #allocMiB stRange,
        liveMiB = #liveMiB stRange
      }
    in
      if verbose then
        (reportStatLine ("B3 buildHashIndex (" ^ Int.toString nRows ^ ")", msHashBuild, NONE, stHashBuild);
         reportStatLine ("B3 lookupInt probe-only (" ^ Int.toString nProbes ^ ")", msProbe, SOME 80.0, stProbe);
         reportStatLine ("B3 build+probe (" ^ Int.toString nProbes ^ ")", msHashTotal, NONE, stHashTotal);
         reportStatLine ("B4 buildOrderedIndex (" ^ Int.toString nRows ^ ")", msOrdBuild, NONE, stOrdBuild);
         reportStatLine ("B4 rangeInt query-only (" ^ Int.toString nRanges ^ "x" ^ Int.toString rangeWidth ^ ")", msRange, SOME 35.0, stRange);
         reportStatLine ("B4 build+range (" ^ Int.toString nRanges ^ ")", msOrdTotal, NONE, stOrdTotal))
      else ();
      if checkTarget then
        (assertBelow ("B3 lookupInt probe-only", msProbe, 80.0);
         assertBelow ("B4 rangeInt query-only", msRange, 35.0))
      else ()
    end

  (* ---- B9: 100k x 200k Rel.asofJoin (< 450 ms) ---- *)

  fun runB9Asof (nLeft : int, nRight : int, verbose : bool, checkTarget : bool) : unit =
    let
      val cTs = RelCol.int "ts"
      val cLVal = RelCol.real "lval"
      val cRVal = RelCol.real "rval"
      val leftOrd =
        Rel.orderBy [RelExpr.Order.asc cTs]
          (Rel.fromColumns
             [RelCol.tabulate cTs nLeft (fn i => i * 2 + 1),
              RelCol.tabulate cLVal nLeft (fn i => Real.fromInt i)])
      val rightOrd =
        Rel.orderBy [RelExpr.Order.asc cTs]
          (Rel.fromColumns
             [RelCol.tabulate cTs nRight (fn j => j),
              RelCol.tabulate cRVal nRight (fn j => Real.fromInt j * 0.5)])
      val () = Runtime.collect ()

      val (joined, msAsof, stAsof) =
        measureWithStats (fn () =>
          Rel.asofJoin {by = [], on = cTs, direction = RelExpr.Order.backward} (leftOrd, rightOrd))
      val () =
        if Rel.orderedNrows joined = nLeft then ()
        else raise Fail "B9: asofJoin row count mismatch"
    in
      if verbose then
        reportStatLine ("B9 asofJoin (" ^ Int.toString nLeft ^ "x" ^ Int.toString nRight ^ ")",
                        msAsof, SOME 450.0, stAsof)
      else ();
      if checkTarget then
        assertBelow ("B9 asofJoin", msAsof, 450.0)
      else ()
    end

  (* ---- B10: 50k left x 10k right RelIvm.initIntJoinSum + 100 delta batches + snapshot (< 500 ms) ---- *)

  fun runB10Ivm (nLeft : int, nRight : int, nBatches : int, batchRows : int,
                 verbose : bool, checkTarget : bool) : unit =
    let
      val cLk = RelCol.int "lk"
      val cLv = RelCol.real "lv"
      val cRk = RelCol.int "rk"
      val cRg = RelCol.int "rg"
      val cGrp = RelCol.int "grp"
      val cSum = RelCol.real "sum"

      val leftRel =
        Rel.fromColumns
          [RelCol.tabulate cLk nLeft (fn i => i mod nRight),
           RelCol.tabulate cLv nLeft (fn i => Real.fromInt ((i mod 17) + 1))]
      val rightRel =
        Rel.fromColumns
          [RelCol.tabulate cRk nRight (fn j => j),
           RelCol.tabulate cRg nRight (fn j => j mod 100)]

      val emptyR = Rel.empty [RelCol.any cRk, RelCol.any cRg]
      val batches =
        List.tabulate (nBatches, fn b =>
          let
            val lIns =
              Rel.fromColumns
                [RelCol.tabulate cLk batchRows (fn i => (b * batchRows + i) mod nRight),
                 RelCol.tabulate cLv batchRows (fn i => Real.fromInt (((b + i) mod 13) + 1))]
            val lDel =
              Rel.fromColumns
                [RelCol.tabulate cLk batchRows (fn i => (b * batchRows + i) mod nRight),
                 RelCol.tabulate cLv batchRows (fn i => Real.fromInt (((b * batchRows + i) mod 17) + 1))]
          in
            (lIns, lDel, emptyR, emptyR)
          end)
      val () = Runtime.collect ()

      val (snap, msIvm, stIvm) =
        measureWithStats (fn () =>
          let
            val (v0, _) =
              RelIvm.initIntJoinSum {leftKey = cLk, leftVal = cLv, rightKey = cRk, rightGroup = cRg}
                (leftRel, rightRel)
            val vFinal =
              List.foldl (fn ((li, ld, ri, rd), v) =>
                let val (v', _) = RelIvm.stepIntJoinSum (v, li, ld, ri, rd)
                in v' end) v0 batches
          in
            RelIvm.snapshotIntJoinSum {groupCol = cGrp, sumCol = cSum} vFinal
          end)
      val () =
        if Rel.nrows snap > 0 then ()
        else raise Fail "B10: snapshotIntJoinSum empty"
    in
      if verbose then
        reportStatLine ("B10 IntJoinSum (" ^ Int.toString nLeft ^ "x" ^ Int.toString nRight ^ "+" ^
                        Int.toString nBatches ^ "d)", msIvm, SOME 500.0, stIvm)
      else ();
      if checkTarget then
        assertBelow ("B10 IntJoinSum", msIvm, 500.0)
      else ()
    end

  (* ---- B11: 50k rows RelOltp 5k mixed insert/upsert/delete (< 60 ms) ---- *)

  fun runB11Oltp (nInit : int, nOps : int, verbose : bool, checkTarget : bool) : unit =
    let
      val cId = RelCol.int "id"
      val cVal = RelCol.real "val"
      val cTag = RelCol.string "tag"
      val baseRel =
        Rel.fromColumnsWithKey [RelCol.any cId]
          [RelCol.tabulate cId nInit (fn i => i),
           RelCol.tabulate cVal nInit (fn i => Real.fromInt i * 0.5),
           RelCol.tabulate cTag nInit (fn i => "row_" ^ Int.toString (i mod 16))]
      val t0 = RelOltp.fromRel [RelCol.any cId] baseRel
      val ops =
        List.tabulate (nOps, fn i =>
          case i mod 3 of
            0 => (0, nInit + i, Real.fromInt i, "ins")
          | 1 => (1, (i * 7) mod nInit, Real.fromInt i + 1.0, "upd")
          | _ => (2, (i * 11) mod nInit, 0.0, ""))
      val () = Runtime.collect ()

      val (tFinal, msOltp, stOltp) =
        measureWithStats (fn () =>
          List.foldl (fn ((kind, k, v, s), tbl) =>
            case kind of
              0 => RelOltp.insert [RelOltp.cell (cId, k), RelOltp.cell (cVal, v), RelOltp.cell (cTag, s)] tbl
            | 1 => RelOltp.upsert [RelOltp.cell (cId, k), RelOltp.cell (cVal, v), RelOltp.cell (cTag, s)] tbl
            | _ => RelOltp.deleteInt k tbl) t0 ops)
      val () =
        if RelOltp.size tFinal > 0 andalso Option.isSome (RelOltp.lookupInt nInit tFinal) then ()
        else raise Fail "B11: RelOltp size/lookup check failed"
    in
      if verbose then
        reportStatLine ("B11 RelOltp (" ^ Int.toString nInit ^ ", " ^ Int.toString nOps ^ " ops)",
                        msOltp, SOME 60.0, stOltp)
      else ();
      if checkTarget then
        assertBelow ("B11 RelOltp", msOltp, 60.0)
      else ()
    end

  (* ---- B7_auto_wcoj: Cyclic triangle E(x,y) |><| E(y,z) |><| E(z,x) via Rel.equijoin + RelPlan.optimize ---- *)

  fun runB7AutoWcoj (cliqueN : int, wingA : int, wingB : int, verbose : bool) : unit =
    let
      val cX = RelCol.int "x"
      val cY = RelCol.int "y"
      val cZ = RelCol.int "z"

      (* Clique on 1..cliqueN plus skewed bipartite wings with no closing back-edges *)
      val edgesRev = ref ([] : (int * int) list)
      fun addClique i =
        if i > cliqueN then ()
        else
          let
            fun inner j =
              if j > cliqueN then ()
              else (if i <> j then edgesRev := (i, j) :: !edgesRev else (); inner (j + 1))
          in
            inner 1;
            addClique (i + 1)
          end
      val () = addClique 1
      fun addWings i =
        if i >= wingA then ()
        else
          let
            val a = 10000 + i
            fun inner j =
              if j >= wingB then ()
              else
                let val b = 20000 + j
                    val c = 30000 + i
                in
                  edgesRev := (a, b) :: (b, c) :: !edgesRev;
                  inner (j + 1)
                end
          in
            inner 0;
            addWings (i + 1)
          end
      val () = addWings 0
      val edges = List.rev (!edgesRev)
      val xs = List.map #1 edges
      val ys = List.map #2 edges

      val eXY = Rel.fromColumns [RelCol.fromList cX xs, RelCol.fromList cY ys]
      val eYZ = Rel.fromColumns [RelCol.fromList cY xs, RelCol.fromList cZ ys]
      val eZX = Rel.fromColumns [RelCol.fromList cZ xs, RelCol.fromList cX ys]

      val triJoin =
        Rel.equijoin [RelCol.any cZ, RelCol.any cX]
          (Rel.equijoin [RelCol.any cY] (eXY, eYZ), eZX)
      val triPlan = Rel.optimizePlan triJoin
      val () =
        if RelPlan.usesCyclicWcoj triPlan then ()
        else raise Fail "B7_auto_wcoj: expected RelPlan.usesCyclicWcoj = true"

      val () = Runtime.collect ()
      val (autoRes, msAuto, stAuto) =
        measureWithStats (fn () => Rel.materialize triJoin)
      val () = Runtime.collect ()
      val (manualRes, msManual, stManual) =
        measureWithStats (fn () =>
          RelWcoj.wcojRel {
            atoms = [(["x", "y"], eXY), (["y", "z"], eYZ), (["z", "x"], eZX)],
            varOrder = ["x", "y", "z"]
          })
      val expectedTris = cliqueN * (cliqueN - 1) * (cliqueN - 2)
      val () =
        if Rel.nrows autoRes = expectedTris andalso Rel.nrows manualRes = expectedTris then ()
        else raise Fail ("B7_auto_wcoj: triangle count mismatch (got "
                         ^ Int.toString (Rel.nrows autoRes) ^ ", expected "
                         ^ Int.toString expectedTris ^ ")")
    in
      if verbose then
        (reportStatLine ("B7_auto_wcoj Rel.equijoin (tris=" ^ Int.toString expectedTris ^ ")",
                         msAuto, NONE, stAuto);
         reportStatLine ("B7_manual RelWcoj.wcojRel (tris=" ^ Int.toString expectedTris ^ ")",
                         msManual, NONE, stManual))
      else ()
    end

  fun runBench () : unit =
    let
      val sStart = Runtime.stats ()
      val tStart = Time.now ()
      val () = (
        print "lib/relation deterministic -O2 benchmarks:\n";
        runB1Csv (500000, true, true);
        runB3AndB4 (100000, 10000, 1000, 20, true, true);
        runB9Asof (100000, 200000, true, true);
        runB10Ivm (50000, 10000, 100, 40, true, true);
        runB11Oltp (50000, 5000, true, true);
        runB7AutoWcoj (25, 25, 80, true)
      )
      val tEnd = Time.now ()
      val sEnd = Runtime.stats ()
      val totalMs = elapsedMicros (tStart, tEnd) / 1000.0
      val totalInstrs = #instructions sEnd - #instructions sStart
      val totalBytes = #bytes sEnd - #bytes sStart
      val totalObjs = #objects sEnd - #objects sStart
    in
      print ("PASS relation-bench: total=" ^ fmtReal (2, totalMs) ^ " ms, " ^
             Int.toString totalInstrs ^ " instructions, " ^
             Int.toString totalBytes ^ " bytes (" ^
             fmtReal (2, Real.fromInt totalBytes / 1048576.0) ^ " MiB), " ^
             Int.toString totalObjs ^ " objects, " ^
             Int.toString (#collections sEnd - #collections sStart) ^ " collections\n")
    end

  val smokeTests =
    Test.describe "relation/bench-smoke"
      [Test.it "B1-csv-smoke" (fn () => (runB1Csv (400, false, false); check ("ok", true))),
       Test.it "B3-B4-lookup-range-smoke" (fn () => (runB3AndB4 (400, 40, 20, 10, false, false); check ("ok", true))),
       Test.it "B9-asof-smoke" (fn () => (runB9Asof (200, 400, false, false); check ("ok", true))),
       Test.it "B10-ivm-smoke" (fn () => (runB10Ivm (200, 50, 5, 10, false, false); check ("ok", true))),
       Test.it "B11-oltp-smoke" (fn () => (runB11Oltp (200, 60, false, false); check ("ok", true))),
       Test.it "B7-auto-wcoj-smoke" (fn () => (runB7AutoWcoj (6, 5, 10, false); check ("ok", true)))]
end

structure RelationBenchMain = Main (struct val name = "relation/bench" val tests = RelationBench.smokeTests end)

val () =
  if List.exists (fn a => a = "--bench") (CommandLine.arguments ()) then
    RelationBench.runBench ()
  else
    RelationBenchMain.main ()
