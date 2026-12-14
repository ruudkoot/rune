(* Canonical workload suite UC1..UC8, UC10, UC12a, UC12b for V8
   (Pure SML '97 Two-Tier Relational + Lazy Columnar Hybrid Engine, M12C-V8). *)
structure UcV8 =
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

  val variantName : string = "V8"

  fun toCanonRel (wl : string) (rel : V8.t) : ParityHarness.table =
    ParityHarness.canonicalize (V8.toCanonical (variantName, wl) rel)

  fun toCanonOrd (wl : string) (ord : V8.ordered) : ParityHarness.table =
    V8.toCanonicalOrdered (variantName, wl) ord

  (* ================================================================ *)
  (* UC1: Classic Relational Algebra & Division (HR / Projects)       *)
  (* ================================================================ *)

  fun runUc1 () : (string * ParityHarness.table) list =
    let
      val cDeptId = Col.int "deptId"
      val cDeptName = Col.string "deptName"
      val cBudget = Col.real "budget"
      val cEmpId = Col.int "empId"
      val cEmpName = Col.string "empName"
      val cSalary = Col.real "salary"
      val cActive = Col.bool "active"
      val cProjId = Col.int "projId"
      val cHours = Col.int "hours"
      val cTag = Col.string "tag"
      val cTotalComp = Col.real "totalComp"

      val depts = V8.fromColumnsWithKey [Col.any cDeptId] [
        Col.fromList cDeptId (List.map #deptId UcData.uc1Depts),
        Col.fromList cDeptName (List.map #deptName UcData.uc1Depts),
        Col.fromList cBudget (List.map #budget UcData.uc1Depts)
      ]

      val emps = V8.fromColumnsWithKey [Col.any cEmpId] [
        Col.fromList cEmpId (List.map #empId UcData.uc1Emps),
        Col.fromList cEmpName (List.map #empName UcData.uc1Emps),
        Col.fromList cDeptId (List.map #deptId UcData.uc1Emps),
        Col.fromList cSalary (List.map #salary UcData.uc1Emps),
        Col.fromList cActive (List.map #active UcData.uc1Emps)
      ]

      val assigns = V8.fromColumnsWithKey [Col.any cEmpId, Col.any cProjId] [
        Col.fromList cEmpId (List.map #empId UcData.uc1Assignments),
        Col.fromList cProjId (List.map #projId UcData.uc1Assignments),
        Col.fromList cHours (List.map #hours UcData.uc1Assignments)
      ]

      val engProjs = V8.fromColumnsWithKey [Col.any cProjId] [
        Col.fromList cProjId (List.map #projId UcData.uc1EngProjects)
      ]

      val teamA = V8.fromColumns [
        Col.fromList cEmpId (List.map #empId UcData.uc1SkillTeamA),
        Col.fromList cTag (List.map #tag UcData.uc1SkillTeamA)
      ]

      val teamB = V8.fromColumns [
        Col.fromList cEmpId (List.map #empId UcData.uc1SkillTeamB),
        Col.fromList cTag (List.map #tag UcData.uc1SkillTeamB)
      ]

      (* uc01_ra *)
      val raTbl =
        emps
        |> V8.select (Expr.eq (Expr.col cActive, Expr.litBool true))
        |> (fn r => V8.equijoin [Col.any cDeptId] (r, depts))
        |> V8.extend (cTotalComp,
             Expr.add (Expr.col cSalary, Expr.mul (Expr.litReal 0.01, Expr.col cBudget)))
        |> V8.project [Col.any cEmpId, Col.any cEmpName, Col.any cDeptName, Col.any cTotalComp]

      (* uc01_semijoin *)
      val semiTbl =
        V8.semijoin [Col.any cEmpId] (emps, assigns)
        |> V8.project [Col.any cEmpId, Col.any cEmpName]

      (* uc01_antijoin *)
      val antiTbl =
        V8.antijoin [Col.any cEmpId] (emps, assigns)
        |> V8.project [Col.any cEmpId, Col.any cEmpName]

      (* uc01_setops *)
      val setOpsTbl =
        V8.difference (V8.union (teamA, teamB), V8.intersect (teamA, teamB))
        |> V8.project [Col.any cEmpId, Col.any cTag]

      (* uc01_divide *)
      val divTbl =
        assigns
        |> V8.project [Col.any cEmpId, Col.any cProjId]
        |> (fn r => V8.divide (r, engProjs))
        |> (fn r => V8.equijoin [Col.any cEmpId] (r, emps))
        |> V8.project [Col.any cEmpId, Col.any cEmpName]
    in
      [
        (UcContract.uc01Ra, toCanonRel UcContract.uc01Ra raTbl),
        (UcContract.uc01Semijoin, toCanonRel UcContract.uc01Semijoin semiTbl),
        (UcContract.uc01Antijoin, toCanonRel UcContract.uc01Antijoin antiTbl),
        (UcContract.uc01SetOps, toCanonRel UcContract.uc01SetOps setOpsTbl),
        (UcContract.uc01Divide, toCanonRel UcContract.uc01Divide divTbl)
      ]
    end

  (* ================================================================ *)
  (* UC2: TPC-H Analytical Subset (Q1, Q3, Q5, Q9, Q21)               *)
  (* ================================================================ *)

  fun runUc2 () : (string * ParityHarness.table) list =
    let
      val d = UcData.tpchDefault
      val p = UcData.tpchParams

      val cRKey = Col.int "r_regionkey"
      val cRName = Col.string "r_name"
      val cNKey = Col.int "n_nationkey"
      val cNName = Col.string "n_name"
      val cNRKey = Col.int "n_regionkey"
      val cSKey = Col.int "s_suppkey"
      val cSName = Col.string "s_name"
      val cSNKey = Col.int "s_nationkey"
      val cCKey = Col.int "c_custkey"
      val cCNKey = Col.int "c_nationkey"
      val cCMkt = Col.string "c_mktsegment"
      val cPKey = Col.int "p_partkey"
      val cPName = Col.string "p_name"
      val cPsPKey = Col.int "ps_partkey"
      val cPsSKey = Col.int "ps_suppkey"
      val cPsCost = Col.real "ps_supplycost"
      val cOKey = Col.int "o_orderkey"
      val cOCust = Col.int "o_custkey"
      val cOStat = Col.string "o_orderstatus"
      val cODate = Col.date "o_orderdate"
      val cOPrio = Col.int "o_shippriority"
      val cLOKey = Col.int "l_orderkey"
      val cLPKey = Col.int "l_partkey"
      val cLSKey = Col.int "l_suppkey"
      val cLLNum = Col.int "l_linenumber"
      val cLQty = Col.real "l_quantity"
      val cLExt = Col.real "l_extendedprice"
      val cLDisc = Col.real "l_discount"
      val cLTax = Col.real "l_tax"
      val cLRet = Col.string "l_returnflag"
      val cLStat = Col.string "l_linestatus"
      val cLShip = Col.date "l_shipdate"
      val cLComm = Col.date "l_commitdate"
      val cLRec = Col.date "l_receiptdate"

      val regions = V8.fromColumnsWithKey [Col.any cRKey] [
        Col.fromList cRKey (List.map #r_regionkey (#regions d)),
        Col.fromList cRName (List.map #r_name (#regions d))
      ]

      val nations = V8.fromColumnsWithKey [Col.any cNKey] [
        Col.fromList cNKey (List.map #n_nationkey (#nations d)),
        Col.fromList cNName (List.map #n_name (#nations d)),
        Col.fromList cNRKey (List.map #n_regionkey (#nations d))
      ]

      val suppliers = V8.fromColumnsWithKey [Col.any cSKey] [
        Col.fromList cSKey (List.map #s_suppkey (#suppliers d)),
        Col.fromList cSName (List.map #s_name (#suppliers d)),
        Col.fromList cSNKey (List.map #s_nationkey (#suppliers d))
      ]

      val customers = V8.fromColumnsWithKey [Col.any cCKey] [
        Col.fromList cCKey (List.map #c_custkey (#customers d)),
        Col.fromList cCNKey (List.map #c_nationkey (#customers d)),
        Col.fromList cCMkt (List.map #c_mktsegment (#customers d))
      ]

      val parts = V8.fromColumnsWithKey [Col.any cPKey] [
        Col.fromList cPKey (List.map #p_partkey (#parts d)),
        Col.fromList cPName (List.map #p_name (#parts d))
      ]

      val partsupps = V8.fromColumnsWithKey [Col.any cPsPKey, Col.any cPsSKey] [
        Col.fromList cPsPKey (List.map #ps_partkey (#partsupps d)),
        Col.fromList cPsSKey (List.map #ps_suppkey (#partsupps d)),
        Col.fromList cPsCost (List.map #ps_supplycost (#partsupps d))
      ]

      val orders = V8.fromColumnsWithKey [Col.any cOKey] [
        Col.fromList cOKey (List.map #o_orderkey (#orders d)),
        Col.fromList cOCust (List.map #o_custkey (#orders d)),
        Col.fromList cOStat (List.map #o_orderstatus (#orders d)),
        Col.fromList cODate (List.map #o_orderdate (#orders d)),
        Col.fromList cOPrio (List.map #o_shippriority (#orders d))
      ]

      val lineitems = V8.fromColumnsWithKey [Col.any cLOKey, Col.any cLLNum] [
        Col.fromList cLOKey (List.map #l_orderkey (#lineitems d)),
        Col.fromList cLPKey (List.map #l_partkey (#lineitems d)),
        Col.fromList cLSKey (List.map #l_suppkey (#lineitems d)),
        Col.fromList cLLNum (List.map #l_linenumber (#lineitems d)),
        Col.fromList cLQty (List.map #l_quantity (#lineitems d)),
        Col.fromList cLExt (List.map #l_extendedprice (#lineitems d)),
        Col.fromList cLDisc (List.map #l_discount (#lineitems d)),
        Col.fromList cLTax (List.map #l_tax (#lineitems d)),
        Col.fromList cLRet (List.map #l_returnflag (#lineitems d)),
        Col.fromList cLStat (List.map #l_linestatus (#lineitems d)),
        Col.fromList cLShip (List.map #l_shipdate (#lineitems d)),
        Col.fromList cLComm (List.map #l_commitdate (#lineitems d)),
        Col.fromList cLRec (List.map #l_receiptdate (#lineitems d))
      ]

      val discPriceE = Expr.mul (Expr.col cLExt, Expr.sub (Expr.litReal 1.0, Expr.col cLDisc))
      val chargeE = Expr.mul (discPriceE, Expr.add (Expr.litReal 1.0, Expr.col cLTax))

      (* Q1 *)
      val cSumQty = Col.real "sum_qty"
      val cSumBase = Col.real "sum_base_price"
      val cSumDisc = Col.real "sum_disc_price"
      val cSumChg = Col.real "sum_charge"
      val cAvgQty = Col.real "avg_qty"
      val cAvgPrice = Col.real "avg_price"
      val cAvgDisc = Col.real "avg_disc"
      val cCntOrd = Col.int "count_order"

      val q1Ord =
        lineitems
        |> V8.select (Expr.le (Expr.col cLShip, Expr.litDate (#q1MaxShipDate p)))
        |> V8.groupBy [Col.any cLRet, Col.any cLStat] [
             Agg.sum (cSumQty, cLQty),
             Agg.sum (cSumBase, cLExt),
             Agg.sumExpr cSumDisc discPriceE,
             Agg.sumExpr cSumChg chargeE,
             Agg.mean (cAvgQty, cLQty),
             Agg.mean (cAvgPrice, cLExt),
             Agg.mean (cAvgDisc, cLDisc),
             Agg.count cCntOrd
           ]
        |> V8.orderBy [Order.asc cLRet, Order.asc cLStat]

      (* Q3 *)
      val cRev = Col.real "revenue"
      val q3Cust = V8.select (Expr.eq (Expr.col cCMkt, Expr.litStr (#q3Segment p))) customers
      val q3Ords = V8.select (Expr.lt (Expr.col cODate, Expr.litDate (#q3Date p))) orders
      val q3Lines = V8.select (Expr.gt (Expr.col cLShip, Expr.litDate (#q3Date p))) lineitems
      val q3Ord =
        V8.equijoinOn [("c_custkey", "o_custkey")] (q3Cust, q3Ords)
        |> (fn r => V8.equijoinOn [("o_orderkey", "l_orderkey")] (r, q3Lines))
        |> V8.groupBy [Col.any cLOKey, Col.any cODate, Col.any cOPrio] [
             Agg.sumExpr cRev discPriceE
           ]
        |> V8.project [Col.any cLOKey, Col.any cRev, Col.any cODate, Col.any cOPrio]
        |> V8.orderBy [Order.desc cRev, Order.asc cODate, Order.asc cLOKey]
        |> V8.orderedHead 10

      (* Q5 *)
      val q5Reg = V8.select (Expr.eq (Expr.col cRName, Expr.litStr (#q5Region p))) regions
      val q5Ords =
        orders
        |> V8.select (Expr.andb (
             Expr.ge (Expr.col cODate, Expr.litDate (#q5StartDate p)),
             Expr.lt (Expr.col cODate, Expr.litDate (#q5EndDate p))))
      val q5Ord =
        V8.equijoinOn [("r_regionkey", "n_regionkey")] (q5Reg, nations)
        |> (fn r => V8.equijoinOn [("n_nationkey", "c_nationkey")] (r, customers))
        |> (fn r => V8.equijoinOn [("c_custkey", "o_custkey")] (r, q5Ords))
        |> (fn r => V8.equijoinOn [("o_orderkey", "l_orderkey")] (r, lineitems))
        |> (fn r => V8.equijoinOn [("l_suppkey", "s_suppkey")] (r, suppliers))
        |> V8.select (Expr.eq (Expr.col cSNKey, Expr.col cNKey))
        |> V8.groupBy [Col.any cNName] [Agg.sumExpr cRev discPriceE]
        |> V8.orderBy [Order.desc cRev, Order.asc cNName]

      (* Q9 *)
      val cNation = Col.string "nation"
      val cOYear = Col.int "o_year"
      val cAmount = Col.real "amount"
      val cSumProfit = Col.real "sum_profit"
      val q9Parts = V8.select (Expr.strContains (Expr.col cPName, #q9PartSubstr p)) parts
      val q9Ord =
        V8.equijoinOn [("p_partkey", "ps_partkey")] (q9Parts, partsupps)
        |> (fn r => V8.equijoinOn [("ps_suppkey", "s_suppkey")] (r, suppliers))
        |> (fn r => V8.equijoinOn [("s_nationkey", "n_nationkey")] (r, nations))
        |> (fn r => V8.equijoinOn [("p_partkey", "l_partkey"), ("ps_suppkey", "l_suppkey")] (r, lineitems))
        |> (fn r => V8.equijoinOn [("l_orderkey", "o_orderkey")] (r, orders))
        |> V8.extend (cOYear, Expr.map (fn dt => #year (CivilDate.toYmd dt)) (Expr.col cODate))
        |> V8.extend (cAmount, Expr.sub (discPriceE, Expr.mul (Expr.col cPsCost, Expr.col cLQty)))
        |> V8.renameCols [("n_name", "nation")]
        |> V8.groupBy [Col.any cNation, Col.any cOYear] [Agg.sum (cSumProfit, cAmount)]
        |> V8.orderBy [Order.asc cNation, Order.desc cOYear]

      (* Q21 *)
      val cNumwait = Col.int "numwait"
      val cL2SKey = Col.int "l2_suppkey"
      val cL3SKey = Col.int "l3_suppkey"
      val q21Nat = V8.select (Expr.eq (Expr.col cNName, Expr.litStr (#q21Nation p))) nations
      val q21Sup =
        V8.equijoinOn [("n_nationkey", "s_nationkey")] (q21Nat, suppliers)
        |> V8.project [Col.any cSKey, Col.any cSName]
      val q21Ord =
        V8.select (Expr.eq (Expr.col cOStat, Expr.litStr "F")) orders
        |> V8.project [Col.any cOKey]
      val lLate =
        V8.select (Expr.gt (Expr.col cLRec, Expr.col cLComm)) lineitems
        |> V8.project [Col.any cLOKey, Col.any cLSKey, Col.any cLLNum]
      val q21Cand =
        V8.equijoinOn [("s_suppkey", "l_suppkey")] (q21Sup, lLate)
        |> (fn r => V8.equijoinOn [("l_orderkey", "o_orderkey")] (r, q21Ord))
      val lLateKeys = V8.project [Col.any cLOKey, Col.any cLSKey] lLate
      val lAllKeys = V8.project [Col.any cLOKey, Col.any cLSKey] lineitems
      val hasOtherSupp =
        V8.equijoinOn [("l_orderkey", "l_orderkey")]
          (lLateKeys, V8.renameCols [("l_suppkey", "l2_suppkey")] lAllKeys)
        |> V8.select (Expr.ne (Expr.col cLSKey, Expr.col cL2SKey))
        |> V8.project [Col.any cLOKey, Col.any cLSKey]
      val hasOtherLateSupp =
        V8.equijoinOn [("l_orderkey", "l_orderkey")]
          (lLateKeys, V8.renameCols [("l_suppkey", "l3_suppkey")] lLateKeys)
        |> V8.select (Expr.ne (Expr.col cLSKey, Expr.col cL3SKey))
        |> V8.project [Col.any cLOKey, Col.any cLSKey]
      val q21OrdRes =
        q21Cand
        |> (fn r => V8.semijoin [Col.any cLOKey, Col.any cLSKey] (r, hasOtherSupp))
        |> (fn r => V8.antijoin [Col.any cLOKey, Col.any cLSKey] (r, hasOtherLateSupp))
        |> V8.groupBy [Col.any cSName] [Agg.count cNumwait]
        |> V8.orderBy [Order.desc cNumwait, Order.asc cSName]
        |> V8.orderedHead 100
    in
      [
        (UcContract.uc02Q1, toCanonOrd UcContract.uc02Q1 q1Ord),
        (UcContract.uc02Q3, toCanonOrd UcContract.uc02Q3 q3Ord),
        (UcContract.uc02Q5, toCanonOrd UcContract.uc02Q5 q5Ord),
        (UcContract.uc02Q9, toCanonOrd UcContract.uc02Q9 q9Ord),
        (UcContract.uc02Q21, toCanonOrd UcContract.uc02Q21 q21OrdRes)
      ]
    end

  (* ================================================================ *)
  (* UC3: OLTP Keyed Lookups, Range Scans & Persistent Snapshots      *)
  (* ================================================================ *)

  fun runUc3 () : (string * ParityHarness.table) list =
    let
      val cAccId = Col.int "accountId"
      val cBranch = Col.string "branch"
      val cTier = Col.int "tier"
      val cBalance = Col.real "balance"
      val cStatus = Col.string "status"

      val r0Base = V8.fromColumnsWithKey [Col.any cAccId] [
        Col.fromList cAccId (List.map #accountId UcData.uc3InitialAccounts),
        Col.fromList cBranch (List.map #branch UcData.uc3InitialAccounts),
        Col.fromList cTier (List.map #tier UcData.uc3InitialAccounts),
        Col.fromList cBalance (List.map #balance UcData.uc3InitialAccounts),
        Col.fromList cStatus (List.map #status UcData.uc3InitialAccounts)
      ]
      val oltp0 = V8.toOltp [Col.any cAccId] r0Base

      fun rowToCells (a : UcData.oltp_account) : Col.col_data list =
        [Col.fromList cAccId [#accountId a],
         Col.fromList cBranch [#branch a],
         Col.fromList cTier [#tier a],
         Col.fromList cBalance [#balance a],
         Col.fromList cStatus [#status a]]

      fun applyOp (op1 : UcData.oltp_op, tbl : Oltp.t) : Oltp.t =
        case op1 of
          UcData.OInsert a => Oltp.insert (rowToCells a) tbl
        | UcData.OUpsert a => Oltp.upsert (rowToCells a) tbl
        | UcData.ODelete k => Oltp.deleteInt k tbl

      val oltp1 = List.foldl applyOp oltp0 UcData.uc3Batch

      val {lo, hi} = UcData.uc3RangeBounds
      val rngRows = Oltp.rangeLookup {
        lo = SOME (Col.fromList cAccId [lo]),
        hi = SOME (Col.fromList cAccId [hi]),
        inclusiveLo = true,
        inclusiveHi = true
      } oltp1
      val rngVec = Vector.fromList rngRows
      val nRng = Vector.length rngVec
      val rngRel = V8.fromColumns [
        Col.tabulateOpt cAccId nRng (fn i => Option.map (Col.unboxExn cAccId) (Vector.sub (Vector.sub (rngVec, i), 0))),
        Col.tabulateOpt cBranch nRng (fn i => Option.map (Col.unboxExn cBranch) (Vector.sub (Vector.sub (rngVec, i), 1))),
        Col.tabulateOpt cTier nRng (fn i => Option.map (Col.unboxExn cTier) (Vector.sub (Vector.sub (rngVec, i), 2))),
        Col.tabulateOpt cBalance nRng (fn i => Option.map (Col.unboxExn cBalance) (Vector.sub (Vector.sub (rngVec, i), 3))),
        Col.tabulateOpt cStatus nRng (fn i => Option.map (Col.unboxExn cStatus) (Vector.sub (Vector.sub (rngVec, i), 4)))
      ]
      val oltpOrd =
        rngRel
        |> V8.select (Expr.eq (Expr.col cBranch, Expr.litStr UcData.uc3SecondaryBranch))
        |> V8.orderBy [Order.asc cAccId]

      fun sumBalance (tbl : Oltp.t) : real =
        let
          val cSum = Col.real "sum_bal"
          val rel = V8.fromOltp tbl
          val g = V8.aggAll [Agg.sum (cSum, cBalance)] rel
          val v = V8.getColOpt cSum g
        in
          if Vector.length v = 0 then 0.0
          else Option.getOpt (Vector.sub (v, 0), 0.0)
        end

      val probeFound =
        List.foldl (fn (k, acc) =>
          case Oltp.lookupInt k oltp0 of
            SOME _ => acc + 1
          | NONE => acc) 0 UcData.uc3ProbeKeys

      val conflictCaught =
        (ignore (Oltp.insert (rowToCells UcData.uc3ConflictRow) oltp0); false)
        handle V8Oltp.KeyConflict _ => true
             | V8.KeyConflict _ => true

      val idempotentOltp = Oltp.insert (rowToCells UcData.uc3IdempotentRow) oltp0
      val idempotentOk = Oltp.size idempotentOltp = Oltp.size oltp0

      val cMetric = Col.string "metric"
      val cIntVal = Col.int "intVal"
      val cRealVal = Col.real "realVal"

      val snapRel = V8.fromColumnsWithKey [Col.any cMetric] [
        Col.fromList cMetric ["before_batch_count", "after_batch_count", "probe_found_count", "conflict_caught"],
        Col.fromList cIntVal [Oltp.size oltp0, Oltp.size oltp1, probeFound,
                              if conflictCaught andalso idempotentOk then 1 else 0],
        Col.fromList cRealVal [sumBalance oltp0, sumBalance oltp1, 0.0, 0.0]
      ]
    in
      [
        (UcContract.uc03Oltp, toCanonOrd UcContract.uc03Oltp oltpOrd),
        (UcContract.uc03Snapshot, toCanonRel UcContract.uc03Snapshot snapRel)
      ]
    end

  (* ================================================================ *)
  (* UC4: Pandas Messy ETL, Reshaping & Missing Data                  *)
  (* ================================================================ *)

  fun runUc4 () : (string * ParityHarness.table) list =
    let
      val cId = Col.int "id"
      val cRegion = Col.string "region"
      val cProduct = Col.string "product"
      val cAmount = Col.real "amount"
      val cNote = Col.string "note"

      val rawCsv = V8.fromCsvString {
        schema = [Col.any cId, Col.any cRegion, Col.any cProduct, Col.any cAmount, Col.any cNote],
        hasHeader = true,
        delim = #","
      } UcData.uc4DirtyCsv

      val rawAmounts =
        List.mapPartial (fn SOME x => if Real.isFinite x then SOME x else NONE | NONE => NONE)
          (Col.toOptList cAmount (V8.colData (rawCsv, "amount")))

      val etlBase =
        rawCsv
        |> V8.select (Expr.notb (Expr.eq (Expr.col cNote, Expr.litStr "Drop if null")))
        |> V8.orderBy [Order.asc cId]
        |> V8.toRel
        |> V8.distinctOn [Col.any cRegion, Col.any cProduct, Col.any cAmount, Col.any cNote]
        |> V8.extend (cNote, Expr.coalesce (Expr.col cNote, Expr.litStr "N/A"))

      val cMeanAmt = Col.real "mean_amount"
      val prodMeans =
        V8.groupBy [Col.any cProduct] [Agg.mean (cMeanAmt, cAmount)] etlBase

      val etlRel =
        V8.leftJoin [Col.any cProduct] (etlBase, prodMeans)
        |> V8.extend (cAmount, Expr.coalesce (Expr.col cAmount, Expr.col cMeanAmt))
        |> V8.project [Col.any cId, Col.any cRegion, Col.any cProduct, Col.any cAmount, Col.any cNote]

      val cleanAmounts = Col.toList cAmount (V8.colData (etlRel, "amount"))

      val sRaw = Stats.summarize (Vector.fromList rawAmounts)
      val sClean = Stats.summarize (Vector.fromList cleanAmounts)

      val cMetric = Col.string "metric"
      val cCount = Col.int "count"
      val cMean = Col.real "mean"
      val cStd = Col.real "std"
      val cMin = Col.real "min"
      val cMed = Col.real "median"
      val cMax = Col.real "max"

      val descRel = V8.fromColumnsWithKey [Col.any cMetric] [
        Col.fromList cMetric ["amount_raw", "amount_clean"],
        Col.fromList cCount [#n sRaw, #n sClean],
        Col.fromList cMean [#mean sRaw, #mean sClean],
        Col.fromList cStd [#sd sRaw, #sd sClean],
        Col.fromList cMin [#min sRaw, #min sClean],
        Col.fromList cMed [#median sRaw, #median sClean],
        Col.fromList cMax [#max sRaw, #max sClean]
      ]

      (* Pivot & Melt *)
      val cSales = Col.real "sales"
      val pivotSrc = V8.fromColumns [
        Col.fromList cRegion (List.map #region UcData.uc4StaticPivotRows),
        Col.fromList cProduct (List.map #product UcData.uc4StaticPivotRows),
        Col.fromList cSales (List.map #sales UcData.uc4StaticPivotRows)
      ]
      val pivotRel =
        V8.pivot {
          index = [Col.any cRegion],
          columns = Col.any cProduct,
          values = Col.any cSales,
          agg = "sum"
        } pivotSrc
      val meltRel =
        V8.melt {
          idVars = [Col.any cRegion],
          valueVars = [
            Col.any (Col.real "Laptop"),
            Col.any (Col.real "Phone"),
            Col.any (Col.real "Tablet")
          ],
          varName = "product",
          valName = "sales"
        } pivotRel

      (* Explode *)
      val cItemId = Col.int "itemId"
      val cTitle = Col.string "title"
      val cTags = Col.listOf ("tags", Col.string "tag")
      val cTag = Col.string "tag"
      val nestedRel = V8.fromColumnsWithKey [Col.any cItemId] [
        Col.fromList cItemId (List.map #itemId UcData.uc4NestedTagRows),
        Col.fromList cTitle (List.map #title UcData.uc4NestedTagRows),
        Col.fromList cTags (List.map #tags UcData.uc4NestedTagRows)
      ]
      val explodeRel =
        nestedRel
        |> V8.explode (cTags, cTag)
        |> V8.project [Col.any cItemId, Col.any cTag]
    in
      [
        (UcContract.uc04Etl, toCanonRel UcContract.uc04Etl etlRel),
        (UcContract.uc04Describe, toCanonRel UcContract.uc04Describe descRel),
        (UcContract.uc04Pivot, toCanonRel UcContract.uc04Pivot pivotRel),
        (UcContract.uc04Melt, toCanonRel UcContract.uc04Melt meltRel),
        (UcContract.uc04Explode, toCanonRel UcContract.uc04Explode explodeRel)
      ]
    end

  (* ================================================================ *)
  (* UC5: Financial & Calendar Time Series + PlotCalendar SVG         *)
  (* ================================================================ *)

  fun runUc5 () : (string * ParityHarness.table) list =
    let
      val cTradeId = Col.int "tradeId"
      val cQuoteId = Col.int "quoteId"
      val cSymbol = Col.string "symbol"
      val cTsMs = Col.int "tsMs"
      val cQuoteTsMs = Col.int "quoteTsMs"
      val cTradePx = Col.real "tradePx"
      val cBidPx = Col.real "bidPx"
      val cAskPx = Col.real "askPx"
      val cQty = Col.int "qty"

      val tradesOrd =
        V8.fromColumnsWithKey [Col.any cTradeId] [
          Col.fromList cTradeId (List.map #tradeId UcData.uc5Trades),
          Col.fromList cSymbol (List.map #symbol UcData.uc5Trades),
          Col.fromList cTsMs (List.map #tsMs UcData.uc5Trades),
          Col.fromList cTradePx (List.map #tradePx UcData.uc5Trades),
          Col.fromList cQty (List.map #qty UcData.uc5Trades)
        ]
        |> V8.orderBy [Order.asc cTsMs]

      val quotesOrd =
        V8.fromColumnsWithKey [Col.any cQuoteId] [
          Col.fromList cQuoteId (List.map #quoteId UcData.uc5Quotes),
          Col.fromList cSymbol (List.map #symbol UcData.uc5Quotes),
          Col.fromList cTsMs (List.map #tsMs UcData.uc5Quotes),
          Col.fromList cBidPx (List.map #bidPx UcData.uc5Quotes),
          Col.fromList cAskPx (List.map #askPx UcData.uc5Quotes)
        ]
        |> V8.extend (cQuoteTsMs, Expr.col cTsMs)
        |> V8.orderBy [Order.asc cTsMs]

      val asofOrd =
        V8.asofJoin {
          by = [Col.any cSymbol],
          on = cTsMs,
          direction = Order.backward
        } (tradesOrd, quotesOrd)
        |> V8.toRel
        |> V8.extend (cBidPx,
             Expr.ifThenElse (
               Expr.andb (
                 Expr.isNotNull (Expr.col cQuoteTsMs),
                 Expr.le (
                   Expr.subInt (Expr.col cTsMs, Expr.col cQuoteTsMs),
                   Expr.litInt UcData.uc5AsofToleranceMs)),
               Expr.col cBidPx,
               Expr.litNull ()))
        |> V8.project [Col.any cTradeId, Col.any cSymbol, Col.any cTsMs, Col.any cTradePx, Col.any cBidPx]
        |> V8.orderBy [Order.asc cSymbol, Order.asc cTradeId]

      (* OHLCV resampling *)
      val cDate = Col.date "date"
      val cSeq = Col.int "seq"
      val cPrice = Col.real "price"
      val cVol = Col.real "volume"
      val cOpen = Col.real "open"
      val cHigh = Col.real "high"
      val cLow = Col.real "low"
      val cClose = Col.real "close"

      val barsOrd =
        V8.fromColumnsWithKey [Col.any cSymbol, Col.any cDate, Col.any cSeq] [
          Col.fromList cSymbol (List.map #symbol UcData.uc5IntradayBars),
          Col.fromList cDate (List.map #date UcData.uc5IntradayBars),
          Col.fromList cSeq (List.map #seq UcData.uc5IntradayBars),
          Col.fromList cPrice (List.map #price UcData.uc5IntradayBars),
          Col.fromList cVol (List.map #volume UcData.uc5IntradayBars)
        ]
        |> V8.orderBy [Order.asc cSymbol, Order.asc cDate, Order.asc cSeq]

      val ohlcvOrd =
        barsOrd
        |> V8.toRel
        |> V8.groupBy [Col.any cSymbol, Col.any cDate] [
             Agg.first (cOpen, cPrice),
             Agg.max (cHigh, cPrice),
             Agg.min (cLow, cPrice),
             Agg.last (cClose, cPrice),
             Agg.sum (cVol, cVol)
           ]
        |> V8.orderBy [Order.asc cSymbol, Order.asc cDate]

      val ohlcvRel = V8.toRel ohlcvOrd

      (* Windowed indicators *)
      val cPrevClose = Col.real "prevClose"
      val cRet = Col.real "ret"
      val cSma20 = Col.real "sma20"
      val cVol20 = Col.real "vol20"
      val cCumMax = Col.real "cumMax"
      val cDrawdown = Col.real "drawdown"
      val cRank = Col.int "rank"
      val cRowNum = Col.int "rn"

      val rankRel =
        V8.window [Col.any cSymbol] [Order.desc cClose] [Win.rank cRank] ohlcvRel
        |> V8.toRel
        |> V8.project [Col.any cSymbol, Col.any cDate, Col.any cRank]

      val tsAll =
        V8.window [Col.any cSymbol] [Order.asc cDate] [
          Win.lag {out = cPrevClose, src = cClose, offset = 1, default = NONE},
          Win.rolling {out = cSma20, src = cClose, windowSize = 20, minPeriods = 20, aggOp = Win.RollMean},
          Win.rolling {out = cVol20, src = cClose, windowSize = 20, minPeriods = 20, aggOp = Win.RollStd},
          Win.cummax (cCumMax, cClose),
          Win.rowNumber cRowNum
        ] ohlcvRel
        |> V8.toRel
        |> (fn r => V8.equijoin [Col.any cSymbol, Col.any cDate] (r, rankRel))
        |> V8.extend (cRet, Expr.divReal (Expr.sub (Expr.col cClose, Expr.col cPrevClose), Expr.col cPrevClose))
        |> V8.extend (cDrawdown, Expr.divReal (Expr.sub (Expr.col cClose, Expr.col cCumMax), Expr.col cCumMax))

      (* Render AAPL SVG chart via UcData.renderUc5Chart *)
      val aaplOrd =
        tsAll
        |> V8.select (Expr.eq (Expr.col cSymbol, Expr.litStr "AAPL"))
        |> V8.orderBy [Order.asc cDate]
      val aaplDates = Vector.foldr (op ::) [] (V8.orderedGetCol cDate aaplOrd)
      val aaplCloses = Vector.foldr (op ::) [] (V8.orderedGetCol cClose aaplOrd)
      val aaplSma20 = List.mapPartial (fn x => x) (Vector.foldr (op ::) [] (V8.orderedGetColOpt cSma20 aaplOrd))
      val aaplVol20 = List.mapPartial (fn x => x) (Vector.foldr (op ::) [] (V8.orderedGetColOpt cVol20 aaplOrd))
      val _ = UcData.renderUc5Chart "experiments/relation/usecases/out/uc5_v8.svg" {
        dates = aaplDates,
        closes = aaplCloses,
        sma20 = aaplSma20,
        vol20 = aaplVol20
      }

      val winOrd =
        tsAll
        |> V8.select (Expr.ge (Expr.col cRowNum, Expr.litInt 20))
        |> V8.project [
             Col.any cSymbol, Col.any cDate, Col.any cClose,
             Col.any cPrevClose, Col.any cRet,
             Col.any cSma20, Col.any cVol20,
             Col.any cDrawdown, Col.any cRank
           ]
        |> V8.orderBy [Order.asc cSymbol, Order.asc cDate]
    in
      [
        (UcContract.uc05Asof, toCanonOrd UcContract.uc05Asof asofOrd),
        (UcContract.uc05Ohlcv, toCanonOrd UcContract.uc05Ohlcv ohlcvOrd),
        (UcContract.uc05Window, toCanonOrd UcContract.uc05Window winOrd)
      ]
    end

  (* ================================================================ *)
  (* UC6: Cyclic Multi-Way Graph Patterns & Fixpoint via V8.wcojRel   *)
  (* ================================================================ *)

  fun runUc6 () : (string * ParityHarness.table) list =
    let
      val cSrc = Col.int "src"
      val cDst = Col.int "dst"
      val cA = Col.int "a"
      val cB = Col.int "b"
      val cC = Col.int "c"
      val cD = Col.int "d"

      val edges = V8.fromColumnsWithKey [Col.any cSrc, Col.any cDst] [
        Col.fromList cSrc (List.map #src UcData.uc6GraphEdges),
        Col.fromList cDst (List.map #dst UcData.uc6GraphEdges)
      ]

      val edgesLt = V8.select (Expr.lt (Expr.col cSrc, Expr.col cDst)) edges

      (* Triangles: x < y < z, E(x,y) /\ E(y,z) /\ E(z,x) via WCOJ *)
      val triRel = V8.wcojRel {
        atoms = [(["x", "y"], edgesLt), (["y", "z"], edgesLt), (["z", "x"], edges)],
        varOrder = ["x", "y", "z"]
      }

      (* 4-cliques: a < b < c < d, all 6 directed pairs present via WCOJ *)
      val clique4Rel = V8.wcojRel {
        atoms = [
          (["a", "b"], edgesLt),
          (["b", "c"], edgesLt),
          (["a", "c"], edgesLt),
          (["c", "d"], edgesLt),
          (["a", "d"], edgesLt),
          (["b", "d"], edgesLt)
        ],
        varOrder = ["a", "b", "c", "d"]
      }

      (* Diamonds: E(a,b)/\E(a,c)/\E(b,d)/\E(c,d), b < c, distinct endpoints via WCOJ *)
      val noLoop = V8.select (Expr.ne (Expr.col cSrc, Expr.col cDst)) edges
      val diamRel =
        V8.wcojRel {
          atoms = [
            (["a", "b"], noLoop),
            (["a", "c"], noLoop),
            (["b", "d"], noLoop),
            (["c", "d"], noLoop)
          ],
          varOrder = ["a", "b", "c", "d"]
        }
        |> V8.select (Expr.andb (Expr.lt (Expr.col cB, Expr.col cC), Expr.ne (Expr.col cA, Expr.col cD)))
        |> V8.project [Col.any cA, Col.any cB, Col.any cC, Col.any cD]

      (* BOM transitive closure via semi-naive fixpoint using V8.wcojRel *)
      val cParent = Col.int "parent"
      val cChild = Col.int "child"
      val cQty = Col.int "qty"
      val bomBase =
        V8.fromColumnsWithKey [Col.any cParent, Col.any cChild] [
          Col.fromList cParent (List.map #parent UcData.uc6BomEdges),
          Col.fromList cChild (List.map #child UcData.uc6BomEdges),
          Col.fromList cQty (List.map #qty UcData.uc6BomEdges)
        ]
        |> V8.project [Col.any cParent, Col.any cChild]
        |> V8.renameCols [("parent", "src"), ("child", "dst")]

      fun fixpoint (reach : V8.t, delta : V8.t) : V8.t =
        if V8.isEmpty delta then reach
        else
          let
            val stepRaw =
              V8.wcojRel {
                atoms = [(["src", "mid"], delta), (["mid", "dst"], bomBase)],
                varOrder = ["src", "dst", "mid"]
              }
              |> V8.project [Col.any cSrc, Col.any cDst]
            val newDelta = V8.difference (stepRaw, reach)
          in
            if V8.isEmpty newDelta then reach
            else fixpoint (V8.union (reach, newDelta), newDelta)
          end
      val reachRel = fixpoint (bomBase, bomBase)
    in
      [
        (UcContract.uc06Triangles, toCanonRel UcContract.uc06Triangles triRel),
        (UcContract.uc06Cliques4, toCanonRel UcContract.uc06Cliques4 clique4Rel),
        (UcContract.uc06Diamonds, toCanonRel UcContract.uc06Diamonds diamRel),
        (UcContract.uc06Reach, toCanonRel UcContract.uc06Reach reachRel)
      ]
    end

  (* ================================================================ *)
  (* UC7: Streaming Incremental View Maintenance via V8.Ivm (DBSP)      *)
  (* ================================================================ *)

  fun runUc7 () : (string * ParityHarness.table) list =
    let
      val custOrd : (int * string) OrdHash.t = OrdHash.pair (OrdHash.int, OrdHash.string)
      val ordRowOrd : (int * (int * real)) OrdHash.t =
        OrdHash.pair (OrdHash.int, OrdHash.pair (OrdHash.int, OrdHash.realTotal))
      val joinedOrd : (int * (string * real)) OrdHash.t =
        OrdHash.pair (OrdHash.int, OrdHash.pair (OrdHash.string, OrdHash.realTotal))
      val segCntOrd : (string * int) OrdHash.t = OrdHash.pair (OrdHash.string, OrdHash.int)
      val segAmtOrd : (string * real) OrdHash.t = OrdHash.pair (OrdHash.string, OrdHash.realTotal)

      val zActiveCusts =
        Ivm.fromList custOrd
          (List.mapPartial (fn c =>
            if #active c then SOME (#custId c, #segment c) else NONE) UcData.uc7Customers)
      val emptyCustDelta = Ivm.empty custOrd

      val zBaseOrders =
        Ivm.fromList ordRowOrd
          (List.mapPartial (fn o1 =>
            if #priority o1 <= 2 then SOME (#orderId o1, (#custId o1, #amount o1))
            else NONE) UcData.uc7Orders)

      val (jState0, zView0) = Ivm.initJoin {
        leftKey = fn (_, (cid, _)) => cid,
        rightKey = fn (cid, _) => cid,
        keyOrd = OrdHash.int,
        combine = fn ((oid, (_, amt)), (_, seg)) => (oid, (seg, amt)),
        outOrd = joinedOrd
      } (zBaseOrders, zActiveCusts)

      val (cntState0, zCnt0) = Ivm.initGroupSum {
        key = fn (_, (seg, _)) => seg,
        keyOrd = OrdHash.string,
        value = fn _ => 1,
        combine = fn (seg, cnt) => (seg, cnt),
        outOrd = segCntOrd
      } zView0

      val (amtState0, zAmt0) = Ivm.initGroupSumReal {
        key = fn (_, (seg, _)) => seg,
        keyOrd = OrdHash.string,
        value = fn (_, (_, amt)) => amt,
        combine = fn (seg, tot) => (seg, tot),
        outOrd = segAmtOrd
      } zView0

      fun totalsFromZ (zCnt : (string * int) Ivm.rel, zAmt : (string * real) Ivm.rel) : int * real =
        let
          val rowCnt = List.foldl (fn ((_, c), acc) => acc + c) 0 (Ivm.support zCnt)
          val totSum = List.foldl (fn ((_, a), acc) => acc + a) 0.0 (Ivm.support zAmt)
        in
          (rowCnt, totSum)
        end

      val (c0, s0) = totalsFromZ (zCnt0, zAmt0)

      fun stepBatch (b : UcData.uc7_batch,
                     (jSt, cSt, aSt, zCnt, zAmt, histRev : (int * int * real) list)) =
        let
          val dOrdItems =
            List.mapPartial (fn d =>
              let val o1 = #order d
              in if #priority o1 <= 2 then SOME ((#orderId o1, (#custId o1, #amount o1)), #sign d)
                 else NONE
              end) (#orderDeltas b)
          val dOrd = Ivm.fromWeightedList ordRowOrd dOrdItems
          val (jSt', dView) = Ivm.stepJoin (jSt, dOrd, emptyCustDelta)
          val (cSt', dCnt) = Ivm.groupSumDelta (cSt, dView)
          val (aSt', dAmt) = Ivm.groupSumRealDelta (aSt, dView)
          val zCnt' = Ivm.add (zCnt, dCnt)
          val zAmt' = Ivm.add (zAmt, dAmt)
          val (cb, sb) = totalsFromZ (zCnt', zAmt')
        in
          (jSt', cSt', aSt', zCnt', zAmt', (#batchId b, cb, sb) :: histRev)
        end

      val (_, _, _, zCntFinal, zAmtFinal, histRev) =
        List.foldl stepBatch (jState0, cntState0, amtState0, zCnt0, zAmt0, [(0, c0, s0)]) UcData.uc7Batches
      val histList = List.rev histRev

      val cntPairs = Ivm.support zCntFinal
      val amtPairs = Ivm.support zAmtFinal

      val cSegment = Col.string "segment"
      val cOrderCount = Col.int "orderCount"
      val cTotalAmount = Col.real "totalAmount"

      val cntRel = V8.fromColumnsWithKey [Col.any cSegment] [
        Col.fromList cSegment (List.map #1 cntPairs),
        Col.fromList cOrderCount (List.map #2 cntPairs)
      ]
      val amtRel = V8.fromColumnsWithKey [Col.any cSegment] [
        Col.fromList cSegment (List.map #1 amtPairs),
        Col.fromList cTotalAmount (List.map #2 amtPairs)
      ]
      val ivmRel = V8.equijoin [Col.any cSegment] (cntRel, amtRel)

      val cBatchId = Col.int "batchId"
      val cRowCount = Col.int "rowCount"
      val cTotalSum = Col.real "totalSum"
      val histOrd =
        V8.fromColumnsWithKey [Col.any cBatchId] [
          Col.fromList cBatchId (List.map #1 histList),
          Col.fromList cRowCount (List.map #2 histList),
          Col.fromList cTotalSum (List.map #3 histList)
        ]
        |> V8.orderBy [Order.asc cBatchId]
    in
      [
        (UcContract.uc07Ivm, toCanonRel UcContract.uc07Ivm ivmRel),
        (UcContract.uc07History, toCanonOrd UcContract.uc07History histOrd)
      ]
    end

  (* ================================================================ *)
  (* UC8: Arbitrary SML '97 Domain Columns via V8.Col.custom          *)
  (* ================================================================ *)

  fun runUc8 () : (string * ParityHarness.table) list =
    let
      val realInfOrdHash : RealInf.t OrdHash.t = {
        compare = fn (x, y) => #compare OrdHash.realTotal (RealInf.toReal x, RealInf.toReal y),
        hash = fn x => #hash OrdHash.realTotal (RealInf.toReal x),
        show = UcData.showRealInf
      }

      val realBallOrdHash : RealBall.t OrdHash.t = {
        compare = fn (a, b) =>
          let
            val ma = BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid a)
            val mb = BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid b)
          in
            #compare OrdHash.realTotal (ma, mb)
          end,
        hash = fn a =>
          #hash OrdHash.realTotal (BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid a)),
        show = UcData.showRealBall
      }

      val cInstId = Col.int "instId"
      val cRating = Col.custom {name = "rating", ordHash = UcData.creditRatingOrdHash}
      val cWeight = Col.rational "weight"
      val cSpreadInf = Col.custom {name = "spreadInf", ordHash = realInfOrdHash}
      val cSpreadBall = Col.custom {name = "spreadBall", ordHash = realBallOrdHash}
      val cMaturity = Col.date "maturity"
      val cRuleTerm = Col.custom {name = "ruleTerm", ordHash = UcData.termOrdHash}
      val cMaxRiskWeight = Col.rational "maxRiskWeight"
      val cInvGrade = Col.bool "investmentGrade"

      val instRel = V8.fromColumnsWithKey [Col.any cInstId] [
        Col.fromList cInstId (List.map #instId UcData.uc8Instruments),
        Col.fromList cRating (List.map #rating UcData.uc8Instruments),
        Col.fromList cWeight (List.map #weight UcData.uc8Instruments),
        Col.fromList cSpreadInf (List.map #spreadInf UcData.uc8Instruments),
        Col.fromList cSpreadBall (List.map #spreadBall UcData.uc8Instruments),
        Col.fromList cMaturity (List.map #maturity UcData.uc8Instruments),
        Col.fromList cRuleTerm (List.map #ruleTerm UcData.uc8Instruments)
      ]

      val metaRel = V8.fromColumnsWithKey [Col.any cRating] [
        Col.fromList cRating (List.map #rating UcData.uc8RatingMeta),
        Col.fromList cMaxRiskWeight (List.map #maxRiskWeight UcData.uc8RatingMeta),
        Col.fromList cInvGrade (List.map #investmentGrade UcData.uc8RatingMeta)
      ]

      val thresh = Rational.make (IntInf.fromInt 1, IntInf.fromInt 5)

      val cRatingStr = Col.string "ratingStr"
      val cWeightStr = Col.string "weightStr"
      val cSpreadMid = Col.real "spreadBallMid"
      val cTermStr = Col.string "termStr"

      val domOrd =
        V8.equijoin [Col.any cRating] (instRel, metaRel)
        |> V8.select (Expr.gt (Expr.col cWeight, Expr.litTyped (OrdHash.rational, thresh)))
        |> V8.extend (cRatingStr, Expr.map UcData.creditRatingToString (Expr.col cRating))
        |> V8.extend (cWeightStr, Expr.map Rational.toString (Expr.col cWeight))
        |> V8.extend (cSpreadMid,
             Expr.map (fn b => BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid b))
               (Expr.col cSpreadBall))
        |> V8.extend (cTermStr, Expr.map UcData.showTerm (Expr.col cRuleTerm))
        |> V8.project [
             Col.any cInstId, Col.any cRatingStr, Col.any cWeightStr,
             Col.any cSpreadMid, Col.any cMaturity, Col.any cTermStr, Col.any cInvGrade
           ]
        |> V8.renameCols [("ratingStr", "rating"), ("weightStr", "weight"), ("spreadBallMid", "spreadBall")]
        |> V8.orderBy [Order.asc cInstId]
    in
      [(UcContract.uc08Domains, toCanonOrd UcContract.uc08Domains domOrd)]
    end

  (* ================================================================ *)
  (* UC10: FD Preservation & BCNF/3NF Pipeline                        *)
  (* ================================================================ *)

  fun runUc10 () : (string * ParityHarness.table) list =
    let
      val cZip = Col.string "zip"
      val cCity = Col.string "city"
      val cState = Col.string "state"
      val cDept = Col.string "dept"
      val cEmpId = Col.int "empId"
      val cSalary = Col.real "salary"
      val cCourse = Col.string "course"
      val cRoom = Col.string "room"
      val cSlot = Col.string "slot"

      fun mkCols (rows : UcData.uc10_row list) : Col.col_data list =
        [Col.fromList cZip (List.map #zip rows),
         Col.fromList cCity (List.map #city rows),
         Col.fromList cState (List.map #state rows),
         Col.fromList cDept (List.map #dept rows),
         Col.fromList cEmpId (List.map #empId rows),
         Col.fromList cSalary (List.map #salary rows),
         Col.fromList cCourse (List.map #course rows),
         Col.fromList cRoom (List.map #room rows),
         Col.fromList cSlot (List.map #slot rows)]

      val validRel = V8.fromColumnsRaw {
        columns = mkCols UcData.uc10ValidRows,
        fds = UcData.uc10TargetFds,
        rejectNaN = true
      }

      (* 1. closure_zip *)
      val zipClos = FdSet.closure (V8.fds validRel, FdSet.setFromList ["zip"])
      val check1 = FdSet.setEqual (zipClos, FdSet.setFromList ["zip", "city", "state"])

      (* 2. project_key_synth *)
      val projRel = V8.projectNames
        ["zip", "city", "dept", "empId", "salary", "course", "room", "slot"] validRel
      val expectedKey = FdSet.setFromList ["zip", "dept", "empId", "course", "room"]
      val cands = V8.keyCols projRel
      val check2 = List.exists (fn k => FdSet.setEqual (FdSet.setFromList k, expectedKey)) cands

      (* 3. bcnf_full_false *)
      val fullBcnf = FdSet.isBcnf {
        universe = FdSet.setFromList (V8.colNames validRel),
        fds = V8.fds validRel
      }
      val check3 = not fullBcnf

      (* 4. bcnf_zip_true *)
      val zipRel = V8.projectNames ["zip", "city", "state"] validRel
      val check4 = FdSet.isBcnf {
        universe = FdSet.setFromList (V8.colNames zipRel),
        fds = V8.fds zipRel
      }

      (* 5. verify_valid_none *)
      val validCheck = FdSet.verifyOnRows {fds = V8.fds validRel, get = UcData.uc10GetAttr} UcData.uc10ValidRows
      val check5 = not (Option.isSome validCheck)

      (* 6. verify_violating_some (also verified via V8.KeyConflict on FD projection key) *)
      val violCheck = FdSet.verifyOnRows {fds = UcData.uc10TargetFds, get = UcData.uc10GetAttr} UcData.uc10ViolatingRows
      val v8Caught =
        let
          val violZipRel =
            V8.fromColumns (mkCols UcData.uc10ViolatingRows)
            |> V8.projectNames ["zip", "city", "state"]
            |> V8.distinct
        in
          (ignore (V8.addKey [Col.any cZip] violZipRel); false)
          handle V8.KeyConflict _ => true
        end
      val check6 = Option.isSome violCheck andalso v8Caught

      val cCheckName = Col.string "checkName"
      val cPassed = Col.bool "passed"
      val cDetail = Col.string "detail"

      val fdRel = V8.fromColumnsWithKey [Col.any cCheckName] [
        Col.fromList cCheckName [
          "closure_zip", "project_key_synth", "bcnf_full_false",
          "bcnf_zip_true", "verify_valid_none", "verify_violating_some"
        ],
        Col.fromList cPassed [check1, check2, check3, check4, check5, check6],
        Col.fromList cDetail [
          String.concatWith "," (FdSet.setToList zipClos),
          String.concatWith "," (FdSet.setToList expectedKey),
          "isBcnf=" ^ Bool.toString fullBcnf,
          "isBcnf=" ^ Bool.toString check4,
          "none=" ^ Bool.toString check5,
          "detected=" ^ Bool.toString check6
        ]
      ]

      val bcnfRel = V8.projectNames ["zip", "city", "state", "dept", "empId", "salary"] validRel
    in
      [
        (UcContract.uc10Fd, toCanonRel UcContract.uc10Fd fdRel),
        (UcContract.uc10Bcnf, toCanonRel UcContract.uc10Bcnf bcnfRel)
      ]
    end

  (* ================================================================ *)
  (* UC12a & UC12b: SQLite Round-Trip & 100k Pushdown Probe           *)
  (* ================================================================ *)

  fun extractSqliteFetched (optP : V8Plan.plan) : int =
    let
      fun go p =
        case p of
          V8Plan.Scan _ => 0
        | V8Plan.SqliteScan sq =>
            (case #tracker sq of SOME tr => SqliteBridge.fetchedRows tr | NONE => 0)
        | V8Plan.Filter (inp, _) => go inp
        | V8Plan.Project (inp, _) => go inp
        | V8Plan.WithCols (inp, _) => go inp
        | V8Plan.Join {left, right, ...} => go left + go right
        | V8Plan.GroupBy {input, ...} => go input
        | V8Plan.Sort {input, ...} => go input
        | V8Plan.Window {input, ...} => go input
        | V8Plan.Limit {input, ...} => go input
        | V8Plan.Union {left, right, ...} => go left + go right
        | V8Plan.Distinct {input, ...} => go input
        | V8Plan.AsofJoin {left, right, ...} => go left + go right
        | V8Plan.Explode {input, ...} => go input
        | V8Plan.Pivot {input, ...} => go input
        | V8Plan.Melt {input, ...} => go input
    in
      go optP
    end

  fun runUc12 () : (string * ParityHarness.table) list * UcContract.pushdown_telemetry list =
    let
      (* UC12a: 20k SQLite roundtrip *)
      val ds20k = UcData.uc12aDataset 20000
      val cId = Col.int "id"
      val cBucket = Col.int "bucket"
      val cCode = Col.string "code"
      val cValReal = Col.real "valReal"
      val cRowCount = Col.int "rowCount"
      val cTotalVal = Col.real "totalVal"

      val uc12aSrc = V8.fromColumnsWithKey [Col.any cId] [
        Col.fromList cId (List.map #id ds20k),
        Col.fromList cBucket (List.map #bucket ds20k),
        Col.fromList cCode (List.map #code ds20k),
        Col.fromList cValReal (List.map #valReal ds20k)
      ]

      val uc12aTable =
        Sqlite.withMemory (fn db =>
          let
            val () = V8.toSqlite (db, "uc12a_tbl", uc12aSrc)
            val uc12aRel =
              V8.fromSqlite (db, "uc12a_tbl", [
                Col.any cId, Col.any cBucket, Col.any cCode, Col.any cValReal
              ])
              |> V8.select (Expr.eq (Expr.modInt (Expr.col cId, Expr.litInt 2), Expr.litInt 0))
              |> V8.groupBy [Col.any cBucket] [
                   Agg.count cRowCount,
                   Agg.sum (cTotalVal, cValReal)
                 ]
          in
            toCanonRel UcContract.uc12aRoundtrip uc12aRel
          end)

      (* UC12b: 100k on-disk SQLite DB *)
      val dbPath = "/tmp/rune_uc12b_v8.sqlite"
      val info = UcData.buildUc12bDb dbPath

      val cFactId = Col.int "fact_id"
      val cDimId = Col.int "dim_id"
      val cRegion = Col.string "region"
      val cDimCat = Col.string "dim_cat"
      val cWeight = Col.real "weight"
      val cAmount = Col.real "amount"
      val cQty = Col.int "qty"
      val cTag = Col.string "tag"
      val cNFacts = Col.int "n_facts"
      val cTotalAmt = Col.real "total_amt"

      fun runPushdownAndHybrid () =
        Sqlite.withDb dbPath (fn db =>
          let
            val factsSchema = [Col.any cFactId, Col.any cDimId, Col.any cAmount, Col.any cQty, Col.any cTag]
            val dimsSchema = [Col.any cDimId, Col.any cRegion, Col.any cDimCat, Col.any cWeight]

            (* uc12b_pushdown: full filter + join + projection + groupBy + orderBy + limit 10 pushdown *)
            val factsPush = V8.fromSqlite (db, "facts", factsSchema)
            val dimsPush = V8.fromSqlite (db, "dims", dimsSchema)
            val pushBase =
              V8.equijoin [Col.any cDimId] (
                V8.select (Expr.gt (Expr.col cAmount, Expr.litReal 50.0)) factsPush,
                V8.select (Expr.eq (Expr.col cDimCat, Expr.litStr "Hardware")) dimsPush
              )
              |> V8.groupBy [Col.any cRegion] [
                   Agg.count cNFacts,
                   Agg.sumExpr cTotalAmt (Expr.mul (Expr.col cAmount, Expr.col cWeight))
                 ]
            val pushPlan =
              V8Plan.Limit {
                input = V8Plan.Sort {
                  input = V8.planOf pushBase,
                  keys = [Order.desc cTotalAmt]
                },
                offset = 0,
                len = 10
              }
            val pushOpt = V8Opt.optimize pushPlan
            val pushFrame = V8Exec.exec pushOpt
            val pushFetched = extractSqliteFetched pushOpt
            val pushSql = V8Plan.toString pushOpt
            val pushRel = V8.fromColumns (
              List.tabulate (Vector.length (#columns pushFrame), fn i => Vector.sub (#columns pushFrame, i)))
            val pushOrd = V8.orderBy [Order.desc cTotalAmt] pushRel

            (* uc12b_hybrid: SQL join + WHERE filters pushed down into SQLite, local SML UDF residual *)
            val factsHyb = V8.fromSqlite (db, "facts", factsSchema)
            val dimsHyb = V8.fromSqlite (db, "dims", dimsSchema)
            val udfPred =
              Expr.orb (
                Expr.eq (Expr.col cTag, Expr.litStr "A"),
                Expr.map (fn a => Real.round a mod 3 = 0) (Expr.col cAmount)
              )
            val hybridLazy =
              V8.equijoin [Col.any cDimId] (
                factsHyb
                |> V8.select (Expr.gt (Expr.col cAmount, Expr.litReal 50.0))
                |> V8.select udfPred,
                V8.select (Expr.eq (Expr.col cDimCat, Expr.litStr "Hardware")) dimsHyb
              )
              |> V8.groupBy [Col.any cRegion] [
                   Agg.count cNFacts,
                   Agg.sumExpr cTotalAmt (Expr.mul (Expr.col cAmount, Expr.col cWeight))
                 ]
            val _ = V8.nrows hybridLazy
            val telHybrid = V8.lastTelemetry hybridLazy
            val hybridExpl = V8.explain hybridLazy
            val hybridOrd =
              hybridLazy
              |> V8.orderBy [Order.desc cTotalAmt]
              |> V8.orderedHead 10

            val tel1 : UcContract.pushdown_telemetry = {
              variant = variantName,
              workload = UcContract.uc12bPushdown,
              totalDbRows = #nFacts info,
              fetchedRows = pushFetched,
              pushedDown = pushFetched <= 10,
              notes = "V8.fromSqlite + V8Plan full SQL pushdown (WHERE/JOIN/GROUP BY/ORDER BY/LIMIT): " ^ pushSql
            }
            val tel2 : UcContract.pushdown_telemetry = {
              variant = variantName,
              workload = UcContract.uc12bHybrid,
              totalDbRows = #nFacts info,
              fetchedRows = #rowsFetched telHybrid,
              pushedDown = #pushedJoin telHybrid andalso #pushedFilter telHybrid andalso #rowsFetched telHybrid < #nFacts info,
              notes = "V8.fromSqlite SQL JOIN + WHERE pushdown with local SML UDF residual: " ^ hybridExpl
            }
          in
            (pushOrd, hybridOrd, [tel1, tel2])
          end)

      val (pushOrd, hybridOrd, telems) = runPushdownAndHybrid ()
      val () = (OS.FileSys.remove dbPath handle OS.SysErr _ => ())
    in
      (
        [
          (UcContract.uc12aRoundtrip, uc12aTable),
          (UcContract.uc12bPushdown, toCanonOrd UcContract.uc12bPushdown pushOrd),
          (UcContract.uc12bHybrid, toCanonOrd UcContract.uc12bHybrid hybridOrd)
        ],
        telems
      )
    end

  (* ================================================================ *)
  (* Public Entrypoints                                               *)
  (* ================================================================ *)

  fun report () : UcContract.variant_report =
    let
      val t1 = runUc1 ()
      val t2 = runUc2 ()
      val t3 = runUc3 ()
      val t4 = runUc4 ()
      val t5 = runUc5 ()
      val t6 = runUc6 ()
      val t7 = runUc7 ()
      val t8 = runUc8 ()
      val t10 = runUc10 ()
      val (t12, telems) = runUc12 ()
      val allTables = t1 @ t2 @ t3 @ t4 @ t5 @ t6 @ t7 @ t8 @ t10 @ t12
    in
      {
        result = {variant = variantName, tables = allTables},
        skipped = [],
        pushdowns = telems
      }
    end

  fun run () : ParityHarness.table list =
    List.map #2 (#tables (#result (report ())))
end
