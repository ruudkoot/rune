(* Benchmark driver for V4 (Functorized Static-Schema + Semiring K-Relations & DBSP Z-sets)
   covering B1-B11. Pure 7-bit ASCII SML '97, zero _prim, no top-level open. *)
structure BenchV4 =
struct
  (* ---- OrdHash & Schema definitions ---- *)

  val b1Ord : BenchData.b1_row OrdHash.t =
    OrdHash.contramap
      (fn r => (#id r, (#grp r, #cat r), (#score r, #active r, #tag r)),
       fn r => Int.toString (#id r))
      (OrdHash.triple (OrdHash.int, OrdHash.pair (OrdHash.int, OrdHash.string),
        OrdHash.triple (OrdHash.realTotal, OrdHash.bool, OrdHash.string)))

  structure B1Schema : SCHEMA =
  struct
    type row = BenchData.b1_row
    type key_spec = row SchemaKey.key_spec
    val tableName = "b1"
    val rowOrd = b1Ord
    val columns = [("id", "int"), ("grp", "int"), ("cat", "string"), ("score", "real"), ("active", "bool"), ("tag", "string")]
    val keys = [SchemaKey.make {name = "id", get = #id, ord = OrdHash.int}]
    fun toCells r = [
      ParityHarness.CInt (IntInf.fromInt (#id r)),
      ParityHarness.CInt (IntInf.fromInt (#grp r)),
      ParityHarness.CStr (#cat r),
      ParityHarness.CReal (#score r),
      ParityHarness.CBool (#active r),
      ParityHarness.CStr (#tag r)
    ]
    fun fromCells [ParityHarness.CInt id, ParityHarness.CInt grp, ParityHarness.CStr cat,
                   ParityHarness.CReal sc, ParityHarness.CBool act, ParityHarness.CStr tag] =
          SOME {id = IntInf.toInt id, grp = IntInf.toInt grp, cat = cat, score = sc, active = act, tag = tag}
      | fromCells _ = NONE
  end
  structure B1Tbl = SchemaTableFn (structure Schema = B1Schema)

  val b2Ord : BenchData.b2_row OrdHash.t =
    OrdHash.contramap (fn r => #id r, fn r => Int.toString (#id r)) OrdHash.int

  type b2_out = {id : int, grp : int, bonus : real}
  val b2OutOrd : b2_out OrdHash.t =
    OrdHash.contramap (fn r => (#id r, #grp r, #bonus r), fn r => Int.toString (#id r))
      (OrdHash.triple (OrdHash.int, OrdHash.int, OrdHash.realTotal))

  val b3Ord : BenchData.b3_row OrdHash.t =
    OrdHash.contramap (fn r => (#id r, #grp r), fn r => Int.toString (#id r))
      (OrdHash.pair (OrdHash.int, OrdHash.int))

  structure B3Schema : SCHEMA =
  struct
    type row = BenchData.b3_row
    type key_spec = row SchemaKey.key_spec
    val tableName = "b3"
    val rowOrd = b3Ord
    val columns = [("id", "int"), ("grp", "int"), ("cat", "string"), ("score", "real")]
    val keys = [
      SchemaKey.make {name = "id", get = #id, ord = OrdHash.int},
      SchemaKey.make {name = "grp_id", get = fn r => (#grp r, #id r), ord = OrdHash.pair (OrdHash.int, OrdHash.int)}
    ]
    fun toCells _ = []
    fun fromCells _ = NONE
  end
  structure B3Tbl = SchemaTableFn (structure Schema = B3Schema)

  val b4Ord : BenchData.b4_row OrdHash.t =
    OrdHash.contramap (fn r => (#id r, #valKey r), fn r => Int.toString (#id r))
      (OrdHash.pair (OrdHash.int, OrdHash.int))

  structure B4Schema : SCHEMA =
  struct
    type row = BenchData.b4_row
    type key_spec = row SchemaKey.key_spec
    val tableName = "b4"
    val rowOrd = b4Ord
    val columns = [("id", "int"), ("valKey", "int"), ("score", "real")]
    val keys = [
      SchemaKey.make {name = "id", get = #id, ord = OrdHash.int},
      SchemaKey.make {name = "valKey", get = #valKey, ord = OrdHash.int}
    ]
    fun toCells _ = []
    fun fromCells _ = NONE
  end
  structure B4Tbl = SchemaTableFn (structure Schema = B4Schema)

  val b11Ord : BenchData.b11_row OrdHash.t =
    OrdHash.contramap (fn r => (#id r, #grp r, #score r), fn r => Int.toString (#id r))
      (OrdHash.triple (OrdHash.int, OrdHash.int, OrdHash.realTotal))

  structure B11Schema : SCHEMA =
  struct
    type row = BenchData.b11_row
    type key_spec = row SchemaKey.key_spec
    val tableName = "b11"
    val rowOrd = b11Ord
    val columns = [("id", "int"), ("grp", "int"), ("score", "real")]
    val keys = [SchemaKey.make {name = "id", get = #id, ord = OrdHash.int}]
    fun toCells _ = []
    fun fromCells _ = NONE
  end
  structure B11Tbl = SchemaTableFn (structure Schema = B11Schema)

  (* ---- B1: Bulk ingest ---- *)

  fun runB1List (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () => BenchData.b1Rows n,
        kernel = fn rows =>
          let val tbl = B1Tbl.fromList rows
          in BenchHarness.assertEq ("V4/B1_list", B1Tbl.size tbl, n) end
      }
    end

  fun parseBoolStr (s : string) : bool = (s = "true")
  fun parseIntStr (s : string) : int = Option.getOpt (Int.fromString s, 0)
  fun parseRealStr (s : string) : real = Option.getOpt (Real.fromString s, 0.0)

  fun runB1Csv (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () => BenchData.b1CsvString n,
        kernel = fn csv =>
          let
            val parsed = Csv.parseString Csv.defaultConfig csv
            val rows = List.map (fn fs =>
              case fs of
                [idS, grpS, catS, scS, actS, tagS] => {
                  id = parseIntStr idS,
                  grp = parseIntStr grpS,
                  cat = catS,
                  score = parseRealStr scS,
                  active = parseBoolStr actS,
                  tag = tagS
                }
              | _ => raise Fail "BenchV4/B1_csv: bad row") (#rows parsed)
            val tbl = B1Tbl.fromList rows
          in
            BenchHarness.assertEq ("V4/B1_csv", B1Tbl.size tbl, n)
          end
      }
    end

  (* ---- B2: Narrow scan + filter + derived column ---- *)

  fun runB2 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => BoolRel.fromList b2Ord (BenchData.b2Rows n),
        kernel = fn rel =>
          let
            val filt = BoolRel.select (fn r => #k1 r mod 10 = 0) rel
            val out = BoolRel.project b2OutOrd (fn r => {
              id = #id r, grp = #grp r, bonus = #c1 r * 1.15 + #c2 r * 0.25
            }) filt
          in
            BenchHarness.assertEq ("V4/B2", BoolRel.supportSize out, n div 10)
          end
      }
    end

  (* ---- B3: Keyed point lookup (AVL primary + composite secondary range) ---- *)

  fun runB3 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val kProbes = #k cfg
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b3Data (n, kProbes)
          in (B3Tbl.fromList (#rows d), #pKeys d, #sKeys d) end,
        kernel = fn (tbl, pKeys, sKeys) =>
          let
            val pHits = List.foldl (fn (k, acc) =>
              case B3Tbl.lookupKey "id" (fn r => Int.compare (#id r, k)) tbl of
                SOME _ => acc + 1
              | NONE => acc) 0 pKeys
            val sHits = List.foldl (fn (k, acc) =>
              let
                val rows = B3Tbl.rangeLookup "grp_id" (
                  fn r => Int.compare (#grp r, k),
                  fn r => Int.compare (#grp r, k)
                ) tbl
              in
                acc + List.length rows
              end) 0 sKeys
          in
            pHits + sHits
          end
      }
    end

  (* ---- B4: Ordered rangeLookup ---- *)

  fun runB4 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b4Data (n, 1000)
          in (B4Tbl.fromList (#rows d), #queries d) end,
        kernel = fn (tbl, qs) =>
          let
            val total = List.foldl (fn ((lo, hi), acc) =>
              acc + List.length (B4Tbl.rangeLookup "valKey" (
                fn r => Int.compare (#valKey r, lo),
                fn r => Int.compare (#valKey r, hi)
              ) tbl)) 0 qs
          in
            BenchHarness.assertEq ("V4/B4", total, 50000)
          end
      }
    end

  (* ---- B5: PK-FK 2-way equijoin + 6-way TPC-H Q5 ---- *)

  fun runB5TwoWay (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val nDims = Int.max (100, n div 10)
      val fOrd : BenchData.b5_fact OrdHash.t =
        OrdHash.contramap (fn r => #fid r, fn r => Int.toString (#fid r)) OrdHash.int
      val dOrd : BenchData.b5_dim OrdHash.t =
        OrdHash.contramap (fn r => #did r, fn r => Int.toString (#did r)) OrdHash.int
      val jOrd : {fid : int, did : int, region : int, tot : real} OrdHash.t =
        OrdHash.contramap (fn r => #fid r, fn r => Int.toString (#fid r)) OrdHash.int
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b5TwoWay (n, nDims)
          in (BoolRel.fromList fOrd (#facts d), BoolRel.fromList dOrd (#dims d)) end,
        kernel = fn (facts, dims) =>
          let
            val out = BoolRel.equijoin {
              leftKey = #did, rightKey = #did, keyOrd = OrdHash.int,
              combine = fn (f, d) => {fid = #fid f, did = #did f, region = #region d, tot = #amt f * #weight d},
              outOrd = jOrd
            } (facts, dims)
          in
            BenchHarness.assertEq ("V4/B5_2way", BoolRel.supportSize out, n)
          end
      }
    end

  fun runB5Q5 (cfg : BenchHarness.config) : unit =
    let
      val sc = #scale cfg
      val regOrd : BenchData.q5_region OrdHash.t = OrdHash.contramap (#r_regionkey, Int.toString o #r_regionkey) OrdHash.int
      val natOrd : BenchData.q5_nation OrdHash.t = OrdHash.contramap (#n_nationkey, Int.toString o #n_nationkey) OrdHash.int
      val supOrd : BenchData.q5_supplier OrdHash.t = OrdHash.contramap (#s_suppkey, Int.toString o #s_suppkey) OrdHash.int
      val custOrd : BenchData.q5_customer OrdHash.t = OrdHash.contramap (#c_custkey, Int.toString o #c_custkey) OrdHash.int
      val ordOrd : BenchData.q5_order OrdHash.t = OrdHash.contramap (#o_orderkey, Int.toString o #o_orderkey) OrdHash.int
      val lineOrd : BenchData.q5_lineitem OrdHash.t =
        OrdHash.contramap (fn r => (#l_orderkey r, #l_linenumber r), fn _ => "")
          (OrdHash.pair (OrdHash.int, OrdHash.int))
      val int2Ord = OrdHash.pair (OrdHash.int, OrdHash.int)
      val nrOrd : {n_nationkey : int, n_name : string} OrdHash.t =
        OrdHash.contramap (#n_nationkey, Int.toString o #n_nationkey) OrdHash.int
      val snOrd : {s_suppkey : int, n_nationkey : int, n_name : string} OrdHash.t =
        OrdHash.contramap (#s_suppkey, Int.toString o #s_suppkey) OrdHash.int
      val coOrd : {o_orderkey : int, c_nationkey : int} OrdHash.t =
        OrdHash.contramap (#o_orderkey, Int.toString o #o_orderkey) OrdHash.int
      val colOrd : {l_orderkey : int, l_linenumber : int, l_suppkey : int, c_nationkey : int, rev : real} OrdHash.t =
        OrdHash.contramap (fn r => (#l_orderkey r, #l_linenumber r), fn _ => "") int2Ord
      val fullOrd : {l_orderkey : int, l_linenumber : int, n_name : string, rev : real} OrdHash.t =
        OrdHash.contramap (fn r => (#l_orderkey r, #l_linenumber r), fn _ => "") int2Ord
      val outOrd : {n_name : string, revenue : real} OrdHash.t =
        OrdHash.contramap (#n_name, #n_name) OrdHash.string
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b5Q5Data sc
          in
            (d,
             BoolRel.fromList regOrd (#regions d),
             BoolRel.fromList natOrd (#nations d),
             BoolRel.fromList supOrd (#suppliers d),
             BoolRel.fromList custOrd (#customers d),
             BoolRel.fromList ordOrd (#orders d),
             BoolRel.fromList lineOrd (#lineitems d))
          end,
        kernel = fn (d, regs, nats, sups, custs, ords, lines) =>
          let
            val asia = BoolRel.select (fn r => #r_name r = #targetRegion d) regs
            val asiaNats = BoolRel.equijoin {
              leftKey = #n_regionkey, rightKey = #r_regionkey, keyOrd = OrdHash.int,
              combine = fn (n, _) => {n_nationkey = #n_nationkey n, n_name = #n_name n},
              outOrd = nrOrd
            } (nats, asia)
            val asiaSups = BoolRel.equijoin {
              leftKey = #s_nationkey, rightKey = #n_nationkey, keyOrd = OrdHash.int,
              combine = fn (s, nr) => {s_suppkey = #s_suppkey s, n_nationkey = #n_nationkey nr, n_name = #n_name nr},
              outOrd = snOrd
            } (sups, asiaNats)
            val sd = #startDate d
            val ed = #endDate d
            val ordsFilt = BoolRel.select (fn o' =>
              CivilDate.compare (#o_orderdate o', sd) <> LESS andalso
              CivilDate.compare (#o_orderdate o', ed) = LESS) ords
            val custOrds = BoolRel.equijoin {
              leftKey = #o_custkey, rightKey = #c_custkey, keyOrd = OrdHash.int,
              combine = fn (o', c) => {o_orderkey = #o_orderkey o', c_nationkey = #c_nationkey c},
              outOrd = coOrd
            } (ordsFilt, custs)
            val colR = BoolRel.equijoin {
              leftKey = #l_orderkey, rightKey = #o_orderkey, keyOrd = OrdHash.int,
              combine = fn (l, co) => {
                l_orderkey = #l_orderkey l, l_linenumber = #l_linenumber l,
                l_suppkey = #l_suppkey l, c_nationkey = #c_nationkey co,
                rev = #l_extendedprice l * (1.0 - #l_discount l)
              },
              outOrd = colOrd
            } (lines, custOrds)
            val joined = BoolRel.equijoin {
              leftKey = fn r => (#l_suppkey r, #c_nationkey r),
              rightKey = fn s => (#s_suppkey s, #n_nationkey s),
              keyOrd = int2Ord,
              combine = fn (col, sn) => {
                l_orderkey = #l_orderkey col, l_linenumber = #l_linenumber col,
                n_name = #n_name sn, rev = #rev col
              },
              outOrd = fullOrd
            } (colR, asiaSups)
            val grped = BoolRel.groupBy {
              key = #n_name, keyOrd = OrdHash.string,
              agg = fn (nm, rs) => {n_name = nm, revenue = V4Agg.sumReal #rev rs},
              outOrd = outOrd
            } joined
            val sorted = V4Window.orderBy (fn (a, b) => Real.compare (#revenue b, #revenue a)) (BoolRel.support grped)
          in
            List.length sorted
          end
      }
    end

  (* ---- B6: High/low cardinality groupBy + 4 aggs ---- *)

  fun runB6 (highCard : bool) (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val b6Ord : BenchData.b6_row OrdHash.t =
        OrdHash.contramap (fn r => #id r, Int.toString o #id) OrdHash.int
      val outOrd : {grp : int, cnt : int, s : real, m : real, sd : real} OrdHash.t =
        OrdHash.contramap (fn r => #grp r, Int.toString o #grp) OrdHash.int
      val getGrp = if highCard then (fn (r : BenchData.b6_row) => #grpHigh r) else (fn r => #grpLow r)
      val expGrps = if highCard then 10000 else 20
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => BoolRel.fromList b6Ord (BenchData.b6Rows n),
        kernel = fn rel =>
          let
            val grped = BoolRel.groupBy {
              key = getGrp, keyOrd = OrdHash.int,
              agg = fn (g, rs) => {
                grp = g,
                cnt = V4Agg.count rs,
                s = V4Agg.sumReal #x rs,
                m = V4Agg.mean #x rs,
                sd = V4Agg.std #x rs
              },
              outOrd = outOrd
            } rel
            val totCnt = List.foldl (fn (r, a) => a + #cnt r) 0 (BoolRel.support grped)
          in
            BenchHarness.assertEq ("V4/B6", BoolRel.supportSize grped + totCnt, expGrps + n)
          end
      }
    end

  (* ---- B7: Cyclic triangle join ---- *)

  fun runB7 (cfg : BenchHarness.config) : unit =
    let
      val nE = #scale cfg
      val int2Ord = OrdHash.pair (OrdHash.int, OrdHash.int)
      val int3Ord = OrdHash.triple (OrdHash.int, OrdHash.int, OrdHash.int)
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          BoolRel.fromList int2Ord (List.map (fn e => (#src e, #dst e)) (BenchData.b7Edges nE)),
        kernel = fn edges =>
          let
            val twoPaths = BoolRel.equijoin {
              leftKey = #2, rightKey = #1, keyOrd = OrdHash.int,
              combine = fn ((x, y), (_, z)) => (x, y, z),
              outOrd = int3Ord
            } (edges, edges)
            val tris = BoolRel.semijoin {
              leftKey = fn (x, _, z) => (z, x),
              rightKey = fn e => e,
              keyOrd = int2Ord
            } (twoPaths, edges)
          in
            BoolRel.supportSize tris
          end
      }
    end

  (* ---- B8: Partitioned window ---- *)

  fun runB8 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val b8Ord : BenchData.b8_row OrdHash.t =
        OrdHash.contramap (fn r => #id r, Int.toString o #id) OrdHash.int
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => BoolRel.fromList b8Ord (BenchData.b8Rows n),
        kernel = fn rel =>
          let
            val ordered = V4Window.orderBy (fn (a, b) =>
              case Int.compare (#sym a, #sym b) of
                EQUAL => Int.compare (#ts a, #ts b)
              | ord => ord) (BoolRel.support rel)
            val lags = V4Window.lag {partitionBy = #sym, partOrd = OrdHash.int, offset = 1, get = #px} ordered
            val means = V4Window.rollingCount {partitionBy = #sym, partOrd = OrdHash.int, window = 20, minPeriods = 1, agg = V4Window.RollMean, get = #px} ordered
            val sds = V4Window.rollingCount {partitionBy = #sym, partOrd = OrdHash.int, window = 20, minPeriods = 2, agg = V4Window.RollStd, get = #px} ordered
            val rankOrd = V4Window.orderBy (fn (a, b) =>
              case Int.compare (#sym a, #sym b) of
                EQUAL => Real.compare (#px a, #px b)
              | ord => ord) (BoolRel.support rel)
            val rnks = V4Window.rank {partitionBy = #sym, partOrd = OrdHash.int, orderBy = fn (a, b) => Real.compare (#px a, #px b)} rankOrd
            val _ = (lags, means, sds)
          in
            BenchHarness.assertEq ("V4/B8", List.length rnks, n)
          end
      }
    end

  (* ---- B9: Financial asofJoin ---- *)

  fun runB9 (cfg : BenchHarness.config) : unit =
    let
      val nT = #scale cfg
      val nQ = nT * 2
      val tOrd : BenchData.b9_trade OrdHash.t = OrdHash.contramap (fn r => #tid r, Int.toString o #tid) OrdHash.int
      val qOrd : BenchData.b9_quote OrdHash.t = OrdHash.contramap (fn r => #qid r, Int.toString o #qid) OrdHash.int
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b9Data (nT, nQ)
            val trades = V4Window.orderBy (fn (a, b) => Real.compare (#ts a, #ts b)) (BoolRel.support (BoolRel.fromList tOrd (#trades d)))
            val quotes = V4Window.orderBy (fn (a, b) => Real.compare (#ts a, #ts b)) (BoolRel.support (BoolRel.fromList qOrd (#quotes d)))
          in
            (trades, quotes)
          end,
        kernel = fn (trades, quotes) =>
          let
            val out = V4Window.asofJoin {
              leftPart = #sym, rightPart = #sym, partOrd = OrdHash.int,
              leftTime = #ts, rightTime = #ts,
              direction = V4Window.AsofBackward,
              tolerance = SOME 15.0,
              combine = fn (t, qOpt) => (t, qOpt)
            } (trades, quotes)
          in
            BenchHarness.assertEq ("V4/B9", List.length out, nT)
          end
      }
    end

  (* ---- B10: Streaming IVM (DBSP ZRel incremental!) ---- *)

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
            val custs = ZRel.select (fn c => #active c) (ZRel.fromList cOrd (#custs d))
            val ords0 = ZRel.fromList oOrd (#orders d)
          in
            (custs, ords0, #batches d)
          end,
        kernel = fn (custs, ords0, batches) =>
          let
            val emptyCustDelta = ZRel.empty cOrd
            val (jSt0, view0) = ZRel.initJoin {
              leftKey = #cid, rightKey = #cid, keyOrd = OrdHash.int,
              combine = fn (o', c) => {oid = #oid o', seg = #seg c, amt = #amt o'},
              outOrd = vOrd
            } (ords0, custs)
            val (cntSt0, cntRel0) = ZRel.initGroupSum {
              key = #seg, keyOrd = OrdHash.int,
              value = fn _ => 1,
              combine = fn (s, c) => (s, c),
              outOrd = segIntOrd
            } view0
            val (amtSt0, amtRel0) = ZRel.initGroupSumReal {
              key = #seg, keyOrd = OrdHash.int,
              value = #amt,
              combine = fn (s, x) => (s, x),
              outOrd = segRealOrd
            } view0
            fun step (batch, (jSt, cSt, aSt, cRel, aRel)) =
              let
                val dOrd = ZRel.fromWeightedList oOrd
                  (List.map (fn d : BenchData.b10_delta => (#order d, #sign d)) batch)
                val (jSt', dView) = ZRel.stepJoin (jSt, dOrd, emptyCustDelta)
                val (cSt', dCnt) = ZRel.groupSumDelta (cSt, dView)
                val (aSt', dAmt) = ZRel.groupSumRealDelta (aSt, dView)
              in
                (jSt', cSt', aSt', ZRel.add (cRel, dCnt), ZRel.add (aRel, dAmt))
              end
            val (_, _, _, finalCnt, _) = List.foldl step (jSt0, cntSt0, amtSt0, cntRel0, amtRel0) batches
          in
            ZRel.foldl (fn ((_, c), w, acc) => acc + w * c) 0 finalCnt
          end
      }
    end

  (* ---- B11: Persistent OLTP update burst ---- *)

  fun runB11 (cfg : BenchHarness.config) : unit =
    let
      val nInit = #scale cfg
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b11Data (nInit, 5000)
          in (B11Tbl.fromList (#init d), #ops d) end,
        kernel = fn (tbl0, ops) =>
          let
            fun step (op1, (idx, tbl, snaps)) =
              let
                val tbl' =
                  case op1 of
                    BenchData.OpInsert r => B11Tbl.insert (r, tbl)
                  | BenchData.OpUpsert r => B11Tbl.upsert (r, tbl)
                  | BenchData.OpDelete id =>
                      (case B11Tbl.lookupKey "id" (fn r => Int.compare (#id r, id)) tbl of
                         SOME row => B11Tbl.delete (row, tbl)
                       | NONE => tbl)
                val snaps' = if idx mod 500 = 0 then tbl' :: snaps else snaps
              in
                (idx + 1, tbl', snaps')
              end
            val (_, tblF, snaps) = List.foldl step (0, tbl0, [tbl0]) ops
          in
            BenchHarness.assertEq ("V4/B11", B11Tbl.size tblF + List.length snaps, nInit + 1000 + 11)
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
      | b => raise Fail ("BenchV4: unknown bench: " ^ b)
    end
end

val () = BenchV4.main ()
