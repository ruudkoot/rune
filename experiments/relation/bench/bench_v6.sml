(* Benchmark driver for V6 (--experimental-relations, RelRt) covering B1-B12.
   Pure 7-bit ASCII SML '97, zero _prim, no top-level open. *)
structure BenchV6 =
struct
  order type CivilDate.t =
    CivilDate.compare and (fn d => #hash RelRt.intDict (CivilDate.toRataDie d))

  fun parseBoolStr (s : string) : bool = (s = "true")
  fun parseIntStr (s : string) : int = Option.getOpt (Int.fromString s, 0)
  fun parseRealStr (s : string) : real = Option.getOpt (Real.fromString s, 0.0)

  (* ---- B1: Bulk ingest ---- *)

  val b1Spec = RelRt.specOf (relation [] : BenchData.b1_row relation key (id))

  fun runB1List (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () => BenchData.b1Rows n,
        kernel = fn rows =>
          let val rel = RelRt.fromRows b1Spec rows
          in BenchHarness.assertEq ("V6/B1_list", RelRt.size rel, n) end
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
              | _ => raise Fail "BenchV6/B1_csv: bad row") (#rows parsed)
            val rel = RelRt.fromRows b1Spec rows
          in
            BenchHarness.assertEq ("V6/B1_csv", RelRt.size rel, n)
          end
      }
    end

  (* ---- B2: Narrow scan + filter + derived column ---- *)

  val b2Spec = RelRt.specOf (relation [] : BenchData.b2_row relation key (id))

  fun runB2 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          (RelRt.fromRows b2Spec (BenchData.b2Rows n) : BenchData.b2_row relation key (id)),
        kernel = fn (rel : BenchData.b2_row relation key (id)) =>
          let
            val out =
              project
                (extend (select rel (k1 mod 10 = 0)) {
                  bonus = c1 * 1.15 + c2 * 0.25
                })
                {id, grp, bonus}
          in
            BenchHarness.assertEq ("V6/B2", RelRt.size out, n div 10)
          end
      }
    end

  (* ---- B3: Keyed point lookup (RelRt.lookup vs selectIndexed) ---- *)

  val b3Spec = RelRt.specOf (relation [] : BenchData.b3_row relation key (id))

  fun runB3 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val kProbes = #k cfg
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b3Data (n, kProbes)
          in (RelRt.fromRows b3Spec (#rows d), #pKeys d, #sKeys d) end,
        kernel = fn (rel, pKeys, sKeys) =>
          let
            val pHits = List.foldl (fn (k, acc) =>
              acc + List.length (RelRt.lookup RelRt.intDict #id k rel)) 0 pKeys
            val sHits = List.foldl (fn (k, acc) =>
              acc + List.length (RelRt.lookup RelRt.intDict #grp k rel)) 0 sKeys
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
          let val rel : BenchData.b3_row relation key (id) = RelRt.fromRows b3Spec (#rows d)
          in (rel, RelRt.size rel) end,
        step2 = fn (d, rel : BenchData.b3_row relation key (id)) =>
          let
            (* Exercises selectIndexed lazy hash bucket index *)
            val pHits = List.foldl (fn (k, acc) =>
              acc + RelRt.size (select rel (id = k))) 0 (#pKeys d)
          in
            BenchHarness.assertEq ("V6/B3_ablation", pHits, kProbes)
          end
      }
    end

  (* ---- B4: Ordered rangeLookup ---- *)

  val b4Spec = RelRt.specOf (relation [] : BenchData.b4_row relation key (id))

  fun runB4 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b4Data (n, 1000)
          in (RelRt.fromRows b4Spec (#rows d), #queries d) end,
        kernel = fn (rel, qs) =>
          let
            val total = List.foldl (fn ((lo, hi), acc) =>
              acc + List.length (RelRt.rangeLookup RelRt.intDict #valKey (SOME lo) (SOME hi) rel)) 0 qs
          in
            BenchHarness.assertEq ("V6/B4", total, 50000)
          end
      }
    end

  (* ---- B5: PK-FK 2-way equijoin + 6-way TPC-H Q5 ---- *)

  val b5FactSpec = RelRt.specOf (relation [] : BenchData.b5_fact relation key (fid))
  val b5DimSpec = RelRt.specOf (relation [] : BenchData.b5_dim relation key (did))

  fun runB5TwoWay (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val nDims = Int.max (100, n div 10)
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b5TwoWay (n, nDims)
          in
            (RelRt.fromRows b5FactSpec (#facts d) : BenchData.b5_fact relation key (fid),
             RelRt.fromRows b5DimSpec (#dims d) : BenchData.b5_dim relation key (did))
          end,
        kernel = fn (facts : BenchData.b5_fact relation key (fid),
                     dims : BenchData.b5_dim relation key (did)) =>
          let
            val out = extend (equijoin facts dims on (did = did)) {tot = amt * weight}
          in
            BenchHarness.assertEq ("V6/B5_2way", RelRt.size out, n)
          end
      }
    end

  val q5RegSpec = RelRt.specOf (relation [] : BenchData.q5_region relation key (r_regionkey))
  val q5NatSpec = RelRt.specOf (relation [] : BenchData.q5_nation relation key (n_nationkey))
  val q5SupSpec = RelRt.specOf (relation [] : BenchData.q5_supplier relation key (s_suppkey))
  val q5CustSpec = RelRt.specOf (relation [] : BenchData.q5_customer relation key (c_custkey))
  val q5OrdSpec = RelRt.specOf (relation [] : BenchData.q5_order relation key (o_orderkey))
  val q5LineSpec = RelRt.specOf (relation [] : BenchData.q5_lineitem relation key (l_orderkey, l_linenumber))

  fun runB5Q5 (cfg : BenchHarness.config) : unit =
    let
      val sc = #scale cfg
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b5Q5Data sc
          in
            (d,
             RelRt.fromRows q5RegSpec (#regions d) : BenchData.q5_region relation key (r_regionkey),
             RelRt.fromRows q5NatSpec (#nations d) : BenchData.q5_nation relation key (n_nationkey),
             RelRt.fromRows q5SupSpec (#suppliers d) : BenchData.q5_supplier relation key (s_suppkey),
             RelRt.fromRows q5CustSpec (#customers d) : BenchData.q5_customer relation key (c_custkey),
             RelRt.fromRows q5OrdSpec (#orders d) : BenchData.q5_order relation key (o_orderkey),
             RelRt.fromRows q5LineSpec (#lineitems d) : BenchData.q5_lineitem relation key (l_orderkey, l_linenumber))
          end,
        kernel = fn (d,
                     regs : BenchData.q5_region relation key (r_regionkey),
                     nats : BenchData.q5_nation relation key (n_nationkey),
                     sups : BenchData.q5_supplier relation key (s_suppkey),
                     custs : BenchData.q5_customer relation key (c_custkey),
                     ords : BenchData.q5_order relation key (o_orderkey),
                     lines : BenchData.q5_lineitem relation key (l_orderkey, l_linenumber)) =>
          let
            val targetReg = #targetRegion d
            val sd = #startDate d
            val ed = #endDate d
            val q5Reg = select regs (r_name = targetReg)
            val q5OrdFilt = select ords (
              CivilDate.compare (o_orderdate, sd) <> LESS andalso
              CivilDate.compare (o_orderdate, ed) = LESS)
            val q5Rn = equijoin q5Reg nats on (r_regionkey = n_regionkey)
            val q5Rnc = equijoin q5Rn custs on (n_nationkey = c_nationkey)
            val q5Rnco = equijoin q5Rnc q5OrdFilt on (c_custkey = o_custkey)
            val q5Rncol = equijoin q5Rnco lines on (o_orderkey = l_orderkey)
            val q5All = equijoin q5Rncol sups on (l_suppkey = s_suppkey, n_nationkey = s_nationkey)
            val q5Ext = extend q5All {rev = l_extendedprice * (1.0 - l_discount)}
            val q5Grp = groupby q5Ext by (n_name) {revenue = sum rev}
            val q5Ord = RelRt.orderBy [fn (a, b) => Real.compare (#revenue b, #revenue a)] q5Grp
          in
            RelRt.orderedSize q5Ord
          end
      }
    end

  (* ---- B6: High/low cardinality groupBy + 4 aggs ---- *)

  val b6Spec = RelRt.specOf (relation [] : BenchData.b6_row relation key (id))
  type b6_pair = {id : int, grp : int, x : real}
  val b6PairSpec = RelRt.specOf (relation [] : b6_pair relation key (id))

  fun stdOfRows (xs : b6_pair list) : real =
    let
      val v = Vector.fromList (List.map #x xs)
      val s = Stats.summarize v
    in
      #sd s
    end

  fun runB6 (highCard : bool) (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
      val expGrps = if highCard then 10000 else 20
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () =>
          let
            val rows = List.map (fn r : BenchData.b6_row => {
              id = #id r,
              grp = if highCard then #grpHigh r else #grpLow r,
              x = #x r
            }) (BenchData.b6Rows n)
          in
            RelRt.fromRows b6PairSpec rows : b6_pair relation key (id)
          end,
        kernel = fn (rel : b6_pair relation key (id)) =>
          let
            val grped = groupby rel by (grp) {
              cnt = count,
              s = sum x,
              m = avg x,
              sd = stdOfRows rows
            }
            val totCnt = List.foldl (fn (r, a) => a + #cnt r) 0 (RelRt.toRows grped)
          in
            BenchHarness.assertEq ("V6/B6", RelRt.size grped + totCnt, expGrps + n)
          end
      }
    end

  (* ---- B7: Cyclic triangle join ---- *)

  val b7Spec = RelRt.specOf (relation [] : BenchData.b7_edge relation key (src, dst))

  fun runB7 (cfg : BenchHarness.config) : unit =
    let
      val nE = #scale cfg
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => (RelRt.fromRows b7Spec (BenchData.b7Edges nE) : BenchData.b7_edge relation key (src, dst)),
        kernel = fn (edges : BenchData.b7_edge relation key (src, dst)) =>
          let
            val e1 = rename edges {src = x, dst = y}
            val e2 = rename edges {src = y, dst = z}
            val e3 = rename edges {src = z, dst = x}
            val tris = semijoin (equijoin e1 e2 on (y = y)) e3 on (x = x, z = z)
          in
            RelRt.size tris
          end
      }
    end

  (* ---- B8: Partitioned window ---- *)

  val b8Spec = RelRt.specOf (relation [] : BenchData.b8_row relation key (id))

  fun runB8 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => RelRt.fromRows b8Spec (BenchData.b8Rows n),
        kernel = fn rel =>
          let
            val sorted = RelRt.orderedToList (RelRt.orderBy [
              fn (a, b) => Int.compare (#sym a, #sym b),
              fn (a, b) => Int.compare (#ts a, #ts b)
            ] rel)
            fun splitParts ([], curSym, curAcc, partsAcc) =
                  let val p = List.rev curAcc
                  in List.rev (if List.null p then partsAcc else p :: partsAcc) end
              | splitParts (r :: rs, curSym, curAcc, partsAcc) =
                  if #sym r = curSym then
                    splitParts (rs, curSym, r :: curAcc, partsAcc)
                  else
                    splitParts (rs, #sym r, [r], List.rev curAcc :: partsAcc)
            val parts =
              case sorted of
                [] => []
              | r0 :: rs => splitParts (rs, #sym r0, [r0], [])
            fun procPart (pRows : BenchData.b8_row list) : int =
              let
                val pRel = RelRt.fromRows b8Spec pRows
                val pOrd = RelRt.orderBy [fn (a, b) => Int.compare (#ts a, #ts b)] pRel
                val lags = RelRt.window (1, 0) (fn (bef, _, _) =>
                  case bef of [p] => SOME (#px p) | _ => NONE) pOrd
                val rolls = RelRt.rolling 20 (fn xs =>
                  let val s = Stats.summarize (Vector.fromList (List.map #px xs))
                  in (#mean s, #sd s) end) pOrd
                val sortedPx = ListSort.sort (fn (a, b) => Real.compare (#px a, #px b)) pRows
                val _ = (lags, rolls, sortedPx)
              in
                List.length pRows
              end
            val total = List.foldl (fn (p, a) => a + procPart p) 0 parts
          in
            BenchHarness.assertEq ("V6/B8", total, n)
          end
      }
    end

  (* ---- B9: Financial asofJoin ---- *)

  val b9TSpec = RelRt.specOf (relation [] : BenchData.b9_trade relation key (tid))
  val b9QSpec = RelRt.specOf (relation [] : BenchData.b9_quote relation key (qid))
  type b9_out = {tid : int, sym : int, ts : real, bid : real option}
  val b9OutSpec = RelRt.specOf (relation [] : b9_out relation key (tid))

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
            val tOrd = RelRt.orderBy [fn (a, b) => Real.compare (#ts a, #ts b)] (RelRt.fromRows b9TSpec (#trades d))
            val qOrd = RelRt.orderBy [fn (a, b) => Real.compare (#ts a, #ts b)] (RelRt.fromRows b9QSpec (#quotes d))
          in
            (tOrd, qOrd)
          end,
        kernel = fn (tOrd, qOrd) =>
          let
            val out = RelRt.asofJoin RelRt.intDict Real.compare b9OutSpec
              #sym #ts #sym #ts
              (fn (tr, qOpt) => {
                tid = #tid tr, sym = #sym tr, ts = #ts tr,
                bid = case qOpt of
                        NONE => NONE
                      | SOME q => if #ts tr - #ts q <= 15.0 then SOME (#bid q) else NONE
              }) (tOrd, qOrd)
          in
            BenchHarness.assertEq ("V6/B9", RelRt.orderedSize out, nT)
          end
      }
    end

  (* ---- B10: Streaming IVM (recompute baseline) ---- *)

  val b10CSpec = RelRt.specOf (relation [] : BenchData.b10_cust relation key (cid))
  val b10OSpec = RelRt.specOf (relation [] : BenchData.b10_order relation key (oid))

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
            val custsRaw : BenchData.b10_cust relation key (cid) = RelRt.fromRows b10CSpec (#custs d)
            val custs = project (select custsRaw (active = true)) {cid, seg}
            val ords0 : BenchData.b10_order relation key (oid) = RelRt.fromRows b10OSpec (#orders d)
          in
            (custs, ords0, #batches d)
          end,
        kernel = fn (custs : {cid : int, seg : int} relation key (cid),
                     ords0 : BenchData.b10_order relation key (oid),
                     batches) =>
          let
            fun evalView (curOrds : BenchData.b10_order relation key (oid)) =
              let
                val j = equijoin curOrds custs on (cid = cid)
              in
                groupby j by (seg) {cnt = count, tot = sum amt}
              end
            fun step (batch, (curOrds, _)) =
              let
                val cur' = List.foldl (fn (d : BenchData.b10_delta, acc) =>
                  if #sign d > 0 then RelRt.upsert (#order d) acc
                  else
                    let val oidDel = #oid (#order d)
                    in RelRt.delete (fn r => #oid r = oidDel) acc end) curOrds batch
              in
                (cur', evalView cur')
              end
            val (_, lastView) = List.foldl step (ords0, evalView ords0) batches
          in
            List.foldl (fn (r, a) => a + #cnt r) 0 (RelRt.toRows lastView)
          end
      }
    end

  (* ---- B11: Persistent OLTP update burst ---- *)

  val b11Spec = RelRt.specOf (relation [] : BenchData.b11_row relation key (id))

  fun runB11 (cfg : BenchHarness.config) : unit =
    let
      val nInit = #scale cfg
    in
      BenchHarness.run {
        cfg = cfg,
        prepare = fn () =>
          let val d = BenchData.b11Data (nInit, 5000)
          in (RelRt.fromRows b11Spec (#init d), #ops d) end,
        kernel = fn (rel0, ops) =>
          let
            fun step (op1, (idx, rel, snaps)) =
              let
                val rel' =
                  case op1 of
                    BenchData.OpInsert r => RelRt.insert r rel
                  | BenchData.OpUpsert r => RelRt.upsert r rel
                  | BenchData.OpDelete id => RelRt.delete (fn r => #id r = id) rel
                val snaps' = if idx mod 500 = 0 then rel' :: snaps else snaps
              in
                (idx + 1, rel', snaps')
              end
            val (_, relF, snaps) = List.foldl step (0, rel0, [rel0]) ops
          in
            BenchHarness.assertEq ("V6/B11", RelRt.size relF + List.length snaps, nInit + 1000 + 11)
          end
      }
    end

  (* ---- B12: Standard pipeline for compile-time & -O0/-O2 ratio ---- *)

  fun runB12 (cfg : BenchHarness.config) : unit =
    let
      val n = #scale cfg
    in
      BenchHarness.runPreparedOnce {
        cfg = cfg,
        prepare = fn () => BenchData.b1Rows n,
        kernel = fn rows =>
          let
            val rel : BenchData.b1_row relation key (id) = RelRt.fromRows b1Spec rows
            val filt = select rel (active = true andalso score > 50.0)
            val grped = groupby filt by (grp) {
              cnt = count,
              tot = sum score
            }
            val ord = RelRt.orderBy [fn (a, b) => Real.compare (#tot b, #tot a)] grped
          in
            RelRt.orderedSize ord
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
      | b => raise Fail ("BenchV6: unknown bench: " ^ b)
    end
end

val () = BenchV6.main ()
