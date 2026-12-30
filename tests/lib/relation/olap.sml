(* libraries: test/unit collections calendar math/float stats/core rational relation *)
(* Black-box unit tests for lib/relation OLAP, wrangling, sorting,
   windowing, and as-of joins (groupingSets, rollup, cube, latticeRollup,
   Agg.grouping, Agg.filter, pivot, melt, explode, explodeOuter, describe,
   sample, orderBy, window, windowOrdered, asofJoin). *)
structure RelationOlapTest =
struct
  val check = Expect.that

  fun approx (a : real, b : real) : bool =
    Real.abs (a - b) <= 1.0E~9 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun optApprox (NONE, NONE) = true
    | optApprox (SOME a, SOME b) = approx (a, b)
    | optApprox _ = false

  fun vecToList v = Vector.foldr (op ::) [] v

  fun listEqBy eq ([], []) = true
    | listEqBy eq (x :: xs, y :: ys) = eq (x, y) andalso listEqBy eq (xs, ys)
    | listEqBy _ _ = false

  fun optListEqBy eq ([], []) = true
    | optListEqBy eq (NONE :: xs, NONE :: ys) = optListEqBy eq (xs, ys)
    | optListEqBy eq (SOME a :: xs, SOME b :: ys) = eq (a, b) andalso optListEqBy eq (xs, ys)
    | optListEqBy _ _ = false

  fun configWithLattice (lat : bool) : RelPlan.opt_config = {
    pruneProjections = #pruneProjections RelPlan.defaultConfig,
    pushPredicates = #pushPredicates RelPlan.defaultConfig,
    fuseFilters = #fuseFilters RelPlan.defaultConfig,
    pushToBackends = #pushToBackends RelPlan.defaultConfig,
    latticeRollup = lat,
    autoCyclicWcoj = #autoCyclicWcoj RelPlan.defaultConfig
  }

  (* Canonicalize rows as sorted string-keyed tuples for unordered Rel.t comparison *)
  fun relToSortedRowStrings (r : Rel.t) : string list =
    let
      val m = Rel.materialize r
      val nr = Rel.nrows m
      val cols = Rel.columns m
      val rows =
        List.tabulate (nr, fn i =>
          String.concatWith "|" (List.map (fn d => RelCol.showAt (d, i)) cols))
      val arr = Array.fromList rows
      val () = if nr > 1 then ArraySort.sort String.compare arr else ()
    in
      Array.foldr (op ::) [] arr
    end

  fun testGroupingSetsRollupCube () =
    let
      val cRegion = RelCol.string "region"
      val cCat = RelCol.string "cat"
      val cAmt = RelCol.real "amt"
      val cFlag = RelCol.bool "vip"
      val cSum = RelCol.real "total"
      val cVipSum = RelCol.real "vip_total"
      val cCnt = RelCol.int "cnt"
      val cGrp = RelCol.int "gmask"

      val sales =
        Rel.fromColumns
          [RelCol.fromList cRegion ["US", "US", "EU", "EU", "US"],
           RelCol.fromList cCat    ["A",  "B",  "A",  "A",  "A"],
           RelCol.fromList cAmt    [10.0, 20.0, 30.0, 5.0,  15.0],
           RelCol.fromList cFlag   [true, false, true, false, false]]

      val aggs = [
        RelExpr.Agg.sum (cSum, cAmt),
        RelExpr.Agg.filter (RelExpr.col cFlag, RelExpr.Agg.sum (cVipSum, cAmt)),
        RelExpr.Agg.count cCnt,
        RelExpr.Agg.grouping (cGrp, [RelCol.any cRegion, RelCol.any cCat])
      ]

      (* 1. groupingSets with explicit sets + Agg.grouping + Agg.filter *)
      val gs =
        Rel.groupingSets
          [[RelCol.any cRegion, RelCol.any cCat],
           [RelCol.any cRegion],
           []]
          aggs
          sales
      val gsOrd = Rel.orderBy [RelExpr.Order.asc cGrp, RelExpr.Order.asc cRegion, RelExpr.Order.asc cCat] gs
      val gsMasks = vecToList (Rel.orderedGetCol cGrp gsOrd)
      val gsTotals = vecToList (Rel.orderedGetCol cSum gsOrd)
      val gsVipTotals = vecToList (Rel.orderedGetColOpt cVipSum gsOrd)
      val gsCnts = vecToList (Rel.orderedGetCol cCnt gsOrd)

      (* Expected rows sorted by (gmask, region, cat):
         gmask=0: (EU, A) sum=35 vip=30 cnt=2; (US, A) sum=25 vip=10 cnt=2; (US, B) sum=20 vip=NULL/0? cnt=1
         gmask=1: (EU, NULL) sum=35 cnt=2; (US, NULL) sum=45 cnt=3
         gmask=3: (NULL, NULL) sum=80 cnt=5 *)
      val () = (
        check ("groupingSets row count = 6", Rel.nrows gs = 6);
        check ("groupingSets bitmasks [0,0,0,1,1,3]", gsMasks = [0, 0, 0, 1, 1, 3]);
        check ("groupingSets counts [2,2,1,2,3,5]", gsCnts = [2, 2, 1, 2, 3, 5]);
        check ("groupingSets sums", listEqBy approx (gsTotals, [35.0, 25.0, 20.0, 35.0, 45.0, 80.0]));
        check ("groupingSets vip filtered sums",
               case gsVipTotals of
                 [SOME a, SOME b, cOpt, SOME d, SOME e, SOME f] =>
                   approx (a, 30.0) andalso approx (b, 10.0)
                   andalso (case cOpt of NONE => true | SOME x => approx (x, 0.0))
                   andalso approx (d, 30.0) andalso approx (e, 10.0) andalso approx (f, 40.0)
               | _ => false)
      )

      (* 2. rollup parity with groupingSets [[region, cat], [region], []] *)
      val ro = Rel.rollup [RelCol.any cRegion, RelCol.any cCat] aggs sales
      val () =
        check ("rollup matches groupingSets",
               relToSortedRowStrings ro = relToSortedRowStrings gs)

      (* 3. cube: latticeRollup = true vs latticeRollup = false vs naive groupBy union *)
      val cubeBase = Rel.cube [RelCol.any cRegion, RelCol.any cCat]
                       [RelExpr.Agg.sum (cSum, cAmt), RelExpr.Agg.count cCnt] sales
      val cubeLat = Rel.materializeWith (configWithLattice true) cubeBase
      val cubeNoLat = Rel.materializeWith (configWithLattice false) cubeBase

      fun padMissing (targetCols, r0) =
        let
          val r1 =
            List.foldl (fn (c, acc) =>
              if Rel.hasCol (acc, RelCol.anyName c) then acc
              else
                let
                  val nm = RelCol.anyName c
                in
                  if nm = "region" then Rel.extend (cRegion, RelExpr.litNull ()) acc
                  else Rel.extend (cCat, RelExpr.litNull ()) acc
                end) r0 targetCols
        in
          Rel.project [RelCol.any cRegion, RelCol.any cCat, RelCol.any cSum, RelCol.any cCnt] r1
        end

      val naiveSubsets = [
        [RelCol.any cRegion, RelCol.any cCat],
        [RelCol.any cRegion],
        [RelCol.any cCat],
        []
      ]
      val naiveParts =
        List.map (fn s =>
          padMissing ([RelCol.any cRegion, RelCol.any cCat],
            Rel.groupBy s [RelExpr.Agg.sum (cSum, cAmt), RelExpr.Agg.count cCnt] sales))
          naiveSubsets
      val naiveCube = Rel.concat naiveParts
    in
      check ("cube row count = 3 + 2 + 2 + 1 = 8", Rel.nrows cubeLat = 8);
      check ("cube latticeRollup=true == latticeRollup=false",
             relToSortedRowStrings cubeLat = relToSortedRowStrings cubeNoLat);
      check ("cube matches naive groupBy union",
             relToSortedRowStrings cubeLat = relToSortedRowStrings naiveCube)
    end

  fun testPivotAndMelt () =
    let
      val cDept = RelCol.string "dept"
      val cSub = RelCol.string "sub"
      val cQtr = RelCol.string "qtr"
      val cRev = RelCol.real "rev"
      val cTag = RelCol.string "tag"

      val long =
        Rel.fromColumns
          [RelCol.fromList cDept ["eng", "eng", "eng", "ops", "ops"],
           RelCol.fromList cSub  ["core", "core", "core", "infra", "infra"],
           RelCol.fromList cQtr  ["Q1",  "Q1",  "Q2",  "Q1",  "Q3"],
           RelCol.fromList cRev  [10.0,  20.0,  50.0,  40.0,  15.0],
           RelCol.fromList cTag  ["x",   "z",   "y",   "w",   "v"]]

      fun piv mode =
        Rel.orderBy [RelExpr.Order.asc cDept]
          (Rel.pivot {index = [RelCol.any cDept, RelCol.any cSub],
                      columns = RelCol.any cQtr,
                      values = RelCol.any cRev,
                      agg = mode} long)

      val pSum = piv Rel.PivotSum
      val pMean = piv Rel.PivotMean
      val pCount = piv Rel.PivotCount
      val pMin = piv Rel.PivotMin
      val pMax = piv Rel.PivotMax
      val pFirst = piv Rel.PivotFirst
      val pLast = piv Rel.PivotLast

      val cQ1 = RelCol.real "Q1"
      val cQ2 = RelCol.real "Q2"
      val cQ3 = RelCol.real "Q3"
      val cQ1Int = RelCol.int "Q1"
      val cQ3Int = RelCol.int "Q3"
      val cQ1Str = RelCol.string "Q1"

      val pFirstStr =
        Rel.orderBy [RelExpr.Order.asc cDept]
          (Rel.pivot {index = [RelCol.any cDept],
                      columns = RelCol.any cQtr,
                      values = RelCol.any cTag,
                      agg = Rel.PivotFirst} long)
      val pLastStr =
        Rel.orderBy [RelExpr.Order.asc cDept]
          (Rel.pivot {index = [RelCol.any cDept],
                      columns = RelCol.any cQtr,
                      values = RelCol.any cTag,
                      agg = Rel.PivotLast} long)

      (* Melt back pSum *)
      val melted =
        Rel.melt {idVars = [RelCol.any cDept, RelCol.any cSub],
                  valueVars = [RelCol.any cQ1, RelCol.any cQ2, RelCol.any cQ3],
                  varName = "qtr", valName = "rev"} (Rel.toRel pSum)
      val cMeltedQtr = RelCol.string "qtr"
      val cMeltedRev = RelCol.real "rev"
      val meltedOrd = Rel.orderBy [RelExpr.Order.asc cDept, RelExpr.Order.asc cMeltedQtr] melted
    in
      check ("PivotSum schema has dept, sub, Q1, Q2, Q3",
             Rel.orderedColNames pSum = ["dept", "sub", "Q1", "Q2", "Q3"]);
      check ("PivotSum Q1 = [SOME 30.0, SOME 40.0]",
             optListEqBy approx (vecToList (Rel.orderedGetColOpt cQ1 pSum), [SOME 30.0, SOME 40.0]));
      check ("PivotSum Q2 = [SOME 50.0, NONE]",
             optListEqBy approx (vecToList (Rel.orderedGetColOpt cQ2 pSum), [SOME 50.0, NONE]));
      check ("PivotSum Q3 = [NONE, SOME 15.0]",
             optListEqBy approx (vecToList (Rel.orderedGetColOpt cQ3 pSum), [NONE, SOME 15.0]));
      check ("PivotMean Q1 = [SOME 15.0, SOME 40.0]",
             optListEqBy approx (vecToList (Rel.orderedGetColOpt cQ1 pMean), [SOME 15.0, SOME 40.0]));
      check ("PivotCount Q1 = [SOME 2, SOME 1]",
             vecToList (Rel.orderedGetColOpt cQ1Int pCount) = [SOME 2, SOME 1]);
      check ("PivotCount Q3 = [NONE or SOME 0, SOME 1]",
             case vecToList (Rel.orderedGetColOpt cQ3Int pCount) of
               [NONE, SOME 1] => true
             | [SOME 0, SOME 1] => true
             | _ => false);
      check ("PivotMin Q1 = [SOME 10.0, SOME 40.0]",
             optListEqBy approx (vecToList (Rel.orderedGetColOpt cQ1 pMin), [SOME 10.0, SOME 40.0]));
      check ("PivotMax Q1 = [SOME 20.0, SOME 40.0]",
             optListEqBy approx (vecToList (Rel.orderedGetColOpt cQ1 pMax), [SOME 20.0, SOME 40.0]));
      check ("PivotFirst real Q1 = [SOME 10.0, SOME 40.0]",
             optListEqBy approx (vecToList (Rel.orderedGetColOpt cQ1 pFirst), [SOME 10.0, SOME 40.0]));
      check ("PivotLast real Q1 = [SOME 20.0, SOME 40.0]",
             optListEqBy approx (vecToList (Rel.orderedGetColOpt cQ1 pLast), [SOME 20.0, SOME 40.0]));
      check ("PivotFirst string Q1 = [SOME \"x\", SOME \"w\"]",
             vecToList (Rel.orderedGetColOpt cQ1Str pFirstStr) = [SOME "x", SOME "w"]);
      check ("PivotLast string Q1 = [SOME \"z\", SOME \"w\"]",
             vecToList (Rel.orderedGetColOpt cQ1Str pLastStr) = [SOME "z", SOME "w"]);
      check ("melt produces 2 * 3 = 6 rows",
             Rel.orderedNrows meltedOrd = 6
             andalso Rel.orderedColNames meltedOrd = ["dept", "sub", "qtr", "rev"]);
      check ("melt values match pivoted sums",
             optListEqBy approx
               (vecToList (Rel.orderedGetColOpt cMeltedRev meltedOrd),
                [SOME 30.0, SOME 50.0, NONE, SOME 40.0, NONE, SOME 15.0]))
    end

  fun testExplodeDescribeSample () =
    let
      val cId = RelCol.int "id"
      val cTag = RelCol.string "tag"
      val cTags = RelCol.listOf ("tags", cTag)
      val cVal = RelCol.real "v"
      val rList =
        Rel.fromColumns
          [RelCol.fromList cId [1, 2, 3, 4],
           RelCol.fromOptList cTags [SOME ["a", "b"], SOME [], NONE, SOME ["c"]]]
      val expInner = Rel.orderBy [RelExpr.Order.asc cId, RelExpr.Order.asc cTag] (Rel.explode (cTags, cTag) rList)
      val expOuter = Rel.orderBy [RelExpr.Order.asc cId, RelExpr.Order.asc cTag] (Rel.explodeOuter (cTags, cTag) rList)

      val rStats =
        Rel.fromColumns
          [RelCol.fromList cId [1, 2, 3, 4],
           RelCol.fromOptList cVal [SOME 10.0, SOME 20.0, NONE, SOME 30.0],
           RelCol.fromList cTag ["x", "y", "z", "x"]]
      val desc = Rel.describe rStats
      val dVal = valOf (List.find (fn (d : Rel.describe_row) => #col d = "v") desc)
      val dTag = valOf (List.find (fn (d : Rel.describe_row) => #col d = "tag") desc)

      val samp1 = Rel.sample {n = 2, seed = 42} rStats
      val samp2 = Rel.sample {n = 2, seed = 42} rStats
      val sampZero = Rel.sample {n = 0, seed = 42} rStats
      val sampAll = Rel.sample {n = 10, seed = 42} rStats
    in
      check ("explode drops empty/null lists -> 3 rows",
             Rel.orderedNrows expInner = 3
             andalso vecToList (Rel.orderedGetCol cId expInner) = [1, 1, 4]
             andalso vecToList (Rel.orderedGetCol cTag expInner) = ["a", "b", "c"]);
      check ("explodeOuter preserves empty & null lists as NONE -> 5 rows",
             Rel.orderedNrows expOuter = 5
             andalso vecToList (Rel.orderedGetCol cId expOuter) = [1, 1, 2, 3, 4]
             andalso vecToList (Rel.orderedGetColOpt cTag expOuter) = [SOME "a", SOME "b", NONE, NONE, SOME "c"]);
      check ("describe v: count=3, nullCount=1, mean=20.0, std=10.0",
             #count dVal = 3 andalso #nullCount dVal = 1
             andalso optApprox (#mean dVal, SOME 20.0)
             andalso optApprox (#std dVal, SOME 10.0)
             andalso Option.isSome (#minStr dVal) andalso Option.isSome (#maxStr dVal));
      check ("describe tag: non-numeric mean/std = NONE",
             #count dTag = 4 andalso #nullCount dTag = 0
             andalso not (Option.isSome (#mean dTag)) andalso not (Option.isSome (#std dTag))
             andalso #minStr dTag = SOME "x" andalso #maxStr dTag = SOME "z");
      check ("sample deterministic for same seed",
             Rel.nrows samp1 = 2 andalso relToSortedRowStrings samp1 = relToSortedRowStrings samp2);
      check ("sample n=0 -> empty, n>=nrows -> all rows",
             Rel.nrows sampZero = 0 andalso Rel.nrows sampAll = 4)
    end

  fun testOrderByAndWindowAll15Ops () =
    let
      val cGrp = RelCol.string "grp"
      val cDay = RelCol.int "day"
      val cDate = RelCol.date "dt"
      val cScore = RelCol.real "score"
      val cQty = RelCol.int "qty"
      val cNullInt = RelCol.int "ni"

      val d0 = CivilDate.fromYmd {year = 2026, month = 1, day = 1}
      val d1 = CivilDate.addDays (d0, 1)
      val d2 = CivilDate.addDays (d0, 3)
      val d3 = CivilDate.addDays (d0, 4)

      (* Sorting null placement *)
      val rNulls =
        Rel.fromColumns
          [RelCol.fromOptList cNullInt [SOME 2, NONE, SOME 1]]
      val oAscFirst = Rel.orderBy [RelExpr.Order.asc cNullInt] rNulls
      val oAscLast = Rel.orderBy [RelExpr.Order.ascNullsLast cNullInt] rNulls
      val oDescFirst = Rel.orderBy [RelExpr.Order.descNullsFirst cNullInt] rNulls
      val oDescLast = Rel.orderBy [RelExpr.Order.desc cNullInt] rNulls

      val () = (
        check ("asc nulls first", vecToList (Rel.orderedGetColOpt cNullInt oAscFirst) = [NONE, SOME 1, SOME 2]);
        check ("ascNullsLast", vecToList (Rel.orderedGetColOpt cNullInt oAscLast) = [SOME 1, SOME 2, NONE]);
        check ("descNullsFirst", vecToList (Rel.orderedGetColOpt cNullInt oDescFirst) = [NONE, SOME 2, SOME 1]);
        check ("desc nulls last", vecToList (Rel.orderedGetColOpt cNullInt oDescLast) = [SOME 2, SOME 1, NONE]);
        check ("orderedHead / orderedTail / orderedSlice / toRel",
               vecToList (Rel.orderedGetColOpt cNullInt (Rel.orderedHead 2 oAscLast)) = [SOME 1, SOME 2]
               andalso vecToList (Rel.orderedGetColOpt cNullInt (Rel.orderedTail 2 oAscLast)) = [SOME 2, NONE]
               andalso vecToList (Rel.orderedGetColOpt cNullInt (Rel.orderedSlice (1, 1) oAscLast)) = [SOME 2]
               andalso Rel.nrows (Rel.toRel oAscLast) = 3
               andalso Rel.orderedNcols oAscLast = 1)
      )

      (* Partitioned window dataset with ties on day for rank/denseRank/percentRank/cumeDist *)
      val rWin =
        Rel.fromColumns
          [RelCol.fromList cGrp   ["A",   "A",   "A",   "A",   "B",   "B"],
           RelCol.fromList cDay   [1,     2,     2,     5,     1,     4],
           RelCol.fromList cDate  [d0,    d1,    d2,    d3,    d0,    d2],
           RelCol.fromList cScore [10.0,  20.0,  30.0,  40.0,  5.0,   15.0],
           RelCol.fromList cQty   [1,     2,     3,     4,     10,    20]]

      val cRn = RelCol.int "rn"
      val cRk = RelCol.int "rk"
      val cDrk = RelCol.int "drk"
      val cTile = RelCol.int "tile"
      val cPct = RelCol.real "pct"
      val cCume = RelCol.real "cume"
      val cLag = RelCol.real "lag1"
      val cLead = RelCol.real "lead1"
      val cCsum = RelCol.real "csum"
      val cCsumI = RelCol.int "csumI"
      val cCprod = RelCol.real "cprod"
      val cCmin = RelCol.real "cmin"
      val cCmax = RelCol.real "cmax"
      val cRollSum = RelCol.real "rsum"
      val cRollMean = RelCol.real "rmean"
      val cRollMin = RelCol.real "rmin"
      val cRollMax = RelCol.real "rmax"
      val cRollStd = RelCol.real "rstd"
      val cRRangeInt = RelCol.real "rr_int"
      val cRRangeDate = RelCol.real "rr_date"

      val specsNoRank = [
        RelExpr.Win.rowNumber cRn,
        RelExpr.Win.ntile (cTile, 2),
        RelExpr.Win.lag {out = cLag, src = cScore, offset = 1, default = SOME ~1.0},
        RelExpr.Win.lead {out = cLead, src = cScore, offset = 1, default = NONE},
        RelExpr.Win.cumsum (cCsum, cScore),
        RelExpr.Win.cumsumInt (cCsumI, cQty),
        RelExpr.Win.cumprod (cCprod, cScore),
        RelExpr.Win.cummin (cCmin, cScore),
        RelExpr.Win.cummax (cCmax, cScore),
        RelExpr.Win.rolling {out = cRollSum, src = cScore, windowSize = 2, minPeriods = 1, aggOp = RelExpr.RollSum},
        RelExpr.Win.rolling {out = cRollMean, src = cScore, windowSize = 2, minPeriods = 2, aggOp = RelExpr.RollMean},
        RelExpr.Win.rolling {out = cRollMin, src = cScore, windowSize = 2, minPeriods = 1, aggOp = RelExpr.RollMin},
        RelExpr.Win.rolling {out = cRollMax, src = cScore, windowSize = 2, minPeriods = 1, aggOp = RelExpr.RollMax},
        RelExpr.Win.rolling {out = cRollStd, src = cScore, windowSize = 2, minPeriods = 2, aggOp = RelExpr.RollStd},
        RelExpr.Win.rollingRange {out = cRRangeInt, src = cScore, by = cDay,
                                  inWindow = fn (lo, cur) => cur - lo <= 1, aggOp = RelExpr.RollSum},
        RelExpr.Win.rollingRange {out = cRRangeDate, src = cScore, by = cDate,
                                  inWindow = fn (lo, cur) => CivilDate.diffDays (lo, cur) <= 2, aggOp = RelExpr.RollSum}
      ]

      val w = Rel.window [RelCol.any cGrp] [RelExpr.Order.asc cDay, RelExpr.Order.asc cScore] specsNoRank rWin
      (* Separate peer-tie window ordered solely by cDay so day=2 forms a 2-row peer group *)
      val wRank =
        Rel.window [RelCol.any cGrp] [RelExpr.Order.asc cDay]
          [RelExpr.Win.rank cRk,
           RelExpr.Win.denseRank cDrk,
           RelExpr.Win.percentRank cPct,
           RelExpr.Win.cumeDist cCume]
          rWin
      (* Partition A (4 rows): days [1, 2, 2, 5], scores [10, 20, 30, 40]
         Partition B (2 rows): days [1, 4], scores [5, 15] *)
      val rns = vecToList (Rel.orderedGetCol cRn w)
      val rks = vecToList (Rel.orderedGetCol cRk wRank)
      val drks = vecToList (Rel.orderedGetCol cDrk wRank)
      val tiles = vecToList (Rel.orderedGetCol cTile w)
      val pcts = vecToList (Rel.orderedGetCol cPct wRank)
      val cumes = vecToList (Rel.orderedGetCol cCume wRank)
      val lags = vecToList (Rel.orderedGetCol cLag w)
      val leads = vecToList (Rel.orderedGetColOpt cLead w)
      val csums = vecToList (Rel.orderedGetCol cCsum w)
      val csumIs = vecToList (Rel.orderedGetCol cCsumI w)
      val cprods = vecToList (Rel.orderedGetCol cCprod w)
      val cmins = vecToList (Rel.orderedGetCol cCmin w)
      val cmaxs = vecToList (Rel.orderedGetCol cCmax w)
      val rsums = vecToList (Rel.orderedGetCol cRollSum w)
      val rmeans = vecToList (Rel.orderedGetColOpt cRollMean w)
      val rmins = vecToList (Rel.orderedGetCol cRollMin w)
      val rmaxs = vecToList (Rel.orderedGetCol cRollMax w)
      val rstds = vecToList (Rel.orderedGetColOpt cRollStd w)
      val rrInts = vecToList (Rel.orderedGetCol cRRangeInt w)
      val rrDates = vecToList (Rel.orderedGetCol cRRangeDate w)

      (* Also verify windowOrdered on an already-sorted relation *)
      val preOrd = Rel.orderBy [RelExpr.Order.asc cGrp, RelExpr.Order.asc cDay, RelExpr.Order.asc cScore] rWin
      val wOrd = Rel.windowOrdered [RelCol.any cGrp] [RelExpr.Win.rowNumber cRn, RelExpr.Win.cumsumInt (cCsumI, cQty)] preOrd
    in
      check ("Win.rowNumber", rns = [1, 2, 3, 4, 1, 2]);
      check ("Win.rank (ties on day=2)", rks = [1, 2, 2, 4, 1, 2]);
      check ("Win.denseRank", drks = [1, 2, 2, 3, 1, 2]);
      check ("Win.ntile(2)", tiles = [1, 1, 2, 2, 1, 2]);
      check ("Win.percentRank", listEqBy approx (pcts, [0.0, 1.0/3.0, 1.0/3.0, 1.0, 0.0, 1.0]));
      check ("Win.cumeDist", listEqBy approx (cumes, [0.25, 0.75, 0.75, 1.0, 0.5, 1.0]));
      check ("Win.lag", listEqBy approx (lags, [~1.0, 10.0, 20.0, 30.0, ~1.0, 5.0]));
      check ("Win.lead", optListEqBy approx (leads, [SOME 20.0, SOME 30.0, SOME 40.0, NONE, SOME 15.0, NONE]));
      check ("Win.cumsum", listEqBy approx (csums, [10.0, 30.0, 60.0, 100.0, 5.0, 20.0]));
      check ("Win.cumsumInt", csumIs = [1, 3, 6, 10, 10, 30]);
      check ("Win.cumprod", listEqBy approx (cprods, [10.0, 200.0, 6000.0, 240000.0, 5.0, 75.0]));
      check ("Win.cummin", listEqBy approx (cmins, [10.0, 10.0, 10.0, 10.0, 5.0, 5.0]));
      check ("Win.cummax", listEqBy approx (cmaxs, [10.0, 20.0, 30.0, 40.0, 5.0, 15.0]));
      check ("Win.rolling RollSum", listEqBy approx (rsums, [10.0, 30.0, 50.0, 70.0, 5.0, 20.0]));
      check ("Win.rolling RollMean (minPeriods=2)",
             optListEqBy approx (rmeans, [NONE, SOME 15.0, SOME 25.0, SOME 35.0, NONE, SOME 10.0]));
      check ("Win.rolling RollMin", listEqBy approx (rmins, [10.0, 10.0, 20.0, 30.0, 5.0, 5.0]));
      check ("Win.rolling RollMax", listEqBy approx (rmaxs, [10.0, 20.0, 30.0, 40.0, 5.0, 15.0]));
      check ("Win.rolling RollStd (minPeriods=2)",
             optListEqBy approx (rstds, [NONE, SOME (Math.sqrt 50.0), SOME (Math.sqrt 50.0), SOME (Math.sqrt 50.0), NONE, SOME (Math.sqrt 50.0)]));
      check ("Win.rollingRange KInt (cur - lo <= 1)",
             listEqBy approx (rrInts, [10.0, 30.0, 60.0, 40.0, 5.0, 15.0]));
      check ("Win.rollingRange KDate (diffDays <= 2)",
             listEqBy approx (rrDates, [10.0, 30.0, 50.0, 70.0, 5.0, 15.0]));
      check ("windowOrdered preserves sequence and computes partition specs",
             vecToList (Rel.orderedGetCol cRn wOrd) = [1, 2, 3, 4, 1, 2]
             andalso vecToList (Rel.orderedGetCol cCsumI wOrd) = [1, 3, 6, 10, 10, 30])
    end

  fun testAsofJoin () =
    let
      (* 1. KInt with by = [sym]: backward, forward, nearest, withTolerance *)
      val cSym = RelCol.string "sym"
      val cTi = RelCol.int "ti"
      val cTradeId = RelCol.int "tid"
      val cBid = RelCol.real "bid"

      val trades =
        Rel.orderBy [RelExpr.Order.asc cSym, RelExpr.Order.asc cTi]
          (Rel.fromColumns
             [RelCol.fromList cSym ["AAPL", "AAPL", "AAPL", "MSFT"],
              RelCol.fromList cTi  [10,     25,     50,     15],
              RelCol.fromList cTradeId [1,  2,      3,      4]])
      val quotes =
        Rel.orderBy [RelExpr.Order.asc cSym, RelExpr.Order.asc cTi]
          (Rel.fromColumns
             [RelCol.fromList cSym ["AAPL", "AAPL", "MSFT"],
              RelCol.fromList cTi  [12,     30,     10],
              RelCol.fromList cBid [101.0,  102.0,  200.0]])

      val jBack = Rel.asofJoin {by = [RelCol.any cSym], on = cTi, direction = RelExpr.Order.backward} (trades, quotes)
      val jFwd = Rel.asofJoin {by = [RelCol.any cSym], on = cTi, direction = RelExpr.Order.forward} (trades, quotes)
      val jNear = Rel.asofJoin {by = [RelCol.any cSym], on = cTi,
                                direction = RelExpr.Order.nearest (fn (a, b) => Real.fromInt (Int.abs (a - b)))}
                    (trades, quotes)
      val jTol = Rel.asofJoin {by = [RelCol.any cSym], on = cTi,
                               direction = RelExpr.Order.withTolerance (RelExpr.Order.backward, fn (l, r) => l - r <= 10)}
                   (trades, quotes)

      (* 2. KReal with by = [] (unboxed RealVector fast path) *)
      val cTr = RelCol.real "tr"
      val cPx = RelCol.real "px"
      val rTrades = Rel.orderBy [RelExpr.Order.asc cTr]
                      (Rel.fromColumns [RelCol.fromList cTr [1.0, 2.5, 4.0]])
      val rQuotes = Rel.orderBy [RelExpr.Order.asc cTr]
                      (Rel.fromColumns [RelCol.fromList cTr [1.0, 2.0, 3.0],
                                        RelCol.fromList cPx [10.0, 20.0, 30.0]])
      val jRealBack = Rel.asofJoin {by = [], on = cTr, direction = RelExpr.Order.backward} (rTrades, rQuotes)
      val jRealNearTol = Rel.asofJoin {by = [], on = cTr,
                                       direction = RelExpr.Order.withTolerance
                                         (RelExpr.Order.nearest (fn (a, b) => Real.abs (a - b)),
                                          fn (a, b) => Real.abs (a - b) <= 0.6)}
                           (rTrades, rQuotes)

      (* 3. KDate with by = [] (unboxed Rata Die fast path) *)
      val cDt = RelCol.date "dt"
      val cRate = RelCol.real "rate"
      val jan1 = CivilDate.fromYmd {year = 2026, month = 1, day = 1}
      val jan3 = CivilDate.fromYmd {year = 2026, month = 1, day = 3}
      val jan5 = CivilDate.fromYmd {year = 2026, month = 1, day = 5}
      val jan6 = CivilDate.fromYmd {year = 2026, month = 1, day = 6}
      val dLeft = Rel.orderBy [RelExpr.Order.asc cDt]
                    (Rel.fromColumns [RelCol.fromList cDt [jan1, jan3, jan6]])
      val dRight = Rel.orderBy [RelExpr.Order.asc cDt]
                     (Rel.fromColumns [RelCol.fromList cDt [jan1, jan5],
                                       RelCol.fromList cRate [0.04, 0.05]])
      val jDateBack = Rel.asofJoin {by = [], on = cDt,
                                    direction = RelExpr.Order.withTolerance
                                      (RelExpr.Order.backward, fn (l, r) => CivilDate.diffDays (r, l) <= 2)}
                        (dLeft, dRight)
    in
      check ("asofJoin KInt backward",
             optListEqBy approx (vecToList (Rel.orderedGetColOpt cBid jBack),
                                 [NONE, SOME 101.0, SOME 102.0, SOME 200.0]));
      check ("asofJoin KInt forward",
             optListEqBy approx (vecToList (Rel.orderedGetColOpt cBid jFwd),
                                 [SOME 101.0, SOME 102.0, NONE, NONE]));
      check ("asofJoin KInt nearest",
             optListEqBy approx (vecToList (Rel.orderedGetColOpt cBid jNear),
                                 [SOME 101.0, SOME 102.0, SOME 102.0, SOME 200.0]));
      check ("asofJoin KInt backward withTolerance (<= 10)",
             optListEqBy approx (vecToList (Rel.orderedGetColOpt cBid jTol),
                                 [NONE, NONE, NONE, SOME 200.0]));
      check ("asofJoin KReal backward",
             optListEqBy approx (vecToList (Rel.orderedGetColOpt cPx jRealBack),
                                 [SOME 10.0, SOME 20.0, SOME 30.0]));
      check ("asofJoin KReal nearest withTolerance",
             optListEqBy approx (vecToList (Rel.orderedGetColOpt cPx jRealNearTol),
                                 [SOME 10.0, SOME 20.0, NONE]));
      check ("asofJoin KDate backward withTolerance (<= 2 days)",
             optListEqBy approx (vecToList (Rel.orderedGetColOpt cRate jDateBack),
                                 [SOME 0.04, SOME 0.04, SOME 0.05]))
    end

  fun testOptimizerAndExprRegressions () =
    let
      val cA = RelCol.int "a"
      val cB = RelCol.int "b"
      val cC = RelCol.int "c"
      val cX = RelCol.real "x"
      val cOut = RelCol.real "out"
      val cBy = RelCol.int "by"
      val cOrd = RelCol.int "ord"
      val unoptCfg : RelPlan.opt_config = {
        pruneProjections = false,
        pushPredicates = false,
        fuseFilters = false,
        pushToBackends = false,
        latticeRollup = false,
        autoCyclicWcoj = false
      }

      (* 1. Filter pushdown across Rename (single rename and column swap) *)
      val rRenBase =
        Rel.fromColumns [RelCol.fromList cA [1, 2, 3, 4],
                         RelCol.fromList cB [40, 30, 20, 10]]
      val qRenSingle =
        Rel.select (RelExpr.gt (RelExpr.col cC, RelExpr.litInt 2))
          (Rel.renameCols [("a", "c")] rRenBase)
      val qRenSwap =
        Rel.select (RelExpr.andb (RelExpr.gt (RelExpr.col cA, RelExpr.litInt 15),
                                  RelExpr.lt (RelExpr.col cB, RelExpr.litInt 4)))
          (Rel.renameCols [("a", "b"), ("b", "a")] rRenBase)
      val () = (
        check ("select over renameCols opt == unopt",
               relToSortedRowStrings (Rel.materialize qRenSingle)
               = relToSortedRowStrings (Rel.materializeWith unoptCfg qRenSingle));
        check ("select over renameCols single values",
               Rel.nrows (Rel.materialize qRenSingle) = 2);
        check ("select over column swap opt == unopt",
               relToSortedRowStrings (Rel.materialize qRenSwap)
               = relToSortedRowStrings (Rel.materializeWith unoptCfg qRenSwap));
        check ("select over column swap row count = 3",
               Rel.nrows (Rel.materialize qRenSwap) = 3)
      )

      (* 2. DropCols & Rename/WithCols under pruneProjections (must preserve order, FDs, and not crash) *)
      val rDrop =
        Rel.fromColumns [RelCol.fromList cA [1, 2],
                         RelCol.fromList cB [10, 20],
                         RelCol.fromList cC [100, 200]]
      val rDropKeyed =
        Rel.fromColumnsWithKey [RelCol.any cB]
          [RelCol.fromList cA [1, 2],
           RelCol.fromList cB [10, 20],
           RelCol.fromList cC [100, 200]]
      val qDrop = Rel.dropCols ["c"] rDrop
      val qDropWithColsKeyed =
        Rel.dropCols ["c"]
          (Rel.withCol (cA, RelExpr.mulInt (RelExpr.col cB, RelExpr.litInt 2)) rDropKeyed)
      val qDropWithColsKeyless =
        Rel.dropCols ["c"]
          (Rel.withCols
             [RelPlan.colAssign cA (RelExpr.mulInt (RelExpr.col cB, RelExpr.litInt 3)),
              RelPlan.colAssign cC (RelExpr.mulInt (RelExpr.col cB, RelExpr.litInt 2))]
             rDrop)
      val qPruneRenameUnused =
        Rel.project [RelCol.any cB] (Rel.renameCols [("a", "c")] rRenBase)
      val qPruneRenameSwap =
        Rel.project [RelCol.any cA] (Rel.renameCols [("a", "b"), ("b", "a")] rRenBase)
      val qPruneWithColsOverlap =
        Rel.project [RelCol.any cB, RelCol.any cC]
          (Rel.withCols
             [RelPlan.colAssign cA (RelExpr.mulInt (RelExpr.col cB, RelExpr.litInt 2)),
              RelPlan.colAssign cC (RelExpr.addInt (RelExpr.col cA, RelExpr.litInt 1))]
             rDrop)
      val rFdCtoB =
        Rel.fromColumnsRaw {
          columns = [RelCol.fromList cA [1, 2],
                     RelCol.fromList cB [10, 20],
                     RelCol.fromList cC [100, 200]],
          fds = FdSet.fromList [{lhs = FdSet.setFromList ["c"], rhs = FdSet.setFromList ["b"]}],
          rejectNaN = false
        }
      val qPruneWithColsFd =
        Rel.project [RelCol.any cC]
          (Rel.withCol (cA, RelExpr.mulInt (RelExpr.col cB, RelExpr.litInt 2)) rFdCtoB)
      val () = (
        check ("dropCols opt == unopt",
               relToSortedRowStrings (Rel.materialize qDrop)
               = relToSortedRowStrings (Rel.materializeWith unoptCfg qDrop));
        check ("dropCols over keyed withCol preserves order and values",
               Rel.colNames (Rel.materialize qDropWithColsKeyed) = ["a", "b"]
               andalso relToSortedRowStrings (Rel.materialize qDropWithColsKeyed)
                       = relToSortedRowStrings (Rel.materializeWith unoptCfg qDropWithColsKeyed));
        check ("dropCols over keyless withCols preserves order after Scan pruning",
               Rel.colNames (Rel.materialize qDropWithColsKeyless) = ["a", "b"]
               andalso relToSortedRowStrings (Rel.materialize qDropWithColsKeyless)
                       = relToSortedRowStrings (Rel.materializeWith unoptCfg qDropWithColsKeyless));
        check ("project pruning renamed column opt == unopt",
               relToSortedRowStrings (Rel.materialize qPruneRenameUnused)
               = relToSortedRowStrings (Rel.materializeWith unoptCfg qPruneRenameUnused));
        check ("project pruning half of column swap opt == unopt",
               relToSortedRowStrings (Rel.materialize qPruneRenameSwap)
               = relToSortedRowStrings (Rel.materializeWith unoptCfg qPruneRenameSwap));
        check ("project over withCols preserves FDs when dropped target is read by kept item",
               relToSortedRowStrings (Rel.materialize qPruneWithColsOverlap)
               = relToSortedRowStrings (Rel.materializeWith unoptCfg qPruneWithColsOverlap));
        check ("project over withCols preserves FDs when input scan has non-empty FDs",
               relToSortedRowStrings (Rel.materialize qPruneWithColsFd)
               = relToSortedRowStrings (Rel.materializeWith unoptCfg qPruneWithColsFd))
      )

      (* 3. Project(dropKeys=false) over ProjectDroppingKeys(dropKeys=true) on keyless relation *)
      val rDup =
        Rel.fromColumns [RelCol.fromList cA [1, 1, 1],
                         RelCol.fromList cB [10, 20, 20]]
      val qProjFusion =
        Rel.project [RelCol.any cA] (Rel.projectDroppingKeys [RelCol.any cA, RelCol.any cB] rDup)
      val () =
        check ("project over projectDroppingKeys preserves row count opt == unopt (2 rows)",
               Rel.nrows (Rel.materialize qProjFusion) = 2
               andalso relToSortedRowStrings (Rel.materialize qProjFusion)
                       = relToSortedRowStrings (Rel.materializeWith unoptCfg qProjFusion))

      (* 4. CrossJoinWithSuffix intra-side suffix collision raises SchemaError *)
      val rLeftColl =
        Rel.fromColumns [RelCol.fromList cA [1],
                         RelCol.fromList (RelCol.int "a_l") [2]]
      val rRightColl = Rel.fromColumns [RelCol.fromList cA [3]]
      val () =
        Expect.raises ("crossJoinWithSuffix intra-side collision raises SchemaError",
          fn Rel.SchemaError _ => true | _ => false,
          fn () => Rel.materialize (Rel.crossJoinWithSuffix {leftSuffix = "_l", rightSuffix = "_r"} (rLeftColl, rRightColl)))

      (* 5. ThetaJoin empty input validates columns + chunked execution matches naive *)
      val rEmptyA = Rel.empty [RelCol.any cA]
      val rNonEmptyB = Rel.fromColumns [RelCol.fromList cB [1, 2, 3]]
      val () =
        Expect.raises ("thetaJoin empty input still validates missing column",
          fn Rel.ColumnNotFound _ => true | _ => false,
          fn () =>
            Rel.materialize
              (Rel.thetaJoin (RelExpr.eq (RelExpr.col cC, RelExpr.litInt 1)) (rEmptyA, rNonEmptyB)))
      val rL30 = Rel.fromColumns [RelCol.tabulate cA 30 (fn i => i)]
      val rR20 = Rel.fromColumns [RelCol.tabulate cB 20 (fn i => i * 2)]
      val qTheta = Rel.thetaJoin (RelExpr.eq (RelExpr.col cA, RelExpr.col cB)) (rL30, rR20)
      val () =
        check ("chunked thetaJoin produces 15 exact matches",
               Rel.nrows (Rel.materialize qTheta) = 15)

      (* 6. Divide with |S| > 8 (hash-set path) *)
      val sDiv = Rel.fromColumns [RelCol.tabulate cB 12 (fn i => i)]
      val rDiv =
        Rel.fromColumns
          [RelCol.fromList cA (List.tabulate (12, fn _ => 1) @ List.tabulate (11, fn _ => 2) @ List.tabulate (12, fn _ => 3)),
           RelCol.fromList cB (List.tabulate (12, fn i => i) @ List.tabulate (11, fn i => i) @ List.tabulate (12, fn i => i))]
      val divRes = Rel.orderBy [RelExpr.Order.asc cA] (Rel.divide (rDiv, sDiv))
      val () =
        check ("divide with |S|=12 selects only complete quotients [1, 3]",
               vecToList (Rel.orderedGetCol cA divRes) = [1, 3])

      (* 7. RelExpr.isIn with > 8 items (binary-search path) and empty list *)
      val bigSet = List.tabulate (25, fn i => i * 3)
      val rIn = Rel.fromColumns [RelCol.fromOptList cA [SOME 0, SOME 4, SOME 9, NONE, SOME 72, SOME 75]]
      val qInBig = Rel.select (RelExpr.isIn (RelExpr.col cA, bigSet)) rIn
      val qInEmpty = Rel.select (RelExpr.isIn (RelExpr.col cA, [])) rIn
      val () = (
        check ("isIn >8 items matches [0, 9, 72]",
               vecToList (Rel.orderedGetCol cA (Rel.orderBy [RelExpr.Order.asc cA] qInBig)) = [0, 9, 72]);
        check ("isIn empty list yields 0 rows", Rel.nrows qInEmpty = 0)
      )

      (* 8. DAG-shared expression O(1) depth/deps/isPushable (no 2^30 blowup) *)
      val dagExpr =
        let
          fun build (0, e) = e
            | build (k, e) = build (k - 1, RelExpr.add (e, e))
        in
          build (30, RelExpr.col cX)
        end
      val () =
        check ("DAG expression depth/deps/isPushable run in O(1)",
               RelExpr.isPushable dagExpr
               andalso FdSet.setEqual (RelExpr.deps dagExpr, FdSet.setFromList ["x"]))

      (* 9. IEEE-754 NaN/Inf in Agg.std, Agg.median, Agg.quantile, and SWAG Win.rolling / rollingRange *)
      val nanVal = 0.0 / 0.0
      val rNanStd = Rel.fromColumns [RelCol.fromList cX [1.0, nanVal, 3.0]]
      val stdNan = Vector.sub (Rel.getCol cOut (Rel.aggAll [RelExpr.Agg.std (cOut, cX)] rNanStd), 0)
      val rInfMed = Rel.fromColumns [RelCol.fromList cX [Real.posInf, Real.posInf]]
      val medInf = Vector.sub (Rel.getCol cOut (Rel.aggAll [RelExpr.Agg.median (cOut, cX)] rInfMed), 0)
      val rHugeQ = Rel.fromColumns [RelCol.fromList cX [~1.0E308, 1.0E308]]
      val medHuge = Vector.sub (Rel.getCol cOut (Rel.aggAll [RelExpr.Agg.median (cOut, cX)] rHugeQ), 0)
      val () = (
        check ("Agg.std preserves NaN (does not return 0.0)", Real.isNan stdNan);
        check ("Agg.median of [+inf, +inf] is +inf (not NaN)",
               Real.== (medInf, Real.posInf));
        check ("Agg.median of [~1e308, 1e308] avoids diff overflow",
               Real.isFinite medHuge andalso Real.abs medHuge <= 1.0E295)
      )

      (* SWAG rolling window: +inf enters and leaves without poisoning subsequent finite windows *)
      val rSwag =
        Rel.fromColumns
          [RelCol.fromList cOrd [1, 2, 3, 4, 5],
           RelCol.fromList cX   [10.0, Real.posInf, 20.0, 30.0, 40.0]]
      val wSwag =
        Rel.window [] [RelExpr.Order.asc cOrd]
          [RelExpr.Win.rolling {out = cOut, src = cX, windowSize = 2, minPeriods = 2, aggOp = RelExpr.RollStd}]
          rSwag
      val swagStds = vecToList (Rel.orderedGetColOpt cOut wSwag)
      val () =
        check ("SWAG RollStd yields NaN while +inf in window, then recovers exact finite std",
               case swagStds of
                 [NONE, SOME s1, SOME s2, SOME s3, SOME s4] =>
                   Real.isNan s1 andalso Real.isNan s2
                   andalso approx (s3, Math.sqrt 50.0) andalso approx (s4, Math.sqrt 50.0)
               | _ => false)

      (* rollingRange with NULL `by` in the middle of an ordered sequence *)
      val rRangeNull =
        Rel.orderBy [RelExpr.Order.asc cOrd]
          (Rel.fromColumns
             [RelCol.fromList cOrd [1, 2, 3],
              RelCol.fromOptList cBy [SOME 10, NONE, SOME 12],
              RelCol.fromList cX [100.0, 200.0, 300.0]])
      val wRangeNull =
        Rel.windowOrdered []
          [RelExpr.Win.rollingRange {out = cOut, src = cX, by = cBy,
                                     inWindow = fn (lo, cur) => cur - lo <= 5,
                                     aggOp = RelExpr.RollSum}]
          rRangeNull
      val () =
        check ("rollingRange skips middle NULL `by` without dropping prior non-null rows",
               optListEqBy approx
                 (vecToList (Rel.orderedGetColOpt cOut wRangeNull),
                  [SOME 100.0, NONE, SOME 400.0]))

      (* 10. Negative limit raises ExecError & orderBy is stable on ties *)
      val () =
        Expect.raises ("negative limit raises ExecError",
          fn Rel.ExecError _ => true | _ => false,
          fn () => Rel.materialize (Rel.limit ~1 rDrop))
      val rTie =
        Rel.fromColumns
          [RelCol.fromList cA [1, 1, 1, 1, 1],
           RelCol.fromList cB [10, 20, 30, 40, 50]]
      val oTie = Rel.orderBy [RelExpr.Order.asc cA] rTie
      val () =
        check ("orderBy is stable on tied keys",
               vecToList (Rel.orderedGetCol cB oTie) = [10, 20, 30, 40, 50])
    in
      ()
    end

  val tests =
    Test.describe "relation/olap"
      [Test.it "groupingSets-rollup-cube-and-lattice" testGroupingSetsRollupCube,
       Test.it "pivot-7-modes-and-melt" testPivotAndMelt,
       Test.it "explode-describe-sample" testExplodeDescribeSample,
       Test.it "orderBy-and-window-all-15-ops" testOrderByAndWindowAll15Ops,
       Test.it "asofJoin-directions-tolerance-kinds" testAsofJoin,
       Test.it "optimizer-and-expr-regressions" testOptimizerAndExprRegressions]
end

structure RelationOlapMain = Main (struct val name = "relation/olap" val tests = RelationOlapTest.tests end)
val () = RelationOlapMain.main ()
