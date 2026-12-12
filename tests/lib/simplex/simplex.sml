(* libraries: test/unit rational *)
(* Unit tests for lib/simplex: RationalSimplex and FloatSimplex feasibility,
   strict epsilon-infinitesimal inequalities, Beale's cycling LP (Bland's rule),
   entailment, fixedValue, inf/sup, minimize/maximize, checkpoint/restore,
   branch-and-bound bbInf, and Fourier-Motzkin projection with redundancy
   removal. *)
structure SimplexTest =
struct
  structure R = Rational
  structure RS = RationalSimplex
  structure FS = FloatSimplex

  fun q (p, d) = R.make (IntInf.fromInt p, IntInf.fromInt d)
  fun qi n = R.fromInt n

  fun showROpt RS.Unbounded = "Unbounded"
    | showROpt RS.Infeasible = "Infeasible"
    | showROpt (RS.Optimal (v, s)) = "Optimal(" ^ R.toString v ^ ", " ^ Bool.toString s ^ ")"

  fun eqROpt (RS.Unbounded, RS.Unbounded) = true
    | eqROpt (RS.Infeasible, RS.Infeasible) = true
    | eqROpt (RS.Optimal (v1, s1), RS.Optimal (v2, s2)) = v1 = v2 andalso s1 = s2
    | eqROpt _ = false

  fun approx (a : real, b : real) : bool = Real.abs (a - b) <= 1.0E~6

  fun eqFOpt (FS.Unbounded, FS.Unbounded) = true
    | eqFOpt (FS.Infeasible, FS.Infeasible) = true
    | eqFOpt (FS.Optimal (v1, s1), FS.Optimal (v2, s2)) = approx (v1, v2) andalso s1 = s2
    | eqFOpt _ = false

  fun showFOpt FS.Unbounded = "Unbounded"
    | showFOpt FS.Infeasible = "Infeasible"
    | showFOpt (FS.Optimal (v, s)) = "Optimal(" ^ Real.toString v ^ ", " ^ Bool.toString s ^ ")"

  fun testBasicRational () =
    let
      val st = RS.create ()
      val x = RS.freshVar st
      val y = RS.freshVar st
    in
      Expect.that ("const-taut-le", RS.addConstraint (st, ([], qi 0), RS.LE));
      Expect.that ("const-taut-lt", RS.addConstraint (st, ([], qi ~1), RS.LT));
      (* Duplicate variable cancellation: 2x + 3x - 5x - 1 < 0 *)
      Expect.that ("dup-cancel", RS.addConstraint (st, ([(x, qi 2), (x, qi 3), (x, qi ~5)], qi ~1), RS.LT));
      (* 2x + y = 7, x - y = 2 => x = 3, y = 1 *)
      Expect.that ("eq1", RS.addConstraint (st, ([(x, qi 2), (y, qi 1)], qi ~7), RS.EQ));
      Expect.that ("eq2", RS.addConstraint (st, ([(x, qi 1), (y, qi ~1)], qi ~2), RS.EQ));
      Expect.eq (fn NONE => "NONE" | SOME r => "SOME " ^ R.toString r)
        ("fixed-x", SOME (qi 3), fn () => RS.fixedValue (st, x));
      Expect.eq (fn NONE => "NONE" | SOME r => "SOME " ^ R.toString r)
        ("fixed-y", SOME (qi 1), fn () => RS.fixedValue (st, y));
      Expect.that ("entailed-sum", RS.entailed (st, ([(x, qi 1), (y, qi 1)], qi ~4), RS.EQ));
      Expect.that ("not-entailed", not (RS.entailed (st, ([(x, qi 1)], qi ~4), RS.EQ)));
      (* Contradictory constraint makes store infeasible *)
      Expect.that ("infeasible-add", not (RS.addConstraint (st, ([(x, qi 1)], qi ~4), RS.EQ)));
      Expect.equal (eqROpt, showROpt) ("inf-infeasible", RS.Infeasible, fn () => RS.inf (st, ([(x, qi 1)], qi 0)));
      Expect.that ("entailed-infeasible", RS.entailed (st, ([], qi 1), RS.EQ));
      Expect.that ("fixed-infeasible", not (Option.isSome (RS.fixedValue (st, x))))
    end

  fun testStrictInfinitesimals () =
    let
      val st = RS.create ()
      val x = RS.freshVar st
      val y = RS.freshVar st
      val m0 = RS.checkpoint st
    in
      (* x > 0 and x < 0 => infeasible *)
      Expect.that ("x>0", RS.addConstraint (st, ([(x, qi 1)], qi 0), RS.GT));
      let val m1 = RS.checkpoint st in
        Expect.that ("x>0-and-x<0", not (RS.addConstraint (st, ([(x, qi 1)], qi 0), RS.LT)));
        RS.restore (st, m1)
      end;
      let val m1 = RS.checkpoint st in
        Expect.that ("x>0-and-x<=0", not (RS.addConstraint (st, ([(x, qi 1)], qi 0), RS.LE)));
        RS.restore (st, m1)
      end;
      let val m1 = RS.checkpoint st in
        Expect.that ("x>0-and-x=0", not (RS.addConstraint (st, ([(x, qi 1)], qi 0), RS.EQ)));
        RS.restore (st, m1)
      end;
      (* x > 0, x < 1 => open interval *)
      Expect.that ("x<1", RS.addConstraint (st, ([(x, qi 1)], qi ~1), RS.LT));
      Expect.equal (eqROpt, showROpt) ("inf-open", RS.Optimal (qi 0, true), fn () => RS.inf (st, ([(x, qi 1)], qi 0)));
      Expect.equal (eqROpt, showROpt) ("sup-open", RS.Optimal (qi 1, true), fn () => RS.sup (st, ([(x, qi 1)], qi 0)));
      Expect.that ("minimize-strict-fails", not (RS.minimize (st, ([(x, qi 1)], qi 0))));
      Expect.that ("maximize-strict-fails", not (RS.maximize (st, ([(x, qi 1)], qi 0))));
      Expect.that ("entails-x>=0", RS.entailed (st, ([(x, qi 1)], qi 0), RS.GE));
      Expect.that ("entails-x>0", RS.entailed (st, ([(x, qi 1)], qi 0), RS.GT));
      Expect.that ("not-entails-x>1/2", not (RS.entailed (st, ([(x, qi 1)], q (~1, 2)), RS.GT)));
      RS.restore (st, m0);

      (* x > 0, y > 0, x + y <= 0 => infeasible *)
      Expect.that ("x>0-2", RS.addConstraint (st, ([(x, qi 1)], qi 0), RS.GT));
      Expect.that ("y>0-2", RS.addConstraint (st, ([(y, qi 1)], qi 0), RS.GT));
      let val m1 = RS.checkpoint st in
        Expect.that ("x+y<=0-unsat", not (RS.addConstraint (st, ([(x, qi 1), (y, qi 1)], qi 0), RS.LE)));
        RS.restore (st, m1)
      end;
      Expect.that ("x+y<1", RS.addConstraint (st, ([(x, qi 1), (y, qi 1)], qi ~1), RS.LT));
      Expect.equal (eqROpt, showROpt) ("inf-x+y", RS.Optimal (qi 0, true),
        fn () => RS.inf (st, ([(x, qi 1), (y, qi 1)], qi 0)));
      Expect.equal (eqROpt, showROpt) ("sup-x+y", RS.Optimal (qi 1, true),
        fn () => RS.sup (st, ([(x, qi 1), (y, qi 1)], qi 0)));
      RS.restore (st, m0);

      (* Attained vs unattained coupled strict constraint:
         x >= 2, x >= y, y > 1 => inf x = 2 (NON-strict!)
         then adding y > 2 => inf x = 2 (STRICT!) *)
      Expect.that ("x>=2", RS.addConstraint (st, ([(x, qi 1)], qi ~2), RS.GE));
      Expect.that ("x>=y", RS.addConstraint (st, ([(x, qi 1), (y, qi ~1)], qi 0), RS.GE));
      Expect.that ("y>1", RS.addConstraint (st, ([(y, qi 1)], qi ~1), RS.GT));
      Expect.equal (eqROpt, showROpt) ("inf-attained", RS.Optimal (qi 2, false),
        fn () => RS.inf (st, ([(x, qi 1)], qi 0)));
      Expect.that ("y>2", RS.addConstraint (st, ([(y, qi 1)], qi ~2), RS.GT));
      Expect.equal (eqROpt, showROpt) ("inf-strict-implied", RS.Optimal (qi 2, true),
        fn () => RS.inf (st, ([(x, qi 1)], qi 0)))
    end

  (* Beale's 1955 cycling LP: causes naive Dantzig pivoting to cycle infinitely;
     Bland's rule must terminate at exact optimum -5/4. *)
  fun testBealeAntiCycling () =
    let
      val st = RS.create ()
      val x1 = RS.freshVar st
      val x2 = RS.freshVar st
      val x3 = RS.freshVar st
      val x4 = RS.freshVar st
      val obj = ([(x1, q (~3, 4)), (x2, qi 20), (x3, q (~1, 2)), (x4, qi 6)], qi 0)
    in
      Expect.that ("beale-x1>=0", RS.addConstraint (st, ([(x1, qi 1)], qi 0), RS.GE));
      Expect.that ("beale-x2>=0", RS.addConstraint (st, ([(x2, qi 1)], qi 0), RS.GE));
      Expect.that ("beale-x3>=0", RS.addConstraint (st, ([(x3, qi 1)], qi 0), RS.GE));
      Expect.that ("beale-x4>=0", RS.addConstraint (st, ([(x4, qi 1)], qi 0), RS.GE));
      Expect.that ("beale-c1",
        RS.addConstraint (st, ([(x1, q (1, 4)), (x2, qi ~8), (x3, qi ~1), (x4, qi 9)], qi 0), RS.LE));
      Expect.that ("beale-c2",
        RS.addConstraint (st, ([(x1, q (1, 2)), (x2, qi ~12), (x3, q (~1, 2)), (x4, qi 3)], qi 0), RS.LE));
      Expect.that ("beale-c3", RS.addConstraint (st, ([(x3, qi 1)], qi ~1), RS.LE));
      Expect.equal (eqROpt, showROpt) ("beale-opt", RS.Optimal (q (~5, 4), false), fn () => RS.inf (st, obj))
    end

  fun testOptimizationAndMinMax () =
    let
      val st = RS.create ()
      val x = RS.freshVar st
      val y = RS.freshVar st
      val obj = ([(x, qi 3), (y, qi 2)], qi 1)
    in
      (* Polygon: x >= 0, y >= 0, x + 2y <= 8, 3x + y <= 9.
         Vertices: (0,0)->1, (0,4)->9, (3,0)->10, (2,3)->13. *)
      Expect.that ("x>=0", RS.addConstraint (st, ([(x, qi 1)], qi 0), RS.GE));
      Expect.that ("y>=0", RS.addConstraint (st, ([(y, qi 1)], qi 0), RS.GE));
      Expect.equal (eqROpt, showROpt) ("unbounded-sup", RS.Unbounded, fn () => RS.sup (st, obj));
      Expect.that ("c1", RS.addConstraint (st, ([(x, qi 1), (y, qi 2)], qi ~8), RS.LE));
      Expect.that ("c2", RS.addConstraint (st, ([(x, qi 3), (y, qi 1)], qi ~9), RS.LE));
      Expect.equal (eqROpt, showROpt) ("inf-poly", RS.Optimal (qi 1, false), fn () => RS.inf (st, obj));
      Expect.equal (eqROpt, showROpt) ("sup-poly", RS.Optimal (qi 13, false), fn () => RS.sup (st, obj));
      let val m = RS.checkpoint st in
        Expect.that ("maximize-ok", RS.maximize (st, obj));
        Expect.eq (fn NONE => "NONE" | SOME r => R.toString r) ("max-fixes-x", SOME (qi 2),
          fn () => RS.fixedValue (st, x));
        Expect.eq (fn NONE => "NONE" | SOME r => R.toString r) ("max-fixes-y", SOME (qi 3),
          fn () => RS.fixedValue (st, y));
        RS.restore (st, m)
      end;
      Expect.that ("minimize-ok", RS.minimize (st, obj));
      Expect.eq (fn NONE => "NONE" | SOME r => R.toString r) ("min-fixes-x", SOME (qi 0),
        fn () => RS.fixedValue (st, x));
      Expect.eq (fn NONE => "NONE" | SOME r => R.toString r) ("min-fixes-y", SOME (qi 0),
        fn () => RS.fixedValue (st, y))
    end

  fun testCheckpointRestore () =
    let
      val st = RS.create ()
      val x = RS.freshVar st
      val y = RS.freshVar st
      val () = ignore (RS.addConstraint (st, ([(x, qi 1)], qi 0), RS.GE))
      val () = ignore (RS.addConstraint (st, ([(y, qi 1)], qi 0), RS.GE))
      val m0 = RS.checkpoint st
      val z = RS.freshVar st
      (* Force pivoting of new slacks and z into non-basic set *)
      val () = ignore (RS.addConstraint (st, ([(x, qi 1), (y, qi 1), (z, qi 1)], qi ~10), RS.EQ))
      val () = ignore (RS.addConstraint (st, ([(x, qi 1), (y, qi ~1)], qi ~4), RS.EQ))
      val () = ignore (RS.addConstraint (st, ([(z, qi 1)], qi ~2), RS.EQ))
      val m1 = RS.checkpoint st
    in
      Expect.eq (fn NONE => "NONE" | SOME r => R.toString r) ("before-restore-x", SOME (qi 6),
        fn () => RS.fixedValue (st, x));
      Expect.that ("make-infeasible", not (RS.addConstraint (st, ([(x, qi 1)], qi ~1), RS.LE)));
      Expect.equal (eqROpt, showROpt) ("infeasible-after-fail", RS.Infeasible,
        fn () => RS.inf (st, ([(x, qi 1)], qi 0)));
      RS.restore (st, m1);
      Expect.eq (fn NONE => "NONE" | SOME r => R.toString r) ("restored-m1-x", SOME (qi 6),
        fn () => RS.fixedValue (st, x));
      RS.restore (st, m0);
      Expect.equal (eqROpt, showROpt) ("restored-m0-sup", RS.Unbounded,
        fn () => RS.sup (st, ([(x, qi 1)], qi 0)));
      Expect.equal (eqROpt, showROpt) ("restored-m0-inf", RS.Optimal (qi 0, false),
        fn () => RS.inf (st, ([(x, qi 1)], qi 0)));
      Expect.that ("add-after-restore", RS.addConstraint (st, ([(x, qi 1), (y, qi 1)], qi ~3), RS.LE));
      Expect.equal (eqROpt, showROpt) ("sup-after-restore", RS.Optimal (qi 3, false),
        fn () => RS.sup (st, ([(x, qi 1)], qi 0)));
      Expect.raises ("restore-neg", fn Domain => true | _ => false, fn () => RS.restore (st, ~1));
      Expect.raises ("restore-future", fn Domain => true | _ => false,
        fn () => RS.restore (st, RS.checkpoint st + 1))
    end

  fun testBranchAndBound () =
    let
      (* 1. Classic 2-var integer program: min -(x+y) s.t. 2x+3y<=12, 3x+2y<=12, x,y>=0 *)
      val st = RS.create ()
      val x = RS.freshVar st
      val y = RS.freshVar st
      val () = ignore (RS.addConstraint (st, ([(x, qi 1)], qi 0), RS.GE))
      val () = ignore (RS.addConstraint (st, ([(y, qi 1)], qi 0), RS.GE))
      val () = ignore (RS.addConstraint (st, ([(x, qi 2), (y, qi 3)], qi ~12), RS.LE))
      val () = ignore (RS.addConstraint (st, ([(x, qi 3), (y, qi 2)], qi ~12), RS.LE))
      val obj = ([(x, qi ~1), (y, qi ~1)], qi 0)
      val res1 = RS.bbInf (st, [x, y], obj, qi 0)

      (* 2. Strict inequality MIP: x > 0, x integer => min x = 1 *)
      val st2 = RS.create ()
      val u = RS.freshVar st2
      val () = ignore (RS.addConstraint (st2, ([(u, qi 1)], qi 0), RS.GT))
      val res2 = RS.bbInf (st2, [u], ([(u, qi 1)], qi 0), qi 0)

      (* 3. Strict upper bound MIP: x < 5, x integer => min -x = -4 (x = 4) *)
      val st3 = RS.create ()
      val w = RS.freshVar st3
      val () = ignore (RS.addConstraint (st3, ([(w, qi 1)], qi ~5), RS.LT))
      val res3 = RS.bbInf (st3, [w], ([(w, qi ~1)], qi 0), qi 0)

      (* 4. Infeasible MIP with feasible LP: 0 < x < 1 *)
      val st4 = RS.create ()
      val v = RS.freshVar st4
      val () = ignore (RS.addConstraint (st4, ([(v, qi 1)], qi 0), RS.GT))
      val () = ignore (RS.addConstraint (st4, ([(v, qi 1)], qi ~1), RS.LT))
      val res4 = RS.bbInf (st4, [v], ([(v, qi 1)], qi 0), qi 0)

      (* 5. Mixed integer-continuous: x int, y real, x + 2y >= 7/2, y <= 1, x,y >= 0, min x+y => 11/4 (x=2) *)
      val st5 = RS.create ()
      val xi = RS.freshVar st5
      val yc = RS.freshVar st5
      val () = ignore (RS.addConstraint (st5, ([(xi, qi 1)], qi 0), RS.GE))
      val () = ignore (RS.addConstraint (st5, ([(yc, qi 1)], qi 0), RS.GE))
      val () = ignore (RS.addConstraint (st5, ([(yc, qi 1)], qi ~1), RS.LE))
      val () = ignore (RS.addConstraint (st5, ([(xi, qi 1), (yc, qi 2)], q (~7, 2)), RS.GE))
      val res5 = RS.bbInf (st5, [xi], ([(xi, qi 1), (yc, qi 1)], qi 0), qi 0)

      (* 6. 0-1 Knapsack: max 10x0 + 13x1 + 18x2 + 31x3 s.t. 2x0 + 3x1 + 4x2 + 7x3 <= 9
         Best: x0=1, x1=1, x2=1, x3=0 -> weight 9, value 41. *)
      val st6 = RS.create ()
      val k0 = RS.freshVar st6
      val k1 = RS.freshVar st6
      val k2 = RS.freshVar st6
      val k3 = RS.freshVar st6
      val () = List.app (fn kv => (ignore (RS.addConstraint (st6, ([(kv, qi 1)], qi 0), RS.GE));
                                   ignore (RS.addConstraint (st6, ([(kv, qi 1)], qi ~1), RS.LE))))
                        [k0, k1, k2, k3]
      val () = ignore (RS.addConstraint (st6, ([(k0, qi 2), (k1, qi 3), (k2, qi 4), (k3, qi 7)], qi ~9), RS.LE))
      val res6 = RS.bbInf (st6, [k0, k1, k2, k3],
                           ([(k0, qi ~10), (k1, qi ~13), (k2, qi ~18), (k3, qi ~31)], qi 0), qi 0)
    in
      (case res1 of
         SOME (v, [(_, xv), (_, yv)]) =>
           (Expect.eq R.toString ("mip1-val", qi ~4, fn () => v);
            Expect.that ("mip1-ints", R.isInt xv andalso R.isInt yv);
            Expect.eq R.toString ("mip1-sum", qi 4, fn () => R.+ (xv, yv)))
       | _ => Expect.fail "mip1 expected SOME");
      (* Verify bbInf restored st to its LP relaxation *)
      Expect.equal (eqROpt, showROpt) ("mip1-restored", RS.Optimal (q (~24, 5), false), fn () => RS.inf (st, obj));
      (case res2 of
         SOME (v, [(_, uv)]) =>
           (Expect.eq R.toString ("mip2-val", qi 1, fn () => v);
            Expect.eq R.toString ("mip2-u", qi 1, fn () => uv))
       | _ => Expect.fail "mip2 expected SOME (1, [(u, 1)])");
      (case res3 of
         SOME (v, [(_, wv)]) =>
           (Expect.eq R.toString ("mip3-val", qi ~4, fn () => v);
            Expect.eq R.toString ("mip3-w", qi 4, fn () => wv))
       | _ => Expect.fail "mip3 expected SOME (~4, [(w, 4)])");
      Expect.that ("mip4-infeasible", not (Option.isSome res4));
      (case res5 of
         SOME (v, [(_, xv)]) =>
           (Expect.eq R.toString ("mip5-val", q (11, 4), fn () => v);
            Expect.eq R.toString ("mip5-x", qi 2, fn () => xv))
       | _ => Expect.fail "mip5 expected SOME (11/4, [(xi, 2)])");
      (case res6 of
         SOME (v, [(_, v0), (_, v1), (_, v2), (_, v3)]) =>
           (Expect.eq R.toString ("knapsack-val", qi ~41, fn () => v);
            Expect.eq R.toString ("knapsack-v0", qi 1, fn () => v0);
            Expect.eq R.toString ("knapsack-v1", qi 1, fn () => v1);
            Expect.eq R.toString ("knapsack-v2", qi 1, fn () => v2);
            Expect.eq R.toString ("knapsack-v3", qi 0, fn () => v3))
       | _ => Expect.fail "knapsack expected SOME")
    end

  fun testProjection () =
    let
      (* 1. Transitive elimination with strict inequality: x < y, y <= z, keep [x, z] *)
      val st1 = RS.create ()
      val x1 = RS.freshVar st1
      val y1 = RS.freshVar st1
      val z1 = RS.freshVar st1
      val () = ignore (RS.addConstraint (st1, ([(x1, qi 1), (y1, qi ~1)], qi 0), RS.LT))
      val () = ignore (RS.addConstraint (st1, ([(y1, qi 1), (z1, qi ~1)], qi 0), RS.LE))
      val p1 = RS.project (st1, [x1, z1])

      (* 2. Implicit equality: x <= y, y <= z, z <= x, keep [x, z] => 1 EQ constraint x = z *)
      val st2 = RS.create ()
      val x2 = RS.freshVar st2
      val y2 = RS.freshVar st2
      val z2 = RS.freshVar st2
      val () = ignore (RS.addConstraint (st2, ([(x2, qi 1), (y2, qi ~1)], qi 0), RS.LE))
      val () = ignore (RS.addConstraint (st2, ([(y2, qi 1), (z2, qi ~1)], qi 0), RS.LE))
      val () = ignore (RS.addConstraint (st2, ([(z2, qi 1), (x2, qi ~1)], qi 0), RS.LE))
      val p2 = RS.project (st2, [x2, z2])

      (* 3. Redundancy removal: x >= 0, y >= 0, x + y <= 10, x <= 20, x + y <= 15 => 3 constraints *)
      val st3 = RS.create ()
      val x3 = RS.freshVar st3
      val y3 = RS.freshVar st3
      val () = ignore (RS.addConstraint (st3, ([(x3, qi 1)], qi 0), RS.GE))
      val () = ignore (RS.addConstraint (st3, ([(y3, qi 1)], qi 0), RS.GE))
      val () = ignore (RS.addConstraint (st3, ([(x3, qi 1), (y3, qi 1)], qi ~10), RS.LE))
      val () = ignore (RS.addConstraint (st3, ([(x3, qi 1)], qi ~20), RS.LE))
      val () = ignore (RS.addConstraint (st3, ([(x3, qi 1), (y3, qi 1)], qi ~15), RS.LE))
      val p3 = RS.project (st3, [x3, y3])

      (* 4. Empty keep_vars on feasible vs infeasible *)
      val pEmptySat = RS.project (st3, [])
      val st4 = RS.create ()
      val u4 = RS.freshVar st4
      val () = ignore (RS.addConstraint (st4, ([(u4, qi 1)], qi 0), RS.GT))
      val () = ignore (RS.addConstraint (st4, ([(u4, qi 1)], qi 0), RS.LT))
      val pUnsat = RS.project (st4, [u4])
      (* 5. Unsorted & duplicate keep_vars: x + y = 5, y + z = 7, keep [z, x, z] *)
      val st5 = RS.create ()
      val x5 = RS.freshVar st5
      val y5 = RS.freshVar st5
      val z5 = RS.freshVar st5
      val () = ignore (RS.addConstraint (st5, ([(x5, qi 1), (y5, qi 1)], qi ~5), RS.EQ))
      val () = ignore (RS.addConstraint (st5, ([(y5, qi 1), (z5, qi 1)], qi ~7), RS.EQ))
      val p5 = RS.project (st5, [z5, x5, z5])
    in
      Expect.eq Int.toString ("proj-strict-count", 1, fn () => List.length p1);
      (case p1 of
         [(l, r)] =>
           (Expect.that ("proj-strict-entails-orig", RS.entailed (st1, l, r));
            let
              val chk = RS.create ()
              val cx = RS.freshVar chk
              val cz = RS.freshVar chk
              fun remap (t, c) = (List.map (fn (v, a) => (if v = x1 then cx else cz, a)) t, c)
            in
              Expect.that ("proj-strict-sat", RS.addConstraint (chk, remap l, r));
              Expect.that ("proj-strict-equiv", RS.entailed (chk, ([(cx, qi 1), (cz, qi ~1)], qi 0), RS.LT))
            end)
       | _ => Expect.fail "proj-strict expected 1 constraint");
      Expect.eq Int.toString ("proj-implicit-eq-count", 1, fn () => List.length p2);
      (case p2 of
         [(_, RS.EQ)] => ()
       | _ => Expect.fail "proj-implicit-eq expected single EQ");
      Expect.eq Int.toString ("proj-redund-count", 3, fn () => List.length p3);
      Expect.eq Int.toString ("proj-empty-sat", 0, fn () => List.length pEmptySat);
      Expect.eq Int.toString ("proj-unsat-count", 1, fn () => List.length pUnsat);
      (case pUnsat of
         [(([], _), RS.LT)] => ()
       | _ => Expect.fail "proj-unsat expected 0 < 0");
      Expect.eq Int.toString ("proj-unsorted-dup-count", 1, fn () => List.length p5);
      (case p5 of
         [(l, RS.EQ)] => Expect.that ("proj-unsorted-entailed", RS.entailed (st5, l, RS.EQ))
       | _ => Expect.fail "proj-unsorted expected single EQ")
    end

  fun testFloatSimplex () =
    let
      val st = FS.create ()
      val x = FS.freshVar st
      val y = FS.freshVar st
      val obj = ([(x, 3.0), (y, 2.0)], 1.0)
    in
      Expect.that ("f-x>=0", FS.addConstraint (st, ([(x, 1.0)], 0.0), FS.GE));
      Expect.that ("f-y>=0", FS.addConstraint (st, ([(y, 1.0)], 0.0), FS.GE));
      Expect.that ("f-c1", FS.addConstraint (st, ([(x, 1.0), (y, 2.0)], ~8.0), FS.LE));
      Expect.that ("f-c2", FS.addConstraint (st, ([(x, 3.0), (y, 1.0)], ~9.0), FS.LE));
      Expect.equal (eqFOpt, showFOpt) ("f-inf", FS.Optimal (1.0, false), fn () => FS.inf (st, obj));
      Expect.equal (eqFOpt, showFOpt) ("f-sup", FS.Optimal (13.0, false), fn () => FS.sup (st, obj));
      (* Float strict inequality *)
      let val m = FS.checkpoint st in
        Expect.that ("f-x>0", FS.addConstraint (st, ([(x, 1.0)], 0.0), FS.GT));
        Expect.equal (eqFOpt, showFOpt) ("f-inf-strict", FS.Optimal (0.0, true),
          fn () => FS.inf (st, ([(x, 1.0)], 0.0)));
        FS.restore (st, m)
      end;
      (* Float Beale cycling LP *)
      let
        val stB = FS.create ()
        val b1 = FS.freshVar stB
        val b2 = FS.freshVar stB
        val b3 = FS.freshVar stB
        val b4 = FS.freshVar stB
      in
        List.app (fn v => ignore (FS.addConstraint (stB, ([(v, 1.0)], 0.0), FS.GE))) [b1, b2, b3, b4];
        ignore (FS.addConstraint (stB, ([(b1, 0.25), (b2, ~8.0), (b3, ~1.0), (b4, 9.0)], 0.0), FS.LE));
        ignore (FS.addConstraint (stB, ([(b1, 0.5), (b2, ~12.0), (b3, ~0.5), (b4, 3.0)], 0.0), FS.LE));
        ignore (FS.addConstraint (stB, ([(b3, 1.0)], ~1.0), FS.LE));
        Expect.equal (eqFOpt, showFOpt) ("f-beale-opt", FS.Optimal (~1.25, false),
          fn () => FS.inf (stB, ([(b1, ~0.75), (b2, 20.0), (b3, ~0.5), (b4, 6.0)], 0.0)))
      end;
      (* Float branch-and-bound + strict inequality MIP *)
      let
        val stM = FS.create ()
        val a = FS.freshVar stM
        val b = FS.freshVar stM
        val () = ignore (FS.addConstraint (stM, ([(a, 1.0)], 0.0), FS.GE))
        val () = ignore (FS.addConstraint (stM, ([(b, 1.0)], 0.0), FS.GE))
        val () = ignore (FS.addConstraint (stM, ([(a, 2.0), (b, 3.0)], ~12.0), FS.LE))
        val () = ignore (FS.addConstraint (stM, ([(a, 3.0), (b, 2.0)], ~12.0), FS.LE))
      in
        case FS.bbInf (stM, [a, b], ([(a, ~1.0), (b, ~1.0)], 0.0), 0.001) of
          SOME (v, [(_, av), (_, bv)]) =>
            (Expect.that ("f-mip-val", approx (v, ~4.0));
             Expect.that ("f-mip-ints", FS.F.isInt av andalso FS.F.isInt bv))
        | _ => Expect.fail "f-mip expected SOME"
      end;
      let
        val stS = FS.create ()
        val u = FS.freshVar stS
        val () = ignore (FS.addConstraint (stS, ([(u, 1.0)], 0.0), FS.GT))
      in
        case FS.bbInf (stS, [u], ([(u, 1.0)], 0.0), 0.0) of
          SOME (v, [(_, uv)]) =>
            (Expect.that ("f-mip-strict-val", approx (v, 1.0));
             Expect.that ("f-mip-strict-u", approx (uv, 1.0)))
        | _ => Expect.fail "f-mip-strict expected SOME"
      end;
      (* Float projection *)
      let
        val stP = FS.create ()
        val p = FS.freshVar stP
        val qv = FS.freshVar stP
        val r = FS.freshVar stP
        val () = ignore (FS.addConstraint (stP, ([(p, 1.0), (qv, ~1.0)], 0.0), FS.LE))
        val () = ignore (FS.addConstraint (stP, ([(qv, 1.0), (r, ~1.0)], 0.0), FS.LE))
        val proj = FS.project (stP, [p, r])
      in
        Expect.eq Int.toString ("f-proj-count", 1, fn () => List.length proj)
      end
    end

  val tests =
    Test.describe "simplex/unit"
      [Test.it "basic-rational" testBasicRational,
       Test.it "strict-infinitesimals" testStrictInfinitesimals,
       Test.it "beale-anti-cycling" testBealeAntiCycling,
       Test.it "optimization-and-minmax" testOptimizationAndMinMax,
       Test.it "checkpoint-restore" testCheckpointRestore,
       Test.it "branch-and-bound" testBranchAndBound,
       Test.it "projection" testProjection,
       Test.it "float-simplex" testFloatSimplex]
end

structure SimplexTestMain = Main (struct val name = "simplex/unit" val tests = SimplexTest.tests end)
val () = SimplexTestMain.main ()
