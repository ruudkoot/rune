(* libraries: test/unit *)
(* Unit tests for lib/bdd: truth tables, canonical identity, tautologies,
   pigeonhole principle, N-queens up to N=8, cardinality constraints,
   restriction and quantification, impliedUnits, satOne, satCount,
   weightedMax, foldModels, and Rudell dynamic variable sifting. *)
structure BddTest =
struct
  val check = Expect.that

  fun evalByRestrict (m, f, assign) =
    let
      val r = List.foldl (fn ((v, b), acc) => Bdd.restrict (m, acc, v, b)) f assign
    in
      if Bdd.isOne (m, r) then true
      else if Bdd.isZero (m, r) then false
      else Expect.fail "evalByRestrict did not reduce to terminal"
    end

  fun truthTable2 (m, f, v0, v1) =
    [evalByRestrict (m, f, [(v0, false), (v1, false)]),
     evalByRestrict (m, f, [(v0, false), (v1, true)]),
     evalByRestrict (m, f, [(v0, true), (v1, false)]),
     evalByRestrict (m, f, [(v0, true), (v1, true)])]

  fun truthTable3 (m, f, v0, v1, v2) =
    let
      val bits = [false, true]
    in
      List.concat
        (List.map (fn b0 =>
           List.concat
             (List.map (fn b1 =>
                List.map (fn b2 =>
                  evalByRestrict (m, f, [(v0, b0), (v1, b1), (v2, b2)])) bits) bits)) bits)
    end

  fun domainRaised f =
    (ignore (f ()); false) handle Domain => true

  fun nodeLimitRaised f =
    (ignore (f ()); false) handle Bdd.NodeLimit => true

  fun basicsAndTruthTables () =
    let
      val m = Bdd.create ()
      val z = Bdd.zero m
      val o1 = Bdd.one m
      val x = Bdd.var (m, 0)
      val y = Bdd.var (m, 1)
    in
      check ("zero is zero", Bdd.isZero (m, z) andalso not (Bdd.isOne (m, z)));
      check ("one is one", Bdd.isOne (m, o1) andalso not (Bdd.isZero (m, o1)));
      check ("var not terminal", not (Bdd.isZero (m, x)) andalso not (Bdd.isOne (m, x)));
      check ("same var canonical", Bdd.same (x, Bdd.var (m, 0)) andalso not (Bdd.same (x, y)));
      check ("neg zero/one", Bdd.same (Bdd.neg (m, z), o1) andalso Bdd.same (Bdd.neg (m, o1), z));
      check ("double neg", Bdd.same (Bdd.neg (m, Bdd.neg (m, x)), x));
      check ("truth table conj", truthTable2 (m, Bdd.conj (m, x, y), 0, 1) = [false, false, false, true]);
      check ("truth table disj", truthTable2 (m, Bdd.disj (m, x, y), 0, 1) = [false, true, true, true]);
      check ("truth table xor", truthTable2 (m, Bdd.xor (m, x, y), 0, 1) = [false, true, true, false]);
      check ("truth table iff", truthTable2 (m, Bdd.iff (m, x, y), 0, 1) = [true, false, false, true]);
      check ("truth table imp", truthTable2 (m, Bdd.imp (m, x, y), 0, 1) = [true, true, false, true]);
      check ("truth table neg x", truthTable2 (m, Bdd.neg (m, x), 0, 1) = [true, true, false, false]);
      check ("truth table ite",
             truthTable3 (m, Bdd.ite (m, x, y, Bdd.var (m, 2)), 0, 1, 2)
             = [false, true, false, true, false, false, true, true]);
      (* Sparse and reverse-order variable creation *)
      let
        val m2 = Bdd.create ()
        val vBig = Bdd.var (m2, 100000)
        val vMid = Bdd.var (m2, 50)
        val vSmall = Bdd.var (m2, 2)
        val f = Bdd.disj (m2, Bdd.conj (m2, vBig, vSmall), vMid)
      in
        check ("sparse vars support sorted", Bdd.support (m2, f) = [2, 50, 100000]);
        check ("sparse vars satCount",
               Bdd.satCount (m2, [2, 50, 100000], f) = IntInf.fromInt 5)
      end;
      (* Negative variable IDs raise Domain *)
      check ("var negative raises Domain", domainRaised (fn () => Bdd.var (m, ~1)));
      check ("restrict negative raises Domain", domainRaised (fn () => Bdd.restrict (m, x, ~1, true)));
      check ("exists negative raises Domain", domainRaised (fn () => Bdd.exists (m, [0, ~2], x)));
      check ("forall negative raises Domain", domainRaised (fn () => Bdd.forall (m, [~1], o1)));
      check ("satCount negative raises Domain", domainRaised (fn () => Bdd.satCount (m, [~1], z)));
      check ("weightedMax negative raises Domain",
             domainRaised (fn () => Bdd.weightedMax (m, [(~1, IntInf.fromInt 5)], z)));
      check ("foldModels negative raises Domain",
             domainRaised (fn () => Bdd.foldModels (m, [~1], z) (fn (_, a) => a) ()))
    end

  fun tautologiesAndLaws () =
    let
      val m = Bdd.create ()
      val p = Bdd.var (m, 0)
      val q = Bdd.var (m, 1)
      val r = Bdd.var (m, 2)
      val peirce = Bdd.imp (m, Bdd.imp (m, Bdd.imp (m, p, q), p), p)
      val trans = Bdd.imp (m, Bdd.conj (m, Bdd.imp (m, p, q), Bdd.imp (m, q, r)), Bdd.imp (m, p, r))
      val contrapos = Bdd.iff (m, Bdd.imp (m, p, q), Bdd.imp (m, Bdd.neg (m, q), Bdd.neg (m, p)))
      val deMorgan1 = Bdd.iff (m, Bdd.neg (m, Bdd.conj (m, p, q)), Bdd.disj (m, Bdd.neg (m, p), Bdd.neg (m, q)))
      val deMorgan2 = Bdd.iff (m, Bdd.neg (m, Bdd.disj (m, p, q)), Bdd.conj (m, Bdd.neg (m, p), Bdd.neg (m, q)))
      val distL = Bdd.conj (m, p, Bdd.disj (m, q, r))
      val distR = Bdd.disj (m, Bdd.conj (m, p, q), Bdd.conj (m, p, r))
      val xorViaDisj = Bdd.conj (m, Bdd.disj (m, p, q), Bdd.neg (m, Bdd.conj (m, p, q)))
      val iffViaNegXor = Bdd.neg (m, Bdd.xor (m, p, q))
      val shannon = Bdd.ite (m, q, Bdd.restrict (m, distL, 1, true), Bdd.restrict (m, distL, 1, false))
    in
      check ("Peirce's law", Bdd.isOne (m, peirce));
      check ("implication transitivity", Bdd.isOne (m, trans));
      check ("contraposition", Bdd.isOne (m, contrapos));
      check ("De Morgan 1", Bdd.isOne (m, deMorgan1));
      check ("De Morgan 2", Bdd.isOne (m, deMorgan2));
      check ("distributivity canonical", Bdd.same (distL, distR));
      check ("xor canonical", Bdd.same (Bdd.xor (m, p, q), xorViaDisj));
      check ("iff canonical", Bdd.same (Bdd.iff (m, p, q), iffViaNegXor));
      check ("Shannon expansion canonical", Bdd.same (distL, shannon));
      check ("excluded middle", Bdd.isOne (m, Bdd.disj (m, p, Bdd.neg (m, p))));
      check ("contradiction", Bdd.isZero (m, Bdd.conj (m, p, Bdd.neg (m, p))));
      check ("absorption", Bdd.same (Bdd.disj (m, p, Bdd.conj (m, p, q)), p));
      check ("xor self is zero", Bdd.isZero (m, Bdd.xor (m, distL, distR)));
      check ("iff self is one", Bdd.isOne (m, Bdd.iff (m, distL, distR)))
    end

  fun pigeonhole () =
    let
      fun buildPhp (pigeons, holes) =
        let
          val m = Bdd.create ()
          fun pv (p, h) = Bdd.var (m, p * holes + h)
          (* Every pigeon in at least one hole *)
          val atLeastOne =
            List.foldl
              (fn (p, acc) =>
                 let
                   val row = List.tabulate (holes, fn h => pv (p, h))
                   val clause = List.foldl (fn (v, d) => Bdd.disj (m, d, v)) (Bdd.zero m) row
                 in
                   Bdd.conj (m, acc, clause)
                 end)
              (Bdd.one m)
              (List.tabulate (pigeons, fn i => i))
          (* Every hole holds at most one pigeon *)
          val atMostOne =
            List.foldl
              (fn (h, acc) =>
                 let
                   val col = List.tabulate (pigeons, fn p => pv (p, h))
                 in
                   Bdd.conj (m, acc, Bdd.card (m, [(0, 1)], col))
                 end)
              atLeastOne
              (List.tabulate (holes, fn i => i))
          val allVars = List.tabulate (pigeons * holes, fn i => i)
        in
          (m, atMostOne, allVars)
        end
      fun fact 0 = IntInf.fromInt 1
        | fact n = IntInf.* (IntInf.fromInt n, fact (n - 1))
    in
      List.app
        (fn holes =>
           let val (m, f, _) = buildPhp (holes + 1, holes)
           in check ("PHP(" ^ Int.toString (holes + 1) ^ "," ^ Int.toString holes ^ ") unsat",
                     Bdd.isZero (m, f)) end)
        [1, 2, 3, 4];
      List.app
        (fn n =>
           let val (m, f, vs) = buildPhp (n, n)
           in check ("PHP(" ^ Int.toString n ^ "," ^ Int.toString n ^ ") count = n!",
                     Bdd.satCount (m, vs, f) = fact n) end)
        [1, 2, 3, 4]
    end

  fun buildNQueens n =
    let
      val m = Bdd.create ()
      fun q (r, c) = Bdd.var (m, r * n + c)
      (* Exactly 1 queen per row *)
      val rows =
        List.foldl
          (fn (r, acc) =>
             Bdd.conj (m, acc, Bdd.card (m, [(1, 1)], List.tabulate (n, fn c => q (r, c)))))
          (Bdd.one m)
          (List.tabulate (n, fn r => r))
      (* At most 1 queen per column *)
      val cols =
        List.foldl
          (fn (c, acc) =>
             Bdd.conj (m, acc, Bdd.card (m, [(0, 1)], List.tabulate (n, fn r => q (r, c)))))
          rows
          (List.tabulate (n, fn c => c))
      (* At most 1 queen per main diagonal r - c = d *)
      fun mainDiag d =
        List.mapPartial
          (fn r =>
             let val c = r - d
             in if 0 <= c andalso c < n then SOME (q (r, c)) else NONE end)
          (List.tabulate (n, fn r => r))
      (* At most 1 queen per anti-diagonal r + c = s *)
      fun antiDiag s =
        List.mapPartial
          (fn r =>
             let val c = s - r
             in if 0 <= c andalso c < n then SOME (q (r, c)) else NONE end)
          (List.tabulate (n, fn r => r))
      val diag1 =
        List.foldl
          (fn (d, acc) =>
             let val cells = mainDiag (d - (n - 1))
             in if List.length cells > 1 then Bdd.conj (m, acc, Bdd.card (m, [(0, 1)], cells)) else acc end)
          cols
          (List.tabulate (2 * n - 1, fn i => i))
      val full =
        List.foldl
          (fn (s, acc) =>
             let val cells = antiDiag s
             in if List.length cells > 1 then Bdd.conj (m, acc, Bdd.card (m, [(0, 1)], cells)) else acc end)
          diag1
          (List.tabulate (2 * n - 1, fn i => i))
      val allVars = List.tabulate (n * n, fn i => i)
    in
      (m, full, allVars)
    end

  fun validQueensModel (n, model) =
    let
      val queens =
        List.mapPartial
          (fn (v, b) => if b then SOME (v div n, v mod n) else NONE)
          model
      fun noAttack [] = true
        | noAttack ((r1, c1) :: rest) =
            List.all (fn (r2, c2) =>
              r1 <> r2 andalso c1 <> c2 andalso Int.abs (r1 - r2) <> Int.abs (c1 - c2)) rest
            andalso noAttack rest
    in
      List.length queens = n andalso noAttack queens
    end

  fun nQueens () =
    let
      val expected = [(1, 1), (2, 0), (3, 0), (4, 2), (5, 10), (6, 4), (7, 40), (8, 92)]
    in
      List.app
        (fn (n, want) =>
           let
             val (m, f, vs) = buildNQueens n
             val cnt = Bdd.satCount (m, vs, f)
           in
             check ("N-queens N=" ^ Int.toString n ^ " count=" ^ Int.toString want,
                    cnt = IntInf.fromInt want);
             if want = 0 then
               check ("N-queens N=" ^ Int.toString n ^ " unsat",
                      Bdd.isZero (m, f) andalso not (isSome (Bdd.satOne (m, f))))
             else
               case Bdd.satOne (m, f) of
                 NONE => check ("N-queens N=" ^ Int.toString n ^ " satOne found", false)
               | SOME a =>
                   let
                     (* Every queen cell set true along satOne path; complete skipped cells with false *)
                     fun lookup v =
                       case List.find (fn (x, _) => x = v) a of
                         SOME (_, b) => b
                       | NONE => false
                     val full = List.map (fn v => (v, lookup v)) vs
                   in
                     check ("N-queens N=" ^ Int.toString n ^ " satOne valid",
                            validQueensModel (n, full)
                            andalso Bdd.isOne (m, List.foldl (fn ((v, b), acc) => Bdd.restrict (m, acc, v, b)) f a))
                   end
           end)
        expected;
      (* Check foldModels on N=4 and N=6 *)
      let
        val (m4, f4, vs4) = buildNQueens 4
        val ms4 = Bdd.foldModels (m4, vs4, f4) (fn (mdl, acc) => mdl :: acc) []
        val (m6, f6, vs6) = buildNQueens 6
        val ms6 = Bdd.foldModels (m6, vs6, f6) (fn (mdl, acc) => mdl :: acc) []
      in
        check ("4-queens foldModels count=2 and valid",
               List.length ms4 = 2 andalso List.all (fn mdl => validQueensModel (4, mdl)) ms4);
        check ("6-queens foldModels count=4 and valid",
               List.length ms6 = 4 andalso List.all (fn mdl => validQueensModel (6, mdl)) ms6)
      end
    end

  fun cardinalityConstraints () =
    let
      val m = Bdd.create ()
      val x0 = Bdd.var (m, 0)
      val x1 = Bdd.var (m, 1)
      val x2 = Bdd.var (m, 2)
      val x3 = Bdd.var (m, 3)
      val even4 = Bdd.card (m, [(0, 0), (2, 2), (4, 4)], [x0, x1, x2, x3])
      val parityEven = Bdd.neg (m, Bdd.xor (m, Bdd.xor (m, x0, x1), Bdd.xor (m, x2, x3)))
      (* Arbitrary expressions + constants + duplicates in card *)
      val exprs = [Bdd.one m, Bdd.zero m, Bdd.conj (m, x0, x1), Bdd.neg (m, x0), x0]
      (* Note: 1 + 0 + (x0/\x1) + ~x0 + x0 = 2 + (x0/\x1), which is 3 iff x0/\x1 else 2 *)
      val c3 = Bdd.card (m, [(3, 3)], exprs)
      val c23 = Bdd.card (m, [(2, 3)], exprs)
      val c4 = Bdd.card (m, [(4, 10)], exprs)
    in
      check ("card empty ranges unsat", Bdd.isZero (m, Bdd.card (m, [], [x0, x1])));
      check ("card inverted range unsat", Bdd.isZero (m, Bdd.card (m, [(3, 1)], [x0, x1])));
      check ("card empty nodes contains 0", Bdd.isOne (m, Bdd.card (m, [(~2, 0)], [])));
      check ("card empty nodes excludes 0", Bdd.isZero (m, Bdd.card (m, [(1, 2)], [])));
      check ("card all counts tautology", Bdd.isOne (m, Bdd.card (m, [(~5, 100)], [x0, x1, x2])));
      check ("card even parity canonical", Bdd.same (even4, parityEven));
      check ("card reverse var order canonical",
             Bdd.same (Bdd.card (m, [(2, 2)], [x3, x1, x2, x0]),
                       Bdd.card (m, [(2, 2)], [x0, x1, x2, x3])));
      check ("card complex expressions exact =3", Bdd.same (c3, Bdd.conj (m, x0, x1)));
      check ("card complex expressions always in [2,3]", Bdd.isOne (m, c23));
      check ("card complex expressions never >=4", Bdd.isZero (m, c4))
    end

  fun quantifiersAndSupport () =
    let
      val m = Bdd.create ()
      val x0 = Bdd.var (m, 0)
      val x1 = Bdd.var (m, 1)
      val x2 = Bdd.var (m, 2)
      (* Redundant variable x1 cancels out *)
      val redundant = Bdd.disj (m, Bdd.conj (m, x0, x1), Bdd.conj (m, x0, Bdd.neg (m, x1)))
      val f = Bdd.disj (m, Bdd.conj (m, x0, x1), Bdd.conj (m, Bdd.neg (m, x0), x2))
    in
      check ("support terminal zero", Bdd.support (m, Bdd.zero m) = []);
      check ("support terminal one", Bdd.support (m, Bdd.one m) = []);
      check ("support eliminates redundant var", Bdd.support (m, redundant) = [0]);
      check ("support full", Bdd.support (m, f) = [0, 1, 2]);
      check ("exists single matches disj of cofactors",
             Bdd.same (Bdd.exists (m, [0], f),
                       Bdd.disj (m, Bdd.restrict (m, f, 0, false), Bdd.restrict (m, f, 0, true))));
      check ("forall single matches conj of cofactors",
             Bdd.same (Bdd.forall (m, [0], f),
                       Bdd.conj (m, Bdd.restrict (m, f, 0, false), Bdd.restrict (m, f, 0, true))));
      check ("exists duplicates and unregistered",
             Bdd.same (Bdd.exists (m, [0, 99, 0, 1], f), Bdd.one m));
      check ("forall all of non-tautology is zero",
             Bdd.isZero (m, Bdd.forall (m, [0, 1, 2], f)));
      check ("restrict unregistered is identity",
             Bdd.same (Bdd.restrict (m, f, 42, true), f))
    end

  fun impliedUnitsTests () =
    let
      val m = Bdd.create ()
      val x0 = Bdd.var (m, 0)
      val x1 = Bdd.var (m, 1)
      val x2 = Bdd.var (m, 2)
      val x3 = Bdd.var (m, 3)
      (* Disjunction where x1 is skipped on x0=true branch! Must NOT imply x1=true *)
      val fDisj = Bdd.disj (m, x0, x1)
      (* (x0 \/ x1) /\ x2 forces ONLY x2=true *)
      val fDisjAndZ = Bdd.conj (m, fDisj, x2)
      (* x0 /\ (~x1 \/ x2) forces ONLY x0=true *)
      val fSkipTail = Bdd.conj (m, x0, Bdd.disj (m, Bdd.neg (m, x1), x2))
      (* Resolution chain: (x0 \/ x1) /\ (x0 \/ ~x1) /\ (~x0 \/ x2) /\ (~x2 \/ ~x3) *)
      val fRes =
        Bdd.conj (m,
          Bdd.conj (m, Bdd.disj (m, x0, x1), Bdd.disj (m, x0, Bdd.neg (m, x1))),
          Bdd.conj (m, Bdd.imp (m, x0, x2), Bdd.imp (m, x2, Bdd.neg (m, x3))))
      val fAllTrue = Bdd.card (m, [(4, 4)], [x0, x1, x2, x3])
      val fAllFalse = Bdd.card (m, [(0, 0)], [x0, x1, x2, x3])
    in
      check ("impliedUnits zero is []", Bdd.impliedUnits (m, Bdd.zero m) = []);
      check ("impliedUnits one is []", Bdd.impliedUnits (m, Bdd.one m) = []);
      check ("impliedUnits single pos", Bdd.impliedUnits (m, x2) = [(2, true)]);
      check ("impliedUnits single neg", Bdd.impliedUnits (m, Bdd.neg (m, x2)) = [(2, false)]);
      check ("impliedUnits disj has none (skip-edge trap)", Bdd.impliedUnits (m, fDisj) = []);
      check ("impliedUnits (x0\\/x1)/\\x2", Bdd.impliedUnits (m, fDisjAndZ) = [(2, true)]);
      check ("impliedUnits x0/\\(~x1\\/x2)", Bdd.impliedUnits (m, fSkipTail) = [(0, true)]);
      check ("impliedUnits resolution chain",
             Bdd.impliedUnits (m, fRes) = [(0, true), (2, true), (3, false)]);
      check ("impliedUnits card all true",
             Bdd.impliedUnits (m, fAllTrue) = [(0, true), (1, true), (2, true), (3, true)]);
      check ("impliedUnits card all false",
             Bdd.impliedUnits (m, fAllFalse) = [(0, false), (1, false), (2, false), (3, false)])
    end

  fun countingAndWeightedMax () =
    let
      val m = Bdd.create ()
      val x0 = Bdd.var (m, 0)
      val x1 = Bdd.var (m, 1)
      val x2 = Bdd.var (m, 2)
      val f = Bdd.disj (m, x0, x1)
      val big100 = IntInf.<< (IntInf.fromInt 1, 0w100)
      val bigW = IntInf.<< (IntInf.fromInt 1, 0w80)
      val negBigW = IntInf.~ bigW
    in
      (* Exact IntInf counting over 100 variables *)
      check ("satCount 2^100 on one",
             Bdd.satCount (m, List.tabulate (100, fn i => i), Bdd.one m) = big100);
      check ("satCount 0 on zero",
             Bdd.satCount (m, [0, 1, 2], Bdd.zero m) = IntInf.fromInt 0);
      check ("satCount empty vars on one = 1",
             Bdd.satCount (m, [], Bdd.one m) = IntInf.fromInt 1);
      check ("satCount with don't-care and duplicates",
             Bdd.satCount (m, [0, 1, 2, 0, 50], f) = IntInf.fromInt 12);
      (* Projection when support(f) not subset of vars *)
      check ("satCount projects extra support vars (conj)",
             Bdd.satCount (m, [0], Bdd.conj (m, x0, x1)) = IntInf.fromInt 1);
      check ("satCount projects extra support vars (disj)",
             Bdd.satCount (m, [0], f) = IntInf.fromInt 2);
      check ("foldModels matches projected satCount",
             Bdd.foldModels (m, [0], Bdd.conj (m, x0, x1)) (fn (mdl, acc) => mdl :: acc) []
             = [[(0, true)]]);

      (* weightedMax edge cases *)
      check ("weightedMax unsat is NONE",
             not (isSome (Bdd.weightedMax (m, [(0, IntInf.fromInt 5)], Bdd.zero m))));
      check ("weightedMax negative weights on disj",
             Bdd.weightedMax (m, [(0, IntInf.fromInt ~10), (1, IntInf.fromInt ~3)], f)
             = SOME (IntInf.fromInt ~3, [(0, false), (1, true)]));
      check ("weightedMax skipped positive weight on disj",
             Bdd.weightedMax (m, [(0, IntInf.fromInt 5), (1, IntInf.fromInt 10)], f)
             = SOME (IntInf.fromInt 15, [(0, true), (1, true)]));
      check ("weightedMax skipped negative weight on disj",
             Bdd.weightedMax (m, [(0, IntInf.fromInt 5), (1, IntInf.fromInt ~10)], f)
             = SOME (IntInf.fromInt 5, [(0, true), (1, false)]));
      check ("weightedMax duplicate vars summed + unregistered var + zero weight",
             Bdd.weightedMax (m, [(0, IntInf.fromInt 4), (0, IntInf.fromInt 6),
                                  (1, IntInf.fromInt 0), (99, bigW), (100, negBigW)],
                              Bdd.iff (m, x0, x2))
             = SOME (IntInf.+ (IntInf.fromInt 10, bigW),
                     [(0, true), (1, false), (99, true), (100, false)]));
      check ("weightedMax large negative IntInf weights",
             Bdd.weightedMax (m, [(0, negBigW), (1, IntInf.+ (negBigW, IntInf.fromInt 7))], f)
             = SOME (IntInf.+ (negBigW, IntInf.fromInt 7), [(0, false), (1, true)]))
    end

  fun reorderSiftTests () =
    let
      (* Pairwise equivalence in bad order: (x0<=>x6) /\ ... /\ (x5<=>x11) *)
      val m = Bdd.create ()
      val k = 6
      val pairs = List.tabulate (k, fn i => Bdd.iff (m, Bdd.var (m, i), Bdd.var (m, i + k)))
      val full = List.foldl (fn (p, acc) => Bdd.conj (m, acc, p)) (Bdd.one m) pairs
      (* Keep extra live handles NOT passed in roots! *)
      val extra1 = Bdd.disj (m, List.nth (pairs, 0), List.nth (pairs, 3))
      val extra2 = Bdd.conj (m, Bdd.var (m, 2), Bdd.neg (m, Bdd.var (m, 9)))
      val allVars = List.tabulate (2 * k, fn i => i)
      val weights = List.tabulate (2 * k, fn i => (i, IntInf.fromInt (if i mod 2 = 0 then i + 1 else ~(i + 1))))

      val countBefore = Bdd.satCount (m, allVars, full)
      val extra1CountBefore = Bdd.satCount (m, [0, 3, 6, 9], extra1)
      val extra2UnitsBefore = Bdd.impliedUnits (m, extra2)
      val wmaxBefore = Bdd.weightedMax (m, weights, full)

      (* Run sifting on [full] ONLY -- extra1 & extra2 are NOT in roots! *)
      val () = Bdd.reorderSift (m, [full])

      val countAfter = Bdd.satCount (m, allVars, full)
      val extra1CountAfter = Bdd.satCount (m, [0, 3, 6, 9], extra1)
      val extra2UnitsAfter = Bdd.impliedUnits (m, extra2)
      val wmaxAfter = Bdd.weightedMax (m, weights, full)

      (* Rebuild full AFTER sifting and check canonical identity *)
      val rebuilt =
        List.foldl (fn (i, acc) => Bdd.conj (m, acc, Bdd.iff (m, Bdd.var (m, i), Bdd.var (m, i + k))))
                   (Bdd.one m) (List.tabulate (k, fn i => i))
      val rebuiltExtra1 =
        Bdd.disj (m, Bdd.iff (m, Bdd.var (m, 0), Bdd.var (m, 6)),
                     Bdd.iff (m, Bdd.var (m, 3), Bdd.var (m, 9)))

      (* Introduce a brand new variable after sifting and sift a second time *)
      val newVar = Bdd.var (m, 20)
      val combined = Bdd.conj (m, full, newVar)
      val () = Bdd.reorderSift (m, [combined, extra2])

      (* Sift on 6-queens (36 variables) and verify all 4 solutions preserved *)
      val (mq, fq, vsq) = buildNQueens 6
      val () = Bdd.reorderSift (mq, [fq])
      val qCountAfter = Bdd.satCount (mq, vsq, fq)
      val qModelsAfter = Bdd.foldModels (mq, vsq, fq) (fn (mdl, acc) => mdl :: acc) []
    in
      check ("sift preserves satCount = 2^6",
             countBefore = IntInf.fromInt 64 andalso countAfter = countBefore);
      check ("sift preserves non-root handle extra1 count",
             extra1CountAfter = extra1CountBefore);
      check ("sift preserves non-root handle extra2 impliedUnits",
             extra2UnitsAfter = extra2UnitsBefore andalso extra2UnitsAfter = [(2, true), (9, false)]);
      check ("sift preserves weightedMax value",
             case (wmaxBefore, wmaxAfter) of
               (SOME (v1, _), SOME (v2, _)) => v1 = v2
             | _ => false);
      check ("sift keeps rebuilt handle canonical", Bdd.same (rebuilt, full));
      check ("sift keeps rebuilt non-root handle canonical", Bdd.same (rebuiltExtra1, extra1));
      check ("sift preserves support", Bdd.support (m, full) = allVars);
      check ("second sift with new var preserves impliedUnits & count",
             Bdd.impliedUnits (m, combined) = [(20, true)]
             andalso Bdd.satCount (m, allVars @ [20], combined) = IntInf.fromInt 64
             andalso Bdd.same (Bdd.conj (m, full, Bdd.var (m, 20)), combined));
      check ("sift on 6-queens preserves 4 valid solutions",
             qCountAfter = IntInf.fromInt 4
             andalso List.length qModelsAfter = 4
             andalso List.all (fn mdl => validQueensModel (6, mdl)) qModelsAfter);
      (* Edge cases of reorderSift *)
      Bdd.reorderSift (m, []);
      Bdd.reorderSift (m, [Bdd.zero m, Bdd.one m]);
      check ("empty/terminal sift leaves full intact", Bdd.satCount (m, allVars, full) = IntInf.fromInt 64)
    end

  fun eqLimitInspectTests () =
    let
      (* eqtype node structural equality, compare, hash *)
      val m = Bdd.create ()
      val z = Bdd.zero m
      val o1 = Bdd.one m
      val x0 = Bdd.var (m, 0)
      val x1 = Bdd.var (m, 1)
      val x2 = Bdd.var (m, 2)
      val c1 = Bdd.conj (m, x0, x1)
      val c2 = Bdd.conj (m, x1, x0)
      val f = Bdd.xor (m, c1, Bdd.imp (m, x1, x2))

      val () = check ("eqtype node: zero <> one", z <> o1)
      val () = check ("eqtype node: conj commutative =", c1 = c2)
      val () = check ("eqtype node: double neg =", Bdd.neg (m, Bdd.neg (m, f)) = f)
      val () = check ("compare reflexive", Bdd.compare (f, f) = EQUAL)
      val () = check ("compare antisymmetric",
                      Bdd.compare (x0, x1) <> EQUAL
                      andalso Bdd.compare (x0, x1) <> Bdd.compare (x1, x0))
      val () = check ("hash consistent with =", Bdd.hash c1 = Bdd.hash c2)

      (* nodeCount and isValid *)
      val mCnt = Bdd.create ()
      val () = check ("fresh manager nodeCount = 2", Bdd.nodeCount mCnt = 2)
      val () = check ("terminals valid on fresh mgr",
                      Bdd.isValid (mCnt, Bdd.zero mCnt) andalso Bdd.isValid (mCnt, Bdd.one mCnt))
      val v0 = Bdd.var (mCnt, 0)
      val () = check ("nodeCount after 1 var = 3", Bdd.nodeCount mCnt = 3)
      val _ = Bdd.var (mCnt, 0)
      val () = check ("hash-cons reuse keeps nodeCount = 3", Bdd.nodeCount mCnt = 3)
      val () = check ("live node isValid", Bdd.isValid (mCnt, v0))
      val mEmpty = Bdd.create ()
      val () = check ("node from larger mgr invalid on empty mgr", not (Bdd.isValid (mEmpty, f)))
      val () = check ("inspect invalid node raises Domain",
                      domainRaised (fn () => Bdd.inspect (mEmpty, f)))

      (* O(1) inspect on terminals and internal nodes + Shannon identity *)
      val () = check ("inspect zero = NONE", Bdd.inspect (m, z) = NONE)
      val () = check ("inspect one = NONE", Bdd.inspect (m, o1) = NONE)
      val () = check ("inspect var 0", Bdd.inspect (m, x0) = SOME (0, z, o1))
      val () = check ("inspect var 2", Bdd.inspect (m, x2) = SOME (2, z, o1))
      fun checkInspectTree u =
        case Bdd.inspect (m, u) of
          NONE => u = z orelse u = o1
        | SOME (v, lo, hi) =>
            let
              val reconstructed = Bdd.ite (m, Bdd.var (m, v), hi, lo)
            in
              reconstructed = u
              andalso lo <> hi
              andalso checkInspectTree lo
              andalso checkInspectTree hi
            end
      val () = check ("inspect Shannon invariant across full DAG", checkInspectTree f)

      (* Handles returned by inspect stay valid and pinned across reorderSift *)
      val (fLo, fHi) =
        case Bdd.inspect (m, f) of
          SOME (_, lo, hi) => (lo, hi)
        | NONE => Expect.fail "expected internal node"
      val loCntBefore = Bdd.satCount (m, [0, 1, 2], fLo)
      val hiCntBefore = Bdd.satCount (m, [0, 1, 2], fHi)
      val () = Bdd.reorderSift (m, [f])
      val () = check ("inspect children stay valid after reorderSift",
                      Bdd.isValid (m, fLo) andalso Bdd.isValid (m, fHi)
                      andalso Bdd.satCount (m, [0, 1, 2], fLo) = loCntBefore
                      andalso Bdd.satCount (m, [0, 1, 2], fHi) = hiCntBefore)

      (* createWithLimit validation & NodeLimit enforcement *)
      val () = check ("createWithLimit maxNodes=0 raises Domain",
                      domainRaised (fn () => Bdd.createWithLimit {maxNodes = 0}))
      val () = check ("createWithLimit maxNodes=1 raises Domain",
                      domainRaised (fn () => Bdd.createWithLimit {maxNodes = 1}))
      val () = check ("createWithLimit maxNodes=~5 raises Domain",
                      domainRaised (fn () => Bdd.createWithLimit {maxNodes = ~5}))
      val m2 = Bdd.createWithLimit {maxNodes = 2}
      val () = check ("createWithLimit maxNodes=2 has nodeCount=2", Bdd.nodeCount m2 = 2)
      val () = check ("maxNodes=2 allows terminals, rejects var",
                      Bdd.isZero (m2, Bdd.zero m2)
                      andalso Bdd.isOne (m2, Bdd.one m2)
                      andalso nodeLimitRaised (fn () => Bdd.var (m2, 0))
                      andalso Bdd.nodeCount m2 = 2)

      (* Interleaved equivalence bomb hits NodeLimit cleanly and preserves invariants *)
      val mCap = Bdd.createWithLimit {maxNodes = 200}
      fun buildInterleaved (mgr, k) =
        let
          fun loop (i, acc) =
            if i > k then acc
            else
              let val eqi = Bdd.iff (mgr, Bdd.var (mgr, i), Bdd.var (mgr, i + k))
              in loop (i + 1, Bdd.conj (mgr, acc, eqi)) end
        in
          loop (1, Bdd.one mgr)
        end
      val () = check ("interleaved bomb raises NodeLimit",
                      nodeLimitRaised (fn () => buildInterleaved (mCap, 14)))
      val () = check ("nodeCount stays <= maxNodes after NodeLimit",
                      Bdd.nodeCount mCap <= 200)
      (* Existing nodes still work after NodeLimit *)
      val existingV1 = Bdd.var (mCap, 1)
      val () = check ("existing node still usable after NodeLimit",
                      Bdd.isValid (mCap, existingV1)
                      andalso Bdd.inspect (mCap, existingV1) = SOME (1, Bdd.zero mCap, Bdd.one mCap))
      (* reorderSift on a capped manager stays within maxNodes *)
      val mSiftCap = Bdd.createWithLimit {maxNodes = 200}
      val smallPairs = buildInterleaved (mSiftCap, 4)
      val smallCntBefore = Bdd.satCount (mSiftCap, List.tabulate (8, fn i => i + 1), smallPairs)
      val () = Bdd.reorderSift (mSiftCap, [smallPairs])
      val () = check ("reorderSift on capped manager preserves semantics and cap",
                      Bdd.nodeCount mSiftCap <= 200
                      andalso Bdd.satCount (mSiftCap, List.tabulate (8, fn i => i + 1), smallPairs) = smallCntBefore)
      (* Foreign node from a distinct manager is rejected by isValid / inspect / conj *)
      val mOther = Bdd.create ()
      val foreignX = Bdd.var (mOther, 0)
      val () = check ("foreign manager node fails isValid and raises Domain",
                      not (Bdd.isValid (m, foreignX))
                      andalso not (Bdd.isValid (m, Bdd.zero mOther))
                      andalso domainRaised (fn () => Bdd.inspect (m, foreignX))
                      andalso domainRaised (fn () => Bdd.conj (m, f, foreignX)))
    in
      ()
    end

  fun auditRegressions () =
    let
      fun verifyDag (mgr, root) =
        let
          fun go u =
            case Bdd.inspect (mgr, u) of
              NONE => Bdd.isZero (mgr, u) orelse Bdd.isOne (mgr, u)
            | SOME (v, lo, hi) =>
                lo <> hi
                andalso Bdd.same (Bdd.ite (mgr, Bdd.var (mgr, v), hi, lo), u)
                andalso go lo andalso go hi
        in
          go root
        end

      (* 1. Tightly-capped reorderSift (exercises moveTo under tight maxNodes) *)
      fun testTightCap cap =
        let
          val m = Bdd.createWithLimit {maxNodes = cap}
          val k = 4
          val pairs = List.tabulate (k, fn i => Bdd.iff (m, Bdd.var (m, i), Bdd.var (m, i + k)))
          val full = List.foldl (fn (p, acc) => Bdd.conj (m, acc, p)) (Bdd.one m) pairs
          val vs = List.tabulate (2 * k, fn i => i)
          val cntBefore = Bdd.satCount (m, vs, full)
          val () = Bdd.reorderSift (m, [full, full])
          val cntAfter = Bdd.satCount (m, vs, full)
        in
          Bdd.nodeCount m <= cap
          andalso cntAfter = cntBefore
          andalso cntAfter = IntInf.fromInt 16
          andalso verifyDag (m, full)
        end
      val () = check ("tight-cap reorderSift across caps 87..130",
                      List.all testTightCap [87, 88, 90, 95, 100, 110, 130])

      (* 2. var hitting NodeLimit does not leak variables *)
      val mLim = Bdd.createWithLimit {maxNodes = 4}
      val v0 = Bdd.var (mLim, 0)
      val v1 = Bdd.var (mLim, 1)
      val () = check ("mLim at capacity 4", Bdd.nodeCount mLim = 4)
      val () = check ("repeated var NodeLimit raises cleanly",
                      List.all (fn i => nodeLimitRaised (fn () => Bdd.var (mLim, i + 10)))
                               [0, 1, 2, 3, 4, 5])
      val () = check ("existing vars still canonical after failed var",
                      Bdd.nodeCount mLim = 4
                      andalso Bdd.same (Bdd.var (mLim, 0), v0)
                      andalso Bdd.same (Bdd.var (mLim, 1), v1))

      (* 3. foldModels reentrant when step calls reorderSift and allocates nodes *)
      val mFold = Bdd.create ()
      val fx0 = Bdd.var (mFold, 0)
      val fx1 = Bdd.var (mFold, 1)
      val fx2 = Bdd.var (mFold, 2)
      val fx3 = Bdd.var (mFold, 3)
      (* Include extra support var 3 projected out during foldModels over [0,1,2] *)
      val fFold = Bdd.conj (mFold, Bdd.disj (mFold, fx0, fx1), Bdd.iff (mFold, fx2, fx3))
      val wantCount = Bdd.satCount (mFold, [0, 1, 2], fFold)
      val collected =
        Bdd.foldModels (mFold, [0, 1, 2], fFold)
          (fn (mdl, acc) =>
             let
               val _ = Bdd.conj (mFold, Bdd.var (mFold, 4), fx0)
               val () = Bdd.reorderSift (mFold, [fFold])
             in
               mdl :: acc
             end)
          []
      val () = check ("reentrant foldModels with reorderSift yields exact count",
                      IntInf.fromInt (List.length collected) = wantCount
                      andalso wantCount = IntInf.fromInt 6)

      (* 4. Terminal-only reorderSift preserves ascending variable order for new vars *)
      val mOrd = Bdd.create ()
      val u5 = Bdd.var (mOrd, 5)
      val u10 = Bdd.var (mOrd, 10)
      val () = Bdd.reorderSift (mOrd, [Bdd.zero mOrd, Bdd.one mOrd])
      val u2 = Bdd.var (mOrd, 2)
      val fOrd = Bdd.conj (mOrd, u2, Bdd.disj (mOrd, u5, u10))
      val () = check ("terminal sift preserves ascending var order",
                      case Bdd.inspect (mOrd, fOrd) of
                        SOME (v, _, _) => v = 2
                      | NONE => false)

      (* 5. Sifting after internal neg/ite operations keeps double-neg and iff canonical *)
      val mNeg = Bdd.create ()
      val a = Bdd.var (mNeg, 0)
      val b = Bdd.var (mNeg, 1)
      val c = Bdd.var (mNeg, 2)
      val g = Bdd.xor (mNeg, Bdd.conj (mNeg, a, c), b)
      val ng = Bdd.neg (mNeg, g)
      val () = Bdd.reorderSift (mNeg, [g])
      val () = check ("neg cache valid after sift + dead sweep",
                      Bdd.same (Bdd.neg (mNeg, g), ng)
                      andalso Bdd.same (Bdd.neg (mNeg, ng), g)
                      andalso Bdd.isZero (mNeg, Bdd.conj (mNeg, g, ng))
                      andalso Bdd.isOne (mNeg, Bdd.disj (mNeg, g, ng)))
    in
      ()
    end

  val tests =
    Test.describe "bdd"
      [Test.it "basics-and-truth-tables" basicsAndTruthTables,
       Test.it "tautologies-and-laws" tautologiesAndLaws,
       Test.it "pigeonhole" pigeonhole,
       Test.it "n-queens" nQueens,
       Test.it "cardinality" cardinalityConstraints,
       Test.it "quantifiers-and-support" quantifiersAndSupport,
       Test.it "implied-units" impliedUnitsTests,
       Test.it "counting-and-weighted-max" countingAndWeightedMax,
       Test.it "reorder-sift" reorderSiftTests,
       Test.it "eq-limit-inspect" eqLimitInspectTests,
       Test.it "audit-regressions" auditRegressions]
end

structure BddTestMain = Main (struct val name = "bdd" val tests = BddTest.tests end)
val () = BddTestMain.main ()
