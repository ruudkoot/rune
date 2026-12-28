(* libraries: test/unit collections relation *)
(* Black-box unit and regression tests for `RelWcoj` (CSR tries, Leapfrog Triejoin,
   stratified semi-naive Datalog, `transitiveClosure`) and automatic cyclic
   `WcojNode` dispatch in `RelPlan.optimize`. *)
structure RelWcojSuite =
struct
  infix 1 |>
  fun x |> f = f x
  val check = Expect.that

  val cA = RelCol.int "a"
  val cB = RelCol.int "b"
  val cC = RelCol.int "c"
  val cD = RelCol.int "d"
  val cK = RelCol.int "k"
  val cSrc = RelCol.int "src"
  val cDst = RelCol.int "dst"
  val cStrSrc = RelCol.string "src"
  val cStrDst = RelCol.string "dst"

  fun vec v = Vector.fromList v
  fun vecToList v = Vector.foldr (op ::) [] v

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _) = LESS
    | cmpIntList (_, []) = GREATER
    | cmpIntList (x :: xs, y :: ys) =
        case Int.compare (x, y) of
          EQUAL => cmpIntList (xs, ys)
        | ord => ord

  fun sortIntLists xs = ListSort.sort cmpIntList xs

  fun cmpStrPair ((a1, b1), (a2, b2)) =
    case String.compare (a1, a2) of
      EQUAL => String.compare (b1, b2)
    | ord => ord

  fun sortPairsInt ps =
    ListSort.sort (fn ((a1, b1), (a2, b2)) =>
      case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | ord => ord) ps

  fun extractIntRows (cols : int RelCol.col list) (r : Rel.t) : int list list =
    let
      val mat = Rel.materialize r
      val nr = Rel.nrows mat
      val colVecs = List.map (fn c => Rel.getCol c mat) cols
      val rows =
        List.tabulate (nr, fn i => List.map (fn v => Vector.sub (v, i)) colVecs)
    in
      sortIntLists rows
    end

  val unoptConfig : RelPlan.opt_config = {
    pruneProjections = false,
    pushPredicates = false,
    fuseFilters = false,
    pushToBackends = false,
    latticeRollup = false,
    autoCyclicWcoj = false
  }

  fun testTrieAndPermute () =
    let
      val tuples = [vec [2, 3], vec [1, 4], vec [2, 3], vec [1, 2], vec [1, 4]]
      val tr = RelWcoj.fromTuples {arity = 2, ord = OrdHash.int, tuples = tuples}
      val trEmpty = RelWcoj.fromTuples {arity = 2, ord = OrdHash.int, tuples = []}
      val trPerm = RelWcoj.permute ([1, 0], tr)
      val trPerm2 = RelWcoj.permute ([1, 0], tr)
      val tr3 = RelWcoj.fromTuples {arity = 3, ord = OrdHash.int,
        tuples = [vec [1, 20, 300], vec [1, 10, 400], vec [2, 5, 1]]}
      val tr3Perm = RelWcoj.permute ([2, 0, 1], tr3)
    in
      Expect.eq Int.toString ("trieSize deduplicated", 3, fn () => RelWcoj.trieSize tr);
      Expect.eq Int.toString ("trieArity", 2, fn () => RelWcoj.trieArity tr);
      Expect.eq Int.toString ("empty trieSize", 0, fn () => RelWcoj.trieSize trEmpty);
      Expect.eq Int.toString ("empty trieArity", 2, fn () => RelWcoj.trieArity trEmpty);
      check ("toTuples sorted deduplicated",
        List.map vecToList (RelWcoj.toTuples tr) = [[1, 2], [1, 4], [2, 3]]);
      check ("permute [1, 0] sorts lexicographically",
        List.map vecToList (RelWcoj.toTuples trPerm) = [[2, 1], [3, 2], [4, 1]]);
      check ("repeated permute cached result identical",
        List.map vecToList (RelWcoj.toTuples trPerm2) = [[2, 1], [3, 2], [4, 1]]);
      check ("3-ary permute [2, 0, 1]",
        List.map vecToList (RelWcoj.toTuples tr3Perm)
        = [[1, 2, 5], [300, 1, 20], [400, 1, 10]]);

      (* Non-int string trie *)
      let
        val strTr = RelWcoj.fromTuples {arity = 2, ord = OrdHash.string,
          tuples = [vec ["b", "x"], vec ["a", "z"], vec ["a", "y"], vec ["b", "x"]]}
      in
        Expect.eq Int.toString ("string trieSize", 3, fn () => RelWcoj.trieSize strTr);
        check ("string toTuples",
          List.map vecToList (RelWcoj.toTuples strTr) = [["a", "y"], ["a", "z"], ["b", "x"]])
      end
    end

  fun testLeapfrogWcojAndRel () =
    let
      (* Triangle R(a,b) S(b,c) T(a,c) with skewed dangling stars to exercise AGM leapfrog *)
      val rTuples =
        [vec [1, 2], vec [2, 3], vec [1, 3], vec [3, 1], vec [1, 99], vec [1, 100], vec [1, 101]]
      val sTuples =
        [vec [2, 3], vec [3, 1], vec [2, 4], vec [99, 200], vec [100, 201]]
      val tTuples =
        [vec [1, 3], vec [2, 1], vec [1, 4], vec [3, 3]]
      val trR = RelWcoj.fromTuples {arity = 2, ord = OrdHash.int, tuples = rTuples}
      val trS = RelWcoj.fromTuples {arity = 2, ord = OrdHash.int, tuples = sTuples}
      val trT = RelWcoj.fromTuples {arity = 2, ord = OrdHash.int, tuples = tTuples}

      val joined =
        RelWcoj.wcoj {
          vars = ["a", "b", "c"],
          atoms = [RelWcoj.atom (trR, ["a", "b"]),
                   RelWcoj.atom (trS, ["b", "c"]),
                   RelWcoj.atom (trT, ["a", "c"])]
        }
      val cnt =
        RelWcoj.wcojCount {
          vars = ["a", "b", "c"],
          atoms = [RelWcoj.atom (trR, ["a", "b"]),
                   RelWcoj.atom (trS, ["b", "c"]),
                   RelWcoj.atom (trT, ["a", "c"])]
        }
      (* Expected triangles (a,b,c):
         a=1: R(1,2),S(2,3),T(1,3) -> (1,2,3); R(1,2),S(2,4),T(1,4) -> (1,2,4)
         a=2: R(2,3),S(3,1),T(2,1) -> (2,3,1)
         a=3: R(3,1): S(1,_) empty -> none *)
      val expectedTris = [[1, 2, 3], [1, 2, 4], [2, 3, 1]]

      val relR = Rel.fromColumns [RelCol.fromList cA [1, 2, 1, 3, 1, 1, 1],
                                  RelCol.fromList cB [2, 3, 3, 1, 99, 100, 101]]
      val relS = Rel.fromColumns [RelCol.fromList cB [2, 3, 2, 99, 100],
                                  RelCol.fromList cC [3, 1, 4, 200, 201]]
      val relT = Rel.fromColumns [RelCol.fromList cA [1, 2, 1, 3],
                                  RelCol.fromList cC [3, 1, 4, 3]]
      val relOut =
        RelWcoj.wcojRel {
          atoms = [(["a", "b"], relR), (["b", "c"], relS), (["a", "c"], relT)],
          varOrder = ["a", "b", "c"]
        }

      (* Empty atom yields 0 *)
      val trEmpty = RelWcoj.fromTuples {arity = 2, ord = OrdHash.int, tuples = []}
      val emptyCnt =
        RelWcoj.wcojCount {
          vars = ["a", "b", "c"],
          atoms = [RelWcoj.atom (trR, ["a", "b"]),
                   RelWcoj.atom (trS, ["b", "c"]),
                   RelWcoj.atom (trEmpty, ["a", "c"])]
        }
    in
      Expect.eq Int.toString ("wcojCount triangle", 3, fn () => cnt);
      Expect.eq Int.toString ("wcoj trieSize triangle", 3, fn () => RelWcoj.trieSize joined);
      check ("wcoj triangle tuples", List.map vecToList (RelWcoj.toTuples joined) = expectedTris);
      check ("wcojRel triangle matches",
        extractIntRows [cA, cB, cC] relOut = expectedTris);
      Expect.eq Int.toString ("wcojCount with empty atom", 0, fn () => emptyCnt)
    end

  fun testAutomaticCyclicDispatchAndParity () =
    let
      fun mkEdgeRel (c1, c2, pairs) =
        Rel.fromColumns [RelCol.fromList c1 (List.map #1 pairs),
                         RelCol.fromList c2 (List.map #2 pairs)]

      (* 1. Triangle: R(a,b) |><| S(b,c) |><| T(a,c) -> usesCyclicWcoj = true *)
      val rTri = mkEdgeRel (cA, cB, [(1, 2), (2, 3), (3, 4), (1, 3), (4, 1), (2, 4)])
      val sTri = mkEdgeRel (cB, cC, [(2, 3), (3, 4), (4, 1), (2, 4), (3, 1)])
      val tTri = mkEdgeRel (cA, cC, [(1, 3), (2, 4), (3, 1), (1, 4), (4, 3)])

      val triJoin =
        Rel.equijoin [RelCol.any cA, RelCol.any cC]
          (Rel.equijoin [RelCol.any cB] (rTri, sTri), tTri)
      val triPlan = Rel.optimizePlan triJoin
      val triOpt = Rel.materialize triJoin
      val triUnopt = Rel.materializeWith unoptConfig triJoin
      val triManual =
        RelWcoj.wcojRel {
          atoms = [(["a", "b"], rTri), (["b", "c"], sTri), (["a", "c"], tTri)],
          varOrder = ["a", "b", "c"]
        }

      (* 2. 4-clique K4 over {1,2,3,4} plus extra nodes {5,6} -> usesCyclicWcoj = true *)
      val k4Pairs =
        [(1, 2), (1, 3), (1, 4), (2, 3), (2, 4), (3, 4),
         (2, 1), (3, 1), (4, 1), (3, 2), (4, 2), (4, 3),
         (1, 5), (5, 6), (6, 1)]
      val eAB = mkEdgeRel (cA, cB, k4Pairs)
      val eBC = mkEdgeRel (cB, cC, k4Pairs)
      val eCD = mkEdgeRel (cC, cD, k4Pairs)
      val eAD = mkEdgeRel (cA, cD, k4Pairs)
      val eAC = mkEdgeRel (cA, cC, k4Pairs)
      val eBD = mkEdgeRel (cB, cD, k4Pairs)

      val k4Join =
        eAB
        |> (fn x => Rel.equijoin [RelCol.any cB] (x, eBC))
        |> (fn x => Rel.equijoin [RelCol.any cC] (x, eCD))
        |> (fn x => Rel.equijoin [RelCol.any cA, RelCol.any cD] (x, eAD))
        |> (fn x => Rel.equijoin [RelCol.any cA, RelCol.any cC] (x, eAC))
        |> (fn x => Rel.equijoin [RelCol.any cB, RelCol.any cD] (x, eBD))
      val k4Plan = Rel.optimizePlan k4Join
      val k4Opt = Rel.materialize k4Join
      val k4Unopt = Rel.materializeWith unoptConfig k4Join
      val k4Manual =
        RelWcoj.wcojRel {
          atoms = [(["a", "b"], eAB), (["b", "c"], eBC), (["c", "d"], eCD),
                   (["a", "d"], eAD), (["a", "c"], eAC), (["b", "d"], eBD)],
          varOrder = ["a", "b", "c", "d"]
        }

      (* 3. Acyclic 3-chain: R(a,b) |><| S(b,c) |><| T(c,d) -> usesCyclicWcoj = false *)
      val tChain = mkEdgeRel (cC, cD, [(3, 30), (4, 40), (1, 10)])
      val chainJoin =
        Rel.equijoin [RelCol.any cC]
          (Rel.equijoin [RelCol.any cB] (rTri, sTri), tChain)
      val chainPlan = Rel.optimizePlan chainJoin

      (* 4. Acyclic 3-star: R(k,a) |><| S(k,b) |><| T(k,c) -> usesCyclicWcoj = false *)
      val s1 = mkEdgeRel (cK, cA, [(1, 10), (2, 20)])
      val s2 = mkEdgeRel (cK, cB, [(1, 100), (2, 200)])
      val s3 = mkEdgeRel (cK, cC, [(1, 1000), (3, 3000)])
      val starJoin =
        Rel.equijoin [RelCol.any cK]
          (Rel.equijoin [RelCol.any cK] (s1, s2), s3)
      val starPlan = Rel.optimizePlan starJoin
    in
      check ("triangle plan usesCyclicWcoj = true", RelPlan.usesCyclicWcoj triPlan);
      check ("4-clique plan usesCyclicWcoj = true", RelPlan.usesCyclicWcoj k4Plan);
      check ("acyclic chain plan usesCyclicWcoj = false", not (RelPlan.usesCyclicWcoj chainPlan));
      check ("acyclic star plan usesCyclicWcoj = false", not (RelPlan.usesCyclicWcoj starPlan));

      check ("triangle optimized == unoptimized equijoin",
        extractIntRows [cA, cB, cC] triOpt = extractIntRows [cA, cB, cC] triUnopt);
      check ("triangle optimized == RelWcoj.wcojRel",
        extractIntRows [cA, cB, cC] triOpt = extractIntRows [cA, cB, cC] triManual);

      (* 4-clique on {1,2,3,4} has 4! = 24 permutations (since all pairs distinct in {1..4} and {5,6} not in K4) *)
      Expect.eq Int.toString ("4-clique count = 24", 24, fn () => Rel.nrows k4Opt);
      check ("4-clique optimized == unoptimized equijoin",
        extractIntRows [cA, cB, cC, cD] k4Opt = extractIntRows [cA, cB, cC, cD] k4Unopt);
      check ("4-clique optimized == RelWcoj.wcojRel",
        extractIntRows [cA, cB, cC, cD] k4Opt = extractIntRows [cA, cB, cC, cD] k4Manual);

      check ("acyclic chain executes cleanly",
        extractIntRows [cA, cB, cC, cD] (Rel.materialize chainJoin)
        = extractIntRows [cA, cB, cC, cD] (Rel.materializeWith unoptConfig chainJoin));
      check ("acyclic star executes cleanly",
        extractIntRows [cK, cA, cB, cC] (Rel.materialize starJoin)
        = [[1, 10, 100, 1000]])
    end

  fun testStratifiedDatalog () =
    let
      (* Multi-stratum Datalog with Pos, Neg, Const:
         edge: (1,2), (2,3), (3,4), (2,5)
         blocked: (3,)
         reach(x, y) :- edge(x, y)
         reach(x, z) :- reach(x, y), edge(y, z)
         reachFrom1(y) :- reach(Const 1, y)
         unblockedReach1(y) :- reachFrom1(y), not blocked(y) *)
      val edgeTrie =
        RelWcoj.fromTuples {arity = 2, ord = OrdHash.int,
          tuples = [vec [1, 2], vec [2, 3], vec [3, 4], vec [2, 5]]}
      val blockedTrie =
        RelWcoj.fromTuples {arity = 1, ord = OrdHash.int,
          tuples = [vec [3]]}
      val nodeTrie =
        RelWcoj.fromTuples {arity = 1, ord = OrdHash.int,
          tuples = [vec [1], vec [2], vec [3], vec [4], vec [5]]}

      val rules : int RelWcoj.rule list = [
        {headPred = "reach",
         headArgs = [RelWcoj.Var "x", RelWcoj.Var "y"],
         body = [RelWcoj.Pos ("edge", [RelWcoj.Var "x", RelWcoj.Var "y"])]},
        {headPred = "reach",
         headArgs = [RelWcoj.Var "x", RelWcoj.Var "z"],
         body = [RelWcoj.Pos ("reach", [RelWcoj.Var "x", RelWcoj.Var "y"]),
                 RelWcoj.Pos ("edge", [RelWcoj.Var "y", RelWcoj.Var "z"])]},
        {headPred = "reachFrom1",
         headArgs = [RelWcoj.Var "y"],
         body = [RelWcoj.Pos ("reach", [RelWcoj.Const 1, RelWcoj.Var "y"])]},
        {headPred = "blockedIdb",
         headArgs = [RelWcoj.Var "y"],
         body = [RelWcoj.Pos ("blocked", [RelWcoj.Var "y"])]},
        {headPred = "unblockedReach1",
         headArgs = [RelWcoj.Var "y"],
         body = [RelWcoj.Pos ("reachFrom1", [RelWcoj.Var "y"]),
                 RelWcoj.Neg ("blockedIdb", [RelWcoj.Var "y"])]},
        {headPred = "otherNodes",
         headArgs = [RelWcoj.Var "y"],
         body = [RelWcoj.Pos ("node", [RelWcoj.Var "y"]),
                 RelWcoj.Neg ("unblockedReach1", [RelWcoj.Var "y"])]}
      ]

      val (res, stats) =
        RelWcoj.evalSemiNaive {
          ord = OrdHash.int,
          edb = [("edge", edgeTrie), ("blocked", blockedTrie), ("node", nodeTrie)],
          rules = rules,
          maxIters = 20
        }

      fun findPred nm =
        case List.find (fn (p, _) => p = nm) res of
          SOME (_, tr) => List.map vecToList (RelWcoj.toTuples tr)
        | NONE => []
    in
      check ("multi-stratum stats strata >= 3", #strata stats >= 3);
      check ("reach contains transitive pairs",
        findPred "reach" = [[1, 2], [1, 3], [1, 4], [1, 5], [2, 3], [2, 4], [2, 5], [3, 4]]);
      check ("Const 1 reachFrom1",
        findPred "reachFrom1" = [[2], [3], [4], [5]]);
      check ("Neg unblockedReach1 excludes 3",
        findPred "unblockedReach1" = [[2], [4], [5]]);
      check ("stratum 2 otherNodes = {1, 3}",
        findPred "otherNodes" = [[1], [3]]);

      (* Error 1: Unstratifiable negative cycle: p(x) :- node(x), not q(x); q(x) :- node(x), not p(x) *)
      let
        val nodeTrie = RelWcoj.fromTuples {arity = 1, ord = OrdHash.int, tuples = [vec [1]]}
        val badNegCycle : int RelWcoj.rule list = [
          {headPred = "p", headArgs = [RelWcoj.Var "x"],
           body = [RelWcoj.Pos ("node", [RelWcoj.Var "x"]),
                   RelWcoj.Neg ("q", [RelWcoj.Var "x"])]},
          {headPred = "q", headArgs = [RelWcoj.Var "x"],
           body = [RelWcoj.Pos ("node", [RelWcoj.Var "x"]),
                   RelWcoj.Neg ("p", [RelWcoj.Var "x"])]}
        ]
      in
        Expect.raises ("unstratifiable negative cycle raises DatalogError",
          fn RelWcoj.DatalogError _ => true | _ => false,
          fn () => RelWcoj.evalSemiNaive {ord = OrdHash.int, edb = [("node", nodeTrie)], rules = badNegCycle, maxIters = 10})
      end;

      (* Error 2: Non-range-restricted head variable *)
      let
        val badRange : int RelWcoj.rule list = [
          {headPred = "bad", headArgs = [RelWcoj.Var "x", RelWcoj.Var "unbound"],
           body = [RelWcoj.Pos ("edge", [RelWcoj.Var "x", RelWcoj.Var "y"])]}
        ]
      in
        Expect.raises ("non-range-restricted head var raises DatalogError",
          fn RelWcoj.DatalogError _ => true | _ => false,
          fn () => RelWcoj.evalSemiNaive {ord = OrdHash.int, edb = [("edge", edgeTrie)], rules = badRange, maxIters = 10})
      end;

      (* Error 3: Non-range-restricted negative variable *)
      let
        val badNegVar : int RelWcoj.rule list = [
          {headPred = "bad", headArgs = [RelWcoj.Var "x"],
           body = [RelWcoj.Pos ("blocked", [RelWcoj.Var "x"]),
                   RelWcoj.Neg ("edge", [RelWcoj.Var "x", RelWcoj.Var "free_z"])]}
        ]
      in
        Expect.raises ("non-range-restricted neg var raises DatalogError",
          fn RelWcoj.DatalogError _ => true | _ => false,
          fn () => RelWcoj.evalSemiNaive {ord = OrdHash.int, edb = [("edge", edgeTrie), ("blocked", blockedTrie)], rules = badNegVar, maxIters = 10})
      end;

      (* Error 4: maxIters exceeded *)
      Expect.raises ("maxIters exceeded raises DatalogError",
        fn RelWcoj.DatalogError msg => String.isSubstring "maxIters" msg | _ => false,
        fn () => RelWcoj.evalSemiNaive {ord = OrdHash.int, edb = [("edge", edgeTrie), ("blocked", blockedTrie), ("node", nodeTrie)], rules = rules, maxIters = 1})
    end

  fun testTransitiveClosure () =
    let
      (* Directed graph with a cycle 1->2->3->1 and tail 3->4 *)
      val edgesInt =
        Rel.fromColumns
          [RelCol.fromList cSrc [1, 2, 3, 3],
           RelCol.fromList cDst [2, 3, 1, 4]]
      val tcInt = RelWcoj.transitiveClosure {edges = edgesInt, srcCol = cSrc, dstCol = cDst, maxIters = 10}
      val gotInt =
        let
          val mat = Rel.materialize tcInt
          val ss = vecToList (Rel.getCol cSrc mat)
          val ds = vecToList (Rel.getCol cDst mat)
        in
          sortPairsInt (ListPair.zip (ss, ds))
        end
      val expInt =
        sortPairsInt
          [(1, 1), (1, 2), (1, 3), (1, 4),
           (2, 1), (2, 2), (2, 3), (2, 4),
           (3, 1), (3, 2), (3, 3), (3, 4)]

      (* String transitiveClosure *)
      val edgesStr =
        Rel.fromColumns
          [RelCol.fromList cStrSrc ["a", "b"],
           RelCol.fromList cStrDst ["b", "c"]]
      val tcStr = RelWcoj.transitiveClosure {edges = edgesStr, srcCol = cStrSrc, dstCol = cStrDst, maxIters = 10}
      val gotStr =
        let
          val mat = Rel.materialize tcStr
        in
          ListSort.sort cmpStrPair (ListPair.zip (vecToList (Rel.getCol cStrSrc mat), vecToList (Rel.getCol cStrDst mat)))
        end

      (* Empty relation *)
      val emptyEdges = Rel.empty [RelCol.any cSrc, RelCol.any cDst]
      val tcEmpty = RelWcoj.transitiveClosure {edges = emptyEdges, srcCol = cSrc, dstCol = cDst, maxIters = 5}
    in
      check ("transitiveClosure int cyclic graph", gotInt = expInt);
      check ("transitiveClosure string graph", gotStr = [("a", "b"), ("a", "c"), ("b", "c")]);
      Expect.eq Int.toString ("transitiveClosure empty", 0, fn () => Rel.nrows tcEmpty);
      Expect.raises ("transitiveClosure maxIters exceeded raises DatalogError",
        fn RelWcoj.DatalogError _ => true | _ => false,
        fn () => RelWcoj.transitiveClosure {edges = edgesInt, srcCol = cSrc, dstCol = cDst, maxIters = 1})
    end

  fun testEdgeCasesAndRegressions () =
    let
      (* 1. Repeated variable within an atom even when projected out of `vars` *)
      val tr3 = RelWcoj.fromTuples {arity = 3, ord = OrdHash.int,
        tuples = [vec [1, 5, 5], vec [2, 5, 6], vec [3, 7, 7]]}
      val projSelfEq =
        RelWcoj.wcoj {vars = ["a"], atoms = [RelWcoj.atom (tr3, ["a", "b", "b"])]}
      val tr2NoDiag = RelWcoj.fromTuples {arity = 2, ord = OrdHash.int,
        tuples = [vec [1, 2], vec [3, 4]]}
      val zeroVarNoMatch =
        RelWcoj.wcojCount {vars = [], atoms = [RelWcoj.atom (tr2NoDiag, ["x", "x"])]}
      val () = (
        check ("dropped repeated var enforces col1=col2",
               List.map vecToList (RelWcoj.toTuples projSelfEq) = [[1], [3]]);
        Expect.eq Int.toString ("0-var repeated var non-match count = 0", 0, fn () => zeroVarNoMatch)
      )

      (* 2. Cyclic triangle + chained ears + bag duplicates: opt == unopt *)
      fun mkEdgeRel (c1, c2, pairs) =
        Rel.fromColumns [RelCol.fromList c1 (List.map #1 pairs),
                         RelCol.fromList c2 (List.map #2 pairs)]
      val cE = RelCol.int "e"
      val cF = RelCol.int "f"
      val rTri = mkEdgeRel (cA, cB, [(1, 2), (1, 2), (2, 3)])
      val sTri = mkEdgeRel (cB, cC, [(2, 3), (3, 1)])
      val tTri = mkEdgeRel (cA, cC, [(1, 3), (2, 1)])
      val ear1 = mkEdgeRel (cC, cD, [(3, 30), (3, 30)])
      val ear2 = mkEdgeRel (cD, cE, [(30, 300)])
      val cyclicWithEars =
        Rel.equijoin [RelCol.any cD]
          (Rel.equijoin [RelCol.any cC]
             (Rel.equijoin [RelCol.any cA, RelCol.any cC]
                (Rel.equijoin [RelCol.any cB] (rTri, sTri), tTri),
              ear1),
           ear2)
      val earOpt = Rel.materialize cyclicWithEars
      val earUnopt = Rel.materializeWith unoptConfig cyclicWithEars
      val () = (
        check ("cyclic core + chained ears usesCyclicWcoj", RelPlan.usesCyclicWcoj (Rel.optimizePlan cyclicWithEars));
        (* Multiplicity: rTri has (1,2) twice, ear1 has (3,30) twice -> 2 * 2 = 4 rows *)
        Expect.eq Int.toString ("cyclic + ears preserves duplicate multiplicity = 4", 4, fn () => Rel.nrows earOpt);
        check ("cyclic + ears opt == unopt",
               extractIntRows [cA, cB, cC, cD, cE] earOpt
               = extractIntRows [cA, cB, cC, cD, cE] earUnopt)
      )

      (* 3. 4-clique collapses into single 6-atom WcojNode without trailing binary Join *)
      val k4Pairs = [(1, 2), (1, 3), (1, 4), (2, 3), (2, 4), (3, 4)]
      val k4 =
        mkEdgeRel (cA, cB, k4Pairs)
        |> (fn x => Rel.equijoin [RelCol.any cB] (x, mkEdgeRel (cB, cC, k4Pairs)))
        |> (fn x => Rel.equijoin [RelCol.any cC] (x, mkEdgeRel (cC, cD, k4Pairs)))
        |> (fn x => Rel.equijoin [RelCol.any cA, RelCol.any cD] (x, mkEdgeRel (cA, cD, k4Pairs)))
        |> (fn x => Rel.equijoin [RelCol.any cA, RelCol.any cC] (x, mkEdgeRel (cA, cC, k4Pairs)))
        |> (fn x => Rel.equijoin [RelCol.any cB, RelCol.any cD] (x, mkEdgeRel (cB, cD, k4Pairs)))
      val k4PlanStr = RelPlan.toString (Rel.optimizePlan k4)
      val () =
        check ("4-clique collapses into single WcojNode with no outer Join",
               String.isSubstring "WcojNode" k4PlanStr
               andalso not (String.isSubstring "Join(" k4PlanStr))

      (* 4. wcojRel rejects shared variable omitted from varOrder *)
      val () =
        Expect.raises ("wcojRel rejects shared variable omitted from varOrder",
          fn Rel.SchemaError _ => true | _ => false,
          fn () =>
            RelWcoj.wcojRel {
              atoms = [(["a", "b"], rTri), (["b", "c"], sTri)],
              varOrder = ["a", "c"]
            })

      (* 5. wcojRel with extra zero-overlap payload atom *)
      val payloadRel = Rel.fromColumns [RelCol.fromList cF [99]]
      val withPayload =
        RelWcoj.wcojRel {
          atoms = [(["a", "b"], mkEdgeRel (cA, cB, [(1, 2)])), (["f"], payloadRel)],
          varOrder = ["a", "b"]
        }
    in
      check ("wcojRel with zero-overlap payload atom",
             extractIntRows [cA, cB, cF] withPayload = [[1, 2, 99]])
    end

  val tests =
    Test.describe "relation/wcoj"
      [Test.it "trie-and-permute" testTrieAndPermute,
       Test.it "leapfrog-wcoj-and-rel" testLeapfrogWcojAndRel,
       Test.it "automatic-cyclic-dispatch-and-parity" testAutomaticCyclicDispatchAndParity,
       Test.it "stratified-datalog" testStratifiedDatalog,
       Test.it "transitive-closure" testTransitiveClosure,
       Test.it "edge-cases-and-regressions" testEdgeCasesAndRegressions]
end

structure RelWcojSuiteMain = Main (struct val name = "relation/wcoj" val tests = RelWcojSuite.tests end)
val () = RelWcojSuiteMain.main ()
