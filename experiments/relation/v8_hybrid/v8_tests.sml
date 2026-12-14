(* v8_tests.sml -- Comprehensive Unit, Pushdown, Scaling & Property Suite for V8 *)

structure V8Tests =
struct
  structure C = V8.Col
  structure E = V8.Expr
  structure A = V8.Agg
  structure O = V8.Order
  structure W = V8.Win
  structure R = V8.Record

  infix 1 |>
  fun x |> f = V8.pipe (x, f)

  (* Custom ADT simulating UC8 RealBall / symbolic Term *)
  datatype term =
      TVar of string
    | TConst of int
    | TAdd of term * term

  fun termCmp (a : term, b : term) : order =
    case (a, b) of
      (TVar x, TVar y) => String.compare (x, y)
    | (TVar _, _) => LESS
    | (_, TVar _) => GREATER
    | (TConst x, TConst y) => Int.compare (x, y)
    | (TConst _, _) => LESS
    | (_, TConst _) => GREATER
    | (TAdd (a1, a2), TAdd (b1, b2)) =>
        case termCmp (a1, b1) of
          EQUAL => termCmp (a2, b2)
        | ord => ord

  fun termHash (t : term) : word =
    case t of
      TVar s => V8Col.mixHash (0w11, #hash OrdHash.string s)
    | TConst n => V8Col.mixHash (0w23, V8Col.hashIntRaw n)
    | TAdd (a, b) => V8Col.mixHash (termHash a, termHash b)

  fun termShow (t : term) : string =
    case t of
      TVar s => s
    | TConst n => Int.toString n
    | TAdd (a, b) => "(" ^ termShow a ^ "+" ^ termShow b ^ ")"

  val termOrdHash : term OrdHash.t = {
    compare = termCmp,
    hash = termHash,
    show = termShow
  }

  val realApprox : real * real -> bool =
    fn (a, b) => Real.abs (a - b) <= 1.0E~6

  (* 1. Columnar storage, null bitmaps, dict strings, and open custom ADT witnesses *)
  fun testCols () =
    let
      val ci = C.int "i"
      val ci64 = C.int64 "i64"
      val cr = C.real "r"
      val cb = C.bool "b"
      val cs = C.string "s"
      val cd = C.date "d"
      val cq = C.rational "q"
      val cterm = C.customTyped {name = "term", typeName = "Term", ordHash = termOrdHash}

      val d1 = CivilDate.fromYmd {year = 2025, month = 1, day = 15}
      val d2 = CivilDate.fromYmd {year = 2025, month = 6, day = 30}
      val q1 = Rational.fromInt 1
      val q2 = Rational.make (IntInf.fromInt 3, IntInf.fromInt 2)
      val t1 = TVar "x"
      val t2 = TAdd (TVar "x", TConst 1)

      val cI = C.fromOptList ci [SOME 10, NONE, SOME 30]
      val cI64 = C.fromList ci64 [Int64.fromInt 100, Int64.fromInt 200, Int64.fromInt 300]
      val cR = C.fromOptList cr [SOME 1.5, SOME 2.5, NONE]
      val cB = C.fromOptList cb [SOME true, NONE, SOME false]
      val cS = C.fromList cs (List.tabulate (32, fn k => if k mod 2 = 0 then "even" else "odd"))
      val cD = C.fromList cd [d1, d2, d1]
      val cQ = C.fromList cq [q1, q2, q1]
      val cT = C.fromOptList cterm [SOME t1, NONE, SOME t2]
    in
      Expect.eq Int.toString ("i nullCount", 1, fn () => C.nullCount cI);
      Expect.eq Int.toString ("i[2]", 30, fn () => C.get ci (cI, 2));
      Expect.that ("i[1] is null", C.isNullAt (cI, 1));
      Expect.eq Int64.toString ("i64[1]", Int64.fromInt 200, fn () => C.get ci64 (cI64, 1));
      Expect.equal (realApprox, Real.toString) ("r[1]", 2.5, fn () => C.get cr (cR, 1));
      Expect.that ("r[2] null", C.isNullAt (cR, 2));
      Expect.that ("b[0]", C.get cb (cB, 0) = true);
      Expect.that ("b[2]", C.get cb (cB, 2) = false);
      Expect.that ("s dict-encoded len", C.dataLen cS = 32 andalso C.get cs (cS, 5) = "odd");
      Expect.that ("date[1]", CivilDate.compare (C.get cd (cD, 1), d2) = EQUAL);
      Expect.that ("rational[1]", Rational.compare (C.get cq (cQ, 1), q2) = EQUAL);
      Expect.that ("custom term[2]", termCmp (C.get cterm (cT, 2), t2) = EQUAL);
      Expect.raises ("custom wrong witness", fn V8.TypeMismatch _ => true | _ => false,
        fn () => C.get (C.customTyped {name = "term", typeName = "Other", ordHash = termOrdHash}) (cT, 0));
      Expect.raises ("null unwrap throws", fn V8.NullValue _ => true | _ => false,
        fn () => C.get cterm (cT, 1))
    end

  (* 2. Expressions (2VL & 3VL), Ops, closures, and type safety *)
  fun testExprs () =
    let
      val cId = C.int "id"
      val cX = C.real "x"
      val cY = C.real "y"
      val cS = C.string "tag"
      val cOut = C.real "z"
      val cFlag = C.bool "flag"
      val rel = V8.fromColumns [
        C.fromList cId [1, 2, 3, 4],
        C.fromOptList cX [SOME 10.0, NONE, SOME 30.0, SOME 40.0],
        C.fromList cY [2.0, 5.0, 10.0, 4.0],
        C.fromList cS ["alpha", "beta", "alphabet", "gamma"]
      ]
      val r1 =
        rel
        |> (fn r => V8.extend (cOut, E.Ops.+~ (E.coalesce (E.col cX, E.litReal 0.0), E.col cY)) r)
        |> (fn r => V8.extend (cFlag, E.and3 (E.gt3 (E.col cX, E.litReal 5.0), E.strContains (E.col cS, "alph"))) r)
      val zs = V8.getCol cOut r1
      val flags = V8.getColOpt cFlag r1
      val filtered = V8.filter (E.isTrue (E.col cFlag)) r1

      (* fillMissing across string, int, real, bool, and custom columns + coalesce/ifThenElse with lit *)
      val cOptS = C.string "opt_s"
      val cOptI = C.int "opt_i"
      val cOptB = C.bool "opt_b"
      val cOptT = C.customTyped {name = "opt_t", typeName = "Term", ordHash = termOrdHash}
      val cLitCoal = C.string "lit_coal"
      val cNullFirst = C.string "null_first"
      val cIfLit = C.string "if_lit"
      val missingRel = V8.fromColumns [
        C.fromOptList cOptS [SOME "ok", NONE],
        C.fromOptList cOptI [NONE, SOME 7],
        C.fromOptList cX [SOME 1.5, NONE],
        C.fromOptList cOptB [NONE, SOME true],
        C.fromOptList cOptT [SOME (TVar "a"), NONE]
      ]
      val filled =
        missingRel
        |> V8.fillMissing (cOptS, "fallback")
        |> V8.fillMissing (cOptI, 99)
        |> V8.fillMissing (cX, 0.0)
        |> V8.fillMissing (cOptB, false)
        |> V8.fillMissing (cOptT, TConst 0)
        |> (fn r => V8.extend (cLitCoal, E.coalesce (E.col cOptS, E.lit "lit_def")) r)
        |> (fn r => V8.extend (cNullFirst, E.coalesce (E.litNull (), E.col cOptS)) r)
        |> (fn r => V8.extend (cIfLit, E.ifThenElse (E.eq (E.col cOptI, E.litInt 99), E.col cOptS, E.litTyped (OrdHash.string, "else_str"))) r)
    in
      Expect.equal (realApprox, Real.toString) ("z[1] coalesced", 5.0, fn () => Vector.sub (zs, 1));
      Expect.equal (realApprox, Real.toString) ("z[2]", 40.0, fn () => Vector.sub (zs, 2));
      Expect.that ("3VL NULL && false => false or NULL; row 0 true", Vector.sub (flags, 0) = SOME true);
      Expect.that ("3VL row 1 (NULL > 5) && false => SOME false", Vector.sub (flags, 1) = SOME false);
      Expect.eq Int.toString ("filtered count", 2, fn () => V8.nrows filtered);
      Expect.eq Int.toString ("filtered ids", 1, fn () => Vector.sub (V8.getCol cId filtered, 0));
      Expect.eq String.toString ("fillMissing string[1]", "fallback", fn () => Vector.sub (V8.getCol cOptS filled, 1));
      Expect.eq Int.toString ("fillMissing int[0]", 99, fn () => Vector.sub (V8.getCol cOptI filled, 0));
      Expect.equal (realApprox, Real.toString) ("fillMissing real[1]", 0.0, fn () => Vector.sub (V8.getCol cX filled, 1));
      Expect.that ("fillMissing bool[0]", Vector.sub (V8.getCol cOptB filled, 0) = false);
      Expect.that ("fillMissing custom[1]", termCmp (Vector.sub (V8.getCol cOptT filled, 1), TConst 0) = EQUAL);
      Expect.eq String.toString ("coalesce with lit", "fallback", fn () => Vector.sub (V8.getCol cLitCoal filled, 1));
      Expect.eq String.toString ("coalesce litNull first", "ok", fn () => Vector.sub (V8.getCol cNullFirst filled, 0));
      Expect.eq String.toString ("ifThenElse litTyped[0]", "ok", fn () => Vector.sub (V8.getCol cIfLit filled, 0));
      Expect.eq String.toString ("ifThenElse litTyped[1]", "else_str", fn () => Vector.sub (V8.getCol cIfLit filled, 1))
    end

  (* 3. Keys, KeyConflict, NaNKey, Darwen FdSet propagation & BCNF normalization *)
  fun testFdsAndBcnf () =
    let
      val cEmp = C.int "emp"
      val cDept = C.string "dept"
      val cMgr = C.string "mgr"
      val cSal = C.real "sal"
      val rBase = V8.fromColumnsWithKey [C.any cEmp] [
        C.fromList cEmp [1, 2, 3],
        C.fromList cDept ["eng", "eng", "sales"],
        C.fromList cMgr ["Alice", "Alice", "Bob"],
        C.fromList cSal [100.0, 120.0, 90.0]
      ]
      (* Add FD dept -> mgr so relation is NOT in BCNF *)
      val fdDeptMgr : FdSet.fd = {
        lhs = FdSet.setFromList ["dept"],
        rhs = FdSet.setFromList ["mgr"]
      }
      val mergedFds = FdSet.fromList (FdSet.toList (V8.fds rBase) @ [fdDeptMgr])
      val rWithFd = V8.withFds mergedFds rBase
      val bcnfDecomp = V8.bcnfNormalize rWithFd

      (* Duplicate key triggers KeyConflict *)
      val dupCols = [C.fromList cEmp [1, 1], C.fromList cDept ["a", "b"]]
      (* NaN key triggers NaNKey *)
      val cRk = C.real "rk"
      val nanVal = 0.0 / 0.0
      val nanCols = [C.fromList cRk [1.0, nanVal]]
    in
      Expect.raises ("KeyConflict", fn V8.KeyConflict _ => true | _ => false,
        fn () => V8.fromColumnsWithKey [C.any cEmp] dupCols);
      Expect.raises ("NaNKey", fn V8.NaNKey _ => true | _ => false,
        fn () => V8.fromColumnsWithKey [C.any cRk] nanCols);
      Expect.that ("rWithFd not BCNF before normalize",
        not (FdSet.isBcnf {universe = FdSet.setFromList (V8.colNames rWithFd), fds = V8.fds rWithFd}));
      Expect.eq Int.toString ("bcnf decomposed into 2 relations", 2, fn () => List.length bcnfDecomp);
      Expect.that ("all BCNF components satisfy isBcnf",
        List.all (fn p => FdSet.isBcnf {universe = FdSet.setFromList (V8.colNames p), fds = V8.fds p}) bcnfDecomp);
      (* Natural join of BCNF components reconstructs all 3 rows *)
      Expect.eq Int.toString ("lossless join reconstructs 3 rows", 3,
        fn () => V8.nrows (V8.equijoin [C.any cDept] (List.nth (bcnfDecomp, 0), List.nth (bcnfDecomp, 1))))
    end

  (* 4. Relational algebra: joins, divide, set ops, groupBy *)
  fun testRelAlg () =
    let
      val cId = C.int "id"
      val cTag = C.string "tag"
      val cAmt = C.real "amt"
      val cSumAmt = C.real "sum_amt"
      val cCnt = C.int "cnt"
      val cSid = C.string "sid"
      val cSkill = C.string "skill"

      val left = V8.fromColumns [
        C.fromList cId [1, 2, 3, 2],
        C.fromList cTag ["a", "b", "c", "b2"],
        C.fromList cAmt [10.0, 20.0, 30.0, 5.0]
      ]
      val right = V8.fromColumns [
        C.fromList cId [2, 3, 4],
        C.fromList cTag ["x", "y", "z"]
      ]

      val jInner = V8.equijoin [C.any cId] (left, right)
      val jLeft = V8.leftJoin [C.any cId] (left, right)
      val jRight = V8.rightJoin [C.any cId] (left, right)
      val jFull = V8.fullJoin [C.any cId] (left, right)
      val jSemi = V8.semijoin [C.any cId] (left, right)
      val jAnti = V8.antijoin [C.any cId] (left, right)
      val grp = V8.groupBy [C.any cId] [A.sum (cSumAmt, cAmt), A.count cCnt] left

      (* Relational division: students who took ALL required skills *)
      val took = V8.fromColumns [
        C.fromList cSid ["alice", "alice", "alice", "bob", "carol", "carol"],
        C.fromList cSkill ["sql", "sml", "c", "sql", "sql", "sml"]
      ]
      val req = V8.fromColumns [C.fromList cSkill ["sql", "sml"]]
      val divRes = V8.divide (took, req)

      (* Set ops *)
      val s1 = V8.fromColumns [C.fromList cId [1, 2, 2, 3]]
      val s2 = V8.fromColumns [C.fromList cId [2, 3, 4]]
      val uAll = V8.unionAll (s1, s2)
      val uSet = V8.union (s1, s2)
      val inter = V8.intersect (s1, s2)
      val diff = V8.difference (s1, s2)
    in
      Expect.eq Int.toString ("inner join rows", 3, fn () => V8.nrows jInner);
      Expect.eq Int.toString ("left join rows", 4, fn () => V8.nrows jLeft);
      Expect.eq Int.toString ("right join rows", 4, fn () => V8.nrows jRight);
      Expect.eq Int.toString ("full join rows", 5, fn () => V8.nrows jFull);
      Expect.eq Int.toString ("semi join rows", 3, fn () => V8.nrows jSemi);
      Expect.eq Int.toString ("anti join rows", 1, fn () => V8.nrows jAnti);
      Expect.eq Int.toString ("groupBy groups", 3, fn () => V8.nrows grp);
      Expect.eq Int.toString ("divide qualified students", 2, fn () => V8.nrows divRes);
      Expect.eq Int.toString ("unionAll", 7, fn () => V8.nrows uAll);
      Expect.eq Int.toString ("union", 4, fn () => V8.nrows uSet);
      Expect.eq Int.toString ("intersect", 2, fn () => V8.nrows inter);
      Expect.eq Int.toString ("difference", 1, fn () => V8.nrows diff);
      Expect.eq Int.toString ("difference val", 1, fn () => Vector.sub (V8.getCol cId diff, 0))
    end

  (* 5. Lazy plan optimizer, explain, and FULL SQLite filter+join+limit pushdown (100k facts) *)
  fun testSqlitePushdownAndHybrid () =
    let
      val dbPath = "/tmp/v8_test_100k.db"
      val () = (OS.FileSys.remove dbPath) handle OS.SysErr _ => ()
      val db = Sqlite.openDb dbPath
      val () = Sqlite.exec (db,
        "CREATE TABLE dims (dim_id INTEGER PRIMARY KEY, dim_cat TEXT, weight REAL);" ^
        "CREATE TABLE facts (id INTEGER PRIMARY KEY, dim_id INTEGER, amount REAL, tag TEXT);")
      val () = Sqlite.exec (db, "BEGIN")
      val () = Sqlite.withStmt (db, "INSERT INTO dims VALUES (?, ?, ?)") (fn st =>
        let
          fun go i =
            if i > 500 then ()
            else
              let
                val cat = if i mod 7 = 0 then "Hardware" else "Other"
                val wt = Real.fromInt (i mod 10) * 1.5
              in
                Sqlite.reset st;
                Sqlite.bindAll (st, [SqliteValue.Int (Int64.fromInt i), SqliteValue.Text cat, SqliteValue.Real wt]);
                ignore (Sqlite.step st);
                go (i + 1)
              end
        in
          go 1
        end)
      val () = Sqlite.exec (db, "COMMIT")
      val () = Sqlite.exec (db, "BEGIN")
      val () = Sqlite.withStmt (db, "INSERT INTO facts VALUES (?, ?, ?, ?)") (fn st =>
        let
          fun go i =
            if i > 100000 then ()
            else
              let
                val did = ((i - 1) mod 500) + 1
                val amt = Real.fromInt (i mod 100)
                val tag = "t" ^ Int.toString (i mod 7)
              in
                Sqlite.reset st;
                Sqlite.bindAll (st, [
                  SqliteValue.Int (Int64.fromInt i),
                  SqliteValue.Int (Int64.fromInt did),
                  SqliteValue.Real amt,
                  SqliteValue.Text tag
                ]);
                ignore (Sqlite.step st);
                go (i + 1)
              end
        in
          go 1
        end)
      val () = Sqlite.exec (db, "COMMIT")

      val cId = C.int "id"
      val cDimId = C.int "dim_id"
      val cAmt = C.real "amount"
      val cTag = C.string "tag"
      val cCat = C.string "dim_cat"
      val cWt = C.real "weight"

      val facts = V8.scanSqlite (db, "facts", [C.any cId, C.any cDimId, C.any cAmt, C.any cTag])
      val dims = V8.scanSqlite (db, "dims", [C.any cDimId, C.any cCat, C.any cWt])

      (* uc12b_pushdown: filter + projection + limit => <= 10 rows fetched out of 100,000 *)
      val qPush =
        facts
        |> V8.filter (E.gt (E.col cAmt, E.litReal 80.0))
        |> V8.project [C.any cId, C.any cAmt]
        |> V8.limit 10
      val explPush = V8.explain qPush
      val nrPush = V8.nrows qPush
      val telPush = V8.lastTelemetry qPush

      (* uc12b_hybrid: SML closure UDF + SQL predicates across JOIN on same DB *)
      fun tagOrRoundMod3 (t, amt) =
        t = "t2" orelse (Real.round amt) mod 3 = 0
      val udfPred = E.map2 tagOrRoundMod3 (E.col cTag, E.col cAmt)

      val factsF =
        facts
        |> V8.filter (E.gt (E.col cAmt, E.litReal 50.0))
        |> V8.filter udfPred
      val dimsF =
        dims
        |> V8.filter (E.eq (E.col cCat, E.litStr "Hardware"))
      val qHybrid =
        V8.equijoin [C.any cDimId] (factsF, dimsF)
        |> V8.project [C.any cId, C.any cAmt, C.any cWt]
      val explHybrid = V8.explain qHybrid
      val nrHybrid = V8.nrows qHybrid
      val telHybrid = V8.lastTelemetry qHybrid

      (* Selective hybrid join with SQL range + UDF + limit <= 200 rows fetched *)
      val qHybridLimit =
        V8.equijoin [C.any cDimId] (
          V8.filter (E.ge (E.col cAmt, E.litReal 98.0)) facts |> V8.filter udfPred,
          V8.filter (E.andb (E.eq (E.col cCat, E.litStr "Hardware"),
                             E.le (E.col cDimId, E.litInt 100))) dims
        )
        |> V8.project [C.any cId, C.any cAmt, C.any cWt]
        |> V8.limit 10
      val nrHL = V8.nrows qHybridLimit
      val telHL = V8.lastTelemetry qHybridLimit
      val () = Sqlite.close db
      val () = (OS.FileSys.remove dbPath) handle OS.SysErr _ => ()
    in
      Expect.eq Int.toString ("uc12b_pushdown result rows", 10, fn () => nrPush);
      Expect.that ("uc12b_pushdown fetched <= 10 rows", #rowsFetched telPush <= 10);
      Expect.that ("uc12b_pushdown pushed filter", #pushedFilter telPush);
      Expect.that ("uc12b_pushdown pushed limit", #pushedLimit telPush = SOME 10);
      Expect.that ("explain shows SqliteScan", String.isSubstring "SqliteScan" explPush);

      Expect.that ("uc12b_hybrid pushed join", #pushedJoin telHybrid);
      Expect.that ("uc12b_hybrid pushed filter", #pushedFilter telHybrid);
      Expect.that ("uc12b_hybrid fetched << 79107 (got " ^ Int.toString (#rowsFetched telHybrid) ^ ")",
        #rowsFetched telHybrid < 15000);
      Expect.that ("uc12b_hybrid result < fetched", nrHybrid < #rowsFetched telHybrid andalso nrHybrid > 0);
      Expect.that ("explainHybrid shows JOIN", String.isSubstring "JOIN" explHybrid);

      Expect.eq Int.toString ("selective hybrid limit rows", 10, fn () => nrHL);
      Expect.that ("selective hybrid fetched <= 200 (got " ^ Int.toString (#rowsFetched telHL) ^ ")",
        #rowsFetched telHL <= 200)
    end

  (* 6. Lazy memoized hash & ordered indexes (lookup, lookupMulti, rangeLookup) *)
  fun testIndexes () =
    let
      val cId = C.int "id"
      val cKey = C.string "k"
      val cVal = C.real "v"
      val rel = V8.fromColumns [
        C.fromList cId [10, 20, 30, 40, 50],
        C.fromList cKey ["b", "a", "b", "c", "a"],
        C.fromList cVal [1.0, 2.0, 3.0, 4.0, 5.0]
      ]
      val lu1 = V8.lookup (cKey, "b") rel
      val lu2 = V8.lookupMulti [(C.any cId, C.boxExn cId 30), (C.any cKey, C.boxExn cKey "b")] rel
      val rng = V8.rangeLookup (cId, SOME 20, SOME 40, {inclusiveLo = true, inclusiveHi = false}) rel
    in
      Expect.that ("hash index memoized", V8.hasHashIndex (rel, ["k"]));
      Expect.that ("ord index memoized", V8.hasOrderedIndex (rel, "id"));
      Expect.eq Int.toString ("lookup b rows", 2, fn () => V8.nrows lu1);
      Expect.eq Int.toString ("lookupMulti rows", 1, fn () => V8.nrows lu2);
      Expect.eq Int.toString ("rangeLookup [20, 40) rows", 2, fn () => V8.nrows rng)
    end

  (* 7. Tier-2 ordered, single-pass windowing, and binary-search asofJoin *)
  fun testOrderedWindowAsof () =
    let
      val cSym = C.string "sym"
      val cTs = C.int "ts"
      val cPx = C.real "px"
      val cLag = C.real "lag_px"
      val cLead = C.real "lead_px"
      val cRn = C.int "rn"
      val cRk = C.int "rk"
      val cDrk = C.int "drk"
      val cCum = C.real "cum_px"
      val cRollMean = C.real "rmean"
      val cRollStd = C.real "rstd"

      val raw = V8.fromColumns [
        C.fromList cSym ["AAPL", "AAPL", "AAPL", "AAPL", "MSFT", "MSFT"],
        C.fromList cTs [2, 1, 3, 4, 1, 2],
        C.fromList cPx [20.0, 10.0, 30.0, 40.0, 100.0, 110.0]
      ]
      val winOrd =
        V8.window [C.any cSym] [O.asc cTs] [
          W.rowNumber cRn,
          W.rank cRk,
          W.denseRank cDrk,
          W.lag {out = cLag, src = cPx, offset = 1, default = NONE},
          W.lead {out = cLead, src = cPx, offset = 1, default = SOME 0.0},
          W.cumsum (cCum, cPx),
          W.rolling {out = cRollMean, src = cPx, windowSize = 2, minPeriods = 1, aggOp = W.RollMean},
          W.rolling {out = cRollStd, src = cPx, windowSize = 2, minPeriods = 2, aggOp = W.RollStd}
        ] raw

      val rns = V8.orderedGetCol cRn winOrd
      val cums = V8.orderedGetCol cCum winOrd
      val rmeans = V8.orderedGetCol cRollMean winOrd
      val rstds = V8.orderedGetColOpt cRollStd winOrd

      (* AsofJoin: trades (ts = 2, 5, 8) matched backward against quotes (ts = 1, 4, 7) *)
      val cQ = C.real "quote"
      val trades = V8.orderBy [O.asc cTs] (V8.fromColumns [
        C.fromList cSym ["AAPL", "AAPL", "AAPL"],
        C.fromList cTs [2, 5, 8]
      ])
      val quotes = V8.orderBy [O.asc cTs] (V8.fromColumns [
        C.fromList cSym ["AAPL", "AAPL", "AAPL"],
        C.fromList cTs [1, 4, 7],
        C.fromList cQ [99.0, 101.0, 103.0]
      ])
      val asofRes = V8.asofJoin {by = [C.any cSym], on = cTs, direction = O.backward} (trades, quotes)
      val matchedQs = V8.orderedGetCol cQ asofRes
    in
      Expect.eq Int.toString ("window rows", 6, fn () => V8.orderedNrows winOrd);
      Expect.eq Int.toString ("AAPL row 0 rn", 1, fn () => Vector.sub (rns, 0));
      Expect.equal (realApprox, Real.toString) ("AAPL row 2 cumsum", 60.0, fn () => Vector.sub (cums, 2));
      Expect.equal (realApprox, Real.toString) ("AAPL row 2 rmean(w=2)", 25.0, fn () => Vector.sub (rmeans, 2));
      Expect.that ("AAPL row 0 rstd(minP=2) is NONE", not (Option.isSome (Vector.sub (rstds, 0))));
      Expect.that ("AAPL row 1 rstd(w=2) is SOME ~7.071",
        case Vector.sub (rstds, 1) of SOME v => Real.abs (v - 7.0710678) < 1.0E~4 | NONE => false);
      Expect.equal (realApprox, Real.toString) ("asof quote[0]=99", 99.0, fn () => Vector.sub (matchedQs, 0));
      Expect.equal (realApprox, Real.toString) ("asof quote[1]=101", 101.0, fn () => Vector.sub (matchedQs, 1));
      Expect.equal (realApprox, Real.toString) ("asof quote[2]=103", 103.0, fn () => Vector.sub (matchedQs, 2))
    end

  (* 8. Integrated OLTP, WCOJ, IVM, Record, Wrangling, CSV/JSON/Parity *)
  fun testEnginesAndWrangling () =
    let
      (* Record bridge *)
      val cId = C.int "id"
      val cName = C.string "name"
      val cScore = C.real "score"
      val recs = [
        {id = 1, name = "Alice", score = 9.5},
        {id = 2, name = "Bob", score = 8.0},
        {id = 3, name = "Carol", score = 7.5}
      ]
      val fields = [
        R.field cId #id,
        R.field cName #name,
        R.field cScore #score
      ]
      val rel = V8.fromRecordsWithKey [C.any cId] fields recs
      val backRecs = V8.toRecords (fn rw => {
        id = R.get cId rw,
        name = R.get cName rw,
        score = R.get cScore rw
      }) rel

      (* Persistent OLTP HAMT + AVL *)
      val oltp0 = V8.toOltp [C.any cId] rel
      val row4 = [C.fromList cId [4], C.fromList cName ["Dave"], C.fromList cScore [10.0]]
      val oltp1 = V8.Oltp.insert row4 oltp0
      val oltp2 = V8.Oltp.deleteInt 2 oltp1
      val rngCols = V8.Oltp.rangeLookup {
        lo = SOME (C.fromList cId [2]),
        hi = SOME (C.fromList cId [4]),
        inclusiveLo = true,
        inclusiveHi = true
      } oltp2
      val backFromOltp = V8.fromOltp oltp2

      (* WCOJ triangle join: R(a,b), S(b,c), T(a,c) *)
      val cA = C.int "a"
      val cB = C.int "b"
      val cC = C.int "c"
      val rAB = V8.fromColumns [C.fromList cA [1, 1, 2, 3], C.fromList cB [2, 3, 3, 1]]
      val rBC = V8.fromColumns [C.fromList cB [2, 3, 1], C.fromList cC [3, 1, 2]]
      val rAC = V8.fromColumns [C.fromList cA [1, 2, 3], C.fromList cC [3, 1, 2]]
      val tri = V8.wcojRel {
        atoms = [(["a", "b"], rAB), (["b", "c"], rBC), (["a", "c"], rAC)],
        varOrder = ["a", "b", "c"]
      }

      (* DBSP IVM stepJoin + groupSumDelta *)
      val pairOrd = OrdHash.pair (OrdHash.int, OrdHash.string)
      val zL0 = V8.Ivm.fromList pairOrd [(1, "L1"), (2, "L2"), (3, "L3")]
      val zR0 = V8.Ivm.fromList pairOrd [(1, "R1")]
      val tripOrd = OrdHash.pair (OrdHash.int, OrdHash.pair (OrdHash.string, OrdHash.string))
      val (js0, jInit) = V8.Ivm.initJoin {
        leftKey = #1,
        rightKey = #1,
        keyOrd = OrdHash.int,
        combine = fn ((k, l), (_, r)) => (k, (l, r)),
        outOrd = tripOrd
      } (zL0, zR0)
      val dL = V8.Ivm.fromWeightedList pairOrd [((2, "L2b"), 1), ((1, "L1"), ~1)]
      val dR = V8.Ivm.fromList pairOrd [(2, "R2")]
      val (_, jDelta) = V8.Ivm.stepJoin (js0, dL, dR)
      val sumOrd = OrdHash.pair (OrdHash.int, OrdHash.int)
      val (gs0, _) = V8.Ivm.initGroupSum {
        key = #1,
        keyOrd = OrdHash.int,
        value = fn (_, _) => 10,
        combine = fn (k, s) => (k, s),
        outOrd = sumOrd
      } zL0
      val (gs1, gsDelta) = V8.Ivm.groupSumDelta (gs0, dL)
      val dL2 = V8.Ivm.fromWeightedList pairOrd [((2, "L2b"), 1)]
      val (_, gsDelta2) = V8.Ivm.groupSumDelta (gs1, dL2)

      (* Explode + Pivot + Melt + CSV + JSON + Parity + REPL *)
      val cTags = C.listOf ("tags", C.string "tag")
      val cTag = C.string "tag"
      val expRel = V8.fromColumns [
        C.fromList cId [1, 2],
        C.fromList cTags [["x", "y"], []]
      ]
      val exInner = V8.explode (cTags, cTag) expRel
      val exOuter = V8.explodeOuter (cTags, cTag) expRel

      val pivSrc = V8.fromColumns [
        C.fromList cName ["Alice", "Alice", "Bob"],
        C.fromList cTag ["t1", "t2", "t1"],
        C.fromList cScore [1.0, 2.0, 3.0]
      ]
      val piv = V8.pivot {index = [C.any cName], columns = C.any cTag, values = C.any cScore, agg = "sum"} pivSrc
      val melted = V8.melt {idVars = [C.any cName], valueVars = [C.any (C.real "t1"), C.any (C.real "t2")],
                            varName = "k", valName = "v"} piv

      val csvTxt = V8.toCsvString {header = true, delim = #","} rel
      val fromCsv = V8.fromCsvString {schema = [C.any cId, C.any cName, C.any cScore], hasHeader = true, delim = #","} csvTxt
      val jsonRt = V8.fromJsonString [C.any cId, C.any cName, C.any cScore] (V8.toJsonString rel)
      val _ = V8.toString rel
      val _ = V8.toReplDoc 80 rel
      val canon1 = V8.toCanonical ("V8", "test") rel
      val canon2 = V8.toCanonical ("V8", "test") jsonRt
    in
      Expect.eq Int.toString ("records round-trip len", 3, fn () => List.length backRecs);
      Expect.eq Int.toString ("oltp0 preserved persistent size", 3, fn () => V8.Oltp.size oltp0);
      Expect.eq Int.toString ("oltp2 size", 3, fn () => V8.Oltp.size oltp2);
      Expect.eq Int.toString ("oltp rangeLookup len", 2, fn () => List.length rngCols);
      Expect.eq Int.toString ("fromOltp rows", 3, fn () => V8.nrows backFromOltp);
      Expect.that ("WCOJ triangle found triangles", V8.nrows tri >= 2);
      Expect.eq Int.toString ("IVM initial join", 1, fn () => List.length (V8.Ivm.support jInit));
      Expect.that ("IVM delta join includes (1,(L1,R1)) weight -1",
        V8.Ivm.weight jDelta (1, ("L1", "R1")) = ~1);
      Expect.that ("IVM delta join includes (2,(L2,R2)) weight +1",
        V8.Ivm.weight jDelta (2, ("L2", "R2")) = 1);
      Expect.that ("IVM groupSumDelta deletes group 1 (1, 10) -1 and updates group 2 to 20",
        V8.Ivm.weight gsDelta (1, 10) = ~1 andalso
        V8.Ivm.weight gsDelta (2, 10) = ~1 andalso
        V8.Ivm.weight gsDelta (2, 20) = 1);
      Expect.that ("IVM groupSumDelta2 updates group 2 from 20 to 30",
        V8.Ivm.weight gsDelta2 (2, 20) = ~1 andalso
        V8.Ivm.weight gsDelta2 (2, 30) = 1);
      Expect.eq Int.toString ("explode inner rows", 2, fn () => V8.nrows exInner);
      Expect.eq Int.toString ("explode outer rows", 3, fn () => V8.nrows exOuter);
      Expect.eq Int.toString ("pivot rows", 2, fn () => V8.nrows piv);
      Expect.eq Int.toString ("melt rows", 4, fn () => V8.nrows melted);
      Expect.eq Int.toString ("csv round-trip rows", 3, fn () => V8.nrows fromCsv);
      Expect.eq Int.toString ("json round-trip rows", 3, fn () => V8.nrows jsonRt);
      Expect.that ("parity equal after JSON round-trip",
        (ParityHarness.assertParity ParityHarness.defaultTol [canon1, canon2]; true))
    end

  (* 9. QuickCheck property: Filter/Project Fusion & Materialized vs Optimized Plan Parity *)
  fun testProperties () =
    let
      val cK = C.int "k"
      val cV = C.real "v"
      val cOut = C.real "v2"
      val propFusion =
        Prop.forAll (Arb.list (Arb.pair (Arb.int, Arb.int))) (fn xs =>
          let
            val n = Int.min (List.length xs, 25)
            val sub = List.take (xs, n)
            val rel = V8.fromColumns [
              C.fromList cK (List.map #1 sub),
              C.fromList cV (List.map (fn (_, b) => Real.fromInt b) sub)
            ]
            val p1 = E.gt (E.col cK, E.litInt 0)
            val p2 = E.gt (E.col cV, E.litReal ~10.0)
            val lazyRes =
              rel
              |> V8.filter p1
              |> V8.filter p2
              |> V8.extend (cOut, E.Ops.*~ (E.col cV, E.litReal 2.0))
              |> V8.project [C.any cK, C.any cOut]
            val eagerRes =
              rel
              |> V8.filter p1 |> V8.materialize
              |> V8.filter p2 |> V8.materialize
              |> V8.extend (cOut, E.Ops.*~ (E.col cV, E.litReal 2.0)) |> V8.materialize
              |> V8.project [C.any cK, C.any cOut]
          in
            Prop.holds (
              (ParityHarness.assertParity ParityHarness.defaultTol
                [V8.toCanonical ("V8", "lazy") lazyRes,
                 V8.toCanonical ("V8", "eager") eagerRes]; true)
              handle _ => false)
          end)
      val r = Check.check {
        seed = NONE,
        tests = 40,
        maxSize = 30,
        maxDiscards = 100,
        maxShrinks = 20,
        exhaustiveBelow = 0,
        smallScope = 5
      } "fusion_parity" propFusion
    in
      Expect.that ("QuickCheck fusion parity", Check.passed r)
    end

  (* 10. Gate 2 Regression Suite covering all 5 fixed defects *)
  fun testGate2Regressions () =
    let
      (* 10a. SQLite LEFT JOIN right-side predicate pushed into ON (not outer WHERE) *)
      val db = Sqlite.openMemory ()
      val () = Sqlite.exec (db,
        "CREATE TABLE lj_left (id INTEGER PRIMARY KEY, lname TEXT);" ^
        "CREATE TABLE lj_right (id INTEGER PRIMARY KEY, rtag TEXT, rscore INTEGER);" ^
        "INSERT INTO lj_left VALUES (1, 'L1'), (2, 'L2');" ^
        "INSERT INTO lj_right VALUES (1, 'keep', 10), (2, 'drop', 20);")
      val cId = C.int "id"
      val cLname = C.string "lname"
      val cRtag = C.string "rtag"
      val cRscore = C.int "rscore"
      val ljL = V8.scanSqlite (db, "lj_left", [C.any cId, C.any cLname])
      val ljR =
        V8.scanSqlite (db, "lj_right", [C.any cId, C.any cRtag, C.any cRscore])
        |> V8.filter (E.eq (E.col cRtag, E.litStr "keep"))
      val ljRes = V8.leftJoin [C.any cId] (ljL, ljR)
      val ljExpl = V8.explain ljRes
      val ljRows = V8.nrows ljRes
      val ljTel = V8.lastTelemetry ljRes
      val ljScores = V8.getColOpt cRscore ljRes
      val () = Sqlite.close db

      (* 10b. Join + Project/GroupBy suffix renaming sync under prune *)
      val cX = C.int "x"
      val cXR = C.int "x_r"
      val cSumXR = C.int "sum_xr"
      val jLeft = V8.fromColumns [C.fromList cId [1, 2], C.fromList cX [100, 200]]
      val jRight = V8.fromColumns [C.fromList cId [1, 2], C.fromList cX [5, 7]]
      val jProj =
        V8.equijoin [C.any cId] (jLeft, jRight)
        |> V8.project [C.any cId, C.any cXR]
      val jGrp =
        V8.equijoin [C.any cId] (jLeft, jRight)
        |> V8.groupBy [C.any cId] [A.sumInt (cSumXR, cXR)]

      (* 10c. WCOJ 0-var first atom & wcojInt unbound var *)
      val a0 = V8Wcoj.atom (V8Wcoj.fromPairs OrdHash.int ("u", "v") [(9, 9)], ["u", "v"])
      val a1 = V8Wcoj.atom (V8Wcoj.fromPairs OrdHash.int ("a", "b") [(1, 2), (2, 3)], ["a", "b"])
      val a2 = V8Wcoj.atom (V8Wcoj.fromPairs OrdHash.int ("b", "a") [(2, 1)], ["b", "a"])
      val wCnt = V8Wcoj.wcojCount {vars = ["a", "b"], atoms = [a0, a1, a2]}
      val (intCols1, _) = V8Wcoj.fromIntPairs ("a", "b") [(1, 2)]

      (* 10d. 3VL lt3/le3/gt3/ge3 preserving NONE under not3 and splitConjuncts *)
      val cV = C.int "v"
      val cNotLt = C.bool "not_lt"
      val cNotLe = C.bool "not_le"
      val cNotGt = C.bool "not_gt"
      val cNotGe = C.bool "not_ge"
      val rel3 = V8.fromColumns [C.fromOptList cV [SOME 3, NONE, SOME 10]]
      val rel3Ext =
        rel3
        |> (fn r => V8.extend (cNotLt, E.not3 (E.lt3 (E.col cV, E.litInt 5))) r)
        |> (fn r => V8.extend (cNotLe, E.not3 (E.le3 (E.col cV, E.litInt 5))) r)
        |> (fn r => V8.extend (cNotGt, E.not3 (E.gt3 (E.col cV, E.litInt 5))) r)
        |> (fn r => V8.extend (cNotGe, E.not3 (E.ge3 (E.col cV, E.litInt 5))) r)
      val rel3FiltSplit =
        rel3
        |> V8.filter (E.isTrue (E.not3 (E.lt3 (E.col cV, E.litInt 5))))
        |> V8.filter (E.isTrue (E.ge3 (E.col cV, E.litInt 0)))

      (* 10e. V8Oltp rejectNaN = true enforcement *)
      val cRk = C.real "rk"
      val cIv = C.int "iv"
      val nanVal = 0.0 / 0.0
      val oltpStrict = V8.Oltp.emptyFromSpec {
        cols = [C.any cRk, C.any cIv],
        keyCols = [C.any cRk],
        fds = FdSet.empty,
        rejectNaN = true
      }
      val nanRow = [C.fromList cRk [nanVal], C.fromList cIv [1]]
    in
      Expect.that ("LEFT JOIN pushed join", #pushedJoin ljTel);
      Expect.that ("LEFT JOIN SQL uses LEFT JOIN and ON",
        String.isSubstring "LEFT JOIN" ljExpl andalso not (String.isSubstring "WHERE" (#sqlText ljTel)));
      Expect.eq Int.toString ("LEFT JOIN preserves both left rows", 2, fn () => ljRows);
      Expect.that ("LEFT JOIN row 0 matched 10, row 1 NULL",
        Vector.sub (ljScores, 0) = SOME 10 andalso Vector.sub (ljScores, 1) = NONE);

      Expect.that ("Join+Project keeps id and x_r",
        V8.colNames jProj = ["id", "x_r"] andalso Vector.sub (V8.getCol cXR jProj, 0) = 5);
      Expect.eq Int.toString ("Join+GroupBy x_r rows", 2, fn () => V8.nrows jGrp);

      Expect.eq Int.toString ("WCOJ 0-var first atom count", 1, fn () => wCnt);
      Expect.raises ("wcojInt unbound var raises WcojError",
        fn V8Wcoj.WcojError _ => true | _ => false,
        fn () => V8Wcoj.wcojInt {vars = ["a", "z"], atoms = [(intCols1, 1, ["a", "b"])]});

      Expect.that ("3VL not3(lt3(3,5))=false, not3(lt3(NONE,5))=NONE, not3(lt3(10,5))=true",
        let val v = V8.getColOpt cNotLt rel3Ext
        in Vector.sub (v, 0) = SOME false andalso Vector.sub (v, 1) = NONE andalso Vector.sub (v, 2) = SOME true end);
      Expect.that ("3VL not3(le3/gt3/ge3) on NONE all yield NONE",
        Vector.sub (V8.getColOpt cNotLe rel3Ext, 1) = NONE andalso
        Vector.sub (V8.getColOpt cNotGt rel3Ext, 1) = NONE andalso
        Vector.sub (V8.getColOpt cNotGe rel3Ext, 1) = NONE);
      Expect.eq Int.toString ("3VL splitConjuncts excludes NONE row", 1, fn () => V8.nrows rel3FiltSplit);

      Expect.raises ("V8Oltp.insert rejects NaN", fn OrdHash.NaNKey => true | _ => false,
        fn () => V8.Oltp.insert nanRow oltpStrict);
      Expect.raises ("V8Oltp.upsert rejects NaN", fn OrdHash.NaNKey => true | _ => false,
        fn () => V8.Oltp.upsert nanRow oltpStrict);
      Expect.raises ("V8Oltp.fromColumns rejects NaN", fn OrdHash.NaNKey => true | _ => false,
        fn () => V8.Oltp.fromColumns {
          cols = nanRow, nrows = 1, keyCols = ["rk"], fds = FdSet.empty, rejectNaN = true
        });
      Expect.raises ("V8Oltp.lookup rejects NaN", fn OrdHash.NaNKey => true | _ => false,
        fn () => V8.Oltp.lookup [C.fromList cRk [nanVal]] oltpStrict)
    end

  val suite : Test.test =
    Test.describe "V8 Hybrid Relation Suite" [
      Test.it "cols_and_custom_adts" testCols,
      Test.it "exprs_and_3vl" testExprs,
      Test.it "keys_fds_and_bcnf" testFdsAndBcnf,
      Test.it "relational_algebra" testRelAlg,
      Test.it "sqlite_pushdown_and_hybrid" testSqlitePushdownAndHybrid,
      Test.it "adaptive_indexes" testIndexes,
      Test.it "ordered_window_asof" testOrderedWindowAsof,
      Test.it "engines_wrangling_io" testEnginesAndWrangling,
      Test.it "quickcheck_fusion_parity" testProperties,
      Test.it "gate2_regressions" testGate2Regressions
    ]
end

val () = Suite.main V8Tests.suite
