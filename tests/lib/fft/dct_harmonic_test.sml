(* libraries: test/unit collections random math/float tensor *)
(* Black-box acceptance and mathematical identity tests for `Dct` and `Harmonic`. *)
structure FftDctHarmonicTests =
struct
  structure E = FftError
  structure P = FftPlan
  structure Dct = Dct
  structure H = Harmonic
  structure T = Tensor
  structure D = TensorDtype
  structure C = Complex

  val check = Expect.that
  val pi = Math.pi

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun expectFftErr (label : string, expectedCode : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn E.FftError {code, ...} => code = expectedCode | _ => false,
      f)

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

  fun deterministicC128 (seed : Word64.word, n : int) : C.t list =
    let
      fun lp (i, rng, acc) =
        if i >= n then List.rev acc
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

  (* Direct O(N^2) reference DCT / DST matching SciPy/FFTW definitions *)
  fun directDctRaw (kind : Dct.kind, x : real list) : real list =
    let
      val n = List.length x
      val v = Vector.fromList x
      val rn = Real.fromInt n
    in
      case kind of
        Dct.Type1 =>
          List.tabulate (n, fn k =>
            let
              val rk = Real.fromInt k
              val endSum = Vector.sub (v, 0) + (if k mod 2 = 0 then 1.0 else ~1.0) * Vector.sub (v, n - 1)
              fun lp (j, acc) =
                if j >= n - 1 then endSum + 2.0 * acc
                else lp (j + 1, acc + Vector.sub (v, j) * Math.cos (pi * Real.fromInt j * rk / Real.fromInt (n - 1)))
            in
              lp (1, 0.0)
            end)
      | Dct.Type2 =>
          List.tabulate (n, fn k =>
            let
              val rk = Real.fromInt k
              fun lp (j, acc) =
                if j >= n then 2.0 * acc
                else lp (j + 1, acc + Vector.sub (v, j) * Math.cos (pi * (Real.fromInt j + 0.5) * rk / rn))
            in
              lp (0, 0.0)
            end)
      | Dct.Type3 =>
          List.tabulate (n, fn k =>
            let
              val rk = Real.fromInt k
              val x0 = Vector.sub (v, 0)
              fun lp (j, acc) =
                if j >= n then x0 + 2.0 * acc
                else lp (j + 1, acc + Vector.sub (v, j) * Math.cos (pi * Real.fromInt j * (rk + 0.5) / rn))
            in
              lp (1, 0.0)
            end)
      | Dct.Type4 =>
          List.tabulate (n, fn k =>
            let
              val rk = Real.fromInt k
              fun lp (j, acc) =
                if j >= n then 2.0 * acc
                else lp (j + 1, acc + Vector.sub (v, j) * Math.cos (pi * (Real.fromInt j + 0.5) * (rk + 0.5) / rn))
            in
              lp (0, 0.0)
            end)
    end

  fun directDstRaw (kind : Dct.kind, x : real list) : real list =
    let
      val n = List.length x
      val v = Vector.fromList x
      val rn = Real.fromInt n
    in
      case kind of
        Dct.Type1 =>
          List.tabulate (n, fn k =>
            let
              val rk1 = Real.fromInt (k + 1)
              fun lp (j, acc) =
                if j >= n then 2.0 * acc
                else lp (j + 1, acc + Vector.sub (v, j) * Math.sin (pi * Real.fromInt (j + 1) * rk1 / Real.fromInt (n + 1)))
            in
              lp (0, 0.0)
            end)
      | Dct.Type2 =>
          List.tabulate (n, fn k =>
            let
              val rk1 = Real.fromInt (k + 1)
              fun lp (j, acc) =
                if j >= n then 2.0 * acc
                else lp (j + 1, acc + Vector.sub (v, j) * Math.sin (pi * (Real.fromInt j + 0.5) * rk1 / rn))
            in
              lp (0, 0.0)
            end)
      | Dct.Type3 =>
          List.tabulate (n, fn k =>
            let
              val rk = Real.fromInt k
              val lastTerm = (if k mod 2 = 0 then 1.0 else ~1.0) * Vector.sub (v, n - 1)
              fun lp (j, acc) =
                if j >= n - 1 then lastTerm + 2.0 * acc
                else lp (j + 1, acc + Vector.sub (v, j) * Math.sin (pi * Real.fromInt (j + 1) * (rk + 0.5) / rn))
            in
              lp (0, 0.0)
            end)
      | Dct.Type4 =>
          List.tabulate (n, fn k =>
            let
              val rk = Real.fromInt k
              fun lp (j, acc) =
                if j >= n then 2.0 * acc
                else lp (j + 1, acc + Vector.sub (v, j) * Math.sin (pi * (Real.fromInt j + 0.5) * (rk + 0.5) / rn))
            in
              lp (0, 0.0)
            end)
    end

  fun logicalLen (isDst : bool, kind : Dct.kind, n : int) : int =
    case (isDst, kind) of
      (false, Dct.Type1) => 2 * (n - 1)
    | (true, Dct.Type1) => 2 * (n + 1)
    | _ => 2 * n

  (* Build full N x N transform matrix via standard basis columns to test T^T T = I *)
  fun orthoMatrixOk (isDst : bool, kind : Dct.kind, n : int) : bool =
    let
      val opts = {kind = kind, n = NONE, axis = ~1, norm = Dct.Ortho, limits = E.defaultLimits}
      val cols =
        List.tabulate (n, fn c =>
          let
            val e = T.fromList D.f64 ([n], List.tabulate (n, fn r => if r = c then 1.0 else 0.0))
            val out = if isDst then Dct.dstOpts opts e else Dct.dctOpts opts e
          in
            Vector.fromList (T.toList out)
          end)
      val mat = Vector.fromList cols
      fun dot (i, j) =
        let
          val ci = Vector.sub (mat, i)
          val cj = Vector.sub (mat, j)
          fun lp (r, acc) =
            if r >= n then acc
            else lp (r + 1, acc + Vector.sub (ci, r) * Vector.sub (cj, r))
        in
          lp (0, 0.0)
        end
    in
      List.all (fn i =>
        List.all (fn j =>
          approx (1.0e~11, dot (i, j), if i = j then 1.0 else 0.0))
          (List.tabulate (n, fn k => k)))
        (List.tabulate (n, fn k => k))
    end

  (* ---- 1. All 8 DCT/DST Types x 4 Norms + Ortho T^T T = I + 2D/ND + F32 ---- *)

  fun testAll8DctDstAndNorms () =
    let
      val kinds = [Dct.Type1, Dct.Type2, Dct.Type3, Dct.Type4]
      val norms = [Dct.Backward, Dct.Ortho, Dct.Forward, Dct.Unnormalized]
      val testNs = [2, 3, 4, 5, 6, 7, 8, 9, 12, 17]

      val unnormAndRoundTripOk =
        List.all (fn isDst =>
          List.all (fn kind =>
            List.all (fn n =>
              let
                val xs = deterministicF64 (Word64.fromInt (100 + n * 7 + (if isDst then 500 else 0)), n)
                val tx = T.fromList D.f64 ([n], xs)
                val rawRef = if isDst then directDstRaw (kind, xs) else directDctRaw (kind, xs)
                val ll = logicalLen (isDst, kind, n)
              in
                List.all (fn nm =>
                  let
                    val opts = {kind = kind, n = NONE, axis = ~1, norm = nm, limits = E.defaultLimits}
                    val fwd = if isDst then Dct.dstOpts opts tx else Dct.dctOpts opts tx
                    val inv = if isDst then Dct.idstOpts opts fwd else Dct.idctOpts opts fwd
                    val expectedInv =
                      if nm = Dct.Unnormalized then
                        T.mul (T.scalar D.f64 (Real.fromInt ll), tx)
                      else tx
                    val rawMatchOk =
                      if nm = Dct.Unnormalized then
                        T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false}
                          (fwd, T.fromList D.f64 ([n], rawRef))
                      else true
                    val rtOk =
                      T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (inv, expectedInv)
                  in
                    rawMatchOk andalso rtOk
                  end) norms
              end) testNs) kinds) [false, true]

      val orthoOk =
        List.all (fn isDst =>
          List.all (fn kind =>
            List.all (fn n => orthoMatrixOk (isDst, kind, n)) [2, 3, 5, 6, 8, 11])
            kinds) [false, true]

      (* n=1 edge case for Types 2..4, and Type1 n=1 rejection *)
      val x1 = T.fromList D.f64 ([1], [3.25])
      val n1Ok =
        List.all (fn kind =>
          T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
            (Dct.idctOpts {kind = kind, n = NONE, axis = ~1, norm = Dct.Ortho, limits = E.defaultLimits}
               (Dct.dctOpts {kind = kind, n = NONE, axis = ~1, norm = Dct.Ortho, limits = E.defaultLimits} x1),
             x1)
          andalso
          T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
            (Dct.idstOpts {kind = kind, n = NONE, axis = ~1, norm = Dct.Ortho, limits = E.defaultLimits}
               (Dct.dstOpts {kind = kind, n = NONE, axis = ~1, norm = Dct.Ortho, limits = E.defaultLimits} x1),
             x1)) [Dct.Type2, Dct.Type3, Dct.Type4]

      (* 2D, ND & F32 parity *)
      val x2 = T.fromList D.f64 ([3, 5], deterministicF64 (0w202, 15))
      val d2 = Dct.dct2 x2
      val d2Back = Dct.idct2 d2
      val s2 = Dct.dst2 x2
      val s2Back = Dct.idst2 s2
      val dNd = Dct.dctn {kind = Dct.Type4, s = SOME [4, 3], axes = SOME [1, 0], norm = Dct.Ortho, limits = E.defaultLimits} x2
      val dNdBack = Dct.idctn {kind = Dct.Type4, s = SOME [4, 3], axes = SOME [1, 0], norm = Dct.Ortho, limits = E.defaultLimits} dNd
      val sNd = Dct.dstn {kind = Dct.Type3, s = SOME [4, 3], axes = SOME [1, 0], norm = Dct.Forward, limits = E.defaultLimits} x2
      val sNdBack = Dct.idstn {kind = Dct.Type3, s = SOME [4, 3], axes = SOME [1, 0], norm = Dct.Forward, limits = E.defaultLimits} sNd

      val x32 = T.cast D.f32 x2
      val d32 = Dct.dctF32 x32
      val d32Back = Dct.idctF32 d32
      val s32 = Dct.dstF32 x32
      val s32Back = Dct.idstF32 s32
      val dNd32 = Dct.dctnF32 {kind = Dct.Type2, s = NONE, axes = SOME [0, 1], norm = Dct.Ortho, limits = E.defaultLimits} x32
      val dNd32Back = Dct.idctnF32 {kind = Dct.Type2, s = NONE, axes = SOME [0, 1], norm = Dct.Ortho, limits = E.defaultLimits} dNd32
      val sNd32 = Dct.dstnF32 {kind = Dct.Type2, s = NONE, axes = SOME [0, 1], norm = Dct.Ortho, limits = E.defaultLimits} x32
      val sNd32Back = Dct.idstnF32 {kind = Dct.Type2, s = NONE, axes = SOME [0, 1], norm = Dct.Ortho, limits = E.defaultLimits} sNd32
    in
      check ("All 8 DCT/DST types x 4 norms raw & round-trip", unnormAndRoundTripOk);
      check ("All 8 DCT/DST types Ortho T^T T = I", orthoOk);
      check ("Length-1 DCT/DST Types II-IV", n1Ok);
      expectFftErr ("DCT-I n=1 raises InvalidLength", E.InvalidLength,
        fn () => Dct.dctOpts {kind = Dct.Type1, n = NONE, axis = ~1, norm = Dct.Backward, limits = E.defaultLimits} x1);
      check ("2D / ND DCT & DST round-trip",
        T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (d2Back, x2)
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (s2Back, x2)
        andalso T.shape dNd = [3, 4]
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (T.slice (dNdBack, [T.All, T.Range {start = SOME 0, stop = SOME 4, step = NONE}]),
           T.slice (x2, [T.All, T.Range {start = SOME 0, stop = SOME 4, step = NONE}]))
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (T.slice (sNdBack, [T.All, T.Range {start = SOME 0, stop = SOME 4, step = NONE}]),
           T.slice (x2, [T.All, T.Range {start = SOME 0, stop = SOME 4, step = NONE}])));
      check ("F32 DCT & DST parity",
        T.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false} (T.cast D.f64 d32Back, x2)
        andalso T.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false} (T.cast D.f64 s32Back, x2)
        andalso T.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false} (T.cast D.f64 dNd32Back, x2)
        andalso T.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false} (T.cast D.f64 sNd32Back, x2))
    end

  (* ---- 2. MDCT / IMDCT 50%-Overlap TDAC ---- *)

  fun testMdctTdac () =
    let
      val frameLen = 32
      val half = frameLen div 2
      val customWin = SpectralWindow.window (SpectralWindow.Sine, frameLen, SpectralWindow.Symmetric)
      val windows = [Dct.MdctSine, Dct.MdctKbd 4.0, Dct.MdctVorbis, Dct.MdctCustom customWin]
      val nSig = 128
      val signal = T.fromList D.f64 ([nSig], deterministicF64 (0w303, nSig))
      (* Direct overlap-add of two single frames verifies mdct/imdct alias cancellation *)
      val f0 = T.slice (signal, [T.Range {start = SOME 0, stop = SOME frameLen, step = NONE}])
      val f1 = T.slice (signal, [T.Range {start = SOME half, stop = SOME (half + frameLen), step = NONE}])
      val tdacOk =
        List.all (fn win =>
          let
            val y0 = Dct.imdct win (Dct.mdct win f0)
            val y1 = Dct.imdct win (Dct.mdct win f1)
            val y0Right = T.slice (y0, [T.Range {start = SOME half, stop = SOME frameLen, step = NONE}])
            val y1Left = T.slice (y1, [T.Range {start = SOME 0, stop = SOME half, step = NONE}])
            val overlap = T.add (y0Right, y1Left)
            val targetSlice = T.slice (signal, [T.Range {start = SOME half, stop = SOME frameLen, step = NONE}])
            val frames = Dct.mdctFrames (win, frameLen) signal
            val recon = Dct.imdctFrames (win, frameLen) frames
          in
            T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (overlap, targetSlice)
            andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (recon, signal)
          end) windows
    in
      check ("MDCT / IMDCT 50% overlap TDAC across Sine, KBD, Vorbis, Custom", tdacOk);
      expectFftErr ("mdct odd length raises InvalidLength", E.InvalidLength,
        fn () => Dct.mdct Dct.MdctSine (T.ones D.f64 [7]));
      expectFftErr ("mdctFrames odd frameLen raises InvalidLength", E.InvalidLength,
        fn () => Dct.mdctFrames (Dct.MdctSine, 15) signal)
    end

  (* ---- 3. Harmonic: CZT, Zoom-FFT, DHT, FWHT, FFTLog ---- *)

  fun testCztAndZoomFft () =
    let
      val n = 11
      val m = 7
      val xs = deterministicC128 (0w404, n)
      val tx = T.fromList D.c128 ([n], xs)
      val a = C.rect (0.95, 0.15)
      val w = C.rect (0.98, ~0.22)
      val yCzt = H.czt {m = SOME m, w = SOME w, a = a, axis = ~1, limits = E.defaultLimits} tx
      val pl = H.cztPlan {n = n, m = SOME m, w = SOME w, a = a, limits = E.defaultLimits}
      val plInfo = H.cztPlanInfo pl
      val yPlan = H.execCztPlan pl {axis = ~1} tx

      (* Direct sum X_k = sum_{j=0}^{N-1} x_j * a^(-j) * w^(j*k) *)
      val directCzt =
        List.tabulate (m, fn k =>
          let
            fun lp (j, acc) =
              if j >= n then acc
              else
                let
                  val xj = List.nth (xs, j)
                  val aPow = C.powReal (a, Real.fromInt (~j))
                  val wPow = C.powReal (w, Real.fromInt (j * k))
                in
                  lp (j + 1, C.add (acc, C.mul (xj, C.mul (aPow, wPow))))
                end
          in
            lp (0, C.zero)
          end)
      val cztErr =
        List.foldl Real.max 0.0
          (ListPair.map (fn (u, v) => C.abs (C.sub (u, v))) (T.toList yCzt, directCzt))

      (* cztPoints = a * w^(-k) *)
      val pts = H.cztPoints {m = m, w = SOME w, a = a}
      val ptsOk =
        List.all (fn k =>
          C.abs (C.sub (T.get (pts, [k]), C.mul (a, C.powReal (w, Real.fromInt (~k))))) < 1.0e~12)
          (List.tabulate (m, fn k => k))

      (* zoomFft matches direct DFT on unit-circle arc *)
      val xr = deterministicF64 (0w405, n)
      val txr = T.fromList D.f64 ([n], xr)
      val zOpts = {f1 = 2.0, f2 = 5.0, m = SOME 6, fs = 20.0, endpoint = true, axis = ~1, limits = E.defaultLimits}
      val yZoom = H.zoomFftF64 zOpts txr
      val zPts = H.zoomFftPoints {f1 = 2.0, f2 = 5.0, m = 6, fs = 20.0, endpoint = true}
      val directZoom =
        List.tabulate (6, fn k =>
          let
            val f = 2.0 + (5.0 - 2.0) * Real.fromInt k / 5.0
            val omega = 2.0 * pi * f / 20.0
            fun lp (j, acc) =
              if j >= n then acc
              else
                let val ang = ~omega * Real.fromInt j
                in lp (j + 1, C.add (acc, C.scale (List.nth (xr, j), C.rect (Math.cos ang, Math.sin ang)))) end
          in
            lp (0, C.zero)
          end)
      val zoomErr =
        List.foldl Real.max 0.0
          (ListPair.map (fn (u, v) => C.abs (C.sub (u, v))) (T.toList yZoom, directZoom))
    in
      check ("CZT & cztPlan match direct Z-plane sum",
        cztErr < 1.0e~11
        andalso #n plInfo = n andalso #m plInfo = m
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (yCzt, yPlan)
        andalso ptsOk);
      check ("zoomFft & zoomFftPoints match direct arc DFT",
        zoomErr < 1.0e~11 andalso T.shape zPts = [6]);
      expectFftErr ("czt a=0 raises InvalidArgument", E.InvalidArgument,
        fn () => H.czt {m = SOME 4, w = NONE, a = C.zero, axis = ~1, limits = E.defaultLimits} tx)
    end

  fun testDhtFwhtAndFftLog () =
    let
      (* DHT direct sum & self-inverse *)
      val nDht = 13
      val xr = deterministicF64 (0w505, nDht)
      val tx = T.fromList D.f64 ([nDht], xr)
      val hd = H.dht tx
      val hdBack = H.idht hd
      val directDht =
        List.tabulate (nDht, fn k =>
          let
            fun lp (j, acc) =
              if j >= nDht then acc
              else
                let val ang = 2.0 * pi * Real.fromInt (j * k) / Real.fromInt nDht
                in lp (j + 1, acc + List.nth (xr, j) * (Math.cos ang + Math.sin ang)) end
          in
            lp (0, 0.0)
          end)
      val dht2In = T.fromList D.f64 ([3, 5], deterministicF64 (0w506, 15))
      val dht2Out = H.idht2 (H.dht2 dht2In)
      val dhtnOut = H.idhtn {s = NONE, axes = SOME [0, 1], norm = P.Ortho, limits = E.defaultLimits}
                      (H.dhtn {s = NONE, axes = SOME [0, 1], norm = P.Ortho, limits = E.defaultLimits} dht2In)

      (* FWHT across Natural, Sequency, Dyadic over F64, I64, IntInf *)
      val nFwht = 8
      val xw = deterministicF64 (0w606, nFwht)
      val txw = T.fromList D.f64 ([nFwht], xw)
      val orders = [H.Natural, H.Sequency, H.Dyadic]
      val fwhtRtOk =
        List.all (fn ord =>
          let
            val y = H.fwht ord txw
            val back = H.ifwht ord y
          in
            T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (back, txw)
          end) orders

      (* Sequency order: basis rows have strictly increasing sign-change counts 0..n-1 *)
      fun signChanges (vec : Int64.int vector) : int =
        let
          fun lp (i, c) =
            if i + 1 >= Vector.length vec then c
            else lp (i + 1, if Vector.sub (vec, i) <> Vector.sub (vec, i + 1) then c + 1 else c)
        in
          lp (0, 0)
        end
      val seqRowsOk =
        List.all (fn k =>
          let
            val e = Vector.tabulate (nFwht, fn i => Int64.fromInt (if i = k then 1 else 0))
            val row = H.fwhtI64 H.Sequency e
          in
            signChanges row = k
          end) (List.tabulate (nFwht, fn k => k))

      val vI64 = Vector.fromList (List.map Int64.fromInt [1, ~2, 3, 5, ~7, 11, ~13, 17])
      val vInf = Vector.fromList (List.map IntInf.fromInt [1, ~2, 3, 5, ~7, 11, ~13, 17])
      val fwhtIntMatch =
        List.all (fn ord =>
          let
            val y64 = H.fwhtI64 ord vI64
            val yInf = H.fwhtIntInf ord vInf
            (* Involution: WHT(WHT(v)) = n * v *)
            val yyInf = H.fwhtIntInf ord yInf
          in
            List.all (fn i =>
              Int64.toLarge (Vector.sub (y64, i)) = Vector.sub (yInf, i)
              andalso Vector.sub (yyInf, i) = IntInf.* (IntInf.fromInt nFwht, Vector.sub (vInf, i)))
              (List.tabulate (nFwht, fn i => i))
          end) orders

      (* Hamilton FFTLog: round-trip + Hankel self-transform r^(mu+1) * exp(-r^2/2) *)
      val nLog = 256
      val dln = 0.08
      val mu = 0.0
      val off = H.fhtOffset {dln = dln, mu = mu, initial = 0.0, bias = 0.0}
      val fhtO = {dln = dln, mu = mu, offset = off, bias = 0.0, axis = ~1, limits = E.defaultLimits}
      val logCenter = Real.fromInt (nLog - 1) / 2.0
      val rGrid = List.tabulate (nLog, fn i => Math.exp ((Real.fromInt i - logCenter) * dln))
      val kGrid = List.tabulate (nLog, fn i => Math.exp (off + (Real.fromInt i - logCenter) * dln))
      val aIn = T.fromList D.f64 ([nLog], List.map (fn r => r * Math.exp (~0.5 * r * r)) rGrid)
      val aExpected = T.fromList D.f64 ([nLog], List.map (fn k => k * Math.exp (~0.5 * k * k)) kGrid)
      val aFht = H.fhtLog fhtO aIn
      val aBack = H.ifhtLog fhtO aFht
    in
      check ("DHT / IDHT / DHT2 / DHTn parity and round-trip",
        T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (hd, T.fromList D.f64 ([nDht], directDht))
        andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (hdBack, tx)
        andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (dht2Out, dht2In)
        andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (dhtnOut, dht2In));
      check ("FWHT Natural/Sequency/Dyadic F64/I64/IntInf & sequency order",
        fwhtRtOk andalso seqRowsOk andalso fwhtIntMatch);
      expectFftErr ("fwht non-power-of-two raises InvalidLength", E.InvalidLength,
        fn () => H.fwht H.Natural (T.ones D.f64 [6]));
      check ("FFTLog fhtLog / ifhtLog round-trip & Hankel self-transform",
        T.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (aBack, aIn)
        andalso T.allClose {rtol = 1.0e~4, atol = 1.0e~4, equalNan = false} (aFht, aExpected));
      expectFftErr ("fhtOffset dln<=0 raises InvalidArgument", E.InvalidArgument,
        fn () => H.fhtOffset {dln = 0.0, mu = 0.0, initial = 0.0, bias = 0.0})
    end

  fun testAuditRegressions () =
    let
      (* 1. MdctKbd with large beta > 709 (previously overflowed Special.besselI0 to inf/inf=NaN) *)
      val sigKbd = T.fromList D.f64 ([64], deterministicF64 (0w9201, 64))
      val kbdFrames = Dct.mdctFrames (Dct.MdctKbd 800.0, 16) sigKbd
      val kbdRecon = Dct.imdctFrames (Dct.MdctKbd 800.0, 16) kbdFrames
      val kbdOk =
        List.all Real.isFinite (T.toList kbdFrames)
        andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (kbdRecon, sigKbd)

      (* 2. Odd-m MDCT/IMDCT 50% overlap TDAC across m = 3, 5, 7, 11 *)
      val oddMdctOk =
        List.all (fn m =>
          let
            val flen = 2 * m
            val nSig = 4 * flen
            val x = T.fromList D.f64 ([nSig], deterministicF64 (Word64.fromInt (9210 + m), nSig))
            val recon = Dct.imdctFrames (Dct.MdctSine, flen) (Dct.mdctFrames (Dct.MdctSine, flen) x)
          in
            T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (recon, x)
          end) [3, 5, 7, 11]

      (* 3. CZT n=1, m=1 with a = 0 and w = SOME 0 (previously called Complex.ln 0) *)
      val x1 = T.fromList D.c128 ([1], [C.rect (2.5, ~1.25)])
      val pl1 = H.cztPlan {n = 1, m = SOME 1, w = SOME C.zero, a = C.zero, limits = E.defaultLimits}
      val y1 = H.execCztPlan pl1 {axis = ~1} x1
      val czt1Ok = T.allClose {rtol = 1.0e~13, atol = 1.0e~13, equalNan = false} (y1, x1)

      (* 4. FFTLog fhtU0Special with huge negative integer xp=xm (previously overflowed Real.round) *)
      val xFht = T.fromList D.f64 ([8], deterministicF64 (0w9220, 8))
      val fhtHuge = H.fhtLog {
        dln = 0.25, mu = ~1.0e20, offset = 0.0, bias = 0.0,
        axis = ~1, limits = E.defaultLimits
      } xFht
      val fhtHugeOk = T.shape fhtHuge = [8] andalso List.all Real.isFinite (T.toList fhtHuge)
    in
      check ("MdctKbd beta=800 overflow-safe TDAC", kbdOk);
      check ("Odd-m MDCT/IMDCT TDAC (m=3,5,7,11)", oddMdctOk);
      check ("CZT n=1, m=1 with a=0 and w=0", czt1Ok);
      check ("FFTLog huge negative integer mu without Real.round Overflow", fhtHugeOk)
    end

  val tests =
    Test.describe "fft/dct-harmonic"
      [Test.it "all-8-dct-dst-norms-ortho-2d-f32" testAll8DctDstAndNorms,
       Test.it "mdct-imdct-50pct-tdac" testMdctTdac,
       Test.it "czt-and-zoom-fft" testCztAndZoomFft,
       Test.it "dht-fwht-and-fftlog" testDhtFwhtAndFftLog,
       Test.it "audit-regressions" testAuditRegressions]
end

structure FftDctHarmonicTestsMain =
  Main (struct val name = "fft/dct-harmonic" val tests = FftDctHarmonicTests.tests end)
val () = FftDctHarmonicTestsMain.main ()
