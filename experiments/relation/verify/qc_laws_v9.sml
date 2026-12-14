(* QuickCheck algebraic law suite for V9 (--experimental-records):
   V9Rel bulk fromList/fromVector == V7Rel set semantics, equijoinOn, project,
   divide, V9Rel OLTP ops + snapshot isolation, V9Wcoj triangles/reach,
   V9Ivm DBSP stepJoin/groupCountSumRealDelta, V9Plan pushdown equivalence. *)
structure QcLawsV9 =
struct
  fun mkArb (gen : 'a Gen.gen, show : 'a -> string) : 'a Arb.arb =
    {gen = gen, show = show, co = fn _ => 0w0, eq = NONE}

  val tagIntGen : int Gen.gen = Gen.intRange (0, 3)
  val smallIntGen : int Gen.gen = Gen.intRange (~4, 4)
  val kvPairGen : (int * int) Gen.gen = Gen.pair (tagIntGen, smallIntGen)
  val kvListGen : (int * int) list Gen.gen = Gen.list kvPairGen

  fun showKvList (xs : (int * int) list) : string =
    "[" ^ String.concatWith ", "
      (List.map (fn (k, v) => "(" ^ Int.toString k ^ "," ^ Int.toString v ^ ")") xs) ^ "]"

  val kvPairArb : (int * int) Arb.arb =
    mkArb (kvPairGen, fn (k, v) => "(" ^ Int.toString k ^ "," ^ Int.toString v ^ ")")

  val kvListArb : (int * int) list Arb.arb =
    mkArb (kvListGen, showKvList)

  val kv3ListArb : ((int * int) list * (int * int) list * (int * int) list) Arb.arb =
    Arb.triple (kvListArb, kvListArb, kvListArb)

  val abcListArb : (int * int * int) list Arb.arb =
    mkArb (
      Gen.list (Gen.triple (Gen.intRange (0, 2), Gen.intRange (0, 2), Gen.intRange (0, 2))),
      fn _ => "<abc>")

  val divArb : ((int * int) list * int list) Arb.arb =
    mkArb (
      Gen.pair (Gen.list (Gen.pair (Gen.intRange (0, 3), Gen.intRange (0, 2))),
                Gen.list (Gen.intRange (0, 2))),
      fn _ => "<div inputs>")

  val graphEdgesArb : (int * int) list Arb.arb =
    let
      val gen = Gen.sized (fn sz =>
        let
          val nVerts = Int.max (2, Int.min (6, 2 + sz div 5))
          val nEdges = Int.min (18, sz)
          val vGen = Gen.intRange (0, nVerts - 1)
        in
          Gen.listOf (Gen.return nEdges) (Gen.pair (vGen, vGen))
        end)
    in
      mkArb (gen, showKvList)
    end

  type z_delta = ((int * int) * int) list
  val zDeltaArb : ((z_delta * z_delta) * (z_delta * z_delta)) Arb.arb =
    let
      val wGen = Gen.intRange (~2, 2)
      val zGen = Gen.list (Gen.pair (kvPairGen, wGen))
    in
      mkArb (Gen.pair (Gen.pair (zGen, zGen), Gen.pair (zGen, zGen)), fn _ => "<z_deltas>")
    end

  type kv = {k : int, v : int}
  type ks = {k : int, s : string}
  type kvs = {k : int, v : int, s : string}
  type abc = {a : int, b : int, c : int}
  type ab = {a : int, b : int}
  type a_row = {a : int}
  type b_row = {b : int}
  type edge = {src : int, dst : int}
  type tri = {x : int, y : int, z : int}

  (* V7 baseline specs *)
  val v7KvKey = V7Rel.key "kv" ["k", "v"] (fn (r : kv) => r) _ordHash
  val v7KvSpec : kv V7Rel.spec = V7Rel.makeSpec {
    name = SOME "kv", policy = V7Rel.EagerHash,
    keys = [V7Rel.anyKey v7KvKey],
    rowEqual = SOME (fn (x, y) => #k x = #k y andalso #v x = #v y),
    columns = [V7Rel.Col.int ("k", #k), V7Rel.Col.int ("v", #v)],
    fds = []
  }

  (* V9 specs *)
  val kvKey = V9Rel.key "kv" ["k", "v"] (fn (r : kv) => r) _ordHash
  val kvSpec : kv V9Rel.spec = V9Rel.makeSpec {
    name = SOME "kv", policy = V9Rel.EagerHash,
    keys = [V9Rel.anyKey kvKey],
    rowEqual = SOME (fn (x, y) => #k x = #k y andalso #v x = #v y),
    columns = [V9Rel.Col.int ("k", #k), V9Rel.Col.int ("v", #v)],
    fds = []
  }

  val kvPrimaryK = V9Rel.key "k" ["k"] (fn (r : kv) => #k r) _ordHash
  val kvOltpHashSpec : kv V9Rel.spec = V9Rel.makeSpec {
    name = SOME "kv_oltp_h", policy = V9Rel.EagerHash,
    keys = [V9Rel.anyKey kvPrimaryK],
    rowEqual = SOME (fn (x, y) => #k x = #k y andalso #v x = #v y),
    columns = [V9Rel.Col.int ("k", #k), V9Rel.Col.int ("v", #v)],
    fds = []
  }
  val kvOltpAvlSpec : kv V9Rel.spec = V9Rel.makeSpec {
    name = SOME "kv_oltp_a", policy = V9Rel.EagerAvl,
    keys = [V9Rel.anyKey kvPrimaryK],
    rowEqual = SOME (fn (x, y) => #k x = #k y andalso #v x = #v y),
    columns = [V9Rel.Col.int ("k", #k), V9Rel.Col.int ("v", #v)],
    fds = []
  }

  val ksKey = V9Rel.key "k" ["k"] (fn (r : ks) => #k r) _ordHash
  val ksSpec : ks V9Rel.spec = V9Rel.makeSpec {
    name = SOME "ks", policy = V9Rel.EagerHash,
    keys = [V9Rel.anyKey ksKey],
    rowEqual = SOME (fn (x, y) => #k x = #k y andalso #s x = #s y),
    columns = [V9Rel.Col.int ("k", #k), V9Rel.Col.string ("s", #s)],
    fds = [(["k"], ["s"])]
  }

  val kvsKey = V9Rel.key "kvs" ["k", "v", "s"] (fn (r : kvs) => r) _ordHash
  val kvsSpec : kvs V9Rel.spec = V9Rel.makeSpec {
    name = SOME "kvs", policy = V9Rel.EagerHash,
    keys = [V9Rel.anyKey kvsKey],
    rowEqual = SOME (fn (x, y) => #k x = #k y andalso #v x = #v y andalso #s x = #s y),
    columns = [V9Rel.Col.int ("k", #k), V9Rel.Col.int ("v", #v), V9Rel.Col.string ("s", #s)],
    fds = []
  }

  val abcKey = V9Rel.key "abc" ["a", "b", "c"] (fn (r : abc) => r) _ordHash
  val abcSpec : abc V9Rel.spec = V9Rel.makeSpec {
    name = SOME "abc", policy = V9Rel.EagerAvl,
    keys = [V9Rel.anyKey abcKey], rowEqual = NONE,
    columns = [V9Rel.Col.int ("a", #a), V9Rel.Col.int ("b", #b), V9Rel.Col.int ("c", #c)],
    fds = []
  }

  val abKey = V9Rel.key "ab" ["a", "b"] (fn (r : ab) => r) _ordHash
  val abSpec : ab V9Rel.spec = V9Rel.makeSpec {
    name = SOME "ab", policy = V9Rel.EagerAvl,
    keys = [V9Rel.anyKey abKey], rowEqual = NONE,
    columns = [V9Rel.Col.int ("a", #a), V9Rel.Col.int ("b", #b)],
    fds = []
  }

  val aKey = V9Rel.key "a" ["a"] (fn (r : a_row) => #a r) _ordHash
  val aSpec : a_row V9Rel.spec = V9Rel.makeSpec {
    name = SOME "a", policy = V9Rel.EagerAvl,
    keys = [V9Rel.anyKey aKey], rowEqual = NONE,
    columns = [V9Rel.Col.int ("a", #a)],
    fds = []
  }

  val bKey = V9Rel.key "b" ["b"] (fn (r : b_row) => #b r) _ordHash
  val bSpec : b_row V9Rel.spec = V9Rel.makeSpec {
    name = SOME "b", policy = V9Rel.EagerAvl,
    keys = [V9Rel.anyKey bKey], rowEqual = NONE,
    columns = [V9Rel.Col.int ("b", #b)],
    fds = []
  }

  val edgeKey = V9Rel.key "e" ["src", "dst"] (fn (r : edge) => (#src r, #dst r)) _ordHash
  val edgeSpec : edge V9Rel.spec = V9Rel.makeSpec {
    name = SOME "edges", policy = V9Rel.EagerHash,
    keys = [V9Rel.anyKey edgeKey], rowEqual = NONE,
    columns = [V9Rel.Col.int ("src", #src), V9Rel.Col.int ("dst", #dst)],
    fds = []
  }

  val triKey = V9Rel.key "tri" ["x", "y", "z"] (fn (r : tri) => (#x r, #y r, #z r)) _ordHash
  val triSpec : tri V9Rel.spec = V9Rel.makeSpec {
    name = SOME "tris", policy = V9Rel.EagerHash,
    keys = [V9Rel.anyKey triKey], rowEqual = NONE,
    columns = [V9Rel.Col.int ("x", #x), V9Rel.Col.int ("y", #y), V9Rel.Col.int ("z", #z)],
    fds = []
  }

  fun v9FromPairs (xs : (int * int) list) : kv V9Rel.rel =
    V9Rel.fromList kvSpec (List.map (fn (k, v) => {k = k, v = v}) xs)

  fun v9Eq (r1, r2) : bool =
    V9Rel.isEmpty (V9Rel.difference (r1, r2)) andalso
    V9Rel.isEmpty (V9Rel.difference (r2, r1))

  fun sortPairs (xs : (int * int) list) : (int * int) list =
    let
      fun cmp ((a1, b1), (a2, b2)) =
        case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | ord => ord
      val sorted = ListSort.sort cmp xs
      fun dedup ([], acc) = List.rev acc
        | dedup (x :: rest, acc) =
            case acc of y :: _ => if x = y then dedup (rest, acc) else dedup (rest, x :: acc)
            | [] => dedup (rest, [x])
    in
      dedup (sorted, [])
    end

  fun dedupByKey (xs : (int * int) list) : (int * int) list =
    List.rev (List.foldl (fn ((k, v), acc) =>
      if List.exists (fn (k', _) => k' = k) acc then acc else (k, v) :: acc) [] xs)

  fun refTriangles (rawEdges : (int * int) list) : (int * int * int) list =
    let
      val edges = sortPairs rawEdges
      fun has (u, v) = List.exists (fn (a, b) => a = u andalso b = v) edges
      val verts =
        ListSort.sort Int.compare
          (List.foldl (fn ((u, v), acc) =>
            let
              val a1 = if List.exists (fn x => x = u) acc then acc else u :: acc
            in
              if List.exists (fn x => x = v) a1 then a1 else v :: a1
            end) [] edges)
      val out = ref []
    in
      List.app (fn a =>
        List.app (fn b =>
          if has (a, b) then
            List.app (fn c =>
              if has (b, c) andalso has (c, a) then out := (a, b, c) :: !out
              else ()) verts
          else ()) verts) verts;
      List.rev (!out)
    end

  fun sortTris (ts : (int * int * int) list) : (int * int * int) list =
    let
      fun cmp ((x1, y1, z1), (x2, y2, z2)) =
        case Int.compare (x1, x2) of
          EQUAL => (case Int.compare (y1, y2) of EQUAL => Int.compare (z1, z2) | o2 => o2)
        | o1 => o1
    in
      ListSort.sort cmp ts
    end

  val v9Laws =
    Test.describe "V9HybridRecords" [
      Test.property "V9Rel bulk fromList/fromVector == V7Rel semantics + union, diff, intersect, join, project, divide" (fn () =>
        Prop.forAll (Arb.pair (kv3ListArb, Arb.pair (abcListArb, divArb))) (fn ((xs, ys, zs), (triples, (abList, bList))) =>
          let
            val r = v9FromPairs xs
            val rVec = V9Rel.fromVector kvSpec (Vector.fromList (List.map (fn (k, v) => {k = k, v = v}) xs))
            val s = v9FromPairs ys
            val t = v9FromPairs zs
            val emp = V9Rel.empty kvSpec

            (* Direct V7Rel equivalence on bulk ingest & union *)
            val r7 = V7Rel.fromList v7KvSpec (List.map (fn (k, v) => {k = k, v = v}) xs)
            val s7 = V7Rel.fromList v7KvSpec (List.map (fn (k, v) => {k = k, v = v}) ys)
            val u9Pairs = sortPairs (List.map (fn row => (#k row, #v row)) (V9Rel.toList (V9Rel.union (r, s))))
            val u7Pairs = sortPairs (List.map (fn row => (#k row, #v row)) (V7Rel.toList (V7Rel.union (r7, s7))))
            val v7Parity =
              v9Eq (r, rVec) andalso
              sortPairs (List.map (fn row => (#k row, #v row)) (V9Rel.toList r)) =
              sortPairs (List.map (fn row => (#k row, #v row)) (V7Rel.toList r7)) andalso
              u9Pairs = u7Pairs

            val uLaws =
              v9Eq (V9Rel.union (r, s), V9Rel.union (s, r)) andalso
              v9Eq (V9Rel.union (V9Rel.union (r, s), t), V9Rel.union (r, V9Rel.union (s, t))) andalso
              v9Eq (V9Rel.union (r, r), r) andalso
              v9Eq (V9Rel.union (r, emp), r)

            val diffRS = V9Rel.difference (r, s)
            val interRS = V9Rel.intersect (r, s)
            val diLaws =
              v9Eq (V9Rel.difference (r, r), emp) andalso
              v9Eq (V9Rel.difference (r, emp), r) andalso
              v9Eq (V9Rel.intersect (r, r), r) andalso
              v9Eq (interRS, V9Rel.intersect (s, r)) andalso
              v9Eq (V9Rel.union (diffRS, interRS), r) andalso
              V9Rel.isEmpty (V9Rel.intersect (diffRS, s))

            fun p row = #k row mod 2 = 0
            fun q row = #v row >= 0
            val selComm = v9Eq (V9Rel.select p (V9Rel.select q r), V9Rel.select q (V9Rel.select p r))
            val selConj = v9Eq (V9Rel.select (fn row => p row andalso q row) r, V9Rel.select p (V9Rel.select q r))

            val sJoinRows =
              List.map (fn (k, v) => {k = k, s = Int.toString (Int.abs v mod 3)}) (dedupByKey ys)
            val sJoin = V9Rel.fromList ksSpec sJoinRows
            val joinSpec = {
              leftKey = #k, rightKey = #k, dict = _ordHash,
              eqPairs = [("k", "k")], spec = kvsSpec,
              merge = fn (r1, r2) => r1 ++ (r2 \ {k})
            }
            val pushL = V9Rel.select (fn r => #v r >= 0) (V9Rel.equijoinOn joinSpec (r, sJoin))
            val pushR = V9Rel.equijoinOn joinSpec (V9Rel.select q r, sJoin)
            val pushOk = v9Eq (pushL, pushR)

            val abcRel = V9Rel.fromList abcSpec (List.map (fn (a, b, c) => {a = a, b = b, c = c}) triples)
            val abProj = V9Rel.project {keep = ["a", "b"], spec = SOME abSpec, proj = fn r => r \ {c}} abcRel
            val p1 = V9Rel.project {keep = ["a"], spec = SOME aSpec, proj = fn r => r \ {b}} abProj
            val p2 = V9Rel.project {keep = ["a"], spec = SOME aSpec, proj = fn r => {a = #a r}} abcRel
            val projOk = v9Eq (p1, p2)

            val rDiv = V9Rel.fromList abSpec (List.map (fn (a, b) => {a = a, b = b}) abList)
            val sDiv = V9Rel.fromList bSpec (List.map (fn b => {b = b}) bList)
            val qDiv = V9Rel.divide {
              groupKey = #a, groupDict = _ordHash,
              matchKey = #b, divKey = #b, matchDict = _ordHash,
              spec = aSpec, mkRow = fn r => {a = #a r}
            } (rDiv, sDiv)
            val prod = V9Rel.product abSpec (fn (qa, sb) => qa ++ sb) (qDiv, sDiv)
            val divOk = V9Rel.isEmpty (V9Rel.difference (prod, rDiv))
          in
            Prop.holds (v7Parity andalso uLaws andalso diLaws andalso selComm andalso selConj andalso pushOk andalso projOk andalso divOk)
          end)),

      Test.property "V9Rel OLTP ops (insert, upsert, deleteByKey, lookup, rangeLookup, snapshots) on EagerHash & EagerAvl" (fn () =>
        Prop.forAll (Arb.pair (kvListArb, kvPairArb)) (fn (xs, (upK, upV)) =>
          let
            val uniq = sortPairs (dedupByKey xs)
            val rows = List.map (fn (k, v) => {k = k, v = v}) uniq
            fun checkOltp (sp : kv V9Rel.spec) : bool =
              let
                val r0 = V9Rel.fromList sp rows
                val sz0 = V9Rel.size r0
                val freshK = ~999
                val rIns = V9Rel.insert {k = freshK, v = 42} r0
                val rUp = V9Rel.upsert {k = upK, v = upV} rIns
                val delK = case uniq of (k0, _) :: _ => k0 | [] => upK + 1
                val rDel = V9Rel.deleteByKey kvPrimaryK delK rUp
                val expectedPairs =
                  let
                    val base = (freshK, 42) :: List.filter (fn (k, _) => k <> upK andalso k <> freshK) uniq
                    val withUp = sortPairs ((upK, upV) :: base)
                  in
                    List.filter (fn (k, _) => k <> delK) withUp
                  end
                val gotPairs = sortPairs (List.map (fn row => (#k row, #v row)) (V9Rel.toList rDel))
                val rng = V9Rel.rangeLookup kvPrimaryK (SOME 0) (SOME 3) rDel
                val rngPairs = sortPairs (List.map (fn row => (#k row, #v row)) rng)
                val expectedRng = List.filter (fn (k, _) => k >= 0 andalso k <= 3) expectedPairs
                val hitUp = V9Rel.lookup kvPrimaryK upK rDel
                val hitOk =
                  if upK = delK then List.null hitUp
                  else (case hitUp of [row] => #v row = upV | _ => false)
              in
                V9Rel.size r0 = sz0 andalso
                V9Rel.size r0 = List.length uniq andalso
                gotPairs = expectedPairs andalso
                rngPairs = expectedRng andalso
                hitOk
              end
          in
            Prop.holds (checkOltp kvOltpHashSpec andalso checkOltp kvOltpAvlSpec)
          end)),

      Test.property "V9Wcoj.triangles == binary equijoin == reference, plus reach transitive closure" (fn () =>
        Prop.forAll graphEdgesArb (fn rawEdges =>
          let
            val edges = sortPairs rawEdges
            val edgesRel = V9Rel.fromList edgeSpec (List.map (fn (u, v) => {src = u, dst = v}) edges)
            val wTris = V9Wcoj.triangles {
              src = #src, dst = #dst, dict = _ordHash, spec = triSpec,
              build = fn (x, y, z) => {x = x, y = y, z = z}
            } edgesRel
            val twoPaths = V9Rel.equijoinOn {
              leftKey = #dst, rightKey = #src, dict = _ordHash,
              eqPairs = [("dst", "src")], spec = triSpec,
              merge = fn (e1, e2) => {x = #src e1, y = #dst e1, z = #dst e2}
            } (edgesRel, edgesRel)
            val bTris = V9Rel.semijoin (fn r => (#z r, #x r)) (fn e => (#src e, #dst e)) _ordHash (twoPaths, edgesRel)
            val wList = sortTris (List.map (fn r => (#x r, #y r, #z r)) (V9Rel.toList wTris))
            val bList = sortTris (List.map (fn r => (#x r, #y r, #z r)) (V9Rel.toList bTris))
            val refT = sortTris (refTriangles rawEdges)

            val tInt : int V9Wcoj.var_ty = V9Wcoj.mkVarTy _ordHash
            val tXY = V9Wcoj.adaptRel2 (tInt, tInt) ("x", "y") (fn r => (#src r, #dst r)) edgesRel
            val tYZ = V9Wcoj.adaptRel2 (tInt, tInt) ("y", "z") (fn r => (#src r, #dst r)) edgesRel
            val tZX = V9Wcoj.adaptRel2 (tInt, tInt) ("z", "x") (fn r => (#src r, #dst r)) edgesRel
            val gTris = sortTris (V9Wcoj.unadapt3 (tInt, tInt, tInt) (V9Wcoj.wcoj {
              vars = ["x", "y", "z"],
              atoms = [
                V9Wcoj.atom (tXY, ["x", "y"]),
                V9Wcoj.atom (tYZ, ["y", "z"]),
                V9Wcoj.atom (tZX, ["z", "x"])
              ]
            }))

            val reachOut = sortPairs (V9Wcoj.reach _ordHash edges)
            fun refReach eList =
              let
                fun step cur =
                  let
                    val added = List.foldl (fn ((a, b), acc) =>
                      List.foldl (fn ((c, d), a2) =>
                        if b = c then (a, d) :: a2 else a2) acc cur) [] eList
                    val nxt = sortPairs (cur @ added)
                  in
                    if List.length nxt = List.length cur then cur else step nxt
                  end
              in
                step (sortPairs eList)
              end
          in
            Prop.holds (
              wList = refT andalso
              bList = refT andalso
              gTris = refT andalso
              reachOut = refReach edges)
          end)),

      Test.property "V9Ivm DBSP stepJoin & groupCountSumRealDelta equal full recompute" (fn () =>
        Prop.forAll zDeltaArb (fn ((rList, dRList), (sList, dSList)) =>
          let
            fun zEq (z1, z2) =
              let
                val w1 = V9Ivm.toWeightedList z1
                val w2 = V9Ivm.toWeightedList z2
              in
                List.length w1 = List.length w2 andalso
                List.all (fn (x, w) => V9Ivm.weight z2 x = w) w1
              end
            val r = V9Ivm.fromWeightedList _ordHash rList
            val dR = V9Ivm.fromWeightedList _ordHash dRList
            val s = V9Ivm.fromWeightedList _ordHash sList
            val dS = V9Ivm.fromWeightedList _ordHash dSList
            val rNext = V9Ivm.add (r, dR)
            val sNext = V9Ivm.add (s, dS)

            val jSpec = {
              leftKey = #1, rightKey = #1, keyDict = _ordHash,
              combine = fn ((k, v1), (_, v2)) => (k, (v1, v2)),
              outDict = _ordHash
            }
            val (jst0, jOut0) = V9Ivm.initJoin jSpec (r, s)
            val (_, jStepD) = V9Ivm.stepJoin (jst0, dR, dS)
            val (_, jBatch1) = V9Ivm.initJoin jSpec (rNext, sNext)
            val joinOk = zEq (V9Ivm.add (jOut0, jStepD), jBatch1)

            val gSpec = {
              key = #1, keyDict = _ordHash,
              value = fn (_, v) => Real.fromInt v,
              combine = fn (k, cnt, tot) => (k, (cnt, Real.round tot)),
              outDict = _ordHash
            }
            val (gst0, gOut0) = V9Ivm.initGroupCountSumReal gSpec r
            val (_, gStepD) = V9Ivm.groupCountSumRealDelta (gst0, dR)
            val (_, gBatch1) = V9Ivm.initGroupCountSumReal gSpec rNext
            val grpOk = zEq (V9Ivm.add (gOut0, gStepD), gBatch1)
          in
            Prop.holds (joinOk andalso grpOk)
          end)),

      Test.property "V9Plan collect == collectUnoptimized & scanSqlite pushdown == in-memory" (fn () =>
        Prop.forAll kvListArb (fn xs =>
          let
            val uniq = sortPairs xs
            val colK = V9Plan.fromScalars ("k", V9Expr.TInt, List.map (fn (k, _) => V9Expr.SInt k) uniq)
            val colV = V9Plan.fromScalars ("v", V9Expr.TInt, List.map (fn (_, v) => V9Expr.SInt v) uniq)
            val basePlan = V9Plan.scanColumns {id = "kv_mem", cols = [colK, colV], onReadCol = NONE}
            fun buildPlan p =
              V9Plan.selectCols ["k", "w"]
                (V9Plan.withColumn ("w", V9Expr.E.add (V9Expr.E.col "k", V9Expr.E.col "v"))
                  (V9Plan.filter (V9Expr.E.le (V9Expr.E.col "v", V9Expr.E.int 3))
                    (V9Plan.filter (V9Expr.E.gt (V9Expr.E.col "k", V9Expr.E.int 0)) p)))
            val pBuilt = buildPlan basePlan
            fun kwOfDf df =
              sortPairs (V9Plan.dfToList (fn rv => (V9Plan.rowInt (rv, "k"), V9Plan.rowInt (rv, "w"))) df)
            val optRes = kwOfDf (V9Plan.collect pBuilt)
            val unoptRes = kwOfDf (V9Plan.collectUnoptimized pBuilt)

            val relForSql = v9FromPairs uniq
            val sqlRes = Sqlite.withMemory (fn db =>
              let
                val () = V9Rel.toSqliteAuto db {table = "kv_tbl", dropIfExists = true} relForSql
                val sp = buildPlan (V9Plan.scanSqlite {
                  db = db, table = "kv_tbl",
                  schema = [("k", V9Expr.TInt), ("v", V9Expr.TInt)],
                  tracker = NONE
                })
              in
                kwOfDf (V9Plan.collect sp)
              end)
          in
            Prop.holds (optRes = unoptRes andalso sqlRes = unoptRes)
          end))
    ]

  val allTests =
    Test.describe "M12CQcLawsV9" [
      v9Laws
    ]
end

val () = Suite.main QcLawsV9.allTests
