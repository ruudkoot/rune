(* Benchmark driver for V8 (Pure SML '97 Two-Tier Columnar + Lazy Optimizer + WCOJ/IVM/OLTP)
   covering B1-B12. Pure 7-bit ASCII SML '97, zero _prim, no top-level open. *)
structure BenchV8 =
struct
  infix 0 |>
  fun x |> f = V8.pipe (x, f)

  structure Col = V8.Col
  structure Expr = V8.Expr
  structure Agg = V8.Agg
  structure Order = V8.Order
  structure Win = V8.Win
  structure Oltp = V8.Oltp
  structure Ivm = V8.Ivm

  (* ---- B1: Bulk ingest (list and CSV) ---- *)

  fun buildB1FromList (rows : BenchData.b1_row list) : V8.t =
    let
      val cId = Col.int "id"
      val cGrp = Col.int "grp"
      val cCat = Col.string "cat"
      val cScore = Col.real "score"
      val cAct = Col.bool "active"
      val cTag = Col.string "tag"
    in
      V8.fromColumnsWithKey [Col.any cId] [
        Col.fromList cId (List.map #id rows),
        Col.fromList cGrp (List.map #grp rows),
        Col.fromList cCat (List.map #cat rows),
        Col.fromList cScore (List.map #score rows),
        Col.fromList cAct (List.map #active rows),
        Col.fromList cTag (List.map #tag rows)
      ]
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
          in BenchHarness.assertEq ("V8/B1_list", V8.nrows rel, n) end
      }
    end

  fun runB1Csv (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val cId = Col.int "id"
      val cGrp = Col.int "grp"
      val cCat = Col.string "cat"
      val cScore = Col.real "score"
      val cAct = Col.bool "active"
      val cTag = Col.string "tag"
      val schema = [
        Col.any cId, Col.any cGrp, Col.any cCat,
        Col.any cScore, Col.any cAct, Col.any cTag
      ]
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () => BenchData.b1CsvString n,
        kernel = fn csv =>
          let
            val rel = V8.fromCsvString {schema = schema, hasHeader = true, delim = #","} csv
          in
            BenchHarness.assertEq ("V8/B1_csv", V8.nrows rel, n)
          end
      }
    end

  (* ---- B2: Narrow scan + filter + derived column (12-col wide, 10% sel) ---- *)

  fun buildB2Rel (rows : BenchData.b2_row list) : V8.t =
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
      V8.fromColumnsWithKey [Col.any cId] [
        Col.fromList cId (List.map #id rows),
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
        Col.fromList cFl (List.map #flag rows)
      ]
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
            val out =
              V8.pipe (rel, V8.select pred)
              |> (fn r => V8.extend (cBonus, bonusExpr) r)
              |> (fn r => V8.project [Col.any cId, Col.any cGrp, Col.any cBonus] r)
          in
            BenchHarness.assertEq ("V8/B2", V8.nrows out, n div 10)
          end
      }
    end

  (* ---- B3: Keyed point lookup + Index ablation ---- *)

  fun buildB3Rel (rows : BenchData.b3_row list) : V8.t =
    let
      val cId = Col.int "id"
      val cGrp = Col.int "grp"
      val cCat = Col.string "cat"
      val cScore = Col.real "score"
    in
      V8.fromColumnsWithKey [Col.any cId] [
        Col.fromList cId (List.map #id rows),
        Col.fromList cGrp (List.map #grp rows),
        Col.fromList cCat (List.map #cat rows),
        Col.fromList cScore (List.map #score rows)
      ]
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
              acc + V8.nrows (V8.lookup (cId, k) rel)) 0 pKeys
            val sHits = List.foldl (fn (k, acc) =>
              acc + V8.nrows (V8.lookup (cGrp, k) rel)) 0 sKeys
          in
            pHits + sHits
          end
      }
    end

  fun runB3Ablation (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val kProbes = #k cfg
      val pol = #policy cfg
      val cId = Col.int "id"
    in
      BenchHarness.runSplit {
        cfg = cfg,
        prepare = fn () => BenchData.b3Data (n, kProbes),
        step1 = fn d =>
          let
            val base = buildB3Rel (#rows d)
            val rel =
              case pol of
                "hash" => V8.buildHashIndex [Col.any cId] base
              | "avl" => V8.buildOrderedIndex cId base
              | _ => base
          in
            (rel, V8.nrows rel)
          end,
        step2 = fn (d, rel) =>
          let
            val pHits =
              case pol of
                "avl" =>
                  List.foldl (fn (k, acc) =>
                    acc + V8.nrows (V8.rangeLookup (cId, SOME k, SOME k, {inclusiveLo = true, inclusiveHi = true}) rel))
                    0 (#pKeys d)
              | _ =>
                  List.foldl (fn (k, acc) =>
                    acc + V8.nrows (V8.lookup (cId, k) rel)) 0 (#pKeys d)
          in
            BenchHarness.assertEq ("V8/B3_ablation", pHits, kProbes)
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
            val rel = V8.fromColumnsWithKey [Col.any cId] [
              Col.fromList cId (List.map #id rows),
              Col.fromList cVal (List.map #valKey rows),
              Col.fromList cScore (List.map #score rows)
            ]
          in
            (rel, #queries d)
          end,
        kernel = fn (rel, qs) =>
          let
            val total = List.foldl (fn ((lo, hi), acc) =>
              acc + V8.nrows (V8.rangeLookup (cVal, SOME lo, SOME hi, {inclusiveLo = true, inclusiveHi = true}) rel)) 0 qs
          in
            BenchHarness.assertEq ("V8/B4", total, 50000)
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
            val facts = V8.fromColumnsWithKey [Col.any cFid] [
              Col.fromList cFid (List.map #fid (#facts d)),
              Col.fromList cDid (List.map #did (#facts d)),
              Col.fromList cAmt (List.map #amt (#facts d))
            ]
            val dims = V8.fromColumnsWithKey [Col.any cDid] [
              Col.fromList cDid (List.map #did (#dims d)),
              Col.fromList cReg (List.map #region (#dims d)),
              Col.fromList cWt (List.map #weight (#dims d))
            ]
          in
            (facts, dims)
          end,
        kernel = fn (facts, dims) =>
          let
            val j = V8.equijoin [Col.any cDid] (facts, dims)
            val out = V8.extend (cTot, Expr.mul (Expr.col cAmt, Expr.col cWt)) j
          in
            BenchHarness.assertEq ("V8/B5_2way", V8.nrows out, n)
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
            val regs = V8.fromColumns [Col.fromList cRk (List.map #r_regionkey (#regions d)), Col.fromList cRn (List.map #r_name (#regions d))]
            val nats = V8.fromColumns [Col.fromList cNk (List.map #n_nationkey (#nations d)), Col.fromList cNn (List.map #n_name (#nations d)), Col.fromList cNrk (List.map #n_regionkey (#nations d))]
            val sups = V8.fromColumns [Col.fromList cSk (List.map #s_suppkey (#suppliers d)), Col.fromList cSnk (List.map #s_nationkey (#suppliers d))]
            val custs = V8.fromColumns [Col.fromList cCk (List.map #c_custkey (#customers d)), Col.fromList cCnk (List.map #c_nationkey (#customers d))]
            val ords = V8.fromColumns [Col.fromList cOk (List.map #o_orderkey (#orders d)), Col.fromList cOck (List.map #o_custkey (#orders d)), Col.fromList cOd (List.map #o_orderdate (#orders d))]
            val lines = V8.fromColumns [Col.fromList cLok (List.map #l_orderkey (#lineitems d)), Col.fromList cLsk (List.map #l_suppkey (#lineitems d)), Col.fromList cLln (List.map #l_linenumber (#lineitems d)), Col.fromList cLep (List.map #l_extendedprice (#lineitems d)), Col.fromList cLds (List.map #l_discount (#lineitems d))]
          in
            (d, regs, nats, sups, custs, ords, lines)
          end,
        kernel = fn (d, regs, nats, sups, custs, ords, lines) =>
          let
            val asia = V8.select (Expr.eq (Expr.col cRn, Expr.litStr (#targetRegion d))) regs
            val asiaNats = V8.project [Col.any cNk, Col.any cNn]
                             (V8.equijoinOn [("n_regionkey", "r_regionkey")] (nats, asia))
            val asiaSups = V8.equijoinOn [("s_nationkey", "n_nationkey")] (sups, asiaNats)
            val ordsFilt = V8.select (Expr.andb (
              Expr.ge (Expr.col cOd, Expr.litDate (#startDate d)),
              Expr.lt (Expr.col cOd, Expr.litDate (#endDate d)))) ords
            val custOrds = V8.equijoinOn [("o_custkey", "c_custkey")] (ordsFilt, custs)
            val coLines = V8.equijoinOn [("l_orderkey", "o_orderkey")] (lines, custOrds)
            val joined = V8.equijoinOn [("l_suppkey", "s_suppkey"), ("c_nationkey", "s_nationkey")] (coLines, asiaSups)
            val ext = V8.extend (cRev, Expr.mul (Expr.col cLep, Expr.sub (Expr.litReal 1.0, Expr.col cLds))) joined
            val grped = V8.groupBy [Col.any cNn] [Agg.sum (cTotRev, cRev)] ext
            val ord = V8.orderBy [Order.desc cTotRev] grped
          in
            V8.orderedNrows ord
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
      val expGrps = if highCard then Int.min (n, 10000) else Int.min (n, 20)
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val rows = BenchData.b6Rows n
          in
            V8.fromColumnsWithKey [Col.any cId] [
              Col.fromList cId (List.map #id rows),
              Col.fromList cGrp (List.map (if highCard then #grpHigh else #grpLow) rows),
              Col.fromList cX (List.map #x rows)
            ]
          end,
        kernel = fn rel =>
          let
            val grped = V8.groupBy [Col.any cGrp] [
              Agg.count cCnt, Agg.sum (cSum, cX), Agg.mean (cMean, cX), Agg.std (cStd, cX)
            ] rel
            val cntVec = V8.getCol cCnt grped
            val totCnt = Vector.foldl (op +) 0 cntVec
          in
            BenchHarness.assertEq ("V8/B6", V8.nrows grped + totCnt, expGrps + n)
          end
      }
    end

  (* ---- B7: Cyclic triangle join via V8.wcojRel (unboxed IntTrie LFTJ) ---- *)

  fun runB7 (cfg : BenchHarness.config) : unit =
    let
      val nE = #scale cfg
      val cSrc = Col.int "src"
      val cDst = Col.int "dst"
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val edges = BenchData.b7Edges nE
          in
            V8.fromColumns [
              Col.fromList cSrc (List.map #src edges),
              Col.fromList cDst (List.map #dst edges)
            ]
          end,
        kernel = fn eXY =>
          let
            val tris = V8.wcojRel {
              atoms = [(["x", "y"], eXY), (["y", "z"], eXY), (["z", "x"], eXY)],
              varOrder = ["x", "y", "z"]
            }
          in
            V8.nrows tris
          end
      }
    end

  (* ---- B8: Single-pass partitioned window ---- *)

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
            V8.fromColumnsWithKey [Col.any cId] [
              Col.fromList cId (List.map #id rows),
              Col.fromList cSym (List.map #sym rows),
              Col.fromList cTs (List.map #ts rows),
              Col.fromList cPx (List.map #px rows)
            ]
          end,
        kernel = fn rel =>
          let
            val out = V8.window [Col.any cSym] [Order.asc cTs] [
              Win.lag {out = cLag, src = cPx, offset = 1, default = NONE},
              Win.rolling {out = cMean, src = cPx, windowSize = 20, minPeriods = 1, aggOp = Win.RollMean},
              Win.rolling {out = cStd, src = cPx, windowSize = 20, minPeriods = 2, aggOp = Win.RollStd},
              Win.rank cRank
            ] rel
          in
            BenchHarness.assertEq ("V8/B8", V8.orderedNrows out, n)
          end
      }
    end

  (* ---- B9: Financial asofJoin (binary search per group) ---- *)

  fun runB9 (cfg : BenchHarness.config) : unit =
    let
      val nT = #scale cfg
      val nQ = nT * 2
      val cTid = Col.int "tid"
      val cQid = Col.int "qid"
      val cSym = Col.int "sym"
      val cTs = Col.real "ts"
      val cQts = Col.real "qts"
      val cQty = Col.real "qty"
      val cBid = Col.real "bid"
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b9Data (nT, nQ)
            val tRel = V8.fromColumns [
              Col.fromList cTid (List.map #tid (#trades d)),
              Col.fromList cSym (List.map #sym (#trades d)),
              Col.fromList cTs (List.map #ts (#trades d)),
              Col.fromList cQty (List.map #qty (#trades d))
            ]
            val qRel =
              V8.fromColumns [
                Col.fromList cQid (List.map #qid (#quotes d)),
                Col.fromList cSym (List.map #sym (#quotes d)),
                Col.fromList cTs (List.map #ts (#quotes d)),
                Col.fromList cBid (List.map #bid (#quotes d))
              ]
              |> (fn r => V8.extend (cQts, Expr.col cTs) r)
          in
            (V8.orderBy [Order.asc cTs] tRel,
             V8.orderBy [Order.asc cTs] qRel)
          end,
        kernel = fn (tOrd, qOrd) =>
          let
            val out = V8.asofJoin {
              by = [Col.any cSym],
              on = cTs,
              direction = Order.backward
            } (tOrd, qOrd)
            val tolRel =
              V8.extend (cBid,
                Expr.ifThenElse (
                  Expr.andb (
                    Expr.isNotNull (Expr.col cQts),
                    Expr.le (Expr.sub (Expr.col cTs, Expr.col cQts), Expr.litReal 15.0)),
                  Expr.col cBid,
                  Expr.litNull ())) (V8.toRel out)
          in
            BenchHarness.assertEq ("V8/B9", V8.nrows tolRel, nT)
          end
      }
    end

  (* ---- B10: Streaming IVM (V8.Ivm HAMT DBSP Z-sets) ---- *)

  fun runB10 (cfg : BenchHarness.config) : unit =
    let
      val nOrd = #scale cfg
      val nCust = Int.max (100, nOrd div 10)
      val cOrd : BenchData.b10_cust OrdHash.t = OrdHash.contramap (#cid, Int.toString o #cid) OrdHash.int
      val oOrd : BenchData.b10_order OrdHash.t =
        OrdHash.contramap (fn r => (#oid r, #cid r, #amt r), fn r => Int.toString (#oid r))
          (OrdHash.triple (OrdHash.int, OrdHash.int, OrdHash.realTotal))
      type view_r = {oid : int, seg : int, amt : real}
      val vOrd : view_r OrdHash.t =
        OrdHash.contramap (fn r => (#oid r, #seg r, #amt r), fn r => Int.toString (#oid r))
          (OrdHash.triple (OrdHash.int, OrdHash.int, OrdHash.realTotal))
      val segIntOrd = OrdHash.pair (OrdHash.int, OrdHash.int)
      val segRealOrd = OrdHash.pair (OrdHash.int, OrdHash.realTotal)
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b10Data (nOrd, nCust, 100, 20)
            val custs = Ivm.select (fn c => #active c) (Ivm.fromList cOrd (#custs d))
            val ords0 = Ivm.fromList oOrd (#orders d)
          in
            (custs, ords0, #batches d)
          end,
        kernel = fn (custs, ords0, batches) =>
          let
            val emptyCustDelta = Ivm.empty cOrd
            val (jSt0, view0) = Ivm.initJoin {
              leftKey = #cid, rightKey = #cid, keyOrd = OrdHash.int,
              combine = fn (o', c) => {oid = #oid o', seg = #seg c, amt = #amt o'},
              outOrd = vOrd
            } (ords0, custs)
            val (cntSt0, cntRel0) = Ivm.initGroupSum {
              key = #seg, keyOrd = OrdHash.int,
              value = fn _ => 1,
              combine = fn (s, c) => (s, c),
              outOrd = segIntOrd
            } view0
            val (amtSt0, amtRel0) = Ivm.initGroupSumReal {
              key = #seg, keyOrd = OrdHash.int,
              value = #amt,
              combine = fn (s, x) => (s, x),
              outOrd = segRealOrd
            } view0
            fun step (batch, (jSt, cSt, aSt, cRel, aRel)) =
              let
                val dOrd = Ivm.fromWeightedList oOrd
                  (List.map (fn d : BenchData.b10_delta => (#order d, #sign d)) batch)
                val (jSt', dView) = Ivm.stepJoin (jSt, dOrd, emptyCustDelta)
                val (cSt', dCnt) = Ivm.groupSumDelta (cSt, dView)
                val (aSt', dAmt) = Ivm.groupSumRealDelta (aSt, dView)
              in
                (jSt', cSt', aSt', Ivm.add (cRel, dCnt), Ivm.add (aRel, dAmt))
              end
            val (_, _, _, finalCnt, _) = List.foldl step (jSt0, cntSt0, amtSt0, cntRel0, amtRel0) batches
          in
            List.foldl (fn (((_, c), w), acc) => acc + w * c) 0 (Ivm.toWeightedList finalCnt)
          end
      }
    end

  (* ---- B11: Persistent OLTP update burst (V8.Oltp HAMT/AVL) ---- *)

  fun runB11 (cfg : BenchHarness.config) : unit =
    let
      val nInit = #scale cfg
      val cId = Col.int "id"
      val cGrp = Col.int "grp"
      val cScore = Col.real "score"
      fun rowCells (r : BenchData.b11_row) : Col.col_data list =
        [Col.fromList cId [#id r], Col.fromList cGrp [#grp r], Col.fromList cScore [#score r]]
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b11Data (nInit, 5000)
            val rows = #init d
            val rel0 = V8.fromColumnsWithKey [Col.any cId] [
              Col.fromList cId (List.map #id rows),
              Col.fromList cGrp (List.map #grp rows),
              Col.fromList cScore (List.map #score rows)
            ]
            val tbl0 = V8.toOltp [Col.any cId] rel0
          in
            (tbl0, #ops d)
          end,
        kernel = fn (tbl0, ops) =>
          let
            fun step (op1, (idx, tbl, snaps)) =
              let
                val tbl' =
                  case op1 of
                    BenchData.OpInsert r => Oltp.insert (rowCells r) tbl
                  | BenchData.OpUpsert r => Oltp.upsert (rowCells r) tbl
                  | BenchData.OpDelete id => Oltp.deleteInt id tbl
                val snaps' = if idx mod 500 = 0 then tbl' :: snaps else snaps
              in
                (idx + 1, tbl', snaps')
              end
            val (_, tblF, snaps) = List.foldl step (0, tbl0, [tbl0]) ops
          in
            BenchHarness.assertEq ("V8/B11", Oltp.size tblF + List.length snaps, nInit + 1000 + 11)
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
            val filt = V8.select (Expr.andb (Expr.col cAct, Expr.gt (Expr.col cScore, Expr.litReal 50.0))) rel
            val grped = V8.groupBy [Col.any cGrp] [Agg.count cCnt, Agg.sum (cTot, cScore)] filt
            val ord = V8.orderBy [Order.desc cTot] grped
          in
            V8.orderedNrows ord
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
      | b => raise Fail ("BenchV8: unknown bench: " ^ b)
    end
end

val () = BenchV8.main ()
