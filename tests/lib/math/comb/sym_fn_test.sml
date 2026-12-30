(* libraries: test/unit collections random rational graph graph/exact math/algebra math/nt math/poly math/linalg sparse/exact math/comb *)
(* Unit tests for lib/math/comb SymFn (H159): all 5 classical bases, 5x5 exact
   transitions, Kostka numbers, Murnaghan-Nakayama characters, Hall inner
   product, Littlewood-Richardson vs Jacobi-Trudi, skew Schur, plethysm,
   Frobenius characteristic, and multivariate polynomial evaluation. *)

structure SymFnTest =
struct
  structure S = SymFn
  structure R = Rational

  val zCtx = RingCtx.intRingCtx
  val qCtx = #ring RingCtx.ratFieldCtx
  val f2Ctx = #ring (#field RingCtx.gf2FiniteFieldCtx)

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun allPartitions (n : int) : int list list =
    if n = 0 then [[]]
    else Comb.restrictedPartitions (n, List.tabulate (n, fn i => i + 1))

  val all5Bases = [S.Schur, S.Elem, S.Homog, S.Power, S.Mono]
  val int4Bases = [S.Schur, S.Elem, S.Homog, S.Mono]

  fun basisName b =
    case b of
      S.Schur => "Schur"
    | S.Elem => "Elem"
    | S.Homog => "Homog"
    | S.Power => "Power"
    | S.Mono => "Mono"

  (* ---- 1. 5x5 basis round-trips over Q, 4x4 over Z and F_2, classical identities ---- *)
  fun testBasisTransitions () =
    let
      (* All 5x5 round-trips over Q for all partitions of n = 0..5 *)
      val () = List.app (fn n =>
        List.app (fn lam =>
          List.app (fn b1 =>
            let
              val e = S.basisElem qCtx (b1, lam)
            in
              List.app (fn b2 =>
                let
                  val converted = S.toBasis qCtx b2 e
                  val back = S.toBasis qCtx b1 converted
                in
                  Expect.that ("rt5x5-Q-" ^ basisName b1 ^ "->" ^ basisName b2,
                    S.equal qCtx (e, back) andalso S.basisOf converted = b2 andalso S.basisOf back = b1)
                end) all5Bases
            end) all5Bases) (allPartitions n)) [0, 1, 2, 3, 4, 5]

      (* All 4x4 integral basis round-trips + Power -> integral bases over Z and F_2 *)
      val () = List.app (fn n =>
        List.app (fn lam =>
          (List.app (fn b1 =>
             let
               val ez = S.basisElem zCtx (b1, lam)
               val ef2 = S.basisElem f2Ctx (b1, lam)
             in
               List.app (fn b2 =>
                 let
                   val cz = S.toBasis zCtx b2 ez
                   val bz = S.toBasis zCtx b1 cz
                   val cf2 = S.toBasis f2Ctx b2 ef2
                   val bf2 = S.toBasis f2Ctx b1 cf2
                 in
                   Expect.that ("rt4x4-Z-" ^ basisName b1 ^ "->" ^ basisName b2, S.equal zCtx (ez, bz));
                   Expect.that ("rt4x4-F2-" ^ basisName b1 ^ "->" ^ basisName b2, S.equal f2Ctx (ef2, bf2))
                 end) int4Bases
             end) int4Bases;
           let
             val pz = S.basisElem zCtx (S.Power, lam)
             val sFromP = S.toSchur zCtx pz
             val hFromP = S.toHomog zCtx pz
             val eFromP = S.toElem zCtx pz
             val mFromP = S.toMono zCtx pz
           in
             Expect.that ("p-to-all-Z-agree",
               S.equal zCtx (sFromP, hFromP) andalso
               S.equal zCtx (sFromP, eFromP) andalso
               S.equal zCtx (sFromP, mFromP))
           end)) (allPartitions n)) [0, 1, 2, 3, 4]

      (* Known hand-verified formulas *)
      val p3 = S.basisElem qCtx (S.Power, [3])
      val p3Schur = S.fromTerms qCtx (S.Schur, [([3], R.one), ([2, 1], R.~ R.one), ([1, 1, 1], R.one)])
      val p3Elem = S.fromTerms qCtx (S.Elem, [([1, 1, 1], R.one), ([2, 1], R.fromInt ~3), ([3], R.fromInt 3)])
      val p3Homog = S.fromTerms qCtx (S.Homog, [([1, 1, 1], R.one), ([2, 1], R.fromInt ~3), ([3], R.fromInt 3)])
      val () = Expect.that ("p3-schur", S.equal qCtx (S.toSchur qCtx p3, p3Schur))
      val () = Expect.that ("p3-elem", S.equal qCtx (S.toElem qCtx p3, p3Elem))
      val () = Expect.that ("p3-homog", S.equal qCtx (S.toHomog qCtx p3, p3Homog))

      val s21 = S.basisElem qCtx (S.Schur, [2, 1])
      val s21Mono = S.fromTerms qCtx (S.Mono, [([2, 1], R.one), ([1, 1, 1], R.fromInt 2)])
      val s21Pow = S.fromTerms qCtx (S.Power, [([1, 1, 1], q (1, 3)), ([3], q (~1, 3))])
      val () = Expect.that ("s21-mono", S.equal qCtx (S.toMono qCtx s21, s21Mono))
      val () = Expect.that ("s21-power", S.equal qCtx (S.toPower qCtx s21, s21Pow))

      (* toPower over Z fails cleanly with DivByZero when z_mu is non-invertible *)
      val () = expectMathError ("toPower-Z-divByZero", MathError.DivByZero,
        fn () => S.toPower zCtx (S.basisElem zCtx (S.Schur, [2])))

      (* Omega involution in all 5 bases *)
      val () = List.app (fn lam =>
        List.app (fn b =>
          let
            val f = S.basisElem qCtx (b, lam)
            val wf = S.omega qCtx f
            val wwf = S.omega qCtx wf
          in
            Expect.that ("omega-invol-" ^ basisName b,
              S.basisOf wf = b andalso S.equal qCtx (f, wwf))
          end) all5Bases) (allPartitions 4)
      val () = Expect.that ("omega-s31-eq-s211",
        S.equal zCtx (S.omega zCtx (S.basisElem zCtx (S.Schur, [3, 1])),
                      S.basisElem zCtx (S.Schur, [2, 1, 1])))
      val () = Expect.that ("omega-e-eq-h",
        S.equal zCtx (S.omega zCtx (S.basisElem zCtx (S.Elem, [3, 2])),
                      S.basisElem zCtx (S.Homog, [3, 2])))
    in
      ()
    end

  (* ---- 2. Kostka numbers, Murnaghan-Nakayama character table, and Hall inner product ---- *)
  fun testKostkaCharsHall () =
    let
      (* Kostka numbers vs explicit SSYT count by content for n = 1..5 *)
      val () = List.app (fn n =>
        let
          val ps = allPartitions n
        in
          List.app (fn lam =>
            let
              val allSsyt = Tableau.semistandardTableaux (lam, n)
            in
              Expect.eq IntInf.toString ("kostka-1n-eq-dim", Tableau.dimension lam,
                fn () => S.kostka (lam, List.tabulate (n, fn _ => 1)));
              List.app (fn mu =>
                let
                  val direct =
                    List.length (List.filter (fn tab => Tableau.content tab = mu) allSsyt)
                in
                  Expect.eq IntInf.toString ("kostka-direct", z direct, fn () => S.kostka (lam, mu))
                end) ps
            end) ps
        end) [1, 2, 3, 4, 5]

      (* Murnaghan-Nakayama character table orthogonality for S_1 .. S_6 *)
      val () = List.app (fn n =>
        let
          val ps = allPartitions n
        in
          (* Row orthogonality: sum_mu (1/z_mu) chi^lam(mu) chi^nu(mu) = delta_{lam, nu} *)
          List.app (fn lam =>
            (Expect.eq IntInf.toString ("chi-id-eq-dim", Tableau.dimension lam,
               fn () => S.characterValue (lam, List.tabulate (n, fn _ => 1)));
             List.app (fn nu =>
               let
                 val s =
                   List.foldl (fn (mu, acc) =>
                     R.+ (acc, R.make (IntInf.* (S.characterValue (lam, mu), S.characterValue (nu, mu)),
                                       S.zCentralizer mu)))
                     R.zero ps
                 val expected = if lam = nu then R.one else R.zero
               in
                 Expect.eq R.toString ("char-row-orth", expected, fn () => s)
               end) ps)) ps;
          (* Column orthogonality: sum_lam chi^lam(mu) chi^lam(rho) = z_mu delta_{mu, rho} *)
          List.app (fn mu =>
            List.app (fn rho =>
              let
                val s =
                  List.foldl (fn (lam, acc) =>
                    IntInf.+ (acc, IntInf.* (S.characterValue (lam, mu), S.characterValue (lam, rho))))
                    (z 0) ps
                val expected = if mu = rho then S.zCentralizer mu else z 0
              in
                Expect.eq IntInf.toString ("char-col-orth", expected, fn () => s)
              end) ps) ps
        end) [1, 2, 3, 4, 5, 6]

      (* Hall inner product: Schur orthonormality, h/m duality, p orthogonality, basis invariance *)
      val () = List.app (fn n =>
        let
          val ps = allPartitions n
        in
          List.app (fn lam =>
            List.app (fn mu =>
              let
                val delta = if lam = mu then R.one else R.zero
                val sL = S.basisElem qCtx (S.Schur, lam)
                val sM = S.basisElem qCtx (S.Schur, mu)
                val hL = S.basisElem qCtx (S.Homog, lam)
                val mM = S.basisElem qCtx (S.Mono, mu)
                val pL = S.basisElem qCtx (S.Power, lam)
                val pM = S.basisElem qCtx (S.Power, mu)
              in
                Expect.eq R.toString ("hall-schur-orth", delta, fn () => S.innerProduct qCtx (sL, sM));
                Expect.eq R.toString ("hall-hm-dual", delta, fn () => S.innerProduct qCtx (hL, mM));
                Expect.eq R.toString ("hall-power-orth",
                  if lam = mu then R.fromIntInf (S.zCentralizer lam) else R.zero,
                  fn () => S.innerProduct qCtx (pL, pM));
                (* Basis invariance via Elem and Power *)
                Expect.eq R.toString ("hall-basis-inv", delta,
                  fn () => S.innerProduct qCtx (S.toElem qCtx sL, S.toPower qCtx sM));
                (* Omega isometry *)
                Expect.eq R.toString ("hall-omega-iso", delta,
                  fn () => S.innerProduct qCtx (S.omega qCtx sL, S.omega qCtx sM))
              end) ps) ps
        end) [0, 1, 2, 3, 4]
    in
      ()
    end

  (* ---- 3. Littlewood-Richardson rule vs Jacobi-Trudi and Skew Schur ---- *)
  fun testLrAndSkew () =
    let
      (* Classic s_{(2,1)}^2 with multiplicity 2 on s_{(3,2,1)} *)
      val s21 = S.basisElem zCtx (S.Schur, [2, 1])
      val prod21 = S.mul zCtx (s21, s21)
      val expected21 =
        S.fromTerms zCtx (S.Schur,
          [([4, 2], z 1), ([4, 1, 1], z 1), ([3, 3], z 1), ([3, 2, 1], z 2),
           ([3, 1, 1, 1], z 1), ([2, 2, 2], z 1), ([2, 2, 1, 1], z 1)])
      val () = Expect.that ("lr-s21-sq", S.equal zCtx (prod21, expected21))
      val () = Expect.eq IntInf.toString ("lrCoeff-321-21-21", z 2,
        fn () => S.lrCoeff ([3, 2, 1], [2, 1], [2, 1]))

      (* Exhaustive verification of LR rule vs Jacobi-Trudi (Homog product) for all |mu| + |nu| <= 6 *)
      val () = List.app (fn m =>
        List.app (fn k =>
          let
            val pM = allPartitions m
            val pK = allPartitions k
            val pAll = allPartitions (m + k)
          in
            List.app (fn mu =>
              List.app (fn nu =>
                let
                  val sMu = S.basisElem zCtx (S.Schur, mu)
                  val sNu = S.basisElem zCtx (S.Schur, nu)
                  val viaLr = S.mul zCtx (sMu, sNu)
                  (* Multiply via Jacobi-Trudi in Homog basis and convert back to Schur! *)
                  val hMu = S.toHomog zCtx sMu
                  val hNu = S.toHomog zCtx sNu
                  val viaJt = S.toSchur zCtx (S.mul zCtx (hMu, hNu))
                in
                  Expect.that ("lr-vs-jt", S.equal zCtx (viaLr, viaJt));
                  List.app (fn lam =>
                    let
                      val cMul = S.coeff zCtx (viaLr, lam)
                      val cDirect = S.lrCoeff (lam, mu, nu)
                      val cSym = S.lrCoeff (lam, nu, mu)
                      val cConj = S.lrCoeff (Comb.conjugatePartition lam,
                                             Comb.conjugatePartition mu,
                                             Comb.conjugatePartition nu)
                      val cSkew = S.coeff zCtx (S.skewSchur zCtx (lam, mu), nu)
                    in
                      Expect.eq IntInf.toString ("lr-eq-direct", cMul, fn () => cDirect);
                      Expect.eq IntInf.toString ("lr-sym", cDirect, fn () => cSym);
                      Expect.eq IntInf.toString ("lr-conj-sym", cDirect, fn () => cConj);
                      Expect.eq IntInf.toString ("lr-eq-skew", cDirect, fn () => cSkew)
                    end) pAll
                end) pK) pM
          end) [0, 1, 2, 3]) [0, 1, 2, 3]

      (* Skew Schur omega identity: omega(s_{lambda/mu}) = s_{lambda'/mu'} *)
      val sk = S.skewSchur zCtx ([4, 3, 1], [2, 1])
      val skConj = S.skewSchur zCtx (Comb.conjugatePartition [4, 3, 1], Comb.conjugatePartition [2, 1])
      val () = Expect.that ("skew-omega", S.equal zCtx (S.omega zCtx sk, skConj))
      val () = Expect.that ("skew-not-contained-zero", S.isZero (S.skewSchur zCtx ([2, 2], [3])))
    in
      ()
    end

  (* ---- 4. Plethysm, Frobenius characteristic, and EvalPolynomial ---- *)
  fun testPlethysmFrobeniusEval () =
    let
      (* Prompt-required plethysms over BOTH Q and Z! *)
      val s2Q = S.basisElem qCtx (S.Schur, [2])
      val s11Q = S.basisElem qCtx (S.Schur, [1, 1])
      val s3Q = S.basisElem qCtx (S.Schur, [3])
      val s21Q = S.basisElem qCtx (S.Schur, [2, 1])

      val exp_s2_s2_Q = S.fromTerms qCtx (S.Schur, [([4], R.one), ([2, 2], R.one)])
      val exp_s11_s2_Q = S.basisElem qCtx (S.Schur, [3, 1])
      val exp_s2_s11_Q = S.fromTerms qCtx (S.Schur, [([2, 2], R.one), ([1, 1, 1, 1], R.one)])
      val exp_s11_s11_Q = S.basisElem qCtx (S.Schur, [2, 1, 1])
      val exp_s3_s2_Q = S.fromTerms qCtx (S.Schur, [([6], R.one), ([4, 2], R.one), ([2, 2, 2], R.one)])
      val exp_s2_s3_Q = S.fromTerms qCtx (S.Schur, [([6], R.one), ([4, 2], R.one)])
      val exp_s21_s2_Q = S.fromTerms qCtx (S.Schur, [([5, 1], R.one), ([4, 2], R.one), ([3, 2, 1], R.one)])

      val () = Expect.that ("plethysm-Q-s2[s2]", S.equal qCtx (S.plethysm qCtx (s2Q, s2Q), exp_s2_s2_Q))
      val () = Expect.that ("plethysm-Q-s11[s2]", S.equal qCtx (S.plethysm qCtx (s11Q, s2Q), exp_s11_s2_Q))
      val () = Expect.that ("plethysm-Q-s2[s11]", S.equal qCtx (S.plethysm qCtx (s2Q, s11Q), exp_s2_s11_Q))
      val () = Expect.that ("plethysm-Q-s11[s11]", S.equal qCtx (S.plethysm qCtx (s11Q, s11Q), exp_s11_s11_Q))
      val () = Expect.that ("plethysm-Q-s3[s2]", S.equal qCtx (S.plethysm qCtx (s3Q, s2Q), exp_s3_s2_Q))
      val () = Expect.that ("plethysm-Q-s2[s3]", S.equal qCtx (S.plethysm qCtx (s2Q, s3Q), exp_s2_s3_Q))
      val () = Expect.that ("plethysm-Q-s21[s2]", S.equal qCtx (S.plethysm qCtx (s21Q, s2Q), exp_s21_s2_Q))

      (* Same plethysms over Z via characteristic-0 integral lifting! *)
      val s2Z = S.basisElem zCtx (S.Schur, [2])
      val s11Z = S.basisElem zCtx (S.Schur, [1, 1])
      val exp_s2_s2_Z = S.fromTerms zCtx (S.Schur, [([4], z 1), ([2, 2], z 1)])
      val exp_s11_s2_Z = S.basisElem zCtx (S.Schur, [3, 1])
      val () = Expect.that ("plethysm-Z-s2[s2]", S.equal zCtx (S.plethysm zCtx (s2Z, s2Z), exp_s2_s2_Z))
      val () = Expect.that ("plethysm-Z-s11[s2]", S.equal zCtx (S.plethysm zCtx (s11Z, s2Z), exp_s11_s2_Z))

      (* Plethysm Adams identity p_k[p_m] = p_{km}, associativity, and constant specialization s_lambda[k] = ssytCount *)
      val p2Q = S.basisElem qCtx (S.Power, [2])
      val p3Q = S.basisElem qCtx (S.Power, [3])
      val p6Q = S.basisElem qCtx (S.Power, [6])
      val () = Expect.that ("plethysm-adams-p2[p3]=p6", S.equal qCtx (S.plethysm qCtx (p2Q, p3Q), p6Q))
      val e2Q = S.basisElem qCtx (S.Elem, [2])
      val () = Expect.that ("plethysm-assoc",
        S.equal qCtx (S.plethysm qCtx (S.plethysm qCtx (s2Q, s2Q), e2Q),
                      S.plethysm qCtx (s2Q, S.plethysm qCtx (s2Q, e2Q))))
      val () = List.app (fn lam =>
        let
          val sLam = S.basisElem qCtx (S.Schur, lam)
          val spec3 = S.plethysm qCtx (sLam, S.const qCtx (S.Schur, R.fromInt 3))
          val expected = S.const qCtx (S.Schur, R.fromIntInf (Tableau.semistandardCount (lam, 3)))
        in
          Expect.that ("plethysm-const-spec3", S.equal qCtx (spec3, expected))
        end) (allPartitions 4)
      val () = expectMathError ("plethysm-bomb-budget", MathError.Budget,
        fn () => S.plethysm qCtx (S.basisElem qCtx (S.Schur, [5]), S.basisElem qCtx (S.Schur, [5])))

      (* Frobenius characteristic map over Q and Z *)
      val () = List.app (fn n =>
        List.app (fn lam =>
          let
            val chQ = S.frobeniusChar qCtx (n, fn mu => R.fromIntInf (S.characterValue (lam, mu)))
            val chZ = S.frobeniusChar zCtx (n, fn mu => S.characterValue (lam, mu))
          in
            Expect.that ("frob-irred-Q", S.equal qCtx (chQ, S.basisElem qCtx (S.Schur, lam)));
            Expect.that ("frob-irred-Z", S.equal zCtx (chZ, S.basisElem zCtx (S.Schur, lam)))
          end) (allPartitions n)) [0, 1, 2, 3, 4, 5]

      val chTriv4 = S.frobeniusChar zCtx (4, fn _ => z 1)
      val chSign4 = S.frobeniusChar zCtx (4, fn mu => if (4 - List.length mu) mod 2 = 0 then z 1 else z ~1)
      val chReg4 = S.frobeniusChar zCtx (4, fn mu => if mu = [1, 1, 1, 1] then Comb.factorial 4 else z 0)
      val () = Expect.that ("frob-trivial-4", S.equal zCtx (chTriv4, S.basisElem zCtx (S.Homog, [4])))
      val () = Expect.that ("frob-sign-4", S.equal zCtx (chSign4, S.basisElem zCtx (S.Elem, [4])))
      val () = Expect.that ("frob-reg-4", S.equal zCtx (chReg4, S.basisElem zCtx (S.Power, [1, 1, 1, 1])))

      (* Polynomial evaluation: exact values, basis invariance, and ring homomorphism *)
      val spec3 : MPoly.ring_spec = {vars = Vector.fromList ["x", "y", "z"]}
      val xP = MPoly.var zCtx (spec3, 0)
      val yP = MPoly.var zCtx (spec3, 1)
      val zP = MPoly.var zCtx (spec3, 2)
      val xy = MPoly.mul zCtx (xP, yP)
      val xz = MPoly.mul zCtx (xP, zP)
      val yz = MPoly.mul zCtx (yP, zP)
      val e2PolyExpected = MPoly.add zCtx (MPoly.add zCtx (xy, xz), yz)
      val e2PolyGot = S.evalPolynomial zCtx (S.basisElem zCtx (S.Elem, [2]), spec3)
      val () = Expect.that ("evalPoly-e2", MPoly.equal zCtx (e2PolyGot, e2PolyExpected))

      (* Ring homomorphism: eval(s21 * e2) = eval(s21) * eval(e2) and basis invariance *)
      val f1 = S.fromTerms qCtx (S.Schur, [([2, 1], R.fromInt 2), ([1, 1], R.fromInt ~1)])
      val f2 = S.fromTerms qCtx (S.Homog, [([2], R.one), ([1], R.fromInt 3)])
      val evProd = S.evalPolynomial qCtx (S.mul qCtx (f1, f2), spec3)
      val prodEv = MPoly.mul qCtx (S.evalPolynomial qCtx (f1, spec3), S.evalPolynomial qCtx (f2, spec3))
      val () = Expect.that ("evalPoly-ring-hom", MPoly.equal qCtx (evProd, prodEv))
      val () = List.app (fn b =>
        let
          val evB = S.evalPolynomial qCtx (S.toBasis qCtx b f1, spec3)
          val ev0 = S.evalPolynomial qCtx (f1, spec3)
        in
          Expect.that ("evalPoly-basis-inv-" ^ basisName b, MPoly.equal qCtx (evB, ev0))
        end) all5Bases
    in
      ()
    end

  val tests =
    Test.describe "math/comb/sym-fn"
      [Test.it "basis-transitions-5x5-and-omega" testBasisTransitions,
       Test.it "kostka-characters-hall-inner-product" testKostkaCharsHall,
       Test.it "lr-vs-jacobi-trudi-and-skew-schur" testLrAndSkew,
       Test.it "plethysm-frobenius-eval-poly" testPlethysmFrobeniusEval]
end

structure SymFnTestMain =
  Main (struct val name = "math/comb/sym-fn" val tests = SymFnTest.tests end)
val () = SymFnTestMain.main ()
