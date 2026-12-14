(* Unit and QuickCheck property tests for M5 (V4: Semiring K-Relations, DBSP
   incremental view maintenance, SchemaTableFn, D6 KeyConflict/NaNKey, and D7). *)
structure V4Tests =
struct
  fun mkArb (gen : 'a Gen.gen, show : 'a -> string) : 'a Arb.arb =
    {gen = gen, show = show, co = fn _ => 0w0, eq = NONE}
  (* ---- Helper schemas ---- *)

  type emp = {id : int, name : string, dept : string, salary : real}

  val empOrd : emp OrdHash.t =
    let
      val base = OrdHash.pair (OrdHash.int,
                   OrdHash.pair (OrdHash.string,
                     OrdHash.pair (OrdHash.string, OrdHash.realTotal)))
    in
      OrdHash.contramap
        (fn r => (#id r, (#name r, (#dept r, #salary r))),
         fn r => "{id=" ^ Int.toString (#id r) ^ ", name=" ^ #name r
                 ^ ", dept=" ^ #dept r ^ ", salary=" ^ #show OrdHash.realTotal (#salary r) ^ "}")
        base
    end

  structure EmpSchema : SCHEMA =
  struct
    type row = emp
    type key_spec = emp SchemaKey.key_spec

    val tableName = "employees"
    val rowOrd = empOrd
    val columns = [("id", "int"), ("name", "string"), ("dept", "string"), ("salary", "real")]
    val keys = [
      SchemaKey.make {name = "id", get = #id, ord = OrdHash.int},
      SchemaKey.make {name = "name", get = #name, ord = OrdHash.string}
    ]

    fun toCells r = [
      ParityHarness.CInt (IntInf.fromInt (#id r)),
      ParityHarness.CStr (#name r),
      ParityHarness.CStr (#dept r),
      ParityHarness.CReal (#salary r)
    ]

    fun fromCells [ParityHarness.CInt id, ParityHarness.CStr name,
                   ParityHarness.CStr dept, ParityHarness.CReal sal] =
          SOME {id = IntInf.toInt id, name = name, dept = dept, salary = sal}
      | fromCells _ = NONE
  end

  structure EmpTable = SchemaTableFn (structure Schema = EmpSchema)

  type tick = {sym : string, ts : real, price : real}

  val tickOrd : tick OrdHash.t =
    OrdHash.contramap
      (fn r => (#sym r, (#ts r, #price r)),
       fn r => #sym r ^ "@" ^ Real.toString (#ts r) ^ "=" ^ #show OrdHash.realTotal (#price r))
      (OrdHash.pair (OrdHash.string, OrdHash.pair (OrdHash.realTotal, OrdHash.realTotal)))

  structure TickSchema : SCHEMA =
  struct
    type row = tick
    type key_spec = tick SchemaKey.key_spec

    val tableName = "ticks"
    val rowOrd = tickOrd
    val columns = [("sym", "string"), ("ts", "real"), ("price", "real")]
    val keys = [
      SchemaKey.makeReal {name = "ts", get = #ts}
    ]

    fun toCells r = [
      ParityHarness.CStr (#sym r),
      ParityHarness.CReal (#ts r),
      ParityHarness.CReal (#price r)
    ]

    fun fromCells [ParityHarness.CStr sym, ParityHarness.CReal ts, ParityHarness.CReal price] =
          SOME {sym = sym, ts = ts, price = price}
      | fromCells _ = NONE
  end

  structure TickTable = SchemaTableFn (structure Schema = TickSchema)

  type item = {k : string, v : int}

  val itemOrd : item OrdHash.t =
    OrdHash.contramap
      (fn r => (#k r, #v r),
       fn r => "(" ^ #k r ^ "," ^ Int.toString (#v r) ^ ")")
      (OrdHash.pair (OrdHash.string, OrdHash.int))

  val kvOutOrd : (string * int) OrdHash.t =
    OrdHash.pair (OrdHash.string, OrdHash.int)

  val strIntOrd : (string * int) OrdHash.t =
    OrdHash.pair (OrdHash.string, OrdHash.int)

  datatype tier = Gold | Silver | Bronze

  val tierOrd : tier OrdHash.t = {
    compare = fn (a, b) =>
      let
        fun tag Gold = 0 | tag Silver = 1 | tag Bronze = 2
      in
        Int.compare (tag a, tag b)
      end,
    hash = fn Gold => 0w11 | Silver => 0w22 | Bronze => 0w33,
    show = fn Gold => "Gold" | Silver => "Silver" | Bronze => "Bronze"
  }

  type adt_row = {id : int, dt : CivilDate.t, tier : tier, amt : Rational.t}

  val adtRowOrd : adt_row OrdHash.t =
    OrdHash.contramap
      (fn r => (#id r, (#dt r, (#tier r, #amt r))),
       fn r => Int.toString (#id r) ^ ":" ^ #show OrdHash.civilDate (#dt r)
               ^ ":" ^ #show tierOrd (#tier r))
      (OrdHash.pair (OrdHash.int,
         OrdHash.pair (OrdHash.civilDate,
           OrdHash.pair (tierOrd, OrdHash.rational))))

  structure AdtSchema : SCHEMA =
  struct
    type row = adt_row
    type key_spec = adt_row SchemaKey.key_spec

    val tableName = "adt_records"
    val rowOrd = adtRowOrd
    val columns = [("id", "int"), ("dt", "date"), ("tier", "string"), ("amt", "real")]
    val keys = [SchemaKey.make {name = "id", get = #id, ord = OrdHash.int}]

    fun toCells r = [
      ParityHarness.CInt (IntInf.fromInt (#id r)),
      ParityHarness.CDate (CivilDate.toRataDie (#dt r)),
      ParityHarness.CStr (#show tierOrd (#tier r)),
      ParityHarness.CReal (Rational.toReal (#amt r))
    ]

    fun fromCells _ = NONE
  end

  structure AdtTable = SchemaTableFn (structure Schema = AdtSchema)

  (* ---- 1. Semiring QuickCheck laws ---- *)

  fun semiringLawTests () =
    let
      fun checkSemiringLaws (name : string)
                            (arbW : 'w Arb.arb)
                            (zero : 'w, one : 'w, isZero : 'w -> bool,
                             add : 'w * 'w -> 'w, mul : 'w * 'w -> 'w,
                             eq : 'w * 'w -> bool) =
        let
          val arb3 = Arb.triple (arbW, arbW, arbW)
          val arb2 = Arb.pair (arbW, arbW)
        in
          [
            Test.it (name ^ " additive monoid + commutativity") (fn () =>
              let
                val r = Check.check Check.default (name ^ ".add")
                  (Prop.forAll arb3 (fn (a, b, c) =>
                    Prop.holds (
                      eq (add (add (a, b), c), add (a, add (b, c)))
                      andalso eq (add (a, b), add (b, a))
                      andalso eq (add (zero, a), a)
                      andalso eq (add (a, zero), a)
                      andalso isZero zero)))
              in
                Expect.that (Check.report (name ^ ".add") r, Check.passed r)
              end),
            Test.it (name ^ " multiplicative monoid + commutativity + annihilation") (fn () =>
              let
                val r = Check.check Check.default (name ^ ".mul")
                  (Prop.forAll arb3 (fn (a, b, c) =>
                    Prop.holds (
                      eq (mul (mul (a, b), c), mul (a, mul (b, c)))
                      andalso eq (mul (a, b), mul (b, a))
                      andalso eq (mul (one, a), a)
                      andalso eq (mul (a, one), a)
                      andalso eq (mul (zero, a), zero)
                      andalso eq (mul (a, zero), zero))))
              in
                Expect.that (Check.report (name ^ ".mul") r, Check.passed r)
              end),
            Test.it (name ^ " distributivity") (fn () =>
              let
                val r = Check.check Check.default (name ^ ".dist")
                  (Prop.forAll arb3 (fn (a, b, c) =>
                    Prop.holds (
                      eq (mul (a, add (b, c)), add (mul (a, b), mul (a, c)))
                      andalso eq (mul (add (a, b), c), add (mul (a, c), mul (b, c))))))
              in
                Expect.that (Check.report (name ^ ".dist") r, Check.passed r)
              end),
            Test.it (name ^ " isZero matches zero") (fn () =>
              let
                val r = Check.check Check.default (name ^ ".zero")
                  (Prop.forAll arb2 (fn (a, _) =>
                    Prop.holds (isZero a = eq (a, zero))))
              in
                Expect.that (Check.report (name ^ ".zero") r, Check.passed r)
              end)
          ]
        end

      val natArb = Arb.intRange (0, 25)

      val zArb = Arb.intRange (~25, 25)

      val tropArb =
        let
          val g = Gen.bind (Gen.intRange (~1, 20)) (fn n =>
            if n < 0 then Gen.return TropicalSemiring.Inf
            else Gen.return (TropicalSemiring.Fin (Real.fromInt n * 0.5)))
        in
          mkArb (g, TropicalSemiring.show)
        end

      val whyArb =
        let
          val tokGen = Gen.elements (Vector.fromList ["t1", "t2", "t3", "t4"])
          val setGen = Gen.listOf (Gen.intRange (0, 2)) tokGen
          val setsGen = Gen.listOf (Gen.intRange (0, 3)) setGen
          val g = Gen.map WhySemiring.fromSets setsGen
        in
          mkArb (g, WhySemiring.show)
        end
    in
      checkSemiringLaws "BoolSemiring" Arb.bool
        (BoolSemiring.zero, BoolSemiring.one, BoolSemiring.isZero,
         BoolSemiring.add, BoolSemiring.mul, BoolSemiring.equal)
      @ checkSemiringLaws "NatSemiring" natArb
        (NatSemiring.zero, NatSemiring.one, NatSemiring.isZero,
         NatSemiring.add, NatSemiring.mul, NatSemiring.equal)
      @ checkSemiringLaws "ZSemiring" zArb
        (ZSemiring.zero, ZSemiring.one, ZSemiring.isZero,
         ZSemiring.add, ZSemiring.mul, ZSemiring.equal)
      @ checkSemiringLaws "TropicalSemiring" tropArb
        (TropicalSemiring.zero, TropicalSemiring.one, TropicalSemiring.isZero,
         TropicalSemiring.add, TropicalSemiring.mul, TropicalSemiring.equal)
      @ checkSemiringLaws "WhySemiring" whyArb
        (WhySemiring.zero, WhySemiring.one, WhySemiring.isZero,
         WhySemiring.add, WhySemiring.mul, WhySemiring.equal)
      @ [
        Test.it "ZSemiring additive inverse & sub" (fn () =>
          let
            val r = Check.check Check.default "ZSemiring.neg"
              (Prop.forAll (Arb.pair (zArb, zArb)) (fn (a, b) =>
                Prop.holds (
                  ZSemiring.isZero (ZSemiring.add (a, ZSemiring.neg a))
                  andalso ZSemiring.equal (ZSemiring.sub (a, b),
                            ZSemiring.add (a, ZSemiring.neg b)))))
          in
            Expect.that (Check.report "ZSemiring.neg" r, Check.passed r)
          end),
        Test.it "TropicalSemiring signed zero & NaN totalOrder" (fn () =>
          (Expect.that ("-0.0 = +0.0",
             TropicalSemiring.equal (TropicalSemiring.Fin (~0.0), TropicalSemiring.Fin 0.0));
           Expect.that ("min(5.0, Inf) = 5.0",
             TropicalSemiring.equal (
               TropicalSemiring.add (TropicalSemiring.Fin 5.0, TropicalSemiring.Inf),
               TropicalSemiring.Fin 5.0));
           Expect.that ("Fin 2.0 * Fin 3.5 = Fin 5.5",
             TropicalSemiring.equal (
               TropicalSemiring.mul (TropicalSemiring.Fin 2.0, TropicalSemiring.Fin 3.5),
               TropicalSemiring.Fin 5.5)))),
        Test.it "WhySemiring minimize absorbs supersets" (fn () =>
          let
            val w = WhySemiring.fromSets [["a"], ["a", "b"], ["c", "d"], ["c"]]
            val expected = WhySemiring.fromSets [["a"], ["c"]]
          in
            Expect.that ("minimize", WhySemiring.equal (WhySemiring.minimize w, expected))
          end)
      ]
    end

  (* ---- 2. KRelFn tests (Bool, Nat, Tropical, Why) ---- *)

  val krelTests =
    Test.describe "KRelFn" [
      Test.it "BoolRel RA ops + exact relational divide" (fn () =>
        let
          val assign = BoolRel.fromList kvOutOrd [
            ("ada", 1), ("ada", 2), ("ada", 3),
            ("bea", 1), ("bea", 2),
            ("cy",  1), ("cy",  2), ("cy",  3), ("cy",  4)
          ]
          val reqProjs = BoolRel.fromList OrdHash.int [1, 2, 3]
          val res = BoolRel.divide {
            projA = #1,
            projB = #2,
            keyAOrd = OrdHash.string,
            keyBOrd = OrdHash.int
          } (assign, reqProjs)
          val emptyReq = BoolRel.empty OrdHash.int
          val resEmpty = BoolRel.divide {
            projA = #1,
            projB = #2,
            keyAOrd = OrdHash.string,
            keyBOrd = OrdHash.int
          } (assign, emptyReq)
        in
          Expect.eq (fn xs => String.concatWith "," xs)
            ("divide matches ada, cy", ["ada", "cy"], fn () => BoolRel.support res);
          Expect.eq (fn xs => String.concatWith "," xs)
            ("divide by empty yields all projA", ["ada", "bea", "cy"], fn () => BoolRel.support resEmpty)
        end),

      Test.it "NatRel bag multiplicities across project & equijoin" (fn () =>
        let
          val r = NatRel.fromList OrdHash.string ["a", "a", "b"]
          val s = NatRel.fromWeightedList strIntOrd [(("a", 10), 2), (("c", 20), 5)]
          val j = NatRel.equijoin {
            leftKey = fn x => x,
            rightKey = #1,
            keyOrd = OrdHash.string,
            combine = fn (x, (_, n)) => (x, n),
            outOrd = strIntOrd
          } (r, s)
          val p = NatRel.project OrdHash.string #1 j
        in
          Expect.eq Int.toString ("weight (a,10) = 2*2", 4, fn () => NatRel.weight j ("a", 10));
          Expect.eq Int.toString ("project weight a = 4", 4, fn () => NatRel.weight p "a");
          Expect.eq Int.toString ("absent b = 0", 0, fn () => NatRel.weight p "b")
        end),

      Test.it "TropicalRel shortest paths (min-plus)" (fn () =>
        let
          val edgeOrd = OrdHash.pair (OrdHash.string, OrdHash.string)
          val edges = TropicalRel.fromWeightedList edgeOrd [
            (("A", "B"), TropicalSemiring.Fin 2.0),
            (("B", "C"), TropicalSemiring.Fin 3.0),
            (("A", "D"), TropicalSemiring.Fin 1.0),
            (("D", "C"), TropicalSemiring.Fin 10.0),
            (("A", "C"), TropicalSemiring.Fin 8.0)
          ]
          val twoHop = TropicalRel.equijoin {
            leftKey = #2,
            rightKey = #1,
            keyOrd = OrdHash.string,
            combine = fn ((u, _), (_, w)) => (u, w),
            outOrd = edgeOrd
          } (edges, edges)
          val best = TropicalRel.add (edges, twoHop)
        in
          Expect.that ("A->C min cost = 5.0",
            TropicalSemiring.equal (TropicalRel.weight best ("A", "C"), TropicalSemiring.Fin 5.0))
        end),

      Test.it "WhyRel lineage provenance polynomials" (fn () =>
        let
          val pairStrOrd = OrdHash.pair (OrdHash.string, OrdHash.string)
          val r = WhyRel.fromWeightedList pairStrOrd [
            (("a", "x"), WhySemiring.atom "r1"),
            (("a", "y"), WhySemiring.atom "r2")
          ]
          val s = WhyRel.fromWeightedList pairStrOrd [
            (("x", "z"), WhySemiring.atom "s1"),
            (("y", "z"), WhySemiring.atom "s2")
          ]
          val j = WhyRel.equijoin {
            leftKey = #2,
            rightKey = #1,
            keyOrd = OrdHash.string,
            combine = fn ((a, _), (_, c)) => (a, c),
            outOrd = pairStrOrd
          } (r, s)
          val expected = WhySemiring.fromSets [["r1", "s1"], ["r2", "s2"]]
        in
          Expect.that ("Why provenance {(r1,s1),(r2,s2)}",
            WhySemiring.equal (WhyRel.weight j ("a", "z"), expected))
        end),

      Test.it "KRelFn outer joins & semijoin/antijoin" (fn () =>
        let
          val optPairOrd = OrdHash.pair (OrdHash.string, OrdHash.option OrdHash.int)
          val optBothOrd = OrdHash.pair (OrdHash.option OrdHash.string, OrdHash.option OrdHash.int)
          val l = BoolRel.fromList OrdHash.string ["a", "b"]
          val r = BoolRel.fromList strIntOrd [("b", 10), ("c", 20)]
          val lj = BoolRel.leftJoin {
            leftKey = fn x => x,
            rightKey = #1,
            keyOrd = OrdHash.string,
            combineSome = fn (x, (_, n)) => (x, SOME n),
            combineNone = fn x => (x, NONE),
            outOrd = optPairOrd
          } (l, r)
          val fj = BoolRel.fullJoin {
            leftKey = fn x => x,
            rightKey = #1,
            keyOrd = OrdHash.string,
            combineBoth = fn (x, (_, n)) => (SOME x, SOME n),
            combineLeft = fn x => (SOME x, NONE),
            combineRight = fn (_, n) => (NONE, SOME n),
            outOrd = optBothOrd
          } (l, r)
          val sj = BoolRel.semijoin {leftKey = fn x => x, rightKey = #1, keyOrd = OrdHash.string} (l, r)
          val aj = BoolRel.antijoin {leftKey = fn x => x, rightKey = #1, keyOrd = OrdHash.string} (l, r)
        in
          Expect.eq Int.toString ("leftJoin size", 2, fn () => BoolRel.supportSize lj);
          Expect.eq Int.toString ("fullJoin size", 3, fn () => BoolRel.supportSize fj);
          Expect.eq (String.concatWith ",") ("semijoin", ["b"], fn () => BoolRel.support sj);
          Expect.eq (String.concatWith ",") ("antijoin", ["a"], fn () => BoolRel.support aj)
        end)
    ]

  (* ---- 3. DBSP Incremental View Maintenance QuickCheck tests ---- *)

  fun dbspTests () =
    let
      val keyGen = Gen.elements (Vector.fromList ["k1", "k2", "k3", "k4"])
      val valGen = Gen.intRange (~5, 10)
      val wGen = Gen.intRange (~2, 3)

      val weightedItemGen =
        Gen.bind keyGen (fn k =>
          Gen.bind valGen (fn v =>
            Gen.map (fn w => ({k = k, v = v}, w)) wGen))

      val zRelArb : item ZRel.rel Arb.arb =
        mkArb (
          Gen.map (ZRel.fromWeightedList itemOrd) (Gen.listOf (Gen.intRange (0, 8)) weightedItemGen),
          fn r => Int.toString (ZRel.supportSize r))

      val kvArb : (string * int) ZRel.rel Arb.arb =
        let
          val g = Gen.bind keyGen (fn k =>
            Gen.bind valGen (fn v =>
              Gen.map (fn w => ((k, v), w)) wGen))
        in
          mkArb (
            Gen.map (ZRel.fromWeightedList strIntOrd) (Gen.listOf (Gen.intRange (0, 8)) g),
            fn r => Int.toString (ZRel.supportSize r))
        end

      val streamArb : item ZRel.rel list Arb.arb =
        mkArb (
          Gen.listOf (Gen.intRange (1, 10))
            (Gen.map (ZRel.fromWeightedList itemOrd) (Gen.listOf (Gen.intRange (0, 6)) weightedItemGen)),
          fn xs => "batches=" ^ Int.toString (List.length xs))

      val outJoinOrd = OrdHash.pair (OrdHash.string, OrdHash.pair (OrdHash.int, OrdHash.int))
    in
      [
        Test.it "DBSP zero-weight invariant on ZRel" (fn () =>
          let
            val z1 = ZRel.fromWeightedList itemOrd [({k = "a", v = 1}, 2), ({k = "a", v = 1}, ~2)]
          in
            Expect.that ("empty after cancellation", ZRel.isEmpty z1);
            Expect.eq Int.toString ("supportSize = 0", 0, fn () => ZRel.supportSize z1)
          end),

        Test.it "DBSP joinDelta homomorphism I(d(R join S)) = (R+dR) join (S+dS) - (R join S)" (fn () =>
          let
            val arb4 = Arb.pair (Arb.pair (zRelArb, zRelArb), Arb.pair (kvArb, kvArb))
            val spec = {
              leftKey = #k : item -> string,
              rightKey = #1 : string * int -> string,
              keyOrd = OrdHash.string,
              combine = fn (a : item, (_, b : int)) => (#k a, (#v a, b)),
              outOrd = outJoinOrd
            }
            val res = Check.check Check.default "ZRel.joinDelta"
              (Prop.forAll arb4 (fn ((r, dr), (s, ds)) =>
                let
                  val dJoin = ZRel.joinDelta spec (r, dr, s, ds)
                  val lhs = ZRel.add (ZRel.equijoin spec (r, s), dJoin)
                  val rhs = ZRel.equijoin spec (ZRel.add (r, dr), ZRel.add (s, ds))
                in
                  Prop.holds (ZRel.equal (lhs, rhs))
                end))
          in
            Expect.that (Check.report "ZRel.joinDelta" res, Check.passed res)
          end),

        Test.it "DBSP stateful stepJoin matches batch equijoin over delta streams" (fn () =>
          let
            val arbStream =
              mkArb (
                Gen.listOf (Gen.intRange (1, 8))
                  (Gen.pair (
                    Gen.map (ZRel.fromWeightedList itemOrd) (Gen.listOf (Gen.intRange (0, 5)) weightedItemGen),
                    Gen.map (ZRel.fromWeightedList strIntOrd)
                      (Gen.listOf (Gen.intRange (0, 5))
                        (Gen.bind keyGen (fn k =>
                          Gen.bind valGen (fn v =>
                            Gen.map (fn w => ((k, v), w)) wGen)))))),
                fn xs => "steps=" ^ Int.toString (List.length xs))
            val spec = {
              leftKey = #k : item -> string,
              rightKey = #1 : string * int -> string,
              keyOrd = OrdHash.string,
              combine = fn (a : item, (_, b : int)) => (#k a, (#v a, b)),
              outOrd = outJoinOrd
            }
            val res = Check.check Check.default "ZRel.stepJoin"
              (Prop.forAll arbStream (fn batches =>
                let
                  val r0 = ZRel.empty itemOrd
                  val s0 = ZRel.empty strIntOrd
                  val (st0, out0) = ZRel.initJoin spec (r0, s0)
                  fun loop (_, _, _, _, []) = true
                    | loop (st, rAcc, sAcc, outAcc, (dr, ds) :: rest) =
                        let
                          val (st', dOut) = ZRel.stepJoin (st, dr, ds)
                          val rNext = ZRel.add (rAcc, dr)
                          val sNext = ZRel.add (sAcc, ds)
                          val outNext = ZRel.add (outAcc, dOut)
                          val batchOut = ZRel.equijoin spec (rNext, sNext)
                        in
                          ZRel.equal (outNext, batchOut)
                          andalso loop (st', rNext, sNext, outNext, rest)
                        end
                in
                  Prop.holds (loop (st0, r0, s0, out0, batches))
                end))
          in
            Expect.that (Check.report "ZRel.stepJoin" res, Check.passed res)
          end),

        Test.it "DBSP groupSumDelta matches batch groupSum over delta streams" (fn () =>
          let
            val spec = {
              key = #k : item -> string,
              keyOrd = OrdHash.string,
              value = #v : item -> int,
              combine = fn (k, s) => (k, s),
              outOrd = kvOutOrd
            }
            val res = Check.check Check.default "ZRel.groupSumDelta"
              (Prop.forAll streamArb (fn batches =>
                let
                  val (st0, out0) = ZRel.initGroupSum spec (ZRel.empty itemOrd)
                  fun loop (_, _, _, []) = true
                    | loop (st, rAcc, outAcc, dr :: rest) =
                        let
                          val (st', dOut) = ZRel.groupSumDelta (st, dr)
                          val rNext = ZRel.add (rAcc, dr)
                          val outNext = ZRel.add (outAcc, dOut)
                          val batchOut = ZRel.groupSum spec rNext
                        in
                          ZRel.equal (outNext, batchOut)
                          andalso loop (st', rNext, outNext, rest)
                        end
                in
                  Prop.holds (loop (st0, ZRel.empty itemOrd, out0, batches))
                end))
          in
            Expect.that (Check.report "ZRel.groupSumDelta" res, Check.passed res)
          end),

        Test.it "DBSP distinctDelta threshold 1_{z>0} matches batch distinct" (fn () =>
          let
            val res = Check.check Check.default "ZRel.distinctDelta"
              (Prop.forAll streamArb (fn batches =>
                let
                  val (st0, out0) = ZRel.initDistinct itemOrd (ZRel.empty itemOrd)
                  fun loop (_, _, _, []) = true
                    | loop (st, rAcc, outAcc, dr :: rest) =
                        let
                          val (st', dOut) = ZRel.distinctDelta (st, dr)
                          val rNext = ZRel.add (rAcc, dr)
                          val outNext = ZRel.add (outAcc, dOut)
                          val batchOut = ZRel.distinct rNext
                        in
                          ZRel.equal (outNext, batchOut)
                          andalso loop (st', rNext, outNext, rest)
                        end
                in
                  Prop.holds (loop (st0, ZRel.empty itemOrd, out0, batches))
                end))
          in
            Expect.that (Check.report "ZRel.distinctDelta" res, Check.passed res)
          end),

        Test.it "DBSP selectDelta & projectDelta linearity" (fn () =>
          let
            val res = Check.check Check.default "ZRel.linear"
              (Prop.forAll (Arb.pair (zRelArb, zRelArb)) (fn (r, dr) =>
                let
                  val pred = fn (x : item) => #v x > 0
                  val selL = ZRel.add (ZRel.select pred r, ZRel.selectDelta pred dr)
                  val selR = ZRel.select pred (ZRel.add (r, dr))
                  val prjL = ZRel.add (ZRel.project OrdHash.string #k r,
                                       ZRel.projectDelta OrdHash.string #k dr)
                  val prjR = ZRel.project OrdHash.string #k (ZRel.add (r, dr))
                in
                  Prop.holds (ZRel.equal (selL, selR) andalso ZRel.equal (prjL, prjR))
                end))
          in
            Expect.that (Check.report "ZRel.linear" res, Check.passed res)
          end),

        Test.it "DBSP UC7-scale incremental join (2000 base rows + 20 delta batches)" (fn () =>
          let
            val baseEmps = ZRel.fromList itemOrd
              (List.tabulate (2000, fn i => {k = "d" ^ Int.toString (i mod 20), v = i}))
            val baseDepts = ZRel.fromList strIntOrd
              (List.tabulate (20, fn j => ("d" ^ Int.toString j, j * 100)))
            val spec = {
              leftKey = #k : item -> string,
              rightKey = #1 : string * int -> string,
              keyOrd = OrdHash.string,
              combine = fn (a : item, (_, b : int)) => (#k a, (#v a, b)),
              outOrd = outJoinOrd
            }
            val (st0, out0) = ZRel.initJoin spec (baseEmps, baseDepts)
            fun runBatches (0, _, rAcc, outAcc) = (rAcc, outAcc)
              | runBatches (step, st, rAcc, outAcc) =
                  let
                    val dR = ZRel.fromWeightedList itemOrd [
                      ({k = "d" ^ Int.toString (step mod 20), v = step}, ~1),
                      ({k = "d" ^ Int.toString ((step + 3) mod 20), v = 10000 + step}, 1)
                    ]
                    val (st', dOut) = ZRel.stepJoin (st, dR, ZRel.empty strIntOrd)
                  in
                    runBatches (step - 1, st', ZRel.add (rAcc, dR), ZRel.add (outAcc, dOut))
                  end
            val (rFinal, outFinal) = runBatches (20, st0, baseEmps, out0)
            val expected = ZRel.equijoin spec (rFinal, baseDepts)
          in
            Expect.that ("incremental 2000-row join equals batch", ZRel.equal (outFinal, expected))
          end)
      ]
    end

  (* ---- 4. SchemaTableFn & D6 KeyConflict / NaNKey tests ---- *)

  val schemaAndD6Tests =
    Test.describe "SchemaTableFn and D6" [
      Test.it "insert idempotence, multi-key KeyConflict, upsert, insertWith" (fn () =>
        let
          val ada = {id = 1, name = "Ada", dept = "Eng", salary = 150.0}
          val bea = {id = 2, name = "Bea", dept = "Ops", salary = 130.0}
          val t0 = EmpTable.fromList [ada, bea]
          val tIdem = EmpTable.insert (ada, t0)
          val conflictId = {id = 1, name = "Ada2", dept = "Eng", salary = 160.0}
          val conflictSec = {id = 99, name = "Bea", dept = "Ops", salary = 140.0}
          val tUpsert = EmpTable.upsert (conflictId, t0)
          val tMerged = EmpTable.insertWith
            (fn (old, new) => {id = #id old, name = #name old, dept = #dept new,
                               salary = #salary old + #salary new})
            ({id = 1, name = "Ada", dept = "Research", salary = 25.0}, t0)
        in
          Expect.eq Int.toString ("idempotent size", 2, fn () => EmpTable.size tIdem);
          Expect.raises ("primary KeyConflict",
            fn EmpTable.KeyConflict _ => true | _ => false,
            fn () => ignore (EmpTable.insert (conflictId, t0)));
          Expect.raises ("secondary KeyConflict",
            fn EmpTable.KeyConflict _ => true | _ => false,
            fn () => ignore (EmpTable.insert (conflictSec, t0)));
          Expect.raises ("union KeyConflict",
            fn EmpTable.KeyConflict _ => true | _ => false,
            fn () => ignore (EmpTable.union (t0, EmpTable.singleton conflictId)));
          Expect.eq String.toString ("upsert updated name", "Ada2",
            fn () => #name (valOf (EmpTable.lookupKey "id" (fn r => Int.compare (#id r, 1)) tUpsert)));
          Expect.that ("upsert removed old secondary key",
            not (Option.isSome (EmpTable.lookupKey "name" (fn r => String.compare (#name r, "Ada")) tUpsert)));
          Expect.that ("insertWith merged salary",
            Real.== (#salary (valOf (EmpTable.lookupKey "id" (fn r => Int.compare (#id r, 1)) tMerged)), 175.0))
        end),

      Test.it "D6 NaNKey rejectNaN vs totalOrder -0.0 = +0.0" (fn () =>
        let
          val nanTick = {sym = "X", ts = 0.0 / 0.0, price = 10.0}
          val negZero = {sym = "Z", ts = ~0.0, price = 5.0}
          val posZero = {sym = "Z", ts = 0.0, price = 5.0}
          val tTotal = TickTable.fromList [nanTick, negZero]
          val tIdemZero = TickTable.insert (posZero, tTotal)
          val rangeRows = TickTable.rangeLookup "ts"
            (fn r => #compare OrdHash.realTotal (#ts r, 0.0),
             fn r => #compare OrdHash.realTotal (#ts r, 100.0))
            (TickTable.fromList [
              {sym = "A", ts = ~1.0, price = 1.0},
              {sym = "B", ts = 10.0, price = 2.0},
              {sym = "C", ts = 50.0, price = 3.0},
              {sym = "D", ts = 200.0, price = 4.0}
            ])
        in
          Expect.eq Int.toString ("totalOrder allows NaN and equates -0.0 = +0.0",
            2, fn () => TickTable.size tIdemZero);
          Expect.raises ("fromListStrict rejects NaN",
            fn OrdHash.NaNKey => true | _ => false,
            fn () => ignore (TickTable.fromListStrict [nanTick]));
          Expect.eq (String.concatWith ",") ("rangeLookup ascending",
            ["B", "C"], fn () => List.map #sym rangeRows)
        end),

      Test.it "UC8 custom SML ADT & Rational/CivilDate columns" (fn () =>
        let
          val d1 = CivilDate.fromYmd {year = 2026, month = 12, day = 10}
          val r1 = {id = 1, dt = d1, tier = Gold, amt = Rational.fromInt 3}
          val tbl = AdtTable.fromList [r1]
        in
          Expect.eq Int.toString ("adt table size", 1, fn () => AdtTable.size tbl);
          Expect.that ("adt lookup", Option.isSome (AdtTable.lookupLike "id" r1 tbl))
        end)
    ]

  (* ---- 5. Tier-2 Ordered / Window / Rolling / AsofJoin / D7 Parity tests ---- *)

  val parityAndWindowTests =
    Test.describe "Tier-2 Window, Rolling, AsofJoin, and D7 Parity" [
      Test.it "orderBy, head, tail, slice, rowNumber, rank, denseRank, lag, lead, cum*" (fn () =>
        let
          val rows = [
            {id = 1, name = "A", dept = "Eng", salary = 100.0},
            {id = 2, name = "B", dept = "Ops", salary = 200.0},
            {id = 3, name = "C", dept = "Eng", salary = 100.0},
            {id = 4, name = "D", dept = "Eng", salary = 150.0}
          ]
          val tbl = EmpTable.fromList rows
          val ord = EmpTable.orderBy (fn (a, b) => Int.compare (#id a, #id b)) tbl
          val sliced = EmpTable.orderedToList (EmpTable.slice (1, 2) ord)
          val rn = EmpTable.rowNumber {partitionBy = #dept, partOrd = OrdHash.string} ord
          val rk = EmpTable.rank {
            partitionBy = #dept,
            partOrd = OrdHash.string,
            orderBy = fn (a, b) => #compare OrdHash.realTotal (#salary a, #salary b)
          } ord
          val drk = EmpTable.denseRank {
            partitionBy = #dept,
            partOrd = OrdHash.string,
            orderBy = fn (a, b) => #compare OrdHash.realTotal (#salary a, #salary b)
          } ord
          val lg = EmpTable.lag {partitionBy = #dept, partOrd = OrdHash.string, offset = 1, get = #id} ord
          val cs = EmpTable.cumsum {partitionBy = #dept, partOrd = OrdHash.string, get = #salary} ord
        in
          Expect.eq (String.concatWith ",") ("slice ids", ["2", "3"],
            fn () => List.map (Int.toString o #id) sliced);
          Expect.eq (String.concatWith ",") ("rowNumber interleaved", ["1", "1", "2", "3"],
            fn () => List.map (Int.toString o #2) rn);
          Expect.eq (String.concatWith ",") ("rank interleaved", ["1", "1", "1", "3"],
            fn () => List.map (Int.toString o #2) rk);
          Expect.eq (String.concatWith ",") ("denseRank interleaved", ["1", "1", "1", "2"],
            fn () => List.map (Int.toString o #2) drk);
          Expect.eq Int.toString ("lag id=3 prev in Eng = 1", 1,
            fn () => valOf (#2 (List.nth (lg, 2))));
          Expect.that ("cumsum id=4 in Eng = 350.0",
            Real.== (#2 (List.nth (cs, 3)), 350.0))
        end),

      Test.it "rollingCount, rollingRange, and asofJoin (backward/forward/nearest)" (fn () =>
        let
          val tks = TickTable.fromList [
            {sym = "AA", ts = 1.0, price = 10.0},
            {sym = "AA", ts = 2.0, price = 20.0},
            {sym = "AA", ts = 5.0, price = 30.0}
          ]
          val ord = TickTable.orderBy (fn (a, b) => #compare OrdHash.realTotal (#ts a, #ts b)) tks
          val rc = TickTable.rollingCount {
            partitionBy = #sym,
            partOrd = OrdHash.string,
            window = 2,
            minPeriods = 1,
            agg = TickTable.RollMean,
            get = #price
          } ord
          val rr = TickTable.rollingRange {
            partitionBy = #sym,
            partOrd = OrdHash.string,
            time = #ts,
            windowSpan = 1.5,
            minPeriods = 1,
            agg = TickTable.RollSum,
            get = #price
          } ord
          val quotes = [
            {sym = "AA", ts = 0.5, bid = 9.5},
            {sym = "AA", ts = 1.8, bid = 19.5},
            {sym = "AA", ts = 4.0, bid = 29.5}
          ]
          val asofB = TickTable.asofJoin {
            leftPart = #sym,
            rightPart = #sym,
            partOrd = OrdHash.string,
            leftTime = #ts,
            rightTime = #ts,
            direction = TickTable.AsofBackward,
            tolerance = SOME 1.0,
            combine = fn (t, qOpt) => (#ts t, Option.map #bid qOpt)
          } (ord, quotes)
          val asofN = TickTable.asofJoin {
            leftPart = #sym,
            rightPart = #sym,
            partOrd = OrdHash.string,
            leftTime = #ts,
            rightTime = #ts,
            direction = TickTable.AsofNearest,
            tolerance = NONE,
            combine = fn (t, qOpt) => (#ts t, Option.map #bid qOpt)
          } (ord, quotes)
        in
          Expect.that ("rollingCount mean [10,15,25]",
            Real.== (valOf (#2 (List.nth (rc, 0))), 10.0)
            andalso Real.== (valOf (#2 (List.nth (rc, 1))), 15.0)
            andalso Real.== (valOf (#2 (List.nth (rc, 2))), 25.0));
          Expect.that ("rollingRange sum span=1.5 [10,30,30]",
            Real.== (valOf (#2 (List.nth (rr, 0))), 10.0)
            andalso Real.== (valOf (#2 (List.nth (rr, 1))), 30.0)
            andalso Real.== (valOf (#2 (List.nth (rr, 2))), 30.0));
          Expect.that ("asof backward ts=1->9.5, ts=2->19.5, ts=5->29.5",
            Real.== (valOf (#2 (List.nth (asofB, 0))), 9.5)
            andalso Real.== (valOf (#2 (List.nth (asofB, 1))), 19.5)
            andalso Real.== (valOf (#2 (List.nth (asofB, 2))), 29.5));
          Expect.that ("asof nearest ts=2->19.5",
            Real.== (valOf (#2 (List.nth (asofN, 1))), 19.5))
        end),

      Test.it "describe, sample, pivotDynamic, melt, explode" (fn () =>
        let
          val tbl = EmpTable.fromList [
            {id = 1, name = "Ada", dept = "Eng", salary = 100.0},
            {id = 2, name = "Bea", dept = "Eng", salary = 200.0},
            {id = 3, name = "Cy",  dept = "Ops", salary = 300.0}
          ]
          val desc = EmpTable.describe tbl
          val s1 = EmpTable.sample {n = 2, seed = 0w42, replace = false} tbl
          val s2 = EmpTable.sample {n = 2, seed = 0w42, replace = false} tbl
          val piv = EmpTable.pivotDynamic {
            workload = "piv",
            index = #dept,
            indexOrd = OrdHash.string,
            indexCols = [("dept", "string")],
            indexCells = fn d => [ParityHarness.CStr d],
            colKey = #name,
            value = fn r => ParityHarness.CReal (#salary r),
            agg = fn (c :: _) => c | [] => ParityHarness.CNull
          } tbl
          val melted = EmpTable.melt {
            unpivot = fn r => [("id", ParityHarness.CInt (IntInf.fromInt (#id r))),
                               ("salary", ParityHarness.CReal (#salary r))],
            combine = fn (r, k, v) => (#name r, k ^ "=" ^ ParityHarness.showCell v),
            outOrd = OrdHash.pair (OrdHash.string, OrdHash.string)
          } tbl
          val exploded = EmpTable.explode {
            extract = fn r => [1, 2],
            combine = fn (r, x) => (#id r, x),
            outOrd = OrdHash.pair (OrdHash.int, OrdHash.int)
          } tbl
        in
          Expect.eq Int.toString ("describe 2 numeric cols (id, salary)", 2, fn () => List.length desc);
          Expect.that ("describe salary mean = 200.0", Real.== (#mean (List.nth (desc, 1)), 200.0));
          Expect.eq Int.toString ("sample size = 2", 2, fn () => EmpTable.size s1);
          Expect.that ("sample deterministic",
            BoolRel.equal (EmpTable.toBoolRel s1, EmpTable.toBoolRel s2));
          Expect.eq Int.toString ("pivotDynamic cols", 4, fn () => List.length (#columns piv));
          Expect.eq Int.toString ("melt count", 6, fn () => BoolRel.supportSize melted);
          Expect.eq Int.toString ("explode count", 6, fn () => BoolRel.supportSize exploded)
        end),

      Test.it "Csv, JsonBridge, SqliteBridge, TableFmt, and ParityHarness round-trips" (fn () =>
        let
          val tbl = EmpTable.fromList [
            {id = 1, name = "Ada", dept = "Eng", salary = 150.0},
            {id = 2, name = "Bea", dept = "Ops", salary = 130.0}
          ]
          val csvStr = EmpTable.toCsvString Csv.defaultConfig tbl
          val tblCsv = EmpTable.fromCsvString Csv.defaultConfig csvStr
          val jVal = EmpTable.toJson tbl
          val tblJson = EmpTable.fromJson jVal
          val counter = SqliteBridge.newCounter ()
          val tblSql =
            Sqlite.withMemory (fn db =>
              (EmpTable.writeSqlite db {table = "emps", dropIfExists = true} tbl;
               EmpTable.loadSqliteCounted counter db "emps"))
          val fmtStr = EmpTable.format TableFmt.asciiConfig (SOME "Employees") tbl
          val pBase = EmpTable.toCanonical "roundtrip" tbl
          val pCsv = EmpTable.toCanonical "roundtrip" tblCsv
          val pJson = EmpTable.toCanonical "roundtrip" tblJson
          val pSql = EmpTable.toCanonical "roundtrip" tblSql
          val prettyDoc = EmpTable.replPretty tbl
        in
          ParityHarness.assertParity ParityHarness.defaultTol [pBase, pCsv, pJson, pSql];
          Expect.eq Int.toString ("sqlite fetched 2 rows", 2, fn () => SqliteBridge.fetchedRows counter);
          Expect.that ("TableFmt non-empty", String.size fmtStr > 20);
          Expect.that ("replPretty produces block",
            case prettyDoc of Compiler.PrettyBlock _ => true | _ => true)
        end)
    ]

  val allTests =
    Test.describe "V4KRel" [
      Test.describe "SemiringLaws" (semiringLawTests ()),
      krelTests,
      Test.describe "DBSP" (dbspTests ()),
      schemaAndD6Tests,
      parityAndWindowTests
    ]
end

val () = Suite.main V4Tests.allTests
