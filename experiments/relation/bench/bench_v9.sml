(* Benchmark driver for V9 (--experimental-records, V9Hybrid: V9Rel + V9Wcoj + V9Ivm)
   covering B1-B12. Pure 7-bit ASCII SML '97, zero _prim, no top-level open. *)
fun v9BenchDateHash (d : CivilDate.t) : word = #hash OrdHash.civilDate d
order type CivilDate.t = CivilDate.compare and v9BenchDateHash

structure BenchV9 =
struct
  fun policyOf (s : string) : V9Rel.index_policy =
    case s of
      "avl" => V9Rel.EagerAvl
    | "hash" => V9Rel.EagerHash
    | "lazy" => V9Rel.LazyMemo
    | "default" => V9Rel.EagerHash
    | _ => raise Fail ("BenchV9: unknown policy: " ^ s)

  fun mkKey name attrs get = V9Rel.key name attrs get _ordHash

  fun mkSpec (name, pol, keys, cols) =
    V9Rel.makeSpec {
      name = SOME name,
      policy = pol,
      keys = keys,
      rowEqual = NONE,
      columns = cols,
      fds = []
    }

  fun parseBoolStr (s : string) : bool = (s = "true")
  fun parseIntStr (s : string) : int = Option.getOpt (Int.fromString s, 0)
  fun parseRealStr (s : string) : real = Option.getOpt (Real.fromString s, 0.0)

  (* ---- B1: Bulk ingest (O(N) hash/vector build) ---- *)

  fun b1Spec pol =
    let val k = mkKey "id" ["id"] #id
    in (k, mkSpec ("b1", pol, [V9Rel.anyKey k], [])) end

  fun runB1List (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val (_, sp) = b1Spec (policyOf (#policy cfg))
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () => BenchData.b1Rows n,
        kernel = fn rows =>
          let val rel = V9Rel.fromList sp rows
          in BenchHarness.assertEq ("V9/B1_list", V9Rel.size rel, n) end
      }
    end

  fun runB1Csv (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val (_, sp) = b1Spec (policyOf (#policy cfg))
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () => BenchData.b1CsvString n,
        kernel = fn csv =>
          let
            val rel = V9Rel.fromCsv {
              config = Csv.defaultConfig,
              spec = sp,
              parseRow = fn (_, [idS, grpS, catS, scS, actS, tagS]) => {
                id = parseIntStr idS,
                grp = parseIntStr grpS,
                cat = catS,
                score = parseRealStr scS,
                active = parseBoolStr actS,
                tag = tagS
              } | _ => raise Fail "BenchV9/B1_csv: bad row"
            } csv
          in
            BenchHarness.assertEq ("V9/B1_csv", V9Rel.size rel, n)
          end
      }
    end

  (* ---- B2: Narrow scan + filter + derived column ---- *)

  fun runB2 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val pol = policyOf (#policy cfg)
      val kIn = mkKey "id" ["id"] #id
      val spIn = mkSpec ("b2_in", pol, [V9Rel.anyKey kIn], [])
      val kOut = mkKey "id" ["id"] #id
      val spOut = mkSpec ("b2_out", pol, [V9Rel.anyKey kOut], [])
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => V9Rel.fromList spIn (BenchData.b2Rows n),
        kernel = fn rel =>
          let
            val filt = V9Rel.select (fn r => #k1 r mod 10 = 0) rel
            val out = V9Rel.project {
              keep = ["id", "grp", "bonus"],
              spec = SOME spOut,
              proj = fn r => {id = #id r, grp = #grp r, bonus = #c1 r * 1.15 + #c2 r * 0.25}
            } filt
          in
            BenchHarness.assertEq ("V9/B2", V9Rel.size out, n div 10)
          end
      }
    end

  (* ---- B3: Keyed point lookup + Index ablation ---- *)

  fun runB3 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val kProbes = #k cfg
      val pol = policyOf (#policy cfg)
      val pk = mkKey "id" ["id"] #id
      val sk = V9Rel.secondaryKey "grp" ["grp"] #grp _ordHash
      val sp = mkSpec ("b3", pol, [V9Rel.anyKey pk, V9Rel.anyKey sk], [])
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b3Data (n, kProbes)
          in (V9Rel.fromList sp (#rows d), #pKeys d, #sKeys d) end,
        kernel = fn (rel, pKeys, sKeys) =>
          let
            val pHits = List.foldl (fn (k, acc) => acc + List.length (V9Rel.lookup pk k rel)) 0 pKeys
            val sHits = List.foldl (fn (k, acc) => acc + List.length (V9Rel.lookup sk k rel)) 0 sKeys
          in
            pHits + sHits
          end
      }
    end

  fun runB3Ablation (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val kProbes = #k cfg
      val pol = policyOf (#policy cfg)
      val pk = mkKey "id" ["id"] #id
      val sp = mkSpec ("b3_ab", pol, [V9Rel.anyKey pk], [])
    in
      BenchHarness.runSplit {
        cfg = cfg,
        prepare = fn () => BenchData.b3Data (n, kProbes),
        step1 = fn d =>
          let val rel = V9Rel.fromList sp (#rows d)
          in (rel, V9Rel.size rel) end,
        step2 = fn (d, rel) =>
          let
            val pHits = List.foldl (fn (k, acc) => acc + List.length (V9Rel.lookup pk k rel)) 0 (#pKeys d)
          in
            BenchHarness.assertEq ("V9/B3_ablation", pHits, kProbes)
          end
      }
    end

  (* ---- B4: Ordered rangeLookup (AVL O(log N + K)) ---- *)

  fun runB4 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val pol =
        case #policy cfg of
          "default" => V9Rel.EagerAvl
        | s => policyOf s
      val pk = mkKey "id" ["id"] #id
      val vk = mkKey "valKey" ["valKey"] #valKey
      val sp = mkSpec ("b4", pol, [V9Rel.anyKey pk, V9Rel.anyKey vk], [])
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b4Data (n, 1000)
          in (V9Rel.fromList sp (#rows d), #queries d) end,
        kernel = fn (rel, qs) =>
          let
            val total = List.foldl (fn ((lo, hi), acc) =>
              acc + List.length (V9Rel.rangeLookup vk (SOME lo) (SOME hi) rel)) 0 qs
          in
            BenchHarness.assertEq ("V9/B4", total, 50000)
          end
      }
    end

  (* ---- B5: PK-FK 2-way equijoin + 6-way TPC-H Q5 ---- *)

  fun runB5TwoWay (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val nDims = Int.max (100, n div 10)
      val pol = policyOf (#policy cfg)
      val fk = mkKey "fid" ["fid"] #fid
      val fSp = mkSpec ("facts", pol, [V9Rel.anyKey fk], [])
      val dk = mkKey "did" ["did"] #did
      val dSp = mkSpec ("dims", pol, [V9Rel.anyKey dk], [])
      val jk = mkKey "fid" ["fid"] #fid
      val jSp = mkSpec ("joined", pol, [V9Rel.anyKey jk], [])
      val ek = mkKey "fid" ["fid"] #fid
      val eSp = mkSpec ("ext", pol, [V9Rel.anyKey ek], [])
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b5TwoWay (n, nDims)
          in (V9Rel.fromList fSp (#facts d), V9Rel.fromList dSp (#dims d)) end,
        kernel = fn (facts, dims) =>
          let
            val j = V9Rel.equijoinOn {
              leftKey = #did, rightKey = #did, dict = _ordHash,
              eqPairs = [("did", "did")], spec = jSp,
              merge = fn (f, d) => f ++ (d \ {did})
            } (facts, dims)
            val out = V9Rel.extend {
              newAttr = "tot", deps = ["amt", "weight"], spec = eSp,
              f = fn r => {r with tot = #amt r * #weight r}
            } j
          in
            BenchHarness.assertEq ("V9/B5_2way", V9Rel.size out, n)
          end
      }
    end

  fun runB5Q5 (cfg : BenchHarness.config) : unit =
    let
      val sc = #scale cfg
      val pol = policyOf (#policy cfg)
      val rk = mkKey "rk" ["r_regionkey"] #r_regionkey
      val nk = mkKey "nk" ["n_nationkey"] #n_nationkey
      val sk = mkKey "sk" ["s_suppkey"] #s_suppkey
      val ck = mkKey "ck" ["c_custkey"] #c_custkey
      val ok = mkKey "ok" ["o_orderkey"] #o_orderkey
      val lk = mkKey "lk" ["l_orderkey", "l_linenumber"] (fn r => (#l_orderkey r, #l_linenumber r))
      val rSp = mkSpec ("reg", pol, [V9Rel.anyKey rk], [])
      val nSp = mkSpec ("nat", pol, [V9Rel.anyKey nk], [])
      val sSp = mkSpec ("sup", pol, [V9Rel.anyKey sk], [])
      val cSp = mkSpec ("cust", pol, [V9Rel.anyKey ck], [])
      val oSp = mkSpec ("ord", pol, [V9Rel.anyKey ok], [])
      val lSp = mkSpec ("line", pol, [V9Rel.anyKey lk], [])
      val nrSp = mkSpec ("nr", pol, [V9Rel.anyKey (mkKey "nk" ["n_nationkey"] #n_nationkey)], [])
      val snSp = mkSpec ("sn", pol, [V9Rel.anyKey (mkKey "sk" ["s_suppkey"] #s_suppkey)], [])
      val coSp = mkSpec ("co", pol, [V9Rel.anyKey (mkKey "ok" ["o_orderkey"] #o_orderkey)], [])
      val colSp = mkSpec ("col", pol, [V9Rel.anyKey (mkKey "lk" ["l_orderkey", "l_linenumber"] (fn r => (#l_orderkey r, #l_linenumber r)))], [])
      val fullSp = mkSpec ("full", pol, [V9Rel.anyKey (mkKey "lk" ["l_orderkey", "l_linenumber"] (fn r => (#l_orderkey r, #l_linenumber r)))], [])
      val outSp = mkSpec ("out", pol, [V9Rel.anyKey (mkKey "n_name" ["n_name"] #n_name)], [])
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b5Q5Data sc
          in
            (d,
             V9Rel.fromList rSp (#regions d),
             V9Rel.fromList nSp (#nations d),
             V9Rel.fromList sSp (#suppliers d),
             V9Rel.fromList cSp (#customers d),
             V9Rel.fromList oSp (#orders d),
             V9Rel.fromList lSp (#lineitems d))
          end,
        kernel = fn (d, regs, nats, sups, custs, ords, lines) =>
          let
            val asia = V9Rel.select (fn r => #r_name r = #targetRegion d) regs
            val asiaNats = V9Rel.equijoinOn {
              leftKey = #n_regionkey, rightKey = #r_regionkey, dict = _ordHash,
              eqPairs = [("n_regionkey", "r_regionkey")], spec = nrSp,
              merge = fn (n, _) => {n_nationkey = #n_nationkey n, n_name = #n_name n}
            } (nats, asia)
            val asiaSups = V9Rel.equijoinOn {
              leftKey = #s_nationkey, rightKey = #n_nationkey, dict = _ordHash,
              eqPairs = [("s_nationkey", "n_nationkey")], spec = snSp,
              merge = fn (s, nr) => {s_suppkey = #s_suppkey s, n_nationkey = #n_nationkey nr, n_name = #n_name nr}
            } (sups, asiaNats)
            val sd = #startDate d
            val ed = #endDate d
            val ordsFilt = V9Rel.select (fn o' =>
              CivilDate.compare (#o_orderdate o', sd) <> LESS andalso
              CivilDate.compare (#o_orderdate o', ed) = LESS) ords
            val custOrds = V9Rel.equijoinOn {
              leftKey = #o_custkey, rightKey = #c_custkey, dict = _ordHash,
              eqPairs = [("o_custkey", "c_custkey")], spec = coSp,
              merge = fn (o', c) => {o_orderkey = #o_orderkey o', c_nationkey = #c_nationkey c}
            } (ordsFilt, custs)
            val coLines = V9Rel.equijoinOn {
              leftKey = #l_orderkey, rightKey = #o_orderkey, dict = _ordHash,
              eqPairs = [("l_orderkey", "o_orderkey")], spec = colSp,
              merge = fn (l, co) => {
                l_orderkey = #l_orderkey l, l_linenumber = #l_linenumber l,
                l_suppkey = #l_suppkey l, c_nationkey = #c_nationkey co,
                rev = #l_extendedprice l * (1.0 - #l_discount l)
              }
            } (lines, custOrds)
            val joined = V9Rel.equijoinOn {
              leftKey = fn r => (#l_suppkey r, #c_nationkey r),
              rightKey = fn s => (#s_suppkey s, #n_nationkey s),
              dict = _ordHash,
              eqPairs = [("l_suppkey", "s_suppkey"), ("c_nationkey", "n_nationkey")],
              spec = fullSp,
              merge = fn (col, sn) => {
                l_orderkey = #l_orderkey col, l_linenumber = #l_linenumber col,
                n_name = #n_name sn, rev = #rev col
              }
            } (coLines, asiaSups)
            val grped = V9Rel.groupBy {
              by = #n_name, byAttrs = ["n_name"], aggAttrs = ["revenue"],
              dict = _ordHash, spec = outSp,
              build = fn (nm, rs) => {n_name = nm, revenue = V9Rel.Agg.run (V9Rel.Agg.sumReal #rev) rs}
            } joined
            val ord = V9Rel.orderByDesc #revenue _ordHash grped
          in
            V9Rel.orderedLength ord
          end
      }
    end

  (* ---- B6: High/low cardinality groupBy + 4 aggs ---- *)

  fun runB6 (highCard : bool) (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val pol = policyOf (#policy cfg)
      val pk = mkKey "id" ["id"] #id
      val sp = mkSpec ("b6", pol, [V9Rel.anyKey pk], [])
      val ak = mkKey "grp" ["grp"] #grp
      val outSp = mkSpec ("b6_out", pol, [V9Rel.anyKey ak], [])
      val getGrp = if highCard then (fn (r : BenchData.b6_row) => #grpHigh r) else (fn r => #grpLow r)
      val expGrps = if highCard then Int.min (n, 10000) else Int.min (n, 20)
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => V9Rel.fromList sp (BenchData.b6Rows n),
        kernel = fn rel =>
          let
            val grped = V9Rel.groupBy {
              by = getGrp, byAttrs = ["grp"], aggAttrs = ["cnt", "s", "m", "sd"],
              dict = _ordHash, spec = outSp,
              build = fn (g, rs) => {
                grp = g,
                cnt = V9Rel.Agg.run V9Rel.Agg.count rs,
                s = V9Rel.Agg.run (V9Rel.Agg.sumReal #x) rs,
                m = V9Rel.Agg.run (V9Rel.Agg.mean #x) rs,
                sd = V9Rel.Agg.run (V9Rel.Agg.std #x) rs
              }
            } rel
            val totCnt = List.foldl (fn (r, a) => a + #cnt r) 0 (V9Rel.toList grped)
          in
            BenchHarness.assertEq ("V9/B6", V9Rel.size grped + totCnt, expGrps + n)
          end
      }
    end

  (* ---- B7: Cyclic triangle join via V9Wcoj CSR/LFTJ ---- *)

  fun runB7 (cfg : BenchHarness.config) : unit =
    let
      val nE = #scale cfg
      val pol = policyOf (#policy cfg)
      val ek = mkKey "edge" ["src", "dst"] (fn r : BenchData.b7_edge => (#src r, #dst r))
      val eSp = mkSpec ("edges", pol, [V9Rel.anyKey ek], [])
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let
            val rel = V9Rel.fromList eSp (BenchData.b7Edges nE)
          in
            V9Wcoj.fromRel2 (fn e => (#src e, #dst e)) _ordHash ("src", "dst") rel
          end,
        kernel = fn eTrie =>
          let
            val tris = V9Wcoj.wcoj {
              vars = ["x", "y", "z"],
              atoms = [
                V9Wcoj.atom (eTrie, ["x", "y"]),
                V9Wcoj.atom (eTrie, ["y", "z"]),
                V9Wcoj.atom (eTrie, ["z", "x"])
              ]
            }
          in
            V9Wcoj.size tris
          end
      }
    end

  (* ---- B8: Partitioned window (O(N) rollingMean / rollingStd) ---- *)

  fun runB8 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val pol = policyOf (#policy cfg)
      val pk = mkKey "id" ["id"] #id
      val sp = mkSpec ("b8", pol, [V9Rel.anyKey pk], [])
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => V9Rel.fromList sp (BenchData.b8Rows n),
        kernel = fn rel =>
          let
            val ord = V9Rel.orderBy (fn r => (#sym r, #ts r)) _ordHash rel
            val parts = V9Rel.partitionBy #sym _ordHash ord
            fun procPart (_, pOrd) =
              let
                val lags = V9Rel.lag 1 #px pOrd
                val means = V9Rel.rollingMean {window = 20, minPeriods = 1, get = #px} pOrd
                val sds = V9Rel.rollingStd {window = 20, minPeriods = 2, get = #px} pOrd
                val rnks = V9Rel.rank #px _ordHash pOrd
                val _ = (lags, means, sds)
              in
                List.length rnks
              end
            val total = List.foldl (fn (p, a) => a + procPart p) 0 parts
          in
            BenchHarness.assertEq ("V9/B8", total, n)
          end
      }
    end

  (* ---- B9: Financial asofJoin (binary search) ---- *)

  fun runB9 (cfg : BenchHarness.config) : unit =
    let
      val nT = #scale cfg
      val nQ = nT * 2
      val pol = policyOf (#policy cfg)
      val tk = mkKey "tid" ["tid"] #tid
      val qk = mkKey "qid" ["qid"] #qid
      val ok = mkKey "tid" ["tid"] #tid
      val tSp = mkSpec ("trades", pol, [V9Rel.anyKey tk], [])
      val qSp = mkSpec ("quotes", pol, [V9Rel.anyKey qk], [])
      val oSp = mkSpec ("asof", pol, [V9Rel.anyKey ok], [])
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b9Data (nT, nQ)
            val tOrd = V9Rel.orderBy #ts _ordHash (V9Rel.fromList tSp (#trades d))
            val qOrd = V9Rel.orderBy #ts _ordHash (V9Rel.fromList qSp (#quotes d))
          in
            (tOrd, qOrd)
          end,
        kernel = fn (tOrd, qOrd) =>
          let
            val out = V9Rel.asofJoin {
              direction = V9Rel.Backward,
              byLeft = #sym, byRight = #sym, groupDict = _ordHash,
              timeLeft = #ts, timeRight = #ts,
              tolerance = SOME 15.0,
              spec = oSp,
              merge = fn (tr, qOpt) => {
                tid = #tid tr, sym = #sym tr, ts = #ts tr,
                bid = Option.map #bid qOpt
              }
            } (tOrd, qOrd)
          in
            BenchHarness.assertEq ("V9/B9", V9Rel.orderedLength out, nT)
          end
      }
    end

  (* ---- B10: Streaming IVM (V9Ivm DBSP Z-sets) ---- *)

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
            val custs = V9Ivm.filter #active (V9Ivm.fromList _ordHash (#custs d))
            val ords0 = V9Ivm.fromList _ordHash (#orders d)
          in
            (custs, ords0, #batches d)
          end,
        kernel = fn (custs, ords0, batches) =>
          let
            val emptyCustDelta : BenchData.b10_cust V9Ivm.zset = V9Ivm.empty _ordHash
            val (jSt0, view0) = V9Ivm.initJoin {
              leftKey = #cid, rightKey = #cid, keyDict = _ordHash,
              combine = fn (o', c) => {oid = #oid o', seg = #seg c, amt = #amt o'},
              outDict = _ordHash
            } (ords0, custs)
            val (gSt0, gRel0) = V9Ivm.initGroupCountSumReal {
              key = #seg, keyDict = _ordHash,
              value = #amt,
              combine = fn (s, cnt, tot) => {seg = s, cnt = cnt, tot = tot},
              outDict = _ordHash
            } view0
            fun step (batch, (jSt, gSt, gRel)) =
              let
                val dOrd = V9Ivm.fromWeightedList _ordHash
                  (List.map (fn d : BenchData.b10_delta => (#order d, #sign d)) batch)
                val (jSt', dView) = V9Ivm.stepJoin (jSt, dOrd, emptyCustDelta)
                val (gSt', dGrp) = V9Ivm.groupCountSumRealDelta (gSt, dView)
              in
                (jSt', gSt', V9Ivm.add (gRel, dGrp))
              end
            val (_, _, finalGrp) = List.foldl step (jSt0, gSt0, gRel0) batches
          in
            V9Ivm.foldl (fn (r, w, acc) => acc + w * #cnt r) 0 finalGrp
          end
      }
    end

  (* ---- B11: Persistent OLTP update burst (O(1) HAMT overlay + deleteByKey) ---- *)

  fun runB11 (cfg : BenchHarness.config) : unit =
    let
      val nInit = #scale cfg
      val pol = policyOf (#policy cfg)
      val pk = mkKey "id" ["id"] #id
      val sp = mkSpec ("b11", pol, [V9Rel.anyKey pk], [])
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b11Data (nInit, 5000)
          in (V9Rel.fromList sp (#init d), #ops d) end,
        kernel = fn (rel0, ops) =>
          let
            fun step (op1, (idx, rel, snaps)) =
              let
                val rel' =
                  case op1 of
                    BenchData.OpInsert r => V9Rel.insert r rel
                  | BenchData.OpUpsert r => V9Rel.upsert r rel
                  | BenchData.OpDelete id => V9Rel.deleteByKey pk id rel
                val snaps' = if idx mod 500 = 0 then rel' :: snaps else snaps
              in
                (idx + 1, rel', snaps')
              end
            val (_, relF, snaps) = List.foldl step (0, rel0, [rel0]) ops
          in
            BenchHarness.assertEq ("V9/B11", V9Rel.size relF + List.length snaps, nInit + 1000 + 11)
          end
      }
    end

  (* ---- B12: Standard pipeline for compile-time & -O0/-O2 ratio ---- *)

  fun runB12 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val pol = policyOf (#policy cfg)
      val pk = mkKey "id" ["id"] #id
      val sp = mkSpec ("b12", pol, [V9Rel.anyKey pk], [])
      val gk = mkKey "grp" ["grp"] #grp
      val gSp = mkSpec ("b12_g", pol, [V9Rel.anyKey gk], [])
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => BenchData.b1Rows n,
        kernel = fn rows =>
          let
            val rel = V9Rel.fromList sp rows
            val filt = V9Rel.select (fn r => #active r andalso #score r > 50.0) rel
            val grped = V9Rel.groupBy {
              by = #grp, byAttrs = ["grp"], aggAttrs = ["cnt", "tot"],
              dict = _ordHash, spec = gSp,
              build = fn (g, rs) => {
                grp = g,
                cnt = V9Rel.Agg.run V9Rel.Agg.count rs,
                tot = V9Rel.Agg.run (V9Rel.Agg.sumReal #score) rs
              }
            } filt
            val ord = V9Rel.orderByDesc #tot _ordHash grped
          in
            V9Rel.orderedLength ord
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
      | b => raise Fail ("BenchV9: unknown bench: " ^ b)
    end
end

val () = BenchV9.main ()
