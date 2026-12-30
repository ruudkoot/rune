(* libraries: test/unit rational graph math/algebra math/nt math/poly math/realinf math/linalg sparse/exact math/group math/rep math/nf math/funfield math/polytope math/comb math/code compat/magma/discrete *)
(* End-to-end acceptance suite exercising ALL 30 typed Magma V2.30 compatibility
   facades in `lib/compat/magma/discrete` across all 34 Pillar 8 chapters:
    1. MagmaRing          (H18-H22, H26)
    2. MagmaMat           (H27)
    3. MagmaSMat          (H28)
    4. MagmaModTupFld     (H29)
    5. MagmaFldForms      (H30)
    6. MagmaLat           (H31)
    7. MagmaLatNF         (H32)
    8. MagmaGLat          (H33)
    9. MagmaQuadForm      (H34)
   10. MagmaQuadBin       (H35)
   11. MagmaModRng        (H59-H60)
   12. MagmaModCpx        (H62)
   13. MagmaTenSpc        (H63)
   14. MagmaEnumComb      (H157)
   15. MagmaTableau       (H158)
   16. MagmaAlgSym        (H159)
   17. MagmaDesign        (H160)
   18. MagmaHadamard      (H161)
   19. MagmaGraph         (H162)
   20. MagmaMultiGraph    (H163)
   21. MagmaNetwork       (H164)
   22. MagmaCodeFld       (H165)
   23. MagmaCodeAlG       (H166)
   24. MagmaCodeLDPC      (H167)
   25. MagmaCodeRng       (H168)
   26. MagmaCodeZ4        (H169)
   27. MagmaCodeAdd       (H170)
   28. MagmaQECC          (H171)
   29. MagmaPseudoRandom  (H172)
   30. MagmaLP            (H173)

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure DiscreteCompatTest =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure FF = FiniteField

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int) : R.t = R.fromInt n
  fun qFrac (n : int, d : int) : R.t = R.make (z n, z d)

  fun zVec (xs : int list) : IntInf.int vector = Vector.fromList (List.map z xs)
  fun qVec (xs : int list) : R.t vector = Vector.fromList (List.map q xs)
  fun zRows (rows : int list list) : IntInf.int vector vector =
    Vector.fromList (List.map zVec rows)
  fun qRows (rows : int list list) : R.t vector vector =
    Vector.fromList (List.map qVec rows)

  fun expectInt (label : string, actual : int, expected : int) : unit =
    Expect.eq Int.toString (label, expected, fn () => actual)

  fun expectIntInf (label : string, actual : IntInf.int, expected : IntInf.int) : unit =
    Expect.eq IntInf.toString (label, expected, fn () => actual)

  fun expectRat (label : string, actual : R.t, expected : R.t) : unit =
    Expect.that (label, actual = expected)

  (* ---- 1-3. MagmaRing (H18-H22, H26), MagmaMat (H27), MagmaSMat (H28) ---- *)

  fun testRingMatSMat () =
    let
      (* H18-H22, H26: MagmaRing *)
      val zCtx = MagmaRing.IntegerRing ()
      val qCtx = MagmaRing.Rationals ()
      val () = expectIntInf ("Ring.Characteristic(Z) = 0", MagmaRing.Characteristic zCtx, z 0)
      val () = Expect.that ("Ring.PrimeRing(Q).isZeroChar", #isZeroChar (MagmaRing.PrimeRing (#ring qCtx)))
      val () = Expect.that ("Ring.IsPrime(101)", MagmaRing.IsPrime (z 101))
      val () = Expect.that ("Ring.not IsPrime(91)", not (MagmaRing.IsPrime (z 91)))
      val () = expectIntInf ("Ring.GCD(48, 18) = 6", MagmaRing.GCD (z 48, z 18), z 6)
      val () = expectIntInf ("Ring.LCM(12, 18) = 36", MagmaRing.LCM (z 12, z 18), z 36)
      val () = expectIntInf ("Ring.ExactQuotient(84, 7) = 12", MagmaRing.ExactQuotient (z 84, z 7), z 12)
      val () = expectIntInf ("Ring.Modexp(2, 10, 1000) = 24", MagmaRing.Modexp (z 2, z 10, z 1000), z 24)
      val () = Expect.that ("Ring.CRT((2,3),(3,5)) = (8,15)",
        MagmaRing.CRT ((z 2, z 3), (z 3, z 5)) = SOME (z 8, z 15))
      val fac360 = MagmaRing.Factorization (z 360)
      val () = expectInt ("Ring.Factorization(360) 3 primes", List.length (#factors fac360), 3)
      val rf = MagmaRing.RealField 64
      val s2 = #sqrt rf (#fromInt rf (z 2))
      val () = Expect.that ("Ring.RealField sqrt(2)^2 contains 2",
        RB.containsInt (#mul rf (s2, s2), z 2))
      val cf = MagmaRing.ComplexField 64
      val iSq = #mul cf (#i cf, #i cf)
      val () = Expect.that ("Ring.ComplexField i^2 = -1",
        RB.containsInt (CB.re iSq, z ~1) andalso RB.containsInt (CB.im iSq, z 0))
      val gf16 = MagmaRing.GF (z 2, 4)
      val gfCtx = MagmaRing.FieldContext gf16
      val () = expectIntInf ("Ring.Characteristic(GF(16)) = 2", MagmaRing.Characteristic (#ring gfCtx), z 2)
      val pr = MagmaRing.PrimeRing (#ring gfCtx)
      val () = Expect.that ("Ring.PrimeRing(GF(16)) = Z/2Z",
        not (#isZeroChar pr) andalso Option.isSome (#modRing pr))
      val pe = MagmaRing.PrimitiveElement gf16
      val () = expectIntInf ("Ring.ElementOrder(primElt GF(16)) = 15",
        MagmaRing.ElementOrder (gf16, pe), z 15)
      val () = Expect.that ("Ring.ConwayPolynomial(2, 4) exists",
        Option.isSome (MagmaRing.ConwayPolynomial (z 2, 4)))

      (* H27: MagmaMat *)
      val mQ = MagmaMat.Matrix (qRows [[2, 1], [1, 3]])
      val () = expectRat ("Mat.Trace = 5", MagmaMat.Trace (#ring qCtx) mQ, q 5)
      val () = expectRat ("Mat.Determinant = 5", MagmaMat.Determinant qCtx mQ, q 5)
      val () = expectInt ("Mat.Rank = 2", MagmaMat.Rank qCtx mQ, 2)
      val invOpt = MagmaMat.Inverse qCtx mQ
      val () = Expect.that ("Mat.Inverse exists", Option.isSome invOpt)
      val prodId = MagmaMat.Mul (#ring qCtx) (mQ, Option.valOf invOpt)
      val () = Expect.that ("Mat.M * M^-1 = I", prodId = MagmaMat.IdentityMatrix (#ring qCtx) 2)
      val singQ = MagmaMat.Matrix (qRows [[1, 2], [2, 4]])
      val ech = MagmaMat.EchelonForm qCtx singQ
      val () = expectInt ("Mat.EchelonForm rank = 1", #rank ech, 1)
      val ker = MagmaMat.Nullspace qCtx singQ
      val () = expectInt ("Mat.Nullspace dim = 1", Vector.length ker, 1)
      val rhsQ = MagmaMat.Matrix (qRows [[5, 5]])
      val solOpt = MagmaMat.Solution qCtx (mQ, rhsQ)
      val () = Expect.that ("Mat.Solution exists", Option.isSome solOpt)
      val cpQ = MagmaMat.CharacteristicPolynomial qCtx mQ
      val mpQ = MagmaMat.MinimalPolynomial qCtx mQ
      val () = expectInt ("Mat.CharPoly deg = 2", Vector.length cpQ - 1, 2)
      val () = expectInt ("Mat.MinPoly deg = 2", Vector.length mpQ - 1, 2)
      val mZ = MagmaMat.IntMatrix (zRows [[2, 4], [0, 6]])
      val hnfZ = MagmaMat.IntHermiteForm mZ
      val snfZ = MagmaMat.IntSmithForm mZ
      val () = expectIntInf ("Mat.IntDeterminant = 12", MagmaMat.IntDeterminant mZ, z 12)
      val () = Expect.that ("Mat.IntSmithForm diag = [2, 6]", #d snfZ = zVec [2, 6])
      val () = expectIntInf ("Mat.IntHermiteForm det = 12", MagmaMat.IntDeterminant (#h hnfZ), z 12)
      val hnfEuc = MagmaMat.HermiteForm (MagmaRing.Integers ()) (zRows [[2, 4], [0, 6]])
      val snfEuc = MagmaMat.SmithForm (MagmaRing.Integers ()) (zRows [[2, 4], [0, 6]])
      val () = Expect.that ("Mat.HermiteForm Euclidean", Vector.length (#h hnfEuc) = 2)
      val () = Expect.that ("Mat.SmithForm Euclidean = [2, 6]", #d snfEuc = zVec [2, 6])

      (* H28: MagmaSMat *)
      val bdgS = MagmaSMat.DefaultBudget
      val smQ = MagmaSMat.SparseMatrix (#ring qCtx)
        {rows = 2, cols = 2, entries = [(0, 0, q 2), (0, 1, q 1), (1, 1, q 3)]}
      val () = expectInt ("SMat.NumberOfNonZeroEntries = 3", MagmaSMat.NumberOfNonZeroEntries smQ, 3)
      val () = expectRat ("SMat.Density = 3/4", MagmaSMat.Density smQ, qFrac (3, 4))
      val () = expectInt ("SMat.Rank = 2", MagmaSMat.Rank bdgS qCtx smQ, 2)
      val smEch = MagmaSMat.EchelonForm bdgS qCtx smQ
      val () = expectInt ("SMat.EchelonForm rank = 2", #rank smEch, 2)
      val smSol = MagmaSMat.Solution bdgS qCtx (smQ, qVec [2, 4])
      val () = Expect.that ("SMat.Solution = [1, 1]", smSol = SOME (qVec [1, 1]))
      val smZ = MagmaSMat.FromIntMat mZ
      val () = Expect.that ("SMat.SmithForm = [2, 6]", MagmaSMat.SmithForm bdgS smZ = [z 2, z 6])
      val smHnf = MagmaSMat.HermiteForm bdgS smZ
      val () = expectInt ("SMat.HermiteForm rows = 2", MagmaSMat.NumberOfRows smHnf, 2)
      val smSing = MagmaSMat.FromDense (#ring qCtx) singQ
      val smNull = MagmaSMat.Nullspace bdgS qCtx smSing
      val () = expectInt ("SMat.Nullspace rows = 1", MagmaSMat.NumberOfRows smNull, 1)
    in
      ()
    end

  (* ---- 4-8. MagmaModTupFld (H29), MagmaFldForms (H30), MagmaModRng (H59-H60),
               MagmaModCpx (H62), MagmaTenSpc (H63) ---- *)

  fun testSpacesFormsModulesComplexesTensors () =
    let
      val qCtx = MagmaRing.Rationals ()

      (* H29: MagmaModTupFld *)
      val v3 = MagmaModTupFld.VectorSpace (qCtx, 3)
      val u1 = MagmaModTupFld.Subspace (v3, [qVec [1, 0, 0], qVec [0, 1, 0]])
      val u2 = MagmaModTupFld.Subspace (v3, [qVec [0, 1, 0], qVec [0, 0, 1]])
      val () = expectInt ("ModTupFld.Dimension(V) = 3", MagmaModTupFld.Dimension v3, 3)
      val () = expectInt ("ModTupFld.Dimension(u1 meet u2) = 1",
        MagmaModTupFld.Dimension (MagmaModTupFld.Meet (u1, u2)), 1)
      val () = expectInt ("ModTupFld.Dimension(u1 + u2) = 3",
        MagmaModTupFld.Dimension (MagmaModTupFld.Sum (u1, u2)), 3)
      val cpl = MagmaModTupFld.Complement (v3, u1)
      val () = expectInt ("ModTupFld.Complement dim = 1", MagmaModTupFld.Dimension cpl, 1)
      val quoV = MagmaModTupFld.Quotient (v3, u1)
      val () = expectInt ("ModTupFld.Quotient dim = 1", MagmaModTupFld.Dimension (#quot quoV), 1)
      val homUV = MagmaModTupFld.Hom (u1, cpl)
      val () = expectInt ("ModTupFld.Hom dim = 2", MagmaModTupFld.Dimension (#space homUV), 2)
      val ipSp = MagmaModTupFld.InnerProductSpace (qCtx, MagmaMat.IdentityMatrix (#ring qCtx) 3)
      val orthU = MagmaModTupFld.OrthogonalComplement (ipSp, u1)
      val () = expectInt ("ModTupFld.OrthogonalComplement dim = 1", MagmaModTupFld.Dimension orthU, 1)

      (* H30: MagmaFldForms *)
      val sympMat = qRows [[0, 1], [~1, 0]]
      val symp = MagmaFldForms.SymplecticSpace (qCtx, sympMat)
      val () = Expect.that ("FldForms.Symplectic IsNondegenerate", MagmaFldForms.IsNondegenerate symp)
      val () = expectInt ("FldForms.Symplectic WittIndex = 1", MagmaFldForms.WittIndex symp, 1)
      val gf2 = RingCtx.gf2FiniteFieldCtx
      val qMat2 = Vector.fromList [Vector.fromList [false, true], Vector.fromList [false, false]]
      val qSp2 = MagmaFldForms.QuadraticSpaceFinite (gf2, qMat2)
      val () = Expect.that ("FldForms.ArfInvariant(xy) = SOME 0", MagmaFldForms.ArfInvariant qSp2 = SOME 0)
      val tf = MagmaFldForms.TransformForm qSp2
      val () = Expect.that ("FldForms.IsIsometry(I)",
        MagmaFldForms.IsIsometry (qSp2, MagmaMat.IdentityMatrix (#ring (#field gf2)) 2))
      val () = expectInt ("FldForms.TransformForm rows = 2", Vector.length (#transform tf), 2)

      (* H59-H60: MagmaModRng *)
      val relMat = MagmaMat.IntMatrix (zRows [[2, 0], [0, 6]])
      val modT = MagmaModRng.FromIntRelations (2, relMat)
      val () = Expect.that ("ModRng.Invariants = [2, 6]", MagmaModRng.Invariants modT = [z 2, z 6])
      val () = Expect.that ("ModRng.not IsFree", not (MagmaModRng.IsFree modT))
      val () = expectIntInf ("ModRng.ToAbelianGroup order = 12",
        AbelianGroup.order (MagmaModRng.ToAbelianGroup modT), z 12)
      val free2 = MagmaModRng.FreeZModule 2
      val () = Expect.that ("ModRng.FreeZModule IsFree", MagmaModRng.IsFree free2)
      val homEnd = MagmaModRng.Hom (modT, modT)
      val () = Expect.that ("ModRng.Hom(Z/2+Z/6, Z/2+Z/6) non-zero", not (MagmaModRng.IsZero (#module homEnd)))

      (* H62: MagmaModCpx *)
      val d1 = MagmaMat.IntMatrix (zRows [[2]])
      val cpxZ = MagmaModCpx.ComplexZ {low = 0, ranks = [1, 1], diffs = [d1]}
      val () = expectIntInf ("ModCpx.HomologyZ(0) = Z/2Z",
        AbelianGroup.order (MagmaModCpx.HomologyZ (cpxZ, 0)), z 2)
      val () = expectInt ("ModCpx.BettiNumberZ(0) = 0", MagmaModCpx.BettiNumberZ (cpxZ, 0), 0)
      val () = Expect.that ("ModCpx.not IsExactZ", not (MagmaModCpx.IsExactZ cpxZ))
      val () = expectInt ("ModCpx.EulerCharacteristicZ = 0", MagmaModCpx.EulerCharacteristicZ cpxZ, 0)
      val cpxQ = MagmaModCpx.Complex qCtx {low = 0, ranks = [1, 1], diffs = [qRows [[2]]]}
      val () = Expect.that ("ModCpx.Complex over Q is exact", MagmaModCpx.IsExact cpxQ)

      (* H63: MagmaTenSpc *)
      val f1 = qRows [[1, 0], [0, 1]]
      val f2 = qRows [[0, 1], [~1, 0]]
      val ten = MagmaTenSpc.TensorFromForms (qCtx, [f1, f2])
      val () = expectInt ("TenSpc.Valence = 3", MagmaTenSpc.Valence ten, 3)
      val () = Expect.that ("TenSpc.IsNondegenerate", MagmaTenSpc.IsNondegenerate ten)
      val cent = MagmaTenSpc.Centroid ten
      val () = Expect.that ("TenSpc.Centroid dim >= 1", #dim cent >= 1)
      val adj = MagmaTenSpc.AdjointAlgebra ten
      val () = Expect.that ("TenSpc.AdjointAlgebra dim >= 1", #dim adj >= 1)
      val der = MagmaTenSpc.DerivationAlgebra ten
      val () = Expect.that ("TenSpc.DerivationAlgebra dim >= 1", #dim der >= 1)
      val lnuc = MagmaTenSpc.LeftNucleus ten
      val () = Expect.that ("TenSpc.LeftNucleus dim >= 1", #dim lnuc >= 1)
      val cdec = MagmaTenSpc.CentralDecompositionRat ten
      val () = Expect.that ("TenSpc.CentralDecompositionRat non-empty", not (List.null (#summands cdec)))
    in
      ()
    end

  (* ---- 9-13. MagmaLat (H31), MagmaLatNF (H32), MagmaGLat (H33),
                MagmaQuadForm (H34), MagmaQuadBin (H35) ---- *)

  fun testLatticesAndQuadForms () =
    let
      (* H31: MagmaLat *)
      val e8 = MagmaLat.RootLattice LatticeExt.RootE8
      val () = expectInt ("Lat.E8 Rank = 8", MagmaLat.Rank e8, 8)
      val () = expectRat ("Lat.E8 Determinant = 1", MagmaLat.Determinant e8, q 1)
      val () = Expect.that ("Lat.E8 IsEven and IsUnimodular",
        MagmaLat.IsEven e8 andalso MagmaLat.IsUnimodular e8)
      val svE8 = MagmaLat.ShortestVectors e8
      val () = expectIntInf ("Lat.E8 ShortestVectors count = 240", #count svE8, z 240)
      val thE8 = MagmaLat.ThetaSeries (e8, 2)
      val () = expectIntInf ("Lat.E8 ThetaSeries a_2 = 240", Vector.sub (thE8, 2), z 240)
      val a2 = MagmaLat.RootLattice (LatticeExt.RootA 2)
      val vor = MagmaLat.VoronoiCell a2
      val () = expectInt ("Lat.A2 Voronoi relevant vectors = 6", List.length (#relevantVectors vor), 6)
      val autA2 = MagmaLat.AutomorphismGroup a2
      val () = expectIntInf ("Lat.A2 Aut order = 12", #order autA2, z 12)
      val massA2 = MagmaLat.Mass a2
      val () = expectRat ("Lat.A2 Mass = 1/12", massA2, qFrac (1, 12))
      val (isIsoA2, _) = MagmaLat.IsIsometric (a2, MagmaLat.LLL a2)
      val () = Expect.that ("Lat.A2 IsIsometric to LLL(A2)", isIsoA2)
      val () = Expect.that ("Lat.A2 IsSameGenus", MagmaLat.IsSameGenus (a2, a2))
      val genReps = MagmaLat.GenusRepresentatives MagmaLat.DefaultGenusOpts a2
      val () =
        (case genReps of
           MathError.Decided reps => expectInt ("Lat.A2 GenusRepresentatives = 1", List.length reps, 1)
         | MathError.Undetermined _ => Expect.that ("Lat.A2 GenusRepresentatives decided", false))
      val leech = MagmaLat.LeechLattice ()
      val () = expectInt ("Lat.Leech Rank = 24", MagmaLat.Rank leech, 24)
      val () = Expect.that ("Lat.Leech IsUnimodular", MagmaLat.IsUnimodular leech)
      val k12 = MagmaLat.CoxeterToddLattice ()
      val bw16 = MagmaLat.BarnesWallLattice ()
      val () = expectInt ("Lat.K12 Rank = 12", MagmaLat.Rank k12, 12)
      val () = expectInt ("Lat.BW16 Rank = 16", MagmaLat.Rank bw16, 16)

      (* H32: MagmaLatNF *)
      val p5 = IntPoly.fromDescCoeffs [z 1, z ~1, z ~1]
      val nf5 = Nf.init {poly = p5, prec = 64, partialMaxOrder = false}
      val nf0 = Nf.zero nf5
      val nf1 = Nf.one nf5
      val id2Nf = Vector.fromList [Vector.fromList [nf1, nf0], Vector.fromList [nf0, nf1]]
      val lnf = MagmaLatNF.FreeQuadraticLattice (nf5, id2Nf)
      val () = expectInt ("LatNF.Rank = 2", MagmaLatNF.Rank lnf, 2)
      val () = Expect.that ("LatNF.IsDefinite", MagmaLatNF.IsDefinite lnf)
      val () = Expect.that ("LatNF.IsUnimodular", MagmaLatNF.IsUnimodular lnf)
      val () = Expect.that ("LatNF.IsSameGenus self", MagmaLatNF.IsSameGenus (lnf, lnf))
      val (isoNf, _) = MagmaLatNF.IsIsometric (lnf, lnf)
      val () = Expect.that ("LatNF.IsIsometric self", isoNf)
      val () = expectIntInf ("LatNF.AutomorphismOrder(I_2 over Q(sqrt 5)) = 8",
        MagmaLatNF.AutomorphismOrder lnf, z 8)

      (* H33: MagmaGLat *)
      val rot90 = MagmaMat.IntMatrix (zRows [[0, ~1], [1, 0]])
      val refl = MagmaMat.IntMatrix (zRows [[1, 0], [0, ~1]])
      val gl = MagmaGLat.GLattice [rot90, refl]
      val () = expectInt ("GLat.Dimension = 2", MagmaGLat.Dimension gl, 2)
      val () =
        (case MagmaGLat.Order GroupBudget.default gl of
           MathError.Decided ord => expectIntInf ("GLat.Order(D_4) = 8", ord, z 8)
         | MathError.Undetermined _ => Expect.that ("GLat.Order decided", false))
      val () = expectInt ("GLat.SymmetricForms dim = 1", List.length (MagmaGLat.SymmetricForms gl), 1)
      val () =
        (case MagmaGLat.IsBravaisGroup GroupBudget.default gl of
           MathError.Decided b => Expect.that ("GLat.D_4 IsBravaisGroup", b)
         | MathError.Undetermined _ => Expect.that ("GLat.IsBravaisGroup decided", false))
      val maxSub2 = MagmaGLat.MaximalSublattices (z 2) gl
      val () = Expect.that ("GLat.MaximalSublattices(2) non-empty", not (List.null maxSub2))

      (* H34: MagmaQuadForm *)
      val qHyp = MagmaMat.RatMatrix (qRows [[1, 0], [0, ~1]])
      val qPos = MagmaMat.RatMatrix (qRows [[1, 0], [0, 1]])
      val () = Expect.that ("QuadForm.Signature(diag(1,-1)) = (1, 1)", MagmaQuadForm.Signature qHyp = (1, 1))
      val () = Expect.that ("QuadForm.IsIsotropic(diag(1,-1))", MagmaQuadForm.IsIsotropic qHyp)
      val () = Expect.that ("QuadForm.not IsIsotropic(diag(1,1))", not (MagmaQuadForm.IsIsotropic qPos))
      val () = expectInt ("QuadForm.WittIndex(diag(1,-1)) = 1", MagmaQuadForm.WittIndex qHyp, 1)
      val () = Expect.that ("QuadForm.IsIsometric self", MagmaQuadForm.IsIsometric (qPos, qPos))
      val () = Expect.that ("QuadForm.not IsIsometric pos vs hyp", not (MagmaQuadForm.IsIsometric (qPos, qHyp)))
      val () = expectInt ("QuadForm.HasseMinkowskiInvariant(I_2, 2) = 1",
        MagmaQuadForm.HasseMinkowskiInvariant (qPos, SOME (z 2)), 1)
      val gf2 = RingCtx.gf2FiniteFieldCtx
      val qMat2 = Vector.fromList [Vector.fromList [false, true], Vector.fromList [false, false]]
      val () = expectInt ("QuadForm.ArfInvariant(xy) = 0", MagmaQuadForm.ArfInvariant (gf2, qMat2), 0)

      (* H35: MagmaQuadBin *)
      val q23 = MagmaQuadBin.QuadraticForm (z 1, z 1, z 6)
      val () = expectIntInf ("QuadBin.Discriminant = -23", MagmaQuadBin.Discriminant q23, z ~23)
      val () = expectIntInf ("QuadBin.ClassNumber(-23) = 3", MagmaQuadBin.ClassNumber (z ~23), z 3)
      val cg23 = MagmaQuadBin.ClassGroup (z ~23)
      val () = expectIntInf ("QuadBin.ClassGroup(-23) order = 3", AbelianGroup.order (#group cg23), z 3)
      val f23 = Option.valOf (MagmaQuadBin.PrimeForm (z ~23, z 2))
      val f23Cubed = MagmaQuadBin.Power (f23, z 3)
      val () = Expect.that ("QuadBin.PrimeForm^3 = PrincipalForm",
        MagmaQuadBin.IsEquivalent (f23Cubed, MagmaQuadBin.PrincipalForm (z ~23)))
      val hc7 = MagmaQuadBin.HilbertClassPolynomial (z ~7)
      val () = expectIntInf ("QuadBin.HilbertClassPoly(-7) constant = 3375", Vector.sub (hc7, 0), z 3375)
    in
      ()
    end

  (* ---- 14-21. MagmaEnumComb (H157) through MagmaNetwork (H164) ---- *)

  fun testCombDesignHadamardGraphNetwork () =
    let
      (* H157: MagmaEnumComb *)
      val () = expectIntInf ("EnumComb.Factorial(6) = 720", MagmaEnumComb.Factorial 6, z 720)
      val () = expectIntInf ("EnumComb.Binomial(10,3) = 120", MagmaEnumComb.Binomial (z 10, 3), z 120)
      val () = expectIntInf ("EnumComb.Multinomial(5,[2,2,1]) = 30", MagmaEnumComb.Multinomial (5, [2, 2, 1]), z 30)
      val () = expectIntInf ("EnumComb.Fibonacci(10) = 55", MagmaEnumComb.Fibonacci 10, z 55)
      val () = expectIntInf ("EnumComb.StirlingFirst(4,2) = 11", MagmaEnumComb.StirlingFirst (4, 2), z 11)
      val () = expectIntInf ("EnumComb.StirlingSecond(4,2) = 7", MagmaEnumComb.StirlingSecond (4, 2), z 7)
      val () = expectIntInf ("EnumComb.Bell(5) = 52", MagmaEnumComb.Bell 5, z 52)
      val () = expectIntInf ("EnumComb.Catalan(4) = 14", MagmaEnumComb.Catalan 4, z 14)
      val () = expectIntInf ("EnumComb.EulerianNumber(4,1) = 11", MagmaEnumComb.EulerianNumber (4, 1), z 11)
      val () = expectIntInf ("EnumComb.NumberOfPartitions(10) = 42", MagmaEnumComb.NumberOfPartitions 10, z 42)
      val () = Expect.that ("EnumComb.ConjugatePartition([4,2,1]) = [3,2,1,1]",
        MagmaEnumComb.ConjugatePartition [4, 2, 1] = [3, 2, 1, 1])
      val () = expectIntInf ("EnumComb.NumberOfDerangements(4) = 9", MagmaEnumComb.NumberOfDerangements 4, z 9)

      (* H158: MagmaTableau *)
      val tab = MagmaTableau.Tableau [[1, 2, 4], [3, 5]]
      val () = Expect.that ("Tableau.IsStandard", MagmaTableau.IsStandard tab)
      val () = expectIntInf ("Tableau.NumberOfStandardTableaux([3,2]) = 5",
        MagmaTableau.NumberOfStandardTableaux [3, 2], z 5)
      val w = [3, 1, 4, 1, 5]
      val (pTab, qTab) = MagmaTableau.RSKCorrespondence w
      val () = Expect.that ("Tableau.RSK round-trip",
        MagmaTableau.InverseRSKCorrespondence (pTab, qTab) = w)
      val ev2 = MagmaTableau.Evacuation (MagmaTableau.Evacuation tab)
      val () = Expect.that ("Tableau.Evacuation involution", ev2 = tab)
      val skew = MagmaTableau.SkewTableau {inner = [1], rows = [[2, 3], [1, 4]]}
      val rect = MagmaTableau.Rectify skew
      val () = Expect.that ("Tableau.Rectify straight", MagmaTableau.IsStraight rect)

      (* H159: MagmaAlgSym *)
      val zCtx = MagmaRing.IntegerRing ()
      val s2 = MagmaAlgSym.SchurElement zCtx [2]
      val s1 = MagmaAlgSym.SchurElement zCtx [1]
      val prodS = MagmaAlgSym.Mul zCtx (s2, s1)
      val () = expectIntInf ("AlgSym.coeff(s_2*s_1, [2,1]) = 1",
        MagmaAlgSym.Coefficient zCtx (prodS, [2, 1]), z 1)
      val () = expectIntInf ("AlgSym.LR([2,1],[2],[1]) = 1",
        MagmaAlgSym.LittlewoodRichardsonTensor ([2, 1], [2], [1]), z 1)
      val () = expectIntInf ("AlgSym.Kostka([2,1],[1,1,1]) = 2",
        MagmaAlgSym.KostkaNumber ([2, 1], [1, 1, 1]), z 2)
      val () = expectIntInf ("AlgSym.InnerProduct(s_2, s_2) = 1",
        MagmaAlgSym.InnerProduct zCtx (s2, s2), z 1)
      val qRing = #ring (MagmaRing.Rationals ())
      val s2Q = MagmaAlgSym.SchurElement qRing [2]
      val pl = MagmaAlgSym.Plethysm qRing (s2Q, s2Q)
      val () = expectRat ("AlgSym.Plethysm s_2[s_2] coeff [4] = 1",
        MagmaAlgSym.Coefficient qRing (pl, [4]), q 1)

      (* H160: MagmaDesign *)
      val fano = MagmaDesign.ProjectivePlane 2
      val () = expectInt ("Design.Fano v = 7", MagmaDesign.NumberOfPoints fano, 7)
      val () = expectInt ("Design.Fano b = 7", MagmaDesign.NumberOfBlocks fano, 7)
      val () = Expect.that ("Design.Fano IsSymmetric and IsSteiner(2)",
        MagmaDesign.IsSymmetric fano andalso MagmaDesign.IsSteiner (fano, 2))
      val () = expectIntInf ("Design.Fano |Aut| = 168", #order (MagmaDesign.AutomorphismGroup fano), z 168)
      val (isoFano, _) = MagmaDesign.IsIsomorphic (fano, MagmaDesign.Dual fano)
      val () = Expect.that ("Design.Fano self-dual", isoFano)
      val ag22 = MagmaDesign.AffinePlane 2
      val () = Expect.that ("Design.AG(2,2) IsResolvable", MagmaDesign.IsResolvable ag22)

      (* H161: MagmaHadamard *)
      val h4 = MagmaHadamard.Sylvester 2
      val () = expectInt ("Hadamard.Sylvester(2) order = 4", MagmaHadamard.Order h4, 4)
      val () = Expect.that ("Hadamard.IsHadamard", MagmaHadamard.IsHadamard (MagmaHadamard.ToIntMatrix h4))
      val h8p = MagmaHadamard.PaleyI (z 7)
      val h8s = MagmaHadamard.Sylvester 3
      val () = Expect.that ("Hadamard.PaleyI(7) equiv Sylvester(3)",
        MagmaHadamard.IsHadamardEquivalent (h8p, h8s))
      val () = Expect.that ("Hadamard.Normalize is normalized",
        MagmaHadamard.IsNormalized (MagmaHadamard.HadamardNormalize h8p))
      val () = Expect.that ("Hadamard.Aut(H_4) order > 0",
        #order (MagmaHadamard.HadamardAutomorphismGroup h4) > z 0)

      (* H162: MagmaGraph *)
      val pet = MagmaGraph.PetersenGraph ()
      val () = expectInt ("Graph.Petersen Order = 10", MagmaGraph.Order pet, 10)
      val () = expectInt ("Graph.Petersen Edges = 15", MagmaGraph.NumberOfEdges pet, 15)
      val () = Expect.that ("Graph.Petersen SRG(10,3,0,1)",
        MagmaGraph.IsStronglyRegular pet = SOME {n = 10, k = 3, lambda = 0, mu = 1})
      val () = Expect.that ("Graph.Petersen Girth = 5", MagmaGraph.Girth pet = SOME 5)
      val () = expectIntInf ("Graph.Petersen |Aut| = 120", #order (MagmaGraph.AutomorphismGroup pet), z 120)
      val k4 = MagmaGraph.CompleteGraph 4
      val () = expectInt ("Graph.K4 ChromaticNumber = 4",
        MagmaGraph.ChromaticNumber GraphLimits.defaultLimits k4, 4)
      val () = expectInt ("Graph.K4 CliqueNumber = 4",
        MagmaGraph.CliqueNumber GraphLimits.defaultLimits k4, 4)
      val () = expectInt ("Graph.K4 ChromaticPolynomial deg = 4",
        IntPoly.degree (MagmaGraph.ChromaticPolynomial k4), 4)

      (* H163: MagmaMultiGraph *)
      val mg = MagmaMultiGraph.MultiGraph (4, [(1, 2), (1, 2), (2, 3), (3, 4), (4, 1)])
      val () = expectInt ("MultiGraph.Vertices = 4", MagmaMultiGraph.NumberOfVertices mg, 4)
      val () = expectInt ("MultiGraph.Edges = 5", MagmaMultiGraph.NumberOfEdges mg, 5)
      val () = expectInt ("MultiGraph.EdgeMultiplicity(1,2) = 2",
        MagmaMultiGraph.EdgeMultiplicity (mg, 1, 2), 2)
      val () = expectInt ("MultiGraph.UnderlyingGraph edges = 4",
        MagmaGraph.NumberOfEdges (MagmaMultiGraph.UnderlyingGraph mg), 4)
      val () = Expect.that ("MultiGraph.IsPlanar", MagmaMultiGraph.IsPlanar mg)

      (* H164: MagmaNetwork *)
      val net = MagmaNetwork.Network (4, [
        {src = 1, dst = 2, capacity = z 10},
        {src = 1, dst = 3, capacity = z 5},
        {src = 2, dst = 3, capacity = z 15},
        {src = 2, dst = 4, capacity = z 5},
        {src = 3, dst = 4, capacity = z 10}
      ])
      val mf = MagmaNetwork.MaximumFlow (net, 1, 4)
      val mc = MagmaNetwork.MinimumCut (net, 1, 4)
      val () = expectIntInf ("Network.MaximumFlow = 15", #maxFlow mf, z 15)
      val () = expectIntInf ("Network.MaxFlow = MinCut", #cutCapacity mc, #maxFlow mf)
      val () = Expect.that ("Network.IsFeasibleFlow",
        MagmaNetwork.IsFeasibleFlow (net, 1, 4, #edgeFlows mf))
      val () = expectInt ("Network.EdgeDisjointPaths = 2",
        List.length (MagmaNetwork.EdgeDisjointPaths (net, 1, 4)), 2)
    in
      ()
    end

  (* ---- 22-30. MagmaCodeFld (H165) through MagmaLP (H173) ---- *)

  fun testCodesLfsrAndLP () =
    let
      val cBdg = MagmaCodeFld.Strict16MiBBudget
      val gf2 = MagmaRing.GFPrime (z 2)

      (* H165: MagmaCodeFld *)
      val ham = MagmaCodeFld.HammingCode (gf2, 3)
      val () = expectInt ("CodeFld.Hamming Length = 7", MagmaCodeFld.Length ham, 7)
      val () = expectInt ("CodeFld.Hamming Dimension = 4", MagmaCodeFld.Dimension ham, 4)
      val () =
        (case MagmaCodeFld.MinimumWeight cBdg ham of
           MathError.Decided res => expectInt ("CodeFld.Hamming d = 3", #distance res, 3)
         | MathError.Undetermined _ => Expect.that ("CodeFld.Hamming d decided", false))
      val () = Expect.that ("CodeFld.Dual(Hamming) = Simplex",
        MagmaCodeFld.Equal (MagmaCodeFld.Dual ham, MagmaCodeFld.SimplexCode (gf2, 3)))
      val wd = MagmaCodeFld.WeightDistribution cBdg ham
      val dualWd = MagmaCodeFld.MacWilliamsTransform
        {q = z 2, length = 7, card = z 16, weightDist = wd}
      val () = Expect.that ("CodeFld.MacWilliams matches dual weight dist",
        dualWd = MagmaCodeFld.WeightDistribution cBdg (MagmaCodeFld.Dual ham))
      val () = expectIntInf ("CodeFld.Hamming |Aut| = 168",
        #order (MagmaCodeFld.AutomorphismGroup cBdg ham), z 168)
      val g24 = MagmaCodeFld.GolayCodeBinary24 ()
      val () = Expect.that ("CodeFld.Golay24 IsSelfDual", MagmaCodeFld.IsSelfDual g24)
      val bklc = MagmaCodeFld.BKLC NONE (z 2, 7, 4)
      val () = expectInt ("CodeFld.BKLC(2,7,4) dMin = 3", #dMin bklc, 3)

      (* H166: MagmaCodeAlG *)
      val herm = MagmaCodeAlG.HermitianCode (2, 3)
      val () = expectInt ("CodeAlG.Hermitian(2,3) Length = 8", MagmaCodeAlG.Length herm, 8)
      val () = expectInt ("CodeAlG.Hermitian(2,3) Genus = 1", MagmaCodeAlG.Genus herm, 1)
      val () = expectInt ("CodeAlG.Hermitian(2,3) Dimension = 3", MagmaCodeAlG.Dimension herm, 3)
      val () = expectInt ("CodeAlG.Hermitian(2,3) d* = 5", MagmaCodeAlG.DesignedMinimumDistance herm, 5)
      val hermDual = MagmaCodeAlG.Dual herm
      val () = Expect.that ("CodeAlG.Dual matches LinCode.dual",
        MagmaCodeFld.Equal (MagmaCodeAlG.ToLinearCode hermDual,
                            MagmaCodeFld.Dual (MagmaCodeAlG.ToLinearCode herm)))

      (* H167: MagmaCodeLDPC *)
      val ldpc = MagmaCodeLDPC.FromTriplets {
        rows = 3, cols = 7,
        ones = [(0, 0), (0, 2), (0, 4), (0, 6),
                (1, 1), (1, 2), (1, 5), (1, 6),
                (2, 3), (2, 4), (2, 5), (2, 6)]
      }
      val () = expectInt ("CodeLDPC.Length = 7", MagmaCodeLDPC.Length ldpc, 7)
      val () = expectInt ("CodeLDPC.NumberOfChecks = 3", MagmaCodeLDPC.NumberOfChecks ldpc, 3)
      val () = expectRat ("CodeLDPC.LDPCDensity = 12/21", MagmaCodeLDPC.LDPCDensity ldpc, qFrac (12, 21))
      val rxBits = Vector.fromList [true, false, false, false, false, false, false]
      val llrs = MagmaCodeLDPC.BSCLlrs {crossover = 0.05, received = rxBits}
      val bpRes = MagmaCodeLDPC.LDPCDecode cBdg (ldpc, llrs)
      val () = Expect.that ("CodeLDPC.LDPCDecode converged to 0",
        #converged bpRes andalso #syndromeWeight bpRes = 0)

      (* H168: MagmaCodeRng *)
      val z6 = MagmaRing.IntegerRingMod (z 6)
      val rc6 = MagmaCodeRng.LinearCodeZn (z6, MagmaMat.IntMatrix (zRows [[1, 2, 3]]))
      val () = expectIntInf ("CodeRng.Cardinality over Z/6Z = 6", MagmaCodeRng.Cardinality rc6, z 6)
      val rc6Dual = MagmaCodeRng.Dual rc6
      val () = Expect.that ("CodeRng.VerifyMacWilliamsComplete",
        MagmaCodeRng.VerifyMacWilliamsComplete cBdg (rc6, rc6Dual))

      (* H169: MagmaCodeZ4 *)
      val octa = MagmaCodeZ4.Octacode ()
      val () = expectInt ("CodeZ4.Octacode Length = 8", MagmaCodeZ4.Length octa, 8)
      val () = Expect.that ("CodeZ4.Octacode Z4Type = (4, 0)", MagmaCodeZ4.Z4Type octa = (4, 0))
      val () = Expect.that ("CodeZ4.Octacode IsSelfDual", MagmaCodeZ4.IsSelfDual octa)
      val () = Expect.that ("CodeZ4.Octacode nonlinear Gray image", not (MagmaCodeZ4.HasLinearGrayMapImage octa))
      val () = expectInt ("CodeZ4.Octacode MinimumLeeWeight = 6", MagmaCodeZ4.MinimumLeeWeight cBdg octa, 6)
      val vZ4 = Vector.fromList [0, 1, 2, 3]
      val () = Expect.that ("CodeZ4.GrayMap round-trip",
        MagmaCodeZ4.GrayInverse (MagmaCodeZ4.GrayMap vZ4) = vZ4)

      (* H170: MagmaCodeAdd *)
      val gf4 = MagmaRing.GF (z 2, 2)
      val w4 = FF.gen gf4
      val o4 = FF.one gf4
      val addC = MagmaCodeAdd.AdditiveCode {
        extField = gf4,
        baseField = gf2,
        length = 2,
        gens = [Vector.fromList [o4, w4], Vector.fromList [w4, o4]]
      }
      val () = expectInt ("CodeAdd.ExtensionDegree = 2", MagmaCodeAdd.ExtensionDegree addC, 2)
      val () = expectInt ("CodeAdd.KDimension = 2", MagmaCodeAdd.KDimension addC, 2)
      val () = expectInt ("CodeAdd.TraceDual KDimension = 2",
        MagmaCodeAdd.KDimension (MagmaCodeAdd.TraceDual addC), 2)
      val () = expectInt ("CodeAdd.SymplecticDual KDimension = 2",
        MagmaCodeAdd.KDimension (MagmaCodeAdd.SymplecticDual addC), 2)

      (* H171: MagmaQECC *)
      val q5 = MagmaQECC.FiveQubitCode ()
      val () = expectInt ("QECC.FiveQubit Length = 5", MagmaQECC.Length q5, 5)
      val () = expectInt ("QECC.FiveQubit Dimension = 1", MagmaQECC.Dimension q5, 1)
      val () =
        (case MagmaQECC.MinimumWeight cBdg q5 of
           MathError.Decided res =>
             Expect.that ("QECC.FiveQubit d = 3 and pure", #distance res = 3 andalso #isPure res)
         | MathError.Undetermined _ => Expect.that ("QECC.FiveQubit d decided", false))
      val steane = MagmaQECC.SteaneCode ()
      val () = Expect.that ("QECC.Steane IsCSS", MagmaQECC.IsCSS steane)
      val () = expectInt ("QECC.QuantumSingletonBound(5, 1) = 3", MagmaQECC.QuantumSingletonBound (5, 1), 3)
      val () = expectInt ("QECC.BKQC(2, 5, 1) dMin = 3", #dMin (MagmaQECC.BKQC (z 2, 5, 1)), 3)

      (* H172: MagmaPseudoRandom *)
      val lfsr3 = MagmaPseudoRandom.InitBits
        (Vector.fromList [true, true, false, true], Vector.fromList [true, false, false])
      val () = expectIntInf ("PseudoRandom.Period(1+x+x^3) = 7", MagmaPseudoRandom.Period lfsr3, z 7)
      val bits7 = MagmaPseudoRandom.LFSRSequenceBits (lfsr3, 7)
      val bm = MagmaPseudoRandom.BerlekampMasseyBits bits7
      val () = expectInt ("PseudoRandom.BerlekampMassey L = 3", #linearComplexity bm, 3)
      val () = expectInt ("PseudoRandom.AutoCorrelation shift 0 = 7",
        MagmaPseudoRandom.AutoCorrelation (bits7, 0), 7)
      val () = expectInt ("PseudoRandom.AutoCorrelation shift 1 = -1",
        MagmaPseudoRandom.AutoCorrelation (bits7, 1), ~1)
      val () = Expect.that ("PseudoRandom.SHA1Hex(\"abc\")",
        MagmaPseudoRandom.SHA1Hex "abc" = "a9993e364706816aba3e25717850c26c9cd0d89d")

      (* H173: MagmaLP *)
      val lp0 = MagmaLP.LPProcess 2
      val lp1 = MagmaLP.AddConstraints (lp0, [
        (qVec [1, 1], LpBridge.Le, q 4),
        (qVec [2, 1], LpBridge.Le, q 5)
      ])
      val lp2 = MagmaLP.SetObjectiveFunction (lp1, qVec [3, 2])
      val solMax = MagmaLP.MaximalSolution lp2
      val () = Expect.that ("LP.MaximalSolution Optimal", #status solMax = LpBridge.Optimal)
      val () = Expect.that ("LP.MaximalSolution obj = 9", #objective solMax = SOME (q 9))
      val () = Expect.that ("LP.MaximalSolution has dualPrices", Option.isSome (#dualPrices solMax))
      val lpInt = MagmaLP.AddConstraint (MagmaLP.LPProcess 2, qVec [2, 2], LpBridge.Le, q 5)
      val lpInt2 = MagmaLP.SetObjectiveFunction (lpInt, qVec [1, 1])
      val solInt = MagmaLP.MaximalIntegerSolution lpInt2
      val () = Expect.that ("LP.MaximalIntegerSolution obj = 2", #objective solInt = SOME (q 2))
      val sol01 = MagmaLP.MaximalZeroOneSolution lpInt2
      val () = Expect.that ("LP.MaximalZeroOneSolution obj = 2", #objective sol01 = SOME (q 2))
    in
      ()
    end

  val tests =
    Test.describe "compat/magma/discrete"
      [Test.it "ring-mat-smat-H18-H22-H26-H28" testRingMatSMat,
       Test.it "spaces-forms-modules-complexes-tensors-H29-H30-H59-H63" testSpacesFormsModulesComplexesTensors,
       Test.it "lattices-quadforms-H31-H35" testLatticesAndQuadForms,
       Test.it "comb-design-hadamard-graph-network-H157-H164" testCombDesignHadamardGraphNetwork,
       Test.it "codes-lfsr-lp-H165-H173" testCodesLfsrAndLP]
end

structure DiscreteCompatTestMain =
  Main (struct val name = "compat/magma/discrete" val tests = DiscreteCompatTest.tests end)
val () = DiscreteCompatTestMain.main ()
