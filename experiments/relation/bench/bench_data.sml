(* Deterministic seeded dataset generators for M11 benchmarks B1-B12.
   Pure 7-bit ASCII SML '97, zero _prim, no top-level open. *)
structure BenchData =
struct
  type b1_row = {
    id : int,
    grp : int,
    cat : string,
    score : real,
    active : bool,
    tag : string
  }

  type b2_row = {
    id : int,
    k1 : int,
    k2 : int,
    grp : int,
    c1 : real,
    c2 : real,
    c3 : real,
    c4 : real,
    s1 : string,
    s2 : string,
    s3 : string,
    flag : bool
  }

  type b3_row = {
    id : int,
    grp : int,
    cat : string,
    score : real
  }

  type b4_row = {
    id : int,
    valKey : int,
    score : real
  }

  type b5_fact = {
    fid : int,
    did : int,
    amt : real
  }

  type b5_dim = {
    did : int,
    region : int,
    weight : real
  }

  type q5_region = {r_regionkey : int, r_name : string}
  type q5_nation = {n_nationkey : int, n_name : string, n_regionkey : int}
  type q5_supplier = {s_suppkey : int, s_name : string, s_nationkey : int, s_acctbal : real}
  type q5_customer = {c_custkey : int, c_name : string, c_nationkey : int, c_mktsegment : string}
  type q5_order = {o_orderkey : int, o_custkey : int, o_orderdate : CivilDate.t}
  type q5_lineitem = {
    l_orderkey : int,
    l_suppkey : int,
    l_linenumber : int,
    l_extendedprice : real,
    l_discount : real
  }

  type q5_data = {
    regions : q5_region list,
    nations : q5_nation list,
    suppliers : q5_supplier list,
    customers : q5_customer list,
    orders : q5_order list,
    lineitems : q5_lineitem list,
    targetRegion : string,
    startDate : CivilDate.t,
    endDate : CivilDate.t
  }

  type b6_row = {
    id : int,
    grpLow : int,
    grpHigh : int,
    x : real
  }

  type b7_edge = {
    src : int,
    dst : int
  }

  type b8_row = {
    id : int,
    sym : int,
    ts : int,
    px : real
  }

  type b9_trade = {
    tid : int,
    sym : int,
    ts : real,
    qty : real
  }

  type b9_quote = {
    qid : int,
    sym : int,
    ts : real,
    bid : real
  }

  type b10_cust = {
    cid : int,
    seg : int,
    active : bool
  }

  type b10_order = {
    oid : int,
    cid : int,
    amt : real
  }

  type b10_delta = {
    sign : int,
    order : b10_order
  }

  type b11_row = {
    id : int,
    grp : int,
    score : real
  }

  datatype b11_op =
      OpInsert of b11_row
    | OpUpsert of b11_row
    | OpDelete of int

  val cats = Vector.fromList ["alpha", "beta", "gamma", "delta", "epsilon", "zeta", "eta", "theta"]
  val tags = Vector.fromList [
    "t00", "t01", "t02", "t03", "t04", "t05", "t06", "t07", "t08", "t09",
    "t10", "t11", "t12", "t13", "t14", "t15", "t16", "t17", "t18", "t19"
  ]

  fun b1Rows (n : int) : b1_row list =
    let
      fun go (i, acc) =
        if i <= 0 then acc
        else
          let
            val r : b1_row = {
              id = i,
              grp = i mod 100,
              cat = Vector.sub (cats, i mod 8),
              score = 10.0 + Real.fromInt ((i * 17) mod 1000) * 0.25,
              active = (i mod 3 <> 0),
              tag = Vector.sub (tags, i mod 20)
            }
          in
            go (i - 1, r :: acc)
          end
    in
      go (n, [])
    end

  fun b1CsvString (n : int) : string =
    let
      val buf = CharBuf.new (Int.max (256, n * 42))
      val () = CharBuf.pushString (buf, "id,grp,cat,score,active,tag\n")
      fun go i =
        if i > n then ()
        else
          let
            val grp = i mod 100
            val cat = Vector.sub (cats, i mod 8)
            val score = 10.0 + Real.fromInt ((i * 17) mod 1000) * 0.25
            val active = if i mod 3 <> 0 then "true" else "false"
            val tag = Vector.sub (tags, i mod 20)
          in
            CharBuf.pushString (buf, Int.toString i);
            CharBuf.pushChar (buf, #",");
            CharBuf.pushString (buf, Int.toString grp);
            CharBuf.pushChar (buf, #",");
            CharBuf.pushString (buf, cat);
            CharBuf.pushChar (buf, #",");
            CharBuf.pushString (buf, Real.fmt (StringCvt.FIX (SOME 2)) score);
            CharBuf.pushChar (buf, #",");
            CharBuf.pushString (buf, active);
            CharBuf.pushChar (buf, #",");
            CharBuf.pushString (buf, tag);
            CharBuf.pushChar (buf, #"\n");
            go (i + 1)
          end
    in
      go 1;
      CharBuf.contents buf
    end

  fun b2Rows (n : int) : b2_row list =
    let
      fun go (i, acc) =
        if i <= 0 then acc
        else
          let
            val fi = Real.fromInt (i mod 500)
            val r : b2_row = {
              id = i,
              k1 = i,
              k2 = (i * 7) mod 1000,
              grp = i mod 50,
              c1 = 100.0 + fi * 0.5,
              c2 = 20.0 + Real.fromInt (i mod 97) * 0.125,
              c3 = 1.0 + fi * 0.01,
              c4 = 500.0 - fi * 0.25,
              s1 = Vector.sub (cats, i mod 8),
              s2 = Vector.sub (tags, i mod 20),
              s3 = if i mod 2 = 0 then "even" else "odd",
              flag = (i mod 2 = 0)
            }
          in
            go (i - 1, r :: acc)
          end
    in
      go (n, [])
    end

  fun b3Data (n : int, kProbes : int) : {rows : b3_row list, pKeys : int list, sKeys : int list} =
    let
      fun mkRows (i, acc) =
        if i <= 0 then acc
        else
          let
            val r : b3_row = {
              id = i,
              grp = (i - 1) mod 10000,
              cat = Vector.sub (cats, i mod 8),
              score = 1.0 + Real.fromInt (i mod 100) * 0.5
            }
          in
            mkRows (i - 1, r :: acc)
          end
      val g0 = Random.fromSeed 0wxB3000003
      fun mkProbes (0, _, pAcc, sAcc) = (List.rev pAcc, List.rev sAcc)
        | mkProbes (rem, g, pAcc, sAcc) =
            let
              val (pk, g1) = Random.int (1, n) g
              val (sk, g2) = Random.int (0, 9999) g1
            in
              mkProbes (rem - 1, g2, pk :: pAcc, sk :: sAcc)
            end
      val (pKeys, sKeys) = mkProbes (kProbes, g0, [], [])
    in
      {rows = mkRows (n, []), pKeys = pKeys, sKeys = sKeys}
    end

  fun b4Data (n : int, nQueries : int) : {rows : b4_row list, queries : (int * int) list} =
    let
      (* gcd(7919, 100000) = 1 -> permutation of 0..(n-1) when n = 100000 *)
      fun mkRows (i, acc) =
        if i <= 0 then acc
        else
          let
            val vk = ((i - 1) * 7919) mod n
            val r : b4_row = {
              id = i,
              valKey = vk,
              score = Real.fromInt (i mod 500) * 0.5
            }
          in
            mkRows (i - 1, r :: acc)
          end
      val g0 = Random.fromSeed 0wxB4000004
      val maxLo = Int.max (0, n - 50)
      fun mkQueries (0, _, acc) = List.rev acc
        | mkQueries (rem, g, acc) =
            let
              val (lo, g1) = Random.int (0, maxLo) g
            in
              mkQueries (rem - 1, g1, (lo, lo + 49) :: acc)
            end
    in
      {rows = mkRows (n, []), queries = mkQueries (nQueries, g0, [])}
    end

  fun b5TwoWay (nFacts : int, nDims : int) : {facts : b5_fact list, dims : b5_dim list} =
    let
      fun mkDims (i, acc) =
        if i <= 0 then acc
        else
          let
            val d : b5_dim = {
              did = i,
              region = i mod 10,
              weight = 1.0 + Real.fromInt (i mod 7) * 0.25
            }
          in
            mkDims (i - 1, d :: acc)
          end
      fun mkFacts (i, acc) =
        if i <= 0 then acc
        else
          let
            val f : b5_fact = {
              fid = i,
              did = ((i - 1) mod nDims) + 1,
              amt = 10.0 + Real.fromInt (i mod 200) * 0.5
            }
          in
            mkFacts (i - 1, f :: acc)
          end
    in
      {facts = mkFacts (nFacts, []), dims = mkDims (nDims, [])}
    end

  fun b5Q5Data (scale : int) : q5_data =
    let
      val sc = Int.max (1, scale)
      val nSups = 40 * sc
      val nCusts = 150 * sc
      val nOrders = 600 * sc
      val regions : q5_region list = [
        {r_regionkey = 0, r_name = "AFRICA"},
        {r_regionkey = 1, r_name = "AMERICA"},
        {r_regionkey = 2, r_name = "ASIA"},
        {r_regionkey = 3, r_name = "EUROPE"},
        {r_regionkey = 4, r_name = "MIDDLE EAST"}
      ]
      val nations : q5_nation list = [
        {n_nationkey = 0, n_name = "ALGERIA", n_regionkey = 0},
        {n_nationkey = 1, n_name = "ARGENTINA", n_regionkey = 1},
        {n_nationkey = 2, n_name = "BRAZIL", n_regionkey = 1},
        {n_nationkey = 3, n_name = "CANADA", n_regionkey = 1},
        {n_nationkey = 4, n_name = "EGYPT", n_regionkey = 4},
        {n_nationkey = 5, n_name = "ETHIOPIA", n_regionkey = 0},
        {n_nationkey = 6, n_name = "FRANCE", n_regionkey = 3},
        {n_nationkey = 7, n_name = "GERMANY", n_regionkey = 3},
        {n_nationkey = 8, n_name = "INDIA", n_regionkey = 2},
        {n_nationkey = 9, n_name = "INDONESIA", n_regionkey = 2},
        {n_nationkey = 10, n_name = "IRAN", n_regionkey = 4},
        {n_nationkey = 11, n_name = "IRAQ", n_regionkey = 4},
        {n_nationkey = 12, n_name = "JAPAN", n_regionkey = 2},
        {n_nationkey = 13, n_name = "JORDAN", n_regionkey = 4},
        {n_nationkey = 14, n_name = "KENYA", n_regionkey = 0},
        {n_nationkey = 15, n_name = "MOROCCO", n_regionkey = 0},
        {n_nationkey = 16, n_name = "MOZAMBIQUE", n_regionkey = 0},
        {n_nationkey = 17, n_name = "PERU", n_regionkey = 1},
        {n_nationkey = 18, n_name = "CHINA", n_regionkey = 2},
        {n_nationkey = 19, n_name = "ROMANIA", n_regionkey = 3},
        {n_nationkey = 20, n_name = "SAUDI ARABIA", n_regionkey = 4},
        {n_nationkey = 21, n_name = "VIETNAM", n_regionkey = 2},
        {n_nationkey = 22, n_name = "RUSSIA", n_regionkey = 3},
        {n_nationkey = 23, n_name = "UNITED KINGDOM", n_regionkey = 3},
        {n_nationkey = 24, n_name = "UNITED STATES", n_regionkey = 1}
      ]
      val segs = Vector.fromList ["BUILDING", "AUTOMOBILE", "MACHINERY", "HOUSEHOLD", "FURNITURE"]
      val g0 = Random.fromSeed 0wxB5000005
      val (gS, g1) = Random.split g0
      val (gC, g2) = Random.split g1
      val (gO, _) = Random.split g2
      fun mkSups (i, g, acc) =
        if i > nSups then List.rev acc
        else
          let
            val (nat, g') = Random.int (0, 24) g
            val (balR, g'') = Random.real g'
          in
            mkSups (i + 1, g'', {
              s_suppkey = i,
              s_name = "S#" ^ Int.toString i,
              s_nationkey = nat,
              s_acctbal = Real.fromInt (Real.round (balR * 10000.0)) / 100.0
            } :: acc)
          end
      fun mkCusts (i, g, acc) =
        if i > nCusts then List.rev acc
        else
          let
            val (nat, g') = Random.int (0, 24) g
            val (si, g'') = Random.int (0, 4) g'
          in
            mkCusts (i + 1, g'', {
              c_custkey = i,
              c_name = "C#" ^ Int.toString i,
              c_nationkey = nat,
              c_mktsegment = Vector.sub (segs, si)
            } :: acc)
          end
      val baseD = CivilDate.fromYmd {year = 1992, month = 1, day = 1}
      fun mkOrdLines (oIdx, g, oAcc, lAcc) =
        if oIdx > nOrders then (List.rev oAcc, List.rev lAcc)
        else
          let
            val (ck, g1) = Random.int (1, nCusts) g
            val (dayOff, g2) = Random.int (0, 2000) g1
            val (nL, g3) = Random.int (2, 4) g2
            val od = CivilDate.addDays (baseD, dayOff)
            fun addL (ln, gL, la) =
              if ln > nL then (gL, la)
              else
                let
                  val (sk, ga) = Random.int (1, nSups) gL
                  val (q, gb) = Random.int (1, 50) ga
                  val (discI, gc) = Random.int (0, 10) gb
                  val li : q5_lineitem = {
                    l_orderkey = oIdx,
                    l_suppkey = sk,
                    l_linenumber = ln,
                    l_extendedprice = Real.fromInt q * 100.0,
                    l_discount = Real.fromInt discI / 100.0
                  }
                in
                  addL (ln + 1, gc, li :: la)
                end
            val (g4, lAcc') = addL (1, g3, lAcc)
          in
            mkOrdLines (oIdx + 1, g4, {o_orderkey = oIdx, o_custkey = ck, o_orderdate = od} :: oAcc, lAcc')
          end
      val (orders, lineitems) = mkOrdLines (1, gO, [], [])
    in
      {
        regions = regions,
        nations = nations,
        suppliers = mkSups (1, gS, []),
        customers = mkCusts (1, gC, []),
        orders = orders,
        lineitems = lineitems,
        targetRegion = "ASIA",
        startDate = CivilDate.fromYmd {year = 1994, month = 1, day = 1},
        endDate = CivilDate.fromYmd {year = 1995, month = 1, day = 1}
      }
    end

  fun b6Rows (n : int) : b6_row list =
    let
      fun go (i, acc) =
        if i <= 0 then acc
        else
          let
            val r : b6_row = {
              id = i,
              grpLow = i mod 20,
              grpHigh = i mod 10000,
              x = 10.0 + Real.fromInt ((i * 13) mod 1000) * 0.25
            }
          in
            go (i - 1, r :: acc)
          end
    in
      go (n, [])
    end

  (* Skewed hub+cycle graph:
     Edges (i, 0) and (0, i) for i = 1..K, plus cycle/chord edges (i, (i mod K) + 1)
     and extra chords to reach exact nEdges.
     Produces K^2 2-paths through node 0 while having O(K) triangles. *)
  fun b7Edges (nEdges : int) : b7_edge list =
    let
      val k = Int.max (4, nEdges div 3)
      fun addIn (i, acc) =
        if i > k then acc else addIn (i + 1, {src = i, dst = 0} :: acc)
      fun addOut (i, acc) =
        if i > k then acc else addOut (i + 1, {src = 0, dst = i} :: acc)
      val rem = nEdges - 2 * k
      fun addCycle (i, c, acc) =
        if c >= rem then acc
        else
          let
            val s = ((i - 1) mod k) + 1
            val step = 1 + (c div k)
            val d = ((s - 1 + step) mod k) + 1
            val acc' = if s <> d then {src = s, dst = d} :: acc else acc
          in
            addCycle (i + 1, c + 1, acc')
          end
      val e1 = addIn (1, [])
      val e2 = addOut (1, e1)
      val e3 = addCycle (1, 0, e2)
    in
      List.rev e3
    end

  fun b8Rows (n : int) : b8_row list =
    let
      fun go (i, acc) =
        if i <= 0 then acc
        else
          let
            val idx = i - 1
            val r : b8_row = {
              id = i,
              sym = idx mod 100,
              ts = idx div 100,
              px = 100.0 + Real.fromInt ((i * 29) mod 500) * 0.1
            }
          in
            go (i - 1, r :: acc)
          end
    in
      go (n, [])
    end

  fun b9Data (nTrades : int, nQuotes : int) : {trades : b9_trade list, quotes : b9_quote list} =
    let
      val nSyms = 50
      fun mkTrades (i, acc) =
        if i <= 0 then acc
        else
          let
            val idx = i - 1
            val sym = idx mod nSyms
            val seq = idx div nSyms
            val t : b9_trade = {
              tid = i,
              sym = sym,
              ts = Real.fromInt (seq * 10 + 7),
              qty = 10.0 + Real.fromInt (i mod 50)
            }
          in
            mkTrades (i - 1, t :: acc)
          end
      fun mkQuotes (i, acc) =
        if i <= 0 then acc
        else
          let
            val idx = i - 1
            val sym = idx mod nSyms
            val seq = idx div nSyms
            val q : b9_quote = {
              qid = i,
              sym = sym,
              ts = Real.fromInt (seq * 5),
              bid = 99.0 + Real.fromInt (i mod 100) * 0.05
            }
          in
            mkQuotes (i - 1, q :: acc)
          end
    in
      {trades = mkTrades (nTrades, []), quotes = mkQuotes (nQuotes, [])}
    end

  fun b10Data (nOrders : int, nCusts : int, nBatches : int, batchSize : int)
      : {custs : b10_cust list, orders : b10_order list, batches : b10_delta list list} =
    let
      fun mkCusts (i, acc) =
        if i <= 0 then acc
        else
          mkCusts (i - 1, {cid = i, seg = i mod 10, active = (i mod 5 <> 0)} :: acc)
      fun mkOrds (i, acc) =
        if i <= 0 then acc
        else
          mkOrds (i - 1, {
            oid = i,
            cid = ((i - 1) mod nCusts) + 1,
            amt = 10.0 + Real.fromInt (i mod 200) * 0.5
          } :: acc)
      val g0 = Random.fromSeed 0wxB1000010
      fun mkBatches (b, nextOid, g, acc) =
        if b >= nBatches then List.rev acc
        else
          let
            val half = batchSize div 2
            fun addDels (j, gC, dAcc) =
              if j >= half then (gC, dAcc)
              else
                let
                  val delOid = 1 + (b * half + j) mod nOrders
                  val d : b10_delta = {
                    sign = ~1,
                    order = {
                      oid = delOid,
                      cid = ((delOid - 1) mod nCusts) + 1,
                      amt = 10.0 + Real.fromInt (delOid mod 200) * 0.5
                    }
                  }
                in
                  addDels (j + 1, gC, d :: dAcc)
                end
            fun addIns (j, curOid, gC, dAcc) =
              if j >= batchSize - half then (curOid, gC, dAcc)
              else
                let
                  val (cid, g1) = Random.int (1, nCusts) gC
                  val (amtI, g2) = Random.int (10, 200) g1
                  val d : b10_delta = {
                    sign = 1,
                    order = {
                      oid = curOid,
                      cid = cid,
                      amt = Real.fromInt amtI
                    }
                  }
                in
                  addIns (j + 1, curOid + 1, g2, d :: dAcc)
                end
            val (g1, d1) = addDels (0, g, [])
            val (nextOid', g2, d2) = addIns (0, nextOid, g1, d1)
          in
            mkBatches (b + 1, nextOid', g2, List.rev d2 :: acc)
          end
    in
      {
        custs = mkCusts (nCusts, []),
        orders = mkOrds (nOrders, []),
        batches = mkBatches (0, nOrders + 1, g0, [])
      }
    end

  fun b11Data (nInit : int, nOps : int) : {init : b11_row list, ops : b11_op list} =
    let
      fun mkInit (i, acc) =
        if i <= 0 then acc
        else
          mkInit (i - 1, {
            id = i,
            grp = i mod 100,
            score = 50.0 + Real.fromInt (i mod 500) * 0.1
          } :: acc)
      val nIns = (nOps * 2) div 5
      val nUpd = (nOps * 2) div 5
      val nDel = nOps - nIns - nUpd
      fun mkIns (i, acc) =
        if i > nIns then acc
        else mkIns (i + 1, OpInsert {id = nInit + i, grp = i mod 100, score = 77.5} :: acc)
      fun mkUpd (i, acc) =
        if i > nUpd then acc
        else mkUpd (i + 1, OpUpsert {id = i, grp = (i + 1) mod 100, score = 88.5} :: acc)
      fun mkDel (i, acc) =
        if i > nDel then acc
        else mkDel (i + 1, OpDelete (nUpd + i) :: acc)
    in
      {
        init = mkInit (nInit, []),
        ops = List.rev (mkDel (1, mkUpd (1, mkIns (1, []))))
      }
    end
end
