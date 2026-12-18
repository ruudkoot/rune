(* libraries: test/unit test/property random collections calendar relation *)
(* QuickCheck property laws for lib/relation:
   - OrdHash.realTotal total-order & hash congruence
   - FdSet Armstrong axioms, canonical cover equivalence, Darwen propagation soundness
   - Relational algebra identities (union comm/assoc/idem, select pushdown, division bound)
   - Optimizer equivalence: collect (optimize p) == collectUnoptimized p (incl. latticeRollup & cyclic WcojNode)
   - RelOltp snapshot isolation & toRel/fromRel equivalence
   - RelIvm DBSP homomorphisms (stepJoin, stepGroupSum, stepDistinct, IntJoinSum) *)
structure RelationPropsTest =
struct
  val cA = RelCol.int "a"
  val cB = RelCol.int "b"
  val cC = RelCol.int "c"
  val cV = RelCol.real "v"
  val cLk = RelCol.int "lk"
  val cRk = RelCol.int "rk"
  val cRg = RelCol.int "rg"
  val cSum = RelCol.real "sum"

  fun approx (a : real, b : real) : bool =
    Real.abs (a - b) <= 1.0E~8 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  val unoptConfig : RelPlan.opt_config = {
    pruneProjections = false,
    pushPredicates = false,
    fuseFilters = false,
    pushToBackends = false,
    latticeRollup = false,
    autoCyclicWcoj = false
  }

  fun relToSortedRows (r : Rel.t) : string list =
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

  fun relSetEqual (r1 : Rel.t, r2 : Rel.t) : bool =
    relToSortedRows (Rel.distinct r1) = relToSortedRows (Rel.distinct r2)

  fun relBagEqual (r1 : Rel.t, r2 : Rel.t) : bool =
    relToSortedRows r1 = relToSortedRows r2

  fun showRealTriple (x, y, z) =
    Real.toString x ^ ", " ^ Real.toString y ^ ", " ^ Real.toString z

  (* 1. OrdHash.realTotal total-order & hash congruence *)
  fun propRealTotalOrder () =
    let
      val cmp = #compare OrdHash.realTotal
      val hsh = #hash OrdHash.realTotal
      fun flip LESS = GREATER
        | flip GREATER = LESS
        | flip EQUAL = EQUAL
      fun leq (x, y) = cmp (x, y) <> GREATER
    in
      Prop.forAllGen
        (Gen.triple (Gen.real, Gen.real, Gen.real), showRealTriple)
        (fn (x, y, z) =>
          let
            val refl = cmp (x, x) = EQUAL
            val anti = cmp (x, y) = flip (cmp (y, x))
            val trans =
              (not (leq (x, y) andalso leq (y, z)) orelse leq (x, z))
              andalso (not (cmp (x, y) = EQUAL andalso cmp (y, z) = EQUAL) orelse cmp (x, z) = EQUAL)
            val hashCong =
              (cmp (x, y) <> EQUAL orelse hsh x = hsh y)
              andalso (cmp (y, z) <> EQUAL orelse hsh y = hsh z)
            val zerosOk =
              cmp (~0.0, 0.0) = EQUAL andalso hsh ~0.0 = hsh 0.0
          in
            Prop.holds (refl andalso anti andalso trans andalso hashCong andalso zerosOk)
          end)
    end

  (* 2. FdSet Armstrong axioms, canonical cover equivalence, and Darwen verifyOnRows soundness *)
  val genAttrSubset : FdSet.attr_set Gen.gen =
    Gen.map
      (fn (b0, (b1, (b2, b3))) =>
        let
          val xs = []
          val xs = if b3 then "d" :: xs else xs
          val xs = if b2 then "c" :: xs else xs
          val xs = if b1 then "b" :: xs else xs
          val xs = if b0 then "a" :: xs else xs
        in
          FdSet.setFromList xs
        end)
      (Gen.pair (Gen.bool, Gen.pair (Gen.bool, Gen.pair (Gen.bool, Gen.bool))))

  val genNonEmptySubset : FdSet.attr_set Gen.gen =
    Gen.filter (fn s => not (List.null (FdSet.setToList s))) genAttrSubset

  val genFd : FdSet.fd Gen.gen =
    Gen.map2 (fn (l, r) => {lhs = l, rhs = r}) (genAttrSubset, genNonEmptySubset)

  val genFdSet : FdSet.t Gen.gen =
    Gen.map FdSet.fromList (Gen.listOf (Gen.intRange (0, 5)) genFd)

  fun showFdSet f =
    String.concatWith "; "
      (List.map (fn {lhs, rhs} =>
         String.concat (FdSet.setToList lhs) ^ "->" ^ String.concat (FdSet.setToList rhs))
         (FdSet.toList f))

  fun propFdSetArmstrongAndCover () =
    Prop.forAllGen
      (Gen.triple (genFdSet, genAttrSubset, genAttrSubset),
       fn (fds, x, y) => showFdSet fds ^ " | X=" ^ String.concat (FdSet.setToList x))
      (fn (fds, x, y) =>
        let
          val cx = FdSet.closure (fds, x)
          val cy = FdSet.closure (fds, y)
          val cov = FdSet.canonicalCover fds
          (* Reflexivity: X <= X^+ *)
          val refl = FdSet.setSubset (x, cx)
          (* Idempotence: (X^+)^+ = X^+ *)
          val idem = FdSet.setEqual (FdSet.closure (fds, cx), cx)
          (* Augmentation / Monotonicity: X <= Y => X^+ <= Y^+ *)
          val xy = FdSet.setUnion (x, y)
          val mono = FdSet.setSubset (cx, FdSet.closure (fds, xy)) andalso FdSet.setSubset (cy, FdSet.closure (fds, xy))
          (* Equivalence with canonical cover *)
          val covEq = FdSet.equivalent (fds, cov) andalso FdSet.impliesAll (fds, cov) andalso FdSet.impliesAll (cov, fds)
        in
          Prop.holds (refl andalso idem andalso mono andalso covEq)
        end)

  fun propDarwenSoundness () =
    let
      val genRow =
        Gen.map (fn (a, (b, c)) => (a, b, c))
          (Gen.pair (Gen.intRange (0, 3), Gen.pair (Gen.intRange (0, 3), Gen.intRange (0, 3))))
      val genRows = Gen.listOf (Gen.intRange (0, 8)) genRow
      val genPair = Gen.pair (genRows, Gen.pair (Gen.intRange (0, 3), Gen.intRange (0, 3)))
      fun getAttr ((a, b, c), nm) =
        if nm = "a" then Int.toString a
        else if nm = "b" then Int.toString b
        else Int.toString c
      fun relVerify r =
        let
          val m = Rel.materialize r
          val nr = Rel.nrows m
          val cols = Rel.columns m
          val rows = List.tabulate (nr, fn i => i)
          fun getCell (i, nm) =
            case List.find (fn d => RelCol.dataName d = nm) cols of
              SOME d => RelCol.showAt (d, i)
            | NONE => ""
        in
          not (Option.isSome (FdSet.verifyOnRows {fds = Rel.fds m, get = getCell} rows))
        end
    in
      Prop.forAllGen
        (genPair, fn (rs, (k, _)) => "n=" ^ Int.toString (List.length rs) ^ ", k=" ^ Int.toString k)
        (fn (rows, (kVal, thresh)) =>
          let
            (* Build relation where a -> b holds by making a unique or functional *)
            val rBase0 =
              Rel.fromColumns
                [RelCol.fromList cA (List.map #1 rows),
                 RelCol.fromList cB (List.map #2 rows),
                 RelCol.fromList cC (List.map #3 rows)]
            (* Use distinctOn [a] so {a} -> {b, c} holds on rBase *)
            val rKeyed = Rel.addKey [RelCol.any cA] (Rel.distinctOn [RelCol.any cA] rBase0)
            val rSel = Rel.select (RelExpr.eq (RelExpr.col cB, RelExpr.litInt kVal)) rKeyed
            val rExt = Rel.extend (RelCol.int "d", RelExpr.addInt (RelExpr.col cA, RelExpr.col cB)) rKeyed
            val rProj = Rel.project [RelCol.any cA, RelCol.any cB] rKeyed
            val rRen = Rel.renameCols [("b", "b2")] rProj
            val rRight = Rel.fromColumnsWithKey [RelCol.any cA]
                           [RelCol.fromList cA [0, 1, 2],
                            RelCol.fromList (RelCol.int "rval") [10, 20, 30]]
            val rJoin = Rel.equijoin [RelCol.any cA] (rKeyed, rRight)
            val rLeft = Rel.leftJoin [RelCol.any cA] (rKeyed, rRight)
            val rGrp = Rel.groupBy [RelCol.any cB] [RelExpr.Agg.count (RelCol.int "cnt")] rKeyed
            val rFiltered = Rel.select (RelExpr.ge (RelExpr.col cA, RelExpr.litInt thresh)) rKeyed
            val rUni = Rel.union (rSel, rFiltered)
          in
            Prop.holds
              (relVerify rKeyed
               andalso relVerify rSel
               andalso relVerify rExt
               andalso relVerify rProj
               andalso relVerify rRen
               andalso relVerify rJoin
               andalso relVerify rLeft
               andalso relVerify rGrp
               andalso relVerify rUni)
          end)
    end

  (* 3. Relational algebra identities *)
  val genSmallRel : Rel.t Gen.gen =
    Gen.map
      (fn pairs =>
        Rel.fromColumns
          [RelCol.fromList cA (List.map #1 pairs),
           RelCol.fromList cB (List.map #2 pairs)])
      (Gen.listOf (Gen.intRange (0, 6))
         (Gen.pair (Gen.intRange (0, 4), Gen.intRange (0, 4))))

  fun showRelPair (r1, r2) =
    "R=" ^ Int.toString (Rel.nrows r1) ^ " rows, S=" ^ Int.toString (Rel.nrows r2) ^ " rows"

  fun propAlgebraIdentities () =
    Prop.forAllGen
      (Gen.triple (genSmallRel, genSmallRel, genSmallRel),
       fn (r, s, t) => showRelPair (r, s) ^ ", T=" ^ Int.toString (Rel.nrows t))
      (fn (r, s, t) =>
        let
          val unionComm = relSetEqual (Rel.union (r, s), Rel.union (s, r))
          val unionAssoc = relSetEqual (Rel.union (Rel.union (r, s), t), Rel.union (r, Rel.union (s, t)))
          val unionIdem = relSetEqual (Rel.union (r, r), Rel.distinct r)

          (* Selection pushdown into equijoin *)
          val sRen = Rel.renameCols [("b", "b_s")] s
          val pred = RelExpr.gt (RelExpr.col cB, RelExpr.litInt 1)
          val jBefore = Rel.select pred (Rel.equijoin [RelCol.any cA] (r, sRen))
          val jAfter = Rel.equijoin [RelCol.any cA] (Rel.select pred r, sRen)
          val selPushOk = relSetEqual (jBefore, jAfter)

          (* Division bound: (R / S) x S <= R whenever S is non-empty *)
          val sProj = Rel.distinct (Rel.projectDroppingKeys [RelCol.any cB] s)
          val divBoundOk =
            if Rel.isEmpty sProj then true
            else
              let
                val q = Rel.divide (r, sProj)
                val qxs = Rel.product (q, sProj)
              in
                Rel.isEmpty (Rel.difference (qxs, Rel.distinct r))
              end
        in
          Prop.holds (unionComm andalso unionAssoc andalso unionIdem andalso selPushOk andalso divBoundOk)
        end)

  (* 4. Optimizer equivalence: collect (optimize p) == collectUnoptimized p
        including latticeRollup and cyclic WcojNode *)
  fun propOptimizerEquivalence () =
    let
      val genEdges =
        Gen.listOf (Gen.intRange (0, 8))
          (Gen.pair (Gen.intRange (0, 3), Gen.intRange (0, 3)))
    in
      Prop.forAllGen
        (Gen.triple (genEdges, genEdges, Gen.pair (genEdges, Gen.intRange (0, 2))),
         fn (e1, e2, (e3, thresh)) =>
           "edges=(" ^ Int.toString (List.length e1) ^ "," ^ Int.toString (List.length e2)
           ^ "," ^ Int.toString (List.length e3) ^ "), thresh=" ^ Int.toString thresh)
        (fn (e1, e2, (e3, thresh)) =>
          let
            fun mkRel (nm1, nm2, ps) =
              Rel.fromColumns
                [RelCol.fromList (RelCol.int nm1) (List.map #1 ps),
                 RelCol.fromList (RelCol.int nm2) (List.map #2 ps)]
            val r1 = mkRel ("a", "b", e1)
            val r2 = mkRel ("b", "c", e2)
            val r3 = mkRel ("a", "c", e3)

            (* Pipeline 1: select + project + join *)
            val p1 =
              Rel.project [RelCol.any cA, RelCol.any cC]
                (Rel.select (RelExpr.ge (RelExpr.col cA, RelExpr.litInt thresh))
                   (Rel.equijoin [RelCol.any cB] (r1, r2)))
            val eq1 = relBagEqual (Rel.materializeWith RelPlan.defaultConfig p1,
                                   Rel.materializeWith unoptConfig p1)

            (* Pipeline 2: cube with latticeRollup = true vs false *)
            val cCnt = RelCol.int "cnt"
            val pCube = Rel.cube [RelCol.any cA, RelCol.any cB] [RelExpr.Agg.count cCnt] r1
            val eq2 = relSetEqual (Rel.materializeWith RelPlan.defaultConfig pCube,
                                   Rel.materializeWith unoptConfig pCube)

            (* Pipeline 3: cyclic triangle join -> autoCyclicWcoj WcojNode vs unoptimized *)
            val pTri =
              Rel.equijoin [RelCol.any cA, RelCol.any cC]
                (Rel.equijoin [RelCol.any cB] (r1, r2), r3)
            val optTri = Rel.optimizePlan pTri
            val usesWcoj = RelPlan.usesCyclicWcoj optTri
            val eq3 = relBagEqual (Rel.materializeWith RelPlan.defaultConfig pTri,
                                   Rel.materializeWith unoptConfig pTri)
          in
            Prop.holds (eq1 andalso eq2 andalso usesWcoj andalso eq3)
          end)
    end

  (* 5. RelOltp snapshot isolation & toRel / fromRel equivalence *)
  datatype oltp_op =
      Upsert of int * string
    | Delete of int
    | InsertBump of int * string

  val genOltpOp : oltp_op Gen.gen =
    Gen.oneOf [
      Gen.map2 (fn (k, v) => Upsert (k, "u" ^ Int.toString v)) (Gen.intRange (0, 8), Gen.intRange (0, 20)),
      Gen.map Delete (Gen.intRange (0, 8)),
      Gen.map2 (fn (k, v) => InsertBump (k, "i" ^ Int.toString v)) (Gen.intRange (0, 8), Gen.intRange (0, 20))
    ]

  fun propOltpSnapshotAndRoundTrip () =
    let
      val cK = RelCol.int "k"
      val cS = RelCol.string "s"
      fun applyModel ([], k, vOpt) =
            (case vOpt of SOME v => [(k, v)] | NONE => [])
        | applyModel ((k0, v0) :: rest, k, vOpt) =
            if k0 = k then
              (case vOpt of SOME v => (k, v) :: rest | NONE => rest)
            else if k < k0 then
              (case vOpt of SOME v => (k, v) :: (k0, v0) :: rest | NONE => (k0, v0) :: rest)
            else
              (k0, v0) :: applyModel (rest, k, vOpt)
      fun findModel ([], _) = NONE
        | findModel ((k0, v0) :: rest, k) =
            if k0 = k then SOME v0 else findModel (rest, k)
      fun step (op1, (tbl, mdl)) =
        case op1 of
          Upsert (k, s) =>
            (RelOltp.upsert [RelOltp.cell (cK, k), RelOltp.cell (cS, s)] tbl,
             applyModel (mdl, k, SOME s))
        | Delete k =>
            (RelOltp.deleteInt k tbl,
             applyModel (mdl, k, NONE))
        | InsertBump (k, s) =>
            let
              val tbl' =
                RelOltp.insertWith
                  (fn (oldR, newR) =>
                    [RelOltp.cell (cK, k),
                     RelOltp.cell (cS, RelOltp.get cS oldR ^ "+" ^ RelOltp.get cS newR)])
                  [RelOltp.cell (cK, k), RelOltp.cell (cS, s)]
                  tbl
              val mdl' =
                case findModel (mdl, k) of
                  NONE => applyModel (mdl, k, SOME s)
                | SOME oldS => applyModel (mdl, k, SOME (oldS ^ "+" ^ s))
            in
              (tbl', mdl')
            end
    in
      Prop.forAllGen
        (Gen.pair (Gen.listOf (Gen.intRange (0, 10)) genOltpOp, Gen.listOf (Gen.intRange (0, 10)) genOltpOp),
         fn (ops1, ops2) =>
           "ops1=" ^ Int.toString (List.length ops1) ^ ", ops2=" ^ Int.toString (List.length ops2))
        (fn (ops1, ops2) =>
          let
            val t0 = RelOltp.empty {cols = [RelCol.any cK, RelCol.any cS],
                                    keyCols = [RelCol.any cK],
                                    fds = FdSet.empty,
                                    rejectNaN = true}
            val (snap1, mdl1) = List.foldl step (t0, []) ops1
            val snap1RowsBefore = relToSortedRows (Rel.toRel (Rel.orderBy [RelExpr.Order.asc cK] (RelOltp.toRel snap1)))
            val (snap2, mdl2) = List.foldl step (snap1, mdl1) ops2

            fun matchesModel (tbl, mdl) =
              RelOltp.size tbl = List.length mdl
              andalso List.all (fn (k, s) =>
                case RelOltp.lookupInt k tbl of
                  SOME rw => RelOltp.get cS rw = s
                | NONE => false) mdl
              andalso List.map (fn rw => (RelOltp.get cK rw, RelOltp.get cS rw))
                        (RelOltp.rangeLookup {col = cK, lo = NONE, hi = NONE,
                                              inclusiveLo = true, inclusiveHi = true} tbl)
                      = mdl

            (* Snapshot 1 must remain completely untouched after ops2 produced snap2 *)
            val snap1Unchanged =
              matchesModel (snap1, mdl1)
              andalso relToSortedRows (RelOltp.toRel snap1) = snap1RowsBefore

            (* toRel -> fromRel -> toRel equivalence *)
            val roundTbl = RelOltp.fromRel [RelCol.any cK] (RelOltp.toRel snap2)
            val roundOk = matchesModel (roundTbl, mdl2)
          in
            Prop.holds (snap1Unchanged andalso matchesModel (snap2, mdl2) andalso roundOk)
          end)
    end

  (* 6. RelIvm DBSP homomorphisms (stepJoin, stepGroupSum, stepDistinct, IntJoinSum) *)
  fun propIvmDbspHomomorphisms () =
    let
      val pairOrd = OrdHash.pair (OrdHash.int, OrdHash.int)
      val tripleOrd = OrdHash.triple (OrdHash.int, OrdHash.int, OrdHash.int)
      val genWeighted =
        Gen.listOf (Gen.intRange (0, 6))
          (Gen.map2 (fn ((k, v), w) => ((k, v), w))
             (Gen.pair (Gen.intRange (0, 3), Gen.intRange (0, 3)),
              Gen.elements (Vector.fromList [~1, 1, 2])))
      val genPosList =
        Gen.listOf (Gen.intRange (0, 6))
          (Gen.pair (Gen.intRange (0, 3), Gen.intRange (1, 5)))
    in
      Prop.forAllGen
        (Gen.triple (Gen.pair (genWeighted, genWeighted),
                     Gen.pair (genWeighted, genWeighted),
                     Gen.pair (genPosList, genPosList)),
         fn _ => "ivm-case")
        (fn ((r0List, dRList), (s0List, dSList), (posL, posR)) =>
          let
            val r0 = RelIvm.fromWeightedList pairOrd r0List
            val dR = RelIvm.fromWeightedList pairOrd dRList
            val s0 = RelIvm.fromWeightedList pairOrd s0List
            val dS = RelIvm.fromWeightedList pairOrd dSList

            (* 6a. stepJoin homomorphism *)
            val joinSpec = {
              leftKey = #1,
              rightKey = #1,
              keyOrd = OrdHash.int,
              combine = fn ((k, v1), (_, v2)) => (k, v1, v2),
              outOrd = tripleOrd
            }
            val (jSt, jOut0) = RelIvm.initJoin joinSpec (r0, s0)
            val (_, jDelta) = RelIvm.stepJoin (jSt, dR, dS)
            val (_, jFull) = RelIvm.initJoin joinSpec (RelIvm.add (r0, dR), RelIvm.add (s0, dS))
            val joinOk = RelIvm.toWeightedList (RelIvm.add (jOut0, jDelta)) = RelIvm.toWeightedList jFull

            (* 6b. stepGroupSum homomorphism *)
            val grpSpec = {
              key = #1,
              keyOrd = OrdHash.int,
              value = #2,
              combine = fn (k, s) => (k, s),
              outOrd = pairOrd
            }
            val (gSt, gOut0) = RelIvm.initGroupSum grpSpec r0
            val (_, gDelta) = RelIvm.stepGroupSum (gSt, dR)
            val (_, gFull) = RelIvm.initGroupSum grpSpec (RelIvm.add (r0, dR))
            val grpOk = RelIvm.toWeightedList (RelIvm.add (gOut0, gDelta)) = RelIvm.toWeightedList gFull

            (* 6c. stepDistinct homomorphism *)
            val (dSt, dOut0) = RelIvm.initDistinct pairOrd r0
            val (_, dDelta) = RelIvm.stepDistinct (dSt, dR)
            val dFull = RelIvm.distinct (RelIvm.add (r0, dR))
            val distOk = RelIvm.toWeightedList (RelIvm.add (dOut0, dDelta)) = RelIvm.toWeightedList dFull

            (* 6d. IntJoinSum vs Rel.equijoinOn + Rel.groupBy *)
            fun mkLeftRel ps =
              Rel.fromColumns
                [RelCol.fromList cLk (List.map #1 ps),
                 RelCol.fromList cV (List.map (fn (_, x) => Real.fromInt x) ps)]
            fun mkRightRel ps =
              Rel.fromColumns
                [RelCol.fromList cRk (List.map #1 ps),
                 RelCol.fromList cRg (List.map #2 ps)]
            val l0 = mkLeftRel posL
            val lIns = mkLeftRel (List.take (posR, Int.min (2, List.length posR)))
            val lDel = mkLeftRel (List.take (posL, Int.min (1, List.length posL)))
            val rBase = mkRightRel posR
            val rIns = mkRightRel (List.take (posL, Int.min (2, List.length posL)))
            val rDel = mkRightRel (List.take (posR, Int.min (1, List.length posR)))

            val (view0, _) =
              RelIvm.initIntJoinSum {leftKey = cLk, leftVal = cV, rightKey = cRk, rightGroup = cRg} (l0, rBase)
            val (view1, _) = RelIvm.stepIntJoinSum (view0, lIns, lDel, rIns, rDel)
            val ivmSnap = RelIvm.snapshotIntJoinSum {groupCol = cRg, sumCol = cSum} view1

            (* Expected full batch result after removing deleted rows and adding inserted rows *)
            fun removeOne ([], _) = []
              | removeOne (x :: xs, y) = if x = y then xs else x :: removeOne (xs, y)
            val finalL = List.foldl (fn (y, acc) => removeOne (acc, y))
                           (posL @ List.take (posR, Int.min (2, List.length posR)))
                           (List.take (posL, Int.min (1, List.length posL)))
            val finalR = List.foldl (fn (y, acc) => removeOne (acc, y))
                           (posR @ List.take (posL, Int.min (2, List.length posL)))
                           (List.take (posR, Int.min (1, List.length posR)))
            val fullBatch =
              Rel.groupBy [RelCol.any cRg] [RelExpr.Agg.sum (cSum, cV)]
                (Rel.equijoinOn [("lk", "rk")] (mkLeftRel finalL, mkRightRel finalR))

            fun toAssoc r =
              let
                val ord = Rel.orderBy [RelExpr.Order.asc cRg] r
                val gs = Vector.foldr (op ::) [] (Rel.orderedGetCol cRg ord)
                val ss = Vector.foldr (op ::) [] (Rel.orderedGetCol cSum ord)
              in
                ListPair.zip (gs, ss)
              end
            val a1 = toAssoc ivmSnap
            val a2 = toAssoc fullBatch
            val intJoinOk =
              List.length a1 = List.length a2
              andalso ListPair.all (fn ((g1, s1), (g2, s2)) => g1 = g2 andalso approx (s1, s2)) (a1, a2)
          in
            Prop.holds (joinOk andalso grpOk andalso distOk andalso intJoinOk)
          end)
    end

  val tests =
    Test.describe "relation/props"
      [Test.property "ordHash-realTotal-total-order-and-congruence" propRealTotalOrder,
       Test.property "fdSet-armstrong-axioms-and-canonical-cover" propFdSetArmstrongAndCover,
       Test.property "fdSet-darwen-propagation-verifyOnRows" propDarwenSoundness,
       Test.property "relational-algebra-identities" propAlgebraIdentities,
       Test.property "optimizer-equivalence-incl-lattice-and-cyclic-wcoj" propOptimizerEquivalence,
       Test.property "oltp-snapshot-isolation-and-roundtrip" propOltpSnapshotAndRoundTrip,
       Test.property "ivm-dbsp-homomorphisms-and-intJoinSum" propIvmDbspHomomorphisms]
end

structure RelationPropsMain = Main (struct val name = "relation/props" val tests = RelationPropsTest.tests end)
val () = RelationPropsMain.main ()
