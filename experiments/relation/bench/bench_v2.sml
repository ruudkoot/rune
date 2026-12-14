(* Benchmark driver for V2 (Extensible Typed-Column Witnesses) covering B1-B12.
   Pure 7-bit ASCII SML '97, zero _prim, no top-level open. *)
structure BenchV2 =
struct
  structure Col = V2.Col
  structure Expr = V2.Expr
  structure Agg = V2.Agg
  structure Order = V2.Order
  structure Win = V2.Win

  (* ---- B1: Bulk ingest (list and CSV) ---- *)

  fun buildB1FromList (rows : BenchData.b1_row list) : V2.t =
    let
      val cId = Col.int "id"
      val cGrp = Col.int "grp"
      val cCat = Col.string "cat"
      val cScore = Col.real "score"
      val cAct = Col.bool "active"
      val cTag = Col.string "tag"
      val ids = List.map #id rows
      val grps = List.map #grp rows
      val cats = List.map #cat rows
      val scores = List.map #score rows
      val acts = List.map #active rows
      val tags = List.map #tag rows
    in
      V2.fromColumnsWithKey (
        [Col.fromList cId ids, Col.fromList cGrp grps, Col.fromList cCat cats,
         Col.fromList cScore scores, Col.fromList cAct acts, Col.fromList cTag tags],
        [Col.any cId]
      )
    end

  fun runB1List (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () => BenchData.b1Rows n,
        kernel = fn rows =>
          let val rel = buildB1FromList rows
          in BenchHarness.assertEq ("V2/B1_list", V2.nrows rel, n) end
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
          let val rel = V2.fromCsvString Csv.defaultConfig csv
          in BenchHarness.assertEq ("V2/B1_csv", V2.nrows rel, n) end
      }
    end

  (* ---- B2: Narrow scan + filter + derived column (12-col wide, 10% sel) ---- *)

  fun buildB2Rel (rows : BenchData.b2_row list) : V2.t =
    let
      val cId = Col.int "id"
      val cK1 = Col.int "k1"
      val cK2 = Col.int "k2"
      val cGrp = Col.int "grp"
      val cC1 = Col.real "c1"
      val cC2 = Col.real "c2"
      val cC3 = Col.real "c3"
      val cC4 = Col.real "c4"
      val cS1 = Col.string "s1"
      val cS2 = Col.string "s2"
      val cS3 = Col.string "s3"
      val cFl = Col.bool "flag"
    in
      V2.fromColumnsWithKey (
        [Col.fromList cId (List.map #id rows),
         Col.fromList cK1 (List.map #k1 rows),
         Col.fromList cK2 (List.map #k2 rows),
         Col.fromList cGrp (List.map #grp rows),
         Col.fromList cC1 (List.map #c1 rows),
         Col.fromList cC2 (List.map #c2 rows),
         Col.fromList cC3 (List.map #c3 rows),
         Col.fromList cC4 (List.map #c4 rows),
         Col.fromList cS1 (List.map #s1 rows),
         Col.fromList cS2 (List.map #s2 rows),
         Col.fromList cS3 (List.map #s3 rows),
         Col.fromList cFl (List.map #flag rows)],
        [Col.any cId]
      )
    end

  fun runB2 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val cId = Col.int "id"
      val cK1 = Col.int "k1"
      val cGrp = Col.int "grp"
      val cC1 = Col.real "c1"
      val cC2 = Col.real "c2"
      val cBonus = Col.real "bonus"
      val pred = Expr.eq (Expr.modInt (Expr.col cK1, Expr.litInt 10), Expr.litInt 0)
      val bonusExpr = Expr.add (Expr.mul (Expr.col cC1, Expr.litReal 1.15),
                                Expr.mul (Expr.col cC2, Expr.litReal 0.25))
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => buildB2Rel (BenchData.b2Rows n),
        kernel = fn rel =>
          let
            val filt = V2.select pred rel
            val ext = V2.extend (cBonus, bonusExpr) filt
            val out = V2.project [Col.any cId, Col.any cGrp, Col.any cBonus] ext
          in
            BenchHarness.assertEq ("V2/B2", V2.nrows out, n div 10)
          end
      }
    end

  (* ---- B3: Keyed point lookup + Index ablation ---- *)

  fun buildB3Rel (rows : BenchData.b3_row list) : V2.t =
    let
      val cId = Col.int "id"
      val cGrp = Col.int "grp"
      val cCat = Col.string "cat"
      val cScore = Col.real "score"
    in
      V2.fromColumnsWithKey (
        [Col.fromList cId (List.map #id rows),
         Col.fromList cGrp (List.map #grp rows),
         Col.fromList cCat (List.map #cat rows),
         Col.fromList cScore (List.map #score rows)],
        [Col.any cId]
      )
    end

  fun runB3 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val kProbes = #k cfg
      val cId = Col.int "id"
      val cGrp = Col.int "grp"
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b3Data (n, kProbes)
          in (buildB3Rel (#rows d), #pKeys d, #sKeys d) end,
        kernel = fn (rel, pKeys, sKeys) =>
          let
            val pHits = List.foldl (fn (k, acc) =>
              case V2.lookupOne [V2.bind (cId, k)] rel of SOME _ => acc + 1 | NONE => acc) 0 pKeys
            val sHits = List.foldl (fn (k, acc) =>
              acc + V2.nrows (V2.lookup [V2.bind (cGrp, k)] rel)) 0 sKeys
          in
            pHits + sHits
          end
      }
    end

  fun runB3Ablation (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val kProbes = #k cfg
      val cId = Col.int "id"
    in
      BenchHarness.runSplit {
        cfg = cfg,
        prepare = fn () => BenchData.b3Data (n, kProbes),
        step1 = fn d =>
          let val rel = buildB3Rel (#rows d)
          in (rel, V2.nrows rel) end,
        step2 = fn (d, rel) =>
          let
            val pHits = List.foldl (fn (k, acc) =>
              case V2.lookupOne [V2.bind (cId, k)] rel of SOME _ => acc + 1 | NONE => acc) 0 (#pKeys d)
          in
            BenchHarness.assertEq ("V2/B3_ablation", pHits, kProbes)
          end
      }
    end

  (* ---- B4: Ordered rangeLookup ---- *)

  fun runB4 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val cId = Col.int "id"
      val cVal = Col.int "valKey"
      val cScore = Col.real "score"
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b4Data (n, 1000)
            val rows = #rows d
            val rel = V2.fromColumnsWithKey (
              [Col.fromList cId (List.map #id rows),
               Col.fromList cVal (List.map #valKey rows),
               Col.fromList cScore (List.map #score rows)],
              [Col.any cId]
            )
          in
            (rel, #queries d)
          end,
        kernel = fn (rel, qs) =>
          let
            val total = List.foldl (fn ((lo, hi), acc) =>
              acc + V2.nrows (V2.rangeLookup {
                col = Col.any cVal,
                lo = SOME (V2.bind (cVal, lo)),
                hi = SOME (V2.bind (cVal, hi)),
                inclusiveLo = true,
                inclusiveHi = true
              } rel)) 0 qs
          in
            BenchHarness.assertEq ("V2/B4", total, 50000)
          end
      }
    end

  (* ---- B5: PK-FK 2-way equijoin + 6-way TPC-H Q5 ---- *)

  fun runB5TwoWay (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val nDims = Int.max (100, n div 10)
      val cFid = Col.int "fid"
      val cDid = Col.int "did"
      val cAmt = Col.real "amt"
      val cReg = Col.int "region"
      val cWt = Col.real "weight"
      val cTot = Col.real "tot"
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b5TwoWay (n, nDims)
            val facts = V2.fromColumnsWithKey (
              [Col.fromList cFid (List.map #fid (#facts d)),
               Col.fromList cDid (List.map #did (#facts d)),
               Col.fromList cAmt (List.map #amt (#facts d))],
              [Col.any cFid]
            )
            val dims = V2.fromColumnsWithKey (
              [Col.fromList cDid (List.map #did (#dims d)),
               Col.fromList cReg (List.map #region (#dims d)),
               Col.fromList cWt (List.map #weight (#dims d))],
              [Col.any cDid]
            )
          in
            (facts, dims)
          end,
        kernel = fn (facts, dims) =>
          let
            val j = V2.equijoin [("did", "did")] (facts, dims)
            val out = V2.extend (cTot, Expr.mul (Expr.col cAmt, Expr.col cWt)) j
          in
            BenchHarness.assertEq ("V2/B5_2way", V2.nrows out, n)
          end
      }
    end

  fun runB5Q5 (cfg : BenchHarness.config) : unit =
    let
      val sc = #scale cfg
      val cRk = Col.int "r_regionkey"
      val cRn = Col.string "r_name"
      val cNk = Col.int "n_nationkey"
      val cNn = Col.string "n_name"
      val cNrk = Col.int "n_regionkey"
      val cSk = Col.int "s_suppkey"
      val cSnk = Col.int "s_nationkey"
      val cCk = Col.int "c_custkey"
      val cCnk = Col.int "c_nationkey"
      val cOk = Col.int "o_orderkey"
      val cOck = Col.int "o_custkey"
      val cOd = Col.date "o_orderdate"
      val cLok = Col.int "l_orderkey"
      val cLsk = Col.int "l_suppkey"
      val cLln = Col.int "l_linenumber"
      val cLep = Col.real "l_extendedprice"
      val cLds = Col.real "l_discount"
      val cRev = Col.real "rev"
      val cTotRev = Col.real "revenue"
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b5Q5Data sc
            val regs = V2.fromColumns [Col.fromList cRk (List.map #r_regionkey (#regions d)), Col.fromList cRn (List.map #r_name (#regions d))]
            val nats = V2.fromColumns [Col.fromList cNk (List.map #n_nationkey (#nations d)), Col.fromList cNn (List.map #n_name (#nations d)), Col.fromList cNrk (List.map #n_regionkey (#nations d))]
            val sups = V2.fromColumns [Col.fromList cSk (List.map #s_suppkey (#suppliers d)), Col.fromList cSnk (List.map #s_nationkey (#suppliers d))]
            val custs = V2.fromColumns [Col.fromList cCk (List.map #c_custkey (#customers d)), Col.fromList cCnk (List.map #c_nationkey (#customers d))]
            val ords = V2.fromColumns [Col.fromList cOk (List.map #o_orderkey (#orders d)), Col.fromList cOck (List.map #o_custkey (#orders d)), Col.fromList cOd (List.map #o_orderdate (#orders d))]
            val lines = V2.fromColumns [Col.fromList cLok (List.map #l_orderkey (#lineitems d)), Col.fromList cLsk (List.map #l_suppkey (#lineitems d)), Col.fromList cLln (List.map #l_linenumber (#lineitems d)), Col.fromList cLep (List.map #l_extendedprice (#lineitems d)), Col.fromList cLds (List.map #l_discount (#lineitems d))]
          in
            (d, regs, nats, sups, custs, ords, lines)
          end,
        kernel = fn (d, regs, nats, sups, custs, ords, lines) =>
          let
            val asia = V2.select (Expr.eq (Expr.col cRn, Expr.litStr (#targetRegion d))) regs
            val asiaNats = V2.project [Col.any cNk, Col.any cNn]
                             (V2.equijoin [("n_regionkey", "r_regionkey")] (nats, asia))
            val asiaSups = V2.equijoin [("s_nationkey", "n_nationkey")] (sups, asiaNats)
            val ordsFilt = V2.select (Expr.andb (
              Expr.ge (Expr.col cOd, Expr.litDate (#startDate d)),
              Expr.lt (Expr.col cOd, Expr.litDate (#endDate d)))) ords
            val custOrds = V2.equijoin [("o_custkey", "c_custkey")] (ordsFilt, custs)
            val coLines = V2.equijoin [("l_orderkey", "o_orderkey")] (lines, custOrds)
            val joined = V2.equijoin [("l_suppkey", "s_suppkey"), ("c_nationkey", "s_nationkey")] (coLines, asiaSups)
            val ext = V2.extend (cRev, Expr.mul (Expr.col cLep, Expr.sub (Expr.litReal 1.0, Expr.col cLds))) joined
            val grped = V2.groupBy [Col.any cNn] [Agg.sum (cTotRev, cRev)] ext
            val ord = V2.orderBy [Order.desc (Col.any cTotRev)] grped
          in
            V2.orderedSize ord
          end
      }
    end

  (* ---- B6: High/low cardinality groupBy + 4 aggs ---- *)

  fun runB6 (highCard : bool) (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val cId = Col.int "id"
      val cGrp = Col.int "grp"
      val cX = Col.real "x"
      val cCnt = Col.int "cnt"
      val cSum = Col.real "s"
      val cMean = Col.real "m"
      val cStd = Col.real "sd"
      val expGrps = if highCard then 10000 else 20
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val rows = BenchData.b6Rows n
          in
            V2.fromColumnsWithKey (
              [Col.fromList cId (List.map #id rows),
               Col.fromList cGrp (List.map (if highCard then #grpHigh else #grpLow) rows),
               Col.fromList cX (List.map #x rows)],
              [Col.any cId]
            )
          end,
        kernel = fn rel =>
          let
            val grped = V2.groupBy [Col.any cGrp] [
              Agg.count cCnt, Agg.sum (cSum, cX), Agg.mean (cMean, cX), Agg.std (cStd, cX)
            ] rel
            val cntVec = Option.valOf (Col.getIntVector (V2.colData (grped, "cnt")))
            val totCnt = Vector.foldl (op +) 0 cntVec
          in
            BenchHarness.assertEq ("V2/B6", V2.nrows grped + totCnt, expGrps + n)
          end
      }
    end

  (* ---- B7: Cyclic triangle join ---- *)

  fun runB7 (cfg : BenchHarness.config) : unit =
    let
      val nE = #scale cfg
      val cX = Col.int "x"
      val cY = Col.int "y"
      val cZ = Col.int "z"
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val edges = BenchData.b7Edges nE
          in
            V2.fromColumns [Col.fromList cX (List.map #src edges), Col.fromList cY (List.map #dst edges)]
          end,
        kernel = fn eXY =>
          let
            val eYZ = V2.rename [("x", "y"), ("y", "z")] eXY
            val eZX = V2.rename [("x", "z"), ("y", "x")] eXY
            val twoPaths = V2.equijoin [("y", "y")] (eXY, eYZ)
            val tris = V2.equijoin [("z", "z"), ("x", "x")] (twoPaths, eZX)
          in
            V2.nrows tris
          end
      }
    end

  (* ---- B8: Partitioned window ---- *)

  fun runB8 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val cId = Col.int "id"
      val cSym = Col.int "sym"
      val cTs = Col.int "ts"
      val cPx = Col.real "px"
      val cLag = Col.real "prevPx"
      val cMean = Col.real "sma20"
      val cStd = Col.real "sd20"
      val cRank = Col.int "rnk"
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val rows = BenchData.b8Rows n
          in
            V2.fromColumnsWithKey (
              [Col.fromList cId (List.map #id rows),
               Col.fromList cSym (List.map #sym rows),
               Col.fromList cTs (List.map #ts rows),
               Col.fromList cPx (List.map #px rows)],
              [Col.any cId]
            )
          end,
        kernel = fn rel =>
          let
            val out = V2.window {
              partitionBy = [Col.any cSym],
              orderBy = [Order.asc (Col.any cTs)],
              funcs = [
                Win.lag {out = cLag, src = cPx, offset = 1, default = NONE},
                Win.rolling {out = cMean, src = cPx, windowSize = 20, minPeriods = 1, aggOp = Win.RollMean},
                Win.rolling {out = cStd, src = cPx, windowSize = 20, minPeriods = 2, aggOp = Win.RollStd},
                Win.rank cRank
              ]
            } rel
          in
            BenchHarness.assertEq ("V2/B8", V2.orderedSize out, n)
          end
      }
    end

  (* ---- B9: Financial asofJoin ---- *)

  fun runB9 (cfg : BenchHarness.config) : unit =
    let
      val nT = #scale cfg
      val nQ = nT * 2
      val cTid = Col.int "tid"
      val cQid = Col.int "qid"
      val cSym = Col.int "sym"
      val cTs = Col.real "ts"
      val cQty = Col.real "qty"
      val cBid = Col.real "bid"
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b9Data (nT, nQ)
            val tRel = V2.fromColumns [
              Col.fromList cTid (List.map #tid (#trades d)),
              Col.fromList cSym (List.map #sym (#trades d)),
              Col.fromList cTs (List.map #ts (#trades d)),
              Col.fromList cQty (List.map #qty (#trades d))
            ]
            val qRel = V2.fromColumns [
              Col.fromList cQid (List.map #qid (#quotes d)),
              Col.fromList cSym (List.map #sym (#quotes d)),
              Col.fromList cTs (List.map #ts (#quotes d)),
              Col.fromList cBid (List.map #bid (#quotes d))
            ]
          in
            (V2.orderBy [Order.asc (Col.any cTs)] tRel,
             V2.orderBy [Order.asc (Col.any cTs)] qRel)
          end,
        kernel = fn (tOrd, qOrd) =>
          let
            val out = V2.asofJoin {
              by = [Col.any cSym],
              leftOn = cTs, rightOn = cTs,
              direction = V2.Backward,
              tolerance = SOME (fn (t1, t2) => Real.abs (t1 - t2) <= 15.0)
            } (tOrd, qOrd)
          in
            BenchHarness.assertEq ("V2/B9", V2.orderedSize out, nT)
          end
      }
    end

  (* ---- B10: Streaming IVM ---- *)

  fun runB10 (cfg : BenchHarness.config) : unit =
    let
      val nOrd = #scale cfg
      val nCust = Int.max (100, nOrd div 10)
      val cCid = Col.int "cid"
      val cSeg = Col.int "seg"
      val cAct = Col.bool "active"
      val cOid = Col.int "oid"
      val cAmt = Col.real "amt"
      val cCnt = Col.int "cnt"
      val cTot = Col.real "tot"
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b10Data (nOrd, nCust, 100, 20)
            val custs = V2.select (Expr.eq (Expr.col cAct, Expr.litBool true))
              (V2.fromColumnsWithKey (
                [Col.fromList cCid (List.map #cid (#custs d)),
                 Col.fromList cSeg (List.map #seg (#custs d)),
                 Col.fromList cAct (List.map #active (#custs d))],
                [Col.any cCid]
              ))
            val ords = V2.fromColumnsWithKey (
              [Col.fromList cOid (List.map #oid (#orders d)),
               Col.fromList cCid (List.map #cid (#orders d)),
               Col.fromList cAmt (List.map #amt (#orders d))],
              [Col.any cOid]
            )
          in
            (custs, ords, #batches d)
          end,
        kernel = fn (custs, ords0, batches) =>
          let
            fun evalView curOrds =
              V2.groupBy [Col.any cSeg] [Agg.count cCnt, Agg.sum (cTot, cAmt)]
                (V2.equijoin [("cid", "cid")] (curOrds, custs))
            fun step (batch, (curOrds, _)) =
              let
                val delIds = List.mapPartial (fn d => if #sign d < 0 then SOME (#oid (#order d)) else NONE) batch
                val insOrds = List.mapPartial (fn d => if #sign d > 0 then SOME (#order d) else NONE) batch
                val cur1 =
                  if List.null delIds then curOrds
                  else V2.delete (Expr.isIn (Expr.col cOid, delIds)) curOrds
                val cur2 =
                  if List.null insOrds then cur1
                  else
                    let
                      val insRel = V2.fromColumnsWithKey (
                        [Col.fromList cOid (List.map #oid insOrds),
                         Col.fromList cCid (List.map #cid insOrds),
                         Col.fromList cAmt (List.map #amt insOrds)],
                        [Col.any cOid]
                      )
                    in
                      V2.upsert (cur1, insRel)
                    end
              in
                (cur2, evalView cur2)
              end
            val (_, lastView) = List.foldl step (ords0, evalView ords0) batches
            val cntVec = Option.valOf (Col.getIntVector (V2.colData (lastView, "cnt")))
          in
            Vector.foldl (op +) 0 cntVec
          end
      }
    end

  (* ---- B11: Persistent OLTP update burst ---- *)

  fun runB11 (cfg : BenchHarness.config) : unit =
    let
      val nInit = #scale cfg
      val cId = Col.int "id"
      val cGrp = Col.int "grp"
      val cScore = Col.real "score"
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b11Data (nInit, 5000)
            val rows = #init d
            val rel0 = V2.fromColumnsWithKey (
              [Col.fromList cId (List.map #id rows),
               Col.fromList cGrp (List.map #grp rows),
               Col.fromList cScore (List.map #score rows)],
              [Col.any cId]
            )
          in
            (rel0, #ops d)
          end,
        kernel = fn (rel0, ops) =>
          let
            fun step (op1, (idx, rel, snaps)) =
              let
                val rel' =
                  case op1 of
                    BenchData.OpInsert r =>
                      V2.insertRow [V2.bind (cId, #id r), V2.bind (cGrp, #grp r), V2.bind (cScore, #score r)] rel
                  | BenchData.OpUpsert r =>
                      V2.upsertRow [V2.bind (cId, #id r), V2.bind (cGrp, #grp r), V2.bind (cScore, #score r)] rel
                  | BenchData.OpDelete id =>
                      V2.deleteByKey [V2.bind (cId, id)] rel
                val snaps' = if idx mod 500 = 0 then rel' :: snaps else snaps
              in
                (idx + 1, rel', snaps')
              end
            val (_, relF, snaps) = List.foldl step (0, rel0, [rel0]) ops
          in
            BenchHarness.assertEq ("V2/B11", V2.nrows relF + List.length snaps, nInit + 1000 + 11)
          end
      }
    end

  (* ---- B12: Standard pipeline for compile-time & -O0/-O2 ratio ---- *)

  fun runB12 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val cGrp = Col.int "grp"
      val cScore = Col.real "score"
      val cAct = Col.bool "active"
      val cCnt = Col.int "cnt"
      val cTot = Col.real "tot"
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => BenchData.b1Rows n,
        kernel = fn rows =>
          let
            val rel = buildB1FromList rows
            val filt = V2.select (Expr.andb (Expr.col cAct, Expr.gt (Expr.col cScore, Expr.litReal 50.0))) rel
            val grped = V2.groupBy [Col.any cGrp] [Agg.count cCnt, Agg.sum (cTot, cScore)] filt
            val ord = V2.orderBy [Order.desc (Col.any cTot)] grped
          in
            V2.orderedSize ord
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
      | "B3_ablation" => runB3Ablation cfg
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
      | "B12" => runB12 cfg
      | b => raise Fail ("BenchV2: unknown bench: " ^ b)
    end
end

val () = BenchV2.main ()
