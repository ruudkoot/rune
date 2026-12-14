(* Unit and QuickCheck tests for V2: Extensible Typed-Column Witnesses (M3). *)
structure V2Tests =
struct
  infix 0 |>
  fun x |> f = f x

  structure Col = V2.Col
  structure Expr = V2.Expr
  structure Agg = V2.Agg
  structure Order = V2.Order
  structure Win = V2.Win

  datatype credit_rating = AAA | AA | A | BBB | BB

  fun ratingRank r =
    case r of
      AAA => 0
    | AA => 1
    | A => 2
    | BBB => 3
    | BB => 4

  fun ratingShow r =
    case r of
      AAA => "AAA"
    | AA => "AA"
    | A => "A"
    | BBB => "BBB"
    | BB => "BB"

  val eqReal : string * real * (unit -> real) -> unit =
    Expect.equal (OrdHash.equal OrdHash.realTotal, Real.toString)

  val eqRealOpt : string * real option * (unit -> real option) -> unit =
    Expect.equal (OrdHash.equal (OrdHash.option OrdHash.realTotal),
                  fn NONE => "NONE" | SOME x => Real.toString x)

  val ratingOrdHash : credit_rating OrdHash.t = {
    compare = fn (x, y) => Int.compare (ratingRank x, ratingRank y),
    hash = fn x => #hash OrdHash.int (ratingRank x),
    show = ratingShow
  }

  (* Custom non-eqtype RealInf.t OrdHash using finite Ball approximation at 64 bits *)
  val realInfOrdHash : RealInf.t OrdHash.t = {
    compare = fn (x, y) =>
      let
        val rx = RealInf.toReal x
        val ry = RealInf.toReal y
      in
        #compare OrdHash.realTotal (rx, ry)
      end,
    hash = fn x => #hash OrdHash.realTotal (RealInf.toReal x),
    show = fn x => RealInf.toReplString x
  }

  (* Helper to verify FdSet soundness on a V2.t using FdSet.verifyOnRows *)
  fun verifyFds (label : string, rel : V2.t) : unit =
    let
      val rs = V2.rows rel
      val fds = V2.fds rel
      val cols = V2.columnNames rel
      val _ = cols
      fun getAttr (rw : V2.row, attr : string) : string =
        let
          val cd = V2.colData (rel, attr)
          (* Find rowIdx from rw via an int col or match via V2.rows index *)
          val _ = cd
          val _ = rw
        in
          ""
        end
      val _ = getAttr
      (* Use row-indexed list with Col.showAt for exact FdSet.verifyOnRows *)
      val n = V2.nrows rel
      val idxs = List.tabulate (n, fn i => i)
      fun getByIdx (i : int, attr : string) : string =
        let
          val cd = V2.colData (rel, attr)
        in
          if Col.isNullAt (cd, i) then "<NULL>"
          else Col.showAt (cd, i)
        end
    in
      case FdSet.verifyOnRows {fds = fds, get = getByIdx} idxs of
        NONE => ()
      | SOME ({lhs, rhs}, r1, r2) =>
          Expect.fail (label ^ ": FD {" ^ String.concatWith ", " (FdSet.setToList lhs)
                       ^ "} -> {" ^ String.concatWith ", " (FdSet.setToList rhs)
                       ^ "} violated by rows " ^ Int.toString r1 ^ " and " ^ Int.toString r2)
    end

  (* ---- 1. Unboxed fast paths & generative Col.custom ---- *)

  val colTests =
    Test.describe "Col" [
      Test.it "unboxed fast paths (int, int64, real, bool, dict-str, date, bitmaps)" (fn () =>
        let
          val cI = Col.int "i"
          val cI64 = Col.int64 "i64"
          val cR = Col.real "r"
          val cB = Col.bool "b"
          val cS = Col.string "s"
          val cD = Col.date "d"

          val d1 = CivilDate.fromYmd {year = 2024, month = 1, day = 15}
          val d2 = CivilDate.fromYmd {year = 2024, month = 2, day = 29}

          val cdI = Col.fromList cI [10, 20, 30]
          val cdI64 = Col.fromList cI64 [Int64.fromInt 100, Int64.fromInt 200, Int64.fromInt 300]
          val cdR = Col.fromList cR [1.5, 2.5, 3.5]
          val cdB = Col.fromList cB [true, false, true]
          val cdS = Col.fromList cS ["alpha", "beta", "alpha"]
          val cdD = Col.fromList cD [d1, d2, d1]

          val cdRNull = Col.fromOptList cR [SOME 1.0, NONE, SOME 3.0]
        in
          Expect.that ("not hasNulls when all valid", not (Col.hasNulls cdR));
          Expect.that ("hasNulls when NONE present", Col.hasNulls cdRNull);
          Expect.eq Int.toString ("nullCount", 1, fn () => Col.nullCount cdRNull);
          Expect.that ("RealVector fast path exposed", Option.isSome (Col.getRealVector cdR));
          Expect.that ("RealVector NONE when nullable", not (Option.isSome (Col.getRealVector cdRNull)));
          Expect.that ("int vector fast path exposed", Option.isSome (Col.getIntVector cdI));
          Expect.eq Int.toString ("Col.get int", 20, fn () => Col.get cI (cdI, 1));
          Expect.eq Int64.toString ("Col.get int64", Int64.fromInt 200, fn () => Col.get cI64 (cdI64, 1));
          eqReal ("Col.get real", 2.5, fn () => Col.get cR (cdR, 1));
          Expect.eq Bool.toString ("Col.get bool", false, fn () => Col.get cB (cdB, 1));
          Expect.eq (fn s => s) ("Col.get dict string", "alpha", fn () => Col.get cS (cdS, 2));
          Expect.eq CalendarFormat.toIsoDate ("Col.get date", d2, fn () => Col.get cD (cdD, 1));
          Expect.raises ("Col.get on NULL raises NullValue",
            fn Col.NullValue _ => true | _ => false,
            fn () => Col.get cR (cdRNull, 1));
          eqRealOpt ("Col.getOpt on NULL", NONE, fn () => Col.getOpt cR (cdRNull, 1))
        end),

      Test.it "open extensible Col.custom ADTs (credit_rating, Rational.t, non-eqtype RealInf.t) & generative safety" (fn () =>
        let
          val cId = Col.int "id"
          val cRat = Col.rational "ratio"
          val cInf = Col.customTyped {name = "exact", typeName = "realinf", ordHash = realInfOrdHash}
          val cRating1 = Col.custom {name = "rating", ordHash = ratingOrdHash}
          val cRating2 = Col.custom {name = "rating", ordHash = ratingOrdHash}

          val r1 = Rational.make (IntInf.fromInt 1, IntInf.fromInt 3)
          val r2 = Rational.make (IntInf.fromInt 2, IntInf.fromInt 5)
          val ri1 = RealInf.pi
          val ri2 = RealInf.fromInt 4

          val tbl = V2.fromColumnsWithKey (
            [Col.fromList cId [1, 2],
             Col.fromList cRat [r1, r2],
             Col.fromList cInf [ri1, ri2],
             Col.fromList cRating1 [AAA, BBB]],
            [Col.any cId])

          val sorted = V2.orderBy [Order.asc (Col.any cRating1)] tbl
          val firstRow = List.hd (V2.orderedRows sorted)
          val filtered = V2.select (Expr.eq (Expr.col cRating1, Expr.lit BBB)) tbl
          val cdRating = V2.colData (tbl, "rating")
        in
          Expect.eq Int.toString ("custom filtered count", 1, fn () => V2.nrows filtered);
          Expect.eq ratingShow ("first sorted rating", AAA, fn () => V2.get (cRating1, firstRow));
          Expect.eq Rational.toString ("rational preserved", r1, fn () => V2.get (cRat, firstRow));
          Expect.that ("RealInf non-eqtype preserved",
            #compare realInfOrdHash (V2.get (cInf, firstRow), ri1) = EQUAL);
          Expect.raises ("separate generative custom witness rejected",
            fn Col.TypeMismatch _ => true | _ => false,
            fn () => Col.get cRating2 (cdRating, 0));
          (* Empty-right leftJoin with Col.custom produces AllNull custom column cleanly *)
          let
            val emptyRight = V2.empty [Col.any cId, Col.any cRating2]
            val lhs = V2.fromColumns [Col.fromList cId [1, 2]]
            val ljCustom = V2.leftJoin [("id", "id")] (lhs, emptyRight)
          in
            Expect.eq Int.toString ("AllNull custom leftJoin nrows", 2, fn () => V2.nrows ljCustom);
            Expect.eq Int.toString ("AllNull custom nullCount", 2,
              fn () => Col.nullCount (V2.colData (ljCustom, "rating")));
            Expect.eq (fn NONE => "NONE" | SOME r => ratingShow r)
              ("AllNull custom row 0 is NONE", NONE,
               fn () => V2.getOpt (cRating2, List.hd (V2.rows ljCustom)))
          end
        end)
    ]

  (* ---- 2. Expressions: 2-valued vs 3-valued Kleene ops ---- *)

  val exprTests =
    Test.describe "Expr" [
      Test.it "2-valued eqMissing vs 3-valued Kleene eq3/and3/or3/not3, map/map2, coalesce" (fn () =>
        let
          val cId = Col.int "id"
          val cA = Col.int "a"
          val cB = Col.int "b"
          val cFlag = Col.bool "flag"
          val tbl = V2.fromColumns [
            Col.fromList cId [1, 2, 3, 4],
            Col.fromOptList cA [SOME 10, NONE, SOME 10, NONE],
            Col.fromOptList cB [SOME 10, NONE, SOME 20, SOME 5],
            Col.fromOptList cFlag [SOME true, NONE, SOME false, SOME false]
          ]
          (* 2-valued eqMissing: row 1 (10=10) and row 2 (NONE=NONE) match *)
          val resEqMiss = V2.select (Expr.eqMissing (Expr.col cA, Expr.col cB)) tbl
          (* Strict 2-valued eq: only row 1 matches *)
          val resEq = V2.select (Expr.eq (Expr.col cA, Expr.col cB)) tbl
          (* 3-valued eq3: NONE=NONE produces NULL; coalesce turns NULL -> true/false *)
          val cEq3Out = Col.bool "eq3_out"
          val cAnd3Out = Col.bool "and3_out"
          val cOr3Out = Col.bool "or3_out"
          val cNot3Out = Col.bool "not3_out"
          val cCoal = Col.int "coal"
          val cSum = Col.int "sum_ab"
          val res =
            tbl
            |> V2.extend (cEq3Out, Expr.eq3 (Expr.col cA, Expr.col cB))
            |> V2.extend (cAnd3Out, Expr.and3 (Expr.col cFlag, Expr.eq3 (Expr.col cA, Expr.col cB)))
            |> V2.extend (cOr3Out, Expr.or3 (Expr.col cFlag, Expr.eq3 (Expr.col cA, Expr.col cB)))
            |> V2.extend (cNot3Out, Expr.not3 (Expr.col cFlag))
            |> V2.extend (cCoal, Expr.coalesce (Expr.col cA, Expr.litInt 0))
            |> V2.extend (cSum, Expr.map2 (fn (x, y) => x + y) (Expr.col cA, Expr.col cB))
          val rs = V2.rows res
          val r1 = List.nth (rs, 0)
          val r2 = List.nth (rs, 1)
          val r3 = List.nth (rs, 2)
          val r4 = List.nth (rs, 3)
        in
          Expect.eq Int.toString ("eqMissing count", 2, fn () => V2.nrows resEqMiss);
          Expect.eq Int.toString ("eq count", 1, fn () => V2.nrows resEq);
          Expect.eq (fn NONE => "NONE" | SOME b => Bool.toString b)
            ("row2 eq3 is NULL", NONE, fn () => V2.getOpt (cEq3Out, r2));
          Expect.eq (fn NONE => "NONE" | SOME b => Bool.toString b)
            ("row3 false AND3 true = false", SOME false, fn () => V2.getOpt (cAnd3Out, r3));
          Expect.eq (fn NONE => "NONE" | SOME b => Bool.toString b)
            ("row2 NULL AND3 NULL = NULL", NONE, fn () => V2.getOpt (cAnd3Out, r2));
          Expect.eq (fn NONE => "NONE" | SOME b => Bool.toString b)
            ("row1 true OR3 true = true", SOME true, fn () => V2.getOpt (cOr3Out, r1));
          Expect.eq (fn NONE => "NONE" | SOME b => Bool.toString b)
            ("row4 false AND3 false = false", SOME false, fn () => V2.getOpt (cAnd3Out, r4));
          Expect.eq (fn NONE => "NONE" | SOME b => Bool.toString b)
            ("row2 not3 NULL = NULL", NONE, fn () => V2.getOpt (cNot3Out, r2));
          Expect.eq Int.toString ("row2 coalesce", 0, fn () => V2.get (cCoal, r2));
          Expect.eq Int.toString ("row1 map2 sum", 20, fn () => V2.get (cSum, r1));
          Expect.eq (fn NONE => "NONE" | SOME n => Int.toString n)
            ("row4 map2 propagates NONE", NONE, fn () => V2.getOpt (cSum, r4))
        end)
    ]

  (* ---- 3. D6 conflict policy, rejectNaN, lazy indexes, OLTP ops ---- *)

  val d6IndexTests =
    Test.describe "D6AndIndexes" [
      Test.it "KeyConflict, idempotent no-op, upsertRow, insertWith, realTotal vs NaNKey" (fn () =>
        let
          val cId = Col.int "id"
          val cScore = Col.real "score"
          val cTag = Col.string "tag"

          val rel0 = V2.fromColumnsWithKey (
            [Col.fromList cId [1, 2],
             Col.fromList cScore [10.0, 20.0],
             Col.fromList cTag ["a", "b"]],
            [Col.any cId])

          (* Idempotent insert of identical row *)
          val rel1 = V2.insertRow [V2.bind (cId, 1), V2.bind (cScore, 10.0), V2.bind (cTag, "a")] rel0
          (* Upsert overwrites payload *)
          val rel2 = V2.upsertRow [V2.bind (cId, 2), V2.bind (cScore, 99.0), V2.bind (cTag, "b2")] rel1
          (* insertWith merges payload *)
          val rel3 = V2.insertWith (fn (oldR, newR) =>
            [V2.bind (cId, V2.get (cId, oldR)),
             V2.bind (cScore, V2.get (cScore, oldR) + V2.get (cScore, newR)),
             V2.bind (cTag, V2.get (cTag, oldR) ^ "+" ^ V2.get (cTag, newR))])
            [V2.bind (cId, 1), V2.bind (cScore, 5.0), V2.bind (cTag, "x")] rel2

          val nanVal = 0.0 / 0.0
          val relRealKey = V2.fromColumnsWithKey (
            [Col.fromList cScore [~0.0, nanVal],
             Col.fromList cTag ["zero", "nan"]],
            [Col.any cScore])
          (* With realTotal default, +0.0 matches -0.0 and NaN matches NaN *)
          val hitZero = V2.member [V2.bind (cScore, 0.0)] relRealKey
          val hitNan = V2.member [V2.bind (cScore, nanVal)] relRealKey
        in
          Expect.eq Int.toString ("idempotent size", 2, fn () => V2.nrows rel1);
          Expect.raises ("conflicting key raises KeyConflict",
            fn V2.KeyConflict _ => true | _ => false,
            fn () => V2.insertRow [V2.bind (cId, 1), V2.bind (cScore, 11.0), V2.bind (cTag, "a")] rel0);
          eqReal ("upsertRow updated score", 99.0,
            fn () => V2.get (cScore, Option.valOf (V2.lookupOne [V2.bind (cId, 2)] rel2)));
          eqReal ("insertWith merged score", 15.0,
            fn () => V2.get (cScore, Option.valOf (V2.lookupOne [V2.bind (cId, 1)] rel3)));
          Expect.that ("+0.0 finds -0.0 key", hitZero);
          Expect.that ("NaN finds NaN key under realTotal", hitNan);
          Expect.raises ("rejectNaN true raises NaNKey",
            fn OrdHash.NaNKey => true | _ => false,
            fn () => V2.rejectNaN true relRealKey)
        end),

      Test.it "lazy memoized hash & ordered indexes and rangeLookup" (fn () =>
        let
          val cId = Col.int "id"
          val cSal = Col.real "salary"
          val rel = V2.fromColumnsWithKey (
            [Col.fromList cId [1, 2, 3, 4, 5],
             Col.fromList cSal [50.0, 100.0, 150.0, 200.0, 250.0]],
            [Col.any cId])
          val () = Expect.eq Int.toString ("initially 0 cached indexes", 0,
            fn () => List.length (V2.cachedIndexes rel))
          val hit = V2.lookup [V2.bind (cId, 3)] rel
          val rng = V2.rangeLookup {col = Col.any cSal,
                                    lo = SOME (V2.bind (cSal, 100.0)),
                                    hi = SOME (V2.bind (cSal, 200.0)),
                                    inclusiveLo = true, inclusiveHi = false} rel
        in
          Expect.eq Int.toString ("lookup found 1", 1, fn () => V2.nrows hit);
          Expect.eq Int.toString ("rangeLookup [100, 200) found 2", 2, fn () => V2.nrows rng);
          Expect.eq Int.toString ("2 indexes lazily cached", 2,
            fn () => List.length (V2.cachedIndexes rel))
        end)
    ]

  (* ---- 4. Core RA, Darwen FdSet propagation, groupBy & divide ---- *)

  val raFdTests =
    Test.describe "RelationalAlgebraAndFdSet" [
      Test.it "Darwen FdSet propagation across select, project, extend, rename, join, groupBy, leftJoin" (fn () =>
        let
          val cId = Col.int "id"
          val cName = Col.string "name"
          val cDept = Col.string "dept"
          val cSal = Col.real "salary"
          val cBonus = Col.real "bonus"
          val cRegion = Col.string "region"
          val cCount = Col.int "n"
          val cTotal = Col.real "totalPay"

          val empU = FdSet.setFromList ["id", "name", "dept", "salary"]
          val empFds = FdSet.fromList [
            {lhs = FdSet.setFromList ["id"], rhs = empU},
            {lhs = FdSet.setFromList ["name"], rhs = FdSet.setFromList ["dept"]}
          ]
          val emps = V2.fromColumnsWithFds (
            [Col.fromList cId [1, 2, 3],
             Col.fromList cName ["Ada", "Bea", "Cid"],
             Col.fromList cDept ["Eng", "Ops", "Eng"],
             Col.fromList cSal [150.0, 130.0, 90.0]],
            empFds)

          val depts = V2.fromColumnsWithKey (
            [Col.fromList cDept ["Eng", "Ops"],
             Col.fromList cRegion ["West", "East"]],
            [Col.any cDept])

          (* 1. select extracts ConstEq + AttrEq *)
          val selConst = V2.select (Expr.eq (Expr.col cDept, Expr.litStr "Eng")) emps
          val () = verifyFds ("select ConstEq", selConst)
          val () = Expect.that ("ConstEq {} -> {dept}",
            FdSet.implies (V2.fds selConst, {lhs = FdSet.setFromList [], rhs = FdSet.setFromList ["dept"]}))

          (* 2. project dropping id still preserves name -> dept! *)
          val projNameDept = V2.project [Col.any cName, Col.any cDept] emps
          val () = verifyFds ("project name, dept", projNameDept)
          val () = Expect.that ("name -> dept preserved after dropping id",
            FdSet.implies (V2.fds projNameDept,
              {lhs = FdSet.setFromList ["name"], rhs = FdSet.setFromList ["dept"]}))

          (* 3. canonical pipeline from relation-design.md *)
          val res =
            emps
            |> V2.select (Expr.gt (Expr.col cSal, Expr.litReal 100.0))
            |> (fn r => V2.naturalJoin (r, depts))
            |> V2.extend (cBonus, Expr.mul (Expr.col cSal, Expr.litReal 0.1))
            |> V2.groupBy [Col.any cRegion] [
                 Agg.count cCount,
                 Agg.sumExpr cTotal (Expr.add (Expr.col cSal, Expr.col cBonus))
               ]
            |> V2.orderBy [Order.desc (Col.any cTotal)]
          val () = verifyFds ("pipeline toRel", V2.toRel res)
          val outRows = V2.orderedRows res
          val topRow = List.hd outRows

          (* 4. leftJoin preserves left FDs and produces nulls on unmatched *)
          val deptsPartial = V2.select (Expr.eq (Expr.col cDept, Expr.litStr "Eng")) depts
          val lj = V2.leftJoin [("dept", "dept")] (emps, deptsPartial)
          val () = verifyFds ("leftJoin", lj)
          val beaRow = Option.valOf (V2.lookupOne [V2.bind (cId, 2)] lj)
        in
          Expect.eq Int.toString ("pipeline groups", 2, fn () => V2.orderedSize res);
          Expect.eq (fn s => s) ("top region", "West", fn () => V2.get (cRegion, topRow));
          eqReal ("top totalPay", 165.0, fn () => V2.get (cTotal, topRow));
          Expect.eq (fn NONE => "NONE" | SOME s => s)
            ("leftJoin unmatched is NONE", NONE, fn () => V2.getOpt (cRegion, beaRow));
          Expect.that ("leftJoin keeps id -> dept",
            FdSet.implies (V2.fds lj, {lhs = FdSet.setFromList ["id"], rhs = FdSet.setFromList ["dept"]}))
        end),

      Test.it "relational division (R / S) and all Agg descriptors" (fn () =>
        let
          val cEmp = Col.string "emp"
          val cSkill = Col.string "skill"
          val works = V2.fromColumns [
            Col.fromList cEmp ["Ada", "Ada", "Ada", "Bea", "Bea", "Cid"],
            Col.fromList cSkill ["ML", "SQL", "C", "ML", "SQL", "ML"]
          ]
          val req = V2.fromColumns [Col.fromList cSkill ["ML", "SQL"]]
          val qualified = V2.divide (works, req)
          val qualNames = ListSort.sort String.compare (Col.toList cEmp (V2.colData (qualified, "emp")))

          val cRowId = Col.int "rid"
          val cGrp = Col.string "grp"
          val cVal = Col.real "v"
          val cCnt = Col.int "cnt"
          val cCntNN = Col.int "cnt_nn"
          val cCntD = Col.int "cnt_d"
          val cSum = Col.real "sum_v"
          val cMean = Col.real "mean_v"
          val cStd = Col.real "std_v"
          val cVar = Col.real "var_v"
          val cMed = Col.real "med_v"
          val cQ75 = Col.real "q75_v"
          val cMin = Col.real "min_v"
          val cMax = Col.real "max_v"
          val cFirst = Col.real "first_v"
          val cLast = Col.real "last_v"
          val cColl = Col.custom {name = "coll_v", ordHash = OrdHash.list OrdHash.realTotal}
          val cFold = Col.real "fold_v"

          val data = V2.fromColumnsWithKey (
            [Col.fromList cRowId [1, 2, 3, 4, 5],
             Col.fromList cGrp ["G", "G", "G", "G", "G"],
             Col.fromOptList cVal [SOME 1.0, SOME 2.0, SOME 2.0, SOME 4.0, NONE]],
            [Col.any cRowId])
          val g = V2.groupBy [Col.any cGrp] [
            Agg.count cCnt,
            Agg.countNonNull (cCntNN, Col.any cVal),
            Agg.countDistinct (cCntD, Col.any cVal),
            Agg.sum (cSum, cVal),
            Agg.mean (cMean, cVal),
            Agg.std (cStd, cVal),
            Agg.var (cVar, cVal),
            Agg.median (cMed, cVal),
            Agg.quantile (cQ75, cVal, 0.75),
            Agg.min (cMin, cVal),
            Agg.max (cMax, cVal),
            Agg.first (cFirst, cVal),
            Agg.last (cLast, cVal),
            Agg.collect (cColl, cVal),
            Agg.fold {out = cFold, src = cVal, init = 0.0, step = fn (x, a) => a + x * x}
          ] data
          val rw = List.hd (V2.rows g)
        in
          Expect.eq (fn s => s) ("divide result", "Ada,Bea", fn () => String.concatWith "," qualNames);
          Expect.eq Int.toString ("count", 5, fn () => V2.get (cCnt, rw));
          Expect.eq Int.toString ("countNonNull", 4, fn () => V2.get (cCntNN, rw));
          Expect.eq Int.toString ("countDistinct", 3, fn () => V2.get (cCntD, rw));
          eqReal ("sum", 9.0, fn () => V2.get (cSum, rw));
          eqReal ("mean", 2.25, fn () => V2.get (cMean, rw));
          eqReal ("median", 2.0, fn () => V2.get (cMed, rw));
          eqReal ("min", 1.0, fn () => V2.get (cMin, rw));
          eqReal ("max", 4.0, fn () => V2.get (cMax, rw));
          eqReal ("first", 1.0, fn () => V2.get (cFirst, rw));
          eqReal ("last", 4.0, fn () => V2.get (cLast, rw));
          Expect.eq Int.toString ("collect len", 4, fn () => List.length (V2.get (cColl, rw)));
          eqReal ("fold sum squares", 25.0, fn () => V2.get (cFold, rw));
          Expect.that ("std > 0", V2.get (cStd, rw) > 1.0 andalso V2.get (cVar, rw) > 1.0);
          Expect.that ("q75 >= 2.0", V2.get (cQ75, rw) >= 2.0)
        end),
      Test.it "equijoin, thetaJoin, semijoin, antijoin, rightJoin, fullJoin, rename, withColumn, delete, update" (fn () =>
        let
          val cId = Col.int "id"
          val cDid = Col.int "dept_id"
          val cDeptId = Col.int "did"
          val cDeptName = Col.string "dname"
          val cSal = Col.real "sal"
          val cTag = Col.string "tag"

          val emps = V2.fromColumnsWithKey (
            [Col.fromList cId [1, 2, 3],
             Col.fromList cDid [10, 20, 99],
             Col.fromList cSal [100.0, 200.0, 300.0]],
            [Col.any cId])
          val depts = V2.fromColumnsWithKey (
            [Col.fromList cDeptId [10, 30],
             Col.fromList cDeptName ["Eng", "HR"]],
            [Col.any cDeptId])

          val eqj = V2.equijoin [("dept_id", "did")] (emps, depts)
          val () = verifyFds ("equijoin", eqj)
          val rj = V2.rightJoin [("dept_id", "did")] (emps, depts)
          val () = verifyFds ("rightJoin", rj)
          val fj = V2.fullJoin [("dept_id", "did")] (emps, depts)
          val () = verifyFds ("fullJoin", fj)

          val ren = V2.rename [("dept_id", "did")] emps
          val () = verifyFds ("rename", ren)
          val semi = V2.semijoin (ren, depts)
          val () = verifyFds ("semijoin", semi)
          val anti = V2.antijoin (ren, depts)
          val () = verifyFds ("antijoin", anti)

          val smallA = V2.fromColumns [Col.fromList cId [1, 2]]
          val smallB = V2.fromColumns [Col.fromList cDeptId [1, 2]]
          val tj = V2.thetaJoin (fn (ra, rb) => V2.get (cId, ra) < V2.get (cDeptId, rb)) (smallA, smallB)
          val () = verifyFds ("thetaJoin", tj)

          val wc = V2.withColumn (cSal, Expr.mul (Expr.col cSal, Expr.litReal 2.0)) emps
          val () = verifyFds ("withColumn", wc)
          val upd = V2.update (Expr.eq (Expr.col cId, Expr.litInt 1),
                              [V2.assign (cSal, Expr.litReal 999.0)]) wc
          val () = verifyFds ("update", upd)
          val del1 = V2.delete (Expr.gt (Expr.col cSal, Expr.litReal 700.0)) upd
          val del2 = V2.deleteByKey [V2.bind (cId, 2)] del1

          val rThe = V2.fromColumns [Col.fromList cTag ["g", "g"], Col.fromList cDid [7, 7]]
          val gThe = V2.groupBy [Col.any cTag] [Agg.the (cDeptId, cDid)] rThe
          val () = V2.installPrinters ()
        in
          Expect.eq Int.toString ("equijoin nrows", 1, fn () => V2.nrows eqj);
          Expect.eq Int.toString ("rightJoin nrows", 2, fn () => V2.nrows rj);
          Expect.eq Int.toString ("fullJoin nrows", 4, fn () => V2.nrows fj);
          Expect.eq Int.toString ("semijoin nrows", 1, fn () => V2.nrows semi);
          Expect.eq Int.toString ("antijoin nrows", 2, fn () => V2.nrows anti);
          Expect.eq Int.toString ("thetaJoin nrows", 1, fn () => V2.nrows tj);
          eqReal ("update id=1 sal", 999.0,
            fn () => V2.get (cSal, Option.valOf (V2.lookupOne [V2.bind (cId, 1)] upd)));
          Expect.eq Int.toString ("delete + deleteByKey nrows", 1, fn () => V2.nrows del2);
          Expect.eq Int.toString ("Agg.the", 7, fn () => V2.get (cDeptId, List.hd (V2.rows gThe)))
        end)
    ]

  (* ---- 5. Tier 2 Window/Rolling/AsofJoin & Dynamic Pivot/Melt/Explode/Bridges ---- *)

  val wrangleTests =
    Test.describe "WindowAndWrangling" [
      Test.it "window (rowNumber, rank, denseRank, lag, cumsum, rolling) and asofJoin" (fn () =>
        let
          val cSym = Col.string "sym"
          val cTs = Col.int "ts"
          val cPx = Col.real "px"
          val cBid = Col.real "bid"
          val cRn = Col.int "rn"
          val cRk = Col.int "rk"
          val cDRk = Col.int "drk"
          val cPrev = Col.real "prev_px"
          val cCum = Col.real "cum_px"
          val cRoll = Col.real "roll2"

          val trades = V2.fromColumns [
            Col.fromList cSym ["AAPL", "AAPL", "AAPL", "AAPL"],
            Col.fromList cTs [10, 20, 20, 35],
            Col.fromList cPx [100.0, 102.0, 103.0, 105.0]
          ]
          val win = V2.window {
            partitionBy = [Col.any cSym],
            orderBy = [Order.asc (Col.any cTs)],
            funcs = [
              Win.rowNumber cRn,
              Win.rank cRk,
              Win.denseRank cDRk,
              Win.lag {out = cPrev, src = cPx, offset = 1, default = NONE},
              Win.cumsum (cCum, cPx),
              Win.rolling {out = cRoll, src = cPx, windowSize = 2, minPeriods = 2, aggOp = Win.RollMean}
            ]
          } trades
          val wrs = V2.orderedRows win

          val quotes = V2.fromColumns [
            Col.fromList cSym ["AAPL", "AAPL"],
            Col.fromList cTs [5, 18],
            Col.fromList cBid [99.5, 101.5]
          ] |> V2.orderBy [Order.asc (Col.any cTs)]

          val joined = V2.asofJoin {
            by = [Col.any cSym],
            leftOn = cTs,
            rightOn = cTs,
            direction = V2.Backward,
            tolerance = SOME (fn (lt, rt) => lt - rt <= 5)
          } (win, quotes)
          val jrs = V2.orderedRows joined
        in
          Expect.eq Int.toString ("row 2 rank (tie at ts=20)", 2, fn () => V2.get (cRk, List.nth (wrs, 2)));
          Expect.eq Int.toString ("row 3 rank (gap -> 4)", 4, fn () => V2.get (cRk, List.nth (wrs, 3)));
          Expect.eq Int.toString ("row 3 denseRank (no gap -> 3)", 3, fn () => V2.get (cDRk, List.nth (wrs, 3)));
          eqRealOpt ("row 0 roll2 is NONE (minPeriods=2)", NONE, fn () => V2.getOpt (cRoll, List.nth (wrs, 0)));
          eqReal ("row 1 roll2 mean", 101.0, fn () => V2.get (cRoll, List.nth (wrs, 1)));
          eqRealOpt ("asof row0 ts=10 minus 5 = 5 <= 5 -> 99.5", SOME 99.5, fn () => V2.getOpt (cBid, List.nth (jrs, 0)));
          eqRealOpt ("asof row3 ts=35 minus 18 = 17 > 5 -> NONE", NONE, fn () => V2.getOpt (cBid, List.nth (jrs, 3)))
        end),

      Test.it "dynamic pivot, melt, explode, fillMissing, describe, sample, Csv/Json/Sqlite/TableFmt" (fn () =>
        let
          val cDate = Col.string "date"
          val cTicker = Col.string "ticker"
          val cClose = Col.real "close"
          val longTbl = V2.fromColumns [
            Col.fromList cDate ["2024-01-01", "2024-01-01", "2024-01-02"],
            Col.fromList cTicker ["AAPL", "MSFT", "AAPL"],
            Col.fromList cClose [185.0, 370.0, 188.0]
          ]
          val wide = V2.pivot {index = [Col.any cDate], columns = "ticker", values = "close", agg = V2.PivotSum} longTbl
          val melted = V2.melt {idVars = [Col.any cDate], valueVars = ["AAPL", "MSFT"], varName = "ticker", valueName = "close"} wide
          val cleaned = V2.dropMissing [Col.any cClose] melted

          val cTags = Col.custom {name = "tags", ordHash = OrdHash.list OrdHash.string}
          val cTag = Col.string "tag"
          val cId = Col.int "id"
          val nested = V2.fromColumns [
            Col.fromList cId [1, 2],
            Col.fromList cTags [["a", "b"], []]
          ]
          val ex1 = V2.explode (cTags, cTag) nested
          val ex2 = V2.explodeOuter (cTags, cTag) nested

          (* CSV + JSON + SQLite round-trips *)
          val csvStr = "id,val,flag\n1,10.5,true\n2,NA,false\n3,30.0,true\n"
          val fromC = V2.fromCsvString Csv.defaultConfig csvStr
          val filled = V2.fillMissing (Col.any (Col.real "val"), V2.FillForward) fromC
          val desc = V2.describe filled
          val jsonRt = V2.fromJson (V2.toJson filled)
          val negRealTbl = V2.fromColumns [
            Col.fromList (Col.int "id") [1, 2],
            Col.fromList (Col.real "x") [~12.5, ~1.25E~5]
          ]
          val negJsonStr = Json.encode (V2.toJson negRealTbl)
          val negJsonRt = V2.fromJson (Json.decode negJsonStr)
          val db = Sqlite.openMemory ()
          val () = V2.toSqlite (db, "t_v2", true) filled
          val fromSql = V2.fromSqlite (db, "t_v2")
          val () = Sqlite.close db
          val txt = V2.formatString TableFmt.asciiConfig filled
        in
          Expect.eq Int.toString ("pivot rows", 2, fn () => V2.nrows wide);
          Expect.that ("pivot created dynamic columns", V2.hasColumn (wide, "AAPL") andalso V2.hasColumn (wide, "MSFT"));
          Expect.eq Int.toString ("melt/dropMissing round-trip rows", 3, fn () => V2.nrows cleaned);
          Expect.eq Int.toString ("explode rows", 2, fn () => V2.nrows ex1);
          Expect.eq Int.toString ("explodeOuter rows", 3, fn () => V2.nrows ex2);
          Expect.eq Int.toString ("describe cols", 3, fn () => V2.nrows desc);
          Expect.that ("TableFmt non-empty", String.size txt > 20);
          ParityHarness.assertParity ParityHarness.defaultTol [
            V2.toCanonical "roundtrip" filled,
            V2.toCanonical "roundtrip" jsonRt
          ];
          ParityHarness.assertParity ParityHarness.defaultTol [
            V2.toCanonical "neg-real-json" negRealTbl,
            V2.toCanonical "neg-real-json" negJsonRt
          ];
          Expect.that ("neg-real JSON uses '-' not '~'",
            not (CharVector.exists (fn c => c = #"~") negJsonStr));
          Expect.eq Int.toString ("sqlite rows", 3, fn () => V2.nrows fromSql)
        end),

      Test.it "FillGroupMean, FillBackward, FillConst, rollingRange, Nearest asofJoin, set ops & sample" (fn () =>
        let
          val cId = Col.int "id"
          val cGrp = Col.string "grp"
          val cVal = Col.real "v"
          val cDate = Col.date "dt"
          val cCumP = Col.real "cump"
          val cCumMn = Col.real "cummn"
          val cCumMx = Col.real "cummx"
          val cRollR = Col.real "roll_2d"
          val cFoldE = Col.real "fold_e"

          val d1 = CivilDate.fromYmd {year = 2024, month = 1, day = 1}
          val d2 = CivilDate.fromYmd {year = 2024, month = 1, day = 2}
          val d3 = CivilDate.fromYmd {year = 2024, month = 1, day = 5}

          val tbl = V2.fromColumnsWithKey (
            [Col.fromList cId [1, 2, 3, 4],
             Col.fromList cGrp ["A", "A", "B", "B"],
             Col.fromOptList cVal [SOME 10.0, NONE, SOME 20.0, SOME 40.0],
             Col.fromList cDate [d1, d2, d1, d3]],
            [Col.any cId])

          val fgm = V2.fillMissing (Col.any cVal, V2.FillGroupMean [Col.any cGrp]) tbl
          val fbw = V2.fillMissing (Col.any cVal, V2.FillBackward) tbl
          val fco = V2.fillMissing (Col.any cVal, V2.FillConst (V2.bind (cVal, ~1.0))) tbl

          val w = V2.window {
            partitionBy = [Col.any cGrp],
            orderBy = [Order.asc (Col.any cDate)],
            funcs = [
              Win.cumprod (cCumP, cVal),
              Win.cummin (cCumMn, cVal),
              Win.cummax (cCumMx, cVal),
              Win.rollingRange {
                out = cRollR, src = cVal, by = cDate,
                inWindow = fn (prevD, curD) =>
                  CivilDate.toRataDie curD - CivilDate.toRataDie prevD <= 2,
                aggOp = Win.RollSum
              }
            ]
          } fbw

          val lOrd = V2.fromColumns [Col.fromList cId [1, 2], Col.fromList cVal [10.0, 20.0]]
                     |> V2.orderBy [Order.asc (Col.any cVal)]
          val rOrd = V2.fromColumns [Col.fromList cGrp ["x", "y"], Col.fromList cVal [12.0, 19.0]]
                     |> V2.orderBy [Order.asc (Col.any cVal)]
          val near = V2.asofJoin {
            by = [], leftOn = cVal, rightOn = cVal,
            direction = V2.Nearest (fn (a, b) => Real.abs (a - b)),
            tolerance = NONE
          } (lOrd, rOrd)
          val nrs = V2.orderedRows near

          val s1 = V2.sample {n = 2, seed = 0w42, replace = false} tbl
          val s2 = V2.sample {n = 2, seed = 0w42, replace = false} tbl
          val rLeft = V2.fromColumns [Col.fromList cId [1, 2]]
          val rRight = V2.fromColumns [Col.fromList cId [2, 3]]
          val rInter = V2.intersect (rLeft, rRight)
          val rDiff = V2.difference (rLeft, rRight)
          val rProd = V2.product (V2.fromColumns [Col.fromList cId [1, 2]],
                                  V2.fromColumns [Col.fromList cGrp ["a", "b"]])
          val rFoldE = V2.groupBy [Col.any cGrp] [
            Agg.foldExpr {out = cFoldE, expr = Expr.mul (Expr.col cVal, Expr.litReal 2.0),
                          init = 0.0, step = fn (x, a) => x + a}
          ] fgm
        in
          eqReal ("FillGroupMean row2 = 10.0", 10.0,
            fn () => V2.get (cVal, Option.valOf (V2.lookupOne [V2.bind (cId, 2)] fgm)));
          eqReal ("FillBackward row2 = 20.0", 20.0,
            fn () => V2.get (cVal, Option.valOf (V2.lookupOne [V2.bind (cId, 2)] fbw)));
          eqReal ("FillConst row2 = ~1.0", ~1.0,
            fn () => V2.get (cVal, Option.valOf (V2.lookupOne [V2.bind (cId, 2)] fco)));
          eqReal ("rollingRange B row3 (5-1 > 2 -> 40.0)", 40.0,
            fn () => V2.get (cRollR, List.nth (V2.orderedRows w, 3)));
          Expect.eq (fn s => s) ("Nearest asof row0", "x", fn () => V2.get (cGrp, List.nth (nrs, 0)));
          Expect.eq (fn s => s) ("Nearest asof row1", "y", fn () => V2.get (cGrp, List.nth (nrs, 1)));
          ParityHarness.assertParity ParityHarness.defaultTol [
            V2.toCanonical "sample" s1, V2.toCanonical "sample" s2
          ];
          Expect.eq Int.toString ("intersect", 1, fn () => V2.nrows rInter);
          Expect.eq Int.toString ("difference", 1, fn () => V2.nrows rDiff);
          Expect.eq Int.toString ("product", 4, fn () => V2.nrows rProd);
          Expect.eq Int.toString ("foldExpr groups", 2, fn () => V2.nrows rFoldE)
        end)
    ]

  (* ---- 6. QuickCheck Algebraic Laws & Darwen FD Soundness ---- *)

  val propTests =
    Test.describe "QuickCheckLaws" [
      Test.property "set algebra laws and Darwen FD propagation soundness" (fn () =>
        Prop.forAll (Arb.pair (Arb.list (Arb.pair (Arb.int, Arb.int)),
                               Arb.list (Arb.pair (Arb.int, Arb.int)))) (fn (xs, ys) =>
          let
            val cA = Col.int "a"
            val cB = Col.int "b"
            val cC = Col.int "c"
            fun makeRel pairs =
              let
                val small = List.take (pairs, Int.min (12, List.length pairs))
                val as' = List.map (fn (x, _) => Int.mod (x, 6)) small
                val bs' = List.map (fn (_, y) => Int.mod (y, 6)) small
              in
                V2.fromColumns [Col.fromList cA as', Col.fromList cB bs']
              end
            val r1 = makeRel xs
            val r2 = makeRel ys
            (* Set laws *)
            val idem = ParityHarness.compareTables ParityHarness.defaultTol
              (V2.toCanonical "idem" (V2.union (r1, r1)), V2.toCanonical "idem" r1)
            val comm = ParityHarness.compareTables ParityHarness.defaultTol
              (V2.toCanonical "comm" (V2.union (r1, r2)), V2.toCanonical "comm" (V2.union (r2, r1)))
            (* FD propagation soundness across operators *)
            val r1Keyed = V2.dropDuplicates [Col.any cA] r1
            val rSel = V2.select (Expr.gt (Expr.col cA, Expr.litInt 1)) r1Keyed
            val rExt = V2.extend (cC, Expr.addInt (Expr.col cA, Expr.col cB)) rSel
            val rProj = V2.project [Col.any cA, Col.any cC] rExt
            val rGrp = V2.groupBy [Col.any cB] [Agg.count cA] rExt
            val () = verifyFds ("qc sel", rSel)
            val () = verifyFds ("qc ext", rExt)
            val () = verifyFds ("qc proj", rProj)
            val () = verifyFds ("qc grp", rGrp)
          in
            Prop.holds (#equal idem andalso #equal comm)
          end))
    ]

  val allTests =
    Test.describe "V2ColWitness" [
      colTests,
      exprTests,
      d6IndexTests,
      raFdTests,
      wrangleTests,
      propTests
    ]
end

val () = Suite.main V2Tests.allTests
