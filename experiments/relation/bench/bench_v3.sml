(* Benchmark driver for V3 (Closed-Universe Columnar Ordered-Bag + Lazy Optimizer)
   covering B1-B11. Pure 7-bit ASCII SML '97, zero _prim, no top-level open. *)
structure BenchV3 =
struct
  infix 0 |>
  fun x |> f = V3.pipe (x, f)

  structure E = V3.E
  structure A = V3.A

  (* ---- B1: Bulk ingest (list -> df and CSV -> df) ---- *)

  fun buildB1FromList (rows : BenchData.b1_row list) : V3.df =
    V3.fromColumns [
      V3Col.fromIntVec ("id", Vector.fromList (List.map #id rows)),
      V3Col.fromIntVec ("grp", Vector.fromList (List.map #grp rows)),
      V3Col.fromStrVec ("cat", Vector.fromList (List.map #cat rows)),
      V3Col.fromRealVec ("score", RealVector.fromList (List.map #score rows)),
      V3Col.fromBoolVec ("active", Vector.fromList (List.map #active rows)),
      V3Col.fromStrVec ("tag", Vector.fromList (List.map #tag rows))
    ]

  fun runB1List (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () => BenchData.b1Rows n,
        kernel = fn rows =>
          let val df = buildB1FromList rows
          in BenchHarness.assertEq ("V3/B1_list", V3.nrows df, n) end
      }
    end

  fun runB1Csv (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () => BenchData.b1CsvString n,
        kernel = fn csv =>
          let val df = V3.fromCsvString Csv.defaultConfig csv
          in BenchHarness.assertEq ("V3/B1_csv", V3.nrows df, n) end
      }
    end

  (* ---- B2: Narrow scan + filter + derived column (lazy optimizer) ---- *)

  fun buildB2Df (rows : BenchData.b2_row list) : V3.df =
    V3.fromColumns [
      V3Col.fromIntVec ("id", Vector.fromList (List.map #id rows)),
      V3Col.fromIntVec ("k1", Vector.fromList (List.map #k1 rows)),
      V3Col.fromIntVec ("k2", Vector.fromList (List.map #k2 rows)),
      V3Col.fromIntVec ("grp", Vector.fromList (List.map #grp rows)),
      V3Col.fromRealVec ("c1", RealVector.fromList (List.map #c1 rows)),
      V3Col.fromRealVec ("c2", RealVector.fromList (List.map #c2 rows)),
      V3Col.fromRealVec ("c3", RealVector.fromList (List.map #c3 rows)),
      V3Col.fromRealVec ("c4", RealVector.fromList (List.map #c4 rows)),
      V3Col.fromStrVec ("s1", Vector.fromList (List.map #s1 rows)),
      V3Col.fromStrVec ("s2", Vector.fromList (List.map #s2 rows)),
      V3Col.fromStrVec ("s3", Vector.fromList (List.map #s3 rows)),
      V3Col.fromBoolVec ("flag", Vector.fromList (List.map #flag rows))
    ]

  fun runB2 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => buildB2Df (BenchData.b2Rows n),
        kernel = fn df =>
          let
            val out =
              V3.lazy df
              |> V3.filter (E.eq (E.modulo (E.col "k1", E.int 10), E.int 0))
              |> V3.withColumn ("bonus", E.add (E.mul (E.col "c1", E.real 1.15),
                                                E.mul (E.col "c2", E.real 0.25)))
              |> V3.select ["id", "grp", "bonus"]
              |> V3.collect
          in
            BenchHarness.assertEq ("V3/B2", V3.nrows out, n div 10)
          end
      }
    end

  (* ---- B3: Point lookup (V3 lacks persistent point index -> filterDf scan) ---- *)

  fun runB3 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val kProbes = #k cfg
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b3Data (n, kProbes)
            val rows = #rows d
            val df = V3.fromColumns [
              V3Col.fromIntVec ("id", Vector.fromList (List.map #id rows)),
              V3Col.fromIntVec ("grp", Vector.fromList (List.map #grp rows)),
              V3Col.fromStrVec ("cat", Vector.fromList (List.map #cat rows)),
              V3Col.fromRealVec ("score", RealVector.fromList (List.map #score rows))
            ]
          in
            (df, #pKeys d, #sKeys d)
          end,
        kernel = fn (df, pKeys, sKeys) =>
          let
            val pHits = List.foldl (fn (k, acc) =>
              acc + V3.nrows (V3.filterDf (E.eq (E.col "id", E.int k)) df)) 0 pKeys
            val sHits = List.foldl (fn (k, acc) =>
              acc + V3.nrows (V3.filterDf (E.eq (E.col "grp", E.int k)) df)) 0 sKeys
          in
            pHits + sHits
          end
      }
    end

  (* ---- B4: Ordered rangeLookup (V3 lacks ordered index -> filterDf scan) ---- *)

  fun runB4 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b4Data (n, 1000)
            val rows = #rows d
            val df = V3.fromColumns [
              V3Col.fromIntVec ("id", Vector.fromList (List.map #id rows)),
              V3Col.fromIntVec ("valKey", Vector.fromList (List.map #valKey rows)),
              V3Col.fromRealVec ("score", RealVector.fromList (List.map #score rows))
            ]
          in
            (df, #queries d)
          end,
        kernel = fn (df, qs) =>
          let
            val total = List.foldl (fn ((lo, hi), acc) =>
              acc + V3.nrows (V3.filterDf (E.between (E.col "valKey", E.int lo, E.int hi)) df)) 0 qs
          in
            BenchHarness.assertEq ("V3/B4", total, 50000)
          end
      }
    end

  (* ---- B5: PK-FK 2-way equijoin + 6-way TPC-H Q5 ---- *)

  fun runB5TwoWay (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val nDims = Int.max (100, n div 10)
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b5TwoWay (n, nDims)
            val facts = V3.fromColumns [
              V3Col.fromIntVec ("fid", Vector.fromList (List.map #fid (#facts d))),
              V3Col.fromIntVec ("did", Vector.fromList (List.map #did (#facts d))),
              V3Col.fromRealVec ("amt", RealVector.fromList (List.map #amt (#facts d)))
            ]
            val dims = V3.fromColumns [
              V3Col.fromIntVec ("did", Vector.fromList (List.map #did (#dims d))),
              V3Col.fromIntVec ("region", Vector.fromList (List.map #region (#dims d))),
              V3Col.fromRealVec ("weight", RealVector.fromList (List.map #weight (#dims d)))
            ]
          in
            (facts, dims)
          end,
        kernel = fn (facts, dims) =>
          let
            val out =
              V3.lazy facts
              |> V3.join {right = V3.lazy dims, on = ["did"], how = V3.Inner}
              |> V3.withColumn ("tot", E.mul (E.col "amt", E.col "weight"))
              |> V3.collect
          in
            BenchHarness.assertEq ("V3/B5_2way", V3.nrows out, n)
          end
      }
    end

  fun runB5Q5 (cfg : BenchHarness.config) : unit =
    let
      val sc = #scale cfg
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b5Q5Data sc
            val regs = V3.fromColumns [
              V3Col.fromIntVec ("r_regionkey", Vector.fromList (List.map #r_regionkey (#regions d))),
              V3Col.fromStrVec ("r_name", Vector.fromList (List.map #r_name (#regions d)))
            ]
            val nats = V3.fromColumns [
              V3Col.fromIntVec ("n_nationkey", Vector.fromList (List.map #n_nationkey (#nations d))),
              V3Col.fromStrVec ("n_name", Vector.fromList (List.map #n_name (#nations d))),
              V3Col.fromIntVec ("n_regionkey", Vector.fromList (List.map #n_regionkey (#nations d)))
            ]
            val sups = V3.fromColumns [
              V3Col.fromIntVec ("s_suppkey", Vector.fromList (List.map #s_suppkey (#suppliers d))),
              V3Col.fromIntVec ("s_nationkey", Vector.fromList (List.map #s_nationkey (#suppliers d)))
            ]
            val custs = V3.fromColumns [
              V3Col.fromIntVec ("c_custkey", Vector.fromList (List.map #c_custkey (#customers d))),
              V3Col.fromIntVec ("c_nationkey", Vector.fromList (List.map #c_nationkey (#customers d)))
            ]
            val ords = V3.fromColumns [
              V3Col.fromIntVec ("o_orderkey", Vector.fromList (List.map #o_orderkey (#orders d))),
              V3Col.fromIntVec ("o_custkey", Vector.fromList (List.map #o_custkey (#orders d))),
              V3Col.fromDateVec ("o_orderdate", Vector.fromList (List.map (CivilDate.toRataDie o #o_orderdate) (#orders d)))
            ]
            val lines = V3.fromColumns [
              V3Col.fromIntVec ("l_orderkey", Vector.fromList (List.map #l_orderkey (#lineitems d))),
              V3Col.fromIntVec ("l_suppkey", Vector.fromList (List.map #l_suppkey (#lineitems d))),
              V3Col.fromRealVec ("l_extendedprice", RealVector.fromList (List.map #l_extendedprice (#lineitems d))),
              V3Col.fromRealVec ("l_discount", RealVector.fromList (List.map #l_discount (#lineitems d)))
            ]
          in
            (d, regs, nats, sups, custs, ords, lines)
          end,
        kernel = fn (d, regs, nats, sups, custs, ords, lines) =>
          let
            val asiaNats =
              V3.lazy nats
              |> V3.joinOn {
                   right = V3.lazy regs |> V3.filter (E.eq (E.col "r_name", E.str (#targetRegion d))),
                   leftOn = ["n_regionkey"], rightOn = ["r_regionkey"],
                   how = V3.Inner, suffix = "_r"
                 }
              |> V3.select ["n_nationkey", "n_name"]
            val asiaSups =
              V3.lazy sups
              |> V3.joinOn {
                   right = asiaNats,
                   leftOn = ["s_nationkey"], rightOn = ["n_nationkey"],
                   how = V3.Inner, suffix = "_n"
                 }
            val ordsFilt =
              V3.lazy ords
              |> V3.filter (E.andE (
                   E.ge (E.col "o_orderdate", E.date (#startDate d)),
                   E.lt (E.col "o_orderdate", E.date (#endDate d))))
            val custOrds =
              ordsFilt
              |> V3.joinOn {
                   right = V3.lazy custs,
                   leftOn = ["o_custkey"], rightOn = ["c_custkey"],
                   how = V3.Inner, suffix = "_c"
                 }
            val coLines =
              V3.lazy lines
              |> V3.joinOn {
                   right = custOrds,
                   leftOn = ["l_orderkey"], rightOn = ["o_orderkey"],
                   how = V3.Inner, suffix = "_o"
                 }
            val q5Df =
              coLines
              |> V3.joinOn {
                   right = asiaSups,
                   leftOn = ["l_suppkey", "c_nationkey"],
                   rightOn = ["s_suppkey", "s_nationkey"],
                   how = V3.Inner, suffix = "_s"
                 }
              |> V3.withColumn ("rev", E.mul (E.col "l_extendedprice", E.sub (E.real 1.0, E.col "l_discount")))
              |> V3.groupBy ["n_name"] [A.sum ("revenue", E.col "rev")]
              |> V3.sort [("revenue", V3.Desc)]
              |> V3.collect
          in
            V3.nrows q5Df
          end
      }
    end

  (* ---- B6: High/low cardinality groupBy + 4 aggs ---- *)

  fun runB6 (highCard : bool) (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val expGrps = if highCard then 10000 else 20
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val rows = BenchData.b6Rows n
          in
            V3.fromColumns [
              V3Col.fromIntVec ("id", Vector.fromList (List.map #id rows)),
              V3Col.fromIntVec ("grp", Vector.fromList (List.map (if highCard then #grpHigh else #grpLow) rows)),
              V3Col.fromRealVec ("x", RealVector.fromList (List.map #x rows))
            ]
          end,
        kernel = fn df =>
          let
            val out =
              V3.lazy df
              |> V3.groupBy ["grp"] [
                   A.count "cnt", A.sum ("s", E.col "x"),
                   A.mean ("m", E.col "x"), A.std ("sd", E.col "x")
                 ]
              |> V3.collect
            val nG = V3.nrows out
            fun sumCnt i acc =
              if i >= nG then acc
              else case V3.cell (out, i, "cnt") of
                     V3Col.SInt c => sumCnt (i + 1) (acc + c)
                   | _ => sumCnt (i + 1) acc
          in
            BenchHarness.assertEq ("V3/B6", nG + sumCnt 0 0, expGrps + n)
          end
      }
    end

  (* ---- B7: Cyclic triangle join ---- *)

  fun runB7 (cfg : BenchHarness.config) : unit =
    let
      val nE = #scale cfg
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val edges = BenchData.b7Edges nE
          in
            V3.fromColumns [
              V3Col.fromIntVec ("x", Vector.fromList (List.map #src edges)),
              V3Col.fromIntVec ("y", Vector.fromList (List.map #dst edges))
            ]
          end,
        kernel = fn eXY =>
          let
            val eYZ = V3.lazy eXY |> V3.rename [("x", "y"), ("y", "z")]
            val eZX = V3.lazy eXY |> V3.rename [("x", "z"), ("y", "x")]
            val tris =
              V3.lazy eXY
              |> V3.join {right = eYZ, on = ["y"], how = V3.Inner}
              |> V3.join {right = eZX, on = ["z", "x"], how = V3.Semi}
              |> V3.collect
          in
            V3.nrows tris
          end
      }
    end

  (* ---- B8: Partitioned window ---- *)

  fun runB8 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val rows = BenchData.b8Rows n
          in
            V3.fromColumns [
              V3Col.fromIntVec ("id", Vector.fromList (List.map #id rows)),
              V3Col.fromIntVec ("sym", Vector.fromList (List.map #sym rows)),
              V3Col.fromIntVec ("ts", Vector.fromList (List.map #ts rows)),
              V3Col.fromRealVec ("px", RealVector.fromList (List.map #px rows))
            ]
          end,
        kernel = fn df =>
          let
            val out =
              V3.lazy df
              |> V3.window {
                   partitionBy = ["sym"],
                   orderBy = [("ts", V3.Asc)],
                   specs = [
                     {outName = "prevPx", winOp = V3.WinLag {col = "px", offset = 1, default = NONE}},
                     {outName = "sma20", winOp = V3.WinRollingMean {col = "px", window = 20, minPeriods = 1}},
                     {outName = "sd20", winOp = V3.WinRollingStd {col = "px", window = 20, minPeriods = 2}}
                   ]
                 }
              |> V3.window {
                   partitionBy = ["sym"],
                   orderBy = [("px", V3.Asc)],
                   specs = [{outName = "rnk", winOp = V3.WinRank}]
                 }
              |> V3.collect
          in
            BenchHarness.assertEq ("V3/B8", V3.nrows out, n)
          end
      }
    end

  (* ---- B9: Financial asofJoin ---- *)

  fun runB9 (cfg : BenchHarness.config) : unit =
    let
      val nT = #scale cfg
      val nQ = nT * 2
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b9Data (nT, nQ)
            val tDf =
              V3.lazy (V3.fromColumns [
                V3Col.fromIntVec ("tid", Vector.fromList (List.map #tid (#trades d))),
                V3Col.fromIntVec ("sym", Vector.fromList (List.map #sym (#trades d))),
                V3Col.fromRealVec ("ts", RealVector.fromList (List.map #ts (#trades d))),
                V3Col.fromRealVec ("qty", RealVector.fromList (List.map #qty (#trades d)))
              ])
              |> V3.sort [("ts", V3.Asc)]
              |> V3.collect
            val qDf =
              V3.lazy (V3.fromColumns [
                V3Col.fromIntVec ("qid", Vector.fromList (List.map #qid (#quotes d))),
                V3Col.fromIntVec ("sym", Vector.fromList (List.map #sym (#quotes d))),
                V3Col.fromRealVec ("ts", RealVector.fromList (List.map #ts (#quotes d))),
                V3Col.fromRealVec ("bid", RealVector.fromList (List.map #bid (#quotes d)))
              ])
              |> V3.sort [("ts", V3.Asc)]
              |> V3.collect
          in
            (tDf, qDf)
          end,
        kernel = fn (tDf, qDf) =>
          let
            val out =
              V3.lazy tDf
              |> V3.asofJoin {
                   right = V3.lazy qDf,
                   by = ["sym"],
                   leftOn = "ts",
                   rightOn = "ts",
                   direction = V3.Backward,
                   tolerance = SOME (V3Expr.LReal 15.0),
                   suffix = "_q"
                 }
              |> V3.collect
          in
            BenchHarness.assertEq ("V3/B9", V3.nrows out, nT)
          end
      }
    end

  (* ---- B10: Streaming IVM (full recompute baseline) ---- *)

  fun runB10 (cfg : BenchHarness.config) : unit =
    let
      val nOrd = #scale cfg
      val nCust = Int.max (100, nOrd div 10)
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b10Data (nOrd, nCust, 100, 20)
            val custs =
              V3.lazy (V3.fromColumns [
                V3Col.fromIntVec ("cid", Vector.fromList (List.map #cid (#custs d))),
                V3Col.fromIntVec ("seg", Vector.fromList (List.map #seg (#custs d))),
                V3Col.fromBoolVec ("active", Vector.fromList (List.map #active (#custs d)))
              ])
              |> V3.filter (E.eq (E.col "active", E.bool true))
              |> V3.collect
            val ords = V3.fromColumns [
              V3Col.fromIntVec ("oid", Vector.fromList (List.map #oid (#orders d))),
              V3Col.fromIntVec ("cid", Vector.fromList (List.map #cid (#orders d))),
              V3Col.fromRealVec ("amt", RealVector.fromList (List.map #amt (#orders d)))
            ]
          in
            (custs, ords, #batches d)
          end,
        kernel = fn (custs, ords0, batches) =>
          let
            fun evalView curOrds =
              V3.lazy curOrds
              |> V3.join {right = V3.lazy custs, on = ["cid"], how = V3.Inner}
              |> V3.groupBy ["seg"] [A.count "cnt", A.sum ("tot", E.col "amt")]
              |> V3.collect
            fun step (batch, (curOrds, _)) =
              let
                val delIds = List.mapPartial (fn d => if #sign d < 0 then SOME (V3Expr.LInt (#oid (#order d))) else NONE) batch
                val insOrds = List.mapPartial (fn d => if #sign d > 0 then SOME (#order d) else NONE) batch
                val cur1 =
                  if List.null delIds then curOrds
                  else V3.filterDf (E.notE (E.isIn (E.col "oid", delIds))) curOrds
                val cur2 =
                  if List.null insOrds then cur1
                  else
                    let
                      val insDf = V3.fromColumns [
                        V3Col.fromIntVec ("oid", Vector.fromList (List.map #oid insOrds)),
                        V3Col.fromIntVec ("cid", Vector.fromList (List.map #cid insOrds)),
                        V3Col.fromRealVec ("amt", RealVector.fromList (List.map #amt insOrds))
                      ]
                    in
                      V3.unionAllDf insDf cur1
                    end
              in
                (cur2, evalView cur2)
              end
            val (_, lastView) = List.foldl step (ords0, evalView ords0) batches
            val nG = V3.nrows lastView
            fun sumCnt i acc =
              if i >= nG then acc
              else case V3.cell (lastView, i, "cnt") of V3Col.SInt c => sumCnt (i + 1) (acc + c) | _ => sumCnt (i + 1) acc
          in
            sumCnt 0 0
          end
      }
    end

  (* ---- B11: Persistent OLTP update burst ---- *)

  fun runB11 (cfg : BenchHarness.config) : unit =
    let
      val nInit = #scale cfg
      fun mkSingle (r : BenchData.b11_row) : V3.df =
        V3.fromColumns [
          V3Col.fromIntVec ("id", Vector.fromList [#id r]),
          V3Col.fromIntVec ("grp", Vector.fromList [#grp r]),
          V3Col.fromRealVec ("score", RealVector.fromList [#score r])
        ]
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b11Data (nInit, 5000)
            val rows = #init d
            val df0 = V3.fromColumns [
              V3Col.fromIntVec ("id", Vector.fromList (List.map #id rows)),
              V3Col.fromIntVec ("grp", Vector.fromList (List.map #grp rows)),
              V3Col.fromRealVec ("score", RealVector.fromList (List.map #score rows))
            ]
          in
            (df0, #ops d)
          end,
        kernel = fn (df0, ops) =>
          let
            fun step (op1, (idx, df, snaps)) =
              let
                val df' =
                  case op1 of
                    BenchData.OpInsert r =>
                      V3.unionAllDf (mkSingle r) df
                  | BenchData.OpUpsert r =>
                      V3.unionAllDf (mkSingle r) (V3.filterDf (E.neq (E.col "id", E.int (#id r))) df)
                  | BenchData.OpDelete id =>
                      V3.filterDf (E.neq (E.col "id", E.int id)) df
                val snaps' = if idx mod 500 = 0 then df' :: snaps else snaps
              in
                (idx + 1, df', snaps')
              end
            val (_, dfF, snaps) = List.foldl step (0, df0, [df0]) ops
          in
            BenchHarness.assertEq ("V3/B11", V3.nrows dfF + List.length snaps, nInit + 1000 + 11)
          end
      }
    end

  fun main () : unit =
    let
      val cfg = BenchHarness.parseArgs ()
    in
      case #bench cfg of
        "B1_list" => runB1List cfg
      | "B1_csv" => runB1Csv cfg
      | "B2" => runB2 cfg
      | "B3" => runB3 cfg
      | "B4" => runB4 cfg
      | "B5_2way" => runB5TwoWay cfg
      | "B5_q5" => runB5Q5 cfg
      | "B6_low" => runB6 false cfg
      | "B6_high" => runB6 true cfg
      | "B7" => runB7 cfg
      | "B8" => runB8 cfg
      | "B9" => runB9 cfg
      | "B10" => runB10 cfg
      | "B11" => runB11 cfg
      | b => raise Fail ("BenchV3: unknown bench: " ^ b)
    end
end

val () = BenchV3.main ()
