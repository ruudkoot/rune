(* Benchmark driver for V7 (--experimental-records, V7Rel) covering B1-B12.
   Pure 7-bit ASCII SML '97, zero _prim, no top-level open. *)
fun v7BenchDateHash (d : CivilDate.t) : word = #hash OrdHash.civilDate d
order type CivilDate.t = CivilDate.compare and v7BenchDateHash

structure BenchV7 =
struct
  fun policyOf (s : string) : V7Rel.index_policy =
    case s of
      "avl" => V7Rel.EagerAvl
    | "hash" => V7Rel.EagerHash
    | "lazy" => V7Rel.LazyMemo
    | "default" => V7Rel.EagerHash
    | _ => raise Fail ("BenchV7: unknown policy: " ^ s)

  fun mkKey name attrs get = V7Rel.key name attrs get _ordHash

  fun mkSpec (name, pol, keys, cols) =
    V7Rel.makeSpec {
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

  (* ---- B1: Bulk ingest ---- *)

  fun b1Spec pol =
    let val k = mkKey "id" ["id"] #id
    in (k, mkSpec ("b1", pol, [V7Rel.anyKey k], [])) end

  fun runB1List (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val (_, sp) = b1Spec (policyOf (#policy cfg))
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () => BenchData.b1Rows n,
        kernel = fn rows =>
          let val rel = V7Rel.fromList sp rows
          in BenchHarness.assertEq ("V7/B1_list", V7Rel.size rel, n) end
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
            val rel = V7Rel.fromCsv {
              config = Csv.defaultConfig,
              spec = sp,
              parseRow = fn (_, [idS, grpS, catS, scS, actS, tagS]) => {
                id = parseIntStr idS,
                grp = parseIntStr grpS,
                cat = catS,
                score = parseRealStr scS,
                active = parseBoolStr actS,
                tag = tagS
              } | _ => raise Fail "BenchV7/B1_csv: bad row"
            } csv
          in
            BenchHarness.assertEq ("V7/B1_csv", V7Rel.size rel, n)
          end
      }
    end

  (* ---- B2: Narrow scan + filter + derived column ---- *)

  fun runB2 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val pol = policyOf (#policy cfg)
      val kIn = mkKey "id" ["id"] #id
      val spIn = mkSpec ("b2_in", pol, [V7Rel.anyKey kIn], [])
      val kOut = mkKey "id" ["id"] #id
      val spOut = mkSpec ("b2_out", pol, [V7Rel.anyKey kOut], [])
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => V7Rel.fromList spIn (BenchData.b2Rows n),
        kernel = fn rel =>
          let
            val filt = V7Rel.select (fn r => #k1 r mod 10 = 0) rel
            val out = V7Rel.project {
              keep = ["id", "grp", "bonus"],
              spec = SOME spOut,
              proj = fn r => {id = #id r, grp = #grp r, bonus = #c1 r * 1.15 + #c2 r * 0.25}
            } filt
          in
            BenchHarness.assertEq ("V7/B2", V7Rel.size out, n div 10)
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
      val sk = mkKey "grp" ["grp"] #grp
      val sp = mkSpec ("b3", pol, [V7Rel.anyKey pk, V7Rel.anyKey sk], [])
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b3Data (n, kProbes)
          in (V7Rel.fromList sp (#rows d), #pKeys d, #sKeys d) end,
        kernel = fn (rel, pKeys, sKeys) =>
          let
            val pHits = List.foldl (fn (k, acc) => acc + List.length (V7Rel.lookup pk k rel)) 0 pKeys
            val sHits = List.foldl (fn (k, acc) => acc + List.length (V7Rel.lookup sk k rel)) 0 sKeys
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
      val sp = mkSpec ("b3_ab", pol, [V7Rel.anyKey pk], [])
    in
      BenchHarness.runSplit {
        cfg = cfg,
        prepare = fn () => BenchData.b3Data (n, kProbes),
        step1 = fn d =>
          let val rel = V7Rel.fromList sp (#rows d)
          in (rel, V7Rel.size rel) end,
        step2 = fn (d, rel) =>
          let
            val pHits = List.foldl (fn (k, acc) => acc + List.length (V7Rel.lookup pk k rel)) 0 (#pKeys d)
          in
            BenchHarness.assertEq ("V7/B3_ablation", pHits, kProbes)
          end
      }
    end

  (* ---- B4: Ordered rangeLookup ---- *)

  fun runB4 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val pol =
        case #policy cfg of
          "default" => V7Rel.EagerAvl
        | s => policyOf s
      val pk = mkKey "id" ["id"] #id
      val vk = mkKey "valKey" ["valKey"] #valKey
      val sp = mkSpec ("b4", pol, [V7Rel.anyKey pk, V7Rel.anyKey vk], [])
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b4Data (n, 1000)
          in (V7Rel.fromList sp (#rows d), #queries d) end,
        kernel = fn (rel, qs) =>
          let
            val total = List.foldl (fn ((lo, hi), acc) =>
              acc + List.length (V7Rel.rangeLookup vk (SOME lo) (SOME hi) rel)) 0 qs
          in
            BenchHarness.assertEq ("V7/B4", total, 50000)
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
      val fSp = mkSpec ("facts", pol, [V7Rel.anyKey fk], [])
      val dk = mkKey "did" ["did"] #did
      val dSp = mkSpec ("dims", pol, [V7Rel.anyKey dk], [])
      val jk = mkKey "fid" ["fid"] #fid
      val jSp = mkSpec ("joined", pol, [V7Rel.anyKey jk], [])
      val ek = mkKey "fid" ["fid"] #fid
      val eSp = mkSpec ("ext", pol, [V7Rel.anyKey ek], [])
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b5TwoWay (n, nDims)
          in (V7Rel.fromList fSp (#facts d), V7Rel.fromList dSp (#dims d)) end,
        kernel = fn (facts, dims) =>
          let
            val j = V7Rel.equijoinOn {
              leftKey = #did, rightKey = #did, dict = _ordHash,
              eqPairs = [("did", "did")], spec = jSp,
              merge = fn (f, d) => f ++ (d \ {did})
            } (facts, dims)
            val out = V7Rel.extend {
              newAttr = "tot", deps = ["amt", "weight"], spec = eSp,
              f = fn r => {r with tot = #amt r * #weight r}
            } j
          in
            BenchHarness.assertEq ("V7/B5_2way", V7Rel.size out, n)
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
      val rSp = mkSpec ("reg", pol, [V7Rel.anyKey rk], [])
      val nSp = mkSpec ("nat", pol, [V7Rel.anyKey nk], [])
      val sSp = mkSpec ("sup", pol, [V7Rel.anyKey sk], [])
      val cSp = mkSpec ("cust", pol, [V7Rel.anyKey ck], [])
      val oSp = mkSpec ("ord", pol, [V7Rel.anyKey ok], [])
      val lSp = mkSpec ("line", pol, [V7Rel.anyKey lk], [])
      val nrSp = mkSpec ("nr", pol, [V7Rel.anyKey (mkKey "nk" ["n_nationkey"] #n_nationkey)], [])
      val snSp = mkSpec ("sn", pol, [V7Rel.anyKey (mkKey "sk" ["s_suppkey"] #s_suppkey)], [])
      val coSp = mkSpec ("co", pol, [V7Rel.anyKey (mkKey "ok" ["o_orderkey"] #o_orderkey)], [])
      val colSp = mkSpec ("col", pol, [V7Rel.anyKey (mkKey "lk" ["l_orderkey", "l_linenumber"] (fn r => (#l_orderkey r, #l_linenumber r)))], [])
      val fullSp = mkSpec ("full", pol, [V7Rel.anyKey (mkKey "lk" ["l_orderkey", "l_linenumber"] (fn r => (#l_orderkey r, #l_linenumber r)))], [])
      val outSp = mkSpec ("out", pol, [V7Rel.anyKey (mkKey "n_name" ["n_name"] #n_name)], [])
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b5Q5Data sc
          in
            (d,
             V7Rel.fromList rSp (#regions d),
             V7Rel.fromList nSp (#nations d),
             V7Rel.fromList sSp (#suppliers d),
             V7Rel.fromList cSp (#customers d),
             V7Rel.fromList oSp (#orders d),
             V7Rel.fromList lSp (#lineitems d))
          end,
        kernel = fn (d, regs, nats, sups, custs, ords, lines) =>
          let
            val asia = V7Rel.select (fn r => #r_name r = #targetRegion d) regs
            val asiaNats = V7Rel.equijoinOn {
              leftKey = #n_regionkey, rightKey = #r_regionkey, dict = _ordHash,
              eqPairs = [("n_regionkey", "r_regionkey")], spec = nrSp,
              merge = fn (n, _) => {n_nationkey = #n_nationkey n, n_name = #n_name n}
            } (nats, asia)
            val asiaSups = V7Rel.equijoinOn {
              leftKey = #s_nationkey, rightKey = #n_nationkey, dict = _ordHash,
              eqPairs = [("s_nationkey", "n_nationkey")], spec = snSp,
              merge = fn (s, nr) => {s_suppkey = #s_suppkey s, n_nationkey = #n_nationkey nr, n_name = #n_name nr}
            } (sups, asiaNats)
            val sd = #startDate d
            val ed = #endDate d
            val ordsFilt = V7Rel.select (fn o' =>
              CivilDate.compare (#o_orderdate o', sd) <> LESS andalso
              CivilDate.compare (#o_orderdate o', ed) = LESS) ords
            val custOrds = V7Rel.equijoinOn {
              leftKey = #o_custkey, rightKey = #c_custkey, dict = _ordHash,
              eqPairs = [("o_custkey", "c_custkey")], spec = coSp,
              merge = fn (o', c) => {o_orderkey = #o_orderkey o', c_nationkey = #c_nationkey c}
            } (ordsFilt, custs)
            val coLines = V7Rel.equijoinOn {
              leftKey = #l_orderkey, rightKey = #o_orderkey, dict = _ordHash,
              eqPairs = [("l_orderkey", "o_orderkey")], spec = colSp,
              merge = fn (l, co) => {
                l_orderkey = #l_orderkey l, l_linenumber = #l_linenumber l,
                l_suppkey = #l_suppkey l, c_nationkey = #c_nationkey co,
                rev = #l_extendedprice l * (1.0 - #l_discount l)
              }
            } (lines, custOrds)
            val joined = V7Rel.equijoinOn {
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
            val grped = V7Rel.groupBy {
              by = #n_name, byAttrs = ["n_name"], aggAttrs = ["revenue"],
              dict = _ordHash, spec = outSp,
              build = fn (nm, rs) => {n_name = nm, revenue = V7Rel.Agg.run (V7Rel.Agg.sumReal #rev) rs}
            } joined
            val ord = V7Rel.orderByDesc #revenue _ordHash grped
          in
            V7Rel.orderedLength ord
          end
      }
    end

  (* ---- B6: High/low cardinality groupBy + 4 aggs ---- *)

  fun runB6 (highCard : bool) (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val pol = policyOf (#policy cfg)
      val pk = mkKey "id" ["id"] #id
      val sp = mkSpec ("b6", pol, [V7Rel.anyKey pk], [])
      val ak = mkKey "grp" ["grp"] #grp
      val outSp = mkSpec ("b6_out", pol, [V7Rel.anyKey ak], [])
      val getGrp = if highCard then (fn (r : BenchData.b6_row) => #grpHigh r) else (fn r => #grpLow r)
      val expGrps = if highCard then 10000 else 20
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => V7Rel.fromList sp (BenchData.b6Rows n),
        kernel = fn rel =>
          let
            val grped = V7Rel.groupBy {
              by = getGrp, byAttrs = ["grp"], aggAttrs = ["cnt", "s", "m", "sd"],
              dict = _ordHash, spec = outSp,
              build = fn (g, rs) => {
                grp = g,
                cnt = V7Rel.Agg.run V7Rel.Agg.count rs,
                s = V7Rel.Agg.run (V7Rel.Agg.sumReal #x) rs,
                m = V7Rel.Agg.run (V7Rel.Agg.mean #x) rs,
                sd = V7Rel.Agg.run (V7Rel.Agg.std #x) rs
              }
            } rel
            val totCnt = List.foldl (fn (r, a) => a + #cnt r) 0 (V7Rel.toList grped)
          in
            BenchHarness.assertEq ("V7/B6", V7Rel.size grped + totCnt, expGrps + n)
          end
      }
    end

  (* ---- B7: Cyclic triangle join ---- *)

  fun runB7 (cfg : BenchHarness.config) : unit =
    let
      val nE = #scale cfg
      val pol = policyOf (#policy cfg)
      val ek = mkKey "edge" ["src", "dst"] (fn r : BenchData.b7_edge => (#src r, #dst r))
      val eSp = mkSpec ("edges", pol, [V7Rel.anyKey ek], [])
      val p2k = mkKey "xyz" ["x", "y", "z"] (fn r : {x : int, y : int, z : int} => (#x r, #y r, #z r))
      val p2Sp = mkSpec ("p2", pol, [V7Rel.anyKey p2k], [])
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => V7Rel.fromList eSp (BenchData.b7Edges nE),
        kernel = fn edges =>
          let
            val twoPaths = V7Rel.equijoinOn {
              leftKey = #dst, rightKey = #src, dict = _ordHash,
              eqPairs = [("dst", "src")], spec = p2Sp,
              merge = fn (e1, e2) => {x = #src e1, y = #dst e1, z = #dst e2}
            } (edges, edges)
            val tris = V7Rel.semijoin (fn r => (#z r, #x r)) (fn e => (#src e, #dst e)) _ordHash (twoPaths, edges)
          in
            V7Rel.size tris
          end
      }
    end

  (* ---- B8: Partitioned window ---- *)

  fun runB8 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val pol = policyOf (#policy cfg)
      val pk = mkKey "id" ["id"] #id
      val sp = mkSpec ("b8", pol, [V7Rel.anyKey pk], [])
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => V7Rel.fromList sp (BenchData.b8Rows n),
        kernel = fn rel =>
          let
            val ord = V7Rel.orderBy (fn r => (#sym r, #ts r)) _ordHash rel
            val parts = V7Rel.partitionBy #sym _ordHash ord
            fun procPart (_, pOrd) =
              let
                val lags = V7Rel.lag 1 #px pOrd
                val means = V7Rel.rolling 20 (fn xs =>
                  let val nX = List.length xs
                  in List.foldl (fn (r, s) => s + #px r) 0.0 xs / Real.fromInt nX end) pOrd
                val sds = V7Rel.rolling 20 (fn xs =>
                  if List.length xs < 2 then 0.0
                  else #sd (Stats.summarize (Vector.fromList (List.map #px xs)))) pOrd
                val rnks = V7Rel.rank #px _ordHash pOrd
                val _ = (lags, means, sds)
              in
                List.length rnks
              end
            val total = List.foldl (fn (p, a) => a + procPart p) 0 parts
          in
            BenchHarness.assertEq ("V7/B8", total, n)
          end
      }
    end

  (* ---- B9: Financial asofJoin ---- *)

  fun runB9 (cfg : BenchHarness.config) : unit =
    let
      val nT = #scale cfg
      val nQ = nT * 2
      val pol = policyOf (#policy cfg)
      val tk = mkKey "tid" ["tid"] #tid
      val qk = mkKey "qid" ["qid"] #qid
      val ok = mkKey "tid" ["tid"] #tid
      val tSp = mkSpec ("trades", pol, [V7Rel.anyKey tk], [])
      val qSp = mkSpec ("quotes", pol, [V7Rel.anyKey qk], [])
      val oSp = mkSpec ("asof", pol, [V7Rel.anyKey ok], [])
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b9Data (nT, nQ)
            val tOrd = V7Rel.orderBy #ts _ordHash (V7Rel.fromList tSp (#trades d))
            val qOrd = V7Rel.orderBy #ts _ordHash (V7Rel.fromList qSp (#quotes d))
          in
            (tOrd, qOrd)
          end,
        kernel = fn (tOrd, qOrd) =>
          let
            val out = V7Rel.asofJoin {
              direction = V7Rel.Backward,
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
            BenchHarness.assertEq ("V7/B9", V7Rel.orderedLength out, nT)
          end
      }
    end

  (* ---- B10: Streaming IVM (recompute baseline) ---- *)

  fun runB10 (cfg : BenchHarness.config) : unit =
    let
      val nOrd = #scale cfg
      val nCust = Int.max (100, nOrd div 10)
      val pol = policyOf (#policy cfg)
      val ck = mkKey "cid" ["cid"] #cid
      val ok = mkKey "oid" ["oid"] #oid
      val jk = mkKey "oid" ["oid"] #oid
      val gk = mkKey "seg" ["seg"] #seg
      val cSp = mkSpec ("cust", pol, [V7Rel.anyKey ck], [])
      val oSp = mkSpec ("ord", pol, [V7Rel.anyKey ok], [])
      val jSp = mkSpec ("j", pol, [V7Rel.anyKey jk], [])
      val gSp = mkSpec ("g", pol, [V7Rel.anyKey gk], [])
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b10Data (nOrd, nCust, 100, 20)
            val custs = V7Rel.select #active (V7Rel.fromList cSp (#custs d))
            val ords0 = V7Rel.fromList oSp (#orders d)
          in
            (custs, ords0, #batches d)
          end,
        kernel = fn (custs, ords0, batches) =>
          let
            fun evalView curOrds =
              let
                val j = V7Rel.equijoinOn {
                  leftKey = #cid, rightKey = #cid, dict = _ordHash,
                  eqPairs = [("cid", "cid")], spec = jSp,
                  merge = fn (o', c) => {oid = #oid o', seg = #seg c, amt = #amt o'}
                } (curOrds, custs)
              in
                V7Rel.groupBy {
                  by = #seg, byAttrs = ["seg"], aggAttrs = ["cnt", "tot"],
                  dict = _ordHash, spec = gSp,
                  build = fn (s, rs) => {
                    seg = s,
                    cnt = V7Rel.Agg.run V7Rel.Agg.count rs,
                    tot = V7Rel.Agg.run (V7Rel.Agg.sumReal #amt) rs
                  }
                } j
              end
            fun step (batch, (curOrds, _)) =
              let
                val cur' = List.foldl (fn (d : BenchData.b10_delta, acc) =>
                  if #sign d > 0 then V7Rel.upsert (#order d) acc
                  else
                    let val oidDel = #oid (#order d)
                    in V7Rel.delete (fn r => #oid r = oidDel) acc end) curOrds batch
              in
                (cur', evalView cur')
              end
            val (_, lastView) = List.foldl step (ords0, evalView ords0) batches
          in
            List.foldl (fn (r, a) => a + #cnt r) 0 (V7Rel.toList lastView)
          end
      }
    end

  (* ---- B11: Persistent OLTP update burst ---- *)

  fun runB11 (cfg : BenchHarness.config) : unit =
    let
      val nInit = #scale cfg
      val pol = policyOf (#policy cfg)
      val pk = mkKey "id" ["id"] #id
      val sp = mkSpec ("b11", pol, [V7Rel.anyKey pk], [])
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b11Data (nInit, 5000)
          in (V7Rel.fromList sp (#init d), #ops d) end,
        kernel = fn (rel0, ops) =>
          let
            fun step (op1, (idx, rel, snaps)) =
              let
                val rel' =
                  case op1 of
                    BenchData.OpInsert r => V7Rel.insert r rel
                  | BenchData.OpUpsert r => V7Rel.upsert r rel
                  | BenchData.OpDelete id => V7Rel.delete (fn r => #id r = id) rel
                val snaps' = if idx mod 500 = 0 then rel' :: snaps else snaps
              in
                (idx + 1, rel', snaps')
              end
            val (_, relF, snaps) = List.foldl step (0, rel0, [rel0]) ops
          in
            BenchHarness.assertEq ("V7/B11", V7Rel.size relF + List.length snaps, nInit + 1000 + 11)
          end
      }
    end

  (* ---- B12: Standard pipeline for compile-time & -O0/-O2 ratio ---- *)

  fun runB12 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val pol = policyOf (#policy cfg)
      val pk = mkKey "id" ["id"] #id
      val sp = mkSpec ("b12", pol, [V7Rel.anyKey pk], [])
      val gk = mkKey "grp" ["grp"] #grp
      val gSp = mkSpec ("b12_g", pol, [V7Rel.anyKey gk], [])
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => BenchData.b1Rows n,
        kernel = fn rows =>
          let
            val rel = V7Rel.fromList sp rows
            val filt = V7Rel.select (fn r => #active r andalso #score r > 50.0) rel
            val grped = V7Rel.groupBy {
              by = #grp, byAttrs = ["grp"], aggAttrs = ["cnt", "tot"],
              dict = _ordHash, spec = gSp,
              build = fn (g, rs) => {
                grp = g,
                cnt = V7Rel.Agg.run V7Rel.Agg.count rs,
                tot = V7Rel.Agg.run (V7Rel.Agg.sumReal #score) rs
              }
            } filt
            val ord = V7Rel.orderByDesc #tot _ordHash grped
          in
            V7Rel.orderedLength ord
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
      | b => raise Fail ("BenchV7: unknown bench: " ^ b)
    end
end

val () = BenchV7.main ()
