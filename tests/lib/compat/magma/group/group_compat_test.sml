(* libraries: test/unit collections random rational math/algebra math/data math/nt math/poly math/linalg sparse/exact math/group compat/magma/group *)
(* End-to-end acceptance suite exercising ALL 22 typed Magma V2.30 compatibility
   facades in `lib/compat/magma/group`:
    1. MagmaGrp         (H64)
    2. MagmaGrpAb       (H77)
    3. MagmaGrpSLP      (H85)
    4. MagmaGrpBB       (H71)
    5. MagmaGrpPerm     (H65)
    6. MagmaGrpMat      (H66)
    7. MagmaGrpMatFF    (H67)
    8. MagmaGrpMatInf   (H68)
    9. MagmaGrpMatQZ    (H69)
   10. MagmaGrpPC       (H70)
   11. MagmaGrpGPC      (H81)
   12. MagmaGrpASim     (H72)
   13. MagmaGrpAuto     (H74)
   14. MagmaGrpCoh      (H75)
   15. MagmaGrpData     (H73)
   16. MagmaGrpFree     (H78)
   17. MagmaGrpFP       (H79-H80)
   18. MagmaGrpBrd      (H82)
   19. MagmaGrpRWS      (H83)
   20. MagmaGrpAtc      (H84)
   21. MagmaSgpFP       (H86)
   22. MagmaMonRWS      (H87)

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure GroupCompatTest =
struct
  structure RC = RingCtx
  structure FF = FiniteField
  structure MC = MatCtx

  val bdg = MagmaGrp.DefaultBudget
  fun z (n : int) : IntInf.int = IntInf.fromInt n
  val zeroI = z 0
  val oneI = z 1

  fun expectInt (label : string, actual : int, expected : int) : unit =
    Expect.eq Int.toString (label, expected, fn () => actual)

  fun expectIntInf (label : string, actual : IntInf.int, expected : IntInf.int) : unit =
    Expect.eq IntInf.toString (label, expected, fn () => actual)

  fun mkIntMat (rows : int list list) : IntMat.t =
    IntMat.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map z r)) rows))

  fun mkRatIntMat (rows : int list list) : RatMat.t =
    RatMat.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map Rational.fromInt r)) rows))

  (* ---- 1-4. MagmaGrp, MagmaGrpAb, MagmaGrpSLP, MagmaGrpBB ---- *)
  fun testGenericAbelianSlpBB () =
    let
      (* 1. MagmaGrp *)
      val s3 = MagmaGrpPerm.SymmetricGroup 3
      val s3Ctx = PermGroup.groupCtx s3
      val x = Perm.fromCycles (3, [[1, 2]])
      val y = Perm.fromCycles (3, [[1, 2, 3]])
      val conj = MagmaGrp.Conjugate s3Ctx (x, y)
      val comm = MagmaGrp.Commutator s3Ctx (x, y)
      val ordY = MagmaGrp.ElementOrder bdg s3Ctx y
      val orbRes = MagmaGrp.Orbit bdg (fn (pt, p) => Perm.apply (p, pt), Int.compare) ([x, y], 1)
      val dpCtx = MagmaGrp.DirectProduct (s3Ctx, s3Ctx)
      val c3Ctx = PermGroup.groupCtx (MagmaGrpPerm.CyclicGroup 3)
      val c2Ctx = PermGroup.groupCtx (MagmaGrpPerm.CyclicGroup 2)
      val sdpCtx = MagmaGrp.SemidirectProduct (c3Ctx, c2Ctx, fn (n, h) =>
        if Perm.isIdentity h then n else Perm.inv n)

      (* 2. MagmaGrpAb *)
      val ab12 = MagmaGrpAb.AbelianGroup [z 2, z 6]
      val fab2 = MagmaGrpAb.FreeAbelianGroup 2
      val (syl2, syl2Hom) = MagmaGrpAb.SylowSubgroup (ab12, z 2)
      val subs = MagmaGrpAb.Subgroups {IndexLimit = SOME (z 4), ExactIndex = false} ab12
      val ds = MagmaGrpAb.DirectSum (ab12, fab2)
      val abGens = MagmaGrpAb.Generators ab12
      val c6 = MagmaGrpAb.AbelianGroup [z 6]
      val homToS3 = MagmaGrpAb.Hom (c6, s3Ctx, [Perm.fromCycles (3, [[1, 2]])])
      val (isoOk, isoOpt) = MagmaGrpAb.IsIsomorphic (ab12, MagmaGrpAb.AbelianGroup [z 4, z 3])
      val (isoYes, isoYesOpt) = MagmaGrpAb.IsIsomorphic (ab12, MagmaGrpAb.AbelianGroup [z 2, z 2, z 3])

      (* 3. MagmaGrpSLP *)
      val slpG = MagmaGrpSLP.SLPGroup 2
      val slpGens = MagmaGrpSLP.Generators slpG
      val sg0 = List.nth (slpGens, 0)
      val sg1 = List.nth (slpGens, 1)
      val p1 = MagmaGrpSLP.Mul (MagmaGrpSLP.Pow (sg1, z 2), MagmaGrpSLP.Inv sg0)
      val p2 = MagmaGrpSLP.Compress (MagmaGrpSLP.Mul (p1, MagmaGrpSLP.Id slpG))
      val eval1 = MagmaGrpSLP.Evaluate s3Ctx (p2, Vector.fromList [x, y])
      val evalMany = MagmaGrpSLP.EvaluateMany s3Ctx (Vector.fromList [sg0, sg1, p2], Vector.fromList [x, y])

      (* 4. MagmaGrpBB *)
      val bb = MagmaGrpBB.BlackBoxGroup (s3Ctx, [x, y])
      val rng0 = Random.fromSeed 0w12345
      val (pr1, rng1) = MagmaGrpBB.RandomProcess {Slots = 10, Scramble = 20} (bb, rng0)
      val (rElem, _, rng2) = MagmaGrpBB.Random (pr1, rng1)
      val (prW, rng3) = MagmaGrpBB.RandomProcessWithWords {Slots = 10, Scramble = 20} (bb, rng2)
      val (wElem, wSlp, _, rng4) = MagmaGrpBB.RandomWithWord (prW, rng3)
      val (ncGens, _) = MagmaGrpBB.NormalClosure bdg (bb, [x], 10, rng4)
    in
      (* MagmaGrp assertions *)
      Expect.that ("MagmaGrp.Conjugate order preserved", Perm.order conj = z 2);
      Expect.that ("MagmaGrp.Commutator in A3", Perm.order comm = z 3);
      Expect.that ("MagmaGrp.ElementOrder = SOME 3", ordY = SOME (z 3));
      Expect.that ("MagmaGrp.Orbit size = 3",
        case orbRes of MathError.Decided pts => List.length pts = 3 | _ => false);
      Expect.that ("MagmaGrp.DirectProduct order of (x,y) = 6",
        MagmaGrp.ElementOrder bdg dpCtx (x, y) = SOME (z 6));
      Expect.that ("MagmaGrp.SemidirectProduct C3:|C2 non-abelian",
        not (#equal sdpCtx (
          #mul sdpCtx ((Perm.fromCycles (3, [[1, 2, 3]]), Perm.identity 2),
                       (Perm.identity 3, Perm.fromCycles (2, [[1, 2]]))),
          #mul sdpCtx ((Perm.identity 3, Perm.fromCycles (2, [[1, 2]])),
                       (Perm.fromCycles (3, [[1, 2, 3]]), Perm.identity 2)))));

      (* MagmaGrpAb assertions *)
      Expect.that ("MagmaGrpAb.Invariants = [2, 6]", MagmaGrpAb.Invariants ab12 = [z 2, z 6]);
      Expect.that ("MagmaGrpAb.PrimaryAbelianInvariants = [2, 2, 3]",
        MagmaGrpAb.PrimaryAbelianInvariants ab12 = [z 2, z 2, z 3]);
      expectInt ("MagmaGrpAb.TorsionFreeRank Z^2 = 2", MagmaGrpAb.TorsionFreeRank fab2, 2);
      expectIntInf ("MagmaGrpAb.Order = 12", MagmaGrpAb.Order ab12, z 12);
      Expect.that ("MagmaGrpAb.Exponent = SOME 6", MagmaGrpAb.Exponent ab12 = SOME (z 6));
      expectIntInf ("MagmaGrpAb.TorsionSubgroup order = 12",
        MagmaGrpAb.Order (MagmaGrpAb.TorsionSubgroup ds), z 12);
      expectIntInf ("MagmaGrpAb.SylowSubgroup 2-Sylow order = 4", MagmaGrpAb.Order syl2, z 4);
      Expect.that ("MagmaGrpAb.SylowSubgroup hom maps zero",
        MathMap.applyHom (syl2Hom, AbelianGroup.zero syl2) = AbelianGroup.zero ab12);
      Expect.that ("MagmaGrpAb.Subgroups nonempty", List.length subs >= 4);
      expectInt ("MagmaGrpAb.Generators count = 2", List.length abGens, 2);
      Expect.that ("MagmaGrpAb.Hom C6 -> S3 evals",
        MathMap.applyHom (homToS3, hd (MagmaGrpAb.Generators c6)) = x);
      Expect.that ("MagmaGrpAb.IsIsomorphic C2xC6 != C12", not isoOk andalso not (Option.isSome isoOpt));
      Expect.that ("MagmaGrpAb.IsIsomorphic C2xC6 ~= C2xC2xC3", isoYes andalso Option.isSome isoYesOpt);

      (* MagmaGrpSLP assertions *)
      expectInt ("MagmaGrpSLP.Ngens = 2", MagmaGrpSLP.Ngens slpG, 2);
      Expect.that ("MagmaGrpSLP.Length > 0", MagmaGrpSLP.Length p2 > 0);
      Expect.that ("MagmaGrpSLP.Evaluate matches y^2 * x^-1",
        eval1 = Perm.compose (Perm.compose (y, y), Perm.inv x));
      Expect.that ("MagmaGrpSLP.EvaluateMany matches",
        Vector.sub (evalMany, 2) = eval1);

      (* MagmaGrpBB assertions *)
      expectInt ("MagmaGrpBB.Generators count = 2", List.length (MagmaGrpBB.Generators bb), 2);
      Expect.that ("MagmaGrpBB.IsAbelian S3 = false", not (MagmaGrpBB.IsAbelian bb));
      Expect.that ("MagmaGrpBB.Random in S3", MagmaGrpPerm.IsMember (rElem, s3));
      Expect.that ("MagmaGrpBB.RandomWithWord witness evaluates to elem",
        MagmaGrpSLP.Evaluate s3Ctx (wSlp, Vector.fromList [x, y]) = wElem);
      Expect.that ("MagmaGrpBB.NormalClosure nonempty", not (List.null ncGens))
    end

  (* ---- 5. MagmaGrpPerm (H65) ---- *)
  fun testMagmaGrpPerm () =
    let
      val s4 = MagmaGrpPerm.SymmetricGroup 4
      val a4 = MagmaGrpPerm.AlternatingGroup 4
      val c4 = MagmaGrpPerm.CyclicGroup 4
      val d4 = MagmaGrpPerm.DihedralGroup 4
      val ea = MagmaGrpPerm.ElementaryAbelianGroup (2, 2)
      val p12 = Perm.fromCycles (4, [[1, 2]])
      val p1234 = Perm.fromCycles (4, [[1, 2, 3, 4]])
      val s4FromGens = MagmaGrpPerm.PermutationGroup bdg (4, [p12, p1234])
      val (s4Rs, _) = MagmaGrpPerm.RandomSchreier bdg (4, [p12, p1234], Random.fromSeed 0w77)
      val s4Ver = MagmaGrpPerm.Verify bdg s4Rs
      val (rElt, _) = MagmaGrpPerm.Random (s4, Random.fromSeed 0w99)
      val blocksD4 = MagmaGrpPerm.MinimalPartitions d4
      val (_, orbImg, _) = MagmaGrpPerm.OrbitAction bdg (s4, [1, 2, 3, 4])
      val (_, blkImg, blkKer) = MagmaGrpPerm.BlocksAction bdg (d4, hd blocksD4)
      val (_, cosImg, _) = MagmaGrpPerm.CosetAction bdg (s4, d4)
      val stab1 = MagmaGrpPerm.StabilizerPoint bdg (s4, 1)
      val stab12 = MagmaGrpPerm.StabilizerSet bdg (s4, [1, 2])
      val cent12 = MagmaGrpPerm.CentralizerElt bdg (s4, p12)
      val centA4 = MagmaGrpPerm.CentralizerSub bdg (s4, a4)
      val zD4 = MagmaGrpPerm.Centre bdg d4
      val normD4 = MagmaGrpPerm.Normalizer bdg (s4, d4)
      val meetAD = MagmaGrpPerm.Meet bdg (a4, d4)
      val (conjYes, conjOpt) = MagmaGrpPerm.IsConjugate bdg (s4, p12, Perm.fromCycles (4, [[3, 4]]))
      val syl2 = MagmaGrpPerm.SylowSubgroup bdg (s4, z 2)
      val s4Der = MagmaGrpPerm.DerivedSubgroup bdg s4
      val s4Ds = MagmaGrpPerm.DerivedSeries bdg s4
      val d4Lcs = MagmaGrpPerm.LowerCentralSeries bdg d4
      val d4Ucs = MagmaGrpPerm.UpperCentralSeries bdg d4
      val s4Rad = MagmaGrpPerm.SolvableRadical bdg s4
      val s4Fit = MagmaGrpPerm.FittingSubgroup bdg s4
      val d4Frat = MagmaGrpPerm.FrattiniSubgroup bdg d4
      val s4Soc = MagmaGrpPerm.Socle bdg s4
      val s4Chief = MagmaGrpPerm.ChiefSeries bdg s4
      val s4CF = MagmaGrpPerm.CompositionFactors bdg s4
      val s4CC = MagmaGrpPerm.ConjugacyClasses bdg s4
      val s4Norms = MagmaGrpPerm.NormalSubgroups bdg s4
      val s4Maxs = MagmaGrpPerm.MaximalSubgroups bdg s4
      val s4Subs8 = MagmaGrpPerm.Subgroups bdg {OrderEqual = SOME (z 8), OrderDividing = NONE, IndexLimit = NONE} s4
      val s4Lat = MagmaGrpPerm.SubgroupLattice bdg d4
      val (qS4, _) = MagmaGrpPerm.Quotient bdg (s4, s4Fit)
      val dp = MagmaGrpPerm.DirectProduct bdg [c4, MagmaGrpPerm.CyclicGroup 2]
      val wr = MagmaGrpPerm.WreathProduct bdg (MagmaGrpPerm.CyclicGroup 2, MagmaGrpPerm.CyclicGroup 2)
      val (isoYes, isoOpt) = MagmaGrpPerm.IsIsomorphic bdg (d4, wr)
    in
      expectInt ("MagmaGrpPerm.Degree S4 = 4", MagmaGrpPerm.Degree s4, 4);
      expectIntInf ("MagmaGrpPerm.Order S4 = 24", MagmaGrpPerm.Order s4, z 24);
      expectIntInf ("MagmaGrpPerm.Order fromGens = 24", MagmaGrpPerm.Order s4FromGens, z 24);
      expectIntInf ("MagmaGrpPerm.Order verified = 24", MagmaGrpPerm.Order s4Ver, z 24);
      expectIntInf ("MagmaGrpPerm.Order V4 = 4", MagmaGrpPerm.Order ea, z 4);
      Expect.that ("MagmaGrpPerm.Base/StrongGens/BSGS",
        Bsgs.order (MagmaGrpPerm.BSGS s4) = z 24
        andalso not (List.null (MagmaGrpPerm.Base s4))
        andalso not (List.null (MagmaGrpPerm.StrongGenerators s4))
        andalso not (List.null (MagmaGrpPerm.Generators s4)));
      Expect.that ("MagmaGrpPerm.IsMember random", MagmaGrpPerm.IsMember (rElt, s4));
      expectIntInf ("MagmaGrpPerm.Index [S4:A4] = 2", MagmaGrpPerm.Index (s4, a4), z 2);
      expectInt ("MagmaGrpPerm.Orbit S4 size = 4", List.length (MagmaGrpPerm.Orbit (s4, 1)), 4);
      expectInt ("MagmaGrpPerm.Orbits S4 count = 1", List.length (MagmaGrpPerm.Orbits s4), 1);
      Expect.that ("MagmaGrpPerm.IsTransitive/Transitivity/IsPrimitive S4",
        MagmaGrpPerm.IsTransitive s4 andalso MagmaGrpPerm.Transitivity s4 = 4 andalso MagmaGrpPerm.IsPrimitive s4);
      Expect.that ("MagmaGrpPerm.MinimalPartitions D4 nonempty", not (List.null blocksD4));
      expectIntInf ("MagmaGrpPerm.OrbitAction S4 ord 24", MagmaGrpPerm.Order orbImg, z 24);
      expectIntInf ("MagmaGrpPerm.BlocksAction D4 img*ker = 8",
        IntInf.* (MagmaGrpPerm.Order blkImg, MagmaGrpPerm.Order blkKer), z 8);
      expectIntInf ("MagmaGrpPerm.CosetAction S4/D4 ord 6", MagmaGrpPerm.Order cosImg, z 6);
      expectIntInf ("MagmaGrpPerm.StabilizerPoint = 6", MagmaGrpPerm.Order stab1, z 6);
      expectIntInf ("MagmaGrpPerm.StabilizerSet {1,2} = 4", MagmaGrpPerm.Order stab12, z 4);
      expectIntInf ("MagmaGrpPerm.CentralizerElt (1 2) = 4", MagmaGrpPerm.Order cent12, z 4);
      expectIntInf ("MagmaGrpPerm.CentralizerSub A4 = 1", MagmaGrpPerm.Order centA4, oneI);
      expectIntInf ("MagmaGrpPerm.Centre D4 = 2", MagmaGrpPerm.Order zD4, z 2);
      expectIntInf ("MagmaGrpPerm.Normalizer D4 in S4 = 8", MagmaGrpPerm.Order normD4, z 8);
      expectIntInf ("MagmaGrpPerm.Meet A4 cap D4 = 4", MagmaGrpPerm.Order meetAD, z 4);
      Expect.that ("MagmaGrpPerm.IsConjugate (1 2)~(3 4)", conjYes andalso Option.isSome conjOpt);
      expectIntInf ("MagmaGrpPerm.SylowSubgroup 2-Sylow = 8", MagmaGrpPerm.Order syl2, z 8);
      expectIntInf ("MagmaGrpPerm.DerivedSubgroup S4 = 12", MagmaGrpPerm.Order s4Der, z 12);
      expectInt ("MagmaGrpPerm.DerivedSeries len = 4", List.length s4Ds, 4);
      Expect.that ("MagmaGrpPerm.LCS/UCS D4", List.length d4Lcs >= 2 andalso List.length d4Ucs >= 2);
      expectIntInf ("MagmaGrpPerm.SolvableRadical S4 = 24", MagmaGrpPerm.Order s4Rad, z 24);
      expectIntInf ("MagmaGrpPerm.FittingSubgroup S4 = 4", MagmaGrpPerm.Order s4Fit, z 4);
      expectIntInf ("MagmaGrpPerm.FrattiniSubgroup D4 = 2", MagmaGrpPerm.Order d4Frat, z 2);
      expectIntInf ("MagmaGrpPerm.Socle S4 = 4", MagmaGrpPerm.Order s4Soc, z 4);
      Expect.that ("MagmaGrpPerm.ChiefSeries & CompFactors S4",
        List.length s4Chief >= 3 andalso List.length s4CF = 4);
      expectInt ("MagmaGrpPerm.ConjugacyClasses S4 = 5", List.length s4CC, 5);
      expectInt ("MagmaGrpPerm.NormalSubgroups S4 = 4", List.length s4Norms, 4);
      expectInt ("MagmaGrpPerm.MaximalSubgroups S4 = 3", List.length s4Maxs, 3);
      expectInt ("MagmaGrpPerm.Subgroups ord 8 in S4 = 1", List.length s4Subs8, 1);
      expectInt ("MagmaGrpPerm.SubgroupLattice D4 = 8", Vector.length s4Lat, 8);
      expectIntInf ("MagmaGrpPerm.Quotient S4/V4 = 6", MagmaGrpPerm.Order qS4, z 6);
      expectIntInf ("MagmaGrpPerm.DirectProduct C4xC2 = 8", MagmaGrpPerm.Order dp, z 8);
      expectIntInf ("MagmaGrpPerm.WreathProduct C2 wr C2 = 8", MagmaGrpPerm.Order wr, z 8);
      Expect.that ("MagmaGrpPerm.IsSoluble/IsNilpotent/IsSimple",
        MagmaGrpPerm.IsSoluble bdg s4
        andalso not (MagmaGrpPerm.IsNilpotent bdg s4)
        andalso MagmaGrpPerm.IsNilpotent bdg d4
        andalso MagmaGrpPerm.IsSimple bdg (MagmaGrpPerm.AlternatingGroup 5));
      Expect.that ("MagmaGrpPerm.IsIsomorphic D4 ~= C2 wr C2", isoYes andalso Option.isSome isoOpt)
    end

  (* ---- 6-9. MagmaGrpMat, MagmaGrpMatFF, MagmaGrpMatInf, MagmaGrpMatQZ ---- *)
  fun testMagmaGrpMatAll () =
    let
      val ff2 = FF.finiteFieldCtx (FF.init (z 2, 1))
      val ff3 = FF.finiteFieldCtx (FF.init (z 3, 1))
      val ff4 = FF.finiteFieldCtx (FF.init (z 2, 2))
      val f2R = #ring (#field ff2)

      (* 6. MagmaGrpMat *)
      val gl22 = MagmaGrpMat.GL (ff2, 2)
      val sl23 = MagmaGrpMat.SL (ff3, 2)
      val sp23 = MagmaGrpMat.Sp (ff3, 2)
      val go33 = MagmaGrpMat.GO (ff3, 3, 0)
      val so33 = MagmaGrpMat.SO (ff3, 3, 0)
      val om33 = MagmaGrpMat.Omega (ff3, 3, 0)
      val gu22 = MagmaGrpMat.GU (ff4, 2)
      val su22 = MagmaGrpMat.SU (ff4, 2)
      val customMat = MagmaGrpMat.MatrixGroup (f2R, 2, MagmaGrpMat.Generators gl22)
      val dpMat = MagmaGrpMat.DirectProduct (gl22, gl22)
      val tpMat = MagmaGrpMat.TensorProduct (gl22, gl22)
      val permGl22 = MagmaGrpMat.PermutationGroup bdg gl22

      (* 7. MagmaGrpMatFF *)
      val rng0 = Random.fromSeed 0w54321
      val (sl23FF, rng1) = MagmaGrpMatFF.MatrixGroupFF bdg ff3 MathError.LasVegas
        (2, MagmaGrpMat.Generators sl23, rng0)
      val ct = MagmaGrpMatFF.CompositionTree sl23FF
      val g0 = hd (MagmaGrpMat.Generators sl23)
      val (hasW, slpOpt) = MagmaGrpMatFF.CompositionTreeElementToWord (sl23FF, g0)
      val (syl2FF, rng2) = MagmaGrpMatFF.LMGSylow bdg (sl23FF, z 2, rng1)
      val (radFF, rng3) = MagmaGrpMatFF.LMGRadical bdg (sl23FF, rng2)
      val (zFF, rng4) = MagmaGrpMatFF.LMGCentre bdg (sl23FF, rng3)
      val cfs = MagmaGrpMatFF.LMGChiefFactors bdg sl23FF
      val compFs = MagmaGrpMatFF.LMGCompositionFactors bdg sl23FF
      val (radQ, _, rng5) = MagmaGrpMatFF.LMGRadicalQuotient bdg (sl23FF, rng4)
      val (irrV, rng6) = MagmaGrpMatFF.IsIrreducible bdg (sl23FF, rng5)
      val (absIrr, _) = MagmaGrpMatFF.IsAbsolutelyIrreducible bdg (sl23FF, rng6)

      (* 8. MagmaGrpMatInf *)
      val hA = mkRatIntMat [[1, 1, 0], [0, 1, 0], [0, 0, 1]]
      val hB = mkRatIntMat [[1, 0, 0], [0, 1, 1], [0, 0, 1]]
      val gHeis = MagmaGrpMatInf.MatrixGroupRat (3, [hA, hB])
      val congInfo = MagmaGrpMatInf.CongruenceImage bdg gHeis
      val gpcRes = MagmaGrpMatInf.PolycyclicGroup bdg gHeis

      (* 9. MagmaGrpMatQZ *)
      val r90 = mkIntMat [[0, ~1], [1, 0]]
      val refl = mkIntMat [[1, 0], [0, ~1]]
      val gD4Z = MagmaGrpMatQZ.MatrixGroupZ (2, [r90, refl])
      val gD4Q = MagmaGrpMatQZ.MatrixGroupQ (2, [mkRatIntMat [[0, ~1], [1, 0]], mkRatIntMat [[1, 0], [0, ~1]]])
      val formOpt = MagmaGrpMatQZ.PositiveDefiniteForm bdg gD4Z
      val intGrpOpt = MagmaGrpMatQZ.IntegralGroup bdg gD4Q
      val brav = MagmaGrpMatQZ.BravaisGroup bdg gD4Z
      val (conjZ, conjZOpt) = MagmaGrpMatQZ.IsGLZConjugate bdg (gD4Z, gD4Z)
      val (conjQ, conjQOpt) = MagmaGrpMatQZ.IsGLQConjugate bdg (gD4Q, gD4Q)
      val normZ = MagmaGrpMatQZ.NormalizerGLZ bdg gD4Z
      val centZ = MagmaGrpMatQZ.CentralizerGLZ bdg gD4Z
    in
      (* MagmaGrpMat assertions *)
      expectInt ("MagmaGrpMat.Degree custom = 2", MagmaGrpMat.Degree customMat, 2);
      expectInt ("MagmaGrpMat.Degree Sp(2,3) = 2", MagmaGrpMat.Degree sp23, 2);
      expectInt ("MagmaGrpMat.Degree GO/SO/Omega(3,3) = 3",
        MagmaGrpMat.Degree go33 + MagmaGrpMat.Degree so33 + MagmaGrpMat.Degree om33, 9);
      expectInt ("MagmaGrpMat.Degree GU/SU(2,2) = 2",
        MagmaGrpMat.Degree gu22 + MagmaGrpMat.Degree su22, 4);
      expectInt ("MagmaGrpMat.DirectProduct deg = 4", MagmaGrpMat.Degree dpMat, 4);
      expectInt ("MagmaGrpMat.TensorProduct deg = 4", MagmaGrpMat.Degree tpMat, 4);
      Expect.that ("MagmaGrpMat.PermutationGroup GL(2,2) ord 6",
        case permGl22 of MathError.Decided (pg, _) => MagmaGrpPerm.Order pg = z 6 | _ => false);

      (* MagmaGrpMatFF assertions *)
      expectIntInf ("MagmaGrpMatFF.LMGOrder SL(2,3) = 24", MagmaGrpMatFF.LMGOrder sl23FF, z 24);
      Expect.that ("MagmaGrpMatFF.CompositionTree order = 24", CompTree.order ct = z 24);
      Expect.that ("MagmaGrpMatFF.LMGMembership", MagmaGrpMatFF.LMGMembership (sl23FF, g0));
      Expect.that ("MagmaGrpMatFF.CompositionTreeElementToWord", hasW andalso Option.isSome slpOpt);
      expectIntInf ("MagmaGrpMatFF.LMGSylow 2-Sylow = 8", MagmaGrpMatFF.LMGOrder syl2FF, z 8);
      expectIntInf ("MagmaGrpMatFF.LMGRadical = 24", MagmaGrpMatFF.LMGOrder radFF, z 24);
      expectIntInf ("MagmaGrpMatFF.LMGCentre = 2", MagmaGrpMatFF.LMGOrder zFF, z 2);
      Expect.that ("MagmaGrpMatFF.LMGChiefFactors/CompFactors nonempty",
        not (List.null cfs) andalso not (List.null compFs));
      expectIntInf ("MagmaGrpMatFF.LMGRadicalQuotient = 1", MagmaGrpPerm.Order radQ, oneI);
      Expect.that ("MagmaGrpMatFF.IsIrreducible SL(2,3) = true", #value irrV);
      Expect.that ("MagmaGrpMatFF.IsAbsolutelyIrreducible SL(2,3) = true", absIrr);

      (* MagmaGrpMatInf assertions *)
      Expect.that ("MagmaGrpMatInf.CongruenceImage prime >= 3", IntInf.>= (#prime congInfo, z 3));
      Expect.that ("MagmaGrpMatInf.IsFinite Heis = false",
        MagmaGrpMatInf.IsFinite bdg gHeis = MathError.Decided false);
      Expect.that ("MagmaGrpMatInf.IsSoluble Heis = true",
        MagmaGrpMatInf.IsSoluble bdg gHeis = MathError.Decided true);
      Expect.that ("MagmaGrpMatInf.IsNilpotent Heis = true",
        MagmaGrpMatInf.IsNilpotent bdg gHeis = MathError.Decided true);
      Expect.that ("MagmaGrpMatInf.IsCompletelyReducible Heis = false",
        MagmaGrpMatInf.IsCompletelyReducible bdg gHeis = MathError.Decided false);
      Expect.that ("MagmaGrpMatInf.PolycyclicGroup Heis Hirsch = 3",
        case gpcRes of MathError.Decided (SOME {group, ...}) => MagmaGrpGPC.HirschNumber group = 3 | _ => false);

      (* MagmaGrpMatQZ assertions *)
      Expect.that ("MagmaGrpMatQZ.PositiveDefiniteForm SOME", Option.isSome formOpt);
      Expect.that ("MagmaGrpMatQZ.IntegralGroup SOME", Option.isSome intGrpOpt);
      Expect.that ("MagmaGrpMatQZ.OrderZ D4 = SOME 8", MagmaGrpMatQZ.OrderZ bdg gD4Z = SOME (z 8));
      Expect.that ("MagmaGrpMatQZ.BravaisGroup D4 ord = SOME 8", MagmaGrpMatQZ.OrderZ bdg brav = SOME (z 8));
      Expect.that ("MagmaGrpMatQZ.IsGLZConjugate self", conjZ andalso Option.isSome conjZOpt);
      Expect.that ("MagmaGrpMatQZ.IsGLQConjugate self", conjQ andalso Option.isSome conjQOpt);
      Expect.that ("MagmaGrpMatQZ.NormalizerGLZ D4 ord = SOME 8", MagmaGrpMatQZ.OrderZ bdg normZ = SOME (z 8));
      Expect.that ("MagmaGrpMatQZ.CentralizerGLZ D4 ord = SOME 2", MagmaGrpMatQZ.OrderZ bdg centZ = SOME (z 2))
    end

  (* ---- 10-11. MagmaGrpPC & MagmaGrpGPC ---- *)
  fun testMagmaGrpPcAndGpc () =
    let
      (* 10. MagmaGrpPC *)
      val s4Perm = MagmaGrpPerm.SymmetricGroup 4
      val (s4Pc, s4Iso) = MagmaGrpPC.PCGroup bdg s4Perm
      val d8Pres : MagmaGrpPC.presentation = {
        relOrders = Vector.fromList [2, 2, 2],
        powers = Vector.fromList [[], [(2, 1)], []],
        conjugates = [(1, 0, [(1, 1), (2, 1)])]
      }
      val d8Pc = MagmaGrpPC.PolycyclicGroup bdg d8Pres
      val (spS4, spIso) = MagmaGrpPC.SpecialPresentation bdg s4Pc
      val syl2 = MagmaGrpPC.SylowSubgroup bdg (s4Pc, z 2)
      val hall2 = MagmaGrpPC.HallSubgroup bdg (s4Pc, [z 2])
      val syBasis = MagmaGrpPC.SylowBasis bdg s4Pc
      val carter = MagmaGrpPC.CarterSubgroup bdg s4Pc
      val fit = MagmaGrpPC.FittingSubgroup bdg s4Pc
      val frat = MagmaGrpPC.FrattiniSubgroup bdg d8Pc
      val comps = MagmaGrpPC.Complements bdg (s4Pc, fit)
      val ccs = MagmaGrpPC.ConjugacyClasses bdg s4Pc
      val norms = MagmaGrpPC.NormalSubgroups bdg s4Pc
      val maxs = MagmaGrpPC.MaximalSubgroups bdg s4Pc
      val subs8 = MagmaGrpPC.Subgroups bdg {OrderEqual = SOME (z 8), OrderDividing = NONE} s4Pc
      val (isoYes, isoOpt) = MagmaGrpPC.IsIsomorphic bdg (syl2, d8Pc)
      val descs = MagmaGrpPC.Descendants bdg {Group = d8Pc, StepSize = SOME 1, Class = NONE}

      (* 11. MagmaGrpGPC *)
      val h3 = MagmaGrpGPC.PolycyclicGroup bdg {
        relOrders = Vector.fromList [NONE, NONE, NONE],
        powers = [],
        conjugates = [(1, 0, [(1, z 1), (2, z 1)])],
        invConjugates = []
      }
      val h3Gens = MagmaGrpGPC.Generators h3
      val hx = List.nth (h3Gens, 0)
      val hz = List.nth (h3Gens, 2)
      val h3Fit = MagmaGrpGPC.FittingSubgroup bdg h3
      val h3Tor = MagmaGrpGPC.TorsionSubgroup bdg h3
      val h3Z = MagmaGrpGPC.Centre bdg h3
      val h3Cent = MagmaGrpGPC.Centralizer bdg (h3, hx)
      val h3Norm = MagmaGrpGPC.Normalizer bdg (h3, h3Z)
      val (h3AbQ, _) = MagmaGrpGPC.NilpotentQuotient bdg (h3, 1)
    in
      (* MagmaGrpPC assertions *)
      expectIntInf ("MagmaGrpPC.Order S4 = 24", MagmaGrpPC.Order s4Pc, z 24);
      expectInt ("MagmaGrpPC.PCGenerators S4 = 4", List.length (MagmaGrpPC.PCGenerators s4Pc), 4);
      expectInt ("MagmaGrpPC.ElementToSequence len = 4",
        Vector.length (MagmaGrpPC.ElementToSequence (hd (MagmaGrpPC.PCGenerators s4Pc))), 4);
      Expect.that ("MagmaGrpPC.PCGroup iso roundtrip",
        MathMap.verifyIsoOn (op=, op=) (s4Iso, MagmaGrpPerm.Generators s4Perm, MagmaGrpPC.PCGenerators s4Pc));
      expectIntInf ("MagmaGrpPC.SpecialPresentation ord = 24", MagmaGrpPC.Order spS4, z 24);
      Expect.that ("MagmaGrpPC.SpecialPresentation iso",
        MathMap.verifyIsoOn (op=, op=) (spIso, MagmaGrpPC.PCGenerators s4Pc, MagmaGrpPC.PCGenerators spS4));
      expectIntInf ("MagmaGrpPC.SylowSubgroup 2-Sylow = 8", MagmaGrpPC.Order syl2, z 8);
      expectIntInf ("MagmaGrpPC.HallSubgroup {2} = 8", MagmaGrpPC.Order hall2, z 8);
      expectInt ("MagmaGrpPC.SylowBasis len = 2", List.length syBasis, 2);
      expectIntInf ("MagmaGrpPC.CarterSubgroup S4 = 8", MagmaGrpPC.Order carter, z 8);
      expectIntInf ("MagmaGrpPC.FittingSubgroup S4 = 4", MagmaGrpPC.Order fit, z 4);
      expectIntInf ("MagmaGrpPC.FrattiniSubgroup D8 = 2", MagmaGrpPC.Order frat, z 2);
      expectInt ("MagmaGrpPC.Complements of V4 in S4 = 1", List.length comps, 1);
      expectInt ("MagmaGrpPC.ConjugacyClasses S4 = 5", List.length ccs, 5);
      expectInt ("MagmaGrpPC.NormalSubgroups S4 = 4", List.length norms, 4);
      expectInt ("MagmaGrpPC.MaximalSubgroups S4 = 3", List.length maxs, 3);
      expectInt ("MagmaGrpPC.Subgroups ord 8 = 1", List.length subs8, 1);
      Expect.that ("MagmaGrpPC.IsIsomorphic Syl2(S4) ~= D8", isoYes andalso Option.isSome isoOpt);
      expectInt ("MagmaGrpPC.Descendants of D8 step 1 = 3", List.length descs, 3);

      (* MagmaGrpGPC assertions *)
      Expect.that ("MagmaGrpGPC.IsConsistent H3", MagmaGrpGPC.IsConsistent bdg h3);
      expectInt ("MagmaGrpGPC.HirschNumber H3 = 3", MagmaGrpGPC.HirschNumber h3, 3);
      Expect.that ("MagmaGrpGPC.IsFinite H3 = false", not (MagmaGrpGPC.IsFinite h3));
      Expect.that ("MagmaGrpGPC.OrderOpt H3 = NONE", MagmaGrpGPC.OrderOpt h3 = NONE);
      expectInt ("MagmaGrpGPC.ElementToSequence len = 3",
        Vector.length (MagmaGrpGPC.ElementToSequence hx), 3);
      Expect.that ("MagmaGrpGPC.IsMember z in Z(H3)", MagmaGrpGPC.IsMember bdg (hz, h3Z));
      Expect.that ("MagmaGrpGPC.IndexOpt [H3:H3] = SOME 1", MagmaGrpGPC.IndexOpt bdg (h3, h3Fit) = SOME oneI);
      Expect.that ("MagmaGrpGPC.TorsionSubgroup H3 = SOME trivial",
        case h3Tor of SOME t => MagmaGrpGPC.OrderOpt t = SOME oneI | NONE => false);
      expectInt ("MagmaGrpGPC.Centre H3 Hirsch = 1", MagmaGrpGPC.HirschNumber h3Z, 1);
      expectInt ("MagmaGrpGPC.Centralizer H3(x) Hirsch = 2", MagmaGrpGPC.HirschNumber h3Cent, 2);
      expectInt ("MagmaGrpGPC.Normalizer H3(Z) Hirsch = 3", MagmaGrpGPC.HirschNumber h3Norm, 3);
      expectInt ("MagmaGrpGPC.NilpotentQuotient class 1 Hirsch = 2", MagmaGrpGPC.HirschNumber h3AbQ, 2)
    end

  (* ---- 12-15. MagmaGrpASim, MagmaGrpAuto, MagmaGrpCoh, MagmaGrpData ---- *)
  fun testStructAndData () =
    let
      (* 12. MagmaGrpASim *)
      val a5 = MagmaGrpPerm.AlternatingGroup 5
      val s5 = MagmaGrpPerm.SymmetricGroup 5
      val (_, a5Name) = MagmaGrpASim.SimpleGroupName bdg a5
      val simp60 = MagmaGrpASim.SimpleGroupsOfOrder (z 60)
      val stdA6 = MagmaGrpASim.StandardGenerators bdg (AlmostSimple.Alternating 6)
      val ff3 = FF.finiteFieldCtx (FF.init (z 3, 1))
      val maxL23 = MagmaGrpASim.ClassicalMaximals bdg ff3 ("L", 2)

      (* 13. MagmaGrpAuto *)
      val s3 = MagmaGrpPerm.SymmetricGroup 3
      val autS3 = MagmaGrpAuto.AutomorphismGroupPerm bdg s3
      val (s3Pc, _) = MagmaGrpPC.PCGroup bdg s3
      val autS3Pc = MagmaGrpAuto.AutomorphismGroupPC bdg s3Pc
      val autV4Ab = MagmaGrpAuto.AutomorphismGroupAb bdg (MagmaGrpAb.AbelianGroup [z 2, z 2])
      val autGens = MagmaGrpAuto.Generators autS3
      val innGens = MagmaGrpAuto.InnerGenerators autS3
      val (isInn0, _) = MagmaGrpAuto.IsInner (autS3, hd innGens)
      val (autIso, autPerm) = MagmaGrpAuto.PermutationRepresentation bdg autS3
      val (holS3, holEmb) = MagmaGrpAuto.Holomorph bdg s3

      (* 14. MagmaGrpCoh *)
      val ff2 = FF.finiteFieldCtx (FF.init (z 2, 1))
      val f2R = #ring (#field ff2)
      val id1F2 = Vector.fromList [Vector.fromList [#one f2R]]
      val c2 = MagmaGrpPerm.CyclicGroup 2
      val cmFF = MagmaGrpCoh.CohomologyModulePermFF ff2 (c2, 1, [id1F2])
      val cmInt = MagmaGrpCoh.CohomologyModulePermInt (c2, 1, [IntMat.identity 1])
      val cmMod = MagmaGrpCoh.CohomologyModulePermMod (c2, 1, z 2, [IntMat.identity 1])
      val (c2Pc, _) = MagmaGrpPC.PCGroup bdg c2
      val cmPc = MagmaGrpCoh.CohomologyModulePcFF ff2 (c2Pc, 1, [id1F2])
      val h2FF = MagmaGrpCoh.CohomologyGroupFF bdg ff2 (cmFF, 2)
      val (h2IntG, _) = MagmaGrpCoh.CohomologyGroupInt bdg (cmInt, 2)
      val (h1ModG, _) = MagmaGrpCoh.CohomologyGroupInt bdg (cmMod, 1)
      val splitExt = MagmaGrpCoh.SplitExtension bdg ff2 cmFF
      val ext0 = MagmaGrpCoh.Extension bdg ff2 (cmFF, hd (#basis h2FF))
      val allExts = MagmaGrpCoh.Extensions bdg ff2 cmFF
      val distExts = MagmaGrpCoh.DistinctExtensions bdg ff2 cmFF
      val c2SubS3 = PermGroup.subgroup bdg (s3, [Perm.fromCycles (3, [[1, 2]])])
      val c3SubS3 = PermGroup.subgroup bdg (s3, [Perm.fromCycles (3, [[1, 2, 3]])])
      val (s3ModC3, _) = MagmaGrpPerm.Quotient bdg (s3, c3SubS3)
      val cmS3 = MagmaGrpCoh.CohomologyModulePermFF ff2
        (s3, 1, List.map (fn _ => id1F2) (MagmaGrpPerm.Generators s3))
      val cmC2Sub = MagmaGrpCoh.CohomologyModulePermFF ff2
        (c2SubS3, 1, List.map (fn _ => id1F2) (MagmaGrpPerm.Generators c2SubS3))
      val cmS3Quot = MagmaGrpCoh.CohomologyModulePermFF ff2
        (s3ModC3, 1, List.map (fn _ => id1F2) (MagmaGrpPerm.Generators s3ModC3))
      val infMat = MagmaGrpCoh.Inflation bdg ff2 (cmS3Quot, cmS3, 1)
      val resMat = MagmaGrpCoh.Restriction bdg ff2 (cmS3, cmC2Sub, 1)
      val corMat = MagmaGrpCoh.Corestriction bdg ff2 (cmC2Sub, cmS3, 1)

      (* 15. MagmaGrpData *)
      val envBuiltIn = MagmaGrpData.BuiltInDatabase ()
      val envOpen = MagmaGrpData.OpenDatabase {dataDir = NONE, budget = MathBudget.default}
      val sg12 = MagmaGrpData.SmallGroup bdg envBuiltIn (12, 3)
      val sgs8 = MagmaGrpData.SmallGroups bdg envBuiltIn 8
      val idPermS4 = MagmaGrpData.IdentifyGroupPerm bdg envBuiltIn (MagmaGrpPerm.SymmetricGroup 4)
      val (s4PcForDb, _) = MagmaGrpPC.PCGroup bdg (MagmaGrpPerm.SymmetricGroup 4)
      val idPcS4 = MagmaGrpData.IdentifyGroupPC bdg envOpen s4PcForDb
      val tg5 = MagmaGrpData.TransitiveGroup bdg envBuiltIn (5, 5)
      val tgs4 = MagmaGrpData.TransitiveGroups bdg envBuiltIn 4
      val idTransA5 = MagmaGrpData.TransitiveGroupIdentification bdg envBuiltIn a5
      val pg5 = MagmaGrpData.PrimitiveGroup bdg envBuiltIn (5, 5)
      val pgs5 = MagmaGrpData.PrimitiveGroups bdg envBuiltIn 5
      val perf60 = MagmaGrpData.PerfectGroup bdg envBuiltIn (60, 1)
      val atlasM11 = MagmaGrpData.ATLASGroup bdg "M11"
    in
      (* MagmaGrpASim assertions *)
      Expect.that ("MagmaGrpASim.SimpleGroupName A5", a5Name = "A5");
      expectInt ("MagmaGrpASim.SimpleGroupsOfOrder 60 = 1", List.length simp60, 1);
      Expect.that ("MagmaGrpASim.IsAlmostSimple S5 = true", MagmaGrpASim.IsAlmostSimple bdg s5);
      Expect.that ("MagmaGrpASim.StandardGenerators A6 order = 360",
        case stdA6 of SOME (gA6, _) => MagmaGrpPerm.Order gA6 = z 360 | NONE => false);
      Expect.that ("MagmaGrpASim.ClassicalMaximals L(2,3) nonempty", not (List.null maxL23));

      (* MagmaGrpAuto assertions *)
      expectIntInf ("MagmaGrpAuto.Order Aut(S3) = 6", MagmaGrpAuto.Order autS3, z 6);
      expectIntInf ("MagmaGrpAuto.OuterOrder Out(S3) = 1", MagmaGrpAuto.OuterOrder autS3, oneI);
      expectIntInf ("MagmaGrpAuto.Order Aut(S3 PC) = 6", MagmaGrpAuto.Order autS3Pc, z 6);
      expectIntInf ("MagmaGrpAuto.Order Aut(V4 Ab) = 6", MagmaGrpAuto.Order autV4Ab, z 6);
      Expect.that ("MagmaGrpAuto.Generators & IsInner", not (List.null autGens) andalso isInn0);
      expectIntInf ("MagmaGrpAuto.PermutationRepresentation ord = 6", MagmaGrpPerm.Order autPerm, z 6);
      Expect.that ("MagmaGrpAuto.PermutationRepresentation iso ok",
        MathMap.verifyIsoOn (AutoGroup.equalAuto, op=) (autIso, autGens, MagmaGrpPerm.Generators autPerm));
      expectIntInf ("MagmaGrpAuto.Holomorph(S3) ord = 36", MagmaGrpPerm.Order holS3, z 36);
      Expect.that ("MagmaGrpAuto.Holomorph embedding preserves id",
        Perm.isIdentity (MathMap.applyHom (holEmb, Perm.identity 3)));

      (* MagmaGrpCoh assertions *)
      expectInt ("MagmaGrpCoh.CohomologyDimension H^2(C2, F2) = 1",
        MagmaGrpCoh.CohomologyDimension bdg ff2 (cmFF, 2), 1);
      expectInt ("MagmaGrpCoh.CohomologyDimension H^1(C2 PC, F2) = 1",
        MagmaGrpCoh.CohomologyDimension bdg ff2 (cmPc, 1), 1);
      expectInt ("MagmaGrpCoh.CohomologyGroupFF dim = 1", #dim h2FF, 1);
      expectIntInf ("MagmaGrpCoh.CohomologyGroupInt H^2(C2, Z) ord = 2", AbelianGroup.order h2IntG, z 2);
      expectIntInf ("MagmaGrpCoh.CohomologyGroupInt H^1(C2, Z/2Z) ord = 2", AbelianGroup.order h1ModG, z 2);
      Expect.that ("MagmaGrpCoh.SplitExtension/Extension ord = 4",
        MagmaGrpFP.Order bdg splitExt = MathError.Decided (z 4)
        andalso MagmaGrpFP.Order bdg ext0 = MathError.Decided (z 4));
      expectInt ("MagmaGrpCoh.Extensions count = 2", List.length allExts, 2);
      expectInt ("MagmaGrpCoh.DistinctExtensions count = 2", List.length distExts, 2);
      Expect.that ("MagmaGrpCoh.Inflation/Restriction/Corestriction dims",
        Vector.length infMat = 1 andalso Vector.length resMat = 1 andalso Vector.length corMat = 1);

      (* MagmaGrpData assertions *)
      Expect.that ("MagmaGrpData.NumberOfSmallGroups 8 = SOME 5",
        MagmaGrpData.NumberOfSmallGroups envBuiltIn 8 = SOME 5);
      Expect.that ("MagmaGrpData.NumberOfSmallGroups OpenDatabase 12 = SOME 5",
        MagmaGrpData.NumberOfSmallGroups envOpen 12 = SOME 5);
      expectInt ("MagmaGrpData.SmallGroup (12,3) order = 12", #order sg12, 12);
      expectInt ("MagmaGrpData.SmallGroups 8 count = 5", List.length sgs8, 5);
      Expect.that ("MagmaGrpData.IdentifyGroupPerm S4 = SOME (24, 12)", idPermS4 = SOME (24, 12));
      Expect.that ("MagmaGrpData.IdentifyGroupPC S4 = SOME (24, 12)", idPcS4 = SOME (24, 12));
      Expect.that ("MagmaGrpData.NumberOfTransitiveGroups 5 = SOME 5",
        MagmaGrpData.NumberOfTransitiveGroups envBuiltIn 5 = SOME 5);
      expectIntInf ("MagmaGrpData.TransitiveGroup (5,5) = S5 ord 120", #order tg5, z 120);
      expectInt ("MagmaGrpData.TransitiveGroups 4 count = 5", List.length tgs4, 5);
      Expect.that ("MagmaGrpData.TransitiveGroupIdentification A5 = SOME (5, 4)", idTransA5 = SOME (5, 4));
      Expect.that ("MagmaGrpData.NumberOfPrimitiveGroups 5 = SOME 5",
        MagmaGrpData.NumberOfPrimitiveGroups envBuiltIn 5 = SOME 5);
      expectIntInf ("MagmaGrpData.PrimitiveGroup (5,5) ord 120", #order pg5, z 120);
      expectInt ("MagmaGrpData.PrimitiveGroups 5 count = 5", List.length pgs5, 5);
      Expect.that ("MagmaGrpData.PerfectGroup (60,1) = A5",
        case perf60 of SOME e => #order e = z 60 | NONE => false);
      Expect.that ("MagmaGrpData.ATLASGroup M11 ord 7920",
        case atlasM11 of SOME g => MagmaGrpPerm.Order g = z 7920 | NONE => false)
    end

  (* ---- 16-22. MagmaGrpFree, MagmaGrpFP, MagmaGrpBrd, MagmaGrpRWS, MagmaGrpAtc, MagmaSgpFP, MagmaMonRWS ---- *)
  fun testFpBraidRwsAndSemigroup () =
    let
      (* 16. MagmaGrpFree *)
      val f2 = MagmaGrpFree.FreeGroup 2
      val fGens = MagmaGrpFree.Generators f2
      val fx = List.nth (fGens, 0)
      val fy = List.nth (fGens, 1)
      val wxy = MagmaGrpFree.Word (f2, Vector.fromList [1, 2, ~1, 1])
      val (fConjYes, fConjOpt) = MagmaGrpFree.IsConjugate (
        MagmaGrpFree.Word (f2, Vector.fromList [1, 2]),
        MagmaGrpFree.Word (f2, Vector.fromList [2, 1]))
      val nRed = MagmaGrpFree.NielsenReduction bdg (f2, [fx, FreeGroup.mul (fx, fy)])
      val sub1 = MagmaGrpFree.Subgroup bdg (f2, [FreeGroup.mul (fx, fx), fy, FreeGroup.conjugate (fy, fx)])
      val sub2 = MagmaGrpFree.Subgroup bdg (f2, [fx, FreeGroup.mul (fy, fy), FreeGroup.conjugate (fx, fy)])
      val subMeet = MagmaGrpFree.Meet bdg (sub1, sub2)

      (* 17. MagmaGrpFP *)
      val fpS3 = MagmaGrpFP.FPGroup (f2, [
        FreeGroup.pow (fx, z 2),
        FreeGroup.pow (fy, z 3),
        FreeGroup.pow (FreeGroup.mul (fx, fy), z 2)
      ])
      val fpD4 = MagmaGrpFP.FromRelators (2, [
        Vector.fromList [1, 1],
        Vector.fromList [2, 2, 2, 2],
        Vector.fromList [1, 2, 1, 2]
      ])
      val fpAb = MagmaGrpFP.AbelianQuotientInvariants fpS3
      val simpRes = MagmaGrpFP.Simplify bdg fpS3
      val rwRes = MagmaGrpFP.Rewrite bdg (fpS3, [fy])
      val tcRes = MagmaGrpFP.ToddCoxeter bdg {Strategy = ToddCoxeter.Hybrid, Standardize = true} (fpS3, [fx])
      val idxRes = MagmaGrpFP.Index bdg (fpS3, [fy])
      val ordRes = MagmaGrpFP.Order bdg fpS3
      val lowSubs = MagmaGrpFP.LowIndexSubgroups bdg {MinIndex = 1, MaxIndex = 3, NormalOnly = false} fpS3
      val (abQ, _) = MagmaGrpFP.AbelianQuotient fpD4
      val (pQ, _) = MagmaGrpFP.pQuotient bdg {Prime = z 2, Class = 2, Exponent = NONE} fpD4
      val (nQ, _) = MagmaGrpFP.NilpotentQuotient bdg (fpD4, 2)
      val sqRes = MagmaGrpFP.SolubleQuotient bdg {OrderBound = SOME (z 24), Primes = NONE} fpS3
      val fpA5 = MagmaGrpFP.FromRelators (2, [
        Vector.fromList [1, 1],
        Vector.fromList [2, 2, 2],
        Vector.fromList [1, 2, 1, 2, 1, 2, 1, 2, 1, 2]
      ])
      val simpQs = MagmaGrpFP.SimpleQuotients bdg (z 60, z 60) fpA5
      val gQs = MagmaGrpFP.GQuotients bdg (fpS3, MagmaGrpPerm.SymmetricGroup 3)

      (* 18. MagmaGrpBrd *)
      val b3 = MagmaGrpBrd.BraidGroup 3
      val b3Bkl = MagmaGrpBrd.BraidGroupBKL 3
      val s1 = List.nth (MagmaGrpBrd.Generators b3, 0)
      val s2 = List.nth (MagmaGrpBrd.Generators b3, 1)
      val delta = MagmaGrpBrd.FundamentalElement b3
      val br1 = MagmaGrpBrd.FromWord (b3, Vector.fromList [1, 2, 1])
      val cfp1 = MagmaGrpBrd.CFP (b3, br1)
      val rnf1 = MagmaGrpBrd.RightNormalForm (b3, br1)
      val (cyc1, _) = MagmaGrpBrd.Cycle (b3, br1)
      val (dec1, _) = MagmaGrpBrd.Decycle (b3, br1)
      val uss1 = MagmaGrpBrd.UltraSummitSet bdg (b3, s1)
      val conjB = MagmaGrpBrd.IsConjugate bdg (b3, s1, s2)
      val centB = MagmaGrpBrd.Centralizer bdg (b3, s1)
      val burau = MagmaGrpBrd.BurauRepresentation {Reduced = true} (b3, s1)
      val lk = MagmaGrpBrd.LawrenceKrammerRepresentation (b3, s1)

      (* 19. MagmaGrpRWS *)
      val rwsRes = MagmaGrpRWS.RWSGroup bdg (fpS3, RwsGroup.ShortLex)

      (* 20. MagmaGrpAtc *)
      val atcRes = MagmaGrpAtc.AutomaticGroup bdg fpS3
      val hypF2 = MagmaGrpAtc.IsHyperbolic bdg (MagmaGrpFP.FromRelators (2, []))

      (* 21. MagmaSgpFP *)
      val sgpFp = MagmaSgpFP.FPSemigroup (1, [(Vector.fromList [1, 1, 1], Vector.fromList [1])])
      val monFp = MagmaSgpFP.FPMonoid (1, [(Vector.fromList [1, 1], Vector.fromList [])])
      val tcSgp = MagmaSgpFP.ToddCoxeter bdg sgpFp
      val tcMon = MagmaSgpFP.ToddCoxeter bdg monFp
      val transC2 = MagmaSgpFP.TransformationSemigroup bdg (2, [Vector.fromList [1, 0]])

      (* 22. MagmaMonRWS *)
      val rwsMonRes = MagmaMonRWS.RWSMonoid bdg
        (2, RwsMonoid.ShortLex, [(Vector.fromList [1, 1], Vector.fromList []),
                                 (Vector.fromList [2, 2], Vector.fromList []),
                                 (Vector.fromList [1, 2], Vector.fromList [2, 1])])
    in
      (* MagmaGrpFree assertions *)
      expectInt ("MagmaGrpFree.Ngens = 2", MagmaGrpFree.Ngens f2, 2);
      Expect.that ("MagmaGrpFree.ElementToSequence [1,2]",
        MagmaGrpFree.ElementToSequence wxy = Vector.fromList [1, 2]);
      expectIntInf ("MagmaGrpFree.ExponentSum x = 1", MagmaGrpFree.ExponentSum (wxy, 1), oneI);
      Expect.that ("MagmaGrpFree.IsConjugate xy ~ yx", fConjYes andalso Option.isSome fConjOpt);
      expectInt ("MagmaGrpFree.NielsenReduction rank = 2", List.length nRed, 2);
      Expect.that ("MagmaGrpFree.IsMember y in sub1", MagmaGrpFree.IsMember (fy, sub1));
      Expect.that ("MagmaGrpFree.IndexOpt sub1 = SOME 2", MagmaGrpFree.IndexOpt sub1 = SOME (z 2));
      Expect.that ("MagmaGrpFree.Meet index = SOME 4", MagmaGrpFree.IndexOpt subMeet = SOME (z 4));

      (* MagmaGrpFP assertions *)
      expectInt ("MagmaGrpFP.Ngens = 2", MagmaGrpFP.Ngens fpS3, 2);
      expectInt ("MagmaGrpFP.Relations len = 3", List.length (MagmaGrpFP.Relations fpS3), 3);
      expectIntInf ("MagmaGrpFP.AbelianQuotientInvariants S3 ord 2", AbelianGroup.order fpAb, z 2);
      Expect.that ("MagmaGrpFP.Simplify preserves ord 6",
        MagmaGrpFP.Order bdg (#group simpRes) = MathError.Decided (z 6));
      Expect.that ("MagmaGrpFP.Rewrite <y> in S3 gives C3",
        case rwRes of MathError.Decided r => MagmaGrpFP.Order bdg (#group r) = MathError.Decided (z 3) | _ => false);
      Expect.that ("MagmaGrpFP.ToddCoxeter & CosetAction",
        case tcRes of
          MathError.Decided tbl =>
            let val (pg, imgs) = MagmaGrpFP.CosetAction tbl in
              #numCosets tbl = 3 andalso MagmaGrpPerm.Order pg = z 6 andalso Vector.length imgs = 2
            end
        | _ => false);
      Expect.that ("MagmaGrpFP.Index [S3:<y>] = 2", idxRes = MathError.Decided 2);
      Expect.that ("MagmaGrpFP.Order S3 = 6", ordRes = MathError.Decided (z 6));
      Expect.that ("MagmaGrpFP.LowIndexSubgroups S3 maxIdx 3 = 3 classes",
        case lowSubs of MathError.Decided ls => List.length ls = 3 | _ => false);
      expectIntInf ("MagmaGrpFP.AbelianQuotient D4 ord 4", AbelianGroup.order abQ, z 4);
      expectIntInf ("MagmaGrpFP.pQuotient D4 p=2 c=2 ord 8", MagmaGrpPC.Order pQ, z 8);
      Expect.that ("MagmaGrpFP.NilpotentQuotient D4 c=2 ord 8", MagmaGrpGPC.OrderOpt nQ = SOME (z 8));
      Expect.that ("MagmaGrpFP.SolubleQuotient S3 ord 6",
        case sqRes of MathError.Decided (pcq, _) => MagmaGrpPC.Order pcq = z 6 | _ => false);
      Expect.that ("MagmaGrpFP.SimpleQuotients A5 finds A5", not (List.null simpQs));
      Expect.that ("MagmaGrpFP.GQuotients S3 ->> S3 = 1", List.length gQs = 1);

      (* MagmaGrpBrd assertions *)
      expectInt ("MagmaGrpBrd.NumberOfStrings B3 = 3", MagmaGrpBrd.NumberOfStrings b3, 3);
      expectInt ("MagmaGrpBrd.NumberOfStrings B3 BKL = 3", MagmaGrpBrd.NumberOfStrings b3Bkl, 3);
      Expect.that ("MagmaGrpBrd.FundamentalElement = s1*s2*s1", br1 = delta);
      Expect.that ("MagmaGrpBrd.Mul & Inv = Id",
        MagmaGrpBrd.Mul (b3, s1, MagmaGrpBrd.Inv (b3, s1)) = MagmaGrpBrd.Id b3);
      Expect.that ("MagmaGrpBrd.Word round-trip",
        MagmaGrpBrd.FromWord (b3, MagmaGrpBrd.Word (b3, br1)) = br1);
      Expect.that ("MagmaGrpBrd.CFP/RightNormalForm/Inf/Sup/CanLen",
        #infimum cfp1 = 1 andalso #infimum rnf1 = 1
        andalso MagmaGrpBrd.Infimum (b3, br1) = 1
        andalso MagmaGrpBrd.Supremum (b3, br1) = 1
        andalso MagmaGrpBrd.CanonicalLength (b3, br1) = 0);
      Expect.that ("MagmaGrpBrd.InducedPermutation s1 = (1 2)",
        MagmaGrpBrd.InducedPermutation (b3, s1) = Perm.fromCycles (3, [[1, 2]]));
      Expect.that ("MagmaGrpBrd.Cycle/Decycle on Delta", cyc1 = delta andalso dec1 = delta);
      Expect.that ("MagmaGrpBrd.UltraSummitSet s1 nonempty",
        case uss1 of MathError.Decided xs => not (List.null xs) | _ => false);
      Expect.that ("MagmaGrpBrd.IsConjugate s1 ~ s2 in B3",
        case conjB of MathError.Decided (SOME _) => true | _ => false);
      Expect.that ("MagmaGrpBrd.Centralizer s1 nonempty",
        case centB of MathError.Decided xs => not (List.null xs) | _ => false);
      expectInt ("MagmaGrpBrd.BurauRepresentation reduced dim = 2", Vector.length burau, 2);
      expectInt ("MagmaGrpBrd.LawrenceKrammerRepresentation B3 dim = 3", Vector.length lk, 3);

      (* MagmaGrpRWS assertions *)
      (case rwsRes of
         MathError.Decided rws =>
           (Expect.that ("MagmaGrpRWS.IsConfluent S3", MagmaGrpRWS.IsConfluent rws);
            Expect.that ("MagmaGrpRWS.Rules nonempty", not (List.null (MagmaGrpRWS.Rules rws)));
            Expect.that ("MagmaGrpRWS.Reduce a^2 = 1",
              Vector.length (MagmaGrpRWS.Reduce (rws, Vector.fromList [1, 1])) = 0);
            Expect.that ("MagmaGrpRWS.EqualWord ab = b^-1 a",
              MagmaGrpRWS.EqualWord (rws, Vector.fromList [1, 2], Vector.fromList [~2, 1]));
            Expect.that ("MagmaGrpRWS.OrderOpt S3 = SOME 6",
              MagmaGrpRWS.OrderOpt bdg rws = MathError.Decided (SOME (z 6))))
       | MathError.Undetermined _ => Expect.fail "MagmaGrpRWS S3 failed");

      (* MagmaGrpAtc assertions *)
      (case atcRes of
         MathError.Decided ag =>
           (Expect.that ("MagmaGrpAtc.WordAcceptor accepts empty word",
              AutoHypGroup.dfaAccepts (MagmaGrpAtc.WordAcceptor ag, Vector.fromList []));
            Expect.that ("MagmaGrpAtc.Reduce a^2 = 1",
              Vector.length (MagmaGrpAtc.Reduce (ag, Vector.fromList [1, 1])) = 0);
            Expect.that ("MagmaGrpAtc.EqualWord ab = b^-1 a",
              MagmaGrpAtc.EqualWord (ag, Vector.fromList [1, 2], Vector.fromList [~2, 1]));
            Expect.that ("MagmaGrpAtc.OrderOpt S3 = SOME 6", MagmaGrpAtc.OrderOpt ag = SOME (z 6));
            Expect.that ("MagmaGrpAtc.GrowthFunction & GrowthCoeffs",
              Vector.length (#num (MagmaGrpAtc.GrowthFunction ag)) >= 1
              andalso Vector.sub (MagmaGrpAtc.GrowthCoeffs (ag, 2), 0) = oneI))
       | MathError.Undetermined _ => Expect.fail "MagmaGrpAtc S3 failed");
      Expect.that ("MagmaGrpAtc.IsHyperbolic F2 = true", hypF2 = MathError.Decided true);

      (* MagmaSgpFP assertions *)
      (case (tcSgp, tcMon, transC2) of
         (MathError.Decided ts1, MathError.Decided ts2, MathError.Decided ts3) =>
           let
             val ls = MagmaSgpFP.LClasses bdg ts1
             val rs = MagmaSgpFP.RClasses bdg ts1
             val hs = MagmaSgpFP.HClasses bdg ts1
             val ds = MagmaSgpFP.DClasses bdg ts1
             val js = MagmaSgpFP.JClasses bdg ts1
             val sch = MagmaSgpFP.SchutzenbergerGroup bdg (ts1, hd (FpSemigroup.transElements ts1))
           in
             expectInt ("MagmaSgpFP.Order <a|a^3=a> = 2", MagmaSgpFP.Order ts1, 2);
             expectInt ("MagmaSgpFP.Order FPMonoid C2 = 2", MagmaSgpFP.Order ts2, 2);
             expectInt ("MagmaSgpFP.Order TransformationSemigroup C2 = 2", MagmaSgpFP.Order ts3, 2);
             expectInt ("MagmaSgpFP.Idempotents = 1", List.length (MagmaSgpFP.Idempotents ts1), 1);
             Expect.that ("MagmaSgpFP.IsRegular & IsInverse",
               MagmaSgpFP.IsRegular ts1 andalso MagmaSgpFP.IsInverse ts1);
             Expect.that ("MagmaSgpFP Green L/R/H/D/J classes = 1",
               List.length ls = 1 andalso List.length rs = 1 andalso List.length hs = 1
               andalso List.length ds = 1 andalso List.length js = 1);
             expectIntInf ("MagmaSgpFP.SchutzenbergerGroup ord = 2", MagmaGrpPerm.Order sch, z 2)
           end
       | _ => Expect.fail "MagmaSgpFP enumeration failed");

      (* MagmaMonRWS assertions *)
      (case rwsMonRes of
         MathError.Decided m =>
           (Expect.that ("MagmaMonRWS.IsConfluent V4", MagmaMonRWS.IsConfluent m);
            Expect.that ("MagmaMonRWS.Rules nonempty", not (List.null (MagmaMonRWS.Rules m)));
            Expect.that ("MagmaMonRWS.Reduce 2*1 = 1*2",
              MagmaMonRWS.Reduce (m, Vector.fromList [2, 1]) = Vector.fromList [1, 2]);
            Expect.that ("MagmaMonRWS.EqualWord 1*2 = 2*1",
              MagmaMonRWS.EqualWord (m, Vector.fromList [1, 2], Vector.fromList [2, 1]));
            Expect.that ("MagmaMonRWS.OrderOpt V4 = SOME 4",
              MagmaMonRWS.OrderOpt bdg m = MathError.Decided (SOME (z 4))))
       | MathError.Undetermined _ => Expect.fail "MagmaMonRWS V4 failed")
    end

  val tests =
    Test.describe "compat/magma/group"
      [Test.it "magma-grp-ab-slp-bb" testGenericAbelianSlpBB,
       Test.it "magma-grp-perm" testMagmaGrpPerm,
       Test.it "magma-grp-mat-all" testMagmaGrpMatAll,
       Test.it "magma-grp-pc-and-gpc" testMagmaGrpPcAndGpc,
       Test.it "magma-grp-struct-and-data" testStructAndData,
       Test.it "magma-grp-fp-brd-rws-sgp" testFpBraidRwsAndSemigroup]
end

structure GroupCompatTestMain =
  Main (struct val name = "compat/magma/group" val tests = GroupCompatTest.tests end)
val () = GroupCompatTestMain.main ()
