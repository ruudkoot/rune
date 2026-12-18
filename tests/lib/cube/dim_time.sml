(* libraries: test/unit collections calendar rational relation cube *)
(* Black-box unit tests for CubeDim hierarchies (balanced, ragged, parent-child,
   role-playing, auto-exists, MUN/key lookup, navigation) and buildTimeDimension
   across Gregorian, IsoWeek, FiscalMonthly, and FiscalRetail445 (52 & 53 weeks). *)
structure CubeDimTimeTest =
struct
  val check = Expect.that

  fun vecToList v = Vector.foldr (op ::) [] v

  fun rat (n : int, d : int) : Rational.t =
    Rational.make (IntInf.fromInt n, IntInf.fromInt d)

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun testBalancedAndNavigation () =
    let
      val cCountry = RelCol.string "country"
      val cState = RelCol.string "state"
      val cCity = RelCol.string "city"
      val cCityOrd = RelCol.int "city_ord"
      val cPop = RelCol.int "pop"

      val tbl = Rel.fromColumns [
        RelCol.fromList cCountry ["USA", "USA", "USA", "Canada"],
        RelCol.fromList cState   ["NY",  "NY",  "CA",  "ON"],
        RelCol.fromList cCity    ["NYC", "BUF", "LA",  "TOR"],
        RelCol.fromList cCityOrd [2,     1,     3,     4],
        RelCol.fromList cPop     [800,   250,   390,   280]
      ]

      val lvCountry : CubeDim.level_spec = {
        name = "Country", keyCol = RelCol.any cCountry, nameCol = NONE,
        orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false
      }
      val lvState : CubeDim.level_spec = {
        name = "State", keyCol = RelCol.any cState, nameCol = NONE,
        orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false
      }
      val lvCity : CubeDim.level_spec = {
        name = "City", keyCol = RelCol.any cCity, nameCol = NONE,
        orderByCol = SOME (RelCol.any cCityOrd), propCols = [RelCol.any cPop],
        timeRole = CubeDim.TimeNone, hideEmpty = false
      }

      val h = CubeDim.buildBalanced {
        dimName = "Geo", hierName = "Geo", hasAll = true, allCaption = "All",
        levels = [lvCountry, lvState, lvCity], table = tbl
      }
      val allM = Option.valOf (CubeDim.allMember h)
      val defM = CubeDim.defaultMember h
      val usaM = Option.valOf (CubeDim.memberByUniqueName (h, "[Geo].[Geo].[USA]"))
      val nyM = Option.valOf (CubeDim.memberByUniqueName (h, "[geo].[geo].[usa].[ny]"))
      val bufM = Option.valOf (CubeDim.memberByKey (h, SOME 3, CubeDim.KString "BUF"))
      val nycM = Option.valOf (CubeDim.memberByKey (h, NONE, CubeDim.KString "NYC"))
      val caM = Option.valOf (CubeDim.memberByUniqueName (h, "[Geo].[CA]"))
      val laM = Option.valOf (CubeDim.memberByUniqueName (h, "[Geo].[LA]"))

      val nyChildren = vecToList (CubeDim.children (h, #id nyM))
      val usaLeaves = vecToList (CubeDim.leaves (h, #id usaM))
      val nyAncs = CubeDim.ancestors (h, #id nycM)
      val usaDescCities = vecToList (CubeDim.descendants (h, #id usaM, SOME 3))

      (* Empty levels raises DimError *)
      val badLvlSpec = fn () => CubeDim.buildBalanced {
        dimName = "Geo", hierName = "Geo", hasAll = true, allCaption = "All",
        levels = [], table = tbl
      }
    in
      check ("balanced hierarchy structure, orderByCol, and properties",
             CubeDim.hierKind h = CubeDim.Balanced
             andalso #id allM = 0
             andalso #id defM = #id allM
             andalso List.length (CubeDim.levels h) = 4
             andalso CubeDim.memberCount h = 10
             andalso List.map (fn id => #name (CubeDim.memberById (h, id))) nyChildren = ["BUF", "NYC"]
             andalso CubeDim.parent (h, #id nycM) = SOME (#id nyM)
             andalso List.map (fn id => #name (CubeDim.memberById (h, id))) nyAncs = ["NYC", "NY", "USA", "All"]
             andalso List.length usaLeaves = 3
             andalso List.all (fn (_, w) => Rational.compare (w, Rational.one) = EQUAL) usaLeaves
             andalso List.length usaDescCities = 3
             andalso (case #properties nycM of [("pop", CubeVal.VInt64 p)] => p = 800 | _ => false));

      check ("memberByUniqueName case-insensitive, memberByKey, lag, siblings, parallelPeriod, periodsToDate",
             Option.isSome (CubeDim.memberByUniqueName (h, "[Geo].[Geo].[Country].[USA]"))
             andalso #id bufM < #id nycM
             andalso CubeDim.lag (h, #id nycM, 1) = SOME (#id bufM)
             andalso CubeDim.lag (h, #id bufM, ~1) = SOME (#id nycM)
             andalso CubeDim.lag (h, #id nyM, 1) = SOME (#id caM)
             andalso List.length (vecToList (CubeDim.siblings (h, #id nyM))) = 2
             andalso CubeDim.parallelPeriod (h, 2, 1, #id bufM) = SOME (#id laM)
             andalso vecToList (CubeDim.periodsToDate (h, 2, #id nycM)) = [#id bufM, #id nycM]);

      Expect.raises ("buildBalanced with empty levels raises DimError",
        fn CubeDim.DimError _ => true | _ => false,
        fn () => ignore (badLvlSpec ()))
    end

  fun testRaggedAndEscaping () =
    let
      val cCountry = RelCol.string "country"
      val cState = RelCol.string "state"
      val cCity = RelCol.string "city"

      val tbl = Rel.fromColumns [
        RelCol.fromList cCountry ["USA", "USA", "Singapore"],
        RelCol.fromOptList cState [SOME "NY", NONE, SOME ""],
        RelCol.fromList cCity    ["New]York", "Washington", "Singapore City"]
      ]

      val h = CubeDim.buildRagged {
        dimName = "Geo]R", hierName = "H]1", hasAll = true, allCaption = "All",
        levels = [
          {name = "Country", keyCol = RelCol.any cCountry, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
          {name = "State", keyCol = RelCol.any cState, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = true},
          {name = "City", keyCol = RelCol.any cCity, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = true}
        ],
        table = tbl
      }
      val usaM = Option.valOf (CubeDim.memberByUniqueName (h, "[Geo]]R].[H]]1].[USA]"))
      val dcM = Option.valOf (CubeDim.memberByKey (h, NONE, CubeDim.KString "Washington"))
      val nycM = Option.valOf (CubeDim.memberByUniqueName (h, "[Geo]]R].[H]]1].[USA].[NY].[New]]York]"))
      val sgM = Option.valOf (CubeDim.memberByUniqueName (h, "[Geo]]R].[H]]1].[Singapore]"))
      val sgCityM = Option.valOf (CubeDim.memberByKey (h, NONE, CubeDim.KString "Singapore City"))
    in
      check ("ragged hierarchy skips empty/null intermediate levels and escapes ]] in MUNs",
             CubeDim.hierKind h = CubeDim.Ragged
             andalso CubeDim.parent (h, #id dcM) = SOME (#id usaM)
             andalso CubeDim.parent (h, #id sgCityM) = SOME (#id sgM)
             andalso #name nycM = "New]York"
             andalso String.isSubstring "]]" (#uniqueName nycM)
             andalso Option.isSome (CubeDim.memberByUniqueName (h, "[All]")))
    end

  fun testParentChildAndCycles () =
    let
      val cId = RelCol.int "acct_id"
      val cParent = RelCol.int "parent_id"
      val cName = RelCol.string "acct_name"
      val cOp = RelCol.string "unary_op"
      val cWt = RelCol.rational "wt"

      (* Account tree:
         100 NetIncome (root)
           101 Revenue (+) -> child of 100
           102 COGS (-) -> child of 100
           103 Tax (- with weight 1/2 -> -1/2) -> child of 100
           104 Memo (~) -> child of 100
           105 Factor (OpMul) -> child of 100
           106 Divisor (/) -> child of 100
           107 Alloc (weightCol 3/4) -> child of 100
      *)
      val tbl = Rel.fromColumns [
        RelCol.fromList cId [100, 101, 102, 103, 104, 105, 106, 107],
        RelCol.fromOptList cParent [NONE, SOME 100, SOME 100, SOME 100, SOME 100, SOME 100, SOME 100, SOME 100],
        RelCol.fromList cName ["NetIncome", "Revenue", "COGS", "Tax", "Memo", "Factor", "Divisor", "Alloc"],
        RelCol.fromList cOp ["+", "+", "-", "-", "~", "*", "/", "+"],
        RelCol.fromOptList cWt [NONE, NONE, NONE, SOME (rat (1, 2)), NONE, NONE, NONE, SOME (rat (3, 4))]
      ]

      val h = CubeDim.buildParentChild {
        dimName = "Account", hierName = "Account", hasAll = false, allCaption = "All",
        keyCol = RelCol.any cId, parentCol = RelCol.any cParent,
        nameCol = SOME (RelCol.any cName),
        unaryOpCol = SOME cOp, weightCol = SOME cWt,
        propCols = [], maxDepth = 8, table = tbl
      }

      val netM = Option.valOf (CubeDim.memberByKey (h, NONE, CubeDim.KInt 100))
      val revM = Option.valOf (CubeDim.memberByKey (h, NONE, CubeDim.KInt 101))
      val cogsM = Option.valOf (CubeDim.memberByKey (h, NONE, CubeDim.KInt 102))
      val taxM = Option.valOf (CubeDim.memberByKey (h, NONE, CubeDim.KInt 103))
      val memoM = Option.valOf (CubeDim.memberByKey (h, NONE, CubeDim.KInt 104))
      val mulM = Option.valOf (CubeDim.memberByKey (h, NONE, CubeDim.KInt 105))
      val divM = Option.valOf (CubeDim.memberByKey (h, NONE, CubeDim.KInt 106))
      val allocM = Option.valOf (CubeDim.memberByKey (h, NONE, CubeDim.KInt 107))

      val lvs = vecToList (CubeDim.leaves (h, #id netM))
      fun weightOf mid =
        case List.find (fn (id, _) => id = mid) lvs of
          SOME (_, w) => SOME w
        | NONE => NONE

      (* Cycle: 1 -> 2 -> 1 *)
      val tblCycle = Rel.fromColumns [
        RelCol.fromList cId [1, 2],
        RelCol.fromOptList cParent [SOME 2, SOME 1],
        RelCol.fromList cName ["A", "B"]
      ]
      (* Self-loop: 1 -> 1 *)
      val tblSelf = Rel.fromColumns [
        RelCol.fromList cId [1],
        RelCol.fromOptList cParent [SOME 1],
        RelCol.fromList cName ["Self"]
      ]
      (* Depth > maxDepth (chain 1 -> 2 -> 3 with maxDepth = 1) *)
      val tblDeep = Rel.fromColumns [
        RelCol.fromList cId [1, 2, 3],
        RelCol.fromOptList cParent [NONE, SOME 1, SOME 2],
        RelCol.fromList cName ["L0", "L1", "L2"]
      ]
    in
      check ("parent-child unary operators and leaf weights",
             CubeDim.hierKind h = CubeDim.ParentChild
             andalso #unaryOp revM = CubeDim.OpPlus
             andalso #unaryOp cogsM = CubeDim.OpMinus
             andalso #unaryOp taxM = CubeDim.OpWeight (rat (~1, 2))
             andalso #unaryOp memoM = CubeDim.OpIgnore
             andalso #unaryOp mulM = CubeDim.OpMul
             andalso #unaryOp divM = CubeDim.OpDiv
             andalso #unaryOp allocM = CubeDim.OpWeight (rat (3, 4))
             andalso weightOf (#id revM) = SOME Rational.one
             andalso weightOf (#id cogsM) = SOME (Rational.fromInt ~1)
             andalso weightOf (#id taxM) = SOME (rat (~1, 2))
             andalso weightOf (#id allocM) = SOME (rat (3, 4))
             andalso weightOf (#id memoM) = SOME Rational.zero);

      Expect.raises ("parent-child 2-node cycle raises DimError",
        fn CubeDim.DimError _ => true | _ => false,
        fn () => ignore (CubeDim.buildParentChild {
          dimName = "A", hierName = "A", hasAll = false, allCaption = "All",
          keyCol = RelCol.any cId, parentCol = RelCol.any cParent,
          nameCol = SOME (RelCol.any cName), unaryOpCol = NONE, weightCol = NONE,
          propCols = [], maxDepth = 5, table = tblCycle
        }));
      Expect.raises ("parent-child self-loop raises DimError",
        fn CubeDim.DimError _ => true | _ => false,
        fn () => ignore (CubeDim.buildParentChild {
          dimName = "A", hierName = "A", hasAll = false, allCaption = "All",
          keyCol = RelCol.any cId, parentCol = RelCol.any cParent,
          nameCol = SOME (RelCol.any cName), unaryOpCol = NONE, weightCol = NONE,
          propCols = [], maxDepth = 5, table = tblSelf
        }));
      Expect.raises ("parent-child exceeding maxDepth raises DimError",
        fn CubeDim.DimError _ => true | _ => false,
        fn () => ignore (CubeDim.buildParentChild {
          dimName = "A", hierName = "A", hasAll = false, allCaption = "All",
          keyCol = RelCol.any cId, parentCol = RelCol.any cParent,
          nameCol = SOME (RelCol.any cName), unaryOpCol = NONE, weightCol = NONE,
          propCols = [], maxDepth = 1, table = tblDeep
        }))
    end

  fun testRolePlayingAndAutoExists () =
    let
      val cProd = RelCol.int "prod_id"
      val cCat = RelCol.string "cat"
      val cSub = RelCol.string "sub"
      val cBrand = RelCol.string "brand"
      val cPName = RelCol.string "pname"

      (* Electronics has Bikes/Phones? No: Bikes -> Road; Clothing -> Shirts.
         Brand Alpha only makes Road; Brand Beta only makes Shirts. *)
      val tbl = Rel.fromColumns [
        RelCol.fromList cProd  [1, 2],
        RelCol.fromList cCat   ["Bikes", "Clothing"],
        RelCol.fromList cSub   ["Road",  "Shirts"],
        RelCol.fromList cBrand ["Alpha", "Beta"],
        RelCol.fromList cPName ["Roadster", "Tee"]
      ]

      val hCat = CubeDim.buildBalanced {
        dimName = "Product", hierName = "ByCategory", hasAll = true, allCaption = "All",
        levels = [
          {name = "Category", keyCol = RelCol.any cCat, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
          {name = "Subcategory", keyCol = RelCol.any cSub, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
          {name = "Item", keyCol = RelCol.any cProd, nameCol = SOME (RelCol.any cPName), orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
        ],
        table = tbl
      }
      val hBrand = CubeDim.buildBalanced {
        dimName = "Product", hierName = "ByBrand", hasAll = true, allCaption = "All",
        levels = [
          {name = "Brand", keyCol = RelCol.any cBrand, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
          {name = "Item", keyCol = RelCol.any cProd, nameCol = SOME (RelCol.any cPName), orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
        ],
        table = tbl
      }
      val prodDim = CubeDim.makeDimension {
        name = "Product", keyCol = RelCol.any cProd,
        hierarchies = [hCat, hBrand], sourceTable = SOME tbl
      }

      val hC = Option.valOf (CubeDim.findHierarchy (prodDim, "bycategory"))
      val hB = Option.valOf (CubeDim.findHierarchy (prodDim, "ByBrand"))
      val bikes = Option.valOf (CubeDim.memberByUniqueName (hC, "[Product].[ByCategory].[Bikes]"))
      val alpha = Option.valOf (CubeDim.memberByUniqueName (hB, "[Product].[ByBrand].[Alpha]"))
      val beta = Option.valOf (CubeDim.memberByUniqueName (hB, "[Product].[ByBrand].[Beta]"))

      (* Role-playing date clones *)
      val (baseDate, _) = CubeDim.buildTimeDimension {
        dimName = "Date", hierName = "Calendar",
        system = CalendarSystem.Gregorian,
        grains = [CalendarSystem.GrainYear, CalendarSystem.GrainMonth, CalendarSystem.GrainDay],
        range = DateRange.closed (ymd (2026, 1, 1), ymd (2026, 1, 3)),
        locale = NONE, hasAll = true
      }
      val orderDate = CubeDim.asRole ("OrderDate", baseDate)
      val shipDate = CubeDim.asRole ("ShipDate", baseDate)
      val hOrd = CubeDim.defaultHierarchy orderDate
      val hShp = CubeDim.defaultHierarchy shipDate
    in
      check ("autoExistsValid prunes invalid intra-dimension hierarchy combinations",
             CubeDim.autoExistsValid (prodDim, [("ByCategory", #id bikes), ("ByBrand", #id alpha)])
             andalso not (CubeDim.autoExistsValid (prodDim, [("ByCategory", #id bikes), ("ByBrand", #id beta)])));

      check ("asRole clones update dimName and uniqueNames independently",
             CubeDim.dimName orderDate = "OrderDate"
             andalso CubeDim.dimName shipDate = "ShipDate"
             andalso Option.isSome (CubeDim.memberByUniqueName (hOrd, "[OrderDate].[Calendar].[2026]"))
             andalso Option.isSome (CubeDim.memberByUniqueName (hShp, "[ShipDate].[Calendar].[2026]"))
             andalso Option.isSome (CubeDim.memberByKey (hOrd, NONE, CubeDim.KDate (ymd (2026, 1, 2)))))
    end

  fun testTimeDimensions () =
    let
      (* 1. Gregorian (leap year 2024) *)
      val (gregDim, gregRel) = CubeDim.buildTimeDimension {
        dimName = "Date", hierName = "Gregorian",
        system = CalendarSystem.Gregorian,
        grains = [CalendarSystem.GrainYear, CalendarSystem.GrainQuarter,
                  CalendarSystem.GrainMonth, CalendarSystem.GrainDay],
        range = DateRange.closed (ymd (2024, 1, 1), ymd (2024, 12, 31)),
        locale = NONE, hasAll = true
      }
      val hGreg = CubeDim.defaultHierarchy gregDim
      val gregLvls = CubeDim.levels hGreg
      val gregDays = vecToList (CubeDim.levelMembers (hGreg, 4))

      (* 2. IsoWeek spanning 2020-W53 .. 2021-W01 *)
      val (isoDim, _) = CubeDim.buildTimeDimension {
        dimName = "IsoTime", hierName = "IsoWeek",
        system = CalendarSystem.IsoWeek,
        grains = [CalendarSystem.GrainYear, CalendarSystem.GrainWeek, CalendarSystem.GrainDay],
        range = DateRange.closed (ymd (2020, 12, 21), ymd (2021, 1, 10)),
        locale = NONE, hasAll = true
      }
      val hIso = CubeDim.defaultHierarchy isoDim
      val isoLvls = CubeDim.levels hIso
      val isoWeeks = vecToList (CubeDim.levelMembers (hIso, 2))

      (* 3. FiscalMonthly (startMonth = 7, labelByEndYear = true) *)
      val (fiscMonDim, _) = CubeDim.buildTimeDimension {
        dimName = "Fiscal", hierName = "Monthly",
        system = CalendarSystem.Fiscal (CalendarSystem.FiscalMonthly {startMonth = 7, labelByEndYear = true}),
        grains = [CalendarSystem.GrainYear, CalendarSystem.GrainHalfYear,
                  CalendarSystem.GrainQuarter, CalendarSystem.GrainMonth, CalendarSystem.GrainDay],
        range = DateRange.closed (ymd (2025, 6, 28), ymd (2025, 7, 5)),
        locale = NONE, hasAll = true
      }
      val hFiscMon = CubeDim.defaultHierarchy fiscMonDim
      val fmLvls = CubeDim.levels hFiscMon
      val fmYears = vecToList (CubeDim.levelMembers (hFiscMon, 1))

      (* 4. FiscalRetail445 covering 52-week FY2025 (2024-01-28..2025-01-25) and 53-week FY2026 (2025-01-26..2026-01-31) *)
      val retailSys = CalendarSystem.Fiscal (CalendarSystem.FiscalRetail445 {
        pattern = (4, 4, 5), endMonth = 1, lastWeekday = CivilDate.Sat
      })
      val (r445Dim, r445Rel) = CubeDim.buildTimeDimension {
        dimName = "RetailDate", hierName = "Retail445",
        system = retailSys,
        grains = [CalendarSystem.GrainYear, CalendarSystem.GrainQuarter,
                  CalendarSystem.GrainMonth, CalendarSystem.GrainWeek, CalendarSystem.GrainDay],
        range = DateRange.closed (ymd (2024, 1, 28), ymd (2026, 1, 31)),
        locale = NONE, hasAll = true
      }
      val h445 = CubeDim.defaultHierarchy r445Dim
      val lvls445 = CubeDim.levels h445
      val years445 = vecToList (CubeDim.levelMembers (h445, 1))
      val weeks445 = vecToList (CubeDim.levelMembers (h445, 4))
      val days445 = vecToList (CubeDim.levelMembers (h445, 5))
      val fy25 = List.nth (years445, 0)
      val fy26 = List.nth (years445, 1)
      val fy25Weeks = vecToList (CubeDim.descendants (h445, #id fy25, SOME 4))
      val fy26Weeks = vecToList (CubeDim.descendants (h445, #id fy26, SOME 4))

      fun isSortedByKeyString (ms : CubeDim.member_info list) : bool =
        let
          fun go [] = true
            | go [_] = true
            | go ((a : CubeDim.member_info) :: (b : CubeDim.member_info) :: rest) =
                CubeDim.memberKeyToString (#key a) < CubeDim.memberKeyToString (#key b)
                andalso go (b :: rest)
        in
          go ms
        end
    in
      check ("Gregorian buildTimeDimension roles, leap days, and chronological order",
             List.map #timeRole gregLvls = [CubeDim.TimeNone, CubeDim.TimeYears, CubeDim.TimeQuarters, CubeDim.TimeMonths, CubeDim.TimeDays]
             andalso Rel.nrows gregRel = 366
             andalso List.length gregDays = 366
             andalso isSortedByKeyString gregDays);

      check ("IsoWeek buildTimeDimension covers ISO week 53 and TimeWeeks role",
             List.map #timeRole isoLvls = [CubeDim.TimeNone, CubeDim.TimeYears, CubeDim.TimeWeeks, CubeDim.TimeDays]
             andalso List.length isoWeeks = 3
             andalso List.exists (fn (m : CubeDim.member_info) => String.isSubstring "W53" (#name m)) isoWeeks);

      check ("FiscalMonthly buildTimeDimension splits FY2025 vs FY2026 on July 1 with TimeHalfYears",
             List.map #timeRole fmLvls = [CubeDim.TimeNone, CubeDim.TimeYears, CubeDim.TimeHalfYears, CubeDim.TimeQuarters, CubeDim.TimeMonths, CubeDim.TimeDays]
             andalso List.map #name fmYears = ["2025", "2026"]);

      check ("FiscalRetail445 builds both 52-week fiscal year and 53-week leap fiscal year in chronological order",
             List.map #timeRole lvls445 = [CubeDim.TimeNone, CubeDim.TimeYears, CubeDim.TimeQuarters, CubeDim.TimeMonths, CubeDim.TimeWeeks, CubeDim.TimeDays]
             andalso List.length years445 = 2
             andalso List.length fy25Weeks = 52
             andalso List.length fy26Weeks = 53
             andalso List.length weeks445 = 105
             andalso List.length days445 = 364 + 371
             andalso Rel.nrows r445Rel = 735
             andalso isSortedByKeyString weeks445)
    end

  val tests =
    Test.describe "cube/dim_time"
      [Test.it "CubeDim-balanced-nav-keys-and-lag" testBalancedAndNavigation,
       Test.it "CubeDim-ragged-hideEmpty-and-escaping" testRaggedAndEscaping,
       Test.it "CubeDim-parent-child-unary-ops-and-cycles" testParentChildAndCycles,
       Test.it "CubeDim-role-playing-and-auto-exists" testRolePlayingAndAutoExists,
       Test.it "CubeDim-buildTimeDimension-Gregorian-Iso-Fiscal-445" testTimeDimensions]
end

structure CubeDimTimeMain = Main (struct val name = "cube/dim_time" val tests = CubeDimTimeTest.tests end)
val () = CubeDimTimeMain.main ()
