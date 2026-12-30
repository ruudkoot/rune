(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/linalg math/group math/ncalg math/rep math/lie *)
(* Pillar 3 Milestone P3.M5c: ReductiveGroup (H76 / Magma V2.29) and unified
   Lie architecture & cross-conversions (H104) comprehensive acceptance,
   inner/outer Galois forms, quaternion algebras, unitary outer forms,
   tangent Lie algebra classification, matrix membership, and 16 MiB
   fixed-heap test suite. *)

structure ReductiveLieTest =
struct
  structure E = MathError
  structure Q = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure AG = AbelianGroup
  structure PS = PolarSpace
  structure RG = ReductiveGroup
  structure L = Lie

  val bdg = LieBudget.strict16MiB
  val qCtx = RC.ratFieldCtx

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  val z2 = IntInf.fromInt 2
  val z3 = IntInf.fromInt 3
  val z5 = IntInf.fromInt 5
  val z7 = IntInf.fromInt 7
  fun zi n = IntInf.fromInt n
  fun qInt n = Q.fromInt n
  fun qFrac (a, b) = Q.make (zi a, zi b)

  fun expectMathError (label : string, expected : E.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn E.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun expectInt (label : string, actual : int, expected : int) : unit =
    Expect.that (label ^ " (got " ^ Int.toString actual ^ ", expected " ^ Int.toString expected ^ ")",
                 actual = expected)

  fun expectIntInf (label : string, actual : IntInf.int, expected : IntInf.int) : unit =
    Expect.that (label ^ " (got " ^ IntInf.toString actual ^ ", expected " ^ IntInf.toString expected ^ ")",
                 actual = expected)

  fun expectStr (label : string, actual : string, expected : string) : unit =
    Expect.that (label ^ " (got \"" ^ actual ^ "\", expected \"" ^ expected ^ "\")",
                 actual = expected)

  fun matOf (rows : 'a list list) : 'a MatCtx.mat =
    Vector.fromList (List.map Vector.fromList rows)

  fun qMat (rows : int list list) : Q.t MatCtx.mat =
    matOf (List.map (List.map qInt) rows)

  fun qRatMat (rows : int list list) : RatMat.t =
    RatMat.fromRows (qMat rows)

  fun ffMat (f : FF.field) (rows : int list list) : FF.elt MatCtx.mat =
    matOf (List.map (List.map (fn k => FF.ofInt (f, zi k))) rows)

  fun diagQMat (ds : int list) : Q.t MatCtx.mat =
    let
      val n = List.length ds
      val dv = Vector.fromList ds
    in
      Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then qInt (Vector.sub (dv, i)) else Q.zero))
    end

  fun idQMat (n : int) : Q.t MatCtx.mat =
    Vector.tabulate (n, fn i =>
      Vector.tabulate (n, fn j => if i = j then Q.one else Q.zero))

  fun hypPlaneQ () : Q.t MatCtx.mat = qMat [[0, 1], [1, 0]]

  fun matEq (ctx : 'k RC.field_ctx, a : 'k MatCtx.mat, b : 'k MatCtx.mat) : bool =
    let
      val eq = #equal (#ring ctx)
      val nr = Vector.length a
      fun chkR i =
        if i >= nr then true
        else
          let
            val ra = Vector.sub (a, i)
            val rb = Vector.sub (b, i)
            val nc = Vector.length ra
            fun chkC j =
              if j >= nc then true
              else if eq (Vector.sub (ra, j), Vector.sub (rb, j)) then chkC (j + 1)
              else false
          in
            nc = Vector.length rb andalso chkC 0 andalso chkR (i + 1)
          end
    in
      nr = Vector.length b andalso chkR 0
    end

  (* Verify all matrices in a torus pairwise commute and have the expected count *)
  fun verifyTorusCommutes (label : string, ctx : 'k RC.field_ctx, t : 'k RG.torus, expectedRank : int, expectedSplit : bool) : unit =
    let
      val r = #ring ctx
      val mats = #basisMatrices t
      val v = Vector.fromList mats
      val m = Vector.length v
      fun chkPairs (i, j) =
        if i >= m then true
        else if j >= m then chkPairs (i + 1, i + 2)
        else
          let
            val a = Vector.sub (v, i)
            val b = Vector.sub (v, j)
            val ab = MatCtx.mul r (a, b)
            val ba = MatCtx.mul r (b, a)
          in
            matEq (ctx, ab, ba) andalso chkPairs (i, j + 1)
          end
    in
      expectInt (label ^ ": torus rank", #rank t, expectedRank);
      expectInt (label ^ ": torus basis count", m, expectedRank);
      Expect.that (label ^ ": torus isSplit", #isSplit t = expectedSplit);
      Expect.that (label ^ ": torus matrices pairwise commute", chkPairs (0, 1))
    end

  (* Verify Lie algebra axioms, dimension match, and optional Cartan reductiveType match *)
  fun verifyLieAlgebra (label : string, g : 'k RG.t, checkReductiveType : bool) : 'k LieAlg.t =
    let
      val l = RG.lieAlgebra bdg g
      val ctx = RG.field g
      val () = Expect.that (label ^ ": LieStruct.isLieAlgebra",
        LieStruct.isLieAlgebra (ctx, LieAlg.structureConstants l))
      val () = expectInt (label ^ ": dim Lie(G) = dim G", LieAlg.dim l, RG.dimension g)
      val () =
        if checkReductiveType then
          let
            val rt = LieStruct.reductiveType bdg l
            val gCn = RG.cartanName bdg g
            val gSs = Cartan.canonicalizeName (List.filter (fn cp => #family cp <> Cartan.T) gCn)
            val gTor = List.foldl (fn (cp, acc) => if #family cp = Cartan.T then acc + #rank cp else acc) 0 gCn
            val rtSs = Cartan.canonicalizeName (#semisimple rt)
          in
            expectStr (label ^ ": LieStruct.reductiveType semisimple matches cartanName",
              Cartan.formatName rtSs, Cartan.formatName gSs);
            expectInt (label ^ ": LieStruct.reductiveType toralDim matches",
              #toralDim rt, gTor)
          end
        else ()
    in
      l
    end

  (* Build left-regular 4x4 matrix of q = x0 + x1*i + x2*j + x3*k in (a, b)_K *)
  fun quatLeftReg (ctx : 'k RC.field_ctx, a : 'k, b : 'k) (x0, x1, x2, x3) : 'k MatCtx.mat =
    let
      val r = #ring ctx
      val mulK = #mul r
      val negK = #neg r
      val ab = mulK (a, b)
    in
      Vector.fromList [
        Vector.fromList [x0, mulK (a, x1), mulK (b, x2), negK (mulK (ab, x3))],
        Vector.fromList [x1, x0, mulK (b, x3), negK (mulK (b, x2))],
        Vector.fromList [x2, negK (mulK (a, x3)), x0, mulK (a, x1)],
        Vector.fromList [x3, x2, negK x1, x0]
      ]
    end

  (* ---- Test 1: Classical Split Groups over Q, F_5, F_7 ---- *)

  fun testClassicalSplitGroups () =
    let
      val f5 = FF.init (z5, 1)
      val c5 = FF.fieldCtx f5
      val ff5 = FF.finiteFieldCtx f5
      val f7 = FF.init (z7, 1)
      val c7 = FF.fieldCtx f7
      val ff7 = FF.finiteFieldCtx f7

      (* GL_3(Q) *)
      val gl3 = RG.generalLinear (qCtx, 3)
      val () = Expect.that ("GL_3 family", RG.family gl3 = RG.GeneralLinear)
      val () = expectInt ("GL_3 degree", RG.degree gl3, 3)
      val () = expectInt ("GL_3 dim", RG.dimension gl3, 9)
      val () = expectInt ("GL_3 rank", RG.rank gl3, 3)
      val () = expectInt ("GL_3 ssRank", RG.semisimpleRank gl3, 2)
      val () = expectInt ("GL_3 relRank", RG.relativeRank gl3, 3)
      val () = Expect.that ("GL_3 connected/reductive/!ss/!simple/split/qs",
        RG.isConnected gl3 andalso RG.isReductive gl3 andalso not (RG.isSemisimple gl3)
        andalso not (RG.isSimple gl3) andalso RG.isSplit gl3 andalso RG.isQuasiSplit gl3
        andalso RG.formTwist gl3 = RG.SplitForm)
      val () = expectIntInf ("GL_3 |componentGroup| = 1", AG.order (RG.componentGroup gl3), z1)
      val () = expectStr ("GL_3 cartanName", Cartan.formatName (RG.cartanName bdg gl3), "A2 T1")
      val () = Expect.that ("GL_3 splittingField already split", #isAlreadySplit (RG.splittingField bdg gl3)
        andalso #degree (RG.splittingField bdg gl3) = 1)
      val () = verifyTorusCommutes ("GL_3 maxTorus", qCtx, RG.maximalTorus bdg gl3, 3, true)
      val () = verifyTorusCommutes ("GL_3 maxSplitTorus", qCtx, RG.maximalSplitTorus bdg gl3, 3, true)
      val () = expectInt ("GL_3 radicalTorus rank = 1", RG.rank (RG.radicalTorus gl3), 1)
      val () = Expect.that ("GL_3 derivedSubgroup is SL_3",
        RG.family (RG.derivedSubgroup bdg gl3) = RG.SpecialLinear andalso RG.dimension (RG.derivedSubgroup bdg gl3) = 8)
      val _ = verifyLieAlgebra ("GL_3(Q)", gl3, true)
      val () = Expect.that ("GL_3 toGroupOfLieTypeOpt = SOME", Option.isSome (RG.toGroupOfLieTypeOpt bdg gl3))
      val () = Expect.that ("GL_3 isElement diag(2,3,5)", RG.isElement (gl3, diagQMat [2, 3, 5]))
      val () = Expect.that ("GL_3 rejects singular matrix", not (RG.isElement (gl3, diagQMat [2, 0, 5])))

      (* SL_3(Q) and SL_3(F_5) *)
      val sl3 = RG.specialLinear (qCtx, 3)
      val () = Expect.that ("SL_3 family", RG.family sl3 = RG.SpecialLinear)
      val () = expectInt ("SL_3 dim", RG.dimension sl3, 8)
      val () = expectInt ("SL_3 rank", RG.rank sl3, 2)
      val () = expectInt ("SL_3 ssRank", RG.semisimpleRank sl3, 2)
      val () = Expect.that ("SL_3 simple & semisimple", RG.isSemisimple sl3 andalso RG.isSimple sl3)
      val () = expectStr ("SL_3 cartanName", Cartan.formatName (RG.cartanName bdg sl3), "A2")
      val () = Expect.that ("SL_3 rootDatum SC", RootDatum.isSimplyConnected (RG.rootDatum bdg sl3))
      val () = verifyTorusCommutes ("SL_3 maxTorus", qCtx, RG.maximalTorus bdg sl3, 2, true)
      val _ = verifyLieAlgebra ("SL_3(Q)", sl3, true)
      val () = Expect.that ("SL_3 toGroupOfLieTypeOpt = SOME", Option.isSome (RG.toGroupOfLieTypeOpt bdg sl3))
      val sl3Good = qMat [[1, 2, 0], [0, 1, 3], [0, 0, 1]]
      val sl3Bad = diagQMat [2, 1, 1]
      val () = Expect.that ("SL_3 accepts det=1", RG.isElement (sl3, sl3Good))
      val () = Expect.that ("SL_3 rejects det=2", not (RG.isElement (sl3, sl3Bad)))

      val sl3F5 = RG.specialLinear (c5, 3)
      val _ = verifyLieAlgebra ("SL_3(F_5)", sl3F5, true)
      val () = Expect.that ("SL_3(F_5) accepts det=1",
        RG.isElement (sl3F5, ffMat f5 [[2, 0, 0], [0, 3, 0], [0, 0, 1]]))
      val () = Expect.that ("SL_3(F_5) rejects det=2",
        not (RG.isElement (sl3F5, ffMat f5 [[2, 0, 0], [0, 1, 0], [0, 0, 1]])))

      (* Sp_4(Q) and Sp_4(F_7) *)
      val sp4 = RG.symplectic (qCtx, 4)
      val () = Expect.that ("Sp_4 family", RG.family sp4 = RG.Symplectic)
      val () = expectInt ("Sp_4 degree", RG.degree sp4, 4)
      val () = expectInt ("Sp_4 dim", RG.dimension sp4, 10)
      val () = expectInt ("Sp_4 rank", RG.rank sp4, 2)
      val () = expectInt ("Sp_4 relRank", RG.relativeRank sp4, 2)
      val () = Expect.that ("Sp_4 simple & split", RG.isSimple sp4 andalso RG.isSplit sp4)
      val () = expectStr ("Sp_4 cartanName", Cartan.formatName (RG.cartanName bdg sp4), "C2")
      val () = Expect.that ("Sp_4 rootDatum SC", RootDatum.isSimplyConnected (RG.rootDatum bdg sp4))
      val () = verifyTorusCommutes ("Sp_4 maxTorus", qCtx, RG.maximalTorus bdg sp4, 2, true)
      val _ = verifyLieAlgebra ("Sp_4(Q)", sp4, true)
      val () = Expect.that ("Sp_4 toGroupOfLieTypeOpt = SOME", Option.isSome (RG.toGroupOfLieTypeOpt bdg sp4))
      val sp4Good = matOf [
        [qInt 2, Q.zero, Q.zero, Q.zero],
        [Q.zero, qInt 3, Q.zero, Q.zero],
        [Q.zero, Q.zero, qFrac (1, 2), Q.zero],
        [Q.zero, Q.zero, Q.zero, qFrac (1, 3)]
      ]
      val sp4Bad = diagQMat [2, 1, 2, 1]
      val () = Expect.that ("Sp_4 accepts symplectic torus element", RG.isElement (sp4, sp4Good))
      val () = Expect.that ("Sp_4 rejects non-symplectic element", not (RG.isElement (sp4, sp4Bad)))

      val sp4F7 = RG.symplectic (c7, 4)
      val _ = verifyLieAlgebra ("Sp_4(F_7)", sp4F7, true)

      (* Split SO_5(Q) via H (+) H (+) <1> *)
      val gSO5 = MatCtx.directSum (#ring qCtx) [hypPlaneQ (), hypPlaneQ (), qMat [[1]]]
      val psSO5 = PS.orthogonalRat (RatMat.fromRows gSO5)
      val so5 = RG.specialOrthogonal (qCtx, psSO5)
      val () = Expect.that ("SO_5 family", RG.family so5 = RG.SpecialOrthogonal)
      val () = expectInt ("SO_5 dim", RG.dimension so5, 10)
      val () = expectInt ("SO_5 rank", RG.rank so5, 2)
      val () = expectInt ("SO_5 relRank", RG.relativeRank so5, 2)
      val () = Expect.that ("SO_5 connected/simple/split",
        RG.isConnected so5 andalso RG.isSimple so5 andalso RG.isSplit so5)
      val () = expectStr ("SO_5 cartanName", Cartan.formatName (RG.cartanName bdg so5), "B2")
      val () = Expect.that ("SO_5 rootDatum Adjoint", RootDatum.isAdjoint (RG.rootDatum bdg so5))
      val () = verifyTorusCommutes ("SO_5 maxTorus", qCtx, RG.maximalTorus bdg so5, 2, true)
      val _ = verifyLieAlgebra ("SO_5(Q)", so5, true)
      val () = Expect.that ("SO_5 toGroupOfLieTypeOpt = SOME", Option.isSome (RG.toGroupOfLieTypeOpt bdg so5))

      (* Split SO_5(F_5) from identity form (always split over F_5!) *)
      val psSO5F5 = PS.orthogonalSymFinite (ff5, ffMat f5 [
        [1,0,0,0,0], [0,1,0,0,0], [0,0,1,0,0], [0,0,0,1,0], [0,0,0,0,1]
      ])
      val so5F5 = RG.specialOrthogonal (c5, psSO5F5)
      val () = expectInt ("SO_5(F_5) relRank = 2", RG.relativeRank so5F5, 2)
      val () = Expect.that ("SO_5(F_5) isSplit", RG.isSplit so5F5)
      val _ = verifyLieAlgebra ("SO_5(F_5)", so5F5, true)

      (* Split SO_6(Q) via H (+) H (+) H *)
      val gSO6 = MatCtx.directSum (#ring qCtx) [hypPlaneQ (), hypPlaneQ (), hypPlaneQ ()]
      val psSO6 = PS.orthogonalRat (RatMat.fromRows gSO6)
      val so6 = RG.specialOrthogonal (qCtx, psSO6)
      val () = expectInt ("SO_6 dim", RG.dimension so6, 15)
      val () = expectInt ("SO_6 rank", RG.rank so6, 3)
      val () = expectInt ("SO_6 relRank", RG.relativeRank so6, 3)
      val () = Expect.that ("SO_6 simple & split", RG.isSimple so6 andalso RG.isSplit so6)
      val () = expectStr ("SO_6 cartanName", Cartan.formatName (RG.cartanName bdg so6), "D3")
      val () = expectIntInf ("SO_6 |fundamentalGroup| = 2", AG.order (RootDatum.fundamentalGroup (RG.rootDatum bdg so6)), z2)
      val _ = verifyLieAlgebra ("SO_6(Q)", so6, true)
      val () = Expect.that ("SO_6 toGroupOfLieTypeOpt = SOME", Option.isSome (RG.toGroupOfLieTypeOpt bdg so6))

      (* Split SO_6^+(F_7) vs Outer SO_6^-(F_7) *)
      val psSO6PlusF7 = PS.orthogonalSymFinite (ff7, ffMat f7 [
        [1,0,0,0,0,0], [0,1,0,0,0,0], [0,0,1,0,0,0],
        [0,0,0,1,0,0], [0,0,0,0,1,0], [0,0,0,0,0,6]
      ])
      val psSO6MinusF7 = PS.orthogonalSymFinite (ff7, ffMat f7 [
        [1,0,0,0,0,0], [0,1,0,0,0,0], [0,0,1,0,0,0],
        [0,0,0,1,0,0], [0,0,0,0,1,0], [0,0,0,0,0,1]
      ])
      val so6PlusF7 = RG.specialOrthogonal (c7, psSO6PlusF7)
      val so6MinusF7 = RG.specialOrthogonal (c7, psSO6MinusF7)
      val () = Expect.that ("SO_6^+(F_7) isSplit", RG.isSplit so6PlusF7 andalso RG.relativeRank so6PlusF7 = 3)
      val () = Expect.that ("SO_6^-(F_7) OuterForm, quasi-split, relRank=2",
        RG.formTwist so6MinusF7 = RG.OuterForm andalso RG.isQuasiSplit so6MinusF7
        andalso not (RG.isSplit so6MinusF7) andalso RG.relativeRank so6MinusF7 = 2)

      (* Disconnected O_4(Q) vs connected SO_4(Q) on H (+) H *)
      val gO4 = MatCtx.directSum (#ring qCtx) [hypPlaneQ (), hypPlaneQ ()]
      val psO4 = PS.orthogonalRat (RatMat.fromRows gO4)
      val o4 = RG.orthogonal (qCtx, psO4)
      val so4 = RG.connectedComponent o4
      val () = Expect.that ("O_4 family = Orthogonal", RG.family o4 = RG.Orthogonal)
      val () = Expect.that ("O_4 isConnected = false", not (RG.isConnected o4))
      val () = expectIntInf ("O_4 |componentGroup| = 2", AG.order (RG.componentGroup o4), z2)
      val () = Expect.that ("O_4 toGroupOfLieTypeOpt = NONE (disconnected)",
        not (Option.isSome (RG.toGroupOfLieTypeOpt bdg o4)))
      val () = Expect.that ("connectedComponent(O_4) = SO_4 connected",
        RG.family so4 = RG.SpecialOrthogonal andalso RG.isConnected so4)
      val () = expectIntInf ("SO_4 |componentGroup| = 1", AG.order (RG.componentGroup so4), z1)
      val () = Expect.that ("SO_4(H+H) isSplit & relRank = 2",
        RG.isSplit so4 andalso RG.relativeRank so4 = 2 andalso RG.formTwist so4 = RG.SplitForm)
      val () = Expect.that ("SO_4(H+H) toGroupOfLieTypeOpt = SOME", Option.isSome (RG.toGroupOfLieTypeOpt bdg so4))
      val _ = verifyLieAlgebra ("SO_4(H+H)", so4, true)
      val reflO4 = qMat [[0, 1, 0, 0], [1, 0, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]]
      val hypTorusO4 = matOf [
        [qInt 2, Q.zero, Q.zero, Q.zero],
        [Q.zero, qFrac (1, 2), Q.zero, Q.zero],
        [Q.zero, Q.zero, qInt 3, Q.zero],
        [Q.zero, Q.zero, Q.zero, qFrac (1, 3)]
      ]
      val () = Expect.that ("O_4 accepts reflection (det=-1)", RG.isElement (o4, reflO4))
      val () = Expect.that ("SO_4 rejects reflection (det=-1)", not (RG.isElement (so4, reflO4)))
      val () = Expect.that ("O_4 accepts hyperbolic torus elt", RG.isElement (o4, hypTorusO4))
      val () = Expect.that ("SO_4 accepts hyperbolic torus elt", RG.isElement (so4, hypTorusO4))
      val () = Expect.that ("O_4 rejects non-isometry", not (RG.isElement (o4, diagQMat [2, 2, 1, 1])))

      (* Torus T_3(Q) *)
      val t3 = RG.torus (qCtx, 3)
      val () = Expect.that ("T_3 family/split/!ss/!simple",
        RG.family t3 = RG.Torus andalso RG.isSplit t3 andalso not (RG.isSemisimple t3)
        andalso not (RG.isSimple t3) andalso RG.rank t3 = 3 andalso RG.semisimpleRank t3 = 0
        andalso RG.relativeRank t3 = 3 andalso RG.dimension t3 = 3)
      val () = verifyTorusCommutes ("T_3 maxTorus", qCtx, RG.maximalTorus bdg t3, 3, true)
      val _ = verifyLieAlgebra ("T_3(Q)", t3, true)
      val () = Expect.that ("T_3 accepts diagonal invertible", RG.isElement (t3, diagQMat [2, ~3, 5]))
      val () = Expect.that ("T_3 rejects non-diagonal", not (RG.isElement (t3, qMat [[1, 1, 0], [0, 1, 0], [0, 0, 1]])))
      val () = Expect.that ("T_3 rejects zero diagonal", not (RG.isElement (t3, diagQMat [2, 0, 5])))

      (* Direct product SL_2 x Sp_4 *)
      val sl2 = RG.specialLinear (qCtx, 2)
      val prodG = RG.directProduct (sl2, sp4)
      val () = expectInt ("SL_2 x Sp_4 degree = 6", RG.degree prodG, 6)
      val () = expectInt ("SL_2 x Sp_4 dim = 13", RG.dimension prodG, 13)
      val () = expectInt ("SL_2 x Sp_4 rank = 3", RG.rank prodG, 3)
      val () = expectInt ("SL_2 x Sp_4 ssRank = 3", RG.semisimpleRank prodG, 3)
      val () = expectInt ("SL_2 x Sp_4 relRank = 3", RG.relativeRank prodG, 3)
      val () = Expect.that ("SL_2 x Sp_4 semisimple, not simple, split",
        RG.isSemisimple prodG andalso not (RG.isSimple prodG) andalso RG.isSplit prodG)
      val () = verifyTorusCommutes ("SL_2 x Sp_4 maxTorus", qCtx, RG.maximalTorus bdg prodG, 3, true)
      val _ = verifyLieAlgebra ("SL_2 x Sp_4", prodG, true)
      val () = Expect.that ("SL_2 x Sp_4 toGroupOfLieTypeOpt = SOME",
        Option.isSome (RG.toGroupOfLieTypeOpt bdg prodG))
      val prodGood = MatCtx.directSum (#ring qCtx) [qMat [[1, 2], [0, 1]], sp4Good]
      val prodBadOff = qMat [
        [1, 0, 1, 0, 0, 0],
        [0, 1, 0, 0, 0, 0],
        [0, 0, 1, 0, 0, 0],
        [0, 0, 0, 1, 0, 0],
        [0, 0, 0, 0, 1, 0],
        [0, 0, 0, 0, 0, 1]
      ]
      val () = Expect.that ("SL_2 x Sp_4 accepts block product", RG.isElement (prodG, prodGood))
      val () = Expect.that ("SL_2 x Sp_4 rejects off-diagonal coupling", not (RG.isElement (prodG, prodBadOff)))

      (* fromPolarForm symplectic custom form *)
      val customJ = qMat [[0, 2, 0, 0], [~2, 0, 0, 0], [0, 0, 0, 3], [0, 0, ~3, 0]]
      val psJ = PS.symplectic (qCtx, customJ)
      val spCustom = RG.fromPolarForm (psJ, {special = true})
      val () = Expect.that ("fromPolarForm(symplectic) family = Symplectic", RG.family spCustom = RG.Symplectic)
      val () = verifyTorusCommutes ("Sp(custom J) maxTorus", qCtx, RG.maximalTorus bdg spCustom, 2, true)
      val _ = verifyLieAlgebra ("Sp(custom J)", spCustom, true)
      val () = Expect.that ("Sp(custom J) accepts identity", RG.isElement (spCustom, idQMat 4))
    in
      ()
    end

  (* ---- Test 2: Non-Split Inner & Outer Orthogonal Forms over Q, F_5, Char 2 F_4 ---- *)

  fun testNonSplitOrthogonalForms () =
    let
      (* 1. Anisotropic SO_3(I_3) over Q *)
      val psI3 = PS.orthogonalRat (RatMat.identity 3)
      val so3Aniso = RG.specialOrthogonal (qCtx, psI3)
      val ifc3 = RG.innerFormClass bdg so3Aniso
      val sf3 = RG.splittingField bdg so3Aniso
      val () = expectInt ("SO_3(I_3) dim = 3", RG.dimension so3Aniso, 3)
      val () = expectInt ("SO_3(I_3) rank = 1", RG.rank so3Aniso, 1)
      val () = expectInt ("SO_3(I_3) relRank = 0", RG.relativeRank so3Aniso, 0)
      val () = Expect.that ("SO_3(I_3) !split, !qs, InnerForm",
        not (RG.isSplit so3Aniso) andalso not (RG.isQuasiSplit so3Aniso)
        andalso RG.formTwist so3Aniso = RG.InnerForm)
      val () = expectInt ("SO_3(I_3) brauerOrder = 2", #brauerOrder ifc3, 2)
      val () = expectInt ("SO_3(I_3) tits anisotropicRank = 1", #anisotropicRank (#titsIndex ifc3), 1)
      val () = expectInt ("SO_3(I_3) tits relativeRank = 0", #relativeRank (#titsIndex ifc3), 0)
      val () = Expect.that ("SO_3(I_3) tits distinguishedOrbits = []",
        List.null (#distinguishedOrbits (#titsIndex ifc3)))
      val () = expectInt ("SO_3(I_3) splittingField degree = 2", #degree sf3, 2)
      val () = Expect.that ("SO_3(I_3) definingPoly irreducible over Q",
        PolyFactor.isIrreducibleRat (RatPoly.fromCoeffs (#definingPoly sf3)))
      val () = Expect.that ("SO_3(I_3) toGroupOfLieTypeOpt = NONE",
        not (Option.isSome (RG.toGroupOfLieTypeOpt bdg so3Aniso)))
      val () = verifyTorusCommutes ("SO_3(I_3) maxTorus", qCtx, RG.maximalTorus bdg so3Aniso, 1, false)
      val () = verifyTorusCommutes ("SO_3(I_3) maxSplitTorus", qCtx, RG.maximalSplitTorus bdg so3Aniso, 0, true)
      val lSO3 = verifyLieAlgebra ("SO_3(I_3)", so3Aniso, false)
      val () = Expect.that ("Lie(SO_3(I_3)) isSimple = true", LieStruct.isSimple lSO3)
      (* Rational Pythagorean rotation in SO_3(I_3): [[3/5, 4/5, 0], [-4/5, 3/5, 0], [0, 0, 1]] *)
      val rot3 = matOf [
        [qFrac (3, 5), qFrac (4, 5), Q.zero],
        [qFrac (~4, 5), qFrac (3, 5), Q.zero],
        [Q.zero, Q.zero, Q.one]
      ]
      val () = Expect.that ("SO_3(I_3) accepts rational rotation", RG.isElement (so3Aniso, rot3))
      val () = Expect.that ("SO_3(I_3) rejects reflection -I_3", not (RG.isElement (so3Aniso, diagQMat [~1, ~1, ~1])))

      (* 2. Anisotropic inner SO_4(I_4) over Q (D_2 = A_1 + A_1, square disc = 1) *)
      val psI4 = PS.orthogonalRat (RatMat.identity 4)
      val so4I4 = RG.specialOrthogonal (qCtx, psI4)
      val ifc4Inner = RG.innerFormClass bdg so4I4
      val () = expectInt ("SO_4(I_4) dim = 6", RG.dimension so4I4, 6)
      val () = expectInt ("SO_4(I_4) relRank = 0", RG.relativeRank so4I4, 0)
      val () = Expect.that ("SO_4(I_4) InnerForm, !split, !qs, !simple, semisimple",
        RG.formTwist so4I4 = RG.InnerForm andalso not (RG.isSplit so4I4)
        andalso not (RG.isQuasiSplit so4I4) andalso not (RG.isSimple so4I4)
        andalso RG.isSemisimple so4I4)
      val () = expectInt ("SO_4(I_4) brauerOrder = 2", #brauerOrder ifc4Inner, 2)
      val () = expectInt ("SO_4(I_4) anisotropicRank = 2", #anisotropicRank (#titsIndex ifc4Inner), 2)
      val () = Expect.that ("SO_4(I_4) toGroupOfLieTypeOpt = NONE",
        not (Option.isSome (RG.toGroupOfLieTypeOpt bdg so4I4)))
      val _ = verifyLieAlgebra ("SO_4(I_4)", so4I4, false)

      (* 3. Non-split outer SO_4(diag(1, 1, 1, 2)) over Q (disc = 2 non-square!) *)
      val ps1112 = PS.orthogonalSym (qCtx, diagQMat [1, 1, 1, 2])
      val so4Outer = RG.specialOrthogonal (qCtx, ps1112)
      val sf1112 = RG.splittingField bdg so4Outer
      val ifc1112 = RG.innerFormClass bdg so4Outer
      val () = expectInt ("SO_4(1,1,1,2) relRank = 0", RG.relativeRank so4Outer, 0)
      val () = Expect.that ("SO_4(1,1,1,2) OuterForm, !split, !qs",
        RG.formTwist so4Outer = RG.OuterForm andalso not (RG.isSplit so4Outer)
        andalso not (RG.isQuasiSplit so4Outer))
      val () = expectInt ("SO_4(1,1,1,2) splittingField.degree = 2", #degree sf1112, 2)
      val () = Expect.that ("SO_4(1,1,1,2) !isAlreadySplit", not (#isAlreadySplit sf1112))
      val () = expectInt ("SO_4(1,1,1,2) definingPoly deg = 2", PolyCtx.degree (#definingPoly sf1112), 2)
      val () = Expect.that ("SO_4(1,1,1,2) definingPoly irreducible over Q",
        PolyFactor.isIrreducibleRat (RatPoly.fromCoeffs (#definingPoly sf1112)))
      val () = expectInt ("SO_4(1,1,1,2) anisotropicRank = 2", #anisotropicRank (#titsIndex ifc1112), 2)
      val () = verifyTorusCommutes ("SO_4(1,1,1,2) maxTorus", qCtx, RG.maximalTorus bdg so4Outer, 2, false)
      val () = Expect.that ("SO_4(1,1,1,2) toGroupOfLieTypeOpt = NONE",
        not (Option.isSome (RG.toGroupOfLieTypeOpt bdg so4Outer)))
      val _ = verifyLieAlgebra ("SO_4(1,1,1,2)", so4Outer, false)

      (* 4. Quasi-split outer SO_4(H (+) <1, -2>) over Q *)
      val gQS4 = MatCtx.directSum (#ring qCtx) [hypPlaneQ (), diagQMat [1, ~2]]
      val psQS4 = PS.orthogonalRat (RatMat.fromRows gQS4)
      val so4QS = RG.specialOrthogonal (qCtx, psQS4)
      val ifcQS4 = RG.innerFormClass bdg so4QS
      val () = expectInt ("SO_4(H+<1,-2>) relRank = 1", RG.relativeRank so4QS, 1)
      val () = Expect.that ("SO_4(H+<1,-2>) OuterForm, quasi-split, !split",
        RG.formTwist so4QS = RG.OuterForm andalso RG.isQuasiSplit so4QS andalso not (RG.isSplit so4QS))
      val () = expectInt ("SO_4(H+<1,-2>) anisotropicRank = 0", #anisotropicRank (#titsIndex ifcQS4), 0)
      val () = Expect.that ("SO_4(H+<1,-2>) distinguishedOrbits = [[1, 2]]",
        #distinguishedOrbits (#titsIndex ifcQS4) = [[1, 2]])
      val () = expectInt ("SO_4(H+<1,-2>) brauerOrder = 1", #brauerOrder ifcQS4, 1)

      (* 5. Outer SO_4(diag(1,1,1,2)) over F_5 (2 is non-square mod 5 -> quasi-split Minus!) *)
      val f5 = FF.init (z5, 1)
      val c5 = FF.fieldCtx f5
      val ff5 = FF.finiteFieldCtx f5
      val psF5Minus = PS.orthogonalSymFinite (ff5, ffMat f5 [
        [1,0,0,0], [0,1,0,0], [0,0,1,0], [0,0,0,2]
      ])
      val so4F5Minus = RG.specialOrthogonal (c5, psF5Minus)
      val sfF5 = RG.splittingField bdg so4F5Minus
      val () = expectInt ("SO_4^-(F_5) relRank = 1", RG.relativeRank so4F5Minus, 1)
      val () = Expect.that ("SO_4^-(F_5) OuterForm & quasi-split",
        RG.formTwist so4F5Minus = RG.OuterForm andalso RG.isQuasiSplit so4F5Minus
        andalso not (RG.isSplit so4F5Minus))
      val () = Expect.that ("SO_4^-(F_5) definingPoly irreducible over F_5",
        PolyCtx.isIrreducibleFiniteField ff5 (#definingPoly sfF5))

      (* 6. Characteristic 2 orthogonal group O_4(F_4) & SO_4(F_4) with Dickson invariant *)
      val f4 = FF.init (z2, 2)
      val c4 = FF.fieldCtx f4
      val ff4 = FF.finiteFieldCtx f4
      val qSplit4 = ffMat f4 [[0, 1, 0, 0], [0, 0, 0, 0], [0, 0, 0, 1], [0, 0, 0, 0]]
      val psC2 = PS.orthogonalQuadFinite (ff4, qSplit4)
      val o4C2 = RG.orthogonal (c4, psC2)
      val so4C2 = RG.specialOrthogonal (c4, psC2)
      val () = Expect.that ("O_4^+(F_4) disconnected, |comp|=2",
        not (RG.isConnected o4C2) andalso AG.order (RG.componentGroup o4C2) = z2)
      val () = Expect.that ("SO_4^+(F_4) connected & split",
        RG.isConnected so4C2 andalso RG.isSplit so4C2 andalso RG.relativeRank so4C2 = 2)
      val swapC2 = ffMat f4 [[0, 1, 0, 0], [1, 0, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]]
      val doubleSwapC2 = ffMat f4 [[0, 1, 0, 0], [1, 0, 0, 0], [0, 0, 0, 1], [0, 0, 1, 0]]
      val () = Expect.that ("O_4^+(F_4) accepts single swap (Dickson=1)", RG.isElement (o4C2, swapC2))
      val () = Expect.that ("SO_4^+(F_4) rejects single swap (Dickson=1)", not (RG.isElement (so4C2, swapC2)))
      val () = Expect.that ("SO_4^+(F_4) accepts double swap (Dickson=0)", RG.isElement (so4C2, doubleSwapC2))
      val _ = verifyLieAlgebra ("SO_4^+(F_4)", so4C2, false)
    in
      ()
    end

  (* ---- Test 3: Quaternion Inner Forms SL_n(D) over Q and F_5 ---- *)

  fun testQuaternionInnerForms () =
    let
      val qM1 = qInt ~1
      val qP1 = qInt 1
      val qP2 = qInt 2

      (* 1. Hamilton SL_1(H) over Q: (-1, -1)_Q, n = 1 *)
      val sl1H = RG.fromQuaternionInnerForm bdg (qCtx, (qM1, qM1), 1)
      val ifc1 = RG.innerFormClass bdg sl1H
      val sf1 = RG.splittingField bdg sl1H
      val () = Expect.that ("SL_1(H) family = SpecialLinear", RG.family sl1H = RG.SpecialLinear)
      val () = expectInt ("SL_1(H) degree = 4", RG.degree sl1H, 4)
      val () = expectInt ("SL_1(H) dim = 3", RG.dimension sl1H, 3)
      val () = expectInt ("SL_1(H) rank = 1", RG.rank sl1H, 1)
      val () = expectInt ("SL_1(H) ssRank = 1", RG.semisimpleRank sl1H, 1)
      val () = expectInt ("SL_1(H) relRank = 0", RG.relativeRank sl1H, 0)
      val () = Expect.that ("SL_1(H) connected/simple/!split/!qs/InnerForm",
        RG.isConnected sl1H andalso RG.isSimple sl1H andalso not (RG.isSplit sl1H)
        andalso not (RG.isQuasiSplit sl1H) andalso RG.formTwist sl1H = RG.InnerForm)
      val () = expectInt ("SL_1(H) brauerOrder = 2", #brauerOrder ifc1, 2)
      val () = expectInt ("SL_1(H) anisotropicRank = 1", #anisotropicRank (#titsIndex ifc1), 1)
      val () = expectInt ("SL_1(H) tits relativeRank = 0", #relativeRank (#titsIndex ifc1), 0)
      val () = Expect.that ("SL_1(H) tits distinguishedOrbits = []",
        List.null (#distinguishedOrbits (#titsIndex ifc1)))
      val () = expectInt ("SL_1(H) splittingField degree = 2", #degree sf1, 2)
      val () = Expect.that ("SL_1(H) definingPoly irreducible over Q",
        PolyFactor.isIrreducibleRat (RatPoly.fromCoeffs (#definingPoly sf1)))
      val () = Expect.that ("SL_1(H) toGroupOfLieTypeOpt = NONE",
        not (Option.isSome (RG.toGroupOfLieTypeOpt bdg sl1H)))
      val () = verifyTorusCommutes ("SL_1(H) maxTorus", qCtx, RG.maximalTorus bdg sl1H, 1, false)
      val () = verifyTorusCommutes ("SL_1(H) maxSplitTorus", qCtx, RG.maximalSplitTorus bdg sl1H, 0, true)
      val lSL1H = verifyLieAlgebra ("SL_1(H)", sl1H, false)
      val () = Expect.that ("Lie(SL_1(H)) isSimple = true", LieStruct.isSimple lSL1H)
      (* Element membership: q = (3/5) + (4/5)*i has Nrd = 1; q = 2 has Nrd = 4 *)
      val qGood1 = quatLeftReg (qCtx, qM1, qM1) (qFrac (3, 5), qFrac (4, 5), Q.zero, Q.zero)
      val qGoodI = quatLeftReg (qCtx, qM1, qM1) (Q.zero, Q.one, Q.zero, Q.zero)
      val qBadNorm = quatLeftReg (qCtx, qM1, qM1) (qInt 2, Q.zero, Q.zero, Q.zero)
      val qNotQuat = diagQMat [1, ~1, 1, ~1]
      val () = Expect.that ("SL_1(H) accepts (3/5 + 4/5*i) (Nrd=1)", RG.isElement (sl1H, qGood1))
      val () = Expect.that ("SL_1(H) accepts i (Nrd=1)", RG.isElement (sl1H, qGoodI))
      val () = Expect.that ("SL_1(H) rejects 2 (Nrd=4)", not (RG.isElement (sl1H, qBadNorm)))
      val () = Expect.that ("SL_1(H) rejects non-quaternion matrix", not (RG.isElement (sl1H, qNotQuat)))

      (* 2. Hamilton SL_2(H) over Q: (-1, -1)_Q, n = 2 *)
      val sl2H = RG.fromQuaternionInnerForm bdg (qCtx, (qM1, qM1), 2)
      val ifc2 = RG.innerFormClass bdg sl2H
      val () = expectInt ("SL_2(H) degree = 8", RG.degree sl2H, 8)
      val () = expectInt ("SL_2(H) dim = 15", RG.dimension sl2H, 15)
      val () = expectInt ("SL_2(H) rank = 3", RG.rank sl2H, 3)
      val () = expectInt ("SL_2(H) relRank = 1", RG.relativeRank sl2H, 1)
      val () = expectInt ("SL_2(H) anisotropicRank = 2", #anisotropicRank (#titsIndex ifc2), 2)
      val () = Expect.that ("SL_2(H) tits distinguishedOrbits = [[2]] (middle node of A3)",
        #distinguishedOrbits (#titsIndex ifc2) = [[2]])
      val () = expectInt ("SL_2(H) brauerOrder = 2", #brauerOrder ifc2, 2)
      val () = expectStr ("SL_2(H) cartanName = A3", Cartan.formatName (RG.cartanName bdg sl2H), "A3")
      val () = Expect.that ("SL_2(H) toGroupOfLieTypeOpt = NONE",
        not (Option.isSome (RG.toGroupOfLieTypeOpt bdg sl2H)))
      val () = verifyTorusCommutes ("SL_2(H) maxTorus", qCtx, RG.maximalTorus bdg sl2H, 3, false)
      val () = verifyTorusCommutes ("SL_2(H) maxSplitTorus", qCtx, RG.maximalSplitTorus bdg sl2H, 1, true)
      val lSL2H = verifyLieAlgebra ("SL_2(H)", sl2H, false)
      val () = Expect.that ("Lie(SL_2(H)) isSimple = true", LieStruct.isSimple lSL2H)
      (* Block-diagonal diag(2, 1/2) in SL_2(H): Nrd = (2^2)*(1/4) = 1! *)
      val blk2 = quatLeftReg (qCtx, qM1, qM1) (qInt 2, Q.zero, Q.zero, Q.zero)
      val blkHalf = quatLeftReg (qCtx, qM1, qM1) (qFrac (1, 2), Q.zero, Q.zero, Q.zero)
      val sl2HGood = MatCtx.directSum (#ring qCtx) [blk2, blkHalf]
      val sl2HBad = MatCtx.directSum (#ring qCtx) [blk2, blk2]
      val () = Expect.that ("SL_2(H) accepts diag(2, 1/2) (Nrd=1)", RG.isElement (sl2H, sl2HGood))
      val () = Expect.that ("SL_2(H) rejects diag(2, 2) (Nrd=16)", not (RG.isElement (sl2H, sl2HBad)))

      (* 3. Split rational quaternion algebras: (1, -1)_Q and (2, -1)_Q *)
      val sl1Split = RG.fromQuaternionInnerForm bdg (qCtx, (qP1, qM1), 1)
      val ifcSp = RG.innerFormClass bdg sl1Split
      val () = expectInt ("SL_1((1,-1)_Q) brauerOrder = 1", #brauerOrder ifcSp, 1)
      val () = Expect.that ("SL_1((1,-1)_Q) isSplit & SplitForm",
        RG.isSplit sl1Split andalso RG.isQuasiSplit sl1Split andalso RG.formTwist sl1Split = RG.SplitForm)
      val () = Expect.that ("SL_1((1,-1)_Q) toGroupOfLieTypeOpt = SOME",
        Option.isSome (RG.toGroupOfLieTypeOpt bdg sl1Split))
      val () = verifyTorusCommutes ("SL_1((1,-1)_Q) maxTorus", qCtx, RG.maximalTorus bdg sl1Split, 1, true)
      val _ = verifyLieAlgebra ("SL_1((1,-1)_Q)", sl1Split, true)
      (* Crucial trap test: in (1, -1)_Q, Nrd(i) = -1 so det(L_i) = +1, yet i is NOT in SL_1(D)! *)
      val qTrapI = quatLeftReg (qCtx, qP1, qM1) (Q.zero, Q.one, Q.zero, Q.zero)
      val qGoodJ = quatLeftReg (qCtx, qP1, qM1) (Q.zero, Q.zero, Q.one, Q.zero) (* Nrd(j) = -(-1) = +1 *)
      val () = Expect.that ("SL_1((1,-1)_Q) rejects i (Nrd=-1 despite det(L_i)=1!)",
        not (RG.isElement (sl1Split, qTrapI)))
      val () = Expect.that ("SL_1((1,-1)_Q) accepts j (Nrd=+1)", RG.isElement (sl1Split, qGoodJ))

      val sl1Split2 = RG.fromQuaternionInnerForm bdg (qCtx, (qP2, qM1), 1)
      val () = Expect.that ("SL_1((2,-1)_Q) splits (2*1^2 - 1^2 = 1)",
        RG.isSplit sl1Split2 andalso #brauerOrder (RG.innerFormClass bdg sl1Split2) = 1)
      val () = verifyTorusCommutes ("SL_1((2,-1)_Q) maxTorus", qCtx, RG.maximalTorus bdg sl1Split2, 1, true)

      (* 4. Finite field (-1, -1)_{F_5} splits automatically by Wedderburn! *)
      val f5 = FF.init (z5, 1)
      val c5 = FF.fieldCtx f5
      val m1F5 = FF.ofInt (f5, zi ~1)
      val sl1F5 = RG.fromQuaternionInnerForm bdg (c5, (m1F5, m1F5), 1)
      val () = Expect.that ("SL_1((-1,-1)_{F_5}) splits automatically",
        RG.isSplit sl1F5 andalso RG.formTwist sl1F5 = RG.SplitForm
        andalso #brauerOrder (RG.innerFormClass bdg sl1F5) = 1
        andalso Option.isSome (RG.toGroupOfLieTypeOpt bdg sl1F5))
      val () = verifyTorusCommutes ("SL_1((-1,-1)_{F_5}) maxTorus", c5, RG.maximalTorus bdg sl1F5, 1, true)
      val _ = verifyLieAlgebra ("SL_1((-1,-1)_{F_5})", sl1F5, true)
    in
      ()
    end

  (* ---- Test 4: Unitary Outer Forms U_3(F_9), SU_3(F_9), SU_3(F_25) ---- *)

  fun testUnitaryOuterForms () =
    let
      val f9 = FF.init (z3, 2)
      val c9 = FF.fieldCtx f9
      val ff9 = FF.finiteFieldCtx f9
      val id3F9 = ffMat f9 [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
      val psU3 = PS.unitaryFinite (ff9, id3F9)
      val u3 = RG.unitary (c9, psU3)
      val su3 = RG.specialUnitary (c9, psU3)

      (* U_3(F_9) *)
      val () = Expect.that ("U_3(F_9) family = Unitary", RG.family u3 = RG.Unitary)
      val () = expectInt ("U_3(F_9) dim = 9", RG.dimension u3, 9)
      val () = expectInt ("U_3(F_9) rank = 3", RG.rank u3, 3)
      val () = expectInt ("U_3(F_9) ssRank = 2", RG.semisimpleRank u3, 2)
      val () = expectInt ("U_3(F_9) relRank = 1", RG.relativeRank u3, 1)
      val () = Expect.that ("U_3(F_9) OuterForm, quasi-split, !split, !ss",
        RG.formTwist u3 = RG.OuterForm andalso RG.isQuasiSplit u3
        andalso not (RG.isSplit u3) andalso not (RG.isSemisimple u3))
      val () = expectInt ("U_3(F_9) splittingField degree = 2", #degree (RG.splittingField bdg u3), 2)
      val () = expectInt ("U_3(F_9) radicalTorus rank = 1", RG.rank (RG.radicalTorus u3), 1)
      val () = Expect.that ("U_3(F_9) derivedSubgroup is SU_3",
        RG.family (RG.derivedSubgroup bdg u3) = RG.SpecialUnitary andalso RG.dimension (RG.derivedSubgroup bdg u3) = 8)
      val () = verifyTorusCommutes ("U_3(F_9) maxTorus", c9, RG.maximalTorus bdg u3, 3, false)
      val () = verifyTorusCommutes ("U_3(F_9) maxSplitTorus", c9, RG.maximalSplitTorus bdg u3, 1, true)
      val _ = verifyLieAlgebra ("U_3(F_9)", u3, false)
      val () =
        case RG.toGroupOfLieTypeOpt bdg u3 of
          NONE => Expect.that ("U_3(F_9) toGroupOfLieTypeOpt = SOME", false)
        | SOME glU3 =>
            Expect.that ("U_3(F_9) GroupOfLieType is twisted 2A2 T1",
              GroupOfLieType.isTwisted glU3
              andalso Cartan.formatName (RootDatum.cartanName (GroupOfLieType.rootDatum glU3)) = "2A2 T1")

      (* SU_3(F_9) *)
      val () = Expect.that ("SU_3(F_9) family = SpecialUnitary", RG.family su3 = RG.SpecialUnitary)
      val () = expectInt ("SU_3(F_9) dim = 8", RG.dimension su3, 8)
      val () = expectInt ("SU_3(F_9) rank = 2", RG.rank su3, 2)
      val () = expectInt ("SU_3(F_9) relRank = 1", RG.relativeRank su3, 1)
      val () = Expect.that ("SU_3(F_9) OuterForm, quasi-split, !split, simple",
        RG.formTwist su3 = RG.OuterForm andalso RG.isQuasiSplit su3
        andalso not (RG.isSplit su3) andalso RG.isSimple su3)
      val () = expectStr ("SU_3(F_9) cartanName = 2A2", Cartan.formatName (RG.cartanName bdg su3), "2A2")
      val () = expectInt ("SU_3(F_9) splittingField degree = 2", #degree (RG.splittingField bdg su3), 2)
      val ifcSU3 = RG.innerFormClass bdg su3
      val () = expectInt ("SU_3(F_9) anisotropicRank = 0", #anisotropicRank (#titsIndex ifcSU3), 0)
      val () = Expect.that ("SU_3(F_9) distinguishedOrbits = [[1, 2]]",
        #distinguishedOrbits (#titsIndex ifcSU3) = [[1, 2]])
      val () = verifyTorusCommutes ("SU_3(F_9) maxTorus", c9, RG.maximalTorus bdg su3, 2, false)
      val () = verifyTorusCommutes ("SU_3(F_9) maxSplitTorus", c9, RG.maximalSplitTorus bdg su3, 1, true)
      val _ = verifyLieAlgebra ("SU_3(F_9)", su3, false)
      val () =
        case RG.toGroupOfLieTypeOpt bdg su3 of
          NONE => Expect.that ("SU_3(F_9) toGroupOfLieTypeOpt = SOME", false)
        | SOME glSU3 =>
            (Expect.that ("SU_3(F_9) GroupOfLieType is twisted 2A2",
               GroupOfLieType.isTwisted glSU3
               andalso Cartan.formatName (RootDatum.cartanName (GroupOfLieType.rootDatum glSU3)) = "2A2");
             expectIntInf ("|SU_3(3)| = 6048 via GroupOfLieType",
               GroupOfLieType.orderFinite (glSU3, z3), zi 6048))

      (* Unitary element membership: norm-1 diagonal in F_9^* (x^4 = 1 -> g^2 has order 4) *)
      val g9 = #primRoot ff9
      val w = FF.mul (f9, g9, g9) (* w^4 = 1, w <> 1, w * w^3 = 1 *)
      val wInv = FF.inv (f9, w)
      val u3Only = matOf [
        [w, FF.zero f9, FF.zero f9],
        [FF.zero f9, FF.one f9, FF.zero f9],
        [FF.zero f9, FF.zero f9, FF.one f9]
      ]
      val su3Good = matOf [
        [w, FF.zero f9, FF.zero f9],
        [FF.zero f9, wInv, FF.zero f9],
        [FF.zero f9, FF.zero f9, FF.one f9]
      ]
      val u3Bad = matOf [
        [g9, FF.zero f9, FF.zero f9],
        [FF.zero f9, FF.one f9, FF.zero f9],
        [FF.zero f9, FF.zero f9, FF.one f9]
      ]
      val () = Expect.that ("U_3(F_9) accepts diag(w, 1, 1) (N(w)=1)", RG.isElement (u3, u3Only))
      val () = Expect.that ("SU_3(F_9) rejects diag(w, 1, 1) (det=w<>1)", not (RG.isElement (su3, u3Only)))
      val () = Expect.that ("SU_3(F_9) accepts diag(w, w^-1, 1)", RG.isElement (su3, su3Good))
      val () = Expect.that ("U_3(F_9) rejects diag(g9, 1, 1) (N(g9)<>1)", not (RG.isElement (u3, u3Bad)))

      (* SU_3(F_25) and U_3(F_25) in good characteristic 5: verify LieStruct.isSimple & center *)
      val f25 = FF.init (z5, 2)
      val c25 = FF.fieldCtx f25
      val ff25 = FF.finiteFieldCtx f25
      val psSU3F25 = PS.unitaryFinite (ff25, ffMat f25 [[1, 0, 0], [0, 1, 0], [0, 0, 1]])
      val u3F25 = RG.fromPolarForm (psSU3F25, {special = false})
      val su3F25 = RG.fromPolarForm (psSU3F25, {special = true})
      val lSU3F25 = verifyLieAlgebra ("SU_3(F_25)", su3F25, false)
      val lU3F25 = verifyLieAlgebra ("U_3(F_25)", u3F25, false)
      val () = Expect.that ("Lie(SU_3(F_25)) isSimple & isSemisimple",
        LieStruct.isSimple lSU3F25 andalso LieStruct.isSemisimple lSU3F25)
      val () = Expect.that ("Lie(U_3(F_25)) isReductive with 1D center",
        LieStruct.isReductive lU3F25 andalso not (LieStruct.isSemisimple lU3F25)
        andalso LieAlg.idealDim (LieAlg.center lU3F25) = 1)

      (* Twisted fromRootDatum 2A2 over F_9 -> quasi-split OuterForm & GroupOfLieType *)
      val rd2A2 = RootDatum.fromName bdg ("2A2", RootDatum.SC)
      val rg2A2 = RG.fromRootDatum bdg (c9, rd2A2)
      val () = Expect.that ("fromRootDatum(2A2, F_9) OuterForm, quasi-split, !split, relRank=1",
        RG.formTwist rg2A2 = RG.OuterForm andalso RG.isQuasiSplit rg2A2
        andalso not (RG.isSplit rg2A2) andalso RG.relativeRank rg2A2 = 1)
      val () = Expect.that ("fromRootDatum(2A2, F_9) toGroupOfLieTypeOpt = SOME twisted",
        case RG.toGroupOfLieTypeOpt bdg rg2A2 of
          SOME gl => GroupOfLieType.isTwisted gl
        | NONE => false)
      val _ = verifyLieAlgebra ("fromRootDatum(2A2, F_9)", rg2A2, false)

      (* Direct product of two non-split forms with distinct quadratic splitting fields Q(i) and Q(sqrt(2)) *)
      val sl1H = RG.fromQuaternionInnerForm bdg (qCtx, (qInt ~1, qInt ~1), 1)
      val so4Out = RG.specialOrthogonal (qCtx, PS.orthogonalSym (qCtx, diagQMat [1, 1, 1, 2]))
      val mixProd = RG.directProduct (sl1H, so4Out)
      val sfMix = RG.splittingField bdg mixProd
      val ifcMix = RG.innerFormClass bdg mixProd
      val () = expectInt ("SL_1(H) x SO_4(1,1,1,2) splittingField degree = 4", #degree sfMix, 4)
      val () = Expect.that ("SL_1(H) x SO_4(1,1,1,2) biquadratic poly irreducible over Q",
        PolyFactor.isIrreducibleRat (RatPoly.fromCoeffs (#definingPoly sfMix)))
      val () = Expect.that ("SL_1(H) x SO_4(1,1,1,2) OuterForm, anisoRank=3, brauerOrder=2",
        RG.formTwist mixProd = RG.OuterForm
        andalso #anisotropicRank (#titsIndex ifcMix) = 3
        andalso #brauerOrder ifcMix = 2)
    in
      ()
    end

  (* ---- Test 5: Unified Lie (H104) Bundles and ALL 23 Cross-Conversions ---- *)

  fun testLieBundlesAndConversions () =
    let
      (* 1. Lie.bundleFromName across A2, B2, C3, D4, G2, F4 *)
      val specs = [
        ("A2", RootDatum.SC,        8,  2, 6,    "A2"),
        ("B2", RootDatum.Adjoint,   10, 2, 8,    "B2"),
        ("C3", RootDatum.SC,        21, 3, 48,   "C3"),
        ("D4", RootDatum.Adjoint,   28, 4, 192,  "D4"),
        ("G2", RootDatum.Adjoint,   14, 2, 12,   "G2"),
        ("F4", RootDatum.SC,        52, 4, 1152, "F4")
      ]
      val () =
        List.app (fn (nm, isog, expDim, expRank, expWeyl, expFmt) =>
          let
            val b = L.bundleFromName bdg (qCtx, nm, isog)
            val bFromRd = L.bundleFromRootDatum bdg (qCtx, #rootDatum b)
          in
            expectStr (nm ^ ": bundle name", Cartan.formatName (#name b), expFmt);
            expectInt (nm ^ ": cartan rank", Cartan.rank (#cartan b), expRank);
            expectInt (nm ^ ": rootSys rank", RootSys.rank (#rootSys b), expRank);
            expectInt (nm ^ ": rootDatum rank", RootDatum.rank (#rootDatum b), expRank);
            expectIntInf (nm ^ ": weyl order", valOf (CoxeterGroup.orderOpt (#weylGroup b)), zi expWeyl);
            expectInt (nm ^ ": lieAlg dim", LieAlg.dim (#lieAlg b), expDim);
            Expect.that (nm ^ ": lieAlg isLieAlgebra",
              LieStruct.isLieAlgebra (qCtx, LieAlg.structureConstants (#lieAlg b)));
            expectInt (nm ^ ": groupOfLieType rank", GroupOfLieType.rank (#groupOfLieType b), expRank);
            expectInt (nm ^ ": reductiveGroup dim", RG.dimension (#reductiveGroup b), expDim);
            expectInt (nm ^ ": bundleFromRootDatum matches dim", LieAlg.dim (#lieAlg bFromRd), expDim)
          end) specs

      (* Check ExceptionalForm family and isElement on G2 fromRootDatum *)
      val bG2 = L.bundleFromName bdg (qCtx, "G2", RootDatum.Adjoint)
      val rgG2 = #reductiveGroup bG2
      val () = Expect.that ("G2 family = ExceptionalForm G2", RG.family rgG2 = RG.ExceptionalForm "G2")
      val () = Expect.that ("G2 isElement accepts I_14", RG.isElement (rgG2, idQMat 14))
      val () = Expect.that ("G2 isElement rejects 2*I_14", not (RG.isElement (rgG2, diagQMat (List.tabulate (14, fn _ => 2)))))
      val () = verifyTorusCommutes ("G2 maxTorus", qCtx, RG.maximalTorus bdg rgG2, 2, true)

      (* 2. ALL 23 Cross-Conversions in Lie *)
      val cG2 = Cartan.fromNameString "G2"
      val cB3 = Cartan.fromNameString "B3"
      val cH3 = Cartan.fromNameString "H3"
      val cAff = Cartan.fromNameString "A1~"

      (* (1) cartanToRootSys, (4) rootSysToCartan *)
      val rsG2 = L.cartanToRootSys bdg cG2
      val cG2Back = L.rootSysToCartan rsG2
      val () = expectStr ("cartan -> rootSys -> cartan (G2)", Cartan.formatName (Cartan.name cG2Back), "G2")
      val rsH3 = L.cartanToRootSys bdg cH3
      val () = expectInt ("cartanToRootSys(H3) numRoots = 30", RootSys.numRoots rsH3, 30)

      (* (2) cartanToRootDatum, (8) rootDatumToCartan, (9) rootDatumToRootSys *)
      val rdB3SC = L.cartanToRootDatum bdg (cB3, RootDatum.SC)
      val () = expectStr ("cartanToRootDatum -> rootDatumToCartan (B3)",
        Cartan.formatName (Cartan.name (L.rootDatumToCartan rdB3SC)), "B3")
      val rsB3 = L.rootDatumToRootSys rdB3SC
      val () = expectInt ("rootDatumToRootSys(B3) numPosRoots = 9", RootSys.numPosRoots rsB3, 9)

      (* (3) cartanToCoxeter, (14) coxeterToCartan, (15) coxeterToRootSysOpt, (16) coxeterToReflectionOpt *)
      val wG2 = L.cartanToCoxeter bdg cG2
      val wH3 = L.cartanToCoxeter bdg cH3
      val wAff = L.cartanToCoxeter bdg cAff
      val () = expectStr ("coxeterToCartan(G2)", Cartan.formatName (Cartan.name (L.coxeterToCartan wG2)), "G2")
      val () = expectStr ("coxeterToCartan(A1~)", Cartan.formatName (Cartan.name (L.coxeterToCartan wAff)), "A1~")
      val () = Expect.that ("coxeterToRootSysOpt(A1~) = NONE", not (Option.isSome (L.coxeterToRootSysOpt bdg wAff)))
      val () = Expect.that ("coxeterToReflectionOpt(A1~) = NONE", not (Option.isSome (L.coxeterToReflectionOpt bdg wAff)))
      val () =
        case L.coxeterToRootSysOpt bdg wH3 of
          NONE => Expect.that ("coxeterToRootSysOpt(H3) = SOME", false)
        | SOME rs => expectInt ("coxeterToRootSysOpt(H3) numPosRoots = 15", RootSys.numPosRoots rs, 15)
      val () =
        case L.coxeterToRootSysOpt bdg wG2 of
          NONE => Expect.that ("coxeterToRootSysOpt(G2) = SOME", false)
        | SOME rs => expectInt ("coxeterToRootSysOpt(G2) numPosRoots = 6", RootSys.numPosRoots rs, 6)
      val () =
        case L.coxeterToReflectionOpt bdg wH3 of
          NONE => Expect.that ("coxeterToReflectionOpt(H3) = SOME", false)
        | SOME refl => expectIntInf ("coxeterToReflectionOpt(H3) order = 120", ReflectionGroup.order refl, zi 120)
      val () =
        case L.coxeterToReflectionOpt bdg wG2 of
          NONE => Expect.that ("coxeterToReflectionOpt(G2) = SOME", false)
        | SOME refl => expectIntInf ("coxeterToReflectionOpt(G2) order = 12", ReflectionGroup.order refl, zi 12)

      (* (5) rootSysToRootDatum, (6) rootSysToCoxeter, (7) rootSysToReflection *)
      val rdG2Adj = L.rootSysToRootDatum bdg (rsG2, RootDatum.Adjoint)
      val () = expectStr ("rootSysToRootDatum(G2)", Cartan.formatName (RootDatum.cartanName rdG2Adj), "G2")
      val wG2FromRs = L.rootSysToCoxeter bdg rsG2
      val () = expectIntInf ("rootSysToCoxeter(G2) order = 12", valOf (CoxeterGroup.orderOpt wG2FromRs), zi 12)
      val reflH3 = L.rootSysToReflection bdg rsH3
      val () = expectIntInf ("rootSysToReflection(H3) order = 120", ReflectionGroup.order reflH3, zi 120)

      (* (10) rootDatumToCoxeter, (11) rootDatumToLieAlg, (12) rootDatumToGroupOfLieType, (13) rootDatumToReductiveGroup *)
      val wB3 = L.rootDatumToCoxeter bdg rdB3SC
      val () = expectIntInf ("rootDatumToCoxeter(B3) order = 48", valOf (CoxeterGroup.orderOpt wB3), zi 48)
      val lB3 = L.rootDatumToLieAlg bdg (qCtx, rdB3SC)
      val () = expectInt ("rootDatumToLieAlg(B3) dim = 21", LieAlg.dim lB3, 21)
      val glB3 = L.rootDatumToGroupOfLieType bdg (qCtx, rdB3SC)
      val () = expectInt ("rootDatumToGroupOfLieType(B3) rank = 3", GroupOfLieType.rank glB3, 3)
      val rgB3 = L.rootDatumToReductiveGroup bdg (qCtx, rdB3SC)
      val () = expectInt ("rootDatumToReductiveGroup(B3) dim = 21", RG.dimension rgB3, 21)

      (* (17) lieAlgToRootDatumOpt on stripped sl_3, sp_4, g_2, gl_3, abelian, and negative cases *)
      fun stripLie (l : Q.t LieAlg.t) : Q.t LieAlg.t =
        LieAlg.fromStructureConstants bdg (qCtx, LieAlg.structureConstants l)
      val sl3Strip = stripLie (LieAlg.sl bdg (qCtx, 3))
      val sp4Strip = stripLie (LieAlg.sp bdg (qCtx, 4))
      val g2Strip = stripLie (LieAlg.simpleByName bdg (qCtx, "G2"))
      val gl3Strip = stripLie (LieAlg.gl bdg (qCtx, 3))
      val heis1 = LieAlg.heisenberg (qCtx, 1)
      val so3AnisoLie = RG.lieAlgebra bdg (RG.specialOrthogonal (qCtx, PS.orthogonalRat (RatMat.identity 3)))

      val () =
        case L.lieAlgToRootDatumOpt bdg sl3Strip of
          NONE => Expect.that ("lieAlgToRootDatumOpt(stripped sl_3) = SOME", false)
        | SOME rd => expectStr ("stripped sl_3 -> A2", Cartan.formatName (RootDatum.cartanName rd), "A2")
      val () =
        case L.lieAlgToRootDatumOpt bdg sp4Strip of
          NONE => Expect.that ("lieAlgToRootDatumOpt(stripped sp_4) = SOME", false)
        | SOME rd =>
            expectStr ("stripped sp_4 -> B2 (= C2)",
              Cartan.formatName (Cartan.canonicalizeName (RootDatum.cartanName rd)), "B2")
      val () =
        case L.lieAlgToRootDatumOpt bdg g2Strip of
          NONE => Expect.that ("lieAlgToRootDatumOpt(stripped g_2) = SOME", false)
        | SOME rd => expectStr ("stripped g_2 -> G2", Cartan.formatName (RootDatum.cartanName rd), "G2")
      val () =
        case L.lieAlgToRootDatumOpt bdg gl3Strip of
          NONE => Expect.that ("lieAlgToRootDatumOpt(stripped gl_3) = SOME", false)
        | SOME rd => expectStr ("stripped gl_3 -> A2 T1", Cartan.formatName (RootDatum.cartanName rd), "A2 T1")
      val () = Expect.that ("lieAlgToRootDatumOpt(heisenberg) = NONE",
        not (Option.isSome (L.lieAlgToRootDatumOpt bdg heis1)))
      val () = Expect.that ("lieAlgToRootDatumOpt(anisotropic so_3) = NONE",
        not (Option.isSome (L.lieAlgToRootDatumOpt bdg so3AnisoLie)))

      (* (18) groupOfLieTypeToRootDatum, (19) groupOfLieTypeToLieAlg (split & twisted!) *)
      val () = expectStr ("groupOfLieTypeToRootDatum(B3)",
        Cartan.formatName (RootDatum.cartanName (L.groupOfLieTypeToRootDatum glB3)), "B3")
      val lB3FromGL = L.groupOfLieTypeToLieAlg bdg glB3
      val () = expectInt ("groupOfLieTypeToLieAlg(B3) dim = 21", LieAlg.dim lB3FromGL, 21)
      val f9 = FF.init (z3, 2)
      val ff9 = FF.finiteFieldCtx f9
      val g2A2 = GroupOfLieType.overFiniteField bdg (RootDatum.fromName bdg ("2A2", RootDatum.SC), ff9)
      val l2A2 = L.groupOfLieTypeToLieAlg bdg g2A2
      val () = expectInt ("groupOfLieTypeToLieAlg(twisted 2A2) dim = 8", LieAlg.dim l2A2, 8)

      (* (20) reductiveGroupToRootDatum, (21) reductiveGroupToLieAlg, (22) reductiveGroupToGroupOfLieTypeOpt *)
      val () = expectStr ("reductiveGroupToRootDatum(B3)",
        Cartan.formatName (RootDatum.cartanName (L.reductiveGroupToRootDatum bdg rgB3)), "B3")
      val () = expectInt ("reductiveGroupToLieAlg(B3) dim = 21",
        LieAlg.dim (L.reductiveGroupToLieAlg bdg rgB3), 21)
      val () = Expect.that ("reductiveGroupToGroupOfLieTypeOpt(B3) = SOME",
        Option.isSome (L.reductiveGroupToGroupOfLieTypeOpt bdg rgB3))

      (* (23) dualRootSys and dualRootDatum (Langlands duality B_3 <-> C_3, SC <-> Adjoint) *)
      val rsB3Dual = L.dualRootSys rsB3
      val () = expectStr ("dualRootSys(B3) = C3", Cartan.formatName (RootSys.cartanName rsB3Dual), "C3")
      val () = expectStr ("dualRootSys(dualRootSys(B3)) = B3",
        Cartan.formatName (RootSys.cartanName (L.dualRootSys rsB3Dual)), "B3")
      val rdC3Adj = L.dualRootDatum rdB3SC
      val () = expectStr ("Langlands dualRootDatum(B3_SC) = C3",
        Cartan.formatName (RootDatum.cartanName rdC3Adj), "C3")
      val () = Expect.that ("Langlands dual swaps SC -> Adjoint", RootDatum.isAdjoint rdC3Adj)
      val rdB3Back = L.dualRootDatum rdC3Adj
      val () = Expect.that ("Langlands dual is involutive (B3_SC)",
        Cartan.formatName (RootDatum.cartanName rdB3Back) = "B3"
        andalso RootDatum.isSimplyConnected rdB3Back)
    in
      ()
    end

  (* ---- Test 6: Domain / RingMismatch / Edge-Case Error Handling ---- *)

  fun testErrorsAndEdgeCases () =
    let
      val f5 = FF.init (z5, 1)
      val c5 = FF.fieldCtx f5
      val f7 = FF.init (z7, 1)
      val c7 = FF.fieldCtx f7
      val degenPS = PS.orthogonalSym (qCtx, diagQMat [1, 0])
      val sympPS = PS.symplectic (qCtx, qMat [[0, 1], [~1, 0]])
      val orthPS = PS.orthogonalRat (RatMat.identity 3)

      val () = expectMathError ("GL_0 raises Domain", E.Domain, fn () => RG.generalLinear (qCtx, 0))
      val () = expectMathError ("SL_1 raises Domain", E.Domain, fn () => RG.specialLinear (qCtx, 1))
      val () = expectMathError ("Sp_3 (odd) raises Domain", E.Domain, fn () => RG.symplectic (qCtx, 3))
      val () = expectMathError ("Sp_0 raises Domain", E.Domain, fn () => RG.symplectic (qCtx, 0))
      val () = expectMathError ("orthogonal degenerate raises Domain", E.Domain, fn () => RG.orthogonal (qCtx, degenPS))
      val () = expectMathError ("orthogonal on symplectic raises Domain", E.Domain, fn () => RG.orthogonal (qCtx, sympPS))
      val () = expectMathError ("unitary on orthogonal raises Domain", E.Domain, fn () => RG.unitary (qCtx, orthPS))
      val () = expectMathError ("fromPolarForm degenerate raises Domain", E.Domain,
        fn () => RG.fromPolarForm (degenPS, {special = false}))
      val () = expectMathError ("torus(-1) raises Domain", E.Domain, fn () => RG.torus (qCtx, ~1))
      val () = expectMathError ("quaternion a=0 raises Domain", E.Domain,
        fn () => RG.fromQuaternionInnerForm bdg (qCtx, (Q.zero, Q.one), 1))
      val () = expectMathError ("quaternion b=0 raises Domain", E.Domain,
        fn () => RG.fromQuaternionInnerForm bdg (qCtx, (Q.one, Q.zero), 1))
      val () = expectMathError ("quaternion n=0 raises Domain", E.Domain,
        fn () => RG.fromQuaternionInnerForm bdg (qCtx, (Q.one, Q.one), 0))
      val () = expectMathError ("directProduct mismatched fields raises RingMismatch", E.RingMismatch,
        fn () => RG.directProduct (RG.specialLinear (c5, 2), RG.specialLinear (c7, 2)))
      val () = expectMathError ("fromRootDatum non-reduced BC2 raises Domain", E.Domain,
        fn () => RG.fromRootDatum bdg (qCtx, RootDatum.nonReducedBC bdg (2, RootDatum.Adjoint)))
      val () = expectMathError ("Lie.bundleFromName twisted 2A2 raises Domain", E.Domain,
        fn () => L.bundleFromName bdg (qCtx, "2A2", RootDatum.SC))
      val () = expectMathError ("Lie.cartanToRootSys infinite A1~ raises Domain", E.Domain,
        fn () => L.cartanToRootSys bdg (Cartan.fromNameString "A1~"))
      val () = expectMathError ("Lie.rootSysToRootDatum non-cryst H3 raises Domain", E.Domain,
        fn () => L.rootSysToRootDatum bdg (RootSys.fromName bdg "H3", RootDatum.SC))

      (* Edge cases: GL_1 = T_1, torus 0, SO_1, SO_2 (split & non-split) *)
      val gl1 = RG.generalLinear (qCtx, 1)
      val () = expectInt ("GL_1 dim=1, rank=1, ssRank=0", RG.dimension gl1 + RG.rank gl1 * 10 + RG.semisimpleRank gl1 * 100, 11)
      val t0 = RG.torus (qCtx, 0)
      val () = expectInt ("torus 0 dim=0, rank=0", RG.dimension t0 + RG.rank t0, 0)
      val () = Expect.that ("torus 0 isSemisimple", RG.isSemisimple t0 andalso not (RG.isSimple t0))
      val so2Aniso = RG.specialOrthogonal (qCtx, PS.orthogonalRat (RatMat.identity 2))
      val () = Expect.that ("SO_2(I_2) non-split 1D torus: rank=1, ssRank=0, relRank=0, OuterForm, qs",
        RG.rank so2Aniso = 1 andalso RG.semisimpleRank so2Aniso = 0 andalso RG.relativeRank so2Aniso = 0
        andalso RG.formTwist so2Aniso = RG.OuterForm andalso RG.isQuasiSplit so2Aniso
        andalso not (RG.isSplit so2Aniso))
      val so2Split = RG.specialOrthogonal (qCtx, PS.orthogonalRat (RatMat.fromRows (hypPlaneQ ())))
      val () = Expect.that ("SO_2(H) split 1D torus: rank=1, relRank=1, isSplit",
        RG.rank so2Split = 1 andalso RG.relativeRank so2Split = 1 andalso RG.isSplit so2Split)
    in
      ()
    end

  val tests =
    Test.describe "math/lie/reductive_lie"
      [Test.it "classical-split-groups" testClassicalSplitGroups,
       Test.it "non-split-orthogonal-forms" testNonSplitOrthogonalForms,
       Test.it "quaternion-inner-forms" testQuaternionInnerForms,
       Test.it "unitary-outer-forms" testUnitaryOuterForms,
       Test.it "lie-bundles-and-23-conversions" testLieBundlesAndConversions,
       Test.it "errors-and-edge-cases" testErrorsAndEdgeCases]
end

structure ReductiveLieTestMain =
  Main (struct val name = "math/lie/reductive_lie" val tests = ReductiveLieTest.tests end)
val () = ReductiveLieTestMain.main ()
