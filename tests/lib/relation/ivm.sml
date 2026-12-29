(* libraries: test/unit collections relation *)
(* Black-box unit and regression tests for `RelIvm`, `KRelFn`, built-in
   semirings, generic DBSP Z-set incremental operators, and unboxed
   `IntJoinSum` views. *)
structure RelIvmSuite =
struct
  val check = Expect.that

  fun vecToList v = Vector.foldr (op ::) [] v

  fun realApprox (a : real, b : real) : bool =
    Real.abs (a - b) <= 1.0e~9

  val pairIntOrd : (int * int) OrdHash.t =
    OrdHash.pair (OrdHash.int, OrdHash.int)

  val pairIntStrOrd : (int * string) OrdHash.t =
    OrdHash.pair (OrdHash.int, OrdHash.string)

  val pairIntRealOrd : (int * real) OrdHash.t =
    OrdHash.pair (OrdHash.int, OrdHash.realTotal)

  val tripleIntStrOrd : (int * string * string) OrdHash.t =
    OrdHash.triple (OrdHash.int, OrdHash.string, OrdHash.string)

  fun checkSemiringLaws (name : string,
                         zero : 'w, one : 'w, isZero : 'w -> bool,
                         add : 'w * 'w -> 'w, mul : 'w * 'w -> 'w,
                         equal : 'w * 'w -> bool, show : 'w -> string,
                         samples : 'w list) =
    let
      val allVals = zero :: one :: samples
    in
      check (name ^ " isZero zero", isZero zero);
      check (name ^ " not (isZero one)", not (isZero one));
      check (name ^ " show non-empty", String.size (show zero) > 0 andalso String.size (show one) > 0);
      List.app (fn a => (
        check (name ^ " add(a, zero) = a", equal (add (a, zero), a));
        check (name ^ " add(zero, a) = a", equal (add (zero, a), a));
        check (name ^ " mul(a, one) = a", equal (mul (a, one), a));
        check (name ^ " mul(one, a) = a", equal (mul (one, a), a));
        check (name ^ " mul(a, zero) = zero", equal (mul (a, zero), zero));
        check (name ^ " mul(zero, a) = zero", equal (mul (zero, a), zero));
        List.app (fn b => (
          check (name ^ " add commutative", equal (add (a, b), add (b, a)));
          check (name ^ " mul commutative", equal (mul (a, b), mul (b, a)));
          List.app (fn c => (
            check (name ^ " add associative", equal (add (add (a, b), c), add (a, add (b, c))));
            check (name ^ " mul associative", equal (mul (mul (a, b), c), mul (a, mul (b, c))));
            check (name ^ " mul distributes over add",
              equal (mul (a, add (b, c)), add (mul (a, b), mul (a, c))))
          )) allVals
        )) allVals
      )) allVals
    end

  structure BoolRel = KRelFn (RelIvm.BoolSemiring)
  structure NatRel = KRelFn (RelIvm.NatSemiring)
  structure ZRelK = KRelFn (RelIvm.ZSemiring)
  structure TropRel = KRelFn (RelIvm.TropicalSemiring)
  structure WhyRel = KRelFn (RelIvm.WhySemiring)

  (* Custom Viterbi-style semiring (max, *, 0.0, 1.0) to verify KRelFn functor *)
  structure ViterbiSemiring : SEMIRING where type w = real =
  struct
    type w = real
    val zero = 0.0
    val one = 1.0
    fun isZero x = Real.== (x, 0.0)
    fun add (a : real, b : real) = if a >= b then a else b
    fun mul (a : real, b : real) = a * b
    fun equal (a : real, b : real) = Real.abs (a - b) <= 1.0e~12
    val show = Real.toString
  end
  structure VitRel = KRelFn (ViterbiSemiring)

  fun testSemiringsAndKRel () =
    let
      val () = checkSemiringLaws ("BoolSemiring",
        RelIvm.BoolSemiring.zero, RelIvm.BoolSemiring.one, RelIvm.BoolSemiring.isZero,
        RelIvm.BoolSemiring.add, RelIvm.BoolSemiring.mul, RelIvm.BoolSemiring.equal,
        RelIvm.BoolSemiring.show, [true, false])
      val () = checkSemiringLaws ("NatSemiring",
        RelIvm.NatSemiring.zero, RelIvm.NatSemiring.one, RelIvm.NatSemiring.isZero,
        RelIvm.NatSemiring.add, RelIvm.NatSemiring.mul, RelIvm.NatSemiring.equal,
        RelIvm.NatSemiring.show, [2, 3, 5])
      val () = checkSemiringLaws ("ZSemiring",
        RelIvm.ZSemiring.zero, RelIvm.ZSemiring.one, RelIvm.ZSemiring.isZero,
        RelIvm.ZSemiring.add, RelIvm.ZSemiring.mul, RelIvm.ZSemiring.equal,
        RelIvm.ZSemiring.show, [~3, ~1, 2, 4])
      val () = checkSemiringLaws ("TropicalSemiring",
        RelIvm.TropicalSemiring.zero, RelIvm.TropicalSemiring.one, RelIvm.TropicalSemiring.isZero,
        RelIvm.TropicalSemiring.add, RelIvm.TropicalSemiring.mul, RelIvm.TropicalSemiring.equal,
        RelIvm.TropicalSemiring.show, [RelIvm.TropicalSemiring.add (RelIvm.TropicalSemiring.one, RelIvm.TropicalSemiring.one)])
      val () = checkSemiringLaws ("WhySemiring",
        RelIvm.WhySemiring.zero, RelIvm.WhySemiring.one, RelIvm.WhySemiring.isZero,
        RelIvm.WhySemiring.add, RelIvm.WhySemiring.mul, RelIvm.WhySemiring.equal,
        RelIvm.WhySemiring.show, [RelIvm.WhySemiring.add (RelIvm.WhySemiring.one, RelIvm.WhySemiring.one)])

      (* KRelFn Bool: deduplicated sets *)
      val b1 = BoolRel.fromList OrdHash.int [1, 1, 2, 3]
      val b2 = BoolRel.fromWeightedList OrdHash.int [(2, false), (3, true), (4, true)]
      val bSum = BoolRel.add (b1, b2)
      val () = check ("BoolRel support deduplicates", BoolRel.support bSum = [1, 2, 3, 4])
      val () = Expect.eq Int.toString ("BoolRel size", 4, fn () => BoolRel.size bSum)
      val () = check ("BoolRel weight present/absent",
        BoolRel.weight bSum 2 = true andalso BoolRel.weight bSum 99 = false)

      (* KRelFn Nat: bag multiplicities across project & equijoin *)
      val nL = NatRel.fromList pairIntStrOrd [(1, "a"), (1, "a"), (2, "b")]
      val nR = NatRel.fromList pairIntStrOrd [(1, "x"), (1, "y"), (2, "z"), (2, "z")]
      val nJ =
        NatRel.equijoin
          {leftKey = #1, rightKey = #1, keyOrd = OrdHash.int,
           combine = fn ((k, ls), (_, rs)) => (k, ls, rs),
           outOrd = tripleIntStrOrd}
          (nL, nR)
      val nProj = NatRel.project OrdHash.int #1 nJ
      (* k=1: 2 * (1 + 1) = 4; k=2: 1 * 2 = 2 *)
      val () = check ("NatRel equijoin+project multiplicities",
        NatRel.toWeightedList nProj = [(1, 4), (2, 2)])
      val nSel = NatRel.select (fn (k, _) => k = 1) nL
      val () = check ("NatRel select preserves weight", NatRel.toWeightedList nSel = [((1, "a"), 2)])

      (* KRelFn Z: zero pruning *)
      val zA = ZRelK.fromWeightedList OrdHash.int [(1, 2), (2, ~3), (3, 0)]
      val zB = ZRelK.fromWeightedList OrdHash.int [(1, ~2), (2, 5)]
      val zSum = ZRelK.add (zA, zB)
      val () = check ("ZRelK cancels 1 and prunes 0",
        ZRelK.toWeightedList zSum = [(2, 2)] andalso ZRelK.size zSum = 1)
      val () = check ("ZRelK empty", ZRelK.size (ZRelK.empty OrdHash.int) = 0)

      (* Tropical & Why KRelFn *)
      val tA = TropRel.fromList pairIntStrOrd [(1, "u"), (1, "u"), (2, "v")]
      val tB = TropRel.fromList pairIntStrOrd [(1, "w")]
      val tJ =
        TropRel.equijoin
          {leftKey = #1, rightKey = #1, keyOrd = OrdHash.int,
           combine = fn ((k, a), (_, b)) => (k, a, b),
           outOrd = tripleIntStrOrd}
          (tA, tB)
      val () = Expect.eq Int.toString ("TropRel join size", 1, fn () => TropRel.size tJ)
      val () = check ("TropRel weight is one",
        RelIvm.TropicalSemiring.equal (TropRel.weight tJ (1, "u", "w"), RelIvm.TropicalSemiring.one))

      val wA = WhyRel.fromList OrdHash.int [1, 2]
      val wB = WhyRel.fromList OrdHash.int [2, 3]
      val wSum = WhyRel.add (wA, wB)
      val () = check ("WhyRel support", WhyRel.support wSum = [1, 2, 3])

      (* Custom Viterbi KRelFn *)
      val vL = VitRel.fromWeightedList OrdHash.int [(1, 0.5), (2, 0.8), (1, 0.9)]
      val vR = VitRel.fromWeightedList OrdHash.int [(1, 0.4), (2, 0.5)]
      val vJ =
        VitRel.equijoin
          {leftKey = fn x => x, rightKey = fn x => x, keyOrd = OrdHash.int,
           combine = fn (a, _) => a, outOrd = OrdHash.int}
          (vL, vR)
    in
      check ("Viterbi max(0.5,0.9)*0.4 = 0.36, 0.8*0.5 = 0.40",
        ViterbiSemiring.equal (VitRel.weight vJ 1, 0.36)
        andalso ViterbiSemiring.equal (VitRel.weight vJ 2, 0.40))
    end

  fun testGenericZSetOperators () =
    let
      val e = RelIvm.empty OrdHash.int
      val r1 = RelIvm.fromList OrdHash.int [1, 2, 2, 3]
      val r2 = RelIvm.fromWeightedList OrdHash.int [(2, ~1), (3, ~1), (4, 2), (5, ~2)]
      val sum12 = RelIvm.add (r1, r2)
      val diff11 = RelIvm.sub (r1, r1)
      val neg1 = RelIvm.neg r1
    in
      check ("empty toWeightedList = []", List.null (RelIvm.toWeightedList e));
      check ("fromList weights", RelIvm.toWeightedList r1 = [(1, 1), (2, 2), (3, 1)]);
      check ("add cancels 3 and adjusts 2",
        RelIvm.toWeightedList sum12 = [(1, 1), (2, 1), (4, 2), (5, ~2)]);
      check ("support excludes negative/zero weights",
        RelIvm.support sum12 = [1, 2, 4]);
      Expect.eq Int.toString ("weight absent is 0", 0, fn () => RelIvm.weight sum12 3);
      Expect.eq Int.toString ("weight negative preserved", ~2, fn () => RelIvm.weight sum12 5);
      check ("sub(r1, r1) = empty", List.null (RelIvm.toWeightedList diff11));
      check ("add(r1, neg r1) = empty",
        List.null (RelIvm.toWeightedList (RelIvm.add (r1, neg1))));

      let
        (* Linearity of select & project *)
        val pred = fn x => x mod 2 = 0
        val lhsSel = RelIvm.select pred (RelIvm.add (r1, r2))
        val rhsSel = RelIvm.add (RelIvm.select pred r1, RelIvm.select pred r2)
        val projFn = fn x => x mod 2
        val lhsProj = RelIvm.project OrdHash.int projFn (RelIvm.add (r1, r2))
        val rhsProj = RelIvm.add (RelIvm.project OrdHash.int projFn r1, RelIvm.project OrdHash.int projFn r2)
      in
        check ("select linearity", RelIvm.toWeightedList lhsSel = RelIvm.toWeightedList rhsSel);
        check ("project linearity", RelIvm.toWeightedList lhsProj = RelIvm.toWeightedList rhsProj);
        (* distinct threshold w > 0 -> 1 | _ -> 0 *)
        check ("distinct threshold",
          RelIvm.toWeightedList (RelIvm.distinct sum12) = [(1, 1), (2, 1), (4, 1)])
      end
    end

  fun testIncrementalJoinAndGroupSumAndDistinct () =
    let
      (* Reference non-incremental evaluators *)
      fun refJoin (r : (int * string) RelIvm.zrel, s : (int * string) RelIvm.zrel) =
        let
          val rw = RelIvm.toWeightedList r
          val sw = RelIvm.toWeightedList s
          val pairs =
            List.foldl (fn (((kr, lr), wr), acc) =>
              List.foldl (fn (((ks, ls), ws), acc2) =>
                if kr = ks then ((kr, lr, ls), wr * ws) :: acc2 else acc2)
                acc sw) [] rw
        in
          RelIvm.fromWeightedList tripleIntStrOrd pairs
        end

      fun refGroupSum (r : (int * int) RelIvm.zrel) =
        let
          val tbl : int IntTable.table = IntTable.new 16
          val keysRef = ref ([] : int list)
          val () =
            List.app (fn ((k, v), w) =>
              case IntTable.find (tbl, k) of
                SOME p => IntTable.insert (tbl, k, p + v * w)
              | NONE => (keysRef := k :: !keysRef; IntTable.insert (tbl, k, v * w)))
              (RelIvm.toWeightedList r)
          val items =
            List.foldl (fn (k, acc) =>
              let val sumV = IntTable.lookup (tbl, k)
              in if sumV <> 0 then ((k, sumV), 1) :: acc else acc end) [] (!keysRef)
        in
          RelIvm.fromWeightedList pairIntOrd items
        end

      fun refGroupSumReal (r : (int * real) RelIvm.zrel) =
        let
          val tbl : real IntTable.table = IntTable.new 16
          val keysRef = ref ([] : int list)
          val () =
            List.app (fn ((k, v), w) =>
              case IntTable.find (tbl, k) of
                SOME p => IntTable.insert (tbl, k, p + v * Real.fromInt w)
              | NONE => (keysRef := k :: !keysRef; IntTable.insert (tbl, k, v * Real.fromInt w)))
              (RelIvm.toWeightedList r)
          val items =
            List.foldl (fn (k, acc) =>
              let val sumV = IntTable.lookup (tbl, k)
              in if not (Real.== (sumV, 0.0)) then ((k, sumV), 1) :: acc else acc end) [] (!keysRef)
        in
          RelIvm.fromWeightedList pairIntRealOrd items
        end

      (* 1. initJoin / stepJoin across 3 delta rounds *)
      val r0 = RelIvm.fromList pairIntStrOrd [(1, "a"), (2, "b")]
      val s0 = RelIvm.fromList pairIntStrOrd [(1, "x"), (1, "y")]
      val (jst0, jOut0) =
        RelIvm.initJoin
          {leftKey = #1, rightKey = #1, keyOrd = OrdHash.int,
           combine = fn ((k, a), (_, b)) => (k, a, b),
           outOrd = tripleIntStrOrd}
          (r0, s0)
      val () = check ("initJoin matches reference",
        RelIvm.toWeightedList jOut0 = RelIvm.toWeightedList (refJoin (r0, s0)))

      val dR1 = RelIvm.fromWeightedList pairIntStrOrd [((1, "a2"), 1), ((2, "b"), ~1), ((3, "c"), 1)]
      val dS1 = RelIvm.fromWeightedList pairIntStrOrd [((1, "x"), ~1), ((3, "z"), 2)]
      val r1 = RelIvm.add (r0, dR1)
      val s1 = RelIvm.add (s0, dS1)
      val (jst1, dJ1) = RelIvm.stepJoin (jst0, dR1, dS1)
      val jOut1 = RelIvm.add (jOut0, dJ1)
      val () = check ("stepJoin round 1 parity",
        RelIvm.toWeightedList jOut1 = RelIvm.toWeightedList (refJoin (r1, s1)))

      val dR2 = RelIvm.fromWeightedList pairIntStrOrd [((1, "a"), ~1), ((1, "a2"), ~1)]
      val dS2 = RelIvm.empty pairIntStrOrd
      val r2 = RelIvm.add (r1, dR2)
      val (jst2, dJ2) = RelIvm.stepJoin (jst1, dR2, dS2)
      val jOut2 = RelIvm.add (jOut1, dJ2)
      val () = check ("stepJoin round 2 parity",
        RelIvm.toWeightedList jOut2 = RelIvm.toWeightedList (refJoin (r2, s1)))
      val _ = jst2

      (* 2. initGroupSum / stepGroupSum *)
      val g0 = RelIvm.fromList pairIntOrd [(1, 10), (1, 20), (2, 5)]
      val (gst0, gOut0) =
        RelIvm.initGroupSum
          {key = #1, keyOrd = OrdHash.int, value = #2,
           combine = fn (k, s) => (k, s), outOrd = pairIntOrd}
          g0
      val () = check ("initGroupSum parity",
        RelIvm.toWeightedList gOut0 = RelIvm.toWeightedList (refGroupSum g0))
      val dg1 = RelIvm.fromWeightedList pairIntOrd [((1, 20), ~1), ((2, 5), ~1), ((3, 7), 2)]
      val g1 = RelIvm.add (g0, dg1)
      val (gst1, dG1) = RelIvm.stepGroupSum (gst0, dg1)
      val gOut1 = RelIvm.add (gOut0, dG1)
      val () = check ("stepGroupSum parity (incl group 2 deletion)",
        RelIvm.toWeightedList gOut1 = RelIvm.toWeightedList (refGroupSum g1))
      val _ = gst1

      (* 3. initGroupSumReal / stepGroupSumReal *)
      val () =
        let
          fun zRealEq (a : ((int * real) * int) list, b : ((int * real) * int) list) =
            List.length a = List.length b
            andalso ListPair.all (fn (((k1, v1), w1), ((k2, v2), w2)) =>
              k1 = k2 andalso realApprox (v1, v2) andalso w1 = w2) (a, b)
          val gr0 = RelIvm.fromList pairIntRealOrd [(1, 1.5), (2, 2.25)]
          val (grst0, grOut0) =
            RelIvm.initGroupSumReal
              {key = #1, keyOrd = OrdHash.int, value = #2,
               combine = fn (k, s) => (k, s), outOrd = pairIntRealOrd}
              gr0
          val () = check ("initGroupSumReal parity",
            zRealEq (RelIvm.toWeightedList grOut0, RelIvm.toWeightedList (refGroupSumReal gr0)))
          val dgr1 = RelIvm.fromWeightedList pairIntRealOrd [((1, 2.5), 1), ((2, 2.25), ~1)]
          val gr1 = RelIvm.add (gr0, dgr1)
          val (grst1, dGr1) = RelIvm.stepGroupSumReal (grst0, dgr1)
          val grOut1 = RelIvm.add (grOut0, dGr1)
          val () = check ("stepGroupSumReal parity",
            zRealEq (RelIvm.toWeightedList grOut1, RelIvm.toWeightedList (refGroupSumReal gr1)))
          val _ = grst1
        in
          ()
        end

      (* 4. initDistinct / stepDistinct *)
      val dz0 = RelIvm.fromList OrdHash.int [1, 1, 2]
      val (dst0, dOut0) = RelIvm.initDistinct OrdHash.int dz0
      val () = check ("initDistinct parity",
        RelIvm.toWeightedList dOut0 = RelIvm.toWeightedList (RelIvm.distinct dz0))

      (* Remove one copy of 1 (still positive), remove 2 (hits 0), add 3 (new) *)
      val dd1 = RelIvm.fromWeightedList OrdHash.int [(1, ~1), (2, ~1), (3, 2)]
      val dz1 = RelIvm.add (dz0, dd1)
      val (dst1, dD1) = RelIvm.stepDistinct (dst0, dd1)
      val dOut1 = RelIvm.add (dOut0, dD1)
      val () = check ("stepDistinct round 1 parity",
        RelIvm.toWeightedList dOut1 = RelIvm.toWeightedList (RelIvm.distinct dz1))

      (* Push 1 negative, revive 2 *)
      val dd2 = RelIvm.fromWeightedList OrdHash.int [(1, ~3), (2, 1)]
      val dz2 = RelIvm.add (dz1, dd2)
      val (_, dD2) = RelIvm.stepDistinct (dst1, dd2)
      val dOut2 = RelIvm.add (dOut1, dD2)
    in
      check ("stepDistinct round 2 parity (negative crossing)",
        RelIvm.toWeightedList dOut2 = RelIvm.toWeightedList (RelIvm.distinct dz2))
    end

  fun testIntJoinSum () =
    let
      val cLk = RelCol.int "lk"
      val cLv = RelCol.real "lv"
      val cRk = RelCol.int "rk"
      val cRg = RelCol.int "rg"
      val cGrp = RelCol.int "grp"
      val cSum = RelCol.real "sum"

      fun mkLeft pairs =
        Rel.fromColumns
          [RelCol.fromList cLk (List.map #1 pairs),
           RelCol.fromList cLv (List.map #2 pairs)]
      fun mkRight pairs =
        Rel.fromColumns
          [RelCol.fromList cRk (List.map #1 pairs),
           RelCol.fromList cRg (List.map #2 pairs)]

      fun fullRecompute (lPairs, rPairs) : (int * real) list =
        let
          val lRel = mkLeft lPairs
          val rRel = mkRight rPairs
          val joined =
            if Rel.isEmpty lRel orelse Rel.isEmpty rRel then []
            else
              let
                val j = Rel.equijoinOn [("lk", "rk")] (lRel, rRel)
                val g = Rel.groupBy [RelCol.any cRg] [RelExpr.Agg.sum (cSum, cLv)] j
                val gs = vecToList (Rel.getCol cRg g)
                val ss = vecToList (Rel.getCol cSum g)
              in
                ListPair.zip (gs, ss)
              end
        in
          ListSort.sort (fn ((g1, _), (g2, _)) => Int.compare (g1, g2)) joined
        end

      fun snapshotPairs view : (int * real) list =
        let
          val r = RelIvm.snapshotIntJoinSum {groupCol = cGrp, sumCol = cSum} view
          val gs = vecToList (Rel.getCol cGrp r)
          val ss = vecToList (Rel.getCol cSum r)
        in
          ListSort.sort (fn ((g1, _), (g2, _)) => Int.compare (g1, g2)) (ListPair.zip (gs, ss))
        end

      fun pairsEq (a : (int * real) list, b : (int * real) list) : bool =
        List.length a = List.length b
        andalso ListPair.all (fn ((g1, s1), (g2, s2)) => g1 = g2 andalso realApprox (s1, s2)) (a, b)

      val l0 = [(1, 10.0), (1, 5.0), (2, 20.0), (3, 7.5)]
      val r0 = [(1, 100), (1, 200), (2, 100), (4, 300)]
      val (v0, initPairs) =
        RelIvm.initIntJoinSum {leftKey = cLk, leftVal = cLv, rightKey = cRk, rightGroup = cRg}
          (mkLeft l0, mkRight r0)
      val exp0 = fullRecompute (l0, r0)
      val () = check ("initIntJoinSum matches full recompute", pairsEq (initPairs, exp0))
      val () = check ("snapshotIntJoinSum v0 matches", pairsEq (snapshotPairs v0, exp0))

      (* Step 1 (Branch A): delete all matches for group 200 (right (1, 200)), add zero-sum pair in group 400 *)
      val lIns1 = [(4, 5.0), (4, ~5.0)]
      val lDel1 = []
      val rIns1 = [(4, 400)]
      val rDel1 = [(1, 200)]
      val (v1, d1) =
        RelIvm.stepIntJoinSum (v0, mkLeft lIns1, mkLeft lDel1, mkRight rIns1, mkRight rDel1)
      val lState1 = l0 @ lIns1
      val rState1 = [(1, 100), (2, 100), (4, 300), (4, 400)]
      val exp1 = fullRecompute (lState1, rState1)
      val () = check ("stepIntJoinSum v1 pruned 200 and kept zero-sum positive-count 400",
        pairsEq (snapshotPairs v1, exp1)
        andalso not (List.exists (fn (g, _) => g = 200) (snapshotPairs v1))
        andalso List.exists (fn (g, s) => g = 400 andalso realApprox (s, 0.0)) (snapshotPairs v1))
      val () = check ("stepIntJoinSum v1 delta contains group 200 = ~15.0",
        List.exists (fn (g, ds) => g = 200 andalso realApprox (ds, ~15.0)) d1)

      (* Step 2 (Branch A2): delete (4, 5.0) and (4, ~5.0) so group 300 & 400 drop to count=0 and sum=0.0 -> pruned *)
      val (v2, _) =
        RelIvm.stepIntJoinSum (v1, mkLeft [], mkLeft [(4, 5.0), (4, ~5.0)], mkRight [], mkRight [])
      val lState2 = l0
      val exp2 = fullRecompute (lState2, rState1)
      val () = check ("stepIntJoinSum v2 pruned groups 300 & 400 when count=0, sum=0.0",
        pairsEq (snapshotPairs v2, exp2)
        andalso not (List.exists (fn (g, _) => g = 300 orelse g = 400) (snapshotPairs v2)))

      (* Branch B from v0 directly (tests persistent undo-log rerooting) *)
      val (vBranchB, _) =
        RelIvm.stepIntJoinSum (v0, mkLeft [(3, 2.5)], mkLeft [(2, 20.0)], mkRight [(3, 500)], mkRight [])
      val lStateB = [(1, 10.0), (1, 5.0), (3, 7.5), (3, 2.5)]
      val rStateB = [(1, 100), (1, 200), (4, 300), (3, 500)]
      val expB = fullRecompute (lStateB, rStateB)
    in
      check ("branch B matches full recompute", pairsEq (snapshotPairs vBranchB, expB));
      check ("branching preserved v0 snapshot", pairsEq (snapshotPairs v0, exp0));
      check ("branching preserved v1 snapshot", pairsEq (snapshotPairs v1, exp1));
      check ("branching preserved v2 snapshot", pairsEq (snapshotPairs v2, exp2))
    end

  fun testFloatRetractionAndDeepReroot () =
    let
      val cLk = RelCol.int "lk"
      val cLv = RelCol.real "lv"
      val cRk = RelCol.int "rk"
      val cRg = RelCol.int "rg"
      val cGrp = RelCol.int "grp"
      val cSum = RelCol.real "sum"

      fun mkLeft pairs =
        Rel.fromColumns
          [RelCol.fromList cLk (List.map #1 pairs),
           RelCol.fromList cLv (List.map #2 pairs)]
      fun mkRight pairs =
        Rel.fromColumns
          [RelCol.fromList cRk (List.map #1 pairs),
           RelCol.fromList cRg (List.map #2 pairs)]
      val emptyL = mkLeft []
      val emptyR = mkRight []

      (* 1. Float cancellation residual (0.1 + 0.2 + 0.3 - 0.3 - 0.2 - 0.1 = 2.77e-17) must prune slot cleanly *)
      val (v0, _) =
        RelIvm.initIntJoinSum {leftKey = cLk, leftVal = cLv, rightKey = cRk, rightGroup = cRg}
          (mkLeft [(1, 0.1), (1, 0.2), (1, 0.3)], mkRight [(1, 10)])
      val (v1, _) =
        RelIvm.stepIntJoinSum (v0, emptyL, mkLeft [(1, 0.3), (1, 0.2), (1, 0.1)], emptyR, emptyR)
      val snap1 = RelIvm.snapshotIntJoinSum {groupCol = cGrp, sumCol = cSum} v1
      val (v2, d2) =
        RelIvm.stepIntJoinSum (v1, emptyL, emptyL, mkRight [(1, 20)], emptyR)
      val (v3, _) =
        RelIvm.stepIntJoinSum (v2, mkLeft [(1, 1.0)], emptyL, emptyR, emptyR)
      val snap3 = RelIvm.snapshotIntJoinSum {groupCol = cGrp, sumCol = cSum} v3
      val () = (
        Expect.eq Int.toString ("pruned after float residual retraction", 0, fn () => Rel.nrows snap1);
        check ("no phantom delta when right row joins retracted key", List.null d2);
        check ("re-insert after float retraction yields exact 1.0",
               List.all (fn x => Real.== (x, 1.0)) (vecToList (Rel.getCol cSum snap3)))
      )

      (* 2. +inf insert then +inf delete (+inf - +inf = NaN) must prune and not poison future rows *)
      val (vi0, _) =
        RelIvm.initIntJoinSum {leftKey = cLk, leftVal = cLv, rightKey = cRk, rightGroup = cRg}
          (mkLeft [(1, Real.posInf)], mkRight [(1, 10)])
      val (vi1, _) =
        RelIvm.stepIntJoinSum (vi0, emptyL, mkLeft [(1, Real.posInf)], emptyR, emptyR)
      val (vi2, _) =
        RelIvm.stepIntJoinSum (vi1, mkLeft [(1, 5.0)], emptyL, emptyR, emptyR)
      val snapi2 = RelIvm.snapshotIntJoinSum {groupCol = cGrp, sumCol = cSum} vi2
      val () =
        check ("+inf retraction does not poison subsequent finite insert",
               Rel.nrows snapi2 = 1 andalso Real.== (Vector.sub (Rel.getCol cSum snapi2, 0), 5.0))

      (* 3. Iterative reroot across a deep 3000-step chain *)
      val (vc0, _) =
        RelIvm.initIntJoinSum {leftKey = cLk, leftVal = cLv, rightKey = cRk, rightGroup = cRg}
          (mkLeft [(1, 1.0)], mkRight [(1, 100)])
      fun stepChain (0, v) = v
        | stepChain (k, v) =
            let val (v', _) = RelIvm.stepIntJoinSum (v, mkLeft [(1, 1.0)], emptyL, emptyR, emptyR)
            in stepChain (k - 1, v') end
      val vcEnd = stepChain (3000, vc0)
      val snapEnd = RelIvm.snapshotIntJoinSum {groupCol = cGrp, sumCol = cSum} vcEnd
      val snapStart = RelIvm.snapshotIntJoinSum {groupCol = cGrp, sumCol = cSum} vc0
      val snapEndAgain = RelIvm.snapshotIntJoinSum {groupCol = cGrp, sumCol = cSum} vcEnd
    in
      check ("deep chain end sum = 3001.0",
             realApprox (Vector.sub (Rel.getCol cSum snapEnd, 0), 3001.0));
      check ("deep reroot back to v0 restores sum = 1.0",
             realApprox (Vector.sub (Rel.getCol cSum snapStart, 0), 1.0));
      check ("deep reroot forward to v3000 restores sum = 3001.0",
             realApprox (Vector.sub (Rel.getCol cSum snapEndAgain, 0), 3001.0))
    end

  val tests =
    Test.describe "relation/ivm"
      [Test.it "semirings-and-krel" testSemiringsAndKRel,
       Test.it "generic-zset-operators" testGenericZSetOperators,
       Test.it "incremental-join-groupsum-distinct" testIncrementalJoinAndGroupSumAndDistinct,
       Test.it "int-join-sum-and-snapshots" testIntJoinSum,
       Test.it "float-retraction-and-deep-reroot" testFloatRetractionAndDeepReroot]
end

structure RelIvmSuiteMain = Main (struct val name = "relation/ivm" val tests = RelIvmSuite.tests end)
val () = RelIvmSuiteMain.main ()
