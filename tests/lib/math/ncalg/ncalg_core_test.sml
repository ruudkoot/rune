(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/linalg sparse/exact *)
(* Pillar 2 Milestone P2.M1 acceptance tests for lib/math/ncalg:
   NcalgBudget, GenAlg (H88), StructConstAlg (H89), AssocAlgExt (H90),
   MatAlg (H92), and GroupAlg (H93), cross-checked against GAP 4.12.1,
   PARI/GP 2.19.1, and exact algebraic self-verifiers. *)

structure NcalgCoreTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure E = MathError
  structure VS = VecSpace
  structure NB = NcalgBudget
  structure GA = GenAlg
  structure SC = StructConstAlg
  structure AE = AssocAlgExt
  structure MA = MatAlg
  structure GrA = GroupAlg

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)
  fun qI (n : int) : R.t = R.fromInt n

  fun ratVec (xs : int list) : R.t vector =
    Vector.fromList (List.map qI xs)

  fun ratMat (rows : int list list) : R.t MatCtx.mat =
    Vector.fromList (List.map ratVec rows)

  fun gf2Vec (xs : int list) : bool vector =
    Vector.fromList (List.map (fn x => x mod 2 <> 0) xs)

  fun gf2Mat (rows : int list list) : bool MatCtx.mat =
    Vector.fromList (List.map gf2Vec rows)

  fun expectMathError (label : string, expected : E.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": did not raise"))
    handle E.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.fail (label ^ ": wrong kind (" ^ E.kindToString kind ^ ": " ^ msg ^ ")")

  fun sortInts (xs : int list) : int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if x <= y then x :: y :: ys else y :: ins (x, ys)
    in
      List.foldl ins [] xs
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

  fun matEq (ctx : 'a RC.field_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : bool =
    Vector.length a = Vector.length b andalso
    let
      fun go i =
        if i >= Vector.length a then true
        else vecEq ctx (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
    in
      go 0
    end

  fun factorRatPoly (p : R.t PolyCtx.poly) : (R.t PolyCtx.poly * int) list =
    let val (_, fs) = PolyFactor.factorRatPoly (RatPoly.fromCoeffs p) in
      List.map (fn (f, e) => (RatPoly.toCoeffs f, e)) fs
    end

  fun factorFinitePoly (ffCtx : 'k RC.finite_field_ctx) (p : 'k PolyCtx.poly) : ('k PolyCtx.poly * int) list =
    #2 (PolyCtx.factorFiniteField ffCtx p)

  (* ---- Algebraic constructors for tests ---- *)

  (* Hamilton quaternions (-1, -1)_Q: basis 1, i, j, k *)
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

  (* Octonions O over Q via Fano-plane oriented triples:
     (1,2,3), (1,4,5), (1,7,6), (2,4,6), (2,5,7), (3,4,7), (3,6,5) *)
  fun mkOctonionProds () : R.t vector vector vector =
    let
      val triples = [(1, 2, 3), (1, 4, 5), (1, 7, 6), (2, 4, 6), (2, 5, 7), (3, 4, 7), (3, 6, 5)]
      fun basisSigned (idx, sgn) =
        Vector.tabulate (8, fn k => if k = idx then qI sgn else R.zero)
      fun mulBasis (i, j) =
        if i = 0 then basisSigned (j, 1)
        else if j = 0 then basisSigned (i, 1)
        else if i = j then basisSigned (0, ~1)
        else
          let
            fun find [] = basisSigned (0, 0)
              | find ((a, b, c) :: rest) =
                  if i = a andalso j = b then basisSigned (c, 1)
                  else if i = b andalso j = c then basisSigned (a, 1)
                  else if i = c andalso j = a then basisSigned (b, 1)
                  else if i = b andalso j = a then basisSigned (c, ~1)
                  else if i = c andalso j = b then basisSigned (a, ~1)
                  else if i = a andalso j = c then basisSigned (b, ~1)
                  else find rest
          in
            find triples
          end
    in
      Vector.tabulate (8, fn i => Vector.tabulate (8, fn j => mulBasis (i, j)))
    end

  (* Upper-triangular 3x3 matrix algebra T_3(K) of dim 6:
     basis order: e0=E00, e1=E11, e2=E22, e3=E01, e4=E12, e5=E02 *)
  fun mkUpperTri3 (ctx : 'k RC.field_ctx) : 'k vector vector vector =
    let
      val r = #ring ctx
      val z0 = #zero r
      val o1 = #one r
      val coords = Vector.fromList [(0, 0), (1, 1), (2, 2), (0, 1), (1, 2), (0, 2)]
      fun findPair (a, b) =
        let
          fun go i =
            if i >= 6 then NONE
            else if Vector.sub (coords, i) = (a, b) then SOME i
            else go (i + 1)
        in
          go 0
        end
      fun zeroV () = Vector.tabulate (6, fn _ => z0)
      fun unitV k = Vector.tabulate (6, fn i => if i = k then o1 else z0)
    in
      Vector.tabulate (6, fn i =>
        let val (r1, c1) = Vector.sub (coords, i) in
          Vector.tabulate (6, fn j =>
            let val (r2, c2) = Vector.sub (coords, j) in
              if c1 <> r2 then zeroV ()
              else
                case findPair (r1, c2) of
                  SOME k => unitV k
                | NONE => zeroV ()
            end)
        end)
    end

  (* Lie algebra so_3(Q) *)
  fun mkSo3Prods () : R.t vector vector vector =
    let
      val z3 = ratVec [0, 0, 0]
      val e0 = ratVec [1, 0, 0]
      val e1 = ratVec [0, 1, 0]
      val e2 = ratVec [0, 0, 1]
      val m0 = ratVec [~1, 0, 0]
      val m1 = ratVec [0, ~1, 0]
      val m2 = ratVec [0, 0, ~1]
    in
      Vector.fromList [
        Vector.fromList [z3, e2, m1],
        Vector.fromList [m2, z3, e0],
        Vector.fromList [e1, m0, z3]
      ]
    end

  (* Jordan algebra Sym_2(Q)^+: basis E00, E11, (E01+E10), product A o B = 1/2 (AB + BA) *)
  fun mkSym2JordanProds () : R.t vector vector vector =
    let
      val half = q (1, 2)
      val e0 = Vector.fromList [R.one, R.zero, R.zero]
      val e1 = Vector.fromList [R.zero, R.one, R.zero]
      val h2 = Vector.fromList [R.zero, R.zero, half]
      val z3 = Vector.fromList [R.zero, R.zero, R.zero]
      val s01 = Vector.fromList [R.one, R.one, R.zero]
    in
      Vector.fromList [
        Vector.fromList [e0, z3, h2],
        Vector.fromList [z3, e1, h2],
        Vector.fromList [h2, h2, s01]
      ]
    end

  (* Permutation matrix over field_ctx (right action: row i has 1 at col i^p - 1) *)
  fun permMat (ctx : 'k RC.field_ctx, p : Perm.t) : 'k MatCtx.mat =
    let
      val n = Perm.degree p
      val r = #ring ctx
      val z0 = #zero r
      val o1 = #one r
    in
      Vector.tabulate (n, fn i =>
        let val img = Perm.apply (p, i + 1) - 1 in
          Vector.tabulate (n, fn j => if j = img then o1 else z0)
        end)
    end

  (* Build AssocAlgExt from a dense GroupAlg over a field_ctx *)
  fun groupAlgToAssocExt (bdg : NB.t, fCtx : 'k RC.field_ctx, ga : ('k, 'g) GrA.t) : 'k AE.t =
    let
      val elts = Option.valOf (GrA.groupElementsOpt ga)
      val n = Vector.length elts
      val prods = Vector.tabulate (n, fn i =>
        let val gi = GrA.fromGroupElt (ga, Vector.sub (elts, i)) in
          Vector.tabulate (n, fn j =>
            let val gj = GrA.fromGroupElt (ga, Vector.sub (elts, j)) in
              Option.valOf (GrA.toVectorOpt (ga, GrA.mul (ga, gi, gj)))
            end)
        end)
    in
      AE.fromBasisProducts bdg (fCtx, prods)
    end

  (* ---- Test 1: NcalgBudget ---- *)

  fun testNcalgBudget () =
    let
      val d = NB.default
      val s = NB.strict16MiB
      val m = NB.withMath (s, MathBudget.default)
    in
      Expect.that ("strict-le-default",
        #maxAlgDim s <= #maxAlgDim d andalso #maxGroupOrder s <= #maxGroupOrder d andalso
        #maxCliffordDim s <= #maxCliffordDim d andalso #maxMatrixDim (#math m) = #maxMatrixDim MathBudget.default);
      NB.checkAlgDim (s, "test", 0);
      NB.checkAlgDim (s, "test", #maxAlgDim s);
      NB.checkGbDegree (s, "test", #maxGbDegree s);
      NB.checkGbPolys (s, "test", #maxGbPolys s);
      NB.checkGbOverlaps (s, "test", #maxGbOverlaps s);
      NB.checkResolutionDeg (s, "test", #maxResolutionDeg s);
      NB.checkCliffordDim (s, "test", #maxCliffordDim s);
      NB.checkGroupOrder (s, "test", #maxGroupOrder s);
      expectMathError ("budget-algdim-over", E.Budget, fn () => NB.checkAlgDim (s, "t", #maxAlgDim s + 1));
      expectMathError ("budget-algdim-neg", E.Budget, fn () => NB.checkAlgDim (s, "t", ~1));
      expectMathError ("budget-gbdeg-over", E.Budget, fn () => NB.checkGbDegree (s, "t", #maxGbDegree s + 1));
      expectMathError ("budget-gbpolys-over", E.Budget, fn () => NB.checkGbPolys (s, "t", #maxGbPolys s + 1));
      expectMathError ("budget-gboverlaps-over", E.Budget, fn () => NB.checkGbOverlaps (s, "t", #maxGbOverlaps s + 1));
      expectMathError ("budget-resdeg-over", E.Budget, fn () => NB.checkResolutionDeg (s, "t", #maxResolutionDeg s + 1));
      expectMathError ("budget-clifford-over", E.Budget, fn () => NB.checkCliffordDim (s, "t", #maxCliffordDim s + 1));
      expectMathError ("budget-groupord-over", E.Budget, fn () => NB.checkGroupOrder (s, "t", #maxGroupOrder s + 1))
    end

  (* ---- Test 2: GenAlg (H88) ---- *)

  fun testGenAlg () =
    let
      val bdg = NB.strict16MiB
      val qCtx = RC.ratFieldCtx
      val qRing = #ring qCtx

      (* Octonions O over Q: non-associative, alternative, Der(O) = G_2 of dim 14! *)
      val oct = GA.fromBasisProducts bdg (qCtx, mkOctonionProds ())
      val octCent = GA.center oct
      val octCentroid = GA.centroid oct
      val octDers = GA.derivations oct
      (* Verify every derivation satisfies Leibniz rule on all basis pairs *)
      fun vecMatMulQ (v, m) =
        let val d = Vector.length v in
          Vector.tabulate (d, fn k =>
            let
              fun dot (i, acc) =
                if i >= d then acc
                else dot (i + 1, R.+ (acc, R.* (Vector.sub (v, i), Vector.sub (Vector.sub (m, i), k))))
            in
              dot (0, R.zero)
            end)
        end
      val octBs = GA.basis oct
      val dersValid =
        List.all (fn dMat =>
          let
            fun chk (i, j) =
              if i >= 8 then true
              else if j >= 8 then chk (i + 1, 0)
              else
                let
                  val ei = Vector.sub (octBs, i)
                  val ej = Vector.sub (octBs, j)
                  val lhs = vecMatMulQ (GA.mul (oct, ei, ej), dMat)
                  val rhs = GA.add (oct,
                              GA.mul (oct, vecMatMulQ (ei, dMat), ej),
                              GA.mul (oct, ei, vecMatMulQ (ej, dMat)))
                in
                  GA.equal (oct, lhs, rhs) andalso chk (i, j + 1)
                end
          in
            chk (0, 0)
          end) octDers
      val xOct = ratVec [1, 1, 1, 0, 1, 0, 0, 0]
      val xOctInv = Option.valOf (GA.invOpt (oct, xOct))
      val octOne = Option.valOf (GA.oneOpt oct)

      (* Lie algebra so_3(Q) *)
      val so3 = GA.fromBasisProducts bdg (qCtx, mkSo3Prods ())
      val so3Ders = GA.derivations so3
      val so3ML = GA.toMultilinear so3

      (* Jordan algebra Sym_2(Q)^+ *)
      val jord = GA.fromBasisProducts bdg (qCtx, mkSym2JordanProds ())

      (* Associative upper-triangular T_2(Q) = span{E00, E11, E01} *)
      val t2Prods = Vector.fromList [
        Vector.fromList [ratVec [1, 0, 0], ratVec [0, 0, 0], ratVec [0, 0, 1]],
        Vector.fromList [ratVec [0, 0, 0], ratVec [0, 1, 0], ratVec [0, 0, 0]],
        Vector.fromList [ratVec [0, 0, 0], ratVec [0, 0, 1], ratVec [0, 0, 0]]
      ]
      val t2 = GA.fromBasisProducts bdg (qCtx, t2Prods)
      val t2AssocOpt = GA.toAssocGenOpt t2
      val t2Round = GA.fromAssocGen (Option.valOf t2AssocOpt)
      val radId = GA.ideal bdg (t2, GA.TwoSidedIdeal, [ratVec [0, 0, 1]])
      val leftId = GA.ideal bdg (t2, GA.LeftIdeal, [ratVec [1, 0, 0]])
      val rightId = GA.ideal bdg (t2, GA.RightIdeal, [ratVec [0, 1, 0]])
      val prodId = GA.idealProduct bdg (radId, radId)
      val {quot = t2Q, projection = t2Proj, lift = t2Lift} = GA.quotient (t2, radId)
      val subDiag = GA.subalgebra bdg (t2, [ratVec [1, 0, 0], ratVec [0, 1, 0]])
      val lAnn = GA.leftAnnihilator (t2, GA.idealSpace radId)
      val rAnn = GA.rightAnnihilator (t2, GA.idealSpace radId)
      val ann = GA.annihilator (t2, GA.idealSpace radId)
      val t2Op = GA.opposite t2
      val ds = GA.directSum (t2, so3)
      val tp = GA.tensorProduct bdg (t2, t2)
      val aCtx = GA.algebraCtx t2
      val (rndElt, _) = GA.random (Random.fromSeed 0w42, fn g =>
        let val (k, g') = Random.int (~3, 3) g in (qI k, g') end, t2)
    in
      Expect.that ("octonions-predicates",
        GA.dim oct = 8 andalso not (GA.isAssociative oct) andalso
        not (GA.isCommutative oct) andalso GA.isAlternative oct andalso
        not (GA.isLie oct) andalso not (GA.isJordan oct) andalso
        GA.hasUnit oct andalso not (Option.isSome (GA.toAssocGenOpt oct)));
      Expect.that ("octonions-nuclei-center-centroid-G2",
        VS.dimension (GA.leftNucleus oct) = 1 andalso
        VS.dimension (GA.midNucleus oct) = 1 andalso
        VS.dimension (GA.rightNucleus oct) = 1 andalso
        VS.dimension (GA.nucleus oct) = 1 andalso
        GA.dim (#subalg octCent) = 1 andalso
        List.length octCentroid = 1 andalso
        List.length octDers = 14 andalso dersValid);
      Expect.that ("octonions-inverse",
        GA.isUnit (oct, xOct) andalso
        GA.equal (oct, GA.mul (oct, xOct, xOctInv), octOne) andalso
        GA.equal (oct, GA.mul (oct, xOctInv, xOct), octOne));
      Expect.that ("so3-lie-derivations",
        GA.isLie so3 andalso not (GA.hasUnit so3) andalso
        List.length so3Ders = 3 andalso Multilinear.valence so3ML = 3 andalso
        GA.dim (#subalg (GA.center so3)) = 0);
      Expect.that ("jordan-sym2",
        GA.isJordan jord andalso GA.isCommutative jord andalso
        not (GA.isAssociative jord) andalso GA.hasUnit jord);
      Expect.that ("t2-assoc-ideals-quotient",
        GA.isAssociative t2 andalso Option.isSome t2AssocOpt andalso
        GA.equal (t2, GA.mul (t2, ratVec [1, 2, 3], ratVec [4, 5, 6]),
                      GA.mul (t2Round, ratVec [1, 2, 3], ratVec [4, 5, 6])) andalso
        GA.idealDim radId = 1 andalso GA.idealDim leftId = 1 andalso GA.idealDim rightId = 1 andalso
        GA.idealDim prodId = 0 andalso GA.idealMember (radId, ratVec [0, 0, 7]) andalso
        GA.idealDim (GA.idealSum (leftId, radId)) = 2 andalso
        GA.idealDim (GA.idealMeet (leftId, radId)) = 0 andalso
        GA.dim t2Q = 2 andalso GA.isCommutative t2Q andalso
        GA.equal (t2Q, MathMap.applyHom (t2Proj, t2Lift (ratVec [3, 5])), ratVec [3, 5]) andalso
        GA.dim (#subalg subDiag) = 2 andalso
        VS.dimension lAnn = 2 andalso VS.dimension rAnn = 2 andalso VS.dimension ann = 1 andalso
        GA.dim ds = 6 andalso GA.dim tp = 9 andalso
        GA.equal (t2Op, GA.mul (t2Op, ratVec [1, 0, 0], ratVec [0, 0, 1]), ratVec [0, 0, 0]) andalso
        #isAssociative aCtx andalso Vector.length rndElt = 3 andalso
        String.size (GA.toString (t2, ratVec [1, 0, 2])) > 0);
      expectMathError ("quotient-non-twosided", E.Domain, fn () => GA.quotient (t2, leftId));
      ignore qRing
    end

  (* ---- Test 3: StructConstAlg (H89) ---- *)

  fun testStructConstAlg () =
    let
      val bdg = NB.strict16MiB
      val qCtx = RC.ratFieldCtx
      val f2FF = RC.gf2FiniteFieldCtx
      val f2Ctx = #field f2FF

      (* Sparse structure constants for Hamilton quaternions with duplicate merging *)
      val quatSparse = SC.fromSparse bdg (qCtx, 4, [
        (0, 0, 0, qI 1), (0, 1, 1, qI 1), (0, 2, 2, qI 1), (0, 3, 3, qI 1),
        (1, 0, 1, qI 1), (1, 1, 0, qI ~2), (1, 1, 0, qI 1), (* sums to -1! *)
        (1, 2, 3, qI 1), (1, 3, 2, qI ~1),
        (2, 0, 2, qI 1), (2, 1, 3, qI ~1), (2, 2, 0, qI ~1), (2, 3, 1, qI 1),
        (3, 0, 3, qI 1), (3, 1, 2, qI 1), (3, 2, 1, qI ~1), (3, 3, 0, qI ~1),
        (0, 0, 1, qI 3), (0, 0, 1, qI ~3) (* cancels to 0! *)
      ])
      val quatDense = SC.fromDense bdg (qCtx, mkQuatProds ())
      val iElt = SC.basisElt (quatSparse, 1)
      val iMin = SC.minPoly (quatSparse, iElt)
      val iChar = SC.charPoly (quatSparse, iElt)
      val gramQ = SC.traceForm quatSparse
      (* Change of basis + homomorphism check *)
      val pMat = ratMat [[1, 1, 0, 0], [0, 1, 1, 0], [0, 0, 1, 1], [1, 0, 0, 2]]
      val quatChg = SC.changeBasis (quatDense, pMat)
      val isoHom = SC.homFromImages (quatChg, quatDense, Vector.foldr op:: [] pMat)

      (* Nilpotent vs solvable tests:
         1) Tricky non-associative nilpotent: a*a = b, b*b = c (A^3 = A^4 = {c}, A^5 = 0)
         2) Solvable non-nilpotent 2D Lie algebra: [x, y] = y *)
      val nilpAlg = SC.fromSparse bdg (qCtx, 3, [(0, 0, 1, qI 1), (1, 1, 2, qI 1)])
      val solvAlg = SC.fromSparse bdg (qCtx, 2, [(0, 1, 1, qI 1), (1, 0, 1, qI ~1)])
      val so3Alg = SC.fromDense bdg (qCtx, mkSo3Prods ())

      (* Peirce decompositions: M_2(Q) complete vs Sym_2(Q)^+ incomplete *)
      val m2Tab = SC.fromTabulate bdg (qCtx, 4, fn (a, b) =>
        let
          val r1 = a div 2 val c1 = a mod 2
          val r2 = b div 2 val c2 = b mod 2
        in
          if c1 = r2 then Vector.tabulate (4, fn k => if k = r1 * 2 + c2 then R.one else R.zero)
          else ratVec [0, 0, 0, 0]
        end)
      val pdM2 = SC.peirceDecomposition (m2Tab, ratVec [1, 0, 0, 0])
      val jordAlg = SC.fromDense bdg (qCtx, mkSym2JordanProds ())
      val pdJord = SC.peirceDecomposition (jordAlg, ratVec [1, 0, 0])

      (* Direct sum decomposition of scrambled so_3 (+) H over Q and F_4 (+) F_4 over F_2 *)
      val ds7 = SC.directSum (so3Alg, quatDense)
      val scram7 = SC.changeBasis (ds7, ratMat [
        [1, 0, 0, 1, 0, 0, 0],
        [0, 1, 0, 0, 1, 0, 0],
        [0, 0, 1, 0, 0, 1, 0],
        [0, 0, 0, 1, 0, 0, 1],
        [1, 0, 0, 0, 1, 0, 0],
        [0, 1, 0, 0, 0, 1, 0],
        [0, 0, 1, 0, 0, 0, 2]
      ])
      val {summands = sum7, basisMatrices = bm7} = SC.directSumDecomposition factorRatPoly scram7
      val sum7Dims = sortInts (List.map SC.dim sum7)

      val f4 = SC.fromSparse bdg (f2Ctx, 2, [
        (0, 0, 0, true), (0, 1, 1, true), (1, 0, 1, true), (1, 1, 0, true), (1, 1, 1, true)
      ])
      val f4x2 = SC.directSum (f4, f4)
      val f4Scram = SC.changeBasis (f4x2, gf2Mat [[1,1,0,1],[0,1,1,0],[0,0,1,1],[1,0,0,1]])
      val {summands = f4Sums, ...} = SC.directSumDecomposition (factorFinitePoly f2FF) f4Scram
      val f4Dims = sortInts (List.map SC.dim f4Sums)
    in
      Expect.that ("sparse-quat-rep-and-polys",
        SC.repKind quatSparse = SC.SparseTable andalso SC.repKind quatDense = SC.DenseTable andalso
        List.length (SC.toSparseEntries quatSparse) = 16 andalso
        SC.isAssociative quatSparse andalso SC.isUnital quatSparse andalso
        not (SC.isCommutative quatSparse) andalso
        vecEq qCtx (iMin, ratVec [1, 0, 1]) andalso
        vecEq qCtx (iChar, ratVec [1, 0, 2, 0, 1]) andalso
        R.num (MatCtx.det qCtx gramQ) = z ~256 andalso
        vecEq qCtx (SC.pow (quatSparse, iElt, 3), ratVec [0, ~1, 0, 0]));
      Expect.that ("changeBasis-and-hom",
        SC.isAlgebraHom (quatChg, quatDense, pMat) andalso
        #isInjectiveOpt isoHom = SOME true andalso #isSurjectiveOpt isoHom = SOME true andalso
        vecEq qCtx (MathMap.applyHom (isoHom, SC.mul (quatChg, ratVec [1,2,3,4], ratVec [5,6,7,8])),
                    SC.mul (quatDense, MathMap.applyHom (isoHom, ratVec [1,2,3,4]),
                                       MathMap.applyHom (isoHom, ratVec [5,6,7,8]))));
      Expect.that ("nilpotent-and-solvable",
        SC.isNilpotent nilpAlg andalso SC.isSolvable nilpAlg andalso
        not (SC.isNilpotent solvAlg) andalso SC.isSolvable solvAlg andalso SC.isLie solvAlg andalso
        not (SC.isNilpotent so3Alg) andalso not (SC.isSolvable so3Alg) andalso
        SC.isAnticommutative so3Alg andalso SC.isLie so3Alg);
      Expect.that ("peirce-decompositions",
        #isComplete pdM2 andalso
        VS.dimension (#a00 pdM2) = 1 andalso VS.dimension (#a01 pdM2) = 1 andalso
        VS.dimension (#a10 pdM2) = 1 andalso VS.dimension (#a11 pdM2) = 1 andalso
        not (#isComplete pdJord) andalso
        VS.dimension (#a00 pdJord) = 1 andalso VS.dimension (#a11 pdJord) = 1 andalso
        VS.dimension (#a01 pdJord) = 0 andalso VS.dimension (#a10 pdJord) = 0);
      Expect.that ("directSumDecomposition-Q-and-F2",
        sum7Dims = [3, 4] andalso List.length bm7 = 2 andalso f4Dims = [2, 2]);
      expectMathError ("peirce-non-idempotent", E.Domain, fn () => SC.peirceDecomposition (m2Tab, ratVec [2, 0, 0, 0]));
      expectMathError ("pow-zero-nonunital", E.Domain, fn () => SC.pow (so3Alg, ratVec [1, 0, 0], 0));
      expectMathError ("homFromImages-invalid", E.Domain, fn () =>
        SC.homFromImages (quatDense, quatDense, [ratVec [0,1,0,0], ratVec [1,0,0,0], ratVec [0,0,1,0], ratVec [0,0,0,1]]))
    end

  (* ---- Test 4: AssocAlgExt (H90) ---- *)

  fun verifyWedderburnSplitting (ctx : 'k RC.field_ctx, alg : 'k AE.t,
                                 wm : 'k AE.wedderburn_malcev) : bool =
    let
      val d = AE.dim alg
      val radSp = #radical wm
      val qDim = AE.dim (#semisimpleQuotient wm)
      val idemps = List.map #idempotent (#factors wm)
      val r = #ring ctx
      (* Verify orthogonal idempotents *)
      fun chkIdemps [] = true
        | chkIdemps (e :: es) =
            vecEq ctx (AE.mul (alg, e, e), e) andalso
            List.all (fn f => Vector.all (#isZero r) (AE.mul (alg, e, f)) andalso
                              Vector.all (#isZero r) (AE.mul (alg, f, e))) es andalso
            chkIdemps es
      val idempsSumOne =
        case AE.oneOpt alg of
          NONE => true
        | SOME u =>
            let val tot = List.foldl (fn (e, acc) => AE.add (alg, acc, e)) (AE.zero alg) idemps in
              vecEq ctx (tot, u)
            end
      val splitOk =
        case #splittingBasisOpt wm of
          NONE => false
        | SOME sMat =>
            let
              val sSp = VS.fromGenerators (ctx, d, Vector.foldr op:: [] sMat)
              val sB = VS.basis sSp
              val k = VS.dimension sSp
              fun closed (i, j) =
                if i >= k then true
                else if j >= k then closed (i + 1, 0)
                else VS.member (sSp, AE.mul (alg, Vector.sub (sB, i), Vector.sub (sB, j))) andalso
                     closed (i, j + 1)
            in
              k = qDim andalso
              VS.dimension (VS.meet (sSp, radSp)) = 0 andalso
              VS.dimension (VS.sum (sSp, radSp)) = d andalso
              closed (0, 0)
            end
    in
      VS.dimension radSp + qDim = d andalso
      chkIdemps idemps andalso idempsSumOne andalso splitOk
    end

  fun testAssocAlgExtStructure () =
    let
      val bdg = NB.strict16MiB
      val qCtx = RC.ratFieldCtx
      val f2FF = RC.gf2FiniteFieldCtx
      val f2Ctx = #field f2FF
      val f3 = FiniteField.init (z 3, 1)
      val f3FF = FiniteField.finiteFieldCtx f3
      val f3Ctx = #field f3FF
      val f4 = FiniteField.init (z 2, 2)
      val f4FF = FiniteField.finiteFieldCtx f4
      val f4Ctx = #field f4FF

      (* 1. T_3(Q) & T_3(F_2): GAP 4.12.1 -> dim=6, radDim=3, centDim=1, quotDims=[1,1,1] *)
      val t3Q = AE.fromBasisProducts bdg (qCtx, mkUpperTri3 qCtx)
      val wmT3Q = AE.wedderburnMalcevRat bdg t3Q
      val radSerT3Q = List.map VS.dimension (AE.radicalSeries bdg t3Q)
      val t3QFactorDims = sortInts (List.map (fn f => AE.dim (#algebra f)) (#factors wmT3Q))

      val t3F2 = AE.fromBasisProducts bdg (f2Ctx, mkUpperTri3 f2Ctx)
      val wmT3F2 = AE.wedderburnMalcevFinite bdg f2FF t3F2
      val radSerT3F2 = List.map VS.dimension (AE.radicalSeries bdg t3F2)
      val t3F2FactorDims = sortInts (List.map (fn f => AE.dim (#algebra f)) (#factors wmT3F2))

      (* 2. Modular group algebras F_2[S_3] & F_3[S_3] (GAP 4.12.1 verified!) *)
      val s3Gens = [Perm.fromCycles (3, [[1, 2]]), Perm.fromCycles (3, [[1, 2, 3]])]
      val gaF2S3 = GrA.permGroupAlgebra bdg (#ring f2Ctx, s3Gens)
      val algF2S3 = groupAlgToAssocExt (bdg, f2Ctx, gaF2S3)
      val wmF2S3 = AE.wedderburnMalcevFinite bdg f2FF algF2S3
      val f2S3Dims = sortInts (List.map (fn f => AE.dim (#algebra f)) (#factors wmF2S3))

      val gaF3S3 = GrA.permGroupAlgebra bdg (#ring f3Ctx, s3Gens)
      val algF3S3 = groupAlgToAssocExt (bdg, f3Ctx, gaF3S3)
      val wmF3S3 = AE.wedderburnMalcevFinite bdg f3FF algF3S3
      val f3S3Dims = sortInts (List.map (fn f => AE.dim (#algebra f)) (#factors wmF3S3))

      (* 3. Semi-linear Frobenius radical over non-prime finite field F_4:
         A = F_4[x]/(x^2 + w^2) = F_4[x]/((x + w)^2), radical MUST be span{(w, 1)}! *)
      val w = FiniteField.gen f4
      val w2 = FiniteField.mul (f4, w, w)
      val z4 = FiniteField.zero f4
      val o4 = FiniteField.one f4
      val f4Prods = Vector.fromList [
        Vector.fromList [Vector.fromList [o4, z4], Vector.fromList [z4, o4]],
        Vector.fromList [Vector.fromList [z4, o4], Vector.fromList [w2, z4]]
      ]
      val algF4 = AE.fromBasisProducts bdg (f4Ctx, f4Prods)
      val radF4 = AE.jacobsonRadical bdg algF4
      val radEltF4 = Vector.sub (VS.basis radF4, 0)
      val radSqZero = Vector.all (#isZero (#ring f4Ctx)) (AE.mul (algF4, radEltF4, radEltF4))
      val radContainsXW = VS.member (radF4, Vector.fromList [w, o4])

      (* 4. Legacy AssocAlg round-trip, division, evalPoly, ringCtx *)
      val quatQ = AE.fromBasisProducts bdg (qCtx, mkQuatProds ())
      val wmQuat = AE.wedderburnMalcevRat bdg quatQ
      val legQuat = Option.valOf (AE.toLegacyAssocOpt quatQ)
      val quatBack = AE.fromLegacyAssoc legQuat
      val qA = ratVec [1, 2, ~1, 3]
      val qB = ratVec [2, ~1, 1, 0]
      val qInv = Option.valOf (AE.invOpt (quatQ, qA))
      val qLeft = Option.valOf (AE.leftDivOpt (quatQ, qA, qB))
      val qRight = Option.valOf (AE.rightDivOpt (quatQ, qB, qA))
      val qPowNeg = AE.pow (quatQ, qA, z ~2)
      val qPowPos = AE.pow (quatQ, qA, z 2)
    in
      Expect.that ("T3-Q-wedderburn-malcev",
        AE.dim t3Q = 6 andalso VS.dimension (#radical wmT3Q) = 3 andalso
        radSerT3Q = [3, 1, 0] andalso t3QFactorDims = [1, 1, 1] andalso
        AE.dim (#centerAlg (AE.center t3Q)) = 1 andalso
        #isSeparable wmT3Q andalso not (AE.isSemisimple bdg t3Q) andalso
        verifyWedderburnSplitting (qCtx, t3Q, wmT3Q));
      Expect.that ("T3-F2-wedderburn-malcev",
        AE.dim t3F2 = 6 andalso VS.dimension (#radical wmT3F2) = 3 andalso
        radSerT3F2 = [3, 1, 0] andalso t3F2FactorDims = [1, 1, 1] andalso
        #isSeparable wmT3F2 andalso verifyWedderburnSplitting (f2Ctx, t3F2, wmT3F2));
      Expect.that ("F2-S3-radical-and-wedderburn-GAP",
        AE.dim algF2S3 = 6 andalso VS.dimension (#radical wmF2S3) = 1 andalso
        AE.dim (#semisimpleQuotient wmF2S3) = 5 andalso f2S3Dims = [1, 4] andalso
        verifyWedderburnSplitting (f2Ctx, algF2S3, wmF2S3));
      Expect.that ("F3-S3-radical-and-wedderburn-GAP",
        AE.dim algF3S3 = 6 andalso VS.dimension (#radical wmF3S3) = 4 andalso
        AE.dim (#semisimpleQuotient wmF3S3) = 2 andalso f3S3Dims = [1, 1] andalso
        verifyWedderburnSplitting (f3Ctx, algF3S3, wmF3S3));
      Expect.that ("F4-semilinear-radical",
        VS.dimension radF4 = 1 andalso radSqZero andalso radContainsXW);
      Expect.that ("quat-division-and-legacy-roundtrip",
        AE.isSimple bdg quatQ andalso AE.isSemisimple bdg quatQ andalso
        List.length (#factors wmQuat) = 1 andalso
        not (#isSplitMatrix (List.hd (#factors wmQuat))) andalso
        #degree (List.hd (#factors wmQuat)) = 2 andalso
        vecEq qCtx (AE.mul (quatQ, qA, qInv), ratVec [1, 0, 0, 0]) andalso
        vecEq qCtx (AE.mul (quatQ, qA, qLeft), qB) andalso
        vecEq qCtx (AE.mul (quatQ, qRight, qA), qB) andalso
        vecEq qCtx (AE.mul (quatQ, qPowNeg, qPowPos), ratVec [1, 0, 0, 0]) andalso
        vecEq qCtx (AE.mul (quatBack, qA, qB), AE.mul (quatQ, qA, qB)))
    end

  fun testAssocAlgExtZOrders () =
    let
      val bdg = NB.strict16MiB
      val qCtx = RC.ratFieldCtx

      (* 1. Hurwitz maximal Z-order inside Hamilton quaternions (-1, -1)_Q *)
      val quatQ = AE.fromBasisProducts bdg (qCtx, mkQuatProds ())
      val lipschitz = AE.naturalOrder quatQ
      val discLip = AE.orderDiscriminant lipschitz (* -256 = -(2^4 * 16) *)
      val isMaxLip = AE.isMaximalOrder bdg lipschitz
      val hurwitz = AE.maximalOrder bdg lipschitz
      val hurwitzP2 = AE.pMaximalOrder bdg (lipschitz, z 2)
      val discHur = AE.orderDiscriminant hurwitz   (* -64 = -(2^4 * 4), PARI algdisc = -64 *)
      val discHurP2 = AE.orderDiscriminant hurwitzP2
      val isMaxHur = AE.isMaximalOrder bdg hurwitz
      (* Verify (1+i+j+k)/2 lies in Hurwitz order! *)
      val hBasis = AE.orderBasis hurwitz
      val hInv = Option.valOf (RatMat.invOpt hBasis)
      val halfAll = Vector.fromList [q (1, 2), q (1, 2), q (1, 2), q (1, 2)]
      val halfCoords = RatMat.mul (RatMat.fromRows (Vector.fromList [halfAll]), hInv)
      val halfInHurwitz = Vector.all R.isInt (Vector.sub (RatMat.toRows halfCoords, 0))
      (* Verify fractional & integral ideals of Hurwitz order *)
      val id2 = AE.orderIdeal (hurwitz, AE.TwoSidedIdeal, [ratVec [2, 0, 0, 0]])
      val idPi = AE.orderIdeal (hurwitz, AE.TwoSidedIdeal, [ratVec [1, 1, 0, 0]])
      val idPiSq = AE.idealMul (idPi, idPi)
      val idSum = AE.idealAdd (id2, idPi)
      val idMeet = AE.idealMeet (id2, idPi)
      val leftO = AE.leftOrder idPi
      val rightO = AE.rightOrder idPi

      (* 2. Hereditary non-maximal order O = [[Z, Z], [3 Z, Z]] in M_2(Q):
         O_L(I_3) = O = O_R(I_3), so Round-2 MUST use Ivanyos-Ronyai / Friedrichs maximal ideals! *)
      val m2Prods = Vector.tabulate (4, fn a =>
        let val r1 = a div 2 val c1 = a mod 2 in
          Vector.tabulate (4, fn b =>
            let val r2 = b div 2 val c2 = b mod 2 in
              if c1 = r2 then Vector.tabulate (4, fn k => if k = r1 * 2 + c2 then R.one else R.zero)
              else ratVec [0, 0, 0, 0]
            end)
        end)
      val m2Q = AE.fromBasisProducts bdg (qCtx, m2Prods)
      val heredBasis = RatMat.fromRows (Vector.fromList [
        ratVec [1, 0, 0, 0],
        ratVec [0, 1, 0, 0],
        ratVec [0, 0, 3, 0],
        ratVec [0, 0, 0, 1]
      ])
      val heredOrd = AE.orderFromBasis (m2Q, heredBasis)
      val discHered = AE.orderDiscriminant heredOrd (* -16 * 9 = -144 *)
      val maxM2 = AE.pMaximalOrder bdg (heredOrd, z 3)
      val discMaxM2 = AE.orderDiscriminant maxM2     (* -16 *)
      val isMaxM2 = AE.isMaximalOrder bdg maxM2
    in
      Expect.that ("hurwitz-vs-lipschitz-round2",
        discLip = z ~256 andalso not isMaxLip andalso
        discHur = z ~64 andalso discHurP2 = z ~64 andalso
        IntInf.quot (discLip, discHur) = z 4 andalso
        isMaxHur andalso halfInHurwitz);
      Expect.that ("hurwitz-ideals-norms-multiplicators",
        AE.idealNorm id2 = qI 16 andalso
        AE.idealNorm idPi = qI 4 andalso
        AE.idealNorm idPiSq = qI 16 andalso
        AE.idealNorm idSum = qI 4 andalso
        AE.idealNorm idMeet = qI 16 andalso
        AE.orderDiscriminant leftO = z ~64 andalso
        AE.orderDiscriminant rightO = z ~64);
      Expect.that ("hereditary-M2-friedrichs-round2",
        discHered = z ~144 andalso not (AE.isMaximalOrder bdg heredOrd) andalso
        discMaxM2 = z ~16 andalso isMaxM2);
      expectMathError ("pMaximal-nonprime", E.NotPrime, fn () => AE.pMaximalOrder bdg (lipschitz, z 4))
    end

  (* ---- Test 5: MatAlg (H92) ---- *)

  fun testMatAlg () =
    let
      val bdg = NB.strict16MiB
      val qCtx = RC.ratFieldCtx
      val f2FF = RC.gf2FiniteFieldCtx
      val f2Ctx = #field f2FF
      val s3G1 = Perm.fromCycles (3, [[1, 2]])
      val s3G2 = Perm.fromCycles (3, [[1, 2, 3]])

      (* 1. Enveloping algebra of 3x3 S_3 permutation matrices over Q (GAP: dim=5, centDim=2, Q (+) M_2(Q)) *)
      val m1Q = permMat (qCtx, s3G1)
      val m2Q = permMat (qCtx, s3G2)
      val matS3Q = MA.fromGenerators bdg (qCtx, 3, [m1Q, m2Q])
      val centS3Q = MA.center bdg matS3Q
      val czerS3Q = MA.centralizer bdg matS3Q
      val idemsS3Q = MA.centralPrimitiveIdempotents bdg factorRatPoly matS3Q
      val idemRanksQ = sortInts (List.map (MatCtx.rank qCtx) idemsS3Q)

      (* 2. Enveloping algebra of 3x3 S_3 permutation matrices over F_2 (GAP: dim=5, centDim=2, F_2 (+) M_2(F_2)) *)
      val m1F2 = permMat (f2Ctx, s3G1)
      val m2F2 = permMat (f2Ctx, s3G2)
      val matS3F2 = MA.fromGenerators bdg (f2Ctx, 3, [m1F2, m2F2])
      val (wdS3F2, rng1) = MA.wedderburnDecompositionFinite bdg f2FF (Random.fromSeed 0w123, matS3F2)
      val wdDims = sortInts (List.map #dim (#blocks wdS3F2))
      val (primsF2, rng2) = MA.primitiveIdempotentsFinite bdg f2FF (rng1, matS3F2)
      val primSumF2 = List.foldl (fn (e, acc) => MA.add (matS3F2, acc, e)) (MA.zero matS3F2) primsF2
      fun chkOrthPrims (alg, ctx, []) = true
        | chkOrthPrims (alg, ctx, e :: es) =
            matEq ctx (MA.mul (alg, e, e), e) andalso
            List.all (fn f => matEq ctx (MA.mul (alg, e, f), MA.zero alg) andalso
                              matEq ctx (MA.mul (alg, f, e), MA.zero alg)) es andalso
            chkOrthPrims (alg, ctx, es)

      (* 3. Regular representation of S_3 as 6x6 MatAlg over Q (dim=6, center dim=3, Q (+) Q (+) M_2(Q)) *)
      val gaQS3 = GrA.permGroupAlgebra bdg (#ring qCtx, [s3G1, s3G2])
      val regMats = Vector.foldr op:: [] (GrA.toMulTables gaQS3)
      val regS3Q = MA.fromGenerators bdg (qCtx, 6, regMats)
      val regCent = MA.center bdg regS3Q
      val regIdems = MA.centralPrimitiveIdempotents bdg factorRatPoly regS3Q

      (* 4. Centralizers of Jordan blocks (GAP 4.12.1 verified!) *)
      val j3 = ratMat [[0, 1, 0], [0, 0, 1], [0, 0, 0]]
      val j21Diff = ratMat [[2, 1, 0], [0, 2, 0], [0, 0, 3]]
      val j21Same = ratMat [[2, 1, 0], [0, 2, 0], [0, 0, 2]]
      val czJ3 = MA.centralizerOfMatrices bdg (qCtx, 3, [j3])
      val czJ21Diff = MA.centralizerOfMatrices bdg (qCtx, 3, [j21Diff])
      val czJ21Same = MA.centralizerOfMatrices bdg (qCtx, 3, [j21Same])

      (* 5. Companion matrix of x^2 + x + 1 in M_2(F_2) -> simple F_4 (matrixDeg=1, fieldDeg=2) *)
      val compF4 = gf2Mat [[0, 1], [1, 1]]
      val algCompF4 = MA.fromGenerators bdg (f2Ctx, 2, [compF4])
      val (wdF4, rng3) = MA.wedderburnDecompositionFinite bdg f2FF (rng2, algCompF4)

      (* 6. Upper-triangular T_3(F_2) as MatAlg: non-semisimple, radical dim 3, 3 blocks of dim 1 *)
      val t3GensF2 = [
        gf2Mat [[1,0,0],[0,0,0],[0,0,0]],
        gf2Mat [[0,0,0],[0,1,0],[0,0,0]],
        gf2Mat [[0,0,0],[0,0,0],[0,0,1]],
        gf2Mat [[0,1,0],[0,0,0],[0,0,0]],
        gf2Mat [[0,0,0],[0,0,1],[0,0,0]]
      ]
      val matT3F2 = MA.fromGenerators bdg (f2Ctx, 3, t3GensF2)
      val (wdT3F2, _) = MA.wedderburnDecompositionFinite bdg f2FF (rng3, matT3F2)
      val fullM2 = MA.fullMatrixAlgebra bdg (qCtx, 2)
      val nonUnit = MA.fromGeneratorsNonUnital bdg (qCtx, 2, [ratMat [[0, 1], [0, 0]]])
      val m2Pow = MA.pow (matS3Q, m2Q, z ~1)
      val m2Min = MA.minPoly (matS3Q, m2Q)
      val m2Eval = MA.evalPoly (matS3Q, m2Min, m2Q)
    in
      Expect.that ("matAlg-S3-3x3-Q-GAP",
        MA.dim matS3Q = 5 andalso MA.dim centS3Q = 2 andalso MA.dim czerS3Q = 2 andalso
        MA.isSemisimple bdg matS3Q andalso not (MA.isSimple bdg matS3Q) andalso
        List.length idemsS3Q = 2 andalso idemRanksQ = [1, 2] andalso
        chkOrthPrims (matS3Q, qCtx, idemsS3Q) andalso
        MA.member (matS3Q, m2Pow) andalso MA.isUnit (matS3Q, m2Q) andalso
        matEq qCtx (MA.mul (matS3Q, m2Q, m2Pow), MA.identity matS3Q) andalso
        matEq qCtx (m2Eval, MA.zero matS3Q) andalso
        Option.isSome (MA.coordinatesOpt (matS3Q, m1Q)));
      Expect.that ("matAlg-S3-3x3-F2-wedderburn-prims",
        MA.dim matS3F2 = 5 andalso #isSemisimple wdS3F2 andalso
        wdDims = [1, 4] andalso List.length primsF2 = 3 andalso
        chkOrthPrims (matS3F2, f2Ctx, primsF2) andalso
        matEq f2Ctx (primSumF2, MA.identity matS3F2));
      Expect.that ("matAlg-S3-6x6-regular-Q",
        MA.dim regS3Q = 6 andalso MA.dim regCent = 3 andalso List.length regIdems = 3);
      Expect.that ("centralizer-jordan-blocks-GAP",
        MA.dim czJ3 = 3 andalso MA.isCommutative czJ3 andalso
        MA.dim czJ21Diff = 3 andalso MA.dim czJ21Same = 5);
      Expect.that ("matAlg-F4-and-T3-F2",
        MA.dim algCompF4 = 2 andalso MA.isSimple bdg algCompF4 andalso
        List.length (#blocks wdF4) = 1 andalso
        #fieldDeg (List.hd (#blocks wdF4)) = 2 andalso #matrixDeg (List.hd (#blocks wdF4)) = 1 andalso
        MA.dim matT3F2 = 6 andalso not (#isSemisimple wdT3F2) andalso
        Vector.length (#radicalBasis wdT3F2) = 3 andalso List.length (#blocks wdT3F2) = 3 andalso
        MA.dim fullM2 = 4 andalso MA.dim nonUnit = 1 andalso
        Vector.length (MA.toMulTables fullM2) = 4 andalso
        #dim (MA.naturalAction matS3Q) = 3 andalso
        #isAssociative (MA.algebraCtx matS3Q))
    end

  (* ---- Test 6: GroupAlg (H93) ---- *)

  fun verifyGroupAlgIdempotents (fCtx : 'k RC.field_ctx, ga : ('k, 'g) GrA.t,
                                 idems : ('k, 'g) GrA.central_idempotent list) : bool =
    let
      val elts = Option.valOf (GrA.groupElementsOpt ga)
      val es = List.map #idempotent idems
      fun chkPairs [] = true
        | chkPairs (e :: rest) =
            GrA.equal (ga, GrA.mul (ga, e, e), e) andalso
            Vector.all (fn g =>
              let val ge = GrA.fromGroupElt (ga, g) in
                GrA.equal (ga, GrA.mul (ga, e, ge), GrA.mul (ga, ge, e))
              end) elts andalso
            List.all (fn f => GrA.isZero (ga, GrA.mul (ga, e, f))) rest andalso
            chkPairs rest
      val tot = List.foldl (fn (e, acc) => GrA.add (ga, acc, e)) (GrA.zero ga) es
    in
      chkPairs es andalso GrA.equal (ga, tot, GrA.one ga)
    end

  fun verifyClassMultTables (rCtx : 'r RC.ring_ctx, ga : ('r, 'g) GrA.t) : bool =
    let
      val cSums = GrA.classSums ga
      val c = Vector.length cSums
      fun chkI i =
        if i >= c then true
        else
          let
            val mi = GrA.classMultiplicationMatrix (ga, i)
            val ki = Vector.sub (cSums, i)
            fun chkJ j =
              if j >= c then true
              else
                let
                  val lhs = GrA.mul (ga, ki, Vector.sub (cSums, j))
                  fun sumK (k, acc) =
                    if k >= c then acc
                    else
                      let val coeff = #fromInt rCtx (Vector.sub (Vector.sub (mi, j), k)) in
                        sumK (k + 1, GrA.add (ga, acc, GrA.scale (ga, coeff, Vector.sub (cSums, k))))
                      end
                  val rhs = sumK (0, GrA.zero ga)
                in
                  GrA.equal (ga, lhs, rhs) andalso chkJ (j + 1)
                end
          in
            chkJ 0 andalso chkI (i + 1)
          end
    in
      chkI 0
    end

  fun testGroupAlg () =
    let
      val bdg = NB.strict16MiB
      val qCtx = RC.ratFieldCtx
      val qRing = #ring qCtx
      val f5 = FiniteField.init (z 5, 1)
      val f5FF = FiniteField.finiteFieldCtx f5
      val f5Ctx = #field f5FF
      val f5Ring = #ring f5Ctx
      val f2Ctx = #field RC.gf2FiniteFieldCtx

      (* 1. Q[S_3] *)
      val s3 = GrA.permGroupAlgebra bdg (qRing, [Perm.fromCycles (3, [[1, 2]]), Perm.fromCycles (3, [[1, 2, 3]])])
      val s3Classes = GrA.conjugacyClasses s3
      val s3Sizes = sortInts (List.tabulate (Vector.length s3Classes, fn i => #size (Vector.sub (s3Classes, i))))
      val s3AugBasis = GrA.augmentationIdealBasis s3
      val s3Idems = GrA.centralPrimitiveIdempotents bdg qCtx factorRatPoly s3
      val s3Degs = sortInts (List.map #degree s3Idems)
      (* Compare centralIdempotentFromChar against centralPrimitiveIdempotents for S_3 *)
      val eTriv = GrA.centralIdempotentFromChar qCtx (s3, 1, fn _ => R.one)
      val eSign = GrA.centralIdempotentFromChar qCtx (s3, 1, fn p => qI (Perm.sign p))
      val eStd = GrA.centralIdempotentFromChar qCtx (s3, 2, fn p =>
        let val ord = Perm.order p in
          if ord = z 1 then qI 2 else if ord = z 2 then R.zero else qI ~1
        end)
      val charIdemsMatch =
        List.all (fn e => List.exists (fn ci => GrA.equal (s3, #idempotent ci, e)) s3Idems)
          [eTriv, eSign, eStd]
      (* Anti-involution check *)
      val xS3 = GrA.fromTerms (s3, [(Perm.fromCycles (3, [[1, 2]]), qI 2), (Perm.fromCycles (3, [[1, 2, 3]]), qI 3)])
      val yS3 = GrA.fromTerms (s3, [(Perm.fromCycles (3, [[2, 3]]), qI 5), (Perm.identity 3, qI ~1)])
      val involAnti = GrA.equal (s3,
        GrA.involution (s3, GrA.mul (s3, xS3, yS3)),
        GrA.mul (s3, GrA.involution (s3, yS3), GrA.involution (s3, xS3)))

      (* 2. Q[D_4] (GAP: |G|=8, 5 classes [1,1,2,2,2], degrees [1,1,1,1,2]) *)
      val d4 = GrA.permGroupAlgebra bdg (qRing, [Perm.fromCycles (4, [[1, 2, 3, 4]]), Perm.fromCycles (4, [[2, 4]])])
      val d4Classes = GrA.conjugacyClasses d4
      val d4Sizes = sortInts (List.tabulate (Vector.length d4Classes, fn i => #size (Vector.sub (d4Classes, i))))
      val d4Idems = GrA.centralPrimitiveIdempotents bdg qCtx factorRatPoly d4
      val d4Degs = sortInts (List.map #degree d4Idems)
      (* Verify GAP class mult total entry sums [5, 5, 10, 10, 10] *)
      fun classMatSums ga =
        let val c = Vector.length (GrA.conjugacyClasses ga) in
          sortInts (List.tabulate (c, fn i =>
            let
              val mi = GrA.classMultiplicationMatrix (ga, i)
              val tot = Vector.foldl (fn (row, a) =>
                Vector.foldl (fn (v, b) => IntInf.+ (a, IntInf.+ (b, v))) (z 0) row) (z 0) mi
            in
              IntInf.toInt tot
            end))
        end
      val d4Sums =
        let val c = Vector.length d4Classes in
          sortInts (List.tabulate (c, fn i =>
            let
              val mi = GrA.classMultiplicationMatrix (d4, i)
              val tot = Vector.foldl (fn (row, a) =>
                IntInf.+ (a, Vector.foldl IntInf.+ (z 0) row)) (z 0) mi
            in
              IntInf.toInt tot
            end))
        end

      (* 3. Q[Q_8] (GAP: |G|=8, 5 classes [1,1,2,2,2], degrees [1,1,1,1,2], sums [5,5,10,10,10]) *)
      val q8Gens = [
        Perm.fromCycles (8, [[1, 5, 3, 7], [2, 8, 4, 6]]),
        Perm.fromCycles (8, [[1, 2, 3, 4], [5, 6, 7, 8]])
      ]
      val q8 = GrA.permGroupAlgebra bdg (qRing, q8Gens)
      val q8Classes = GrA.conjugacyClasses q8
      val q8Sizes = sortInts (List.tabulate (Vector.length q8Classes, fn i => #size (Vector.sub (q8Classes, i))))
      val q8Idems = GrA.centralPrimitiveIdempotents bdg qCtx factorRatPoly q8
      val q8Degs = sortInts (List.map #degree q8Idems)
      val q8Sums =
        let val c = Vector.length q8Classes in
          sortInts (List.tabulate (c, fn i =>
            let
              val mi = GrA.classMultiplicationMatrix (q8, i)
              val tot = Vector.foldl (fn (row, a) =>
                IntInf.+ (a, Vector.foldl IntInf.+ (z 0) row)) (z 0) mi
            in
              IntInf.toInt tot
            end))
        end

      (* 4. F_5[A_4] (GAP: |G|=12, 4 classes [1,3,4,4], blocks F_5 (+) F_25 (+) M_3(F_5) -> degrees [1,1,3],
         class mult entry sums [4, 12, 16, 16]!) *)
      val a4Gens = [Perm.fromCycles (4, [[1, 2, 3]]), Perm.fromCycles (4, [[1, 2], [3, 4]])]
      val a4F5 = GrA.permGroupAlgebra bdg (f5Ring, a4Gens)
      val a4Classes = GrA.conjugacyClasses a4F5
      val a4Sizes = sortInts (List.tabulate (Vector.length a4Classes, fn i => #size (Vector.sub (a4Classes, i))))
      val a4Idems = GrA.centralPrimitiveIdempotents bdg f5Ctx (factorFinitePoly f5FF) a4F5
      val a4Degs = sortInts (List.map #degree a4Idems)
      val a4BlockDims = sortInts (List.map (fn ci =>
        MatCtx.rank f5Ctx (GrA.rightMulMatrix (a4F5, #idempotent ci))) a4Idems)
      val a4Sums =
        let val c = Vector.length a4Classes in
          sortInts (List.tabulate (c, fn i =>
            let
              val mi = GrA.classMultiplicationMatrix (a4F5, i)
              val tot = Vector.foldl (fn (row, a) =>
                IntInf.+ (a, Vector.foldl IntInf.+ (z 0) row)) (z 0) mi
            in
              IntInf.toInt tot
            end))
        end

      (* 5. SparseRep for infinite group (Z, +) *)
      val zGroupCtx : IntInf.int RC.group_ctx = {
        name = "Z",
        isAbelian = true,
        identity = z 0,
        isIdentity = fn n => n = z 0,
        equal = fn (a, b) => a = b,
        compare = IntInf.compare,
        toString = IntInf.toString,
        mul = IntInf.+,
        inv = IntInf.~,
        pow = fn (g, k) => IntInf.* (g, k),
        orderOpt = NONE,
        randomOpt = NONE
      }
      val sparseZ = GrA.sparseGroupAlgebra (qRing, zGroupCtx)
      val tPlusInv = GrA.fromTerms (sparseZ, [(z 1, qI 1), (z ~1, qI 1)])
      val tSq = GrA.pow (sparseZ, tPlusInv, z 2)
      val infDecision = GrA.fromGroupGenerators bdg (qRing, zGroupCtx, [z 1])
      val isUndet = case infDecision of E.Undetermined _ => true | E.Decided _ => false
      val f2S3 = GrA.permGroupAlgebra bdg (#ring f2Ctx, [Perm.fromCycles (3, [[1, 2]]), Perm.fromCycles (3, [[1, 2, 3]])])
    in
      ignore classMatSums;
      Expect.that ("groupAlg-Q-S3-GAP",
        GrA.repMode s3 = GrA.VectorRep andalso GrA.groupOrderOpt s3 = SOME (z 6) andalso
        s3Sizes = [1, 2, 3] andalso List.length s3AugBasis = 5 andalso
        List.all (fn x => R.isZero (GrA.augmentation (s3, x))) s3AugBasis andalso
        GrA.isSemisimple qCtx s3 andalso not (GrA.isSemisimple f2Ctx f2S3) andalso
        verifyClassMultTables (qRing, s3) andalso
        s3Degs = [1, 1, 2] andalso verifyGroupAlgIdempotents (qCtx, s3, s3Idems) andalso
        charIdemsMatch andalso involAnti);
      Expect.that ("groupAlg-Q-D4-GAP",
        GrA.groupOrderOpt d4 = SOME (z 8) andalso d4Sizes = [1, 1, 2, 2, 2] andalso
        d4Sums = [5, 5, 10, 10, 10] andalso verifyClassMultTables (qRing, d4) andalso
        d4Degs = [1, 1, 1, 1, 2] andalso verifyGroupAlgIdempotents (qCtx, d4, d4Idems));
      Expect.that ("groupAlg-Q-Q8-GAP",
        GrA.groupOrderOpt q8 = SOME (z 8) andalso q8Sizes = [1, 1, 2, 2, 2] andalso
        q8Sums = [5, 5, 10, 10, 10] andalso verifyClassMultTables (qRing, q8) andalso
        q8Degs = [1, 1, 1, 1, 2] andalso verifyGroupAlgIdempotents (qCtx, q8, q8Idems));
      Expect.that ("groupAlg-F5-A4-GAP",
        GrA.groupOrderOpt a4F5 = SOME (z 12) andalso a4Sizes = [1, 3, 4, 4] andalso
        a4Sums = [4, 12, 16, 16] andalso verifyClassMultTables (f5Ring, a4F5) andalso
        a4Degs = [1, 1, 3] andalso a4BlockDims = [1, 2, 9] andalso
        verifyGroupAlgIdempotents (f5Ctx, a4F5, a4Idems));
      Expect.that ("groupAlg-sparse-infinite-Z",
        GrA.repMode sparseZ = GrA.SparseRep andalso
        not (Option.isSome (GrA.groupOrderOpt sparseZ)) andalso
        not (Option.isSome (GrA.toVectorOpt (sparseZ, tSq))) andalso
        GrA.coeff (sparseZ, tSq, z 0) = qI 2 andalso
        GrA.coeff (sparseZ, tSq, z 2) = qI 1 andalso
        GrA.coeff (sparseZ, tSq, z ~2) = qI 1 andalso
        GrA.trace (sparseZ, tSq) = qI 2 andalso
        GrA.augmentation (sparseZ, tSq) = qI 4 andalso
        List.length (GrA.support (sparseZ, tSq)) = 3 andalso
        GrA.equal (sparseZ, GrA.involution (sparseZ, tSq), tSq) andalso
        isUndet andalso #isCommutative (GrA.algebraCtx sparseZ));
      expectMathError ("non-semisimple-idempotents", E.Domain, fn () =>
        GrA.centralPrimitiveIdempotents bdg f2Ctx (factorFinitePoly RC.gf2FiniteFieldCtx) f2S3)
    end

  (* ---- Test 7: Extended edge cases, algebraic extensions, non-unital & full API coverage ---- *)

  fun testExtendedCoverage () =
    let
      val bdg = NB.strict16MiB
      val qCtx = RC.ratFieldCtx
      val f2FF = RC.gf2FiniteFieldCtx
      val f2Ctx = #field f2FF
      val f4 = FiniteField.init (z 2, 2)
      val f4FF = FiniteField.finiteFieldCtx f4
      val f4Ctx = #field f4FF

      (* 1. Algebraic extension field K = Q(sqrt(2)) = Q[t]/(t^2 - 2):
            A = K[x]/(x^2 - 2) MUST split into K (+) K via PolyFactor.factorAlgExtQ! *)
      val minP = RatPoly.fromCoeffs (ratVec [~2, 0, 1])
      val kCtx = PolyCtx.algExtFieldCtx qCtx (RatPoly.toCoeffs minP, "s")
      val kRing = #ring kCtx
      val k0 = #zero kRing
      val k1 = #one kRing
      val k2 = #fromInt kRing (z 2)
      fun factorAlgExt (p : R.t PolyCtx.poly PolyCtx.poly) =
        #2 (PolyFactor.factorAlgExtQ (minP, p))
      val splitProds = Vector.fromList [
        Vector.fromList [Vector.fromList [k1, k0], Vector.fromList [k0, k1]],
        Vector.fromList [Vector.fromList [k0, k1], Vector.fromList [k2, k0]]
      ]
      val algK = AE.fromBasisProducts bdg (kCtx, splitProds)
      val wmK = AE.wedderburnMalcev bdg factorAlgExt algK
      val kIdems = AE.centralPrimitiveIdempotents bdg factorAlgExt algK
      (* T_2(Q(sqrt(2))) *)
      val t2KProds = Vector.fromList [
        Vector.fromList [Vector.fromList [k1, k0, k0], Vector.fromList [k0, k0, k0], Vector.fromList [k0, k0, k1]],
        Vector.fromList [Vector.fromList [k0, k0, k0], Vector.fromList [k0, k1, k0], Vector.fromList [k0, k0, k0]],
        Vector.fromList [Vector.fromList [k0, k0, k0], Vector.fromList [k0, k0, k1], Vector.fromList [k0, k0, k0]]
      ]
      val t2K = AE.fromBasisProducts bdg (kCtx, t2KProds)
      val wmT2K = AE.wedderburnMalcev bdg factorAlgExt t2K

      (* 2. Non-unital nilpotent algebra (t)/(t^3) over F_2 (dim=2, p=2<=d, tests p^k > d!) *)
      val nilpF2 = AE.fromBasisProducts bdg (f2Ctx, Vector.fromList [
        Vector.fromList [gf2Vec [0, 1], gf2Vec [0, 0]],
        Vector.fromList [gf2Vec [0, 0], gf2Vec [0, 0]]
      ])
      val nilpF2Rad = AE.jacobsonRadical bdg nilpF2
      val nilpF2Ser = List.map VS.dimension (AE.radicalSeries bdg nilpF2)
      val nilpF2Wm = AE.wedderburnMalcevFinite bdg f2FF nilpF2

      (* 3. Scrambled Q x Q in basis {(1,1), (2,3)}: must have isSimple = false! *)
      val qxqScram = AE.fromBasisProducts bdg (qCtx, Vector.fromList [
        Vector.fromList [ratVec [1, 0], ratVec [0, 1]],
        Vector.fromList [ratVec [0, 1], ratVec [~6, 5]]
      ])

      (* 4. Non-unital direct-sum decomposition of scrambled so_3 (+) so_3 over Q *)
      val so3 = SC.fromDense bdg (qCtx, mkSo3Prods ())
      val so3x2 = SC.directSum (so3, so3)
      val so3Scram = SC.changeBasis (so3x2, ratMat [
        [1, 0, 0, 1, 0, 0],
        [0, 1, 0, 0, 1, 0],
        [0, 0, 1, 0, 0, 1],
        [1, 0, 0, ~1, 0, 0],
        [0, 1, 0, 0, ~1, 0],
        [0, 0, 1, 0, 0, ~1]
      ])
      val {summands = so3Parts, ...} = SC.directSumDecomposition factorRatPoly so3Scram
      val so3PartDims = sortInts (List.map SC.dim so3Parts)

      (* 5. Zero-dimensional algebras *)
      val ga0 = GA.fromStructureConstants bdg (qCtx, 0, fn _ => Vector.fromList [])
      val sc0 = SC.fromGenAlg ga0
      val ae0 = AE.fromBasisProducts bdg (qCtx, Vector.fromList [])

      (* 6. MatAlg primitiveIdempotentsFinite on M_3(F_2) and M_2(F_4) *)
      val m3F2 = MA.fullMatrixAlgebra bdg (f2Ctx, 3)
      val (primsM3, rng1) = MA.primitiveIdempotentsFinite bdg f2FF (Random.fromSeed 0w777, m3F2)
      val primM3Ranks = List.map (MatCtx.rank f2Ctx) primsM3
      val m2F4 = MA.fullMatrixAlgebra bdg (f4Ctx, 2)
      val (primsM2F4, _) = MA.primitiveIdempotentsFinite bdg f4FF (rng1, m2F4)
      val primM2F4Ranks = List.map (MatCtx.rank f4Ctx) primsM2F4

      (* 7. Remaining API coverage: AssocAlgExt subalgebra/quotient/directSum/tensorProduct/opposite/ringCtx,
            GenAlg commutator/associator/leftMulMatrix/rightMulMatrix, GroupAlg vectorGroupAlgebra/fromVector *)
      val quatAE = AE.fromBasisProducts bdg (qCtx, mkQuatProds ())
      val quatSub = AE.subalgebra bdg (quatAE, [ratVec [0, 1, 0, 0]])
      val quatOpp = AE.opposite quatAE
      val quatRCtx = AE.ringCtx quatAE
      val quatACtx = AE.algebraCtx quatAE
      val quatMin = AE.minPoly (quatAE, ratVec [0, 1, 0, 0])
      val quatEval = AE.evalPoly (quatAE, quatMin, ratVec [0, 1, 0, 0])
      val quatNorm = AE.norm (quatAE, ratVec [1, 1, 1, 1])
      val quatTrace = AE.trace (quatAE, ratVec [1, 0, 0, 0])
      val t3Q = AE.fromBasisProducts bdg (qCtx, mkUpperTri3 qCtx)
      val {quot = t3QQuot, ...} = AE.quotient (t3Q, VS.basisMatrix (AE.jacobsonRadical bdg t3Q))
      val dsAE = AE.directSum (quatAE, quatAE)
      val tpAE = AE.tensorProduct bdg (quatAE, #subalg quatSub)
      val c2Elts = Vector.fromList [Perm.identity 2, Perm.fromCycles (2, [[1, 2]])]
      val gaC2 = GrA.vectorGroupAlgebra bdg (#ring qCtx, Perm.groupCtx 2, c2Elts)
      val vC2 = GrA.fromVector (gaC2, ratVec [3, ~1])
      val sC2 = GrA.fromScalar (gaC2, qI 2)
    in
      Expect.that ("alg-ext-Qsqrt2-splitting",
        List.length kIdems = 2 andalso List.length (#factors wmK) = 2 andalso
        verifyWedderburnSplitting (kCtx, algK, wmK) andalso
        VS.dimension (#radical wmT2K) = 1 andalso AE.dim (#semisimpleQuotient wmT2K) = 2 andalso
        verifyWedderburnSplitting (kCtx, t2K, wmT2K));
      Expect.that ("non-unital-nilpotent-F2",
        not (AE.hasUnit nilpF2) andalso VS.dimension nilpF2Rad = 2 andalso
        nilpF2Ser = [2, 1, 0] andalso AE.dim (#semisimpleQuotient nilpF2Wm) = 0 andalso
        List.null (#factors nilpF2Wm));
      Expect.that ("scrambled-QxQ-not-simple",
        not (AE.isSimple bdg qxqScram) andalso AE.isSemisimple bdg qxqScram andalso
        AE.isCommutative qxqScram);
      Expect.that ("non-unital-so3-directSumDecomposition",
        so3PartDims = [3, 3]);
      Expect.that ("zero-dim-algebras",
        GA.dim ga0 = 0 andalso GA.hasUnit ga0 andalso GA.isAssociative ga0 andalso
        SC.dim sc0 = 0 andalso SC.isNilpotent sc0 andalso SC.isSolvable sc0 andalso
        AE.dim ae0 = 0 andalso VS.dimension (AE.jacobsonRadical bdg ae0) = 0);
      Expect.that ("matAlg-prims-M3F2-and-M2F4",
        List.length primsM3 = 3 andalso primM3Ranks = [1, 1, 1] andalso
        List.length primsM2F4 = 2 andalso primM2F4Ranks = [1, 1]);
      Expect.that ("remaining-api-coverage",
        AE.dim (#subalg quatSub) = 2 andalso AE.dim quatOpp = 4 andalso
        not (#isCommutative quatRCtx) andalso #isAssociative quatACtx andalso
        Vector.all R.isZero quatEval andalso quatNorm = qI 16 andalso quatTrace = qI 4 andalso
        AE.dim t3QQuot = 3 andalso AE.dim dsAE = 8 andalso AE.dim tpAE = 8 andalso
        GrA.equal (gaC2, GrA.add (gaC2, vC2, sC2), GrA.fromVector (gaC2, ratVec [5, ~1])) andalso
        String.size (GrA.toString (gaC2, vC2)) > 0)
    end

  val tests =
    Test.describe "math/ncalg/core-P2-M1"
      [Test.it "ncalg-budget" testNcalgBudget,
       Test.it "gen-alg-H88" testGenAlg,
       Test.it "struct-const-alg-H89" testStructConstAlg,
       Test.it "assoc-alg-ext-structure-H90" testAssocAlgExtStructure,
       Test.it "assoc-alg-ext-z-orders-H90" testAssocAlgExtZOrders,
       Test.it "mat-alg-H92" testMatAlg,
       Test.it "group-alg-H93" testGroupAlg,
       Test.it "extended-coverage-and-edge-cases" testExtendedCoverage]
end

structure NcalgCoreTestMain =
  Main (struct val name = "math/ncalg/core-P2-M1" val tests = NcalgCoreTest.tests end)
val () = NcalgCoreTestMain.main ()
