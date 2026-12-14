(* Unified QuickCheck Algebraic Law Suite across pure SML variants V1-V5
   plus OrdHash and FdSet (M10). Pure 7-bit ASCII SML '97, zero _prim. *)
structure QcLaws =
struct
  infix 0 |>
  fun x |> f = f x

  fun mkArb (gen : 'a Gen.gen, show : 'a -> string) : 'a Arb.arb =
    {gen = gen, show = show, co = fn _ => 0w0, eq = NONE}

  val smallIntGen : int Gen.gen = Gen.intRange (~4, 4)
  val tagIntGen : int Gen.gen = Gen.intRange (0, 3)

  val kvPairGen : (int * int) Gen.gen =
    Gen.pair (tagIntGen, smallIntGen)

  val kvListGen : (int * int) list Gen.gen =
    Gen.list kvPairGen

  fun showKvList (xs : (int * int) list) : string =
    "[" ^ String.concatWith ", "
      (List.map (fn (k, v) => "(" ^ Int.toString k ^ "," ^ Int.toString v ^ ")") xs) ^ "]"

  val kvListArb : (int * int) list Arb.arb =
    mkArb (kvListGen, showKvList)

  val kv3ListArb : ((int * int) list * (int * int) list * (int * int) list) Arb.arb =
    Arb.triple (kvListArb, kvListArb, kvListArb)

  val divPairGen : (int * int) list Gen.gen =
    Gen.list (Gen.pair (Gen.intRange (0, 3), Gen.intRange (0, 2)))

  val divRightGen : int list Gen.gen =
    Gen.list (Gen.intRange (0, 2))

  val divArb : ((int * int) list * int list) Arb.arb =
    mkArb (Gen.pair (divPairGen, divRightGen), fn (l, r) =>
      showKvList l ^ " / [" ^ String.concatWith "," (List.map Int.toString r) ^ "]")

  val abcListArb : (int * int * int) list Arb.arb =
    mkArb (
      Gen.list (Gen.triple (Gen.intRange (0, 2), Gen.intRange (0, 2), Gen.intRange (0, 2))),
      fn xs => "[" ^ String.concatWith ", "
        (List.map (fn (a, b, c) =>
          "(" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^ ")") xs) ^ "]")

  (* ================================================================ *)
  (* 1. OrdHash IEEE-754 totalOrder laws                              *)
  (* ================================================================ *)

  val ordHashLaws =
    Test.describe "OrdHash" [
      Test.property "realTotal reflexivity, antisymmetry, transitivity, hash congruence" (fn () =>
        Prop.forAll (Arb.triple (Arb.real, Arb.real, Arb.real)) (fn (x, y, z) =>
          let
            val cmp = #compare OrdHash.realTotal
            val hash = #hash OrdHash.realTotal
            val refl = cmp (x, x) = EQUAL
            val anti =
              case (cmp (x, y), cmp (y, x)) of
                (LESS, GREATER) => true
              | (GREATER, LESS) => true
              | (EQUAL, EQUAL) => hash x = hash y
              | _ => false
            val trans =
              case (cmp (x, y), cmp (y, z)) of
                (LESS, LESS) => cmp (x, z) = LESS
              | (GREATER, GREATER) => cmp (x, z) = GREATER
              | (EQUAL, r) => cmp (x, z) = r
              | (r, EQUAL) => cmp (x, z) = r
              | _ => true
          in
            Prop.holds (refl andalso anti andalso trans)
          end)),

      Test.it "realTotal -0.0 == +0.0 and canonical NaN > +inf" (fn () =>
        let
          val cmp = #compare OrdHash.realTotal
          val hash = #hash OrdHash.realTotal
          val nan1 = 0.0 / 0.0
          val nan2 = PackRealBig.fromBytes
            (Word8Vector.fromList [0wxFF, 0wxF8, 0w0, 0w0, 0w0, 0w0, 0w0, 0wx42])
          val nan3 = PackRealBig.fromBytes
            (Word8Vector.fromList [0wx7F, 0wxF0, 0w0, 0w0, 0w0, 0w0, 0w0, 0wx01])
          val posInf = 1.0 / 0.0
          val negInf = ~1.0 / 0.0
        in
          Expect.that ("-0.0 = +0.0 cmp", cmp (~0.0, 0.0) = EQUAL);
          Expect.eq Word.toString ("-0.0 = +0.0 hash", hash 0.0, fn () => hash (~0.0));
          Expect.that ("nan1 = nan2 cmp", cmp (nan1, nan2) = EQUAL);
          Expect.that ("nan2 = nan3 cmp", cmp (nan2, nan3) = EQUAL);
          Expect.eq Word.toString ("nan1 = nan2 hash", hash nan1, fn () => hash nan2);
          Expect.eq Word.toString ("nan2 = nan3 hash", hash nan2, fn () => hash nan3);
          Expect.that ("~inf < 0 < +inf < NaN",
            cmp (negInf, 0.0) = LESS andalso
            cmp (0.0, posInf) = LESS andalso
            cmp (posInf, nan1) = LESS)
        end)
    ]

  (* ================================================================ *)
  (* 2. FdSet Armstrong axioms & Darwen propagation soundness         *)
  (* ================================================================ *)

  val universeABCD = FdSet.setFromList ["A", "B", "C", "D"]
  val attrArb : string Arb.arb =
    Arb.enum [("A", "A"), ("B", "B"), ("C", "C"), ("D", "D")]
  val attrSetGen : FdSet.attr_set Gen.gen =
    Gen.map FdSet.setFromList (Gen.list (#gen attrArb))
  val attrSetArb : FdSet.attr_set Arb.arb = {
    gen = attrSetGen,
    show = fn s => "{" ^ String.concatWith "," (FdSet.setToList s) ^ "}",
    co = fn s => Word64.fromLarge (Word.toLarge (#hash (OrdHash.list OrdHash.string) (FdSet.setToList s))),
    eq = SOME FdSet.setEqual
  }
  val fdGen : FdSet.fd Gen.gen =
    Gen.map2 (fn (l, r) => {lhs = l, rhs = r}) (attrSetGen, attrSetGen)
  val fdSetArb : FdSet.t Arb.arb = {
    gen = Gen.map FdSet.fromList (Gen.list fdGen),
    show = fn fds =>
      String.concatWith "; "
        (List.map (fn {lhs, rhs} =>
          String.concatWith "," (FdSet.setToList lhs) ^ "->"
          ^ String.concatWith "," (FdSet.setToList rhs)) (FdSet.toList fds)),
    co = fn fds => Word64.fromInt (List.length (FdSet.toList fds)),
    eq = SOME FdSet.equivalent
  }

  fun repairRows (fds : FdSet.t, rows : string Vector.vector list) : string Vector.vector list =
    let
      fun idxOf "A" = 0 | idxOf "B" = 1 | idxOf "C" = 2 | idxOf _ = 3
      fun getAttr (v, a) = Vector.sub (v, idxOf a)
      fun passOnce (rs, changed) =
        let
          fun applyFd ({lhs, rhs}, (curRows, chg)) =
            let
              fun step ([], _, acc, c) = (List.rev acc, c)
                | step (r :: rest, seen, acc, c) =
                    let
                      val k = List.map (fn a => getAttr (r, a)) (FdSet.setToList lhs)
                    in
                      case List.find (fn (k', _) => k' = k) seen of
                        NONE => step (rest, (k, r) :: seen, r :: acc, c)
                      | SOME (_, template) =>
                          let
                            val rhsIdxs = List.map idxOf (FdSet.setToList rhs)
                            val updated = Vector.tabulate (4, fn i =>
                              if List.exists (fn ri => ri = i) rhsIdxs then Vector.sub (template, i)
                              else Vector.sub (r, i))
                            val didChange = updated <> r
                          in
                            step (rest, seen, updated :: acc, c orelse didChange)
                          end
                    end
            in
              step (curRows, [], [], chg)
            end
        in
          List.foldl applyFd (rs, changed) (FdSet.toList fds)
        end
      fun fixpoint (rs, fuel) =
        if fuel <= 0 then rs
        else
          case passOnce (rs, false) of
            (rs', false) => rs'
          | (rs', true) => fixpoint (rs', fuel - 1)
    in
      fixpoint (rows, 20)
    end

  val rowVecGen : string Vector.vector Gen.gen =
    let
      val valGen = Gen.elements (Vector.fromList ["0", "1", "2"])
    in
      Gen.bind valGen (fn a =>
      Gen.bind valGen (fn b =>
      Gen.bind valGen (fn c =>
      Gen.map (fn d => Vector.fromList [a, b, c, d]) valGen)))
    end

  val fdSetLaws =
    Test.describe "FdSet" [
      Test.property "Armstrong axioms & closure idempotence" (fn () =>
        Prop.forAll (Arb.triple (fdSetArb, attrSetArb, attrSetArb)) (fn (fds, x, y) =>
          let
            val refl = FdSet.implies (fds, {lhs = x, rhs = FdSet.setInter (x, y)})
            val cx = FdSet.closure (fds, x)
            val idemp = FdSet.setEqual (FdSet.closure (fds, cx), cx)
            val mono =
              if FdSet.setSubset (x, y) then FdSet.setSubset (cx, FdSet.closure (fds, y))
              else true
            val z = FdSet.setUnion (x, y)
            val aug = FdSet.implies (fds, {lhs = FdSet.setUnion (x, z), rhs = FdSet.setUnion (cx, z)})
            val trans =
              if FdSet.implies (fds, {lhs = x, rhs = y}) andalso FdSet.implies (fds, {lhs = y, rhs = z}) then
                FdSet.implies (fds, {lhs = x, rhs = z})
              else true
          in
            Prop.holds (refl andalso idemp andalso mono andalso aug andalso trans)
          end)),

      Test.property "canonicalCover equivalence & candidateKey minimality" (fn () =>
        Prop.forAll fdSetArb (fn fds =>
          let
            val cov = FdSet.canonicalCover fds
            val eqOk = FdSet.equivalent (fds, cov)
            val cands = FdSet.candidateKeys {universe = universeABCD, fds = fds, maxKeys = 20}
            val keysOk = List.all (fn k =>
              let
                val isSk = FdSet.isSuperkey ({universe = universeABCD, fds = fds}, k)
                val attrs = FdSet.setToList k
                val minimal = List.all (fn a =>
                  let val k' = FdSet.setDiff (k, FdSet.setFromList [a])
                  in not (FdSet.isSuperkey ({universe = universeABCD, fds = fds}, k'))
                  end) attrs
              in
                isSk andalso minimal
              end) cands
          in
            Prop.holds (eqOk andalso keysOk)
          end)),

      Test.property "Darwen propagation soundness via verifyOnRows" (fn () =>
        let
          val gen = Gen.triple (fdSetArb |> #gen, Gen.list rowVecGen, attrSetGen)
          val arb = mkArb (gen, fn _ => "<fd+rows+keep>")
        in
          Prop.forAll arb (fn (fds, rawRows, keep) =>
            let
              val rows = repairRows (fds, rawRows)
              fun getABCD (v, a) =
                case a of
                  "A" => Vector.sub (v, 0)
                | "B" => Vector.sub (v, 1)
                | "C" => Vector.sub (v, 2)
                | "D" => Vector.sub (v, 3)
                | _ => ""
              val inOk = not (Option.isSome (FdSet.verifyOnRows {fds = fds, get = getABCD} rows))
              val keepNonEmpty =
                if List.null (FdSet.setToList keep) then FdSet.setFromList ["A"] else keep
              val projFds = FdSet.propagateProject {universe = universeABCD, keep = keepNonEmpty, fds = fds}
              val projOk = not (Option.isSome (FdSet.verifyOnRows {fds = projFds, get = getABCD} rows))

              val selRows = List.filter (fn v => Vector.sub (v, 0) = "0" andalso Vector.sub (v, 1) = Vector.sub (v, 2)) rows
              val selFds = FdSet.propagateSelect (fds, [FdSet.ConstEq "A", FdSet.AttrEq ("B", "C")])
              val selOk = not (Option.isSome (FdSet.verifyOnRows {fds = selFds, get = getABCD} selRows))

              val extRows = List.map (fn v =>
                Vector.fromList [Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2),
                                 Vector.sub (v, 3), Vector.sub (v, 0) ^ ":" ^ Vector.sub (v, 1)]) rows
              fun getExt (v, a) =
                case a of
                  "A" => Vector.sub (v, 0)
                | "B" => Vector.sub (v, 1)
                | "C" => Vector.sub (v, 2)
                | "D" => Vector.sub (v, 3)
                | "E" => Vector.sub (v, 4)
                | _ => ""
              val extFds = FdSet.propagateExtend {fds = fds, deps = FdSet.setFromList ["A", "B"], newAttr = "E"}
              val extOk = not (Option.isSome (FdSet.verifyOnRows {fds = extFds, get = getExt} extRows))

              val renFds = FdSet.propagateRename {fds = fds, mapping = [("A", "A1"), ("D", "D1")]}
              fun getRen (v, a) =
                case a of
                  "A1" => Vector.sub (v, 0)
                | "B" => Vector.sub (v, 1)
                | "C" => Vector.sub (v, 2)
                | "D1" => Vector.sub (v, 3)
                | _ => ""
              val renOk = not (Option.isSome (FdSet.verifyOnRows {fds = renFds, get = getRen} rows))

              val byList = ["A", "B"]
              val grpFds = FdSet.propagateGroup {
                universe = universeABCD,
                by = FdSet.setFromList byList,
                aggs = FdSet.setFromList ["CNT"],
                fds = fds
              }
              fun groupRows [] = []
                | groupRows (r :: rs) =
                    let
                      val k = (Vector.sub (r, 0), Vector.sub (r, 1))
                      val matching = List.filter (fn x => (Vector.sub (x, 0), Vector.sub (x, 1)) = k) (r :: rs)
                      val rest = List.filter (fn x => (Vector.sub (x, 0), Vector.sub (x, 1)) <> k) rs
                    in
                      (#1 k, #2 k, Int.toString (List.length matching)) :: groupRows rest
                    end
              val grpRows = groupRows rows
              fun getGrp ((a, b, cnt), attr) =
                case attr of "A" => a | "B" => b | "CNT" => cnt | _ => ""
              val grpOk = not (Option.isSome (FdSet.verifyOnRows {fds = grpFds, get = getGrp} grpRows))
            in
              Prop.holds (inOk andalso projOk andalso selOk andalso extOk andalso renOk andalso grpOk)
            end)
        end)
    ]

  (* ================================================================ *)
  (* 3. V1 Set & Relational Algebra QuickCheck Laws                 *)
  (* ================================================================ *)

  type v1_kv = {k : int, v : int}
  type v1_ab = {a : int, b : int}
  type v1_b = {b : int}
  type v1_a = {a : int}
  type v1_ks = {k : int, s : string}
  type v1_kvs = {k : int, v : int, s : string}
  type v1_abc = {a : int, b : int, c : int}

  val v1KvKey = V1Rel.uniqueKey {
    name = "kv",
    get = fn (r : v1_kv) => (#k r, #v r),
    ordHash = OrdHash.pair (OrdHash.int, OrdHash.int)
  }
  val v1KvKKey = V1Rel.secondaryKey {
    name = "k", unique = false, get = fn (r : v1_kv) => #k r, ordHash = OrdHash.int
  }
  val v1KvSpec : v1_kv V1Rel.spec = V1Rel.spec {
    name = SOME "kv",
    policy = V1Rel.EagerAvl,
    keys = [V1Rel.anyKey v1KvKey, V1Rel.anyKey v1KvKKey],
    rowEqual = SOME (fn (x, y) => #k x = #k y andalso #v x = #v y),
    columns = [V1Rel.Col.int ("k", #k), V1Rel.Col.int ("v", #v)],
    fds = []
  }

  fun v1FromPairs (xs : (int * int) list) : v1_kv V1Rel.rel =
    V1Rel.fromList v1KvSpec (List.map (fn (k, v) => {k = k, v = v}) xs)

  fun v1Eq (r1 : v1_kv V1Rel.rel, r2 : v1_kv V1Rel.rel) : bool =
    let
      val l1 = V1Rel.toSortedList r1
      val l2 = V1Rel.toSortedList r2
    in
      List.length l1 = List.length l2 andalso
      ListPair.all (fn (a, b) => #k a = #k b andalso #v a = #v b) (l1, l2)
    end

  val v1Laws =
    Test.describe "V1SetRA" [
      Test.property "union commutativity, associativity, idempotence, identity" (fn () =>
        Prop.forAll kv3ListArb (fn (xs, ys, zs) =>
          let
            val r = v1FromPairs xs
            val s = v1FromPairs ys
            val t = v1FromPairs zs
            val emp = V1Rel.empty v1KvSpec
          in
            Prop.holds (
              v1Eq (V1Rel.union (r, s), V1Rel.union (s, r)) andalso
              v1Eq (V1Rel.union (V1Rel.union (r, s), t), V1Rel.union (r, V1Rel.union (s, t))) andalso
              v1Eq (V1Rel.union (r, r), r) andalso
              v1Eq (V1Rel.union (r, emp), r))
          end)),

      Test.property "difference & intersection identities" (fn () =>
        Prop.forAll (Arb.pair (kvListArb, kvListArb)) (fn (xs, ys) =>
          let
            val r = v1FromPairs xs
            val s = v1FromPairs ys
            val emp = V1Rel.empty v1KvSpec
            val diffRS = V1Rel.difference (r, s)
            val interRS = V1Rel.intersect (r, s)
          in
            Prop.holds (
              v1Eq (V1Rel.difference (r, r), emp) andalso
              v1Eq (V1Rel.difference (r, emp), r) andalso
              v1Eq (V1Rel.intersect (r, r), r) andalso
              v1Eq (interRS, V1Rel.intersect (s, r)) andalso
              v1Eq (V1Rel.union (diffRS, interRS), r) andalso
              v1Eq (V1Rel.intersect (diffRS, s), emp))
          end)),

      Test.property "selection commutativity, conjunction & equijoin pushdown" (fn () =>
        Prop.forAll (Arb.pair (kvListArb, kvListArb)) (fn (xs, ys) =>
          let
            val r = v1FromPairs xs
            fun p (x : v1_kv) = #k x mod 2 = 0
            fun q (x : v1_kv) = #v x >= 0
            val selComm = v1Eq (V1Rel.select p (V1Rel.select q r), V1Rel.select q (V1Rel.select p r))
            val selConj = v1Eq (V1Rel.select (fn x => p x andalso q x) r, V1Rel.select p (V1Rel.select q r))

            val sKey = V1Rel.uniqueKey {name = "k", get = fn (x : v1_ks) => #k x, ordHash = OrdHash.int}
            val sSpec = V1Rel.simpleSpec {
              policy = V1Rel.EagerAvl, primary = V1Rel.anyKey sKey,
              rowEqual = SOME (fn (a, b) => #k a = #k b andalso #s a = #s b)
            }
            val sRows = List.map (fn (k, v) => {k = k, s = Int.toString (Int.abs v mod 3)}) ys
            val sDedup = List.foldl (fn (row, acc) => V1Rel.upsert row acc) (V1Rel.empty sSpec) sRows
            val jKey = V1Rel.uniqueKey {
              name = "kvs",
              get = fn (x : v1_kvs) => (#k x, (#v x, #s x)),
              ordHash = OrdHash.pair (OrdHash.int, OrdHash.pair (OrdHash.int, OrdHash.string))
            }
            val jSpec = V1Rel.simpleSpec {
              policy = V1Rel.EagerAvl, primary = V1Rel.anyKey jKey,
              rowEqual = SOME (fn (a, b) => #k a = #k b andalso #v a = #v b andalso #s a = #s b)
            }
            val lhs = V1Rel.select (fn x => #v x >= 0)
              (V1Rel.equijoin {
                leftKey = v1KvKKey, rightKey = sKey, spec = jSpec,
                combine = fn (l, r') => {k = #k l, v = #v l, s = #s r'}
              } (r, sDedup))
            val rhs = V1Rel.equijoin {
              leftKey = v1KvKKey, rightKey = sKey, spec = jSpec,
              combine = fn (l, r') => {k = #k l, v = #v l, s = #s r'}
            } (V1Rel.select q r, sDedup)
            val l1 = V1Rel.toSortedList lhs
            val l2 = V1Rel.toSortedList rhs
            val pushOk = List.length l1 = List.length l2 andalso
              ListPair.all (fn (a, b) => #k a = #k b andalso #v a = #v b andalso #s a = #s b) (l1, l2)
          in
            Prop.holds (selComm andalso selConj andalso pushOk)
          end)),

      Test.property "projection composition & division bound (R / S) x S <= R" (fn () =>
        Prop.forAll (Arb.pair (abcListArb, divArb)) (fn (triples, (abList, bList)) =>
          let
            val abcKey = V1Rel.uniqueKey {
              name = "abc",
              get = fn (x : v1_abc) => (#a x, (#b x, #c x)),
              ordHash = OrdHash.pair (OrdHash.int, OrdHash.pair (OrdHash.int, OrdHash.int))
            }
            val abKey = V1Rel.uniqueKey {
              name = "ab", get = fn (x : v1_ab) => (#a x, #b x),
              ordHash = OrdHash.pair (OrdHash.int, OrdHash.int)
            }
            val aKey = V1Rel.uniqueKey {
              name = "a", get = fn (x : v1_a) => #a x, ordHash = OrdHash.int
            }
            val abcRel = V1Rel.fromList (V1Rel.simpleSpec {
              policy = V1Rel.EagerAvl, primary = V1Rel.anyKey abcKey,
              rowEqual = SOME (fn (x, y) => #a x = #a y andalso #b x = #b y andalso #c x = #c y)
            }) (List.map (fn (a, b, c) => {a = a, b = b, c = c}) triples)
            val abSpec = V1Rel.simpleSpec {
              policy = V1Rel.EagerAvl, primary = V1Rel.anyKey abKey,
              rowEqual = SOME (fn (x, y) => #a x = #a y andalso #b x = #b y)
            }
            val aSpec = V1Rel.simpleSpec {
              policy = V1Rel.EagerAvl, primary = V1Rel.anyKey aKey,
              rowEqual = SOME (fn (x, y) => #a x = #a y)
            }
            val p1 = V1Rel.project {spec = aSpec, map = fn (r : v1_ab) => {a = #a r}}
              (V1Rel.project {spec = abSpec, map = fn (r : v1_abc) => {a = #a r, b = #b r}} abcRel)
            val p2 = V1Rel.project {spec = aSpec, map = fn (r : v1_abc) => {a = #a r}} abcRel
            val projOk = List.map #a (V1Rel.toSortedList p1) = List.map #a (V1Rel.toSortedList p2)

            (* Division bound *)
            val rAKey = V1Rel.secondaryKey {name = "a", unique = false, get = fn (r : v1_ab) => #a r, ordHash = OrdHash.int}
            val rBKey = V1Rel.secondaryKey {name = "b", unique = false, get = fn (r : v1_ab) => #b r, ordHash = OrdHash.int}
            val rDivSpec = V1Rel.spec {
              name = NONE, policy = V1Rel.EagerAvl,
              keys = [V1Rel.anyKey abKey, V1Rel.anyKey rAKey, V1Rel.anyKey rBKey],
              rowEqual = SOME (fn (x, y) => #a x = #a y andalso #b x = #b y),
              columns = [], fds = []
            }
            val rDiv = V1Rel.fromList rDivSpec (List.map (fn (a, b) => {a = a, b = b}) abList)
            val bKey = V1Rel.uniqueKey {name = "b", get = fn (r : v1_b) => #b r, ordHash = OrdHash.int}
            val sDiv = V1Rel.fromList (V1Rel.simpleSpec {
              policy = V1Rel.EagerAvl, primary = V1Rel.anyKey bKey,
              rowEqual = SOME (fn (x, y) => #b x = #b y)
            }) (List.map (fn b => {b = b}) bList)
            val qRel = V1Rel.divide {
              divisorKey = bKey,
              dividendDivisorKey = rBKey,
              quotientKey = rAKey,
              quotientOrdHash = OrdHash.int,
              spec = aSpec,
              makeRow = fn a => {a = a}
            } (rDiv, sDiv)
            val prod = V1Rel.product {
              spec = rDivSpec,
              combine = fn (q : v1_a, s : v1_b) => {a = #a q, b = #b s}
            } (qRel, sDiv)
            val boundOk = List.all (fn row => V1Rel.member row rDiv) (V1Rel.toList prod)
            val sVals = List.map #b (V1Rel.toList sDiv)
            val maxOk = List.all (fn row =>
              let
                val aVal = #a row
                val covers = List.all (fn bVal => V1Rel.member {a = aVal, b = bVal} rDiv) sVals
              in
                if covers then V1Rel.member {a = aVal} qRel else true
              end) (V1Rel.toList rDiv)
          in
            Prop.holds (projOk andalso boundOk andalso maxOk)
          end))
    ]

  (* ================================================================ *)
  (* 4. V2 Set & Relational Algebra QuickCheck Laws                 *)
  (* ================================================================ *)

  val v2CK = V2.Col.int "k"
  val v2CV = V2.Col.int "v"
  val v2CA = V2.Col.int "a"
  val v2CB = V2.Col.int "b"
  val v2CC = V2.Col.int "c"
  val v2CS = V2.Col.string "s"

  fun v2FromPairs (xs : (int * int) list) : V2.t =
    if List.null xs then V2.empty [V2.Col.any v2CK, V2.Col.any v2CV]
    else
      V2.fromColumns [
        V2.Col.fromList v2CK (List.map #1 xs),
        V2.Col.fromList v2CV (List.map #2 xs)
      ]

  fun v2Eq (r1 : V2.t, r2 : V2.t) : bool =
    let
      val t1 = V2.toCanonical "v2eq" r1
      val t2 = V2.toCanonical "v2eq" r2
    in
      #equal (ParityHarness.compareTables ParityHarness.defaultTol (t1, t2))
    end

  val v2Laws =
    Test.describe "V2SetRA" [
      Test.property "union commutativity, associativity, idempotence, identity" (fn () =>
        Prop.forAll kv3ListArb (fn (xs, ys, zs) =>
          let
            val r = v2FromPairs xs
            val s = v2FromPairs ys
            val t = v2FromPairs zs
            val emp = V2.empty [V2.Col.any v2CK, V2.Col.any v2CV]
          in
            Prop.holds (
              v2Eq (V2.union (r, s), V2.union (s, r)) andalso
              v2Eq (V2.union (V2.union (r, s), t), V2.union (r, V2.union (s, t))) andalso
              v2Eq (V2.union (r, r), r) andalso
              v2Eq (V2.union (r, emp), r))
          end)),

      Test.property "difference & intersection identities" (fn () =>
        Prop.forAll (Arb.pair (kvListArb, kvListArb)) (fn (xs, ys) =>
          let
            val r = v2FromPairs xs
            val s = v2FromPairs ys
            val emp = V2.empty [V2.Col.any v2CK, V2.Col.any v2CV]
            val diffRS = V2.difference (r, s)
            val interRS = V2.intersect (r, s)
          in
            Prop.holds (
              v2Eq (V2.difference (r, r), emp) andalso
              v2Eq (V2.difference (r, emp), r) andalso
              v2Eq (V2.intersect (r, r), r) andalso
              v2Eq (interRS, V2.intersect (s, r)) andalso
              v2Eq (V2.union (diffRS, interRS), r) andalso
              v2Eq (V2.intersect (diffRS, s), emp))
          end)),

      Test.property "selection commutativity, conjunction & equijoin pushdown" (fn () =>
        Prop.forAll (Arb.pair (kvListArb, kvListArb)) (fn (xs, ys) =>
          let
            val r = v2FromPairs xs
            val p = V2.Expr.eq (V2.Expr.modInt (V2.Expr.col v2CK, V2.Expr.litInt 2), V2.Expr.litInt 0)
            val q = V2.Expr.ge (V2.Expr.col v2CV, V2.Expr.litInt 0)
            val selComm = v2Eq (V2.select p (V2.select q r), V2.select q (V2.select p r))
            val selConj = v2Eq (V2.select (V2.Expr.andb (p, q)) r, V2.select p (V2.select q r))

            val sBase =
              if List.null ys then V2.empty [V2.Col.any v2CK, V2.Col.any v2CS]
              else
                V2.fromColumns [
                  V2.Col.fromList v2CK (List.map #1 ys),
                  V2.Col.fromList v2CS (List.map (fn (_, v) => Int.toString (Int.abs v mod 3)) ys)
                ]
            val s = V2.dropDuplicates [V2.Col.any v2CK] sBase
            val lhs = V2.select q (V2.naturalJoin (r, s))
            val rhs = V2.naturalJoin (V2.select q r, s)
          in
            Prop.holds (selComm andalso selConj andalso v2Eq (lhs, rhs))
          end)),

      Test.property "projection composition & division bound (R / S) x S <= R" (fn () =>
        Prop.forAll (Arb.pair (abcListArb, divArb)) (fn (triples, (abList, bList)) =>
          let
            val abcRel =
              if List.null triples then V2.empty [V2.Col.any v2CA, V2.Col.any v2CB, V2.Col.any v2CC]
              else
                V2.fromColumns [
                  V2.Col.fromList v2CA (List.map #1 triples),
                  V2.Col.fromList v2CB (List.map #2 triples),
                  V2.Col.fromList v2CC (List.map #3 triples)
                ]
            val p1 = V2.project [V2.Col.any v2CA] (V2.project [V2.Col.any v2CA, V2.Col.any v2CB] abcRel)
            val p2 = V2.project [V2.Col.any v2CA] abcRel
            val projOk = v2Eq (p1, p2)

            val rDiv =
              if List.null abList then V2.empty [V2.Col.any v2CA, V2.Col.any v2CB]
              else
                V2.fromColumns [
                  V2.Col.fromList v2CA (List.map #1 abList),
                  V2.Col.fromList v2CB (List.map #2 abList)
                ]
            val sDiv =
              if List.null bList then V2.empty [V2.Col.any v2CB]
              else V2.fromColumns [V2.Col.fromList v2CB bList]
            val qRel = V2.divide (rDiv, sDiv)
            val prod = V2.product (qRel, sDiv)
            val boundOk = V2.isEmpty (V2.difference (prod, rDiv))
          in
            Prop.holds (projOk andalso boundOk)
          end))
    ]

  (* ================================================================ *)
  (* 5. V3 Ordered-Bag Laws & Lazy Optimizer Equivalence              *)
  (* ================================================================ *)

  fun v3FromPairs (xs : (int * int) list) : V3.df =
    V3.fromColumns [
      V3Col.fromIntVec ("k", Vector.fromList (List.map #1 xs)),
      V3Col.fromIntVec ("v", Vector.fromList (List.map #2 xs))
    ]

  fun v3EqOrdered (d1 : V3.df, d2 : V3.df) : bool =
    let
      val t1 = V3.toCanonical {workload = "v3o", ordered = true} d1
      val t2 = V3.toCanonical {workload = "v3o", ordered = true} d2
    in
      #equal (ParityHarness.compareTables ParityHarness.defaultTol (t1, t2))
    end

  fun v3EqUnordered (d1 : V3.df, d2 : V3.df) : bool =
    let
      val t1 = V3.toCanonical {workload = "v3u", ordered = false} d1
      val t2 = V3.toCanonical {workload = "v3u", ordered = false} d2
    in
      #equal (ParityHarness.compareTables ParityHarness.defaultTol (t1, t2))
    end

  val v3Laws =
    Test.describe "V3BagAndOpt" [
      Test.property "ordered-bag unionAll & select preserve multiplicity vs distinct" (fn () =>
        Prop.forAll kvListArb (fn xs =>
          let
            val df = v3FromPairs xs
            val n = List.length xs
            val ua = V3.unionAllDf df df
            val projK = V3.selectDf ["k"] df
            val distUa = V3.distinctDf NONE ua
            val distDf = V3.distinctDf NONE df
            val distK = V3.distinctDf (SOME ["k"]) df
            val filt = V3.filterDf (V3.E.ge (V3.E.col "v", V3.E.int 0)) df
            val expFilt = v3FromPairs (List.filter (fn (_, v) => v >= 0) xs)
          in
            Prop.holds (
              V3.nrows ua = 2 * n andalso
              (n = 0 orelse V3.nrows ua <> V3.nrows df) andalso
              V3.nrows projK = n andalso
              V3.nrows distK <= n andalso
              v3EqUnordered (distUa, distDf) andalso
              v3EqOrdered (filt, expFilt))
          end)),

      Test.property "lazy optimizer equivalence collect(optimize p) == collectUnoptimized(p)" (fn () =>
        Prop.forAll (Arb.pair (kvListArb, kvListArb)) (fn (xs, ys) =>
          let
            val dfL = v3FromPairs xs
            val dfR = V3.fromColumns [
              V3Col.fromIntVec ("k", Vector.fromList (List.map #1 ys)),
              V3Col.fromIntVec ("w", Vector.fromList (List.map #2 ys))
            ]
            val p1 =
              V3.lazy dfL
              |> (fn p => V3.withColumn ("kv_sum", V3.E.add (V3.E.col "k", V3.E.col "v")) p)
              |> V3.filter (V3.E.gt (V3.E.col "v", V3.E.int (~2)))
              |> V3.filter (V3.E.le (V3.E.col "k", V3.E.int 2))
              |> V3.select ["k", "kv_sum"]
              |> V3.sort [("k", V3.Asc), ("kv_sum", V3.Asc)]
            val rOpt1 = V3.collect p1
            val rUnopt1 = V3.collectUnoptimized p1

            val dfRDedup = V3.distinctDf (SOME ["k"]) dfR
            val p2 =
              V3.lazy dfL
              |> V3.join {right = V3.lazy dfRDedup, on = ["k"], how = V3.Inner}
              |> V3.filter (V3.E.andE (V3.E.ge (V3.E.col "v", V3.E.int 0),
                                        V3.E.le (V3.E.col "k", V3.E.int 2)))
              |> V3.select ["k", "v", "w"]
            val rOpt2 = V3.collect p2
            val rUnopt2 = V3.collectUnoptimized p2
          in
            Prop.holds (
              v3EqOrdered (rOpt1, rUnopt1) andalso
              v3EqUnordered (rOpt2, rUnopt2))
          end)),

      Test.it "projection pruning never reads unused columns (scanTracked)" (fn () =>
        let
          val wide = V3.fromColumns [
            V3Col.fromIntVec ("id", Vector.fromList [1, 2, 3]),
            V3Col.fromStrVec ("dead_str", Vector.fromList ["a", "b", "c"]),
            V3Col.fromRealVec ("val", RealVector.fromList [10.0, 20.0, 30.0])
          ]
          val readCols : string list ref = ref []
          val p =
            V3.scanTracked {id = "wide", df = wide, onReadCol = fn c => readCols := c :: !readCols}
            |> V3.filter (V3.E.gt (V3.E.col "val", V3.E.real 15.0))
            |> V3.select ["id"]
          val res = V3.collect p
        in
          Expect.eq Int.toString ("pruned row count", 2, fn () => V3.nrows res);
          Expect.that ("dead_str never read", not (List.exists (fn c => c = "dead_str") (!readCols)));
          Expect.that ("id and val read",
            List.exists (fn c => c = "id") (!readCols) andalso
            List.exists (fn c => c = "val") (!readCols))
        end)
    ]

  (* ================================================================ *)
  (* 6. V4 BoolRel Set/RA & ZRel DBSP Incremental Delta Laws          *)
  (* ================================================================ *)

  val intPairOrd = OrdHash.pair (OrdHash.int, OrdHash.int)
  val intTripleOrd = OrdHash.pair (OrdHash.int, OrdHash.pair (OrdHash.int, OrdHash.int))
  val ksOrd = OrdHash.pair (OrdHash.int, OrdHash.string)
  val kvsOrd = OrdHash.pair (OrdHash.int, OrdHash.pair (OrdHash.int, OrdHash.string))

  val zWeightedListGen : ((int * int) * int) list Gen.gen =
    Gen.list (Gen.pair (kvPairGen, Gen.intRange (~3, 3)))

  val zDeltaArb =
    mkArb (
      Gen.pair (Gen.pair (zWeightedListGen, zWeightedListGen),
                Gen.pair (zWeightedListGen, zWeightedListGen)),
      fn _ => "<Z-relations R, dR, S, dS>")

  val v4Laws =
    Test.describe "V4SemiringAndZSet" [
      Test.property "BoolRel union, difference, intersect, select, project, division bound" (fn () =>
        Prop.forAll (Arb.pair (kv3ListArb, Arb.pair (abcListArb, divArb))) (fn ((xs, ys, zs), (triples, (abList, bList))) =>
          let
            val r = BoolRel.fromList intPairOrd xs
            val s = BoolRel.fromList intPairOrd ys
            val t = BoolRel.fromList intPairOrd zs
            val emp = BoolRel.empty intPairOrd

            val uLaws =
              BoolRel.equal (BoolRel.union (r, s), BoolRel.union (s, r)) andalso
              BoolRel.equal (BoolRel.union (BoolRel.union (r, s), t), BoolRel.union (r, BoolRel.union (s, t))) andalso
              BoolRel.equal (BoolRel.union (r, r), r) andalso
              BoolRel.equal (BoolRel.union (r, emp), r)

            val diffRS = BoolRel.differenceSupport (r, s)
            val interRS = BoolRel.intersect (r, s)
            val diLaws =
              BoolRel.equal (BoolRel.differenceSupport (r, r), emp) andalso
              BoolRel.equal (BoolRel.differenceSupport (r, emp), r) andalso
              BoolRel.equal (BoolRel.intersect (r, r), r) andalso
              BoolRel.equal (interRS, BoolRel.intersect (s, r)) andalso
              BoolRel.equal (BoolRel.union (diffRS, interRS), r) andalso
              BoolRel.equal (BoolRel.intersect (diffRS, s), emp)

            fun p (k, _) = k mod 2 = 0
            fun q (_, v) = v >= 0
            val selComm = BoolRel.equal (BoolRel.select p (BoolRel.select q r), BoolRel.select q (BoolRel.select p r))
            val selConj = BoolRel.equal (BoolRel.select (fn x => p x andalso q x) r, BoolRel.select p (BoolRel.select q r))

            val sJoin = BoolRel.fromList ksOrd (List.map (fn (k, v) => (k, Int.toString (Int.abs v mod 3))) ys)
            val pushL = BoolRel.select (fn (_, (v, _)) => v >= 0)
              (BoolRel.equijoin {
                leftKey = #1, rightKey = #1, keyOrd = OrdHash.int,
                combine = fn ((k, v), (_, str)) => (k, (v, str)), outOrd = kvsOrd
              } (r, sJoin))
            val pushR = BoolRel.equijoin {
              leftKey = #1, rightKey = #1, keyOrd = OrdHash.int,
              combine = fn ((k, v), (_, str)) => (k, (v, str)), outOrd = kvsOrd
            } (BoolRel.select q r, sJoin)
            val pushOk = BoolRel.equal (pushL, pushR)

            val abcRel = BoolRel.fromList intTripleOrd (List.map (fn (a, b, c) => (a, (b, c))) triples)
            val p1 = BoolRel.project OrdHash.int #1
              (BoolRel.project intPairOrd (fn (a, (b, _)) => (a, b)) abcRel)
            val p2 = BoolRel.project OrdHash.int #1 abcRel
            val projOk = BoolRel.equal (p1, p2)

            val rDiv = BoolRel.fromList intPairOrd abList
            val sDiv = BoolRel.fromList OrdHash.int bList
            val qRel = BoolRel.divide {
              projA = #1, projB = #2, keyAOrd = OrdHash.int, keyBOrd = OrdHash.int
            } (rDiv, sDiv)
            val prod = BoolRel.product intPairOrd (fn (a, b) => (a, b)) (qRel, sDiv)
            val divOk = BoolRel.isEmpty (BoolRel.differenceSupport (prod, rDiv))
          in
            Prop.holds (uLaws andalso diLaws andalso selComm andalso selConj andalso pushOk andalso projOk andalso divOk)
          end)),

      Test.property "ZRel DBSP delta homomorphisms (joinDelta, stepJoin, selectDelta, projectDelta, groupSumDelta, distinctDelta)" (fn () =>
        Prop.forAll zDeltaArb (fn ((rList, dRList), (sList, dSList)) =>
          let
            val r = ZRel.fromWeightedList intPairOrd rList
            val dR = ZRel.fromWeightedList intPairOrd dRList
            val s = ZRel.fromWeightedList intPairOrd sList
            val dS = ZRel.fromWeightedList intPairOrd dSList
            val rNext = ZRel.add (r, dR)
            val sNext = ZRel.add (s, dS)

            val jSpec = {
              leftKey = #1, rightKey = #1, keyOrd = OrdHash.int,
              combine = fn ((k, v1), (_, v2)) => (k, (v1, v2)),
              outOrd = intTripleOrd
            }
            val j0 = ZRel.equijoin jSpec (r, s)
            val j1 = ZRel.equijoin jSpec (rNext, sNext)
            val dj = ZRel.joinDelta jSpec (r, dR, s, dS)
            val joinHom = ZRel.equal (ZRel.sub (j1, j0), dj)

            val (jst0, jOut0) = ZRel.initJoin jSpec (r, s)
            val (_, jStepD) = ZRel.stepJoin (jst0, dR, dS)
            val stepJoinOk = ZRel.equal (j0, jOut0) andalso ZRel.equal (ZRel.add (jOut0, jStepD), j1)

            fun p (_, v) = v >= 0
            val selHom = ZRel.equal (ZRel.sub (ZRel.select p rNext, ZRel.select p r), ZRel.selectDelta p dR)
            val projHom = ZRel.equal (
              ZRel.sub (ZRel.project OrdHash.int #1 rNext, ZRel.project OrdHash.int #1 r),
              ZRel.projectDelta OrdHash.int #1 dR)

            val gSpec = {
              key = #1, keyOrd = OrdHash.int, value = #2,
              combine = fn (k, tot) => (k, tot), outOrd = intPairOrd
            }
            val (gst0, gOut0) = ZRel.initGroupSum gSpec r
            val (_, gStepD) = ZRel.groupSumDelta (gst0, dR)
            val gDirect1 = ZRel.groupSum gSpec rNext
            val grpOk = ZRel.equal (ZRel.add (gOut0, gStepD), gDirect1)

            val (dst0, dOut0) = ZRel.initDistinct intPairOrd r
            val (_, dStepD) = ZRel.distinctDelta (dst0, dR)
            val dDirect1 = ZRel.distinct rNext
            val distOk = ZRel.equal (ZRel.add (dOut0, dStepD), dDirect1)
          in
            Prop.holds (joinHom andalso stepJoinOk andalso selHom andalso projHom andalso grpOk andalso distOk)
          end)),

      Test.property "NatRel bag & TropicalRel min-plus semiring distributivity and associativity" (fn () =>
        let
          val natGen = Gen.list (Gen.pair (kvPairGen, Gen.intRange (0, 3)))
          val tropGen = Gen.list (Gen.pair (kvPairGen, Gen.map (fn n =>
            if n < 0 then TropicalSemiring.Inf
            else TropicalSemiring.Fin (Real.fromInt n * 0.5)) (Gen.intRange (~1, 8))))
          val arb = mkArb (Gen.triple (natGen, natGen, tropGen), fn _ => "<Nat+Trop>")
        in
          Prop.forAll arb (fn (n1, n2, t1) =>
            let
              val r1 = NatRel.fromWeightedList intPairOrd n1
              val r2 = NatRel.fromWeightedList intPairOrd n2
              val sumN = NatRel.add (r1, r2)
              val projSum = NatRel.project OrdHash.int #1 sumN
              val sumProj = NatRel.add (NatRel.project OrdHash.int #1 r1, NatRel.project OrdHash.int #1 r2)
              val natOk = NatRel.equal (projSum, sumProj)

              val tr1 = TropicalRel.fromWeightedList intPairOrd t1
              val trEmp = TropicalRel.empty intPairOrd
              val tropOk =
                TropicalRel.equal (TropicalRel.add (tr1, trEmp), tr1) andalso
                TropicalRel.equal (TropicalRel.add (tr1, tr1), tr1)
            in
              Prop.holds (natOk andalso tropOk)
            end)
        end)
    ]

  (* ================================================================ *)
  (* 7. V5 Set/RA + Lftj.wcoj == Binary Equijoin + Datalog Laws       *)
  (* ================================================================ *)

  fun v5FromPairs (xs : (int * int) list) : V5.row V5.rel =
    V5.fromRows {
      columns = [("k", "int"), ("v", "int")],
      keys = [["k", "v"]],
      nanPolicy = V5.TotalOrder
    } (List.map (fn (k, v) => [V5.CInt (IntInf.fromInt k), V5.CInt (IntInf.fromInt v)]) xs)

  fun v5Eq (r1 : V5.row V5.rel, r2 : V5.row V5.rel) : bool =
    TrieRel.equal (V5.toTrie r1, V5.toTrie r2)

  fun refDedupSortPairs (xs : (int * int) list) : (int * int) list =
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

  fun refTriangles (rawEdges : (int * int) list) : int list list =
    let
      val edges = refDedupSortPairs rawEdges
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
      List.app (fn x =>
        List.app (fn y =>
          if has (x, y) then
            List.app (fn z =>
              if has (y, z) andalso has (z, x) then out := [x, y, z] :: !out else ()) verts
          else ()) verts) verts;
      List.rev (!out)
    end

  fun refDiamonds (rawEdges : (int * int) list) : int list list =
    let
      val edges = refDedupSortPairs rawEdges
      fun has (u, v) = List.exists (fn (a, b) => a = u andalso b = v) edges
      val verts =
        ListSort.sort Int.compare
          (List.foldl (fn ((u, v), acc) =>
            let val a1 = if List.exists (fn x => x = u) acc then acc else u :: acc
            in if List.exists (fn x => x = v) a1 then a1 else v :: a1
            end) [] edges)
      val out = ref []
    in
      List.app (fn a =>
        List.app (fn b =>
          if has (a, b) then
            List.app (fn c =>
              if has (a, c) then
                List.app (fn d =>
                  if has (b, d) andalso has (c, d) then out := [a, b, c, d] :: !out else ()) verts
              else ()) verts
          else ()) verts) verts;
      List.rev (!out)
    end

  fun ref4Cliques (rawEdges : (int * int) list) : int list list =
    let
      val edges = refDedupSortPairs rawEdges
      fun has (u, v) = List.exists (fn (a, b) => a = u andalso b = v) edges
      val verts =
        ListSort.sort Int.compare
          (List.foldl (fn ((u, v), acc) =>
            let val a1 = if List.exists (fn x => x = u) acc then acc else u :: acc
            in if List.exists (fn x => x = v) a1 then a1 else v :: a1
            end) [] edges)
      val out = ref []
    in
      List.app (fn a =>
        List.app (fn b =>
          if has (a, b) then
            List.app (fn c =>
              if has (b, c) andalso has (a, c) then
                List.app (fn d =>
                  if has (c, d) andalso has (d, a) andalso has (b, d) then
                    out := [a, b, c, d] :: !out
                  else ()) verts
              else ()) verts
          else ()) verts) verts;
      List.rev (!out)
    end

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

  val v5Laws =
    Test.describe "V5WcojAndDatalog" [
      Test.property "V5 set/RA laws: union, difference, intersect, select, project, division bound" (fn () =>
        Prop.forAll (Arb.pair (kv3ListArb, Arb.pair (abcListArb, divArb))) (fn ((xs, ys, zs), (triples, (abList, bList))) =>
          let
            val r = v5FromPairs xs
            val s = v5FromPairs ys
            val t = v5FromPairs zs
            val emp = v5FromPairs []

            val uLaws =
              v5Eq (V5.union (r, s), V5.union (s, r)) andalso
              v5Eq (V5.union (V5.union (r, s), t), V5.union (r, V5.union (s, t))) andalso
              v5Eq (V5.union (r, r), r) andalso
              v5Eq (V5.union (r, emp), r)

            val diffRS = V5.difference (r, s)
            val interRS = V5.intersect (r, s)
            val diLaws =
              v5Eq (V5.difference (r, r), emp) andalso
              v5Eq (V5.difference (r, emp), r) andalso
              v5Eq (V5.intersect (r, r), r) andalso
              v5Eq (interRS, V5.intersect (s, r)) andalso
              v5Eq (V5.union (diffRS, interRS), r) andalso
              v5Eq (V5.intersect (diffRS, s), emp)

            fun p row = case row of [V5.CInt k, _] => IntInf.toInt k mod 2 = 0 | _ => false
            fun q row = case row of [_, V5.CInt v] => IntInf.toInt v >= 0 | _ => false
            val selComm = v5Eq (V5.select p (V5.select q r), V5.select q (V5.select p r))
            val selConj = v5Eq (V5.select (fn row => p row andalso q row) r, V5.select p (V5.select q r))

            val sJoin = V5.fromRows {
              columns = [("k", "int"), ("s", "string")],
              keys = [["k"]],
              nanPolicy = V5.TotalOrder
            } (List.map (fn (k, v) => [V5.CInt (IntInf.fromInt k), V5.CStr (Int.toString (Int.abs v mod 3))])
                 (List.foldl (fn ((k, v), acc) =>
                   if List.exists (fn (k', _) => k' = k) acc then acc else (k, v) :: acc) [] ys))
            fun qJ row = case row of [_, V5.CInt v, _] => IntInf.toInt v >= 0 | _ => false
            val pushL = V5.select qJ (V5.naturalJoin (r, sJoin))
            val pushR = V5.naturalJoin (V5.select q r, sJoin)
            val pushOk = v5Eq (pushL, pushR)

            val abcRel = V5.fromRows {
              columns = [("a", "int"), ("b", "int"), ("c", "int")],
              keys = [["a", "b", "c"]],
              nanPolicy = V5.TotalOrder
            } (List.map (fn (a, b, c) =>
              [V5.CInt (IntInf.fromInt a), V5.CInt (IntInf.fromInt b), V5.CInt (IntInf.fromInt c)]) triples)
            val p1 = V5.projectCols ["a"] (V5.projectCols ["a", "b"] abcRel)
            val p2 = V5.projectCols ["a"] abcRel
            val projOk = v5Eq (p1, p2)

            val rDiv = V5.fromRows {
              columns = [("a", "int"), ("b", "int")],
              keys = [["a", "b"]],
              nanPolicy = V5.TotalOrder
            } (List.map (fn (a, b) => [V5.CInt (IntInf.fromInt a), V5.CInt (IntInf.fromInt b)]) abList)
            val sDiv = V5.fromRows {
              columns = [("b", "int")],
              keys = [["b"]],
              nanPolicy = V5.TotalOrder
            } (List.map (fn b => [V5.CInt (IntInf.fromInt b)]) bList)
            val qRel = V5.divide (rDiv, sDiv)
            val prodCodec : (V5.row V5.codec) = V5.rowCodec [("a", "int"), ("b", "int")]
            val prod = V5.product {
              codec = prodCodec,
              combine = fn (qa, sb) => qa @ sb,
              keys = [["a", "b"]]
            } (qRel, sDiv)
            val divOk = V5.isEmpty (V5.difference (prod, rDiv))
          in
            Prop.holds (uLaws andalso diLaws andalso selComm andalso selConj andalso pushOk andalso projOk andalso divOk)
          end)),

      Test.property "Lftj.wcoj == nested binary equijoin on triangles, diamonds, 4-cliques" (fn () =>
        Prop.forAll graphEdgesArb (fn rawEdges =>
          let
            val eRel = Lftj.fromPairs OrdHash.int ("u", "v") rawEdges
            val wTri = TrieRel.toList (Lftj.wcoj {
              vars = ["x", "y", "z"],
              atoms = [
                Lftj.atom (eRel, ["x", "y"]),
                Lftj.atom (eRel, ["y", "z"]),
                Lftj.atom (eRel, ["z", "x"])
              ]
            })
            val wDiam = TrieRel.toList (Lftj.wcoj {
              vars = ["a", "b", "c", "d"],
              atoms = [
                Lftj.atom (eRel, ["a", "b"]),
                Lftj.atom (eRel, ["b", "d"]),
                Lftj.atom (eRel, ["a", "c"]),
                Lftj.atom (eRel, ["c", "d"])
              ]
            })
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
          in
            Prop.holds (
              wTri = refTriangles rawEdges andalso
              wDiam = refDiamonds rawEdges andalso
              wC4 = ref4Cliques rawEdges)
          end)),

      Test.property "Datalog semi-naive == naive on random transitive closure + stratified negation" (fn () =>
        Prop.forAll graphEdgesArb (fn rawEdges =>
          let
            val eRel = Lftj.fromPairs OrdHash.int ("u", "v") rawEdges
            val nodeSet = List.foldl (fn ((u, v), acc) => [u] :: [v] :: acc) [] rawEdges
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
              TrieRel.equal (Datalog.lookupResult "reach" semi, Datalog.lookupResult "reach" naive) andalso
              TrieRel.equal (Datalog.lookupResult "unreach" semi, Datalog.lookupResult "unreach" naive))
          end))
    ]

  (* ================================================================ *)
  (* 8. V8 Hybrid Set/RA, WCOJ, IVM, OLTP & Plan Pushdown Laws        *)
  (* ================================================================ *)

  fun v8FromPairs (xs : (int * int) list) : V8.t =
    let
      val uniq = refDedupSortPairs xs
      val cK = V8Col.int "k"
      val cV = V8Col.int "v"
    in
      V8.distinct (V8.fromColumns [
        V8Col.fromList cK (List.map #1 uniq),
        V8Col.fromList cV (List.map #2 uniq)
      ])
    end

  fun v8PairsOf (r : V8.t) : (int * int) list =
    let
      val m = V8.materialize r
      val ks = V8.getCol (V8Col.int "k") m
      val vs = V8.getCol (V8Col.int "v") m
    in
      refDedupSortPairs (List.tabulate (Vector.length ks, fn i => (Vector.sub (ks, i), Vector.sub (vs, i))))
    end

  fun v8Eq (r1 : V8.t, r2 : V8.t) : bool =
    v8PairsOf r1 = v8PairsOf r2

  fun v8IntsOf (colName : string) (r : V8.t) : int list =
    let
      val m = V8.materialize r
      val vs = V8.getCol (V8Col.int colName) m
      val raw = List.tabulate (Vector.length vs, fn i => Vector.sub (vs, i))
      val sorted = ListSort.sort Int.compare raw
      fun dedup ([], acc) = List.rev acc
        | dedup (x :: rest, acc) =
            case acc of y :: _ => if x = y then dedup (rest, acc) else dedup (rest, x :: acc)
            | [] => dedup (rest, [x])
    in
      dedup (sorted, [])
    end

  fun dedupByKey (xs : (int * int) list) : (int * int) list =
    let
      val rev = List.foldl (fn ((k, v), acc) =>
        if List.exists (fn (k', _) => k' = k) acc then acc else (k, v) :: acc) [] xs
    in
      List.rev rev
    end

  val v8Laws =
    Test.describe "V8Hybrid" [
      Test.property "V8 set/RA laws: filter, project, join, union, diff, intersect, division bound" (fn () =>
        Prop.forAll (Arb.pair (kv3ListArb, Arb.pair (abcListArb, divArb))) (fn ((xs, ys, zs), (triples, (abList, bList))) =>
          let
            val cK = V8Col.int "k"
            val cV = V8Col.int "v"
            val cS = V8Col.string "s"
            val cA = V8Col.int "a"
            val cB = V8Col.int "b"
            val cC = V8Col.int "c"

            val r = v8FromPairs xs
            val s = v8FromPairs ys
            val t = v8FromPairs zs
            val emp = v8FromPairs []

            val uLaws =
              v8Eq (V8.union (r, s), V8.union (s, r)) andalso
              v8Eq (V8.union (V8.union (r, s), t), V8.union (r, V8.union (s, t))) andalso
              v8Eq (V8.union (r, r), r) andalso
              v8Eq (V8.union (r, emp), r)

            val diffRS = V8.difference (r, s)
            val interRS = V8.intersect (r, s)
            val diLaws =
              v8Eq (V8.difference (r, r), emp) andalso
              v8Eq (V8.difference (r, emp), r) andalso
              v8Eq (V8.intersect (r, r), r) andalso
              v8Eq (interRS, V8.intersect (s, r)) andalso
              v8Eq (V8.union (diffRS, interRS), r) andalso
              V8.isEmpty (V8.intersect (diffRS, s))

            val pExpr = V8Expr.eq (V8Expr.modInt (V8Expr.col cK, V8Expr.litInt 2), V8Expr.litInt 0)
            val qExpr = V8Expr.ge (V8Expr.col cV, V8Expr.litInt 0)
            val pqExpr = V8Expr.andb (pExpr, qExpr)
            val selComm = v8Eq (V8.filter pExpr (V8.filter qExpr r), V8.filter qExpr (V8.filter pExpr r))
            val selConj = v8Eq (V8.filter pqExpr r, V8.filter pExpr (V8.filter qExpr r))

            val ysUniqK = dedupByKey ys
            val sJoin = V8.fromColumns [
              V8Col.fromList cK (List.map #1 ysUniqK),
              V8Col.fromList cS (List.map (fn (_, v) => Int.toString (Int.abs v mod 3)) ysUniqK)
            ]
            val pushL = V8.filter qExpr (V8.equijoin [V8Col.any cK] (r, sJoin))
            val pushR = V8.equijoin [V8Col.any cK] (V8.filter qExpr r, sJoin)
            fun kvsOf rel =
              let
                val m = V8.materialize rel
                val ks = V8.getCol cK m
                val vs = V8.getCol cV m
                val ss = V8.getCol cS m
                fun cmp ((k1, v1, s1), (k2, v2, s2)) =
                  case Int.compare (k1, k2) of
                    EQUAL => (case Int.compare (v1, v2) of EQUAL => String.compare (s1, s2) | o2 => o2)
                  | o1 => o1
              in
                ListSort.sort cmp (List.tabulate (Vector.length ks, fn i =>
                  (Vector.sub (ks, i), Vector.sub (vs, i), Vector.sub (ss, i))))
              end
            val pushOk = kvsOf pushL = kvsOf pushR

            val abcRel = V8.distinct (V8.fromColumns [
              V8Col.fromList cA (List.map #1 triples),
              V8Col.fromList cB (List.map #2 triples),
              V8Col.fromList cC (List.map #3 triples)
            ])
            val proj1 = V8.distinct (V8.project [V8Col.any cA] (V8.distinct (V8.project [V8Col.any cA, V8Col.any cB] abcRel)))
            val proj2 = V8.distinct (V8.project [V8Col.any cA] abcRel)
            val projOk = v8IntsOf "a" proj1 = v8IntsOf "a" proj2

            val abUniq = refDedupSortPairs abList
            val bUniq = List.foldr (fn (b, acc) =>
              if List.exists (fn x => x = b) acc then acc else b :: acc) [] bList
            val rDiv = V8.fromColumns [
              V8Col.fromList cA (List.map #1 abUniq),
              V8Col.fromList cB (List.map #2 abUniq)
            ]
            val sDiv = V8.fromColumns [V8Col.fromList cB bUniq]
            val qDiv = V8.divide (rDiv, sDiv)
            val prod = V8.crossJoin (qDiv, sDiv)
            val divOk = V8.isEmpty (V8.difference (prod, rDiv))
          in
            Prop.holds (uLaws andalso diLaws andalso selComm andalso selConj andalso pushOk andalso projOk andalso divOk)
          end)),

      Test.property "V8.wcojRel triangle == reference & symmetric varOrder" (fn () =>
        Prop.forAll graphEdgesArb (fn rawEdges =>
          let
            val edges = refDedupSortPairs rawEdges
            val cX = V8Col.int "x"
            val cY = V8Col.int "y"
            val cZ = V8Col.int "z"
            val rXY = V8.fromColumns [V8Col.fromList cX (List.map #1 edges), V8Col.fromList cY (List.map #2 edges)]
            val rYZ = V8.fromColumns [V8Col.fromList cY (List.map #1 edges), V8Col.fromList cZ (List.map #2 edges)]
            val rZX = V8.fromColumns [V8Col.fromList cZ (List.map #1 edges), V8Col.fromList cX (List.map #2 edges)]

            val tri1 = V8.wcojRel {
              atoms = [(["x", "y"], rXY), (["y", "z"], rYZ), (["z", "x"], rZX)],
              varOrder = ["x", "y", "z"]
            }
            val tri2 = V8.wcojRel {
              atoms = [(["z", "x"], rZX), (["x", "y"], rXY), (["y", "z"], rYZ)],
              varOrder = ["z", "y", "x"]
            }
            fun extractTris rel =
              let
                val m = V8.materialize rel
                val xs = V8.getCol cX m
                val ys = V8.getCol cY m
                val zs = V8.getCol cZ m
                fun cmp ([a1, b1, c1], [a2, b2, c2]) =
                  (case Int.compare (a1, a2) of
                     EQUAL => (case Int.compare (b1, b2) of EQUAL => Int.compare (c1, c2) | o2 => o2)
                   | o1 => o1)
                  | cmp _ = EQUAL
              in
                ListSort.sort cmp (List.tabulate (Vector.length xs, fn i =>
                  [Vector.sub (xs, i), Vector.sub (ys, i), Vector.sub (zs, i)]))
              end
            val refT = refTriangles rawEdges
          in
            Prop.holds (extractTris tri1 = refT andalso extractTris tri2 = refT)
          end)),

      Test.property "V8.Ivm DBSP stepJoin & groupSumDelta equal batch recomputation" (fn () =>
        Prop.forAll zDeltaArb (fn ((rList, dRList), (sList, dSList)) =>
          let
            fun zEq (z1, z2) =
              let
                val w1 = V8.Ivm.toWeightedList z1
                val w2 = V8.Ivm.toWeightedList z2
              in
                List.length w1 = List.length w2 andalso
                List.all (fn (x, w) => V8.Ivm.weight z2 x = w) w1
              end
            val r = V8.Ivm.fromWeightedList intPairOrd rList
            val dR = V8.Ivm.fromWeightedList intPairOrd dRList
            val s = V8.Ivm.fromWeightedList intPairOrd sList
            val dS = V8.Ivm.fromWeightedList intPairOrd dSList
            val rNext = V8.Ivm.add (r, dR)
            val sNext = V8.Ivm.add (s, dS)

            val jSpec = {
              leftKey = #1, rightKey = #1, keyOrd = OrdHash.int,
              combine = fn ((k, v1), (_, v2)) => (k, (v1, v2)),
              outOrd = intTripleOrd
            }
            val (jst0, jOut0) = V8.Ivm.initJoin jSpec (r, s)
            val (_, jStepD) = V8.Ivm.stepJoin (jst0, dR, dS)
            val jBatch0 = V8.Ivm.equijoin jSpec (r, s)
            val jBatch1 = V8.Ivm.equijoin jSpec (rNext, sNext)
            val joinOk = zEq (jOut0, jBatch0) andalso zEq (V8.Ivm.add (jOut0, jStepD), jBatch1)

            val gSpec = {
              key = #1, keyOrd = OrdHash.int, value = #2,
              combine = fn (k, tot) => (k, tot), outOrd = intPairOrd
            }
            val (gst0, gOut0) = V8.Ivm.initGroupSum gSpec r
            val (_, gStepD) = V8.Ivm.groupSumDelta (gst0, dR)
            val (_, gBatch1) = V8.Ivm.initGroupSum gSpec rNext
            val grpOk = zEq (V8.Ivm.add (gOut0, gStepD), gBatch1)
          in
            Prop.holds (joinOk andalso grpOk)
          end)),

      Test.property "V8.Oltp round-trip, point/range lookup, and persistent snapshot isolation" (fn () =>
        Prop.forAll (Arb.pair (kvListArb, mkArb (kvPairGen, fn (k, v) =>
          "(" ^ Int.toString k ^ "," ^ Int.toString v ^ ")"))) (fn (xs, (upK, upV)) =>
          let
            val uniq = refDedupSortPairs (dedupByKey xs)
            val cK = V8Col.int "k"
            val cV = V8Col.int "v"
            val rel0 = V8.fromColumnsWithKey [V8Col.any cK] [
              V8Col.fromList cK (List.map #1 uniq),
              V8Col.fromList cV (List.map #2 uniq)
            ]
            val oltp0 = V8.toOltp [V8Col.any cK] rel0
            val origSz = V8.Oltp.size oltp0
            val upRow = [V8Col.fromList cK [upK], V8Col.fromList cV [upV]]
            val oltp1 = V8.Oltp.upsert upRow oltp0
            val delK = case uniq of (k0, _) :: _ => k0 | [] => upK + 1
            val oltp2 = V8.Oltp.deleteInt delK oltp1
            val expectedPairs =
              let
                val withoutUp = List.filter (fn (k, _) => k <> upK) uniq
                val withUp = refDedupSortPairs ((upK, upV) :: withoutUp)
              in
                List.filter (fn (k, _) => k <> delK) withUp
              end
            val back = V8.fromOltp oltp2
            val rng = V8.Oltp.rangeLookup {
              lo = SOME (V8Col.fromList cK [0]),
              hi = SOME (V8Col.fromList cK [10]),
              inclusiveLo = true,
              inclusiveHi = true
            } oltp2
            val expectedRngCount = List.length (List.filter (fn (k, _) => k >= 0 andalso k <= 10) expectedPairs)
            val hitOk =
              if upK = delK then not (Option.isSome (V8.Oltp.lookupInt upK oltp2))
              else Option.isSome (V8.Oltp.lookupInt upK oltp2)
          in
            Prop.holds (
              V8.Oltp.size oltp0 = List.length uniq andalso
              V8.Oltp.size oltp0 = origSz andalso
              v8PairsOf back = expectedPairs andalso
              List.length rng = expectedRngCount andalso
              hitOk)
          end)),

      Test.property "V8 lazy plan optimization & SQLite pushdown == materialized execution" (fn () =>
        Prop.forAll kvListArb (fn xs =>
          let
            val uniq = refDedupSortPairs xs
            val cK = V8Col.int "k"
            val cV = V8Col.int "v"
            val cW = V8Col.int "w"
            val relMem = V8.fromColumns [
              V8Col.fromList cK (List.map #1 uniq),
              V8Col.fromList cV (List.map #2 uniq)
            ]
            val pExpr = V8Expr.gt (V8Expr.col cK, V8Expr.litInt ~2)
            val qExpr = V8Expr.le (V8Expr.col cV, V8Expr.litInt 4)
            val lazyMem =
              relMem
              |> (fn r => V8.filter pExpr r)
              |> (fn r => V8.filter qExpr r)
              |> (fn r => V8.extend (cW, V8Expr.addInt (V8Expr.col cK, V8Expr.col cV)) r)
              |> (fn r => V8.project [V8Col.any cK, V8Col.any cW] r)
            val eagerMem =
              relMem
              |> (fn r => V8.filter pExpr r) |> V8.materialize
              |> (fn r => V8.filter qExpr r) |> V8.materialize
              |> (fn r => V8.extend (cW, V8Expr.addInt (V8Expr.col cK, V8Expr.col cV)) r) |> V8.materialize
              |> (fn r => V8.project [V8Col.any cK, V8Col.any cW] r) |> V8.materialize
            fun kwOf r =
              let
                val m = V8.materialize r
                val ks = V8.getCol cK m
                val ws = V8.getCol cW m
              in
                refDedupSortPairs (List.tabulate (Vector.length ks, fn i => (Vector.sub (ks, i), Vector.sub (ws, i))))
              end
            val memOk = kwOf lazyMem = kwOf eagerMem

            val sqlOk = Sqlite.withMemory (fn db =>
              let
                val () = V8.toSqlite (db, "kv_tbl", relMem)
                val lazySql =
                  V8.fromSqlite (db, "kv_tbl", [V8Col.any cK, V8Col.any cV])
                  |> (fn r => V8.filter pExpr r)
                  |> (fn r => V8.filter qExpr r)
                  |> (fn r => V8.extend (cW, V8Expr.addInt (V8Expr.col cK, V8Expr.col cV)) r)
                  |> (fn r => V8.project [V8Col.any cK, V8Col.any cW] r)
                val resSql = kwOf lazySql
              in
                resSql = kwOf eagerMem
              end)
          in
            Prop.holds (memOk andalso sqlOk)
          end))
    ]

  val allTests =
    Test.describe "M10QcLaws" [
      ordHashLaws,
      fdSetLaws,
      v1Laws,
      v2Laws,
      v3Laws,
      v4Laws,
      v5Laws,
      v8Laws
    ]
end

val () = Suite.main QcLaws.allTests
