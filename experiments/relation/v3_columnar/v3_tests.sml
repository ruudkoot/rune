(* Unit and QuickCheck property tests for M4 V3 Columnar DataFrame + Lazy Optimizer. *)
structure V3Tests =
struct
  infix 6 +~ -~
  infix 7 *~ /~
  infix 4 >~ <~ >=~ <=~ =~ <>~
  infixr 3 &&~
  infixr 2 ||~
  infix 0 |>

  structure E = V3.E
  structure A = V3.A

  val op +~ = E.add
  val op -~ = E.sub
  val op *~ = E.mul
  val op /~ = E.divide
  val op >~ = E.gt
  val op <~ = E.lt
  val op >=~ = E.ge
  val op <=~ = E.le
  val op =~ = E.eq
  val op <>~ = E.neq
  val op &&~ = E.andE
  val op ||~ = E.orE
  val !~ = E.notE
  val op |> = V3.pipe

  fun containsSubstr (needle : string, haystack : string) : bool =
    String.isSubstring needle haystack

  val scEq = V3Exec.scalarEq false

  fun makeSampleEmployees () : V3.df =
    V3.fromColumns [
      V3Col.fromIntVec ("id", Vector.fromList [1, 2, 3, 4, 5, 6]),
      V3Col.fromStrVec ("dept", Vector.fromList ["eng", "eng", "sales", "sales", "ops", "eng"]),
      V3Col.fromRealOpts ("salary", [SOME 120.0, SOME 90.0, SOME 110.0, NONE, SOME 80.0, SOME 150.0]),
      V3Col.fromBoolVec ("active", Vector.fromList [true, true, false, true, true, true]),
      V3Col.fromDateVec ("hired", Vector.fromList [738886, 738900, 738910, 738920, 738930, 738940])
    ]

  fun makeSampleDepts () : V3.df =
    V3.fromColumns [
      V3Col.fromStrVec ("dept", Vector.fromList ["eng", "sales", "hr"]),
      V3Col.fromStrVec ("region", Vector.fromList ["west", "east", "north"]),
      V3Col.fromIntVec ("budget", Vector.fromList [500, 300, 100])
    ]

  fun canonicalEqual (d1 : V3.df, d2 : V3.df, ordered : bool) : bool =
    let
      val t1 = V3.toCanonical {workload = "eq", ordered = ordered} d1
      val t2 = V3.toCanonical {workload = "eq", ordered = ordered} d2
    in
      #equal (ParityHarness.compareTables ParityHarness.defaultTol (t1, t2))
    end

  fun assertDfEq (msg : string, expected : V3.df, actual : V3.df, ordered : bool) : unit =
    let
      val t1 = V3.toCanonical {workload = msg, ordered = ordered} expected
      val t2 = V3.toCanonical {workload = msg, ordered = ordered} actual
    in
      case ParityHarness.compareTables ParityHarness.defaultTol (t1, t2) of
        {equal = true, ...} => ()
      | {equal = false, diff = SOME d} => Expect.fail (msg ^ ": " ^ d)
      | {equal = false, diff = NONE} => Expect.fail (msg ^ ": mismatch")
    end

  (* ---- 1. Columnar Storage, Validity Bitmaps & Dictionary Strings ---- *)

  val colTests =
    Test.describe "V3Col" [
      Test.it "unboxed columns, validity bitmaps, and dict strings" (fn () =>
        let
          val cInt = V3Col.fromIntVec ("i", Vector.fromList [10, 20, 30])
          val cReal = V3Col.fromRealOpts ("r", [SOME 1.5, NONE, SOME (~0.0)])
          val cBool = V3Col.fromBoolOpts ("b", [SOME true, NONE, SOME false, SOME true])
          val cStr = V3Col.fromStrVec ("s", Vector.fromList ["alpha", "beta", "alpha", "gamma", "beta"])
          val cDict = V3Col.encodeDict cStr
        in
          Expect.eq Int.toString ("cInt nullCount", 0, fn () => V3Col.nullCount cInt);
          Expect.that ("cInt validity NONE when all valid", not (Option.isSome (#validity cInt)));
          Expect.eq Int.toString ("cReal nullCount", 1, fn () => V3Col.nullCount cReal);
          Expect.eq Int.toString ("cBool nullCount", 1, fn () => V3Col.nullCount cBool);
          Expect.that ("dict encoding preserves values",
            scEq (V3Col.getScalar (cDict, 0), V3Col.SStr "alpha") andalso
            scEq (V3Col.getScalar (cDict, 2), V3Col.SStr "alpha") andalso
            scEq (V3Col.getScalar (cDict, 4), V3Col.SStr "beta"));
          Expect.eq (fn LESS => "L" | EQUAL => "E" | GREATER => "G")
            ("compare DictStr vs StrVec", EQUAL,
             fn () => V3Col.compareAt false false (cDict, 1, cStr, 1));
          Expect.eq (fn LESS => "L" | EQUAL => "E" | GREATER => "G")
            ("-0.0 = +0.0 in realTotal", EQUAL,
             fn () =>
               let val cZ = V3Col.fromRealVec ("z", RealVector.fromList [0.0])
               in V3Col.compareAt false false (cReal, 2, cZ, 0)
               end)
        end),

      Test.it "rejectNaN mode raises NaNKey on NaN keys" (fn () =>
        let
          val nanDf =
            V3.fromColumns [
              V3Col.fromRealVec ("k", RealVector.fromList [1.0, 0.0 / 0.0, 2.0]),
              V3Col.fromIntVec ("v", Vector.fromList [10, 20, 30])
            ]
            |> V3.withRejectNaN true
          val okDf =
            V3.fromColumns [
              V3Col.fromRealVec ("k", RealVector.fromList [0.0 / 0.0, 1.0, 0.0 / 0.0]),
              V3Col.fromIntVec ("v", Vector.fromList [10, 20, 30])
            ]
        in
          Expect.raises ("rejectNaN sort raises",
            fn OrdHash.NaNKey => true | _ => false,
            fn () => ignore (V3.sortDf [("k", V3.Asc)] nanDf));
          Expect.eq Int.toString ("realTotal distinct coalesces NaNs", 2,
            fn () => V3.nrows (V3.distinctDf (SOME ["k"]) okDf))
        end)
    ]

  (* ---- 2. Ordered-Bag Semantics & 2-Valued vs 3-Valued Missing Logic ---- *)

  val missingAndBagTests =
    Test.describe "MissingAndBagSemantics" [
      Test.it "ordered-bag duplicates and order preservation vs distinct" (fn () =>
        let
          val df = V3.fromColumns [
            V3Col.fromIntVec ("k", Vector.fromList [2, 1, 2, 1]),
            V3Col.fromStrVec ("v", Vector.fromList ["b1", "a1", "b2", "a2"])
          ]
          val doubled = V3.unionAllDf df df
          val dedupFirst = V3.dropDuplicatesDf {subset = SOME ["k"], keepFirst = true} df
          val dedupLast = V3.dropDuplicatesDf {subset = SOME ["k"], keepFirst = false} df
        in
          Expect.eq Int.toString ("unionAll keeps 8 rows", 8, fn () => V3.nrows doubled);
          Expect.eq Int.toString ("dedupFirst keeps 2 rows", 2, fn () => V3.nrows dedupFirst);
          Expect.that ("dedupFirst keeps b1, a1 in order",
            scEq (V3.cell (dedupFirst, 0, "v"), V3Col.SStr "b1") andalso
            scEq (V3.cell (dedupFirst, 1, "v"), V3Col.SStr "a1"));
          Expect.that ("dedupLast keeps b2, a2",
            scEq (V3.cell (dedupLast, 0, "v"), V3Col.SStr "b2") andalso
            scEq (V3.cell (dedupLast, 1, "v"), V3Col.SStr "a2"))
        end),

      Test.it "2-valued eqMissing/and~/or~/not~ vs 3-valued Kleene eq3/and3/or3/not3" (fn () =>
        let
          val df = V3.fromColumns [
            V3Col.fromIntOpts ("a", [SOME 1, NONE, SOME 2, NONE]),
            V3Col.fromIntOpts ("b", [SOME 1, NONE, SOME 3, SOME 4]),
            V3Col.fromBoolOpts ("p", [SOME true, SOME false, NONE, NONE])
          ]
          val res =
            df
            |> V3.lazy
            |> V3.withColumns [
                 ("eq2", E.eqMissing (E.col "a", E.col "b")),
                 ("eq3", E.eq3 (E.col "a", E.col "b")),
                 ("not2", !~ (E.col "p")),
                 ("not3", E.not3 (E.col "p")),
                 ("and3_f_null", E.and3 (E.bool false, E.eq3 (E.col "a", E.col "b"))),
                 ("or3_t_null", E.or3 (E.bool true, E.eq3 (E.col "a", E.col "b")))
               ]
            |> V3.collect
        in
          (* Row 1: a=NULL, b=NULL => eq2 is true, eq3 is NULL *)
          Expect.that ("eqMissing(NULL, NULL) = true",
            scEq (V3.cell (res, 1, "eq2"), V3Col.SBool true));
          Expect.that ("eq3(NULL, NULL) = NULL",
            scEq (V3.cell (res, 1, "eq3"), V3Col.SNull));
          (* Row 3: a=NULL, b=4 => eq2 is false, eq3 is NULL *)
          Expect.that ("eqMissing(NULL, 4) = false",
            scEq (V3.cell (res, 3, "eq2"), V3Col.SBool false));
          Expect.that ("eq3(NULL, 4) = NULL",
            scEq (V3.cell (res, 3, "eq3"), V3Col.SNull));
          (* Row 2: p=NULL => not2 is true, not3 is NULL *)
          Expect.that ("not~(NULL) = true (2-valued)",
            scEq (V3.cell (res, 2, "not2"), V3Col.SBool true));
          Expect.that ("not3(NULL) = NULL (3-valued)",
            scEq (V3.cell (res, 2, "not3"), V3Col.SNull));
          (* Kleene short-circuiting *)
          Expect.that ("false and3 NULL = false",
            scEq (V3.cell (res, 1, "and3_f_null"), V3Col.SBool false));
          Expect.that ("true or3 NULL = true",
            scEq (V3.cell (res, 1, "or3_t_null"), V3Col.SBool true))
        end)
    ]

  (* ---- 3. Lazy Optimizer: Pruning, Pushdown, Fusion, Join Strategy & Explain ---- *)

  val optimizerTests =
    Test.describe "LazyOptimizer" [
      Test.it "projection pruning eliminates dead columns at Scan (read tracker proof)" (fn () =>
        let
          val wide = V3.fromColumns [
            V3Col.fromIntVec ("id", Vector.fromList [1, 2, 3, 4]),
            V3Col.fromStrVec ("dead_a", Vector.fromList ["x", "y", "z", "w"]),
            V3Col.fromRealVec ("salary", RealVector.fromList [50.0, 120.0, 80.0, 200.0]),
            V3Col.fromStrVec ("dead_b", Vector.fromList ["p", "q", "r", "s"]),
            V3Col.fromIntVec ("dead_c", Vector.fromList [9, 8, 7, 6])
          ]
          val readLog : string list ref = ref []
          val p =
            V3.scanTracked {id = "wide", df = wide, onReadCol = fn c => readLog := c :: !readLog}
            |> V3.filter (E.col "salary" >~ E.real 100.0)
            |> V3.withColumn ("bonus", E.col "salary" *~ E.real 0.1)
            |> V3.select ["id", "bonus"]
          val optP = V3.optimize p
          val resOpt = V3.collect p
          val colsRead = !readLog
          val expStr = V3.explainStr p
        in
          Expect.that ("dead_a never read", not (List.exists (fn c => c = "dead_a") colsRead));
          Expect.that ("dead_b never read", not (List.exists (fn c => c = "dead_b") colsRead));
          Expect.that ("dead_c never read", not (List.exists (fn c => c = "dead_c") colsRead));
          Expect.that ("id and salary were read",
            List.exists (fn c => c = "id") colsRead andalso
            List.exists (fn c => c = "salary") colsRead);
          Expect.that ("optimized Scan prunes cols",
            containsSubstr ("cols=[id, salary]", V3Plan.toString optP));
          Expect.that ("explain shows Logical and Optimized Physical Plan",
            containsSubstr ("Logical Plan", expStr) andalso
            containsSubstr ("Optimized Physical Plan", expStr));
          assertDfEq ("pruned result matches unoptimized", V3.collectUnoptimized p, resOpt, true)
        end),

      Test.it "predicate pushdown, filter fusion, and join strategy selection" (fn () =>
        let
          val emps = makeSampleEmployees ()
          val depts = makeSampleDepts ()
          val p =
            V3.lazy emps
            |> V3.join {right = V3.lazy depts, on = ["dept"], how = V3.Inner}
            |> V3.filter ((E.col "salary" >~ E.real 100.0) &&~ (E.col "region" =~ E.str "west"))
            |> V3.filter (E.col "active" =~ E.bool true)
            |> V3.withColumn ("bonus", E.col "salary" *~ E.real 0.1)
            |> V3.groupBy ["region"] [
                 A.count "n",
                 A.sum ("totalPay", E.col "salary" +~ E.col "bonus")
               ]
            |> V3.sort [("totalPay", V3.Desc)]
          val optP = V3.optimize p
          val optText = V3Plan.toString optP
          val r1 = V3.collectUnoptimized p
          val r2 = V3.collect p
        in
          assertDfEq ("optimized join+group+sort matches unoptimized", r1, r2, true);
          Expect.that ("region filter pushed to right side",
            containsSubstr ("Filter((region == \"west\"))", optText));
          Expect.that ("strategy chosen (Hash)",
            containsSubstr ("Hash[build=", optText))
        end),

      Test.it "SortMergeJoin selected when both inputs are pre-sorted on join keys" (fn () =>
        let
          val l = V3.lazy (makeSampleEmployees ()) |> V3.sort [("dept", V3.Asc)]
          val r = V3.lazy (makeSampleDepts ()) |> V3.sort [("dept", V3.Asc)]
          val p = l |> V3.join {right = r, on = ["dept"], how = V3.Inner}
          val optP = V3.optimize p
        in
          Expect.that ("SortMergeJoin chosen",
            containsSubstr ("SortMerge", V3Plan.toString optP));
          assertDfEq ("SortMergeJoin matches unoptimized",
            V3.collectUnoptimized p, V3.collect p, true)
        end),

      Test.it "WithCols intra-list transitive dependency pruning keeps a for b and drops dead_z" (fn () =>
        let
          val df = V3.fromColumns [
            V3Col.fromIntVec ("x", Vector.fromList [10, 20, 30]),
            V3Col.fromIntVec ("y", Vector.fromList [1, 2, 3]),
            V3Col.fromIntVec ("dead_z", Vector.fromList [99, 98, 97])
          ]
          val readLog1 : string list ref = ref []
          val p1 =
            V3.scanTracked {id = "wc1", df = df, onReadCol = fn c => readLog1 := c :: !readLog1}
            |> V3.withColumns [
                 ("a", E.col "x" +~ E.int 1),
                 ("b", E.col "a" *~ E.int 2),
                 ("c", E.col "dead_z" +~ E.int 3)
               ]
            |> V3.select ["b"]
          val res1 = V3.collect p1
          val readLog2 : string list ref = ref []
          val p2 =
            V3.scanTracked {id = "wc2", df = df, onReadCol = fn c => readLog2 := c :: !readLog2}
            |> V3.withColumns [
                 ("a", E.col "dead_z" +~ E.int 1),
                 ("a", E.col "x" +~ E.int 2),
                 ("b", E.col "a" *~ E.int 3)
               ]
            |> V3.select ["b"]
          val res2 = V3.collect p2
        in
          Expect.that ("p1 reads x", List.exists (fn c => c = "x") (!readLog1));
          Expect.that ("p1 never reads dead_z", not (List.exists (fn c => c = "dead_z") (!readLog1)));
          Expect.that ("p1 never reads y", not (List.exists (fn c => c = "y") (!readLog1)));
          assertDfEq ("p1 matches unoptimized", V3.collectUnoptimized p1, res1, true);
          Expect.that ("p2 never reads shadowed dead_z",
            not (List.exists (fn c => c = "dead_z") (!readLog2)));
          assertDfEq ("p2 matches unoptimized", V3.collectUnoptimized p2, res2, true)
        end)
    ]

  (* ---- 4. UC12b: SqliteScan SQL Pushdown & Hybrid UDF Fallback ---- *)

  val sqlitePushdownTests =
    Test.describe "SqliteScanPushdown" [
      Test.it "UC12b: pushes WHERE/JOIN/GROUP BY/ORDER BY/LIMIT to lib/sqlite (<= 10 rows fetched from 10k)" (fn () =>
        Sqlite.withMemory (fn db =>
          let
            val () = Sqlite.exec (db,
              "CREATE TABLE regions (dept TEXT PRIMARY KEY, region TEXT);"
              ^ "CREATE TABLE emp_big (id INTEGER PRIMARY KEY, dept TEXT, salary REAL, active INTEGER);"
              ^ "INSERT INTO regions VALUES ('eng', 'west'), ('sales', 'east'), ('ops', 'north'), ('hr', 'south');")
            val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn db' =>
              Sqlite.withStmt (db', "INSERT INTO emp_big VALUES (?, ?, ?, ?)") (fn st =>
                let
                  val depts = Vector.fromList ["eng", "sales", "ops", "hr"]
                  fun ins i =
                    if i > 10000 then ()
                    else
                      let
                        val d = Vector.sub (depts, i mod 4)
                        val sal = Real.fromInt (50 + (i mod 200))
                        val act = if i mod 3 = 0 then 0 else 1
                      in
                        Sqlite.reset st;
                        Sqlite.bindInt (st, 1, i);
                        Sqlite.bindText (st, 2, d);
                        Sqlite.bindReal (st, 3, sal);
                        Sqlite.bindInt (st, 4, act);
                        ignore (Sqlite.step st);
                        ins (i + 1)
                      end
                in
                  ins 1
                end))
            val tracker = SqliteBridge.newCounter ()
            val q =
              V3.fromSqliteTable {db = db, table = "emp_big", tracker = SOME tracker}
              |> V3.filter (E.col "active" =~ E.int 1)
              |> V3.join {
                   right = V3.fromSqliteTable {db = db, table = "regions", tracker = SOME tracker},
                   on = ["dept"],
                   how = V3.Inner
                 }
              |> V3.filter (E.col "salary" >~ E.real 150.0)
              |> V3.groupBy ["region"] [
                   A.count "cnt",
                   A.sum ("sum_sal", E.col "salary")
                 ]
              |> V3.sort [("sum_sal", V3.Desc)]
              |> V3.limit 10
            val optQ = V3.optimize q
            val resOpt = V3.collect q
            val fetchedOpt = SqliteBridge.fetchedRows tracker
            val () = SqliteBridge.resetCounter tracker
            val resUnopt = V3.collectUnoptimized q
            val fetchedUnopt = SqliteBridge.fetchedRows tracker
          in
            Expect.that ("pushed-down rows fetched <= 10 (got " ^ Int.toString fetchedOpt ^ ")",
              fetchedOpt <= 10 andalso fetchedOpt > 0);
            Expect.that ("unoptimized fetched >= 10000", fetchedUnopt >= 10000);
            Expect.that ("optimized plan is a single SqliteScan",
              case optQ of V3Plan.SqliteScan _ => true | _ => false);
            assertDfEq ("UC12b pushed SQL matches unoptimized", resUnopt, resOpt, true)
          end)),

      Test.it "hybrid SQL + local SML UDF predicate splits cleanly" (fn () =>
        Sqlite.withMemory (fn db =>
          let
            val () = Sqlite.exec (db, "CREATE TABLE items (id INTEGER, tag TEXT, price REAL);")
            val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn db' =>
              Sqlite.withStmt (db', "INSERT INTO items VALUES (?, ?, ?)") (fn st =>
                let
                  fun ins i =
                    if i > 100 then ()
                    else
                      (Sqlite.reset st;
                       Sqlite.bindInt (st, 1, i);
                       Sqlite.bindText (st, 2, if i mod 2 = 0 then "even" else "odd");
                       Sqlite.bindReal (st, 3, Real.fromInt i);
                       ignore (Sqlite.step st);
                       ins (i + 1))
                in
                  ins 1
                end))
            val tracker = SqliteBridge.newCounter ()
            val isPrimeMod7Udf =
              E.udf {
                name = "mod7_eq_3",
                retTy = V3Col.TBool,
                fnVal = fn [V3Col.SInt n] => V3Col.SBool (n mod 7 = 3)
                         | _ => V3Col.SBool false
              } [E.col "id"]
            val q =
              V3.fromSqliteTable {db = db, table = "items", tracker = SOME tracker}
              |> V3.filter ((E.col "price" >~ E.real 80.0) &&~ isPrimeMod7Udf)
            val resOpt = V3.collect q
            val fetchedOpt = SqliteBridge.fetchedRows tracker
            val () = SqliteBridge.resetCounter tracker
            val resUnopt = V3.collectUnoptimized q
          in
            Expect.eq Int.toString ("SQL predicate pushed, only 20 rows fetched", 20, fn () => fetchedOpt);
            assertDfEq ("hybrid SQL+UDF matches unoptimized", resUnopt, resOpt, true)
          end)),

      Test.it "SqliteScan LEFT JOIN preserves right filter in ON clause (not outer WHERE)" (fn () =>
        Sqlite.withMemory (fn db =>
          let
            val () = Sqlite.exec (db,
              "CREATE TABLE l_tbl (id INTEGER PRIMARY KEY, dept TEXT);"
              ^ "CREATE TABLE r_tbl (dept TEXT PRIMARY KEY, active INTEGER, tag TEXT);"
              ^ "INSERT INTO l_tbl VALUES (1, 'eng'), (2, 'sales'), (3, 'ops');"
              ^ "INSERT INTO r_tbl VALUES ('eng', 1, 'E'), ('sales', 0, 'S');")
            val tracker = SqliteBridge.newCounter ()
            val q1 =
              V3.fromSqliteTable {db = db, table = "l_tbl", tracker = SOME tracker}
              |> V3.join {
                   right = V3.fromSqliteTable {db = db, table = "r_tbl", tracker = SOME tracker}
                           |> V3.filter (E.col "active" =~ E.int 1),
                   on = ["dept"],
                   how = V3.Left
                 }
              |> V3.sort [("id", V3.Asc)]
            val optQ1 = V3.optimize q1
            val resOpt1 = V3.collect q1
            val resUnopt1 = V3.collectUnoptimized q1
            val q2 =
              V3.fromSqliteTable {db = db, table = "l_tbl", tracker = SOME tracker}
              |> V3.join {
                   right = V3.fromSqliteTable {db = db, table = "r_tbl", tracker = SOME tracker}
                           |> V3.filter (E.col "dept" <>~ E.str "sales"),
                   on = ["dept"],
                   how = V3.Left
                 }
              |> V3.sort [("id", V3.Asc)]
            val resOpt2 = V3.collect q2
            val resUnopt2 = V3.collectUnoptimized q2
          in
            Expect.that ("LEFT JOIN pushed into single SqliteScan without outer WHERE",
              containsSubstr ("LEFT JOIN", V3Plan.toString optQ1) andalso
              not (containsSubstr (" WHERE ", V3Plan.toString optQ1)));
            Expect.eq Int.toString ("all 3 left rows preserved", 3, fn () => V3.nrows resOpt1);
            Expect.that ("id=2 sales row has NULL tag", scEq (V3.cell (resOpt1, 1, "tag"), V3Col.SNull));
            assertDfEq ("LEFT JOIN right non-key filter matches unoptimized", resUnopt1, resOpt1, true);
            assertDfEq ("LEFT JOIN right key filter matches unoptimized", resUnopt2, resOpt2, true)
          end))
    ]

  (* ---- 5. Window, AsofJoin, Pivot, Melt, Explode, FillMissing, Describe & Bridges ---- *)

  val dfFeatureTests =
    Test.describe "DataFrameOps" [
      Test.it "partitioned window functions preserve input row order" (fn () =>
        let
          val df = V3.fromColumns [
            V3Col.fromStrVec ("sym", Vector.fromList ["A", "B", "A", "A", "B"]),
            V3Col.fromIntVec ("t", Vector.fromList [2, 1, 1, 3, 2]),
            V3Col.fromRealVec ("px", RealVector.fromList [20.0, 100.0, 10.0, 30.0, 110.0])
          ]
          val w =
            df
            |> V3.lazy
            |> V3.window {
                 partitionBy = ["sym"],
                 orderBy = [("t", V3.Asc)],
                 specs = [
                   {outName = "rn", winOp = V3.WinRowNumber},
                   {outName = "lag_px", winOp = V3.WinLag {col = "px", offset = 1, default = NONE}},
                   {outName = "roll2_mean", winOp = V3.WinRollingMean {col = "px", window = 2, minPeriods = 1}},
                   {outName = "cum_px", winOp = V3.WinCumSum "px"}
                 ]
               }
            |> V3.collect
        in
          (* Row 0 is (A, t=2, px=20.0): rn=2, lag=10.0, roll2=(10+20)/2=15.0, cum=30.0 *)
          Expect.that ("row 0 rn=2", scEq (V3.cell (w, 0, "rn"), V3Col.SInt 2));
          Expect.that ("row 0 lag_px=10.0", scEq (V3.cell (w, 0, "lag_px"), V3Col.SReal 10.0));
          Expect.that ("row 0 roll2_mean=15.0", scEq (V3.cell (w, 0, "roll2_mean"), V3Col.SReal 15.0));
          Expect.that ("row 0 cum_px=30.0", scEq (V3.cell (w, 0, "cum_px"), V3Col.SReal 30.0));
          (* Row 2 is (A, t=1, px=10.0): rn=1, lag=NULL *)
          Expect.that ("row 2 rn=1", scEq (V3.cell (w, 2, "rn"), V3Col.SInt 1));
          Expect.that ("row 2 lag_px=NULL", scEq (V3.cell (w, 2, "lag_px"), V3Col.SNull))
        end),

      Test.it "asofJoin backward and tolerance" (fn () =>
        let
          val trades = V3.fromColumns [
            V3Col.fromStrVec ("sym", Vector.fromList ["AAPL", "AAPL", "MSFT"]),
            V3Col.fromIntVec ("ts", Vector.fromList [100, 115, 105]),
            V3Col.fromIntVec ("qty", Vector.fromList [10, 20, 30])
          ]
          val quotes = V3.fromColumns [
            V3Col.fromStrVec ("sym", Vector.fromList ["AAPL", "AAPL", "MSFT"]),
            V3Col.fromIntVec ("ts", Vector.fromList [98, 105, 90]),
            V3Col.fromRealVec ("bid", RealVector.fromList [150.0, 151.0, 300.0])
          ]
          val res =
            trades
            |> V3.asofJoinDf {
                 right = quotes, by = ["sym"],
                 leftOn = "ts", rightOn = "ts",
                 direction = V3.Backward,
                 tolerance = SOME (V3Expr.LInt 10),
                 suffix = "_q"
               }
        in
          Expect.that ("AAPL ts=100 -> quote ts=98 (diff 2 <= 10)",
            scEq (V3.cell (res, 0, "bid"), V3Col.SReal 150.0));
          Expect.that ("AAPL ts=115 -> quote ts=105 (diff 10 <= 10)",
            scEq (V3.cell (res, 1, "bid"), V3Col.SReal 151.0));
          Expect.that ("MSFT ts=105 -> quote ts=90 (diff 15 > 10 -> NULL)",
            scEq (V3.cell (res, 2, "bid"), V3Col.SNull))
        end),

      Test.it "pivot, melt, explode + collect, fillMissing, describe, CSV/JSON/TableFmt" (fn () =>
        let
          val longDf = V3.fromColumns [
            V3Col.fromStrVec ("day", Vector.fromList ["Mon", "Mon", "Tue"]),
            V3Col.fromStrVec ("ticker", Vector.fromList ["AAPL", "MSFT", "AAPL"]),
            V3Col.fromRealVec ("px", RealVector.fromList [100.0, 200.0, 105.0])
          ]
          val wide = V3.pivotDf {index = ["day"], columns = "ticker", values = "px", agg = "sum"} longDf
          val melted = V3.meltDf {idVars = ["day"], valueVars = NONE, varName = "ticker", valueName = "px"} wide
          val tagsDf = V3.fromColumns [
            V3Col.fromIntVec ("id", Vector.fromList [1, 2]),
            V3Col.fromListOpts ("tags", [
              SOME (V3Col.StrVec (Vector.fromList ["sml", "fp"])),
              SOME (V3Col.StrVec (Vector.fromList []))
            ])
          ]
          val exploded = V3.explodeDf "tags" tagsDf
          val groupedTags = V3.groupByDf ["id"] [A.collect ("tags", E.col "tags")] exploded
          val filled =
            V3.fromColumns [
              V3Col.fromStrVec ("g", Vector.fromList ["a", "a", "b"]),
              V3Col.fromRealOpts ("x", [SOME 10.0, NONE, SOME 30.0])
            ]
            |> V3.fillMissing (V3.FillGroupMean ["g"]) ["x"]
          val desc = V3.describe longDf
          val csvRound = V3.fromCsvString Csv.defaultConfig (V3.toCsvString Csv.defaultConfig longDf)
          val jsonRound = V3.fromJsonTable (V3.toJsonTable longDf)
          val tblTxt = V3.showTable TableFmt.asciiConfig (SOME "Wide") wide
        in
          Expect.eq Int.toString ("pivot rows", 2, fn () => V3.nrows wide);
          Expect.that ("pivot AAPL col", scEq (V3.cell (wide, 0, "AAPL"), V3Col.SReal 100.0));
          Expect.that ("pivot Tue MSFT is NULL", scEq (V3.cell (wide, 1, "MSFT"), V3Col.SNull));
          Expect.eq Int.toString ("melt rows", 4, fn () => V3.nrows melted);
          Expect.eq Int.toString ("explode rows (2 + 1 null)", 3, fn () => V3.nrows exploded);
          Expect.that ("explode empty list emits NULL",
            scEq (V3.cell (exploded, 2, "tags"), V3Col.SNull));
          Expect.eq Int.toString ("collect regroups to 2 ids", 2, fn () => V3.nrows groupedTags);
          Expect.that ("FillGroupMean fills group a mean 10.0",
            scEq (V3.cell (filled, 1, "x"), V3Col.SReal 10.0));
          Expect.eq Int.toString ("describe has 3 column rows", 3, fn () => V3.nrows desc);
          assertDfEq ("CSV round-trip", longDf, csvRound, true);
          assertDfEq ("JSON round-trip", longDf, jsonRound, true);
          Expect.that ("TableFmt renders", String.size tblTxt > 20)
        end)
    ]

  (* ---- 6. QuickCheck Randomized Query-Tree Optimizer Equivalence ---- *)

  datatype rand_q =
      QBase of int
    | QFilter of rand_q * int
    | QProject of rand_q * int
    | QWithCol of rand_q * int
    | QJoin of rand_q * rand_q * int
    | QGroup of rand_q * int
    | QSort of rand_q * int
    | QLimit of rand_q * int
    | QDistinct of rand_q * int

  fun randQGen (depth : int) : rand_q Gen.gen =
    let
      val opTag = Gen.intRange (0, 7)
    in
      if depth <= 0 then
        Gen.map QBase (Gen.intRange (0, 2))
      else
        Gen.bind opTag (fn tag =>
          case tag of
            0 => Gen.map2 (fn (q, s) => QFilter (q, s)) (randQGen (depth - 1), Gen.intRange (0, 7))
          | 1 => Gen.map2 (fn (q, s) => QProject (q, s)) (randQGen (depth - 1), Gen.intRange (0, 2))
          | 2 => Gen.map2 (fn (q, s) => QWithCol (q, s)) (randQGen (depth - 1), Gen.intRange (0, 2))
          | 3 => Gen.map2 (fn ((l, r), s) => QJoin (l, r, s))
                   (Gen.pair (randQGen (depth - 1), randQGen (depth - 1)), Gen.intRange (0, 3))
          | 4 => Gen.map2 (fn (q, s) => QGroup (q, s)) (randQGen (depth - 1), Gen.intRange (0, 2))
          | 5 => Gen.map2 (fn (q, s) => QSort (q, s)) (randQGen (depth - 1), Gen.intRange (0, 2))
          | 6 => Gen.map2 (fn (q, s) => QLimit (q, s)) (randQGen (depth - 1), Gen.intRange (1, 5))
          | _ => Gen.map2 (fn (q, s) => QDistinct (q, s)) (randQGen (depth - 1), Gen.intRange (0, 1)))
    end

  fun showRandQ (q : rand_q) : string =
    case q of
      QBase k => "Base(" ^ Int.toString k ^ ")"
    | QFilter (sub, s) => "Filter(" ^ showRandQ sub ^ ", " ^ Int.toString s ^ ")"
    | QProject (sub, s) => "Project(" ^ showRandQ sub ^ ", " ^ Int.toString s ^ ")"
    | QWithCol (sub, s) => "WithCol(" ^ showRandQ sub ^ ", " ^ Int.toString s ^ ")"
    | QJoin (l, r, s) => "Join(" ^ showRandQ l ^ ", " ^ showRandQ r ^ ", " ^ Int.toString s ^ ")"
    | QGroup (sub, s) => "Group(" ^ showRandQ sub ^ ", " ^ Int.toString s ^ ")"
    | QSort (sub, s) => "Sort(" ^ showRandQ sub ^ ", " ^ Int.toString s ^ ")"
    | QLimit (sub, s) => "Limit(" ^ showRandQ sub ^ ", " ^ Int.toString s ^ ")"
    | QDistinct (sub, s) => "Distinct(" ^ showRandQ sub ^ ", " ^ Int.toString s ^ ")"

  val randQArb : rand_q Arb.arb = {
    gen = randQGen 3,
    show = showRandQ,
    co = fn _ => 0w0,
    eq = NONE
  }

  (* Every intermediate query preserves columns ("k", "grp", "v") so arbitrary trees compose! *)
  fun compileRandQ (q : rand_q) : V3.plan =
    let
      fun baseDf 0 =
            V3.fromColumns [
              V3Col.fromIntOpts ("k", [SOME 1, SOME 2, SOME 2, NONE, SOME 3, SOME 1]),
              V3Col.fromStrVec ("grp", Vector.fromList ["a", "b", "a", "b", "a", "c"]),
              V3Col.fromRealOpts ("v", [SOME 10.0, SOME 20.0, NONE, SOME 5.0, SOME (~0.0), SOME 30.0])
            ]
        | baseDf 1 =
            V3.fromColumns [
              V3Col.fromIntOpts ("k", [SOME 2, SOME 3, SOME 4, NONE]),
              V3Col.fromStrVec ("grp", Vector.fromList ["a", "c", "b", "a"]),
              V3Col.fromRealOpts ("v", [SOME 2.0, SOME 4.0, NONE, SOME 8.0])
            ]
        | baseDf _ =
            V3.fromColumns [
              V3Col.fromIntOpts ("k", [SOME 1, SOME 3, SOME 2]),
              V3Col.fromStrVec ("grp", Vector.fromList ["b", "a", "c"]),
              V3Col.fromRealOpts ("v", [SOME 1.5, SOME 2.5, SOME 3.5])
            ]
      fun mkPred 0 = E.col "v" >~ E.real 5.0
        | mkPred 1 = E.eqMissing (E.col "k", E.int 2)
        | mkPred 2 = !~ (E.col "grp" =~ E.str "c")
        | mkPred 3 = E.not3 (E.eq3 (E.col "v", E.null))
        | mkPred 4 = (E.col "v" >~ E.real 1.0) &&~ (E.col "grp" =~ E.str "a")
        | mkPred 5 = E.and3 (E.col "v" >~ E.real 1.0, E.isNotNull (E.col "k"))
        | mkPred 6 = E.udf {
            name = "k_odd",
            retTy = V3Col.TBool,
            fnVal = fn [V3Col.SInt x] => V3Col.SBool (x mod 2 = 1) | _ => V3Col.SBool false
          } [E.col "k"]
        | mkPred _ = E.isNotNull (E.col "v")
    in
      case q of
        QBase k => V3.lazy (baseDf k)
      | QFilter (sub, s) => compileRandQ sub |> V3.filter (mkPred s)
      | QProject (sub, s) =>
          (case s of
             0 => compileRandQ sub |> V3.select ["k", "grp", "v"]
           | 1 => compileRandQ sub |> V3.project [
                    ("k", E.col "k"),
                    ("grp", E.col "grp"),
                    ("v", E.fillNull (E.col "v", E.real 0.0) +~ E.real 1.0)
                  ]
           | _ => compileRandQ sub |> V3.project [
                    ("k", E.col "k"),
                    ("grp", E.col "grp"),
                    ("v", E.col "v" *~ E.real 2.0)
                  ])
      | QWithCol (sub, s) =>
          (case s of
             0 => compileRandQ sub |> V3.withColumn ("v", E.col "v" +~ E.real 1.0)
           | 1 => compileRandQ sub |> V3.withColumn ("tmp", E.col "v" *~ E.real 0.5)
           | _ => compileRandQ sub |> V3.withColumn ("v", E.fillNull (E.col "v", E.real 0.0)))
      | QJoin (l, r, s) =>
          let
            val how =
              case s of
                0 => V3.Inner
              | 1 => V3.Left
              | 2 => V3.Semi
              | _ => V3.Anti
          in
            compileRandQ l
            |> V3.join {right = compileRandQ r, on = ["k"], how = how}
            |> V3.select ["k", "grp", "v"]
          end
      | QGroup (sub, s) =>
          let val maintainOrd = (s = 0)
          in
            if maintainOrd then
              compileRandQ sub
              |> V3.groupByOrdered ["k", "grp"] [A.sum ("v", E.col "v")]
            else
              compileRandQ sub
              |> V3.groupBy ["k", "grp"] [A.sum ("v", E.col "v")]
              |> V3.sort [("k", V3.Asc), ("grp", V3.Asc)]
          end
      | QSort (sub, s) =>
          (case s of
             0 => compileRandQ sub |> V3.sort [("k", V3.Asc), ("grp", V3.Asc), ("v", V3.Asc)]
           | 1 => compileRandQ sub |> V3.sort [("v", V3.Desc), ("k", V3.Asc), ("grp", V3.Asc)]
           | _ => compileRandQ sub |> V3.sort [("grp", V3.Asc), ("k", V3.Desc), ("v", V3.Asc)])
      | QLimit (sub, s) => compileRandQ sub |> V3.limit s
      | QDistinct (sub, s) =>
          compileRandQ sub |> V3.dropDuplicates {subset = NONE, keepFirst = (s = 0)}
    end

  val quickcheckOptTests =
    Test.describe "OptimizerQuickCheck" [
      Test.property "collect (optimize plan) == collectUnoptimized plan across randomized query trees" (fn () =>
        Prop.forAll randQArb (fn rq =>
          let
            val p = compileRandQ rq
            val unopt = V3.collectUnoptimized p
            val opt = V3.collect p
          in
            Prop.holds (canonicalEqual (unopt, opt, true))
          end))
    ]

  val allTests =
    Test.describe "M4_V3" [
      colTests,
      missingAndBagTests,
      optimizerTests,
      sqlitePushdownTests,
      dfFeatureTests,
      quickcheckOptTests
    ]
end

val () = Suite.main V3Tests.allTests
