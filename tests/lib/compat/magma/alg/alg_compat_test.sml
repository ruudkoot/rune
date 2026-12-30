(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/linalg sparse/exact math/group math/ncalg compat/magma/alg *)
(* End-to-end acceptance suite exercising ALL 10 typed Magma V2.30 compatibility
   facades in `lib/compat/magma/alg`:
    1. MagmaAlgGen   (H88)
    2. MagmaAlgCon   (H89)
    3. MagmaAlgAss   (H90)
    4. MagmaAlgFP    (H91)
    5. MagmaAlgMat   (H92)
    6. MagmaAlgGrp   (H93)
    7. MagmaAlgBas   (H94)
    8. MagmaAlgInv   (H96)
    9. MagmaAlgClff  (H97)
   10. MagmaAlgNAss  (H98)

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure AlgCompatTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure MC = MatCtx
  structure PC = PolyCtx
  structure VS = VecSpace

  val strictBdg : MagmaAlgGen.budget = {
    math = MathBudget.strict16MiB,
    maxAlgDim = 64,
    maxGbDegree = 10,
    maxGbPolys = 64,
    maxGbOverlaps = 512,
    maxResolutionDeg = 6,
    maxCliffordDim = 8,
    maxGroupOrder = 24
  }

  val qCtx : R.t RC.field_ctx = RC.ratFieldCtx
  val qRing : R.t RC.ring_ctx = #ring qCtx
  val f2FF : bool RC.finite_field_ctx = RC.gf2FiniteFieldCtx
  val f2Ctx : bool RC.field_ctx = #field f2FF
  val f5Field : FF.field = FF.init (IntInf.fromInt 5, 1)
  val f5FF : FF.elt RC.finite_field_ctx = FF.finiteFieldCtx f5Field
  val f5Ctx : FF.elt RC.field_ctx = #field f5FF

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun qi (n : int) : R.t = R.fromInt n
  fun rEq (a : R.t, b : R.t) : bool = #equal qRing (a, b)
  fun f5i (n : int) : FF.elt = FF.ofInt (f5Field, z n)
  fun f2i (n : int) : bool = (n mod 2) <> 0

  fun ratVec (xs : int list) : R.t vector = Vector.fromList (List.map qi xs)
  fun ratMat (rows : int list list) : R.t MC.mat = Vector.fromList (List.map ratVec rows)
  fun f5Vec (xs : int list) : FF.elt vector = Vector.fromList (List.map f5i xs)
  fun f5Mat (rows : int list list) : FF.elt MC.mat = Vector.fromList (List.map f5Vec rows)
  fun f2Vec (xs : int list) : bool vector = Vector.fromList (List.map f2i xs)
  fun f2Mat (rows : int list list) : bool MC.mat = Vector.fromList (List.map f2Vec rows)

  fun expectInt (label : string, actual : int, expected : int) : unit =
    Expect.eq Int.toString (label, expected, fn () => actual)

  fun expectIntInf (label : string, actual : IntInf.int, expected : IntInf.int) : unit =
    Expect.eq IntInf.toString (label, expected, fn () => actual)

  fun vecEq (ctx : 'a RC.field_ctx) (a : 'a vector, b : 'a vector) : bool =
    Vector.length a = Vector.length b andalso
    let
      val eq = #equal (#ring ctx)
      fun go i =
        i >= Vector.length a
        orelse (eq (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1))
    in
      go 0
    end

  fun matEq (ctx : 'a RC.field_ctx) (a : 'a MC.mat, b : 'a MC.mat) : bool =
    Vector.length a = Vector.length b andalso
    let
      fun go i =
        i >= Vector.length a
        orelse (vecEq ctx (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1))
    in
      go 0
    end

  fun factorRatPoly (p : R.t PC.poly) : (R.t PC.poly * int) list =
    let val (_, fs) = PolyFactor.factorRatPoly (RatPoly.fromCoeffs p) in
      List.map (fn (f, e) => (RatPoly.toCoeffs f, e)) fs
    end

  fun factorFinitePoly (ffCtx : 'k RC.finite_field_ctx) (p : 'k PC.poly) : ('k PC.poly * int) list =
    #2 (PC.factorFiniteField ffCtx p)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": did not raise"))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.fail (label ^ ": expected " ^ MathError.kindToString expected
                        ^ ", got " ^ MathError.kindToString kind ^ " (" ^ msg ^ ")")

  fun mkQuatProds () : R.t vector vector vector =
    let
      val e0 = ratVec [1, 0, 0, 0]
      val e1 = ratVec [0, 1, 0, 0]
      val e2 = ratVec [0, 0, 1, 0]
      val e3 = ratVec [0, 0, 0, 1]
      val m0 = ratVec [~1, 0, 0, 0]
      val m1 = ratVec [0, ~1, 0, 0]
      val m2 = ratVec [0, 0, ~1, 0]
      val m3 = ratVec [0, 0, 0, ~1]
    in
      Vector.fromList [
        Vector.fromList [e0, e1, e2, e3],
        Vector.fromList [e1, m0, e3, m2],
        Vector.fromList [e2, m3, m0, e1],
        Vector.fromList [e3, e2, m1, m0]
      ]
    end

  fun mkUpperTri2 (ctx : 'a RC.field_ctx) : 'a vector vector vector =
    let
      val z0 = #zero (#ring ctx)
      val o1 = #one (#ring ctx)
      val zv = Vector.fromList [z0, z0, z0]
      val e0 = Vector.fromList [o1, z0, z0]
      val e1 = Vector.fromList [z0, o1, z0]
      val e2 = Vector.fromList [z0, z0, o1]
    in
      Vector.fromList [
        Vector.fromList [e0, e1, zv],
        Vector.fromList [zv, zv, e1],
        Vector.fromList [zv, zv, e2]
      ]
    end

  fun mkMat2Prods (ctx : 'a RC.field_ctx) : 'a vector vector vector =
    let
      val z0 = #zero (#ring ctx)
      val o1 = #one (#ring ctx)
      val zv = Vector.fromList [z0, z0, z0, z0]
      val e0 = Vector.fromList [o1, z0, z0, z0]
      val e1 = Vector.fromList [z0, o1, z0, z0]
      val e2 = Vector.fromList [z0, z0, o1, z0]
      val e3 = Vector.fromList [z0, z0, z0, o1]
    in
      Vector.fromList [
        Vector.fromList [e0, e1, zv, zv],
        Vector.fromList [zv, zv, e0, e1],
        Vector.fromList [e2, e3, zv, zv],
        Vector.fromList [zv, zv, e2, e3]
      ]
    end

  fun mkSo3Prods () : R.t vector vector vector =
    let
      val z0 = ratVec [0, 0, 0]
      val e0 = ratVec [1, 0, 0]
      val e1 = ratVec [0, 1, 0]
      val e2 = ratVec [0, 0, 1]
      val m0 = ratVec [~1, 0, 0]
      val m1 = ratVec [0, ~1, 0]
      val m2 = ratVec [0, 0, ~1]
    in
      Vector.fromList [
        Vector.fromList [z0, e2, m1],
        Vector.fromList [m2, z0, e0],
        Vector.fromList [e1, m0, z0]
      ]
    end

  (* ---- 1. MagmaAlgGen (H88) ---- *)
  fun testMagmaAlgGen () =
    let
      val defBdg = MagmaAlgGen.DefaultBudget
      val quat = MagmaAlgGen.Algebra strictBdg (qCtx, mkQuatProds ())
      val so3 = MagmaAlgGen.Algebra strictBdg (qCtx, mkSo3Prods ())
      val t2 = MagmaAlgGen.Algebra strictBdg (qCtx, mkUpperTri2 qCtx)
      val (isU, oneOpt) = MagmaAlgGen.IsUnitary quat
      val (isUSo3, _) = MagmaAlgGen.IsUnitary so3
      val lMat = MagmaAlgGen.RepresentationMatrix (quat, ratVec [0, 1, 0, 0], "Left")
      val rMat = MagmaAlgGen.RepresentationMatrix (quat, ratVec [0, 1, 0, 0], "Right")
      val (subC, incC) = MagmaAlgGen.Subalgebra strictBdg (quat, [ratVec [1, 0, 0, 0], ratVec [0, 1, 0, 0]])
      val idTwo = MagmaAlgGen.Ideal strictBdg (t2, [ratVec [0, 1, 0]])
      val idL = MagmaAlgGen.LeftIdeal strictBdg (t2, [ratVec [1, 0, 0]])
      val idR = MagmaAlgGen.RightIdeal strictBdg (t2, [ratVec [1, 0, 0]])
      val (quotT2, projT2) = MagmaAlgGen.Quotient (t2, idTwo)
      val (ctrQ, ctrInc) = MagmaAlgGen.Centre quat
      val centQ = MagmaAlgGen.Centroid quat
      val derQ = MagmaAlgGen.DerivationAlgebra quat
      val lnQ = MagmaAlgGen.LeftNucleus quat
      val mnQ = MagmaAlgGen.MidNucleus quat
      val rnQ = MagmaAlgGen.RightNucleus quat
      val annRad = MagmaAlgGen.Annihilator (t2, VS.fromGenerators (qCtx, 3, [ratVec [0, 1, 0]]))
      val ds = MagmaAlgGen.DirectSum (so3, t2)
      val tp = MagmaAlgGen.TensorProduct strictBdg (subC, subC)
    in
      Expect.that ("MagmaAlgGen.DefaultBudget positive", #maxAlgDim defBdg > 0);
      expectInt ("MagmaAlgGen.Dimension H = 4", MagmaAlgGen.Dimension quat, 4);
      expectInt ("MagmaAlgGen.Basis H len = 4", Vector.length (MagmaAlgGen.Basis quat), 4);
      Expect.that ("MagmaAlgGen.IsAssociative H", MagmaAlgGen.IsAssociative quat);
      Expect.that ("MagmaAlgGen.IsCommutative H = false", not (MagmaAlgGen.IsCommutative quat));
      Expect.that ("MagmaAlgGen.IsUnitary H", isU andalso Option.isSome oneOpt);
      Expect.that ("MagmaAlgGen.IsUnitary so3 = false", not isUSo3);
      Expect.that ("MagmaAlgGen.IsLie so3", MagmaAlgGen.IsLie so3);
      Expect.that ("MagmaAlgGen.IsJordan so3 = false", not (MagmaAlgGen.IsJordan so3));
      Expect.that ("MagmaAlgGen.RepresentationMatrix Left <> Right for i in H",
        not (matEq qCtx (lMat, rMat)));
      expectMathError ("MagmaAlgGen.RepresentationMatrix bad side", MathError.Domain, fn () =>
        MagmaAlgGen.RepresentationMatrix (quat, ratVec [1, 0, 0, 0], "Both"));
      expectInt ("MagmaAlgGen.Subalgebra C in H dim = 2", MagmaAlgGen.Dimension subC, 2);
      Expect.that ("MagmaAlgGen.Subalgebra inclusion maps 1 -> 1",
        vecEq qCtx (MathMap.applyHom (incC, ratVec [1, 0]), ratVec [1, 0, 0, 0]));
      expectInt ("MagmaAlgGen.LeftIdeal dim = 1", GenAlg.idealDim idL, 1);
      expectInt ("MagmaAlgGen.RightIdeal dim = 2", GenAlg.idealDim idR, 2);
      expectInt ("MagmaAlgGen.Quotient T2/rad dim = 2", MagmaAlgGen.Dimension quotT2, 2);
      Expect.that ("MagmaAlgGen.Quotient projection kills rad",
        vecEq qCtx (MathMap.applyHom (projT2, ratVec [0, 1, 0]), ratVec [0, 0]));
      expectInt ("MagmaAlgGen.Centre H dim = 1", MagmaAlgGen.Dimension ctrQ, 1);
      Expect.that ("MagmaAlgGen.Centre inclusion maps 1 -> 1",
        vecEq qCtx (MathMap.applyHom (ctrInc, ratVec [1]), ratVec [1, 0, 0, 0]));
      expectInt ("MagmaAlgGen.Centroid H dim = 1", List.length centQ, 1);
      expectInt ("MagmaAlgGen.DerivationAlgebra H dim = 3", List.length derQ, 3);
      Expect.that ("MagmaAlgGen nuclei of assoc H all dim 4",
        VS.dimension lnQ = 4 andalso VS.dimension mnQ = 4 andalso VS.dimension rnQ = 4);
      expectInt ("MagmaAlgGen.Annihilator of rad(T2) dim = 1", VS.dimension annRad, 1);
      expectInt ("MagmaAlgGen.DirectSum dim = 6", MagmaAlgGen.Dimension ds, 6);
      expectInt ("MagmaAlgGen.TensorProduct dim = 4", MagmaAlgGen.Dimension tp, 4)
    end

  (* ---- 2. MagmaAlgCon (H89) ---- *)
  fun testMagmaAlgCon () =
    let
      val m2 = MagmaAlgCon.AlgebraDense strictBdg (qCtx, mkMat2Prods qCtx)
      val nilp2 = MagmaAlgCon.AlgebraSparse strictBdg (qCtx, 2, [(0, 0, 1, qi 1)])
      val so3 = MagmaAlgCon.AlgebraDense strictBdg (qCtx, mkSo3Prods ())
      val diag2 = MagmaAlgCon.AlgebraSparse strictBdg (qCtx, 2, [(0, 0, 0, qi 1), (1, 1, 1, qi 1)])
      val e12 = ratVec [0, 1, 0, 0]
      val e21 = ratVec [0, 0, 1, 0]
      val prod = MagmaAlgCon.Mul (m2, e12, e21)
      val mp = MagmaAlgCon.MinimalPolynomial (m2, ratVec [0, 1, 1, 0])
      val cp = MagmaAlgCon.CharacteristicPolynomial (m2, ratVec [0, 1, 1, 0])
      val pMat = ratMat [[1, 1, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]]
      val m2Chg = MagmaAlgCon.ChangeBasis (m2, pMat)
      val peirce = MagmaAlgCon.PeirceDecomposition (m2, ratVec [1, 0, 0, 0])
      val (summands, bMats) = MagmaAlgCon.DirectSumDecomposition factorRatPoly diag2
      val swapHom = MagmaAlgCon.Hom (diag2, diag2, [ratVec [0, 1], ratVec [1, 0]])
    in
      expectInt ("MagmaAlgCon.Dimension M2 = 4", MagmaAlgCon.Dimension m2, 4);
      Expect.that ("MagmaAlgCon predicates on M2",
        MagmaAlgCon.IsAssociative m2 andalso not (MagmaAlgCon.IsCommutative m2)
        andalso MagmaAlgCon.IsAlternative m2 andalso not (MagmaAlgCon.IsLie m2)
        andalso not (MagmaAlgCon.IsJordan m2));
      Expect.that ("MagmaAlgCon predicates on nilp2",
        MagmaAlgCon.IsCommutative nilp2 andalso MagmaAlgCon.IsJordan nilp2
        andalso MagmaAlgCon.IsNilpotent nilp2 andalso MagmaAlgCon.IsSolvable nilp2);
      Expect.that ("MagmaAlgCon.IsLie so3", MagmaAlgCon.IsLie so3);
      Expect.that ("MagmaAlgCon.Mul e12*e21 = e11", vecEq qCtx (prod, ratVec [1, 0, 0, 0]));
      expectInt ("MagmaAlgCon.MinimalPolynomial deg = 2", Vector.length mp - 1, 2);
      expectInt ("MagmaAlgCon.CharacteristicPolynomial deg = 4", Vector.length cp - 1, 4);
      expectInt ("MagmaAlgCon.ChangeBasis preserves dim", MagmaAlgCon.Dimension m2Chg, 4);
      Expect.that ("MagmaAlgCon.PeirceDecomposition complete 1+1+1+1",
        #isComplete peirce andalso VS.dimension (#a00 peirce) = 1
        andalso VS.dimension (#a01 peirce) = 1 andalso VS.dimension (#a10 peirce) = 1
        andalso VS.dimension (#a11 peirce) = 1);
      expectInt ("MagmaAlgCon.DirectSumDecomposition QxQ count = 2", List.length summands, 2);
      expectInt ("MagmaAlgCon.DirectSumDecomposition basis mats = 2", List.length bMats, 2);
      Expect.that ("MagmaAlgCon.Hom swaps coordinates",
        vecEq qCtx (MathMap.applyHom (swapHom, ratVec [2, 5]), ratVec [5, 2]))
    end

  (* ---- 3. MagmaAlgAss (H90) ---- *)
  fun testMagmaAlgAss () =
    let
      val quat = MagmaAlgAss.AssociativeAlgebra strictBdg (qCtx, mkQuatProds ())
      val t2Q = MagmaAlgAss.AssociativeAlgebra strictBdg (qCtx, mkUpperTri2 qCtx)
      val t2F5 = MagmaAlgAss.AssociativeAlgebra strictBdg (f5Ctx, mkUpperTri2 f5Ctx)
      val radT2 = MagmaAlgAss.JacobsonRadical strictBdg t2Q
      val (ctrQ, ctrInc) = MagmaAlgAss.Centre quat
      val idemsQ = MagmaAlgAss.CentralIdempotents strictBdg factorRatPoly t2Q
      val idemsF5 = MagmaAlgAss.CentralIdempotentsFinite strictBdg f5FF t2F5
      val wmGen = MagmaAlgAss.WedderburnDecomposition strictBdg factorRatPoly t2Q
      val wmFin = MagmaAlgAss.WedderburnDecompositionFinite strictBdg f5FF t2F5
      val wmRat = MagmaAlgAss.WedderburnDecompositionRat strictBdg t2Q
      val xI = ratVec [0, 1, 0, 0]
      val mp = MagmaAlgAss.MinimalPolynomial (quat, xI)
      val cp = MagmaAlgAss.CharacteristicPolynomial (quat, xI)
      val tr = MagmaAlgAss.Trace (quat, ratVec [1, 0, 0, 0])
      val nm = MagmaAlgAss.Norm (quat, ratVec [2, 0, 0, 0])
      (* Orders over Z in Hamilton quaternions: Lipschitz order -> Hurwitz maximal order *)
      val id4Rat = RatMat.fromRows (Vector.fromList [
        ratVec [1, 0, 0, 0], ratVec [0, 1, 0, 0], ratVec [0, 0, 1, 0], ratVec [0, 0, 0, 1]
      ])
      val lipOrd = MagmaAlgAss.Order (quat, id4Rat)
      val discLip = MagmaAlgAss.Discriminant lipOrd
      val p2Ord = MagmaAlgAss.pMaximalOrder strictBdg (lipOrd, z 2)
      val maxOrd = MagmaAlgAss.MaximalOrder strictBdg lipOrd
      val li = MagmaAlgAss.LeftIdeal (maxOrd, [ratVec [2, 0, 0, 0]])
      val ri = MagmaAlgAss.RightIdeal (maxOrd, [ratVec [2, 0, 0, 0]])
      val ti = MagmaAlgAss.TwoSidedIdeal (maxOrd, [ratVec [2, 0, 0, 0]])
      val lOrd = MagmaAlgAss.LeftOrder li
      val rOrd = MagmaAlgAss.RightOrder ri
    in
      expectInt ("MagmaAlgAss.Dimension H = 4", MagmaAlgAss.Dimension quat, 4);
      expectInt ("MagmaAlgAss.JacobsonRadical T2 dim = 1", VS.dimension radT2, 1);
      Expect.that ("MagmaAlgAss.IsSemisimple H and not T2",
        MagmaAlgAss.IsSemisimple strictBdg quat andalso not (MagmaAlgAss.IsSemisimple strictBdg t2Q));
      Expect.that ("MagmaAlgAss.IsSimple H and not T2",
        MagmaAlgAss.IsSimple strictBdg quat andalso not (MagmaAlgAss.IsSimple strictBdg t2Q));
      expectInt ("MagmaAlgAss.Centre H dim = 1", MagmaAlgAss.Dimension ctrQ, 1);
      Expect.that ("MagmaAlgAss.Centre inclusion 1 -> 1",
        vecEq qCtx (MathMap.applyHom (ctrInc, ratVec [1]), ratVec [1, 0, 0, 0]));
      expectInt ("MagmaAlgAss.CentralIdempotents T2(Q) = 2", List.length idemsQ, 2);
      expectInt ("MagmaAlgAss.CentralIdempotentsFinite T2(F5) = 2", List.length idemsF5, 2);
      expectInt ("MagmaAlgAss.WedderburnDecomposition factors = 2", List.length (#factors wmGen), 2);
      expectInt ("MagmaAlgAss.WedderburnDecompositionFinite factors = 2", List.length (#factors wmFin), 2);
      expectInt ("MagmaAlgAss.WedderburnDecompositionRat factors = 2", List.length (#factors wmRat), 2);
      expectInt ("MagmaAlgAss.MinimalPolynomial i deg = 2", Vector.length mp - 1, 2);
      expectInt ("MagmaAlgAss.CharacteristicPolynomial i deg = 4", Vector.length cp - 1, 4);
      Expect.that ("MagmaAlgAss.Trace(1) = 4", rEq (tr, qi 4));
      Expect.that ("MagmaAlgAss.Norm(2) = 16", rEq (nm, qi 16));
      expectIntInf ("MagmaAlgAss.Discriminant Lipschitz = 256", IntInf.abs discLip, z 256);
      expectIntInf ("MagmaAlgAss.Discriminant pMaximal(2) = 64", IntInf.abs (MagmaAlgAss.Discriminant p2Ord), z 64);
      expectIntInf ("MagmaAlgAss.Discriminant MaximalOrder = 64", IntInf.abs (MagmaAlgAss.Discriminant maxOrd), z 64);
      Expect.that ("MagmaAlgAss.IsMaximal",
        not (MagmaAlgAss.IsMaximal strictBdg lipOrd) andalso MagmaAlgAss.IsMaximal strictBdg maxOrd);
      expectIntInf ("MagmaAlgAss.LeftOrder disc = 64", IntInf.abs (MagmaAlgAss.Discriminant lOrd), z 64);
      expectIntInf ("MagmaAlgAss.RightOrder disc = 64", IntInf.abs (MagmaAlgAss.Discriminant rOrd), z 64);
      expectIntInf ("MagmaAlgAss.TwoSidedIdeal LeftOrder disc = 64",
        IntInf.abs (MagmaAlgAss.Discriminant (MagmaAlgAss.LeftOrder ti)), z 64)
    end

  (* ---- 4. MagmaAlgFP (H91) ---- *)
  fun testMagmaAlgFP () =
    let
      val fa = MagmaAlgFP.FreeAlgebra (qCtx, Vector.fromList ["x", "y"])
      val x = MagmaAlgFP.Generator (fa, 0)
      val y = MagmaAlgFP.Generator (fa, 1)
      val one = FpAlg.one fa
      val rels = [
        FpAlg.sub (fa, FpAlg.mul (fa, x, x), one),
        FpAlg.sub (fa, FpAlg.mul (fa, y, y), one),
        FpAlg.add (fa, FpAlg.mul (fa, y, x), FpAlg.mul (fa, x, y))
      ]
      val gb =
        case MagmaAlgFP.GroebnerBasis strictBdg (fa, rels) of
          MathError.Decided b => b
        | MathError.Undetermined {reason, ...} => Expect.fail ("MagmaAlgFP.GroebnerBasis failed: " ^ reason)
      val gbDeg = MagmaAlgFP.GroebnerBasisDegree strictBdg (fa, rels, 3)
      val nf = MagmaAlgFP.NormalForm (fa, gb, FpAlg.mul (fa, y, x))
      val fpAlg =
        case MagmaAlgFP.QuotientAlgebra strictBdg (fa, rels) of
          MathError.Decided a => a
        | MathError.Undetermined {reason, ...} => Expect.fail ("MagmaAlgFP.QuotientAlgebra failed: " ^ reason)
      val hs = MagmaAlgFP.HilbertSeries strictBdg (fpAlg, 4)
      val mBasis = MagmaAlgFP.MonomialBasis strictBdg fpAlg
      val mulTabs = MagmaAlgFP.MultiplicationTables strictBdg fpAlg
      (* Weyl algebra A_1(Q) *)
      val w1 = MagmaAlgFP.WeylAlgebra (qCtx, 1)
      val wFa = FpAlg.pbwFreeAlg w1
      val wx = MagmaAlgFP.Generator (wFa, 0)
      val wd = MagmaAlgFP.Generator (wFa, 1)
      val wNf = MagmaAlgFP.PBWNormalForm (w1, FpAlg.mul (wFa, wd, wx))
      val expectedW = FpAlg.add (wFa, FpAlg.mul (wFa, wx, wd), FpAlg.one wFa)
      (* Exterior algebra Lambda(Q^3) *)
      val ext3 = MagmaAlgFP.ExteriorAlgebra strictBdg (qCtx, 3)
      val e1 = ratVec [0, 1, 0, 0, 0, 0, 0, 0]
      val e2 = ratVec [0, 0, 1, 0, 0, 0, 0, 0]
      val w12 = MagmaAlgFP.ExteriorWedge (ext3, e1, e2)
      val w21 = MagmaAlgFP.ExteriorWedge (ext3, e2, e1)
    in
      expectInt ("MagmaAlgFP.GroebnerBasis size = 3", List.length gb, 3);
      expectInt ("MagmaAlgFP.GroebnerBasisDegree size = 3", List.length gbDeg, 3);
      Expect.that ("MagmaAlgFP.NormalForm y*x = -x*y",
        FpAlg.isZero (FpAlg.add (fa, nf, FpAlg.mul (fa, x, y))));
      Expect.that ("MagmaAlgFP.IsFiniteDimensional", MagmaAlgFP.IsFiniteDimensional fpAlg);
      Expect.that ("MagmaAlgFP.HilbertSeries finite", #isFiniteDim hs);
      Expect.that ("MagmaAlgFP.MonomialBasis len = 4",
        case mBasis of SOME v => Vector.length v = 4 | NONE => false);
      Expect.that ("MagmaAlgFP.MultiplicationTables len = 4",
        case mulTabs of SOME v => Vector.length v = 4 | NONE => false);
      Expect.that ("MagmaAlgFP.PBWNormalForm d*x = x*d + 1",
        FpAlg.isZero (FpAlg.sub (wFa, wNf, expectedW)));
      Expect.that ("MagmaAlgFP.ExteriorWedge e1/\\e2 = -(e2/\\e1)",
        vecEq qCtx (w12, ratVec [0, 0, 0, 1, 0, 0, 0, 0])
        andalso vecEq qCtx (w21, ratVec [0, 0, 0, ~1, 0, 0, 0, 0]))
    end

  (* ---- 5. MagmaAlgMat (H92) ---- *)
  fun testMagmaAlgMat () =
    let
      val fullM2 = MagmaAlgMat.MatrixAlgebra strictBdg (f5Ctx, 2)
      val e11 = f5Mat [[1, 0], [0, 0]]
      val e12 = f5Mat [[0, 1], [0, 0]]
      val e22 = f5Mat [[0, 0], [0, 1]]
      val t2 = MagmaAlgMat.MatrixSubalgebra strictBdg (f5Ctx, 2, [e11, e12, e22])
      val mp = MagmaAlgMat.MinimalPolynomial (t2, e12)
      val cp = MagmaAlgMat.CharacteristicPolynomial (t2, e12)
      val cent = MagmaAlgMat.Centralizer strictBdg t2
      val ctr = MagmaAlgMat.Centre strictBdg t2
      val rad = MagmaAlgMat.JacobsonRadical strictBdg t2
      val cIdems = MagmaAlgMat.CentralIdempotents strictBdg (factorFinitePoly f5FF) t2
      val rng0 = Random.fromSeed 0w101
      val (pIdems, rng1) = MagmaAlgMat.PrimitiveIdempotentsFinite strictBdg f5FF (rng0, fullM2)
      val (wd, _) = MagmaAlgMat.WedderburnDecompositionFinite strictBdg f5FF (rng1, t2)
    in
      expectInt ("MagmaAlgMat.Degree M2 = 2", MagmaAlgMat.Degree fullM2, 2);
      expectInt ("MagmaAlgMat.Dimension M2 = 4", MagmaAlgMat.Dimension fullM2, 4);
      expectInt ("MagmaAlgMat.Dimension T2 = 3", MagmaAlgMat.Dimension t2, 3);
      expectInt ("MagmaAlgMat.Basis T2 len = 3", Vector.length (MagmaAlgMat.Basis t2), 3);
      Expect.that ("MagmaAlgMat.IsMember e12 in T2, e21 not in T2",
        MagmaAlgMat.IsMember (e12, t2) andalso not (MagmaAlgMat.IsMember (f5Mat [[0, 0], [1, 0]], t2)));
      expectInt ("MagmaAlgMat.MinimalPolynomial e12 deg = 2", Vector.length mp - 1, 2);
      expectInt ("MagmaAlgMat.CharacteristicPolynomial e12 deg = 2", Vector.length cp - 1, 2);
      expectInt ("MagmaAlgMat.Centralizer T2 dim = 1", MagmaAlgMat.Dimension cent, 1);
      expectInt ("MagmaAlgMat.Centre T2 dim = 1", MagmaAlgMat.Dimension ctr, 1);
      expectInt ("MagmaAlgMat.JacobsonRadical T2 dim = 1", Vector.length rad, 1);
      expectInt ("MagmaAlgMat.CentralIdempotents T2 = 2", List.length cIdems, 2);
      expectInt ("MagmaAlgMat.PrimitiveIdempotentsFinite M2(F5) = 2", List.length pIdems, 2);
      Expect.that ("MagmaAlgMat.WedderburnDecompositionFinite T2(F5)",
        not (#isSemisimple wd) andalso Vector.length (#radicalBasis wd) = 1
        andalso List.length (#blocks wd) = 2)
    end

  (* ---- 6. MagmaAlgGrp (H93) ---- *)
  fun testMagmaAlgGrp () =
    let
      val c2Elts = Vector.fromList [Perm.identity 2, Perm.fromCycles (2, [[1, 2]])]
      val gaC2 = MagmaAlgGrp.GroupAlgebraVector strictBdg (qRing, Perm.groupCtx 2, c2Elts)
      val gaTerms = MagmaAlgGrp.GroupAlgebraTerms (qRing, Perm.groupCtx 3)
      val s3Gens = [Perm.fromCycles (3, [[1, 2]]), Perm.fromCycles (3, [[1, 2, 3]])]
      val gaS3 = MagmaAlgGrp.GroupAlgebraPerm strictBdg (qRing, s3Gens)
      val p12 = Perm.fromCycles (3, [[1, 2]])
      val p123 = Perm.fromCycles (3, [[1, 2, 3]])
      val x = MagmaAlgGrp.FromTerms (gaS3, [(p12, qi 2), (p123, qi 3)])
      val y = MagmaAlgGrp.FromTerms (gaS3, [(p12, qi 1)])
      val xy = MagmaAlgGrp.Mul (gaS3, x, y)
      val invX = MagmaAlgGrp.Involution (gaS3, x)
      val xt = MagmaAlgGrp.FromTerms (gaTerms, [(p123, qi 4)])
      val xt3 = MagmaAlgGrp.Mul (gaTerms, MagmaAlgGrp.Mul (gaTerms, xt, xt), xt)
      val augId = MagmaAlgGrp.AugmentationIdeal gaS3
      val cBasis = MagmaAlgGrp.CentreBasis gaS3
      val cIdems = MagmaAlgGrp.CentralIdempotents strictBdg qCtx factorRatPoly gaS3
    in
      expectInt ("MagmaAlgGrp.Terms x len = 2", List.length (MagmaAlgGrp.Terms (gaS3, x)), 2);
      expectInt ("MagmaAlgGrp.Support x len = 2", List.length (MagmaAlgGrp.Support (gaS3, x)), 2);
      Expect.that ("MagmaAlgGrp.Augmentation x = 5", rEq (MagmaAlgGrp.Augmentation (gaS3, x), qi 5));
      Expect.that ("MagmaAlgGrp.Trace(x*y) = 2", rEq (MagmaAlgGrp.Trace (gaS3, xy), qi 2));
      Expect.that ("MagmaAlgGrp.Involution preserves augmentation",
        rEq (MagmaAlgGrp.Augmentation (gaS3, invX), qi 5));
      Expect.that ("MagmaAlgGrp.GroupAlgebraTerms (4*(123))^3 trace = 64",
        rEq (MagmaAlgGrp.Trace (gaTerms, xt3), qi 64));
      expectInt ("MagmaAlgGrp.AugmentationIdeal S3 dim = 5", List.length augId, 5);
      expectInt ("MagmaAlgGrp.CentreBasis S3 len = 3", Vector.length cBasis, 3);
      Expect.that ("MagmaAlgGrp.IsSemisimple Q[S3] and Q[C2]",
        MagmaAlgGrp.IsSemisimple qCtx gaS3 andalso MagmaAlgGrp.IsSemisimple qCtx gaC2);
      expectInt ("MagmaAlgGrp.CentralIdempotents Q[S3] = 3", List.length cIdems, 3)
    end

  (* ---- 7. MagmaAlgBas (H94) ---- *)
  fun testMagmaAlgBas () =
    let
      val q1 : MagmaAlgBas.quiver = {
        numVertices = 1,
        arrows = Vector.fromList [{id = 0, source = 0, target = 0, name = "x"}]
      }
      val x3 : MagmaAlgBas.path = {startVertex = 0, endVertex = 0, arrows = [0, 0, 0]}
      val algK3 = MagmaAlgBas.BasicAlgebra strictBdg (f2Ctx, q1, [[(x3, true)]])
      val algC2 = MagmaAlgBas.BasicAlgebraPGroup strictBdg (f2FF, Perm.groupCtx 2, [Perm.fromCycles (2, [[1, 2]])])
      val cartan = MagmaAlgBas.CartanMatrix algK3
      val s0 = MagmaAlgBas.SimpleModule (algK3, 0)
      val p0 = MagmaAlgBas.ProjectiveModule (algK3, 0)
      val i0 = MagmaAlgBas.InjectiveModule (algK3, 0)
      val (cov, epi, mults) = MagmaAlgBas.ProjectiveCover (algK3, s0)
      val res = MagmaAlgBas.CompactProjectiveResolution strictBdg (algK3, s0, 3)
      val (ext1Dim, ext1Basis) = MagmaAlgBas.Ext strictBdg (algK3, s0, s0, 1)
      val (tor1Dim, tor1Basis) = MagmaAlgBas.Tor strictBdg (algK3, s0, s0, 1)
      val coh = MagmaAlgBas.CohomologyRing strictBdg (algK3, s0, 3)
      val aInf = MagmaAlgBas.AInfinityRecord strictBdg (algK3, s0, 3, 3)
    in
      expectInt ("MagmaAlgBas.Dimension F2[x]/(x^3) = 3", MagmaAlgBas.Dimension algK3, 3);
      expectInt ("MagmaAlgBas.Dimension F2[C2] = 2", MagmaAlgBas.Dimension algC2, 2);
      expectInt ("MagmaAlgBas.NumberOfProjectives = 1", MagmaAlgBas.NumberOfProjectives algK3, 1);
      expectIntInf ("MagmaAlgBas.CartanMatrix(0,0) = 3", IntMat.sub (cartan, 0, 0), z 3);
      Expect.that ("MagmaAlgBas module dims S0=1, P0=3, I0=3",
        #dim s0 = 1 andalso #dim p0 = 3 andalso #dim i0 = 3);
      Expect.that ("MagmaAlgBas.ProjectiveCover dim=3, mult=[1]",
        #dim cov = 3 andalso Vector.length epi = 3 andalso Vector.sub (mults, 0) = 1);
      Expect.that ("MagmaAlgBas.CompactProjectiveResolution minimal maxDeg=3",
        #isMinimal res andalso #maxDegree res = 3);
      expectInt ("MagmaAlgBas.Ext^1 dim = 1", ext1Dim, 1);
      expectInt ("MagmaAlgBas.Ext^1 basis len = 1", List.length ext1Basis, 1);
      expectInt ("MagmaAlgBas.Tor_1 dim = 1", tor1Dim, 1);
      expectInt ("MagmaAlgBas.Tor_1 basis len = 1", List.length tor1Basis, 1);
      expectInt ("MagmaAlgBas.CohomologyRing maxDeg = 3", #maxDegree coh, 3);
      expectInt ("MagmaAlgBas.AInfinityRecord m_2..m_3 count = 2", List.length aInf, 2)
    end

  (* ---- 8. MagmaAlgInv (H96) ---- *)
  fun testMagmaAlgInv () =
    let
      val e11 = ratMat [[1, 0], [0, 0]]
      val e12 = ratMat [[0, 1], [0, 0]]
      val e22 = ratMat [[0, 0], [0, 1]]
      (* Clean anti-transpose on 2x2 upper triangular matrices over Q *)
      fun antiTrans2 (m : R.t MC.mat) : R.t MC.mat =
        let
          fun g (r, c) = Vector.sub (Vector.sub (m, r), c)
        in
          Vector.fromList [
            Vector.fromList [g (1, 1), g (0, 1)],
            Vector.fromList [g (1, 0), g (0, 0)]
          ]
        end
      val upperQ = MagmaAlgInv.StarAlgebra strictBdg (qCtx, 2, [e11, e12, e22], antiTrans2)
      val id3Q = ratMat [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
      val adjO3Q = MagmaAlgInv.AdjointAlgebra strictBdg (qCtx, [id3Q])
      val b0 = Vector.sub (InvAlg.basis adjO3Q, 0)
      val sb0 = MagmaAlgInv.Star (adjO3Q, b0)
      val symSp = MagmaAlgInv.SymmetricSpace adjO3Q
      val skewSp = MagmaAlgInv.SkewSymmetricSpace adjO3Q
      val taftQ = MagmaAlgInv.TaftDecomposition strictBdg factorRatPoly upperQ
      val j4F5 = f5Mat [[0, 0, 1, 0], [0, 0, 0, 1], [4, 0, 0, 0], [0, 4, 0, 0]]
      val adjSp4F5 = MagmaAlgInv.AdjointAlgebra strictBdg (f5Ctx, [j4F5])
      val rng0 = Random.fromSeed 0w202
      val (recSp4, rng1) = MagmaAlgInv.RecogniseStarAlgebra strictBdg f5FF (rng0, adjSp4F5)
      val (stSp4, rng2) = MagmaAlgInv.SimpleStarType strictBdg f5FF (rng1, adjSp4F5)
      val (isoGens, rng3) = MagmaAlgInv.IsometryGroup strictBdg f5FF (rng2, [j4F5])
      val (pseudoGens, _) = MagmaAlgInv.PseudoIsometryGroup strictBdg f5FF (rng3, [j4F5])
    in
      expectInt ("MagmaAlgInv.Dimension upperQ = 3", MagmaAlgInv.Dimension upperQ, 3);
      expectInt ("MagmaAlgInv.Dimension adjO3Q = 9", MagmaAlgInv.Dimension adjO3Q, 9);
      Expect.that ("MagmaAlgInv.Star involutive",
        vecEq qCtx (InvAlg.toCoords (adjO3Q, MagmaAlgInv.Star (adjO3Q, sb0)),
                    InvAlg.toCoords (adjO3Q, b0)));
      expectInt ("MagmaAlgInv.SymmetricSpace O3 dim = 6", VS.dimension symSp, 6);
      expectInt ("MagmaAlgInv.SkewSymmetricSpace O3 dim = 3", VS.dimension skewSp, 3);
      expectInt ("MagmaAlgInv.TaftDecomposition upperQ semi dim = 2",
        MagmaAlgInv.Dimension (#semisimpleSubalg taftQ), 2);
      Expect.that ("MagmaAlgInv.RecogniseStarAlgebra Sp4 recognised", #isRecognised recSp4);
      Expect.that ("MagmaAlgInv.SimpleStarType Sp4 = SymplecticStar",
        stSp4 = MagmaAlgInv.SymplecticStar);
      Expect.that ("MagmaAlgInv.IsometryGroup generators valid",
        not (List.null isoGens)
        andalso List.all (fn g => InvAlg.isIsometryOfForms f5Ctx ([j4F5], g)) isoGens);
      Expect.that ("MagmaAlgInv.PseudoIsometryGroup nonempty", not (List.null pseudoGens))
    end

  (* ---- 9. MagmaAlgClff (H97) ---- *)
  fun testMagmaAlgClff () =
    let
      val qMatH = ratMat [[~1, 0], [0, ~1]]
      val clH = MagmaAlgClff.CliffordAlgebra strictBdg (qCtx, qMatH)
      val psF2 = PolarSpace.orthogonalQuad (f2Ctx, f2Mat [[0, 1, 0], [0, 0, 0], [0, 0, 1]])
      val clF2 = MagmaAlgClff.CliffordAlgebraSpace strictBdg psF2
      val v1 = MagmaAlgClff.FromVector (clH, ratVec [1, 0])
      val v2 = MagmaAlgClff.FromVector (clH, ratVec [0, 1])
      val v12 = MagmaAlgClff.Mul (clH, v1, v2)
      val alphaV1 = MagmaAlgClff.MainInvolution (clH, v1)
      val revV12 = MagmaAlgClff.MainAntiautomorphism (clH, v12)
      val conjV1 = MagmaAlgClff.CliffordConjugation (clH, v1)
      val g2 = MagmaAlgClff.HomogeneousComponent (clH, CliffordAlg.add (clH, v1, v12), 2)
      val (evDim, evBas, evTabs) = MagmaAlgClff.EvenSubalgebra clH
      val ctr = MagmaAlgClff.Centre clH
      val sn = MagmaAlgClff.SpinorNorm (clH, MagmaAlgClff.FromVector (clH, ratVec [2, 3]))
      val sRep = MagmaAlgClff.SpinorRepresentation strictBdg clH
    in
      expectInt ("MagmaAlgClff.Dimension Cl(0,2) = 4", MagmaAlgClff.Dimension clH, 4);
      expectInt ("MagmaAlgClff.VectorDimension Cl(0,2) = 2", MagmaAlgClff.VectorDimension clH, 2);
      expectInt ("MagmaAlgClff.CliffordAlgebraSpace char-2 dim = 8", MagmaAlgClff.Dimension clF2, 8);
      Expect.that ("MagmaAlgClff.MainInvolution alpha(e1) = -e1",
        CliffordAlg.equal (clH, alphaV1, CliffordAlg.neg (clH, v1)));
      Expect.that ("MagmaAlgClff.MainAntiautomorphism beta(e1*e2) = e2*e1",
        CliffordAlg.equal (clH, revV12, MagmaAlgClff.Mul (clH, v2, v1)));
      Expect.that ("MagmaAlgClff.CliffordConjugation bar(e1) = -e1",
        CliffordAlg.equal (clH, conjV1, CliffordAlg.neg (clH, v1)));
      Expect.that ("MagmaAlgClff.HomogeneousComponent deg 2 = e1*e2",
        CliffordAlg.equal (clH, g2, v12));
      Expect.that ("MagmaAlgClff.EvenSubalgebra dim=2",
        evDim = 2 andalso Vector.length evBas = 2 andalso Vector.length evTabs = 2);
      expectInt ("MagmaAlgClff.Centre Cl(0,2) dim = 1", Vector.length ctr, 1);
      Expect.that ("MagmaAlgClff.SpinorNorm(2e1 + 3e2) = SOME (~13)",
        case sn of SOME s => rEq (s, qi ~13) | NONE => false);
      Expect.that ("MagmaAlgClff.SpinorRepresentation faithful", #isFaithful sRep)
    end

  (* ---- 10. MagmaAlgNAss (H98) ---- *)
  fun testMagmaAlgNAss () =
    let
      val cd4 = MagmaAlgNAss.CompositionAlgebra (qCtx, [qi ~1, qi ~1])
      val oct = MagmaAlgNAss.OctonionAlgebra (qCtx, (qi ~1, qi ~1, qi ~1))
      val sOct = MagmaAlgNAss.SplitOctonionAlgebra qCtx
      val ox = ratVec [1, 2, 0, ~1, 0, 1, 0, 0]
      val oy = ratVec [0, 1, 1, 0, ~1, 0, 1, 0]
      val oxy = MagmaAlgNAss.OctonionMul (oct, ox, oy)
      val nx = MagmaAlgNAss.OctonionNorm (oct, ox)
      val ny = MagmaAlgNAss.OctonionNorm (oct, oy)
      val nxy = MagmaAlgNAss.OctonionNorm (oct, oxy)
      val cx = MagmaAlgNAss.OctonionConjugate (oct, ox)
      val tri = MagmaAlgNAss.TrialityFromUnit (oct, ratVec [0, 1, 0, 0, 0, 0, 0, 0])
      val jMat = MagmaAlgNAss.JordanAlgebra (qCtx, NonAssocAlg.compToMulTables cd4)
      val spin = MagmaAlgNAss.SpinFactor (qCtx, ratMat [[1, 0], [0, 1]])
      val alb = MagmaAlgNAss.AlbertAlgebra (oct, (qi 1, qi 1, qi 1))
      val sAlb = MagmaAlgNAss.SplitAlbertAlgebra qCtx
      val aX = ratVec [
        1, 2, 3,
        0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0
      ]
      val aX2 = MagmaAlgNAss.JordanMul (sAlb, aX, aX)
      val gmp = MagmaAlgNAss.GenericMinimalPolynomial (sAlb, aX)
      val gtr = MagmaAlgNAss.GenericTrace (sAlb, aX)
      val gnm = MagmaAlgNAss.GenericNorm (sAlb, aX)
      val e1 = Vector.tabulate (27, fn i => if i = 0 then qi 1 else R.zero)
      val peirce = MagmaAlgNAss.PeirceDecomposition (sAlb, e1)
      val derSpin = MagmaAlgNAss.DerivationAlgebra strictBdg spin
    in
      expectInt ("MagmaAlgNAss.CompositionAlgebra H dim = 4", NonAssocAlg.compDim cd4, 4);
      expectInt ("MagmaAlgNAss.SplitOctonionAlgebra dim = 8", NonAssocAlg.compDim sOct, 8);
      Expect.that ("MagmaAlgNAss.OctonionNorm multiplicative", rEq (nxy, R.* (nx, ny)));
      Expect.that ("MagmaAlgNAss.OctonionConjugate x*bar(x) = N(x)*1",
        vecEq qCtx (MagmaAlgNAss.OctonionMul (oct, ox, cx),
                    Vector.tabulate (8, fn i => if i = 0 then nx else R.zero)));
      Expect.that ("MagmaAlgNAss.TrialityFromUnit valid", NonAssocAlg.trialityCheck (oct, tri));
      expectInt ("MagmaAlgNAss.JordanAlgebra dim = 4", NonAssocAlg.jordanDim jMat, 4);
      expectInt ("MagmaAlgNAss.AlbertAlgebra dim = 27", NonAssocAlg.jordanDim alb, 27);
      Expect.that ("MagmaAlgNAss.JordanMul diag(1,2,3)^2 = diag(1,4,9)",
        rEq (Vector.sub (aX2, 0), qi 1)
        andalso rEq (Vector.sub (aX2, 1), qi 4)
        andalso rEq (Vector.sub (aX2, 2), qi 9));
      expectInt ("MagmaAlgNAss.GenericMinimalPolynomial deg = 3", #degree gmp, 3);
      Expect.that ("MagmaAlgNAss.GenericTrace = 6", rEq (gtr, qi 6));
      Expect.that ("MagmaAlgNAss.GenericNorm = 6", rEq (gnm, qi 6));
      Expect.that ("MagmaAlgNAss.PeirceDecomposition Albert 1+16+10",
        VS.dimension (#j1 peirce) = 1
        andalso VS.dimension (#jHalf peirce) = 16
        andalso VS.dimension (#j0 peirce) = 10);
      expectInt ("MagmaAlgNAss.DerivationAlgebra spin(2) = so(2) dim 1", List.length derSpin, 1)
    end

  val tests =
    Test.describe "compat/magma/alg"
      [Test.it "magma-alg-gen-H88" testMagmaAlgGen,
       Test.it "magma-alg-con-H89" testMagmaAlgCon,
       Test.it "magma-alg-ass-H90" testMagmaAlgAss,
       Test.it "magma-alg-fp-H91" testMagmaAlgFP,
       Test.it "magma-alg-mat-H92" testMagmaAlgMat,
       Test.it "magma-alg-grp-H93" testMagmaAlgGrp,
       Test.it "magma-alg-bas-H94" testMagmaAlgBas,
       Test.it "magma-alg-inv-H96" testMagmaAlgInv,
       Test.it "magma-alg-clff-H97" testMagmaAlgClff,
       Test.it "magma-alg-nass-H98" testMagmaAlgNAss]
end

structure AlgCompatTestMain =
  Main (struct val name = "compat/magma/alg" val tests = AlgCompatTest.tests end)
val () = AlgCompatTestMain.main ()
