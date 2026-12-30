(* libraries: test/unit collections random math/float tensor *)
(* Black-box acceptance and mathematical identity tests for `FftError`,
   `FftBackend`, `FftPlan`, and `Fft`. *)
structure FftCorePlanTests =
struct
  structure E = FftError
  structure L = FftLimits
  structure B = FftBackend
  structure P = FftPlan
  structure F = Fft
  structure T = Tensor
  structure D = TensorDtype
  structure C = Complex

  val check = Expect.that
  val twoPi = 2.0 * Math.pi

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun expectFftErr (label : string, expectedCode : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn E.FftError {code, ...} => code = expectedCode | _ => false,
      f)

  fun r32 x = Real32.fromLarge IEEEReal.TO_NEAREST x

  fun makeC128 (shp : int list, pairs : (real * real) list) : T.c128 =
    T.fromList D.c128 (shp, List.map (fn (re, im) => C.rect (re, im)) pairs)

  fun makeC64 (shp : int list, pairs : (real * real) list) : T.c64 =
    T.makeComplex64 (
      T.fromList D.f32 (shp, List.map (fn (re, _) => r32 re) pairs),
      T.fromList D.f32 (shp, List.map (fn (_, im) => r32 im) pairs))

  fun c64ToC128 (z : T.c64) : T.c128 =
    T.makeComplex128 (
      T.cast D.f64 (T.realPartC64 z),
      T.cast D.f64 (T.imagPartC64 z))

  fun normScale (norm : P.norm, forward : bool, n : int) : real =
    let val rn = Real.fromInt n
    in
      case (norm, forward) of
        (P.Backward, true) => 1.0
      | (P.Backward, false) => 1.0 / rn
      | (P.Ortho, _) => 1.0 / Math.sqrt rn
      | (P.Forward, true) => 1.0 / rn
      | (P.Forward, false) => 1.0
      | (P.Unnormalized, _) => 1.0
    end

  (* Naive O(N^2) reference DFT over Complex.t list *)
  fun directDft (forward : bool, norm : P.norm, xs : C.t list) : C.t list =
    let
      val n = List.length xs
      val sgn = if forward then ~1.0 else 1.0
      val sc = normScale (norm, forward, n)
      val arr = Vector.fromList xs
    in
      List.tabulate (n, fn k =>
        let
          fun loop (j, reAcc, imAcc) =
            if j >= n then {re = sc * reAcc, im = sc * imAcc}
            else
              let
                val ang = sgn * twoPi * Real.fromInt ((j * k) mod n) / Real.fromInt n
                val wr = Math.cos ang
                val wi = Math.sin ang
                val {re = xr, im = xi} = Vector.sub (arr, j)
              in
                loop (j + 1, reAcc + xr * wr - xi * wi, imAcc + xr * wi + xi * wr)
              end
        in
          loop (0, 0.0, 0.0)
        end)
    end

  fun maxDiffC128 (a : T.c128, b : C.t list) : real =
    let
      val va = T.toList (T.contiguous a)
      fun lp ([], [], mx) = mx
        | lp ({re = ar, im = ai} :: xs, {re = br, im = bi} :: ys, mx) =
            let
              val d = Real.max (Real.abs (ar - br), Real.abs (ai - bi))
            in
              lp (xs, ys, Real.max (mx, d))
            end
        | lp _ = 1.0 / 0.0
    in
      lp (va, b, 0.0)
    end

  fun deterministicC128 (seed : Word64.word, n : int) : C.t list =
    let
      fun step (k, rng) =
        let
          val (u1, rng1) = Random.real rng
          val (u2, rng2) = Random.real rng1
        in
          ({re = 2.0 * u1 - 1.0, im = 2.0 * u2 - 1.0}, rng2)
        end
      fun lp (i, rng, acc) =
        if i >= n then List.rev acc
        else
          let val (z, rng') = step (i, rng)
          in lp (i + 1, rng', z :: acc) end
    in
      lp (0, Random.fromSeed seed, [])
    end

  fun deterministicF64 (seed : Word64.word, n : int) : real list =
    let
      fun lp (i, rng, acc) =
        if i >= n then List.rev acc
        else
          let val (u, rng') = Random.real rng
          in lp (i + 1, rng', (2.0 * u - 1.0) :: acc) end
    in
      lp (0, Random.fromSeed seed, [])
    end

  (* ---- 1. FftError & FftBackend ---- *)

  fun testFftErrorAndBackend () =
    let
      val codes = [
        (E.InvalidLength, "InvalidLength"),
        (E.InvalidAxis, "InvalidAxis"),
        (E.InvalidShape, "InvalidShape"),
        (E.InvalidDtype, "InvalidDtype"),
        (E.InvalidArgument, "InvalidArgument"),
        (E.ShapeMismatch, "ShapeMismatch"),
        (E.NonFiniteInput, "NonFiniteInput"),
        (E.LimitExceeded, "LimitExceeded"),
        (E.SingularModulus, "SingularModulus"),
        (E.UnsupportedWavelet, "UnsupportedWavelet"),
        (E.BackendError, "BackendError")
      ]
      val defLim = E.defaultLimits
      val strLim = E.strictLimits
      val unLim = E.unlimited
      val origName = #name (B.currentBackend ())
      val hookCalls = ref 0
      val customBackend : B.backend = {
        name = "test-mock",
        minSize = 8,
        fftC128 = SOME (fn {n, dir, src, srcOff, dst, dstOff} =>
          let
            val () = hookCalls := !hookCalls + 1
            val sgn = case dir of B.Forward => 1.0 | B.Inverse => ~1.0
            fun lp i =
              if i >= n then ()
              else
                (RealArray.update (dst, dstOff + 2 * i, RealVector.sub (src, srcOff + 2 * i) + sgn);
                 RealArray.update (dst, dstOff + 2 * i + 1, RealVector.sub (src, srcOff + 2 * i + 1));
                 lp (i + 1))
          in
            lp 0
          end),
        rfftF64 = NONE, irfftF64 = NONE,
        fftC64 = NONE, rfftF32 = NONE, irfftF32 = NONE,
        dctF64 = NONE, dstF64 = NONE
      }
      val smallX = makeC128 ([4], [(1.0, 0.0), (2.0, 0.0), (3.0, 0.0), (4.0, 0.0)])
      val bigX = makeC128 ([8], List.tabulate (8, fn i => (Real.fromInt i, 0.0)))
      val (smallOut, bigOut) =
        B.withBackend customBackend (fn () =>
          (F.fft smallX, F.fft bigX))
      val () =
        (B.withBackend customBackend (fn () => raise Fail "boom"))
        handle Fail _ => ()
      val restoredName = #name (B.currentBackend ())
      val () = B.registerBackend B.pureBackend
    in
      check ("FftError codeToString and format",
        List.all (fn (c, s) => E.codeToString c = s) codes
        andalso E.format {code = E.LimitExceeded, context = "ctx", message = "too big"}
                = "[LimitExceeded] ctx: too big");
      check ("FftError limits ordering",
        IntInf.< (#maxElements strLim, #maxElements defLim)
        andalso IntInf.< (#maxElements defLim, #maxElements unLim)
        andalso #maxRank strLim < #maxRank defLim);
      expectFftErr ("E.fail raises FftError", E.InvalidArgument,
        fn () => E.fail (E.InvalidArgument, "test", "bad"));
      Expect.raises ("FftError.Error catches E.fail",
        fn E.Error {code = E.InvalidArgument, ...} => true | _ => false,
        fn () => E.fail (E.InvalidArgument, "test", "bad"));
      let
        val lDef = L.default
        val lStr = L.strict
        val lUnl = L.unlimited
        val badLims : L.t list = [
          {maxElements = IntInf.fromInt 0, maxPlanBytes = IntInf.fromInt 1, maxRank = 1, maxNufftGrid = IntInf.fromInt 1, maxSegments = 1, maxWaveletLevel = 1},
          {maxElements = IntInf.fromInt 1, maxPlanBytes = IntInf.fromInt ~1, maxRank = 1, maxNufftGrid = IntInf.fromInt 1, maxSegments = 1, maxWaveletLevel = 1},
          {maxElements = IntInf.fromInt 1, maxPlanBytes = IntInf.fromInt 1, maxRank = 0, maxNufftGrid = IntInf.fromInt 1, maxSegments = 1, maxWaveletLevel = 1},
          {maxElements = IntInf.fromInt 1, maxPlanBytes = IntInf.fromInt 1, maxRank = 1, maxNufftGrid = IntInf.fromInt 0, maxSegments = 1, maxWaveletLevel = 1},
          {maxElements = IntInf.fromInt 1, maxPlanBytes = IntInf.fromInt 1, maxRank = 1, maxNufftGrid = IntInf.fromInt 1, maxSegments = ~1, maxWaveletLevel = 1},
          {maxElements = IntInf.fromInt 1, maxPlanBytes = IntInf.fromInt 1, maxRank = 1, maxNufftGrid = IntInf.fromInt 1, maxSegments = 1, maxWaveletLevel = 0}
        ]
      in
        L.validate lDef;
        L.validate lStr;
        L.validate lUnl;
        check ("FftLimits ordering unlimited >= default >= strict > 0",
          IntInf.> (#maxElements lUnl, #maxElements lDef)
          andalso IntInf.> (#maxElements lDef, #maxElements lStr)
          andalso IntInf.> (#maxElements lStr, IntInf.fromInt 0)
          andalso IntInf.> (#maxPlanBytes lUnl, #maxPlanBytes lDef)
          andalso IntInf.> (#maxPlanBytes lDef, #maxPlanBytes lStr)
          andalso #maxRank lUnl >= #maxRank lDef andalso #maxRank lDef >= #maxRank lStr);
        List.app (fn bl =>
          Expect.raises ("FftLimits.validate rejects non-positive",
            fn E.Error {code = E.InvalidArgument, ...} => true | _ => false,
            fn () => L.validate bl)) badLims
      end;
      check ("FftBackend minSize gating & withBackend restore",
        origName = "pure-sml"
        andalso restoredName = origName
        andalso !hookCalls = 1
        andalso approx (1.0e~12, #re (T.get (smallOut, [0])), 10.0)
        andalso approx (1.0e~12, #re (T.get (bigOut, [0])), 1.0))
    end

  (* ---- 2. FftPlan & Low-Level Unboxed Execution ---- *)

  fun testFftPlan () =
    let
      val f12 = P.factorize 12
      val p1 = P.planC128 64
      val p2 = P.planC128 12
      val p3 = P.planC128 17
      val p4 = P.planC128 2053
      val i1 = P.c128Info p1
      val i2 = P.c128Info p2
      val i3 = P.c128Info p3
      val i4 = P.c128Info p4

      (* Split in-place must leave indices >= n untouched *)
      val nSplit = 12
      val re = RealArray.tabulate (nSplit + 4, fn i =>
        if i < nSplit then Real.fromInt (i + 1) else 999.0 + Real.fromInt i)
      val im = RealArray.tabulate (nSplit + 4, fn i =>
        if i < nSplit then Real.fromInt (~i) else ~777.0 - Real.fromInt i)
      val origPairs = List.tabulate (nSplit, fn i => (Real.fromInt (i + 1), Real.fromInt (~i)))
      val refSplit = directDft (true, P.Unnormalized, List.map C.rect origPairs)
      val scSplit = P.allocScratch p2
      val () = P.execC128SplitInPlace (p2, scSplit) {forward = true, norm = P.Unnormalized} (re, im)
      val splitOk =
        List.all (fn i =>
          let val {re = er, im = ei} = List.nth (refSplit, i)
          in approx (1.0e~11, RealArray.sub (re, i), er)
             andalso approx (1.0e~11, RealArray.sub (im, i), ei)
          end) (List.tabulate (nSplit, fn i => i))
        andalso List.all (fn k =>
          Real.== (RealArray.sub (re, nSplit + k), 999.0 + Real.fromInt (nSplit + k))
          andalso Real.== (RealArray.sub (im, nSplit + k), ~777.0 - Real.fromInt (nSplit + k))) [0, 1, 2, 3]

      (* In-place interleaved & round-trip *)
      val arr = RealArray.tabulate (2 * nSplit, fn k =>
        if k mod 2 = 0 then Real.fromInt (k div 2 + 1) else Real.fromInt (~(k div 2)))
      val () = P.execC128InPlace (p2, scSplit) {forward = true, norm = P.Ortho} arr
      val () = P.execC128InPlace (p2, scSplit) {forward = false, norm = P.Ortho} arr
      val inPlaceOk =
        List.all (fn i =>
          approx (1.0e~12, RealArray.sub (arr, 2 * i), Real.fromInt (i + 1))
          andalso approx (1.0e~12, RealArray.sub (arr, 2 * i + 1), Real.fromInt (~i)))
          (List.tabulate (nSplit, fn i => i))

      (* RFFT / IRFFT into buffers, ignoring imaginary DC & Nyquist on even length *)
      val nR = 10
      val pr = P.planRfft nR
      val scrR = P.allocRfftScratch pr
      val srcR = RealVector.tabulate (nR, fn i => Math.cos (0.3 * Real.fromInt i) + 0.5 * Real.fromInt i)
      val specArr = RealArray.array (2 * (nR div 2 + 1), 0.0)
      val () = P.execRfftInto (pr, scrR) {norm = P.Backward} {src = srcR, dst = specArr}
      (* Pollute imaginary parts of DC (idx 1) and Nyquist (idx 2*(nR/2)+1) before IRFFT *)
      val () = RealArray.update (specArr, 1, 12345.0)
      val () = RealArray.update (specArr, 2 * (nR div 2) + 1, ~98765.0)
      val backArr = RealArray.array (nR, 0.0)
      val () = P.execIrfftInto (pr, scrR) {norm = P.Backward} {src = RealArray.vector specArr, dst = backArr}
      val rfftIntoOk =
        List.all (fn i => approx (1.0e~12, RealArray.sub (backArr, i), RealVector.sub (srcR, i)))
          (List.tabulate (nR, fn i => i))

      (* execMutC128 along last axis of 2D mutable tensor *)
      val t2 = makeC128 ([2, 12], List.tabulate (24, fn k => (Real.fromInt (k + 1), Real.fromInt (~k))))
      val m2 = T.Mut.thaw t2
      val () = P.execMutC128 p2 {forward = true, norm = P.Ortho} m2
      val () = P.execMutC128 p2 {forward = false, norm = P.Ortho} m2
      val t2Back = T.Mut.freeze m2
      val mutOk = T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (t2, t2Back)
    in
      check ("factorize and smooth lengths",
        f12 = [4, 3]
        andalso P.nextFastLen 0 = 1 andalso P.nextFastLen 7 = 8
        andalso P.nextFastLen7 7 = 7 andalso P.prevFastLen 7 = 6);
      check ("plan algorithms across SplitRadix, MixedRadix, Rader, Bluestein",
        #algorithm i1 = P.SplitRadix andalso #length i1 = 64 andalso #estimatedBytes i1 > 0
        andalso #algorithm i2 = P.MixedRadix andalso #factors i2 = [4, 3]
        andalso #algorithm i3 = P.Rader
        andalso #algorithm i4 = P.Bluestein
        andalso #length (P.rfftInfo pr) = nR);
      check ("execC128SplitInPlace preserves tail and matches DFT", splitOk);
      check ("execC128InPlace Ortho round-trip", inPlaceOk);
      check ("execRfftInto / execIrfftInto ignores DC/Nyquist imag", rfftIntoOk);
      check ("execMutC128 round-trip", mutOk);
      expectFftErr ("factorize 0", E.InvalidLength, fn () => P.factorize 0);
      expectFftErr ("planC128 0", E.InvalidLength, fn () => P.planC128 0);
      expectFftErr ("execC128SplitInPlace undersized", E.ShapeMismatch,
        fn () => P.execC128SplitInPlace (p2, scSplit) {forward = true, norm = P.Backward}
                   (RealArray.array (nSplit - 1, 0.0), RealArray.array (nSplit, 0.0)))
    end

  (* ---- 3. 1-D Direct O(N^2) Parity Across N in 1..64, Composites, Primes & Norms ---- *)

  fun test1dDftParity () =
    let
      val norms = [P.Backward, P.Ortho, P.Forward, P.Unnormalized]
      val smallNs = List.tabulate (64, fn i => i + 1)
      val specialNs = [75, 97, 105, 127, 128, 257, 2053]
      val allNs = smallNs @ specialNs

      val c128Ok =
        List.all (fn n =>
          let
            val xs = deterministicC128 (Word64.fromInt (1000 + n), n)
            val tx = T.fromList D.c128 ([n], xs)
            val tol = if n > 1000 then 1.0e~9 else 1.0e~11
          in
            List.all (fn nm =>
              let
                val opts = {n = NONE, axis = ~1, norm = nm, limits = E.defaultLimits}
                val yFwd = F.fftOpts opts tx
                val refFwd = directDft (true, nm, xs)
                val yInv = F.ifftOpts opts tx
                val refInv = directDft (false, nm, xs)
              in
                maxDiffC128 (yFwd, refFwd) < tol
                andalso maxDiffC128 (yInv, refInv) < tol
              end) norms
          end) allNs

      (* RFFT / IRFFT parity & round-trip for even and odd lengths *)
      val rfftNs = [1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 15, 16, 17, 25, 32, 37, 64, 97]
      val rfftOk =
        List.all (fn n =>
          let
            val xs = deterministicF64 (Word64.fromInt (3000 + n), n)
            val tx = T.fromList D.f64 ([n], xs)
            val cRef = directDft (true, P.Backward, List.map C.fromReal xs)
            val expectedBins = List.take (cRef, n div 2 + 1)
          in
            List.all (fn nm =>
              let
                val opts = {n = NONE, axis = ~1, norm = nm, limits = E.defaultLimits}
                val z = F.rfftOpts opts tx
                val back = F.irfftOpts {n = SOME n, axis = ~1, norm = nm, limits = E.defaultLimits} z
                val scale = normScale (nm, true, n)
                val scaledBins = List.map (fn c => C.scale (scale, c)) expectedBins
                val rtOk =
                  if nm = P.Unnormalized then
                    T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false}
                      (back, T.mul (T.scalar D.f64 (Real.fromInt n), tx))
                  else
                    T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (back, tx)
                (* Default irfft length when n = NONE is 2 * (m - 1) *)
                val defaultBackOk =
                  if n >= 2 andalso n mod 2 = 0 andalso nm = P.Backward then
                    T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (F.irfft NONE z, tx)
                  else true
              in
                T.shape z = [n div 2 + 1]
                andalso maxDiffC128 (z, scaledBins) < 1.0e~11
                andalso rtOk andalso defaultBackOk
              end) norms
          end) rfftNs

      (* HFFT / IHFFT parity *)
      val hfftOk =
        List.all (fn n =>
          let
            val xs = deterministicF64 (Word64.fromInt (5000 + n), n)
            val tx = T.fromList D.f64 ([n], xs)
          in
            List.all (fn nm =>
              let
                val opts = {n = SOME n, axis = ~1, norm = nm, limits = E.defaultLimits}
                val spec = F.ihfft opts tx
                val back = F.hfft opts spec
                val expected =
                  if nm = P.Unnormalized then T.mul (T.scalar D.f64 (Real.fromInt n), tx) else tx
              in
                T.shape spec = [n div 2 + 1]
                andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (back, expected)
              end) norms
          end) [2, 5, 8, 12, 17]
    in
      check ("C128 1-D DFT parity (1..64 + Rader/Bluestein/composites x 4 norms)", c128Ok);
      check ("RFFT / IRFFT parity & round-trip (even/odd x 4 norms)", rfftOk);
      check ("HFFT / IHFFT round-trip (even/odd x 4 norms)", hfftOk)
    end

  (* ---- 4. F32/C64, 2D/ND, Pad/Truncate, Axes, Grids & Shifts ---- *)

  fun testNdF32AndHelpers () =
    let
      (* F32 / C64 parity vs C128 *)
      val c64In = makeC64 ([2, 6], List.tabulate (12, fn k => (Real.fromInt (k + 1) * 0.25, Real.fromInt (k - 5) * 0.125)))
      val c128In = c64ToC128 c64In
      val c64Fft = F.fftC64 c64In
      val c64Rt = F.ifftC64 c64Fft
      val c128Fft = F.fft c128In
      val c64Nd = F.fftnC64 {s = SOME [3, 5], axes = SOME [0, 1], norm = P.Ortho, limits = E.defaultLimits} c64In
      val c64NdRt = F.ifftnC64 {s = SOME [3, 5], axes = SOME [0, 1], norm = P.Ortho, limits = E.defaultLimits} c64Nd

      val f32In = T.fromList D.f32 ([2, 7], List.tabulate (14, fn k => r32 (Math.sin (0.4 * Real.fromInt k))))
      val f64In = T.cast D.f64 f32In
      val f32Spec = F.rfftF32 f32In
      val f32Rt = F.irfftF32 (SOME 7) f32Spec
      val f32Nd = F.rfftnF32 {s = NONE, axes = SOME [0, 1], norm = P.Backward, limits = E.defaultLimits} f32In
      val f32NdRt = F.irfftnF32 {s = SOME [2, 7], axes = SOME [0, 1], norm = P.Backward, limits = E.defaultLimits} f32Nd
      val h32Spec = F.ihfftF32 {n = NONE, axis = ~1, norm = P.Ortho, limits = E.defaultLimits} f32In
      val h32Rt = F.hfftC64 {n = SOME 7, axis = ~1, norm = P.Ortho, limits = E.defaultLimits} h32Spec

      (* N-D C128 & RFFT with non-trivial axes, padding & truncation *)
      val x3 = T.fromList D.c128 ([2, 3, 5], deterministicC128 (0w777, 30))
      val y3 = F.fftn {s = SOME [4, 2], axes = SOME [~1, 0], norm = P.Forward, limits = E.defaultLimits} x3
      val y3Back = F.ifftn {s = SOME [4, 2], axes = SOME [~1, 0], norm = P.Forward, limits = E.defaultLimits} y3
      val x2 = T.fromList D.f64 ([5, 6], deterministicF64 (0w888, 30))
      val y2R = F.rfft2 x2
      val x2Back = F.irfft2 (SOME (5, 6)) y2R
      val x3R = T.fromList D.f64 ([2, 4, 5], deterministicF64 (0w999, 40))
      val y3R = F.rfftn {s = SOME [6, 3], axes = SOME [2, 0], norm = P.Ortho, limits = E.defaultLimits} x3R
      val y3RBack = F.irfftn {s = SOME [6, 3], axes = SOME [2, 0], norm = P.Ortho, limits = E.defaultLimits} y3R

      (* Batch length-0 axis returns zero-size tensor *)
      val emptyBatch = T.zeros D.c128 [0, 8]
      val emptyBatchOut = F.fft emptyBatch

      (* Frequency grids and shifts *)
      val fqEven = F.fftfreq {n = 4, d = 0.5}
      val fqOdd = F.fftfreq {n = 5, d = 1.0}
      val rfqEven = F.rfftfreq {n = 4, d = 0.5}
      val rfqOdd = F.rfftfreq {n = 5, d = 1.0}
      val mShift = T.fromList D.i64 ([2, 3], List.map Int64.fromInt [0, 1, 2, 3, 4, 5])
      val mShifted = F.fftshift NONE mShift
      val mUnshifted = F.ifftshift NONE mShifted

      (* NaN propagation in core FFT *)
      val nanX = T.fromList D.c128 ([4], [C.one, C.rect (0.0 / 0.0, 0.0), C.zero, C.one])
      val nanY = F.fft nanX
      val nanOk = C.isNan (T.get (nanY, [0]))
    in
      check ("C64 FFT/IFFT & ND parity with C128",
        T.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false} (c64ToC128 c64Fft, c128Fft)
        andalso T.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false} (c64ToC128 c64Rt, c128In)
        andalso T.shape c64Nd = [3, 5]
        andalso T.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false} (c64ToC128 c64Nd, c64ToC128 (F.fftnC64 {s = SOME [3, 5], axes = SOME [0, 1], norm = P.Ortho, limits = E.defaultLimits} c64In))
        andalso T.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false} (T.slice (c64ToC128 c64NdRt, [T.Range {start = SOME 0, stop = SOME 2, step = NONE}, T.Range {start = SOME 0, stop = SOME 5, step = NONE}]),
          T.slice (c128In, [T.Range {start = SOME 0, stop = SOME 2, step = NONE}, T.Range {start = SOME 0, stop = SOME 5, step = NONE}])));
      check ("F32 RFFT/IRFFT/RFFTN/HFFT parity",
        T.shape f32Spec = [2, 4]
        andalso T.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false} (c64ToC128 f32Spec, F.rfft f64In)
        andalso T.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false} (T.cast D.f64 f32Rt, f64In)
        andalso T.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false} (T.cast D.f64 f32NdRt, f64In)
        andalso T.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false} (T.cast D.f64 h32Rt, f64In));
      check ("N-D C128 & RFFT axes/pad/truncate",
        T.shape y3 = [2, 3, 4]
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (y3, F.fftn {s = SOME [4, 2], axes = SOME [~1, 0], norm = P.Forward, limits = E.defaultLimits} x3)
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (T.slice (y3Back, [T.All, T.All, T.Range {start = SOME 0, stop = SOME 4, step = NONE}]),
           T.slice (x3, [T.All, T.All, T.Range {start = SOME 0, stop = SOME 4, step = NONE}]))
        andalso T.shape y2R = [5, 4]
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (x2Back, x2)
        andalso T.shape y3R = [2, 4, 6]
        andalso T.shape y3RBack = [3, 4, 6]);
      check ("length-0 batch axis allowed", T.shape emptyBatchOut = [0, 8] andalso T.isEmpty emptyBatchOut);
      check ("fftfreq / rfftfreq / fftshift / ifftshift",
        T.allClose {rtol = 1.0e~13, atol = 1.0e~13, equalNan = false} (fqEven, T.fromList D.f64 ([4], [0.0, 0.5, ~1.0, ~0.5]))
        andalso T.allClose {rtol = 1.0e~13, atol = 1.0e~13, equalNan = false} (fqOdd, T.fromList D.f64 ([5], [0.0, 0.2, 0.4, ~0.4, ~0.2]))
        andalso T.allClose {rtol = 1.0e~13, atol = 1.0e~13, equalNan = false} (rfqEven, T.fromList D.f64 ([3], [0.0, 0.5, 1.0]))
        andalso T.allClose {rtol = 1.0e~13, atol = 1.0e~13, equalNan = false} (rfqOdd, T.fromList D.f64 ([3], [0.0, 0.2, 0.4]))
        andalso T.toList mShifted = List.map Int64.fromInt [5, 3, 4, 2, 0, 1]
        andalso T.toList mUnshifted = T.toList mShift);
      check ("NaN propagates in core fft", nanOk)
    end

  (* ---- 5. Validation & Error Contracts ---- *)

  fun testValidation () =
    let
      val scalar = T.scalar D.c128 C.one
      val empty1d = T.zeros D.c128 [0]
      val mat = T.zeros D.c128 [2, 3]
      val rmat = T.zeros D.f64 [2, 3]
      val tightLim : E.limits = {
        maxElements = IntInf.fromInt 16,
        maxPlanBytes = IntInf.fromInt 256,
        maxRank = 2,
        maxNufftGrid = IntInf.fromInt 64,
        maxSegments = 8,
        maxWaveletLevel = 4
      }
    in
      expectFftErr ("0-D fft raises InvalidShape", E.InvalidShape, fn () => F.fft scalar);
      expectFftErr ("1-D fft2 raises InvalidShape", E.InvalidShape, fn () => F.fft2 (T.zeros D.c128 [4]));
      expectFftErr ("length-0 axis raises InvalidLength", E.InvalidLength, fn () => F.fft empty1d);
      expectFftErr ("n <= 0 raises InvalidLength", E.InvalidLength,
        fn () => F.fftOpts {n = SOME 0, axis = ~1, norm = P.Backward, limits = E.defaultLimits} mat);
      expectFftErr ("axis out of range raises InvalidAxis", E.InvalidAxis,
        fn () => F.fftOpts {n = NONE, axis = 5, norm = P.Backward, limits = E.defaultLimits} mat);
      expectFftErr ("duplicate axes raises InvalidAxis", E.InvalidAxis,
        fn () => F.fftn {s = NONE, axes = SOME [0, 0], norm = P.Backward, limits = E.defaultLimits} mat);
      expectFftErr ("s/axes length mismatch raises ShapeMismatch", E.ShapeMismatch,
        fn () => F.fftn {s = SOME [4], axes = SOME [0, 1], norm = P.Backward, limits = E.defaultLimits} mat);
      expectFftErr ("fftfreq d=0 raises InvalidArgument", E.InvalidArgument,
        fn () => F.fftfreq {n = 4, d = 0.0});
      expectFftErr ("maxElements exceeded raises LimitExceeded", E.LimitExceeded,
        fn () => F.fftOpts {n = SOME 100, axis = ~1, norm = P.Backward, limits = tightLim} mat);
      expectFftErr ("maxRank exceeded raises LimitExceeded", E.LimitExceeded,
        fn () => F.rfftn {s = NONE, axes = NONE, norm = P.Backward, limits = tightLim} (T.zeros D.f64 [2, 2, 2]))
    end

  fun testAuditRegressions () =
    let
      (* 1. Recursive sub-scratch validation in checkScratchBuf *)
      val p17 = P.planC128 17
      val p22 = P.planC128 22
      val p11 = P.planC128 11
      val p64 = P.planC128 64
      val sc22 = P.allocScratch p22
      val sc64 = P.allocScratch p64
      val buf17 = RealArray.array (34, 0.0)
      val buf11 = RealArray.array (22, 0.0)
      val buf22 = RealArray.array (44, 0.0)

      (* 2. Mixed-radix Stockham radices 3,4,5,7,8 + primes (s=1 and s>1 stages) *)
      val mixedNs = [21, 35, 40, 42, 56, 70, 84, 105, 120, 143, 168]
      val mixedOk =
        List.all (fn n =>
          let
            val xs = deterministicC128 (Word64.fromInt (9000 + n), n)
            val tx = T.fromList D.c128 ([n], xs)
            val yFwd = F.fft tx
            val yInv = F.ifft yFwd
          in
            maxDiffC128 (yFwd, directDft (true, P.Backward, xs)) < 1.0e~10
            andalso maxDiffC128 (yInv, xs) < 1.0e~10
          end) mixedNs

      (* 3. Multi-dimensional RFFT/IRFFT zero-copy array fiber path parity *)
      val x3 = T.fromList D.f64 ([3, 5, 7], deterministicF64 (0w9100, 105))
      val r3 = F.rfftn {s = NONE, axes = SOME [0, 1, 2], norm = P.Ortho, limits = E.defaultLimits} x3
      val x3Back = F.irfftn {s = SOME [3, 5, 7], axes = SOME [0, 1, 2], norm = P.Ortho, limits = E.defaultLimits} r3
    in
      expectFftErr ("Rader plan rejects undersized sub-scratch from plan 22", E.ShapeMismatch,
        fn () => P.execC128InPlace (p17, sc22) {forward = true, norm = P.Backward} buf17);
      expectFftErr ("Rader plan rejects missing sub-scratch from SplitRadix plan 64", E.ShapeMismatch,
        fn () => P.execC128InPlace (p11, sc64) {forward = true, norm = P.Backward} buf11);
      expectFftErr ("Stockham prime-stage plan rejects missing sub-scratch from plan 64", E.ShapeMismatch,
        fn () => P.execC128InPlace (p22, sc64) {forward = true, norm = P.Backward} buf22);
      check ("Stockham radices 3,4,5,7,8 + composite primes parity", mixedOk);
      check ("3-D RFFT/IRFFT odd lengths round-trip",
        T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (x3Back, x3))
    end

  val tests =
    Test.describe "fft/core-plan"
      [Test.it "error-and-backend" testFftErrorAndBackend,
       Test.it "fft-plan-unboxed-and-mut" testFftPlan,
       Test.it "1d-dft-rfft-hfft-parity" test1dDftParity,
       Test.it "nd-f32-c64-grids-shifts" testNdF32AndHelpers,
       Test.it "validation-and-limits" testValidation,
       Test.it "audit-regressions" testAuditRegressions]
end

structure FftCorePlanTestsMain =
  Main (struct val name = "fft/core-plan" val tests = FftCorePlanTests.tests end)
val () = FftCorePlanTestsMain.main ()
