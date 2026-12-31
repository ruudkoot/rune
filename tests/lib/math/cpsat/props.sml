(* libraries: test/unit test/property collections random fd math/cpsat math/cpsat/io *)
(* QuickCheck property laws for `lib/math/cpsat` and `lib/math/cpsat/io`:
   1. Exact brute-force soundness of `CpSolver` + `CpModelChecker` on random
      linear, Boolean, half-reified, and arithmetic (`IntProd`/`LinMax`) CP models.
   2. `CpPresolve` on-vs-off differential equivalence (identical status and
      exact optimal objective, with postsolved solution verified on original model).
   3. `CpSatProto.encodeModel` / `decodeModel` binary wire round-trip fidelity. *)
structure CpSatProps =
struct
  structure M = CpModel
  structure C = CpModelChecker
  structure S = CpSolver
  structure L = CpSatLimits

  val ii = IntInf.fromInt
  val z0 = ii 0
  val z1 = ii 1

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 20,
        maxDiscards = cases * 5,
        maxShrinks = 50,
        exhaustiveBelow = 0,
        smallScope = 20
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  (* Enumerate all integer assignments in Cartesian product of bounded variable domains. *)
  fun bruteSolve (m : M.t) : (IntInf.int vector * real) option =
    let
      val view = M.inspect m
      val vars = #variables view
      val nv = Vector.length vars
      val domLists =
        List.tabulate (nv, fn i =>
          Option.getOpt (FdDomain.toList (#domain (Vector.sub (vars, i))), []))
      val best = ref (NONE : (IntInf.int vector * real) option)
      fun go ([], revAssign) =
            let val sol = Vector.fromList (List.rev revAssign)
            in
              case C.checkSolution (m, sol) of
                SOME _ => ()
              | NONE =>
                  let val ov = C.objectiveValue (m, sol)
                  in
                    case !best of
                      NONE => best := SOME (sol, ov)
                    | SOME (_, bv) =>
                        (case #objective view of
                           M.NoObjective => ()
                         | M.IntObjective {scalingFactor, ...} =>
                             let val better = if scalingFactor < 0.0 then ov > bv else ov < bv
                             in if better then best := SOME (sol, ov) else () end
                         | M.FloatObjective {maximize, ...} =>
                             let val better = if maximize then ov > bv else ov < bv
                             in if better then best := SOME (sol, ov) else () end)
                  end
            end
        | go (vals :: rest, revAssign) =
            List.app (fn v => go (rest, v :: revAssign)) vals
      val () = go (domLists, [])
    in
      !best
    end

  fun map3 f (a, b, c) = Gen.map f (Gen.triple (a, b, c))
  fun map4 f (a, b, c, d) =
    Gen.map (fn ((x, y), (z, w)) => f (x, y, z, w))
      (Gen.pair (Gen.pair (a, b), Gen.pair (c, d)))

  (* Generator for small 4-variable CP models (2 bools + 2 small ints, linear + reif + bool + objective). *)
  val genSmallModel : M.t Gen.gen =
    let
      val genLinSpec =
        map4 (fn (c0, c1, c2, rhs) => (c0, c1, c2, rhs))
          (Gen.intRange (~3, 3), Gen.intRange (~3, 3), Gen.intRange (~3, 3), Gen.intRange (~4, 8))
      val genObj =
        map4 (fn (o0, o1, o2, isMax) => (o0, o1, o2, isMax))
          (Gen.intRange (~4, 4), Gen.intRange (~4, 4), Gen.intRange (~4, 4), Gen.bool)
      val genEnf = Gen.intRange (0, 2) (* 0 = none, 1 = b0, 2 = ~b0 *)
    in
      map4 (fn (lins, (o0, o1, o2, isMax), enfMode, addMaxCon) =>
        let
          val m0 = M.withLimits (L.strict, M.withName ("rand", M.empty ()))
          val (b0, m1) = M.addBoolVar "b0" m0
          val (b1, m2) = M.addBoolVar "b1" m1
          val (x0, m3) = M.addIntVar {name = "x0", min = ii ~1, max = ii 3} m2
          val (x1, m4) = M.addIntVar {name = "x1", min = ii 0, max = ii 3} m3
          fun addL ((c0, c1, c2, rhs), m) =
            let
              val enfs =
                if enfMode = 1 then [b0]
                else if enfMode = 2 then [M.notLit b0]
                else []
            in
              #2 (M.addConstraintWith {
                name = "", enforcementLiterals = enfs,
                kind = M.Linear {
                  vars = Vector.fromList [b1, x0, x1],
                  coeffs = Vector.fromList [ii c0, ii c1, ii c2],
                  domain = FdDomain.interval (FdDomain.NegInf, FdDomain.Finite (ii rhs))
                }
              } m)
            end
          val m5 = List.foldl addL m4 lins
          val m6 =
            if addMaxCon then
              #2 (M.addLinMax {
                target = M.varExpr x1,
                exprs = Vector.fromList [M.varExpr x0, M.varExpr b0]
              } m5)
            else m5
          val terms = [(ii o0, b0), (ii o1, x0), (ii o2, x1)]
          val m7 = if isMax then M.maximize (terms, 0.0) m6 else M.minimize (terms, 0.0) m6
        in
          m7
        end)
        (Gen.listOf (Gen.intRange (1, 4)) genLinSpec, genObj, genEnf, Gen.bool)
    end

  val optsPresolveOn : S.options = {
    presolve = true, symmetry = true, probing = true,
    useLp = true, useCuts = true, maxCutRounds = 2,
    searchBranching = S.AutomaticSearch,
    enumerateAllSolutions = false, maxSolutions = NONE,
    fillTightenedDomains = false, randomSeed = 0w11, limits = L.strict
  }

  val optsPresolveOff : S.options = {
    presolve = false, symmetry = false, probing = false,
    useLp = false, useCuts = false, maxCutRounds = 0,
    searchBranching = S.AutomaticSearch,
    enumerateAllSolutions = false, maxSolutions = NONE,
    fillTightenedDomains = false, randomSeed = 0w11, limits = L.strict
  }

  (* ---- Property 1: CpSolver matches exact brute-force oracle & passes CpModelChecker ---- *)

  fun lawBruteForceSoundness () =
    runProp ("cpsolver-brute-force-soundness", 35,
      Prop.forAllGen (genSmallModel, fn _ => "small-cp-model") (fn m =>
        let
          val brute = bruteSolve m
          val rOn = S.solve optsPresolveOn m
          val rOff = S.solve optsPresolveOff m
        in
          Prop.holds (
            case brute of
              NONE => #status rOn = S.Infeasible andalso #status rOff = S.Infeasible
            | SOME (_, bestObj) =>
                #status rOn = S.Optimal
                andalso #status rOff = S.Optimal
                andalso C.checkSolution (m, #solution rOn) = NONE
                andalso C.checkSolution (m, #solution rOff) = NONE
                andalso approx (1.0e~6, #objectiveValue rOn, bestObj)
                andalso approx (1.0e~6, #objectiveValue rOff, bestObj))
        end))

  (* ---- Property 2: CpPresolve equivalence on random linear + affine + 2-SAT models ---- *)

  val genPresolveModel : M.t Gen.gen =
    let
      val genEq = map3 (fn (a, b, k) => (a, b, k))
                    (Gen.intRange (~2, 2), Gen.intRange (~2, 2), Gen.intRange (~3, 6))
    in
      map3 (fn ((a1, b1, k1), (a2, b2, k2), cObj) =>
        let
          val m0 = M.withLimits (L.strict, M.empty ())
          val (x, m1) = M.addIntVar {name = "x", min = ii 0, max = ii 5} m0
          val (y, m2) = M.addIntVar {name = "y", min = ii 0, max = ii 12} m1
          val (z, m3) = M.addIntVar {name = "z", min = ii 0, max = ii 5} m2
          val (p, m4) = M.addBoolVar "p" m3
          val (q, m5) = M.addBoolVar "q" m4
          (* Affine relation: y = 2*x + 1 *)
          val (_, m6) = M.addLinear {vars = [y, x], coeffs = [z1, ii ~2], domain = FdDomain.singleton z1} m5
          (* 2-SAT equivalence: p <=> q *)
          val (_, m7) = M.addBoolOr [M.notLit p, q] m6
          val (_, m8) = M.addBoolOr [M.notLit q, p] m7
          val (_, m9) = M.addLinear {
            vars = [x, z, p], coeffs = [ii a1, ii b1, z1],
            domain = FdDomain.interval (FdDomain.NegInf, FdDomain.Finite (ii k1))
          } m8
          val (_, m10) = M.addLinear {
            vars = [y, z, q], coeffs = [ii a2, ii b2, ii ~1],
            domain = FdDomain.interval (FdDomain.Finite (ii k2), FdDomain.PosInf)
          } m9
        in
          M.minimize ([(ii cObj, x), (z1, y), (ii ~1, z), (ii 2, p)], 0.0) m10
        end)
        (genEq, genEq, Gen.intRange (~3, 3))
    end

  fun lawPresolveEquivalence () =
    runProp ("presolve-on-off-equivalence", 30,
      Prop.forAllGen (genPresolveModel, fn _ => "presolve-model") (fn m =>
        let
          val rOn = S.solve optsPresolveOn m
          val rOff = S.solve optsPresolveOff m
        in
          Prop.holds (
            #status rOn = #status rOff
            andalso (case #status rOn of
                       S.Optimal =>
                         C.checkSolution (m, #solution rOn) = NONE
                         andalso approx (1.0e~6, #objectiveValue rOn, #objectiveValue rOff)
                     | S.Infeasible => true
                     | _ => false))
        end))

  (* ---- Property 3: CpModelProto binary wire round-trip fidelity ---- *)

  fun lawProtoRoundTrip () =
    runProp ("cp-model-proto-roundtrip", 30,
      Prop.forAllGen (genSmallModel, fn _ => "proto-model") (fn m =>
        let
          val bytes = CpSatProto.encodeModel m
          val m2 = CpSatProto.decodeModel L.strict bytes
          val r1 = S.solve optsPresolveOff m
          val r2 = S.solve optsPresolveOff m2
        in
          Prop.holds (
            C.validateModel m2 = NONE
            andalso M.numVars m2 = M.numVars m
            andalso M.numConstraints m2 = M.numConstraints m
            andalso #status r1 = #status r2
            andalso (case #status r1 of
                       S.Optimal =>
                         approx (1.0e~6, #objectiveValue r1, #objectiveValue r2)
                         andalso C.checkSolution (m, #solution r2) = NONE
                     | S.Infeasible => true
                     | _ => false))
        end))

  val tests =
    Test.describe "math/cpsat/props"
      [Test.it "brute-force-soundness" lawBruteForceSoundness,
       Test.it "presolve-on-off-equivalence" lawPresolveEquivalence,
       Test.it "cp-model-proto-roundtrip" lawProtoRoundTrip]
end

structure CpSatPropsMain =
  Main (struct val name = "math/cpsat/props" val tests = CpSatProps.tests end)
val () = CpSatPropsMain.main ()
