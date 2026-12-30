(* libraries: test/unit test/property collections random rational math/algebra math/nt math/poly math/linalg sparse/exact math/ncalg *)
(* QuickCheck property laws for `lib/math/ncalg` across all 10 Pillar 2 engines:
   1. GenAlg (H88): regular representation matrices, commutator/associator laws,
      invertibility, derivations Leibniz rule, centroid commutation, opposite,
      and quotient homomorphism.
   2. StructConstAlg (H89): dense/sparse equivalence, unimodular change-of-basis
      isomorphism & polynomial invariance, Peirce subspace rules, and homomorphisms.
   3. AssocAlgExt (H90): Cayley-Hamilton & minimal polynomial annihilation,
      trace/norm laws, division consistency, Wedderburn central idempotents
      over Q and F_5, and Z-order multiplicator laws.
   4. MatAlg (H92): membership & coordinate round-trip, minPoly/charPoly
      annihilation, centralizer/center commutation, and finite-field primitive
      idempotent orthogonality.
   5. GroupAlg (H93): dense/sparse agreement on S_3, augmentation homomorphism,
      involution anti-automorphism, trace symmetry, class-sum centrality, and
      central primitive idempotents.
   6. FpAlg (H91): Bergman NC GB normal-form idempotence/linearity/congruence,
      finite-quotient coordinate isomorphism, Weyl algebra PBW normalization &
      associativity, and exterior algebra graded-commutativity & associativity.
   7. BasicAlg (H94): Cartan matrix sums, minimal resolution d_n * d_{n-1} = 0,
      Hom_A arrow/idempotent intertwining, projective cover intertwining, and
      A_infinity Stasheff identities on F_2[x]/(x^3).
   8. InvAlg (H96): involution anti-automorphism laws, Sym/Skew decomposition,
      and random word invariance under isometry group generators over F_5.
   9. CliffordAlg (H97): characteristic 0 and characteristic 2 fundamental
      Clifford identities v^2 = Q(v)*1 and u*v + v*u = B(u,v)*1, grade/reversion/
      conjugation involutions, Z/2-grading, faithful spinorRep homomorphism, and
      Lipschitz spinor norm & twisted adjoint reflection.
  10. NonAssocAlg (H98): octonion & split-octonion (Q and F_2) norm
      multiplicativity, Moufang identities, conjugation/inverse laws, Moufang
      triality, special/spin-factor Jordan identity, and 27-dim Albert algebra
      generic cubic minimal polynomial & Freudenthal adjoint x o x# = N(x)*1.

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure NcalgPropsTests =
struct
  structure R = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure MC = MatCtx
  structure PC = PolyCtx
  structure VS = VecSpace
  structure NB = NcalgBudget
  structure GA = GenAlg
  structure SC = StructConstAlg
  structure AE = AssocAlgExt
  structure MA = MatAlg
  structure GrA = GroupAlg
  structure FA = FpAlg
  structure BA = BasicAlg
  structure IA = InvAlg
  structure CA = CliffordAlg
  structure NA = NonAssocAlg

  val bdg : NB.t = {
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

  fun polyEq (ctx : 'a RC.field_ctx) (p : 'a PC.poly, q : 'a PC.poly) : bool =
    vecEq ctx (p, q)

  fun vecMulMat (ctx : 'a RC.field_ctx) (v : 'a vector, m : 'a MC.mat) : 'a vector =
    let
      val rCtx = #ring ctx
      val add = #add rCtx
      val mul = #mul rCtx
      val zero = #zero rCtx
      val rows = Vector.length m
      val cols = if rows = 0 then 0 else Vector.length (Vector.sub (m, 0))
    in
      Vector.tabulate (cols, fn j =>
        let
          fun go (i, acc) =
            if i >= rows then acc
            else go (i + 1, add (acc, mul (Vector.sub (v, i), Vector.sub (Vector.sub (m, i), j))))
        in
          go (0, zero)
        end)
    end

  fun vecAdd (ctx : 'a RC.field_ctx) (a : 'a vector, b : 'a vector) : 'a vector =
    Vector.tabulate (Vector.length a, fn i =>
      #add (#ring ctx) (Vector.sub (a, i), Vector.sub (b, i)))

  fun vecScale (ctx : 'a RC.field_ctx) (c : 'a, v : 'a vector) : 'a vector =
    Vector.map (fn x => #mul (#ring ctx) (c, x)) v

  fun matAdd (ctx : 'a RC.field_ctx) (a : 'a MC.mat, b : 'a MC.mat) : 'a MC.mat =
    Vector.tabulate (Vector.length a, fn i => vecAdd ctx (Vector.sub (a, i), Vector.sub (b, i)))

  fun factorRatPoly (p : R.t PC.poly) : (R.t PC.poly * int) list =
    let val (_, fs) = PolyFactor.factorRatPoly (RatPoly.fromCoeffs p) in
      List.map (fn (f, e) => (RatPoly.toCoeffs f, e)) fs
    end

  fun factorFinitePoly (ffCtx : 'k RC.finite_field_ctx) (p : 'k PC.poly) : ('k PC.poly * int) list =
    #2 (PC.factorFiniteField ffCtx p)

  fun genIntList (len : int, lo : int, hi : int) : int list Gen.gen =
    let
      fun go 0 = Gen.return []
        | go k = Gen.map2 (fn (x, xs) => x :: xs) (Gen.intRange (lo, hi), go (k - 1))
    in
      go len
    end

  fun showIntList (xs : int list) : string =
    "[" ^ String.concatWith "," (List.map Int.toString xs) ^ "]"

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

  (* Lie algebra so(3)_Q: e0*e1=e2, e1*e2=e0, e2*e0=e1 *)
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

  (* Upper triangular 2x2 matrices T_2(K): basis E11, E12, E22 *)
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

  (* Full matrix algebra M_2(K): basis E11, E12, E21, E22 *)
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

  (* ---- 1. GenAlg (H88) Laws ---- *)
  fun lawGenAlg () =
    let
      val quat = GA.fromBasisProducts bdg (qCtx, mkQuatProds ())
      val quatOpp = GA.opposite quat
      val quatDers = GA.derivations quat
      val quatCents = GA.centroid quat
      val so3 = GA.fromBasisProducts bdg (qCtx, mkSo3Prods ())
      val t2 = GA.fromBasisProducts bdg (qCtx, mkUpperTri2 qCtx)
      val t2Rad = GA.ideal bdg (t2, GA.TwoSidedIdeal, [ratVec [0, 1, 0]])
      val {quot = t2Q, projection = t2Proj, ...} = GA.quotient (t2, t2Rad)
      val oneQ = Option.valOf (GA.oneOpt quat)
      val gen = Gen.triple (genIntList (4, ~3, 3), genIntList (4, ~3, 3), genIntList (3, ~3, 3))
      fun show (a, b, c) = showIntList a ^ "," ^ showIntList b ^ "," ^ showIntList c
    in
      runProp ("ncalg-gen-alg-laws", 25,
        Prop.forAllGen (gen, show) (fn (xs, ys, zs) =>
          let
            val x = ratVec xs
            val y = ratVec ys
            val xy = GA.mul (quat, x, y)
            val lOk = vecEq qCtx (vecMulMat qCtx (y, GA.leftMulMatrix (quat, x)), xy)
            val rOk = vecEq qCtx (vecMulMat qCtx (x, GA.rightMulMatrix (quat, y)), xy)
            val oppOk = vecEq qCtx (GA.mul (quatOpp, x, y), GA.mul (quat, y, x))
            val commOk = vecEq qCtx (GA.commutator (quat, x, y), GA.neg (quat, GA.commutator (quat, y, x)))
            val assocOk = vecEq qCtx (GA.associator (quat, x, y, ratVec [1, ~1, 2, 0]), GA.zero quat)
            val invOk =
              if vecEq qCtx (x, GA.zero quat) then GA.invOpt (quat, x) = NONE
              else
                case GA.invOpt (quat, x) of
                  SOME xi =>
                    vecEq qCtx (GA.mul (quat, x, xi), oneQ)
                    andalso vecEq qCtx (GA.mul (quat, xi, x), oneQ)
                | NONE => false
            val derOk =
              List.all (fn dMat =>
                let
                  val lhs = vecMulMat qCtx (xy, dMat)
                  val rhs = GA.add (quat, GA.mul (quat, vecMulMat qCtx (x, dMat), y),
                                          GA.mul (quat, x, vecMulMat qCtx (y, dMat)))
                in
                  vecEq qCtx (lhs, rhs)
                end) quatDers
            val centOk =
              List.all (fn cMat =>
                let
                  val xyC = vecMulMat qCtx (xy, cMat)
                  val xCy = GA.mul (quat, vecMulMat qCtx (x, cMat), y)
                  val xyC2 = GA.mul (quat, x, vecMulMat qCtx (y, cMat))
                in
                  vecEq qCtx (xyC, xCy) andalso vecEq qCtx (xyC, xyC2)
                end) quatCents
            (* Lie Jacobi on so(3) *)
            val u = ratVec zs
            val v = ratVec [List.nth (xs, 0), List.nth (xs, 1), List.nth (xs, 2)]
            val w = ratVec [List.nth (ys, 0), List.nth (ys, 1), List.nth (ys, 2)]
            val jac =
              GA.add (so3,
                GA.add (so3, GA.mul (so3, u, GA.mul (so3, v, w)),
                             GA.mul (so3, v, GA.mul (so3, w, u))),
                GA.mul (so3, w, GA.mul (so3, u, v)))
            val jacOk = vecEq qCtx (jac, GA.zero so3)
            (* Quotient projection homomorphism on T_2(Q) / rad *)
            val t2a = ratVec [List.nth (xs, 0), List.nth (xs, 1), List.nth (xs, 2)]
            val t2b = ratVec [List.nth (ys, 0), List.nth (ys, 1), List.nth (ys, 2)]
            val quotOk =
              vecEq qCtx (MathMap.applyHom (t2Proj, GA.mul (t2, t2a, t2b)),
                          GA.mul (t2Q, MathMap.applyHom (t2Proj, t2a), MathMap.applyHom (t2Proj, t2b)))
          in
            Prop.holds (lOk andalso rOk andalso oppOk andalso commOk andalso assocOk
                        andalso invOk andalso derOk andalso centOk andalso jacOk andalso quotOk)
          end))
    end

  (* ---- 2. StructConstAlg (H89) Laws ---- *)
  fun lawStructConstAlg () =
    let
      val denseM2 = SC.fromDense bdg (qCtx, mkMat2Prods qCtx)
      val sparseM2 = SC.fromSparse bdg (qCtx, 4, SC.toSparseEntries denseM2)
      val e11 = ratVec [1, 0, 0, 0]
      val pd = SC.peirceDecomposition (denseM2, e11)
      val peirceDimsOk =
        #isComplete pd
        andalso VS.dimension (#a00 pd) + VS.dimension (#a01 pd)
                + VS.dimension (#a10 pd) + VS.dimension (#a11 pd) = 4
      val gen = Gen.triple (genIntList (4, ~2, 2), genIntList (4, ~2, 2), Gen.intRange (~2, 2))
      fun show (a, b, k) = showIntList a ^ "," ^ showIntList b ^ "," ^ Int.toString k
    in
      runProp ("ncalg-struct-const-laws", 25,
        Prop.forAllGen (gen, show) (fn (xs, ys, k) =>
          let
            val x = ratVec xs
            val y = ratVec ys
            (* Dense vs sparse exact match *)
            val dsOk =
              vecEq qCtx (SC.mul (denseM2, x, y), SC.mul (sparseM2, x, y))
              andalso polyEq qCtx (SC.minPoly (denseM2, x), SC.minPoly (sparseM2, x))
              andalso polyEq qCtx (SC.charPoly (denseM2, x), SC.charPoly (sparseM2, x))
            (* Unimodular basis change P with det(P) = 1 *)
            val pMat = ratMat [[1, k, 0, 0], [0, 1, 0, 0], [0, 0, 1, ~k], [0, 0, 0, 1]]
            val changed = SC.changeBasis (denseM2, pMat)
            val xP = vecMulMat qCtx (x, pMat)
            val yP = vecMulMat qCtx (y, pMat)
            val prodChanged = vecMulMat qCtx (SC.mul (changed, x, y), pMat)
            val prodOrig = SC.mul (denseM2, xP, yP)
            val chgOk =
              vecEq qCtx (prodChanged, prodOrig)
              andalso polyEq qCtx (SC.charPoly (changed, x), SC.charPoly (denseM2, xP))
              andalso polyEq qCtx (SC.minPoly (changed, x), SC.minPoly (denseM2, xP))
            (* Peirce eigenspace relations on a10 and a01 *)
            val b01 = Vector.sub (VS.basis (#a01 pd), 0)
            val b10 = Vector.sub (VS.basis (#a10 pd), 0)
            val peirceRuleOk =
              vecEq qCtx (SC.mul (denseM2, e11, b01), SC.zero denseM2)
              andalso vecEq qCtx (SC.mul (denseM2, b01, e11), b01)
              andalso vecEq qCtx (SC.mul (denseM2, e11, b10), b10)
              andalso vecEq qCtx (SC.mul (denseM2, b10, e11), SC.zero denseM2)
              andalso VS.member (#a11 pd, SC.mul (denseM2, b10, b01))
              andalso VS.member (#a00 pd, SC.mul (denseM2, b01, b10))
          in
            Prop.holds (peirceDimsOk andalso dsOk andalso chgOk andalso peirceRuleOk)
          end))
    end

  (* ---- 3. AssocAlgExt (H90) Laws ---- *)
  fun lawAssocAlgExt () =
    let
      val m2Q = AE.fromBasisProducts bdg (qCtx, mkMat2Prods qCtx)
      val t2F5 = AE.fromBasisProducts bdg (f5Ctx, mkUpperTri2 f5Ctx)
      val idemsF5 = AE.centralPrimitiveIdempotentsFinite bdg f5FF t2F5
      val radF5 = AE.jacobsonRadical bdg t2F5
      val quatQ = AE.fromBasisProducts bdg (qCtx, mkQuatProds ())
      val natOrd = AE.naturalOrder quatQ
      val maxOrd = AE.maximalOrder bdg natOrd
      val ordOk =
        AE.isMaximalOrder bdg maxOrd
        andalso IntInf.rem (AE.orderDiscriminant natOrd, AE.orderDiscriminant maxOrd) = z 0
      val gen = Gen.triple (genIntList (4, ~3, 3), genIntList (4, ~3, 3), genIntList (3, 0, 4))
      fun show (a, b, c) = showIntList a ^ "," ^ showIntList b ^ "," ^ showIntList c
    in
      runProp ("ncalg-assoc-alg-ext-laws", 25,
        Prop.forAllGen (gen, show) (fn (xs, ys, fs) =>
          let
            val x = ratVec xs
            val y = ratVec ys
            val xy = AE.mul (m2Q, x, y)
            val yx = AE.mul (m2Q, y, x)
            val mp = AE.minPoly (m2Q, x)
            val cp = AE.charPoly (m2Q, x)
            val annOk =
              vecEq qCtx (AE.evalPoly (m2Q, mp, x), AE.zero m2Q)
              andalso vecEq qCtx (AE.evalPoly (m2Q, cp, x), AE.zero m2Q)
            val trNormOk =
              rEq (AE.trace (m2Q, xy), AE.trace (m2Q, yx))
              andalso rEq (AE.norm (m2Q, xy), R.* (AE.norm (m2Q, x), AE.norm (m2Q, y)))
            val divOk =
              case AE.invOpt (m2Q, x) of
                NONE => true
              | SOME _ =>
                  (case (AE.leftDivOpt (m2Q, x, y), AE.rightDivOpt (m2Q, y, x)) of
                     (SOME ld, SOME rd) =>
                       vecEq qCtx (AE.mul (m2Q, x, ld), y)
                       andalso vecEq qCtx (AE.mul (m2Q, rd, x), y)
                   | _ => false)
            (* Central idempotents commute mod J(A) over F_5 *)
            val u = f5Vec fs
            val idemOk =
              List.length idemsF5 = 2
              andalso List.all (fn e =>
                VS.member (radF5, AE.sub (t2F5, AE.mul (t2F5, e, e), e))
                andalso VS.member (radF5, AE.sub (t2F5, AE.mul (t2F5, e, u), AE.mul (t2F5, u, e))))
                idemsF5
          in
            Prop.holds (ordOk andalso annOk andalso trNormOk andalso divOk andalso idemOk)
          end))
    end

  (* ---- 4. MatAlg (H92) Laws ---- *)
  fun lawMatAlg () =
    let
      val e11 = f5Mat [[1, 0, 0], [0, 0, 0], [0, 0, 0]]
      val e12 = f5Mat [[0, 1, 0], [0, 0, 0], [0, 0, 0]]
      val e22 = f5Mat [[0, 0, 0], [0, 1, 0], [0, 0, 0]]
      val e33 = f5Mat [[0, 0, 0], [0, 0, 0], [0, 0, 1]]
      val alg = MA.fromGenerators bdg (f5Ctx, 3, [e11, e12, e22, e33])
      val bas = MA.basis alg
      val d = MA.dim alg
      val cent = MA.centralizer bdg alg
      val ctr = MA.center bdg alg
      val (prims, _) = MA.primitiveIdempotentsFinite bdg f5FF (Random.fromSeed 0w42, alg)
      val rad = MA.jacobsonRadical bdg alg
      val gen = Gen.pair (genIntList (d, 0, 4), genIntList (d, 0, 4))
      fun show (a, b) = showIntList a ^ "," ^ showIntList b
      fun linComb (cs : int list) : FF.elt MC.mat =
        let
          fun go (i, acc) =
            if i >= d then acc
            else go (i + 1, MA.add (alg, acc, MA.scale (alg, f5i (List.nth (cs, i)), Vector.sub (bas, i))))
        in
          go (0, MA.zero alg)
        end
    in
      runProp ("ncalg-mat-alg-laws", 25,
        Prop.forAllGen (gen, show) (fn (cs1, cs2) =>
          let
            val a = linComb cs1
            val b = linComb cs2
            val memOk = MA.member (alg, a) andalso MA.member (alg, MA.mul (alg, a, b))
            val coordOk =
              case MA.coordinatesOpt (alg, a) of
                NONE => false
              | SOME v =>
                  let
                    fun recon (i, acc) =
                      if i >= d then acc
                      else recon (i + 1, MA.add (alg, acc, MA.scale (alg, Vector.sub (v, i), Vector.sub (bas, i))))
                  in
                    matEq f5Ctx (recon (0, MA.zero alg), a)
                  end
            val mp = MA.minPoly (alg, a)
            val cp = MA.charPoly (alg, a)
            val polyOk =
              matEq f5Ctx (MA.evalPoly (alg, mp, a), MA.zero alg)
              andalso matEq f5Ctx (MA.evalPoly (alg, cp, a), MA.zero alg)
              andalso #equal (#ring f5Ctx)
                        (MA.det (alg, MA.mul (alg, a, b)),
                         #mul (#ring f5Ctx) (MA.det (alg, a), MA.det (alg, b)))
            val centOk =
              Vector.all (fn c => matEq f5Ctx (MA.mul (alg, c, a), MA.mul (alg, a, c))) (MA.basis cent)
              andalso Vector.all (fn zM =>
                MA.member (alg, zM) andalso matEq f5Ctx (MA.mul (alg, zM, a), MA.mul (alg, a, zM)))
                (MA.basis ctr)
            val primOk =
              List.length prims = 3
              andalso Vector.length rad = 1
              andalso List.all (fn e => matEq f5Ctx (MA.mul (alg, e, e), e)) prims
          in
            Prop.holds (memOk andalso coordOk andalso polyOk andalso centOk andalso primOk)
          end))
    end

  (* ---- 5. GroupAlg (H93) Laws ---- *)
  fun lawGroupAlg () =
    let
      val s3Gens = [Perm.fromCycles (3, [[1, 2]]), Perm.fromCycles (3, [[1, 2, 3]])]
      val denseS3 = GrA.permGroupAlgebra bdg (qRing, s3Gens)
      val sparseS3 = GrA.sparseGroupAlgebra (qRing, Perm.groupCtx 3)
      val elems = Option.valOf (GrA.groupElementsOpt denseS3)
      val augBasis = GrA.augmentationIdealBasis denseS3
      val cSums = GrA.classSums denseS3
      val idems = GrA.centralPrimitiveIdempotents bdg qCtx factorRatPoly denseS3
      val augBasisOk =
        List.length augBasis = 5
        andalso List.all (fn u => R.isZero (GrA.augmentation (denseS3, u))) augBasis
      val idemSum =
        List.foldl (fn (ci, acc) => GrA.add (denseS3, acc, #idempotent ci)) (GrA.zero denseS3) idems
      val idemBaseOk =
        List.length idems = 3
        andalso GrA.equal (denseS3, idemSum, GrA.one denseS3)
        andalso List.all (fn ci =>
          GrA.equal (denseS3, GrA.mul (denseS3, #idempotent ci, #idempotent ci), #idempotent ci)) idems
      val gen = Gen.pair (genIntList (6, ~2, 2), genIntList (6, ~2, 2))
      fun show (a, b) = showIntList a ^ "," ^ showIntList b
    in
      runProp ("ncalg-group-alg-laws", 25,
        Prop.forAllGen (gen, show) (fn (xs, ys) =>
          let
            val termsX = List.tabulate (6, fn i => (Vector.sub (elems, i), qi (List.nth (xs, i))))
            val termsY = List.tabulate (6, fn i => (Vector.sub (elems, i), qi (List.nth (ys, i))))
            val dx = GrA.fromVector (denseS3, ratVec xs)
            val dy = GrA.fromVector (denseS3, ratVec ys)
            val sx = GrA.fromTerms (sparseS3, termsX)
            val sy = GrA.fromTerms (sparseS3, termsY)
            val dxy = GrA.mul (denseS3, dx, dy)
            val sxy = GrA.mul (sparseS3, sx, sy)
            val sparseDenseOk =
              GrA.equal (denseS3, dxy, GrA.fromTerms (denseS3, GrA.toTerms (sparseS3, sxy)))
            val augOk =
              rEq (GrA.augmentation (denseS3, dxy),
                       R.* (GrA.augmentation (denseS3, dx), GrA.augmentation (denseS3, dy)))
              andalso rEq (GrA.augmentation (denseS3, GrA.add (denseS3, dx, dy)),
                               R.+ (GrA.augmentation (denseS3, dx), GrA.augmentation (denseS3, dy)))
            val invOk =
              GrA.equal (denseS3, GrA.involution (denseS3, GrA.involution (denseS3, dx)), dx)
              andalso GrA.equal (denseS3, GrA.involution (denseS3, dxy),
                                 GrA.mul (denseS3, GrA.involution (denseS3, dy), GrA.involution (denseS3, dx)))
            val trOk =
              rEq (GrA.trace (denseS3, dxy), GrA.trace (denseS3, GrA.mul (denseS3, dy, dx)))
              andalso rEq (GrA.trace (denseS3, GrA.involution (denseS3, dx)), GrA.trace (denseS3, dx))
            val centerOk =
              Vector.all (fn ks =>
                GrA.equal (denseS3, GrA.mul (denseS3, ks, dx), GrA.mul (denseS3, dx, ks))) cSums
              andalso List.all (fn ci =>
                GrA.equal (denseS3, GrA.mul (denseS3, #idempotent ci, dx),
                                    GrA.mul (denseS3, dx, #idempotent ci))) idems
          in
            Prop.holds (augBasisOk andalso idemBaseOk andalso sparseDenseOk
                        andalso augOk andalso invOk andalso trOk andalso centerOk)
          end))
    end

  (* ---- 6. FpAlg (H91) Laws ---- *)
  fun lawFpAlg () =
    let
      (* 4-dim Clifford/quaternion quotient K<x,y>/<x^2-1, y^2-1, y*x+x*y> *)
      val fa = FA.freeAlgebra (qCtx, Vector.fromList ["x", "y"], FA.DegLex)
      val vx = FA.var (fa, 0)
      val vy = FA.var (fa, 1)
      val v1 = FA.one fa
      val rels = [
        FA.sub (fa, FA.mul (fa, vx, vx), v1),
        FA.sub (fa, FA.mul (fa, vy, vy), v1),
        FA.add (fa, FA.mul (fa, vy, vx), FA.mul (fa, vx, vy))
      ]
      val fpAlg =
        case FA.fpAlgebra bdg (fa, rels) of
          MathError.Decided a => a
        | MathError.Undetermined _ => raise Fail "fpAlgebra failed"
      val fq = Option.valOf (FA.toFiniteQuotient bdg fpAlg)
      val weyl = FA.weylAlgebra (qCtx, 1)
      val wFa = FA.pbwFreeAlg weyl
      val wx = FA.var (wFa, 0)
      val wd = FA.var (wFa, 1)
      val ext3 = FA.exteriorAlgebra bdg (qCtx, 3)
      val gen = Gen.triple (genIntList (5, ~2, 2), genIntList (5, ~2, 2), genIntList (3, ~2, 2))
      fun show (a, b, c) = showIntList a ^ "," ^ showIntList b ^ "," ^ showIntList c
      fun mkNcPoly (cs : int list) : R.t FA.nc_poly =
        FA.fromTerms (fa, [
          (Vector.fromList [], qi (List.nth (cs, 0))),
          (Vector.fromList [0], qi (List.nth (cs, 1))),
          (Vector.fromList [1], qi (List.nth (cs, 2))),
          (Vector.fromList [0, 1], qi (List.nth (cs, 3))),
          (Vector.fromList [1, 0], qi (List.nth (cs, 4)))
        ])
      fun mkWeylPoly (cs : int list) : R.t FA.nc_poly =
        FA.fromTerms (wFa, [
          (Vector.fromList [], qi (List.nth (cs, 0))),
          (Vector.fromList [0], qi (List.nth (cs, 1))),
          (Vector.fromList [1], qi (List.nth (cs, 2))),
          (Vector.fromList [1, 0], qi (List.nth (cs, 3)))
        ])
    in
      runProp ("ncalg-fp-alg-laws", 25,
        Prop.forAllGen (gen, show) (fn (cs1, cs2, vs) =>
          let
            val p = mkNcPoly cs1
            val q = mkNcPoly cs2
            val rp = FA.fpReduce (fpAlg, p)
            val rq = FA.fpReduce (fpAlg, q)
            val nfIdem = FA.fpEqual (fpAlg, FA.fpReduce (fpAlg, rp), rp)
            val nfCong = FA.fpEqual (fpAlg, FA.fpMul (fpAlg, p, q), FA.fpMul (fpAlg, rp, rq))
            val coordRt = FA.fpEqual (fpAlg, #fromCoords fq (#toCoords fq rp), rp)
            val mulCoordOk =
              let
                val cp = #toCoords fq rp
                val cq = #toCoords fq rq
                val tabs = #mulTables fq
                val rhs =
                  let
                    fun go (j, acc) =
                      if j >= #dim fq then acc
                      else go (j + 1, vecAdd qCtx (acc, vecScale qCtx (Vector.sub (cq, j),
                                        vecMulMat qCtx (cp, Vector.sub (tabs, j)))))
                  in
                    go (0, Vector.tabulate (#dim fq, fn _ => R.zero))
                  end
              in
                vecEq qCtx (#toCoords fq (FA.fpMul (fpAlg, rp, rq)), rhs)
              end
            (* Weyl PBW normalization & associativity *)
            val wp = mkWeylPoly cs1
            val wq = mkWeylPoly cs2
            val wr = FA.add (wFa, wx, wd)
            val pbwIdem = FA.isZero (FA.sub (wFa, FA.pbwNormalize (weyl, FA.pbwNormalize (weyl, wp)),
                                                  FA.pbwNormalize (weyl, wp)))
            val pbwAssoc =
              FA.isZero (FA.sub (wFa,
                FA.pbwMul (weyl, FA.pbwMul (weyl, wp, wq), wr),
                FA.pbwMul (weyl, wp, FA.pbwMul (weyl, wq, wr))))
            val comm1 = FA.sub (wFa, FA.pbwMul (weyl, wd, wx), FA.pbwMul (weyl, wx, wd))
            val pbwCommOk = FA.isZero (FA.sub (wFa, comm1, FA.one wFa))
            (* Exterior algebra degree-1 alternating + associativity *)
            val e1 = ratVec [0, List.nth (vs, 0), List.nth (vs, 1), 0, List.nth (vs, 2), 0, 0, 0]
            val e2 = ratVec [0, List.nth (cs1, 0), List.nth (cs1, 1), 0, List.nth (cs1, 2), 0, 0, 0]
            val e3 = ratVec [List.nth (cs2, 0), List.nth (cs2, 1), 0, List.nth (cs2, 2), 0, List.nth (cs2, 3), 0, 0]
            val extAlt =
              vecEq qCtx (FA.exteriorWedge (ext3, e1, e1), Vector.tabulate (8, fn _ => R.zero))
              andalso vecEq qCtx (FA.exteriorWedge (ext3, e1, e2),
                                  vecScale qCtx (qi ~1, FA.exteriorWedge (ext3, e2, e1)))
            val extAssoc =
              vecEq qCtx (FA.exteriorWedge (ext3, FA.exteriorWedge (ext3, e1, e2), e3),
                          FA.exteriorWedge (ext3, e1, FA.exteriorWedge (ext3, e2, e3)))
          in
            Prop.holds (nfIdem andalso nfCong andalso coordRt andalso mulCoordOk
                        andalso pbwIdem andalso pbwAssoc andalso pbwCommOk
                        andalso extAlt andalso extAssoc)
          end))
    end

  (* ---- 7. BasicAlg (H94) Laws ---- *)
  fun lawBasicAlg () =
    let
      (* Local algebra F_2[x] / (x^3) *)
      val q1 : BA.quiver = {
        numVertices = 1,
        arrows = Vector.fromList [{id = 0, source = 0, target = 0, name = "x"}]
      }
      val x3Path : BA.path = {startVertex = 0, endVertex = 0, arrows = [0, 0, 0]}
      val algK3 = BA.fromQuiverRelations bdg (f2Ctx, q1, [[(x3Path, true)]])
      val s0 = BA.simpleModule (algK3, 0)
      val p0 = BA.projectiveModule (algK3, 0)
      val res = BA.projectiveResolution bdg (algK3, s0, 4)
      val _ = BA.resolutionToChainComplex (algK3, res)
      val diffs = #differentials res
      val dSqZero =
        let
          fun go i =
            if i >= Vector.length diffs - 1 then true
            else
              let
                val prod = MC.mul (#ring f2Ctx) (Vector.sub (diffs, i + 1), Vector.sub (diffs, i))
              in
                Vector.all (Vector.all (fn b => not b)) prod andalso go (i + 1)
              end
        in
          go 0
        end
      val homs = BA.homSpace (algK3, p0, p0)
      val {cover = covP, epimorphism = epiP, ...} = BA.projectiveCover (algK3, s0)
      val aInf = BA.aInfinityMaps bdg (algK3, s0, 4, 4)
      val cartan = BA.cartanMatrix algK3
      val cartanOk = IntMat.sub (cartan, 0, 0) = z 3 andalso BA.dim algK3 = 3
      val gen = Gen.triple (Gen.intRange (0, 1), Gen.intRange (0, 1), Gen.intRange (0, 1))
      fun show (a, b, c) = "(" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^ ")"
    in
      runProp ("ncalg-basic-alg-laws", 16,
        Prop.forAllGen (gen, show) (fn (c0, c1, c2) =>
          let
            (* Random linear combination of Hom(P0, P0) intertwines arrow x *)
            val h0 = List.nth (homs, 0)
            val h1 = List.nth (homs, 1)
            val h2 = List.nth (homs, 2)
            val zMat = f2Mat [[0, 0, 0], [0, 0, 0], [0, 0, 0]]
            val fMat =
              let
                val a0 = if c0 = 1 then matAdd f2Ctx (zMat, h0) else zMat
                val a1 = if c1 = 1 then matAdd f2Ctx (a0, h1) else a0
              in
                if c2 = 1 then matAdd f2Ctx (a1, h2) else a1
              end
            val arrowP = Vector.sub (#arrowMats p0, 0)
            val homIntertwine =
              matEq f2Ctx (MC.mul (#ring f2Ctx) (arrowP, fMat), MC.mul (#ring f2Ctx) (fMat, arrowP))
            (* Projective cover epi intertwines arrow x *)
            val epiIntertwine =
              matEq f2Ctx (MC.mul (#ring f2Ctx) (Vector.sub (#arrowMats covP, 0), epiP),
                           MC.mul (#ring f2Ctx) (epiP, Vector.sub (#arrowMats s0, 0)))
            (* Stasheff identity on random homogeneous degree-1 inputs *)
            val in1 = (1, Vector.fromList [c0 = 1])
            val in2 = (1, Vector.fromList [c1 = 1])
            val in3 = (1, Vector.fromList [c2 = 1])
            val stasheffOk =
              BA.verifyStasheff (f2Ctx, aInf, [in1, in2, in3])
              andalso BA.verifyStasheff (f2Ctx, aInf, [in1, in2, in3, in1])
          in
            Prop.holds (cartanOk andalso dSqZero andalso homIntertwine
                        andalso epiIntertwine andalso stasheffOk)
          end))
    end

  (* ---- 8. InvAlg (H96) Laws ---- *)
  fun lawInvAlg () =
    let
      val id2Q = ratMat [[1, 0], [0, 1]]
      val adjO2 = IA.adjointAlgebra bdg (qCtx, [id2Q])
      val symSp = IA.symmetricSpace adjO2
      val skewSp = IA.skewSymmetricSpace adjO2
      val dimSplitOk = VS.dimension symSp + VS.dimension skewSp = IA.dim adjO2
      (* Symplectic form J_2 over F_5 *)
      val j2F5 = f5Mat [[0, 1], [4, 0]]
      val (isoGrp, _) = IA.isometryGroup bdg f5FF (Random.fromSeed 0w77, [j2F5])
      val isoGens = Vector.fromList (#generators isoGrp)
      val nIso = Vector.length isoGens
      val gen = Gen.triple (genIntList (4, ~2, 2), genIntList (4, ~2, 2), genIntList (3, 0, nIso - 1))
      fun show (a, b, w) = showIntList a ^ "," ^ showIntList b ^ "," ^ showIntList w
    in
      runProp ("ncalg-inv-alg-laws", 25,
        Prop.forAllGen (gen, show) (fn (xs, ys, ws) =>
          let
            val x = IA.fromCoords (adjO2, ratVec xs)
            val y = IA.fromCoords (adjO2, ratVec ys)
            val sx = IA.star (adjO2, x)
            val sy = IA.star (adjO2, y)
            val xy = IA.mul (adjO2, x, y)
            val involOk =
              vecEq qCtx (IA.toCoords (adjO2, IA.star (adjO2, sx)), IA.toCoords (adjO2, x))
            val antiOk =
              vecEq qCtx (IA.toCoords (adjO2, IA.star (adjO2, xy)),
                          IA.toCoords (adjO2, IA.mul (adjO2, sy, sx)))
            val symPlus = IA.add (adjO2, x, sx)
            val skewMinus = IA.sub (adjO2, x, sx)
            val decompOk =
              IA.isSymmetric (adjO2, symPlus)
              andalso IA.isSkewSymmetric (adjO2, skewMinus)
              andalso VS.member (symSp, IA.toCoords (adjO2, symPlus))
              andalso VS.member (skewSp, IA.toCoords (adjO2, skewMinus))
            (* Random product of isometry generators preserves J_2 over F_5 *)
            val wordMat =
              List.foldl (fn (idx, acc) =>
                MC.mul (#ring f5Ctx) (acc, Vector.sub (isoGens, idx)))
                (f5Mat [[1, 0], [0, 1]]) ws
            val isomOk = nIso > 0 andalso IA.isIsometryOfForms f5Ctx ([j2F5], wordMat)
          in
            Prop.holds (dimSplitOk andalso involOk andalso antiOk andalso decompOk andalso isomOk)
          end))
    end

  (* ---- 9. CliffordAlg (H97) Laws (Char 0 and Char 2) ---- *)
  fun lawCliffordAlg () =
    let
      val clQ = CA.fromDiagonal bdg (qCtx, ratVec [1, ~1, 2])
      val sRepQ = CA.spinorRep bdg clQ
      val qF2Mat = f2Mat [[1, 1], [0, 1]]
      val clF2 = CA.fromQuadMatrix bdg (f2Ctx, qF2Mat)
      val sRepF2 = CA.spinorRep bdg clF2
      val gen = Gen.triple (genIntList (3, ~2, 2), genIntList (3, ~2, 2), genIntList (4, 0, 1))
      fun show (u, v, b) = showIntList u ^ "," ^ showIntList v ^ "," ^ showIntList b
      fun evalQuad (ctx : 'a RC.field_ctx) (qM : 'a MC.mat, v : 'a vector) : 'a =
        let
          val rCtx = #ring ctx
          val vQ = vecMulMat ctx (v, qM)
          fun dot (i, acc) =
            if i >= Vector.length v then acc
            else dot (i + 1, #add rCtx (acc, #mul rCtx (Vector.sub (vQ, i), Vector.sub (v, i))))
        in
          dot (0, #zero rCtx)
        end
    in
      runProp ("ncalg-clifford-alg-laws", 25,
        Prop.forAllGen (gen, show) (fn (us, vs, bs) =>
          let
            val uVec = ratVec us
            val vVec = ratVec vs
            val cu = CA.fromVector (clQ, uVec)
            val cv = CA.fromVector (clQ, vVec)
            val qu = evalQuad qCtx (CA.quadMatrix clQ, uVec)
            val qv = evalQuad qCtx (CA.quadMatrix clQ, vVec)
            val qUV = evalQuad qCtx (CA.quadMatrix clQ, vecAdd qCtx (uVec, vVec))
            val bUV = R.- (R.- (qUV, qu), qv)
            val fundQ =
              CA.equal (clQ, CA.mul (clQ, cu, cu), CA.fromScalar (clQ, qu))
              andalso CA.equal (clQ, CA.add (clQ, CA.mul (clQ, cu, cv), CA.mul (clQ, cv, cu)),
                                CA.fromScalar (clQ, bUV))
            (* General mixed elements x, y *)
            val x = CA.add (clQ, CA.fromScalar (clQ, qi (List.nth (us, 0))), CA.add (clQ, cu, CA.mul (clQ, cu, cv)))
            val y = CA.add (clQ, CA.fromScalar (clQ, qi (List.nth (vs, 0))), cv)
            val xy = CA.mul (clQ, x, y)
            val alphaOk =
              CA.equal (clQ, CA.mainInvolution (clQ, CA.mainInvolution (clQ, x)), x)
              andalso CA.equal (clQ, CA.mainInvolution (clQ, xy),
                                CA.mul (clQ, CA.mainInvolution (clQ, x), CA.mainInvolution (clQ, y)))
            val revOk =
              CA.equal (clQ, CA.reversion (clQ, CA.reversion (clQ, x)), x)
              andalso CA.equal (clQ, CA.reversion (clQ, xy),
                                CA.mul (clQ, CA.reversion (clQ, y), CA.reversion (clQ, x)))
            val parityOk =
              CA.equal (clQ, CA.add (clQ, CA.evenPart (clQ, x), CA.oddPart (clQ, x)), x)
              andalso CA.isEven (clQ, CA.mul (clQ, CA.oddPart (clQ, x), CA.oddPart (clQ, y)))
            val repOk =
              matEq qCtx (#eval sRepQ xy, MC.mul qRing (#eval sRepQ x, #eval sRepQ y))
            val spinOk =
              if R.isZero qu then true
              else
                (case (CA.spinorNorm (clQ, cu), CA.twistedAdjointAction (clQ, cu)) of
                   (SOME sn, SOME reflMat) =>
                     rEq (sn, qu)
                     andalso rEq (evalQuad qCtx (CA.quadMatrix clQ, vecMulMat qCtx (vVec, reflMat)), qv)
                 | _ => false)
            (* Characteristic 2 fundamental Clifford identity & spinorRep *)
            val u2 = f2Vec [List.nth (bs, 0), List.nth (bs, 1)]
            val v2 = f2Vec [List.nth (bs, 2), List.nth (bs, 3)]
            val cu2 = CA.fromVector (clF2, u2)
            val cv2 = CA.fromVector (clF2, v2)
            val qu2 = evalQuad f2Ctx (qF2Mat, u2)
            val qv2 = evalQuad f2Ctx (qF2Mat, v2)
            val qUV2 = evalQuad f2Ctx (qF2Mat, vecAdd f2Ctx (u2, v2))
            val bUV2 = (qUV2 <> qu2) <> qv2
            val char2Ok =
              CA.equal (clF2, CA.mul (clF2, cu2, cu2), CA.fromScalar (clF2, qu2))
              andalso CA.equal (clF2, CA.add (clF2, CA.mul (clF2, cu2, cv2), CA.mul (clF2, cv2, cu2)),
                                CA.fromScalar (clF2, bUV2))
              andalso matEq f2Ctx (#eval sRepF2 (CA.mul (clF2, cu2, cv2)),
                                   MC.mul (#ring f2Ctx) (#eval sRepF2 cu2, #eval sRepF2 cv2))
          in
            Prop.holds (fundQ andalso alphaOk andalso revOk andalso parityOk
                        andalso repOk andalso spinOk andalso char2Ok)
          end))
    end

  (* ---- 10. NonAssocAlg (H98) Laws ---- *)
  fun lawNonAssocAlg () =
    let
      val octQ = NA.octonionAlgebra (qCtx, (qi ~1, qi ~1, qi ~1))
      val splitF2 = NA.splitOctonionAlgebra f2Ctx
      val spinQ = NA.spinFactor (qCtx, ratMat [[1, 0, 0], [0, ~1, 0], [0, 0, 2]])
      val albertQ = NA.splitAlbertAlgebra qCtx
      val oneA = NA.jordanOne albertQ
      val gen = Gen.triple (genIntList (8, ~2, 2), genIntList (8, ~2, 2), genIntList (8, ~2, 2))
      fun show (a, b, c) = showIntList a ^ "," ^ showIntList b ^ "," ^ showIntList c
      fun mkAlbertElt (xs : int list, ys : int list, zs : int list) : R.t vector =
        Vector.fromList [
          qi (List.nth (xs, 0)), qi (List.nth (xs, 1)), qi (List.nth (xs, 2)),
          qi (List.nth (xs, 3)), qi (List.nth (xs, 4)), qi (List.nth (xs, 5)), qi (List.nth (xs, 6)),
          qi (List.nth (xs, 7)), qi 0, qi 0, qi 0,
          qi (List.nth (ys, 0)), qi (List.nth (ys, 1)), qi 0, qi 0,
          qi (List.nth (ys, 2)), qi 0, qi 0, qi 0,
          qi (List.nth (zs, 0)), qi 0, qi (List.nth (zs, 1)), qi 0,
          qi 0, qi (List.nth (zs, 2)), qi 0, qi 0
        ]
    in
      runProp ("ncalg-non-assoc-laws", 20,
        Prop.forAllGen (gen, show) (fn (xs, ys, zs) =>
          let
            val ox = ratVec xs
            val oy = ratVec ys
            val oz = ratVec zs
            val compOk =
              NA.verifyCompositionIdentity (octQ, ox, oy)
              andalso NA.verifyMoufangIdentities (octQ, ox, oy, oz)
            val normX = NA.compNorm (octQ, ox)
            val conjOk =
              vecEq qCtx (NA.compMul (octQ, ox, NA.compConj (octQ, ox)),
                          vecScale qCtx (normX, NA.compOne octQ))
            val invOk =
              if R.isZero normX then NA.compInvOpt (octQ, ox) = NONE
              else
                case NA.compInvOpt (octQ, ox) of
                  SOME invX =>
                    vecEq qCtx (NA.compMul (octQ, ox, invX), NA.compOne octQ)
                    andalso vecEq qCtx (NA.compMul (octQ, invX, ox), NA.compOne octQ)
                | NONE => false
            (* Characteristic 2 split octonions norm multiplicativity & Moufang *)
            val fx = f2Vec xs
            val fy = f2Vec ys
            val fz = f2Vec zs
            val f2OctOk =
              NA.verifyCompositionIdentity (splitF2, fx, fy)
              andalso NA.verifyMoufangIdentities (splitF2, fx, fy, fz)
            (* Triality from unit octonion +-e_i *)
            val unitIdx = Int.abs (List.nth (xs, 0)) mod 8
            val uOct = Vector.tabulate (8, fn i => if i = unitIdx then qi 1 else R.zero)
            val triOk = NA.trialityCheck (octQ, NA.trialityFromUnit (octQ, uOct))
            (* Spin-factor Jordan identity *)
            val sjX = ratVec [List.nth (xs, 0), List.nth (xs, 1), List.nth (xs, 2), List.nth (xs, 3)]
            val sjY = ratVec [List.nth (ys, 0), List.nth (ys, 1), List.nth (ys, 2), List.nth (ys, 3)]
            val spinOk =
              vecEq qCtx (NA.jordanMul (spinQ, sjX, sjY), NA.jordanMul (spinQ, sjY, sjX))
              andalso NA.verifyJordanIdentity (spinQ, sjX, sjY)
            (* 27-dim split Albert algebra: generic cubic minPoly + Freudenthal adjoint x o x# = N(x)*1 *)
            val ax = mkAlbertElt (xs, ys, zs)
            val gmp = NA.jordanGenericMinPoly (albertQ, ax)
            val ax2 = NA.jordanMul (albertQ, ax, ax)
            val ax3 = NA.jordanMul (albertQ, ax2, ax)
            val tVal = #trace gmp
            val sVal = Option.valOf (#quadTraceOpt gmp)
            val nVal = Option.valOf (#cubicNormOpt gmp)
            val cubicEval =
              vecAdd qCtx (
                vecAdd qCtx (ax3, vecScale qCtx (R.~ tVal, ax2)),
                vecAdd qCtx (vecScale qCtx (sVal, ax), vecScale qCtx (R.~ nVal, oneA)))
            val sharpX = NA.jordanSharp (albertQ, ax)
            val albertOk =
              #degree gmp = 3
              andalso vecEq qCtx (cubicEval, Vector.tabulate (27, fn _ => R.zero))
              andalso vecEq qCtx (NA.jordanMul (albertQ, ax, sharpX), vecScale qCtx (nVal, oneA))
              andalso NA.verifyJordanIdentity (albertQ, ax, mkAlbertElt (ys, zs, xs))
          in
            Prop.holds (compOk andalso conjOk andalso invOk andalso f2OctOk
                        andalso triOk andalso spinOk andalso albertOk)
          end))
    end

  val tests =
    Test.describe "math/ncalg/props"
      [Test.it "law-gen-alg-H88" lawGenAlg,
       Test.it "law-struct-const-alg-H89" lawStructConstAlg,
       Test.it "law-assoc-alg-ext-H90" lawAssocAlgExt,
       Test.it "law-mat-alg-H92" lawMatAlg,
       Test.it "law-group-alg-H93" lawGroupAlg,
       Test.it "law-fp-alg-H91" lawFpAlg,
       Test.it "law-basic-alg-H94" lawBasicAlg,
       Test.it "law-inv-alg-H96" lawInvAlg,
       Test.it "law-clifford-alg-H97" lawCliffordAlg,
       Test.it "law-non-assoc-alg-H98" lawNonAssocAlg]
end

structure NcalgPropsTestsMain =
  Main (struct val name = "math/ncalg/props" val tests = NcalgPropsTests.tests end)
val () = NcalgPropsTestsMain.main ()
