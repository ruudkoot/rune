(* libraries: test/unit test/property rational *)
(* Property tests for lib/simplex: strong LP duality, feasibility and
   entailment soundness, checkpoint/restore exact reversibility, projection
   semantic equivalence and irredundancy, branch-and-bound optimality vs
   brute-force enumeration, and FloatSimplex agreement with RationalSimplex. *)
structure SimplexProps =
struct
  structure R = Rational
  structure RS = RationalSimplex
  structure FS = FloatSimplex

  fun qi n = R.fromInt n

  fun eqROpt (RS.Unbounded, RS.Unbounded) = true
    | eqROpt (RS.Infeasible, RS.Infeasible) = true
    | eqROpt (RS.Optimal (v1, s1), RS.Optimal (v2, s2)) = v1 = v2 andalso s1 = s2
    | eqROpt _ = false

  (* 1. Strong LP Duality Theorem:
        Primal: max c^T x  s.t. A x <= b, x >= 0
        Dual:   min b^T y  s.t. A^T y >= c, y >= 0
     Must satisfy:
       - Primal Optimal(p, false) <=> Dual Optimal(d, false) and p = d
       - Primal Unbounded => Dual Infeasible
       - Dual Unbounded => Primal Infeasible *)
  fun propStrongDuality () =
    let
      val genInt = Gen.intRange (~5, 5)
      val genLP =
        Gen.bind (Gen.pair (Gen.intRange (1, 4), Gen.intRange (1, 4))) (fn (m, n) =>
          Gen.triple
            (Gen.listOf (Gen.return m) (Gen.listOf (Gen.return n) genInt),
             Gen.listOf (Gen.return m) genInt,
             Gen.listOf (Gen.return n) genInt))
      fun showLP (aMat, bVec, cVec) =
        "m=" ^ Int.toString (List.length bVec) ^ " n=" ^ Int.toString (List.length cVec)
    in
      Prop.forAllGen (genLP, showLP) (fn (aMat, bVec, cVec) =>
        let
          val m = List.length bVec
          val n = List.length cVec
          (* Build Primal *)
          val pSt = RS.create ()
          val xs = List.tabulate (n, fn _ => RS.freshVar pSt)
          val () = List.app (fn x => ignore (RS.addConstraint (pSt, ([(qi 1, x)], qi 0), RS.Ge))) xs
          val _ =
            ListPair.app
              (fn (rowA, bi) =>
                let val terms = ListPair.map (fn (x, aij) => (qi aij, x)) (xs, rowA)
                in ignore (RS.addConstraint (pSt, (terms, qi (~bi)), RS.Le)) end)
              (aMat, bVec)
          val pObj = (ListPair.map (fn (x, cj) => (qi cj, x)) (xs, cVec), qi 0)
          val pRes = RS.sup (pSt, pObj)

          (* Build Dual *)
          val dSt = RS.create ()
          val ys = List.tabulate (m, fn _ => RS.freshVar dSt)
          val () = List.app (fn y => ignore (RS.addConstraint (dSt, ([(qi 1, y)], qi 0), RS.Ge))) ys
          val () =
            let
              fun addDualCol j =
                if j = n then ()
                else
                  let
                    val cj = List.nth (cVec, j)
                    val terms =
                      ListPair.map (fn (y, rowA) => (qi (List.nth (rowA, j)), y)) (ys, aMat)
                  in
                    ignore (RS.addConstraint (dSt, (terms, qi (~cj)), RS.Ge));
                    addDualCol (j + 1)
                  end
            in
              addDualCol 0
            end
          val dObj = (ListPair.map (fn (y, bi) => (qi bi, y)) (ys, bVec), qi 0)
          val dRes = RS.inf (dSt, dObj)
        in
          Prop.holds
            (case (pRes, dRes) of
               (RS.Optimal (pv, false), RS.Optimal (dv, false)) => pv = dv
             | (RS.Unbounded, RS.Infeasible) => true
             | (RS.Infeasible, RS.Unbounded) => true
             | (RS.Infeasible, RS.Infeasible) => true
             | _ => false)
        end)
    end

  (* 2. Feasibility and entailment soundness:
        Generate a witness point x* and linear constraints satisfied at x*.
        The store must be feasible, positive conic combinations must be
        entailed, and inf(x_i) <= x*_i <= sup(x_i). *)
  fun propFeasibilityAndEntailment () =
    let
      val genInt = Gen.intRange (~4, 4)
      val genCase =
        Gen.pair
          (Gen.listOf (Gen.return 3) genInt,
           Gen.listOf (Gen.intRange (1, 5))
             (Gen.triple (Gen.listOf (Gen.return 3) genInt, genInt, Gen.bool)))
    in
      Prop.forAllGen (genCase, fn _ => "witness-case") (fn (witness, rawCs) =>
        let
          val st = RS.create ()
          val vs = List.tabulate (3, fn _ => RS.freshVar st)
          fun evalAt (coeffs, const) =
            List.foldl R.+ (qi const)
              (ListPair.map (fn (c, w) => R.* (qi c, qi w)) (coeffs, witness))
          (* Build constraints (lin, strict) where lin <= 0 (or < 0) at witness *)
          val cs =
            List.map
              (fn (coeffs, c, wantStrict) =>
                let
                  val v = evalAt (coeffs, c)
                  val shift =
                    if R.< (v, R.zero) then qi c
                    else if R.> (v, R.zero) then R.- (qi c, v)
                    else qi c
                  val (c', strict) =
                    if wantStrict then (R.- (shift, R.one), true)
                    else (shift, false)
                  val lin = (ListPair.map (fn (x, a) => (qi a, x)) (vs, coeffs), c')
                in
                  (lin, strict)
                end)
              rawCs
          val allSat =
            List.all (fn (lin, strict) => RS.addConstraint (st, lin, if strict then RS.Lt else RS.Le)) cs
          (* Sum of all asserted constraints must be entailed (strict if any is strict) *)
          val sumTerms =
            List.foldl
              (fn (((ts, _), _), acc) => ts @ acc)
              []
              cs
          val sumConst = List.foldl (fn (((_, c), _), acc) => R.+ (c, acc)) R.zero cs
          val anyStrict = List.exists #2 cs
          val sumEntailed = RS.entailed (st, (sumTerms, sumConst), if anyStrict then RS.Lt else RS.Le)
          val witnessInBounds =
            ListPair.all
              (fn (v, w) =>
                let
                  val wr = qi w
                  val loOk =
                    case RS.inf (st, ([(qi 1, v)], qi 0)) of
                      RS.Unbounded => true
                    | RS.Optimal (lo, false) => R.<= (lo, wr)
                    | RS.Optimal (lo, true) => R.< (lo, wr)
                    | RS.Infeasible => false
                  val hiOk =
                    case RS.sup (st, ([(qi 1, v)], qi 0)) of
                      RS.Unbounded => true
                    | RS.Optimal (hi, false) => R.<= (wr, hi)
                    | RS.Optimal (hi, true) => R.< (wr, hi)
                    | RS.Infeasible => false
                in
                  loOk andalso hiOk
                end)
              (vs, witness)
        in
          Prop.holds (allSat andalso sumEntailed andalso witnessInBounds)
        end)
    end

  (* 3. Checkpoint/restore exact reversibility under arbitrary extra variables,
        constraints, pivots, and infeasible branches. *)
  fun propCheckpointRestore () =
    let
      val genCoeff = Gen.intRange (~3, 3)
      val genRel = Gen.elements (Vector.fromList [RS.Eq, RS.Le, RS.Lt, RS.Ge, RS.Gt])
      val genCon3 = Gen.triple (Gen.listOf (Gen.return 3) genCoeff, genCoeff, genRel)
      val genCon4 = Gen.triple (Gen.listOf (Gen.return 4) genCoeff, genCoeff, genRel)
      val genCase =
        Gen.pair
          (Gen.listOf (Gen.intRange (1, 4)) genCon3,
           Gen.listOf (Gen.intRange (1, 5)) genCon4)
    in
      Prop.forAllGen (genCase, fn _ => "checkpoint-case") (fn (baseCs, extraCs) =>
        let
          val st = RS.create ()
          val v0 = RS.freshVar st
          val v1 = RS.freshVar st
          val v2 = RS.freshVar st
          val baseVs = [v0, v1, v2]
          val () =
            List.app
              (fn (cs, k, rel) =>
                ignore (RS.addConstraint (st, (ListPair.map (fn (v, a) => (qi a, v)) (baseVs, cs), qi k), rel)))
              baseCs
          val probes =
            [([(qi 1, v0)], qi 0),
             ([(qi 1, v1)], qi 0),
             ([(qi 1, v2)], qi 0),
             ([(qi 1, v0), (qi 1, v1), (qi ~1, v2)], qi 0)]
          val beforeRes = List.map (fn l => (RS.inf (st, l), RS.sup (st, l))) probes
          val m = RS.checkpoint st
          val v3 = RS.freshVar st
          val extVs = [v0, v1, v2, v3]
          val () =
            List.app
              (fn (cs, k, rel) =>
                ignore (RS.addConstraint (st, (ListPair.map (fn (v, a) => (qi a, v)) (extVs, cs), qi k), rel)))
              extraCs
          val () = ignore (RS.inf (st, ([(qi 1, v0), (qi ~1, v3)], qi 0)))
          val () = RS.restore (st, m)
          val afterRes = List.map (fn l => (RS.inf (st, l), RS.sup (st, l))) probes
        in
          Prop.holds
            (ListPair.all
               (fn ((i1, s1), (i2, s2)) => eqROpt (i1, i2) andalso eqROpt (s1, s2))
               (beforeRes, afterRes))
        end)
    end

  (* 4. Projection equivalence & irredundancy:
        Projecting 4 variables onto 2 preserves inf/sup along arbitrary
        directions, mentions only kept variables, and contains no redundant
        constraints. *)
  fun propProjectEquivalence () =
    let
      val genCoeff = Gen.intRange (~2, 2)
      val genRel = Gen.elements (Vector.fromList [RS.Le, RS.Lt, RS.Ge, RS.Gt, RS.Eq])
      val genCon = Gen.triple (Gen.listOf (Gen.return 4) genCoeff, Gen.intRange (~3, 3), genRel)
      val genCase = Gen.listOf (Gen.intRange (1, 5)) genCon
    in
      Prop.forAllGen (genCase, fn _ => "project-case") (fn rawCs =>
        let
          val st = RS.create ()
          val v0 = RS.freshVar st
          val v1 = RS.freshVar st
          val v2 = RS.freshVar st
          val v3 = RS.freshVar st
          val allVs = [v0, v1, v2, v3]
          val () =
            List.app
              (fn (cs, k, rel) =>
                ignore (RS.addConstraint (st, (ListPair.map (fn (v, a) => (qi a, v)) (allVs, cs), qi k), rel)))
              rawCs
          val projected = RS.project (st, [v0, v1])
          val onlyKept =
            List.all (fn ((ts, _), _) => List.all (fn (_, v) => v = v0 orelse v = v1) ts) projected
          val allEntailedByOrig =
            List.all (fn (l, r) => RS.entailed (st, l, r)) projected

          val pSt = RS.create ()
          val p0 = RS.freshVar pSt
          val p1 = RS.freshVar pSt
          fun remap (ts, c) = (List.map (fn (a, v) => (a, if v = v0 then p0 else p1)) ts, c)
          val () = List.app (fn (l, r) => ignore (RS.addConstraint (pSt, remap l, r))) projected

          val dirs =
            [(1, 0), (0, 1), (1, 1), (1, ~1), (2, ~1), (~1, 3)]
          val sameExtremes =
            List.all
              (fn (a, b) =>
                let
                  val origL = ([(qi a, v0), (qi b, v1)], qi 0)
                  val projL = ([(qi a, p0), (qi b, p1)], qi 0)
                in
                  eqROpt (RS.inf (st, origL), RS.inf (pSt, projL))
                  andalso eqROpt (RS.sup (st, origL), RS.sup (pSt, projL))
                end)
              dirs

          (* Check irredundancy when feasible *)
          val irredundant =
            case RS.inf (pSt, ([], qi 0)) of
              RS.Infeasible => true
            | _ =>
                let
                  fun checkDrop idx =
                    if idx = List.length projected then true
                    else
                      let
                        val (targetL, targetR) = List.nth (projected, idx)
                        val tmp = RS.create ()
                        val t0 = RS.freshVar tmp
                        val t1 = RS.freshVar tmp
                        fun rm (ts, c) = (List.map (fn (a, v) => (a, if v = v0 then t0 else t1)) ts, c)
                        fun addOthers (i, []) = ()
                          | addOthers (i, (l, r) :: rest) =
                              (if i <> idx then ignore (RS.addConstraint (tmp, rm l, r)) else ();
                               addOthers (i + 1, rest))
                        val () = addOthers (0, projected)
                      in
                        not (RS.entailed (tmp, rm targetL, targetR)) andalso checkDrop (idx + 1)
                      end
                in
                  checkDrop 0
                end
        in
          Prop.holds (onlyKept andalso allEntailedByOrig andalso sameExtremes andalso irredundant)
        end)
    end

  (* 5. Branch-and-bound exactness against brute-force enumeration on [-4, 4]^2. *)
  fun propBbInfMatchesBruteForce () =
    let
      val genCoeff = Gen.intRange (~3, 3)
      val genRel = Gen.elements (Vector.fromList [RS.Le, RS.Lt, RS.Ge, RS.Gt])
      val genCon = Gen.triple (genCoeff, genCoeff, Gen.pair (Gen.intRange (~8, 8), genRel))
      val genCase = Gen.triple (Gen.listOf (Gen.intRange (1, 4)) genCon, genCoeff, genCoeff)
    in
      Prop.forAllGen (genCase, fn _ => "mip-case") (fn (cs, c0, c1) =>
        let
          val st = RS.create ()
          val x = RS.freshVar st
          val y = RS.freshVar st
          val () = ignore (RS.addConstraint (st, ([(qi 1, x)], qi 4), RS.Ge))
          val () = ignore (RS.addConstraint (st, ([(qi 1, x)], qi ~4), RS.Le))
          val () = ignore (RS.addConstraint (st, ([(qi 1, y)], qi 4), RS.Ge))
          val () = ignore (RS.addConstraint (st, ([(qi 1, y)], qi ~4), RS.Le))
          val () =
            List.app
              (fn (a, b, (k, rel)) =>
                ignore (RS.addConstraint (st, ([(qi a, x), (qi b, y)], qi k), rel)))
              cs
          val obj = ([(qi c0, x), (qi c1, y)], qi 0)
          val bbRes = RS.bbInf (st, [x, y], obj, qi 0)

          fun satCon (xv, yv) (a, b, (k, rel)) =
            let val v = a * xv + b * yv + k
            in
              case rel of
                RS.Le => v <= 0
              | RS.Lt => v < 0
              | RS.Ge => v >= 0
              | RS.Gt => v > 0
              | RS.Eq => v = 0
            end

          fun bruteMin (xv, yv, best) =
            if xv > 4 then best
            else if yv > 4 then bruteMin (xv + 1, ~4, best)
            else
              let
                val best' =
                  if List.all (satCon (xv, yv)) cs then
                    let val v = c0 * xv + c1 * yv
                    in
                      case best of
                        NONE => SOME v
                      | SOME bv => SOME (Int.min (bv, v))
                    end
                  else best
              in
                bruteMin (xv, yv + 1, best')
              end

          val expected = bruteMin (~4, ~4, NONE)
        in
          Prop.holds
            (case (expected, bbRes) of
               (NONE, NONE) => true
             | (SOME bv, SOME (rv, [(_, rx), (_, ry)])) =>
                 rv = qi bv
                 andalso R.isInt rx andalso R.isInt ry
                 andalso
                   let
                     val ix = IntInf.toInt (R.floor rx)
                     val iy = IntInf.toInt (R.floor ry)
                   in
                     ix >= ~4 andalso ix <= 4 andalso iy >= ~4 andalso iy <= 4
                     andalso List.all (satCon (ix, iy)) cs
                     andalso c0 * ix + c1 * iy = bv
                   end
             | _ => false)
        end)
    end

  (* 6. FloatSimplex agrees with RationalSimplex on well-conditioned bounded LPs. *)
  fun propFloatMatchesRational () =
    let
      val genCoeff = Gen.intRange (~4, 4)
      val genCase =
        Gen.triple
          (Gen.listOf (Gen.intRange (1, 4)) (Gen.triple (genCoeff, genCoeff, Gen.intRange (1, 10))),
           genCoeff,
           genCoeff)
    in
      Prop.forAllGen (genCase, fn _ => "float-vs-rat") (fn (cs, c0, c1) =>
        let
          val rSt = RS.create ()
          val rx = RS.freshVar rSt
          val ry = RS.freshVar rSt
          val fSt = FS.create ()
          val fx = FS.freshVar fSt
          val fy = FS.freshVar fSt
          val () =
            (ignore (RS.addConstraint (rSt, ([(qi 1, rx)], qi 0), RS.Ge));
             ignore (RS.addConstraint (rSt, ([(qi 1, ry)], qi 0), RS.Ge));
             ignore (RS.addConstraint (rSt, ([(qi 1, rx)], qi ~10), RS.Le));
             ignore (RS.addConstraint (rSt, ([(qi 1, ry)], qi ~10), RS.Le));
             ignore (FS.addConstraint (fSt, ([(1.0, fx)], 0.0), FS.Ge));
             ignore (FS.addConstraint (fSt, ([(1.0, fy)], 0.0), FS.Ge));
             ignore (FS.addConstraint (fSt, ([(1.0, fx)], ~10.0), FS.Le));
             ignore (FS.addConstraint (fSt, ([(1.0, fy)], ~10.0), FS.Le)))
          val () =
            List.app
              (fn (a, b, rhs) =>
                (ignore (RS.addConstraint (rSt, ([(qi a, rx), (qi b, ry)], qi (~rhs)), RS.Le));
                 ignore (FS.addConstraint (fSt, ([(Real.fromInt a, fx), (Real.fromInt b, fy)], Real.fromInt (~rhs)), FS.Le))))
              cs
          val rInf = RS.inf (rSt, ([(qi c0, rx), (qi c1, ry)], qi 0))
          val fInf = FS.inf (fSt, ([(Real.fromInt c0, fx), (Real.fromInt c1, fy)], 0.0))
          val rSup = RS.sup (rSt, ([(qi c0, rx), (qi c1, ry)], qi 0))
          val fSup = FS.sup (fSt, ([(Real.fromInt c0, fx), (Real.fromInt c1, fy)], 0.0))
          fun agree (RS.Infeasible, FS.Infeasible) = true
            | agree (RS.Unbounded, FS.Unbounded) = true
            | agree (RS.Optimal (rv, rs), FS.Optimal (fv, fs)) =
                rs = fs andalso Real.abs (R.toReal rv - fv) <= 1.0E~5
            | agree _ = false
        in
          Prop.holds (agree (rInf, fInf) andalso agree (rSup, fSup))
        end)
    end

  val tests =
    Test.describe "simplex/props"
      [Test.property "strong-duality" propStrongDuality,
       Test.property "feasibility-entailment" propFeasibilityAndEntailment,
       Test.property "checkpoint-restore" propCheckpointRestore,
       Test.property "project-equivalence" propProjectEquivalence,
       Test.property "bbInf-brute-force" propBbInfMatchesBruteForce,
       Test.property "float-matches-rational" propFloatMatchesRational]
end

structure SimplexPropsMain = Main (struct val name = "simplex/props" val tests = SimplexProps.tests end)
val () = SimplexPropsMain.main ()
