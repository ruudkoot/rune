(* libraries: test/unit collections pretty json calendar math/float math/stats rational sqlite csv relation cube *)
(* Deterministic -O2 benchmark suite and fast test-lib smoke check for lib/cube
   (docs/plans/lib/cube.md, M14: B1-B8).
   Default (no --bench): runs fast (<2s) smoke checks of all benchmarks under Test/Main.
   With --bench: runs the full-scale workloads, prints Runtime.stats () summaries,
   and asserts every production performance target. *)
structure CubeBench =
struct
  val check = Expect.that

  fun elapsedMicros (t0 : Time.time, t1 : Time.time) : real =
    Real.fromLargeInt (Time.toMicroseconds (Time.- (t1, t0)))

  fun fmtReal (dec : int, x : real) : string =
    if not (Real.isFinite x) then "0.0"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME dec)) (~x)
    else Real.fmt (StringCvt.FIX (SOME dec)) x

  fun padRight (w : int, s : string) : string =
    let val n = String.size s
    in if n >= w then s else s ^ CharVector.tabulate (w - n, fn _ => #" ") end

  fun padLeft (w : int, s : string) : string =
    let val n = String.size s
    in if n >= w then s else CharVector.tabulate (w - n, fn _ => #" ") ^ s end

  fun measureWithStats (f : unit -> 'a) : 'a * real * {instrs : int, allocMiB : real, liveMiB : real} =
    let
      val s0 = Runtime.stats ()
      val t0 = Time.now ()
      val r = f ()
      val t1 = Time.now ()
      val s1 = Runtime.stats ()
      val ms0 = elapsedMicros (t0, t1) / 1000.0
      val ms = if ms0 < 0.001 then 0.001 else ms0
      val instrs = #instructions s1 - #instructions s0
      val allocMiB = Real.fromInt (#bytes s1 - #bytes s0) / 1048576.0
      val liveMiB = Real.fromInt (#live s1) / 1048576.0
    in
      (r, ms, {instrs = instrs, allocMiB = allocMiB, liveMiB = liveMiB})
    end

  fun reportStatLine (name : string, ms : real, targetStr : string,
                      st : {instrs : int, allocMiB : real, liveMiB : real}) : unit =
    print ("  " ^ padRight (44, name) ^
           padLeft (9, fmtReal (2, ms)) ^ " ms  " ^
           padLeft (10, targetStr) ^ "  " ^
           padLeft (12, Int.toString (#instrs st)) ^ " instrs  " ^
           padLeft (7, fmtReal (2, #allocMiB st)) ^ " MiB alloc  " ^
           padLeft (6, fmtReal (2, #liveMiB st)) ^ " MiB live\n")

  val benchFailuresRef = ref ([] : string list)

  fun assertBelow (label : string, ms : real, limitMs : real) : unit =
    if ms < limitMs then ()
    else
      benchFailuresRef :=
        (label ^ ": " ^ fmtReal (2, ms) ^ " ms exceeded target < " ^ fmtReal (2, limitMs) ^ " ms")
        :: (!benchFailuresRef)

  fun assertSpeedup (label : string, slowMs : real, fastMs : real, minRatio : real) : unit =
    let val ratio = slowMs / fastMs
    in
      if ratio >= minRatio then ()
      else
        benchFailuresRef :=
          (label ^ ": speedup " ^ fmtReal (2, ratio) ^ "x below target >= " ^
           fmtReal (1, minRatio) ^ "x (slow=" ^ fmtReal (2, slowMs) ^
           " ms, fast=" ^ fmtReal (2, fastMs) ^ " ms)")
          :: (!benchFailuresRef)
    end

  fun approx (a : real, b : real) : bool =
    Real.abs (a - b) <= 1.0E~6 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun cellApprox (v : CubeVal.cell_val, expected : real) : bool =
    case CubeVal.toRealOpt v of
      SOME r => approx (r, expected)
    | NONE => false

  fun rat (n : int, d : int) : Rational.t =
    Rational.make (IntInf.fromInt n, IntInf.fromInt d)

  (* ---- B1_holap_vs_rolap: 100k-fact 4-dim star schema, 20 rollups ---- *)

  fun runB1HolapVsRolap (nFacts : int, nQueries : int, verbose : bool, checkTarget : bool) : unit =
    let
      (* Date: 2 years x 4 quarters x 3 months = 24 months *)
      val cDateId = RelCol.int "date_id"
      val cYear = RelCol.string "yr"
      val cQtr = RelCol.string "qtr"
      val cMo = RelCol.string "mo"
      val dateTbl = Rel.fromColumns [
        RelCol.tabulate cDateId 24 (fn i => i),
        RelCol.tabulate cYear 24 (fn i => if i < 12 then "2025" else "2026"),
        RelCol.tabulate cQtr 24 (fn i => "Q" ^ Int.toString (((i mod 12) div 3) + 1)),
        RelCol.tabulate cMo 24 (fn i => "M" ^ Int.toString (i + 1))
      ]
      val hDate = CubeDim.buildBalanced {
        dimName = "Date", hierName = "Date", hasAll = true, allCaption = "All",
        levels = [
          {name = "Year", keyCol = RelCol.any cYear, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeYears, hideEmpty = false},
          {name = "Quarter", keyCol = RelCol.any cQtr, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeQuarters, hideEmpty = false},
          {name = "Month", keyCol = RelCol.any cDateId, nameCol = SOME (RelCol.any cMo), orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeMonths, hideEmpty = false}
        ],
        table = dateTbl
      }
      val dateDim = CubeDim.makeDimension {
        name = "Date", keyCol = RelCol.any cDateId, hierarchies = [hDate], sourceTable = SOME dateTbl
      }

      (* Geo: 4 regions x 5 cities = 20 cities *)
      val cGeoId = RelCol.int "geo_id"
      val cReg = RelCol.string "region"
      val cCity = RelCol.string "city"
      val regNames = Vector.fromList ["North", "South", "East", "West"]
      val geoTbl = Rel.fromColumns [
        RelCol.tabulate cGeoId 20 (fn i => i),
        RelCol.tabulate cReg 20 (fn i => Vector.sub (regNames, i div 5)),
        RelCol.tabulate cCity 20 (fn i => "City" ^ Int.toString i)
      ]
      val hGeo = CubeDim.buildBalanced {
        dimName = "Geo", hierName = "Geo", hasAll = true, allCaption = "All",
        levels = [
          {name = "Region", keyCol = RelCol.any cReg, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
          {name = "City", keyCol = RelCol.any cGeoId, nameCol = SOME (RelCol.any cCity), orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
        ],
        table = geoTbl
      }
      val geoDim = CubeDim.makeDimension {
        name = "Geo", keyCol = RelCol.any cGeoId, hierarchies = [hGeo], sourceTable = SOME geoTbl
      }

      (* Prod: 4 categories x 5 items = 20 items *)
      val cProdId = RelCol.int "prod_id"
      val cCat = RelCol.string "category"
      val cItem = RelCol.string "item"
      val catNames = Vector.fromList ["Bikes", "Apparel", "Parts", "Accessories"]
      val prodTbl = Rel.fromColumns [
        RelCol.tabulate cProdId 20 (fn i => i),
        RelCol.tabulate cCat 20 (fn i => Vector.sub (catNames, i div 5)),
        RelCol.tabulate cItem 20 (fn i => "Item" ^ Int.toString i)
      ]
      val hProd = CubeDim.buildBalanced {
        dimName = "Prod", hierName = "Prod", hasAll = true, allCaption = "All",
        levels = [
          {name = "Category", keyCol = RelCol.any cCat, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
          {name = "Item", keyCol = RelCol.any cProdId, nameCol = SOME (RelCol.any cItem), orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
        ],
        table = prodTbl
      }
      val prodDim = CubeDim.makeDimension {
        name = "Prod", keyCol = RelCol.any cProdId, hierarchies = [hProd], sourceTable = SOME prodTbl
      }

      (* Chan: 4 channels *)
      val cChanId = RelCol.int "chan_id"
      val cChanName = RelCol.string "channel"
      val chanTbl = Rel.fromColumns [
        RelCol.tabulate cChanId 4 (fn i => i),
        RelCol.tabulate cChanName 4 (fn i => "Chan" ^ Int.toString i)
      ]
      val hChan = CubeDim.buildBalanced {
        dimName = "Chan", hierName = "Chan", hasAll = true, allCaption = "All",
        levels = [
          {name = "Channel", keyCol = RelCol.any cChanId, nameCol = SOME (RelCol.any cChanName), orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
        ],
        table = chanTbl
      }
      val chanDim = CubeDim.makeDimension {
        name = "Chan", keyCol = RelCol.any cChanId, hierarchies = [hChan], sourceTable = SOME chanTbl
      }

      val fSales = RelCol.real "sales"
      val fQty = RelCol.int64 "qty"
      val factRel = Rel.fromColumns [
        RelCol.tabulate cDateId nFacts (fn i => i mod 24),
        RelCol.tabulate cGeoId nFacts (fn i => (i * 7) mod 20),
        RelCol.tabulate cProdId nFacts (fn i => (i * 11) mod 20),
        RelCol.tabulate cChanId nFacts (fn i => i mod 4),
        RelCol.tabulate fSales nFacts (fn i => Real.fromInt ((i mod 100) + 1) * 1.25),
        RelCol.tabulate fQty nFacts (fn i => Int64.fromInt ((i mod 5) + 1))
      ]

      val schema = CubeSchema.starCube {
        name = "Star4D",
        factTable = "fact_star4d",
        dims = [
          CubeSchema.dimUsage {roleName = "Date", dimName = "Date", factKeyCol = "date_id", dimKeyCol = "date_id"},
          CubeSchema.dimUsage {roleName = "Geo", dimName = "Geo", factKeyCol = "geo_id", dimKeyCol = "geo_id"},
          CubeSchema.dimUsage {roleName = "Prod", dimName = "Prod", factKeyCol = "prod_id", dimKeyCol = "prod_id"},
          CubeSchema.dimUsage {roleName = "Chan", dimName = "Chan", factKeyCol = "chan_id", dimKeyCol = "chan_id"}
        ],
        measures = [
          CubeSchema.measure {name = "Sales", sourceCol = "sales", aggKind = CubeSchema.AggSum},
          {name = "Qty", sourceCol = "qty", aggKind = CubeSchema.AggSum,
           precision = CubeSchema.PrecInt64, formatString = NONE, visible = true,
           timeDim = NONE, accountDim = NONE, nonEmptyBehavior = [], description = ""}
        ]
      }

      val cubeBase = Cube.build {
        schema = schema,
        dimensions = [dateDim, geoDim, prodDim, chanDim],
        facts = [("Star4D", Cube.FactRel factRel)]
      }

      (* Covering cuboid at Year/Quarter x Region x Category grain *)
      val cubeHolap =
        Cube.materializeCuboids ("Star4D", [[("Date", 2), ("Geo", 1), ("Prod", 1)]]) cubeBase
      val cubeRolap = Cube.withMode CubeStore.ModeRolap cubeHolap

      val queries = List.tabulate (nQueries, fn i =>
        let
          val reg = Vector.sub (regNames, i mod 4)
          val yr = if (i div 4) mod 2 = 0 then "2025" else "2026"
        in
          case i mod 5 of
            0 => "SELECT {[Measures].[Sales], [Measures].[Qty]} ON COLUMNS, {[Date].[Date].[" ^ yr ^ "].Children} ON ROWS FROM [Star4D] WHERE ([Geo].[Geo].[Region].[" ^ reg ^ "])"
          | 1 => "SELECT {[Measures].[Sales]} ON COLUMNS, {[Prod].[Prod].[Category].Members} ON ROWS FROM [Star4D] WHERE ([Date].[Date].[" ^ yr ^ "])"
          | 2 => "SELECT {[Measures].[Sales]} ON COLUMNS, {[Geo].[Geo].[Region].Members} ON ROWS FROM [Star4D] WHERE ([Date].[Date].[" ^ yr ^ "])"
          | 3 => "SELECT {[Measures].[Sales], [Measures].[Qty]} ON COLUMNS, CrossJoin({[Date].[Date].[Year].Members}, {[Prod].[Prod].[Category].Members}) ON ROWS FROM [Star4D]"
          | _ => "SELECT {[Measures].[Sales]} ON COLUMNS, {[Date].[Date].[" ^ yr ^ "]} ON ROWS FROM [Star4D] WHERE ([Geo].[Geo].[Region].[" ^ reg ^ "], [Prod].[Prod].[Category].[" ^ Vector.sub (catNames, i mod 4) ^ "])"
        end)

      (* Pre-parse queries to measure pure execution vs parse+eval? Execute via executeMdx to include full pipeline *)
      val () = Runtime.collect ()
      val (resRolap, msRolap, stRolap) =
        measureWithStats (fn () => List.map (Cube.executeMdx cubeRolap) queries)
      val () = Runtime.collect ()
      val (resHolap, msHolap, stHolap) =
        measureWithStats (fn () => List.map (Cube.executeMdx cubeHolap) queries)

      val perBatchHolap = msHolap / Real.fromInt (Int.max (1, nQueries))
      val speedup = msRolap / msHolap
      val molapHits = List.foldl (fn (cs, a) => a + #molapHits (CellSet.stats cs)) 0 resHolap
      val parityOk =
        ListPair.allEq (fn (csR, csH) =>
          CellSet.cellCount csR = CellSet.cellCount csH
          andalso CubeVal.equal (CellSet.valueAt (csR, [0, 0]), CellSet.valueAt (csH, [0, 0])))
          (resRolap, resHolap)
      val () =
        if parityOk andalso molapHits >= nQueries then ()
        else raise Fail "B1_holap_vs_rolap: parity or molapHits check failed"
    in
      if verbose then
        (reportStatLine ("B1_rolap (" ^ Int.toString nFacts ^ " facts, " ^ Int.toString nQueries ^ "q)",
                         msRolap, "-", stRolap);
         reportStatLine ("B1_holap (" ^ Int.toString nFacts ^ " facts, " ^ Int.toString nQueries ^ "q, " ^
                         fmtReal (1, speedup) ^ "x, " ^ fmtReal (2, perBatchHolap) ^ "ms/q)",
                         msHolap, "<25.0ms/q", stHolap))
      else ();
      if checkTarget then
        (assertBelow ("B1_holap per-batch", perBatchHolap, 25.0);
         assertSpeedup ("B1_holap_vs_rolap", msRolap, msHolap, 5.0))
      else ()
    end

  (* ---- B2_molap_dense_vs_sparse: 50k dense tile vs 50k sparse CSR (10k probes) ---- *)

  fun runB2MolapDenseVsSparse (d1N : int, d2N : int, nSparse : int, nProbes : int,
                               verbose : bool, checkTarget : bool) : unit =
    let
      val cD1 = RelCol.int "d1"
      val cD2 = RelCol.int "d2"
      val cD3 = RelCol.int "d3"
      val cM = RelCol.real "m"
      val meas = [CubeSchema.measure {name = "m", sourceCol = "m", aggKind = CubeSchema.AggSum}]

      val nDense = d1N * d2N
      val denseSrc = Rel.fromColumns [
        RelCol.tabulate cD1 nDense (fn i => i div d2N),
        RelCol.tabulate cD2 nDense (fn i => i mod d2N),
        RelCol.tabulate cM nDense (fn i => Real.fromInt i * 0.5)
      ]
      val cidDense : CubeStore.cuboid_id = [("d1", 1), ("d2", 1)]
      val stDense = CubeStore.materializeCuboid {
        measureGroup = "MG", id = cidDense,
        dimKeyCols = [("d1", cD1), ("d2", cD2)],
        measures = meas,
        source = denseSrc,
        denseThreshold = 0.25
      } (CubeStore.empty (8 * 1024 * 1024))
      val cDense = Option.valOf (CubeStore.findExact (stDense, "MG", cidDense))
      val () =
        case List.hd (CubeStore.listStats stDense) of
          st => if #layout st = CubeStore.DenseTile then ()
                else raise Fail "B2: expected DenseTile layout"

      (* Sparse 3D cuboid: 1000 x 1000 x 1000 Cartesian space with nSparse entries *)
      val sparseSrc = Rel.fromColumns [
        RelCol.tabulate cD1 nSparse (fn i => (i * 13) mod 1000),
        RelCol.tabulate cD2 nSparse (fn i => (i * 29) mod 1000),
        RelCol.tabulate cD3 nSparse (fn i => (i * 47) mod 1000),
        RelCol.tabulate cM nSparse (fn i => Real.fromInt i * 1.5)
      ]
      val cidSparse : CubeStore.cuboid_id = [("d1", 1), ("d2", 1), ("d3", 1)]
      val stSparse = CubeStore.materializeCuboid {
        measureGroup = "MG", id = cidSparse,
        dimKeyCols = [("d1", cD1), ("d2", cD2), ("d3", cD3)],
        measures = meas,
        source = sparseSrc,
        denseThreshold = 0.25
      } (CubeStore.empty (16 * 1024 * 1024))
      val cSparse = Option.valOf (CubeStore.findExact (stSparse, "MG", cidSparse))
      val () =
        case List.hd (CubeStore.listStats stSparse) of
          st => if #layout st = CubeStore.SparseCsr then ()
                else raise Fail "B2: expected SparseCsr layout"

      val denseProbes = Vector.tabulate (nProbes, fn i =>
        let val idx = (i * 97) mod nDense
        in [idx div d2N, idx mod d2N] end)
      val sparseProbes = Vector.tabulate (nProbes, fn i =>
        let val idx = (i * 97) mod nSparse
        in [(idx * 13) mod 1000, (idx * 29) mod 1000, (idx * 47) mod 1000] end)

      val () = Runtime.collect ()
      val (denseSum, msDense, stD) =
        measureWithStats (fn () =>
          let
            fun loop (i, acc) =
              if i >= nProbes then acc
              else
                case CubeStore.probe (cDense, Vector.sub (denseProbes, i), "m") of
                  CubeVal.VReal x => loop (i + 1, acc + x)
                | _ => loop (i + 1, acc)
          in
            loop (0, 0.0)
          end)
      val () = Runtime.collect ()
      val (sparseSum, msSparse, stS) =
        measureWithStats (fn () =>
          let
            fun loop (i, acc) =
              if i >= nProbes then acc
              else
                case CubeStore.probe (cSparse, Vector.sub (sparseProbes, i), "m") of
                  CubeVal.VReal x => loop (i + 1, acc + x)
                | _ => loop (i + 1, acc)
          in
            loop (0, 0.0)
          end)
      val () =
        if denseSum > 0.0 andalso sparseSum > 0.0 then ()
        else raise Fail "B2: probe sum check failed"
    in
      if verbose then
        (reportStatLine ("B2_dense_tile (" ^ Int.toString nDense ^ " cells, " ^ Int.toString nProbes ^ " probes)",
                         msDense, "<15.0ms", stD);
         reportStatLine ("B2_sparse_csr (" ^ Int.toString nSparse ^ " rows, " ^ Int.toString nProbes ^ " probes)",
                         msSparse, "<40.0ms", stS))
      else ();
      if checkTarget then
        (assertBelow ("B2_dense_tile", msDense, 15.0);
         assertBelow ("B2_sparse_csr", msSparse, 40.0))
      else ()
    end

  (* ---- B3_parent_child_pnl: 500-account ragged P&L hierarchy, 50k ledger facts (PrecRational) ---- *)

  fun runB3ParentChildPnl (nAccts : int, nFacts : int, verbose : bool, checkTarget : bool) : unit =
    let
      (* 3-level ragged P&L:
         0: NetIncome (+)
         1..10: Groups (0..7: +, 8: -, 9: ~)
         11..59: Subgroups (parent = 1 + (i - 11) mod 10)
         60..(nAccts-1): Leaf accounts (parent = 11 + (i - 60) mod 49) *)
      val nGroups = Int.max (1, Int.min (10, nAccts div 5))
      val nSubs = Int.max (0, Int.min (49, nAccts div 5))
      val firstLeaf = 1 + nGroups + nSubs
      val nLeaves = Int.max (1, nAccts - firstLeaf)

      val cAcct = RelCol.int "acct_id"
      val cPar = RelCol.int "parent_id"
      val cName = RelCol.string "acct_name"
      val cOp = RelCol.string "unary_op"

      fun parentOf i =
        if i = 0 then NONE
        else if i <= nGroups then SOME 0
        else if i <= nGroups + nSubs then SOME (1 + ((i - 1 - nGroups) mod nGroups))
        else if nSubs > 0 then SOME (1 + nGroups + ((i - firstLeaf) mod nSubs))
        else SOME 0

      fun opOf i =
        if i = 0 then "+"
        else if i <= nGroups then
          (case i mod 5 of
             4 => "-"
           | 0 => "~"
           | _ => "+")
        else if i mod 7 = 0 then "-"
        else if i mod 11 = 0 then "~"
        else "+"

      val acctTbl = Rel.fromColumns [
        RelCol.tabulate cAcct nAccts (fn i => i),
        RelCol.tabulateOpt cPar nAccts parentOf,
        RelCol.tabulate cName nAccts (fn i => if i = 0 then "NetIncome" else "Acct_" ^ Int.toString i),
        RelCol.tabulate cOp nAccts opOf
      ]
      val hAcct = CubeDim.buildParentChild {
        dimName = "Account", hierName = "Account", hasAll = false, allCaption = "All",
        keyCol = RelCol.any cAcct, parentCol = RelCol.any cPar,
        nameCol = SOME (RelCol.any cName), unaryOpCol = SOME cOp, weightCol = NONE,
        propCols = [], maxDepth = 16, table = acctTbl
      }
      val acctDim = CubeDim.makeDimension {
        name = "Account", keyCol = RelCol.any cAcct, hierarchies = [hAcct], sourceTable = SOME acctTbl
      }

      val cPer = RelCol.string "period"
      val perTbl = Rel.fromColumns [
        RelCol.fromList cPer ["Q1", "Q2", "Q3", "Q4"]
      ]
      val hPer = CubeDim.buildBalanced {
        dimName = "Period", hierName = "Period", hasAll = true, allCaption = "All",
        levels = [{name = "Quarter", keyCol = RelCol.any cPer, nameCol = NONE, orderByCol = NONE,
                   propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
        table = perTbl
      }
      val perDim = CubeDim.makeDimension {
        name = "Period", keyCol = RelCol.any cPer, hierarchies = [hPer], sourceTable = SOME perTbl
      }

      val qtrVec = Vector.fromList ["Q1", "Q2", "Q3", "Q4"]
      val fAmt = RelCol.rational "amt"
      val factRel = Rel.fromColumns [
        RelCol.tabulate cAcct nFacts (fn i => firstLeaf + (i mod nLeaves)),
        RelCol.tabulate cPer nFacts (fn i => Vector.sub (qtrVec, (i div nLeaves) mod 4)),
        RelCol.tabulate fAmt nFacts (fn i => rat ((i mod 50) + 1, 4))
      ]

      val schema = CubeSchema.starCube {
        name = "PnL",
        factTable = "fact_pnl",
        dims = [
          CubeSchema.dimUsage {roleName = "Account", dimName = "Account", factKeyCol = "acct_id", dimKeyCol = "acct_id"},
          CubeSchema.dimUsage {roleName = "Period", dimName = "Period", factKeyCol = "period", dimKeyCol = "period"}
        ],
        measures = [
          CubeSchema.rationalMeasure {name = "Amt", sourceCol = "amt", aggKind = CubeSchema.AggSum}
        ]
      }
      val cube = Cube.build {
        schema = schema,
        dimensions = [acctDim, perDim],
        facts = [("PnL", Cube.FactRel factRel)]
      }
      val mdx =
        "SELECT {[Period].[Period].[Quarter].Members} ON COLUMNS, {[Account].[Account].Members} ON ROWS FROM [PnL]"
      val () = Runtime.collect ()
      val (cs, msPnl, stPnl) = measureWithStats (fn () => Cube.executeMdx cube mdx)
      val netVal = CellSet.valueAt (cs, [0, 0])
      val () =
        case netVal of
          CubeVal.VRational _ => ()
        | _ => raise Fail ("B3_parent_child_pnl: expected VRational at NetIncome, got " ^ CubeVal.toString netVal)
    in
      if verbose then
        reportStatLine ("B3_parent_child_pnl (" ^ Int.toString nAccts ^ " accts, " ^
                        Int.toString nFacts ^ " facts)",
                        msPnl, "<120.0ms", stPnl)
      else ();
      if checkTarget then
        assertBelow ("B3_parent_child_pnl", msPnl, 120.0)
      else ()
    end

  (* ---- B4_calc_solve_order: 1,000-cell cross-tab with 6 calculated members + 3 nested SCOPE passes ---- *)

  fun runB4CalcSolveOrder (nRows : int, verbose : bool, checkTarget : bool) : unit =
    let
      (* 100 rows x (4 base + 6 calc = 10 cols) = 1,000 cells *)
      val nGeo = 10
      val nProd = Int.max (1, nRows div nGeo)

      val cGeo = RelCol.string "geo"
      val geoTbl = Rel.fromColumns [
        RelCol.tabulate cGeo nGeo (fn i => "Geo_" ^ Int.toString i)
      ]
      val hGeo = CubeDim.buildBalanced {
        dimName = "Geo", hierName = "Geo", hasAll = true, allCaption = "All",
        levels = [{name = "Geo", keyCol = RelCol.any cGeo, nameCol = NONE, orderByCol = NONE,
                   propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
        table = geoTbl
      }
      val geoDim = CubeDim.makeDimension {
        name = "Geo", keyCol = RelCol.any cGeo, hierarchies = [hGeo], sourceTable = SOME geoTbl
      }

      val cProd = RelCol.string "prod"
      val prodTbl = Rel.fromColumns [
        RelCol.tabulate cProd nProd (fn i => "Prod_" ^ Int.toString i)
      ]
      val hProd = CubeDim.buildBalanced {
        dimName = "Prod", hierName = "Prod", hasAll = true, allCaption = "All",
        levels = [{name = "Prod", keyCol = RelCol.any cProd, nameCol = NONE, orderByCol = NONE,
                   propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
        table = prodTbl
      }
      val prodDim = CubeDim.makeDimension {
        name = "Prod", keyCol = RelCol.any cProd, hierarchies = [hProd], sourceTable = SOME prodTbl
      }

      val nFact = nGeo * nProd
      val factRel = Rel.fromColumns [
        RelCol.tabulate cGeo nFact (fn i => "Geo_" ^ Int.toString (i div nProd)),
        RelCol.tabulate cProd nFact (fn i => "Prod_" ^ Int.toString (i mod nProd)),
        RelCol.tabulate (RelCol.real "sales") nFact (fn i => Real.fromInt ((i mod 50) + 100)),
        RelCol.tabulate (RelCol.real "cost") nFact (fn i => Real.fromInt ((i mod 30) + 50)),
        RelCol.tabulate (RelCol.real "tax") nFact (fn i => Real.fromInt ((i mod 10) + 5)),
        RelCol.tabulate (RelCol.real "disc") nFact (fn i => Real.fromInt ((i mod 8) + 2))
      ]

      val schema = CubeSchema.starCube {
        name = "ScopeCube",
        factTable = "fact_scope",
        dims = [
          CubeSchema.dimUsage {roleName = "Geo", dimName = "Geo", factKeyCol = "geo", dimKeyCol = "geo"},
          CubeSchema.dimUsage {roleName = "Prod", dimName = "Prod", factKeyCol = "prod", dimKeyCol = "prod"}
        ],
        measures = [
          CubeSchema.measure {name = "Sales", sourceCol = "sales", aggKind = CubeSchema.AggSum},
          CubeSchema.measure {name = "Cost", sourceCol = "cost", aggKind = CubeSchema.AggSum},
          CubeSchema.measure {name = "Tax", sourceCol = "tax", aggKind = CubeSchema.AggSum},
          CubeSchema.measure {name = "Disc", sourceCol = "disc", aggKind = CubeSchema.AggSum}
        ]
      }
      val script =
        "CALCULATE;\n"
        ^ "SCOPE ([Geo].[Geo].[Geo].[Geo_0]);\n"
        ^ "  THIS = THIS * 1.1;\n"
        ^ "  SCOPE ([Prod].[Prod].[Prod].[Prod_0]);\n"
        ^ "    THIS = THIS + 50.0;\n"
        ^ "    SCOPE ([Measures].[Cost]);\n"
        ^ "      THIS = THIS * 0.9;\n"
        ^ "    END SCOPE;\n"
        ^ "  END SCOPE;\n"
        ^ "END SCOPE;"

      val cube = Cube.withScript script (Cube.build {
        schema = schema,
        dimensions = [geoDim, prodDim],
        facts = [("ScopeCube", Cube.FactRel factRel)]
      })

      val mdx =
        "WITH "
        ^ "MEMBER [Measures].[NetSales] AS [Measures].[Sales] - [Measures].[Disc], SOLVE_ORDER = 1 "
        ^ "MEMBER [Measures].[GrossMargin] AS [Measures].[NetSales] - [Measures].[Cost], SOLVE_ORDER = 2 "
        ^ "MEMBER [Measures].[NetProfit] AS [Measures].[GrossMargin] - [Measures].[Tax], SOLVE_ORDER = 3 "
        ^ "MEMBER [Measures].[MarginPct] AS [Measures].[GrossMargin] / [Measures].[NetSales], SOLVE_ORDER = 4 "
        ^ "MEMBER [Measures].[ProfitPct] AS [Measures].[NetProfit] / [Measures].[Sales], SOLVE_ORDER = 5 "
        ^ "MEMBER [Measures].[CostRatio] AS [Measures].[Cost] / [Measures].[Sales], SOLVE_ORDER = 6 "
        ^ "SELECT {[Measures].[Sales], [Measures].[Cost], [Measures].[Tax], [Measures].[Disc], "
        ^ "        [Measures].[NetSales], [Measures].[GrossMargin], [Measures].[NetProfit], "
        ^ "        [Measures].[MarginPct], [Measures].[ProfitPct], [Measures].[CostRatio]} ON COLUMNS, "
        ^ "CrossJoin([Geo].[Geo].[Geo].Members, [Prod].[Prod].[Prod].Members) ON ROWS "
        ^ "FROM [ScopeCube]"

      val () = Runtime.collect ()
      val (cs, msScope, stScope) = measureWithStats (fn () => Cube.executeMdx cube mdx)
      val expectedCells = 10 * nGeo * nProd
      val () =
        if CellSet.cellCount cs = expectedCells then ()
        else raise Fail ("B4_calc_solve_order: expected " ^ Int.toString expectedCells ^
                         " cells, got " ^ Int.toString (CellSet.cellCount cs))
    in
      if verbose then
        reportStatLine ("B4_calc_solve_order (" ^ Int.toString expectedCells ^ " cells, 6 calc, 3 SCOPE)",
                        msScope, "<60.0ms", stScope)
      else ();
      if checkTarget then
        assertBelow ("B4_calc_solve_order", msScope, 60.0)
      else ()
    end

  (* ---- B5_ivm_refresh_vs_rebuild: 100k facts + 1% delta across 4 cuboids ---- *)

  fun runB5IvmRefreshVsRebuild (nFacts : int, nDelta : int, verbose : bool, checkTarget : bool) : unit =
    let
      val cD1 = RelCol.int "d1"
      val cD2 = RelCol.int "d2"
      val cD3 = RelCol.int "d3"
      val d1Tbl = Rel.fromColumns [RelCol.tabulate cD1 20 (fn i => i)]
      val d2Tbl = Rel.fromColumns [RelCol.tabulate cD2 25 (fn i => i)]
      val d3Tbl = Rel.fromColumns [RelCol.tabulate cD3 20 (fn i => i)]

      fun mkDim (nm, col, tbl) =
        let
          val h = CubeDim.buildBalanced {
            dimName = nm, hierName = nm, hasAll = true, allCaption = "All",
            levels = [{name = nm, keyCol = RelCol.any col, nameCol = NONE, orderByCol = NONE,
                       propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
            table = tbl
          }
        in
          CubeDim.makeDimension {name = nm, keyCol = RelCol.any col, hierarchies = [h], sourceTable = SOME tbl}
        end

      val dim1 = mkDim ("D1", cD1, d1Tbl)
      val dim2 = mkDim ("D2", cD2, d2Tbl)
      val dim3 = mkDim ("D3", cD3, d3Tbl)

      val fVal = RelCol.real "val"
      val baseFacts = Rel.fromColumns [
        RelCol.tabulate cD1 nFacts (fn i => i mod 20),
        RelCol.tabulate cD2 nFacts (fn i => (i * 3) mod 25),
        RelCol.tabulate cD3 nFacts (fn i => (i * 7) mod 20),
        RelCol.tabulate fVal nFacts (fn i => Real.fromInt ((i mod 50) + 1))
      ]
      val insFacts = Rel.fromColumns [
        RelCol.tabulate cD1 nDelta (fn i => i mod 20),
        RelCol.tabulate cD2 nDelta (fn i => (i * 3) mod 25),
        RelCol.tabulate cD3 nDelta (fn i => (i * 7) mod 20),
        RelCol.tabulate fVal nDelta (fn i => Real.fromInt ((i mod 20) + 5))
      ]
      val emptyDel = Rel.empty [RelCol.any cD1, RelCol.any cD2, RelCol.any cD3, RelCol.any fVal]

      val schema = CubeSchema.starCube {
        name = "Ivm4",
        factTable = "fact_ivm4",
        dims = [
          CubeSchema.dimUsage {roleName = "D1", dimName = "D1", factKeyCol = "d1", dimKeyCol = "d1"},
          CubeSchema.dimUsage {roleName = "D2", dimName = "D2", factKeyCol = "d2", dimKeyCol = "d2"},
          CubeSchema.dimUsage {roleName = "D3", dimName = "D3", factKeyCol = "d3", dimKeyCol = "d3"}
        ],
        measures = [
          CubeSchema.measure {name = "Val", sourceCol = "val", aggKind = CubeSchema.AggSum},
          CubeSchema.measure {name = "AvgVal", sourceCol = "val", aggKind = CubeSchema.AggAvg},
          CubeSchema.measure {name = "Cnt", sourceCol = "", aggKind = CubeSchema.AggCount}
        ]
      }
      val cuboidIds : CubeStore.cuboid_id list = [
        [("D1", 1), ("D2", 1), ("D3", 1)],
        [("D1", 1), ("D2", 1)],
        [("D1", 1)],
        []
      ]
      val c0 =
        Cube.materializeCuboids ("Ivm4", cuboidIds)
          (Cube.build {
            schema = schema,
            dimensions = [dim1, dim2, dim3],
            facts = [("Ivm4", Cube.FactRel baseFacts)]
          })

      val () = Runtime.collect ()
      val (cDelta, msDelta, stDelta) =
        measureWithStats (fn () =>
          Cube.applyDelta {measureGroup = "Ivm4", insertions = insFacts, deletions = emptyDel} c0)
      val () = Runtime.collect ()
      val (cRef, msRefresh, stRefresh) =
        measureWithStats (fn () => Cube.refresh cDelta)

      val qChk = "SELECT {[Measures].[Val], [Measures].[Cnt]} ON COLUMNS, {[D1].[D1].Members} ON ROWS FROM [Ivm4]"
      val csD = Cube.executeMdx cDelta qChk
      val csR = Cube.executeMdx cRef qChk
      val () =
        if cellApprox (CellSet.valueAt (csD, [0, 0]),
                       Option.valOf (CubeVal.toRealOpt (CellSet.valueAt (csR, [0, 0]))))
           andalso CubeVal.equal (CellSet.valueAt (csD, [1, 0]), CellSet.valueAt (csR, [1, 0]))
        then ()
        else raise Fail "B5_ivm_refresh_vs_rebuild: applyDelta != refresh"
      val speedup = msRefresh / msDelta
    in
      if verbose then
        (reportStatLine ("B5_refresh (4 cuboids, " ^ Int.toString nFacts ^ " facts)",
                         msRefresh, "-", stRefresh);
         reportStatLine ("B5_applyDelta (+" ^ Int.toString nDelta ^ " rows, " ^ fmtReal (1, speedup) ^ "x)",
                         msDelta, "<45.0ms", stDelta))
      else ();
      if checkTarget then
        (assertBelow ("B5_applyDelta", msDelta, 45.0);
         assertSpeedup ("B5_ivm_refresh_vs_rebuild", msRefresh, msDelta, 10.0))
      else ()
    end

  (* ---- B6_writeback_splash: UPDATE CUBE USE_WEIGHTED_ALLOCATION across 10,000 PrecRational leaves ---- *)

  fun runB6WritebackSplash (nLeaves : int, verbose : bool, checkTarget : bool) : unit =
    let
      val leaves = List.tabulate (nLeaves, fn i =>
        let
          val coord : CubeWriteback.leaf_coord = ("Val", [("D1", i + 1)])
          val baseV = CubeVal.VRational (rat ((i mod 20) + 1, 1))
          val wtV = SOME (CubeVal.VRational (rat ((i mod 7) + 1, 1)))
        in
          (coord, baseV, wtV)
        end)
      val currTotalQ =
        List.foldl (fn ((_, v, _), acc) =>
          case CubeVal.toRationalOpt v of
            SOME q => Rational.+ (acc, q)
          | NONE => acc) Rational.zero leaves
      val targetTotalQ = Rational.+ (currTotalQ, rat (100000, 3))
      val sc0 = CubeWriteback.empty "whatif"

      val () = Runtime.collect ()
      val (res, msWb, stWb) =
        measureWithStats (fn () =>
          CubeWriteback.allocate {
            allocMode = MdxAst.UseWeightedAllocation,
            precision = CubeSchema.PrecRational,
            currentTotal = CubeVal.VRational currTotalQ,
            targetValue = CubeVal.VRational targetTotalQ,
            leaves = leaves,
            maxLeaves = nLeaves + 100
          } sc0)
      val () =
        if #leavesUpdated res = nLeaves
           andalso CubeVal.equal (#allocatedSum res, #targetDelta res)
        then ()
        else raise Fail "B6_writeback_splash: exact conservation check failed"
    in
      if verbose then
        reportStatLine ("B6_writeback_splash (" ^ Int.toString nLeaves ^ " PrecRational leaves)",
                        msWb, "<80.0ms", stWb)
      else ();
      if checkTarget then
        assertBelow ("B6_writeback_splash", msWb, 80.0)
      else ()
    end

  (* ---- B7_sqlite_100k_holap: 100k SQLite star schema selective SELECT + DRILLTHROUGH MAXROWS 20 ---- *)

  fun cleanupDbFiles (dbPath : string) : unit =
    List.app (fn suf =>
      OS.FileSys.remove (dbPath ^ suf) handle OS.SysErr _ => ())
      ["", "-journal", "-wal", "-shm", "-subjournal"]

  fun withTmpDb (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val dbPath = base ^ "_cube_bench.db"
      val () = cleanupDbFiles dbPath
      val res = f dbPath handle ex => (cleanupDbFiles dbPath; raise ex)
      val () = cleanupDbFiles dbPath
    in
      res
    end

  fun runB7Sqlite100kHolap (nFacts : int, verbose : bool, checkTarget : bool) : unit =
    withTmpDb (fn dbPath =>
      let
        val nCats = if nFacts >= 10000 then 100 else 5
        val nRegs = if nFacts >= 10000 then 20 else 4
        val kPerCell = Int.max (20, nFacts div (nCats * nRegs))
        val opts : Sqlite.open_options = {
          vfs = NONE, readOnly = false, create = true, uri = false,
          cachePages = SOME 256, busyTimeoutMs = NONE
        }
        val db = Sqlite.openWith (dbPath, opts)
        fun run () =
          let
            val () = Sqlite.exec (db, "PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL;")
            val () = Sqlite.exec (db,
              "CREATE TABLE facts (cat_id INTEGER, reg_id INTEGER, id INTEGER, rev REAL, " ^
              "PRIMARY KEY (cat_id, reg_id, id)) WITHOUT ROWID;")

            val insSt = Sqlite.prepare (db, "INSERT INTO facts VALUES (?1, ?2, ?3, ?4)")
            val () =
              let
                fun seedCat c =
                  if c >= nCats then ()
                  else
                    (Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
                       let
                         fun loopR r =
                           if r >= nRegs then ()
                           else
                             let
                               fun loopK k =
                                 if k >= kPerCell then ()
                                 else
                                   let val id = (c * nRegs + r) * kPerCell + k
                                   in
                                     Sqlite.reset insSt;
                                     Sqlite.bindInt (insSt, 1, c);
                                     Sqlite.bindInt (insSt, 2, r);
                                     Sqlite.bindInt (insSt, 3, id);
                                     Sqlite.bindReal (insSt, 4, Real.fromInt ((id mod 200) + 10));
                                     ignore (Sqlite.step insSt);
                                     loopK (k + 1)
                                   end
                             in
                               loopK 0;
                               loopR (r + 1)
                             end
                       in
                         loopR 0
                       end);
                     seedCat (c + 1))
              in
                seedCat 0
              end
            val () = Sqlite.finalize insSt
            val () = Sqlite.exec (db, "ANALYZE;")

            val cReg = RelCol.int "reg_id"
            val cRegGrp = RelCol.string "reg_grp"
            val cRegName = RelCol.string "reg_name"
            val regTbl = Rel.fromColumns [
              RelCol.tabulate cReg nRegs (fn i => i),
              RelCol.tabulate cRegGrp nRegs (fn i => "Grp_" ^ Int.toString (i div 4)),
              RelCol.tabulate cRegName nRegs (fn i => "Reg_" ^ Int.toString i)
            ]
            val hReg = CubeDim.buildBalanced {
              dimName = "Region", hierName = "Region", hasAll = true, allCaption = "All",
              levels = [
                {name = "Group", keyCol = RelCol.any cRegGrp, nameCol = NONE, orderByCol = NONE,
                 propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
                {name = "City", keyCol = RelCol.any cReg, nameCol = SOME (RelCol.any cRegName), orderByCol = NONE,
                 propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
              ],
              table = regTbl
            }
            val regDim = CubeDim.makeDimension {
              name = "Region", keyCol = RelCol.any cReg, hierarchies = [hReg], sourceTable = SOME regTbl
            }

            val cCat = RelCol.int "cat_id"
            val cCatName = RelCol.string "cat_name"
            val catTbl = Rel.fromColumns [
              RelCol.tabulate cCat nCats (fn i => i),
              RelCol.tabulate cCatName nCats (fn i => "Cat_" ^ Int.toString i)
            ]
            val hCat = CubeDim.buildBalanced {
              dimName = "Cat", hierName = "Cat", hasAll = true, allCaption = "All",
              levels = [{name = "Category", keyCol = RelCol.any cCat, nameCol = SOME (RelCol.any cCatName),
                         orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
              table = catTbl
            }
            val catDim = CubeDim.makeDimension {
              name = "Cat", keyCol = RelCol.any cCat, hierarchies = [hCat], sourceTable = SOME catTbl
            }

            val schema = CubeSchema.starCube {
              name = "SqlStar",
              factTable = "facts",
              dims = [
                CubeSchema.dimUsage {roleName = "Region", dimName = "Region", factKeyCol = "reg_id", dimKeyCol = "reg_id"},
                CubeSchema.dimUsage {roleName = "Cat", dimName = "Cat", factKeyCol = "cat_id", dimKeyCol = "cat_id"}
              ],
              measures = [
                CubeSchema.measure {name = "Rev", sourceCol = "rev", aggKind = CubeSchema.AggSum},
                CubeSchema.measure {name = "Cnt", sourceCol = "", aggKind = CubeSchema.AggCount}
              ]
            }
            val cId = RelCol.int "id"
            val cRev = RelCol.real "rev"
            val sqlCube = Cube.build {
              schema = schema,
              dimensions = [regDim, catDim],
              facts = [("SqlStar", Cube.FactSqlite {
                db = db,
                table = "facts",
                cols = [RelCol.any cId, RelCol.any cReg, RelCol.any cCat, RelCol.any cRev]
              })]
            }

            val qSel =
              "SELECT {[Measures].[Rev], [Measures].[Cnt]} ON COLUMNS, "
              ^ "{[Region].[Region].[Group].[Grp_0].Children} ON ROWS "
              ^ "FROM [SqlStar] WHERE ([Cat].[Cat].[Category].[Cat_0])"
            val qDrill =
              "DRILLTHROUGH MAXROWS 20 SELECT {[Measures].[Rev]} ON COLUMNS "
              ^ "FROM [SqlStar] WHERE ([Region].[Region].[City].[Reg_0], [Cat].[Cat].[Category].[Cat_0])"

            val () = Runtime.collect ()
            val ((cs, dt), msSql, stSql) =
              measureWithStats (fn () =>
                let
                  val cs = Cube.executeMdx sqlCube qSel
                  val dt = Cube.drillthroughMdx sqlCube qDrill
                in
                  (cs, dt)
                end)
            val () = Runtime.collect ()
            val liveAfterBytes = #live (Runtime.stats ())
            val liveAfterMiB = Real.fromInt liveAfterBytes / 1048576.0
            val rowsPulled = #sqliteRowsFetched (CellSet.stats cs)
            val dtRows = Rel.nrows dt
            val () =
              if rowsPulled > 0 andalso rowsPulled < 100 andalso dtRows = 20 then ()
              else raise Fail ("B7_sqlite_100k_holap: rowsPulled=" ^ Int.toString rowsPulled ^
                               " dtRows=" ^ Int.toString dtRows)
            val () =
              if liveAfterMiB < 5.0 then ()
              else raise Fail ("B7_sqlite_100k_holap: live heap " ^ fmtReal (2, liveAfterMiB) ^
                               " MiB >= 5.0 MiB")
          in
            if verbose then
              reportStatLine ("B7_sqlite_100k_holap (pulled=" ^ Int.toString rowsPulled ^
                              ", live=" ^ fmtReal (2, liveAfterMiB) ^ "MiB)",
                              msSql, "<150.0ms", stSql)
            else ();
            if checkTarget then
              assertBelow ("B7_sqlite_100k_holap", msSql, 150.0)
            else ()
          end
      in
        let val r = run ()
        in Sqlite.close db; r end
        handle ex => ((Sqlite.close db handle _ => ()); raise ex)
      end)

  (* ---- B8_core_compile_isolation: demand-loaded core skips lib/xml, CubeSchemaCodec, CubeXmla, CubeFmt, CubeRepl ---- *)

  fun readAllText (path : string) : string =
    let
      val ins = TextIO.openIn path
      val txt = TextIO.inputAll ins
    in
      TextIO.closeIn ins;
      txt
    end

  fun runB8CoreCompileIsolation (verbose : bool) : unit =
    let
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val smlPath = base ^ "_cube_b8.sml"
      val outPath = base ^ "_cube_b8.deps"
      fun cleanup () = (
        OS.FileSys.remove smlPath handle OS.SysErr _ => ();
        OS.FileSys.remove outPath handle OS.SysErr _ => ()
      )
      val snippet =
        "val _ = (Cube.defaultOptions, CubeQuery.fromCube \"S\", CellSet.cellCount)\n"
      val () =
        let val os = TextIO.openOut smlPath
        in TextIO.output (os, snippet); TextIO.closeOut os end
      val cmd =
        "bin/rune --library collections --library unicode --library pretty --library digest "
        ^ "--library json --library xml --library calendar --library math/float --library math/stats --library rational "
        ^ "--library sqlite --library csv --library relation --library cube "
        ^ "--basis-deps " ^ smlPath ^ " > " ^ outPath ^ " 2>&1"
      val (rc, msIso, stIso) =
        measureWithStats (fn () => OS.Process.system cmd)
      val depsText = readAllText outPath handle ex => (cleanup (); raise ex)
      val () = cleanup ()
      val okExit = OS.Process.isSuccess rc
      val hasCore = String.isSubstring "cube.sml" depsText
      val forbidden = [
        "lib/xml/",
        "lib/csv/",
        "cube_schema_codec",
        "cube_xmla",
        "cube_fmt",
        "cube_repl"
      ]
      val leaks = List.filter (fn f => String.isSubstring f depsText) forbidden
      val () =
        if okExit andalso hasCore andalso List.null leaks then ()
        else
          raise Fail ("B8_core_compile_isolation failed: exit=" ^ Bool.toString okExit ^
                      " hasCore=" ^ Bool.toString hasCore ^
                      " leaks=[" ^ String.concatWith "," leaks ^ "]")
    in
      if verbose then
        reportStatLine ("B8_core_compile_isolation (0 leaked modules)", msIso, "-", stIso)
      else ()
    end

  fun runBench () : unit =
    let
      val () = benchFailuresRef := []
      val sStart = Runtime.stats ()
      val tStart = Time.now ()
      val () = (
        print "lib/cube deterministic -O2 benchmarks:\n";
        runB1HolapVsRolap (100000, 20, true, true);
        runB2MolapDenseVsSparse (250, 200, 50000, 10000, true, true);
        runB3ParentChildPnl (500, 50000, true, true);
        runB4CalcSolveOrder (100, true, true);
        runB5IvmRefreshVsRebuild (100000, 1000, true, true);
        runB6WritebackSplash (10000, true, true);
        runB7Sqlite100kHolap (100000, true, true);
        runB8CoreCompileIsolation true
      )
      val tEnd = Time.now ()
      val sEnd = Runtime.stats ()
      val totalMs = elapsedMicros (tStart, tEnd) / 1000.0
      val totalInstrs = #instructions sEnd - #instructions sStart
      val totalBytes = #bytes sEnd - #bytes sStart
      val totalObjs = #objects sEnd - #objects sStart
    in
      case List.rev (!benchFailuresRef) of
        [] =>
          print ("PASS cube-bench: total=" ^ fmtReal (2, totalMs) ^ " ms, " ^
                 Int.toString totalInstrs ^ " instructions, " ^
                 Int.toString totalBytes ^ " bytes (" ^
                 fmtReal (2, Real.fromInt totalBytes / 1048576.0) ^ " MiB), " ^
                 Int.toString totalObjs ^ " objects, " ^
                 Int.toString (#collections sEnd - #collections sStart) ^ " collections\n")
      | fails =>
          raise Fail ("cube-bench target(s) missed:\n  " ^ String.concatWith "\n  " fails)
    end

  val smokeTests =
    Test.describe "cube/bench-smoke"
      [Test.it "B1-holap-vs-rolap-smoke" (fn () => (runB1HolapVsRolap (400, 5, false, false); check ("ok", true))),
       Test.it "B2-molap-dense-vs-sparse-smoke" (fn () => (runB2MolapDenseVsSparse (20, 20, 200, 100, false, false); check ("ok", true))),
       Test.it "B3-parent-child-pnl-smoke" (fn () => (runB3ParentChildPnl (30, 300, false, false); check ("ok", true))),
       Test.it "B4-calc-solve-order-smoke" (fn () => (runB4CalcSolveOrder (20, false, false); check ("ok", true))),
       Test.it "B5-ivm-refresh-vs-rebuild-smoke" (fn () => (runB5IvmRefreshVsRebuild (500, 50, false, false); check ("ok", true))),
       Test.it "B6-writeback-splash-smoke" (fn () => (runB6WritebackSplash (200, false, false); check ("ok", true))),
       Test.it "B7-sqlite-100k-holap-smoke" (fn () => (runB7Sqlite100kHolap (500, false, false); check ("ok", true))),
       Test.it "B8-core-compile-isolation" (fn () => (runB8CoreCompileIsolation false; check ("ok", true)))]
end

structure CubeBenchMain = Main (struct val name = "cube/bench" val tests = CubeBench.smokeTests end)

val () =
  if List.exists (fn a => a = "--bench") (CommandLine.arguments ()) then
    CubeBench.runBench ()
  else
    CubeBenchMain.main ()
