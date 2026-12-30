(* libraries: test/unit rational math/algebra math/nt math/realinf math/poly *)
(* Pillar 4 P4.M1 acceptance tests for GroebnerCtx:
   Runtime FieldCtx (Q, F_5, F_9) and EuclideanCtx (Z Kandri-Rody-Kapur
   D-polynomials + S-polynomials), all 9 monomial orders (Lex, GrLex, GrevLex,
   NegLex, NegGrevLex Mora local standard bases, Block, ProductOrder, Weighted,
   MatrixOrder), elimination, cofactors, and MathBudget -> Undetermined. *)

structure P4GroebnerCtxTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure MP = MPoly
  structure GC = GroebnerCtx

  val check = Expect.that
  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun qi (n : int) : R.t = R.fromIntInf (z n)
  fun mkM (es : int list) : MP.mono = Vector.fromList es
  fun mkSpec (vs : string list) : MP.ring_spec = {vars = Vector.fromList vs}

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises (label, fn MathError.Error {kind, ...} => kind = expected | _ => false, f)

  fun testOrdersAndFieldGroebner () =
    let
      val qF = RC.ratFieldCtx
      val qR = #ring qF
      val sp3 = mkSpec ["x", "y", "z"]

      (* Order classification *)
      val () = check ("Lex is global", GC.isGlobalOrder (3, GC.Lex) andalso not (GC.isLocalOrder (3, GC.Lex)))
      val () = check ("GrevLex is global", GC.isGlobalOrder (3, GC.GrevLex))
      val () = check ("NegLex is local", GC.isLocalOrder (3, GC.NegLex) andalso not (GC.isGlobalOrder (3, GC.NegLex)))
      val () = check ("NegGrevLex is local", GC.isLocalOrder (3, GC.NegGrevLex))
      val prodOrd = GC.ProductOrder [(1, GC.Lex), (2, GC.GrevLex)]
      val () = check ("ProductOrder global", GC.isGlobalOrder (3, prodOrd))
      val mixedOrd = GC.Block (1, GC.Lex, GC.NegGrevLex)
      val () = check ("Mixed order is neither global nor local",
        not (GC.isGlobalOrder (3, mixedOrd)) andalso not (GC.isLocalOrder (3, mixedOrd)))

      (* MatrixOrder equivalent to GrLex: rows [1,1,1], [1,0,0], [0,1,0] *)
      val matGrLex = GC.MatrixOrder (Vector.fromList [
        Vector.fromList [z 1, z 1, z 1],
        Vector.fromList [z 1, z 0, z 0],
        Vector.fromList [z 0, z 1, z 0]
      ])
      val () = check ("MatrixOrder GrLex is global", GC.isGlobalOrder (3, matGrLex))
      val () = check ("MatrixOrder matches GrLex comparison",
        GC.compareMono (3, matGrLex) (mkM [1, 1, 0], mkM [0, 2, 0]) = GREATER
        andalso GC.compareMono (3, matGrLex) (mkM [0, 0, 3], mkM [2, 0, 0]) = GREATER)
      val () = expectMathError ("Rank-deficient MatrixOrder raises Domain", MathError.Domain,
        fn () => GC.isGlobalOrder (2, GC.MatrixOrder (Vector.fromList [
          Vector.fromList [z 1, z 1],
          Vector.fromList [z 2, z 2]
        ])))

      (* Twisted cubic over Q: <y - x^2, z - x^3> under Lex (x > y > z) and MatrixOrder *)
      val rLex : GC.ring = {spec = sp3, order = GC.Lex}
      val rMat : GC.ring = {spec = sp3, order = matGrLex}
      val f1 = GC.fromTerms qR (rLex, [(qi 1, mkM [0, 1, 0]), (qi ~1, mkM [2, 0, 0])])
      val f2 = GC.fromTerms qR (rLex, [(qi 1, mkM [0, 0, 1]), (qi ~1, mkM [3, 0, 0])])
      val () =
        case GC.groebnerField GC.defaultBudget qF (rLex, [f1, f2]) of
          MathError.Decided {basis, ...} =>
            let
              (* Under Lex x > y > z: basis should contain y^3 - z^2 (elimination of x!) *)
              val elimPoly = GC.fromTerms qR (rLex, [(qi 1, mkM [0, 3, 0]), (qi ~1, mkM [0, 0, 2])])
            in
              check ("Twisted cubic Lex contains y^3 - z^2", GC.isMemberField qF (basis, elimPoly));
              check ("Twisted cubic Lex cofactor check",
                GC.verifyCofactor qR (GC.divModField qF (elimPoly, basis)))
            end
        | MathError.Undetermined _ => Expect.fail "Twisted cubic Lex should decide"

      (* Elimination ideal <x - t, y - t^2, z - t^3> intersect Q[x, y, z] *)
      val sp4 = mkSpec ["t", "x", "y", "z"]
      val r4 : GC.ring = {spec = sp4, order = GC.GrevLex}
      val g1 = GC.fromTerms qR (r4, [(qi 1, mkM [0, 1, 0, 0]), (qi ~1, mkM [1, 0, 0, 0])])
      val g2 = GC.fromTerms qR (r4, [(qi 1, mkM [0, 0, 1, 0]), (qi ~1, mkM [2, 0, 0, 0])])
      val g3 = GC.fromTerms qR (r4, [(qi 1, mkM [0, 0, 0, 1]), (qi ~1, mkM [3, 0, 0, 0])])
      val () =
        case GC.eliminateField GC.defaultBudget qF (r4, [g1, g2, g3], 1) of
          MathError.Decided {basis, ...} =>
            let
              val xzMinusY2 = GC.fromTerms qR (r4, [(qi 1, mkM [0, 1, 0, 1]), (qi ~1, mkM [0, 0, 2, 0])])
            in
              check ("eliminateField twisted cubic has 3 generators", List.length basis = 3);
              check ("eliminateField contains x*z - y^2", GC.isMemberField qF (basis, xzMinusY2))
            end
        | MathError.Undetermined _ => Expect.fail "eliminateField should decide"

      (* Groebner basis over finite field F_9 (runtime FieldCtx) *)
      val f9 = FF.init (z 3, 2)
      val f9F = FF.fieldCtx f9
      val f9R = #ring f9F
      val sp2 = mkSpec ["x", "y"]
      val rF9 : GC.ring = {spec = sp2, order = GC.Lex}
      val pA = GC.fromTerms f9R (rF9, [(FF.one f9, mkM [2, 0]), (FF.one f9, mkM [0, 2])]) (* x^2 + y^2 *)
      val pB = GC.fromTerms f9R (rF9, [(FF.one f9, mkM [1, 0]), (FF.gen f9, mkM [0, 1]), (FF.neg (f9, FF.one f9), mkM [0, 0])])
      val () =
        case GC.groebnerField GC.defaultBudget f9F (rF9, [pA, pB]) of
          MathError.Decided {basis, ...} =>
            (check ("F_9 Groebner basis nonempty", not (null basis));
             check ("F_9 original gens are members",
               GC.isMemberField f9F (basis, pA) andalso GC.isMemberField f9F (basis, pB)))
        | MathError.Undetermined _ => Expect.fail "F_9 Groebner should decide"

      (* Same problem via MatrixOrder matches GrLex *)
      val f1M = GC.fromTerms qR (rMat, [(qi 1, mkM [0, 1, 0]), (qi ~1, mkM [2, 0, 0])])
      val f2M = GC.fromTerms qR (rMat, [(qi 1, mkM [0, 0, 1]), (qi ~1, mkM [3, 0, 0])])
      val () =
        case GC.groebnerField GC.defaultBudget qF (rMat, [f1M, f2M]) of
          MathError.Decided {basis, ...} =>
            check ("MatrixOrder GB contains f1 and f2",
              GC.isMemberField qF (basis, f1M) andalso GC.isMemberField qF (basis, f2M))
        | MathError.Undetermined _ => Expect.fail "MatrixOrder GB should decide"
    in
      ()
    end

  fun testLocalMoraStandardBasis () =
    let
      val qF = RC.ratFieldCtx
      val qR = #ring qF
      val sp1 = mkSpec ["x"]
      val rLoc1 : GC.ring = {spec = sp1, order = GC.NegGrevLex}

      (* Classic Mora local test: in Q[x]_<x>, <x - x^2> = <x> since (1 - x) is a unit! *)
      val xMinusX2 = GC.fromTerms qR (rLoc1, [(qi 1, mkM [1]), (qi ~1, mkM [2])])
      val xPoly = GC.fromTerms qR (rLoc1, [(qi 1, mkM [1])])
      val nf = GC.normalFormField qF (xPoly, [xMinusX2])
      val () = check ("Mora normalFormField(x, [x - x^2]) = 0 in local ring", GC.isZero nf)

      (* In Q[x, y]_<x, y>, <1 + x> is the unit ideal <1>! *)
      val sp2 = mkSpec ["x", "y"]
      val rLoc2 : GC.ring = {spec = sp2, order = GC.NegGrevLex}
      val unitGen = GC.fromTerms qR (rLoc2, [(qi 1, mkM [0, 0]), (qi 1, mkM [1, 0])])
      val () =
        case GC.groebnerField GC.defaultBudget qF (rLoc2, [unitGen]) of
          MathError.Decided {basis, ...} =>
            check ("Local ideal <1 + x> contains y",
              GC.isMemberField qF (basis, GC.fromTerms qR (rLoc2, [(qi 1, mkM [0, 1])])))
        | MathError.Undetermined _ => Expect.fail "Local unit ideal should decide"

      (* Classic Greuel-Pfister local standard basis: I = <x^2 - y^3, x*y - y^2> under NegGrevLex (ds) *)
      val h1 = GC.fromTerms qR (rLoc2, [(qi 1, mkM [2, 0]), (qi ~1, mkM [0, 3])])
      val h2 = GC.fromTerms qR (rLoc2, [(qi 1, mkM [1, 1]), (qi ~1, mkM [0, 2])])
      val () =
        case GC.groebnerField GC.defaultBudget qF (rLoc2, [h1, h2]) of
          MathError.Decided {basis, ...} =>
            let
              (* x*h2 - y*h1 = y^4 - x*y^2; also y^3*(1 - y) = y^3 - y^4 in I -> y^3 in I_loc! *)
              val y3 = GC.fromTerms qR (rLoc2, [(qi 1, mkM [0, 3])])
            in
              check ("Local Mora SB contains original gens",
                GC.isMemberField qF (basis, h1) andalso GC.isMemberField qF (basis, h2));
              check ("Local Mora SB detects y^3 in localized ideal",
                GC.isMemberField qF (basis, y3))
            end
        | MathError.Undetermined _ => Expect.fail "Local Mora SB should decide"
    in
      ()
    end

  fun testEuclideanZGroebner () =
    let
      val zE = RC.intEuclideanCtx
      val zR = #ring zE
      val sp2 = mkSpec ["x", "y"]
      val rLex : GC.ring = {spec = sp2, order = GC.Lex}

      (* Case 1: <2x + y, 3x + 2> in Z[x, y] -> strong GB is {x - y + 2, 3y - 4} (or equivalent) *)
      val f1 = GC.fromTerms zR (rLex, [(z 2, mkM [1, 0]), (z 1, mkM [0, 1])])
      val f2 = GC.fromTerms zR (rLex, [(z 3, mkM [1, 0]), (z 2, mkM [0, 0])])
      val () =
        case GC.groebnerEuclidean GC.defaultBudget zE (rLex, [f1, f2]) of
          MathError.Decided {basis, ...} =>
            let
              val xMinusYPlus2 = GC.fromTerms zR (rLex, [(z 1, mkM [1, 0]), (z ~1, mkM [0, 1]), (z 2, mkM [0, 0])])
              val threeYMinus4 = GC.fromTerms zR (rLex, [(z 3, mkM [0, 1]), (z ~4, mkM [0, 0])])
            in
              check ("Z-GB satisfies Kandri-Rody-Kapur criterion", GC.verifyStrongBasisEuclidean zE basis);
              check ("Z-GB contains x - y + 2", GC.isMemberEuclidean zE (basis, xMinusYPlus2));
              check ("Z-GB contains 3y - 4", GC.isMemberEuclidean zE (basis, threeYMinus4));
              check ("Z-GB excludes 1", not (GC.isMemberEuclidean zE (basis, GC.one zR rLex)))
            end
        | MathError.Undetermined _ => Expect.fail "Z-GB case 1 should decide"

      (* Case 2: <2x + 1, 2y + 1> in Z[x, y] (coprime LMs, non-coprime LCs -> x - y MUST be discovered!) *)
      val g1 = GC.fromTerms zR (rLex, [(z 2, mkM [1, 0]), (z 1, mkM [0, 0])])
      val g2 = GC.fromTerms zR (rLex, [(z 2, mkM [0, 1]), (z 1, mkM [0, 0])])
      val () =
        case GC.groebnerEuclidean GC.defaultBudget zE (rLex, [g1, g2]) of
          MathError.Decided {basis, ...} =>
            let
              val xMinusY = GC.fromTerms zR (rLex, [(z 1, mkM [1, 0]), (z ~1, mkM [0, 1])])
            in
              check ("Z-GB <2x+1, 2y+1> satisfies KRK criterion", GC.verifyStrongBasisEuclidean zE basis);
              check ("Z-GB <2x+1, 2y+1> discovers x - y", GC.isMemberEuclidean zE (basis, xMinusY));
              check ("Z-GB <2x+1, 2y+1> excludes 1", not (GC.isMemberEuclidean zE (basis, GC.one zR rLex)))
            end
        | MathError.Undetermined _ => Expect.fail "Z-GB case 2 should decide"

      (* Case 3: <2x + 1, 3y + 1> in Z[x, y] (coprime LMs, coprime LCs -> D-poly discovers xy + x - y!) *)
      val h1 = GC.fromTerms zR (rLex, [(z 2, mkM [1, 0]), (z 1, mkM [0, 0])])
      val h2 = GC.fromTerms zR (rLex, [(z 3, mkM [0, 1]), (z 1, mkM [0, 0])])
      val () =
        case GC.groebnerEuclidean GC.defaultBudget zE (rLex, [h1, h2]) of
          MathError.Decided {basis, dPolysReduced, ...} =>
            let
              val xyPlusXMinusY = GC.fromTerms zR (rLex, [(z 1, mkM [1, 1]), (z 1, mkM [1, 0]), (z ~1, mkM [0, 1])])
            in
              check ("Z-GB <2x+1, 3y+1> executes D-polynomials", dPolysReduced >= 1);
              check ("Z-GB <2x+1, 3y+1> satisfies KRK criterion", GC.verifyStrongBasisEuclidean zE basis);
              check ("Z-GB <2x+1, 3y+1> discovers xy + x - y", GC.isMemberEuclidean zE (basis, xyPlusXMinusY));
              check ("Z-GB <2x+1, 3y+1> excludes 1", not (GC.isMemberEuclidean zE (basis, GC.one zR rLex)))
            end
        | MathError.Undetermined _ => Expect.fail "Z-GB case 3 should decide"

      (* Case 4: <2x, 3x + 1> in Z[x] -> strong GB is {x + 1, 2} *)
      val sp1 = mkSpec ["x"]
      val r1 : GC.ring = {spec = sp1, order = GC.Lex}
      val k1 = GC.fromTerms zR (r1, [(z 2, mkM [1])])
      val k2 = GC.fromTerms zR (r1, [(z 3, mkM [1]), (z 1, mkM [0])])
      val () =
        case GC.groebnerEuclidean GC.defaultBudget zE (r1, [k1, k2]) of
          MathError.Decided {basis, ...} =>
            (check ("Z[x] <2x, 3x+1> satisfies KRK", GC.verifyStrongBasisEuclidean zE basis);
             check ("Z[x] <2x, 3x+1> contains 2", GC.isMemberEuclidean zE (basis, GC.fromTerms zR (r1, [(z 2, mkM [0])])));
             check ("Z[x] <2x, 3x+1> contains x + 1", GC.isMemberEuclidean zE (basis, GC.fromTerms zR (r1, [(z 1, mkM [1]), (z 1, mkM [0])])));
             check ("Z[x] <2x, 3x+1> excludes 1", not (GC.isMemberEuclidean zE (basis, GC.one zR r1))))
        | MathError.Undetermined _ => Expect.fail "Z[x] case 4 should decide"

      (* Budget exhaustion returns MathError.Undetermined cleanly *)
      val sp4 = mkSpec ["a", "b", "c", "d"]
      val rC4 : GC.ring = {spec = sp4, order = GC.Lex}
      val qF = RC.ratFieldCtx
      val qR = #ring qF
      val c4 = [
        GC.fromTerms qR (rC4, [(qi 1, mkM [1,0,0,0]), (qi 1, mkM [0,1,0,0]), (qi 1, mkM [0,0,1,0]), (qi 1, mkM [0,0,0,1])]),
        GC.fromTerms qR (rC4, [(qi 1, mkM [1,1,0,0]), (qi 1, mkM [0,1,1,0]), (qi 1, mkM [0,0,1,1]), (qi 1, mkM [1,0,0,1])]),
        GC.fromTerms qR (rC4, [(qi 1, mkM [1,1,1,0]), (qi 1, mkM [0,1,1,1]), (qi 1, mkM [1,0,1,1]), (qi 1, mkM [1,1,0,1])]),
        GC.fromTerms qR (rC4, [(qi 1, mkM [1,1,1,1]), (qi ~1, mkM [0,0,0,0])])
      ]
      val tightBdg : GC.budget = {
        math = MathBudget.strict16MiB,
        maxSPolys = 2,
        maxBasisSize = 32,
        maxDegree = 16,
        maxTerms = 1000
      }
      val () = check ("Tight budget returns MathError.Undetermined",
        case GC.groebnerField tightBdg qF (rC4, c4) of
          MathError.Undetermined _ => true
        | MathError.Decided _ => false)
    in
      ()
    end

  val tests =
    Test.describe "math/poly/p4_groebner_ctx"
      [Test.it "orders-and-field-groebner" testOrdersAndFieldGroebner,
       Test.it "local-mora-standard-basis" testLocalMoraStandardBasis,
       Test.it "euclidean-z-groebner-and-budgets" testEuclideanZGroebner]
end

structure P4GroebnerCtxTestMain =
  Main (struct val name = "math/poly/p4_groebner_ctx" val tests = P4GroebnerCtxTest.tests end)
val () = P4GroebnerCtxTestMain.main ()
