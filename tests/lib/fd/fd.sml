(* libraries: test/unit *)
(* Unit tests for lib/fd: FdDomain interval-set algebra and arithmetic,
   FdSolver constraint propagation, global constraints, classic CSP
   benchmarks (SEND+MORE=MONEY, N-Queens, 9x9 Sudoku), reification,
   branch-and-bound optimization, and checkpoint/restore reversibility. *)
structure FdTest =
struct
  structure D = FdDomain
  structure S = FdSolver

  val check = Expect.that
  val ii = IntInf.fromInt
  fun fin n = D.Finite (ii n)
  fun range (lo, hi) = D.interval (fin lo, fin hi)
  fun eqInt (label, expected, actual) = Expect.eq Int.toString (label, expected, fn () => actual)
  fun eqInf (label, expected, actual) = Expect.eq IntInf.toString (label, expected, fn () => actual)

  fun collectAll (st, cfg) =
    let
      val sols = ref []
      val () = S.label (st, cfg) (fn sol => (sols := sol :: !sols; true))
    in
      List.rev (!sols)
    end

  fun lookup (v : S.var, sol : (S.var * IntInf.int) list) : IntInf.int =
    case List.find (fn (v', _) => v' = v) sol of
      SOME (_, x) => x
    | NONE => Expect.fail ("variable " ^ Int.toString v ^ " missing from solution")

  (* ---- 1. FdDomain tests ---- *)

  fun testDomainBasics () =
    let
      val d1 = D.fromList (List.map ii [5, 1, 3, 2, 2, 10, 9])
      val d2 = D.fromIntervals [(fin 4, fin 5), (fin 1, fin 3), (fin 10, fin 8), (D.PosInf, D.PosInf), (D.NegInf, D.NegInf)]
      val hugeLo = IntInf.pow (ii 10, 30)
      val hugeHi = IntInf.+ (hugeLo, ii 99)
      val huge = D.interval (D.Finite hugeLo, D.Finite hugeHi)
    in
      check ("empty isEmpty", D.isEmpty D.empty);
      check ("empty isBounded", D.isBounded D.empty);
      check ("empty size is SOME 0", D.size D.empty = SOME (ii 0));
      check ("empty min is PosInf", D.min D.empty = D.PosInf);
      check ("empty max is NegInf", D.max D.empty = D.NegInf);
      check ("universal not bounded", not (D.isBounded D.universal));
      check ("universal size NONE", D.size D.universal = NONE);
      check ("universal min NegInf", D.min D.universal = D.NegInf);
      check ("universal max PosInf", D.max D.universal = D.PosInf);
      check ("fromList canonical", D.intervals d1 = [(fin 1, fin 3), (fin 5, fin 5), (fin 9, fin 10)]);
      check ("fromIntervals merges adjacent", D.intervals d2 = [(fin 1, fin 5)]);
      check ("size d1", D.size d1 = SOME (ii 6));
      check ("toList d1", D.toList d1 = SOME (List.map ii [1, 2, 3, 5, 9, 10]));
      check ("isSingleton", D.isSingleton (D.singleton (ii 7)) = SOME (ii 7) andalso D.isSingleton d1 = NONE);
      check ("huge IntInf size", D.size huge = SOME (ii 100));
      check ("huge IntInf member", D.member (huge, IntInf.+ (hugeLo, ii 50)) andalso not (D.member (huge, IntInf.- (hugeLo, ii 1))));
      check ("union merges touching", D.equal (D.union (range (1, 3), range (4, 6)), range (1, 6)));
      check ("inter overlap", D.equal (D.inter (range (1, 5), range (3, 8)), range (3, 5)));
      check ("diff splits interval", D.intervals (D.diff (range (1, 5), D.singleton (ii 3))) = [(fin 1, fin 2), (fin 4, fin 5)]);
      check ("complement double", D.equal (D.complement (D.complement d1), d1));
      check ("complement empty = universal", D.equal (D.complement D.empty, D.universal));
      check ("complement universal = empty", D.equal (D.complement D.universal, D.empty));
      check ("addElement merges gap", D.equal (D.addElement (D.fromList (List.map ii [1, 3]), ii 2), range (1, 3)));
      check ("delElement", D.equal (D.delElement (range (1, 3), ii 2), D.fromList (List.map ii [1, 3])));
      check ("removeBelow", D.equal (D.removeBelow (d1, ii 3), D.fromList (List.map ii [3, 5, 9, 10])));
      check ("removeAbove", D.equal (D.removeAbove (d1, ii 5), D.fromList (List.map ii [1, 2, 3, 5])));
      check ("subset & disjoint",
             D.subset (range (2, 3), d1)
             andalso not (D.subset (range (2, 4), d1))
             andalso D.disjoint (D.singleton (ii 4), d1)
             andalso not (D.disjoint (D.singleton (ii 5), d1)));
      check ("toString empty", D.toString D.empty = "{}");
      check ("toString universal", D.toString D.universal = "inf..sup")
    end

  fun testDomainArith () =
    let
      val negPos = range (~3, 2)
      val posInf = D.interval (fin 1, D.PosInf)
    in
      check ("neg", D.equal (D.neg negPos, range (~2, 3)));
      check ("shift", D.equal (D.shift (range (1, 3), ii 10), range (11, 13)));
      check ("abs", D.equal (D.abs negPos, range (0, 3)));
      check ("mul 0 * universal = {0}", D.equal (D.mul (D.singleton (ii 0), D.universal), D.singleton (ii 0)));
      check ("mul [0..1] * [1..sup] = [0..sup]", D.equal (D.mul (range (0, 1), posInf), D.interval (fin 0, D.PosInf)));
      check ("mul [~1..0] * [1..sup] = [inf..0]", D.equal (D.mul (range (~1, 0), posInf), D.interval (D.NegInf, fin 0)));
      check ("divFloor ~7 / 2 = ~4", D.equal (D.divFloor (D.singleton (ii ~7), D.singleton (ii 2)), D.singleton (ii ~4)));
      check ("modFloor ~7 mod 2 = 1", D.equal (D.modFloor (D.singleton (ii ~7), D.singleton (ii 2)), D.singleton (ii 1)));
      check ("divFloor 7 / ~2 = ~4", D.equal (D.divFloor (D.singleton (ii 7), D.singleton (ii ~2)), D.singleton (ii ~4)));
      check ("modFloor 7 mod ~2 = ~1", D.equal (D.modFloor (D.singleton (ii 7), D.singleton (ii ~2)), D.singleton (ii ~1)));
      check ("divFloor ~5 / [2..sup] = [~3..~1]",
             D.equal (D.divFloor (D.singleton (ii ~5), D.interval (fin 2, D.PosInf)), range (~3, ~1)));
      check ("quotTrunc ~7 / 2 = ~3", D.equal (D.quotTrunc (D.singleton (ii ~7), D.singleton (ii 2)), D.singleton (ii ~3)));
      check ("remTrunc ~7 rem 2 = ~1", D.equal (D.remTrunc (D.singleton (ii ~7), D.singleton (ii 2)), D.singleton (ii ~1)));
      check ("quotTrunc ~5 / [2..sup] = [~2..0]",
             D.equal (D.quotTrunc (D.singleton (ii ~5), D.interval (fin 2, D.PosInf)), range (~2, 0)))
    end

  (* ---- 2. Classic CSP: SEND + MORE = MONEY ---- *)

  fun testSendMoreMoney () =
    let
      val st = S.create ()
      val d09 = range (0, 9)
      val d19 = range (1, 9)
      val sv = S.freshVar (st, d19)
      val ev = S.freshVar (st, d09)
      val nv = S.freshVar (st, d09)
      val dv = S.freshVar (st, d09)
      val mv = S.freshVar (st, d19)
      val ov = S.freshVar (st, d09)
      val rv = S.freshVar (st, d09)
      val yv = S.freshVar (st, d09)
      val vars = [sv, ev, nv, dv, mv, ov, rv, yv]
      val ok1 = S.allDistinct (st, vars)
      (* 1000*S + 100*E + 10*N + D + 1000*M + 100*O + 10*R + E
         = 10000*M + 1000*O + 100*N + 10*E + Y *)
      val ok2 = S.linear (st,
        [(ii 1000, sv), (ii 91, ev), (ii ~90, nv), (ii 1, dv),
         (ii ~9000, mv), (ii ~900, ov), (ii 10, rv), (ii ~1, yv)],
        S.Eq, ii 0)
      val sols = collectAll (st, {vars = vars, sel = S.FirstFail, ord = S.Up, obj = S.NoObj})
    in
      check ("constraints consistent", ok1 andalso ok2);
      eqInt ("unique solution count", 1, List.length sols);
      case sols of
        [sol] =>
          (eqInf ("S=9", ii 9, lookup (sv, sol));
           eqInf ("E=5", ii 5, lookup (ev, sol));
           eqInf ("N=6", ii 6, lookup (nv, sol));
           eqInf ("D=7", ii 7, lookup (dv, sol));
           eqInf ("M=1", ii 1, lookup (mv, sol));
           eqInf ("O=0", ii 0, lookup (ov, sol));
           eqInf ("R=8", ii 8, lookup (rv, sol));
           eqInf ("Y=2", ii 2, lookup (yv, sol)))
      | _ => ()
    end

  (* ---- 3. N-Queens with allDistinct ---- *)

  fun solveNQueens (n : int, findAll : bool) =
    let
      val st = S.create ()
      val qs = List.tabulate (n, fn _ => S.freshVar (st, range (1, n)))
      val diag1 = List.tabulate (n, fn i => S.freshVar (st, range (1 + i, n + i)))
      val diag2 = List.tabulate (n, fn i => S.freshVar (st, range (1 - i, n - i)))
      fun link ([], [], [], _) = true
        | link (q :: qr, d1 :: d1r, d2 :: d2r, i) =
            S.linear (st, [(ii 1, q), (ii ~1, d1)], S.Eq, ii (~i))
            andalso S.linear (st, [(ii 1, q), (ii ~1, d2)], S.Eq, ii i)
            andalso link (qr, d1r, d2r, i + 1)
        | link _ = false
      val ok =
        link (qs, diag1, diag2, 0)
        andalso S.allDistinct (st, qs)
        andalso S.allDistinct (st, diag1)
        andalso S.allDistinct (st, diag2)
      val sols = ref []
      val () =
        if ok then
          S.label (st, {vars = qs, sel = S.FirstFail, ord = S.Up, obj = S.NoObj})
            (fn sol => (sols := sol :: !sols; findAll))
        else ()
    in
      (ok, List.rev (!sols))
    end

  fun testNQueens () =
    let
      val (ok4, sols4) = solveNQueens (4, true)
      val (ok8, sols8) = solveNQueens (8, true)
      val (ok12, sols12) = solveNQueens (12, false)
      fun validQueens sol =
        let
          val vals = Vector.fromList (List.map (fn (_, v) => v) sol)
          val n = Vector.length vals
          fun okPair (i, j) =
            if i >= n then true
            else if j >= n then okPair (i + 1, i + 2)
            else
              let
                val a = Vector.sub (vals, i)
                val b = Vector.sub (vals, j)
                val diff = IntInf.abs (IntInf.- (a, b))
              in
                a <> b andalso diff <> ii (j - i) andalso okPair (i, j + 1)
              end
        in
          okPair (0, 1)
        end
    in
      check ("4-queens consistent", ok4);
      eqInt ("4-queens count", 2, List.length sols4);
      check ("4-queens valid", List.all validQueens sols4);
      check ("8-queens consistent", ok8);
      eqInt ("8-queens count", 92, List.length sols8);
      check ("8-queens valid", List.all validQueens sols8);
      check ("12-queens first solution", ok12 andalso List.length sols12 = 1 andalso List.all validQueens sols12)
    end

  (* ---- 4. 9x9 Sudoku ---- *)

  fun testSudoku () =
    let
      (* Classic non-trivial 9x9 Sudoku puzzle (0 = blank) *)
      val puzzle = Vector.fromList
        [5, 3, 0,  0, 7, 0,  0, 0, 0,
         6, 0, 0,  1, 9, 5,  0, 0, 0,
         0, 9, 8,  0, 0, 0,  0, 6, 0,
         8, 0, 0,  0, 6, 0,  0, 0, 3,
         4, 0, 0,  8, 0, 3,  0, 0, 1,
         7, 0, 0,  0, 2, 0,  0, 0, 6,
         0, 6, 0,  0, 0, 0,  2, 8, 0,
         0, 0, 0,  4, 1, 9,  0, 0, 5,
         0, 0, 0,  0, 8, 0,  0, 7, 9]
      val expected = Vector.fromList
        [5, 3, 4,  6, 7, 8,  9, 1, 2,
         6, 7, 2,  1, 9, 5,  3, 4, 8,
         1, 9, 8,  3, 4, 2,  5, 6, 7,
         8, 5, 9,  7, 6, 1,  4, 2, 3,
         4, 2, 6,  8, 5, 3,  7, 9, 1,
         7, 1, 3,  9, 2, 4,  8, 5, 6,
         9, 6, 1,  5, 3, 7,  2, 8, 4,
         2, 8, 7,  4, 1, 9,  6, 3, 5,
         3, 4, 5,  2, 8, 6,  1, 7, 9]
      val st = S.create ()
      val grid =
        Vector.tabulate (81, fn i =>
          let val clue = Vector.sub (puzzle, i)
          in S.freshVar (st, if clue = 0 then range (1, 9) else D.singleton (ii clue)) end)
      fun cell (r, c) = Vector.sub (grid, r * 9 + c)
      val okRows =
        List.all (fn r => S.allDistinct (st, List.tabulate (9, fn c => cell (r, c))))
                 (List.tabulate (9, fn i => i))
      val okCols =
        List.all (fn c => S.allDistinct (st, List.tabulate (9, fn r => cell (r, c))))
                 (List.tabulate (9, fn i => i))
      val okBoxes =
        List.all
          (fn b =>
             let val br = (b div 3) * 3 val bc = (b mod 3) * 3
             in S.allDistinct (st, List.tabulate (9, fn k => cell (br + k div 3, bc + k mod 3))) end)
          (List.tabulate (9, fn i => i))
      val allVars = Vector.foldr op:: [] grid
      val sols = collectAll (st, {vars = allVars, sel = S.FirstFailConstrained, ord = S.Up, obj = S.NoObj})
    in
      check ("sudoku constraints ok", okRows andalso okCols andalso okBoxes);
      eqInt ("sudoku unique solution", 1, List.length sols);
      case sols of
        [sol] =>
          let
            val got = Vector.fromList (List.map (fn (_, x) => IntInf.toInt x) sol)
          in
            check ("sudoku matches expected", Vector.collate Int.compare (got, expected) = EQUAL)
          end
      | _ => ()
    end

  (* ---- 5. Regin allDistinct domain consistency & unbounded fallback ---- *)

  fun testAllDistinctPruning () =
    let
      (* Hall pair: x0, x1 in {1, 2}, x2 in {1, 2, 3} => x2 immediately pruned to {3} *)
      val st = S.create ()
      val x0 = S.freshVar (st, range (1, 2))
      val x1 = S.freshVar (st, range (1, 2))
      val x2 = S.freshVar (st, range (1, 3))
      val ok1 = S.allDistinct (st, [x0, x1, x2])

      (* Hall triple: {1,2}, {2,3}, {1,3}, {1,2,3,4,5} => x3 immediately pruned to {4,5} *)
      val st2 = S.create ()
      val a0 = S.freshVar (st2, D.fromList (List.map ii [1, 2]))
      val a1 = S.freshVar (st2, D.fromList (List.map ii [2, 3]))
      val a2 = S.freshVar (st2, D.fromList (List.map ii [1, 3]))
      val a3 = S.freshVar (st2, range (1, 5))
      val ok2 = S.allDistinct (st2, [a0, a1, a2, a3])

      (* Unbounded variable alongside Hall pair still prunes *)
      val st3 = S.create ()
      val u0 = S.freshVar (st3, range (1, 2))
      val u1 = S.freshVar (st3, range (1, 2))
      val u2 = S.freshVar (st3, range (1, 3))
      val u3 = S.freshVar (st3, D.universal)
      val ok3 = S.allDistinct (st3, [u0, u1, u2, u3])

      (* Duplicate variable fails *)
      val st4 = S.create ()
      val d0 = S.freshVar (st4, range (1, 5))
      val ok4 = S.allDistinct (st4, [d0, d0])
    in
      check ("Hall pair ok", ok1);
      check ("Hall pair prunes x2 to {3}", D.equal (S.domain (st, x2), D.singleton (ii 3)));
      check ("Hall triple ok", ok2);
      check ("Hall triple prunes a3 to {4,5}", D.equal (S.domain (st2, a3), range (4, 5)));
      check ("unbounded fallback ok", ok3);
      check ("unbounded fallback still prunes u2 to {3}", D.equal (S.domain (st3, u2), D.singleton (ii 3)));
      check ("duplicate variable fails", not ok4)
    end

  (* ---- 6. globalCardinality ---- *)

  fun testGlobalCardinality () =
    let
      (* Magic sequence of length 5: x_i = count of i in [x_0..x_4]. Unique: [2,1,2,0,0] *)
      val st = S.create ()
      val xs = List.tabulate (5, fn _ => S.freshVar (st, range (0, 4)))
      val counts = List.tabulate (5, fn i => (ii i, List.nth (xs, i)))
      val ok = S.globalCardinality (st, xs, counts, true)
      val sols = collectAll (st, {vars = xs, sel = S.FirstFail, ord = S.Up, obj = S.NoObj})

      (* Flow-based pruning without labeling: x0,x1 in {1,2}, x2 in {1,2,3}, counts [(1,1),(2,1),(3,1)] *)
      val st2 = S.create ()
      val y0 = S.freshVar (st2, range (1, 2))
      val y1 = S.freshVar (st2, range (1, 2))
      val y2 = S.freshVar (st2, range (1, 3))
      val c1 = S.freshVar (st2, D.singleton (ii 1))
      val c2 = S.freshVar (st2, D.singleton (ii 1))
      val c3 = S.freshVar (st2, D.singleton (ii 1))
      val ok2 = S.globalCardinality (st2, [y0, y1, y2], [(ii 1, c1), (ii 2, c2), (ii 3, c3)], true)

      (* Open GCC: 3 vars in 1..3, exactly one 1 and one 2; remaining var must be 3 *)
      val st3 = S.create ()
      val z0 = S.freshVar (st3, range (1, 3))
      val z1 = S.freshVar (st3, range (1, 3))
      val z2 = S.freshVar (st3, range (1, 3))
      val k1 = S.freshVar (st3, D.singleton (ii 1))
      val k2 = S.freshVar (st3, D.singleton (ii 1))
      val ok3 = S.globalCardinality (st3, [z0, z1, z2], [(ii 1, k1), (ii 2, k2)], false)
      val sols3 = collectAll (st3, {vars = [z0, z1, z2], sel = S.Leftmost, ord = S.Up, obj = S.NoObj})
    in
      check ("magic sequence ok", ok);
      eqInt ("magic sequence unique", 1, List.length sols);
      check ("magic sequence [2,1,2,0,0]",
             case sols of [s] => List.map #2 s = List.map ii [2, 1, 2, 0, 0] | _ => false);
      check ("GCC flow pruning ok", ok2);
      check ("GCC flow prunes y2 to {3}", D.equal (S.domain (st2, y2), D.singleton (ii 3)));
      check ("open GCC ok", ok3);
      eqInt ("open GCC permutations of (1,2,3)", 6, List.length sols3)
    end

  (* ---- 7. element (1-based) ---- *)

  fun testElement () =
    let
      val st = S.create ()
      val arr = Vector.fromList
        [S.freshVar (st, D.singleton (ii 10)),
         S.freshVar (st, range (20, 25)),
         S.freshVar (st, D.singleton (ii 30)),
         S.freshVar (st, D.singleton (ii 22))]
      val idx = S.freshVar (st, range (0, 10))
      val v = S.freshVar (st, D.fromList (List.map ii [22, 99]))
      val ok = S.element (st, idx, arr, v)
      val idxAfter = S.domain (st, idx)
      val vAfter = S.domain (st, v)
      (* Now fix idx = 2 => arr[1] must become {22}! *)
      val ok2 = S.constrainDomain (st, idx, D.singleton (ii 2))
    in
      check ("element ok", ok);
      check ("idx pruned to {2, 4} (1-based)", D.equal (idxAfter, D.fromList (List.map ii [2, 4])));
      check ("val pruned to {22}", D.equal (vAfter, D.singleton (ii 22)));
      check ("fixing idx=2 propagates to arr[1]", ok2 andalso D.equal (S.domain (st, Vector.sub (arr, 1)), D.singleton (ii 22)))
    end

  (* ---- 8. tuplesIn (STR2) ---- *)

  fun testTuplesIn () =
    let
      val st = S.create ()
      val a = S.freshVar (st, range (1, 5))
      val b = S.freshVar (st, range (1, 5))
      val c = S.freshVar (st, range (1, 5))
      val allowed = List.map (List.map ii) [[1, 2, 3], [1, 4, 5], [3, 2, 5]]
      val ok = S.tuplesIn (st, [[a, b, c]], allowed)
      val aDom = S.domain (st, a)
      val bDom = S.domain (st, b)
      val cDom = S.domain (st, c)
      (* Checkpoint, narrow b = 4 => must force a = 1, c = 5, then restore! *)
      val cp = S.checkpoint st
      val okB = S.constrainDomain (st, b, D.singleton (ii 4))
      val aNar = S.domain (st, a)
      val cNar = S.domain (st, c)
      val () = S.restore (st, cp)
      val sols = collectAll (st, {vars = [a, b, c], sel = S.Leftmost, ord = S.Up, obj = S.NoObj})
    in
      check ("tuplesIn ok", ok);
      check ("a pruned to {1,3}", D.equal (aDom, D.fromList (List.map ii [1, 3])));
      check ("b pruned to {2,4}", D.equal (bDom, D.fromList (List.map ii [2, 4])));
      check ("c pruned to {3,5}", D.equal (cDom, D.fromList (List.map ii [3, 5])));
      check ("narrow b=4 forces a=1, c=5", okB andalso D.equal (aNar, D.singleton (ii 1)) andalso D.equal (cNar, D.singleton (ii 5)));
      eqInt ("restore preserves all 3 tuples", 3, List.length sols)
    end

  (* ---- 9. cumulative scheduling ---- *)

  fun testCumulative () =
    let
      (* 3 tasks: T0 fixed [2, 5) height 2; T1 dur 2 height 2; T2 dur 2 height 1; limit = 3.
         T0 has compulsory part [2,5) height 2, so T1 (height 2) CANNOT overlap [2,5)!
         With T1 start in 0..6, T1 start must be pruned to {0, 5, 6}! *)
      val st = S.create ()
      val s0 = S.freshVar (st, D.singleton (ii 2))
      val d0 = S.freshVar (st, D.singleton (ii 3))
      val e0 = S.freshVar (st, range (0, 20))
      val h0 = S.freshVar (st, D.singleton (ii 2))

      val s1 = S.freshVar (st, range (0, 6))
      val d1 = S.freshVar (st, D.singleton (ii 2))
      val e1 = S.freshVar (st, range (0, 20))
      val h1 = S.freshVar (st, D.singleton (ii 2))

      val s2 = S.freshVar (st, range (0, 6))
      val d2 = S.freshVar (st, D.singleton (ii 2))
      val e2 = S.freshVar (st, range (0, 20))
      val h2 = S.freshVar (st, D.singleton (ii 1))

      val limit = S.freshVar (st, D.singleton (ii 3))
      val tasks =
        [{start = s0, dur = d0, end_ = e0, height = h0},
         {start = s1, dur = d1, end_ = e1, height = h1},
         {start = s2, dur = d2, end_ = e2, height = h2}]
      val ok = S.cumulative (st, tasks, limit)

      (* Energetic overload test: 3 tasks of dur 3, height 2 in [0..4], cap 3 -> energy 18 > 12 => immediate fail *)
      val st2 = S.create ()
      val cap2 = S.freshVar (st2, D.singleton (ii 3))
      val ovTasks =
        List.tabulate (3, fn _ =>
          {start = S.freshVar (st2, range (0, 1)),
           dur = S.freshVar (st2, D.singleton (ii 3)),
           end_ = S.freshVar (st2, range (3, 4)),
           height = S.freshVar (st2, D.singleton (ii 2))})
      val okOver = S.cumulative (st2, ovTasks, cap2)
    in
      check ("cumulative ok", ok);
      check ("e0 computed as 5", D.equal (S.domain (st, e0), D.singleton (ii 5)));
      check ("s1 pruned around compulsory part to {0, 5, 6}",
             D.equal (S.domain (st, s1), D.fromList (List.map ii [0, 5, 6])));
      check ("energetic overload detected immediately", not okOver)
    end

  (* ---- 10. circuit (1-based Hamiltonian cycle) ---- *)

  fun testCircuit () =
    let
      (* n = 1 *)
      val st1 = S.create ()
      val v1 = S.freshVar (st1, range (1, 5))
      val ok1 = S.circuit (st1, Vector.fromList [v1])

      (* n = 4: 3! = 6 Hamiltonian cycles *)
      val st4 = S.create ()
      val vs4 = Vector.tabulate (4, fn _ => S.freshVar (st4, range (1, 4)))
      val ok4 = S.circuit (st4, vs4)
      val sols4 = collectAll (st4, {vars = Vector.foldr op:: [] vs4, sel = S.Leftmost, ord = S.Up, obj = S.NoObj})

      (* Subtour pruning: in n=4, fix succ[1]=2 and succ[2]=3 => succ[3] cannot be 1 (would close 3-cycle)! *)
      val cp = S.checkpoint st4
      val okChain = S.constrainDomain (st4, Vector.sub (vs4, 0), D.singleton (ii 2))
                    andalso S.constrainDomain (st4, Vector.sub (vs4, 1), D.singleton (ii 3))
      val s3Dom = S.domain (st4, Vector.sub (vs4, 2))
      val s4Dom = S.domain (st4, Vector.sub (vs4, 3))
      val () = S.restore (st4, cp)

      (* Disconnected domain graph fails immediately: {1,2} <-> {1,2} and {3,4} <-> {3,4} *)
      val stDisc = S.create ()
      val d1 = S.freshVar (stDisc, range (1, 2))
      val d2 = S.freshVar (stDisc, range (1, 2))
      val d3 = S.freshVar (stDisc, range (3, 4))
      val d4 = S.freshVar (stDisc, range (3, 4))
      val okDisc = S.circuit (stDisc, Vector.fromList [d1, d2, d3, d4])
    in
      check ("circuit n=1 forces 1", ok1 andalso D.equal (S.domain (st1, v1), D.singleton (ii 1)));
      check ("circuit n=4 ok", ok4);
      eqInt ("circuit n=4 has 6 cycles", 6, List.length sols4);
      check ("subtour elimination forces 3->4 and 4->1",
             okChain andalso D.equal (s3Dom, D.singleton (ii 4)) andalso D.equal (s4Dom, D.singleton (ii 1)));
      check ("disconnected graph fails immediately", not okDisc)
    end

  (* ---- 11. automaton (layered DFA/NFA GAC) ---- *)

  fun testAutomaton () =
    let
      (* Binary strings of length 5 with NO two adjacent 1s, ending in 1.
         States: 0 = start/last was 0, 1 = last was 1. Accept: [1].
         Transitions: (0,0,0), (0,1,1), (1,0,0).
         Valid length-5 strings ending in 1 with no '11':
           00001, 00101, 01001, 10001, 10101 -> 5 strings!
         Also position 4 MUST be 1 and position 3 MUST be 0 immediately by GAC! *)
      val st = S.create ()
      val xs = List.tabulate (5, fn _ => S.freshVar (st, D.universal))
      val trans = [(0, ii 0, 0), (0, ii 1, 1), (1, ii 0, 0)]
      val ok = S.automaton (st, xs, 0, [1], trans)
      val x3Dom = S.domain (st, List.nth (xs, 3))
      val x4Dom = S.domain (st, List.nth (xs, 4))
      val sols = collectAll (st, {vars = xs, sel = S.Leftmost, ord = S.Up, obj = S.NoObj})
    in
      check ("automaton ok", ok);
      check ("GAC forces x4 = 1", D.equal (x4Dom, D.singleton (ii 1)));
      check ("GAC forces x3 = 0", D.equal (x3Dom, D.singleton (ii 0)));
      eqInt ("automaton solution count", 5, List.length sols)
    end

  (* ---- 12. lexChain ---- *)

  fun testLexChain () =
    let
      (* Two rows [a, b] <=_lex [c, d] where b = 5 and d = 2 (suffix cannot be <=),
         so Frisch GAC MUST immediately enforce strict a < c! *)
      val st = S.create ()
      val a = S.freshVar (st, range (1, 4))
      val b = S.freshVar (st, D.singleton (ii 5))
      val c = S.freshVar (st, range (1, 4))
      val d = S.freshVar (st, D.singleton (ii 2))
      val ok = S.lexChain (st, [[a, b], [c, d]])
      val aDom = S.domain (st, a)
      val cDom = S.domain (st, c)

      (* 3 rows of length 2 in {0, 1}: non-decreasing triples from 4 values = C(4+3-1, 3) = C(6,3) = 20 *)
      val st2 = S.create ()
      val rows = List.tabulate (3, fn _ => [S.freshVar (st2, range (0, 1)), S.freshVar (st2, range (0, 1))])
      val ok2 = S.lexChain (st2, rows)
      val allVars = List.concat rows
      val sols2 = collectAll (st2, {vars = allVars, sel = S.Leftmost, ord = S.Up, obj = S.NoObj})
    in
      check ("lexChain strict head ok", ok);
      check ("a pruned to 1..3", D.equal (aDom, range (1, 3)));
      check ("c pruned to 2..4", D.equal (cDom, range (2, 4)));
      check ("3-row lexChain ok", ok2);
      eqInt ("3-row lexChain count = C(6,3) = 20", 20, List.length sols2)
    end

  (* ---- 13. Reification and Booleans ---- *)

  fun testReification () =
    let
      (* Generic reify: b <=> (x < y) *)
      val st = S.create ()
      val x = S.freshVar (st, range (1, 5))
      val y = S.freshVar (st, range (1, 5))
      val b = S.freshVar (st, range (0, 1))
      val ok = S.reify (st, b,
        fn s => S.linear (s, [(ii 1, x), (ii ~1, y)], S.Lt, ii 0),
        fn s => S.linear (s, [(ii 1, x), (ii ~1, y)], S.Ge, ii 0))
      val cp = S.checkpoint st
      (* Force x in 1..2, y in 4..5 => b must immediately become 1! *)
      val ok1 = S.constrainDomain (st, x, range (1, 2)) andalso S.constrainDomain (st, y, range (4, 5))
      val b1 = S.domain (st, b)
      val () = S.restore (st, cp)
      (* Force b = 0 and x = 2 => y must immediately become 1..2! *)
      val ok2 = S.constrainDomain (st, b, D.singleton (ii 0)) andalso S.constrainDomain (st, x, D.singleton (ii 2))
      val y2 = S.domain (st, y)
      val () = S.restore (st, cp)

      (* Boolean connectives + reifyLinear: count how many of x1,x2,x3 are >= 3 *)
      val stB = S.create ()
      val x1 = S.freshVar (stB, range (1, 4))
      val x2 = S.freshVar (stB, range (1, 4))
      val x3 = S.freshVar (stB, range (1, 4))
      val b1v = S.freshVar (stB, range (0, 1))
      val b2v = S.freshVar (stB, range (0, 1))
      val b3v = S.freshVar (stB, range (0, 1))
      val bAnd = S.freshVar (stB, range (0, 1))
      val bOr = S.freshVar (stB, range (0, 1))
      val okB =
        S.reifyLinear (stB, b1v, [(ii 1, x1)], S.Ge, ii 3)
        andalso S.reifyLinear (stB, b2v, [(ii 1, x2)], S.Ge, ii 3)
        andalso S.reifyLinear (stB, b3v, [(ii 1, x3)], S.Ge, ii 3)
        andalso S.boolAnd (stB, bAnd, b1v, b2v)
        andalso S.boolOr (stB, bOr, bAnd, b3v)
        andalso S.constrainDomain (stB, bOr, D.singleton (ii 0))
      (* bOr = 0 => bAnd = 0 and b3v = 0 => x3 in 1..2! *)
    in
      check ("reify ok", ok);
      check ("entailment sets b = 1", ok1 andalso D.equal (b1, D.singleton (ii 1)));
      check ("b = 0 propagates y <= 2", ok2 andalso D.equal (y2, range (1, 2)));
      check ("bool chain ok", okB);
      check ("bOr = 0 forces b3 = 0 and x3 in 1..2",
             D.equal (S.domain (stB, b3v), D.singleton (ii 0))
             andalso D.equal (S.domain (stB, x3), range (1, 2)))
    end

  (* ---- 14. Branch-and-bound optimization & search modes ---- *)

  fun testBranchAndBound () =
    let
      (* 0/1 knapsack: weights [2, 3, 4, 5], values [3, 4, 5, 7], cap = 7.
         Items (0,3): weight 7, value 10 (optimal!).
         Items (1,2): weight 7, value 9. *)
      val st = S.create ()
      val xs = List.tabulate (4, fn _ => S.freshVar (st, range (0, 1)))
      val valVar = S.freshVar (st, range (0, 20))
      val ok =
        S.linear (st, [(ii 2, List.nth (xs, 0)), (ii 3, List.nth (xs, 1)),
                       (ii 4, List.nth (xs, 2)), (ii 5, List.nth (xs, 3))], S.Le, ii 7)
        andalso S.linear (st, [(ii 3, List.nth (xs, 0)), (ii 4, List.nth (xs, 1)),
                               (ii 5, List.nth (xs, 2)), (ii 7, List.nth (xs, 3)),
                               (ii ~1, valVar)], S.Eq, ii 0)
      val maxIncumbents = collectAll (st, {vars = xs @ [valVar], sel = S.FirstFail, ord = S.Up, obj = S.Maximize valVar})
      val maxVals = List.map (fn s => lookup (valVar, s)) maxIncumbents
      fun strictlyIncreasing (a :: (rest as b :: _)) = IntInf.< (a, b) andalso strictlyIncreasing rest
        | strictlyIncreasing _ = true

      (* Minimize x + y subject to x >= 1, y >= 2, x * y >= 12 -> min sum is 7 (3+4 or 4+3) *)
      val st2 = S.create ()
      val x = S.freshVar (st2, range (1, 10))
      val y = S.freshVar (st2, range (2, 10))
      val prod = S.freshVar (st2, range (12, 100))
      val sum = S.freshVar (st2, range (0, 30))
      val ok2 =
        S.mul (st2, x, y, prod)
        andalso S.linear (st2, [(ii 1, x), (ii 1, y), (ii ~1, sum)], S.Eq, ii 0)
      val minIncumbents = collectAll (st2, {vars = [x, y], sel = S.MinBound, ord = S.Bisect, obj = S.Minimize sum})
      val lastMin =
        case List.rev minIncumbents of
          s :: _ => IntInf.+ (lookup (x, s), lookup (y, s))
        | [] => ii ~1

      (* Test early termination (onSolution returns false after 1 solution) *)
      val earlyCount = ref 0
      val () =
        S.label (st, {vars = xs, sel = S.MaxBound, ord = S.Down, obj = S.NoObj})
          (fn _ => (earlyCount := !earlyCount + 1; false))

      (* Test Bisect on negative domains [-3..1] *)
      val stNeg = S.create ()
      val nv = S.freshVar (stNeg, range (~3, 1))
      val negSols = collectAll (stNeg, {vars = [nv], sel = S.Leftmost, ord = S.Bisect, obj = S.NoObj})
    in
      check ("knapsack ok", ok);
      check ("maximize incumbents strictly increasing", strictlyIncreasing maxVals);
      check ("maximize optimum = 10", case List.rev maxVals of v :: _ => v = ii 10 | [] => false);
      check ("minimize ok", ok2);
      eqInf ("minimize x+y with x*y>=12 is 7", ii 7, lastMin);
      eqInt ("early stop yields 1 solution", 1, !earlyCount);
      check ("Bisect on negative domain [-3..1]",
             List.map (fn s => lookup (nv, s)) negSols = List.map ii [~3, ~2, ~1, 0, 1]);
      (* Verify store left completely clean after label *)
      check ("label restores store", D.equal (S.domain (st, valVar), range (0, 19)))
    end

  (* ---- 15. Arithmetic edge cases, unbounded termination, checkpoint/restore & degree ---- *)

  fun testArithAndTrail () =
    let
      (* GCD infeasibility: 2*x + 4*y = 3 fails immediately *)
      val st = S.create ()
      val x = S.freshVar (st, range (0, 100))
      val y = S.freshVar (st, range (0, 100))
      val cp0 = S.checkpoint st
      val okGcd = S.linear (st, [(ii 2, x), (ii 4, y)], S.Eq, ii 3)
      val () = S.restore (st, cp0)
      val degAfterRestore = S.degree (st, x)

      (* Add a propagator, check degree, checkpoint, add another, check degree, restore *)
      val okLin = S.linear (st, [(ii 1, x), (ii ~1, y)], S.Lt, ii 0)
      val deg1 = S.degree (st, x)
      val cp1 = S.checkpoint st
      val z = S.freshVar (st, range (0, 100))
      val okLin2 = S.linear (st, [(ii 1, x), (ii 1, z)], S.Eq, ii 50)
      val deg2 = S.degree (st, x)
      val () = S.restore (st, cp1)
      val deg1Again = S.degree (st, x)

      (* Unbounded propagation cycle x >= 0, y >= 0, x < y, y < x must terminate! *)
      val stInf = S.create ()
      val ix = S.freshVar (stInf, D.interval (fin 0, D.PosInf))
      val iy = S.freshVar (stInf, D.interval (fin 0, D.PosInf))
      val _ = S.linear (stInf, [(ii 1, ix), (ii ~1, iy)], S.Lt, ii 0)
      val _ = S.linear (stInf, [(ii 1, iy), (ii ~1, ix)], S.Lt, ii 0)

      (* Non-linear: x * x = 16 -> x in {-4, 4} *)
      val stSq = S.create ()
      val sx = S.freshVar (stSq, range (~10, 10))
      val sz = S.freshVar (stSq, D.singleton (ii 16))
      val okSq = S.mul (stSq, sx, sx, sz)
      val sqSols = collectAll (stSq, {vars = [sx], sel = S.Leftmost, ord = S.Up, obj = S.NoObj})

      (* divMod vs quotRem on (-7, 2) *)
      val stDiv = S.create ()
      val dx = S.freshVar (stDiv, D.singleton (ii ~7))
      val dy = S.freshVar (stDiv, D.singleton (ii 2))
      val dq1 = S.freshVar (stDiv, D.universal)
      val dr1 = S.freshVar (stDiv, D.universal)
      val dq2 = S.freshVar (stDiv, D.universal)
      val dr2 = S.freshVar (stDiv, D.universal)
      val okDiv = S.divMod (stDiv, dx, dy, dq1, dr1) andalso S.quotRem (stDiv, dx, dy, dq2, dr2)
    in
      check ("2x + 4y = 3 infeasible via GCD", not okGcd);
      eqInt ("restore after failed linear resets degree to 0", 0, degAfterRestore);
      check ("x < y ok", okLin);
      eqInt ("degree after 1 constraint", 1, deg1);
      check ("x + z = 50 ok", okLin2);
      eqInt ("degree after 2 constraints", 2, deg2);
      eqInt ("degree restored to 1", 1, deg1Again);
      check ("freshVar after restore gets same id", S.freshVar (st, range (0, 1)) = z);
      check ("unbounded cycle terminated cleanly", true);
      check ("square x*x = 16 ok", okSq);
      check ("square solutions [-4, 4]", List.map (fn s => lookup (sx, s)) sqSols = List.map ii [~4, 4]);
      check ("divMod & quotRem exact on (~7, 2)",
             okDiv
             andalso D.equal (S.domain (stDiv, dq1), D.singleton (ii ~4))
             andalso D.equal (S.domain (stDiv, dr1), D.singleton (ii 1))
             andalso D.equal (S.domain (stDiv, dq2), D.singleton (ii ~3))
             andalso D.equal (S.domain (stDiv, dr2), D.singleton (ii ~1)))
    end

  fun testBudgets () =
    let
      val st = S.create ()
      val q0 = S.freshVar (st, range (0, 3))
      val q1 = S.freshVar (st, range (0, 3))
      val q2 = S.freshVar (st, range (0, 3))
      val q3 = S.freshVar (st, range (0, 3))
      val () = check ("allDistinct 4-queens", S.allDistinct (st, [q0, q1, q2, q3]))
      val () = List.app (fn (i, qi) =>
        List.app (fn (j, qj) =>
          if i < j then
            ignore (S.linear (st, [(ii 1, qi), (ii ~1, qj)], S.Neq, ii (i - j))
                    andalso S.linear (st, [(ii 1, qi), (ii ~1, qj)], S.Neq, ii (j - i)))
          else ()) [(0, q0), (1, q1), (2, q2), (3, q3)]) [(0, q0), (1, q1), (2, q2), (3, q3)]

      val hitNodes =
        (S.labelWithBudget {maxPropSteps = 100000, maxSearchNodes = 3}
           (st, {vars = [q0, q1, q2, q3], sel = S.Leftmost, ord = S.Up, obj = S.NoObj})
           (fn _ => true);
         false)
        handle S.BudgetExceeded _ => true

      val hitProps =
        (S.labelWithBudget {maxPropSteps = 2, maxSearchNodes = 100000}
           (st, {vars = [q0, q1, q2, q3], sel = S.Leftmost, ord = S.Up, obj = S.NoObj})
           (fn _ => true);
         false)
        handle S.BudgetExceeded _ => true

      val sols = collectAll (st, {vars = [q0, q1, q2, q3], sel = S.FirstFail, ord = S.Up, obj = S.NoObj})
    in
      check ("labelWithBudget hits maxSearchNodes", hitNodes);
      check ("labelWithBudget hits maxPropSteps", hitProps);
      eqInt ("store restored after BudgetExceeded (4-queens = 2 sols)", 2, List.length sols)
    end

  fun testAuditRegressions () =
    let
      fun raisesSubscript f = (ignore (f ()); false) handle Subscript => true
      fun raisesDomain f = (ignore (f ()); false) handle Domain => true

      (* 1. reify propagates watchers on b and marks store failed when branch returns false *)
      val stR1 = S.create ()
      val rb = S.freshVar (stR1, range (0, 1))
      val rnb = S.freshVar (stR1, range (0, 1))
      val () = check ("reify-watch-not", S.boolNot (stR1, rb, rnb))
      val () = check ("reify-const-true", S.reify (stR1, rb, fn _ => true, fn _ => false))
      val () = check ("reify-propagated-watcher",
                      D.equal (S.domain (stR1, rb), D.singleton (ii 1))
                      andalso D.equal (S.domain (stR1, rnb), D.singleton (ii 0)))

      val stR2 = S.create ()
      val rb2 = S.freshVar (stR2, D.singleton (ii 1))
      val () = check ("reify-false-branch-fails", not (S.reify (stR2, rb2, fn _ => false, fn _ => true)))
      val () = check ("reify-false-marks-store-failed", not (S.propagate stR2))
      val () = eqInt ("reify-false-zero-solutions", 0,
                      List.length (collectAll (stR2, {vars = [rb2], sel = S.Leftmost, ord = S.Up, obj = S.NoObj})))

      (* 2. element aliasing GAC: arr = #[idx, y], valVar = 2 => idx = 2 immediately *)
      val stEl1 = S.create ()
      val eIdx1 = S.freshVar (stEl1, range (1, 2))
      val eY1 = S.freshVar (stEl1, D.singleton (ii 2))
      val eVal1 = S.freshVar (stEl1, D.singleton (ii 2))
      val () = check ("element-alias-arr-ok", S.element (stEl1, eIdx1, Vector.fromList [eIdx1, eY1], eVal1))
      val () = check ("element-alias-arr-gac", D.equal (S.domain (stEl1, eIdx1), D.singleton (ii 2)))

      (* element aliasing GAC: idx = valVar, arr = #[2, 2] => idx = 2 immediately *)
      val stEl2 = S.create ()
      val eIdx2 = S.freshVar (stEl2, range (1, 2))
      val eA = S.freshVar (stEl2, D.singleton (ii 2))
      val eB = S.freshVar (stEl2, D.singleton (ii 2))
      val () = check ("element-alias-val-ok", S.element (stEl2, eIdx2, Vector.fromList [eA, eB], eIdx2))
      val () = check ("element-alias-val-gac", D.equal (S.domain (stEl2, eIdx2), D.singleton (ii 2)))

      (* 3. Boolean aliasing: r = x / r = y in boolXor, boolEquiv, boolImp *)
      val stBool = S.create ()
      val bx = S.freshVar (stBool, range (0, 1))
      val by = S.freshVar (stBool, range (0, 1))
      val () = check ("boolXor r=x forces y=0",
                      S.boolXor (stBool, bx, bx, by)
                      andalso D.equal (S.domain (stBool, by), D.singleton (ii 0)))
      val stBool2 = S.create ()
      val ex = S.freshVar (stBool2, range (0, 1))
      val ey = S.freshVar (stBool2, range (0, 1))
      val () = check ("boolEquiv r=x forces y=1",
                      S.boolEquiv (stBool2, ex, ex, ey)
                      andalso D.equal (S.domain (stBool2, ey), D.singleton (ii 1)))
      val stBool3 = S.create ()
      val ix = S.freshVar (stBool3, range (0, 1))
      val iy = S.freshVar (stBool3, range (0, 1))
      val () = check ("boolImp r=x forces x=1, y=1",
                      S.boolImp (stBool3, ix, ix, iy)
                      andalso D.equal (S.domain (stBool3, ix), D.singleton (ii 1))
                      andalso D.equal (S.domain (stBool3, iy), D.singleton (ii 1)))
      val stBool4 = S.create ()
      val jx = S.freshVar (stBool4, range (0, 1))
      val jy = S.freshVar (stBool4, range (0, 1))
      val () = check ("boolImp r=y enforces x+y>=1", S.boolImp (stBool4, jy, jx, jy))
      val () = eqInt ("boolImp r=y has 3 solutions", 3,
                      List.length (collectAll (stBool4, {vars = [jx, jy], sel = S.Leftmost, ord = S.Up, obj = S.NoObj})))

      (* 4. reifyLinear GCD & hole disentailment *)
      val stRL = S.create ()
      val lx = S.freshVar (stRL, D.fromList (List.map ii [1, 3]))
      val ly = S.freshVar (stRL, range (0, 5))
      val bGcdEq = S.freshVar (stRL, range (0, 1))
      val bGcdNeq = S.freshVar (stRL, range (0, 1))
      val bHole = S.freshVar (stRL, range (0, 1))
      val () = check ("reifyLinear GCD Eq => 0",
                      S.reifyLinear (stRL, bGcdEq, [(ii 2, lx), (ii 4, ly)], S.Eq, ii 3)
                      andalso D.equal (S.domain (stRL, bGcdEq), D.singleton (ii 0)))
      val () = check ("reifyLinear GCD Neq => 1",
                      S.reifyLinear (stRL, bGcdNeq, [(ii 2, lx), (ii 4, ly)], S.Neq, ii 3)
                      andalso D.equal (S.domain (stRL, bGcdNeq), D.singleton (ii 1)))
      val () = check ("reifyLinear single-var hole => 0",
                      S.reifyLinear (stRL, bHole, [(ii 1, lx)], S.Eq, ii 2)
                      andalso D.equal (S.domain (stRL, bHole), D.singleton (ii 0)))

      (* 5. Duplicate variables in linear and allDifferent *)
      val stDup = S.create ()
      val dx = S.freshVar (stDup, range (0, 10))
      val () = check ("x + x = 4 => x = 2",
                      S.linear (stDup, [(ii 1, dx), (ii 1, dx)], S.Eq, ii 4)
                      andalso D.equal (S.domain (stDup, dx), D.singleton (ii 2)))
      val stDup2 = S.create ()
      val dx2 = S.freshVar (stDup2, range (0, 10))
      val () = check ("allDifferent [x, x] fails", not (S.allDifferent (stDup2, [dx2, dx2])))

      (* 6. Out-of-range var raises Subscript even when store is failed *)
      val () = check ("linear checks var when failed",
                      raisesSubscript (fn () => S.linear (stDup2, [(ii 1, 99)], S.Eq, ii 0)))
      val () = check ("allDistinct checks var when failed",
                      raisesSubscript (fn () => S.allDistinct (stDup2, [99])))
      val () = check ("element checks var when failed",
                      raisesSubscript (fn () => S.element (stDup2, 99, Vector.fromList [dx2], dx2)))
      val () = check ("circuit checks var when failed",
                      raisesSubscript (fn () => S.circuit (stDup2, Vector.fromList [99])))
      val () = check ("propagateWithBudget negative raises Domain",
                      raisesDomain (fn () => S.propagateWithBudget {maxPropSteps = ~1, maxSearchNodes = 1} stDup))

      (* 7. FdDomain multi-interval add (>32 intervals) & scale canonical *)
      val evens = D.fromList (List.tabulate (40, fn i => ii (2 * i)))
      val sumEvens = D.add (evens, evens)
      val scaledPos = D.scale (ii 3, D.fromIntervals [(D.NegInf, fin ~2), (fin 1, fin 2), (fin 5, D.PosInf)])
      val scaledNeg = D.scale (ii ~2, D.fromIntervals [(fin 1, fin 2), (fin 5, fin 6)])
      val () = check ("add >32 intervals sound enclosure",
                      D.equal (sumEvens, range (0, 156)))
      val () = check ("scale positive preserves canonical gaps & infinities",
                      D.intervals scaledPos = [(D.NegInf, fin ~6), (fin 3, fin 6), (fin 15, D.PosInf)])
      val () = check ("scale negative reverses canonical intervals",
                      D.intervals scaledNeg = [(fin ~12, fin ~10), (fin ~4, fin ~2)])

      (* 8. divMod/quotRem with zero in divisor and aliasing x = y *)
      val stDM = S.create ()
      val mx = S.freshVar (stDM, range (~3, 3))
      val mq = S.freshVar (stDM, range (~5, 5))
      val mr = S.freshVar (stDM, range (~5, 5))
      val () = check ("divMod alias x=y excludes 0", S.divMod (stDM, mx, mx, mq, mr))
      val dmSols = collectAll (stDM, {vars = [mx, mq, mr], sel = S.Leftmost, ord = S.Up, obj = S.NoObj})
      val () = eqInt ("divMod x=y has 6 solutions (x in -3..-1, 1..3)", 6, List.length dmSols)
      val () = check ("divMod x=y always q=1, r=0",
                      List.all (fn s => lookup (mq, s) = ii 1 andalso lookup (mr, s) = ii 0) dmSols)

      (* 9. Up/Down labeling + active reify probes over wide domain preserves trail/epoch consistency *)
      val stEp = S.create ()
      val ev = S.freshVar (stEp, range (1, 50))
      val eb1 = S.freshVar (stEp, range (0, 1))
      val eb2 = S.freshVar (stEp, range (0, 1))
      val er = S.freshVar (stEp, D.singleton (ii 1))
      val () = check ("epoch-reify-ok",
                      S.reify (stEp, eb1,
                        fn s => S.linear (s, [(ii 1, ev)], S.Eq, ii 47),
                        fn s => S.linear (s, [(ii 1, ev)], S.Neq, ii 47))
                      andalso S.reify (stEp, eb2,
                        fn s => S.linear (s, [(ii 1, ev)], S.Eq, ii 48),
                        fn s => S.linear (s, [(ii 1, ev)], S.Neq, ii 48))
                      andalso S.boolOr (stEp, er, eb1, eb2))
      val epUp = collectAll (stEp, {vars = [ev], sel = S.Leftmost, ord = S.Up, obj = S.NoObj})
      val epDown = collectAll (stEp, {vars = [ev], sel = S.Leftmost, ord = S.Down, obj = S.NoObj})
      val () = check ("epoch-reify-up-finds-47-48",
                      List.map (fn s => lookup (ev, s)) epUp = [ii 47, ii 48])
      val () = check ("epoch-reify-down-finds-48-47",
                      List.map (fn s => lookup (ev, s)) epDown = [ii 48, ii 47])
      val () = check ("epoch-reify-restored",
                      D.equal (S.domain (stEp, ev), range (1, 50))
                      andalso D.equal (S.domain (stEp, eb1), range (0, 1))
                      andalso D.equal (S.domain (stEp, eb2), range (0, 1)))
    in
      ()
    end

  val tests =
    Test.describe "fd"
      [Test.it "domain/basics" testDomainBasics,
       Test.it "domain/arithmetic" testDomainArith,
       Test.it "csp/send-more-money" testSendMoreMoney,
       Test.it "csp/n-queens" testNQueens,
       Test.it "csp/sudoku-9x9" testSudoku,
       Test.it "global/allDistinct-regin" testAllDistinctPruning,
       Test.it "global/globalCardinality" testGlobalCardinality,
       Test.it "global/element" testElement,
       Test.it "global/tuplesIn" testTuplesIn,
       Test.it "global/cumulative" testCumulative,
       Test.it "global/circuit" testCircuit,
       Test.it "global/automaton" testAutomaton,
       Test.it "global/lexChain" testLexChain,
       Test.it "reify/booleans" testReification,
       Test.it "search/branch-and-bound" testBranchAndBound,
       Test.it "arith-and-trail" testArithAndTrail,
       Test.it "budgets" testBudgets,
       Test.it "audit-regressions" testAuditRegressions]
end

structure FdMain = Main (struct val name = "fd" val tests = FdTest.tests end)
val () = FdMain.main ()
