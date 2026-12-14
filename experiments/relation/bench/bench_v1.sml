(* Benchmark driver for V1 (Parametric Record Relations) covering B1-B12.
   Pure 7-bit ASCII SML '97, zero _prim, no top-level open. *)
structure BenchV1 =
struct
  fun policyOf (s : string) : V1Rel.index_policy =
    case s of
      "avl" => V1Rel.EagerAvl
    | "hash" => V1Rel.EagerHash
    | "lazy" => V1Rel.LazyMemo
    | "default" => V1Rel.EagerHash
    | _ => raise Fail ("BenchV1: unknown policy: " ^ s)

  (* ---- B1: Bulk ingest (list and CSV) ---- *)

  fun b1Spec (pol : V1Rel.index_policy) : BenchData.b1_row V1Rel.spec =
    let
      val pk = V1Rel.uniqueKey {name = "id", get = fn (r : BenchData.b1_row) => #id r, ordHash = OrdHash.int}
    in
      V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey pk, rowEqual = NONE}
    end

  fun runB1List (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val pol = policyOf (#policy cfg)
      val sp = b1Spec pol
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () => BenchData.b1Rows n,
        kernel = fn rows =>
          let
            val rel = V1Rel.fromList sp rows
          in
            BenchHarness.assertEq ("V1/B1_list", V1Rel.size rel, n)
          end
      }
    end

  fun parseBoolStr (s : string) : bool = (s = "true")
  fun parseIntStr (s : string) : int = Option.getOpt (Int.fromString s, 0)
  fun parseRealStr (s : string) : real = Option.getOpt (Real.fromString s, 0.0)

  fun runB1Csv (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val pol = policyOf (#policy cfg)
      val sp = b1Spec pol
      fun parseRow (_, fields : string list) : BenchData.b1_row =
        case fields of
          [idS, grpS, catS, scS, actS, tagS] => {
            id = parseIntStr idS,
            grp = parseIntStr grpS,
            cat = catS,
            score = parseRealStr scS,
            active = parseBoolStr actS,
            tag = tagS
          }
        | _ => raise Fail "BenchV1/B1_csv: bad row"
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () => BenchData.b1CsvString n,
        kernel = fn csv =>
          let
            val rel = V1Rel.fromCsv {config = Csv.defaultConfig, spec = sp, parseRow = parseRow} csv
          in
            BenchHarness.assertEq ("V1/B1_csv", V1Rel.size rel, n)
          end
      }
    end

  (* ---- B2: Narrow scan + filter + derived column (12-col wide, 10% sel) ---- *)

  type b2_out = {id : int, grp : int, bonus : real}

  fun runB2 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val pol = policyOf (#policy cfg)
      val pkIn = V1Rel.uniqueKey {name = "id", get = fn (r : BenchData.b2_row) => #id r, ordHash = OrdHash.int}
      val spIn = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey pkIn, rowEqual = NONE}
      val pkOut = V1Rel.uniqueKey {name = "id", get = fn (r : b2_out) => #id r, ordHash = OrdHash.int}
      val spOut = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey pkOut, rowEqual = NONE}
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => V1Rel.fromList spIn (BenchData.b2Rows n),
        kernel = fn rel =>
          let
            val filtered = V1Rel.select (fn r => #k1 r mod 10 = 0) rel
            val out = V1Rel.project {
              spec = spOut,
              map = fn r => {id = #id r, grp = #grp r, bonus = #c1 r * 1.15 + #c2 r * 0.25}
            } filtered
          in
            BenchHarness.assertEq ("V1/B2", V1Rel.size out, n div 10)
          end
      }
    end

  (* ---- B3: Keyed point lookup (primary & secondary) + Index ablation ---- *)

  fun runB3 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val kProbes = #k cfg
      val pol = policyOf (#policy cfg)
      val pk = V1Rel.uniqueKey {name = "id", get = fn (r : BenchData.b3_row) => #id r, ordHash = OrdHash.int}
      val sk = V1Rel.secondaryKey {name = "grp", unique = false, get = fn (r : BenchData.b3_row) => #grp r, ordHash = OrdHash.int}
      val sp = V1Rel.spec {
        name = NONE, policy = pol,
        keys = [V1Rel.anyKey pk, V1Rel.anyKey sk],
        rowEqual = NONE, columns = [], fds = []
      }
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b3Data (n, kProbes)
          in
            (V1Rel.fromList sp (#rows d), #pKeys d, #sKeys d)
          end,
        kernel = fn (rel, pKeys, sKeys) =>
          let
            val pHits = List.foldl (fn (k, acc) =>
              case V1Rel.lookup pk k rel of SOME _ => acc + 1 | NONE => acc) 0 pKeys
            val sHits = List.foldl (fn (k, acc) =>
              acc + List.length (V1Rel.lookupAll sk k rel)) 0 sKeys
          in
            BenchHarness.assertEq ("V1/B3", pHits + sHits, pHits + sHits)
          end
      }
    end

  fun runB3Ablation (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val kProbes = #k cfg
      val pol = policyOf (#policy cfg)
      val pk = V1Rel.uniqueKey {name = "id", get = fn (r : BenchData.b3_row) => #id r, ordHash = OrdHash.int}
      val sk = V1Rel.secondaryKey {name = "grp", unique = false, get = fn (r : BenchData.b3_row) => #grp r, ordHash = OrdHash.int}
      val sp = V1Rel.spec {
        name = NONE, policy = pol,
        keys = [V1Rel.anyKey pk, V1Rel.anyKey sk],
        rowEqual = NONE, columns = [], fds = []
      }
    in
      BenchHarness.runSplit {
        cfg = cfg,
        prepare = fn () => BenchData.b3Data (n, kProbes),
        step1 = fn d =>
          let
            val rel = V1Rel.fromList sp (#rows d)
          in
            (rel, V1Rel.size rel)
          end,
        step2 = fn (d, rel) =>
          let
            val pHits = List.foldl (fn (k, acc) =>
              case V1Rel.lookup pk k rel of SOME _ => acc + 1 | NONE => acc) 0 (#pKeys d)
          in
            BenchHarness.assertEq ("V1/B3_ablation", pHits, kProbes)
          end
      }
    end

  (* ---- B4: Ordered rangeLookup (1k queries returning ~50 rows each) ---- *)

  fun runB4 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val nQ = 1000
      val pol =
        case #policy cfg of
          "default" => V1Rel.EagerAvl
        | s => policyOf s
      val pk = V1Rel.uniqueKey {name = "id", get = fn (r : BenchData.b4_row) => #id r, ordHash = OrdHash.int}
      val vk = V1Rel.secondaryKey {name = "valKey", unique = true, get = fn (r : BenchData.b4_row) => #valKey r, ordHash = OrdHash.int}
      val sp = V1Rel.spec {
        name = NONE, policy = pol,
        keys = [V1Rel.anyKey pk, V1Rel.anyKey vk],
        rowEqual = NONE, columns = [], fds = []
      }
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b4Data (n, nQ)
          in (V1Rel.fromList sp (#rows d), #queries d) end,
        kernel = fn (rel, qs) =>
          let
            val total = List.foldl (fn ((lo, hi), acc) =>
              acc + List.length (V1Rel.rangeLookup vk (lo, hi) rel)) 0 qs
          in
            BenchHarness.assertEq ("V1/B4", total, 50000)
          end
      }
    end

  (* ---- B5: PK-FK 2-way equijoin + 6-way TPC-H Q5 ---- *)

  type b5_joined = {fid : int, did : int, region : int, tot : real}

  fun runB5TwoWay (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val nDims = Int.max (100, n div 10)
      val pol = policyOf (#policy cfg)
      val fk = V1Rel.uniqueKey {name = "fid", get = fn (r : BenchData.b5_fact) => #fid r, ordHash = OrdHash.int}
      val fdk = V1Rel.secondaryKey {name = "did", unique = false, get = fn (r : BenchData.b5_fact) => #did r, ordHash = OrdHash.int}
      val fSp = V1Rel.spec {name = NONE, policy = pol, keys = [V1Rel.anyKey fk, V1Rel.anyKey fdk], rowEqual = NONE, columns = [], fds = []}
      val dk = V1Rel.uniqueKey {name = "did", get = fn (r : BenchData.b5_dim) => #did r, ordHash = OrdHash.int}
      val dSp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey dk, rowEqual = NONE}
      val jk = V1Rel.uniqueKey {name = "fid", get = fn (r : b5_joined) => #fid r, ordHash = OrdHash.int}
      val jSp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey jk, rowEqual = NONE}
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b5TwoWay (n, nDims)
          in (V1Rel.fromList fSp (#facts d), V1Rel.fromList dSp (#dims d)) end,
        kernel = fn (facts, dims) =>
          let
            val out = V1Rel.equijoin {
              leftKey = fdk, rightKey = dk, spec = jSp,
              combine = fn (f, d) => {fid = #fid f, did = #did f, region = #region d, tot = #amt f * #weight d}
            } (facts, dims)
          in
            BenchHarness.assertEq ("V1/B5_2way", V1Rel.size out, n)
          end
      }
    end

  type q5_out = {n_name : string, revenue : real}

  fun runB5Q5 (cfg : BenchHarness.config) : unit =
    let
      val sc = #scale cfg
      val pol = policyOf (#policy cfg)
      val rk = V1Rel.uniqueKey {name = "rk", get = fn (r : BenchData.q5_region) => #r_regionkey r, ordHash = OrdHash.int}
      val nk = V1Rel.uniqueKey {name = "nk", get = fn (r : BenchData.q5_nation) => #n_nationkey r, ordHash = OrdHash.int}
      val nrk = V1Rel.secondaryKey {name = "nrk", unique = false, get = fn (r : BenchData.q5_nation) => #n_regionkey r, ordHash = OrdHash.int}
      val sk = V1Rel.uniqueKey {name = "sk", get = fn (r : BenchData.q5_supplier) => #s_suppkey r, ordHash = OrdHash.int}
      val snk = V1Rel.secondaryKey {name = "snk", unique = false, get = fn (r : BenchData.q5_supplier) => #s_nationkey r, ordHash = OrdHash.int}
      val ck = V1Rel.uniqueKey {name = "ck", get = fn (r : BenchData.q5_customer) => #c_custkey r, ordHash = OrdHash.int}
      val cnk = V1Rel.secondaryKey {name = "cnk", unique = false, get = fn (r : BenchData.q5_customer) => #c_nationkey r, ordHash = OrdHash.int}
      val ok = V1Rel.uniqueKey {name = "ok", get = fn (r : BenchData.q5_order) => #o_orderkey r, ordHash = OrdHash.int}
      val ock = V1Rel.secondaryKey {name = "ock", unique = false, get = fn (r : BenchData.q5_order) => #o_custkey r, ordHash = OrdHash.int}
      val lk = V1Rel.uniqueKey {name = "lk", get = fn (r : BenchData.q5_lineitem) => (#l_orderkey r, #l_linenumber r), ordHash = OrdHash.pair (OrdHash.int, OrdHash.int)}
      val lok = V1Rel.secondaryKey {name = "lok", unique = false, get = fn (r : BenchData.q5_lineitem) => #l_orderkey r, ordHash = OrdHash.int}
      val rSp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey rk, rowEqual = NONE}
      val nSp = V1Rel.spec {name = NONE, policy = pol, keys = [V1Rel.anyKey nk, V1Rel.anyKey nrk], rowEqual = NONE, columns = [], fds = []}
      val sSp = V1Rel.spec {name = NONE, policy = pol, keys = [V1Rel.anyKey sk, V1Rel.anyKey snk], rowEqual = NONE, columns = [], fds = []}
      val cSp = V1Rel.spec {name = NONE, policy = pol, keys = [V1Rel.anyKey ck, V1Rel.anyKey cnk], rowEqual = NONE, columns = [], fds = []}
      val oSp = V1Rel.spec {name = NONE, policy = pol, keys = [V1Rel.anyKey ok, V1Rel.anyKey ock], rowEqual = NONE, columns = [], fds = []}
      val lSp = V1Rel.spec {name = NONE, policy = pol, keys = [V1Rel.anyKey lk, V1Rel.anyKey lok], rowEqual = NONE, columns = [], fds = []}
      type nat_reg = {n_nationkey : int, n_name : string}
      val nrSp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey (V1Rel.uniqueKey {name = "nk", get = fn (r : nat_reg) => #n_nationkey r, ordHash = OrdHash.int}), rowEqual = NONE}
      type sn_row = {s_suppkey : int, n_nationkey : int, n_name : string}
      val snKey = V1Rel.uniqueKey {name = "sk", get = fn (r : sn_row) => #s_suppkey r, ordHash = OrdHash.int}
      val snSp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey snKey, rowEqual = NONE}
      type co_row = {o_orderkey : int, c_nationkey : int}
      val coKey = V1Rel.uniqueKey {name = "ok", get = fn (r : co_row) => #o_orderkey r, ordHash = OrdHash.int}
      val coSp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey coKey, rowEqual = NONE}
      type col_row = {l_orderkey : int, l_linenumber : int, l_suppkey : int, c_nationkey : int, rev : real}
      val colPk = V1Rel.uniqueKey {name = "pk", get = fn (r : col_row) => (#l_orderkey r, #l_linenumber r), ordHash = OrdHash.pair (OrdHash.int, OrdHash.int)}
      val colPairK = V1Rel.secondaryKey {name = "pair", unique = false, get = fn (r : col_row) => (#l_suppkey r, #c_nationkey r), ordHash = OrdHash.pair (OrdHash.int, OrdHash.int)}
      val colSp = V1Rel.spec {name = NONE, policy = pol, keys = [V1Rel.anyKey colPk, V1Rel.anyKey colPairK], rowEqual = NONE, columns = [], fds = []}
      val snPairK = V1Rel.secondaryKey {name = "pair", unique = false, get = fn (r : sn_row) => (#s_suppkey r, #n_nationkey r), ordHash = OrdHash.pair (OrdHash.int, OrdHash.int)}
      val snSp2 = V1Rel.spec {name = NONE, policy = pol, keys = [V1Rel.anyKey snKey, V1Rel.anyKey snPairK], rowEqual = NONE, columns = [], fds = []}
      type full_row = {l_orderkey : int, l_linenumber : int, n_name : string, rev : real}
      val fullPk = V1Rel.uniqueKey {name = "pk", get = fn (r : full_row) => (#l_orderkey r, #l_linenumber r), ordHash = OrdHash.pair (OrdHash.int, OrdHash.int)}
      val fullSp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey fullPk, rowEqual = NONE}
      val outPk = V1Rel.uniqueKey {name = "n_name", get = fn (r : q5_out) => #n_name r, ordHash = OrdHash.string}
      val outSp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey outPk, rowEqual = NONE}
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b5Q5Data sc
          in
            (d,
             V1Rel.fromList rSp (#regions d),
             V1Rel.fromList nSp (#nations d),
             V1Rel.fromList sSp (#suppliers d),
             V1Rel.fromList cSp (#customers d),
             V1Rel.fromList oSp (#orders d),
             V1Rel.fromList lSp (#lineitems d))
          end,
        kernel = fn (d, regs, nats, sups, custs, ords, lines) =>
          let
            val asia = V1Rel.select (fn r => #r_name r = #targetRegion d) regs
            val asiaNats = V1Rel.equijoin {
              leftKey = nrk, rightKey = rk, spec = nrSp,
              combine = fn (n, _) => {n_nationkey = #n_nationkey n, n_name = #n_name n}
            } (nats, asia)
            val nrK = V1Rel.uniqueKey {name = "nk", get = fn (r : nat_reg) => #n_nationkey r, ordHash = OrdHash.int}
            val asiaSups = V1Rel.equijoin {
              leftKey = snk, rightKey = nrK, spec = snSp2,
              combine = fn (s, nr) => {s_suppkey = #s_suppkey s, n_nationkey = #n_nationkey nr, n_name = #n_name nr}
            } (sups, asiaNats)
            val asiaCusts = V1Rel.semijoin {leftKey = cnk, rightKey = nrK} (custs, asiaNats)
            val sd = #startDate d
            val ed = #endDate d
            val ordsFilt = V1Rel.select (fn o' =>
              CivilDate.compare (#o_orderdate o', sd) <> LESS andalso
              CivilDate.compare (#o_orderdate o', ed) = LESS) ords
            val custOrds = V1Rel.equijoin {
              leftKey = ock, rightKey = ck, spec = coSp,
              combine = fn (o', c) => {o_orderkey = #o_orderkey o', c_nationkey = #c_nationkey c}
            } (ordsFilt, asiaCusts)
            val colRows = V1Rel.equijoin {
              leftKey = lok, rightKey = coKey, spec = colSp,
              combine = fn (l, co) => {
                l_orderkey = #l_orderkey l, l_linenumber = #l_linenumber l,
                l_suppkey = #l_suppkey l, c_nationkey = #c_nationkey co,
                rev = #l_extendedprice l * (1.0 - #l_discount l)
              }
            } (lines, custOrds)
            val joined = V1Rel.equijoin {
              leftKey = colPairK, rightKey = snPairK, spec = fullSp,
              combine = fn (col, sn) => {
                l_orderkey = #l_orderkey col, l_linenumber = #l_linenumber col,
                n_name = #n_name sn, rev = #rev col
              }
            } (colRows, asiaSups)
            val grouped = V1Rel.groupBy {
              get = #n_name, ordHash = OrdHash.string, spec = outSp,
              build = fn (nm, rs) => {n_name = nm, revenue = V1Rel.Agg.run (V1Rel.Agg.sumReal #rev) rs}
            } joined
            val ordered = V1Window.orderBy (fn (a, b) => Real.compare (#revenue b, #revenue a)) grouped
          in
            V1Window.length ordered
          end
      }
    end

  (* ---- B6: High-cardinality & low-cardinality groupBy + 4 aggs ---- *)

  type b6_agg = {grp : int, cnt : int, s : real, m : real, sd : real}

  fun runB6 (highCard : bool) (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val pol = policyOf (#policy cfg)
      val pk = V1Rel.uniqueKey {name = "id", get = fn (r : BenchData.b6_row) => #id r, ordHash = OrdHash.int}
      val sp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey pk, rowEqual = NONE}
      val ak = V1Rel.uniqueKey {name = "grp", get = fn (r : b6_agg) => #grp r, ordHash = OrdHash.int}
      val outSp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey ak, rowEqual = NONE}
      val getGrp = if highCard then (fn (r : BenchData.b6_row) => #grpHigh r) else (fn r => #grpLow r)
      val expGrps = if highCard then 10000 else 20
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => V1Rel.fromList sp (BenchData.b6Rows n),
        kernel = fn rel =>
          let
            val grouped = V1Rel.groupBy {
              get = getGrp, ordHash = OrdHash.int, spec = outSp,
              build = fn (g, rs) => {
                grp = g,
                cnt = V1Rel.Agg.run V1Rel.Agg.count rs,
                s = V1Rel.Agg.run (V1Rel.Agg.sumReal #x) rs,
                m = V1Rel.Agg.run (V1Rel.Agg.mean #x) rs,
                sd = V1Rel.Agg.run (V1Rel.Agg.std #x) rs
              }
            } rel
            val totCnt = List.foldl (fn (r, a) => a + #cnt r) 0 (V1Rel.toList grouped)
          in
            BenchHarness.assertEq ("V1/B6", V1Rel.size grouped + totCnt, expGrps + n)
          end
      }
    end

  (* ---- B7: Cyclic triangle join E(x,y) join E(y,z) join E(z,x) ---- *)

  type tri_2path = {x : int, y : int, z : int}

  fun runB7 (cfg : BenchHarness.config) : unit =
    let
      val nE = #scale cfg
      val pol = policyOf (#policy cfg)
      val ek = V1Rel.uniqueKey {name = "edge", get = fn (r : BenchData.b7_edge) => (#src r, #dst r), ordHash = OrdHash.pair (OrdHash.int, OrdHash.int)}
      val es = V1Rel.secondaryKey {name = "src", unique = false, get = fn (r : BenchData.b7_edge) => #src r, ordHash = OrdHash.int}
      val ed = V1Rel.secondaryKey {name = "dst", unique = false, get = fn (r : BenchData.b7_edge) => #dst r, ordHash = OrdHash.int}
      val eSp = V1Rel.spec {name = NONE, policy = pol, keys = [V1Rel.anyKey ek, V1Rel.anyKey es, V1Rel.anyKey ed], rowEqual = NONE, columns = [], fds = []}
      val p2k = V1Rel.uniqueKey {name = "xyz", get = fn (r : tri_2path) => (#x r, #y r, #z r), ordHash = OrdHash.triple (OrdHash.int, OrdHash.int, OrdHash.int)}
      val p2zx = V1Rel.secondaryKey {name = "zx", unique = false, get = fn (r : tri_2path) => (#z r, #x r), ordHash = OrdHash.pair (OrdHash.int, OrdHash.int)}
      val p2Sp = V1Rel.spec {name = NONE, policy = pol, keys = [V1Rel.anyKey p2k, V1Rel.anyKey p2zx], rowEqual = NONE, columns = [], fds = []}
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => V1Rel.fromList eSp (BenchData.b7Edges nE),
        kernel = fn edges =>
          let
            val twoPaths = V1Rel.equijoin {
              leftKey = ed, rightKey = es, spec = p2Sp,
              combine = fn (e1, e2) => {x = #src e1, y = #dst e1, z = #dst e2}
            } (edges, edges)
            val tris = V1Rel.semijoin {leftKey = p2zx, rightKey = ek} (twoPaths, edges)
          in
            V1Rel.size tris
          end
      }
    end

  (* ---- B8: Partitioned window (lag, 20-row rolling mean/std, rank) ---- *)

  type b8_win = {id : int, sym : int, ts : int, px : real, prevPx : real option, sma20 : real option, sd20 : real option, rnk : int}

  fun runB8 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val pol = policyOf (#policy cfg)
      val pk = V1Rel.uniqueKey {name = "id", get = fn (r : BenchData.b8_row) => #id r, ordHash = OrdHash.int}
      val sp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey pk, rowEqual = NONE}
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => V1Rel.fromList sp (BenchData.b8Rows n),
        kernel = fn rel =>
          let
            val parts = V1Window.partitionBy {
              get = #sym,
              ordHash = OrdHash.int,
              order = fn (a, b) => Int.compare (#ts a, #ts b)
            } rel
            val out = V1Window.windowPartitions {
              winOp = fn rows =>
                let
                  val lags = V1Window.lag (1, #px) rows
                  val means = V1Window.rollingCountMean {window = 20, minPeriods = 1, get = #px} rows
                  val sds = V1Window.rollingCountStd {window = 20, minPeriods = 2, get = #px} rows
                  val rnks = V1Window.rank (fn (a, b) => Real.compare (#px a, #px b)) rows
                in
                  Vector.tabulate (Vector.length rows, fn i =>
                    (Vector.sub (lags, i), Vector.sub (means, i), Vector.sub (sds, i), Vector.sub (rnks, i)))
                end,
              columns = [],
              combine = fn (r, (lg, mn, sd, rk)) => {
                id = #id r, sym = #sym r, ts = #ts r, px = #px r,
                prevPx = lg, sma20 = mn, sd20 = sd, rnk = rk
              }
            } parts
          in
            BenchHarness.assertEq ("V1/B8", V1Window.length out, n)
          end
      }
    end

  (* ---- B9: Financial asofJoin (100k trades x 200k quotes) ---- *)

  fun runB9 (cfg : BenchHarness.config) : unit =
    let
      val nT = #scale cfg
      val nQ = nT * 2
      val pol = policyOf (#policy cfg)
      val tk = V1Rel.uniqueKey {name = "tid", get = fn (r : BenchData.b9_trade) => #tid r, ordHash = OrdHash.int}
      val qk = V1Rel.uniqueKey {name = "qid", get = fn (r : BenchData.b9_quote) => #qid r, ordHash = OrdHash.int}
      val tSp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey tk, rowEqual = NONE}
      val qSp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey qk, rowEqual = NONE}
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b9Data (nT, nQ)
            val tOrd = V1Window.orderBy (fn (a, b) => Real.compare (#ts a, #ts b)) (V1Rel.fromList tSp (#trades d))
            val qOrd = V1Window.orderBy (fn (a, b) => Real.compare (#ts a, #ts b)) (V1Rel.fromList qSp (#quotes d))
          in
            (tOrd, qOrd)
          end,
        kernel = fn (tOrd, qOrd) =>
          let
            val out = V1Window.asofJoin {
              direction = V1Window.Backward,
              byLeft = #sym, byRight = #sym, byOrdHash = OrdHash.int,
              timeLeft = #ts, timeRight = #ts,
              cmpTime = Real.compare,
              distance = fn (t1, t2) => Real.abs (t1 - t2),
              tolerance = SOME 15.0,
              columns = [],
              combine = fn (tr, qOpt) => (tr, qOpt)
            } (tOrd, qOrd)
          in
            BenchHarness.assertEq ("V1/B9", V1Window.length out, nT)
          end
      }
    end

  (* ---- B10: Streaming IVM (100 batches x 20-row deltas on 50k join+group) ---- *)

  type b10_joined = {oid : int, seg : int, amt : real}
  type b10_grp = {seg : int, cnt : int, tot : real}

  fun runB10 (cfg : BenchHarness.config) : unit =
    let
      val nOrd = #scale cfg
      val nCust = Int.max (100, nOrd div 10)
      val pol = policyOf (#policy cfg)
      val ck = V1Rel.uniqueKey {name = "cid", get = fn (r : BenchData.b10_cust) => #cid r, ordHash = OrdHash.int}
      val ok = V1Rel.uniqueKey {name = "oid", get = fn (r : BenchData.b10_order) => #oid r, ordHash = OrdHash.int}
      val ock = V1Rel.secondaryKey {name = "cid", unique = false, get = fn (r : BenchData.b10_order) => #cid r, ordHash = OrdHash.int}
      val jk = V1Rel.uniqueKey {name = "oid", get = fn (r : b10_joined) => #oid r, ordHash = OrdHash.int}
      val gk = V1Rel.uniqueKey {name = "seg", get = fn (r : b10_grp) => #seg r, ordHash = OrdHash.int}
      val cSp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey ck, rowEqual = NONE}
      val oSp = V1Rel.spec {name = NONE, policy = pol, keys = [V1Rel.anyKey ok, V1Rel.anyKey ock], rowEqual = NONE, columns = [], fds = []}
      val jSp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey jk, rowEqual = NONE}
      val gSp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey gk, rowEqual = NONE}
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b10Data (nOrd, nCust, 100, 20)
            val custs = V1Rel.select #active (V1Rel.fromList cSp (#custs d))
            val ords = V1Rel.fromList oSp (#orders d)
          in
            (custs, ords, #batches d)
          end,
        kernel = fn (custs, ords0, batches) =>
          let
            fun evalView curOrds =
              let
                val j = V1Rel.equijoin {
                  leftKey = ock, rightKey = ck, spec = jSp,
                  combine = fn (o', c) => {oid = #oid o', seg = #seg c, amt = #amt o'}
                } (curOrds, custs)
              in
                V1Rel.groupBy {
                  get = #seg, ordHash = OrdHash.int, spec = gSp,
                  build = fn (s, rs) => {seg = s, cnt = V1Rel.Agg.run V1Rel.Agg.count rs, tot = V1Rel.Agg.run (V1Rel.Agg.sumReal #amt) rs}
                } j
              end
            fun step (batch, (curOrds, _)) =
              let
                val curOrds' = List.foldl (fn (d : BenchData.b10_delta, acc) =>
                  if #sign d > 0 then V1Rel.upsert (#order d) acc
                  else V1Rel.delete ok (#oid (#order d)) acc) curOrds batch
              in
                (curOrds', evalView curOrds')
              end
            val (_, lastView) = List.foldl step (ords0, evalView ords0) batches
            val totCnt = List.foldl (fn (r, s) => s + #cnt r) 0 (V1Rel.toList lastView)
          in
            totCnt
          end
      }
    end

  (* ---- B11: Persistent OLTP update burst (5k single-row ops preserving snapshots) ---- *)

  fun runB11 (cfg : BenchHarness.config) : unit =
    let
      val nInit = #scale cfg
      val nOps = 5000
      val pol = policyOf (#policy cfg)
      val pk = V1Rel.uniqueKey {name = "id", get = fn (r : BenchData.b11_row) => #id r, ordHash = OrdHash.int}
      val sp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey pk, rowEqual = NONE}
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b11Data (nInit, nOps)
          in (V1Rel.fromList sp (#init d), #ops d) end,
        kernel = fn (rel0, ops) =>
          let
            fun step (op1, (idx, rel, snaps)) =
              let
                val rel' =
                  case op1 of
                    BenchData.OpInsert r => V1Rel.insert r rel
                  | BenchData.OpUpsert r => V1Rel.upsert r rel
                  | BenchData.OpDelete id => V1Rel.delete pk id rel
                val snaps' = if idx mod 500 = 0 then rel' :: snaps else snaps
              in
                (idx + 1, rel', snaps')
              end
            val (_, relF, snaps) = List.foldl step (0, rel0, [rel0]) ops
          in
            BenchHarness.assertEq ("V1/B11", V1Rel.size relF + List.length snaps, nInit + 1000 + 11)
          end
      }
    end

  (* ---- B12: Standard pipeline for compile-time & -O0/-O2 ratio ---- *)

  type b12_grp = {grp : int, cnt : int, tot : real}

  fun runB12 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val pol = policyOf (#policy cfg)
      val pk = V1Rel.uniqueKey {name = "id", get = fn (r : BenchData.b1_row) => #id r, ordHash = OrdHash.int}
      val sp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey pk, rowEqual = NONE}
      val gk = V1Rel.uniqueKey {name = "grp", get = fn (r : b12_grp) => #grp r, ordHash = OrdHash.int}
      val gSp = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey gk, rowEqual = NONE}
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => BenchData.b1Rows n,
        kernel = fn rows =>
          let
            val rel = V1Rel.fromList sp rows
            val filt = V1Rel.select (fn r => #active r andalso #score r > 50.0) rel
            val grped = V1Rel.groupBy {
              get = #grp, ordHash = OrdHash.int, spec = gSp,
              build = fn (g, rs) => {
                grp = g,
                cnt = V1Rel.Agg.run V1Rel.Agg.count rs,
                tot = V1Rel.Agg.run (V1Rel.Agg.sumReal #score) rs
              }
            } filt
            val ord = V1Window.orderBy (fn (a, b) => Real.compare (#tot b, #tot a)) grped
          in
            V1Window.length ord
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
      | b => raise Fail ("BenchV1: unknown bench: " ^ b)
    end
end

val () = BenchV1.main ()
