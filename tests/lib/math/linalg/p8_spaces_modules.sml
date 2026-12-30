(* libraries: test/unit collections rational random math/algebra math/nt math/poly math/realinf sparse/exact math/linalg *)
(* Pillar 8 (P8.M1) acceptance tests for lib/math/linalg Part A:
   SparseMatBridge (H28), VecSpace (H29), PolarSpace (H30, including char 2),
   and ModRng (H59-H60). *)

structure P8SpacesModulesTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure SC = SparseExactCore
  structure SMB = SparseMatBridge
  structure VS = VecSpace
  structure PS = PolarSpace
  structure MR = ModRng

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun intVec (xs : int list) : IntInf.int vector =
    Vector.fromList (List.map z xs)

  fun ratVec (xs : (int * int) list) : R.t vector =
    Vector.fromList (List.map q xs)

  fun ratVecI (xs : int list) : R.t vector =
    Vector.fromList (List.map R.fromInt xs)

  fun intMat (rows : int list list) : IntMat.t =
    IntMat.fromRows (Vector.fromList (List.map intVec rows))

  fun ratMatI (rows : int list list) : RatMat.t =
    RatMat.fromRows (Vector.fromList (List.map ratVecI rows))

  fun ratMatQ (rows : (int * int) list list) : RatMat.t =
    RatMat.fromRows (Vector.fromList (List.map ratVec rows))

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": did not raise"))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.fail (label ^ ": wrong error kind (" ^ msg ^ ")")

  fun matEq (ctx : 'a RC.field_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : bool =
    Vector.length a = Vector.length b andalso
    let
      val eq = #equal (#ring ctx)
      fun goI i =
        if i >= Vector.length a then true
        else
          let
            val ra = Vector.sub (a, i)
            val rb = Vector.sub (b, i)
            fun goJ j =
              if j >= Vector.length ra then true
              else eq (Vector.sub (ra, j), Vector.sub (rb, j)) andalso goJ (j + 1)
          in
            Vector.length ra = Vector.length rb andalso goJ 0 andalso goI (i + 1)
          end
    in
      goI 0
    end

  fun vecEq (ctx : 'a RC.field_ctx) (a : 'a vector, b : 'a vector) : bool =
    Vector.length a = Vector.length b andalso
    let
      val eq = #equal (#ring ctx)
      fun go i =
        if i >= Vector.length a then true
        else eq (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
    in
      go 0
    end

  (* ================================================================ *)
  (* 1. SparseMatBridge (H28)                                         *)
  (* ================================================================ *)

  fun testSparseMatBridge () =
    let
      val bdg = SC.defaultBudget
      val zCtx = RC.intRingCtx
      val qCtx = RC.ratFieldCtx
      val qRing = #ring qCtx
      val f5 = FiniteField.init (z 5, 1)
      val f5Ctx = FiniteField.fieldCtx f5
      val f5Ring = #ring f5Ctx
      fun fe5 n = FiniteField.ofInt (f5, z n)

      (* Round-trip conversions including empty and rectangular shapes *)
      val m1 = intMat [[2, 0, ~4, 6], [0, 0, 0, 0], [1, 3, 0, ~2]]
      val c1 = SMB.intMatToCsr m1
      val m1Back = SMB.csrToIntMat c1
      val z03 = IntMat.zero (0, 3)
      val z30 = IntMat.zero (3, 0)
      val c03 = SMB.intMatToCsr z03
      val c30 = SMB.intMatToCsr z30

      val rm1 = ratMatQ [[(1, 2), (0, 1), (~3, 4)], [(5, 6), (2, 1), (0, 1)]]
      val rc1 = SMB.ratMatToCsr rm1
      val rm1Back = SMB.csrToRatMat rc1
      val (clearedCsr, den) = SMB.clearDenomCsr rc1

      (* Generic MatCtx round-trip over F_5 *)
      val fm = Vector.fromList [
        Vector.fromList [fe5 1, fe5 0, fe5 4],
        Vector.fromList [fe5 2, fe5 3, fe5 0]
      ]
      val fc = SMB.matCtxToCsr f5Ring fm
      val fmBack = SMB.csrToMatCtx f5Ring fc

      (* Structural operations: density, directSum, kronecker, joins, submatrix *)
      val id3 = SMB.identity zCtx 3
      val diagM = SMB.diagonal zCtx (intVec [2, 0, 5])
      val a2 = intMat [[1, 2], [0, 3]]
      val b2 = intMat [[4, 0], [~1, 2]]
      val dsSparse = SMB.directSum zCtx [SMB.intMatToCsr a2, SMB.intMatToCsr b2]
      val dsDense = IntMat.directSum [a2, b2]
      val kronSparse = SMB.kronecker zCtx (SMB.intMatToCsr a2, SMB.intMatToCsr b2)
      val kronDense = IntMat.kronecker (a2, b2)
      val vj = SMB.verticalJoin zCtx [SMB.intMatToCsr a2, SMB.intMatToCsr b2]
      val hj = SMB.horizontalJoin zCtx [SMB.intMatToCsr a2, SMB.intMatToCsr b2]
      val subM = SMB.submatrix zCtx (kronSparse, {rowStart = 1, numRows = 2, colStart = 1, numCols = 2})

      (* Sparse field linear algebra over Q *)
      val aQ = ratMatI [[1, 2, 3, 4], [2, 4, 6, 8], [0, 1, 2, 1]]
      val aQCsr = SMB.ratMatToCsr aQ
      val rkQ = SMB.rank bdg qCtx aQCsr
      val rsQ = SMB.rowSpace bdg qCtx aQCsr
      val lkQ = SMB.leftKernel bdg qCtx aQCsr
      val prodKer = SC.mul qRing (lkQ, aQCsr)

      (* solveLeft, solveAllLeft, solveMatLeft *)
      val rhsOk = ratVecI [1, 3, 5, 5] (* = [1, 0, 1] * aQ *)
      val rhsBad = ratVecI [1, 0, 0, 0]
      val solOk = SMB.solveLeft bdg qCtx (aQCsr, rhsOk)
      val solBad = SMB.solveLeft bdg qCtx (aQCsr, rhsBad)
      val bMat = SMB.ratMatToCsr (ratMatI [[1, 3, 5, 5], [3, 6, 9, 12]])
      val xMatOpt = SMB.solveMatLeft bdg qCtx (aQCsr, bMat)

      (* Sparse integer HNF, SNF, saturated leftKernelInt, modularSolution *)
      val zMat = intMat [[2, 4, 6], [4, 10, 14], [6, 14, 20]]
      val zCsr = SMB.intMatToCsr zMat
      val hSparse = SMB.hnfInt bdg zCsr
      val hDense = IntMat.hnf zMat
      val snfSparse = SMB.snfInt bdg zCsr
      val snfDense = IntMat.elementaryDivisors zMat
      val lkInt = SMB.leftKernelInt bdg zCsr
      val lkIntProd = SC.mul zCtx (lkInt, zCsr)

      (* Saturated integer kernel check: [[2, 4], [1, 2], [3, 6]] has left kernel of rank 2,
         including [1, -2, 0] and [0, 3, -1] (primitive, determinant 1!). *)
      val satTest = intMat [[2, 4], [1, 2], [3, 6]]
      val lkSat = SMB.csrToIntMat (SMB.leftKernelInt bdg (SMB.intMatToCsr satTest))
      val lkSatSnf = IntMat.elementaryDivisors lkSat

      (* Modular solve: x * [[2, 1], [1, 3]] = [4, 7] (mod 12) *)
      val modA = SMB.intMatToCsr (intMat [[2, 1], [1, 3]])
      val modB = intVec [4, 7]
      val modSol = SMB.modularSolution bdg (modA, modB, z 12)
    in
      Expect.that ("int-roundtrip", m1Back = m1);
      Expect.that ("int-0x3-roundtrip", IntMat.rows (SMB.csrToIntMat c03) = 0 andalso IntMat.cols (SMB.csrToIntMat c03) = 3);
      Expect.that ("int-3x0-roundtrip", IntMat.rows (SMB.csrToIntMat c30) = 3 andalso IntMat.cols (SMB.csrToIntMat c30) = 0);
      Expect.that ("rat-roundtrip", rm1Back = rm1);
      Expect.that ("clear-denom-value", den = z 12 andalso SMB.csrToIntMat clearedCsr = intMat [[6, 0, ~9], [10, 24, 0]]);
      Expect.that ("matctx-f5-roundtrip", matEq f5Ctx (fmBack, fm));
      Expect.that ("density-id3", SMB.density id3 = q (1, 3));
      Expect.that ("density-diag", SC.nnz diagM = 2 andalso SMB.density diagM = q (2, 9));
      Expect.that ("directSum-matches-dense", SMB.csrToIntMat dsSparse = dsDense);
      Expect.that ("kronecker-matches-dense", SMB.csrToIntMat kronSparse = kronDense);
      Expect.that ("vjoin-shape", SC.rows vj = 4 andalso SC.cols vj = 2);
      Expect.that ("hjoin-shape", SC.rows hj = 2 andalso SC.cols hj = 4);
      Expect.that ("submatrix-shape", SC.rows subM = 2 andalso SC.cols subM = 2 andalso
        SMB.csrToIntMat subM = intMat [[2, ~2], [0, 12]]);
      Expect.that ("sparse-rank-Q", rkQ = 2);
      Expect.that ("sparse-rowSpace-rows", SC.rows rsQ = 2 andalso SC.cols rsQ = 4);
      Expect.that ("sparse-leftKernel-valid", SC.rows lkQ = 1 andalso SC.nnz prodKer = 0);
      Expect.that ("sparse-solveLeft-ok",
        case solOk of
          SOME x => vecEq qCtx (SC.spmvLeft qRing (x, aQCsr), rhsOk)
        | NONE => false);
      Expect.that ("sparse-solveLeft-inconsistent", not (Option.isSome solBad));
      Expect.that ("sparse-solveMatLeft-ok",
        case xMatOpt of
          SOME xm => SMB.equal qRing (SC.mul qRing (xm, aQCsr), bMat)
        | NONE => false);
      Expect.that ("sparse-hnf-matches-dense", SMB.csrToIntMat hSparse = hDense);
      Expect.that ("sparse-snf-matches-dense", snfSparse = snfDense);
      Expect.that ("sparse-leftKernelInt-zero", SC.rows lkInt = 1 andalso SC.nnz lkIntProd = 0);
      Expect.that ("sparse-leftKernelInt-saturated",
        IntMat.rows lkSat = 2 andalso lkSatSnf = [z 1, z 1]);
      Expect.that ("sparse-modularSolution",
        case modSol of
          SOME xv =>
            let
              val prod = SC.spmvLeft zCtx (xv, modA)
              fun mod12 x = IntInf.mod (x, z 12)
            in
              mod12 (Vector.sub (prod, 0)) = mod12 (Vector.sub (modB, 0)) andalso
              mod12 (Vector.sub (prod, 1)) = mod12 (Vector.sub (modB, 1))
            end
        | NONE => false);
      expectMathError ("submatrix-oob", MathError.Domain, fn () =>
        SMB.submatrix zCtx (id3, {rowStart = 2, numRows = 2, colStart = 0, numCols = 1}));
      expectMathError ("vjoin-mismatch", MathError.DimensionMismatch, fn () =>
        SMB.verticalJoin zCtx [id3, SMB.identity zCtx 2])
    end

  (* ================================================================ *)
  (* 2. VecSpace (H29)                                                *)
  (* ================================================================ *)

  fun testVecSpace () =
    let
      val qCtx = RC.ratFieldCtx
      val f2Ctx = #field RC.gf2FiniteFieldCtx
      val f9 = FiniteField.init (z 3, 2)
      val f9Ctx = FiniteField.fieldCtx f9
      val w9 = FiniteField.gen f9
      val z9 = FiniteField.zero f9
      val o9 = FiniteField.one f9

      (* Subspace sum, meet, Grassmann identity, complement, quotient over Q *)
      val v4 = VS.fullSpace (qCtx, 4)
      val u = VS.subspace (v4, [ratVecI [1, 1, 0, 0], ratVecI [0, 1, 1, 0]])
      val w = VS.subspace (v4, [ratVecI [0, 1, 1, 0], ratVecI [0, 0, 1, 1]])
      val sUW = VS.sum (u, w)
      val mUW = VS.meet (u, w)
      val cU = VS.complement (v4, u)
      val {quot, projection, lift} = VS.quotient (v4, u)
      val testVec = ratVecI [3, ~1, 5, 7]
      val qVec = MathMap.applyHom (projection, testVec)
      val lifted = lift qVec
      val diffInU = Vector.tabulate (4, fn i => R.- (Vector.sub (testVec, i), Vector.sub (lifted, i)))

      (* User basis coordinates (withBasis) vs canonical RREF *)
      val ubSp = VS.withBasis (qCtx, 3, [ratVecI [1, 1, 0], ratVecI [1, ~1, 0]])
      val probe = ratVecI [4, 2, 0] (* = 3*[1,1,0] + 1*[1,-1,0] *)
      val cUser = VS.coordinates (ubSp, probe)
      val recon = VS.fromCoordinates (ubSp, cUser)

      (* Direct sum *)
      val {space = dsSp, inj1, inj2, proj1, proj2} = VS.directSum (u, w)
      val xU = ratVecI [2, 5, 3, 0] (* = 2*[1,1,0,0] + 3*[0,1,1,0] in u *)
      val xW = ratVecI [0, 1, 3, 2] (* = 1*[0,1,1,0] + 2*[0,0,1,1] in w *)
      val img1 = MathMap.applyHom (inj1, xU)
      val img2 = MathMap.applyHom (inj2, xW)
      val sumImg = Vector.tabulate (VS.degree dsSp, fn i => R.+ (Vector.sub (img1, i), Vector.sub (img2, i)))

      (* Dual & annihilator *)
      val {dual = vDual, eval = evalDual, annihilator} = VS.dual v4
      val annU = annihilator u
      val annBasis = VS.basis annU
      val uBasis = VS.basis u
      val annVanishes =
        Vector.all (fn f => Vector.all (fn b => R.isZero (evalDual (f, b))) uBasis) annBasis

      (* Hom space *)
      val hs = VS.homSpace (u, w)
      (* Linear map sending u_0 |-> w_0, u_1 |-> w_0 + w_1 *)
      val matUW = Vector.fromList [ratVecI [1, 0], ratVecI [1, 1]]
      val hVec = #fromMatrix hs matUW
      val hHom = #toHom hs hVec
      val hBack = #fromHom hs (fn x => MathMap.applyHom (hHom, x))
      val preImg = MathMap.preimageHom (hHom, Vector.sub (VS.basis w, 0))

      (* Inner product space: Minkowski indefinite form diag(1, -1, -1, -1) and char-2 non-alternating *)
      val minkGram = Vector.fromList [
        ratVecI [1, 0, 0, 0],
        ratVecI [0, ~1, 0, 0],
        ratVecI [0, 0, ~1, 0],
        ratVecI [0, 0, 0, ~1]
      ]
      val ipMink = VS.innerProductSpace (qCtx, minkGram)
      val lineLight = VS.subspace (ipMink, [ratVecI [1, 1, 0, 0]])
      val linePerp = VS.orthogonalComplement (ipMink, lineLight)

      (* Indefinite form with zero diagonal in Q: [[0,1,0],[1,0,0],[0,0,2]] *)
      val zeroDiagG = Vector.fromList [ratVecI [0, 1, 0], ratVecI [1, 0, 0], ratVecI [0, 0, 2]]
      val ipZD = VS.innerProductSpace (qCtx, zeroDiagG)
      val orthZD = VS.orthogonalBasis ipZD
      fun isOrthBasis (sp : 'a VS.t, b : 'a vector vector) : bool =
        let
          val isZ = #isZero (#ring (VS.field sp))
          val d = Vector.length b
          fun checkI i =
            if i >= d then true
            else
              let
                fun checkJ j =
                  if j >= d then true
                  else if i = j then checkJ (j + 1)
                  else isZ (VS.innerProduct (sp, Vector.sub (b, i), Vector.sub (b, j))) andalso checkJ (j + 1)
              in
                checkJ 0 andalso checkI (i + 1)
              end
        in
          d = VS.dimension sp andalso checkI 0
        end

      (* Char 2: non-alternating diag(1) (+) [[0,1],[1,0]] MUST have orthogonal basis (Albert 1938)! *)
      val f2NonAlt = Vector.fromList [
        Vector.fromList [true, false, false],
        Vector.fromList [false, false, true],
        Vector.fromList [false, true, false]
      ]
      val ipF2NonAlt = VS.innerProductSpace (f2Ctx, f2NonAlt)
      val orthF2NonAlt = VS.orthogonalBasis ipF2NonAlt

      (* Char 2: strictly alternating [[0,1],[1,0]] has NO orthogonal basis -> NONE! *)
      val f2Alt = Vector.fromList [
        Vector.fromList [false, true],
        Vector.fromList [true, false]
      ]
      val ipF2Alt = VS.innerProductSpace (f2Ctx, f2Alt)
      val orthF2Alt = VS.orthogonalBasis ipF2Alt

      (* Subspace over F_9 *)
      val sp9 = VS.fromGenerators (f9Ctx, 3, [
        Vector.fromList [o9, w9, z9],
        Vector.fromList [z9, o9, w9]
      ])
    in
      Expect.that ("grassmann-dim",
        VS.dimension sUW + VS.dimension mUW = VS.dimension u + VS.dimension w andalso
        VS.dimension sUW = 3 andalso VS.dimension mUW = 1);
      Expect.that ("complement-props",
        VS.equal (VS.sum (u, cU), v4) andalso VS.dimension (VS.meet (u, cU)) = 0);
      Expect.that ("quotient-props",
        VS.dimension quot = 2 andalso VS.isAbstract quot andalso
        VS.member (u, diffInU) andalso
        vecEq qCtx (MathMap.applyHom (projection, lifted), qVec) andalso
        Vector.all R.isZero (MathMap.applyHom (projection, Vector.sub (uBasis, 0))));
      Expect.that ("withBasis-coords",
        vecEq qCtx (cUser, ratVecI [3, 1]) andalso vecEq qCtx (recon, probe) andalso
        VS.equal (ubSp, VS.fromGenerators (qCtx, 3, [ratVecI [1, 0, 0], ratVecI [0, 1, 0]])));
      Expect.that ("directSum-props",
        VS.dimension dsSp = 4 andalso
        vecEq qCtx (MathMap.applyHom (proj1, sumImg), xU) andalso
        vecEq qCtx (MathMap.applyHom (proj2, sumImg), xW));
      Expect.that ("dual-annihilator",
        VS.dimension vDual = 4 andalso VS.dimension annU = 2 andalso annVanishes);
      Expect.that ("homSpace-props",
        VS.dimension (#space hs) = 4 andalso vecEq qCtx (hBack, hVec) andalso
        (case preImg of SOME px => vecEq qCtx (MathMap.applyHom (hHom, px), Vector.sub (VS.basis w, 0)) | NONE => false));
      Expect.that ("minkowski-light-self-perp",
        VS.dimension linePerp = 3 andalso VS.isSubspace (lineLight, linePerp));
      Expect.that ("orthBasis-zero-diag-Q",
        case orthZD of SOME b => isOrthBasis (ipZD, b) | NONE => false);
      Expect.that ("orthBasis-char2-nonalternating",
        case orthF2NonAlt of SOME b => isOrthBasis (ipF2NonAlt, b) | NONE => false);
      Expect.that ("orthBasis-char2-alternating-none", not (Option.isSome orthF2Alt));
      Expect.that ("vecspace-f9-dim", VS.dimension sp9 = 2);
      expectMathError ("withBasis-dependent", MathError.Singular, fn () =>
        VS.withBasis (qCtx, 2, [ratVecI [1, 2], ratVecI [2, 4]]))
    end

  (* ================================================================ *)
  (* 3. PolarSpace (H30) - Symplectic, Unitary, Orthogonal & Char 2!  *)
  (* ================================================================ *)

  fun verifyWitt (label : string, p : 'a PS.t) : unit =
    let
      val ctx = PS.field p
      val r = #ring ctx
      val wd = PS.wittDecomposition p
      val rad = #radical wd
      val hyps = #hyperbolicPairs wd
      val aniso = #anisotropic wd
      val n = PS.dimension p
      val totalVecs = Vector.length rad + 2 * List.length hyps + Vector.length aniso
      val isZ = #isZero r
      val eq = #equal r
      val oneV = #one r
      fun isZeroQ v =
        case PS.kind p of
          PS.OrthogonalQuad => isZ (PS.evalQuad (p, v))
        | _ => isZ (PS.evalBilinear (p, v, v))
      val hypsValid = List.all (fn (e, f) =>
        isZeroQ e andalso isZeroQ f andalso eq (PS.evalBilinear (p, e, f), oneV)) hyps
      (* Pairwise orthogonality between distinct hyperbolic planes *)
      fun hypsMutOrth [] = true
        | hypsMutOrth ((e1, f1) :: rest) =
            List.all (fn (e2, f2) =>
              isZ (PS.evalBilinear (p, e1, e2)) andalso isZ (PS.evalBilinear (p, e1, f2)) andalso
              isZ (PS.evalBilinear (p, f1, e2)) andalso isZ (PS.evalBilinear (p, f1, f2))) rest
            andalso hypsMutOrth rest
      (* Hyperbolic pairs orthogonal to anisotropic core and radical *)
      val hypOrthAniso = List.all (fn (e, f) =>
        Vector.all (fn a => isZ (PS.evalBilinear (p, e, a)) andalso isZ (PS.evalBilinear (p, f, a))) aniso andalso
        Vector.all (fn rv => isZ (PS.evalBilinear (p, e, rv)) andalso isZ (PS.evalBilinear (p, f, rv))) rad) hyps
      val radZero = Vector.all (fn rv => isZeroQ rv) rad
      val mti = PS.maximalTotallyIsotropic p
      val mtiOk = VS.dimension mti = Vector.length rad + List.length hyps andalso PS.isTotallySingular (p, mti)
      val {transform, standardForm, ...} = PS.transformForm p
      val detNz = n = 0 orelse not (isZ (MatCtx.det ctx transform))
    in
      Expect.that (label ^ "-dim-sum", totalVecs = n);
      Expect.that (label ^ "-hyps-valid", hypsValid);
      Expect.that (label ^ "-hyps-mut-orth", hypsMutOrth hyps);
      Expect.that (label ^ "-hyp-orth-aniso-rad", hypOrthAniso andalso radZero);
      Expect.that (label ^ "-max-tot-iso", mtiOk);
      Expect.that (label ^ "-transform-inv", detNz andalso Vector.length standardForm = n)
    end

  fun testPolarSpace () =
    let
      val qCtx = RC.ratFieldCtx
      val f2FF = RC.gf2FiniteFieldCtx
      val f2Ctx = #field f2FF

      (* 3a. Symplectic space over Q (degenerate 5x5 of rank 4) *)
      val symp5 = PS.symplectic (qCtx, Vector.fromList [
        ratVecI [0, 2, 0, 1, 0],
        ratVecI [~2, 0, 3, 0, 0],
        ratVecI [0, ~3, 0, 1, 0],
        ratVecI [~1, 0, ~1, 0, 0],
        ratVecI [0, 0, 0, 0, 0]
      ])
      val {transform = pSymp, standardForm = stdSymp, ...} = PS.transformForm symp5
      val sympStdSpace = PS.symplectic (qCtx, stdSymp)

      (* 3b. Unitary spaces over F_4 (char 2!) and F_9 (odd char!) *)
      val f4 = FiniteField.init (z 2, 2)
      val f4FF = FiniteField.finiteFieldCtx f4
      val f4Ctx = #field f4FF
      val w4 = FiniteField.gen f4
      val w4c = FiniteField.frobenius (f4, w4, 1)
      val z4 = FiniteField.zero f4
      val o4 = FiniteField.one f4
      (* 4x4 Hermitian matrix over F_4 *)
      val u4Mat = Vector.fromList [
        Vector.fromList [o4, w4, z4, o4],
        Vector.fromList [w4c, z4, o4, z4],
        Vector.fromList [z4, o4, o4, w4],
        Vector.fromList [o4, z4, w4c, o4]
      ]
      val u4Sp = PS.unitaryFinite (f4FF, u4Mat)
      val {transform = pU4, standardForm = stdU4, ...} = PS.transformForm u4Sp
      val u4StdSp = PS.unitaryFinite (f4FF, stdU4)

      val f9 = FiniteField.init (z 3, 2)
      val f9FF = FiniteField.finiteFieldCtx f9
      val f9Ctx = #field f9FF
      val w9 = FiniteField.gen f9
      val w9c = FiniteField.frobenius (f9, w9, 1)
      val z9 = FiniteField.zero f9
      val o9 = FiniteField.one f9
      (* 3x3 nondegenerate Hermitian matrix over F_9 (odd dim => wittIndex = 1, aniso dim = 1!) *)
      val u3Mat = Vector.fromList [
        Vector.fromList [o9, w9, z9],
        Vector.fromList [w9c, o9, o9],
        Vector.fromList [z9, o9, o9]
      ]
      val u3Sp = PS.unitaryFinite (f9FF, u3Mat)
      val {transform = pU3, standardForm = stdU3, ...} = PS.transformForm u3Sp
      val u3StdSp = PS.unitaryFinite (f9FF, stdU3)

      (* 3c. Characteristic 2 Quadratic Forms (OrthogonalQuad) over F_2 and F_4! *)
      fun bMat rows = Vector.fromList (List.map (fn r => Vector.fromList (List.map (fn x => x <> 0) r)) rows)
      (* Elliptic plane over F_2: Q(x, y) = x^2 + x*y + y^2 -> Arf = 1, Minus, wittIndex = 0 *)
      val ellF2 = PS.orthogonalQuadFinite (f2FF, bMat [[1, 1], [0, 1]])
      (* Hyperbolic plane over F_2: Q(x, y) = x*y -> Arf = 0, Plus, wittIndex = 1 *)
      val hypF2 = PS.orthogonalQuadFinite (f2FF, bMat [[0, 1], [0, 0]])
      (* Direct sum of TWO elliptic planes over F_2 (dim 4): Arf = 1 + 1 = 0 => Plus, wittIndex = 2! *)
      val twoEllF2 = PS.orthogonalQuadFinite (f2FF, bMat [
        [1, 1, 0, 0],
        [0, 1, 0, 0],
        [0, 0, 1, 1],
        [0, 0, 0, 1]
      ])
      (* Scramble twoEllF2 by invertible matrix in GL_4(F_2) to test non-block-diagonal input! *)
      val scramF2 = bMat [[1, 1, 0, 1], [0, 1, 1, 0], [0, 0, 1, 1], [1, 0, 0, 1]]
      val scramMat = MatCtx.mul (#ring f2Ctx) (MatCtx.mul (#ring f2Ctx) (scramF2, PS.quadMatrix twoEllF2), MatCtx.transpose scramF2)
      val twoEllScrambled = PS.orthogonalQuadFinite (f2FF, scramMat)
      val {transform = pTwoEll, standardForm = stdTwoEll, ...} = PS.transformForm twoEllScrambled
      val twoEllStd = PS.orthogonalQuadFinite (f2FF, stdTwoEll)

      (* Parabolic dim 3 over F_2: Q(x, y, z) = x^2 + xy + y^2 + z^2 -> wittIndex = 1, rad(B) = 1, rad(Q) = 0! *)
      val paraF2 = PS.orthogonalQuadFinite (f2FF, bMat [
        [1, 1, 0],
        [0, 1, 0],
        [0, 0, 1]
      ])

      (* Singular char-2 form: Q(x1, x2, x3, x4) = x1*x2 + x3^2 + x4^2 -> dim(rad B) = 2, dim(rad Q) = 1 *)
      val singF2 = PS.orthogonalQuadFinite (f2FF, bMat [
        [0, 1, 0, 0],
        [0, 0, 0, 0],
        [0, 0, 1, 0],
        [0, 0, 0, 1]
      ])

      (* Quadratic form over F_4 (char 2, degree 2!): Q(x, y) = x^2 + xy + w4*y^2 (Tr(w4) = w4 + w4^2 = 1 => Minus!) *)
      val ellF4 = PS.orthogonalQuadFinite (f4FF, Vector.fromList [
        Vector.fromList [o4, o4],
        Vector.fromList [z4, w4]
      ])
      (* Q(x, y) = x^2 + xy + y^2 over F_4: Tr(1) = 1 + 1 = 0 => Plus (hyperbolic over F_4 even though elliptic over F_2!) *)
      val splitF4 = PS.orthogonalQuadFinite (f4FF, Vector.fromList [
        Vector.fromList [o4, o4],
        Vector.fromList [z4, o4]
      ])
      (* Quadratic form over F_8 (char 2, odd degree 3) and F_16 (char 2, even degree 4):
         tests Artin-Schreier closed-form solver for degree 3 and degree 4! *)
      val f8 = FiniteField.init (z 2, 3)
      val f8FF = FiniteField.finiteFieldCtx f8
      val w8 = FiniteField.gen f8
      val o8 = FiniteField.one f8
      val z8 = FiniteField.zero f8
      val qF8Dim4 = PS.orthogonalQuadFinite (f8FF, Vector.fromList [
        Vector.fromList [o8, o8, z8, z8],
        Vector.fromList [z8, o8, z8, z8],
        Vector.fromList [z8, z8, w8, o8],
        Vector.fromList [z8, z8, z8, w8]
      ])
      val f16 = FiniteField.init (z 2, 4)
      val f16FF = FiniteField.finiteFieldCtx f16
      val w16 = FiniteField.gen f16
      val o16 = FiniteField.one f16
      val z16 = FiniteField.zero f16
      val qF16Dim4 = PS.orthogonalQuadFinite (f16FF, Vector.fromList [
        Vector.fromList [o16, o16, z16, z16],
        Vector.fromList [z16, w16, z16, z16],
        Vector.fromList [z16, z16, w16, o16],
        Vector.fromList [z16, z16, z16, o16]
      ])
      (* Unitary space over F_49 = F_{7^2} (tests Pohlig-Hellman + BSGS norm solver for q - 1 = 6 = 2*3!) *)
      val f49 = FiniteField.init (z 7, 2)
      val f49FF = FiniteField.finiteFieldCtx f49
      val w49 = FiniteField.gen f49
      val w49c = FiniteField.frobenius (f49, w49, 1)
      val o49 = FiniteField.one f49
      val z49 = FiniteField.zero f49
      val u49Sp = PS.unitaryFinite (f49FF, Vector.fromList [
        Vector.fromList [o49, w49, z49],
        Vector.fromList [w49c, FiniteField.ofInt (f49, z 3), o49],
        Vector.fromList [z49, o49, FiniteField.ofInt (f49, z 2)]
      ])
      val {transform = pU49, standardForm = stdU49, ...} = PS.transformForm u49Sp
      val u49Std = PS.unitaryFinite (f49FF, stdU49)
      (* Zero-dimensional polar space edge case *)
      val zeroSymp = PS.symplectic (qCtx, Vector.fromList [])

      (* 3d. Orthogonal over odd finite field F_5 *)
      val f5 = FiniteField.init (z 5, 1)
      val f5FF = FiniteField.finiteFieldCtx f5
      fun f5Mat rows = Vector.fromList (List.map (fn r => Vector.fromList (List.map (fn x => FiniteField.ofInt (f5, z x)) r)) rows)
      (* Over F_5: -1 = 4 = 2^2 is a square, 2 is a non-square.
         diag(1, 1) has det = 1, -det = 4 (square) => Plus (wittIndex 1)
         diag(1, 2) has det = 2, -det = 3 (non-square) => Minus (wittIndex 0)
         diag(1, 1, 2) in dim 3 => Zero (wittIndex 1, aniso dim 1)
         diag(1, 2, 2, 2) in dim 4: det = 8 = 3 (non-square), (-1)^2 * det = 3 (non-square) => Minus (wittIndex 1) *)
      val o5Plus = PS.orthogonalSymFinite (f5FF, f5Mat [[1, 0], [0, 1]])
      val o5Minus = PS.orthogonalSymFinite (f5FF, f5Mat [[1, 0], [0, 2]])
      val o5Zero = PS.orthogonalSymFinite (f5FF, f5Mat [[1, 0, 0], [0, 1, 0], [0, 0, 2]])
      val o5Dim4Minus = PS.orthogonalSymFinite (f5FF, f5Mat [[1, 0, 0, 0], [0, 2, 0, 0], [0, 0, 2, 0], [0, 0, 0, 2]])
      val {transform = pO5, standardForm = stdO5, ...} = PS.transformForm o5Dim4Minus
      val o5Std = PS.orthogonalSymFinite (f5FF, stdO5)

      (* 3e. Rational orthogonal spaces with QuadForm.solve *)
      val qPosDef = PS.orthogonalRat (ratMatI [[1, 0, 0], [0, 1, 0], [0, 0, 1]])
      val qIsoTernary = PS.orthogonalRat (ratMatI [[1, 0, 0], [0, 2, 0], [0, 0, ~3]])
      val qAnisoTernary = PS.orthogonalRat (ratMatI [[1, 0, 0], [0, 1, 0], [0, 0, ~3]])
      val qSplit4 = PS.orthogonalRat (ratMatI [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, ~1, 0], [0, 0, 0, ~1]])
    in
      verifyWitt ("symp5", symp5);
      Expect.that ("symp5-invariants",
        VS.dimension (PS.radical symp5) = 1 andalso not (PS.isNondegenerate symp5) andalso
        PS.wittIndex symp5 = 2 andalso PS.isIsometryBetween (sympStdSpace, symp5, pSymp));

      verifyWitt ("unitary-F4-dim4", u4Sp);
      Expect.that ("unitary-F4-witt", PS.wittIndex u4Sp = 2 andalso PS.isNondegenerate u4Sp andalso
        PS.isIsometryBetween (u4StdSp, u4Sp, pU4));

      verifyWitt ("unitary-F9-dim3", u3Sp);
      Expect.that ("unitary-F9-witt", PS.wittIndex u3Sp = 1 andalso PS.isNondegenerate u3Sp andalso
        PS.isIsometryBetween (u3StdSp, u3Sp, pU3));

      verifyWitt ("ell-F2", ellF2);
      Expect.that ("ell-F2-arf-minus",
        PS.wittIndex ellF2 = 0 andalso not (PS.isIsotropic ellF2) andalso
        PS.arfInvariantOpt ellF2 = SOME 1 andalso PS.formType ellF2 = PS.Minus);

      verifyWitt ("hyp-F2", hypF2);
      Expect.that ("hyp-F2-arf-plus",
        PS.wittIndex hypF2 = 1 andalso PS.isIsotropic hypF2 andalso
        PS.arfInvariantOpt hypF2 = SOME 0 andalso PS.formType hypF2 = PS.Plus);

      verifyWitt ("twoEll-F2", twoEllF2);
      verifyWitt ("twoEll-F2-scrambled", twoEllScrambled);
      Expect.that ("twoEll-F2-splits-plus",
        PS.wittIndex twoEllF2 = 2 andalso PS.arfInvariantOpt twoEllF2 = SOME 0 andalso PS.formType twoEllF2 = PS.Plus andalso
        PS.wittIndex twoEllScrambled = 2 andalso PS.arfInvariantOpt twoEllScrambled = SOME 0 andalso
        PS.isIsometryBetween (twoEllStd, twoEllScrambled, pTwoEll));

      verifyWitt ("para-F2-dim3", paraF2);
      Expect.that ("para-F2-nonsingular-degenerate",
        VS.dimension (PS.bilinearRadical paraF2) = 1 andalso VS.dimension (PS.radical paraF2) = 0 andalso
        not (PS.isNondegenerate paraF2) andalso not (PS.isSingular paraF2) andalso
        PS.wittIndex paraF2 = 1 andalso PS.formType paraF2 = PS.Zero);

      verifyWitt ("sing-F2-dim4", singF2);
      Expect.that ("sing-F2-radicals",
        VS.dimension (PS.bilinearRadical singF2) = 2 andalso VS.dimension (PS.radical singF2) = 1 andalso
        PS.isSingular singF2 andalso PS.wittIndex singF2 = 1);

      verifyWitt ("ell-F4", ellF4);
      verifyWitt ("split-F4", splitF4);
      verifyWitt ("qF8-dim4", qF8Dim4);
      verifyWitt ("qF16-dim4", qF16Dim4);
      verifyWitt ("unitary-F49-dim3", u49Sp);
      verifyWitt ("zero-symp", zeroSymp);
      Expect.that ("F4-arf-and-splitting",
        PS.arfInvariantOpt ellF4 = SOME 1 andalso PS.formType ellF4 = PS.Minus andalso PS.wittIndex ellF4 = 0 andalso
        PS.arfInvariantOpt splitF4 = SOME 0 andalso PS.formType splitF4 = PS.Plus andalso PS.wittIndex splitF4 = 1);
      Expect.that ("F8-F16-char2-witt",
        Option.isSome (PS.arfInvariantOpt qF8Dim4) andalso
        Option.isSome (PS.arfInvariantOpt qF16Dim4) andalso
        PS.wittIndex qF16Dim4 = 2 andalso PS.arfInvariantOpt qF16Dim4 = SOME 0);
      Expect.that ("unitary-F49-isometry",
        PS.wittIndex u49Sp = 1 andalso PS.isIsometryBetween (u49Std, u49Sp, pU49));

      (* Check Q(u+v) = Q(u) + Q(v) + B(u,v) in char 2 *)
      let
        val uV = Vector.fromList [o4, w4]
        val vV = Vector.fromList [w4, o4]
        val uv = Vector.fromList [FiniteField.add (f4, o4, w4), FiniteField.add (f4, w4, o4)]
        val lhs = PS.evalQuad (ellF4, uv)
        val rhs = FiniteField.add (f4, FiniteField.add (f4, PS.evalQuad (ellF4, uV), PS.evalQuad (ellF4, vV)),
                                   PS.evalBilinear (ellF4, uV, vV))
      in
        Expect.that ("char2-polar-identity", lhs = rhs)
      end;

      verifyWitt ("O5-plus", o5Plus);
      verifyWitt ("O5-minus", o5Minus);
      verifyWitt ("O5-zero", o5Zero);
      verifyWitt ("O5-dim4-minus", o5Dim4Minus);
      Expect.that ("O5-types",
        PS.formType o5Plus = PS.Plus andalso PS.wittIndex o5Plus = 1 andalso
        PS.formType o5Minus = PS.Minus andalso PS.wittIndex o5Minus = 0 andalso
        PS.formType o5Zero = PS.Zero andalso PS.wittIndex o5Zero = 1 andalso
        PS.formType o5Dim4Minus = PS.Minus andalso PS.wittIndex o5Dim4Minus = 1 andalso
        PS.isIsometryBetween (o5Std, o5Dim4Minus, pO5));

      verifyWitt ("Q-posdef", qPosDef);
      verifyWitt ("Q-iso-ternary", qIsoTernary);
      verifyWitt ("Q-aniso-ternary", qAnisoTernary);
      verifyWitt ("Q-split4", qSplit4);
      Expect.that ("Q-witt-indices",
        PS.wittIndex qPosDef = 0 andalso not (PS.isIsotropic qPosDef) andalso
        PS.wittIndex qIsoTernary = 1 andalso PS.isIsotropic qIsoTernary andalso
        PS.wittIndex qAnisoTernary = 0 andalso not (PS.isIsotropic qAnisoTernary) andalso
        PS.wittIndex qSplit4 = 2);
      expectMathError ("symp-nonskew", MathError.Domain, fn () =>
        PS.symplectic (qCtx, Vector.fromList [ratVecI [1, 0], ratVecI [0, 1]]))
    end

  (* ================================================================ *)
  (* 4. ModRng (H59-H60)                                              *)
  (* ================================================================ *)

  fun testModRng () =
    let
      (* Z-modules: submodules, meet, sum, quotient, SNF invariants, torsion, Hom *)
      val z3 = MR.freeZ 3
      val s1 = MR.submodule (z3, [intVec [2, 0, 0], intVec [0, 3, 0]])
      val s2 = MR.submodule (z3, [intVec [6, 0, 0], intVec [0, 2, 0], intVec [0, 0, 5]])
      val inter = MR.meet (s1, s2) (* 6Z (+) 6Z (+) 0 *)
      val sumS = MR.sum (s1, s2)   (* 2Z (+) Z (+) 5Z *)

      (* Finitely presented Z-module with torsion + free rank: Z^3 / <(2, 4, 0), (0, 6, 0)>
         SNF of [[2, 4, 0], [0, 6, 0]] is [2, 6], so M ~= Z/2Z (+) Z/6Z (+) Z! *)
      val relMat = intMat [[2, 4, 0], [0, 6, 0]]
      val mPres = MR.fromIntRelations (3, relMat)
      val invs = MR.invariantFactors mPres
      val elDivs = MR.elementaryDivisorsZ mPres
      val tors = MR.torsionSubmodule mPres
      val ab = MR.toAbelianGroup mPres

      (* Quotient & First Isomorphism Theorem *)
      val mSrc = MR.fromIntRelations (2, intMat [[4, 0], [0, 6]]) (* Z/4Z (+) Z/6Z *)
      val mDst = MR.fromIntRelations (2, intMat [[2, 0], [0, 3]]) (* Z/2Z (+) Z/3Z *)
      val projHom = MR.homFromImages (mSrc, mDst, [intVec [1, 0], intVec [0, 1]])
      val kerH = MR.kernel projHom
      val imgH = MR.image projHom
      val {quot = qKer, ...} = MR.quotient (mSrc, kerH)

      (* Hom_Z(Z/4Z, Z/6Z) ~= Z/2Z *)
      val z4 = MR.fromIntRelations (1, intMat [[4]])
      val z6 = MR.fromIntRelations (1, intMat [[6]])
      val z1 = MR.freeZ 1
      val hom46 = MR.homSpace (z4, z6)
      val hom4Z = MR.homSpace (z4, z1)
      (* Hom_Z(Z (+) Z/2Z, Z (+) Z/4Z) ~= Z (+) Z/2Z (+) Z/4Z *)
      val mA = #module (MR.directSum (z1, MR.fromIntRelations (1, intMat [[2]])))
      val mB = #module (MR.directSum (z1, z4))
      val homAB = MR.homSpace (mA, mB)

      (* K[x]-module over Euclidean PID F_5[x]! *)
      val f5 = FiniteField.init (z 5, 1)
      val f5Ctx = FiniteField.fieldCtx f5
      val pxCtx = PolyCtx.polyEuclideanCtx f5Ctx
      fun p5 cs = PolyCtx.normalize (#ring f5Ctx) (Vector.fromList (List.map (fn n => FiniteField.ofInt (f5, z n)) cs))
      (* M = F_5[x]^2 / <(x^2 - 1, 0), (0, (x-1)(x-2))>:
         gcd(x^2 - 1, (x-1)(x-2)) = x - 1; lcm = (x-1)(x+1)(x-2) = x^3 - 2x^2 - x + 2 *)
      val r1 = Vector.fromList [p5 [4, 0, 1], p5 []]       (* x^2 - 1 = x^2 + 4 mod 5 *)
      val r2 = Vector.fromList [p5 [], p5 [2, 2, 1]]       (* (x-1)(x-2) = x^2 - 3x + 2 = x^2 + 2x + 2 mod 5 *)
      val mPoly = MR.fromRelations (pxCtx, 2, [r1, r2])
      val polyInvs = MR.invariantFactors mPoly

      (* General ring module over Z/12Z (non-domain!) *)
      val z12 = Zn.make (z 12)
      val z12Ctx = Zn.ringCtx z12
      val rm1 = MR.freeOverRing (z12Ctx, 2)
      val rm2 = MR.freeOverRing (z12Ctx, 3)
      val rmSum = MR.ringDirectSum (rm1, rm2)
      val rmCtx = MR.ringModCtx rm1
      val mat12 = Vector.fromList [
        Vector.fromList [Zn.ofInt (z12, z 2), Zn.ofInt (z12, z 3), Zn.ofInt (z12, z 1)],
        Vector.fromList [Zn.ofInt (z12, z 4), Zn.ofInt (z12, z 5), Zn.ofInt (z12, z 0)]
      ]
      val rmHom = MR.ringHomFromMatrix (rm1, rm2, mat12)
      val rmOut = MathMap.applyHom (rmHom, Vector.fromList [Zn.ofInt (z12, z 3), Zn.ofInt (z12, z 2)])
    in
      Expect.that ("mod-meet-6Z-6Z",
        MR.member (inter, intVec [6, 6, 0]) andalso not (MR.member (inter, intVec [2, 0, 0])) andalso
        not (MR.member (inter, intVec [0, 3, 0])) andalso MR.freeRank inter = 2);
      Expect.that ("mod-sum",
        MR.member (sumS, intVec [2, 1, 5]) andalso not (MR.member (sumS, intVec [1, 0, 0])) andalso
        MR.freeRank sumS = 3);
      Expect.that ("mod-snf-invariants",
        invs = [z 2, z 6] andalso elDivs = [(z 2, 1), (z 2, 1), (z 3, 1)] andalso
        MR.freeRank mPres = 1 andalso not (MR.isFree mPres));
      Expect.that ("mod-torsion-submodule",
        MR.freeRank tors = 0 andalso MR.invariantFactors tors = [z 2, z 6]);
      Expect.that ("mod-toAbelianGroup",
        AbelianGroup.freeRank ab = 1 andalso AbelianGroup.invariants ab = [z 2, z 6]);
      Expect.that ("mod-first-iso-thm",
        MR.invariantFactors qKer = MR.invariantFactors imgH andalso
        MR.freeRank qKer = MR.freeRank imgH andalso
        MR.invariantFactors kerH = [z 2, z 2]);
      Expect.that ("hom-Z4-Z6",
        MR.freeRank (#module hom46) = 0 andalso MR.invariantFactors (#module hom46) = [z 2] andalso
        (let
           val gHom = #toHom hom46 (intVec [1])
           val img1 = MR.applyHom (gHom, intVec [1])
         in
           MR.equalElem (z6, img1, intVec [3])
         end));
      Expect.that ("hom-Z4-Z-zero", MR.isZero (#module hom4Z));
      Expect.that ("hom-mixed-AB",
        MR.freeRank (#module homAB) = 1 andalso MR.invariantFactors (#module homAB) = [z 2, z 4]);
      Expect.that ("mod-F5x-invariants",
        List.length polyInvs = 2 andalso
        PolyCtx.degree (List.nth (polyInvs, 0)) = 1 andalso
        PolyCtx.degree (List.nth (polyInvs, 1)) = 3 andalso
        MR.freeRank mPoly = 0);
      Expect.that ("ringMod-Z12",
        MR.ringModRank rmSum = 5 andalso #isFree rmCtx andalso
        Vector.length rmOut = 3 andalso
        Zn.lift (Vector.sub (rmOut, 0)) = z 2 andalso (* 3*2 + 2*4 = 14 = 2 mod 12 *)
        Zn.lift (Vector.sub (rmOut, 1)) = z 7 andalso (* 3*3 + 2*5 = 19 = 7 mod 12 *)
        Zn.lift (Vector.sub (rmOut, 2)) = z 3);       (* 3*1 + 2*0 = 3 mod 12 *)
      expectMathError ("hom-bad-relations", MathError.Domain, fn () =>
        MR.homFromImages (z4, z6, [intVec [1]])) (* 4*1 = 4 <> 0 mod 6! *)
    end

  val tests =
    Test.describe "math/linalg/p8-spaces-modules"
      [Test.it "sparse-mat-bridge-H28" testSparseMatBridge,
       Test.it "vec-space-H29" testVecSpace,
       Test.it "polar-space-H30" testPolarSpace,
       Test.it "mod-rng-H59-H60" testModRng]
end

structure P8SpacesModulesTestMain =
  Main (struct val name = "math/linalg/p8-spaces-modules" val tests = P8SpacesModulesTest.tests end)
val () = P8SpacesModulesTestMain.main ()
