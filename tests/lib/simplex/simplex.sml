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
      Expect.that ("const-taut-le", RS.addConstraint (st, ([], qi 0), RS.Le));
      Expect.that ("const-taut-lt", RS.addConstraint (st, ([], qi ~1), RS.Lt));
      (* Duplicate variable cancellation: 2x + 3x - 5x - 1 < 0 *)
      Expect.that ("dup-cancel", RS.addConstraint (st, ([(qi 2, x), (qi 3, x), (qi ~5, x)], qi ~1), RS.Lt));
      (* 2x + y = 7, x - y = 2 => x = 3, y = 1 *)
      Expect.that ("eq1", RS.addConstraint (st, ([(qi 2, x), (qi 1, y)], qi ~7), RS.Eq));
      Expect.that ("eq2", RS.addConstraint (st, ([(qi 1, x), (qi ~1, y)], qi ~2), RS.Eq));
      Expect.eq (fn NONE => "NONE" | SOME r => "SOME " ^ R.toString r)
        ("fixed-x", SOME (qi 3), fn () => RS.fixedValue (st, x));
      Expect.eq (fn NONE => "NONE" | SOME r => "SOME " ^ R.toString r)
        ("fixed-y", SOME (qi 1), fn () => RS.fixedValue (st, y));
      Expect.that ("entailed-sum", RS.entailed (st, ([(qi 1, x), (qi 1, y)], qi ~4), RS.Eq));
      Expect.that ("not-entailed", not (RS.entailed (st, ([(qi 1, x)], qi ~4), RS.Eq)));
      (* Contradictory constraint makes store infeasible *)
      Expect.that ("infeasible-add", not (RS.addConstraint (st, ([(qi 1, x)], qi ~4), RS.Eq)));
      Expect.equal (eqROpt, showROpt) ("inf-infeasible", RS.Infeasible, fn () => RS.inf (st, ([(qi 1, x)], qi 0)));
      Expect.that ("entailed-infeasible", RS.entailed (st, ([], qi 1), RS.Eq));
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
      Expect.that ("x>0", RS.addConstraint (st, ([(qi 1, x)], qi 0), RS.Gt));
      let val m1 = RS.checkpoint st in
        Expect.that ("x>0-and-x<0", not (RS.addConstraint (st, ([(qi 1, x)], qi 0), RS.Lt)));
        RS.restore (st, m1)
      end;
      let val m1 = RS.checkpoint st in
        Expect.that ("x>0-and-x<=0", not (RS.addConstraint (st, ([(qi 1, x)], qi 0), RS.Le)));
        RS.restore (st, m1)
      end;
      let val m1 = RS.checkpoint st in
        Expect.that ("x>0-and-x=0", not (RS.addConstraint (st, ([(qi 1, x)], qi 0), RS.Eq)));
        RS.restore (st, m1)
      end;
      (* x > 0, x < 1 => open interval *)
      Expect.that ("x<1", RS.addConstraint (st, ([(qi 1, x)], qi ~1), RS.Lt));
      Expect.equal (eqROpt, showROpt) ("inf-open", RS.Optimal (qi 0, true), fn () => RS.inf (st, ([(qi 1, x)], qi 0)));
      Expect.equal (eqROpt, showROpt) ("sup-open", RS.Optimal (qi 1, true), fn () => RS.sup (st, ([(qi 1, x)], qi 0)));
      Expect.that ("minimize-strict-fails", not (RS.minimize (st, ([(qi 1, x)], qi 0))));
      Expect.that ("maximize-strict-fails", not (RS.maximize (st, ([(qi 1, x)], qi 0))));
      Expect.that ("entails-x>=0", RS.entailed (st, ([(qi 1, x)], qi 0), RS.Ge));
      Expect.that ("entails-x>0", RS.entailed (st, ([(qi 1, x)], qi 0), RS.Gt));
      Expect.that ("not-entails-x>1/2", not (RS.entailed (st, ([(qi 1, x)], q (~1, 2)), RS.Gt)));
      RS.restore (st, m0);

      (* x > 0, y > 0, x + y <= 0 => infeasible *)
      Expect.that ("x>0-2", RS.addConstraint (st, ([(qi 1, x)], qi 0), RS.Gt));
      Expect.that ("y>0-2", RS.addConstraint (st, ([(qi 1, y)], qi 0), RS.Gt));
      let val m1 = RS.checkpoint st in
        Expect.that ("x+y<=0-unsat", not (RS.addConstraint (st, ([(qi 1, x), (qi 1, y)], qi 0), RS.Le)));
        RS.restore (st, m1)
      end;
      Expect.that ("x+y<1", RS.addConstraint (st, ([(qi 1, x), (qi 1, y)], qi ~1), RS.Lt));
      Expect.equal (eqROpt, showROpt) ("inf-x+y", RS.Optimal (qi 0, true),
        fn () => RS.inf (st, ([(qi 1, x), (qi 1, y)], qi 0)));
      Expect.equal (eqROpt, showROpt) ("sup-x+y", RS.Optimal (qi 1, true),
        fn () => RS.sup (st, ([(qi 1, x), (qi 1, y)], qi 0)));
      RS.restore (st, m0);

      (* Attained vs unattained coupled strict constraint:
         x >= 2, x >= y, y > 1 => inf x = 2 (NON-strict!)
         then adding y > 2 => inf x = 2 (STRICT!) *)
      Expect.that ("x>=2", RS.addConstraint (st, ([(qi 1, x)], qi ~2), RS.Ge));
      Expect.that ("x>=y", RS.addConstraint (st, ([(qi 1, x), (qi ~1, y)], qi 0), RS.Ge));
      Expect.that ("y>1", RS.addConstraint (st, ([(qi 1, y)], qi ~1), RS.Gt));
      Expect.equal (eqROpt, showROpt) ("inf-attained", RS.Optimal (qi 2, false),
        fn () => RS.inf (st, ([(qi 1, x)], qi 0)));
      Expect.that ("y>2", RS.addConstraint (st, ([(qi 1, y)], qi ~2), RS.Gt));
      Expect.equal (eqROpt, showROpt) ("inf-strict-implied", RS.Optimal (qi 2, true),
        fn () => RS.inf (st, ([(qi 1, x)], qi 0)))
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
      val obj = ([(q (~3, 4), x1), (qi 20, x2), (q (~1, 2), x3), (qi 6, x4)], qi 0)
    in
      Expect.that ("beale-x1>=0", RS.addConstraint (st, ([(qi 1, x1)], qi 0), RS.Ge));
      Expect.that ("beale-x2>=0", RS.addConstraint (st, ([(qi 1, x2)], qi 0), RS.Ge));
      Expect.that ("beale-x3>=0", RS.addConstraint (st, ([(qi 1, x3)], qi 0), RS.Ge));
      Expect.that ("beale-x4>=0", RS.addConstraint (st, ([(qi 1, x4)], qi 0), RS.Ge));
      Expect.that ("beale-c1",
        RS.addConstraint (st, ([(q (1, 4), x1), (qi ~8, x2), (qi ~1, x3), (qi 9, x4)], qi 0), RS.Le));
      Expect.that ("beale-c2",
        RS.addConstraint (st, ([(q (1, 2), x1), (qi ~12, x2), (q (~1, 2), x3), (qi 3, x4)], qi 0), RS.Le));
      Expect.that ("beale-c3", RS.addConstraint (st, ([(qi 1, x3)], qi ~1), RS.Le));
      Expect.equal (eqROpt, showROpt) ("beale-opt", RS.Optimal (q (~5, 4), false), fn () => RS.inf (st, obj))
    end

  fun testOptimizationAndMinMax () =
    let
      val st = RS.create ()
      val x = RS.freshVar st
      val y = RS.freshVar st
      val obj = ([(qi 3, x), (qi 2, y)], qi 1)
    in
      (* Polygon: x >= 0, y >= 0, x + 2y <= 8, 3x + y <= 9.
         Vertices: (0,0)->1, (0,4)->9, (3,0)->10, (2,3)->13. *)
      Expect.that ("x>=0", RS.addConstraint (st, ([(qi 1, x)], qi 0), RS.Ge));
      Expect.that ("y>=0", RS.addConstraint (st, ([(qi 1, y)], qi 0), RS.Ge));
      Expect.equal (eqROpt, showROpt) ("unbounded-sup", RS.Unbounded, fn () => RS.sup (st, obj));
      Expect.that ("c1", RS.addConstraint (st, ([(qi 1, x), (qi 2, y)], qi ~8), RS.Le));
      Expect.that ("c2", RS.addConstraint (st, ([(qi 3, x), (qi 1, y)], qi ~9), RS.Le));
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
      val () = ignore (RS.addConstraint (st, ([(qi 1, x)], qi 0), RS.Ge))
      val () = ignore (RS.addConstraint (st, ([(qi 1, y)], qi 0), RS.Ge))
      val m0 = RS.checkpoint st
      val z = RS.freshVar st
      (* Force pivoting of new slacks and z into non-basic set *)
      val () = ignore (RS.addConstraint (st, ([(qi 1, x), (qi 1, y), (qi 1, z)], qi ~10), RS.Eq))
      val () = ignore (RS.addConstraint (st, ([(qi 1, x), (qi ~1, y)], qi ~4), RS.Eq))
      val () = ignore (RS.addConstraint (st, ([(qi 1, z)], qi ~2), RS.Eq))
      val m1 = RS.checkpoint st
    in
      Expect.eq (fn NONE => "NONE" | SOME r => R.toString r) ("before-restore-x", SOME (qi 6),
        fn () => RS.fixedValue (st, x));
      Expect.that ("make-infeasible", not (RS.addConstraint (st, ([(qi 1, x)], qi ~1), RS.Le)));
      Expect.equal (eqROpt, showROpt) ("infeasible-after-fail", RS.Infeasible,
        fn () => RS.inf (st, ([(qi 1, x)], qi 0)));
      RS.restore (st, m1);
      Expect.eq (fn NONE => "NONE" | SOME r => R.toString r) ("restored-m1-x", SOME (qi 6),
        fn () => RS.fixedValue (st, x));
      RS.restore (st, m0);
      Expect.equal (eqROpt, showROpt) ("restored-m0-sup", RS.Unbounded,
        fn () => RS.sup (st, ([(qi 1, x)], qi 0)));
      Expect.equal (eqROpt, showROpt) ("restored-m0-inf", RS.Optimal (qi 0, false),
        fn () => RS.inf (st, ([(qi 1, x)], qi 0)));
      Expect.that ("add-after-restore", RS.addConstraint (st, ([(qi 1, x), (qi 1, y)], qi ~3), RS.Le));
      Expect.equal (eqROpt, showROpt) ("sup-after-restore", RS.Optimal (qi 3, false),
        fn () => RS.sup (st, ([(qi 1, x)], qi 0)));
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
      val () = ignore (RS.addConstraint (st, ([(qi 1, x)], qi 0), RS.Ge))
      val () = ignore (RS.addConstraint (st, ([(qi 1, y)], qi 0), RS.Ge))
      val () = ignore (RS.addConstraint (st, ([(qi 2, x), (qi 3, y)], qi ~12), RS.Le))
      val () = ignore (RS.addConstraint (st, ([(qi 3, x), (qi 2, y)], qi ~12), RS.Le))
      val obj = ([(qi ~1, x), (qi ~1, y)], qi 0)
      val res1 = RS.bbInf (st, [x, y], obj, qi 0)

      (* 2. Strict inequality MIP: x > 0, x integer => min x = 1 *)
      val st2 = RS.create ()
      val u = RS.freshVar st2
      val () = ignore (RS.addConstraint (st2, ([(qi 1, u)], qi 0), RS.Gt))
      val res2 = RS.bbInf (st2, [u], ([(qi 1, u)], qi 0), qi 0)

      (* 3. Strict upper bound MIP: x < 5, x integer => min -x = -4 (x = 4) *)
      val st3 = RS.create ()
      val w = RS.freshVar st3
      val () = ignore (RS.addConstraint (st3, ([(qi 1, w)], qi ~5), RS.Lt))
      val res3 = RS.bbInf (st3, [w], ([(qi ~1, w)], qi 0), qi 0)

      (* 4. Infeasible MIP with feasible LP: 0 < x < 1 *)
      val st4 = RS.create ()
      val v = RS.freshVar st4
      val () = ignore (RS.addConstraint (st4, ([(qi 1, v)], qi 0), RS.Gt))
      val () = ignore (RS.addConstraint (st4, ([(qi 1, v)], qi ~1), RS.Lt))
      val res4 = RS.bbInf (st4, [v], ([(qi 1, v)], qi 0), qi 0)

      (* 5. Mixed integer-continuous: x int, y real, x + 2y >= 7/2, y <= 1, x,y >= 0, min x+y => 11/4 (x=2) *)
      val st5 = RS.create ()
      val xi = RS.freshVar st5
      val yc = RS.freshVar st5
      val () = ignore (RS.addConstraint (st5, ([(qi 1, xi)], qi 0), RS.Ge))
      val () = ignore (RS.addConstraint (st5, ([(qi 1, yc)], qi 0), RS.Ge))
      val () = ignore (RS.addConstraint (st5, ([(qi 1, yc)], qi ~1), RS.Le))
      val () = ignore (RS.addConstraint (st5, ([(qi 1, xi), (qi 2, yc)], q (~7, 2)), RS.Ge))
      val res5 = RS.bbInf (st5, [xi], ([(qi 1, xi), (qi 1, yc)], qi 0), qi 0)

      (* 6. 0-1 Knapsack: max 10x0 + 13x1 + 18x2 + 31x3 s.t. 2x0 + 3x1 + 4x2 + 7x3 <= 9
         Best: x0=1, x1=1, x2=1, x3=0 -> weight 9, value 41. *)
      val st6 = RS.create ()
      val k0 = RS.freshVar st6
      val k1 = RS.freshVar st6
      val k2 = RS.freshVar st6
      val k3 = RS.freshVar st6
      val () = List.app (fn kv => (ignore (RS.addConstraint (st6, ([(qi 1, kv)], qi 0), RS.Ge));
                                   ignore (RS.addConstraint (st6, ([(qi 1, kv)], qi ~1), RS.Le))))
                        [k0, k1, k2, k3]
      val () = ignore (RS.addConstraint (st6, ([(qi 2, k0), (qi 3, k1), (qi 4, k2), (qi 7, k3)], qi ~9), RS.Le))
      val res6 = RS.bbInf (st6, [k0, k1, k2, k3],
                           ([(qi ~10, k0), (qi ~13, k1), (qi ~18, k2), (qi ~31, k3)], qi 0), qi 0)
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
      val () = ignore (RS.addConstraint (st1, ([(qi 1, x1), (qi ~1, y1)], qi 0), RS.Lt))
      val () = ignore (RS.addConstraint (st1, ([(qi 1, y1), (qi ~1, z1)], qi 0), RS.Le))
      val p1 = RS.project (st1, [x1, z1])

      (* 2. Implicit equality: x <= y, y <= z, z <= x, keep [x, z] => 1 EQ constraint x = z *)
      val st2 = RS.create ()
      val x2 = RS.freshVar st2
      val y2 = RS.freshVar st2
      val z2 = RS.freshVar st2
      val () = ignore (RS.addConstraint (st2, ([(qi 1, x2), (qi ~1, y2)], qi 0), RS.Le))
      val () = ignore (RS.addConstraint (st2, ([(qi 1, y2), (qi ~1, z2)], qi 0), RS.Le))
      val () = ignore (RS.addConstraint (st2, ([(qi 1, z2), (qi ~1, x2)], qi 0), RS.Le))
      val p2 = RS.project (st2, [x2, z2])

      (* 3. Redundancy removal: x >= 0, y >= 0, x + y <= 10, x <= 20, x + y <= 15 => 3 constraints *)
      val st3 = RS.create ()
      val x3 = RS.freshVar st3
      val y3 = RS.freshVar st3
      val () = ignore (RS.addConstraint (st3, ([(qi 1, x3)], qi 0), RS.Ge))
      val () = ignore (RS.addConstraint (st3, ([(qi 1, y3)], qi 0), RS.Ge))
      val () = ignore (RS.addConstraint (st3, ([(qi 1, x3), (qi 1, y3)], qi ~10), RS.Le))
      val () = ignore (RS.addConstraint (st3, ([(qi 1, x3)], qi ~20), RS.Le))
      val () = ignore (RS.addConstraint (st3, ([(qi 1, x3), (qi 1, y3)], qi ~15), RS.Le))
      val p3 = RS.project (st3, [x3, y3])

      (* 4. Empty keep_vars on feasible vs infeasible *)
      val pEmptySat = RS.project (st3, [])
      val st4 = RS.create ()
      val u4 = RS.freshVar st4
      val () = ignore (RS.addConstraint (st4, ([(qi 1, u4)], qi 0), RS.Gt))
      val () = ignore (RS.addConstraint (st4, ([(qi 1, u4)], qi 0), RS.Lt))
      val pUnsat = RS.project (st4, [u4])
      (* 5. Unsorted & duplicate keep_vars: x + y = 5, y + z = 7, keep [z, x, z] *)
      val st5 = RS.create ()
      val x5 = RS.freshVar st5
      val y5 = RS.freshVar st5
      val z5 = RS.freshVar st5
      val () = ignore (RS.addConstraint (st5, ([(qi 1, x5), (qi 1, y5)], qi ~5), RS.Eq))
      val () = ignore (RS.addConstraint (st5, ([(qi 1, y5), (qi 1, z5)], qi ~7), RS.Eq))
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
              fun remap (t, c) = (List.map (fn (a, v) => (a, if v = x1 then cx else cz)) t, c)
            in
              Expect.that ("proj-strict-sat", RS.addConstraint (chk, remap l, r));
              Expect.that ("proj-strict-equiv", RS.entailed (chk, ([(qi 1, cx), (qi ~1, cz)], qi 0), RS.Lt))
            end)
       | _ => Expect.fail "proj-strict expected 1 constraint");
      Expect.eq Int.toString ("proj-implicit-eq-count", 1, fn () => List.length p2);
      (case p2 of
         [(_, RS.Eq)] => ()
       | _ => Expect.fail "proj-implicit-eq expected single EQ");
      Expect.eq Int.toString ("proj-redund-count", 3, fn () => List.length p3);
      Expect.eq Int.toString ("proj-empty-sat", 0, fn () => List.length pEmptySat);
      Expect.eq Int.toString ("proj-unsat-count", 1, fn () => List.length pUnsat);
      (case pUnsat of
         [(([], _), RS.Lt)] => ()
       | _ => Expect.fail "proj-unsat expected 0 < 0");
      Expect.eq Int.toString ("proj-unsorted-dup-count", 1, fn () => List.length p5);
      (case p5 of
         [(l, RS.Eq)] => Expect.that ("proj-unsorted-entailed", RS.entailed (st5, l, RS.Eq))
       | _ => Expect.fail "proj-unsorted expected single EQ")
    end

  fun testFloatSimplex () =
    let
      val st = FS.create ()
      val x = FS.freshVar st
      val y = FS.freshVar st
      val obj = ([(3.0, x), (2.0, y)], 1.0)
    in
      Expect.that ("f-x>=0", FS.addConstraint (st, ([(1.0, x)], 0.0), FS.Ge));
      Expect.that ("f-y>=0", FS.addConstraint (st, ([(1.0, y)], 0.0), FS.Ge));
      Expect.that ("f-c1", FS.addConstraint (st, ([(1.0, x), (2.0, y)], ~8.0), FS.Le));
      Expect.that ("f-c2", FS.addConstraint (st, ([(3.0, x), (1.0, y)], ~9.0), FS.Le));
      Expect.equal (eqFOpt, showFOpt) ("f-inf", FS.Optimal (1.0, false), fn () => FS.inf (st, obj));
      Expect.equal (eqFOpt, showFOpt) ("f-sup", FS.Optimal (13.0, false), fn () => FS.sup (st, obj));
      (* Float strict inequality *)
      let val m = FS.checkpoint st in
        Expect.that ("f-x>0", FS.addConstraint (st, ([(1.0, x)], 0.0), FS.Gt));
        Expect.equal (eqFOpt, showFOpt) ("f-inf-strict", FS.Optimal (0.0, true),
          fn () => FS.inf (st, ([(1.0, x)], 0.0)));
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
        List.app (fn v => ignore (FS.addConstraint (stB, ([(1.0, v)], 0.0), FS.Ge))) [b1, b2, b3, b4];
        ignore (FS.addConstraint (stB, ([(0.25, b1), (~8.0, b2), (~1.0, b3), (9.0, b4)], 0.0), FS.Le));
        ignore (FS.addConstraint (stB, ([(0.5, b1), (~12.0, b2), (~0.5, b3), (3.0, b4)], 0.0), FS.Le));
        ignore (FS.addConstraint (stB, ([(1.0, b3)], ~1.0), FS.Le));
        Expect.equal (eqFOpt, showFOpt) ("f-beale-opt", FS.Optimal (~1.25, false),
          fn () => FS.inf (stB, ([(~0.75, b1), (20.0, b2), (~0.5, b3), (6.0, b4)], 0.0)))
      end;
      (* Float branch-and-bound + strict inequality MIP *)
      let
        val stM = FS.create ()
        val a = FS.freshVar stM
        val b = FS.freshVar stM
        val () = ignore (FS.addConstraint (stM, ([(1.0, a)], 0.0), FS.Ge))
        val () = ignore (FS.addConstraint (stM, ([(1.0, b)], 0.0), FS.Ge))
        val () = ignore (FS.addConstraint (stM, ([(2.0, a), (3.0, b)], ~12.0), FS.Le))
        val () = ignore (FS.addConstraint (stM, ([(3.0, a), (2.0, b)], ~12.0), FS.Le))
      in
        case FS.bbInf (stM, [a, b], ([(~1.0, a), (~1.0, b)], 0.0), 0.001) of
          SOME (v, [(_, av), (_, bv)]) =>
            (Expect.that ("f-mip-val", approx (v, ~4.0));
             Expect.that ("f-mip-ints", FS.F.isInt av andalso FS.F.isInt bv))
        | _ => Expect.fail "f-mip expected SOME"
      end;
      let
        val stS = FS.create ()
        val u = FS.freshVar stS
        val () = ignore (FS.addConstraint (stS, ([(1.0, u)], 0.0), FS.Gt))
      in
        case FS.bbInf (stS, [u], ([(1.0, u)], 0.0), 0.0) of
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
        val () = ignore (FS.addConstraint (stP, ([(1.0, p), (~1.0, qv)], 0.0), FS.Le))
        val () = ignore (FS.addConstraint (stP, ([(1.0, qv), (~1.0, r)], 0.0), FS.Le))
        val proj = FS.project (stP, [p, r])
      in
        Expect.eq Int.toString ("f-proj-count", 1, fn () => List.length proj)
      end
    end

  fun raisesDomain (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle Domain => true

  fun testSafetyAndBudgets () =
    let
      val nanVal = 0.0 / 0.0
      val posInf = 1.0 / 0.0
      val negInf = ~1.0 / 0.0

      (* B27: FloatSimplex non-finite field & constraint guards *)
      val () = Expect.that ("B27-compare-nan-left", raisesDomain (fn () => FS.F.compare (nanVal, 0.0)))
      val () = Expect.that ("B27-compare-nan-both", raisesDomain (fn () => FS.F.compare (nanVal, nanVal)))
      val () = Expect.that ("B27-compare-inf", raisesDomain (fn () => FS.F.compare (posInf, 0.0)))
      val () = Expect.that ("B27-floor-nan", raisesDomain (fn () => FS.F.floor nanVal))
      val () = Expect.that ("B27-floor-inf", raisesDomain (fn () => FS.F.floor posInf))
      val () = Expect.that ("B27-ceil-nan", raisesDomain (fn () => FS.F.ceil nanVal))
      val () = Expect.that ("B27-ceil-neginf", raisesDomain (fn () => FS.F.ceil negInf))
      val () = Expect.that ("B27-isZero-nan-false", not (FS.F.isZero nanVal) andalso not (FS.F.isZero posInf))
      val () = Expect.that ("B27-isInt-nan-false", not (FS.F.isInt nanVal) andalso not (FS.F.isInt posInf))

      val stF = FS.create ()
      val fx = FS.freshVar stF
      val () = Expect.that ("B27-fx>=1", FS.addConstraint (stF, ([(1.0, fx)], ~1.0), FS.Ge))
      val () = Expect.that ("B27-reject-nan-coeff",
        raisesDomain (fn () => FS.addConstraint (stF, ([(nanVal, fx)], 0.0), FS.Le)))
      val () = Expect.that ("B27-reject-inf-const",
        raisesDomain (fn () => FS.addConstraint (stF, ([(1.0, fx)], posInf), FS.Le)))
      val () = Expect.that ("B27-reject-nan-const-empty",
        raisesDomain (fn () => FS.addConstraint (stF, ([], nanVal), FS.Le)))
      val () = Expect.that ("B27-reject-inf-obj",
        raisesDomain (fn () => FS.inf (stF, ([(posInf, fx)], 0.0))))
      val () = Expect.that ("B27-reject-nan-eps",
        raisesDomain (fn () => FS.bbInf (stF, [fx], ([(1.0, fx)], 0.0), nanVal)))
      val () = Expect.equal (eqFOpt, showFOpt) ("B27-state-intact-after-domain", FS.Optimal (1.0, false),
        fn () => FS.inf (stF, ([(1.0, fx)], 0.0)))

      (* B15: Pivot budget *)
      val stPiv = RS.create ()
      val px1 = RS.freshVar stPiv
      val px2 = RS.freshVar stPiv
      val () = ignore (RS.addConstraint (stPiv, ([(qi 1, px1)], qi 0), RS.Ge))
      val () = ignore (RS.addConstraint (stPiv, ([(qi 1, px2)], qi 0), RS.Ge))
      val () = ignore (RS.addConstraint (stPiv, ([(qi 1, px1), (qi 1, px2)], qi ~4), RS.Le))
      val () = Expect.that ("B15-inf-pivot-budget",
        (ignore (RS.infWithBudget {maxPivots = 0, maxNodes = 100, maxIneqs = 100} (stPiv, ([(qi ~1, px1), (qi ~2, px2)], qi 0))); false)
        handle RS.BudgetExceeded _ => true)

      (* B15: Branch-and-bound node budget + checkpoint restore *)
      val stMip = RS.create ()
      val ma = RS.freshVar stMip
      val mb = RS.freshVar stMip
      val () = ignore (RS.addConstraint (stMip, ([(qi 1, ma)], qi 0), RS.Ge))
      val () = ignore (RS.addConstraint (stMip, ([(qi 1, mb)], qi 0), RS.Ge))
      val () = ignore (RS.addConstraint (stMip, ([(qi 2, ma), (qi 2, mb)], qi ~3), RS.Le))
      val () = Expect.that ("B15-bbInf-node-budget",
        (ignore (RS.bbInfWithBudget {maxPivots = 1000, maxNodes = 1, maxIneqs = 100} (stMip, [ma, mb], ([(qi ~1, ma), (qi ~1, mb)], qi 0), qi 0)); false)
        handle RS.BudgetExceeded _ => true)
      val () = Expect.that ("B15-bbInf-restored-after-budget",
        Option.isSome (RS.bbInf (stMip, [ma, mb], ([(qi ~1, ma), (qi ~1, mb)], qi 0), qi 0)))

      (* B15: Fourier-Motzkin projection inequality budget *)
      val stFm = RS.create ()
      val k0 = RS.freshVar stFm
      val k1 = RS.freshVar stFm
      val k2 = RS.freshVar stFm
      val e0 = RS.freshVar stFm
      val () = List.app (fn v => (
        ignore (RS.addConstraint (stFm, ([(qi 1, e0), (qi v, k0), (qi 1, k1)], qi 0), RS.Le));
        ignore (RS.addConstraint (stFm, ([(qi ~1, e0), (qi v, k2), (qi 1, k1)], qi 0), RS.Le)))) [1, 2, 3, 4]
      val () = Expect.that ("B15-project-ineq-budget",
        (ignore (RS.projectWithBudget {maxPivots = 1000, maxNodes = 100, maxIneqs = 9} (stFm, [k0, k1, k2])); false)
        handle RS.BudgetExceeded _ => true)
    in
      ()
    end

  fun raisesSubscript (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle Subscript => true

  fun testAuditRegressions () =
    let
      (* 1. FloatSimplex large-scale equality & strict inequality (must not drop 1/1e10 pivot) *)
      val stScale = FS.create ()
      val sx = FS.freshVar stScale
      val sy = FS.freshVar stScale
      val () = Expect.that ("float-large-eq-add",
        FS.addConstraint (stScale, ([(1.0E10, sx), (1.0E10, sy)], ~1.0E10), FS.Eq))
      val () = Expect.equal (eqFOpt, showFOpt) ("float-large-eq-inf", FS.Optimal (1.0, false),
        fn () => FS.inf (stScale, ([(1.0, sx), (1.0, sy)], 0.0)))
      val () = Expect.equal (eqFOpt, showFOpt) ("float-large-eq-sup", FS.Optimal (1.0, false),
        fn () => FS.sup (stScale, ([(1.0, sx), (1.0, sy)], 0.0)))
      val () =
        let val m = FS.checkpoint stScale in
          Expect.that ("float-large-eq-rejects-origin",
            not (FS.addConstraint (stScale, ([(1.0, sx)], 0.0), FS.Eq)
                 andalso FS.addConstraint (stScale, ([(1.0, sy)], 0.0), FS.Eq)));
          FS.restore (stScale, m)
        end

      val stStrict = FS.create ()
      val tx = FS.freshVar stStrict
      val ty = FS.freshVar stStrict
      val () = Expect.that ("float-large-gt-add",
        FS.addConstraint (stStrict, ([(1.0E10, tx), (1.0E10, ty)], 0.0), FS.Gt))
      val () = Expect.equal (eqFOpt, showFOpt) ("float-large-gt-inf-strict", FS.Optimal (0.0, true),
        fn () => FS.inf (stStrict, ([(1.0, tx), (1.0, ty)], 0.0)))
      val () =
        let val m = FS.checkpoint stStrict in
          Expect.that ("float-large-gt-unsat-nonpos",
            not (FS.addConstraint (stStrict, ([(1.0, tx)], 0.0), FS.Le)
                 andalso FS.addConstraint (stStrict, ([(1.0, ty)], 0.0), FS.Le)));
          FS.restore (stStrict, m)
        end

      (* 2. FloatSimplex overflow rollback keeps store intact *)
      val stOv = FS.create ()
      val ox = FS.freshVar stOv
      val () = Expect.that ("float-ov-base", FS.addConstraint (stOv, ([(1.0, ox)], ~2.0), FS.Ge))
      val () = Expect.that ("float-ov-rejects-inf-rhs",
        raisesDomain (fn () => FS.addConstraint (stOv, ([(1.0E~8, ox)], 1.0E305), FS.Le)))
      val () = Expect.equal (eqFOpt, showFOpt) ("float-ov-store-intact", FS.Optimal (2.0, false),
        fn () => FS.inf (stOv, ([(1.0, ox)], 0.0)))

      (* 3. FloatSimplex large-magnitude feasible LP (relative tolerance avoids 1-ULP failure) *)
      val stBig = FS.create ()
      val bx = FS.freshVar stBig
      val by = FS.freshVar stBig
      val () = Expect.that ("float-big-c1", FS.addConstraint (stBig, ([(1.0, bx)], ~1.0E9), FS.Ge))
      val () = Expect.that ("float-big-c2", FS.addConstraint (stBig, ([(1.0, by)], ~1.0E9), FS.Ge))
      val () = Expect.that ("float-big-c3", FS.addConstraint (stBig, ([(1.0, bx), (1.0, by)], ~2.0E9), FS.Eq))
      val () = Expect.that ("float-big-inf",
        case FS.inf (stBig, ([(1.0, bx)], 0.0)) of
          FS.Optimal (v, false) => Real.abs (v - 1.0E9) <= 1.0
        | _ => false)

      (* 4. Chvatal's cycling LP (Bland's rule terminates at exact -1) *)
      val stChv = RS.create ()
      val c1 = RS.freshVar stChv
      val c2 = RS.freshVar stChv
      val c3 = RS.freshVar stChv
      val c4 = RS.freshVar stChv
      val () = List.app (fn v => ignore (RS.addConstraint (stChv, ([(qi 1, v)], qi 0), RS.Ge))) [c1, c2, c3, c4]
      val () = Expect.that ("chvatal-c1",
        RS.addConstraint (stChv, ([(q (1, 2), c1), (q (~11, 2), c2), (q (~5, 2), c3), (qi 9, c4)], qi 0), RS.Le))
      val () = Expect.that ("chvatal-c2",
        RS.addConstraint (stChv, ([(q (1, 2), c1), (q (~3, 2), c2), (q (~1, 2), c3), (qi 1, c4)], qi 0), RS.Le))
      val () = Expect.that ("chvatal-c3", RS.addConstraint (stChv, ([(qi 1, c1)], qi ~1), RS.Le))
      val () = Expect.equal (eqROpt, showROpt) ("chvatal-opt", RS.Optimal (qi ~1, false),
        fn () => RS.inf (stChv, ([(qi ~10, c1), (qi 57, c2), (qi 9, c3), (qi 24, c4)], qi 0)))

      (* 5. Free variable + redundant equality + degenerate LP (SciPy-verified -34/3) *)
      val stFree = RS.create ()
      val fx = RS.freshVar stFree
      val fy = RS.freshVar stFree
      val fz = RS.freshVar stFree
      val () = Expect.that ("free-eq1", RS.addConstraint (stFree, ([(qi 1, fx), (qi 1, fy), (qi 1, fz)], qi ~1), RS.Eq))
      val () = Expect.that ("free-eq2-redundant", RS.addConstraint (stFree, ([(qi 2, fx), (qi 2, fy), (qi 2, fz)], qi ~2), RS.Eq))
      val () = Expect.that ("free-c1", RS.addConstraint (stFree, ([(qi 1, fx), (qi ~1, fy)], qi ~4), RS.Le))
      val () = Expect.that ("free-c2", RS.addConstraint (stFree, ([(qi 1, fy), (qi ~1, fz)], qi ~4), RS.Le))
      val () = Expect.that ("free-c3", RS.addConstraint (stFree, ([(qi 1, fz), (qi ~1, fx)], qi ~4), RS.Le))
      val () = Expect.that ("free-lb", RS.addConstraint (stFree, ([(qi 1, fx)], qi 10), RS.Ge))
      val () = Expect.that ("free-ub", RS.addConstraint (stFree, ([(qi 1, fy)], qi ~10), RS.Le))
      val () = Expect.equal (eqROpt, showROpt) ("free-redundant-opt", RS.Optimal (q (~34, 3), false),
        fn () => RS.inf (stFree, ([(qi 1, fx), (qi ~2, fy), (qi 3, fz)], qi 0)))

      (* 6. projectWithBudget enforces maxPivots during entailment/redundancy checks *)
      val stProjB = RS.create ()
      val px = RS.freshVar stProjB
      val py = RS.freshVar stProjB
      val () = ignore (RS.addConstraint (stProjB, ([(qi 1, px)], qi 0), RS.Ge))
      val () = ignore (RS.addConstraint (stProjB, ([(qi 1, py)], qi 0), RS.Ge))
      val () = ignore (RS.addConstraint (stProjB, ([(qi 1, px), (qi 1, py)], qi ~10), RS.Le))
      val () = Expect.that ("projectWithBudget-enforces-maxPivots",
        (ignore (RS.projectWithBudget {maxPivots = 0, maxNodes = 100, maxIneqs = 100} (stProjB, [px, py])); false)
        handle RS.BudgetExceeded _ => true)

      (* 7. project opposite-sign inequality pair (-x + 1 <= 0, x - 1 <= 0) collapses cleanly *)
      val stOpp = RS.create ()
      val ox1 = RS.freshVar stOpp
      val ox2 = RS.freshVar stOpp
      val () = ignore (RS.addConstraint (stOpp, ([(qi ~1, ox1), (qi ~1, ox2)], qi 1), RS.Le))
      val () = ignore (RS.addConstraint (stOpp, ([(qi 1, ox1), (qi 1, ox2)], qi ~1), RS.Le))
      val projOpp = RS.project (stOpp, [ox1, ox2])
      val () = Expect.eq Int.toString ("project-opp-pair-single-eq", 1, fn () => List.length projOpp)
      val () = Expect.that ("project-opp-pair-is-Eq",
        case projOpp of [(_, RS.Eq)] => true | _ => false)

      (* 8. Validation on infeasible stores + zero-pivot immediate conflict *)
      val stInf = RS.create ()
      val ix = RS.freshVar stInf
      val () = Expect.that ("inf-set-lb", RS.addConstraint (stInf, ([(qi 1, ix)], qi ~5), RS.Ge))
      val () = Expect.that ("inf-conflict-zero-pivots",
        not (RS.addConstraintWithBudget {maxPivots = 0, maxNodes = 0, maxIneqs = 0} (stInf, ([(qi 1, ix)], qi ~2), RS.Le)))
      val () = Expect.that ("entailed-infeasible-checks-var",
        raisesSubscript (fn () => RS.entailed (stInf, ([(qi 1, 99)], qi 0), RS.Eq)))
      val () = Expect.that ("fixedValue-infeasible-checks-var",
        raisesSubscript (fn () => RS.fixedValue (stInf, 99)))
      val () = Expect.that ("bbInf-infeasible-checks-obj-var",
        raisesSubscript (fn () => RS.bbInf (stInf, [], ([(qi 1, 99)], qi 0), qi 0)))
    in
      ()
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
       Test.it "float-simplex" testFloatSimplex,
       Test.it "safety-and-budgets" testSafetyAndBudgets,
       Test.it "audit-regressions" testAuditRegressions]
end

structure SimplexTestMain = Main (struct val name = "simplex/unit" val tests = SimplexTest.tests end)
val () = SimplexTestMain.main ()
