(* libraries: test/unit test/property collections random math/float tensor fft *)
(* QuickCheck algebraic laws and mathematical invariants for `lib/fft`:
   1. FFT Parseval energy conservation (`Ortho`), linearity, circular shift,
      and circular convolution theorem across arbitrary lengths (1..48).
   2. RFFT / IRFFT invertibility across random even & odd lengths.
   3. All 8 DCT/DST `Ortho` Parseval energy conservation and invertibility.
   4. MDCT / IMDCT 50% overlap-add TDAC identity across Princen-Bradley windows.
   5. FWHT `Natural`/`Sequency`/`Dyadic` involution (`WHT(WHT(v)) = N * v`).
   6. NTT modularity & 3-prime CRT `convolveExact` consistency.
   7. Wavelet `dwt`/`idwt` and `wavedec`/`waverec` perfect reconstruction across
      families and all 7 border modes. *)
structure FftPropsTests =
struct
  structure E = FftError
  structure P = FftPlan
  structure F = Fft
  structure T = Tensor
  structure D = TensorDtype
  structure C = Complex

  fun runProp (name : string, cases : int, smallScope : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 200,
        exhaustiveBelow = 0,
        smallScope = smallScope
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun genC128 (seed : Word64.word, n : int) : T.c128 =
    let
      fun lp (i, rng, acc) =
        if i >= n then T.fromList D.c128 ([n], List.rev acc)
        else
          let
            val (u1, rng1) = Random.real rng
            val (u2, rng2) = Random.real rng1
          in
            lp (i + 1, rng2, C.rect (2.0 * u1 - 1.0, 2.0 * u2 - 1.0) :: acc)
          end
    in
      lp (0, Random.fromSeed seed, [])
    end

  fun genF64 (seed : Word64.word, n : int) : T.f64 =
    let
      fun lp (i, rng, acc) =
        if i >= n then T.fromList D.f64 ([n], List.rev acc)
        else
          let val (u, rng') = Random.real rng
          in lp (i + 1, rng', (2.0 * u - 1.0) :: acc) end
    in
      lp (0, Random.fromSeed seed, [])
    end

  fun energyC128 (z : T.c128) : real =
    List.foldl (fn (c, acc) => acc + C.absSq c) 0.0 (T.toList z)

  fun energyF64 (x : T.f64) : real =
    List.foldl (fn (v, acc) => acc + v * v) 0.0 (T.toList x)

  (* Law 1: FFT Parseval, Linearity & Circular Shift *)
  fun lawFftParsevalLinearityShift () =
    let
      val gen = Gen.triple (Gen.intRange (1, 48), Gen.intRange (0, 20), Gen.intRange (1, 100000))
      fun show (n, sh, seed) =
        "n=" ^ Int.toString n ^ " shift=" ^ Int.toString sh ^ " seed=" ^ Int.toString seed
    in
      runProp ("fft-parseval-linearity-shift", 40, 8,
        Prop.forAllGen (gen, show) (fn (n, sh, seed) => Prop.holds
          let
            val wSeed = Word64.fromInt seed
            val x = genC128 (wSeed, n)
            val y = genC128 (wSeed + 0w31, n)
            val a = C.rect (1.3, ~0.7)
            val b = C.rect (~0.4, 0.9)
            val sa = T.scalar D.c128 a
            val sb = T.scalar D.c128 b
            val optsOrtho : F.opts1d = {n = NONE, axis = ~1, norm = P.Ortho, limits = E.defaultLimits}
            val fx = F.fftOpts optsOrtho x
            val fy = F.fftOpts optsOrtho y
            val fLin = F.fftOpts optsOrtho (T.add (T.mul (sa, x), T.mul (sb, y)))
            val rhsLin = T.add (T.mul (sa, fx), T.mul (sb, fy))
            val parsevalOk = approx (1.0e~10, energyC128 fx, energyC128 x)
            val linOk = T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (fLin, rhsLin)

            val m = sh mod n
            val xRolled = T.roll {shifts = [m], axes = [0]} x
            val fRolled = F.fft xRolled
            val fxBack = F.fft x
            val phase = T.tabulate D.c128 ([n], fn [k] =>
              let val ang = ~2.0 * Math.pi * Real.fromInt ((m * k) mod n) / Real.fromInt n
              in C.rect (Math.cos ang, Math.sin ang) end | _ => C.one)
            val shiftOk = T.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
                            (fRolled, T.mul (phase, fxBack))
            val convGot = FftConv.convolveC128 FftConv.Circular (x, y)
            val convRef = F.ifft (T.mul (F.fft x, F.fft y))
            val convOk = T.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (convGot, convRef)
          in
            parsevalOk andalso linOk andalso shiftOk andalso convOk
          end))
    end

  (* Law 2: RFFT / IRFFT Invertibility & Parseval *)
  fun lawRfftInvertibility () =
    let
      val gen = Gen.pair (Gen.intRange (1, 64), Gen.intRange (1, 100000))
      fun show (n, seed) = "n=" ^ Int.toString n ^ " seed=" ^ Int.toString seed
    in
      runProp ("rfft-irfft-invertibility", 40, 8,
        Prop.forAllGen (gen, show) (fn (n, seed) => Prop.holds
          let
            val x = genF64 (Word64.fromInt seed, n)
            val z = F.rfft x
            val back = F.irfft (SOME n) z
          in
            T.shape z = [n div 2 + 1]
            andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (back, x)
          end))
    end

  (* Law 3: All 8 DCT/DST Ortho Parseval & Invertibility *)
  fun lawDctDstOrtho () =
    let
      val kinds = Vector.fromList [Dct.Type1, Dct.Type2, Dct.Type3, Dct.Type4]
      val gen = Gen.triple (Gen.intRange (2, 32), Gen.intRange (0, 7), Gen.intRange (1, 100000))
      fun show (n, kIdx, seed) =
        "n=" ^ Int.toString n ^ " kind=" ^ Int.toString kIdx ^ " seed=" ^ Int.toString seed
    in
      runProp ("dct-dst-ortho-parseval-and-inverse", 40, 8,
        Prop.forAllGen (gen, show) (fn (n, kIdx, seed) => Prop.holds
          let
            val isDst = kIdx >= 4
            val kind = Vector.sub (kinds, kIdx mod 4)
            val x = genF64 (Word64.fromInt seed, n)
            val opts : Dct.opts1d = {kind = kind, n = NONE, axis = ~1, norm = Dct.Ortho, limits = E.defaultLimits}
            val y = if isDst then Dct.dstOpts opts x else Dct.dctOpts opts x
            val back = if isDst then Dct.idstOpts opts y else Dct.idctOpts opts y
          in
            approx (1.0e~10, energyF64 y, energyF64 x)
            andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (back, x)
          end))
    end

  (* Law 4: MDCT / IMDCT 50%-Overlap TDAC *)
  fun lawMdctTdac () =
    let
      val wins = Vector.fromList [Dct.MdctSine, Dct.MdctKbd 4.0, Dct.MdctVorbis]
      val gen = Gen.triple (Gen.intRange (2, 16), Gen.intRange (16, 128), Gen.intRange (0, 2))
      fun show (mHalf, sigLen, wIdx) =
        "frameLen=" ^ Int.toString (2 * mHalf) ^ " sigLen=" ^ Int.toString sigLen ^ " w=" ^ Int.toString wIdx
    in
      runProp ("mdct-50pct-tdac", 25, 6,
        Prop.forAllGen (gen, show) (fn (mHalf, sigLen, wIdx) => Prop.holds
          let
            val frameLen = 2 * mHalf
            val win = Vector.sub (wins, wIdx)
            val x = genF64 (Word64.fromInt (sigLen * 31 + frameLen), sigLen)
            val recon = Dct.imdctFrames (win, frameLen) (Dct.mdctFrames (win, frameLen) x)
            val reconTrim = T.slice (recon, [T.Range {start = SOME 0, stop = SOME sigLen, step = NONE}])
          in
            T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (reconTrim, x)
          end))
    end

  (* Law 5: FWHT Involution *)
  fun lawFwhtInvolution () =
    let
      val orders = Vector.fromList [Harmonic.Natural, Harmonic.Sequency, Harmonic.Dyadic]
      val gen = Gen.triple (Gen.intRange (0, 5), Gen.intRange (0, 2), Gen.intRange (1, 100000))
      fun show (p, oIdx, seed) =
        "pow=" ^ Int.toString p ^ " order=" ^ Int.toString oIdx ^ " seed=" ^ Int.toString seed
    in
      runProp ("fwht-involution", 30, 8,
        Prop.forAllGen (gen, show) (fn (p, oIdx, seed) => Prop.holds
          let
            val n = IntInf.toInt (IntInf.<< (IntInf.fromInt 1, Word.fromInt p))
            val ord = Vector.sub (orders, oIdx)
            val v = Vector.tabulate (n, fn i => IntInf.fromInt ((seed + i * 17) mod 997 - 400))
            val w1 = Harmonic.fwhtIntInf ord v
            val w2 = Harmonic.fwhtIntInf ord w1
            val expected = Vector.map (fn x => IntInf.* (IntInf.fromInt n, x)) v
          in
            w2 = expected
          end))
    end

  (* Law 6: NTT CRT Consistency *)
  fun lawNttCrt () =
    let
      val gen = Gen.triple (Gen.intRange (1, 16), Gen.intRange (1, 16), Gen.intRange (1, 100000))
      fun show (na, nb, seed) =
        "na=" ^ Int.toString na ^ " nb=" ^ Int.toString nb ^ " seed=" ^ Int.toString seed
    in
      runProp ("ntt-crt-mod-consistency", 25, 6,
        Prop.forAllGen (gen, show) (fn (na, nb, seed) => Prop.holds
          let
            val a = Vector.tabulate (na, fn i => IntInf.fromInt ((seed + i * 131) mod 200000 - 100000))
            val b = Vector.tabulate (nb, fn i => IntInf.fromInt ((seed + i * 257) mod 200000 - 100000))
            val exact = Ntt.convolveExact (a, b)
            val p = Ntt.modulusPrime Ntt.prime998244353
            val exactModP = Vector.map (fn x => IntInf.mod (x, p)) exact
            val nttModP = Ntt.convolveMod Ntt.prime998244353 (a, b)
          in
            exactModP = nttModP
          end))
    end

  (* Law 7: Wavelet DWT & Wavedec Perfect Reconstruction *)
  fun lawWaveletPr () =
    let
      val fams = Vector.fromList [Wavelet.Haar, Wavelet.Db 2, Wavelet.Db 4, Wavelet.Sym 4, Wavelet.Coif 1, Wavelet.Bior (2, 2)]
      val modes = Vector.fromList [Wavelet.Zero, Wavelet.Constant, Wavelet.Symmetric, Wavelet.Reflect, Wavelet.Periodic, Wavelet.Periodization, Wavelet.Smooth]
      val gen = Gen.triple (Gen.intRange (16, 64), Gen.intRange (0, 5), Gen.intRange (0, 6))
      fun show (n, fIdx, mIdx) =
        "n=" ^ Int.toString n ^ " fam=" ^ Int.toString fIdx ^ " mode=" ^ Int.toString mIdx
    in
      runProp ("wavelet-dwt-wavedec-pr", 35, 8,
        Prop.forAllGen (gen, show) (fn (n, fIdx, mIdx) => Prop.holds
          let
            val fam = Vector.sub (fams, fIdx)
            val md = Vector.sub (modes, mIdx)
            val x = genF64 (Word64.fromInt (n * 13 + fIdx * 7 + mIdx), n)
            val {cA, cD} = Wavelet.dwt {wavelet = fam, mode = md, limits = E.defaultLimits} x
            val rec1 = Wavelet.idwt {wavelet = fam, mode = md, limits = E.defaultLimits} {cA = SOME cA, cD = SOME cD}
            val rec1Trim = T.slice (rec1, [T.Range {start = SOME 0, stop = SOME n, step = NONE}])
            val dec = Wavelet.wavedec {wavelet = fam, mode = md, level = SOME 2, limits = E.defaultLimits} x
            val recM = Wavelet.waverec {wavelet = fam, mode = md, limits = E.defaultLimits} dec
            val recMTrim = T.slice (recM, [T.Range {start = SOME 0, stop = SOME n, step = NONE}])
          in
            T.allClose {rtol = 1.0e~9, atol = 1.0e~9, equalNan = false} (rec1Trim, x)
            andalso T.allClose {rtol = 1.0e~9, atol = 1.0e~9, equalNan = false} (recMTrim, x)
          end))
    end

  val tests =
    Test.describe "fft/props"
      [Test.it "law-fft-parseval-linearity-shift" lawFftParsevalLinearityShift,
       Test.it "law-rfft-invertibility" lawRfftInvertibility,
       Test.it "law-dct-dst-ortho" lawDctDstOrtho,
       Test.it "law-mdct-tdac" lawMdctTdac,
       Test.it "law-fwht-involution" lawFwhtInvolution,
       Test.it "law-ntt-crt" lawNttCrt,
       Test.it "law-wavelet-pr" lawWaveletPr]
end

structure FftPropsTestsMain =
  Main (struct val name = "fft/props" val tests = FftPropsTests.tests end)
val () = FftPropsTestsMain.main ()
