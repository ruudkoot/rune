(* Canonical workload suite UC1..UC8, UC10, UC12a, UC12b for V2
   (Extensible Typed-Column Witnesses, M9). *)
structure UcV2 =
struct
  infix 0 |>
  fun x |> f = f x

  structure Col = V2.Col
  structure Expr = V2.Expr
  structure Agg = V2.Agg
  structure Order = V2.Order
  structure Win = V2.Win

  val variantName : string = "V2"

  fun toCanonRel (wl : string) (rel : V2.t) : ParityHarness.table =
    ParityHarness.canonicalize (V2.toCanonical wl rel)

  fun toCanonOrd (wl : string) (ord : V2.ordered) : ParityHarness.table =
    V2.toCanonicalOrdered wl ord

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

      val depts = V2.fromColumnsWithKey (
        [Col.fromList cDeptId (List.map #deptId UcData.uc1Depts),
         Col.fromList cDeptName (List.map #deptName UcData.uc1Depts),
         Col.fromList cBudget (List.map #budget UcData.uc1Depts)],
        [Col.any cDeptId])

      val emps = V2.fromColumnsWithKey (
        [Col.fromList cEmpId (List.map #empId UcData.uc1Emps),
         Col.fromList cEmpName (List.map #empName UcData.uc1Emps),
         Col.fromList cDeptId (List.map #deptId UcData.uc1Emps),
         Col.fromList cSalary (List.map #salary UcData.uc1Emps),
         Col.fromList cActive (List.map #active UcData.uc1Emps)],
        [Col.any cEmpId])

      val assigns = V2.fromColumnsWithKey (
        [Col.fromList cEmpId (List.map #empId UcData.uc1Assignments),
         Col.fromList cProjId (List.map #projId UcData.uc1Assignments),
         Col.fromList cHours (List.map #hours UcData.uc1Assignments)],
        [Col.any cEmpId, Col.any cProjId])

      val engProjs = V2.fromColumnsWithKey (
        [Col.fromList cProjId (List.map #projId UcData.uc1EngProjects)],
        [Col.any cProjId])

      val teamA = V2.fromColumns (
        [Col.fromList cEmpId (List.map #empId UcData.uc1SkillTeamA),
         Col.fromList cTag (List.map #tag UcData.uc1SkillTeamA)])

      val teamB = V2.fromColumns (
        [Col.fromList cEmpId (List.map #empId UcData.uc1SkillTeamB),
         Col.fromList cTag (List.map #tag UcData.uc1SkillTeamB)])

      (* uc01_ra *)
      val raTbl =
        emps
        |> V2.select (Expr.eq (Expr.col cActive, Expr.litBool true))
        |> (fn r => V2.naturalJoin (r, depts))
        |> V2.extend (cTotalComp,
             Expr.add (Expr.col cSalary, Expr.mul (Expr.litReal 0.01, Expr.col cBudget)))
        |> V2.project [Col.any cEmpId, Col.any cEmpName, Col.any cDeptName, Col.any cTotalComp]

      (* uc01_semijoin *)
      val semiTbl =
        V2.semijoin (emps, assigns)
        |> V2.project [Col.any cEmpId, Col.any cEmpName]

      (* uc01_antijoin *)
      val antiTbl =
        V2.antijoin (emps, assigns)
        |> V2.project [Col.any cEmpId, Col.any cEmpName]

      (* uc01_setops *)
      val setOpsTbl =
        V2.difference (V2.union (teamA, teamB), V2.intersect (teamA, teamB))
        |> V2.project [Col.any cEmpId, Col.any cTag]

      (* uc01_divide *)
      val divTbl =
        assigns
        |> V2.project [Col.any cEmpId, Col.any cProjId]
        |> (fn r => V2.divide (r, engProjs))
        |> (fn r => V2.naturalJoin (r, emps))
        |> V2.project [Col.any cEmpId, Col.any cEmpName]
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

      val regions = V2.fromColumnsWithKey (
        [Col.fromList cRKey (List.map #r_regionkey (#regions d)),
         Col.fromList cRName (List.map #r_name (#regions d))],
        [Col.any cRKey])

      val nations = V2.fromColumnsWithKey (
        [Col.fromList cNKey (List.map #n_nationkey (#nations d)),
         Col.fromList cNName (List.map #n_name (#nations d)),
         Col.fromList cNRKey (List.map #n_regionkey (#nations d))],
        [Col.any cNKey])

      val suppliers = V2.fromColumnsWithKey (
        [Col.fromList cSKey (List.map #s_suppkey (#suppliers d)),
         Col.fromList cSName (List.map #s_name (#suppliers d)),
         Col.fromList cSNKey (List.map #s_nationkey (#suppliers d))],
        [Col.any cSKey])

      val customers = V2.fromColumnsWithKey (
        [Col.fromList cCKey (List.map #c_custkey (#customers d)),
         Col.fromList cCNKey (List.map #c_nationkey (#customers d)),
         Col.fromList cCMkt (List.map #c_mktsegment (#customers d))],
        [Col.any cCKey])

      val parts = V2.fromColumnsWithKey (
        [Col.fromList cPKey (List.map #p_partkey (#parts d)),
         Col.fromList cPName (List.map #p_name (#parts d))],
        [Col.any cPKey])

      val partsupps = V2.fromColumnsWithKey (
        [Col.fromList cPsPKey (List.map #ps_partkey (#partsupps d)),
         Col.fromList cPsSKey (List.map #ps_suppkey (#partsupps d)),
         Col.fromList cPsCost (List.map #ps_supplycost (#partsupps d))],
        [Col.any cPsPKey, Col.any cPsSKey])

      val orders = V2.fromColumnsWithKey (
        [Col.fromList cOKey (List.map #o_orderkey (#orders d)),
         Col.fromList cOCust (List.map #o_custkey (#orders d)),
         Col.fromList cOStat (List.map #o_orderstatus (#orders d)),
         Col.fromList cODate (List.map #o_orderdate (#orders d)),
         Col.fromList cOPrio (List.map #o_shippriority (#orders d))],
        [Col.any cOKey])

      val lineitems = V2.fromColumnsWithKey (
        [Col.fromList cLOKey (List.map #l_orderkey (#lineitems d)),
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
         Col.fromList cLRec (List.map #l_receiptdate (#lineitems d))],
        [Col.any cLOKey, Col.any cLLNum])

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
        |> V2.select (Expr.le (Expr.col cLShip, Expr.litDate (#q1MaxShipDate p)))
        |> V2.groupBy [Col.any cLRet, Col.any cLStat] [
             Agg.sum (cSumQty, cLQty),
             Agg.sum (cSumBase, cLExt),
             Agg.sumExpr cSumDisc discPriceE,
             Agg.sumExpr cSumChg chargeE,
             Agg.mean (cAvgQty, cLQty),
             Agg.mean (cAvgPrice, cLExt),
             Agg.mean (cAvgDisc, cLDisc),
             Agg.count cCntOrd
           ]
        |> V2.orderBy [Order.asc (Col.any cLRet), Order.asc (Col.any cLStat)]

      (* Q3 *)
      val cRev = Col.real "revenue"
      val q3Cust = V2.select (Expr.eq (Expr.col cCMkt, Expr.litStr (#q3Segment p))) customers
      val q3Ords = V2.select (Expr.lt (Expr.col cODate, Expr.litDate (#q3Date p))) orders
      val q3Lines = V2.select (Expr.gt (Expr.col cLShip, Expr.litDate (#q3Date p))) lineitems
      val q3Ord =
        V2.equijoin [("c_custkey", "o_custkey")] (q3Cust, q3Ords)
        |> (fn r => V2.equijoin [("o_orderkey", "l_orderkey")] (r, q3Lines))
        |> V2.groupBy [Col.any cLOKey, Col.any cODate, Col.any cOPrio] [
             Agg.sumExpr cRev discPriceE
           ]
        |> V2.project [Col.any cLOKey, Col.any cRev, Col.any cODate, Col.any cOPrio]
        |> V2.orderBy [Order.desc (Col.any cRev), Order.asc (Col.any cODate), Order.asc (Col.any cLOKey)]
        |> V2.head 10

      (* Q5 *)
      val q5Reg = V2.select (Expr.eq (Expr.col cRName, Expr.litStr (#q5Region p))) regions
      val q5Ords =
        orders
        |> V2.select (Expr.andb (
             Expr.ge (Expr.col cODate, Expr.litDate (#q5StartDate p)),
             Expr.lt (Expr.col cODate, Expr.litDate (#q5EndDate p))))
      val q5Ord =
        V2.equijoin [("r_regionkey", "n_regionkey")] (q5Reg, nations)
        |> (fn r => V2.equijoin [("n_nationkey", "c_nationkey")] (r, customers))
        |> (fn r => V2.equijoin [("c_custkey", "o_custkey")] (r, q5Ords))
        |> (fn r => V2.equijoin [("o_orderkey", "l_orderkey")] (r, lineitems))
        |> (fn r => V2.equijoin [("l_suppkey", "s_suppkey")] (r, suppliers))
        |> V2.select (Expr.eq (Expr.col cSNKey, Expr.col cNKey))
        |> V2.groupBy [Col.any cNName] [Agg.sumExpr cRev discPriceE]
        |> V2.orderBy [Order.desc (Col.any cRev), Order.asc (Col.any cNName)]

      (* Q9 *)
      val cNation = Col.string "nation"
      val cOYear = Col.int "o_year"
      val cAmount = Col.real "amount"
      val cSumProfit = Col.real "sum_profit"
      val q9Parts = V2.select (Expr.strContains (Expr.col cPName, #q9PartSubstr p)) parts
      val q9Ord =
        V2.equijoin [("p_partkey", "ps_partkey")] (q9Parts, partsupps)
        |> (fn r => V2.equijoin [("ps_suppkey", "s_suppkey")] (r, suppliers))
        |> (fn r => V2.equijoin [("s_nationkey", "n_nationkey")] (r, nations))
        |> (fn r => V2.equijoin [("p_partkey", "l_partkey"), ("ps_suppkey", "l_suppkey")] (r, lineitems))
        |> (fn r => V2.equijoin [("l_orderkey", "o_orderkey")] (r, orders))
        |> V2.extend (cOYear, Expr.mapWith OrdHash.int (fn dt => #year (CivilDate.toYmd dt)) (Expr.col cODate))
        |> V2.extend (cAmount, Expr.sub (discPriceE, Expr.mul (Expr.col cPsCost, Expr.col cLQty)))
        |> V2.rename [("n_name", "nation")]
        |> V2.groupBy [Col.any cNation, Col.any cOYear] [Agg.sum (cSumProfit, cAmount)]
        |> V2.orderBy [Order.asc (Col.any cNation), Order.desc (Col.any cOYear)]

      (* Q21 *)
      val cNumwait = Col.int "numwait"
      val cL2SKey = Col.int "l2_suppkey"
      val cL3SKey = Col.int "l3_suppkey"
      val q21Nat = V2.select (Expr.eq (Expr.col cNName, Expr.litStr (#q21Nation p))) nations
      val q21Sup =
        V2.equijoin [("n_nationkey", "s_nationkey")] (q21Nat, suppliers)
        |> V2.project [Col.any cSKey, Col.any cSName]
      val q21Ord =
        V2.select (Expr.eq (Expr.col cOStat, Expr.litStr "F")) orders
        |> V2.project [Col.any cOKey]
      val lLate =
        V2.select (Expr.gt (Expr.col cLRec, Expr.col cLComm)) lineitems
        |> V2.project [Col.any cLOKey, Col.any cLSKey, Col.any cLLNum]
      val q21Cand =
        V2.equijoin [("s_suppkey", "l_suppkey")] (q21Sup, lLate)
        |> (fn r => V2.equijoin [("l_orderkey", "o_orderkey")] (r, q21Ord))
      val lLateKeys = V2.project [Col.any cLOKey, Col.any cLSKey] lLate
      val lAllKeys = V2.project [Col.any cLOKey, Col.any cLSKey] lineitems
      val hasOtherSupp =
        V2.equijoin [("l_orderkey", "l_orderkey")]
          (lLateKeys, V2.rename [("l_suppkey", "l2_suppkey")] lAllKeys)
        |> V2.select (Expr.ne (Expr.col cLSKey, Expr.col cL2SKey))
        |> V2.project [Col.any cLOKey, Col.any cLSKey]
      val hasOtherLateSupp =
        V2.equijoin [("l_orderkey", "l_orderkey")]
          (lLateKeys, V2.rename [("l_suppkey", "l3_suppkey")] lLateKeys)
        |> V2.select (Expr.ne (Expr.col cLSKey, Expr.col cL3SKey))
        |> V2.project [Col.any cLOKey, Col.any cLSKey]
      val q21OrdRes =
        q21Cand
        |> (fn r => V2.semijoin (r, hasOtherSupp))
        |> (fn r => V2.antijoin (r, hasOtherLateSupp))
        |> V2.groupBy [Col.any cSName] [Agg.count cNumwait]
        |> V2.orderBy [Order.desc (Col.any cNumwait), Order.asc (Col.any cSName)]
        |> V2.head 100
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

      val r0Base = V2.fromColumnsWithKey (
        [Col.fromList cAccId (List.map #accountId UcData.uc3InitialAccounts),
         Col.fromList cBranch (List.map #branch UcData.uc3InitialAccounts),
         Col.fromList cTier (List.map #tier UcData.uc3InitialAccounts),
         Col.fromList cBalance (List.map #balance UcData.uc3InitialAccounts),
         Col.fromList cStatus (List.map #status UcData.uc3InitialAccounts)],
        [Col.any cAccId])
      val r0 =
        V2.buildOrderedIndex (V2.buildIndex (r0Base, ["branch"]), ["accountId"])

      fun rowToCells (a : UcData.oltp_account) : V2.cell_val list =
        [V2.bind (cAccId, #accountId a),
         V2.bind (cBranch, #branch a),
         V2.bind (cTier, #tier a),
         V2.bind (cBalance, #balance a),
         V2.bind (cStatus, #status a)]

      fun applyOp (op1 : UcData.oltp_op, rel : V2.t) : V2.t =
        case op1 of
          UcData.OInsert a => V2.insertRow (rowToCells a) rel
        | UcData.OUpsert a => V2.upsertRow (rowToCells a) rel
        | UcData.ODelete k => V2.deleteByKey [V2.bind (cAccId, k)] rel

      val r1 = List.foldl applyOp r0 UcData.uc3Batch

      val {lo, hi} = UcData.uc3RangeBounds
      val oltpOrd =
        r1
        |> V2.rangeLookup {
             col = Col.any cAccId,
             lo = SOME (V2.bind (cAccId, lo)),
             hi = SOME (V2.bind (cAccId, hi)),
             inclusiveLo = true,
             inclusiveHi = true
           }
        |> V2.select (Expr.eq (Expr.col cBranch, Expr.litStr UcData.uc3SecondaryBranch))
        |> V2.orderBy [Order.asc (Col.any cAccId)]

      fun sumBalance (rel : V2.t) : real =
        let
          val cSum = Col.real "sum_bal"
          val g = V2.groupBy [] [Agg.sum (cSum, cBalance)] rel
        in
          case V2.rows g of
            [] => 0.0
          | rw :: _ => Option.getOpt (V2.getOpt (cSum, rw), 0.0)
        end

      val probeFound =
        List.foldl (fn (k, acc) =>
          case V2.lookupOne [V2.bind (cAccId, k)] r0 of
            SOME _ => acc + 1
          | NONE => acc) 0 UcData.uc3ProbeKeys

      val conflictCaught =
        (ignore (V2.insertRow (rowToCells UcData.uc3ConflictRow) r0); false)
        handle V2.KeyConflict _ => true

      val idempotentRel = V2.insertRow (rowToCells UcData.uc3IdempotentRow) r0
      val idempotentOk = V2.nrows idempotentRel = V2.nrows r0

      val cMetric = Col.string "metric"
      val cIntVal = Col.int "intVal"
      val cRealVal = Col.real "realVal"

      val snapRel = V2.fromColumnsWithKey (
        [Col.fromList cMetric ["before_batch_count", "after_batch_count", "probe_found_count", "conflict_caught"],
         Col.fromList cIntVal [V2.nrows r0, V2.nrows r1, probeFound,
                               if conflictCaught andalso idempotentOk then 1 else 0],
         Col.fromList cRealVal [sumBalance r0, sumBalance r1, 0.0, 0.0]],
        [Col.any cMetric])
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

      val rawCsv = V2.fromCsvString Csv.defaultConfig UcData.uc4DirtyCsv
      val rawAmounts =
        List.mapPartial (fn SOME x => if Real.isFinite x then SOME x else NONE | NONE => NONE)
          (Col.toOptList cAmount (V2.colData (rawCsv, "amount")))

      val etlRel =
        rawCsv
        |> V2.select (Expr.notb (Expr.eq (Expr.col cNote, Expr.litStr "Drop if null")))
        |> V2.orderBy [Order.asc (Col.any cId)]
        |> V2.toRel
        |> V2.dropDuplicates [Col.any cRegion, Col.any cProduct, Col.any cAmount, Col.any cNote]
        |> V2.fillMissing (Col.any cNote, V2.FillConst (V2.bind (cNote, "N/A")))
        |> V2.fillMissing (Col.any cAmount, V2.FillGroupMean [Col.any cProduct])

      val cleanAmounts = Col.toList cAmount (V2.colData (etlRel, "amount"))

      val sRaw = Stats.summarize (Vector.fromList rawAmounts)
      val sClean = Stats.summarize (Vector.fromList cleanAmounts)

      val cMetric = Col.string "metric"
      val cCount = Col.int "count"
      val cMean = Col.real "mean"
      val cStd = Col.real "std"
      val cMin = Col.real "min"
      val cMed = Col.real "median"
      val cMax = Col.real "max"

      val descRel = V2.fromColumnsWithKey (
        [Col.fromList cMetric ["amount_raw", "amount_clean"],
         Col.fromList cCount [#n sRaw, #n sClean],
         Col.fromList cMean [#mean sRaw, #mean sClean],
         Col.fromList cStd [#sd sRaw, #sd sClean],
         Col.fromList cMin [#min sRaw, #min sClean],
         Col.fromList cMed [#median sRaw, #median sClean],
         Col.fromList cMax [#max sRaw, #max sClean]],
        [Col.any cMetric])

      (* Pivot & Melt *)
      val cSales = Col.real "sales"
      val pivotSrc = V2.fromColumns (
        [Col.fromList cRegion (List.map #region UcData.uc4StaticPivotRows),
         Col.fromList cProduct (List.map #product UcData.uc4StaticPivotRows),
         Col.fromList cSales (List.map #sales UcData.uc4StaticPivotRows)])
      val pivotRel =
        V2.pivot {
          index = [Col.any cRegion],
          columns = "product",
          values = "sales",
          agg = V2.PivotSum
        } pivotSrc
      val meltRel =
        V2.melt {
          idVars = [Col.any cRegion],
          valueVars = ["Laptop", "Phone", "Tablet"],
          varName = "product",
          valueName = "sales"
        } pivotRel

      (* Explode *)
      val cItemId = Col.int "itemId"
      val cTitle = Col.string "title"
      val cTags = Col.custom {name = "tags", ordHash = OrdHash.list OrdHash.string}
      val cTag = Col.string "tag"
      val nestedRel = V2.fromColumnsWithKey (
        [Col.fromList cItemId (List.map #itemId UcData.uc4NestedTagRows),
         Col.fromList cTitle (List.map #title UcData.uc4NestedTagRows),
         Col.fromList cTags (List.map #tags UcData.uc4NestedTagRows)],
        [Col.any cItemId])
      val explodeRel =
        nestedRel
        |> V2.explode (cTags, cTag)
        |> V2.project [Col.any cItemId, Col.any cTag]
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
      val cTradePx = Col.real "tradePx"
      val cBidPx = Col.real "bidPx"
      val cAskPx = Col.real "askPx"
      val cQty = Col.int "qty"

      val tradesOrd =
        V2.fromColumnsWithKey (
          [Col.fromList cTradeId (List.map #tradeId UcData.uc5Trades),
           Col.fromList cSymbol (List.map #symbol UcData.uc5Trades),
           Col.fromList cTsMs (List.map #tsMs UcData.uc5Trades),
           Col.fromList cTradePx (List.map #tradePx UcData.uc5Trades),
           Col.fromList cQty (List.map #qty UcData.uc5Trades)],
          [Col.any cTradeId])
        |> V2.orderBy [Order.asc (Col.any cTsMs)]

      val quotesOrd =
        V2.fromColumnsWithKey (
          [Col.fromList cQuoteId (List.map #quoteId UcData.uc5Quotes),
           Col.fromList cSymbol (List.map #symbol UcData.uc5Quotes),
           Col.fromList cTsMs (List.map #tsMs UcData.uc5Quotes),
           Col.fromList cBidPx (List.map #bidPx UcData.uc5Quotes),
           Col.fromList cAskPx (List.map #askPx UcData.uc5Quotes)],
          [Col.any cQuoteId])
        |> V2.orderBy [Order.asc (Col.any cTsMs)]

      val asofOrd =
        V2.asofJoin {
          by = [Col.any cSymbol],
          leftOn = cTsMs,
          rightOn = cTsMs,
          direction = V2.Backward,
          tolerance = SOME (fn (lt, rt) => lt - rt <= UcData.uc5AsofToleranceMs)
        } (tradesOrd, quotesOrd)
        |> V2.toRel
        |> V2.project [Col.any cTradeId, Col.any cSymbol, Col.any cTsMs, Col.any cTradePx, Col.any cBidPx]
        |> V2.orderBy [Order.asc (Col.any cSymbol), Order.asc (Col.any cTradeId)]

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
        V2.fromColumnsWithKey (
          [Col.fromList cSymbol (List.map #symbol UcData.uc5IntradayBars),
           Col.fromList cDate (List.map #date UcData.uc5IntradayBars),
           Col.fromList cSeq (List.map #seq UcData.uc5IntradayBars),
           Col.fromList cPrice (List.map #price UcData.uc5IntradayBars),
           Col.fromList cVol (List.map #volume UcData.uc5IntradayBars)],
          [Col.any cSymbol, Col.any cDate, Col.any cSeq])
        |> V2.orderBy [Order.asc (Col.any cSymbol), Order.asc (Col.any cDate), Order.asc (Col.any cSeq)]

      val ohlcvOrd =
        barsOrd
        |> V2.toRel
        |> V2.groupBy [Col.any cSymbol, Col.any cDate] [
             Agg.first (cOpen, cPrice),
             Agg.max (cHigh, cPrice),
             Agg.min (cLow, cPrice),
             Agg.last (cClose, cPrice),
             Agg.sum (cVol, cVol)
           ]
        |> V2.orderBy [Order.asc (Col.any cSymbol), Order.asc (Col.any cDate)]

      val ohlcvRel = V2.toRel ohlcvOrd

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
        V2.window {
          partitionBy = [Col.any cSymbol],
          orderBy = [Order.desc (Col.any cClose)],
          funcs = [Win.rank cRank]
        } ohlcvRel
        |> V2.toRel
        |> V2.project [Col.any cSymbol, Col.any cDate, Col.any cRank]

      val tsAll =
        V2.window {
          partitionBy = [Col.any cSymbol],
          orderBy = [Order.asc (Col.any cDate)],
          funcs = [
            Win.lag {out = cPrevClose, src = cClose, offset = 1, default = NONE},
            Win.rolling {out = cSma20, src = cClose, windowSize = 20, minPeriods = 20, aggOp = Win.RollMean},
            Win.rolling {out = cVol20, src = cClose, windowSize = 20, minPeriods = 20, aggOp = Win.RollStd},
            Win.cummax (cCumMax, cClose),
            Win.rowNumber cRowNum
          ]
        } ohlcvRel
        |> V2.toRel
        |> (fn r => V2.equijoin [("symbol", "symbol"), ("date", "date")] (r, rankRel))
        |> V2.extend (cRet, Expr.divReal (Expr.sub (Expr.col cClose, Expr.col cPrevClose), Expr.col cPrevClose))
        |> V2.extend (cDrawdown, Expr.divReal (Expr.sub (Expr.col cClose, Expr.col cCumMax), Expr.col cCumMax))

      (* Render AAPL SVG chart via UcData.renderUc5Chart *)
      val aaplOrd =
        tsAll
        |> V2.select (Expr.eq (Expr.col cSymbol, Expr.litStr "AAPL"))
        |> V2.orderBy [Order.asc (Col.any cDate)]
      val aaplRows = V2.orderedRows aaplOrd
      val aaplDates = List.map (fn r => V2.get (cDate, r)) aaplRows
      val aaplCloses = List.map (fn r => V2.get (cClose, r)) aaplRows
      val aaplSma20 = List.mapPartial (fn r => V2.getOpt (cSma20, r)) aaplRows
      val aaplVol20 = List.mapPartial (fn r => V2.getOpt (cVol20, r)) aaplRows
      val _ = UcData.renderUc5Chart "experiments/relation/usecases/out/uc5_v2.svg" {
        dates = aaplDates,
        closes = aaplCloses,
        sma20 = aaplSma20,
        vol20 = aaplVol20
      }

      val winOrd =
        tsAll
        |> V2.select (Expr.ge (Expr.col cRowNum, Expr.litInt 20))
        |> V2.project [
             Col.any cSymbol, Col.any cDate, Col.any cClose,
             Col.any cPrevClose, Col.any cRet,
             Col.any cSma20, Col.any cVol20,
             Col.any cDrawdown, Col.any cRank
           ]
        |> V2.orderBy [Order.asc (Col.any cSymbol), Order.asc (Col.any cDate)]
    in
      [
        (UcContract.uc05Asof, toCanonOrd UcContract.uc05Asof asofOrd),
        (UcContract.uc05Ohlcv, toCanonOrd UcContract.uc05Ohlcv ohlcvOrd),
        (UcContract.uc05Window, toCanonOrd UcContract.uc05Window winOrd)
      ]
    end

  (* ================================================================ *)
  (* UC6: Cyclic Multi-Way Graph Patterns & Datalog Fixpoint          *)
  (* ================================================================ *)

  fun runUc6 () : (string * ParityHarness.table) list =
    let
      val cSrc = Col.int "src"
      val cDst = Col.int "dst"
      val cX = Col.int "x"
      val cY = Col.int "y"
      val cZ = Col.int "z"
      val cA = Col.int "a"
      val cB = Col.int "b"
      val cC = Col.int "c"
      val cD = Col.int "d"

      val edges = V2.fromColumnsWithKey (
        [Col.fromList cSrc (List.map #src UcData.uc6GraphEdges),
         Col.fromList cDst (List.map #dst UcData.uc6GraphEdges)],
        [Col.any cSrc, Col.any cDst])

      val edgesLt = V2.select (Expr.lt (Expr.col cSrc, Expr.col cDst)) edges

      (* Triangles: x < y < z, E(x,y) /\ E(y,z) /\ E(z,x) *)
      val eXY = V2.rename [("src", "x"), ("dst", "y")] edgesLt
      val eYZ = V2.rename [("src", "y"), ("dst", "z")] edgesLt
      val eZX = V2.rename [("src", "z"), ("dst", "x")] edges
      val triRel =
        V2.equijoin [("y", "y")] (eXY, eYZ)
        |> (fn r => V2.equijoin [("z", "z"), ("x", "x")] (r, eZX))
        |> V2.project [Col.any cX, Col.any cY, Col.any cZ]

      (* 4-cliques: a < b < c < d, all 6 directed pairs present *)
      val eAB = V2.rename [("src", "a"), ("dst", "b")] edgesLt
      val eBC = V2.rename [("src", "b"), ("dst", "c")] edgesLt
      val eAC = V2.rename [("src", "a"), ("dst", "c")] edgesLt
      val eCD = V2.rename [("src", "c"), ("dst", "d")] edgesLt
      val eAD = V2.rename [("src", "a"), ("dst", "d")] edgesLt
      val eBD = V2.rename [("src", "b"), ("dst", "d")] edgesLt
      val clique4Rel =
        V2.equijoin [("b", "b")] (eAB, eBC)
        |> (fn r => V2.equijoin [("a", "a"), ("c", "c")] (r, eAC))
        |> (fn r => V2.equijoin [("c", "c")] (r, eCD))
        |> (fn r => V2.equijoin [("a", "a"), ("d", "d")] (r, eAD))
        |> (fn r => V2.equijoin [("b", "b"), ("d", "d")] (r, eBD))
        |> V2.project [Col.any cA, Col.any cB, Col.any cC, Col.any cD]

      (* Diamonds: E(a,b)/\E(a,c)/\E(b,d)/\E(c,d), b < c, distinct endpoints *)
      val noLoop = V2.select (Expr.ne (Expr.col cSrc, Expr.col cDst)) edges
      val dAB = V2.rename [("src", "a"), ("dst", "b")] noLoop
      val dAC = V2.rename [("src", "a"), ("dst", "c")] noLoop
      val dBD = V2.rename [("src", "b"), ("dst", "d")] noLoop
      val dCD = V2.rename [("src", "c"), ("dst", "d")] noLoop
      val diamRel =
        V2.equijoin [("a", "a")] (dAB, dAC)
        |> V2.select (Expr.lt (Expr.col cB, Expr.col cC))
        |> (fn r => V2.equijoin [("b", "b")] (r, dBD))
        |> V2.select (Expr.ne (Expr.col cA, Expr.col cD))
        |> (fn r => V2.equijoin [("c", "c"), ("d", "d")] (r, dCD))
        |> V2.project [Col.any cA, Col.any cB, Col.any cC, Col.any cD]

      (* BOM transitive closure via semi-naive fixpoint *)
      val cParent = Col.int "parent"
      val cChild = Col.int "child"
      val cQty = Col.int "qty"
      val bomBase =
        V2.fromColumnsWithKey (
          [Col.fromList cParent (List.map #parent UcData.uc6BomEdges),
           Col.fromList cChild (List.map #child UcData.uc6BomEdges),
           Col.fromList cQty (List.map #qty UcData.uc6BomEdges)],
          [Col.any cParent, Col.any cChild])
        |> V2.project [Col.any cParent, Col.any cChild]
        |> V2.rename [("parent", "src"), ("child", "dst")]

      val bomMidRight = V2.rename [("src", "mid")] bomBase
      fun fixpoint (reach : V2.t, delta : V2.t) : V2.t =
        if V2.isEmpty delta then reach
        else
          let
            val stepRaw =
              V2.equijoin [("mid", "mid")] (V2.rename [("dst", "mid")] delta, bomMidRight)
              |> V2.project [Col.any cSrc, Col.any cDst]
            val newDelta = V2.difference (stepRaw, reach)
          in
            if V2.isEmpty newDelta then reach
            else fixpoint (V2.union (reach, newDelta), newDelta)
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
  (* UC7: Streaming Incremental View Maintenance                      *)
  (* ================================================================ *)

  fun runUc7 () : (string * ParityHarness.table) list =
    let
      val cCustId = Col.int "custId"
      val cSegment = Col.string "segment"
      val cActive = Col.bool "active"
      val cOrderId = Col.int "orderId"
      val cAmount = Col.real "amount"
      val cPrio = Col.int "priority"

      val activeCusts =
        V2.fromColumnsWithKey (
          [Col.fromList cCustId (List.map #custId UcData.uc7Customers),
           Col.fromList cSegment (List.map #segment UcData.uc7Customers),
           Col.fromList cActive (List.map #active UcData.uc7Customers)],
          [Col.any cCustId])
        |> V2.select (Expr.eq (Expr.col cActive, Expr.litBool true))
        |> V2.project [Col.any cCustId, Col.any cSegment]

      val baseOrders =
        V2.fromColumnsWithKey (
          [Col.fromList cOrderId (List.map #orderId UcData.uc7Orders),
           Col.fromList cCustId (List.map #custId UcData.uc7Orders),
           Col.fromList cAmount (List.map #amount UcData.uc7Orders),
           Col.fromList cPrio (List.map #priority UcData.uc7Orders)],
          [Col.any cOrderId])
        |> V2.select (Expr.le (Expr.col cPrio, Expr.litInt 2))

      val view0 =
        V2.equijoin [("custId", "custId")] (baseOrders, activeCusts)
        |> V2.withKey [Col.any cOrderId]

      fun sumView (rel : V2.t) : real =
        let
          val cSum = Col.real "s"
          val g = V2.groupBy [] [Agg.sum (cSum, cAmount)] rel
        in
          case V2.rows g of
            [] => 0.0
          | rw :: _ => Option.getOpt (V2.getOpt (cSum, rw), 0.0)
        end

      fun stepBatch (b : UcData.uc7_batch, (curView : V2.t, histRev : (int * int * real) list)) =
        let
          val delIds =
            List.mapPartial (fn d =>
              if #sign d = ~1 andalso #priority (#order d) <= 2 then SOME (#orderId (#order d))
              else NONE) (#orderDeltas b)
          val insOrders =
            List.mapPartial (fn d =>
              if #sign d = 1 andalso #priority (#order d) <= 2 then SOME (#order d)
              else NONE) (#orderDeltas b)
          val viewAfterDel =
            if List.null delIds then curView
            else V2.delete (Expr.isIn (Expr.col cOrderId, delIds)) curView
          val viewAfterIns =
            if List.null insOrders then viewAfterDel
            else
              let
                val insRel = V2.fromColumnsWithKey (
                  [Col.fromList cOrderId (List.map #orderId insOrders),
                   Col.fromList cCustId (List.map #custId insOrders),
                   Col.fromList cAmount (List.map #amount insOrders),
                   Col.fromList cPrio (List.map #priority insOrders)],
                  [Col.any cOrderId])
                val insView = V2.equijoin [("custId", "custId")] (insRel, activeCusts)
              in
                if V2.isEmpty insView then viewAfterDel
                else V2.insert (viewAfterDel, insView)
              end
          val entry = (#batchId b, V2.nrows viewAfterIns, sumView viewAfterIns)
        in
          (viewAfterIns, entry :: histRev)
        end

      val initEntry = (0, V2.nrows view0, sumView view0)
      val (finalView, histRev) = List.foldl stepBatch (view0, [initEntry]) UcData.uc7Batches
      val histList = List.rev histRev

      val cOrderCount = Col.int "orderCount"
      val cTotalAmount = Col.real "totalAmount"
      val ivmRel =
        V2.groupBy [Col.any cSegment] [
          Agg.count cOrderCount,
          Agg.sum (cTotalAmount, cAmount)
        ] finalView

      val cBatchId = Col.int "batchId"
      val cRowCount = Col.int "rowCount"
      val cTotalSum = Col.real "totalSum"
      val histOrd =
        V2.fromColumnsWithKey (
          [Col.fromList cBatchId (List.map #1 histList),
           Col.fromList cRowCount (List.map #2 histList),
           Col.fromList cTotalSum (List.map #3 histList)],
          [Col.any cBatchId])
        |> V2.orderBy [Order.asc (Col.any cBatchId)]
    in
      [
        (UcContract.uc07Ivm, toCanonRel UcContract.uc07Ivm ivmRel),
        (UcContract.uc07History, toCanonOrd UcContract.uc07History histOrd)
      ]
    end

  (* ================================================================ *)
  (* UC8: Arbitrary SML '97 Domain Columns (Col.custom)               *)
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
      val cRating = Col.customTyped {
        name = "rating", typeName = "credit_rating", ordHash = UcData.creditRatingOrdHash
      }
      val cWeight = Col.rational "weight"
      val cSpreadInf = Col.customTyped {
        name = "spreadInf", typeName = "realinf", ordHash = realInfOrdHash
      }
      val cSpreadBall = Col.customTyped {
        name = "spreadBall", typeName = "realball", ordHash = realBallOrdHash
      }
      val cMaturity = Col.date "maturity"
      val cRuleTerm = Col.customTyped {
        name = "ruleTerm", typeName = "term", ordHash = UcData.termOrdHash
      }
      val cMaxRiskWeight = Col.rational "maxRiskWeight"
      val cInvGrade = Col.bool "investmentGrade"

      val instRel = V2.fromColumnsWithKey (
        [Col.fromList cInstId (List.map #instId UcData.uc8Instruments),
         Col.fromList cRating (List.map #rating UcData.uc8Instruments),
         Col.fromList cWeight (List.map #weight UcData.uc8Instruments),
         Col.fromList cSpreadInf (List.map #spreadInf UcData.uc8Instruments),
         Col.fromList cSpreadBall (List.map #spreadBall UcData.uc8Instruments),
         Col.fromList cMaturity (List.map #maturity UcData.uc8Instruments),
         Col.fromList cRuleTerm (List.map #ruleTerm UcData.uc8Instruments)],
        [Col.any cInstId])

      val metaRel = V2.fromColumnsWithKey (
        [Col.fromList cRating (List.map #rating UcData.uc8RatingMeta),
         Col.fromList cMaxRiskWeight (List.map #maxRiskWeight UcData.uc8RatingMeta),
         Col.fromList cInvGrade (List.map #investmentGrade UcData.uc8RatingMeta)],
        [Col.any cRating])

      val thresh = Rational.make (IntInf.fromInt 1, IntInf.fromInt 5)

      val cRatingStr = Col.string "ratingStr"
      val cWeightStr = Col.string "weightStr"
      val cSpreadMid = Col.real "spreadBallMid"
      val cTermStr = Col.string "termStr"

      val domOrd =
        V2.equijoin [("rating", "rating")] (instRel, metaRel)
        |> V2.select (Expr.gt (Expr.col cWeight, Expr.litTyped (OrdHash.rational, thresh)))
        |> V2.extend (cRatingStr, Expr.mapWith OrdHash.string UcData.creditRatingToString (Expr.col cRating))
        |> V2.extend (cWeightStr, Expr.mapWith OrdHash.string Rational.toString (Expr.col cWeight))
        |> V2.extend (cSpreadMid,
             Expr.mapWith OrdHash.realTotal
               (fn b => BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid b))
               (Expr.col cSpreadBall))
        |> V2.extend (cTermStr, Expr.mapWith OrdHash.string UcData.showTerm (Expr.col cRuleTerm))
        |> V2.project [
             Col.any cInstId, Col.any cRatingStr, Col.any cWeightStr,
             Col.any cSpreadMid, Col.any cMaturity, Col.any cTermStr, Col.any cInvGrade
           ]
        |> V2.rename [("ratingStr", "rating"), ("weightStr", "weight"), ("spreadBallMid", "spreadBall")]
        |> V2.orderBy [Order.asc (Col.any cInstId)]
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

      val validRel = V2.fromColumnsWithFds (mkCols UcData.uc10ValidRows, UcData.uc10TargetFds)

      (* 1. closure_zip *)
      val zipClos = FdSet.closure (V2.fds validRel, FdSet.setFromList ["zip"])
      val check1 = FdSet.setEqual (zipClos, FdSet.setFromList ["zip", "city", "state"])

      (* 2. project_key_synth *)
      val projRel = V2.projectNames
        ["zip", "city", "dept", "empId", "salary", "course", "room", "slot"] validRel
      val expectedKey = FdSet.setFromList ["zip", "dept", "empId", "course", "room"]
      val cands = V2.candidateKeys projRel
      val check2 = List.exists (fn k => FdSet.setEqual (k, expectedKey)) cands

      (* 3. bcnf_full_false *)
      val check3 = not (V2.isBcnf validRel)

      (* 4. bcnf_zip_true *)
      val zipRel = V2.projectNames ["zip", "city", "state"] validRel
      val check4 = V2.isBcnf zipRel

      (* 5. verify_valid_none *)
      val validCheck = FdSet.verifyOnRows {fds = V2.fds validRel, get = UcData.uc10GetAttr} UcData.uc10ValidRows
      val check5 = not (Option.isSome validCheck)

      (* 6. verify_violating_some (also verified via V2.KeyConflict on V2.fromColumnsWithFds) *)
      val violCheck = FdSet.verifyOnRows {fds = UcData.uc10TargetFds, get = UcData.uc10GetAttr} UcData.uc10ViolatingRows
      val v2Caught =
        (ignore (V2.fromColumnsWithFds (mkCols UcData.uc10ViolatingRows, UcData.uc10TargetFds)); false)
        handle V2.KeyConflict _ => true
      val check6 = Option.isSome violCheck andalso v2Caught

      val cCheckName = Col.string "checkName"
      val cPassed = Col.bool "passed"
      val cDetail = Col.string "detail"

      val fdRel = V2.fromColumnsWithKey (
        [Col.fromList cCheckName [
           "closure_zip", "project_key_synth", "bcnf_full_false",
           "bcnf_zip_true", "verify_valid_none", "verify_violating_some"
         ],
         Col.fromList cPassed [check1, check2, check3, check4, check5, check6],
         Col.fromList cDetail [
           String.concatWith "," (FdSet.setToList zipClos),
           String.concatWith "," (FdSet.setToList expectedKey),
           "isBcnf=" ^ Bool.toString (V2.isBcnf validRel),
           "isBcnf=" ^ Bool.toString check4,
           "none=" ^ Bool.toString check5,
           "detected=" ^ Bool.toString check6
         ]],
        [Col.any cCheckName])

      val bcnfRel = V2.projectNames ["zip", "city", "state", "dept", "empId", "salary"] validRel
    in
      [
        (UcContract.uc10Fd, toCanonRel UcContract.uc10Fd fdRel),
        (UcContract.uc10Bcnf, toCanonRel UcContract.uc10Bcnf bcnfRel)
      ]
    end

  (* ================================================================ *)
  (* UC12a & UC12b: SQLite Round-Trip & 100k Pushdown Probe           *)
  (* ================================================================ *)

  fun sqlTableToV2 ({columns, rows} : SqliteBridge.sql_table) : V2.t =
    let
      fun colAt (ci : int, (nm : string, ty : string)) : Col.col_data =
        let
          val vals = List.map (fn r => List.nth (r, ci)) rows
        in
          case ty of
            "int" =>
              Col.fromOptList (Col.int nm) (List.map (fn SqliteValue.Null => NONE
                | SqliteValue.Int n => SOME (Int64.toInt n)
                | SqliteValue.Real x => SOME (Real.floor x)
                | _ => NONE) vals)
          | "real" =>
              Col.fromOptList (Col.real nm) (List.map (fn SqliteValue.Null => NONE
                | SqliteValue.Real x => SOME x
                | SqliteValue.Int n => SOME (Real.fromLargeInt (Int64.toLarge n))
                | _ => NONE) vals)
          | _ =>
              Col.fromOptList (Col.string nm) (List.map (fn SqliteValue.Null => NONE
                | SqliteValue.Text s => SOME s
                | SqliteValue.Int n => SOME (Int64.toString n)
                | SqliteValue.Real x => SOME (#show OrdHash.realTotal x)
                | SqliteValue.Blob _ => SOME "<blob>") vals)
        end
      fun buildAll (_, [], acc) = List.rev acc
        | buildAll (ci, c :: rest, acc) = buildAll (ci + 1, rest, colAt (ci, c) :: acc)
    in
      V2.fromColumns (buildAll (0, columns, []))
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

      val uc12aSrc = V2.fromColumnsWithKey (
        [Col.fromList cId (List.map #id ds20k),
         Col.fromList cBucket (List.map #bucket ds20k),
         Col.fromList cCode (List.map #code ds20k),
         Col.fromList cValReal (List.map #valReal ds20k)],
        [Col.any cId])

      val uc12aLoaded =
        let
          val db = Sqlite.openMemory ()
        in
          (V2.toSqlite (db, "uc12a_tbl", true) uc12aSrc;
           let val res = V2.fromSqlite (db, "uc12a_tbl")
           in Sqlite.close db; res end)
          handle e => (Sqlite.close db handle _ => (); raise e)
        end

      val uc12aRel =
        uc12aLoaded
        |> V2.select (Expr.eq (Expr.modInt (Expr.col cId, Expr.litInt 2), Expr.litInt 0))
        |> V2.groupBy [Col.any cBucket] [
             Agg.count cRowCount,
             Agg.sum (cTotalVal, cValReal)
           ]

      (* UC12b: 100k on-disk SQLite DB *)
      val dbPath = "/tmp/rune_uc12b_v2.sqlite"
      val info = UcData.buildUc12bDb dbPath

      val cDimId = Col.int "dim_id"
      val cRegion = Col.string "region"
      val cDimCat = Col.string "dim_cat"
      val cWeight = Col.real "weight"
      val cAmount = Col.real "amount"
      val cTag = Col.string "tag"
      val cNFacts = Col.int "n_facts"
      val cTotalAmt = Col.real "total_amt"

      fun runPushdownAndHybrid () =
        Sqlite.withDb dbPath (fn db =>
          let
            val cnt1 = SqliteBridge.newCounter ()
            val dimsSql1 = SqliteBridge.loadTableCounted cnt1 db "dims"
            val factsSql1 = SqliteBridge.loadTableCounted cnt1 db "facts"
            val fetched1 = SqliteBridge.fetchedRows cnt1
            val dimsRel1 = sqlTableToV2 dimsSql1
            val factsRel1 = sqlTableToV2 factsSql1

            val pushOrd =
              V2.equijoin [("dim_id", "dim_id")] (
                V2.select (Expr.gt (Expr.col cAmount, Expr.litReal 50.0)) factsRel1,
                V2.select (Expr.eq (Expr.col cDimCat, Expr.litStr "Hardware")) dimsRel1
              )
              |> V2.groupBy [Col.any cRegion] [
                   Agg.count cNFacts,
                   Agg.sumExpr cTotalAmt (Expr.mul (Expr.col cAmount, Expr.col cWeight))
                 ]
              |> V2.orderBy [Order.desc (Col.any cTotalAmt)]
              |> V2.head 10

            val cnt2 = SqliteBridge.newCounter ()
            val dimsSql2 = SqliteBridge.loadTableCounted cnt2 db "dims"
            val factsSql2 = SqliteBridge.loadTableCounted cnt2 db "facts"
            val fetched2 = SqliteBridge.fetchedRows cnt2
            val dimsRel2 = sqlTableToV2 dimsSql2
            val factsRel2 = sqlTableToV2 factsSql2

            val udfPred =
              Expr.orb (
                Expr.eq (Expr.col cTag, Expr.litStr "A"),
                Expr.mapWith OrdHash.bool (fn a => Real.round a mod 3 = 0) (Expr.col cAmount)
              )

            val hybridOrd =
              V2.equijoin [("dim_id", "dim_id")] (
                factsRel2
                |> V2.select (Expr.gt (Expr.col cAmount, Expr.litReal 50.0))
                |> V2.select udfPred,
                V2.select (Expr.eq (Expr.col cDimCat, Expr.litStr "Hardware")) dimsRel2
              )
              |> V2.groupBy [Col.any cRegion] [
                   Agg.count cNFacts,
                   Agg.sumExpr cTotalAmt (Expr.mul (Expr.col cAmount, Expr.col cWeight))
                 ]
              |> V2.orderBy [Order.desc (Col.any cTotalAmt)]
              |> V2.head 10

            val tel1 : UcContract.pushdown_telemetry = {
              variant = variantName,
              workload = UcContract.uc12bPushdown,
              totalDbRows = #nFacts info + #nDims info,
              fetchedRows = fetched1,
              pushedDown = false,
              notes = "V2 eager in-memory load via SqliteBridge.loadTableCounted (100000 facts + 500 dims)"
            }
            val tel2 : UcContract.pushdown_telemetry = {
              variant = variantName,
              workload = UcContract.uc12bHybrid,
              totalDbRows = #nFacts info + #nDims info,
              fetchedRows = fetched2,
              pushedDown = false,
              notes = "V2 eager in-memory load + local SML UDF predicate (tag=\"A\" orelse round(amount) mod 3 = 0)"
            }
          in
            (pushOrd, hybridOrd, [tel1, tel2])
          end)

      val (pushOrd, hybridOrd, telems) = runPushdownAndHybrid ()
      val () = (OS.FileSys.remove dbPath handle OS.SysErr _ => ())
    in
      (
        [
          (UcContract.uc12aRoundtrip, toCanonRel UcContract.uc12aRoundtrip uc12aRel),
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
