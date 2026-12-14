(* QuickCheck algebraic law suite for V6 (--experimental-relations):
   TRelation, Darwen compile-time FDs, set/join/projection/division laws,
   and RelRt IEEE totalOrder key semantics (M10). *)
structure QcLawsV6 =
struct
  fun mkArb (gen : 'a Gen.gen, show : 'a -> string) : 'a Arb.arb =
    {gen = gen, show = show, co = fn _ => 0w0, eq = NONE}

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

  val kvSpec = RelRt.specOf (relation [] : {k : int, v : int} relation key (k, v))
  val ksSpec = RelRt.specOf (relation [] : {k : int, s : string} relation key (k))
  val abcSpec = RelRt.specOf (relation [] : {a : int, b : int, c : int} relation key (a, b, c))
  val abSpec = RelRt.specOf (relation [] : {a : int, b : int} relation key (a, b))
  val bSpec = RelRt.specOf (relation [] : {b : int} relation key (b))

  fun v6FromPairs (xs : (int * int) list) : {k : int, v : int} relation key (k, v) =
    RelRt.fromRows kvSpec (List.map (fn (k, v) => {k = k, v = v}) xs)

  fun v6Eq (r1 : 'a RelRt.t, r2 : 'a RelRt.t) : bool =
    RelRt.isEmpty (RelRt.difference (r1, r2)) andalso
    RelRt.isEmpty (RelRt.difference (r2, r1))

  val v6Laws =
    Test.describe "V6RelExt" [
      Test.property "union commutativity, associativity, idempotence, identity" (fn () =>
        Prop.forAll kv3ListArb (fn (xs, ys, zs) =>
          let
            val r = v6FromPairs xs
            val s = v6FromPairs ys
            val t = v6FromPairs zs
            val emp = relation [] : {k : int, v : int} relation key (k, v)
          in
            Prop.holds (
              v6Eq (r union s, s union r) andalso
              v6Eq ((r union s) union t, r union (s union t)) andalso
              v6Eq (r union r, r) andalso
              v6Eq (r union emp, r))
          end)),

      Test.property "difference & intersection identities" (fn () =>
        Prop.forAll (Arb.pair (kvListArb, kvListArb)) (fn (xs, ys) =>
          let
            val r = v6FromPairs xs
            val s = v6FromPairs ys
            val emp = relation [] : {k : int, v : int} relation key (k, v)
            val diffRS = r difference s
            val interRS = r intersect s
          in
            Prop.holds (
              v6Eq (r difference r, emp) andalso
              v6Eq (r difference emp, r) andalso
              v6Eq (r intersect r, r) andalso
              v6Eq (interRS, s intersect r) andalso
              v6Eq (diffRS union interRS, r) andalso
              v6Eq (diffRS intersect s, emp))
          end)),

      Test.property "selection commutativity, conjunction & naturalJoin pushdown" (fn () =>
        Prop.forAll (Arb.pair (kvListArb, kvListArb)) (fn (xs, ys) =>
          let
            val r = v6FromPairs xs
            val selComm = v6Eq (select (select r (v >= 0)) (k mod 2 = 0),
                                select (select r (k mod 2 = 0)) (v >= 0))
            val selConj = v6Eq (select r (k mod 2 = 0 andalso v >= 0),
                                select (select r (k mod 2 = 0)) (v >= 0))

            val sDedup = List.foldl (fn ((k, v), acc) =>
              if List.exists (fn r0 => #k r0 = k) acc then acc
              else {k = k, s = Int.toString (Int.abs v mod 3)} :: acc) [] ys
            val s = RelRt.fromRows ksSpec sDedup
            val j = naturalJoin r s
            val rSel = select r (v >= 0)
            val pushL = select j (v >= 0)
            val pushR = naturalJoin rSel s
          in
            Prop.holds (selComm andalso selConj andalso v6Eq (pushL, pushR))
          end)),

      Test.property "projection composition, compile-time Darwen FD key-drop & division bound" (fn () =>
        Prop.forAll (Arb.pair (abcListArb, divArb)) (fn (triples, (abList, bList)) =>
          let
            val abcRel = RelRt.fromRows abcSpec
              (List.map (fn (a, b, c) => {a = a, b = b, c = c}) triples)
            val p1 = project (project abcRel {a, b} key (a, b)) {a} key (a)
            val p2 = project abcRel {a} key (a)
            val projOk = v6Eq (p1, p2)

            val rDiv = RelRt.fromRows abSpec
              (List.map (fn (a, b) => {a = a, b = b}) abList)
            val sDiv = RelRt.fromRows bSpec
              (List.map (fn b => {b = b}) bList)
            val qRel = divide rDiv by sDiv
            val prod = product qRel sDiv
            val divOk = RelRt.isEmpty (prod difference rDiv)
          in
            Prop.holds (projOk andalso divOk)
          end)),

      Test.it "compile-time Darwen FD preservation across project & real totalOrder keys" (fn () =>
        let
          val emps =
            relation [
              {id = 1, name = "Ada", dept = 10},
              {id = 2, name = "Bob", dept = 10},
              {id = 3, name = "Cy",  dept = 20}
            ] key (id) fd (name -> id)
          (* Drops primary key id, yet FD name -> id preserves candidate key (name)! *)
          val pNames = project emps {name, dept}
          val nan = 0.0 / 0.0
          val realR =
            relation [
              {x = ~0.0, tag = "z"},
              {x = 0.0,  tag = "z"},
              {x = nan,  tag = "n"},
              {x = nan,  tag = "n"}
            ] key (x)
        in
          Expect.eq Int.toString ("Darwen FD-preserved project size", 3, fn () => RelRt.size pNames);
          Expect.eq Int.toString ("real totalOrder -0.0=+0.0 & NaN=NaN", 2, fn () => RelRt.size realR)
        end),

      Test.property "RelRt.realDict IEEE totalOrder laws" (fn () =>
        Prop.forAll (Arb.triple (Arb.real, Arb.real, Arb.real)) (fn (x, y, z) =>
          let
            val cmp = #compare RelRt.realDict
            val hash = #hash RelRt.realDict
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
          end))
    ]
end

val () = Suite.main QcLawsV6.v6Laws
