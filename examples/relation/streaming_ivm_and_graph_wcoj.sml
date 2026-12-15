(* Standalone Rune-only example: Streaming DBSP IVM, Provenance Semirings,
   Automatic Cyclic WCOJ, Stratified Datalog, and Persistent OLTP Snapshots.
   Demonstrates RelIvm (IntJoinSum + KRelFn with WhySemiring / TropicalSemiring),
   RelPlan.optimize automatic cyclic triangle/diamond WcojNode (usesCyclicWcoj),
   RelWcoj.wcojRel + evalSemiNaive + transitiveClosure, and RelOltp
   snapshot-isolated persistent lookups/updates. *)
structure StreamingIvmAndGraphWcojExample =
struct
  infix 1 |>
  fun x |> f = f x

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("streaming_ivm_and_graph_wcoj failed: " ^ msg)

  fun approx (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= 1.0e~9 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun vecToList v = Vector.foldr (op ::) [] v

  fun sortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) =
            if cmp (x, y) <> GREATER then x :: y :: ys
            else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun cmpIntPair ((a1, b1), (a2, b2)) =
    case Int.compare (a1, a2) of
      EQUAL => Int.compare (b1, b2)
    | ord => ord

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _) = LESS
    | cmpIntList (_, []) = GREATER
    | cmpIntList (x :: xs, y :: ys) =
        case Int.compare (x, y) of
          EQUAL => cmpIntList (xs, ys)
        | ord => ord

  val unoptConfig : RelPlan.opt_config = {
    pruneProjections = false,
    pushPredicates = false,
    fuseFilters = false,
    pushToBackends = false,
    latticeRollup = false,
    autoCyclicWcoj = false
  }

  (* Functorized K-Relations for lineage & min-cost provenance *)
  structure WhyRel = KRelFn (RelIvm.WhySemiring)
  structure TropRel = KRelFn (RelIvm.TropicalSemiring)

  fun runIvmAndProvenance () : string =
    let
      (* 1. Unboxed IntJoinSum DBSP incremental view with snapshot branching *)
      val cAcct = RelCol.int "acct"
      val cAmt = RelCol.real "amt"
      val cDesk = RelCol.int "desk"
      val cGrp = RelCol.int "desk_id"
      val cSum = RelCol.real "desk_total"

      fun mkOrders pairs =
        Rel.fromColumns
          [RelCol.fromList cAcct (List.map #1 pairs),
           RelCol.fromList cAmt (List.map #2 pairs)]
      fun mkDesks pairs =
        Rel.fromColumns
          [RelCol.fromList cAcct (List.map #1 pairs),
           RelCol.fromList cDesk (List.map #2 pairs)]

      fun fullRecompute (orders, desks) : (int * real) list =
        let
          val oR = mkOrders orders
          val dR = mkDesks desks
        in
          if Rel.isEmpty oR orelse Rel.isEmpty dR then []
          else
            let
              val j = Rel.equijoin [RelCol.any cAcct] (oR, dR)
              val g = Rel.groupBy [RelCol.any cDesk] [RelExpr.Agg.sum (cSum, cAmt)] j
            in
              sortBy (fn ((k1, _), (k2, _)) => Int.compare (k1, k2))
                (ListPair.zip (vecToList (Rel.getCol cDesk g), vecToList (Rel.getCol cSum g)))
            end
        end

      fun viewPairs v : (int * real) list =
        let val r = RelIvm.snapshotIntJoinSum {groupCol = cGrp, sumCol = cSum} v
        in
          sortBy (fn ((k1, _), (k2, _)) => Int.compare (k1, k2))
            (ListPair.zip (vecToList (Rel.getCol cGrp r), vecToList (Rel.getCol cSum r)))
        end

      fun pairsEq (a, b) =
        List.length a = List.length b
        andalso ListPair.all (fn ((k1, v1), (k2, v2)) => k1 = k2 andalso approx (v1, v2)) (a, b)

      val o0 = [(1, 120.0), (1, 80.0), (2, 50.0)]
      val d0 = [(1, 10), (2, 10), (3, 20)]
      val (v0, initOut) =
        RelIvm.initIntJoinSum
          {leftKey = cAcct, leftVal = cAmt, rightKey = cAcct, rightGroup = cDesk}
          (mkOrders o0, mkDesks d0)
      val exp0 = fullRecompute (o0, d0)
      val () = need (pairsEq (initOut, exp0), "initIntJoinSum mismatch")

      (* Batch 1: add acct 3 order (+45.0 -> desk 20), cancel acct 2 order (-50.0) *)
      val (v1, delta1) =
        RelIvm.stepIntJoinSum (v0, mkOrders [(3, 45.0)], mkOrders [(2, 50.0)], mkDesks [], mkDesks [])
      val o1 = [(1, 120.0), (1, 80.0), (3, 45.0)]
      val exp1 = fullRecompute (o1, d0)
      val () = need (pairsEq (viewPairs v1, exp1), "stepIntJoinSum v1 mismatch")
      val () = need (List.exists (fn (g, d) => g = 10 andalso approx (d, ~50.0)) delta1
                     andalso List.exists (fn (g, d) => g = 20 andalso approx (d, 45.0)) delta1,
                     "stepIntJoinSum delta1 values mismatch")

      (* Persistent snapshot check: v0 remains unaffected *)
      val () = need (pairsEq (viewPairs v0, exp0), "v0 snapshot mutated after stepIntJoinSum")

      (* 2. KRelFn with WhySemiring (lineage tracking) & TropicalSemiring (min-cost) *)
      val intStrOrd = OrdHash.pair (OrdHash.int, OrdHash.string)
      val tripleOrd = OrdHash.triple (OrdHash.int, OrdHash.string, OrdHash.string)

      val wLeft = WhyRel.fromList intStrOrd [(1, "srcA"), (1, "srcB"), (2, "srcC")]
      val wRight = WhyRel.fromList intStrOrd [(1, "sinkX"), (3, "sinkY")]
      val wJoined =
        WhyRel.equijoin
          {leftKey = #1, rightKey = #1, keyOrd = OrdHash.int,
           combine = fn ((k, s), (_, t)) => (k, s, t),
           outOrd = tripleOrd}
          (wLeft, wRight)
      val wProjected = WhyRel.project OrdHash.int #1 wJoined
      val wWeight1 = WhyRel.weight wProjected 1
      val () = need (not (RelIvm.WhySemiring.isZero wWeight1)
                     andalso WhyRel.size wProjected = 1,
                     "WhyRel equijoin+project unexpected support")

      val tLeft = TropRel.fromList intStrOrd [(1, "p1"), (1, "p1"), (2, "p2")]
      val tRight = TropRel.fromList intStrOrd [(1, "q1")]
      val tJoined =
        TropRel.equijoin
          {leftKey = #1, rightKey = #1, keyOrd = OrdHash.int,
           combine = fn ((k, a), (_, b)) => (k, a, b),
           outOrd = tripleOrd}
          (tLeft, tRight)
      val () = need (TropRel.size tJoined = 1
                     andalso RelIvm.TropicalSemiring.equal
                               (TropRel.weight tJoined (1, "p1", "q1"), RelIvm.TropicalSemiring.one),
                     "TropicalSemiring join weight mismatch")
    in
      "IVM desk totals v1=[(10,200.0),(20,45.0)], WhyProvenance(1)=" ^
      RelIvm.WhySemiring.show wWeight1 ^
      ", Tropical(1)=" ^ RelIvm.TropicalSemiring.show (TropRel.weight tJoined (1, "p1", "q1"))
    end

  fun runGraphWcojAndDatalog () : string =
    let
      val cA = RelCol.int "a"
      val cB = RelCol.int "b"
      val cC = RelCol.int "c"
      val cD = RelCol.int "d"

      fun mkEdgeRel (c1, c2, pairs) =
        Rel.fromColumns
          [RelCol.fromList c1 (List.map #1 pairs),
           RelCol.fromList c2 (List.map #2 pairs)]

      fun extractRows (cols, r) =
        let
          val mat = Rel.materialize r
          val nr = Rel.nrows mat
          val vecs = List.map (fn c => Rel.getCol c mat) cols
        in
          sortBy cmpIntList
            (List.tabulate (nr, fn i => List.map (fn v => Vector.sub (v, i)) vecs))
        end

      (* 1. Cyclic Triangle R(a,b) |><| S(b,c) |><| T(a,c) -> automatic WcojNode *)
      val rTri = mkEdgeRel (cA, cB, [(1, 2), (2, 3), (1, 3), (3, 1), (1, 90), (1, 91)])
      val sTri = mkEdgeRel (cB, cC, [(2, 3), (3, 1), (2, 4), (90, 99)])
      val tTri = mkEdgeRel (cA, cC, [(1, 3), (2, 1), (1, 4), (3, 3)])

      val triJoin =
        Rel.equijoin [RelCol.any cA, RelCol.any cC]
          (Rel.equijoin [RelCol.any cB] (rTri, sTri), tTri)
      val triOptPlan = Rel.optimizePlan triJoin
      val () = need (RelPlan.usesCyclicWcoj triOptPlan,
                     "expected RelPlan.optimize to dispatch triangle onto WcojNode")

      val triOpt = Rel.materialize triJoin
      val triUnopt = Rel.materializeWith unoptConfig triJoin
      val triManual =
        RelWcoj.wcojRel {
          atoms = [(["a", "b"], rTri), (["b", "c"], sTri), (["a", "c"], tTri)],
          varOrder = ["a", "b", "c"]
        }
      val triRows = extractRows ([cA, cB, cC], triOpt)
      val () = need (triRows = [[1, 2, 3], [1, 2, 4], [2, 3, 1]]
                     andalso triRows = extractRows ([cA, cB, cC], triUnopt)
                     andalso triRows = extractRows ([cA, cB, cC], triManual),
                     "triangle WCOJ parity mismatch")

      (* 2. Cyclic Diamond (chordal 4-cycle) A(a,b) |><| B(b,c) |><| C(c,d) |><| D(a,d) |><| E(a,c) *)
      val diaEdges = [(1, 2), (2, 3), (3, 4), (1, 4), (1, 3), (2, 4), (4, 5)]
      val eAB = mkEdgeRel (cA, cB, diaEdges)
      val eBC = mkEdgeRel (cB, cC, diaEdges)
      val eCD = mkEdgeRel (cC, cD, diaEdges)
      val eAD = mkEdgeRel (cA, cD, diaEdges)
      val eAC = mkEdgeRel (cA, cC, diaEdges)

      val diaJoin =
        eAB
        |> (fn x => Rel.equijoin [RelCol.any cB] (x, eBC))
        |> (fn x => Rel.equijoin [RelCol.any cC] (x, eCD))
        |> (fn x => Rel.equijoin [RelCol.any cA, RelCol.any cD] (x, eAD))
        |> (fn x => Rel.equijoin [RelCol.any cA, RelCol.any cC] (x, eAC))
      val diaPlan = Rel.optimizePlan diaJoin
      val () = need (RelPlan.usesCyclicWcoj diaPlan,
                     "expected RelPlan.optimize to dispatch diamond onto WcojNode")

      val diaOpt = Rel.materialize diaJoin
      val diaUnopt = Rel.materializeWith unoptConfig diaJoin
      val diaManual =
        RelWcoj.wcojRel {
          atoms = [(["a", "b"], eAB), (["b", "c"], eBC), (["c", "d"], eCD),
                   (["a", "d"], eAD), (["a", "c"], eAC)],
          varOrder = ["a", "b", "c", "d"]
        }
      val diaRows = extractRows ([cA, cB, cC, cD], diaOpt)
      val () = need (diaRows = [[1, 2, 3, 4]]
                     andalso diaRows = extractRows ([cA, cB, cC, cD], diaUnopt)
                     andalso diaRows = extractRows ([cA, cB, cC, cD], diaManual),
                     "diamond WCOJ parity mismatch")

      (* Acyclic chain must NOT trigger WcojNode *)
      val chainJoin =
        Rel.equijoin [RelCol.any cC] (Rel.equijoin [RelCol.any cB] (eAB, eBC), eCD)
      val () = need (not (RelPlan.usesCyclicWcoj (Rel.optimizePlan chainJoin)),
                     "acyclic chain should not dispatch to WcojNode")

      (* 3. Stratified Semi-Naive Datalog (reachability minus quarantined nodes) *)
      val edgeTrie =
        RelWcoj.fromTuples
          {arity = 2, ord = OrdHash.int,
           tuples = List.map (fn (u, v) => Vector.fromList [u, v])
                      [(1, 2), (2, 3), (3, 4), (2, 5)]}
      val blockedTrie =
        RelWcoj.fromTuples
          {arity = 1, ord = OrdHash.int,
           tuples = [Vector.fromList [3]]}

      val rules : int RelWcoj.rule list = [
        {headPred = "reach",
         headArgs = [RelWcoj.Var "x", RelWcoj.Var "y"],
         body = [RelWcoj.Pos ("edge", [RelWcoj.Var "x", RelWcoj.Var "y"])]},
        {headPred = "reach",
         headArgs = [RelWcoj.Var "x", RelWcoj.Var "z"],
         body = [RelWcoj.Pos ("reach", [RelWcoj.Var "x", RelWcoj.Var "y"]),
                 RelWcoj.Pos ("edge", [RelWcoj.Var "y", RelWcoj.Var "z"])]},
        {headPred = "reach_from_1",
         headArgs = [RelWcoj.Var "y"],
         body = [RelWcoj.Pos ("reach", [RelWcoj.Const 1, RelWcoj.Var "y"])]},
        {headPred = "blocked_idb",
         headArgs = [RelWcoj.Var "y"],
         body = [RelWcoj.Pos ("blocked", [RelWcoj.Var "y"])]},
        {headPred = "safe_reach_1",
         headArgs = [RelWcoj.Var "y"],
         body = [RelWcoj.Pos ("reach_from_1", [RelWcoj.Var "y"]),
                 RelWcoj.Neg ("blocked_idb", [RelWcoj.Var "y"])]}
      ]
      val (dlRes, dlStats) =
        RelWcoj.evalSemiNaive {
          ord = OrdHash.int,
          edb = [("edge", edgeTrie), ("blocked", blockedTrie)],
          rules = rules,
          maxIters = 20
        }
      val safeNodes =
        case List.find (fn (nm, _) => nm = "safe_reach_1") dlRes of
          SOME (_, tr) => List.map vecToList (RelWcoj.toTuples tr)
        | NONE => []
      val () = need (#strata dlStats >= 2 andalso safeNodes = [[2], [4], [5]],
                     "stratified Datalog safe_reach_1 mismatch")

      (* 4. RelWcoj.transitiveClosure over cyclic graph *)
      val cSrc = RelCol.int "src"
      val cDst = RelCol.int "dst"
      val cycEdges =
        Rel.fromColumns
          [RelCol.fromList cSrc [1, 2, 3, 3],
           RelCol.fromList cDst [2, 3, 1, 4]]
      val tc = RelWcoj.transitiveClosure {edges = cycEdges, srcCol = cSrc, dstCol = cDst, maxIters = 10}
      val tcPairs =
        sortBy cmpIntPair (ListPair.zip (vecToList (Rel.getCol cSrc tc), vecToList (Rel.getCol cDst tc)))
      val () = need (List.length tcPairs = 12
                     andalso List.exists (fn p => p = (1, 1)) tcPairs
                     andalso List.exists (fn p => p = (2, 4)) tcPairs,
                     "transitiveClosure mismatch")
    in
      "triangles=" ^ Int.toString (List.length triRows) ^
      ", diamonds=" ^ Int.toString (List.length diaRows) ^
      ", datalog_strata=" ^ Int.toString (#strata dlStats) ^
      ", tc_edges=" ^ Int.toString (List.length tcPairs)
    end

  fun runOltpSnapshots () : string =
    let
      val cId = RelCol.int "id"
      val cSymbol = RelCol.string "symbol"
      val cPos = RelCol.real "pos"

      val seedRel =
        Rel.fromColumnsWithKey [RelCol.any cId]
          [RelCol.fromList cId [10, 20, 30, 40],
           RelCol.fromList cSymbol ["AAPL", "MSFT", "NVDA", "TSLA"],
           RelCol.fromList cPos [100.0, 250.0, 175.0, 50.0]]

      val snap0 = RelOltp.fromRel [RelCol.any cId] seedRel
      val snap1 =
        snap0
        |> RelOltp.insert [RelOltp.cell (cId, 25), RelOltp.cell (cSymbol, "AMD"), RelOltp.cell (cPos, 80.0)]
        |> RelOltp.insertWith
             (fn (oldR, newR) =>
               [RelOltp.cell (cId, RelOltp.get cId oldR),
                RelOltp.cell (cSymbol, RelOltp.get cSymbol oldR),
                RelOltp.cell (cPos, RelOltp.get cPos oldR + RelOltp.get cPos newR)])
             [RelOltp.cell (cId, 20), RelOltp.cell (cSymbol, "MSFT"), RelOltp.cell (cPos, 50.0)]
        |> RelOltp.deleteInt 40

      (* Snapshot isolation: snap0 is unchanged while snap1 reflects insert + merge + delete *)
      val () = need (RelOltp.size snap0 = 4 andalso RelOltp.size snap1 = 4, "OLTP snapshot sizes mismatch")
      val () =
        case (RelOltp.lookupInt 20 snap0, RelOltp.lookupInt 20 snap1) of
          (SOME r0, SOME r1) =>
            need (approx (RelOltp.get cPos r0, 250.0) andalso approx (RelOltp.get cPos r1, 300.0),
                  "OLTP snapshot isolation failed for id=20")
        | _ => raise Fail "missing id=20 in OLTP snapshot"
      val () = need (Option.isSome (RelOltp.lookupInt 40 snap0)
                     andalso not (Option.isSome (RelOltp.lookupInt 40 snap1)),
                     "OLTP delete snapshot isolation failed for id=40")

      val rangeRows =
        RelOltp.rangeLookup {col = cId, lo = SOME 20, hi = SOME 30, inclusiveLo = true, inclusiveHi = true} snap1
      val rangeIds = List.map (RelOltp.get cId) rangeRows
      val () = need (rangeIds = [20, 25, 30], "OLTP rangeLookup [20, 30] mismatch")

      val roundtripRel = RelOltp.toRel snap1
      val () = need (Rel.nrows roundtripRel = 4, "OLTP toRel row count mismatch")
    in
      "snap0_size=" ^ Int.toString (RelOltp.size snap0) ^
      ", snap1_range[20..30]=" ^ Int.toString (List.length rangeIds) ^
      "\n" ^ RelFmt.toString roundtripRel
    end

  fun main () : unit =
    let
      val ivmMsg = runIvmAndProvenance ()
      val wcojMsg = runGraphWcojAndDatalog ()
      val oltpMsg = runOltpSnapshots ()
    in
      print ("Streaming IVM, Graph WCOJ & OLTP Snapshot Summary\n" ^
             "  " ^ ivmMsg ^ "\n" ^
             "  " ^ wcojMsg ^ "\n" ^
             "  " ^ oltpMsg ^ "\n")
    end
end

val () = StreamingIvmAndGraphWcojExample.main ()
