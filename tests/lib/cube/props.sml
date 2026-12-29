(* libraries: test/unit test/property random collections calendar rational relation cube *)
(* QuickCheck property laws for lib/cube:
   1. Tri-mode equivalence (ModeRolap = ModeMolap = ModeHolap) on random queries & fact subsets.
   2. HRU covers soundness & adviseHru strict budgetBytes / maxCuboids caps.
   3. RelIvm Cube.applyDelta == full Cube.refresh over random insert/delete batches.
   4. Exact Rational.t UPDATE CUBE allocation sum conservation across all 4 modes.
   5. MdxParse.parseSelect (MdxAst.queryToString q) = q AST round-trip.
   6. CubeVal Empty arithmetic algebraic laws & total-order/equality axioms. *)
structure CubePropsTest =
struct
  fun approx (a : real, b : real) : bool =
    Real.abs (a - b) <= 1.0E~8 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun cellValApproxEq (a : CubeVal.cell_val, b : CubeVal.cell_val) : bool =
    case (a, b) of
      (CubeVal.VReal ra, CubeVal.VReal rb) =>
        if Real.isNan ra andalso Real.isNan rb then true
        else if not (Real.isFinite ra) orelse not (Real.isFinite rb) then
          CubeVal.compare (a, b) = EQUAL
        else approx (ra, rb)
    | _ => CubeVal.equal (a, b)

  fun cellSetApproxEq (cs1 : CellSet.t, cs2 : CellSet.t) : bool =
    let
      val n1 = CellSet.axisCount cs1
      val n2 = CellSet.axisCount cs2
      fun axEq i =
        let
          val a1 = CellSet.axisAt (cs1, i)
          val a2 = CellSet.axisAt (cs2, i)
          val p1 = #positions a1
          val p2 = #positions a2
          fun posEq j =
            let
              val m1 = #members (Vector.sub (p1, j))
              val m2 = #members (Vector.sub (p2, j))
            in
              List.map #uniqueName m1 = List.map #uniqueName m2
            end
        in
          MdxAst.axisOrdinal (#axisId a1) = MdxAst.axisOrdinal (#axisId a2)
          andalso Vector.length p1 = Vector.length p2
          andalso List.all posEq (List.tabulate (Vector.length p1, fn j => j))
        end
      val c1 = CellSet.cellCount cs1
      val c2 = CellSet.cellCount cs2
      fun cellEq i =
        cellValApproxEq (#value (CellSet.cellByOrdinal (cs1, i)),
                         #value (CellSet.cellByOrdinal (cs2, i)))
    in
      n1 = n2
      andalso c1 = c2
      andalso List.all axEq (List.tabulate (n1, fn i => i))
      andalso List.all cellEq (List.tabulate (c1, fn i => i))
    end

  (* Shared fixture dimensions & schema for Properties 1 and 3 *)
  val geoKeys = Vector.fromList ["NYC", "BOS", "SFO", "LAX"]
  val prodKeys = Vector.fromList ["P1", "P2", "P3"]

  fun makeStarFixture () =
    let
      val cGeoKey = RelCol.string "geo_key"
      val cRegion = RelCol.string "region"
      val geoTbl =
        Rel.fromColumns [
          RelCol.fromList cGeoKey ["NYC", "BOS", "SFO", "LAX"],
          RelCol.fromList cRegion ["East", "East", "West", "West"]
        ]
      val geoHier =
        CubeDim.buildBalanced {
          dimName = "Geo",
          hierName = "Geo",
          hasAll = true,
          allCaption = "All",
          levels = [
            {name = "Region", keyCol = RelCol.any cRegion, nameCol = NONE,
             orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
            {name = "City", keyCol = RelCol.any cGeoKey, nameCol = NONE,
             orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
          ],
          table = geoTbl
        }
      val geoDim =
        CubeDim.makeDimension {
          name = "Geo",
          keyCol = RelCol.any cGeoKey,
          hierarchies = [geoHier],
          sourceTable = SOME geoTbl
        }

      val cProdKey = RelCol.string "prod_key"
      val cCat = RelCol.string "cat"
      val prodTbl =
        Rel.fromColumns [
          RelCol.fromList cProdKey ["P1", "P2", "P3"],
          RelCol.fromList cCat ["Tech", "Tech", "Office"]
        ]
      val prodHier =
        CubeDim.buildBalanced {
          dimName = "Prod",
          hierName = "Prod",
          hasAll = true,
          allCaption = "All",
          levels = [
            {name = "Category", keyCol = RelCol.any cCat, nameCol = NONE,
             orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
            {name = "SKU", keyCol = RelCol.any cProdKey, nameCol = NONE,
             orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
          ],
          table = prodTbl
        }
      val prodDim =
        CubeDim.makeDimension {
          name = "Prod",
          keyCol = RelCol.any cProdKey,
          hierarchies = [prodHier],
          sourceTable = SOME prodTbl
        }

      val mSales = CubeSchema.measure {name = "Sales", sourceCol = "sales", aggKind = CubeSchema.AggSum}
      val mAvg = CubeSchema.measure {name = "AvgSales", sourceCol = "sales", aggKind = CubeSchema.AggAvg}
      val mCnt : CubeSchema.measure_def = {
        name = "Cnt",
        sourceCol = "sales",
        aggKind = CubeSchema.AggCount,
        precision = CubeSchema.PrecInt64,
        formatString = NONE,
        visible = true,
        timeDim = NONE,
        accountDim = NONE,
        nonEmptyBehavior = [],
        description = ""
      }
      val mExact = CubeSchema.rationalMeasure {name = "ExactAmt", sourceCol = "exact_amt", aggKind = CubeSchema.AggSum}

      val schema : CubeSchema.cube_def = {
        name = "PropSales",
        description = "Property test cube",
        measureGroups = [{
          name = "SalesMG",
          factTable = "fact_sales",
          dimUsages = [
            CubeSchema.dimUsage {roleName = "Geo", dimName = "Geo", factKeyCol = "geo_key", dimKeyCol = "geo_key"},
            CubeSchema.dimUsage {roleName = "Prod", dimName = "Prod", factKeyCol = "prod_key", dimKeyCol = "prod_key"}
          ],
          measures = [mSales, mAvg, mCnt, mExact],
          ignoreUnrelatedDims = false
        }],
        calcMembers = [],
        namedSets = [],
        mdxScript = NONE,
        perspectives = [],
        defaultMeasure = SOME "Sales",
        defaultDialect = CubeSchema.DialectSsas
      }
    in
      (schema, [geoDim, prodDim])
    end

  type fact_row = int * int * int * int (* geoIdx, prodIdx, cents, exactNum *)

  fun rowsToFactRel (rows : fact_row list) : Rel.t =
    let
      val cGeo = RelCol.string "geo_key"
      val cProd = RelCol.string "prod_key"
      val cSales = RelCol.real "sales"
      val cExact = RelCol.rational "exact_amt"
    in
      if List.null rows then
        Rel.empty [RelCol.any cGeo, RelCol.any cProd, RelCol.any cSales, RelCol.any cExact]
      else
        Rel.fromColumns [
          RelCol.fromList cGeo (List.map (fn (g, _, _, _) => Vector.sub (geoKeys, g)) rows),
          RelCol.fromList cProd (List.map (fn (_, p, _, _) => Vector.sub (prodKeys, p)) rows),
          RelCol.fromList cSales (List.map (fn (_, _, s, _) => Real.fromInt s / 4.0) rows),
          RelCol.fromList cExact (List.map (fn (_, _, _, qn) => Rational.make (IntInf.fromInt qn, IntInf.fromInt 3)) rows)
        ]
    end

  val genFactRow : fact_row Gen.gen =
    Gen.map (fn ((g, p), (s, q)) => (g, p, s, q))
      (Gen.pair (Gen.pair (Gen.intRange (0, 3), Gen.intRange (0, 2)),
                 Gen.pair (Gen.intRange (1, 100), Gen.intRange (~20, 40))))

  (* ---- 1. Tri-mode equivalence: ModeRolap = ModeMolap = ModeHolap ---- *)
  fun propTriModeEquivalence () =
    let
      val (schema, dims) = makeStarFixture ()
      val measNames = Vector.fromList ["Sales", "AvgSales", "Cnt", "ExactAmt"]
      val geoSets = Vector.fromList [
        "{[Geo].[Geo].[All]}",
        "{[Geo].[Geo].[Region].Members}",
        "{[Geo].[Geo].[City].Members}",
        "{[Geo].[Geo].[All], [Geo].[Geo].[Region].[East], [Geo].[Geo].[City].[SFO]}"
      ]
      val prodSets = Vector.fromList [
        "{[Prod].[Prod].[All]}",
        "{[Prod].[Prod].[Category].Members}",
        "{[Prod].[Prod].[SKU].Members}"
      ]
      val slicers = Vector.fromList [
        "",
        " WHERE ([Geo].[Geo].[Region].[East])",
        " WHERE ([Prod].[Prod].[Category].[Tech])",
        " WHERE ([Geo].[Geo].[City].[NYC], [Prod].[Prod].[SKU].[P1])"
      ]
      val genQSpec =
        Gen.pair (Gen.pair (Gen.intRange (0, 3), Gen.intRange (0, 3)),
                  Gen.pair (Gen.intRange (0, 2), Gen.pair (Gen.intRange (0, 3), Gen.bool)))
      val genFacts = Gen.listOf (Gen.intRange (0, 10)) genFactRow
    in
      Prop.forAllGen
        (Gen.pair (genFacts, genQSpec),
         fn (rs, ((mI, gI), (pI, (sI, ne)))) =>
           "rows=" ^ Int.toString (List.length rs)
           ^ ", m=" ^ Vector.sub (measNames, mI)
           ^ ", g=" ^ Int.toString gI ^ ", p=" ^ Int.toString pI
           ^ ", s=" ^ Int.toString sI ^ ", ne=" ^ Bool.toString ne)
        (fn (rows, ((mI, gI), (pI, (sI, nonEmpty)))) =>
          let
            val factRel = rowsToFactRel rows
            val baseCube =
              Cube.build {schema = schema, dimensions = dims, facts = [("SalesMG", Cube.FactRel factRel)]}
            val cubeRolap = Cube.withMode CubeStore.ModeRolap baseCube
            val cubeMolap = Cube.withMode CubeStore.ModeMolap baseCube
            (* HOLAP with Region/Category covering cuboid: hits MOLAP for level <= 1, falls back to ROLAP for level 2 *)
            val cubeHolap =
              Cube.materializeCuboids ("SalesMG", [[("Geo", 1), ("Prod", 1)]])
                (Cube.withMode CubeStore.ModeHolap baseCube)

            val neStr = if nonEmpty then "NON EMPTY " else ""
            val mStr = "[Measures].[" ^ Vector.sub (measNames, mI) ^ "]"
            val colStr = "CrossJoin({" ^ mStr ^ "}, " ^ Vector.sub (geoSets, gI) ^ ")"
            val rowStr = Vector.sub (prodSets, pI)
            val mdx =
              "SELECT " ^ neStr ^ colStr ^ " ON COLUMNS, " ^ neStr ^ rowStr ^ " ON ROWS FROM [PropSales]"
              ^ Vector.sub (slicers, sI)

            val csR = Cube.executeMdx cubeRolap mdx
            val csM = Cube.executeMdx cubeMolap mdx
            val csH = Cube.executeMdx cubeHolap mdx
          in
            Prop.holds (cellSetApproxEq (csR, csM) andalso cellSetApproxEq (csR, csH))
          end)
    end

  (* ---- 2. HRU covers soundness & adviseHru strict budgetBytes / maxCuboids caps ---- *)
  fun propHruCoversAndCaps () =
    let
      val genCuboidId =
        Gen.map (fn (a, (b, c)) => [("A", a), ("B", b), ("C", c)])
          (Gen.pair (Gen.intRange (0, 3), Gen.pair (Gen.intRange (0, 3), Gen.intRange (0, 3))))
      val genBudgetSpec =
        Gen.pair (Gen.pair (Gen.intRange (10, 4000), Gen.intRange (16, 64)),
                  Gen.pair (Gen.intRange (0, 6000), Gen.intRange (0, 10)))

      fun lookupDepth ([], _) = 0
        | lookupDepth ((d, l) :: rest, target) =
            if d = target then l else lookupDepth (rest, target)

      fun specCovers (u, q) =
        List.all (fn (dq, lq) => lookupDepth (u, dq) >= lq) q
    in
      Prop.forAllGen
        (Gen.pair (Gen.triple (genCuboidId, genCuboidId, genCuboidId), genBudgetSpec),
         fn ((u, v, w), ((rows, bpc), (budget, maxC))) =>
           "rows=" ^ Int.toString rows ^ ", budget=" ^ Int.toString budget ^ ", maxC=" ^ Int.toString maxC)
        (fn ((u, v, w), ((baseRows, bpc), (budget, maxC))) =>
          let
            (* Partial-order soundness on covers (including case-insensitive role names) *)
            val uLower = List.map (fn (d, l) => (String.map Char.toLower d, l)) u
            val covSpecOk =
              CubeStore.covers (u, v) = specCovers (u, v)
              andalso CubeStore.covers (uLower, v) = CubeStore.covers (u, v)
            val reflOk = CubeStore.covers (u, u)
            val transOk =
              not (CubeStore.covers (u, v) andalso CubeStore.covers (v, w))
              orelse CubeStore.covers (u, w)

            (* adviseHru strict budget & maxCuboids caps *)
            val plan =
              CubeStore.adviseHru {
                dims = [("A", [1, 3, 9]), ("B", [1, 4, 16]), ("C", [1, 5])],
                baseFactRows = baseRows,
                bytesPerCell = bpc,
                budgetBytes = budget,
                maxCuboids = maxC,
                workload = NONE
              }
            val capsOk =
              List.length (#selected plan) <= maxC
              andalso #estimatedBytes plan <= budget
              andalso #estimatedSpeedup plan >= 1.0
              andalso #latticeNodes plan > 0
          in
            Prop.holds (covSpecOk andalso reflOk andalso transOk andalso capsOk)
          end)
    end

  (* ---- 3. RelIvm Cube.applyDelta == full Cube.refresh over random insert/delete batches ---- *)
  fun propIvmApplyDeltaMatchesRefresh () =
    let
      val (schema, dims) = makeStarFixture ()
      val genBatch =
        Gen.triple (Gen.listOf (Gen.intRange (0, 8)) genFactRow,
                    Gen.listOf (Gen.intRange (0, 5)) genFactRow,
                    Gen.listOf (Gen.intRange (0, 3)) (Gen.intRange (0, 100)))

      fun pickDeletions ([], _) = ([], [])
        | pickDeletions (xs, []) = (xs, [])
        | pickDeletions (xs, idx :: rest) =
            let
              val n = List.length xs
              val k = idx mod n
              fun splitAt (0, y :: ys) = (y, ys)
                | splitAt (i, y :: ys) =
                    let val (picked, rem) = splitAt (i - 1, ys)
                    in (picked, y :: rem) end
                | splitAt (_, []) = raise Fail "unreachable"
              val (delRow, remRows) = splitAt (k, xs)
              val (finalKept, dels) = pickDeletions (remRows, rest)
            in
              (finalKept, delRow :: dels)
            end
    in
      Prop.forAllGen
        (genBatch,
         fn (init, ins, delIdxs) =>
           "init=" ^ Int.toString (List.length init)
           ^ ", ins=" ^ Int.toString (List.length ins)
           ^ ", dels=" ^ Int.toString (List.length delIdxs))
        (fn (initRows, insRows, delIdxs) =>
          let
            val (keptInit, delRows) = pickDeletions (initRows, delIdxs)
            val finalRows = keptInit @ insRows

            val cInit0 =
              Cube.build {schema = schema, dimensions = dims,
                          facts = [("SalesMG", Cube.FactRel (rowsToFactRel initRows))]}
            val cInit =
              Cube.materializeCuboids ("SalesMG", [[("Geo", 2), ("Prod", 2)], [("Geo", 1), ("Prod", 1)]])
                (Cube.withMode CubeStore.ModeHolap cInit0)
            val cDelta =
              Cube.applyDelta {
                measureGroup = "SalesMG",
                insertions = rowsToFactRel insRows,
                deletions = rowsToFactRel delRows
              } cInit

            val cRebuilt0 =
              Cube.build {schema = schema, dimensions = dims,
                          facts = [("SalesMG", Cube.FactRel (rowsToFactRel finalRows))]}
            val cRebuilt =
              Cube.refresh
                (Cube.materializeCuboids ("SalesMG", [[("Geo", 2), ("Prod", 2)], [("Geo", 1), ("Prod", 1)]])
                   (Cube.withMode CubeStore.ModeHolap cRebuilt0))

            val q1 = "SELECT {[Measures].[Sales], [Measures].[AvgSales], [Measures].[Cnt], [Measures].[ExactAmt]} ON COLUMNS, {[Geo].[Geo].[All], [Geo].[Geo].[Region].Members, [Geo].[Geo].[City].Members} ON ROWS FROM [PropSales]"
            val q2 = "SELECT {[Measures].[Sales], [Measures].[ExactAmt]} ON COLUMNS, {[Prod].[Prod].[Category].Members} ON ROWS FROM [PropSales] WHERE ([Geo].[Geo].[Region].[East])"
            val q3 = "SELECT {[Measures].[Sales]} ON COLUMNS, {[Geo].[Geo].[City].Members} ON ROWS FROM [PropSales] WHERE ([Prod].[Prod].[SKU].[P2])"

            val ok1 = cellSetApproxEq (Cube.executeMdx cDelta q1, Cube.executeMdx cRebuilt q1)
            val ok2 = cellSetApproxEq (Cube.executeMdx cDelta q2, Cube.executeMdx cRebuilt q2)
            val ok3 = cellSetApproxEq (Cube.executeMdx cDelta q3, Cube.executeMdx cRebuilt q3)
          in
            Prop.holds (ok1 andalso ok2 andalso ok3)
          end)
    end

  (* ---- 4. Exact Rational.t UPDATE CUBE allocation sum conservation across all 4 modes ---- *)
  fun propWritebackExactConservation () =
    let
      val modes = Vector.fromList [
        MdxAst.UseEqualAllocation,
        MdxAst.UseEqualIncrement,
        MdxAst.UseWeightedAllocation,
        MdxAst.UseWeightedIncrement
      ]
      val genRat =
        Gen.map2 (fn (n, d) => Rational.make (IntInf.fromInt n, IntInf.fromInt d))
          (Gen.intRange (~200, 200), Gen.intRange (1, 17))
      val genPosRat =
        Gen.map2 (fn (n, d) => Rational.make (IntInf.fromInt n, IntInf.fromInt d))
          (Gen.intRange (1, 100), Gen.intRange (1, 11))
      val genLeafList =
        Gen.listOf (Gen.intRange (1, 8)) (Gen.pair (genRat, genPosRat))
    in
      Prop.forAllGen
        (Gen.triple (Gen.elements modes, genLeafList, genRat),
         fn (_, ls, tgt) =>
           "k=" ^ Int.toString (List.length ls) ^ ", target=" ^ Rational.toString tgt)
        (fn (mode, leafVals, targetQ) =>
          let
            val k = List.length leafVals
            val currQ = List.foldl (fn ((v, _), acc) => Rational.+ (v, acc)) Rational.zero leafVals
            fun mkLeaf (i, (v, w)) =
              (("Amt", [("D", i + 1)]),
               CubeVal.VRational v,
               SOME (CubeVal.VRational w))
            fun mapi _ [] = []
              | mapi i (x :: xs) = mkLeaf (i, x) :: mapi (i + 1) xs
            val leaves = mapi 0 leafVals
            val res =
              CubeWriteback.allocate {
                allocMode = mode,
                precision = CubeSchema.PrecRational,
                currentTotal = CubeVal.VRational currQ,
                targetValue = CubeVal.VRational targetQ,
                leaves = leaves,
                maxLeaves = 32
              } (CubeWriteback.empty "prop")
            val expectedDelta = Rational.- (targetQ, currQ)
            val sumMapQ =
              List.foldl (fn ((_, cv), acc) =>
                case cv of
                  CubeVal.VRational q => Rational.+ (q, acc)
                | _ => acc) Rational.zero (CubeWriteback.allDeltas (#scenario res))
          in
            Prop.holds
              (#leavesUpdated res = k
               andalso CubeVal.equal (#targetDelta res, CubeVal.VRational expectedDelta)
               andalso CubeVal.equal (#allocatedSum res, #targetDelta res)
               andalso sumMapQ = expectedDelta)
          end)
    end

  (* ---- 5. MdxParse.parseSelect (MdxAst.queryToString q) = q AST round-trip ---- *)
  local
    fun listEq eq ([], []) = true
      | listEq eq (x :: xs, y :: ys) = eq (x, y) andalso listEq eq (xs, ys)
      | listEq _ _ = false

    fun optEq eq (NONE, NONE) = true
      | optEq eq (SOME a, SOME b) = eq (a, b)
      | optEq _ _ = false

    fun munEq (xs : MdxAst.mun_segment list, ys : MdxAst.mun_segment list) : bool =
      xs = ys

    fun exprEq (e1 : MdxAst.expr, e2 : MdxAst.expr) : bool =
      case (e1, e2) of
        (MdxAst.LitVal v1, MdxAst.LitVal v2) => CubeVal.compare (v1, v2) = EQUAL
      | (MdxAst.MunRef m1, MdxAst.MunRef m2) => munEq (m1, m2)
      | (MdxAst.TupleExpr a, MdxAst.TupleExpr b) => listEq exprEq (a, b)
      | (MdxAst.SetExpr a, MdxAst.SetExpr b) => listEq exprEq (a, b)
      | (MdxAst.UnOp (u1, a1), MdxAst.UnOp (u2, a2)) => u1 = u2 andalso exprEq (a1, a2)
      | (MdxAst.BinOp (o1, a1, b1), MdxAst.BinOp (o2, a2, b2)) =>
          o1 = o2 andalso exprEq (a1, a2) andalso exprEq (b1, b2)
      | (MdxAst.DotProp (a1, p1), MdxAst.DotProp (a2, p2)) =>
          p1 = p2 andalso exprEq (a1, a2)
      | (MdxAst.MethodCall (a1, m1, args1), MdxAst.MethodCall (a2, m2, args2)) =>
          m1 = m2 andalso exprEq (a1, a2) andalso listEq exprEq (args1, args2)
      | (MdxAst.FuncCall (f1, args1), MdxAst.FuncCall (f2, args2)) =>
          f1 = f2 andalso listEq exprEq (args1, args2)
      | (MdxAst.IIfExpr (c1, t1, f1), MdxAst.IIfExpr (c2, t2, f2)) =>
          exprEq (c1, c2) andalso exprEq (t1, t2) andalso exprEq (f1, f2)
      | (MdxAst.CaseSimple (s1, bs1, d1), MdxAst.CaseSimple (s2, bs2, d2)) =>
          exprEq (s1, s2)
          andalso listEq (fn ((k1, v1), (k2, v2)) => exprEq (k1, k2) andalso exprEq (v1, v2)) (bs1, bs2)
          andalso optEq exprEq (d1, d2)
      | (MdxAst.CaseSearched (bs1, d1), MdxAst.CaseSearched (bs2, d2)) =>
          listEq (fn ((k1, v1), (k2, v2)) => exprEq (k1, k2) andalso exprEq (v1, v2)) (bs1, bs2)
          andalso optEq exprEq (d1, d2)
      | (MdxAst.ThisRef, MdxAst.ThisRef) => true
      | _ => false

    fun withItemEq (w1 : MdxAst.with_item, w2 : MdxAst.with_item) : bool =
      case (w1, w2) of
        (MdxAst.WithMember a, MdxAst.WithMember b) =>
          munEq (#mun a, #mun b)
          andalso exprEq (#expr a, #expr b)
          andalso #solveOrder a = #solveOrder b
          andalso #formatString a = #formatString b
          andalso #nonEmptyBehavior a = #nonEmptyBehavior b
          andalso listEq (fn ((k1, v1), (k2, v2)) => k1 = k2 andalso exprEq (v1, v2)) (#props a, #props b)
      | (MdxAst.WithSet a, MdxAst.WithSet b) =>
          munEq (#name a, #name b) andalso exprEq (#expr a, #expr b)
      | (MdxAst.WithCellCalc a, MdxAst.WithCellCalc b) =>
          #name a = #name b
          andalso listEq exprEq (#subcube a, #subcube b)
          andalso exprEq (#expr a, #expr b)
          andalso #solveOrder a = #solveOrder b
          andalso #calcPassNumber a = #calcPassNumber b
          andalso #calcPassDepth a = #calcPassDepth b
          andalso optEq exprEq (#condition a, #condition b)
          andalso #formatString a = #formatString b
      | _ => false

    fun axisEq (a1 : MdxAst.axis_spec, a2 : MdxAst.axis_spec) : bool =
      #axis a1 = #axis a2
      andalso #nonEmpty a1 = #nonEmpty a2
      andalso exprEq (#expr a1, #expr a2)
      andalso optEq exprEq (#having a1, #having a2)
      andalso #dimProps a1 = #dimProps a2

    fun srcEq (MdxAst.FromCube c1, MdxAst.FromCube c2) = c1 = c2
      | srcEq (MdxAst.FromSubselect q1, MdxAst.FromSubselect q2) = selectQueryEq (q1, q2)
      | srcEq _ = false

    and selectQueryEq (MdxAst.SelectQuery q1, MdxAst.SelectQuery q2) : bool =
      listEq withItemEq (#withItems q1, #withItems q2)
      andalso listEq axisEq (#axes q1, #axes q2)
      andalso srcEq (#from q1, #from q2)
      andalso optEq exprEq (#whereSlicer q1, #whereSlicer q2)
      andalso #cellProps q1 = #cellProps q2
  in
    fun propMdxAstRoundTrip () =
      let
        val segNames = Vector.fromList ["Measures", "Sales", "Geo", "East", "Time", "A]B", "New York"]
        val genMun =
          Gen.oneOf [
            Gen.map2 (fn (a, b) => [MdxAst.SegName a, MdxAst.SegName b])
              (Gen.elements segNames, Gen.elements segNames),
            Gen.map2 (fn (a, k) => [MdxAst.SegName a, MdxAst.SegKey [k]])
              (Gen.elements segNames, Gen.elements (Vector.fromList ["2026", "NYC", "P1"]))
          ]
        val genLit =
          Gen.oneOf [
            Gen.map (fn i => MdxAst.LitVal (CubeVal.VInt64 (Int64.fromInt i))) (Gen.intRange (0, 200)),
            Gen.map (fn b => MdxAst.LitVal (CubeVal.VBool b)) Gen.bool,
            Gen.map (fn s => MdxAst.LitVal (CubeVal.VString s))
              (Gen.elements (Vector.fromList ["ok", "it's fine", "USD"]))
          ]
        val genLeafExpr =
          Gen.oneOf [
            Gen.map MdxAst.MunRef genMun,
            genLit
          ]
        val genScalarExpr =
          Gen.oneOf [
            genLeafExpr,
            Gen.map (fn e => MdxAst.UnOp (MdxAst.UnNeg, e)) genLeafExpr,
            Gen.map2 (fn (a, b) => MdxAst.BinOp (MdxAst.BinAdd, a, b)) (genLeafExpr, genLeafExpr),
            Gen.map2 (fn (a, b) => MdxAst.BinOp (MdxAst.BinMul, a, b)) (genLeafExpr, genLeafExpr),
            Gen.map2 (fn (a, b) => MdxAst.BinOp (MdxAst.BinDiv, a, b)) (genLeafExpr, genLeafExpr),
            Gen.map2 (fn (c, (t, f)) => MdxAst.IIfExpr (MdxAst.BinOp (MdxAst.BinGt, c, MdxAst.LitVal (CubeVal.VInt64 0)), t, f))
              (genLeafExpr, Gen.pair (genLeafExpr, genLeafExpr)),
            Gen.map2 (fn (a, b) =>
              MdxAst.CaseSearched ([(MdxAst.BinOp (MdxAst.BinEq, a, b), MdxAst.LitVal (CubeVal.VInt64 1))],
                                   SOME (MdxAst.LitVal (CubeVal.VInt64 0))))
              (genLeafExpr, genLeafExpr)
          ]
        val genSetExpr =
          Gen.oneOf [
            Gen.map MdxAst.SetExpr (Gen.listOf (Gen.intRange (1, 3)) (Gen.map MdxAst.MunRef genMun)),
            Gen.map (fn m => MdxAst.DotProp (MdxAst.MunRef m, "Members")) genMun,
            Gen.map (fn m => MdxAst.DotProp (MdxAst.MunRef m, "Children")) genMun,
            Gen.map2 (fn (m1, m2) => MdxAst.BinOp (MdxAst.BinCrossJoin,
                                                    MdxAst.DotProp (MdxAst.MunRef m1, "Members"),
                                                    MdxAst.DotProp (MdxAst.MunRef m2, "Members")))
              (genMun, genMun),
            Gen.map2 (fn (m1, m2) => MdxAst.FuncCall ("Union", [MdxAst.SetExpr [MdxAst.MunRef m1],
                                                                MdxAst.SetExpr [MdxAst.MunRef m2]]))
              (genMun, genMun)
          ]
        val genWithItem =
          Gen.oneOf [
            Gen.map2 (fn (m, (e, (soOpt, fsOpt))) =>
              MdxAst.WithMember {
                mun = [MdxAst.SegName "Measures", MdxAst.SegName ("Calc_" ^ m)],
                expr = e,
                solveOrder = soOpt,
                formatString = fsOpt,
                nonEmptyBehavior = [],
                props = []
              })
              (Gen.elements (Vector.fromList ["A", "B", "C"]),
               Gen.pair (genScalarExpr,
                         Gen.pair (Gen.option (Gen.intRange (0, 10)),
                                   Gen.option (Gen.elements (Vector.fromList ["0.00", "Currency"]))))),
            Gen.map2 (fn (nm, s) =>
              MdxAst.WithSet {
                name = [MdxAst.SegName ("Set_" ^ nm)],
                expr = s
              })
              (Gen.elements (Vector.fromList ["S1", "S2"]), genSetExpr)
          ]
        fun mkAxis axId (ne, (s, havOpt)) : MdxAst.axis_spec = {
          axis = axId,
          nonEmpty = ne,
          expr = s,
          having = Option.map (fn e => MdxAst.BinOp (MdxAst.BinGt, e, MdxAst.LitVal (CubeVal.VInt64 0))) havOpt,
          dimProps = []
        }
        val genAxisTuple =
          Gen.pair (Gen.bool, Gen.pair (genSetExpr, Gen.option genLeafExpr))
        val genSimpleQuery =
          Gen.map (fn ((withs, (colSpec, rowOpt)), (cubeNm, (slicerOpt, hasProps))) =>
            let
              val colAx = mkAxis MdxAst.AxisColumns colSpec
              val axes =
                case rowOpt of
                  NONE => [colAx]
                | SOME rSpec => [colAx, mkAxis MdxAst.AxisRows rSpec]
              val props = if hasProps then ["VALUE", "FORMATTED_VALUE"] else []
            in
              MdxAst.SelectQuery {
                withItems = withs,
                axes = axes,
                from = MdxAst.FromCube cubeNm,
                whereSlicer = Option.map MdxAst.MunRef slicerOpt,
                cellProps = props
              }
            end)
            (Gen.pair (Gen.pair (Gen.listOf (Gen.intRange (0, 2)) genWithItem,
                                 Gen.pair (genAxisTuple, Gen.option genAxisTuple)),
                       Gen.pair (Gen.elements (Vector.fromList ["Sales", "Finance Cube"]),
                                 Gen.pair (Gen.option genMun, Gen.bool))))
        val genQuery =
          Gen.oneOf [
            genSimpleQuery,
            Gen.map (fn (sub, colSpec) =>
              MdxAst.SelectQuery {
                withItems = [],
                axes = [mkAxis MdxAst.AxisColumns colSpec],
                from = MdxAst.FromSubselect sub,
                whereSlicer = NONE,
                cellProps = []
              })
              (Gen.pair (genSimpleQuery, genAxisTuple))
          ]
      in
        Prop.forAllGen
          (genQuery, MdxAst.queryToString)
          (fn q =>
            let
              val txt = MdxAst.queryToString q
              val parsed = MdxParse.parseSelect txt
            in
              Prop.holds (selectQueryEq (parsed, q))
            end)
      end
  end

  (* ---- 6. CubeVal Empty arithmetic algebraic laws & total order ---- *)
  fun propCubeValLaws () =
    let
      val genFiniteReal =
        Gen.map (fn n => Real.fromInt n / 4.0) (Gen.intRange (~100, 100))
      val genRat =
        Gen.map2 (fn (n, d) => Rational.make (IntInf.fromInt n, IntInf.fromInt d))
          (Gen.intRange (~100, 100), Gen.intRange (1, 13))
      val genCellVal =
        Gen.oneOf [
          Gen.return CubeVal.Empty,
          Gen.map (fn i => CubeVal.VInt64 (Int64.fromInt i)) (Gen.intRange (~100, 100)),
          Gen.map CubeVal.VRational genRat,
          Gen.map CubeVal.VReal genFiniteReal,
          Gen.map CubeVal.VBool Gen.bool,
          Gen.map CubeVal.VString (Gen.elements (Vector.fromList ["", "abc", "xyz"])),
          Gen.return (CubeVal.VDate (CivilDate.fromYmd {year = 2026, month = 5, day = 1})),
          Gen.return (CubeVal.VError CubeVal.DivByZero),
          Gen.return (CubeVal.VError (CubeVal.Cycle "c"))
        ]
      val genAnyVal =
        Gen.oneOf [
          genCellVal,
          Gen.return (CubeVal.VReal (1.0 / 0.0)),
          Gen.return (CubeVal.VReal (~1.0 / 0.0)),
          Gen.return (CubeVal.VReal (0.0 / 0.0))
        ]
      fun flip LESS = GREATER
        | flip GREATER = LESS
        | flip EQUAL = EQUAL
      fun leq (x, y) = CubeVal.compare (x, y) <> GREATER
      fun isFiniteNumeric x =
        case x of
          CubeVal.VInt64 _ => true
        | CubeVal.VRational _ => true
        | CubeVal.VReal r => Real.isFinite r
        | _ => false
      fun isNanVal (CubeVal.VReal r) = Real.isNan r
        | isNanVal _ = false
    in
      Prop.forAllGen
        (Gen.triple (genAnyVal, genAnyVal, genAnyVal),
         fn (x, y, z) => CubeVal.toString x ^ " | " ^ CubeVal.toString y ^ " | " ^ CubeVal.toString z)
        (fn (x, y, z) =>
          let
            val emptyIdem =
              CubeVal.isEmpty (CubeVal.add (CubeVal.Empty, CubeVal.Empty))
              andalso CubeVal.isEmpty (CubeVal.neg CubeVal.Empty)
              andalso CubeVal.isEmpty (CubeVal.mul (CubeVal.Empty, CubeVal.Empty))
              andalso CubeVal.isEmpty (CubeVal.divide (CubeVal.Empty, CubeVal.Empty))

            val emptyArith =
              if isFiniteNumeric x then
                CubeVal.equal (CubeVal.add (CubeVal.Empty, x), x)
                andalso CubeVal.equal (CubeVal.add (x, CubeVal.Empty), x)
                andalso CubeVal.equal (CubeVal.sub (x, CubeVal.Empty), x)
                andalso CubeVal.equal (CubeVal.sub (CubeVal.Empty, x), CubeVal.neg x)
                andalso CubeVal.isEmpty (CubeVal.mul (CubeVal.Empty, x))
                andalso CubeVal.isEmpty (CubeVal.mul (x, CubeVal.Empty))
                andalso CubeVal.isEmpty (CubeVal.divide (CubeVal.Empty, x))
                andalso CubeVal.isEmpty (CubeVal.divide (x, CubeVal.Empty))
                andalso CubeVal.equal (CubeVal.add (x, CubeVal.neg x), CubeVal.VInt64 (0 : Int64.int))
              else true

            val eqLaws =
              (isNanVal x orelse CubeVal.equal (x, x))
              andalso CubeVal.equal (x, y) = CubeVal.equal (y, x)

            val cmpLaws =
              CubeVal.compare (x, x) = EQUAL
              andalso CubeVal.compare (x, y) = flip (CubeVal.compare (y, x))
              andalso (not (leq (x, y) andalso leq (y, z)) orelse leq (x, z))
          in
            Prop.holds (emptyIdem andalso emptyArith andalso eqLaws andalso cmpLaws)
          end)
    end

  val tests =
    Test.describe "cube/props"
      [Test.property "tri-mode-equivalence-rolap-molap-holap" propTriModeEquivalence,
       Test.property "hru-covers-soundness-and-budget-caps" propHruCoversAndCaps,
       Test.property "ivm-applyDelta-matches-full-refresh" propIvmApplyDeltaMatchesRefresh,
       Test.property "writeback-exact-rational-conservation-4-modes" propWritebackExactConservation,
       Test.property "mdx-ast-parse-print-roundtrip" propMdxAstRoundTrip,
       Test.property "cubeval-empty-arithmetic-and-order-laws" propCubeValLaws]
end

structure CubePropsMain =
  Main (struct val name = "cube/props" val tests = CubePropsTest.tests end)
val () = CubePropsMain.main ()
