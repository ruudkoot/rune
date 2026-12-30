(* libraries: test/unit collections rational random math/algebra math/nt math/poly math/linalg sparse/exact *)
(* Pillar 2 Milestones P2.M2 & P2.M3 verification suite for:
   - FpAlg (H91): Bergman NC GB, Singular 4.3.2 freegb/lpHilbert cross-checks,
     Ufnarovskii finiteness & rational Hilbert series, PBW/Weyl/G-algebras,
     left GB, exterior algebras, 16 MiB non-terminating bomb.
   - BasicAlg (H94): quivers with admissible relations, projective actions,
     p-group algebras F_2[C_2] and F_2[C_2 x C_2], Kronecker quiver, A_3
     Nakayama, minimal projective resolutions, ChainComplex, Ext, Tor,
     graded Yoneda cohomology ring, and Kadeishvili/Merkulov A_infinity maps
     with non-trivial Massey product m_3 <> 0 + exact Stasheff identities on K[x]/(x^3).
   - InvAlg (H96): *-algebras, Brooksbank-Wilson adjoint algebras, Taft *-invariant
     Wedderburn decomposition, classification into Symplectic/Orthogonal/Unitary/Exchange
     (including char 2), and finite-field isometry & pseudo-isometry groups.
   - CliffordAlg (H97): Cl_{0,1}, Cl_{0,2} = H, Cl_{1,1} = M_2, char-2 quadratic
     forms, reversion anti-involution, center, spinor norm, twisted adjoint action,
     compact faithful spinorRep, and n = 20 dimension bomb.
   - NonAssocAlg (H98): Cayley-Dickson octonions O, split Zorn octonions (Q & F_2),
     Moufang triality, 14-dim G_2 = Der(O), special/spin-factor Jordan algebras,
     and 27-dim exceptional Albert algebra H_3(O) with Jordan identity, degree-3
     generic minimal polynomial, Peirce 1+16+10 decomposition, and 52-dim F_4 = Der(H_3(O)). *)

structure NcalgAdvTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure FF = FiniteField

  val strictBdg : FpAlg.budget = {
    math = MathBudget.strict16MiB,
    maxAlgDim = 64,
    maxGbDegree = 10,
    maxGbPolys = 64,
    maxGbOverlaps = 512,
    maxResolutionDeg = 8,
    maxCliffordDim = 10,
    maxGroupOrder = 32
  }

  val qCtx : R.t RC.field_ctx = RC.ratFieldCtx
  val qRing : R.t RC.ring_ctx = #ring qCtx
  val f2FF : bool RC.finite_field_ctx = RC.gf2FiniteFieldCtx
  val f2Ctx : bool RC.field_ctx = #field f2FF

  val f5Field : FF.field = FF.init (IntInf.fromInt 5, 1)
  val f5FF : FF.elt RC.finite_field_ctx = FF.finiteFieldCtx f5Field
  val f5Ctx : FF.elt RC.field_ctx = #field f5FF

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun qInt (n : int) : R.t = R.fromInt n
  fun qFrac (a : int, b : int) : R.t = R.make (z a, z b)
  fun f5Int (n : int) : FF.elt = FF.ofInt (f5Field, z n)

  fun ratVec (xs : int list) : R.t vector = Vector.fromList (List.map qInt xs)
  fun ratMat (rows : int list list) : R.t MatCtx.mat = Vector.fromList (List.map ratVec rows)
  fun f5Vec (xs : int list) : FF.elt vector = Vector.fromList (List.map f5Int xs)
  fun f5Mat (rows : int list list) : FF.elt MatCtx.mat = Vector.fromList (List.map f5Vec rows)
  fun f2Vec (xs : int list) : bool vector = Vector.fromList (List.map (fn n => n mod 2 <> 0) xs)
  fun f2Mat (rows : int list list) : bool MatCtx.mat = Vector.fromList (List.map f2Vec rows)

  fun vecEq (ctx : 'k RC.field_ctx) (a : 'k vector, b : 'k vector) : bool =
    Vector.length a = Vector.length b andalso
    let
      val eq = #equal (#ring ctx)
      fun go i =
        if i >= Vector.length a then true
        else eq (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
    in
      go 0
    end

  fun matEq (ctx : 'k RC.field_ctx) (a : 'k MatCtx.mat, b : 'k MatCtx.mat) : bool =
    Vector.length a = Vector.length b andalso
    let
      fun go i =
        if i >= Vector.length a then true
        else vecEq ctx (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
    in
      go 0
    end

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": did not raise"))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.fail (label ^ ": expected " ^ MathError.kindToString expected
                        ^ ", got " ^ MathError.kindToString kind ^ " (" ^ msg ^ ")")

  fun intVecToList (v : int vector) : int list = Vector.foldr op:: [] v

  fun factorRatCtxPoly (p : R.t PolyCtx.poly) : (R.t PolyCtx.poly * int) list =
    let
      val rp = RatPoly.fromCoeffs p
      val (_, facs) = PolyFactor.factorRatPoly rp
    in
      List.map (fn (f, e) => (RatPoly.toCoeffs f, e)) facs
    end

  (* ================================================================ *)
  (* 1. FpAlg (H91): Free alg, Bergman NC GB, Singular cross-checks,  *)
  (*    Hilbert series, PBW/Weyl, Exterior, 16 MiB bomb               *)
  (* ================================================================ *)

  fun testFpAlgSingularCrossChecks () =
    let
      (* 1a. Weyl algebra A_1: <x, y | y*x - x*y - 1> *)
      val faWeyl = FpAlg.freeAlgebra (qCtx, Vector.fromList ["x", "y"], FpAlg.DegRevLex)
      val xW = FpAlg.var (faWeyl, 0)
      val yW = FpAlg.var (faWeyl, 1)
      val oneW = FpAlg.one faWeyl
      val relWeyl = FpAlg.sub (faWeyl, FpAlg.commutator (faWeyl, yW, xW), oneW)
      val gbWeyl =
        case FpAlg.groebnerBasis strictBdg (faWeyl, [relWeyl]) of
          MathError.Decided res => res
        | MathError.Undetermined {reason, ...} => Expect.fail ("weyl GB undetermined: " ^ reason)
      val algWeyl = FpAlg.fpAlgebraFromBasis (faWeyl, #basis gbWeyl)
      val hsWeyl = FpAlg.hilbertSeries strictBdg (algWeyl, 5)
      (* Singular oracle: G1 = {y*x - x*y - 1}, Hilbert = 1/(1-t)^2 -> [1,2,3,4,5,6] *)
      val () = Expect.eq Int.toString ("weyl-gb-size", 1, fn () => List.length (#basis gbWeyl))
      val () = Expect.that ("weyl-is-gb", FpAlg.isGroebnerBasis (faWeyl, #basis gbWeyl))
      val () = Expect.that ("weyl-infinite-dim", not (FpAlg.isFiniteDimensional algWeyl))
      val () = Expect.that ("weyl-monomial-basis-none", not (Option.isSome (FpAlg.monomialBasis strictBdg algWeyl)))
      val () = Expect.that ("weyl-hilbert-dims", intVecToList (#dims hsWeyl) = [1, 2, 3, 4, 5, 6])
      val () =
        case #rationalOpt hsWeyl of
          SOME (p, q) =>
            Expect.that ("weyl-hilbert-rational",
              p = IntPoly.one andalso q = IntPoly.fromCoeffs (Vector.fromList [z 1, z ~2, z 1]))
        | NONE => Expect.fail "weyl-hilbert-rational missing"
      (* Check y * x^2 = x^2 * y + 2*x in Weyl algebra *)
      val yx2 = FpAlg.fpReduce (algWeyl, FpAlg.mul (faWeyl, yW, FpAlg.pow (faWeyl, xW, 2)))
      val x2y2x = FpAlg.add (faWeyl, FpAlg.mul (faWeyl, FpAlg.pow (faWeyl, xW, 2), yW),
                             FpAlg.scale (faWeyl, qInt 2, xW))
      val () = Expect.that ("weyl-yx2-nf", FpAlg.fpEqual (algWeyl, yx2, x2y2x))

      (* 1b. U(sl_2): <e, f, h | f*e - e*f + h, h*e - e*h - 2*e, h*f - f*h + 2*f> *)
      val faSl2 = FpAlg.freeAlgebra (qCtx, Vector.fromList ["e", "f", "h"], FpAlg.DegRevLex)
      val eS = FpAlg.var (faSl2, 0)
      val fS = FpAlg.var (faSl2, 1)
      val hS = FpAlg.var (faSl2, 2)
      val r1 = FpAlg.add (faSl2, FpAlg.commutator (faSl2, fS, eS), hS)
      val r2 = FpAlg.sub (faSl2, FpAlg.commutator (faSl2, hS, eS), FpAlg.scale (faSl2, qInt 2, eS))
      val r3 = FpAlg.add (faSl2, FpAlg.commutator (faSl2, hS, fS), FpAlg.scale (faSl2, qInt 2, fS))
      val algSl2 =
        case FpAlg.fpAlgebra strictBdg (faSl2, [r1, r2, r3]) of
          MathError.Decided a => a
        | MathError.Undetermined {reason, ...} => Expect.fail ("sl2 undetermined: " ^ reason)
      val hsSl2 = FpAlg.hilbertSeries strictBdg (algSl2, 5)
      (* Singular oracle: size 3, lpHilbert = [1, 3, 6, 10, 15, 21] = 1/(1-t)^3 *)
      val () = Expect.eq Int.toString ("sl2-gb-size", 3, fn () => List.length (FpAlg.fpBasis algSl2))
      val () = Expect.that ("sl2-is-gb", FpAlg.isGroebnerBasis (faSl2, FpAlg.fpBasis algSl2))
      val () = Expect.that ("sl2-hilbert-dims", intVecToList (#dims hsSl2) = [1, 3, 6, 10, 15, 21])
      val () =
        case #rationalOpt hsSl2 of
          SOME (p, q) =>
            Expect.that ("sl2-hilbert-rational",
              p = IntPoly.one andalso q = IntPoly.fromCoeffs (Vector.fromList [z 1, z ~3, z 3, z ~1]))
        | NONE => Expect.fail "sl2-hilbert-rational missing"

      (* 1c. Quantum plane <x, y | y*x - 2*x*y> *)
      val faQp = FpAlg.freeAlgebra (qCtx, Vector.fromList ["x", "y"], FpAlg.DegLex)
      val xQ = FpAlg.var (faQp, 0)
      val yQ = FpAlg.var (faQp, 1)
      val relQp = FpAlg.sub (faQp, FpAlg.mul (faQp, yQ, xQ), FpAlg.scale (faQp, qInt 2, FpAlg.mul (faQp, xQ, yQ)))
      val algQp =
        case FpAlg.fpAlgebra strictBdg (faQp, [relQp]) of
          MathError.Decided a => a
        | MathError.Undetermined {reason, ...} => Expect.fail ("qplane undetermined: " ^ reason)
      val hsQp = FpAlg.hilbertSeries strictBdg (algQp, 5)
      val () = Expect.eq Int.toString ("qplane-gb-size", 1, fn () => List.length (FpAlg.fpBasis algQp))
      val () = Expect.that ("qplane-hilbert", intVecToList (#dims hsQp) = [1, 2, 3, 4, 5, 6])
      val () = Expect.that ("qplane-y2x2",
        FpAlg.fpEqual (algQp,
          FpAlg.fpMul (algQp, FpAlg.pow (faQp, yQ, 2), FpAlg.pow (faQp, xQ, 2)),
          FpAlg.scale (faQp, qInt 16, FpAlg.mul (faQp, FpAlg.pow (faQp, xQ, 2), FpAlg.pow (faQp, yQ, 2)))))

      (* 1d. Exterior algebra Lambda(Q^3) via FP quotient -> Singular oracle: GB size 6, dims [1,3,3,1] *)
      val faExt = FpAlg.freeAlgebra (qCtx, Vector.fromList ["x", "y", "z"], FpAlg.DegRevLex)
      val xE = FpAlg.var (faExt, 0)
      val yE = FpAlg.var (faExt, 1)
      val zE = FpAlg.var (faExt, 2)
      val relsExt = [
        FpAlg.mul (faExt, xE, xE), FpAlg.mul (faExt, yE, yE), FpAlg.mul (faExt, zE, zE),
        FpAlg.add (faExt, FpAlg.mul (faExt, yE, xE), FpAlg.mul (faExt, xE, yE)),
        FpAlg.add (faExt, FpAlg.mul (faExt, zE, xE), FpAlg.mul (faExt, xE, zE)),
        FpAlg.add (faExt, FpAlg.mul (faExt, zE, yE), FpAlg.mul (faExt, yE, zE))
      ]
      val algExt =
        case FpAlg.fpAlgebra strictBdg (faExt, relsExt) of
          MathError.Decided a => a
        | MathError.Undetermined {reason, ...} => Expect.fail ("ext3 undetermined: " ^ reason)
      val hsExt = FpAlg.hilbertSeries strictBdg (algExt, 4)
      val () = Expect.eq Int.toString ("ext3-gb-size", 6, fn () => List.length (FpAlg.fpBasis algExt))
      val () = Expect.that ("ext3-finite-dim", FpAlg.isFiniteDimensional algExt)
      val () = Expect.that ("ext3-hilbert", intVecToList (#dims hsExt) = [1, 3, 3, 1, 0])
      val () =
        case #rationalOpt hsExt of
          SOME (p, q) =>
            Expect.that ("ext3-hilbert-rational",
              p = IntPoly.fromCoeffs (Vector.fromList [z 1, z 3, z 3, z 1]) andalso q = IntPoly.one)
        | NONE => Expect.fail "ext3-hilbert-rational missing"

      (* 1e. Singular FINQUO: K<x,y>/<x^2 - y^2, y*x - x*y, x^3> under DegRevLex -> GB size 4, dim 6, [1,2,2,1,0,0] *)
      val faFq = FpAlg.freeAlgebra (qCtx, Vector.fromList ["x", "y"], FpAlg.DegRevLex)
      val xF = FpAlg.var (faFq, 0)
      val yF = FpAlg.var (faFq, 1)
      val relsFq = [
        FpAlg.sub (faFq, FpAlg.pow (faFq, xF, 2), FpAlg.pow (faFq, yF, 2)),
        FpAlg.commutator (faFq, yF, xF),
        FpAlg.pow (faFq, xF, 3)
      ]
      val algFq =
        case FpAlg.fpAlgebra strictBdg (faFq, relsFq) of
          MathError.Decided a => a
        | MathError.Undetermined {reason, ...} => Expect.fail ("finquo undetermined: " ^ reason)
      val hsFq = FpAlg.hilbertSeries strictBdg (algFq, 5)
      val () = Expect.eq Int.toString ("finquo-gb-size-singular", 4, fn () => List.length (FpAlg.fpBasis algFq))
      val () = Expect.that ("finquo-is-gb", FpAlg.isGroebnerBasis (faFq, FpAlg.fpBasis algFq))
      val () = Expect.that ("finquo-hilbert-singular", intVecToList (#dims hsFq) = [1, 2, 2, 1, 0, 0])
      val fq = Option.valOf (FpAlg.toFiniteQuotient strictBdg algFq)
      val () = Expect.eq Int.toString ("finquo-dim-singular", 6, fn () => #dim fq)
      val () = Expect.that ("finquo-coords-roundtrip",
        FpAlg.fpEqual (algFq, #fromCoords fq (#toCoords fq (FpAlg.add (faFq, xF, FpAlg.pow (faFq, yF, 3)))),
                       FpAlg.add (faFq, xF, FpAlg.pow (faFq, yF, 3))))
      (* Check evalMatrix on 2x2 matrices *)
      val mX = ratMat [[1, 1], [0, 1]]
      val mY = ratMat [[0, 1], [~1, 0]]
      val evalComm = FpAlg.evalMatrix (faFq, Vector.fromList [mX, mY], FpAlg.commutator (faFq, xF, yF))
      val expComm = MatCtx.subMat qRing (MatCtx.mul qRing (mX, mY), MatCtx.mul qRing (mY, mX))
      val () = Expect.that ("evalMatrix-comm", matEq qCtx (evalComm, expComm))

      (* 1f. <x*y*x - y>: Singular oracle GB size 2, Hilbert [1,2,4,6,8,10,12]; tight deg=4 -> Undetermined *)
      val faB1 = FpAlg.freeAlgebra (qCtx, Vector.fromList ["x", "y"], FpAlg.DegRevLex)
      val xB = FpAlg.var (faB1, 0)
      val yB = FpAlg.var (faB1, 1)
      val relXyxY = FpAlg.sub (faB1, FpAlg.mul (faB1, FpAlg.mul (faB1, xB, yB), xB), yB)
      val algXyxY =
        case FpAlg.fpAlgebra strictBdg (faB1, [relXyxY]) of
          MathError.Decided a => a
        | MathError.Undetermined {reason, ...} => Expect.fail ("xyx-y undetermined: " ^ reason)
      val hsXyxY = FpAlg.hilbertSeries strictBdg (algXyxY, 6)
      val () = Expect.eq Int.toString ("xyx-y-gb-size-singular", 2, fn () => List.length (FpAlg.fpBasis algXyxY))
      val () = Expect.that ("xyx-y-hilbert-singular", intVecToList (#dims hsXyxY) = [1, 2, 4, 6, 8, 10, 12])
      val tightBdg : FpAlg.budget = {
        math = MathBudget.strict16MiB, maxAlgDim = 32, maxGbDegree = 4,
        maxGbPolys = 32, maxGbOverlaps = 128, maxResolutionDeg = 4,
        maxCliffordDim = 8, maxGroupOrder = 16
      }
      val () =
        case FpAlg.groebnerBasis tightBdg (faB1, [relXyxY]) of
          MathError.Undetermined _ => Expect.that ("xyx-y-tight-budget-undetermined", true)
        | MathError.Decided _ => Expect.fail "xyx-y should be Undetermined at maxGbDegree=4"

      (* 1g. Genuine infinite NC GB bomb <x*y*x - x*y> -> clean Undetermined inside 16 MiB!
         Truncated to degree 6 matches Singular's exact 3-element basis {xyx-xy, xy^2x-xy^2, xy^3x-xy^3} *)
      val relInf = FpAlg.sub (faB1, FpAlg.mul (faB1, FpAlg.mul (faB1, xB, yB), xB), FpAlg.mul (faB1, xB, yB))
      val () =
        case FpAlg.groebnerBasis strictBdg (faB1, [relInf]) of
          MathError.Undetermined {partial, ...} =>
            Expect.that ("inf-bomb-undetermined-nonempty", List.length (#partialBasis partial) >= 2)
        | MathError.Decided _ => Expect.fail "infinite GB <xyx - xy> must not claim Decided"
      val trunc6 = FpAlg.groebnerBasisToDegree strictBdg (faB1, [relInf], 6)
      val () = Expect.eq Int.toString ("inf-bomb-deg6-singular", 3, fn () => List.length (#basis trunc6))
    in
      ()
    end

  fun testFpAlgPbwAndExterior () =
    let
      (* 2a. Weyl algebra A_2(Q) via pbwAlgebra/weylAlgebra *)
      val w2 = FpAlg.weylAlgebra (qCtx, 2)
      val fa = FpAlg.pbwFreeAlg w2
      val x1 = FpAlg.var (fa, 0)
      val x2 = FpAlg.var (fa, 1)
      val d1 = FpAlg.var (fa, 2)
      val d2 = FpAlg.var (fa, 3)
      val prod1 = FpAlg.pbwMul (w2, d1, FpAlg.pow (fa, x1, 2))
      val exp1 = FpAlg.add (fa, FpAlg.mul (fa, FpAlg.pow (fa, x1, 2), d1), FpAlg.scale (fa, qInt 2, x1))
      val () = Expect.that ("weyl2-d1*x1^2", FpAlg.isZero (FpAlg.sub (fa, prod1, exp1)))
      val comm12 = FpAlg.pbwNormalize (w2, FpAlg.commutator (fa, d1, x2))
      val () = Expect.that ("weyl2-[d1,x2]=0", FpAlg.isZero comm12)

      (* 2b. Weyl A_1 left Groebner basis: <x, d>_L = <1>, <x^2, x*d>_L = <1> *)
      val w1 = FpAlg.weylAlgebra (qCtx, 1)
      val fa1 = FpAlg.pbwFreeAlg w1
      val x = FpAlg.var (fa1, 0)
      val d = FpAlg.var (fa1, 1)
      val () =
        case FpAlg.pbwLeftGroebnerBasis strictBdg (w1, [x, d]) of
          MathError.Decided res =>
            Expect.that ("weyl1-leftgb-<x,d>=<1>",
              List.length (#basis res) = 1 andalso FpAlg.degree (List.hd (#basis res)) = 0)
        | MathError.Undetermined {reason, ...} => Expect.fail ("weyl1 leftgb1: " ^ reason)
      val () =
        case FpAlg.pbwLeftGroebnerBasis strictBdg (w1, [FpAlg.pow (fa1, x, 2), FpAlg.mul (fa1, x, d)]) of
          MathError.Decided res =>
            Expect.that ("weyl1-leftgb-<x^2,xd>=<1>",
              List.length (#basis res) = 1 andalso FpAlg.degree (List.hd (#basis res)) = 0)
        | MathError.Undetermined {reason, ...} => Expect.fail ("weyl1 leftgb2: " ^ reason)

      (* 2c. PBW Jacobi failure check (corrupted sl_2 relations must raise Domain) *)
      val faSl = FpAlg.freeAlgebra (qCtx, Vector.fromList ["e", "f", "h"], FpAlg.DegLex)
      val eV = FpAlg.var (faSl, 0)
      val fV = FpAlg.var (faSl, 1)
      val hV = FpAlg.var (faSl, 2)
      val qOnes = ratMat [[1, 1, 1], [1, 1, 1], [1, 1, 1]]
      val zP = FpAlg.zero faSl
      val goodTails = Vector.fromList [
        Vector.fromList [zP, zP, zP],
        Vector.fromList [FpAlg.neg (faSl, hV), zP, zP],
        Vector.fromList [FpAlg.scale (faSl, qInt 2, eV), FpAlg.scale (faSl, qInt ~2, fV), zP]
      ]
      val slPbw = FpAlg.pbwAlgebra (qCtx, {vars = Vector.fromList ["e", "f", "h"], order = FpAlg.DegLex,
                                           qScalars = qOnes, tails = goodTails})
      val () = Expect.that ("pbw-sl2-valid", FpAlg.freeNumVars (FpAlg.pbwFreeAlg slPbw) = 3)
      val badTails = Vector.fromList [
        Vector.fromList [zP, zP, zP],
        Vector.fromList [FpAlg.neg (faSl, hV), zP, zP],
        Vector.fromList [FpAlg.scale (faSl, qInt 2, eV), FpAlg.scale (faSl, qInt 3, fV), zP]
      ]
      val () = expectMathError ("pbw-bad-jacobi-raises-domain", MathError.Domain, fn () =>
        FpAlg.pbwAlgebra (qCtx, {vars = Vector.fromList ["e", "f", "h"], order = FpAlg.DegLex,
                                 qScalars = qOnes, tails = badTails}))

      (* 2d. Exterior algebra Lambda(Q^3) & Lambda(F_2^3) + dimension bomb *)
      val ea3 = FpAlg.exteriorAlgebra strictBdg (qCtx, 3)
      val () = Expect.eq Int.toString ("ext-rank", 3, fn () => FpAlg.exteriorRank ea3)
      val () = Expect.eq Int.toString ("ext-dim", 8, fn () => FpAlg.exteriorDim ea3)
      val b1 = ratVec [0, 1, 0, 0, 0, 0, 0, 0] (* e_0 *)
      val b2 = ratVec [0, 0, 1, 0, 0, 0, 0, 0] (* e_1 *)
      val b12 = FpAlg.exteriorWedge (ea3, b1, b2)
      val b21 = FpAlg.exteriorWedge (ea3, b2, b1)
      val b11 = FpAlg.exteriorWedge (ea3, b1, b1)
      val () = Expect.that ("ext-e0^e1=e01", vecEq qCtx (b12, ratVec [0, 0, 0, 1, 0, 0, 0, 0]))
      val () = Expect.that ("ext-anticomm", vecEq qCtx (b21, ratVec [0, 0, 0, ~1, 0, 0, 0, 0]))
      val () = Expect.that ("ext-sq-zero", vecEq qCtx (b11, ratVec [0, 0, 0, 0, 0, 0, 0, 0]))
      val gp2 = FpAlg.exteriorGradePart (ea3, ratVec [1, 2, 3, 4, 5, 6, 7, 8], 2)
      val () = Expect.that ("ext-grade2", vecEq qCtx (gp2, ratVec [0, 0, 0, 4, 0, 6, 7, 0]))
      val extTabs = FpAlg.exteriorToMulTables ea3
      val () = Expect.eq Int.toString ("ext-mulTables-len", 8, fn () => Vector.length extTabs)
      (* Char-2 exterior algebra still has e_i /\ e_i = 0 *)
      val ea3F2 = FpAlg.exteriorAlgebra strictBdg (f2Ctx, 3)
      val f2e0 = f2Vec [0, 1, 0, 0, 0, 0, 0, 0]
      val () = Expect.that ("ext-char2-sq-zero",
        vecEq f2Ctx (FpAlg.exteriorWedge (ea3F2, f2e0, f2e0), f2Vec [0, 0, 0, 0, 0, 0, 0, 0]))
      val () = expectMathError ("ext-dim-bomb-budget", MathError.Budget, fn () =>
        FpAlg.exteriorAlgebra strictBdg (qCtx, 20))
    in
      ()
    end

  (* ================================================================ *)
  (* 2. BasicAlg (H94): F_2[C_2], F_2[C_2 x C_2], Kronecker, A_3,     *)
  (*    K[x]/(x^3) with non-trivial A_infinity m_3 <> 0 & Stasheff    *)
  (* ================================================================ *)

  fun makeCyclicGroupCtx (order : int) : int RC.group_ctx =
    let
      fun norm a = ((a mod order) + order) mod order
    in
      {
        name = "C" ^ Int.toString order,
        isAbelian = true,
        identity = 0,
        isIdentity = fn x => norm x = 0,
        equal = fn (a, b) => norm a = norm b,
        compare = fn (a, b) => Int.compare (norm a, norm b),
        toString = Int.toString,
        mul = fn (a, b) => norm (a + b),
        inv = fn a => norm (~a),
        pow = fn (a, e) => norm (IntInf.toInt (IntInf.mod (IntInf.* (IntInf.fromInt a, e), IntInf.fromInt order))),
        orderOpt = SOME (IntInf.fromInt order),
        randomOpt = NONE
      }
    end

  fun makeKlein4GroupCtx () : (int * int) RC.group_ctx =
    {
      name = "C2xC2",
      isAbelian = true,
      identity = (0, 0),
      isIdentity = fn (a, b) => a = 0 andalso b = 0,
      equal = fn ((a1, b1), (a2, b2)) => a1 = a2 andalso b1 = b2,
      compare = fn ((a1, b1), (a2, b2)) =>
        (case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | c => c),
      toString = fn (a, b) => "(" ^ Int.toString a ^ "," ^ Int.toString b ^ ")",
      mul = fn ((a1, b1), (a2, b2)) => ((a1 + a2) mod 2, (b1 + b2) mod 2),
      inv = fn x => x,
      pow = fn ((a, b), e) =>
        if IntInf.mod (e, z 2) = z 0 then (0, 0) else (a, b),
      orderOpt = SOME (z 4),
      randomOpt = NONE
    }

  fun testBasicAlgPGroupsAndQuivers () =
    let
      (* 2a. F_2[C_2] via fromPGroupAlgebra *)
      val c2Grp = makeCyclicGroupCtx 2
      val algC2 = BasicAlg.fromPGroupAlgebra strictBdg (f2FF, c2Grp, [1])
      val () = Expect.eq Int.toString ("f2c2-dim", 2, fn () => BasicAlg.dim algC2)
      val () = Expect.eq Int.toString ("f2c2-numProj", 1, fn () => BasicAlg.numProjectives algC2)
      val () = Expect.eq Int.toString ("f2c2-loewy", 2, fn () => BasicAlg.loewyLength algC2)
      val () = Expect.that ("f2c2-cartan", IntMat.sub (BasicAlg.cartanMatrix algC2, 0, 0) = z 2)
      val s0C2 = BasicAlg.simpleModule (algC2, 0)
      val p0C2 = BasicAlg.projectiveModule (algC2, 0)
      val i0C2 = BasicAlg.injectiveModule (algC2, 0)
      val () = Expect.eq Int.toString ("f2c2-inj-dim", 2, fn () => #dim i0C2)
      val radP0 = BasicAlg.radicalOfModule (algC2, p0C2)
      val socP0 = BasicAlg.socleOfModule (algC2, p0C2)
      val topP0 = BasicAlg.topOfModule (algC2, p0C2)
      val () = Expect.eq Int.toString ("f2c2-radP0-dim", 1, fn () => #dim (#sub radP0))
      val () = Expect.eq Int.toString ("f2c2-socP0-dim", 1, fn () => #dim (#sub socP0))
      val () = Expect.eq Int.toString ("f2c2-topP0-dim", 1, fn () => #dim (#quot topP0))

      val resC2 = BasicAlg.projectiveResolution strictBdg (algC2, s0C2, 4)
      val () = Expect.that ("f2c2-res-ranks", intVecToList (#ranks resC2) = [2, 2, 2, 2, 2])
      val () = Expect.that ("f2c2-res-minimal", #isMinimal resC2)
      val ccC2 = BasicAlg.resolutionToChainComplex (algC2, resC2)
      (* Exactness at degrees 1, 2, 3 *)
      val () = Expect.that ("f2c2-res-exact-mid",
        ChainComplex.bettiNumberField (ccC2, 1) = 0 andalso
        ChainComplex.bettiNumberField (ccC2, 2) = 0 andalso
        ChainComplex.bettiNumberField (ccC2, 3) = 0)
      val () = Expect.that ("f2c2-ext-all-1",
        List.all (fn k => #dim (BasicAlg.ext strictBdg (algC2, s0C2, s0C2, k)) = 1) [0, 1, 2, 3, 4])
      val () = Expect.that ("f2c2-tor-all-1",
        List.all (fn k => #dim (BasicAlg.tor strictBdg (algC2, s0C2, s0C2, k)) = 1) [0, 1, 2, 3])
      val cohC2 = BasicAlg.cohomologyRing strictBdg (algC2, s0C2, 4)
      val () = Expect.that ("f2c2-poincare", intVecToList (#poincareSeries cohC2) = [1, 1, 1, 1, 1])
      val () = Expect.eq Int.toString ("f2c2-num-gens", 1, fn () => List.length (#generators cohC2))
      val t1 = Vector.fromList [true]
      val t2 = #cupProduct cohC2 ((1, t1), (1, t1))
      val t3 = #cupProduct cohC2 ((2, t2), (1, t1))
      val () = Expect.that ("f2c2-cup-t2-nonzero", vecEq f2Ctx (t2, Vector.fromList [true]))
      val () = Expect.that ("f2c2-cup-t3-nonzero", vecEq f2Ctx (t3, Vector.fromList [true]))

      (* 2b. F_2[C_2 x C_2] via fromPGroupAlgebra -> cohomology ring F_2[x, y], Poincare [1, 2, 3, 4] *)
      val k4Grp = makeKlein4GroupCtx ()
      val algK4 = BasicAlg.fromPGroupAlgebra strictBdg (f2FF, k4Grp, [(1, 0), (0, 1)])
      val () = Expect.eq Int.toString ("f2k4-dim", 4, fn () => BasicAlg.dim algK4)
      val () = Expect.eq Int.toString ("f2k4-loewy", 3, fn () => BasicAlg.loewyLength algK4)
      val s0K4 = BasicAlg.simpleModule (algK4, 0)
      val cohK4 = BasicAlg.cohomologyRing strictBdg (algK4, s0K4, 3)
      val () = Expect.that ("f2k4-poincare", intVecToList (#poincareSeries cohK4) = [1, 2, 3, 4])
      val () = Expect.eq Int.toString ("f2k4-num-gens", 2, fn () => List.length (#generators cohK4))

      (* 2c. Kronecker quiver (0 ==> 1): dim 4, global dim 1 *)
      val qKron : BasicAlg.quiver = {
        numVertices = 2,
        arrows = Vector.fromList [
          {id = 0, source = 0, target = 1, name = "a"},
          {id = 1, source = 0, target = 1, name = "b"}
        ]
      }
      val algKron = BasicAlg.fromQuiverRelations strictBdg (qCtx, qKron, [])
      val () = Expect.eq Int.toString ("kron-dim", 4, fn () => BasicAlg.dim algKron)
      val () = Expect.that ("kron-pdims", intVecToList (BasicAlg.projectiveDims algKron) = [3, 1])
      val () = Expect.eq Int.toString ("kron-loewy", 2, fn () => BasicAlg.loewyLength algKron)
      val cKron = BasicAlg.cartanMatrix algKron
      val () = Expect.that ("kron-cartan",
        IntMat.sub (cKron, 0, 0) = z 1 andalso IntMat.sub (cKron, 0, 1) = z 2 andalso
        IntMat.sub (cKron, 1, 0) = z 0 andalso IntMat.sub (cKron, 1, 1) = z 1)
      val kronOp = BasicAlg.opposite algKron
      val cKronOp = BasicAlg.cartanMatrix kronOp
      val () = Expect.that ("kron-op-cartan-transpose", cKronOp = IntMat.transpose cKron)
      val s0K = BasicAlg.simpleModule (algKron, 0)
      val s1K = BasicAlg.simpleModule (algKron, 1)
      val i1K = BasicAlg.injectiveModule (algKron, 1)
      val () = Expect.eq Int.toString ("kron-I1-dim", 3, fn () => #dim i1K)
      val () = Expect.eq Int.toString ("kron-soc-I1", 1, fn () => #dim (#sub (BasicAlg.socleOfModule (algKron, i1K))))
      val resS0K = BasicAlg.projectiveResolution strictBdg (algKron, s0K, 3)
      val () = Expect.that ("kron-res-S0-ranks", intVecToList (#ranks resS0K) = [3, 2, 0, 0])
      val () = Expect.eq Int.toString ("kron-ext1-S0-S1", 2,
        fn () => #dim (BasicAlg.ext strictBdg (algKron, s0K, s1K, 1)))
      val () = Expect.eq Int.toString ("kron-ext2-S0-S1", 0,
        fn () => #dim (BasicAlg.ext strictBdg (algKron, s0K, s1K, 2)))
      val s1OpK = BasicAlg.simpleModule (kronOp, 1)
      val () = Expect.eq Int.toString ("kron-tor1-S0-S1op", 2,
        fn () => #dim (BasicAlg.tor strictBdg (algKron, s0K, s1OpK, 1)))
      (* Round-trip through fromProjectiveActions *)
      val p0K = BasicAlg.projectiveModule (algKron, 0)
      val p1K = BasicAlg.projectiveModule (algKron, 1)
      fun packActs (m : R.t BasicAlg.mod_rep) =
        Vector.concat [#idempotentMats m, #arrowMats m]
      val algKron2 = BasicAlg.fromProjectiveActions (qCtx, 2, Vector.fromList [packActs p0K, packActs p1K])
      val () = Expect.eq Int.toString ("kron-fromProjActs-dim", 4, fn () => BasicAlg.dim algKron2)
      val () = Expect.that ("kron-fromProjActs-cartan", BasicAlg.cartanMatrix algKron2 = cKron)

      (* 2d. Nakayama A_3 with relation a*b = 0: global dim 2, Ext^2(S_0, S_2) = Q *)
      val qA3 : BasicAlg.quiver = {
        numVertices = 3,
        arrows = Vector.fromList [
          {id = 0, source = 0, target = 1, name = "a"},
          {id = 1, source = 1, target = 2, name = "b"}
        ]
      }
      val relAb = [({startVertex = 0, endVertex = 2, arrows = [0, 1]}, qInt 1)]
      val algA3 = BasicAlg.fromQuiverRelations strictBdg (qCtx, qA3, [relAb])
      val () = Expect.eq Int.toString ("a3-dim", 5, fn () => BasicAlg.dim algA3)
      val () = Expect.eq Int.toString ("a3-loewy", 2, fn () => BasicAlg.loewyLength algA3)
      val () = Expect.eq Int.toString ("a3-ext2-S0-S2", 1, fn () =>
        #dim (BasicAlg.ext strictBdg (algA3, BasicAlg.simpleModule (algA3, 0),
                                      BasicAlg.simpleModule (algA3, 2), 2)))

      (* 2e. Error & budget checks *)
      val qLoop : BasicAlg.quiver = {
        numVertices = 1,
        arrows = Vector.fromList [{id = 0, source = 0, target = 0, name = "x"}]
      }
      val () = expectMathError ("basic-inf-quiver-domain", MathError.Domain, fn () =>
        BasicAlg.fromQuiverRelations strictBdg (qCtx, qLoop, []))
      val () = expectMathError ("basic-nonadmissible-domain", MathError.Domain, fn () =>
        BasicAlg.fromQuiverRelations strictBdg (qCtx, qLoop, [[({startVertex = 0, endVertex = 0, arrows = [0]}, qInt 1)]]))
      val () = expectMathError ("basic-non-pgroup-domain", MathError.Domain, fn () =>
        BasicAlg.fromPGroupAlgebra strictBdg (f2FF, makeCyclicGroupCtx 3, [1]))
      val () = expectMathError ("basic-res-deg-budget", MathError.Budget, fn () =>
        BasicAlg.projectiveResolution strictBdg (algC2, s0C2, 20))
    in
      ()
    end

  fun testBasicAlgAInfinityK3 () =
    let
      (* K[x]/(x^3) over Q: classic non-formal Ext^*(K, K) with m_2(a, a) = 0 and m_3(a, a, a) <> 0! *)
      val qLoop : BasicAlg.quiver = {
        numVertices = 1,
        arrows = Vector.fromList [{id = 0, source = 0, target = 0, name = "x"}]
      }
      val relX3 = [({startVertex = 0, endVertex = 0, arrows = [0, 0, 0]}, qInt 1)]
      val alg = BasicAlg.fromQuiverRelations strictBdg (qCtx, qLoop, [relX3])
      val () = Expect.eq Int.toString ("kx3-dim", 3, fn () => BasicAlg.dim alg)
      val () = Expect.eq Int.toString ("kx3-loewy", 3, fn () => BasicAlg.loewyLength alg)
      val s0 = BasicAlg.simpleModule (alg, 0)
      val coh = BasicAlg.cohomologyRing strictBdg (alg, s0, 4)
      val () = Expect.that ("kx3-poincare", intVecToList (#poincareSeries coh) = [1, 1, 1, 1, 1])
      val () = Expect.eq Int.toString ("kx3-num-gens", 2, fn () => List.length (#generators coh))

      val maps = BasicAlg.aInfinityMaps strictBdg (alg, s0, 4, 4)
      val () = Expect.eq Int.toString ("kx3-ainf-count", 3, fn () => List.length maps)
      val m2 = List.nth (maps, 0)
      val m3 = List.nth (maps, 1)
      val alpha = (1, ratVec [1])
      val beta = (2, ratVec [1])
      val gamma = (3, ratVec [1])
      (* m_2(alpha, alpha) = 0 in Ext^2 *)
      val m2aa = #eval m2 [alpha, alpha]
      val () = Expect.that ("kx3-m2-aa-zero", vecEq qCtx (m2aa, ratVec [0]))
      (* m_2(alpha, beta) <> 0 in Ext^3 *)
      val m2ab = #eval m2 [alpha, beta]
      val () = Expect.that ("kx3-m2-ab-nonzero", not (vecEq qCtx (m2ab, ratVec [0])))
      (* m_3(alpha, alpha, alpha) <> 0 in Ext^2 (non-trivial Massey triple product!) *)
      val m3aaa = #eval m3 [alpha, alpha, alpha]
      val () = Expect.that ("kx3-m3-aaa-nonzero", not (vecEq qCtx (m3aaa, ratVec [0])))
      (* Verify exact Keller Stasheff identities for arities 3 and 4! *)
      val () = Expect.that ("kx3-stasheff-3-aaa", BasicAlg.verifyStasheff (qCtx, maps, [alpha, alpha, alpha]))
      val () = Expect.that ("kx3-stasheff-3-aab", BasicAlg.verifyStasheff (qCtx, maps, [alpha, alpha, beta]))
      val () = Expect.that ("kx3-stasheff-4-aaaa", BasicAlg.verifyStasheff (qCtx, maps, [alpha, alpha, alpha, alpha]))
      val () = Expect.that ("kx3-stasheff-4-aaab", BasicAlg.verifyStasheff (qCtx, maps, [alpha, alpha, alpha, beta]))
      val () = Expect.that ("kx3-stasheff-4-abaa", BasicAlg.verifyStasheff (qCtx, maps, [alpha, beta, alpha, alpha]))
      val () = Expect.that ("kx3-stasheff-4-baaa", BasicAlg.verifyStasheff (qCtx, maps, [beta, alpha, alpha, alpha]))
      val () = Expect.that ("kx3-stasheff-4-aag", BasicAlg.verifyStasheff (qCtx, maps, [alpha, alpha, gamma]))
    in
      ()
    end

  (* ================================================================ *)
  (* 3. InvAlg (H96): *-algebras, adjoints, Taft decomp,              *)
  (*    Brooksbank-Wilson 4 types, isometry & pseudo-isometry groups  *)
  (* ================================================================ *)

  fun testInvAlgAndTaft () =
    let
      val rng0 = Random.fromSeed 0w20261229

      (* 3a. Adjoint algebra of orthogonal I_3 and symplectic J_4 over Q and F_5 *)
      val id3Q = ratMat [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
      val j4Q = ratMat [[0, 1, 0, 0], [~1, 0, 0, 0], [0, 0, 0, 1], [0, 0, ~1, 0]]
      val adjO3Q = InvAlg.adjointAlgebra strictBdg (qCtx, [id3Q])
      val adjSp4Q = InvAlg.adjointAlgebra strictBdg (qCtx, [j4Q])
      val () = Expect.eq Int.toString ("adj-O3-Q-dim", 9, fn () => InvAlg.dim adjO3Q)
      val () = Expect.eq Int.toString ("adj-O3-Q-sym", 6, fn () => VecSpace.dimension (InvAlg.symmetricSpace adjO3Q))
      val () = Expect.eq Int.toString ("adj-O3-Q-skew", 3, fn () => VecSpace.dimension (InvAlg.skewSymmetricSpace adjO3Q))
      val () = Expect.that ("adj-O3-Q-verify", InvAlg.verifyInvolution adjO3Q)
      val () = Expect.eq Int.toString ("adj-Sp4-Q-dim", 16, fn () => InvAlg.dim adjSp4Q)
      val () = Expect.eq Int.toString ("adj-Sp4-Q-sym", 6, fn () => VecSpace.dimension (InvAlg.symmetricSpace adjSp4Q))
      val () = Expect.eq Int.toString ("adj-Sp4-Q-skew", 10, fn () => VecSpace.dimension (InvAlg.skewSymmetricSpace adjSp4Q))
      val () = Expect.that ("adj-Sp4-Q-verify", InvAlg.verifyInvolution adjSp4Q)
      val () = Expect.that ("adj-Sp4-Q-simple", InvAlg.isSimpleStar strictBdg adjSp4Q)

      (* Multi-form adjoint algebra Adj(I_3, diag(1, 2, 3)) = diagonal 3x3 matrices (dim 3) *)
      val diag123 = ratMat [[1, 0, 0], [0, 2, 0], [0, 0, 3]]
      val adjMulti = InvAlg.adjointAlgebra strictBdg (qCtx, [id3Q, diag123])
      val () = Expect.eq Int.toString ("adj-multi-dim", 3, fn () => InvAlg.dim adjMulti)
      val () = Expect.that ("adj-multi-not-simple", not (InvAlg.isSimpleStar strictBdg adjMulti))

      (* 3b. Classify all 4 Brooksbank-Wilson simple *-types over F_5 + char-2 F_2 *)
      val id3F5 = f5Mat [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
      val j4F5 = f5Mat [[0, 1, 0, 0], [4, 0, 0, 0], [0, 0, 0, 1], [0, 0, 4, 0]]
      val adjO3F5 = InvAlg.adjointAlgebra strictBdg (f5Ctx, [id3F5])
      val adjSp4F5 = InvAlg.adjointAlgebra strictBdg (f5Ctx, [j4F5])
      val (tO3, rng1) = InvAlg.classifySimpleStar strictBdg f5FF (rng0, adjO3F5)
      val (tSp4, rng2) = InvAlg.classifySimpleStar strictBdg f5FF (rng1, adjSp4F5)
      val () = Expect.that ("bw-type-orthogonal-F5", tO3 = InvAlg.OrthogonalStar)
      val () = Expect.that ("bw-type-symplectic-F5", tSp4 = InvAlg.SymplecticStar)

      (* ExchangeStar: F_5 (+) F_5 with (a, b)* = (b, a) *)
      val exchGen = f5Mat [[1, 0], [0, 0]]
      fun exchStar m =
        let
          val a = Vector.sub (Vector.sub (m, 0), 0)
          val d = Vector.sub (Vector.sub (m, 1), 1)
          val z5 = f5Int 0
        in Vector.fromList [Vector.fromList [d, z5], Vector.fromList [z5, a]] end
      val exchAlg = InvAlg.fromMatrixGensAndStar strictBdg (f5Ctx, 2, [exchGen], exchStar)
      val (tExch, rng3) = InvAlg.classifySimpleStar strictBdg f5FF (rng2, exchAlg)
      val () = Expect.that ("bw-type-exchange-F5", tExch = InvAlg.ExchangeStar)

      (* UnitaryStar: F_{25} = F_5[t]/(t^2 - 2) as 2x2 companion matrices over F_5 with Frobenius t* = -t *)
      val compT = f5Mat [[0, 1], [2, 0]] (* t^2 = 2, non-square in F_5 *)
      fun unitStar m =
        let
          val a = Vector.sub (Vector.sub (m, 0), 0)
          val b = Vector.sub (Vector.sub (m, 0), 1)
          val r5 = #ring f5Ctx
          val negB = #neg r5 b
        in Vector.fromList [Vector.fromList [a, negB], Vector.fromList [#mul r5 (f5Int 2, negB), a]] end
      val unitAlg = InvAlg.fromMatrixGensAndStar strictBdg (f5Ctx, 2, [compT], unitStar)
      val () = Expect.eq Int.toString ("bw-unitary-F5-dim", 2, fn () => InvAlg.dim unitAlg)
      val (tUnit, rng4) = InvAlg.classifySimpleStar strictBdg f5FF (rng3, unitAlg)
      val () = Expect.that ("bw-type-unitary-F5", tUnit = InvAlg.UnitaryStar)

      (* Char-2 classification over F_2: J_2 (SymplecticStar) vs I_2 (OrthogonalStar) *)
      val j2F2 = f2Mat [[0, 1], [1, 0]]
      val id2F2 = f2Mat [[1, 0], [0, 1]]
      val sp2F2 = InvAlg.adjointAlgebra strictBdg (f2Ctx, [j2F2])
      val o2F2 = InvAlg.adjointAlgebra strictBdg (f2Ctx, [id2F2])
      val (tSp2F2, rng5) = InvAlg.classifySimpleStar strictBdg f2FF (rng4, sp2F2)
      val (tO2F2, rng6) = InvAlg.classifySimpleStar strictBdg f2FF (rng5, o2F2)
      val () = Expect.that ("bw-type-symplectic-F2", tSp2F2 = InvAlg.SymplecticStar)
      val () = Expect.that ("bw-type-orthogonal-F2", tO2F2 = InvAlg.OrthogonalStar)

      (* 3c. Taft *-invariant Wedderburn decomposition on 3x3 upper-triangular *-algebra
         with anti-diagonal involution X* = J * X^T * J (6-dim: 3-dim radical with J^2 <> 0,
         3-dim semisimple = Exchange(2) (+) Orthogonal(1)) *)
      val jAntiQ = ratMat [[0, 0, 1], [0, 1, 0], [1, 0, 0]]
      fun antiTransQ m = MatCtx.mul qRing (MatCtx.mul qRing (jAntiQ, MatCtx.transpose m), jAntiQ)
      val uGensQ = [
        ratMat [[1, 1, 0], [0, 0, 0], [0, 0, 0]], (* scrambled idempotent + rad *)
        ratMat [[0, 0, 0], [0, 1, 1], [0, 0, 0]],
        ratMat [[0, 1, 0], [0, 0, 0], [0, 0, 0]]
      ]
      val upperQ = InvAlg.fromMatrixGensAndStar strictBdg (qCtx, 3, uGensQ, antiTransQ)
      val () = Expect.eq Int.toString ("upper3-Q-dim", 6, fn () => InvAlg.dim upperQ)
      val taftQ = InvAlg.taftDecomposition strictBdg factorRatCtxPoly upperQ
      val () = Expect.eq Int.toString ("taft-Q-rad-dim", 3, fn () => Vector.length (#radicalBasis taftQ))
      val () = Expect.eq Int.toString ("taft-Q-semi-dim", 3, fn () => InvAlg.dim (#semisimpleSubalg taftQ))
      val () = Expect.that ("taft-Q-semi-verify-star", InvAlg.verifyInvolution (#semisimpleSubalg taftQ))
      val () = Expect.that ("taft-Q-recognised", #isRecognised taftQ)
      val () = Expect.eq Int.toString ("taft-Q-num-summands", 2, fn () => List.length (#simpleSummands taftQ))
      val qTypes = List.map #starType (#simpleSummands taftQ)
      val () = Expect.that ("taft-Q-types",
        List.exists (fn t => t = InvAlg.ExchangeStar) qTypes andalso
        List.exists (fn t => t = InvAlg.OrthogonalStar) qTypes)
      (* Verify summand idempotents in upperQ are symmetric, idempotent, orthogonal, summing to 1 *)
      val idemsQ = List.map #idempotent (#simpleSummands taftQ)
      val () = Expect.that ("taft-Q-idems-sym-and-idem",
        List.all (fn e => InvAlg.isSymmetric (upperQ, e) andalso
                          vecEq qCtx (InvAlg.toCoords (upperQ, InvAlg.mul (upperQ, e, e)),
                                      InvAlg.toCoords (upperQ, e))) idemsQ)
      val sumIdemQ = List.foldl (fn (e, acc) => InvAlg.add (upperQ, acc, e)) (InvAlg.zero upperQ) idemsQ
      val () = Expect.that ("taft-Q-idems-sum-one",
        vecEq qCtx (InvAlg.toCoords (upperQ, sumIdemQ),
                    InvAlg.toCoords (upperQ, Option.valOf (InvAlg.oneOpt upperQ))))

      (* Same Taft decomposition over F_5 via taftDecompositionFinite *)
      val jAntiF5 = f5Mat [[0, 0, 1], [0, 1, 0], [1, 0, 0]]
      val r5 = #ring f5Ctx
      fun antiTransF5 m = MatCtx.mul r5 (MatCtx.mul r5 (jAntiF5, MatCtx.transpose m), jAntiF5)
      val uGensF5 = [
        f5Mat [[1, 2, 0], [0, 0, 0], [0, 0, 0]],
        f5Mat [[0, 0, 0], [0, 1, 3], [0, 0, 0]],
        f5Mat [[0, 1, 0], [0, 0, 0], [0, 0, 0]]
      ]
      val upperF5 = InvAlg.fromMatrixGensAndStar strictBdg (f5Ctx, 3, uGensF5, antiTransF5)
      val (taftF5, rng7) = InvAlg.taftDecompositionFinite strictBdg f5FF (rng6, upperF5)
      val () = Expect.eq Int.toString ("taft-F5-rad-dim", 3, fn () => Vector.length (#radicalBasis taftF5))
      val () = Expect.eq Int.toString ("taft-F5-semi-dim", 3, fn () => InvAlg.dim (#semisimpleSubalg taftF5))
      val () = Expect.that ("taft-F5-recognised", #isRecognised taftF5)

      (* 3d. Group involution *-algebra Q[C_4] *)
      val c4Grp = makeCyclicGroupCtx 4
      val grpStar = InvAlg.fromGroupInvolution strictBdg (qCtx, c4Grp, Vector.fromList [0, 1, 2, 3])
      val () = Expect.eq Int.toString ("grp-inv-C4-dim", 4, fn () => InvAlg.dim grpStar)
      val () = Expect.that ("grp-inv-C4-verify", InvAlg.verifyInvolution grpStar)
      val () = Expect.that ("grp-inv-C4-kind", InvAlg.starKind grpStar = InvAlg.GroupInvolutionStar)
      val () = Expect.that ("grp-inv-C4-unitary-gen",
        InvAlg.isUnitaryElt (grpStar, Vector.sub (InvAlg.basis grpStar, 1)))

      (* 3e. Isometry & pseudo-isometry groups over F_5 *)
      val (spIso, rng8) = InvAlg.isometryGroup strictBdg f5FF (rng7, [j4F5])
      val () = Expect.that ("isom-Sp4-F5-nonempty", List.length (#generators spIso) >= 2)
      val () = Expect.that ("isom-Sp4-F5-all-valid",
        List.all (fn g => InvAlg.isIsometryOfForms f5Ctx ([j4F5], g)) (#generators spIso))
      val (oIso, rng9) = InvAlg.isometryGroup strictBdg f5FF (rng8, [id3F5])
      val () = Expect.that ("isom-O3-F5-all-valid",
        List.all (fn g => InvAlg.isIsometryOfForms f5Ctx ([id3F5], g)) (#generators oIso))
      val () = Expect.that ("isom-O3-F5-has-det-neg1",
        List.exists (fn g => #equal r5 (MatCtx.det f5Ctx g, f5Int 4)) (#generators oIso))
      val (spPseudo, _) = InvAlg.pseudoIsometryGroup strictBdg f5FF (rng9, [j4F5])
      val () = Expect.that ("pseudo-Sp4-F5-flag", #isPseudoIsometry spPseudo)
      val () = Expect.that ("pseudo-Sp4-F5-has-nonisom",
        List.exists (fn g => not (InvAlg.isIsometryOfForms f5Ctx ([j4F5], g))) (#generators spPseudo))
    in
      ()
    end
    handle MathError.Error e => Expect.fail ("inv-alg MathError: " ^ MathError.format e)

  (* ================================================================ *)
  (* 4. CliffordAlg (H97): C, H, M_2, char-2 quadratic forms,         *)
  (*    reversion, center, spinor norm, spinorRep, n=20 bomb          *)
  (* ================================================================ *)

  fun testCliffordAlgebras () =
    let
      (* 4a. Cl_{0,1}(Q) ~= C *)
      val clC = CliffordAlg.fromDiagonal strictBdg (qCtx, ratVec [~1])
      val e0C = CliffordAlg.basisElt (clC, 1)
      val () = Expect.eq Int.toString ("cl01-dim", 2, fn () => CliffordAlg.dim clC)
      val () = Expect.that ("cl01-e0^2=-1",
        CliffordAlg.equal (clC, CliffordAlg.mul (clC, e0C, e0C), CliffordAlg.fromScalar (clC, qInt ~1)))
      val centC = CliffordAlg.center clC
      val () = Expect.eq Int.toString ("cl01-center-dim", 2, fn () => #dim centC)
      val () = Expect.that ("cl01-has-pseudoscalar", Option.isSome (#pseudoscalarOpt centC))
      val zC = CliffordAlg.fromCoords (clC, ratVec [3, 4])
      val zCInv = Option.valOf (CliffordAlg.invOpt (clC, zC))
      val () = Expect.that ("cl01-inv",
        CliffordAlg.equal (clC, CliffordAlg.mul (clC, zC, zCInv), CliffordAlg.one clC))
      val () = Expect.that ("cl01-pow-neg2",
        CliffordAlg.equal (clC,
          CliffordAlg.mul (clC, CliffordAlg.pow (clC, zC, z 2), CliffordAlg.pow (clC, zC, z ~2)),
          CliffordAlg.one clC))

      (* 4b. Cl_{0,2}(Q) ~= H (Hamilton quaternions) *)
      val clH = CliffordAlg.fromDiagonal strictBdg (qCtx, ratVec [~1, ~1])
      val iH = CliffordAlg.basisElt (clH, 1)
      val jH = CliffordAlg.basisElt (clH, 2)
      val kH = CliffordAlg.mul (clH, iH, jH)
      val () = Expect.eq Int.toString ("cl02-dim", 4, fn () => CliffordAlg.dim clH)
      val () = Expect.that ("cl02-k^2=-1",
        CliffordAlg.equal (clH, CliffordAlg.mul (clH, kH, kH), CliffordAlg.fromScalar (clH, qInt ~1)))
      val () = Expect.that ("cl02-ji=-k",
        CliffordAlg.equal (clH, CliffordAlg.mul (clH, jH, iH), CliffordAlg.neg (clH, kH)))
      val () = Expect.eq Int.toString ("cl02-center-dim", 1, fn () => #dim (CliffordAlg.center clH))
      val () = Expect.eq Int.toString ("cl02-even-dim", 2, fn () => #dim (CliffordAlg.evenSubalgebra clH))
      val vH = CliffordAlg.fromVector (clH, ratVec [3, 4])
      val () = Expect.that ("cl02-lipschitz-v", CliffordAlg.isInLipschitzGroup (clH, vH))
      val () = Expect.that ("cl02-spinorNorm-v=-25",
        case CliffordAlg.spinorNorm (clH, vH) of
          SOME sn => (sn = qInt ~25)
        | NONE => false)

      (* 4c. Cl_{1,1}(Q) ~= M_2(Q): compact 2x2 faithful spinorRep + orthogonal twistedAdjointAction *)
      val clM2 = CliffordAlg.fromDiagonal strictBdg (qCtx, ratVec [1, ~1])
      val sRep = CliffordAlg.spinorRep strictBdg clM2
      val () = Expect.eq Int.toString ("cl11-spinorRep-dim", 2, fn () => #repDim sRep)
      val () = Expect.that ("cl11-spinorRep-faithful", #isFaithful sRep)
      (* Verify homomorphism property across all basis blades *)
      val homOk =
        let
          fun chkA a =
            if a >= 4 then true
            else
              let
                val ba = CliffordAlg.basisElt (clM2, a)
                val ma = #eval sRep ba
                fun chkB b =
                  if b >= 4 then true
                  else
                    let
                      val bb = CliffordAlg.basisElt (clM2, b)
                      val mb = #eval sRep bb
                      val mab = #eval sRep (CliffordAlg.mul (clM2, ba, bb))
                    in
                      matEq qCtx (mab, MatCtx.mul qRing (ma, mb)) andalso chkB (b + 1)
                    end
              in
                chkB 0 andalso chkA (a + 1)
              end
        in
          chkA 0
        end
      val () = Expect.that ("cl11-spinorRep-hom", homOk)
      val vM2 = CliffordAlg.fromVector (clM2, ratVec [2, 1]) (* Q(v) = 4 - 1 = 3 <> 0 *)
      val () =
        case CliffordAlg.twistedAdjointAction (clM2, vM2) of
          SOME mat =>
            let
              val bMat = CliffordAlg.bilinearMatrix clM2
              val pres = MatCtx.mul qRing (MatCtx.mul qRing (mat, bMat), MatCtx.transpose mat)
            in
              Expect.that ("cl11-twisted-adjoint-orth", matEq qCtx (pres, bMat))
            end
        | NONE => Expect.fail "cl11 twistedAdjointAction returned NONE"

      (* 4d. Characteristic-2 Clifford algebra over F_2 with hyperbolic quadratic form Q(x, y) = x*y *)
      val qHypF2 = f2Mat [[0, 1], [0, 0]]
      val clF2 = CliffordAlg.fromQuadMatrix strictBdg (f2Ctx, qHypF2)
      val bF2 = CliffordAlg.bilinearMatrix clF2
      val r2 = #ring f2Ctx
      (* Check v^2 = Q(v)*1 and u*v + v*u = B_Q(u, v)*1 for ALL u, v in F_2^2 *)
      val allVecsF2 = [f2Vec [0, 0], f2Vec [1, 0], f2Vec [0, 1], f2Vec [1, 1]]
      fun evalQF2 v =
        let
          val x = Vector.sub (v, 0)
          val y = Vector.sub (v, 1)
        in #mul r2 (x, y) end
      fun evalBF2 (u, v) =
        let
          val u0 = Vector.sub (u, 0) val u1 = Vector.sub (u, 1)
          val v0 = Vector.sub (v, 0) val v1 = Vector.sub (v, 1)
        in #add r2 (#mul r2 (u0, v1), #mul r2 (u1, v0)) end
      val () = Expect.that ("clF2-quad-law-all",
        List.all (fn v =>
          let val cv = CliffordAlg.fromVector (clF2, v)
          in CliffordAlg.equal (clF2, CliffordAlg.mul (clF2, cv, cv),
                                CliffordAlg.fromScalar (clF2, evalQF2 v)) end) allVecsF2)
      val () = Expect.that ("clF2-bilinear-law-all",
        List.all (fn u =>
          List.all (fn v =>
            let
              val cu = CliffordAlg.fromVector (clF2, u)
              val cv = CliffordAlg.fromVector (clF2, v)
              val anti = CliffordAlg.add (clF2, CliffordAlg.mul (clF2, cu, cv), CliffordAlg.mul (clF2, cv, cu))
            in
              CliffordAlg.equal (clF2, anti, CliffordAlg.fromScalar (clF2, evalBF2 (u, v)))
            end) allVecsF2) allVecsF2)
      (* Verify char-2 reversion is exact order-2 anti-involution on all basis blades *)
      val revOkF2 =
        let
          fun chkA a =
            if a >= 4 then true
            else
              let
                val ba = CliffordAlg.basisElt (clF2, a)
                val rba = CliffordAlg.reversion (clF2, ba)
                fun chkB b =
                  if b >= 4 then true
                  else
                    let
                      val bb = CliffordAlg.basisElt (clF2, b)
                      val rbb = CliffordAlg.reversion (clF2, bb)
                      val lhs = CliffordAlg.reversion (clF2, CliffordAlg.mul (clF2, ba, bb))
                      val rhs = CliffordAlg.mul (clF2, rbb, rba)
                    in
                      CliffordAlg.equal (clF2, lhs, rhs) andalso chkB (b + 1)
                    end
              in
                CliffordAlg.equal (clF2, CliffordAlg.reversion (clF2, rba), ba)
                andalso chkB 0 andalso chkA (a + 1)
              end
        in
          chkA 0
        end
      val () = Expect.that ("clF2-reversion-anti-inv", revOkF2)
      (* Compact 2x2 faithful spinor rep of Cl(H_2, F_2) ~= M_2(F_2) *)
      val sRepF2 = CliffordAlg.spinorRep strictBdg clF2
      val () = Expect.eq Int.toString ("clF2-spinorRep-dim", 2, fn () => #repDim sRepF2)
      val () = Expect.that ("clF2-spinorRep-faithful", #isFaithful sRepF2)

      (* Char-2 fromPolarSpace on 3D quadratic form Q(x,y,z) = x*y + z^2 *)
      val ps3F2 = PolarSpace.orthogonalQuad (f2Ctx, f2Mat [[0, 1, 0], [0, 0, 0], [0, 0, 1]])
      val cl3F2 = CliffordAlg.fromPolarSpace strictBdg ps3F2
      val () = Expect.eq Int.toString ("cl3F2-dim", 8, fn () => CliffordAlg.dim cl3F2)
      val () = Expect.eq Int.toString ("cl3F2-center-dim", 2, fn () => #dim (CliffordAlg.center cl3F2))

      (* 4e. Dimension bomb n = 20 cleanly rejected by budget inside 16 MiB! *)
      val () = expectMathError ("clifford-n20-bomb-budget", MathError.Budget, fn () =>
        CliffordAlg.fromDiagonal strictBdg (qCtx, Vector.tabulate (20, fn _ => qInt 1)))
    in
      ()
    end

  (* ================================================================ *)
  (* 5. NonAssocAlg (H98): Octonions O, G_2 (dim 14), Split Octonions,*)
  (*    Triality, Jordan Algebras, 27-dim Albert H_3(O) & F_4 (52)    *)
  (* ================================================================ *)

  (* Helper computing Der(A) for small algebra from its right-multiplication tables via SparseExactCore *)
  fun computeDerivationsDim (ctx : 'k RC.field_ctx, tables : 'k MatCtx.mat vector) : int =
    let
      val r = #ring ctx
      val isZeroK = #isZero r
      val negK = #neg r
      val d = Vector.length tables
      val numVars = d * d
      val triplets =
        let
          fun loopI (i, acc) =
            if i >= d then acc
            else
              let
                fun loopJ (j, a1) =
                  if j >= d then a1
                  else
                    let
                      val prodIJ = Vector.sub (Vector.sub (tables, j), i) (* e_i * e_j *)
                      val baseEq = (i * d + j) * d
                      fun loopK (k, a2) =
                        if k >= d then a2
                        else
                          let
                            val eq = baseEq + k
                            (* + sum_r (e_i*e_j)_r D[r, k] *)
                            val a3 =
                              Vector.foldli (fn (rr, v, a) =>
                                if isZeroK v then a else (eq, rr * d + k, v) :: a) a2 prodIJ
                            (* - sum_c (e_c*e_j)_k D[i, c] *)
                            fun addLeft (c, a) =
                              if c >= d then a
                              else
                                let val v = Vector.sub (Vector.sub (Vector.sub (tables, j), c), k)
                                in
                                  if isZeroK v then addLeft (c + 1, a)
                                  else addLeft (c + 1, (eq, i * d + c, negK v) :: a)
                                end
                            (* - sum_c (e_i*e_c)_k D[j, c] *)
                            fun addRight (c, a) =
                              if c >= d then a
                              else
                                let val v = Vector.sub (Vector.sub (Vector.sub (tables, c), i), k)
                                in
                                  if isZeroK v then addRight (c + 1, a)
                                  else addRight (c + 1, (eq, j * d + c, negK v) :: a)
                                end
                          in
                            loopK (k + 1, addRight (0, addLeft (0, a3)))
                          end
                    in
                      loopJ (j + 1, loopK (0, a1))
                    end
              in
                loopI (i + 1, loopJ (0, acc))
              end
        in
          loopI (0, [])
        end
      val csr = SparseExactCore.fromTriplets r {rows = d * d * d, cols = numVars, entries = triplets}
      val basis = SparseExactCore.rightNullspace SparseExactCore.defaultBudget ctx csr
    in
      List.length basis
    end

  fun testNonAssocOctonionsAndG2 () =
    let
      (* 5a. Division Graves-Cayley Octonions O(-1, -1, -1) over Q *)
      val oct = NonAssocAlg.octonionAlgebra (qCtx, (qInt ~1, qInt ~1, qInt ~1))
      val () = Expect.eq Int.toString ("oct-dim", 8, fn () => NonAssocAlg.compDim oct)
      val () = Expect.that ("oct-not-split", not (NonAssocAlg.compIsSplit oct))
      val x = ratVec [1, 2, ~1, 3, 0, ~2, 1, 1]
      val y = ratVec [~2, 1, 0, ~1, 3, 1, ~1, 2]
      val zE = ratVec [0, ~1, 2, 1, ~1, 2, 3, ~1]
      (* Non-associativity witness *)
      val e1 = ratVec [0, 1, 0, 0, 0, 0, 0, 0]
      val e2 = ratVec [0, 0, 1, 0, 0, 0, 0, 0]
      val e4 = ratVec [0, 0, 0, 0, 1, 0, 0, 0]
      val lhsNA = NonAssocAlg.compMul (oct, NonAssocAlg.compMul (oct, e1, e2), e4)
      val rhsNA = NonAssocAlg.compMul (oct, e1, NonAssocAlg.compMul (oct, e2, e4))
      val () = Expect.that ("oct-non-associative", not (vecEq qCtx (lhsNA, rhsNA)))
      (* Left & right alternativity: (x*x)*y = x*(x*y), x*(y*y) = (x*y)*y *)
      val () = Expect.that ("oct-left-alternative",
        vecEq qCtx (NonAssocAlg.compMul (oct, NonAssocAlg.compMul (oct, x, x), y),
                    NonAssocAlg.compMul (oct, x, NonAssocAlg.compMul (oct, x, y))))
      val () = Expect.that ("oct-right-alternative",
        vecEq qCtx (NonAssocAlg.compMul (oct, x, NonAssocAlg.compMul (oct, y, y)),
                    NonAssocAlg.compMul (oct, NonAssocAlg.compMul (oct, x, y), y)))
      (* Multiplicative norm N(xy) = N(x)N(y) & Moufang identities *)
      val () = Expect.that ("oct-composition-identity", NonAssocAlg.verifyCompositionIdentity (oct, x, y))
      val () = Expect.that ("oct-moufang-identities", NonAssocAlg.verifyMoufangIdentities (oct, x, y, zE))
      val xInv = Option.valOf (NonAssocAlg.compInvOpt (oct, x))
      val () = Expect.that ("oct-inverse",
        vecEq qCtx (NonAssocAlg.compMul (oct, x, xInv), NonAssocAlg.compOne oct))

      (* Triality triple from unit octonion u = (1/2)*(1 + e1 + e2 + e3) with N(u) = 1 *)
      val half = qFrac (1, 2)
      val uUnit = Vector.fromList [half, half, half, half, qInt 0, qInt 0, qInt 0, qInt 0]
      val tri = NonAssocAlg.trialityFromUnit (oct, uUnit)
      val () = Expect.that ("oct-triality-check", NonAssocAlg.trialityCheck (oct, tri))

      (* 14-dimensional exceptional Lie algebra G_2 = Der(O)!! *)
      val derDimG2 = computeDerivationsDim (qCtx, NonAssocAlg.compToMulTables oct)
      val () = Expect.eq Int.toString ("oct-Der-G2-dim-14", 14, fn () => derDimG2)

      (* 5b. Split Zorn Octonions over Q and F_2 (char 2!) *)
      val sOctQ = NonAssocAlg.splitOctonionAlgebra qCtx
      val () = Expect.that ("splitOct-Q-isSplit", NonAssocAlg.compIsSplit sOctQ)
      val zd1 = ratVec [1, 0, 0, 0, 0, 0, 0, 0]
      val zd2 = ratVec [0, 0, 0, 0, 0, 0, 0, 1]
      val () = Expect.that ("splitOct-Q-zero-divisors",
        NonAssocAlg.compNorm (sOctQ, zd1) = qInt 0 andalso
        vecEq qCtx (NonAssocAlg.compMul (sOctQ, zd1, zd2), ratVec [0, 0, 0, 0, 0, 0, 0, 0]))
      val () = Expect.that ("splitOct-Q-composition", NonAssocAlg.verifyCompositionIdentity (sOctQ, x, y))
      val () = Expect.that ("splitOct-Q-moufang", NonAssocAlg.verifyMoufangIdentities (sOctQ, x, y, zE))

      val sOctF2 = NonAssocAlg.splitOctonionAlgebra f2Ctx
      val fx = f2Vec [1, 1, 0, 1, 0, 1, 1, 0]
      val fy = f2Vec [0, 1, 1, 0, 1, 0, 1, 1]
      val fz = f2Vec [1, 0, 1, 1, 1, 1, 0, 1]
      val () = Expect.that ("splitOct-F2-composition", NonAssocAlg.verifyCompositionIdentity (sOctF2, fx, fy))
      val () = Expect.that ("splitOct-F2-moufang", NonAssocAlg.verifyMoufangIdentities (sOctF2, fx, fy, fz))
    in
      ()
    end

  fun testNonAssocJordanAndAlbertF4 () =
    let
      (* 5c. Spin factor K (+) Q^3 *)
      val g3 = ratMat [[1, 0, 0], [0, 2, 0], [0, 0, ~1]]
      val sf = NonAssocAlg.spinFactor (qCtx, g3)
      val sx = ratVec [3, 1, ~2, 1]
      val sy = ratVec [~1, 2, 1, 3]
      val () = Expect.that ("spinFactor-jordan-id", NonAssocAlg.verifyJordanIdentity (sf, sx, sy))
      val sfGmp = NonAssocAlg.jordanGenericMinPoly (sf, sx)
      val () = Expect.eq Int.toString ("spinFactor-deg", 2, fn () => #degree sfGmp)
      (* Verify x^2 - T(x)*x + S(x)*1 = 0 *)
      val sx2 = NonAssocAlg.jordanMul (sf, sx, sx)
      val trS = #trace sfGmp
      val qTrS = Option.valOf (#quadTraceOpt sfGmp)
      val evalSf =
        Vector.tabulate (4, fn i =>
          R.+ (R.- (Vector.sub (sx2, i), R.* (trS, Vector.sub (sx, i))),
               R.* (qTrS, Vector.sub (NonAssocAlg.jordanOne sf, i))))
      val () = Expect.that ("spinFactor-minpoly-vanishes", vecEq qCtx (evalSf, ratVec [0, 0, 0, 0]))
      val sfInv = Option.valOf (NonAssocAlg.jordanInvOpt (sf, sx))
      val () = Expect.that ("spinFactor-inv",
        vecEq qCtx (NonAssocAlg.jordanMul (sf, sx, sfInv), NonAssocAlg.jordanOne sf))

      (* 5d. Special Jordan M_2(Q)^+ *)
      val m2Basis = Vector.fromList [
        ratMat [[1, 0], [0, 0]], ratMat [[0, 1], [0, 0]],
        ratMat [[0, 0], [1, 0]], ratMat [[0, 0], [0, 1]]
      ]
      val m2Tables = Vector.tabulate (4, fn j =>
        let val bj = Vector.sub (m2Basis, j)
        in Vector.tabulate (4, fn i =>
          let val p = MatCtx.mul qRing (Vector.sub (m2Basis, i), bj)
          in Vector.fromList [
            Vector.sub (Vector.sub (p, 0), 0), Vector.sub (Vector.sub (p, 0), 1),
            Vector.sub (Vector.sub (p, 1), 0), Vector.sub (Vector.sub (p, 1), 1)
          ] end) end)
      val jM2 = NonAssocAlg.specialJordan (qCtx, m2Tables)
      val () = Expect.that ("specialJordan-M2-id",
        NonAssocAlg.verifyJordanIdentity (jM2, ratVec [1, 2, 3, 4], ratVec [~1, 3, 2, 5]))
      val gmpM2 = NonAssocAlg.jordanGenericMinPoly (jM2, ratVec [2, 3, 1, 5])
      val () = Expect.eq Int.toString ("specialJordan-M2-deg", 2, fn () => #degree gmpM2)
      val () = Expect.that ("specialJordan-M2-trace=7", #trace gmpM2 = qInt 7)
      val () = Expect.that ("specialJordan-M2-det=7", Option.valOf (#quadTraceOpt gmpM2) = qInt 7)

      (* 5e. 27-dimensional Exceptional Albert Algebra H_3(O, diag(1, 2, 3)) over Q *)
      val oct = NonAssocAlg.octonionAlgebra (qCtx, (qInt ~1, qInt ~1, qInt ~1))
      val albertW = NonAssocAlg.albertAlgebra (oct, (qInt 1, qInt 2, qInt 3))
      val () = Expect.eq Int.toString ("albert-dim-27", 27, fn () => NonAssocAlg.jordanDim albertW)
      val () = Expect.that ("albert-kind", NonAssocAlg.jordanKind albertW = NonAssocAlg.AlbertAlg)

      (* Build two dense non-trivial 27-dimensional Albert elements *)
      val aX = ratVec [
        2, ~1, 3,
        1, ~1, 2, 0, 1, ~2, 1, 0,
        ~1, 0, 1, 2, ~1, 1, 0, 1,
        0, 2, ~1, 1, 0, 1, ~1, 2
      ]
      val aY = ratVec [
        ~1, 2, 1,
        0, 1, ~1, 2, 0, 1, ~1, 1,
        2, ~1, 0, 1, 1, 0, ~2, 1,
        1, ~1, 2, 0, ~1, 2, 1, 0
      ]
      (* Exact Jordan identity (x^2 o y) o x = x^2 o (y o x) on weighted Albert algebra! *)
      val () = Expect.that ("albert-weighted-jordan-identity",
        NonAssocAlg.verifyJordanIdentity (albertW, aX, aY))
      (* Exact degree-3 generic minimal polynomial: x^3 - T(x)*x^2 + S(x)*x - N(x)*1 = 0! *)
      val gmpA = NonAssocAlg.jordanGenericMinPoly (albertW, aX)
      val () = Expect.eq Int.toString ("albert-generic-deg-3", 3, fn () => #degree gmpA)
      val trA = #trace gmpA
      val sA = Option.valOf (#quadTraceOpt gmpA)
      val nA = Option.valOf (#cubicNormOpt gmpA)
      val aX2 = NonAssocAlg.jordanMul (albertW, aX, aX)
      val aX3 = NonAssocAlg.jordanMul (albertW, aX2, aX)
      val oneA = NonAssocAlg.jordanOne albertW
      val polyEvalA =
        Vector.tabulate (27, fn i =>
          R.- (R.+ (R.- (Vector.sub (aX3, i), R.* (trA, Vector.sub (aX2, i))),
                    R.* (sA, Vector.sub (aX, i))),
               R.* (nA, Vector.sub (oneA, i))))
      val () = Expect.that ("albert-cubic-minpoly-vanishes",
        vecEq qCtx (polyEvalA, Vector.tabulate (27, fn _ => qInt 0)))
      (* Verify Freudenthal adjoint identity: x o x# = N(x) * 1 and Jordan inverse x^-1 *)
      val xSharp = NonAssocAlg.jordanSharp (albertW, aX)
      val xDotSharp = NonAssocAlg.jordanMul (albertW, aX, xSharp)
      val () = Expect.that ("albert-x-sharp-norm",
        vecEq qCtx (xDotSharp, Vector.map (fn c => R.* (nA, c)) oneA))
      val aXInv = Option.valOf (NonAssocAlg.jordanInvOpt (albertW, aX))
      val () = Expect.that ("albert-inverse-x*x^-1=1",
        vecEq qCtx (NonAssocAlg.jordanMul (albertW, aX, aXInv), oneA))
      val () = Expect.that ("albert-inverse-x^2*x^-1=x",
        vecEq qCtx (NonAssocAlg.jordanMul (albertW, aX2, aXInv), aX))

      (* Split Albert algebra H_3(O_split) Jordan identity & Peirce 1 + 16 + 10 decomposition *)
      val sAlbert = NonAssocAlg.splitAlbertAlgebra qCtx
      val () = Expect.that ("splitAlbert-jordan-id", NonAssocAlg.verifyJordanIdentity (sAlbert, aX, aY))
      val e1Idem = Vector.tabulate (27, fn i => if i = 0 then qInt 1 else qInt 0)
      val peirce = NonAssocAlg.jordanPeirceDecomposition (sAlbert, e1Idem)
      val () = Expect.eq Int.toString ("albert-peirce-J1-dim-1", 1, fn () => VecSpace.dimension (#j1 peirce))
      val () = Expect.eq Int.toString ("albert-peirce-Jhalf-dim-16", 16, fn () => VecSpace.dimension (#jHalf peirce))
      val () = Expect.eq Int.toString ("albert-peirce-J0-dim-10", 10, fn () => VecSpace.dimension (#j0 peirce))

      (* 52-dimensional exceptional Lie algebra F_4 = Der(H_3(O)) inside 16 MiB heap!! *)
      val albertStd = NonAssocAlg.albertAlgebra (oct, (qInt 1, qInt 1, qInt 1))
      val f4Derivs = NonAssocAlg.jordanDerivations strictBdg albertStd
      val () = Expect.eq Int.toString ("albert-Der-F4-dim-52", 52, fn () => List.length f4Derivs)
      (* Verify genuine derivation identity D(aX o aY) = D(aX) o aY + aX o D(aY) on sample basis derivations *)
      fun applyMat (v : R.t vector, m : R.t MatCtx.mat) : R.t vector =
        Vector.tabulate (27, fn j =>
          let
            fun dot (i, acc) =
              if i >= 27 then acc
              else dot (i + 1, R.+ (acc, R.* (Vector.sub (v, i), Vector.sub (Vector.sub (m, i), j))))
          in dot (0, qInt 0) end)
      fun checkDeriv (dMat : R.t MatCtx.mat) : bool =
        let
          val xy = NonAssocAlg.jordanMul (albertStd, aX, aY)
          val lhs = applyMat (xy, dMat)
          val rhs =
            let
              val dxY = NonAssocAlg.jordanMul (albertStd, applyMat (aX, dMat), aY)
              val xDy = NonAssocAlg.jordanMul (albertStd, aX, applyMat (aY, dMat))
            in Vector.tabulate (27, fn i => R.+ (Vector.sub (dxY, i), Vector.sub (xDy, i))) end
        in
          vecEq qCtx (lhs, rhs)
        end
      val sampleDerivs = [List.nth (f4Derivs, 0), List.nth (f4Derivs, 17), List.nth (f4Derivs, 51)]
      val () = Expect.that ("albert-Der-F4-derivation-law", List.all checkDeriv sampleDerivs)

      (* Unified NonAssocAlg wrapper & algebraCtx *)
      val uAlg = NonAssocAlg.fromJordan albertStd
      val () = Expect.eq Int.toString ("unified-albert-dim", 27, fn () => NonAssocAlg.dim uAlg)
      val () = Expect.that ("unified-albert-kind", NonAssocAlg.kind uAlg = NonAssocAlg.AlbertAlg)
      val aCtx = NonAssocAlg.algebraCtx uAlg
      val () = Expect.that ("unified-albert-comm-not-assoc",
        #isCommutative aCtx andalso not (#isAssociative aCtx))
    in
      ()
    end
    handle MathError.Error e => Expect.fail ("non-assoc-jordan MathError: " ^ MathError.format e)

  (* ================================================================ *)
  (* 6. Extended API coverage, D_8 over F_2, char-2 Taft counterex    *)
  (* ================================================================ *)

  fun makeD8GroupCtx () : (int * int) RC.group_ctx =
    (* D_8 = <r, s | r^4 = s^2 = 1, s*r = r^3*s>; element (i, j) represents r^i * s^j *)
    let
      fun norm (i, j) = (((i mod 4) + 4) mod 4, ((j mod 2) + 2) mod 2)
      fun mulD ((i1, j1), (i2, j2)) =
        if j1 = 0 then norm (i1 + i2, j2)
        else norm (i1 - i2, 1 - j2)
      fun invD (i, j) =
        if j = 0 then norm (~i, 0)
        else norm (i, 1)
    in
      {
        name = "D8",
        isAbelian = false,
        identity = (0, 0),
        isIdentity = fn x => norm x = (0, 0),
        equal = fn (a, b) => norm a = norm b,
        compare = fn (a, b) =>
          let val (a1, a2) = norm a val (b1, b2) = norm b
          in case Int.compare (a1, b1) of EQUAL => Int.compare (a2, b2) | c => c end,
        toString = fn (i, j) => "r^" ^ Int.toString i ^ "s^" ^ Int.toString j,
        mul = mulD,
        inv = invD,
        pow = fn (x, e) =>
          let
            val k = IntInf.toInt (IntInf.mod (e, z 4))
            fun go (0, acc) = acc
              | go (m, acc) = go (m - 1, mulD (acc, x))
          in go (k, (0, 0)) end,
        orderOpt = SOME (z 8),
        randomOpt = NONE
      }
    end

  fun testExtendedApiAndEdgeCases () =
    let
      (* 6a. FpAlg WeightedDegLex, normalForm, interreduce, toString, fromTerms/toTerms *)
      val faW = FpAlg.freeAlgebra (qCtx, Vector.fromList ["x", "y"], FpAlg.WeightedDegLex (Vector.fromList [1, 2]))
      val () = Expect.eq Int.toString ("fp-weighted-nvars", 2, fn () => FpAlg.freeNumVars faW)
      val () = Expect.that ("fp-weighted-names",
        Vector.sub (FpAlg.freeVarNames faW, 0) = "x" andalso Vector.sub (FpAlg.freeVarNames faW, 1) = "y")
      val xW = FpAlg.var (faW, 0)
      val yW = FpAlg.var (faW, 1)
      val x2 = FpAlg.pow (faW, xW, 2)
      (* Weight(y) = 2 = Weight(x^2); lex breaks tie: y > x^2 *)
      val diffW = FpAlg.sub (faW, yW, x2)
      val () = Expect.that ("fp-weighted-lt-y",
        case FpAlg.leadingTermOpt diffW of
          SOME (w, _) => Vector.length w = 1 andalso Vector.sub (w, 0) = 1
        | NONE => false)
      val () = Expect.that ("fp-toString-nonempty", String.size (FpAlg.toString (faW, diffW)) > 0)
      val ir = FpAlg.interreduce (faW, [FpAlg.scale (faW, qInt 3, diffW), FpAlg.add (faW, yW, x2)])
      val () = Expect.eq Int.toString ("fp-interreduce-2", 2, fn () => List.length ir)
      val () = Expect.that ("fp-normalForm-zero", FpAlg.isZero (FpAlg.normalForm (faW, ir, yW)))
      val () = expectMathError ("fp-bad-weight-domain", MathError.Domain, fn () =>
        FpAlg.freeAlgebra (qCtx, Vector.fromList ["x", "y"], FpAlg.WeightedDegLex (Vector.fromList [0, 1])))

      (* 6b. Non-abelian p-group algebra F_2[D_8] via BasicAlg.fromPGroupAlgebra *)
      val d8 = makeD8GroupCtx ()
      val algD8 = BasicAlg.fromPGroupAlgebra strictBdg (f2FF, d8, [(1, 0), (0, 1)])
      val () = Expect.eq Int.toString ("f2d8-dim", 8, fn () => BasicAlg.dim algD8)
      val () = Expect.eq Int.toString ("f2d8-numProj", 1, fn () => BasicAlg.numProjectives algD8)
      val () = Expect.eq Int.toString ("f2d8-quiver-arrows", 2, fn () => Vector.length (#arrows (BasicAlg.quiverOf algD8)))
      val () = Expect.eq Int.toString ("f2d8-loewy", 5, fn () => BasicAlg.loewyLength algD8)
      val s0D8 = BasicAlg.simpleModule (algD8, 0)
      val syzD8 = BasicAlg.syzygy (algD8, s0D8)
      val () = Expect.eq Int.toString ("f2d8-syz1-dim", 7, fn () => #dim (#syzygyMod syzD8))
      val () = Expect.eq Int.toString ("f2d8-ext1-dim-2", 2, fn () =>
        (#dim (BasicAlg.ext strictBdg (algD8, s0D8, s0D8, 1))
         handle MathError.Error e => Expect.fail ("f2d8-ext1: " ^ MathError.format e)))
      val () = Expect.eq Int.toString ("f2d8-ext2-dim-3", 3, fn () =>
        (#dim (BasicAlg.ext strictBdg (algD8, s0D8, s0D8, 2))
         handle MathError.Error e => Expect.fail ("f2d8-ext2: " ^ MathError.format e)))
      val regD8 = BasicAlg.regularModule algD8
      val () = Expect.eq Int.toString ("f2d8-reg-end-dim-8", 8, fn () =>
        List.length (BasicAlg.homSpace (algD8, regD8, regD8)))

      (* 6c. InvAlg: fromMulTablesAndStar, adjointOfPolarSpace, & char-2 Taft Unsupported counterexample *)
      (* 3-dim char-2 *-algebra <e1, e2, j> with e1*j = j = j*e2, j^2 = 0, e1* = e2 + j, e2* = e1 + j, j* = j *)
      val tE1 = f2Mat [[1, 0, 0], [0, 0, 0], [0, 0, 0]]
      val tE2 = f2Mat [[0, 0, 0], [0, 1, 0], [0, 0, 1]]
      val tJ  = f2Mat [[0, 0, 1], [0, 0, 0], [0, 0, 0]]
      val starBadF2 = f2Mat [[0, 1, 1], [1, 0, 1], [0, 0, 1]]
      val algChar2NoTaft = InvAlg.fromMulTablesAndStar (f2Ctx, Vector.fromList [tE1, tE2, tJ], starBadF2)
      val () = Expect.that ("inv-char2-counterex-valid-star", InvAlg.verifyInvolution algChar2NoTaft)
      val () = Expect.eq Int.toString ("inv-char2-counterex-rad-dim", 1,
        fn () => Vector.length (InvAlg.jacobsonRadical strictBdg algChar2NoTaft))
      val () = expectMathError ("inv-char2-no-taft-unsupported", MathError.Unsupported, fn () =>
        InvAlg.taftDecomposition strictBdg (fn p => #2 (PolyCtx.factorFiniteField f2FF p)) algChar2NoTaft)
      (* adjointOfPolarSpace on symplectic PolarSpace *)
      val psSp4 = PolarSpace.symplectic (qCtx, ratMat [[0, 1, 0, 0], [~1, 0, 0, 0], [0, 0, 0, 1], [0, 0, ~1, 0]])
      val adjPs = InvAlg.adjointOfPolarSpace strictBdg psSp4
      val () = Expect.eq Int.toString ("inv-adj-polar-dim", 16, fn () => InvAlg.dim adjPs)
      val () = Expect.that ("inv-adj-polar-deg", InvAlg.degreeOpt adjPs = SOME 4)

      (* 6d. CliffordAlg grading, conjugations, regularMatrixRep, toMulTables, algebraCtx *)
      val clH = CliffordAlg.fromDiagonal strictBdg (qCtx, ratVec [~1, ~1])
      val xMix = CliffordAlg.fromBitmaskTerms (clH, [(0, qInt 2), (1, qInt 3), (3, qInt 5)])
      val () = Expect.that ("cl-even-odd-sum",
        CliffordAlg.equal (clH, CliffordAlg.add (clH, CliffordAlg.evenPart (clH, xMix), CliffordAlg.oddPart (clH, xMix)), xMix))
      val () = Expect.that ("cl-parity-none-mixed", not (Option.isSome (CliffordAlg.parityOpt (clH, xMix))))
      val () = Expect.that ("cl-parity-even", CliffordAlg.parityOpt (clH, CliffordAlg.evenPart (clH, xMix)) = SOME CliffordAlg.Even)
      val () = Expect.that ("cl-conj-norm",
        CliffordAlg.equal (clH,
          CliffordAlg.mul (clH, xMix, CliffordAlg.cliffordConjugation (clH, xMix)),
          CliffordAlg.fromScalar (clH, qInt (4 + 9 + 25))))
      val regCl = CliffordAlg.regularMatrixRep clH
      val () = Expect.eq Int.toString ("cl-reg-rep-dim", 4, fn () => #repDim regCl)
      val () = Expect.eq Int.toString ("cl-mulTables-len", 4, fn () => Vector.length (CliffordAlg.toMulTables clH))
      val clCtx = CliffordAlg.algebraCtx clH
      val () = Expect.that ("cl-algCtx-assoc-noncomm", #isAssociative clCtx andalso not (#isCommutative clCtx))

      (* 6e. NonAssocAlg: Cayley-Dickson dims 1, 2, 4, jordanUOp, fromComposition, fromMulTables *)
      val cd1 = NonAssocAlg.cayleyDickson (qCtx, [])
      val cd2 = NonAssocAlg.cayleyDickson (qCtx, [qInt ~1])
      val cd4 = NonAssocAlg.cayleyDickson (qCtx, [qInt ~1, qInt ~1])
      val () = Expect.that ("cd-dims-1-2-4",
        NonAssocAlg.compDim cd1 = 1 andalso NonAssocAlg.compDim cd2 = 2 andalso NonAssocAlg.compDim cd4 = 4)
      val () = expectMathError ("cd-dim16-sedenion-domain", MathError.Domain, fn () =>
        NonAssocAlg.cayleyDickson (qCtx, [qInt ~1, qInt ~1, qInt ~1, qInt ~1]))
      val oct = NonAssocAlg.octonionAlgebra (qCtx, (qInt ~1, qInt ~1, qInt ~1))
      val sAlbert = NonAssocAlg.splitAlbertAlgebra qCtx
      val oneA = NonAssocAlg.jordanOne sAlbert
      val aX = ratVec [
        2, ~1, 3,
        1, 0, 1, 0, 0, 1, 0, 0,
        0, 1, 0, 0, 1, 0, 0, 0,
        0, 0, 1, 0, 0, 0, 1, 0
      ]
      val aX2 = NonAssocAlg.jordanMul (sAlbert, aX, aX)
      (* U_x(1) = 2*x o (x o 1) - x^2 o 1 = x^2 *)
      val () = Expect.that ("albert-U_x(1)=x^2", vecEq qCtx (NonAssocAlg.jordanUOp (sAlbert, aX, oneA), aX2))
      val uOct = NonAssocAlg.fromComposition oct
      val () = Expect.that ("fromComp-kind-oct", NonAssocAlg.kind uOct = NonAssocAlg.OctonionAlg)
      val uTab = NonAssocAlg.fromMulTables (qCtx, NonAssocAlg.compToMulTables cd4)
      val () = Expect.eq Int.toString ("fromMulTables-quat-dim", 4, fn () => NonAssocAlg.dim uTab)
      val () = Expect.that ("fromMulTables-quat-assoc", #isAssociative (NonAssocAlg.algebraCtx uTab))
    in
      ()
    end
    handle MathError.Error e => Expect.fail ("extended MathError: " ^ MathError.format e)

  val tests =
    Test.describe "math/ncalg/p2-m2-m3"
      [Test.it "fp-alg-singular-cross-checks-H91" testFpAlgSingularCrossChecks,
       Test.it "fp-alg-pbw-weyl-exterior-H91" testFpAlgPbwAndExterior,
       Test.it "basic-alg-pgroups-quivers-ext-tor-H94" testBasicAlgPGroupsAndQuivers,
       Test.it "basic-alg-ainfinity-massey-stasheff-H94" testBasicAlgAInfinityK3,
       Test.it "inv-alg-adjoints-taft-bw-isom-H96" testInvAlgAndTaft,
       Test.it "clifford-alg-char0-char2-spinor-bomb-H97" testCliffordAlgebras,
       Test.it "non-assoc-octonions-triality-G2-H98" testNonAssocOctonionsAndG2,
       Test.it "non-assoc-jordan-albert-F4-H98" testNonAssocJordanAndAlbertF4,
       Test.it "extended-api-D8-char2-taft-edge-cases" testExtendedApiAndEdgeCases]
end

structure NcalgAdvTestMain =
  Main (struct val name = "math/ncalg/p2-m2-m3" val tests = NcalgAdvTest.tests end)
val () = NcalgAdvTestMain.main ()
