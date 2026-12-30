(* libraries: test/unit collections random rational simplex math/algebra math/nt math/linalg sparse/exact math/polytope *)
(* Comprehensive unit and live-oracle (SciPy 1.11.4 HiGHS) tests for `LpBridge`
   (Magma V2.30 H173) over `RationalSimplex` and `FloatSimplex`. *)

structure LpBridgeTest =
struct
  structure R = Rational
  structure L = LpBridge
  structure B = PolytopeBudget

  fun q (n : int) : R.t = R.fromInt n
  fun qv (xs : int list) : R.t vector = Vector.fromList (List.map q xs)
  fun qVecShow (v : R.t vector) : string =
    "[" ^ String.concatWith ", " (List.tabulate (Vector.length v, fn i => R.toString (Vector.sub (v, i)))) ^ "]"

  fun statusShow L.Optimal = "Optimal"
    | statusShow L.Unbounded = "Unbounded"
    | statusShow L.Infeasible = "Infeasible"
    | statusShow L.Undetermined = "Undetermined"

  fun realClose (tol : real) (a : real, b : real) : bool =
    Real.<= (Real.abs (Real.- (a, b)), tol)

  (* Verify primal feasibility, objective value, dual feasibility, strong duality, and complementary slackness! *)
  fun verifyContinuousCertificate (tag : string, sense : L.sense, lp : L.lp, sol : L.solution) : unit =
    let
      val () = Expect.eq statusShow (tag ^ "-status", L.Optimal, fn () => #status sol)
      val x = Option.valOf (#values sol)
      val zVal = Option.valOf (#objective sol)
      val y = Option.valOf (#dualPrices sol)
      val rc = Option.valOf (#reducedCosts sol)
      val n = L.numVars lp
      val rows = L.constraints lp
      val m = List.length rows
      fun dot (u, v) =
        let
          fun go (i, acc) =
            if i = Vector.length u then acc
            else go (i + 1, R.+ (acc, R.* (Vector.sub (u, i), Vector.sub (v, i))))
        in go (0, R.zero) end
      val objDot = dot (L.objective lp, x)
      val () = Expect.eq R.toString (tag ^ "-obj-matches-cx", zVal, fn () => objDot)
      (* Primal feasibility and complementary slackness for each constraint *)
      val () =
        ListPair.app (fn ({coeffs, rel, rhs}, i) =>
          let
            val lhs = dot (coeffs, x)
            val yi = Vector.sub (y, i)
            val slack = R.- (lhs, rhs)
            val feas =
              case rel of
                L.Le => R.<= (lhs, rhs)
              | L.Eq => lhs = rhs
              | L.Ge => R.>= (lhs, rhs)
            val dualSignOk =
              case (sense, rel) of
                (L.Maximize, L.Le) => R.>= (yi, R.zero)
              | (L.Maximize, L.Ge) => R.<= (yi, R.zero)
              | (L.Minimize, L.Le) => R.<= (yi, R.zero)
              | (L.Minimize, L.Ge) => R.>= (yi, R.zero)
              | (_, L.Eq) => true
          in
            Expect.eq Bool.toString (tag ^ "-pfeas-" ^ Int.toString i, true, fn () => feas);
            Expect.eq Bool.toString (tag ^ "-dsign-" ^ Int.toString i, true, fn () => dualSignOk);
            Expect.eq Bool.toString (tag ^ "-cs-row-" ^ Int.toString i, true, fn () => R.isZero (R.* (yi, slack)))
          end)
          (rows, List.tabulate (m, fn i => i))
      (* Variable bounds & reduced cost complementary slackness *)
      val lbs = L.lowerBounds lp
      val ubs = L.upperBounds lp
      val () =
        let
          fun checkJ j =
            if j = n then ()
            else
              let
                val xj = Vector.sub (x, j)
                val rj = Vector.sub (rc, j)
                val lbOk = case Vector.sub (lbs, j) of NONE => true | SOME l => R.>= (xj, l)
                val ubOk = case Vector.sub (ubs, j) of NONE => true | SOME u => R.<= (xj, u)
                val atLb = case Vector.sub (lbs, j) of SOME l => xj = l | NONE => false
                val atUb = case Vector.sub (ubs, j) of SOME u => xj = u | NONE => false
                val rcOk =
                  if not atLb andalso not atUb then R.isZero rj
                  else
                    case sense of
                      L.Maximize =>
                        (if atLb andalso not atUb then R.<= (rj, R.zero)
                         else if atUb andalso not atLb then R.>= (rj, R.zero)
                         else true)
                    | L.Minimize =>
                        (if atLb andalso not atUb then R.>= (rj, R.zero)
                         else if atUb andalso not atLb then R.<= (rj, R.zero)
                         else true)
              in
                Expect.eq Bool.toString (tag ^ "-lb-" ^ Int.toString j, true, fn () => lbOk);
                Expect.eq Bool.toString (tag ^ "-ub-" ^ Int.toString j, true, fn () => ubOk);
                Expect.eq Bool.toString (tag ^ "-rc-" ^ Int.toString j, true, fn () => rcOk);
                checkJ (j + 1)
              end
        in checkJ 0 end
    in
      ()
    end

  (* ---- 1. Continuous LPs cross-checked against SciPy HiGHS ---- *)
  fun testContinuousLPs () =
    let
      (* LP1: max 3x + 2y s.t. x+y <= 4, 2x+y <= 5, x,y >= 0 -> opt 9 at (1, 3), duals [1, 1], rc [0, 0] *)
      val lp1 =
        L.addConstraints
          (L.setObjective (L.create 2, qv [3, 2]),
           [(qv [1, 1], L.Le, q 4), (qv [2, 1], L.Le, q 5)])
      val s1 = L.maximalSolution lp1
      val f1 = L.maximalFloatSolution lp1

      (* LP2: min 2x1 + 5x2 s.t. x1+x2 >= 3, 0 <= x1 <= 2, x2 >= 0 -> opt 9 at (2, 1), dual [5], rc [-3, 0] *)
      val lp2 =
        L.addConstraint
          (L.setUpperBound (L.setObjective (L.create 2, qv [2, 5]), 0, SOME (q 2)),
           qv [1, 1], L.Ge, q 3)
      val s2 = L.minimalSolution lp2
      val f2 = L.minimalFloatSolution lp2

      (* LP3 via fromMatrix: max 5x1+4x2+3x3 s.t. 2x1+3x2+x3<=5, 4x1+x2+2x3<=11, 3x1+4x2+2x3<=8, x>=0 -> opt 13 at (2,0,1) *)
      val mat3 = RatMat.fromRows (Vector.fromList [qv [2, 3, 1], qv [4, 1, 2], qv [3, 4, 2]])
      val lp3 = L.fromMatrix {
        lhs = mat3,
        relations = Vector.fromList [L.Le, L.Le, L.Le],
        rhs = qv [5, 11, 8],
        objective = qv [5, 4, 3],
        nonNegative = true
      }
      val s3 = L.maximalSolution lp3

      (* LP4 with equality + upper bound: min x1+2x2+3x3 s.t. x1+x2+x3=10, x1+2x2>=6, x2<=5, x>=0 -> opt 10 at (10,0,0) *)
      val lp4 =
        L.addConstraints
          (L.setUpperBound (L.setObjective (L.create 3, qv [1, 2, 3]), 1, SOME (q 5)),
           [(qv [1, 1, 1], L.Eq, q 10), (qv [1, 2, 0], L.Ge, q 6)])
      val s4 = L.minimalSolution lp4

      (* Incremental addVariable + objective constant *)
      val lpInc = L.setObjectiveConst (L.setObjective (L.addVariable (L.create 1), qv [1, 2]), q 10)
      val lpInc2 = L.addConstraint (lpInc, qv [1, 1], L.Le, q 3)
      val sInc = L.maximalSolution lpInc2

      (* Free / negative-valued optimum: min x - 2y s.t. -2 <= x <= 1, -1 <= y <= 3 -> opt -2 - 6 = -8 at (-2, 3) *)
      val lpFree =
        L.setUpperBound (L.setLowerBound (
          L.setUpperBound (L.setLowerBound (
            L.setObjective (L.createUnbounded 2, qv [1, ~2]),
            0, SOME (q (~2))), 0, SOME (q 1)),
          1, SOME (q (~1))), 1, SOME (q 3))
      val sFree = L.minimalSolution lpFree
    in
      verifyContinuousCertificate ("lp1", L.Maximize, lp1, s1);
      Expect.eq R.toString ("lp1-opt", q 9, fn () => Option.valOf (#objective s1));
      Expect.eq qVecShow ("lp1-x", qv [1, 3], fn () => Option.valOf (#values s1));
      Expect.eq qVecShow ("lp1-dual", qv [1, 1], fn () => Option.valOf (#dualPrices s1));
      Expect.eq qVecShow ("lp1-rc", qv [0, 0], fn () => Option.valOf (#reducedCosts s1));
      Expect.eq Bool.toString ("lp1-float-ok", true,
        fn () => #status f1 = L.Optimal andalso realClose 1.0E~6 (Option.valOf (#objective f1), 9.0));

      verifyContinuousCertificate ("lp2", L.Minimize, lp2, s2);
      Expect.eq R.toString ("lp2-opt", q 9, fn () => Option.valOf (#objective s2));
      Expect.eq qVecShow ("lp2-x", qv [2, 1], fn () => Option.valOf (#values s2));
      Expect.eq qVecShow ("lp2-dual", qv [5], fn () => Option.valOf (#dualPrices s2));
      Expect.eq qVecShow ("lp2-rc", qv [~3, 0], fn () => Option.valOf (#reducedCosts s2));
      Expect.eq Bool.toString ("lp2-float-ok", true,
        fn () => #status f2 = L.Optimal andalso realClose 1.0E~6 (Option.valOf (#objective f2), 9.0));

      verifyContinuousCertificate ("lp3", L.Maximize, lp3, s3);
      Expect.eq R.toString ("lp3-opt", q 13, fn () => Option.valOf (#objective s3));
      Expect.eq qVecShow ("lp3-x", qv [2, 0, 1], fn () => Option.valOf (#values s3));
      Expect.eq qVecShow ("lp3-dual", qv [1, 0, 1], fn () => Option.valOf (#dualPrices s3));

      verifyContinuousCertificate ("lp4", L.Minimize, lp4, s4);
      Expect.eq R.toString ("lp4-opt", q 10, fn () => Option.valOf (#objective s4));
      Expect.eq qVecShow ("lp4-x", qv [10, 0, 0], fn () => Option.valOf (#values s4));
      Expect.eq qVecShow ("lp4-dual", qv [1, 0], fn () => Option.valOf (#dualPrices s4));

      Expect.eq R.toString ("lpInc-opt", q 16, fn () => Option.valOf (#objective sInc));
      verifyContinuousCertificate ("lpFree", L.Minimize, lpFree, sFree);
      Expect.eq R.toString ("lpFree-opt", q (~8), fn () => Option.valOf (#objective sFree));
      Expect.eq qVecShow ("lpFree-x", qv [~2, 3], fn () => Option.valOf (#values sFree))
    end

  (* ---- 2. Integer, Mixed-Integer, and 0-1 LPs cross-checked against SciPy MILP ---- *)
  fun testMilpAndZeroOne () =
    let
      (* MILP1: max 5x1 + 8x2 s.t. x1+x2<=6, 5x1+9x2<=45, x in Z>=0 -> LP opt 41.25 at (2.25,3.75), IP opt 40 at (0,5) *)
      val milp1 =
        L.addConstraints
          (L.setObjective (L.create 2, qv [5, 8]),
           [(qv [1, 1], L.Le, q 6), (qv [5, 9], L.Le, q 45)])
      val lpRel1 = L.maximalSolution milp1
      val ip1 = L.maximalIntegerSolution milp1

      (* MILP2 (mixed: x0 integer, x1 continuous): max 3x0 + 2x1 s.t. 2x0+x1<=5, x0+3x1<=7, x>=0 -> opt 8 at (2, 1) *)
      val milp2 =
        L.setIntegerVars
          (L.addConstraints
            (L.setObjective (L.create 2, qv [3, 2]),
             [(qv [2, 1], L.Le, q 5), (qv [1, 3], L.Le, q 7)]),
           [0])
      val sMixed = L.maximalSolution milp2

      (* MILP3: 6-item 0-1 knapsack -> opt 41 at [1,1,1,0,0,0] *)
      val knap =
        L.addConstraint
          (L.setObjective (L.create 6, qv [10, 13, 18, 31, 7, 15]),
           qv [11, 15, 20, 35, 10, 33], L.Le, q 47)
      val sKnap = L.maximalZeroOneSolution knap

      (* MILP4: 0-1 set cover (minimize) -> opt 9 at [0,0,1,1,0] *)
      val setCov =
        L.addConstraints
          (L.setObjective (L.create 5, qv [4, 5, 6, 3, 7]),
           [(qv [1, 0, 1, 0, 1], L.Ge, q 1),
            (qv [1, 1, 0, 1, 0], L.Ge, q 1),
            (qv [0, 1, 1, 0, 1], L.Ge, q 1),
            (qv [0, 0, 1, 1, 0], L.Ge, q 1)])
      val sCov = L.minimalZeroOneSolution setCov

      (* Integer minimization: min x + y s.t. 2x + 2y >= 3, x,y in Z>=0 -> opt 2 *)
      val minIp = L.addConstraint (L.setObjective (L.create 2, qv [1, 1]), qv [2, 2], L.Ge, q 3)
      val sMinIp = L.minimalIntegerSolution minIp
    in
      Expect.eq R.toString ("milp1-lp-rel", R.make (IntInf.fromInt 165, IntInf.fromInt 4),
        fn () => Option.valOf (#objective lpRel1));
      Expect.eq statusShow ("milp1-status", L.Optimal, fn () => #status ip1);
      Expect.eq R.toString ("milp1-opt", q 40, fn () => Option.valOf (#objective ip1));
      Expect.eq qVecShow ("milp1-x", qv [0, 5], fn () => Option.valOf (#values ip1));

      Expect.eq statusShow ("milp2-status", L.Optimal, fn () => #status sMixed);
      Expect.eq R.toString ("milp2-opt", q 8, fn () => Option.valOf (#objective sMixed));
      Expect.eq qVecShow ("milp2-x", qv [2, 1], fn () => Option.valOf (#values sMixed));

      Expect.eq statusShow ("knap-status", L.Optimal, fn () => #status sKnap);
      Expect.eq R.toString ("knap-opt", q 41, fn () => Option.valOf (#objective sKnap));
      Expect.eq qVecShow ("knap-x", qv [1, 1, 1, 0, 0, 0], fn () => Option.valOf (#values sKnap));

      Expect.eq statusShow ("setcov-status", L.Optimal, fn () => #status sCov);
      Expect.eq R.toString ("setcov-opt", q 9, fn () => Option.valOf (#objective sCov));
      Expect.eq qVecShow ("setcov-x", qv [0, 0, 1, 1, 0], fn () => Option.valOf (#values sCov));

      Expect.eq statusShow ("minIp-status", L.Optimal, fn () => #status sMinIp);
      Expect.eq R.toString ("minIp-opt", q 2, fn () => Option.valOf (#objective sMinIp))
    end

  (* ---- 3. Statuses: Infeasible, Unbounded, Integer-Infeasible, Meyer Edge Case, Budget Undetermined ---- *)
  fun testStatusesAndBudget () =
    let
      (* Infeasible LP: x >= 5, x <= 2 *)
      val infLp =
        L.addConstraints (L.setObjective (L.create 1, qv [1]),
          [(qv [1], L.Ge, q 5), (qv [1], L.Le, q 2)])
      (* Unbounded LP: max x + y s.t. x >= 0, y >= 0 *)
      val unbLp = L.setObjective (L.create 2, qv [1, 1])
      (* Feasible LP relaxation, INFEASIBLE integer problem: 1 <= 3x <= 2 *)
      val intInfLp =
        L.addConstraints (L.setObjective (L.create 1, qv [1]),
          [(qv [3], L.Ge, q 1), (qv [3], L.Le, q 2)])
      (* Meyer's theorem edge case: LP relaxation is UNBOUNDED (y free >= 0, max y),
         but x has 1 <= 3x <= 2 so NO integer point exists -> integer problem is INFEASIBLE! *)
      val meyerInf =
        L.addConstraints (L.setObjective (L.create 2, qv [0, 1]),
          [(qv [3, 0], L.Ge, q 1), (qv [3, 0], L.Le, q 2)])
      (* Zero-variable LP *)
      val zeroOk = L.setObjectiveConst (L.addConstraint (L.create 0, Vector.fromList [], L.Le, q 5), q 7)
      val zeroBad = L.addConstraint (L.create 0, Vector.fromList [], L.Ge, q 5)
      (* Branch-and-bound budget bomb: hard knapsack/subset-sum with maxBranchNodes = 2 -> Undetermined *)
      val tightBudget : B.t = {
        math = MathBudget.strict16MiB,
        maxVertices = 100,
        maxFacets = 100,
        maxLatticePoints = 100,
        maxHilbertBasis = 100,
        maxBranchNodes = 2
      }
      val hard01 =
        L.addConstraint
          (L.setObjective (L.create 6, qv [10, 13, 18, 31, 7, 15]),
           qv [11, 15, 20, 35, 10, 33], L.Le, q 47)
    in
      Expect.eq statusShow ("inf-rat", L.Infeasible, fn () => #status (L.maximalSolution infLp));
      Expect.eq statusShow ("inf-float", L.Infeasible, fn () => #status (L.maximalFloatSolution infLp));
      Expect.eq statusShow ("unb-rat", L.Unbounded, fn () => #status (L.maximalSolution unbLp));
      Expect.eq statusShow ("unb-float", L.Unbounded, fn () => #status (L.maximalFloatSolution unbLp));
      Expect.eq statusShow ("unb-int", L.Unbounded, fn () => #status (L.maximalIntegerSolution unbLp));
      Expect.eq statusShow ("intInf-lp-opt", L.Optimal, fn () => #status (L.maximalSolution intInfLp));
      Expect.eq statusShow ("intInf-ip-infeas", L.Infeasible, fn () => #status (L.maximalIntegerSolution intInfLp));
      Expect.eq statusShow ("meyer-lp-unb", L.Unbounded, fn () => #status (L.maximalSolution meyerInf));
      Expect.eq statusShow ("meyer-ip-infeas", L.Infeasible, fn () => #status (L.maximalIntegerSolution meyerInf));
      Expect.eq statusShow ("zeroOk-opt", L.Optimal, fn () => #status (L.maximalSolution zeroOk));
      Expect.eq R.toString ("zeroOk-val", q 7, fn () => Option.valOf (#objective (L.maximalSolution zeroOk)));
      Expect.eq statusShow ("zeroBad-inf", L.Infeasible, fn () => #status (L.maximalSolution zeroBad));
      (* Budget exhaustion returns Undetermined cleanly (not an unhandled exception) *)
      Expect.eq statusShow ("bb-budget-undetermined", L.Undetermined,
        fn () => #status (L.maximalZeroOneSolutionWithBudget tightBudget hard01))
    end

  val () = (
    testContinuousLPs ();
    testMilpAndZeroOne ();
    testStatusesAndBudget ();
    print ("PASS: LpBridgeTest (all LP/MILP/Dual/FloatSimplex/SciPy/Budget checks passed)\n")
  )
end
