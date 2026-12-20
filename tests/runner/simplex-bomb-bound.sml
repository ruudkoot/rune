(* M13 capped-heap bomb-resistance proof for lib/simplex (B15 & B27):
   verifies RationalSimplex and FloatSimplex enforce pivot, branch-and-bound
   node, and Fourier-Motzkin inequality budgets and reject NaN/Inf inputs
   cleanly inside a hard 16 MiB VM heap cap (--heap-size 16777216 --heap-limit 16777216). *)
structure SimplexBombBound =
struct
  fun testRationalBbBudgetAndRestore () : bool =
    let
      val st = RationalSimplex.create ()
      val vs = List.tabulate (12, fn _ => RationalSimplex.freshVar st)
      val r0 = Rational.fromInt 0
      val r1 = Rational.fromInt 1
      val half = Rational.make (IntInf.fromInt 1, IntInf.fromInt 2)
      (* Constrain 0 <= x_i <= 1 and sum 2*x_i = 11 (infeasible over integers,
         forcing branch-and-bound splits across fractional relaxation) *)
      val () = List.app (fn v =>
        (ignore (RationalSimplex.addConstraint (st, ([(r1, v)], r0), RationalSimplex.Ge));
         ignore (RationalSimplex.addConstraint (st, ([(r1, v)], Rational.fromInt (~1)), RationalSimplex.Le)))) vs
      val sumTerms = List.map (fn v => (Rational.fromInt 2, v)) vs
      val okSat = RationalSimplex.addConstraint (st, (sumTerms, Rational.fromInt (~11)), RationalSimplex.Eq)
      val obj : RationalSimplex.lin = (List.map (fn v => (r1, v)) vs, r0)
      val tight : RationalSimplex.budget = {maxPivots = 1000, maxNodes = 4, maxIneqs = 100}
      val mark = RationalSimplex.checkpoint st
      val bbRejected =
        BombHarness.expectReject {
          name = "rational-bbInf-node-budget",
          run = fn () => RationalSimplex.bbInfWithBudget tight (st, vs, obj, half),
          isExpected = fn RationalSimplex.BudgetExceeded _ => true | _ => false
        }
      (* Solver state must remain usable and consistent after BudgetExceeded *)
      val stillInf =
        case RationalSimplex.inf (st, obj) of
          RationalSimplex.Optimal _ => true
        | _ => false
      val () = RationalSimplex.restore (st, mark)
    in
      okSat andalso bbRejected andalso stillInf
    end

  fun testRationalProjectIneqBudget () : bool =
    let
      val st = RationalSimplex.create ()
      val mid = List.tabulate (6, fn _ => RationalSimplex.freshVar st)
      val keeps = List.tabulate (8, fn _ => RationalSimplex.freshVar st)
      val r1 = Rational.fromInt 1
      val rn1 = Rational.fromInt (~1)
      val r0 = Rational.fromInt 0
      (* Each mid variable m has 4 lower bounds and 4 upper bounds -> 16 cross
         inequalities per step -> blows past maxIneqs = 12 cleanly. *)
      val xs = List.take (keeps, 4)
      val ys = List.drop (keeps, 4)
      val () = List.app (fn m =>
        (List.app (fn x => ignore (RationalSimplex.addConstraint (st, ([(r1, x), (rn1, m)], r0), RationalSimplex.Le))) xs;
         List.app (fn y => ignore (RationalSimplex.addConstraint (st, ([(r1, m), (rn1, y)], r0), RationalSimplex.Le))) ys)) mid
      val tight : RationalSimplex.budget = {maxPivots = 1000, maxNodes = 100, maxIneqs = 12}
    in
      BombHarness.expectReject {
        name = "rational-project-ineq-budget",
        run = fn () => RationalSimplex.projectWithBudget tight (st, keeps),
        isExpected = fn RationalSimplex.BudgetExceeded _ => true | _ => false
      }
    end

  fun testPivotBudgetOnConstraints () : bool =
    let
      val st = RationalSimplex.create ()
      val vs = List.tabulate (8, fn _ => RationalSimplex.freshVar st)
      val r1 = Rational.fromInt 1
      val r0 = Rational.fromInt 0
      val () = List.app (fn v =>
        ignore (RationalSimplex.addConstraint (st, ([(r1, v)], r0), RationalSimplex.Ge))) vs
      fun addPairs [] = ()
        | addPairs [_] = ()
        | addPairs (a :: (rest as b :: _)) =
            (ignore (RationalSimplex.addConstraint (st, ([(r1, a), (r1, b)], Rational.fromInt (~1)), RationalSimplex.Le));
             addPairs rest)
      val () = addPairs vs
      (* Maximizing sum (i+1)*v_i forces multiple tableau pivots from v_i = 0 *)
      val (_, objTerms) = List.foldl (fn (v, (i, acc)) => (i + 1, (Rational.fromInt i, v) :: acc)) (1, []) vs
      val obj : RationalSimplex.lin = (objTerms, r0)
      val tight : RationalSimplex.budget = {maxPivots = 1, maxNodes = 10, maxIneqs = 10}
    in
      BombHarness.expectReject {
        name = "rational-sup-pivot-budget",
        run = fn () => RationalSimplex.supWithBudget tight (st, obj),
        isExpected = fn RationalSimplex.BudgetExceeded _ => true | _ => false
      }
    end

  fun testFloatNanInfAndBudget () : bool =
    let
      val st = FloatSimplex.create ()
      val x = FloatSimplex.freshVar st
      val y = FloatSimplex.freshVar st
      val z = FloatSimplex.freshVar st
      val () = List.app (fn v => ignore (FloatSimplex.addConstraint (st, ([(1.0, v)], ~2.0), FloatSimplex.Ge))) [x, y, z]
      val () = ignore (FloatSimplex.addConstraint (st, ([(1.0, x), (1.0, y)], ~10.0), FloatSimplex.Le))
      val () = ignore (FloatSimplex.addConstraint (st, ([(1.0, y), (1.0, z)], ~10.0), FloatSimplex.Le))
      val nan = Real.posInf - Real.posInf
      val nanRej =
        BombHarness.expectReject {
          name = "float-nan-constraint",
          run = fn () => FloatSimplex.addConstraint (st, ([(nan, x)], 0.0), FloatSimplex.Le),
          isExpected = fn Domain => true | _ => false
        }
      val infRej =
        BombHarness.expectReject {
          name = "float-inf-obj",
          run = fn () => FloatSimplex.inf (st, ([(1.0, x)], Real.posInf)),
          isExpected = fn Domain => true | _ => false
        }
      (* Solver remains healthy after Domain rejections (B27) *)
      val okAfter =
        case FloatSimplex.inf (st, ([(1.0, x)], 0.0)) of
          FloatSimplex.Optimal (v, false) => Real.abs (v - 2.0) < 1.0E~6
        | _ => false
      val stMip = FloatSimplex.create ()
      val mvs = List.tabulate (8, fn _ => FloatSimplex.freshVar stMip)
      val () = List.app (fn v =>
        (ignore (FloatSimplex.addConstraint (stMip, ([(1.0, v)], 0.0), FloatSimplex.Ge));
         ignore (FloatSimplex.addConstraint (stMip, ([(1.0, v)], ~1.0), FloatSimplex.Le)))) mvs
      val _ = FloatSimplex.addConstraint (stMip, (List.map (fn v => (2.0, v)) mvs, ~7.0), FloatSimplex.Eq)
      val mipObj : FloatSimplex.lin = (List.map (fn v => (1.0, v)) mvs, 0.0)
      val tight : FloatSimplex.budget = {maxPivots = 1000, maxNodes = 2, maxIneqs = 100}
      val floatBbRej =
        BombHarness.expectReject {
          name = "float-bbInf-node-budget",
          run = fn () => FloatSimplex.bbInfWithBudget tight (stMip, mvs, mipObj, 0.1),
          isExpected = fn FloatSimplex.BudgetExceeded _ => true | _ => false
        }
    in
      nanRej andalso infRej andalso okAfter andalso floatBbRej
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "simplex-bomb-bound",
      checks = [
        ("rational-bbInf-budget", testRationalBbBudgetAndRestore),
        ("rational-project-budget", testRationalProjectIneqBudget),
        ("rational-pivot-budget", testPivotBudgetOnConstraints),
        ("float-nan-inf-budget", testFloatNanInfAndBudget)
      ]
    }
end

val () = SimplexBombBound.main ()
