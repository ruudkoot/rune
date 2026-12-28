(* libraries: test/unit test/property rational math/algebra math/nt math/poly math/linalg math/realinf math/nf math/curve math/modform math/lfun *)
(* QuickCheck property laws for lib/math/lfun:
   1. LFun.an multiplicativity a_{mn} = a_m * a_n for gcd(m,n)=1 across Dirichlet, Ell, ModForm, Hgm.
   2. LFun.mul / LFun.divL Dirichlet product/quotient identity on an.
   3. LFun.shift shifts an by n^d and weight by 2*d.
   4. Hgm.cyclo / Hgm.alpha / Hgm.gamma roundtrips & eulerFactor degree = #degree (params h). *)
structure LFunPropsTests =
struct
  structure R = Rational
  structure Z = IntInf
  structure RB = RealBall
  structure CB = ComplexBall
  structure ZS = ZnStar
  structure MF = ModForm

  val P = 64

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 60,
        maxDiscards = cases * 5,
        maxShrinks = 500,
        exhaustiveBelow = 0,
        smallScope = 12
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun z (n : int) : Z.int = Z.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun gcdInt (a : int, b : int) : int =
    if b = 0 then Int.abs a else gcdInt (b, a mod b)

  fun cbClose (a : CB.t, b : CB.t) : bool =
    let
      val tol = RB.mul2Exp (RB.one, z ~42)
    in
      CB.isFinite a andalso CB.isFinite b andalso
      RB.provablyLe (CB.abs P (CB.sub P (a, b)), tol)
    end

  val lfunBank : (string * LFun.t * CB.t vector) vector =
    let
      val g5 = ZS.init (z 5)
      val chi5 = ZS.conreyChar (g5, z 2)
      val lDir = LFun.fromDirichlet (g5, chi5)

      val e11 = Ell.initQ {
        model = {a1 = R.zero, a2 = R.fromInt ~1, a3 = R.one,
                 a4 = R.fromInt ~10, a6 = R.fromInt ~20},
        prec = P
      }
      val lEll = LFun.fromEll e11

      val s12 = MF.init ({level = 1, weight = R.fromInt 12,
                          nebentypus = (ZS.init (z 1), ZS.conreyChar (ZS.init (z 1), z 1))},
                         MF.NewCuspidal)
      val lMf = LFun.fromMf (s12, MF.delta ())

      val h1 = Hgm.init ([1, 1], [2, 2])
      val lHgm = Hgm.toLFun (h1, R.fromInt 4)

      val raw = [
        ("dirichlet", lDir),
        ("ell", lEll),
        ("modform", lMf),
        ("hgm", lHgm)
      ]
    in
      Vector.fromList (List.map (fn (nm, l) => (nm, l, LFun.an P (l, 36))) raw)
    end

  (* Law 1: LFun.an multiplicativity a_{mn} = a_m * a_n for gcd(m,n)=1 *)
  fun lawLFunAnMultiplicative () =
    let
      val gen = Gen.triple (Gen.intRange (0, Vector.length lfunBank - 1),
                            Gen.intRange (1, 6),
                            Gen.intRange (1, 6))
      fun show (li, m, n) =
        #1 (Vector.sub (lfunBank, li)) ^ " m=" ^ Int.toString m ^ " n=" ^ Int.toString n
    in
      runProp ("lfun-an-multiplicative", 60,
        Prop.forAllGen (gen, show) (fn (li, m, nRaw) =>
          let
            val (_, _, anVec) = Vector.sub (lfunBank, li)
            val n = if gcdInt (m, nRaw) = 1 then nRaw else 1
            val a1 = Vector.sub (anVec, 0)
            val am = Vector.sub (anVec, m - 1)
            val an = Vector.sub (anVec, n - 1)
            val amn = Vector.sub (anVec, m * n - 1)
          in
            Prop.holds (cbClose (a1, CB.one) andalso cbClose (amn, CB.mul P (am, an)))
          end))
    end

  (* Law 2: LFun.mul / LFun.divL Dirichlet convolution & quotient identity on an *)
  val mulDivBank : (CB.t vector * CB.t vector * CB.t vector * CB.t vector) vector =
    let
      val lz = LFun.riemannZeta ()
      val g4 = ZS.init (z 4)
      val lChi4 = LFun.fromDirichlet (g4, ZS.conreyChar (g4, z 3))
      val (_, lDir, _) = Vector.sub (lfunBank, 0)
      val (_, lEll, _) = Vector.sub (lfunBank, 1)
      val (_, lHgm, _) = Vector.sub (lfunBank, 3)
      val lHgm0 = Hgm.toLFun (Hgm.init ([2], [1]), R.fromInt 2)
      val e37 = Ell.initQ {
        model = {a1 = R.zero, a2 = R.zero, a3 = R.one,
                 a4 = R.fromInt ~1, a6 = R.zero},
        prec = P
      }
      val lEll37 = LFun.fromEll e37
      fun mkPair (l1, l2) =
        let
          val prod = LFun.mul (l1, l2)
          val quot = LFun.divL (prod, l2)
        in
          (LFun.an P (l1, 20), LFun.an P (l2, 20),
           LFun.an P (prod, 20), LFun.an P (quot, 20))
        end
    in
      Vector.fromList [
        mkPair (lz, lChi4),
        mkPair (lDir, lHgm0),
        mkPair (lEll, lHgm),
        mkPair (lEll, lEll37)
      ]
    end

  fun lawLFunMulDivAn () =
    let
      val gen = Gen.pair (Gen.intRange (0, Vector.length mulDivBank - 1), Gen.intRange (1, 20))
      fun show (pi, n) = "pi=" ^ Int.toString pi ^ " n=" ^ Int.toString n
    in
      runProp ("lfun-mul-div-an", 60,
        Prop.forAllGen (gen, show) (fn (pi, n) =>
          let
            val (an1, an2, anProd, anQuot) = Vector.sub (mulDivBank, pi)
            fun dirichletConv k =
              let
                fun loop (d, acc) =
                  if d > k then acc
                  else if k mod d = 0 then
                    let
                      val term = CB.mul P (Vector.sub (an1, d - 1), Vector.sub (an2, (k div d) - 1))
                    in
                      loop (d + 1, CB.add P (acc, term))
                    end
                  else loop (d + 1, acc)
              in
                loop (1, CB.zero)
              end
            val convOk = cbClose (Vector.sub (anProd, n - 1), dirichletConv n)
            val divOk = cbClose (Vector.sub (anQuot, n - 1), Vector.sub (an1, n - 1))
          in
            Prop.holds (convOk andalso divOk)
          end))
    end

  (* Law 3: LFun.shift shifts an by n^d and weight by 2*d *)
  val shiftShifts : R.t vector = Vector.fromList [
    R.fromInt ~1, R.zero, R.one, R.fromInt 2, q (1, 2)
  ]

  val shiftPrecomp : (int * int * CB.t vector * CB.t vector * R.t) vector =
    let
      fun mk (li, si) =
        let
          val (_, l, baseAn) = Vector.sub (lfunBank, li)
          val d = Vector.sub (shiftShifts, si)
          val lSh = LFun.shift (l, d)
          val w0 = #weight (LFun.params l)
          val wSh = #weight (LFun.params lSh)
          val anSh = LFun.an P (lSh, 20)
        in
          (w0, wSh, baseAn, anSh, d)
        end
    in
      Vector.fromList [
        mk (0, 0), mk (0, 2), mk (0, 4),
        mk (1, 1), mk (1, 2), mk (1, 3),
        mk (2, 0), mk (2, 2),
        mk (3, 2), mk (3, 4)
      ]
    end

  fun lawLFunShift () =
    let
      val gen = Gen.pair (Gen.intRange (0, Vector.length shiftPrecomp - 1), Gen.intRange (1, 20))
      fun show (ci, n) = "ci=" ^ Int.toString ci ^ " n=" ^ Int.toString n
    in
      runProp ("lfun-shift-an", 60,
        Prop.forAllGen (gen, show) (fn (ci, n) =>
          let
            val (w0, wSh, baseAn, anSh, d) = Vector.sub (shiftPrecomp, ci)
            val twoD = IntInf.toInt (Rational.num (R.+ (d, d)))
            val weightOk = (wSh = w0 + twoD)
            val nPow = RealElem.pow 128 (RB.fromInt n, RB.fromRational 128 d)
            val expected = CB.scale P (nPow, Vector.sub (baseAn, n - 1))
            val got = Vector.sub (anSh, n - 1)
          in
            Prop.holds (weightOk andalso cbClose (got, expected))
          end))
    end

  (* Law 4: Hgm.cyclo / Hgm.alpha / Hgm.gamma roundtrips & eulerFactor degree = #degree (params h) *)
  val hgmBank : Hgm.t vector = Vector.fromList (
    Hgm.byDegree (1, NONE) @
    Hgm.byDegree (2, SOME 1) @
    [Hgm.init ([1, 1], [2, 2]),
     Hgm.init ([4], [3]),
     Hgm.init ([1, 1, 1], [2, 2, 2]),
     Hgm.init ([5], [1, 1, 1, 1])]
  )

  val goodPrimes : Z.int vector = Vector.fromList [z 5, z 7, z 11, z 13, z 17, z 19]
  val tVals : R.t vector = Vector.fromList [R.fromInt 2, R.fromInt 4, q (1, 2), q (3, 2), R.fromInt ~3]

  fun evalGammaIdentity (gammaPairs : (int * int) list, cycA : int list, cycB : int list) : bool =
    let
      val weightedSum = List.foldl (fn ((v, c), acc) => acc + v * c) 0 gammaPairs
      val allPosV = List.all (fn (v, _) => v > 0) gammaPairs
      fun powRat (b : R.t, e : int) : R.t =
        if e >= 0 then R.pow (b, e) else R.inv (R.pow (b, ~e))
      fun cyclotomicAt (n : int, x : int) : R.t =
        let
          val xR = R.fromInt x
          fun divisorsOf k = List.filter (fn d => k mod d = 0) (List.tabulate (k, fn i => i + 1))
          fun mobius d =
            let
              fun loop (m, p, sign) =
                if m = 1 then sign
                else if m mod p = 0 then
                  if (m div p) mod p = 0 then 0
                  else loop (m div p, p + 1, ~sign)
                else loop (m, p + 1, sign)
            in
              loop (d, 2, 1)
            end
        in
          List.foldl (fn (d, acc) =>
            let
              val mu = mobius (n div d)
              val term = R.- (R.pow (xR, d), R.one)
            in
              if mu = 1 then R.* (acc, term)
              else if mu = ~1 then R./ (acc, term)
              else acc
            end) R.one (divisorsOf n)
        end
      val lhs = List.foldl (fn ((v, c), acc) =>
        R.* (acc, powRat (R.- (R.pow (R.fromInt 3, v), R.one), c))) R.one gammaPairs
      val rhsNum = List.foldl (fn (a, acc) => R.* (acc, cyclotomicAt (a, 3))) R.one cycA
      val rhsDen = List.foldl (fn (b, acc) => R.* (acc, cyclotomicAt (b, 3))) R.one cycB
      val rhs = R./ (rhsNum, rhsDen)
    in
      allPosV andalso weightedSum = 0 andalso lhs = rhs
    end

  fun lawHgmRoundtripsAndEuler () =
    let
      val gen = Gen.triple (Gen.intRange (0, Vector.length hgmBank - 1),
                            Gen.intRange (0, Vector.length tVals - 1),
                            Gen.intRange (0, Vector.length goodPrimes - 1))
      fun show (hi, ti, pi) =
        "hi=" ^ Int.toString hi ^ " t=" ^ R.toString (Vector.sub (tVals, ti)) ^
        " p=" ^ Z.toString (Vector.sub (goodPrimes, pi))
      fun isSortedNonDec v =
        let val n = Vector.length v in
          List.all (fn i => R.<= (Vector.sub (v, i), Vector.sub (v, i + 1)))
                   (List.tabulate (Int.max (0, n - 1), fn i => i))
        end
      fun inUnitInterval v =
        Vector.all (fn x => R.>= (x, R.zero) andalso R.<= (x, R.one)) v
      fun mConstFromGamma (gammaPairs : (int * int) list) : R.t =
        let
          fun powRat (b : R.t, e : int) : R.t =
            if e >= 0 then R.pow (b, e) else R.inv (R.pow (b, ~e))
        in
          List.foldl (fn ((v, c), acc) => R.* (acc, powRat (R.fromInt v, v * c))) R.one gammaPairs
        end
    in
      runProp ("lfun-hgm-roundtrips-euler", 30,
        Prop.forAllGen (gen, show) (fn (hi, ti, pi) =>
          let
            val h = Vector.sub (hgmBank, hi)
            val pm = Hgm.params h
            val deg = #degree pm
            val (cA, cB) = Hgm.cyclo h
            val hRebuilt = Hgm.init (cA, cB)
            val hDual = Hgm.init (cB, cA)
            val pmDual = Hgm.params hDual
            val (al, be) = Hgm.alpha h
            val (al2, be2) = Hgm.alpha hRebuilt
            val gam = Hgm.gamma h
            val gam2 = Hgm.gamma hRebuilt
            val roundtripOk =
              Hgm.params hRebuilt = pm andalso
              al = al2 andalso be = be2 andalso
              gam = gam2 andalso
              Hgm.cyclo hRebuilt = (cA, cB) andalso
              #mConst pm = mConstFromGamma gam andalso
              #mConst pmDual = R.inv (#mConst pm) andalso
              #degree pmDual = deg andalso
              #weight pmDual = #weight pm
            val alphaOk =
              Vector.length al = deg andalso
              Vector.length be = deg andalso
              isSortedNonDec al andalso isSortedNonDec be andalso
              inUnitInterval al andalso inUnitInterval be
            val gammaOk = evalGammaIdentity (gam, cA, cB)

            val tVal = Vector.sub (tVals, ti)
            val tInv = R.inv tVal
            val p = Vector.sub (goodPrimes, pi)
            val mDen = R.den (#mConst pm)
            val mNum = R.num (#mConst pm)
            val tNum = R.num tVal
            val tDen = R.den tVal
            val tm1Num = R.num (R.- (tVal, R.one))
            val isGoodPrime =
              Z.rem (mDen, p) <> z 0 andalso Z.rem (mNum, p) <> z 0 andalso
              Z.rem (tNum, p) <> z 0 andalso Z.rem (tDen, p) <> z 0 andalso
              Z.rem (tm1Num, p) <> z 0
            val eulerOk =
              if not isGoodPrime then true
              else
                let
                  val ef = Hgm.eulerFactor (h, tVal, p)
                  val efDual = Hgm.eulerFactor (hDual, tInv, p)
                  val ap = Hgm.coef (h, tVal, p)
                  val apDual = Hgm.coef (hDual, tInv, p)
                  val csOk =
                    if Z.<= (p, z 11) then
                      let
                        val cs = Hgm.coefs (h, tVal, 11)
                        val csDual = Hgm.coefs (hDual, tInv, 11)
                      in
                        cs = csDual andalso Vector.sub (cs, Z.toInt p - 1) = ap
                      end
                    else true
                in
                  IntPoly.degree ef = deg andalso
                  IntPoly.coeff (ef, 0) = z 1 andalso
                  IntPoly.coeff (ef, 1) = Z.~ ap andalso
                  ef = efDual andalso
                  ap = apDual andalso
                  csOk
                end
          in
            Prop.holds (roundtripOk andalso alphaOk andalso gammaOk andalso eulerOk)
          end))
    end

  val tests =
    Test.describe "math/lfun/props"
      [Test.it "law-lfun-an-multiplicative" lawLFunAnMultiplicative,
       Test.it "law-lfun-mul-div-an" lawLFunMulDivAn,
       Test.it "law-lfun-shift-an" lawLFunShift,
       Test.it "law-hgm-roundtrips-euler" lawHgmRoundtripsAndEuler]
end

structure LFunPropsTestsMain =
  Main (struct val name = "math/lfun/props" val tests = LFunPropsTests.tests end)
val () = LFunPropsTestsMain.main ()
