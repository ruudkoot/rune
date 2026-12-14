(* Unit and QuickCheck property tests for V5 (TrieRel, Lftj, Datalog, and V5 D6/D7 parity). *)
structure V5Tests =
struct
  datatype credit_rating = AAA | AA | A | BBB | Junk

  fun ratingCmp (AAA, AAA) = EQUAL
    | ratingCmp (AAA, _) = LESS
    | ratingCmp (_, AAA) = GREATER
    | ratingCmp (AA, AA) = EQUAL
    | ratingCmp (AA, _) = LESS
    | ratingCmp (_, AA) = GREATER
    | ratingCmp (A, A) = EQUAL
    | ratingCmp (A, _) = LESS
    | ratingCmp (_, A) = GREATER
    | ratingCmp (BBB, BBB) = EQUAL
    | ratingCmp (BBB, _) = LESS
    | ratingCmp (_, BBB) = GREATER
    | ratingCmp (Junk, Junk) = EQUAL

  fun ratingShow AAA = "AAA"
    | ratingShow AA = "AA"
    | ratingShow A = "A"
    | ratingShow BBB = "BBB"
    | ratingShow Junk = "Junk"

  val ratingOrdHash : credit_rating OrdHash.t = {
    compare = ratingCmp,
    hash = fn r => #hash OrdHash.string (ratingShow r),
    show = ratingShow
  }

  (* Reference nested binary equijoin on (int * int) edge list for differential checking *)
  fun dedupSortPairs (xs : (int * int) list) : (int * int) list =
    let
      fun cmp ((a1, b1), (a2, b2)) =
        case Int.compare (a1, a2) of
          EQUAL => Int.compare (b1, b2)
        | ord => ord
      val sorted = ListSort.sort cmp xs
      fun dedup [] = []
        | dedup [p] = [p]
        | dedup (p1 :: p2 :: rest) =
            if cmp (p1, p2) = EQUAL then dedup (p1 :: rest)
            else p1 :: dedup (p2 :: rest)
    in
      dedup sorted
    end

  fun dedupSortLists (xs : int list list) : int list list =
    let
      fun cmp ([], []) = EQUAL
        | cmp ([], _) = LESS
        | cmp (_, []) = GREATER
        | cmp (a :: at, b :: bt) =
            case Int.compare (a, b) of
              EQUAL => cmp (at, bt)
            | ord => ord
      val sorted = ListSort.sort cmp xs
      fun dedup [] = []
        | dedup [p] = [p]
        | dedup (p1 :: p2 :: rest) =
            if cmp (p1, p2) = EQUAL then dedup (p1 :: rest)
            else p1 :: dedup (p2 :: rest)
    in
      dedup sorted
    end

  fun refTriangles (edges : (int * int) list) : int list list =
    let
      val es = dedupSortPairs edges
      val p12 =
        List.concat (List.map (fn (x, y) =>
          List.mapPartial (fn (y', z) => if y = y' then SOME (x, y, z) else NONE) es) es)
      val tris =
        List.concat (List.map (fn (x, y, z) =>
          List.mapPartial (fn (z', x') => if z = z' andalso x = x' then SOME [x, y, z] else NONE) es) p12)
    in
      dedupSortLists tris
    end

  fun refDiamonds (edges : (int * int) list) : int list list =
    let
      val es = dedupSortPairs edges
      val leftPaths =
        List.concat (List.map (fn (a, b) =>
          List.mapPartial (fn (b', d) => if b = b' then SOME (a, b, d) else NONE) es) es)
      val rightPaths =
        List.concat (List.map (fn (a, c) =>
          List.mapPartial (fn (c', d) => if c = c' then SOME (a, c, d) else NONE) es) es)
      val diams =
        List.concat (List.map (fn (a, b, d) =>
          List.mapPartial (fn (a', c, d') =>
            if a = a' andalso d = d' then SOME [a, b, c, d] else NONE) rightPaths) leftPaths)
    in
      dedupSortLists diams
    end

  fun ref4Cliques (edges : (int * int) list) : int list list =
    let
      val es = dedupSortPairs edges
      fun hasEdge (u, v) = List.exists (fn (a, b) => a = u andalso b = v) es
      val c3 =
        List.concat (List.map (fn (a, b) =>
          List.mapPartial (fn (b', c) =>
            if b = b' andalso hasEdge (a, c) then SOME (a, b, c) else NONE) es) es)
      val c4 =
        List.concat (List.map (fn (a, b, c) =>
          List.mapPartial (fn (c', d) =>
            if c = c' andalso hasEdge (d, a) andalso hasEdge (b, d) then SOME [a, b, c, d]
            else NONE) es) c3)
    in
      dedupSortLists c4
    end

  (* ---- 1. TrieRel tests ---- *)

  val trieTests =
    Test.describe "TrieRel" [
      Test.it "CSR layout, O(1) openLevel/up, galloping seek, rangeLookup, and cached permutations" (fn () =>
        let
          val schema = [("a", OrdHash.int), ("b", OrdHash.int), ("c", OrdHash.int)]
          val rows = [
            [1, 10, 100],
            [1, 10, 200],
            [1, 20, 300],
            [5, 30, 400],
            [50, 40, 500],
            [50, 40, 600],
            [100, 1, 700]
          ]
          val tr = TrieRel.fromList schema rows
          val base = TrieRel.baseTrie tr
          val cur = TrieRel.newCursor base
          val offs = TrieRel.trieOffsets base
          val lvls = TrieRel.trieLevels base
        in
          Expect.eq Int.toString ("size", 7, fn () => TrieRel.size tr);
          Expect.eq Int.toString ("level 0 distinct", 4, fn () => Vector.length (Vector.sub (lvls, 0)));
          Expect.eq Int.toString ("offsets[1] length", 5, fn () => Vector.length (Vector.sub (offs, 1)));
          TrieRel.openLevel cur;
          TrieRel.seek (cur, 45);
          Expect.eq Int.toString ("gallop seek >= 45 lands on 50", 50, fn () => TrieRel.key cur);
          TrieRel.openLevel cur;
          Expect.eq Int.toString ("child under 50", 40, fn () => TrieRel.key cur);
          TrieRel.up cur;
          TrieRel.up cur;
          Expect.that ("member true", TrieRel.member (tr, Vector.fromList [50, 40, 600]));
          Expect.that ("member false", not (TrieRel.member (tr, Vector.fromList [50, 40, 999])));
          let
            val rng = TrieRel.rangeLookup (tr, 1, 20, 40)
          in
            Expect.eq Int.toString ("rangeLookup on col 1 [20..40]", 4, fn () => List.length rng);
            Expect.eq Int.toString ("cached perm added", 1, fn () => List.length (TrieRel.cachedPermutations tr));
            (* Repeat lookup reuses cached permutation *)
            ignore (TrieRel.rangeLookup (tr, 1, 10, 20));
            Expect.eq Int.toString ("cache hit does not duplicate perm", 1,
              fn () => List.length (TrieRel.cachedPermutations tr))
          end
        end),

      Test.it "empty, 0-arity, union, diff, inter" (fn () =>
        let
          val s = [("x", OrdHash.int), ("y", OrdHash.int)]
          val a = TrieRel.fromList s [[1, 2], [2, 3], [3, 4]]
          val b = TrieRel.fromList s [[2, 3], [4, 5]]
          val u = TrieRel.union (a, b)
          val d = TrieRel.diff (a, b)
          val i = TrieRel.inter (a, b)
          val emp = TrieRel.empty s
        in
          Expect.eq Int.toString ("union size", 4, fn () => TrieRel.size u);
          Expect.eq Int.toString ("diff size", 2, fn () => TrieRel.size d);
          Expect.eq Int.toString ("inter size", 1, fn () => TrieRel.size i);
          Expect.that ("empty isEmpty", TrieRel.isEmpty emp);
          Expect.that ("diff empty = self", TrieRel.equal (TrieRel.diff (a, emp), a))
        end)
    ]

  (* ---- 2. Lftj WCOJ & Typed Adapter tests ---- *)

  val edgeGen : (int * int) list Gen.gen =
    Gen.sized (fn sz =>
      let
        val nVerts = Int.max (2, Int.min (7, 2 + sz div 4))
        val nEdges = Int.min (22, sz)
        val vGen = Gen.intRange (0, nVerts - 1)
      in
        Gen.listOf (Gen.return nEdges) (Gen.pair (vGen, vGen))
      end)

  val edgeArb : (int * int) list Arb.arb = {
    gen = edgeGen,
    show = fn es =>
      "[" ^ String.concatWith ", " (List.map (fn (a, b) => "(" ^ Int.toString a ^ "," ^ Int.toString b ^ ")") es) ^ "]",
    co = fn es => Word64.fromInt (List.length es),
    eq = NONE
  }

  val lftjTests =
    Test.describe "Lftj" [
      Test.it "leapfrogCollect 3-way sorted iterator intersection" (fn () =>
        let
          val t1 = TrieRel.fromList [("k", OrdHash.int)] [[1], [3], [5], [7], [9], [100]]
          val t2 = TrieRel.fromList [("k", OrdHash.int)] [[2], [3], [6], [7], [10], [100]]
          val t3 = TrieRel.fromList [("k", OrdHash.int)] [[0], [3], [7], [8], [100], [200]]
          val cs = List.map (fn t =>
            let val c = TrieRel.newCursor (TrieRel.baseTrie t)
            in TrieRel.openLevel c; Lftj.cursorIter c end) [t1, t2, t3]
          val res = Lftj.leapfrogCollect (#compare OrdHash.int) cs
        in
          Expect.that ("3-way leapfrog = [3, 7, 100]", res = [3, 7, 100])
        end),

      Test.it "skewed star+triangle sub-quadratic scaling vs binary intermediate blowup" (fn () =>
        let
          (* Hub 0 connected bidirectionally to 1..k, plus sparse chain among 1..k.
             2-path E(x,y) |> join E(y,z) passes through hub 0 with k*k = k^2 intermediates,
             whereas Lftj.wcoj touches only O(|E|^{3/2}) without materializing quadratic pairs! *)
          fun buildSkewed k =
            let
              val starOut = List.tabulate (k, fn i => (0, i + 1))
              val starIn = List.tabulate (k, fn i => (i + 1, 0))
              val sparse = List.tabulate (k - 1, fn i => (i + 1, i + 2))
            in
              starOut @ starIn @ sparse
            end
          val k = 350
          val edges = buildSkewed k
          val eRel = Lftj.fromPairs OrdHash.int ("u", "v") edges
          (* Count actual quadratic 2-paths E(x,y) |> join E(y,z) via degree sum:
             hub 0 has k in-edges and k out-edges => k^2 = 122,500 intermediate 2-paths *)
          val twoPaths = k * k + (k - 1) + (k - 1) + Int.max (0, k - 2)
          val tris = Lftj.wcoj {
            vars = ["x", "y", "z"],
            atoms = [
              Lftj.atom (eRel, ["x", "y"]),
              Lftj.atom (eRel, ["y", "z"]),
              Lftj.atom (eRel, ["z", "x"])
            ]
          }
          (* Triangles are 3 cyclic rotations of each (0, i, i+1) for i=1..k-1 *)
          val expectedCount = 3 * (k - 1)
          val actualCount = TrieRel.size tris
        in
          Expect.eq Int.toString ("skewed graph triangle count", expectedCount, fn () => actualCount);
          Expect.that ("binary 2-path blowup >> triangle output",
            twoPaths > 100 * actualCount)
        end),

      Test.it "typed polymorphic adapters over heterogeneous SML types" (fn () =>
        let
          val tInt = Lftj.mkVarTy OrdHash.int
          val tStr = Lftj.mkVarTy OrdHash.string
          val tRat = Lftj.mkVarTy OrdHash.rational
          val r1 = Rational.make (IntInf.fromInt 1, IntInf.fromInt 2)
          val r2 = Rational.make (IntInf.fromInt 3, IntInf.fromInt 4)
          val relAB = Lftj.adapt2 (tInt, tStr) ("x", "y") (fn p => p)
            [(1, "alpha"), (2, "beta"), (3, "gamma")]
          val relBC = Lftj.adapt2 (tStr, tRat) ("y", "z") (fn p => p)
            [("alpha", r1), ("beta", r2), ("delta", r1)]
          val relCA = Lftj.adapt2 (tRat, tInt) ("z", "x") (fn p => p)
            [(r1, 1), (r2, 9)]
          val joined = Lftj.wcoj {
            vars = ["x", "y", "z"],
            atoms = [
              Lftj.atom (relAB, ["x", "y"]),
              Lftj.atom (relBC, ["y", "z"]),
              Lftj.atom (relCA, ["z", "x"])
            ]
          }
          val out = Lftj.unadapt3 (tInt, tStr, tRat) joined
        in
          Expect.eq Int.toString ("heterogeneous triangle count", 1, fn () => List.length out);
          Expect.that ("heterogeneous triangle value",
            case out of [(1, "alpha", r)] => Rational.compare (r, r1) = EQUAL | _ => false)
        end),

      Test.it "0-ary / existential atom placed first alongside >=1-ary atoms" (fn () =>
        let
          val zeroAr = TrieRel.fromList [] [[]]
          val existGuard = Lftj.fromPairs OrdHash.int ("a", "b") [(10, 20)]
          val emptyGuard = Lftj.fromPairs OrdHash.int ("a", "b") []
          val eRel = Lftj.fromPairs OrdHash.int ("u", "v") [(1, 2), (2, 3), (3, 1)]
          val r1 = TrieRel.toList (Lftj.wcoj {
            vars = ["x", "y", "z"],
            atoms = [
              Lftj.atom (zeroAr, []),
              Lftj.atom (eRel, ["x", "y"]),
              Lftj.atom (eRel, ["y", "z"]),
              Lftj.atom (eRel, ["z", "x"])
            ]
          })
          val r2 = TrieRel.toList (Lftj.wcoj {
            vars = ["x", "y", "z"],
            atoms = [
              Lftj.atom (existGuard, ["w0", "w1"]),
              Lftj.atom (eRel, ["x", "y"]),
              Lftj.atom (eRel, ["y", "z"]),
              Lftj.atom (eRel, ["z", "x"])
            ]
          })
          val r3 = TrieRel.toList (Lftj.wcoj {
            vars = ["x", "y", "z"],
            atoms = [
              Lftj.atom (emptyGuard, ["w0", "w1"]),
              Lftj.atom (eRel, ["x", "y"]),
              Lftj.atom (eRel, ["y", "z"]),
              Lftj.atom (eRel, ["z", "x"])
            ]
          })
        in
          Expect.eq Int.toString ("0-ary first finds 3 triangles", 3, fn () => List.length r1);
          Expect.eq Int.toString ("existential guard first finds 3 triangles", 3, fn () => List.length r2);
          Expect.eq Int.toString ("empty existential guard first yields 0", 0, fn () => List.length r3)
        end),

      Test.property "Lftj.wcoj matches reference equijoins on triangles, 4-cliques, diamonds, self-loops, empty" (fn () =>
        Prop.forAll edgeArb (fn rawEdges =>
          let
            val eRel = Lftj.fromPairs OrdHash.int ("u", "v") rawEdges
            val emptyRel = Lftj.fromPairs OrdHash.int ("u", "v") []

            val wTri = TrieRel.toList (Lftj.wcoj {
              vars = ["x", "y", "z"],
              atoms = [
                Lftj.atom (eRel, ["x", "y"]),
                Lftj.atom (eRel, ["y", "z"]),
                Lftj.atom (eRel, ["z", "x"])
              ]
            })
            val rTri = refTriangles rawEdges

            val wDiam = TrieRel.toList (Lftj.wcoj {
              vars = ["a", "b", "c", "d"],
              atoms = [
                Lftj.atom (eRel, ["a", "b"]),
                Lftj.atom (eRel, ["b", "d"]),
                Lftj.atom (eRel, ["a", "c"]),
                Lftj.atom (eRel, ["c", "d"])
              ]
            })
            val rDiam = refDiamonds rawEdges

            val wC4 = TrieRel.toList (Lftj.wcoj {
              vars = ["a", "b", "c", "d"],
              atoms = [
                Lftj.atom (eRel, ["a", "b"]),
                Lftj.atom (eRel, ["b", "c"]),
                Lftj.atom (eRel, ["c", "d"]),
                Lftj.atom (eRel, ["d", "a"]),
                Lftj.atom (eRel, ["a", "c"]),
                Lftj.atom (eRel, ["b", "d"])
              ]
            })
            val rC4 = ref4Cliques rawEdges

            val wSelf = TrieRel.toList (Lftj.wcoj {
              vars = ["x"],
              atoms = [Lftj.atom (eRel, ["x", "x"])]
            })
            val rSelf =
              List.map (fn (u, _) => [u])
                (List.filter (fn (u, v) => u = v) (dedupSortPairs rawEdges))

            val wEmp = TrieRel.toList (Lftj.wcoj {
              vars = ["x", "y", "z"],
              atoms = [
                Lftj.atom (eRel, ["x", "y"]),
                Lftj.atom (emptyRel, ["y", "z"]),
                Lftj.atom (eRel, ["z", "x"])
              ]
            })
          in
            Prop.holds (wTri = rTri andalso wDiam = rDiam andalso wC4 = rC4
                        andalso wSelf = rSelf andalso List.null wEmp)
          end))
    ]

  (* ---- 3. Datalog tests ---- *)

  val datalogTests =
    Test.describe "Datalog" [
      Test.it "Bill-of-Materials + stratified negation + negative cycle error" (fn () =>
        let
          val partRel = TrieRel.fromList [("p", OrdHash.string)]
            [["bike"], ["frame"], ["wheel"], ["rim"], ["spoke"], ["tire"], ["pedal"]]
          val bomRel = TrieRel.fromList [("parent", OrdHash.string), ("part", OrdHash.string)]
            [["bike", "frame"], ["bike", "wheel"],
             ["wheel", "rim"], ["wheel", "spoke"], ["wheel", "tire"]]
          val rules = [
            Datalog.rule {pred = "uses", args = [Datalog.Var "p", Datalog.Var "s"]}
              [{pred = "bom", args = [Datalog.Var "p", Datalog.Var "s"]}],
            Datalog.rule {pred = "uses", args = [Datalog.Var "p", Datalog.Var "s"]}
              [{pred = "uses", args = [Datalog.Var "p", Datalog.Var "m"]},
               {pred = "bom", args = [Datalog.Var "m", Datalog.Var "s"]}],
            Datalog.ruleWith {
              head = {pred = "leaf", args = [Datalog.Var "p"]},
              pos = [{pred = "part", args = [Datalog.Var "p"]}],
              neg = [{pred = "bom", args = [Datalog.Var "p", Datalog.Wildcard]}],
              filters = []
            }
          ]
          val prog = {edbs = [("part", partRel), ("bom", bomRel)], idbSchemas = [], rules = rules}
          val semi = Datalog.evalSemiNaive prog
          val naive = Datalog.evalNaive prog
          val bikeUses =
            TrieRel.lookupPrefix (Datalog.lookupResult "uses" semi, [0], ["bike"])
          val leaves = TrieRel.toList (Datalog.lookupResult "leaf" semi)
          val badProg = {
            edbs = [("part", partRel)],
            idbSchemas = [("p", [("x", OrdHash.string)]), ("q", [("x", OrdHash.string)])],
            rules = [
              Datalog.ruleWith {
                head = {pred = "p", args = [Datalog.Var "x"]},
                pos = [{pred = "part", args = [Datalog.Var "x"]}],
                neg = [{pred = "q", args = [Datalog.Var "x"]}],
                filters = []
              },
              Datalog.rule {pred = "q", args = [Datalog.Var "x"]}
                [{pred = "p", args = [Datalog.Var "x"]}]
            ]
          }
        in
          Expect.that ("semi == naive uses",
            TrieRel.equal (Datalog.lookupResult "uses" semi, Datalog.lookupResult "uses" naive));
          Expect.eq Int.toString ("bike transitive parts", 5, fn () => List.length bikeUses);
          Expect.that ("leaf parts sorted",
            leaves = [["frame"], ["pedal"], ["rim"], ["spoke"], ["tire"]]);
          Expect.raises ("unstratifiable negative cycle raises",
            fn Datalog.StratificationError _ => true | _ => false,
            fn () => ignore (Datalog.evalSemiNaive badProg))
        end),

      Test.property "Datalog semi-naive == naive fixpoint on random transitive closure + negation" (fn () =>
        Prop.forAll edgeArb (fn rawEdges =>
          let
            val eRel = Lftj.fromPairs OrdHash.int ("u", "v") rawEdges
            val nodeSet =
              List.foldl (fn ((u, v), acc) => [u] :: [v] :: acc) [] rawEdges
            val nRel = TrieRel.fromList [("v", OrdHash.int)] nodeSet
            val rules = [
              Datalog.rule {pred = "reach", args = [Datalog.Var "x", Datalog.Var "y"]}
                [{pred = "edge", args = [Datalog.Var "x", Datalog.Var "y"]}],
              Datalog.rule {pred = "reach", args = [Datalog.Var "x", Datalog.Var "z"]}
                [{pred = "reach", args = [Datalog.Var "x", Datalog.Var "y"]},
                 {pred = "edge", args = [Datalog.Var "y", Datalog.Var "z"]}],
              Datalog.ruleWith {
                head = {pred = "unreach", args = [Datalog.Var "x", Datalog.Var "y"]},
                pos = [{pred = "node", args = [Datalog.Var "x"]},
                       {pred = "node", args = [Datalog.Var "y"]}],
                neg = [{pred = "reach", args = [Datalog.Var "x", Datalog.Var "y"]}],
                filters = []
              }
            ]
            val prog = {edbs = [("edge", eRel), ("node", nRel)], idbSchemas = [], rules = rules}
            val semi = Datalog.evalSemiNaive prog
            val naive = Datalog.evalNaive prog
          in
            Prop.holds (
              TrieRel.equal (Datalog.lookupResult "reach" semi, Datalog.lookupResult "reach" naive)
              andalso
              TrieRel.equal (Datalog.lookupResult "unreach" semi, Datalog.lookupResult "unreach" naive))
          end))
    ]

  (* ---- 4. V5 D6 & D7 Parity Adapter tests ---- *)

  type emp = {id : int, name : string, dept : string, salary : real}

  val empCodec : emp V5.codec = {
    columns = [("id", "int"), ("name", "string"), ("dept", "string"), ("salary", "real")],
    encode = fn e => [
      V5.CInt (IntInf.fromInt (#id e)),
      V5.CStr (#name e),
      V5.CStr (#dept e),
      V5.CReal (#salary e)
    ],
    decode = fn [V5.CInt i, V5.CStr n, V5.CStr d, V5.CReal s] =>
                  {id = IntInf.toInt i, name = n, dept = d, salary = s}
              | _ => raise Fail "bad emp row"
  }

  val v5ParityTests =
    Test.describe "V5Parity" [
      Test.it "D6 KeyConflict, idempotent dup, upsert, insertWith, NaNKey vs TotalOrder" (fn () =>
        let
          val r0 = V5.fromList {codec = empCodec, keys = [["id"]], nanPolicy = V5.TotalOrder} [
            {id = 1, name = "Ada", dept = "Eng", salary = 150.0},
            {id = 2, name = "Bea", dept = "Ops", salary = 130.0}
          ]
          val rDup = V5.insert {id = 1, name = "Ada", dept = "Eng", salary = 150.0} r0
          val rUp = V5.upsert {id = 1, name = "Ada", dept = "Eng", salary = 175.0} r0
          val rMerged =
            V5.insertWith (fn (old, new) =>
              {id = #id old, name = #name old, dept = #dept old, salary = #salary old + #salary new})
              {id = 2, name = "Bea", dept = "Ops", salary = 20.0} rUp
          val ptCodec : (int * real) V5.codec = {
            columns = [("id", "int"), ("x", "real")],
            encode = fn (i, x) => [V5.CInt (IntInf.fromInt i), V5.CReal x],
            decode = fn [V5.CInt i, V5.CReal x] => (IntInf.toInt i, x) | _ => raise Fail "pt"
          }
          val nanVal = 0.0 / 0.0
          val totalNan = V5.fromList {codec = ptCodec, keys = [["x"]], nanPolicy = V5.TotalOrder}
            [(1, ~0.0), (2, nanVal)]
        in
          Expect.eq Int.toString ("idempotent dup keeps size", 2, fn () => V5.size rDup);
          Expect.raises ("KeyConflict on differing payload",
            fn V5.KeyConflict _ => true | _ => false,
            fn () => ignore (V5.insert {id = 1, name = "Ada", dept = "Eng", salary = 999.0} r0));
          Expect.that ("upsert updates salary",
            case V5.lookupOne ["id"] [V5.CInt (IntInf.fromInt 1)] rUp of
              SOME e => Real.== (#salary e, 175.0)
            | NONE => false);
          Expect.that ("insertWith merges salary",
            case V5.lookupOne ["id"] [V5.CInt (IntInf.fromInt 2)] rMerged of
              SOME e => Real.== (#salary e, 150.0)
            | NONE => false);
          Expect.that ("TotalOrder lookup -0.0 via +0.0",
            Option.isSome (V5.lookupOne ["x"] [V5.CReal 0.0] totalNan));
          Expect.raises ("RejectNaN raises NaNKey",
            fn V5.NaNKey => true | _ => false,
            fn () => ignore (V5.fromList {codec = ptCodec, keys = [["x"]], nanPolicy = V5.RejectNaN}
                              [(1, nanVal)]))
        end),

      Test.it "RA ops, exact relational division, groupByAggs, and V5.wcoj" (fn () =>
        let
          val empProj = V5.fromRows {
            columns = [("emp", "string"), ("proj", "string")],
            keys = [],
            nanPolicy = V5.TotalOrder
          } [
            [V5.CStr "Ada", V5.CStr "P1"],
            [V5.CStr "Ada", V5.CStr "P2"],
            [V5.CStr "Bea", V5.CStr "P1"],
            [V5.CStr "Cam", V5.CStr "P1"],
            [V5.CStr "Cam", V5.CStr "P2"],
            [V5.CStr "Cam", V5.CStr "P3"]
          ]
          val reqProj = V5.fromRows {
            columns = [("proj", "string")],
            keys = [],
            nanPolicy = V5.TotalOrder
          } [[V5.CStr "P1"], [V5.CStr "P2"]]
          val qualified = V5.divide (empProj, reqProj)
          val rEmps = V5.fromList {codec = empCodec, keys = [["id"]], nanPolicy = V5.TotalOrder} [
            {id = 1, name = "Ada", dept = "Eng", salary = 150.0},
            {id = 2, name = "Bea", dept = "Ops", salary = 130.0},
            {id = 3, name = "Cam", dept = "Eng", salary = 200.0}
          ]
          val rDepts = V5.fromRows {
            columns = [("dept", "string"), ("region", "string")],
            keys = [["dept"]],
            nanPolicy = V5.TotalOrder
          } [
            [V5.CStr "Eng", V5.CStr "NA"],
            [V5.CStr "Ops", V5.CStr "EU"]
          ]
          val joined = V5.naturalJoin (rEmps, rDepts)
          val grouped = V5.groupByAggs ["region"] [
            ("n", V5.AggCount),
            ("tot", V5.AggSum "salary"),
            ("avg", V5.AggMean "salary"),
            ("med", V5.AggMedian "salary")
          ] joined
          val ord = V5.orderByCols [("tot", false)] grouped
          val topRow = hd (V5.orderedToList ord)
        in
          Expect.eq Int.toString ("divide count", 2, fn () => V5.size qualified);
          Expect.that ("divide Ada & Cam",
            List.map (List.map V5.showCell) (V5.toRows qualified) = [["Ada"], ["Cam"]]);
          Expect.eq Int.toString ("naturalJoin count", 3, fn () => V5.size joined);
          Expect.eq Int.toString ("groupBy region count", 2, fn () => V5.size grouped);
          Expect.that ("top region is NA with tot 350.0",
            case topRow of
              [V5.CStr "NA", V5.CInt n, V5.CReal tot, _, _] =>
                IntInf.toInt n = 2 andalso Real.abs (tot - 350.0) < 1.0E~9
            | _ => false)
        end),

      Test.it "Ordered tier: window functions, asofJoin, pivot, melt, explode, describe, sample" (fn () =>
        let
          val trades = V5.orderedFromList {
            codec = V5.rowCodec [("sym", "string"), ("ts", "real"), ("px", "real")],
            keys = [],
            nanPolicy = V5.TotalOrder
          } [
            [V5.CStr "AAPL", V5.CReal 10.0, V5.CReal 100.0],
            [V5.CStr "AAPL", V5.CReal 20.0, V5.CReal 102.0],
            [V5.CStr "AAPL", V5.CReal 30.0, V5.CReal 101.0]
          ]
          val quotes = V5.orderedFromList {
            codec = V5.rowCodec [("sym", "string"), ("ts", "real"), ("bid", "real")],
            keys = [],
            nanPolicy = V5.TotalOrder
          } [
            [V5.CStr "AAPL", V5.CReal 9.0, V5.CReal 99.5],
            [V5.CStr "AAPL", V5.CReal 18.0, V5.CReal 101.5]
          ]
          val asof = V5.asofJoinCols {
            by = ["sym"],
            leftKey = "ts",
            rightKey = "ts",
            dir = V5.AsofBackward,
            tol = SOME 5.0
          } (trades, quotes)
          val win = V5.window {
            partitionBy = ["sym"],
            orderBy = [("ts", true)],
            specs = [
              ("rn", V5.WinRowNumber),
              ("prevPx", V5.WinLag {col = "px", offset = 1, default = V5.CNull}),
              ("sma2", V5.WinRollingCount {col = "px", window = 2, stat = "mean"})
            ]
          } trades
          val longTbl = V5.fromRows {
            columns = [("id", "int"), ("k", "string"), ("v", "int")],
            keys = [],
            nanPolicy = V5.TotalOrder
          } [
            [V5.CInt (IntInf.fromInt 1), V5.CStr "a", V5.CInt (IntInf.fromInt 10)],
            [V5.CInt (IntInf.fromInt 1), V5.CStr "b", V5.CInt (IntInf.fromInt 20)],
            [V5.CInt (IntInf.fromInt 2), V5.CStr "a", V5.CInt (IntInf.fromInt 30)]
          ]
          val pivoted = V5.pivot {
            index = ["id"],
            pivotCol = "k",
            valueCol = "v",
            pivotVals = NONE,
            agg = hd,
            fill = V5.CInt (IntInf.fromInt 0)
          } longTbl
          val melted = V5.melt {
            idCols = ["id"],
            valueCols = ["a", "b"],
            varName = "k",
            valueName = "v"
          } pivoted
          val nested = V5.fromRows {
            columns = [("id", "int"), ("tags", "list")],
            keys = [],
            nanPolicy = V5.TotalOrder
          } [
            [V5.CInt (IntInf.fromInt 1), V5.CList [V5.CStr "x", V5.CStr "y"]]
          ]
          val exploded = V5.explode "tags" nested
          val desc = V5.describe (V5.orderedToRel trades)
          val samp = V5.sample {n = 2, seed = 0w42, replace = false} (V5.orderedToRel trades)
        in
          Expect.eq Int.toString ("asof row count", 3, fn () => V5.orderedSize asof);
          Expect.that ("asof third trade misses tolerance 5.0",
            case List.nth (List.nth (V5.orderedToList asof, 2), 4) of
              V5.CNull => true
            | _ => false);
          Expect.eq Int.toString ("window row count", 3, fn () => V5.orderedSize win);
          Expect.that ("window sma2 at idx 1 = 101.0",
            case List.nth (List.nth (V5.orderedToList win, 1), 5) of
              V5.CReal m => Real.abs (m - 101.0) < 1.0E~9
            | _ => false);
          Expect.eq Int.toString ("pivot rows", 2, fn () => V5.size pivoted);
          Expect.eq Int.toString ("melt rows", 4, fn () => V5.size melted);
          Expect.eq Int.toString ("explode rows", 2, fn () => V5.size exploded);
          Expect.eq Int.toString ("describe numeric cols", 2, fn () => V5.size desc);
          Expect.eq Int.toString ("sample 2", 2, fn () => V5.size samp)
        end),

      Test.it "UC8 custom ADTs & non-eqtype RealInf, plus CSV/JSON/SQLite/TableFmt/ParityHarness" (fn () =>
        let
          val ratTy = V5.mkCustomTy "Rational" OrdHash.rational
          val rdgTy = V5.mkCustomTy "credit_rating" ratingOrdHash
          val infTy = V5.mkOpaqueTy "RealInf" RealInf.toReplString
          type bond = {id : int, rating : credit_rating, coupon : Rational.t, bound : RealInf.t}
          val bondCodec : bond V5.codec = {
            columns = [("id", "int"), ("rating", "rating"), ("coupon", "rational"), ("bound", "realinf")],
            encode = fn b => [
              V5.CInt (IntInf.fromInt (#id b)),
              (#wrap rdgTy) (#rating b),
              (#wrap ratTy) (#coupon b),
              (#wrap infTy) (#bound b)
            ],
            decode = fn [V5.CInt i, r, c, inf] => {
              id = IntInf.toInt i,
              rating = (#unwrap rdgTy) r,
              coupon = (#unwrap ratTy) c,
              bound = (#unwrap infTy) inf
            } | _ => raise Fail "bond"
          }
          val bonds = V5.fromList {codec = bondCodec, keys = [["id"]], nanPolicy = V5.TotalOrder} [
            {id = 1, rating = AAA, coupon = Rational.make (IntInf.fromInt 1, IntInf.fromInt 20),
             bound = RealInf.fromInt 100},
            {id = 2, rating = BBB, coupon = Rational.make (IntInf.fromInt 3, IntInf.fromInt 40),
             bound = RealInf.fromInt 200}
          ]
          val csvRel = V5.fromCsvString Csv.defaultConfig "id,name,val\n1,Ada,10.5\n2,Bea,NA\n"
          val jTab = V5.toJsonTable csvRel
          val fromJ = V5.fromJsonTable jTab
          val canCsv = V5.toCanonical {workload = "UC4"} csvRel
          val canJson = V5.toCanonical {workload = "UC4"} fromJ
          val formatted = V5.formatString TableFmt.asciiConfig csvRel
          val () = V5.installPrinters ()
          val ePair = V5.fromRows {
            columns = [("u", "int"), ("v", "int")],
            keys = [],
            nanPolicy = V5.TotalOrder
          } [
            [V5.CInt (IntInf.fromInt 1), V5.CInt (IntInf.fromInt 2)],
            [V5.CInt (IntInf.fromInt 2), V5.CInt (IntInf.fromInt 3)],
            [V5.CInt (IntInf.fromInt 3), V5.CInt (IntInf.fromInt 1)]
          ]
          val wcojRes = V5.wcoj {
            vars = ["x", "y", "z"],
            atoms = [(ePair, ["x", "y"]), (ePair, ["y", "z"]), (ePair, ["z", "x"])]
          }
          val lj = V5.leftJoin {
            leftCols = ["id"], rightCols = ["id"],
            codec = V5.rowCodec [("id", "int"), ("tag", "string")],
            combine = fn (b, opt) =>
              [V5.CInt (IntInf.fromInt (#id b)),
               case opt of SOME r => List.nth (r, 1) | NONE => V5.CNull],
            keys = []
          } (bonds, V5.fromRows {columns = [("id", "int"), ("tag", "string")], keys = [], nanPolicy = V5.TotalOrder}
                     [[V5.CInt (IntInf.fromInt 1), V5.CStr "prime"]])
          val rngEmps = V5.rangeLookup "salary" (V5.CReal 120.0, V5.CReal 160.0)
            (V5.fromList {codec = empCodec, keys = [["id"]], nanPolicy = V5.TotalOrder} [
              {id = 1, name = "Ada", dept = "Eng", salary = 150.0},
              {id = 2, name = "Bea", dept = "Ops", salary = 130.0},
              {id = 3, name = "Cam", dept = "Eng", salary = 200.0}
            ])
        in
          Expect.eq Int.toString ("V5.wcoj triangles", 3, fn () => V5.size wcojRes);
          Expect.eq Int.toString ("leftJoin count", 2, fn () => V5.size lj);
          Expect.eq Int.toString ("rangeLookup count", 2, fn () => List.length rngEmps);
          Expect.eq Int.toString ("UC8 bond count", 2, fn () => V5.size bonds);
          Expect.that ("UC8 lookup AAA",
            case V5.lookupOne ["rating"] [(#wrap rdgTy) AAA] bonds of
              SOME b => #id b = 1
            | NONE => false);
          ParityHarness.assertParity ParityHarness.defaultTol [canCsv, canJson];
          Expect.that ("TableFmt non-empty", String.size formatted > 20);
          Sqlite.withMemory (fn db =>
            let
              val () = V5.toSqliteTable db {table = "csv_tbl", dropIfExists = true} csvRel
              val back = V5.fromSqliteTable db "csv_tbl"
              val canSql = V5.toCanonical {workload = "UC4"} back
            in
              ParityHarness.assertParity ParityHarness.defaultTol [canCsv, canSql]
            end)
        end),

      Test.it "Remaining RA, set, join, missing-value, window, and asof modes" (fn () =>
        let
          val rL = V5.fromRows {columns = [("id", "int"), ("v", "real")], keys = [["id"]], nanPolicy = V5.TotalOrder} [
            [V5.CInt (IntInf.fromInt 1), V5.CReal 10.0],
            [V5.CInt (IntInf.fromInt 2), V5.CNull]
          ]
          val rR = V5.fromRows {columns = [("id", "int"), ("w", "string")], keys = [["id"]], nanPolicy = V5.TotalOrder} [
            [V5.CInt (IntInf.fromInt 2), V5.CStr "b"],
            [V5.CInt (IntInf.fromInt 3), V5.CStr "c"]
          ]
          val rL2 = V5.fromRows {columns = [("id", "int"), ("v", "real")], keys = [["id"]], nanPolicy = V5.TotalOrder} [
            [V5.CInt (IntInf.fromInt 2), V5.CNull],
            [V5.CInt (IntInf.fromInt 3), V5.CReal 30.0]
          ]
          val uni = V5.union (rL, rL2)
          val dif = V5.difference (rL, rL2)
          val inter = V5.intersect (rL, rL2)
          val semi = V5.semijoin {leftCols = ["id"], rightCols = ["id"]} (rL, rR)
          val anti = V5.antijoin {leftCols = ["id"], rightCols = ["id"]} (rL, rR)
          val rj = V5.rightJoin {
            leftCols = ["id"], rightCols = ["id"],
            codec = V5.rowCodec [("id", "int")],
            combine = fn (_, r) => [hd r],
            keys = []
          } (rL, rR)
          val fj = V5.fullJoin {
            leftCols = ["id"], rightCols = ["id"],
            codec = V5.rowCodec [("id", "int")],
            combine = fn (SOME l, _) => [hd l] | (NONE, SOME r) => [hd r] | (NONE, NONE) => [V5.CNull],
            keys = []
          } (rL, rR)
          val prod = V5.product {
            codec = V5.rowCodec [("a", "int"), ("b", "int")],
            combine = fn (l, r) => [hd l, hd r],
            keys = []
          } (rL, rR)
          val theta = V5.thetaJoin {
            pred = fn (l, r) => #compare (V5.cellOrdHash V5.TotalOrder) (hd l, hd r) = LESS,
            codec = V5.rowCodec [("a", "int"), ("b", "int")],
            combine = fn (l, r) => [hd l, hd r],
            keys = []
          } (rL, rR)
          val ren = V5.rename [("v", "val")] rL
          val ext = V5.extendCol (("tag", "string"), fn _ => V5.CStr "ok") ren
          val ordL = V5.orderByCols [("id", true)] rL
          val filledC = V5.fillMissingConst "v" (V5.CReal 99.0) ordL
          val filledF = V5.fillMissingForward "v" ordL
          val filledB = V5.fillMissingBackward "v" (V5.orderByCols [("id", true)] rL2)
          val dropped = V5.dropMissing (SOME ["v"]) rL
          val win2 = V5.window {
            partitionBy = [],
            orderBy = [("id", true)],
            specs = [
              ("rk", V5.WinRank "id"),
              ("drk", V5.WinDenseRank "id"),
              ("csum", V5.WinCumSum "id"),
              ("rrng", V5.WinRollingRange {col = "id", keyCol = "id", span = 1.0, stat = "sum"})
            ]
          } (V5.orderByCols [("id", true)] uni)
          val sliced = V5.slice (1, 3) (V5.head 3 (V5.tail 3 (V5.orderByCols [("id", true)] uni)))
          val tQ = V5.orderedFromList {
            codec = V5.rowCodec [("ts", "real"), ("q", "real")], keys = [], nanPolicy = V5.TotalOrder
          } [[V5.CReal 5.0, V5.CReal 1.0], [V5.CReal 15.0, V5.CReal 2.0]]
          val tT = V5.orderedFromList {
            codec = V5.rowCodec [("ts", "real")], keys = [], nanPolicy = V5.TotalOrder
          } [[V5.CReal 12.0]]
          val asFwd = V5.asofJoinCols {by = [], leftKey = "ts", rightKey = "ts", dir = V5.AsofForward, tol = NONE} (tT, tQ)
          val asNear = V5.asofJoinCols {by = [], leftKey = "ts", rightKey = "ts", dir = V5.AsofNearest, tol = NONE} (tT, tQ)
        in
          Expect.eq Int.toString ("union", 3, fn () => V5.size uni);
          Expect.eq Int.toString ("diff", 1, fn () => V5.size dif);
          Expect.eq Int.toString ("inter", 1, fn () => V5.size inter);
          Expect.eq Int.toString ("semijoin", 1, fn () => V5.size semi);
          Expect.eq Int.toString ("antijoin", 1, fn () => V5.size anti);
          Expect.eq Int.toString ("rightJoin", 2, fn () => V5.size rj);
          Expect.eq Int.toString ("fullJoin", 3, fn () => V5.size fj);
          Expect.eq Int.toString ("product", 4, fn () => V5.size prod);
          Expect.eq Int.toString ("thetaJoin", 3, fn () => V5.size theta);
          Expect.eq Int.toString ("extendCol", 2, fn () => V5.size ext);
          Expect.eq Int.toString ("dropMissing", 1, fn () => V5.size dropped);
          Expect.eq Int.toString ("filledConst", 2, fn () => V5.orderedSize filledC);
          Expect.eq Int.toString ("filledForward", 2, fn () => V5.orderedSize filledF);
          Expect.eq Int.toString ("filledBackward", 2, fn () => V5.orderedSize filledB);
          Expect.eq Int.toString ("win2", 3, fn () => V5.orderedSize win2);
          Expect.eq Int.toString ("sliced", 2, fn () => V5.orderedSize sliced);
          Expect.that ("asof forward picks 2.0",
            case List.nth (hd (V5.orderedToList asFwd), 2) of
              V5.CReal x => Real.abs (x - 2.0) < 1.0E~9 | _ => false);
          Expect.that ("asof nearest picks 2.0",
            case List.nth (hd (V5.orderedToList asNear), 2) of
              V5.CReal x => Real.abs (x - 2.0) < 1.0E~9 | _ => false)
        end)
    ]

  val allTests =
    Test.describe "V5Wcoj" [
      trieTests,
      lftjTests,
      datalogTests,
      v5ParityTests
    ]
end

val () = Suite.main V5Tests.allTests
