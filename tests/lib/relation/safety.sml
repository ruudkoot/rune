(* libraries: test/unit collections relation *)
(* Black-box negative safety tests for lib/relation: C1-C10 safety matrix
   (0/10 silent bugs), NaNKey, KeyConflict, and DoS/complexity bounds
   (maxCubeDims = 12, maxPlanDepth = 512, FdSet.maxExactProjectAttrs = 24). *)
structure RelationSafetyTest =
struct
  val check = Expect.that

  val cId = RelCol.int "id"
  val cIdReal = RelCol.real "id"
  val cName = RelCol.string "name"
  val cScore = RelCol.real "score"
  val cDept = RelCol.string "dept"
  val cMissing = RelCol.int "no_such_col"
  val cMissingStr = RelCol.string "no_such_str"

  fun isColNotFound (Rel.ColumnNotFound _) = true
    | isColNotFound _ = false

  fun isSchemaError (Rel.SchemaError _) = true
    | isSchemaError _ = false

  fun isTypeMismatch (RelCol.TypeMismatch _) = true
    | isTypeMismatch _ = false

  fun isKeyConflict (Rel.KeyConflict _) = true
    | isKeyConflict _ = false

  fun isNaNKey (Rel.NaNKey _) = true
    | isNaNKey _ = false

  fun isExecError (Rel.ExecError _) = true
    | isExecError _ = false

  fun baseEmp () =
    Rel.fromColumnsWithKey [RelCol.any cId]
      [RelCol.fromList cId [1, 2, 3],
       RelCol.fromList cName ["Alice", "Bob", "Carol"],
       RelCol.fromList cScore [10.0, 20.0, 30.0]]

  fun keylessEmp () =
    Rel.fromColumns
      [RelCol.fromList cId [1, 2, 3],
       RelCol.fromList cName ["Alice", "Bob", "Carol"],
       RelCol.fromList cScore [10.0, 20.0, 30.0]]

  (* C1: Misspelled column in select -> Rel.ColumnNotFound *)
  fun testC1 () =
    let
      val r = baseEmp ()
    in
      Expect.raises ("C1: select misspelled int col", isColNotFound,
        fn () => Rel.materialize (Rel.select (RelExpr.gt (RelExpr.col cMissing, RelExpr.litInt 0)) r));
      Expect.raises ("C1: select misspelled string col", isColNotFound,
        fn () => Rel.nrows (Rel.select (RelExpr.eq (RelExpr.col cMissingStr, RelExpr.litStr "x")) r))
    end

  (* C2: Misspelled column in project / projectNames / dropCols -> Rel.ColumnNotFound *)
  fun testC2 () =
    let
      val r = baseEmp ()
    in
      Expect.raises ("C2: project misspelled col", isColNotFound,
        fn () => Rel.materialize (Rel.project [RelCol.any cId, RelCol.any cMissing] r));
      Expect.raises ("C2: projectNames misspelled col", isColNotFound,
        fn () => Rel.materialize (Rel.projectNames ["id", "typo_col"] r));
      Expect.raises ("C2: dropCols misspelled col", isColNotFound,
        fn () => Rel.materialize (Rel.dropCols ["typo_col"] r))
    end

  (* C3: Type mismatch int vs real -> compile-time typed RelExpr AST + runtime RelCol.TypeMismatch on forged handle *)
  fun testC3 () =
    let
      val r = baseEmp ()
      (* RelExpr.eq (RelExpr.col cId, RelExpr.litReal 1.0) is statically rejected by SML's type system
         because cId : int RelCol.col and litReal : real RelExpr.t. *)
      val forgedRealId = RelCol.real "id"
    in
      Expect.raises ("C3: forged real witness against int col in select", isTypeMismatch,
        fn () => Rel.materialize (Rel.select (RelExpr.gt (RelExpr.col forgedRealId, RelExpr.litReal 1.0)) r));
      Expect.raises ("C3: forged real witness in getCol", isTypeMismatch,
        fn () => Rel.getCol forgedRealId r)
    end

  (* C4: Incompatible equijoin column types -> RelCol.TypeMismatch *)
  fun testC4 () =
    let
      val rLeft =
        Rel.fromColumns
          [RelCol.fromList cId [1, 2],
           RelCol.fromList cName ["a", "b"]]
      val rRightSameNameDiffType =
        Rel.fromColumns
          [RelCol.fromList cIdReal [1.0, 2.0],
           RelCol.fromList cDept ["eng", "ops"]]
      val cIdStr = RelCol.string "id_str"
      val rRightDiffName =
        Rel.fromColumns
          [RelCol.fromList cIdStr ["1", "2"],
           RelCol.fromList cDept ["eng", "ops"]]
    in
      Expect.raises ("C4: equijoin with incompatible column types", isTypeMismatch,
        fn () => Rel.materialize (Rel.equijoin [RelCol.any cId] (rLeft, rRightSameNameDiffType)));
      Expect.raises ("C4: equijoinOn int vs string", isTypeMismatch,
        fn () => Rel.materialize (Rel.equijoinOn [("id", "id_str")] (rLeft, rRightDiffName)));
      Expect.raises ("C4: naturalJoin incompatible shared column", isTypeMismatch,
        fn () => Rel.materialize (Rel.naturalJoin (rLeft, rRightSameNameDiffType)))
    end

  (* C5: Duplicate column in extend -> Rel.SchemaError; withCol overwrites explicitly *)
  fun testC5 () =
    let
      val r = baseEmp ()
      val expr = RelExpr.add (RelExpr.col cScore, RelExpr.litReal 1.0)
    in
      Expect.raises ("C5: extend duplicate column raises SchemaError", isSchemaError,
        fn () => Rel.materialize (Rel.extend (cScore, expr) r));
      let
        val r' = Rel.withCol (cScore, expr) r
        val xs = Vector.foldr (op ::) [] (Rel.getCol cScore r')
      in
        check ("C5 escape: withCol overwrites cleanly", Real.== (hd xs, 11.0))
      end
    end

  (* C6: Duplicate label in product -> Rel.SchemaError; crossJoinWithSuffix disambiguates *)
  fun testC6 () =
    let
      val r1 = Rel.fromColumns [RelCol.fromList cId [1, 2], RelCol.fromList cName ["a", "b"]]
      val r2 = Rel.fromColumns [RelCol.fromList cId [3, 4], RelCol.fromList cDept ["x", "y"]]
    in
      Expect.raises ("C6: product overlapping schema raises SchemaError", isSchemaError,
        fn () => Rel.materialize (Rel.product (r1, r2)));
      let
        val rCross = Rel.crossJoinWithSuffix {leftSuffix = "_l", rightSuffix = "_r"} (r1, r2)
      in
        check ("C6 escape: crossJoinWithSuffix produces 4 rows and 4 cols",
               Rel.nrows rCross = 4 andalso Rel.ncols rCross = 4
               andalso Rel.hasCol (rCross, "id_l") andalso Rel.hasCol (rCross, "id_r"))
      end
    end

  (* C7: Incompatible schemas in union / unionAll / intersect / difference *)
  fun testC7 () =
    let
      val r1 = Rel.fromColumns [RelCol.fromList cId [1], RelCol.fromList cName ["a"]]
      val rExtraCol = Rel.fromColumns [RelCol.fromList cId [1], RelCol.fromList cName ["a"], RelCol.fromList cScore [1.0]]
      val rDiffName = Rel.fromColumns [RelCol.fromList cId [1], RelCol.fromList cDept ["a"]]
      val rDiffType = Rel.fromColumns [RelCol.fromList cIdReal [1.0], RelCol.fromList cName ["a"]]
    in
      Expect.raises ("C7: union mismatched column count", isSchemaError,
        fn () => Rel.materialize (Rel.union (r1, rExtraCol)));
      Expect.raises ("C7: unionAll mismatched column name", isColNotFound,
        fn () => Rel.materialize (Rel.unionAll (r1, rDiffName)));
      Expect.raises ("C7: intersect mismatched column type", isTypeMismatch,
        fn () => Rel.materialize (Rel.intersect (r1, rDiffType)));
      Expect.raises ("C7: difference mismatched column count", isSchemaError,
        fn () => Rel.materialize (Rel.difference (r1, rExtraCol)))
    end

  (* C8: Non-comparable payload used as key -> compile-time OrdHash.t witness requirement *)
  fun testC8 () =
    let
      (* Non-eqtype ADT (contains real -> int function) cannot even construct a RelCol.custom
         without supplying an explicit {compare, hash, show} OrdHash.t witness. *)
      datatype fn_wrap = FnWrap of int * (int -> int)
      val fnOrd : fn_wrap OrdHash.t = {
        compare = fn (FnWrap (a, _), FnWrap (b, _)) => Int.compare (a, b),
        hash = fn FnWrap (a, _) => Word.fromInt a,
        show = fn FnWrap (a, _) => "fn(" ^ Int.toString a ^ ")"
      }
      val cFn = RelCol.custom {name = "fnw", ordHash = fnOrd}
      val r = Rel.fromColumnsWithKey [RelCol.any cFn]
                [RelCol.fromList cFn [FnWrap (1, fn x => x + 1), FnWrap (2, fn x => x + 2)]]
      val forgedIntFn = RelCol.int "fnw"
    in
      check ("C8: custom non-eqtype key works only with explicit OrdHash witness", Rel.nrows r = 2);
      Expect.raises ("C8: querying key with incompatible witness raises TypeMismatch", isTypeMismatch,
        fn () => Rel.lookupRow (forgedIntFn, 1) r)
    end

  (* C9: project / projectNames / dropCols dropping candidate key without implied FD -> Rel.SchemaError *)
  fun testC9 () =
    let
      val r = baseEmp ()
      val cCode = RelCol.string "code"
      val u = FdSet.setFromList ["id", "code", "name"]
      val biFds = FdSet.fromList [
        {lhs = FdSet.setFromList ["id"], rhs = FdSet.setFromList ["code", "name"]},
        {lhs = FdSet.setFromList ["code"], rhs = FdSet.setFromList ["id"]}
      ]
      val rBiKey = Rel.fromColumnsRaw {
        columns = [RelCol.fromList cId [1, 2],
                   RelCol.fromList cCode ["A", "B"],
                   RelCol.fromList cName ["Alice", "Bob"]],
        fds = biFds,
        rejectNaN = true
      }
      val rFree = keylessEmp ()
    in
      Expect.raises ("C9: project dropping key raises SchemaError", isSchemaError,
        fn () => Rel.materialize (Rel.project [RelCol.any cName] r));
      Expect.raises ("C9: projectNames dropping key raises SchemaError", isSchemaError,
        fn () => Rel.materialize (Rel.projectNames ["name", "score"] r));
      Expect.raises ("C9: dropCols dropping key raises SchemaError", isSchemaError,
        fn () => Rel.materialize (Rel.dropCols ["id"] r));
      (* Positive escape hatch: projectDroppingKeys *)
      let
        val rLossy = Rel.projectDroppingKeys [RelCol.any cName] r
      in
        check ("C9 escape: projectDroppingKeys succeeds",
               Rel.nrows rLossy = 3 andalso Rel.colNames rLossy = ["name"])
      end;
      (* Positive implied surviving key: id <-> code, so projecting onto [code, name] preserves key *)
      let
        val rImplied = Rel.project [RelCol.any cCode, RelCol.any cName] rBiKey
      in
        check ("C9 positive: implied surviving candidate key succeeds",
               Rel.nrows rImplied = 2 andalso Rel.isSuperkey [RelCol.any cCode] rImplied
               andalso not (FdSet.isEmpty (Rel.fds rImplied))
               andalso FdSet.setSubset (FdSet.setFromList ["id", "code", "name"], u))
      end;
      (* Positive keyless scan: projects freely *)
      let
        val rKeyless = Rel.project [RelCol.any cName] rFree
      in
        check ("C9 positive: keyless relation projects freely",
               Rel.nrows rKeyless = 3 andalso Rel.colNames rKeyless = ["name"])
      end
    end

  (* C10: Accessing projected-away column downstream -> Rel.ColumnNotFound *)
  fun testC10 () =
    let
      val rProj = Rel.project [RelCol.any cId, RelCol.any cName] (baseEmp ())
    in
      Expect.raises ("C10: select on projected-away col", isColNotFound,
        fn () => Rel.materialize (Rel.select (RelExpr.gt (RelExpr.col cScore, RelExpr.litReal 0.0)) rProj));
      Expect.raises ("C10: getCol on projected-away col", isColNotFound,
        fn () => Rel.getCol cScore rProj);
      Expect.raises ("C10: lookupRow on projected-away col", isColNotFound,
        fn () => Rel.lookupRow (cScore, 10.0) rProj);
      Expect.raises ("C10: rowGet on projected-away col", isColNotFound,
        fn () => Rel.rowGet cScore (Rel.rowAt (rProj, 0)))
    end

  (* NaNKey & KeyConflict *)
  fun testNanAndKeyConflict () =
    let
      val nanVal = 0.0 / 0.0
      val rStrict = Rel.fromColumnsWithKey [RelCol.any cScore]
                      [RelCol.fromList cScore [1.0, 2.0],
                       RelCol.fromList cName ["a", "b"]]
      val rPermissive = Rel.addKey [RelCol.any cScore]
                          (Rel.withRejectNaN false
                             (Rel.fromColumns
                                [RelCol.fromList cScore [1.0, nanVal],
                                 RelCol.fromList cName ["a", "b"]]))
    in
      Expect.raises ("NaNKey: fromColumnsWithKey with NaN raises NaNKey", isNaNKey,
        fn () => Rel.fromColumnsWithKey [RelCol.any cScore]
                   [RelCol.fromList cScore [1.0, nanVal], RelCol.fromList cName ["a", "b"]]);
      Expect.raises ("NaNKey: lookupReal with NaN on rejectNaN=true raises NaNKey", isNaNKey,
        fn () => Rel.lookupReal (cScore, nanVal) rStrict);
      Expect.raises ("NaNKey: lookupRow with NaN on rejectNaN=true raises NaNKey", isNaNKey,
        fn () => Rel.lookupRow (cScore, nanVal) rStrict);
      Expect.raises ("OrdHash.realStrict raises OrdHash.NaNKey",
        fn OrdHash.NaNKey _ => true | _ => false,
        fn () => #compare OrdHash.realStrict (nanVal, 1.0));
      check ("rejectNaN=false accepts NaN lookup",
             List.length (Rel.lookupReal (cScore, nanVal) rPermissive) = 1);
      Expect.raises ("KeyConflict: duplicate key in fromColumnsWithKey", isKeyConflict,
        fn () => Rel.fromColumnsWithKey [RelCol.any cId]
                   [RelCol.fromList cId [1, 1], RelCol.fromList cName ["a", "b"]]);
      Expect.raises ("KeyConflict: addKey on non-unique column", isKeyConflict,
        fn () => Rel.addKey [RelCol.any cName]
                   (Rel.fromColumns [RelCol.fromList cId [1, 2], RelCol.fromList cName ["dup", "dup"]]));
      Expect.raises ("KeyConflict: withFds violated by data", isKeyConflict,
        fn () => Rel.withFds
                   (FdSet.fromList [{lhs = FdSet.setFromList ["name"], rhs = FdSet.setFromList ["id"]}])
                   (Rel.fromColumns [RelCol.fromList cId [1, 2], RelCol.fromList cName ["dup", "dup"]]))
    end

  (* Bounds: maxCubeDims = 12, maxPlanDepth = 512, FdSet.maxExactProjectAttrs = 24 *)
  fun testComplexityAndDosBounds () =
    let
      val cols13 = List.tabulate (13, fn i => RelCol.int ("d" ^ Int.toString i))
      val colDatas13 = List.map (fn c => RelCol.fromList c [1]) cols13
      val r13 = Rel.fromColumns colDatas13
      val cols3 = List.take (cols13, 3)
      val r3 = Rel.fromColumns (List.take (colDatas13, 3))
      val cCnt = RelCol.int "cnt"

      (* Plan depth > 512 *)
      val rBase = Rel.fromColumns [RelCol.fromList cId [1, 2, 3]]
      val predTrue = RelExpr.gt (RelExpr.col cId, RelExpr.litInt 0)
      fun nestSelect (0, acc) = acc
        | nestSelect (k, acc) = nestSelect (k - 1, Rel.select predTrue acc)
      val rDeep = nestSelect (520, rBase)

      (* FdSet.maxExactProjectAttrs = 24 bounded fallback on 25 attributes *)
      val attrs25 = List.tabulate (25, fn i => "a" ^ Int.toString i)
      val u25 = FdSet.setFromList attrs25
      val keep25 = FdSet.setFromList (List.take (attrs25, 10))
      val fds25 = FdSet.fromList [
        {lhs = FdSet.setFromList ["a0"], rhs = FdSet.setFromList ["a1", "a10"]},
        {lhs = FdSet.setFromList ["a10"], rhs = FdSet.setFromList ["a2"]},
        {lhs = FdSet.setFromList ["a2"], rhs = FdSet.setFromList ["a3"]}
      ]
      val proj25 = FdSet.propagateProject {universe = u25, keep = keep25, fds = fds25}
    in
      Expect.raises ("maxCubeDims = 12 rejects 13-dim cube", isExecError,
        fn () => Rel.materialize (Rel.cube (List.map RelCol.any cols13) [RelExpr.Agg.count cCnt] r13));
      check ("cube with 3 <= 12 dims succeeds with 8 cuboids",
             Rel.nrows (Rel.cube (List.map RelCol.any cols3) [RelExpr.Agg.count cCnt] r3) = 8);
      Expect.raises ("maxPlanDepth = 512 rejects depth 520 plan", isExecError,
        fn () => Rel.materialize rDeep);
      Expect.eq Int.toString ("FdSet.maxExactProjectAttrs = 24", 24, fn () => FdSet.maxExactProjectAttrs);
      check ("FdSet.propagateProject bounded fallback for >24 attrs succeeds soundly",
             FdSet.implies (proj25, {lhs = FdSet.setFromList ["a0"], rhs = FdSet.setFromList ["a1"]})
             andalso List.all (fn {lhs, rhs} =>
               FdSet.setSubset (lhs, keep25) andalso FdSet.setSubset (rhs, keep25)) (FdSet.toList proj25))
    end

  (* Audit safety regressions: lazy withRejectNaN, index invalidation, overflow-safe slice, duplicate args *)
  fun testAuditSafetyRegressions () =
    let
      val nanVal = 0.0 / 0.0
      val rWithNan =
        Rel.fromColumns
          [RelCol.fromList cScore [1.0, nanVal],
           RelCol.fromList cName ["a", "b"]]
      (* Build permissive hash + ordered indexes first, then flip rejectNaN = true *)
      val rPermIdx = Rel.buildOrderedIndex cScore (Rel.buildHashIndex [RelCol.any cScore] rWithNan)
      val rNowStrict = Rel.withRejectNaN true rPermIdx

      (* Lazy relation with withRejectNaN true must keep flag across materialize / materializeWith / orderBy *)
      val rLazy = Rel.select (RelExpr.eq (RelExpr.col cName, RelExpr.litStr "a")) rWithNan
      val rLazyStrict = Rel.withRejectNaN true rLazy
      val rLazyMat = Rel.materialize rLazyStrict
      val rLazyMatCfg = Rel.materializeWith RelPlan.defaultConfig rLazyStrict
      val rLazyOrd = Rel.orderBy [RelExpr.Order.asc cName] rLazyStrict

      val maxIntVal = case Int.maxInt of SOME m => m | NONE => 1000000000
      val ordEmp = Rel.orderBy [RelExpr.Order.asc cId] (baseEmp ())
      val cCnt = RelCol.int "cnt"
    in
      check ("withRejectNaN true on lazy Rel survives materialize/materializeWith/orderBy",
             Rel.rejectNaN rLazyMat
             andalso Rel.rejectNaN rLazyMatCfg
             andalso Rel.rejectNaN (Rel.toRel rLazyOrd));
      Expect.raises ("withRejectNaN true invalidates cached hash index containing NaN", isNaNKey,
        fn () => Rel.lookupReal (cScore, 1.0) rNowStrict);
      Expect.raises ("withRejectNaN true invalidates cached ordered index containing NaN", isNaNKey,
        fn () => Rel.rangeRows (cScore, SOME 0.0, SOME 2.0, {inclusiveLo = true, inclusiveHi = true}) rNowStrict);
      Expect.raises ("orderedSlice (maxInt, 1) raises Subscript without Overflow",
        fn Subscript => true | _ => false,
        fn () => Rel.orderedSlice (maxIntVal, 1) ordEmp);
      Expect.raises ("renameCols duplicate source column raises SchemaError", isSchemaError,
        fn () => Rel.renameCols [("id", "id1"), ("id", "id2")] (baseEmp ()));
      Expect.raises ("rollup duplicate grouping column raises SchemaError", isSchemaError,
        fn () => Rel.rollup [RelCol.any cId, RelCol.any cId] [RelExpr.Agg.count cCnt] (baseEmp ()));
      Expect.raises ("cube duplicate grouping column raises SchemaError", isSchemaError,
        fn () => Rel.cube [RelCol.any cId, RelCol.any cId] [RelExpr.Agg.count cCnt] (baseEmp ()))
    end

  val tests =
    Test.describe "relation/safety"
      [Test.it "C1-select-missing-col" testC1,
       Test.it "C2-project-missing-col" testC2,
       Test.it "C3-type-mismatch" testC3,
       Test.it "C4-equijoin-incompatible-types" testC4,
       Test.it "C5-extend-duplicate-col" testC5,
       Test.it "C6-product-overlapping-schema" testC6,
       Test.it "C7-union-incompatible-schemas" testC7,
       Test.it "C8-key-witness-requirement" testC8,
       Test.it "C9-project-dropping-candidate-key" testC9,
       Test.it "C10-projected-away-col-downstream" testC10,
       Test.it "nan-key-and-key-conflict" testNanAndKeyConflict,
       Test.it "maxCubeDims-maxPlanDepth-maxExactProjectAttrs" testComplexityAndDosBounds,
       Test.it "audit-safety-regressions" testAuditSafetyRegressions]
end

structure RelationSafetyMain = Main (struct val name = "relation/safety" val tests = RelationSafetyTest.tests end)
val () = RelationSafetyMain.main ()
