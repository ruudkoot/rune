(* Benchmark driver for V5 (WCOJ / Leapfrog Triejoin & CSR TrieRel) covering B1-B11.
   Pure 7-bit ASCII SML '97, zero _prim, no top-level open. *)
structure BenchV5 =
struct
  fun i2c (n : int) : V5.cell = V5.CInt (IntInf.fromInt n)
  fun c2i (V5.CInt n) : int = IntInf.toInt n
    | c2i c = raise Fail ("BenchV5: expected CInt, got " ^ V5.showCell c)
  fun c2r (V5.CReal x) : real = x
    | c2r (V5.CInt n) : real = Real.fromLargeInt n
    | c2r c = raise Fail ("BenchV5: expected CReal, got " ^ V5.showCell c)

  (* ---- B1: Bulk ingest ---- *)

  val b1Codec : BenchData.b1_row V5.codec = {
    columns = [("id", "int"), ("grp", "int"), ("cat", "string"), ("score", "real"), ("active", "bool"), ("tag", "string")],
    encode = fn r => [i2c (#id r), i2c (#grp r), V5.CStr (#cat r), V5.CReal (#score r), V5.CBool (#active r), V5.CStr (#tag r)],
    decode = fn [V5.CInt id, V5.CInt grp, V5.CStr cat, V5.CReal sc, V5.CBool act, V5.CStr tag] =>
                  {id = IntInf.toInt id, grp = IntInf.toInt grp, cat = cat, score = sc, active = act, tag = tag}
              | _ => raise Fail "BenchV5/B1: bad row"
  }

  fun runB1List (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () => BenchData.b1Rows n,
        kernel = fn rows =>
          let val rel = V5.fromList {codec = b1Codec, keys = [["id"]], nanPolicy = V5.TotalOrder} rows
          in BenchHarness.assertEq ("V5/B1_list", V5.size rel, n) end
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
          let val rel = V5.fromCsvString Csv.defaultConfig csv
          in BenchHarness.assertEq ("V5/B1_csv", V5.size rel, n) end
      }
    end

  (* ---- B2: Narrow scan + filter + derived column ---- *)

  val b2Codec : BenchData.b2_row V5.codec = {
    columns = [
      ("id", "int"), ("k1", "int"), ("k2", "int"), ("grp", "int"),
      ("c1", "real"), ("c2", "real"), ("c3", "real"), ("c4", "real"),
      ("s1", "string"), ("s2", "string"), ("s3", "string"), ("flag", "bool")
    ],
    encode = fn r => [
      i2c (#id r), i2c (#k1 r), i2c (#k2 r), i2c (#grp r),
      V5.CReal (#c1 r), V5.CReal (#c2 r), V5.CReal (#c3 r), V5.CReal (#c4 r),
      V5.CStr (#s1 r), V5.CStr (#s2 r), V5.CStr (#s3 r), V5.CBool (#flag r)
    ],
    decode = fn [a, b, c, d, e, f, g, h, i, j, k, l] => {
      id = c2i a, k1 = c2i b, k2 = c2i c, grp = c2i d,
      c1 = c2r e, c2 = c2r f, c3 = c2r g, c4 = c2r h,
      s1 = case i of V5.CStr s => s | _ => "",
      s2 = case j of V5.CStr s => s | _ => "",
      s3 = case k of V5.CStr s => s | _ => "",
      flag = case l of V5.CBool fl => fl | _ => false
    } | _ => raise Fail "BenchV5/B2: bad row"
  }

  val b2OutCodec : {id : int, grp : int, bonus : real} V5.codec = {
    columns = [("id", "int"), ("grp", "int"), ("bonus", "real")],
    encode = fn r => [i2c (#id r), i2c (#grp r), V5.CReal (#bonus r)],
    decode = fn [a, b, c] => {id = c2i a, grp = c2i b, bonus = c2r c}
              | _ => raise Fail "BenchV5/B2_out: bad row"
  }

  fun runB2 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => V5.fromList {codec = b2Codec, keys = [["id"]], nanPolicy = V5.TotalOrder} (BenchData.b2Rows n),
        kernel = fn rel =>
          let
            val filt = V5.select (fn r => #k1 r mod 10 = 0) rel
            val out = V5.extend {
              newCols = [("bonus", "real")],
              codec = b2OutCodec,
              mapRow = fn r => {id = #id r, grp = #grp r, bonus = #c1 r * 1.15 + #c2 r * 0.25},
              keys = [["id"]]
            } filt
          in
            BenchHarness.assertEq ("V5/B2", V5.size out, n div 10)
          end
      }
    end

  (* ---- B3: Keyed point lookup + Index ablation ---- *)

  val b3Codec : BenchData.b3_row V5.codec = {
    columns = [("id", "int"), ("grp", "int"), ("cat", "string"), ("score", "real")],
    encode = fn r => [i2c (#id r), i2c (#grp r), V5.CStr (#cat r), V5.CReal (#score r)],
    decode = fn [a, b, V5.CStr cat, d] => {id = c2i a, grp = c2i b, cat = cat, score = c2r d}
              | _ => raise Fail "BenchV5/B3: bad row"
  }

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
            val rel = V5.fromList {codec = b3Codec, keys = [["id"]], nanPolicy = V5.TotalOrder} (#rows d)
          in
            (rel, #pKeys d, #sKeys d)
          end,
        kernel = fn (rel, pKeys, sKeys) =>
          let
            val pHits = List.foldl (fn (k, acc) =>
              case V5.lookupOne ["id"] [i2c k] rel of SOME _ => acc + 1 | NONE => acc) 0 pKeys
            val sHits = List.foldl (fn (k, acc) =>
              acc + List.length (V5.lookup ["grp"] [i2c k] rel)) 0 sKeys
          in
            pHits + sHits
          end
      }
    end

  fun runB3Ablation (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val kProbes = #k cfg
    in
      BenchHarness.runSplit {
        cfg = cfg,
        prepare = fn () => BenchData.b3Data (n, kProbes),
        step1 = fn d =>
          let val rel = V5.fromList {codec = b3Codec, keys = [["id"]], nanPolicy = V5.TotalOrder} (#rows d)
          in (rel, V5.size rel) end,
        step2 = fn (d, rel) =>
          let
            val pHits = List.foldl (fn (k, acc) =>
              case V5.lookupOne ["id"] [i2c k] rel of SOME _ => acc + 1 | NONE => acc) 0 (#pKeys d)
          in
            BenchHarness.assertEq ("V5/B3_ablation", pHits, kProbes)
          end
      }
    end

  (* ---- B4: Ordered rangeLookup ---- *)

  val b4Codec : BenchData.b4_row V5.codec = {
    columns = [("id", "int"), ("valKey", "int"), ("score", "real")],
    encode = fn r => [i2c (#id r), i2c (#valKey r), V5.CReal (#score r)],
    decode = fn [a, b, c] => {id = c2i a, valKey = c2i b, score = c2r c}
              | _ => raise Fail "BenchV5/B4: bad row"
  }

  fun runB4 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b4Data (n, 1000)
            val rel = V5.fromList {codec = b4Codec, keys = [["id"]], nanPolicy = V5.TotalOrder} (#rows d)
          in
            (rel, #queries d)
          end,
        kernel = fn (rel, qs) =>
          let
            val total = List.foldl (fn ((lo, hi), acc) =>
              acc + List.length (V5.rangeLookup "valKey" (i2c lo, i2c hi) rel)) 0 qs
          in
            BenchHarness.assertEq ("V5/B4", total, 50000)
          end
      }
    end

  (* ---- B5: PK-FK 2-way equijoin + 6-way TPC-H Q5 ---- *)

  fun runB5TwoWay (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val nDims = Int.max (100, n div 10)
      val fCodec : BenchData.b5_fact V5.codec = {
        columns = [("fid", "int"), ("did", "int"), ("amt", "real")],
        encode = fn r => [i2c (#fid r), i2c (#did r), V5.CReal (#amt r)],
        decode = fn [a, b, c] => {fid = c2i a, did = c2i b, amt = c2r c} | _ => raise Fail "bad"
      }
      val dCodec : BenchData.b5_dim V5.codec = {
        columns = [("did", "int"), ("region", "int"), ("weight", "real")],
        encode = fn r => [i2c (#did r), i2c (#region r), V5.CReal (#weight r)],
        decode = fn [a, b, c] => {did = c2i a, region = c2i b, weight = c2r c} | _ => raise Fail "bad"
      }
      val jCodec : {fid : int, did : int, region : int, tot : real} V5.codec = {
        columns = [("fid", "int"), ("did", "int"), ("region", "int"), ("tot", "real")],
        encode = fn r => [i2c (#fid r), i2c (#did r), i2c (#region r), V5.CReal (#tot r)],
        decode = fn [a, b, c, d] => {fid = c2i a, did = c2i b, region = c2i c, tot = c2r d} | _ => raise Fail "bad"
      }
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b5TwoWay (n, nDims)
            val facts = V5.fromList {codec = fCodec, keys = [["fid"]], nanPolicy = V5.TotalOrder} (#facts d)
            val dims = V5.fromList {codec = dCodec, keys = [["did"]], nanPolicy = V5.TotalOrder} (#dims d)
          in
            (facts, dims)
          end,
        kernel = fn (facts, dims) =>
          let
            val out = V5.equijoin {
              leftCols = ["did"], rightCols = ["did"],
              codec = jCodec,
              combine = fn (f, d) => {fid = #fid f, did = #did f, region = #region d, tot = #amt f * #weight d},
              keys = [["fid"]]
            } (facts, dims)
          in
            BenchHarness.assertEq ("V5/B5_2way", V5.size out, n)
          end
      }
    end

  fun runB5Q5 (cfg : BenchHarness.config) : unit =
    let
      val sc = #scale cfg
      val rCodec : BenchData.q5_region V5.codec = {
        columns = [("r_regionkey", "int"), ("r_name", "string")],
        encode = fn r => [i2c (#r_regionkey r), V5.CStr (#r_name r)],
        decode = fn [a, V5.CStr s] => {r_regionkey = c2i a, r_name = s} | _ => raise Fail "bad"
      }
      val nCodec : BenchData.q5_nation V5.codec = {
        columns = [("n_nationkey", "int"), ("n_name", "string"), ("n_regionkey", "int")],
        encode = fn r => [i2c (#n_nationkey r), V5.CStr (#n_name r), i2c (#n_regionkey r)],
        decode = fn [a, V5.CStr s, b] => {n_nationkey = c2i a, n_name = s, n_regionkey = c2i b} | _ => raise Fail "bad"
      }
      val sCodec : BenchData.q5_supplier V5.codec = {
        columns = [("s_suppkey", "int"), ("s_name", "string"), ("s_nationkey", "int"), ("s_acctbal", "real")],
        encode = fn r => [i2c (#s_suppkey r), V5.CStr (#s_name r), i2c (#s_nationkey r), V5.CReal (#s_acctbal r)],
        decode = fn [a, V5.CStr nm, b, c] => {s_suppkey = c2i a, s_name = nm, s_nationkey = c2i b, s_acctbal = c2r c} | _ => raise Fail "bad"
      }
      val cCodec : BenchData.q5_customer V5.codec = {
        columns = [("c_custkey", "int"), ("c_name", "string"), ("c_nationkey", "int"), ("c_mktsegment", "string")],
        encode = fn r => [i2c (#c_custkey r), V5.CStr (#c_name r), i2c (#c_nationkey r), V5.CStr (#c_mktsegment r)],
        decode = fn [a, V5.CStr nm, b, V5.CStr sg] => {c_custkey = c2i a, c_name = nm, c_nationkey = c2i b, c_mktsegment = sg} | _ => raise Fail "bad"
      }
      val oCodec : BenchData.q5_order V5.codec = {
        columns = [("o_orderkey", "int"), ("o_custkey", "int"), ("o_orderdate", "date")],
        encode = fn r => [i2c (#o_orderkey r), i2c (#o_custkey r), V5.CDate (CivilDate.toRataDie (#o_orderdate r))],
        decode = fn [a, b, V5.CDate d] => {o_orderkey = c2i a, o_custkey = c2i b, o_orderdate = CivilDate.fromRataDie d} | _ => raise Fail "bad"
      }
      val lCodec : BenchData.q5_lineitem V5.codec = {
        columns = [("l_orderkey", "int"), ("l_suppkey", "int"), ("l_linenumber", "int"), ("l_extendedprice", "real"), ("l_discount", "real")],
        encode = fn r => [i2c (#l_orderkey r), i2c (#l_suppkey r), i2c (#l_linenumber r), V5.CReal (#l_extendedprice r), V5.CReal (#l_discount r)],
        decode = fn [a, b, c, d, e] => {l_orderkey = c2i a, l_suppkey = c2i b, l_linenumber = c2i c, l_extendedprice = c2r d, l_discount = c2r e} | _ => raise Fail "bad"
      }
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b5Q5Data sc
          in
            (d,
             V5.fromList {codec = rCodec, keys = [["r_regionkey"]], nanPolicy = V5.TotalOrder} (#regions d),
             V5.fromList {codec = nCodec, keys = [["n_nationkey"]], nanPolicy = V5.TotalOrder} (#nations d),
             V5.fromList {codec = sCodec, keys = [["s_suppkey"]], nanPolicy = V5.TotalOrder} (#suppliers d),
             V5.fromList {codec = cCodec, keys = [["c_custkey"]], nanPolicy = V5.TotalOrder} (#customers d),
             V5.fromList {codec = oCodec, keys = [["o_orderkey"]], nanPolicy = V5.TotalOrder} (#orders d),
             V5.fromList {codec = lCodec, keys = [["l_orderkey", "l_linenumber"]], nanPolicy = V5.TotalOrder} (#lineitems d))
          end,
        kernel = fn (d, regs, nats, sups, custs, ords, lines) =>
          let
            val asia = V5.select (fn r => #r_name r = #targetRegion d) regs
            val asiaNats = V5.equijoin {
              leftCols = ["n_regionkey"], rightCols = ["r_regionkey"],
              codec = V5.rowCodec [("n_nationkey", "int"), ("n_name", "string")],
              combine = fn (n, _) => [i2c (#n_nationkey n), V5.CStr (#n_name n)],
              keys = [["n_nationkey"]]
            } (nats, asia)
            val asiaSups = V5.equijoin {
              leftCols = ["s_nationkey"], rightCols = ["n_nationkey"],
              codec = V5.rowCodec [("s_suppkey", "int"), ("s_nationkey", "int"), ("n_name", "string")],
              combine = fn (s, nr) => [i2c (#s_suppkey s), i2c (#s_nationkey s), List.nth (nr, 1)],
              keys = [["s_suppkey"]]
            } (sups, asiaNats)
            val sd = #startDate d
            val ed = #endDate d
            val ordsFilt = V5.select (fn o' =>
              CivilDate.compare (#o_orderdate o', sd) <> LESS andalso
              CivilDate.compare (#o_orderdate o', ed) = LESS) ords
            val custOrds = V5.equijoin {
              leftCols = ["o_custkey"], rightCols = ["c_custkey"],
              codec = V5.rowCodec [("o_orderkey", "int"), ("c_nationkey", "int")],
              combine = fn (o', c) => [i2c (#o_orderkey o'), i2c (#c_nationkey c)],
              keys = [["o_orderkey"]]
            } (ordsFilt, custs)
            val coLines = V5.equijoin {
              leftCols = ["l_orderkey"], rightCols = ["o_orderkey"],
              codec = V5.rowCodec [("l_orderkey", "int"), ("l_linenumber", "int"), ("l_suppkey", "int"), ("c_nationkey", "int"), ("rev", "real")],
              combine = fn (l, co) => [i2c (#l_orderkey l), i2c (#l_linenumber l), i2c (#l_suppkey l), List.nth (co, 1), V5.CReal (#l_extendedprice l * (1.0 - #l_discount l))],
              keys = [["l_orderkey", "l_linenumber"]]
            } (lines, custOrds)
            val joined = V5.equijoin {
              leftCols = ["l_suppkey", "c_nationkey"],
              rightCols = ["s_suppkey", "s_nationkey"],
              codec = V5.rowCodec [("l_orderkey", "int"), ("l_linenumber", "int"), ("n_name", "string"), ("rev", "real")],
              combine = fn (col, sn) => [List.nth (col, 0), List.nth (col, 1), List.nth (sn, 2), List.nth (col, 4)],
              keys = [["l_orderkey", "l_linenumber"]]
            } (coLines, asiaSups)
            val grped = V5.groupByAggs ["n_name"] [("revenue", V5.AggSum "rev")] joined
            val ord = V5.orderByCols [("revenue", false)] grped
          in
            V5.orderedSize ord
          end
      }
    end

  (* ---- B6: High/low cardinality groupBy + 4 aggs ---- *)

  fun runB6 (highCard : bool) (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val getGrp = if highCard then (fn (r : BenchData.b6_row) => #grpHigh r) else (fn r => #grpLow r)
      val expGrps = if highCard then 10000 else 20
      val codec : BenchData.b6_row V5.codec = {
        columns = [("id", "int"), ("grp", "int"), ("x", "real")],
        encode = fn r => [i2c (#id r), i2c (getGrp r), V5.CReal (#x r)],
        decode = fn [a, b, c] => {id = c2i a, grpLow = c2i b, grpHigh = c2i b, x = c2r c} | _ => raise Fail "bad"
      }
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => V5.fromList {codec = codec, keys = [["id"]], nanPolicy = V5.TotalOrder} (BenchData.b6Rows n),
        kernel = fn rel =>
          let
            val grped = V5.groupByAggs ["grp"] [
              ("cnt", V5.AggCount), ("s", V5.AggSum "x"),
              ("m", V5.AggMean "x"), ("sd", V5.AggStd "x")
            ] rel
            val totCnt = List.foldl (fn (row, a) =>
              case row of [_, c, _, _, _] => a + c2i c | _ => a) 0 (V5.toRows grped)
          in
            BenchHarness.assertEq ("V5/B6", V5.size grped + totCnt, expGrps + n)
          end
      }
    end

  (* ---- B7: Cyclic triangle join via unboxed Lftj.wcoj! ---- *)

  fun runB7 (cfg : BenchHarness.config) : unit =
    let
      val nE = #scale cfg
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          Lftj.fromPairs OrdHash.int ("u", "v")
            (List.map (fn e => (#src e, #dst e)) (BenchData.b7Edges nE)),
        kernel = fn eTrie =>
          let
            val tris = Lftj.wcoj {
              vars = ["x", "y", "z"],
              atoms = [
                Lftj.atom (eTrie, ["x", "y"]),
                Lftj.atom (eTrie, ["y", "z"]),
                Lftj.atom (eTrie, ["z", "x"])
              ]
            }
          in
            TrieRel.size tris
          end
      }
    end

  (* ---- B8: Partitioned window ---- *)

  val b8Codec : BenchData.b8_row V5.codec = {
    columns = [("id", "int"), ("sym", "int"), ("ts", "int"), ("px", "real")],
    encode = fn r => [i2c (#id r), i2c (#sym r), i2c (#ts r), V5.CReal (#px r)],
    decode = fn [a, b, c, d] => {id = c2i a, sym = c2i b, ts = c2i c, px = c2r d} | _ => raise Fail "bad"
  }

  fun runB8 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          V5.orderByCols [("sym", true), ("ts", true)]
            (V5.fromList {codec = b8Codec, keys = [["id"]], nanPolicy = V5.TotalOrder} (BenchData.b8Rows n)),
        kernel = fn ord =>
          let
            val w1 = V5.window {
              partitionBy = ["sym"],
              orderBy = [("ts", true)],
              specs = [
                ("prevPx", V5.WinLag {col = "px", offset = 1, default = V5.CNull}),
                ("sma20", V5.WinRollingCount {col = "px", window = 20, stat = "mean"}),
                ("sd20", V5.WinRollingCount {col = "px", window = 20, stat = "std"})
              ]
            } ord
            val w2 = V5.window {
              partitionBy = ["sym"],
              orderBy = [("px", true)],
              specs = [("rnk", V5.WinRank "px")]
            } w1
          in
            BenchHarness.assertEq ("V5/B8", V5.orderedSize w2, n)
          end
      }
    end

  (* ---- B9: Financial asofJoin ---- *)

  fun runB9 (cfg : BenchHarness.config) : unit =
    let
      val nT = #scale cfg
      val nQ = nT * 2
      val tCodec : BenchData.b9_trade V5.codec = {
        columns = [("tid", "int"), ("sym", "int"), ("ts", "real"), ("qty", "real")],
        encode = fn r => [i2c (#tid r), i2c (#sym r), V5.CReal (#ts r), V5.CReal (#qty r)],
        decode = fn [a, b, c, d] => {tid = c2i a, sym = c2i b, ts = c2r c, qty = c2r d} | _ => raise Fail "bad"
      }
      val qCodec : BenchData.b9_quote V5.codec = {
        columns = [("qid", "int"), ("sym", "int"), ("ts", "real"), ("bid", "real")],
        encode = fn r => [i2c (#qid r), i2c (#sym r), V5.CReal (#ts r), V5.CReal (#bid r)],
        decode = fn [a, b, c, d] => {qid = c2i a, sym = c2i b, ts = c2r c, bid = c2r d} | _ => raise Fail "bad"
      }
      val outCodec : (BenchData.b9_trade * BenchData.b9_quote option) V5.codec = {
        columns = [("tid", "int"), ("sym", "int"), ("ts", "real"), ("bid", "real")],
        encode = fn (t, qOpt) => [i2c (#tid t), i2c (#sym t), V5.CReal (#ts t),
          case qOpt of NONE => V5.CNull | SOME q => V5.CReal (#bid q)],
        decode = fn _ => raise Fail "unused"
      }
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b9Data (nT, nQ)
            val tOrd = V5.orderBy (fn (a, b) => Real.compare (#ts a, #ts b))
              (V5.fromList {codec = tCodec, keys = [["tid"]], nanPolicy = V5.TotalOrder} (#trades d))
            val qOrd = V5.orderBy (fn (a, b) => Real.compare (#ts a, #ts b))
              (V5.fromList {codec = qCodec, keys = [["qid"]], nanPolicy = V5.TotalOrder} (#quotes d))
          in
            (tOrd, qOrd)
          end,
        kernel = fn (tOrd, qOrd) =>
          let
            val out = V5.asofJoin {
              by = (fn t => [i2c (#sym t)], fn q => [i2c (#sym q)]),
              key = (#ts, #ts),
              dir = V5.AsofBackward,
              tol = SOME 15.0,
              codec = outCodec,
              combine = fn p => p,
              keys = [["tid"]]
            } (tOrd, qOrd)
          in
            BenchHarness.assertEq ("V5/B9", V5.orderedSize out, nT)
          end
      }
    end

  (* ---- B10: Streaming IVM (full recompute baseline) ---- *)

  fun runB10 (cfg : BenchHarness.config) : unit =
    let
      val nOrd = #scale cfg
      val nCust = Int.max (100, nOrd div 10)
      val cCodec : BenchData.b10_cust V5.codec = {
        columns = [("cid", "int"), ("seg", "int"), ("active", "bool")],
        encode = fn r => [i2c (#cid r), i2c (#seg r), V5.CBool (#active r)],
        decode = fn [a, b, V5.CBool act] => {cid = c2i a, seg = c2i b, active = act} | _ => raise Fail "bad"
      }
      val oCodec : BenchData.b10_order V5.codec = {
        columns = [("oid", "int"), ("cid", "int"), ("amt", "real")],
        encode = fn r => [i2c (#oid r), i2c (#cid r), V5.CReal (#amt r)],
        decode = fn [a, b, c] => {oid = c2i a, cid = c2i b, amt = c2r c} | _ => raise Fail "bad"
      }
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b10Data (nOrd, nCust, 100, 20)
            val custs = V5.select (fn c => #active c)
              (V5.fromList {codec = cCodec, keys = [["cid"]], nanPolicy = V5.TotalOrder} (#custs d))
            val ords0 = V5.fromList {codec = oCodec, keys = [["oid"]], nanPolicy = V5.TotalOrder} (#orders d)
          in
            (custs, ords0, #batches d)
          end,
        kernel = fn (custs, ords0, batches) =>
          let
            fun evalView curOrds =
              let
                val j = V5.equijoin {
                  leftCols = ["cid"], rightCols = ["cid"],
                  codec = V5.rowCodec [("oid", "int"), ("seg", "int"), ("amt", "real")],
                  combine = fn (o', c) => [i2c (#oid o'), i2c (#seg c), V5.CReal (#amt o')],
                  keys = [["oid"]]
                } (curOrds, custs)
              in
                V5.groupByAggs ["seg"] [("cnt", V5.AggCount), ("tot", V5.AggSum "amt")] j
              end
            fun step (batch, (curOrds, _)) =
              let
                val cur' = List.foldl (fn (d : BenchData.b10_delta, acc) =>
                  if #sign d > 0 then V5.upsert (#order d) acc
                  else V5.deleteByKey ["oid"] [i2c (#oid (#order d))] acc) curOrds batch
              in
                (cur', evalView cur')
              end
            val (_, lastView) = List.foldl step (ords0, evalView ords0) batches
          in
            List.foldl (fn (row, a) => case row of [_, c, _] => a + c2i c | _ => a) 0 (V5.toRows lastView)
          end
      }
    end

  (* ---- B11: Persistent OLTP update burst ---- *)

  val b11Codec : BenchData.b11_row V5.codec = {
    columns = [("id", "int"), ("grp", "int"), ("score", "real")],
    encode = fn r => [i2c (#id r), i2c (#grp r), V5.CReal (#score r)],
    decode = fn [a, b, c] => {id = c2i a, grp = c2i b, score = c2r c} | _ => raise Fail "bad"
  }

  fun runB11 (cfg : BenchHarness.config) : unit =
    let
      val nInit = #scale cfg
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let
            val d = BenchData.b11Data (nInit, 5000)
            val rel0 = V5.fromList {codec = b11Codec, keys = [["id"]], nanPolicy = V5.TotalOrder} (#init d)
          in
            (rel0, #ops d)
          end,
        kernel = fn (rel0, ops) =>
          let
            fun step (op1, (idx, rel, snaps)) =
              let
                val rel' =
                  case op1 of
                    BenchData.OpInsert r => V5.insert r rel
                  | BenchData.OpUpsert r => V5.upsert r rel
                  | BenchData.OpDelete id => V5.deleteByKey ["id"] [i2c id] rel
                val snaps' = if idx mod 500 = 0 then rel' :: snaps else snaps
              in
                (idx + 1, rel', snaps')
              end
            val (_, relF, snaps) = List.foldl step (0, rel0, [rel0]) ops
          in
            BenchHarness.assertEq ("V5/B11", V5.size relF + List.length snaps, nInit + 1000 + 11)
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
      | b => raise Fail ("BenchV5: unknown bench: " ^ b)
    end
end

val () = BenchV5.main ()
