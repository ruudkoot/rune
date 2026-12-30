(* libraries: test/unit test/property rational math/algebra math/nt math/poly math/linalg math/realinf math/nf math/curve math/modform *)
(* QuickCheck property laws for lib/math/modform:
   1. ModForm Hecke commutativity T_m T_n = T_{mn} for gcd(m,n)=1 and T_p eigenvalue preservation.
   2. ModForm sturm zero-testing and mul(f, g) = mul(g, f).
   3. ModSym isSymbol Manin relation invariance, star^2 = I, T_p commutes with star & W_q.
   4. ModSym petersson skew-symmetry <s1, s2> = -<s2, s1>. *)
structure ModFormPropsTests =
struct
  structure R = Rational
  structure Z = IntInf
  structure RP = RatPoly
  structure RM = RatMat
  structure ZS = ZnStar
  structure MF = ModForm
  structure MS = ModSym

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

  fun ratMatEq (a : RM.t, b : RM.t) : bool =
    if RM.rows a <> RM.rows b orelse RM.cols a <> RM.cols b then false
    else
      let
        val diff = RM.subMat (a, b)
        val r = RM.rows diff
        val c = RM.cols diff
        fun checkRow i =
          if i >= r then true
          else
            let
              fun checkCol j =
                if j >= c then true
                else RM.sub (diff, i, j) = R.zero andalso checkCol (j + 1)
            in
              checkCol 0 andalso checkRow (i + 1)
            end
      in
        checkRow 0
      end

  fun trivGroup (n : int) : ZS.group * ZS.dchar =
    let val g = ZS.init (z n) in (g, ZS.conreyChar (g, z 1)) end

  fun conrey (n : int, m : int) : ZS.group * ZS.dchar =
    let val g = ZS.init (z n) in (g, ZS.conreyChar (g, z m)) end

  fun mkParams (n : int, k : int, neb : ZS.group * ZS.dchar) : MF.params =
    {level = n, weight = R.fromInt k, nebentypus = neb}

  val mfSpaces : (MF.params * MF.space * MF.form list * MF.form list) vector =
    let
      fun mk (n, k, neb) =
        let
          val p = mkParams (n, k, neb)
          val s = MF.init (p, MF.NewCuspidal)
          val bs = MF.basis s
          val es = MF.eigenBasis s
        in
          (p, s, bs, es)
        end
    in
      Vector.fromList [
        mk (11, 2, trivGroup 11),
        mk (23, 2, trivGroup 23),
        mk (37, 2, trivGroup 37),
        mk (1, 12, trivGroup 1)
      ]
    end

  val primesSmall : int vector = Vector.fromList [2, 3, 5, 7]

  (* Law 1: ModForm Hecke commutativity T_m T_n = T_{mn} for gcd(m,n)=1 and T_p eigenvalue preservation *)
  fun lawModFormHeckeAndEigen () =
    let
      val gen = Gen.triple (Gen.intRange (0, Vector.length mfSpaces - 1),
                            Gen.pair (Gen.intRange (1, 7), Gen.intRange (1, 7)),
                            Gen.intRange (0, Vector.length primesSmall - 1))
      fun show (si, (m, n), pi) =
        "si=" ^ Int.toString si ^ " m=" ^ Int.toString m ^ " n=" ^ Int.toString n ^
        " p=" ^ Int.toString (Vector.sub (primesSmall, pi))
    in
      runProp ("modform-hecke-comm-eigen", 40,
        Prop.forAllGen (gen, show) (fn (si, (mRaw, nRaw), pi) =>
          let
            val (_, s, bs, es) = Vector.sub (mfSpaces, si)
            val m = mRaw
            val n = if gcdInt (m, nRaw) = 1 then nRaw else 1
            val f = List.nth (bs, (m + n) mod List.length bs)
            val tmn = MF.hecke (s, f, m * n)
            val tmTn = MF.hecke (s, MF.hecke (s, f, n), m)
            val tnTm = MF.hecke (s, MF.hecke (s, f, m), n)
            val commOk = MF.isEqual (tmTn, tmn) andalso MF.isEqual (tnTm, tmn)

            val p = Vector.sub (primesSmall, pi)
            val eig = List.nth (es, (m + pi) mod List.length es)
            val (_, fPoly) = MF.params eig
            val fMod = RP.fromIntPoly fPoly
            val ap = MF.coef (eig, p)
            val tpEig = MF.hecke (s, eig, p)
            val eigenOk =
              List.all (fn k =>
                let
                  val lhs = MF.coef (tpEig, k)
                  val rhs =
                    if RP.degree fMod <= 1 then RP.mul (ap, MF.coef (eig, k))
                    else
                      let val (_, r) = RP.divRem (RP.mul (ap, MF.coef (eig, k)), fMod)
                      in r end
                in
                  RP.isZero (RP.sub (lhs, rhs))
                end) [1, 2, 3, 4, 5]
          in
            Prop.holds (commOk andalso eigenOk)
          end))
    end

  (* Law 2: ModForm sturm zero-testing and mul(f, g) = mul(g, f) *)
  val sampleForms : MF.form vector = Vector.fromList [
    MF.ek 4,
    MF.ek 6,
    MF.ek 8,
    MF.delta (),
    MF.fromEll (Ell.initQ {model = {a1 = R.zero, a2 = R.fromInt ~1, a3 = R.one,
                                    a4 = R.fromInt ~10, a6 = R.fromInt ~20}, prec = 64})
  ]

  fun lawModFormSturmAndMul () =
    let
      val gen = Gen.triple (Gen.intRange (0, Vector.length sampleForms - 1),
                            Gen.intRange (0, Vector.length sampleForms - 1),
                            Gen.pair (Gen.intRange (~4, 4), Gen.intRange (~4, 4)))
      fun show (i, j, (c1, c2)) =
        "i=" ^ Int.toString i ^ " j=" ^ Int.toString j ^
        " c1=" ^ Int.toString c1 ^ " c2=" ^ Int.toString c2
    in
      runProp ("modform-sturm-mul", 40,
        Prop.forAllGen (gen, show) (fn (i, j, (c1, c2)) =>
          let
            val f = Vector.sub (sampleForms, i)
            val g = Vector.sub (sampleForms, j)
            val fg = MF.mul (f, g)
            val gf = MF.mul (g, f)
            val mulCommOk = MF.isEqual (fg, gf)

            val (pF, _) = MF.params f
            val bound = MF.sturm (pF, MF.FullSpace)
            val zeroDiff = MF.linear ([fg, gf], [R.fromInt c1, R.fromInt (~c1)])
            val zeroCoefs = MF.coefs (zeroDiff, bound + 1, NONE)
            val zeroOk =
              Vector.all RP.isZero zeroCoefs andalso
              MF.isEqual (zeroDiff, MF.linear ([fg], [R.zero]))
            val fScaled = MF.linear ([f], [if c2 = 0 then R.one else R.fromInt c2])
            val nonZeroCoefs = MF.coefs (fScaled, bound + 1, NONE)
            val nonZeroOk =
              not (Vector.all RP.isZero nonZeroCoefs)
          in
            Prop.holds (mulCommOk andalso zeroOk andalso nonZeroOk)
          end))
    end

  (* Law 3: ModSym isSymbol Manin relation invariance, star^2 = I, T_p commutes with star & W_q *)
  val msSpaces : (int * int * MS.space * RM.t * (int * RM.t) list * (int * RM.t) list) vector =
    let
      fun mk (n, w, qs, ps) =
        let
          val m = MS.init {level = n, weight = w, sign = 0}
          val st = MS.star (m, NONE)
          val tps = List.map (fn p => (p, MS.hecke (m, p, NONE))) ps
          val wqs = List.map (fn qv => (qv, MS.atkinLehner (m, qv, NONE))) qs
        in
          (n, w, m, st, tps, wqs)
        end
    in
      Vector.fromList [
        mk (9, 2, [9], [2, 5]),
        mk (11, 2, [11], [2, 3, 5]),
        mk (12, 2, [3, 4, 12], [5, 7]),
        mk (14, 2, [2, 7, 14], [3, 5]),
        mk (15, 2, [3, 5, 15], [2, 7]),
        mk (5, 4, [5], [2, 3])
      ]
    end

  fun lawModSymManinStarHeckeAtkin () =
    let
      val gen = Gen.triple (Gen.intRange (0, Vector.length msSpaces - 1),
                            Gen.pair (Gen.intRange (~3, 3), Gen.intRange (1, 5)),
                            Gen.intRange (0, 10))
      fun show (si, (aNum, aDen), idx) =
        "si=" ^ Int.toString si ^ " a=" ^ Int.toString aNum ^ "/" ^ Int.toString aDen ^
        " idx=" ^ Int.toString idx
    in
      runProp ("modform-modsym-manin-star-hecke", 40,
        Prop.forAllGen (gen, show) (fn (si, (aNum, aDen), idx) =>
          let
            val (_, _, m, st, tps, wqs) = Vector.sub (msSpaces, si)
            val d = MS.dim m
            val idM = RM.identity d
            val starSqOk = ratMatEq (RM.mul (st, st), idM)
            val (_, tp) = List.nth (tps, idx mod List.length tps)
            val (_, wq) = List.nth (wqs, idx mod List.length wqs)
            val tpStarOk = ratMatEq (RM.mul (tp, st), RM.mul (st, tp))
            val tpWqOk = ratMatEq (RM.mul (tp, wq), RM.mul (wq, tp))
            val wqSqOk = ratMatEq (RM.mul (wq, wq), idM)

            val cusp = if idx mod 2 = 0 then NONE else SOME R.zero
            val sym = MS.fromCusp (m, cusp)
            val isSymOk = MS.isSymbol (m, sym)
            val rA = SOME (q (aNum, aDen))
            val rB = SOME (q (aNum + 1, aDen + 1))
            val v0a = MS.eval (m, sym, SOME (SOME R.zero, rA))
            val vab = MS.eval (m, sym, SOME (rA, rB))
            val v0b = MS.eval (m, sym, SOME (SOME R.zero, rB))
            val vba = MS.eval (m, sym, SOME (rB, rA))
            val maninAddOk =
              RP.isZero (RP.sub (RP.add (v0a, vab), v0b)) andalso
              RP.isZero (RP.add (vab, vba))
          in
            Prop.holds (starSqOk andalso tpStarOk andalso tpWqOk andalso wqSqOk andalso isSymOk andalso maninAddOk)
          end))
    end

  (* Law 4: ModSym petersson skew-symmetry *)
  val msSymPairs : (MS.space * MS.sym vector) vector =
    let
      fun mkCurve (a1, a2, a3, a4, a6) =
        Ell.initQ {
          model = {a1 = R.fromInt a1, a2 = R.fromInt a2, a3 = R.fromInt a3,
                   a4 = R.fromInt a4, a6 = R.fromInt a6},
          prec = 64
        }
      val e11 = mkCurve (0, ~1, 1, ~10, ~20)
      val e37a = mkCurve (0, 0, 1, ~1, 0)
      val e37b = mkCurve (0, 1, 1, ~23, ~50)
      val (m11, s11p) = MS.fromEll (e11, 1)
      val (_, s11m) = MS.fromEll (e11, ~1)
      val (m11_0, s11_0) = MS.fromEll (e11, 0)
      val c11 = MS.fromCusp (m11_0, NONE)
      val (m37, s37ap) = MS.fromEll (e37a, 1)
      val (_, s37am) = MS.fromEll (e37a, ~1)
      val (_, s37bp) = MS.fromEll (e37b, 1)
      val (_, s37bm) = MS.fromEll (e37b, ~1)
    in
      Vector.fromList [
        (m11_0, Vector.fromList [s11p, s11m, s11_0, c11]),
        (m37, Vector.fromList [s37ap, s37am, s37bp, s37bm])
      ]
    end

  fun lawModSymPeterssonSkew () =
    let
      val gen = Gen.triple (Gen.intRange (0, Vector.length msSymPairs - 1),
                            Gen.intRange (0, 3),
                            Gen.intRange (0, 3))
      fun show (pi, i, j) =
        "pi=" ^ Int.toString pi ^ " i=" ^ Int.toString i ^ " j=" ^ Int.toString j
    in
      runProp ("modform-modsym-petersson-skew", 40,
        Prop.forAllGen (gen, show) (fn (pi, i, j) =>
          let
            val (m, syms) = Vector.sub (msSymPairs, pi)
            val s1 = Vector.sub (syms, i)
            val s2 = Vector.sub (syms, j)
            val p12 = MS.petersson (m, s1, s2)
            val p21 = MS.petersson (m, s2, s1)
            val p11 = MS.petersson (m, s1, s1)
          in
            Prop.holds (p12 = R.~ p21 andalso p11 = R.zero)
          end))
    end

  (* Law 5: ModSym pathLog exact PSL_2(Z) roundtrip on random words across elliptic & composite levels *)
  val pathLogSpaces : (int * MS.space * Qfb.sl2 vector) vector =
    Vector.fromList (List.map (fn n =>
      let
        val m = MS.init {level = n, weight = 2, sign = 0}
        val (gens, _) = MS.pathGens m
      in
        (n, m, gens)
      end) [1, 3, 5, 7, 9, 11, 13])

  fun sl2Mul (a : Qfb.sl2, b : Qfb.sl2) : Qfb.sl2 =
    {u00 = Z.+ (Z.* (#u00 a, #u00 b), Z.* (#u01 a, #u10 b)),
     u01 = Z.+ (Z.* (#u00 a, #u01 b), Z.* (#u01 a, #u11 b)),
     u10 = Z.+ (Z.* (#u10 a, #u00 b), Z.* (#u11 a, #u10 b)),
     u11 = Z.+ (Z.* (#u10 a, #u01 b), Z.* (#u11 a, #u11 b))}

  fun sl2Inv (g : Qfb.sl2) : Qfb.sl2 =
    {u00 = #u11 g, u01 = Z.~ (#u01 g), u10 = Z.~ (#u10 g), u11 = #u00 g}

  val sl2Id : Qfb.sl2 = {u00 = z 1, u01 = z 0, u10 = z 0, u11 = z 1}

  fun sl2PslEq (a : Qfb.sl2, b : Qfb.sl2) : bool =
    (#u00 a = #u00 b andalso #u01 a = #u01 b andalso #u10 a = #u10 b andalso #u11 a = #u11 b)
    orelse
    (#u00 a = Z.~ (#u00 b) andalso #u01 a = Z.~ (#u01 b) andalso
     #u10 a = Z.~ (#u10 b) andalso #u11 a = Z.~ (#u11 b))

  fun evalPathWord (gens : Qfb.sl2 vector, word : int list) : Qfb.sl2 =
    List.foldl (fn (k, acc) =>
      if k > 0 then sl2Mul (acc, Vector.sub (gens, k - 1))
      else sl2Mul (acc, sl2Inv (Vector.sub (gens, ~k - 1)))) sl2Id word

  fun lawModSymPathLogRoundtrip () =
    let
      val gen = Gen.pair (Gen.intRange (0, Vector.length pathLogSpaces - 1),
                          Gen.listOf (Gen.intRange (0, 6)) (Gen.intRange (~10, 10)))
      fun show (si, rawSteps) =
        let val (n, _, _) = Vector.sub (pathLogSpaces, si) in
          "N=" ^ Int.toString n ^ " len=" ^ Int.toString (List.length rawSteps)
        end
    in
      runProp ("modform-modsym-pathlog-roundtrip", 50,
        Prop.forAllGen (gen, show) (fn (si, rawSteps) =>
          let
            val (_, m, gens) = Vector.sub (pathLogSpaces, si)
            val ng = Vector.length gens
            val word = List.mapPartial (fn s =>
              if s = 0 then NONE
              else
                let val idx = ((Int.abs s - 1) mod ng) + 1 in
                  SOME (if s > 0 then idx else ~idx)
                end) rawSteps
            val mat = evalPathWord (gens, word)
            val logged = MS.pathLog (m, mat)
            val rebuilt = evalPathWord (gens, logged)
          in
            Prop.holds (sl2PslEq (mat, rebuilt))
          end))
    end

  val tests =
    Test.describe "math/modform/props"
      [Test.it "law-modform-hecke-comm-eigen" lawModFormHeckeAndEigen,
       Test.it "law-modform-sturm-mul" lawModFormSturmAndMul,
       Test.it "law-modform-modsym-manin-star-hecke" lawModSymManinStarHeckeAtkin,
       Test.it "law-modform-modsym-petersson-skew" lawModSymPeterssonSkew,
       Test.it "law-modform-modsym-pathlog-roundtrip" lawModSymPathLogRoundtrip]
end

structure ModFormPropsTestsMain =
  Main (struct val name = "math/modform/props" val tests = ModFormPropsTests.tests end)
val () = ModFormPropsTestsMain.main ()
