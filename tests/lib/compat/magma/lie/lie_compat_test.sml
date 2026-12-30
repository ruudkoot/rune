(* libraries: test/unit random rational math/algebra math/poly math/linalg math/group math/rep math/lie compat/magma/lie *)
(* End-to-end acceptance test suite exercising ALL 12 typed Magma V2.30 Lie
   Theory and Reductive Groups compatibility facades in `lib/compat/magma/lie`:
   1. MagmaCartan     (H105)
   2. MagmaRootSys    (H106)
   3. MagmaRootDtm    (H107)
   4. MagmaGrpCox     (H108)
   5. MagmaGrpRfl     (H109)
   6. MagmaAlgLie     (H110)
   7. MagmaAlgLieKM   (H111)
   8. MagmaAlgQEA     (H112)
   9. MagmaGrpLie     (H113)
   10. MagmaGrpRed    (H76, V2.29)
   11. MagmaLieReps   (H114)
   12. MagmaLie       (H104)

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure LieCompatTest =
struct
  structure Q = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure MC = MatCtx
  structure E = MathError
  structure AG = AbelianGroup
  structure PS = PolarSpace
  structure VS = VecSpace

  val bdg : LieBudget.t = LieBudget.strict16MiB
  val qCtx : Q.t RC.field_ctx = RC.ratFieldCtx
  val qRing : Q.t RC.ring_ctx = #ring qCtx
  val f5Field : FF.field = FF.init (IntInf.fromInt 5, 1)
  val f5FF : FF.elt RC.finite_field_ctx = FF.finiteFieldCtx f5Field
  val f5Ctx : FF.elt RC.field_ctx = FF.fieldCtx f5Field
  val f9Field : FF.field = FF.init (IntInf.fromInt 3, 2)
  val f9FF : FF.elt RC.finite_field_ctx = FF.finiteFieldCtx f9Field
  val f9Ctx : FF.elt RC.field_ctx = FF.fieldCtx f9Field

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun qi (n : int) : Q.t = Q.fromInt n
  fun zvec (xs : int list) : IntInf.int vector = Vector.fromList (List.map z xs)
  fun qvec (xs : int list) : Q.t vector = Vector.fromList (List.map qi xs)
  fun f5i (n : int) : FF.elt = FF.ofInt (f5Field, z n)
  fun f9i (n : int) : FF.elt = FF.ofInt (f9Field, z n)

  fun intMat (rows : int list list) : IntMat.t =
    IntMat.fromRows (Vector.fromList (List.map zvec rows))

  fun expectInt (label : string, actual : int, expected : int) : unit =
    Expect.eq Int.toString (label, expected, fn () => actual)

  fun expectIntInf (label : string, actual : IntInf.int, expected : IntInf.int) : unit =
    Expect.eq IntInf.toString (label, expected, fn () => actual)

  fun expectStr (label : string, actual : string, expected : string) : unit =
    Expect.eq (fn s => s) (label, expected, fn () => actual)

  fun expectDomainError (label : string, thunk : unit -> 'a) : unit =
    let
      val ok =
        (ignore (thunk ()); false)
        handle E.Error {kind = E.Domain, ...} => true
             | _ => false
    in
      Expect.that (label, ok)
    end

  (* ---- 1. MagmaCartan (H105) ---- *)

  fun testMagmaCartan () =
    let
      val _ = MagmaCartan.DefaultBudget
      val g2 = MagmaCartan.CartanSystem "G2"
      val h3 = MagmaCartan.CartanSystem "H3"
      val a2Aff = MagmaCartan.CartanSystem "A2~"
      val b2 = MagmaCartan.CartanSystem "B2"
      val c2 = MagmaCartan.Dual b2
      val parsed = MagmaCartan.ParseCartanName "A2 B2"
      val cmG2 = MagmaCartan.CartanMatrix "G2"
      val cmG2Of = MagmaCartan.CartanMatrixOf g2
      val xmG2 = MagmaCartan.CoxeterMatrix "G2"
      val xmG2Of = MagmaCartan.CoxeterMatrixOf g2
      val cgG2 = MagmaCartan.CoxeterGraph g2
      val ddG2 = MagmaCartan.DynkinDiagram g2
      val fromCM = MagmaCartan.FromCartanMatrix cmG2
      val fromXM = MagmaCartan.FromCoxeterMatrix xmG2
      val ds = MagmaCartan.DirectSum (b2, g2)
    in
      expectStr ("CartanName G2", MagmaCartan.CartanName g2, "G2");
      expectInt ("ParseCartanName A2 B2 len", List.length parsed, 2);
      Expect.that ("IsCartanMatrix G2", MagmaCartan.IsCartanMatrix cmG2);
      Expect.that ("IsCoxeterMatrix G2", MagmaCartan.IsCoxeterMatrix xmG2);
      expectInt ("CartanMatrixOf G2 rows", IntMat.rows cmG2Of, 2);
      expectInt ("CoxeterMatrixOf G2 rows", IntMat.rows xmG2Of, 2);
      expectInt ("CoxeterGraph G2 rank", #rank cgG2, 2);
      expectInt ("DynkinDiagram G2 edges", List.length (#edges ddG2), 1);
      expectStr ("FromCartanMatrix G2", MagmaCartan.CartanName fromCM, "G2");
      expectInt ("FromCoxeterMatrix G2 rank", MagmaCartan.Rank fromXM, 2);
      Expect.that ("G2 finite cryst irred not-sl",
        MagmaCartan.IsFinite g2 andalso MagmaCartan.IsCrystallographic g2 andalso
        MagmaCartan.IsIrreducible g2 andalso not (MagmaCartan.IsSimplyLaced g2));
      Expect.that ("H3 non-cryst finite",
        MagmaCartan.IsFinite h3 andalso not (MagmaCartan.IsCrystallographic h3));
      Expect.that ("A2~ affine not finite",
        MagmaCartan.IsAffine a2Aff andalso not (MagmaCartan.IsFinite a2Aff));
      expectInt ("CoxeterNumber G2 = 6", MagmaCartan.CoxeterNumber g2, 6);
      expectInt ("DualCoxeterNumber G2 = 4", MagmaCartan.DualCoxeterNumber g2, 4);
      Expect.that ("Exponents G2 = [1, 5]", MagmaCartan.Exponents g2 = [1, 5]);
      Expect.that ("FundamentalDegrees G2 = [2, 6]", MagmaCartan.FundamentalDegrees g2 = [2, 6]);
      Expect.that ("HighestRoot G2", MagmaCartan.HighestRoot g2 = zvec [3, 2] orelse MagmaCartan.HighestRoot g2 = zvec [2, 3]);
      Expect.that ("HighestShortRoot G2", MagmaCartan.HighestShortRoot g2 = zvec [2, 1] orelse MagmaCartan.HighestShortRoot g2 = zvec [1, 2]);
      expectIntInf ("CoxeterGroupOrder G2 = 12", MagmaCartan.CoxeterGroupOrder g2, z 12);
      expectInt ("DirectSum B2+G2 rank = 4", MagmaCartan.Rank ds, 4);
      expectInt ("Dual B2 rank = 2", MagmaCartan.Rank c2, 2);
      expectDomainError ("DynkinDiagram H3 raises Domain", fn () => MagmaCartan.DynkinDiagram h3);
      expectDomainError ("CoxeterGroupOrder A2~ raises Domain", fn () => MagmaCartan.CoxeterGroupOrder a2Aff)
    end

  (* ---- 2. MagmaRootSys (H106) ---- *)

  fun testMagmaRootSys () =
    let
      val _ = MagmaRootSys.DefaultBudget
      val rsB2 = MagmaRootSys.RootSystem bdg "B2"
      val cmB2 = MagmaRootSys.CartanMatrix rsB2
      val rsB2cm = MagmaRootSys.RootSystemFromCartanMatrix bdg cmB2
      val sr = MagmaRootSys.SimpleRoots rsB2
      val scr = MagmaRootSys.SimpleCoroots rsB2
      val rsB2m = MagmaRootSys.RootSystemFromMatrices bdg (sr, scr)
      val rsH3 = MagmaRootSys.RootSystem bdg "H3"
      val posB2 = MagmaRootSys.PositiveRoots rsB2
      val negB2 = MagmaRootSys.NegativeRoots rsB2
      val allB2 = MagmaRootSys.Roots rsB2
      val corB2 = MagmaRootSys.Coroots rsB2
      val hrIdx = MagmaRootSys.HighestRoot rsB2
      val ep = MagmaRootSys.ExtraspecialPairs rsB2
      val formB2 = MagmaRootSys.CoxeterForm rsB2
      val refMats = MagmaRootSys.SimpleReflectionMatrices rsB2
      val refPerms = MagmaRootSys.SimpleReflectionPermutations rsB2
      val (domW, word) = MagmaRootSys.DominantWeight (rsB2, qvec [~1, 1])
      val orbDec = MagmaRootSys.WeightOrbit bdg (rsB2, qvec [1, 0])
      val dualB2 = MagmaRootSys.Dual rsB2
      val ds = MagmaRootSys.DirectSum (rsB2, dualB2)
    in
      expectInt ("RootSys B2 rank", MagmaRootSys.Rank rsB2, 2);
      expectInt ("RootSys B2 dim", MagmaRootSys.Dimension rsB2, 2);
      expectInt ("RootSys B2 numPosRoots", MagmaRootSys.NumPosRoots rsB2, 4);
      expectInt ("RootSysFromCM numPos", MagmaRootSys.NumPosRoots rsB2cm, 4);
      expectInt ("RootSysFromMatrices numPos", MagmaRootSys.NumPosRoots rsB2m, 4);
      expectInt ("CoxeterMatrix B2 rows", IntMat.rows (MagmaRootSys.CoxeterMatrix rsB2), 2);
      Expect.that ("B2 cryst & irred", MagmaRootSys.IsCrystallographic rsB2 andalso MagmaRootSys.IsIrreducible rsB2);
      Expect.that ("H3 non-cryst cyc simple roots 3x3",
        not (MagmaRootSys.IsCrystallographic rsH3) andalso
        Vector.length (MagmaRootSys.SimpleRootsCyc rsH3) = 3 andalso
        Vector.length (MagmaRootSys.SimpleCorootsCyc rsH3) = 3);
      expectInt ("Roots B2 count = 8", Vector.length allB2, 8);
      expectInt ("Coroots B2 count = 8", Vector.length corB2, 8);
      expectInt ("PosRoots B2 = 4", Vector.length posB2, 4);
      expectInt ("NegRoots B2 = 4", Vector.length negB2, 4);
      Expect.that ("RootPosition alpha_0 = SOME 0",
        MagmaRootSys.RootPosition (rsB2, Vector.sub (posB2, 0)) = SOME 0);
      expectIntInf ("RootHeight highest root B2 = 3", MagmaRootSys.RootHeight (rsB2, hrIdx), z 3);
      Expect.that ("ExtraspecialPairs non-empty", Vector.length ep >= 2);
      Expect.that ("LieConstant_N nonzero for simple sum", MagmaRootSys.LieConstant_N (rsB2, 0, 1) <> z 0);
      expectInt ("CoxeterForm 2x2", RatMat.rows formB2, 2);
      expectInt ("SimpleReflectionMatrices len 2", Vector.length refMats, 2);
      expectInt ("SimpleReflectionPermutations len 2", Vector.length refPerms, 2);
      Expect.that ("DominantWeight non-negative",
        Vector.all (fn c => Q.>= (c, Q.zero)) domW andalso Vector.length word >= 1);
      Expect.that ("WeightOrbit B2 [1,0] size 4",
        case orbDec of E.Decided xs => List.length xs = 4 | E.Undetermined _ => false);
      expectInt ("DirectSum B2+C2 rank 4", MagmaRootSys.Rank ds, 4)
    end

  (* ---- 3. MagmaRootDtm (H107) ---- *)

  fun testMagmaRootDtm () =
    let
      val _ = MagmaRootDtm.DefaultBudget
      val rdSC = MagmaRootDtm.RootDatum bdg ("A3", RootDatum.SC)
      val rdAd = MagmaRootDtm.IrreducibleRootDatum bdg ("A", 3, RootDatum.Adjoint)
      val rdMat = MagmaRootDtm.RootDatumFromMatrices bdg (MagmaRootDtm.SimpleRoots rdSC, MagmaRootDtm.SimpleCoroots rdSC)
      val p13 = Perm.fromCycles (3, [[1, 3]])
      val rdTw = MagmaRootDtm.TwistedRootDatum bdg ("A3", RootDatum.SC, 2, p13)
      val rdTor = MagmaRootDtm.ToralRootDatum 2
      val rdExt = MagmaRootDtm.ExtendedRootDatum bdg (rdSC, 1)
      val rdBC = MagmaRootDtm.NonReducedBC bdg (2, RootDatum.SC)
      val rdDual = MagmaRootDtm.Dual rdSC
      val rdSum = MagmaRootDtm.DirectSum (rdSC, rdTor)
      val (isoEq, isoHom) = MagmaRootDtm.IsIsomorphic (rdSC, rdMat)
      val (isogEq, isogHom) = MagmaRootDtm.IsIsogenous (rdSC, rdAd)
      val _ = MagmaRootDtm.IsogenyType rdSC
    in
      expectInt ("A3 SC rank = 3", MagmaRootDtm.Rank rdSC, 3);
      expectInt ("A3 SC dim = 3", MagmaRootDtm.Dimension rdSC, 3);
      expectInt ("A3 CartanMatrix 3x3", IntMat.rows (MagmaRootDtm.CartanMatrix rdSC), 3);
      Expect.that ("A3 SC flags",
        MagmaRootDtm.IsSimplyConnected rdSC andalso not (MagmaRootDtm.IsAdjoint rdSC) andalso
        MagmaRootDtm.IsSemisimple rdSC andalso not (MagmaRootDtm.IsTwisted rdSC) andalso
        MagmaRootDtm.IsReduced rdSC);
      Expect.that ("A3 Adjoint flags", MagmaRootDtm.IsAdjoint rdAd andalso not (MagmaRootDtm.IsSimplyConnected rdAd));
      Expect.that ("2A3 twisted", MagmaRootDtm.IsTwisted rdTw);
      expectInt ("ToralRootDatum 2 dim = 2, rank = 0", MagmaRootDtm.Dimension rdTor + MagmaRootDtm.Rank rdTor, 2);
      expectInt ("ExtendedRootDatum dim = 4", MagmaRootDtm.Dimension rdExt, 4);
      Expect.that ("NonReducedBC not reduced", not (MagmaRootDtm.IsReduced rdBC));
      Expect.that ("Dual(SC) is Adjoint", MagmaRootDtm.IsAdjoint rdDual);
      expectInt ("DirectSum dim = 5", MagmaRootDtm.Dimension rdSum, 5);
      expectIntInf ("FundamentalGroup A3 Ad = 4", AG.order (MagmaRootDtm.FundamentalGroup rdAd), z 4);
      expectIntInf ("IsogenyGroup A3 SC = 4", AG.order (MagmaRootDtm.IsogenyGroup rdSC), z 4);
      expectIntInf ("CoisogenyGroup A3 Ad = 4", AG.order (MagmaRootDtm.CoisogenyGroup rdAd), z 4);
      expectIntInf ("CoisogenyGroup A3 SC = 1", AG.order (MagmaRootDtm.CoisogenyGroup rdSC), z 1);
      Expect.that ("IsIsomorphic (SC, rdMat) = true", isoEq andalso Option.isSome isoHom);
      Expect.that ("IsIsogenous (SC, Ad) = true", isogEq andalso Option.isSome isogHom)
    end

  (* ---- 4. MagmaGrpCox (H108) ---- *)

  fun testMagmaGrpCox () =
    let
      val _ = MagmaGrpCox.DefaultBudget
      val wA3 = MagmaGrpCox.CoxeterGroup bdg "A3"
      val wFp = MagmaGrpCox.CoxeterGroupFp bdg "A3"
      val wPerm = MagmaGrpCox.CoxeterGroupPerm bdg "A3"
      val wMat = MagmaGrpCox.CoxeterGroupMat bdg "A3"
      val wFromM = MagmaGrpCox.CoxeterGroupFromMatrix bdg (MagmaCartan.CoxeterMatrix "B2")
      val gens = MagmaGrpCox.Generators wA3
      val s1 = List.nth (gens, 0)
      val s2 = List.nth (gens, 1)
      val s121 = MagmaGrpCox.FromWord (wA3, Vector.fromList [1, 2, 1])
      val s121Mul = MagmaGrpCox.Mul (wA3, MagmaGrpCox.Mul (wA3, s1, s2), s1)
      val w0 = MagmaGrpCox.LongestElement wA3
      val id = MagmaGrpCox.Identity wA3
      val descDec = MagmaGrpCox.BruhatDescendants bdg (wA3, s121)
      val par = MagmaGrpCox.ReflectionSubgroup (wA3, [1, 2])
      val transDec = MagmaGrpCox.Transversal bdg (wA3, [1, 2])
      val poinc = MagmaGrpCox.PoincarePolynomial wA3
      val rDec = MagmaGrpCox.RPolynomial bdg (wA3, id, s121)
      val pDec = MagmaGrpCox.KazhdanLusztigPolynomial bdg (wA3, id, w0)
      val brOpt = MagmaGrpCox.BraidGroup wA3
    in
      expectInt ("A3 rank", MagmaGrpCox.Rank wA3, 3);
      Expect.that ("A3 finite", MagmaGrpCox.IsFinite wA3);
      expectIntInf ("|W(A3)| = 24", MagmaGrpCox.Order wA3, z 24);
      expectIntInf ("|W(Fp A3)| = 24", MagmaGrpCox.Order wFp, z 24);
      expectIntInf ("|W(Perm A3)| = 24", MagmaGrpCox.Order wPerm, z 24);
      expectIntInf ("|W(Mat A3)| = 24", MagmaGrpCox.Order wMat, z 24);
      expectIntInf ("|W(B2)| = 8", MagmaGrpCox.Order wFromM, z 8);
      Expect.that ("FromWord = Mul", s121 = s121Mul);
      expectInt ("Length s121 = 3", MagmaGrpCox.Length (wA3, s121), 3);
      expectInt ("Length w0(A3) = 6", MagmaGrpCox.Length (wA3, w0), 6);
      Expect.that ("Inv(s121) = s121", MagmaGrpCox.Inv (wA3, s121) = s121);
      Expect.that ("ReducedWord len 3", Vector.length (MagmaGrpCox.ReducedWord (wA3, s121)) = 3);
      Expect.that ("LeftDescentSet s121 = [1, 2]", MagmaGrpCox.LeftDescentSet (wA3, s121) = [1, 2]);
      Expect.that ("RightDescentSet s121 = [1, 2]", MagmaGrpCox.RightDescentSet (wA3, s121) = [1, 2]);
      Expect.that ("Bruhat s1 <= s121 <= w0",
        MagmaGrpCox.BruhatLessOrEqual (wA3, s1, s121) andalso
        MagmaGrpCox.BruhatLessOrEqual (wA3, s121, w0));
      Expect.that ("BruhatDescendants s121 count = 6",
        case descDec of E.Decided xs => List.length xs = 6 | E.Undetermined _ => false);
      expectInt ("ReflectionSubgroup [1,2] rank = 2", #rank par, 2);
      Expect.that ("Transversal A3/A2 count = 4",
        case transDec of E.Decided xs => List.length xs = 4 | E.Undetermined _ => false);
      expectInt ("PoincarePolynomial A3 degree = 6", IntPoly.degree poinc, 6);
      Expect.that ("RPolynomial degree = 3",
        case rDec of E.Decided p => IntPoly.degree p = 3 | E.Undetermined _ => false);
      Expect.that ("KL P_{1, w0} = 1",
        case pDec of E.Decided p => IntPoly.degree p = 0 andalso IntPoly.coeff (p, 0) = z 1 | E.Undetermined _ => false);
      Expect.that ("BraidGroup A3 = SOME", Option.isSome brOpt)
    end

  (* ---- 5. MagmaGrpRfl (H109) ---- *)

  fun testMagmaGrpRfl () =
    let
      val _ = MagmaGrpRfl.DefaultBudget
      val g4 = MagmaGrpRfl.ShephardTodd bdg 4
      val g23 = MagmaGrpRfl.ShephardTodd bdg 23
      val g312 = MagmaGrpRfl.ShephardToddImprimitive bdg (3, 1, 2)
      val rB2 = MagmaGrpRfl.ReflectionGroup bdg "B2"
      val rCustom = MagmaGrpRfl.ComplexReflectionGroup bdg
        (MagmaGrpRfl.Roots g4, MagmaGrpRfl.Coroots g4, Vector.fromList [3, 3])
      val refsG4 = MagmaGrpRfl.Reflections bdg g4
      val subG4 = MagmaGrpRfl.ReflectionSubgroup bdg (g4, [1])
      val poincG4 = MagmaGrpRfl.SteinbergPoincarePolynomial g4
    in
      expectInt ("G4 rank = 2", MagmaGrpRfl.Rank g4, 2);
      expectInt ("G4 dim = 2", MagmaGrpRfl.Dimension g4, 2);
      expectIntInf ("|G4| = 24", MagmaGrpRfl.Order g4, z 24);
      expectIntInf ("|G23| = 120", MagmaGrpRfl.Order g23, z 120);
      expectIntInf ("|G(3,1,2)| = 18", MagmaGrpRfl.Order g312, z 18);
      expectIntInf ("|B2| = 8", MagmaGrpRfl.Order rB2, z 8);
      expectIntInf ("|ComplexReflectionGroup(G4)| = 24", MagmaGrpRfl.Order rCustom, z 24);
      Expect.that ("G4 complex cryst irred well-gen",
        not (MagmaGrpRfl.IsRealReflectionGroup g4) andalso
        MagmaGrpRfl.IsCrystallographic g4 andalso
        MagmaGrpRfl.IsIrreducible g4 andalso
        MagmaGrpRfl.IsWellGenerated g4);
      Expect.that ("G23 real", MagmaGrpRfl.IsRealReflectionGroup g23);
      Expect.that ("BasicDegrees G4 = [4, 6]", MagmaGrpRfl.BasicDegrees g4 = [4, 6]);
      Expect.that ("BasicCodegrees G4 = [0, 2]", MagmaGrpRfl.BasicCodegrees g4 = [0, 2]);
      expectInt ("Generators G4 len = 2", List.length (MagmaGrpRfl.Generators g4), 2);
      Expect.that ("Reflections G4 count = 8",
        case refsG4 of E.Decided rs => List.length rs = 8 | E.Undetermined _ => false);
      expectIntInf ("ReflectionSubgroup G4 [1] order = 3", MagmaGrpRfl.Order subG4, z 3);
      expectInt ("SteinbergPoincarePolynomial G4 deg = 2", IntPoly.degree poincG4, 2)
    end

  (* ---- 6. MagmaAlgLie (H110) ---- *)

  fun testMagmaAlgLie () =
    let
      val _ = MagmaAlgLie.DefaultBudget
      val rdA2 = MagmaRootDtm.RootDatum bdg ("A2", RootDatum.SC)
      val sl2 = MagmaAlgLie.SpecialLinearLieAlgebra bdg (qCtx, 2)
      val gl2 = MagmaAlgLie.GeneralLinearLieAlgebra bdg (qCtx, 2)
      val so3 = MagmaAlgLie.OrthogonalLieAlgebra bdg (qCtx, 3)
      val sp4 = MagmaAlgLie.SymplecticLieAlgebra bdg (qCtx, 4)
      val ab2 = MagmaAlgLie.AbelianLieAlgebra (qCtx, 2)
      val a2Ch = MagmaAlgLie.LieAlgebraFromRootDatum bdg (qCtx, rdA2)
      val a2Simp = MagmaAlgLie.SimpleLieAlgebra bdg (qCtx, "A2")
      val tblSl2 = LieAlg.structureConstants sl2
      val sl2FromTbl = MagmaAlgLie.LieAlgebra bdg (qCtx, tblSl2)
      val matE = Vector.fromList [qvec [0, 1], qvec [0, 0]]
      val matF = Vector.fromList [qvec [0, 0], qvec [1, 0]]
      val sl2Mat = MagmaAlgLie.MatrixLieAlgebra bdg (qCtx, 2, [matE, matF])
      val witt5 = MagmaAlgLie.CartanTypeLieAlgebra bdg (f5Ctx, LieAlg.WittW, Vector.fromList [1])
      val free2 = MagmaAlgLie.FreeLieAlgebra (qCtx, Vector.fromList ["x", "y"])
      val fpTrunc = MagmaAlgLie.TruncateFPLie bdg (free2, 3)

      val (subGl, _) = MagmaAlgLie.Subalgebra bdg (gl2, [qvec [1, 0, 0, ~1], qvec [0, 1, 0, 0], qvec [0, 0, 1, 0]])
      val centerId = MagmaAlgLie.Ideal bdg (gl2, [qvec [1, 0, 0, 1]])
      val (quotGl, _) = MagmaAlgLie.Quotient (gl2, centerId)

      val rng0 = Random.fromSeed 0w42
      val (cartanA2, _) = MagmaAlgLie.CartanSubalgebra bdg (rng0, a2Ch)
      val (rootsA2, rootBasesA2) = MagmaAlgLie.RootSpaceDecomposition bdg (a2Ch, cartanA2)
      val chevA2 = MagmaAlgLie.ChevalleyBasis bdg (a2Ch, cartanA2)
      val (leviPart, radPart) = MagmaAlgLie.LeviDecomposition bdg gl2
      val orbsA2 = MagmaAlgLie.NilpotentOrbits bdg a2Ch
      val uSl2 = MagmaAlgLie.UniversalEnvelopingAlgebra bdg sl2
      val casSl2 = MagmaAlgLie.CasimirElement bdg uSl2
    in
      Expect.that ("IsLieAlgebra sl2 table", MagmaAlgLie.IsLieAlgebra (qCtx, tblSl2));
      expectInt ("dim sl2 = 3", MagmaAlgLie.Dimension sl2FromTbl, 3);
      expectInt ("dim sl2Mat = 3", MagmaAlgLie.Dimension sl2Mat, 3);
      expectInt ("dim gl2 = 4", MagmaAlgLie.Dimension gl2, 4);
      expectInt ("dim so3 = 3", MagmaAlgLie.Dimension so3, 3);
      expectInt ("dim sp4 = 10", MagmaAlgLie.Dimension sp4, 10);
      expectInt ("dim ab2 = 2", MagmaAlgLie.Dimension ab2, 2);
      expectInt ("dim a2Ch = 8", MagmaAlgLie.Dimension a2Ch, 8);
      expectInt ("dim a2Simp = 8", MagmaAlgLie.Dimension a2Simp, 8);
      expectInt ("dim W(1;1) over F_5 = 5", MagmaAlgLie.Dimension witt5, 5);
      Expect.that ("FreeLieAlgebra trunc deg 3 = [2, 1, 2]",
        case fpTrunc of E.Decided tr => #gradedDims tr = Vector.fromList [2, 1, 2] | E.Undetermined _ => false);
      expectInt ("Bracket output len = 3",
        Vector.length (MagmaAlgLie.Bracket (sl2, qvec [1, 0, 0], qvec [0, 1, 0])), 3);
      expectInt ("Subalgebra gl2 -> sl2 dim = 3", MagmaAlgLie.Dimension subGl, 3);
      expectInt ("Quotient gl2/Z dim = 3", MagmaAlgLie.Dimension quotGl, 3);
      Expect.that ("Series & radicals on gl2 and ab2",
        List.length (MagmaAlgLie.DerivedSeries gl2) = 2 andalso
        List.length (MagmaAlgLie.LowerCentralSeries gl2) = 2 andalso
        List.length (MagmaAlgLie.UpperCentralSeries ab2) >= 2 andalso
        VS.dimension (MagmaAlgLie.SolvableRadical gl2) = 1 andalso
        VS.dimension (MagmaAlgLie.Nilradical gl2) = 1 andalso
        Vector.length (MagmaAlgLie.KillingMatrix sl2) = 3);
      Expect.that ("Classification predicates",
        MagmaAlgLie.IsSemisimple sl2 andalso
        MagmaAlgLie.IsReductive gl2 andalso
        not (MagmaAlgLie.IsSemisimple gl2) andalso
        MagmaAlgLie.IsSolvable ab2 andalso
        MagmaAlgLie.IsNilpotent ab2);
      expectInt ("RootSpaceDecomposition A2 has 6 roots", List.length rootsA2, 6);
      expectInt ("RootSpaceDecomposition A2 bases len 6", List.length rootBasesA2, 6);
      expectInt ("ChevalleyBasis A2 pos roots = 3", Vector.length (#posRootVecs chevA2), 3);
      expectInt ("LeviDecomposition gl2: levi 3 + rad 1",
        MagmaAlgLie.Dimension leviPart + MagmaAlgLie.Dimension radPart, 4);
      expectStr ("SemisimpleType A2", MagmaAlgLie.SemisimpleType bdg a2Ch, "A2");
      Expect.that ("ReductiveType gl2 = (A1, 1)", MagmaAlgLie.ReductiveType bdg gl2 = ("A1", 1));
      expectInt ("NilpotentOrbits A2 count = 3", List.length orbsA2, 3);
      Expect.that ("NilpotentOrbits A2 dims = [0, 4, 6]", List.map #orbitDim orbsA2 = [0, 4, 6]);
      Expect.that ("CasimirElement sl2 is central", Uea.isCentral bdg (uSl2, casSl2))
    end

  (* ---- 7. MagmaAlgLieKM (H111) ---- *)

  fun testMagmaAlgLieKM () =
    let
      val _ = MagmaAlgLieKM.DefaultBudget
      val a1Aff = MagmaAlgLieKM.AffineLieAlgebra bdg "A1"
      val twA2 = MagmaAlgLieKM.TwistedAffineLieAlgebra bdg ("A2", 2)
      val gcmHyp = intMat [[2, ~3], [~3, 2]]
      val hyp = MagmaAlgLieKM.KacMoodyLieAlgebra bdg gcmHyp
      val finA2 = MagmaAlgLieKM.KacMoodyLieAlgebra bdg (MagmaCartan.CartanMatrix "A2")
      val delta = valOf (MagmaAlgLieKM.NullRoot a1Aff)
      val cElt = valOf (MagmaAlgLieKM.CanonicalCentralElement a1Aff)
      val multDelta = MagmaAlgLieKM.RootMultiplicity bdg (a1Aff, delta)
      val posDec = MagmaAlgLieKM.PositiveRootsUpToHeight bdg (a1Aff, 4)
      val eT1 : MagmaAlgLieKM.affine_elt = {
        finitePart = [(1, qvec [1, 0, 0])],
        centralCoeff = Q.zero,
        derivationCoeff = Q.zero
      }
      val fTm1 : MagmaAlgLieKM.affine_elt = {
        finitePart = [(~1, qvec [0, 1, 0])],
        centralCoeff = Q.zero,
        derivationCoeff = Q.zero
      }
      val br = MagmaAlgLieKM.AffineBracket bdg (a1Aff, eT1, fTm1)
      val wkDec = MagmaAlgLieKM.WeylKacCharacter bdg (finA2, zvec [1, 0], 4)
    in
      expectInt ("A1~ rank = 2", MagmaAlgLieKM.Rank a1Aff, 2);
      expectInt ("CartanMatrix A1~ 2x2", IntMat.rows (MagmaAlgLieKM.CartanMatrix a1Aff), 2);
      Expect.that ("Kinds finite/affine/indefinite",
        MagmaAlgLieKM.IsFiniteType finA2 andalso
        MagmaAlgLieKM.IsAffineType a1Aff andalso
        MagmaAlgLieKM.IsAffineType twA2 andalso
        MagmaAlgLieKM.IsIndefiniteType hyp andalso
        MagmaAlgLieKM.IsSymmetrizable a1Aff);
      Expect.that ("NullRoot delta = [1, 1] and c = [1, 1]",
        delta = zvec [1, 1] andalso cElt = zvec [1, 1]);
      Expect.that ("Simple root real, delta imaginary",
        MagmaAlgLieKM.IsRealRoot bdg (a1Aff, zvec [1, 0]) andalso
        MagmaAlgLieKM.IsImaginaryRoot bdg (a1Aff, delta));
      Expect.that ("RootMultiplicity(A1~, delta) = 1",
        case multDelta of E.Decided m => m = z 1 | E.Undetermined _ => false);
      Expect.that ("PositiveRootsUpToHeight A1~ <= 4 non-empty",
        case posDec of E.Decided rs => List.length rs >= 5 | E.Undetermined _ => false);
      Expect.that ("AffineBracket [e t^1, f t^-1] central = 1", #equal qRing (#centralCoeff br, Q.one));
      Expect.that ("WeylKacCharacter A2 [1,0] has 3 weights",
        case wkDec of E.Decided wms => List.length wms = 3 | E.Undetermined _ => false)
    end

  (* ---- 8. MagmaAlgQEA (H112) ---- *)

  fun testMagmaAlgQEA () =
    let
      val _ = MagmaAlgQEA.DefaultBudget
      val rdA2 = MagmaRootDtm.RootDatum bdg ("A2", RootDatum.SC)
      val uq1 = MagmaAlgQEA.QuantizedUEA bdg rdA2
      val uq2 = MagmaAlgQEA.QuantizedUEAWithWord bdg (rdA2, Vector.fromList [1, 2, 1])
      val uqA1 = MagmaAlgQEA.QuantizedUEAFromName bdg "A1"
      val (fGens, kGens, eGens) = MagmaAlgQEA.Generators uqA1
      val f1 = List.hd fGens
      val k1 = List.hd kGens
      val e1 = List.hd eGens
      val ef = MagmaAlgQEA.Mul bdg (uqA1, e1, f1)
      val barF1 = MagmaAlgQEA.BarMap bdg (uqA1, f1)
      val t1K1 = MagmaAlgQEA.BraidGroupAction bdg (uqA1, 1, k1)
      val canDec = MagmaAlgQEA.CanonicalElements bdg (uq1, zvec [1, 1])
      val repDec = MagmaAlgQEA.HighestWeightRepresentation bdg (uqA1, zvec [1])
      val cgDec = MagmaAlgQEA.CrystalGraph bdg (uq1, zvec [1, 0])
    in
      expectInt ("Rank U_q(A2) = 2", MagmaAlgQEA.Rank uq1, 2);
      expectInt ("Rank U_q(A2, w0) = 2", MagmaAlgQEA.Rank uq2, 2);
      expectInt ("RootDatum rank = 2", MagmaRootDtm.Rank (MagmaAlgQEA.RootDatum uq1), 2);
      Expect.that ("Generators A1 lengths (1,1,1)",
        List.length fGens = 1 andalso List.length kGens = 1 andalso List.length eGens = 1);
      Expect.that ("Mul E1 * F1 nonzero", not (QuantumGrp.equal (uqA1, ef, QuantumGrp.zero uqA1)));
      Expect.that ("BarMap(F1) = F1", QuantumGrp.equal (uqA1, barF1, f1));
      Expect.that ("T_1(K_1) = K_1^-1", QuantumGrp.equal (uqA1, t1K1, QuantumGrp.genKInv (uqA1, 1)));
      Expect.that ("CanonicalElements A2 [1,1] count = 2",
        case canDec of E.Decided cs => List.length cs = 2 | E.Undetermined _ => false);
      Expect.that ("CrystalGraph A2 [1,0] has 3 nodes",
        case cgDec of E.Decided cg => Vector.length (#nodes cg) = 3 | E.Undetermined _ => false);
      case repDec of
        E.Undetermined _ => Expect.fail "U_q(A1) V(1) Undetermined"
      | E.Decided r1 =>
          (expectInt ("dim V_q(1) = 2", #dim r1, 2);
           case MagmaAlgQEA.RMatrix bdg (uqA1, r1, r1) of
             E.Undetermined _ => Expect.fail "RMatrix Undetermined"
           | E.Decided rm => expectInt ("RMatrix 4x4", Vector.length rm, 4);
           Expect.that ("CheckYangBaxter on V_q(1)",
             MagmaAlgQEA.CheckYangBaxter bdg (uqA1, r1, r1, r1)))
    end

  (* ---- 9. MagmaGrpLie (H113) ---- *)

  fun testMagmaGrpLie () =
    let
      val _ = MagmaGrpLie.DefaultBudget
      val rdA2 = MagmaRootDtm.RootDatum bdg ("A2", RootDatum.SC)
      val gA2 = MagmaGrpLie.GroupOfLieType bdg (rdA2, qCtx)
      val gA2Name = MagmaGrpLie.GroupOfLieTypeByName bdg ("A2", f5Ctx)
      val gA2Fin = MagmaGrpLie.GroupOfLieTypeFinite bdg (rdA2, f5FF)
      val rd2A2 = MagmaRootDtm.RootDatum bdg ("2A2", RootDatum.SC)
      val frob3 = fn x => FF.pow (f9Field, x, z 3)
      val g2A2 = MagmaGrpLie.TwistedGroupOfLieType bdg (rd2A2, f9Ctx, frob3, 2)
      val x0 = MagmaGrpLie.RootSubgroupElement (gA2, 0, qi 2)
      val h0 = MagmaGrpLie.TorusElement (gA2, qvec [2, 3])
      val n1 = MagmaGrpLie.WeylElement (gA2, Vector.fromList [1])
      val prod = MagmaGrpLie.Mul bdg (gA2, MagmaGrpLie.Mul bdg (gA2, x0, h0), n1)
      val invProd = MagmaGrpLie.Inv bdg (gA2, prod)
      val bf = MagmaGrpLie.Bruhat (gA2, prod)
      val stdRep = MagmaGrpLie.StandardRepresentation bdg gA2
      val adjRep = MagmaGrpLie.AdjointRepresentation bdg gA2
      val hwDec = MagmaGrpLie.HighestWeightRepresentation bdg (gA2, zvec [1, 0])
      val fMap = MagmaGrpLie.FrobeniusMap (gA2, fn x => x)
      val gAuto = MagmaGrpLie.GraphAutomorphism (gA2, Perm.fromCycles (2, [[1, 2]]))
      val _ = MagmaGrpLie.BaseRing gA2
    in
      expectInt ("RootDatum rank = 2", MagmaRootDtm.Rank (MagmaGrpLie.RootDatum gA2), 2);
      expectInt ("ByName rank = 2", MagmaRootDtm.Rank (MagmaGrpLie.RootDatum gA2Name), 2);
      expectIntInf ("|W(A2)| = 6", MagmaGrpCox.Order (MagmaGrpLie.WeylGroup gA2), z 6);
      Expect.that ("prod * invProd = 1",
        GroupOfLieType.equal (gA2, MagmaGrpLie.Mul bdg (gA2, prod, invProd), MagmaGrpLie.Identity gA2));
      Expect.that ("Bruhat w = [1]", #w bf = Vector.fromList [1]);
      expectIntInf ("|SL_3(F_5)| = 372000", MagmaGrpLie.Order (gA2Fin, z 5), z 372000);
      Expect.that ("FactoredOrder non-empty", not (List.null (MagmaGrpLie.FactoredOrder (gA2Fin, z 5))));
      expectIntInf ("|SU_3(3)| = 6048", MagmaGrpLie.Order (g2A2, z 3), z 6048);
      expectInt ("StandardRep deg = 3", GrpRep.degree stdRep, 3);
      expectInt ("AdjointRep deg = 8", GrpRep.degree adjRep, 8);
      Expect.that ("HighestWeightRep deg = 3",
        case hwDec of E.Decided r => GrpRep.degree r = 3 | E.Undetermined _ => false);
      Expect.that ("FrobeniusMap(id) = id",
        GroupOfLieType.equal (gA2, MathMap.apply (#map fMap, MagmaGrpLie.Identity gA2), MagmaGrpLie.Identity gA2));
      Expect.that ("GraphAutomorphism(x_0(2)) = x_1(2)",
        GroupOfLieType.equal (gA2, MathMap.apply (#map gAuto, x0), MagmaGrpLie.RootSubgroupElement (gA2, 1, qi 2)))
    end

  (* ---- 10. MagmaGrpRed (H76) ---- *)

  fun testMagmaGrpRed () =
    let
      val _ = MagmaGrpRed.DefaultBudget
      val rdA2 = MagmaRootDtm.RootDatum bdg ("A2", RootDatum.SC)
      val gRd = MagmaGrpRed.ReductiveGroup bdg (qCtx, rdA2)
      val gl3 = MagmaGrpRed.GeneralLinearGroup (qCtx, 3)
      val sl3 = MagmaGrpRed.SpecialLinearGroup (qCtx, 3)
      val sp4 = MagmaGrpRed.SymplecticGroup (qCtx, 4)
      val hypQ = Vector.fromList [qvec [0, 1], qvec [1, 0]]
      val psO4 = PS.orthogonalRat (RatMat.fromRows (MC.directSum qRing [hypQ, hypQ]))
      val o4 = MagmaGrpRed.OrthogonalGroup (qCtx, psO4)
      val so4 = MagmaGrpRed.SpecialOrthogonalGroup (qCtx, psO4)
      val id3F9 = Vector.fromList [
        Vector.fromList [f9i 1, f9i 0, f9i 0],
        Vector.fromList [f9i 0, f9i 1, f9i 0],
        Vector.fromList [f9i 0, f9i 0, f9i 1]
      ]
      val psU3 = PS.unitaryFinite (f9FF, id3F9)
      val u3 = MagmaGrpRed.UnitaryGroup (f9Ctx, psU3)
      val su3 = MagmaGrpRed.SpecialUnitaryGroup (f9Ctx, psU3)
      val sl1H = MagmaGrpRed.InnerFormFromQuaternion bdg (qCtx, (qi ~1, qi ~1), 1)
      val sfH = MagmaGrpRed.SplittingField bdg sl1H
      val maxT = MagmaGrpRed.MaximalTorus bdg sl3
      val maxSpT = MagmaGrpRed.MaximalSplitTorus bdg sl1H
      val invH = MagmaGrpRed.InnerFormInvariants bdg sl1H
      val lieSl3 = MagmaGrpRed.LieAlgebra bdg sl3
      val gltOpt = MagmaGrpRed.GroupOfLieType bdg sl3
    in
      expectInt ("dim gRd = 8", MagmaGrpRed.Dimension gRd, 8);
      expectInt ("dim GL_3 = 9, rank = 3, ssRank = 2",
        MagmaGrpRed.Dimension gl3 + MagmaGrpRed.Rank gl3 + MagmaGrpRed.SemisimpleRank gl3, 14);
      expectInt ("relRank SL_3 = 2", MagmaGrpRed.RelativeRank sl3, 2);
      expectInt ("dim Sp_4 = 10", MagmaGrpRed.Dimension sp4, 10);
      Expect.that ("O_4 disconnected, |G/G^0| = 2, G^0 connected",
        not (MagmaGrpRed.IsConnected o4) andalso
        AG.order (MagmaGrpRed.ComponentGroup o4) = z 2 andalso
        MagmaGrpRed.IsConnected (MagmaGrpRed.ConnectedComponent o4) andalso
        MagmaGrpRed.IsConnected so4);
      Expect.that ("Reductive/Semisimple/Split/QuasiSplit",
        MagmaGrpRed.IsReductive gl3 andalso
        not (MagmaGrpRed.IsSemisimple gl3) andalso
        MagmaGrpRed.IsSemisimple sl3 andalso
        MagmaGrpRed.IsSplit sl3 andalso
        MagmaGrpRed.IsQuasiSplit su3 andalso
        not (MagmaGrpRed.IsSplit sl1H));
      expectInt ("dim U_3 = 9, dim SU_3 = 8", MagmaGrpRed.Dimension u3 + MagmaGrpRed.Dimension su3, 17);
      expectInt ("RootDatum SL_3 rank = 2", MagmaRootDtm.Rank (MagmaGrpRed.RootDatum bdg sl3), 2);
      expectStr ("CartanName SL_3 = A2", MagmaGrpRed.CartanName bdg sl3, "A2");
      expectInt ("SplittingField SL_1(H) deg = 2", #degree sfH, 2);
      expectInt ("MaximalTorus SL_3 rank = 2", #rank maxT, 2);
      expectInt ("MaximalSplitTorus SL_1(H) rank = 0", #rank maxSpT, 0);
      expectInt ("InnerFormInvariants SL_1(H) brauerOrder = 2", #brauerOrder invH, 2);
      expectInt ("LieAlgebra SL_3 dim = 8", MagmaAlgLie.Dimension lieSl3, 8);
      Expect.that ("GroupOfLieType SL_3 = SOME", Option.isSome gltOpt)
    end

  (* ---- 11. MagmaLieReps (H114) ---- *)

  fun testMagmaLieReps () =
    let
      val _ = MagmaLieReps.DefaultBudget
      val rdA2 = MagmaRootDtm.RootDatum bdg ("A2", RootDatum.SC)
      val sl3 = MagmaAlgLie.LieAlgebraFromRootDatum bdg (qCtx, rdA2)
      val w10 = zvec [1, 0]
      val w01 = zvec [0, 1]
      val w11 = zvec [1, 1]
      val d10 = MagmaLieReps.LieRepresentationDecomposition (rdA2, w10)
      val d01 = MagmaLieReps.Dual d10
      val ds = MagmaLieReps.DirectSum (d10, d01)
      val domDec = MagmaLieReps.DominantWeights bdg (rdA2, w11)
      val multDec = MagmaLieReps.WeightMultiplicity bdg (rdA2, w11, zvec [0, 0])
      val allDec = MagmaLieReps.Weights bdg (rdA2, w10)
      val tensDec = MagmaLieReps.TensorProduct bdg (d10, d01)
      val adamsDec = MagmaLieReps.AdamsOperator bdg (d10, 2)
      val symDec = MagmaLieReps.SymmetricPower bdg (d10, 2)
      val extDec = MagmaLieReps.ExteriorPower bdg (d10, 2)
      val plethDec = MagmaLieReps.Plethysm bdg (d10, [2])
      val regSubs = MagmaLieReps.RegularSubalgebras rdA2
      val maxSubs = MagmaLieReps.MaximalSubalgebras rdA2
      val brDec = MagmaLieReps.Branch bdg (List.hd regSubs, d10)
      val hwModDec = MagmaLieReps.HighestWeightModule bdg (sl3, rdA2, w10)
      val stdModDec = MagmaLieReps.StandardRepresentation bdg (sl3, rdA2)
      val adjMod = MagmaLieReps.AdjointRepresentation (sl3, rdA2)
      val cg1Dec = MagmaLieReps.CrystalGraph bdg (rdA2, w10)
      val cg2Dec = MagmaLieReps.CrystalGraph bdg (rdA2, w01)
    in
      expectIntInf ("dim V(1,1) A2 = 8", MagmaLieReps.RepresentationDimension (rdA2, w11), z 8);
      expectIntInf ("decomp dim (3 + 3*) = 6", MagmaLieReps.DecompositionDimension ds, z 6);
      Expect.that ("Dual V(1,0) = V(0,1)", LieReps.decompEqual (d01, MagmaLieReps.LieRepresentationDecomposition (rdA2, w01)));
      Expect.that ("DominantWeights A2 [1,1] has 2 dom weights",
        case domDec of E.Decided xs => List.length xs = 2 | E.Undetermined _ => false);
      Expect.that ("WeightMultiplicity(A2, [1,1], [0,0]) = 2",
        case multDec of E.Decided m => m = z 2 | E.Undetermined _ => false);
      Expect.that ("Weights A2 [1,0] count = 3",
        case allDec of E.Decided xs => List.length xs = 3 | E.Undetermined _ => false);
      Expect.that ("TensorProduct 3 (x) 3* dim = 9",
        case tensDec of E.Decided d => MagmaLieReps.DecompositionDimension d = z 9 | E.Undetermined _ => false);
      Expect.that ("AdamsOperator psi^2 Decided",
        case adamsDec of E.Decided _ => true | E.Undetermined _ => false);
      Expect.that ("Sym^2(3) dim = 6, Lambda^2(3) dim = 3, Plethysm [2] = Sym^2",
        case (symDec, extDec, plethDec) of
          (E.Decided s, E.Decided e, E.Decided p) =>
            MagmaLieReps.DecompositionDimension s = z 6 andalso
            MagmaLieReps.DecompositionDimension e = z 3 andalso
            LieReps.decompEqual (s, p)
        | _ => false);
      Expect.that ("Regular/Maximal subalgebras non-empty",
        not (List.null regSubs) andalso not (List.null maxSubs));
      Expect.that ("Branch preserves dim = 3",
        case brDec of E.Decided d => MagmaLieReps.DecompositionDimension d = z 3 | E.Undetermined _ => false);
      Expect.that ("HighestWeightModule & StandardRepresentation dim = 3, Adjoint dim = 8",
        (case hwModDec of E.Decided m => #dim m = 3 | E.Undetermined _ => false) andalso
        (case stdModDec of E.Decided m => #dim m = 3 | E.Undetermined _ => false) andalso
        #dim adjMod = 8);
      case (cg1Dec, cg2Dec) of
        (E.Decided cg1, E.Decided cg2) =>
          let
            val f1 = MagmaLieReps.CrystalF (cg1, 1, 0)
            val roundTrip =
              case f1 of
                SOME v1 => MagmaLieReps.CrystalE (cg1, 1, v1) = SOME 0
              | NONE => false
            val tDec = MagmaLieReps.CrystalTensorProduct bdg (cg1, cg2)
          in
            Expect.that ("CrystalF/CrystalE roundtrip on A2 [1,0]", roundTrip);
            Expect.that ("CrystalTensorProduct 3 (x) 3* has 9 vertices",
              case tDec of E.Decided cgT => Vector.length (#vertices cgT) = 9 | E.Undetermined _ => false)
          end
      | _ => Expect.fail "CrystalGraph A2 Undetermined"
    end

  (* ---- 12. MagmaLie (H104) & Cross-Facade Interoperability ---- *)

  fun testMagmaLie () =
    let
      val _ = MagmaLie.DefaultBudget
      val bundle = MagmaLie.LieBundle bdg (qCtx, "B2", RootDatum.SC)
      val c = #cartan bundle
      val rs = MagmaLie.RootSystemOfCartan bdg c
      val rd1 = MagmaLie.RootDatumOfCartan bdg (c, RootDatum.SC)
      val rd2 = MagmaLie.RootDatumOfRootSystem bdg (rs, RootDatum.SC)
      val rs2 = MagmaLie.RootSystemOfRootDatum rd1
      val w1 = MagmaLie.WeylGroupOfRootSystem bdg rs
      val w2 = MagmaLie.WeylGroupOfRootDatum bdg rd2
      val rfl = MagmaLie.ReflectionGroupOfRootSystem bdg rs
      val l1 = MagmaLie.LieAlgebraOfRootDatum bdg (qCtx, rd1)
      val glt = MagmaLie.GroupOfLieTypeOfRootDatum bdg (qCtx, rd1)
      val red = MagmaLie.ReductiveGroupOfRootDatum bdg (qCtx, rd1)
      val rdFromL = valOf (MagmaLie.RootDatumOfLieAlgebra bdg l1)
      val rdFromGlt = MagmaLie.RootDatumOfGroupOfLieType glt
      val rdFromRed = MagmaLie.RootDatumOfReductiveGroup bdg red
      val lFromGlt = MagmaLie.LieAlgebraOfGroupOfLieType bdg glt
      val lFromRed = MagmaLie.LieAlgebraOfReductiveGroup bdg red
      val dualRs = MagmaLie.DualRootSystem rs2
      val dualRd = MagmaLie.DualRootDatum rdFromRed
    in
      expectStr ("Bundle CartanName = B2", MagmaCartan.CartanName c, "B2");
      expectInt ("RootSystemOfCartan numPos = 4", MagmaRootSys.NumPosRoots rs, 4);
      expectInt ("RootDatumOfCartan rank = 2", MagmaRootDtm.Rank rd1, 2);
      expectInt ("RootDatumOfRootSystem rank = 2", MagmaRootDtm.Rank rd2, 2);
      expectIntInf ("WeylGroupOfRootSystem order = 8", MagmaGrpCox.Order w1, z 8);
      expectIntInf ("WeylGroupOfRootDatum order = 8", MagmaGrpCox.Order w2, z 8);
      expectIntInf ("ReflectionGroupOfRootSystem order = 8", MagmaGrpRfl.Order rfl, z 8);
      expectInt ("LieAlgebraOfRootDatum dim = 10", MagmaAlgLie.Dimension l1, 10);
      expectInt ("LieAlgebraOfGroupOfLieType dim = 10", MagmaAlgLie.Dimension lFromGlt, 10);
      expectInt ("LieAlgebraOfReductiveGroup dim = 10", MagmaAlgLie.Dimension lFromRed, 10);
      expectInt ("RootDatumOfLieAlgebra rank = 2", MagmaRootDtm.Rank rdFromL, 2);
      expectInt ("RootDatumOfGroupOfLieType rank = 2", MagmaRootDtm.Rank rdFromGlt, 2);
      expectInt ("DualRootSystem numPos = 4", MagmaRootSys.NumPosRoots dualRs, 4);
      Expect.that ("DualRootDatum of SC is Adjoint", MagmaRootDtm.IsAdjoint dualRd)
    end

  val tests =
    Test.describe "compat/magma/lie"
      [Test.it "magma-cartan-H105" testMagmaCartan,
       Test.it "magma-root-sys-H106" testMagmaRootSys,
       Test.it "magma-root-dtm-H107" testMagmaRootDtm,
       Test.it "magma-grp-cox-H108" testMagmaGrpCox,
       Test.it "magma-grp-rfl-H109" testMagmaGrpRfl,
       Test.it "magma-alg-lie-H110" testMagmaAlgLie,
       Test.it "magma-alg-lie-km-H111" testMagmaAlgLieKM,
       Test.it "magma-alg-qea-H112" testMagmaAlgQEA,
       Test.it "magma-grp-lie-H113" testMagmaGrpLie,
       Test.it "magma-grp-red-H76" testMagmaGrpRed,
       Test.it "magma-lie-reps-H114" testMagmaLieReps,
       Test.it "magma-lie-H104" testMagmaLie]
end

structure LieCompatTestMain =
  Main (struct val name = "compat/magma/lie" val tests = LieCompatTest.tests end)
val () = LieCompatTestMain.main ()
