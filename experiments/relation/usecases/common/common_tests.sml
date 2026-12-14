(* Unit and sanity tests for M9A shared UC1..UC12b datasets and contracts. *)
structure CommonTests =
struct
  fun containsSubstr (needle : string, haystack : string) : bool =
    let
      val nn = String.size needle
      val hn = String.size haystack
      fun matchAt i j =
        if j >= nn then true
        else if String.sub (haystack, i + j) = String.sub (needle, j) then
          matchAt i (j + 1)
        else false
      fun go i =
        if i + nn > hn then false
        else if matchAt i 0 then true
        else go (i + 1)
    in
      if nn = 0 then true else go 0
    end

  fun eqInt (lbl : string, expected : int, actual : int) : unit =
    Expect.eq Int.toString (lbl, expected, fn () => actual)

  fun eqWord (lbl : string, expected : word, actual : word) : unit =
    Expect.eq Word.toString (lbl, expected, fn () => actual)

  fun readFileText (path : string) : string =
    let
      val ins = TextIO.openIn path
      val txt = TextIO.inputAll ins
      val () = TextIO.closeIn ins
    in
      txt
    end

  fun readFirstBytes (path : string, n : int) : Word8Vector.vector =
    let
      val ins = BinIO.openIn path
      val bytes = BinIO.inputN (ins, n)
      val () = BinIO.closeIn ins
    in
      bytes
    end

  val contractTests =
    Test.describe "UcContract" [
      Test.it "allSpecs has unique names and valid lookup" (fn () =>
        let
          val names = UcContract.allTableNames
          fun checkUnique (seen, []) = ()
            | checkUnique (seen, x :: xs) =
                (Expect.that ("unique name " ^ x, not (List.exists (fn s => s = x) seen));
                 checkUnique (x :: seen, xs))
        in
          checkUnique ([], names);
          Expect.that ("at least 25 specs", List.length names >= 25);
          Expect.that ("uc01_divide spec", Option.isSome (UcContract.findSpec UcContract.uc01Divide));
          Expect.that ("uc02_q1 spec", Option.isSome (UcContract.findSpec UcContract.uc02Q1));
          Expect.that ("uc02_q3 spec", Option.isSome (UcContract.findSpec UcContract.uc02Q3));
          Expect.that ("uc02_q5 spec", Option.isSome (UcContract.findSpec UcContract.uc02Q5));
          Expect.that ("uc02_q9 spec", Option.isSome (UcContract.findSpec UcContract.uc02Q9));
          Expect.that ("uc02_q21 spec", Option.isSome (UcContract.findSpec UcContract.uc02Q21));
          Expect.that ("uc03_oltp spec", Option.isSome (UcContract.findSpec UcContract.uc03Oltp));
          Expect.that ("uc12b_pushdown spec", Option.isSome (UcContract.findSpec UcContract.uc12bPushdown))
        end),

      Test.it "makeTable, validateBundle, and assertAllParity enforce schema and ordering" (fn () =>
        let
          val t1 = UcContract.makeTable {
            variant = "V1",
            workload = UcContract.uc01Divide,
            rows = [
              [ParityHarness.CInt (IntInf.fromInt 3), ParityHarness.CStr "Carol"],
              [ParityHarness.CInt (IntInf.fromInt 1), ParityHarness.CStr "Alice"]
            ]
          }
          val t2 = UcContract.makeTable {
            variant = "V2",
            workload = UcContract.uc01Divide,
            rows = [
              [ParityHarness.CInt (IntInf.fromInt 1), ParityHarness.CStr "Alice"],
              [ParityHarness.CInt (IntInf.fromInt 3), ParityHarness.CStr "Carol"]
            ]
          }
          val badCol : ParityHarness.table = {
            variant = "V3",
            workload = UcContract.uc01Divide,
            ordered = false,
            columns = [("empId", "int"), ("wrongName", "string")],
            rows = []
          }
          val badType = UcContract.makeTable {
            variant = "V4",
            workload = UcContract.uc01Divide,
            rows = [[ParityHarness.CStr "oops", ParityHarness.CStr "Alice"]]
          }
          val res1 : UcContract.run_result = {variant = "V1", tables = [(UcContract.uc01Divide, t1)]}
          val res2 : UcContract.run_result = {variant = "V2", tables = [(UcContract.uc01Divide, t2)]}
          val allowAllExceptDivide =
            List.filter (fn n => n <> UcContract.uc01Divide) UcContract.allTableNames
          val {checked, ...} = UcContract.assertPairParity ParityHarness.defaultTol (res1, res2)
          val {checkedTables} = UcContract.assertAllParity ParityHarness.defaultTol [res1, res2]
        in
          UcContract.validateBundle {allowSkipped = allowAllExceptDivide} res1;
          eqInt ("checked count", 1, checked);
          Expect.that ("checkedTables matches", checkedTables = [UcContract.uc01Divide]);
          Expect.raises ("bad column name rejected",
            fn UcContract.ContractViolation _ => true | _ => false,
            fn () => UcContract.validateTable (UcContract.requireSpec UcContract.uc01Divide, badCol));
          Expect.raises ("bad cell type rejected",
            fn UcContract.ContractViolation _ => true | _ => false,
            fn () => UcContract.validateTable (UcContract.requireSpec UcContract.uc01Divide, badType));
          Expect.raises ("missing table rejected",
            fn UcContract.ContractViolation _ => true | _ => false,
            fn () => UcContract.validateBundle {allowSkipped = []} res1)
        end)
    ]

  val uc1And2Tests =
    Test.describe "UC1_UC2_Data" [
      Test.it "UC1 HR/Projects counts and divide setup" (fn () =>
        (eqInt ("depts", 4, List.length UcData.uc1Depts);
         eqInt ("emps", 12, List.length UcData.uc1Emps);
         eqInt ("projects", 6, List.length UcData.uc1Projects);
         eqInt ("assignments", 18, List.length UcData.uc1Assignments);
         eqInt ("eng projects", 3, List.length UcData.uc1EngProjects))),

      Test.it "UC2 TPC-H deterministic scaled data covers Q1, Q3, Q5, Q9, Q21" (fn () =>
        let
          val d = UcData.tpchDefault
          val p = UcData.tpchParams
          val q1Cnt = List.length (List.filter (fn l =>
            CivilDate.compare (#l_shipdate l, #q1MaxShipDate p) <> GREATER) (#lineitems d))
          val q3OrdCnt = List.length (List.filter (fn o1 =>
            CivilDate.compare (#o_orderdate o1, #q3Date p) = LESS) (#orders d))
          val q5OrdCnt = List.length (List.filter (fn o1 =>
            CivilDate.compare (#o_orderdate o1, #q5StartDate p) <> LESS andalso
            CivilDate.compare (#o_orderdate o1, #q5EndDate p) = LESS) (#orders d))
          val q9PartCnt = List.length (List.filter (fn pt =>
            containsSubstr (#q9PartSubstr p, #p_name pt)) (#parts d))
          val saudiSups = List.filter (fn s => #s_nationkey s = 20) (#suppliers d)
        in
          eqInt ("regions", 5, List.length (#regions d));
          eqInt ("nations", 25, List.length (#nations d));
          eqInt ("suppliers", 40, List.length (#suppliers d));
          eqInt ("customers", 150, List.length (#customers d));
          eqInt ("parts", 100, List.length (#parts d));
          eqInt ("partsupps", 400, List.length (#partsupps d));
          eqInt ("orders", 600, List.length (#orders d));
          Expect.that ("lineitems >= 1500", List.length (#lineitems d) >= 1500);
          Expect.that ("q1 matching lineitems > 500", q1Cnt > 500);
          Expect.that ("q3 matching orders > 100", q3OrdCnt > 100);
          Expect.that ("q5 matching orders > 50", q5OrdCnt > 50);
          Expect.that ("q9 green parts > 5", q9PartCnt > 5);
          Expect.that ("q21 Saudi suppliers >= 6", List.length saudiSups >= 6)
        end)
    ]

  val uc3To7Tests =
    Test.describe "UC3_UC7_Data" [
      Test.it "UC3 OLTP 2000 rows + probes + conflict + batch" (fn () =>
        (eqInt ("initial accounts", 2000, List.length UcData.uc3InitialAccounts);
         eqInt ("probe keys", 55, List.length UcData.uc3ProbeKeys);
         eqInt ("conflict id matches", #accountId UcData.uc3IdempotentRow, #accountId UcData.uc3ConflictRow);
         Expect.that ("conflict balance differs",
           not (Real.== (#balance UcData.uc3ConflictRow, #balance UcData.uc3IdempotentRow)));
         eqInt ("batch size", 45, List.length UcData.uc3Batch))),

      Test.it "UC4 dirty RFC 4180 CSV parses with missing tokens, embedded commas/newlines, and pivot/explode" (fn () =>
        let
          val parsed = Csv.parseString Csv.defaultConfig UcData.uc4DirtyCsv
          val schema = Csv.inferSchema Csv.defaultConfig parsed
        in
          Expect.eq (fn xs => String.concatWith "," xs)
            ("headers", ["id", "region", "product", "amount", "note"], fn () => #headers parsed);
          eqInt ("csv rows", 14, List.length (#rows parsed));
          Expect.that ("amount nullable", #nullable (List.nth (schema, 3)));
          eqInt ("static pivot rows", 12, List.length UcData.uc4StaticPivotRows);
          eqInt ("dynamic pivot rows", 9, List.length UcData.uc4DynamicPivotRows);
          eqInt ("nested tag rows", 4, List.length UcData.uc4NestedTagRows)
        end),

      Test.it "UC5 financial NYSE series + PlotCalendar SVG and PNG output" (fn () =>
        let
          val days = UcData.uc5BusinessDays
          val n = List.length days
          val closes = List.tabulate (n, fn i =>
            240.0 + 0.25 * Real.fromInt i + 2.5 * Math.sin (0.2 * Real.fromInt i))
          fun rolling20 (xs, isStd) =
            let
              val vec = Vector.fromList xs
            in
              List.tabulate (n - 19, fn k =>
                let
                  val i = k + 19
                  val slice = Vector.tabulate (20, fn j => Vector.sub (vec, i - 19 + j))
                  val s = Stats.summarize slice
                in
                  if isStd then #sd s else #mean s
                end)
            end
          val sma20 = rolling20 (closes, false)
          val vol20 = rolling20 (closes, true)
          val svgPath = "experiments/relation/usecases/out/uc5_common_smoke.svg"
          val pngPath = "experiments/relation/usecases/out/uc5_common_smoke.png"
          val outSvg = UcData.renderUc5Chart svgPath {
            dates = days, closes = closes, sma20 = sma20, vol20 = vol20
          }
          val outPng = UcData.renderUc5Chart pngPath {
            dates = days, closes = closes, sma20 = sma20, vol20 = vol20
          }
          val svgText = readFileText outSvg
          val pngHdr = readFirstBytes (outPng, 4)
        in
          Expect.that ("NYSE Q1 business days in [55, 65]", n >= 55 andalso n <= 65);
          eqInt ("quotes", 120, List.length UcData.uc5Quotes);
          eqInt ("trades", 60, List.length UcData.uc5Trades);
          eqInt ("intraday bars", n * 8, List.length UcData.uc5IntradayBars);
          Expect.that ("SVG root present", containsSubstr ("<svg", svgText));
          Expect.that ("SVG curve2d layers and size > 10KB",
            containsSubstr ("role=\"curve2d\"", svgText) andalso String.size svgText > 10000);
          Expect.that ("PNG magic header",
            Word8Vector.length pngHdr = 4 andalso
            Word8Vector.sub (pngHdr, 0) = 0wx89 andalso
            Word8Vector.sub (pngHdr, 1) = 0wx50 andalso
            Word8Vector.sub (pngHdr, 2) = 0wx4E andalso
            Word8Vector.sub (pngHdr, 3) = 0wx47)
        end),

      Test.it "UC6 graph motifs (hub, cliques, diamonds, self-loops) and BOM DAG" (fn () =>
        (Expect.that ("self-loop (0,0)", List.exists (fn e => #src e = 0 andalso #dst e = 0) UcData.uc6GraphEdges);
         Expect.that ("clique edge (10,13)", List.exists (fn e => #src e = 10 andalso #dst e = 13) UcData.uc6GraphEdges);
         Expect.that ("edges >= 80", List.length UcData.uc6GraphEdges >= 80);
         eqInt ("bom edges", 15, List.length UcData.uc6BomEdges))),

      Test.it "UC7 10k orders + 50x20 valid signed delta batches" (fn () =>
        let
          val live = IntTable.create 16384
          val () = List.app (fn o1 => IntTable.insert (live, #orderId o1, ())) UcData.uc7Orders
          val () = List.app (fn b =>
            List.app (fn d =>
              let val oid = #orderId (#order d)
              in
                if #sign d = 1 then
                  (Expect.that ("fresh insert " ^ Int.toString oid, not (Option.isSome (IntTable.find (live, oid))));
                   IntTable.insert (live, oid, ()))
                else
                  (Expect.that ("existing delete " ^ Int.toString oid, Option.isSome (IntTable.find (live, oid)));
                   ignore (IntTable.remove (live, oid)))
              end) (#orderDeltas b)) UcData.uc7Batches
        in
          eqInt ("customers", 500, List.length UcData.uc7Customers);
          eqInt ("orders", 10000, List.length UcData.uc7Orders);
          eqInt ("batches", 50, List.length UcData.uc7Batches);
          eqInt ("final live orders", 10000, IntTable.size live)
        end)
    ]

  val uc8To12Tests =
    Test.describe "UC8_UC10_UC12_Data" [
      Test.it "UC8 arbitrary SML domains (Rational, RealInf, RealBall, CivilDate, Term, credit_rating)" (fn () =>
        let
          val insts = UcData.uc8Instruments
          val first = List.hd insts
          val last = List.last insts
        in
          eqInt ("instruments", 15, List.length insts);
          eqInt ("rating meta", 5, List.length UcData.uc8RatingMeta);
          Expect.that ("AAA < Junk", #compare UcData.creditRatingOrdHash (UcData.AAA, UcData.Junk) = LESS);
          Expect.that ("showTerm non-empty", String.size (UcData.showTerm (#ruleTerm first)) > 0);
          Expect.that ("showRealInf non-empty", String.size (UcData.showRealInf (#spreadInf first)) > 0);
          Expect.that ("showRealBall non-empty", String.size (UcData.showRealBall (#spreadBall last)) > 0);
          Expect.that ("termOrdHash reflexive", #compare UcData.termOrdHash (#ruleTerm first, #ruleTerm first) = EQUAL);
          eqWord ("termOrdHash hash deterministic",
            #hash UcData.termOrdHash (#ruleTerm first),
            #hash UcData.termOrdHash (#ruleTerm first))
        end),

      Test.it "UC10 FD preservation valid vs violating rows" (fn () =>
        let
          val okRes = FdSet.verifyOnRows {fds = UcData.uc10TargetFds, get = UcData.uc10GetAttr} UcData.uc10ValidRows
          val badRes = FdSet.verifyOnRows {fds = UcData.uc10TargetFds, get = UcData.uc10GetAttr} UcData.uc10ViolatingRows
        in
          Expect.that ("valid rows satisfy FDs", not (Option.isSome okRes));
          Expect.that ("violating rows detected", Option.isSome badRes)
        end),

      Test.it "UC12a dataset + UC12b 100k SQLite DB creation and selective pushdown query" (fn () =>
        let
          val ds20k = UcData.uc12aDataset 20000
          val dbPath = "/tmp/rune_uc12b_common_test.sqlite"
          val info = UcData.buildUc12bDb dbPath
          val cnt = SqliteBridge.newCounter ()
          val tbl = Sqlite.withDb dbPath (fn db =>
            SqliteBridge.queryTableCounted cnt (db,
              "SELECT d.region AS region, COUNT(*) AS n_facts, SUM(f.amount * d.weight) AS total_amt "
              ^ "FROM facts f JOIN dims d ON f.dim_id = d.dim_id "
              ^ "WHERE d.dim_cat = ? AND f.amount > ? "
              ^ "GROUP BY d.region "
              ^ "ORDER BY total_amt DESC "
              ^ "LIMIT 10",
              [SqliteValue.Text "Hardware", SqliteValue.Real 50.0]))
          val fetched = SqliteBridge.fetchedRows cnt
          val () = (OS.FileSys.remove dbPath handle OS.SysErr _ => ())
        in
          eqInt ("uc12a 20k", 20000, List.length ds20k);
          eqInt ("uc12b nFacts", 100000, #nFacts info);
          eqInt ("uc12b nDims", 500, #nDims info);
          eqInt ("uc12b fetchedRows", 10, fetched);
          eqInt ("uc12b result rows", 10, List.length (#rows tbl))
        end)
    ]

  val allTests =
    Test.describe "M9ACommon" [
      contractTests,
      uc1And2Tests,
      uc3To7Tests,
      uc8To12Tests
    ]
end

val () = Suite.main CommonTests.allTests
