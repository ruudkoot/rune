(* libraries: test/unit collections random rational math/algebra math/data math/nt math/poly math/padic math/linalg math/realinf sparse/exact math/group math/nf math/funfield compat/magma/fields *)
(* End-to-end acceptance suite exercising ALL 20 typed Magma V2.30 compatibility
   facades in `lib/compat/magma/fields`:
    1. MagmaFldNum     (H36)
    2. MagmaFldQuad    (H37)
    3. MagmaFldCyc     (H38)
    4. MagmaRngOrd     (H39)
    5. MagmaRngOrdGal  (H40)
    6. MagmaFldAb      (H41)
    7. MagmaAlgEtQ     (H42)
    8. MagmaGrpDrch    (H43)
    9. MagmaFldAC      (H44)
   10. MagmaFldFunRat  (H45)
   11. MagmaFldFunG    (H46)
   12. MagmaFldFunAb   (H47)
   13. MagmaArtRep     (H48)
   14. MagmaRngLoc     (H49)
   15. MagmaRngLocA    (H50)
   16. MagmaRngVal     (H54)
   17. MagmaRngGal     (H55)
   18. MagmaRngSlope   (H57)
   19. MagmaGalRep     (H58)
   20. MagmaModDed     (H61)

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure FieldsCompatTest =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure FF = FiniteField
  structure PG = PermGroup

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun descPoly (cs : int list) : IntPoly.t =
    IntPoly.fromDescCoeffs (List.map z cs)

  fun expectInt (label : string, actual : int, expected : int) : unit =
    Expect.eq Int.toString (label, expected, fn () => actual)

  fun expectIntInf (label : string, actual : IntInf.int, expected : IntInf.int) : unit =
    Expect.eq IntInf.toString (label, expected, fn () => actual)

  (* ---- 1-3. MagmaFldNum (H36), MagmaFldQuad (H37), MagmaFldCyc (H38) ---- *)

  fun testNumQuadCyc () =
    let
      (* H36: MagmaFldNum *)
      val k3 = MagmaFldNum.NumberField (descPoly [1, 0, 0, ~2])
      val () = expectInt ("FldNum.Degree", MagmaFldNum.Degree k3, 3)
      val () = Expect.that ("FldNum.Signature = (1, 1)", MagmaFldNum.Signature k3 = (1, 1))
      val () = expectIntInf ("FldNum.Discriminant = -108", MagmaFldNum.Discriminant k3, z ~108)
      val g3 = MagmaFldNum.Generator k3
      val () = Expect.that ("FldNum.Norm(theta) = 2", MagmaFldNum.Norm (k3, g3) = R.fromInt 2)
      val () = Expect.that ("FldNum.Trace(theta) = 0", MagmaFldNum.Trace (k3, g3) = R.zero)
      val k2 = MagmaFldNum.NumberField (descPoly [1, 0, ~2])
      val k4 = MagmaFldNum.NumberField (descPoly [1, 0, 0, 0, ~2])
      val (isSub, embOpt) = MagmaFldNum.IsSubfield (k2, k4)
      val () = Expect.that ("FldNum.IsSubfield Q(sqrt 2) <= Q(2^(1/4))", isSub andalso Option.isSome embOpt)
      val (isIso, _) = MagmaFldNum.IsIsomorphic (k2, MagmaFldNum.NumberField (descPoly [1, ~2, ~1]))
      val () = Expect.that ("FldNum.IsIsomorphic", isIso)
      val () = expectInt ("FldNum.Automorphisms Q(sqrt 2) = 2", List.length (MagmaFldNum.Automorphisms k2), 2)
      val comps = MagmaFldNum.Compositum (k2, MagmaFldNum.NumberField (descPoly [1, 0, 1]))
      val () = expectInt ("FldNum.Compositum deg 4", MagmaFldNum.Degree (#field (List.hd comps)), 4)
      val sp = MagmaFldNum.SplittingField (descPoly [1, 0, 0, ~2])
      val () = expectInt ("FldNum.SplittingField deg 6", IntPoly.degree sp, 6)
      val (w2, _) = MagmaFldNum.RootsOfUnity k2
      val () = expectInt ("FldNum.RootsOfUnity Q(sqrt 2) = 2", w2, 2)

      (* H37: MagmaFldQuad *)
      val () = expectIntInf ("FldQuad.FundamentalDiscriminant(5) = 5",
                 MagmaFldQuad.FundamentalDiscriminant (R.fromInt 5), z 5)
      val q5 = MagmaFldQuad.QuadraticField (z 5)
      val () = expectIntInf ("FldQuad.Discriminant(Q(sqrt 5)) = 5", MagmaFldNum.Discriminant q5, z 5)
      val fu5 = MagmaFldQuad.FundamentalUnit (z 5)
      val () = expectInt ("FldQuad.UnitNorm(5) = -1", #norm fu5, ~1)
      val cf5 = MagmaFldQuad.ContinuedFraction (z 5)
      val () = expectInt ("FldQuad.ContinuedFraction(5) period 1", #periodLength cf5, 1)
      val () = expectIntInf ("FldQuad.ClassNumber(-23) = 3", MagmaFldQuad.ClassNumber 64 (z ~23), z 3)
      val hcf = MagmaFldQuad.HilbertClassField (z ~23)
      val () = expectInt ("FldQuad.HilbertClassField(-23) deg 3", IntPoly.degree hcf, 3)
      val neq = MagmaFldQuad.NormEquation (z 5, z ~1)
      val () = Expect.that ("FldQuad.NormEquation(5, -1) solvable", not (List.null (#solutions neq)))

      (* H38: MagmaFldCyc *)
      val cf12 = MagmaFldCyc.CyclotomicField 12
      val () = expectInt ("FldCyc.CyclotomicOrder = 12", MagmaFldCyc.CyclotomicOrder cf12, 12)
      val () = expectInt ("FldCyc.Conductor = 12", MagmaFldCyc.Conductor cf12, 12)
      val () = expectInt ("FldCyc.Degree = 4", MagmaFldCyc.Degree cf12, 4)
      val z12 = MagmaFldCyc.RootOfUnity cf12
      val realElt = MagmaFldCyc.Add (cf12, z12, MagmaFldCyc.ComplexConjugate (cf12, z12))
      val () = Expect.that ("FldCyc.IsReal(zeta + conj zeta)", MagmaFldCyc.IsReal (cf12, realElt))
      val () = expectInt ("FldCyc.Automorphisms count = 4", List.length (MagmaFldCyc.Automorphisms cf12), 4)
      val z4 = MagmaFldCyc.RootOfUnityPower (cf12, 3)
      val () = expectInt ("FldCyc.ElementConductor(zeta_12^3) = 4", MagmaFldCyc.ElementConductor (cf12, z4), 4)
      val rs12 = MagmaFldCyc.RealSubfield cf12
      val () = expectInt ("FldCyc.RealSubfield deg = 2", IntPoly.degree (#poly rs12), 2)
    in
      ()
    end

  (* ---- 4-5. MagmaRngOrd (H39) and MagmaRngOrdGal (H40) ---- *)

  fun testOrdAndGal () =
    let
      (* H39: MagmaRngOrd *)
      val dedPoly = descPoly [1, ~1, ~2, ~8]
      val maxO = MagmaRngOrd.MaximalOrder dedPoly
      val () = Expect.that ("RngOrd.MaximalOrder certified", #certified maxO)
      val () = expectIntInf ("RngOrd.MaximalOrder disc = -503", #disc maxO, z ~503)
      val () = expectIntInf ("RngOrd.MaximalOrder index = 2", #index maxO, z 2)
      val dec2 = MagmaRngOrd.Decomposition (dedPoly, z 2)
      val () = expectInt ("RngOrd.Decomposition at 2 has 3 primes", List.length dec2, 3)

      val bnf23 = MagmaRngOrd.ClassGroupInit (descPoly [1, 0, 23])
      val () = expectIntInf ("RngOrd.ClassNumber(-23) = 3", MagmaRngOrd.ClassNumber bnf23, z 3)
      val k23 = Bnf.nf bnf23
      val ordC2 = MagmaRngOrd.OrderFromConductor (k23, z 2)
      val () = expectIntInf ("RngOrd.Index(Z + 2*O_K) = 2", MagmaRngOrd.Index ordC2, z 2)
      val pic = MagmaRngOrd.PicardGroup (bnf23, ordC2)
      val () = expectIntInf ("RngOrd.PicardGroup order = 3", AbelianGroup.order (#group pic), z 3)
      val th = MagmaRngOrd.Thue (descPoly [1, 0, ~3, ~1])
      val sols = MagmaRngOrd.Solutions (th, z 1)
      val () = Expect.that ("RngOrd.Thue solutions non-empty", List.length sols >= 3)

      (* H40: MagmaRngOrdGal *)
      val bdg = MagmaRngOrdGal.DefaultBudget
      val (g4, _, d4) = MagmaRngOrdGal.GaloisGroup bdg (descPoly [1, 0, 0, 0, ~2])
      val () = expectIntInf ("RngOrdGal.GaloisGroup(x^4-2) order = 8", PG.order g4, z 8)
      val () = Expect.that ("RngOrdGal.TransitiveIdentification = 4T3",
        MagmaRngOrdGal.TransitiveIdentification d4 = SOME (4, 3))
      val () = expectInt ("RngOrdGal.GaloisSubfields(x^4-2) count = 3",
        List.length (MagmaRngOrdGal.GaloisSubfields bdg d4), 3)
      val (g7, _, d7) = MagmaRngOrdGal.GaloisGroup bdg (descPoly [1, 0, 0, 0, 0, 0, ~7, 3])
      val () = expectIntInf ("RngOrdGal.GaloisGroup(PSL(2,7)) order = 168", PG.order g7, z 168)
      val () = Expect.that ("RngOrdGal.IsPrimitive(PSL(2,7))", MagmaRngOrdGal.IsPrimitive d7)
      val (g12, _, _) = MagmaRngOrdGal.GaloisGroup bdg (descPoly [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, ~1, ~1])
      val () = expectIntInf ("RngOrdGal.GaloisGroup(S12) order = 12!", PG.order g12, IntInf.fromInt 479001600)
      val kSqN3 = MagmaFldNum.NumberField (descPoly [1, 0, 3])
      val nfGal = MagmaRngOrdGal.GaloisGroupNf bdg (kSqN3,
        Vector.fromList (List.map (fn c => Nf.algToBasis (kSqN3, RatPoly.const (R.fromInt c))) [~2, 0, 0, 1]))
      val () = expectIntInf ("RngOrdGal.GaloisGroupNf(y^3-2 / Q(sqrt(-3))) = 3", #order nfGal, z 3)
    in
      ()
    end

  (* ---- 6-8. MagmaFldAb (H41), MagmaAlgEtQ (H42), MagmaGrpDrch (H43) ---- *)

  fun testCftEtaleDrch () =
    let
      (* H41: MagmaFldAb *)
      val bnfQ = MagmaRngOrd.ClassGroupInit (descPoly [1, 0, 1])
      val kQ = Bnf.nf bnfQ
      val mod3 = (Ideal.fromInt (kQ, z 3), Vector.fromList [])
      val rcg = MagmaFldAb.RayClassGroup (bnfQ, mod3)
      val () = expectIntInf ("FldAb.RayClassNumber(Q(i), 3) = 2",
                 AbelianGroup.order (MagmaFldAb.RayClassGroupAbelian rcg), z 2)
      val abExt = MagmaFldAb.AbelianExtension (rcg, NONE)
      val () = expectIntInf ("FldAb.Degree = 2", MagmaFldAb.Degree abExt, z 2)

      (* H42: MagmaAlgEtQ *)
      val alg = MagmaAlgEtQ.EtaleAlgebra (descPoly [1, 0, ~1])
      val () = expectInt ("AlgEtQ.Dimension(Q[x]/(x^2-1)) = 2", MagmaAlgEtQ.Dimension alg, 2)
      val () = expectInt ("AlgEtQ.Components count = 2", List.length (MagmaAlgEtQ.Components alg), 2)
      val () = expectInt ("AlgEtQ.OrthogonalIdempotents count = 2",
                 List.length (MagmaAlgEtQ.OrthogonalIdempotents alg), 2)
      val eqOrd = MagmaAlgEtQ.EquationOrder alg
      val () = expectIntInf ("AlgEtQ.Index(Z[x]/(x^2-1)) = 2", MagmaAlgEtQ.Index eqOrd, z 2)
      val () = Expect.that ("AlgEtQ.IsGorenstein", MagmaAlgEtQ.IsGorenstein eqOrd)
      val () = Expect.that ("AlgEtQ.IsBass", MagmaAlgEtQ.IsBass eqOrd)
      val () = expectInt ("AlgEtQ.OverOrders count = 2", List.length (MagmaAlgEtQ.OverOrders eqOrd), 2)
      val icm = MagmaAlgEtQ.ICM eqOrd
      val () = expectInt ("AlgEtQ.ICM size = 2", #size icm, 2)

      (* H43: MagmaGrpDrch *)
      val dg5 = MagmaGrpDrch.DirichletGroup (z 5)
      val () = expectIntInf ("GrpDrch.Modulus = 5", MagmaGrpDrch.Modulus dg5, z 5)
      val () = expectInt ("GrpDrch.Elements count = 4", List.length (MagmaGrpDrch.Elements dg5), 4)
      val chi2 = MagmaGrpDrch.ConreyCharacter (dg5, z 2)
      val () = expectIntInf ("GrpDrch.Conductor(chi_2 mod 5) = 5", MagmaGrpDrch.Conductor (dg5, chi2), z 5)
      val () = expectIntInf ("GrpDrch.Order(chi_2 mod 5) = 4", MagmaGrpDrch.Order (dg5, chi2), z 4)
      val () = Expect.that ("GrpDrch.IsPrimitive", MagmaGrpDrch.IsPrimitive (dg5, chi2))
      val () = Expect.that ("GrpDrch.IsOdd", MagmaGrpDrch.IsOdd (dg5, chi2))
      val chi4 = MagmaGrpDrch.ConreyCharacter (dg5, z 4)
      val () = Expect.that ("GrpDrch.KroneckerCharacter = SOME 5",
        MagmaGrpDrch.KroneckerCharacter (dg5, chi4) = SOME (z 5))
      val hg = MagmaGrpDrch.HeckeCharacterGroup (bnfQ, mod3)
      val () = expectInt ("GrpDrch.HeckeElements count = 2", List.length (MagmaGrpDrch.HeckeElements hg), 2)
    in
      ()
    end

  (* ---- 9-10. MagmaArtRep (H48) and MagmaModDed (H61) ---- *)

  fun testArtinAndModDed () =
    let
      (* H48: MagmaArtRep *)
      val bdg = MagmaRngOrdGal.DefaultBudget
      val (ctx, reps) = MagmaArtRep.ArtinRepresentations bdg 128 (descPoly [1, 0, 0, ~2])
      val () = expectInt ("ArtRep.ArtinRepresentations(x^3-2) count = 3", List.length reps, 3)
      val rho2 = Option.valOf (List.find (fn r => MagmaArtRep.Degree r = 2) reps)
      val () = expectIntInf ("ArtRep.Conductor(rho2) = 108", MagmaArtRep.Conductor rho2, z 108)
      val () = expectInt ("ArtRep.Indicator(rho2) = 1", MagmaArtRep.Indicator rho2, 1)
      val () = Expect.that ("ArtRep.GammaFactors = (1, 1)", MagmaArtRep.GammaFactors rho2 = {dimPlus = 1, dimMinus = 1})
      val () = Expect.that ("ArtRep.EulerFactorRational(rho2, 7) = 1 + T + T^2",
        MagmaArtRep.EulerFactorRational (rho2, z 7) =
        SOME (RatPoly.fromCoeffs (Vector.fromList [R.one, R.one, R.one])))
      val qRep = MagmaArtRep.QuadraticRepresentation bdg 128 (z ~3)
      val () = expectIntInf ("ArtRep.QuadraticRepresentation(-3) cond = 3", MagmaArtRep.Conductor qRep, z 3)
      val _ = MagmaArtRep.TrivialRepresentation ctx

      (* H61: MagmaModDed *)
      val bnf5 = MagmaRngOrd.ClassGroupInit (descPoly [1, 0, 5])
      val dom = MagmaModDed.BnfDomain bnf5
      val k5 = Bnf.nf bnf5
      val m2 = MagmaModDed.FreeModule (dom, 2)
      val () = expectInt ("ModDed.Rank(O_K^2) = 2", MagmaModDed.Rank m2, 2)
      val () = Expect.that ("ModDed.IsFree(O_K^2)", MagmaModDed.IsFree m2)
      val p2 = List.hd (Ideal.primeDec (k5, z 2, NONE))
      val idlP2 = Ideal.fromPrime (k5, p2)
      val pm = {
        rows = Vector.fromList [
          Vector.fromList [Nf.one k5, Nf.zero k5],
          Vector.fromList [Nf.zero k5, Nf.one k5]
        ],
        ideals = Vector.fromList [idlP2, Ideal.fromInt (k5, z 1)]
      }
      val mSub = MagmaModDed.Module (dom, pm)
      val () = expectInt ("ModDed.Rank(P2 (+) O_K) = 2", MagmaModDed.Rank mSub, 2)
      val () = Expect.that ("ModDed.IsFree(P2 (+) O_K) = false (P2 non-principal!)", not (MagmaModDed.IsFree mSub))
      val (quotM, _) = MagmaModDed.Quotient (m2, mSub)
      val () = expectInt ("ModDed.Rank(O_K^2 / (P2 (+) O_K)) = 0", MagmaModDed.Rank quotM, 0)
      val () = expectInt ("ModDed.InvariantFactors count = 1", List.length (MagmaModDed.InvariantFactors quotM), 1)
    in
      ()
    end

  (* ---- 11-13. MagmaFldFunRat (H45), MagmaFldFunG (H46), MagmaFldFunAb (H47) ---- *)

  fun testFunctionFields () =
    let
      (* H45: MagmaFldFunRat *)
      val qt = MagmaFldFunRat.FunctionFieldRat "t"
      val t = MagmaFldFunRat.Generator qt
      val t2m1 = MagmaFldFunRat.Sub (qt, MagmaFldFunRat.Mul (qt, t, t), MagmaFldFunRat.FromPoly (qt, Vector.fromList [R.one]))
      val invT2m1 = MagmaFldFunRat.ExactQuotient (qt, MagmaFldFunRat.FromPoly (qt, Vector.fromList [R.one]), t2m1)
      val pf = MagmaFldFunRat.PartialFractionDecomposition (qt, invT2m1)
      val () = expectInt ("FldFunRat.PartialFractionDecomposition terms = 2", List.length (#terms pf), 2)
      val () = expectInt ("FldFunRat.ValuationAtInfinity(1/(t^2-1)) = 2",
                 MagmaFldFunRat.ValuationAtInfinity (qt, invT2m1), 2)
      val aut = MagmaFldFunRat.Automorphism (qt, {a = R.zero, b = R.one, c = R.one, d = R.zero})
      val aut2 = MagmaFldFunRat.ComposeAutomorphism (qt, aut, aut)
      val img = MagmaFldFunRat.ApplyAutomorphism (qt, aut2, t)
      val () = Expect.that ("FldFunRat.PGL2 involution squared = id",
        RatFunField.uniEqual (qt, img, t))
      val mqt = MagmaFldFunRat.MultivariateFunctionFieldRat (Vector.fromList ["x", "y"])
      val mx = MagmaFldFunRat.MultiGenerator (mqt, 0)
      val my = MagmaFldFunRat.MultiGenerator (mqt, 1)
      val () = Expect.that ("FldFunRat.MultiDiv(x*y, y) = x",
        RatFunField.multiEqual (mqt, MagmaFldFunRat.MultiDiv (mqt, MagmaFldFunRat.MultiMul (mqt, mx, my), my), mx))

      (* H46: MagmaFldFunG: elliptic function field y^2 = x^3 + x + 1 over F_5(x), genus 1 *)
      val ff5 = FF.init (z 5, 1)
      val ff5Ctx = FF.finiteFieldCtx ff5
      val f5 = #field ff5Ctx
      val bdg = MagmaFldFunG.DefaultBudget
      fun c5 k = FF.ofInt (ff5, z k)
      val rhs = RatFunc.make f5 (Vector.fromList [c5 1, c5 1, c5 0, c5 1], Vector.fromList [c5 1])
      val defEll = Vector.fromList [RatFunc.neg f5 rhs, RatFunc.make f5 (Vector.fromList [], Vector.fromList [c5 1]),
                                    RatFunc.make f5 (Vector.fromList [c5 1], Vector.fromList [c5 1])]
      val fEll = MagmaFldFunG.FunctionFieldFiniteField (bdg, ff5Ctx, defEll, {xName = "x", yName = "y"})
      val () = expectInt ("FldFunG.Degree = 2", MagmaFldFunG.Degree fEll, 2)
      val () = expectInt ("FldFunG.Genus = 1", MagmaFldFunG.Genus fEll, 1)
      val () = Expect.that ("FldFunG.IsGlobal", MagmaFldFunG.IsGlobal fEll)
      val infPs = MagmaFldFunG.InfinitePlaces fEll
      val () = expectInt ("FldFunG.InfinitePlaces count = 1", List.length infPs, 1)
      val pInf = List.hd infPs
      val d3 = MagmaFldFunG.DivisorFromList (fEll, [(pInf, 3)])
      val () = expectInt ("FldFunG.Dimension L(3*P_oo) = 3", MagmaFldFunG.Dimension d3, 3)
      val lp = MagmaFldFunG.LPolynomial fEll
      val () = expectInt ("FldFunG.LPolynomial deg = 2", IntPoly.degree lp, 2)
      val () = expectIntInf ("FldFunG.ClassNumber = 9", MagmaFldFunG.ClassNumber fEll, z 9)

      (* H47: MagmaFldFunAb: WittRing W_2(F_3), CarlitzModule over F_3(T), Artin-Schreier *)
      val ff3 = FF.init (z 3, 1)
      val ff3Ctx = FF.finiteFieldCtx ff3
      val r3 = #ring (#field ff3Ctx)
      val w2 = MagmaFldFunAb.WittRing (bdg, r3, z 3, 2)
      val t1 = MagmaFldFunAb.WittTeichmullerLift (w2, FF.one ff3)
      val sum2 = MagmaFldFunAb.WittAdd (w2, t1, t1)
      val sum3 = MagmaFldFunAb.WittAdd (w2, sum2, t1)
      val v1 = MagmaFldFunAb.WittVerschiebung (w2, t1)
      val () = Expect.that ("FldFunAb.Witt: 3*[1] = V([1]) in W_2(F_3)",
        WittRing.equal (w2, sum3, v1))
      val carlitz = MagmaFldFunAb.CarlitzModule (ff3Ctx, "T")
      val () = expectInt ("FldFunAb.DrinfeldRank(Carlitz) = 1", MagmaFldFunAb.DrinfeldRank carlitz, 1)
      val tPoly = Vector.fromList [FF.zero ff3, FF.one ff3]
      val tor = MagmaFldFunAb.TorsionPolynomial (bdg, carlitz, tPoly)
      val () = expectInt ("FldFunAb.TorsionPolynomial(T) deg = 3", PolyCtx.degree tor, 3)
    in
      ()
    end

  (* ---- 14-17. MagmaRngLoc (H49), MagmaRngLocA (H50), MagmaRngSlope (H57), MagmaGalRep (H58) ---- *)

  fun testLocalFieldsAndReps () =
    let
      (* H49: MagmaRngLoc *)
      val qp5 = MagmaRngLoc.pAdicField (z 5, 16)
      val () = expectIntInf ("RngLoc.Prime = 5", MagmaRngLoc.Prime qp5, z 5)
      val q25 = MagmaRngLoc.UnramifiedExtension (z 5, 2, PadicExt.FixedPrec 16)
      val () = expectInt ("RngLoc.InertiaDegree = 2", MagmaRngLoc.InertiaDegree q25, 2)
      val ram5 = MagmaRngLoc.TotallyRamifiedExtension (qp5, descPoly [1, 0, ~5])
      val () = expectInt ("RngLoc.RamificationIndex = 2", MagmaRngLoc.RamificationIndex ram5, 2)
      val pi5 = MagmaRngLoc.UniformizingElement ram5
      val () = expectInt ("RngLoc.Valuation(pi) = 1", MagmaRngLoc.Valuation pi5, 1)
      val () = expectInt ("RngLoc.HilbertSymbol(5, 2, 5) = -1",
        MagmaRngLoc.HilbertSymbol (qp5, MagmaRngLoc.FromInt (qp5, z 2), MagmaRngLoc.FromInt (qp5, z 5)), ~1)

      (* H50: MagmaRngLocA *)
      val lf = MagmaRngLocA.LocalField (z 3, descPoly [1, 0, 0, ~3], PadicExt.FixedPrec 24)
      val () = expectInt ("RngLocA.Degree = 3", MagmaRngLocA.Degree lf, 3)
      val () = expectInt ("RngLocA.RamificationDegree = 3", MagmaRngLocA.RamificationDegree lf, 3)
      val rf = MagmaRngLocA.RamificationFiltration lf
      val () = expectInt ("RngLocA.RamificationFiltration ramIndex = 3", #ramIndex rf, 3)
      val comps = MagmaRngLocA.Completion (descPoly [1, 0, 1], z 5, PadicExt.FixedPrec 16)
      val () = expectInt ("RngLocA.Completion(x^2+1 at 5) has 2 factors", List.length comps, 2)

      (* H57: MagmaRngSlope *)
      val sr = MagmaRngSlope.SlopeRing (z 5, R.zero, 12)
      val fS = MagmaRngSlope.FromIntPoly (sr, descPoly [5, 1, ~1], 12)
      val wp = MagmaRngSlope.WeierstrassPreparation (sr, fS)
      val () = expectInt ("RngSlope.WeierstrassPreparation degree = 1", #degree wp, 1)
      val rtsS = MagmaRngSlope.Roots (sr, fS)
      val () = expectInt ("RngSlope.Roots count = 1", List.length rtsS, 1)

      (* H58: MagmaGalRep *)
      val sp2 = MagmaGalRep.SP (z 5, 2)
      val () = expectInt ("GalRep.Degree(Sp(2)) = 2", MagmaGalRep.Degree sp2, 2)
      val () = expectInt ("GalRep.ConductorExponent(Sp(2)) = 1", MagmaGalRep.ConductorExponent sp2, 1)
      val () = expectInt ("GalRep.SwanConductor(Sp(2)) = 0", MagmaGalRep.SwanConductor sp2, 0)
      val () = Expect.that ("GalRep.IsTamelyRamified(Sp(2))", MagmaGalRep.IsTamelyRamified sp2)
      val efSp = Option.valOf (MagmaGalRep.EulerFactorRational sp2)
      val () = expectInt ("GalRep.EulerFactor(Sp(2)) deg = 1", RatPoly.degree efSp, 1)
    in
      ()
    end

  (* ---- 18-20. MagmaFldAC (H44), MagmaRngVal (H54), MagmaRngGal (H55) ---- *)

  fun testAlgClosureValGaloisRings () =
    let
      (* H44: MagmaFldAC *)
      val ac0 = MagmaFldAC.AlgebraicClosure (MathBudget.default, RingCtx.ratFieldCtx)
      val pX2m2 = Vector.fromList [MagmaFldAC.FromBase (ac0, R.fromInt (~2)),
                                   MagmaFldAC.Zero ac0, MagmaFldAC.One ac0]
      val (ac1, rts) = MagmaFldAC.Roots (ac0, pX2m2)
      val () = expectInt ("FldAC.Roots(x^2-2) count = 2", List.length rts, 2)
      val r1 = #1 (List.hd rts)
      val (ac2, deg1) = MagmaFldAC.AbsoluteDegree (ac1, r1)
      val () = expectInt ("FldAC.AbsoluteDegree(sqrt 2) = 2", deg1, 2)
      val _ = MagmaFldAC.Simplify ac2

      (* H54: MagmaRngVal *)
      val vr5 = MagmaRngVal.ValuationRingRat (z 5)
      val x75 = MagmaRngVal.RatEmbed (vr5, R.make (z 75, z 7))
      val () = Expect.that ("RngVal.RatValuation(75/7 at 5) = SOME 2",
        MagmaRngVal.RatValuation (vr5, x75) = SOME 2)
      val vrInf = MagmaRngVal.ValuationRingFunAtInfinity RingCtx.ratFieldCtx
      val uInf = MagmaRngVal.FunUniformizer vrInf
      val () = Expect.that ("RngVal.FunValuation(1/t at oo) = SOME 1",
        MagmaRngVal.FunValuation (vrInf, uInf) = SOME 1)

      (* H55: MagmaRngGal *)
      val gr = MagmaRngGal.GaloisRing (z 2, 3, 2)
      val () = expectIntInf ("RngGal.Order GR(2^3, 2) = 64", MagmaRngGal.Order gr, z 64)
      val gGr = MagmaRngGal.Generator gr
      val () = Expect.that ("RngGal.IsUnit(gen)", MagmaRngGal.IsUnit (gr, gGr))
      val resG = MagmaRngGal.ReduceToResidue (gr, gGr)
      val teich = MagmaRngGal.TeichmullerLift (gr, resG)
      val t3 = MagmaRngGal.Pow (gr, teich, z 3)
      val () = Expect.that ("RngGal.Teichmuller^3 = 1 in GR(8, 2)", t3 = MagmaRngGal.One gr)
    in
      ()
    end

  val tests =
    Test.describe "compat/magma/fields"
      [Test.it "num-quad-cyc-H36-H38" testNumQuadCyc,
       Test.it "ord-gal-H39-H40" testOrdAndGal,
       Test.it "cft-etale-drch-H41-H43" testCftEtaleDrch,
       Test.it "artin-modded-H48-H61" testArtinAndModDed,
       Test.it "funfields-H45-H47" testFunctionFields,
       Test.it "local-slope-galrep-H49-H50-H57-H58" testLocalFieldsAndReps,
       Test.it "algclosure-valring-galoisring-H44-H54-H55" testAlgClosureValGaloisRings]
end

structure FieldsCompatTestMain =
  Main (struct val name = "compat/magma/fields" val tests = FieldsCompatTest.tests end)
val () = FieldsCompatTestMain.main ()
