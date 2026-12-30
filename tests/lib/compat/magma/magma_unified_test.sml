(* libraries: test/unit rational math/algebra math/data math/nt math/realinf math/poly math/linalg sparse/exact math/group math/ncalg math/lie math/funfield math/modform compat/magma/group compat/magma/alg compat/magma/rep compat/magma/lie compat/magma/commalg compat/magma/fields compat/magma/geom compat/magma/arith compat/magma/discrete compat/magma *)
(* End-to-end unified acceptance suite for `lib/compat/magma` (`MagmaVal` and
   `Magma`) exercising the dynamic tagged value ADT, canonical Magma ASCII
   parser/formatter, and all 25 cross-domain polymorphic intrinsics across all
   nine domain facades inside a 16 MiB fixed-heap VM (`P9.M1`).

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure MagmaUnifiedTest =
struct
  structure V = MagmaVal
  structure M = Magma
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure FF = FiniteField

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int) : R.t = R.fromInt n
  fun qFrac (n : int, d : int) : R.t = R.make (z n, z d)

  fun zVec (xs : int list) : IntInf.int vector = Vector.fromList (List.map z xs)
  fun qVec (xs : int list) : R.t vector = Vector.fromList (List.map q xs)

  fun intMat (rows : int list list) : IntMat.t =
    IntMat.fromRows (Vector.fromList (List.map zVec rows))

  fun ratMat (rows : int list list) : RatMat.t =
    RatMat.fromRows (Vector.fromList (List.map qVec rows))

  fun ratPolyFromInts (cs : int list) : R.t PolyCtx.poly =
    PolyCtx.normalize (#ring RingCtx.ratFieldCtx) (Vector.fromList (List.map q cs))

  fun expectValEq (label : string, actual : V.t, expected : V.t) : unit =
    Expect.that
      (label ^ " (got " ^ V.format actual ^ ", expected " ^ V.format expected ^ ")",
       V.equal (actual, expected))

  fun expectIntVal (label : string, actual : V.t, expected : int) : unit =
    expectValEq (label, actual, V.MInt (z expected))

  fun expectBoolVal (label : string, actual : V.t, expected : bool) : unit =
    expectValEq (label, actual, V.MBool expected)

  fun expectStr (label : string, actual : string, expected : string) : unit =
    Expect.that
      (label ^ " (got " ^ actual ^ ", expected " ^ expected ^ ")",
       actual = expected)

  fun expectDomainError (label : string, thunk : unit -> 'a) : unit =
    let
      val caught =
        (ignore (thunk ()); false)
        handle MathError.Error {kind = MathError.Domain, ...} => true
    in
      Expect.that (label ^ " raises MathError.Domain", caught)
    end

  val ctx : V.ctx = V.strict16MiBCtx

  (* ---- 1. Context, dynamic value equality, ASCII formatter & parser ---- *)

  fun testCtxParserFormatter () =
    let
      val c1 = V.withPrec (V.withSeed (V.defaultCtx, Word64.fromInt 77), 96)
      val c2 = V.withBudget (V.withRandMode (V.withTables (c1, MathData.defaultConfig),
        MathError.MonteCarlo {errorBound = qFrac (1, 1000)}), MathBudget.strict16MiB)
      val () = Expect.that ("withPrec updates prec", #prec c2 = 96)
      val () = expectDomainError ("withPrec <= 0", fn () => V.withPrec (ctx, 0))

      val () = expectStr ("typeName MInt", V.typeName (V.MInt (z 5)), "RngIntElt")
      val () = expectStr ("typeName MRat", V.typeName (V.MRat (qFrac (1, 2))), "FldRatElt")
      val () = expectStr ("typeName MBool", V.typeName (V.MBool true), "BoolElt")
      val () = expectStr ("typeName MString", V.typeName (V.MString "x"), "MonStgElt")
      val () = expectStr ("typeName MList", V.typeName (V.MList []), "SeqEnum")
      val () = expectStr ("typeName MTuple", V.typeName (V.MTuple []), "Tup")
      val () = expectStr ("typeName MSet", V.typeName (V.MSet []), "SetEnum")
      val () = expectStr ("typeName MMap", V.typeName (V.MMap (fn x => x)), "Map")

      val () = expectStr ("format neg int", V.format (V.MInt (z ~42)), "-42")
      val () = expectStr ("format rat", V.format (V.MRat (qFrac (~3, 4))), "-3/4")
      val () = expectStr ("format bool true", V.format (V.MBool true), "true")
      val () = expectStr ("format bool false", V.format (V.MBool false), "false")
      val () = expectStr ("format escaped str", V.format (V.MString "a\"b\\c\n"), "\"a\\\"b\\\\c\\n\"")
      val () = expectStr ("format list", V.format (V.MList [V.MInt (z 1), V.MInt (z 2)]), "[ 1, 2 ]")
      val () = expectStr ("format empty list", V.format (V.MList []), "[]")
      val () = expectStr ("format tuple", V.format (V.MTuple [V.MInt (z 1), V.MRat (qFrac (1, 2))]), "<1, 1/2>")
      val () = expectStr ("format set", V.format (V.MSet [V.MBool true, V.MInt (z 3)]), "{ true, 3 }")

      (* Equal semantics including int/rat coherence and order-independent sets *)
      val () = expectValEq ("MInt 2 = MRat 2/1", V.MInt (z 2), V.MRat (q 2))
      val () = expectValEq ("MSet order independent",
        V.MSet [V.MInt (z 1), V.MInt (z 2)],
        V.MSet [V.MInt (z 2), V.MInt (z 1), V.MInt (z 2)])
      val () = Expect.that ("MMap never equal",
        not (V.equal (V.MMap (fn x => x), V.MMap (fn x => x))))

      (* Round-trip parseLiteral <-> format *)
      val sample = "[ <1, \"hi\\nmagma\">, { true, -3/4, false }, [], <>, {} ]"
      val parsed = V.parseLiteral sample
      val expected =
        V.MList [
          V.MTuple [V.MInt (z 1), V.MString "hi\nmagma"],
          V.MSet [V.MBool true, V.MRat (qFrac (~3, 4)), V.MBool false],
          V.MList [],
          V.MTuple [],
          V.MSet []
        ]
      val () = expectValEq ("parseLiteral nested", parsed, expected)
      val () = expectStr ("format(parseLiteral) canonical", V.format parsed, sample)
      val () = expectValEq ("parseLiteral reduces rational", V.parseLiteral " -6 / 4 ", V.MRat (qFrac (~3, 2)))
      val () = expectValEq ("parseLiteral signed positive", V.parseLiteral "+123456789012345678901",
        V.MInt (valOf (IntInf.fromString "123456789012345678901")))

      (* Malformed literal rejection *)
      val () = expectDomainError ("parse empty", fn () => V.parseLiteral "   ")
      val () = expectDomainError ("parse zero denom", fn () => V.parseLiteral "5/0")
      val () = expectDomainError ("parse unclosed list", fn () => V.parseLiteral "[1, 2")
      val () = expectDomainError ("parse trailing comma", fn () => V.parseLiteral "[1, ]")
      val () = expectDomainError ("parse bad bool prefix", fn () => V.parseLiteral "truefoo")
      val () = expectDomainError ("parse trailing token", fn () => V.parseLiteral "1 2")
      val () = expectDomainError ("parse unterminated string", fn () => V.parseLiteral "\"abc")
      val () = expectDomainError ("parse bad escape", fn () => V.parseLiteral "\"\\q\"")
    in
      ()
    end

  (* ---- 2. Groups, Algebras, and Representations (compat/magma/{group,alg,rep}) ---- *)

  fun testGroupsAlgRep () =
    let
      val gBdg = GroupBudget.strict16MiB
      val s4 = MagmaGrpPerm.SymmetricGroup 4
      val s3 = MagmaGrpPerm.SymmetricGroup 3
      val d3 = MagmaGrpPerm.DihedralGroup 3
      val c6 = MagmaGrpPerm.CyclicGroup 6
      val p123 = Perm.fromCycles (4, [[1, 2, 3]])
      val v4 = MagmaGrpPerm.PermutationGroup gBdg
        (4, [Perm.fromCycles (4, [[1, 2], [3, 4]]), Perm.fromCycles (4, [[1, 3], [2, 4]])])

      val () = expectIntVal ("Order(S4)", M.Order (ctx, V.MPermGrp s4), 24)
      val () = expectIntVal ("Order((1,2,3))", M.Order (ctx, V.MPerm p123), 3)
      val () = expectIntVal ("Order(MList)", M.Order (ctx, V.MList [V.MInt (z 1), V.MInt (z 2), V.MInt (z 3)]), 3)
      val () = expectIntVal ("Order(MSet dedup)", M.Order (ctx, V.MSet [V.MInt (z 1), V.MInt (z 1), V.MInt (z 2)]), 2)

      (* Quotient S4 / V4 ~= S3 *)
      val qS4 = M.Quotient (ctx, V.MPermGrp s4, V.MPermGrp v4)
      val () = expectIntVal ("Order(S4 / V4)", M.Order (ctx, qS4), 6)
      val () = expectBoolVal ("S4/V4 ~= S3", M.IsIsomorphic (ctx, qS4, V.MPermGrp s3), true)
      val () = expectBoolVal ("S3 ~= D3", M.IsIsomorphic (ctx, V.MPermGrp s3, V.MPermGrp d3), true)
      val () = expectBoolVal ("S3 ~/= C6", M.IsIsomorphic (ctx, V.MPermGrp s3, V.MPermGrp c6), false)

      (* Substructure, Image, Generators, AutomorphismGroup *)
      val subC3 = M.Substructure (ctx, V.MPermGrp s4, V.MList [V.MPerm p123])
      val () = expectIntVal ("Order(<(1,2,3)>)", M.Order (ctx, subC3), 3)
      val () = expectIntVal ("Image((1,2,3), 1)", M.Image (ctx, V.MPerm p123, V.MInt (z 1)), 2)
      val () = expectValEq ("Image(C3, 1) orbit", M.Image (ctx, subC3, V.MInt (z 1)),
        V.MList [V.MInt (z 1), V.MInt (z 2), V.MInt (z 3)])
      val autS3 = M.AutomorphismGroup (ctx, V.MPermGrp s3)
      val () = expectIntVal ("Order(Aut(S3))", M.Order (ctx, autS3), 6)
      val () = Expect.that ("Generators(S4) non-empty",
        case M.Generators (ctx, V.MPermGrp s4) of V.MList (_ :: _) => true | _ => false)

      (* Finite-field matrix group GL(2, F_2) of order 6 *)
      val f2 = MagmaRing.GF (z 2, 1)
      val f2Ctx = MagmaRing.FiniteFieldContext f2
      val z0 = FF.zero f2
      val z1 = FF.one f2
      val m1 : FF.elt MatCtx.mat = Vector.fromList [Vector.fromList [z0, z1], Vector.fromList [z1, z0]]
      val m2 : FF.elt MatCtx.mat = Vector.fromList [Vector.fromList [z1, z1], Vector.fromList [z0, z1]]
      val (gl2, _) = MagmaGrpMatFF.MatrixGroupFF gBdg f2Ctx MathError.LasVegas (2, [m1, m2], #rng ctx)
      val () = expectIntVal ("Order(GL(2,2))", M.Order (ctx, V.MMatGrp gl2), 6)
      val () = Expect.that ("Generators(GL(2,2)) count 2",
        case M.Generators (ctx, V.MMatGrp gl2) of V.MList xs => List.length xs = 2 | _ => false)

      (* PC group, FP group, Abelian group *)
      val (pcS3, _) = MagmaGrpPC.PCGroup gBdg s3
      val () = expectIntVal ("Order(PC(S3))", M.Order (ctx, V.MPcGrp pcS3), 6)
      val () = expectBoolVal ("PC(S3) ~= PC(S3)", M.IsIsomorphic (ctx, V.MPcGrp pcS3, V.MPcGrp pcS3), true)
      val fpS3 = MagmaGrpFP.FromRelators (2,
        [Vector.fromList [1, 1], Vector.fromList [2, 2, 2], Vector.fromList [1, 2, 1, 2]])
      val () = expectIntVal ("Order(FP(S3))", M.Order (ctx, V.MFpGrp fpS3), 6)
      val abFin = MagmaGrpAb.AbelianGroup [z 2, z 6]
      val abFree = MagmaGrpAb.FreeAbelianGroup 2
      val () = expectIntVal ("Order(C2 x C6)", M.Order (ctx, V.MAbelGrp abFin), 12)
      val () = expectIntVal ("Rank(Z^2)", M.Rank (ctx, V.MAbelGrp abFree), 2)

      (* Structure-constant algebra Q[x]/(x^2 - 2) *)
      val qCtx = MagmaRing.Rationals ()
      val alg = MagmaAlgCon.AlgebraSparse NcalgBudget.strict16MiB
        (qCtx, 2, [(0, 0, 0, q 1), (0, 1, 1, q 1), (1, 0, 1, q 1), (1, 1, 0, q 2)])
      val () = expectIntVal ("Dimension(AlgCon)", M.Dimension (ctx, V.MAlgQ alg), 2)
      val elemAlpha = V.MList [V.MRat (q 0), V.MRat (q 1)]
      val expectX2m2 = V.MRatPoly (ratPolyFromInts [~2, 0, 1])
      val () = expectValEq ("MinPoly(alpha in Q[sqrt2])",
        M.MinimalPolynomial (ctx, V.MTuple [V.MAlgQ alg, elemAlpha]), expectX2m2)
      val () = expectValEq ("CharPoly(alpha in Q[sqrt2])",
        M.CharacteristicPolynomial (ctx, V.MTuple [V.MAlgQ alg, elemAlpha]), expectX2m2)

      (* Ordinary character table of S3 *)
      val chtr = MagmaChtr.CharacterTablePerm NcalgBudget.strict16MiB (MagmaGrpPerm.Generators s3)
      val () = expectIntVal ("Order(CharTable(S3))", M.Order (ctx, V.MCharTable chtr), 6)
      val () = Expect.that ("Kernel(triv char of S3) has 3 classes",
        case M.Kernel (ctx, V.MTuple [V.MCharTable chtr, V.MInt (z 0)]) of
          V.MList xs => List.length xs = 3
        | _ => false)
    in
      ()
    end

  (* ---- 3. Lie Theory, Commutative Algebra, and Fields (compat/magma/{lie,commalg,fields}) ---- *)

  fun testLieCommAlgFields () =
    let
      val lBdg = LieBudget.strict16MiB
      val qCtx = MagmaRing.Rationals ()

      (* Lie: RootDatum, CoxeterGroup, LieAlg *)
      val rdA2 = MagmaRootDtm.RootDatum lBdg ("A2", RootDatum.SC)
      val () = expectIntVal ("Rank(RootDatum A2)", M.Rank (ctx, V.MRootDatum rdA2), 2)
      val () = expectIntVal ("Dimension(RootDatum A2)", M.Dimension (ctx, V.MRootDatum rdA2), 2)
      val () = expectBoolVal ("IsIsomorphic(A2, A2)", M.IsIsomorphic (ctx, V.MRootDatum rdA2, V.MRootDatum rdA2), true)
      val () = Expect.that ("Roots(A2) is 2x2 IntMat",
        case M.Roots (ctx, V.MRootDatum rdA2) of V.MIntMat m => IntMat.rows m = 2 | _ => false)

      val coxA3 = MagmaGrpCox.CoxeterGroup lBdg "A3"
      val () = expectIntVal ("Order(Coxeter A3)", M.Order (ctx, V.MCoxeterGrp coxA3), 24)
      val () = expectIntVal ("Rank(Coxeter A3)", M.Rank (ctx, V.MCoxeterGrp coxA3), 3)

      val sl2 = MagmaAlgLie.SpecialLinearLieAlgebra lBdg (qCtx, 2)
      val () = expectIntVal ("Dimension(sl_2)", M.Dimension (ctx, V.MLieAlgQ sl2), 3)
      val subCartan = M.Substructure (ctx, V.MLieAlgQ sl2,
        V.MList [V.MList [V.MRat (q 1), V.MRat (q 0), V.MRat (q 0)]])
      val () = expectIntVal ("Dimension(Cartan subalg)", M.Dimension (ctx, subCartan), 1)
      val quotZero = M.Quotient (ctx, V.MLieAlgQ sl2, V.MList [])
      val () = expectIntVal ("Dimension(sl_2 / 0)", M.Dimension (ctx, quotZero), 3)

      (* CommAlg: Ideal, Factorization, Roots, Discriminant, Evaluate *)
      val pRing = MagmaRngMPol.PolynomialRing (qCtx, Vector.fromList ["x", "y"])
      val vx = MagmaRngMPol.Name (pRing, 0)
      val vy = MagmaRngMPol.Name (pRing, 1)
      val rCtx = #ring qCtx
      val f1 = MPoly.sub rCtx (MPoly.mul rCtx (vx, vx), MPoly.const rCtx (MPoly.spec vx, q 1))
      val f2 = MPoly.sub rCtx (vy, vx)
      val f1m = MPoly.sub rCtx (vx, MPoly.const rCtx (MPoly.spec vx, q 1))
      val id1 = M.Ideal (ctx, V.MList [V.MMPolyQ f1, V.MMPolyQ f2])
      val id2 = M.Ideal (ctx, V.MMPolyQ f1m)
      val () = expectIntVal ("Dimension(<x^2-1, y-x>)", M.Dimension (ctx, id1), 0)
      val () = Expect.that ("Basis(<x^2-1, y-x>) has 2 polys",
        case M.Basis (ctx, id1) of V.MList xs => List.length xs = 2 | _ => false)
      val colonId = M.Quotient (ctx, id1, id2)
      val () = expectIntVal ("Dimension((<x^2-1,y-x>:<x-1>))", M.Dimension (ctx, colonId), 0)
      val () = expectValEq ("Evaluate(x^2-1 at [3,0])",
        M.Evaluate (ctx, V.MMPolyQ f1, V.MList [V.MRat (q 3), V.MRat (q 0)]), V.MRat (q 8))

      val () = expectValEq ("Factorization(360)",
        M.Factorization (ctx, V.MInt (z 360)),
        V.parseLiteral "[ <2, 3>, <3, 2>, <5, 1> ]")
      val pZ = IntPoly.fromCoeffs (zVec [~1, 0, 1]) (* x^2 - 1 *)
      val pQ = PolyCtx.normalize rCtx (Vector.fromList [qFrac (~1, 4), q 0, q 1]) (* x^2 - 1/4 *)
      val () = Expect.that ("Factorization(x^2 - 1 in Z[x]) has 2 factors",
        case M.Factorization (ctx, V.MIntPoly pZ) of V.MList xs => List.length xs = 2 | _ => false)
      val () = Expect.that ("Factorization(x^2 - 1/4 in Q[x]) has 2 factors",
        case M.Factorization (ctx, V.MRatPoly pQ) of V.MList xs => List.length xs = 2 | _ => false)
      val () = Expect.that ("Factorization(x^2 - y^2 in Q[x,y]) has 2 factors",
        case M.Factorization (ctx, V.MMPolyQ (MPoly.sub rCtx (MPoly.mul rCtx (vx, vx), MPoly.mul rCtx (vy, vy)))) of
          V.MList xs => List.length xs = 2
        | _ => false)
      val () = expectValEq ("Roots(x^2 - 1 in Z)",
        M.Roots (ctx, V.MIntPoly pZ), V.parseLiteral "[ <-1, 1>, <1, 1> ]")
      val () = expectValEq ("Roots(x^2 - 1/4 in Q)",
        M.Roots (ctx, V.MRatPoly pQ), V.parseLiteral "[ <-1/2, 1>, <1/2, 1> ]")
      val () = expectIntVal ("Discriminant(x^2 - 1)", M.Discriminant (ctx, V.MIntPoly pZ), 4)
      val () = expectValEq ("Discriminant(x^2 - 1/4)", M.Discriminant (ctx, V.MRatPoly pQ), V.MRat (q 1))
      val () = expectIntVal ("Evaluate(x^2 - 1 at 5)", M.Evaluate (ctx, V.MIntPoly pZ, V.MInt (z 5)), 24)
      val () = expectValEq ("Evaluate(x^2 - 1/4 at 1/2)",
        M.Evaluate (ctx, V.MRatPoly pQ, V.MRat (qFrac (1, 2))), V.MRat (q 0))
      val () = expectIntVal ("Evaluate(MMap square, 7)",
        M.Evaluate (ctx, V.MMap (fn V.MInt n => V.MInt (IntInf.* (n, n)) | x => x), V.MInt (z 7)), 49)
      val () = expectValEq ("Image(MMap +1, [1,2])",
        M.Image (ctx, V.MMap (fn V.MInt n => V.MInt (IntInf.+ (n, z 1)) | x => x), V.parseLiteral "[ 1, 2 ]"),
        V.parseLiteral "[ 2, 3 ]")
      val () = expectIntVal ("Quotient(15, 3)", M.Quotient (ctx, V.MInt (z 15), V.MInt (z 3)), 5)
      val () = expectValEq ("Divisor(12)", M.Divisor (ctx, V.MInt (z 12)), V.parseLiteral "[ 1, 2, 3, 4, 6, 12 ]")

      (* Fields: NumberField, FiniteField, GaloisRing, AlgFunField *)
      val k = MagmaFldNum.NumberField (IntPoly.fromCoeffs (zVec [~2, 0, 1])) (* Q(sqrt 2) *)
      val theta = MagmaFldNum.Generator k
      val onePlusTheta = MagmaFldNum.Add (k, MagmaFldNum.FromPoly (k, RatPoly.one), theta)
      val () = expectIntVal ("Dimension(Q(sqrt 2))", M.Dimension (ctx, V.MNumField k), 2)
      val () = expectIntVal ("Discriminant(Q(sqrt 2))", M.Discriminant (ctx, V.MNumField k), 8)
      val () = expectValEq ("Norm(1 + sqrt 2)", M.Norm (ctx, V.MNumFieldElt (k, onePlusTheta)), V.MRat (q ~1))
      val () = expectValEq ("Trace(1 + sqrt 2)", M.Trace (ctx, V.MNumFieldElt (k, onePlusTheta)), V.MRat (q 2))
      val () = expectValEq ("MinPoly(1 + sqrt 2)",
        M.MinimalPolynomial (ctx, V.MNumFieldElt (k, onePlusTheta)),
        V.MRatPoly (ratPolyFromInts [~1, ~2, 1])) (* x^2 - 2x - 1 *)
      val () = expectBoolVal ("IsIsomorphic(Q(sqrt 2), Q(sqrt 2))",
        M.IsIsomorphic (ctx, V.MNumField k, V.MNumField k), true)

      val f8 = MagmaRing.GF (z 2, 3)
      val w8 = MagmaRing.PrimitiveElement f8
      val () = expectIntVal ("Order(prim elt of GF(8))", M.Order (ctx, V.MFinField (f8, w8)), 7)
      val () = expectIntVal ("Norm(prim elt of GF(8))", M.Norm (ctx, V.MFinField (f8, w8)), 1)

      val gr = MagmaRngGal.GaloisRing (z 2, 2, 2) (* GR(4, 2) of order 16 *)
      val grGen = MagmaRngGal.Generator gr
      val () = expectIntVal ("Order(GR(4, 2))", M.Order (ctx, V.MGaloisRing (gr, grGen)), 16)
      val () = Expect.that ("Trace(GR(4, 2)) is MInt",
        case M.Trace (ctx, V.MGaloisRing (gr, grGen)) of V.MInt _ => true | _ => false)

      (* Function field Q(x)[y]/(y^2 - x) *)
      val qxCtx = RatFunc.fieldCtx qCtx
      val rfZero = #zero (#ring qxCtx)
      val rfOne = #one (#ring qxCtx)
      val rfX = RatFunc.make qCtx (ratPolyFromInts [0, 1], ratPolyFromInts [1])
      val rfNegX = #neg (#ring qxCtx) rfX
      val defFunPoly = Vector.fromList [rfNegX, rfZero, rfOne]
      val ff = MagmaFldFunG.FunctionFieldRat
        (FunFieldBudget.strict16MiB, defFunPoly, {xName = "x", yName = "y"})
      val () = expectIntVal ("Dimension(Q(x)[y]/(y^2-x))", M.Dimension (ctx, V.MFunFieldQ ff), 2)
      val canDiv = M.Divisor (ctx, V.MFunFieldQ ff)
      val () = expectIntVal ("Dimension(CanonicalDivisor of genus 0)", M.Dimension (ctx, canDiv), 0)
    in
      ()
    end

  (* ---- 4. Geometry, Arithmetic/Modular, and Discrete/Coding (compat/magma/{geom,arith,discrete}) ---- *)

  fun testGeomArithDiscrete () =
    let
      val qCtx = MagmaRing.Rationals ()
      val rCtx = #ring qCtx

      (* Geom: Polytope and Scheme *)
      val simp2 = MagmaPolyhedra.StandardSimplex 2
      val () = expectIntVal ("Dimension(2-simplex)", M.Dimension (ctx, V.MPolytope simp2), 2)
      val () = expectIntVal ("Order(Points(2-simplex))",
        M.Order (ctx, M.Points (ctx, V.MPolytope simp2)), 3)

      val amb2 = MagmaScheme.AffineSpace (qCtx, Vector.fromList ["x", "y"])
      val pRing = MagmaRngMPol.PolynomialRing (qCtx, Vector.fromList ["x", "y"])
      val vx = MagmaRngMPol.Name (pRing, 0)
      val vy = MagmaRngMPol.Name (pRing, 1)
      val lineEq = MPoly.sub rCtx (vx, vy)
      val schLine = MagmaScheme.Scheme (amb2, [lineEq])
      val () = expectIntVal ("Dimension(line in A^2)", M.Dimension (ctx, V.MSchemeQ schLine), 1)
      val ptEq1 = MPoly.sub rCtx (vx, MPoly.const rCtx (MPoly.spec vx, q 1))
      val ptEq2 = MPoly.sub rCtx (vy, MPoly.const rCtx (MPoly.spec vy, q 2))
      val schPt = MagmaScheme.Scheme (amb2, [ptEq1, ptEq2])
      val () = expectValEq ("Points({x=1, y=2})",
        M.Points (ctx, V.MTuple [V.MSchemeQ schPt, V.MInt (z 3)]),
        V.MList [V.MList [V.MRat (q 1), V.MRat (q 2)]])

      (* Arith: Elliptic curve 37a1, Hyperelliptic curve, ModForm, BrandtMod, LFun *)
      val e37 = MagmaCrvEllQNF.EllipticCurveQ {
        model = MagmaCrvEll.EllipticCurve (q 0, q 0, q 1, q ~1, q 0),
        prec = 48
      }
      val () = expectValEq ("Discriminant(37a1)", M.Discriminant (ctx, V.MEllCurveQ e37), V.MInt (z 37))
      val () = expectBoolVal ("IsIsomorphic(37a1, 37a1)",
        M.IsIsomorphic (ctx, V.MEllCurveQ e37, V.MEllCurveQ e37), true)
      val () = Expect.that ("Points(37a1) contains (0, 0)",
        case M.Points (ctx, V.MTuple [V.MEllCurveQ e37, V.MInt (z 2)]) of
          V.MList pts => List.exists (fn pt => V.equal (pt, V.MTuple [V.MRat (q 0), V.MRat (q 0)])) pts
        | _ => false)
      val l37 = M.LSeries (ctx, V.MEllCurveQ e37)
      val () = expectIntVal ("Rank(37a1)", M.Rank (V.withPrec (ctx, 48), l37), 1)
      val () = Expect.that ("Evaluate(L(37a1), 2) nonzero finite complex ball",
        case M.Evaluate (V.withPrec (ctx, 48), l37, V.MInt (z 2)) of
          V.MComplex zVal => CB.isFinite zVal andalso not (CB.containsZero zVal)
        | _ => false)
      val () = expectStr ("LSeries(Q(sqrt 2)) typeName",
        V.typeName (M.LSeries (ctx, V.MNumField (MagmaFldNum.NumberField (IntPoly.fromCoeffs (zVec [~2, 0, 1]))))),
        "LSer")

      val hyp = MagmaCrvHyp.HyperellipticCurve (ratPolyFromInts [0, ~1, 0, 0, 0, 1], ratPolyFromInts [])
      val () = expectBoolVal ("IsIsomorphic(hyp, hyp)",
        M.IsIsomorphic (ctx, V.MHypCurveQ hyp, V.MHypCurveQ hyp), true)

      val trivG = ZnStar.init (z 1)
      val trivChi = ZnStar.conreyChar (trivG, z 1)
      val spDelta = MagmaModFrm.ModularForms
        ({level = 1, weight = q 12, nebentypus = (trivG, trivChi)}, ModForm.NewCuspidal)
      val () = expectIntVal ("Dimension(S_12(SL_2(Z)))", M.Dimension (ctx, V.MModForm spDelta), 1)
      val () = expectValEq ("HeckeOperator(S_12, 2) = [[-24]]",
        M.HeckeOperator (ctx, V.MModForm spDelta, z 2),
        V.MRatMat (ratMat [[~24]]))
      val lDelta = M.LSeries (ctx, V.MModForm spDelta)
      val () = expectStr ("LSeries(S_12) typeName", V.typeName lDelta, "LSer")

      val bm11 = MagmaModBrdt.BrandtModule {disc = z 11, level = z 1, weight = 2}
      val () = expectIntVal ("Dimension(Brandt(11, 1, 2))", M.Dimension (ctx, V.MBrandtMod bm11), 2)
      val () = expectIntVal ("Discriminant(Brandt(11, 1, 2))", M.Discriminant (ctx, V.MBrandtMod bm11), 11)
      val t2Bm = M.HeckeOperator (ctx, V.MBrandtMod bm11, z 2)
      val () = expectValEq ("Trace(HeckeOperator(Brandt(11,1,2), 2)) = 1",
        M.Trace (ctx, t2Bm), V.MRat (q 1))

      (* Discrete: IntMat, RatMat, SparseMat, Lattice, Code, Graph, Tableau *)
      val mZ = intMat [[2, 1], [1, 3]]
      val mQ = ratMat [[1, 2], [2, 4]]
      val smQ = MagmaSMat.FromRatMat mQ
      val () = expectIntVal ("Rank(mZ)", M.Rank (ctx, V.MIntMat mZ), 2)
      val () = expectIntVal ("Trace(mZ)", M.Trace (ctx, V.MIntMat mZ), 5)
      val () = expectIntVal ("Rank(mQ)", M.Rank (ctx, V.MRatMat mQ), 1)
      val () = expectIntVal ("Rank(smQ)", M.Rank (ctx, V.MSMatQ smQ), 1)
      val () = Expect.that ("Kernel(mQ) has 1 row",
        case M.Kernel (ctx, V.MRatMat mQ) of V.MRatMat k => RatMat.rows k = 1 | _ => false)
      val () = Expect.that ("Kernel(smQ) has 1 row",
        case M.Kernel (ctx, V.MSMatQ smQ) of V.MSMatQ k => SparseExactCore.rows k = 1 | _ => false)
      val () = expectValEq ("CharPoly([[2,1],[1,3]]) = x^2 - 5x + 5",
        M.CharacteristicPolynomial (ctx, V.MIntMat mZ),
        V.MIntPoly (IntPoly.fromCoeffs (zVec [5, ~5, 1])))
      val () = expectValEq ("Image([[2,1],[1,3]], [1,2]) = [4, 7]",
        M.Image (ctx, V.MIntMat mZ, V.MList [V.MInt (z 1), V.MInt (z 2)]),
        V.MList [V.MInt (z 4), V.MInt (z 7)])

      val latA2 = MagmaLat.RootLattice (LatticeExt.RootA 2)
      val latZ2 = MagmaLat.StandardLattice 2
      val () = expectIntVal ("Rank(A2)", M.Rank (ctx, V.MLat latA2), 2)
      val () = expectIntVal ("Dimension(A2)", M.Dimension (ctx, V.MLat latA2), 2)
      val () = expectValEq ("Discriminant(A2) = 3", M.Discriminant (ctx, V.MLat latA2), V.MRat (q 3))
      val () = expectBoolVal ("IsIsomorphic(A2, A2)", M.IsIsomorphic (ctx, V.MLat latA2, V.MLat latA2), true)
      val () = expectBoolVal ("IsIsomorphic(A2, Z^2)", M.IsIsomorphic (ctx, V.MLat latA2, V.MLat latZ2), false)
      val () = Expect.that ("Order(Aut(A2)) = 12",
        case M.AutomorphismGroup (ctx, V.MLat latA2) of
          V.MTuple [V.MInt ord, _] => ord = z 12
        | _ => false)

      val f2 = MagmaRing.GF (z 2, 1)
      val ham7 = MagmaCodeFld.HammingCode (f2, 3)
      val () = expectIntVal ("Order(Hamming(7,4))", M.Order (ctx, V.MCode ham7), 16)
      val () = expectIntVal ("Dimension(Hamming(7,4))", M.Dimension (ctx, V.MCode ham7), 4)
      val () = expectIntVal ("Dimension(Kernel(Hamming(7,4)))",
        M.Dimension (ctx, M.Kernel (ctx, V.MCode ham7)), 3)
      val () = expectValEq ("WeightDistribution(Hamming(7,4))",
        M.WeightDistribution (ctx, V.MCode ham7),
        V.parseLiteral "[ <0, 1>, <3, 7>, <4, 7>, <7, 1> ]")
      val () = expectIntVal ("Order(Aut(Hamming(7,4)))",
        M.Order (ctx, M.AutomorphismGroup (ctx, V.MCode ham7)), 168)
      val () = expectBoolVal ("IsIsomorphic(Hamming, Hamming)",
        M.IsIsomorphic (ctx, V.MCode ham7, V.MCode ham7), true)
      val () = Expect.that ("Image(Hamming, [1,0,0,0]) has length 7",
        case M.Image (ctx, V.MCode ham7, V.parseLiteral "[ 1, 0, 0, 0 ]") of
          V.MList xs => List.length xs = 7
        | _ => false)

      val k4 = MagmaGraph.CompleteGraph 4
      val c4 = MagmaGraph.PolygonGraph 4
      val () = expectIntVal ("Order(K4)", M.Order (ctx, V.MGraph k4), 4)
      val () = expectIntVal ("Order(Aut(K4))", M.Order (ctx, M.AutomorphismGroup (ctx, V.MGraph k4)), 24)
      val () = expectIntVal ("Order(Aut(C4))", M.Order (ctx, M.AutomorphismGroup (ctx, V.MGraph c4)), 8)
      val () = expectBoolVal ("IsIsomorphic(K4, C4)", M.IsIsomorphic (ctx, V.MGraph k4, V.MGraph c4), false)
      val () = expectBoolVal ("IsIsomorphic(C4, C4)", M.IsIsomorphic (ctx, V.MGraph c4, V.MGraph c4), true)
      val () = expectValEq ("CharPoly(K4) = x^4 - 6x^2 - 8x - 3",
        M.CharacteristicPolynomial (ctx, V.MGraph k4),
        V.MIntPoly (IntPoly.fromCoeffs (zVec [~3, ~8, ~6, 0, 1])))

      val tab = MagmaTableau.Tableau [[1, 2], [3]]
      val () = expectIntVal ("Order(Tableau)", M.Order (ctx, V.MTableau tab), 3)
      val () = expectStr ("typeName(Tableau)", V.typeName (V.MTableau tab), "Tbl")
    in
      ()
    end

  (* ---- 5. Clean Domain errors on unsupported tag combinations ---- *)

  fun testDomainErrors () =
    let
      val () = expectDomainError ("Order(MString)", fn () => M.Order (ctx, V.MString "abc"))
      val () = expectDomainError ("Dimension(MBool)", fn () => M.Dimension (ctx, V.MBool true))
      val () = expectDomainError ("Rank(MString)", fn () => M.Rank (ctx, V.MString "x"))
      val () = expectDomainError ("WeightDistribution(MInt)", fn () => M.WeightDistribution (ctx, V.MInt (z 5)))
      val () = expectDomainError ("HeckeOperator(MBool)", fn () => M.HeckeOperator (ctx, V.MBool false, z 2))
      val () = expectDomainError ("IsIsomorphic(MInt, MInt)", fn () => M.IsIsomorphic (ctx, V.MInt (z 1), V.MInt (z 2)))
      val () = expectDomainError ("LSeries(MString)", fn () => M.LSeries (ctx, V.MString "bad"))
      val () = expectDomainError ("Points(MInt)", fn () => M.Points (ctx, V.MInt (z 3)))
      val () = expectDomainError ("Ideal([])", fn () => M.Ideal (ctx, V.MList []))
      val () = expectDomainError ("Factorization(MBool)", fn () => M.Factorization (ctx, V.MBool true))
    in
      ()
    end

  val tests =
    Test.describe "compat/magma"
      [Test.it "ctx-parser-formatter" testCtxParserFormatter,
       Test.it "groups-alg-rep" testGroupsAlgRep,
       Test.it "lie-commalg-fields" testLieCommAlgFields,
       Test.it "geom-arith-discrete" testGeomArithDiscrete,
       Test.it "domain-errors" testDomainErrors]
end

structure MagmaUnifiedTestMain =
  Main (struct val name = "compat/magma" val tests = MagmaUnifiedTest.tests end)
val () = MagmaUnifiedTestMain.main ()
