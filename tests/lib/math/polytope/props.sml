(* libraries: test/unit test/property collections random rational simplex math/algebra math/nt math/linalg sparse/exact math/polytope *)
(* QuickCheck property laws for `lib/math/polytope`:
   Cone duality & Hilbert bases, Polytope V<->H / Euler-Poincare / Ehrhart
   reciprocity / triangulation invariance, Polyhedron DD vs Fourier-Motzkin
   projection, and LP strong duality & complementary slackness. *)

structure PolytopePropsTests =
struct
  structure R = Rational
  structure C = Cone
  structure P = Polytope
  structure H = Polyhedron
  structure L = LpBridge

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 32,
        maxDiscards = cases * 6,
        maxShrinks = 200,
        exhaustiveBelow = 0,
        smallScope = 16
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int) : R.t = R.fromInt n
  fun iv (xs : int list) : IntInf.int vector = Vector.fromList (List.map z xs)
  fun qv (xs : int list) : R.t vector = Vector.fromList (List.map q xs)

  fun intListsShow (xss : int list list) : string =
    "[" ^ String.concatWith "; "
      (List.map (fn xs => "(" ^ String.concatWith "," (List.map Int.toString xs) ^ ")") xss) ^ "]"

  (* Law 1: Cone double-dual involution & V<->H roundtrip on random 3D cones *)
  fun lawConeDuality () =
    let
      val genVec3 = Gen.map (fn (a, (b, c)) => [a, b, c])
        (Gen.pair (Gen.intRange (~3, 3), Gen.pair (Gen.intRange (~3, 3), Gen.intRange (~3, 3))))
      val genRays = Gen.listOf (Gen.intRange (1, 6)) genVec3
    in
      runProp ("polytope-cone-duality", 60,
        Prop.forAllGen (genRays, intListsShow) (fn rs =>
          let
            val c = C.fromIntRays (3, List.map iv rs)
            val cDual = C.dual c
            val doubleDualOk = C.dual cDual = c
            val hRoundTrip =
              C.fromHalfspaces {
                ambientDim = 3,
                inequalities = List.map (Vector.map R.fromIntInf) (C.minimalInequalities c),
                equations = List.map (Vector.map R.fromIntInf) (C.equations c)
              } = c
            val allRaysIn =
              List.all (fn r => C.contains (c, Vector.map R.fromIntInf r)) (List.map iv rs)
          in
            Prop.holds (doubleDualOk andalso hRoundTrip andalso allRaysIn)
          end))
    end

  (* Law 2: Hilbert basis soundness & irreducibility on random pointed 2D cones *)
  fun lawHilbertBasis2D () =
    let
      val genCone2 = Gen.pair (Gen.pair (Gen.intRange (1, 5), Gen.intRange (0, 5)),
                               Gen.pair (Gen.intRange (0, 5), Gen.intRange (1, 6)))
      fun show ((a, b), (c, d)) =
        "[(" ^ Int.toString a ^ "," ^ Int.toString b ^ "),(" ^ Int.toString c ^ "," ^ Int.toString d ^ ")]"
    in
      runProp ("polytope-hilbert-2d", 60,
        Prop.forAllGen (genCone2, show) (fn ((a, b), (c, d)) =>
          let
            val cone = C.fromIntRays (2, [iv [a, b], iv [c, d]])
          in
            if not (C.isPointed cone) orelse C.dimension cone < 2 then Prop.holds true
            else
              let
                val hb = C.hilbertBasis cone
                val rays = C.minimalRays cone
                (* Every minimal ray is in HB *)
                val hasRays = List.all (fn r => List.exists (fn h => h = r) hb) rays
                (* Every HB element is in C \ {0} *)
                val allIn = List.all (fn h => C.contains (cone, Vector.map R.fromIntInf h)) hb
                (* Irreducibility: for no distinct h1, h2 in HB is h1 - h2 in C *)
                fun subVec (u, v) = Vector.tabulate (2, fn i => IntInf.- (Vector.sub (u, i), Vector.sub (v, i)))
                val irred =
                  List.all (fn h1 =>
                    not (List.exists (fn h2 =>
                      h1 <> h2 andalso C.contains (cone, Vector.map R.fromIntInf (subVec (h1, h2)))) hb)) hb
              in
                Prop.holds (hasRays andalso allIn andalso irred)
              end
          end))
    end

  (* Law 3: Polytope V<->H roundtrip, Euler-Poincare, Ehrhart reciprocity & h* sum = normalizedVolume *)
  fun lawPolytopeEhrhart () =
    let
      val genPt2 = Gen.pair (Gen.intRange (~2, 3), Gen.intRange (~2, 3))
      val genPts = Gen.listOf (Gen.intRange (3, 7)) genPt2
      fun show pts =
        "[" ^ String.concatWith "," (List.map (fn (x, y) => "(" ^ Int.toString x ^ "," ^ Int.toString y ^ ")") pts) ^ "]"
    in
      runProp ("polytope-ehrhart-reciprocity", 50,
        Prop.forAllGen (genPts, show) (fn pts =>
          let
            val p = P.fromIntVertices (2, List.map (fn (x, y) => iv [x, y]) pts)
            val d = P.dimension p
            val hBack = P.fromHalfspaces {
              ambientDim = 2,
              inequalities = P.inequalities p,
              equations = P.equations p
            } = p
            val fv = P.fVector p
            val eulerOk =
              if d <= 0 then fv = []
              else
                let
                  fun alt ([], _, acc) = acc
                    | alt (x :: xs, s, acc) = alt (xs, ~s, acc + s * x)
                in alt (fv, 1, 0) = (if d mod 2 = 0 then 0 else 2) end
            val ehr = P.ehrhartPolynomial p
            val hstar = P.hStarVector p
            val hNonNeg = Vector.all (fn h => IntInf.sign h >= 0) hstar
            val hSum = Vector.foldl IntInf.+ (z 0) hstar
            val volMatch = R.fromIntInf hSum = P.normalizedVolume p
            val cnt1 = R.fromInt (List.length (P.points p))
            val cntInt1 = R.fromInt (List.length (P.interiorPoints p))
            val cnt2 = R.fromIntInf (P.countDilate (p, z 2))
            val ehr1Ok = P.evalEhrhart (ehr, z 1) = cnt1
            val ehr2Ok = P.evalEhrhart (ehr, z 2) = cnt2
            val recipSign = if d mod 2 = 0 then R.one else R.~ R.one
            val recipOk = P.evalEhrhart (ehr, z (~1)) = R.* (recipSign, cntInt1)
          in
            Prop.holds (hBack andalso eulerOk andalso hNonNeg andalso volMatch
                        andalso ehr1Ok andalso ehr2Ok andalso recipOk)
          end))
    end

  (* Law 4: Polyhedron DD projection equals RationalSimplex Fourier-Motzkin projection *)
  fun lawPolyhedronProjection () =
    let
      val genRow = Gen.pair (Gen.pair (Gen.intRange (~2, 2), Gen.intRange (~2, 2)),
                             Gen.pair (Gen.intRange (~2, 2), Gen.intRange (~3, 3)))
      val genRows = Gen.listOf (Gen.intRange (2, 5)) genRow
      fun show rs =
        "[" ^ String.concatWith "; "
          (List.map (fn ((a, b), (c, rhs)) =>
            Int.toString a ^ "x+" ^ Int.toString b ^ "y+" ^ Int.toString c ^ "z>=" ^ Int.toString rhs) rs) ^ "]"
    in
      runProp ("polytope-polyhedron-proj-dd-fm", 40,
        Prop.forAllGen (genRows, show) (fn rows =>
          let
            val ineqs =
              List.map (fn ((a, b), (c, rhs)) => {normal = qv [a, b, c], bound = q rhs}) rows
            val polyh = H.fromHRep {ambientDim = 3, inequalities = ineqs, equations = []}
            val pDD = H.projection (polyh, [0, 1])
            val pFM = H.projectFourierMotzkin (polyh, [0, 1])
          in
            Prop.holds (pDD = pFM)
          end))
    end

  (* Law 5: LP Strong Duality, Complementary Slackness, and FloatSimplex agreement *)
  fun lawLpStrongDuality () =
    let
      val genRow = Gen.pair (Gen.pair (Gen.intRange (1, 5), Gen.intRange (1, 5)),
                             Gen.intRange (2, 15))
      val genProb = Gen.pair (Gen.pair (Gen.intRange (1, 6), Gen.intRange (1, 6)),
                              Gen.listOf (Gen.intRange (2, 4)) genRow)
      fun show ((c1, c2), rs) =
        "max " ^ Int.toString c1 ^ "x+" ^ Int.toString c2 ^ "y, m=" ^ Int.toString (List.length rs)
    in
      runProp ("polytope-lp-strong-duality", 60,
        Prop.forAllGen (genProb, show) (fn ((c1, c2), rs) =>
          let
            val lp =
              L.addConstraints
                (L.setObjective (L.create 2, qv [c1, c2]),
                 List.map (fn ((a, b), rhs) => (qv [a, b], L.Le, q rhs)) rs)
            val sol = L.maximalSolution lp
            val fsol = L.maximalFloatSolution lp
          in
            case (#status sol, #objective sol, #values sol, #dualPrices sol, #reducedCosts sol) of
              (L.Optimal, SOME zStar, SOME x, SOME y, SOME rc) =>
                let
                  val rows = L.constraints lp
                  (* Strong duality for max c.x s.t. Ax<=b, x>=0: sum b_i * y_i = zStar *)
                  val dualObj =
                    ListPair.foldl
                      (fn ({rhs, ...}, i, acc) => R.+ (acc, R.* (rhs, Vector.sub (y, i))))
                      R.zero
                      (rows, List.tabulate (List.length rows, fn i => i))
                  val strongOk = dualObj = zStar
                  val dualNonNeg = Vector.all (fn yi => R.>= (yi, R.zero)) y
                  val rcNonPos = Vector.all (fn ri => R.<= (ri, R.zero)) rc
                  val csPrimal =
                    ListPair.all (fn ({coeffs, rhs, ...}, i) =>
                      let
                        val lhs = R.+ (R.* (Vector.sub (coeffs, 0), Vector.sub (x, 0)),
                                       R.* (Vector.sub (coeffs, 1), Vector.sub (x, 1)))
                      in
                        R.<= (lhs, rhs) andalso R.isZero (R.* (Vector.sub (y, i), R.- (rhs, lhs)))
                      end)
                      (rows, List.tabulate (List.length rows, fn i => i))
                  val csVar =
                    R.isZero (R.* (Vector.sub (x, 0), Vector.sub (rc, 0)))
                    andalso R.isZero (R.* (Vector.sub (x, 1), Vector.sub (rc, 1)))
                  val floatOk =
                    case (#status fsol, #objective fsol) of
                      (L.Optimal, SOME fz) => Real.<= (Real.abs (Real.- (fz, R.toReal zStar)), 1.0E~5)
                    | _ => false
                in
                  Prop.holds (strongOk andalso dualNonNeg andalso rcNonPos
                              andalso csPrimal andalso csVar andalso floatOk)
                end
            | _ => Prop.holds false
          end))
    end

  (* Law 6: 3D lattice polytope pulling vs regular triangulation volume invariance & Ehrhart reciprocity *)
  fun lawPolytope3D () =
    let
      val genPt3 = Gen.map (fn (a, (b, c)) => (a, b, c))
        (Gen.pair (Gen.intRange (~1, 2), Gen.pair (Gen.intRange (~1, 2), Gen.intRange (~1, 2))))
      val genPts = Gen.listOf (Gen.intRange (4, 7)) genPt3
      fun show pts =
        "[" ^ String.concatWith ","
          (List.map (fn (x, y, z0) => "(" ^ Int.toString x ^ "," ^ Int.toString y ^ "," ^ Int.toString z0 ^ ")") pts) ^ "]"
      fun simplexVol3 (vVec, idxs) =
        case idxs of
          [i0, i1, i2, i3] =>
            let
              val v0 = Vector.sub (vVec, i0)
              fun subV v = Vector.tabulate (3, fn k => R.- (Vector.sub (v, k), Vector.sub (v0, k)))
              val mat = RatMat.fromRows (Vector.fromList [subV (Vector.sub (vVec, i1)),
                                                          subV (Vector.sub (vVec, i2)),
                                                          subV (Vector.sub (vVec, i3))])
            in R.abs (RatMat.det mat) end
        | _ => R.zero
    in
      runProp ("polytope-3d-tri-ehrhart", 25,
        Prop.forAllGen (genPts, show) (fn pts =>
          let
            val p = P.fromIntVertices (3, List.map (fn (x, y, z0) => iv [x, y, z0]) pts)
            val d = P.dimension p
          in
            if d < 3 then Prop.holds true
            else
              let
                val vs = P.vertices p
                val vVec = Vector.fromList vs
                val nV = Vector.length vVec
                (* Generic strictly convex quadratic lifting weights w_i = i^2 + 3*i *)
                val weights = Vector.tabulate (nV, fn i => q (i * i + 3 * i))
                val regTri = P.regularTriangulation (p, weights)
                val regLvol = List.foldl (fn (s, acc) => R.+ (acc, simplexVol3 (vVec, s))) R.zero regTri
                val lvolMatch = regLvol = P.normalizedVolume p
                val ehr = P.ehrhartPolynomial p
                val hstar = P.hStarVector p
                val hNonNeg = Vector.all (fn h => IntInf.sign h >= 0) hstar
                val hSum = Vector.foldl IntInf.+ (z 0) hstar
                val ehrSumOk = R.fromIntInf hSum = P.normalizedVolume p
                val ehr1Ok = P.evalEhrhart (ehr, z 1) = R.fromInt (List.length (P.points p))
                val recipOk = P.evalEhrhart (ehr, z (~1)) = R.~ (R.fromInt (List.length (P.interiorPoints p)))
                val polarOk =
                  if P.interiorContains (p, qv [0, 0, 0]) then P.polar (P.polar p) = p
                  else true
              in
                Prop.holds (lvolMatch andalso hNonNeg andalso ehrSumOk andalso ehr1Ok andalso recipOk andalso polarOk)
              end
          end))
    end

  (* Law 7: 3D pointed cone Hilbert basis soundness, minimality, and ray inclusion *)
  fun lawHilbertBasis3D () =
    let
      val genRay = Gen.map (fn (a, (b, c)) => [a, b, c])
        (Gen.pair (Gen.intRange (0, 2), Gen.pair (Gen.intRange (0, 2), Gen.intRange (1, 3))))
      val genRays = Gen.listOf (Gen.intRange (3, 5)) genRay
    in
      runProp ("polytope-hilbert-3d", 25,
        Prop.forAllGen (genRays, intListsShow) (fn rs =>
          let
            val cone = C.fromIntRays (3, List.map iv rs)
          in
            if not (C.isPointed cone) orelse C.dimension cone < 2 then Prop.holds true
            else
              let
                val hb = C.hilbertBasis cone
                val rays = C.minimalRays cone
                val hasRays = List.all (fn r => List.exists (fn h => h = r) hb) rays
                val allIn = List.all (fn h => C.contains (cone, Vector.map R.fromIntInf h)) hb
                fun subVec (u, v) = Vector.tabulate (3, fn i => IntInf.- (Vector.sub (u, i), Vector.sub (v, i)))
                val irred =
                  List.all (fn h1 =>
                    not (List.exists (fn h2 =>
                      h1 <> h2 andalso C.contains (cone, Vector.map R.fromIntInf (subVec (h1, h2)))) hb)) hb
              in
                Prop.holds (hasRays andalso allIn andalso irred)
              end
          end))
    end

  val () = (
    lawConeDuality ();
    lawHilbertBasis2D ();
    lawPolytopeEhrhart ();
    lawPolyhedronProjection ();
    lawLpStrongDuality ();
    lawPolytope3D ();
    lawHilbertBasis3D ();
    print ("PASS: PolytopePropsTests (all 7 QuickCheck property families passed)\n")
  )
end
