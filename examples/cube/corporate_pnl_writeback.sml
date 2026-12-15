(* Standalone Rune-only example: Corporate P&L + Balance Sheet, Parent-Child
   Chart of Accounts, Exact PrecRational Monetary Measures, AggByAccount
   Semi-Additive Balances, Pass-Based SCOPE/FREEZE/SOLVE_ORDER Formulas,
   Role-Based VisualTotals Security, and Immutable UPDATE CUBE Writeback.
   Supports optional -h/--help. *)
structure CorporatePnlWritebackExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("corporate_pnl_writeback failed: " ^ msg)

  fun rat (n : int, d : int) : Rational.t =
    Rational.make (IntInf.fromInt n, IntInf.fromInt d)

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun vecToList v = Vector.foldr (op ::) [] v

  fun ratEq (v : CubeVal.cell_val, expected : Rational.t) : bool =
    CubeVal.equal (v, CubeVal.VRational expected)

  datatype cli_mode = Help | Run

  fun parseArgs (args : string list) : cli_mode =
    case args of
      [] => Run
    | ["-h"] => Help
    | ["--help"] => Help
    | arg :: _ => raise Fail ("unknown argument: " ^ arg ^ " (use --help)")

  fun runExample () : unit =
    let
      (* 1. Time Dimension (2026-Q1: Jan, Feb, Mar) via lib/calendar *)
      val (timeDim, _) = CubeDim.buildTimeDimension {
        dimName = "Time",
        hierName = "Calendar",
        system = CalendarSystem.Gregorian,
        grains = [CalendarSystem.GrainYear, CalendarSystem.GrainQuarter,
                  CalendarSystem.GrainMonth, CalendarSystem.GrainDay],
        range = DateRange.closed (ymd (2026, 1, 1), ymd (2026, 3, 31)),
        locale = NONE,
        hasAll = true
      }

      (* 2. Parent-Child Chart of Accounts with unary operators (+, -, ~) & account_type *)
      val cAcctId = RelCol.string "acct_id"
      val cParentId = RelCol.string "parent_id"
      val cAcctName = RelCol.string "acct_name"
      val cUnaryOp = RelCol.string "unary_op"
      val cAcctType = RelCol.string "account_type"

      (* Chart of Accounts:
           NetIncome (+) [Income]
             GrossProfit (+) [Income]
               Revenue (+) [Income]
               COGS (-) [Expense]
             OpEx (-) [Expense]
               RnD (+) [Expense]
               SGA (+) [Expense]
             MemoHeadcount (~) [Statistical]  -- excluded from NetIncome!
           BalanceSheet (+) [Balance]
             TotalAssets (+) [Asset]
               Cash (+) [Asset]
               AR (+) [Asset]
             TotalLiab (-) [Liability]
               AP (+) [Liability]
               Debt (+) [Liability]
      *)
      val acctRel =
        Rel.fromColumns [
          RelCol.fromOptList cAcctId [
            SOME "NetIncome", SOME "GrossProfit", SOME "Revenue", SOME "COGS",
            SOME "OpEx", SOME "RnD", SOME "SGA", SOME "MemoHeadcount",
            SOME "BalanceSheet", SOME "TotalAssets", SOME "Cash", SOME "AR",
            SOME "TotalLiab", SOME "AP", SOME "Debt"
          ],
          RelCol.fromOptList cParentId [
            NONE, SOME "NetIncome", SOME "GrossProfit", SOME "GrossProfit",
            SOME "NetIncome", SOME "OpEx", SOME "OpEx", SOME "NetIncome",
            NONE, SOME "BalanceSheet", SOME "TotalAssets", SOME "TotalAssets",
            SOME "BalanceSheet", SOME "TotalLiab", SOME "TotalLiab"
          ],
          RelCol.fromOptList cAcctName [
            SOME "Net Income", SOME "Gross Profit", SOME "Revenue", SOME "COGS",
            SOME "Operating Exp", SOME "R&D", SOME "SG&A", SOME "Memo Headcount",
            SOME "Net Assets", SOME "Total Assets", SOME "Cash", SOME "Accounts Receivable",
            SOME "Total Liabilities", SOME "Accounts Payable", SOME "Long-Term Debt"
          ],
          RelCol.fromOptList cUnaryOp [
            SOME "+", SOME "+", SOME "+", SOME "-",
            SOME "-", SOME "+", SOME "+", SOME "~",
            SOME "+", SOME "+", SOME "+", SOME "+",
            SOME "-", SOME "+", SOME "+"
          ],
          RelCol.fromOptList cAcctType [
            SOME "Income", SOME "Income", SOME "Income", SOME "Expense",
            SOME "Expense", SOME "Expense", SOME "Expense", SOME "Statistical",
            SOME "Balance", SOME "Asset", SOME "Asset", SOME "Asset",
            SOME "Liability", SOME "Liability", SOME "Liability"
          ]
        ]

      val acctHier = CubeDim.buildParentChild {
        dimName = "Account",
        hierName = "Account",
        hasAll = false,
        allCaption = "All",
        keyCol = RelCol.any cAcctId,
        parentCol = RelCol.any cParentId,
        nameCol = SOME (RelCol.any cAcctName),
        unaryOpCol = SOME cUnaryOp,
        weightCol = NONE,
        propCols = [RelCol.any cAcctType],
        maxDepth = 8,
        table = acctRel
      }
      val acctDim = CubeDim.makeDimension {
        name = "Account",
        keyCol = RelCol.any cAcctId,
        hierarchies = [acctHier],
        sourceTable = SOME acctRel
      }

      (* 3. Ragged Department Hierarchy (HQ skips sub-department level!) *)
      val cDeptKey = RelCol.string "dept_key"
      val cDivision = RelCol.string "division"
      val cTeam = RelCol.string "team"
      val deptRel =
        Rel.fromColumns [
          RelCol.fromList cDeptKey     ["ENG_PLAT", "ENG_AI", "SLS_ENT", "SLS_SMB", "CORP_HQ"],
          RelCol.fromOptList cDivision [SOME "Engineering", SOME "Engineering", SOME "Sales", SOME "Sales", NONE],
          RelCol.fromList cTeam        ["Platform", "AI", "Enterprise", "SMB", "HQ"]
        ]
      val deptHier = CubeDim.buildRagged {
        dimName = "Dept",
        hierName = "Dept",
        hasAll = true,
        allCaption = "All",
        levels = [
          {name = "Division", keyCol = RelCol.any cDivision, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = true},
          {name = "Team", keyCol = RelCol.any cDeptKey, nameCol = SOME (RelCol.any cTeam), orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = true}
        ],
        table = deptRel
      }
      val deptDim = CubeDim.makeDimension {
        name = "Dept",
        keyCol = RelCol.any cDeptKey,
        hierarchies = [deptHier],
        sourceTable = SOME deptRel
      }

      (* Verify ragged skip-level HQ has parent = All (id 0), skipping Division *)
      val hqM = Option.valOf (CubeDim.memberByUniqueName (deptHier, "[Dept].[Dept].[HQ]"))
      val () = need (#isLeaf hqM andalso #parent hqM = SOME 0,
                     "expected ragged HQ division to be a direct leaf under All")

      (* 4. Exact PrecRational Fact Rows for Jan, Feb, Mar 2026 *)
      val fDate = RelCol.date "date"
      val fAcct = RelCol.string "acct_id"
      val fDept = RelCol.string "dept_key"
      val fAmount = RelCol.rational "amount"
      val fBudget = RelCol.rational "budget"
      val fWeight = RelCol.rational "weight"

      val dJan = ymd (2026, 1, 31)
      val dFeb = ymd (2026, 2, 28)
      val dMar = ymd (2026, 3, 31)

      val rawFacts = [
        (* January P&L: Revenue = 30000+15000+25000+10000+2000 = 82000, COGS = 22000 -> GP = 60000 *)
        (dJan, "Revenue",       "ENG_PLAT", rat (30000, 1), rat (28000, 1), rat (3, 1)),
        (dJan, "Revenue",       "ENG_AI",   rat (15000, 1), rat (14000, 1), rat (2, 1)),
        (dJan, "Revenue",       "SLS_ENT",  rat (25000, 1), rat (24000, 1), rat (2, 1)),
        (dJan, "Revenue",       "SLS_SMB",  rat (10000, 1), rat (9000, 1),  rat (1, 1)),
        (dJan, "Revenue",       "CORP_HQ",  rat (2000, 1),  rat (2000, 1),  rat (1, 1)),
        (dJan, "COGS",          "ENG_PLAT", rat (12000, 1), rat (11000, 1), rat (2, 1)),
        (dJan, "COGS",          "SLS_ENT",  rat (10000, 1), rat (9500, 1),  rat (1, 1)),
        (dJan, "RnD",           "ENG_AI",   rat (18000, 1), rat (17000, 1), rat (2, 1)),
        (dJan, "SGA",           "CORP_HQ",  rat (12000, 1), rat (11500, 1), rat (1, 1)),
        (dJan, "MemoHeadcount", "ENG_PLAT", rat (120, 1),   rat (120, 1),   rat (1, 1)),

        (* February P&L: Revenue = 90000, COGS = 25000 -> GP = 65000; RnD=19000, SGA=11000 -> Net=35000 *)
        (dFeb, "Revenue",       "ENG_PLAT", rat (35000, 1), rat (32000, 1), rat (3, 1)),
        (dFeb, "Revenue",       "ENG_AI",   rat (17000, 1), rat (16000, 1), rat (2, 1)),
        (dFeb, "Revenue",       "SLS_ENT",  rat (27000, 1), rat (26000, 1), rat (2, 1)),
        (dFeb, "Revenue",       "SLS_SMB",  rat (11000, 1), rat (10000, 1), rat (1, 1)),
        (dFeb, "COGS",          "ENG_PLAT", rat (14000, 1), rat (13000, 1), rat (2, 1)),
        (dFeb, "COGS",          "SLS_ENT",  rat (11000, 1), rat (10500, 1), rat (1, 1)),
        (dFeb, "RnD",           "ENG_AI",   rat (19000, 1), rat (18000, 1), rat (2, 1)),
        (dFeb, "SGA",           "CORP_HQ",  rat (11000, 1), rat (11000, 1), rat (1, 1)),

        (* March P&L: Revenue = 98000, COGS = 28000 -> GP = 70000; RnD=20000, SGA=10000 -> Net=40000 *)
        (dMar, "Revenue",       "ENG_PLAT", rat (38000, 1), rat (35000, 1), rat (3, 1)),
        (dMar, "Revenue",       "ENG_AI",   rat (19000, 1), rat (18000, 1), rat (2, 1)),
        (dMar, "Revenue",       "SLS_ENT",  rat (29000, 1), rat (28000, 1), rat (2, 1)),
        (dMar, "Revenue",       "SLS_SMB",  rat (12000, 1), rat (11000, 1), rat (1, 1)),
        (dMar, "COGS",          "ENG_PLAT", rat (15000, 1), rat (14000, 1), rat (2, 1)),
        (dMar, "COGS",          "SLS_ENT",  rat (13000, 1), rat (12000, 1), rat (1, 1)),
        (dMar, "RnD",           "ENG_AI",   rat (20000, 1), rat (19000, 1), rat (2, 1)),
        (dMar, "SGA",           "CORP_HQ",  rat (10000, 1), rat (10000, 1), rat (1, 1)),

        (* Balance Sheet point-in-time ending balances across Jan, Feb, Mar (LastNonEmpty over Time!) *)
        (dJan, "Cash", "CORP_HQ", rat (50000, 1),  rat (48000, 1),  rat (1, 1)),
        (dJan, "AR",   "SLS_ENT", rat (30000, 1),  rat (29000, 1),  rat (1, 1)),
        (dJan, "AP",   "CORP_HQ", rat (18000, 1),  rat (18000, 1),  rat (1, 1)),
        (dJan, "Debt", "CORP_HQ", rat (40000, 1),  rat (40000, 1),  rat (1, 1)),

        (dFeb, "Cash", "CORP_HQ", rat (65000, 1),  rat (60000, 1),  rat (1, 1)),
        (dFeb, "AR",   "SLS_ENT", rat (35000, 1),  rat (32000, 1),  rat (1, 1)),
        (dFeb, "AP",   "CORP_HQ", rat (20000, 1),  rat (19000, 1),  rat (1, 1)),
        (dFeb, "Debt", "CORP_HQ", rat (38000, 1),  rat (38000, 1),  rat (1, 1)),

        (dMar, "Cash", "CORP_HQ", rat (82500, 1),  rat (75000, 1),  rat (1, 1)),
        (dMar, "AR",   "SLS_ENT", rat (41500, 1),  rat (38000, 1),  rat (1, 1)),
        (dMar, "AP",   "CORP_HQ", rat (21000, 1),  rat (20000, 1),  rat (1, 1)),
        (dMar, "Debt", "CORP_HQ", rat (35000, 1),  rat (35000, 1),  rat (1, 1))
      ]

      val factRel =
        Rel.fromColumns [
          RelCol.fromList fDate (List.map #1 rawFacts),
          RelCol.fromList fAcct (List.map #2 rawFacts),
          RelCol.fromList fDept (List.map #3 rawFacts),
          RelCol.fromList fAmount (List.map #4 rawFacts),
          RelCol.fromList fBudget (List.map #5 rawFacts),
          RelCol.fromList fWeight (List.map #6 rawFacts)
        ]

      fun acctPolicy at =
        case at of
          CubeSchema.AcctAsset => CubeSchema.AggLastNonEmpty
        | CubeSchema.AcctLiability => CubeSchema.AggLastNonEmpty
        | CubeSchema.AcctEquity => CubeSchema.AggLastNonEmpty
        | CubeSchema.AcctBalance => CubeSchema.AggLastNonEmpty
        | CubeSchema.AcctStatistical => CubeSchema.AggAvgOfChildren
        | _ => CubeSchema.AggSum

      val mAmount : CubeSchema.measure_def = {
        name = "Amount",
        sourceCol = "amount",
        aggKind = CubeSchema.AggByAccount acctPolicy,
        precision = CubeSchema.PrecRational,
        formatString = SOME "$#,##0.00;($#,##0.00);\"-\"",
        visible = true,
        timeDim = SOME "Time",
        accountDim = SOME "Account",
        nonEmptyBehavior = [],
        description = "Exact rational actuals with AggByAccount time semantics"
      }
      val mBudget =
        CubeSchema.withFormat ("$#,##0.00;($#,##0.00);\"-\"",
          CubeSchema.rationalMeasure {name = "Budget", sourceCol = "budget", aggKind = CubeSchema.AggSum})
      val mWeight =
        CubeSchema.rationalMeasure {name = "Weight", sourceCol = "weight", aggKind = CubeSchema.AggSum}

      val schema : CubeSchema.cube_def = {
        name = "CorpFinance",
        description = "Corporate P&L + Balance Sheet",
        measureGroups = [{
          name = "FinMG",
          factTable = "fact_gl",
          dimUsages = [
            CubeSchema.dimUsage {roleName = "Time", dimName = "Time", factKeyCol = "date", dimKeyCol = "date"},
            CubeSchema.dimUsage {roleName = "Account", dimName = "Account", factKeyCol = "acct_id", dimKeyCol = "acct_id"},
            CubeSchema.dimUsage {roleName = "Dept", dimName = "Dept", factKeyCol = "dept_key", dimKeyCol = "dept_key"}
          ],
          measures = [mAmount, mBudget, mWeight],
          ignoreUnrelatedDims = false
        }],
        calcMembers = [
          {uniqueName = "[Measures].[Variance]",
           formulaMdx = "[Measures].[Amount] - [Measures].[Budget]",
           solveOrder = 5, formatString = SOME "$#,##0.00;($#,##0.00);\"-\"", visible = true},
          {uniqueName = "[Measures].[GrossMarginPct]",
           formulaMdx = "([Account].[Account].&[GrossProfit], [Measures].[Amount]) / ([Account].[Account].&[Revenue], [Measures].[Amount])",
           solveOrder = 10, formatString = SOME "0.0%", visible = true}
        ],
        namedSets = [],
        mdxScript = NONE,
        perspectives = [],
        defaultMeasure = SOME "Amount",
        defaultDialect = CubeSchema.DialectSsas
      }

      val baseCube =
        Cube.build {
          schema = schema,
          dimensions = [timeDim, acctDim, deptDim],
          facts = [("FinMG", Cube.FactRel factRel)]
        }

      (* 5. Verify Exact P&L Rollup & Semi-Additive Balance Sheet over 2026-Q1 *)
      val qPnl =
        "SELECT {[Time].[Calendar].[2026-01], [Time].[Calendar].[2026-02], [Time].[Calendar].[2026-03], [Time].[Calendar].[2026-Q1]} ON COLUMNS, "
        ^ "{[Account].[Account].&[Revenue], [Account].[Account].&[COGS], [Account].[Account].&[GrossProfit], "
        ^ " [Account].[Account].&[OpEx], [Account].[Account].&[NetIncome], [Account].[Account].&[MemoHeadcount]} ON ROWS "
        ^ "FROM [CorpFinance] WHERE ([Measures].[Amount])"
      val csPnl = Cube.executeMdx baseCube qPnl

      (* Q1 Revenue = 82000 + 90000 + 98000 = 270000
         Q1 COGS    = 22000 + 25000 + 28000 = 75000
         Q1 GP      = 270000 - 75000 = 195000
         Q1 OpEx    = (18000+12000) + (19000+11000) + (20000+10000) = 90000
         Q1 NetInc  = 195000 - 90000 = 105000 (MemoHeadcount 120 excluded via ~) *)
      val () = need (ratEq (CellSet.valueAt (csPnl, [3, 0]), rat (270000, 1))
                     andalso ratEq (CellSet.valueAt (csPnl, [3, 1]), rat (75000, 1))
                     andalso ratEq (CellSet.valueAt (csPnl, [3, 2]), rat (195000, 1))
                     andalso ratEq (CellSet.valueAt (csPnl, [3, 3]), rat (90000, 1))
                     andalso ratEq (CellSet.valueAt (csPnl, [3, 4]), rat (105000, 1)),
                     "exact PrecRational P&L unary rollup mismatch")

      val qBal =
        "SELECT {[Time].[Calendar].[2026-01], [Time].[Calendar].[2026-02], [Time].[Calendar].[2026-03], [Time].[Calendar].[2026-Q1]} ON COLUMNS, "
        ^ "{[Account].[Account].&[Cash], [Account].[Account].&[AR], [Account].[Account].&[TotalAssets], "
        ^ " [Account].[Account].&[AP], [Account].[Account].&[Debt], [Account].[Account].&[TotalLiab], "
        ^ " [Account].[Account].&[BalanceSheet]} ON ROWS "
        ^ "FROM [CorpFinance] WHERE ([Measures].[Amount])"
      val csBal = Cube.executeMdx baseCube qBal

      (* Semi-additive AggByAccount: Q1 TotalAssets = Mar ending (82500 + 41500 = 124000),
         Q1 TotalLiab = Mar ending (21000 + 35000 = 56000),
         Net Assets (BalanceSheet) = 124000 - 56000 = 68000 *)
      val () = need (ratEq (CellSet.valueAt (csBal, [3, 2]), rat (124000, 1))
                     andalso ratEq (CellSet.valueAt (csBal, [3, 5]), rat (56000, 1))
                     andalso ratEq (CellSet.valueAt (csBal, [3, 6]), rat (68000, 1)),
                     "semi-additive Balance Sheet LastNonEmpty mismatch")

      (* 6. Pass-Based SCOPE / FREEZE / SOLVE_ORDER Margin Formulas *)
      val pnlScript =
        "CALCULATE;\n"
        ^ "SCOPE (([Dept].[Dept].[Engineering], [Measures].[Budget]));\n"
        ^ "  THIS = THIS * 11 / 10;\n"
        ^ "  SCOPE ([Time].[Calendar].[2026-02]);\n"
        ^ "    THIS = THIS + 500;\n"
        ^ "  END SCOPE;\n"
        ^ "END SCOPE;\n"
        ^ "FREEZE (([Dept].[Dept].[Engineering], [Time].[Calendar].[2026-01], [Account].[Account].&[Revenue], [Measures].[Budget]));"
      val scriptedCube = Cube.withScript pnlScript baseCube

      val qScript =
        "WITH MEMBER [Measures].[RevMarginFactor] AS [Measures].[GrossMarginPct] * 100, SOLVE_ORDER = 20, FORMAT_STRING = \"0.00\" "
        ^ "SELECT {[Measures].[Budget], [Measures].[GrossMarginPct], [Measures].[RevMarginFactor]} ON COLUMNS, "
        ^ "{[Time].[Calendar].[2026-01], [Time].[Calendar].[2026-02]} ON ROWS "
        ^ "FROM [CorpFinance] WHERE ([Dept].[Dept].[Engineering], [Account].[Account].&[Revenue])"
      val csScript = Cube.executeMdx scriptedCube qScript

      (* Engineering Jan Revenue Budget = 28000 + 14000 = 42000 -> *1.1 = 46200 -> FROZEN!
         Engineering Feb Revenue Budget = 32000 + 16000 = 48000 -> *1.1 = 52800 -> +500 = 53300! *)
      val () = need (ratEq (CellSet.valueAt (csScript, [0, 0]), rat (46200, 1))
                     andalso ratEq (CellSet.valueAt (csScript, [0, 1]), rat (53300, 1)),
                     "SCOPE / FREEZE pass-based evaluation mismatch")

      (* 7. Role-Based VisualTotals Department Security *)
      val engDirectorRole : CubeSecurity.role = {
        name = "EngDirector",
        allowedCubes = SOME ["CorpFinance"],
        allowedMeasures = NONE,
        deniedMeasures = [],
        hierarchyGrants = [{
          dimName = "Dept",
          hierName = "Dept",
          allowedMembers = SOME ["[Dept].[Dept].[Engineering]"],
          deniedMembers = [],
          visualTotals = true,
          defaultMember = NONE
        }],
        cellGrant = {readExpr = NONE, writeExpr = NONE},
        drillthroughAllowed = true,
        writebackAllowed = false
      }
      val engCube = Cube.withRole (SOME engDirectorRole) baseCube
      val qSec =
        "SELECT {[Measures].[Amount]} ON COLUMNS, "
        ^ "{[Dept].[Dept].[All], [Dept].[Dept].[Engineering]} ON ROWS "
        ^ "FROM [CorpFinance] WHERE ([Account].[Account].&[Revenue], [Time].[Calendar].[2026-Q1])"
      val csUnrestricted = Cube.executeMdx baseCube qSec
      val csEngSecure = Cube.executeMdx engCube qSec

      (* Unrestricted All = 270000, Eng = 30+15 + 35+17 + 38+19 = 154000.
         Under VisualTotals=true for EngDirector, All = 154000! *)
      val () = need (ratEq (CellSet.valueAt (csUnrestricted, [0, 0]), rat (270000, 1))
                     andalso ratEq (CellSet.valueAt (csUnrestricted, [0, 1]), rat (154000, 1))
                     andalso ratEq (CellSet.valueAt (csEngSecure, [0, 0]), rat (154000, 1))
                     andalso ratEq (CellSet.valueAt (csEngSecure, [0, 1]), rat (154000, 1)),
                     "VisualTotals security total mismatch")

      (* 8. Immutable UPDATE CUBE USE_WEIGHTED_ALLOCATION What-If Scenario & Diff *)
      (* Jan Revenue Budget = 28000+14000+24000+9000+2000 = 77000.
         Weights across the 5 departments: 3 + 2 + 2 + 1 + 1 = 9.
         Raise Jan Revenue Budget to 100000 (+23000) -> 100000/9 per unit weight (non-terminating decimal!). *)
      val (sc1Cube, allocRes1) =
        Cube.updateCubeMdx baseCube
          "UPDATE CUBE [CorpFinance] SET ([Measures].[Budget], [Time].[Calendar].[2026-01], [Account].[Account].&[Revenue]) = 100000 USE_WEIGHTED_ALLOCATION BY [Measures].[Weight]"
      val sc1 = Option.valOf (Cube.activeScenario sc1Cube)
      val scFork = CubeWriteback.fork ("Upside_Case", sc1)
      val forkCube = Cube.withScenario (SOME scFork) baseCube
      val (sc2Cube, allocRes2) =
        Cube.updateCubeMdx forkCube
          "UPDATE CUBE [CorpFinance] SET ([Measures].[Budget], [Time].[Calendar].[2026-01], [Account].[Account].&[COGS]) = 19000 USE_EQUAL_ALLOCATION"
      val sc2 = Option.valOf (Cube.activeScenario sc2Cube)

      (* Verify zero penny drift in exact Rational.t and immutability of baseCube *)
      val () = need (CubeVal.equal (#allocatedSum allocRes1, #targetDelta allocRes1)
                     andalso ratEq (#targetDelta allocRes1, rat (23000, 1))
                     andalso CubeVal.equal (#allocatedSum allocRes2, #targetDelta allocRes2),
                     "exact Rational.t writeback conservation failed")

      val baseRevBudgetJan =
        CellSet.valueAt (
          Cube.executeMdx baseCube
            "SELECT {[Measures].[Budget]} ON COLUMNS FROM [CorpFinance] WHERE ([Time].[Calendar].[2026-01], [Account].[Account].&[Revenue])",
          [0])
      val sc1RevBudgetJan =
        CellSet.valueAt (
          Cube.executeMdx sc1Cube
            "SELECT {[Measures].[Budget]} ON COLUMNS FROM [CorpFinance] WHERE ([Time].[Calendar].[2026-01], [Account].[Account].&[Revenue])",
          [0])
      val sc1PlatBudgetJan =
        CellSet.valueAt (
          Cube.executeMdx sc1Cube
            "SELECT {[Measures].[Budget]} ON COLUMNS FROM [CorpFinance] WHERE ([Time].[Calendar].[2026-01], [Account].[Account].&[Revenue], [Dept].[Dept].[Engineering].[Platform])",
          [0])
      (* Platform weight is 3/9 = 1/3 -> exact 100000/3! *)
      val () = need (ratEq (baseRevBudgetJan, rat (77000, 1))
                     andalso ratEq (sc1RevBudgetJan, rat (100000, 1))
                     andalso ratEq (sc1PlatBudgetJan, rat (100000, 3)),
                     "writeback scenario immutability or exact 100000/3 weighted allocation mismatch")

      val diffRel = CubeWriteback.diff (sc1, sc2)
      val () = need (Rel.nrows diffRel = #leavesUpdated allocRes2 andalso Rel.nrows diffRel > 0,
                     "scenario diff should list only leaves modified between sc1 and sc2")

      val qScenarioCompare =
        "SELECT {[Measures].[Amount], [Measures].[Budget], [Measures].[Variance], [Measures].[GrossMarginPct]} ON COLUMNS, "
        ^ "{[Account].[Account].&[Revenue], [Account].[Account].&[COGS], [Account].[Account].&[GrossProfit]} ON ROWS "
        ^ "FROM [CorpFinance] WHERE ([Time].[Calendar].[2026-01])"
      val csSc2 = Cube.executeMdx sc2Cube qScenarioCompare

      val pnlStr = CubeFmt.cellSetToString csPnl
      val balStr = CubeFmt.cellSetToString csBal
      val sc2Str = CubeFmt.cellSetToString csSc2
      val () = need (String.isSubstring "Net Income" pnlStr
                     andalso String.isSubstring "Total Assets" balStr
                     andalso String.isSubstring "GrossMarginPct" sc2Str,
                     "CubeFmt output missing expected P&L/Balance Sheet labels")
    in
      print ("Corporate P&L, Semi-Additive Balance Sheet & What-If Writeback Example\n" ^
             "  Q1 NetIncome=$105,000.00 (exact Rational), Q1 Ending NetAssets=$68,000.00 (LastNonEmpty)\n" ^
             "  VisualTotals(EngDirector) [Dept].[All] = $154,000.00 (vs $270,000.00 unrestricted)\n" ^
             "  UPDATE CUBE USE_WEIGHTED_ALLOCATION: leaves=" ^ Int.toString (#leavesUpdated allocRes1) ^
             ", delta=" ^ CubeVal.toString (#targetDelta allocRes1) ^
             ", allocatedSum=" ^ CubeVal.toString (#allocatedSum allocRes1) ^
             ", Platform(3/9)=" ^ CubeVal.toString sc1PlatBudgetJan ^ " (zero penny drift)\n" ^
             "  Scenario diff (sc1 -> sc2) rows=" ^ Int.toString (Rel.nrows diffRel) ^ "\n\n" ^
             "P&L (Q1):\n" ^ pnlStr ^ "\n" ^
             "Balance Sheet (Q1 Semi-Additive):\n" ^ balStr ^ "\n" ^
             "What-If Scenario (Jan Budget = $100k Revenue, $19k COGS):\n" ^ sc2Str ^ "\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: corporate_pnl_writeback [--help]\n"
    | Run => runExample ()
end

val () = CorporatePnlWritebackExample.main ()
