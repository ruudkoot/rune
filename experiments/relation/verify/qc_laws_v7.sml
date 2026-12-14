(* QuickCheck algebraic law suite for V7 (--experimental-records):
   V7Rel, _ordHash synthesized witnesses, polymorphic #lab / with / where / \ / ++,
   set/join/projection/division laws, and FdSet verification (M10). *)
structure QcLawsV7 =
struct
  fun mkArb (gen : 'a Gen.gen, show : 'a -> string) : 'a Arb.arb =
    {gen = gen, show = show, co = fn _ => 0w0, eq = NONE}

  (* Polymorphic extensible record helpers using KPolyRec + _ordHash *)
  fun polyGetK r = #k r
  fun polyAddTag (r, tg) = {r with tag = tg}
  fun polyDropTag r = r \ {tag}
  fun polySetV (r, nv) = {r where v = nv}
  fun polyMerge (a, b) = a ++ b

  val tagIntGen : int Gen.gen = Gen.intRange (0, 3)
  val smallIntGen : int Gen.gen = Gen.intRange (~4, 4)

  val kvListGen : (int * int) list Gen.gen =
    Gen.list (Gen.pair (tagIntGen, smallIntGen))

  fun showKvList (xs : (int * int) list) : string =
    "[" ^ String.concatWith ", "
      (List.map (fn (k, v) => "(" ^ Int.toString k ^ "," ^ Int.toString v ^ ")") xs) ^ "]"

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

  type kv = {k : int, v : int}
  type ks = {k : int, s : string}
  type kvs = {k : int, v : int, s : string}
  type abc = {a : int, b : int, c : int}
  type ab = {a : int, b : int}
  type a_row = {a : int}
  type b_row = {b : int}

  val kvKey = V7Rel.key "kv" ["k", "v"] (fn (r : kv) => r) _ordHash
  val kvSpec : kv V7Rel.spec = V7Rel.makeSpec {
    name = SOME "kv",
    policy = V7Rel.EagerHash,
    keys = [V7Rel.anyKey kvKey],
    rowEqual = SOME (fn (x, y) => #k x = #k y andalso #v x = #v y),
    columns = [V7Rel.Col.int ("k", #k), V7Rel.Col.int ("v", #v)],
    fds = []
  }

  val ksKey = V7Rel.key "k" ["k"] (fn (r : ks) => #k r) _ordHash
  val ksSpec : ks V7Rel.spec = V7Rel.makeSpec {
    name = SOME "ks",
    policy = V7Rel.EagerHash,
    keys = [V7Rel.anyKey ksKey],
    rowEqual = SOME (fn (x, y) => #k x = #k y andalso #s x = #s y),
    columns = [V7Rel.Col.int ("k", #k), V7Rel.Col.string ("s", #s)],
    fds = [(["k"], ["s"])]
  }

  val kvsKey = V7Rel.key "kvs" ["k", "v", "s"] (fn (r : kvs) => r) _ordHash
  val kvsSpec : kvs V7Rel.spec = V7Rel.makeSpec {
    name = SOME "kvs",
    policy = V7Rel.EagerHash,
    keys = [V7Rel.anyKey kvsKey],
    rowEqual = SOME (fn (x, y) => #k x = #k y andalso #v x = #v y andalso #s x = #s y),
    columns = [V7Rel.Col.int ("k", #k), V7Rel.Col.int ("v", #v), V7Rel.Col.string ("s", #s)],
    fds = []
  }

  val abcKey = V7Rel.key "abc" ["a", "b", "c"] (fn (r : abc) => r) _ordHash
  val abcSpec : abc V7Rel.spec = V7Rel.makeSpec {
    name = SOME "abc", policy = V7Rel.EagerAvl,
    keys = [V7Rel.anyKey abcKey], rowEqual = NONE,
    columns = [V7Rel.Col.int ("a", #a), V7Rel.Col.int ("b", #b), V7Rel.Col.int ("c", #c)],
    fds = []
  }

  val abKey = V7Rel.key "ab" ["a", "b"] (fn (r : ab) => r) _ordHash
  val abSpec : ab V7Rel.spec = V7Rel.makeSpec {
    name = SOME "ab", policy = V7Rel.EagerAvl,
    keys = [V7Rel.anyKey abKey], rowEqual = NONE,
    columns = [V7Rel.Col.int ("a", #a), V7Rel.Col.int ("b", #b)],
    fds = []
  }

  val aKey = V7Rel.key "a" ["a"] (fn (r : a_row) => #a r) _ordHash
  val aSpec : a_row V7Rel.spec = V7Rel.makeSpec {
    name = SOME "a", policy = V7Rel.EagerAvl,
    keys = [V7Rel.anyKey aKey], rowEqual = NONE,
    columns = [V7Rel.Col.int ("a", #a)],
    fds = []
  }

  val bKey = V7Rel.key "b" ["b"] (fn (r : b_row) => #b r) _ordHash
  val bSpec : b_row V7Rel.spec = V7Rel.makeSpec {
    name = SOME "b", policy = V7Rel.EagerAvl,
    keys = [V7Rel.anyKey bKey], rowEqual = NONE,
    columns = [V7Rel.Col.int ("b", #b)],
    fds = []
  }

  fun v7FromPairs (xs : (int * int) list) : kv V7Rel.rel =
    V7Rel.fromList kvSpec (List.map (fn (k, v) => {k = k, v = v}) xs)

  fun v7Eq (r1, r2) : bool =
    V7Rel.isEmpty (V7Rel.difference (r1, r2)) andalso
    V7Rel.isEmpty (V7Rel.difference (r2, r1))

  val v7Laws =
    Test.describe "V7RecExt" [
      Test.property "_ordHash IEEE totalOrder & record dict congruence" (fn () =>
        Prop.forAll (Arb.triple (Arb.real, Arb.real, Arb.real)) (fn (x, y, z) =>
          let
            val d : {k : int, x : real} V7Rel.dict = _ordHash
            val cmp = #compare d
            val hash = #hash d
            val rx = {k = 1, x = x}
            val ry = {k = 1, x = y}
            val rz = {k = 1, x = z}
            val refl = cmp (rx, rx) = EQUAL
            val anti =
              case (cmp (rx, ry), cmp (ry, rx)) of
                (LESS, GREATER) => true
              | (GREATER, LESS) => true
              | (EQUAL, EQUAL) => hash rx = hash ry
              | _ => false
            val trans =
              case (cmp (rx, ry), cmp (ry, rz)) of
                (LESS, LESS) => cmp (rx, rz) = LESS
              | (GREATER, GREATER) => cmp (rx, rz) = GREATER
              | (EQUAL, r) => cmp (rx, rz) = r
              | (r, EQUAL) => cmp (rx, rz) = r
              | _ => true
            val rNegZ = {k = 1, x = ~0.0}
            val rPosZ = {k = 1, x = 0.0}
            val zeroOk = cmp (rNegZ, rPosZ) = EQUAL andalso hash rNegZ = hash rPosZ
          in
            Prop.holds (refl andalso anti andalso trans andalso zeroOk)
          end)),

      Test.property "extensible record laws (#lab, with, where, \\, ++)" (fn () =>
        Prop.forAll (Arb.triple (Arb.intRange (~1000, 1000), Arb.intRange (~1000, 1000), Arb.string)) (fn (k, v, tg) =>
          let
            val r = {k = k, v = v}
            val rWith = polyAddTag (r, tg)
            val rDrop = polyDropTag rWith
            val rUpd = polySetV (r, v + 1)
            val rMerged = polyMerge (r, {tag = tg})
            val dictKV : kv V7Rel.dict = _ordHash
          in
            Prop.holds (
              polyGetK r = k andalso
              #compare dictKV (rDrop, r) = EQUAL andalso
              #v rUpd = v + 1 andalso
              #k rUpd = k andalso
              #compare dictKV (polyDropTag rMerged, r) = EQUAL andalso
              #tag rMerged = tg)
          end)),

      Test.property "V7Rel union commutativity, associativity, idempotence, identity" (fn () =>
        Prop.forAll kv3ListArb (fn (xs, ys, zs) =>
          let
            val r = v7FromPairs xs
            val s = v7FromPairs ys
            val t = v7FromPairs zs
            val emp = V7Rel.empty kvSpec
          in
            Prop.holds (
              v7Eq (V7Rel.union (r, s), V7Rel.union (s, r)) andalso
              v7Eq (V7Rel.union (V7Rel.union (r, s), t), V7Rel.union (r, V7Rel.union (s, t))) andalso
              v7Eq (V7Rel.union (r, r), r) andalso
              v7Eq (V7Rel.union (r, emp), r))
          end)),

      Test.property "V7Rel difference & intersection identities" (fn () =>
        Prop.forAll (Arb.pair (kvListArb, kvListArb)) (fn (xs, ys) =>
          let
            val r = v7FromPairs xs
            val s = v7FromPairs ys
            val emp = V7Rel.empty kvSpec
            val diffRS = V7Rel.difference (r, s)
            val interRS = V7Rel.intersect (r, s)
          in
            Prop.holds (
              v7Eq (V7Rel.difference (r, r), emp) andalso
              v7Eq (V7Rel.difference (r, emp), r) andalso
              v7Eq (V7Rel.intersect (r, r), r) andalso
              v7Eq (interRS, V7Rel.intersect (s, r)) andalso
              v7Eq (V7Rel.union (diffRS, interRS), r) andalso
              v7Eq (V7Rel.intersect (diffRS, s), emp))
          end)),

      Test.property "V7Rel selection commutativity, conjunction & equijoin pushdown (r1 ++ (r2 \\ {k}))" (fn () =>
        Prop.forAll (Arb.pair (kvListArb, kvListArb)) (fn (xs, ys) =>
          let
            val r = v7FromPairs xs
            fun p (x : kv) = polyGetK x mod 2 = 0
            fun q (x : kv) = #v x >= 0
            val selComm = v7Eq (V7Rel.select p (V7Rel.select q r), V7Rel.select q (V7Rel.select p r))
            val selConj = v7Eq (V7Rel.select (fn x => p x andalso q x) r, V7Rel.select p (V7Rel.select q r))

            val s = List.foldl (fn ((k, v), acc) =>
              V7Rel.upsert {k = k, s = Int.toString (Int.abs v mod 3)} acc)
              (V7Rel.empty ksSpec) ys
            val jCfg = {
              leftKey = #k,
              rightKey = #k,
              dict = _ordHash,
              eqPairs = [("k", "k")],
              spec = kvsSpec,
              merge = fn (l : kv, rr : ks) => l ++ (rr \ {k})
            }
            val pushL = V7Rel.select (fn (x : kvs) => #v x >= 0) (V7Rel.equijoinOn jCfg (r, s))
            val pushR = V7Rel.equijoinOn jCfg (V7Rel.select q r, s)
          in
            Prop.holds (selComm andalso selConj andalso v7Eq (pushL, pushR))
          end)),

      Test.property "V7Rel projection composition & division bound (R / S) x S <= R" (fn () =>
        Prop.forAll (Arb.pair (abcListArb, divArb)) (fn (triples, (abList, bList)) =>
          let
            val abcRel = V7Rel.fromList abcSpec
              (List.map (fn (a, b, c) => {a = a, b = b, c = c}) triples)
            val p1 = V7Rel.project {
              keep = ["a"], spec = SOME aSpec, proj = fn (r : ab) => r \ {b}
            } (V7Rel.project {
              keep = ["a", "b"], spec = SOME abSpec, proj = fn (r : abc) => r \ {c}
            } abcRel)
            val p2 = V7Rel.project {
              keep = ["a"], spec = SOME aSpec, proj = fn (r : abc) => {a = #a r}
            } abcRel
            val projOk = v7Eq (p1, p2)

            val rDiv = V7Rel.fromList abSpec (List.map (fn (a, b) => {a = a, b = b}) abList)
            val sDiv = V7Rel.fromList bSpec (List.map (fn b => {b = b}) bList)
            val qRel = V7Rel.divide {
              groupKey = #a,
              groupDict = _ordHash,
              matchKey = #b,
              divKey = #b,
              matchDict = _ordHash,
              spec = aSpec,
              mkRow = fn r => r \ {b}
            } (rDiv, sDiv)
            val prod = V7Rel.product abSpec (fn (q, s) => q ++ s) (qRel, sDiv)
            val divOk = V7Rel.isEmpty (V7Rel.difference (prod, rDiv))
          in
            Prop.holds (projOk andalso divOk)
          end))
    ]
end

val () = Suite.main QcLawsV7.v7Laws
