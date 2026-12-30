(* libraries: test/unit collections rational random digest simplex fd graph graph/exact math/algebra sparse/exact math/realinf math/nt math/poly math/padic math/linalg math/group math/ncalg math/rep math/lie math/commalg math/funfield math/nf math/topology math/polytope math/scheme math/csa math/curve math/modform math/comb math/code *)
(* Pillar 9 Milestone P9.M3 deterministic -O2 --count benchmark suite across
 * all Magma-parity mathematical pillars (docs/plans/math/magma/compat-oracle.md).
 *
 * Runs representative, self-verifying computational workloads across Pillars
 * 1-8 inside a 16 MiB fixed heap (--heap-limit 16777216), prints a clean
 * deterministic benchmark summary table (workload + verified invariant), and
 * checks every exact mathematical invariant under `test/unit`.
 *)
structure MagmaBench =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure RC = RingCtx
  structure FF = FiniteField
  structure IP = IntPoly
  structure RP = RatPoly
  structure PC = PolyCtx
  structure MP = MPoly
  structure GC = GroebnerCtx
  structure IM = IntMat
  structure RM = RatMat

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)
  fun zVec (xs : int list) : IntInf.int vector = Vector.fromList (List.map z xs)

  fun intMatRows (rows : int list list) : IM.t =
    IM.fromRows (Vector.fromList (List.map zVec rows))

  fun descIntPoly (cs : int list) : IP.t =
    IP.fromDescCoeffs (List.map z cs)

  fun ratPolyFromInts (cs : int list) : R.t PC.poly =
    PC.normalize (#ring RC.ratFieldCtx) (Vector.fromList (List.map R.fromInt cs))

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun sortInts (xs : int list) : int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if x <= y then x :: y :: ys else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun printRow (pillar : string, workload : string, invariant : string) : unit =
    print ("| " ^ padR (12, pillar) ^ " | " ^ padR (42, workload) ^ " | " ^ invariant ^ " |\n")

  (* ---- Pillar 1 (`group`): BSGS Schreier-Sims on M_12 & PSL_3(F_4) ---- *)

  fun benchPillar1Group () : unit =
    let
      val bdg = GroupBudget.strict16MiB
      val m12Db = Option.valOf (GroupDb.atlasSimpleGroup bdg "M12")
      val m12 = PermGroup.fromGens bdg (PermGroup.degree m12Db, PermGroup.generators m12Db)
      val psl34Db = Option.valOf (GroupDb.atlasSimpleGroup bdg "PSL(3, 4)")
      val psl34 = PermGroup.fromGens bdg (PermGroup.degree psl34Db, PermGroup.generators psl34Db)
      val ordM12 = PermGroup.order m12
      val ordPsl34 = PermGroup.order psl34
      val degM12 = PermGroup.degree m12
      val degPsl34 = PermGroup.degree psl34
      val transM12 = PermGroup.transitivity m12
      val primPsl34 = PermGroup.isPrimitive psl34
    in
      Expect.eq Int.toString ("P1 M12 degree = 12", 12, fn () => degM12);
      Expect.eq IntInf.toString ("P1 |M12| = 95040", z 95040, fn () => ordM12);
      Expect.eq Int.toString ("P1 M12 transitivity = 5", 5, fn () => transM12);
      Expect.eq Int.toString ("P1 PSL(3,4) degree = 21", 21, fn () => degPsl34);
      Expect.eq IntInf.toString ("P1 |PSL(3,4)| = 20160", z 20160, fn () => ordPsl34);
      Expect.that ("P1 PSL(3,4) isPrimitive", primPsl34);
      printRow ("P1 group", "BSGS M_12 + PSL_3(F_4)",
        "|M_12|=" ^ IntInf.toString ordM12 ^ " (5-trans), |PSL_3(4)|=" ^ IntInf.toString ordPsl34)
    end

  (* ---- Pillar 2 (`rep`/`ncalg`): CharTable A_6 + CliffordAlg + FpAlg Bergman GB ---- *)

  fun benchPillar2RepNcalg () : unit =
    let
      val qCtx = RC.ratFieldCtx
      val bdg : NcalgBudget.t = {
        math = MathBudget.strict16MiB,
        maxAlgDim = 64,
        maxGbDegree = 10,
        maxGbPolys = 64,
        maxGbOverlaps = 512,
        maxResolutionDeg = 6,
        maxCliffordDim = 8,
        maxGroupOrder = 512
      }
      (* Dixon-Schneider ordinary character table of A_6 (order 360) *)
      val a6Gens = [
        Perm.fromCycles (6, [[1, 2, 3]]),
        Perm.fromCycles (6, [[2, 3, 4, 5, 6]])
      ]
      val tblA6 = CharTable.fromPermGroupGens bdg a6Gens
      val degsA6 = CharTable.degrees tblA6

      (* Clifford algebra Cl_{0,3}(Q) of dim 8 *)
      val cl3 = CliffordAlg.fromDiagonal bdg (qCtx, Vector.fromList [R.fromInt ~1, R.fromInt ~1, R.fromInt ~1])
      val cent3 = CliffordAlg.center cl3
      val rep3 = CliffordAlg.regularMatrixRep cl3

      (* Bergman non-commutative Groebner basis for <x*y*x - y> in Q<x, y> *)
      val fa = FpAlg.freeAlgebra (qCtx, Vector.fromList ["x", "y"], FpAlg.DegLex)
      val xF = FpAlg.var (fa, 0)
      val yF = FpAlg.var (fa, 1)
      val rel = FpAlg.sub (fa, FpAlg.mul (fa, FpAlg.mul (fa, xF, yF), xF), yF)
      val alg =
        case FpAlg.fpAlgebra bdg (fa, [rel]) of
          MathError.Decided a => a
        | MathError.Undetermined {reason, ...} => Expect.fail ("P2 FpAlg undetermined: " ^ reason)
      val gb = FpAlg.fpBasis alg
      val hs = FpAlg.hilbertSeries bdg (alg, 6)
    in
      Expect.eq IntInf.toString ("P2 |A_6| = 360", z 360, fn () => CharTable.groupOrder tblA6);
      Expect.eq Int.toString ("P2 A_6 classes = 7", 7, fn () => CharTable.numClasses tblA6);
      Expect.that ("P2 A_6 orthogonality", CharTable.verifyOrthogonality tblA6);
      Expect.that ("P2 A_6 degrees [(1,1),(5,2),(8,2),(9,1),(10,1)]",
        degsA6 = [(1, 1), (5, 2), (8, 2), (9, 1), (10, 1)]);
      Expect.eq Int.toString ("P2 Cl_{0,3} dim = 8", 8, fn () => CliffordAlg.dim cl3);
      Expect.eq Int.toString ("P2 Cl_{0,3} center dim = 2", 2, fn () => #dim cent3);
      Expect.that ("P2 Cl_{0,3} regularMatrixRep faithful", #isFaithful rep3 andalso #repDim rep3 = 8);
      Expect.eq Int.toString ("P2 FpAlg <xyx-y> GB size = 2", 2, fn () => List.length gb);
      Expect.that ("P2 FpAlg isGroebnerBasis", FpAlg.isGroebnerBasis (fa, gb));
      Expect.that ("P2 FpAlg Hilbert dims [1,2,4,6,8,10,12]",
        Vector.foldr (op ::) [] (#dims hs) = [1, 2, 4, 6, 8, 10, 12]);
      printRow ("P2 rep/ncalg", "CharTable(A_6) + Cl_{0,3} + FpAlg GB",
        "k(A_6)=7, dim(Cl)=8, |GB|=2")
    end

  (* ---- Pillar 3 (`lie`): RootSys E_8 + LieReps F_4 26x26 + GroupOfLieType G_2(F_3) ---- *)

  fun benchPillar3Lie () : unit =
    let
      val bdg = LieBudget.strict16MiB
      val e8 = RootSys.fromName bdg "E8"
      val nRootsE8 = RootSys.numRoots e8
      val nPosE8 = RootSys.numPosRoots e8

      val f4 = RootDatum.fromName bdg ("F4", RootDatum.SC)
      val w26 = zVec [0, 0, 0, 1]
      val dim26 = LieReps.weylDimension (f4, w26)
      val tpF4 =
        case LieReps.tensorProductWeights bdg (f4, w26, w26) of
          MathError.Decided d => d
        | MathError.Undetermined {reason, ...} => Expect.fail ("P3 F4 26x26 undetermined: " ^ reason)
      val tpDim = LieReps.decompDim tpF4

      val f3 = FF.init (z 3, 1)
      val ff3 = FF.finiteFieldCtx f3
      val gG2F3 = GroupOfLieType.overFiniteField bdg (RootDatum.fromName bdg ("G2", RootDatum.Adjoint), ff3)
      val ordG2F3 = GroupOfLieType.orderFinite (gG2F3, z 3)
      val g0 = GroupOfLieType.rootSubgroupElt (gG2F3, 0, FF.ofInt (f3, z 1))
      val g1 = GroupOfLieType.rootSubgroupElt (gG2F3, 1, FF.ofInt (f3, z 2))
      val w1 = GroupOfLieType.weylElt (gG2F3, Vector.fromList [1, 2, 1])
      val prodA = GroupOfLieType.mul bdg (gG2F3, GroupOfLieType.mul bdg (gG2F3, g0, g1), w1)
      val prodB = GroupOfLieType.mul bdg (gG2F3, g0, GroupOfLieType.mul bdg (gG2F3, g1, w1))
      val prodInv = GroupOfLieType.inv bdg (gG2F3, prodA)
      val prodCheck = GroupOfLieType.mul bdg (gG2F3, prodA, prodInv)
    in
      Expect.eq Int.toString ("P3 E_8 numRoots = 240", 240, fn () => nRootsE8);
      Expect.eq Int.toString ("P3 E_8 numPosRoots = 120", 120, fn () => nPosE8);
      Expect.eq IntInf.toString ("P3 F_4 V(w4) dim = 26", z 26, fn () => dim26);
      Expect.eq IntInf.toString ("P3 F_4 26 x 26 dim = 676", z 676, fn () => tpDim);
      Expect.eq Int.toString ("P3 F_4 26 x 26 summands = 5", 5, fn () => List.length (#summands tpF4));
      Expect.eq IntInf.toString ("P3 |G_2(F_3)| = 4245696", z 4245696, fn () => ordG2F3);
      Expect.that ("P3 G_2(F_3) Bruhat associativity", GroupOfLieType.equal (gG2F3, prodA, prodB));
      Expect.that ("P3 G_2(F_3) Bruhat inverse", GroupOfLieType.isIdentity (gG2F3, prodCheck));
      printRow ("P3 lie", "RootSys(E_8) + F_4 26(x)26 + G_2(F_3)",
        "|Phi(E_8)|=240, 26^2=676 (5 irr), |G_2(3)|=4245696")
    end

  (* ---- Pillar 4 (`commalg`): F4 Katsura-4/Cyclic-4 + GTZ Primary Decomp + Bertin C_4 ---- *)

  fun benchPillar4CommAlg () : unit =
    let
      val bdg = CommAlgBudget.strict16MiB
      val qCtx = RC.ratFieldCtx
      val qR = #ring qCtx
      val ff32003 = FF.finiteFieldCtx (FF.init (z 32003, 1))
      val f32003 = #field ff32003
      val r32003 = #ring f32003

      fun pFF (r : GC.ring, terms : (int * int list) list) =
        GC.fromTerms r32003 (r,
          List.map (fn (c, es) => (#fromInt r32003 (z c), Vector.fromList es)) terms)

      val sp4 : MP.ring_spec = {vars = Vector.fromList ["x", "y", "z", "w"]}
      val r4dp : GC.ring = {spec = sp4, order = GC.GrevLex}
      val cyc4 = [
        pFF (r4dp, [(1,[1,0,0,0]), (1,[0,1,0,0]), (1,[0,0,1,0]), (1,[0,0,0,1])]),
        pFF (r4dp, [(1,[1,1,0,0]), (1,[0,1,1,0]), (1,[0,0,1,1]), (1,[1,0,0,1])]),
        pFF (r4dp, [(1,[1,1,1,0]), (1,[0,1,1,1]), (1,[1,0,1,1]), (1,[1,1,0,1])]),
        pFF (r4dp, [(1,[1,1,1,1]), (~1,[0,0,0,0])])
      ]
      val stCyc4 =
        case F4.groebnerFiniteField bdg F4.defaultOptions ff32003 (r4dp, cyc4) of
          MathError.Decided st => st
        | MathError.Undetermined {reason, ...} => Expect.fail ("P4 F4 Cyclic-4 undetermined: " ^ reason)

      val sp5 : MP.ring_spec = {vars = Vector.fromList ["x0", "x1", "x2", "x3", "x4"]}
      val r5dp : GC.ring = {spec = sp5, order = GC.GrevLex}
      val kat4 = [
        pFF (r5dp, [(1,[1,0,0,0,0]), (2,[0,1,0,0,0]), (2,[0,0,1,0,0]), (2,[0,0,0,1,0]), (2,[0,0,0,0,1]), (~1,[0,0,0,0,0])]),
        pFF (r5dp, [(1,[2,0,0,0,0]), (2,[0,2,0,0,0]), (2,[0,0,2,0,0]), (2,[0,0,0,2,0]), (2,[0,0,0,0,2]), (~1,[1,0,0,0,0])]),
        pFF (r5dp, [(2,[1,1,0,0,0]), (2,[0,1,1,0,0]), (2,[0,0,1,1,0]), (2,[0,0,0,1,1]), (~1,[0,1,0,0,0])]),
        pFF (r5dp, [(1,[0,2,0,0,0]), (2,[1,0,1,0,0]), (2,[0,1,0,1,0]), (2,[0,0,1,0,1]), (~1,[0,0,1,0,0])]),
        pFF (r5dp, [(2,[0,1,1,0,0]), (2,[1,0,0,1,0]), (2,[0,1,0,0,1]), (~1,[0,0,0,1,0])])
      ]
      val stKat4 =
        case F4.groebnerFiniteField bdg F4.defaultOptions ff32003 (r5dp, kat4) of
          MathError.Decided st => st
        | MathError.Undetermined {reason, ...} => Expect.fail ("P4 F4 Katsura-4 undetermined: " ^ reason)

      val kat4Vdim =
        case Fglm.quotientBasis (#basis stKat4) of
          SOME bs => List.length bs
        | NONE => ~1

      (* GTZ primary decomposition of <x^2 + 1, y^2 + 1> over Q *)
      fun factorUniQ (p : R.t PC.poly) : R.t * (R.t PC.poly * int) list =
        let
          val (lc, facs) = PolyFactor.factorRatPoly (RP.fromCoeffs p)
        in
          (lc, List.map (fn (f, e) => (RP.toCoeffs f, e)) facs)
        end
      val sp2 : MP.ring_spec = {vars = Vector.fromList ["x", "y"]}
      val r2dp : GC.ring = {spec = sp2, order = GC.GrevLex}
      fun mpQ2 terms = MP.fromTerms qR (sp2, List.map (fn (c, es) => (R.fromInt c, Vector.fromList es)) terms)
      val idZ = PolyIdeal.fromGens qCtx (r2dp, [mpQ2 [(1,[2,0]), (1,[0,0])], mpQ2 [(1,[0,2]), (1,[0,0])]])
      val comps =
        case PolyIdeal.primaryDecomposition bdg qCtx factorUniQ idZ of
          MathError.Decided cs => cs
        | MathError.Undetermined {reason, ...} => Expect.fail ("P4 GTZ undetermined: " ^ reason)

      (* Bertin (1967) non-Cohen-Macaulay modular invariant ring C_4 on F_2[x,y,z,w] *)
      val f2Ctx = #field RC.gf2FiniteFieldCtx
      val irBertin = InvarRing.init (f2Ctx, sp4, InvarRing.PermGroup [Perm.fromCycles (4, [[1, 2, 3, 4]])])
      val bertPrims =
        case InvarRing.primaryInvariants bdg irBertin of
          MathError.Decided ps => ps
        | MathError.Undetermined {reason, ...} => Expect.fail ("P4 Bertin primaries undetermined: " ^ reason)
      val bertHir =
        case InvarRing.secondaryInvariants bdg (irBertin, bertPrims) of
          MathError.Decided h => h
        | MathError.Undetermined {reason, ...} => Expect.fail ("P4 Bertin secondaries undetermined: " ^ reason)
    in
      Expect.eq Int.toString ("P4 F4 Cyclic-4 F_32003 GB size = 7", 7, fn () => List.length (#basis stCyc4));
      Expect.eq Int.toString ("P4 F4 Katsura-4 F_32003 GB size = 13", 13, fn () => List.length (#basis stKat4));
      Expect.eq Int.toString ("P4 F4 Katsura-4 F_32003 vdim = 16", 16, fn () => kat4Vdim);
      Expect.eq Int.toString ("P4 GTZ <x^2+1, y^2+1> components = 2", 2, fn () => List.length comps);
      Expect.that ("P4 Bertin C_4/F_2 primary degs [1,2,2,4]",
        sortInts (List.map MP.totalDegree bertPrims) = [1, 2, 2, 4]);
      Expect.that ("P4 Bertin C_4/F_2 non-Cohen-Macaulay", not (#isCohenMacaulay bertHir));
      printRow ("P4 commalg", "F4(Cyc4,Kat4)/F_32003 + GTZ + Bertin C_4",
        "|GB|=(7,13), vdim=16, GTZ=2, Bertin CM=false")
    end

  (* ---- Pillar 5 (`funfield`/`nf`): Hess Riemann-Roch Hermitian/F_9 + GaloisFk deg-8 ---- *)

  fun benchPillar5FunFieldNf () : unit =
    let
      val f9 = FF.init (z 3, 2)
      val f9Ff = FF.finiteFieldCtx f9
      val f9R = #ring (#field f9Ff)
      fun ffPoly9 cs =
        PC.normalize f9R (Vector.fromList (List.map (fn k => FF.ofInt (f9, z k)) cs))
      (* Hermitian curve y^3 + y = x^4 over F_9: g = 3, K_F = 4 * P_oo *)
      val defHerm = Vector.fromList [ffPoly9 [0, 0, 0, 0, 2], ffPoly9 [1], Vector.fromList [], ffPoly9 [1]]
      val herm = AlgFunField.createFiniteFieldPoly (FunFieldBudget.strict16MiB, f9Ff, defHerm,
        {xName = "x", yName = "y"})
      val gHerm = AlgFunField.genus herm
      val pInf = List.hd (Places.infinitePlaces herm)
      val gaps = RiemannRoch.gapNumbers pInf
      val rr4 = RiemannRoch.riemannRochSpace (Divisor.scale (4, Divisor.fromPlace pInf))

      (* Degree-8 Fieker-Kluners Galois groups: 8T37 = PSL_2(7) and 8T5 = Q_8 *)
      val gBdg = GaloisFk.defaultBudget
      val gPsl27 = GaloisFk.galoisGroupQ gBdg (descIntPoly [1, ~4, 7, ~7, 7, ~7, 7, 5, 1])
      val gQ8 = GaloisFk.galoisGroupQ gBdg (descIntPoly [1, 0, ~12, 0, 36, 0, ~36, 0, 9])
    in
      Expect.eq Int.toString ("P5 Hermitian/F_9 genus = 3", 3, fn () => gHerm);
      Expect.that ("P5 Hermitian/F_9 gaps(P_oo) = [1, 2, 5]", gaps = [1, 2, 5]);
      Expect.eq Int.toString ("P5 Hermitian/F_9 dim L(4*P_oo) = 3", 3, fn () => #dim rr4);
      Expect.eq IntInf.toString ("P5 GaloisFk 8T37 order = 168", z 168, fn () => GaloisFk.order gPsl27);
      Expect.that ("P5 GaloisFk 8T37 id = SOME (8, 37)", GaloisFk.transitiveId gPsl27 = SOME (8, 37));
      Expect.eq IntInf.toString ("P5 GaloisFk 8T5 order = 8", z 8, fn () => GaloisFk.order gQ8);
      Expect.that ("P5 GaloisFk 8T5 id = SOME (8, 5)", GaloisFk.transitiveId gQ8 = SOME (8, 5));
      printRow ("P5 ff/nf", "Hess RR(Herm/F_9) + GaloisFk(8T37, 8T5)",
        "g=3, l(4P)=3, Gal=(8T37:168, 8T5:8)")
    end

  (* ---- Pillar 6 (`topology`/`polytope`/`scheme`): Ehrhart + ToricVar + Neurohr RiemannSurf ---- *)

  fun benchPillar6Geom () : unit =
    let
      val sBdg = SchemeBudget.strict16MiB
      (* Topology: RP^2 torsion H_1 = Z/2 *)
      val h1Rp2 = SimplicialCpx.homologyZ (SimplicialCpx.realProjectivePlane, 1)

      (* Reflexive 3D polytope P^3 (k = 1) Ehrhart + h*-vector *)
      val refl3 = Polytope.reflexivePolytope3D 1
      val hStar3 = Polytope.hStarVectorWithBudget PolytopeBudget.strict16MiB refl3
      val vol3 = Polytope.normalizedVolume refl3

      (* ToricVar from reflexive 2D polygon #1 (P^2): smooth, Fano, h^0(-K) = 10 *)
      val refl2 = Polytope.reflexivePolygon 1
      val nV = List.length (Polytope.vertices refl2)
      val tv = ToricVar.fromFanoPolytope (refl2, Vector.tabulate (nV, fn i => "x" ^ Int.toString i))
      val h0AntiK = ToricVar.riemannRochDim sBdg (ToricVar.anticanonicalDivisor tv)

      (* Neurohr certified genus-2 Riemann surface y^2 = x^5 - 1 at 28 bits *)
      val rs = RiemannSurf.fromHyperelliptic sBdg {
        poly = RP.fromCoeffs (Vector.fromList (List.map R.fromInt [~1, 0, 0, 0, 0, 1])),
        prec = 28
      }
      val hb = RiemannSurf.homologyBasis rs
      val pm = RiemannSurf.periodMatrices rs
      val rels = RiemannSurf.verifyRiemannRelations rs
    in
      Expect.that ("P6 RP^2 H_1 = Z/2", AbelianGroup.invariants h1Rp2 = [z 2]);
      Expect.that ("P6 refl3D(1) isReflexive", Polytope.isReflexive refl3);
      Expect.that ("P6 refl3D(1) h*-vector length = 4", Vector.length hStar3 = 4);
      Expect.that ("P6 refl3D(1) normalizedVolume > 0", R.> (vol3, R.zero));
      Expect.that ("P6 ToricVar P^2 smooth & Fano", ToricVar.isSmooth tv andalso ToricVar.isFano sBdg tv);
      Expect.eq Int.toString ("P6 ToricVar P^2 h^0(-K) = 10", 10, fn () => h0AntiK);
      Expect.eq Int.toString ("P6 RiemannSurf y^2=x^5-1 genus = 2", 2, fn () => RiemannSurf.genus rs);
      Expect.that ("P6 RiemannSurf symplectic homology", RiemannSurf.verifySymplecticBasis hb);
      Expect.that ("P6 RiemannSurf periods Certified", #rigor pm = MathError.Certified);
      Expect.that ("P6 RiemannSurf Riemann relations",
        #isSymmetric rels = RB.SurelyTrue andalso #isImPositiveDefinite rels = RB.SurelyTrue);
      printRow ("P6 geom", "Refl3D Ehrhart + Toric + RiemannSurf(g=2)",
        "vol=" ^ R.toString vol3 ^ ", h^0=10, g=2 Certified")
    end

  (* ---- Pillar 7 (`curve`/`modform`): Chabauty-Coleman + HilbertMF p_31 + AlgMF disc 121 ---- *)

  fun benchPillar7Arith () : unit =
    let
      val ratCtx = RC.ratFieldCtx
      (* Genus-2 rank-1 Chabauty-Coleman on y^2 = x^5 + x^3 + 1 at p = 7 *)
      val c3233 : R.t Hyperell.curve = {p = ratPolyFromInts [1, 0, 0, 1, 0, 1], q = ratPolyFromInts []}
      val gen3233 = JacHyp.fromPoint ratCtx (c3233, Hyperell.Affine (R.zero, R.one))
      val cc = JacHyp.chabautyColeman (c3233, gen3233, SOME (z 7), SOME 10)

      (* HilbertMF over Q(sqrt(5)) at level p_31 (LMFDB 2.2.5.1-31.1-a) *)
      val f5Nf = Nf.init {poly = QuadField.poly (z 5), prec = 64, partialMaxOrder = false}
      val delta31 = Nf.algToBasis (f5Nf, RP.fromCoeffs (Vector.fromList [R.fromInt 9, R.fromInt 16]))
      val p31 = Ideal.hnf (f5Nf, [delta31])
      val sp31 = HilbertMF.hilbertSpace {
        field = f5Nf, level = p31, weight = [2, 2], budget = MathBudget.strict16MiB
      }
      val p4 = Ideal.fromPrime (f5Nf, List.hd (Ideal.primeDec (f5Nf, z 2, NONE)))
      val p5 = Ideal.fromPrime (f5Nf, List.hd (Ideal.primeDec (f5Nf, z 5, NONE)))
      val t4 = HilbertMF.heckeOperator (sp31, p4)
      val t5 = HilbertMF.heckeOperator (sp31, p5)
      val nfs31 = HilbertMF.newformDecomposition (sp31, [p4, p5])

      (* AlgMF on quaternary even lattice of disc 121 (3 genus classes) *)
      val g121 = intMatRows [
        [2, 1, 0, 0],
        [1, 6, 0, 0],
        [0, 0, 2, 1],
        [0, 0, 1, 6]
      ]
      val sp121 =
        case AlgMF.orthogonalSpace {gram = g121, weight = 0, character = NONE, budget = MathBudget.strict16MiB} of
          MathError.Decided s => s
        | MathError.Undetermined {reason, ...} => Expect.fail ("P7 AlgMF disc 121 undetermined: " ^ reason)
      val t121_2 = AlgMF.heckeOperator (sp121, z 2)
      val t121_3 = AlgMF.heckeOperator (sp121, z 3)
    in
      Expect.eq Int.toString ("P7 Chabauty-Coleman #C(Q) = 5", 5, fn () => List.length (#points cc));
      Expect.that ("P7 Chabauty-Coleman proven", #proven cc andalso #bound cc = 5);
      Expect.eq Int.toString ("P7 HilbertMF p_31 cuspidalDim = 1", 1, fn () => HilbertMF.cuspidalDimension sp31);
      Expect.eq R.toString ("P7 HilbertMF p_31 mass = 8/15", q (8, 15), fn () => HilbertMF.mass sp31);
      Expect.that ("P7 HilbertMF T_p4 * T_p5 = T_p5 * T_p4", RM.mul (t4, t5) = RM.mul (t5, t4));
      Expect.eq Int.toString ("P7 HilbertMF p_31 1 newform", 1, fn () => List.length nfs31);
      Expect.eq Int.toString ("P7 AlgMF disc 121 genusSize = 3", 3, fn () => AlgMF.genusSize sp121);
      Expect.eq R.toString ("P7 AlgMF disc 121 mass = 25/288", q (25, 288), fn () => AlgMF.mass sp121);
      Expect.that ("P7 AlgMF T_2, T_3 self-adjoint & commute",
        AlgMF.isSelfAdjoint (sp121, t121_2)
        andalso AlgMF.isSelfAdjoint (sp121, t121_3)
        andalso RM.mul (t121_2, t121_3) = RM.mul (t121_3, t121_2));
      printRow ("P7 arith", "Chabauty + HilbertMF(p_31) + AlgMF(121)",
        "#C(Q)=5, dim(S_2)=1, |gen(121)|=3")
    end

  (* ---- Pillar 8 (`linalg`/`comb`/`code`): Leech/K12/Voronoi D_4 + SymFn + Golay G_24 & BCH ---- *)

  fun benchPillar8Discrete () : unit =
    let
      (* Lattices: Leech Lambda_24, Coxeter-Todd K_12, Voronoi D_4 *)
      val leech = LatticeExt.leechLattice ()
      val k12 = LatticeExt.coxeterToddK12 ()
      val d4Vor = LatticeExt.voronoiCell (LatticeExt.rootLattice (LatticeExt.RootD 4))

      (* Symmetric functions: LR rule & plethysm *)
      val zCtx = RC.intRingCtx
      val qCtx = RC.ratFieldCtx
      val s21Z = SymFn.basisElem zCtx (SymFn.Schur, [2, 1])
      val prod21 = SymFn.mul zCtx (s21Z, s21Z)
      val c321 = SymFn.coeff zCtx (prod21, [3, 2, 1])
      val s21Q = SymFn.basisElem (#ring qCtx) (SymFn.Schur, [2, 1])
      val s2Q = SymFn.basisElem (#ring qCtx) (SymFn.Schur, [2])
      val pleth = SymFn.plethysm (#ring qCtx) (s21Q, s2Q)
      val expPleth = SymFn.fromTerms (#ring qCtx) (SymFn.Schur,
        [([5, 1], R.one), ([4, 2], R.one), ([3, 2, 1], R.one)])

      (* Coding theory: Brouwer-Zimmermann on Golay G_24 [24, 12, 8] & BCH [15, 7, 5] *)
      val cBdg = CodeBudget.strict16MiB
      val g24 = LinCode.binaryGolay24 ()
      val d24 =
        case LinCode.minimumWeight cBdg g24 of
          MathError.Decided {distance, witness = SOME w} =>
            if LinCode.member (g24, w) andalso LinCode.hammingWeight w = distance then distance
            else Expect.fail "P8 G_24 invalid min-weight witness"
        | _ => Expect.fail "P8 G_24 minimumWeight failed"
      val w24 = LinCode.weightDistribution cBdg g24
      val mw24 = LinCode.macWilliams {q = z 2, length = 24, card = LinCode.cardinality g24, weightDist = w24}

      val f2 = FF.init (z 2, 1)
      val bch15 = LinCode.bchCode {field = f2, length = 15, delta = 5, b = 1}
      val dBch15 =
        case LinCode.minimumWeight cBdg bch15 of
          MathError.Decided {distance, witness = SOME w} =>
            if LinCode.member (bch15, w) andalso LinCode.hammingWeight w = distance then distance
            else Expect.fail "P8 BCH15 invalid min-weight witness"
        | _ => Expect.fail "P8 BCH15 minimumWeight failed"
    in
      Expect.that ("P8 Leech rank=24, even, unimodular",
        LatticeExt.rank leech = 24 andalso LatticeExt.isEven leech andalso LatticeExt.isUnimodular leech);
      Expect.that ("P8 K_12 rank=12, disc=729",
        LatticeExt.rank k12 = 12 andalso LatticeExt.discriminant k12 = R.fromInt 729);
      Expect.eq Int.toString ("P8 Voronoi D_4 relevant = 24", 24, fn () => List.length (#relevantVectors d4Vor));
      Expect.eq Int.toString ("P8 Voronoi D_4 vertices = 24", 24, fn () => List.length (#vertices d4Vor));
      Expect.eq R.toString ("P8 Voronoi D_4 coveringRadiusSq = 1", R.one, fn () => #coveringRadiusSq d4Vor);
      Expect.eq IntInf.toString ("P8 SymFn LR c^[3,2,1]_{[2,1],[2,1]} = 2", z 2, fn () => c321);
      Expect.that ("P8 SymFn plethysm s_[2,1][s_[2]]", SymFn.equal (#ring qCtx) (pleth, expPleth));
      Expect.eq Int.toString ("P8 G_24 min weight = 8", 8, fn () => d24);
      Expect.that ("P8 G_24 MacWilliams self-dual", mw24 = w24);
      Expect.eq Int.toString ("P8 BCH [15,7,5] k = 7", 7, fn () => LinCode.dimension bch15);
      Expect.eq Int.toString ("P8 BCH [15,7,5] d = 5", 5, fn () => dBch15);
      printRow ("P8 discrete", "Leech/K12/Vor(D_4) + SymFn + G_24/BCH15",
        "L24 det=1, d(G_24)=8, d(BCH15)=5")
    end

  fun printHeader () : unit = (
    print "Magma-Parity Mathematical Benchmark Suite (Deterministic -O2 --count)\n";
    print ("| " ^ padR (12, "Pillar") ^ " | " ^ padR (42, "Workload") ^ " | Verified Invariants |\n");
    print ("|" ^ CharVector.tabulate (14, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (44, fn _ => #"-")
           ^ "|---------------------------------------------------|\n")
  )

  val tests =
    Test.describe "math/magma_bench" [
      Test.it "header" printHeader,
      Test.it "p1/group-bsgs-m12-psl34" benchPillar1Group,
      Test.it "p2/rep-ncalg-chartable-clifford-fpalg" benchPillar2RepNcalg,
      Test.it "p3/lie-e8-f4-g2f3" benchPillar3Lie,
      Test.it "p4/commalg-f4-gtz-bertin" benchPillar4CommAlg,
      Test.it "p5/funfield-nf-hermitian-galois8" benchPillar5FunFieldNf,
      Test.it "p6/geom-ehrhart-toric-riemannsurf" benchPillar6Geom,
      Test.it "p7/arith-chabauty-hilbert-algmf" benchPillar7Arith,
      Test.it "p8/discrete-leech-symfn-golay-bch" benchPillar8Discrete
    ]
end

structure MagmaBenchMain =
  Main (struct val name = "math/magma_bench" val tests = MagmaBench.tests end)

val () = MagmaBenchMain.main ()
