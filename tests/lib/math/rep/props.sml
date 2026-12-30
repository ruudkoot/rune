(* libraries: test/unit test/property collections random rational math/algebra math/nt math/poly math/padic math/linalg sparse/exact math/group math/ncalg math/rep *)
(* QuickCheck property laws for `lib/math/rep` across all 6 Pillar 2 engines:
   1. ModAlg (H99): cyclic/subspace spin invariance, submodule+quotient short
      exact sequence dimensions and homomorphisms, basis-change intertwining,
      subspace modular dimension law, direct-sum embedding/projection duality,
      double-dual involution, tensor trace multiplicativity, Sym^2 + Lambda^2
      trace identities, and End_A(M) multiplication table faithfulness.
   2. MeatAxe (H99): Norton irreducibility basis-change invariance over F_2
      and F_5, isomorphism witness verification, Jordan-Holder composition
      factor invariance and dimension sum, semisimple Krull-Schmidt orthogonal
      idempotents summing to I, non-semisimple socle/radical duality, and
      Lux-Muller-Ringe submodule lattice Hasse ordering.
   3. CharTable (H100): exact cyclotomic ring/conjugation/Galois/AlgClosure
      homomorphism laws, Dixon-Schneider orthogonality, virtual character
      bilinearity and exact decomposition recovery, tensor/Sym^2/Lambda^2 and
      Frobenius-Schur indicator identities, Frobenius reciprocity on C_3 <= S_3
      and V_4 <= A_4, and Brauer Cartan identity C = D^T * D.
   4. SymRep (H101): partition conjugation involution, Burnside sum of squares,
      hook-length vs standard Young tableaux count, branching up/down degree
      sums, sign-conjugate character law, Coxeter/homomorphism/trace laws across
      Natural, Seminormal, Orthogonal, and F_5 Specht modules, alternating
      character splitting sum, and LR/Kronecker symmetries.
   5. ModPGalRep (H102): Breuil-Kisin ring/Frobenius homomorphism laws over
      W(F_{p^f})[[u]], semilinear basis-change equation P * Phi = Phi' * phi(P)
      and Newton-slope invariance, etale phi-module dual/direct-sum/tensor slope
      identities, and crystalline mod-p reduction + Fontaine-Laffaille weight
      agreement across ordinary and supersingular regimes.
   6. GrpRep (H103): homomorphism and conjugacy class-function invariance,
      direct-sum/tensor/dual/determinant/Sym^2/Lambda^2 trace laws, basis-change
      character invariance and finite-field equivalence witnesses, Maschke
      decomposition character preservation, and Hom_G Frobenius reciprocity.

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure RepPropsTests =
struct
  structure R = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure MC = MatCtx
  structure PC = PolyCtx
  structure E = MathError
  structure MA = ModAlg
  structure MTX = MeatAxe
  structure CT = CharTable
  structure SR = SymRep
  structure MG = ModPGalRep
  structure GR = GrpRep

  val bdg : MA.budget = {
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
  fun f3i (n : int) : FF.elt = FF.ofInt (f3Field, z n)

  fun ratVec (xs : int list) : R.t vector = Vector.fromList (List.map qi xs)
  fun ratMat (rows : int list list) : R.t MC.mat = Vector.fromList (List.map ratVec rows)
  fun f5Vec (xs : int list) : FF.elt vector = Vector.fromList (List.map f5i xs)
  fun f5Mat (rows : int list list) : FF.elt MC.mat = Vector.fromList (List.map f5Vec rows)

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 32,
        maxDiscards = cases * 5,
        maxShrinks = 40,
        exhaustiveBelow = 0,
        smallScope = 16
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun genIntList (len : int, lo : int, hi : int) : int list Gen.gen =
    let
      fun go 0 = Gen.return []
        | go k = Gen.map2 (fn (x, xs) => x :: xs) (Gen.intRange (lo, hi), go (k - 1))
    in
      go len
    end

  fun genMap3 (f : 'a * 'b * 'c -> 'd) (ga : 'a Gen.gen, gb : 'b Gen.gen, gc : 'c Gen.gen) : 'd Gen.gen =
    Gen.map2 (fn ((a, b), c) => f (a, b, c)) (Gen.map2 (fn p => p) (ga, gb), gc)

  fun genMap4 (f : 'a * 'b * 'c * 'd -> 'e)
        (ga : 'a Gen.gen, gb : 'b Gen.gen, gc : 'c Gen.gen, gd : 'd Gen.gen) : 'e Gen.gen =
    Gen.map2 (fn ((a, b), (c, d)) => f (a, b, c, d))
      (Gen.map2 (fn p => p) (ga, gb), Gen.map2 (fn p => p) (gc, gd))

  fun showIntList (xs : int list) : string =
    "[" ^ String.concatWith "," (List.map Int.toString xs) ^ "]"

  fun sortInts (xs : int list) : int list = ListSort.sort Int.compare xs

  fun sortPairs (xs : (int * int) list) : (int * int) list =
    ListSort.sort
      (fn ((a1, b1), (a2, b2)) =>
        case Int.compare (a1, a2) of
          EQUAL => Int.compare (b1, b2)
        | c => c)
      xs

  fun vecEq (r : 'a RC.ring_ctx) (a : 'a vector, b : 'a vector) : bool =
    Vector.length a = Vector.length b andalso
    let
      val eq = #equal r
      fun go i =
        i >= Vector.length a
        orelse (eq (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1))
    in
      go 0
    end

  fun matEq (r : 'a RC.ring_ctx) (a : 'a MC.mat, b : 'a MC.mat) : bool =
    Vector.length a = Vector.length b andalso
    let
      fun go i =
        i >= Vector.length a
        orelse (vecEq r (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1))
    in
      go 0
    end

  fun matTrace (r : 'a RC.ring_ctx) (m : 'a MC.mat) : 'a =
    let
      val n = Vector.length m
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, #add r (acc, Vector.sub (Vector.sub (m, i), i)))
    in
      go (0, #zero r)
    end

  fun matAdd (r : 'a RC.ring_ctx) (a : 'a MC.mat, b : 'a MC.mat) : 'a MC.mat =
    Vector.tabulate (Vector.length a, fn i =>
      Vector.tabulate (Vector.length (Vector.sub (a, i)), fn j =>
        #add r (Vector.sub (Vector.sub (a, i), j), Vector.sub (Vector.sub (b, i), j))))

  fun matScale (r : 'a RC.ring_ctx) (c : 'a, a : 'a MC.mat) : 'a MC.mat =
    Vector.map (fn row => Vector.map (fn x => #mul r (c, x)) row) a

  fun idMat (r : 'a RC.ring_ctx) (n : int) : 'a MC.mat =
    Vector.tabulate (n, fn i =>
      Vector.tabulate (n, fn j => if i = j then #one r else #zero r))

  fun zeroMat (r : 'a RC.ring_ctx) (rows : int, cols : int) : 'a MC.mat =
    Vector.tabulate (rows, fn _ => Vector.tabulate (cols, fn _ => #zero r))

  fun isZeroMat (r : 'a RC.ring_ctx) (m : 'a MC.mat) : bool =
    Vector.all (fn row => Vector.all (#isZero r) row) m

  (* Construct guaranteed invertible 3x3 matrix L * U over any ring_ctx from 6 entries. *)
  fun mkUnimodular3 (r : 'a RC.ring_ctx) (xs : int list) : 'a MC.mat =
    let
      fun c idx = #fromInt r (z (List.nth (xs, idx)))
      val z0 = #zero r
      val o1 = #one r
      val lo = Vector.fromList [
        Vector.fromList [o1, z0, z0],
        Vector.fromList [c 0, o1, z0],
        Vector.fromList [c 1, c 2, o1]
      ]
      val hi = Vector.fromList [
        Vector.fromList [o1, c 3, c 4],
        Vector.fromList [z0, o1, c 5],
        Vector.fromList [z0, z0, o1]
      ]
    in
      MC.mul r (lo, hi)
    end

  fun mkUnimodular2 (r : 'a RC.ring_ctx) (a : int, b : int) : 'a MC.mat =
    let
      val z0 = #zero r
      val o1 = #one r
      val lo = Vector.fromList [
        Vector.fromList [o1, z0],
        Vector.fromList [#fromInt r (z a), o1]
      ]
      val hi = Vector.fromList [
        Vector.fromList [o1, #fromInt r (z b)],
        Vector.fromList [z0, o1]
      ]
    in
      MC.mul r (lo, hi)
    end

  fun factorRatPoly (p : R.t PC.poly) : (R.t PC.poly * int) list =
    let val (_, fs) = PolyFactor.factorRatPoly (RatPoly.fromCoeffs p) in
      List.map (fn (f, e) => (RatPoly.toCoeffs f, e)) fs
    end

  val s3Gens : Perm.t list = [
    Perm.fromCycles (3, [[1, 2]]),
    Perm.fromCycles (3, [[1, 2, 3]])
  ]

  val a4Gens : Perm.t list = [
    Perm.fromCycles (4, [[1, 2, 3]]),
    Perm.fromCycles (4, [[1, 2], [3, 4]])
  ]

  (* ---- 1. ModAlg (H99) laws ---- *)
  fun lawModAlg () : unit =
    let
      val mPermQ = MA.permutationModule (qCtx, 3, s3Gens)
      val mPermF5 = MA.permutationModule (f5Ctx, 3, s3Gens)
      val mTrivQ = MA.trivialModule (qCtx, 2)
      val mSgnQ = MA.fromGroupActionMatrices (qCtx, 1, [ratMat [[~1]], ratMat [[1]]])
      val mStdQ = MA.fromGroupActionMatrices (qCtx, 2, [
        ratMat [[0, 1], [1, 0]],
        ratMat [[0, 1], [~1, ~1]]
      ])

      val endoQ = MA.endomorphismRing bdg mPermQ
      val endoBasis = #basis endoQ
      val endoTables = #mulTables endoQ
      val endoDim = #dim endoQ

      fun checkEndoTables () : bool =
        let
          fun checkPair (i, j) =
            let
              val prod = MC.mul qRing (List.nth (endoBasis, i), List.nth (endoBasis, j))
              val tbl = Vector.sub (endoTables, j)
              val coeffs = Vector.sub (tbl, i)
              fun linComb (k, acc) =
                if k >= endoDim then acc
                else
                  let
                    val term = matScale qRing (Vector.sub (coeffs, k), List.nth (endoBasis, k))
                  in
                    linComb (k + 1, matAdd qRing (acc, term))
                  end
              val recon = linComb (0, zeroMat qRing (3, 3))
            in
              matEq qRing (prod, recon)
            end
          fun goI i =
            i >= endoDim orelse
            (let
               fun goJ j = j >= endoDim orelse (checkPair (i, j) andalso goJ (j + 1))
             in
               goJ 0
             end andalso goI (i + 1))
        in
          endoDim = 2 andalso goI 0
        end

      (* Sym^2 and Lambda^2 trace identities on mStdQ and mPermQ *)
      val sym2Std = MA.symmetricPower bdg (mStdQ, 2)
      val ext2Std = MA.exteriorPower bdg (mStdQ, 2)
      val dualPerm = MA.dual mPermQ
      val ddualPerm = MA.dual dualPerm
      val tensStdSgn = MA.tensorProduct (mStdQ, mSgnQ)
      val dsParts = MA.directSum [mTrivQ, mStdQ]

      val functorLawsOk =
        MA.dim sym2Std = 3 andalso MA.dim ext2Std = 1 andalso
        ListPair.all (fn (a, b) => matEq qRing (a, b))
          (MA.actionMatrices mPermQ, MA.actionMatrices ddualPerm) andalso
        MA.dim tensStdSgn = 2 andalso
        ListPair.all
          (fn ((gStd, gSgn), gTens) =>
            rEq (matTrace qRing gTens,
                 R.* (matTrace qRing gStd, matTrace qRing gSgn)))
          (ListPair.zip (MA.actionMatrices mStdQ, MA.actionMatrices mSgnQ),
           MA.actionMatrices tensStdSgn) andalso
        ListPair.all
          (fn ((gStd, gSym), gExt) =>
            let
              val t = matTrace qRing gStd
              val t2 = matTrace qRing (MC.mul qRing (gStd, gStd))
              val ts = matTrace qRing gSym
              val te = matTrace qRing gExt
            in
              rEq (R.+ (ts, te), R.* (t, t)) andalso
              rEq (R.- (ts, te), t2)
            end)
          (ListPair.zip (MA.actionMatrices mStdQ, MA.actionMatrices sym2Std),
           MA.actionMatrices ext2Std) andalso
        MA.dim (#module dsParts) = 3 andalso
        (case (#embeddings dsParts, #projections dsParts) of
           ([e0, e1], [p0, p1]) =>
             MA.isModuleHom (#domain e0, #codomain e0, #matrix e0) andalso
             MA.isModuleHom (#domain e1, #codomain e1, #matrix e1) andalso
             MA.isModuleHom (#domain p0, #codomain p0, #matrix p0) andalso
             MA.isModuleHom (#domain p1, #codomain p1, #matrix p1) andalso
             matEq qRing (#matrix (MA.composeHom (e0, p0)), idMat qRing 1) andalso
             matEq qRing (#matrix (MA.composeHom (e1, p1)), idMat qRing 2) andalso
             isZeroMat qRing (#matrix (MA.composeHom (e0, p1))) andalso
             isZeroMat qRing (#matrix (MA.composeHom (e1, p0)))
         | _ => false) andalso
        checkEndoTables ()

      val gen = genMap3 (fn (v1, v2, p) => (v1, v2, p))
        (genIntList (3, ~2, 2), genIntList (3, ~2, 2), genIntList (6, ~2, 2))
      fun show (v1, v2, p) =
        "(" ^ showIntList v1 ^ ", " ^ showIntList v2 ^ ", " ^ showIntList p ^ ")"
    in
      Expect.that ("ModAlg-functor-and-End-laws", functorLawsOk);
      runProp ("mod-alg-spin-exact-basis-modular", 25,
        Prop.forAllGen (gen, show) (fn (v1, v2, pParams) =>
          let
            val s1 = MA.spinVector (mPermQ, ratVec v1)
            val s2 = MA.spinVector (mPermQ, ratVec v2)
            val invOk =
              MA.isSubmodule (mPermQ, #basis s1) andalso
              MA.isSubmodule (mPermQ, #basis s2)
            val {subMod, inclusion} = MA.submodule (mPermQ, s1)
            val {quot, projection} = MA.quotient (mPermQ, s1)
            val exactOk =
              MA.dim subMod = #dim s1 andalso
              MA.dim quot + MA.dim subMod = 3 andalso
              MA.isModuleHom (subMod, mPermQ, #matrix inclusion) andalso
              MA.isModuleHom (mPermQ, quot, #matrix projection) andalso
              isZeroMat qRing (#matrix (MA.composeHom (inclusion, projection))) andalso
              #dim (MA.kernelOfHom projection) = #dim s1 andalso
              #dim (MA.imageOfHom inclusion) = #dim s1
            (* Modular dimension law: dim(S1 + S2) + dim(S1 cap S2) = dim S1 + dim S2 *)
            val sSum = MA.subspaceSum (mPermQ, s1, s2)
            val sMeet = MA.subspaceMeet (mPermQ, s1, s2)
            val modularOk =
              #dim sSum + #dim sMeet = #dim s1 + #dim s2 andalso
              MA.isSubmodule (mPermQ, #basis sSum) andalso
              MA.isSubmodule (mPermQ, #basis sMeet)
            (* Basis change intertwining over Q and F_5 *)
            val pQ = mkUnimodular3 qRing pParams
            val mConjQ = MA.changeBasis (mPermQ, pQ)
            val pF5 = mkUnimodular3 (#ring f5Ctx) pParams
            val mConjF5 = MA.changeBasis (mPermF5, pF5)
            val homConjF5 = MA.homSpace bdg (mPermF5, mConjF5)
            val basisOk =
              MA.isModuleHom (mConjQ, mPermQ, pQ) andalso
              MA.isModuleHom (mConjF5, mPermF5, pF5) andalso
              #dim homConjF5 = 2 andalso
              List.all (fn h => MA.isModuleHom (mPermF5, mConjF5, h)) (#basis homConjF5)
          in
            Prop.holds (invOk andalso exactOk andalso modularOk andalso basisOk)
          end))
    end

  (* ---- 2. MeatAxe (H99) laws ---- *)
  fun lawMeatAxe () : unit =
    let
      (* Semisimple module: S_3 permutation module over F_5 (dim 3 = 1 + 2) *)
      val s3F5 = MA.permutationModule (f5Ctx, 3, s3Gens)
      val stdF5 = MA.fromGroupActionMatrices (f5Ctx, 2, [
        f5Mat [[0, 1], [1, 0]],
        f5Mat [[0, 1], [~1, ~1]]
      ])
      (* Non-absolutely-irreducible 2D module: C_3 acting irreducibly over F_2 *)
      val c3F2 = MA.fromGroupActionMatrices (f2Ctx, 2, [
        Vector.fromList [
          Vector.fromList [false, true],
          Vector.fromList [true, true]
        ]
      ])
      (* Non-semisimple module: regular C_3 over F_3 (uniserial, dim 3, 4 submodules) *)
      val c3RegF3 = MA.permutationModule (f3Ctx, 3, [Perm.fromCycles (3, [[1, 2, 3]])])

      val rng0 = Random.fromSeed 0w13579
      val (absStd, rng1) = MTX.isAbsolutelyIrreducible bdg f5FF (rng0, stdF5)
      val (absC3, rng2) = MTX.isAbsolutelyIrreducible bdg f2FF (rng1, c3F2)
      val (ssC3F3, rng3) = MTX.isSemisimple bdg f3FF (rng2, c3RegF3)
      val (socC3F3, rng4) = MTX.socle bdg f3FF (rng3, c3RegF3)
      val (radC3F3, rng5) = MTX.jacobsonRadical bdg f3FF (rng4, c3RegF3)
      val (latDec, _) = MTX.submoduleLattice bdg f3FF (rng5, c3RegF3)

      fun verifyHasse (nodes : 'k MTX.lattice_node vector) : bool =
        let
          val n = Vector.length nodes
          fun nodeOk i =
            if i >= n then true
            else
              let
                val nd = Vector.sub (nodes, i)
                val parentsOk =
                  List.all (fn pid =>
                    pid >= 0 andalso pid < n andalso
                    #dim (Vector.sub (nodes, pid)) > #dim nd) (#parents nd)
                val childrenOk =
                  List.all (fn cid =>
                    cid >= 0 andalso cid < n andalso
                    #dim (Vector.sub (nodes, cid)) < #dim nd) (#children nd)
              in
                parentsOk andalso childrenOk andalso nodeOk (i + 1)
              end
          val hasZero = Vector.exists (fn nd => #dim nd = 0) nodes
          val hasTop = Vector.exists (fn nd => #dim nd = 3) nodes
        in
          n = 4 andalso hasZero andalso hasTop andalso nodeOk 0
        end

      val staticOk =
        #isAbsIrred absStd andalso #splittingDeg absStd = 1 andalso
        not (#isAbsIrred absC3) andalso #splittingDeg absC3 = 2 andalso
        (case #endoGenOpt absC3 of
           SOME e => MA.isModuleHom (c3F2, c3F2, e)
         | NONE => false) andalso
        not ssC3F3 andalso #dim socC3F3 = 1 andalso #dim radC3F3 = 2 andalso
        (case latDec of
           E.Decided nodes => verifyHasse nodes
         | E.Undetermined _ => false)

      val gen = Gen.map2 (fn (seed, pParams) => (seed, pParams))
        (Gen.intRange (1, 10000), genIntList (6, ~2, 2))
      fun show (seed, pParams) = "(seed=" ^ Int.toString seed ^ ", " ^ showIntList pParams ^ ")"
    in
      Expect.that ("MeatAxe-absIrred-and-uniserial-lattice", staticOk);
      runProp ("meataxe-basis-invariance-and-krull-schmidt", 15,
        Prop.forAllGen (gen, show) (fn (seed, pParams) =>
          let
            val rngA = Random.fromSeed (Word64.fromInt seed)
            val p5 = mkUnimodular3 (#ring f5Ctx) pParams
            val s3Conj = MA.changeBasis (s3F5, p5)
            val p2 = mkUnimodular2 (#ring f5Ctx) (List.nth (pParams, 0), List.nth (pParams, 1))
            val stdConj = MA.changeBasis (stdF5, p2)

            (* Irreducibility proven and basis-invariant *)
            val (irrStd, rngB) = MTX.isIrreducible bdg f5FF E.LasVegas (rngA, stdConj)
            val (irrPerm, rngC) = MTX.isIrreducible bdg f5FF E.LasVegas (rngB, s3Conj)
            val irrOk =
              #value irrStd andalso #provenance irrStd = E.Proven andalso
              not (#value irrPerm) andalso #provenance irrPerm = E.Proven

            (* Isomorphism witness verification *)
            val (isoOpt, rngD) = MTX.isIsomorphic bdg f5FF (rngC, s3F5, s3Conj)
            val isoOk =
              case isoOpt of
                SOME qMat =>
                  Option.isSome (MC.invOpt f5Ctx qMat) andalso
                  MA.isModuleHom (s3F5, s3Conj, qMat)
              | NONE => false

            (* Composition factors Jordan-Holder invariance *)
            val (cfs, rngE) = MTX.compositionFactors bdg f5FF (rngD, s3Conj)
            val cfPairs = sortPairs (List.map (fn {module, mult} => (MA.dim module, mult)) cfs)
            val sumDim = List.foldl (fn ({module, mult}, acc) => acc + MA.dim module * mult) 0 cfs
            val cfOk = cfPairs = [(1, 1), (2, 1)] andalso sumDim = 3

            (* Krull-Schmidt summands & orthogonal idempotents summing to I *)
            val (ks, _) = MTX.indecomposableSummands bdg f5FF (rngE, s3Conj)
            val r5 = #ring f5Ctx
            val idems = #idempotents ks
            val idemSum = List.foldl (fn (e, acc) => matAdd r5 (acc, e)) (zeroMat r5 (3, 3)) idems
            val idemsValid =
              matEq r5 (idemSum, idMat r5 3) andalso
              List.all (fn e =>
                MA.isModuleHom (s3Conj, s3Conj, e) andalso
                matEq r5 (MC.mul r5 (e, e), e)) idems
            val ksOk =
              sortInts (List.map MA.dim (#summands ks)) = [1, 2] andalso
              Option.isSome (MC.invOpt f5Ctx (#basis ks)) andalso
              idemsValid
          in
            Prop.holds (irrOk andalso isoOk andalso cfOk andalso ksOk)
          end))
    end

  (* ---- 3. CharTable (H100) laws ---- *)
  fun lawCharTable () : unit =
    let
      val tblS3 = CT.fromPermGroupGens bdg s3Gens
      val tblC3 = CT.fromPermGroupGens bdg [Perm.fromCycles (3, [[1, 2, 3]])]
      val tblA4 = CT.fromPermGroupGens bdg a4Gens
      val tblV4 = CT.fromPermGroupGens bdg [
        Perm.fromCycles (4, [[1, 2], [3, 4]]),
        Perm.fromCycles (4, [[1, 3], [2, 4]])
      ]
      val irS3 = CT.irreducibles tblS3
      val irC3 = CT.irreducibles tblC3
      val irA4 = CT.irreducibles tblA4
      val irV4 = CT.irreducibles tblV4

      (* Brauer Cartan identity C = D^T * D at p = 2, 3 *)
      val rng0 = Random.fromSeed 0w24680
      val (btS3_2, rng1) = CT.brauerCharacterTable bdg (tblS3, z 2, rng0)
      val (btS3_3, rng2) = CT.brauerCharacterTable bdg (tblS3, z 3, rng1)
      val (btA4_2, _) = CT.brauerCharacterTable bdg (tblA4, z 2, rng2)

      fun cartanOk (bt : 'g CT.brauer_table) : bool =
        let val d = #decompositionMatrix bt in
          IntMat.mul (IntMat.transpose d, d) = #cartanMatrix bt
        end

      val tablesOk =
        CT.verifyOrthogonality tblS3 andalso
        CT.verifyOrthogonality tblC3 andalso
        CT.verifyOrthogonality tblA4 andalso
        CT.verifyOrthogonality tblV4 andalso
        cartanOk btS3_2 andalso cartanOk btS3_3 andalso cartanOk btA4_2

      (* Cyclotomic ring, conjugation, Galois, and AlgClosure homomorphism laws *)
      val conds = Vector.fromList [1, 2, 3, 4, 5, 6, 8, 12]
      val cycGen = genMap4 (fn (ci1, ci2, k1, k2) => (ci1, ci2, k1, k2))
        (Gen.intRange (0, 7), Gen.intRange (0, 7), Gen.intRange (~6, 6), Gen.intRange (~6, 6))
      fun showCyc (ci1, ci2, k1, k2) =
        "(" ^ Int.toString ci1 ^ "," ^ Int.toString ci2 ^ "," ^ Int.toString k1 ^ "," ^ Int.toString k2 ^ ")"

      (* Random virtual characters on S_3 and A_4 for character-ring + Frobenius reciprocity laws *)
      val chGen = Gen.map2 (fn (csS3, csC3) => (csS3, csC3))
        (genIntList (3, ~2, 2), genIntList (3, ~2, 2))
      fun showCh (a, b) = "(" ^ showIntList a ^ ", " ^ showIntList b ^ ")"

      fun linCombChar (tbl : 'g CT.t, irs : CT.char_elt vector, coeffs : int list) : CT.char_elt =
        let
          val n = Vector.length irs
          fun go (i, acc) =
            if i >= n then acc
            else
              let
                val term = CT.charScale (qi (List.nth (coeffs, i)), Vector.sub (irs, i))
              in
                go (i + 1, CT.charAdd (acc, term))
              end
          val zChar = CT.charScale (R.zero, CT.trivialChar tbl)
        in
          go (0, zChar)
        end

      val trivS3 = CT.trivialChar tblS3
      val trivA4 = CT.trivialChar tblA4
    in
      Expect.that ("CharTable-orthogonality-and-Brauer-Cartan", tablesOk);
      runProp ("char-table-cyclotomic-laws", 30,
        Prop.forAllGen (cycGen, showCyc) (fn (ci1, ci2, k1, k2) =>
          let
            val m1 = Vector.sub (conds, ci1)
            val m2 = Vector.sub (conds, ci2)
            val u = CT.cycRootOfUnity (m1, k1)
            val v = CT.cycRootOfUnity (m2, k2)
            val a = CT.cycAdd (u, CT.cycFromRat (qi (k2 mod 3)))
            val b = CT.cycSub (v, CT.cycFromRat (qi (k1 mod 3)))
            val unitOk = CT.cycEqual (CT.cycMul (u, CT.cycConj u), CT.cycOne)
            val ringOk =
              CT.cycEqual (CT.cycAdd (a, b), CT.cycAdd (b, a)) andalso
              CT.cycEqual (CT.cycMul (a, b), CT.cycMul (b, a)) andalso
              CT.cycEqual (CT.cycSub (CT.cycAdd (a, b), b), a) andalso
              CT.cycEqual (CT.cycConj (CT.cycConj a), a) andalso
              CT.cycEqual (CT.cycConj (CT.cycAdd (a, b)), CT.cycAdd (CT.cycConj a, CT.cycConj b)) andalso
              CT.cycEqual (CT.cycConj (CT.cycMul (a, b)), CT.cycMul (CT.cycConj a, CT.cycConj b))
            val galOk =
              if m1 >= 3 then
                CT.cycEqual (CT.cycGalois (u, m1 - 1), CT.cycConj u)
              else true
            val ac0 = AlgClosure.init (#math bdg, qCtx)
            val (ac1, eA) = CT.cycToAlgClosure (ac0, a)
            val (ac2, eB) = CT.cycToAlgClosure (ac1, b)
            val (ac3, eProd) = CT.cycToAlgClosure (ac2, CT.cycMul (a, b))
            val acOk = #2 (AlgClosure.equal (ac3, AlgClosure.mul (ac3, eA, eB), eProd))
          in
            Prop.holds (unitOk andalso ringOk andalso galOk andalso acOk)
          end));
      runProp ("char-table-ring-and-frobenius-reciprocity", 25,
        Prop.forAllGen (chGen, showCh) (fn (csS3, csC3) =>
          let
            val chi = linCombChar (tblS3, irS3, csS3)
            val psi = linCombChar (tblC3, irC3, csC3)
            val virtOk = CT.isVirtualCharacter (tblS3, chi)
            val expectedNorm =
              List.foldl (fn (c, acc) => acc + c * c) 0 csS3
            val normOk = rEq (CT.norm (tblS3, chi), qi expectedNorm)
            val dec = CT.decompose (tblS3, chi)
            val expectedDec =
              List.mapPartial
                (fn (idx, c) => if c = 0 then NONE else SOME (idx, z c))
                [(0, List.nth (csS3, 0)), (1, List.nth (csS3, 1)), (2, List.nth (csS3, 2))]
            val decOk = dec = expectedDec

            (* Frobenius reciprocity on C_3 <= S_3 *)
            val indPsi = CT.induction (tblC3, tblS3, fn p => p, psi)
            val resChi = CT.restriction (tblS3, tblC3, fn p => p, chi)
            val frobS3Ok =
              CT.cycEqual (CT.innerProduct (tblS3, indPsi, chi),
                           CT.innerProduct (tblC3, psi, resChi))

            (* Tensor, Sym^2 + Lambda^2 = Tensor, and Frobenius-Schur indicator on irred S_3 and A_4 *)
            val i1 = Int.abs (List.nth (csS3, 0)) mod 3
            val i2 = Int.abs (List.nth (csS3, 1)) mod 3
            val c1 = Vector.sub (irS3, i1)
            val c2 = Vector.sub (irS3, i2)
            val prod12 = CT.tensorProduct (c1, c2)
            val sym1 = CT.symmetricSquare (tblS3, c1)
            val alt1 = CT.alternatingSquare (tblS3, c1)
            val fs1 = CT.frobeniusSchurIndicator (tblS3, c1)
            val fsDiff =
              CT.cycSub (CT.innerProduct (tblS3, sym1, trivS3),
                         CT.innerProduct (tblS3, alt1, trivS3))
            val symAltOk =
              CT.isCharacter (tblS3, prod12) andalso
              rEq (CT.degree prod12, R.* (CT.degree c1, CT.degree c2)) andalso
              CT.charEqual (CT.charAdd (sym1, alt1), CT.tensorProduct (c1, c1)) andalso
              CT.cycEqual (fsDiff, CT.cycFromRat (qi fs1))

            (* Frobenius reciprocity on V_4 <= A_4 *)
            val jA4 = Int.abs (List.nth (csS3, 2)) mod 4
            val jV4 = Int.abs (List.nth (csC3, 0)) mod 4
            val chiA4 = Vector.sub (irA4, jA4)
            val psiV4 = Vector.sub (irV4, jV4)
            val frobA4Ok =
              CT.cycEqual (
                CT.innerProduct (tblA4, CT.induction (tblV4, tblA4, fn p => p, psiV4), chiA4),
                CT.innerProduct (tblV4, psiV4, CT.restriction (tblA4, tblV4, fn p => p, chiA4)))
            val fsA4 = CT.frobeniusSchurIndicator (tblA4, chiA4)
            val symA4 = CT.symmetricSquare (tblA4, chiA4)
            val altA4 = CT.alternatingSquare (tblA4, chiA4)
            val fsA4Ok =
              CT.cycEqual (
                CT.cycSub (CT.innerProduct (tblA4, symA4, trivA4),
                           CT.innerProduct (tblA4, altA4, trivA4)),
                CT.cycFromRat (qi fsA4))
          in
            Prop.holds (virtOk andalso normOk andalso decOk andalso
                        frobS3Ok andalso symAltOk andalso frobA4Ok andalso fsA4Ok)
          end))
    end

  (* ---- 4. SymRep (H101) laws ---- *)
  fun lawSymRep () : unit =
    let
      (* Verify Burnside sum f^lambda^2 = n!, branching sums, conjugation, and orthogonality for n = 1..5 *)
      fun factInt 0 = z 1
        | factInt n = IntInf.* (z n, factInt (n - 1))

      fun checkN (n : int) : bool =
        let
          val parts = SR.partitions n
          val sumSq =
            List.foldl
              (fn (lam, acc) =>
                let val d = SR.hookLengthDimension lam in
                  IntInf.+ (acc, IntInf.* (d, d))
                end)
              (z 0) parts
          val eachOk =
            List.all (fn lam =>
              let
                val conj = SR.conjugatePartition lam
                val d = SR.hookLengthDimension lam
                val tabs = SR.standardTableaux bdg lam
                val downSum =
                  List.foldl (fn (mu, acc) => IntInf.+ (acc, SR.hookLengthDimension mu))
                    (z 0) (SR.branchingDown lam)
                val upSum =
                  List.foldl (fn (nu, acc) => IntInf.+ (acc, SR.hookLengthDimension nu))
                    (z 0) (SR.branchingUp lam)
              in
                SR.conjugatePartition conj = lam andalso
                SR.hookLengthDimension conj = d andalso
                z (Vector.length tabs) = d andalso
                (n = 0 orelse downSum = d) andalso
                upSum = IntInf.* (z (n + 1), d)
              end) parts
        in
          sumSq = factInt n andalso eachOk
        end

      (* Prebuild Specht reps for all partitions of S_4 in Natural, Seminormal, Orthogonal, and F_5 *)
      val parts4 = Vector.fromList (SR.partitions 4)
      val nat4 = Vector.map (fn lam => SR.youngNatural bdg lam) parts4
      val semi4 = Vector.map (fn lam => SR.youngSeminormal bdg lam) parts4
      val f5Spec4 = Vector.map (fn lam => SR.spechtOverField bdg (f5Ctx, lam)) parts4
      val ac0 = AlgClosure.init (#math bdg, qCtx)
      val (ac1, orth22) = SR.youngOrthogonal bdg (ac0, [2, 2])
      val (ac2, orth31) = SR.youngOrthogonal bdg (ac1, [3, 1])

      fun acRingCtx (ac : R.t AlgClosure.closure) : R.t AlgClosure.elt RC.ring_ctx = {
        name = "AlgClosure(Q)",
        isCommutative = true,
        characteristic = z 0,
        zero = AlgClosure.zero ac,
        one = AlgClosure.one ac,
        isZero = fn x => #2 (AlgClosure.isZero (ac, x)),
        equal = fn (a, b) => #2 (AlgClosure.equal (ac, a, b)),
        compare = fn (a, b) =>
          if #2 (AlgClosure.equal (ac, a, b)) then EQUAL
          else String.compare (AlgClosure.toString (ac, a), AlgClosure.toString (ac, b)),
        toString = fn x => AlgClosure.toString (ac, x),
        add = fn (a, b) => AlgClosure.add (ac, a, b),
        sub = fn (a, b) => AlgClosure.sub (ac, a, b),
        neg = fn a => AlgClosure.neg (ac, a),
        mul = fn (a, b) => AlgClosure.mul (ac, a, b),
        fromInt = fn k => AlgClosure.fromBase (ac, R.fromIntInf k),
        invOpt = fn _ => NONE
      }

      val acR = acRingCtx ac2
      val zRing = RC.intRingCtx
      val coxeterOk =
        checkN 1 andalso checkN 2 andalso checkN 3 andalso checkN 4 andalso checkN 5 andalso
        Vector.all (SR.verifySymmetricRelations zRing) nat4 andalso
        Vector.all (SR.verifySymmetricRelations qRing) semi4 andalso
        Vector.all (SR.verifySymmetricRelations (#ring f5Ctx)) f5Spec4 andalso
        SR.verifySymmetricRelations acR orth22 andalso
        SR.verifySymmetricRelations acR orth31

      (* LR and Kronecker symmetry checks *)
      val symCombOk =
        SR.littlewoodRichardson bdg ([2, 1], [2], [3, 2]) =
          SR.littlewoodRichardson bdg ([2], [2, 1], [3, 2]) andalso
        SR.kroneckerCoeff bdg ([3, 1], [2, 2], [2, 1, 1]) =
          SR.kroneckerCoeff bdg ([2, 2], [3, 1], [2, 1, 1]) andalso
        SR.kroneckerCoeff bdg ([3, 1], [2, 2], [2, 1, 1]) =
          SR.kroneckerCoeff bdg ([3, 1], [2, 1, 1], [2, 2])

      (* Enumerate all 24 elements of S_4 and all 12 elements of A_4 *)
      val s4Elts = Vector.fromList
        (PermGroup.elements grpBdg (PermGroup.fromGens grpBdg (4, [
          Perm.fromCycles (4, [[1, 2]]),
          Perm.fromCycles (4, [[1, 2, 3, 4]])
        ])))
      val a4Elts = Vector.fromList (PermGroup.elements grpBdg (PermGroup.fromGens grpBdg (4, a4Gens)))

      val gen = genMap4 (fn (pi, ai, bi, ei) => (pi, ai, bi, ei))
        (Gen.intRange (0, Vector.length parts4 - 1),
         Gen.intRange (0, Vector.length s4Elts - 1),
         Gen.intRange (0, Vector.length s4Elts - 1),
         Gen.intRange (0, Vector.length a4Elts - 1))
      fun show (pi, ai, bi, ei) =
        "(" ^ Int.toString pi ^ "," ^ Int.toString ai ^ "," ^ Int.toString bi ^ "," ^ Int.toString ei ^ ")"
    in
      Expect.that ("SymRep-Burnside-branching-Coxeter-LR-Kronecker", coxeterOk andalso symCombOk);
      runProp ("sym-rep-hom-trace-sign-and-alt-split", 30,
        Prop.forAllGen (gen, show) (fn (pi, ai, bi, ei) =>
          let
            val lam = Vector.sub (parts4, pi)
            val lamConj = SR.conjugatePartition lam
            val p = Vector.sub (s4Elts, ai)
            val q = Vector.sub (s4Elts, bi)
            val pq = Perm.compose (p, q)
            val rNat = Vector.sub (nat4, pi)
            val rSemi = Vector.sub (semi4, pi)
            val rF5 = Vector.sub (f5Spec4, pi)

            (* Homomorphism law: eval(p * q) = eval(p) * eval(q) *)
            val homOk =
              matEq zRing (#evalPerm rNat pq, MC.mul zRing (#evalPerm rNat p, #evalPerm rNat q)) andalso
              matEq qRing (#evalPerm rSemi pq, MC.mul qRing (#evalPerm rSemi p, #evalPerm rSemi q)) andalso
              matEq (#ring f5Ctx) (#evalPerm rF5 pq, MC.mul (#ring f5Ctx) (#evalPerm rF5 p, #evalPerm rF5 q))

            (* Character trace agreement across Natural, Seminormal, F_5, and Murnaghan-Nakayama *)
            val chiP = SR.characterOfPerm (lam, p)
            val trNat = matTrace zRing (#evalPerm rNat p)
            val trSemi = matTrace qRing (#evalPerm rSemi p)
            val trF5 = matTrace (#ring f5Ctx) (#evalPerm rF5 p)
            val traceOk =
              trNat = chiP andalso
              rEq (trSemi, R.fromIntInf chiP) andalso
              #equal (#ring f5Ctx) (trF5, FF.ofInt (f5Field, chiP))

            (* Sign-conjugate law: chi^{lambda'}(p) = sgn(p) * chi^lambda(p) *)
            val sgnP = z (Perm.sign p)
            val signOk = SR.characterOfPerm (lamConj, p) = IntInf.* (sgnP, chiP)

            (* Orthogonal trace check for [3,1] and [2,2] *)
            val orthOk =
              #2 (AlgClosure.equal (ac2,
                    matTrace acR (#evalPerm orth31 p),
                    AlgClosure.fromBase (ac2, R.fromIntInf (SR.characterOfPerm ([3, 1], p))))) andalso
              #2 (AlgClosure.equal (ac2,
                    matTrace acR (#evalPerm orth22 p),
                    AlgClosure.fromBase (ac2, R.fromIntInf (SR.characterOfPerm ([2, 2], p)))))

            (* Alternating character splitting law on even permutation e in A_4 *)
            val ePerm = Vector.sub (a4Elts, ei)
            val chiE = SR.characterOfPerm (lam, ePerm)
            val {isSplit, plusVal, minusVal} = SR.altCharacterSplit (lam, ePerm)
            val altOk =
              if isSplit then
                SR.isSelfConjugate lam andalso
                rEq (R.+ (#ratPart plusVal, #ratPart minusVal), R.fromIntInf chiE) andalso
                rEq (R.+ (#sqrtPart plusVal, #sqrtPart minusVal), R.zero)
              else
                rEq (#ratPart plusVal, R.fromIntInf chiE) andalso
                rEq (#ratPart minusVal, R.fromIntInf chiE) andalso
                rEq (#sqrtPart plusVal, R.zero) andalso
                rEq (#sqrtPart minusVal, R.zero)
          in
            Prop.holds (homOk andalso traceOk andalso signOk andalso orthOk andalso altOk)
          end))
    end

  (* ---- 5. ModPGalRep (H102) laws ---- *)
  fun lawModPGalRep () : unit =
    let
      val r5 = MG.makeUnramifiedKisinRing {prime = z 5, inertiaDeg = 1, pPrec = 3, uPrec = 8}
      val r25 = MG.makeUnramifiedKisinRing {prime = z 5, inertiaDeg = 2, pPrec = 2, uPrec = 6}
      val gr5 = MG.kisinCoeffRing r5
      val gr25 = MG.kisinCoeffRing r25
      val e5 = MG.kisinEisenstein r5

      fun mkS5 (xs : int list) : MG.kisin_series =
        MG.kisinFromCoeffs (r5, Vector.fromList (List.map (fn k => GaloisRing.ofInt (gr5, z k)) xs))

      fun sEq (a : MG.kisin_series, b : MG.kisin_series) : bool =
        MG.kisinToCoeffs a = MG.kisinToCoeffs b

      fun matMulK (a : MG.kisin_series MC.mat, b : MG.kisin_series MC.mat) : MG.kisin_series MC.mat =
        Vector.tabulate (2, fn i =>
          Vector.tabulate (2, fn j =>
            MG.kisinAdd (r5,
              MG.kisinMul (r5, Vector.sub (Vector.sub (a, i), 0), Vector.sub (Vector.sub (b, 0), j)),
              MG.kisinMul (r5, Vector.sub (Vector.sub (a, i), 1), Vector.sub (Vector.sub (b, 1), j)))))

      val s0 = mkS5 []
      val s1 = mkS5 [1]
      val sU = mkS5 [0, 1]
      val bkBase = MG.makeBkModule {
        ring = r5, rank = 2, height = 1,
        frobMat = Vector.fromList [
          Vector.fromList [s1, sU],
          Vector.fromList [s0, e5]
        ]
      }
      val baseSlopes = MG.phiNewtonSlopes (MG.bkToEtalePhiModule bkBase)

      (* Etale phi-module functorial slope laws *)
      val bkH2 = MG.makeBkModule {
        ring = r5, rank = 1, height = 2,
        frobMat = Vector.fromList [Vector.fromList [MG.kisinMul (r5, e5, e5)]]
      }
      val phiA = MG.bkToEtalePhiModule bkBase
      val phiB = MG.bkToEtalePhiModule bkH2
      val phiFunctorOk =
        baseSlopes = [(qi 0, 1), (qi 1, 1)] andalso
        MG.phiNewtonSlopes (MG.phiDual (MG.phiDual phiA)) = baseSlopes andalso
        MG.phiNewtonSlopes (MG.phiDual phiA) = [(qi ~1, 1), (qi 0, 1)] andalso
        MG.phiNewtonSlopes (MG.phiDirectSum (phiA, phiB)) = [(qi 0, 1), (qi 1, 1), (qi 2, 1)] andalso
        MG.phiNewtonSlopes (MG.phiTensor (phiA, phiB)) = [(qi 2, 1), (qi 3, 1)]

      val serGen = genMap3 (fn (a, b, c) => (a, b, c))
        (genIntList (4, ~3, 3), genIntList (4, ~3, 3), genIntList (2, ~2, 2))
      fun showSer (a, b, c) =
        "(" ^ showIntList a ^ ", " ^ showIntList b ^ ", " ^ showIntList c ^ ")"

      (* Random crystalline reduction specs for p in {5, 7}, weights [0, k-1], ordinary & supersingular *)
      val crysGen = genMap3 (fn (pIdx, kOff, ap) => (pIdx, kOff, ap))
        (Gen.intRange (0, 1), Gen.intRange (0, 5), Gen.intRange (0, 14))
      fun showCrys (pIdx, kOff, ap) =
        "(pIdx=" ^ Int.toString pIdx ^ ", kOff=" ^ Int.toString kOff ^ ", ap=" ^ Int.toString ap ^ ")"
    in
      Expect.that ("ModPGalRep-etale-phi-functor-slopes", phiFunctorOk);
      runProp ("modp-kisin-frob-and-basis-change-invariance", 20,
        Prop.forAllGen (serGen, showSer) (fn (as1, bs1, cs) =>
          let
            val a = mkS5 as1
            val b = mkS5 bs1
            val c = mkS5 (1 :: cs)
            (* Ring and Frobenius homomorphism laws over W(F_5)[[u]] *)
            val ringOk =
              sEq (MG.kisinAdd (r5, a, b), MG.kisinAdd (r5, b, a)) andalso
              sEq (MG.kisinMul (r5, a, b), MG.kisinMul (r5, b, a)) andalso
              sEq (MG.kisinSub (r5, MG.kisinAdd (r5, a, b), b), a) andalso
              sEq (MG.kisinMul (r5, a, MG.kisinAdd (r5, b, c)),
                   MG.kisinAdd (r5, MG.kisinMul (r5, a, b), MG.kisinMul (r5, a, c)))
            val frobOk =
              sEq (MG.kisinFrobenius (r5, MG.kisinAdd (r5, a, b)),
                   MG.kisinAdd (r5, MG.kisinFrobenius (r5, a), MG.kisinFrobenius (r5, b))) andalso
              sEq (MG.kisinFrobenius (r5, MG.kisinMul (r5, a, b)),
                   MG.kisinMul (r5, MG.kisinFrobenius (r5, a), MG.kisinFrobenius (r5, b)))
            (* Frobenius homomorphism over ramified-residue W(F_25)[[u]] with nontrivial Teichmuller lift *)
            val tGen = GaloisRing.gen gr25
            val uA = MG.kisinFromCoeffs (r25, Vector.fromList [
              GaloisRing.add (gr25, GaloisRing.ofInt (gr25, z (List.nth (as1, 0))), tGen),
              GaloisRing.ofInt (gr25, z (List.nth (as1, 1)))
            ])
            val uB = MG.kisinFromCoeffs (r25, Vector.fromList [
              GaloisRing.ofInt (gr25, z (List.nth (bs1, 0))),
              GaloisRing.add (gr25, tGen, GaloisRing.ofInt (gr25, z (List.nth (bs1, 1))))
            ])
            val frob25Ok =
              sEq (MG.kisinFrobenius (r25, MG.kisinMul (r25, uA, uB)),
                   MG.kisinMul (r25, MG.kisinFrobenius (r25, uA), MG.kisinFrobenius (r25, uB)))

            (* Invertible unitriangular semilinear basis change P = [[1, c0*u], [c1*u, 1 + c0*c1*u^2]] *)
            val x1 = mkS5 [0, List.nth (cs, 0)]
            val x2 = mkS5 [0, List.nth (cs, 1)]
            val loP = Vector.fromList [Vector.fromList [s1, s0], Vector.fromList [x2, s1]]
            val hiP = Vector.fromList [Vector.fromList [s1, x1], Vector.fromList [s0, s1]]
            val pMat = matMulK (loP, hiP)
            val bkCh = MG.bkChangeBasis (bkBase, pMat)
            val phiP = Vector.map (fn row => Vector.map (fn s => MG.kisinFrobenius (r5, s)) row) pMat
            val lhs = matMulK (pMat, MG.bkFrobMatrix bkBase)
            val rhs = matMulK (MG.bkFrobMatrix bkCh, phiP)
            val eqCh =
              sEq (Vector.sub (Vector.sub (lhs, 0), 0), Vector.sub (Vector.sub (rhs, 0), 0)) andalso
              sEq (Vector.sub (Vector.sub (lhs, 0), 1), Vector.sub (Vector.sub (rhs, 0), 1)) andalso
              sEq (Vector.sub (Vector.sub (lhs, 1), 0), Vector.sub (Vector.sub (rhs, 1), 0)) andalso
              sEq (Vector.sub (Vector.sub (lhs, 1), 1), Vector.sub (Vector.sub (rhs, 1), 1))
            val slopesInv = MG.phiNewtonSlopes (MG.bkToEtalePhiModule bkCh) = baseSlopes
          in
            Prop.holds (ringOk andalso frobOk andalso frob25Ok andalso eqCh andalso slopesInv)
          end));
      runProp ("modp-crystalline-fl-and-reduction-laws", 25,
        Prop.forAllGen (crysGen, showCrys) (fn (pIdx, kOff, apRaw) =>
          let
            val p = if pIdx = 0 then 5 else 7
            val k = 2 + (kOff mod p)  (* 2 <= k <= p + 1 *)
            val pI = z p
            val qp = Padic.makeField pI
            val pPow = Padic.pow (qp, Padic.fromInt (qp, pI, 16), z (k - 1))
            val apP = Padic.fromInt (qp, z apRaw, 16)
            val spec : MG.crystalline_spec = {
              prime = pI,
              inertiaDeg = 1,
              hodgeTateWeights = [0, k - 1],
              frobCharPoly = Vector.fromList [pPow, Padic.neg (qp, apP), Padic.fromInt (qp, z 1, 16)],
              lInvariantOpt = NONE
            }
            val rep = MG.reduceCrystallineModP bdg spec
            val flOpt = MG.crystallineToFl spec
            val flBoundaryOk =
              if k - 1 < p - 1 then
                case flOpt of
                  SOME fl => MG.flIsAdmissible fl andalso MG.flTameInertiaWeights fl = [0, k - 1]
                | NONE => false
              else
                not (Option.isSome flOpt)
            val redOk =
              MG.repPrime rep = pI andalso MG.repDim rep = 2 andalso
              (if apRaw mod p <> 0 then
                 (* Ordinary: reducible with product of eigenvalues = 1 mod p *)
                 let
                   val cs = MG.repConstituents rep
                   val ff = FF.init (pI, 1)
                 in
                   not (MG.repIsIrreducible rep) andalso List.length cs = 2 andalso
                   FF.mul (ff, #unramifiedEigenvalue (List.nth (cs, 0)),
                               #unramifiedEigenvalue (List.nth (cs, 1))) = FF.one ff andalso
                   MG.repTameWeights rep = sortInts [0, (k - 1) mod (p - 1)]
                 end
               else
                 (* Supersingular: irreducible 2D with Fontaine-Edixhoven weights *)
                 let
                   val expW = if k = p + 1 then [0, 1] else [0, k - 1]
                 in
                   MG.repIsIrreducible rep andalso
                   List.length (MG.repConstituents rep) = 1 andalso
                   MG.repTameWeights rep = expW
                 end)
          in
            Prop.holds (flBoundaryOk andalso redOk)
          end))
    end

  (* ---- 6. GrpRep (H103) laws ---- *)
  fun lawGrpRep () : unit =
    let
      val gCtx3 = Perm.groupCtx 3
      val gS3 = PermGroup.fromGens grpBdg (3, s3Gens)
      val s3Elts = Vector.fromList (PermGroup.elements grpBdg gS3)
      val gC3 = PermGroup.subgroup grpBdg (gS3, [Perm.fromCycles (3, [[1, 2, 3]])])
      val {transversals, ...} = PermGroup.actionOnCosets grpBdg (gS3, gC3)

      val permQ = GR.permutationRep (qCtx, 3, s3Gens)
      val permF5 = GR.permutationRep (f5Ctx, 3, s3Gens)
      val trivQ = GR.trivial (gCtx3, qCtx, s3Gens)
      val sgnQ = GR.fromLinearChar (gCtx3, qCtx, s3Gens, fn p => qi (Perm.sign p))
      val dsQ = GR.directSum [trivQ, sgnQ]
      val tensQ = GR.tensorProduct (permQ, sgnQ)
      val dualQ = GR.dual permQ
      val detQ = GR.determinantRep permQ
      val sym2Q = GR.symmetricPower bdg (permQ, 2)
      val ext2Q = GR.exteriorPower bdg (permQ, 2)

      (* Maschke decomposition over Q preserves character on every element of S_3 *)
      val maschke = GR.decomposeMaschke bdg factorRatPoly permQ
      val mSum = GR.directSum (#summands maschke)
      val maschkeOk =
        sortInts (List.map GR.degree (#summands maschke)) = [1, 2] andalso
        Option.isSome (MC.invOpt qCtx (#basis maschke)) andalso
        Vector.all (fn g => rEq (GR.character permQ g, GR.character mSum g)) s3Elts

      (* Frobenius reciprocity via Hom_G: dim Hom_{S_3}(Ind_{C_3}^{S_3}(1), permQ) = dim Hom_{C_3}(1, Res permQ) *)
      val c3Gens = [Perm.fromCycles (3, [[1, 2, 3]])]
      val trivC3 = GR.trivial (gCtx3, qCtx, c3Gens)
      val indTriv = GR.induce bdg (trivC3, gCtx3, {
        groupGens = s3Gens,
        cosetReps = transversals,
        inSub = fn p => PermGroup.member (gC3, p),
        toSub = fn p => p
      })
      val resPerm = GR.restrict (permQ, gCtx3, c3Gens, fn p => p)
      val frobHomOk =
        #dim (GR.homSpace bdg (indTriv, permQ)) = #dim (GR.homSpace bdg (trivC3, resPerm))

      val gen = genMap4 (fn (gi, hi, seed, pParams) => (gi, hi, seed, pParams))
        (Gen.intRange (0, Vector.length s3Elts - 1),
         Gen.intRange (0, Vector.length s3Elts - 1),
         Gen.intRange (1, 10000),
         genIntList (6, ~2, 2))
      fun show (gi, hi, seed, pParams) =
        "(" ^ Int.toString gi ^ "," ^ Int.toString hi ^ ",seed=" ^ Int.toString seed ^ "," ^ showIntList pParams ^ ")"
    in
      Expect.that ("GrpRep-Maschke-and-Frobenius-Hom", maschkeOk andalso frobHomOk);
      runProp ("grp-rep-hom-trace-functors-and-equivalence", 20,
        Prop.forAllGen (gen, show) (fn (gi, hi, seed, pParams) =>
          let
            val g = Vector.sub (s3Elts, gi)
            val h = Vector.sub (s3Elts, hi)
            val gh = Perm.compose (g, h)
            val gInv = Perm.inv g
            val conjG = Perm.conjugate (g, h)
            val g2 = Perm.compose (g, g)

            (* Homomorphism and class-function laws *)
            val homOk =
              matEq qRing (GR.eval (permQ, gh), MC.mul qRing (GR.eval (permQ, g), GR.eval (permQ, h))) andalso
              matEq qRing (GR.eval (permQ, Perm.identity 3), idMat qRing 3) andalso
              rEq (GR.character permQ conjG, GR.character permQ g)

            (* Functorial character laws *)
            val chiG = GR.character permQ g
            val chiG2 = GR.character permQ g2
            val chSgn = GR.character sgnQ g
            val funOk =
              rEq (GR.character dsQ g, R.+ (GR.character trivQ g, chSgn)) andalso
              rEq (GR.character tensQ g, R.* (chiG, chSgn)) andalso
              rEq (GR.character dualQ g, GR.character permQ gInv) andalso
              rEq (GR.character detQ g, MC.det qCtx (GR.eval (permQ, g))) andalso
              rEq (R.+ (GR.character sym2Q g, GR.character ext2Q g), R.* (chiG, chiG)) andalso
              rEq (R.- (GR.character sym2Q g, GR.character ext2Q g), chiG2)

            (* Basis change and finite-field equivalence witness *)
            val pQ = mkUnimodular3 qRing pParams
            val permQConj = GR.changeBasis (permQ, pQ)
            val pF5 = mkUnimodular3 (#ring f5Ctx) pParams
            val permF5Conj = GR.changeBasis (permF5, pF5)
            val (eqOpt, _) = GR.isEquivalentFinite bdg f5FF
              (Random.fromSeed (Word64.fromInt seed), permF5, permF5Conj)
            val eqOk =
              rEq (GR.character permQConj g, chiG) andalso
              GR.isIntertwiner (permQConj, permQ, pQ) andalso
              (case eqOpt of
                 SOME qMat =>
                   Option.isSome (MC.invOpt f5Ctx qMat) andalso
                   GR.isIntertwiner (permF5, permF5Conj, qMat)
               | NONE => false)
          in
            Prop.holds (homOk andalso funOk andalso eqOk)
          end))
    end

  val tests =
    Test.describe "math/rep/props"
      [Test.it "law-mod-alg-H99" lawModAlg,
       Test.it "law-meataxe-H99" lawMeatAxe,
       Test.it "law-char-table-H100" lawCharTable,
       Test.it "law-sym-rep-H101" lawSymRep,
       Test.it "law-modp-gal-rep-H102" lawModPGalRep,
       Test.it "law-grp-rep-H103" lawGrpRep]
end

structure RepPropsTestsMain =
  Main (struct val name = "math/rep/props" val tests = RepPropsTests.tests end)
val () = RepPropsTestsMain.main ()
