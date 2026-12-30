(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/padic math/linalg sparse/exact math/group math/ncalg math/rep compat/magma/rep *)
(* End-to-end acceptance suite exercising ALL 5 typed Magma V2.30 compatibility
   facades in `lib/compat/magma/rep` (covering every exported intrinsic):
   1. MagmaModAlg      (H99)
   2. MagmaChtr        (H100)
   3. MagmaRepSym      (H101)
   4. MagmaModPGalRep  (H102)
   5. MagmaGrpRep      (H103)

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure RepCompatTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure MC = MatCtx
  structure PC = PolyCtx
  structure E = MathError

  val strictBdg : MagmaModAlg.budget = {
    math = MathBudget.strict16MiB,
    maxAlgDim = 64,
    maxGbDegree = 10,
    maxGbPolys = 64,
    maxGbOverlaps = 256,
    maxResolutionDeg = 6,
    maxCliffordDim = 8,
    maxGroupOrder = 120
  }

  val grpBdg : GroupBudget.t = GroupBudget.strict16MiB

  val qCtx : R.t RC.field_ctx = RC.ratFieldCtx
  val qRing : R.t RC.ring_ctx = #ring qCtx
  val f2FF : bool RC.finite_field_ctx = RC.gf2FiniteFieldCtx
  val f2Ctx : bool RC.field_ctx = #field f2FF
  val f3Field : FF.field = FF.init (IntInf.fromInt 3, 1)
  val f3FF : FF.elt RC.finite_field_ctx = FF.finiteFieldCtx f3Field
  val f3Ctx : FF.elt RC.field_ctx = #field f3FF
  val f5Field : FF.field = FF.init (IntInf.fromInt 5, 1)
  val f5FF : FF.elt RC.finite_field_ctx = FF.finiteFieldCtx f5Field
  val f5Ctx : FF.elt RC.field_ctx = #field f5FF

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun qi (n : int) : R.t = R.fromInt n
  fun rEq (a : R.t, b : R.t) : bool = #equal qRing (a, b)
  fun f5i (n : int) : FF.elt = FF.ofInt (f5Field, z n)

  fun ratVec (xs : int list) : R.t vector = Vector.fromList (List.map qi xs)
  fun ratMat (rows : int list list) : R.t MC.mat = Vector.fromList (List.map ratVec rows)
  fun f5Vec (xs : int list) : FF.elt vector = Vector.fromList (List.map f5i xs)
  fun f5Mat (rows : int list list) : FF.elt MC.mat = Vector.fromList (List.map f5Vec rows)

  fun sortInts (xs : int list) : int list = ListSort.sort Int.compare xs

  fun sortPairs (xs : (int * int) list) : (int * int) list =
    ListSort.sort
      (fn ((a1, b1), (a2, b2)) =>
        case Int.compare (a1, a2) of
          EQUAL => Int.compare (b1, b2)
        | c => c)
      xs

  fun expectInt (label : string, actual : int, expected : int) : unit =
    Expect.eq Int.toString (label, expected, fn () => actual)

  fun expectIntInf (label : string, actual : IntInf.int, expected : IntInf.int) : unit =
    Expect.eq IntInf.toString (label, expected, fn () => actual)

  fun factorRatPoly (p : R.t PC.poly) : (R.t PC.poly * int) list =
    let val (_, fs) = PolyFactor.factorRatPoly (RatPoly.fromCoeffs p) in
      List.map (fn (f, e) => (RatPoly.toCoeffs f, e)) fs
    end

  val s3Gens : Perm.t list = [
    Perm.fromCycles (3, [[1, 2]]),
    Perm.fromCycles (3, [[1, 2, 3]])
  ]

  val s4Gens : Perm.t list = [
    Perm.fromCycles (4, [[1, 2]]),
    Perm.fromCycles (4, [[1, 2, 3, 4]])
  ]

  (* ---- 1. MagmaModAlg (H99) ---- *)
  fun testMagmaModAlg () : unit =
    let
      (* Non-group algebra RModule with nilpotent Jordan block *)
      val rMod = MagmaModAlg.RModule (qCtx, 2, [ratMat [[0, 1], [0, 0]]])
      (* Group modules over Q and F_5 *)
      val stdQ = MagmaModAlg.GModule (qCtx, 2, [
        ratMat [[0, 1], [1, 0]],
        ratMat [[0, 1], [~1, ~1]]
      ])
      val permQ = MagmaModAlg.PermutationModule (qCtx, 3, s3Gens)
      val permF5 = MagmaModAlg.PermutationModule (f5Ctx, 3, s3Gens)
      val stdF5 = MagmaModAlg.GModule (f5Ctx, 2, [
        f5Mat [[0, 1], [1, 0]],
        f5Mat [[0, 1], [~1, ~1]]
      ])
      val c3F2 = MagmaModAlg.GModule (f2Ctx, 2, [
        Vector.fromList [
          Vector.fromList [false, true],
          Vector.fromList [true, true]
        ]
      ])
      val c3RegF3 = MagmaModAlg.PermutationModule (f3Ctx, 3, [Perm.fromCycles (3, [[1, 2, 3]])])

      (* Submodule and QuotientModule *)
      val (subTriv, subBasis) = MagmaModAlg.Submodule (permQ, ratMat [[1, 1, 1]])
      val trivSubspace = ModAlg.spinSubspace (permQ, ratMat [[1, 1, 1]])
      val (quotStd, projMat) = MagmaModAlg.QuotientModule (permQ, trivSubspace)

      (* DirectSum, Dual, TensorProduct, ExteriorPower, SymmetricPower *)
      val ds = MagmaModAlg.DirectSum [subTriv, stdQ]
      val dualStd = MagmaModAlg.Dual stdQ
      val tens = MagmaModAlg.TensorProduct (stdQ, stdQ)
      val ext2 = MagmaModAlg.ExteriorPower strictBdg (stdQ, 2)
      val sym2 = MagmaModAlg.SymmetricPower strictBdg (stdQ, 2)

      (* AHom, GHom, EndomorphismAlgebra *)
      val aHomR = MagmaModAlg.AHom strictBdg (rMod, rMod)
      val gHomPerm = MagmaModAlg.GHom strictBdg (permQ, ds)
      val (endoBasis, endoTables) = MagmaModAlg.EndomorphismAlgebra strictBdg permQ

      (* MeatAxe suite over F_5, F_2, F_3 *)
      val rng0 = Random.fromSeed 0w20261230
      val (splitOpt, provSplit, rng1) = MagmaModAlg.Meataxe strictBdg f5FF E.LasVegas (rng0, permF5)
      val (irrStd, rng2) = MagmaModAlg.IsIrreducible strictBdg f5FF E.LasVegas (rng1, stdF5)
      val (absStd, degStd, _, rng3) = MagmaModAlg.IsAbsolutelyIrreducible strictBdg f5FF (rng2, stdF5)
      val (absC3, degC3, endoGenC3, rng4) = MagmaModAlg.IsAbsolutelyIrreducible strictBdg f2FF (rng3, c3F2)
      val (consts, rng5) = MagmaModAlg.Constituents strictBdg f5FF (rng4, permF5)
      val (cfs, rng6) = MagmaModAlg.CompositionFactors strictBdg f5FF (rng5, permF5)
      val (csFactors, csBasis, rng7) = MagmaModAlg.CompositionSeries strictBdg f5FF (rng6, permF5)
      val (latDec, rng8) = MagmaModAlg.SubmoduleLattice strictBdg f3FF (rng7, c3RegF3)
      val (summands, ksBasis, rng9) = MagmaModAlg.IndecomposableSummands strictBdg f5FF (rng8, permF5)
      val (isIsoTrue, isoMatOpt, _) =
        MagmaModAlg.IsIsomorphic strictBdg f5FF (rng9, permF5,
          ModAlg.changeBasis (permF5, f5Mat [[1, 1, 0], [0, 1, 1], [0, 0, 1]]))
    in
      expectInt ("MagmaModAlg.RModule dim", MagmaModAlg.Dimension rMod, 2);
      expectInt ("MagmaModAlg.ActionGenerators count", List.length (MagmaModAlg.ActionGenerators permQ), 2);
      expectInt ("MagmaModAlg.Submodule triv dim", MagmaModAlg.Dimension subTriv, 1);
      expectInt ("MagmaModAlg.Submodule basis rows", Vector.length subBasis, 1);
      expectInt ("MagmaModAlg.QuotientModule std dim", MagmaModAlg.Dimension quotStd, 2);
      expectInt ("MagmaModAlg.QuotientModule proj rows", Vector.length projMat, 3);
      expectInt ("MagmaModAlg.DirectSum dim", MagmaModAlg.Dimension ds, 3);
      expectInt ("MagmaModAlg.Dual dim", MagmaModAlg.Dimension dualStd, 2);
      expectInt ("MagmaModAlg.TensorProduct dim", MagmaModAlg.Dimension tens, 4);
      expectInt ("MagmaModAlg.ExteriorPower dim", MagmaModAlg.Dimension ext2, 1);
      expectInt ("MagmaModAlg.SymmetricPower dim", MagmaModAlg.Dimension sym2, 3);
      expectInt ("MagmaModAlg.AHom Jordan block dim", List.length aHomR, 2);
      expectInt ("MagmaModAlg.GHom perm->ds dim", List.length gHomPerm, 2);
      expectInt ("MagmaModAlg.EndomorphismAlgebra basis dim", List.length endoBasis, 2);
      expectInt ("MagmaModAlg.EndomorphismAlgebra mulTables len", Vector.length endoTables, 2);
      Expect.that ("MagmaModAlg.Meataxe splits permF5 with Proven",
        Option.isSome splitOpt andalso provSplit = E.Proven);
      Expect.that ("MagmaModAlg.IsIrreducible stdF5 Proven true",
        #value irrStd andalso #provenance irrStd = E.Proven);
      Expect.that ("MagmaModAlg.IsAbsolutelyIrreducible stdF5 and c3F2",
        absStd andalso degStd = 1 andalso
        not absC3 andalso degC3 = 2 andalso Option.isSome endoGenC3);
      Expect.that ("MagmaModAlg.Constituents dims [1,2]",
        sortInts (List.map MagmaModAlg.Dimension consts) = [1, 2]);
      Expect.that ("MagmaModAlg.CompositionFactors [(1,1),(2,1)]",
        sortPairs (List.map (fn (m, mult) => (MagmaModAlg.Dimension m, mult)) cfs) = [(1, 1), (2, 1)]);
      Expect.that ("MagmaModAlg.CompositionSeries dims and invertible basis",
        sortInts (List.map MagmaModAlg.Dimension csFactors) = [1, 2] andalso
        Option.isSome (MC.invOpt f5Ctx csBasis));
      Expect.that ("MagmaModAlg.SubmoduleLattice C3/F3 has 4 nodes",
        case latDec of
          E.Decided nodes => Vector.length nodes = 4
        | E.Undetermined _ => false);
      Expect.that ("MagmaModAlg.IndecomposableSummands dims [1,2] and invertible basis",
        sortInts (List.map MagmaModAlg.Dimension summands) = [1, 2] andalso
        Option.isSome (MC.invOpt f5Ctx ksBasis));
      Expect.that ("MagmaModAlg.IsIsomorphic true with invertible witness",
        isIsoTrue andalso
        (case isoMatOpt of
           SOME m => Option.isSome (MC.invOpt f5Ctx m)
         | NONE => false))
    end

  (* ---- 2. MagmaChtr (H100) ---- *)
  fun testMagmaChtr () : unit =
    let
      val c3Gens = [Perm.fromCycles (3, [[1, 2, 3]])]
      val tblC3 = MagmaChtr.CharacterTable strictBdg (Perm.groupCtx 3, c3Gens)
      val tblS3 = MagmaChtr.CharacterTablePerm strictBdg s3Gens
      val irS3 = MagmaChtr.Irreducibles tblS3
      val irC3 = MagmaChtr.Irreducibles tblC3
      val degsS3 = MagmaChtr.CharacterDegrees tblS3

      (* Identify trivial (deg 1, all 1s), sign (deg 1), and standard (deg 2) characters of S_3 *)
      val stdIdx =
        let
          fun find i =
            if rEq (CharTable.degree (Vector.sub (irS3, i)), qi 2) then i
            else find (i + 1)
        in
          find 0
        end
      val stdChi = Vector.sub (irS3, stdIdx)
      val tensStd = MagmaChtr.TensorProduct (stdChi, stdChi)
      val ipStdStd = MagmaChtr.InnerProduct (tblS3, stdChi, stdChi)
      val decTens = MagmaChtr.Decomposition (tblS3, tensStd)
      val sym2Std = MagmaChtr.Symmetrization (tblS3, stdChi, [2])
      val indStd = MagmaChtr.Indicator (tblS3, stdChi)
      val kerStd = MagmaChtr.Kernel (tblS3, stdChi)
      val cenStd = MagmaChtr.Centre (tblS3, stdChi)
      val detStd = MagmaChtr.Determinant (tblS3, stdChi)

      (* Non-trivial Galois conjugate on C_3 (omega <-> omega^2 via k = 2) *)
      val c3NonTriv =
        let
          fun find i =
            if not (CharTable.charEqual (Vector.sub (irC3, i), CharTable.trivialChar tblC3)) then
              Vector.sub (irC3, i)
            else find (i + 1)
        in
          find 0
        end
      val galC3 = MagmaChtr.GaloisConjugate (tblC3, c3NonTriv, 2)

      (* PermutationCharacter, Induction, Restriction *)
      val permChi = MagmaChtr.PermutationCharacter (tblS3, fn p =>
        let
          fun countFixed (i, acc) =
            if i > 3 then acc
            else countFixed (i + 1, if Perm.apply (p, i) = i then acc + 1 else acc)
        in
          countFixed (1, 0)
        end)
      val indTriv = MagmaChtr.Induction (tblC3, tblS3, fn p => p, CharTable.trivialChar tblC3)
      val resStd = MagmaChtr.Restriction (tblS3, tblC3, fn p => p, stdChi)

      (* Brauer table at p = 2, DecompositionMatrix, CartanMatrix, Blocks *)
      val (btS3_2, _) = MagmaChtr.BrauerCharacterTable strictBdg (tblS3, z 2, Random.fromSeed 0w4242)
      val dMat = MagmaChtr.DecompositionMatrix btS3_2
      val cMat = MagmaChtr.CartanMatrix btS3_2
      val blks = MagmaChtr.Blocks btS3_2

      (* SchurIndex and RationalCharacterTable on Q_8 (which has Schur index 2!) *)
      val q8Gens = [
        Perm.fromCycles (8, [[1, 2, 3, 4], [5, 6, 7, 8]]),
        Perm.fromCycles (8, [[1, 5, 3, 7], [2, 8, 4, 6]])
      ]
      val tblQ8 = MagmaChtr.CharacterTablePerm strictBdg q8Gens
      val irQ8 = MagmaChtr.Irreducibles tblQ8
      val q8Deg2Idx =
        let
          fun find i =
            if rEq (CharTable.degree (Vector.sub (irQ8, i)), qi 2) then i
            else find (i + 1)
        in
          find 0
        end
      val (schurQ, localIdxs, realIdx) = MagmaChtr.SchurIndex strictBdg (tblQ8, q8Deg2Idx)
      val (ratIrreds, ratSchurs, ratOrbits) = MagmaChtr.RationalCharacterTable strictBdg tblQ8
    in
      expectInt ("MagmaChtr.Irreducibles S_3 count", Vector.length irS3, 3);
      Expect.that ("MagmaChtr.CharacterDegrees S_3 = [(1,2),(2,1)]", degsS3 = [(1, 2), (2, 1)]);
      Expect.that ("MagmaChtr.InnerProduct <std,std> = 1", CharTable.cycEqual (ipStdStd, CharTable.cycOne));
      Expect.that ("MagmaChtr.IsIrreducible std true and tens false",
        MagmaChtr.IsIrreducible (tblS3, stdChi) andalso not (MagmaChtr.IsIrreducible (tblS3, tensStd)));
      Expect.that ("MagmaChtr.Decomposition std*std has 3 components of mult 1",
        List.length decTens = 3 andalso List.all (fn (_, m) => m = z 1) decTens);
      Expect.that ("MagmaChtr.Symmetrization [2] degree = 3",
        rEq (CharTable.degree sym2Std, qi 3));
      expectInt ("MagmaChtr.Indicator std S_3 = 1", indStd, 1);
      Expect.that ("MagmaChtr.Kernel and Centre of faithful std = [0]",
        kerStd = [0] andalso cenStd = [0]);
      Expect.that ("MagmaChtr.Determinant std is non-trivial linear char",
        MagmaChtr.IsIrreducible (tblS3, detStd) andalso
        rEq (CharTable.degree detStd, qi 1) andalso
        not (CharTable.charEqual (detStd, CharTable.trivialChar tblS3)));
      Expect.that ("MagmaChtr.GaloisConjugate on C_3 swaps complex characters",
        MagmaChtr.IsIrreducible (tblC3, galC3) andalso
        not (CharTable.charEqual (galC3, c3NonTriv)));
      Expect.that ("MagmaChtr.PermutationCharacter S_3 norm = 2",
        rEq (CharTable.norm (tblS3, permChi), qi 2));
      Expect.that ("MagmaChtr.Induction C_3->S_3 deg 2 and Restriction norm 2",
        rEq (CharTable.degree indTriv, qi 2) andalso
        rEq (CharTable.norm (tblC3, resStd), qi 2));
      Expect.that ("MagmaChtr.BrauerCharacterTable S_3 p=2 Cartan = D^T*D and 2 blocks",
        IntMat.mul (IntMat.transpose dMat, dMat) = cMat andalso List.length blks = 2);
      Expect.that ("MagmaChtr.SchurIndex Q_8 faithful = 2, realIndex = 2",
        schurQ = 2 andalso realIdx = 2 andalso not (List.null localIdxs));
      Expect.that ("MagmaChtr.RationalCharacterTable Q_8 has 5 rational irreps",
        Vector.length ratIrreds = 5 andalso Vector.length ratSchurs = 5 andalso Vector.length ratOrbits = 5)
    end

  (* ---- 3. MagmaRepSym (H101) ---- *)
  fun testMagmaRepSym () : unit =
    let
      val deg32 = MagmaRepSym.SymmetricCharacterDegree [3, 2]
      val tabs31 = MagmaRepSym.StandardTableaux strictBdg [3, 1]
      val chi32_221 = MagmaRepSym.SymmetricCharacter ([3, 2], [2, 2, 1])
      val p4 = Perm.fromCycles (4, [[1, 2, 3]])
      val chi31_p4 = MagmaRepSym.SymmetricCharacterPerm ([3, 1], p4)
      val (parts4, tbl4) = MagmaRepSym.SymmetricCharacterTable strictBdg 4

      val nat31 = MagmaRepSym.SymmetricRepresentationNatural strictBdg [3, 1]
      val semi31 = MagmaRepSym.SymmetricRepresentationSeminormal strictBdg [3, 1]
      val (ac1, orth21) = MagmaRepSym.SymmetricRepresentationOrthogonal strictBdg
        (AlgClosure.init (#math strictBdg, qCtx), [2, 1])
      val f5Spec31 = MagmaRepSym.SymmetricRepresentationField strictBdg (f5Ctx, [3, 1])

      val down32 = MagmaRepSym.BranchingDown [3, 2]
      val up21 = MagmaRepSym.BranchingUp [2, 1]

      (* Self-conjugate [2, 1] on A_3 splits on 3-cycle (1,2,3) *)
      val c3Perm = Perm.fromCycles (3, [[1, 2, 3]])
      val (altSplitChar, plusV, minusV) = MagmaRepSym.AlternatingCharacter ([2, 1], c3Perm)
      val (altSplitRep, _, altEvals) = MagmaRepSym.AlternatingRepresentation strictBdg (ac1, [2, 1])
    in
      expectIntInf ("MagmaRepSym.SymmetricCharacterDegree [3,2] = 5", deg32, z 5);
      expectInt ("MagmaRepSym.StandardTableaux [3,1] count = 3", Vector.length tabs31, 3);
      expectIntInf ("MagmaRepSym.SymmetricCharacter [3,2](2,2,1) = 1", chi32_221, z 1);
      expectIntInf ("MagmaRepSym.SymmetricCharacterPerm [3,1](1,2,3) = 0", chi31_p4, z 0);
      Expect.that ("MagmaRepSym.SymmetricCharacterTable S_4 is 5x5",
        Vector.length parts4 = 5 andalso IntMat.rows tbl4 = 5 andalso IntMat.cols tbl4 = 5);
      Expect.that ("MagmaRepSym Young forms valid dims and Coxeter relations",
        #dim nat31 = 3 andalso #dim semi31 = 3 andalso #dim orth21 = 2 andalso #dim f5Spec31 = 3 andalso
        SymRep.verifySymmetricRelations RC.intRingCtx nat31 andalso
        SymRep.verifySymmetricRelations qRing semi31 andalso
        SymRep.verifySymmetricRelations (#ring f5Ctx) f5Spec31);
      Expect.that ("MagmaRepSym.BranchingDown [3,2] and BranchingUp [2,1]",
        List.length down32 = 2 andalso List.length up21 = 3);
      Expect.that ("MagmaRepSym.AlternatingCharacter [2,1] splits on 3-cycle",
        altSplitChar andalso #radicand plusV = z (~3) andalso
        rEq (R.+ (#ratPart plusV, #ratPart minusV), qi (~1)) andalso
        rEq (R.+ (#sqrtPart plusV, #sqrtPart minusV), R.zero));
      Expect.that ("MagmaRepSym.AlternatingRepresentation [2,1] yields 2 split 1D reps",
        altSplitRep andalso List.length altEvals = 2 andalso
        Vector.length ((List.nth (altEvals, 0)) c3Perm) = 1 andalso
        Vector.length ((List.nth (altEvals, 1)) c3Perm) = 1)
    end

  (* ---- 4. MagmaModPGalRep (H102) ---- *)
  fun testMagmaModPGalRep () : unit =
    let
      (* KisinRing from ramified LocalField Q_3[pi]/(pi^2 - 3) *)
      val lfRam = LocalField.fromIntPoly (z 3, IntPoly.fromDescCoeffs [z 1, z 0, z (~3)], PadicExt.FixedPrec 6)
      val kr = MagmaModPGalRep.KisinRing {localField = lfRam, pPrec = 3, uPrec = 8}
      val eRam = ModPGalRep.kisinEisenstein kr
      val bk = MagmaModPGalRep.KisinModule {
        ring = kr, rank = 1, height = 1,
        frobMat = Vector.fromList [Vector.fromList [eRam]]
      }
      val phiM = MagmaModPGalRep.PhiModuleFromKisin bk
      val slopes = MagmaModPGalRep.NewtonSlopes phiM

      (* Cyclotomic WachModule for p = 5 *)
      val r5 = ModPGalRep.makeUnramifiedKisinRing {prime = z 5, inertiaDeg = 1, pPrec = 3, uPrec = 12}
      val gr5 = ModPGalRep.kisinCoeffRing r5
      val qRow = Comb.binomialRow 5
      val qSer = ModPGalRep.kisinFromCoeffs (r5,
        Vector.tabulate (5, fn j => GaloisRing.ofInt (gr5, Vector.sub (qRow, j + 1))))
      val cInv = Option.valOf (GaloisRing.invOpt (gr5, GaloisRing.ofInt (gr5, z 6)))
      val cRow = Comb.binomialRow 6
      val gSer = ModPGalRep.kisinFromCoeffs (r5,
        Vector.tabulate (6, fn j =>
          GaloisRing.mul (gr5, cInv, GaloisRing.ofInt (gr5, Vector.sub (cRow, j + 1)))))
      val wach = MagmaModPGalRep.WachModule {
        prime = z 5, inertiaDeg = 1, pPrec = 3, uPrec = 12,
        rank = 1, height = 1,
        frobMat = Vector.fromList [Vector.fromList [qSer]],
        gammaMat = Vector.fromList [Vector.fromList [gSer]]
      }

      (* FontaineLaffailleModule + TameInertiaWeights *)
      val gr7 = GaloisRing.init (z 7, 2, 1)
      fun gr7Mat rows =
        Vector.fromList (List.map (fn row =>
          Vector.fromList (List.map (fn x => GaloisRing.ofInt (gr7, z x)) row)) rows)
      val fl = MagmaModPGalRep.FontaineLaffailleModule {
        prime = z 7, inertiaDeg = 1, pPrec = 2, dim = 2,
        weights = [0, 3],
        phiDivMats = [gr7Mat [[2, 1], [~1, 0]]]
      }
      val flWeights = MagmaModPGalRep.TameInertiaWeights fl

      (* ReductionModP: crystalline supersingular (k = 3, a_5 = 5) AND crystalline ordinary (k = 3, a_5 = 2)
         AND semistable (lInvariantOpt = SOME _, k = 2 Tate curve) *)
      val qp5 = Padic.makeField (z 5)
      val crysSS : MagmaModPGalRep.crystalline_spec = {
        prime = z 5, inertiaDeg = 1, hodgeTateWeights = [0, 2],
        frobCharPoly = Vector.fromList [
          Padic.fromInt (qp5, z 25, 16),
          Padic.fromInt (qp5, z (~5), 16),
          Padic.fromInt (qp5, z 1, 16)
        ],
        lInvariantOpt = NONE
      }
      val crysOrd : MagmaModPGalRep.crystalline_spec = {
        prime = z 5, inertiaDeg = 1, hodgeTateWeights = [0, 2],
        frobCharPoly = Vector.fromList [
          Padic.fromInt (qp5, z 25, 16),
          Padic.fromInt (qp5, z (~2), 16),
          Padic.fromInt (qp5, z 1, 16)
        ],
        lInvariantOpt = NONE
      }
      val semiTate : MagmaModPGalRep.crystalline_spec = {
        prime = z 5, inertiaDeg = 1, hodgeTateWeights = [0, 1],
        frobCharPoly = Vector.fromList [
          Padic.fromInt (qp5, z 5, 16),
          Padic.fromInt (qp5, z (~6), 16),
          Padic.fromInt (qp5, z 1, 16)
        ],
        lInvariantOpt = SOME (Padic.fromInt (qp5, z 1, 16))
      }
      val redSS = MagmaModPGalRep.ReductionModP strictBdg crysSS
      val redOrd = MagmaModPGalRep.ReductionModP strictBdg crysOrd
      val redSemi = MagmaModPGalRep.ReductionModP strictBdg semiTate
    in
      Expect.that ("MagmaModPGalRep.KisinRing/KisinModule/PhiModuleFromKisin/NewtonSlopes",
        ModPGalRep.kisinRamIndex kr = 2 andalso slopes = [(qi 2, 1)]);
      Expect.that ("MagmaModPGalRep.WachModule verified compatible",
        ModPGalRep.verifyWachCompatibility wach);
      Expect.that ("MagmaModPGalRep.FontaineLaffailleModule + TameInertiaWeights",
        ModPGalRep.flIsAdmissible fl andalso flWeights = [0, 3]);
      Expect.that ("MagmaModPGalRep.ReductionModP crystalline supersingular",
        MagmaModPGalRep.IsIrreducible redSS andalso MagmaModPGalRep.RepTameWeights redSS = [0, 2]);
      Expect.that ("MagmaModPGalRep.ReductionModP crystalline ordinary",
        not (MagmaModPGalRep.IsIrreducible redOrd) andalso MagmaModPGalRep.RepTameWeights redOrd = [0, 2]);
      Expect.that ("MagmaModPGalRep.ReductionModP semistable Tate curve",
        not (MagmaModPGalRep.IsIrreducible redSemi) andalso MagmaModPGalRep.RepTameWeights redSemi = [0, 1])
    end

  (* ---- 5. MagmaGrpRep (H103) ---- *)
  fun testMagmaGrpRep () : unit =
    let
      val gCtx3 = Perm.groupCtx 3
      val sgnHom = MathMap.makeHom {
        kind = MathMap.GroupHom,
        map = MathMap.totalMap {
          domainName = "S_3",
          codomainName = "GL_1(Q)",
          apply = fn p => ratMat [[Perm.sign p]],
          preimageOpt = NONE
        },
        isInjectiveOpt = SOME false,
        isSurjectiveOpt = SOME false,
        kernelGensOpt = NONE,
        imageGensOpt = NONE
      }
      val sgnRep = MagmaGrpRep.Representation (gCtx3, qCtx, 1, s3Gens, sgnHom)
      val trivRep = MagmaGrpRep.TrivialRepresentation (gCtx3, qCtx, s3Gens)
      val permQ = MagmaGrpRep.PermutationRepresentation (qCtx, 3, s3Gens)
      val permF5 = MagmaGrpRep.PermutationRepresentation (f5Ctx, 3, s3Gens)

      val c12 = Perm.fromCycles (3, [[1, 2]])
      val c123 = Perm.fromCycles (3, [[1, 2, 3]])
      val ds = MagmaGrpRep.DirectSum [trivRep, sgnRep]
      val tens = MagmaGrpRep.TensorProduct (permQ, sgnRep)
      val dualP = MagmaGrpRep.Dual permQ
      val ext2 = MagmaGrpRep.ExteriorPower strictBdg (permQ, 2)
      val sym2 = MagmaGrpRep.SymmetricPower strictBdg (permQ, 2)

      (* Restriction and Induction between C_3 and S_3 *)
      val gS3 = PermGroup.fromGens grpBdg (3, s3Gens)
      val gC3 = PermGroup.subgroup grpBdg (gS3, [c123])
      val {transversals, ...} = PermGroup.actionOnCosets grpBdg (gS3, gC3)
      val resPerm = MagmaGrpRep.Restriction (permQ, gCtx3, [c123], fn p => p)
      val trivC3 = MagmaGrpRep.TrivialRepresentation (gCtx3, qCtx, [c123])
      val indRep = MagmaGrpRep.Induction strictBdg (trivC3, gCtx3, {
        groupGens = s3Gens,
        cosetReps = transversals,
        inSub = fn p => PermGroup.member (gC3, p),
        toSub = fn p => p
      })

      (* Inflation along S_4 -> S_4 / V_4 *)
      val gS4 = PermGroup.fromGens grpBdg (4, s4Gens)
      val gV4 = PermGroup.subgroup grpBdg (gS4, [
        Perm.fromCycles (4, [[1, 2], [3, 4]]),
        Perm.fromCycles (4, [[1, 3], [2, 4]])
      ])
      val {quot = gQuot, hom = qHom} = PermGroup.quotient grpBdg (gS4, gV4)
      val qRep = MagmaGrpRep.PermutationRepresentation (qCtx, PermGroup.degree gQuot, PermGroup.generators gQuot)
      val infRep = MagmaGrpRep.Inflation (qRep, Perm.groupCtx 4, s4Gens, fn p => MathMap.applyHom (qHom, p))

      (* HomomorphismSpace, IsIrreducibleFinite, IsEquivalentFinite, DecompositionFinite, DecompositionMaschke *)
      val homBasis = MagmaGrpRep.HomomorphismSpace strictBdg (trivRep, permQ)
      val rng0 = Random.fromSeed 0w98765
      val (irredPermF5, rng1) = MagmaGrpRep.IsIrreducibleFinite strictBdg f5FF E.LasVegas (rng0, permF5)
      val permF5Conj = GrpRep.changeBasis (permF5, f5Mat [[1, 2, 0], [0, 1, 1], [0, 0, 1]])
      val (eqBool, eqMatOpt, rng2) = MagmaGrpRep.IsEquivalentFinite strictBdg f5FF (rng1, permF5, permF5Conj)
      val (decF5Summands, decF5Basis, _) = MagmaGrpRep.DecompositionFinite strictBdg f5FF (rng2, permF5)
      val (decQSummands, decQBasis) = MagmaGrpRep.DecompositionMaschke strictBdg factorRatPoly permQ
    in
      expectInt ("MagmaGrpRep.Degree sgnRep = 1", MagmaGrpRep.Degree sgnRep, 1);
      Expect.that ("MagmaGrpRep.Evaluate sgnRep(1,2) = [[-1]]",
        rEq (Vector.sub (Vector.sub (MagmaGrpRep.Evaluate (sgnRep, c12), 0), 0), qi ~1));
      Expect.that ("MagmaGrpRep.Character permQ(1,2) = 1 and (1,2,3) = 0",
        rEq (MagmaGrpRep.Character permQ c12, qi 1) andalso
        rEq (MagmaGrpRep.Character permQ c123, R.zero));
      Expect.that ("MagmaGrpRep.DirectSum/TensorProduct/Dual traces",
        rEq (MagmaGrpRep.Character ds c12, R.zero) andalso
        rEq (MagmaGrpRep.Character tens c12, qi ~1) andalso
        rEq (MagmaGrpRep.Character dualP c12, qi 1));
      expectInt ("MagmaGrpRep.ExteriorPower deg = 3", MagmaGrpRep.Degree ext2, 3);
      expectInt ("MagmaGrpRep.SymmetricPower deg = 6", MagmaGrpRep.Degree sym2, 6);
      expectInt ("MagmaGrpRep.Restriction deg = 3", MagmaGrpRep.Degree resPerm, 3);
      expectInt ("MagmaGrpRep.Induction deg = 2", MagmaGrpRep.Degree indRep, 2);
      expectInt ("MagmaGrpRep.Inflation deg = quot deg", MagmaGrpRep.Degree infRep, PermGroup.degree gQuot);
      expectInt ("MagmaGrpRep.HomomorphismSpace dim(triv, permQ) = 1", List.length homBasis, 1);
      Expect.that ("MagmaGrpRep.IsIrreducibleFinite permF5 Proven false",
        not (#value irredPermF5) andalso #provenance irredPermF5 = E.Proven);
      Expect.that ("MagmaGrpRep.IsEquivalentFinite true with invertible witness",
        eqBool andalso
        (case eqMatOpt of
           SOME m => Option.isSome (MC.invOpt f5Ctx m)
         | NONE => false));
      Expect.that ("MagmaGrpRep.DecompositionFinite permF5 dims [1,2]",
        sortInts (List.map MagmaGrpRep.Degree decF5Summands) = [1, 2] andalso
        Option.isSome (MC.invOpt f5Ctx decF5Basis));
      Expect.that ("MagmaGrpRep.DecompositionMaschke permQ dims [1,2]",
        sortInts (List.map MagmaGrpRep.Degree decQSummands) = [1, 2] andalso
        Option.isSome (MC.invOpt qCtx decQBasis))
    end

  val tests =
    Test.describe "compat/magma/rep"
      [Test.it "magma-mod-alg-H99" testMagmaModAlg,
       Test.it "magma-chtr-H100" testMagmaChtr,
       Test.it "magma-rep-sym-H101" testMagmaRepSym,
       Test.it "magma-modp-gal-rep-H102" testMagmaModPGalRep,
       Test.it "magma-grp-rep-H103" testMagmaGrpRep]
end

structure RepCompatTestMain =
  Main (struct val name = "compat/magma/rep" val tests = RepCompatTest.tests end)
val () = RepCompatTestMain.main ()
