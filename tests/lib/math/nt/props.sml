(* libraries: test/unit test/property rational random math/algebra math/realinf math/nt *)
(* QuickCheck property laws for lib/math/nt:
   1. ArithFn multiplicativity (eulerPhi, moebius, sigma, numDiv) and divisor sums.
   2. Qfb composition associativity, discriminant preservation, and nucomp/red equivalence.
   3. Zn CRT roundtrip (chinese) and Fermat's Little Theorem (pow).
   4. Prime.isPrime agreement with trial division on odd integers <= 10^5. *)
structure NtPropsTests =
struct
  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 2000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun makeCoprime (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      val g = FactorInt.gcd (a, b)
    in
      if g <= z 1 then b else makeCoprime (a, IntInf.quot (b, g))
    end

  (* Law 1: ArithFn multiplicativity and divisor sums *)
  fun lawArithFnMultiplicativity () =
    let
      val gen = Gen.triple (Gen.intRange (1, 800), Gen.intRange (1, 800), Gen.intRange (0, 3))
      fun show (a, b, k) =
        "a=" ^ Int.toString a ^ " b=" ^ Int.toString b ^ " k=" ^ Int.toString k
    in
      runProp ("nt-arithfn-multiplicativity", 120,
        Prop.forAllGen (gen, show) (fn (ai, bi, k) =>
          let
            val a = z ai
            val b = makeCoprime (a, z bi)
            val ab = IntInf.* (a, b)
            val phiOk = ArithFn.eulerPhi ab = IntInf.* (ArithFn.eulerPhi a, ArithFn.eulerPhi b)
            val muOk = ArithFn.moebius ab = ArithFn.moebius a * ArithFn.moebius b
            val sigOk = ArithFn.sigma (ab, k) = IntInf.* (ArithFn.sigma (a, k), ArithFn.sigma (b, k))
            val ndOk = ArithFn.numDiv ab = IntInf.* (ArithFn.numDiv a, ArithFn.numDiv b)
            val muSum =
              ArithFn.sumDiv RingCtx.intRingCtx (a, fn d => z (ArithFn.moebius d))
            val muInvOk = muSum = (if a = z 1 then z 1 else z 0)
            val phiSum = ArithFn.sumDiv RingCtx.intRingCtx (a, ArithFn.eulerPhi)
            val phiSumOk = phiSum = a
          in
            Prop.holds (phiOk andalso muOk andalso sigOk andalso ndOk andalso muInvOk andalso phiSumOk)
          end))
    end

  (* Law 2: Qfb composition associativity, discriminant preservation, nucomp/red equivalence *)
  fun lawQfbCompositionAndNucomp () =
    let
      val discs = Vector.fromList [~23, ~31, ~47, ~71, ~103, ~167, ~239, ~479]
      val smallPrimes = [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31]
      fun collectForms (d : IntInf.int) : Qfb.t list =
        List.mapPartial (fn p => Qfb.primeForm (d, z p)) smallPrimes
      val gen = Gen.pair (
        Gen.elements discs,
        Gen.triple (Gen.intRange (~4, 4), Gen.intRange (~4, 4), Gen.intRange (~4, 4))
      )
      fun show (d, (e1, e2, e3)) =
        "D=" ^ Int.toString d ^ " exps=(" ^
        Int.toString e1 ^ "," ^ Int.toString e2 ^ "," ^ Int.toString e3 ^ ")"
    in
      runProp ("nt-qfb-comp-nucomp", 80,
        Prop.forAllGen (gen, show) (fn (di, (e1, e2, e3)) =>
          let
            val d = z di
            val fs = collectForms d
            val b1 = List.nth (fs, 0)
            val b2 = List.nth (fs, Int.min (1, List.length fs - 1))
            val b3 = List.nth (fs, Int.min (2, List.length fs - 1))
            val f1 = Qfb.pow (b1, z e1)
            val f2 = Qfb.pow (b2, z e2)
            val f3 = Qfb.pow (b3, z e3)
            val l = MathBits.sqrtnInt (IntInf.quot (IntInf.abs d, z 4), 4)
            val c12 = Qfb.comp (f1, f2)
            val c23 = Qfb.comp (f2, f3)
            val assoc = Qfb.comp (c12, f3) = Qfb.comp (f1, c23)
            val raw12 = Qfb.compRaw (f1, f2)
            val nu12 = Qfb.nucomp (f1, f2, l)
            val discOk =
              Qfb.disc c12 = d andalso
              Qfb.disc raw12 = d andalso
              Qfb.disc nu12 = d andalso
              Qfb.disc (Qfb.red raw12) = d
            val equivOk =
              Qfb.red raw12 = c12 andalso
              Qfb.red nu12 = c12
          in
            Prop.holds (assoc andalso discOk andalso equivOk)
          end))
    end

  (* Law 3: Zn CRT roundtrip and Fermat's Little Theorem *)
  fun lawCrtAndFermat () =
    let
      val primes = Vector.fromList [2, 3, 5, 7, 11, 13, 17, 29, 97, 257, 1009]
      val gen = Gen.pair (
        Gen.pair (Gen.intRange (1, 500), Gen.intRange (1, 500)),
        Gen.triple (Gen.intRange (~10000, 10000), Gen.intRange (~10000, 10000), Gen.elements primes)
      )
      fun show ((m1, m2), (a1, a2, p)) =
        "m1=" ^ Int.toString m1 ^ " m2=" ^ Int.toString m2 ^
        " a1=" ^ Int.toString a1 ^ " a2=" ^ Int.toString a2 ^ " p=" ^ Int.toString p
    in
      runProp ("nt-crt-and-fermat", 120,
        Prop.forAllGen (gen, show) (fn ((m1i, m2i), (a1i, a2i, pi)) =>
          let
            val m1 = z m1i
            val m2 = z m2i
            val r1 = Zn.make m1
            val r2 = Zn.make m2
            val x1 = Zn.ofInt (r1, z a1i)
            val x2 = Zn.ofInt (r2, z a2i)
            val g = FactorInt.gcd (m1, m2)
            val l = FactorInt.lcm (m1, m2)
            val consistent = IntInf.rem (IntInf.- (Zn.lift x1, Zn.lift x2), g) = z 0
            val crtOk =
              case Zn.chinese ((r1, x1), (r2, x2)) of
                NONE => not consistent
              | SOME (r, x) =>
                  consistent andalso
                  Zn.modulus r = l andalso
                  IntInf.rem (Zn.lift x, m1) = Zn.lift x1 andalso
                  IntInf.rem (Zn.lift x, m2) = Zn.lift x2
            val p = z pi
            val rp = Zn.make p
            val ap = Zn.ofInt (rp, z a1i)
            val fltAll = Zn.pow (rp, ap, p) = ap
            val fltUnit =
              Zn.isZero ap orelse
              Zn.pow (rp, ap, IntInf.- (p, z 1)) = Zn.one rp
          in
            Prop.holds (crtOk andalso fltAll andalso fltUnit)
          end))
    end

  (* Law 4: Prime.isPrime vs trial division on random odd <= 10^5 *)
  fun lawPrimeVsTrialDivision () =
    let
      fun trialIsPrime (n : int) : bool =
        if n < 2 then false
        else if n = 2 then true
        else if n mod 2 = 0 then false
        else
          let
            fun go d =
              if d * d > n then true
              else if n mod d = 0 then false
              else go (d + 2)
          in
            go 3
          end
      val gen = Gen.intRange (1, 50000)
      fun show k = "n=" ^ Int.toString (2 * k - 1)
    in
      runProp ("nt-prime-vs-trial", 150,
        Prop.forAllGen (gen, show) (fn k =>
          let
            val n = 2 * k - 1
            val expected = trialIsPrime n
            val got = Prime.isPrime (z n)
            val pseudo = Prime.isPseudoPrime (z n)
          in
            Prop.holds (got = expected andalso pseudo = expected)
          end))
    end

  val tests =
    Test.describe "math/nt/props"
      [Test.it "law-arithfn-multiplicativity" lawArithFnMultiplicativity,
       Test.it "law-qfb-comp-nucomp" lawQfbCompositionAndNucomp,
       Test.it "law-crt-and-fermat" lawCrtAndFermat,
       Test.it "law-prime-vs-trial" lawPrimeVsTrialDivision]
end

structure NtPropsTestsMain =
  Main (struct val name = "math/nt/props" val tests = NtPropsTests.tests end)
val () = NtPropsTestsMain.main ()
